// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../window/app_window_actions.dart';
import 'graph_card.dart';
import 'graph_content.dart';
import 'graph_drag.dart';
import 'graph_inspector.dart';
import 'graph_layout.dart';
import 'graph_move_sheet.dart';
import 'graph_ports.dart';
import 'graph_ref_name.dart';
import 'graph_view_model.dart';
import 'hatch_swatch.dart';

final _log = Logger('zanshin.graph.menu');

/// jj's mirror of the colocated Git refs (`default_ignored_remote_name`, `../jj` v0.46.0 cli/src/cli_util.rs): no
/// remote to track.
const _gitRemote = 'git'; // l10n-ignore: jj's remote name

/// The widest a menu row's command gets (Claude's proposal; the Project menu's limit is 130): Revert's
/// `jj revert -r <8-char id> -B @` fits whole, a long bookmark name still ends in an ellipsis.
const double _cmdMaxWidth = 200;

/// The widest the card and bookmark menus grow: the DS 320 fits commands without ids (`menus.css:6`), these show
/// the short id (Story 10.15).
const double _menuMaxWidth = 360;

/// Delete of the bookmark `name` through the project's delete flow (Story 10.44), given jj's `--all-remotes` [rows].
typedef GraphDeleteBookmark = void Function(String name, List<Bookmark> rows);

/// A sheet a menu row asks for (Story 10.46): the name sheet or the move picker.
@immutable
sealed class GraphSheetRequest {
  const GraphSheetRequest();
}

/// What the name sheet asks for (Story 10.15): its [title], the field's [label], the [confirm] verb, and the [action]
/// the typed text makes on a change id (the short id for the shown command, the node key to run). With [refName]
/// (Story 10.46) the field takes a bookmark or tag name: characters git refuses become `_`, and a broken whole-name rule
/// disables the confirm.
class GraphNameRequest extends GraphSheetRequest {
  /// A sheet titled [title].
  const GraphNameRequest({
    required this.title,
    required this.label,
    required this.confirm,
    required this.action,
    this.refName = true,
  });

  /// The sheet's title.
  final String title;

  /// The field's accessible name.
  final String label;

  /// The confirm button's verb.
  final String confirm;

  /// The action for the typed text on the change `id`.
  final GraphAction Function(String text, String id) action;

  /// Whether the field takes a ref name (false: a revision, typed as is).
  final bool refName;
}

/// "Move existing here…" (Story 10.46): the move picker over the existing bookmarks, or the tags when [tag].
class GraphMoveRequest extends GraphSheetRequest {
  /// The picker of bookmarks, or of tags when [tag].
  const GraphMoveRequest({required this.tag});

  /// Whether it moves a tag.
  final bool tag;
}

/// Which way a bookmark move goes (Story 10.46): along the history, back to an ancestor, or across to another branch.
enum GraphMoveDirection {
  /// A fast-forward.
  forward,

  /// To an ancestor of where it is (or where it is is outside the layout: the flag's own word).
  backwards,

  /// To a change on another branch.
  sideways,
}

/// The backend's answer for one bookmark move: its `direction`, or the `refusal` (context ?? code) when jj would refuse.
typedef GraphMoveCheck = ({GraphMoveDirection direction, String? refusal});

/// Whether `jj bookmark move [name] --to [to]` from [from] (the bookmark's change now) would run (Story 10.46): one
/// `dropActions` preview; a move that needs `--allow-backwards` goes backwards when [to] is an ancestor of [from] in
/// [layout], sideways when both are in it and it is not, else backwards. Null when the preview fails.
Future<GraphMoveCheck?> graphBookmarkMoveCheck(
  GraphDrops drops,
  GraphLayout? layout, {
  required String name,
  required String from,
  required String to,
}) async {
  final DropActions actions;
  try {
    actions = await drops.dropActions(BookmarkDropSource(name), <DropLocation>[
      DropLocation(onto: <String>[to]),
    ]);
  } on Object catch (error, stack) {
    final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
    _log.warning('bookmark move preview failed: $reason', error, stack);
    return null;
  }
  for (final DropAction action in actions.actions) {
    if (action.verb != DropVerb.bookmarkMove) {
      continue;
    }
    final ActionOutcome outcome = action.outcome;
    if (outcome.status == ActionStatus.refused) {
      final ActionRefusal? r = outcome.refusal;
      return (direction: GraphMoveDirection.forward, refusal: r == null ? null : r.context ?? r.code);
    }
    if (!outcome.allowBackwardsNeeded) {
      return (direction: GraphMoveDirection.forward, refusal: null);
    }
    final int? fromNode = layout?.indexOfKey(from);
    final int? toNode = layout?.indexOfKey(to);
    final GraphMoveDirection direction = layout == null || fromNode == null || toNode == null
        ? GraphMoveDirection.backwards
        : _isAncestor(layout, toNode, of: fromNode)
        ? GraphMoveDirection.backwards
        : GraphMoveDirection.sideways;
    return (direction: direction, refusal: null);
  }
  return null;
}

/// Whether [node] is an ancestor of [of] through the layout's edges (an indirect edge is ancestry through hidden
/// commits).
bool _isAncestor(GraphLayout layout, int node, {required int of}) {
  final seen = <int>{of};
  final pending = <int>[of];
  while (pending.isNotEmpty) {
    final ({int start, int end}) edges = layout.parentEdges(pending.removeLast());
    for (int e = edges.start; e < edges.end; e++) {
      final int parent = layout.parentOf(e);
      if (parent == node) {
        return true;
      }
      if (seen.add(parent)) {
        pending.add(parent);
      }
    }
  }
  return false;
}

/// Whether one of [node]'s direct parents in the layout is immutable.
bool _parentImmutable(GraphLayout layout, int node) {
  final ({int start, int end}) edges = layout.parentEdges(node);
  for (int e = edges.start; e < edges.end; e++) {
    if (layout.kindOf(e) == GraphEdgeKind.direct && layout.isImmutable(layout.parentOf(e))) {
      return true;
    }
  }
  return false;
}

/// Whether one of [node]'s direct children in the layout is immutable.
bool _childImmutable(GraphLayout layout, int node) {
  final ({int start, int end}) slots = layout.childEdges(node);
  for (int s = slots.start; s < slots.end; s++) {
    final int e = layout.childEdgeAt(s);
    if (layout.kindOf(e) == GraphEdgeKind.direct && layout.isImmutable(layout.childOf(e))) {
      return true;
    }
  }
  return false;
}

