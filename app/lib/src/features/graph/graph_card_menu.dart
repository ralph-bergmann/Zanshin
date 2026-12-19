// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../window/app_window_actions.dart';
import 'graph_actions.dart';
import 'graph_card.dart';
import 'graph_change_id.dart';
import 'graph_content.dart';
import 'graph_drag.dart';
import 'graph_inspector.dart';
import 'graph_layout.dart';
import 'graph_move_sheet.dart';
import 'graph_name_sheet.dart';
import 'graph_popover_warning.dart';
import 'graph_ref_popover.dart';
import 'graph_view_model.dart';
import 'hatch_swatch.dart';
import 'immutable_reasons.dart';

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

/// The menus over the graph for [cards]' open card in [model]: the card menu, then the bookmark popover, then the tag
/// popover, painted and hit-tested in that order. Each gets the whole box, as when the graph's stack held them.
class GraphCardMenu extends StatelessWidget {
  /// The menus of [cards]' open card in [model].
  const GraphCardMenu({
    required this.cards,
    required this.model,
    this.inspector,
    this.bookmarks,
    this.deleteBookmark,
    this.tags,
    this.deleteTag,
    this.tagUnsigned,
    super.key,
  });

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// The inspector the card menu's Describe… opens; without it the row is disabled.
  final InspectorViewModel? inspector;

  /// `jj bookmark list --all-remotes` for the bookmark popover.
  final GraphRefsRead? bookmarks;

  /// The project's delete flow for a bookmark.
  final GraphDeleteBookmark? deleteBookmark;

  /// `jj tag list --all-remotes` for the tag popover, as bookmark-shaped rows.
  final GraphRefsRead? tags;

  /// The project's delete flow for a tag.
  final GraphDeleteBookmark? deleteTag;

  /// The unsigned commits a tag would make immutable, for the tag sheets' notice (Story 11.30).
  final GraphTagUnsigned? tagUnsigned;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      _CardMenuHost(cards: cards, model: model, inspector: inspector, tagUnsigned: tagUnsigned),
      _BookmarkMenuHost(cards: cards, model: model, bookmarks: bookmarks, deleteBookmark: deleteBookmark),
      _TagMenuHost(cards: cards, model: model, tags: tags, deleteTag: deleteTag, tagUnsigned: tagUnsigned),
    ],
  );
}

/// Delete of the bookmark `name` through the project's delete flow (Story 10.44), given jj's `--all-remotes` [rows].
typedef GraphDeleteBookmark = void Function(String name, List<Bookmark> rows);

/// Reads the repository's bookmarks or tags, the rows a ref submenu and the move sheet list.
typedef GraphRefsRead = AsyncValueGetter<List<Bookmark>>;

/// The unsigned commits setting tag `name` on the change `revision` would make immutable, so `git.sign-on-push` would
/// skip them (Story 11.30): `RepoHandle.tagUnsigned`.
typedef GraphTagUnsigned = Future<List<UnsignedCommit>> Function(String name, String revision);

/// A sheet a menu row asks for (Story 10.46): the name sheet or the move picker.
@immutable
sealed class GraphSheetRequest {
  const GraphSheetRequest();
}

/// The action for the typed [text] on the change [id].
typedef GraphTextAction = GraphAction Function(String text, String id);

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
    this.tag = false,
    this.initialText = '',
    this.proposed = false,
    this.moves,
  });

  /// The sheet's title.
  final String title;

  /// The field's accessible name.
  final String label;

  /// The confirm button's verb.
  final String confirm;

  /// The action for the typed text on the change `id`.
  final GraphTextAction action;

  /// Whether the field takes a ref name (false: a revision, typed as is).
  final bool refName;

  /// Whether the typed name is a tag's (Story 11.30): the sheet then warns about the commits it leaves unsigned.
  final bool tag;

  /// The text the field starts on, fully selected (Story 10.51: Rename… starts on the old name).
  final String initialText;

  /// Whether [initialText] is a proposal the user may confirm as it stands; false: it is the old name, which the
  /// sheet refuses to confirm unchanged.
  final bool proposed;

  /// The bookmark that the confirm moves to the typed revision, if it moves one: the popover then warns of the commits
  /// it leaves behind.
  final String? moves;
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

/// The backend's answer for one bookmark move: its `direction`, or the `refusal` in words when jj would refuse.
typedef GraphMoveCheck = ({GraphMoveDirection direction, String? refusal});

/// The direction that a move with this [check] is warned of, backwards or sideways; null for a forward move, for one jj
/// refuses and for an unknown answer.
GraphMoveDirection? graphWarnedDirection(GraphMoveCheck? check) =>
    check == null || check.refusal != null || check.direction == GraphMoveDirection.forward ? null : check.direction;

/// Whether `jj bookmark move [name] --to [to]` from [from] (the bookmark's change now) would run, and which way it
/// goes ([_previewMove]). Null when the preview fails.
Future<GraphMoveCheck?> graphBookmarkMoveCheck(
  GraphDrops drops,
  GraphLayout? layout, {
  required String name,
  required String from,
  required String to,
}) async {
  try {
    return await _previewMove(drops, layout, name: name, from: from, to: to);
  } on Object catch (error, stack) {
    final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
    _log.warning('bookmark move preview failed: $reason', error, stack);
    return null;
  }
}

/// What `jj bookmark move [name] --to [revision]` leaves behind, for a [revision] as the user typed it: null when the
/// popover has nothing to warn of (a forward move, no move, a text that names no single commit), else whether a push
/// takes the commits off the bookmark on the remote too ([graphPushLeavesBehind]). A check that fails throws, so it
/// does not count as an answer.
Future<bool?> graphTypedMoveLeavesBehind(GraphDrops drops, {required String name, required String revision}) async {
  final String? to = await drops.commitOf(revision);
  if (to == null) {
    return null;
  }
  final GraphMoveCheck? check = await _previewMove(drops, null, name: name, from: null, to: to);
  return graphWarnedDirection(check) == null ? null : graphPushLeavesBehind(drops, name, to: to);
}

/// [GraphDrops.pushLeavesBehind] for a warning that shows either way: a question that fails is logged and answers
/// false.
Future<bool> graphPushLeavesBehind(GraphDrops drops, String name, {required String to}) async {
  try {
    return await drops.pushLeavesBehind(name, to: to);
  } on Object catch (error, stack) {
    final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
    _log.warning('asking what a push leaves behind failed: $reason', error, stack);
    return false;
  }
}

