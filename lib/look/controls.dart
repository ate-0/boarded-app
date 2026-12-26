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
    final (fill, ink) = switch (context.look.kind) {
      AppLook.android => (colors.primaryContainer, colors.onPrimaryContainer),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: width,
      height: height,
      padding: padding,
      alignment: height == null ? null : Alignment.center,
      decoration: BoxDecoration(
        color: fill.withValues(alpha: chosen ? 1 : 0),
        borderRadius: BorderRadius.circular(context.look.choice),
        border: edge
            ? Border.all(color: chosen ? fill : colors.outlineVariant)
            : null,
      ),
      child: child(chosen ? ink : colors.onSurface),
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

/// On or off.
class LookSwitch extends StatelessWidget {
  const LookSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => switch (context.look.kind) {
    AppLook.android => Switch(
      value: value,
      onChanged: onChanged,
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check)
            : null,
      ),
    ),
  };
}

/// Tabs, inside a [DefaultTabController].
class LookTabs extends StatelessWidget {
  const LookTabs({super.key, required this.tabs, this.height, this.onTap});

  /// Of each tab: its key and its name.
  final List<(String, String)> tabs;
  final double? height;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TabBar(
      onTap: onTap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      labelColor: colors.onSurface,
      unselectedLabelColor: colors.onSurfaceVariant,
      indicatorColor: colors.secondary,
      dividerColor: colors.outlineVariant,
      tabs: [
        for (final (key, name) in tabs)
          Tab(key: ValueKey(key), text: name, height: height),
      ],
    );
  }
}

/// A question or a message in the middle of the screen. The button that goes
/// on with it is the last one, in every look.
class LookDialog extends StatelessWidget {
  const LookDialog({
    super.key,
    this.title,
    required this.content,
    this.buttons = const [],
  });

  final String? title;
  final Widget content;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: title == null ? null : Text(title!),
    content: content,
    actions: buttons,
  );
}
