import 'package:material_ui/material_ui.dart';

/// The colours that are the same in dark and in light mode: of what lies on the
/// page itself and around it. Bars, panels and windows take theirs from
/// [PanelColors].
abstract final class BoardedColors {
  static const board = Color(0xFFFFFFFF);
  static const accent = Color(0xFF4C8DFF);
  // Buttons with white text on them: deep enough to read from the back row.
  static const button = Color(0xFF2F6FE0);
  static const handle = Color(0xFF6E6E73);
  // Around the pages of a PDF or a slide; between the two sides of split screen.
  static const aroundPages = Color(0xFFE8EAED);
  static const divider = Color(0xFFDADCE0);
  static const barShadow = Color(0x66000000);
}

/// Only on the button that confirms a deletion (confirmDelete); all others are
/// blue and white.
const Color deleteRed = Color(0xFFD93025);

/// The colours of the bars, panels and windows: `context.colors`. [dark] is
/// Boarded's look from the concept, a white board with dark floating controls;
/// [light] is for who turns Dark mode off.
class PanelColors extends ThemeExtension<PanelColors> {
  const PanelColors._({
    required this.isDark,
    required this.panel,
    required this.panelRaised,
    required this.panelSunken,
    required this.onPanel,
    required this.onPanelMuted,
    required this.accent,
    required this.line,
    required this.edge,
    required this.swatchEdge,
    required this.chosenShape,
    required this.operatorKey,
    required this.alert,
    required this.alertText,
  });

  static const dark = PanelColors._(
    isDark: true,
    panel: Color(0xFF1E1F22),
    panelRaised: Color(0xFF2B2D31),
    panelSunken: Color(0xFF15161A),
    // The icon colour of the Material Symbols in the original Assets folder.
    onPanel: Color(0xFFE3E3E3),
    onPanelMuted: Color(0xFF6E7178),
    accent: BoardedColors.accent,
    line: Color(0xFF3A3C42),
    edge: Color(0x29FFFFFF),
    swatchEdge: Color(0x33FFFFFF),
    chosenShape: Color(0xFF253A63),
    operatorKey: Color(0xFF3A3D45),
    alert: Color(0xFFFF6B6B),
    alertText: Color(0xFFFF8A80),
  );

  static const light = PanelColors._(
    isDark: false,
    panel: Color(0xFFEEEDF4),
    panelRaised: Color(0xFFE2E2E9),
    panelSunken: Color(0xFFFFFFFF),
    onPanel: Color(0xFF1A1B20),
    onPanelMuted: Color(0xFF5B5E68),
    accent: Color(0xFF2360CC),
    line: Color(0xFFC5C6D0),
    edge: Color(0xFFC5C6D0),
    swatchEdge: Color(0xFFC5C6D0),
    chosenShape: Color(0xFFD9E2FF),
    operatorKey: Color(0xFFDCE2F9),
    alert: Color(0xFFBA1A1A),
    alertText: Color(0xFFBA1A1A),
  );

  final bool isDark;

  /// A bar, panel or window; what is raised on it; what is sunk in it.
  final Color panel, panelRaised, panelSunken;

  /// Words and icons, and the small gray words under them.
  final Color onPanel, onPanelMuted;

  /// The blue of what is chosen.
  final Color accent;

  /// Around the options in a panel; around the panels themselves, in place of
  /// a shadow (it keeps their edge in view on dark pages); around a colour.
  final Color line, edge, swatchEdge;

  final Color chosenShape, operatorKey;

  /// A window's "time's up" and errors, and small words about an error.
  final Color alert, alertText;

  @override
  PanelColors copyWith() => this;

  @override
  PanelColors lerp(PanelColors? other, double t) =>
      t < 0.5 ? this : other ?? this;
}

extension PanelColorsOf on BuildContext {
  /// A control shown on its own, without [boardedTheme], is dark.
  PanelColors get colors =>
      Theme.of(this).extension<PanelColors>() ?? PanelColors.dark;
}

/// The thin line around the controls and windows.
BorderSide thinEdge(BuildContext context) =>
    BorderSide(color: context.colors.edge);

/// Whether the settings kept on the device say dark: yes, unless it was
/// turned off.
bool darkMode(Map<String, Object?> values) => values['darkMode'] != false;

ThemeData boardedTheme({bool dark = true}) {
  final panels = dark ? PanelColors.dark : PanelColors.light;
  // Buttons are blue and white; red is only for confirming a deletion
  // (confirmDelete).
  final scheme = ColorScheme.fromSeed(
    seedColor: BoardedColors.accent,
    primary: BoardedColors.button,
    onPrimary: Colors.white,
  );
  return ThemeData(
    colorScheme: scheme,
    extensions: [panels],
    scaffoldBackgroundColor: BoardedColors.board,
    drawerTheme: DrawerThemeData(
      backgroundColor: panels.panel,
      scrimColor: const Color(0x8A000000),
    ),
    // Messages look like Boarded's own windows, as the popups do.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: panels.panel,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: panels.edge),
      ),
      contentTextStyle: _words(scheme, panels, 15),
      actionTextColor: panels.accent,
    ),
  );
}

// With its font: a style of our own has none.
TextStyle _words(
  ColorScheme scheme,
  PanelColors panels,
  double size, [
  FontWeight? weight,
]) =>
    ThemeData(colorScheme: scheme).textTheme.bodyMedium!
        .copyWith(color: panels.onPanel, fontSize: size, fontWeight: weight);

/// Shows a question or a message box that looks like Boarded's own windows
/// (the calculator, the timer), with their buttons.
Future<T?> showPopup<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: (context) {
    final theme = Theme.of(context);
    final panels = context.colors;
    TextStyle words(double size, [FontWeight? weight]) =>
        _words(theme.colorScheme, panels, size, weight);
    final button = ButtonStyle(
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(64, 42)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 20),
      ),
    );
    return Theme(
      data: theme.copyWith(
        dialogTheme: DialogThemeData(
          backgroundColor: panels.panel,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: thinEdge(context),
          ),
          titleTextStyle: words(18, FontWeight.w600),
          contentTextStyle: words(15),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: button.copyWith(
            textStyle: WidgetStatePropertyAll(words(16, FontWeight.w500)),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: button.copyWith(
            foregroundColor: WidgetStatePropertyAll(panels.onPanel),
            backgroundColor: WidgetStatePropertyAll(panels.panelRaised),
            textStyle: WidgetStatePropertyAll(words(16, FontWeight.w500)),
          ),
        ),
      ),
      child: Builder(builder: builder),
    );
  },
);
