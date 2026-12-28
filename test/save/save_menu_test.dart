// The save buttons in the side panel: what they make, and what they say.
import 'dart:io';

import 'package:boarded/board/board_screen.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/slide_source.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

late Directory temp;

/// What was asked to be kept: its name, its first bytes, the file it is from.
final kept = <(String, String, String?)>[];
String? answer = 'Saved.';

Future<String?> keep(File made, String name, String? original) async {
  final start = String.fromCharCodes(made.readAsBytesSync().take(4));
  kept.add((name, start, original));
  if (answer == 'fails') throw const FileSystemException('full');
  return answer;
}

/// Lets real work (drawing pictures, files) finish between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> action(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('actions-handle')));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  final tile = find.byKey(ValueKey(key));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await settle(tester);
}

Future<void> closeMenu(WidgetTester tester) async {
  await tester.tapAt(const Offset(40, 400)); // beside the menu
  await tester.pumpAndSettle();
}

Future<void> pumpBoard(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  kept.clear();
  answer = null;
  await tester.pumpWidget(
    MaterialApp(
      home: BoardScreen(
        store: MemoryBoardStore(),
        settings: MemorySettingsStore({'slidesNoticeSeen': true}),
        pdfLibrary: MemoryPdfLibrary(
          onDevice: [File('test/slides/data/text.pptx').absolute.path],
        ),
        pdfNotes: MemoryPdfNotesStore(),
        pdfOpener: SlideSource.open,
        keepFile: keep,
      ),
    ),
  );
  await settle(tester);
}

Future<void> write(WidgetTester tester) async {
  await tester.dragFrom(const Offset(500, 300), const Offset(200, 100));
  await tester.pump();
}

void main() {
  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('boarded-menu');
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => temp.path,
        );
  });
  tearDownAll(() => temp.deleteSync(recursive: true));

  testWidgets('the board, as a picture and as a PDF', (tester) async {
    await pumpBoard(tester);
    await action(tester, 'action-save-picture');
    expect(find.text('This page is still empty'), findsOneWidget);
    expect(find.text('The board is still empty'), findsOneWidget);
    expect(kept, isEmpty);
    await closeMenu(tester);

    await write(tester);
    await action(tester, 'action-save-picture');
    expect(find.byKey(const ValueKey('saving')), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await action(tester, 'action-save-board');
    final [(png, pngBytes, _), (pdf, pdfBytes, original)] = kept;
    expect(png, matches(r'^Board \d{4}-\d\d-\d\d\.png$'));
    expect(pngBytes, endsWith('PNG'));
    expect(pdf, endsWith('.pdf'));
    expect(pdfBytes, '%PDF');
    expect(original, isNull);
    expect(find.byKey(const ValueKey('action-save-file')), findsNothing);
  });

  testWidgets('a full disk is said, and so is where it went', (tester) async {
    await pumpBoard(tester);
    await write(tester);
    answer = 'fails';
    await action(tester, 'action-save-picture');
    expect(find.text('That could not be saved.'), findsOneWidget);
    expect(temp.listSync(), isEmpty, reason: 'nothing left behind');
    answer = 'Saved in Download, as Board.png.';
    await action(tester, 'action-save-picture');
    expect(find.text('Saved in Download, as Board.png.'), findsOneWidget);
  });

  testWidgets('a PowerPoint, once something is written on it', (tester) async {
    await pumpBoard(tester);
    await action(tester, 'action-pdf-mode');
    await tester.tap(find.text('text.pptx'));
    await settle(tester);
    await settle(tester);
    await action(tester, 'action-save-file');
    expect(find.text('Nothing is written on it yet'), findsOneWidget);
    expect(kept, isEmpty);
    await closeMenu(tester);
    await write(tester);
    await action(tester, 'action-save-file');
    final (name, start, original) = kept.single;
    expect(name, 'text (with writing).pptx');
    expect(start, startsWith('PK'));
    expect(original, endsWith('test/slides/data/text.pptx'));
    expect(find.byType(SnackBar), findsNothing);
  });
}
