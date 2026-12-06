// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_actions.dart' show graphWorkingCopySymbol;
import 'graph_content.dart';
import 'graph_day_axis.dart';
import 'graph_drag.dart';
import 'graph_layout.dart';
import 'render_graph_card.dart';

/// One commit card (Story 10.3): the detailed (62) or compact (40) card, drawn by one leaf [RenderGraphCard] in the
/// box the viewport gives it — the card rect inflated by `graphCardOverhang` on every side.
///
/// Hover, selection, focus, an open menu, [GraphCardController.actionsEnabled] and the minute tick reach the render
/// object through listeners and build nothing; the State owns the affordances' reveal animation and, with a [content]
/// loader (Story 10.11), the skeleton: a non-root card still without content paints a skeleton bar in its subject slot
/// once `--delay-skeleton` has passed, swept every `--dur-shimmer`, and rebuilds when its entry arrives.
// WHY: Flutter needs a State for the card's reveal and skeleton AnimationControllers (vsync).
// ignore: extra_lints/avoid_stateful_widget
class GraphCard extends StatefulWidget {
  /// The card of [node] in [layout].
  const GraphCard({required this.layout, required this.node, required this.controller, this.content, super.key});

  /// The layout [node] belongs to.
  final GraphLayout layout;

  /// The node shown.
  final int node;

  /// The graph's card controller.
  final GraphCardController controller;

  /// The content cache; null shows the layout's own content and never a skeleton.
  final GraphContent? content;

  @override
  State<GraphCard> createState() => _GraphCardState();
}

/// The double-click window (Story 10.6 item 2; the prototype's 220 ms, GV:550-558): a click selects only after it.
const graphDoubleClickWindow = Duration(milliseconds: 220);

/// The hover intent (Story 10.6, the 2026-10-14 note; GV:954-960): leaving a card clears the hover after it.
const graphHoverIntent = Duration(milliseconds: 140);

/// The part of a card under the pointer (Story 10.6): the body, or an affordance.
enum GraphCardHoverPart {
  /// The card body.
  body,

  /// The bookmark control: the legend pill or the add circle.
  bookmarks,

  /// The tag control: the tag legend pill (Story 10.45) or the tag add circle (Story 10.51).
  tags,

  /// The `+N` tag of the folded workspaces.
  moreTag,
}

/// Where the pointer rests on the hovered card: the `part`, its `rect` relative to the card rect's top-left, and the
/// affordance's `tooltip` (null on the body).
typedef GraphCardHoverArea = ({GraphCardHoverPart part, Rect rect, String? tooltip});

/// The global rect of the card with [key], while it is laid out.
typedef GraphCardRect = Rect? Function(String key);

/// The cards' interaction state (Story 10.3): one controller for the whole graph, read by every card through
/// listeners, so hover, selection, focus, an open menu and the minute tick build no card.
///
/// Story 10.6 adds the pointer model: [click] selects after [graphDoubleClickWindow], and a second click inside it runs
/// [onEdit] on an editable card instead; [enter] and [leave] keep [hovered] with [graphHoverIntent], [holdHover] keeps
/// it while the pointer is in the card's peek, [hoverEnabled] turns hover off (calm scrolling, an inactive window).
/// [openMenu], [openBookmarks] and [openTags] record what the graph's menu hosts show (Stories 10.15, 10.45); 10.5 owns
/// [now] in the app.
class GraphCardController {
  /// A controller whose "now" starts at [now] (epoch ms).
  GraphCardController({required int now}) : now = ValueNotifier<int>(now);

  /// The hovered card's key.
  final hovered = ValueNotifier<String?>(null);

  /// Where the pointer rests on the hovered card; null without a hover.
  final hoverArea = ValueNotifier<GraphCardHoverArea?>(null);

  /// The selected card's key.
  final selected = ValueNotifier<String?>(null);

  /// Counts the user's selections through [select] (a click, VoiceOver, the keyboard), so the canvas can reveal a
  /// covered card; the model's own selection changes do not count.
  final userSelections = ValueNotifier<int>(0);

  /// The key of the card that holds the keyboard focus (10.6's roving focus).
  final focused = ValueNotifier<String?>(null);

  /// The key of the card whose menu is open.
  final menuOpen = ValueNotifier<String?>(null);

