// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, clampDouble;
import 'package:flutter/gestures.dart'
    show DragStartDetails, PanGestureRecognizer, PointerDeviceKind, kPrecisePointerHitSlop;
import 'package:flutter/rendering.dart' show SelectionRegistrar;
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffLayoutSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../window/installed_code_fonts.dart' show CodeStyleScope;
import 'diff_change_row_selection.dart';
import 'diff_selection_scope.dart' show diffSelectionOf, emptyLineStandIn;
import 'diff_side_text_viewport.dart';
import 'diff_text_lead.dart';
import 'diff_word_marks.dart';
import 'graph_drag.dart' show GraphLiftedPainter, graphLiftedOpacity;
import 'hatch_swatch.dart';
import 'inspector_check.dart';
import 'inspector_check_reveal.dart';
import 'inspector_diff_view.dart';
import 'inspector_flat_button.dart';

/// Whether a part of a diff is picked.
typedef HunkPartPicked = bool Function(HunkKey part);

/// Opens part of the unchanged [gap] as [how] says.
typedef DiffGapExpandCallback = void Function(DiffUnchangedRow gap, DiffGapExpand how);

/// A right-click on a diff line: its new-side number [line] and the pointer's [global] position.
typedef DiffLineMenuRequest = void Function(int line, Offset global);

/// One hunk (DS components/content/DiffHunk): its color-words lines (Story 5.10), unified (a left and a right
/// line-number column) or side by side (two clipped cells per row, each with its number, whole lines rebuilt by
/// [pairSideBySide]), with no header (Story 10.43). In both layouts the rows stay in view and each line's text scrolls
/// sideways inside its clipped slot with the file's horizontal scroll ([pin]); unified, the numbers (and the part
/// gutter) stand left of the slot on an opaque backing (the well colour plus the line's fill). Story 10.32: a line's
/// changed words carry [DiffWordMarks] in both layouts.
///
/// Parts (Stories 10.38, 10.43; design calm-study.css): with [partPicked], every part of the hunk ([hunkPartOf], or
/// [parts]) gets one 13 px checkbox in a 22 px gutter before the numbers (side by side: leading the row), on the part's
/// first shown row. Left of the gutter each part's rows carry its grip strip (DS DiffHunk.prompt.md, Hunk Grip Study): a
/// 2 px pick column, `--accent-line` on a (partly) picked part, and an 8 px grip column. The pointer on a part's rows
/// ([hotPart]) lights its strip, on the strip itself ([gripPart]) more; a press on the strip drags the part
/// ([partSource]). The checkbox only picks.
///
/// Story 10.41 (design `Whitespace Study.html`): it shows [rows] ([diffBlockRows]; [exactRows] without them). A
/// whitespace-only line shows with jj's marks, nothing is dimmed. Gap rows (Story 10.43, calm-study.css `.cs-gap`) are a
/// 26 px `--fl-hover` band: an empty gutter (but a fold's part checkbox), the arrow columns, the text in
/// `--text-faint`, then its button. A [DiffUnchangedRow] reads "N unchanged lines"; while the code pane is revealed
/// ([InspectorCheckReveal]) and [onExpand] is set, ↕ (at most [diffGapStep] lines) or ↓ (not on the top gap), ↑ (not
/// on the bottom gap) and Show all open its lines. A [DiffGapRow] has empty arrow columns and its Show / Hide pill
/// (while revealed); closed, a whitespace-only part's run is its hatched fold row, "⋯ N lines changed whitespace only"
/// with the same Show, and the part's checkbox in the gutter while picks are possible (open, the band, still hatched,
/// with the checkbox).
class InspectorDiffHunk extends StatelessWidget {
  /// [hunk] in [layout].
  const InspectorDiffHunk({
    required this.hunk,
    required this.layout,
    required this.pin,
    this.rows,
    this.parts,
    this.onGapToggled,
    this.onExpand,
    this.reading = const <int>{},
    this.wordMarks = true,
    this.partPicked,
    this.onPartToggled,
    this.hotPart,
    this.onHotPart,
    this.gripPart,
    this.onGripPart,
    this.onLineMenu,
    this.partSource,
    this.lifted,
    super.key,
  });

  /// The part gutter's width (design inspector-study.css:170).
  static const double _gutter = 22;

  /// The grip strip's width (DS content.css `.zs-diff-grip`): unified it fills the number group's 10 px padding.
  static const double _grip = 10;

  /// The height of a gap row.
  static const double _gapHeight = 26;

  /// The opaque base of every unified number group's backing: the well colour on the solid window fill, so the group
  /// looks the same over any well in either theme.
  static Color _numbersBase(ZsColors colors) => Color.alphaBlend(colors.codeBg, colors.flBgSolid);

  /// The width of a gap row's arrow columns: [numbers], the number columns they stand over, and at least two arrow
  /// buttons wide when the diff can open gaps ([arrows]) — on every gap row of it, so their texts line up.
  static double _arrowWidth(double numbers, {required bool arrows}) => arrows ? math.max(numbers, 2 * 24 + 4) : numbers;

  /// A gap row's band (design calm-study.css `.cs-gap`): 26 px of `--fl-hover` between two faint lines.
  static BoxDecoration _band(ZsColors colors) {
    final Color border = colors.flBorder;
    return BoxDecoration(
      color: colors.flHover,
      border: Border.symmetric(
        horizontal: BorderSide(color: border.withValues(alpha: border.a * .6)),
      ),
    );
  }

  /// Whether [gap] shows as its part's hatched fold row: a closed whitespace-only part.
  static bool _folded(DiffGapRow gap) => gap.part != null && !gap.open;

  /// Wraps a part's grip strip as a drag source of its sections (Story 10.27); null: the strip does not drag.
  final InspectorPartSource? partSource;

  /// Whether a diff drag carries the hunk's sections (Story 10.27): the hunk at .38 with a 1.5 px dashed
  /// `--accent-line` outline 1.5 px inside (DS content.css:111); null: never.
  final InspectorHunkLifted? lifted;

  /// Opens part of an unchanged gap; null: gap rows show their count only.
  final DiffGapExpandCallback? onExpand;

  /// The unchanged gaps being read, by [DiffUnchangedRow.key]: their controls do nothing meanwhile.
  final Set<int> reading;

  /// The part whose rows the pointer is on: its grip strip lights up.
  final int? hotPart;

  /// Reports the part of the row the pointer enters (null: a row of none), and null when it leaves the hunk.
  final ValueChanged<int?>? onHotPart;

  /// The part whose grip strip the pointer is on: its strip lights up more.
  final int? gripPart;

  /// Reports the part whose grip strip the pointer enters, and null when it leaves.
  final ValueChanged<int?>? onGripPart;

  /// A right-click on a line (Story 10.39): its new-side number ([diffNewLineOf]) and the pointer; null: none.
  final DiffLineMenuRequest? onLineMenu;

  /// The hunk.
  final Hunk hunk;

  /// What it shows; null: every line as it is.
  final List<DiffRow>? rows;

  /// Its pickable parts ([DiffBlock.parts]), each one or more of its sections that pick together; null: one part per
  /// section.
  final List<List<HunkKey>>? parts;

