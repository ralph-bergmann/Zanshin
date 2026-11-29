// SPDX-License-Identifier: MIT

// Flutter's callback typedefs (`package:flutter/foundation.dart`), with the
// same names and shapes, for this package, which has no Flutter. Not exported:
// app files import both libraries, and an export would clash with Flutter's.
// The file is named after its first typedef because `prefer_match_file_name` wants that.

/// A callback with no arguments and no return value.
typedef VoidCallback = void Function();

/// A callback that returns a value of type [T].
typedef ValueGetter<T> = T Function();

/// A callback that takes a value of type [T].
typedef ValueSetter<T> = void Function(T value);

/// An asynchronous callback with no arguments that completes when its work is done.
typedef AsyncCallback = Future<void> Function();

/// An asynchronous callback that completes with a value of type [T].
typedef AsyncValueGetter<T> = Future<T> Function();
