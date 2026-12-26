// The popup of the page button: all pages as small pictures.
import 'dart:io';

import 'package:boarded/board/board_document.dart';
import 'package:boarded/board/page_background.dart';
import 'package:boarded/board/page_switcher.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/theme.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pdf/pdf_navigation_test.dart' as pdf;

Stroke line() => Stroke(
  kind: StrokeKind.pen,
  color: const Color(0xFF000000),
  width: 2,
  points: const [Offset(100, 100), Offset(300, 200)],
);

/// [count] pages; the ones in [drawn] (from 0) have a line on them.
BoardDocument board(int count, {Set<int> drawn = const {}, int at = 0}) {
  final document = BoardDocument(
    pages: [for (var i = 0; i < count; i++) BoardPage()],
    pageIndex: at,
  );
  for (final i in drawn) {
    document.pageAt(i).content.add(line());
  }
  addTearDown(document.dispose);
  return document;
}

Future<void> open(WidgetTester tester, BoardDocument document) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: boardedTheme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomRight,
          child: PageSwitcher(document: document, pane: const Size(800, 600)),
        ),
      ),
    ),
  );
  await press(tester, 'page-number');
}

Finder key(String name) => find.byKey(ValueKey(name));

Future<void> press(WidgetTester tester, String name) async {
  await tester.tap(key(name));
  await tester.pumpAndSettle();
}

/// Taps picture [i] once, and lets the time for a second tap pass.
Future<void> choose(WidgetTester tester, int i) async {
  await tester.tap(key('page-picture-$i'));
  await tester.pump(kDoubleTapTimeout);
  await tester.pump();
}

void main() {
  group('the board', () {
    test('pages go and come back in their places', () {
      final document = board(5, at: 3);
      final pages = [for (var i = 0; i < 5; i++) document.pageAt(i)];
      List<int> order() => [
        for (var i = 0; i < document.pageCount; i++)
          pages.indexOf(document.pageAt(i)),
      ];
      var putBack = document.removePages([pages[0], pages[3]]);
      expect(order(), [1, 2, 4]);
      expect(document.currentPage, pages[4], reason: 'the one after it');
      putBack();
      putBack(); // twice does nothing more
      expect(order(), [0, 1, 2, 3, 4]);
      expect(document.currentPage, pages[3]);

      putBack = document.removePages([pages[4], pages[0]]);
      expect(document.currentPage, pages[3], reason: 'still in view');
      document.goTo(0);
      putBack();
      expect(order(), [0, 1, 2, 3, 4]);
      expect(document.currentPage, pages[1]);

      document.goTo(4);
      document.removePages([pages[4]]);
      expect(document.currentPage, pages[3], reason: 'the last one now');
      expect(
        () => document.removePages([for (final i in order()) pages[i]]),
        throwsArgumentError,
      );
    });

    test('deleting and bringing back are saved, deleted pages are not', () {
      final document = board(2, drawn: {0, 1});
      final gone = document.pageAt(1);
      var saves = 0;
      document.edits.addListener(() => saves++);
      final putBack = document.removePages([gone]);
      expect(saves, 1);
      gone.content.undo();
      expect(saves, 1, reason: 'no longer part of the board');
      gone.content.redo();
      expect(
        BoardDocument.fromJson(document.toJson()).pageCount,
        document.pageCount,
      );
      putBack();
      expect(saves, 2);
      gone.content.undo();
      expect(saves, 3);
    });

    testWidgets('a double tap opens a page, one tap only chooses', (
      tester,
    ) async {
      final document = board(3);
      await open(tester, document);
      await choose(tester, 2);
      expect(document.pageIndex, 0);
      expect(key('pages-popup'), findsOneWidget);
      await tester.tap(key('page-picture-1'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(key('page-picture-1'));
      await tester.pumpAndSettle();
      expect(document.pageIndex, 1);
      expect(document.pageCount, 3);
      expect(key('pages-popup'), findsNothing);
    });

    testWidgets('empty pages go at once, and Undo brings them back', (
      tester,
    ) async {
      final document = board(4, drawn: {0});
      await open(tester, document);
      await choose(tester, 1);
      await choose(tester, 2);
      await press(tester, 'pages-delete');
      expect(document.pageCount, 2);
      expect(find.text('2 pages deleted.'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(document.pageCount, 4);
    });

    testWidgets('a page with drawings is only deleted after asking', (
      tester,
    ) async {
      final document = board(2, drawn: {1});
      await open(tester, document);
      await choose(tester, 1);
      await press(tester, 'pages-delete');
      expect(find.text('Delete this page?'), findsOneWidget);
      await press(tester, 'clear-all-cancel');
      expect(document.pageCount, 2);
      await press(tester, 'pages-delete');
      await press(tester, 'clear-all-confirm');
      expect(document.pageCount, 1);
      // The message goes away by itself.
      expect(key('pages-deleted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(key('pages-deleted'), findsNothing);
    });

    testWidgets('one page always stays', (tester) async {
      final document = board(2);
      await open(tester, document);
      VoidCallback? bin() => tester
          .widget<IconButton>(
            find.descendant(
              of: key('pages-delete'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed;
      expect(bin(), isNull, reason: 'nothing chosen');
      await choose(tester, 0);
      expect(bin(), isNotNull);
      await choose(tester, 1);
      expect(bin(), isNull, reason: 'every page is chosen');
      await choose(tester, 1);
      expect(bin(), isNotNull, reason: 'a second tap lets go again');
    });

    testWidgets('+ adds a page on the same paper and shows it', (tester) async {
      final document = board(30);
      document.pageAt(29).background.value = const PageBackground(
        style: PaperStyle.squares,
      );
      await open(tester, document);
      expect(key('page-picture-29'), findsNothing, reason: 'further down');
      await press(tester, 'pages-add');
      expect(document.pageCount, 31);
      expect(document.pageIndex, 30);
      expect(document.currentPage.background.value.style, PaperStyle.squares);
      expect(key('page-picture-30').hitTestable(), findsOneWidget);
    });

    testWidgets('opens at the page shown', (tester) async {
      await open(tester, board(60, at: 40));
      expect(key('page-picture-40').hitTestable(), findsOneWidget);
    });

    for (final size in const [
      Size(360, 640),
      Size(1280, 800),
      Size(640, 320),
    ]) {
      testWidgets('fits a screen of $size', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(tester, board(12, drawn: {0, 3}));
        expect(tester.takeException(), isNull);
        expect(key('page-picture-0').hitTestable(), findsOneWidget);
      });
    }
  });

  group('a PDF', () {
    setUpAll(() {
      pdf.temp = Directory.systemTemp.createTempSync('boarded-pages-test');
      pdf.twelve = (File(
        '${pdf.temp.path}/Twelve pages.pdf',
      )..writeAsStringSync('%PDF-1.4 twelve')).path;
    });
    tearDownAll(() => pdf.temp.deleteSync(recursive: true));

    testWidgets('one tap goes to the page; nothing to add or delete', (
      tester,
    ) async {
      await pdf.pumpApp(tester);
      await pdf.openPdf(tester);
      await press(tester, 'pdf-page');
      expect(key('pages-add'), findsNothing);
      expect(key('pages-delete'), findsNothing);
      await press(tester, 'page-picture-3');
      expect(key('pages-popup'), findsNothing);
      expect(tester.state<PdfPaneState>(find.byType(PdfPane)).currentPage, 3);
    });
  });
}
