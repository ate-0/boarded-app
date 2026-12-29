import 'dart:io';
import 'dart:isolate';

import 'package:pptxed/pptxed.dart';

import '../document/document_source.dart';

/// A PowerPoint read by pptxed, as a document of Boarded.
class SlideSource extends SlideDeck implements DocumentSource {
  SlideSource.of(super.deck, {super.images, super.fonts}) : super.of();

  /// Reads the PowerPoint at [path] (parsed away from the screen's thread).
  /// Throws a `SlideFileException` when it cannot be shown.
  static Future<SlideSource> open(String path) async {
    final bytes = await File(path).readAsBytes();
    return SlideSource.of(
      await Isolate.run(() => parsePptx(bytes, path: path)),
    );
  }
}
