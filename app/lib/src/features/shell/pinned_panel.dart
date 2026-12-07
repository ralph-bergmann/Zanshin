// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'shell_controller.dart';

/// A rail item's panel: the panel island (strong glass, clipped) with the header — the icon at lg in
/// `--text-muted`, the title in `--type-panel-title`, the sm close button "Close", padding 14 12 12 16, gap 8 (DS
/// ui_kits/desktop/kit.css:84-86) — over the item's body in a scroll area, 10 above the bottom (kit.css:87).
///
/// VoiceOver reads it as a live region named after the item, so pinning announces it (DS
/// components/surfaces/Callout.prompt.md:11).
// WHY: Flutter needs a State for the body's ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class PinnedPanel extends StatefulWidget {
  /// The panel of [item]; [onClose] unpins it.
  const PinnedPanel({required this.item, required this.onClose, this.identifier = 'panel', super.key});

  /// `padding:14px 12px 12px 16px` (DS ui_kits/desktop/kit.css:84).
  static const _header = EdgeInsets.fromLTRB(16, 14, 12, 12);

  /// `padding-bottom:10px` (DS ui_kits/desktop/kit.css:87).
  static const _body = EdgeInsets.only(bottom: 10);

  /// The item.
  final ShellRailItem item;

  /// Runs on the close button.
  final VoidCallback onClose;

  /// The prefix of the panel's identifiers: `<identifier>-close`, `<identifier>-body`.
  final String identifier;

  @override
  State<PinnedPanel> createState() => _PinnedPanelState();
}

class _PinnedPanelState extends State<PinnedPanel> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShellRailItem item = widget.item;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: item.label,
      child: ZsIsland(
        shape: ZsIslandShape.panel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _PanelHeader(item: item, identifier: widget.identifier, onClose: widget.onClose),
            Expanded(
              child: ZsScrollArea(
                controller: _scroll,
                label: item.label,
                identifier: '${widget.identifier}-body',
                child: item.scrolls
                    ? PrimaryScrollController(controller: _scroll, child: item.panel)
                    : SingleChildScrollView(controller: _scroll, padding: PinnedPanel._body, child: item.panel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The panel's header: [item]'s icon, title and action, and the close button that runs [onClose].
class _PanelHeader extends StatelessWidget {
  const _PanelHeader({required this.item, required this.identifier, required this.onClose});

  final ShellRailItem item;

  /// The prefix of the close button's identifier.
  final String identifier;

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    return Padding(
      padding: PinnedPanel._header,
      child: Row(
        spacing: metrics.space2,
        children: <Widget>[
          ZanshinIcon(item.icon, size: ZsIconSize.lg, color: colors.textMuted),
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.panelTitle.copyWith(color: colors.text),
            ),
          ),
          ?item.panelAction,
          ZsIconButton(
            icon: ZI.close,
            label: context.l10n.panelClose,
            size: ZsIconButtonSize.sm,
            identifier: '$identifier-close',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
