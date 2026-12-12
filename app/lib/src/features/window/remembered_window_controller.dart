// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'package:flutter/services.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/src/widgets/_window_macos.dart';
import 'package:flutter/widgets.dart';

/// A regular window that remembers its frame — size and position, together
/// with the display it was on — under [key], and comes back there the next
/// time a window with the same key is created.
///
/// The windowing API sets a content size but knows no position, so the runner
/// applies the saved frame natively over the `zanshin/window_frames` channel,
/// through the NSWindow handle, and keeps saving the frame on every move and
/// resize. Use [create]: the frame must be in place before the engine shows
/// the window on its first frame, so the controller is only ready once the
/// native call has returned. The size is only the first-launch default.
class RememberedWindowController extends WindowControllerMacOS {
  RememberedWindowController._({
    required this.key,
    required super.size,
    required super.delegate,
    required super.resizable,
    super.constraints,
    super.title,
  }) : super(owner: WidgetsBinding.instance.windowingOwner as WindowingOwnerMacOS);

  /// Creates the native window (still hidden) as [plan] says and restores its frame with the plan's runner
  /// arguments; without a saved frame the runner centres it, like the first launch used to.
  ///
  /// The runner also applies the project window's chrome ([WindowChromeKind.main]) — transparent full-size-content
  /// titlebar, opaque canvas-base background, traffic-light overlay. It happens in this same round-trip and *before*
  /// the frame, because `.fullSizeContentView` redefines what a frame means: applying one under the old style mask
  /// would shave the titlebar height off the window on every launch.
  static Future<RememberedWindowController> create(
    ProjectWindowPlan plan, {
    required WindowControllerDelegate delegate,
  }) async {
    final controller = RememberedWindowController._(
      key: plan.key,
      size: plan.size,
      constraints: plan.constraints,
      resizable: plan.resizable,
      title: plan.title,
      delegate: delegate,
    );
    await windowFramesChannel.invokeMethod<void>(
      'restore',
      plan.runnerArguments(window: controller.windowHandle.address),
    );
    return controller;
  }

  /// Identifies the remembered frame, e.g. `main`; the project window keeps the one key `main` whichever project it
  /// shows (decision 16.42 j).
  final String key;

  /// Moves the traffic lights' centre line to [buttonMidY] native points from the window's top edge (a zoom change).
  Future<void> placeButtons(double buttonMidY) =>
      sendPlaceButtons(window: windowHandle.address, buttonMidY: buttonMidY);
}

/// The chrome the runner gives a window (Story 11.12 item 2).
enum WindowChromeKind {
  /// The project window's (Story 11.4): miniaturizable and resizable, the 880 × 560 minimum, the canvas base.
  main,

  /// A dialog window's: the engine's style mask plus full-size content, no minimum, the window fill's base.
  secondary,

  /// A confirmation's window: the secondary chrome without the close, minimise and zoom buttons.
  alert,
}

/// What the runner reads back of a window's saved frame. The runner saves every window's frame;
/// a dialog window never gets its position back and always opens centred over the visible project window.
enum WindowFrameMode {
  /// Size and position for the project window; the size only for a dialog window.
  full,

  /// Nothing, for a dialog window sized to its content: the content decides the size, and its top edge then stays
  /// where it is, also when the content height changes (Settings).
  position,
}

/// The window's level (Story 11.12 item 6; decisions 16.19, 16.38, 16.42 b).
enum WindowLevel {
  /// The normal level.
  normal,

  /// `.floating` while Zanshin is active, `.normal` once it resigns (jj log Configurations).
  floatingWhileActive,

  /// `.modalPanel` while Zanshin is active, `.normal` once it resigns; while it is open the other windows of the app
  /// take no mouse input (a confirmation).
  modalWhileActive,
}

/// The `restore` arguments both remembered controllers send on `zanshin/window_frames`: the NSWindow handle
/// [window], the frame [key], the [chrome] kind, the [frame] mode and the [level], each a name the runner parses
/// strictly (`main|secondary|alert`, `full|position`, `normal|floating|modal`), the traffic lights' centre line
/// [buttonMidY], which the runner requires for the main chrome, and the NSWindow handle [over] of the window a dialog
/// opens centred over (each sent only when given).
Map<String, Object> restoreArguments({
  required int window,
  required String key,
  required WindowChromeKind chrome,
  required WindowFrameMode frame,
  required WindowLevel level,
  double? buttonMidY,
  int? over,
}) => <String, Object>{
  'window': window,
  'key': key,
  'chrome': chrome.name,
  'frame': frame.name,
  'level': switch (level) {
    WindowLevel.normal => 'normal',
    WindowLevel.floatingWhileActive => 'floating',
    WindowLevel.modalWhileActive => 'modal',
  },
  'buttonMidY': ?buttonMidY,
  'over': ?over,
};

