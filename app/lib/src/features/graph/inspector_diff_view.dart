// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderProxyBox, SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show SelectionArea;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffLayoutSetting, DiffWhitespaceSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../window/installed_code_fonts.dart' show CodeStyleScope;
import 'diff_pinned.dart';
import 'diff_selection_content.dart';
import 'diff_selection_scope.dart';
import 'diff_side_scrolls.dart';
import 'inspector_check.dart';
import 'inspector_diff_hunk.dart';
import 'inspector_flat_button.dart';
import 'inspector_loading_code.dart';
import 'inspector_path_label.dart';
import 'project_files.dart' show announceCopied;

/// Builds the context menu of a diff line, given by its new-side number [line].
typedef DiffLineMenu = List<ZsMenuEntry> Function(BuildContext context, int line);

/// Reads a file's unchanged lines whose left number − 1 lies in [start] to [end] (0-based, half-open), as the diff
/// prints them as context.
typedef HunkLinesRead = Future<List<HunkLine>> Function(int start, int end);

/// The number of [line] on one side of the diff; null when the line has none there.
typedef HunkLineSide = int? Function(HunkLine line);

/// The focused file's diff block (Story 10.24; DS components/content/DiffView, content.css:22-46): the code well with
/// a bar (the path, the layout toggle, Viewed) over its hunks, the refusal text or a one-line placeholder; a viewed
/// file folds into one green row whose click unfolds it and clears Viewed. Without [onViewedChanged] there is no Viewed
/// toggle and nothing folds (Story 10.29's operation view). With [partPicked] every part of a hunk gets one checkbox,
/// on its first row (Stories 10.38, 10.43), and with [modePicked] the mode-change note does (Story 10.26); without them
/// there is none. Hunks have no header (Story 10.43): they follow each other with a 1 px line between them, and every
/// run of unchanged lines the diff does not show is a gap row ([diffUnchangedRows]) whose controls open lines that
/// [readLines] reads on demand; without [readLines] a gap row shows its count only. With [onWhitespaceChanged] the bar
/// ends in the diff options menu (Story 10.33): whitespace and context lines; with [ignoring] each exact hunk shows the ignoring read's
/// lines with gap rows for the hidden whitespace-only lines ([diffBlocks], [diffBlockRows], Story 10.41), and a file
/// left with none reads "Only whitespace changed in this file."
///
/// Story 10.39: the bar's path shows the name first and its folder dimmed; with [copyPath] a click copies the absolute
/// path. With [lineMenu] a right-click on a line (either layout) opens its context menu in place of the selection's.
///
/// **Scrolling** (Stories 10.38, 10.52). One horizontal scroll covers the whole diff area in both layouts, below the
/// last line too. Unified, the lines of the whole file scroll sideways as one unit, every line as wide as the widest;
/// the number columns stay in view ([DiffPin]). Side by side, the rows stay in view and each cell's text scrolls by the
/// same offset, its number stays; the extent is the widest cell text's overflow. With [scrollTogether] off, side by
/// side each half scrolls on its own: a wheel, Shift + wheel or trackpad pan over a half moves only that side's texts,
/// each side reaches as far as its own widest text overflows, and the bottom bar splits in two. With a bounded height
/// (the inspector) the body fills it and scrolls both ways in one [ZsScrollArea]; with an unbounded one (the Undo Timeline's operation
/// view, the catalogue) it keeps the height of its content and scrolls only sideways.
///
/// **Selection** (Story 10.52): a [DiffSelectionScope] between the `SelectionArea` and the scroll views keeps a drag
/// selection under the pointer at any window zoom and scrolls the body while the drag is held past an edge.
class InspectorDiffView extends StatelessWidget {
  /// The block of [path].
  const InspectorDiffView({
    required this.path,
    required this.diff,
    required this.error,
    required this.layout,
    required this.onLayoutChanged,
    this.scrollTogether = true,
    this.onScrollTogetherChanged,
    this.wordMarks = true,
    this.viewed = false,
    this.onViewedChanged,
    this.viewedEnabled = true,
    this.readLines,
    this.linesRevision,
    this.partPicked,
    this.onPartToggled,
    this.modePicked,
    this.onModeToggled,
    this.whitespace = DiffWhitespaceSetting.showAll,
    this.onWhitespaceChanged,
    this.optionsMenu,
    this.ignoring,
    this.revealAll = false,
    this.contextLines,
    this.contextFromRepo = false,
    this.onContextLinesChanged,
    this.copyPath,
    this.lineMenu,
    this.partSource,
    this.lifted,
    super.key,
  }) : assert(onWhitespaceChanged == null || optionsMenu != null, 'The diff options menu needs its controller.');

  /// [path] as an absolute path (Story 10.39): the header's path becomes a button that copies it; null shows plain
  /// text (no workspace root).
  final String? copyPath;

  /// The context menu of a line (Story 10.39), built when it opens for the line's new-side number ([diffNewLineOf]);
  /// null: no menu.
  final DiffLineMenu? lineMenu;

  /// The whitespace mode the menu checks (Story 10.33).
  final DiffWhitespaceSetting whitespace;

  /// Changes the whitespace mode; null: no diff options menu.
  final ValueChanged<DiffWhitespaceSetting>? onWhitespaceChanged;

  /// The diff options menu's controller, which the host creates and disposes; needed with [onWhitespaceChanged].
  final ZsMenuController? optionsMenu;

  /// The file as the read at the whitespace mode lists it ([ignoringOf]); null shows the exact lines.
  final FileDiff? ignoring;

  /// Whether every gap is open without Hide: the file is picked whole (a pick never takes a line the user did not
  /// see).
  final bool revealAll;

  /// `diff.color-words.context`, which the menu checks; null when jj cannot read it.
  final int? contextLines;

  /// Whether the repo or the workspace config sets [contextLines]: the menu says that config wins (Story 10.40).
  final bool contextFromRepo;

  /// Writes `diff.color-words.context` at user scope.
  final ValueChanged<int>? onContextLinesChanged;

  /// Reads the file's unchanged lines whose left number − 1 lies in `start` to `end` (0-based, half-open), as the diff
  /// prints them as context (Story 10.43): what a gap row opens. Null: gap rows show their count only.
  final HunkLinesRead? readLines;

  /// The revision [readLines] reads at (the inspector: commit and whitespace mode). When it changes while the diff's
  /// fingerprint and ranges stay, every open gap reads its lines again and stays as far open; null: never changes.
  final Object? linesRevision;

  /// Whether a part (a section) is picked; null: no part checkboxes.
  final HunkPartPicked? partPicked;

  /// Toggles a part's pick.
  final ValueChanged<HunkKey>? onPartToggled;

  /// Wraps a part's grip strip as a drag source (Story 10.27, [InspectorDiffHunk.partSource]); null: none.
  final InspectorPartSource? partSource;

  /// Whether a diff drag carries a hunk's sections (Story 10.27, [InspectorDiffHunk.lifted]); null: never.
  final InspectorHunkLifted? lifted;

  /// Whether the mode change is picked; null: no mode checkbox.
  final bool? modePicked;

  /// Toggles the mode change's pick.
  final VoidCallback? onModeToggled;

  /// The focused path.
  final String path;

  /// Its diff; null while it loads, after a refusal, or when the reply has no entry for it.
  final FileDiff? diff;

  /// Whether changed words inside a line get their fill (Settings › General › Diffs › "Changed words", Story 5.14);
  /// off, only a changed line still shows them, in their side's hue as text colour.
  final bool wordMarks;

  /// The read's refusal.
  final ZanshinFfiException? error;

  /// Whether the file is marked Viewed (ignored without [onViewedChanged]).
  final bool viewed;

  /// Toggles Viewed; null hides the toggle.
  final ValueChanged<bool>? onViewedChanged;

  /// Whether the Viewed toggle takes clicks: false while the diff shown belongs to another file than the one the
  /// toggle marks.
  final bool viewedEnabled;

  /// Unified or side by side.
  final DiffLayoutSetting layout;

  /// Changes the layout.
  final ValueChanged<DiffLayoutSetting> onLayoutChanged;

  /// Whether one horizontal scroll moves both sides of the side-by-side layout ("Scroll sides together"); off, each
  /// half scrolls its own side's text as far as that side's widest line.
  final bool scrollTogether;

  /// Turns [scrollTogether] on or off from the diff options menu; null: the menu has no such row.
  final ValueChanged<bool>? onScrollTogetherChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _DiffViewFrame(view: this, bounded: constraints.hasBoundedHeight),
  );
}

/// The widest the inspector's context menus grow (design inspector-study.css:202 `max-width:380px`).
const double inspectorMenuMaxWidth = 380;

/// The widest a context menu row's hint grows before it ends in an ellipsis: the label keeps its room.
const double inspectorMenuHintMaxWidth = 190;

/// The new-side line number of [hunk]'s line at [index] (Story 10.39): its right number; a line without one (removed)
/// takes the next line's, the place where it stood; after the hunk's last such line the last one + 1, or the hunk's
/// new start without any.
int diffNewLineAt(Hunk hunk, int index) {
  final List<HunkLine> lines = hunk.lines;
  for (var i = index; i < lines.length; i++) {
    if (lines[i].right case final int right) {
      return right;
    }
  }
  for (int i = index - 1; i >= 0; i--) {
    if (lines[i].right case final int right) {
      return right + 1;
    }
  }
  return hunk.after.start + 1;
}

/// [diffNewLineAt] of [line], found in [hunk] by identity, else (a rebuilt cell) by its left number.
int diffNewLineOf(Hunk hunk, HunkLine line) {
  if (line.right case final int right) {
    return right;
  }
  final List<HunkLine> lines = hunk.lines;
  int index = lines.indexOf(line);
  if (index < 0) {
    index = lines.indexWhere((l) => l.left != null && l.left == line.left);
  }
  return diffNewLineAt(hunk, math.max(0, index));
}

/// A one-line note in the code well in place of lines: a refusal, a mode change, a binary file.
class _DiffNote extends StatelessWidget {
  const _DiffNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
    child: Text(
      text,
      key: const ValueKey<String>('inspector-diff-note'),
      style: ZsType.code.copyWith(color: ZsColors.of(context).textDim),
    ),
  );
}

/// The diff header's path (Story 10.39; design inspector-study.css:190-194): the name (500) then the folder dimmed,
/// cut as a file row's. With [copyPath] a flat button — "Click to copy …" its tooltip — that copies it and shows
/// "Copied" in `--add` for 1.3 s; without, plain text.
// WHY: the "Copied" mark and its timer end with this path's element (keyed by change in the inspector, unkeyed in the
// operation view); an owner outside does not see the element replaced and would carry them to another change's path.
// ignore: extra_lints/avoid_stateful_widget
class _DiffPath extends StatefulWidget {
  const _DiffPath({required this.path, required this.copyPath});

  final String path;
  final String? copyPath;

