// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../graph/graph_actions.dart' show jjCommand, remoteBookmarkSymbol;
import 'push_early_rows.dart';
import 'push_outcome.dart';
import 'remote_sync.dart';

final _log = Logger('zanshin.sync');

const _gitRemote = 'git'; // l10n-ignore: jj's remote name

/// Runs a fetch or push with the project's dot on syncing (`ProjectSession.syncing`).
typedef SyncRun = Future<T> Function<T>(AsyncValueGetter<T> run);

/// The project's fetch: `jj git fetch` with the default remotes, or with [remotes] when given.
typedef ProjectFetch = Future<void> Function({List<String>? remotes});

/// The Push sheet's state (DS components/push/PushDialog.prompt.md): exactly the parameters of `jj git push`, from its
/// dry runs' plans. Nothing pushes before [push], and it pushes exactly what is ticked.
///
/// - **Remotes:** chips for every remote; the default ones ([RemoteSync.pushRemotes]) need no flag, any other choice
///   names each chosen remote with `--remote`. The remotes and the bulk modes can be chosen as soon as the remotes are
///   read ([choosable]), as both only change the command; everything else waits for the dry runs ([ready]).
/// - **Early rows** ([earlyRows]) are a preview; the dry runs' rows count. From the opening and from each change of the
///   chosen remotes until all their dry runs have answered, the sheet lists the refs that differ from a chosen remote,
///   read from the bookmarks and the tags. They name the kind of move as far as the lists tell it, carry no choice and
///   no refusal, and the dry runs' rows replace them. Their ticks ([tickOf]) come with the dry run of the mode.
/// - **Rows** are the union of the dry runs bare, `--tracked`, `--all` and `--deleted` for the chosen remotes, keyed by
///   kind and name: bookmarks before tags, each in the order `jj bookmark list` and `jj tag list` print them. The mode's
///   plan is its selection: a row it pushes is ticked, one it skips is not and never changes the command — unless the
///   skip is a commit check the user allowed, which the flag then sends. A hand toggle switches to the custom mode with
///   everything the mode sends and where it sends it, so that it changes its own row only; a row is tickable by hand
///   only while naming it is not refused on any chosen remote ([refusalOn]) and every reason jj refuses its commit for is
///   allowed. A new or a deleted ref is no refusal: the push creates the one and deletes the other.
/// - **Second remotes** ([isSecond]): where a ref is new while it has something to send to another chosen remote, the row
///   alone does not create it: that is a choice of its own ([toggleCreate]), off unless the mode or the user creates it
///   ([goesTo]). Where no chosen remote is one, the row's tick creates the ref wherever it is new. Another choice of
///   remotes, or a new plan, creates nothing the user did not choose, and a row that then goes nowhere loses its tick.
/// - **Tracking** ([tracks]): [push] first tracks what jj would refuse by name: an untracked same-name ref
///   ([PushRef.untracked]) that is equal or behind the local one, and a ref that is to be created on a remote while it
///   tracks another. One the remote is ahead of, or that diverged, cannot be ticked ([blockedOf]) and offers its actions;
///   only a mode starts to send it to another chosen remote, and while the row is not sent, the small checkbox there is
///   off and disabled ([hasCreatePlace], [creatable]).
/// - **Change row:** the selection, else @: `--change <rev>`, or `--named <name>=<rev>` once the generated name is
///   edited; ticking it switches to the custom mode. It is checked like a named ref, by its own dry run.
/// - **Allow chips** set a flag for every commit; it is written while a sent ref or the ticked change needs it.
/// - **Commands** ([requests]): a mode is one push. By hand, the refs that go to the same remotes share one: those that
///   go to every chosen remote come first, with the change.
/// - **Check:** every command is dry-run as it stands ("Checked with --dry-run"); a failure disables Push. Push does
///   not wait for it, as `jj git push` on the console needs no dry run first.
/// - **Push** runs the commands as one push: one progress, one Stop, one result, and none runs after one that did not
///   succeed in full. A full success closes the sheet and reports through `onPushed`, a partial one stays as
///   [PushSheetPhase.done] until [done]. With one command a refusal before the network keeps the sheet ready with jj's
///   text ([pushError]), which a re-plan leaves and the user's next choice or fix-it removes; with several it is a
///   partial push, as is a stop, and [pushAgain] sends the rest. One that would go to other default remotes than shown
///   sends nothing, shows the new ones and counts as failed ([wentElsewhere]).
/// - **Early push:** one pressed while a dry run is out. When jj refuses it or it sends nothing, the sheet plans again,
///   as it has not yet shown what that push would do.
/// - **Stop:** [cancel] while the push runs stops it. Once a single push ended cancelled, the sheet is ready, plans again
///   (signing or tracking before the stop may have written an operation) and keeps [stopped], the remotes it reached,
///   until the next push; [fetchStopped] fetches from them. A push that ends without the cancel was stopped too late and
///   ends as any other.
/// - **Retry** (the leave sheet's): once a push of this sheet failed, every [replanFailed] plans again, also after one
///   whose dry runs failed, which keeps the ticks; the caller pushes.
/// - **Leaving** the project does nothing to the sheet: its dry runs answer their plans as usual, and the push runs on.
class PushSheetModel extends ChangeNotifier {
  /// The sheet over [_sync]; [change] is the change row's target (none without one), `syncing` runs the push with the
  /// project's dot on syncing, [onPushed] hears the results when the sheet finishes, `fetch` is the project's fetch the
  /// Fetch fix-it and [fetchStopped] run, `onPush` gets the remotes of each push as it is sent.
  PushSheetModel({
    required this._sync,
    required this.onPushed,
    required this._fetch,
    this.change,
    this._syncing,
    this._onPush,
  });

  static const _modes = <PushMode>[PushMode.bare, PushMode.tracked, PushMode.all, PushMode.deleted];

  final RemoteSync _sync;
  final SyncRun? _syncing;
  final ProjectFetch _fetch;
  final ValueChanged<List<String>>? _onPush;

  /// The push in flight, which [cancelRunning] cancels. The dry runs are not here: a dry run has no cancel checkpoint
  /// and answers its plan anyway.
  final _running = <NetworkOperation<GitPushResult>>{};

  /// The change row's target.
  final PushChangeTarget? change;

  /// Hears a click that finished, with what each of its pushes that ran answered, in order: at once after a full success,
  /// else at [done] or [replanFailed].
  final ValueChanged<List<GitPushResult>> onPushed;
  final _plans = <PushMode, _Plan>{};

  /// The bulk modes whose dry run answered for [_chosen] while the sheet previews.
  final _answered = <PushMode>{};

  /// The rows ticked by hand, each with what was chosen for single remotes: whether to create the ref there, or, where a
  /// mode left out a ref whose name or commit jj refuses, not to push it there. A remote without an answer follows
  /// [_goes].
  final _custom = <PushRowKey, Map<String, bool>>{};
  final _allow = <PushAllow>{};

  var _remoteNames = const <String>[];
  var _defaults = const <String>[];
  var _chosen = const <String>[];
  var _config = const PushConfig();
  var _rows = const <PushRowKey>[];
  var _early = const <PushEarlyRow>[];

  /// The lines of [_early] by row.
  var _earlyLines = const <PushRowKey, Map<String, PushLine>>{};

  /// The bookmarks and tags as last read, so that a change of the remotes lists its early rows at once: its own read
  /// waits behind the dry runs already sent. Null while they are not read or jj refused them.
  ({List<Bookmark> bookmarks, List<Tag> tags})? _refs;

  /// The local refs in the order of jj's lists; empty while they are not read or jj refused them.
  var _order = const <PushRowKey>[];

  /// Whether the early rows stand in for [_rows]: no plans for [_chosen] were applied yet. [_rows] and [_plans] can then
  /// still be those of the remotes before: the shown command needs their hand-picked names, tracking and allow flags.
  var _previews = true;
  ZanshinFfiException? _planError;
  GitPushResult? _changePlan;
  ZanshinFfiException? _changeError;
  PushMode _mode = PushMode.bare;
  var _changeOn = false;
  String? _name;

  /// Whether the remotes are being read or the plans are out.
  var _loading = true;

  /// Whether the push runs. Apart from [_loading], as plans can answer while the push runs.
  var _pushing = false;
  double? _progress;
  PushOutcome? _outcome;
  ZanshinFfiException? _pushError;

  /// Whether a push of this sheet was refused, failed in part or [wentElsewhere], or one of several was stopped: what the
  /// user pressed may run again ([replanFailed]). It stays set, as a Retry that cannot push leaves no other trace of that
  /// push.
  var _pushHasFailed = false;
  var _wentElsewhere = false;
  var _closing = false;
  var _disposed = false;
  var _planSerial = 0;
  var _checkSerial = 0;

