// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../../clock.dart';
import 'graph_actions.dart';
import 'graph_change_id.dart';
import 'graph_content.dart';
import 'graph_drag.dart';
import 'graph_layout.dart';
import 'graph_minimap.dart' show GraphMinimapSource;
import 'graph_outcome_names.dart';
import 'graph_source.dart';
import 'graph_viewport.dart' show GraphReveal, GraphRevealAlignment, GraphTransition;

final _log = Logger('zanshin.graph');

const _minuteMs = 60000;

/// A gap child's real parent whose commit the shown layout lacks: its change id and its commit id.
typedef _HiddenParent = ({String change, String commit});

/// The graph's view model (Story 10.5): it requests layouts through a [GraphSource] and keeps the view coherent while
/// jj re-derives the graph after every operation (ADR-0002).
///
/// - **Requests** pre-fill the revset (`revsets.log` until [setRevset]), `prioritize` and `shortPrefixes` from
///   `logDefaults()` and `anchors` from [defaultGraphAnchors], all passed explicitly. Reloads come on every
///   [OpHeadsChangedEvent], on [reload], [retry] and [configChanged], and — only while [stale] — on
///   [WorkingCopyHeartbeatEvent]. At most one request runs plus one queued, built when it starts; a result whose
///   request a queued one superseded is dropped.
/// - **Scroll precedence**, resolved as one [reveal] that lands with its layout: an explicit reveal ([revealKey],
///   [setRevset]'s `reveal`, [scrollToWorkingCopy], [scrollToSelection]) beats the re-centre on @ of the first layout
///   and after a revset or mode switch, which beats the viewport's anchor. Pending ones survive a
///   superseded request and are cleared when a layout lands; an explicit reveal with no request pending applies at
///   once (animated).
/// - **States**: [loading], [empty], [revsetError] and [error] (the last layout kept), [stale], [degraded].
/// - **One "now"** ([now]): fresh on every landed layout and on [refreshNow], ticked on each minute boundary.
/// - **Story 10.6**: [edit] runs `jj edit` for a double-click, [goTo] selects, reveals and [pulse]s a change (10.21),
///   and the view publishes where @ lies off screen as [workingCopyDirection] for the @ pill.
/// - **Story 10.9, the action runner**: [run] runs one action at a time through [GraphActions] — while one runs, or
///   while [stale] or an [error] stands, a trigger gets [GraphActionDisabled] and nothing is called. The action's cards
///   are [pendingKeys]; the reload after a success holds [anchorHint] and sets the selection and the reveal per verb
///   from the `MutationResult`. Every outcome, refusals included, is published as [outcome]; [undoLast] / [redoLast]
///   take back Zanshin's own latest operation only while it is the op-log head ([undoable], [redoable]).
/// - **Story 10.20**: a landed layout whose operation differs from the shown one's (both known) and that no revset or
///   mode switch asked for is a [transition] when a node's key, column or row changed or a change was
///   born — Zanshin's verbs, an external `jj`, undo, redo and op restore alike. Every new operation takes the anchor,
///   the born change and the flash of the last own operation's outcome not yet landed; without a transition its flash
///   goes out as [flash]. The born change is revealed by the canvas after the glide, not with the layout. A later
///   layout of the same operation that no switch asked for (the watcher's reload after Zanshin's own verb) is the
///   last transition [GraphTransition.continued] onto it, so a running one keeps going.
/// - **Story 11.9**: the Undo Timeline's runner — [undoOperation] undoes any op-log head, [restoreOperation] restores.
/// - **Story 10.10**: [drag] previews through `init`'s [GraphDrops] and runs its drop through [run] with the ghost's
///   rect; while a drag or its verb runs ([GraphDrag.holding]) every reload waits (at most one) and runs after it, and
///   a result arriving meanwhile is not shown but asked for again after it.
class GraphViewModel extends ChangeNotifier implements UndoTimelineActions {
  /// A view model; [init] connects it.
  GraphViewModel();

  /// An absorb's mutation, carrying the call's warnings (the nested result has none).
  static MutationResult _absorbMutation(AbsorbResult absorbed) {
    final MutationResult m = absorbed.mutation;
    return MutationResult(
      newOpId: m.newOpId,
      committed: m.committed,
      newChangeIds: m.newChangeIds,
      abandonedChangeIds: m.abandonedChangeIds,
      workingCopyChangeId: m.workingCopyChangeId,
      finish: m.finish,
      warnings: absorbed.warnings,
    );
  }

  static String? _workingCopyKey(GraphLayout layout) {
    final int? at = layout.workingCopyIndex;
    return at == null ? null : layout.keyOf(at);
  }

  /// Whether any node's key, column or row differs between [a] and [b].
  static bool _moved(GraphLayout a, GraphLayout b) {
    if (a.nodeCount != b.nodeCount) {
      return true;
    }
    for (var node = 0; node < a.nodeCount; node++) {
      if (a.keyOf(node) != b.keyOf(node) || a.colOf(node) != b.colOf(node) || a.rowOf(node) != b.rowOf(node)) {
        return true;
      }
    }
    return false;
  }

  /// The nodes of [layout] new since [old] reached from [starts] through new nodes only, at most [graphGapFlashCap].
  static Set<int> _gapReached(GraphLayout old, GraphLayout layout, List<int> starts) {
    bool isNew(int node) => old.indexOfKey(layout.keyOf(node)) == null;
    final reached = <int>{};
    final work = <int>[
      for (final int start in starts)
        if (isNew(start) && reached.add(start)) start,
    ];
    while (work.isNotEmpty && reached.length < graphGapFlashCap) {
      final (:int start, :int end) = layout.parentEdges(work.removeLast());
      for (var e = start; e < end && reached.length < graphGapFlashCap; e++) {
        final int parent = layout.parentOf(e);
        if (isNew(parent) && reached.add(parent)) {
          work.add(parent);
        }
      }
    }
    return reached;
  }

  /// Those of [reached] from which one of [target]'s targets is reached through them; a target folded in all() is
  /// reached through its stack card.
  static Set<int> _gapToTargets(GraphLayout layout, GraphGapTarget target, Set<int> reached) {
    final flashed = <int>{};
    final back = <int>[for (final String key in target.targets) ?layout.placeOfKey(key)];
    while (back.isNotEmpty) {
      final (:int start, :int end) = layout.childEdges(back.removeLast());
      for (var slot = start; slot < end; slot++) {
        final int child = layout.childOf(layout.childEdgeAt(slot));
        if (reached.contains(child) && flashed.add(child)) {
          back.add(child);
        }
      }
    }
    return flashed;
  }

  /// The keys [action] flashes once its operation lands.
  static List<String> _flashOf(
    GraphAction action,
    ({String? anchor, String? destination}) plan,
    AbsorbResult? absorbed,
  ) => <String>[
    if (action is GraphSquash) ?plan.destination,
    if (action is GraphBookmarkMove) ?action.to,
    if (action is GraphRebase) ...<String>[...action.source, ...action.revisions],
    if (action is GraphCommit) action.id,
    if (action is GraphSplit) action.id,
    if (action is GraphRestore) action.id,
    ...?absorbed?.rewrittenChangeIds,
  ];

