import 'package:material_ui/material_ui.dart';

import '../../look/controls.dart';
import '../../look/look.dart';
import '../../widgets/controls.dart';

/// The card every tool panel sits in (concept: panels beside the toolbar).
class ToolPanel extends StatelessWidget {
  const ToolPanel({super.key, required this.children, this.width = 236});

  final List<Widget> children;
  final double width;

  @override
  Widget build(BuildContext context) => Pill(
    panel: true,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );
}

class PanelLabel extends StatelessWidget {
  const PanelLabel(this.text, {super.key, this.top = 0});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}

/// A rounded colour square; the chosen one has an accent ring (as in the concept).
class Swatch extends StatelessWidget {
  const Swatch({
    super.key,
    required this.colour,
    required this.chosen,
    required this.onTap,
    this.label,
  });

  final Color colour;
  final bool chosen;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    label: label ?? 'Colour',
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(context.look.swatch),
          border: Border.all(
            color: chosen ? context.colors.secondary : Colors.transparent,
            width: 2,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colour,
            borderRadius: BorderRadius.circular(context.look.swatch * 2 / 3),
            border: Border.all(color: context.colors.outlineVariant),
          ),
        ),
      ),
    ),
  );
}

/// A square icon button in the custom-colour row (+ and the eyedropper).
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(context.look.swatch),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: context.colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(context.look.swatch),
        ),
        child: Center(child: SymbolIcon(icon, size: 18)),
      ),
    ),
  );
}

/// A labelled slider in the accent colour.
class PanelSlider extends StatelessWidget {
  const PanelSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onChangeEnd,
    this.valueLabel,
  });

  final double value, min, max;
  final ValueChanged<double> onChanged;

  /// When the thumb is let go.
  final ValueChanged<double>? onChangeEnd;
  final String? valueLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: context.colors.primary,
            inactiveTrackColor: context.colors.surfaceContainerHighest,
            thumbColor: context.colors.primary,
            overlayShape: SliderComponentShape.noOverlay,
            trackHeight: 4,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ),
      if (valueLabel != null)
        SizedBox(
          width: 40,
          child: Text(
            valueLabel!,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: context.colors.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ),
    ],
  );
}

/// A small toggle button with an icon, used for B / I / U / S, fill and arrow ends.
class ToggleChip extends StatelessWidget {
  const ToggleChip({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.on,
    required this.onTap,
  });

  final String icon;
  final String tooltip;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Choice(
    chosen: on,
    onTap: onTap,
    tooltip: tooltip,
    width: 36,
    height: 32,
    edge: true,
    child: (ink) => SymbolIcon(icon, size: 20, color: ink),
  );
}