  /// Opens or closes a gap, by its [DiffGapRow.key].
  final ValueChanged<int>? onGapToggled;

  /// Whether changed words inside a line get their fill ([InspectorDiffView.wordMarks]).
  final bool wordMarks;

  /// Unified or side by side.
  final DiffLayoutSetting layout;

  /// The file's number columns and its horizontal scroll.
  final DiffPin pin;

  /// Whether a part is picked; null: no part checkboxes.
  final HunkPartPicked? partPicked;

  /// Toggles a part's pick.
  final ValueChanged<HunkKey>? onPartToggled;

  int get _partCount => parts?.length ?? hunk.sections.length;

  List<DiffRow> get _rows => rows ?? exactRows(hunk);

  /// Whether a folded row carries its part's checkbox.
  bool get _foldPicks => partPicked != null;

  /// Whether the hunk shows its parts: picks are possible and it has any.
  bool get _parts => partPicked != null && _partCount > 0;

  /// Its part picks.
  _HunkPicks get _picks => _HunkPicks(
    hunk: hunk,
    parts: parts,
    partPicked: partPicked,
    onPartToggled: onPartToggled,
    showsParts: _parts,
    foldPicks: _foldPicks,
  );

  @override
  Widget build(BuildContext context) {
    final bool up = lifted?.call(hunk.sections) ?? false;
    final ZsMotion motion = ZsMotion.of(context);
    // Always the same tree: a drag starting must not remount the strip it starts from.
    return MouseRegion(
      onExit: (_) => onHotPart?.call(null),
      child: AnimatedOpacity(
        opacity: up ? graphLiftedOpacity : 1,
        duration: motion.durHover,
        curve: motion.easeState,
        child: CustomPaint(
          foregroundPainter: up ? GraphLiftedPainter(color: ZsColors.of(context).accentLine) : null,
          child: layout == DiffLayoutSetting.unified ? _UnifiedHunk(view: this) : _SideBySideHunk(view: this),
        ),
      ),
    );
  }
}

/// Wraps a part's grip [strip] as a drag source of the part's [sections], its hunk's `Hunk.symbol` the [symbol]
/// (Story 10.27).
typedef InspectorPartSource = Widget Function(List<HunkKey> sections, String? symbol, Widget strip);

/// Whether a diff drag carries any of a hunk's [sections] (Story 10.27).
typedef InspectorHunkLifted = bool Function(List<HunkKey> sections);

/// The part picks of an [InspectorDiffHunk]: the sections each part ties, its pick and its toggle, and which rows lead
/// with the part gutter.
class _HunkPicks {
  const _HunkPicks({
    required this.hunk,
    required this.parts,
    required this.partPicked,
    required this.onPartToggled,
    required this.showsParts,
    required this.foldPicks,
  });

  /// The hunk.
  final Hunk hunk;

  /// Its pickable parts; null: one part per section.
  final List<List<HunkKey>>? parts;

  /// Whether a part is picked; null: no part checkboxes.
  final HunkPartPicked? partPicked;

  /// Toggles a part's pick.
  final ValueChanged<HunkKey>? onPartToggled;

  /// Whether the hunk shows its parts.
  final bool showsParts;

  /// Whether a folded row carries its part's checkbox.
  final bool foldPicks;

  /// The sections of [part].
  List<HunkKey> sectionsOf(int part) => parts?[part] ?? <HunkKey>[hunk.sections[part]];

  /// [part]'s pick: all its sections, none, or null for some.
  bool? stateOf(int part) {
    final List<HunkKey> keys = sectionsOf(part);
    final int n = keys.where(partPicked!).length;
    return n == 0 ? false : (n == keys.length ? true : null);
  }

  /// Toggles [part] as a hunk toggles: all picked → none, else → all.
  void toggle(int part) {
    final bool pick = !(stateOf(part) ?? false);
    for (final HunkKey key in sectionsOf(part)) {
      if (partPicked!(key) != pick) {
        onPartToggled?.call(key);
      }
    }
  }

  /// Whether rows lead with the part gutter: the hunk shows its parts, or a whitespace-only part takes a pick.
  bool hasGutter(List<DiffRow> rows) =>
      showsParts || (foldPicks && rows.any((row) => row is DiffGapRow && row.part != null));
}

/// A hunk row, built with its grip strip.
typedef _RowBuild = Widget Function(Widget grip);

/// The rows of [view] from [builds], each given its grip strip, in order; [parts] holds each row's part (null for a row
/// of none). A part's strip shows only while picks are possible.
class _Rows extends StatelessWidget {
  const _Rows({required this.view, required this.parts, required this.builds, super.key});

  final InspectorDiffHunk view;
  final List<int?> parts;
  final List<_RowBuild> builds;

  @override
  Widget build(BuildContext context) {
    final picks = view.partPicked != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < builds.length; i++)
          _RowHover(
            view: view,
            part: picks ? parts[i] : null,
            child: builds[i](
              picks && parts[i] != null
                  ? _Grip(
                      view: view,
                      part: parts[i]!,
                      // Each part's run of rows rounds its grip column at its ends.
                      first: i == 0 || parts[i - 1] != parts[i],
                      last: i == parts.length - 1 || parts[i + 1] != parts[i],
                    )
                  : const SizedBox(width: InspectorDiffHunk._grip),
            ),
          ),
      ],
    );
  }
}

/// A row of [part] (null: of none) reporting the pointer entering it as its part's hover, while picks are possible.
class _RowHover extends StatelessWidget {
  const _RowHover({required this.view, required this.part, required this.child});

  final InspectorDiffHunk view;
  final int? part;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<int?>? onHot = view.onHotPart;
    return view.partPicked == null || onHot == null ? child : MouseRegion(onEnter: (_) => onHot(part), child: child);
  }
}

/// [part]'s grip strip on one of its rows (DS content.css `.zs-diff-grip`): a 2 px pick column, then an 8 px grip column
/// rounded 3 px at the ends of the part's run ([first], [last]). Picked, the pick column is `--accent-line`; the pointer
/// on the part lights the unpicked columns at 38 %, on the strip at 66 %. A press drags the part
/// ([InspectorDiffHunk.partSource]); VoiceOver skips it, the checkbox picks.
class _Grip extends StatelessWidget {
  const _Grip({required this.view, required this.part, required this.first, required this.last});

