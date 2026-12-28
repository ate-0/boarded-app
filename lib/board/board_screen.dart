import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/items.dart';
import '../more/insert_image.dart';
import '../more/tool_windows.dart';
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
import '../look/controls.dart';
import '../look/look.dart';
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
import '../health/crash_report.dart';
import '../health/health.dart';
import '../save/save_copy.dart';
import 'actions_menu.dart';
import 'loading_box.dart';
import 'background_panel.dart';
import 'board_document.dart';
import 'page_inserts.dart';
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
    this.looks,
    this.images,
    this.pickImage,
    this.pdfLibrary,
    this.pdfOpener,
    this.pdfNotes,
    this.random,
    this.health,
    this.keepFile = keepOnDevice,
  });

  /// Where the board is loaded from and autosaved to.
  final BoardStore store;

  /// Closes the app; by default the way the system does it.
  final Future<void> Function()? exitApp;

  /// Settings kept between sessions (the class list); settings.json by default.
  final SettingsStore? settings;

  /// Whether frame times are drawn over the app ("Show speed" in the menu).
  final ValueNotifier<bool>? speedMeter;

  /// Dark or light, and which look (Settings).
  final ValueNotifier<LookSettings>? looks;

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

  /// Asks where a saved copy should go, and puts it there.
  final FileKeeper keepFile;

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
  final _buttons = {for (final tool in Tool.values) tool: GlobalKey()};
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

  /// The floating windows (calculator, timer...).
  final _windows = GlobalKey<ToolWindowsState>();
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

  /// The file being opened, until it is there or the X in the box stops it.
  Object? _opening;

  /// The last file closed; its writing is saved when this is done.
  Future<void>? _closing;

  /// Opens a PDF or a PowerPoint (an old .ppt only gets told what to do).
  Future<void> _openPdf(String path) async {
    if (_opening != null) return;
    final mine = _opening = Object();
    final navigator = Navigator.of(context, rootNavigator: true);
    void stopped() {
      if (_opening == mine) _opening = null;
    }

    // At the start of the app the side of the file shows that it is loading.
    final box = !_reopening;
    if (box) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const LoadingBox(key: ValueKey('loading')),
      ).whenComplete(stopped);
    }
    void done() {
      if (_opening != mine) return;
      _opening = null;
      if (box && mounted) navigator.pop();
    }

    final kind = documentKindOf(path);
    try {
      if (kind == DocumentKind.oldPowerPoint) {
        throw const OldPowerPointException();
      }
      // The same file again: first its writing has to be saved.
      await _closing;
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
      if (_opening == mine) await _pdfLibrary.remember(path);
      if (!mounted || _opening != mine) {
        await session.close();
        return;
      }
      widget.health?.event('opened ${kind?.name ?? 'file'}');
      done();
      if (session is PdfSession) {
        session.freeZoom = _pdfFreeZoom;
        if (!session.restoredView) PdfPane.fitWidth(session, _pdfRect.width);
      }
      final old = _pdf;
      old?.pageChanges.removeListener(_pageChanged);
      session.pageChanges.addListener(_pageChanged);
      setState(() {
        _pdf = session;
        _pdfPath = path;
        _pdfActive = true;
      });
      session.viewport.addListener(_moved);
      _keepPlace();
      await old?.close();
      if (session is SlideSession) await _slidesNotice();
    } catch (e) {
      debugPrint('Boarded: could not open $path ($e).');
      widget.health?.event('could not open ${kind?.name ?? 'file'}: $e');
      if (!mounted || _opening != mine) return;
      done();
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
      done();
    }
  }

  /// Says once, the first time a PowerPoint is opened, that Boarded's own
  /// slide reader is experimental.
  Future<void> _slidesNotice() async {
    final values = await _settings.load();
    if (values['slidesNoticeSeen'] == true || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => LookDialog(
        key: const ValueKey('slides-notice'),
        title: 'PowerPoint in Boarded',
        content: const Text(
          'Boarded draws the slides itself. This is experimental: some slides '
          'may not look exactly as in PowerPoint. Animations, video and sound '
          'are not shown.',
        ),
        buttons: [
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
    _moved();
  }

  // --- Where you left off ------------------------------------------------------

  /// The open file as it was chosen (its session may read a copy).
  String? _pdfPath;

  /// The file of last time is being opened again.
  bool _reopening = false;

  /// Keeps the place a moment after the last move in the file.
  Timer? _placeTimer;

  /// The file was opened again by itself, less than [_settled] ago.
  bool _settling = false;

  void _moved() {
    if (!_settling) _keepPlaceIn(const Duration(seconds: 1));
  }

  void _keepPlaceIn(Duration wait) {
    if (_reopening) return;
    _placeTimer?.cancel();
    _placeTimer = Timer(wait, _keepPlace);
  }

  /// Keeps which file is open, how, and where in it (nothing on the board
  /// alone: the board keeps its own page).
  Future<void> _keepPlace() async {
    if (_reopening) return;
    _placeTimer?.cancel();
    _placeTimer = null;
    _settling = false;
    final session = _pdf;
    await _keep('place', switch (session) {
      null => null,
      _ => {
        'path': _pdfPath,
        'mode': _mode.name,
        'boardLeft': _boardLeft,
        'split': _split,
        'spot': session.spot,
      },
    });
  }

  /// How long a file opened again has to stay open before it is kept as the
  /// place again: one that freezes or crashes Boarded must not come back at
  /// every start.
  static const _settled = Duration(seconds: 30);

  /// Opens the file that was open last time, as it was.
  Future<void> _reopen(Object? place) async {
    if (place is! Map) return;
    final path = place['path'], split = place['split'];
    final mode = _Mode.values.asNameMap()[place['mode']];
    if (path is! String || mode == null || mode == _Mode.board) return;
    await _keep('place', null);
    // Gone, or on a stick that was pulled out; or something was opened already.
    if (!mounted || !File(path).existsSync()) return;
    if (_mode != _Mode.board || _opening != null) return;
    setState(() {
      _mode = mode;
      _boardLeft = place['boardLeft'] != false;
      if (split is num) _split = split.toDouble().clamp(0.2, 0.8);
      _reopening = true;
    });
    await _openPdf(path);
    if (!mounted) return;
    setState(() => _reopening = false);
    if (_pdf == null || _mode == _Mode.board) {
      _setMode(_Mode.board);
      return;
    }
    _settling = true;
    _pdf!.returnTo(place['spot']);
    _keepPlaceIn(_settled);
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
    _keepPlace();
    await (_closing = old.close().catchError((Object e) {
      debugPrint('Boarded: could not close a file well ($e).');
    }));
  }

  /// The [OpenRow]: shows the open file there, or, where it is shown already,
  /// asks for another one. From the board the file of before comes back.
  void _open(OpenPlace to) {
    if (to == _openPlace && _pdf != null) {
      _pdfPath = null;
      _chooseAnother();
      return;
    }
    final before = _mode == _Mode.board ? _pdfPath : null;
    switch (to) {
      case OpenPlace.whole:
        _setMode(_Mode.pdf);
      case OpenPlace.left:
        _setMode(_Mode.split, boardLeft: false);
      case OpenPlace.right:
        _setMode(_Mode.split, boardLeft: true);
    }
    if (before != null && File(before).existsSync()) _openPdf(before);
  }

  OpenPlace? get _openPlace => switch (_mode) {
    _Mode.board => null,
    _Mode.pdf => OpenPlace.whole,
    _Mode.split => _boardLeft ? OpenPlace.right : OpenPlace.left,
  };

  void _chooseAnother() {
    _closeMenu();
    _closePanels();
    _closePdf();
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
    _keepPlace();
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
      onTap: _chooseAnother,
    );
    final emptyPage = _document.currentPage.content.items.isEmpty;
    final emptyBoard = Iterable<int>.generate(_document.pageCount)
        .every((i) => _document.pageAt(i).content.items.isEmpty);
    final saveBoard = [
      BoardAction(
        key: 'action-save-picture',
        icon: 'image',
        title: 'Save this page as a picture',
        subtitle: emptyPage
            ? 'This page is still empty'
            : 'What is on the page now, as a PNG file',
        onTap: emptyPage ? null : _savePicture,
      ),
      BoardAction(
        key: 'action-save-board',
        icon: 'save',
        title: 'Save the board as a PDF',
        subtitle: emptyBoard
            ? 'The board is still empty'
            : 'All its pages, to print or to share',
        onTap: emptyBoard ? null : _saveBoardPdf,
      ),
    ];
    final saveFile = [
      if (_pdf case final session?)
        BoardAction(
          key: 'action-save-file',
          icon: 'save',
          title: session is SlideSession
              ? 'Save the PowerPoint with your writing'
              : 'Save the PDF with your writing',
          subtitle: hasNotes(session)
              ? 'As a new file. This one stays as it is'
              : 'Nothing is written on it yet',
          onTap: hasNotes(session) ? () => _saveWritten(session) : null,
        ),
    ];
    final exit = BoardAction(
      key: 'action-exit',
      icon: 'close',
      title: 'Exit Boarded',
      subtitle: 'Everything is saved first',
      onTap: _exit,
    );
    if (!_oldPdfButtons) {
      return [
        if (_mode != _Mode.board) board,
        ...saveFile,
        if (_mode != _Mode.pdf) ...saveBoard,
        exit,
      ];
    }
    return switch (_mode) {
      _Mode.board => [pdfMode, splitLeft, splitRight, ...saveBoard, exit],
      _Mode.pdf => [
        board,
        splitLeft,
        splitRight,
        if (_pdf != null) other,
        ...saveFile,
        exit,
      ],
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
        ...saveFile,
        ...saveBoard,
        exit,
      ],
    };
  }

  // --- Saving copies -----------------------------------------------------------

  void _savePicture() {
    final page = _document.currentPage;
    _save(
      name: boardFileName('png'),
      write: (to) => writeBoardPicture(page, _images, to),
    );
  }

  void _saveBoardPdf() => _save(
    name: boardFileName('pdf'),
    write: (to) => writeBoardPdf(_document, _images, to),
  );

  void _saveWritten(OpenDocument session) => _save(
    name: writtenFileName(session.name),
    write: (to) => writeWithNotes(session, _images, to),
    original: _pdfPath,
  );

  void _save({
    required String name,
    required Future<void> Function(File to) write,
    String? original,
  }) {
    _closeMenu();
    _closePanels();
    widget.health?.event('saving a ${name.split('.').last} copy');
    saveCopy(
      context,
      name: name,
      write: write,
      keep: widget.keepFile,
      original: original,
    );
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
          copyCrashReport(widget.health!);
        },
      ),
  ];

  void _toggleSpeed() {
    final meter = widget.speedMeter;
    if (meter == null) return;
    setState(() => meter.value = !meter.value);
    _keep('showSpeed', meter.value);
  }

  // --- Settings ---------------------------------------------------------------

  BarPlace _bar = BarPlace.left;

  /// PDFs zoom and move freely, like the board, instead of by their own rules.
  bool _pdfFreeZoom = false;

  /// The rows for PDFs and PowerPoints of before the [OpenRow].
  bool _oldPdfButtons = false;

  /// The file chooser shows names instead of pictures.
  bool _fileNames = false;

  /// Android's older, simpler graphics; null where there is no such switch.
  bool? _safeGraphics;

  Future<void> _keep(String name, Object? value) async {
    try {
      await _settings.change((values) => values[name] = value);
    } catch (e) {
      debugPrint('Boarded: could not keep the setting $name ($e).');
    }
  }

  void _useSettings(Map<String, Object?> values) {
    if (!mounted) return;
    if (values['showSpeed'] == true) widget.speedMeter?.value = true;
    widget.looks?.value = lookSettings(values);
    setState(() {
      _bar = BarPlace.values.asNameMap()[values['barPlace']] ?? _bar;
      _pdfFreeZoom = values['pdfFreeZoom'] == true;
      _fileNames = values['fileNames'] == true;
      _oldPdfButtons = values['oldPdfButtons'] == true;
    });
  }

  void _setLook({bool? dark, required AppLook? look}) {
    final looks = widget.looks!;
    looks.value = (dark: dark ?? looks.value.dark, look: look);
    _keep('darkMode', looks.value.dark);
    _keep('look', look?.name ?? 'automatic');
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

  void _setOldPdfButtons(bool on) {
    setState(() => _oldPdfButtons = on);
    _keep('oldPdfButtons', on);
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
    if (widget.looks case final looks?) ...[
      SettingSwitch(
        key: const ValueKey('dark-mode'),
        title: 'Dark mode',
        subtitle: 'Dark bars, menus and windows. Your pages stay as they are.',
        value: looks.value.dark,
        onChanged: (on) => _setLook(dark: on, look: looks.value.look),
      ),
      SettingChoice(
        title: 'App look',
        options: [
          (null, 'look-automatic', 'Auto'),
          for (final look in AppLook.values)
            (look, 'look-${look.name}', look.label),
        ],
        value: looks.value.look,
        onChanged: (look) => _setLook(look: look),
      ),
    ],
    SettingChoice(
      title: 'Main bar place',
      options: [
        for (final p in BarPlace.values) (p, 'bar-place-${p.name}', p.label),
      ],
      value: _bar,
      onChanged: _setBar,
    ),
    SettingSwitch(
      key: const ValueKey('pdf-free-zoom'),
      title: 'PDF zooms like the board',
      subtitle: 'Move and zoom PDFs freely. Off: pages stay in the middle.',
      value: _pdfFreeZoom,
      onChanged: _setPdfFreeZoom,
    ),
    SettingSwitch(
      key: const ValueKey('old-pdf-buttons'),
      title: 'Old PDF buttons',
      subtitle:
          'A row for each way to open a file in Quick actions, instead '
          'of one with three buttons.',
      value: _oldPdfButtons,
      onChanged: _setOldPdfButtons,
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
        await _flush();
        return AppExitResponse.exit;
      },
    );
    _tools.addListener(_toolsChanged);
    _load();
    if (widget.health case final health? when health.last.troubled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showTroubleNotice(context, health);
      });
    }
    final budget = totalMemoryBytes().then(
      (total) => _pdfBudget = PdfBudget.forMemory(total),
    );
    _settings.load().then((values) async {
      _useSettings(values);
      await budget;
      await _reopen(values['place']);
    }, onError: (Object _) {});
    if (widget.health?.native case final native?
        when native.canSwitchGraphics) {
      native.safeGraphics().then((safe) {
        if (mounted) setState(() => _safeGraphics = safe);
      });
    }
  }

  bool _picking = false;

  /// Any panel can start the eyedropper: close the panels so the board is in view.
  Tool? _loggedTool;

  void _toolsChanged() {
    if (_tools.tool != _loggedTool) {
      _loggedTool = _tools.tool;
      widget.health?.event('tool ${_tools.tool.name}');
    }
    final waiting = _tools.eyedropper != null;
    if (waiting && !_picking) _closePanels();
    _picking = waiting;
  }

  Future<void> _flush() => Future.wait([
    ?_autosave?.flush(),
    ?_pdf?.flush(),
    if (_placeTimer != null) _keepPlace(),
  ]);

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
    _placeTimer?.cancel();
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

  /// Exit: save, then close the app the way each system can.
  Future<void> _exit() async {
    await _flush();
    if (widget.exitApp case final close?) return close();
    if (isDesktop) {
      await ServicesBinding.instance.exitApplication(AppExitType.required);
    } else if (Platform.isIOS) {
      exit(0); // Apple gives apps no other way to close themselves
    } else {
      await SystemNavigator.pop();
    }
  }

  void _openWindow(WindowTool tool) {
    _closePanels();
    _windows.currentState?.open(tool);
  }

  /// The side touched last, for what is put on a page.
  PageSide get _side => (
    content: _content,
    view: _viewport,
    selection: _activeSelection,
    edits: _activeEdits,
    area: _activeRect.size,
    dark: !_onPdf && _document.currentPage.background.value.isDark,
  );

  void _addToPage(PageTool tool) {
    _closePanels();
    switch (tool) {
      case PageTool.time:
        addClock(context, _side, _tools, ClockKind.time);
      case PageTool.date:
        addClock(context, _side, _tools, ClockKind.date);
      case PageTool.day:
        addClock(context, _side, _tools, ClockKind.day);
      case PageTool.note:
        addNote(_side, _tools);
      case PageTool.image:
        insertImage(
          context,
          _side,
          _tools,
          _images,
          widget.pickImage ?? pickImageFromDevice,
        );
    }
  }

  final _stack = GlobalKey();

  /// The middle of the tool tapped last: its panel opens beside or above it.
  Offset _panelAt = Offset.zero;

  void _toolTapped(Tool tool) {
    final button = _buttons[tool]!.currentContext?.findRenderObject();
    if (button is RenderBox) {
      _panelAt = button.localToGlobal(
        button.size.center(Offset.zero),
        ancestor: _stack.currentContext?.findRenderObject(),
      );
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
    // The strip behind the clock and the battery goes on from what is under it.
    final strip = _mode != _Mode.pdf
        ? BoardedColors.board
        : _pdf == null
        ? context.colors.surface
        : context.colors.surfaceDim;
    final screen = Scaffold(
      key: _scaffold,
      backgroundColor: strip,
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ThemeData.estimateBrightnessForColor(strip) == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: screen,
    );
  }

  /// Made anew each time it opens: what can be saved changes with every stroke,
  /// which does not build this screen again.
  Widget _sidePanel({required bool left}) => Builder(
    builder: (_) => ActionsDrawer(
      left: left,
      open: _oldPdfButtons
          ? null
          : OpenRow(place: _openPlace, fileOpen: _pdf != null, onOpen: _open),
      actions: _actions,
      debug: _debugActions,
      settings: _settingsTab,
    ),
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
    if (session == null && _reopening) {
      return ColoredBox(
        key: const ValueKey('reopening'),
        color: context.colors.surfaceDim,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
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
              onDragEnd: _keepPlace,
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
    Widget besideBar(Widget panel) => Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _BesideBar(
          tool: _panelAt,
          bar: Rect.fromLTWH(
            _bar == BarPlace.left
                ? barLeft
                : size.width - barRight - Toolbar.width,
            size.height - _barBottom - Toolbar.width,
            Toolbar.width,
            Toolbar.width,
          ),
          above: _bar == BarPlace.bottom,
          right: panelsRight,
        ),
        child: panel,
      ),
    );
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
                buttons: _buttons,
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
        Positioned.fill(
          child: ToolWindows(
            key: _windows,
            settings: _settings,
            random: widget.random,
          ),
        ),
        // Page background: beside the main bar, in the middle of the screen
        // (it is tall: it scrolls when the screen is short).
        if (_backgroundOpen && boardShown)
          if (_bar == BarPlace.bottom)
            besideBar(_backgroundPanel())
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
            besideBar(
              SingleChildScrollView(
                key: ValueKey('panel-${tool.name}'),
                child: panel,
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
      onEveryPage: _document.useBackgroundOnEveryPage,
    ),
  );
}

/// Puts a panel next to the main bar, level with its [tool], but always whole
/// on the screen: a panel taller than that scrolls.
class _BesideBar extends SingleChildLayoutDelegate {
  const _BesideBar({
    required this.tool,
    required this.bar,
    required this.above,
    required this.right,
  });

  /// The middle of the tapped tool.
  final Offset tool;

  /// The bar's left and right side, or its top when it lies at the bottom.
  final Rect bar;

  /// The bar lies at the bottom, the panel above it; otherwise the panel is on
  /// the bar's [right] or left.
  final bool above, right;

  static const double _gap = 14, _edge = 12;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) =>
      BoxConstraints.loose(
        Size(
          math.max(0, box.maxWidth - 2 * _edge),
          math.max(0, (above ? bar.top - _gap : box.maxHeight - _edge) - _edge),
        ),
      );

  static double _within(double at, double size, double room) =>
      (at - size / 2).clamp(_edge, math.max(_edge, room - _edge - size));

  @override
  Offset getPositionForChild(Size size, Size child) => above
      ? Offset(
          _within(tool.dx, child.width, size.width),
          bar.top - _gap - child.height,
        )
      : Offset(
          right ? bar.right + _gap : bar.left - _gap - child.width,
          _within(tool.dy, child.height, size.height),
        );

  @override
  bool shouldRelayout(_BesideBar old) =>
      old.tool != tool ||
      old.bar != bar ||
      old.above != above ||
      old.right != right;
}