  /// "Now" for the relative dates, in epoch ms.
  final ValueNotifier<int> now;

  /// Whether the card affordances act; false paints them at `--disabled-opacity` and ignores their taps.
  final actionsEnabled = ValueNotifier<bool>(true);

  /// The key of the card whose bookmark popover is open (Story 10.15).
  final bookmarksOpen = ValueNotifier<String?>(null);

  /// The key of the card whose tag popover is open (Story 10.45).
  final tagsOpen = ValueNotifier<String?>(null);

  /// Ticks when a wheel, trackpad pan or pinch moves the graph ([viewMoved]): a name popover beside a card closes.
  final viewMoves = ValueNotifier<int>(0);

  /// The highlighted drop target's key (Story 10.10): that card paints the drop look.
  final dropTarget = ValueNotifier<String?>(null);

  /// The key of the card dragged files or hunks come from (Story 10.27): that card draws its border dashed in
  /// `--accent-line` (graph.css:87 `.is-drag-from`).
  final dragFrom = ValueNotifier<String?>(null);

  /// Runs `jj edit` for a double-clicked editable card.
  ValueChanged<String>? onEdit;

  /// Expands the stack card of the given key (Story 10.17: a click, Enter or Space, VoiceOver).
  ValueChanged<String>? onExpandStack;

  /// Collapses the expanded run the given member key belongs to (Story 10.17: VoiceOver's action on a member).
  ValueChanged<String>? onCollapseStack;

  Timer? _click;
  String? _clickKey;
  Timer? _leave;
  var _hoverEnabled = true;

  /// Where the open card menu hangs (global): the card rect (the keyboard, VoiceOver), or a zero-size box at the
  /// pointer for a right-click.
  Rect? menuAnchor;

  /// Where the open bookmark popover hangs (global): the card's bookmark control.
  Rect? bookmarksAnchor;

  /// Where the open tag popover hangs (global): the card's tag pill.
  Rect? tagsAnchor;

  /// The global rect of the card with the given key, while it is laid out; set by the canvas, null elsewhere. The
  /// menu keys anchor the card menu at it.
  GraphCardRect? cardRect;

  /// The graph's drag (Story 10.10): a card body or its legend pill starts it past the drag threshold; null drags
  /// nothing.
  GraphDrag? drag;

  var _disposed = false;

  /// Whether hover is taken; turning it off clears the hover.
  bool get hoverEnabled => _hoverEnabled;
  set hoverEnabled(bool value) {
    _hoverEnabled = value;
    if (!value) {
      _leave?.cancel();
      _leave = null;
      hovered.value = null;
      hoverArea.value = null;
    }
  }

  /// Whether [dispose] ran; a card's deferred hover reset checks it.
  bool get isDisposed => _disposed;

  /// Selects [key] and closes an open menu.
  void select(String key) {
    cancelClick();
    selected.value = key;
    closeMenus();
    userSelections.value++;
  }

  /// A primary click on [key]'s body: it selects after [graphDoubleClickWindow]; a second click on the same card
  /// inside it cancels the select and, when [editable], runs [onEdit] (design question (a): an immutable card does
  /// nothing). A click on another card selects the pending one at once.
  void click(String key, {required bool editable}) {
    final Timer? pending = _click;
    _click = null;
    if (pending != null && pending.isActive) {
      pending.cancel();
      if (_clickKey == key) {
        if (editable) {
          onEdit?.call(key);
        }
        return;
      }
      select(_clickKey!);
    }
    _clickKey = key;
    _click = Timer(graphDoubleClickWindow, () {
      _click = null;
      select(key);
    });
  }

  /// Drops a click still waiting for its double-click window (Esc, another select).
  void cancelClick() {
    _click?.cancel();
    _click = null;
  }

  /// The pointer is on [key] at [area]: it becomes the hover at once (a pending leave is cancelled).
  void enter(String key, GraphCardHoverArea area) {
    _leave?.cancel();
    _leave = null;
    if (!_hoverEnabled) {
      return;
    }
    hovered.value = key;
    hoverArea.value = area;
  }

