import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/document/document_source.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/pdf/pdf_pane.dart';
import 'package:boarded/pdf/pdf_picker.dart';
import 'package:boarded/slides/slide_source.dart';
import 'package:boarded/slides/slide_pane.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pdf/fake_pdf.dart';

late Directory temp;
late String lesson, slides;
late MemorySettingsStore settings;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// Starts Boarded with what the last run left in [settings].
Future<void> start(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox()); // the last run is over
  await tester.pumpWidget(
    BoardedApp(
      store: MemoryBoardStore(),
      settings: settings,
      pdfLibrary: MemoryPdfLibrary(onDevice: [lesson, slides]),
      pdfNotes: MemoryPdfNotesStore(),
      pdfOpener: (path) async => documentKindOf(path) == DocumentKind.slides
          ? SlideSource.open(path)
          : FakePdf(pages: 20),
    ),
  );
  await settle(tester);
}

Map<String, Object?> place(String path, String mode, {Object? spot}) => {
  'path': path,
  'mode': mode,
  'boardLeft': false,
  'split': 0.3,
  'spot': ?spot,
};

void main() {
  setUp(() {
    temp = Directory.systemTemp.createTempSync('boarded-reopen');
    lesson = (File('${temp.path}/lesson.pdf')..writeAsStringSync('a')).path;
    slides = File('test/slides/data/text.pptx')
        .copySync('${temp.path}/talk.pptx')
        .path;
    settings = MemorySettingsStore({'slidesNoticeSeen': true});
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Future<void> screen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('a PDF opens again where it was, and back on the board nothing '
      'does', (tester) async {
    await screen(tester);
    await start(tester);
    expect(find.byType(PdfPane), findsNothing);

    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('action-pdf-mode')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await tester.tap(find.textContaining('lesson').first);
    await settle(tester);
    final view = tester.widget<PdfPane>(find.byType(PdfPane)).session.viewport;
    view.setView(view.scale, const Offset(0, -4000));
    final left = view.offset;
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);

    await start(tester);
    final again = tester.widget<PdfPane>(find.byType(PdfPane)).session;
    expect(again.viewport.offset.dy, closeTo(left.dy, 1));
    expect(again.viewport.scale, closeTo(view.scale, 0.001));

    await tester.tap(find.byKey(const ValueKey('actions-handle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('action-board')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await start(tester);
    expect(find.byType(PdfPane), findsNothing);
    expect(find.byType(PdfPicker), findsNothing);
  });

  testWidgets('a PowerPoint beside the board: the sides, the split and the '
      'slide come back', (tester) async {
    await screen(tester);
    settings.values['place'] = place(slides, 'split', spot: 1);
    await start(tester);
    final pane = find.byType(SlidePane);
    expect(tester.widget<SlidePane>(pane).session.current, 1);
    expect(tester.getTopLeft(pane).dx, 0);
    expect(tester.getSize(pane).width, closeTo(1280 * 0.3, 8));
  });

  testWidgets('a file that is gone: the board, and no message', (tester) async {
    await screen(tester);
    settings.values['place'] = place('${temp.path}/gone.pdf', 'pdf');
    await start(tester);
    expect(find.byType(PdfPicker), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a file that freezes Boarded right away is not opened at every '
      'start; one that stays open is kept', (tester) async {
    await screen(tester);
    settings.values['place'] = place(lesson, 'pdf');
    await start(tester);
    expect(find.byType(PdfPane), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(settings.values['place'], isNull);
    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect((settings.values['place'] as Map)['path'], lesson);
  });

  testWidgets('leaving the app soon after still keeps the place', (
    tester,
  ) async {
    await screen(tester);
    settings.values['place'] = place(lesson, 'pdf');
    await start(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await settle(tester);
    expect((settings.values['place'] as Map)['path'], lesson);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}
