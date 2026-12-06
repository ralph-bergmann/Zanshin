// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show Bookmark, LocalBookmark, RemoteBookmark;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_actions.dart';
import '../graph/graph_drag.dart';
import '../graph/graph_view_model.dart' show GraphViewModel;
import '../graph/project_files.dart' show announceCopied;
import '../graph/ref_action_tooltips.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import 'list_model.dart';

const _noDescription = '(no description set)'; // l10n-ignore: jj's text

/// Opens the rename popover of [row]'s bookmark beside [rect], the row's global rect (Story 11.31).
typedef BookmarkRename = void Function(BookmarkRow row, Rect rect);

/// One bookmark or tag row (DS kit.css:73-81, `.zk-bl-row`): the name (mono 12) over "id · subject", and the state
/// (graph.css:56-57); a target outside the layout at .55. A click, ↩ or Space picks it.
///
/// A preview row leads with the filled bookmark glyph (a tag's glyph for tags) in `--text-dim` and shows the whole
/// name. A panel row (Story 10.44) is a tree leaf: no glyph, indent 8 + 14 × [depth] + 20, min height 40, its [label]
/// (a remote row adds a dim `@remote`, its text at .6 while untracked) with [query] highlighted, the full name as
/// its tooltip; on hover or keyboard focus its buttons ([BookmarkRow.actions]) replace the state, and a right-click
/// opens its menu (the actions, Rename… for a local bookmark, Copy name). A bookmark row whose name a tag shares
/// ([BookmarkRow.tag]) ends in the `--warn` tag glyph, its hint as tooltip and in the VoiceOver label.
// WHY: Flutter needs a State for the row's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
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

  /// Opens the rename popover of a local bookmark beside the row, whose global rect it gets.
  final BookmarkRename? onRename;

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
    builder: (context, _) => _RowTile(config: widget, hoverFocus: _tile),
  );
}

/// The row of [config] in [hoverFocus]'s hover and focus look: a preview row as it is, a tree row inside its
/// right-click menu.
class _RowTile extends StatelessWidget {
  const _RowTile({required this.config, required this.hoverFocus});

  final BookmarkRowTile config;
  final _RowTileController hoverFocus;

  @override
  Widget build(BuildContext context) {
    final bool inactive = ZsAppearance.of(context).inactive;
    final BookmarkRow row = config.row;
    final ListModel model = config.model;
    final Bookmark bookmark = row.bookmark;
    final bool tree = !config.preview;
    // Picks the row as it is when the pick runs; a preview row closes the preview first.
    void pick() => _pick(config.model, config.row, config.preview ? ShellScope.maybeOf(context) : null);
    final String name = bookmark.name;
    final GraphViewModel graph = model.graph;
    // One list for the right-click menu and VoiceOver's actions.
    final List<ZsMenuEntry>? menu = tree ? _menuOf(context, config) : null;
    // A local bookmark drags onto the change it should point to (not while the actions are disabled; the stale tooltip
    // stays). Tags never drag.
    final Widget tile = GraphDragSource(
      drag: graph.drag,
      payload: GraphBookmarkDrag(name),
      enabled:
          model.kind == RefKind.bookmark &&
          bookmark.kind is LocalBookmark &&
          graphBookmarkDraggable(name) &&
          graph.actionsEnabled,
      child: _RowBox(
        row: row,
        model: model,
        hoverFocus: hoverFocus,
        tree: tree,
        showActions: config.showActions,
        depth: config.depth,
        ring: hoverFocus.focused && hoverFocus.focus.hasPrimaryFocus && !inactive,
        inactive: inactive,
        onPick: pick,
        child: _RowContent(config: config, hoverFocus: hoverFocus, onPick: pick, menu: menu),
      ),
    );
    return menu == null ? tile : _RowMenu(config: config, hoverFocus: hoverFocus, entries: menu, child: tile);
  }
}

/// The row's line: a preview row's glyph, the [_RowBody], then the buttons on hover or focus, else the state.
class _RowContent extends StatelessWidget {
  const _RowContent({required this.config, required this.hoverFocus, required this.onPick, required this.menu});

  final BookmarkRowTile config;
  final _RowTileController hoverFocus;
  final VoidCallback onPick;

  /// A tree row's menu entries, or null.
  final List<ZsMenuEntry>? menu;

  @override
  Widget build(BuildContext context) {
    final BookmarkRow row = config.row;
    final ListModel model = config.model;
    final bool tree = !config.preview;
    final List<RefRowAction> actions = _actions(row, model);
    final bool showActions =
        tree && (hoverFocus.hovered || hoverFocus.focused || config.showActions) && actions.isNotEmpty;
    final Widget trailing = showActions
        ? _RowButtons(row: row, model: model, index: config.index)
        : Opacity(
            opacity: row.visible ? 1 : .55,
            child: _RowState(row: row),
          );
    final ZsColors colors = ZsColors.of(context);
    return Row(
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
        Expanded(
          child: _RowBody(config: config, onPick: onPick, menu: menu),
        ),
        trailing,
        if (row.tag case final RefTagTwin tag)
          ZsTooltip(
            message: _tagTwin(context.l10n, row, tag),
            // The row's VoiceOver label reads the sentence.
            child: ExcludeSemantics(
              child: ZanshinIcon(
                ZI.tag,
                size: ZsIconSize.sm,
                color: colors.warn,
                key: ValueKey<String>('${model.kind.name}-row-tag-${config.index}'),
              ),
            ),
          ),
      ],
    );
  }
}