  /// The dry runs [_checks] answer, a push each.
  List<PushRequest>? _checked;
  var _checks = const <_Check>[];
  PushRowKey? _fixing;
  ({PushRowKey key, String text})? _fixError;

  var _fetching = false;

  /// Whether the remotes changed elsewhere while the push ran or its result showed.
  var _reloadDue = false;

  /// The newest [load] while it reads the remotes; null once it read them.
  Object? _reading;

  /// Whether [cancelRunning] ran since the last [push] began.
  var _cancelled = false;

  /// Whether the user stopped the running push ([cancel]); a cancel without it is the project's close.
  var _stopping = false;

  /// The dry runs of the current commands, which [replanFailed] waits for.
  var _checkRun = Future<void>.value();

  List<String>? _stopped;

  /// Every remote's name.
  List<String> get remoteNames => _remoteNames;

  /// The remotes `jj git push` uses without `--remote`.
  List<String> get defaultRemotes => _defaults;

  /// The chosen remotes.
  List<String> get chosen => _chosen;

  /// `revsets.git-sign-on-push`, `revsets.git-push` and `git.push`.
  PushConfig get config => _config;

  /// Where the sheet is. A running push wins over plans that are still out.
  PushSheetPhase get phase {
    if (_pushing) {
      return PushSheetPhase.pushing;
    }
    if (_outcome != null) {
      return PushSheetPhase.done;
    }
    return _loading ? PushSheetPhase.loading : PushSheetPhase.ready;
  }

  /// The mode.
  PushMode get mode => _mode;

  /// The dry runs' rows, bookmarks before tags, each in the order of jj's list; empty until all dry runs for the chosen
  /// remotes have answered.
  List<PushRowKey> get rows => _previews ? const <PushRowKey>[] : _rows;

  /// The preview of [rows] until all dry runs for the chosen remotes have answered; empty afterwards, and when jj refused
  /// to list the bookmarks or the tags.
  List<PushEarlyRow> get earlyRows => _previews ? _early : const <PushEarlyRow>[];

  /// The rows a finished push reports, each pushed ref once, in the order of [rows].
  List<PushRowKey> get resultRows => _inOrder(<PushRowKey>{
    for (final PushRemote remote in _outcome?.remotes ?? const <PushRemote>[])
      for (final PushRef ref in remote.refs)
        if (ref.path == PushPath.push) (kind: ref.kind, name: ref.name),
  });

  /// Why the plans could not be read.
  ZanshinFfiException? get planError => _planError;

  /// Why the change's plan could not be read (a bad generated name, for instance).
  ZanshinFfiException? get changeError => _changeError;

  /// The progress over all pushes in `[0, 1]`, null while unknown.
  double? get progress => _progress;

  /// How the push ended that did not succeed in full.
  PushOutcome? get outcome => _outcome;

  /// A refusal of the last push before the network; null again after a Retry ([replanFailed]), the user's next choice, or
  /// a fix-it without a [fixErrorOf] (a failed Fetch has none: the project's toast reports it).
  ZanshinFfiException? get pushError => _pushError;

  /// Whether the last push sent nothing because jj's default push remotes were no longer the ones the sheet showed.
  bool get wentElsewhere => _wentElsewhere;

  /// The remotes the push the user stopped reached, in its order; empty when it reached none, null without a stop.
  List<String>? get stopped => _stopped;

  /// Whether the sheet leaves; the host keeps it until its exit ends.
  bool get closing => _closing;

  /// The allowed commit checks.
  Set<PushAllow> get allowed => Set<PushAllow>.unmodifiable(_allow);

  /// Whether the change row is ticked.
  bool get changeOn => _changeOn;

  /// The change's bookmark name jj generates (`templates.git_push_bookmark`), from its dry run.
  String? get generatedName => _changePlan?.createdBookmarks.firstOrNull?.name;

  /// The change row's name: the typed one, else the generated one.
  String get changeName => _name ?? generatedName ?? '';

  /// Whether the user typed a name of their own.
  bool get named => _name != null && _name != generatedName;

  /// The row whose fix-it runs; null while none does.
  PushRowKey? get fixing => _fixing;

  /// The change's commit rejection.
  PushCommitRejection? get changeRejection => _changeRefs.map((ref) => ref.rejection).nonNulls.firstOrNull;

  /// Why naming the change is refused, beyond its commit check (jj's text); null when it is not.
  String? get changeRefusal {
    final ZanshinFfiException? error = _changeError;
    if (error != null) {
      return <String>[error.context ?? error.code, ...error.hints].join('\n');
    }
    return _changeRefs.map((ref) => ref.explicitRefusal?.message).nonNulls.firstOrNull;
  }

  /// Whether the change row can be ticked.
  bool get changeTickable => change != null && changeRefusal == null && _allows(changeRejection);

  /// The `--remote` names of a push to every chosen remote; null when they are the default ones, which need no flag.
  List<String>? get remotesArg => _argOf(_chosen);

  /// The pushes the sheet would run, in order.
  List<PushRequest> get requests => <PushRequest>[for (final _Group group in _groups) _requestOf(group, change?.rev)];

  /// The remotes that the [requests] go to, in the order of [chosen].
  List<String> get destinations {
    final List<_Group> groups = _groups;
    return _chosen.where((remote) => groups.any((group) => group.remotes.contains(remote))).toList();
  }

  /// The commands of [requests], a line each, naming the change as the sheet shows it; after a partial push those that
  /// ran.
  String get command => <String>[
    for (final _Group group in _groups.take(_outcome?.started ?? _groups.length))
      _requestOf(group, change?.shown.short()).command,
  ].join('\n');

  /// The tracking [push] runs before its pushes, one `jj bookmark track` / `jj tag track` each, in row order and then in
  /// the order of the remotes. Only rows named by hand: a bulk mode sends what its plan pushes, as the bare flag says.
  List<PushTrack> get tracks => <PushTrack>[
    if (_mode == PushMode.custom)
      for (final PushRowKey key in _rows)
        if (sent(key)) ..._tracksOf(key),
  ];

  /// Whether nothing would be sent. What a bulk mode sends counts only once all plans for the chosen remotes are in;
  /// until then it does not count as empty.
  bool get empty =>
      _chosen.isEmpty ||
      !_changeOn &&
          (_mode == PushMode.custom
              ? !_rows.any((key) => _custom.containsKey(key) && _remotesOf(key).isNotEmpty)
              : !_previews && !_rows.any(sent));

  /// Whether the current commands are not checked yet: a plan or a dry run is still out, or the push runs without one.
  bool get checking => _loading || _outcome == null && !empty && !_isChecked;

  /// The current commands' dry-run failures, jj's text; null when all passed or still run.
  String? get checkError => _errorOf(_currentChecks);

  /// [checkError] of the push that takes the change along, the first one; null while the change stays out of it.
  String? get changeCheckError => _changeOn ? _errorOf(_currentChecks.take(1)) : null;

  /// [checkError] without [changeCheckError].
  String? get refsCheckError => _errorOf(_currentChecks.skip(_changeOn ? 1 : 0));

  /// The chosen remotes that a current command goes to and sends nothing to, while it sends something to another one, from
  /// the dry runs: what the other commands send there does not save that one.
  List<String> get emptyRemotes {
    bool gets(PushRemote remote) => remote.refs.any((ref) => ref.path == PushPath.push);
    final empty = <String>{
      for (final GitPushResult result in _currentResults)
        // With nothing to push anywhere jj pushes nothing and fails nowhere.
        if (result.remotes.any(gets))
          for (final PushRemote remote in result.remotes)
            if (!gets(remote)) remote.name,
    };
    return _chosen.where(empty.contains).toList();
  }

  /// What the pushes would sign and skip, from the current commands' dry runs; null while they are still out, or when
  /// `revsets.git-sign-on-push` does not read.
  PushSignPlan? get signPlan {
    final List<PushSignPlan> plans = _currentResults.map((result) => result.signPlan).nonNulls.toList();
    if (plans.length < 2) {
      return plans.firstOrNull;
    }
    // A commit that two pushes send is signed once.
    List<UnsignedCommit> once(Iterable<UnsignedCommit> commits) => <String, UnsignedCommit>{
      for (final commit in commits) commit.commitId: commit,
    }.values.toList();
    return PushSignPlan(
      toSign: once(plans.expand((plan) => plan.toSign)),
      skipped: once(plans.expand((plan) => plan.skipped)),
    );
  }

