// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';

/// "The graph may be out of date · live updates missed a change" (DS components/overlays/StaleNotice.{prompt.md,jsx},
/// the watcher-failed variant): the stale notice's glass pill in its slot, while the file watcher reported an error
/// and the working copy is not stale. The mark `conflict` in `--warn`, the title `--text` 500, "·" `--text-faint`,
/// the detail `--text-muted`; the watcher's [message] is the sentence's tooltip and part of the label.
///
/// Its quiet "Reload" runs [onReload], the View menu's Reload (⌘R), [busy] while it runs. Role status (a live region,
/// announced when it appears); the button is its Tab stop. The shell's slot positions it and fades it in.
class GraphOutOfDateNotice extends StatelessWidget {
  /// A notice for the watcher error [message].
  const GraphOutOfDateNotice({required this.message, required this.onReload, this.busy = false, super.key});

  /// The watcher's error.
  final String message;

  /// Reads the project and the graph again and asks the remotes what changed there.
  final VoidCallback? onReload;

  /// Whether the reload runs.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final AppLocalizations strings = context.l10n;
    final String title = strings.outOfDateTitle;
    final String detail = strings.outOfDateDetail;
    return Semantics(
      container: true,
      liveRegion: true,
      identifier: 'graph-out-of-date',
      label: '$title · $detail. $message',
      child: SizedBox(
        height: metrics.controlXl,
        child: ZsGlass(
          radius: metrics.radiusPill,
          padding: const EdgeInsets.only(left: 16, right: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: ExcludeSemantics(
                  child: ZsTooltip(
                    message: message,
                    child: _OutOfDateSentence(title: title, detail: detail),
                  ),
                ),
              ),
              // The gap plus the button's own 4 px margin, as in the stale notice.
              const SizedBox(width: 13),
              ZsTooltip(
                message: strings.graphReloadTooltip,
                shortcut: '⌘R',
                child: ZsButton(
                  label: strings.outOfDateReload,
                  icon: ZI.reload,
                  size: ZsButtonSize.md,
                  busy: busy,
                  onPressed: onReload,
                  identifier: 'graph-out-of-date.reload',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mark, [title], "·" and the ellipsized [detail] in one row.
class _OutOfDateSentence extends StatelessWidget {
  const _OutOfDateSentence({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    const gap = SizedBox(width: 9);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ZanshinIcon(ZI.conflict, size: ZsIconSize.md, color: colors.warn),
        gap,
        Text(
          title,
          style: ZsType.control.copyWith(color: colors.text, fontWeight: ZsType.fwMedium),
        ),
        gap,
        Text('·', style: ZsType.control.copyWith(color: colors.textFaint)),
        gap,
        Flexible(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ZsType.control.copyWith(color: colors.textMuted),
          ),
        ),
      ],
    );
  }
}