  final InspectorDiffHunk view;
  final int part;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final Color accent = ZsColors.of(context).accentLine;
    final double alpha = accent.a;
    final _HunkPicks picks = view._picks;
    final bool picked = picks.stateOf(part) ?? true;
    final Color lit = view.gripPart == part
        ? accent.withValues(alpha: alpha * .66)
        : view.hotPart == part
        ? accent.withValues(alpha: alpha * .38)
        : accent.withValues(alpha: 0);
    const corner = Radius.circular(3);
    final InspectorPartSource? source = view.partSource;
    final ValueChanged<int?>? onGrip = view.onGripPart;
    final Widget strip = MouseRegion(
      key: const ValueKey<String>('inspector-part-grip'),
      cursor: source == null ? MouseCursor.defer : SystemMouseCursors.grab,
      onEnter: (_) => onGrip?.call(part),
      onExit: (_) => onGrip?.call(null),
      child: ExcludeSemantics(
        child: SizedBox(
          width: InspectorDiffHunk._grip,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 2,
                child: ColoredBox(key: const ValueKey<String>('inspector-grip-pick'), color: picked ? accent : lit),
              ),
              Expanded(
                child: DecoratedBox(
                  key: const ValueKey<String>('inspector-grip-handle'),
                  decoration: BoxDecoration(
                    color: lit,
                    borderRadius: BorderRadius.only(
                      topRight: first ? corner : Radius.zero,
                      bottomRight: last ? corner : Radius.zero,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return source?.call(picks.sectionsOf(part), view.hunk.symbol, strip) ?? strip;
  }
}

/// [child] answering a right-click as [line]'s, when [view] has a line menu.
class _MenuOn extends StatelessWidget {
  const _MenuOn({required this.view, required this.line, required this.child});

  final InspectorDiffHunk view;
  final HunkLine line;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final DiffLineMenuRequest? onLineMenu = view.onLineMenu;
    return onLineMenu == null
        ? child
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapUp: (details) => onLineMenu(diffNewLineOf(view.hunk, line), details.globalPosition),
            child: child,
          );
  }
}

/// [part]'s checkbox: three-state over its sections when they are tied ([InspectorDiffHunk.parts]).
class _PartBox extends StatelessWidget {
  const _PartBox({required this.view, required this.part});

  final InspectorDiffHunk view;
  final int part;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final _HunkPicks picks = view._picks;
    final List<HunkKey> keys = picks.sectionsOf(part);
    final bool? on = picks.stateOf(part);
    // The part's 1-based lines on the new side; a pure deletion has none there, so its old side.
    final bool newSide = keys.any((key) => key.newCount > 0);
    final spans = <(int, int)>[
      for (final HunkKey key in keys)
        if (!newSide) (key.oldStart, key.oldCount) else if (key.newCount > 0) (key.newStart, key.newCount),
    ];
    final int start = spans.map((span) => span.$1).reduce(math.min);
    final int end = spans.map((span) => span.$1 + span.$2).reduce(math.max);
    final int count = spans.fold(0, (sum, span) => sum + span.$2);
    return Center(
      child: InspectorCheck(
        value: on,
        child: ZsCheckbox(
          value: on,
          tristate: view.parts != null,
          onChanged: (_) => picks.toggle(part),
          label: on ?? false
              ? strings.inspectorPartUnpick(count, start + 1, end)
              : strings.inspectorPartPick(count, start + 1, end),
          size: ZsCheckboxSize.sm,
          identifier: 'inspector-part-check',
        ),
      ),
    );
  }
}

/// A line's look: its fill, its text ink and its left / right number inks. Context: muted text, its
/// numbers in their side's hue dimmed (`--rem-ln-ctx` / `--add-ln-ctx`), as `jj diff --color-words` prints them.
/// Removed / added: the side's hue for its number and text on the side's fill. Changed: both numbers in their hue, no
/// fill, `--text` ink. A conflict header: `--text-dim`, no numbers.
_Look _lookOf(ZsColors colors, HunkLineKind kind) {
  final Color none = colors.textMuted.withValues(alpha: 0);
  return switch (kind) {
    HunkLineKind.context => (fill: none, ink: colors.textMuted, left: colors.remLnCtx, right: colors.addLnCtx),
    HunkLineKind.added => (fill: colors.addBg, ink: colors.add, left: colors.add, right: colors.add),
    HunkLineKind.removed => (fill: colors.remBg, ink: colors.rem, left: colors.rem, right: colors.rem),
    HunkLineKind.changed => (fill: none, ink: colors.text, left: colors.rem, right: colors.add),
    HunkLineKind.conflictHeader => (fill: none, ink: colors.textDim, left: none, right: none),
  };
}

/// A press that does nothing: a gap's controls while its lines are read.
void _idle() {}

/// [text] cut at its [marks]: each mark's run in [ZsColors.text] with [wordMarks], else in its side's hue; the text
/// between them plain.
List<TextSpan> _markedSpans(String text, List<DiffWordMark> marks, ZsColors colors, {required bool wordMarks}) {
  final strong = TextStyle(color: colors.text);
  final spans = <TextSpan>[];
  var at = 0;
  for (final (:TextRange range, :SegmentKind kind) in marks) {
    if (range.start > at) {
      spans.add(TextSpan(text: text.substring(at, range.start)));
    }
    final runStyle = wordMarks ? strong : TextStyle(color: kind == SegmentKind.added ? colors.add : colors.rem);
    spans.add(TextSpan(text: range.textInside(text), style: runStyle));
    at = range.end;
  }
  if (at < text.length) {
    spans.add(TextSpan(text: text.substring(at)));
  }
  return spans;
}

/// A line number in [code], right-aligned in the file's number column ([pin]), outside the selection; blank for none.
class _LineNumber extends StatelessWidget {
  const _LineNumber({required this.pin, required this.code, required this.number, required this.ink});

  final DiffPin pin;
  final TextStyle code;
  final int? number;
  final Color ink;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: pin.numberWidth,
    child: SelectionContainer.disabled(
      child: Text(
        '${number ?? ''}'.padLeft(pin.digits),
        softWrap: false,
        textAlign: TextAlign.right,
        overflow: TextOverflow.clip,
        style: code.copyWith(color: ink),
      ),
    ),
  );
}

/// A whitespace-only [part]'s checkbox on its gap row; a pick opens the row.
class _FoldBox extends StatelessWidget {
  const _FoldBox({required this.view, required this.part});

  final InspectorDiffHunk view;
  final int part;

  @override
  Widget build(BuildContext context) {
    final _HunkPicks picks = view._picks;
    final bool? on = picks.stateOf(part);
    final AppLocalizations strings = context.l10n;
    return Center(
      child: InspectorCheck(
        value: on,
        child: ZsCheckbox(
          value: on,
          tristate: true,
          onChanged: (_) => picks.toggle(part),
          label: on ?? false ? strings.inspectorFoldUnpick : strings.inspectorFoldPick,
          size: ZsCheckboxSize.sm,
          identifier: 'inspector-fold-check',
        ),
      ),
    );
  }
}

/// A gap row's content (design whitespace-study.css `.wss-gaptxt`, `.isd-wstag`): its text in `--text-faint`, then,
/// while [DiffGapRow.hideable], the pill button Show (closed) or Hide (open). A [fold] row, a closed whitespace-only
/// part's (design inspector-study.css `.isd-foldtxt`), has its own text and the same on-demand Show under its own
/// identifier.
class _GapText extends StatelessWidget {
  const _GapText({required this.view, required this.gap, this.fold = false});

