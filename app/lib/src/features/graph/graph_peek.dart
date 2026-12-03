// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_card.dart';
import 'graph_content.dart';
import 'graph_layout.dart';
import 'hatch_swatch.dart';
import 'immutable_reason_builder.dart';
import 'immutable_reasons.dart';

/// The peek's width (DS components/overlays/overlays.css:25).
const double graphPeekWidth = 340;

/// The gap between a card and its peek, and between an affordance and its tooltip.
const double _gap = 8;

/// Where a peek of [size] goes beside [card] inside [area] (Story 10.6 item 7, Story 10.51), the first side that fits:
/// 8 px right of the card, else 8 px left of it — its top at the card's top, clamped into [area] — else 8 px above
/// it, else 8 px below it — its left at the card's left, clamped into [area]. Null when no side fits: the peek never
/// covers its card.
Offset? graphPeekPosition(Rect card, Size size, Rect area) {
  final bool tallEnough = size.height <= area.height;
  final bool wideEnough = size.width <= area.width;
  final double y = clampDouble(card.top, area.top, math.max(area.top, area.bottom - size.height));
  final double x = clampDouble(card.left, area.left, math.max(area.left, area.right - size.width));
  final double right = card.right + _gap;
  final double left = card.left - _gap - size.width;
  final double above = card.top - _gap - size.height;
  final double below = card.bottom + _gap;
  if (tallEnough && right >= area.left && right + size.width <= area.right) {
    return Offset(right, y);
  }
  if (tallEnough && left >= area.left && left + size.width <= area.right) {
    return Offset(left, y);
  }
  if (wideEnough && above >= area.top && above + size.height <= area.bottom) {
    return Offset(x, above);
  }
  if (wideEnough && below >= area.top && below + size.height <= area.bottom) {
    return Offset(x, below);
  }
  return null;
}

/// Where a tooltip of [size] goes for the affordance [target] inside [area] (Story 10.51): 8 px above the target, else
/// 8 px below it, centred on it and clamped horizontally inside [area]; null when neither fits. A tooltip never covers
/// the click target that shows it, but it may cover part of the card around it (the tag circle's covers the card's
/// bottom edge); only the large peek keeps clear of the whole card.
Offset? graphTooltipPosition(Rect target, Size size, Rect area) {
  final double x = clampDouble(
    target.center.dx - size.width / 2,
    area.left,
    math.max(area.left, area.right - size.width),
  );
  bool inside(double top) => top >= area.top && top + size.height <= area.bottom;
  final double above = target.top - _gap - size.height;
  if (inside(above)) {
    return Offset(x, above);
  }
  final double below = target.bottom + _gap;
  if (inside(below)) {
    return Offset(x, below);
  }
  return null;
}

const _minuteMs = 60000;
const _hourMs = 3600000;
const _dayMs = 86400000;

/// The parent peek's distance line (Story 10.54) from [child] to its [parent] in [layout]: "‹time› earlier · ‹N›
/// changes between them in the graph", or "… · right below" for none.
///
/// The time part comes from both committer timestamps (the layout's, else [content]'s): calendar days when the local
/// day differs, else minutes under an hour ("less than a minute earlier" for 0), else hours; it is left out when
/// either timestamp is missing or the parent is newer.
String graphParentDistance(
  AppLocalizations strings,
  GraphLayout layout,
  int child,
  int parent, {
  GraphContent? content,
}) {
  final String between = strings.parentDistanceBetween(graphCardsBetween(layout, child, parent));
  int? ts(int node) => layout.timestampOf(node) ?? content?.of(layout, node)?.timestampMs;
  final int? childMs = ts(child);
  final int? parentMs = ts(parent);
  if (childMs == null || parentMs == null || parentMs > childMs) {
    return between;
  }
  final int age = childMs - parentMs;
  final int offset = layout.utcOffsetMinutes;
  final int days =
      (graphLocalDay(childMs, utcOffsetMinutes: offset) - graphLocalDay(parentMs, utcOffsetMinutes: offset)) ~/ _dayMs;
  // The calendar day first, as the relative dates decide it: 30 minutes across midnight is a day.
  final String time = days > 0
      ? strings.parentDistanceDays(days)
      : age < _minuteMs
      ? strings.parentDistanceUnderMinute
      : age < _hourMs
      ? strings.parentDistanceMinutes(age ~/ _minuteMs)
      : strings.parentDistanceHours(age ~/ _hourMs);
  return strings.parentDistance(time, between);
}

/// The cards [layout] shows strictly between the rows of [a]'s and [b]'s cards: a folded node stands at its stack
/// card, and folded nodes are no cards.
int graphCardsBetween(GraphLayout layout, int a, int b) {
  int card(int node) => layout.isFolded(node) ? layout.stackNodeOf(layout.runOf(node)!)! : node;
  final int rowA = layout.rowOf(card(a));
  final int rowB = layout.rowOf(card(b));
  final int top = math.min(rowA, rowB);
  final int bottom = math.max(rowA, rowB);
  var count = 0;
  for (var node = 0; node < layout.nodeCount; node++) {
    if (!layout.isFolded(node)) {
      final int row = layout.rowOf(node);
      if (row > top && row < bottom) {
        count++;
      }
    }
  }
  return count;
}

