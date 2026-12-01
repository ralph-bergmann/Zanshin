// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart' show forwardLogRecord;

/// The app zone's handler for an asynchronous error no code caught: a SEVERE record through the logging façade
/// ([forward]), so it reaches the app's log as `FlutterError.onError`'s records do. The façade falls back to
/// `dart:developer` while FFI is not up yet.
void reportUncaughtError(Object error, StackTrace stack, {ValueSetter<LogRecord> forward = forwardLogRecord}) =>
    forward(LogRecord(Level.SEVERE, 'Uncaught zone error', 'zanshin', error, stack));
