// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show Bookmark, ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_actions.dart';
import '../graph/graph_card_menu.dart' show GraphNameRequest;
import '../graph/graph_name_sheet.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'bookmark_row_tile.dart';
import 'list_model.dart';

/// The Bookmarks rail item's id.
const bookmarksRailId = 'bookmarks';

/// The Tags rail item's id (Story 10.44).
const tagsRailId = 'tags';

/// The jj command the empty list names (decision 16.44).
const _createCommand = 'jj bookmark create <name>'; // l10n-ignore: jj command

/// The jj command the empty tag list names.
const _createTagCommand = 'jj tag set <name>'; // l10n-ignore: jj command

/// The rail's "Bookmarks" item (Story 10.14; DS chrome.jsx:8) or, right after it, its "Tags" item (Story 10.44): the
/// list's hover preview and pinned panel, the row count in the preview's header once the first read landed.
class ListRailItem extends ShellRailItem {
  /// The item of [model]; its [ListModel.kind] picks the id, the label and the icon.
  ListRailItem(AppLocalizations strings, ListModel model)
    : super(
        id: _railId(model),
        label: switch (model.kind) {
          RefKind.bookmark => strings.bookmarksTitle,
          RefKind.tag => strings.tagsTitle,
        },
        icon: switch (model.kind) {
          RefKind.bookmark => ZI.branch,
          RefKind.tag => ZI.tag,
        },
        count: model.loaded ? '${model.rows.length}' : null,
        scrolls: true,
        preview: BookmarkListPreview(model: model),
        // Keyed by the model: a project switch starts a fresh filter field and closes a rename sheet.
        panel: _BookmarkListPanel(key: ObjectKey(model), model: model),
      );
}

/// The list's rail id.
String _railId(ListModel model) => model.kind == RefKind.tag ? tagsRailId : bookmarksRailId;

/// The bookmarks' (or tags') hover preview (DS chrome.jsx:112-131, `ZKBookmarkList` with `limit` 5): the first 5 rows
/// and "+N more", which pins the panel; a row click closes the preview, then picks.
class BookmarkListPreview extends StatelessWidget {
  /// The preview of [model].
  const BookmarkListPreview({required this.model, super.key});

  /// The rows it shows.
  static const shown = 5;

  /// The list's state.
  final ListModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[model, model.graph]),
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final List<BookmarkRow> rows = model.rows;
      final int more = rows.length - shown;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._notes(strings, model).map(_Note.new),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < math.min(shown, rows.length); i++)
                  BookmarkRowTile(
                    key: _keyOf(rows[i]),
                    row: rows[i],
                    index: i,
                    model: model,
                    preview: true,
                  ),
              ],
            ),
          ),
          if (more > 0)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ShellScope.maybeOf(context)?.activate(_railId(model)),
                // `.zk-co-more`: padding 2 14 4, 11.5 in `--text-dim` (DS kit.css:68).
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
                  child: Text(
                    strings.bookmarksMore(more),
                    style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: ZsColors.of(context).textDim),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// The bookmarks' (or tags') pinned panel (Stories 10.14, 10.44): the filter on top, then the stale notice or a failed
/// read's note and the tree as a lazy list (the panel's scroll area); the DS empty sentence without rows, the no-match
/// sentence when the filter keeps none. It stays pinned after a pick. It hosts the rename popover of its row menus.
// WHY: Flutter needs a State for the filter's text controller and the rename sheet's OverlayPortalController.
// ignore: extra_lints/avoid_stateful_widget
class _BookmarkListPanel extends StatefulWidget {
  /// The panel of [model].
  const _BookmarkListPanel({required this.model, super.key});

  /// The list's state.
  final ListModel model;

  @override
  State<_BookmarkListPanel> createState() => _BookmarkListPanelState();
}

class _BookmarkListPanelState extends State<_BookmarkListPanel> {
  /// The tree's padding: `.zk-bl` 0 6, the panel body's 10 at the bottom (DS kit.css:73, 87).
  static const _padding = EdgeInsets.fromLTRB(6, 0, 6, 10);

  late final _panel = _BookmarkListPanelController(widget.model);

