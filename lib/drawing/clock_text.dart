import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import 'items.dart';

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

/// What a [TextItem] of [kind] says now: 9:05 PM (or 21:05, as the device is
/// set), 6/7/2096, or Friday.
String clockText(BuildContext context, ClockKind kind) {
  final now = clock.now();
  return switch (kind) {
    ClockKind.time => MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(now),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    ),
    ClockKind.date => formatDate(
      now,
      View.of(context).platformDispatcher.locale,
    ),
    ClockKind.day => _days[now.weekday - 1],
  };
}
