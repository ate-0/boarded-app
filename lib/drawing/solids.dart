import 'dart:math' as math;
import 'dart:ui';

import 'items.dart';

/// From where a 3D shape is seen, in degrees: [yaw] turns it left and right
/// around its upright axis, [pitch] tips its top towards the viewer.
typedef SolidView = ({double yaw, double pitch});

/// The usual view of a textbook: a little from above and from the side.
const SolidView textbookView = (yaw: 35, pitch: 20);

/// Never quite from straight above or below: up would lose its meaning.
const double maxPitch = 85;

/// A 3D shape as a drawing: its outline (also what is filled and touched), the
/// lines in view and the ones behind, which are dashed as in maths class.
typedef SolidDrawing = ({Path outline, Path front, Path back});

/// Draws [kind] seen from [view], stretched to fill [r].
SolidDrawing drawSolid(ShapeKind kind, Rect r, SolidView view) {
  final flat = _flatten(kind, view), from = flat.box;
  Offset fit(Offset p) => Offset(
    r.left + (p.dx - from.left) / from.width * r.width,
    r.top + (p.dy - from.top) / from.height * r.height,
  );
  final front = Path(), back = Path();
  for (final line in flat.lines) {
    (line.seen ? front : back).addPolygon([
      for (final p in line.points) fit(p),
    ], false);
  }
  if (kind == ShapeKind.sphere) {
    return (outline: Path()..addOval(r), front: front..addOval(r), back: back);
  }
  return (
    outline: Path()
      ..addPolygon([for (final p in _hull(flat.points)) fit(p)], true),
    front: front,
    back: back,
  );
}

/// How wide and tall [kind] is from [view]: its true proportions, and how they
/// change as it turns.
Size solidSize(ShapeKind kind, SolidView view) => _flatten(kind, view).box.size;

typedef _P = ({double x, double y, double z});
typedef _Line = ({List<Offset> points, bool seen});

/// Steps round a circle.
const int _round = 96;

