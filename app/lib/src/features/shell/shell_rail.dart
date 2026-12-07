// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'shell_controller.dart';

/// The rail (epics.md Story 11.3 item 4; DS ui_kits/desktop/chrome.jsx:140-157; kit.css:65-66): a rail island of
/// `ZsIconButton.lg` buttons, `--chrome-col` (52) wide, one per item — Bookmarks (10.14) and the Undo Timeline
/// (11.9); Workstreams is dropped (decision 16.26), and so is Reviews (decision 2026-10-31).
///
/// Each button is a Tab stop with its ring inside; it shows no tooltip — its hover preview takes that place — and
/// reports its pin as its toggled state; its identifier is `rail-<id>`. Hovering a button drives the controller's
/// hover intent; a click, ↩ or Space toggles the pin. VoiceOver reads the rail as the group "Panels".
///
/// [ShellRail.corner] is the island of the item in the window's bottom left corner: one such button, outside that group.
class ShellRail extends StatelessWidget {
  /// The rail of [items].
  const ShellRail({required this.controller, required this.items, super.key}) : _corner = false;

  /// The corner island of [item].
  ShellRail.corner({required this.controller, required ShellRailItem item, super.key})
    : items = <ShellRailItem>[item],
      _corner = true;

  /// The rail island's padding (DS components/surfaces/surfaces.css:5, `padding:5px`).
  static const double _padding = 5;

  /// The vertical centre of button [index] in the window: `--chrome-top`, the island's border and padding, the
  /// buttons and gaps above it, half a button.
  // WHY: a lookup read by other libraries (the shell places the rail's preview by it).
  // ignore: extra_lints/prefer_widget_private_members
  static double buttonCentre(ZsMetrics metrics, int index) =>
      metrics.chromeTop + cornerCentre(metrics) + index * (metrics.chromeRailBtn + ZsIslandShape.rail.gap);

  /// How far the corner button's centre is from its island's bottom edge: the border, the padding and half a button.
  // WHY: a lookup read by other libraries (the shell points the corner's preview at it).
  // ignore: extra_lints/prefer_widget_private_members
  static double cornerCentre(ZsMetrics metrics) => ZsSurface.borderWidth + _padding + metrics.chromeRailBtn / 2;

  /// The shell's controller.
  final ShellController controller;

  /// The items, top to bottom.
  final List<ShellRailItem> items;

  final bool _corner;

  @override
  Widget build(BuildContext context) {
    final island = ZsIsland(
      shape: ZsIslandShape.rail,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: ZsIslandShape.rail.gap,
        children: <Widget>[
          for (final ShellRailItem item in items)
            MouseRegion(
              onEnter: (_) => controller.railEnter(item.id),
              onExit: (_) => controller.railExit(),
              child: ZsIconButton(
                icon: item.icon,
                label: item.label,
                size: ZsIconButtonSize.lg,
                tooltip: false,
                active: controller.pinnedId == item.id,
                badge: item.badge,
                badgeTone: item.badgeTone,
                identifier: 'rail-${item.id}',
                onPressed: () => controller.activate(item.id),
              ),
            ),
        ],
      ),
    );
    return _corner
        ? island
        : Semantics(container: true, explicitChildNodes: true, label: context.l10n.railLabel, child: island);
  }
}