/// The card menu's rows for [node] (Story 10.15), a pure function of the layout: on a mutable change New change on
/// top, Insert after, Insert before · Edit, Describe…, Squash into parent, Absorb into ancestors, Copy › · Revert,
/// Abandon; on an immutable
/// one New change on top, Insert after (not when a child is immutable), Revert · the "Immutable" note, Immutable
/// commits… (Settings' page, [onImmutableCommits]; disabled without it); on the root New change on top. Every non-root
/// menu ends with Create bookmark here… and Create tag here… (Story 10.45), which [ask] for a name (disabled without
/// it). Each row's command is its action's with the short id; [run] gets the action with the node key. While
/// [blocked] names a reason every jj row is disabled with it as its tooltip.
List<ZsMenuEntry> graphCardMenuEntries(
  AppLocalizations strings,
  GraphLayout layout,
  int node, {
  required String? blocked,
  required ValueChanged<GraphAction> run,
  GraphContent? content,
  ValueChanged<String>? onDescribe,
  ValueChanged<String>? onSquash,
  VoidCallback? onImmutableCommits,
  ValueChanged<GraphSheetRequest>? ask,
}) {
  final data = GraphCardData.of(layout, node, content: content);
  final String key = data.key;
  final String short = graphShortId(layout, node);

  ZsMenuItem verb(
    String label,
    String icon,
    GraphAction Function(String id) action, {
    required String identifier,
    String? reason,
    bool danger = false,
    ValueChanged<String>? select,
  }) {
    final String? why = blocked ?? reason;
    return ZsMenuItem(
      label: label,
      icon: icon,
      cmd: action(short).command,
      danger: danger,
      enabled: why == null,
      tooltip: why,
      identifier: identifier,
      onSelected: select == null ? () => run(action(key)) : () => select(key),
    );
  }

  final ZsMenuItem newOnTop = verb(
    strings.cardMenuNewOnTop,
    ZI.newOnTop,
    (id) => GraphNew(parents: <String>[id]),
    identifier: 'card-menu-new',
  );
  if (data.isRoot) {
    return <ZsMenuEntry>[newOnTop];
  }
  // No command column: the name sheet shows the live command once a name is typed.
  ZsMenuItem create(String label, String icon, String identifier, GraphNameRequest request) => ZsMenuItem(
    label: label,
    icon: icon,
    enabled: blocked == null && ask != null,
    tooltip: blocked,
    identifier: identifier,
    onSelected: ask == null ? null : () => ask(request),
  );
  final createGroup = <ZsMenuEntry>[
    const ZsMenuSeparator(),
    create(strings.cardMenuCreateBookmark, ZI.bookmark, 'card-menu-create-bookmark', _createBookmarkRequest(strings)),
    create(strings.cardMenuCreateTag, ZI.tag, 'card-menu-create-tag', _createTagRequest(strings)),
  ];
  final ZsMenuItem insertAfter = verb(
    strings.cardMenuInsertAfter,
    ZI.insertAfter,
    (id) => GraphNew(insertAfter: <String>[id]),
    identifier: 'card-menu-insert-after',
  );
  final int? at = layout.workingCopyIndex;
  final ZsMenuItem revert = verb(
    strings.cardMenuRevert,
    ZI.revert,
    GraphRevert.new,
    identifier: 'card-menu-revert',
    reason: data.isWorkingCopy
        ? strings.cardMenuRevertAt
        : at != null && !_isAncestor(layout, node, of: at)
        ? strings.cardMenuRevertNotAncestor
        : (data.content?.empty ?? false)
        ? strings.cardMenuRevertEmpty
        : null,
  );
  if (data.immutable) {
    return <ZsMenuEntry>[
      newOnTop,
      if (!_childImmutable(layout, node)) insertAfter,
      revert,
      const ZsMenuSeparator(),
      ZsMenuNote(strings.cardMenuImmutable, leading: const HatchSwatch()),
      ZsMenuItem(
        label: strings.cardMenuImmutableCommits,
        icon: ZI.settings,
        enabled: onImmutableCommits != null,
        identifier: 'card-menu-immutable-commits',
        onSelected: onImmutableCommits,
      ),
      ...createGroup,
    ];
  }
  final GraphCommitContent? loaded = data.content;
  void copy(String text) => unawaited(Clipboard.setData(ClipboardData(text: text)));
  return <ZsMenuEntry>[
    newOnTop,
    insertAfter,
    verb(
      strings.cardMenuInsertBefore,
      ZI.insertBefore,
      (id) => GraphNew(insertBefore: <String>[id]),
      identifier: 'card-menu-insert-before',
    ),
    const ZsMenuSeparator(),
    verb(
      strings.cardMenuEdit,
      ZI.workingCopyAt,
      GraphEdit.new,
      identifier: 'card-menu-edit',
      reason: data.isWorkingCopy ? strings.cardMenuEditAlready : null,
    ),
    ZsMenuItem(
      label: strings.cardMenuDescribe,
      icon: ZI.describe,
      cmd: GraphDescribe.fromParagraphs(short, const <String>[]).command,
      enabled: blocked == null && onDescribe != null,
      tooltip: blocked,
      identifier: 'card-menu-describe',
      onSelected: onDescribe == null ? null : () => onDescribe(key),
    ),
    verb(
      strings.cardMenuSquash,
      ZI.squash,
      (id) => GraphSquash(revision: id),
      identifier: 'card-menu-squash',
      // Through the inspector, which asks for a combined description as the CLI's editor does (Story 10.25).
      select: onSquash,
      reason: data.merge
          ? strings.cardMenuSquashMerge
          : _parentImmutable(layout, node)
          ? strings.cardMenuSquashParentImmutable
          : null,
    ),
    // No preview here: jj answers "Nothing changed." when no hunk belongs to an earlier change.
    verb(strings.cardMenuAbsorb, ZI.squashInto, GraphAbsorb.new, identifier: 'card-menu-absorb'),
    ZsMenuItem(
      label: strings.cardMenuCopy,
      icon: ZI.copy,
      // Read-only: it runs no jj, so a busy or stale graph leaves it on.
      identifier: 'card-menu-copy',
      submenu: <ZsMenuEntry>[
        ZsMenuItem(
          label: strings.cardMenuCopyChangeId,
          identifier: 'card-menu-copy-change-id',
          onSelected: () => copy(data.changeId),
        ),
        ZsMenuItem(
          label: strings.cardMenuCopyDescription,
          enabled: loaded != null,
          identifier: 'card-menu-copy-description',
          onSelected: loaded == null ? null : () => copy(loaded.description),
        ),
      ],
    ),
    const ZsMenuSeparator(),
    revert,
    verb(
      strings.cardMenuAbandon,
      ZI.abandon,
      (id) => GraphAbandon(<String>[id]),
      identifier: 'card-menu-abandon',
      danger: true,
    ),
    ...createGroup,
  ];
}