/// The action on the change [id].
typedef GraphActionFor = GraphAction Function(String id);

/// The card menu's rows for [node] (Story 10.15), a pure function of the layout: on a mutable change New change on
/// top, Insert after, Insert before · Edit, Describe…, Squash into parent, Absorb into ancestors, Copy › · Revert,
/// Abandon; on an immutable
/// one New change on top, Insert after (not when a child is immutable), Revert · the "Immutable" note (with
/// [immutableReason] once known), Immutable commits… (Settings' page, [onImmutableCommits]; disabled without it); on the
/// root New change on top. Every non-root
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
  String? immutableReason,
  ValueChanged<GraphSheetRequest>? ask,
}) {
  final menu = _CardMenu(strings, layout, node, blocked: blocked, run: run, content: content);
  final GraphCardData data = menu.data;
  final ZsMenuItem newOnTop = menu.newOnTop();
  if (data.isRoot) {
    return <ZsMenuEntry>[newOnTop];
  }
  final List<ZsMenuEntry> createGroup = menu.createGroup(ask);
  final ZsMenuItem insertAfter = menu.insertAfter();
  final ZsMenuItem revert = menu.revert();
  if (data.immutable) {
    return <ZsMenuEntry>[
      newOnTop,
      if (!_childImmutable(layout, node)) insertAfter,
      revert,
      ...menu.immutableGroup(onImmutableCommits, immutableReason),
      ...createGroup,
    ];
  }
  return <ZsMenuEntry>[
    newOnTop,
    insertAfter,
    menu.insertBefore(),
    const ZsMenuSeparator(),
    ...menu.changeGroup(onDescribe: onDescribe, onSquash: onSquash),
    const ZsMenuSeparator(),
    revert,
    menu.abandon(),
    ...createGroup,
  ];
}

/// The thin bookmark popover's rows for [node]: per local bookmark a submenu Rename…, Move to…,
/// Delete; per remote bookmark (not `git`) a submenu with Track or Untrack as [bookmarks] (jj's live `bookmark list
/// --all-remotes`) says, disabled "Reading bookmarks…" while it is null (or with the failure when [readFailed]);
/// then Create bookmark here…, which [ask]s for a name, and Move existing here…, which asks for the move picker (Story
/// 10.46). While [blocked] names a reason every
/// row is disabled with it. With [delete] Delete hands the name to the shared delete flow, disabled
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
  final menu = _BookmarkMenu(
    strings,
    blocked: blocked,
    run: run,
    bookmarks: bookmarks,
    ask: ask,
    readFailed: readFailed,
    drag: drag,
    delete: delete,
  );
  final List<ZsMenuEntry> rows = menu.refRows(refs);
  return <ZsMenuEntry>[
    ...rows,
    if (rows.isNotEmpty) const ZsMenuSeparator(),
    menu.item(
      strings.bookmarkMenuCreate,
      identifier: 'bookmark-menu-create',
      onSelected: () => ask(_createBookmarkRequest(strings)),
    ),
    menu.item(
      strings.bookmarkMenuMoveHere,
      identifier: 'bookmark-menu-move-here',
      onSelected: () => ask(const GraphMoveRequest(tag: false)),
    ),
  ];
}

/// The tag popover's rows for [node], the bookmark popover's pattern: per local tag a mono row with its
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
  final menu = _TagMenu(
    strings,
    blocked: blocked,
    run: run,
    tags: tags,
    readFailed: readFailed,
    delete: delete,
    unread: unread,
  );
  final List<ZsMenuEntry> rows = menu.refRows(layout.tagsOf(node));
  return <ZsMenuEntry>[
    ...rows,
    if (rows.isNotEmpty) const ZsMenuSeparator(),
    menu.item(
      strings.cardMenuCreateTag,
      identifier: 'tag-menu-create',
      onSelected: () => ask(_createTagRequest(strings)),
    ),
    menu.item(
      strings.tagMenuMoveHere,
      identifier: 'tag-menu-move-here',
      onSelected: () => ask(const GraphMoveRequest(tag: true)),
    ),
  ];
}

/// One `dropActions` preview of moving the bookmark [name] to [to]: a move that is not a fast-forward goes backwards
/// when [to] is an ancestor of [from] in [layout], sideways when both are in it and it is not, else backwards. [from]
/// only tells these two apart, so a caller that does not name the direction leaves it and [layout] out.
Future<GraphMoveCheck?> _previewMove(
  GraphDrops drops,
  GraphLayout? layout, {
  required String name,
  required String? from,
  required String to,
}) async {
  final DropActions actions = await drops.dropActions(BookmarkDropSource(name), <DropLocation>[
    DropLocation(onto: <String>[to]),
  ]);
  for (final DropAction action in actions.actions) {
    if (action.verb != DropVerb.bookmarkMove) {
      continue;
    }
    return _moveCheckOf(action.outcome, layout, from: from, to: to);
  }
  return null;
}

