import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../look/look.dart';

/// The name as on the app's icon, with a word under it that is another one
/// each time the side panel opens.
class BoardedLogo extends StatefulWidget {
  const BoardedLogo({super.key});

  static const splashes = ['Hi', 'Organic', 'Well done', 'Unslopped', 'Smooth'];

  @override
  State<BoardedLogo> createState() => _BoardedLogoState();
}

class _BoardedLogoState extends State<BoardedLogo> {
  final _splash =
      BoardedLogo.splashes[Random().nextInt(BoardedLogo.splashes.length)];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Boarded', style: _letters(36, 650, context.colors.secondary)),
        Text(_splash, style: _letters(18, 500, context.colors.onSurface)),
      ],
    ),
  );

  TextStyle _letters(double size, double weight, Color colour) => TextStyle(
    fontFamily: 'Fredoka',
    fontVariations: [FontVariation.weight(weight)],
    fontSize: size,
    height: 1.1,
    color: colour,
  );
}
