import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'image_library.dart';
import 'item_painter.dart';
import 'items.dart';

/// Paints what lies under a page's drawings (paper, a PDF page), as
/// [SurfaceBackground.paint] does.
typedef PaintUnder = void Function(
  Canvas canvas,
  Rect area,
  double pixelsPerUnit,
  double devicePixelRatio,
);

/// The part of a page in [area], drawn [scale] pixels to a page unit, for a
/// file. Without [under] there is only the writing: the rest is see-through.
Future<ui.Image> pictureOf(
  List<BoardItem> items,
  Rect area,
  double scale, {
  PaintUnder? under,
  ImageLibrary? images,
}) async {
  await images?.ready(items);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (under != null) canvas.drawColor(const Color(0xFFFFFFFF), BlendMode.src);
  _paintArea(canvas, items, area, scale, 1, under, images);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (area.width * scale).ceil(),
      (area.height * scale).ceil(),
    );
  } finally {
    picture.dispose();
  }
}

void _paintArea(
  Canvas canvas,
  List<BoardItem> items,
  Rect area,
  double scale,
  double dpr,
  PaintUnder? under,
  ImageLibrary? images,
) {
  canvas
    ..scale(scale)
    ..translate(-area.left, -area.top);
  under?.call(canvas, area, scale * dpr, dpr);
  for (final item in items) {
    if (item.bounds.overlaps(area)) paintItem(canvas, item, images: images);
  }
}

/// A small picture of a page: the part of it in [area] (page units), filling
/// this widget's width.
class PagePicture extends StatelessWidget {
  const PagePicture({
    super.key,
    required this.area,
    required this.items,
    required this.under,
    this.images,
    this.repaint,
  });

  final Rect area;
  final List<BoardItem> items;

  final PaintUnder under;
  final ImageLibrary? images;

  /// Fires when [under] looks different.
  final Listenable? repaint;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _PagePainter(this, MediaQuery.devicePixelRatioOf(context)),
    ),
  );
}

class _PagePainter extends CustomPainter {
  _PagePainter(this.page, this.dpr)
    : super(repaint: Listenable.merge([page.images, page.repaint]));

  final PagePicture page;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final area = page.area;
    if (area.width <= 0) return;
    final scale = size.width / area.width;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
    _paintArea(canvas, page.items, area, scale, dpr, page.under, page.images);
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.dpr != dpr ||
      old.page.area != page.area ||
      !identical(old.page.items, page.items);
}
