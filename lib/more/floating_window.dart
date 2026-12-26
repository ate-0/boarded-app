import 'package:material_ui/material_ui.dart';

import '../look/controls.dart';
import '../look/look.dart';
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
    color: context.colors.surfaceContainer,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(context.look.window),
      side: edgeOf(context),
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
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tool.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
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

/// How much a [WindowButton] stands out.
enum ButtonTone { plain, soft, main }

/// A rounded button inside a floating window.
class WindowButton extends StatelessWidget {
  const WindowButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = ButtonTone.plain,
    this.textColour,
    this.fontSize = 17,
    this.height = 42,
  });

  final String label;
  final VoidCallback? onTap;

  /// Shown instead of the label (which then only names the button for screen readers).
  final String? icon;
  final ButtonTone tone;

  /// Null: the one that goes with [tone].
  final Color? textColour;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (fill, words) = switch (tone) {
      ButtonTone.plain => (colors.surfaceContainerHighest, colors.onSurface),
      ButtonTone.soft => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      ButtonTone.main => (colors.primary, colors.onPrimary),
    };
    final ink = (textColour ?? words).withValues(
      alpha: onTap == null ? 0.4 : 1,
    );
    final corners = BorderRadius.circular(context.look.button);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: context.look.kind == AppLook.windows && tone != ButtonTone.main
              ? edgeOf(context)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: corners,
          child: SizedBox(
            height: height,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: icon != null
                    ? Semantics(
                        label: label,
                        child: SymbolIcon(icon!, size: 22, color: ink),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: ink,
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
TextStyle bigDigits({double size = 48, Color? colour}) => TextStyle(
  color: colour,
  fontSize: size,
  fontWeight: FontWeight.w500,
  fontFeatures: const [FontFeature.tabularFigures()],
);
