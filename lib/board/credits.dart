import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';

typedef Credit = ({String name, String what, String licence, String url});

const _mit = 'MIT License';
const _bsd = 'BSD 3-Clause License';
const _apache = 'Apache License 2.0';
const _openFont = 'SIL Open Font License 1.1';

/// The work of others in Boarded: what the README's Credits name too.
const List<Credit> credits = [
  (
    name: 'Material Symbols',
    what: 'Icons',
    licence: _apache,
    url: 'https://fonts.google.com/icons',
  ),
  (
    name: 'Fredoka',
    what: 'The letters of the logo',
    licence: _openFont,
    url: 'https://github.com/hafontia/Fredoka-One',
  ),
  (
    name: 'Inter',
    what: 'Letters for writing on the board',
    licence: _openFont,
    url: 'https://github.com/rsms/inter',
  ),
  (
    name: 'Noto Sans Arabic',
    what: 'Arabic letters',
    licence: _openFont,
    url: 'https://github.com/notofonts/arabic',
  ),
  (
    name: 'pdfrx',
    what: 'Opens PDFs',
    licence: _mit,
    url: 'https://pub.dev/packages/pdfrx',
  ),
  (
    name: 'PDFium',
    what: 'Draws PDFs',
    licence: '$_bsd, $_apache',
    url: 'https://pdfium.googlesource.com/pdfium/',
  ),
  (
    name: 'flutter_svg',
    what: 'Draws the icons and tools',
    licence: _mit,
    url: 'https://pub.dev/packages/flutter_svg',
  ),
  (
    name: 'pptxed',
    what: 'Opens PowerPoints',
    licence: _mit,
    url: 'https://github.com/ate-0/pptxed',
  ),
  (
    name: 'Apache POI',
    what: "PowerPoint's shapes",
    licence: _apache,
    url: 'https://poi.apache.org/',
  ),
  (
    name: 'Carlito',
    what: 'Slide letters in place of Calibri',
    licence: _openFont,
    url: 'https://github.com/googlefonts/carlito',
  ),
  (
    name: 'Liberation',
    what: 'Slide letters in place of Arial, Times New Roman and Courier New',
    licence: _openFont,
    url: 'https://github.com/liberationfonts/liberation-fonts',
  ),
  (
    name: 'Caladea',
    what: 'Slide letters in place of Cambria',
    licence: _openFont,
    url: 'https://github.com/huertatipografica/Caladea',
  ),
  (
    name: 'video_player',
    what: 'Plays the videos in PowerPoints',
    licence: _bsd,
    url: 'https://pub.dev/packages/video_player',
  ),
  (
    name: 'video_player_win',
    what: 'The same on Windows',
    licence: _bsd,
    url: 'https://pub.dev/packages/video_player_win',
  ),
  (
    name: 'archive',
    what: 'Unpacks PowerPoints',
    licence: _mit,
    url: 'https://pub.dev/packages/archive',
  ),
  (
    name: 'xml',
    what: 'Reads PowerPoints',
    licence: _mit,
    url: 'https://pub.dev/packages/xml',
  ),
];

/// Lists the [credits]; a tap on one opens its page in the browser.
Future<void> showCredits(BuildContext context) => showPopup<void>(
  context,
  (context) => AlertDialog(
    key: const ValueKey('credits'),
    title: const Text('Credits'),
    contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
    content: SizedBox(
      width: 420,
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final (:name, :what, :licence, :url) in credits)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              title: Text(
                name,
                style: TextStyle(color: context.colors.onPanel, fontSize: 16),
              ),
              subtitle: Text(
                '$what\n$licence',
                style: TextStyle(
                  color: context.colors.onPanelMuted,
                  fontSize: 13,
                ),
              ),
              onTap: () => openInBrowser(url),
            ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        key: const ValueKey('credits-close'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);
