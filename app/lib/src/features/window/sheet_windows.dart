// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'app_windows.dart';

final _log = Logger('zanshin.window');

/// Whether [key] names a confirmation's window ([SheetWindows]).
bool isConfirmWindowKey(String key) => key.startsWith(_confirmKeyPrefix);

const _confirmKeyPrefix = 'confirm-';

/// Builds the root of the confirmation window [key] over [child].
typedef SheetWindowRootBuilder = Widget Function(String key, Widget child);

/// The app's [ZsSheetWindows]: each confirmation opens in a dialog window of [windows] with [confirmWindowSpec],
/// centred over the window it belongs to, its content under the root [root] builds.
///
/// A window takes the lowest free key `confirm-1`, `confirm-2`, …: a bounded set, since the runner saves a frame per
/// key.
class SheetWindows implements ZsSheetWindows {
  /// The confirmations' windows of [windows], each under the root [root] builds.
  const SheetWindows(this.windows, {required this.root});

  /// The app's windows the confirmations open in.
  final AppWindows windows;

  /// Builds a confirmation window's root.
  final SheetWindowRootBuilder root;

  @override
  ZsSheetWindow open({required int ownerView, required String title, required VoidCallback onCloseRequested}) {
    var number = 1;
    while (windows.isOpen('$_confirmKeyPrefix$number')) {
      number++;
    }
    final key = '$_confirmKeyPrefix$number';
    final window = _SheetWindow(windows, key);
    windows.setCloseHandler(key, () async => onCloseRequested());
    // Created at once, so the key counts as open for the next confirmation.
    unawaited(
      windows
          .create(
            key: key,
            title: title,
            builder: (_) => root(
              key,
              ValueListenableBuilder<Widget>(valueListenable: window.panel, builder: (_, panel, _) => panel),
            ),
            dialog: confirmWindowSpec,
            over: windows.keyOfView(ownerView),
          )
          .then(window.created)
          .catchError((Object error, StackTrace stackTrace) {
            windows.setCloseHandler(key, null);
            _log.warning('Opening the confirmation window failed', error, stackTrace);
            // The sheet draws nothing in place: without its window it cancels, or its question would wait forever.
            onCloseRequested();
          }),
    );
    return window;
  }
}

/// One confirmation's window: its panel, and a close that also works before the window exists.
class _SheetWindow implements ZsSheetWindow {
  _SheetWindow(this.windows, this.key);

  final AppWindows windows;
  final String key;
  final panel = ValueNotifier<Widget>(const SizedBox.shrink());
  var _closed = false;

  void created(WindowEntry entry) {
    if (_closed) {
      entry.controller.destroy();
    } else {
      windows.register(entry);
    }
  }

  @override
  void show(Widget panel) => this.panel.value = panel;

  @override
  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    windows.setCloseHandler(key, null);
    // The sheet closes its window from a frame callback; destroying the native window draws the app's other views at
    // once, which fails while a frame runs and leaves the window registered without its native window.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      _destroy();
    } else {
      Timer.run(_destroy);
    }
  }

  /// Destroys the window and, when it was key and the last dialog, makes the window it belongs to key. AppKit would take
  /// the frontmost one, which can be the floating Push window. A dialog that is not key leaves the key window alone: it
  /// is one the answer opened, or a window of another app.
  void _destroy() {
    // Read now: the destroyed window knows neither.
    final bool wasKey = switch (windows.controllerOf(key)) {
      DialogWindowController(:final bool isActivated) => isActivated,
      _ => false,
    };
    final String? owner = windows.ownerOf(key);
    windows.close(key);
    if (wasKey && owner != null && windows.newestDialog.value == null) {
      windows.activate(owner);
    }
  }
}