  @override
  State<_DiffPath> createState() => _DiffPathState();
}

class _DiffPathState extends State<_DiffPath> {
  final _copy = _PathCopyController();

  @override
  void didUpdateWidget(_DiffPath oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _copy.reset();
    }
  }

  @override
  void dispose() {
    _copy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _copy,
    builder: (context, _) => _DiffPathLabel(path: widget.path, copyPath: widget.copyPath, controller: _copy),
  );
}

/// The diff header path's copy: it copies the path and shows "Copied" for 1.3 s. It notifies where the path used to
/// rebuild.
class _PathCopyController extends ChangeNotifier {
  /// Whether "Copied" shows.
  var copied = false;

  Timer? _timer;

  // The clipboard write and the timer may finish after this controller is disposed.
  var _disposed = false;

  /// Hides "Copied" without a rebuild: the path is about to show another file.
  void reset() {
    _timer?.cancel();
    copied = false;
  }

  /// Copies [text] and shows "Copied" for 1.3 s; true when it did, so the caller announces it. A refused write does
  /// nothing.
  Future<bool> copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      return false;
    }
    if (_disposed) {
      return false;
    }
    _timer?.cancel();
    copied = true;
    notifyListeners();
    _timer = Timer(const Duration(milliseconds: 1300), () {
      if (!_disposed) {
        copied = false;
        notifyListeners();
      }
    });
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// [_DiffPath]'s content: the label, as a copy button with its "Copied" mark when there is a [copyPath].
class _DiffPathLabel extends StatelessWidget {
  const _DiffPathLabel({required this.path, required this.copyPath, required this.controller});

  final String path;
  final String? copyPath;
  final _PathCopyController controller;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ({String name, String head, String tail}) parts = inspectorPathParts(path);
    final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsXs);
    final Widget label = InspectorPathLabel(
      name: parts.name,
      head: parts.head,
      tail: parts.tail,
      nameStyle: style.copyWith(
        color: colors.text,
        fontWeight: FontWeight.w500,
        fontVariations: const <FontVariation>[FontVariation.weight(500)],
      ),
      folderStyle: style.copyWith(color: colors.textFaint),
    );
    final String? copyPath = this.copyPath;
    if (copyPath == null) {
      return label;
    }
    final AppLocalizations strings = context.l10n;
    return ZsTooltip(
      message: strings.inspectorCopyPath(copyPath),
      child: ZsControlCore(
        identifier: 'inspector-diff-path',
        onActivate: () async => (await controller.copy(copyPath)) && context.mounted ? announceCopied(context) : null,
        cursor: SystemMouseCursors.click,
        ring: ZsRingPlacement.inside,
        ringRadius: 6,
        semantics: SemanticsProperties(button: true, label: path, hint: strings.inspectorCopyPathHint),
        builder: (context, status) => _DiffPathFace(
          label: label,
          hovered: status.hovered,
          copied: controller.copied,
          colors: colors,
          strings: strings,
        ),
      ),
    );
  }
}

/// The diff header path's copy button face: the [label], lit while [hovered], then "Copied" in `--add` while [copied].
class _DiffPathFace extends StatelessWidget {
  const _DiffPathFace({
    required this.label,
    required this.hovered,
    required this.copied,
    required this.colors,
    required this.strings,
  });

  final Widget label;
  final bool hovered;
  final bool copied;
  final ZsColors colors;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: hovered ? colors.flHover : colors.flHover.withValues(alpha: 0),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: <Widget>[
        Flexible(child: label),
        if (copied)
          Text(
            strings.inspectorIdCopied,
            key: const ValueKey<String>('inspector-diff-path-copied'),
            style: ZsType.secondary.copyWith(fontSize: 11, color: colors.add),
          ),
      ],
    ),
  );
}

/// The side-by-side rows of [lines] (Story 5.10), rebuilt from the color-words lines so each side shows whole lines:
/// a context line is one row (left cell its equal and removed runs with its left number, right cell its equal and
/// added runs with its right number); a run of removed, added and changed lines up to the next context or header line
/// gives one left cell per distinct left number (the equal and removed runs of the lines carrying it, joined) and one
/// right cell per distinct right number likewise, paired row by row, the shorter side's cells null; a conflict header
/// line is one full-width row (the same line in both cells). Cells are [HunkLine]s: a left cell has kind removed (or
/// context) and only a left number, a right cell kind added (or context) and only a right number. Under a `-------`
/// conflict term the left side's runs are the added ones.
List<(HunkLine?, HunkLine?)> pairSideBySide(List<HunkLine> lines) {
  final rows = <(HunkLine?, HunkLine?)>[];
  var swapped = false;
  var i = 0;
  while (i < lines.length) {
    final HunkLine line = lines[i];
    if (line.kind == HunkLineKind.conflictHeader) {
      swapped = line.text.startsWith('-------'); // l10n-ignore: jj's conflict term marker
      rows.add((line, line));
      i++;
      continue;
    }
    if (line.kind == HunkLineKind.context) {
      rows.add(_contextRow(line, swapped: swapped));
      i++;
      continue;
    }
    final int end = _runEnd(lines, i);
    rows.addAll(_runRows(lines.sublist(i, end), swapped: swapped));
    i = end;
  }
  return rows;
}

/// [line]'s shown text: its text without the trailing line break (`\n`, `\r\n` or `\r`).
String diffLineText(HunkLine line) => _withoutLineBreak(line.text);

/// What a change [line] holds of the old and the new lines, line breaks kept: a removed line is old, an added line new,
/// and a changed line's equal and removed runs are old, its equal and added runs new.
({String oldSide, String newSide}) diffSides(HunkLine line) {
  String side(SegmentKind kind) =>
      line.segments.where((s) => s.kind == SegmentKind.equal || s.kind == kind).map((s) => s.text).join();
  return switch (line.kind) {
    HunkLineKind.removed => (oldSide: line.text, newSide: ''),
    HunkLineKind.added => (oldSide: '', newSide: line.text),
    _ => (oldSide: side(SegmentKind.removed), newSide: side(SegmentKind.added)),
  };
}

/// One word mark: a range of a line's shown text and the side its run is on.
typedef DiffWordMark = ({TextRange range, SegmentKind kind});

/// The word marks of [line] (Story 10.32, Story 5.10): its [SegmentKind.removed] / [SegmentKind.added] segments (the
/// CLI's coloured tokens) as ranges of its shown text, each cut at that text's end, so a line break is never marked.
/// A changed line always marks them. Any other line marks none when its equal segments hold no visible character (an
/// inserted line, a block over the inline limit's own new lines, a new or deleted file): its fill already says it
/// all. A conflict header line marks none.
List<DiffWordMark> diffWordMarks(HunkLine line) {
  if (line.kind == HunkLineKind.conflictHeader ||
      (line.kind != HunkLineKind.changed &&
          !line.segments.any((s) => s.kind == SegmentKind.equal && s.text.trim().isNotEmpty))) {
    return const <DiffWordMark>[];
  }
  final int shown = diffLineText(line).length;
  final marks = <DiffWordMark>[];
  var start = 0;
  for (final Segment segment in line.segments) {
    final int end = start + segment.text.length;
    if (segment.kind != SegmentKind.equal && start < shown) {
      marks.add((range: TextRange(start: start, end: math.min(end, shown)), kind: segment.kind));
    }
    start = end;
  }
  return marks;
}

/// jj's marker after a last line without its newline (`jj diff --git`'s words, kept for the color-words lines).
const noNewlineMarker = r'\ No newline at end of file'; // l10n-ignore: jj's own words

/// The part of a hunk [line] belongs to (Story 10.38, DESIGN-SYSTEM-SYNC #26): the index of the first of [sections]
/// (jj's builtin diff-editor sections, 0-based starts) whose left range holds the line's left number − 1 or whose
/// right range holds its right number − 1; null for a context line, a conflict header and a line in no section.
int? hunkPartOf(List<HunkKey> sections, HunkLine line) {
  if (line.kind == HunkLineKind.context || line.kind == HunkLineKind.conflictHeader) {
    return null;
  }
  return partAt(sections, line.left, line.right);
}

/// The index of the first of [sections] whose left range holds [left] − 1 or whose right range holds [right] − 1;
/// null for none.
int? partAt(List<HunkKey> sections, int? left, int? right) {
  bool inside(int? number, int start, int count) => number != null && number - 1 >= start && number - 1 < start + count;
  for (var i = 0; i < sections.length; i++) {
    final HunkKey s = sections[i];
    if (inside(left, s.oldStart, s.oldCount) || inside(right, s.newStart, s.newCount)) {
      return i;
    }
  }
  return null;
}

/// The diff read's whitespace mode for [setting] (Story 10.33).
DiffWhitespace diffWhitespaceOf(DiffWhitespaceSetting setting) => switch (setting) {
  DiffWhitespaceSetting.showAll => DiffWhitespace.exact,
  DiffWhitespaceSetting.ignoreChangesInAmount => DiffWhitespace.ignoreSpaceChange,
  DiffWhitespaceSetting.ignoreAll => DiffWhitespace.ignoreAllSpace,
};

/// The ignoring read's entry for [path] (Story 10.41): [listed], or an empty file with the path when the read does not
/// list it.
FileDiff ignoringOf(String path, FileDiff? listed) =>
    listed ??
    FileDiff(
      path: path,
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: const <HunkKey>[],
      hunks: const <Hunk>[],
      removed: 0,
      added: 0,
      fingerprint: '',
    );

/// The blocks of [exact] while whitespace is ignored (Story 10.41): one per exact hunk. An ignoring line and a
/// whitespace line belong to the last exact hunk starting at or before it (by its left number, else its right; before
/// the first, the first; a line without numbers stays with the line before it). A block with no line and no whitespace
/// line goes; none left means only whitespace changed. A block's parts together always hold every exact section of its
/// hunk ([DiffBlock.parts]).
List<DiffBlock> diffBlocks(FileDiff exact, FileDiff ignoring) {
  final List<Hunk> hunks = exact.hunks;
  if (hunks.isEmpty) {
    return const <DiffBlock>[];
  }
  final ({List<List<HunkLine>> lines, List<List<HunkLine>> spaces}) sorted = _blockLines(hunks, ignoring);
  final blocks = <DiffBlock>[];
  for (var b = 0; b < hunks.length; b++) {
    if (sorted.lines[b].isEmpty && sorted.spaces[b].isEmpty) {
      continue;
    }
    blocks.add(_diffBlock(hunks[b], sorted.lines[b], sorted.spaces[b]));
  }
  return blocks;
}

/// The rows of an exact [hunk] (Show all whitespace): every line with its part.
List<DiffRow> exactRows(Hunk hunk) => <DiffRow>[
  for (final HunkLine line in hunk.lines) DiffLineRow(line, part: hunkPartOf(hunk.sections, line)),
];

