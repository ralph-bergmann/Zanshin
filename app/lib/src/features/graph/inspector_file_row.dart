// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_drag.dart' show GraphLiftedPainter, graphLiftedOpacity;
import 'inspector_check.dart';
import 'inspector_check_gutter.dart';
import 'inspector_cut_tooltip.dart';
import 'inspector_path_label.dart';

/// The space between a row's glyph, name and quiet word (design calm-study.css `.cs-ind`).
const double inspectorRowGap = 6;

/// One file (DS components/content/FileRow; content.css:2-18; Story 10.39, design inspector-study.css:106-126; Story
/// 10.42, design calm-study.jsx:234-243): 28 high; when [pickable] the 22 px check column at the left edge, its box
/// shown on demand ([InspectorCheck]); then the file's **name** in `--text` and its quiet word — "new" in `--add`,
/// "deleted" in `--rem` (both at .85), "from …" in `--text-faint` for a rename or copy (the old name, the old path
/// when the folder changed), nothing for a modification — then (flat only) its **folder** with its `/` in
/// `--text-faint` — the folder's head gives way first, then its last folder, then the name with its word
/// ([InspectorPathLabel]) — then ✓ when viewed (the label's colours at .55; the conflict glyph after the name stays
/// whole, Story 10.51). A rename or copy shows its new path; the
/// tooltip is the full path, `old → new` for a rename or copy, and shows only while the label is cut or the row is
/// masked or conflicted (Story 11.32; [InspectorCutTooltip]). The focused row (its diff shows) is on `--fl-on` (in the
/// inspector with the current row's [ring] while the list has focus), a highlight on `--fl-hover`. In the [tree] it
/// shows the name only, indented 14 × [depth] + 20 after the check column (else after 8 px). Story 10.29's operation
/// view reuses it flat, without Viewed and checkboxes.
class InspectorFileRow extends StatelessWidget {
  /// The row of [file].
  const InspectorFileRow({
    required this.file,
    required this.focused,
    required this.highlighted,
    this.ring = false,
    this.viewed = false,
    this.masked = false,
    this.pickable = false,
    this.picked = false,
    this.onPick,
    this.tree = false,
    this.depth = 0,
    this.lifted = false,
    this.conflict = false,
    super.key,
  });

  /// Whether the file is conflicted in the change (Story 10.51): `ZI.conflict` in `--warn` after the name and its
  /// quiet word, at full opacity while Viewed fades the rest.
  final bool conflict;

  /// Whether a diff drag carries the file (Story 10.27): the row at .38 with a 1.5 px dashed `--accent-line` outline
  /// 1.5 px inside (DS content.css:39).
  final bool lifted;

  /// Whether a ticked file mask hides it and it shows anyway: the row at .55 with the `eye-off` glyph
  /// after the name.
  final bool masked;

  /// Whether the row sits in the tree: the name only, indented by [depth].
  final bool tree;

  /// The folders above it in the tree.
  final int depth;

  /// The file.
  final FileChange file;

  /// Whether its diff shows.
  final bool focused;

  /// Whether the pointer or a keyboard highlight is on it (`--fl-hover`).
  final bool highlighted;

  /// Whether it carries the current row's 1.5 px `--accent` ring (the inspector's list has focus, Story 10.38).
  final bool ring;

  /// Whether it is marked Viewed.
  final bool viewed;

  /// Whether the row has a checkbox (not on an immutable change).
  final bool pickable;

  /// Whether the composer takes the file: whole, none, or null for part of it (Story 10.26).
  final bool? picked;

  /// Toggles [picked].
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final AppLocalizations strings = context.l10n;
    final String? from = file.fromPath;
    final Color faint = _faded(colors.textFaint, viewed: viewed);
    final TextSpan? word = _quietWord(file, from, strings, colors, faint, viewed: viewed);
    final TextSpan? note = _note(word, colors, faint, masked: masked, conflict: conflict);
    final ({String name, String head, String tail}) parts = inspectorPathParts(file.path);
    const TextStyle mono = ZsType.id;
    final TextStyle nameStyle = mono.copyWith(color: _faded(colors.text, viewed: viewed));
    final Widget label = tree
        ? Text.rich(
            TextSpan(text: parts.name, children: <InlineSpan>[?note]),
            style: nameStyle,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          )
        : InspectorPathLabel(
            name: parts.name,
            head: parts.head,
            tail: parts.tail,
            nameStyle: nameStyle,
            folderStyle: mono.copyWith(color: faint),
            note: note,
          );
    final String tip = from == null ? file.path : '$from → ${file.path}'; // l10n-ignore: paths and an arrow
    final ZsMotion motion = ZsMotion.of(context);
    final String shown = conflict ? strings.inspectorFileConflictTooltip(tip) : tip;
    final String spoken = <String>[
      file.path,
      if (conflict) strings.inspectorConflict,
      if (masked) strings.fileMasksMaskedLabel,
    ].join(', ');
    return InspectorCutTooltip(
      message: masked ? strings.fileMasksMaskedTooltip(shown) : shown,
      // A note explains its glyph at any width; otherwise the tooltip only shows what the ellipsis hides.
      always: masked || conflict,
      builder: (context, probe) => _FileRowFrame(
        row: this,
        label: probe(label),
        spoken: spoken,
        colors: colors,
        metrics: metrics,
        motion: motion,
        strings: strings,
      ),
    );
  }
}

/// What a rename or copy's "from" names (Story 10.42): [from]'s file name while the folder stays, else its whole path.
String inspectorRenameSource(String from, String path) {
  final ({String name, String head, String tail}) old = inspectorPathParts(from);
  final ({String name, String head, String tail}) now = inspectorPathParts(path);
  return old.head + old.tail == now.head + now.tail ? old.name : from;
}

