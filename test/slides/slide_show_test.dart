import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/drawing/edit_requests.dart';
import 'package:boarded/drawing/selection.dart';
import 'package:boarded/pdf/pdf_notes_store.dart';
import 'package:boarded/slides/slide_pane.dart';
import 'package:boarded/slides/slide_session.dart';
import 'package:boarded/slides/slide_source.dart';
import 'package:boarded/tools/tool.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pptxed/pptxed.dart';

/// Writes down what is played.
class _Heard implements SlideSounds, SlideSound {
  final List<String> log = [];

  @override
  SlideSound start(
    String name,
    Uint8List bytes, {
    double volume = 1,
    bool loops = false,
    Duration from = Duration.zero,
    VoidCallback? onEnd,
  }) {
    log.add(name);
    return this;
  }

  @override
  void pause() => log.add('paused');
  @override
  void resume() => log.add('on');
  @override
  void stop() => log.add('stopped');
  @override
  Future<void> dispose() async {}
}

/// Plays nothing: a video whose picture is gray, from when it is told.
class _Film implements SlideVideos, SlideVideo {
  final List<String> log = [];
  late VoidCallback _onShow;

  void show() {
    picture = const ColoredBox(color: Color(0xFF808080));
    _onShow();
  }

  @override
  Widget? picture;
  @override
  double get aspectRatio => 1;
  @override
  void prepare(Deck deck, SlideMedia media) {}
  @override
  SlideVideo start(
    Deck deck,
    SlideMedia media, {
    Duration from = Duration.zero,
    VoidCallback? onShow,
    VoidCallback? onEnd,
  }) {
    log.add(media.sound);
    _onShow = onShow!;
    return this;
  }

  @override
  void pause() => log.add('paused');
  @override
  void resume() => log.add('on');
  @override
  void stop() => log.add('stopped');
  @override
  Future<void> dispose() async {}
}

const _emu = 914400.0; // an inch

SlideElement _square(int id, {SlideLink? link}) => ShapeElement(
  id: id,
  box: ui.Rect.fromLTWH(id * _emu, 0, _emu, _emu),
  geometry: const PresetGeometry('rect'),
  fill: const SolidFill(Color(0xFF0000FF)),
  link: link,
);

AnimationStep _comes(int id) => AnimationStep(
  TimeNode(
    children: [
      TimeNode(
        duration: 1,
        change: VisibilityChange(AnimationTarget(id), visible: true),
      ),
      TimeNode(
        duration: 500,
        change: FilterChange(AnimationTarget(id), 'fade', shows: true),
      ),
    ],
  ),
);

/// First slide: square 2 comes with a click, square 3 when 4 is clicked; 5
/// makes a sound, 6 plays music. Second slide: pushed in, square 2 comes.
final _deck = Deck(
  size: const ui.Size(12192000, 6858000),
  images: const {},
  sounds: {'ding': Uint8List(1), 'music': Uint8List(1)},
  slides: [
    SlideModel(
      elements: [
        for (final id in [2, 3, 4]) _square(id),
        _square(5, link: const SoundLink('ding')),
        _square(6),
      ],
      timing: SlideTiming(
        steps: [_comes(2)],
        triggered: {
          4: [_comes(3)],
        },
      ),
      media: const {6: SlideMedia('music')},
    ),
    SlideModel(
      elements: [_square(2)],
      timing: SlideTiming(steps: [_comes(2)]),
      transition: const SlideChange('push'),
    ),
  ],
);

/// The middle of square [id] on the screen.
ui.Offset _at(int id) =>
    ui.Offset((id + 0.5) * _emu / 12192000 * 800, 75 + 0.5 * _emu / 15240);

