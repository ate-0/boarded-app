import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tools/toolbar.dart';
import '../widgets/controls.dart';
import 'boarded_logo.dart';

/// The grey bar on the edge of the board; tapping it opens [ActionsDrawer].
class ActionsHandle extends StatelessWidget {
  const ActionsHandle({super.key, required this.onOpen, this.left = false});

  /// On the left edge (the main bar is on the right).
  final bool left;

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.36;
    return Semantics(
      key: const ValueKey('actions-handle'),
      container: true,
      button: true,
      label: 'Actions menu',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpen,
        child: SizedBox(
          width: 28,
          height: height,
          child: Align(
            alignment: left ? Alignment.centerLeft : Alignment.centerRight,
            child: Container(
              width: 6,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: BoardedColors.handle,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One entry in the actions menu.
class BoardAction {
  const BoardAction({
    required this.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.mirrored = false,
  });

  final String key;
  final String icon;

  /// The icon drawn as its mirror image (the board on the other side).
  final bool mirrored;
  final String title;
  final String subtitle;

  /// Null when there is nothing to do yet; the [subtitle] says why.
  final VoidCallback? onTap;
}

/// The side panel sliding in over the dimmed board, in three tabs: Quick
/// actions (what fits the mode the app is in), Debug and Settings.
class ActionsDrawer extends StatelessWidget {
  const ActionsDrawer({
    super.key,
    required this.actions,
    required this.debug,
    required this.settings,
    this.open,
    this.left = false,
  });

  /// Above the quick actions: the [OpenRow].
  final Widget? open;
  final List<BoardAction> actions, debug;
  final List<Widget> settings;

  /// Slides in from the left (the main bar is on the right).
  final bool left;

  static const _corner = Radius.circular(18);

  @override
  Widget build(BuildContext context) => Drawer(
    width: 320,
    shape: RoundedRectangleBorder(
      borderRadius: left
          ? const BorderRadius.horizontal(right: _corner)
          : const BorderRadius.horizontal(left: _corner),
    ),
    child: SafeArea(
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            TabBar(
              labelPadding: EdgeInsets.symmetric(horizontal: 4),
              labelColor: context.colors.onPanel,
              unselectedLabelColor: context.colors.onPanelMuted,
              indicatorColor: context.colors.accent,
              dividerColor: context.colors.panelRaised,
              tabs: [
                Tab(key: ValueKey('tab-actions'), text: 'Quick actions'),
                Tab(key: ValueKey('tab-debug'), text: 'Debug'),
                Tab(key: ValueKey('tab-settings'), text: 'Settings'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _page([?open, ...actions.map(_tile)]),
                  _page(debug.map(_tile).toList()),
                  _page(settings),
                ],
              ),
            ),
            // On a low screen the rows need the room.
            if (MediaQuery.sizeOf(context).height >= 480) const BoardedLogo(),
          ],
        ),
      ),
    ),
  );

  Widget _page(List<Widget> children) =>
      ListView(padding: const EdgeInsets.all(12), children: children);

  Widget _tile(BoardAction a) => _ActionTile(
    key: ValueKey(a.key),
    icon: a.icon,
    title: a.title,
    subtitle: a.subtitle,
    onTap: a.onTap,
    mirrored: a.mirrored,
  );
}

TextStyle _titleStyle(BuildContext context) => TextStyle(
  color: context.colors.onPanel,
  fontSize: 16,
  fontWeight: FontWeight.w600,
);
TextStyle _detailStyle(BuildContext context) =>
    TextStyle(color: context.colors.onPanelMuted, fontSize: 13);

/// Where a file opens: on the whole screen, or on one side of the board.
enum OpenPlace { left, whole, right }

/// Opens a PDF or a PowerPoint: one row of three buttons. The one chosen is
/// how the open file is shown now; pressed again, it asks for another file.
class OpenRow extends StatelessWidget {
  const OpenRow({super.key, required this.place, required this.onOpen});

  /// Null while only the board is in view.
  final OpenPlace? place;
  final ValueChanged<OpenPlace> onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PDF or PPTX', style: _titleStyle(context)),
        const SizedBox(height: 8),
        Row(
          spacing: 6,
          children: [
            _button(
              context,
              OpenPlace.left,
              'action-split-right',
              'File on the left, board on the right',
              (ink) => Transform.flip(
                flipX: true,
                child: SymbolIcon('split', color: ink),
              ),
            ),
            Expanded(
              child: _button(
                context,
                OpenPlace.whole,
                'action-pdf-mode',
                'Open on the whole screen',
                (ink) => Text(
                  'Open',
                  style: _titleStyle(context).copyWith(color: ink),
                ),
              ),
            ),
            _button(
              context,
              OpenPlace.right,
              'action-split-left',
              'File on the right, board on the left',
              (ink) => SymbolIcon('split', color: ink),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _button(
    BuildContext context,
    OpenPlace to,
    String key,
    String name,
    Widget Function(Color ink) child,
  ) {
    final chosen = to == place;
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: chosen,
      label: name,
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: InkWell(
          key: ValueKey(key),
          onTap: () => onOpen(to),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: to == OpenPlace.whole ? null : 64,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: chosen ? colors.panelRaised : null,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: chosen ? colors.accent : colors.line),
            ),
            child: child(chosen ? colors.accent : colors.onPanel),
          ),
        ),
      ),
    );
  }
}

