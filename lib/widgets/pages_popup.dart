import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'controls.dart';

/// The popup of a page button: small pictures of all the pages. What a tap on
/// one does, and which buttons there are, is up to the board and the PDF.
class PagesPopup extends StatefulWidget {
  const PagesPopup({
    super.key,
    required this.count,
    required this.current,
    required this.shape,
    required this.picture,
    required this.onTap,
    this.chosen = const {},
    this.onOpen,
    this.buttons = const [],
    this.header,
    this.hint,
  });

  final int count;

  /// The page shown now, from 0: it is in view when the popup opens.
  final int current;

  /// Height divided by width of the pictures.
  final double shape;
  final Widget Function(int index) picture;
  final ValueChanged<int> onTap;

  /// The pages with a tick.
  final Set<int> chosen;

  /// What a double tap does, for screen readers (they cannot double-tap).
  final ValueChanged<int>? onOpen;
  final List<Widget> buttons;
  final Widget? header;
  final String? hint;

  @override
  State<PagesPopup> createState() => _PagesPopupState();
}

class _PagesPopupState extends State<PagesPopup> {
  static const double _gap = 12, _label = 26;
  ScrollController? _scroll;

  @override
  void didUpdateWidget(PagesPopup old) {
    super.didUpdateWidget(old);
    if (widget.count <= old.count) return;
    // A page was added after the last one: show it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll case final s? when mounted && s.hasClients) {
        s.jumpTo(s.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('pages-popup'),
    backgroundColor: BoardedColors.panel,
    insetPadding: const EdgeInsets.all(16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: thinEdge,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Pages',
                    style: TextStyle(
                      color: BoardedColors.onPanel,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ...widget.buttons,
                PillButton(
                  key: const ValueKey('pages-close'),
                  icon: 'close',
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            if (widget.hint case final hint?)
              Text(
                hint,
                style: const TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 13,
                ),
              ),
            ?widget.header,
            const SizedBox(height: 12),
            Flexible(child: LayoutBuilder(builder: _grid)),
          ],
        ),
      ),
    ),
  );

  Widget _grid(BuildContext context, BoxConstraints box) {
    final room = box.maxWidth - 8;
    final columns = math.max(2, (room / 170).ceil());
    final width = (room - (columns - 1) * _gap) / columns;
    final height = width * widget.shape + _label;
    final scroll = _scroll ??= ScrollController(
      initialScrollOffset: math.max(
        0,
        (widget.current ~/ columns - 1) * (height + _gap),
      ),
    );
    return Scrollbar(
      controller: scroll,
      child: GridView.builder(
        controller: scroll,
        shrinkWrap: true,
        padding: const EdgeInsets.only(right: 8),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: _gap,
          crossAxisSpacing: _gap,
          mainAxisExtent: height,
        ),
        itemCount: widget.count,
        itemBuilder: _page,
      ),
    );
  }

  Widget _page(BuildContext context, int i) {
    final chosen = widget.chosen.contains(i), current = i == widget.current;
    final open = widget.onOpen;
    return Semantics(
      button: true,
      selected: chosen,
      label: 'Page ${i + 1}${current ? ', shown now' : ''}',
      excludeSemantics: true,
      onTap: () => widget.onTap(i),
      customSemanticsActions: open == null
          ? null
          : {const CustomSemanticsAction(label: 'Go to page'): () => open(i)},
      child: GestureDetector(
        key: ValueKey('page-picture-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onTap(i),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: BoardedColors.panelRaised,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: chosen
                          ? Border.all(color: BoardedColors.accent, width: 4)
                          : null,
                    ),
                    child: widget.picture(i),
                  ),
                  if (chosen)
                    const Positioned(
                      top: 8,
                      right: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: BoardedColors.button,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(4),
                          child: SymbolIcon(
                            'check',
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: _label,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: current ? BoardedColors.button : null,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: current ? Colors.white : BoardedColors.onPanel,
                      fontSize: 13,
                      fontWeight: current ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
