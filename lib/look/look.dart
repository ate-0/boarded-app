import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The looks Boarded can have. Only how things look: every button keeps its
/// place in all of them.
enum AppLook {
  android('Android'),
  windows('Windows'),
  mac('macOS');

  const AppLook(this.label);

  final String label;
}

/// The look that belongs to this device ("Automatic" in Settings).
AppLook get deviceLook => switch (defaultTargetPlatform) {
  TargetPlatform.windows => AppLook.windows,
  TargetPlatform.macOS || TargetPlatform.iOS => AppLook.mac,
  _ => AppLook.android,
};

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

  /// Half a circle at each end, whatever the height.
  static const double _round = 100;

  /// Google's Material 3.
  static const android = Look(
    kind: AppLook.android,
    bar: _round,
    pill: _round,
    panel: 20,
    window: 28,
    button: _round,
    choice: 12,
    swatch: _round,
  );

  /// Windows 11 (the sizes of Microsoft's own controls).
  static const windows = Look(
    kind: AppLook.windows,
    bar: 8,
    pill: 8,
    panel: 8,
    window: 8,
    button: 4,
    choice: 4,
    swatch: 4,
  );

  static const mac = Look(
    kind: AppLook.mac,
    bar: 14,
    pill: 14,
    panel: 14,
    window: 16,
    button: 8,
    choice: 8,
    swatch: _round,
  );

  static Look of(AppLook kind) => switch (kind) {
    AppLook.android => android,
    AppLook.windows => windows,
    AppLook.mac => mac,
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
