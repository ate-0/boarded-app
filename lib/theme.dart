import 'package:material_ui/material_ui.dart';

import 'look/look.dart';

/// The colours of what lies on the page itself: the same in dark and in
/// light mode. The controls take theirs from the theme ([boardedTheme]).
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
ThemeData boardedTheme({bool dark = true}) {
  final seeded = ColorScheme.fromSeed(
    seedColor: BoardedColors.button,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: BoardedColors.button,
    onPrimary: Colors.white,
    secondary: dark ? const Color(0xFF5592FF) : const Color(0xFF2360CC),
    surfaceDim: dark ? null : const Color(0xFFE8EAED),
  );
  // Boarded's own dark grays.
  final colors = !dark
      ? seeded
      : seeded.copyWith(
          surface: const Color(0xFF15161A),
          surfaceDim: const Color(0xFF111215),
          surfaceContainerLowest: const Color(0xFF15161A),
          surfaceContainer: const Color(0xFF1E1F22),
          surfaceContainerHighest: const Color(0xFF2B2D31),
          secondaryContainer: const Color(0xFF3A3D45),
          onSecondaryContainer: const Color(0xFFE3E3E3),
          onSurface: const Color(0xFFE3E3E3),
          onSurfaceVariant: const Color(0xFF9DA0A8),
          outlineVariant: const Color(0xFF424346),
        );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Corners.button),
  );
  final windowShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Corners.window),
  );
  return ThemeData(
    colorScheme: colors,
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
    textSelectionTheme: TextSelectionThemeData(cursorColor: colors.secondary),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.surfaceContainerHighest,
      contentTextStyle: TextStyle(color: colors.onSurface),
      actionTextColor: colors.secondary,
    ),
  );
}