/// One exact hunk while whitespace is ignored (Story 10.41): the ignoring read's lines and the whitespace-only lines
/// that belong to it. Rust stays the only place that compares lines: everything here is matched by numbers.
@immutable
class DiffBlock {
  const DiffBlock._(this.exact, this.hunk, this.lines, this.whitespaceLines, this.parts, this.foldParts, this._partOf);

  /// The exact read's hunk.
  final Hunk exact;

  /// What the block shows as its hunk: [exact]'s ranges and symbol (a pure addition's gap row anchors at its range),
  /// its lines [lines], its sections every section of every one of [parts] (so every section of [exact]), its counts
  /// the distinct left / right numbers on the ignoring read's changed lines.
  final Hunk hunk;

  /// The ignoring read's lines that belong to it, in order.
  final List<HunkLine> lines;

  /// The listed lines ([FileDiff.whitespaceLines]: whitespace-only lines and the identical lines between them) that
  /// belong to it, in file order.
  final List<HunkLine> whitespaceLines;

  /// Its pickable parts, in the order of their first section: the exact sections its rows touch, tied into one part
  /// where one listed line touches two (by its left number and by its right number), so a pick never takes half of a
  /// line the view shows as one. When a section is touched by no row, all of [exact]'s sections form one part, so a
  /// pick never takes half of a move the ignoring read shows as unchanged.
  final List<List<HunkKey>> parts;

  /// The indices in [parts] of its whitespace-only parts: no ignoring changed line touches them, listed lines do.
  final Set<int> foldParts;

  /// The index in [parts] of each touched section, by its index in [exact]'s sections.
  final Map<int, int> _partOf;

  /// The index in [parts] of [line]: a changed line's by [hunkPartOf], a listed line's by the section holding its left
  /// number, else its right; null for none.
  int? partOf(HunkLine line, {required bool listed}) {
    final List<HunkKey> all = exact.sections;
    final int? section = listed
        ? partAt(all, line.left, null) ?? partAt(all, null, line.right)
        : (_isChange(line) ? hunkPartOf(all, line) : null);
    return section == null ? null : _partOf[section];
  }
}

/// The rows of a file's [hunks] with its unchanged gaps (Story 10.43): the rows are walked in order, and every run of
/// left line numbers that no row holds is one gap — before the first row, between two rows that are not adjacent on
/// the left side (between hunks or blocks, and inside a block) and after the last row up to [leftLineCount]. A row
/// holds its line's left number, a whitespace gap row ([DiffGapRow]) every left number of its lines; rows without one
/// are skipped, and a hunk without any anchors at its [anchors]' `before.start`. A gap that stands at a hunk's start
/// goes first in that hunk's rows (`gapBefore`), the bottom gap last in the last hunk's. [open] says how much of each
/// gap (by [DiffUnchangedRow.key]) is open: its opened lines become plain context rows (no part), and a gap opened
/// whole leaves no row. With no left lines (an added file) there are no gaps.
List<({List<DiffRow> rows, bool gapBefore})> diffUnchangedRows(
  List<List<DiffRow>> hunks, {
  required List<Hunk> anchors,
  required int leftLineCount,
  Map<int, DiffGapOpen> open = const <int, DiffGapOpen>{},
}) {
  final result = <({List<DiffRow> rows, bool gapBefore})>[];
  var next = 0;
  for (var h = 0; h < hunks.length; h++) {
    final rows = <DiffRow>[];
    final int start = hunks[h].map(_heldLefts).expand((lefts) => lefts).firstOrNull ?? anchors[h].before.start + 1;
    final bool gapBefore = leftLineCount > 0 && start - 1 > next;
    if (gapBefore) {
      rows.addAll(_gapRows(open, next, start - 1, top: h == 0));
    }
    next = _addRowsWithGaps(rows, hunks[h], next: math.max(next, start - 1), leftLineCount: leftLineCount, open: open);
    if (h == hunks.length - 1 && leftLineCount > next) {
      rows.addAll(_gapRows(open, next, leftLineCount, top: rows.isEmpty, bottom: true));
    }
    result.add((rows: rows, gapBefore: gapBefore));
  }
  return result;
}

/// One row a hunk shows: a line, or a run of hidden whitespace-only lines (Story 10.41).
sealed class DiffRow {
  const DiffRow();
}

/// A line of a hunk and its [part] ([hunkPartOf]; in a block, [DiffBlock.partOf], or for a changed line in no section
/// the part of the nearest row above, else below, [diffBlockRows]): the part's checkbox goes on its first shown row.
final class DiffLineRow extends DiffRow {
  /// A row showing [line].
  const DiffLineRow(this.line, {this.part, this.joined = false});

  /// The line.
  final HunkLine line;

  /// The index of its part in the hunk's parts ([InspectorDiffHunk.parts]); null for none.
  final int? part;

  /// Whether [part] is not the line's own but the part of a row near it ([diffBlockRows] gives it to a changed line in
  /// no section): side by side such a cell yields the row to the part of the cell it pairs with.
  final bool joined;
}

/// A run of whitespace-only lines the ignoring read does not show, in one row at their place (Story 10.41): closed
/// "N more lines with only whitespace changes" with Show; [open], it stays above its lines with Hide. A run of a
/// whitespace-only [part] is that part's fold (hatched, its checkbox). Without [hideable] (a pick keeps it open) it has
/// no button.
final class DiffGapRow extends DiffRow {
  /// The row of [lines].
  const DiffGapRow(this.lines, {required this.open, required this.hideable, this.part, this.owner});

  /// The one part its lines belong to, null for none or several (Story 10.43): the row carries that part's pick edge,
  /// so a part's edge runs unbroken across it.
  final int? owner;

  /// The hidden lines, in file order: whitespace-only lines and the identical lines between them.
  final List<HunkLine> lines;

  /// Whether its lines show below it.
  final bool open;

  /// Whether it offers Show / Hide.
  final bool hideable;

  /// The index of the whitespace-only part it folds; null for a plain gap.
  final int? part;

  /// How many of [lines] changed only in whitespace: those with an added or removed segment. The identical lines
  /// between them do not count.
  int get count => lines.where(_whitespaceOnly).length;

  /// Its key in the open gaps: its first line's left number.
  int get key => lines.first.left ?? 0;
}

/// The rows of [block] (Story 10.41): the ignoring read's lines in order — a whitespace-only line among them (inside
/// the context) always shows, with its marks — and every other listed line hidden: each run of them between two
/// shown rows (or before the first / after the last) is one [DiffGapRow] at its place, split where a whitespace-only
/// part's lines start or end. A run with no whitespace-only line (only identical lines) gets no row and stays hidden,
/// as jj's "..." between hunks. A gap whose key is in [opened], or every gap when [revealed] (a pick), is open: its
/// lines follow it. A changed row on lines no exact section holds takes the part of the row above it ([_orphansJoined]).
List<DiffRow> diffBlockRows(DiffBlock block, {Set<int> opened = const <int>{}, bool revealed = false}) {
  // A listed line shows when an ignoring line has its left or its right number (a context pair the CLI split over the
  // alternation limit shows as a left-only and a right-only line).
  final Map<int, HunkLine> byLeft = _listedBy(block, (line) => line.left);
  final Map<int, HunkLine> byRight = _listedBy(block, (line) => line.right);
  final List<HunkLine> hidden = _hiddenListed(block);
  final walk = _BlockRowWalk(block, opened: opened, revealed: revealed);
  var h = 0;
  for (final HunkLine line in block.lines) {
    while (h < hidden.length && _listedBefore(hidden[h], line)) {
      walk.hide(hidden[h++]);
    }
    walk.flush();
    final HunkLine? listed = _isChange(line) ? null : byLeft[line.left] ?? byRight[line.right];
    walk.rows.add(
      DiffLineRow(line, part: listed == null ? block.partOf(line, listed: false) : block.partOf(listed, listed: true)),
    );
  }
  while (h < hidden.length) {
    walk.hide(hidden[h++]);
  }
  walk.flush();
  return _orphansJoined(walk.rows);
}

/// [diffBlockRows]' walk over a block: the rows so far, and the run of hidden listed lines not yet in a row.
class _BlockRowWalk {
  _BlockRowWalk(this.block, {required this.opened, required this.revealed});

  final DiffBlock block;
  final Set<int> opened;
  final bool revealed;
  final rows = <DiffRow>[];

  var _run = <HunkLine>[];
  int? _runPart;

  /// Ends the run: its gap row, with its lines after it while open; none for a run with no whitespace-only line.
  void flush() {
    if (_run.isEmpty) {
      return;
    }
    final owners = <int>{for (final HunkLine line in _run) ?block.partOf(line, listed: true)};
    final gap = DiffGapRow(
      _run,
      open: revealed || opened.contains(_run.first.left),
      hideable: !revealed,
      part: _runPart,
      owner: owners.length == 1 ? owners.single : null,
    );
    if (gap.count > 0) {
      rows.add(gap);
      if (gap.open) {
        rows.addAll(<DiffRow>[
          for (final HunkLine line in _run) DiffLineRow(line, part: block.partOf(line, listed: true)),
        ]);
      }
    }
    _run = <HunkLine>[];
  }

  /// Adds the hidden [line] to the run, ending the run first where a whitespace-only part's lines start or end.
  void hide(HunkLine line) {
    // An identical line stays in the run it sits in, so a revealed part keeps its lines contiguous.
    if (_whitespaceOnly(line)) {
      final int? part = block.partOf(line, listed: true);
      final int? fold = part != null && block.foldParts.contains(part) ? part : null;
      if (_run.any(_whitespaceOnly) && fold != _runPart) {
        flush();
      }
      _runPart = fold;
    }
    _run.add(line);
  }
}

/// A run of unchanged lines the diff does not show, in one quiet row at its place (Story 10.43): "N unchanged lines"
/// with controls that open part or all of it. Numbers are left line numbers, 0-based, half-open.
final class DiffUnchangedRow extends DiffRow {
  /// The row of the gap [key] to [end], of which [from] to [to] are still hidden.
  const DiffUnchangedRow({
    required this.key,
    required this.end,
    required this.from,
    required this.to,
    this.top = false,
    this.bottom = false,
  });

  /// The gap's first line: its identity while parts of it open.
  final int key;

  /// Past the gap's last line: [key] to [end] is what one read fetches.
  final int end;

  /// The first still hidden line.
  final int from;

  /// Past the last still hidden line.
  final int to;

  /// Whether the gap stands before the file's first row (nothing above to show lines below).
  final bool top;

  /// Whether the gap runs to the file's end (nothing below to show lines above).
  final bool bottom;

  /// How many lines are still hidden.
  int get count => to - from;
}

/// How many lines ↓ / ↑ open on a gap row, and the largest gap one ↕ opens whole (design calm-study.jsx `STEP`).
const diffGapStep = 20;

