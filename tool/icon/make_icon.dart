// Builds the app icon from the owner's picture (design/icon/original.png).
//
//   dart run tool/icon/make_icon.dart
//   dart run flutter_launcher_icons        # Android, iOS and macOS icon files
// (this script writes the Windows .ico and the Linux PNGs itself).
//
// The picture is used as it is. Only two things are done to it:
//  * Android: launchers cut the icon round, which would take the B and the d
//    off, so the whole picture is made smaller, on the same blue;
//  * macOS: the blue corners are rounded, as every Mac icon's are.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

const int size = 1024;

/// The blue of the original.
final img.Color _blue = img.ColorRgb8(0x00, 0x4A, 0xAD);

/// Android shows at least this circle of an icon's layers, however it cuts them
/// (66 of 108 dp across).
const double _safeRadius = size * 33 / 108;

/// How big macOS draws the tile on the canvas.
const int _macTile = 824;

img.Image _shrunk(img.Image picture, int px) => img.copyResize(
  picture,
  width: px,
  height: px,
  interpolation: img.Interpolation.average,
);

/// How much of a pixel is white board (red gives it: the blue and the black
/// have none) and how much is black ink, 0..1.
(double, double) _boardAndInk(img.Pixel p) {
  final board = p.r / 255, blue = (p.b - p.r) / 173;
  return (board, (1 - board - blue).clamp(0.0, 1.0));
}

void _save(img.Image image, String path) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(image));
  stdout.writeln('wrote $path');
}

void main() {
  final original = img.decodePng(
    File('design/icon/original.png').readAsBytesSync(),
  )!;

  // 1. As it is: iOS (which rounds the corners itself), older Androids.
  final square = _shrunk(original, size);
  _save(square, 'design/icon/icon.png');

  // 2. macOS: the usual tile, 824 px of 1024, corners rounded.
  final tile = img.copyCrop(
    _shrunk(original, _macTile).convert(numChannels: 4),
    x: 0,
    y: 0,
    width: _macTile,
    height: _macTile,
    radius: _macTile * 0.22,
    antialias: true,
  );
  final mac = img.Image(width: size, height: size, numChannels: 4);
  const edge = (size - _macTile) ~/ 2;
  img.compositeImage(mac, tile, dstX: edge, dstY: edge);
  _save(mac, 'design/icon/icon-rounded.png');

  // 3. Android: how far the board and the word reach from the middle decides
  //    how small the picture gets.
  var reach = 0.0;
  var boardLeft = size, boardTop = size, boardRight = 0, boardBottom = 0;
  for (final p in square) {
    final (board, ink) = _boardAndInk(p);
    if (board + ink > 0.5) {
      reach = math.max(
        reach,
        math.sqrt(math.pow(p.x - size / 2, 2) + math.pow(p.y - size / 2, 2)),
      );
    }
    if (board > 0.5) {
      boardLeft = math.min(boardLeft, p.x);
      boardRight = math.max(boardRight, p.x);
      boardTop = math.min(boardTop, p.y);
      boardBottom = math.max(boardBottom, p.y);
    }
  }
  final small = (size * _safeRadius / reach).floor();
  final at = (size - small) ~/ 2;
  final background = img.Image(width: size, height: size);
  img.fill(background, color: _blue);
  _save(background, 'design/icon/icon-background.png');
  final front = img.Image(width: size, height: size, numChannels: 4);
  img.fill(front, color: _blue);
  img.compositeImage(front, _shrunk(original, small), dstX: at, dstY: at);
  _save(front, 'design/icon/icon-foreground.png');

  // 4. Android's one-colour icon: the board with the word cut out of it; where
  //    the word runs off the board it is drawn instead.
  final mono = img.Image(width: size, height: size, numChannels: 4);
  for (final p in square) {
    final (board, ink) = _boardAndInk(p);
    final onBoard =
        p.x >= boardLeft &&
        p.x <= boardRight &&
        p.y >= boardTop &&
        p.y <= boardBottom;
    final a = onBoard ? board : board + ink;
    mono.setPixelRgba(p.x, p.y, 255, 255, 255, (a * 255).round().clamp(0, 255));
  }
  final monoLayer = img.Image(width: size, height: size, numChannels: 4);
  img.compositeImage(monoLayer, _shrunk(mono, small), dstX: at, dstY: at);
  _save(monoLayer, 'design/icon/icon-monochrome.png');

  // 5. Windows, with every size it asks for (title bar 16, taskbar 24-48, ...):
  //    a single 256 px picture would be blurred when Windows shrinks it.
  final ico = _shrunk(original, 256);
  for (final px in [16, 20, 24, 32, 40, 48, 64, 128]) {
    ico.addFrame(_shrunk(original, px));
  }
  File('windows/runner/resources/app_icon.ico')
      .writeAsBytesSync(img.encodeIco(ico));
  stdout.writeln('wrote windows/runner/resources/app_icon.ico');

  // 6. Linux menu icons.
  for (final px in [64, 128, 256, 512]) {
    _save(_shrunk(original, px), 'packaging/linux/icons/$px.png');
  }
}
