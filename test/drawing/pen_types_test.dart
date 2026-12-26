import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/live_stroke.dart';
import 'package:boarded/drawing/page_content.dart';
import 'package:boarded/drawing/stroke_painter.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/tools/panels/ink_panel.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const w = 300, h = 300;
const seeThrough = Color(0x80112233);

Future<Uint8List> alphas(void Function(Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = recorder.endRecording().toImageSync(w, h);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  image.dispose();
  return Uint8List.fromList([
    for (var i = 3; i < bytes.lengthInBytes; i += 4) bytes.getUint8(i),
  ]);
}

/// Loops that cross themselves in every direction.
final loops = [
  for (var i = 0; i <= 160; i++)
    Offset(150 + 100 * math.sin(i / 20), 150 + 100 * math.sin(i / 13)),
];

Stroke flat(List<Offset> points, {Color color = seeThrough}) => Stroke(
  kind: StrokeKind.highlighter,
  color: color,
  width: 24,
  points: points,
  nib: MarkerType.flat.nib,
);

void main() {
  test('a flat tip fills all it passes over, evenly, crossings too', () async {
    final line = await alphas((c) => paintStroke(c, flat(loops)));
    // The same, the slow way: the tip's mark at every small step.
    final path = centreLinePieces(loops, 1, loops.length);
    final stamps = await alphas((c) {
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d <= m.length; d += 0.5) {
          final at = m.getTangentForOffset(d)!.position;
          paintStroke(c, flat([at], color: const Color(0xFF000000)));
        }
      }
    });
    // Not the soft edge pixels: there the stamps add up.
    bool all(int i, int alpha) => [
      for (final row in [-w, 0, w]) ...[i + row - 1, i + row, i + row + 1],
    ].every((n) => stamps[n] == alpha);
    var inside = 0, wrong = 0;
    for (var i = w + 1; i < line.length - w - 1; i++) {
      if (all(i, 255)) {
        inside++;
        if ((line[i] - 128).abs() > 1) wrong++;
      } else if (all(i, 0) && line[i] > 0) {
        wrong++;
      }
    }
    expect(inside, greaterThan(8000));
    expect(wrong, 0);
  });

  test('the line being drawn looks like the finished one', () async {
    for (final n in [1, 2, 20, 33, 34, 120]) {
      final points = loops.sublist(0, n);
      final live = LiveStroke(
        kind: StrokeKind.highlighter,
        color: seeThrough,
        width: 24,
        withPressure: false,
        nib: MarkerType.flat.nib,
      );
      for (final p in points) {
        live.add(p, 0.5);
      }
      final a = await alphas((c) => paintStroke(c, flat(points)));
      final b = await alphas(live.paint);
      var differ = 0, painted = 0;
      for (var i = 0; i < a.length; i++) {
        if (a[i] > 0) painted++;
        if ((a[i] - b[i]).abs() > 24) differ++;
      }
      expect(painted, greaterThan(50), reason: '$n points');
      expect(differ / painted, lessThan(0.01), reason: '$n points');
    }
  });

  test('the marker is wide across and thin down', () async {
    final across = await alphas(
      (c) => paintStroke(c, flat(const [Offset(50, 150), Offset(250, 150)])),
    );
    final down = await alphas(
      (c) => paintStroke(c, flat(const [Offset(150, 50), Offset(150, 250)])),
    );
    final wide = [for (var y = 0; y < h; y++) across[y * w + 150]];
    final thin = [for (var x = 0; x < w; x++) down[150 * w + x]];
    expect(wide.where((a) => a > 60).length, closeTo(24, 2));
    expect(thin.where((a) => a > 60).length, closeTo(8, 2));
  });

  test('a dot of the fountain pen is as wide one way as the other', () async {
    final dot = await alphas(
      (c) => paintStroke(
        c,
        Stroke(
          kind: StrokeKind.pen,
          color: const Color(0xFF000000),
          width: 40,
          points: const [Offset(150, 150)],
          nib: PenType.fountain.nib,
        ),
      ),
    );
    final wide = [for (var x = 0; x < w; x++) dot[150 * w + x]];
    final high = [for (var y = 0; y < h; y++) dot[y * w + 150]];
    final across = wide.where((a) => a > 127).length;
    expect(across, greaterThan(30));
    expect(high.where((a) => a > 127).length, closeTo(across, 2));
  });

  test('the tip is saved with the line and turns with it', () {
    Stroke saved(Stroke s) => Stroke.fromJson(
      jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
    );
    final marker = flat(loops);
    expect(saved(marker).nib, closeTo(marker.nib!, 0.001));
    expect(marker.transformed(turn: 0.5).nib, marker.nib! + 0.5);
    expect(marker.copyWith(color: Colors.red).nib, marker.nib);
    expect(marker.withPoints(loops, null).nib, marker.nib);
    final brush = Stroke(
      kind: StrokeKind.pen,
      color: seeThrough,
      width: 5,
      points: const [Offset.zero, Offset(9, 9)],
      pressures: const [0.2, 0.9],
      brush: true,
    );
    expect(saved(brush).brush, isTrue);
    expect(brush.transformed(scale: 2).brush, isTrue);
    // Ink from before the pen types: a round tip.
    final old = marker.toJson()..remove('nib');
    expect(
      (Stroke.fromJson(old).nib, Stroke.fromJson(old).brush),
      (null, false),
    );
    expect(
      () => Stroke.fromJson(marker.toJson()..['nib'] = 'wide'),
      throwsFormatException,
    );
  });

  testWidgets('each pen type draws its own line; a fast brush is thinner', (
    tester,
  ) async {
    final tools = ToolController(), content = PageContent();
    await tester.pumpWidget(
      MaterialApp(
        home: DrawingSurface(
          content: content,
          viewport: ZoomPan(),
          tools: tools,
        ),
      ),
    );
    var at = Duration.zero;
    Future<Stroke> draw(int msPerMove) async {
      at += const Duration(seconds: 1);
      final g = await tester.createGesture();
      await g.down(const Offset(100, 100), timeStamp: at);
      for (var i = 1; i <= 40; i++) {
        at += Duration(milliseconds: msPerMove);
        await g.moveTo(Offset(100 + i * 10, 100), timeStamp: at);
      }
      await g.up(timeStamp: at);
      await tester.pump();
      return content.items.last as Stroke;
    }

    final pen = await draw(8);
    expect((pen.nib, pen.brush, pen.pressures), (null, false, null));

    tools.penType = PenType.fountain;
    final fountain = await draw(8);
    expect((fountain.nib, fountain.pressures), (PenType.fountain.nib, null));

    tools.penType = PenType.brush;
    final fast = await draw(4), slow = await draw(40);
    expect(fast.brush, isTrue);
    expect(fast.pressures!.last, lessThan(0.2));
    expect(slow.pressures!.last, greaterThan(0.7));
    // A straight line keeps the points where its width changes.
    expect(fast.points.length, greaterThan(5));

    tools.choose(Tool.marker);
    final marker = await draw(8);
    expect(marker.nib, MarkerType.flat.nib);
    expect(marker.kind, StrokeKind.highlighter);

    tools.markerType = MarkerType.round;
    final round = await draw(8);
    expect((round.nib, round.kind), (null, StrokeKind.highlighter));
  });

  testWidgets('the pen and marker panels offer their types', (tester) async {
    final tools = ToolController();
    Future<void> show(Tool tool) => tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Center(
            child: InkPanel(tool: tool, tools: tools),
          ),
        ),
      ),
    );
    await show(Tool.pen);
    expect(find.text('Type: Pen'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pen-type-brush')));
    await tester.pumpAndSettle();
    expect(tools.penType, PenType.brush);
    expect(find.text('Type: Brush'), findsOneWidget);
    await show(Tool.marker);
    expect(find.byKey(const ValueKey('pen-type-brush')), findsNothing);
    expect(find.text('Type: Flat tip'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('marker-type-round')));
    await tester.pumpAndSettle();
    expect(tools.markerType, MarkerType.round);
    expect(find.text('Type: Round tip'), findsOneWidget);
  });
}
