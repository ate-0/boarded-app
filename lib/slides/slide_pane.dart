import 'package:material_ui/material_ui.dart';
import 'package:pptxed/pptxed.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/selection.dart';
import '../geometry/geometry_tools.dart';
import '../pdf/pdf_background.dart';
import '../theme.dart';
import '../tools/tool.dart';
import '../widgets/controls.dart';
import 'slide_session.dart';

/// A PowerPoint, one slide at a time, fitted on grey, with notes on it: the
/// same drawing surface and tools as the board and PDFs. `← →` play the
/// animations and turn the slides; beside them a button hides every button (the
/// "clean" slide show: a tap goes on, the pen writes).
///
/// The slide's own buttons, links, music and what else a tap starts work with
/// a tap: always in the clean show, with the hand tool, and with the
/// select tool where no writing is under the finger.
class SlidePane extends StatefulWidget {
  const SlidePane({
    super.key,
    required this.session,
    required this.tools,
    required this.selection,
    required this.edits,
    this.images,
    this.onTouched,
    this.besidePills = false,
    this.geometry,
    this.clean = false,
    this.onToggleClean,
    this.onEndShow,
    this.openUrl,
  });

  final SlideSession session;
  final ToolController tools;
  final Selection selection;
  final EditRequests edits;
  final ImageLibrary? images;
  final bool Function()? onTouched;

  /// The geometry tools lying on this presentation.
  final GeometryTools? geometry;

  /// The pane starts at the screen's left edge and is narrow: the slide
  /// button goes above the zoom and undo buttons.
  final bool besidePills;

  /// Every button hidden: a tap goes to the next slide.
  final bool clean;

  /// Hides or shows every button; null where that is not offered (split
  /// screen).
  final VoidCallback? onToggleClean;

  /// A slide's "End show" button was tapped.
  final VoidCallback? onEndShow;

  /// Opens a web link from a slide; the browser by default.
  final Future<void> Function(String url)? openUrl;

  @override
  State<SlidePane> createState() => SlidePaneState();
}

class SlidePaneState extends State<SlidePane> {
  late _SlideBackground _background = _SlideBackground(widget.session);

  /// Out of sight, there is silence, and the slides wait.
  late final AppLifecycleListener _outOfSight = AppLifecycleListener(
    onPause: () {
      widget.session.player?.stopSounds();
      _byThemselves(false);
    },
    onRestart: () => _byThemselves(true),
  );

  /// Whether slides with a set time go on by themselves: only in the clean
  /// show, and not from a slide someone touched, to write on it say. A tap or
  /// a clicker sets the show going again.
  void _byThemselves(bool on) =>
      widget.session.player?.onTimeUp = on && widget.clean ? _timeUp : null;

  void _timeUp() {
    final s = widget.session;
    if (s.current < s.count - 1) {
      s.goTo(s.current + 1);
    } else if (s.player!.deck.loops) {
      s.goTo(0);
    }
  }

  @override
  void initState() {
    super.initState();
    _outOfSight;
    _show(widget.session);
  }

  void _show(SlideSession session) {
    session
      ..addListener(_slideChanged)
      ..player?.show(session.current);
    _byThemselves(true);
    _fitSoon();
  }

  void _leave(SlideSession session) {
    session
      ..removeListener(_slideChanged)
      ..player?.stopSounds()
      ..player?.onTimeUp = null;
    _background.dispose();
  }

