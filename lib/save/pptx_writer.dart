import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../slides/ooxml.dart';
import '../slides/pptx_package.dart';

/// A picture (PNG) for a slide, and the part of the slide it covers (in
/// fractions).
typedef SlidePicture = ({Uint8List png, Rect part});

/// The PowerPoint [bytes] with [pictures] on top of its slides (by the slide's
/// number among those shown, from 0). All its other parts stay as they are.
Uint8List addToSlides(Uint8List bytes, Map<int, SlidePicture> pictures) {
  final package = PptxPackage.read(bytes);
  final parts = slideParts(package), size = slideSizeEmu(package);
  final zip = ZipDecoder().decodeBytes(bytes);

  void put(String part, XmlDocument xml) =>
      zip.add(ArchiveFile.bytes(part, utf8.encode(xml.toXmlString())));

  var n = 1;
  for (final MapEntry(key: index, value: picture) in pictures.entries) {
    final part = parts[index];
    final slide = package.xml(part)!;
    final tree = at(slide.rootElement, const ['cSld', 'spTree']);
    if (tree == null) throw SlideFileException.unreadable;

    while (zip.findFile('ppt/media/boarded$n.png') != null) {
      n++;
    }
    final media = 'ppt/media/boarded$n.png';
    zip.add(ArchiveFile.noCompress(media, picture.png.length, picture.png));

    // Files saved as "strict" name everything differently.
    final strict = slide.rootElement.name.namespaceUri!.startsWith(
      'http://purl.oclc.org/',
    );
    final relations = strict ? strictRelationshipsNs : relationshipsNs;

    final slash = part.lastIndexOf('/') + 1;
    final relsPart =
        '${part.substring(0, slash)}_rels/${part.substring(slash)}.rels';
    final rels =
        package.xml(relsPart) ??
        XmlDocument.parse(
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/'
          '2006/relationships"/>',
        );
    var id = 1;
    while (package.rels(part).containsKey('rIdBoarded$id')) {
      id++;
    }
    rels.rootElement.children.add(
      _element(
        '<Relationship xmlns="${rels.rootElement.name.namespaceUri}" '
        'Id="rIdBoarded$id" Type="$relations/image" Target="/$media"/>',
      ),
    );
    put(relsPart, rels);

    final shapeId =
        descendantsNamed(
          slide,
          'cNvPr',
        ).fold(0, (most, e) => math.max(most, intAttr(e, 'id', 0))) +
        1;
    int x(double of) => (of * size.width).round();
    int y(double of) => (of * size.height).round();
    final Rect(:left, :top, :width, :height) = picture.part;
    final drawing = strict
        ? 'http://purl.oclc.org/ooxml/drawingml/main'
        : 'http://schemas.openxmlformats.org/drawingml/2006/main';
    final element = _element(
      '<p:pic xmlns:p="${slide.rootElement.name.namespaceUri}" '
      'xmlns:a="$drawing" xmlns:r="$relations">'
      '<p:nvPicPr><p:cNvPr id="$shapeId" name="Boarded writing"/>'
      '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/>'
      '</p:nvPicPr>'
      '<p:blipFill><a:blip r:embed="rIdBoarded$id"/>'
      '<a:stretch><a:fillRect/></a:stretch></p:blipFill>'
      '<p:spPr><a:xfrm><a:off x="${x(left)}" y="${y(top)}"/>'
      '<a:ext cx="${x(width)}" cy="${y(height)}"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>',
    );
    // On top of the rest, but an extension list has to stay last.
    final last = child(tree, 'extLst');
    tree.children.insert(
      last == null ? tree.children.length : tree.children.indexOf(last),
      element,
    );
    put(part, slide);
  }

  const typesPart = '[Content_Types].xml';
  final types = package.xml(typesPart);
  if (types == null) throw SlideFileException.unreadable;
  final known = childrenNamed(
    types.rootElement,
    'Default',
  ).any((d) => attr(d, 'Extension')?.toLowerCase() == 'png');
  if (!known) {
    types.rootElement.children.insert(
      0,
      _element(
        '<Default xmlns="${types.rootElement.name.namespaceUri}" '
        'Extension="png" ContentType="image/png"/>',
      ),
    );
    put(typesPart, types);
  }
  return ZipEncoder().encodeBytes(zip);
}

XmlElement _element(String xml) => XmlDocument.parse(xml).rootElement.copy();
