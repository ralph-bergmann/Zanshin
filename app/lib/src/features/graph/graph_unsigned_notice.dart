// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';

final _log = Logger('zanshin.graph.unsigned');

/// The unsigned commits a tag named `name` would make immutable (Story 11.30), on the change the sheet acts on.
typedef GraphUnsignedRead = Future<List<UnsignedCommit>> Function(String name);

/// What the tag sheets' notice knows (Story 11.30): per tag name, how many unsigned commits setting it would make
/// immutable, so `git.sign-on-push` would skip them. A name is read once, [delay] after the sheet last asked for a new
/// one; a result for a name no longer asked for is kept but not shown. A failed read is logged and shows no notice.
/// A confirm that comes before the answer reads at once and holds the confirm until it lands ([confirm]), so the
/// notice always shows before the tag is set.
class GraphUnsignedNotice extends ChangeNotifier {
  /// A notice that reads [delay] after the last new name.
  GraphUnsignedNotice({this.delay = const Duration(milliseconds: 250)});

  /// How long a new name waits before it is read.
  final Duration delay;

  final _counts = <String, int>{};
  final _reads = <String, Future<int?>>{};
  String? _asked;
  Timer? _timer;
  var _confirming = false;
  var _disposed = false;

  /// The number of unsigned commits tag [name] would make immutable through [read]: null while unknown, without
  /// [read], or when there are none. A name not read yet is read after [delay]; the answer notifies.
  int? countFor(String name, GraphUnsignedRead? read) {
    if (read == null) {
      return null;
    }
    if (_counts[name] case final int count) {
      return count == 0 ? null : count;
    }
    if (name != _asked) {
      _asked = name;
      _timer?.cancel();
      _timer = Timer(delay, () => unawaited(_read(name, read)));
    }
    return null;
  }

  /// A confirm of tag [name]; answers whether [proceed] ran at once. It does without [read] or when [name]'s count is
  /// known (its notice, if any, already shows). Otherwise it reads now and waits — further confirms meanwhile do
  /// nothing — then runs [proceed] when there is nothing to warn about or the read failed; with commits the notice
  /// shows instead, and the next confirm proceeds. [proceed] checks that its name is still the sheet's.
  bool confirm(String name, GraphUnsignedRead? read, VoidCallback proceed) {
    if (_confirming) {
      return false;
    }
    if (read == null || _counts.containsKey(name)) {
      proceed();
      return true;
    }
    _confirming = true;
    _asked = name;
    _timer?.cancel();
    unawaited(_hold(name, read, proceed));
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _hold(String name, GraphUnsignedRead read, VoidCallback proceed) async {
    final int? count = await _read(name, read);
    _confirming = false;
    if (!_disposed && (count ?? 0) == 0) {
      proceed();
    }
  }

  /// [name]'s count, read once at a time; null when the read failed.
  Future<int?> _read(String name, GraphUnsignedRead read) => _reads[name] ??= _readOnce(name, read);

  Future<int?> _readOnce(String name, GraphUnsignedRead read) async {
    try {
      final List<UnsignedCommit> commits = await read(name);
      if (_disposed) {
        return null;
      }
      _counts[name] = commits.length;
      if (name == _asked) {
        notifyListeners();
      }
      return commits.length;
    } on Object catch (error, stack) {
      final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
      _log.warning('the unsigned-commits read for a tag failed: $reason', error, stack);
      return null;
    } finally {
      unawaited(_reads.remove(name));
    }
  }
}
