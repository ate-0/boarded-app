import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app_version.dart';
import 'freeze_guard.dart';
import 'health_log.dart';

/// What only Android can tell: the device, how the last runs ended, the
/// system log, and the "safe graphics" switch. Everywhere else every answer
/// is empty.
class HealthNative {
  const HealthNative();

  static const _channel = MethodChannel('boarded/health');

  /// Asks Android; null when it cannot answer within [wait] (the app must
  /// never hang waiting for its own black box).
  Future<T?> _call<T>(
    String method, [
    Object? args,
    Duration wait = const Duration(seconds: 3),
  ]) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, args).timeout(wait);
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, String>> device() async {
    final m = await _call<Map>('device');
    return {for (final e in (m ?? const {}).entries) '${e.key}': '${e.value}'};
  }

  Future<List<AppExit>> exits() async {
    final list = await _call<List>('exits');
    return [for (final m in list ?? const []) ?AppExit.fromMap(m)];
  }

  Future<String> systemLog() async =>
      await _call<String>('systemLog', null, const Duration(seconds: 10)) ?? '';

  /// Whether the app draws with the older, simpler graphics engine.
  Future<bool?> safeGraphics() => _call<bool>('getSafeGraphics');

  /// Takes effect the next time the app opens.
  Future<void> setSafeGraphics(bool on) => _call<void>('setSafeGraphics', on);

  bool get canSwitchGraphics => !kIsWeb && Platform.isAndroid;

  /// What starts the app again after a freeze; null where the system does not
  /// let an app do that (iPhone, iPad). [log]: where it writes that it did.
  Future<FreezeGuard?> guard(File log) async {
    // A paused debugger looks like a freeze.
    if (kIsWeb || kDebugMode || Platform.isIOS) return null;
    if (!Platform.isAndroid) return ComputerFreezeGuard.start(log);
    await _call<void>('guard', {
      'log': log.path,
      'look': FreezeGuard.look.inMilliseconds,
      'most': FreezeGuard.most,
      'tooYoung': FreezeGuard.tooYoung.inMilliseconds,
    });
    return const _AndroidFreezeGuard();
  }
}

/// Android's is a thread beside the app's (FreezeGuard.kt), which knows by
/// itself when the app is on screen.
class _AndroidFreezeGuard implements FreezeGuard {
  const _AndroidFreezeGuard();

  static void _tell(String method, [Object? args]) =>
      const HealthNative()._call<void>(method, args);

  @override
  void beat() => _tell('beat');

  @override
  void onScreen(bool shown) {}

  @override
  void restart(String why) => _tell('restart', why);

  @override
  void stop() => _tell('stopGuard');
}

/// Watches the running app and keeps a [HealthLog]: every [beat] a line with
/// the memory, the frames drawn and the touches; errors; what is on screen.
class Health {
  Health(
    this.log, {
    this.native = const HealthNative(),
    this.beat = const Duration(seconds: 5),
  });

  final HealthLog log;
  final HealthNative native;
  final Duration beat;

  /// What went wrong last time (known once [start] has finished).
  LastSession last = LastSession.read(null, const []);

  Map<String, String> _device = const {};
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  FreezeGuard? _guard;
  int _frames = 0, _touches = 0, _stalled = 0;
  Duration _worstBuild = Duration.zero, _worstRaster = Duration.zero;

