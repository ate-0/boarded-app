import 'dart:async';
import 'dart:collection';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../document/document_source.dart';
import '../storage/settings_store.dart';

/// A PDF or PowerPoint the picker can show.
@immutable
class PdfEntry {
  const PdfEntry(this.path);

  final String path;

  /// PDF, slides, or an old PowerPoint (by the file's extension).
  DocumentKind? get kind => documentKindOf(path);

  String get name {
    final slash = path.replaceAll('\\', '/').lastIndexOf('/');
    return path.substring(slash + 1);
  }

  @override
  bool operator ==(Object other) => other is PdfEntry && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// Where the PDF picker finds PDFs: recently opened ones, the ones on the device,
/// and any file the user chooses.
abstract class PdfLibrary {
  /// Recently opened, newest first (only files that still exist).
  Future<List<PdfEntry>> recent();

  /// Puts [path] first in the recent list.
  Future<void> remember(String path);

  /// Searches the whole device again: the files on it, newest first, each list
  /// more complete than the one before (the first is the last search's).
  Stream<List<PdfEntry>> scan();

  /// Where to open [path] from: a copy, when Android would close the app as its
  /// USB stick or SD card is pulled out.
  Future<String> readable(String path);

  /// Opens a file dialog; returns a path that stays readable, or null.
  Future<String?> pickFile();

  /// Android needs "All files access" before it shows every PDF.
  Future<bool> needsAccess();
  Future<void> askForAccess();
}

/// The real one: the app's settings, the device's folders, the system file dialog.
class DevicePdfLibrary implements PdfLibrary {
  DevicePdfLibrary(this._settings);

  final SettingsStore _settings;
  static const _storage = MethodChannel('boarded/storage');
  static const _key = 'recentPdfs';

