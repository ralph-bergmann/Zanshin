// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show Change, ShowEntry;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_card.dart';
import 'graph_content.dart';
import 'graph_gaps.dart';
import 'graph_layout.dart';

/// The gap callout's width (design/graph.css:317).
const double graphGapCalloutWidth = 320;

/// Where a gap callout of [size] goes for the target [point] inside [area] (Story 10.19): its top-left 18 px right of
/// the point and 22 px above it, flipped to the point's left when it would cross [area]'s right edge; clamped inside
/// [area]. It draws no arrow (item I1), so a flip only mirrors its x.
Offset graphGapCalloutPosition(Offset point, Size size, Rect area) {
  final bool flipped = point.dx + 18 + size.width > area.right;
  final double x = flipped ? point.dx - 18 - size.width : point.dx + 18;
  final double y = point.dy - 22;
  return Offset(
    clampDouble(x, area.left, math.max(area.left, area.right - size.width)),
    clampDouble(y, area.top, math.max(area.top, area.bottom - size.height)),
  );
}

/// The node whose commit a gap of [node] leaves from: a stack node's oldest member.
int graphGapCommitNode(GraphLayout layout, int node) =>
    layout.isStackNode(node) ? layout.runMembersOf(layout.runOf(node)!).first : node;

/// Reads `jj show` of [commitId].
typedef GraphShowChange = Future<ShowEntry> Function(String commitId);

/// A stub [gap]'s hidden parents' change ids in [layout]: one [show] of its commit, keeping the parents whose commit
/// [layout] does not show.
Future<List<String>> graphGapHiddenParents(
  GraphLayout layout,
  GraphGap gap,
  GraphShowChange show,
) {
  final int commit = graphGapCommitNode(layout, gap.node);
  final Future<List<String>> hidden = show(layout.commitIdOf(commit)).then(
    (entry) {
      final Change(:List<String> parents, :List<String> parentCommitIds) = entry.change;
      return <String>[
        for (var i = 0; i < parents.length; i++)
          if (layout.indexOfCommitId(parentCommitIds[i]) == null) parents[i],
      ];
    },
  );
  // A failed read shows no rows; the future's error is consumed here.
  unawaited(hidden.then((_) {}, onError: (Object _) {}));
  return hidden;
}

/// The gap callout (Story 10.19; design/graph-gaps.jsx:159-193, without the count) on the one menu material, no
/// arrow: the title per kind; the chain — the child's row (its change id with jj's prefix bold, max(prefix, 8)
/// characters, its subject, the member count of a stack), the glyph with "Hidden commits" or "Older history not
/// shown", then the shown ancestors' rows, or for a Missing edge the hidden parents' ids ([hidden], a skeleton while
/// it loads) with "parent, not in revset"; the description; "Show in `all()`" with its hint.
class GraphGapCallout extends StatelessWidget {
  /// The callout of [gap] in [layout].
  const GraphGapCallout({required this.layout, required this.gap, this.content, this.hidden, this.onShow, super.key});

  /// The layout shown.
  final GraphLayout layout;

  /// The gap.
  final GraphGap gap;

  /// The rows' content cache (Story 10.11).
  final GraphContent? content;

  /// A Missing edge's hidden parents, from one [graphGapHiddenParents] read per open; null shows none.
  final Future<List<String>>? hidden;

  /// "Show in `all()`"; null disables it.
  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return SizedBox(
      width: graphGapCalloutWidth,
      child: ZsMenuMaterial(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: <Widget>[
            Text(
              switch (gap.kind) {
                GraphGapKind.indirect => strings.gapTitleIndirect,
                GraphGapKind.hiddenMerge => strings.gapTitleHiddenMerge,
                GraphGapKind.missing => strings.gapTitleMissing,
              },
              style: ZsType.cardSubject.copyWith(
                fontSize: ZsType.fsBase,
                fontWeight: FontWeight.w600,
                fontVariations: const <FontVariation>[FontVariation.weight(600)],
                color: colors.text,
              ),
            ),
            _Chain(layout: layout, gap: gap, content: content, hidden: hidden),
            Text(
              switch (gap.kind) {
                GraphGapKind.indirect => strings.gapDescIndirect,
                GraphGapKind.hiddenMerge => strings.gapDescHiddenMerge,
                GraphGapKind.missing => strings.gapDescMissing,
              },
              style: ZsType.meta.copyWith(fontSize: ZsType.fsMd, height: 1.45, color: colors.textDim),
            ),
            _ShowAll(onShow: onShow),
          ],
        ),
      ),
    );
  }
}

/// The callout's chain between two rules: the child's row, the glyph with its caption, then the shown ancestors'
/// rows or a stub's hidden parents.
class _Chain extends StatelessWidget {
  const _Chain({required this.layout, required this.gap, required this.content, required this.hidden});