/// The row's text and its VoiceOver button, which runs [onPick] while a pick can go anywhere, with the enabled entries
/// of the [menu] as its custom actions.
class _RowBody extends StatelessWidget {
  const _RowBody({required this.config, required this.onPick, required this.menu});

  final BookmarkRowTile config;
  final VoidCallback onPick;

  /// A tree row's menu entries, or null.
  final List<ZsMenuEntry>? menu;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final BookmarkRow row = config.row;
    final ListModel model = config.model;
    final bool pickable = _pickable(row, model);
    final bool blocked = row.pickable && !pickable;
    final String state = strings.bookmarksRow(row.display, bookmarkStateLong(strings, row));
    final String label = switch (row.tag) {
      final RefTagTwin tag => '$state ${_tagTwin(strings, row, tag)}',
      null => state,
    };
    final bool tree = !config.preview;
    final bool untracked = switch (row.bookmark.kind) {
      RemoteBookmark(:final bool tracked) => !tracked,
      LocalBookmark() => false,
    };
    final double opacity = (row.visible ? 1 : .55) * (tree && untracked ? .6 : 1);
    return Semantics(
      container: true,
      identifier: '${model.kind.name}-row-${config.index}',
      label: blocked ? '$label, ${strings.staleTitle}' : label,
      button: true,
      enabled: pickable,
      onTap: pickable ? onPick : null,
      // VoiceOver's path to the verbs, which show only on hover or keyboard focus.
      customSemanticsActions: _semanticActions(menu),
      child: ExcludeSemantics(
        child: ZsTooltip(
          message: blocked
              ? strings.staleTitle
              : tree
              ? row.display
              : label,
          child: Opacity(
            opacity: opacity,
            child: _RowText(row: row, label: config.label, query: config.query),
          ),
        ),
      ),
    );
  }
}

/// A tree row's right-click menu of [entries] around [child]; the context-menu key and ⇧F10 open it from the row.
class _RowMenu extends StatelessWidget {
  const _RowMenu({required this.config, required this.hoverFocus, required this.entries, required this.child});

  final BookmarkRowTile config;
  final _RowTileController hoverFocus;
  final List<ZsMenuEntry> entries;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ListModel model = config.model;
    return ZsMenuAnchor(
      controller: hoverFocus.rowMenu,
      entries: entries,
      semanticLabel: strings.refsActions,
      identifier: '${model.kind.name}-row-menu',
      // The card menus' limits: a long name's command ends in an ellipsis rather than pushing the label out.
      cmdMaxWidth: 200,
      maxWidth: 360,
      builder: (context, menu) => GestureDetector(
        onSecondaryTapUp: (details) => menu.open(position: details.localPosition),
        child: child,
      ),
    );
  }
}

/// The keyboard's right-click: the context-menu key, or ⇧F10 with no other modifier.
const _menuKeys = <SingleActivator>[
  SingleActivator(LogicalKeyboardKey.contextMenu),
  SingleActivator(LogicalKeyboardKey.f10, shift: true),
];

/// What a [BookmarkRowTile] keeps beside its row: its focus and hover, and the right-click menu.
class _RowTileController extends RowHoverFocus {
  _RowTileController() : super(debugLabel: 'bookmark row');

  /// The tree row's right-click menu.
  final rowMenu = ZsMenuController();