/// What a gap row's control opens: its first [diffGapStep] lines (↓), its last (↑), or all.
enum DiffGapExpand {
  /// The first lines, below the row above.
  down,

  /// The last lines, above the row below.
  up,

  /// Every line.
  all,
}

/// How much of one unchanged gap is open (Story 10.43): [down] lines from its top, [up] from its bottom, and the lines
/// the gap's one read returned.
@immutable
class DiffGapOpen {
  /// A gap opened by [down] and [up] lines, read as [lines].
  const DiffGapOpen({this.down = 0, this.up = 0, this.lines = const <HunkLine>[]});

  /// Lines shown from the gap's top.
  final int down;

  /// Lines shown from the gap's bottom.
  final int up;

  /// The gap's lines as the read returned them: context lines with both numbers.
  final List<HunkLine> lines;
}

/// The diff options menu's rows (Story 10.33, design `inspector-study.jsx`): Whitespace — show all (`jj diff`),
/// ignore changes in amount (`-b`), ignore all (`-w`); Context lines — 0, 1, 2, 3 ("jj's default"), 5, 10, 20 plus
/// [contextLines] in order when it is off that list, none checked when null (jj cannot read it), and with
/// [contextFromRepo] the note that the repository's config wins (Story 10.40); side by side with
/// [onScrollTogetherChanged], Side by side — "Scroll sides together", checked while [scrollTogether] (Scroll Sync
/// Study, option A); then the note.
List<ZsMenuEntry> diffOptionsEntries(
  AppLocalizations strings, {
  required DiffWhitespaceSetting whitespace,
  required ValueChanged<DiffWhitespaceSetting> onWhitespaceChanged,
  required int? contextLines,
  required ValueChanged<int>? onContextLinesChanged,
  bool contextFromRepo = false,
  DiffLayoutSetting layout = DiffLayoutSetting.unified,
  bool scrollTogether = true,
  ValueChanged<bool>? onScrollTogetherChanged,
}) {
  final List<int> choices = <int>{...diffContextChoices, ?contextLines}.toList()..sort();
  return <ZsMenuEntry>[
    ZsMenuHeader(strings.diffWhitespaceHead),
    for (final DiffWhitespaceSetting setting in DiffWhitespaceSetting.values)
      ZsMenuItem(
        label: diffWhitespaceLabel(strings, setting),
        cmd: switch (setting) {
          DiffWhitespaceSetting.showAll => 'jj diff', // l10n-ignore: jj's command
          DiffWhitespaceSetting.ignoreChangesInAmount => 'jj diff -b', // l10n-ignore: jj's command
          DiffWhitespaceSetting.ignoreAll => 'jj diff -w', // l10n-ignore: jj's command
        },
        checked: setting == whitespace,
        radio: true,
        identifier: 'diff-options-whitespace-${setting.name}',
        onSelected: () => onWhitespaceChanged(setting),
      ),
    const ZsMenuSeparator(),
    ZsMenuHeader(strings.diffContextHead),
    for (final int n in choices)
      ZsMenuItem(
        label: '$n',
        shortcut: n == 3 ? strings.diffContextDefault : null,
        checked: n == contextLines,
        radio: true,
        identifier: 'diff-options-context-$n',
        onSelected: onContextLinesChanged == null ? null : () => onContextLinesChanged(n),
      ),
    if (contextFromRepo) ZsMenuNote(strings.diffContextFromRepo),
    if (onScrollTogetherChanged != null && layout == DiffLayoutSetting.sideBySide)
      ..._sideBySideEntries(strings, scrollTogether, onScrollTogetherChanged),
    const ZsMenuSeparator(),
    ZsMenuNote(strings.diffOptionsNote),
  ];
}

/// [setting]'s label in the diff options menu and Settings.
String diffWhitespaceLabel(AppLocalizations strings, DiffWhitespaceSetting setting) => switch (setting) {
  DiffWhitespaceSetting.showAll => strings.diffWhitespaceShowAll,
  DiffWhitespaceSetting.ignoreChangesInAmount => strings.diffWhitespaceIgnoreAmount,
  DiffWhitespaceSetting.ignoreAll => strings.diffWhitespaceIgnoreAll,
};

/// The diff options menu's side-by-side rows: the heading and "Scroll sides together", checked while [scrollTogether].
List<ZsMenuEntry> _sideBySideEntries(
  AppLocalizations strings,
  bool scrollTogether,
  ValueChanged<bool> onScrollTogetherChanged,
) => <ZsMenuEntry>[
  const ZsMenuSeparator(),
  ZsMenuHeader(strings.diffSideBySideHead),
  ZsMenuItem(
    label: strings.diffScrollTogether,
    checked: scrollTogether,
    identifier: 'diff-options-scroll-together',
    onSelected: () => onScrollTogetherChanged(!scrollTogether),
  ),
];

String _withoutLineBreak(String full) {
  final String text = full.endsWith('\n') ? full.substring(0, full.length - 1) : full;
  return text.endsWith('\r') ? text.substring(0, text.length - 1) : text;
}

bool _isChange(HunkLine line) =>
    line.kind == HunkLineKind.removed || line.kind == HunkLineKind.added || line.kind == HunkLineKind.changed;

/// [rows] with every changed line row of no part given the part of the nearest row above that has one, else of the
/// nearest below. The ignoring read can show an exact context line as changed (it aligns its lines differently); such a
/// row lies in no exact section, and without a part the strip and the checkbox would break off at it. It ties nothing:
/// tying the parts above and below could join parts that have nothing to do with each other.
List<DiffRow> _orphansJoined(List<DiffRow> rows) {
  int? partOf(DiffRow row) => switch (row) {
    DiffLineRow(:final int? part) => part,
    DiffGapRow(:final int? part, :final int? owner) => part ?? owner,
    DiffUnchangedRow() => null,
  };
  // Before the first row with a part, the nearest below is the first part at all.
  int? above = rows.map(partOf).nonNulls.firstOrNull;
  final joined = <DiffRow>[];
  for (final row in rows) {
    if (row case DiffLineRow(:final HunkLine line, part: null) when _isChange(line)) {
      joined.add(DiffLineRow(line, part: above, joined: above != null));
    } else {
      above = partOf(row) ?? above;
      joined.add(row);
    }
  }
  return joined;
}

/// The context-line choices of the diff options menu and Settings › General › Diffs.
const diffContextChoices = <int>[0, 1, 2, 3, 5, 10, 20];

/// Whether a listed line ([FileDiff.whitespaceLines]) changed only in whitespace: the backend marks it; an identical
/// line between two such lines has one equal segment.
bool _whitespaceOnly(HunkLine line) => line.segments.any((segment) => segment.kind != SegmentKind.equal);

/// A context [line]'s side-by-side row: its left cell and its right cell, each null without that side's number.
(HunkLine?, HunkLine?) _contextRow(HunkLine line, {required bool swapped}) => (
  line.left == null
      ? null
      : _sideCell(<HunkLine>[line], HunkLineKind.context, left: true, number: line.left, swapped: swapped),
  line.right == null
      ? null
      : _sideCell(<HunkLine>[line], HunkLineKind.context, left: false, number: line.right, swapped: swapped),
);

/// The end of the run of removed, added and changed lines that starts at [start] in [lines]: the next context or
/// conflict header line, else the end of [lines].
int _runEnd(List<HunkLine> lines, int start) {
  var i = start;
  while (i < lines.length) {
    final HunkLineKind kind = lines[i].kind;
    if (kind == HunkLineKind.context || kind == HunkLineKind.conflictHeader) {
      break;
    }
    i++;
  }
  return i;
}

/// The side-by-side rows of [run]: its left cells and its right cells paired row by row, the shorter side's cells null.
List<(HunkLine?, HunkLine?)> _runRows(List<HunkLine> run, {required bool swapped}) {
  final List<HunkLine> lefts = _sideCells(run, left: true, swapped: swapped);
  final List<HunkLine> rights = _sideCells(run, left: false, swapped: swapped);
  return <(HunkLine?, HunkLine?)>[
    for (var k = 0; k < math.max(lefts.length, rights.length); k++)
      (k < lefts.length ? lefts[k] : null, k < rights.length ? rights[k] : null),
  ];
}

/// The cells of [run]'s distinct numbers on one side, in order.
List<HunkLine> _sideCells(List<HunkLine> run, {required bool left, required bool swapped}) {
  final numbers = <int>[];
  final groups = <int, List<HunkLine>>{};
  for (final line in run) {
    if ((left ? line.left : line.right) case final int number) {
      if (groups[number] case final List<HunkLine> group) {
        group.add(line);
      } else {
        numbers.add(number);
        groups[number] = <HunkLine>[line];
      }
    }
  }
  final HunkLineKind kind = left ? HunkLineKind.removed : HunkLineKind.added;
  return <HunkLine>[
    for (final int number in numbers) _sideCell(groups[number]!, kind, left: left, number: number, swapped: swapped),
  ];
}

/// The cell of one side's runs of [group], numbered [number]; under a [swapped] conflict term the left side's runs are
/// the added ones.
HunkLine _sideCell(
  List<HunkLine> group,
  HunkLineKind kind, {
  required bool left,
  required int? number,
  required bool swapped,
}) {
  final SegmentKind own = left == !swapped ? SegmentKind.removed : SegmentKind.added;
  final segments = <Segment>[];
  for (final line in group) {
    for (final Segment segment in line.segments) {
      if (segment.kind != SegmentKind.equal && segment.kind != own) {
        continue;
      }
      final Segment? previous = segments.lastOrNull;
      if (previous != null && previous.kind == segment.kind) {
        segments.last = Segment(kind: segment.kind, text: previous.text + segment.text);
      } else {
        segments.add(segment);
      }
    }
  }
  return HunkLine(
    kind: kind,
    text: segments.map((s) => s.text).join(),
    segments: segments,
    left: left ? number : null,
    right: left ? null : number,
  );
}

/// The lines of [ignoring]'s hunks and its whitespace lines, each in the list of the block of [hunks] it belongs to
/// ([_blockOf]).
({List<List<HunkLine>> lines, List<List<HunkLine>> spaces}) _blockLines(List<Hunk> hunks, FileDiff ignoring) {
  var previous = 0;
  final lines = <List<HunkLine>>[for (final _ in hunks) <HunkLine>[]];
  final spaces = <List<HunkLine>>[for (final _ in hunks) <HunkLine>[]];
  for (final Hunk hunk in ignoring.hunks) {
    for (final HunkLine line in hunk.lines) {
      previous = _blockOf(hunks, line, previous);
      lines[previous].add(line);
    }
  }
  for (final HunkLine line in ignoring.whitespaceLines) {
    previous = _blockOf(hunks, line, previous);
    spaces[previous].add(line);
  }
  return (lines: lines, spaces: spaces);
}

