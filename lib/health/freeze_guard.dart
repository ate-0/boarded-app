import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'health_log.dart';

/// Starts Boarded again when it has stopped answering: the app says it is
/// alive with [beat]; when that stops while it is on screen, it is closed and
/// opened again.
///
/// Not when it froze within its first minute: it would freeze again and again.
/// Nothing here may need Flutter, so a test can freeze a real program.
abstract class FreezeGuard {
  /// The app is alive.
  void beat();

  /// Whether the app is on screen: away from it, the system may pause it.
  void onScreen(bool shown);

  /// The app itself saw that its drawing has stopped: start again now.
  void restart(String why);

  void stop();

  /// How often it looks, and how often in a row it may find no beat.
  static const Duration look = Duration(seconds: 5);
  static const int most = 4;
  static const Duration tooYoung = Duration(minutes: 1);
}

/// On computers: a second isolate watches, as the app's own cannot when frozen.
class ComputerFreezeGuard implements FreezeGuard {
  ComputerFreezeGuard._(this._isolate, this._watcher);

  final Isolate _isolate;
  final SendPort _watcher;

  static Future<ComputerFreezeGuard> start(
    File log, {
    Duration look = FreezeGuard.look,
    Duration tooYoung = FreezeGuard.tooYoung,
    List<String> arguments = const [],
  }) async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(_watch, (
      ready.sendPort,
      log.path,
      look,
      tooYoung,
      arguments,
    ), debugName: 'freeze guard');
    return ComputerFreezeGuard._(isolate, await ready.first as SendPort);
  }

  @override
  void beat() => _watcher.send(null);

  @override
  void onScreen(bool shown) => _watcher.send(shown);

  @override
  void restart(String why) => _watcher.send(why);

  @override
  void stop() => _isolate.kill(priority: Isolate.immediate);
}

Future<void> _watch(
  (SendPort, String, Duration, Duration, List<String>) args,
) async {
  final (ready, log, look, tooYoung, arguments) = args;
  final age = Stopwatch()..start();
  var missed = 0, shown = true, grown = false;

  Future<void> restart(String why) async {
    if (!grown) return;
    final (program, options) = restartCommand(
      Platform.operatingSystem,
      pid,
      Platform.resolvedExecutable,
      arguments,
    );
    try {
      await Process.start(program, options, mode: ProcessStartMode.detached);
    } catch (_) {
      return; // better frozen than closed for good
    }
    HealthLog.append(File(log), 'FROZE', why);
    Process.killPid(pid, ProcessSignal.sigkill);
  }

  final inbox = ReceivePort();
  ready.send(inbox.sendPort);
  inbox.listen((message) {
    missed = 0;
    grown = age.elapsed >= tooYoung;
    if (message is bool) shown = message;
    if (message is String) restart(message);
  });
  while (true) {
    // Counts looks, not time: a computer that slept has not missed any.
    await Future<void>.delayed(look);
    if (shown && ++missed >= FreezeGuard.most) {
      missed = 0;
      await restart('no sign of life');
    }
  }
}

/// What starts [exe] again once process [pid] is gone (Boarded runs only once
/// at a time, so a second one must not start before).
(String, List<String>) restartCommand(
  String system,
  int pid,
  String exe, [
  List<String> arguments = const [],
]) {
  if (system == 'windows') {
    String quoted(String s) => "'${s.replaceAll("'", "''")}'";
    return (
      'powershell.exe',
      [
        '-NoProfile',
        '-WindowStyle',
        'Hidden',
        '-Command',
        'Wait-Process -Id $pid -Timeout 10 -ErrorAction SilentlyContinue; '
            'Start-Process -FilePath ${quoted(exe)}',
      ],
    );
  }
  // At most 10 s: a dead process nobody cleaned up still counts as there.
  const wait =
      r'p=$1; shift; i=0; '
      r'while [ $i -lt 50 ] && kill -0 "$p" 2>/dev/null; '
      r'do sleep 0.2; i=$((i+1)); done; ';
  final bundle = exe.indexOf('.app/Contents/MacOS/');
  return (
    '/bin/sh',
    [
      '-c',
      '$wait exec "\$@"',
      'boarded',
      '$pid',
      if (system == 'macos' && bundle >= 0) ...[
        '/usr/bin/open',
        exe.substring(0, bundle + 4),
      ] else ...[
        exe,
        ...arguments,
      ],
    ],
  );
}
