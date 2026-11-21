// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';

/// Keeps a layer mounted while its exit plays (DS components/controls/Presence.jsx:5-16): while [open] it builds
/// [builder] with `closing: false`; when [open] turns false it keeps building it with `closing: true` for [exit],
/// then unmounts it. Opening again within the exit cancels it, and the child stays mounted.
///
/// [exit] comes from the motion tokens — `--dur-exit` for menus, popovers, callouts, select lists and tooltips,
/// `--dur-exit-lg` for sheets and toasts (DS Presence.prompt.md) — never a literal 120.
// WHY: the exit Timer and whether the layer is mounted live as long as this widget's element, and its parent only
// hands a bool; no accepted reason, for Ralph.
// ignore: inject_lints/avoid_stateful_widget
class ZsPresence extends StatefulWidget {
  /// Shows [builder] while [open] and for [exit] after it.
  const ZsPresence({required this.open, required this.exit, required this.builder, super.key});

  /// Whether the layer is wanted.
  final bool open;

  /// How long the layer stays mounted after [open] turned false.
  final Duration exit;

  /// Builds the layer; `closing` is true while it leaves.
  final Widget Function(BuildContext context, bool closing) builder;

  @override
  State<ZsPresence> createState() => _ZsPresenceState();
}

class _ZsPresenceState extends State<ZsPresence> {
  late final _presence = _PresenceTimer(open: widget.open);

  @override
  void didUpdateWidget(ZsPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    _presence.follow(widget, oldWidget);
  }

  @override
  void dispose() {
    _presence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _presence,
    builder: (context, _) => _presence.shown ? widget.builder(context, _presence.closing) : const SizedBox.shrink(),
  );
}

/// Whether the layer is mounted and leaving, and the timer that ends its exit. It notifies where the presence used
/// to rebuild: when the exit ends.
class _PresenceTimer extends ChangeNotifier {
  _PresenceTimer({required bool open}) : shown = open;

  /// Whether the layer is built.
  bool shown;

  /// Whether the layer leaves.
  var closing = false;

  Timer? _timer;

  // Stands in for the State's `mounted`.
  var _disposed = false;

  /// Opens the layer, or starts its exit, when [widget]'s `open` differs from [oldWidget]'s.
  void follow(ZsPresence widget, ZsPresence oldWidget) {
    if (widget.open == oldWidget.open) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    if (widget.open) {
      shown = true;
      closing = false;
    } else if (shown) {
      closing = true;
      _timer = Timer(widget.exit, _unmount);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  void _unmount() {
    if (_disposed) {
      return;
    }
    shown = false;
    closing = false;
    _timer = null;
    notifyListeners();
  }
}