/// The check of a bookmark move from [from] to [to] by the preview's [outcome]; see [_previewMove].
GraphMoveCheck _moveCheckOf(ActionOutcome outcome, GraphLayout? layout, {required String? from, required String to}) {
  if (outcome.status == ActionStatus.refused) {
    return (direction: GraphMoveDirection.forward, refusal: outcome.refusal?.words);
  }
  if (!outcome.movesBackwards) {
    return (direction: GraphMoveDirection.forward, refusal: null);
  }
  final int? fromNode = from == null ? null : layout?.indexOfKey(from);
  final int? toNode = layout?.indexOfKey(to);
  final GraphMoveDirection direction = layout == null || fromNode == null || toNode == null
      ? GraphMoveDirection.backwards
      : _isAncestor(layout, toNode, of: fromNode)
      ? GraphMoveDirection.backwards
      : GraphMoveDirection.sideways;
  return (direction: direction, refusal: null);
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

/// The name sheet's request for "Create bookmark here…" (the bookmark popover and the card menu):
/// `jj bookmark create <name> -r <id>`.
GraphNameRequest _createBookmarkRequest(AppLocalizations strings) => GraphNameRequest(
  title: strings.nameSheetCreateTitle,
  label: strings.nameSheetNameLabel,
  confirm: strings.nameSheetCreate,
  action: (text, id) => GraphBookmarkCreate(<String>[text], revision: id),
);

/// The name sheet's request for "Create tag here…": `jj tag set <name> -r <id>`.
GraphNameRequest _createTagRequest(AppLocalizations strings) => GraphNameRequest(
  title: strings.nameSheetCreateTagTitle,
  label: strings.nameSheetTagNameLabel,
  confirm: strings.nameSheetCreate,
  action: (text, id) => GraphTagSet(<String>[text], revision: id),
  tag: true,
);

/// What the card menu's rows of [node] share: its card data and short id, the reason every jj row is off ([blocked])
/// and the runner ([run]); one method per group of rows.
class _CardMenu {
  _CardMenu(this.strings, this.layout, this.node, {required this.blocked, required this.run, GraphContent? content})
    : data = GraphCardData.of(layout, node, content: content),
      short = graphShortId(layout, node);

  final AppLocalizations strings;
  final GraphLayout layout;
  final int node;
  final String? blocked;
  final ValueChanged<GraphAction> run;
  final GraphCardData data;
  final String short;

  String get key => data.key;

  /// A jj row: its command shows [action] on the short id; it runs the action on the node key, or hands the key to
  /// [select].
  ZsMenuItem verb(
    String label,
    String icon,
    GraphActionFor action, {
    required String identifier,
    String? reason,
    bool danger = false,
    ValueChanged<String>? select,
  }) {
    final String? why = blocked ?? reason;
    final String id = graphRunKey(layout, key);
    return ZsMenuItem(
      label: label,
      icon: icon,
      cmd: action(id == key ? short : id).command,
      danger: danger,
      enabled: why == null,
      tooltip: why,
      identifier: identifier,
      onSelected: select == null ? () => run(action(id)) : () => select(key),
    );
  }

  /// New change on top.
  ZsMenuItem newOnTop() => verb(
    strings.cardMenuNewOnTop,
    ZI.newOnTop,
    (id) => GraphNew(parents: <String>[id]),
    identifier: 'card-menu-new',
  );

  /// Insert after.
  ZsMenuItem insertAfter() => verb(
    strings.cardMenuInsertAfter,
    ZI.insertAfter,
    (id) => GraphNew(insertAfter: <String>[id]),
    identifier: 'card-menu-insert-after',
  );

  /// Insert before.
  ZsMenuItem insertBefore() => verb(
    strings.cardMenuInsertBefore,
    ZI.insertBefore,
    (id) => GraphNew(insertBefore: <String>[id]),
    identifier: 'card-menu-insert-before',
  );

  /// Abandon, in the danger colour.
  ZsMenuItem abandon() => verb(
    strings.cardMenuAbandon,
    ZI.abandon,
    (id) => GraphAbandon(<String>[id]),
    identifier: 'card-menu-abandon',
    danger: true,
  );

  /// Create bookmark here… and Create tag here…, which [ask] for a name.
  List<ZsMenuEntry> createGroup(ValueChanged<GraphSheetRequest>? ask) {
    // No command column: the name sheet shows the live command once a name is typed.
    ZsMenuItem create(String label, String icon, String identifier, GraphNameRequest request) => ZsMenuItem(
      label: label,
      icon: icon,
      enabled: blocked == null && ask != null,
      tooltip: blocked,
      identifier: identifier,
      onSelected: ask == null ? null : () => ask(request),
    );
    return <ZsMenuEntry>[
      const ZsMenuSeparator(),
      create(strings.cardMenuCreateBookmark, ZI.bookmark, 'card-menu-create-bookmark', _createBookmarkRequest(strings)),
      create(strings.cardMenuCreateTag, ZI.tag, 'card-menu-create-tag', _createTagRequest(strings)),
    ];
  }

  /// Revert, off on the working copy, on a change that is not its ancestor, and on an empty one.
  ZsMenuItem revert() {
    final int? at = layout.workingCopyIndex;
    return verb(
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
  }

  /// An immutable change's "Immutable" note, naming [reason] when known, and Immutable commits…, which opens
  /// [onImmutableCommits].
  List<ZsMenuEntry> immutableGroup(VoidCallback? onImmutableCommits, String? reason) => <ZsMenuEntry>[
    const ZsMenuSeparator(),
    ZsMenuNote(
      reason == null ? strings.cardMenuImmutable : strings.cardMenuImmutableReason(reason),
      leading: const HatchSwatch(),
    ),
    ZsMenuItem(
      label: strings.cardMenuImmutableCommits,
      icon: ZI.settings,
      enabled: onImmutableCommits != null,
      identifier: 'card-menu-immutable-commits',
      onSelected: onImmutableCommits,
    ),
  ];

  /// A mutable change's Edit, Describe… ([onDescribe]), Squash into parent ([onSquash]), Absorb into ancestors and
  /// Copy ›.
  List<ZsMenuEntry> changeGroup({
    required ValueChanged<String>? onDescribe,
    required ValueChanged<String>? onSquash,
  }) => <ZsMenuEntry>[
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
    copyMenu(),
  ];

  /// Copy › with the change id and the description (off until the content loaded).
  ZsMenuItem copyMenu() {
    final GraphCommitContent? loaded = data.content;
    return ZsMenuItem(
      label: strings.cardMenuCopy,
      icon: ZI.copy,
      // Read-only: it runs no jj, so a busy or stale graph leaves it on.
      identifier: 'card-menu-copy',
      submenu: <ZsMenuEntry>[
        ZsMenuItem(
          label: strings.cardMenuCopyChangeId,
          identifier: 'card-menu-copy-change-id',
          onSelected: () => _copy(data.id.full),
        ),
        ZsMenuItem(
          label: strings.cardMenuCopyDescription,
          enabled: loaded != null,
          identifier: 'card-menu-copy-description',
          onSelected: loaded == null ? null : () => _copy(loaded.description),
        ),
      ],
    );
  }
}

/// Puts [text] on the clipboard.
void _copy(String text) => unawaited(Clipboard.setData(ClipboardData(text: text)));

/// What the bookmark popover's rows share: the reason every row is off ([blocked]), the runner ([run]), jj's live
/// [bookmarks] read, the name sheet ([ask]), the drag and the delete flow; one method per kind of row.
class _BookmarkMenu {
  _BookmarkMenu(
    this.strings, {
    required this.blocked,
    required this.run,
    required this.bookmarks,
    required this.ask,
    required this.readFailed,
    required this.drag,
    required this.delete,
  });

  final AppLocalizations strings;
  final String? blocked;
  final ValueChanged<GraphAction> run;
  final List<Bookmark>? bookmarks;
  final ValueChanged<GraphSheetRequest> ask;
  final bool readFailed;
  final GraphDrag? drag;
  final ValueChanged<String>? delete;

  /// A row, off with [reason] (or [blocked]); it runs [action] or calls [onSelected].
  ZsMenuItem item(
    String label, {
    required String identifier,
    GraphAction? action,
    VoidCallback? onSelected,
    String? reason,
    bool mono = false,
    bool danger = false,
    List<ZsMenuEntry>? submenu,
    ZsMenuRowWrap? wrap,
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

  /// Whether the read tracks the remote bookmark [name]@[remote]; null when it does not know it.
  bool? tracked(String name, String remote) {
    for (final Bookmark bookmark in bookmarks ?? const <Bookmark>[]) {
      if (bookmark.kind case RemoteBookmark(:final String remoteName, :final bool tracked)
          when bookmark.name == name && remoteName == remote) {
        return tracked;
      }
    }
    return null;
  }

  /// One row per ref of [refs]: a local bookmark, or a remote one (not `git`) the read still knows.
  List<ZsMenuEntry> refRows(List<GraphRef> refs) {
    final rows = <ZsMenuEntry>[];
    for (final ref in refs) {
      final String name = ref.name;
      final String? remote = ref.remote;
      if (remote == null) {
        rows.add(localRow(name));
        continue;
      }
      if (remote == _gitRemote) {
        continue;
      }
      final ZsMenuItem? row = remoteRow(name, remote);
      if (row != null) {
        rows.add(row);
      }
    }
    return rows;
  }

  /// The local bookmark [name]: it drags, its submenu holds Rename…, Move to… and Delete.
  ZsMenuItem localRow(String name) => item(
    name,
    mono: true,
    identifier: 'bookmark-menu-$name',
    // The row drags the bookmark onto another change.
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
            initialText: name,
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
            moves: name,
          ),
        ),
      ),
      deleteRow(name),
    ],
  );

  /// Delete of the local bookmark [name]: through the shared delete flow ([delete]), else `jj bookmark delete`.
  ZsMenuItem deleteRow(String name) {
    final ValueChanged<String>? delete = this.delete;
    if (delete == null) {
      return item(
        strings.bookmarkMenuDelete,
        identifier: 'bookmark-menu-delete',
        action: GraphBookmarkDelete(<String>[name]),
        danger: true,
      );
    }
    // The shared delete flow decides by the read's tracked remotes, so a failed read disables it.
    return ZsMenuItem(
      label: strings.refsDelete,
      cmd: GraphBookmarkDelete(<String>[name]).command,
      danger: true,
      enabled: (blocked ?? (readFailed ? strings.bookmarkMenuReadFailed : null)) == null,
      tooltip: blocked ?? (readFailed ? strings.bookmarkMenuReadFailed : null),
      identifier: 'bookmark-menu-delete',
      onSelected: () => delete(name),
    );
  }

  /// The remote bookmark [name]@[remote] with Track or Untrack, off while the read is out; null when the read no
  /// longer knows it.
  ZsMenuItem? remoteRow(String name, String remote) {
    final bool? isTracked = bookmarks == null ? null : tracked(name, remote);
    if (bookmarks != null && isTracked == null) {
      // The read no longer knows it: nothing to track.
      return null;
    }
    final String display = shownRefName(name, remote);
    return item(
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
    );
  }
}