/// The `placeButtons` arguments the project window sends on `zanshin/window_frames` after a zoom change: the NSWindow
/// handle [window] and the traffic lights' new centre line [buttonMidY], in native points from the top edge.
Map<String, Object> placeButtonsArguments({required int window, required double buttonMidY}) => <String, Object>{
  'window': window,
  'buttonMidY': buttonMidY,
};

/// Sends `placeButtons` with [placeButtonsArguments] on [windowFramesChannel]: the runner moves the traffic lights of
/// the NSWindow handle [window] to [buttonMidY].
Future<void> sendPlaceButtons({required int window, required double buttonMidY}) => windowFramesChannel
    .invokeMethod<void>('placeButtons', placeButtonsArguments(window: window, buttonMidY: buttonMidY));

/// Sends `follow` on [windowFramesChannel]: the runner moves the open dialog with the NSWindow handle [window] over
/// the visible project window when it sits on another display, limited to the visible area there, and answers whether it
/// moved it; false without an answer.
Future<bool> sendFollow({required int window}) async =>
    await windowFramesChannel.invokeMethod<bool>('follow', <String, Object>{'window': window}) ?? false;

/// Sends `edited` on [windowFramesChannel]: the runner sets whether the open window with the NSWindow handle [window]
/// holds unsaved edits, and AppKit draws the dot in its close button and marks it in the Window menu.
Future<void> sendEdited({required int window, required bool edited}) =>
    windowFramesChannel.invokeMethod<void>('edited', <String, Object>{'window': window, 'edited': edited});

/// Sends `order` on [windowFramesChannel]: the runner answers the NSWindow handles of the app's windows, front first.
Future<List<int>> sendOrder() async => await windowFramesChannel.invokeListMethod<int>('order') ?? const <int>[];

/// The channel the remembered controllers restore their frames over; the runner also calls `reopen` on it.
const windowFramesChannel = MethodChannel('zanshin/window_frames');

/// How a native window is made (`planNativeWindow`, Story 11.12): the window's [key] (also its frame key), [title],
/// content [constraints] and whether it is [resizable], and what the runner's `restore` gets — the [chrome] kind, the
/// [frame] mode and the [level].
///
/// The plan is what a test pins; the remembered controllers only carry it out (`createRememberedWindow`).
sealed class NativeWindowPlan {
  const NativeWindowPlan({
    required this.key,
    required this.title,
    required this.constraints,
    required this.resizable,
    required this.chrome,
    required this.frame,
    required this.level,
  });

  /// The window's key, also its frame key.
  final String key;

  /// The window's title.
  final String title;

  /// The window's content constraints, its minimum included.
  final BoxConstraints constraints;

  /// Whether the user can resize the window (and zoom it).
  final bool resizable;

  /// The chrome the runner gives the window.
  final WindowChromeKind chrome;

  /// What the runner remembers of the window's frame.
  final WindowFrameMode frame;

  /// The window's level.
  final WindowLevel level;

  /// The `restore` arguments for the NSWindow handle [window], opening centred over the NSWindow handle [over] when
  /// given: [restoreArguments] of this plan.
  Map<String, Object> runnerArguments({required int window, int? over}) =>
      restoreArguments(window: window, key: key, chrome: chrome, frame: frame, level: level, over: over);
}

/// A project window's plan, carried out by [RememberedWindowController]: resizable, of [size], with the main chrome,
/// the full frame, the normal level and its traffic lights on [buttonMidY].
final class ProjectWindowPlan extends NativeWindowPlan {
  /// The project window [key] titled [title], of [size] within [constraints], its traffic lights on [buttonMidY].
  const ProjectWindowPlan({
    required super.key,
    required super.title,
    required this.size,
    required super.constraints,
    required this.buttonMidY,
  }) : super(resizable: true, chrome: WindowChromeKind.main, frame: WindowFrameMode.full, level: WindowLevel.normal);

  /// The first-launch content size; afterwards the remembered frame wins.
  final Size size;

  /// The traffic lights' centre line from the window's top edge, in native points: the top bar's centre at the zoom.
  final double buttonMidY;

  /// The `restore` arguments with `buttonMidY`, which the runner requires for the main chrome; a project window opens
  /// over nothing, so [over] is ignored.
  @override
  Map<String, Object> runnerArguments({required int window, int? over}) => restoreArguments(
    window: window,
    key: key,
    chrome: chrome,
    frame: frame,
    level: level,
    buttonMidY: buttonMidY,
  );
}

/// A dialog window's plan, carried out by `RememberedDialogWindowController`: of [size] (null: sized to its content),
/// [resizable] or not, with the secondary or the alert chrome.
final class DialogWindowPlan extends NativeWindowPlan {
  /// The dialog window [key] titled [title], of [size] within [constraints], [resizable] or not, with [chrome], in
  /// [frame] mode at [level].
  const DialogWindowPlan({
    required super.key,
    required super.title,
    required this.size,
    required super.constraints,
    required super.resizable,
    required super.frame,
    required super.level,
    super.chrome = WindowChromeKind.secondary,
  });

  /// The first-launch content size, or null for a window sized to its content.
  final Size? size;
}
