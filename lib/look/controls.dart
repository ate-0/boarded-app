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
    this.line,
  });

  final bool chosen;
  final Widget Function(Color ink) child;
  final double? width, height;
  final EdgeInsetsGeometry? padding;

  /// A thin line around it, so that it is seen to be a button.
  final bool edge;

  /// On which side Windows puts its small blue line. By default under a small
  /// box, and beside a row of words.
  final Alignment? line;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final kind = context.look.kind;
    final (fill, ink) = switch (kind) {
      AppLook.android => (colors.primaryContainer, colors.onPrimaryContainer),
      AppLook.windows => (colors.surfaceContainerHighest, colors.onSurface),
      AppLook.mac => (colors.primary, colors.onPrimary),
    };
    final box = AnimatedContainer(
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
    if (kind != AppLook.windows || !chosen) return box;
    final side =
        line ??
        (height == null ? Alignment.centerLeft : Alignment.bottomCenter);
    final upright = side.x != 0;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        box,
        Positioned.fill(
          child: Align(
            alignment: side,
            child: Container(
              width: upright ? 3 : 16,
              height: upright ? 16 : 3,
              decoration: BoxDecoration(
                color: colors.secondary,
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          ),
        ),
      ],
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
    AppLook.windows => _WindowsSwitch(value, onChanged),
    // Flutter draws Apple's own switch when the device is Apple's.
    AppLook.mac => Theme(
      data: Theme.of(context).copyWith(platform: TargetPlatform.macOS),
      child: Switch.adaptive(
        value: value,
        onChanged: onChanged,
        activeTrackColor: context.colors.primary,
      ),
    ),
  };
}

/// 40 x 20 with a dot of 12, as in Windows 11.
class _WindowsSwitch extends StatelessWidget {
  const _WindowsSwitch(this.value, this.onChanged);

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final off = colors.onSurfaceVariant;
    const time = Duration(milliseconds: 150);
    return Semantics(
      toggled: value,
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(context.look.button),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: AnimatedContainer(
            duration: time,
            width: 40,
            height: 20,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: value ? colors.primary : colors.primary.withAlpha(0),
              border: Border.all(color: value ? colors.primary : off),
              borderRadius: BorderRadius.circular(10),
            ),
            child: AnimatedAlign(
              duration: time,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: value ? colors.onPrimary : off,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dot on a slider: a ring of [colour] with a [dot] in it.
class SliderDot extends SliderComponentShape {
  const SliderDot({required this.colour, required this.edge, this.dot});

  final Color colour, edge;
  final Color? dot;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(20);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas
      ..drawCircle(center, 10, Paint()..color = edge)
      ..drawCircle(center, 9, Paint()..color = colour);
    // As in Windows, it grows a little while it is held.
    if (dot case final dot?) {
      canvas.drawCircle(
        center,
        6 + activationAnimation.value,
        Paint()..color = dot,
      );
    }
  }
}

/// The short line under the chosen tab in Windows.
class _ShortLine extends Decoration {
  const _ShortLine(this.color);

  final Color color;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _ShortLinePainter(color);
}

class _ShortLinePainter extends BoxPainter {
  _ShortLinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) =>
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (offset & configuration.size!).bottomCenter - const Offset(8, 3) &
              const Size(16, 3),
          const Radius.circular(1.5),
        ),
        Paint()..color = color,
      );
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
    final kind = context.look.kind;
    final bar = TabBar(
      onTap: onTap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      labelColor: colors.onSurface,
      unselectedLabelColor: colors.onSurfaceVariant,
      indicatorColor: colors.secondary,
      indicator: switch (kind) {
        AppLook.android => null,
        AppLook.windows => _ShortLine(colors.secondary),
        AppLook.mac => BoxDecoration(
          color: colors.brightness == Brightness.dark
              ? const Color(0xFF636366)
              : Colors.white,
          borderRadius: BorderRadius.circular(7),
        ),
      },
      indicatorSize: kind == AppLook.mac ? TabBarIndicatorSize.tab : null,
      dividerHeight: kind == AppLook.mac ? 0 : null,
      dividerColor: colors.outlineVariant,
      tabs: [
        for (final (key, name) in tabs)
          Tab(
            key: ValueKey(key),
            text: name,
            height: kind == AppLook.mac ? 28 : height,
          ),
      ],
    );
    if (kind != AppLook.mac) return bar;
    // Apple's: a gray strip, with the chosen tab raised on it.
    return Container(
      margin: height == null ? const EdgeInsets.fromLTRB(12, 12, 12, 0) : null,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(9),
      ),
      child: bar,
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
  Widget build(BuildContext context) {
    final words = title == null ? null : Text(title!);
    switch (context.look.kind) {
      case AppLook.mac:
        return _mac(context);
      case AppLook.android:
        return AlertDialog(title: words, content: content, actions: buttons);
      case AppLook.windows:
        return AlertDialog(
          constraints: const BoxConstraints(minWidth: 320, maxWidth: 548),
          clipBehavior: Clip.antiAlias,
          title: words,
          titleTextStyle: TextStyle(
            color: context.colors.onSurface,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
          content: content,
          contentPadding: EdgeInsets.fromLTRB(
            24,
            title == null ? 24 : 0,
            24,
            24,
          ),
          actionsPadding: EdgeInsets.zero,
          actions: [
            // The buttons lie in a strip of another gray.
            if (buttons.isNotEmpty)
              ColoredBox(
                color: context.colors.surface,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _equal(8),
                ),
              ),
          ],
        );
    }
  }

  Widget _mac(BuildContext context) => AlertDialog(
    constraints: const BoxConstraints(minWidth: 270, maxWidth: 340),
    title: title == null ? null : Text(title!, textAlign: TextAlign.center),
    titleTextStyle: TextStyle(
      color: context.colors.onSurface,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    ),
    titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    content: DefaultTextStyle.merge(
      textAlign: TextAlign.center,
      child: content,
    ),
    contentPadding: EdgeInsets.fromLTRB(20, title == null ? 20 : 0, 20, 20),
    actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    actions: [if (buttons.isNotEmpty) _equal(10)],
  );

  /// Buttons of the same width, side by side.
  Widget _equal(double space) => Row(
    spacing: space,
    children: [for (final button in buttons) Expanded(child: button)],
  );
}