/// What the tag popover's rows share: the reason every row is off ([blocked]), the runner ([run]), jj's live [tags]
/// read and why it is not there yet ([unread]), and the delete flow; one method per kind of row.
class _TagMenu {
  _TagMenu(
    this.strings, {
    required this.blocked,
    required this.run,
    required this.tags,
    required this.readFailed,
    required this.delete,
    required this.unread,
  });

  final AppLocalizations strings;
  final String? blocked;
  final ValueChanged<GraphAction> run;
  final List<Bookmark>? tags;
  final bool readFailed;
  final ValueChanged<String>? delete;
  final String? unread;

  /// A row, off with [reason] (or [blocked]), its [state] in the shortcut column; it runs [action] or calls
  /// [onSelected].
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
      cmd: cmd ?? action?.command,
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

  /// The read's row of the remote tag [name]@[remote]; null when it does not know it.
  Bookmark? remoteRow(String name, String remote) {
    for (final Bookmark row in tags ?? const <Bookmark>[]) {
      if (row.kind case RemoteBookmark(:final String remoteName) when row.name == name && remoteName == remote) {
        return row;
      }
    }
    return null;
  }

  /// The local tag [name]'s state: the remotes it is on, "local only", or why the read is not there.
  String stateOf(String name) {
    final remotes = <String>[
      for (final Bookmark row in tags ?? const <Bookmark>[])
        if (row.kind case RemoteBookmark(:final String remoteName)
            when row.name == name && remoteName != _gitRemote && row.target != null)
          remoteName,
    ];
    return unread ?? (remotes.isEmpty ? strings.tagMenuLocalOnly : strings.tagMenuOnRemotes(remotes.join(', ')));
  }

  /// One row per ref of [refs]: a local tag, or a remote one (not `git`) the read still knows.
  List<ZsMenuEntry> refRows(List<GraphRef> refs) {
    final rows = <ZsMenuEntry>[];
    for (final ref in refs) {
      final String name = ref.name;
      final String? remote = ref.remote;
      if (remote == null) {
        rows.add(localItem(name));
        continue;
      }
      if (remote == _gitRemote) {
        continue;
      }
      final ZsMenuItem? row = remoteItem(name, remote);
      if (row != null) {
        rows.add(row);
      }
    }
    return rows;
  }

  /// The local tag [name] with its state and a submenu Delete….
  ZsMenuItem localItem(String name) {
    final ValueChanged<String>? delete = this.delete;
    final GraphAction deleteAction = GraphTagDelete(<String>[name]);
    return item(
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
    );
  }

  /// The remote tag [name]@[remote] with Track or Untrack, off while the read is out; null when the read no longer
  /// knows it.
  ZsMenuItem? remoteItem(String name, String remote) {
    final Bookmark? row = remoteRow(name, remote);
    if (tags != null && row == null) {
      // The read no longer knows it: nothing to track.
      return null;
    }
    final String display = shownRefName(name, remote);
    final bool tracked = switch (row?.kind) {
      RemoteBookmark(:final bool tracked) => tracked,
      _ => false,
    };
    return item(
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
    );
  }
}