  /// The graph's drag-and-drop (Story 10.10).
  final drag = GraphDrag();
  final _now = ValueNotifier<int>(0);
  final _workingCopyDirection = ValueNotifier<GraphDirection?>(null);
  final _pulse = ValueNotifier<GraphPulse?>(null);
  final _flash = ValueNotifier<GraphFlash?>(null);

  // The stack toggles: the oldest member keys of the expanded and the collapsed stacks.
  final _expanded = <String>{};
  final _collapsed = <String>{};

  // The [reloaded] callers waiting for the request chain to settle.
  final _reloads = <Completer<void>>[];

  // [dispose] leaves these two alive: a verb still running then reports its end to the project's messages.
  final _outcome = ValueNotifier<GraphOutcome?>(null);
  final _staleUpdates = ValueNotifier<int>(0);

  /// The canvas's geometry and scroll controllers for the minimap in the shell's sibling slot (Story 10.16).
  final minimapSource = GraphMinimapSource();

  // Whether the names of the running action's toast are being read: its layout must not land before its outcome, whose
  // selection and hints that layout takes.
  var _naming = false;
  // A reload asked for while a drag or [_naming] held them.
  var _heldReload = false;
  // Counts op-heads events: the drop previews' cache key with the layout's operation (Story 10.10).
  var _opHeadsEvents = 0;
  // The drop origin of the running action, until its outcome lands.
  GraphDropOrigin? _dropping;
  GraphDropOrigin? _landingDrop;

  late GraphSource _source;
  GraphContent? _content;
  GraphActions? _actions;
  Clock _clock = DateTime.now;
  StreamSubscription<RepoEvent>? _events;
  Timer? _tick;
  var _pulseSerial = 0;
  var _flashSerial = 0;

  // Story 10.19: a gap's "Show in all()" until its layout lands: the layout it was shown in, the gap, and the child's
  // real parents whose commit that layout lacks.
  ({GraphLayout old, GraphGapTarget gap, List<_HiddenParent> hidden})? _gap;
  var _disposed = false;

  LogDefaults? _defaults;
  String? _revset;
  GraphMode _mode = GraphMode.free;
  var _stacks = false;
  String? _selected;

  // The stack toggles' store, an expand's entering keys for the layout it requests, and a go-to's pulse waiting for a
  // folded key to land.
  GraphStackStore? _stackStore;
  Set<String>? _enteringNext;
  Set<String>? _entering;
  String? _pulseOnLand;

  var _inFlight = false;
  var _queued = false;
  GraphRequest? _request;

  // A pending explicit reveal: its key, or @ when the key is null.
  ({String? key, GraphRevealAlignment alignment})? _explicit;

  GraphAction? _running;
  String? _anchorHint;
  GraphOutcome? _undoable;
  GraphOutcome? _redoable;
  var _recentre = true;

  GraphLayout? _layout;
  GraphReveal? _reveal;

  // Story 10.20: the last landed operation's transition, and an own operation's outcome until its layout lands.
  GraphTransition? _transition;
  GraphOutcome? _landing;
  var _warnings = const <ZanshinWarning>[];
  Precondition? _precondition;
  ZanshinFfiException? _revsetError;
  ZanshinFfiException? _error;
  String? _failedSearch;
  GraphStale? _stale;
  String? _degraded;
  var _staleUpdating = false;
  StaleRecovery? _lastStaleRecovery;
  ZanshinFfiException? _staleUpdateError;

  // A hidden go-to's key and its other one, until its layout lands.
  ({String key, String other})? _hiddenGoTo;

  /// The last landed layout; null before the first.
  GraphLayout? get layout => _layout;

  /// The card content cache and loader (Story 10.11); the view loads what is on screen.
  GraphContent get content => _content!;

  /// The reveal the viewport applies with [layout], by identity.
  GraphReveal? get reveal => _reveal;

  /// The operation [layout] landed with, animated by the canvas (Story 10.20); null when it brought none.
  GraphTransition? get transition => _transition;

  /// The last request issued.
  GraphRequest? get request => _request;

  /// The effective `jj log` defaults, once read.
  LogDefaults? get logDefaults => _defaults;

  /// The revset requested; null until `logDefaults()` answered.
  String? get revset => _revset ?? _defaults?.log;

  /// The layout mode.
  GraphMode get mode => _mode;

  /// Whether linear runs group into stacks (Story 10.7's Group stacks).
  bool get stacks => _stacks;

  /// The selected node's key; null when none, or when a landed layout lacks it.
  String? get selected => _selected;

  /// Whether the first layout is still being requested.
  bool get loading => _layout == null && _inFlight;

  /// Whether the revset matched nothing (not an error).
  bool get empty => _layout?.shownCount == 0;

  /// A `jj.revset_parse_error` / `jj.revset_resolution_error` of the last request's revset; the last layout stays.
  /// Without a search the failing text is that of `revsets.log`. Then, and while there is no layout, the failure is the
  /// [error] too.
  ZanshinFfiException? get revsetError => _revsetError;

  /// Any other failure of the last request, and a [revsetError] without a search or without a layout; the last layout
  /// stays, [retry] requests again.
  @override
  ZanshinFfiException? get error => _error;

  /// The search whose failure is the [error]; null when something else is at fault.
  String? get failedSearch => _failedSearch;

  /// The stale working copy, while jj refuses for it.
  GraphStale? get stale => _stale;

  /// A watcher error's message: live updates are degraded until the next op-heads or heartbeat event, or a
  /// [reloaded] whose layout lands.
  String? get degraded => _degraded;

  /// The last landed load's warnings.
  List<ZanshinWarning> get warnings => _warnings;

  /// The last landed load's snapshot report.
  Precondition? get lastPrecondition => _precondition;

  /// The commits shown.
  int? get shown => _layout?.shownCount;

  /// `|all()|`, when the source provides it.
  int? get total => _layout?.totalCount;

  /// Whether [updateStale] runs.
  bool get staleUpdating => _staleUpdating;

  /// The last [updateStale] result.
  StaleRecovery? get lastStaleRecovery => _lastStaleRecovery;

  /// The last [updateStale] failure, until one succeeds.
  ZanshinFfiException? get staleUpdateError => _staleUpdateError;

  /// Notifies when an [updateStale] ended, also after [dispose].
  Listenable get staleUpdated => _staleUpdates;

  /// "Now" for the cards and the day axis, in epoch ms.
  ValueListenable<int> get now => _now;

  /// Where @ lies outside the unobscured area, as the view last measured it; null while any part of it shows (or
  /// there is no @).
  ValueListenable<GraphDirection?> get workingCopyDirection => _workingCopyDirection;

  /// The last go-to's pulse; the canvas runs it once per instance.
  ValueListenable<GraphPulse?> get pulse => _pulse;

  /// The last gap reveal's flash (Story 10.19); the canvas runs it once per instance.
  ValueListenable<GraphFlash?> get flash => _flash;

  /// The keys that fade in with the current layout (an expand's members but the anchor), once per instance; null
  /// otherwise (Story 10.17).
  Set<String>? get entering => _entering;

  /// Whether [init] was given [GraphActions].
  bool get hasActions => _actions != null;

  /// Whether a trigger may run an action now: none runs, the working copy is not stale and there is no [error].
  @override
  bool get actionsEnabled => _disabled == null;

  /// The cards of the running action.
  Set<String> get pendingKeys => <String>{
    for (final String key in _running?.pendingKeys ?? const <String>{}) ?_cardKey(key),
  };