  /// The pointer left [key] (its card or its peek): the hover clears after [graphHoverIntent] unless the pointer
  /// enters a card or the peek first.
  void leave(String key) {
    if (hovered.value != key) {
      return;
    }
    _leave?.cancel();
    _leave = Timer(graphHoverIntent, () {
      _leave = null;
      if (hovered.value == key) {
        hovered.value = null;
        hoverArea.value = null;
      }
    });
  }

  /// The pointer entered the hovered card's peek: the hover stays.
  void holdHover() {
    _leave?.cancel();
    _leave = null;
  }

  /// Opens [key]'s card menu at [anchor] (global), or closes it when it is open; an open popover closes.
  void openMenu(String key, Rect anchor) {
    if (menuOpen.value == key) {
      menuOpen.value = null;
      return;
    }
    bookmarksOpen.value = null;
    tagsOpen.value = null;
    menuAnchor = anchor;
    menuOpen.value = key;
  }

  /// Opens [key]'s bookmark popover at [anchor] (global), or closes it when it is open; an open card menu or tag
  /// popover closes.
  void openBookmarks(String key, Rect anchor) {
    if (bookmarksOpen.value == key) {
      bookmarksOpen.value = null;
      return;
    }
    menuOpen.value = null;
    tagsOpen.value = null;
    bookmarksAnchor = anchor;
    bookmarksOpen.value = key;
  }

  /// Opens [key]'s tag popover at [anchor] (global), or closes it when it is open; an open card menu or bookmark
  /// popover closes.
  void openTags(String key, Rect anchor) {
    if (tagsOpen.value == key) {
      tagsOpen.value = null;
      return;
    }
    menuOpen.value = null;
    bookmarksOpen.value = null;
    tagsAnchor = anchor;
    tagsOpen.value = key;
  }

  /// Closes the card menu and both popovers.
  void closeMenus() {
    menuOpen.value = null;
    bookmarksOpen.value = null;
    tagsOpen.value = null;
  }

  /// The user pans or pinches the graph: the menus close, and so does a name popover, whose card moves away from it.
  void viewMoved() {
    closeMenus();
    viewMoves.value++;
  }

  /// Releases the notifiers.
  void dispose() {
    _disposed = true;
    _click?.cancel();
    _leave?.cancel();
    hovered.dispose();
    hoverArea.dispose();
    selected.dispose();
    userSelections.dispose();
    focused.dispose();
    menuOpen.dispose();
    bookmarksOpen.dispose();
    tagsOpen.dispose();
    viewMoves.dispose();
    dropTarget.dispose();
    dragFrom.dispose();
    now.dispose();
    actionsEnabled.dispose();
  }
}

/// A node's id as a command shows it (`graphShortId`): max(jj's unique [prefix], 8) of the [changeId]; a hidden or
/// divergent node's [key] is its commit id.
String graphShortIdOf({required String key, required String changeId, required int prefix}) {
  if (key != changeId) {
    // shortcut: 12 hex digits as jj's `commit_id.short()`, not the commit's unique prefix (the layout has none).
    return key.substring(0, math.min(12, key.length));
  }
  return changeId.substring(0, math.min(changeId.length, math.max(prefix, 8)));
}

/// The id a verb on the card [key] runs with: `@` for the working-copy card of a divergent change, whose key is the
/// commit id the pre-verb snapshot may replace (jj resolves `@` after it), else [key].
String graphRunKey(GraphLayout layout, String key) {
  final int? node = layout.indexOfKey(key);
  return node != null && node == layout.workingCopyIndex && key != layout.changeIdOf(node)
      ? graphWorkingCopySymbol
      : key;
}

/// The facts one card shows (Story 10.3), read from its layout once per build.
@immutable
class GraphCardData {
  /// The facts, given; the app uses [GraphCardData.of].
  const GraphCardData({
    required this.key,
    required this.changeId,
    required this.prefixLength,
    this.commitId,
    this.commitPrefixLength = 0,
    this.changeOffset,
    this.isRoot = false,
    this.isWorkingCopy = false,
    this.immutable = false,
    this.hidden = false,
    this.divergent = false,
    this.merge = false,
    this.timestampMs,
    this.utcOffsetMinutes = 0,
    this.refs = const <GraphRef>[],
    this.tags = const <GraphRef>[],
    this.workingCopies = const <String>[],
    this.workspaceName,
    this.content,
    this.expandedRunSize,
  });

