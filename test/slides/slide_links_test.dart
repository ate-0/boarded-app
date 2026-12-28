import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/drawing/edit_requests.dart';
import 'package:boarded/drawing/selection.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/slide_pane.dart';
import 'package:boarded/slides/slide_session.dart';
import 'package:boarded/slides/slide_source.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pptxed/pptxed.dart';

const _emu = 914400.0; // an inch, in EMU

/// A deck made in the test, 16:9, with [slides].
Deck _deck(List<SlideModel> slides) => Deck(
  size: const ui.Size(12192000, 6858000),
  slides: slides,
  images: const {},
);

ShapeElement _button(ui.Rect box, SlideLink link, {double rotation = 0}) =>
    ShapeElement(
      box: box,
      rotation: rotation,
      geometry: const PresetGeometry('rect'),
      link: link,
    );

void main() {
  group('the slide pane', () {
    // Slide 1: a button to the last slide, a web link, an "end show" button.
    // 800 x 600 pane: the 16:9 slide is 800 x 450, 75 from the top.
    final deck = _deck([
      SlideModel(
        elements: [
          _button(
            const ui.Rect.fromLTWH(0, 0, 2 * _emu, _emu),
            const JumpLink(SlideJump.last),
          ),
          _button(
            const ui.Rect.fromLTWH(4 * _emu, 0, 2 * _emu, _emu),
            const WebLink('https://example.org'),
          ),
          _button(
            const ui.Rect.fromLTWH(8 * _emu, 0, 2 * _emu, _emu),
            const JumpLink(SlideJump.end),
          ),
        ],
      ),
      const SlideModel(elements: []),
      SlideModel(
        elements: [
          _button(
            const ui.Rect.fromLTWH(0, 0, 2 * _emu, _emu),
            const JumpLink(SlideJump.lastViewed),
          ),
        ],
      ),
      const SlideModel(elements: []),
    ]);
    // A point of the slide (EMU) on the screen.
    ui.Offset onScreen(double x, double y) =>
        ui.Offset(x / 12192000 * 800, 75 + y / 6858000 * 450);
    final button = onScreen(_emu, _emu / 2);
    final web = onScreen(5.0 * _emu, _emu / 2);
    final end = onScreen(9.0 * _emu, _emu / 2);
    const empty = ui.Offset(400, 400);

    Future<
      ({
        SlideSession session,
        ToolController tools,
        List<String> opened,
        List<String> calls,
      })
    >
    pump(WidgetTester tester, {required bool clean}) async {
      final session = (await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('links');
        final path = '${dir.path}/deck.pptx';
        await File(path).writeAsBytes(List.generate(100, (i) => i));
        return SlideSession.open(
          path,
          opener: (_) async => SlideSource.of(deck),
          notes: MemoryPdfNotesStore(),
        );
      }))!;
      final tools = ToolController()..choose(Tool.pen);
      final opened = <String>[], calls = <String>[];
      tester.view.physicalSize = const ui.Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SlidePane(
              session: session,
              tools: tools,
              selection: Selection(),
              edits: EditRequests(),
              clean: clean,
              onToggleClean: () => calls.add('toggle'),
              onEndShow: () => calls.add('end'),
              openUrl: (url) async => opened.add(url),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (session: session, tools: tools, opened: opened, calls: calls);
    }

    testWidgets('clean show: a tap goes on; a line is written, not a tap', (
      tester,
    ) async {
      final r = await pump(tester, clean: true);
      expect(find.byKey(const ValueKey('pdf-page-next')), findsNothing);
      expect(find.byKey(const ValueKey('slides-show-buttons')), findsOneWidget);
      await tester.tapAt(empty);
      await tester.pump();
      expect(r.session.current, 1);
      expect(r.session.content.items, isEmpty, reason: 'no dot from the pen');
      // A line with the pen: written, the slide stays.
      final g = await tester.startGesture(const ui.Offset(200, 300));
      await g.moveTo(const ui.Offset(300, 320));
      await g.moveTo(const ui.Offset(400, 300));
      await g.up();
      await tester.pump();
      expect(r.session.current, 1);
      expect(r.session.content.items, hasLength(1));
      // A touch held down too long is not a tap: it leaves a dot.
      final hold = await tester.createGesture();
      await hold.down(empty);
      await hold.up(timeStamp: const Duration(milliseconds: 700));
      await tester.pump();
      expect(r.session.current, 1);
      expect(r.session.content.items, hasLength(2));
      // Two fingers at once: not a tap either.
      final a = await tester.startGesture(
        const ui.Offset(300, 300),
        pointer: 7,
      );
      final b = await tester.startGesture(
        const ui.Offset(500, 300),
        pointer: 8,
      );
      await a.up();
      await b.up();
      await tester.pump();
      expect(r.session.current, 1);
      // The last slide stays the last.
      r.session.goTo(3);
      await tester.tapAt(empty);
      await tester.pump();
      expect(r.session.current, 3);
      // The faint button brings the buttons back.
      await tester.tap(find.byKey(const ValueKey('slides-show-buttons')));
      expect(r.calls, ['toggle']);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets("clean show: the slide's buttons and links work", (
      tester,
    ) async {
      final r = await pump(tester, clean: true);
      await tester.tapAt(web);
      await tester.pump();
      expect(r.opened, ['https://example.org']);
      expect(r.session.current, 0, reason: 'a link does not turn the slide');
      await tester.tapAt(end);
      expect(r.calls, ['end']);
      await tester.tapAt(button);
      await tester.pump();
      expect(r.session.current, 3, reason: 'to the last slide');
      r.session.goTo(2);
      await tester.pump();
      await tester.tapAt(button); // "last slide viewed": the 4th
      await tester.pump();
      expect(r.session.current, 3);
      expect(r.session.content.items, isEmpty);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'with the buttons: the pen writes on links; hand and select follow them',
      (tester) async {
        final r = await pump(tester, clean: false);
        expect(
          find.byKey(const ValueKey('slides-hide-buttons')),
          findsOneWidget,
        );
        await tester.tapAt(button);
        await tester.pump();
        expect(r.session.current, 0);
        expect(r.session.content.items, hasLength(1), reason: "the pen's dot");
        await tester.tapAt(empty);
        await tester.pump();
        expect(
          r.session.current,
          0,
          reason: 'a tap is a dot, not the next slide',
        );

        r.tools.choose(Tool.hand);
        await tester.tapAt(web);
        await tester.pump();
        expect(r.opened, ['https://example.org']);

        // The select tool: writing under the finger is chosen, not followed.
        r.tools.choose(Tool.select);
        await tester.tapAt(button);
        await tester.pump();
        expect(r.session.current, 0);
        r.session.content.clear();
        await tester.tapAt(button);
        await tester.pump();
        expect(r.session.current, 3);

        // The hide button.
        await tester.tap(find.byKey(const ValueKey('slides-hide-buttons')));
        expect(r.calls, ['toggle']);
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('a mouse click is a tap; the right button is not', (
      tester,
    ) async {
      final r = await pump(tester, clean: true);
      await tester.tapAt(empty, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(r.session.current, 1);
      await tester.tapAt(
        empty,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      expect(r.session.current, 1);
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
