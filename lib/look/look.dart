import 'package:material_ui/material_ui.dart';

/// The looks Boarded can have. Only how things look: every button keeps its
/// place in all of them.
enum AppLook {
  android('Android');

  const AppLook(this.label);

  final String label;
}

/// What Settings says; [look] is null for the device's own.
typedef LookSettings = ({bool dark, AppLook? look});

/// Read from the settings kept on the device: dark, unless it was turned off.
LookSettings lookSettings(Map<String, Object?> values) => (
  dark: values['darkMode'] != false,
  look: AppLook.values.asNameMap()[values['look']],
);

/// What a look decides besides the colours, which are in the theme's
/// [ColorScheme]. How each control is drawn with it is in controls.dart.
class Look extends ThemeExtension<Look> {
  const Look({
    required this.kind,
    required this.bar,
    required this.pill,
    required this.panel,
    required this.window,
    required this.button,
    required this.choice,
    required this.swatch,
  });

  static const android = Look(
    kind: AppLook.android,
    bar: 14,
    pill: 12,
    panel: 12,
    window: 16,
    button: 10,
    choice: 9,
    swatch: 9,
  );

  static Look of(AppLook kind) => switch (kind) {
    AppLook.android => android,
  };

  final AppLook kind;

  /// How round the corners are: of the main bar, the small bars (zoom, undo,
  /// pages), tool panels, windows and question boxes, buttons, the options in
  /// a panel, and the colour squares.
  final double bar, pill, panel, window, button, choice, swatch;

  @override
  Look copyWith() => this;

  @override
  Look lerp(Look? other, double t) => t < 0.5 ? this : other ?? this;
}

extension LookOf on BuildContext {
  Look get look => Theme.of(this).extension<Look>() ?? Look.android;
  ColorScheme get colors => Theme.of(this).colorScheme;
}
