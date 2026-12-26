import 'dart:math' as math;
import 'dart:ui';

import 'items.dart';

// How strokes look. Each stroke's Path is built once and cached (strokes are
// immutable), so redrawing a page only replays paths.

final Expando<Path> _paths = Expando<Path>('stroke paths');

/// Paints [s] in page coordinates.
void paintStroke(Canvas canvas, Stroke s) {
  final paint = Paint()
    ..isAntiAlias = true
    ..color = s.color;
  if (s.nib case final nib?) {
    if (s.points.length == 1 && s.kind == StrokeKind.pen) {
      // A flat pen's dot is a diamond (the tip's own mark is hardly seen).
      final corner = Offset(math.cos(nib), math.sin(nib)) * (s.width / 2);
      canvas.drawPath(
        Path()..addPolygon([
          for (final c in [
            corner,
            Offset(-corner.dy, corner.dx),
            -corner,
            Offset(corner.dy, -corner.dx),
          ])
            s.points.first + c * 1.3,
        ], true),
        paint,
      );
      return;
    }
    canvas.drawPath(
      _paths[s] ??= flatPieces(s.points, nib, s.width, 1, s.points.length),
      paint,
    );
    return;
  }
  if (s.points.length == 1) {
    final w = _widthAt(s, 0);
    canvas.drawCircle(s.points.first, w / 2, paint);
    return;
  }
  final n = s.points.length;
  final path = _paths[s] ??= _hasPressure(s)
      ? pressureOutlinePieces(
          s.points,
          s.pressures!,
          s.width,
          1,
          n,
          brush: s.brush,
        )
      : centreLinePieces(s.points, 1, n);
  if (_hasPressure(s)) {
    canvas.drawPath(path, paint..style = PaintingStyle.fill);
  } else {
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
}

bool _hasPressure(Stroke s) => s.pressures != null && s.kind == StrokeKind.pen;

/// Pen width at point [i]: from 35% (feather touch) to 125% (pressing hard) of the
/// chosen width; 80% at the usual middle pressure.
double _widthAt(Stroke s, int i) => _hasPressure(s)
    ? pressureWidth(s.width, s.pressures![i], brush: s.brush)
    : s.width;

/// The width of a pen line pressed with [pressure] (0..1); a [brush] goes from
/// a hair to much wider than a pen.
double pressureWidth(double width, double pressure, {bool brush = false}) =>
    width * (brush ? 0.1 + 1.5 * pressure : 0.35 + 0.9 * pressure);

// A line through points p[0..n-1] is made of pieces 1..n-1: piece i runs from
// M(i-1) to M(i), curving towards p[i], where M(0) = p[0], M(n-1) = p[n-1] and
// otherwise M(i) is the middle of p[i] and p[i+1]; the last piece is straight.
// Building a range of pieces lets a line being drawn add only its newest part.

Offset _end(List<Offset> p, int i) =>
    i == 0 || i == p.length - 1 ? p[i] : Offset.lerp(p[i], p[i + 1], 0.5)!;

/// Pieces [from, to) of the smooth line through [p] (to stroke).
Path centreLinePieces(List<Offset> p, int from, int to) {
  final start = _end(p, from - 1);
  final path = Path()..moveTo(start.dx, start.dy);
  for (var i = from; i < to; i++) {
    if (i == p.length - 1) {
      path.lineTo(p[i].dx, p[i].dy);
    } else {
      final end = _end(p, i);
      path.quadraticBezierTo(p[i].dx, p[i].dy, end.dx, end.dy);
    }
  }
  return path;
}

/// Pieces [from, to) of a stylus line whose width follows the pressure, as one
/// filled outline with round ends.
Path pressureOutlinePieces(
  List<Offset> raw,
  List<double> pressures,
  double width,
  int from,
  int to, {
  bool brush = false,
}) {
  // Points along the same curve as centreLinePieces, with smoothed pressure.
  final pts = <Offset>[], ws = <double>[];
  void add(Offset p, double w) {
    if (pts.isNotEmpty && (p - pts.last).distance < 0.3) return;
    pts.add(p);
    ws.add(w);
  }

  double at(int i) => pressureWidth(width, pressures[i], brush: brush);
  double smooth(int i) {
    final a = at(math.max(i - 1, 0)), b = at(i);
    final c = at(math.min(i + 1, raw.length - 1));
    return (a + 2 * b + c) / 4;
  }

  var start = _end(raw, from - 1);
  add(start, smooth(from - 1));
  for (var i = from; i < to; i++) {
    final isLast = i == raw.length - 1;
    final end = _end(raw, i);
    final control = isLast ? Offset.lerp(start, end, 0.5)! : raw[i];
    final w0 = smooth(i - 1), w1 = smooth(i);
    const steps = 6;
    for (var k = 1; k <= steps; k++) {
      final t = k / steps, u = 1 - t;
      add(
        start * (u * u) + control * (2 * u * t) + end * (t * t),
        w0 + (w1 - w0) * t,
      );
    }
    start = end;
  }
  return _ribbon(pts, ws);
}

/// How thick a flat tip is, as a share of how wide it is.
const double _nibThickness = 0.15;

/// Pieces [from, to) of a line drawn with a flat tip [width] wide, held at the
/// angle [nib]: everything the tip passes over, as one filled path. A line of
/// one point is the mark of the tip itself.
Path flatPieces(List<Offset> raw, double nib, double width, int from, int to) {
  final along = Offset(math.cos(nib), math.sin(nib)) * (width / 2);
  final across = Offset(-along.dy, along.dx) * _nibThickness;
  final corners = [
    along + across,
    along - across,
    -along - across,
    across - along,
  ];
  final path = Path();
  void mark(Offset p) =>
      path.addPolygon([for (final c in corners) p + c], true);

  var last = _end(raw, math.max(from - 1, 0));
  mark(last);
  // Moving one way, the tip's two outermost corners (opposite ones) draw the
  // edges of a band; where the way changes others take over and a new band
  // starts. All bands and marks run round the same way, so where they overlap
  // the path stays filled.
  final run = <Offset>[];
  var side = Offset.zero;
  void flush() {
    if (run.length > 1) {
      path.addPolygon([
        for (final p in run) p + side,
        for (final p in run.reversed) p - side,
      ], true);
    }
    run.clear();
  }

  void go(Offset p) {
    final d = p - last;
    if (d.distance < 0.01) return;
    double reach(Offset c) => d.dx * c.dy - d.dy * c.dx;
    final outer = corners.reduce((a, b) => reach(b) > reach(a) ? b : a);
    if (outer != side || run.isEmpty) {
      flush();
      side = outer;
      mark(last);
      run.add(last);
    }
    run.add(p);
    last = p;
  }

  for (var i = math.max(from, 1); i < to; i++) {
    final start = _end(raw, i - 1), end = _end(raw, i);
    if (i == raw.length - 1) {
      go(end);
      continue;
    }
    const steps = 6;
    for (var k = 1; k <= steps; k++) {
      final t = k / steps, u = 1 - t;
      go(start * (u * u) + raw[i] * (2 * u * t) + end * (t * t));
    }
  }
  flush();
  mark(last);
  return path;
}

/// A filled band through [pts], [ws] wide at each, with round ends.
Path _ribbon(List<Offset> pts, List<double> ws) {
  if (pts.length < 2) {
    return Path()
      ..addOval(Rect.fromCircle(center: pts.first, radius: ws.first / 2));
  }

  final left = <Offset>[], right = <Offset>[];
  for (var i = 0; i < pts.length; i++) {
    final a = pts[math.max(i - 1, 0)], b = pts[math.min(i + 1, pts.length - 1)];
    var t = b - a;
    t = t.distance == 0 ? const Offset(1, 0) : t / t.distance;
    final n = Offset(-t.dy, t.dx) * (ws[i] / 2);
    left.add(pts[i] + n);
    right.add(pts[i] - n);
  }
  final path = Path()..moveTo(left.first.dx, left.first.dy);
  for (final p in left.skip(1)) {
    path.lineTo(p.dx, p.dy);
  }
  // Round end cap, then back along the other side, then the round start cap.
  path.arcToPoint(
    right.last,
    radius: Radius.circular(ws.last / 2),
    clockwise: false,
  );
  for (final p in right.reversed.skip(1)) {
    path.lineTo(p.dx, p.dy);
  }
  path
    ..arcToPoint(
      left.first,
      radius: Radius.circular(ws.first / 2),
      clockwise: false,
    )
    ..close();
  return path;
}