  @override
  void didUpdateWidget(_BookmarkListPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _panel.model = widget.model;
  }

  @override
  void dispose() {
    _panel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ListModel model = widget.model;
    final tag = model.kind == RefKind.tag;
    return ListenableBuilder(
      listenable: _panel,
      builder: (context, child) => OverlayPortal(
        controller: _panel.portal,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: (context) {
          final BookmarkRow? row = _panel.renaming;
          final Rect? at = _panel.at;
          if (row == null || at == null) {
            return const SizedBox.shrink();
          }
          final Bookmark bookmark = row.bookmark;
          final String name = bookmark.name;
          final String? target = bookmark.target;
          return Positioned.fill(
            child: GraphNameSheet(
              request: GraphNameRequest(
                title: strings.nameSheetRenameTitle(name),
                label: strings.nameSheetNameLabel,
                confirm: strings.nameSheetRename,
                action: (text, _) => GraphBookmarkRename(name, text),
                initialText: name,
              ),
              // Beside the row it was asked from.
              anchor: (card: at, chip: null),
              id: target == null ? '' : target.substring(0, math.min(target.length, math.max(row.prefix, 8))),
              subject: row.subject,
              closing: _panel.closing,
              onClosed: _panel.closed,
              onCancel: _panel.close,
              onConfirm: _panel.confirm,
            ),
          );
        },
        child: child,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            // The Refs Study's `.rs-filter`: margin 2 10 6.
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            child: ZsSearchField(
              controller: _panel.filter,
              placeholder: tag ? strings.tagsFilter : strings.bookmarksFilter,
              identifier: '${model.kind.name}-filter',
              onChanged: (text) => model.filter = text,
              onClear: () => model.filter = '',
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge(<Listenable>[model, model.graph]),
              builder: (context, _) {
                final bool noMatch = model.rows.isNotEmpty && model.tree.isEmpty;
                final notes = <String>[
                  ..._notes(strings, model),
                  if (noMatch && tag) strings.tagsNoMatch(model.filter),
                  if (noMatch && !tag) strings.bookmarksNoMatch(model.filter),
                ];
                final List<RefTreeRow> tree = model.tree;
                return ListView.builder(
                  primary: true,
                  padding: _padding,
                  itemCount: notes.length + tree.length,
                  itemBuilder: (context, index) {
                    if (index < notes.length) {
                      return _Note(notes[index]);
                    }
                    return switch (tree[index - notes.length]) {
                      final RefFolderRow folder => _FolderRow(
                        key: ValueKey<String>('folder:${folder.path}'),
                        folder: folder,
                        query: model.filter,
                        onToggle: () => model.toggleFolder(folder.path),
                      ),
                      final RefLeafRow leaf => BookmarkRowTile(
                        key: _keyOf(leaf.row),
                        row: leaf.row,
                        index: leaf.index,
                        model: model,
                        label: leaf.label,
                        depth: leaf.depth,
                        query: model.filter,
                        onRename: _panel.rename,
                      ),
                    };
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The panel's filter text and its rename popover (Story 11.31: beside the row): which bookmark it renames, where the
/// row is, and whether it leaves. Notifies when the popover opens, starts to leave or is gone, so the panel rebuilds
/// its overlay child.
class _BookmarkListPanelController extends ChangeNotifier {
  _BookmarkListPanelController(this.model) : filter = ZsTextEditingController(text: model.filter);

  /// The list's state; the panel's current one.
  ListModel model;

  /// The filter field's text.
  final ZsTextEditingController filter;

  /// The overlay that shows the rename sheet.
  final portal = OverlayPortalController();

  /// The row whose bookmark the popover renames, or null.
  BookmarkRow? renaming;

  /// That row's global rect, which the popover hangs beside.
  Rect? at;

  /// Whether the rename popover leaves.
  var closing = false;

  /// Opens the rename popover of [row]'s bookmark beside [rect], the row's global rect.
  void rename(BookmarkRow row, Rect rect) {
    renaming = row;
    at = rect;
    closing = false;
    notifyListeners();
    portal.show();
  }

  /// Renames the bookmark to [text], and lets the popover leave.
  void confirm(String text) {
    if (renaming case final BookmarkRow row) {
      unawaited(model.graph.run(GraphBookmarkRename(row.bookmark.name, text)));
    }
    close();
  }

  /// Lets the sheet leave.
  void close() {
    closing = true;
    notifyListeners();
  }

  /// The sheet's exit ended: the overlay hides.
  void closed() {
    portal.hide();
    renaming = null;
    at = null;
    notifyListeners();
  }

  @override
  void dispose() {
    filter.dispose();
    super.dispose();
  }
}

/// A row's key: (name, remote) — a local `x@origin` and the remote row `x@origin` read the same.
Key _keyOf(BookmarkRow row) => ValueKey<(String, String?)>((row.bookmark.name, row.remote));

/// The lines above the rows: "Working copy is stale" (the rows stay), a failed read, or the empty sentence.
List<String> _notes(AppLocalizations strings, ListModel model) {
  final tag = model.kind == RefKind.tag;
  final ZanshinFfiException? error = model.error;
  final String? failed = error == null ? null : error.context ?? error.code;
  final bool empty = model.loaded && model.rows.isEmpty && !model.stale && model.error == null;
  return <String>[
    if (model.stale) strings.staleTitle,
    if (failed != null && tag) strings.tagsLoadFailed(failed),
    if (failed != null && !tag) strings.bookmarksLoadFailed(failed),
    if (empty && tag) strings.tagsEmpty(_createTagCommand),
    if (empty && !tag) strings.bookmarksEmpty(_createCommand),
  ];
}

/// A line of `--fs-sm` text in `--text-dim` (DS kit.css:68, `.zk-co-more`'s look).
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    // One line: jj's error context may span several.
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: ZsType.meta.copyWith(color: ZsColors.of(context).textDim),
    ),
  );
}

/// A folder of the tree (Refs Study `.rs-dir`): 28 high, indent 8 + 14 × depth, the open or closed folder glyph in
/// `--text-faint`, the name with its `/` in mono 11.5 `--text-muted`, no chevron. Click, ↩ and Space fold it.
// WHY: Flutter needs a State for the row's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class _FolderRow extends StatefulWidget {
  const _FolderRow({required this.folder, required this.query, required this.onToggle, super.key});

  final RefFolderRow folder;
  final String query;
  final VoidCallback onToggle;

  @override
  State<_FolderRow> createState() => _FolderRowState();
}

class _FolderRowState extends State<_FolderRow> {
  final _row = RowHoverFocus(debugLabel: 'ref folder');

  @override
  void dispose() {
    _row.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _row,
    builder: (context, _) {
      final ZsColors colors = ZsColors.of(context);
      final bool inactive = ZsAppearance.of(context).inactive;
      final RefFolderRow folder = widget.folder;
      return Semantics(
        container: true,
        identifier: 'ref-folder-${folder.path}',
        label: folder.name,
        button: true,
        expanded: folder.open,
        onTap: widget.onToggle,
        child: ExcludeSemantics(
          child: MouseRegion(
            onEnter: _row.enter,
            onExit: _row.exit,
            child: Focus(
              focusNode: _row.focus,
              includeSemantics: false,
              onKeyEvent: (node, event) => rowActivateKey(event, widget.onToggle),
              onFocusChange: _row.focusChanged,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggle,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _row.hovered && !inactive ? colors.flHover : null,
                    borderRadius: BorderRadius.circular(7),
                    border: _row.focused && !inactive ? Border.all(color: colors.focusRing, width: 2) : null,
                  ),
                  child: SizedBox(
                    height: 28,
                    child: Padding(
                      padding: EdgeInsets.only(left: 8 + 14.0 * folder.depth, right: 8),
                      child: Row(
                        spacing: 6,
                        children: <Widget>[
                          ZanshinIcon(
                            folder.open ? ZI.folderOpen : ZI.folder,
                            size: ZsIconSize.md,
                            color: colors.textFaint,
                          ),
                          Expanded(
                            child: Text.rich(
                              TextSpan(children: rowHighlighted(folder.name, widget.query, colors.accent)),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: ZsType.id.copyWith(color: colors.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
