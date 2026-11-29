// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

/// Builds a layer; [closing] is true while it leaves.
typedef ZsPresenceBuilder = Widget Function(BuildContext context, bool closing);

/// Keeps a layer mounted while its exit plays (DS components/controls/Presence.jsx:5-16): while [open] it builds
/// [builder] with `closing: false`; when [open] turns false it keeps building it with `closing: true` for [exit],
/// then unmounts it. Opening again within the exit cancels it, and the child stays mounted.
///
/// [exit] comes from the motion tokens — `--dur-exit` for menus, popovers, callouts, select lists and tooltips,
/// `--dur-exit-lg` for sheets and toasts (DS Presence.prompt.md) — never a literal 120.
///
/// The exit runs on frames: a ticker started in a frame takes that frame's time stamp, so it ends exactly [exit]
/// after the frame that closed it; each change runs the whole [exit] again from where the last one was. [builder] may
/// run while the layer is gone; its result is then not mounted.
class ZsPresence extends StatelessWidget {
  /// Shows [builder] while [open] and for [exit] after it.
  const ZsPresence({required this.open, required this.exit, required this.builder, super.key});

  /// Whether the layer is wanted.
  final bool open;

  /// How long the layer stays mounted after [open] turned false.
  final Duration exit;

  /// Builds the layer; `closing` is true while it leaves.
  final ZsPresenceBuilder builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(end: open ? 0 : 1),
    duration: exit,
    builder: (context, t, child) => open || t < 1 ? child! : const SizedBox.shrink(),
    child: builder(context, !open),
  );
}
