import 'package:material_ui/material_ui.dart';

import '../../geometry/geometry_tool.dart';
import '../../geometry/geometry_tools.dart';
import '../../theme.dart';
import '../../widgets/controls.dart';
import '../more_tools.dart';
import 'panel_parts.dart';

/// The lists the 3-dot menu opens in its own place.
enum _List {
  tools('Tools'),
  dateAndTime('Date & time'),
  geometry('Geometry tools');

  const _List(this.label);

  final String label;
}

/// The 3-dot menu: Tools, Date & time and Geometry tools each swap the menu for
/// a list to choose from; the rest does its thing at once. On computers it ends
/// with the red Exit button.
class MorePanel extends StatefulWidget {
  const MorePanel({
    super.key,
    required this.onOpen,
    required this.geometry,
    required this.onToggleGeometry,
    this.onExit,
    this.onBackground,
  });

  final ValueChanged<MoreTool> onOpen;

  /// The geometry tools on the page in view: a tick marks each one lying there.
  final GeometryTools geometry;
  final ValueChanged<GeometryKind> onToggleGeometry;

  /// Opens "Page background"; null when no board page is shown (PDF only).
  final VoidCallback? onBackground;

  /// Null on phones and tablets.
  final VoidCallback? onExit;

  static const Color exitRed = Color(0xFFE53935);

  @override
  State<MorePanel> createState() => _MorePanelState();
}

class _MorePanelState extends State<MorePanel> {
  _List? _list;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.geometry,
    builder: (context, _) => ToolPanel(
      width: 220,
      children: switch (_list) {
        null => _menu(),
        final list => [
          _Entry(
            key: const ValueKey('more-back'),
            icon: 'page_previous',
            label: list.label,
            bold: true,
            onTap: () => setState(() => _list = null),
          ),
          ...switch (list) {
            _List.tools => MoreTool.tools.map(_open),
            _List.dateAndTime => MoreTool.dateAndTime.map(_open),
            _List.geometry => [
              for (final kind in GeometryKind.values)
                _Entry(
                  key: ValueKey('geometry-${kind.name}'),
                  icon: switch (kind) {
                    GeometryKind.ruler => 'ruler',
                    GeometryKind.protractor => 'protractor',
                    GeometryKind.setSquare45 ||
                    GeometryKind.setSquare60 => 'set_square',
                    GeometryKind.compass => 'compass',
                  },
                  label: kind.label,
                  ticked: widget.geometry.of(kind) != null,
                  onTap: () => widget.onToggleGeometry(kind),
                ),
            ],
          },
        ],
      },
    ),
  );

  List<Widget> _menu() => [
    _swap(_List.tools, 'tools'),
    _swap(_List.dateAndTime, 'clock'),
    _swap(_List.geometry, 'ruler'),
    _open(MoreTool.note),
    _open(MoreTool.image),
    if (widget.onBackground case final open?)
      _Entry(
        key: const ValueKey('more-background'),
        icon: 'background',
        label: 'Page background',
        onTap: open,
      ),
    if (widget.onExit case final exit?) ...[
      const SizedBox(height: 8),
      ExitButton(key: const ValueKey('exit-app'), onExit: exit),
    ],
  ];

  Widget _swap(_List list, String icon) => _Entry(
    key: ValueKey('more-${list.name}'),
    icon: icon,
    label: list.label,
    onTap: () => setState(() => _list = list),
  );

  Widget _open(MoreTool tool) => _Entry(
    key: ValueKey('more-${tool.name}'),
    icon: tool.icon,
    label: tool.label,
    onTap: () => widget.onOpen(tool),
  );
}

class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.ticked = false,
    this.bold = false,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool ticked, bold;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: ticked,
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Row(
          children: [
            SymbolIcon(icon, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 15,
                  fontWeight: bold ? FontWeight.w700 : null,
                ),
              ),
            ),
            if (ticked)
              const SymbolIcon('check', size: 20, color: BoardedColors.accent),
          ],
        ),
      ),
    ),
  );
}

/// The red Exit button (computers only).
class ExitButton extends StatelessWidget {
  const ExitButton({super.key, required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: onExit,
      icon: const SymbolIcon('close', size: 20, color: Colors.white),
      label: const Text('Exit Boarded'),
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(MorePanel.exitRed),
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 14),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
  );
}
