// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin/src/features/window/app_windows.dart';

/// Makes [window] answer as on a display whose visible area is [height] high: the runner limits a size it takes, inside
/// the call. Set it after the content bound the window, so the content hears of the asked size first, as from the engine.
void limitWindowHeight(DialogWindowController window, double height) => window.addListener(() {
  final Size size = window.contentSize;
  if (size.height > height) {
    window.setSize(Size(size.width, height));
  }
});

/// The display the project window is on, with a visible area [height] high; another height is another display, and a
/// window opens on the first one. [follow] stands in for the runner's move of an open dialog onto it: the window takes
/// the limited size inside the call, before the answer, and a size it asks for afterwards is limited to that display
/// too. A window on that display already stays as it is. Follow a window after the content bound it, as for
/// [limitWindowHeight].
class FakeProjectDisplay {
  /// The height of the display each followed window was moved to.
  final _moved = <DialogWindowController, double>{};

  double height = double.infinity;

  /// Whether [window] was on another display and moved.
  Future<bool> follow(DialogWindowController window) async {
    // The runner hears of the call on a later turn.
    await null;
    if ((_moved[window] ?? double.infinity) == height) {
      return false;
    }
    if (!_moved.containsKey(window)) {
      window.addListener(() => _limit(window));
    }
    _moved[window] = height;
    _limit(window);
    return true;
  }

  void _limit(DialogWindowController window) {
    final Size size = window.contentSize;
    final double limit = _moved[window]!;
    if (size.height > limit) {
      window.setSize(Size(size.width, limit));
    }
  }
}

/// Stands in for the real factory, which needs the engine: the generic controllers `flutter_test`'s windowing owner
/// provides (a dialog one for a dialog spec) are enough to exercise the registry bookkeeping. Records every request.
class FakeWindowFactory {
  static BaseWindowController _controller(AppWindowRequest request) {
    final DialogWindowSpec? dialog = request.dialog;
    if (dialog == null) {
      return WindowController(
        size: request.size!,
        constraints: request.constraints,
        title: request.title,
        delegate: request.delegate,
      );
    }
    final Size? size = request.size;
    return size == null
        ? DialogWindowController.shrinkWrap(
            constraints: request.constraints,
            title: request.title,
            delegate: request.delegate,
          )
        : DialogWindowController(
            size: size,
            constraints: request.constraints,
            title: request.title,
            delegate: request.delegate,
          );
  }

  final requests = <AppWindowRequest>[];

  /// The lifecycle each controller got: the test owner keeps its delegate private and cannot press a red button, so
  /// a test calls what the engine would.
  final delegates = <BaseWindowController, AppWindowLifecycle>{};

  /// While set, a creation waits for it before it makes its controller (a test acts while a window is on its way).
  Completer<void>? gate;

  Future<BaseWindowController> call(AppWindowRequest request) async {
    requests.add(request);
    await gate?.future;
    final BaseWindowController controller = _controller(request);
    delegates[controller] = request.delegate;
    return controller;
  }

  /// Asks to close [controller], as its red button would.
  void requestClose(BaseWindowController controller) => delegates[controller]!.onWindowCloseRequested(controller);
}