/// The name sheet's request for "Create bookmark here…" (the bookmark popover and the card menu):
/// `jj bookmark create <name> -r <id>`.
GraphNameRequest _createBookmarkRequest(AppLocalizations strings) => GraphNameRequest(
  title: strings.nameSheetCreateTitle,
  label: strings.nameSheetNameLabel,
  confirm: strings.nameSheetCreate,
  action: (text, id) => GraphBookmarkCreate(<String>[text], revision: id),
);

/// The name sheet's request for "Create tag here…" (Story 10.45): `jj tag set <name> -r <id>`.
GraphNameRequest _createTagRequest(AppLocalizations strings) => GraphNameRequest(
  title: strings.nameSheetCreateTagTitle,
  label: strings.nameSheetTagNameLabel,
  confirm: strings.nameSheetCreate,
  action: (text, id) => GraphTagSet(<String>[text], revision: id),
);

/// The thin bookmark popover's rows for [node] (Story 10.15): per local bookmark a submenu Rename…, Move to…,
/// Delete; per remote bookmark (not `git`) a submenu with Track or Untrack as [bookmarks] (jj's live `bookmark list
/// --all-remotes`) says, disabled "Reading bookmarks…" while it is null (or with the failure when [readFailed]);
/// then Create bookmark here…, which [ask]s for a name, and Move existing here…, which asks for the move picker (Story
/// 10.46). While [blocked] names a reason every
/// row is disabled with it. With [delete] (Story 10.44) Delete hands the name to the shared delete flow, disabled
/// when the read failed; without it Delete runs `jj bookmark delete` itself.
List<ZsMenuEntry> graphBookmarkMenuEntries(
  AppLocalizations strings,
  GraphLayout layout,
  int node, {
  required String? blocked,
  required ValueChanged<GraphAction> run,
  required List<Bookmark>? bookmarks,
  required ValueChanged<GraphSheetRequest> ask,
  bool readFailed = false,
  GraphDrag? drag,
  ValueChanged<String>? delete,
}) {
  final List<GraphRef> refs = layout.refsOf(node);

  ZsMenuItem item(
    String label, {
    required String identifier,
    GraphAction? action,
    VoidCallback? onSelected,
    String? reason,
    bool mono = false,
    bool danger = false,
    List<ZsMenuEntry>? submenu,
    Widget Function(Widget row)? wrap,
  }) {
    final String? why = blocked ?? reason;
    return ZsMenuItem(
      label: label,
      cmd: action?.command,
      mono: mono,
      danger: danger,
      enabled: why == null,
      tooltip: why,
      identifier: identifier,
      submenu: submenu,
      onSelected: onSelected ?? (action == null ? null : () => run(action)),
      wrap: wrap,
    );
  }

  bool? tracked(String name, String remote) {
    for (final Bookmark bookmark in bookmarks ?? const <Bookmark>[]) {
      if (bookmark.kind case RemoteBookmark(:final String remoteName, :final bool tracked)
          when bookmark.name == name && remoteName == remote) {
        return tracked;
      }
    }
    return null;
  }

  final rows = <ZsMenuEntry>[];
  for (final ref in refs) {
    final String name = ref.name;
    final String? remote = ref.remote;
    if (remote == null) {
      rows.add(
        item(
          name,
          mono: true,
          identifier: 'bookmark-menu-$name',
          // Story 10.10: the row drags the bookmark onto another change.
          wrap: (row) => GraphDragSource(
            drag: drag,
            payload: GraphBookmarkDrag(name),
            enabled: blocked == null && graphBookmarkDraggable(name),
            child: row,
          ),
          submenu: <ZsMenuEntry>[
            item(
              strings.bookmarkMenuRename,
              identifier: 'bookmark-menu-rename',
              onSelected: () => ask(
                GraphNameRequest(
                  title: strings.nameSheetRenameTitle(name),
                  label: strings.nameSheetNameLabel,
                  confirm: strings.nameSheetRename,
                  action: (text, _) => GraphBookmarkRename(name, text),
                ),
              ),
            ),
            item(
              strings.bookmarkMenuMoveTo,
              identifier: 'bookmark-menu-move-to',
              onSelected: () => ask(
                GraphNameRequest(
                  title: strings.nameSheetMoveToTitle(name),
                  label: strings.nameSheetRevisionLabel,
                  confirm: strings.nameSheetMove,
                  action: (text, _) => GraphBookmarkMove(<String>[name], to: text),
                  refName: false,
                ),
              ),
            ),
            if (delete == null)
              item(
                strings.bookmarkMenuDelete,
                identifier: 'bookmark-menu-delete',
                action: GraphBookmarkDelete(<String>[name]),
                danger: true,
              )
            else
              // Story 10.44: the shared delete flow decides by the read's tracked remotes, so a failed read disables it.
              ZsMenuItem(
                label: strings.refsDelete,
                cmd: GraphBookmarkDelete(<String>[name]).command,
                danger: true,
                enabled: (blocked ?? (readFailed ? strings.bookmarkMenuReadFailed : null)) == null,
                tooltip: blocked ?? (readFailed ? strings.bookmarkMenuReadFailed : null),
                identifier: 'bookmark-menu-delete',
                onSelected: () => delete(name),
              ),
          ],
        ),
      );
      continue;
    }
    if (remote == _gitRemote) {
      continue;
    }
    final bool? isTracked = bookmarks == null ? null : tracked(name, remote);
    if (bookmarks != null && isTracked == null) {
      // The read no longer knows it: nothing to track.
      continue;
    }
    final display = '$name@$remote'; // l10n-ignore: jj's symbol
    rows.add(
      item(
        display,
        mono: true,
        identifier: 'bookmark-menu-$display',
        reason: isTracked != null
            ? null
            : readFailed
            ? strings.bookmarkMenuReadFailed
            : strings.bookmarkMenuReading,
        submenu: <ZsMenuEntry>[
          if (isTracked ?? false)
            item(
              strings.bookmarksUntrack,
              identifier: 'bookmark-menu-untrack',
              action: GraphBookmarkUntrack(name, remote),
            )
          else
            item(strings.bookmarksTrack, identifier: 'bookmark-menu-track', action: GraphBookmarkTrack(name, remote)),
        ],
      ),
    );
  }
  return <ZsMenuEntry>[
    ...rows,
    if (rows.isNotEmpty) const ZsMenuSeparator(),
    item(
      strings.bookmarkMenuCreate,
      identifier: 'bookmark-menu-create',
      onSelected: () => ask(_createBookmarkRequest(strings)),
    ),
    item(
      strings.bookmarkMenuMoveHere,
      identifier: 'bookmark-menu-move-here',
      onSelected: () => ask(const GraphMoveRequest(tag: false)),
    ),
  ];
}