/// Builds the menu entries of [node] in [layout]; `immutableReason` is why an immutable [node] is immutable, null while
/// unknown.
typedef _MenuEntries = List<ZsMenuEntry> Function(
  BuildContext context,
  GraphLayout layout,
  int node,
  String? immutableReason,
);

/// The menu's subject line for [node] in [layout]; null shows none.
typedef _MenuSubject = String? Function(BuildContext context, GraphLayout layout, int node);

/// Shows a [ZsMenuAnchor] at a card's anchor box while [popover] shows a card: the shared part of the card menu and the
/// bookmark popover hosts. The box sits in the host's [stack], whose render box the host resolves the anchor against;
/// a zero-size box opens at the pointer. The menu's own close (outside press, Esc, a row) clears [open].
class _MenuHost extends StatelessWidget {
  const _MenuHost({
    required this.popover,
    required this.stack,
    required this.open,
    required this.model,
    required this.entries,
    required this.identifier,
    required this.semanticLabel,
    this.subject,
  });

  final _PopoverController popover;
  final GlobalKey stack;
  final ValueNotifier<String?> open;
  final GraphViewModel model;
  final _MenuEntries entries;
  final _MenuSubject? subject;
  final String identifier;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: popover,
    builder: (context, _) {
      final String? key = popover.key;
      final Rect? box = popover.box;
      return Stack(
        key: stack,
        children: <Widget>[
          if (key != null && box != null)
            Positioned.fromRect(
              rect: box,
              child: _OpenMenu(host: this, cardKey: key),
            ),
        ],
      );
    },
  );
}

/// [host]'s menu for the card [cardKey], following the graph's layout and content.
class _OpenMenu extends StatelessWidget {
  const _OpenMenu({required this.host, required this.cardKey});

  final _MenuHost host;
  final String cardKey;

  @override
  Widget build(BuildContext context) {
    final GraphViewModel model = host.model;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final GraphLayout? layout = model.layout;
        final int? node = layout?.indexOfKey(cardKey);
        if (node == null) {
          // The change left the layout: nothing to act on.
          WidgetsBinding.instance.addPostFrameCallback((_) => _clearOpen(host.open, cardKey));
        }
        return ListenableBuilder(
          listenable: model.content,
          builder: (context, _) => _MenuAnchor(host: host, layout: layout, node: node),
        );
      },
    );
  }
}

/// [host]'s [ZsMenuAnchor] for [node] in [layout]; empty when the change left the layout ([node] null).
class _MenuAnchor extends StatelessWidget {
  const _MenuAnchor({required this.host, required this.layout, required this.node});

  final _MenuHost host;
  final GraphLayout? layout;
  final int? node;

  @override
  Widget build(BuildContext context) {
    final GraphLayout? layout = this.layout;
    final int? node = this.node;
    final _PopoverController popover = host.popover;
    // Always a FutureBuilder, so the anchor keeps its place in the tree when the change turns immutable while open.
    return FutureBuilder<String?>(
      future: switch ((ImmutableReasonScope.maybeOf(context), layout?.operationId, node)) {
        (final ImmutableReasons reasons, final String operation, final int node)
            when node != layout!.rootIndex && layout.isImmutable(node) =>
          reasons.reasonOf(operation, layout.commitIdOf(node)),
        _ => null,
      },
      builder: (context, reason) => ZsMenuAnchor(
        controller: popover.menu,
        entries: node == null
            ? const <ZsMenuEntry>[]
            // While a new future waits, the snapshot still holds the previous card's or operation's reason.
            : host.entries(context, layout!, node, reason.connectionState == ConnectionState.done ? reason.data : null),
        subject: node == null ? null : host.subject?.call(context, layout!, node),
        headLeading: node == null
            ? null
            : ZsChangeIdText(
                graphChangeId(layout!, node),
                style: ZsType.id.copyWith(fontSize: ZsType.fsMd, color: ZsColors.of(context).textFaint),
              ),
        semanticLabel: host.semanticLabel,
        identifier: host.identifier,
        // A long id or bookmark name ends in an ellipsis rather than pushing the label out.
        cmdMaxWidth: _cmdMaxWidth,
        maxWidth: _menuMaxWidth,
        onClose: () => popover.menuClosed(host.open),
        builder: (context, controller) => const SizedBox.expand(),
      ),
    );
  }
}

/// Clears [open] while it still names the card [key].
void _clearOpen(ValueNotifier<String?> open, String key) {
  if (open.value == key) {
    open.value = null;
  }
}

/// [tagUnsigned] for a tag on the change [key]; null without it, or for a sheet that sets no [tag].
GraphUnsignedRead? _unsignedOn(GraphTagUnsigned? tagUnsigned, String key, {required bool tag}) => switch (tagUnsigned) {
  final GraphTagUnsigned read when tag => (name) async {
    final int count = (await read(name, key)).length;
    return count == 0 ? null : count;
  },
  _ => null,
};

/// What moving the bookmark [name] to a typed revision leaves behind, over [model]'s drops; null without them, or for a
/// sheet that moves no bookmark.
GraphPopoverRead<bool>? _backwardsOf(GraphViewModel model, String? name) {
  final GraphDrops? drops = model.drag.drops;
  return drops == null || name == null
      ? null
      : (revision) => graphTypedMoveLeavesBehind(drops, name: name, revision: revision);
}

/// One shown popover: what it asks for, the change it acts on, that change's id and subject, and where it hangs.
typedef _SheetAsk = ({GraphSheetRequest request, String key, ZsChangeId id, String? subject, GraphRefAnchor anchor});

/// The name popover and the move picker in the root overlay (Story 11.31: beside the card, nothing dimmed), shared by
/// the card menu and both popovers: [popover]'s `askFor` shows one; a confirmed action runs through [model]'s runner.
/// The picker reads the refs through [read]; the tag popovers warn about unsigned commits through [tagUnsigned].
class _NameSheetHost extends StatelessWidget {
  const _NameSheetHost({required this.popover, required this.model, required this.child, this.read, this.tagUnsigned});

