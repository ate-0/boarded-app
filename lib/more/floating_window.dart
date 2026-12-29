import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tools/more_tools.dart';
import '../widgets/controls.dart';

/// A small window floating over the board (calculator, timer, ...): drag it by its
/// title bar, close it with ×. Touches on it never reach the board.
class FloatingWindow extends StatelessWidget {
  const FloatingWindow({
    super.key,
    required this.tool,
    required this.onDrag,
    required this.onClose,
    required this.child,
    this.width = 300,
  });

  final WindowTool tool;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onClose;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: thinEdge(context),
    ),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DragArea(
            key: ValueKey('window-drag-${tool.name}'),
            onDrag: onDrag,
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 4, 0),
                child: Row(
                  children: [
                    SymbolIcon(
                      tool.icon,
                      size: 18,
                      color: context.colors.onPanelMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tool.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.colors.onPanel,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('window-close-${tool.name}'),
                      tooltip: 'Close',
                      onPressed: onClose,
                      icon: const SymbolIcon('close', size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: child,
          ),
        ],
      ),
    ),
  );
}

/// Reports how far the finger moved on screen (the window may be drawn scaled
/// down on small screens, so local distances would be too big).
class _DragArea extends StatefulWidget {
  const _DragArea({super.key, required this.onDrag, required this.child});

  final ValueChanged<Offset> onDrag;
  final Widget child;

  @override
  State<_DragArea> createState() => _DragAreaState();
}

class _DragAreaState extends State<_DragArea> {
  Offset? _last;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanStart: (d) => _last = d.globalPosition,
    onPanUpdate: (d) {
      final last = _last ?? d.globalPosition - d.delta;
      _last = d.globalPosition;
      widget.onDrag(d.globalPosition - last);
    },
    onPanEnd: (_) => _last = null,
    onPanCancel: () => _last = null,
    child: widget.child,
  );
}

/// A rounded button inside a floating window.
class WindowButton extends StatelessWidget {
  const WindowButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.colour,
    this.textColour,
    this.fontSize = 17,
    this.height = 42,
  });

  final String label;
  final VoidCallback? onTap;

  /// Shown instead of the label (which then only names the button for screen readers).
  final String? icon;

  /// Null: raised on the window, with the words of the window.
  final Color? colour, textColour;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) {
    final words = textColour ?? context.colors.onPanel;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: colour ?? context.colors.panelRaised,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: height,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: icon != null
                    ? Semantics(
                        label: label,
                        child: SymbolIcon(icon!, size: 22, color: words),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: onTap == null
                                ? words.withValues(alpha: 0.4)
                                : words,
                            fontSize: fontSize,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Big digits for times and answers (every digit the same width, so they don't jump).
TextStyle bigDigits(BuildContext context, {double size = 48, Color? colour}) =>
    TextStyle(
      color: colour ?? context.colors.onPanel,
      fontSize: size,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
