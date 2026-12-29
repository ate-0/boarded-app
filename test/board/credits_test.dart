import 'dart:io';

import 'package:boarded/board/credits.dart';
import 'package:boarded/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the README and the app credit the same work', () {
    final readme = File('README.md').readAsStringSync();
    final part = readme.split('## Credits').last.split('\n## ').first;
    final named = {
      for (final m in RegExp(r'\]\((http[^)]+)\)').allMatches(part)) m[1],
    };
    final urls = {for (final c in credits) c.url};
    expect(named.difference(urls), isEmpty);
    // PDFium has no link of its own in the README.
    expect(urls.difference(named), {'https://pdfium.googlesource.com/pdfium/'});
  });

  testWidgets('every credit is in the list, on a small phone too', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: boardedTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showCredits(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final (:name, :what, :licence, url: _) in credits) {
      await tester.scrollUntilVisible(find.text(name), 80);
      expect(find.text('$what\n$licence'), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('credits-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('credits')), findsNothing);
  });
}