  final InspectorDiffHunk view;
  final DiffGapRow gap;
  final bool fold;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final int count = gap.count;
    final String? text = fold ? strings.inspectorFoldText(count) : null;
    final showIdentifier = fold ? 'inspector-fold-show' : 'inspector-gap-show';
    final String label = gap.open ? strings.inspectorGapHide : strings.inspectorGapShow;
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.only(left: 18, right: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: <Widget>[
            Text(
              text ?? (gap.open ? strings.inspectorGapOpen(count) : strings.inspectorGapClosed(count)),
              key: const ValueKey<String>('inspector-gap-text'),
              softWrap: false,
              style: ZsType.secondary.copyWith(fontSize: 11.5, height: 22 / 11.5, color: colors.textFaint),
            ),
            if (gap.hideable)
              _OnDemand(
                child: ZsTooltip(
                  message: gap.open ? strings.inspectorGapHideTooltip : strings.inspectorFoldShowTooltip,
                  child: InspectorFlatButton(
                    identifier: gap.open ? 'inspector-gap-hide' : showIdentifier,
                    label: gap.open ? strings.inspectorGapHideLabel(count) : strings.inspectorGapShowLabel(count),
                    radius: 999,
                    onPressed: () => view.onGapToggled?.call(gap.key),
                    builder: (status) => _GapPill(label: label, hovered: status.hovered),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// [child], a gap row's control, shown only while the code pane is revealed ([InspectorCheckReveal.revealedOf]).
/// Hidden, only its opacity changes, as an [InspectorCheck]'s: no row shifts, VoiceOver and Tab still reach it.
class _OnDemand extends StatelessWidget {
  const _OnDemand({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    key: const ValueKey<String>('inspector-gap-control'),
    opacity: InspectorCheckReveal.revealedOf(context) ? 1 : 0,
    duration: ZsMotion.of(context).durHover,
    alwaysIncludeSemantics: true,
    child: child,
  );
}

/// A gap row's pill button face, Show or Hide ([label]), lit while [hovered].
class _GapPill extends StatelessWidget {
  const _GapPill({required this.label, required this.hovered});

  final String label;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: hovered ? colors.flOn : colors.flHover,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        softWrap: false,
        style: ZsType.secondary.copyWith(
          fontSize: 10.5,
          height: 16 / 10.5,
          color: hovered ? colors.text : colors.textDim,
        ),
      ),
    );
  }
}

/// An unchanged gap row's arrows (design calm-study.css `.cs-gnums`, `.cs-gbtn`): ↕ for a gap of at most
/// [diffGapStep] lines, else ↓ (not on the top gap) and ↑ (not on the bottom gap); none without
/// [InspectorDiffHunk.onExpand].
class _GapArrows extends StatelessWidget {
  const _GapArrows({required this.view, required this.gap});

  final InspectorDiffHunk view;
  final DiffUnchangedRow gap;

  @override
  Widget build(BuildContext context) {
    final DiffGapExpandCallback? onExpand = view.onExpand;
    if (onExpand == null) {
      return const SizedBox.shrink();
    }
    final AppLocalizations strings = context.l10n;
    final bool busy = view.reading.contains(gap.key);
    final int count = gap.count;
    return _OnDemand(
      child: SelectionContainer.disabled(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: count <= diffGapStep
              ? <Widget>[
                  _GapArrow(
                    icon: ZI.updown,
                    label: strings.inspectorUnchangedShow(count),
                    identifier: 'inspector-unchanged-show',
                    busy: busy,
                    expand: () => onExpand(gap, DiffGapExpand.all),
                  ),
                ]
              : <Widget>[
                  if (!gap.top)
                    _GapArrow(
                      icon: ZI.chevronDown,
                      label: strings.inspectorUnchangedShowBelow(diffGapStep),
                      identifier: 'inspector-unchanged-down',
                      busy: busy,
                      expand: () => onExpand(gap, DiffGapExpand.down),
                    ),
                  if (!gap.bottom)
                    _GapArrow(
                      icon: ZI.chevronUp,
                      label: strings.inspectorUnchangedShowAbove(diffGapStep),
                      identifier: 'inspector-unchanged-up',
                      busy: busy,
                      expand: () => onExpand(gap, DiffGapExpand.up),
                    ),
                ],
        ),
      ),
    );
  }
}

/// One of a gap row's arrow buttons: [icon], [label] as its tooltip; it runs [expand] unless a read is [busy].
class _GapArrow extends StatelessWidget {
  const _GapArrow({
    required this.icon,
    required this.label,
    required this.identifier,
    required this.busy,
    required this.expand,
  });

  final String icon;
  final String label;
  final String identifier;
  final bool busy;
  final VoidCallback expand;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return ZsTooltip(
      message: label,
      child: InspectorFlatButton(
        identifier: identifier,
        label: label,
        radius: 5,
        onPressed: busy ? _idle : expand,
        builder: (status) => Container(
          width: 24,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: status.hovered ? colors.flOn : colors.flOn.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(5),
          ),
          child: ZanshinIcon(icon, size: ZsIconSize.sm, color: status.hovered ? colors.text : colors.textDim),
        ),
      ),
    );
  }
}

/// An unchanged gap row's text (design calm-study.css `.cs-gtxt`, `.cs-gall`): "N unchanged lines", then Show all
/// for a gap of more than [diffGapStep] lines while [InspectorDiffHunk.onExpand] is set.
class _UnchangedText extends StatelessWidget {
  const _UnchangedText({required this.view, required this.gap});

