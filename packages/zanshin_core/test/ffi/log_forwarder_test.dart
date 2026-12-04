// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/diagnostics.dart';
import 'package:zanshin_core/src/ffi/log_forwarder.dart';

/// Unit-tests the pure `package:logging` → FFI level mapping (the side that needs
/// no cdylib). The full forward path (`zanshin_log` → Rust `tracing`) is exercised
/// Rust-side in `crates/zanshin-ffi/src/logging.rs`.
void main() {
  group('ffiLogLevel', () {
    test('SEVERE and SHOUT map to error (1)', () {
      expect(ffiLogLevel(Level.SEVERE), 1);
      expect(ffiLogLevel(Level.SHOUT), 1);
    });

    test('WARNING maps to warn (2)', () {
      expect(ffiLogLevel(Level.WARNING), 2);
    });

    test('INFO and CONFIG map to info (3)', () {
      expect(ffiLogLevel(Level.INFO), 3);
      expect(ffiLogLevel(Level.CONFIG), 3);
    });

    test('FINE maps to debug (4)', () {
      expect(ffiLogLevel(Level.FINE), 4);
    });

    test('FINER and FINEST map to trace (5)', () {
      expect(ffiLogLevel(Level.FINER), 5);
      expect(ffiLogLevel(Level.FINEST), 5);
    });

    test('a custom level between named ones buckets by threshold', () {
      // 850 sits between INFO (800) and WARNING (900) → still "info".
      expect(ffiLogLevel(const Level('CUSTOM', 850)), 3);
    });
  });

  test('a record with an interior NUL reaches the log whole, not cut off at the NUL', () {
    initLogForwarding();
    final String dir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
    final Map<String, int> before = _logSizes(dir);
    final int stamp = DateTime.now().microsecondsSinceEpoch;
    forwardLogRecord(LogRecord(Level.WARNING, 'nul-head-$stamp\u0000nul-tail-$stamp', 'zanshin.test'));
    final String logged = [
      for (final String path in _logSizes(dir).keys)
        String.fromCharCodes(File(path).readAsBytesSync().skip(before[path] ?? 0)),
    ].join();
    expect(
      logged.split('\n').where((line) => line.contains('nul-head-$stamp') && line.contains('nul-tail-$stamp')),
      isNotEmpty,
      reason: logged,
    );
  });
}

/// The size of every `zanshin.log*` file of the tracing sink's directory, by path.
Map<String, int> _logSizes(String dir) => {
  for (final FileSystemEntity entity in Directory(dir).listSync())
    if (entity is File && entity.uri.pathSegments.last.startsWith('zanshin.log')) entity.path: entity.lengthSync(),
};
