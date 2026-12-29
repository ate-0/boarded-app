import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// A Material Symbols icon from assets/icons, drawn in one colour.
class SymbolIcon extends StatelessWidget {
  const SymbolIcon(this.name, {super.key, this.size = 24, this.color});

  final String name;
  final double size;

  /// Null: that of the words on a panel.
  final Color? color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(
      color ?? context.colors.onPanel,
      BlendMode.srcIn,
    ),
  );
}

/// What every bar of buttons lies on: the main bar and the small ones.
class BarSurface extends StatelessWidget {
  const BarSurface({super.key, required this.child});

  static final corners = BorderRadius.circular(14);

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.panel,
    elevation: 3,
    shadowColor: BoardedColors.barShadow,
    borderRadius: corners,
    child: child,
  );
}

/// A small bar of buttons (zoom, undo, pages), or with [panel] the card of a
/// tool's settings.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    this.panel = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool panel;

  @override
  Widget build(BuildContext context) {
    final inside = Padding(padding: padding, child: child);
    if (!panel) return BarSurface(child: inside);
    return Material(
      color: context.colors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: thinEdge(context),
      ),
      child: inside,
    );
  }
}

/// An icon button for the dark controls; dimmed when [onPressed] is null.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final String icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    icon: SymbolIcon(
      icon,
      size: 22,
      color: onPressed == null
          ? context.colors.onPanelMuted
          : context.colors.onPanel,
    ),
  );
}

/// Bottom left: how far the board is zoomed in or out.
class ZoomPill extends StatelessWidget {
  const ZoomPill({super.key, required this.zoom, this.onReset});

  final double zoom;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Pill(
    padding: EdgeInsets.zero,
    child: Semantics(
      label: 'Zoom',
      button: onReset != null,
      child: InkWell(
        borderRadius: BarSurface.corners,
        onTap: onReset,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Text(
            '${(zoom * 100).round()}%',
            key: const ValueKey('zoom-label'),
            style: TextStyle(
              color: context.colors.onPanel,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    ),
  );
}

/// `‹  3 / 12  ›`: the look of the board's and a PDF's page buttons. What the
/// arrows and a tap on the number do is up to each.
class PagePill extends StatelessWidget {
  const PagePill({
    super.key,
    required this.keys,
    required this.page,
    required this.count,
    required this.label,
    required this.onPrevious,
    required this.onNext,
    this.nextTooltip = 'Next page',
    this.onNumber,
  });

  /// Of the first arrow, the number and the second arrow.
  final (String, String, String) keys;

  /// The page shown, from 1.
  final int page;
  final int count;

  /// What a screen reader says for the number.
  final String label;

  /// Null: the arrow is dimmed.
  final VoidCallback? onPrevious, onNext;
  final String nextTooltip;

  /// Null: the number cannot be tapped.
  final VoidCallback? onNumber;

  @override
  Widget build(BuildContext context) {
    final (previousKey, numberKey, nextKey) = keys;
    final tappable = onNumber != null;
    final number = Text(
      '$page / $count',
      key: tappable ? null : ValueKey(numberKey),
      style: TextStyle(
        color: context.colors.onPanel,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    );
    return Pill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PillButton(
            key: ValueKey(previousKey),
            icon: 'page_previous',
            tooltip: 'Previous page',
            onPressed: onPrevious,
          ),
          Semantics(
            button: tappable ? true : null,
            label: label,
            excludeSemantics: true,
            child: tappable
                ? InkWell(
                    key: ValueKey(numberKey),
                    borderRadius: BorderRadius.circular(8),
                    onTap: onNumber,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: number,
                    ),
                  )
                : number,
          ),
          PillButton(
            key: ValueKey(nextKey),
            icon: 'page_next',
            tooltip: nextTooltip,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// Bottom left, next to the zoom: undo, redo and delete everything.
class UndoRedoPill extends StatelessWidget {
  const UndoRedoPill({super.key, this.onUndo, this.onRedo, this.onClearAll});

  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  /// Asks, then deletes everything on the page (null: the page is empty).
  final VoidCallback? onClearAll;

  @override
  Widget build(BuildContext context) => Pill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PillButton(
          key: const ValueKey('undo'),
          icon: 'undo',
          tooltip: 'Undo',
          onPressed: onUndo,
        ),
        PillButton(
          key: const ValueKey('redo'),
          icon: 'redo',
          tooltip: 'Redo',
          onPressed: onRedo,
        ),
        PillButton(
          key: const ValueKey('clear-all'),
          icon: 'delete',
          tooltip: 'Delete everything',
          onPressed: onClearAll,
        ),
      ],
    ),
  );
}

/// Opens a web page outside Boarded.
Future<void> openInBrowser(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Boarded: could not open $url ($e).');
  }
}

/// Asks [question] before drawings or pages are deleted; the button that does
/// it says [answer] and is the app's only red one. True when the answer is yes.
Future<bool> confirmDelete(
  BuildContext context, {
  required String question,
  required String answer,
}) async {
  final yes = await showPopup<bool>(
    context,
    (context) => AlertDialog(
      key: const ValueKey('clear-all-dialog'),
      title: Text(question),
      content: const Text('You can undo this.'),
      actions: [
        TextButton(
          key: const ValueKey('clear-all-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('clear-all-confirm'),
          style: FilledButton.styleFrom(backgroundColor: deleteRed),
          onPressed: () => Navigator.pop(context, true),
          child: Text(answer),
        ),
      ],
    ),
  );
  return yes ?? false;
}
