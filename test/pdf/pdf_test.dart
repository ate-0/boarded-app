import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/pdf/page_button.dart';
import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/app.dart';
import 'package:boarded/board/actions_menu.dart';
import 'package:boarded/board/board_document.dart';
import 'package:boarded/board/page_switcher.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/pdf/pdf_layout.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_pages.dart';
import 'package:boarded/pdf/pdf_session.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/tools/toolbar.dart';
import 'package:boarded/widgets/controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_pdf.dart';

late Directory temp;
late String lesson, worksheet;

String writePdf(String name, String contents) {
  final f = File('${temp.path}/$name')..writeAsStringSync(contents);
  return f.path;
}

Stroke line(double y) => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 3,
  points: [Offset(100, y), Offset(400, y)],
);

class Rig {
  final store = MemoryBoardStore();
  final notes = MemoryPdfNotesStore();
  late final library = MemoryPdfLibrary(onDevice: [lesson, worksheet]);
  final opened = <FakePdf>[];
  final paths = <String>[];

  /// A slow device: files open when this is done.
  Future<void>? slow;
}

/// Lets real file work (fingerprints) finish between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<Rig> pumpApp(
  WidgetTester tester, {
  SettingsStore? settings,
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final rig = Rig();
  await tester.pumpWidget(
    BoardedApp(
      store: rig.store,
      settings: settings ?? MemorySettingsStore(),
      pdfLibrary: rig.library,
      pdfNotes: rig.notes,
      pdfOpener: (path) async {
        final pdf = FakePdf();
        rig.opened.add(pdf);
        rig.paths.add(path);
        await rig.slow;
        return pdf;
      },
    ),
  );
  await tester.pump();
  return rig;
}

