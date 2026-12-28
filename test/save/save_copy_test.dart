// Saving copies: the board as a picture and a PDF, and writing on PDFs and
// PowerPoints. Real files, opened again to look for the ink.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:boarded/board/board_document.dart';
import 'package:boarded/board/page_background.dart';
import 'package:boarded/document/document_source.dart';
import 'package:boarded/drawing/image_library.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_session.dart';
import 'package:boarded/save/pdf_writer.dart';
import 'package:boarded/save/save_copy.dart';
import 'package:boarded/slides/slide_source.dart';
import 'package:boarded/slides/slide_session.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const red = Color(0xFFFF0000);

late Directory temp;
final images = ImageLibrary(null);

/// A red square, 60 page units wide, around [at].
ShapeItem mark(Offset at) => ShapeItem(
  kind: ShapeKind.rectangle,
  a: at - const Offset(30, 30),
  b: at + const Offset(30, 30),
  color: red,
  width: 4,
  fill: red,
);

/// A PDF of one page, 200 by 400 points, with [extra] page settings.
File plainPdf(String name, String extra) {
  final out = StringBuffer('%PDF-1.4\n');
  final at = <int>[];
  for (final (i, body) in [
    '<</Type/Catalog/Pages 2 0 R>>',
    '<</Type/Pages/Kids[3 0 R]/Count 1>>',
    '<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 400]$extra/Contents 4 0 R'
        '/Resources<<>>>>',
    // Moved and grown, and not put back: what comes after must not follow.
    '<</Length 28>>stream\n0 0 1 rg 3 0 0 3 5 5 cm    \nendstream',
  ].indexed) {
    at.add(out.length);
    out.write('${i + 1} 0 obj$body endobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 5\n0000000000 65535 f \n');
  for (final a in at) {
    out.write('${'$a'.padLeft(10, '0')} 00000 n \n');
  }
  out.write('trailer<</Size 5/Root 1 0 R>>\nstartxref\n$xref\n%%EOF');
  return File('${temp.path}/$name')..writeAsStringSync('$out');
}

Future<PdfSession> openPdf(String path) =>
    PdfSession.open(path, opener: openDocument, notes: MemoryPdfNotesStore());

/// Where the red is on page [index] of [source], in fractions of the page.
Future<Rect?> redOn(DocumentSource source, int index) async {
  const wide = 500;
  final image = await source.renderPage(index, wide);
  final data = (await image.toByteData())!;
  Rect? found;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < wide; x++) {
      final i = (y * wide + x) * 4;
      if (data.getUint8(i) > 200 &&
          data.getUint8(i + 1) < 60 &&
          data.getUint8(i + 2) < 60) {
        final spot = Rect.fromLTWH(x / wide, y / image.height, 0, 0);
        found = found?.expandToInclude(spot) ?? spot;
      }
    }
  }
  image.dispose();
  return found;
}

