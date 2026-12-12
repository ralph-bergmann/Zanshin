// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';

import 'app_windows.dart';

/// Renders the app's windows: [initialWindows] and every window [windows] registers later.
///
/// Stands in for Flutter's `WindowManager`, which builds its [Window] widgets without keys: when a window closes, the
/// next one in the list takes over its state, asks for the keyboard focus again, and the engine makes that window key
/// although it can lie hidden behind another one. Here each [Window] is keyed by its controller. Flutter's widget can
/// come back once it keys its windows: https://github.com/flutter/flutter/issues/198395
///
/// `WindowRegistry.of` finds nothing under this widget. Under Flutter's it is the only way to the registry, so going
/// back means calling [AppWindows.attach] from a window's content.
// WHY: the registry must exist, with the first windows in it, before the first build, and live as long as the element.
// ignore: extra_lints/avoid_stateful_widget
class AppWindowManager extends StatefulWidget {
  /// The windows of [windows], starting with [initialWindows].
  const AppWindowManager({required this.windows, required this.initialWindows, super.key});

  /// Gets the registry this widget renders ([AppWindows.attach]).
  final AppWindows windows;

  /// The windows of the first frame.
  final List<WindowEntry> initialWindows;

  @override
  State<AppWindowManager> createState() => _AppWindowManagerState();
}

class _AppWindowManagerState extends State<AppWindowManager> {
  /// Never disposed: [AppWindows] keeps it, and a window that closes after this widget is gone still unregisters.
  final _registry = WindowRegistry();

  @override
  void initState() {
    super.initState();
    widget.initialWindows.forEach(_registry.register);
    widget.windows.attach(_registry);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _registry,
    builder: (context, _) => ViewCollection(
      views: <Widget>[
        for (final WindowEntry entry in _registry.windows)
          Window(key: ObjectKey(entry.controller), controller: entry.controller, child: entry.builder(context)),
      ],
    ),
  );
}