  /// The card the running action's reload is anchored on; cleared when that layout lands.
  String? get anchorHint => _anchorHint;

  /// The latest outcome, refusals included; one that comes after [dispose] too.
  ValueListenable<GraphOutcome?> get outcome => _outcome;

  /// Zanshin's own latest operation while it is the op-log head; [undoLast] takes it back.
  GraphOutcome? get undoable => _undoable;

  /// Zanshin's own latest undo while it is the op-log head; [redoLast] takes it back.
  @override
  GraphOutcome? get redoable => _redoable;

  /// The change a menu verb acts on: the selection, else @ (11.13).
  String? get actionTarget =>
      _selected ??
      switch (_layout) {
        final GraphLayout layout => _workingCopyKey(layout),
        null => null,
      };

  GraphDisabledReason? get _disabled => _stale != null
      ? GraphDisabledReason.stale
      : _error != null
      ? GraphDisabledReason.failed
      : _running != null
      ? GraphDisabledReason.busy
      : null;

  bool get _holding => drag.holding || _naming;

  int get _nowMs => _clock().millisecondsSinceEpoch;

  /// One-shot setup for `ViewModelBuilder`'s `init`: reads from [source], runs verbs through [actions] (10.9), takes
  /// "now" from [clock], and sends [mode] and [stacks] (the stored preferences, 10.7), [stackStore]'s toggles (10.17)
  /// and [revset] (the search's shown view, 10.21; null = `revsets.log`) with the first request.
  void init(
    GraphSource source, {
    GraphActions? actions,
    GraphDrops? drops,
    Clock? clock,
    GraphMode mode = GraphMode.free,
    bool stacks = false,
    GraphStackStore? stackStore,
    String? revset,
  }) {
    drag
      ..drops = drops
      // An op-heads event changes the key even while the drag holds the reload.
      ..operationId = (() => '${_layout?.operationId}#$_opHeadsEvents')
      ..shortOf = _shortOf
      ..enabled = (() => actionsEnabled)
      ..run = ((action, origin) => run(action, dropped: origin))
      ..addListener(_releaseReload);
    _revset = revset;
    _mode = mode;
    _stacks = stacks;
    _stackStore = stackStore;
    if (stackStore?.load() case final GraphStackToggles toggles) {
      _expanded.addAll(toggles.expanded);
      _collapsed.addAll(toggles.collapsed);
    }
    stackStore?.addListener(_stacksChanged);
    _source = source;
    _content = GraphContent(source.content);
    _actions = actions;
    _clock = clock ?? DateTime.now;
    _now.value = _nowMs;
    _scheduleTick();
    _events = source.events.listen(_onEvent);
    _requestLayout();
  }

  /// The view's measurement of [workingCopyDirection].
  void setWorkingCopyDirection(GraphDirection? direction) {
    if (!_disposed) {
      _workingCopyDirection.value = direction;
    }
  }

  /// `jj show <commitId>` through the source: the gap callout's hidden parents (Story 10.19).
  Future<ShowEntry> showChange(String commitId) => _source.show(commitId);

  /// "Show in `all()`" of [gap] (Story 10.19): one `show` of its child for the real parents, then one request for
  /// `all()` carrying the parents whose commit the shown layout lacks in `keepOpenKeys`. When it lands, the real parent
  /// (found by its commit id) from which the gap's targets are reached through commits the old layout lacked (for a
  /// Missing edge, the hidden parent) is revealed centred (its stack card while folded), and every commit the gap hid
  /// flashes. A failed `show` issues no request and answers false.
  Future<bool> showGap(GraphGapTarget gap) async {
    final GraphLayout? old = _layout;
    if (old == null) {
      return false;
    }
    final ShowEntry entry;
    try {
      entry = await _source.show(gap.commitId);
    } on ZanshinFfiException catch (error) {
      _log.warning('reading a gap\'s parents failed: ${error.code}');
      return false;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return false;
    }
    if (_disposed) {
      return false;
    }
    // By commit id, as the gap callout lists them: another commit of a parent's change may be shown.
    final Change(:List<String> parents, :List<String> parentCommitIds) = entry.change;
    final hidden = <_HiddenParent>[
      for (var i = 0; i < parents.length; i++)
        if (old.indexOfCommitId(parentCommitIds[i]) == null) (change: parents[i], commit: parentCommitIds[i]),
    ];
    _revset = 'all()'; // l10n-ignore: jj revset
    _recentre = false;
    _gap = (old: old, gap: gap, hidden: hidden);
    _explicit = (key: hidden.firstOrNull?.commit ?? gap.child, alignment: GraphRevealAlignment.centre);
    _requestLayout();
    return true;
  }

  /// Go-to-change (Story 10.6 items 11–12; 10.21 calls it): selects [key], reveals it centred and pulses it; nothing
  /// when the shown layout lacks it or an [error] stands.
  void goTo(String key) {
    final GraphLayout? layout = _layout;
    final int? node = layout?.indexOfKey(key);
    if (node == null || _error != null) {
      return;
    }
    select(key);
    _revealExplicit(key);
    // A folded key pulses once its stack opened (Story 10.17).
    if (layout!.isFolded(node)) {
      _pulseOnLand = key;
    } else {
      _pulse.value = GraphPulse(key, ++_pulseSerial);
    }
  }

  /// Expands the run of [key] (a member's key or the stack's): one request keeping the run's anchor member in place;
  /// the members but the anchor fade in when it lands. The toggle persists (Story 10.17).
  void expandStack(String key) => _toggleStack(key, expand: true);

  /// Collapses the run of [key] (a member's key): one request, the stack taking the anchor member's place; a selection
  /// inside the run clears. The toggle persists (Story 10.17).
  void collapseStack(String key) => _toggleStack(key, expand: false);

  /// Runs `jj edit` on [key] through [run] (a double-click, no confirmation); null when [init] was given no
  /// [GraphActions].
  Future<GraphActionResult?> edit(String key) async => _actions == null ? null : run(GraphEdit(key));

  /// Go-to-change for a key the shown layout lacks: one request for `all()` that selects [key], reveals it and pulses
  /// it when it lands — no re-centre on @. `all()` keys a divergent commit by its commit id and lacks a hidden one,
  /// whose change may have a card: when the landed layout lacks [key] but has [otherKey], that key is the target.
  void goToHidden(String key, {String? otherKey}) {
    _revset = 'all()'; // l10n-ignore: jj revset
    _recentre = false;
    _selected = key;
    _explicit = (key: key, alignment: GraphRevealAlignment.centre);
    _pulseOnLand = key;
    _hiddenGoTo = otherKey == null ? null : (key: key, other: otherKey);
    _requestLayout();
  }

  /// Shows [revset] — null for the effective `revsets.log` — and re-centres on @, or reveals [reveal] instead (the
  /// precedence).
  void setRevset(String? revset, {String? reveal}) {
    _revset = revset;
    _recentre = true;
    if (reveal != null) {
      _explicit = (key: reveal, alignment: GraphRevealAlignment.centre);
    }
    _requestLayout();
  }

  /// Switches the layout mode and re-centres on @.
  void setMode(GraphMode mode) {
    if (mode == _mode) {
      return;
    }
    _mode = mode;
    _recentre = true;
    _requestLayout();
  }

  /// Groups linear runs into stacks, or not, under the anchor (no re-centre on @).
  void setStacks(bool stacks) {
    if (stacks == _stacks) {
      return;
    }
    _stacks = stacks;
    _requestLayout();
  }

