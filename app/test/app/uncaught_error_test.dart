// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/app/uncaught_error.dart';

void main() {
  test('an asynchronous error no code catches reaches the logging façade as a SEVERE record', () async {
    final records = <LogRecord>[];
    final handled = Completer<void>();

    runZonedGuarded(() => unawaited(Future<void>(() => throw StateError('the worker is gone'))), (error, stack) {
      reportUncaughtError(error, stack, forward: records.add);
      handled.complete();
    });
    await handled.future;

    final LogRecord record = records.single;
    expect(record.level, Level.SEVERE);
    expect(record.loggerName, 'zanshin');
    expect(record.error, isA<StateError>());
    expect(record.stackTrace, isNotNull);
  });
}
