// Turned things: every kind is drawn, touched, erased, cut, moved and saved as
// it lies on the page.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:boarded/board/board_document.dart';
import 'package:boarded/drawing/erasers.dart';
import 'package:boarded/drawing/geometry.dart';
import 'package:boarded/drawing/item_painter.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/lasso_cut.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'drawing_surface_test.dart' show Rig, drag, pumpSurface;

const black = Color(0xFF000000);
const quarter = math.pi / 2;

/// One of each kind, all 200 wide or so and far less tall.
final Map<String, BoardItem> kinds = {
  'ink': Stroke(
    kind: StrokeKind.pen,
    color: black,
    width: 10,
    points: const [Offset(200, 300), Offset(400, 300)],
  ),
  'shape': const ShapeItem(
    kind: ShapeKind.rectangle,
    a: Offset(200, 280),
    b: Offset(400, 320),
    color: black,
    width: 4,
    fill: black,
  ),
  'arrow': const LineItem(
    a: Offset(200, 300),
    b: Offset(400, 300),
    color: black,
    width: 10,
  ),
  'elbow': const LineItem(
    a: Offset(200, 290),
    b: Offset(400, 310),
    color: black,
    width: 10,
    elbow: true,
  ),
  'text': const TextItem(
    position: Offset(200, 290),
    text: 'a long line of text',
    style: TextItemStyle(color: black, size: 20),
  ),
  'note': const NoteItem(
    rect: Rect.fromLTWH(200, 280, 200, 40),
    text: 'x',
    color: Color(0xFFFFF59D),
  ),
  'picture': const ImageItem(
    rect: Rect.fromLTWH(200, 280, 200, 40),
    imageId: 'none.png',
  ),
};

/// Is anything painted at [at]?
Future<bool> painted(BoardItem item, Offset at) async {
  final recorder = ui.PictureRecorder();
  paintItem(Canvas(recorder)..translate(2 - at.dx, 2 - at.dy), item);
  final image = await recorder.endRecording().toImage(4, 4);
  final data = (await image.toByteData())!;
  return [for (var i = 3; i < 64; i += 4) data.getUint8(i)].any((a) => a > 40);
}

Rect around(Offset c, double r) => Rect.fromCircle(center: c, radius: r);
List<Offset> loop(Rect r) => [
  r.topLeft,
  r.topRight,
  r.bottomRight,
  r.bottomLeft,
];