  final _PopoverController popover;
  final GraphViewModel model;
  final GraphRefsRead? read;
  final GraphTagUnsigned? tagUnsigned;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: popover,
    builder: (context, menu) => OverlayPortal(
      controller: popover.portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context) {
        final _SheetAsk? ask = popover.ask;
        if (ask == null) {
          return const SizedBox.shrink();
        }
        // A divergent @ runs as `@`, and the command shows it, as the card menu's rows do.
        final String run = _runKeyIn(model.layout, ask.key);
        final ZsChangeId shown = run == ask.key ? ask.id : ZsChangeId(run);
        // Each confirm is bound to this request rather than the one showing when it runs.
        return Positioned.fill(
          child: switch (ask.request) {
            final GraphNameRequest request => GraphNameSheet(
              request: request,
              anchor: ask.anchor,
              id: shown,
              subject: ask.subject,
              unsigned: _unsignedOn(tagUnsigned, ask.key, tag: request.tag),
              backwards: _backwardsOf(model, request.moves),
              operationId: model.layout?.operationId,
              closing: popover.closing,
              onClosed: popover.closed,
              onCancel: popover.close,
              // A confirm that waited runs on the card as it is by then.
              onConfirm: (text) => popover.confirm(model, request.action(text, _runKeyIn(model.layout, ask.key, run))),
            ),
            GraphMoveRequest(:final bool tag) => GraphMoveSheet(
              tag: tag,
              anchor: ask.anchor,
              targetKey: ask.key,
              id: shown,
              subject: ask.subject,
              layout: model.layout,
              content: model.layout == null ? null : model.content,
              drops: model.drag.drops,
              read: read,
              unsigned: _unsignedOn(tagUnsigned, ask.key, tag: tag),
              closing: popover.closing,
              onClosed: popover.closed,
              onCancel: popover.close,
              onConfirm: (action) => popover.confirm(model, action),
            ),
          },
        );
      },
      child: menu,
    ),
    child: child,
  );
}

/// The id a verb on the card [key] runs with in [layout], with [pressed] as in [graphRunKey]; [key] without a layout.
String _runKeyIn(GraphLayout? layout, String key, [String? pressed]) =>
    layout == null ? key : graphRunKey(layout, key, pressed: pressed);

/// One card popover's state, for the card menu and for the bookmark and tag popovers: the menu, the open card and its
/// anchor box while the menu shows, the name sheet or move picker it asked for and, for a ref popover, the read's rows.
/// It follows the host's `open` and ticks [requests] each time `open` names a card, so the host places the menu
/// against its own render box. It notifies where the hosts used to rebuild.
class _PopoverController extends ChangeNotifier {
  /// Opens and closes the menu.
  final menu = ZsMenuController();

  /// Shows and hides the sheet in the root overlay.
  final portal = OverlayPortalController();

  /// Ticks each time `open` names a card.
  final requests = ValueNotifier<int>(0);

  /// The host's `open`, as last handed in.
  late ValueNotifier<String?> _open;

  /// The open card's key, while the menu shows.
  String? key;

  /// The anchor box in the host's coordinates, while the menu shows.
  Rect? box;

  /// The same anchor in global coordinates, from the menu's last placement: the chip a ref popover hangs at.
  Rect? at;

  /// Whether the menu opens at the pointer (a zero-size anchor).
  var atPointer = false;

  /// The sheet's request and the change it acts on, while it shows.
  _SheetAsk? ask;

  /// Whether the sheet leaves.
  var closing = false;

  /// The read's rows, null until it lands.
  List<Bookmark>? rows;

  /// Whether the read failed.
  var readFailed = false;

  var _serial = 0;

  // The menu's close and a read may come after the host is gone.
  var _disposed = false;

  Listenable? _moves;

  /// Starts following the host's [open].
  void attach(ValueNotifier<String?> open) => _open = open..addListener(_openChanged);

  /// Follows [open] instead, when the host gets another one.
  void follow(ValueNotifier<String?> open) {
    if (!identical(open, _open)) {
      _open.removeListener(_openChanged);
      attach(open);
    }
  }

  /// Closes the shown sheet whenever [moves] notifies: the graph moved, and the card the sheet hangs beside with it.
  void closeOnMove(Listenable moves) {
    if (!identical(moves, _moves)) {
      _moves?.removeListener(_moved);
      _moves = moves..addListener(_moved);
    }
  }

  /// Shows the menu for the card [key] at [local], its anchor box in the host's coordinates ([global] in global ones);
  /// [atPointer] for a zero-size anchor.
  void show(String key, Rect local, {required Rect global, required bool atPointer}) {
    this.key = key;
    box = local;
    at = global;
    this.atPointer = atPointer;
    notifyListeners();
  }

  /// The menu closed itself (outside press, Esc, a row): [open] clears.
  void menuClosed(ValueNotifier<String?> open) {
    if (open.value == key) {
      open.value = null;
    }
    if (!_disposed) {
      key = null;
      notifyListeners();
    }
  }

  /// Shows the popover for [request] on the change [key] (its [id] and [subject] shown) at [anchor].
  void askFor(
    String key,
    ZsChangeId id,
    GraphSheetRequest request, {
    required GraphRefAnchor anchor,
    required String? subject,
  }) {
    ask = (request: request, key: key, id: id, subject: subject, anchor: anchor);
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

  /// The sheet confirmed [action]: it runs through [model]'s runner, the sheet leaves.
  void confirm(GraphViewModel model, GraphAction action) {
    unawaited(model.run(action));
    close();
  }

  /// The popover opened on a card: [read] reads the refs again; [kind] names them in the log.
  void load(GraphRefsRead? read, String kind) => unawaited(_load(read, kind));

  /// Delete… on [name] through [delete], with the read's rows (read first through [read] when the read has not landed
  /// yet); [kind] names the refs in the log.
  void delete(
    String name, {
    required GraphDeleteBookmark? delete,
    required GraphRefsRead? read,
    required String kind,
  }) => unawaited(_delete(name, delete: delete, read: read, kind: kind));

  @override
  void dispose() {
    _open.removeListener(_openChanged);
    _moves?.removeListener(_moved);
    _disposed = true;
    menu.dispose();
    requests.dispose();
    super.dispose();
  }

  void _moved() {
    if (ask != null && !closing) {
      close();
    }
  }

  void _openChanged() {
    if (_open.value != null) {
      requests.value++;
    } else if (menu.isOpen) {
      menu.close();
    } else if (key != null) {
      key = null;
      notifyListeners();
    }
  }

  Future<void> _load(GraphRefsRead? read, String kind) async {
    final int serial = ++_serial;
    rows = null;
    readFailed = false;
    notifyListeners();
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
      _log.warning('$kind read failed: $reason', error, stack);
      if (!_disposed && serial == _serial) {
        readFailed = true;
        notifyListeners();
      }
    }
  }

