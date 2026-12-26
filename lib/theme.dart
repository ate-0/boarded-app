import 'package:material_ui/material_ui.dart';

import 'look/controls.dart';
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
  final colors = _colours(look, dark);
  final windows = look == AppLook.windows;
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(style.button),
    side: windows ? BorderSide(color: colors.outlineVariant) : BorderSide.none,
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
        foregroundColor: look == AppLook.android
            ? colors.secondary
            : colors.onSurface,
        backgroundColor: look == AppLook.android
            ? null
            : colors.surfaceContainerHighest,
        shape: buttonShape,
      ),
    ),
    // Google's ripple; elsewhere what is pressed only turns gray.
    splashFactory: look == AppLook.android ? null : NoSplash.splashFactory,
    sliderTheme: _slider(look, colors),
    textSelectionTheme: TextSelectionThemeData(cursorColor: colors.secondary),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.surfaceContainerHighest,
      contentTextStyle: TextStyle(color: colors.onSurface),
      actionTextColor: colors.secondary,
    ),
  );
}

ColorScheme _colours(AppLook look, bool dark) {
  // From Boarded's blue Android makes these grays, a little blue themselves.
  final android = ColorScheme.fromSeed(
    seedColor: BoardedColors.button,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: BoardedColors.button,
    onPrimary: Colors.white,
    secondary: dark ? const Color(0xFF8AB4FF) : const Color(0xFF2360CC),
    surfaceDim: dark ? null : const Color(0xFFE8EAED),
  );
  return switch ((look, dark)) {
    (AppLook.android, _) => android,
    (AppLook.windows, true) => android.copyWith(
      surface: const Color(0xFF202020),
      surfaceDim: const Color(0xFF1C1C1C),
      surfaceContainerLowest: const Color(0xFF1C1C1C),
      surfaceContainer: const Color(0xFF2C2C2C),
      surfaceContainerHighest: const Color(0xFF3D3D3D),
      secondaryContainer: const Color(0xFF333333),
      onSecondaryContainer: Colors.white,
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFCFCFCF),
      outline: const Color(0xFF9A9A9A),
      outlineVariant: const Color(0xFF484848),
    ),
    (AppLook.windows, false) => android.copyWith(
      surface: const Color(0xFFF3F3F3),
      surfaceDim: const Color(0xFFE6E6E6),
      surfaceContainerLowest: Colors.white,
      surfaceContainer: const Color(0xFFF9F9F9),
      surfaceContainerHighest: const Color(0xFFEAEAEA),
      secondaryContainer: const Color(0xFFDEDEDE),
      onSecondaryContainer: const Color(0xFF1B1B1B),
      onSurface: const Color(0xFF1B1B1B),
      onSurfaceVariant: const Color(0xFF5D5D5D),
      outline: const Color(0xFF868686),
      outlineVariant: const Color(0xFFD1D1D1),
    ),
    (AppLook.mac, true) => android.copyWith(
      surface: const Color(0xFF1C1C1E),
      surfaceDim: const Color(0xFF161618),
      surfaceContainerLowest: const Color(0xFF1C1C1E),
      surfaceContainer: const Color(0xFF2C2C2E),
      surfaceContainerHighest: const Color(0xFF3A3A3C),
      secondaryContainer: const Color(0xFF48484A),
      onSecondaryContainer: Colors.white,
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFC7C7CC),
      outline: const Color(0xFF8E8E93),
      outlineVariant: const Color(0xFF48484A),
    ),
    (AppLook.mac, false) => android.copyWith(
      surface: const Color(0xFFF2F2F7),
      surfaceDim: const Color(0xFFE5E5EA),
      surfaceContainerLowest: Colors.white,
      surfaceContainer: const Color(0xFFF8F8FA),
      surfaceContainerHighest: const Color(0xFFE5E5EA),
      secondaryContainer: const Color(0xFFD1D1D6),
      onSecondaryContainer: const Color(0xFF1C1C1E),
      onSurface: const Color(0xFF1C1C1E),
      onSurfaceVariant: const Color(0xFF5C5C60),
      outline: const Color(0xFF8E8E93),
      outlineVariant: const Color(0xFFD1D1D6),
    ),
  };
}

SliderThemeData _slider(AppLook look, ColorScheme colors) => switch (look) {
  // Google's new slider: a thick line and an upright handle.
  AppLook.android => SliderThemeData(
    // ignore: deprecated_member_use
    year2023: false,
    trackHeight: 12,
    thumbSize: const WidgetStatePropertyAll(Size(4, 28)),
    activeTrackColor: colors.primary,
    inactiveTrackColor: colors.surfaceContainerHighest,
    thumbColor: colors.primary,
    overlayShape: SliderComponentShape.noOverlay,
  ),
  AppLook.windows => SliderThemeData(
    trackHeight: 4,
    activeTrackColor: colors.primary,
    inactiveTrackColor: colors.outline,
    thumbShape: SliderDot(
      colour: colors.surfaceContainerHighest,
      edge: colors.outlineVariant,
      dot: colors.primary,
    ),
    overlayShape: SliderComponentShape.noOverlay,
  ),
  AppLook.mac => SliderThemeData(
    trackHeight: 4,
    activeTrackColor: colors.primary,
    inactiveTrackColor: colors.outlineVariant,
    thumbShape: SliderDot(colour: Colors.white, edge: colors.outline),
    overlayShape: SliderComponentShape.noOverlay,
  ),
};
