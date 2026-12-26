// Two quick taps on one spot: to the hand, and back to the tool before it.
import 'dart:ui' show Offset, PointerDeviceKind;

import 'package:boarded/drawing/items.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'drawing_surface_test.dart' show Rig, pumpSurface;

int _pointer = 100;

/// A tap that goes down [at] milliseconds and is lifted [hold] later.
Future<void> tap(
  WidgetTester tester,
  Offset where,
  int at, {
  int hold = 60,
  Offset? to,
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final g = await tester.createGesture(pointer: _pointer++, kind: kind);
  await g.down(where, timeStamp: Duration(milliseconds: at));
  if (to != null) {
    await g.moveTo(to, timeStamp: Duration(milliseconds: at + hold ~/ 2));
  }
  await g.up(timeStamp: Duration(milliseconds: at + hold));
  await tester.pump();
}

void main() {
  const spot = Offset(300, 300);

  for (final tool in [
    Tool.pen,
    Tool.marker,
    Tool.eraser,
    Tool.shapes,
    Tool.arrow,
    Tool.select,
    Tool.text,
  ]) {
    testWidgets('from ${tool.name} to the hand and back, nothing left behind', (
      tester,
    ) async {
      final r = await pumpSurface(tester);
      // Something under the taps: the eraser and select must leave it alone.
      r.content.add(
        ShapeItem(
          kind: ShapeKind.rectangle,
          a: const Offset(250, 250),
          b: const Offset(350, 350),
          color: const Color(0xFF000000),
          width: 4,
          fill: const Color(0xFFFF0000),
        ),
      );
      r.content
        ..add(r.content.items.first.transformed(delta: const Offset(400, 0)))
        ..undo();
      final before = r.content.items;
      r.tools.choose(tool);
      await tester.pump();
      await tap(tester, spot, 1000);
      await tap(tester, spot + const Offset(3, 2), 1200);
      expect(r.tools.tool, Tool.hand);
      expect(r.content.items, before);
      expect(r.content.canRedo, isTrue, reason: 'as if never tapped');
      expect(find.byKey(const ValueKey('text-editor')), findsNothing);

      await tap(tester, spot, 5000);
      await tap(tester, spot, 5650); // 590 ms after the lift
      expect(r.tools.tool, tool);
      expect(r.content.items, before);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('two dots: too slow, too far apart, or one is a line', (
    tester,
  ) async {
    final r = await pumpSurface(tester);
    await tap(tester, spot, 1000);
    await tap(tester, spot, 1700); // 640 ms after the lift
    expect(r.content.items, hasLength(2));
    // The dots of a letter, side by side.
    await tap(tester, spot, 3000);
    await tap(tester, spot + const Offset(14, 0), 3150);
    expect(r.content.items, hasLength(4));
    // A dot, then a line from the same spot.
    await tap(tester, spot, 7000);
    await tap(tester, spot, 7150, to: const Offset(300, 380));
    expect(r.content.items, hasLength(6));
    // A pen is steadier than a finger: closer dots are still two dots.
    await tap(tester, spot, 9000, kind: PointerDeviceKind.stylus);
    await tap(
      tester,
      spot + const Offset(8, 0),
      9150,
      kind: PointerDeviceKind.stylus,
    );
    expect(r.content.items, hasLength(8));
    expect(r.tools.tool, Tool.pen);
  });

  testWidgets('a third tap starts again', (tester) async {
    final r = await pumpSurface(tester);
    await tap(tester, spot, 1000);
    await tap(tester, spot, 1150);
    await tap(tester, spot, 1300);
    expect(r.tools.tool, Tool.hand, reason: 'three taps are not two pairs');
  });

  testWidgets('two taps while typing pick a word, not the hand', (
    tester,
  ) async {
    final r = Rig()..tools.choose(Tool.text);
    await pumpSurface(tester, rig: r);
    await tap(tester, spot, 1000);
    final editor = find.byKey(const ValueKey('text-editor'));
    await tester.enterText(editor, 'hello');
    await tester.pump();
    final word = tester.getCenter(editor);
    await tap(tester, word, 5000);
    await tap(tester, word, 5150);
    expect(r.tools.tool, Tool.text);
    expect(editor, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