/// The tag popover's rows for [node] (Story 10.45), the bookmark popover's pattern: per local tag a mono row with its
/// state ("on `<remotes>`" by [tags], jj's live `tag list --all-remotes` in `tagRow`'s shape, else "local only"; "Reading
/// tags…" while it is null, the failure when [readFailed]) and a submenu Delete… — through [delete] (10.44's flow,
/// disabled when the read failed), else `jj tag delete` at once; per remote tag (not `git`) Track or Untrack as the read
/// says; then Create tag here…, which [ask]s for a name, and Move existing here…, which asks for the move picker (Story
/// 10.46). While [blocked] names a reason every
/// row is disabled with it.
List<ZsMenuEntry> graphTagMenuEntries(
  AppLocalizations strings,
  GraphLayout layout,
  int node, {
  required String? blocked,
  required ValueChanged<GraphAction> run,
  required List<Bookmark>? tags,
  required ValueChanged<GraphSheetRequest> ask,
  bool readFailed = false,
  ValueChanged<String>? delete,
}) {
  final String? unread = tags != null
      ? null
      : readFailed
      ? strings.tagMenuReadFailed
      : strings.tagMenuReading;

  ZsMenuItem item(
    String label, {
    required String identifier,
    GraphAction? action,
    VoidCallback? onSelected,
    String? reason,
    String? cmd,
    String? state,
    bool mono = false,
    bool danger = false,
    List<ZsMenuEntry>? submenu,
  }) {
    final String? why = blocked ?? reason;
    return ZsMenuItem(
      label: label,
      cmd: cmd,
      shortcut: state,
      mono: mono,
      danger: danger,
      enabled: why == null,
      tooltip: why,
      identifier: identifier,
      submenu: submenu,
      onSelected: onSelected ?? (action == null ? null : () => run(action)),
    );
  }

  Bookmark? remoteRow(String name, String remote) {
    for (final Bookmark row in tags ?? const <Bookmark>[]) {
      if (row.kind case RemoteBookmark(:final String remoteName) when row.name == name && remoteName == remote) {
        return row;
      }
    }
    return null;
  }

  String stateOf(String name) {
    final remotes = <String>[
      for (final Bookmark row in tags ?? const <Bookmark>[])
        if (row.kind case RemoteBookmark(:final String remoteName)
            when row.name == name && remoteName != _gitRemote && row.target != null)
          remoteName,
    ];
    return unread ?? (remotes.isEmpty ? strings.tagMenuLocalOnly : strings.tagMenuOnRemotes(remotes.join(', ')));
  }

  final rows = <ZsMenuEntry>[];
  for (final GraphRef ref in layout.tagsOf(node)) {
    final String name = ref.name;
    final String? remote = ref.remote;
    if (remote == null) {
      final GraphAction deleteAction = GraphTagDelete(<String>[name]);
      rows.add(
        item(
          name,
          mono: true,
          state: stateOf(name),
          identifier: 'tag-menu-$name',
          submenu: <ZsMenuEntry>[
            item(
              strings.refsDelete,
              identifier: 'tag-menu-delete',
              cmd: deleteAction.command,
              danger: true,
              // 10.44's flow decides by the read's tracked remotes, so a failed read disables it.
              reason: delete != null && readFailed ? strings.tagMenuReadFailed : null,
              action: delete == null ? deleteAction : null,
              onSelected: delete == null ? null : () => delete(name),
            ),
          ],
        ),
      );
      continue;
    }
    if (remote == _gitRemote) {
      continue;
    }
    final Bookmark? row = remoteRow(name, remote);
    if (tags != null && row == null) {
      // The read no longer knows it: nothing to track.
      continue;
    }
    final display = '$name@$remote'; // l10n-ignore: jj's symbol
    final bool tracked = switch (row?.kind) {
      RemoteBookmark(:final bool tracked) => tracked,
      _ => false,
    };
    rows.add(
      item(
        display,
        mono: true,
        identifier: 'tag-menu-$display',
        reason: unread,
        submenu: <ZsMenuEntry>[
          if (tracked)
            item(strings.bookmarksUntrack, identifier: 'tag-menu-untrack', action: GraphTagUntrack(name, remote))
          else
            item(strings.bookmarksTrack, identifier: 'tag-menu-track', action: GraphTagTrack(name, remote)),
        ],
      ),
    );
  }
  return <ZsMenuEntry>[
    ...rows,
    if (rows.isNotEmpty) const ZsMenuSeparator(),
    item(strings.cardMenuCreateTag, identifier: 'tag-menu-create', onSelected: () => ask(_createTagRequest(strings))),
    item(
      strings.tagMenuMoveHere,
      identifier: 'tag-menu-move-here',
      onSelected: () => ask(const GraphMoveRequest(tag: true)),
    ),
  ];
}

/// A menu head's change id (decision 16.35): max(jj's unique prefix, 8) characters, the prefix bold, one `Text.rich`.
class GraphMenuId extends StatelessWidget {
  /// The id of [changeId] with its unique [prefix] length.
  const GraphMenuId({required this.changeId, required this.prefix, super.key});

  /// The full change id.
  final String changeId;

