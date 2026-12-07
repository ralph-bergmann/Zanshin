// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_view_model.dart';

/// The count (DS kit.css:59-60): "**N** of M" while the view shows fewer than `|all()|` changes, else "**M** changes"
/// ("**N** changes" while M is unknown); nothing without a layout. 12 px sans with tabular figures in `--text-dim`,
/// the number 600 in `--text-muted`; the tooltip "N of M changes shown" once M is known. Both have thousands separators.
class GraphCount extends StatelessWidget {
  /// The count of [model]'s layout.
  const GraphCount({required this.model, super.key});

  /// The view model.
  final GraphViewModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final int? shown = model.shown;
      if (shown == null) {
        return const SizedBox.shrink();
      }
      return _CountLabel(shown: shown, total: model.total);
    },
  );
}

/// "**N** of M" or "**M** changes" for [shown] of [total] changes, with the tooltip once [total] is known.
class _CountLabel extends StatelessWidget {
  const _CountLabel({required this.shown, required this.total});

  final int shown;
  final int? total;

  @override
  Widget build(BuildContext context) {
    // A revset naming hidden commits can show more than `all()` counts.
    final int? total = switch (this.total) {
      final int all => math.max(all, shown),
      null => null,
    };
    final ZsColors colors = ZsColors.of(context);
    final AppLocalizations strings = context.l10n;
    final TextStyle style = ZsType.body.copyWith(
      fontSize: ZsType.fsMd,
      height: 1,
      color: colors.textDim,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final TextStyle bold = style.copyWith(
      fontWeight: ZsType.fwSemibold,
      fontVariations: const <FontVariation>[FontVariation.weight(600)],
      color: colors.textMuted,
    );
    final bool filtered = total != null && shown < total;
    final int number = filtered || total == null ? shown : total;
    // The message with a marker where the bold number goes, so the translation keeps its word order.
    const marker = '\u0000'; // l10n-ignore: a placeholder marker, never shown
    final String message = filtered ? strings.graphCountFiltered(marker, total) : strings.graphCountAll(number, marker);
    final List<String> parts = message.split(marker);
    final Widget text = Padding(
      // `.zk-n{padding:0 6px 0 2px}` (DS kit.css:59).
      padding: const EdgeInsets.fromLTRB(2, 0, 6, 0),
      child: Text.rich(
        TextSpan(
          style: style,
          children: <InlineSpan>[
            for (var i = 0; i < parts.length; i++) ...<InlineSpan>[
              if (i > 0) TextSpan(text: NumberFormat.decimalPattern(strings.localeName).format(number), style: bold),
              TextSpan(text: parts[i]),
            ],
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
    return total == null ? text : ZsTooltip(message: strings.graphCountTooltip(shown, total), child: text);
  }
}
