import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// Shows whether an option is chosen: the one place where that is drawn.
/// [child] gets the colour for what is written or drawn in it.
class ChoiceBox extends StatelessWidget {
  const ChoiceBox({
    super.key,
    required this.chosen,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.edge = false,
  });

  final bool chosen;
  final Widget Function(Color ink) child;
  final double? width, height;
  final EdgeInsetsGeometry? padding;

  /// A thin line around it, so that it is seen to be a button.
  final bool edge;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: width,
      height: height,
      padding: padding,
      alignment: height == null ? null : Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: chosen ? 1 : 0),
        borderRadius: BorderRadius.circular(context.look.choice),
        border: edge
            ? Border.all(
                color: chosen ? colors.secondary : colors.outlineVariant,
              )
            : null,
      ),
      child: child(chosen ? colors.secondary : colors.onSurface),
    );
  }
}

/// An option to tap in a panel.
class Choice extends StatelessWidget {
  const Choice({
    super.key,
    required this.chosen,
    required this.onTap,
    required this.child,
    this.tooltip,
    this.width,
    this.height,
    this.padding,
    this.edge = false,
  });

  final bool chosen;
  final VoidCallback onTap;
  final Widget Function(Color ink) child;

  /// Its name, where [child] is only a picture.
  final String? tooltip;
  final double? width, height;
  final EdgeInsetsGeometry? padding;
  final bool edge;

  @override
  Widget build(BuildContext context) {
    Widget box = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(context.look.choice),
      child: ChoiceBox(
        chosen: chosen,
        width: width,
        height: height,
        padding: padding,
        edge: edge,
        child: child,
      ),
    );
    if (tooltip case final name?) {
      box = Tooltip(message: name, excludeFromSemantics: true, child: box);
    }
    return Semantics(
      button: true,
      selected: chosen,
      label: tooltip,
      child: box,
    );
  }
}

/// The line around bars, panels and windows, in place of a shadow: it keeps
/// their edge in view on a page of the same colour.
BorderSide edgeOf(BuildContext context) =>
    BorderSide(color: context.colors.outlineVariant);
