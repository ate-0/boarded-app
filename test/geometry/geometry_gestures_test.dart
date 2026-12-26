import 'dart:math' as math;

import 'package:boarded/geometry/geometry_tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'geometry_rig.dart';

const double deg = math.pi / 180;

void main() {
  testWidgets('one finger on a tool slides it', (tester) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    final g = await tester.startGesture(const Offset(400, 300));
    await g.moveTo(const Offset(430, 315));
    await g.moveTo(const Offset(460, 330));
    await g.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(460, 330));
    expect(r.of(GeometryKind.ruler).angle, 0);
    expect(r.content.items, isEmpty, reason: 'sliding draws nothing');
  });

  testWidgets('two fingers on a tool turn it, clicking into 30°', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    final a = await tester.startGesture(const Offset(350, 300), pointer: 1);
    final b = await tester.startGesture(const Offset(450, 300), pointer: 2);
    await b.moveTo(const Offset(450, 340));
    await tester.pump();
    expect(r.of(GeometryKind.ruler).angle, closeTo(math.atan2(40, 100), 1e-9));
    expect(r.geometry.feedback?.label, '22°');
    // The point under the first finger stays under it.
    final local = toLocal(
      r.of(GeometryKind.ruler),
      const Offset(350, 300),
      r.geometry.unitsPerCm,
    );
    expect((local - const Offset(-1.25, 0)).distance, lessThan(1e-9));

    await b.moveTo(Offset(450, 300 + 100 * math.tan(29 * deg)));
    await tester.pump();
    expect(r.of(GeometryKind.ruler).angle, closeTo(30 * deg, 1e-9));
    expect(r.geometry.feedback?.label, '30°');
    await b.up();
    await a.up();
    await tester.pump();
    expect(r.geometry.feedback, isNull);
    expect(r.viewport.scale, 1, reason: 'the board did not zoom');
  });

  testWidgets('two fingers away from the tools still zoom the board', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 100));
    await r.pump(tester);
    final a = await tester.startGesture(const Offset(300, 450), pointer: 1);
    final b = await tester.startGesture(const Offset(500, 450), pointer: 2);
    await a.moveTo(const Offset(250, 450));
    await b.moveTo(const Offset(550, 450));
    await a.up();
    await b.up();
    await tester.pump();
    expect(r.viewport.scale, closeTo(1.5, 1e-6));
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 100));
  });

  testWidgets('the tool on top gets the touch', (tester) async {
    final r = GeometryRig()
      ..place(GeometryKind.ruler, const Offset(400, 300))
      ..place(GeometryKind.protractor, const Offset(400, 420));
    await r.pump(tester);
    final g = await tester.startGesture(const Offset(400, 330));
    await g.moveTo(const Offset(420, 330));
    await g.up();
    await tester.pump();
    expect(r.of(GeometryKind.protractor).centre, const Offset(420, 420));
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 300));
  });

  testWidgets('a mouse slides a tool with the left button; right turns it', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    final left = await tester.startGesture(
      const Offset(400, 310),
      kind: PointerDeviceKind.mouse,
    );
    await left.moveTo(const Offset(440, 310));
    await left.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(440, 300));

    // From the right of its middle to 44° below: it clicks into 45°.
    final right = await tester.startGesture(
      const Offset(540, 300),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    const degree = math.pi / 180;
    Offset round(double degrees) =>
        const Offset(440, 300) + Offset.fromDirection(degrees * degree, 100);
    await right.moveTo(round(37));
    expect(r.of(GeometryKind.ruler).angle, closeTo(37 * degree, 1e-9));
    expect(r.geometry.feedback!.label, '37°');
    await right.moveTo(round(44));
    await right.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).angle, closeTo(45 * degree, 1e-9));
    expect(r.of(GeometryKind.ruler).centre, const Offset(440, 300));
    expect(r.geometry.feedback, isNull);
    expect(r.viewport.offset, Offset.zero, reason: 'the board stays');
    expect(r.content.items, isEmpty);

    // Away from the tool the right button still moves the board.
    final pan = await tester.startGesture(
      const Offset(100, 100),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await pan.moveTo(const Offset(160, 100));
    await pan.up();
    expect(r.viewport.offset, const Offset(60, 0));
  });

  testWidgets(
    'the wheel turns the tool under the mouse, else moves the board',
    (tester) async {
      final r = GeometryRig()
        ..place(GeometryKind.ruler, const Offset(400, 300))
        ..place(GeometryKind.compass, const Offset(200, 500));
      await r.pump(tester);
      const degree = math.pi / 180;
      Future<void> wheel(Offset at, double by, {int times = 1}) async {
        final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
        for (var i = 0; i < times; i++) {
          await tester.sendEventToBinding(mouse.scroll(Offset(0, by)));
        }
        await tester.pump();
      }

      // Near the ruler's end: that end stays under the mouse all the way round.
      const end = Offset(560, 310);
      final under = toLocal(
        r.of(GeometryKind.ruler),
        end,
        r.geometry.unitsPerCm,
      );
      await wheel(end, 100, times: 9);
      expect(r.of(GeometryKind.ruler).angle, closeTo(45 * degree, 1e-9));
      expect(
        (toPage(r.of(GeometryKind.ruler), under, r.geometry.unitsPerCm) - end)
            .distance,
        lessThan(1e-6),
      );
      expect(r.geometry.feedback!.label, '45°');
      await wheel(end, -100, times: 3);
      expect(r.of(GeometryKind.ruler).angle, closeTo(30 * degree, 1e-9));
      expect(r.viewport.offset, Offset.zero);
      await tester.pump(const Duration(seconds: 1));
      expect(r.geometry.feedback, isNull, reason: 'the angle goes away');

      // The compass turns around its needle, and stays the wheel's meanwhile.
      final needle = r.of(GeometryKind.compass).centre;
      await wheel(needle + const Offset(4, -8), 100, times: 18);
      expect(
        r.of(GeometryKind.compass).pencilAngle,
        closeTo(90 * degree, 1e-9),
      );
      expect(r.of(GeometryKind.compass).centre, needle);
      expect(r.viewport.offset, Offset.zero);

      // Ctrl + wheel over a tool still zooms; away from tools it moves.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await wheel(const Offset(700, 80), -100);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(r.viewport.scale, greaterThan(1));
      final was = r.viewport.offset;
      await wheel(const Offset(700, 80), 100);
      expect(r.viewport.offset, was + const Offset(0, -100));
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('after a stylus: a finger still slides a tool; off it, it pans', (
    tester,
  ) async {
    final r = GeometryRig()..place(GeometryKind.ruler, const Offset(400, 300));
    await r.pump(tester);
    // The stylus writes once somewhere else.
    final pen = await tester.startGesture(
      const Offset(100, 550),
      kind: PointerDeviceKind.stylus,
    );
    await pen.moveTo(const Offset(150, 560));
    await pen.up();
    await tester.pump();
    expect(r.content.items, hasLength(1));

    final f = await tester.startGesture(const Offset(400, 300));
    await f.moveTo(const Offset(400, 340));
    await f.up();
    await tester.pump();
    expect(r.of(GeometryKind.ruler).centre, const Offset(400, 340));

    final pan = await tester.startGesture(const Offset(400, 520));
    await pan.moveTo(const Offset(400, 560));
    await pan.up();
    await tester.pump();
    expect(r.viewport.offset, const Offset(0, 40));
    expect(r.content.items, hasLength(1), reason: 'fingers do not draw');
  });
}
