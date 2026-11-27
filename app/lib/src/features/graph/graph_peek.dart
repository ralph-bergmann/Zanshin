// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_card.dart';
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

/// Where a tooltip of [size] goes for the affordance [target] on [card] inside [area] (Story 10.51): 8 px above the
/// card and the target, else 8 px below them, centred on the target and clamped horizontally inside [area]. Null when
/// neither fits: the tooltip never covers its card.
Offset? graphTooltipPosition(Rect target, Rect card, Size size, Rect area) {
  final Rect span = card.expandToInclude(target);
  final double x = clampDouble(
    target.center.dx - size.width / 2,
    area.left,
    math.max(area.left, area.right - size.width),
  );
  bool inside(double top) => top >= area.top && top + size.height <= area.bottom;
  final double above = span.top - _gap - size.height;
  if (inside(above)) {
    return Offset(x, above);
  }
  final double below = span.bottom + _gap;
  if (inside(below)) {
    return Offset(x, below);
  }
  return null;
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
class GraphPeek extends StatelessWidget {
  /// The peek of [data] at "now" [nowMs].
  const GraphPeek({required this.data, required this.nowMs, this.operationId, super.key});

  /// The change's facts.
  final GraphCardData data;

  /// The operation the change is shown at, for the immutable reason (Story 11.7); none without it.
  final String? operationId;

  /// "Now" for the relative date, epoch ms.
  final int nowMs;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final GraphCardData d = data;
    final GraphCommitContent? content = d.content;
    final TextStyle subjectStyle = ZsType.cardSubject.copyWith(
      fontSize: ZsType.fsBase,
      fontWeight: FontWeight.w600,
      fontVariations: const <FontVariation>[FontVariation.weight(600)],
      color: colors.text,
    );
    final Widget subject = d.isRoot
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
            strings.cardNoDescription,
            style: subjectStyle.copyWith(fontStyle: FontStyle.italic, color: colors.textDim),
          )
        : Text(content.subject, style: subjectStyle);
    final int idLength = d.changeId.length;
    final int prefix = d.prefixLength.clamp(0, idLength);
    final int shown = math.max(prefix, 8).clamp(0, idLength);
    final String authorName = content?.authorName.trim() ?? '';
    final String authorEmail = content?.authorEmail.trim() ?? '';
    final String? author = authorName.isNotEmpty
        ? authorName
        : authorEmail.isEmpty
        ? null
        : authorEmail;
    // The body below the subject: the description after its first line.
    final String body = switch (content?.description) {
      final String text when text.contains('\n') => text.substring(text.indexOf('\n') + 1).trim(),
      _ => '',
    };
    final String? commitId = d.commitId;
    final int? ts = d.timestampMs;
    final TextStyle meta = ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textDim);
    final TextStyle faintId = ZsType.id.copyWith(fontSize: ZsType.fsId, color: colors.textFaint);
    final String? hint = d.isRoot
        ? null
        : d.isWorkingCopy
        ? strings.peekHintWorkingCopy
        : d.immutable
        ? strings.peekHintImmutable
        : strings.peekHintMutable;
    return SizedBox(
      width: graphPeekWidth,
      child: ZsMenuMaterial(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: <Widget>[
            if (d.immutable && !d.isRoot)
              ImmutableReasonBuilder(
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
              ),
            subject,
            if (body.isNotEmpty)
              Text(
                body,
                key: const ValueKey<String>('peek-description'),
                style: ZsType.meta.copyWith(fontSize: ZsType.fsMd, height: 1.45, color: colors.textDim),
              ),
            // The change's tags (Story 10.45): the tag glyph, then the names.
            if (d.tags.isNotEmpty)
              Wrap(
                key: const ValueKey<String>('peek-tags'),
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ZanshinIcon(ZI.tag, size: ZsIconSize.sm, color: colors.textDim),
                  for (final GraphRef tag in d.tags)
                    Text(
                      tag.remote == null ? tag.name : '${tag.name}@${tag.remote}',
                      style: ZsType.id.copyWith(color: colors.textDim),
                    ),
                ],
              ),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text.rich(
                  TextSpan(
                    style: ZsType.id.copyWith(color: colors.textDim),
                    children: <InlineSpan>[
                      TextSpan(
                        text: d.changeId.substring(0, prefix),
                        style: ZsType.id.copyWith(
                          fontWeight: FontWeight.w700,
                          fontVariations: const <FontVariation>[FontVariation.weight(700)],
                          color: colors.text,
                        ),
                      ),
                      TextSpan(text: d.changeId.substring(prefix, shown)),
                      if (d.changeOffset != null) TextSpan(text: '/${d.changeOffset}'),
                    ],
                  ),
                ),
                // A recording carries no commit ids (prefix 0): its key stands in, so nothing shows.
                if (commitId != null && !d.isRoot && d.commitPrefixLength > 0)
                  Text(
                    commitId.substring(0, math.max(d.commitPrefixLength, 8).clamp(0, commitId.length)),
                    key: const ValueKey<String>('peek-commit'),
                    style: faintId,
                  ),
                if (author != null) Text(author, style: meta),
                if (ts != null)
                  Text(
                    graphRelativeDate(strings, ts, nowMs: nowMs, utcOffsetMinutes: d.utcOffsetMinutes),
                    style: faintId,
                  ),
              ],
            ),
            if (hint != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(hint, style: ZsType.meta.copyWith(color: colors.textDim)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
