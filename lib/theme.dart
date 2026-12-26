import 'package:material_ui/material_ui.dart';

import 'look/look.dart';

/// The colours of what lies on the page itself: the same in every look, dark
/// or light. The controls take theirs from the theme ([boardedTheme]).
abstract final class BoardedColors {
  static const board = Color(0xFFFFFFFF);
  static const accent = Color(0xFF4C8DFF);
  static const button = Color(0xFF2F6FE0);
  static const handle = Color(0xFF6E6E73);
}

/// Only on the button that confirms a deletion (confirmDelete); all others are
/// blue and white.
const Color deleteRed = Color(0xFFD93025);

/// The app's theme. In its colours:
/// - `surfaceContainer`: bars, panels and windows; `surfaceContainerHighest`:
///   what is raised on them; `surfaceContainerLowest`: what is sunk in them;
/// - `primary`: blue with white on it, deep enough to read from the back row;
///   `secondary`: blue for words, icons and lines;
/// - `surface`: a whole screen (the file chooser); `surfaceDim`: around the
///   pages of a PDF or a slide.
ThemeData boardedTheme({AppLook look = AppLook.android, bool dark = true}) {
  final style = Look.of(look);
  final colors = ColorScheme.fromSeed(
    seedColor: BoardedColors.button,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: BoardedColors.button,
    onPrimary: Colors.white,
    secondary: dark ? const Color(0xFF8AB4FF) : const Color(0xFF2360CC),
    surfaceDim: dark ? null : const Color(0xFFE8EAED),
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(style.button),
  );
  final windowShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(style.window),
  );
  return ThemeData(
    colorScheme: colors,
    extensions: [style],
    scaffoldBackgroundColor: BoardedColors.board,
    drawerTheme: DrawerThemeData(
      backgroundColor: colors.surfaceContainer,
      scrimColor: const Color(0x8A000000),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainer,
      shape: windowShape,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: buttonShape),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.secondary,
        shape: buttonShape,
      ),
    ),
    sliderTheme: SliderThemeData(
      // Google's new slider: a thick line and an upright handle.
      // ignore: deprecated_member_use
      year2023: false,
      trackHeight: 12,
      thumbSize: const WidgetStatePropertyAll(Size(4, 28)),
      activeTrackColor: colors.primary,
      inactiveTrackColor: colors.surfaceContainerHighest,
      thumbColor: colors.primary,
      overlayShape: SliderComponentShape.noOverlay,
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: colors.secondary),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.surfaceContainerHighest,
      contentTextStyle: TextStyle(color: colors.onSurface),
      actionTextColor: colors.secondary,
    ),
  );
}
