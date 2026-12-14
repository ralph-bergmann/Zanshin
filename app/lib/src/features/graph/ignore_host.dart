// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsOverlayTapRegion;

import '../../l10n/strings.dart';
import 'graph_inspector.dart' show graphBlockedReason;
import 'ignore_dialog.dart';
import 'ignore_flow.dart';

/// Shows [flow]'s dialog over the project window, in the root overlay, while it is open, and lets it leave with its
/// exit.
class IgnoreHost extends StatelessWidget {
  /// The host of [flow]'s dialog around [child].
  const IgnoreHost({required this.flow, required this.child, super.key});

  /// The open project's flow.
  final IgnoreFlow flow;

  /// The subtree.
  final Widget child;

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: flow.portal,
    overlayLocation: OverlayChildLocation.rootOverlay,
    overlayChildBuilder: (context) => ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[flow, flow.graph]),
      builder: (context, _) => switch (flow.dialog) {
        null => const SizedBox.shrink(),
        // The dialog covers the window: a tap in it is inside the tap group above the host.
        final IgnoreDialogModel model => Positioned.fill(
          child: ZsOverlayTapRegion(
            child: IgnoreDialog(
              model: model,
              // The dialog's own run keeps the graph busy too; its spinner says so.
              blocked: model.busy ? null : graphBlockedReason(context.l10n, flow.graph),
              closing: flow.closing,
              onConfirm: flow.confirm,
              onCancel: flow.cancel,
              onClosed: flow.closed,
            ),
          ),
        ),
      },
    ),
    child: child,
  );
}