  /// Whether Push may run: the remotes are read, something may be sent, the commands' dry runs have reported no refusal,
  /// and no push, fix-it or fetch runs. A dry run that is still out holds nothing.
  bool get canPush =>
      _reading == null &&
      !_pushing &&
      _outcome == null &&
      _fixing == null &&
      !_fetching &&
      !empty &&
      checkError == null;

  /// Whether the project window's fetch runs: Push waits for it, as the push would race the fetch.
  bool get fetching => _fetching;
  set fetching(bool value) {
    if (value != _fetching) {
      _fetching = value;
      _notify();
    }
  }

  /// Whether a remote and a bulk mode can be chosen: the remotes are read, and no push, finished push or fix-it stands.
  /// They only change the command, so they wait for no dry run.
  bool get choosable => _reading == null && !_pushing && _outcome == null && _fixing == null;

  /// Whether a row, the change and Allow take a choice too: all dry runs are in. Only then it is known what jj refuses.
  bool get ready => !_busy;

  bool get _busy => phase != PushSheetPhase.ready || _fixing != null;

  /// The pushes of the current choice. A mode is one, to every chosen remote. By hand, the rows that go to the same
  /// remotes are one, in row order; the one to every chosen remote comes first and takes the change along.
  List<_Group> get _groups {
    if (_mode != PushMode.custom) {
      return <_Group>[(remotes: _chosen, rows: const <PushRowKey>[])];
    }
    final groups = <_Group>[(remotes: _chosen, rows: <PushRowKey>[])];
    for (final PushRowKey key in _rows.where(_custom.containsKey)) {
      final List<String> remotes = _remotesOf(key);
      final _Group? same = groups.where((group) => listEquals(group.remotes, remotes)).firstOrNull;
      if (same != null) {
        same.rows.add(key);
      } else if (remotes.isNotEmpty) {
        groups.add((remotes: remotes, rows: <PushRowKey>[key]));
      }
    }
    return groups.length > 1 && groups.first.rows.isEmpty && !_changeOn ? groups.sublist(1) : groups;
  }

  /// The dry runs that check [requests]: each after the tracking of its rows, whose symbols the bridge tracks in the dry
  /// run's planning transaction, so the check is the push the tracking leads to.
  List<PushRequest> get _dryRuns => <PushRequest>[
    for (final _Group group in _groups)
      _requestOf(group, change?.rev).dryRunTracking(
        bookmarks: <String>[
          for (final PushRowKey key in group.rows)
            if (key.kind == PushRefKind.bookmark) ..._tracksOf(key).map((track) => track.symbol),
        ],
        tags: <String>[
          for (final PushRowKey key in group.rows)
            if (key.kind == PushRefKind.tag) ..._tracksOf(key).map((track) => track.symbol),
        ],
      ),
  ];

  bool get _isChecked => listEquals(_checked, _dryRuns);

  /// The answers of the current commands' dry runs; empty while one is still out.
  List<_Check> get _currentChecks => _isChecked ? _checks : const <_Check>[];

  /// What the current commands' dry runs plan; empty unless every one of them has a plan, as some alone would pass for
  /// the whole.
  List<GitPushResult> get _currentResults {
    final List<GitPushResult> results = _currentChecks.map((check) => check.result).nonNulls.toList();
    return results.length == _currentChecks.length ? results : const <GitPushResult>[];
  }

  Iterable<PushRef> get _changeRefs sync* {
    for (final PushRemote remote in _changePlan?.remotes ?? const <PushRemote>[]) {
      yield* remote.refs;
    }
  }

  /// jj's text for [key]'s failed fix-it; null when its last one did not fail.
  String? fixErrorOf(PushRowKey key) => _fixError?.key == key ? _fixError?.text : null;

  /// Reads the remotes and the config, then the plans. The chosen remotes stay while neither the remotes nor the
  /// defaults changed, else they are the defaults. When jj refuses a read, a sheet with remotes plans with those.
  Future<void> load() async {
    _reloadDue = false;
    final Object read = _reading = Object();
    // A re-plan in flight plans for the remotes read before: it must not make the sheet ready while this reads.
    _planSerial++;
    _loading = true;
    _notify();
    final List<String> names;
    final List<String> defaults;
    final PushConfig config;
    try {
      names = await _sync.remoteNames();
      // Before the defaults: an early push compares `git.push`, so a change between the two reads must look like one.
      config = await _sync.pushConfig();
      defaults = await _sync.pushRemotes();
    } on ZanshinFfiException catch (error) {
      _log.warning('reading the push remotes failed: ${error.code}');
      if (!_endsRead(read)) {
        return;
      }
      if (_remoteNames.isNotEmpty) {
        // Re-plans were dropped for this load: the plans can be older than the chosen remotes or a fix-it.
        await _replan(keepFixError: true, readError: error);
        return;
      }
      _planError = error;
      _loading = false;
      _notify();
      return;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      if (_endsRead(read)) {
        _loading = false;
        _notify();
      }
      return;
    }
    if (!_endsRead(read)) {
      return;
    }
    // Set at once: a load jj refuses half-way leaves the lists the choice was made from.
    _config = config;
    _takeRemotes(names, defaults);
    await _replan(keepFixError: true);
  }

  /// Reads the remotes again ([load]) after they changed elsewhere, also during a re-plan or a fix-it; while the push
  /// runs or its result shows, once the sheet plans again. Nothing while the sheet leaves.
  Future<void> reloadRemotes() async {
    if (_pushing || _outcome != null) {
      _reloadDue = true;
    } else if (!_closing) {
      await load();
    }
  }

  /// Plans again with the chosen remotes, mode and ticks kept, after the graph landed at a new operation or loads again;
  /// a sheet without remotes, whose read jj refused, [load]s. Nothing while the sheet is busy (loading, pushing, done or
  /// fixing) or leaves.
  Future<void> replan() => _busy || _closing
      ? Future<void>.value()
      : _remoteNames.isEmpty
      ? load()
      : _replan();

  /// Chooses [remote] in or out; the last chosen remote stays.
  void toggleRemote(String remote) {
    if (!choosable) {
      return;
    }
    final bool on = _chosen.contains(remote);
    if (on && _chosen.length == 1) {
      return;
    }
    _choose(<String>[
      for (final String name in _remoteNames)
        if (name == remote ? !on : _chosen.contains(name)) name,
    ]);
    _pushError = null;
    unawaited(_replan());
  }

  /// [key]'s row on [remote]: the current mode's plan first, else any plan's; null when no plan moves it there.
  PushRef? refOn(PushRowKey key, String remote) =>
      _plans[_mode]?[key]?[remote] ?? _modes.map((mode) => _plans[mode]?[key]?[remote]).nonNulls.firstOrNull;

  /// The commit check's rejection of [key], when one plan reports it.
  PushCommitRejection? rejectionOf(PushRowKey key) =>
      _modes.expand((mode) => _refsIn(mode, key)).map((ref) => ref.rejection).nonNulls.firstOrNull;

  /// Why jj refuses to push [key] to [remote] by name; null when it does not. Two refusals do not count: a new ref,
  /// which [tracks] makes jj create, and an untracked same-name ref the bridge classified, for [tracks] or [blockedOf].
  PushRefusal? refusalOn(PushRowKey key, String remote) {
    final PushRef? ref = refOn(key, remote);
    final PushRefusal? refusal = ref?.explicitRefusal;
    return refusal == null || refusal.kind == PushRefusalKind.newRemote || ref?.untracked != null ? null : refusal;
  }

  /// The first chosen remote with a [refusalOn] for [key]; null when there is none.
  PushRemoteRefusal? explicitRefusalOf(PushRowKey key) {
    for (final String remote in _chosen) {
      if (refusalOn(key, remote) case final PushRefusal refusal) {
        return (refusal: refusal, remote: remote);
      }
    }
    return null;
  }

  /// How [key]'s untracked same-name ref relates to the local one, per chosen remote that has one (from any plan).
  Map<String, PushUntracked> untrackedOf(PushRowKey key) => <String, PushUntracked>{
    for (final String remote in _chosen) remote: ?refOn(key, remote)?.untracked,
  };

  /// The first chosen remote whose untracked same-name ref of [key] is ahead of the local one or diverged from it:
  /// tracking would push nothing or leave the local ref conflicted, so the row cannot be ticked.
  PushBlock? blockedOf(PushRowKey key) {
    for (final MapEntry<String, PushUntracked>(key: remote, value: untracked) in untrackedOf(key).entries) {
      if (untracked == PushUntracked.remoteAhead || untracked == PushUntracked.diverged) {
        return (untracked: untracked, remote: remote);
      }
    }
    return null;
  }

