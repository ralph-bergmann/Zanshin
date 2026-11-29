// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation imports
// (https://github.com/flutter/flutter/issues/30701): the dialog controller's size, constraints and activation.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import 'dart:async';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;

import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/src/widgets/_window.dart' show DialogWindowController;
import 'package:flutter/src/widgets/_window_macos.dart' show BaseWindowControllerMacOS;
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../graph/active_graph.dart' show ActiveGraph, GraphMenuSync;
import '../settings/settings_height_follower.dart';
import '../window/app_windows.dart';
import '../window/window_zoom_box.dart';
import 'push_sheet.dart';
import 'push_sheet_model.dart';
import 'sync_model.dart';

part 'push_window.factory.dart';

/// The Push window's content (Story 11.31; Feedback Study 4c): the project window's open Push sheet ([PushSheet]) in a
/// dialog window of its own, not modal, so the graph stays usable beside it.
///
/// - **Which sheet:** the one of the project window's sync in [graph] (the menu bar's binding). The window closes when
///   that sheet leaves (pushed, cancelled), when the binding's sync changes or goes (another project, the project
///   closed), and the sync learns the sheet is gone ([SyncModel.pushSheetClosed]) once.
/// - **Size:** 560 wide; until the user resizes or zooms it, its height follows the list (at most 740, at least 360;
///   [SettingsHeightFollower]); afterwards it keeps its size and the body fills it.
/// - **Leaving:** the red button and ⌘W ([AppWindows.setCloseHandler]), Esc and Cancel cancel the sheet — nothing while
///   it pushes.
// WHY: Flutter needs a State to own the controller that binds the window and the sync for the content's lifetime.
// ignore: extra_lints/avoid_stateful_widget
class PushWindow extends StatefulWidget {
  /// The window [windowKey] (default [pushWindowKey]) of [windows] over the project window's [graph]; [settings] gives
  /// the zoom.
  @assistedInject
  const PushWindow({
    required this.graph,
    required this.windows,
    required this.settings,
    @assisted String? windowKey,
    @assisted super.key,
  }) : windowKey = windowKey ?? pushWindowKey;

  /// The project window's graph, whose binding holds its sync.
  final ActiveGraph graph;

  /// The app's windows: the close handler, closing this window, its controller.
  final AppWindows windows;

  /// The settings, for the zoom the window's minimum scales with.
  final SettingsStore settings;

  /// This window's key in [windows].
  final String windowKey;

  @override
  State<PushWindow> createState() => _PushWindowState();
}

class _PushWindowState extends State<PushWindow> {
  late final _controller = PushWindowController(
    graph: widget.graph,
    windows: widget.windows,
    settings: widget.settings,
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
      final bool following = _controller.following;
      return Semantics(
        identifier: 'push-window',
        container: true,
        child: NaturalHeight(
          measuring: _controller.measuring,
          maxHeight: pushWindowSpec.constraints.maxHeight,
          onHeight: _controller.contentHeight,
          child: sheet == null ? const SizedBox(height: 1) : PushSheet(model: sheet, fill: !following),
        ),
      );
    },
  );
}

