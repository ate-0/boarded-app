import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../geometry/geometry_tools.dart';
import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/page_picture.dart';
import '../drawing/selection.dart';
import '../tools/tool.dart';
import '../look/look.dart';
import 'page_button.dart';
import 'pdf_background.dart';
import 'pdf_scroll_bar.dart';
import 'pdf_session.dart';

/// A PDF with notes on it: the same drawing surface and tools as the board, with
/// the pages underneath. Two fingers (or the mouse wheel) scroll the pages;
/// let go while moving, they glide on.
class PdfPane extends StatefulWidget {
  const PdfPane({
    super.key,
    required this.session,
    required this.tools,
    required this.selection,
    required this.edits,
    this.images,
    this.onTouched,
    this.besidePills = false,
    this.rightInset = 0,
    this.geometry,
  });

  final PdfSession session;
  final ToolController tools;
  final Selection selection;
  final EditRequests edits;
  final ImageLibrary? images;
  final bool Function()? onTouched;

  /// The geometry tools lying on this PDF.
  final GeometryTools? geometry;

  /// The pane starts at the screen's left edge and is narrow: the page button
  /// goes above the zoom and undo buttons.
  final bool besidePills;

  /// Room the scroll bar leaves on the right, where the side panel's handle or
  /// the main bar is.
  final double rightInset;

  /// The space left above a page shown at the top (as when the PDF opens).
  static double marginFor(double width) => width < 600 ? 12.0 : 32.0;

  /// Fits the page width into [width] with a margin, at the top (done when a PDF
  /// opens, before it is shown).
  static void fitWidth(PdfSession session, double width) {
    final margin = marginFor(width);
    final scale = ((width - 2 * margin) / session.layout.pageWidth).clamp(
      0.25,
      4.0,
    );
    session.viewport.setView(scale, Offset(margin, margin));
  }

  @override
  State<PdfPane> createState() => PdfPaneState();
}

class PdfPaneState extends State<PdfPane> with SingleTickerProviderStateMixin {
  late PdfBackground _background = PdfBackground(widget.session);

  @override
  void didUpdateWidget(PdfPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _background.dispose();
      _background = PdfBackground(widget.session);
      _stop();
    }
  }

  @override
  void dispose() {
    _background.dispose();
    _move.dispose();
    super.dispose();
  }

  Size _size = Size.zero;
  late final AnimationController _move = AnimationController.unbounded(
    vsync: this,
  )..addListener(() => _step?.call());

  /// What each frame of [_move] does.
  VoidCallback? _step;

  void _stop() {
    _step = null;
    _move
      ..stop()
      ..value = 0;
  }

  /// A touch stops the pages where they are.
  bool _touched() {
    _stop();
    return widget.onTouched?.call() ?? false;
  }

  /// Let go at [velocity]: glides on, slower and slower, no further than the
  /// first and the last page.
  void _glide(Offset velocity) {
    _stop();
    final speed = velocity.distance;
    if (speed == 0) return;
    final view = widget.session.viewport;
    final height = widget.session.layout.bounds.height;
    var gone = 0.0;
    _step = () {
      final by = velocity / speed * (_move.value - gone);
      gone = _move.value;
      final y = view.offset.dy;
      final top = PdfPane.marginFor(_size.width);
      final bottom = math.min(top, _size.height - top - height * view.scale);
      // Dragged out past an end already: not further.
      final to = (y + by.dy).clamp(math.min(bottom, y), math.max(top, y));
      view.panBy(Offset(by.dx, to - y));
    };
    _move.animateWith(
      FrictionSimulation(
        0.135,
        0,
        speed,
        tolerance: const Tolerance(velocity: 10),
      ),
    );
  }

  /// The page in the middle of the pane, from 0.
  int get currentPage {
    final session = widget.session;
    final middle = session.viewport.toPage(_size.center(Offset.zero));
    return session.layout.pageAt(middle.dy);
  }

  /// Moves (smoothly) to the top of page [index], from 0, keeping the zoom.
  void showPage(int index) {
    final session = widget.session;
    final pages = session.layout.pages;
    if (pages.isEmpty) return;
    final view = session.viewport;
    final top = pages[index.clamp(0, pages.length - 1)].top;
    final from = view.offset;
    final to = Offset(
      from.dx,
      PdfPane.marginFor(_size.width) - top * view.scale,
    );
    _stop();
    _step = () => view.setView(view.scale, Offset.lerp(from, to, _move.value)!);
    _move.animateTo(
      1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  /// The tallest page's height for its width.
  double get _tallest => widget.session.layout.pages.fold(
    0,
    (most, page) => math.max(most, page.height / page.width),
  );

  /// Page [index], small, with the notes on it.
  Widget _picture(int index) {
    final session = widget.session;
    final area = session.layout.pages[index];
    return Center(
      child: AspectRatio(
        aspectRatio: area.width / area.height,
        child: PagePicture(
          area: area,
          items: session.content.items,
          images: widget.images,
          repaint: session.pages,
          under: (canvas, area, pixelsPerUnit, _) {
            final image = session.pages.imageFor(
              index,
              area.width * pixelsPerUnit,
            );
            if (image != null) {
              paintImage(
                canvas: canvas,
                rect: area,
                image: image,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
              );
            }
          },
        ),
      ),
    );
  }

  /// The page [by] pages on (back when negative).
  void turnPage(int by) => showPage(currentPage + by);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      final session = widget.session;
      return Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              key: const ValueKey('pdf-pane'),
              color: context.colors.surfaceDim,
              child: DrawingSurface(
                key: ObjectKey(session),
                content: session.content,
                viewport: session.viewport,
                tools: widget.tools,
                images: widget.images,
                onTouched: _touched,
                onFling: _glide,
                selection: widget.selection,
                edits: widget.edits,
                background: _background,
                geometry: widget.geometry,
              ),
            ),
          ),
          Positioned(
            top: 8,
            // Above the page button.
            bottom: (widget.besidePills ? 76 : 12) + 56,
            right: widget.rightInset,
            width: PdfScrollBar.width,
            child: PdfScrollBar(
              session: session,
              paneHeight: _size.height,
              margin: PdfPane.marginFor(_size.width),
              onTouched: _touched,
            ),
          ),
          Positioned(
            right: 12,
            bottom: widget.besidePills ? 76 : 12,
            child: ListenableBuilder(
              listenable: session.viewport,
              builder: (context, _) => PdfPageButton(
                page: currentPage + 1,
                count: session.layout.pages.length,
                shape: _tallest.clamp(0.4, 1.6),
                picture: _picture,
                onGoTo: (page) => showPage(page - 1),
              ),
            ),
          ),
        ],
      );
    },
  );
}
