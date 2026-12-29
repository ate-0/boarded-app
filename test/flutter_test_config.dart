import 'dart:async';

import 'package:boarded/board/boarded_logo.dart';

/// Runs before the tests of every file.
Future<void> testExecutable(FutureOr<void> Function() tests) async {
  BoardedLogo.moves = false;
  await tests();
}
