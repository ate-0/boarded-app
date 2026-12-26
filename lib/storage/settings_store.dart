import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show protected;
import 'package:path_provider/path_provider.dart';

/// Small app settings kept between sessions (the class list for the name picker).
abstract class SettingsStore {
  Future<Map<String, Object?>> load();

  /// Writes [values] instead of everything kept so far; see [change].
  @protected
  Future<void> save(Map<String, Object?> values);

  Future<void>? _last;

  /// Changes some settings and keeps the others. One change at a time: two
  /// together would each write back what the other had just changed.
  Future<void> change(void Function(Map<String, Object?> values) edit) {
    final before = _last;
    return _last = () async {
      try {
        await before;
      } catch (_) {
        // Whoever made that change was told.
      }
      final values = await load();
      edit(values);
      await save(values);
    }();
  }
}

/// settings.json in the app's data folder, written whole and swapped in.
class FileSettingsStore extends SettingsStore {
  FileSettingsStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> get _file async =>
      File('${(await _directory()).path}/settings.json');

  @override
  Future<Map<String, Object?>> load() async {
    try {
      final file = await _file;
      if (!await file.exists()) return {};
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, Object?> ? json : {};
    } catch (_) {
      return {}; // unreadable settings: start with none
    }
  }

  @override
  Future<void> save(Map<String, Object?> values) async {
    final file = await _file;
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(values), flush: true);
    await tmp.rename(file.path);
  }
}

/// Keeps settings in memory (tests).
class MemorySettingsStore extends SettingsStore {
  MemorySettingsStore([Map<String, Object?>? values]) : values = {...?values};

  Map<String, Object?> values;

  @override
  Future<Map<String, Object?>> load() async => {...values};

  @override
  Future<void> save(Map<String, Object?> values) async =>
      this.values = {...values};
}
