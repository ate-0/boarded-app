import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../board/board_document.dart';
import '../document/open_document.dart';
import '../drawing/image_library.dart';
import '../drawing/items.dart';
import '../drawing/page_picture.dart';
import '../pdf/pdf_session.dart';
import '../pdf/pdf_source.dart';
import '../slides/slide_session.dart';
import '../look/controls.dart';
import 'pdf_writer.dart';
import 'pptx_writer.dart';

/// Puts the finished file [made] where the user wants it, called [name] unless
/// they choose otherwise, but never over [original]. Returns what to tell
/// them; null when they changed their mind.
typedef FileKeeper = Future<String?> Function(
  File made,
  String name,
  String? original,
);

/// Boards and written pages are saved with this many pixels to a page unit: a
/// PDF's page (1000 units) at 300 dots to the inch, for A4.
const double _sharpness = 2.5;

/// Older graphics chips draw no bigger pictures than this.
const double _largest = 4096;

/// A page of the board as a picture (PNG).
Future<void> writeBoardPicture(
  BoardPage page,
  ImageLibrary images,
  File to,
) async {
  final picture = await _boardPicture(page, images);
  try {
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    await to.writeAsBytes(png!.buffer.asUint8List());
  } finally {
    picture.dispose();
  }
}

/// Every page of the board, in a new PDF.
Future<void> writeBoardPdf(
  BoardDocument board,
  ImageLibrary images,
  File to,
) async {
  final pages = [for (var i = 0; i < board.pageCount; i++) board.pageAt(i)];
  await _withPdf(null, to, (pdf) async {
    for (final (i, page) in pages.indexed) {
      // Board units are 96 to the inch, a PDF's are 72; PDFs end at 200 inches.
      final area = _boardArea(page);
      final points = area.size * math.min(0.75, 14400 / area.longestSide);
      final picture = await _boardPicture(page, images);
      try {
        await pdf.addPage(points);
        await pdf.draw(
          i,
          const Rect.fromLTRB(0, 0, 1, 1),
          picture,
          seeThrough: false,
        );
      } finally {
        picture.dispose();
      }
    }
  });
}

/// The PDF or PowerPoint of [session] with what is written on it, as a new
/// file.
Future<void> writeWithNotes(
  OpenDocument session,
  ImageLibrary images,
  File to,
) async {
  if (session is SlideSession) {
    final pictures = <int, SlidePicture>{};
    for (var i = 0; i < session.count; i++) {
      final (:picture, :part) =
          await _written(session.itemsOn(i), session.slideRect, images) ??
          (picture: null, part: Rect.zero);
      if (picture == null) continue;
      final png = await picture.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      pictures[i] = (png: png!.buffer.asUint8List(), part: part);
    }
    return _writeSlides(session.path, pictures, to.path);
  }
  final pages = (session as PdfSession).layout.pages;
  final items = session.content.items;
  await _withPdf(session.path, to, (pdf) async {
    for (final (i, page) in pages.indexed) {
      final written = await _written(items, page, images);
      if (written == null) continue;
      try {
        await pdf.draw(i, written.part, written.picture);
      } finally {
        written.picture.dispose();
      }
    }
  });
}

/// Away from the screen's thread. On its own, because what runs there takes
/// along everything around it, and an [ImageLibrary] cannot go.
Future<void> _writeSlides(
  String from,
  Map<int, SlidePicture> pictures,
  String to,
) => Isolate.run(
  () => File(to)
      .writeAsBytesSync(addToSlides(File(from).readAsBytesSync(), pictures)),
);

/// Something is written on it.
bool hasNotes(OpenDocument session) => session is SlideSession
    ? Iterable<int>.generate(session.count)
          .any((i) => session.itemsOn(i).isNotEmpty)
    : session.content.items.isNotEmpty;

Future<void> _withPdf(
  String? from,
  File to,
  Future<void> Function(PdfWriter pdf) work,
) async {
  await readyPdfium();
  final pdf = await PdfWriter.open(from, scratch: to.parent);
  try {
    await work(pdf);
    await pdf.save(to.path);
  } finally {
    await pdf.close();
  }
}

/// What is written on [page], with a margin around it.
Rect _boardArea(BoardPage page) {
  final items = page.content.items;
  return items.isEmpty
      ? const Rect.fromLTWH(0, 0, 1280, 800)
      : _boundsOf(items).inflate(40);
}