// Viewed fades the label's colours, not the label, so the conflict glyph keeps its full colour.
Color _faded(Color color, {required bool viewed, double alpha = 1}) =>
    color.withValues(alpha: color.a * alpha * (viewed ? .55 : 1));

/// [file]'s quiet word after its name: "new", "deleted", "from …" for a rename or copy from [from], else none.
TextSpan? _quietWord(
  FileChange file,
  String? from,
  AppLocalizations strings,
  ZsColors colors,
  Color faint, {
  required bool viewed,
}) {
  final TextStyle quiet = ZsType.secondary.copyWith(fontSize: 10.5);
  return switch (file.kind) {
    FileChangeKind.added => TextSpan(
      text: strings.inspectorFileNew,
      style: quiet.copyWith(color: _faded(colors.add, viewed: viewed, alpha: .85)),
    ),
    FileChangeKind.removed => TextSpan(
      text: strings.inspectorFileDeleted,
      style: quiet.copyWith(color: _faded(colors.rem, viewed: viewed, alpha: .85)),
    ),
    FileChangeKind.renamed || FileChangeKind.copied when from != null => TextSpan(
      text: strings.inspectorFileFrom(inspectorRenameSource(from, file.path)),
      style: quiet.copyWith(color: faint),
    ),
    _ => null,
  };
}

/// What follows a file's name: its quiet [word], the conflict glyph, the masked glyph; null for none of them.
TextSpan? _note(TextSpan? word, ZsColors colors, Color faint, {required bool masked, required bool conflict}) =>
    word == null && !masked && !conflict
    ? null
    : TextSpan(
        children: <InlineSpan>[
          if (word != null) ...<InlineSpan>[const WidgetSpan(child: SizedBox(width: inspectorRowGap)), word],
          if (conflict)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: inspectorRowGap),
                child: ZanshinIcon(
                  ZI.conflict,
                  size: ZsIconSize.sm,
                  color: colors.warn,
                  key: const ValueKey<String>('inspector-file-conflict'),
                ),
              ),
            ),
          if (masked)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: inspectorRowGap),
                child: ZanshinIcon(
                  ZI.eyeOff,
                  size: ZsIconSize.sm,
                  color: faint,
                  key: const ValueKey<String>('inspector-file-masked'),
                ),
              ),
            ),
        ],
      );

/// [row] around its box: the [spoken] semantics, the lifted fade and outline, and the masked fade.
class _FileRowFrame extends StatelessWidget {
  const _FileRowFrame({
    required this.row,
    required this.label,
    required this.spoken,
    required this.colors,
    required this.metrics,
    required this.motion,
    required this.strings,
  });

  final InspectorFileRow row;
  final Widget label;
  final String spoken;
  final ZsColors colors;
  final ZsMetrics metrics;
  final ZsMotion motion;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final Widget box = _FileRowBox(row: row, label: label, colors: colors, metrics: metrics, strings: strings);
    return Semantics(
      selected: row.focused,
      label: spoken,
      // Always the same tree: a drag starting must not remount the row it starts from.
      // `.zs-file`'s opacity transition (content.css:2).
      child: AnimatedOpacity(
        opacity: row.lifted ? graphLiftedOpacity : 1,
        duration: motion.durHover,
        curve: motion.easeState,
        child: CustomPaint(
          foregroundPainter: row.lifted ? GraphLiftedPainter(color: colors.accentLine, radius: metrics.radiusMd) : null,
          child: row.masked ? Opacity(opacity: .55, child: box) : box,
        ),
      ),
    );
  }
}

/// [row]'s box: 28 high plus the density's step, its fill and ring, the check column, the [label] and Viewed's ✓.
class _FileRowBox extends StatelessWidget {
  const _FileRowBox({
    required this.row,
    required this.label,
    required this.colors,
    required this.metrics,
    required this.strings,
  });

  final InspectorFileRow row;
  final Widget label;
  final ZsColors colors;
  final ZsMetrics metrics;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) => Container(
    // 28 high, plus the density's step (DS density.css .zs-file).
    constraints: BoxConstraints(minHeight: 28 + metrics.rowStep),
    padding: EdgeInsets.only(left: row.pickable ? 0 : 8, right: 8),
    decoration: BoxDecoration(
      color: row.focused
          ? colors.flOn
          : row.highlighted
          ? colors.flHover
          : colors.flOn.withValues(alpha: 0),
      borderRadius: BorderRadius.circular(metrics.radiusMd),
    ),
    // Always a decoration, so the ring coming and going keeps the row's checkbox (and its focus) in place.
    foregroundDecoration: BoxDecoration(
      border: row.ring ? Border.all(color: colors.accent, width: 1.5) : null,
      borderRadius: BorderRadius.circular(metrics.radiusMd),
    ),
    child: Row(
      children: <Widget>[
        if (row.pickable)
          InspectorCheckGutter(
            value: row.picked,
            onPick: row.onPick,
            label: row.file.path,
            identifier: 'inspector-file-check',
          ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: row.tree ? 14.0 * row.depth + 14 + inspectorRowGap : 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: label,
            ),
          ),
        ),
        if (row.viewed)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Semantics(
              label: strings.inspectorViewed,
              child: ZanshinIcon(
                ZI.check,
                size: ZsIconSize.xs,
                color: colors.add,
                key: const ValueKey<String>('inspector-file-viewed'),
              ),
            ),
          ),
      ],
    ),
  );
}