  /// While the row has the primary focus: the keyboard's right-click (the context-menu key or ⇧F10) opens the
  /// [rowMenu] below the row, and ↩ and Space run [onPick] while the row is [pickable].
  KeyEventResult key(KeyEvent event, {required bool pickable, required VoidCallback onPick}) {
    if (!focus.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    if (_menuKeys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
      rowMenu.open();
      return KeyEventResult.handled;
    }
    return pickable ? rowActivateKey(event, onPick) : KeyEventResult.ignored;
  }

  @override
  void dispose() {
    rowMenu.dispose();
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
  BookmarkRowState.differs => '*', // l10n-ignore: jj log's symbol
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
    BookmarkRowState.differs => strings.bookmarksStateDiffers(other),
    BookmarkRowState.notPushed => strings.bookmarksStateNotPushed(other),
    BookmarkRowState.local => strings.bookmarksStateLocal,
    BookmarkRowState.remote => strings.bookmarksStateRemote,
    BookmarkRowState.deleted => strings.bookmarksStateDeleted,
    BookmarkRowState.notCreated => strings.bookmarksStateNotCreated,
    BookmarkRowState.conflicted => strings.bookmarksStateConflicted,
    BookmarkRowState.divergent => strings.bookmarksStateDivergent,
  };
}

/// ↩ and Space run [activate]; other keys pass on.
KeyEventResult rowActivateKey(KeyEvent event, VoidCallback activate) {
  if (event is KeyDownEvent &&
      (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space)) {
    activate();
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// [text] with every case-insensitive match of [query] in 600 and underlined in `--accent` (Story 10.44's filter).
List<InlineSpan> rowHighlighted(String text, String query, Color accent) {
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

/// The hint of a bookmark [row] whose name [tag] shares.
String _tagTwin(AppLocalizations strings, BookmarkRow row, RefTagTwin tag) =>
    strings.bookmarksTagTwin(row.display, tag.shortId);

/// Whether a pick of [row] can go anywhere now.
bool _pickable(BookmarkRow row, ListModel model) => row.pickable && !model.pickBlocked(row);

/// Picks [row]; [shell] (a preview row's) closes its preview first.
void _pick(ListModel model, BookmarkRow row, ShellController? shell) {
  shell?.closePreview();
  model.pick(row);
}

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
                    ...rowHighlighted(label, query, colors.accent),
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

/// [row]'s verbs; Delete… only where [model] has a delete flow.
List<RefRowAction> _actions(BookmarkRow row, ListModel model) => <RefRowAction>[
  for (final RefRowAction action in row.actions)
    if (action != RefRowAction.delete || model.deletes != null) action,
];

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

/// A tree row's menu entries: the row's actions, Rename… for a local bookmark, Copy name. [context] is the row's, whose
/// box Rename… measures.
List<ZsMenuEntry> _menuOf(BuildContext context, BookmarkRowTile config) {
  void copyName() {
    unawaited(Clipboard.setData(ClipboardData(text: config.row.display)));
    announceCopied(context);
  }

  final BookmarkRename? onRename = config.onRename;
  // The row's rect when Rename… is picked, so the popover hangs beside where the row is then.
  void rename(BookmarkRow row) {
    final RenderObject? box = context.findRenderObject();
    if (onRename != null && box is RenderBox && box.hasSize) {
      onRename(row, box.localToGlobal(Offset.zero) & box.size);
    }
  }

  return _rowMenu(
    context.l10n,
    config.row,
    config.model,
    onRename: onRename == null ? null : rename,
    onCopy: copyName,
  );
}

/// The enabled entries of [menu] as VoiceOver's custom actions; none without a menu.
Map<CustomSemanticsAction, VoidCallback>? _semanticActions(List<ZsMenuEntry>? menu) => switch (menu) {
  final List<ZsMenuEntry> menu => <CustomSemanticsAction, VoidCallback>{
    for (final ZsMenuItem item in menu.whereType<ZsMenuItem>())
      if (item.onSelected case final VoidCallback onSelected when item.enabled)
        CustomSemanticsAction(label: item.label): onSelected,
  },
  null => null,
};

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
String? _reason(AppLocalizations strings, ListModel model) {
  final GraphViewModel graph = model.graph;
  return graph.actionsEnabled
      ? null
      : graph.stale != null
      ? strings.staleTitle
      : strings.bookmarksBusy;
}

/// The row's buttons, in place of the state: icon buttons for New and Delete…, text buttons for Track and Untrack;
/// each tooltip says what it does over its command, and while the runner cannot run they are disabled with the reason.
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
            message: reason ?? _sentence(strings, row, model.kind, action),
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

/// The command [action] of [row] (a [kind] row) runs, as its tooltip and menu row show it.
String _command(BookmarkRow row, RefKind kind, RefRowAction action) {
  final Bookmark bookmark = row.bookmark;
  return switch (action) {
    RefRowAction.newHere => ListModel.newCommand(row),
    RefRowAction.track => row.trackAction!.command,
    RefRowAction.delete => switch (kind) {
      RefKind.bookmark => GraphBookmarkDelete(<String>[bookmark.name]).command,
      RefKind.tag => GraphTagDelete(<String>[bookmark.name]).command,
    },
  };
}

/// [action]'s label on [row]'s button and menu row.
String _actionLabel(AppLocalizations strings, BookmarkRow row, RefRowAction action) => switch (action) {
  RefRowAction.newHere => strings.refsNewHere,
  RefRowAction.delete => strings.refsDelete,
  RefRowAction.track =>
    row.trackAction is GraphBookmarkUntrack || row.trackAction is GraphTagUntrack
        ? strings.bookmarksUntrack
        : strings.bookmarksTrack,
};

/// A row's focus and whether the pointer is over it or the keyboard focus on it. Notifies on each change, so the row
/// rebuilds its hover and focus look.
class RowHoverFocus extends ChangeNotifier {
  RowHoverFocus({required String debugLabel}) : focus = FocusNode(debugLabel: debugLabel);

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

/// What [action] on [row] (a [kind] row) does, as the first line of its button's tooltip.
String _sentence(AppLocalizations strings, BookmarkRow row, RefKind kind, RefRowAction action) => switch (action) {
  RefRowAction.newHere => strings.tipNewHere,
  RefRowAction.track => refActionTooltip(strings, row.trackAction!),
  RefRowAction.delete => switch (kind) {
    RefKind.bookmark => strings.tipDeleteBookmark,
    RefKind.tag => strings.tipDeleteTag,
  },
};
