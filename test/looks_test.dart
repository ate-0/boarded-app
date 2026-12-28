// The looks (Settings: "App look" and "Dark mode"). To see every screen in all
// of them:
//
//   LOOK_PICTURES=<folder> flutter test test/looks_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/app.dart';
import 'package:boarded/look/look.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pdf/fake_pdf.dart';

final String? _pictures = Platform.environment['LOOK_PICTURES'];

/// Every look, dark and light.
final _all = [
  for (final look in AppLook.values)
    for (final dark in [true, false]) (look, dark),
];

String _name((AppLook, bool) one) =>
    '${one.$1.name}-${one.$2 ? 'dark' : 'light'}';

Map<String, Object?> _settings((AppLook, bool) one) => {
  'look': one.$1.name,
  'darkMode': one.$2,
  'slidesNoticeSeen': true,
  'classList': ['Amira', 'Ben', 'Chloe'],
};

/// Real letters and icons: only for the pictures.
Future<void> _fonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter';
  final google = '$root/bin/cache/artifacts/material_fonts';
  for (final (family, files) in [
    (
      'Roboto',
      [
        for (final weight in ['Regular', 'Medium', 'Bold'])
          '$google/Roboto-$weight.ttf',
      ],
    ),
    ('MaterialIcons', ['$google/MaterialIcons-Regular.otf']),
    ('Inter', ['assets/fonts/Inter-Regular.ttf']),
    ('Fredoka', ['assets/fonts/Fredoka.ttf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(File(file).readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }
}

/// How well [words] can be read on [back], from 1 to 21 (WCAG).
double _contrast(Color words, Color back) {
  final a = words.computeLuminance(), b = back.computeLuminance();
  return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

late Directory _temp;
late List<String> _files;

/// Files open when this is done, as on a slow device.
Completer<void>? _slow;

Future<void> _pump(
  WidgetTester tester,
  SettingsStore settings, {
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final values = await settings.load();
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: settings,
      looks: lookSettings(values),
      pdfLibrary: MemoryPdfLibrary(onDevice: _files),
      pdfNotes: MemoryPdfNotesStore(),
      pdfOpener: (_) async {
        await _slow?.future;
        return FakePdf();
      },
    ),
  );
  await _settle(tester);
}

/// Lets real work (pictures, files) finish between frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final at = find.byKey(ValueKey(key));
  await tester.ensureVisible(at);
  await tester.pump();
  await tester.tap(at);
  await _settle(tester);
}

Future<ui.Image> _picture(WidgetTester tester) async {
  final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
  return (await tester.runAsync(
    () => layer.toImage(Offset.zero & tester.view.physicalSize),
  ))!;
}

ColorScheme _colours(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold))).colorScheme;

AppLook _look(WidgetTester tester) =>
    tester.element(find.byType(Scaffold)).look.kind;

