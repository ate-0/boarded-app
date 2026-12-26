import 'dart:io';

import 'package:boarded/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings changed at the same moment are all kept', () async {
    final dir = Directory.systemTemp.createTempSync('settings');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = FileSettingsStore(directory: () async => dir);
    await Future.wait([
      store.change((v) => v['barPlace'] = 'right'),
      store.change((v) => v['names'] = ['Sara', 'Omar']),
      store.change((v) => v['fileNames'] = true),
    ]);
    expect(await store.load(), {
      'barPlace': 'right',
      'names': ['Sara', 'Omar'],
      'fileNames': true,
    });
  });

  test('a change that fails does not stop the next one', () async {
    final store = MemorySettingsStore({'kept': 1});
    final bad = store.change((v) => throw StateError('no'));
    final good = store.change((v) => v['fileNames'] = true);
    await expectLater(bad, throwsStateError);
    await good;
    expect(store.values, {'kept': 1, 'fileNames': true});
  });
}
