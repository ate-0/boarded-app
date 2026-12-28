import 'package:material_ui/material_ui.dart';

/// Whether the settings kept on the device say dark: yes, unless it was
/// turned off.
bool darkMode(Map<String, Object?> values) => values['darkMode'] != false;

/// How round the corners are: of the main bar, the small bars (zoom, undo,
/// pages), tool panels, the side panel, windows and question boxes, buttons,
/// the options in a panel, and the colour squares.
abstract final class Corners {
  static const double bar = 14,
      pill = 12,
      panel = 12,
      side = 18,
      window = 16,
      button = 10,
      choice = 9,
      swatch = 9;
}

extension ColoursOf on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
}
