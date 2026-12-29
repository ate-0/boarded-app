import 'package:boarded/board/boarded_logo.dart';
import 'package:boarded/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => BoardedLogo.moves = false);

  double size(WidgetTester tester) => tester
      .widget<ScaleTransition>(
        find.descendant(
          of: find.byType(BoardedLogo),
          matching: find.byType(ScaleTransition),
        ),
      )
      .scale
      .value;

  Widget logo({bool still = false}) => MaterialApp(
    theme: boardedTheme(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: const Material(child: BoardedLogo()),
    ),
  );

  testWidgets('the word at the logo grows and shrinks a little, on and on', (
    tester,
  ) async {
    BoardedLogo.moves = true;
    await tester.pumpWidget(logo());
    final sizes = <double>[];
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      sizes.add(size(tester));
    }
    expect(sizes, everyElement(inInclusiveRange(0.9, 1.0)));
    for (final second in [sizes.take(10), sizes.skip(30)]) {
      expect(second.reduce((a, b) => a < b ? a : b), lessThan(0.92));
      expect(second.reduce((a, b) => a > b ? a : b), greaterThan(0.98));
    }
  });

  testWidgets('it stands still where animations are turned off', (
    tester,
  ) async {
    BoardedLogo.moves = true;
    await tester.pumpWidget(logo(still: true));
    await tester.pumpAndSettle();
    expect(size(tester), 1);
  });
}
