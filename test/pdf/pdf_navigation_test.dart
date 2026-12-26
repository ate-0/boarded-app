import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/pdf/page_button.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_pdf.dart';
import 'pdf_test.dart' show action, settle;

late Directory temp;
late String twelve;

/// The app with one 12-page PDF on the device.
Future<void> pumpApp(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: MemorySettingsStore(),
      pdfLibrary: MemoryPdfLibrary(onDevice: [twelve]),
      pdfNotes: MemoryPdfNotesStore(),
      pdfOpener: (path) async => FakePdf(pages: 12),
    ),
  );
  await tester.pump();
}

Future<void> openPdf(
  WidgetTester tester, {
  String mode = 'action-pdf-mode',
}) async {
  await action(tester, mode);
  await settle(tester);
  await tester.tap(find.byKey(const ValueKey('pdf-tile-0')));
  await settle(tester);
  await tester.pumpAndSettle();
}

PdfPaneState pane(WidgetTester tester) =>
    tester.state<PdfPaneState>(find.byType(PdfPane));

/// Where the top of [page] (from 0) is on screen.
double topOnScreen(WidgetTester tester, int page) {
  final session = pane(tester).widget.session;
  final view = session.viewport;
  return session.layout.pages[page].top * view.scale + view.offset.dy;
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-nav-test');
    twelve = (File(
      '${temp.path}/Twelve pages.pdf',
    )..writeAsStringSync('%PDF-1.4 twelve')).path;
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  test('page numbers are read in any digits, and only real pages', () {
    expect(parsePageNumber('3', 12), 3);
    expect(parsePageNumber('٣', 12), 3, reason: 'Arabic-Indic');
    expect(parsePageNumber('۷', 12), 7, reason: 'Eastern Arabic-Indic');
    expect(parsePageNumber('١٢', 12), 12);
    expect(parsePageNumber(' 7 ', 12), 7);
    expect(parsePageNumber('', 12), isNull);
    expect(parsePageNumber('0', 12), isNull);
    expect(parsePageNumber('13', 12), isNull);
    expect(parsePageNumber('abc', 12), isNull);
    expect(parsePageNumber('2.5', 12), isNull);
  });

  testWidgets('the button shows the page and moves', (tester) async {
    await pumpApp(tester);
    await openPdf(tester);
    expect(find.text('1 / 12'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('page-next')),
      findsNothing,
      reason: 'no "new page" in PDF mode',
    );
    await tester.tap(find.byKey(const ValueKey('pdf-page-next')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 12'), findsOneWidget);
    expect(topOnScreen(tester, 1), closeTo(32, 1));
    await tester.tap(find.byKey(const ValueKey('pdf-page-prev')));
    await tester.pumpAndSettle();
    expect(find.text('1 / 12'), findsOneWidget);
    expect(topOnScreen(tester, 0), closeTo(32, 1));
  });

  group('let go while moving, the pages', () {
    /// One finger with the hand, [dy] in 100 ms.
    Future<void> fling(WidgetTester tester, double dy) async {
      final from = Offset(640, dy < 0 ? 600 : 200);
      final g = await tester.createGesture(pointer: 50);
      await g.down(from, timeStamp: Duration.zero);
      for (var i = 1; i <= 10; i++) {
        await g.moveTo(
          from + Offset(0, dy * i / 10),
          timeStamp: Duration(milliseconds: 10 * i),
        );
      }
      await g.up(timeStamp: const Duration(milliseconds: 100));
      await tester.pump();
    }

    Future<double> y(WidgetTester tester, [int ms = 0]) async {
      if (ms > 0) await tester.pump(Duration(milliseconds: ms));
      return pane(tester).widget.session.viewport.offset.dy;
    }

    Future<void> open(WidgetTester tester) async {
      await pumpApp(tester);
      await openPdf(tester);
      await tester.tap(find.byKey(const ValueKey('tool-hand')));
      await tester.pump();
    }

    testWidgets('glide on, slower and slower, until a touch', (tester) async {
      await open(tester);
      await fling(tester, -200);
      final y0 = await y(tester);
      final y1 = await y(tester, 100), y2 = await y(tester, 100);
      expect(y1, lessThan(y0 - 50));
      expect(y2, lessThan(y1));
      expect(y1 - y2, lessThan(y0 - y1), reason: 'slowing down');
      final g = await tester.startGesture(const Offset(640, 400));
      final held = await y(tester);
      expect(await y(tester, 200), held);
      await g.up();
      await tester.pumpAndSettle();
      expect(await y(tester), held);
    });

    testWidgets('stop at the first and the last page', (tester) async {
      await open(tester);
      final top = await y(tester);
      await fling(tester, -100);
      await tester.pump(const Duration(milliseconds: 50));
      await fling(tester, 350);
      await tester.pumpAndSettle();
      expect(await y(tester), greaterThanOrEqualTo(top));
      pane(tester).showPage(11);
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await fling(tester, -350);
        await tester.pumpAndSettle();
      }
      final session = pane(tester).widget.session;
      final end =
          session.layout.bounds.height * session.viewport.scale +
          session.viewport.offset.dy;
      expect(end, greaterThan(-800), reason: 'only as far as it was dragged');
      final rest = await y(tester);
      await fling(tester, 100);
      await tester.pumpAndSettle();
      expect(await y(tester), greaterThan(rest + 150), reason: 'back again');
    });

    testWidgets('stay where they are when held still first, and on a board', (
      tester,
    ) async {
      await open(tester);
      final g = await tester.createGesture(pointer: 51);
      await g.down(const Offset(640, 600), timeStamp: Duration.zero);
      await g.moveTo(
        const Offset(640, 400),
        timeStamp: const Duration(milliseconds: 100),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await g.up(timeStamp: const Duration(milliseconds: 400));
      final still = await y(tester);
      expect(await y(tester, 100), still);
    });

    testWidgets('glide after two fingers moved them', (tester) async {
      await pumpApp(tester);
      await openPdf(tester); // the pen: one finger writes, two move
      final a = await tester.createGesture(pointer: 60);
      final b = await tester.createGesture(pointer: 61);
      await a.down(const Offset(600, 600));
      await b.down(const Offset(700, 600));
      for (var i = 1; i <= 10; i++) {
        final t = Duration(milliseconds: 10 * i);
        await a.moveTo(Offset(600, 600 - 20.0 * i), timeStamp: t);
        await b.moveTo(Offset(700, 600 - 20.0 * i), timeStamp: t);
      }
      const end = Duration(milliseconds: 100);
      await a.up(timeStamp: end);
      await b.up(timeStamp: end);
      await tester.pump();
      final y0 = await y(tester);
      expect(await y(tester, 100), lessThan(y0 - 50));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('Go to page', (tester) async {
    await pumpApp(tester);
    await openPdf(tester);
    await tester.tap(find.byKey(const ValueKey('pdf-page')));
    await tester.pumpAndSettle();
    expect(find.text('Go to page'), findsOneWidget);
    expect(find.text('of 12'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '99');
    await tester.tap(find.byKey(const ValueKey('pdf-goto-go')));
    await tester.pumpAndSettle();
    expect(find.text('Type a page from 1 to 12'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '٧');
    await tester.tap(find.byKey(const ValueKey('pdf-goto-go')));
    await tester.pumpAndSettle();
    expect(find.text('Go to page'), findsNothing);
    expect(find.text('7 / 12'), findsOneWidget);
    expect(topOnScreen(tester, 6), closeTo(32, 1));
  });

  testWidgets('keys move pages on the PDF side', (tester) async {
    await pumpApp(tester);
    await openPdf(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(find.text('2 / 12'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('3 / 12'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(find.text('2 / 12'), findsOneWidget);
  });

  testWidgets('in split screen the board keeps its own page switcher', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPdf(tester, mode: 'action-split-left');
    final pdf = tester.getRect(find.byKey(const ValueKey('pdf-pane')));
    final board = tester.getRect(find.byKey(const ValueKey('page-next')));
    final button = tester.getRect(find.byKey(const ValueKey('pdf-page')));
    expect(board.right, lessThan(pdf.left), reason: 'board side');
    expect(pdf.contains(button.center), isTrue, reason: 'PDF side');
  });

  testWidgets('on a narrow pane the page button stays clear of zoom and undo', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(520, 800));
    await openPdf(tester);
    final button = tester.getRect(
      find.byKey(const ValueKey('pdf-page-next')).first,
    );
    final undo = tester.getRect(find.byKey(const ValueKey('undo')));
    expect(button.overlaps(undo), isFalse);
    final page = tester.getRect(find.byKey(const ValueKey('pdf-page')));
    final pills = tester.getRect(find.byKey(const ValueKey('redo')));
    expect(page.overlaps(pills), isFalse);
  });

  group('scroll bar', () {
    testWidgets('dragging the thumb to the bottom shows the last page', (
      tester,
    ) async {
      await pumpApp(tester);
      await openPdf(tester);
      await tester.drag(
        find.byKey(const ValueKey('pdf-scroll-thumb')),
        const Offset(0, 900),
      );
      await tester.pumpAndSettle();
      expect(find.text('12 / 12'), findsOneWidget);
    });

    testWidgets('tapping the track jumps there', (tester) async {
      await pumpApp(tester);
      await openPdf(tester);
      final track = tester.getRect(
        find.byKey(const ValueKey('pdf-scroll-track')),
      );
      await tester.tapAt(
        Offset(track.center.dx, track.top + track.height * 0.5),
      );
      await tester.pumpAndSettle();
      expect(pane(tester).currentPage, inInclusiveRange(4, 7));
    });

    testWidgets('the bubble names the page while dragging', (tester) async {
      await pumpApp(tester);
      await openPdf(tester);
      final thumb = tester.getCenter(
        find.byKey(const ValueKey('pdf-scroll-thumb')),
      );
      final g = await tester.startGesture(thumb);
      await g.moveBy(const Offset(0, 40));
      await g.moveBy(const Offset(0, 200));
      await tester.pump();
      final page = pane(tester).currentPage + 1;
      expect(page, greaterThan(1));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('pdf-scroll-bubble')),
          matching: find.text('Page $page'),
        ),
        findsOneWidget,
      );
      await g.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdf-scroll-bubble')), findsNothing);
    });

    testWidgets('the bar stays clear of the 3-dot handle and the page button', (
      tester,
    ) async {
      await pumpApp(tester);
      await openPdf(tester);
      Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
      expect(
        rect('pdf-scroll-track').overlaps(rect('actions-handle')),
        isFalse,
      );
      expect(rect('pdf-scroll-track').overlaps(rect('pdf-page-next')), isFalse);
      // The PDF on the right of the board, against the handle too.
      await action(tester, 'action-split-left');
      await tester.pumpAndSettle();
      expect(
        rect('pdf-scroll-track').overlaps(rect('actions-handle')),
        isFalse,
      );
      expect(
        rect('pdf-scroll-track').right,
        greaterThan(rect('pdf-pane').right - 80),
      );
    });

    testWidgets('writing near the right edge still works outside the strip', (
      tester,
    ) async {
      await pumpApp(tester);
      await openPdf(tester);
      final track = tester.getRect(
        find.byKey(const ValueKey('pdf-scroll-track')),
      );
      final thumb = tester.getRect(
        find.byKey(const ValueKey('pdf-scroll-thumb')),
      );
      final notes = pane(tester).widget.session.content;
      // Just left of the track, below the thumb: a line, not a scroll.
      final x = track.left - 14, y = thumb.bottom + 120;
      final g = await tester.startGesture(Offset(x, y));
      await g.moveTo(Offset(x - 40, y + 30));
      await g.moveTo(Offset(x - 80, y + 40));
      await g.up();
      await tester.pump();
      expect(notes.items, hasLength(1));
    });
  });
}
