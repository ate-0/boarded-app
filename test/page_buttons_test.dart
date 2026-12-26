// What the page buttons of the board and of a PDF do at their ends, and what
// they tell a screen reader: they look the same but do not do the same.
import 'package:boarded/board/board_document.dart';
import 'package:boarded/board/page_switcher.dart';
import 'package:boarded/pdf/page_button.dart';
import 'package:boarded/widgets/controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> show(WidgetTester tester, Widget button) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: Center(child: button)),
  ),
);

void main() {
  PillButton button(WidgetTester tester, String key) =>
      tester.widget(find.byKey(ValueKey(key)));
  String number(WidgetTester tester, Type of) => tester
      .widget<Text>(
        find.descendant(of: find.byType(of), matching: find.byType(Text)),
      )
      .data!;

  testWidgets('the board: next makes a page after the last one', (
    tester,
  ) async {
    final document = BoardDocument();
    addTearDown(document.dispose);
    await show(
      tester,
      PageSwitcher(document: document, pane: const Size(800, 600)),
    );
    final alone = tester.getSize(find.byType(PageSwitcher));
    expect(number(tester, PageSwitcher), '1 / 1');
    expect(button(tester, 'page-previous').onPressed, isNull);
    expect(button(tester, 'page-next').tooltip, 'New page');

    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    expect(document.pageCount, 2);
    expect(number(tester, PageSwitcher), '2 / 2');
    await tester.tap(find.byKey(const ValueKey('page-previous')));
    await tester.pump();
    expect(number(tester, PageSwitcher), '1 / 2');
    expect(button(tester, 'page-next').tooltip, 'Next page');
    expect(
      find.bySemanticsLabel('Page 1 of 2. Show all pages'),
      findsOneWidget,
    );
    expect(tester.getSize(find.byType(PageSwitcher)).height, alone.height);
  });

  testWidgets('a PDF: next stops at the last page, the number asks where to', (
    tester,
  ) async {
    var page = 1;
    await show(
      tester,
      StatefulBuilder(
        builder: (context, setState) => PdfPageButton(
          page: page,
          count: 3,
          shape: 1.4,
          picture: (_) => const SizedBox(),
          onGoTo: (p) => setState(() => page = p),
        ),
      ),
    );
    expect(button(tester, 'pdf-page-prev').onPressed, isNull);
    expect(button(tester, 'pdf-page-prev').tooltip, 'Previous page');
    expect(button(tester, 'pdf-page-next').tooltip, 'Next page');
    expect(
      find.bySemanticsLabel('Page 1 of 3. Show all pages'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('pdf-page')));
    await tester.pumpAndSettle();
    expect(find.text('Go to page'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '0');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(find.text('Type a page from 1 to 3'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('pdf-goto-field')), '3');
    await tester.testTextInput.receiveAction(TextInputAction.go); // Enter
    await tester.pumpAndSettle();
    expect(number(tester, PdfPageButton), '3 / 3');
    expect(button(tester, 'pdf-page-next').onPressed, isNull);
    expect(button(tester, 'pdf-page-prev').onPressed, isNotNull);
  });
}