  Future<void> _delete(
    String name, {
    required GraphDeleteBookmark? delete,
    required GraphRefsRead? read,
    required String kind,
  }) async {
    if (delete == null) {
      return;
    }
    List<Bookmark>? rows = this.rows;
    if (rows == null) {
      try {
        rows = await read?.call();
      } on Object catch (error, stack) {
        final String reason = error is ZanshinFfiException ? error.code : error.runtimeType.toString();
        _log.warning('$kind read for delete failed: $reason', error, stack);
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
}

/// Starts [popover] on the host's [open] and places its menu each time `open` names a card ([_placeMenu]). A host
/// mounted while `open` names a card clears it after this frame: its anchor is gone.
void _attachMenu(
  _PopoverController popover, {
  required ValueGetter<ValueNotifier<String?>> open,
  required ValueGetter<Rect?> anchor,
  required ValueGetter<RenderBox?> box,
  required ValueGetter<bool> mounted,
  VoidCallback? shown,
}) {
  popover
    ..requests.addListener(
      () => _placeMenu(popover, open: open, anchor: anchor, box: box, mounted: mounted, shown: shown),
    )
    ..attach(open());
  if (open().value != null) {
    // Remounted (the layout went and came back) while a menu was open: its anchor is gone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted() && popover.key == null) {
        open().value = null;
      }
    });
  }
}

/// Places [popover]'s menu for the card [open] names: the host's [anchor] (global) resolved against its stack's render
/// [box], then the menu opens after the frame that placed it; [shown] runs once it is placed. A host not laid out yet
/// tries once more after this frame and clears `open` when it still is not.
void _placeMenu(
  _PopoverController popover, {
  required ValueGetter<ValueNotifier<String?>> open,
  required ValueGetter<Rect?> anchor,
  required ValueGetter<RenderBox?> box,
  required ValueGetter<bool> mounted,
  VoidCallback? shown,
}) {
  final String? key = open().value;
  final Rect? at = anchor();
  if (key == null || at == null) {
    // A key set without `openMenu` / `openBookmarks` (a test, the graph's own Esc state): nothing to show.
    return;
  }
  final RenderBox? host = box();
  final WidgetsBinding binding = WidgetsBinding.instance;
  if (host == null || !host.hasSize) {
    // Not laid out yet: try once more after this frame, so the controller never thinks a menu shows that does not.
    binding.addPostFrameCallback(
      (_) => _placeMenuAgain(popover, key, open: open, anchor: anchor, box: box, mounted: mounted, shown: shown),
    );
    return;
  }
  popover.show(
    key,
    Rect.fromPoints(host.globalToLocal(at.topLeft), host.globalToLocal(at.bottomRight)),
    global: at,
    atPointer: at.isEmpty,
  );
  shown?.call();
  binding.addPostFrameCallback((_) {
    if (mounted() && open().value == key) {
      popover.menu.open(position: popover.atPointer ? Offset.zero : null);
    }
  });
}

/// [_placeMenu]'s second try, one frame later, while `open` still names the card [key]: it clears `open` when the host
/// is still not laid out.
void _placeMenuAgain(
  _PopoverController popover,
  String key, {
  required ValueGetter<ValueNotifier<String?>> open,
  required ValueGetter<Rect?> anchor,
  required ValueGetter<RenderBox?> box,
  required ValueGetter<bool> mounted,
  VoidCallback? shown,
}) {
  if (!mounted() || open().value != key) {
    return;
  }
  final RenderBox? host = box();
  if (host == null || !host.hasSize) {
    open().value = null;
  } else {
    _placeMenu(popover, open: open, anchor: anchor, box: box, mounted: mounted, shown: shown);
  }
}

/// The card menu (Story 10.15): `GraphCardController.menuOpen` and its anchor as a [ZsMenuAnchor] with
/// [graphCardMenuEntries]; every row runs through [model]'s runner, Describe… and Squash into parent through
/// [inspector], Create bookmark here… and Create tag here… through the name sheet (Story 10.45).
// WHY: one State per popover: the menu, the shown sheet and the anchor box end with this host (a remount clears the
// open card and drops a shown sheet); an owner above it would keep the sheet's portal and the menu controller open
// across a remount.
// ignore: extra_lints/avoid_stateful_widget
class _CardMenuHost extends StatefulWidget {
  /// The menu of [cards]' open card in [model].
  const _CardMenuHost({required this.cards, required this.model, this.inspector, this.tagUnsigned});

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// The inspector Describe… opens; without it the row is disabled.
  final InspectorViewModel? inspector;

  /// Create tag here…'s notice read (Story 11.30).
  final GraphTagUnsigned? tagUnsigned;

  @override
  State<_CardMenuHost> createState() => _CardMenuHostState();
}

class _CardMenuHostState extends State<_CardMenuHost> {
  final _popover = _PopoverController();

  /// The menu host's stack: the anchor box is resolved against its render box.
  final GlobalKey _stack = GlobalKey();

  /// The graph's moves, which close a shown sheet.
  Listenable get _moves => widget.cards.viewMoves;

  @override
  void initState() {
    super.initState();
    _attachMenu(
      _popover,
      open: () => widget.cards.menuOpen,
      anchor: () => widget.cards.menuAnchor,
      box: () => _stack.currentContext?.findRenderObject() as RenderBox?,
      mounted: () => mounted,
    );
    _popover.closeOnMove(_moves);
  }

  @override
  void didUpdateWidget(_CardMenuHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _popover
      ..follow(widget.cards.menuOpen)
      ..closeOnMove(_moves);
  }