  /// The facts of [node] in [layout]; the content is [content]'s cache entry, else the layout's own (Story 10.11), and
  /// the date the layout's timestamp, else the content's.
  factory GraphCardData.of(GraphLayout layout, int node, {GraphContent? content}) {
    final isRoot = node == layout.rootIndex;
    final GraphCommitContent? loaded = content == null ? layout.contentOf(node) : content.of(layout, node);
    final int? run = layout.runOf(node);
    return GraphCardData(
      expandedRunSize: run != null && layout.stackNodeOf(run) == null ? layout.runMembersOf(run).length : null,
      key: layout.keyOf(node),
      changeId: layout.changeIdOf(node),
      prefixLength: layout.changeIdPrefixLengthOf(node),
      commitId: layout.isStackNode(node) ? null : layout.commitIdOf(node),
      commitPrefixLength: layout.commitIdPrefixLengthOf(node),
      changeOffset: layout.changeOffsetOf(node),
      isRoot: isRoot,
      isWorkingCopy: node == layout.workingCopyIndex,
      immutable: isRoot || layout.isImmutable(node),
      hidden: layout.isHidden(node),
      divergent: layout.isDivergent(node),
      // Missing parents included (10.1 item 2): the edge count would drop a merge whose other parent is outside.
      merge: layout.parentCountOf(node) >= 2,
      timestampMs: layout.timestampOf(node) ?? loaded?.timestampMs,
      utcOffsetMinutes: layout.utcOffsetMinutes,
      refs: layout.refsOf(node),
      tags: layout.tagsOf(node),
      workingCopies: layout.workingCopiesOf(node),
      workspaceName: layout.workspaceName,
      content: loaded,
    );
  }

  /// The node key.
  final String key;

  /// The full change id.
  final String changeId;

  /// jj's shortest unique prefix length.
  final int prefixLength;

  /// The full commit id; null for a stack node.
  final String? commitId;

  /// jj's shortest unique commit-id prefix length; 0 when the layout carries none.
  final int commitPrefixLength;

  /// jj's change offset, when hidden or divergent.
  final int? changeOffset;

  /// Whether this is `root()`.
  final bool isRoot;

  /// Whether this is our workspace's `@`.
  final bool isWorkingCopy;

  /// Whether the commit is immutable (the root is).
  final bool immutable;

  /// Whether the commit is hidden.
  final bool hidden;

  /// Whether the change is divergent.
  final bool divergent;

  /// Whether the commit has two or more parents.
  final bool merge;

  /// The committer timestamp, epoch ms.
  final int? timestampMs;

  /// The layout's fixed UTC offset, in minutes.
  final int utcOffsetMinutes;

  /// The bookmarks, in jj's order.
  final List<GraphRef> refs;

  /// The tags, in jj's order (Story 10.45).
  final List<GraphRef> tags;

  /// jj's `working_copies()` names.
  final List<String> workingCopies;

  /// Our workspace's name.
  final String? workspaceName;

  /// The content, null until loaded.
  final GraphCommitContent? content;

  /// The member count of the expanded run this change belongs to (Story 10.17), else null.
  final int? expandedRunSize;

  /// The other workspaces whose working copy this is, by name.
  List<String> get otherWorkspaces => <String>[
    for (final String name in workingCopies)
      if (!isWorkingCopy || name != workspaceName) name,
  ]..sort();

  /// The drag of this change (Story 10.10): its key, id, subject and @, and its id as a command shows it.
  GraphChangeDrag get drag => GraphChangeDrag(
    key: key,
    changeId: changeId,
    prefix: prefixLength,
    short: graphShortIdOf(key: key, changeId: changeId, prefix: prefixLength),
    subject: content?.subject ?? '',
    workingCopy: isWorkingCopy,
  );

  /// The author as the card shows it (Claude's proposal (d)): the first word of the name — of the part after the comma
  /// for a "Last, First" name (directory-style git identities) — else the email's local part, else null.
  String? get author {
    final GraphCommitContent? content = this.content;
    if (content == null) {
      return null;
    }
    return graphAuthorShort(content.authorName, content.authorEmail);
  }

