import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../storage/settings_store.dart';
import '../tools/more_tools.dart';
import 'calculator_window.dart';
import 'dice_window.dart';
import 'floating_window.dart';
import 'name_picker_window.dart';
import 'timer_window.dart';

/// The open tool windows (calculator, timer...) over the whole screen: where
/// each one is, and which lies on top. Touches beside them go through.
class ToolWindows extends StatefulWidget {
  const ToolWindows({super.key, required this.settings, this.random});

  /// Where the name picker keeps its class list.
  final SettingsStore settings;

  /// The dice and the name picker; a new random one by default.
  final math.Random? random;

  @override
  State<ToolWindows> createState() => ToolWindowsState();
}

class ToolWindowsState extends State<ToolWindows> {
  /// The last is on top.
  final Map<WindowTool, Offset> _windows = {};
  Size _screen = Size.zero;

  /// Opens [tool]'s window, or brings it to the front.
  void open(WindowTool tool) =>
      setState(() => _windows[tool] = _windows.remove(tool) ?? _spot());

  /// Where a new window goes: beside the toolbar, each one a little lower.
  Offset _spot() {
    final n = _windows.length.toDouble();
    return Offset(96 + 28 * n, 24 + 28 * n);
  }

  void _move(WindowTool tool, Offset delta) {
    final at = _windows[tool];
    if (at == null) return;
    setState(
      () => _windows[tool] = Offset(
        (at.dx + delta.dx).clamp(-200, math.max(0, _screen.width - 100)),
        (at.dy + delta.dy).clamp(0, math.max(0, _screen.height - 56)),
      ),
    );
  }

  void _raise(WindowTool tool) {
    if (_windows.keys.last == tool) return;
    setState(() => _windows[tool] = _windows.remove(tool)!);
  }

  Widget _body(WindowTool tool) => switch (tool) {
    WindowTool.calculator => const CalculatorWindow(),
    WindowTool.timer => const TimerWindow(),
    WindowTool.stopwatch => const StopwatchWindow(),
    WindowTool.picker => NamePickerWindow(
      settings: widget.settings,
      random: widget.random,
    ),
    WindowTool.dice => DiceWindow(random: widget.random),
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _screen = box.biggest;
      return Stack(
        children: [
          for (final MapEntry(key: tool, value: at) in _windows.entries)
            Positioned(
              key: ValueKey('window-${tool.name}'),
              left: at.dx,
              top: at.dy,
              child: Listener(
                onPointerDown: (_) => _raise(tool),
                child: ConstrainedBox(
                  // Small screens: the window shrinks to fit rather than being cut off.
                  constraints: BoxConstraints(
                    maxWidth: math.max(200, _screen.width - 16),
                    maxHeight: math.max(200, _screen.height - 16),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topLeft,
                    child: FloatingWindow(
                      tool: tool,
                      onDrag: (delta) => _move(tool, delta),
                      onClose: () => setState(() => _windows.remove(tool)),
                      child: _body(tool),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
