// 3D shapes: which lines are in front, saving, and turning them in space.
import 'dart:convert';

import 'package:boarded/board/board_document.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/solids.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'drawing_surface_test.dart' show Rig, drag, pumpSurface;

const box = Rect.fromLTWH(100, 100, 200, 160);
final solids = [
  for (final k in ShapeKind.values)
    if (k.solid) k,
];

ShapeItem solid(ShapeKind kind, {SolidView view = textbookView}) => ShapeItem(
  kind: kind,
  a: const Offset(300, 200),
  b: const Offset(420, 320),
  color: const Color(0xFF000000),
  width: 3,
  view: view,
);

/// The two ends of each line of [path].
List<(Offset, Offset)> ends(Path path) => [
  for (final m in path.computeMetrics())
    (
      m.getTangentForOffset(0)!.position,
      m.getTangentForOffset(m.length)!.position,
    ),
];

void main() {
  test('a cube hides three edges, which meet in the corner at the back', () {
    final cube = drawSolid(ShapeKind.cube3d, box, textbookView);
    expect(ends(cube.front), hasLength(9));
    final hidden = ends(cube.back);
    expect(hidden, hasLength(3));
    bool touches((Offset, Offset) line, Offset p) =>
        (line.$1 - p).distance < 0.01 || (line.$2 - p).distance < 0.01;
    final (a, b) = hidden.first;
    expect(
      [a, b].where((p) => hidden.every((line) => touches(line, p))),
      hasLength(1),
    );
  });

  test('a pyramid seen from high above hides nothing', () {
    final top = drawSolid(ShapeKind.pyramid, box, (yaw: 35, pitch: 80));
    expect(ends(top.back), isEmpty);
    expect(ends(top.front), hasLength(8));
    // From below its base is in front, and the tip behind it.
    final under = drawSolid(ShapeKind.pyramid, box, (yaw: 35, pitch: -80));
    expect(ends(under.back), hasLength(4));
  });

  test('round shapes: half a circle behind, and their sides', () {
    // The base: its far half is hidden. Two sides, one top.
    for (final (kind, front) in const [
      (ShapeKind.cylinder3d, 4),
      (ShapeKind.cone, 3),
      (ShapeKind.sphere, 2),
    ]) {
      final s = drawSolid(kind, box, textbookView);
      expect(s.back.computeMetrics(), hasLength(1), reason: '$kind');
      expect(s.front.computeMetrics(), hasLength(front), reason: '$kind');
    }
    // A cone from high above is a circle with a point: no sides, no back.
    final top = drawSolid(ShapeKind.cone, box, (yaw: 0, pitch: 80));
    expect(top.back.computeMetrics(), isEmpty);
  });

  test('from every side, a 3D shape fills its frame and stays inside it', () {
    for (final kind in solids) {
      for (var yaw = 0.0; yaw < 360; yaw += 15) {
        for (final pitch in const [-85.0, -30.0, 0.0, 20.0, 85.0]) {
          final s = drawSolid(kind, box, (yaw: yaw, pitch: pitch));
          final why = '$kind $yaw $pitch';
          final o = s.outline.getBounds();
          for (final (got, want) in [
            (o.left, box.left),
            (o.top, box.top),
            (o.right, box.right),
            (o.bottom, box.bottom),
          ]) {
            expect(got, closeTo(want, 0.01), reason: why);
          }
          for (final path in [s.front, s.back]) {
            for (final m in path.computeMetrics()) {
              final p = m.getTangentForOffset(m.length / 2)!.position;
              expect(box.inflate(0.01).contains(p), isTrue, reason: why);
            }
          }
        }
      }
    }
  });

  test('saved and opened as it was turned; without a view, the usual one', () {
    for (final kind in solids) {
      final item = solid(kind).seenFrom(290.5, -40);
      final json = jsonDecode(jsonEncode(item.toJson()));
      final again = BoardItem.fromJson(json) as ShapeItem;
      expect(again.view, item.view);
      expect(again.kind, kind);
      expect((again.rect.center - item.rect.center).distance, lessThan(0.1));
      final plain = BoardItem.fromJson({...json}..remove('view')) as ShapeItem;
      expect(plain.view, textbookView);
      // Moved, recoloured or rubbed, it stays turned.
      expect(item.transformed(scale: 2).view, item.view);
      expect(item.copyWith(width: 9).view, item.view);
      expect(item.withCuts(const []).view, item.view);
    }
  });

  test('turning keeps its size in space, and turning back its frame', () {
    final cube = solid(ShapeKind.cube3d);
    final front = cube.seenFrom(0, 0);
    expect(front.rect.center, cube.rect.center);
    final back = front.seenFrom(textbookView.yaw, textbookView.pitch);
    expect(back.rect.width, closeTo(cube.rect.width, 1e-9));
    expect(back.rect.height, closeTo(cube.rect.height, 1e-9));
    expect(cube.seenFrom(-10, 200).view, (yaw: 350, pitch: maxPitch));
  });

  test('only a board with a 3D shape needs the newer Boarded', () {
    final doc = BoardDocument();
    expect(doc.toJson()['version'], 5);
    doc.nextPage();
    doc.currentPage.content.add(solid(ShapeKind.cone));
    expect(doc.toJson()['version'], 6);
    final again = BoardDocument.fromJson(jsonDecode(doc.encode()));
    expect(again.encode(), doc.encode());
  });

  testWidgets('a tap places a cube as wide and tall as cubes are', (
    tester,
  ) async {
    final r = Rig();
    r.tools
      ..choose(Tool.shapes)
      ..shape = ShapeTool.cube;
    await pumpSurface(tester, rig: r);
    await drag(tester, const [Offset(300, 300)]);
    await drag(tester, const [Offset(500, 100), Offset(600, 400)]);
    final real = solidSize(ShapeKind.cube3d, textbookView).aspectRatio;
    for (final item in r.content.items) {
      final rect = (item as ShapeItem).rect;
      expect(rect.size.aspectRatio, closeTo(real, 1e-6));
    }
    expect(r.content.items, hasLength(2));
    expect(r.content.items.first.bounds.center, const Offset(300, 300));
  });

  testWidgets('the 3D handle turns it in space, in one undo step', (
    tester,
  ) async {
    final r = Rig()..tools.choose(Tool.select);
    final cube = solid(ShapeKind.cube3d);
    r.content.add(cube);
    await pumpSurface(tester, rig: r);
    final handle = find.byKey(const ValueKey('select-spin'));
    expect(handle, findsNothing);
    await drag(tester, [Offset(cube.rect.right, 260)]);
    await tester.pump();
    ShapeItem now() => r.content.items.single as ShapeItem;
    if (handle.evaluate().isEmpty) {
      fail('not selected: ${cube.path.getBounds()}');
    }
    final at = tester.getCenter(handle);
    await drag(tester, [
      at,
      at + const Offset(20, 10),
      at + const Offset(40, 20),
    ]);
    expect(now().view, (yaw: 55, pitch: 30));
    expect(now().rect.center, cube.rect.center);
    r.content.undo();
    expect(now().view, textbookView);
    r.content.undo();
    expect(r.content.items, isEmpty);
  });

  testWidgets('flat things have no 3D handle', (tester) async {
    final r = Rig()..tools.choose(Tool.select);
    r.content.add(
      const ShapeItem(
        kind: ShapeKind.rectangle,
        a: Offset(300, 200),
        b: Offset(420, 320),
        color: Color(0xFF000000),
        width: 3,
      ),
    );
    await pumpSurface(tester, rig: r);
    await drag(tester, const [Offset(300, 260)]);
    await tester.pump();
    expect(find.byKey(const ValueKey('select-turn')), findsOneWidget);
    expect(find.byKey(const ValueKey('select-spin')), findsNothing);
  });
}