  /// Selects [key], or clears the selection.
  void select(String? key) {
    if (key == _selected) {
      return;
    }
    _selected = key;
    _notify();
  }

  /// Reveals [key] (a bookmark pick, go-to-change).
  void revealKey(String key) => _revealExplicit(key);

  /// Scrolls to @ (Go › Working Copy); the selection stays.
  void scrollToWorkingCopy() => _revealExplicit(null);

  /// Scrolls to the selection (Go › Selection); nothing without one.
  void scrollToSelection() {
    final String? selected = _selected;
    if (selected != null) {
      _revealExplicit(selected);
    }
  }

  /// Requests the layout again (10.9 after a mutation).
  void reload() => _requestLayout();

  /// [reload], completing once that request and any queued after it have settled, landed or failed (Story 10.51:
  /// Reload waits for the graph); at once after dispose.
  Future<void> reloaded() {
    if (_disposed) {
      return Future<void>.value();
    }
    final settled = Completer<void>();
    _reloads.add(settled);
    _requestLayout();
    return settled.future;
  }

  /// Whether jj has another operation than the one [layout] showed when this was asked: another program wrote it, or
  /// the snapshot the read takes first. False when jj refuses to name its newest one, and after the project closed.
  Future<bool> behind() async {
    final String? shown = _layout?.operationId;
    final String? head = await _readHead();
    return head != null && head != shown;
  }

  /// Requests again after an [error].
  void retry() => _requestLayout();

  /// Reports [error] as [action]'s refusal, as a run jj refused does, for a read that [action] could not go without.
  void reportRefusal(GraphAction action, ZanshinFfiException error) =>
      _outcome.value = GraphOutcome(action, error: error);

  /// The effective config changed without an operation (item 16): re-reads `logDefaults()` — the default search
  /// follows the new `revsets.log` — and requests under the anchor.
  void configChanged() => _requestLayout();

  /// The card of [id]'s parent when [id] has exactly one parent and it is shown over a direct edge, else null.
  String? onlyDirectParent(String? id) {
    final GraphLayout? layout = _layout;
    final String? key = _cardKey(id);
    final int? node = key == null ? null : layout?.indexOfKey(key);
    if (node == null || layout!.parentCountOf(node) > 1) {
      return null;
    }
    final ({int start, int end}) edges = layout.parentEdges(node);
    return edges.start < edges.end && layout.kindOf(edges.start) == GraphEdgeKind.direct
        ? layout.keyOf(layout.parentOf(edges.start))
        : null;
  }

  /// Sets [now] fresh (the window turned active).
  void refreshNow() => _now.value = _nowMs;

  /// Runs `jj workspace update-stale`, then reloads; a failure is kept as [staleUpdateError]. No Undo is offered.
  Future<void> updateStale() async {
    if (_staleUpdating) {
      return;
    }
    _staleUpdating = true;
    _notify();
    // It usually writes no operation of its own: an undo would take back a foreign one.
    _undoable = _redoable = null;
    try {
      _lastStaleRecovery = await _source.updateStale();
      _staleUpdateError = null;
    } on ZanshinFfiException catch (error) {
      _staleUpdateError = error;
      _log.warning('updating the stale working copy failed: ${error.code}');
      return;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    } finally {
      _staleUpdating = false;
      _staleUpdates.value++;
      _notify();
    }
    _requestLayout();
  }

  /// Runs [action] (Story 10.9) and reloads after it ran; a refusal reloads only for a stale working copy. A drop passes
  /// its ghost's rect as [dropped] (Story 10.10): the landing glides the dropped card, or grows the born one, from it.
  Future<GraphActionResult> run(GraphAction action, {GraphDropOrigin? dropped}) {
    _dropping = dropped;
    return _execute(action);
  }

  /// Undoes [undoable]'s action, when the op-log head is still its operation.
  Future<GraphActionResult> undoLast() async {
    final GraphOutcome? own = _undoable;
    if (_disabled ?? (own == null ? GraphDisabledReason.nothingToUndo : null) case final reason?) {
      return GraphActionDisabled(reason);
    }
    final GraphUndo undo = switch (own!.action) {
      GraphRedo(:final GraphAction of, :final int steps) => GraphUndo(of, steps: steps),
      final GraphAction action => GraphUndo(action),
    };
    return _execute(undo, expectHead: own.result!.newOpId);
  }

  /// Redoes [redoable]'s undo, when the op-log head is still its operation.
  @override
  Future<GraphActionResult> redoLast() async {
    final GraphOutcome? own = _redoable;
    if (_disabled ?? (own == null ? GraphDisabledReason.nothingToUndo : null) case final reason?) {
      return GraphActionDisabled(reason);
    }
    final undo = own!.action as GraphUndo;
    return _execute(GraphRedo(undo.of, steps: undo.steps), expectHead: own.result!.newOpId);
  }

  /// `jj undo` of the last [steps] operations while [head], any one, is still the op-log head; [of] is what it undoes.
  @override
  Future<GraphActionResult> undoOperation(String head, GraphLoggedOperation of, {int steps = 1}) =>
      _execute(GraphUndo(of, steps: steps), expectHead: head);

  /// `jj redo` while [head] is still the op-log head (Story 11.9, an undo the CLI made too); [of] is what it redoes.
  @override
  Future<GraphActionResult> redoOperation(String head, GraphLoggedOperation of) =>
      _execute(GraphRedo(of), expectHead: head);

  /// `jj op restore <operation>` (Story 11.9's Restore to here).
  @override
  Future<GraphActionResult> restoreOperation(Operation operation) => _execute(GraphOpRestore(operation));

  @override
  void dispose() {
    _disposed = true;
    _settleReloads();
    _stackStore?.removeListener(_stacksChanged);
    drag.dispose();
    unawaited(_events?.cancel());
    _tick?.cancel();
    _now.dispose();
    _workingCopyDirection.dispose();
    minimapSource.dispose();
    _pulse.dispose();
    _flash.dispose();
    _content?.dispose();
    // No composer shows a refusal any more.
    _selected = null;
    // The project's kept messages still hold this model: they must not keep its graph.
    _layout = null;
    _transition = null;
    _gap = null;
    super.dispose();
  }

  /// [gap]'s reveal key and flashed keys on [layout].
  (String?, Set<String>) _gapLanding(
    ({GraphLayout old, GraphGapTarget gap, List<_HiddenParent> hidden}) gap,
    GraphLayout layout,
  ) {
    final starts = <int>[for (final _HiddenParent p in gap.hidden) ?layout.indexOfCommitId(p.commit)];
    final Set<int> reached = _gapReached(gap.old, layout, starts);
    final GraphGapTarget target = gap.gap;
    final Set<int> flashed = target.missing ? reached : _gapToTargets(layout, target, reached);
    final int? reveal = starts.where(flashed.contains).firstOrNull ?? starts.firstOrNull;
    final int? place = reveal == null ? null : layout.placeOfKey(layout.keyOf(reveal));
    return (place == null ? null : layout.keyOf(place), <String>{for (final int node in flashed) layout.keyOf(node)});
  }

