// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';

final _log = Logger('zanshin.graph.warning');

/// What a ref popover warns of for a name or a typed revision, its `text`: null when there is nothing to warn of.
typedef GraphPopoverRead<T extends Object> = Future<T?> Function(String text);

/// How many unsigned commits a tag named `text` would make immutable on the change the popover acts on, so
/// `git.sign-on-push` would skip them; null for none.
typedef GraphUnsignedRead = GraphPopoverRead<int>;

/// What a ref popover's warning knows: the answer per text. A text is read once, [delay] after the popover last asked
/// for a new one; an answer for a text no longer asked for is kept but not shown. A failed read is logged and shows no
/// warning. A confirm that comes before the answer reads at once and holds the confirm until it lands ([confirm]), so
/// the warning shows before the ref is set or moved.
class GraphPopoverWarning<T extends Object> extends ChangeNotifier {
  /// A warning that reads [delay] after the last new text.
  GraphPopoverWarning({this.delay = const Duration(milliseconds: 250)});

  /// How long a new text waits before it is read.
  final Duration delay;

  final _answers = <String, T?>{};
  final _reads = <String, Future<T?>>{};
  String? _asked;
  Timer? _timer;
  var _confirming = false;
  var _disposed = false;

  /// What to warn of for [text], through [read]: null while unknown, without [read], or when there is nothing. A text
  /// not read yet is read after [delay]; the answer notifies. Without [read] the popover asks for nothing any more, so
  /// a text that still waits is not read.
  T? answerFor(String text, GraphPopoverRead<T>? read) {
    if (read == null) {
      _asked = null;
      _timer?.cancel();
      return null;
    }
    if (text != _asked) {
      _asked = text;
      _timer?.cancel();
      if (!_answers.containsKey(text)) {
        _timer = Timer(delay, () => unawaited(_read(text, read)));
      }
    }
    return _answers[text];
  }

  /// A confirm of [text]; answers whether [proceed] ran at once. It does without [read] or when [text]'s answer is
  /// known (its warning, if any, already shows). Otherwise it reads now and waits — further confirms meanwhile do
  /// nothing — then runs [proceed] when there is nothing to warn of or the read failed; else the warning shows instead,
  /// and the next confirm proceeds. [proceed] checks that its text is still the popover's.
  bool confirm(String text, GraphPopoverRead<T>? read, VoidCallback proceed) {
    if (_confirming) {
      return false;
    }
    if (read == null || _answers.containsKey(text)) {
      proceed();
      return true;
    }
    _confirming = true;
    _asked = text;
    _timer?.cancel();
    unawaited(_hold(text, read, proceed));
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _hold(String text, GraphPopoverRead<T> read, VoidCallback proceed) async {
    final T? answer = await _read(text, read);
    _confirming = false;
    if (!_disposed && answer == null) {
      proceed();
    }
  }

  /// [text]'s answer, read once at a time; null when the read failed.
  Future<T?> _read(String text, GraphPopoverRead<T> read) => _reads[text] ??= _readOnce(text, read);

  Future<T?> _readOnce(String text, GraphPopoverRead<T> read) async {
    try {
      final T? answer = await read(text);
      if (_disposed) {
        return null;
      }
      _answers[text] = answer;
      if (text == _asked) {
        notifyListeners();
      }
      return answer;
    } on Object catch (error, stack) {
      final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
      _log.warning("the read for a ref popover's warning failed: $reason", error, stack);
      return null;
    } finally {
      unawaited(_reads.remove(text));
    }
  }
}
