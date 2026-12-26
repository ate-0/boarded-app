import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/image_library.dart';
import '../drawing/page_picture.dart';
import '../widgets/controls.dart';
import '../widgets/pages_popup.dart';
import 'board_document.dart';

/// Bottom right: previous / next page; the number opens the popup with all pages.
/// Before page 1 there is nothing (the button is dimmed); after the last page, next makes a new one.
class PageSwitcher extends StatelessWidget {
  const PageSwitcher({
    super.key,
    required this.document,
    required this.pane,
    this.images,
  });

  final BoardDocument document;

  /// The size of the board on screen: the pictures show that much of a page.
  final Size pane;
  final ImageLibrary? images;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: document,
    builder: (context, _) {
      final page = document.pageIndex + 1, count = document.pageCount;
      return PagePill(
        keys: const ('page-previous', 'page-number', 'page-next'),
        page: page,
        count: count,
        label: 'Page $page of $count. Show all pages',
        onPrevious: page > 1 ? document.previousPage : null,
        onNext: document.nextPage,
        nextTooltip: page == count ? 'New page' : 'Next page',
        onNumber: () => _showPages(context),
      );
    },
  );

  Future<void> _showPages(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await showDialog<_Deleted>(
      context: context,
      builder: (_) => _BoardPages(document, pane, images),
    );
    if (deleted == null || !context.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('pages-deleted'),
          duration: const Duration(seconds: 8),
          persist: false,
          // Not over the page button.
          width: math.min(360, MediaQuery.sizeOf(context).width - 24),
          content: Text(
            deleted.count == 1
                ? 'Page deleted.'
                : '${deleted.count} pages deleted.',
          ),
          action: SnackBarAction(label: 'Undo', onPressed: deleted.putBack),
        ),
      );
  }
}

typedef _Deleted = ({int count, VoidCallback putBack});

/// All the board's pages: tap to choose, double-tap to open, add and delete.
class _BoardPages extends StatefulWidget {
  const _BoardPages(this.document, this.pane, this.images);

  final BoardDocument document;
  final Size pane;
  final ImageLibrary? images;

  @override
  State<_BoardPages> createState() => _BoardPagesState();
}

class _BoardPagesState extends State<_BoardPages> {
  final Set<BoardPage> _chosen = {};

  /// The page tapped a moment ago: a second tap opens it. (A double-tap
  /// recognizer would hold every tick back until it is sure.)
  BoardPage? _tapped;
  Timer? _tapTimer;

  BoardDocument get _document => widget.document;

  @override
  void dispose() {
    _tapTimer?.cancel();
    super.dispose();
  }

  void _tap(int index) {
    final page = _document.pageAt(index);
    if (identical(page, _tapped)) return _open(index);
    _tapped = page;
    _tapTimer?.cancel();
    _tapTimer = Timer(kDoubleTapTimeout, () => _tapped = null);
    setState(() {
      if (!_chosen.remove(page)) _chosen.add(page);
    });
  }

  void _open(int index) {
    _document.goTo(index);
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final n = _chosen.length;
    if (_chosen.any((p) => p.content.items.isNotEmpty)) {
      final yes = await confirmDelete(
        context,
        question: n == 1 ? 'Delete this page?' : 'Delete $n pages?',
        answer: 'Delete',
      );
      if (!yes || !mounted) return;
    }
    final putBack = _document.removePages(_chosen);
    Navigator.pop<_Deleted>(context, (count: n, putBack: putBack));
  }

  Rect _shown(BoardPage page) => Rect.fromPoints(
    page.viewport.toPage(Offset.zero),
    page.viewport.toPage(widget.pane.bottomRight(Offset.zero)),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _document,
    builder: (context, _) {
      final count = _document.pageCount;
      final all = _chosen.length == count;
      return PagesPopup(
        count: count,
        current: _document.pageIndex,
        shape: (widget.pane.height / widget.pane.width).clamp(0.4, 1.6),
        hint: 'Tap to choose. Double-tap to go to a page.',
        chosen: {
          for (var i = 0; i < count; i++)
            if (_chosen.contains(_document.pageAt(i))) i,
        },
        picture: (i) {
          final page = _document.pageAt(i);
          return PagePicture(
            area: _shown(page),
            items: page.content.items,
            under: page.background.paint,
            images: widget.images,
          );
        },
        onTap: _tap,
        onOpen: _open,
        buttons: [
          PillButton(
            key: const ValueKey('pages-delete'),
            icon: 'delete',
            tooltip: all ? 'One page always stays' : 'Delete',
            onPressed: _chosen.isEmpty || all ? null : _delete,
          ),
          PillButton(
            key: const ValueKey('pages-add'),
            icon: 'add',
            tooltip: 'New page',
            onPressed: _document.addPage,
          ),
        ],
      );
    },
  );
}