/// All shapes are convex, so a face is in view when it looks at the viewer, and
/// a line when one of its two faces is.
({List<Offset> points, List<_Line> lines, Rect box}) _flatten(
  ShapeKind kind,
  SolidView view,
) {
  final yaw = view.yaw * math.pi / 180, pitch = view.pitch * math.pi / 180;
  final cy = math.cos(yaw), sy = math.sin(yaw);
  final cp = math.cos(pitch), sp = math.sin(pitch);
  // x to the right, y up, z to the viewer.
  double depth(_P p) => p.y * sp + (p.z * cy - p.x * sy) * cp;
  Offset flat(_P p) =>
      Offset(p.x * cy + p.z * sy, -(p.y * cp - (p.z * cy - p.x * sy) * sp));
  bool seen(_P normal) => depth(normal) > 1e-9; // edge-on: not in view

  final points = <Offset>[], lines = <_Line>[];

  void polyhedron(List<_P> corners, List<List<int>> faces) {
    points.addAll(corners.map(flat));
    _P mean(Iterable<_P> of) => (
      x: of.fold(0.0, (s, p) => s + p.x) / of.length,
      y: of.fold(0.0, (s, p) => s + p.y) / of.length,
      z: of.fold(0.0, (s, p) => s + p.z) / of.length,
    );
    final middle = mean(corners);
    final edges = <(int, int), bool>{};
    for (final face in faces) {
      final a = corners[face[0]], b = corners[face[1]], c = corners[face[2]];
      final u = (x: b.x - a.x, y: b.y - a.y, z: b.z - a.z);
      final v = (x: c.x - a.x, y: c.y - a.y, z: c.z - a.z);
      var n = (
        x: u.y * v.z - u.z * v.y,
        y: u.z * v.x - u.x * v.z,
        z: u.x * v.y - u.y * v.x,
      );
      final m = mean(face.map((i) => corners[i]));
      final out =
          n.x * (m.x - middle.x) +
          n.y * (m.y - middle.y) +
          n.z * (m.z - middle.z);
      if (out < 0) n = (x: -n.x, y: -n.y, z: -n.z);
      for (var i = 0; i < face.length; i++) {
        final p = face[i], q = face[(i + 1) % face.length];
        final edge = p < q ? (p, q) : (q, p);
        edges[edge] = (edges[edge] ?? false) || seen(n);
      }
    }
    for (final MapEntry(key: (a, b), value: front) in edges.entries) {
      lines.add((points: [flat(corners[a]), flat(corners[b])], seen: front));
    }
  }

  /// A box [w] wide, [h] tall and [d] deep.
  void box(double w, double h, double d) => polyhedron(
    [
      for (final x in [-w / 2, w / 2])
        for (final y in [-h / 2, h / 2])
          for (final z in [-d / 2, d / 2]) (x: x, y: y, z: z),
    ],
    const [
      [0, 1, 3, 2],
      [4, 5, 7, 6],
      [0, 1, 5, 4],
      [2, 3, 7, 6],
      [0, 2, 6, 4],
      [1, 3, 7, 5],
    ],
  );

  _P on(double r, double y, double t) =>
      (x: r * math.cos(t), y: y, z: r * math.sin(t));

  /// A circle lying flat at height [y]; [inView] says which of it is in front.
  void circle(double r, double y, bool Function(double t) inView) {
    double at(int i) => 2 * math.pi * i / _round;
    final front = [
      for (var i = 0; i < _round; i++) inView((at(i) + at(i + 1)) / 2),
    ];
    // Start where it changes, so that no run is cut in two.
    var start = 0;
    for (var i = 0; i < _round; i++) {
      if (front[i] != front[(i + _round - 1) % _round]) start = i;
    }
    var run = [flat(on(r, y, at(start)))];
    for (var k = 0; k < _round; k++) {
      final i = (start + k) % _round;
      run.add(flat(on(r, y, at(i + 1))));
      if (k == _round - 1 || front[(i + 1) % _round] != front[i]) {
        lines.add((points: run, seen: front[i]));
        points.addAll(run);
        run = [run.last];
      }
    }
  }

  /// The side of a cylinder or a cone, leaning [lean] upwards: true where it
  /// is in view, and the two places where it turns away (none from high above).
  bool side(double lean, double t) =>
      seen((x: math.cos(t), y: lean, z: math.sin(t)));
  List<double> turns(double lean) {
    // depth = lean·sp + cp·sin(t − yaw) = 0
    final s = -lean * sp / cp;
    if (s.abs() >= 1) return const [];
    return [yaw + math.asin(s), yaw + math.pi - math.asin(s)];
  }

  switch (kind) {
    case ShapeKind.cube3d:
      box(1, 1, 1);
    case ShapeKind.cuboid:
      box(1.7, 1, 1);
    case ShapeKind.pyramid:
      polyhedron(
        [
          (x: 0, y: 0.6, z: 0),
          (x: -0.5, y: -0.6, z: -0.5),
          (x: 0.5, y: -0.6, z: -0.5),
          (x: 0.5, y: -0.6, z: 0.5),
          (x: -0.5, y: -0.6, z: 0.5),
        ],
        const [
          [1, 2, 3, 4],
          [0, 1, 2],
          [0, 2, 3],
          [0, 3, 4],
          [0, 4, 1],
        ],
      );
    case ShapeKind.prism:
      // Lying down, a triangle at each end.
      polyhedron(
        [
          for (final z in const [-0.8, 0.8]) ...[
            (x: 0, y: 0.45, z: z),
            (x: -0.52, y: -0.45, z: z),
            (x: 0.52, y: -0.45, z: z),
          ],
        ],
        const [
          [0, 1, 2],
          [3, 4, 5],
          [0, 1, 4, 3],
          [1, 2, 5, 4],
          [2, 0, 3, 5],
        ],
      );
    case ShapeKind.cylinder3d:
      const r = 0.5, h = 0.6;
      final top = seen((x: 0, y: 1, z: 0)), bottom = seen((x: 0, y: -1, z: 0));
      circle(r, h, (t) => top || side(0, t));
      circle(r, -h, (t) => bottom || side(0, t));
      for (final t in turns(0)) {
        final edge = [flat(on(r, h, t)), flat(on(r, -h, t))];
        points.addAll(edge);
        lines.add((points: edge, seen: true));
      }
    case ShapeKind.cone:
      const r = 0.5, h = 0.6, lean = r / (2 * h);
      final bottom = seen((x: 0, y: -1, z: 0));
      final tip = flat((x: 0, y: h, z: 0));
      circle(r, -h, (t) => bottom || side(lean, t));
      points.add(tip);
      for (final t in turns(lean)) {
        lines.add((points: [tip, flat(on(r, -h, t))], seen: true));
      }
    default: // the sphere: a circle, and the one round its middle
      circle(0.5, 0, (t) => side(0, t));
      points.addAll(const [Offset(-0.5, -0.5), Offset(0.5, 0.5)]);
  }

  var (l, t, r, b) = (points[0].dx, points[0].dy, points[0].dx, points[0].dy);
  for (final p in points) {
    l = math.min(l, p.dx);
    t = math.min(t, p.dy);
    r = math.max(r, p.dx);
    b = math.max(b, p.dy);
  }
  return (points: points, lines: lines, box: Rect.fromLTRB(l, t, r, b));
}

/// The corners of the smallest convex shape round [points], in order.
List<Offset> _hull(List<Offset> points) {
  final sorted = [
    ...points,
  ]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  double turn(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  List<Offset> half(Iterable<Offset> of) {
    final out = <Offset>[];
    for (final p in of) {
      while (out.length > 1 && turn(out[out.length - 2], out.last, p) <= 0) {
        out.removeLast();
      }
      out.add(p);
    }
    return out..removeLast();
  }

  return [...half(sorted), ...half(sorted.reversed)];
}