  /// jj's shortest unique prefix length.
  final int prefix;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final int bold = prefix.clamp(0, changeId.length);
    final int shown = (bold > 8 ? bold : 8).clamp(0, changeId.length);
    final TextStyle style = ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textFaint);
    return Text.rich(
      TextSpan(
        style: style,
        children: <InlineSpan>[
          TextSpan(
            text: changeId.substring(0, bold),
            style: style.copyWith(
              fontWeight: FontWeight.w600,
              fontVariations: const <FontVariation>[FontVariation.weight(600)],
              color: colors.text,
            ),
          ),
          TextSpan(text: changeId.substring(bold, shown)),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// Shows a [ZsMenuAnchor] at a card's anchor box while [open] names a key: the shared part of the card menu and the
/// bookmark popover hosts. The box comes from [anchor] (global), a zero-size one opening at the pointer; the menu's own
/// close (outside press, Esc, a row) clears [open], and [open] turning null closes the menu.
// WHY: the open card and its box last as long as this host's element (a remount drops them and clears [open]), and the
// box is resolved against the element's own render box; no owner outside it lives exactly that long;
// no accepted reason, for Ralph.
// ignore: inject_lints/avoid_stateful_widget
class _MenuHost extends StatefulWidget {
  const _MenuHost({
    required this.open,
    required this.anchor,
    required this.model,
    required this.build,
    required this.identifier,
    required this.semanticLabel,
    this.subject,
    this.onOpened,
  });

  final ValueNotifier<String?> open;
  final Rect? Function() anchor;
  final GraphViewModel model;
  final List<ZsMenuEntry> Function(BuildContext context, GraphLayout layout, int node) build;
  final String? Function(BuildContext context, GraphLayout layout, int node)? subject;
  final String identifier;
  final String semanticLabel;
  final ValueChanged<String>? onOpened;

  @override
  State<_MenuHost> createState() => _MenuHostState();
}

class _MenuHostState extends State<_MenuHost> {
  late final _host = _MenuHostController(widget, context: context);

  @override
  void initState() {
    super.initState();
    _host.attach();
  }

  @override
  void didUpdateWidget(_MenuHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _host.follow(widget);
  }

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _host,
    builder: (context, _) {
      final String? key = _host.key;
      final Rect? box = _host.box;
      return Stack(
        children: <Widget>[
          if (key != null && box != null)
            Positioned.fromRect(
              rect: box,
              child: ListenableBuilder(
                listenable: widget.model,
                builder: (context, _) {
                  final GraphLayout? layout = widget.model.layout;
                  final int? node = layout?.indexOfKey(key);
                  if (node == null) {
                    // The change left the layout: nothing to act on.
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (widget.open.value == key) {
                        widget.open.value = null;
                      }
                    });
                  }
                  return ListenableBuilder(
                    listenable: widget.model.content,
                    builder: (context, _) => ZsMenuAnchor(
                      controller: _host.menu,
                      entries: node == null ? const <ZsMenuEntry>[] : widget.build(context, layout!, node),
                      subject: node == null ? null : widget.subject?.call(context, layout!, node),
                      headLeading: node == null
                          ? null
                          : GraphMenuId(
                              changeId: layout!.changeIdOf(node),
                              prefix: layout.changeIdPrefixLengthOf(node),
                            ),
                      semanticLabel: widget.semanticLabel,
                      identifier: widget.identifier,
                      // A long id or bookmark name ends in an ellipsis rather than pushing the label out.
                      cmdMaxWidth: _cmdMaxWidth,
                      maxWidth: _menuMaxWidth,
                      onClose: _host.closed,
                      builder: (context, controller) => const SizedBox.expand(),
                    ),
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

/// What a [_MenuHost] does beside showing the menu: it follows the host's `open`, resolves the anchor box against the
/// host's render box, opens the menu after the frame that placed it and clears `open` when the menu closes. It
/// notifies where the host used to rebuild.
class _MenuHostController extends ChangeNotifier {
  _MenuHostController(this.host, {required this.context});

  /// The host's element; its render box places the anchor.
  final BuildContext context;

  /// Opens and closes the menu.
  final menu = ZsMenuController();

  /// The host; the State swaps it when it gets another one.
  _MenuHost host;

  /// The open card's key, while the menu shows.
  String? key;

  /// The anchor box in the host's coordinates, while the menu shows.
  Rect? box;

  var _atPointer = false;

  // Stands in for the State's `mounted`: post-frame callbacks and the menu's close may come after the host left.
  var _disposed = false;

  /// Starts following `open`; a host remounted while a menu was open clears it after this frame.
  void attach() {
    host.open.addListener(_changed);
    if (host.open.value != null) {
      // Remounted (the layout went and came back) while a menu was open: its anchor is gone.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && key == null) {
          host.open.value = null;
        }
      });
    }
  }

  /// Follows [next]'s `open` instead, when the host gets another one.
  void follow(_MenuHost next) {
    final _MenuHost old = host;
    host = next;
    if (!identical(old.open, next.open)) {
      old.open.removeListener(_changed);
      next.open.addListener(_changed);
    }
  }

  /// The menu closed itself (outside press, Esc, a row): `open` clears.
  void closed() {
    if (host.open.value == key) {
      host.open.value = null;
    }
    if (!_disposed) {
      key = null;
      notifyListeners();
    }
  }

  void _changed() {
    final String? key = host.open.value;
    if (key == null) {
      if (menu.isOpen) {
        menu.close();
      } else if (this.key != null) {
        this.key = null;
        notifyListeners();
      }
      return;
    }
    final Rect? anchor = host.anchor();
    if (anchor == null) {
      // A key set without `openMenu` / `openBookmarks` (a test, the graph's own Esc state): nothing to show.
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      // Not laid out yet: try once more after this frame, so the controller never thinks a menu shows that does not.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_disposed || host.open.value != key) {
          return;
        }
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) {
          host.open.value = null;
        } else {
          _changed();
        }
      });
      return;
    }
    this.key = key;
    this.box = Rect.fromPoints(box.globalToLocal(anchor.topLeft), box.globalToLocal(anchor.bottomRight));
    _atPointer = anchor.isEmpty;
    notifyListeners();
    host.onOpened?.call(key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && host.open.value == key) {
        menu.open(position: _atPointer ? Offset.zero : null);
      }
    });
  }

  @override
  void dispose() {
    host.open.removeListener(_changed);
    _disposed = true;
    menu.dispose();
    super.dispose();
  }
}

/// Asks for a name or a pick for the change [key] (its [short] id shown) in a sheet.
typedef _Ask = void Function(String key, String short, GraphSheetRequest request);

/// The name sheet and the move picker in the root overlay, shared by the card menu and both popovers (Stories 10.15,
/// 10.45, 10.46): [builder] gets the `ask` that shows one; a confirmed action runs through [model]'s runner. The picker
/// reads the refs through [read].
// WHY: the shown sheet's request lasts as long as this host's element (its overlay portal is attached to it), and no
// owner outside it lives exactly that long; no accepted reason, for Ralph.
// ignore: inject_lints/avoid_stateful_widget
class _NameSheetHost extends StatefulWidget {
  const _NameSheetHost({required this.model, required this.builder, this.read});