/// The index of the last of [hunks] starting at or before [line], by its left number, else its right (before the
/// first, the first); for a line without numbers [previous], the block of the line before it.
int _blockOf(List<Hunk> hunks, HunkLine line, int previous) {
  final int? number = line.left ?? line.right;
  if (number == null) {
    return previous;
  }
  var at = 0;
  for (var i = 0; i < hunks.length; i++) {
    final int start = line.left != null ? hunks[i].before.start : hunks[i].after.start;
    if (start <= number - 1) {
      at = i;
    }
  }
  return at;
}

/// The block of the exact [hunk] with the ignoring [lines] and the listed lines [spaces] that belong to it.
DiffBlock _diffBlock(Hunk hunk, List<HunkLine> lines, List<HunkLine> spaces) {
  final List<HunkKey> all = hunk.sections;
  final Set<int> changed = _changedSections(all, lines);
  final ({List<List<int>> parts, bool merged}) tied = _blockParts(all, changed, spaces);
  final List<List<int>> parts = tied.parts;
  final partOf = <int, int>{
    for (var p = 0; p < parts.length; p++)
      for (final int section in parts[p]) section: p,
  };
  return DiffBlock._(
    hunk,
    Hunk(
      before: hunk.before,
      after: hunk.after,
      symbol: hunk.symbol,
      sections: <HunkKey>[
        for (final List<int> part in parts)
          for (final int section in part) all[section],
      ],
      removed: _distinct(lines, (line) => line.left),
      added: _distinct(lines, (line) => line.right),
      lines: lines,
    ),
    lines,
    spaces,
    <List<HunkKey>>[
      for (final List<int> part in parts) <HunkKey>[for (final int section in part) all[section]],
    ],
    <int>{
      for (var p = 0; p < parts.length; p++)
        if (!tied.merged && !parts[p].any(changed.contains)) p,
    },
    partOf,
  );
}

/// The indices of the sections of [all] that a changed line of [lines] lies in ([hunkPartOf]).
Set<int> _changedSections(List<HunkKey> all, List<HunkLine> lines) => <int>{
  for (final HunkLine line in lines)
    if (_isChange(line))
      if (hunkPartOf(all, line) case final int section) section,
};

/// A block's parts as indices into its sections [all] ([DiffBlock.parts]): the [changed] sections and those the listed
/// lines [spaces] touch, grouped; `merged` when one section is untouched and all sections form one part.
({List<List<int>> parts, bool merged}) _blockParts(List<HunkKey> all, Set<int> changed, List<HunkLine> spaces) {
  // Sections one listed line touches by both numbers are tied (a small union-find).
  final tie = <int>[for (var i = 0; i < all.length; i++) i];
  final touched = <int>{...changed};
  for (final line in spaces) {
    final int? left = partAt(all, line.left, null);
    final int? right = partAt(all, null, line.right);
    touched.addAll(<int>[?left, ?right]);
    if (left != null && right != null) {
      tie[_root(tie, left)] = _root(tie, right);
    }
  }
  // A section no row touches holds lines the ignoring read matched elsewhere (half of a move the exact read anchors
  // across); picking only the touched sections would commit that move half. So all sections form one part, and it
  // is never a fold: its pick may commit a moved line.
  // shortcut: finer picks in such a block need the exact view; tying each untouched section to the section of its
  // partner in the ignoring read would keep them, but needs that read's old-to-new number map in Dart. Upgrade when
  // part picks in such blocks matter.
  final bool merged = touched.length < all.length;
  if (merged) {
    for (var i = 0; i < all.length; i++) {
      tie[_root(tie, i)] = _root(tie, 0);
      touched.add(i);
    }
  }
  final groups = <int, List<int>>{};
  for (var i = 0; i < all.length; i++) {
    if (touched.contains(i)) {
      groups.putIfAbsent(_root(tie, i), () => <int>[]).add(i);
    }
  }
  return (parts: groups.values.toList(), merged: merged);
}

/// The root of [i] in the union-find [tie], each entry on the way pointed at it.
int _root(List<int> tie, int i) => tie[i] == i ? i : tie[i] = _root(tie, tie[i]);

/// How many distinct numbers on [side] the changed lines of [lines] carry.
int _distinct(List<HunkLine> lines, HunkLineSide side) => <int>{
  for (final HunkLine line in lines)
    if (_isChange(line)) ?side(line),
}.length;

/// The left numbers [row] holds: its line's, or every left number of a whitespace gap row's lines; an unchanged gap row
/// holds none.
List<int> _heldLefts(DiffRow row) => switch (row) {
  DiffLineRow(:final HunkLine line) => <int>[?line.left],
  DiffGapRow(:final List<HunkLine> lines) => <int>[for (final HunkLine line in lines) ?line.left],
  DiffUnchangedRow() => const <int>[],
};

/// The rows of the unchanged gap [from] to [to] as [open] says: its lines opened at the top, its row while any line
/// stays hidden, its lines opened at the bottom. The row counts off only the lines shown: a read that stopped short
/// (the file ended earlier) leaves the rest counted.
List<DiffRow> _gapRows(Map<int, DiffGapOpen> open, int from, int to, {bool top = false, bool bottom = false}) {
  final DiffGapOpen state = open[from] ?? const DiffGapOpen();
  final int count = to - from;
  final int down = math.min(state.down, count);
  final int up = math.min(state.up, count - down);
  final List<DiffRow> above = _openedRows(state, from, from + down);
  final List<DiffRow> below = _openedRows(state, to - up, to);
  return <DiffRow>[
    ...above,
    if (above.length + below.length < count)
      DiffUnchangedRow(
        key: from,
        end: to,
        from: from + above.length,
        to: to - below.length,
        top: top,
        bottom: bottom,
      ),
    ...below,
  ];
}

/// The rows of [state]'s lines whose left number − 1 lies in [start] to [end].
List<DiffRow> _openedRows(DiffGapOpen state, int start, int end) => <DiffRow>[
  for (final HunkLine line in state.lines)
    if (line.left case final int left when left - 1 >= start && left - 1 < end) DiffLineRow(line),
];

/// Adds [hunk]'s rows to [rows], each after the gap that stands before it on the left side; [next] is the last left
/// number held so far. Returns the last left number held after them.
int _addRowsWithGaps(
  List<DiffRow> rows,
  List<DiffRow> hunk, {
  required int next,
  required int leftLineCount,
  required Map<int, DiffGapOpen> open,
}) {
  var reached = next;
  for (final row in hunk) {
    final List<int> lefts = _heldLefts(row);
    if (lefts.isNotEmpty) {
      final int first = lefts.reduce(math.min);
      if (leftLineCount > 0 && first - 1 > reached) {
        rows.addAll(_gapRows(open, reached, first - 1));
      }
      reached = math.max(reached, lefts.reduce(math.max));
    }
    rows.add(row);
  }
  return reached;
}

/// [block]'s listed lines by their number on [side]; for a number held twice, the later line.
Map<int, HunkLine> _listedBy(DiffBlock block, HunkLineSide side) => <int, HunkLine>{
  for (final HunkLine line in block.whitespaceLines)
    if (side(line) case final int number) number: line,
};

/// [block]'s listed lines whose left number and right number no ignoring line has.
List<HunkLine> _hiddenListed(DiffBlock block) {
  final shownLeft = <int>{for (final HunkLine line in block.lines) ?line.left};
  final shownRight = <int>{for (final HunkLine line in block.lines) ?line.right};
  return <HunkLine>[
    for (final HunkLine line in block.whitespaceLines)
      if (!shownLeft.contains(line.left) && !shownRight.contains(line.right)) line,
  ];
}

/// Whether the listed line [space] comes before the ignoring [line]: both lists are in file order, and a whitespace line
/// carries both numbers.
bool _listedBefore(HunkLine space, HunkLine line) => switch ((line.left, line.right)) {
  (final int left, _) => space.left! < left,
  (null, final int right) => space.right! < right,
  _ => false,
};

/// What a hunk needs to keep its numbers in view (Stories 10.38, 10.52, deferred-work I1): the file's horizontal
/// scroll and the number columns' digits and width (the file's largest number).
@immutable
class DiffPin {
  /// The pin of one file's lines.
  const DiffPin({
    required this.horizontal,
    required this.digits,
    required this.numberWidth,
    this.rightHorizontal,
    this.widths,
  });

  /// The file's horizontal scroll: unified pins the number columns against it, side by side moves each cell's text
  /// with it (with [rightHorizontal] only the left side's); null when the lines do not scroll (nothing moves).
  final ScrollController? horizontal;

  /// Side by side with the sides scrolling apart, the right side's horizontal scroll; null: the right side follows
  /// [horizontal].
  final ScrollController? rightHorizontal;

  /// Side by side with the sides scrolling apart, where each cell reports how far its text overflows it; null
  /// otherwise.
  final DiffSideWidths? widths;

  /// A number column's width in digits.
  final int digits;

  /// A number column's width in points.
  final double numberWidth;
}

/// [InspectorDiffView]'s well: the bar over the body, filling a [bounded] height or keeping its content's.
class _DiffViewFrame extends StatelessWidget {
  const _DiffViewFrame({required this.view, required this.bounded});

  final InspectorDiffView view;
  final bool bounded;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final bool viewed = view.viewed && view.onViewedChanged != null;
    return Container(
      key: const ValueKey<String>('inspector-diff'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.codeBg,
        border: Border.all(color: viewed ? colors.addEdge : colors.flBorder),
        borderRadius: BorderRadius.circular(metrics.radiusWell),
      ),
      child: Column(
        mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DiffBar(view: view, viewed: viewed, colors: colors, strings: strings),
          _DiffFrameBody(view: view, bounded: bounded, viewed: viewed, colors: colors, strings: strings),
        ],
      ),
    );
  }
}

/// [_DiffViewFrame]'s bar: the path, the layout toggle, Viewed and the diff options menu.
class _DiffBar extends StatelessWidget {
  const _DiffBar({required this.view, required this.viewed, required this.colors, required this.strings});

  final InspectorDiffView view;
  final bool viewed;
  final ZsColors colors;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<bool>? onViewedChanged = view.onViewedChanged;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.flBorder)),
      ),
      child: Row(
        spacing: 8,
        children: <Widget>[
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: _DiffPath(path: view.path, copyPath: view.copyPath),
            ),
          ),
          ZsSegmented<DiffLayoutSetting>(
            size: ZsSegmentedSize.sm,
            label: strings.inspectorDiffLayout,
            identifier: 'inspector-diff-layout',
            value: view.layout,
            onChanged: view.onLayoutChanged,
            segments: <ZsSegment<DiffLayoutSetting>>[
              ZsSegment(
                value: DiffLayoutSetting.unified,
                icon: ZI.splitInline,
                tooltip: strings.inspectorDiffUnified,
              ),
              ZsSegment(
                value: DiffLayoutSetting.sideBySide,
                icon: ZI.splitSide,
                tooltip: strings.inspectorDiffSideBySide,
              ),
            ],
          ),
          if (onViewedChanged != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _ViewedToggle(viewed: viewed, enabled: view.viewedEnabled, onChanged: onViewedChanged),
            ),
          if ((view.onWhitespaceChanged, view.optionsMenu) case (
            final ValueChanged<DiffWhitespaceSetting> onWhitespaceChanged,
            final ZsMenuController menu,
          ))
            _DiffOptionsMenu(view: view, menu: menu, onWhitespaceChanged: onWhitespaceChanged),
        ],
      ),
    );
  }
}