  /// The id as the card shows it (jj's `shortest(n)`, commit_templater.rs:2295-2321 @ v0.46.0): the bold prefix, the
  /// dim rest up to max(prefix, 8) on a detailed non-@ card and max(prefix, 5) otherwise, then jj's `/offset`.
  ({String prefix, String rest, String offset}) idParts({required bool detailed}) {
    final shown = detailed && !isWorkingCopy ? 8 : 5;
    final int prefix = prefixLength.clamp(0, changeId.length);
    final int total = (prefix > shown ? prefix : shown).clamp(0, changeId.length);
    return (
      prefix: changeId.substring(0, prefix),
      rest: changeId.substring(prefix, total),
      offset: changeOffset == null ? '' : '/$changeOffset',
    );
  }
}

/// An author's short form (cards, search suggestions): the first word of [name] — of the part after the comma for a
/// "Last, First" name (directory-style git identities) — else [email]'s local part, else null.
String? graphAuthorShort(String name, [String email = '']) {
  final String full = name.trim();
  final int comma = full.indexOf(',');
  final String given = comma < 0 ? full : full.substring(comma + 1).trim();
  final String first = (given.isEmpty ? full.replaceAll(',', '') : given).trim().split(RegExp(r'\s+')).first;
  if (first.isNotEmpty) {
    return first;
  }
  final String local = email.split('@').first.trim();
  return local.isEmpty ? null : local;
}

const _minuteMs = 60000;
const _hourMs = 3600000;
const _dayMs = 86400000;

/// The relative committer time a card shows in [strings] (Story 10.3, Claude's proposal (h)), against [nowMs]: "now"
/// under a minute and in the future, then for today "Nm" under an hour, else "Nh"; before today "Nd" in calendar days
/// (1d = yesterday, matching the day axis) under a week, else the day as [graphDayLabel] writes it for a card ("Sep 19",
/// "Sep 19, 2025" in another year) at the layout's offset.
String graphRelativeDate(AppLocalizations strings, int tsMs, {required int nowMs, required int utcOffsetMinutes}) {
  final int age = nowMs - tsMs;
  if (age < _minuteMs) {
    return strings.relativeNow;
  }
  final int days = _calendarDaysAgo(tsMs, nowMs, utcOffsetMinutes);
  if (days == 0) {
    return age < _hourMs ? strings.relativeMinutes(age ~/ _minuteMs) : strings.relativeHours(age ~/ _hourMs);
  }
  if (days < 7) {
    return strings.relativeDays(days);
  }
  return graphDayLabel(
    strings,
    graphLocalDay(tsMs, utcOffsetMinutes: utcOffsetMinutes),
    nowMs: nowMs,
    utcOffsetMinutes: utcOffsetMinutes,
    withYear: true,
  );
}

/// The local midnight (epoch ms) of the day [tsMs] falls in, at the fixed offset [utcOffsetMinutes].
int graphLocalDay(int tsMs, {required int utcOffsetMinutes}) {
  final int off = utcOffsetMinutes * _minuteMs;
  final int local = tsMs + off;
  return local - local % _dayMs - off;
}

/// A bookmark legend's parts (DS components/graph/BookmarkChip.jsx:5-12; epics.md:8903-8909): a ticket key
/// `[A-Z][A-Z0-9]+-\d+` at a word start leads with the rest (its `_-/.` lead trimmed) after it; otherwise the prefix path, then the
/// last segment. `remote` is `@remote` or empty, `sigil` jj's `??` / `*`.
({String prefix, String main, String remote, String sigil, String rest}) graphLegendParts(GraphRef ref) {
  // jj's CommitRef prints both as revset symbols (quoted when not an identifier), as [GraphRef.display] does.
  final String base = jjRevsetSymbol(ref.name);
  final remote = ref.remote == null ? '' : '@${jjRevsetSymbol(ref.remote!)}';
  final sigil = ref.conflicted
      ? '??'
      : ref.remote == null && !ref.synced
      ? '*'
      : '';
  final RegExpMatch? ticket = RegExp(r'(?<![A-Za-z0-9])[A-Z][A-Z0-9]+-\d+').firstMatch(base);
  if (ticket != null) {
    final String rest = base.substring(ticket.end).replaceFirst(RegExp(r'^[_\-/.]+'), '');
    return (prefix: '', main: ticket[0]!, remote: remote, sigil: sigil, rest: rest);
  }
  final int slash = base.lastIndexOf('/');
  if (slash >= 0) {
    return (
      prefix: base.substring(0, slash + 1),
      main: base.substring(slash + 1),
      remote: remote,
      sigil: sigil,
      rest: '',
    );
  }
  return (prefix: '', main: base, remote: remote, sigil: sigil, rest: '');
}