  final GraphViewModel model;
  final Widget Function(BuildContext context, _Ask ask) builder;
  final Future<List<Bookmark>> Function()? read;

  @override
  State<_NameSheetHost> createState() => _NameSheetHostState();
}

class _NameSheetHostState extends State<_NameSheetHost> {
  late final _sheet = _SheetHostController(widget);

  @override
  void didUpdateWidget(_NameSheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sheet.host = widget;
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sheet,
    builder: (context, _) => OverlayPortal(
      controller: _sheet.portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context) {
        final _SheetAsk? ask = _sheet.ask;
        if (ask == null) {
          return const SizedBox.shrink();
        }
        final GraphViewModel model = widget.model;
        return Positioned.fill(
          child: switch (ask.request) {
            final GraphNameRequest request => GraphNameSheet(
              request: request,
              id: ask.short,
              closing: _sheet.closing,
              onClosed: _sheet.closed,
              onCancel: _sheet.close,
              onConfirm: ask.confirmName,
            ),
            GraphMoveRequest(:final bool tag) => GraphMoveSheet(
              tag: tag,
              targetKey: ask.key,
              short: ask.short,
              layout: model.layout,
              content: model.layout == null ? null : model.content,
              drops: model.drag.drops,
              read: widget.read,
              closing: _sheet.closing,
              onClosed: _sheet.closed,
              onCancel: _sheet.close,
              onConfirm: ask.confirmMove,
            ),
          },
        );
      },
      child: widget.builder(context, _sheet.askFor),
    ),
  );
}

/// The name sheet host's state: the sheet's request while it shows and whether it leaves. It notifies where the host
/// used to rebuild.
class _SheetHostController extends ChangeNotifier {
  _SheetHostController(this.host);

  /// The host; the State swaps it when it gets another one. A confirmed action runs through its model.
  _NameSheetHost host;

  /// Shows and hides the sheet in the root overlay.
  final portal = OverlayPortalController();

  /// The sheet's request and the change it acts on, while it shows.
  _SheetAsk? ask;

  /// Whether the sheet leaves.
  var closing = false;

  /// Shows the sheet for [request] on the change [key] (its [short] id shown).
  void askFor(String key, String short, GraphSheetRequest request) {
    ask = _SheetAsk(this, request: request, key: key, short: short);
    closing = false;
    notifyListeners();
    portal.show();
  }

  /// The sheet starts its exit.
  void close() {
    closing = true;
    notifyListeners();
  }

  /// The sheet's exit completed.
  void closed() {
    portal.hide();
    ask = null;
    notifyListeners();
  }
}

/// One shown sheet: its request, the change it acts on and its confirm, bound to this request rather than the one
/// showing when the confirm runs.
class _SheetAsk {
  _SheetAsk(this._host, {required this.request, required this.key, required this.short});

  final _SheetHostController _host;

  /// What the sheet asks for.
  final GraphSheetRequest request;

  /// The change it acts on.
  final String key;

  /// The change's short id.
  final String short;

  /// The name sheet confirmed [text]: its action runs, the sheet leaves.
  void confirmName(String text) {
    unawaited(_host.host.model.run((request as GraphNameRequest).action(text, key)));
    _host.close();
  }

  /// The move picker confirmed [action]: it runs, the sheet leaves.
  void confirmMove(GraphAction action) {
    unawaited(_host.host.model.run(action));
    _host.close();
  }
}

/// The card menu (Story 10.15): `GraphCardController.menuOpen` and its anchor as a [ZsMenuAnchor] with
/// [graphCardMenuEntries]; every row runs through [model]'s runner, Describe… and Squash into parent through
/// [inspector], Create bookmark here… and Create tag here… through the name sheet (Story 10.45).
class GraphCardMenuHost extends StatelessWidget {
  /// The menu of [cards]' open card in [model].
  const GraphCardMenuHost({required this.cards, required this.model, this.inspector, super.key});

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// The inspector Describe… opens; without it the row is disabled.
  final InspectorViewModel? inspector;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
    return _NameSheetHost(
      model: model,
      builder: (context, ask) => _MenuHost(
        open: cards.menuOpen,
        anchor: () => cards.menuAnchor,
        model: model,
        identifier: 'card-menu',
        semanticLabel: strings.cardActions,
        subject: (context, layout, node) => _cardMenuSubject(strings, model, layout, node),
        build: (context, layout, node) => graphCardMenuEntries(
          strings,
          layout,
          node,
          blocked: graphBlockedReason(strings, model),
          run: (action) => unawaited(model.run(action)),
          content: model.content,
          onDescribe: inspector?.describe,
          onSquash: inspector?.squash,
          onImmutableCommits: windows == null
              ? null
              : () => unawaited(windows.openSettings(target: SettingsTarget.immutableCommits)),
          ask: (request) => ask(layout.keyOf(node), graphShortId(layout, node), request),
        ),
      ),
    );
  }
}

/// The card menu's head for [node]: `root()` for the root, else its subject (or "no description"); null until its
/// content is read.
String? _cardMenuSubject(AppLocalizations strings, GraphViewModel model, GraphLayout layout, int node) {
  if (node == layout.rootIndex) {
    return 'root()'; // l10n-ignore: jj's text
  }
  final GraphCommitContent? content = model.content.of(layout, node) ?? layout.contentOf(node);
  return content == null
      ? null
      : content.subject.isEmpty
      ? strings.cardMenuNoDescription
      : content.subject;
}

/// The thin bookmark popover (Story 10.15): `GraphCardController.bookmarksOpen` as a menu in the same material, with
/// [graphBookmarkMenuEntries]; each opening reads [bookmarks] for Track / Untrack, and Create / Rename / Move ask for a
/// name in a [GraphNameSheet] in the root overlay. Delete goes to [deleteBookmark] with the read's rows (read first
/// when the read has not landed yet).
class GraphBookmarkMenuHost extends StatelessWidget {
  /// The popover of [cards]' open card in [model].
  const GraphBookmarkMenuHost({
    required this.cards,
    required this.model,
    this.bookmarks,
    this.deleteBookmark,
    super.key,
  });

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// `jj bookmark list --all-remotes`; without it remote rows stay "Reading bookmarks…".
  final Future<List<Bookmark>> Function()? bookmarks;