  final GraphLayout layout;
  final GraphGap gap;
  final GraphContent? content;
  final Future<List<String>>? hidden;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final TextStyle mid = ZsType.code.copyWith(fontSize: ZsType.fsSm, height: 1.2, color: colors.textDim);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: <Widget>[
            _NodeRow(layout: layout, node: gap.node, content: content),
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Row(
                spacing: 8,
                children: <Widget>[
                  CustomPaint(
                    size: const Size(16, 22),
                    painter: _GlyphPainter(stub: gap.isStub, line: colors.edge, cut: colors.textFaint),
                  ),
                  Text(gap.isStub ? strings.gapOlderHistory : strings.gapHiddenCommits, style: mid),
                ],
              ),
            ),
            if (gap.isStub)
              _HiddenParents(hidden: hidden)
            else
              for (final int edge in gap.edges) _NodeRow(layout: layout, node: layout.parentOf(edge), content: content),
          ],
        ),
      ),
    );
  }
}

/// A stub's hidden parents' rows, a skeleton while [hidden] loads.
class _HiddenParents extends StatelessWidget {
  const _HiddenParents({required this.hidden});

  final Future<List<String>>? hidden;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
    future: hidden,
    builder: (context, snapshot) {
      if (hidden != null && snapshot.connectionState != ConnectionState.done) {
        return const _SkeletonRow(key: ValueKey<String>('gap-callout-skeleton'));
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[for (final String id in snapshot.data ?? const <String>[]) _HiddenRow(id: id)],
      );
    },
  );
}

/// "Show in `all()`" with its hint.
class _ShowAll extends StatelessWidget {
  const _ShowAll({required this.onShow});

  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        ZsButton(
          label: strings.gapShowIn('all()'), // l10n-ignore: jj revset
          onPressed: onShow,
          identifier: 'graph-gap-show-all',
        ),
        Text(
          strings.gapShowInHint,
          style: ZsType.meta.copyWith(fontSize: ZsType.fsSm, color: ZsColors.of(context).textDim),
        ),
      ],
    );
  }
}

/// A shown node's row: its id, subject and, for a stack, its member count (the newest member's facts).
class _NodeRow extends StatelessWidget {
  const _NodeRow({required this.layout, required this.node, required this.content});

  final GraphLayout layout;
  final int node;
  final GraphContent? content;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final int? run = layout.isStackNode(node) ? layout.runOf(node) : null;
    final List<int>? members = run == null ? null : layout.runMembersOf(run);
    final d = GraphCardData.of(layout, members?.last ?? node, content: content);
    final String changeId = d.changeId;
    final int idLength = changeId.length;
    final int prefix = d.prefixLength.clamp(0, idLength);
    final int shown = math.max(prefix, 8).clamp(0, idLength);
    final String subject = d.content?.subject ?? '';
    return SizedBox(
      height: 22,
      child: Row(
        spacing: 8,
        children: <Widget>[
          Text.rich(
            TextSpan(
              style: ZsType.id.copyWith(color: colors.textDim),
              children: <InlineSpan>[
                TextSpan(
                  text: changeId.substring(0, prefix),
                  style: ZsType.id.copyWith(
                    fontWeight: FontWeight.w700,
                    fontVariations: const <FontVariation>[FontVariation.weight(700)],
                    color: colors.text,
                  ),
                ),
                TextSpan(text: changeId.substring(prefix, shown)),
              ],
            ),
          ),
          Expanded(
            child: Text(
              subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.meta.copyWith(fontSize: ZsType.fsMd, color: colors.text),
            ),
          ),
          if (members != null)
            Text(
              '${members.length}',
              style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textMuted),
            ),
        ],
      ),
    );
  }
}

/// A hidden parent's row: its change id, max(8) characters without a bold prefix (its prefix length is unknown).
class _HiddenRow extends StatelessWidget {
  const _HiddenRow({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return SizedBox(
      height: 22,
      child: Row(
        spacing: 8,
        children: <Widget>[
          Text(id.substring(0, math.min(8, id.length)), style: ZsType.id.copyWith(color: colors.textDim)),
          Expanded(
            child: Text(
              context.l10n.gapParentNotInRevset,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.meta.copyWith(fontSize: ZsType.fsMd, fontStyle: FontStyle.italic, color: colors.textFaint),
            ),
          ),
        ],
      ),
    );
  }
}

/// A hidden parents' row while `jj show` loads.
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 22,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 140,
        height: 9,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ZsColors.of(context).skeleton,
            borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusXs),
          ),
        ),
      ),
    ),
  );
}

/// The chain's glyph: a dashed line with the `//`, or an end stub's lead and `//`.
class _GlyphPainter extends CustomPainter {
  _GlyphPainter({required this.stub, required this.line, required this.cut});

  final bool stub;
  final Color line;
  final Color cut;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = line;
    final double x = size.width / 2;
    if (stub) {
      canvas
        ..drawLine(Offset(x, 1), Offset(x, 4), paint)
        ..drawLine(Offset(x, 9), Offset(x, 10), paint);
      graphPaintGapCuts(canvas, Offset(x, 14), cut);
    } else {
      canvas
        ..drawLine(Offset(x, 0), Offset(x, 3), paint)
        ..drawLine(Offset(x, 19), Offset(x, 22), paint);
      graphPaintGapCuts(canvas, Offset(x, 11), cut);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      stub != oldDelegate.stub || line != oldDelegate.line || cut != oldDelegate.cut;
}
