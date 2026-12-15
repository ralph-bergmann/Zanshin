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
import 'package:logging/logging.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show SettingsStore;

import '../window/app_windows.dart' show AppWindows, settingsWindowMinimum;
import '../window/window_zoom_box.dart' show zoomScaleOf;
import 'settings_height_follower.dart';

final _log = Logger('zanshin.window');

/// Drives a dialog window's [SettingsHeightFollower] for a content controller: binds the window, passes the follower
/// the window's sizes and the zoom, and keeps the window calls out of a frame. Notifies when the following or the limit
/// changes.
mixin HeightFollowingWindow on ChangeNotifier, WidgetsBindingObserver {
  static double _zoom(SettingsStore settings) => zoomScaleOf(settings.value.appearance.zoom);

  /// Gives [window] the size [size]. The engine blocks this call for up to 1 s while no frame of that size arrives, and
  /// its own "Resize timed out" never reaches Zanshin's log file, so a long call leaves a record here.
  static void _setSize(DialogWindowController window, Size size) {
    final double before = window.contentSize.height;
    final watch = Stopwatch()..start();
    window.setSize(size);
    final int blocked = watch.elapsedMilliseconds;
    if (blocked >= 500) {
      _log.info('a size call blocked for $blocked ms: ${before.round()} to ${size.height.round()} high');
    }
  }

  /// The window calls waiting for a frame to end, in order: a native resize runs the engine's next frame
  /// synchronously, which asserts inside a frame (the first-frame binding and the content's height arrive in
  /// post-frame callbacks), so a call there waits, and every call after it waits too.
  final _waiting = <VoidCallback>[];

  DialogWindowController? _window;
  SettingsHeightFollower? _follower;
  SettingsStore? _settings;

  /// Removes the bound window's move handler.
  VoidCallback? _removeMoveHandler;

  /// The window's content size when it was bound, before its first frame.
  Size? _boundSize;

  /// Whether a window is bound.
  bool get windowBound => _window != null;

  /// Whether the window's height still follows the content (the user has not resized it).
  bool get following => _follower?.following ?? true;

  /// Whether the content's natural height is measured.
  bool get measuring => _follower != null && following;

  /// Whether the window is lower than its content asks for, its display too low for it: the content then fits itself
  /// into the window.
  bool get limited => _follower?.limited ?? false;

  /// The content's natural height, for the follower.
  void contentHeight(double height) => _follower?.contentHeight(height);

  /// Follows the height of [window], the window [key] of [windows], with [minimum] and [maxHeight] at Actual Size, scaled
  /// by [settings]' zoom.
  void bindFollowedWindow(
    DialogWindowController window, {
    required AppWindows windows,
    required String key,
    required SettingsStore settings,
    Size minimum = settingsWindowMinimum,
    double? maxHeight,
  }) {
    _window = window..addListener(_windowChanged);
    _boundSize = window.contentSize;
    _settings = settings..addListener(_zoomChanged);
    _follower = SettingsHeightFollower(
      setSize: (size) => _setSize(window, size),
      setConstraints: window.setConstraints,
      run: (calls) => _outsideFrame(window, calls),
      minimum: minimum,
      maxHeight: maxHeight,
      zoom: _zoom(settings),
    )..addListener(notifyListeners);
    windows.setMoveHandler(key, (move) => _follower?.windowMove(move));
    _removeMoveHandler = () => windows.setMoveHandler(key, null);
    WidgetsBinding.instance.addObserver(this);
    _windowChanged();
  }

  /// Stops following the window; nothing happens without one.
  void unbindFollowedWindow() {
    _settings?.removeListener(_zoomChanged);
    _settings = null;
    // Once: a second call could come when a new window under the same key has set its own.
    _removeMoveHandler?.call();
    _removeMoveHandler = null;
    _window?.removeListener(_windowChanged);
    _window = null;
    _follower?.dispose();
    _follower = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.viewId == _window?.rootView.viewId && event.state == ViewFocusState.focused) {
      _windowChanged();
    }
  }

  // The window's content is sized to it, so its minimum scales here, not in AppWindows (Story 11.20).
  void _zoomChanged() {
    if (_settings case final SettingsStore settings) {
      _follower?.zoom = _zoom(settings);
    }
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

  /// The window notified (a resize, a title, its first frame): the follower learns its size from its first frame on.
  /// The engine makes the window key on its first frame, and sizes it to that frame's content just before; the window
  /// does not become key while Zanshin is not active or another window holds the key (a confirmation), so the first
  /// change of its size since it was bound counts too. The window is bound before its first frame (after the
  /// content's first build, before that frame is presented).
  void _windowChanged() {
    final DialogWindowController? window = _window;
    final SettingsHeightFollower? follower = _follower;
    if (window == null || follower == null || (window is BaseWindowControllerMacOS && window.isDestroyed)) {
      return;
    }
    if (!follower.ready) {
      if (window.isActivated || window.contentSize != _boundSize) {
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