/// [_DiffViewFrame]'s body under the bar: the folded row, the refusal, the notes, the lines or their skeleton; in a
/// [bounded] frame it fills the rest, scrolling the notes and the folded row.
class _DiffFrameBody extends StatelessWidget {
  const _DiffFrameBody({
    required this.view,
    required this.bounded,
    required this.viewed,
    required this.colors,
    required this.strings,
  });

  final InspectorDiffView view;
  final bool bounded;
  final bool viewed;
  final ZsColors colors;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<bool>? onViewedChanged = view.onViewedChanged;
    final Widget body;
    if (onViewedChanged != null && viewed) {
      body = _DiffFolded(onViewedChanged: onViewedChanged, colors: colors, strings: strings);
    } else if (view.error case final ZanshinFfiException error?) {
      body = _DiffNote(error.context ?? error.code);
    } else if (view.diff case final FileDiff diff?) {
      final Widget mode = _DiffModeNote(view: view, strings: strings);
      body = diff.binary || diff.hunks.isEmpty
          ? _DiffNoLines(diff: diff, mode: mode, strings: strings)
          : _DiffBody(
              // A new file starts at the top and the left; its opened parts reset with the file and the mode.
              key: ValueKey<(String, DiffWhitespaceSetting)>((view.path, view.whitespace)),
              diff: diff,
              ignoring: view.ignoring,
              revealAll: view.revealAll,
              mode: diff.modeChange ? mode : null,
              layout: view.layout,
              scrollTogether: view.scrollTogether,
              wordMarks: view.wordMarks,
              bounded: bounded,
              readLines: view.readLines,
              linesRevision: view.linesRevision,
              partPicked: view.partPicked,
              onPartToggled: view.onPartToggled,
              lineMenu: view.lineMenu,
              partSource: view.partSource,
              lifted: view.lifted,
            );
    } else {
      // The file's diff is still being read: the code lines' skeleton (design sync #38).
      body = InspectorLoadingCode(sideBySide: view.layout == DiffLayoutSetting.sideBySide);
    }
    // The notes and the folded row sit at the top of a bounded body; the lines scroll there themselves.
    final scrolls = body is _DiffBody;
    return !bounded ? body : Expanded(child: scrolls ? body : SingleChildScrollView(child: body));
  }
}

/// A viewed file folded into one green row; a click unfolds it and clears Viewed.
class _DiffFolded extends StatelessWidget {
  const _DiffFolded({required this.onViewedChanged, required this.colors, required this.strings});

  final ValueChanged<bool> onViewedChanged;
  final ZsColors colors;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) => InspectorFlatButton(
    identifier: 'inspector-diff-folded',
    label: strings.inspectorViewedFolded,
    onPressed: () => onViewedChanged(false),
    builder: (status) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      color: status.hovered ? colors.addBgHi : colors.addBg,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: <Widget>[
          ZanshinIcon(ZI.check, size: ZsIconSize.sm, color: colors.add),
          Flexible(
            child: Text(
              strings.inspectorViewedFolded,
              style: ZsType.secondary.copyWith(fontSize: ZsType.fsSm, color: colors.add),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The mode-change note; with [InspectorDiffView.modePicked] it leads with its checkbox.
class _DiffModeNote extends StatelessWidget {
  const _DiffModeNote({required this.view, required this.strings});

  final InspectorDiffView view;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final bool? modePicked = view.modePicked;
    return modePicked == null
        ? _DiffNote(strings.inspectorDiffModeChange)
        : Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: <Widget>[
                InspectorCheck(
                  value: modePicked,
                  child: ZsCheckbox(
                    value: modePicked,
                    onChanged: (_) => view.onModeToggled?.call(),
                    label: strings.inspectorModeCheck,
                    size: ZsCheckboxSize.sm,
                    identifier: 'inspector-mode-check',
                  ),
                ),
                Expanded(child: _DiffNote(strings.inspectorDiffModeChange)),
              ],
            ),
          );
  }
}

/// A [diff] without lines to show: a binary file's note under its [mode] note when the mode changed; otherwise the
/// [mode] note, or the no-lines note.
class _DiffNoLines extends StatelessWidget {
  const _DiffNoLines({required this.diff, required this.mode, required this.strings});

  final FileDiff diff;
  final Widget mode;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) => diff.binary
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (diff.modeChange) mode,
            _DiffNote(strings.inspectorDiffBinary),
          ],
        )
      : (diff.modeChange ? mode : _DiffNote(strings.inspectorDiffNoLines));
}

/// The diff options menu (Story 10.33): the last control, its glyph `--accent` while a value is off its default.
class _DiffOptionsMenu extends StatelessWidget {
  const _DiffOptionsMenu({required this.view, required this.menu, required this.onWhitespaceChanged});

  final InspectorDiffView view;
  final ZsMenuController menu;
  final ValueChanged<DiffWhitespaceSetting> onWhitespaceChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final DiffWhitespaceSetting whitespace = view.whitespace;
    final String mode = diffWhitespaceLabel(strings, whitespace);
    final int? lines = view.contextLines;
    return ZsMenuButton(
      label: lines == null ? strings.inspectorDiffOptionsUnreadable(mode) : strings.inspectorDiffOptions(mode, lines),
      controller: menu,
      icon: ZI.viewOptions,
      iconOnly: true,
      active: whitespace != DiffWhitespaceSetting.showAll || lines != 3,
      variant: ZsButtonVariant.ghost,
      identifier: 'inspector-diff-options',
      entries: diffOptionsEntries(
        strings,
        whitespace: whitespace,
        onWhitespaceChanged: onWhitespaceChanged,
        contextLines: lines,
        contextFromRepo: view.contextFromRepo,
        onContextLinesChanged: view.onContextLinesChanged,
        layout: view.layout,
        scrollTogether: view.scrollTogether,
        onScrollTogetherChanged: view.onScrollTogetherChanged,
      ),
    );
  }
}

/// The Viewed toggle (DS content.css:40-44): a checkbox role around a presentational add-tone [ZsCheckbox] and
/// "Viewed".
class _ViewedToggle extends StatelessWidget {
  const _ViewedToggle({required this.viewed, required this.enabled, required this.onChanged});

  final bool viewed;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return ZsTooltip(
      message: viewed ? strings.inspectorMarkNotViewed : strings.inspectorMarkViewed,
      child: InspectorFlatButton(
        identifier: 'inspector-viewed',
        label: strings.inspectorViewed,
        checked: viewed,
        radius: ZsMetrics.of(context).radiusTag,
        enabled: enabled,
        onPressed: () => onChanged(!viewed),
        builder: (status) => _ViewedFace(viewed: viewed, status: status),
      ),
    );
  }
}

/// The Viewed toggle's face in [status]: an add-tone box with the checkbox and "Viewed" when [viewed].
class _ViewedFace extends StatelessWidget {
  const _ViewedFace({required this.viewed, required this.status});

  final bool viewed;
  final ZsControlStatus status;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final (Color fill, Color edge, Color ink) = viewed
        ? (status.hovered ? colors.addBgHi : colors.addBg, colors.addRing, colors.add)
        : status.hovered
        ? (colors.flHover, colors.borderStrong, colors.text)
        : (colors.flHover.withValues(alpha: 0), colors.border, colors.textMuted);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: edge),
        borderRadius: BorderRadius.circular(metrics.radiusTag),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: <Widget>[
          ZsCheckbox(
            value: viewed,
            presentational: true,
            size: ZsCheckboxSize.sm,
            tone: ZsCheckboxTone.add,
          ),
          Text(
            strings.inspectorViewed,
            style: ZsType.control.copyWith(fontSize: ZsType.fsXs, color: ink),
          ),
        ],
      ),
    );
  }
}

/// The lines of one file's hunks with their scrolling (see [InspectorDiffView]): keyed by the path, so a new file
/// starts at the top and the left.
// WHY: Flutter needs a State for the body's vertical and horizontal ScrollControllers.
// ignore: extra_lints/avoid_stateful_widget
class _DiffBody extends StatefulWidget {
  const _DiffBody({
    required this.diff,
    required this.ignoring,
    required this.revealAll,
    required this.mode,
    required this.layout,
    required this.scrollTogether,
    required this.wordMarks,
    required this.bounded,
    required this.readLines,
    required this.linesRevision,
    required this.partPicked,
    required this.onPartToggled,
    required this.lineMenu,
    required this.partSource,
    required this.lifted,
    super.key,
  });

  final FileDiff diff;
  final FileDiff? ignoring;
  final bool revealAll;
  final Widget? mode;
  final DiffLayoutSetting layout;
  final bool scrollTogether;
  final bool wordMarks;
  final bool bounded;
  final HunkLinesRead? readLines;
  final Object? linesRevision;
  final HunkPartPicked? partPicked;
  final ValueChanged<HunkKey>? onPartToggled;
  final DiffLineMenu? lineMenu;
  final InspectorPartSource? partSource;
  final InspectorHunkLifted? lifted;

  /// Whether the sides scroll apart: side by side with "Scroll sides together" off.
  bool get _apart => layout == DiffLayoutSetting.sideBySide && !scrollTogether;

  @override
  State<_DiffBody> createState() => _DiffBodyState();
}

class _DiffBodyState extends State<_DiffBody> {
  final _body = _DiffBodyController();

  @override
  void didUpdateWidget(_DiffBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._apart != oldWidget._apart) {
      _body.restartHorizontal();
    }
    _body.follow(
      old: oldWidget.diff,
      now: widget.diff,
      oldRevision: oldWidget.linesRevision,
      revision: widget.linesRevision,
      parts: widget.partPicked != null,
      read: widget.readLines,
    );
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _body,
    builder: (context, _) => _DiffBodyLines(body: widget, controller: _body),
  );
}

/// What a [_DiffBody] owns beside its widget: the scroll controllers, the line menu, the opened gaps with their reads,
/// and the part the pointer rests on. The body hands it the diff as it changes; it notifies where the body used to
/// rebuild.
class _DiffBodyController extends ChangeNotifier {
  // Unbounded, the vertical controller stays unattached: the body scrolls only sideways, its host scrolls it down.
  final vertical = ScrollController();

  // Moves the vertical scroll view with its position when a mode switch rebuilds the scroll views around it.
  final GlobalKey verticalKey = GlobalKey();

  /// Each side's widest overflow while the sides scroll apart.
  final widths = DiffSideWidths();

