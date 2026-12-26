import 'package:boarded/app.dart';
import 'package:boarded/drawing/clock_text.dart';
import 'package:boarded/drawing/drawing_surface.dart';
import 'package:boarded/drawing/items.dart';
import 'package:boarded/drawing/zoom_pan.dart';
import 'package:boarded/pdf/pdf_layout.dart';
import 'package:boarded/pdf/pdf_library.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:boarded/storage/settings_store.dart';
import 'package:boarded/tools/toolbar.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpApp(
  WidgetTester tester,
  SettingsStore settings, {
  Size size = const Size(1280, 800),
  BoardStore? store,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BoardedApp(
      store: store ?? MemoryBoardStore(),
      settings: settings,
      pdfLibrary: MemoryPdfLibrary(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Rect rect(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

Rect bar(WidgetTester tester) => tester.getRect(find.byType(Toolbar));

void main() {
  testWidgets('the main bar moves right and to the bottom, and stays there', (
    tester,
  ) async {
    final settings = MemorySettingsStore();
    await pumpApp(tester, settings);
    expect(bar(tester).left, 12);
    expect(rect(tester, 'actions-handle').right, 1280);

    Future<void> choose(String label) async {
      await tap(tester, 'actions-handle');
      await tap(tester, 'tab-settings');
      await tap(tester, 'bar-place');
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(640, 400)); // beside the side panel
      await tester.pumpAndSettle();
    }

    await choose('Right');
    expect(bar(tester).right, 1280 - 12);
    expect(rect(tester, 'actions-handle').left, 0);
    expect(settings.values['barPlace'], 'right');
    await tap(tester, 'tool-pen'); // its panel opens on the inner side
    expect(rect(tester, 'panel-pen').right, lessThan(bar(tester).left));

    await choose('Bottom');
    expect(bar(tester).bottom, 800 - 12);
    expect(bar(tester).width, greaterThan(bar(tester).height));
    expect(rect(tester, 'actions-handle').right, 1280);
    await tap(tester, 'tool-pen');
    expect(rect(tester, 'panel-pen').bottom, lessThan(bar(tester).top));

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, settings);
    expect(bar(tester).bottom, 800 - 12, reason: 'kept for next time');
  });

  for (final size in const [Size(1280, 800), Size(740, 360), Size(360, 740)]) {
    for (final place in BarPlace.values) {
      testWidgets(
        '${place.name} on $size: covers no button, panels stay on screen',
        (tester) async {
          await pumpApp(
            tester,
            MemorySettingsStore({'barPlace': place.name}),
            size: size,
          );
          for (final other in ['undo', 'zoom-label', 'page-next']) {
            expect(
              bar(tester).overlaps(rect(tester, other)),
              isFalse,
              reason: other,
            );
          }
          if (place != BarPlace.bottom) return;
          final screen = Offset.zero & size;
          for (final tool in ['select', 'pen', 'more']) {
            await tester.ensureVisible(find.byKey(ValueKey('tool-$tool')));
            await tap(tester, 'tool-$tool');
            if (tool != 'more') await tap(tester, 'tool-$tool');
            final panel = rect(tester, 'panel-$tool');
            expect(
              panel.expandToInclude(screen),
              screen,
              reason: '$tool: $panel',
            );
            await tap(tester, 'tool-$tool');
          }
        },
      );
    }
  }
  // (On phones the chooser itself is too narrow for a split screen.)
  for (final size in const [Size(1280, 800), Size(1000, 600)]) {
    testWidgets('split screen on $size: a bottom bar covers no button', (
      tester,
    ) async {
      for (final side in ['left', 'right']) {
        await pumpApp(
          tester,
          MemorySettingsStore({'barPlace': 'bottom'}),
          size: size,
        );
        await tap(tester, 'actions-handle');
        await tap(tester, 'action-split-$side');
        for (final other in ['undo', 'page-next']) {
          expect(
            bar(tester).overlaps(rect(tester, other)),
            isFalse,
            reason: '$side $other',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('the PDF zoom switch is kept', (tester) async {
    final settings = MemorySettingsStore();
    await pumpApp(tester, settings);
    await tap(tester, 'actions-handle');
    await tap(tester, 'tab-settings');
    await tap(tester, 'pdf-free-zoom');
    expect(settings.values['pdfFreeZoom'], isTrue);
  });

  test('a PDF view set free moves sideways; its rules back, it is centred', () {
    final rules = PdfViewLimits(PdfLayout(const [Size(600, 800)]));
    final view = ZoomPan(limits: rules)..resize(const Size(800, 600));
    final centred = view.offset.dx;
    view.panBy(const Offset(50, 0));
    expect(view.offset.dx, centred);
    view.limits = null;
    view.panBy(const Offset(50, 0));
    expect(view.offset.dx, centred + 50);
    view.limits = rules;
    expect(view.offset.dx, centred);
  });

  testWidgets('time, date and day are live texts on the board', (tester) async {
    var now = DateTime(2096, 7, 6, 23, 59, 30); // a Friday
    await withClock(Clock(() => now), () async {
      final store = MemoryBoardStore();
      await pumpApp(tester, MemorySettingsStore(), store: store);
      for (final name in ['time', 'date', 'day']) {
        await tap(tester, 'tool-more');
        await tap(tester, 'more-dateAndTime');
        await tap(tester, 'more-$name');
      }
      DrawingSurface surface() =>
          tester.widget<DrawingSurface>(find.byType(DrawingSurface));
      List<TextItem> texts() =>
          surface().content.items.cast<TextItem>().toList();
      List<String> shown() => [for (final t in texts()) t.text];
      expect(shown(), ['11:59 PM', '7/6/2096', 'Friday']); // as in the US
      for (var i = 0; i < 3; i++) {
        for (var j = 0; j < i; j++) {
          expect(texts()[i].bounds.overlaps(texts()[j].bounds), isFalse);
        }
      }

      // The last one is chosen: made bigger by its corner, and red.
      final before = texts().last;
      expect(surface().selection!.items.single, same(before));
      expect(find.byKey(const ValueKey('select-edit')), findsNothing);
      await tester.dragFrom(
        tester.getCenter(find.byKey(const ValueKey('select-resize'))),
        const Offset(120, 60),
      );
      await tester.pumpAndSettle();
      expect(texts().last.style.size, greaterThan(before.style.size * 1.2));
      await tap(tester, 'select-style');
      await tap(tester, 'style-text-1');
      final colour = texts().last.style.color;
      expect(colour, isNot(before.style.color));

      // Midnight: all three change, look and choice stay, nothing to undo.
      now = now.add(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));
      expect(shown(), ['12:00 AM', '7/7/2096', 'Saturday']);
      expect(texts().last.style.color, colour);
      expect(surface().selection!.items.single, same(texts().last));
      await tap(tester, 'undo'); // the colour, not the time
      await tester.pump(const Duration(seconds: 1));
      expect(texts().last.style.color, before.style.color);
      expect(shown(), ['12:00 AM', '7/7/2096', 'Saturday']);

      // The text tool does not type in it: it chooses it.
      await tap(tester, 'tool-text');
      final view = surface().viewport;
      await tester.tapAt(view.toScreen(texts().first.bounds.center));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('text-editor')), findsNothing);
      expect(surface().selection!.items.single, same(texts().first));

      // Opened again an hour later: the present time straight away.
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pumpWidget(const SizedBox());
      now = now.add(const Duration(hours: 1));
      await pumpApp(tester, MemorySettingsStore(), store: store);
      expect(shown(), ['1:00 AM', '7/7/2096', 'Saturday']);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the time on a blackboard is white', (tester) async {
    final store = MemoryBoardStore();
    await pumpApp(tester, MemorySettingsStore(), store: store);
    await tap(tester, 'tool-more');
    await tap(tester, 'more-background');
    await tap(tester, 'bg-colour-5');
    await tester.tapAt(const Offset(1100, 700));
    await tap(tester, 'tool-more');
    await tap(tester, 'more-dateAndTime');
    await tap(tester, 'more-time');
    final page = tester.widget<DrawingSurface>(find.byType(DrawingSurface));
    expect(
      (page.content.items.single as TextItem).style.color,
      const Color(0xFFFFFFFF),
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('dates follow the country', () {
    final d = DateTime(2096, 7, 6);
    expect(formatDate(d, const Locale('ar', 'EG')), '6/7/2096');
    expect(formatDate(d, const Locale('en', 'US')), '7/6/2096');
    expect(formatDate(d, const Locale('ja', 'JP')), '2096/7/6');
  });
}