  void _toggleStack(String key, {required bool expand}) {
    final GraphLayout? layout = _layout;
    final int? node = layout?.indexOfKey(key);
    final int? run = node == null ? null : layout!.runOf(node);
    if (run == null) {
      return;
    }
    final List<int> members = layout!.runMembersOf(run);
    final String oldest = layout.keyOf(members.first);
    final String anchor = graphStackAnchorKey(layout, run);
    // A repeated toggle counts as new (Story 10.37): the store keeps the newest.
    (expand ? _expanded : _collapsed)
      ..remove(oldest)
      ..add(oldest);
    (expand ? _collapsed : _expanded).remove(oldest);
    _stackStore?.save(GraphStackToggles(expanded: <String>{..._expanded}, collapsed: <String>{..._collapsed}));
    _anchorHint = anchor;
    if (expand) {
      _enteringNext = <String>{
        for (final int member in members)
          if (layout.keyOf(member) case final String key when key != anchor) key,
      };
    } else {
      _enteringNext = null;
      final String? selected = _selected;
      if (selected != null && members.any((member) => layout.keyOf(member) == selected)) {
        _selected = null;
        // A request in flight notifies only when it finishes: the inspector closes now.
        _notify();
      }
    }
    _requestLayout();
  }

  // Another writer changed the toggles (the cleanup, Settings' reset, or the store's limit): the graph follows at once.
  void _stacksChanged() {
    final GraphStackToggles stored = _stackStore!.load();
    if (stored == GraphStackToggles(expanded: _expanded, collapsed: _collapsed)) {
      return;
    }
    _expanded
      ..clear()
      ..addAll(stored.expanded);
    _collapsed
      ..clear()
      ..addAll(stored.collapsed);
    _requestLayout();
  }

  void _settleReloads() {
    final settled = List<Completer<void>>.of(_reloads);
    _reloads.clear();
    for (final each in settled) {
      each.complete();
    }
  }

  /// A target key's id as a command shows it.
  String _shortOf(String key) {
    final GraphLayout? layout = _layout;
    final int? node = layout?.indexOfKey(key);
    return node == null ? key : graphShortId(layout!, node);
  }

  /// Runs the held reload once nothing holds it.
  void _releaseReload() {
    if (!_holding && _heldReload) {
      _heldReload = false;
      _requestLayout();
    }
  }

  /// One action: the head check (an undo or redo needs [expectHead] there), the verb, then the outcome.
  Future<GraphActionResult> _execute(GraphAction action, {String? expectHead}) async {
    final GraphActions? actions = _actions;
    if (actions == null) {
      throw StateError('GraphViewModel.init was given no GraphActions');
    }
    final GraphDropOrigin? dropped = _dropping;
    _dropping = null;
    if (_disabled case final reason?) {
      return GraphActionDisabled(reason);
    }
    final ({String? anchor, String? destination}) planned = _plan(action);
    final ({String? anchor, String? destination}) plan = (
      anchor: _cardKey(planned.anchor),
      destination: _cardKey(planned.destination),
    );
    final GraphLayout? before = _layout;
    _running = action;
    _anchorHint = plan.anchor;
    _notify();
    try {
      if (expectHead != null && await actions.headOpId() != expectHead) {
        _undoable = _redoable = null;
        _finish();
        return const GraphActionDisabled(GraphDisabledReason.foreignOperation);
      }
      final AbsorbResult? absorbed = action is GraphAbsorb ? await actions.absorb(action.id) : null;
      final MutationResult result = absorbed == null ? await actions.run(action) : _absorbMutation(absorbed);
      _naming = true;
      final Map<String, ZsChangeId> names = await graphOutcomeNames(
        _source,
        action,
        result,
        before: before,
        destination: plan.destination,
        shortPrefixes: _defaults?.shortPrefixes ?? '',
      );
      return _done(action, result, before: before, plan: plan, absorbed: absorbed, dropped: dropped, names: names);
    } on ZanshinFfiException catch (error) {
      return _refused(action, error);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      _finish();
      return const GraphActionDisabled(GraphDisabledReason.closed);
    } catch (_) {
      // A programming error (an interior NUL, say) must not leave the runner busy forever.
      _finish();
      rethrow;
    }
  }

  /// Ends the run of [action] on the layout [before] that succeeded with [result]: the outcome is published and, when it
  /// wrote an operation, its hints wait for the first layout of that operation ([dropped] when a drop ran it).
  GraphActionDone _done(
    GraphAction action,
    MutationResult result, {
    required GraphLayout? before,
    required ({String? anchor, String? destination}) plan,
    required AbsorbResult? absorbed,
    required GraphDropOrigin? dropped,
    required Map<String, ZsChangeId> names,
  }) {
    _running = null;
    // The request below is the held one.
    _naming = _heldReload = false;
    final GraphOutcome outcome = _succeeded(
      action,
      result,
      wrote: result.committed,
      before: before,
      plan: plan,
      names: names,
      absorbed: absorbed,
    );
    if (outcome.undoable) {
      // Its hints ride with the first layout of a new operation.
      _landing = outcome;
      _landingDrop = dropped;
    }
    _outcome.value = outcome;
    _requestLayout();
    _notify();
    return GraphActionDone(outcome);
  }

  /// Ends the run of [action] that jj refused with [error]; a stale working copy reloads to show it.
  GraphActionRefused _refused(GraphAction action, ZanshinFfiException error) {
    _log.warning('${action.runtimeType} refused: ${error.code}');
    _finish();
    _outcome.value = GraphOutcome(action, error: error);
    if (error.code == 'jj.stale_working_copy') {
      _requestLayout();
    }
    return GraphActionRefused(error);
  }

  /// Ends a run that reloads nothing.
  void _finish() {
    _running = null;
    _anchorHint = null;
    _naming = false;
    _releaseReload();
    _notify();
  }

  /// The anchor (and a squash's destination) of [action], from the layout before it runs.
  ({String? anchor, String? destination}) _plan(GraphAction action) {
    switch (action) {
      case GraphNew(
        :final List<String> parents,
        :final String? revsetTarget,
        :final List<String> insertAfter,
        :final List<String> insertBefore,
      ):
        return (
          anchor: <String>[...parents, ?revsetTarget, ...insertAfter, ...insertBefore].firstOrNull,
          destination: null,
        );
      case GraphRebase(:final List<String> onto, :final List<String> insertAfter, :final List<String> insertBefore):
        return (anchor: <String>[...onto, ...insertAfter, ...insertBefore].firstOrNull, destination: null);
      case GraphDuplicate(:final List<String> onto):
        return (anchor: onto.firstOrNull, destination: null);
      case GraphAbandon(:final List<String> ids):
        return (anchor: _firstParent(ids.firstOrNull), destination: null);
      case GraphAbsorb(:final String id):
        return (anchor: _firstParent(id), destination: null);
      case GraphRevert(:final String id) ||
          GraphCommit(:final String id) ||
          GraphSplit(:final String id) ||
          GraphRestore(:final String id):
        return (anchor: id, destination: null);
      case GraphSquash(:final String? revision, :final List<String> from, :final String? into):
        final GraphLayout? layout = _layout;
        final String? at = layout == null ? null : _workingCopyKey(layout);
        // jj's defaults: `--from` without `--into` goes into @, `-r` (default @) into its parent — a card only when it
        // is the one parent over a direct edge; the first shown ancestor of a hidden parent is not it.
        final String? destination = into ?? (from.isNotEmpty ? at : onlyDirectParent(revision ?? at));
        return (anchor: destination, destination: destination);
      default:
        return (anchor: null, destination: null);
    }
  }