Future<void> action(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('actions-handle')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> drawAt(WidgetTester tester, double x, double y) async {
  final g = await tester.startGesture(Offset(x, y));
  await g.moveTo(Offset(x + 60, y));
  await g.moveTo(Offset(x + 120, y + 5));
  await g.up();
  await tester.pump();
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-pdf-test');
    lesson = writePdf('Lesson 4.pdf', '%PDF-1.4 lesson');
    worksheet = writePdf('Worksheet.pdf', '%PDF-1.4 worksheet');
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  group('layout and pages', () {
    test('pages are stacked one under the other, all the same width', () {
      final layout = PdfLayout(const [Size(600, 800), Size(800, 600)]);
      expect(
        layout.pages[0],
        const Rect.fromLTWH(0, 0, 1000, 1000 * 800 / 600),
      );
      expect(layout.pages[1].top, layout.pages[0].bottom + layout.gap);
      expect(layout.pages[1].height, closeTo(750, 1e-9));
      expect(layout.visible(Rect.fromLTWH(0, 1400, 1000, 50)).toList(), [1]);
      expect(layout.pageAt(10), 0);
      expect(layout.pageAt(1500), 1);
    });

    test('a page is drawn as sharp as needed, once', () async {
      final pdf = FakePdf(pages: 4);
      final pages = PdfPageImages(pdf);
      expect(pages.imageFor(0, 500), isNull);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(pdf.renders, [(0, 960)]);
      expect(pages.imageFor(0, 300)!.width, 960, reason: 'sharp enough');
      expect(pdf.renders, hasLength(1));
      pages.imageFor(0, 2000);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(pdf.renders, [(0, 960), (0, 2400)]);
      pages.dispose();
    });
  });

  group('notes on a PDF', () {
    test('are saved per PDF and come back, wherever the file is', () async {
      final notes = MemoryPdfNotesStore();
      final first = await PdfSession.open(
        lesson,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      expect(first.restoredView, isFalse);
      first.content.add(line(100));
      await first.close();
      expect(notes.saved, hasLength(1));

      final copy = writePdf('copy of lesson.pdf', '%PDF-1.4 lesson');
      final again = await PdfSession.open(
        copy,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      expect(again.content.items.single, isA<Stroke>());
      expect(again.restoredView, isTrue);
      await again.close();
    });

    test('notes are saved as before, encoding only what is new', () async {
      final notes = MemoryPdfNotesStore();
      final s = await PdfSession.open(
        lesson,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      for (var i = 0; i < 50; i++) {
        s.content.add(line(100.0 + i));
      }
      expect(s.encode(), jsonEncode(s.toJson()));
      final before = BoardDocument.debugItemsEncoded;
      s.content.add(line(500));
      await s.flush();
      expect(BoardDocument.debugItemsEncoded, before + 1);
      expect(notes.saved.values.single, jsonDecode(jsonEncode(s.toJson())));
      await s.close();
    });

    test('a PDF never written on gets no notes file', () async {
      final notes = MemoryPdfNotesStore();
      final s = await PdfSession.open(
        worksheet,
        opener: (_) async => FakePdf(),
        notes: notes,
      );
      await s.close();
      expect(notes.saved, isEmpty);
    });

    test('the device scan finds PDFs, newest first, not in hidden folders', () {
      final root = Directory('${temp.path}/scan')..createSync();
      Directory('${root.path}/Class 7/Maths').createSync(recursive: true);
      Directory('${root.path}/.cache').createSync();
      File('${root.path}/Class 7/Maths/old.pdf')
        ..writeAsStringSync('x')
        ..setLastModifiedSync(DateTime(2024));
      File('${root.path}/Class 7/new.PDF').writeAsStringSync('x');
      File('${root.path}/.cache/hidden.pdf').writeAsStringSync('x');
      File('${root.path}/notes.txt').writeAsStringSync('x');
      final found = <String, DateTime>{};
      findPdfs([root.path]).forEach(found.addAll);
      expect(newestFirst(found).map((e) => e.name), ['new.PDF', 'old.pdf']);
    });

    test('the device scan has no limits and reads what WhatsApp keeps', () {
      final root = Directory('${temp.path}/whole')..createSync();
      void add(String path) => File('${root.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      for (var i = 0; i < 450; i++) {
        add('Many/$i.pdf');
      }
      add('a/b/c/d/e/f/g/h/i/deep.pdf');
      add('Android/media/com.whatsapp/Documents/homework.pptx');
      add('Android/data/com.app/hidden.pdf');
      add('data/mine.pdf'); // an ordinary folder that is only called so
      add(r'$RECYCLE.BIN/S-1-5/deleted.pdf'); // on sticks used with Windows
      final names = [
        // The same folder twice, as Documents and the home folder are.
        for (final folder in findPdfs([root.path, '${root.path}/Many']))
          for (final path in folder.keys) PdfEntry(path).name,
      ];
      expect(names, hasLength(453));
      expect(names, containsAll(['deep.pdf', 'homework.pptx', 'mine.pdf']));
    });

    test('a copy from a stick takes the place of the one before', () async {
      final folder = Directory('${temp.path}/from-drive');
      for (final name in ['one.pdf', 'two.pdf']) {
        final on = File('${temp.path}/$name')..writeAsStringSync(name);
        final copy = await copyInto(folder, on.path);
        expect(File(copy).readAsStringSync(), name);
        expect(folder.listSync().single.path, copy);
        expect(PdfEntry(copy).name, name);
      }
    });
  });

  group('PDF mode', () {
    testWidgets('on a phone in split screen every button of the file chooser '
        'can be reached', (tester) async {
      await pumpApp(tester, size: const Size(400, 800));
      await action(tester, 'action-split-left');
      await settle(tester);
      final side = tester.getRect(find.byKey(const ValueKey('pdf-picker')));
      for (final key in ['pdf-open-file', 'pdf-names']) {
        final button = tester.getRect(find.byKey(ValueKey(key)));
        expect(side.expandToInclude(button), side, reason: key);
      }
      await tester.tap(find.byKey(const ValueKey('pdf-names')));
      await settle(tester);
      expect(find.byTooltip('Show pictures'), findsOneWidget);
    });

    testWidgets('a file on a stick opens from its copy, once', (tester) async {
      final rig = await pumpApp(tester);
      rig.library.copies = {lesson: worksheet};
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      rig.paths.clear(); // the small pictures
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsOneWidget);
      expect(rig.paths, [worksheet]);
      expect(rig.library.recentPaths, [lesson], reason: 'listed as it was');
    });

    testWidgets('a slow file: a box says so and stops every other press; '
        'its X stops the file, and another one can be opened', (tester) async {
      final rig = await pumpApp(tester);
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      final box = find.byKey(const ValueKey('loading'));
      final pane = find.byKey(const ValueKey('pdf-pane'));
      final first = Completer<void>(), second = Completer<void>();
      rig.paths.clear(); // the small pictures

      rig.slow = first.future;
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(box, findsOneWidget);
      expect(find.text('Loading, wait…'), findsOneWidget);
      await settle(tester);
      for (final key in ['pdf-tile-1', 'pdf-picker-close', 'actions-handle']) {
        await tester.tap(find.byKey(ValueKey(key)), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(rig.paths, [lesson]);
      expect(find.text('Quick actions'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('loading-stop')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(box, findsNothing);
      final late = rig.opened.last;
      rig.slow = second.future;
      await tester.tap(find.byKey(const ValueKey('pdf-tile-1')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);

      // The first one arrives after all: it is let go, the box stays.
      first.complete();
      await settle(tester);
      expect(late.disposed, isTrue);
      expect(box, findsOneWidget);
      expect(pane, findsNothing);

      second.complete();
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(box, findsNothing);
      expect(pane, findsOneWidget);
      expect(rig.paths, [lesson, worksheet]);
      expect(rig.library.recentPaths, [worksheet]);
    });

    testWidgets(
      'a file that cannot be opened: the box goes, a message says so',
      (tester) async {
        final rig = await pumpApp(tester);
        await action(tester, 'action-pdf-mode');
        await settle(tester);
        final broken = Completer<void>();
        rig.slow = broken.future;
        await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
        await settle(tester);
        broken.completeError('broken');
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('loading')), findsNothing);
        expect(find.text('That PDF could not be opened.'), findsOneWidget);
        expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
      },
    );

    testWidgets('the Open row: the same button again asks for another file, '
        'another button moves the file, and from the board it comes back', (
      tester,
    ) async {
      final rig = await pumpApp(tester);
      final pane = find.byKey(const ValueKey('pdf-pane'));
      final picker = find.byKey(const ValueKey('pdf-picker'));
      await action(tester, 'action-split-right'); // the file on the left
      await settle(tester);
      expect(tester.getRect(picker).left, lessThan(100));
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await settle(tester);
      expect(tester.getRect(pane).left, lessThan(100));
      await drawAt(tester, 300, 300);

      await action(tester, 'action-split-left');
      await settle(tester);
      expect(tester.getRect(pane).left, greaterThan(500));
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(tester.getSize(pane).width, 1280);

      // Straight to the board and back: the writing is there.
      await action(tester, 'action-board');
      expect(pane, findsNothing);
      rig.paths.clear();
      await tester.tap(find.byKey(const ValueKey('actions-handle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-pdf-mode')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(rig.paths, [lesson]);
      expect(pane, findsOneWidget);
      expect(
        tester.widget<PdfPane>(find.byType(PdfPane)).session.content.items,
        hasLength(1),
      );

      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(pane, findsNothing);
      expect(picker, findsOneWidget);
      // Another file was asked for: the old one does not come back.
      await action(tester, 'action-board');
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(picker, findsOneWidget);
      expect(pane, findsNothing);
    });

    testWidgets('the old PDF buttons come back in Settings, and are kept', (
      tester,
    ) async {
      final settings = MemorySettingsStore();
      await pumpApp(tester, settings: settings);
      await tester.tap(find.byKey(const ValueKey('actions-handle')));
      await tester.pumpAndSettle();
      expect(find.byType(OpenRow), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab-settings')));
      await tester.pumpAndSettle();
      final old = find.byKey(const ValueKey('old-pdf-buttons'));
      await tester.ensureVisible(old);
      await tester.tap(old);
      await tester.pumpAndSettle();
      expect(settings.values['oldPdfButtons'], isTrue);

      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, settings: settings);
      await action(tester, 'action-split-left');
      await settle(tester);
      expect(find.byType(OpenRow), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await settle(tester);
      final pane = find.byKey(const ValueKey('pdf-pane'));
      await action(tester, 'action-split-swap');
      expect(tester.getRect(pane).left, lessThan(100));
      await action(tester, 'action-pdf-other');
      await settle(tester);
      expect(pane, findsNothing);
    });

    testWidgets('the picker shows the PDFs; one opens with the same tools', (
      tester,
    ) async {
      final rig = await pumpApp(tester);
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
      expect(find.text('Lesson 4.pdf'), findsOneWidget);
      expect(find.text('Worksheet.pdf'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsOneWidget);
      expect(rig.library.recentPaths, [lesson]);

      await drawAt(tester, 400, 300); // the pen, on the PDF
      await tester.pump(const Duration(milliseconds: 1200));
      await settle(tester);
      final saved = rig.notes.saved.values.single;
      expect((saved['items'] as List).single['type'], 'stroke');
      expect(rig.store.saves, 0, reason: 'the board is untouched');

      await action(tester, 'action-board');
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsNothing);
      // The open PDF and the picker's thumbnails are all let go.
      expect(rig.opened.every((pdf) => pdf.disposed), isTrue);
    });

    testWidgets(
      'full PDF mode: no tools over the chooser; they come with a PDF',
      (tester) async {
        await pumpApp(tester);
        await action(tester, 'action-pdf-mode');
        await settle(tester);
        expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
        expect(find.byKey(const ValueKey('tool-pen')), findsNothing);
        expect(find.byType(ZoomPill), findsNothing);
        expect(find.byType(UndoRedoPill), findsNothing);
        // The chooser takes the room the toolbar had.
        expect(
          tester.getTopLeft(find.text('Choose a PDF or PowerPoint')).dx,
          lessThan(40),
        );

        await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
        await settle(tester);
        expect(find.byKey(const ValueKey('tool-pen')), findsOneWidget);
        expect(find.byType(ZoomPill), findsOneWidget);
        expect(find.byType(UndoRedoPill), findsOneWidget);

        await action(tester, 'action-pdf-mode');
        await settle(tester);
        expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
        expect(find.byKey(const ValueKey('tool-pen')), findsNothing);
      },
    );

    testWidgets(
      'the chooser shows names instead of pictures, and keeps to it',
      (tester) async {
        final settings = MemorySettingsStore();
        final rig = await pumpApp(tester, settings: settings);
        await action(tester, 'action-pdf-mode');
        await settle(tester);
        final drawn = rig.opened.length;
        expect(drawn, greaterThan(0), reason: 'pictures are drawn');
        final button = find.byKey(const ValueKey('pdf-names'));
        final close = find.byKey(const ValueKey('pdf-picker-close'));
        expect(
          tester.getCenter(button).dx,
          closeTo(tester.getCenter(close).dx - 48, 1),
        );
        await tester.tap(button);
        await settle(tester);
        expect(find.byType(GridView), findsNothing);
        expect(find.text('Lesson 4.pdf'), findsOneWidget);
        expect(settings.values['fileNames'], isTrue);

        // Split screen has no X: the button is in the same corner.
        await tester.pumpWidget(const SizedBox());
        final again = await pumpApp(tester, settings: settings);
        await action(tester, 'action-split-left');
        await settle(tester);
        expect(find.byType(GridView), findsNothing, reason: 'kept');
        expect(
          again.opened,
          isEmpty,
          reason: 'no file is opened for a picture',
        );
        expect(close, findsNothing);
        expect(tester.getRect(button).right, closeTo(1280 - 24, 1));
        await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
        await settle(tester);
        expect(find.byKey(const ValueKey('pdf-pane')), findsOneWidget);
      },
    );

    testWidgets('full PDF mode: keys do not change the hidden board while '
        'the chooser shows', (tester) async {
      final rig = await pumpApp(tester);
      await drawAt(tester, 200, 300);
      await drawAt(tester, 200, 400);
      await tester.pump(const Duration(milliseconds: 1200));
      int boardItems() =>
          (((rig.store.saved!['pages'] as List).first as Map)['items'] as List)
              .length;
      expect(boardItems(), 2);

      Future<void> press(LogicalKeyboardKey key, {bool shift = false}) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(key);
        if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      await action(tester, 'action-pdf-mode');
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-picker')), findsOneWidget);
      await press(LogicalKeyboardKey.keyZ);
      await press(LogicalKeyboardKey.keyZ);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump(const Duration(milliseconds: 1200));
      await settle(tester);

      await action(tester, 'action-board');
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(boardItems(), 2, reason: 'nothing undone behind the chooser');
      // On the board the keys work as before.
      await press(LogicalKeyboardKey.keyZ);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(boardItems(), 1);
      await press(LogicalKeyboardKey.keyZ, shift: true);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(boardItems(), 2);
    });

    for (final size in const [Size(1280, 800), Size(1000, 600)]) {
      for (final place in BarPlace.values) {
        for (final side in ['left', 'right']) {
          testWidgets('split screen on $size, board $side, bar ${place.name}: '
              'the tools lie on the board until a file is open', (
            tester,
          ) async {
            final settings = MemorySettingsStore({'barPlace': place.name});
            await pumpApp(tester, settings: settings, size: size);
            await action(tester, 'action-split-$side');
            await settle(tester);
            Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
            Rect bar() => tester.getRect(find.byType(Toolbar));
            void nothingOverlaps(List<Rect> all) {
              for (var i = 0; i < all.length; i++) {
                for (var j = 0; j < i; j++) {
                  expect(all[i].overlaps(all[j]), isFalse, reason: '$j $i');
                }
              }
            }

            nothingOverlaps([
              rect('pdf-picker'),
              bar(),
              tester.getRect(find.byType(ZoomPill)),
              tester.getRect(find.byType(UndoRedoPill)),
              tester.getRect(find.byType(PageSwitcher)),
            ]);
            // Its panels stay on the screen.
            await tester.tap(find.byKey(const ValueKey('tool-more')));
            await tester.pumpAndSettle();
            final screen = Offset.zero & size;
            expect(rect('panel-more').expandToInclude(screen), screen);
            await tester.tap(find.byKey(const ValueKey('tool-more')));
            await tester.pumpAndSettle();

            // With a file open the bar goes back to its place on the screen.
            await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
            await settle(tester);
            expect(switch (place) {
              BarPlace.left => bar().left,
              BarPlace.right => size.width - bar().right,
              BarPlace.bottom => (bar().center.dx - size.width / 2).abs(),
            }, place == BarPlace.bottom ? 0 : 12);
            nothingOverlaps([
              bar(),
              for (final e in find.byType(ZoomPill).evaluate())
                tester.getRect(find.byWidget(e.widget)),
              tester.getRect(find.byType(UndoRedoPill)),
              tester.getRect(find.byType(PageSwitcher)),
              tester.getRect(find.byType(PdfPageButton)),
            ]);
          });
        }
      }
    }

    for (final side in ['left', 'right']) {
      testWidgets('split screen, board $side: each side has its own zoom', (
        tester,
      ) async {
        await pumpApp(tester);
        await action(tester, 'action-split-$side');
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
        await settle(tester);
        final pane = tester.getRect(find.byKey(const ValueKey('pdf-pane')));
        // The number shown on the PDF's side, or on the board's.
        Finder pill({required bool pdf}) => find
            .byWidgetPredicate((w) => w is ZoomPill)
            .at(
              tester
                  .widgetList(find.byType(ZoomPill))
                  .toList()
                  .indexWhere(
                    (w) =>
                        pane.contains(tester.getCenter(find.byWidget(w))) ==
                        pdf,
                  ),
            );
        double zoom({required bool pdf}) =>
            tester.widget<ZoomPill>(pill(pdf: pdf)).zoom;
        final fitted = zoom(pdf: true);
        expect(zoom(pdf: false), 1);

        Future<void> pinchIn(Offset middle) async {
          const near = Offset(40, 0), far = Offset(80, 0);
          final a = await tester.startGesture(middle - far, pointer: 21);
          final b = await tester.startGesture(middle + far, pointer: 22);
          await a.moveTo(middle - near);
          await b.moveTo(middle + near);
          await a.up();
          await b.up();
          await tester.pumpAndSettle();
        }

        final board = Offset(1280 - pane.center.dx, 400);
        await pinchIn(pane.center);
        final smaller = zoom(pdf: true);
        expect(smaller, lessThan(fitted));
        expect(zoom(pdf: false), 1, reason: 'the board does not follow');

        await pinchIn(board);
        expect(zoom(pdf: false), closeTo(0.5, 0.01));
        expect(zoom(pdf: true), smaller, reason: 'nor does the PDF');

        // Each button puts its own side back.
        await tester.tap(pill(pdf: false));
        await tester.pumpAndSettle();
        expect(zoom(pdf: false), 1);
        expect(zoom(pdf: true), smaller);
        await tester.tap(pill(pdf: true));
        await tester.pumpAndSettle();
        expect(zoom(pdf: true), closeTo(fitted, 1e-9));
        expect(zoom(pdf: false), 1);
      });
    }

    testWidgets('"Open a PDF..." opens a file from the system dialog', (
      tester,
    ) async {
      final rig = await pumpApp(tester);
      rig.library.picked = worksheet;
      await action(tester, 'action-pdf-mode');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('pdf-open-file')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pdf-pane')), findsOneWidget);
      expect(rig.library.recentPaths, [worksheet]);
    });

    testWidgets(
      'split screen: board on one side, PDF on the other, a divider between',
      (tester) async {
        final rig = await pumpApp(tester);
        await action(tester, 'action-split-left');
        await settle(tester);
        final picker = tester.getRect(find.byKey(const ValueKey('pdf-picker')));
        expect(picker.left, greaterThan(600));
        await tester.tap(find.byKey(const ValueKey('pdf-tile-1')));
        await settle(tester);
        final pane = find.byKey(const ValueKey('pdf-pane'));
        expect(tester.getRect(pane).left, greaterThan(600));

        await drawAt(tester, 200, 300); // board side
        await drawAt(tester, 900, 300); // PDF side
        await tester.pump(const Duration(milliseconds: 1200));
        await settle(tester);
        final board = (rig.store.saved!['pages'] as List).first as Map;
        expect(board['items'] as List, hasLength(1));
        expect((rig.notes.saved.values.single['items'] as List), hasLength(1));

        // Undo goes to the side touched last: the PDF.
        await tester.tap(find.byKey(const ValueKey('undo')));
        await tester.pump(const Duration(milliseconds: 1200));
        await settle(tester);
        expect(rig.notes.saved.values.single['items'] as List, isEmpty);
        expect(
          ((rig.store.saved!['pages'] as List).first as Map)['items'] as List,
          hasLength(1),
        );

        final before = tester.getRect(pane).left;
        await tester.drag(
          find.byKey(const ValueKey('split-divider')),
          const Offset(-120, 0),
        );
        await tester.pump();
        expect(tester.getRect(pane).left, closeTo(before - 120, 2));
        await tester.pump();
        // The PDF stays centred in its part, and fits it at most.
        final view = tester
            .widget<PdfPane>(find.byType(PdfPane))
            .session
            .viewport;
        final width = tester.getRect(pane).width;
        expect(view.scale, lessThanOrEqualTo(width / 1000 + 1e-9));
        expect(view.offset.dx, closeTo((width - 1000 * view.scale) / 2, 0.5));

        // The hand moves the PDF only up and down.
        await tester.tap(find.byKey(const ValueKey('tool-hand')));
        await tester.pump();
        final was = view.offset;
        await tester.dragFrom(
          tester.getRect(pane).center,
          const Offset(80, 50),
        );
        await tester.pump();
        expect(view.offset.dx, closeTo(was.dx, 0.5));
        expect(view.offset.dy, closeTo(was.dy + 50, 1));

        await action(tester, 'action-split-right');
        expect(tester.getRect(pane).left, lessThan(100));
      },
    );
  });

  test('page images are real images', () async {
    final image = await FakePdf().renderPage(0, 120);
    expect((image.width, image.height), (120, 160));
    expect(image, isA<ui.Image>());
  });
}