void main() {
  setUpAll(() async {
    if (_pictures != null) await _fonts();
    _temp = Directory.systemTemp.createTempSync('boarded-looks');
    _files = [
      for (final name in ['Fractions.pdf', 'Homework week 12.pdf', 'Old.ppt'])
        (File('${_temp.path}/$name')..writeAsStringSync(name)).path,
    ];
  });
  tearDownAll(() => _temp.deleteSync(recursive: true));

  testWidgets('both settings change the app at once and are kept', (
    tester,
  ) async {
    final settings = MemorySettingsStore({'showSpeed': false});
    await _pump(tester, settings);
    expect(_colours(tester).brightness, Brightness.dark, reason: 'as before');
    expect(_look(tester), AppLook.android);

    await _tap(tester, 'actions-handle');
    await _tap(tester, 'tab-settings');
    await _tap(tester, 'dark-mode');
    expect(_colours(tester).brightness, Brightness.light);
    for (final look in AppLook.values.reversed) {
      await _tap(tester, 'look-${look.name}');
      expect(_look(tester), look);
      expect(_colours(tester).brightness, Brightness.light);
    }
    await _tap(tester, 'look-mac');
    expect(settings.values['showSpeed'], false, reason: 'the others stay');

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, settings);
    expect(_look(tester), AppLook.mac);
    expect(_colours(tester).brightness, Brightness.light);

    await _tap(tester, 'actions-handle');
    await _tap(tester, 'tab-settings');
    await _tap(tester, 'look-automatic');
    expect(_look(tester), AppLook.android);
    expect(lookSettings(settings.values).look, isNull);
  });

  test('settings of older versions, or broken ones, give the start look', () {
    for (final values in [
      <String, Object?>{},
      {'darkMode': 'yes', 'look': 7},
      {'darkMode': null, 'look': 'amiga'},
    ]) {
      expect(lookSettings(values), (dark: true, look: null));
    }
  });

  for (final platform in TargetPlatform.values) {
    testWidgets('${platform.name} starts in its own look', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await _pump(tester, MemorySettingsStore());
        expect(_look(tester), switch (platform) {
          TargetPlatform.windows => AppLook.windows,
          TargetPlatform.macOS || TargetPlatform.iOS => AppLook.mac,
          _ => AppLook.android,
        });
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('the page is the same in every look, to the last pixel', (
    tester,
  ) async {
    Uint8List? first;
    for (final one in _all) {
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, MemorySettingsStore(_settings(one)));
      final pen = await tester.startGesture(const Offset(400, 300));
      await pen.moveTo(const Offset(600, 380));
      await pen.moveTo(const Offset(800, 300));
      await pen.up();
      await _settle(tester);
      final image = await _picture(tester);
      final data = await tester.runAsync(image.toByteData);
      final all = data!.buffer.asUint32List();
      final page = BytesBuilder();
      for (var y = 150; y < 600; y++) {
        page.add(
          Uint8List.sublistView(
            all,
            y * image.width + 300,
            y * image.width + 1100,
          ),
        );
      }
      final bytes = page.takeBytes();
      first ??= bytes;
      expect(bytes.any((b) => b == 0), isTrue, reason: 'the line is there');
      expect(listEquals(bytes, first), isTrue, reason: _name(one));
    }
  });

  testWidgets('changing the look with panels and windows open', (tester) async {
    final settings = MemorySettingsStore(_settings(_all.first));
    await _pump(tester, settings);
    for (final window in ['calculator', 'timer', 'picker']) {
      await _tap(tester, 'tool-more');
      await _tap(tester, 'more-tools');
      await _tap(tester, 'more-$window');
    }
    await _tap(tester, 'actions-handle');
    await _tap(tester, 'tab-settings');
    for (final look in AppLook.values) {
      await _tap(tester, 'look-${look.name}');
      await _tap(tester, 'dark-mode');
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('calc-=')), findsOneWidget);
    }
  });

  for (final one in _all) {
    testWidgets('${_name(one)}: every screen opens', (tester) async {
      var count = 0;
      Future<void> look(String screen) async {
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: screen);
        if (_pictures == null) return;
        final image = await _picture(tester);
        final png = await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.png),
        );
        final number = '${++count}'.padLeft(2, '0');
        File('$_pictures/${_name(one)}-$number-$screen.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      }

      Future<void> close() async {
        await tester.tapAt(const Offset(1000, 640));
        await _settle(tester);
      }

      Future<void> panel(String tool) async {
        final open = find.byKey(ValueKey('panel-$tool'));
        await _tap(tester, 'tool-$tool');
        if (open.evaluate().isEmpty) await _tap(tester, 'tool-$tool');
        expect(open, findsOneWidget);
      }

      Future<void> more(String list, String entry) async {
        await _tap(tester, 'tool-more');
        await _tap(tester, 'more-$list');
        await _tap(tester, entry);
      }

      await _pump(tester, MemorySettingsStore(_settings(one)));
      for (final tool in ['pen', 'marker', 'eraser', 'select', 'text']) {
        await panel(tool);
        await look(tool);
        await close();
      }
      await panel('shapes');
      await look('shapes');
      await _tap(tester, 'shape-tab-style');
      await _tap(tester, 'shape-fill');
      await look('shapes-style');
      await close();
      await panel('arrow');
      await look('arrow');
      await _tap(tester, 'arrow-colour-more');
      await look('new-color');
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      await close();
      await _tap(tester, 'tool-more');
      await look('more');
      await _tap(tester, 'more-tools');
      await look('more-tools');
      await _tap(tester, 'more-back');
      await _tap(tester, 'more-geometry');
      await look('more-geometry');
      await _tap(tester, 'more-back');
      await _tap(tester, 'more-background');
      await _tap(tester, 'bg-style-squares');
      await look('background');
      await close();
      await _tap(tester, 'page-number');
      await _tap(tester, 'pages-add');
      await _tap(tester, 'page-picture-0');
      await look('pages');
      // Empty pages are deleted without a question; the popup closes.
      await _tap(tester, 'pages-delete');
      await look('message');
      for (final tab in ['actions', 'debug', 'settings']) {
        await _tap(tester, 'actions-handle');
        await _tap(tester, 'tab-$tab');
        await look('menu-$tab');
        await tester.tapAt(const Offset(500, 400));
        await _settle(tester);
      }
      await _tap(tester, 'tool-pen');
      final pen = await tester.startGesture(const Offset(400, 300));
      await pen.moveTo(const Offset(600, 380));
      await pen.up();
      await _settle(tester);
      await _tap(tester, 'clear-all');
      await look('question');
      await _tap(tester, 'clear-all-cancel');
      await _tap(tester, 'tool-select');
      await tester.tapAt(const Offset(500, 340));
      await look('selected');
      await tester.tapAt(const Offset(900, 600));
      await _settle(tester);
      for (final (window, by) in const [
        ('calculator', Offset(-90, -60)),
        ('timer', Offset(300, -140)),
        ('stopwatch', Offset(270, 190)),
        ('dice', Offset(640, -140)),
        ('picker', Offset(610, 150)),
      ]) {
        await more('tools', 'more-$window');
        await tester.drag(find.byKey(ValueKey('window-drag-$window')), by);
        await _settle(tester);
      }
      await look('windows');
      await _tap(tester, 'picker-edit');
      await look('class-list');
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, MemorySettingsStore(_settings(one)));
      await _tap(tester, 'actions-handle');
      await _tap(tester, 'action-pdf-mode');
      await look('files');
      await _tap(tester, 'pdf-names');
      await look('files-names');
      _slow = Completer();
      await _tap(tester, 'pdf-tile-0');
      await look('loading');
      _slow!.complete();
      _slow = null;
      await look('pdf');
      await _tap(tester, 'actions-handle');
      await look('menu-file');
      await _tap(tester, 'action-split-left');
      await look('split');

      await tester.pumpWidget(const SizedBox());
      for (final (place, size) in const [
        ('right', Size(1280, 800)),
        ('bottom', Size(1280, 800)),
        ('left', Size(740, 360)),
        ('bottom', Size(360, 740)),
      ]) {
        await _pump(
          tester,
          MemorySettingsStore({..._settings(one), 'barPlace': place}),
          size: size,
        );
        await panel('pen');
        await look('bar-$place-${size.width.round()}');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  test('all words can be read: 4.5 to 1, the rule for small letters', () {
    for (final one in _all) {
      final c = boardedTheme(look: one.$1, dark: one.$2).colorScheme;
      for (final (back, words) in [
        for (final back in [
          c.surface,
          c.surfaceContainerLowest,
          c.surfaceContainer,
          c.surfaceContainerHighest,
        ])
          (back, [c.onSurface, c.onSurfaceVariant, c.secondary, c.error]),
        (c.primary, [c.onPrimary]),
        (c.primaryContainer, [c.onPrimaryContainer]),
        (c.secondaryContainer, [c.onSecondaryContainer, c.error]),
        (c.inverseSurface, [c.onInverseSurface, c.inversePrimary]),
        (deleteRed, [c.onPrimary]),
      ]) {
        for (final word in words) {
          expect(
            _contrast(word, back),
            greaterThanOrEqualTo(4.5),
            reason: '${_name(one)}: $word on $back',
          );
        }
      }
    }
  });

  test('controls take their colors from the look, not fixed ones', () {
    // What lies on the page, or is a thing of its own (a die, a PDF badge).
    const allowed = [
      'lib/theme.dart',
      'lib/look/',
      'lib/drawing/',
      'lib/geometry/',
      'lib/slides/',
      'lib/pdf/pdf_background.dart',
      'lib/pdf/pdf_picker.dart',
      'lib/pdf/pdf_source.dart',
      'lib/board/background_panel.dart',
      'lib/board/page_background.dart',
      'lib/board/page_inserts.dart',
      'lib/tools/palette.dart',
      'lib/tools/tool.dart',
      'lib/tools/panels/colour_picker.dart',
      'lib/more/dice_window.dart',
    ];
    final fixed = RegExp(r'Color\(0x|(?<!Boarded)Colors\.(?!transparent)');
    for (final file in Directory('lib').listSync(recursive: true)) {
      final path = file.path.replaceAll(r'\', '/');
      // Not the copies a folder sync leaves ("theme (conflict ...).dart").
      if (file is! File || !RegExp(r'^[\w/]+\.dart$').hasMatch(path)) continue;
      if (allowed.any(path.startsWith)) continue;
      expect(fixed.hasMatch(file.readAsStringSync()), isFalse, reason: path);
    }
  });
}