/// What the Push window's content does beside showing the sheet: binds the project window's sync and its sheet, closes
/// the window when either leaves, runs the window's close handler and its height follower. Notifies when the shown
/// sheet or the following changes.
class PushWindowController extends ChangeNotifier with WidgetsBindingObserver {
  /// Binds the sync in `graph`, registers the close handler of `windowKey` with `windows`, and binds the window after
  /// the first frame; `settings` gives the zoom.
  PushWindowController({
    required this._graph,
    required this._windows,
    required this._settings,
    required this._windowKey,
  }) {
    final GraphMenuSync? sync = _graph.value?.sync;
    // WHY a type test: GraphMenuSync lives in features/graph, which must not import features/sync; the binding holds
    // the project's SyncModel itself.
    if (sync is SyncModel) {
      _sync = sync..addListener(_check);
      _sheet = sync.pushSheet?..addListener(_check);
    }
    _graph.addListener(_check);
    _windows.setCloseHandler(_windowKey, () async => _sheet?.cancel());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _check();
      _bindWindow();
    });
  }

  final ActiveGraph _graph;
  final AppWindows _windows;
  final SettingsStore _settings;
  final String _windowKey;

  /// The window calls waiting for a frame to end, in order: a native resize runs the engine's next frame
  /// synchronously, which asserts inside a frame (the first-frame binding and the content's height arrive in
  /// post-frame callbacks), so a call there waits, and every call after it waits too.
  final _waiting = <VoidCallback>[];

  SyncModel? _sync;
  PushSheetModel? _sheet;

  /// Whether the window was told to close and the sync to drop the sheet.
  var _released = false;

  DialogWindowController? _window;
  SettingsHeightFollower? _follower;

  /// The sheet the window shows; null once it left.
  PushSheetModel? get sheet => _released ? null : _sheet;

  /// Whether the window's height still follows the content (the user has not resized it).
  bool get following => _follower?.following ?? true;

  /// Whether the content's natural height is measured.
  bool get measuring => _follower != null && following;

  double get _zoom => zoomScaleOf(_settings.value.appearance.zoom);

  /// The content's natural height, for the follower.
  void contentHeight(double height) => _follower?.contentHeight(height);

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.viewId == _window?.rootView.viewId && event.state == ViewFocusState.focused) {
      _windowChanged();
    }
  }

  @override
  void dispose() {
    _graph.removeListener(_check);
    _windows.setCloseHandler(_windowKey, null);
    _released = true;
    _unbindSheet();
    _settings.removeListener(_zoomChanged);
    _window?.removeListener(_windowChanged);
    _window = null;
    _follower?.dispose();
    _follower = null;
    WidgetsBinding.instance.removeObserver(this);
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

  /// Runs [call] on [window] now, or once the current frame ended (see [_waiting]); a call for a window no longer bound
  /// is dropped.
  void _outsideFrame(DialogWindowController window, VoidCallback call) {
    if (_waiting.isEmpty && SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      call();
      return;
    }
    _waiting.add(call);
    if (_waiting.length == 1) {
      // A microtask runs once the engine's frame callback has returned, the phase idle again.
      scheduleMicrotask(() {
        final calls = List<VoidCallback>.of(_waiting);
        _waiting.clear();
        if (identical(_window, window)) {
          for (final queued in calls) {
            queued();
          }
        }
      });
    }
  }

  void _bindWindow() {
    if (_released || _window != null) {
      return;
    }
    if (_windows.controllerOf(_windowKey) case final DialogWindowController window) {
      _window = window..addListener(_windowChanged);
      _follower = SettingsHeightFollower(
        setSize: (size) => _outsideFrame(window, () => window.setSize(size)),
        setConstraints: (constraints) => _outsideFrame(window, () => window.setConstraints(constraints)),
        minimum: pushWindowMinimum,
        maxHeight: pushWindowSpec.constraints.maxHeight,
        zoom: _zoom,
      )..addListener(_followingChanged);
      // The window is sized to its content, so its minimum scales here, not in AppWindows (Story 11.20).
      _settings.addListener(_zoomChanged);
      WidgetsBinding.instance.addObserver(this);
      _windowChanged();
      notifyListeners();
    }
  }

  void _zoomChanged() => _follower?.zoom = _zoom;

  void _followingChanged() => notifyListeners();

  /// The window notified (a resize, its first frame): the follower learns its size from its first frame on.
  void _windowChanged() {
    final DialogWindowController? window = _window;
    final SettingsHeightFollower? follower = _follower;
    if (window == null || follower == null || (window is BaseWindowControllerMacOS && window.isDestroyed)) {
      return;
    }
    if (!follower.ready) {
      if (window.isActivated) {
        // The window becomes key inside the engine's first-frame callback; the first size sets the minimum, and a
        // resize in there re-enters that callback and crashes the engine (EXC_BAD_ACCESS in
        // -[FlutterWindowOwner onFirstFrame]). A microtask still runs inside it, so the first size waits for a task.
        Timer.run(() {
          if (identical(_window, window) && identical(_follower, follower) && !follower.ready) {
            follower.windowSized(window.contentSize);
          }
        });
      }
      return;
    }
    follower.windowSized(window.contentSize);
  }
}
