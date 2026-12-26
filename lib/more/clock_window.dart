import 'dart:async';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../tools/more_tools.dart';
import 'floating_window.dart';

const _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// [d] in the order the device's country writes it: 6/7/2096 is 6 July, or
/// June 7 in the United States.
/// shortcut: only the countries that do not write the day first are listed,
/// use the intl package when the app is translated.
String formatDate(DateTime d, Locale locale) => switch (locale.countryCode) {
  'US' ||
  'PH' ||
  'PR' ||
  'GU' ||
  'VI' ||
  'AS' => '${d.month}/${d.day}/${d.year}',
  'CN' ||
  'JP' ||
  'KR' ||
  'TW' ||
  'HU' ||
  'LT' ||
  'MN' ||
  'SE' ||
  'CA' ||
  'IR' ||
  'ZA' => '${d.year}/${d.month}/${d.day}',
  _ => '${d.day}/${d.month}/${d.year}',
};

/// The time, the date or the day of the week, always the current one.
class ClockWindow extends StatefulWidget {
  const ClockWindow({super.key, required this.show});

  /// [MoreTool.time], [MoreTool.date] or [MoreTool.day].
  final MoreTool show;

  @override
  State<ClockWindow> createState() => _ClockWindowState();
}

class _ClockWindowState extends State<ClockWindow> {
  late final Timer _tick;
  DateTime _now = clock.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = clock.now();
      // Nothing shown is finer than a minute: redraw only when it changes.
      if (now.minute == _now.minute && now.difference(_now).inMinutes == 0) {
        return;
      }
      setState(() => _now = now);
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 76,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        switch (widget.show) {
          MoreTool.time => MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(_now),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          ),
          MoreTool.date => formatDate(
            _now,
            View.of(context).platformDispatcher.locale,
          ),
          _ => _days[_now.weekday - 1],
        },
        key: ValueKey('clock-${widget.show.name}'),
        style: bigDigits(size: 54),
      ),
    ),
  );
}
