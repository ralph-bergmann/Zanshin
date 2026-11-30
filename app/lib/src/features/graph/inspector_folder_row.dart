// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'inspector_check_gutter.dart';
import 'inspector_cut_tooltip.dart';
import 'inspector_file_row.dart';
import 'inspector_list_row.dart';

/// A folder in the tree (Story 10.39; Story 10.42, design calm-study.jsx:224-231): when pickable the 22 px check column
/// (mutable: picks or unpicks every file below; mixed when some), then indented 14 × depth the folder glyph — open
/// while expanded, closed while collapsed, no chevron — and its name, 6 apart; the conflict glyph after it when a file
/// below is conflicted. Current like a file row. Its tooltip, the folder's path, shows only while the name is cut or
/// the folder holds a conflict (Story 11.32).
class InspectorFolderRow extends StatelessWidget {
  /// The row of [folder].
  const InspectorFolderRow({
    required this.folder,
    required this.current,
    this.ring = false,
    this.pickable = false,
    this.picked = false,
    this.onPick,
    this.conflict = false,
    super.key,
  });

  /// Whether a file below it is conflicted (Story 10.51): `ZI.conflict` in `--warn` after the name.
  final bool conflict;

  /// The folder.
  final InspectorFolderListRow folder;

  /// Whether it is the list's current row (`--fl-on`).
  final bool current;

  /// Whether it carries the current row's ring.
  final bool ring;

  /// Whether the row has a checkbox.
  final bool pickable;

  /// All its files picked, none, or null for some.
  final bool? picked;

  /// Toggles [picked].
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final AppLocalizations strings = context.l10n;
    return InspectorCutTooltip(
      message: conflict ? strings.inspectorFolderConflictTooltip(folder.path) : folder.path,
      always: conflict,
      builder: (context, probe) => Semantics(
        selected: current,
        expanded: folder.open,
        label: conflict ? '${folder.path}, ${strings.inspectorConflict}' : folder.path, // l10n-ignore: joins a path
        child: Container(
          constraints: BoxConstraints(minHeight: 28 + metrics.rowStep),
          padding: EdgeInsets.only(left: pickable ? 0 : 8, right: 8),
          decoration: BoxDecoration(
            color: current ? colors.flOn : colors.flOn.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(metrics.radiusMd),
          ),
          foregroundDecoration: BoxDecoration(
            border: ring ? Border.all(color: colors.accent, width: 1.5) : null,
            borderRadius: BorderRadius.circular(metrics.radiusMd),
          ),
          child: _FolderRowContent(
            folder: folder,
            pickable: pickable,
            picked: picked,
            onPick: onPick,
            conflict: conflict,
            colors: colors,
            probe: probe,
          ),
        ),
      ),
    );
  }
}

/// [InspectorFolderRow]'s line: the check column, the indent, the folder glyph, the name through [probe] and the
/// conflict glyph.
class _FolderRowContent extends StatelessWidget {
  const _FolderRowContent({
    required this.folder,
    required this.pickable,
    required this.picked,
    required this.onPick,
    required this.conflict,
    required this.colors,
    required this.probe,
  });

  final InspectorFolderListRow folder;
  final bool pickable;
  final bool? picked;
  final VoidCallback? onPick;
  final bool conflict;
  final ZsColors colors;
  final InspectorLabelProbe probe;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      if (pickable)
        InspectorCheckGutter(
          value: picked,
          onPick: onPick,
          label: folder.path,
          identifier: 'inspector-folder-check',
        ),
      SizedBox(width: 14.0 * folder.depth),
      ZanshinIcon(
        folder.open ? ZI.folderOpen : ZI.folder,
        // 14 px, so a file's name below lines up at 14 + 6 (design calm-study.jsx:230).
        size: ZsIconSize.md,
        color: colors.textFaint,
        key: const ValueKey<String>('inspector-folder-glyph'),
      ),
      const SizedBox(width: inspectorRowGap),
      Expanded(
        child: Row(
          children: <Widget>[
            Flexible(
              child: probe(
                Text(
                  folder.name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: ZsType.id.copyWith(color: colors.text),
                ),
              ),
            ),
            if (conflict)
              Padding(
                padding: const EdgeInsets.only(left: inspectorRowGap),
                child: ZanshinIcon(
                  ZI.conflict,
                  size: ZsIconSize.sm,
                  color: colors.warn,
                  key: const ValueKey<String>('inspector-folder-conflict'),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