  /// Whether [remote] is a second remote of [key]: the ref does not exist there yet, while it has something to send to
  /// another chosen remote that has it. Creating it there is a choice of its own ([toggleCreate]).
  bool isSecond(PushRowKey key, String remote) =>
      (_isNew(key, remote) ?? false) && _chosen.any((other) => other != remote && _moves(key, other));

  /// Whether [remote]'s line of [key] has the small checkbox that creates it there: the line of a second remote, and that
  /// of a new one in a row another remote blocks ([blockedOf]). The preview takes both for the same, as only the plans
  /// tell that the other remote is ahead or diverged, and the line must not move with the answer.
  bool hasCreatePlace(PushRowKey key, String remote) =>
      isSecond(key, remote) || ((_isNew(key, remote) ?? false) && blockedOf(key) != null);

  /// Whether [key] can be ticked by hand: jj refuses neither its name nor its commit on a remote the tick sends it to.
  bool tickable(PushRowKey key) =>
      explicitRefusalOf(key) == null &&
      blockedOf(key) == null &&
      _chosen.every((remote) => isSecond(key, remote) || _allows(_rejectionOn(key, remote)));

  /// Whether the user can choose to create [key] on its second remote [remote].
  bool creatable(PushRowKey key, String remote) =>
      goesTo(key, remote) || (sent(key) || tickable(key)) && _allows(_rejectionOn(key, remote));

  /// Whether [key] is sent: ticked by hand, or pushed by the current mode's plan (a skip for an allowed commit check
  /// included).
  bool sent(PushRowKey key) => _mode == PushMode.custom ? _custom.containsKey(key) : _refsIn(_mode, key).any(_sends);

  /// Whether the command sends [key] to [remote], as far as there is something to send.
  bool goesTo(PushRowKey key, String remote) {
    if (_mode == PushMode.custom) {
      return _custom.containsKey(key) && _goes(key, remote);
    }
    final PushRef? ref = _plans[_mode]?[key]?[remote];
    return ref != null && _sends(ref);
  }

  /// Whether the command sends the early row [key]; null until the mode's dry run has answered. A hand-picked set is the
  /// user's own answer and waits for none.
  bool? tickOf(PushRowKey key) => _mode == PushMode.custom
      ? _rows.contains(key) && _custom.containsKey(key)
      : _answered.contains(_mode)
      ? sent(key)
      : null;

  /// Ticks or unticks [key] by hand: the mode turns custom with what it sends. A ticked row goes wherever its ref exists
  /// and is created wherever it is new, but not on a second remote ([isSecond]).
  void toggle(PushRowKey key) {
    if (_busy || (!sent(key) && !tickable(key))) {
      return;
    }
    _toCustom();
    if (_custom.remove(key) == null) {
      _custom[key] = _picksOf(key);
    }
    _chose();
  }

  /// Chooses whether the push creates [key] on its second remote [remote]; choosing it ticks the row too, and a row that
  /// goes nowhere without it is unticked.
  void toggleCreate(PushRowKey key, String remote) {
    final bool on = goesTo(key, remote);
    if (_busy || !on && !creatable(key, remote)) {
      return;
    }
    _toCustom();
    (_custom[key] ??= _picksOf(key))[remote] = !on;
    if (_remotesOf(key).isEmpty) {
      _custom.remove(key);
    }
    _chose();
  }

  /// Chooses a bulk [mode] (or the bare push); the change row unticks, as the modes exclude it.
  void setMode(PushMode mode) {
    if (!choosable || mode == PushMode.custom) {
      return;
    }
    _mode = mode;
    _custom.clear();
    _changeOn = false;
    _chose();
  }

  /// Ticks or unticks the change row; ticking it turns the mode custom.
  void setChange(bool on) {
    if (_busy || (on && !changeTickable)) {
      return;
    }
    if (on) {
      _toCustom();
    }
    _changeOn = on;
    _chose();
  }

  /// The name typed into the change row.
  void setName(String name) {
    // The generated name typed back stays generated, so a re-plan cannot turn it into `--named`.
    _name = name == generatedName ? null : name;
    _chose();
  }

  /// Allows or disallows [allow] for every commit; a disallow takes back what it freed: the creation on a second remote,
  /// the row where its own tick needs it or which goes nowhere without it, and the change.
  void setAllow(PushAllow allow, bool on) {
    if (_busy) {
      return;
    }
    if (on) {
      _allow.add(allow);
    } else {
      _allow.remove(allow);
      _custom.removeWhere((key, picks) {
        bool needs(String remote) => _goes(key, remote) && _needs(_rejectionOn(key, remote), allow);
        _chosen.where((remote) => isSecond(key, remote) && needs(remote)).toList().forEach((r) => picks[r] = false);
        return _chosen.any(needs) || _remotesOf(key).isEmpty;
      });
      _changeOn = _changeOn && (changeTickable || !_needs(changeRejection, allow));
    }
    _chose();
  }

  /// [key]'s "Bring it in": `jj bookmark track <symbol>` (`jj tag track` for a tag), then the sheet re-plans.
  Future<void> track(PushRowKey key, String symbol) => _fix(key, () => _runTrack(key.kind, symbol));

  /// [key]'s "Rename mine…": `jj bookmark rename <name> <newName>`, then the sheet re-plans.
  Future<void> rename(PushRowKey key, String newName) => _fix(key, () => _sync.rename(key.name, newName));

  /// [key]'s Fetch fix-it: the project's fetch (`jj git fetch` with the default remotes or from [remotes], its failure
  /// in the project's toast), then the sheet re-plans.
  Future<void> fetchAndReplan(PushRowKey key, {List<String>? remotes}) => _fix(key, () => _fetch(remotes: remotes));

  /// The stop note's Fetch: the project's fetch from the remotes in [stopped], which plans the sheet again once it ends.
  /// Nothing while the sheet is busy or the stopped push reached no remote.
  Future<void> fetchStopped() async {
    final List<String>? remotes = _stopped;
    if (!_busy && !_fetching && remotes != null && remotes.isNotEmpty) {
      await _fetch(remotes: remotes);
    }
  }

  /// Runs the [tracks], each its own operation, then the [requests] in order, until one does not succeed in full. A full
  /// success finishes the sheet; a partial one shows [PushSheetPhase.done]; a failed track (no push then runs) or, with
  /// one push, a refusal before the network keeps it ready with [pushError] — tracking that ran stays. Commands without
  /// `--remote` run only while jj's default push remotes are the ones the sheet shows; else nothing runs, the push
  /// [wentElsewhere] and the sheet [load]s. An early push that is refused or sends nothing plans again, and `onPushed`
  /// does not hear of it unless the project was left.
  Future<void> push() async {
    if (!canPush) {
      return;
    }
    final List<PushRun> runs = _takeRuns();
    final List<PushTrack> tracks = this.tracks;
    final bool early = checking;
    _pushStarts();
    final results = <GitPushResult>[];
    PushFailure? refusal;
    var tracked = 0;
    var several = false;
    try {
      final bool elsewhere = await _goesElsewhere(runs, early: early);
      _throwIfCancelled();
      if (elsewhere) {
        await _endElsewhere();
        return;
      }
      for (final track in tracks) {
        _throwIfCancelled();
        await _runTrack(track.key.kind, track.symbol);
        tracked++;
      }
      _throwIfCancelled();
      several = runs.length > 1;
      final SyncRun? syncing = _syncing;
      await (syncing == null ? _send(runs, results) : syncing(() => _send(runs, results)));
    } on Object catch (error, stack) {
      refusal = await _notStarted(error, stack, results, several: several, replan: early || tracked > 0);
      if (refusal == null) {
        return;
      }
    }
    await _pushEnded(runs, results, refusal: refusal, early: early);
  }