/// A card's VoiceOver label (Story 10.3 item 11; DS components/graph/ChangeCard.jsx:39):
/// `[Working copy[ of ours], ][working copy of others, ][Immutable, ]subject, id, author, date[, empty][, conflict]
/// [, merge][, hidden | , divergent]`. The root leaves "Immutable, " out; without content the subject and the author
/// are left out. The date is spoken ("40 minutes ago", not the card's "40m"), then ", day label" unless the spoken
/// text is the day label.
String graphCardLabel(AppLocalizations strings, GraphCardData data, {required int nowMs, bool detailed = true}) {
  final (:String prefix, :String rest, :String offset) = data.idParts(detailed: detailed);
  final String? author = data.author;
  final String? date = _spokenCardDate(strings, data, nowMs: nowMs);
  return <String>[
    ..._cardLabelHead(strings, data),
    '$prefix$rest$offset',
    ?author,
    ?date,
    ..._cardLabelFlags(strings, data),
  ].join(', ');
}

/// The label parts before the id: the working copy notes, "Immutable" and the subject.
List<String> _cardLabelHead(AppLocalizations strings, GraphCardData data) {
  final GraphCommitContent? content = data.content;
  final List<String> others = data.otherWorkspaces;
  final String? workspace = data.workspaceName;
  return <String>[
    if (data.isWorkingCopy && data.workingCopies.isNotEmpty && workspace != null)
      strings.cardWorkingCopyOf(workspace)
    else if (data.isWorkingCopy)
      strings.cardWorkingCopy,
    if (others.isNotEmpty) strings.cardOtherWorkingCopy(others.join(', ')),
    if (data.immutable && !data.isRoot) strings.cardImmutable,
    if (data.isRoot)
      'root()' // l10n-ignore: jj's text
    else if (content != null && content.subject.isEmpty)
      strings.cardNoDescription
    else if (content != null)
      content.subject,
  ];
}

/// The spoken date, then ", day label" unless the spoken text is the day label; null without a timestamp.
String? _spokenCardDate(AppLocalizations strings, GraphCardData data, {required int nowMs}) {
  final int? ts = data.timestampMs;
  if (ts == null) {
    return null;
  }
  final int off = data.utcOffsetMinutes;
  final String relative = _spokenRelativeDate(strings, ts, nowMs: nowMs, utcOffsetMinutes: off);
  final String day = graphDayLabel(
    strings,
    graphLocalDay(ts, utcOffsetMinutes: off),
    nowMs: nowMs,
    utcOffsetMinutes: off,
    withYear: true,
  );
  return relative == day ? relative : '$relative, $day';
}

/// The label parts after the date: empty, conflict, merge, then hidden or divergent.
List<String> _cardLabelFlags(AppLocalizations strings, GraphCardData data) {
  final GraphCommitContent? content = data.content;
  return <String>[
    if (content?.empty ?? false) strings.cardEmpty,
    if (content?.conflict ?? false) strings.cardConflict,
    if (data.merge) strings.cardMerge,
    if (data.hidden) strings.cardHidden else if (data.divergent) strings.cardDivergent,
  ];
}

/// [graphRelativeDate] as VoiceOver speaks it: "now", "N minutes ago", "N hours ago", "N days ago", else the same
/// day form.
String _spokenRelativeDate(AppLocalizations strings, int tsMs, {required int nowMs, required int utcOffsetMinutes}) {
  final int age = nowMs - tsMs;
  if (age < _minuteMs) {
    return strings.relativeNow;
  }
  final int days = _calendarDaysAgo(tsMs, nowMs, utcOffsetMinutes);
  if (days == 0) {
    return age < _hourMs ? strings.spokenMinutesAgo(age ~/ _minuteMs) : strings.spokenHoursAgo(age ~/ _hourMs);
  }
  if (days < 7) {
    return strings.spokenDaysAgo(days);
  }
  return graphRelativeDate(strings, tsMs, nowMs: nowMs, utcOffsetMinutes: utcOffsetMinutes);
}

