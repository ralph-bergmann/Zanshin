// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show BookmarkKind, LocalBookmark, RemoteBookmark, ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_card_menu.dart' show GraphNameRequest, GraphNameSheet;
import '../graph/graph_drag.dart';
import '../graph/graph_ports.dart';
import '../graph/project_files.dart' show announceCopied;
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'bookmark_list_model.dart';

/// The Bookmarks rail item's id.
const bookmarksRailId = 'bookmarks';

/// The Tags rail item's id (Story 10.44).
const tagsRailId = 'tags';

/// The jj command the empty list names (decision 16.44).
const _createCommand = 'jj bookmark create <name>'; // l10n-ignore: jj command

/// The jj command the empty tag list names.
const _createTagCommand = 'jj tag set <name>'; // l10n-ignore: jj command

const _noDescription = '(no description set)'; // l10n-ignore: jj's text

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
        panel: BookmarkListPanel(key: ObjectKey(model), model: model),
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
/// sentence when the filter keeps none. It stays pinned after a pick. It hosts the rename sheet of its row menus.
// WHY: Flutter needs a State for the filter's text controller and the rename sheet's OverlayPortalController.
// ignore: inject_lints/avoid_stateful_widget
class BookmarkListPanel extends StatefulWidget {
  /// The panel of [model].
  const BookmarkListPanel({required this.model, super.key});

  /// The list's state.
  final ListModel model;

  @override
  State<BookmarkListPanel> createState() => _BookmarkListPanelState();
}

class _BookmarkListPanelState extends State<BookmarkListPanel> {
  /// The tree's padding: `.zk-bl` 0 6, the panel body's 10 at the bottom (DS kit.css:73, 87).
  static const _padding = EdgeInsets.fromLTRB(6, 0, 6, 10);

  late final _panel = _BookmarkListPanelController(widget.model);

