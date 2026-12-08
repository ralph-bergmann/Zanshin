// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'island_traversal_policy.dart';
import 'pinned_panel.dart';
import 'shell_controller.dart';
import 'shell_layout.dart';
import 'shell_panel_motion.dart';

/// The pinned-panel host (epics.md Story 11.3 items 6 and 11; DS ui_kits/desktop/kit.css:82-87; chrome.jsx:164-166;
/// decisions 16.23, 16.40): the pinned item's panel, its resize edge and the rail's flyout, as one full-window layer
/// the shell moves aside as a group while the graph scrolls.
///
/// **Panel.** At (`--chrome-left`, `--chrome-top`), 12 above the bottom, the layout's effective panel width; it
/// enters with a fade over `--dur-panel` and an 8 px slide from the left × `--motion` on the glide curve, and leaves
/// with a fade and the mirrored 8 px drift × `--motion` over `--dur-exit-lg` on `--ease-exit`, faded through
/// [ZsFade]. Switching the pin replaces the panel and replays the entrance. A collapsed panel shows nothing: no
/// panel, no edge.
///
/// **Edge.** A [ZsResizeEdge] on the panel's right side: 3 over the panel, 7 in the gap, along the straight part of
/// the edge (the `--radius-panel` corners left out), labelled "Panel width", a Tab stop after the panel's own
/// controls; inert during item drags.
///
/// **Flyout** (Claude's proposal; decision 16.23). While the pinned panel has no room, the controller can show it as
/// the rail's temporary flyout: the same panel at the remembered width (at least 240, at most what leaves 320 of the
/// window beside the rail, its gap and the inset), beside the rail, over the
/// graph, with no edge, in a backdrop group of its own (it may overlap the inspector) and a [TapRegion] in
/// [railGroup], so a tap outside it and the rail closes it.
class ShellPanels extends StatelessWidget {
  /// The panels of [items] for [controller]'s pin in [layout].
  const ShellPanels({
    required this.controller,
    required this.layout,
    required this.items,
    required this.railGroup,
    super.key,
  });

  /// The shell's controller; it also keeps the last panel and flyout item for their exits.
  final ShellController controller;

  /// The shell's current layout.
  final ShellLayout layout;

  /// The rail's items.
  final List<ShellRailItem> items;

  /// The tap-region group the rail shares with the flyout.
  final Object railGroup;

  @override
  Widget build(BuildContext context) {
    final ShellRailItem? pinned = _railItem(items, controller.pinnedId);
    final bool panelShown = pinned != null && !layout.collapsed;
    final bool flyoutShown = pinned != null && layout.collapsed && controller.flyoutOpen;
    if (panelShown) {
      controller.shownPanel = pinned;
    }
    if (flyoutShown) {
      controller.shownFlyout = pinned;
    }
    final ShellRailItem? panel = controller.shownPanel;
    final ShellRailItem? flyout = controller.shownFlyout;
    return FocusTraversalGroup(
      policy: IslandTraversalPolicy(),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Keyed: the edge comes and goes between the panel and the flyout (Story 11.3 review).
          if (panel != null)
            _Panel(
              key: const ValueKey<String>('panel'),
              item: panel,
              open: panelShown,
              controller: controller,
              layout: layout,
            ),
          if (panelShown) _PanelEdge(key: const ValueKey<String>('panel-edge'), controller: controller, layout: layout),
          if (flyout != null)
            _Flyout(
              key: const ValueKey<String>('flyout'),
              item: flyout,
              open: flyoutShown,
              controller: controller,
              layout: layout,
              railGroup: railGroup,
            ),
        ],
      ),
    );
  }
}

/// The pinned [item]'s panel at the layout's panel width, shown while [open] and kept for its exit.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.item,
    required this.open,
    required this.controller,
    required this.layout,
    super.key,
  });

  final ShellRailItem item;
  final bool open;
  final ShellController controller;
  final ShellLayout layout;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return Positioned(
      left: metrics.chromeLeft,
      top: metrics.chromeTop,
      bottom: metrics.chromeInset,
      width: layout.panelWidth,
      child: ZsPresence(
        open: open,
        exit: ZsMotion.of(context).durExitLg,
        builder: (context, closing) => ShellPanelMotion(
          key: ValueKey<String>(item.id),
          closing: closing,
          child: PinnedPanel(item: item, onClose: controller.unpin),
        ),
      ),
    );
  }
}

/// The pinned panel's resize edge on its right side.
class _PanelEdge extends StatelessWidget {
  const _PanelEdge({required this.controller, required this.layout, super.key});

  final ShellController controller;
  final ShellLayout layout;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return Positioned(
      left: metrics.chromeLeft + layout.panelWidth - (metrics.resizeHit - metrics.resizeHitOut),
      top: metrics.chromeTop + metrics.radiusPanel,
      bottom: metrics.chromeInset + metrics.radiusPanel,
      width: metrics.resizeHit,
      // Not a material: it fades with its group itself, its line and focus ring included (`ZsFade`).
      child: Opacity(
        opacity: ZsFade.of(context),
        child: ZsResizeEdge(
          side: ZsResizeSide.right,
          value: layout.panelWidth,
          min: metrics.panelWMin,
          max: layout.panelMax,
          defaultValue: metrics.panelW,
          label: context.l10n.panelWidth,
          identifier: 'panel-edge',
          inert: controller.itemDragging,
          onChanged: (width) => controller.panelWidth = width,
          onChangeEnd: controller.commitPanelWidth,
          onDragStart: controller.edgeDragStarted,
          onDragEnd: controller.edgeDragEnded,
        ),
      ),
    );
  }
}

/// The collapsed panel's flyout of [item] beside the rail, shown while [open] and kept for its exit; a tap outside it
/// and the rail ([railGroup]) closes it, a tap in an overlay opened from inside it does not.
class _Flyout extends StatelessWidget {
  const _Flyout({
    required this.item,
    required this.open,
    required this.controller,
    required this.layout,
    required this.railGroup,
    super.key,
  });

  final ShellRailItem item;
  final bool open;
  final ShellController controller;
  final ShellLayout layout;
  final Object railGroup;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return Positioned(
      left: metrics.chromeLeft,
      top: metrics.chromeTop,
      bottom: metrics.chromeInset,
      // The layout's panel width: while collapsed, the remembered width that leaves 320 of the window.
      width: layout.panelWidth,
      child: ZsPresence(
        open: open,
        exit: ZsMotion.of(context).durExitLg,
        builder: (context, closing) => TapRegion(
          groupId: railGroup,
          onTapOutside: (_) => controller.closeFlyout(),
          child: ZsOverlayTapGroup(
            groupId: railGroup,
            child: BackdropGroup(
              child: ShellPanelMotion(
                key: ValueKey<String>(item.id),
                closing: closing,
                child: PinnedPanel(item: item, onClose: controller.unpin, identifier: 'flyout'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The item of [items] with [id], or null.
ShellRailItem? _railItem(List<ShellRailItem> items, String? id) {
  for (final item in items) {
    if (item.id == id) {
      return item;
    }
  }
  return null;
}
