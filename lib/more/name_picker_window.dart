import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../storage/settings_store.dart';
import '../theme.dart';
import 'floating_window.dart';

/// Picks a random name from the class list (kept between sessions); by default
/// nobody is picked twice until everyone has had a turn.
class NamePickerWindow extends StatefulWidget {
  const NamePickerWindow({super.key, required this.settings, this.random});

  final SettingsStore settings;
  final math.Random? random;

  static const String settingsKey = 'classList';

  @override
  State<NamePickerWindow> createState() => _NamePickerWindowState();
}

class _NamePickerWindowState extends State<NamePickerWindow> {
  late final math.Random _random = widget.random ?? math.Random();
  final _list = TextEditingController();
  List<String> _names = [];
  final List<String> _left = [];
  bool _loading = true;
  bool _editing = false;
  bool _noRepeats = true;
  String? _shown;
  Timer? _spin;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _spin?.cancel();
    _list.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final saved = (await widget.settings.load())[NamePickerWindow.settingsKey];
    if (!mounted) return;
    final names = saved is List
        ? saved.whereType<String>().toList()
        : <String>[];
    setState(() {
      _names = names;
      _list.text = names.join('\n');
      _editing = names.isEmpty;
      _loading = false;
    });
  }

  Future<void> _save() async {
    final names = [
      for (final line in _list.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    setState(() {
      _names = names;
      _left.clear();
      _shown = null;
      _editing = names.isEmpty;
    });
    await widget.settings.change(
      (values) => values[NamePickerWindow.settingsKey] = names,
    );
  }

  void _pick() {
    if (_names.isEmpty || _spin != null) return;
    if (!_noRepeats || _left.isEmpty) {
      _left
        ..clear()
        ..addAll(_names);
    }
    final chosen = _left[_random.nextInt(_left.length)];
    if (_noRepeats) _left.remove(chosen);
    var frames = 0;
    _spin = Timer.periodic(const Duration(milliseconds: 70), (t) {
      setState(() {
        if (++frames >= 10) {
          t.cancel();
          _spin = null;
          _shown = chosen;
        } else {
          _shown = _names[_random.nextInt(_names.length)];
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox(height: 120);
    return _editing ? _editor() : _picker();
  }

  Widget _editor() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Your class: one name per line',
        style: TextStyle(color: context.colors.onPanelMuted, fontSize: 13),
      ),
      const SizedBox(height: 6),
      TextField(
        key: const ValueKey('picker-names'),
        controller: _list,
        minLines: 6,
        maxLines: 10,
        style: TextStyle(color: context.colors.onPanel, fontSize: 16),
        cursorColor: context.colors.accent,
        decoration: InputDecoration(
          filled: true,
          fillColor: context.colors.panelSunken,
          hintText: 'Amira\nBen\nChloe',
          hintStyle: TextStyle(color: context.colors.onPanelMuted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      const SizedBox(height: 8),
      WindowButton(
        key: const ValueKey('picker-save'),
        label: 'Save list',
        colour: context.colors.accent,
        textColour: Colors.white,
        onTap: _save,
      ),
    ],
  );

  Widget _picker() {
    final status = _noRepeats && _left.isNotEmpty
        ? '${_left.length} of ${_names.length} still to pick'
        : '${_names.length} names';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 84,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _shown ?? "Who's next?",
                key: const ValueKey('picker-result'),
                style: TextStyle(
                  color: _shown == null
                      ? context.colors.onPanelMuted
                      : (_spin == null
                            ? context.colors.onPanel
                            : context.colors.onPanelMuted),
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        Text(
          status,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colors.onPanelMuted, fontSize: 13),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: WindowButton(
                key: const ValueKey('picker-pick'),
                label: 'Pick a name',
                colour: context.colors.accent,
                textColour: Colors.white,
                onTap: _spin == null ? _pick : null,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: WindowButton(
                key: const ValueKey('picker-edit'),
                label: 'Edit list',
                fontSize: 15,
                onTap: () => setState(() => _editing = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Switch(
              key: const ValueKey('picker-no-repeat'),
              value: _noRepeats,
              onChanged: (v) => setState(() {
                _noRepeats = v;
                _left.clear();
              }),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'No repeats until everyone is picked',
                style: TextStyle(color: context.colors.onPanel, fontSize: 13),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