  final InspectorDiffHunk view;
  final DiffUnchangedRow gap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final DiffGapExpandCallback? onExpand = view.onExpand;
    final bool busy = view.reading.contains(gap.key);
    final TextStyle style = ZsType.secondary.copyWith(fontSize: 11.5, height: 22 / 11.5);
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.only(left: 18, right: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: <Widget>[
            Text(
              strings.inspectorUnchangedLines(gap.count),
              key: const ValueKey<String>('inspector-unchanged-text'),
              softWrap: false,
              style: style.copyWith(color: colors.textFaint),
            ),
            if (onExpand != null && gap.count > diffGapStep)
              _OnDemand(
                child: InspectorFlatButton(
                  identifier: 'inspector-unchanged-all',
                  label: strings.inspectorUnchangedShowAll,
                  radius: 5,
                  onPressed: busy ? _idle : () => onExpand(gap, DiffGapExpand.all),
                  builder: (status) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: status.hovered ? colors.flOn : colors.flOn.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      strings.inspectorUnchangedShowAll,
                      softWrap: false,
                      style: style.copyWith(color: status.hovered ? colors.text : colors.textDim),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// [view]'s rows unified: a left and a right number column, which stay while each line's text scrolls sideways in its
/// slot.
class _UnifiedHunk extends StatelessWidget {
  const _UnifiedHunk({required this.view});

  final InspectorDiffHunk view;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final _HunkPicks picks = view._picks;
    final List<DiffRow> lines = view._rows;
    final rows = _UnifiedRowList(view: view, colors: colors, gutters: picks.hasGutter(lines));
    for (final entry in lines) {
      if (entry is DiffUnchangedRow) {
        rows.addUnchanged(entry);
      } else if (entry is DiffGapRow) {
        rows.addGap(entry);
      } else {
        rows.addLine(entry as DiffLineRow);
      }
    }
    return _Rows(view: view, parts: rows.parts, builds: rows.builds);
  }
}

/// A hunk's rows as [_Rows] takes them: each row's part and its builder, given its grip strip.
class _RowList {
  // The strips need every row's part to round a run's ends.
  final parts = <int?>[];
  final builds = <_RowBuild>[];

  /// Adds a row of [part] (null: of none) that [build] builds.
  void add(int? part, _RowBuild build) {
    parts.add(part);
    builds.add(build);
  }
}

/// [_UnifiedHunk]'s rows, added one entry after the other.
class _UnifiedRowList extends _RowList {
  _UnifiedRowList({required this.view, required this.colors, required this.gutters})
    : none = colors.textMuted.withValues(alpha: 0);

  final InspectorDiffHunk view;
  final ZsColors colors;
  final bool gutters;
  final Color none;

  // The parts whose checkbox already shows, on their first row.
  final shown = <int>{};

  // The run of change rows the next change row joins; any other row ends it, except the no-newline marker: added rows
  // of the same run may follow the old file's last line, and the marker holds no selectable text.
  DiffRowBlock? _block;

  /// Adds the row of an unchanged [entry].
  void addUnchanged(DiffUnchangedRow entry) {
    _block = null;
    add(
      null,
      (grip) => KeyedSubtree(
        key: ValueKey<String>('inspector-unchanged-${entry.key}'),
        child: _UnifiedGapRow(
          view: view,
          gutters: gutters,
          text: _UnchangedText(view: view, gap: entry),
          grip: grip,
          arrows: view.onExpand == null ? null : _GapArrows(view: view, gap: entry),
        ),
      ),
    );
  }

  /// Adds the row of a whitespace gap [entry].
  void addGap(DiffGapRow entry) {
    _block = null;
    final int? fold = entry.part;
    final Widget? box = fold != null && view._foldPicks && shown.add(fold) ? _FoldBox(view: view, part: fold) : null;
    final bool folded = InspectorDiffHunk._folded(entry);
    add(
      fold ?? entry.owner,
      (grip) => _UnifiedGapRow(
        view: view,
        gutters: gutters,
        text: _GapText(view: view, gap: entry, fold: folded),
        grip: grip,
        gutter: box,
        fold: folded,
        hatch: fold != null,
      ),
    );
  }

  /// Adds the row of a line [entry], and the marker row after a line without its newline.
  void addLine(DiffLineRow entry) {
    final HunkLine line = entry.line;
    final _Look look = _lookOf(colors, line.kind);
    final int? part = view._parts ? entry.part : null;
    if (line.kind == HunkLineKind.conflictHeader) {
      _block = null;
      add(null, (_) => _UnifiedHeaderRow(view: view, line: line, look: look));
      return;
    }
    final Widget? box = part != null && shown.add(part) ? _PartBox(view: view, part: part) : null;
    Widget text = _LineText(line: line, ink: look.ink, wordMarks: view.wordMarks);
    if (_copiedAs(line) case (:final block, :final oldSide, :final newSide)) {
      text = DiffChangeRowSelection(block: block, oldSide: oldSide, newSide: newSide, child: text);
    }
    add(
      part,
      (grip) => _MenuOn(
        view: view,
        line: line,
        child: _UnifiedRow(
          view: view,
          gutters: gutters,
          fill: look.fill,
          text: text,
          grip: grip,
          left: line.left,
          right: line.right,
          leftInk: look.left,
          rightInk: look.right,
          gutter: box,
        ),
      ),
    );
    // Blank number columns put the marker where the line's text starts.
    if (!line.text.endsWith('\n')) {
      add(
        part,
        (grip) => _UnifiedRow(view: view, gutters: gutters, fill: none, text: const _NoNewline(), grip: grip),
      );
    }
  }

  /// A change [line]'s block, counted with it, and its sides, as its row copies; null for any other line, which ends the
  /// block.
  ({DiffRowBlock block, String oldSide, String newSide})? _copiedAs(HunkLine line) {
    if (line.kind case HunkLineKind.removed || HunkLineKind.added || HunkLineKind.changed) {
      final (:String oldSide, :String newSide) = diffSides(line);
      final DiffRowBlock block = _block ??= DiffRowBlock();
      block.count++;
      return (block: block, oldSide: oldSide, newSide: newSide);
    }
    _block = null;
    return null;
  }
}

/// A unified conflict header row: dim, full width, without number columns, its text slot inside 10 of padding on each
/// side.
class _UnifiedHeaderRow extends StatelessWidget {
  const _UnifiedHeaderRow({required this.view, required this.line, required this.look});

  final InspectorDiffHunk view;
  final HunkLine line;
  final _Look look;

  @override
  Widget build(BuildContext context) => _TextPointer(
    child: DiffTextLead(
      inset: 10,
      trailing: 10,
      child: Container(
        color: look.fill,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: _TextSlot(
          pin: view.pin,
          left: true,
          child: _LineText(line: line, ink: look.ink, wordMarks: view.wordMarks),
        ),
      ),
    ),
  );
}

/// A unified line row: the number group — 10 padding, the gutter while [gutters], the two number columns 8 apart, 8
/// before the text — on the well colour plus the line's [fill], then the text's slot up to 10 before the row's end. The
/// [grip] strip fills the group's 10 px padding. A selection edge or a word click outside the slot lands at its
/// nearest character shown, as in a side-by-side cell.
class _UnifiedRow extends StatelessWidget {
  const _UnifiedRow({
    required this.view,
    required this.gutters,
    required this.fill,
    required this.text,
    required this.grip,
    this.left,
    this.right,
    this.leftInk,
    this.rightInk,
    this.gutter,
  });

  final InspectorDiffHunk view;
  final bool gutters;
  final Color fill;
  final Widget text;
  final Widget grip;
  final int? left;
  final int? right;
  final Color? leftInk;
  final Color? rightInk;
  final Widget? gutter;

  @override
  Widget build(BuildContext context) {
    final DiffPin pin = view.pin;
    final double numbersWidth = 10 + (gutters ? InspectorDiffHunk._gutter : 0) + pin.numberWidth * 2 + 16;
    return _TextPointer(
      child: DiffTextLead(
        inset: numbersWidth,
        trailing: 10,
        child: Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Container(
              color: fill,
              padding: EdgeInsets.only(left: numbersWidth, right: 10),
              child: _TextSlot(pin: pin, left: true, child: text),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: numbersWidth,
              child: _UnifiedNumbers(row: this),
            ),
          ],
        ),
      ),
    );
  }
}

/// A unified line [row]'s number group: the grip, the gutter, the two number columns, and the 8 px blank before the
/// text slot, which selects as the blank before a side-by-side cell's text does.
class _UnifiedNumbers extends StatelessWidget {
  const _UnifiedNumbers({required this.row});

  final _UnifiedRow row;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle code = CodeStyleScope.of(context);
    final DiffPin pin = row.view.pin;
    final Color none = colors.textMuted.withValues(alpha: 0);
    return Container(
      key: const ValueKey<String>('inspector-line-pin'),
      color: Color.alphaBlend(row.fill, InspectorDiffHunk._numbersBase(colors)),
      padding: const EdgeInsets.only(right: 8),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        child: _NoSelect(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              row.grip,
              if (row.gutters) SizedBox(width: InspectorDiffHunk._gutter, child: row.gutter),
              Align(
                alignment: Alignment.topLeft,
                child: _LineNumber(pin: pin, code: code, number: row.left, ink: row.leftInk ?? none),
              ),
              const SizedBox(width: 8),
              Align(
                alignment: Alignment.topLeft,
                child: _LineNumber(pin: pin, code: code, number: row.right, ink: row.rightInk ?? none),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A unified gap row (calm-study.css `.cs-gap`): the band, then on an opaque backing the [grip], the [gutter] (a fold's
/// checkbox) while [gutters], and the [arrows] columns, which stay; the [text] scrolls sideways in its slot. A closed
/// [fold] is its hatch alone; every other gap row is the band.
/// With [hatch] the row lies on the 135° hatch of a folded part.
class _UnifiedGapRow extends StatelessWidget {
  const _UnifiedGapRow({
    required this.view,
    required this.gutters,
    required this.text,
    required this.grip,
    this.gutter,
    this.arrows,
    this.fold = false,
    this.hatch = false,
  });

  final InspectorDiffHunk view;
  final bool gutters;
  final Widget text;
  final Widget grip;
  final Widget? gutter;
  final Widget? arrows;
  final bool fold;
  final bool hatch;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final DiffPin pin = view.pin;
    final double arrowWidth = InspectorDiffHunk._arrowWidth(pin.numberWidth * 2 + 8, arrows: view.onExpand != null);
    final double gapNumbersWidth = 10 + (gutters ? InspectorDiffHunk._gutter : 0) + arrowWidth;
    final Color fill = fold ? colors.textMuted.withValues(alpha: 0) : colors.flHover;
    final Widget band = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Container(
          height: InspectorDiffHunk._gapHeight,
          decoration: InspectorDiffHunk._band(colors).copyWith(color: fill),
          padding: EdgeInsets.only(left: gapNumbersWidth, right: 10),
          alignment: Alignment.centerLeft,
          // The text and its buttons scroll in a slot as a line's text does: in a body narrower than them, the scroll
          // still reaches their end.
          child: _TextSlot(pin: pin, left: true, child: text),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: gapNumbersWidth,
          child: Container(
            key: const ValueKey<String>('inspector-line-pin'),
            color: Color.alphaBlend(fill, InspectorDiffHunk._numbersBase(colors)),
            // The opaque backing hides the row's hatch, so a fold row repeats it here (full width, as the DS draws).
            child: CustomPaint(
              painter: hatch ? _FoldHatchPainter(colors.flHover) : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  grip,
                  if (gutters) SizedBox(width: InspectorDiffHunk._gutter, child: gutter),
                  SizedBox(
                    width: arrowWidth,
                    child: Center(child: arrows),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return _NoSelect(
      child: hatch ? CustomPaint(painter: _FoldHatchPainter(colors.flHover), child: band) : band,
    );
  }
}

/// [view]'s rows side by side: two clipped cells per row, each with its number, whole lines rebuilt by
/// [pairSideBySide]. The rows stay in view; the file's horizontal scroll ([DiffPin.horizontal]) moves each cell's
/// text, its number stays, and the text of a gap or unchanged band or a conflict header, which span both sides, moves
/// with the left side's.
class _SideBySideHunk extends StatelessWidget {
  const _SideBySideHunk({required this.view});

  final InspectorDiffHunk view;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final _HunkPicks picks = view._picks;
    final List<DiffRow> entries = view._rows;
    final rows = _SideBySideRowList(
      view: view,
      colors: colors,
      gutters: picks.hasGutter(entries),
      rowBy: _rowsByNumber(entries),
    );
    for (final entry in entries) {
      switch (entry) {
        case DiffLineRow(:final HunkLine line):
          rows.addLine(line);
        case DiffGapRow():
          rows
            ..flush()
            ..addGap(entry);
        case DiffUnchangedRow():
          rows
            ..flush()
            ..addUnchanged(entry);
      }
    }
    rows.flush();
    return _Rows(
      key: const ValueKey<String>('inspector-diff-split'),
      view: view,
      parts: rows.parts,
      builds: rows.builds,
    );
  }
}

/// Each line row of [entries] with a part, by its left number and by its right number, the first row for a number.
({Map<int, DiffLineRow> left, Map<int, DiffLineRow> right}) _rowsByNumber(List<DiffRow> entries) {
  final rowByLeft = <int, DiffLineRow>{};
  final rowByRight = <int, DiffLineRow>{};
  for (final entry in entries) {
    if (entry case DiffLineRow(:final HunkLine line, part: int())) {
      if (line.left case final int left) {
        rowByLeft.putIfAbsent(left, () => entry);
      }
      if (line.right case final int right) {
        rowByRight.putIfAbsent(right, () => entry);
      }
    }
  }
  return (left: rowByLeft, right: rowByRight);
}

/// [_SideBySideHunk]'s rows, added one entry after the other; line entries gather into a run that [flush] pairs.
class _SideBySideRowList extends _RowList {
  _SideBySideRowList({required this.view, required this.colors, required this.gutters, required this.rowBy});

  final InspectorDiffHunk view;
  final ZsColors colors;
  final bool gutters;

  // A cell's line row (a rebuilt cell finds it by its number); a whitespace line's by either number.
  final ({Map<int, DiffLineRow> left, Map<int, DiffLineRow> right}) rowBy;

  // The parts whose checkbox already shows, on their first row.
  final shown = <int>{};

  var _run = <HunkLine>[];

  /// Adds [line] to the run of lines not yet paired.
  void addLine(HunkLine line) => _run.add(line);

  /// Adds the rows of the run's lines, paired side by side, and starts a new run.
  void flush() {
    for (final (HunkLine? left, HunkLine? right) in pairSideBySide(_run)) {
      final bool header = left != null && left.kind == HunkLineKind.conflictHeader;
      final Widget content = header
          ? _SideCell(view: view, line: left, left: false)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _SideCell(view: view, line: left, left: true),
                ),
                Expanded(
                  child: _SideCell(view: view, line: right, left: false),
                ),
              ],
            );
      final DiffLineRow? l = _rowOf(left);
      final DiffLineRow? r = _rowOf(right);
      // A joined cell yields to a cell of its own part, so a part's own line decides the row.
      final DiffLineRow? owner = r != null && !r.joined && (l == null || l.joined) ? r : l ?? r;
      final int? part = !view._parts || header ? null : owner?.part;
      final Widget? box = part != null && shown.add(part) ? _PartBox(view: view, part: part) : null;
      add(
        part,
        (grip) => IntrinsicHeight(
          child: _Lead(gutters: gutters, grip: grip, box: box, child: content),
        ),
      );
    }
    _run = <HunkLine>[];
  }

  /// Adds the row of a whitespace gap [entry].
  void addGap(DiffGapRow entry) {
    final int? fold = entry.part;
    final Widget? box = fold != null && view._foldPicks && shown.add(fold) ? _FoldBox(view: view, part: fold) : null;
    final bool folded = InspectorDiffHunk._folded(entry);
    final Widget band = _NoSelect(
      child: _SideGapBand(
        view: view,
        text: _GapText(view: view, gap: entry, fold: folded),
        fill: folded ? colors.flHover.withValues(alpha: 0) : colors.flHover,
      ),
    );
    add(
      fold ?? entry.owner,
      (grip) => IntrinsicHeight(
        child: _Lead(
          gutters: gutters,
          grip: grip,
          box: box,
          // The hatch behind a folded row: 135° lines every 6 px in `--fl-hover`.
          child: fold != null ? CustomPaint(painter: _FoldHatchPainter(colors.flHover), child: band) : band,
        ),
      ),
    );
  }

  /// Adds the row of an unchanged [entry].
  void addUnchanged(DiffUnchangedRow entry) => add(
    null,
    (grip) => IntrinsicHeight(
      key: ValueKey<String>('inspector-unchanged-${entry.key}'),
      child: _Lead(
        gutters: gutters,
        grip: grip,
        box: null,
        child: _NoSelect(
          child: _SideGapBand(
            view: view,
            text: _UnchangedText(view: view, gap: entry),
            fill: colors.flHover,
            arrows: view.onExpand == null ? null : _GapArrows(view: view, gap: entry),
          ),
        ),
      ),
    ),
  );

  DiffLineRow? _rowOf(HunkLine? line) => line == null ? null : (rowBy.left[line.left] ?? rowBy.right[line.right]);
}

/// A side-by-side cell of [line] on the [left] or right side; without a line, the empty side's faint fill.
class _SideCell extends StatelessWidget {
  const _SideCell({required this.view, required this.line, required this.left});

  final InspectorDiffHunk view;
  final HunkLine? line;
  final bool left;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final BorderSide edge = left ? BorderSide(color: colors.flBorder) : BorderSide.none;
    final HunkLine? line = this.line;
    if (line == null) {
      final Color hover = colors.flHover;
      return Container(
        constraints: const BoxConstraints(minHeight: 17),
        decoration: BoxDecoration(
          color: hover.withValues(alpha: hover.a * .4),
          border: Border(right: edge),
        ),
      );
    }
    final _Look look = _lookOf(colors, line.kind);
    // A cell is rebuilt (pairSideBySide): its side's number finds its line among the rows shown, which hold the lines
    // a gap opened too.
    final HunkLine source = left
        ? (view.rows?.whereType<DiffLineRow>().map((row) => row.line) ?? view.hunk.lines).firstWhere(
            (l) => l.left != null && l.left == line.left,
            orElse: () => line,
          )
        : line;
    return _MenuOn(
      view: view,
      line: source,
      child: DiffTextLead(
        // The padding, then the number and the 8 apart from the text in [_SideCellLine].
        inset: 8 + (line.kind == HunkLineKind.conflictHeader ? 0 : view.pin.numberWidth + 8),
        // The padding and the border right of the clip.
        trailing: 8 + edge.width,
        child: Container(
          constraints: const BoxConstraints(minHeight: 17),
          // A header has no number: its left padding lies in the text area.
          padding: EdgeInsets.only(left: line.kind == HunkLineKind.conflictHeader ? 0 : 8),
          decoration: BoxDecoration(
            color: look.fill,
            border: Border(right: edge),
          ),
          child: _TextPointer(
            child: Padding(
              padding: EdgeInsets.only(left: line.kind == HunkLineKind.conflictHeader ? 8 : 0, right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _SideCellLine(view: view, line: line, look: look, left: left),
                  if (!line.text.endsWith('\n')) const _NoNewline(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A side-by-side cell's line: its number, which stays, and its text, which scrolls sideways inside its clipped cell
/// (Story 10.52).
class _SideCellLine extends StatelessWidget {
  const _SideCellLine({required this.view, required this.line, required this.look, required this.left});

  final InspectorDiffHunk view;
  final HunkLine line;
  final _Look look;
  final bool left;

  @override
  Widget build(BuildContext context) {
    final DiffPin pin = view.pin;
    // A conflict header spans both sides from the left, and the copy reads it as left text.
    final bool leftText = left || line.kind == HunkLineKind.conflictHeader;
    return Row(
      spacing: 8,
      children: <Widget>[
        if (line.kind != HunkLineKind.conflictHeader)
          MouseRegion(
            cursor: SystemMouseCursors.basic,
            child: _NoSelect(
              child: _LineNumber(
                pin: pin,
                code: CodeStyleScope.of(context),
                number: left ? line.left : line.right,
                ink: left ? look.left : look.right,
              ),
            ),
          ),
        Expanded(
          child: _TextSlot(
            pin: pin,
            left: leftText,
            child: _CellSelectionStyle(
              left: leftText,
              child: _LineText(line: line, ink: look.ink, wordMarks: view.wordMarks, cell: true),
            ),
          ),
        ),
      ],
    );
  }
}

/// A line's text slot in either layout: it keeps its place and clips [child], the line's text on the [left] or right
/// side, which moves left by that side's horizontal scroll ([DiffSideTextViewport]).
class _TextSlot extends StatelessWidget {
  const _TextSlot({required this.pin, required this.left, required this.child});

  final DiffPin pin;
  final bool left;
  final Widget child;

  ScrollController? get _controller => left ? pin.horizontal : (pin.rightHorizontal ?? pin.horizontal);

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // The hook never takes the focus, so its semantics node carries nothing; it would only hold the line's text at the
      // slot, where the text neither scrolls nor hides.
      includeSemantics: false,
      onFocusChange: _SlotReveal(context, _controller).focusChanged,
      child: DiffSideTextViewport(controller: _controller, widths: pin.widths, left: left, child: child),
    ),
  );
}

/// Scrolls the text [slot] by its [controller] just far enough that a control focused inside it lies inside it.
// Focus traversal reveals a control through `Scrollable.ensureVisible`, which the slot (`DiffSideTextViewport`) answers
// with the same rule; a focus request outside traversal calls nothing that reveals it.
class _SlotReveal {
  const _SlotReveal(this.slot, this.controller);

  final BuildContext slot;
  final ScrollController? controller;

  void focusChanged(bool inside) {
    final ScrollController? controller = this.controller;
    final Rect? focused = FocusManager.instance.primaryFocus?.rect;
    if (!inside || controller == null || !controller.hasClients || focused == null) {
      return;
    }
    if (slot.findRenderObject() case final RenderBox box when box.hasSize) {
      final Rect shown = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
      // A control wider than the slot shows from its left edge.
      final double by = focused.left < shown.left
          ? focused.left - shown.left
          : focused.right > shown.right
          ? math.min(focused.right - shown.right, focused.left - shown.left)
          : 0;
      controller.jumpTo(clampDouble(controller.offset + by, 0, controller.position.maxScrollExtent));
    }
  }
}

/// A side-by-side cell's text on the [left] or right side: it hides its selection while the selection started on the
/// other side, since the copy holds only the side it started on. A right text registers as right, so the selection
/// maps it with the right side's scroll.
class _CellSelectionStyle extends StatelessWidget {
  const _CellSelectionStyle({required this.left, required this.child});

  final bool left;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ({SelectionRegistrar registrar, SelectionRegistrar right, Key content, ValueListenable<bool?> startsLeft})?
    scope = diffSelectionOf(context);
    if (scope == null) {
      return child;
    }
    // The same widget shape either way, so the text and its selection stay when the side changes.
    final Widget styled = ValueListenableBuilder<bool?>(
      valueListenable: scope.startsLeft,
      builder: (context, startedLeft, child) => DefaultSelectionStyle.merge(
        selectionColor: startedLeft == null || startedLeft == left
            ? null
            : ZsColors.of(context).text.withValues(alpha: 0),
        child: child!,
      ),
      child: child,
    );
    return left ? styled : SelectionRegistrarScope(registrar: scope.right, child: styled);
  }
}

/// A gap row spanning both sides (calm-study.css `.cs-gap`) in [fill]: the [arrows] over the left cell's numbers, which
/// stay, then its [text], which scrolls in its slot with the left side, as a unified gap row's does.
class _SideGapBand extends StatelessWidget {
  const _SideGapBand({required this.view, required this.text, required this.fill, this.arrows});

  final InspectorDiffHunk view;
  final Widget text;
  final Color fill;
  final Widget? arrows;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey<String>('inspector-gap-band'),
    height: InspectorDiffHunk._gapHeight,
    decoration: InspectorDiffHunk._band(ZsColors.of(context)).copyWith(color: fill),
    padding: const EdgeInsets.only(left: 8),
    child: Row(
      children: <Widget>[
        SizedBox(
          width: InspectorDiffHunk._arrowWidth(view.pin.numberWidth, arrows: view.onExpand != null),
          child: Center(child: arrows),
        ),
        // In a body narrower than the text and its buttons, the scroll still reaches their end.
        // shortcut: with the sides apart only the left half's scroll moves the band, so a wheel over its right half
        // (where Show often sits) does not; upgrade when a wheel over either half must scroll the band.
        Flexible(
          child: _TextSlot(pin: view.pin, left: true, child: text),
        ),
      ],
    ),
  );
}

/// The gutter leading a side-by-side row's [child] while [gutters] (DS content.css: a 32 px column): the [grip] strip,
/// then [box].
class _Lead extends StatelessWidget {
  const _Lead({required this.gutters, required this.grip, required this.box, required this.child});

  final bool gutters;
  final Widget grip;
  final Widget? box;
  final Widget child;

  @override
  Widget build(BuildContext context) => !gutters
      ? child
      : Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _NoSelect(
              child: ColoredBox(
                color: ZsColors.of(context).codeBg,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    grip,
                    SizedBox(width: InspectorDiffHunk._gutter, child: box),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        );
}

/// A folded whitespace-only row's hatch (design inspector-study.css `.isd-foldrow`): `paintGraphHatch` every 6 px.
class _FoldHatchPainter extends CustomPainter {
  const _FoldHatchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintGraphHatch(canvas, RRect.fromRectXY(Offset.zero & size, 0, 0), period: 6, color: color);

  @override
  bool shouldRepaint(_FoldHatchPainter oldDelegate) => oldDelegate.color != color;
}

/// The text pointer over a line's text area [child], from the blank after its numbers to its right edge: a drag selects
/// there, while the text's own pointer covers only the text's box, which ends with a short line, sooner still once the
/// sideways scroll moves it left. The numbers, the grip and the gutter inside it keep the arrow.
class _TextPointer extends StatelessWidget {
  const _TextPointer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(cursor: SystemMouseCursors.text, child: child);
}

/// Keeps a mouse drag that starts on [child] (the gutter, a line number, a gap row) from selecting code: the
/// `SelectionArea` around the diff selects from wherever a drag starts, and its recognizer accepts after 2 px. This
/// one sits deeper, so it accepts first, after 1 px, and does nothing; a click on [child] still reaches its buttons.
class _NoSelect extends StatelessWidget {
  const _NoSelect({required this.child});

  static void _idleOf(_NoSelectRecognizer recognizer) {}

  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    // The blanks inside [child], such as the one between the two number columns, keep the drag too.
    behavior: HitTestBehavior.opaque,
    gestures: const <Type, GestureRecognizerFactory>{
      _NoSelectRecognizer: GestureRecognizerFactoryWithHandlers<_NoSelectRecognizer>(_NoSelectRecognizer.new, _idleOf),
    },
    child: child,
  );
}

class _NoSelectRecognizer extends PanGestureRecognizer {
  // A drag recognizer without a callback never joins the arena.
  _NoSelectRecognizer() : super(supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.mouse}) {
    onStart = _started;
  }

  static void _started(DragStartDetails details) {}

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved.abs() > kPrecisePointerHitSlop;
}

/// [line]'s shown text in the code style and [ink], both layouts' one widget: its [diffWordMarks], if any, on the
/// stronger fill of their side's hue (removed runs `--rem-word-bg`, added runs `--add-word-bg`) with [ZsColors.text]
/// glyphs (coloured text on a stronger tint falls under 4.5:1, DS states.css). A side-by-side [cell] keeps one line,
/// clipped. Without [wordMarks] (Settings › Changed words off, Story 5.14) only a changed line keeps its runs, with no
/// fill and their side's hue as text colour ([ZsColors.rem] / [ZsColors.add]); every other line, side-by-side cells
/// included, is its plain text in [ink].
class _LineText extends StatelessWidget {
  const _LineText({required this.line, required this.ink, required this.wordMarks, this.cell = false});

  final HunkLine line;
  final Color ink;
  final bool wordMarks;
  final bool cell;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String text = diffLineText(line);
    final TextStyle style = CodeStyleScope.of(context).copyWith(color: ink);
    final int? maxLines = cell ? 1 : null;
    final TextOverflow? overflow = cell ? TextOverflow.clip : null;
    final List<DiffWordMark> marks = wordMarks || line.kind == HunkLineKind.changed
        ? diffWordMarks(line)
        : const <DiffWordMark>[];
    if (marks.isEmpty) {
      return Text(
        text.isEmpty ? emptyLineStandIn : text,
        maxLines: maxLines,
        softWrap: false,
        overflow: overflow,
        style: style,
      );
    }
    final paragraph = Text.rich(
      TextSpan(children: _markedSpans(text, marks, colors, wordMarks: wordMarks)),
      maxLines: maxLines,
      softWrap: false,
      overflow: overflow,
      style: style,
    );
    if (!wordMarks) {
      return paragraph;
    }
    return DiffWordMarks(
      marks: <PaintedWordMark>[
        for (final (:TextRange range, :SegmentKind kind) in marks)
          (range: range, color: kind == SegmentKind.added ? colors.addWordBg : colors.remWordBg),
      ],
      child: paragraph,
    );
  }
}

/// The marker line under a line without its newline: faint code, outside the selection like the sigils.
class _NoNewline extends StatelessWidget {
  const _NoNewline();

  @override
  Widget build(BuildContext context) => SelectionContainer.disabled(
    child: Text(
      noNewlineMarker,
      softWrap: false,
      style: CodeStyleScope.of(context).copyWith(color: ZsColors.of(context).textFaint),
    ),
  );
}

/// A line's look: its fill, its text ink and its left / right number inks.
typedef _Look = ({Color fill, Color ink, Color left, Color right});