  /// The card [id] names: `@` (what a verb on a divergent working copy runs with) is the working-copy card.
  String? _cardKey(String? id) => switch ((id, _layout)) {
    (graphWorkingCopySymbol, final GraphLayout layout) => _workingCopyKey(layout),
    (graphWorkingCopySymbol, null) => null,
    _ => id,
  };

  /// [id]'s first shown parent.
  String? _firstParent(String? id) {
    final GraphLayout? layout = _layout;
    final String? key = _cardKey(id);
    final int? node = key == null ? null : layout?.indexOfKey(key);
    if (node == null) {
      return null;
    }
    final ({int start, int end}) edges = layout!.parentEdges(node);
    return edges.start < edges.end ? layout.keyOf(layout.parentOf(edges.start)) : null;
  }

  /// The selection, the reveal and the undo state after [action] succeeded on the layout [before]; [wrote] is whether it
  /// wrote an operation, [names] what a toast calls its commits, [absorbed] a [GraphAbsorb]'s own result.
  GraphOutcome _succeeded(
    GraphAction action,
    MutationResult result, {
    required bool wrote,
    required GraphLayout? before,
    required ({String? anchor, String? destination}) plan,
    required Map<String, ZsChangeId> names,
    AbsorbResult? absorbed,
  }) {
    final String? born = result.newChangeIds.firstOrNull;
    final String? selected = _selected;
    // The cases of the two are disjoint: at most one of them moves the selection.
    _followBorn(action, born, selected);
    _followRemoved(action, result, selected, plan: plan, absorbed: absorbed);
    if (born != null &&
        (action is GraphNew || action is GraphRevert || action is GraphCommit || action is GraphDuplicate)) {
      _explicit = (key: born, alignment: GraphRevealAlignment.covered);
    }
    final outcome = GraphOutcome(
      action,
      result: result,
      undoable: wrote,
      anchor: plan.anchor,
      flash: <String>[for (final String key in _flashOf(action, plan, absorbed)) ?_cardKey(key)],
      // Another layout may have landed while the verb ran; [names] go by this one's keys.
      workingCopyKey: before == null ? null : _workingCopyKey(before),
      names: names,
    );
    _recordUndo(action, outcome, wrote: wrote);
    return outcome;
  }

  /// Moves the selection [selected] to the [born] change after a New on it, a Revert or a Commit of it.
  void _followBorn(GraphAction action, String? born, String? selected) {
    switch (action) {
      case GraphNew(:final List<String> parents, :final String? revsetTarget, :final List<String> insertAfter):
        if (born != null &&
            selected != null &&
            <String?>[...parents, revsetTarget, ...insertAfter].map(_cardKey).contains(selected)) {
          _selected = born;
        }
      case GraphRevert():
        // The inspector is open exactly while something is selected: it follows the revert to the born change.
        if (born != null && selected != null) {
          _selected = born;
        }
      case GraphCommit(:final String id):
        // The new @ is the working change now: the inspector follows it.
        if (born != null && selected == _cardKey(id)) {
          _selected = born;
        }
      default:
        break;
    }
  }

  /// Clears or moves the selection [selected] when an Abandon, a Squash or an Absorb removed its change.
  void _followRemoved(
    GraphAction action,
    MutationResult result,
    String? selected, {
    required ({String? anchor, String? destination}) plan,
    required AbsorbResult? absorbed,
  }) {
    switch (action) {
      case GraphAbandon(:final List<String> ids):
        if (ids.map(_cardKey).contains(selected)) {
          _selected = null;
        }
      case GraphSquash():
        if (plan.destination != null && result.abandonedChangeIds.contains(selected)) {
          _selected = plan.destination;
        }
      case GraphAbsorb(:final String id):
        // jj abandoned the emptied source: as after Abandon.
        if (absorbed != null &&
            selected == _cardKey(id) &&
            absorbed.rewrittenChangeIds.isNotEmpty &&
            absorbed.sourceChangeId == null) {
          _selected = null;
        }
      default:
        break;
    }
  }

  /// The undo and redo state after [action], whose [outcome] [wrote] an operation or not.
  void _recordUndo(GraphAction action, GraphOutcome outcome, {required bool wrote}) {
    switch (action) {
      case GraphUndo():
        _undoable = null;
        _redoable = wrote ? outcome : null;
      case GraphRedo():
        _redoable = null;
        _undoable = wrote ? outcome : null;
      default:
        // A verb that wrote nothing leaves the head, and so the last own operation, as it was.
        if (wrote) {
          _undoable = outcome;
          _redoable = null;
        }
    }
  }