  @override
  void didUpdateWidget(SlidePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _leave(oldWidget.session);
      _background = _SlideBackground(widget.session);
      _show(widget.session);
    } else if (oldWidget.clean != widget.clean) {
      _byThemselves(true);
    }
  }

  @override
  void dispose() {
    _outOfSight.dispose();
    _leave(widget.session);
    super.dispose();
  }

  /// Fits the slide once the pane has its size.
  void _fitSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.session.fit();
  });

  void _slideChanged() {
    // What was chosen lies on the slide just left.
    widget.selection.clear();
    _byThemselves(true);
    setState(() {});
  }

  /// The next animation or slide ([by] 1), or back again ([by] -1).
  void turnSlide(int by) {
    widget.session.step(by);
    _byThemselves(true);
  }

  /// A quick tap on the slide: something of the slide's own, or (clean show)
  /// the next animation or slide. True when it was used.
  bool _tapped(Offset screen) {
    final tool = widget.tools.tool;
    final mayFollow =
        widget.clean ||
        tool == Tool.hand ||
        (tool == Tool.select && !_onWriting(screen));
    if (mayFollow && _tappedSlide(screen)) {
      _byThemselves(true);
      return true;
    }
    if (widget.clean) {
      turnSlide(1);
      return true;
    }
    return false;
  }

  bool _onWriting(Offset screen) {
    final view = widget.session.viewport;
    final page = view.toPage(screen);
    return widget.session.content.items.any(
      (i) => i.hitBy(page, 10 / view.scale),
    );
  }

  /// Plays or follows what lies under [screen] (a point in the pane), if the
  /// slide has something there.
  bool _tappedSlide(Offset screen) {
    final session = widget.session;
    final player = session.player;
    if (player == null) return false;
    final view = session.viewport;
    final rect = session.slideRect;
    final (:used, :link) = player.tap(
      pageToEmu(view.toPage(screen), rect, player.deck.size),
      // About 8 screen pixels of room round each target, for fingers.
      slop: 8 / view.scale * player.deck.size.width / rect.width,
    );
    if (link != null) follow(link);
    return used;
  }

  /// Does what a slide's [link] does.
  void follow(SlideLink link) {
    final s = widget.session;
    switch (link) {
      case JumpLink(:final jump):
        switch (jump) {
          case SlideJump.next:
            s.goTo(s.current + 1);
          case SlideJump.previous:
            s.goTo(s.current - 1);
          case SlideJump.first:
            s.goTo(0);
          case SlideJump.last:
            s.goTo(s.count - 1);
          case SlideJump.lastViewed:
            if (s.lastViewed case final last?) s.goTo(last);
          case SlideJump.end:
            widget.onEndShow?.call();
        }
      case SlideIndexLink(:final index):
        s.goTo(index);
      case SoundLink():
        break; // played already
      case WebLink(:final url):
        final open = widget.openUrl ?? openInBrowser;
        open(url);
    }
  }

  static final _noSteps = ValueNotifier((next: false, back: false));

  /// The slide fitted to the pane again.
  void fit() => widget.session.fit();

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            key: const ValueKey('slide-pane'),
            color: BoardedColors.aroundPages,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Under the slide, which is open where one plays: writing on a
                // video stays on it.
                if (session.player case final player?)
                  ListenableBuilder(
                    listenable: session.viewport,
                    builder: (context, video) => Stack(
                      children: [
                        Positioned.fromRect(
                          rect: Rect.fromPoints(
                            session.viewport.toScreen(
                              session.slideRect.topLeft,
                            ),
                            session.viewport.toScreen(
                              session.slideRect.bottomRight,
                            ),
                          ),
                          child: video!,
                        ),
                      ],
                    ),
                    child: SlideVideoLayer(player: player),
                  ),
                DrawingSurface(
                  key: ObjectKey(session.content),
                  content: session.content,
                  viewport: session.viewport,
                  tools: widget.tools,
                  images: widget.images,
                  onTouched: () {
                    _byThemselves(false);
                    return widget.onTouched?.call() ?? false;
                  },
                  selection: widget.selection,
                  edits: widget.edits,
                  background: _background,
                  geometry: widget.geometry,
                  onTap: _tapped,
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: widget.besidePills && !widget.clean ? 76 : 12,
          child: widget.clean
              ? _ShowButtons(onPressed: widget.onToggleClean)
              : ValueListenableBuilder(
                  valueListenable: session.player?.steps ?? _noSteps,
                  builder: (context, steps, _) => SlideButtons(
                    first: session.current == 0 && !steps.back,
                    last: session.current >= session.count - 1 && !steps.next,
                    onTurn: turnSlide,
                    onHide: widget.onToggleClean,
                  ),
                ),
        ),
      ],
    );
  }
}

/// The slide in front: one picture, or drawn by its player when it moves.
class _SlideBackground extends DocumentPagesBackground {
  _SlideBackground(this.session)
    : super(session.pages, (_) => [(session.current, session.slideRect)]) {
    session.player?.addListener(notifyListeners);
  }

  final SlideSession session;

  @override
  void paint(
    Canvas canvas,
    Rect visible,
    double pixelsPerUnit,
    double devicePixelRatio,
  ) {
    final player = session.player;
    final slide = session.current;
    if (player == null || !player.performs(slide)) {
      return super.paint(canvas, visible, pixelsPerUnit, devicePixelRatio);
    }
    final rect = session.slideRect;
    player.paint(canvas, rect, rect.width * pixelsPerUnit);
    DocumentPagesBackground.paintEdge(canvas, rect, pixelsPerUnit);
    session.pages.beginFrame();
    for (final beside in [slide + 1, slide - 1]) {
      if (!player.performs(beside)) session.pages.prefetch(beside);
    }
  }

  @override
  void dispose() {
    session.player?.removeListener(notifyListeners);
    super.dispose();
  }
}

/// `← →` for the slides, and the button that hides every button.
class SlideButtons extends StatelessWidget {
  const SlideButtons({
    super.key,
    required this.first,
    required this.last,
    required this.onTurn,
    this.onHide,
  });

  final bool first, last;
  final ValueChanged<int> onTurn;
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) => Pill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PillButton(
          key: const ValueKey('pdf-page-prev'),
          icon: 'page_previous',
          tooltip: 'Previous slide',
          onPressed: first ? null : () => onTurn(-1),
        ),
        PillButton(
          key: const ValueKey('pdf-page-next'),
          icon: 'page_next',
          tooltip: 'Next slide',
          onPressed: last ? null : () => onTurn(1),
        ),
        if (onHide != null) ...[
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: context.colors.onPanelMuted,
          ),
          PillButton(
            key: const ValueKey('slides-hide-buttons'),
            icon: 'fullscreen',
            tooltip: 'Hide the buttons (a tap goes to the next slide)',
            onPressed: onHide,
          ),
        ],
      ],
    ),
  );
}

/// The one button left in the clean slide show: faint, until it is needed.
class _ShowButtons extends StatelessWidget {
  const _ShowButtons({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 0.4,
    child: Pill(
      child: PillButton(
        key: const ValueKey('slides-show-buttons'),
        icon: 'fullscreen_exit',
        tooltip: 'Show the buttons',
        onPressed: onPressed,
      ),
    ),
  );
}