void expectNear(Offset got, Offset want, String why) =>
    expect((got - want).distance, lessThan(0.006), reason: '$why: $got');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-save');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => temp.path,
        );
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  group('writing on a PDF', () {
    test(
      'lands where it was drawn, also on turned and cropped pages',
      () async {
        for (final (name, extra) in const [
          ('plain', ''),
          ('turned', '/Rotate 90'),
          ('upside', '/Rotate 180'),
          ('back', '/Rotate 270'),
          ('cropped', '/CropBox[20 40 180 300]'),
          ('both', '/CropBox[20 40 180 300]/Rotate 90'),
        ]) {
          final file = plainPdf('$name.pdf', extra);
          final before = file.readAsBytesSync();
          final session = await openPdf(file.path);
          final page = session.layout.pages.single;
          session.content.add(mark(const Offset(250, 100)));
          final copy = File('${temp.path}/$name-copy.pdf');
          await writeWithNotes(session, images, copy);
          await session.close();

          final again = await openDocument(copy.path);
          expect(again.pageSizes, session.source.pageSizes, reason: name);
          final red = (await redOn(again, 0))!;
          expectNear(red.center, Offset(0.25, 100 / page.height), name);
          expect(red.width, closeTo(0.064, 0.006), reason: name);
          await again.dispose();
          expect(file.readAsBytesSync(), before, reason: 'the lesson itself');
        }
      },
    );

    test('is on its own page; the pages keep what they showed', () async {
      final session = await openPdf('test/pdf/data/worksheet.pdf');
      final pages = session.layout.pages;
      expect(pages.length, greaterThan(1));
      session.content.add(mark(pages[1].center));
      final copy = File('${temp.path}/worksheet-copy.pdf');
      await writeWithNotes(session, images, copy);
      final again = await openDocument(copy.path);
      expect(again.pageSizes, session.source.pageSizes);
      expect(await redOn(again, 0), isNull);
      expectNear((await redOn(again, 1))!.center, const Offset(.5, .5), '');

      // The first page is the same picture as before.
      final a = await session.source.renderPage(0, 400);
      final b = await again.renderPage(0, 400);
      expect(
        (await a.toByteData())!.buffer.asUint8List(),
        (await b.toByteData())!.buffer.asUint8List(),
      );
      await again.dispose();
      await session.close();
    });

    test('more than fits in memory goes through the disk', () async {
      final folder = temp.createTempSync('parts');
      final pdf = await PdfWriter.open(null, scratch: folder);
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(red, ui.BlendMode.src);
      final big = await recorder.endRecording().toImage(3500, 3500); // 49 MB
      for (var i = 0; i < 7; i++) {
        await pdf.addPage(const Size(100, 100));
        await pdf.draw(i, const Rect.fromLTRB(0, 0, .5, .5), big);
      }
      expect(folder.listSync(), hasLength(1), reason: 'only the newest part');
      final to = '${folder.path}/whole.pdf';
      await pdf.save(to);
      await pdf.close();
      expect(File(to).lengthSync(), lessThan(5 << 20), reason: 'packed');
      final again = await openDocument(to);
      expect(again.pageSizes, hasLength(7));
      for (final i in const [0, 3, 6]) {
        expectNear((await redOn(again, i))!.center, const Offset(.25, .25), '');
      }
      await again.dispose();
    });
  });

  group('writing on a PowerPoint', () {
    test(
      'is a picture on the slide; the rest of the file is the same',
      () async {
        final files = Directory('test/slides/data')
            .listSync()
            .whereType<File>();
        for (final file in files) {
          final name = file.uri.pathSegments.last;
          final before = file.readAsBytesSync();
          final session = await SlideSession.open(
            file.path,
            opener: SlideSource.open,
            notes: MemoryPdfNotesStore(),
          );
          final last = session.count - 1, rect = session.slideRect;
          session.goTo(last);
          session.content.add(mark(Offset(700, rect.height * 0.8)));
          session.content.add(
            ImageItem(
              rect: const Rect.fromLTWH(20, 20, 40, 40),
              imageId: await images.add(
                File('packaging/linux/icons/64.png').readAsBytesSync(),
                'png',
              ),
            ),
          );
          final copy = File('${temp.path}/$name');
          await writeWithNotes(session, images, copy);
          expect(file.readAsBytesSync(), before);

          // And written on a second time, as a lesson used again.
          for (final from in [file.path, copy.path]) {
            final again = await SlideSource.open(from);
            expect(again.pageSizes, session.source.pageSizes);
            if (from == copy.path) {
              final red = (await redOn(again, last))!;
              expect(
                red.contains(const Offset(0.7, 0.8)),
                isTrue,
                reason: name,
              );
            }
            await again.dispose();
          }

          final old = ZipDecoder().decodeBytes(before);
          final now = ZipDecoder().decodeBytes(copy.readAsBytesSync());
          final names = {for (final f in old) f.name};
          expect(now.where((f) => !names.contains(f.name)), hasLength(1));
          final changed = [
            for (final f in old)
              if (!listEquals(f.readBytes(), now.findFile(f.name)!.readBytes()))
                f.name,
          ];
          expect(changed.length, lessThanOrEqualTo(3), reason: '$changed');
          await session.close();
        }
      },
    );

    test('a saved copy can be written on and saved again', () async {
      Future<File> write(String from, Offset at, String to) async {
        final session = await SlideSession.open(
          from,
          opener: SlideSource.open,
          notes: MemoryPdfNotesStore(),
        );
        session.content.add(mark(at));
        final file = File('${temp.path}/$to');
        await writeWithNotes(session, images, file);
        await session.close();
        return file;
      }

      final one = await write(
        'test/slides/data/text.pptx',
        const Offset(100, 100),
        'one.pptx',
      );
      final two = await write(one.path, const Offset(900, 400), 'two.pptx');
      final again = await SlideSource.open(two.path);
      final red = (await redOn(again, 0))!;
      expect(red.left, lessThan(0.1), reason: 'the first writing stays');
      expect(red.right, greaterThan(0.9));
      await again.dispose();
    });
  });

  group('the board', () {
    BoardDocument board() {
      final board = BoardDocument();
      board.currentPage.background.value = const PageBackground(
        colour: Color(0xFF00FF00),
      );
      board.currentPage.content
        ..add(mark(const Offset(1000, 1000)))
        ..add(mark(const Offset(1500, 1200)));
      return board..nextPage();
    }

    test('a page as a picture: what is written, on its paper', () async {
      final doc = board();
      final file = File('${temp.path}/page.png');
      await writeBoardPicture(doc.pageAt(0), images, file);
      final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
      final image = (await codec.getNextFrame()).image;
      // 560 by 260 with the squares, 4 for their line, 40 around it all.
      expect((image.width, image.height), (644 * 2.5, 344 * 2.5));
      final data = (await image.toByteData())!;
      int at(int x, int y) => data.getUint32((y * image.width + x) * 4);
      expect(at(5, 5), 0x00FF00FF);
      expect(at(180, 180), 0xFF0000FF);
    });

    test('a very big page still fits in one picture', () async {
      final doc = board();
      doc.pageAt(0).content.add(mark(const Offset(90000, 1000)));
      final file = File('${temp.path}/big.png');
      await writeBoardPicture(doc.pageAt(0), images, file);
      final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
      expect((await codec.getNextFrame()).image.width, 4096);
    });

    test('all pages as a PDF, the empty ones too', () async {
      final file = File('${temp.path}/board.pdf');
      await writeBoardPdf(board(), images, file);
      final again = await openDocument(file.path);
      expect(again.pageSizes, hasLength(2));
      expect(again.pageSizes[0].width, closeTo(644 * 0.75, 0.01));
      final red = (await redOn(again, 0))!;
      expect(red.left, closeTo(40 / 644, 0.01));
      expect(red.bottom, closeTo(1 - 40 / 344, 0.01));
      expect(await redOn(again, 1), isNull);
      await again.dispose();
    });
  });

  test('names: never over another file', () {
    expect(writtenFileName('My.lesson.pptx'), 'My.lesson (with writing).pptx');
    final path = '${temp.path}/taken.pdf';
    expect(freePath(path), path);
    File(path).createSync();
    expect(freePath(path), '${temp.path}/taken (2).pdf');
  });
}