  /// Gets a push that failed ready to run again (the leave sheet's Retry): leaves [PushSheetPhase.done] or the
  /// refusal, plans again and waits for the command's dry run. True when [push] can run then with a checked command;
  /// false when no push of this sheet failed, one runs, the sheet leaves, Push cannot run (the sheet shows why), failed
  /// dry runs hide a row ticked by hand, another choice replaced the command meanwhile, or the remotes became others
  /// meanwhile and the failure was not that they had ([wentElsewhere]). It pushes nothing itself. Dry runs that fail
  /// leave the choice as it is, for the next call.
  Future<bool> replanFailed() async {
    if (!_pushHasFailed || _pushing || _closing) {
      return false;
    }
    // A push that jj recorded in part reports as Done would, before the new plan replaces it.
    if (_outcome case PushOutcome(:final List<GitPushResult> ran)) {
      onPushed(ran);
      if (ran.firstOrNull?.recorded ?? false) {
        _changeBecomesRow();
      }
      _outcome = null;
      _stopped = null;
    }
    _pushError = null;
    final List<String> remotes = _chosen;
    final PushMode mode = _mode;
    // A load that still reads the remotes would replace a plan for the old ones.
    await (_reading == null && !_reloadDue ? _replan() : load());
    await _checkRun;
    // A push cannot be taken back: it goes to other remotes only after a failure told the user so.
    final bool known = _wentElsewhere || listEquals(remotes, _chosen);
    // Failed dry runs leave no rows, and a tick without its row is not in the command: the rest (the change, say) is
    // not the push that failed.
    return known && _mode == mode && canPush && !checking && _custom.keys.every(_rows.contains);
  }

  /// Push again, after a partial push: plans again ([replanFailed]) and pushes what was not pushed.
  Future<void> pushAgain() async {
    if (await replanFailed()) {
      await push();
    }
  }

  /// Done: closes the sheet after a partial push and reports it.
  void done() {
    final PushOutcome? outcome = _outcome;
    if (phase == PushSheetPhase.done && outcome != null) {
      _finish(outcome.ran);
    }
  }

  /// Cancel and Esc: while the push runs, stops it; after a partial push, [done]; else closes the sheet.
  void cancel() {
    if (phase == PushSheetPhase.pushing) {
      _stopping = true;
      cancelRunning();
      return;
    }
    if (phase == PushSheetPhase.done) {
      done();
      return;
    }
    _closing = true;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    cancelRunning();
    super.dispose();
  }

  /// Cancels the push, also one that still reads the default remotes; the sheet stays usable. The dry runs in flight
  /// answer their plans as usual; after [dispose] the sheet drops them.
  void cancelRunning() {
    _cancelled = true;
    for (final NetworkOperation<GitPushResult> operation in _running.toList()) {
      unawaited(operation.cancel());
    }
  }

  /// Ticks the change's bookmark in place of the change, which went with the first push: once jj recorded that, the
  /// bookmark exists here, and jj refuses to create it again.
  void _changeBecomesRow() {
    final String? name = named ? changeName.trim() : _changeRefs.firstOrNull?.name;
    if (_changeOn && name != null) {
      _custom[(kind: PushRefKind.bookmark, name: name)] = <String, bool>{
        for (final String remote in _chosen) remote: true,
      };
    }
    _changeOn = false;
  }

  /// The push of [group], naming the change as [rev] if it goes with it.
  PushRequest _requestOf(_Group group, String? rev) {
    final bool withChange = rev != null && _takesChange(group);
    final Set<PushAllow> needed = _neededAllows(group);
    return PushRequest(
      remotes: _argOf(group.remotes),
      mode: _mode,
      bookmarks: <String>[
        for (final PushRowKey key in group.rows)
          if (key.kind == PushRefKind.bookmark) key.name,
      ],
      tags: <String>[
        for (final PushRowKey key in group.rows)
          if (key.kind == PushRefKind.tag) key.name,
      ],
      changes: <String>[if (withChange && !named) rev],
      named: <String>[if (withChange && named) '${changeName.trim()}=$rev'],
      allowEmptyDescription: needed.contains(PushAllow.emptyDescription),
      allowPrivate: needed.contains(PushAllow.private),
      allowConflicts: needed.contains(PushAllow.conflicts),
    );
  }

  /// Whether the change goes with [group]: with the push to every chosen remote.
  bool _takesChange(_Group group) => _changeOn && listEquals(group.remotes, _chosen);

  /// The allowed commit checks that [group]'s refs, or the change with it, need: the flags its push writes.
  Set<PushAllow> _neededAllows(_Group group) => <PushAllow>{
    for (final PushCommitRejection? rejection in <PushCommitRejection?>[
      if (_mode == PushMode.custom)
        for (final PushRowKey key in group.rows)
          // Until the plans for the chosen remotes are in, only another remote's may know of it.
          if (_previews) rejectionOf(key) else ...group.remotes.map((remote) => _rejectionOn(key, remote))
      else
        for (final Map<String, PushRef> refs in _plans[_mode]?.values ?? const <Map<String, PushRef>>[])
          ...refs.values.where(_sends).map((ref) => ref.rejection),
      if (_takesChange(group)) changeRejection,
    ])
      ...?rejection?.reasonKinds.map(PushAllow.of).nonNulls,
  }.intersection(_allow);

  /// The `--remote` names of a push to [remotes]; null when they are the default ones.
  List<String>? _argOf(List<String> remotes) => setEquals(remotes.toSet(), _defaults.toSet()) ? null : remotes;

  /// The [requests] as [push] runs them. The ticks that failed plans hide are not in them and go: a Retry must not add
  /// them.
  List<PushRun> _takeRuns() {
    _custom.removeWhere((key, _) => !_rows.contains(key));
    return <PushRun>[
      for (final _Group group in _groups)
        (
          request: _requestOf(group, change?.rev).asPush,
          remotes: group.remotes,
          planned: <String, List<PushRef>>{
            for (final String remote in group.remotes)
              remote: <PushRef>[
                for (final PushRowKey key in group.rows) ?_unsentOn(key, remote),
                if (_takesChange(group)) ..._unsentChangeOn(remote),
              ],
          },
        ),
    ];
  }

  /// What a push sends of the change to [remote], before it ran.
  Iterable<PushRef> _unsentChangeOn(String remote) => (_changePlan?.remotes ?? const <PushRemote>[])
      .where((planned) => planned.name == remote)
      .expand((planned) => planned.refs)
      .map((ref) => unsentRef(ref, name: named ? changeName.trim() : ref.name));

  /// What a push sends of [key] to [remote], before it ran; null when there is nothing to send.
  PushRef? _unsentOn(PushRowKey key, String remote) {
    if (refOn(key, remote) case final PushRef ref) {
      return ref.untracked == PushUntracked.equal ? null : unsentRef(ref);
    }
    final PushLine? line = _earlyLines[key]?[remote];
    return !_previews || line == null || line.from?.commit == line.to?.commit ? null : unsentLine(key, line);
  }

  /// Whether jj would push one of [runs] to other remotes than the sheet shows: without `--remote` it reads `git.push`,
  /// which can change outside the app, and nothing reports that. Reading the default remotes waits behind the dry runs
  /// that are out, so an [early] push compares the config's `git.push` instead.
  // shortcut: an early push misses a default that moved without `git.push` (a remote added or removed by a running jj
  // command); read the remotes' names too once such a read needs no handle.
  Future<bool> _goesElsewhere(List<PushRun> runs, {required bool early}) async =>
      runs.any((run) => run.request.remotes == null) &&
      (early
          ? (await _sync.pushConfig()).gitPush != _config.gitPush
          : !listEquals(_defaults, await _sync.pushRemotes()));

  /// Leaves the pushing state of a push that [wentElsewhere] and shows the remotes it would go to now.
  Future<void> _endElsewhere() async {
    _wentElsewhere = true;
    _pushHasFailed = true;
    _pushing = false;
    await load();
  }

  /// Ends [read]'s reading; false when a newer [load] reads or the sheet is gone: [read] then changes nothing.
  bool _endsRead(Object read) {
    if (!identical(read, _reading) || _disposed) {
      return false;
    }
    _reading = null;
    return true;
  }

  /// Takes the lists a [load] read; the choice becomes the defaults when either changed.
  void _takeRemotes(List<String> names, List<String> defaults) {
    if (listEquals(names, _remoteNames) && listEquals(defaults, _defaults)) {
      return;
    }
    _remoteNames = names;
    _defaults = defaults;
    // A default no remote carries (the implicit `origin`, say) stays: the plan passes no `--remote` and shows jj's
    // refusal, as the CLI's bare `jj git push` would.
    final List<String> next = defaults.every(names.contains) ? names.where(defaults.contains).toList() : defaults;
    if (_previews || !listEquals(_chosen, next)) {
      _choose(next, refsOutdated: true);
    } else {
      _refs = null;
    }
  }

  /// Chooses [remotes] and previews them until their plans are in: the rows and the refusal of the remotes before say
  /// nothing about them. A ticked row creates nothing on a new one that it was not picked for, and one that goes to none
  /// of them loses its tick. With [refsOutdated] the lists read before can miss the refs of a new remote.
  void _choose(List<String> remotes, {bool refsOutdated = false}) {
    _keepPicks(added: remotes.where((remote) => !_chosen.contains(remote)).toList());
    _chosen = remotes;
    _previews = true;
    _planError = null;
    if (refsOutdated) {
      _refs = null;
    }
    _listEarly();
    if (_refs != null) {
      _custom.removeWhere((key, _) => _remotesOf(key).isEmpty);
    }
  }

