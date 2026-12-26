import 'package:boarded/app.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(MemoryBoardStore, List<bool>)> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = MemoryBoardStore();
  final exited = <bool>[];
  await tester.pumpWidget(
    BoardedApp(store: store, exitApp: () async => exited.add(store.saves > 0)),
  );
  await tester.pump();
  return (store, exited);
}

Future<void> drawLine(WidgetTester tester) async {
  final g = await tester.startGesture(const Offset(500, 300));
  await g.moveTo(const Offset(700, 320));
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('the 3-dot menu opens on the first tap and lists the tools', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('tool-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-more')), findsOneWidget);
    for (final name in [
      'tools',
      'dateAndTime',
      'geometry',
      'note',
      'image',
      'background',
    ]) {
      expect(find.byKey(ValueKey('more-$name')), findsOneWidget, reason: name);
    }
  });

  for (final platform in TargetPlatform.values) {
    testWidgets('on ${platform.name} Quick actions ends with Exit, which saves '
        'first; the 3-dot menu has none', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final (_, exited) = await pumpApp(tester);
        await drawLine(tester);
        await tester.tap(find.byKey(const ValueKey('tool-more')));
        await tester.pumpAndSettle();
        expect(find.text('Exit Boarded'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('tool-more')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('actions-handle')));
        await tester.pumpAndSettle();
        expect(
          tester.widgetList<ListTile>(find.byType(ListTile)).last.title,
          isA<Text>().having((t) => t.data, 'text', 'Exit Boarded'),
        );
        final exit = find.byKey(const ValueKey('action-exit'));
        await tester.ensureVisible(exit);
        await tester.pump();
        await tester.tap(exit);
        await tester.pump();
        await tester.pump();
        expect(exited, [true], reason: 'saved before exiting');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