  /// The op-log head; null when jj refuses to name it, after the project closed, and without [GraphActions].
  Future<String?> _readHead() async {
    try {
      return await _actions?.headOpId();
    } on ZanshinFfiException catch (error) {
      _log.warning('reading the op-log head failed: ${error.code}');
      return null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  /// Drops [undoable] and [redoable] once the op-log head is no longer their operation.
  Future<void> _checkHead() async {
    final GraphOutcome? undo = _undoable;
    final GraphOutcome? redo = _redoable;
    if (_running != null || (undo == null && redo == null)) {
      return;
    }
    final String? head = await _readHead();
    if (head == null) {
      return;
    }
    var dropped = false;
    if (undo != null && identical(undo, _undoable) && undo.result?.newOpId != head) {
      _undoable = null;
      dropped = true;
    }
    if (redo != null && identical(redo, _redoable) && redo.result?.newOpId != head) {
      _redoable = null;
      dropped = true;
    }
    if (dropped) {
      _notify();
    }
  }

  void _scheduleTick() {
    _tick = Timer(Duration(milliseconds: _minuteMs - _nowMs % _minuteMs), () {
      _now.value = _nowMs;
      _scheduleTick();
    });
  }

  void _onEvent(RepoEvent event) {
    switch (event) {
      case OpHeadsChangedEvent():
        _opHeadsEvents++;
        _watcherDelivered();
        drag.operationChanged();
        _requestLayout();
        unawaited(_checkHead());
      case WorkingCopyHeartbeatEvent():
        // A heartbeat fires on any jj activity, our own reads included: outside the stale state it would double every
        // reload, so it only lifts a stale state — or reads what a failed watcher missed.
        final missed = _degraded != null;
        _watcherDelivered();
        if (_stale != null || missed) {
          _requestLayout();
        }
      case WatchErrorEvent(:final String message):
        _degraded = message;
        _notify();
      case ProgressEvent():
        break;
    }
  }

  /// A watcher event proves the watcher delivers again: live updates are no longer degraded.
  void _watcherDelivered() {
    if (_degraded != null) {
      _degraded = null;
      _notify();
    }
  }

  void _revealExplicit(String? key) {
    final GraphLayout? layout = _layout;
    final int? node = key == null ? null : layout?.indexOfKey(key);
    if (_inFlight || layout == null) {
      _explicit = (key: key, alignment: GraphRevealAlignment.centre);
      // The request in flight was built without a folded key in keepOpenKeys: queue one that keeps it open.
      if (node != null && layout!.isFolded(node)) {
        _requestLayout();
      }
      return;
    }
    if (node != null && layout.isFolded(node)) {
      // Story 10.17: a folded key opens its stack (it rides in keepOpenKeys) and is revealed when that layout lands.
      _explicit = (key: key, alignment: GraphRevealAlignment.centre);
      _requestLayout();
      return;
    }
    final String? target = key ?? _workingCopyKey(layout);
    if (target != null) {
      _reveal = GraphReveal(target, animate: true);
      _notify();
    }
  }

  void _requestLayout() {
    if (_disposed) {
      return;
    }
    if (_holding) {
      // The cards stay where the drag sees them; the reload runs once the drag and its verb are done.
      _heldReload = true;
      return;
    }
    if (_inFlight) {
      _queued = true;
      return;
    }
    unawaited(_run());
  }

  Future<void> _run() async {
    _inFlight = true;
    _queued = false;
    var landed = false;
    _notify();
    try {
      // Re-read with every request (Story 10.21): a config edit writes no operation.
      final LogDefaults? cached = _defaults;
      LogDefaults fresh;
      try {
        fresh = await _source.logDefaults();
      } on ZanshinFfiException catch (error) {
        // Read before: a transient failure keeps the cached defaults.
        if (cached == null) {
          rethrow;
        }
        _log.warning('re-reading logDefaults failed: ${error.code}');
        fresh = cached;
      }
      if (_disposed) {
        return;
      }
      // The default search is the null revset, so it follows `revsets.log`; an explicit one stays as sent.
      _defaults = fresh;
      final GraphRequest request = _request = _build(_defaults!);
      final GraphLoad load = await _source.layout(request);
      if (_showOrHold()) {
        _land(load);
        landed = true;
      }
    } on ZanshinFfiException catch (error) {
      if (_showOrHold()) {
        _fail(error);
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to show.
    } finally {
      _inFlight = false;
      if (_queued) {
        _requestLayout();
      } else {
        _settle(landed: landed);
      }
    }
  }

  /// Ends a request that no newer one follows; [landed] tells whether its layout was shown.
  void _settle({required bool landed}) {
    // A Reload that landed shows the repository as it is, whatever the watcher missed.
    if (landed && _reloads.isNotEmpty) {
      _degraded = null;
    }
    _notify();
    // The [reloaded] callers wait for the held reload.
    if (!_heldReload) {
      _settleReloads();
    }
  }

  /// Whether a result arriving now may show: not after dispose, not when a newer request is queued, and not during a
  /// drag or [_naming] — then it sets the held reload, as for a request asked for meanwhile; their end requests again.
  bool _showOrHold() {
    if (_disposed || _queued) {
      return false;
    }
    if (_holding) {
      _heldReload = true;
    }
    return !_holding;
  }

  GraphRequest _build(LogDefaults defaults) => GraphRequest(
    revset: _revset ?? defaults.log,
    mode: _mode,
    stacks: _stacks,
    expandedKeys: <String>{..._expanded},
    collapsedKeys: <String>{..._collapsed},
    prioritize: defaults.logGraphPrioritize,
    shortPrefixes: defaults.shortPrefixes,
    anchors: defaultGraphAnchors,
    utcOffsetMin: _clock().timeZoneOffset.inMinutes,
    // A hidden parent's key is its change id, or its commit id when it is hidden or divergent. A change id the shown
    // layout keys names another commit of that change.
    keepOpenKeys: <String>{
      ?_selected,
      ?_explicit?.key,
      ?_hiddenGoTo?.other,
      if (_gap case final gap?)
        for (final _HiddenParent p in gap.hidden) ...<String>[
          p.commit,
          if (gap.old.indexOfKey(p.change) == null) p.change,
        ],
    },
  );

  void _land(GraphLoad load) {
    final GraphLayout layout = load.layout;
    _landTransition(_layout, layout);
    _layout = layout;
    _warnings = load.warnings;
    _precondition = load.precondition;
    _revsetError = null;
    _error = null;
    _failedSearch = null;
    _stale = null;
    _followHiddenGoTo(layout);
    _landGap(layout);
    final String? selected = _selected;
    if (selected != null && layout.indexOfKey(selected) == null) {
      _selected = null;
    }
    _landReveal(layout);
    // An expand's members fade in once, with the layout its request brought.
    _entering = _enteringNext;
    _enteringNext = null;
    if (_pulseOnLand case final String key? when layout.indexOfKey(key) != null) {
      _pulse.value = GraphPulse(key, ++_pulseSerial);
    }
    _pulseOnLand = null;
    // A layout landing while the action still runs keeps its anchor for the reload after it.
    if (_running == null) {
      _anchorHint = null;
    }
    _now.value = _nowMs;
  }

  /// The transition from [previous] to [layout]: the running one continued on the same operation, or a new one when a
  /// new operation moves or bears a change; a new operation takes the pending hints either way.
  void _landTransition(GraphLayout? previous, GraphLayout layout) {
    final String? op = layout.operationId;
    final String? was = previous?.operationId;
    final GraphTransition? last = _transition;
    _transition = null;
    if (last != null && op != null && op == was && !_recentre) {
      _transition = GraphTransition.continued(last, layout);
    } else if (previous != null && op != null && was != null && op != was) {
      // A new operation takes the pending hints, whether it animates or not.
      final GraphOutcome? hints = _landing;
      final GraphDropOrigin? dropped = _landingDrop;
      _landing = null;
      _landingDrop = null;
      final String? born = hints?.born.firstOrNull;
      final List<String> flash = hints?.flash ?? const <String>[];
      // It animates when the user did not switch away and something moves or is born (Story 10.20).
      if (!_recentre && (born != null || _moved(previous, layout))) {
        _transition = GraphTransition(
          from: previous,
          to: layout,
          anchor: hints?.anchor,
          born: born,
          flash: <String>{...flash},
          dropped: dropped,
        );
      } else if (flash.isNotEmpty) {
        _flash.value = GraphFlash(<String>{...flash}, ++_flashSerial);
      }
    }
  }

  /// A hidden go-to whose target [layout] has under its other key: the selection, the reveal and the pulse follow.
  void _followHiddenGoTo(GraphLayout layout) {
    if (_hiddenGoTo case (:final String key, :final String other)
        when layout.indexOfKey(key) == null && layout.indexOfKey(other) != null) {
      if (_selected == key) {
        _selected = other;
      }
      if (_explicit?.key == key) {
        _explicit = (key: other, alignment: _explicit!.alignment);
      }
      if (_pulseOnLand == key) {
        _pulseOnLand = other;
      }
    }
    _hiddenGoTo = null;
  }

  /// An opened gap: [layout] reveals its first shown change and flashes the changes it brought.
  void _landGap(GraphLayout layout) {
    if (_gap case final gap?) {
      _gap = null;
      final (String? reveal, Set<String> flashed) = _gapLanding(gap, layout);
      if (reveal != null) {
        _explicit = (key: reveal, alignment: GraphRevealAlignment.centre);
      }
      if (flashed.isNotEmpty) {
        _flash.value = GraphFlash(flashed, ++_flashSerial);
      }
    }
  }

  /// The reveal [layout] asks the canvas for: an explicit one, else @ on a recentre; the change a transition bears is
  /// revealed after its glide instead.
  void _landReveal(GraphLayout layout) {
    final ({String? key, GraphRevealAlignment alignment})? explicit = _explicit;
    final String? workingCopy = _workingCopyKey(layout);
    String? target = explicit != null ? explicit.key ?? workingCopy : (_recentre ? workingCopy : null);
    if (target != null && target == _transition?.born && !_transition!.isContinued) {
      // The canvas reveals it after the glide.
      target = null;
    }
    _reveal = target == null
        ? null
        : GraphReveal(target, alignment: explicit?.alignment ?? GraphRevealAlignment.centre);
    _explicit = null;
    _recentre = false;
  }

  void _fail(ZanshinFfiException error) {
    if (_running == null) {
      _anchorHint = null;
    }
    // A failed expand or go-to must not fade or pulse with a later, unrelated layout.
    _enteringNext = null;
    _pulseOnLand = null;
    _hiddenGoTo = null;
    _gap = null;
    _revsetError = null;
    _error = null;
    _failedSearch = null;
    _stale = null;
    switch (error.code) {
      // `revsets.log-graph-prioritize` goes with every request, so its fault is not that of the request's revset.
      case 'jj.revset_parse_error' || 'jj.revset_resolution_error'
          when error.configFault?.setting != 'revsets.log-graph-prioritize': // l10n-ignore: a jj setting
        _revsetError = error;
        // Nobody opens the search field for a broken `revsets.log`, nor to learn why there is no graph at all: both
        // need the card too.
        if (_revset == null || _layout == null) {
          _failedSearch = _revset;
          _failWith(error);
        }
      case 'jj.stale_working_copy':
        _stale = GraphStale.fromError(error);
      default:
        _failWith(error);
    }
  }

  void _failWith(ZanshinFfiException error) {
    _error = error;
    _log.warning('loading the graph failed: ${error.code}');
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

/// Why the working copy is stale (`jj.stale_working_copy`'s `<cause>`, docs/rust-error-codes.md).
enum GraphStaleCause {
  /// `@` was rewritten by an operation the working copy was never updated to.
  stale,

  /// The repo was loaded at a sibling of the working copy's operation.
  siblingOperation,

  /// The working copy's recorded operation does not exist.
  operationNotFound,
}

/// The project-level stale state (Story 10.5 item 9, 2026-10-16): jj's message for the [cause] and the command its
/// hint names, both as Rust sent them (cli_util.rs:3040-3075 @ v0.46.0).
@immutable
class GraphStale {
  /// A stale state.
  const GraphStale({required this.cause, required this.message, required this.command});

  /// Reads a `jj.stale_working_copy` refusal: the cause from its context's first line
  /// (`<cause>\n<working_copy_op_id>\n<repo_op_id>\n<message>`, docs/rust-error-codes.md; an unknown cause reads as
  /// [GraphStaleCause.stale]), the message from its fourth, the command from the first backticked span of its first
  /// hint.
  factory GraphStale.fromError(ZanshinFfiException error) {
    final List<String> lines = (error.context ?? '').split('\n');
    final String? hint = error.hints.firstOrNull;
    return GraphStale(
      cause: switch (lines.first) {
        'sibling_operation' => GraphStaleCause.siblingOperation,
        'operation_not_found' => GraphStaleCause.operationNotFound,
        _ => GraphStaleCause.stale,
      },
      message: lines.length > 3 ? lines[3] : null,
      command: hint == null ? '' : (RegExp('`([^`]*)`').firstMatch(hint)?.group(1) ?? ''),
    );
  }

  /// The cause.
  final GraphStaleCause cause;

  /// jj's message, null when the error carries none.
  final String? message;

  /// The command jj's hint names, empty when the error has no hint.
  final String command;

  @override
  int get hashCode => Object.hash(cause, message, command);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GraphStale && other.cause == cause && other.message == message && other.command == command;
}

/// Where the working copy lies outside the unobscured area (Story 10.6 item 6).
enum GraphDirection {
  /// Wholly above it.
  up,

  /// Wholly below it.
  down,

  /// Beside it, to the left.
  left,

  /// Beside it, to the right.
  right,
}

/// A go-to's pulse (Story 10.6 item 12): its [key] and a [serial] that tells a repeat onto the same card apart.
@immutable
class GraphPulse {
  /// A pulse on [key].
  const GraphPulse(this.key, this.serial);

  /// The pulsing card's key.
  final String key;

  /// Increases with every go-to.
  final int serial;

  @override
  int get hashCode => Object.hash(key, serial);

  @override
  bool operator ==(Object other) => other is GraphPulse && other.key == key && other.serial == serial;
}

/// One gap's "Show in `all()`" (Story 10.19): the gap's [child] key, its [commitId] (the one `show`), and the shown
/// ancestors its dashed edges reach ([targets]; empty for a Missing edge's stub).
@immutable
class GraphGapTarget {
  /// The gap below [child].
  const GraphGapTarget({required this.child, required this.commitId, this.targets = const <String>[]});

  /// The gap's child (a stack's oldest member, never a stack key).
  final String child;

  /// The child's commit id.
  final String commitId;

  /// The keys of the visible ancestors its dashed edges reach (a stack's newest member, never a stack key); empty
  /// for a Missing edge.
  final List<String> targets;

  /// Whether the gap is a Missing edge's.
  bool get missing => targets.isEmpty;
}

/// A gap reveal's flash (Story 10.19): every commit the gap hid, and a [serial] that tells a repeat apart.
@immutable
class GraphFlash {
  /// A flash of [keys].
  const GraphFlash(this.keys, this.serial);

  /// The flashed keys (a folded member flashes its stack card).
  final Set<String> keys;

  /// Increases with every flash.
  final int serial;

  @override
  int get hashCode => serial.hashCode;

  @override
  bool operator ==(Object other) => other is GraphFlash && other.serial == serial;
}

/// The cap of a gap's flash (Story 10.19): the walk over the hidden commits stops there, so at most this many flash.
const graphGapFlashCap = 10000;

/// The runner the Undo Timeline's actions go through: 10.9's `GraphViewModel` (busy, stale, the expect-head check, the
/// published outcome the toast shows, Zanshin's own undo/redo state). It notifies when any of these change.
abstract interface class UndoTimelineActions implements Listenable {
  /// Whether a trigger may run an action now.
  bool get actionsEnabled;

  /// Why the graph did not load, until it loads again; no action runs meanwhile.
  ZanshinFfiException? get error;

  /// Zanshin's own latest undo while it is the op-log head; [redoLast] takes it back.
  GraphOutcome? get redoable;

  /// `jj undo` while [head] (an id) is still the op-log head; [of] names the operation it takes back.
  Future<GraphActionResult> undoOperation(String head, GraphLoggedOperation of);

  /// `jj redo` of [redoable].
  Future<GraphActionResult> redoLast();

  /// `jj redo` while [head] (an id) is still the op-log head; [of] names the operation it brings back.
  Future<GraphActionResult> redoOperation(String head, GraphLoggedOperation of);

  /// `jj op restore <operation>`.
  Future<GraphActionResult> restoreOperation(Operation operation);
}

/// How a menu names the card [key]: "@" for the working copy, else its change id; a card the graph lacks as [outcome]
/// names it.
ZsChangeId targetName(GraphViewModel model, String key, {GraphOutcome? outcome}) {
  final GraphLayout? layout = model.layout;
  final int? node = layout?.indexOfKey(key);
  return node == null
      ? outcome?.nameOf(key) ?? ZsChangeId(key)
      : node == layout!.workingCopyIndex
      ? const ZsChangeId(graphWorkingCopySymbol)
      : graphChangeId(layout, node);
}
