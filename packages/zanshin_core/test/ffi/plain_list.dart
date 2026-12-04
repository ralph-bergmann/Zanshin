// SPDX-License-Identifier: MIT

import 'package:test/test.dart';

/// Matches a non-empty list that a decoder copied into Dart memory, read-only.
///
/// A lazy FlatBuffers view (`_Fb…List`) keeps the decoded buffer alive and
/// re-reads it on every access; writing one of its elements throws a
/// [StateError]. A `List.unmodifiable` copy throws an [UnsupportedError]
/// instead, so the write check also sees through a wrapper such as
/// `WarnedList`.
final Matcher isPlainList = allOf(
  isA<List<Object?>>().having((l) => l.runtimeType.toString(), 'runtimeType', isNot(startsWith('_Fb'))),
  isA<List<Object?>>().having(
    (l) =>
        () => l[0] = l[0],
    'an element write',
    throwsUnsupportedError,
  ),
);