  /// The app's data folder; null when there is none (tests).
  static Future<Health?> open() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return Health(HealthLog(Directory('${dir.path}/health')));
    } catch (_) {
      return null;
    }
  }

  /// Starts the session: reads how the last one ended, writes the header,
  /// catches errors and starts the heartbeat.
  Future<void> start() async {
    _device = await native.device();
    final previous = log.start([
      'pid $pid',
      'Boarded $appVersion on ${_platform()}',
      'graphics ${ui.ImageFilter.isShaderFilterSupported ? 'impeller' : 'skia'}',
      for (final e in _device.entries) '${e.key} ${e.value}',
    ]);
    last = LastSession.read(previous, await native.exits());
    _catchErrors();
    SchedulerBinding.instance.addTimingsCallback(_timings);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        log.write('EVENT', 'app ${s.name}');
        _guard?.onScreen(s == AppLifecycleState.resumed);
      },
    );
    _timer = Timer.periodic(beat, (_) => tick());
    try {
      _guard = await native.guard(log.current);
    } catch (e) {
      log.write('EVENT', 'no freeze guard: $e');
    }
  }

  static String _platform() => kIsWeb
      ? 'web'
      : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

  FlutterExceptionHandler? _oldFlutterError;
  ui.ErrorCallback? _oldPlatformError;

  void _catchErrors() {
    final flutter = _oldFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      log.error(details.exceptionAsString(), details.stack);
      flutter?.call(details);
    };
    final platform = _oldPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      log.error('$error', stack);
      return platform?.call(error, stack) ?? false;
    };
  }

  void _timings(List<ui.FrameTiming> timings) {
    _frames += timings.length;
    for (final t in timings) {
      if (t.buildDuration > _worstBuild) _worstBuild = t.buildDuration;
      if (t.rasterDuration > _worstRaster) _worstRaster = t.rasterDuration;
    }
  }

  void _pointer(PointerEvent e) {
    if (e is PointerDownEvent) _touches++;
  }

  /// Something worth knowing happened (a mode, a file opened...).
  void event(String what) => log.write('EVENT', what);

  /// One heartbeat line. When the screen was touched but drew nothing for two
  /// beats in a row, one frame is asked for (perhaps there was nothing to
  /// draw); when that does not come either, the drawing has stopped: a STALL
  /// line, and the app is started again.
  @visibleForTesting
  void tick() {
    String mb(int bytes) => (bytes / (1 << 20)).toStringAsFixed(0);
    final images = PaintingBinding.instance.imageCache;
    log.write(
      'BEAT',
      'mem ${mb(ProcessInfo.currentRss)} MB (top ${mb(ProcessInfo.maxRss)}) '
          'pictures ${mb(images.currentSizeBytes)} MB '
          'frames $_frames (slowest build ${_worstBuild.inMilliseconds} ms, '
          'draw ${_worstRaster.inMilliseconds} ms) touches $_touches',
    );
    _guard?.beat();
    _stalled = _frames == 0 && (_touches > 0 || _stalled >= 2)
        ? _stalled + 1
        : 0;
    final shown =
        SchedulerBinding.instance.lifecycleState != AppLifecycleState.paused &&
        SchedulerBinding.instance.lifecycleState != AppLifecycleState.hidden;
    if (!shown) _stalled = 0; // nothing is drawn off screen
    if (_stalled == 2) SchedulerBinding.instance.scheduleForcedFrame();
    if (_stalled == 3) {
      final what =
          'touched, but nothing drawn for ${beat.inSeconds * 3} seconds';
      log.write('STALL', what);
      _guard?.restart(what);
    }
    _frames = _touches = 0;
    _worstBuild = _worstRaster = Duration.zero;
  }

  /// The text to send: device, what went wrong, both sessions' logs and the
  /// system log.
  Future<String> report() async {
    final b = StringBuffer()
      ..writeln('Boarded crash report')
      ..writeln('Made ${clock.now()}')
      ..writeln('Boarded $appVersion on ${_platform()}');
    for (final e in _device.entries) {
      b.writeln('${e.key}: ${e.value}');
    }
    b
      ..writeln()
      ..writeln('== Last time ==');
    if (last.troubled) {
      last.problems.forEach(b.writeln);
    } else {
      b.writeln('Nothing went wrong that the app noticed.');
    }
    final exit = last.exit;
    if (exit != null) {
      b.writeln(
        'Android: ${exit.reason} at ${exit.time} ${exit.description}'.trim(),
      );
      if (exit.trace.isNotEmpty) {
        b
          ..writeln()
          ..writeln('== What the app was doing (Android) ==')
          ..writeln(exit.trace);
      }
    }
    String tail(String text, int lines) {
      final all = text.trimRight().split('\n');
      return all.length <= lines
          ? all.join('\n')
          : '[${all.length - lines} older lines left out]\n'
                '${all.skip(all.length - lines).join('\n')}';
    }

    String previous = '';
    try {
      if (log.previous.existsSync()) previous = log.previous.readAsStringSync();
    } catch (_) {}
    b
      ..writeln()
      ..writeln('== Last session ==')
      ..writeln(previous.isEmpty ? '(none)' : tail(previous, 500))
      ..writeln()
      ..writeln('== This session ==')
      ..writeln(tail(log.read(), 200));
    final system = await native.systemLog();
    if (system.isNotEmpty) {
      b
        ..writeln()
        ..writeln('== System log ==')
        ..writeln(tail(system, 400));
    }
    return b.toString();
  }

  void dispose() {
    FlutterError.onError = _oldFlutterError;
    PlatformDispatcher.instance.onError = _oldPlatformError;
    _timer?.cancel();
    _guard?.stop();
    _lifecycle?.dispose();
    SchedulerBinding.instance.removeTimingsCallback(_timings);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
    log.close();
  }
}
