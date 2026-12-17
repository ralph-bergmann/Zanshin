// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../graph/graph_actions.dart' show jjCommand, remoteBookmarkSymbol;
import 'push_early_rows.dart';
import 'remote_sync.dart';

final _log = Logger('zanshin.sync');

/// Runs a fetch or push with the project's dot on syncing (`ProjectSession.syncing`).
typedef SyncRun = Future<T> Function<T>(AsyncValueGetter<T> run);

/// The project's fetch: `jj git fetch` with the default remotes, or with [remotes] when given.
typedef ProjectFetch = Future<void> Function({List<String>? remotes});

/// The Push sheet's state (DS components/push/PushDialog.prompt.md): exactly the parameters of `jj git push`, from its
/// dry runs' plans. Nothing pushes before [push].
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
///   plan is its selection: a row it pushes is ticked, one it skips shows "skipped" with jj's reason and hint and never
///   changes the command — unless the skip is a commit check the user allowed, which the flag then sends. A hand toggle
///   switches to the custom mode with the ticked set; a row is tickable by hand only while naming it is not refused on
///   any chosen remote ([PushRef.explicitRefusal]) and every reason jj refuses its commit for is allowed. A new remote
///   ref is no refusal: `--bookmark` / `--tag` tracks it.
/// - **Untracked same-name refs** ([PushRef.untracked]): one that is equal or behind the local ref ticks, and [push]
///   tracks it first ([tracks], one `jj bookmark track` / `jj tag track` per remote); one the remote is ahead of, or
///   that diverged, cannot be ticked ([blockedOf]) and offers its actions.
/// - **Change row:** the selection, else @: `--change <rev>`, or `--named <name>=<rev>` once the generated name is
///   edited; ticking it switches to the custom mode. It is checked like a named ref, by its own dry run.
/// - **Allow chips** set a flag for every commit; it is written while a sent ref or the ticked change needs it.
/// - **Check:** every command is dry-run as it stands ("Checked with --dry-run"); its failure disables Push. Push does
///   not wait for it, as `jj git push` on the console needs no dry run first.
/// - **Push** runs the command; a full success closes the sheet and reports through `onPushed`, a partial one stays as
///   [PushSheetPhase.done] until [done]. A refusal before the network keeps the sheet ready with jj's text ([pushError]),
///   which a re-plan leaves and the user's next choice or fix-it removes. One that would go to other default remotes than
///   shown sends nothing, shows the new ones and counts as failed ([wentElsewhere]).
/// - **Early push:** one pressed while a dry run is out. When jj refuses it or it sends nothing, the sheet plans again,
///   as it has not yet shown what that push would do.
/// - **Stop:** [cancel] while the push runs stops it. Once it ended cancelled, the sheet is ready, plans again (signing
///   or tracking before the stop may have written an operation) and keeps [stopped], the remotes it reached, until the
///   next push; [fetchStopped] fetches from them. A push that ends without the cancel was stopped too late and ends as
///   any other.
/// - **Retry** (the leave sheet's): once a push of this sheet failed, every [replanFailed] plans again, also after one
///   whose dry runs failed, which keeps the ticks; the caller pushes.
/// - **Leaving** the project does nothing to the sheet: its dry runs answer their plans as usual, and the push runs on.
class PushSheetModel extends ChangeNotifier {
  /// The sheet over [_sync]; [change] is the change row's target (none without one), `syncing` runs the push with the
  /// project's dot on syncing, [onPushed] hears the push's result when the sheet finishes, `fetch` is the project's
  /// fetch the Fetch fix-it and [fetchStopped] run, `onPush` gets the remotes of each push as it is sent.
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

  /// Hears a push that finished: at once after a full success, else at [done].
  final ValueChanged<GitPushResult> onPushed;
  final _plans = <PushMode, GitPushResult>{};

  /// The bulk modes whose dry run answered for [_chosen] while the sheet previews.
  final _answered = <PushMode>{};
  final _custom = <PushRowKey>{};
  final _allow = <PushAllow>{};

  var _remoteNames = const <String>[];
  var _defaults = const <String>[];
  var _chosen = const <String>[];
  var _config = const PushConfig();
  var _rows = const <PushRowKey>[];
  var _early = const <PushEarlyRow>[];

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
  GitPushResult? _result;
  ZanshinFfiException? _pushError;

