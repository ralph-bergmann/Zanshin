// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../materials/zs_menu_material.dart';
import '../materials/zs_surface_transition.dart';
import 'zs_control.dart';

/// A popover's content (DS components/surfaces/Popover.{d.ts,jsx,prompt.md}; surfaces.css:8-12, :49-54, :57): the
/// settings sheet dropped from an island button — the menu material (11.2), padding 6 8 10, its children 2 apart,
/// [width] wide, entering and leaving as the popover (`ZsSurfaceTransition`, `--dur-pop` in, `--dur-exit` out).
///
/// Content only: its placement against the island, and closing it on Esc, Tab past the end or a click outside, are
/// 11.3's overlay host. VoiceOver: a non-modal dialog named [label] (its header).
class ZsPopover extends StatelessWidget implements ZsControl {
  /// A popover showing [child].
  const ZsPopover({
    required this.child,
    this.width = 340,
    this.label,
    this.closing = false,
    this.onClosed,
    this.identifier,
    super.key,
  });

  /// The rows: headers, option rows, separators, an option link.
  final Widget child;

  /// The popover's width (DS components/surfaces/Popover.jsx:4).
  final double width;

  /// The accessible name.
  final String? label;

  /// Whether the popover leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  final String? identifier;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    identifier: identifier,
    label: label,
    child: ZsSurfaceTransition(
      motion: ZsSurfaceMotion.popover,
      closing: closing,
      onClosed: onClosed,
      child: SizedBox(
        width: width,
        child: ZsMenuMaterial(
          // `padding:6px 8px 10px` (DS components/surfaces/surfaces.css:9).
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
          child: child,
        ),
      ),
    ),
  );
}