/// A switch in the Settings tab.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    title: Text(title, style: _titleStyle(context)),
    subtitle: Text(subtitle, style: _detailStyle(context)),
    value: value,
    onChanged: onChanged,
  );
}

/// Settings: "Main bar place", left, right or bottom.
class BarPlaceSetting extends StatelessWidget {
  const BarPlaceSetting({
    super.key,
    required this.place,
    required this.onChanged,
  });

  final BarPlace place;
  final ValueChanged<BarPlace> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    title: Text('Main bar place', style: _titleStyle(context)),
    trailing: DropdownButton<BarPlace>(
      key: const ValueKey('bar-place'),
      value: place,
      dropdownColor: context.colors.panelRaised,
      iconEnabledColor: context.colors.onPanel,
      style: Theme.of(context).textTheme.bodyLarge!
          .copyWith(color: context.colors.onPanel),
      items: [
        for (final p in BarPlace.values)
          DropdownMenuItem(value: p, child: Text(p.label)),
      ],
      onChanged: (p) => onChanged(p!),
    ),
  );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.mirrored = false,
  });

  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool mirrored;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: ListTile(
      enabled: onTap != null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: mirrored
          ? Transform.flip(flipX: true, child: SymbolIcon(icon))
          : SymbolIcon(icon),
      title: Text(title, style: _titleStyle(context)),
      subtitle: Text(subtitle, style: _detailStyle(context)),
      onTap: onTap,
    ),
  );
}

/// The bar between the board and the PDF in split screen: drag it to change
/// how much room each side gets. It follows the finger from the first touch.
class SplitDivider extends StatefulWidget {
  const SplitDivider({
    super.key,
    required this.width,
    required this.onDrag,
    required this.onDragEnd,
  });

  final double width;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;

  @override
  State<SplitDivider> createState() => _SplitDividerState();
}

class _SplitDividerState extends State<SplitDivider> {
  double? _lastX;

  @override
  Widget build(BuildContext context) => Semantics(
    key: const ValueKey('split-divider'),
    label: 'Drag to resize',
    child: MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (d) => _lastX = d.globalPosition.dx,
        onHorizontalDragUpdate: (d) {
          final x = d.globalPosition.dx;
          widget.onDrag(x - (_lastX ?? x - d.delta.dx));
          _lastX = x;
        },
        onHorizontalDragEnd: (_) {
          _lastX = null;
          widget.onDragEnd();
        },
        child: Container(
          width: widget.width,
          color: BoardedColors.divider,
          alignment: Alignment.center,
          child: Container(
            width: 4,
            height: 56,
            decoration: BoxDecoration(
              color: BoardedColors.handle,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    ),
  );
}