  /// The project's delete flow (Story 10.44) for a bookmark name and the `--all-remotes` rows; without it Delete runs
  /// `jj bookmark delete` at once.
  final GraphDeleteBookmark? deleteBookmark;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return _RefMenuHost(
      open: cards.bookmarksOpen,
      anchor: () => cards.bookmarksAnchor,
      model: model,
      identifier: 'bookmark-menu',
      semanticLabel: strings.bookmarkMenuLabel,
      kind: 'bookmarks', // l10n-ignore: log text
      read: bookmarks,
      delete: deleteBookmark,
      entries: (layout, node, state) => graphBookmarkMenuEntries(
        strings,
        layout,
        node,
        blocked: graphBlockedReason(strings, model),
        run: (action) => unawaited(model.run(action)),
        bookmarks: state.rows,
        readFailed: state.readFailed,
        drag: model.drag,
        ask: state.ask,
        delete: state.delete,
      ),
    );
  }
}

/// The tag popover (Story 10.45): `GraphCardController.tagsOpen` as a menu in the bookmark popover's material, with
/// [graphTagMenuEntries]; each opening reads [tags] for the rows' states and Track / Untrack, and Create / Move ask for
/// a name in a [GraphNameSheet]. Delete… goes to [deleteTag] with the read's rows (read first when the read has not
/// landed yet).
class GraphTagMenuHost extends StatelessWidget {
  /// The popover of [cards]' open card in [model].
  const GraphTagMenuHost({required this.cards, required this.model, this.tags, this.deleteTag, super.key});

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// `jj tag list --all-remotes` as bookmark-shaped rows; without it the rows stay "Reading tags…".
  final Future<List<Bookmark>> Function()? tags;

  /// The project's delete flow (Story 10.44) for a tag name and the `--all-remotes` rows; without it Delete… runs
  /// `jj tag delete` at once.
  final GraphDeleteBookmark? deleteTag;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return _RefMenuHost(
      open: cards.tagsOpen,
      anchor: () => cards.tagsAnchor,
      model: model,
      identifier: 'tag-menu',
      semanticLabel: strings.tagMenuLabel,
      kind: 'tags', // l10n-ignore: log text
      read: tags,
      delete: deleteTag,
      entries: (layout, node, state) => graphTagMenuEntries(
        strings,
        layout,
        node,
        blocked: graphBlockedReason(strings, model),
        run: (action) => unawaited(model.run(action)),
        tags: state.rows,
        readFailed: state.readFailed,
        ask: state.ask,
        delete: state.delete,
      ),
    );
  }
}

/// What a ref popover's rows get from its host: the read's `rows` (null until it lands), whether it failed, the name
/// sheet's `ask`, and the delete flow (null without one).
typedef _RefMenuState = ({
  List<Bookmark>? rows,
  bool readFailed,
  ValueChanged<GraphSheetRequest> ask,
  ValueChanged<String>? delete,
});

/// A ref popover (bookmarks, tags): [read] on each opening, Delete… through [delete] with the read's rows, the name
/// sheet for the rows that ask.
// WHY: the read's rows last as long as this popover's element (each opening reads them again), and no owner outside it
// lives exactly that long; no accepted reason, for Ralph.
// ignore: inject_lints/avoid_stateful_widget
class _RefMenuHost extends StatefulWidget {
  const _RefMenuHost({
    required this.open,
    required this.anchor,
    required this.model,
    required this.identifier,
    required this.semanticLabel,
    required this.kind,
    required this.read,
    required this.delete,
    required this.entries,
  });

  final ValueNotifier<String?> open;
  final Rect? Function() anchor;
  final GraphViewModel model;
  final String identifier;
  final String semanticLabel;
  final String kind;
  final Future<List<Bookmark>> Function()? read;
  final GraphDeleteBookmark? delete;
  final List<ZsMenuEntry> Function(GraphLayout layout, int node, _RefMenuState state) entries;

  @override
  State<_RefMenuHost> createState() => _RefMenuHostState();
}

class _RefMenuHostState extends State<_RefMenuHost> {
  late final _refs = _RefReadController(widget);

  @override
  void didUpdateWidget(_RefMenuHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refs.host = widget;
  }

  @override
  void dispose() {
    _refs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _refs,
    builder: (context, _) => _NameSheetHost(
      model: widget.model,
      read: widget.read,
      builder: (context, ask) => _MenuHost(
        open: widget.open,
        anchor: widget.anchor,
        model: widget.model,
        identifier: widget.identifier,
        semanticLabel: widget.semanticLabel,
        onOpened: _refs.opened,
        build: (context, layout, node) => widget.entries(layout, node, (
          rows: _refs.rows,
          readFailed: _refs.readFailed,
          ask: (request) => ask(layout.keyOf(node), graphShortId(layout, node), request),
          delete: widget.delete == null ? null : _refs.delete,
        )),
      ),
    ),
  );
}

/// A ref popover's read: the popover's `read` on each opening, its rows and whether it failed, and Delete… with the
/// read's rows. It notifies where the popover used to rebuild.
class _RefReadController extends ChangeNotifier {
  _RefReadController(this.host);

  /// The popover; the State swaps it when it gets another one.
  _RefMenuHost host;

  /// The read's rows, null until it lands.
  List<Bookmark>? rows;

  /// Whether the read failed.
  var readFailed = false;

  var _serial = 0;

  // Stands in for the State's `mounted`: a read may land after the popover left.
  var _disposed = false;

  /// The popover opened on a card: the refs are read again.
  void opened(String key) => unawaited(_load(key));

  /// Delete… on [name], with the read's rows (read first when the read has not landed yet).
  void delete(String name) => unawaited(_delete(name));

  Future<void> _load(String _) async {
    final int serial = ++_serial;
    rows = null;
    readFailed = false;
    notifyListeners();
    final Future<List<Bookmark>> Function()? read = host.read;
    if (read == null) {
      return;
    }
    try {
      final List<Bookmark> rows = await read();
      if (!_disposed && serial == _serial) {
        this.rows = rows;
        notifyListeners();
      }
    } on Object catch (error, stack) {
      final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
      _log.warning('${host.kind} read failed: $reason', error, stack);
      if (!_disposed && serial == _serial) {
        readFailed = true;
        notifyListeners();
      }
    }
  }

