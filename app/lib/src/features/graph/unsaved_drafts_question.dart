// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../window/app_windows.dart';
import 'graph_inspector.dart' show InspectorViewModel;

/// The question before the open project is closed, switched or quit while the inspector keeps unsaved drafts.
///
/// It is a close guard of the project window. Discard only lets the leaving go on: the drafts go with the project, so a
/// Cancel in a later question of the same leaving still finds them in the inspector. It comes before the leave sheet on
/// a quit too, because that sheet goes away by itself when its push or fetch ends. Once the last unsaved draft went
/// while it shows (a running Save ended, the change was abandoned), it goes too and the leaving goes on.
class UnsavedDraftsQuestion extends ChangeNotifier {
  /// Asks over the drafts of [_inspector] until [dispose].
  UnsavedDraftsQuestion(this._inspector, this._windows) {
    _removeGuard = _windows.addCloseGuard(_guard, window: mainWindowKey, beforeLeaveGuards: true);
    _inspector.unsavedDrafts.addListener(_draftsChanged);
  }

  /// The overlay that shows the question.
  final portal = OverlayPortalController();

  final InspectorViewModel _inspector;
  final AppWindows _windows;
  late final VoidCallback _removeGuard;

  // What the leaving waits for while the question shows.
  Completer<bool>? _asking;
  var _count = 0;
  var _discard = false;
  var _closing = false;
  var _disposed = false;

  /// How many drafts it asks about: as many as there were when it opened.
  int get count => _count;

  /// Whether it is answered and leaving.
  bool get closing => _closing;

  /// Answers the question; the leaving goes on ([discard]) or ends once the sheet has [closed].
  void answer({required bool discard}) {
    _discard = discard;
    _closing = true;
    notifyListeners();
  }

  /// The sheet has left.
  void closed() {
    portal.hide();
    _complete(discard: _discard);
  }

  /// Stops asking. The project is gone, so a leaving that still waits goes on.
  @override
  void dispose() {
    _disposed = true;
    _removeGuard();
    _inspector.unsavedDrafts.removeListener(_draftsChanged);
    _complete(discard: true);
    super.dispose();
  }

  Future<bool> _guard() async {
    final Completer<bool>? asking = _asking;
    final int count = _inspector.unsavedDraftCount;
    // A leaving holds the guards it started with: it can still reach this one after the project closed.
    if (_disposed || (asking == null && count == 0)) {
      return true;
    }
    _windows.raise(mainWindowKey);
    if (asking != null) {
      return asking.future;
    }
    final Completer<bool> opened = _asking = Completer<bool>();
    _count = count;
    _closing = false;
    portal.show();
    return opened.future;
  }

  // After the build: the inspector drops a stale draft while its fields build, when the sheet cannot be rebuilt.
  void _draftsChanged() => scheduleMicrotask(() {
    if (_asking != null && !_closing && !_inspector.unsavedDrafts.value) {
      answer(discard: true);
    }
  });

  void _complete({required bool discard}) {
    _asking?.complete(discard);
    _asking = null;
  }
}