  @override
  Future<List<PdfEntry>> recent() async {
    final saved = (await _settings.load())[_key];
    final paths = saved is List ? saved.whereType<String>() : const <String>[];
    return [
      for (final p in paths)
        // Windows: written as the search writes it, or a file would show twice.
        if (File(p).existsSync())
          PdfEntry(Platform.isWindows ? p.replaceAll('/', r'\') : p),
    ];
  }

  @override
  Future<void> remember(String path) async {
    final values = await _settings.load();
    final old = values[_key];
    values[_key] = [
      path,
      ...(old is List ? old.whereType<String>() : const <String>[])
          .where((p) => p != path)
          .take(19),
    ];
    await _settings.save(values);
  }

  Future<Directory> _library() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/pdfs');

  /// What the searches so far found, with the files' dates.
  Map<String, DateTime> _known = {};

  @override
  Stream<List<PdfEntry>> scan() async* {
    if (_known.isNotEmpty) yield newestFirst(_known);
    final roots = await _roots(), found = <String, DateTime>{};
    final port = ReceivePort();
    final search = await Isolate.spawn(_search, (
      port.sendPort,
      roots,
    ), onExit: port.sendPort);
    try {
      await for (final batch in port) {
        if (batch is! Map<String, DateTime>) break; // null: the search ended
        found.addAll(batch);
        _known.addAll(batch);
        yield newestFirst(_known);
      }
      _known = found; // without the files deleted since the last search
      yield newestFirst(_known);
    } finally {
      port.close();
      search.kill();
    }
  }

  /// The background search: sends what it found a few times a second.
  static void _search((SendPort, List<String>) job) {
    final (port, roots) = job;
    var batch = <String, DateTime>{};
    final since = Stopwatch()..start();
    for (final folder in findPdfs(roots)) {
      batch.addAll(folder);
      if (batch.isNotEmpty && since.elapsedMilliseconds > 300) {
        port.send(batch);
        batch = {};
        since.reset();
      }
    }
    port.send(batch);
  }

  /// Where to search. On computers the usual folders come first, then the rest
  /// of the home folder (Macs let the app read only the usual ones). USB sticks
  /// and SD cards come last (iPhones and iPads do not let apps search them).
  Future<List<String>> _roots() async {
    final roots = <String>[(await _library()).path];
    if (Platform.isAndroid) {
      if (!await needsAccess()) {
        roots
          ..add('/storage/emulated/0')
          ..addAll(await _androidDrives());
      }
    } else if (Platform.isIOS) {
      roots.add((await getApplicationDocumentsDirectory()).path);
    } else {
      final home =
          Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
      if (home != null) {
        for (final folder in ['Documents', 'Downloads', 'Desktop']) {
          roots.add('$home${Platform.pathSeparator}$folder');
        }
        roots.add(home);
      }
      if (Platform.isWindows) roots.addAll(_windowsDrives());
      if (Platform.isLinux) roots.addAll(['/media', '/run/media']);
      // shortcut: network folders lie there too, tell them apart if it gets slow
      if (Platform.isMacOS) roots.add('/Volumes');
    }
    return roots;
  }

  /// The SD cards and USB sticks in the device now.
  Future<List<String>> _androidDrives() async {
    try {
      return await _storage.invokeListMethod<String>('drives') ?? const [];
    } on PlatformException catch (e) {
      debugPrint('Boarded: no list of USB sticks and SD cards ($e).');
      return const []; // the device's own files still show and open
    }
  }

  /// The disks, sticks and cards beside the system's disk, whose home folder is
  /// searched. No network drives: a school's can be huge.
  static List<String> _windowsDrives() => using((arena) {
    final typeOf = DynamicLibrary.open('kernel32.dll')
        .lookupFunction<
          Uint32 Function(Pointer<Utf16>),
          int Function(Pointer<Utf16>)
        >('GetDriveTypeW');
    const removable = 2, fixed = 3;
    final system = Platform.environment['SystemDrive']?.toUpperCase() ?? 'C:';
    return [
      for (var c = 0x41; c <= 0x5A; c++)
        if ('${String.fromCharCode(c)}:' case final drive
            when drive != system &&
                const [
                  removable,
                  fixed,
                ].contains(typeOf('$drive\\'.toNativeUtf16(allocator: arena))))
          '$drive\\',
    ];
  });

  @override
  Future<String> readable(String path) async {
    if (!Platform.isAndroid) return path;
    final drives = await _androidDrives();
    if (!drives.any((d) => path.startsWith('$d/'))) return path;
    return copyInto(
      Directory('${(await getTemporaryDirectory()).path}/from-drive'),
      path,
    );
  }

  @override
  Future<String?> pickFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF and PowerPoint',
          extensions: documentExtensions,
          mimeTypes: [
            'application/pdf',
            'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'application/vnd.openxmlformats-officedocument.presentationml.slideshow',
            'application/vnd.openxmlformats-officedocument.presentationml.template',
            'application/vnd.ms-powerpoint.presentation.macroEnabled.12',
            'application/vnd.ms-powerpoint',
          ],
          uniformTypeIdentifiers: [
            'com.adobe.pdf',
            'org.openxmlformats.presentationml.presentation',
            'org.openxmlformats.presentationml.slideshow',
            'org.openxmlformats.presentationml.template',
            'com.microsoft.powerpoint.ppt',
          ],
        ),
      ],
    );
    if (file == null) return null;
    if (!Platform.isAndroid && !Platform.isIOS) return file.path;
    // Phones and tablets hand over a temporary copy: keep our own.
    final folder = await _library();
    await folder.create(recursive: true);
    var target = File('${folder.path}/${file.name}');
    final bytes = await file.readAsBytes();
    var n = 1;
    final dot = file.name.lastIndexOf('.');
    final base = dot > 0 ? file.name.substring(0, dot) : file.name;
    final ending = dot > 0 ? file.name.substring(dot) : '';
    while (target.existsSync() && target.lengthSync() != bytes.length) {
      target = File('${folder.path}/$base (${n++})$ending');
    }
    if (!target.existsSync()) await target.writeAsBytes(bytes, flush: true);
    return target.path;
  }

  @override
  Future<bool> needsAccess() async {
    if (!Platform.isAndroid) return false;
    try {
      return !(await _storage.invokeMethod<bool>('hasAllFiles') ?? false);
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> askForAccess() async {
    if (Platform.isAndroid) await _storage.invokeMethod<void>('askAllFiles');
  }
}

/// [files] (path to date), the newest first.
List<PdfEntry> newestFirst(Map<String, DateTime> files) => [
  for (final file
      in files.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
    PdfEntry(file.key),
];

/// The PDFs and PowerPoints under [roots] with their dates, one map for each
/// folder looked in, the folders nearest a root first. Not in hidden folders or
/// where other apps keep their own data.
Iterable<Map<String, DateTime>> findPdfs(List<String> roots) sync* {
  final folders = Queue.of([for (final root in roots) Directory(root)]);
  final seen = {...roots};
  while (folders.isNotEmpty) {
    final folder = folders.removeFirst();
    final found = <String, DateTime>{};
    try {
      for (final e in folder.listSync(followLinks: false)) {
        final name = PdfEntry(e.path).name;
        if (name.startsWith('.')) continue;
        if (e is Directory) {
          if (!_appData(name, inside: folder) && seen.add(e.path)) {
            folders.add(e);
          }
        } else if (e is File && documentKindOf(name) != null) {
          found[e.path] = e.statSync().modified;
        }
      }
    } on FileSystemException {
      // Not allowed, or gone meanwhile: the rest of it is left out.
    }
    yield found;
  }
}

/// Copies the file at [path] into [folder], instead of what was in it (a file
/// still open from there stays readable). Returns the copy's path.
Future<String> copyInto(Directory folder, String path) async {
  if (folder.existsSync()) await folder.delete(recursive: true);
  await folder.create(recursive: true);
  return (await File(path).copy('${folder.path}/${PdfEntry(path).name}')).path;
}

/// Folders of the apps' own files: Android/data and Android/obb (WhatsApp and
/// others keep the user's files in Android/media), Windows' AppData. And the
/// deleted files Windows keeps on every disk and stick.
bool _appData(String name, {required Directory inside}) =>
    name.toUpperCase() == r'$RECYCLE.BIN' ||
    ((name == 'data' || name == 'obb') &&
        inside.path.endsWith('${Platform.pathSeparator}Android')) ||
    (Platform.isWindows && name == 'AppData');

/// A library for tests: fixed entries, no device access.
class MemoryPdfLibrary implements PdfLibrary {
  MemoryPdfLibrary({
    this.onDevice = const [],
    this.picked,
    this.copies = const {},
  });

  List<String> onDevice;

  /// What [readable] gives for a file on a stick.
  Map<String, String> copies;
  final List<String> recentPaths = [];
  String? picked;

  @override
  Future<List<PdfEntry>> recent() async => [
    for (final p in recentPaths) PdfEntry(p),
  ];

  @override
  Future<void> remember(String path) async => recentPaths
    ..remove(path)
    ..insert(0, path);

  @override
  Stream<List<PdfEntry>> scan() =>
      Stream.value([for (final p in onDevice) PdfEntry(p)]);

  @override
  Future<String> readable(String path) async => copies[path] ?? path;

  @override
  Future<String?> pickFile() async => picked;

  @override
  Future<bool> needsAccess() async => false;

  @override
  Future<void> askForAccess() async {}
}
