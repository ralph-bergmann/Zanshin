// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_shell/zanshin_shell.dart';

final _log = Logger('zanshin.window');

/// Builds the window root from the native [chrome] report, null while there is none.
typedef WindowChromeWidgetBuilder = Widget Function(BuildContext context, WindowChrome? chrome);

/// Builds its window root with the window's chrome report: full screen and the standard window buttons' block, as
/// `zanshin_shell` measures them for this widget's Flutter view (Story 11.4).
///
/// The report is null until the shell answered, off macOS and when the watch failed; the token layer then takes the
/// DS reference geometry. [watch] follows this widget's view: on macOS it listens to the shell's changes for the view
/// first, then watches the view, and the builder rebuilds only for a changed report. Disposing [watch] cancels the
/// subscription and unwatches the view, and a late answer is dropped. One builder per window root: 11.12's per-window
/// roots reuse it.
class WindowChromeBuilder extends StatelessWidget {
  /// Hands the window's chrome report, as [watch] has it, to [builder].
  const WindowChromeBuilder({required this.watch, required this.builder, super.key});

  /// The watch of this widget's view; its owner disposes it.
  final WindowChromeWatch watch;

  /// Builds the window root from the report, null while there is none.
  final WindowChromeWidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the view changes; the watch then stops the old view and follows the new one.
    watch.follow(View.of(context).viewId);
    return ListenableBuilder(listenable: watch, builder: (context, _) => builder(context, watch.chrome));
  }
}

/// Watches one Flutter view's chrome report through the shell; notifies when the report changes.
class WindowChromeWatch extends ChangeNotifier {
  static bool get _onMacOS => !kIsWeb && Platform.isMacOS;

  /// The view's report, null while there is none.
  WindowChrome? chrome;

  int? _viewId;
  StreamSubscription<WindowChromeChange>? _changes;

  // The shell may answer after the watch was disposed.
  var _disposed = false;

  /// Follows [viewId] instead of the current view, unless it is the current one. Does not notify: the builder
  /// calls it while it builds.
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

  /// Applies [report] for [viewId] unless the watch was disposed, watches another view now or has it already.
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