  @override
  void dispose() {
    _popover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
    final GraphViewModel model = widget.model;
    final InspectorViewModel? inspector = widget.inspector;
    final GraphCardController cards = widget.cards;
    return _NameSheetHost(
      popover: _popover,
      model: model,
      tagUnsigned: widget.tagUnsigned,
      child: _MenuHost(
        popover: _popover,
        stack: _stack,
        open: cards.menuOpen,
        model: model,
        identifier: 'card-menu',
        semanticLabel: strings.cardActions,
        subject: (context, layout, node) => _cardMenuSubject(strings, model, layout, node),
        entries: (context, layout, node, immutableReason) => graphCardMenuEntries(
          strings,
          layout,
          node,
          blocked: graphBlockedReason(strings, model),
          immutableReason: immutableReason,
          run: (action) => unawaited(model.run(action)),
          content: model.content,
          onDescribe: inspector?.describe,
          onSquash: inspector?.squash,
          onImmutableCommits: windows == null
              ? null
              : () => unawaited(windows.openSettings(target: SettingsTarget.immutableCommits)),
          ask: (request) {
            final String key = layout.keyOf(node);
            // Beside the card; a right-click's pointer point stands in only while the card is not laid out.
            final _PopoverController popover = _popover;
            final Rect card = cards.cardRect?.call(key) ?? popover.at ?? Rect.zero;
            popover.askFor(
              key,
              graphChangeId(layout, node),
              request,
              anchor: (card: card, chip: null),
              subject: _cardMenuSubject(strings, model, layout, node),
            );
          },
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
class _BookmarkMenuHost extends StatelessWidget {
  /// The popover of [cards]' open card in [model].
  const _BookmarkMenuHost({
    required this.cards,
    required this.model,
    this.bookmarks,
    this.deleteBookmark,
  });

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// `jj bookmark list --all-remotes`; without it remote rows stay "Reading bookmarks…".
  final GraphRefsRead? bookmarks;

  /// The project's delete flow (Story 10.44) for a bookmark name and the `--all-remotes` rows; without it Delete runs
  /// `jj bookmark delete` at once.
  final GraphDeleteBookmark? deleteBookmark;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return _RefMenuHost(
      open: cards.bookmarksOpen,
      moves: cards.viewMoves,
      anchor: () => cards.bookmarksAnchor,
      cardRect: (key) => cards.cardRect?.call(key),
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
class _TagMenuHost extends StatelessWidget {
  /// The popover of [cards]' open card in [model].
  const _TagMenuHost({required this.cards, required this.model, this.tags, this.deleteTag, this.tagUnsigned});

  /// The graph's card controller.
  final GraphCardController cards;

  /// The graph's model.
  final GraphViewModel model;

  /// `jj tag list --all-remotes` as bookmark-shaped rows; without it the rows stay "Reading tags…".
  final GraphRefsRead? tags;

  /// The project's delete flow (Story 10.44) for a tag name and the `--all-remotes` rows; without it Delete… runs
  /// `jj tag delete` at once.
  final GraphDeleteBookmark? deleteTag;

  /// The tag sheets' notice read (Story 11.30).
  final GraphTagUnsigned? tagUnsigned;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return _RefMenuHost(
      open: cards.tagsOpen,
      moves: cards.viewMoves,
      anchor: () => cards.tagsAnchor,
      cardRect: (key) => cards.cardRect?.call(key),
      model: model,
      identifier: 'tag-menu',
      semanticLabel: strings.tagMenuLabel,
      kind: 'tags', // l10n-ignore: log text
      read: tags,
      delete: deleteTag,
      tagUnsigned: tagUnsigned,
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

/// Builds the ref menu's entries of [node] in [layout] from the menu's [state].
typedef _RefMenuEntries = List<ZsMenuEntry> Function(GraphLayout layout, int node, _RefMenuState state);

/// A ref popover (bookmarks, tags): [read] on each opening, Delete… through [delete] with the read's rows, the name
/// sheet for the rows that ask.
// WHY: one State per popover: the menu, the shown sheet, the anchor box and the read's rows end with this popover (a
// remount clears the open card and drops a shown sheet); an owner above it would keep the sheet's portal and the menu
// controller open across a remount.
// ignore: extra_lints/avoid_stateful_widget
class _RefMenuHost extends StatefulWidget {
  const _RefMenuHost({
    required this.open,
    required this.moves,
    required this.anchor,
    required this.cardRect,
    required this.model,
    required this.identifier,
    required this.semanticLabel,
    required this.kind,
    required this.read,
    required this.delete,
    required this.entries,
    this.tagUnsigned,
  });

  final ValueNotifier<String?> open;

  /// Ticks when the graph moves ([GraphCardController.viewMoves]): the name popover closes.
  final Listenable moves;
  final ValueGetter<Rect?> anchor;

  /// The global rect of the card with the given key, which the name popovers hang beside.
  final GraphCardRect cardRect;
  final GraphViewModel model;
  final String identifier;
  final String semanticLabel;
  final String kind;
  final GraphRefsRead? read;
  final GraphDeleteBookmark? delete;
  final GraphTagUnsigned? tagUnsigned;
  final _RefMenuEntries entries;

  @override
  State<_RefMenuHost> createState() => _RefMenuHostState();
}

class _RefMenuHostState extends State<_RefMenuHost> {
  final _popover = _PopoverController();

  /// The menu host's stack: the anchor box is resolved against its render box.
  final GlobalKey _stack = GlobalKey();

  @override
  void initState() {
    super.initState();
    _attachMenu(
      _popover,
      open: () => widget.open,
      anchor: () => widget.anchor(),
      box: () => _stack.currentContext?.findRenderObject() as RenderBox?,
      mounted: () => mounted,
      // Each opening reads the refs again.
      shown: () => _popover.load(widget.read, widget.kind),
    );
    _popover.closeOnMove(widget.moves);
  }

  @override
  void didUpdateWidget(_RefMenuHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _popover
      ..follow(widget.open)
      ..closeOnMove(widget.moves);
  }

  @override
  void dispose() {
    _popover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _NameSheetHost(
    popover: _popover,
    model: widget.model,
    read: widget.read,
    tagUnsigned: widget.tagUnsigned,
    child: _MenuHost(
      popover: _popover,
      stack: _stack,
      open: widget.open,
      model: widget.model,
      identifier: widget.identifier,
      semanticLabel: widget.semanticLabel,
      entries: (context, layout, node, _) => widget.entries(layout, node, (
        rows: _popover.rows,
        readFailed: _popover.readFailed,
        ask: (request) {
          final String key = layout.keyOf(node);
          // Beside the card, at the height of the chip the popover came from.
          final Rect? chip = _popover.at;
          _popover.askFor(
            key,
            graphChangeId(layout, node),
            request,
            anchor: (card: widget.cardRect(key) ?? chip ?? Rect.zero, chip: chip),
            subject: _cardMenuSubject(context.l10n, widget.model, layout, node),
          );
        },
        delete: widget.delete == null
            ? null
            : (name) => _popover.delete(name, delete: widget.delete, read: widget.read, kind: widget.kind),
      )),
    ),
  );
}
