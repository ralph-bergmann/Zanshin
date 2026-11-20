// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_shell/zanshin_shell.dart';

final _log = Logger('zanshin.window');

/// Builds its window root with the window's chrome report: full screen and the standard window buttons' block, as
/// `zanshin_shell` measures them for this widget's Flutter view (Story 11.4).
///
/// The report is null until the shell answered, off macOS and when the watch failed; the token layer then takes the
/// DS reference geometry. On macOS it listens to the shell's changes for its view first, then watches the view, and
/// rebuilds only for a changed report; leaving the tree cancels the subscription and unwatches the view, and a late
/// answer is dropped. One builder per window root: 11.12's per-window roots reuse it.
// WHY: the watch follows the widget's Flutter view, and only a State sees that dependency change
// (didChangeDependencies).
// ignore: inject_lints/avoid_stateful_widget
class WindowChromeBuilder extends StatefulWidget {
  /// Hands the window's chrome report to [builder].
  const WindowChromeBuilder({required this.builder, super.key});

  /// Builds the window root from the report, null while there is none.
  final Widget Function(BuildContext context, WindowChrome? chrome) builder;

  @override
  State<WindowChromeBuilder> createState() => _WindowChromeBuilderState();
}

class _WindowChromeBuilderState extends State<WindowChromeBuilder> {
  final _watch = _WindowChromeWatch();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watch.follow(View.of(context).viewId);
  }

  @override
  void dispose() {
    _watch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _watch, builder: (context, _) => widget.builder(context, _watch.chrome));
}

/// Watches one Flutter view's chrome report through the shell; notifies when the report changes.
class _WindowChromeWatch extends ChangeNotifier {
  static bool get _onMacOS => !kIsWeb && Platform.isMacOS;

  /// The view's report, null while there is none.
  WindowChrome? chrome;

  int? _viewId;
  StreamSubscription<WindowChromeChange>? _changes;

  // Stands in for the State's `mounted`: the shell may answer after the builder left the tree.
  var _disposed = false;

  /// Follows [viewId] instead of the current view, unless it is the current one. Does not notify: the builder
  /// rebuilds after its dependencies change anyway.
  void follow(int viewId) {
    if (viewId == _viewId) {
      return;
    }
    _stop();
    _viewId = viewId;
    chrome = null;
    if (!_onMacOS) {
      return;
    }
    _changes = ZanshinShell.onWindowChromeChanged
        .where((change) => change.viewId == viewId)
        .listen((change) => _apply(viewId, change.chrome));
    unawaited(
      ZanshinShell.watchWindowChrome(viewId).then(
        (chrome) => _apply(viewId, chrome),
        onError: (Object error, StackTrace stackTrace) {
          _log.warning('The chrome of window view $viewId could not be watched', error, stackTrace);
        },
      ),
    );
  }

  @override
  void dispose() {
    _stop();
    _disposed = true;
    super.dispose();
  }

  /// Applies [report] for [viewId] unless the builder left the tree, watches another view now or has it already.
  void _apply(int viewId, WindowChrome report) {
    if (_disposed || viewId != _viewId || report == chrome) {
      return;
    }
    _log.fine('Window view $viewId reports $report');
    chrome = report;
    notifyListeners();
  }

  /// Stops following the current view.
  void _stop() {
    unawaited(_changes?.cancel());
    _changes = null;
    final int? viewId = _viewId;
    if (viewId == null || !_onMacOS) {
      return;
    }
    unawaited(
      ZanshinShell.unwatchWindowChrome(viewId).catchError((Object error, StackTrace stackTrace) {
        _log.warning('The chrome of window view $viewId could not be unwatched', error, stackTrace);
      }),
    );
  }
}