/// How many local calendar days [tsMs] lies before [nowMs] at the fixed offset: 0 today, 1 yesterday.
int _calendarDaysAgo(int tsMs, int nowMs, int utcOffsetMinutes) =>
    (graphLocalDay(nowMs, utcOffsetMinutes: utcOffsetMinutes) -
        graphLocalDay(tsMs, utcOffsetMinutes: utcOffsetMinutes)) ~/
    _dayMs;

/// The glyphs a card paints, from the [IconRegistryScope] (null paints nothing).
typedef GraphCardIcons = ({
  ui.Picture? bookmark,
  ui.Picture? bookmarkFilled,
  ui.Picture? tag,
  ui.Picture? conflict,
  ui.Picture? merge,
});

/// A shown skeleton bar (Story 10.11): its sweep and its `--skeleton` / `--skeleton-hi` colours.
typedef GraphCardSkeleton = ({Animation<double> sweep, Color base, Color high});

class _GraphCardState extends State<GraphCard> with TickerProviderStateMixin {
  late final _motion = _CardMotion(vsync: this);

  @override
  void initState() {
    super.initState();
    _motion.attach(cards: widget.controller, content: widget.content, layout: widget.layout, node: widget.node);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.start(inactive: ZsAppearance.maybeOf(context)?.inactive ?? false, motion: ZsMotion.of(context));
  }

  @override
  void didUpdateWidget(GraphCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.follow(cards: widget.controller, content: widget.content, layout: widget.layout, node: widget.node);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _motion,
    builder: (context, _) {
      final IconRegistry? registry = IconRegistryScope.maybeOf(context);
      final data = GraphCardData.of(widget.layout, widget.node, content: widget.content);
      _motion.shownContent = widget.content == null ? null : data.content;
      final ZsColors colors = ZsColors.of(context);
      return _GraphCardLeaf(
        data: data,
        skeleton: _motion.skeletonShown ? (sweep: _motion.sweep, base: colors.skeleton, high: colors.skeletonHi) : null,
        theme: GraphTheme.of(context),
        elevation: ZsElevation.of(context),
        metrics: ZsMetrics.of(context),
        motion: ZsMotion.of(context),
        inactive: _motion.inactive,
        icons: (
          bookmark: registry?[ZI.bookmark]?.picture,
          bookmarkFilled: registry?[ZI.bookmarkFilled]?.picture,
          tag: registry?[ZI.tag]?.picture,
          conflict: registry?[ZI.conflict]?.picture,
          merge: registry?[ZI.merge]?.picture,
        ),
        strings: context.l10n,
        controller: widget.controller,
        reveal: _motion.reveal,
      );
    },
  );
}

/// What a card owns beside its facts: the affordances' reveal and the skeleton's delay and sweep. It follows hover and
/// focus through the card controller and the content cache last handed in, and notifies where the card used to
/// rebuild.
class _CardMotion extends ChangeNotifier {
  _CardMotion({required TickerProvider vsync})
    : reveal = AnimationController(vsync: vsync, duration: ZsMotion.full.durHover),
      sweep = AnimationController(vsync: vsync, duration: ZsMotion.full.durShimmer);

  /// The affordances' reveal.
  final AnimationController reveal;

  /// The skeleton's sweep.
  final AnimationController sweep;

  // The card's inputs as last handed in; the listeners and the skeleton timer read them.
  late GraphCardController _cards;
  GraphContent? _content;
  late GraphLayout _layout;
  late int _node;

  /// Whether the window is not key.
  var inactive = false;

  /// Whether the skeleton bar shows.
  var skeletonShown = false;

  /// The content the card built with last; null without a content cache.
  GraphCommitContent? shownContent;

  Duration _delaySkeleton = ZsMotion.full.delaySkeleton;
  Timer? _skeletonWait;
  var _disposed = false;

  /// Whether this card waits for its content: a loader exists, it is not the root, and nothing has arrived.
  bool get _waiting => _content != null && _node != _layout.rootIndex && _contentNow == null;

