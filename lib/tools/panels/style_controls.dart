import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../drawing/item_painter.dart';
import '../../drawing/items.dart';
import '../../theme.dart';
import '../tool.dart';
import 'colour_picker.dart';
import 'panel_parts.dart';

/// A row of colour swatches, the chosen colour if it is not among them, and "+"
/// for any other colour. Keys: `$keyPrefix-i` and `$keyPrefix-more`.
class ColourChoice extends StatelessWidget {
  const ColourChoice({
    super.key,
    required this.keyPrefix,
    required this.colours,
    required this.chosen,
    required this.onPick,
    this.trailing = const [],
  });

  final String keyPrefix;
  final List<Color> colours;

  /// Compared without its opacity (the opacity is set separately).
  final Color? chosen;
  final ValueChanged<Color> onPick;

  /// More buttons at the end of the row (the eyedropper).
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final current = chosen?.withValues(alpha: 1);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < colours.length; i++)
          Swatch(
            key: ValueKey('$keyPrefix-$i'),
            colour: colours[i],
            chosen: current == colours[i],
            onTap: () => onPick(colours[i]),
          ),
        if (current != null && !colours.contains(current))
          Swatch(colour: current, chosen: true, onTap: () {}),
        SquareIconButton(
          key: ValueKey('$keyPrefix-more'),
          icon: 'add',
          tooltip: 'Another color',
          onTap: () async {
            final colour = await pickColour(context, current ?? colours.first);
            if (colour != null) onPick(colour);
          },
        ),
        ...trailing,
      ],
    );
  }
}

/// A colour with its opacity: swatches, "+", the eyedropper (when
/// [onEyedropper] is given) and an opacity slider. [onColour] gets the colour
/// with its opacity; `done` is false while the slider is still moving.
/// Keys: `$keyPrefix-i`, `$keyPrefix-more`, `$keyPrefix-eyedropper` and
/// `$keyPrefix-opacity`.
class ColourEditor extends StatelessWidget {
  const ColourEditor({
    super.key,
    required this.keyPrefix,
    required this.colours,
    required this.colour,
    required this.onColour,
    this.onEyedropper,
  });

  final String keyPrefix;
  final List<Color> colours;
  final Color colour;
  final void Function(Color colour, bool done) onColour;
  final VoidCallback? onEyedropper;