  /// Writes down a "no" for each second remote that a ticked row was not picked for, and for the [added] remotes of a row
  /// that another remote has: neither other remotes nor a new plan then create it there.
  void _keepPicks({List<String> added = const <String>[]}) => _custom.forEach((key, picks) {
    final bool moves = _chosen.any((remote) => _moves(key, remote));
    for (final remote in <String>[..._chosen.where((remote) => isSecond(key, remote)), if (moves) ...added]) {
      picks.putIfAbsent(remote, () => false);
    }
  });

  /// Lists the early rows of [_chosen] from the refs as last read.
  void _listEarly() {
    _early = switch (_refs) {
      null => const <PushEarlyRow>[],
      (:final List<Bookmark> bookmarks, :final List<Tag> tags) => pushEarlyRows(
        bookmarks: bookmarks,
        tags: tags,
        remotes: _chosen,
      ),
    };
    _earlyLines = <PushRowKey, Map<String, PushLine>>{for (final PushEarlyRow row in _early) row.key: row.lines};
  }

  /// Enters the pushing state: what the last push left goes.
  void _pushStarts() {
    _pushing = true;
    _cancelled = false;
    _stopping = false;
    _stopped = null;
    _progress = null;
    _pushError = null;
    _wentElsewhere = false;
    _notify();
  }

  /// Takes [error], which kept a push from starting after [results]. With [several] pushes it is the failure to show
  /// with what the others did; null once it has ended the push itself: a stop before the first one, a refusal of a
  /// single push or of the tracking before it, or the project's close.
  Future<PushFailure?> _notStarted(
    Object error,
    StackTrace stack,
    List<GitPushResult> results, {
    required bool several,
    required bool replan,
  }) async {
    final bool stopped = _stopping && !_disposed && error is ZanshinFfiException && error.code == 'jj.cancelled';
    if (stopped && results.isEmpty) {
      await _stoppedAt(const <String>[]);
      return null;
    }
    if (!several || _disposed || error is RepoHandleClosedError) {
      // The project closed between two pushes: what ran still joins its messages.
      if (results.isNotEmpty) {
        onPushed(results);
      }
      await _pushFailed(error, stack, replan: replan);
      return null;
    }
    if (!stopped) {
      _logPushFailure(error, stack);
    }
    return _failureOf(error, stopped: stopped);
  }

  /// Leaves the pushing state after [error] with the sheet ready, and plans again when [replan] says that tracking ran
  /// before it or that the push was an early one.
  Future<void> _pushFailed(Object error, StackTrace stack, {required bool replan}) async {
    // Not only jj's refusals: any failure must leave the pushing state. A closed handle leaves it with no error: the
    // project closed.
    final closed = error is RepoHandleClosedError;
    if (!closed) {
      _logPushFailure(error, stack);
      _pushError = error is ZanshinFfiException ? error : ZanshinFfiException('ffi.unknown', '$error');
      _pushHasFailed = true;
    }
    _pushing = false;
    _notify();
    // Tracking that ran stays and changed the plans; the graph's re-plan was dropped while the push ran.
    if ((replan || _reloadDue) && !_disposed && !closed) {
      await (_reloadDue ? load() : _replan());
    }
  }

  /// Ends [runs], whose first ones answered [results]; a [refusal] is why the next one did not start. A full success (or
  /// any end once the project was left) finishes the sheet, the user's stop of a single push leaves it ready, a partial
  /// push shows [PushSheetPhase.done]. An [early] push that sent nothing leaves it ready too: the user has not seen yet
  /// that there is nothing to push.
  Future<void> _pushEnded(
    List<PushRun> runs,
    List<GitPushResult> results, {
    required PushFailure? refusal,
    required bool early,
  }) async {
    final PushFailure? failure = refusal ?? results.last.failure;
    if (early && !_disposed && failure == null && results.every((result) => result.nothingChanged)) {
      _pushing = false;
      _notify();
      await (_reloadDue ? load() : _replan());
      return;
    }
    // Once the project was left nobody presses Done: the results still join its messages.
    if (failure == null || _disposed) {
      _finish(results);
      return;
    }
    final List<String>? reached = _stopping && failure.kind == PushFailureKind.cancelled
        ? (refusal == null ? reachedRemotes(results.last) : const <String>[])
        : null;
    if (runs.length == 1 && reached != null) {
      await _stoppedAt(reached);
      return;
    }
    _outcome = runs.length == 1
        ? PushOutcome.single(results.single)
        : PushOutcome.several(runs, results, refusal: refusal);
    _stopped = reached;
    _pushHasFailed = true;
    _pushing = false;
    _notify();
  }

  /// Runs [runs] in order until one does not succeed in full, and adds each answer to [results].
  Future<void> _send(List<PushRun> runs, List<GitPushResult> results) async {
    for (final (int i, PushRun run) in runs.indexed) {
      _throwIfCancelled();
      final NetworkOperation<GitPushResult> operation = _push(run);
      final StreamSubscription<ProgressEvent> progress = operation.progress.listen((event) {
        _progress = (i + event.progress) / runs.length;
        _notify();
      });
      try {
        results.add(await operation.result);
      } finally {
        unawaited(progress.cancel());
      }
      if (results.last.failure != null) {
        return;
      }
    }
  }

  /// Ends the push with jj's cancel once [cancelRunning] ran, before it takes its next step.
  void _throwIfCancelled() {
    if (_cancelled) {
      throw const ZanshinFfiException('jj.cancelled', 'Cancelled'); // l10n-ignore: jj's text
    }
  }

  /// Leaves the pushing state after the user's stop, with the sheet ready and [stopped] naming the remotes the push
  /// [reached]; plans again, as signing or tracking before the stop may have written an operation.
  Future<void> _stoppedAt(List<String> reached) async {
    _stopped = reached;
    _pushing = false;
    _notify();
    await (_reloadDue ? load() : _replan());
  }

  /// Starts [run], kept in [_running] until it ends, and tells `onPush` its remotes.
  NetworkOperation<GitPushResult> _push(PushRun run) {
    final NetworkOperation<GitPushResult> operation = _sync.push(run.request);
    _running.add(operation);
    operation.result.whenComplete(() => _running.remove(operation)).ignore();
    _onPush?.call(run.remotes);
    return operation;
  }

  /// The chosen remotes a row ticked by hand goes to.
  List<String> _remotesOf(PushRowKey key) => _chosen.where((remote) => _goes(key, remote)).toList();

  /// Whether [key], ticked by hand, goes to [remote]: wherever its ref is, and wherever it is new but on a second
  /// remote, unless [_custom] answers otherwise. A "no" counts while the ref is new there, or nothing tells whether it is,
  /// and while jj refuses its name or its commit there.
  bool _goes(PushRowKey key, String remote) => switch (_custom[key]?[remote]) {
    true => true,
    false => _isNew(key, remote) == false && !_refusedOn(key, remote) && _allows(_rejectionOn(key, remote)),
    null => !isSecond(key, remote),
  };

  /// What ticking [key] creates: its ref wherever it is new but on a second remote.
  Map<String, bool> _picksOf(PushRowKey key) => <String, bool>{
    for (final String remote in _chosen)
      if ((_isNew(key, remote) ?? false) && !isSecond(key, remote)) remote: true,
  };

  /// Whether [key] does not exist on [remote] yet; null while nothing tells. The lists tell it before the plans.
  bool? _isNew(PushRowKey key, String remote) {
    if (_previews && _refs != null) {
      return _earlyLines[key]?[remote]?.kind == PushActionKind.add;
    }
    final PushRef? ref = refOn(key, remote);
    return ref != null
        ? ref.before == null && ref.after != null
        : _previews
        ? null
        : false;
  }

  /// Whether [remote] has [key] and it has something to send there.
  bool _moves(PushRowKey key, String remote) {
    if (_previews && _refs != null) {
      final PushLine? line = _earlyLines[key]?[remote];
      return line?.from != null && line?.to != null && line?.from?.commit != line?.to?.commit;
    }
    final PushRef? ref = refOn(key, remote);
    return ref?.before != null && ref?.after != null;
  }

  /// Whether jj refuses to push [key] to [remote] by name, also after a track.
  bool _refusedOn(PushRowKey key, String remote) =>
      refusalOn(key, remote) != null ||
      switch (refOn(key, remote)?.untracked) {
        PushUntracked.remoteAhead || PushUntracked.diverged => true,
        PushUntracked.equal || PushUntracked.localAhead || null => false,
      };