  bool get _revealed {
    final String key = _layout.keyOf(_node);
    return (!inactive && _cards.hovered.value == key) || _cards.focused.value == key;
  }

  GraphCommitContent? get _contentNow => _content?.of(_layout, _node);

  /// Starts following hover and focus through [cards], and the [content] cache, for [node] of [layout].
  void attach({
    required GraphCardController cards,
    required GraphContent? content,
    required GraphLayout layout,
    required int node,
  }) {
    _cards = cards;
    _content = content;
    _layout = layout;
    _node = node;
    _listen(cards);
    content?.addListener(_contentChanged);
  }

  /// Takes the window's key state and the durations of [motion].
  void start({required bool inactive, required ZsMotion motion}) {
    this.inactive = inactive;
    reveal.duration = motion.durHover;
    sweep.duration = motion.durShimmer;
    _delaySkeleton = motion.delaySkeleton;
    _update();
    _syncSkeleton();
  }

  /// Follows the inputs of the card's new widget, against the ones last handed in.
  void follow({
    required GraphCardController cards,
    required GraphContent? content,
    required GraphLayout layout,
    required int node,
  }) {
    if (!identical(_cards, cards)) {
      _unlisten(_cards);
      _listen(cards);
    }
    if (!identical(_content, content)) {
      _content?.removeListener(_contentChanged);
      content?.addListener(_contentChanged);
    }
    _cards = cards;
    _content = content;
    _layout = layout;
    _node = node;
    _update();
    _syncSkeleton();
  }

  @override
  void dispose() {
    _disposed = true;
    _unlisten(_cards);
    _content?.removeListener(_contentChanged);
    _skeletonWait?.cancel();
    reveal.dispose();
    sweep.dispose();
    super.dispose();
  }

  /// Starts the skeleton delay while the card waits, ends the skeleton once it does not.
  void _syncSkeleton() {
    if (!_waiting) {
      _skeletonWait?.cancel();
      _skeletonWait = null;
      if (skeletonShown) {
        skeletonShown = false;
        sweep.stop();
      }
      return;
    }
    if (!skeletonShown && _skeletonWait == null) {
      _skeletonWait = Timer(_delaySkeleton, () {
        _skeletonWait = null;
        if (!_disposed && _waiting) {
          skeletonShown = true;
          notifyListeners();
          sweep.repeat();
        }
      });
    }
  }

  void _contentChanged() {
    if (!identical(_contentNow, shownContent)) {
      _syncSkeleton();
      notifyListeners();
    }
  }

  void _listen(GraphCardController c) {
    c.hovered.addListener(_update);
    c.focused.addListener(_update);
  }

  void _unlisten(GraphCardController c) {
    c.hovered.removeListener(_update);
    c.focused.removeListener(_update);
  }

  void _update() {
    if (_revealed) {
      reveal.forward();
    } else {
      reveal.reverse();
    }
  }
}

class _GraphCardLeaf extends LeafRenderObjectWidget {
  const _GraphCardLeaf({
    required this.data,
    required this.skeleton,
    required this.theme,
    required this.elevation,
    required this.metrics,
    required this.motion,
    required this.inactive,
    required this.icons,
    required this.strings,
    required this.controller,
    required this.reveal,
  });

  final GraphCardData data;
  final GraphCardSkeleton? skeleton;
  final GraphTheme theme;
  final ZsElevation elevation;
  final ZsMetrics metrics;
  final ZsMotion motion;
  final bool inactive;
  final GraphCardIcons icons;
  final AppLocalizations strings;
  final GraphCardController controller;
  final Animation<double> reveal;

  @override
  RenderGraphCard createRenderObject(BuildContext context) => RenderGraphCard(
    data: data,
    skeleton: skeleton,
    theme: theme,
    elevation: elevation,
    metrics: metrics,
    motion: motion,
    inactive: inactive,
    icons: icons,
    strings: strings,
    controller: controller,
    reveal: reveal,
  );

  @override
  void updateRenderObject(BuildContext context, RenderGraphCard renderObject) => renderObject
    ..data = data
    ..skeleton = skeleton
    ..theme = theme
    ..elevation = elevation
    ..metrics = metrics
    ..motion = motion
    ..inactive = inactive
    ..icons = icons
    ..strings = strings
    ..controller = controller
    ..reveal = reveal;
}
