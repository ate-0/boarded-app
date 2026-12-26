import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../drawing/clock_text.dart';
import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/items.dart';
import '../more/calculator_window.dart';
import '../more/dice_window.dart';
import '../more/floating_window.dart';
import '../more/insert_image.dart';
import '../more/name_picker_window.dart';
import '../more/timer_window.dart';
import '../drawing/page_content.dart';
import '../drawing/zoom_pan.dart';
import '../geometry/geometry_tool.dart';
import '../geometry/geometry_tools.dart';
import '../pdf/pdf_library.dart';
import '../pdf/device_memory.dart';
import '../pdf/pdf_notes_store.dart';
import '../pdf/thumbnails.dart';
import '../pdf/pdf_pane.dart';
import '../pdf/pdf_picker.dart';
import '../pdf/pdf_session.dart';
import '../storage/settings_store.dart';
import '../drawing/selection.dart';
import '../storage/board_store.dart';
import '../theme.dart';
import '../tools/eraser_panel.dart';
import '../tools/panels/ink_panel.dart';
import '../tools/panels/shape_panels.dart';
import '../tools/panels/text_panel.dart';
import '../tools/panels/more_panel.dart';
import '../tools/more_tools.dart';
import '../platform.dart';
import '../tools/tool.dart';
import '../tools/toolbar.dart';
import '../widgets/controls.dart';
import '../health/health.dart';
import 'actions_menu.dart';
import 'background_panel.dart';
import 'board_document.dart';
import 'page_switcher.dart';
import '../document/document_source.dart';
import '../document/open_document.dart';
import '../slides/pptx_package.dart';
import '../slides/slide_pane.dart';
import '../slides/slide_session.dart';

/// The main board (concept: "First: Main Board").
class BoardScreen extends StatefulWidget {
  const BoardScreen({
    super.key,
    required this.store,
    this.exitApp,
    this.settings,
    this.speedMeter,
    this.images,
    this.pickImage,
    this.pdfLibrary,
    this.pdfOpener,
    this.pdfNotes,
    this.random,
    this.health,
  });

  /// Where the board is loaded from and autosaved to.
  final BoardStore store;

  /// Closes the app on computers; by default asks the system to quit.
  final Future<void> Function()? exitApp;

  /// Settings kept between sessions (the class list); settings.json by default.
  final SettingsStore? settings;

  /// Whether frame times are drawn over the app ("Show speed" in the menu).
  final ValueNotifier<bool>? speedMeter;

  /// Pictures on the board; the app's data folder by default.
  final ImageLibrary? images;

  /// Asks the user for a picture; the gallery or a file dialog by default.
  final Future<PickedImage?> Function()? pickImage;

  /// PDF mode: where PDFs are found, how they are opened, where notes on them go.
  final PdfLibrary? pdfLibrary;
  final DocumentOpener? pdfOpener;
  final PdfNotesStore? pdfNotes;

  /// The dice and the name picker; a new random one by default.
  final math.Random? random;

  /// The black box: what the app does is noted in it; "Crash report" in the
  /// actions menu copies it.
  final Health? health;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

/// The board alone, a PDF alone, or both side by side.
enum _Mode { board, pdf, split }

class _BoardScreenState extends State<BoardScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _tools = ToolController();
  final _selection = Selection();
  final _links = {for (final tool in Tool.values) tool: LayerLink()};
  BoardDocument _document = BoardDocument();
  Autosave? _autosave;
  late final AppLifecycleListener _lifecycle;
  bool _loaded = false;

  /// The tool whose panel is open beside the toolbar, if any.
  Tool? _panel;

  /// "Page background" (from the 3-dot menu) is open beside the toolbar.
  bool _backgroundOpen = false;

  late final SettingsStore _settings = widget.settings ?? FileSettingsStore();
  late final ImageLibrary _images =
      widget.images ?? ImageLibrary(_imagesFolder);
  final _edits = EditRequests();

  /// Open floating windows (calculator, timer...) and where they are; the last is on top.
  final Map<WindowTool, Offset> _windows = {};
  Size _screenSize = Size.zero;

  // --- PDF mode and split screen ---------------------------------------------

  _Mode _mode = _Mode.board;

  /// Split screen: the board's side, and the share of the width it takes.
  bool _boardLeft = true;
  double _split = 0.5;

  /// The open PDF (null: the picker shows).
  OpenDocument? _pdf;
  final _pdfSelection = Selection();
  final _pdfEdits = EditRequests();

  /// The PDF side was touched last: undo, zoom, keys and new notes go there.
  bool _pdfActive = false;
  Rect _boardRect = Rect.zero, _pdfRect = Rect.zero;

  late final PdfLibrary _pdfLibrary =
      widget.pdfLibrary ?? DevicePdfLibrary(_settings);
  late final PdfNotesStore _pdfNotes = widget.pdfNotes ?? FilePdfNotesStore();
  DocumentOpener get _pdfOpener => widget.pdfOpener ?? openDocument;

  /// The open PDF's pane (to turn its pages from the keyboard).
  final GlobalKey<PdfPaneState> _pdfPane = GlobalKey();

  /// The open PowerPoint's pane (to turn its slides from the keyboard).
  final GlobalKey<SlidePaneState> _slidePane = GlobalKey();

  /// The PDF picker's first-page pictures, one PDF at a time, kept on disk.
  late final ThumbnailQueue _thumbnails = ThumbnailQueue(
    opener: _pdfOpener,
    folder: () async => Directory(
      '${(await getApplicationSupportDirectory()).path}/pdf-thumbnails',
    ),
  );