  /// [key]'s tracking on the remotes it goes to: where an untracked same-name ref is equal to or behind the local one,
  /// and where jj refuses to create the ref by name, as it tracks another remote then.
  Iterable<PushTrack> _tracksOf(PushRowKey key) sync* {
    final List<String> remotes = _remotesOf(key);
    bool merges(String remote) => switch (refOn(key, remote)?.untracked) {
      PushUntracked.equal || PushUntracked.localAhead => true,
      PushUntracked.remoteAhead || PushUntracked.diverged || null => false,
    };
    final bool merging = remotes.any(merges);
    for (final remote in remotes) {
      if (merges(remote) || ((_isNew(key, remote) ?? false) && _refusesNew(key, remote, merging: merging))) {
        yield _track(key, remote);
      }
    }
  }

  /// Whether jj refuses to create [key] on [remote] by name: it tracks another remote, or, when [merging], it does once
  /// the push has tracked that one, and it does not track [remote] itself.
  bool _refusesNew(PushRowKey key, String remote, {required bool merging}) {
    final PushRef? ref = refOn(key, remote);
    if (ref == null) {
      return merging || _tracksAny(key);
    }
    return ref.explicitRefusal?.kind == PushRefusalKind.newRemote ||
        (merging && _plans[PushMode.tracked]?[key]?[remote] == null);
  }

  /// Whether [key] tracks a remote ref, as the lists have it; jj's own `@git` does not count.
  bool _tracksAny(PushRowKey key) => switch (key.kind) {
    PushRefKind.bookmark => (_refs?.bookmarks ?? const <Bookmark>[]).any(
      (row) => switch (row.kind) {
        RemoteBookmark(tracked: true, remoteName: != _gitRemote) => row.name == key.name,
        RemoteBookmark() || LocalBookmark() => false,
      },
    ),
    PushRefKind.tag => (_refs?.tags ?? const <Tag>[]).any(
      (row) => switch (row.kind) {
        RemoteTag(tracked: true, remoteName: != _gitRemote) => row.name == key.name,
        RemoteTag() || LocalTag() => false,
      },
    ),
  };

  /// The commit check's rejection of [key] on [remote], when one plan reports it.
  PushCommitRejection? _rejectionOn(PushRowKey key, String remote) =>
      _modes.map((mode) => _plans[mode]?[key]?[remote]?.rejection).nonNulls.firstOrNull;

  /// Whether the push sends [ref] of its own plan: it does, or an allowed flag makes it.
  bool _sends(PushRef ref) => ref.path == PushPath.push || (ref.rejection != null && _allows(ref.rejection));

  /// Plans again. [keepFixError] keeps a failed fix-it's text: a [load] can plan right after the failure, before
  /// anybody read it. [readError] is why jj refused that [load]'s read, shown unless jj refuses the plans too.
  Future<void> _replan({bool keepFixError = false, ZanshinFfiException? readError}) async {
    final int serial = ++_planSerial;
    _loading = true;
    _answered.clear();
    if (!keepFixError) {
      _fixError = null;
    }
    _notify();
    // All sent together: the lists first, as the early rows must not wait for a dry run, and no early push comes between
    // two of the dry runs.
    final Future<void> listed = _readRefs();
    ({Map<PushMode, _Plan> plans, ZanshinFfiException? error}) modes = (plans: <PushMode, _Plan>{}, error: null);
    ({GitPushResult? plan, ZanshinFfiException? error}) changed = (plan: null, error: null);
    // No chosen remote but the defaults: jj resolves them and refuses when none exists.
    if (_chosen.isNotEmpty || remotesArg == null) {
      final Future<({Map<PushMode, _Plan> plans, ZanshinFfiException? error})> planning = _planModes(serial);
      final Future<({GitPushResult? plan, ZanshinFfiException? error})> change = _planChange();
      modes = await planning;
      changed = await change;
    }
    await listed;
    if (serial != _planSerial || _disposed) {
      return;
    }
    _applyPlans(modes.plans, planError: modes.error ?? readError, changePlan: changed.plan, changeError: changed.error);
    _checked = null;
    _loading = false;
    _changed();
  }

  /// Reads the bookmarks and the tags: the order of the rows, and the early rows while the sheet previews. When jj
  /// refuses one of the lists there are no early rows and the rows keep the plans' order. A read whose plan was replaced
  /// counts too: the lists do not depend on the chosen remotes, and jj answers the reads in the order they were sent.
  Future<void> _readRefs() async {
    final (List<Bookmark>? bookmarks, List<Tag>? tags) = await (
      _listed(_sync.bookmarks()),
      _listed(_sync.tags()),
    ).wait;
    if (_disposed) {
      return;
    }
    final bool refused = bookmarks == null || tags == null;
    _refs = refused ? null : (bookmarks: bookmarks, tags: tags);
    _order = refused ? const <PushRowKey>[] : pushRowOrder(bookmarks: bookmarks, tags: tags);
    if (_previews) {
      _listEarly();
      _notify();
    }
  }

