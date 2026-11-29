// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import 'graph_insets.dart';
import 'shell_controller.dart';
import 'shell_layout.dart';

/// Hands the floating shell's [layout] and [controller] to its slots (10.5 item 14-15, the other side of the
/// contract): the graph reads its [GraphInsets] through [insetsOf] and rebuilds when they change — every frame of an
/// edge drag — and every slot reaches the controller through [of] to hold calm while a surface is open
/// (`openSurface`), start an item drag (`startItemDrag`), report pans, flings and minimap scrolling
/// (`reportUserScroll`) and read the phase (`calm`). The inspector's resize edge (10.8) binds to the controller's
/// `inspectorWidth`, `commitInspectorWidth` and `edgeDragStarted`/`edgeDragEnded` and to the [layout]'s
/// `inspectorMax`; it sits in the shell beside the inspector slot (see `FloatingShell`).
class ShellScope extends InheritedWidget {
  /// Provides [layout] and [controller] to [child].
  const ShellScope({required this.controller, required this.layout, required super.child, super.key});

  /// The insets of the nearest shell; the caller rebuilds when they change.
  // WHY: a lookup read by other libraries.
  // ignore: extra_lints/prefer_widget_private_members
  static GraphInsets insetsOf(BuildContext context) => _layoutOf(context).insets;

  /// The controller of the nearest shell. It does not register a dependency: call it from callbacks, or listen to
  /// the controller.
  // WHY: a lookup read by other libraries.
  // ignore: extra_lints/prefer_widget_private_members
  static ShellController of(BuildContext context) {
    final ShellScope? scope = context.getInheritedWidgetOfExactType<ShellScope>();
    assert(scope != null, 'No ShellScope above this widget: it must sit in a FloatingShell slot.');
    return scope!.controller;
  }

  /// The controller of the nearest shell, or null outside one (a slot's widget shown on its own, as in the
  /// catalogue). Like [of], it does not register a dependency.
  // WHY: a lookup read by other libraries.
  // ignore: extra_lints/prefer_widget_private_members
  static ShellController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellScope>()?.controller;

  /// The layout of the nearest shell (the inspector edge's drag limit, 10.8); the caller rebuilds when it changes.
  static ShellLayout _layoutOf(BuildContext context) {
    final ShellScope? scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    assert(scope != null, 'No ShellScope above this widget: it must sit in a FloatingShell slot.');
    return scope!.layout;
  }

  /// The shell's controller.
  final ShellController controller;

  /// The shell's current layout.
  final ShellLayout layout;

  @override
  bool updateShouldNotify(ShellScope oldWidget) => layout != oldWidget.layout || controller != oldWidget.controller;
}