  @override
  Widget build(BuildContext context) {
    final opacity = colour.a;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ColourChoice(
          keyPrefix: keyPrefix,
          colours: colours,
          chosen: colour,
          onPick: (c) => onColour(c.withValues(alpha: opacity), true),
          trailing: [
            if (onEyedropper != null)
              SquareIconButton(
                key: ValueKey('$keyPrefix-eyedropper'),
                icon: 'eyedropper',
                tooltip: 'Pick a color from the board',
                onTap: onEyedropper!,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Text(
              'Opacity',
              style: TextStyle(color: BoardedColors.onPanelMuted, fontSize: 12),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PanelSlider(
                key: ValueKey('$keyPrefix-opacity'),
                value: opacity * 100,
                min: 5,
                max: 100,
                valueLabel: '${(opacity * 100).round()}%',
                onChanged: (v) =>
                    onColour(colour.withValues(alpha: v / 100), false),
                onChangeEnd: (v) =>
                    onColour(colour.withValues(alpha: v / 100), true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The pen types, each drawn as it writes. Keys: `pen-type-brush` and so on.
class PenTypeChoice extends StatelessWidget {
  const PenTypeChoice({super.key, required this.value, required this.onPick});

  final PenType value;
  final ValueChanged<PenType> onPick;

  static final Map<PenType, Stroke> _samples = {
    for (final type in PenType.values)
      type: Stroke(
        kind: StrokeKind.pen,
        color: BoardedColors.onPanel,
        width: type == PenType.pen ? 2 : 6,
        points: [
          for (var i = 0; i <= 28; i++)
            Offset(4 + i.toDouble(), 9 - 5.5 * math.sin(i / 28 * 2 * math.pi)),
        ],
        pressures: [
          for (var i = 0; i <= 28; i++)
            type == PenType.brush ? 0.9 * math.sin(i / 28 * math.pi) : 0.7,
        ],
        nib: type.nib,
        brush: type == PenType.brush,
      ),
  };

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      for (final type in PenType.values)
        OptionBox(
          key: ValueKey('pen-type-${type.name}'),
          tooltip: type.label,
          chosen: value == type,
          onTap: () => onPick(type),
          child: _Preview(_samples[type]!),
        ),
    ],
  );
}

/// Solid, dashed or dotted. Keys: `$keyPrefix-solid` and so on.
class LineStyleChoice extends StatelessWidget {
  const LineStyleChoice({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onPick,
  });

  final String keyPrefix;
  final LineStyle value;
  final ValueChanged<LineStyle> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      for (final style in LineStyle.values)
        OptionBox(
          key: ValueKey('$keyPrefix-${style.name}'),
          tooltip: style.label,
          chosen: value == style,
          onTap: () => onPick(style),
          child: _Preview(
            LineItem(
              a: const Offset(3, 9),
              b: const Offset(33, 9),
              color: BoardedColors.onPanel,
              width: 2,
              line: style,
            ),
          ),
        ),
    ],
  );
}

/// The six tips, drawn small; [atStart] draws them on the left end.
/// Keys: `$keyPrefix-none`, `$keyPrefix-triangle` and so on.
class TipChoice extends StatelessWidget {
  const TipChoice({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onPick,
    this.atStart = false,
  });

  final String keyPrefix;
  final TipStyle value;
  final ValueChanged<TipStyle> onPick;
  final bool atStart;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final tip in TipStyle.values)
        OptionBox(
          key: ValueKey('$keyPrefix-${tip.name}'),
          tooltip: tip.label,
          chosen: value == tip,
          onTap: () => onPick(tip),
          child: _Preview(
            LineItem(
              a: const Offset(5, 9),
              b: const Offset(31, 9),
              color: BoardedColors.onPanel,
              width: 2,
              start: atStart ? tip : TipStyle.none,
              end: atStart ? TipStyle.none : tip,
            ),
          ),
        ),
    ],
  );
}

/// A small choice button showing a picture of its option.
class OptionBox extends StatelessWidget {
  const OptionBox({
    super.key,
    required this.tooltip,
    required this.chosen,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final bool chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    label: tooltip,
    child: Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 40,
          height: 32,
          decoration: BoxDecoration(
            color: chosen ? BoardedColors.panelRaised : null,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: chosen ? BoardedColors.accent : const Color(0xFF3A3C42),
            ),
          ),
          child: Center(child: child),
        ),
      ),
    ),
  );
}

/// An item drawn as a tiny picture (36 x 18).
class _Preview extends StatelessWidget {
  const _Preview(this.item);

  final BoardItem item;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(36, 18), painter: ItemPicture(item));
}

/// Paints one board item as it would appear on the board.
class ItemPicture extends CustomPainter {
  ItemPicture(this.item);

  final BoardItem item;

  @override
  void paint(Canvas canvas, Size size) => paintItem(canvas, item);

  @override
  bool shouldRepaint(ItemPicture old) => !identical(old.item, item);
}

/// "Fill" with an on/off switch.
class FillToggle extends StatelessWidget {
  const FillToggle({
    super.key,
    required this.on,
    required this.onTap,
    this.chipKey,
  });

  final bool on;
  final VoidCallback onTap;
  final Key? chipKey;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ToggleChip(
        key: chipKey,
        icon: 'fill',
        tooltip: 'Fill',
        on: on,
        onTap: onTap,
      ),
      const SizedBox(width: 10),
      Text(
        on ? 'Filled' : 'No fill',
        style: const TextStyle(color: BoardedColors.onPanel, fontSize: 14),
      ),
    ],
  );
}