  /// The refs of [list]; null when jj refused it.
  Future<List<T>?> _listed<T>(Future<List<T>> list) async {
    try {
      return await list;
    } on ZanshinFfiException catch (error) {
      _log.warning('listing the refs to push failed: ${error.code}');
      return null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  /// The dry runs of the four bulk modes for the plan [serial] and the chosen remotes, or why they could not be read.
  Future<({Map<PushMode, _Plan> plans, ZanshinFfiException? error})> _planModes(int serial) async {
    final plans = <PushMode, _Plan>{};
    final base = PushRequest(remotes: remotesArg, dryRun: true);
    try {
      final List<_Plan> results = await Future.wait(<Future<_Plan>>[
        for (final PushMode mode in _modes) _planMode(base.inMode(mode), serial),
      ]);
      for (var i = 0; i < _modes.length; i++) {
        plans[_modes[i]] = results[i];
      }
    } on ZanshinFfiException catch (error) {
      _log.warning('planning the push failed: ${error.code}');
      return (plans: plans, error: error);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return (plans: plans, error: null);
    }
    return (plans: plans, error: null);
  }

  /// The [dryRun] of a bulk mode, which ticks the early rows as soon as it answers the plan [serial].
  Future<_Plan> _planMode(PushRequest dryRun, int serial) async {
    final _Plan plan = _byRow(await _sync.push(dryRun).result);
    if (_previews && serial == _planSerial && !_disposed) {
      _plans[dryRun.mode] = plan;
      _answered.add(dryRun.mode);
      _notify();
    }
    return plan;
  }

  /// The change row's dry run, or why it could not be read; neither without a change row.
  Future<({GitPushResult? plan, ZanshinFfiException? error})> _planChange() async {
    final PushChangeTarget? target = change;
    if (target == null) {
      return (plan: null, error: null);
    }
    try {
      final GitPushResult plan = await _sync
          .push(PushRequest(remotes: remotesArg, mode: PushMode.custom, changes: <String>[target.rev], dryRun: true))
          .result;
      return (plan: plan, error: null);
    } on ZanshinFfiException catch (error) {
      return (plan: null, error: error);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return (plan: null, error: null);
    }
  }

  /// Takes the new [plans] and the change row's plan, and derives the rows from the plans; ticks of rows that left, or
  /// that have nothing left to send to a remote they go to, go. Without plans the rows are unknown, not gone: every tick
  /// stays for the next ones.
  void _applyPlans(
    Map<PushMode, _Plan> plans, {
    required ZanshinFfiException? planError,
    required GitPushResult? changePlan,
    required ZanshinFfiException? changeError,
  }) {
    _keepPicks();
    _plans
      ..clear()
      ..addAll(plans);
    _planError = planError;
    _changePlan = changePlan;
    _changeError = changeError;
    _previews = false;
    _rows = _inOrder(<PushRowKey>{for (final PushMode mode in _modes) ...?_plans[mode]?.keys});
    if (plans.isNotEmpty) {
      _custom.removeWhere((key, _) => !_remotesOf(key).any((remote) => refOn(key, remote) != null));
    }
  }

  /// [keys] as the window lists them: bookmarks before tags, each in the order of jj's list, and then those the list
  /// does not have, in their own order.
  List<PushRowKey> _inOrder(Set<PushRowKey> keys) => <PushRowKey>[
    for (final PushRefKind kind in PushRefKind.values)
      for (final PushRowKey key in <PushRowKey>{..._order.where(keys.contains), ...keys})
        if (key.kind == kind) key,
  ];

  /// [key]'s refs in the plan of [mode], on every remote.
  Iterable<PushRef> _refsIn(PushMode mode, PushRowKey key) => _plans[mode]?[key]?.values ?? const <PushRef>[];

  bool _allows(PushCommitRejection? rejection) =>
      rejection == null || rejection.reasonKinds.every((reason) => _allow.contains(PushAllow.of(reason)));

  bool _needs(PushCommitRejection? rejection, PushAllow allow) =>
      rejection != null && rejection.reasonKinds.any((reason) => PushAllow.of(reason) == allow);

  /// Turns the mode into the custom one with every row it sends, also one that could not be ticked by hand. Where a ref is
  /// new, or jj refuses its name or its commit, the row does what the mode does; where the mode only leaves it out, it
  /// goes there too.
  void _toCustom() {
    if (_mode == PushMode.custom) {
      return;
    }
    final ticked = <PushRowKey, Map<String, bool>>{
      for (final PushRowKey key in _rows)
        if (sent(key))
          key: <String, bool>{
            for (final String remote in _chosen)
              if ((_isNew(key, remote) ?? false) || _refusedOn(key, remote) || !_allows(_rejectionOn(key, remote)))
                remote: goesTo(key, remote),
          },
    };
    _mode = PushMode.custom;
    _custom
      ..clear()
      ..addAll(ticked);
  }

  Future<void> _runTrack(PushRefKind kind, String symbol) => switch (kind) {
    PushRefKind.bookmark => _sync.track(<String>[symbol]),
    PushRefKind.tag => _sync.trackTags(<String>[symbol]),
  };

  /// Logs a failed push by what failed, not its text; a failure that is not jj's is a bug, logged with its stack.
  void _logPushFailure(Object error, StackTrace stack) => error is ZanshinFfiException
      ? _log.warning('the push failed: ${error.code}')
      : _log.warning('the push failed: ${error.runtimeType}', null, stack);

  /// Runs [key]'s fix-it, then re-plans. A re-plan in flight does not refuse it: the fix-it's own re-plan supersedes
  /// that one. Refused while the push runs, after it, and while another fix-it runs.
  Future<void> _fix(PushRowKey key, AsyncCallback run) async {
    if (_pushing || _outcome != null || _fixing != null) {
      return;
    }
    _fixing = key;
    _fixError = null;
    _notify();
    try {
      await run();
      _pushError = null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    } on Object catch (error) {
      // The sheet runs fix-its unawaited: every failure lands on the row, none escapes to the zone.
      final String text = error is ZanshinFfiException
          ? <String>[error.context ?? error.code, ...error.hints].join('\n')
          : '$error';
      _log.warning('a push fix-it failed: ${error is ZanshinFfiException ? error.code : error.runtimeType}');
      _fixError = (key: key, text: text);
      return;
    } finally {
      _fixing = null;
      _notify();
    }
    // A load that still reads the remotes plans once it read them.
    if (!_disposed && _reading == null) {
      await _replan();
    }
  }

  /// Ends a choice of the user: jj's text of the push before is not about it.
  void _chose() {
    _pushError = null;
    _changed();
  }

  void _changed() {
    _recheck();
    _notify();
  }

  void _recheck() {
    if (phase != PushSheetPhase.ready || empty) {
      return;
    }
    // Also for a command already checked: a check still out is then of another one and must not replace its result.
    final int serial = ++_checkSerial;
    final List<PushRequest> dry = _dryRuns;
    if (listEquals(dry, _checked)) {
      return;
    }
    _checkRun = () async {
      final List<_Check> checks = await dry.map(_check).toList().wait;
      if (serial != _checkSerial || _disposed) {
        return;
      }
      _checked = dry;
      _checks = checks;
      _notify();
    }();
  }

  /// What jj says of [dryRun]: neither a result nor an error once the project closed.
  Future<_Check> _check(PushRequest dryRun) async {
    try {
      final GitPushResult result = await _sync.push(dryRun).result;
      final PushFailure? failure = result.failure;
      return (result: result, error: failure == null ? null : <String>[failure.message, ?failure.hint].join('\n'));
    } on ZanshinFfiException catch (error) {
      return (result: null, error: <String>[error.context ?? error.code, ...error.hints].join('\n'));
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return (result: null, error: null);
    }
  }

  /// The texts of the failed [checks], each once; null when none failed.
  String? _errorOf(Iterable<_Check> checks) {
    final errors = <String>{for (final _Check check in checks) ?check.error};
    return errors.isEmpty ? null : errors.join('\n');
  }

  void _finish(List<GitPushResult> results) {
    onPushed(results);
    _closing = true;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

/// A commit check jj lets a flag override (`push.rs:188-202` @ v0.46.0).
enum PushAllow {
  /// `--allow-empty-description`.
  emptyDescription('--allow-empty-description'), // l10n-ignore: jj flag

  /// `--allow-private`.
  private('--allow-private'), // l10n-ignore: jj flag

  /// `--allow-conflicts`.
  conflicts('--allow-conflicts'); // l10n-ignore: jj flag

  const PushAllow(this.flag);

  /// The flag for [reason], or null when no flag overrides it (no author and/or committer).
  static PushAllow? of(PushRejectReason reason) => switch (reason) {
    PushRejectReason.noDescription => emptyDescription,
    PushRejectReason.private => private,
    PushRejectReason.conflicts => conflicts,
    PushRejectReason.noAuthor => null,
  };

  /// The flag.
  final String flag;
}

/// A row of the Push sheet: a bookmark or tag by name.
typedef PushRowKey = ({PushRefKind kind, String name});

/// A refusal with the remote whose plan reports it (the remote a fix-it acts on).
typedef PushRemoteRefusal = ({PushRefusal refusal, String remote});

/// An untracked same-name ref that blocks a row, with its remote.
typedef PushBlock = ({PushUntracked untracked, String remote});

/// One tracking the push runs first: the row, its remote, the `NAME@REMOTE` symbol, and the command the footer shows
/// for it.
typedef PushTrack = ({PushRowKey key, String remote, String symbol, String command});

/// The remotes [result] reached, in its order: git finished for them, or ran for them until a failure or a cancel
/// killed it — such a remote may have taken refs.
List<String> reachedRemotes(GitPushResult result) => <String>[
  for (final PushRemote remote in result.remotes)
    if (remote.finished || remote.error != null) remote.name,
];

/// A mode's plan: what it says of each row, per remote.
typedef _Plan = Map<PushRowKey, Map<String, PushRef>>;

/// One push of the command: its remotes and the rows ticked by hand that it names.
typedef _Group = ({List<String> remotes, List<PushRowKey> rows});

/// What the dry run of one push answered: its plan, or jj's text about why it fails, or both.
typedef _Check = ({GitPushResult? result, String? error});

_Plan _byRow(GitPushResult result) {
  final plan = <PushRowKey, Map<String, PushRef>>{};
  for (final PushRemote remote in result.remotes) {
    for (final PushRef ref in remote.refs) {
      (plan[(kind: ref.kind, name: ref.name)] ??= <String, PushRef>{})[remote.name] = ref;
    }
  }
  return plan;
}

/// Why a push did not start: jj's refusal [error], or the user's stop before it.
PushFailure _failureOf(Object error, {required bool stopped}) => switch (error) {
  ZanshinFfiException(:final String code, :final String? context, :final List<String> hints) => PushFailure(
    kind: stopped ? PushFailureKind.cancelled : PushFailureKind.pushError,
    message: context ?? code,
    hint: hints.isEmpty ? null : hints.join('\n'),
  ),
  _ => PushFailure(kind: PushFailureKind.pushError, message: '$error'),
};

PushTrack _track(PushRowKey key, String remote) {
  final String symbol = remoteBookmarkSymbol(key.name, remote);
  return (
    key: key,
    remote: remote,
    symbol: symbol,
    command: jjCommand(<String>[key.kind.name, 'track', symbol]), // l10n-ignore: jj command
  );
}

/// Where the Push sheet is.
enum PushSheetPhase {
  /// The remotes are being read, or the plans are out: once the remotes are in, they and the bulk modes can be chosen and
  /// Push can run; nothing else can be chosen.
  loading,

  /// The user chooses.
  ready,

  /// The push runs.
  pushing,

  /// The push failed in part, or one of several pushes failed or was stopped; the sheet shows what happened.
  done,
}

/// The change row's target: what the push runs with, `rev` (`@`, else the card's key), and the id the window shows for
/// it, `shown`: `/n` moves when the change is edited, so it never runs.
typedef PushChangeTarget = ({ZsChangeId shown, String rev});