  /// Whether a push of this sheet was refused, failed in part or [wentElsewhere]: what the user pressed may run again
  /// ([replanFailed]). It stays set, as a Retry that cannot push leaves no other trace of that push.
  var _pushHasFailed = false;
  var _wentElsewhere = false;
  var _closing = false;
  var _disposed = false;
  var _planSerial = 0;
  var _checkSerial = 0;
  PushRequest? _checked;
  GitPushResult? _checkResult;
  String? _checkError;
  PushRowKey? _fixing;
  ({PushRowKey key, String text})? _fixError;

  var _fetching = false;

  /// Whether the remotes changed elsewhere while the push ran.
  var _reloadDue = false;

  /// The newest [load] while it reads the remotes; null once it read them.
  Object? _reading;

  /// Whether [cancelRunning] ran since the last [push] began.
  var _cancelled = false;

  /// Whether the user stopped the running push ([cancel]); a cancel without it is the project's close.
  var _stopping = false;

  /// The dry run of the current command, which [replanFailed] waits for.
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
    if (_result != null) {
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
    for (final PushRemote remote in _result?.remotes ?? const <PushRemote>[])
      for (final PushRef ref in remote.refs)
        if (ref.path == PushPath.push) (kind: ref.kind, name: ref.name),
  });

  /// Why the plans could not be read.
  ZanshinFfiException? get planError => _planError;

  /// Why the change's plan could not be read (a bad generated name, for instance).
  ZanshinFfiException? get changeError => _changeError;

  /// The push's progress in `[0, 1]`, null while unknown.
  double? get progress => _progress;

  /// The result of a push that failed in part.
  GitPushResult? get result => _result;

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

  /// The push the sheet would run.
  PushRequest get request => _requestOf(change?.rev);

  /// [request]'s command, naming the change as the sheet shows it.
  String get command => _requestOf(change?.shown.short()).command;

  /// The tracking [push] runs before the push: for each sent row, every remote whose same-name ref it does not track
  /// and that is equal to or behind the local ref — one `jj bookmark track` / `jj tag track` each, in row order. Only
  /// rows named by hand: a bulk mode sends what its plan pushes, as the bare flag says.
  List<PushTrack> get tracks => <PushTrack>[
    if (_mode == PushMode.custom)
      for (final PushRowKey key in _rows)
        if (sent(key)) ..._tracksOf(key),
  ];

  /// Whether nothing would be sent. What a bulk mode sends counts only once all plans for the chosen remotes are in;
  /// until then it does not count as empty.
  bool get empty => _chosen.isEmpty || !_changeOn && !_rows.any(sent) && (_mode == PushMode.custom || !_previews);

  /// Whether the current command is not checked yet: a plan or its dry run is still out, or its push runs without one.
  bool get checking => _loading || _result == null && !empty && _checked != _dryRun;

  /// The current command's dry-run failure, jj's text; null when it passed or still runs.
  String? get checkError => _checked == _dryRun ? _checkError : null;

  /// The chosen remotes the current command sends nothing to, from its dry run (I4); empty with one remote.
  List<String> get emptyRemotes {
    final GitPushResult? result = _currentCheck;
    if (result == null || _chosen.length < 2) {
      return const <String>[];
    }
    final empty = <String>[
      for (final PushRemote remote in result.remotes)
        if (!remote.refs.any((ref) => ref.path == PushPath.push)) remote.name,
    ];
    // With nothing to push anywhere jj pushes nothing and fails nowhere.
    return empty.length == result.remotes.length ? const <String>[] : empty;
  }

  /// What the push would sign and skip, from the current command's dry run; null while it is still out, or when
  /// `revsets.git-sign-on-push` does not read.
  PushSignPlan? get signPlan => _currentCheck?.signPlan;

  /// Whether Push may run: the remotes are read, something may be sent, the command's dry run has reported no refusal,
  /// and no push, fix-it or fetch runs. A dry run that is still out holds nothing.
  bool get canPush =>
      _reading == null && !_pushing && _result == null && _fixing == null && !_fetching && !empty && checkError == null;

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
  bool get choosable => _reading == null && !_pushing && _result == null && _fixing == null;

  /// Whether a row, the change and Allow take a choice too: all dry runs are in. Only then it is known what jj refuses.
  bool get ready => !_busy;

  bool get _busy => phase != PushSheetPhase.ready || _fixing != null;

  /// The allowed commit checks a sent row or the ticked change needs: the flags [request] writes.
  Set<PushAllow> get _neededAllows => <PushAllow>{
    for (final PushRowKey key in <PushRowKey>{
      ..._rows.where(sent),
      for (final PushEarlyRow row in earlyRows)
        if (tickOf(row.key) ?? false) row.key,
    })
      ...?rejectionOf(key)?.reasonKinds.map(PushAllow.of).nonNulls,
    if (_changeOn) ...?changeRejection?.reasonKinds.map(PushAllow.of).nonNulls,
  }.intersection(_allow);

  List<String>? get _remotesArg => setEquals(_chosen.toSet(), _defaults.toSet()) ? null : _chosen;

  Iterable<PushRef> get _changeRefs sync* {
    for (final PushRemote remote in _changePlan?.remotes ?? const <PushRemote>[]) {
      yield* remote.refs;
    }
  }

  /// The dry run that checks the current command: the request after the [tracks] — the bridge tracks their symbols in
  /// the dry run's planning transaction, so the check is the push the tracking leads to.
  PushRequest get _dryRun {
    final List<PushTrack> tracks = this.tracks;
    return request.dryRunTracking(
      bookmarks: <String>[
        for (final PushTrack track in tracks)
          if (track.key.kind == PushRefKind.bookmark) track.symbol,
      ],
      tags: <String>[
        for (final PushTrack track in tracks)
          if (track.key.kind == PushRefKind.tag) track.symbol,
      ],
    );
  }

  GitPushResult? get _currentCheck => _checked == _dryRun ? _checkResult : null;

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
  /// runs, once it ended and left the sheet ready. Nothing while the sheet leaves.
  Future<void> reloadRemotes() async {
    if (_pushing) {
      _reloadDue = true;
    } else if (_result == null && !_closing) {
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
    _chosen = <String>[
      for (final String name in _remoteNames)
        if (name == remote ? !on : _chosen.contains(name)) name,
    ];
    _preview();
    _pushError = null;
    unawaited(_replan());
  }

  /// [key]'s row on [remote]: the current mode's plan first, else any plan's; null when no plan moves it there.
  PushRef? refOn(PushRowKey key, String remote) {
    final PushRef? own = _mode == PushMode.custom ? null : _refsIn(_plans[_mode], key, remote: remote).firstOrNull;
    return own ?? _modes.map((mode) => _refsIn(_plans[mode], key, remote: remote).firstOrNull).nonNulls.firstOrNull;
  }

  /// The skip refusal of [key] on [remote] in the current bulk mode, when its plan skips it — but not a new remote ref
  /// (naming it pushes it) or an untracked same-name ref the bridge classified (its own note says what happens).
  PushRefusal? skippedOn(PushRowKey key, String remote) {
    if (_mode == PushMode.custom) {
      return null;
    }
    final PushRef? ref = _refsIn(_plans[_mode], key, remote: remote).firstOrNull;
    final PushRefusal? refusal = ref != null && ref.path != PushPath.push && !sent(key) ? ref.refusal : null;
    return refusal == null || refusal.kind == PushRefusalKind.newRemote || _classified(ref!, refusal) ? null : refusal;
  }

  /// The commit check's rejection of [key], when one plan reports it.
  PushCommitRejection? rejectionOf(PushRowKey key) => _allRefs(key).map((ref) => ref.rejection).nonNulls.firstOrNull;

  /// Why naming [key] by hand is refused on a chosen remote, with that remote; null when it is not. An untracked
  /// same-name ref the bridge classified is no refusal here: [tracks] and [blockedOf] handle it.
  PushRemoteRefusal? explicitRefusalOf(PushRowKey key) {
    for (final PushMode mode in _modes) {
      for (final PushRemote remote in _plans[mode]?.remotes ?? const <PushRemote>[]) {
        for (final PushRef ref in remote.refs) {
          final PushRefusal? refusal = ref.explicitRefusal;
          if (ref.kind == key.kind && ref.name == key.name && refusal != null && !_classified(ref, refusal)) {
            return (refusal: refusal, remote: remote.name);
          }
        }
      }
    }
    return null;
  }

  /// How [key]'s untracked same-name ref relates to the local one, per chosen remote that has one (from any plan).
  Map<String, PushUntracked> untrackedOf(PushRowKey key) => <String, PushUntracked>{
    for (final PushMode mode in _modes)
      for (final PushRemote remote in _plans[mode]?.remotes ?? const <PushRemote>[])
        // The plans can still hold a remote that is no longer chosen: Push does not wait for the new ones.
        if (_chosen.contains(remote.name))
          for (final PushRef ref in _refsIn(_plans[mode], key, remote: remote.name)) remote.name: ?ref.untracked,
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

  /// A chosen remote [key] would be tracked on and another where it is new: once it tracks a remote ref, jj refuses
  /// to create it on another (`allow_new` is false with a tracked remote ref, `../jj` v0.47.0
  /// cli/src/commands/git/push.rs), so the row cannot be ticked. Null when it is not split so.
  PushSplit? splitOf(PushRowKey key) {
    final String? tracked = _tracksOf(key).firstOrNull?.remote;
    if (tracked == null) {
      return null;
    }
    for (final String remote in _chosen) {
      final PushRef? ref = refOn(key, remote);
      if (remote != tracked && ref != null && ref.untracked == null && ref.before == null && ref.after != null) {
        return (tracked: tracked, fresh: remote);
      }
    }
    return null;
  }

  /// Whether [key] can be ticked by hand.
  bool tickable(PushRowKey key) =>
      explicitRefusalOf(key) == null && blockedOf(key) == null && splitOf(key) == null && _allows(rejectionOf(key));

  /// Whether [key] is sent: ticked by hand, or pushed by the current mode's plan (a skip for an allowed commit check
  /// included).
  bool sent(PushRowKey key) {
    if (_mode == PushMode.custom) {
      return _custom.contains(key);
    }
    return _refsIn(_plans[_mode], key).any(
      (ref) => ref.path == PushPath.push || (ref.rejection != null && _allows(ref.rejection)),
    );
  }

  /// Whether the command sends the early row [key]; null until the mode's dry run has answered. A hand-picked set is the
  /// user's own answer and waits for none.
  bool? tickOf(PushRowKey key) => _mode == PushMode.custom
      ? _rows.contains(key) && _custom.contains(key)
      : _answered.contains(_mode)
      ? sent(key)
      : null;

  /// Ticks or unticks [key] by hand: the mode turns custom with what was ticked.
  void toggle(PushRowKey key) {
    if (_busy || (!sent(key) && !tickable(key))) {
      return;
    }
    _toCustom();
    if (!_custom.remove(key)) {
      _custom.add(key);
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

  /// Allows or disallows [allow] for every commit; a disallow unticks the rows and the change it freed.
  void setAllow(PushAllow allow, bool on) {
    if (_busy) {
      return;
    }
    if (on) {
      _allow.add(allow);
    } else {
      _allow.remove(allow);
      _custom.removeWhere((key) => !tickable(key) && _needs(rejectionOf(key), allow));
      _changeOn = _changeOn && (changeTickable || !_needs(changeRejection, allow));
    }
    _chose();
  }

  /// [key]'s Track fix-it or "Bring it in": `jj bookmark track <symbol>` (`jj tag track` for a tag), then the sheet
  /// re-plans.
  Future<void> track(PushRowKey key, String symbol) => _fix(key, () => _runTrack(key.kind, symbol));

  /// [key]'s "Rename mine…": `jj bookmark rename <name> <newName>`, then the sheet re-plans.
  Future<void> rename(PushRowKey key, String newName) => _fix(key, () => _sync.rename(key.name, newName));

  /// [key]'s Fetch fix-it: the project's fetch (`jj git fetch` with the default remotes, its failure in the project's
  /// toast), then the sheet re-plans.
  Future<void> fetchAndReplan(PushRowKey key) => _fix(key, _fetch);

  /// The stop note's Fetch: the project's fetch from the remotes in [stopped], which plans the sheet again once it ends.
  /// Nothing while the sheet is busy or the stopped push reached no remote.
  Future<void> fetchStopped() async {
    final List<String>? remotes = _stopped;
    if (!_busy && !_fetching && remotes != null && remotes.isNotEmpty) {
      await _fetch(remotes: remotes);
    }
  }

  /// Runs the [tracks], each its own operation, then the command. A full success finishes the sheet; a partial one
  /// shows [PushSheetPhase.done]; a failed track (the push then does not run) or a refusal before the network keeps it
  /// ready with [pushError] — tracking that ran stays. A command without `--remote` runs only while jj's default push
  /// remotes are the ones the sheet shows; else nothing runs, the push [wentElsewhere] and the sheet [load]s. An early
  /// push that is refused or sends nothing plans again, and `onPushed` does not hear of it unless the project was left.
  Future<void> push() async {
    if (!canPush) {
      return;
    }
    final PushRequest run = _takeRequest();
    final List<PushTrack> tracks = this.tracks;
    final bool early = checking;
    _pushing = true;
    _cancelled = false;
    _stopping = false;
    _stopped = null;
    _progress = null;
    _pushError = null;
    _wentElsewhere = false;
    _notify();
    final GitPushResult result;
    StreamSubscription<ProgressEvent>? progress;
    var tracked = 0;
    try {
      final bool elsewhere = await _goesElsewhere(run, early: early);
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
      final NetworkOperation<GitPushResult> operation = _push(run);
      progress = operation.progress.listen((event) {
        _progress = event.progress;
        _notify();
      });
      final SyncRun? syncing = _syncing;
      result = await (syncing == null ? operation.result : syncing(() => operation.result));
    } on Object catch (error, stack) {
      if (_stopping && !_disposed && error is ZanshinFfiException && error.code == 'jj.cancelled') {
        // The sheet's own cancel before the push started: nothing was sent.
        await _stoppedAt(const <String>[]);
      } else {
        await _pushFailed(error, stack, replan: early || tracked > 0);
      }
      return;
    } finally {
      unawaited(progress?.cancel());
    }
    await _pushEnded(result, early: early);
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
    if (_result case final GitPushResult result) {
      onPushed(result);
    }
    _result = null;
    _pushError = null;
    final List<String> remotes = _chosen;
    final PushMode mode = _mode;
    // A load that still reads the remotes would replace a plan for the old ones.
    await (_reading == null ? _replan() : load());
    await _checkRun;
    // A push cannot be taken back: it goes to other remotes only after a failure told the user so.
    final bool known = _wentElsewhere || listEquals(remotes, _chosen);
    // Failed dry runs leave no rows, and a tick without its row is not in the command: the rest (the change, say) is
    // not the push that failed.
    return known && _mode == mode && canPush && !checking && _custom.every(_rows.contains);
  }

  /// Done: closes the sheet after a partial push and reports it.
  void done() {
    final GitPushResult? result = _result;
    if (phase == PushSheetPhase.done && result != null) {
      _finish(result);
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

  /// The push the sheet would run, naming the change as [rev].
  PushRequest _requestOf(String? rev) {
    final Set<PushAllow> needed = _neededAllows;
    final bool withChange = _changeOn && rev != null;
    return PushRequest(
      remotes: _remotesArg,
      mode: _mode,
      bookmarks: _customNames(PushRefKind.bookmark),
      tags: _customNames(PushRefKind.tag),
      changes: <String>[if (withChange && !named) rev],
      named: <String>[if (withChange && named) '${changeName.trim()}=$rev'],
      allowEmptyDescription: needed.contains(PushAllow.emptyDescription),
      allowPrivate: needed.contains(PushAllow.private),
      allowConflicts: needed.contains(PushAllow.conflicts),
    );
  }

  /// Whether jj would push [run] to other remotes than the sheet shows: without `--remote` it reads `git.push`, which
  /// can change outside the app, and nothing reports that. Reading the default remotes waits behind the dry runs that
  /// are out, so an [early] push compares the config's `git.push` instead.
  // shortcut: an early push misses a default that moved without `git.push` (a remote added or removed by a running jj
  // command); read the remotes' names too once such a read needs no handle.
  Future<bool> _goesElsewhere(PushRequest run, {required bool early}) async =>
      run.remotes == null &&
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
    final bool changed = !listEquals(names, _remoteNames) || !listEquals(defaults, _defaults);
    _remoteNames = names;
    _defaults = defaults;
    if (changed) {
      // Lists read before can miss the refs of a new remote.
      _refs = null;
      final List<String> before = _chosen;
      // A default no remote carries (the implicit `origin`, say) stays: the plan passes no `--remote` and shows jj's
      // refusal, as the CLI's bare `jj git push` would.
      _chosen = _defaults.isEmpty || _defaults.any((name) => !_remoteNames.contains(name))
          ? _defaults
          : <String>[
              for (final String name in _remoteNames)
                if (_defaults.contains(name)) name,
            ];
      if (_previews || !listEquals(before, _chosen)) {
        _preview();
      }
    }
  }

  /// Previews [_chosen] until its plans are in. The rows and the refusal of the remotes before say nothing about it.
  void _preview() {
    _previews = true;
    _planError = null;
    _listEarly();
  }

  /// Lists the early rows of [_chosen] from the refs as last read.
  void _listEarly() => _early = switch (_refs) {
    null => const <PushEarlyRow>[],
    (:final List<Bookmark> bookmarks, :final List<Tag> tags) => pushEarlyRows(
      bookmarks: bookmarks,
      tags: tags,
      remotes: _chosen,
    ),
  };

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

  /// Ends with [result]: a full success (or any result once the project was left) finishes the sheet, the user's stop
  /// leaves it ready, a partial push shows [PushSheetPhase.done]. An [early] push that sent nothing leaves it ready too:
  /// the user has not seen yet that there is nothing to push.
  Future<void> _pushEnded(GitPushResult result, {required bool early}) async {
    if (early && !_disposed && result.nothingChanged && result.failure == null) {
      _pushing = false;
      _notify();
      await (_reloadDue ? load() : _replan());
      return;
    }
    // Once the project was left nobody presses Done: the result still joins its messages.
    if (result.failure == null || _disposed) {
      _finish(result);
      return;
    }
    if (_stopping && result.failure?.kind == PushFailureKind.cancelled) {
      await _stoppedAt(reachedRemotes(result));
      return;
    }
    _result = result;
    _pushHasFailed = true;
    _pushing = false;
    _notify();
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

  /// The push of the shown command. The ticks that failed plans hide are not in it and go: a Retry must not add them.
  PushRequest _takeRequest() {
    _custom.removeWhere((key) => !_rows.contains(key));
    return request.asPush;
  }

  /// Starts [request], kept in [_running] until it ends, and tells `onPush` its remotes.
  NetworkOperation<GitPushResult> _push(PushRequest request) {
    final NetworkOperation<GitPushResult> operation = _sync.push(request);
    _running.add(operation);
    operation.result.whenComplete(() => _running.remove(operation)).ignore();
    _onPush?.call(_chosen);
    return operation;
  }

  /// [key]'s tracking: each remote whose untracked same-name ref is equal to or behind the local ref.
  Iterable<PushTrack> _tracksOf(PushRowKey key) sync* {
    for (final MapEntry<String, PushUntracked>(key: remote, value: untracked) in untrackedOf(key).entries) {
      if (untracked == PushUntracked.equal || untracked == PushUntracked.localAhead) {
        yield _track(key, remote);
      }
    }
  }

  /// The names of [kind]'s rows ticked by hand; none outside the custom mode.
  List<String> _customNames(PushRefKind kind) => <String>[
    if (_mode == PushMode.custom)
      for (final PushRowKey key in _rows)
        if (key.kind == kind && _custom.contains(key)) key.name,
  ];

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
    ({Map<PushMode, GitPushResult> plans, ZanshinFfiException? error}) modes = (
      plans: <PushMode, GitPushResult>{},
      error: null,
    );
    ({GitPushResult? plan, ZanshinFfiException? error}) changed = (plan: null, error: null);
    // No chosen remote but the defaults: jj resolves them and refuses when none exists.
    if (_chosen.isNotEmpty || _remotesArg == null) {
      final Future<({Map<PushMode, GitPushResult> plans, ZanshinFfiException? error})> planning = _planModes(serial);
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
  Future<({Map<PushMode, GitPushResult> plans, ZanshinFfiException? error})> _planModes(int serial) async {
    final plans = <PushMode, GitPushResult>{};
    final base = PushRequest(remotes: _remotesArg, dryRun: true);
    try {
      final List<GitPushResult> results = await Future.wait(<Future<GitPushResult>>[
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
  Future<GitPushResult> _planMode(PushRequest dryRun, int serial) async {
    final GitPushResult plan = await _sync.push(dryRun).result;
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
          .push(PushRequest(remotes: _remotesArg, mode: PushMode.custom, changes: <String>[target.rev], dryRun: true))
          .result;
      return (plan: plan, error: null);
    } on ZanshinFfiException catch (error) {
      return (plan: null, error: error);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return (plan: null, error: null);
    }
  }

  /// Takes the new [plans] and the change row's plan, and derives the rows from the plans; ticks of rows that left
  /// go. Without plans the rows are unknown, not gone: every tick stays for the next ones.
  void _applyPlans(
    Map<PushMode, GitPushResult> plans, {
    required ZanshinFfiException? planError,
    required GitPushResult? changePlan,
    required ZanshinFfiException? changeError,
  }) {
    _plans
      ..clear()
      ..addAll(plans);
    _planError = planError;
    _changePlan = changePlan;
    _changeError = changeError;
    _previews = false;
    _rows = _inOrder(<PushRowKey>{
      for (final PushMode mode in _modes)
        for (final PushRemote remote in _plans[mode]?.remotes ?? const <PushRemote>[])
          for (final PushRef ref in remote.refs) (kind: ref.kind, name: ref.name),
    });
    if (plans.isNotEmpty) {
      _custom.removeWhere((key) => !_rows.contains(key));
    }
  }

  /// [keys] as the window lists them: bookmarks before tags, each in the order of jj's list, and then those the list
  /// does not have, in their own order.
  List<PushRowKey> _inOrder(Set<PushRowKey> keys) => <PushRowKey>[
    for (final PushRefKind kind in PushRefKind.values)
      for (final PushRowKey key in <PushRowKey>{..._order.where(keys.contains), ...keys})
        if (key.kind == kind) key,
  ];

  Iterable<PushRef> _refsIn(GitPushResult? plan, PushRowKey key, {String? remote}) sync* {
    for (final PushRemote r in plan?.remotes ?? const <PushRemote>[]) {
      if (remote == null || r.name == remote) {
        yield* r.refs.where((ref) => ref.kind == key.kind && ref.name == key.name);
      }
    }
  }

  Iterable<PushRef> _allRefs(PushRowKey key) sync* {
    for (final PushMode mode in _modes) {
      yield* _refsIn(_plans[mode], key);
    }
  }

  bool _allows(PushCommitRejection? rejection) =>
      rejection == null || rejection.reasonKinds.every((reason) => _allow.contains(PushAllow.of(reason)));

  bool _needs(PushCommitRejection? rejection, PushAllow allow) =>
      rejection != null && rejection.reasonKinds.any((reason) => PushAllow.of(reason) == allow);

  void _toCustom() {
    if (_mode == PushMode.custom) {
      return;
    }
    final ticked = <PushRowKey>[
      for (final PushRowKey key in _rows)
        if (sent(key) && tickable(key)) key,
    ];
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
    if (_pushing || _result != null || _fixing != null) {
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
    final PushRequest dry = _dryRun;
    if (dry == _checked) {
      return;
    }
    _checkRun = () async {
      GitPushResult? result;
      String? error;
      try {
        result = await _sync.push(dry).result;
        final PushFailure? failure = result.failure;
        if (failure != null) {
          error = <String>[failure.message, ?failure.hint].join('\n');
        }
      } on ZanshinFfiException catch (e) {
        error = <String>[e.context ?? e.code, ...e.hints].join('\n');
        // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
      } on RepoHandleClosedError {
        // The project closed: the check ends with neither a result nor an error.
      }
      if (serial != _checkSerial || _disposed) {
        return;
      }
      _checked = dry;
      _checkResult = result;
      _checkError = error;
      _notify();
    }();
  }

  void _finish(GitPushResult result) {
    onPushed(result);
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

/// A row tracked on one chosen remote (`tracked`) and new on another (`fresh`), which blocks it.
typedef PushSplit = ({String tracked, String fresh});

/// One tracking the push runs first: the row, its remote, the `NAME@REMOTE` symbol, and the command the footer shows
/// for it.
typedef PushTrack = ({PushRowKey key, String remote, String symbol, String command});

/// The remotes [result] reached, in its order: git finished for them, or ran for them until a failure or a cancel
/// killed it — such a remote may have taken refs.
List<String> reachedRemotes(GitPushResult result) => <String>[
  for (final PushRemote remote in result.remotes)
    if (remote.finished || remote.error != null) remote.name,
];

/// Whether [refusal] of [ref] is an untracked same-name ref the bridge classified by ancestry.
bool _classified(PushRef ref, PushRefusal refusal) =>
    refusal.kind == PushRefusalKind.remoteUntracked && ref.untracked != null;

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

  /// The push failed in part; the sheet shows what happened.
  done,
}

/// The change row's target: what the push runs with, `rev` (`@`, else the card's key), and the id the window shows for
/// it, `shown`: `/n` moves when the change is edited, so it never runs.
typedef PushChangeTarget = ({ZsChangeId shown, String rev});