  final menu = ZsMenuController();

  // The gaps the user opened, by their first left number (Story 10.41); the key resets them with the file and the mode.
  final opened = <int>{};

  // The unchanged gaps the user opened (Story 10.43), by their first left line; the key resets them with the file and
  // the mode, a new diff (another fingerprint) here, and a new lines revision reads them again. A read in flight belongs
  // to its generation.
  final gaps = <int, DiffGapOpen>{};
  final reading = <int>{};
  var _generation = 0;

  // The line menu's rows: built for the line it opens on, when it opens.
  var menuEntries = const <ZsMenuEntry>[];

  // The part whose rows the pointer is on, and the part whose grip strip it is on: their strips light up.
  ({int hunk, int part})? hot;
  ({int hunk, int part})? grip;

  // A read may finish after this controller is disposed.
  var _disposed = false;

  // The horizontal scroll (the left side's while the sides scroll apart) and the right side's, attached only then.
  var _horizontal = ScrollController();
  var _rightHorizontal = ScrollController();

  /// The horizontal scroll; while the sides scroll apart, the left side's.
  ScrollController get horizontal => _horizontal;

  /// The right side's horizontal scroll while the sides scroll apart.
  ScrollController get rightHorizontal => _rightHorizontal;

  /// The pin of the lines, [digits] wide in number columns of [numberWidth]; [apart]: the sides scroll apart.
  DiffPin pin({required bool apart, required int digits, required double numberWidth}) => DiffPin(
    horizontal: _horizontal,
    rightHorizontal: apart ? _rightHorizontal : null,
    widths: apart ? widths : null,
    digits: digits,
    numberWidth: numberWidth,
  );

  /// The sides start or stop scrolling apart, which puts the horizontal scrolls on other scroll views: both start anew
  /// at the right side's offset, which is the shared one while the sides scroll together. Turning together on brings
  /// the left side to the right one (inside the shared extent); turning it off keeps both where they were.
  void restartHorizontal() {
    final ScrollController left = _horizontal;
    final ScrollController right = _rightHorizontal;
    final double leftOffset = left.hasClients ? left.offset : left.initialScrollOffset;
    final double start = right.hasClients ? right.offset : leftOffset;
    _horizontal = ScrollController(initialScrollOffset: start);
    _rightHorizontal = ScrollController(initialScrollOffset: start);
    // The old scroll views let go of them in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      left.dispose();
      right.dispose();
    }, debugLabel: 'InspectorDiffView.restartHorizontal');
  }

  /// The body went from [old] at [oldRevision] to [now] at [revision]: a new diff drops the opened gaps, a new lines
  /// revision reads them again through [read]. Without [parts] (no part can be picked) no part is hot.
  void follow({
    required FileDiff old,
    required FileDiff now,
    required Object? oldRevision,
    required Object? revision,
    required bool parts,
    required HunkLinesRead? read,
  }) {
    // The fingerprint ignores line numbers: a reload that only shifts the hunks moves every gap too.
    final List<Hunk> hunks = now.hunks;
    final bool moved =
        old.leftLineCount != now.leftLineCount ||
        old.hunks.length != hunks.length ||
        Iterable<int>.generate(hunks.length).any(
          (i) => old.hunks[i].before != hunks[i].before || old.hunks[i].after != hunks[i].after,
        );
    if (old.fingerprint != now.fingerprint || moved) {
      opened.clear();
      gaps.clear();
      reading.clear();
      _generation++;
      // A row that unmounts under the pointer reports no exit.
      hot = null;
      grip = null;
    } else if (oldRevision != revision) {
      // Same changes at another revision (a rewrite): the unchanged lines may differ, so open gaps read again.
      reading.clear();
      _generation++;
      for (final MapEntry<int, DiffGapOpen>(:key, :value) in gaps.entries.toList()) {
        unawaited(_reread(key, value, read));
      }
    }
    if (!parts) {
      hot = null;
      grip = null;
    }
  }

  /// The pointer entered a row of [part] in the hunk at [hunk] (null: a row of none), or left the hunk (null: then it
  /// is on no strip either).
  void hover(int hunk, int? part) {
    final ({int hunk, int part})? now = part == null ? null : (hunk: hunk, part: part);
    final ({int hunk, int part})? onGrip = part == null ? null : grip;
    if (now != hot || onGrip != grip) {
      hot = now;
      grip = onGrip;
      notifyListeners();
    }
  }

  /// The pointer entered [part]'s grip strip in the hunk at [hunk], or left it (null).
  void hoverGrip(int hunk, int? part) {
    final ({int hunk, int part})? now = part == null ? null : (hunk: hunk, part: part);
    if (now != grip) {
      grip = now;
      notifyListeners();
    }
  }

  /// Opens the line menu with [entries] at [local], the pointer's position in the body.
  void openLineMenu(List<ZsMenuEntry> entries, Offset local) {
    menuEntries = entries;
    notifyListeners();
    menu.open(position: local);
  }

  /// Opens or closes the whitespace gap at [key].
  void toggleGap(int key) {
    if (!opened.remove(key)) {
      opened.add(key);
    }
    notifyListeners();
  }

  /// Opens [gap] by [how]: its first 20 lines, its last 20, or all of them. The first use reads the gap's whole range
  /// once through [read]; while it runs the gap's controls are inert, and a refusal leaves it closed.
  Future<void> expand(
    DiffUnchangedRow gap,
    DiffGapExpand how,
    HunkLinesRead read,
  ) async {
    if (reading.contains(gap.key)) {
      return;
    }
    DiffGapOpen state = gaps[gap.key] ?? const DiffGapOpen();
    if (!gaps.containsKey(gap.key)) {
      final int generation = _generation;
      reading.add(gap.key);
      notifyListeners();
      List<HunkLine>? lines;
      try {
        lines = await read(gap.key, gap.end);
      } on ZanshinFfiException {
        // A refusal leaves the gap closed; the read already logged it.
        // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
      } on RepoHandleClosedError {
        // The project closed: the gap stays closed.
      } finally {
        // Any failure frees the controls again, so a later click retries.
        if (!_disposed && generation == _generation) {
          reading.remove(gap.key);
          notifyListeners();
        }
      }
      // An empty read opens nothing: the gap stays closed, and the next click reads again.
      if (lines == null || lines.isEmpty || _disposed || generation != _generation) {
        return;
      }
      state = DiffGapOpen(lines: lines);
    }
    final DiffGapOpen grown = switch (how) {
      DiffGapExpand.down => DiffGapOpen(down: state.down + diffGapStep, up: state.up, lines: state.lines),
      DiffGapExpand.up => DiffGapOpen(down: state.down, up: state.up + diffGapStep, lines: state.lines),
      DiffGapExpand.all => DiffGapOpen(down: gap.end - gap.key - state.up, up: state.up, lines: state.lines),
    };
    gaps[gap.key] = grown;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    vertical.dispose();
    _horizontal.dispose();
    _rightHorizontal.dispose();
    widths.dispose();
    menu.dispose();
    super.dispose();
  }

  /// Reads the open gap at [key] again over its range through [read] and keeps its [open] extent; meanwhile its old
  /// lines show and its controls are inert. A refusal, an empty read or no [read] closes it.
  Future<void> _reread(int key, DiffGapOpen open, HunkLinesRead? read) async {
    final int? end = open.lines.lastOrNull?.left;
    if (read == null || end == null) {
      gaps.remove(key);
      return;
    }
    final int generation = _generation;
    reading.add(key);
    List<HunkLine>? lines;
    try {
      lines = await read(key, end);
    } on ZanshinFfiException {
      // The read already logged it.
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: the gap closes.
    }
    if (_disposed || generation != _generation) {
      return;
    }
    reading.remove(key);
    if (lines == null || lines.isEmpty) {
      gaps.remove(key);
    } else {
      gaps[key] = DiffGapOpen(down: open.down, up: open.up, lines: lines);
    }
    notifyListeners();
  }
}

/// The number columns' width in digits for [diff] (or its [ignoring] read): the largest number the file can show, so
/// every hunk's numbers line up and a gap that opens keeps them in place.
int _digitsOf(FileDiff diff, FileDiff? ignoring) {
  var largest = 0;
  final Iterable<HunkLine> lines = ignoring == null
      ? diff.hunks.expand((hunk) => hunk.lines)
      : ignoring.hunks.expand((hunk) => hunk.lines).followedBy(ignoring.whitespaceLines);
  for (final line in lines) {
    largest = math.max(largest, math.max(line.left ?? 0, line.right ?? 0));
  }
  // A gap row can open the file's last lines: its last left number, and its right one shifted by the changes.
  largest = math.max(largest, diff.leftLineCount + math.max(0, diff.added - diff.removed));
  return '$largest'.length;
}

/// Opens [controller]'s line menu for [line] at the pointer's [global] position, its rows built by [lineMenu] in
/// [body], the body's content; nothing while the body has no box.
void _openLineMenu(
  BuildContext body,
  _DiffBodyController controller,
  DiffLineMenu lineMenu,
  int line,
  Offset global,
) {
  if (body.findRenderObject() case final RenderBox box) {
    controller.openLineMenu(lineMenu(body, line), box.globalToLocal(global));
  }
}

/// [_DiffBody]'s content: its hunks with gap rows between them, scrolling as the body is bounded or not, under the line
/// menu when there is one.
class _DiffBodyLines extends StatelessWidget {
  const _DiffBodyLines({required this.body, required this.controller});

  final _DiffBody body;
  final _DiffBodyController controller;

  @override
  Widget build(BuildContext context) {
    final _DiffBody widget = body;
    final ZsColors colors = ZsColors.of(context);
    final _DiffHunkRows rows = _diffHunkRows(widget, controller.opened);
    final List<({List<DiffRow> rows, bool gapBefore})> shown = diffUnchangedRows(
      rows.base,
      anchors: rows.hunks,
      // A file that changed only in whitespace has no hunk at `-w`: jj prints no context for it, so a gap could not
      // open; it gets none.
      leftLineCount: widget.ignoring?.hunks.isEmpty ?? false ? 0 : widget.diff.leftLineCount,
      open: controller.gaps,
    );
    final DiffLineMenu? lineMenu = widget.lineMenu;
    if (rows.hunks.isEmpty) {
      return _DiffOnlyWhitespace(mode: widget.mode, note: context.l10n.inspectorDiffOnlyWhitespace);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final int digits = _digitsOf(widget.diff, widget.ignoring);
        final double numberWidth = _numberWidth(
          digits,
          CodeStyleScope.of(context),
          MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
        );
        return _DiffSelection(
          lineMenu: widget.lineMenu != null,
          controller: controller,
          content: _DiffScrollContent(
            body: widget,
            controller: controller,
            viewport: constraints.maxWidth,
            lines: _DiffHunkColumn(
              body: widget,
              controller: controller,
              rows: rows,
              shown: shown,
              pin: controller.pin(apart: widget._apart, digits: digits, numberWidth: numberWidth),
              colors: colors,
              onLineMenu: lineMenu == null
                  ? null
                  : (line, global) => _openLineMenu(context, controller, lineMenu, line, global),
            ),
          ),
        );
      },
    );
  }
}

