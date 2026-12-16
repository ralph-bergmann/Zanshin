// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';

import '../graph/active_graph.dart' show ActiveGraph, GraphMenuSync;
import '../window/app_windows.dart';
import 'push_sheet.dart';
import 'push_sheet_model.dart';
import 'sync_model.dart';

part 'push_window.factory.dart';

/// The Push window's content (Feedback Study 4c): the project window's open Push sheet ([PushSheet]) in a dialog window
/// of its own, not modal, so the graph stays usable beside it.
///
/// - **Which sheet:** the one of the project window's sync in [graph] (the menu bar's binding). The window closes when
///   that sheet leaves (pushed, cancelled), when the binding's sync changes or goes (another project, the project
///   closed), and the sync learns the sheet is gone ([SyncModel.pushSheetClosed]) once.
/// - **Size:** the window's own ([pushWindowSpec]); the sheet fills it.
/// - **Leaving:** the red button and ⌘W ([AppWindows.setCloseHandler]), Esc and Cancel cancel the sheet. While it
///   pushes, Esc and Cancel stop the push instead, and the red button and ⌘W do nothing.
// WHY: Flutter needs a State to own the controller that binds the sync for the content's lifetime.
// ignore: extra_lints/avoid_stateful_widget
class PushWindow extends StatefulWidget {
  /// The window [windowKey] (default [pushWindowKey]) of [windows] over the project window's [graph].
  @assistedInject
  const PushWindow({
    required this.graph,
    required this.windows,
    @assisted String? windowKey,
    @assisted super.key,
  }) : windowKey = windowKey ?? pushWindowKey;

  /// The project window's graph, whose binding holds its sync.
  final ActiveGraph graph;

  /// The app's windows: the close handler, closing this window.
  final AppWindows windows;

  /// This window's key in [windows].
  final String windowKey;

  @override
  State<PushWindow> createState() => _PushWindowState();
}

class _PushWindowState extends State<PushWindow> {
  late final _controller = PushWindowController(
    graph: widget.graph,
    windows: widget.windows,
    windowKey: widget.windowKey,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final PushSheetModel? sheet = _controller.sheet;
      return Semantics(
        identifier: 'push-window',
        container: true,
        child: sheet == null ? const SizedBox.shrink() : PushSheet(model: sheet),
      );
    },
  );
}

/// What the Push window's content does beside showing the sheet: binds the project window's sync and its sheet, closes
/// the window when either leaves, and runs the window's close handler. Notifies when the shown sheet changes.
class PushWindowController extends ChangeNotifier {
  /// Binds the sync in `graph` and registers the close handler of `windowKey` with `windows`.
  PushWindowController({required this._graph, required this._windows, required this._windowKey}) {
    final GraphMenuSync? sync = _graph.value?.sync;
    // WHY a type test: GraphMenuSync lives in features/graph, which must not import features/sync; the binding holds
    // the project's SyncModel itself.
    if (sync is SyncModel) {
      _sync = sync..addListener(_check);
      _sheet = sync.pushSheet?..addListener(_check);
    }
    _graph.addListener(_check);
    _windows.setCloseHandler(_windowKey, () async {
      // Closing the window must not stop a push: only Stop and Esc do.
      if (_sheet?.phase != PushSheetPhase.pushing) {
        _sheet?.cancel();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  final ActiveGraph _graph;
  final AppWindows _windows;
  final String _windowKey;

  SyncModel? _sync;
  PushSheetModel? _sheet;

  /// Whether the window was told to close and the sync to drop the sheet.
  var _released = false;

  /// The sheet the window shows; null once it left.
  PushSheetModel? get sheet => _released ? null : _sheet;

  @override
  void dispose() {
    _graph.removeListener(_check);
    _windows.setCloseHandler(_windowKey, null);
    _released = true;
    _unbindSheet();
    super.dispose();
  }

  /// Closes the window once its sheet left, or the project window's sync changed or went.
  void _check() {
    if (_released) {
      return;
    }
    final PushSheetModel? sheet = _sheet;
    if (sheet == null ||
        sheet.closing ||
        !identical(_sync?.pushSheet, sheet) ||
        !identical(_graph.value?.sync, _sync)) {
      _release();
    }
  }

  /// Closes the window and tells the sync its sheet is gone; once. The sync disposes the sheet, so that waits for a
  /// microtask: the sheet may be notifying right now (its push finished), and a notifier must not be disposed then.
  void _release() {
    _released = true;
    _windows.close(_windowKey);
    notifyListeners();
    scheduleMicrotask(_unbindSheet);
  }

  void _unbindSheet() {
    _sheet?.removeListener(_check);
    _sync?.removeListener(_check);
    final SyncModel? sync = _sync;
    _sheet = null;
    _sync = null;
    sync?.pushSheetClosed();
  }
}