  @override
  void didUpdateWidget(BookmarkListPanel oldWidget) {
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
          final String? name = _panel.renaming;
          if (name == null) {
            return const SizedBox.shrink();
          }
          return Positioned.fill(
            child: GraphNameSheet(
              request: GraphNameRequest(
                title: strings.nameSheetRenameTitle(name),
                label: strings.nameSheetNameLabel,
                confirm: strings.nameSheetRename,
                action: (text, _) => GraphBookmarkRename(name, text),
              ),
              id: name,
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

/// The panel's filter text and its rename sheet: which bookmark it renames and whether it leaves. Notifies when the
/// sheet opens, starts to leave or is gone, so the panel rebuilds its overlay child.
class _BookmarkListPanelController extends ChangeNotifier {
  _BookmarkListPanelController(this.model) : filter = ZsTextEditingController(text: model.filter);

  /// The list's state; the panel's current one.
  ListModel model;

  /// The filter field's text.
  final ZsTextEditingController filter;

  /// The overlay that shows the rename sheet.
  final portal = OverlayPortalController();

  /// The bookmark the sheet renames, or null.
  String? renaming;

  /// Whether the rename sheet leaves.
  var closing = false;

  /// Opens the rename sheet of [row]'s bookmark.
  void rename(BookmarkRow row) {
    renaming = row.bookmark.name;
    closing = false;
    notifyListeners();
    portal.show();
  }

  /// Renames the bookmark to [text], and lets the sheet leave.
  void confirm(String text) {
    if (renaming case final String name) {
      unawaited(model.graph.run(GraphBookmarkRename(name, text)));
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

/// [text] with every case-insensitive match of [query] in 600 and underlined in `--accent` (Story 10.44's filter).
List<InlineSpan> _highlighted(String text, String query, Color accent) {
  if (query.isEmpty) {
    return <InlineSpan>[TextSpan(text: text)];
  }
  final String lower = text.toLowerCase();
  final String q = query.toLowerCase();
  final spans = <InlineSpan>[];
  var at = 0;
  for (int hit = lower.indexOf(q); hit >= 0; hit = lower.indexOf(q, at)) {
    if (hit > at) {
      spans.add(TextSpan(text: text.substring(at, hit)));
    }
    at = hit + q.length;
    spans.add(
      TextSpan(
        text: text.substring(hit, at),
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontVariations: const <FontVariation>[FontVariation.weight(600)],
          decoration: TextDecoration.underline,
          decorationColor: accent,
          color: accent,
        ),
      ),
    );
  }
  if (at < text.length) {
    spans.add(TextSpan(text: text.substring(at)));
  }
  return spans;
}

/// A folder of the tree (Refs Study `.rs-dir`): 28 high, indent 8 + 14 × depth, the open or closed folder glyph in
/// `--text-faint`, the name with its `/` in mono 11.5 `--text-muted`, no chevron. Click, ↩ and Space fold it.
// WHY: Flutter needs a State for the row's FocusNode.
// ignore: inject_lints/avoid_stateful_widget
class _FolderRow extends StatefulWidget {
  const _FolderRow({required this.folder, required this.query, required this.onToggle, super.key});

  final RefFolderRow folder;
  final String query;
  final VoidCallback onToggle;

  @override
  State<_FolderRow> createState() => _FolderRowState();
}

class _FolderRowState extends State<_FolderRow> {
  final _row = _HoverFocus(debugLabel: 'ref folder');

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
              onKeyEvent: (node, event) => _onActivateKey(event, widget.onToggle),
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
                              TextSpan(children: _highlighted(folder.name, widget.query, colors.accent)),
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

/// ↩ and Space run [activate]; other keys pass on.
KeyEventResult _onActivateKey(KeyEvent event, VoidCallback activate) {
  if (event is KeyDownEvent &&
      (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space)) {
    activate();
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// A row's focus and whether the pointer is over it or the keyboard focus on it. Notifies on each change, so the row
/// rebuilds its hover and focus look.
class _HoverFocus extends ChangeNotifier {
  _HoverFocus({required String debugLabel}) : focus = FocusNode(debugLabel: debugLabel);

  /// The row's focus.
  final FocusNode focus;

  /// Whether the pointer is over the row.
  var hovered = false;

  /// Whether the row has the keyboard focus.
  var focused = false;

  /// The pointer entered the row.
  void enter(PointerEnterEvent _) {
    hovered = true;
    notifyListeners();
  }

  /// The pointer left the row.
  void exit(PointerExitEvent _) {
    hovered = false;
    notifyListeners();
  }

  /// The row gained or lost the keyboard focus.
  void focusChanged(bool value) {
    focused = value;
    notifyListeners();
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }
}

/// The short state (DS chrome.jsx:14, `zkBmShort`), or null for the conflict mark. A local-only row shows no mark, and
/// an untracked remote row is marked by its dim text alone (Story 10.44).
String? bookmarkStateShort(AppLocalizations strings, BookmarkRow row) => switch (row.state) {
  BookmarkRowState.synced => '✓', // l10n-ignore: symbol
  BookmarkRowState.ahead => '↑${row.count}', // l10n-ignore: symbol
  BookmarkRowState.behind => '↓${row.count}', // l10n-ignore: symbol
  BookmarkRowState.diverged => '↕', // l10n-ignore: symbol
  BookmarkRowState.notPushed => '↑', // l10n-ignore: symbol
  BookmarkRowState.local || BookmarkRowState.remote => '',
  BookmarkRowState.deleted => strings.bookmarksStateDeletedShort,
  BookmarkRowState.notCreated => strings.bookmarksStateNotCreatedShort,
  BookmarkRowState.divergent => strings.bookmarksStateDivergentShort,
  BookmarkRowState.conflicted => null,
};

/// The long state (DS chrome.jsx:13, `ZK_BM_STATE`): the row's VoiceOver text (and the preview row's tooltip).
String bookmarkStateLong(AppLocalizations strings, BookmarkRow row) {
  final String other = row.other ?? '';
  final String count = row.count ?? '';
  return switch (row.state) {
    BookmarkRowState.synced => strings.bookmarksStateSynced(other),
    BookmarkRowState.ahead => strings.bookmarksStateAhead(other, count),
    BookmarkRowState.behind => strings.bookmarksStateBehind(other, count),
    BookmarkRowState.diverged => strings.bookmarksStateDiverged(other),
    BookmarkRowState.notPushed => strings.bookmarksStateNotPushed(other),
    BookmarkRowState.local => strings.bookmarksStateLocal,
    BookmarkRowState.remote => strings.bookmarksStateRemote,
    BookmarkRowState.deleted => strings.bookmarksStateDeleted,
    BookmarkRowState.notCreated => strings.bookmarksStateNotCreated,
    BookmarkRowState.conflicted => strings.bookmarksStateConflicted,
    BookmarkRowState.divergent => strings.bookmarksStateDivergent,
  };
}

/// One bookmark or tag row (DS kit.css:73-81, `.zk-bl-row`): the name (mono 12) over "id · subject", and the state
/// (graph.css:56-57); a target outside the layout at .55. A click, ↩ or Space picks it.
///
/// A preview row leads with the filled bookmark glyph (a tag's glyph for tags) in `--text-dim` and shows the whole
/// name. A panel row (Story 10.44) is a tree leaf: no glyph, indent 8 + 14 × [depth] + 20, min height 40, its [label]
/// (a remote row adds a dim `@remote`, its text at .6 while untracked) with [query] highlighted, the full name as
/// its tooltip; on hover or keyboard focus its buttons ([BookmarkRow.actions]) replace the state, and a right-click
/// opens its menu (the actions, Rename… for a local bookmark, Copy name).
// WHY: Flutter needs a State for the row's FocusNode.
// ignore: inject_lints/avoid_stateful_widget
class BookmarkRowTile extends StatefulWidget {
  /// The row [row], the [index]th; [preview] rows take no focus and show no button.
  const BookmarkRowTile({
    required this.row,
    required this.index,
    required this.model,
    this.preview = false,
    this.label,
    this.depth = 0,
    this.query = '',
    this.onRename,
    this.showActions = false,
    super.key,
  });

  /// The row.
  final BookmarkRow row;

  /// Its position in the flat list, for its identifiers.
  final int index;

  /// The list's state.
  final ListModel model;

  /// Whether it is a hover preview's row.
  final bool preview;

  /// The tree leaf's label; null shows the whole name.
  final String? label;

  /// How many folders contain it.
  final int depth;

  /// The filter text highlighted in the label.
  final String query;

  /// Opens the rename sheet of a local bookmark.
  final ValueChanged<BookmarkRow>? onRename;

  /// Shows a panel row's buttons without hover or focus: the catalogue's view of a hover-only surface.
  final bool showActions;

  @override
  State<BookmarkRowTile> createState() => _BookmarkRowTileState();
}

class _BookmarkRowTileState extends State<BookmarkRowTile> {
  final _tile = _RowTileController();

  @override
  void dispose() {
    _tile.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _tile,
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final ZsColors colors = ZsColors.of(context);
      final bool inactive = ZsAppearance.of(context).inactive;
      final BookmarkRow row = widget.row;
      final ListModel model = widget.model;
      final BookmarkKind bookmarkKind = row.bookmark.kind;
      final bool pickable = _pickable(row, model);
      final bool blocked = row.pickable && !pickable;
      final String label = strings.bookmarksRow(row.display, bookmarkStateLong(strings, row));
      final bool ring = _tile.focused && _tile.focus.hasPrimaryFocus && !inactive;
      final bool tree = !widget.preview;
      final String kind = model.kind.name;
      final List<RefRowAction> actions = _actions(row, model);
      // Picks the row as it is when the pick runs; a preview row closes the preview first.
      void pick() => _pick(widget.model, widget.row, widget.preview ? ShellScope.maybeOf(context) : null);
      final bool untracked = switch (bookmarkKind) {
        RemoteBookmark(:final bool tracked) => !tracked,
        LocalBookmark() => false,
      };
      final double opacity = (row.visible ? 1 : .55) * (tree && untracked ? .6 : 1);
      final Widget body = Semantics(
        container: true,
        identifier: '$kind-row-${widget.index}',
        label: blocked ? '$label, ${strings.staleTitle}' : label,
        button: true,
        enabled: pickable,
        onTap: pickable ? pick : null,
        child: ExcludeSemantics(
          child: ZsTooltip(
            message: blocked
                ? strings.staleTitle
                : tree
                ? row.display
                : label,
            child: Opacity(
              opacity: opacity,
              child: _RowText(row: row, label: widget.label, query: widget.query),
            ),
          ),
        ),
      );
      final bool showActions = tree && (_tile.hovered || _tile.focused || widget.showActions) && actions.isNotEmpty;
      final Widget trailing = showActions
          ? _RowButtons(row: row, model: model, index: widget.index)
          : Opacity(
              opacity: row.visible ? 1 : .55,
              child: _RowState(row: row),
            );
      final Widget content = Row(
        spacing: 8,
        children: <Widget>[
          if (!tree)
            SizedBox(
              width: 14,
              child: ZanshinIcon(
                model.kind == RefKind.tag ? ZI.tag : ZI.bookmarkFilled,
                size: ZsIconSize.sm,
                color: colors.textDim,
              ),
            ),
          Expanded(child: body),
          trailing,
        ],
      );
      final String name = row.bookmark.name;
      // Story 10.10: a local bookmark drags onto the change it should point to (not while the actions are disabled; the
      // stale tooltip stays). Tags never drag.
      final Widget tile = GraphDragSource(
        drag: model.graph.drag,
        payload: GraphBookmarkDrag(name),
        enabled:
            model.kind == RefKind.bookmark &&
            bookmarkKind is LocalBookmark &&
            graphBookmarkDraggable(name) &&
            model.graph.actionsEnabled,
        child: _RowBox(
          row: row,
          model: model,
          hoverFocus: _tile,
          tree: tree,
          showActions: widget.showActions,
          depth: widget.depth,
          ring: ring,
          inactive: inactive,
          onPick: pick,
          child: content,
        ),
      );
      if (!tree) {
        return tile;
      }
      void copyName() {
        unawaited(Clipboard.setData(ClipboardData(text: widget.row.display)));
        announceCopied(context);
      }

      return ZsMenuAnchor(
        controller: _tile.rowMenu,
        entries: _rowMenu(strings, row, model, onRename: widget.onRename, onCopy: copyName),
        semanticLabel: strings.refsActions,
        identifier: '$kind-row-menu',
        // The card menus' limits: a long name's command ends in an ellipsis rather than pushing the label out.
        cmdMaxWidth: 200,
        maxWidth: 360,
        builder: (context, menu) => GestureDetector(
          onSecondaryTapUp: (details) => menu.open(position: details.localPosition),
          child: tile,
        ),
      );
    },
  );
}

/// What a [BookmarkRowTile] keeps beside its row: its focus and hover, and the right-click menu.
class _RowTileController extends _HoverFocus {
  _RowTileController() : super(debugLabel: 'bookmark row');

  /// The tree row's right-click menu.
  final rowMenu = ZsMenuController();

  /// ↩ and Space run [onPick] while the row has the primary focus and is [pickable].
  KeyEventResult key(KeyEvent event, {required bool pickable, required VoidCallback onPick}) =>
      focus.hasPrimaryFocus && pickable ? _onActivateKey(event, onPick) : KeyEventResult.ignored;

  @override
  void dispose() {
    rowMenu.dispose();
    super.dispose();
  }
}

/// Whether a pick of [row] can go anywhere now.
bool _pickable(BookmarkRow row, ListModel model) => row.pickable && !model.pickBlocked(row);

/// Picks [row]; [shell] (a preview row's) closes its preview first.
void _pick(ListModel model, BookmarkRow row, ShellController? shell) {
  shell?.closePreview();
  model.pick(row);
}

/// [row]'s verbs; Delete… only where [model] has a delete flow.
List<RefRowAction> _actions(BookmarkRow row, ListModel model) => <RefRowAction>[
  for (final RefRowAction action in row.actions)
    if (action != RefRowAction.delete || model.deletes != null) action,
];

/// Runs [action] on [row].
void _runAction(RefRowAction action, BookmarkRow row, ListModel model) {
  switch (action) {
    case RefRowAction.newHere:
      unawaited(model.newHere(row));
    case RefRowAction.delete:
      model.delete(row);
    case RefRowAction.track:
      unawaited(model.track(row));
  }
}

/// [row]'s right-click menu: its actions, Rename… for a local bookmark ([onRename]), Copy name ([onCopy]).
List<ZsMenuEntry> _rowMenu(
  AppLocalizations strings,
  BookmarkRow row,
  ListModel model, {
  required ValueChanged<BookmarkRow>? onRename,
  required VoidCallback onCopy,
}) {
  final String? reason = _reason(strings, model);
  final String kind = model.kind.name;
  final List<RefRowAction> actions = _actions(row, model);
  return <ZsMenuEntry>[
    for (final RefRowAction action in actions)
      ZsMenuItem(
        label: _actionLabel(strings, row, action),
        icon: switch (action) {
          RefRowAction.newHere => ZI.plus,
          RefRowAction.delete => ZI.abandon,
          RefRowAction.track => null,
        },
        cmd: _command(row, model.kind, action),
        danger: action == RefRowAction.delete,
        enabled: reason == null,
        tooltip: reason,
        identifier: '$kind-menu-${action.name}',
        onSelected: () => _runAction(action, row, model),
      ),
    if (row.renamable)
      ZsMenuItem(
        label: strings.refsRename,
        icon: ZI.describe,
        enabled: reason == null && onRename != null,
        tooltip: reason,
        identifier: '$kind-menu-rename',
        onSelected: onRename == null ? null : () => onRename(row),
      ),
    if (actions.isNotEmpty || row.renamable) const ZsMenuSeparator(),
    ZsMenuItem(label: strings.refsCopyName, icon: ZI.copy, identifier: '$kind-menu-copy', onSelected: onCopy),
  ];
}

/// Why [model]'s verbs cannot run, or null.
String? _reason(AppLocalizations strings, ListModel model) => model.graph.actionsEnabled
    ? null
    : model.graph.stale != null
    ? strings.staleTitle
    : strings.bookmarksBusy;

/// A row's hover, focus and tap area around its [child]: the hover and focus fill, the focus ring, the padding.
class _RowBox extends StatelessWidget {
  const _RowBox({
    required this.row,
    required this.model,
    required this.hoverFocus,
    required this.tree,
    required this.showActions,
    required this.depth,
    required this.ring,
    required this.inactive,
    required this.onPick,
    required this.child,
  });

  final BookmarkRow row;
  final ListModel model;
  final _RowTileController hoverFocus;

  /// Whether it is a panel's tree row, not a preview row.
  final bool tree;

  /// Whether the catalogue shows the row's buttons without hover or focus.
  final bool showActions;
  final int depth;
  final bool ring;
  final bool inactive;
  final VoidCallback onPick;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final bool pickable = _pickable(row, model);
    return MouseRegion(
      cursor: pickable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: hoverFocus.enter,
      onExit: hoverFocus.exit,
      child: Focus(
        focusNode: hoverFocus.focus,
        canRequestFocus: tree,
        skipTraversal: !tree,
        includeSemantics: false,
        // Whether a pick can go anywhere is read when the key arrives.
        onKeyEvent: (_, event) => hoverFocus.key(event, pickable: _pickable(row, model), onPick: onPick),
        onFocusChange: hoverFocus.focusChanged,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: pickable ? onPick : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: (hoverFocus.hovered || (tree && (hoverFocus.focused || showActions))) && !inactive
                  ? colors.flHover
                  : null,
              borderRadius: BorderRadius.circular(6),
              border: ring ? Border.all(color: colors.focusRing, width: 2) : null,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: tree ? 40 : 0),
              child: Padding(
                padding: tree
                    ? EdgeInsets.only(left: 8 + 14.0 * depth + 20, right: 8, top: 4, bottom: 4)
                    : const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                child: Align(alignment: Alignment.centerLeft, widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name over "id · subject".
class _RowText extends StatelessWidget {
  const _RowText({required this.row, required this.label, required this.query});

  final BookmarkRow row;

  /// The tree leaf's label; null shows the whole name.
  final String? label;

  /// The filter text highlighted in the label.
  final String query;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle mono = ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textDim);
    final String? label = this.label;
    final String? remote = row.remote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text.rich(
          TextSpan(
            children: label == null
                ? <InlineSpan>[TextSpan(text: row.display)]
                : <InlineSpan>[
                    ..._highlighted(label, query, colors.accent),
                    if (remote != null)
                      TextSpan(
                        text: '@$remote', // l10n-ignore: jj's symbol
                        style: TextStyle(color: colors.textFaint),
                      ),
                  ],
          ),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.text),
        ),
        Text.rich(
          _sub(colors, row, mono),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: ZsType.meta.copyWith(color: colors.textDim),
        ),
      ],
    );
  }
}

/// "id · subject": the change id with jj's shortest prefix bold, max(prefix, 8) characters (decision 16.35), then the
/// subject or jj's "(no description set)"; the id alone while the subject is unknown.
InlineSpan _sub(ZsColors colors, BookmarkRow row, TextStyle mono) {
  final String? target = row.bookmark.target;
  if (target == null) {
    return const TextSpan();
  }
  final int shown = math.min(target.length, math.max(row.prefix, 8));
  final int bold = math.min(row.prefix, shown);
  final String? subject = row.subject;
  return TextSpan(
    children: <InlineSpan>[
      TextSpan(
        text: target.substring(0, bold),
        style: mono.copyWith(
          fontWeight: FontWeight.w600,
          fontVariations: const <FontVariation>[FontVariation.weight(600)],
          color: colors.textMuted,
        ),
      ),
      TextSpan(text: target.substring(bold, shown), style: mono),
      if (subject != null) TextSpan(text: ' · ${subject.isEmpty ? _noDescription : subject}'),
    ],
  );
}

/// The state mark: `.zs-bm-state`, mono `--fs-xs`, `--add` ahead, `--rem` behind (DS graph.css:56-57); the conflict
/// glyph for a conflict.
class _RowState extends StatelessWidget {
  const _RowState({required this.row});

  final BookmarkRow row;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? short = bookmarkStateShort(context.l10n, row);
    if (short == null) {
      return ZanshinIcon(ZI.conflict, size: ZsIconSize.sm, color: colors.conflict);
    }
    return Text(
      short,
      style: ZsType.id.copyWith(
        fontSize: ZsType.fsXs,
        color: switch (row.state) {
          BookmarkRowState.ahead || BookmarkRowState.notPushed => colors.add,
          BookmarkRowState.behind => colors.rem,
          _ => colors.textDim,
        },
      ),
    );
  }
}

/// The command [action] of [row] (a [kind] row) runs, as its tooltip and menu row show it.
String _command(BookmarkRow row, RefKind kind, RefRowAction action) => switch (action) {
  RefRowAction.newHere => ListModel.newCommand(row),
  RefRowAction.track => row.trackAction!.command,
  RefRowAction.delete => switch (kind) {
    RefKind.bookmark => GraphBookmarkDelete(<String>[row.bookmark.name]).command,
    RefKind.tag => GraphTagDelete(<String>[row.bookmark.name]).command,
  },
};

/// [action]'s label on [row]'s button and menu row.
String _actionLabel(AppLocalizations strings, BookmarkRow row, RefRowAction action) => switch (action) {
  RefRowAction.newHere => strings.refsNewHere,
  RefRowAction.delete => strings.refsDelete,
  RefRowAction.track =>
    row.trackAction is GraphBookmarkUntrack || row.trackAction is GraphTagUntrack
        ? strings.bookmarksUntrack
        : strings.bookmarksTrack,
};

/// The row's buttons, in place of the state: icon buttons for New and Delete…, text buttons for Track and Untrack;
/// each tooltip carries its command, and while the runner cannot run they are disabled with the reason.
class _RowButtons extends StatelessWidget {
  const _RowButtons({required this.row, required this.model, required this.index});

  final BookmarkRow row;
  final ListModel model;

  /// The row's position in the flat list, for the identifiers.
  final int index;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String kind = model.kind.name;
    final String? reason = _reason(strings, model);
    final int i = index;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: <Widget>[
        for (final RefRowAction action in _actions(row, model))
          ZsTooltip(
            message: reason ?? _actionLabel(strings, row, action),
            cmd: _command(row, model.kind, action),
            child: switch (action) {
              RefRowAction.track => ZsButton(
                label: _actionLabel(strings, row, action),
                onPressed: reason == null ? () => _runAction(action, row, model) : null,
                disabledReason: reason,
                identifier: '$kind-track-$i',
              ),
              RefRowAction.newHere || RefRowAction.delete => ZsIconButton(
                icon: action == RefRowAction.newHere ? ZI.plus : ZI.abandon,
                label: _actionLabel(strings, row, action),
                size: ZsIconButtonSize.sm,
                tooltip: false,
                onPressed: reason == null ? () => _runAction(action, row, model) : null,
                disabledReason: reason,
                identifier: action == RefRowAction.newHere ? '$kind-row-new-$i' : '$kind-row-delete-$i',
              ),
            },
          ),
      ],
    );
  }
}