/// [content] in the selection; with a [lineMenu] under the line menu, which replaces the selection's own right-click
/// menu.
class _DiffSelection extends StatelessWidget {
  const _DiffSelection({required this.lineMenu, required this.controller, required this.content});

  final bool lineMenu;
  final _DiffBodyController controller;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    if (!lineMenu) {
      return SelectionArea(child: content);
    }
    return ZsMenuAnchor(
      controller: controller.menu,
      entries: controller.menuEntries,
      identifier: 'inspector-line-menu',
      maxWidth: inspectorMenuMaxWidth,
      cmdMaxWidth: inspectorMenuHintMaxWidth,
      // A right-click no line answers (a gap row) gets an empty menu: a null builder throws.
      builder: (context, _) => SelectionArea(contextMenuBuilder: (_, _) => const SizedBox.shrink(), child: content),
    );
  }
}

/// A file left with no hunk while whitespace is ignored: its [mode] note, if any, then [note].
class _DiffOnlyWhitespace extends StatelessWidget {
  const _DiffOnlyWhitespace({required this.mode, required this.note});

  final Widget? mode;
  final String note;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ?mode,
        _DiffNote(note),
      ],
    ),
  );
}

/// [_DiffBody]'s hunks as it shows them, one entry per hunk: the hunk, its rows before the unchanged gaps, its parts.
typedef _DiffHunkRows = ({List<Hunk> hunks, List<List<DiffRow>> base, List<List<List<HunkKey>>?> parts});

/// [widget]'s hunks: with an ignoring read its blocks ([diffBlocks], [diffBlockRows]) whose gaps in [opened] are open,
/// else its exact hunks ([exactRows]).
_DiffHunkRows _diffHunkRows(_DiffBody widget, Set<int> opened) {
  final HunkPartPicked? partPicked = widget.partPicked;
  final hunks = <Hunk>[];
  final base = <List<DiffRow>>[];
  final parts = <List<List<HunkKey>>?>[];
  if (widget.ignoring case final FileDiff ignoring) {
    for (final DiffBlock block in diffBlocks(widget.diff, ignoring)) {
      // Any picked part of the exact hunk opens every gap, without Hide: a pick never takes a line not seen.
      final bool revealed = widget.revealAll || block.exact.sections.any((part) => partPicked?.call(part) ?? false);
      hunks.add(block.hunk);
      base.add(diffBlockRows(block, opened: opened, revealed: revealed));
      parts.add(block.parts);
    }
  } else {
    for (final Hunk hunk in widget.diff.hunks) {
      hunks.add(hunk);
      base.add(exactRows(hunk));
      parts.add(null);
    }
  }
  return (hunks: hunks, base: base, parts: parts);
}

/// The width of [digits] digits in the code style [style] at [scaler], rounded up to whole points.
double _numberWidth(int digits, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: '0' * digits, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();
  final double width = painter.width.ceilToDouble();
  painter.dispose();
  return width;
}

/// [_DiffBody]'s hunks one under the other, a 1 px line between two unless a gap row sits there.
class _DiffHunkColumn extends StatelessWidget {
  const _DiffHunkColumn({
    required this.body,
    required this.controller,
    required this.rows,
    required this.shown,
    required this.pin,
    required this.colors,
    required this.onLineMenu,
  });

  final _DiffBody body;
  final _DiffBodyController controller;
  final _DiffHunkRows rows;
  final List<({List<DiffRow> rows, bool gapBefore})> shown;
  final DiffPin pin;
  final ZsColors colors;
  final DiffLineMenuRequest? onLineMenu;

  @override
  Widget build(BuildContext context) {
    final List<Hunk> hunks = rows.hunks;
    final HunkLinesRead? readLines = body.readLines;
    final ({int hunk, int part})? hot = controller.hot;
    final ({int hunk, int part})? grip = controller.grip;
    // 4 points above the first row and below the last, as the hunks had before their header went: the overlay
    // scroll bar stays off the last row.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 4),
        for (var i = 0; i < hunks.length; i++)
          DecoratedBox(
            // Where a gap row (or the lines it opened) sits between two hunks, it is the separator.
            decoration: BoxDecoration(
              border: i == 0 || shown[i].gapBefore ? null : Border(top: BorderSide(color: colors.flBorder)),
            ),
            child: InspectorDiffHunk(
              hunk: hunks[i],
              rows: shown[i].rows,
              parts: rows.parts[i],
              onGapToggled: controller.toggleGap,
              onExpand: readLines == null ? null : (gap, how) => unawaited(controller.expand(gap, how, readLines)),
              reading: controller.reading,
              layout: body.layout,
              pin: pin,
              wordMarks: body.wordMarks,
              partPicked: body.partPicked,
              onPartToggled: body.onPartToggled,
              partSource: body.partSource,
              lifted: body.lifted,
              hotPart: hot?.hunk == i ? hot?.part : null,
              onHotPart: (part) => controller.hover(i, part),
              gripPart: grip?.hunk == i ? grip?.part : null,
              onGripPart: (part) => controller.hoverGrip(i, part),
              onLineMenu: onLineMenu,
            ),
          ),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// [_DiffBody]'s [lines] under its mode note, in the selection and the scroll views: one horizontal scroll covers the
/// whole area in both layouts, below the last line too; the vertical one (bounded only) sits inside it. Side by side
/// the rows stay in view and only each cell's text follows; with the sides apart each half's scroll moves only its
/// side's texts ([DiffSideScrolls]).
class _DiffScrollContent extends StatelessWidget {
  const _DiffScrollContent({
    required this.body,
    required this.controller,
    required this.viewport,
    required this.lines,
  });

  final _DiffBody body;
  final _DiffBodyController controller;
  final double viewport;
  final Widget lines;

  @override
  Widget build(BuildContext context) {
    final unified = body.layout == DiffLayoutSetting.unified;
    final ScrollController horizontal = controller.horizontal;
    final Widget? mode = body.mode;
    // Unified, the mode row stays in view at the viewport's width while the lines scroll sideways.
    final Widget? modeRow = unified && mode != null
        ? Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: viewport,
              child: DiffPinned(controller: horizontal, child: mode),
            ),
          )
        : mode;
    final selectable = DiffSelectionContent(
      child: modeRow == null
          ? lines
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[modeRow, lines]),
    );
    final Widget content = body.bounded ? _DiffVerticalScroll(controller: controller, child: selectable) : selectable;
    final ScrollController? right = body._apart ? controller.rightHorizontal : null;
    return DiffSelectionScope(
      controllers: <ScrollController>[controller.vertical, horizontal, ?right],
      textScroll: unified ? null : horizontal,
      rightTextScroll: right,
      child: ZsScrollArea(
        controller: controller.vertical,
        horizontalController: horizontal,
        trailingHorizontalController: right,
        identifier: body.bounded ? 'inspector-diff-body' : null,
        child: right != null
            ? DiffSideScrolls(
                content: content,
                left: horizontal,
                right: right,
                widths: controller.widths,
                viewport: viewport,
              )
            : SingleChildScrollView(
                controller: horizontal,
                scrollDirection: Axis.horizontal,
                child: _DiffWidthBox(
                  viewport: viewport,
                  halve: !unified,
                  child: unified ? content : DiffPinned(controller: horizontal, child: content),
                ),
              ),
      ),
    );
  }
}

/// A bounded body's vertical scroll of [child]; its key keeps the position when a mode switch rebuilds the scroll
/// views around it.
class _DiffVerticalScroll extends StatelessWidget {
  const _DiffVerticalScroll({required this.controller, required this.child});

  final _DiffBodyController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(key: controller.verticalKey, controller: controller.vertical, child: child);
}

/// The lines' width across the horizontal scroll (Story 10.52). Unified ([halve] false) lays them out at the wider of
/// [viewport] and their widest line. Side by side ([halve]) lays them out at [viewport] and is wider by half their
/// overflow: a row is the lead and two equal cells, so its widest intrinsic width is the lead plus twice the widest
/// cell, and the widest cell's text overflows its laid-out cell by exactly that half.
class _DiffWidthBox extends SingleChildRenderObjectWidget {
  const _DiffWidthBox({required this.viewport, required this.halve, required super.child});

  final double viewport;
  final bool halve;

  @override
  _RenderDiffWidthBox createRenderObject(BuildContext context) => _RenderDiffWidthBox(viewport: viewport, halve: halve);

  @override
  void updateRenderObject(BuildContext context, _RenderDiffWidthBox renderObject) => renderObject
    ..viewport = viewport
    ..halve = halve;
}

class _RenderDiffWidthBox extends RenderProxyBox {
  _RenderDiffWidthBox({required this._viewport, required this._halve});

  double _viewport;
  bool _halve;

  double get viewport => _viewport;
  set viewport(double value) {
    if (value != _viewport) {
      _viewport = value;
      markNeedsLayout();
    }
  }

  bool get halve => _halve;
  set halve(bool value) {
    if (value != _halve) {
      _halve = value;
      markNeedsLayout();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) => _widths(height).box;

  @override
  double computeMaxIntrinsicWidth(double height) => _widths(height).box;

  // The child is asked at the width it is laid out at, which side by side is not the box's.
  @override
  double computeMinIntrinsicHeight(double width) => child?.getMinIntrinsicHeight(_widths(double.infinity).child) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => child?.getMaxIntrinsicHeight(_widths(double.infinity).child) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final (:double child, :double box) = _widths(constraints.maxHeight);
    final double height = this.child?.getDryLayout(_childConstraints(constraints, child)).height ?? 0;
    return constraints.constrain(Size(box, height));
  }

  @override
  void performLayout() {
    final (child: double childWidth, :double box) = _widths(constraints.maxHeight);
    final RenderBox? child = this.child;
    if (child == null) {
      size = constraints.constrain(Size(box, 0));
      return;
    }
    child.layout(_childConstraints(constraints, childWidth), parentUsesSize: true);
    size = constraints.constrain(Size(box, child.size.height));
  }

  /// The child's width and the box's at [height].
  ({double child, double box}) _widths(double height) {
    final double widest = child?.getMaxIntrinsicWidth(height) ?? 0;
    if (_halve) {
      return (child: _viewport, box: _viewport + math.max(0, widest - _viewport) / 2);
    }
    final double width = math.max(_viewport, widest);
    return (child: width, box: width);
  }

  BoxConstraints _childConstraints(BoxConstraints constraints, double width) =>
      BoxConstraints.tightFor(width: width)
          .copyWith(minHeight: constraints.minHeight, maxHeight: constraints.maxHeight);
}
