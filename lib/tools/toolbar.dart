import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';
import 'tool.dart';
import 'tool_tint.dart';

/// Where the main bar lies (Settings).
enum BarPlace {
  left('Left'),
  right('Right'),
  bottom('Bottom');

  const BarPlace(this.label);

  final String label;
}

/// The main bar: select, hand | pen, marker, eraser | text, shapes, arrow | more.
///
/// The pen, marker and eraser are pictures that run off the edge of the bar
/// nearest the edge of the screen. The chosen one grows a little; the pen and marker always show
/// their chosen colour.
class Toolbar extends StatelessWidget {
  const Toolbar({
    super.key,
    required this.tools,
    required this.onTap,
    required this.buttons,
    this.place = BarPlace.left,
  });

  final ToolController tools;

  /// A tool was tapped (the board screen chooses it, or opens its panel).
  final ValueChanged<Tool> onTap;

  /// One key for each button: its panel opens beside it.
  final Map<Tool, GlobalKey> buttons;

  final BarPlace place;

  bool get _flat => place == BarPlace.bottom;

  static const double width = 52;
  static const double chosenScale = 1.18;

  /// The select arrow is drawn a fifth bigger than the other icons: at 24 px
  /// it looked small next to the hand and the tool pictures.
  static const double selectIconSize = 24 * 1.2;

  @override
  Widget build(BuildContext context) {
    // The white pen would not be seen on a light bar.
    final colors = context.colors;
    final onLight = !colors.isDark;
    ToolTint tint(Color colour, Map<String, double> shading) =>
        ToolTint(colour.withValues(alpha: 1), shading, onLight: onLight);
    return ListenableBuilder(
      listenable: tools,
      builder: (context, _) => Material(
        color: context.colors.panel,
        elevation: 3,
        shadowColor: BoardedColors.barShadow,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: _flat ? null : width,
          height: _flat ? width : null,
          child: SingleChildScrollView(
            scrollDirection: _flat ? Axis.horizontal : Axis.vertical,
            padding: _flat
                ? const EdgeInsets.symmetric(horizontal: 6)
                : const EdgeInsets.symmetric(vertical: 6),
            child: Flex(
              direction: _flat ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              children: [
                _iconTool(colors, Tool.select, 'select', size: selectIconSize),
                _iconTool(colors, Tool.hand, 'hand'),
                _Rule(flat: _flat),
                _artTool(Tool.pen, 'pen', tint(tools.penColor, penShading)),
                _artTool(
                  Tool.marker,
                  'marker',
                  tint(tools.markerColor, markerShading),
                ),
                _artTool(Tool.eraser, 'eraser', null),
                _iconTool(colors, Tool.text, 'text'),
                _iconTool(colors, Tool.shapes, 'shapes'),
                _iconTool(colors, Tool.arrow, 'arrow'),
                _Rule(flat: _flat),
                _iconTool(colors, Tool.more, 'more'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconTool(
    PanelColors colors,
    Tool tool,
    String icon, {
    double size = 24,
  }) {
    final chosen = tools.tool == tool;
    return _anchored(
      tool,
      _ToolButton(
        tool: tool,
        chosen: chosen,
        onTap: () => onTap(tool),
        child: SizedBox(
          width: _flat ? 44 : null,
          height: _flat ? null : 40,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 38,
              height: 36,
              decoration: BoxDecoration(
                color: chosen ? colors.panelRaised : null,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: SymbolIcon(
                  icon,
                  size: size,
                  color: chosen ? colors.accent : colors.onPanel,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _artTool(Tool tool, String art, ToolTint? tint) {
    final chosen = tools.tool == tool;
    final picture = Align(
      alignment: Alignment.centerLeft,
      child: AnimatedScale(
        scale: chosen ? chosenScale : 1.0,
        alignment: Alignment.centerLeft,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        child: SvgPicture(
          SvgAssetLoader(
            'assets/tools/$art.svg',
            // The pen and marker show their colour chosen or not.
            colorMapper: tint,
          ),
          width: 40,
        ),
      ),
    );
    return _anchored(
      tool,
      _ToolButton(
        tool: tool,
        chosen: chosen,
        onTap: () => onTap(tool),
        // Drawn lying from the left edge: mirrored on the right, stood up at
        // the bottom.
        child: switch (place) {
          BarPlace.bottom => SizedBox(
            width: 44,
            child: RotatedBox(quarterTurns: 3, child: picture),
          ),
          _ => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Transform.flip(
              flipX: place == BarPlace.right,
              child: picture,
            ),
          ),
        },
      ),
    );
  }

  Widget _anchored(Tool tool, Widget child) {
    return KeyedSubtree(key: buttons[tool], child: child);
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.chosen,
    required this.onTap,
    required this.child,
  });

  final Tool tool;
  final bool chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey('tool-${tool.name}'),
    container: true,
    button: true,
    selected: chosen,
    label: tool.label,
    child: Tooltip(
      message: tool.label,
      waitDuration: const Duration(milliseconds: 600),
      excludeFromSemantics: true,
      child: InkWell(onTap: onTap, child: child),
    ),
  );
}

class _Rule extends StatelessWidget {
  const _Rule({required this.flat});

  /// Between tools lying side by side (the bar at the bottom).
  final bool flat;

  @override
  Widget build(BuildContext context) => Container(
    width: flat ? 1 : null,
    height: flat ? null : 1,
    margin: flat
        ? const EdgeInsets.symmetric(horizontal: 4, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    color: context.colors.line,
  );
}