void main() {
  Future<(SlideSession, _Heard)> pump(
    WidgetTester tester, {
    bool clean = false,
    Deck? deck,
    Tool tool = Tool.hand,
    SlideVideos? videos,
  }) async {
    final heard = _Heard();
    final session = (await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('show');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/deck.pptx';
      await File(path).writeAsBytes(List.generate(100, (i) => i));
      return SlideSession.open(
        path,
        opener: (_) async => SlideSource.of(deck ?? _deck),
        notes: MemoryPdfNotesStore(),
        sounds: heard,
        videos: videos ?? _Film(),
      );
    }))!;
    tester.view.physicalSize = const ui.Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SlidePane(
            session: session,
            tools: ToolController()..choose(tool),
            selection: Selection(),
            edits: EditRequests(),
            clean: clean,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (session, heard);
  }

  /// How blue square [id] is on the screen, from 0 (white) to 1.
  Future<double> blue(WidgetTester tester, int id) async {
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final at = _at(id);
    final data = await tester.runAsync(() async {
      final image = await layer.toImage(const ui.Rect.fromLTWH(0, 0, 800, 600));
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    final red = data!.getUint8((at.dy.round() * 800 + at.dx.round()) * 4);
    return 1 - red / 255;
  }

  Finder button(String way) => find.byKey(ValueKey('pdf-page-$way'));

  testWidgets('the arrows play the animations, then turn the slides', (
    tester,
  ) async {
    final (session, _) = await pump(tester);
    expect(await blue(tester, 2), 0);
    expect(await blue(tester, 4), 1);
    await tester.tap(button('next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(await blue(tester, 2), closeTo(0.5, 0.02));
    await tester.pumpAndSettle();
    expect(await blue(tester, 2), 1);
    expect(session.current, 0);

    await tester.tap(button('next'));
    await tester.pumpAndSettle();
    expect(session.current, 1);
    expect(await blue(tester, 2), 0);
    // The last slide: on until everything was played.
    await tester.tap(button('next'));
    await tester.pumpAndSettle();
    expect(await blue(tester, 2), 1);
    await tester.tap(button('next'), warnIfMissed: false);
    expect(session.current, 1);

    // Back: the animation, then the slide before with all of it played.
    await tester.tap(button('prev'));
    await tester.pumpAndSettle();
    expect((session.current, await blue(tester, 2)), (1, 0));
    await tester.tap(button('prev'));
    await tester.pumpAndSettle();
    expect((session.current, await blue(tester, 2)), (0, 1));
    await tester.tap(button('prev'));
    await tester.pumpAndSettle();
    expect((session.current, await blue(tester, 2)), (0, 0));
    await tester.runAsync(session.close);
  });

  testWidgets('a video plays in its place, under the writing', (tester) async {
    final film = _Film();
    final (session, _) = await pump(
      tester,
      clean: true,
      tool: Tool.pen,
      videos: film,
      deck: Deck(
        size: _deck.size,
        images: const {},
        slides: [
          SlideModel(
            elements: [
              _square(5),
              const PictureElement(
                id: 6,
                box: ui.Rect.fromLTWH(6 * _emu, 0, _emu, _emu),
                image: '',
              ),
            ],
            media: const {6: SlideMedia('film', video: true)},
          ),
          const SlideModel(elements: []),
        ],
      ),
    );
    expect(await blue(tester, 6), 0);
    await tester.tapAt(_at(6));
    await tester.pumpAndSettle();
    expect(film.log, ['film']);
    expect(session.current, 0);
    film.show();
    await tester.pumpAndSettle();
    expect(await blue(tester, 6), closeTo(0.5, 0.01)); // gray
    expect(await blue(tester, 5), 1);

    // A line of the pen right across it.
    final pen = await tester.startGesture(_at(6) - const ui.Offset(20, 0));
    for (var i = 0; i < 8; i++) {
      await pen.moveBy(const ui.Offset(5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await pen.up();
    await tester.pumpAndSettle();
    expect(session.content.items, hasLength(1));
    expect(await blue(tester, 6), greaterThan(0.8)); // the ink

    await tester.tap(find.byKey(const ValueKey('slides-show-buttons')));
    session.goTo(1);
    await tester.pumpAndSettle();
    expect(film.log.last, 'stopped');
    await tester.runAsync(session.close);
  });

  group('slides with a set time', () {
    final timed = Deck(
      size: _deck.size,
      images: const {},
      loops: true,
      slides: const [
        SlideModel(elements: [], after: 1000),
        SlideModel(elements: [], after: 1000),
      ],
    );
    const second = Duration(milliseconds: 1010);

    /// Closed, it stays where it is.
    Future<void> close(WidgetTester tester, SlideSession session) async {
      final last = session.current;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(second * 3);
      expect(session.current, last);
    }

    testWidgets('go on by themselves in the clean show, and start again', (
      tester,
    ) async {
      final (session, _) = await pump(tester, clean: true, deck: timed);
      await tester.pump(second);
      expect(session.current, 1);
      await tester.pump(second);
      expect(session.current, 0);
      await close(tester, session);
    });

    testWidgets('wait for a tap while the buttons are there', (tester) async {
      final (session, _) = await pump(tester, deck: timed);
      await tester.pump(second * 3);
      expect(session.current, 0);
    });

    testWidgets('stay where someone writes, until a tap', (tester) async {
      final (session, _) = await pump(
        tester,
        clean: true,
        deck: timed,
        tool: Tool.pen,
      );
      final pen = await tester.startGesture(const ui.Offset(200, 300));
      await pen.moveBy(const ui.Offset(150, 0));
      await tester.pump(second * 2);
      expect(session.current, 0);
      await pen.moveBy(const ui.Offset(150, 0));
      await pen.up();
      await tester.pump(second * 3);
      expect((session.current, session.itemsOn(0).length), (0, 1));
      await tester.tapAt(const ui.Offset(400, 400));
      await tester.pump(const Duration(milliseconds: 100));
      expect(session.current, 1);
      await tester.pump(second);
      expect(session.current, 0);
      await close(tester, session);
    });
  });

  testWidgets('clean show: taps play triggers, sounds and music, or go on', (
    tester,
  ) async {
    final (session, heard) = await pump(tester, clean: true);
    await tester.tapAt(_at(4));
    await tester.pumpAndSettle();
    expect(await blue(tester, 3), 1);
    expect(await blue(tester, 2), 0);
    await tester.tapAt(_at(5));
    await tester.tapAt(_at(6));
    await tester.tapAt(_at(6));
    await tester.pumpAndSettle();
    expect(heard.log, ['ding', 'music', 'paused']);
    expect(session.current, 0);
    await tester.tapAt(const ui.Offset(400, 400));
    await tester.pumpAndSettle();
    expect((session.current, await blue(tester, 2)), (0, 1));
    await tester.tapAt(const ui.Offset(400, 400));
    await tester.pumpAndSettle();
    expect(session.current, 1);
    // Silence once the presentation is closed.
    await tester.tapAt(const ui.Offset(400, 400));
    session.goTo(0);
    await tester.tapAt(_at(5));
    await tester.pumpAndSettle();
    heard.log.clear();
    await tester.pumpWidget(const SizedBox());
    expect(heard.log, contains('stopped'));
    await tester.runAsync(session.close);
  });
}