/// The commit callout (Story 10.6 item 7; DS components/overlays/PeekCard.*, overlays.css:24-39) on the one menu
/// material, 340 wide, padding 12 14 10, gap 8:
/// - an immutable non-root change first shows the eyebrow: `HatchSwatch` and IMMUTABLE in `--type-caps` /
///   `--text-muted`, followed by " · ‹reason›" once an [ImmutableReasonScope] answers it (Story 11.7);
/// - the full subject, wrapped ("no description" when empty, `root()` on the root); while a non-root change's content
///   loads, one static skeleton bar in its place (Story 10.12);
/// - the description's body below it (`.zs-peek-desc`: `--fs-md`, line height 1.45, `--text-dim`, its line breaks
///   kept);
/// - the meta row: the change id (jj's prefix bold, then the rest up to max(prefix, 8), one `Text.rich`), the commit
///   id (max(prefix, 8) hex in `--text-faint` mono), the author's full name (else the email), the relative date in
///   `--text-faint` mono;
/// - the hint line: mutable "Click: details · Double-click: jj edit", immutable "Click: details", @ "Working copy (@)
///   · Click for details", the root none.
///
/// The inspector's parent peek (Story 10.54) cuts the description to [descLines], adds the [distance] line after the
/// meta row (the `history` glyph `--text-faint`, the text `--text-muted` at `--fs-id`) and puts [actions] in the hint's
/// place: the first left, the last right-aligned, on the hint's `border-top` row.
class GraphPeek extends StatelessWidget {
  /// The peek of [data] at "now" [nowMs].
  const GraphPeek({
    required this.data,
    required this.nowMs,
    this.operationId,
    this.descLines,
    this.distance,
    this.actions,
    super.key,
  });

  /// The change's facts.
  final GraphCardData data;

  /// The operation the change is shown at, for the immutable reason (Story 11.7); none without it.
  final String? operationId;

  /// "Now" for the relative date, epoch ms.
  final int nowMs;

  /// The description's most lines, then an ellipsis; all of it when null.
  final int? descLines;

  /// The distance line ([graphParentDistance]); none when null.
  final String? distance;

  /// The buttons in the hint's place; the hint when null.
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphCardData d = data;
    final String body = _peekBody(d.content);
    final String? hint = _peekHint(d, strings);
    return SizedBox(
      width: graphPeekWidth,
      child: ZsMenuMaterial(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: <Widget>[
            if (d.immutable && !d.isRoot) _PeekEyebrow(operationId: operationId, commitId: d.commitId),
            _PeekSubject(data: d),
            if (body.isNotEmpty) _PeekDescription(body: body, descLines: descLines),
            // The change's tags: the tag glyph, then the names.
            if (d.tags.isNotEmpty) _PeekTags(tags: d.tags),
            _PeekMeta(data: d, nowMs: nowMs),
            if (distance case final String line) _PeekDistance(line: line),
            if (actions case final List<Widget> buttons when buttons.isNotEmpty)
              _PeekFooter(
                // Too wide for one row (a long translation), the buttons stack, left-aligned.
                child: OverflowBar(
                  spacing: 6,
                  overflowSpacing: 6,
                  alignment: MainAxisAlignment.spaceBetween,
                  children: buttons,
                ),
              )
            else if (hint != null && actions == null)
              _PeekFooter(
                child: Text(hint, style: ZsType.meta.copyWith(color: colors.textDim)),
              ),
          ],
        ),
      ),
    );
  }
}

/// The body below the subject: the description after its first line.
String _peekBody(GraphCommitContent? content) => switch (content?.description) {
  final String text when text.contains('\n') => text.substring(text.indexOf('\n') + 1).trim(),
  _ => '',
};

/// The hint line for [d]: mutable, immutable or @; none on the root.
String? _peekHint(GraphCardData d, AppLocalizations strings) => d.isRoot
    ? null
    : d.isWorkingCopy
    ? strings.peekHintWorkingCopy
    : d.immutable
    ? strings.peekHintImmutable
    : strings.peekHintMutable;

/// The eyebrow of an immutable change: `HatchSwatch`, IMMUTABLE and " · ‹reason›" once it is known.
class _PeekEyebrow extends StatelessWidget {
  const _PeekEyebrow({required this.operationId, required this.commitId});

