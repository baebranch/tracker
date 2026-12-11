import 'dart:io';

import 'package:flutter/foundation.dart';

/// Tiny synchronous file logger used to diagnose slow/crashing shutdowns.
/// Writes are synchronous so the lines survive an abrupt process exit.
class QuitLog {
  QuitLog._();

  static File? _file;
  static final Stopwatch _sw = Stopwatch();

  /// Call once at startup with the app data directory.
  static void init(Directory dir) {
    try {
      dir.createSync(recursive: true);
      _file = File('${dir.path}${Platform.pathSeparator}tracker_quit.log');
      // Keep the log from growing forever.
      if (_file!.existsSync() && _file!.lengthSync() > 256 * 1024) {
        _file!.deleteSync();
      }
    } catch (_) {}
  }

  /// Marks time zero for a new quit sequence.
  static void begin(String source) {
    _sw
      ..reset()
      ..start();
    log('==== quit begin (source: $source, pid $pid, '
        '${kReleaseMode ? 'release' : kProfileMode ? 'profile' : 'debug'}) ====');
  }

  static void log(String msg) {
    final line =
        '${DateTime.now().toIso8601String()} [+${_sw.elapsedMilliseconds}ms] $msg\n';
    debugPrint(line.trimRight());
    try {
      _file?.writeAsStringSync(line, mode: FileMode.append, flush: true);
    } catch (_) {}
  }

  /// Runs [fn], logging its start, duration and any error.
  static Future<T?> step<T>(String name, Future<T> Function() fn) async {
    log('$name: start');
    final t = Stopwatch()..start();
    try {
      final r = await fn();
      log('$name: done in ${t.elapsedMilliseconds}ms');
      return r;
    } catch (e, st) {
      log('$name: FAILED after ${t.elapsedMilliseconds}ms: $e\n$st');
      return null;
    }
  }
}
