// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/src/widgets/_window_macos.dart';
import 'package:flutter/widgets.dart';

import 'remembered_window_controller.dart';

/// A parentless dialog window — Settings, Projects, jj log Configurations, Push — whose frame the runner saves under
/// [key] like [RememberedWindowController]'s, but which gets back only its size: it always opens centred over the
/// visible project window, on that window's display.
///
/// The engine makes a parentless dialog Titled | Closable, plus Resizable where it asks for it, never Miniaturizable,
/// FullScreenAuxiliary, and key on its first frame (`FlutterWindowController.mm`). The owner's factories drop the
/// constraints, so this controller builds on the `*MacOS` constructor, which passes them: a dialog without a size is
/// sized to its content and needs finite maximum constraints for it (r3out windows.md C3). A parented dialog would
/// become a critical sheet; this one never has a parent.
///
/// [create] restores the frame with the plan's chrome ([WindowChromeKind.secondary], or [WindowChromeKind.alert] for a
/// confirmation) before the engine shows the window, as the project window's controller does.
class RememberedDialogWindowController extends DialogWindowControllerMacOS implements FollowsProjectWindow {
  RememberedDialogWindowController._({
    required this.key,
    required super.size,
    required super.constraints,
    required super.resizable,
    required super.title,
    required super.delegate,
  }) : super(owner: WidgetsBinding.instance.windowingOwner as WindowingOwnerMacOS);

  /// Creates the native window (still hidden) as [plan] says — under its key, titled, of its size (null: sized to its
  /// content) within its constraints, resizable or not — and restores its frame with the plan's runner arguments,
  /// centred over the NSWindow handle [over] when given.
  static Future<RememberedDialogWindowController> create(
    DialogWindowPlan plan, {
    required DialogWindowControllerDelegate delegate,
    int? over,
  }) async {
    final controller = RememberedDialogWindowController._(
      key: plan.key,
      size: plan.size,
      constraints: plan.constraints,
      resizable: plan.resizable,
      title: plan.title,
      delegate: delegate,
    );
    await windowFramesChannel.invokeMethod<void>(
      'restore',
      plan.runnerArguments(window: controller.windowHandle.address, over: over),
    );
    return controller;
  }

  /// Identifies the remembered frame, e.g. `projects`.
  final String key;

  @override
  Future<bool> follow() => sendFollow(window: windowHandle.address);
}

/// A dialog window the runner moves over the visible project window ([RememberedDialogWindowController]); an
/// interface, so a test controller without a native window can stand in for one.
abstract interface class FollowsProjectWindow {
  /// Asks the runner to move this open window over the visible project window when it sits on another display, limited
  /// to the visible area there, and answers whether it moved; on the project window's display it stays as it is.
  Future<bool> follow();
}