  bool get _onPdf => _pdfActive && _pdf != null && _mode != _Mode.board;
  PageContent get _content =>
      _onPdf ? _pdf!.content : _document.currentPage.content;
  ZoomPan get _viewport =>
      _onPdf ? _pdf!.viewport : _document.currentPage.viewport;
  Selection get _activeSelection => _onPdf ? _pdfSelection : _selection;
  EditRequests get _activeEdits => _onPdf ? _pdfEdits : _edits;

  /// The side that was touched last, in screen coordinates.
  Rect get _activeRect => _onPdf ? _pdfRect : _boardRect;

  /// A side was touched. True when that closed a panel (see
  /// [DrawingSurface.onTouched]).
  bool _touched({required bool pdf}) {
    final closed = _closePanels();
    if (_pdfActive != pdf) setState(() => _pdfActive = pdf);
    return closed;
  }

  /// How much memory PDF pages may use on this device (read when the board opens).
  PdfBudget _pdfBudget = PdfBudget.unknown;

  /// A file is being opened: a second tap on a slow one does nothing.
  bool _opening = false;

  /// Opens a PDF or a PowerPoint (an old .ppt only gets told what to do).
  Future<void> _openPdf(String path) async {
    if (_opening) return;
    _opening = true;
    final kind = documentKindOf(path);
    try {
      if (kind == DocumentKind.oldPowerPoint) {
        throw const OldPowerPointException();
      }
      final from = await _pdfLibrary.readable(path);
      final OpenDocument session = kind == DocumentKind.slides
          ? await SlideSession.open(
              from,
              opener: _pdfOpener,
              notes: _pdfNotes,
              budget: _pdfBudget,
            )
          : await PdfSession.open(
              from,
              opener: _pdfOpener,
              notes: _pdfNotes,
              budget: _pdfBudget,
            );
      widget.health?.event('opened ${kind?.name ?? 'file'}');
      await _pdfLibrary.remember(path);
      if (!mounted) {
        await session.close();
        return;
      }
      if (session is PdfSession) {
        session.freeZoom = _pdfFreeZoom;
        if (!session.restoredView) PdfPane.fitWidth(session, _pdfRect.width);
      }
      final old = _pdf;
      old?.pageChanges.removeListener(_pageChanged);
      session.pageChanges.addListener(_pageChanged);
      setState(() {
        _pdf = session;
        _pdfActive = true;
      });
      await old?.close();
      if (session is SlideSession) await _slidesNotice();
    } catch (e) {
      debugPrint('Boarded: could not open $path ($e).');
      widget.health?.event('could not open ${kind?.name ?? 'file'}: $e');
      if (!mounted) return;
      final message = switch (e) {
        OldPowerPointException(:final message) => message,
        SlideFileException(:final message) => message,
        _ when kind == DocumentKind.slides =>
          'That PowerPoint could not be opened.',
        _ => 'That PDF could not be opened.',
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } finally {
      _opening = false;
    }
  }

  /// Says once, the first time a PowerPoint is opened, that Boarded's own
  /// slide reader is experimental.
  Future<void> _slidesNotice() async {
    final values = await _settings.load();
    if (values['slidesNoticeSeen'] == true || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('slides-notice'),
        title: const Text('PowerPoint in Boarded'),
        content: const Text(
          'Boarded draws the slides itself. This is experimental: some slides '
          'may not look exactly as in PowerPoint. Animations, video and sound '
          'are not shown.',
        ),
        actions: [
          FilledButton(
            key: const ValueKey('slides-notice-ok'),
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    await _settings.change((values) => values['slidesNoticeSeen'] = true);
  }

  /// A PowerPoint turned to another slide: its notes are now in front.
  void _pageChanged() {
    if (mounted) setState(() {});
  }

  /// Saves the notes and goes back to the picker.
  Future<void> _closePdf() async {
    final old = _pdf;
    if (old == null) return;
    _setClean(false);
    old.pageChanges.removeListener(_pageChanged);
    setState(() {
      _pdf = null;
      _pdfActive = false;
    });
    await old.close();
  }

  /// The clean slide show: every button hidden (but the one that brings them
  /// back), the pen chosen; a tap on the slide goes to the next one. Only
  /// for slides filling the screen.
  bool _clean = false;

  bool get _cleanNow => _clean && _mode == _Mode.pdf && _pdf is SlideSession;

  void _setClean(bool on) {
    if (_clean == on) return;
    widget.health?.event('slides buttons ${on ? 'hidden' : 'shown'}');
    if (on) {
      _tools.choose(Tool.pen); // in the colour and size used last
      _pdfSelection.clear();
    }
    setState(() {
      _clean = on;
      _panel = null;
      _backgroundOpen = false;
    });
    // On phones and tablets the system's own bars go too (a swipe from the
    // edge brings them back for a moment).
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.manual,
        overlays: on ? null : SystemUiOverlay.values,
      );
    }
  }

  void _closeMenu() => _scaffold.currentState
    ?..closeDrawer()
    ..closeEndDrawer();

  void _setMode(_Mode mode, {bool? boardLeft}) {
    _closeMenu();
    _setClean(false);
    widget.health?.event(
      'mode ${mode.name}'
      '${mode == _Mode.split ? ' board ${(boardLeft ?? _boardLeft) ? 'left' : 'right'}' : ''}',
    );
    if (mode == _Mode.board) _closePdf();
    setState(() {
      _mode = mode;
      if (boardLeft != null) _boardLeft = boardLeft;
      _pdfActive = mode == _Mode.pdf;
      _panel = null;
      _backgroundOpen = false;
    });
  }

  List<BoardAction> get _actions {
    final splitLeft = BoardAction(
      key: 'action-split-left',
      icon: 'split',
      title: 'Split screen: board on the left',
      subtitle: 'A PDF or PowerPoint on the right',
      onTap: () => _setMode(_Mode.split, boardLeft: true),
    );
    final splitRight = BoardAction(
      key: 'action-split-right',
      icon: 'split',
      title: 'Split screen: board on the right',
      subtitle: 'A PDF or PowerPoint on the left',
      mirrored: true,
      onTap: () => _setMode(_Mode.split, boardLeft: false),
    );
    final board = BoardAction(
      key: 'action-board',
      icon: 'board',
      title: _mode == _Mode.split ? 'Board only' : 'Back to the board',
      subtitle: 'Notes on PDFs and slides are kept',
      onTap: () => _setMode(_Mode.board),
    );
    final pdfMode = BoardAction(
      key: 'action-pdf-mode',
      icon: 'pdf',
      title: _mode == _Mode.split
          ? 'PDF & PowerPoint only'
          : 'PDF & PowerPoint',
      subtitle: 'Open a PDF or slides and write on them',
      onTap: () => _setMode(_Mode.pdf),
    );
    final other = BoardAction(
      key: 'action-pdf-other',
      icon: 'folder',
      title: 'Another file',
      subtitle: 'Back to the PDF & PowerPoint picker',
      onTap: () {
        _closeMenu();
        _closePanels();
        _closePdf();
      },
    );
    return switch (_mode) {
      _Mode.board => [pdfMode, splitLeft, splitRight],
      _Mode.pdf => [board, splitLeft, splitRight, if (_pdf != null) other],
      _Mode.split => [
        board,
        pdfMode,
        BoardAction(
          key: 'action-split-swap',
          icon: 'swap',
          title: 'Swap sides',
          subtitle: 'Board and PDF change places',
          onTap: () => _setMode(_Mode.split, boardLeft: !_boardLeft),
        ),
        if (_pdf != null) other,
      ],
    };
  }

  List<BoardAction> get _debugActions => [
    BoardAction(
      key: 'action-show-speed',
      icon: 'speed',
      title: (widget.speedMeter?.value ?? false) ? 'Hide speed' : 'Show speed',
      subtitle: 'Frame times, to check for lag',
      onTap: _toggleSpeed,
    ),
    if (widget.health != null)
      BoardAction(
        key: 'action-crash-report',
        icon: 'report',
        title: 'Copy crash log',
        subtitle: 'If Boarded froze or closed. No drawings or files in it',
        onTap: () {
          _closeMenu();
          _copyCrashReport();
        },
      ),
  ];

  void _toggleSpeed() {
    final meter = widget.speedMeter;
    if (meter == null) return;
    setState(() => meter.value = !meter.value);
    _keep('showSpeed', meter.value);
  }

  /// Boarded froze, crashed or met errors last time: offer the report.
  void _troubleNotice() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('trouble-notice'),
          duration: const Duration(seconds: 12),
          content: const Text('Boarded froze or closed last time.'),
          action: SnackBarAction(
            label: 'Copy crash report',
            onPressed: _copyCrashReport,
          ),
        ),
      );
  }

  Future<void> _copyCrashReport() async {
    final health = widget.health;
    if (health == null) return;
    final text = await health.report();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Crash report copied. Paste it in a message to send it.',
          ),
        ),
      );
  }

  // --- Settings ---------------------------------------------------------------

  BarPlace _bar = BarPlace.left;

  /// PDFs zoom and move freely, like the board, instead of by their own rules.
  bool _pdfFreeZoom = false;

  /// The file chooser shows names instead of pictures.
  bool _fileNames = false;

  /// Android's older, simpler graphics; null where there is no such switch.
  bool? _safeGraphics;

  Future<void> _keep(String name, Object value) async {
    try {
      await _settings.change((values) => values[name] = value);
    } catch (e) {
      debugPrint('Boarded: could not keep the setting $name ($e).');
    }
  }

  void _useSettings(Map<String, Object?> values) {
    if (!mounted) return;
    if (values['showSpeed'] == true) widget.speedMeter?.value = true;
    setState(() {
      _bar = BarPlace.values.asNameMap()[values['barPlace']] ?? _bar;
      _pdfFreeZoom = values['pdfFreeZoom'] == true;
      _fileNames = values['fileNames'] == true;
    });
  }

  void _setBar(BarPlace place) {
    _closePanels();
    setState(() => _bar = place);
    _keep('barPlace', place.name);
  }

  void _setPdfFreeZoom(bool on) {
    setState(() => _pdfFreeZoom = on);
    if (_pdf case final PdfSession session) session.freeZoom = on;
    _keep('pdfFreeZoom', on);
  }

  void _setFileNames(bool on) {
    setState(() => _fileNames = on);
    _keep('fileNames', on);
  }

  Future<void> _setSafeGraphics(bool on) async {
    await widget.health?.native.setSafeGraphics(on);
    widget.health?.event('safe graphics ${on ? 'on' : 'off'} (next start)');
    if (mounted) setState(() => _safeGraphics = on);
  }

  List<Widget> get _settingsTab => [
    BarPlaceSetting(place: _bar, onChanged: _setBar),
    SettingSwitch(
      key: const ValueKey('pdf-free-zoom'),
      title: 'PDF zooms like the board',
      subtitle: 'Move and zoom PDFs freely. Off: pages stay in the middle.',
      value: _pdfFreeZoom,
      onChanged: _setPdfFreeZoom,
    ),
    if (_safeGraphics case final safe?)
      SettingSwitch(
        key: const ValueKey('safe-graphics'),
        title: 'Safe graphics',
        subtitle:
            'Older, simpler drawing for boards that freeze. '
            'Starts when Boarded opens again.',
        value: safe,
        onChanged: _setSafeGraphics,
      ),
  ];

  static Future<Directory> _imagesFolder() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/boards/images',
  );

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Save before the system may stop the app (Android, iOS) or on desktop exit.
      onHide: _flush,
      onPause: _flush,
      onDetach: _flush,
      onExitRequested: () async {
        await _autosave?.flush();
        await _pdf?.flush();
        return AppExitResponse.exit;
      },
    );
    _tools.addListener(_toolsChanged);
    _load();
    if (widget.health?.last.troubled ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _troubleNotice());
    }
    _settings.load().then(_useSettings, onError: (Object _) {});
    if (widget.health?.native case final native?
        when native.canSwitchGraphics) {
      native.safeGraphics().then((safe) {
        if (mounted) setState(() => _safeGraphics = safe);
      });
    }
    totalMemoryBytes().then((total) => _pdfBudget = PdfBudget.forMemory(total));
  }

  bool _eyedropperHint = false;

  /// Any panel can start the eyedropper: close the panels so the board is in view.
  Tool? _loggedTool;

  void _toolsChanged() {
    if (_tools.tool != _loggedTool) {
      _loggedTool = _tools.tool;
      widget.health?.event('tool ${_tools.tool.name}');
    }
    final waiting = _tools.eyedropper != null;
    if (waiting && !_eyedropperHint) {
      _closePanels();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Tap the board to pick a color.')),
        );
    }
    _eyedropperHint = waiting;
  }

  void _flush() {
    _autosave?.flush();
    _pdf?.flush();
  }

  Future<void> _load() async {
    BoardDocument? loaded;
    var canSave = true;
    try {
      final json = await widget.store.load();
      if (json != null) loaded = BoardDocument.fromJson(json);
    } catch (e) {
      // Unreadable, damaged or saved by a newer version: keep the old file, start fresh.
      debugPrint('Boarded: the saved board could not be opened ($e).');
      try {
        await widget.store.setAside();
      } catch (e) {
        // It cannot even be moved: do not save over it this session.
        debugPrint(
          'Boarded: could not set the old board aside ($e); not saving.',
        );
        canSave = false;
      }
    }
    if (!mounted) {
      loaded?.dispose();
      return;
    }
    setState(() {
      if (loaded != null) {
        _document.dispose();
        _document = loaded;
      }
      _loaded = true;
    });
    if (canSave) {
      _autosave = Autosave(_document, widget.store);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 10),
          content: Text(
            'Boarded could not open its saved board. To keep it safe, '
            'this session will not be saved.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _autosave?.flush();
    _autosave?.dispose();
    _document.dispose();
    _tools.dispose();
    _selection.dispose();
    _edits.dispose();
    _pdf?.close();
    _pdfSelection.dispose();
    _pdfEdits.dispose();
    _thumbnails.dispose();
    if (widget.images == null) _images.dispose();
    super.dispose();
  }

  /// Tools whose settings open when the chosen tool is tapped again.
  static const _panelTools = {
    Tool.select,
    Tool.text,
    Tool.pen,
    Tool.marker,
    Tool.eraser,
    Tool.arrow,
    Tool.shapes,
  };

  /// Exit (computers): save, then quit.
  Future<void> _exit() async {
    await _autosave?.flush();
    await _pdf?.flush();
    final exit = widget.exitApp;
    if (exit != null) {
      await exit();
    } else {
      await ServicesBinding.instance.exitApplication(AppExitType.required);
    }
  }

  void _openWindow(WindowTool tool) {
    _closePanels();
    // Opening an open window brings it to the front.
    setState(() => _windows[tool] = _windows.remove(tool) ?? _windowSpot());
  }

  void _addToPage(PageTool tool) {
    _closePanels();
    switch (tool) {
      case PageTool.time:
        _addClock(ClockKind.time);
      case PageTool.date:
        _addClock(ClockKind.date);
      case PageTool.day:
        _addClock(ClockKind.day);
      case PageTool.note:
        _addNote();
      case PageTool.image:
        _insertImage();
    }
  }

  /// Where a new window goes: beside the toolbar, each one a little lower.
  Offset _windowSpot() {
    final n = _windows.length.toDouble();
    return Offset(96 + 28 * n, 24 + 28 * n);
  }

  void _moveWindow(WindowTool tool, Offset delta) {
    final at = _windows[tool];
    if (at == null) return;
    setState(
      () => _windows[tool] = Offset(
        (at.dx + delta.dx).clamp(-200, math.max(0, _screenSize.width - 100)),
        (at.dy + delta.dy).clamp(0, math.max(0, _screenSize.height - 56)),
      ),
    );
  }

  void _raiseWindow(WindowTool tool) {
    if (_windows.keys.last == tool) return;
    setState(() => _windows[tool] = _windows.remove(tool)!);
  }

  Widget _windowBody(WindowTool tool) => switch (tool) {
    WindowTool.calculator => const CalculatorWindow(),
    WindowTool.timer => const TimerWindow(),
    WindowTool.stopwatch => const StopwatchWindow(),
    WindowTool.picker => NamePickerWindow(
      settings: _settings,
      random: widget.random,
    ),
    WindowTool.dice => DiceWindow(random: widget.random),
  };

  /// The time, date or day as text in the middle of what is on screen (below
  /// the ones already there), selected: ready to move, resize and recolour.
  void _addClock(ClockKind kind) {
    final content = _content, view = _viewport, selection = _activeSelection;
    var style = _tools.textStyle.copyWith(size: 72 / view.scale);
    // Black on a blackboard would not be seen.
    if (!_onPdf &&
        _document.currentPage.background.value.isDark &&
        style.color.computeLuminance() < 0.3) {
      style = style.copyWith(color: const Color(0xFFFFFFFF));
    }
    var item = TextItem(
      position: Offset.zero,
      text: clockText(context, kind),
      style: style,
      clock: kind,
    );
    item = item.transformed(
      delta:
          view.toPage(_activeRect.size.center(Offset.zero)) -
          item.bounds.center,
    );
    bool taken(BoardItem i) =>
        i is TextItem && i.clock != null && i.bounds.overlaps(item.bounds);
    while (content.items.any(taken)) {
      item = item.transformed(delta: Offset(0, item.bounds.height));
    }
    content.add(item);
    _tools.choose(Tool.select);
    selection.set([item]);
  }

  /// A sticky note in the middle of what is on screen, ready to type in.
  void _addNote() {
    final content = _content, view = _viewport;
    final side = 220 / view.scale;
    final note = NoteItem(
      rect: Rect.fromCenter(
        center: view.toPage(_activeRect.size.center(Offset.zero)),
        width: side,
        height: side,
      ),
      text: '',
      color: _tools.noteColor,
    );
    content.add(note);
    _activeEdits.edit(note);
  }

  /// A picture from the gallery or a file, in the middle of the screen and
  /// selected, so it can be moved and resized straight away.
  Future<void> _insertImage() async {
    final content = _content, view = _viewport, selection = _activeSelection;
    final area = _activeRect.size;
    try {
      final picked = await (widget.pickImage ?? pickImageFromDevice)();
      if (picked == null || !mounted) return;
      final image = await boardImageFrom(picked);
      final size = await ImageLibrary.sizeOf(image.bytes);
      final id = await _images.add(image.bytes, image.type);
      if (!mounted || size.isEmpty) return;
      final longest = math.max(size.width, size.height);
      final fit = math.min(area.width, area.height) * 0.6;
      // Big pictures fit 60% of the screen; small ones show at least 160 px.
      final shown =
          (longest > fit ? fit : math.max(longest, 160.0)) / view.scale;
      final k = shown / longest;
      final item = ImageItem(
        rect: Rect.fromCenter(
          center: view.toPage(area.center(Offset.zero)),
          width: size.width * k,
          height: size.height * k,
        ),
        imageId: id,
      );
      content.add(item);
      _tools.choose(Tool.select);
      selection.set([item]);
    } catch (e) {
      debugPrint('Boarded: could not insert the picture ($e).');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('That picture could not be opened.')),
        );
    }
  }

  final _stack = GlobalKey();

  /// The middle of the tool tapped last: where its panel goes when the bar is
  /// at the bottom.
  double _panelX = 0;

  void _toolTapped(Tool tool) {
    final button = GlobalObjectKey(_links[tool]!).currentContext
        ?.findRenderObject();
    if (button is RenderBox) {
      _panelX = button
          .localToGlobal(
            button.size.center(Offset.zero),
            ancestor: _stack.currentContext?.findRenderObject(),
          )
          .dx;
    }
    if (tool == Tool.more) {
      // A menu, not a drawing tool: the chosen tool stays.
      setState(() => _panel = _panel == Tool.more ? null : Tool.more);
      return;
    }
    if (_tools.tool == tool && _panelTools.contains(tool)) {
      setState(() => _panel = _panel == tool ? null : tool);
      return;
    }
    _tools.choose(tool);
    // The shapes tool needs a shape: its panel opens straight away.
    setState(() => _panel = tool == Tool.shapes ? tool : null);
    if (!tool.ready) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${tool.label} arrives in a later beta.')),
        );
    }
  }

  /// True when one was open.
  bool _closePanels() {
    if (_panel == null && !_backgroundOpen) return false;
    setState(() {
      _panel = null;
      _backgroundOpen = false;
    });
    return true;
  }

  void _openBackground() => setState(() {
    _panel = null;
    _backgroundOpen = true;
  });

  void _useBackgroundOnEveryPage() {
    _document.useBackgroundOnEveryPage();
    final n = _document.pageCount;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            n == 1
                ? 'There is one page; new pages take this background too.'
                : 'Background used on all $n pages.',
          ),
        ),
      );
  }

  Widget? _panelFor(Tool tool) => switch (tool) {
    Tool.pen || Tool.marker => InkPanel(tool: tool, tools: _tools),
    Tool.eraser => EraserPanel(tools: _tools, onChosen: _closePanels),
    Tool.select => SelectPanel(tools: _tools, onChosen: _closePanels),
    Tool.shapes => ShapePanel(tools: _tools, onChosen: _closePanels),
    Tool.arrow => ArrowPanel(tools: _tools),
    Tool.text => TextPanel(tools: _tools),
    Tool.hand => null,
    Tool.more => MorePanel(
      onOpen: _openWindow,
      onAdd: _addToPage,
      geometry: _activeGeometry,
      onToggleGeometry: _toggleGeometry,
      onExit: isDesktop ? _exit : null,
      onBackground: _mode == _Mode.pdf ? null : _openBackground,
    ),
  };

  /// The geometry tools lying on each board page (kept while the app runs).
  final Expando<GeometryTools> _geometry = Expando('geometry tools');

  GeometryTools _boardGeometry(BoardPage page) => _geometry[page] ??=
      GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm);

  /// The geometry tools lying on each PDF, by its fingerprint, so a PDF
  /// opened again in the same session finds them where they were.
  final Map<String, GeometryTools> _pdfGeometry = {};

  GeometryTools _pdfGeometryOf(OpenDocument session) =>
      _pdfGeometry[session.id] ??= GeometryTools(
        // PDF pages and slides both lie 1000 units wide.
        unitsPerCm: pdfUnitsPerCm(session.source.pageSizes, 1000),
      );

  /// The tools of the side touched last.
  GeometryTools get _activeGeometry =>
      _onPdf ? _pdfGeometryOf(_pdf!) : _boardGeometry(_document.currentPage);

  /// Lays [kind] in the middle of the visible page, or takes it away.
  void _toggleGeometry(GeometryKind kind) {
    final middle = _viewport.toPage(_activeRect.size.center(Offset.zero));
    _activeGeometry.toggle(kind, middle);
  }

  void _undo() => _content.undo();

  static final Map<LogicalKeyboardKey, int> _slideKeys = {
    LogicalKeyboardKey.pageDown: 1,
    LogicalKeyboardKey.arrowDown: 1,
    LogicalKeyboardKey.arrowRight: 1,
    LogicalKeyboardKey.space: 1,
    LogicalKeyboardKey.pageUp: -1,
    LogicalKeyboardKey.arrowUp: -1,
    LogicalKeyboardKey.arrowLeft: -1,
  };

  static final Map<LogicalKeyboardKey, int> _pageKeys = {
    LogicalKeyboardKey.pageDown: 1,
    LogicalKeyboardKey.arrowDown: 1,
    LogicalKeyboardKey.pageUp: -1,
    LogicalKeyboardKey.arrowUp: -1,
  };

  /// Board shortcuts: Ctrl/Cmd+Z undo, Ctrl/Cmd+Shift+Z or Ctrl+Y redo, Delete or
  /// Backspace delete the selection, Ctrl/Cmd+D duplicate it. While a text box has
  /// the keyboard, keys belong to it (Backspace types, Ctrl+Z undoes typing).
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // Full PDF mode before a PDF is chosen: the board is hidden, so undo,
    // delete and the like would change what nobody sees.
    if (_mode == _Mode.pdf && _pdf == null) return KeyEventResult.ignored;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus != null &&
        (focus.widget is EditableText ||
            focus.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final command = keys.isControlPressed || keys.isMetaPressed;
    final key = event.logicalKey;
    void Function()? action;
    if (_cleanNow && key == LogicalKeyboardKey.escape) {
      action = () => _setClean(false); // Esc ends the show, as in PowerPoint
    } else if (command && key == LogicalKeyboardKey.keyZ) {
      action = keys.isShiftPressed ? _redo : _undo;
    } else if (keys.isControlPressed && key == LogicalKeyboardKey.keyY) {
      action = _redo;
    } else if (command && key == LogicalKeyboardKey.keyD) {
      action = _duplicateSelection;
    } else if (!command &&
        (key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace)) {
      action = _deleteSelection;
    } else if (!command && _onPdf && _pdf is SlideSession) {
      // Arrows, Page Up/Down and Space (and slide clickers) turn the slides.
      final by = _slideKeys[key];
      if (by != null) action = () => _slidePane.currentState?.turnSlide(by);
    } else if (!command && _onPdf && _pageKeys.containsKey(key)) {
      // Page keys (and slide clickers, which send them) turn the PDF's pages.
      action = () => _pdfPane.currentState?.turnPage(_pageKeys[key]!);
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  void _deleteSelection() => _activeSelection.deleteFrom(_content);
  void _duplicateSelection() => _activeSelection.duplicateIn(
    _content,
    const Offset(24, 24) / _viewport.scale,
  );
  void _redo() => _content.redo();

  /// Asks, then deletes everything on [content] (the side touched last) as one
  /// undo step.
  Future<void> _clearAll(PageContent content) async {
    _closePanels();
    final pdf = _onPdf && identical(content, _pdf?.content);
    final what = !pdf
        ? 'Delete everything on this page?'
        : _pdf is SlideSession
        ? 'Delete all notes on this slide?'
        : 'Delete all notes on this PDF?';
    final yes = await confirmDelete(
      context,
      question: what,
      answer: 'Delete everything',
    );
    if (!yes || !mounted) return;
    (pdf ? _pdfSelection : _selection).clear();
    content.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffold,
      backgroundColor: BoardedColors.board,
      // One on each side: the handle opens the one opposite the main bar.
      drawer: _sidePanel(left: true),
      endDrawer: _sidePanel(left: false),
      // The edges are for drawing; the grey handle opens the menu.
      drawerEdgeDragWidth: 0,
      body: SafeArea(
        child: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, box) => ListenableBuilder(
              listenable: _document,
              builder: (context, _) => _board(box.biggest),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidePanel({required bool left}) => ActionsDrawer(
    left: left,
    actions: _actions,
    debug: _debugActions,
    settings: _settingsTab,
    onExit: isDesktop ? _exit : null,
  );

  Widget _boardPane() {
    final page = _document.currentPage;
    return IgnorePointer(
      ignoring: !_loaded,
      child: DrawingSurface(
        key: ObjectKey(page),
        content: page.content,
        viewport: page.viewport,
        tools: _tools,
        onTouched: () => _touched(pdf: false),
        selection: _selection,
        images: _images,
        edits: _edits,
        background: page.background,
        geometry: _boardGeometry(page),
      ),
    );
  }

  bool get _pdfAtRight => _pdfRect.right >= _screenSize.width - 1;

  /// The PDF side is narrow and starts at the left edge, where the zoom and
  /// undo pills are: its page button goes above them.
  bool get _pdfBesidePills => _pdfRect.left < 1 && _pdfRect.width < 560;

  /// Where the main bar and the zoom and undo pills lie: the whole screen, or
  /// in split screen the board's side until a file is open beside it (they are
  /// for the board alone then, and must not cover the chooser).
  Rect get _toolsRect => _mode == _Mode.split && _pdf == null
      ? _boardRect
      : Offset.zero & _screenSize;

  /// The board's page button goes above the pills where its side is too narrow
  /// for both.
  bool get _boardBesidePills =>
      _toolsRect.left >= _boardRect.left &&
      _toolsRect.left < _boardRect.right &&
      _boardRect.width < 460;

  /// How far a main bar at the bottom lies from the edge: beside the pills
  /// where there is room, else above them (and the page buttons).
  double get _barBottom {
    if (_mode != _Mode.split && _screenSize.width >= 940) return 12;
    final raised =
        (_mode != _Mode.board && _pdf != null && _pdfBesidePills) ||
        (_mode != _Mode.pdf && _boardBesidePills);
    return raised ? 140 : 76;
  }

  Widget _pdfSide() {
    final session = _pdf;
    if (session == null) {
      return PdfPicker(
        library: _pdfLibrary,
        thumbnails: _thumbnails,
        onOpen: _openPdf,
        names: _fileNames,
        onNames: _setFileNames,
        onClose: _mode == _Mode.pdf ? () => _setMode(_Mode.board) : null,
      );
    }
    if (session is SlideSession) {
      return SlidePane(
        key: _slidePane,
        session: session,
        tools: _tools,
        selection: _pdfSelection,
        edits: _pdfEdits,
        images: _images,
        onTouched: () => _touched(pdf: true),
        besidePills: _pdfBesidePills,
        geometry: _pdfGeometryOf(session),
        clean: _cleanNow,
        // Split screen keeps its buttons: the board beside needs them.
        onToggleClean: _mode == _Mode.pdf ? () => _setClean(!_clean) : null,
        onEndShow: () => _setClean(false),
      );
    }
    return PdfPane(
      key: _pdfPane,
      session: session as PdfSession,
      tools: _tools,
      selection: _pdfSelection,
      edits: _pdfEdits,
      images: _images,
      onTouched: () => _touched(pdf: true),
      besidePills: _pdfBesidePills,
      rightInset: !_pdfAtRight
          ? 0
          : _bar == BarPlace.right
          ? 12 + Toolbar.width + 8
          : 30,
      geometry: _pdfGeometryOf(session),
    );
  }

  /// The board, the PDF, or both with a divider between them.
  Widget _panes(Size size) {
    final full = Offset.zero & size;
    switch (_mode) {
      case _Mode.board:
        _boardRect = full;
        return _boardPane();
      case _Mode.pdf:
        _pdfRect = full;
        return _pdfSide();
      case _Mode.split:
        const divider = 14.0;
        final room = math.max(1.0, size.width - divider);
        final leftWidth = (room * _split).roundToDouble();
        final left = Rect.fromLTWH(0, 0, leftWidth, size.height);
        final right = Rect.fromLTRB(
          leftWidth + divider,
          0,
          size.width,
          size.height,
        );
        _boardRect = _boardLeft ? left : right;
        _pdfRect = _boardLeft ? right : left;
        return Row(
          children: [
            SizedBox(
              width: left.width,
              child: _boardLeft ? _boardPane() : _pdfSide(),
            ),
            SplitDivider(
              width: divider,
              // From the latest split: several moves can come before a rebuild.
              onDrag: (dx) =>
                  setState(() => _split = (_split + dx / room).clamp(0.2, 0.8)),
            ),
            SizedBox(
              width: right.width,
              child: _boardLeft ? _pdfSide() : _boardPane(),
            ),
          ],
        );
    }
  }

  Widget _board(Size size) {
    _screenSize = size;
    final panes = _panes(size);
    final content = _content;
    final boardShown = _mode != _Mode.pdf;
    final clean = _cleanNow;
    // PDF mode before a PDF is chosen: nothing to draw on, so no tools (they
    // come with the PDF). Split screen keeps them, on the board's side. The
    // clean slide show hides them all.
    final toolsShown = (boardShown || _pdf != null) && !clean;
    final area = _toolsRect;
    final barLeft = area.left + 12, barRight = size.width - area.right + 12;
    // The sides of the split screen each have their own zoom: the button beside
    // undo is for the side it lies on, the other side has one of its own.
    final split = _mode == _Mode.split && _pdf != null;
    final pillsOnPdf =
        _pdf != null && (_mode == _Mode.pdf || (split && !_boardLeft));
    // Panels open towards the middle, or where there is room for them.
    const panelRoom = 14.0 + 300;
    final panelsRight = _bar == BarPlace.left
        ? barLeft + Toolbar.width + panelRoom <= size.width
        : size.width - barRight - Toolbar.width - panelRoom < 0;
    return Stack(
      key: _stack,
      children: [
        Positioned.fill(child: panes),
        if (toolsShown)
          Positioned(
            left: _bar == BarPlace.right ? null : barLeft,
            right: _bar == BarPlace.left ? null : barRight,
            top: _bar == BarPlace.bottom ? null : 12,
            // Beside: keep clear of the zoom, undo and page pills.
            bottom: _bar == BarPlace.bottom ? _barBottom : 76,
            child: Center(
              child: Toolbar(
                tools: _tools,
                onTap: _toolTapped,
                links: _links,
                place: _bar,
              ),
            ),
          ),
        if (split)
          if (_zoomPill(pdf: !pillsOnPdf) case final pill?)
            // Left out where the side is too narrow for it and its page button.
            if ((pillsOnPdf ? _boardRect : _pdfRect) case final side
                when side.width >= 300)
              Positioned(
                left: side.left + 12,
                bottom: 12,
                height: 52, // level with the page button's middle
                child: Center(child: pill),
              ),
        if (toolsShown)
          Positioned(
            left: barLeft,
            bottom: 12,
            child: Row(
              children: [
                if (_zoomPill(pdf: pillsOnPdf) case final pill?) ...[
                  pill,
                  const SizedBox(width: 10),
                ],
                ListenableBuilder(
                  listenable: content,
                  builder: (context, _) => UndoRedoPill(
                    onUndo: content.canUndo ? content.undo : null,
                    onRedo: content.canRedo ? content.redo : null,
                    onClearAll: content.items.isEmpty
                        ? null
                        : () => _clearAll(content),
                  ),
                ),
              ],
            ),
          ),
        if (boardShown)
          Positioned(
            right: size.width - _boardRect.right + 12,
            bottom: _boardBesidePills ? 76 : 12,
            child: PageSwitcher(
              document: _document,
              pane: _boardRect.size,
              images: _images,
            ),
          ),
        if (!clean)
          Positioned(
            left: _bar == BarPlace.right ? 0 : null,
            right: _bar == BarPlace.right ? null : 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: ActionsHandle(
                left: _bar == BarPlace.right,
                onOpen: () => _bar == BarPlace.right
                    ? _scaffold.currentState!.openDrawer()
                    : _scaffold.currentState!.openEndDrawer(),
              ),
            ),
          ),
        for (final MapEntry(key: tool, value: at) in _windows.entries)
          Positioned(
            key: ValueKey('window-${tool.name}'),
            left: at.dx,
            top: at.dy,
            child: Listener(
              onPointerDown: (_) => _raiseWindow(tool),
              child: ConstrainedBox(
                // Small screens: the window shrinks to fit rather than being cut off.
                constraints: BoxConstraints(
                  maxWidth: math.max(200, size.width - 16),
                  maxHeight: math.max(200, size.height - 16),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: FloatingWindow(
                    tool: tool,
                    onDrag: (delta) => _moveWindow(tool, delta),
                    onClose: () => setState(() => _windows.remove(tool)),
                    child: _windowBody(tool),
                  ),
                ),
              ),
            ),
          ),
        // Page background: beside the main bar, in the middle of the screen
        // (it is tall: it scrolls when the screen is short).
        if (_backgroundOpen && boardShown)
          if (_bar == BarPlace.bottom)
            _aboveBar(_backgroundPanel())
          else
            Positioned(
              left: !panelsRight
                  ? null
                  : _bar == BarPlace.left
                  ? barLeft + Toolbar.width + 14
                  : size.width - barRight + 14,
              right: panelsRight
                  ? null
                  : _bar == BarPlace.right
                  ? barRight + Toolbar.width + 14
                  : size.width - barLeft + 14,
              top: 12,
              bottom: 12,
              child: Center(child: _backgroundPanel()),
            ),
        // Tool panels and the 3-dot menu open above any floating window.
        if (_panel case final tool? when toolsShown)
          if (_panelFor(tool) case final panel?)
            if (_bar == BarPlace.bottom)
              _aboveBar(
                SingleChildScrollView(
                  key: ValueKey('panel-${tool.name}'),
                  child: panel,
                ),
              )
            else
              Positioned(
                left: 0,
                top: 0,
                child: CompositedTransformFollower(
                  link: _links[tool]!,
                  targetAnchor: panelsRight
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  followerAnchor: panelsRight
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  offset: Offset(panelsRight ? 14 : -14, 0),
                  child: KeyedSubtree(
                    key: ValueKey('panel-${tool.name}'),
                    child: panel,
                  ),
                ),
              ),
      ],
    );
  }

  /// How far the board or the PDF is zoomed; a tap puts it back. Null for
  /// slides, which always fill their part of the screen.
  Widget? _zoomPill({required bool pdf}) {
    final session = pdf ? _pdf : null;
    if (session is SlideSession) return null;
    final view = session?.viewport ?? _document.currentPage.viewport;
    return ListenableBuilder(
      listenable: view,
      builder: (context, _) => ZoomPill(
        zoom: view.scale,
        onReset: () => session is PdfSession
            ? PdfPane.fitWidth(session, _pdfRect.width)
            : view.resetZoom(_boardRect.size.center(Offset.zero)),
      ),
    );
  }

  Widget _backgroundPanel() => KeyedSubtree(
    key: const ValueKey('panel-background'),
    child: BackgroundPanel(
      page: _document.currentPage.background,
      tools: _tools,
      onEveryPage: _useBackgroundOnEveryPage,
    ),
  );

  /// A panel of a main bar at the bottom: above the tapped tool, on screen.
  Widget _aboveBar(Widget panel) => Positioned.fill(
    child: CustomSingleChildLayout(
      delegate: _AboveBar(x: _panelX, bottom: _barBottom + Toolbar.width + 14),
      child: panel,
    ),
  );
}

class _AboveBar extends SingleChildLayoutDelegate {
  const _AboveBar({required this.x, required this.bottom});

  final double x, bottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) =>
      BoxConstraints.loose(
        Size(
          math.max(0, box.maxWidth - 24),
          math.max(0, box.maxHeight - bottom - 12),
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
    (x - child.width / 2).clamp(
      12,
      math.max(12, size.width - 12 - child.width),
    ),
    size.height - bottom - child.height,
  );

  @override
  bool shouldRelayout(_AboveBar old) => old.x != x || old.bottom != bottom;
}
