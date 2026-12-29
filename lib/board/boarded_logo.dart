import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The name as on the app's icon, with a word that lies across its last letter
/// and grows and shrinks a little, as in Minecraft: another word each
/// time the side panel opens.
class BoardedLogo extends StatefulWidget {
  const BoardedLogo({super.key});

  static const splashes = ['Hi', 'Organic', 'Well done', 'Unslopped', 'Smooth'];

  /// Tests that wait until nothing moves any more would wait for ever.
  @visibleForTesting
  static bool moves = true;

  @override
  State<BoardedLogo> createState() => _BoardedLogoState();
}

class _BoardedLogoState extends State<BoardedLogo>
    with SingleTickerProviderStateMixin {
  final _splash =
      BoardedLogo.splashes[Random().nextInt(BoardedLogo.splashes.length)];

  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: 1,
  );
  late final _size = _pulse
      .drive(CurveTween(curve: Curves.easeInOut))
      .drive(Tween(begin: 0.9, end: 1.0));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Still for those who turned animations off on their device.
    if (BoardedLogo.moves && !MediaQuery.disableAnimationsOf(context)) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.value = 1;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    // Above and below the name there is room for the longest word.
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
    child: Center(
      heightFactor: 1,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text('Boarded', style: _letters(40, 650, context.colors.accent)),
          Positioned.fill(
            // The middle of the "d"; the middle of the word goes there.
            top: 23,
            right: 11,
            child: Align(
              alignment: Alignment.topRight,
              child: FractionalTranslation(
                translation: const Offset(0.5, -0.5),
                child: Transform.rotate(
                  angle: -pi / 4,
                  child: ScaleTransition(
                    scale: _size,
                    child: Text(
                      _splash,
                      style: _letters(18, 600, context.colors.onPanel).copyWith(
                        // An edge, to read it on the letters under it.
                        shadows: [
                          for (var i = 0; i < 8; i++)
                            Shadow(
                              color: context.colors.panel,
                              offset: Offset.fromDirection(i * pi / 4, 2),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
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
