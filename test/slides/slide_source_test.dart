import 'dart:io';

import 'package:boarded/document/document_source.dart';
import 'package:boarded/slides/slide_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('openDocument opens a PowerPoint as slides', () async {
    final dir = await Directory.systemTemp.createTemp('slides');
    addTearDown(() => dir.delete(recursive: true));
    final copy = await File('test/slides/data/text.pptx')
        .copy('${dir.path}/Lesson 1.PPTX');
    final source = await openDocument(copy.path);
    expect(source, isA<SlideSource>());
    expect(source.pageSizes, hasLength(3));
    await source.dispose();
  });
}