  Future<void> _delete(String name) async {
    final GraphDeleteBookmark? delete = host.delete;
    if (delete == null) {
      return;
    }
    List<Bookmark>? rows = this.rows;
    if (rows == null) {
      try {
        rows = await host.read?.call();
      } on Object catch (error, stack) {
        final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
        _log.warning('${host.kind} read for delete failed: $reason', error, stack);
        // Delete then shows disabled with the failure instead of doing nothing.
        if (!_disposed) {
          readFailed = true;
          notifyListeners();
        }
        return;
      }
      if (_disposed) {
        return;
      }
    }
    delete(name, rows ?? const <Bookmark>[]);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The name sheet (Story 10.15): a [ZsSheet] with the [request]'s title, one mono field focused at open, the live jj
/// command on [id] in a mono line, Cancel and the gold confirm (disabled while the field is empty); ↩ confirms, Esc
/// cancels. A ref name (Story 10.46) has git's refused characters replaced by `_` with a note, and a broken whole-name
/// rule as the field's error, which disables the confirm and ↩.
// WHY: Flutter needs a State for the field's text controller and FocusNode.
// ignore: inject_lints/avoid_stateful_widget
class GraphNameSheet extends StatefulWidget {
  /// The sheet of [request].
  const GraphNameSheet({
    required this.request,
    required this.id,
    required this.onConfirm,
    required this.onCancel,
    this.initialText = '',
    this.closing = false,
    this.onClosed,
    super.key,
  });

  /// What the sheet asks for.
  final GraphNameRequest request;

  /// The field's text at open, as if typed (the catalogue's states).
  final String initialText;

  /// The change id the shown command names (the short id).
  final String id;

  /// Runs with the typed text.
  final ValueChanged<String> onConfirm;

  /// Runs on Cancel and Esc.
  final VoidCallback onCancel;

  /// Whether the sheet leaves.
  final bool closing;

  /// Runs once the exit completes.
  final VoidCallback? onClosed;

  @override
  State<GraphNameSheet> createState() => _GraphNameSheetState();
}

class _GraphNameSheetState extends State<GraphNameSheet> {
  late final _sheet = _NameSheetController(widget, context: context);

  @override
  void didUpdateWidget(GraphNameSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sheet.sheet = widget;
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sheet,
    builder: (context, _) {
      final AppLocalizations strings = context.l10n;
      final ZsColors colors = ZsColors.of(context);
      final String text = _sheet.text.text.trim();
      final String? error = _sheet.error(strings, text);
      final String title = widget.request.title;
      return ZsSheet(
        semanticLabel: title,
        onCancel: widget.onCancel,
        closing: widget.closing,
        onClosed: widget.onClosed,
        initialFocus: _sheet.focus,
        width: 420,
        child: Semantics(
          identifier: 'name-sheet',
          child: Padding(
            // ConfirmDialog's padding and rhythm (DS components/controls/controls.css:127).
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: <Widget>[
                Text(
                  title,
                  style: ZsType.control.copyWith(
                    fontSize: ZsType.fsLg,
                    fontWeight: FontWeight.w600,
                    fontVariations: const <FontVariation>[FontVariation.weight(600)],
                    color: colors.text,
                  ),
                ),
                ZsTextField(
                  controller: _sheet.text,
                  focusNode: _sheet.focus,
                  mono: true,
                  label: widget.request.label,
                  identifier: 'name-sheet-field',
                  error: error,
                  inputFormatters: widget.request.refName ? <TextInputFormatter>[_sheet.clean] : null,
                  onChanged: _sheet.changed,
                  onSubmitted: _sheet.submitted,
                ),
                if (_sheet.replaced && error == null)
                  Text(
                    strings.nameSheetReplaced,
                    key: const ValueKey<String>('name-sheet-replaced'),
                    style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
                  ),
                Text(
                  text.isEmpty ? ' ' : widget.request.action(text, widget.id).command,
                  key: const ValueKey<String>('name-sheet-command'),
                  style: ZsType.id.copyWith(color: colors.textMuted),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: <Widget>[
                      ZsButton(
                        label: strings.nameSheetCancel,
                        size: ZsButtonSize.md,
                        identifier: 'name-sheet-cancel',
                        onPressed: widget.onCancel,
                      ),
                      ZsButton(
                        label: widget.request.confirm,
                        size: ZsButtonSize.md,
                        variant: ZsButtonVariant.primary,
                        identifier: 'name-sheet-confirm',
                        onPressed: text.isEmpty || error != null ? null : _sheet.confirm,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// What the name sheet does beside showing itself: the field's text and focus, the ref-name cleaning, whether
/// characters were replaced, the error and the confirm. It notifies where the sheet used to rebuild.
class _NameSheetController extends ChangeNotifier {
  _NameSheetController(this.sheet, {required this.context})
    : text = ZsTextEditingController(
        text: sheet.request.refName ? graphCleanRefName(sheet.initialText) : sheet.initialText,
      );

  /// The sheet's element; the strings of the confirm's error check are looked up from it.
  final BuildContext context;

  /// The field's text.
  final ZsTextEditingController text;

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'name sheet');

  /// The sheet; the State swaps it when it gets another one.
  GraphNameSheet sheet;

  /// Whether characters were replaced since the field was last empty (Story 10.46).
  late var replaced = text.text != sheet.initialText;

  /// Typing and paste take the same path: every edit is cleaned before it lands.
  late final clean = TextInputFormatter.withFunction(_clean);

  /// The broken whole-name rule of [text], for a ref name.
  String? error(AppLocalizations strings, String text) =>
      sheet.request.refName ? graphRefNameError(strings, text) : null;

  /// The field changed to [value]; an empty field forgets the replacement note.
  void changed(String value) {
    if (value.isEmpty) {
      replaced = false;
    }
    notifyListeners();
  }

  /// ↩ in the field confirms.
  void submitted(String _) => confirm();

  /// Confirms the trimmed text unless it is empty, broken or the sheet leaves.
  void confirm() {
    final String text = this.text.text.trim();
    if (text.isNotEmpty && !sheet.closing && error(context.l10n, text) == null) {
      sheet.onConfirm(text);
    }
  }

  TextEditingValue _clean(TextEditingValue oldValue, TextEditingValue newValue) {
    final String cleaned = graphCleanRefName(newValue.text);
    if (cleaned == newValue.text) {
      return newValue;
    }
    // Through a notify: a replacement that leaves the text as it was (a space over a selected `_`) fires no onChanged.
    if (!replaced) {
      replaced = true;
      notifyListeners();
    }
    return newValue.copyWith(text: cleaned);
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }
}