Future<ui.Image> _boardPicture(BoardPage page, ImageLibrary images) {
  final area = _boardArea(page);
  return pictureOf(
    page.content.items,
    area,
    math.min(_sharpness, _largest / area.longestSide),
    under: page.background.paint,
    images: images,
  );
}

/// What is written on the part [page] of the paper, and which part of it that
/// covers (in fractions); null when nothing is.
Future<({ui.Image picture, Rect part})?> _written(
  List<BoardItem> items,
  Rect page,
  ImageLibrary images,
) async {
  final on = [
    for (final item in items)
      if (item.bounds.overlaps(page)) item,
  ];
  if (on.isEmpty) return null;
  final area = _boundsOf(on).inflate(2).intersect(page);
  final scale = math.min(_sharpness, _largest / area.longestSide);
  final picture = await pictureOf(on, area, scale, images: images);
  // The picture is whole pixels: it reaches a little further than its area.
  final covered =
      Offset(area.left, area.top) &
      Size(picture.width / scale, picture.height / scale);
  return (
    picture: picture,
    part: Rect.fromLTRB(
      (covered.left - page.left) / page.width,
      (covered.top - page.top) / page.height,
      (covered.right - page.left) / page.width,
      (covered.bottom - page.top) / page.height,
    ),
  );
}

Rect _boundsOf(List<BoardItem> items) =>
    items.map((i) => i.bounds).reduce((a, b) => a.expandToInclude(b));

/// Makes a file with [write], then asks where to keep it. Speaks up only when
/// that went wrong, or when they did not choose the place themselves.
Future<void> saveCopy(
  BuildContext context, {
  required String name,
  required Future<void> Function(File to) write,
  FileKeeper keep = keepOnDevice,
  String? original,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const PopScope(
      canPop: false,
      child: LookDialog(
        key: ValueKey('saving'),
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Flexible(child: Text('Getting the file ready…')),
          ],
        ),
      ),
    ),
  );
  Directory? folder;
  try {
    final File made;
    try {
      folder = await (await getTemporaryDirectory()).createTemp('save');
      made = File('${folder.path}/copy');
      await write(made);
    } finally {
      navigator.pop();
    }
    final told = await keep(made, name, original);
    if (told != null) say(told);
  } catch (e) {
    debugPrint('Boarded: could not save $name ($e).');
    say('That could not be saved.');
  } finally {
    await folder?.delete(recursive: true).catchError((_) => folder!);
  }
}

/// "Board 2026-12-26.pdf".
String boardFileName(String extension) =>
    'Board ${clock.now().toIso8601String().substring(0, 10)}.$extension';

/// "lesson.pdf" is saved as "lesson (with writing).pdf".
String writtenFileName(String name) {
  final dot = name.lastIndexOf('.');
  return '${name.substring(0, dot)} (with writing)${name.substring(dot)}';
}

const _storage = MethodChannel('boarded/storage');

/// Android and computers ask where; on an iPhone or iPad it goes to Boarded's
/// folder in the Files app. Gives what must still be said: nothing when it is
/// saved where they chose.
Future<String?> keepOnDevice(File made, String name, String? original) async {
  if (Platform.isAndroid) {
    return _storage.invokeMethod<String>('saveAs', {
      'file': made.path,
      'name': name,
    });
  }
  if (Platform.isIOS) {
    final folder = await getApplicationDocumentsDirectory();
    await made.copy(freePath('${folder.path}/$name'));
    return 'Saved. It is in the Files app, in the Boarded folder.';
  }
  final ending = name.substring(name.lastIndexOf('.'));
  final place = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(
        label: ending.substring(1).toUpperCase(),
        extensions: [ending.substring(1)],
      ),
    ],
  );
  if (place == null) return null;
  var to = place.path;
  final named = to.toLowerCase().endsWith(ending.toLowerCase());
  if (!named) to += ending;
  // Windows and macOS ask before replacing a file, if it is the one they saw.
  if (!named || Platform.isLinux) to = freePath(to);
  if (original != null &&
      File(to).existsSync() &&
      FileSystemEntity.identicalSync(to, original)) {
    return 'Not saved: that is the file you are writing on. '
        'Choose another name.';
  }
  await made.copy(to);
  return null;
}

/// [path], or with a number behind the name when that is taken.
String freePath(String path) {
  final dot = path.lastIndexOf('.');
  var free = path;
  for (var n = 2; File(free).existsSync(); n++) {
    free = '${path.substring(0, dot)} ($n)${path.substring(dot)}';
  }
  return free;
}
