import 'package:material_ui/material_ui.dart';

import 'image_library.dart';
import 'item_painter.dart';
import 'items.dart';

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

  /// Paints what lies under the drawings (paper, a PDF page), as
  /// [SurfaceBackground.paint] does.
  final void Function(
    Canvas canvas,
    Rect area,
    double pixelsPerUnit,
    double devicePixelRatio,
  )
  under;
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
      ..drawColor(const Color(0xFFFFFFFF), BlendMode.src)
      ..scale(scale)
      ..translate(-area.left, -area.top);
    page.under(canvas, area, scale * dpr, dpr);
    for (final item in page.items) {
      if (item.bounds.overlaps(area)) {
        paintItem(canvas, item, images: page.images);
      }
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.dpr != dpr ||
      old.page.area != page.area ||
      !identical(old.page.items, page.items);
}