void main() {
  for (final MapEntry(key: name, value: item) in kinds.entries) {
    group(name, () {
      // Turned around its middle: it was wide, now it is tall.
      final middle = item.bounds.center;
      final turned = item.turned(quarter, middle);
      final top = middle - const Offset(0, 70);
      final left = middle - const Offset(70, 0);

      test('covers, is touched and is chosen where it lies', () {
        expect(turned.bounds.center.dx, closeTo(middle.dx, 1e-6));
        expect(turned.bounds.center.dy, closeTo(middle.dy, 1e-6));
        expect(turned.bounds.width, closeTo(item.bounds.height, 1e-6));
        expect(turned.bounds.height, closeTo(item.bounds.width, 1e-6));
        expect(turned.hitBy(top, 8), isTrue);
        expect(turned.hitBy(left, 8), isFalse);
        expect(item.hitBy(top, 8), isFalse);
        expect(turned.shareInside(loop(turned.bounds.inflate(4))), 1);
        expect(turned.shareInside(loop(around(left, 40))), 0);
      });

      testWidgets('is painted where it lies', (tester) async {
        await tester.runAsync(() async {
          // Text has gaps: any of a few spots along it will do.
          Future<bool> near(Offset at) async {
            for (var d = -12.0; d <= 12; d += 3) {
              if (await painted(turned, at + Offset(0, d))) return true;
              if (await painted(turned, at + Offset(d, 0))) return true;
            }
            return false;
          }

          expect(await near(top), isTrue);
          expect(await near(left), isFalse);
        });
      });

      test('moves and grows as a whole, and turns back', () {
        final moved = turned.transformed(
          delta: const Offset(30, 40),
          scale: 2,
          origin: const Offset(100, 100),
        );
        Offset to(Offset p) =>
            const Offset(100, 100) +
            (p - const Offset(100, 100)) * 2 +
            const Offset(30, 40);
        // Text widths do not grow quite evenly.
        final slack = item is TextItem ? 6.0 : 1e-6;
        expect(
          moved.bounds.topLeft.dx,
          closeTo(to(turned.bounds.topLeft).dx, slack),
        );
        expect(
          moved.bounds.bottomRight.dy,
          closeTo(to(turned.bounds.bottomRight).dy, slack),
        );
        final back = turned.turned(-quarter, middle);
        expect(back.angle, 0);
        expect(
          (back.bounds.topLeft - item.bounds.topLeft).distance < 1e-6,
          isTrue,
        );
      });

      test('is saved and opened as it lies', () {
        final json = jsonDecode(jsonEncode(turned.toJson()));
        final again = BoardItem.fromJson(json as Map<String, dynamic>);
        expect(again.angle, closeTo(turned.angle, 1e-9));
        expect(
          (again.bounds.topLeft - turned.bounds.topLeft).distance,
          lessThan(0.2),
        );
        expect(item.toJson().containsKey('angle'), isFalse);
      });

      test('the erasers find it where it lies', () {
        final page = <BoardItem>[turned];
        expect(eraseWhole(page, left, left, 5), same(page));
        expect(eraseWhole(page, top, top, 5), isEmpty);
        expect(eraseInside(page, loop(turned.bounds.inflate(4))), isEmpty);
        expect(eraseInside(page, loop(around(left, 30))), same(page));
      });
    });
  }

  group('rubbed out and cut', () {
    final shape =
        kinds['shape']!.turned(quarter, const Offset(300, 300)) as ShapeItem;
    const hole = Offset(300, 230);

    test('the pixel eraser cuts where it rubs, and one drag is one cut', () {
      var page = <BoardItem>[shape];
      page = eraseAlong(page, hole - const Offset(40, 0), hole, 8);
      page = eraseAlong(page, hole, hole + const Offset(40, 0), 8);
      final rubbed = page.single as ShapeItem;
      expect(rubbed.cuts, hasLength(1));
      expect(rubbed.angle, shape.angle);
      expect(rubbed.pivot, shape.pivot, reason: 'it did not move');
      expect(rubbed.touchedBy(hole, hole, 2), isFalse);
      expect(rubbed.hitBy(const Offset(300, 370), 2), isTrue);
      // The hole turns with it.
      final on = rubbed.turned(quarter, const Offset(300, 300));
      final there = turnAround(hole, const Offset(300, 300), quarter);
      expect(on.touchedBy(there, there, 2), isFalse);
      expect(
        on.touchedBy(const Offset(230, 300), const Offset(230, 300), 2),
        isTrue,
      );
    });

    test('the lasso cuts it at the loop', () {
      final top = loop(const Rect.fromLTRB(250, 150, 350, 300));
      final cut = cutWithLoop([shape], top);
      expect(cut.items, hasLength(2));
      final inside = cut.chosen.single;
      expect(inside.bounds.bottom, closeTo(300, 5));
      expect(inside.bounds.top, closeTo(198, 5));
      final rest = cut.items.first;
      expect(rest.bounds.top, closeTo(300, 5));
      expect(rest.hitBy(hole, 2), isFalse);
    });
  });

  test('a copy with another look is turned the same', () {
    for (final item in [
      (kinds['shape']! as ShapeItem).turned(1, Offset.zero),
      (kinds['arrow']! as LineItem).turned(1, Offset.zero),
      (kinds['text']! as TextItem).turned(1, Offset.zero),
      (kinds['note']! as NoteItem).turned(1, Offset.zero),
    ]) {
      final copy = switch (item) {
        ShapeItem() => item.copyWith(color: Colors.blue),
        LineItem() => item.copyWith(color: Colors.blue),
        TextItem() => item.copyWith(text: 'other, and longer than before'),
        NoteItem() => item.copyWith(text: 'other'),
        _ => throw StateError('$item'),
      };
      expect(copy.angle, 1);
      expect(copy.pivot, item.pivot);
    }
  });

  test('a board from format 4 opens; bad angles are refused', () {
    Map<String, dynamic> board(int version, [Object? angle]) => {
      'format': 'boarded-board',
      'version': version,
      'pageIndex': 0,
      'pages': [
        {
          'view': {'scale': 1, 'x': 0, 'y': 0},
          'items': [
            {
              'type': 'note',
              'rect': [0, 0, 100, 100],
              'text': 'x',
              'color': '#FFFFF59D',
              'angle': ?angle,
            },
          ],
        },
      ],
    };
    double angle(Map<String, dynamic> json) =>
        BoardDocument.fromJson(json).currentPage.content.items.single.angle;
    expect(angle(board(4)), 0);
    expect(angle(board(5, 90)), closeTo(quarter, 1e-9));
    expect(angle(board(5, 270)), closeTo(-quarter, 1e-9));
    expect(() => angle(board(5, 'a lot')), throwsFormatException);
    expect(BoardDocument().toJson()['version'], 5);
  });

  group('the handle', () {
    Offset at(WidgetTester tester, String key) =>
        tester.getCenter(find.byKey(ValueKey(key)));

    /// Takes the handle and turns it by [degrees] around [middle], in steps.
    Future<void> turn(WidgetTester tester, Offset middle, double degrees) {
      final from = at(tester, 'select-turn');
      return drag(tester, [
        for (var i = 0; i <= 10; i++)
          turnAround(from, middle, degrees * i / 10 * math.pi / 180),
      ]);
    }

    Future<Rig> pump(WidgetTester tester, List<BoardItem> items) async {
      final r = Rig()..tools.choose(Tool.select);
      for (final i in items) {
        r.content.add(i);
      }
      return pumpSurface(tester, rig: r);
    }

    double degrees(BoardItem item) => item.angle * 180 / math.pi;

    testWidgets('turns a note, clicking into place at 45° and 90°', (
      tester,
    ) async {
      final note = kinds['note']!;
      final r = await pump(tester, [note]);
      await drag(tester, [note.bounds.center]);
      const middle = Offset(300, 300);
      expect(at(tester, 'select-turn'), const Offset(300, 244));
      await turn(tester, middle, 30);
      expect(degrees(r.content.items.single), closeTo(30, 0.01));
      expect(r.content.items.single.bounds.center.dx, closeTo(300, 1e-6));
      await turn(tester, middle, 12); // 42°: close to 45°
      expect(degrees(r.content.items.single), 45);
      await turn(tester, middle, 48); // 93°
      expect(degrees(r.content.items.single), 90);
      expect(at(tester, 'select-turn').dy, closeTo(300, 1e-6));
      expect(at(tester, 'select-turn').dx, greaterThan(300));
      await turn(tester, middle, -87);
      expect(r.content.items.single.angle, 0);
      // One step each to undo.
      r.content.undo();
      expect(degrees(r.content.items.single), 90);
      r.content.undo();
      expect(degrees(r.content.items.single), 45);
    });

    testWidgets('turned, it is moved and resized from its own corner', (
      tester,
    ) async {
      final note = kinds['note']!.turned(quarter, const Offset(300, 300));
      final r = await pump(tester, [note]);
      await drag(tester, const [Offset(300, 230), Offset(320, 250)]);
      final moved = r.content.items.single;
      expect(moved.bounds.center.dx, closeTo(320, 1e-6));
      expect(moved.angle, note.angle);
      // Its bottom right corner lies at the bottom left now.
      final corner = at(tester, 'select-resize');
      expect(corner.dx, lessThan(310));
      expect(corner.dy, greaterThan(410));
      final topRight = moved.bounds.topRight;
      await drag(tester, [
        corner,
        corner + (corner - topRight) / 2,
        corner + (corner - topRight),
      ]);
      final big = r.content.items.single;
      expect(big.bounds.height, greaterThan(moved.bounds.height * 1.8));
      expect((big.bounds.topRight - topRight).distance, lessThan(1e-6));
    });

    testWidgets('several things turn around their common middle', (
      tester,
    ) async {
      final items = [
        kinds['ink']!,
        kinds['note']!.transformed(delta: const Offset(0, 100)),
      ];
      final r = await pump(tester, items);
      final box = items[0].bounds.expandToInclude(items[1].bounds);
      await drag(tester, [
        box.topLeft - const Offset(20, 60),
        box.center,
        box.bottomRight + const Offset(20, 20),
      ]);
      await turn(tester, box.center, 90);
      for (final (i, item) in r.content.items.indexed) {
        final to = turnAround(items[i].bounds.center, box.center, quarter);
        expect((item.bounds.center - to).distance, lessThan(1e-6));
      }
      expect(r.content.items[1].angle, closeTo(quarter, 1e-9));
      r.content.undo();
      expect(r.content.items.first.bounds, items.first.bounds);
    });

    testWidgets('at the top of the screen it is below the frame', (
      tester,
    ) async {
      final note = kinds['note']!.transformed(delta: const Offset(0, -275));
      final r = await pump(tester, [note]);
      await drag(tester, [note.bounds.center]);
      expect(at(tester, 'select-turn').dy, greaterThan(note.bounds.bottom));
      await turn(tester, note.bounds.center, 45);
      expect(degrees(r.content.items.single), 45);
    });

    testWidgets('a cancelled turn leaves everything as it was', (tester) async {
      final note = kinds['note']!;
      final r = await pump(tester, [note]);
      await drag(tester, [note.bounds.center]);
      final from = at(tester, 'select-turn');
      final g = await tester.startGesture(from, pointer: 80);
      await g.moveTo(const Offset(400, 300));
      await tester.pump();
      expect(degrees(r.content.items.single), 90);
      await g.cancel();
      await tester.pump();
      expect(r.content.items.single, same(note));
      expect(at(tester, 'select-turn'), from);
    });

    testWidgets('a turned text is edited where it starts, and stays turned', (
      tester,
    ) async {
      final text = kinds['text']!.turned(quarter, const Offset(300, 300));
      final r = await pump(tester, [text]);
      r.tools.choose(Tool.text);
      await tester.pump();
      await drag(tester, [text.bounds.center]);
      final editor = find.byKey(const ValueKey('text-editor'));
      expect(editor, findsOneWidget);
      await tester.enterText(editor, 'new');
      await drag(tester, const [Offset(700, 500)]);
      final after = r.content.items.single as TextItem;
      expect(after.text, 'new');
      expect(after.angle, text.angle);
      expect(after.position, (text as TextItem).position);
    });
  });
}