  final String? operationId;
  final String? commitId;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return ImmutableReasonBuilder(
      operationId: operationId,
      commitId: commitId,
      builder: (context, reason) => Row(
        spacing: 6,
        children: <Widget>[
          const HatchSwatch(),
          Flexible(
            child: Text(
              reason == null
                  ? ZsType.caps(strings.peekImmutable)
                  : strings.peekImmutableReason(ZsType.caps(strings.peekImmutable), reason),
              style: ZsType.capsLabel.copyWith(color: colors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The full subject: `root()`, the skeleton bar while the content loads, "no description", or the subject.
class _PeekSubject extends StatelessWidget {
  const _PeekSubject({required this.data});

  final GraphCardData data;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final GraphCommitContent? content = data.content;
    final TextStyle subjectStyle = ZsType.cardSubject.copyWith(
      fontSize: ZsType.fsBase,
      fontWeight: FontWeight.w600,
      fontVariations: const <FontVariation>[FontVariation.weight(600)],
      color: colors.text,
    );
    return data.isRoot
        ? Text(
            'root()', // l10n-ignore: jj's text
            style: subjectStyle.copyWith(fontFamily: ZsType.monoFamily, color: colors.textMuted),
          )
        : content == null
        // Loading (Story 10.12): one static bar in the subject's place, the card skeleton's colour and 58 %.
        ? Align(
            key: const ValueKey<String>('peek-skeleton'),
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: .58,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SizedBox(
                  height: 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.skeleton,
                      borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusXs),
                    ),
                  ),
                ),
              ),
            ),
          )
        : content.subject.isEmpty
        ? Text(
            context.l10n.cardNoDescription,
            style: subjectStyle.copyWith(fontStyle: FontStyle.italic, color: colors.textDim),
          )
        : Text(content.subject, style: subjectStyle);
  }
}

/// The description's [body], cut to [descLines] when set.
class _PeekDescription extends StatelessWidget {
  const _PeekDescription({required this.body, required this.descLines});

  final String body;
  final int? descLines;

  @override
  Widget build(BuildContext context) => Text(
    body,
    key: const ValueKey<String>('peek-description'),
    maxLines: descLines,
    overflow: descLines == null ? null : TextOverflow.ellipsis,
    style: ZsType.meta.copyWith(fontSize: ZsType.fsMd, height: 1.45, color: ZsColors.of(context).textDim),
  );
}

/// The tag glyph, then the names of [tags].
class _PeekTags extends StatelessWidget {
  const _PeekTags({required this.tags});

  final List<GraphRef> tags;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Wrap(
      key: const ValueKey<String>('peek-tags'),
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        ZanshinIcon(ZI.tag, size: ZsIconSize.sm, color: colors.textDim),
        for (final GraphRef tag in tags)
          Text(
            tag.remote == null ? tag.name : '${tag.name}@${tag.remote}',
            style: ZsType.id.copyWith(color: colors.textDim),
          ),
      ],
    );
  }
}

/// The meta row: the change id, the commit id, the author and the relative date at [nowMs].
class _PeekMeta extends StatelessWidget {
  const _PeekMeta({required this.data, required this.nowMs});

  final GraphCardData data;
  final int nowMs;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphCardData d = data;
    final GraphCommitContent? content = d.content;
    final String authorName = content?.authorName.trim() ?? '';
    final String authorEmail = content?.authorEmail.trim() ?? '';
    final String? author = authorName.isNotEmpty
        ? authorName
        : authorEmail.isEmpty
        ? null
        : authorEmail;
    final String? commitId = d.commitId;
    final int? ts = d.timestampMs;
    final TextStyle faintId = ZsType.id.copyWith(fontSize: ZsType.fsId, color: colors.textFaint);
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        _PeekChangeId(data: d),
        // A layout without commit prefixes (prefix 0) shows none: a spec recording's key stands in for its commit id.
        if (commitId != null && !d.isRoot && d.commitPrefixLength > 0)
          Text(
            commitId.substring(0, math.max(d.commitPrefixLength, 8).clamp(0, commitId.length)),
            key: const ValueKey<String>('peek-commit'),
            style: faintId,
          ),
        if (author != null)
          Text(
            author,
            style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textDim),
          ),
        if (ts != null)
          Text(
            graphRelativeDate(strings, ts, nowMs: nowMs, utcOffsetMinutes: d.utcOffsetMinutes),
            style: faintId,
          ),
      ],
    );
  }
}

/// The change id: jj's prefix bold, then the rest up to max(prefix, 8), and the offset of a divergent change.
class _PeekChangeId extends StatelessWidget {
  const _PeekChangeId({required this.data});

  final GraphCardData data;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String changeId = data.changeId;
    final int idLength = changeId.length;
    final int prefix = data.prefixLength.clamp(0, idLength);
    final int shown = math.max(prefix, 8).clamp(0, idLength);
    return Text.rich(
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
          if (data.changeOffset != null) TextSpan(text: '/${data.changeOffset}'),
        ],
      ),
    );
  }
}

/// The distance [line] after the meta row: the `history` glyph, then the text.
class _PeekDistance extends StatelessWidget {
  const _PeekDistance({required this.line});

  final String line;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Row(
      key: const ValueKey<String>('peek-distance'),
      spacing: 6,
      children: <Widget>[
        ZanshinIcon(ZI.history, size: ZsIconSize.sm, color: colors.textFaint),
        Expanded(
          child: Text(
            line,
            style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textMuted),
          ),
        ),
      ],
    );
  }
}

/// The peek's footer: [child] (the action buttons or the hint) below a `border-top`, 8 px under it.
class _PeekFooter extends StatelessWidget {
  const _PeekFooter({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: ZsColors.of(context).border)),
    ),
    child: Padding(padding: const EdgeInsets.only(top: 8), child: child),
  );
}
