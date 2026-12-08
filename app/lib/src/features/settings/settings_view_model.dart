// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId, ZsMenuController;

import '../graph/active_graph.dart' show ActiveGraph, GraphMenuBinding;
import '../graph/graph_actions.dart' show jjCommand;
import '../graph/graph_layout.dart' show jjRefSymbol, jjRevsetSymbol;
import '../graph/graph_view_model.dart' show GraphViewModel;
import '../graph/immutable_reasons.dart' show builtinImmutableHeads, immutableBuiltins;
import '../graph/project_files.dart' show DetectEditors;
import '../projects/project_repos.dart';
import '../projects/project_session.dart';
import '../projects/projects_environment.dart';
import '../window/installed_code_fonts.dart' show InstalledCodeFonts;
import 'immutable_heads.dart';

final _log = Logger('zanshin.settings');

/// Writes a text row's pending edit; the Settings window's close awaits every registered one
/// ([SettingsViewModel.flushPending]).
typedef SettingsFlush = AsyncCallback;

/// The Settings window's state and writes (Story 11.7): the app preferences in [store], the jj config through
/// [environment]'s config verbs at the tab's scope, the open project's reads through a [SettingsRepoReads].
///
/// - Every jj row reads the effective value (`configList`, the last entry no layer overrides).
/// - A write of a [SettingsKeys.graphKeys] key re-requests the bound graph's layout once ([graph]); a write of the
///   default remotes (`git.fetch`, `git.push`) makes the project window's sync read them again.
/// - The bound graph's layout landing at a new operation re-reads the remotes, so a remote the CLI adds or removes
///   shows without a reload.
/// - An identity write keeps `@`'s author fact ([workingCopyAuthor]) when jj reports one.
/// - Text rows register their pending write ([registerFlush]); the window's close awaits [flushPending].
class SettingsViewModel extends ChangeNotifier {
  /// The view model over its ports, reading the open project through the repository. Each Settings window gets a new
  /// one and owns it.
  @inject
  SettingsViewModel({
    required this.store,
    required this.environment,
    required this.session,
    required ActiveGraph this.graph,
    required this.codeFonts,
  }) : _readsOf = RepoSettingsReads.new;

  /// The view model over its ports, reading the open project through `readsOf`.
  SettingsViewModel.withReads({
    required this.store,
    required this.environment,
    required this.session,
    required this.graph,
    required this.codeFonts,
    required this._readsOf,
  });

  static bool _refuses(GraphViewModel? graph) => graph?.error != null || graph?.stale != null;

  /// Add's duplicate-URL warning from jj's [warnings], with jj's hint; null for another [op] or without one.
  static RemoteWarning? _duplicateUrlWarning(RemoteOp op, List<ZanshinWarning> warnings) {
    final messages = <String>[
      for (final ZanshinWarning warning in warnings)
        if (warning.code == ZanshinWarningCode.remoteUrlDuplicate) warning.message,
    ];
    // CLI add.rs:111-115 @ v0.47.0 prints the hint once after the warnings.
    return op is RemoteAdd && messages.isNotEmpty
        ? RemoteWarning(
            messages.join('\n'),
            hint:
                'If this was a mistake, run `jj git remote remove ${jjRefSymbol(op.name)}`.', // l10n-ignore: jj's text
          )
        : null;
  }

  /// The app preferences.
  final SettingsStore store;

  /// The jj config.
  final ProjectsEnvironment environment;

  /// The open project.
  final ProjectSession session;

  /// The project window's graph, which a trunk or immutable write re-requests; its new operations re-read the remotes.
  final ValueListenable<GraphMenuBinding?> graph;

  /// The installed fixed-pitch families for the Code font row.
  final InstalledCodeFonts codeFonts;

  final SettingsReadsOf _readsOf;

  /// What the last remote verb left under a row, by remote name; cleared by the next verb.
  final remoteNotes = <String, RemoteOutcome>{};

  /// The last failed write per key.
  final errors = <String, String>{};

  /// The Immutable commits page's "Add bookmark" menu.
  final immutableAddMenu = ZsMenuController();

  final _flushes = <Object, SettingsFlush>{};

  var _disposed = false;
  ProjectRepo? _repo;
  SettingsRepoReads? _reads;

  /// The General tab's config (the user-level stack), by key.
  var userConfig = <String, List<ConfigEntry>>{};

  /// The Project tab's config (the workspace's stack), by key.
  var projectConfig = <String, List<ConfigEntry>>{};

  /// `jj config path --user`, or null until read.
  String? userPath;

  /// `jj config path --repo`, or null until read.
  String? repoPath;

  /// The remotes, URLs unredacted (show them through [scrubRemoteUrl]); a refused read keeps the last ones.
  var remoteList = const <Remote>[];

  /// Whether jj's last answer about the remotes was a list, false when it refused, null before its first answer. Only
  /// while true does [remoteList] say what the project does not have.
  bool? remotesRead;

  /// The remote the Remove sheet asks about, or null.
  String? removing;

  /// Whether the Remove sheet leaves.
  var removeClosing = false;

  /// The remotes a fetch without `--remote` uses; empty while jj refuses to read only them.
  var fetchDefault = const <String>[];

  /// The remotes a push without `--remote` uses; empty while jj refuses to read only them.
  var pushDefault = const <String>[];

  /// The trunk choices: the default fetch remote's bookmarks as `<name>@<remote>` ([trunkChoice]).
  var trunkChoices = const <String>[];

  /// The local bookmarks (the Immutable commits page's chips).
  var bookmarks = const <String>[];

  /// `::immutable_heads() ~ root()` counted, or null before or without an answer.
  RevsetCount? immutableCount;

  /// The names each built-in after `trunk()` matches here ([matchNames]), by term; an absent term is unread.
  var builtinMatches = <String, List<String>>{};

  /// `immutable_heads()` as [headLabels], or null before or without an answer; re-read with every recount.
  List<HeadLabel>? immutableHeadLabels;

  /// `@`'s author after the last identity write that differs from it, else null.
  WorkingCopyAuthor? workingCopyAuthor;

  /// General's Editor chose Custom and no command is stored yet; starts over with the page ([pageChanged]).
  var editorCustom = false;

  /// Project's Trunk chose Custom…, which shows its field; starts over with the page ([pageChanged]).
  var trunkCustom = false;

  /// The editor launchers found on the login shell's `PATH`, detected once per page ([editorsFound]).
  List<String>? _editorsFound;

  /// The current load; a superseded load's results are dropped.
  var _generation = 0;

  /// The bound graph's view model, followed for new operations.
  GraphViewModel? _model;

  /// The operation the bound graph's layout was last at; null before its first layout.
  String? _op;

  /// Whether jj refused the bound graph's last load, as last seen.
  var _graphRefused = false;

  /// The remotes' names.
  List<String> get remotes => <String>[for (final Remote remote in remoteList) remote.name];

  /// The open project's root, or null.
  String? get root => session.current?.path;

  /// The open project's name, or null.
  String? get projectName => session.current?.name;

  /// The Immutable commits page's controls, from the effective alias.
  ImmutableHeads get immutableHeads =>
      ImmutableHeads.parse(stringValue(immutableHeadsKey, project: true), bookmarks: bookmarks);

  /// Settings › General's preferences.
  AppSettings get preferences => store.value;

  /// The open project's "Check for remote changes automatically".
  RemotePollSetting get remotePoll => session.current?.remotePoll ?? RemotePollSetting.fifteenMinutes;

  /// Starts reading and follows the open project.
  void init() {
    session.addListener(_sessionChanged);
    store.addListener(_notify);
    codeFonts.addListener(_notify);
    graph.addListener(_bind);
    _bind();
    unawaited(_load());
    // A font installed while the app runs shows when the Settings window opens.
    unawaited(codeFonts.refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_sessionChanged);
    store.removeListener(_notify);
    codeFonts.removeListener(_notify);
    graph.removeListener(_bind);
    _model?.removeListener(_graphChanged);
    immutableAddMenu.dispose();
    super.dispose();
  }

  /// The effective entry of [name] in the General ([project] false) or the Project tab's stack.
  ConfigEntry? effective(String name, {required bool project}) =>
      effectiveConfigEntry((project ? projectConfig : userConfig)[name] ?? const <ConfigEntry>[]);

  /// The effective string value of [name], or null when it is unset or no string.
  String? stringValue(String name, {required bool project}) =>
      tomlStringValue(effective(name, project: project)?.value);

  /// Whether the open project's effective [name] comes from its repo or workspace config; false without a project.
  bool projectSetsOwn(String name) => switch (effective(name, project: true)?.source) {
    ConfigValueSource.repo || ConfigValueSource.workspace => true,
    _ => false,
  };

  /// Whether [name] has a value in the repo config file.
  bool hasRepoValue(String name) =>
      (projectConfig[name] ?? const <ConfigEntry>[]).any((entry) => entry.source == ConfigValueSource.repo);

  /// Counts the immutable changes again (`::immutable_heads() ~ root()`, cap 10,000); a failure shows no count.
  Future<void> recountImmutable() async {
    final SettingsRepoReads? reads = _reads;
    if (reads == null) {
      return;
    }
    try {
      final RevsetCounts counts = await reads.revsetCounts(const <String>[
        '::immutable_heads() ~ root()', // l10n-ignore: jj's revset
      ], cap: 10000);
      final RevsetCount? count = counts.firstOrNull;
      if (!identical(reads, _reads)) {
        return;
      }
      immutableCount = count?.error == null ? count : null;
    } on ZanshinFfiException catch (error) {
      _log.fine('counting the immutable changes failed: ${error.code}');
      if (identical(reads, _reads)) {
        immutableCount = null;
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    }
    // The count shows without waiting for the heads.
    _notify();
    try {
      const heads = 'immutable_heads()'; // l10n-ignore: jj's revset
      final List<HeadLabel> labels = headLabels(await reads.revsetMembers(heads));
      if (!identical(reads, _reads)) {
        return;
      }
      immutableHeadLabels = labels;
    } on ZanshinFfiException catch (error) {
      _log.fine('reading the immutable heads failed: ${error.code}');
      if (identical(reads, _reads)) {
        immutableHeadLabels = null;
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    }
    _notify();
  }

  /// [revset]'s own error, or null when jj evaluates it, also to nothing; a failed call is its error.
  ///
  /// Cap 1, because `revsetCounts` with a cap of 0 only resolves: `exactly(none(), 1)` would pass.
  ///
  /// The bridge's one-line message where it has one: jj's diagram does not fit the line under a field.
  Future<String?> revsetError(String revset) async {
    final SettingsRepoReads? reads = _reads;
    if (reads == null) {
      return null;
    }
    try {
      final RevsetCount? count = (await reads.revsetCounts(<String>[revset], cap: 1)).firstOrNull;
      final ZanshinFfiException? error = count?.error;
      return error == null ? null : error.revsetError?.message ?? settingsErrorText(error);
    } on ZanshinFfiException catch (error) {
      return settingsErrorText(error);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  /// `jj config set --<scope> NAME VALUE`; true when it landed. A failure is the key's [errors] entry.
  Future<bool> setConfig(ConfigScope scope, String name, String value) async {
    final String? workspace = root;
    try {
      final ConfigSetResult result = await environment.configSet(scope, name, value, workspaceRoot: workspace);
      if (name == SettingsKeys.userName || name == SettingsKeys.userEmail) {
        workingCopyAuthor = result.workingCopyAuthor;
      }
    } on ZanshinFfiException catch (error) {
      errors[name] = settingsErrorText(error);
      _notify();
      return false;
    }
    await _written(scope, name);
    return true;
  }

  /// [setConfig] with [text] as a TOML string, so jj stores the text as written: `jj config set` reads a value that
  /// parses as TOML (`Jane Doe [C]` is no string, `"my trunk"` loses its quotes) as that value.
  Future<bool> setString(ConfigScope scope, String name, String text) => setConfig(scope, name, tomlString(text));

  /// `jj config unset --<scope> NAME`; true when it landed. A failure is the key's [errors] entry.
  Future<bool> unsetConfig(ConfigScope scope, String name) async {
    try {
      await environment.configUnset(scope, name, workspaceRoot: root);
    } on ZanshinFfiException catch (error) {
      errors[name] = settingsErrorText(error);
      _notify();
      return false;
    }
    await _written(scope, name);
    return true;
  }

  /// The config page saved a file: both tabs read everything again — the Project tab's remotes, trunk and Immutable
  /// commits page included — the graph re-requests its layout once, and the project window's sync reads the remotes.
  Future<void> configFileSaved() async {
    final GraphMenuBinding? window = graph.value;
    window?.model.configChanged();
    unawaited(window?.sync?.reloadRemotes());
    final int generation = _generation;
    await Future.wait(<Future<void>>[_readGeneral(generation), _readProject(generation)]);
  }

  /// Writes the Immutable commits page's [heads] at repo scope, unless the alias already reads so.
  Future<bool> writeImmutable(ImmutableHeads heads) {
    final String alias = heads.compose();
    if (alias == stringValue(immutableHeadsKey, project: true) ||
        (alias == builtinImmutableHeads && effective(immutableHeadsKey, project: true) == null)) {
      return Future<bool>.value(true);
    }
    return setString(ConfigScope.repo, immutableHeadsKey, alias);
  }

  /// Reset to jj's default: unsets the alias at repo scope.
  Future<bool> resetImmutable() => unsetConfig(ConfigScope.repo, immutableHeadsKey);

  /// Clears the notes under the rows (a form opens).
  void clearRemoteNotes() {
    if (remoteNotes.isNotEmpty) {
      remoteNotes.clear();
      _notify();
    }
  }

  /// Runs [op]: a refusal is returned (and, for a remove, noted under its row); a landed verb re-reads the remotes
  /// here and in the project window's sync, and returns Add's duplicate-URL warning (noted under the new row).
  Future<RemoteOutcome?> runRemote(RemoteOp op) async {
    final SettingsRepoReads? reads = _reads;
    if (reads == null) {
      return null;
    }
    final int generation = _generation;
    remoteNotes.clear();
    _notify();
    final List<ZanshinWarning> warnings;
    try {
      warnings = await _remoteVerb(reads, op);
    } on ZanshinFfiException catch (error) {
      _log.fine('the remote verb failed: ${error.code}');
      if (generation != _generation) {
        return null;
      }
      final RemoteRefusal refusal = remoteRefusal(error, op.typedName);
      if (op is RemoteRemove) {
        remoteNotes[op.name] = refusal;
      }
      _notify();
      return refusal;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
    // The project switched while the verb ran: its results belong to the old project.
    if (generation != _generation) {
      return null;
    }
    final RemoteWarning? warning = _duplicateUrlWarning(op, warnings);
    if (warning != null) {
      remoteNotes[op.name] = warning;
    }
    unawaited(graph.value?.sync?.reloadRemotes());
    await _readRemotes(reads, generation);
    // jj rewrites a `trunk()` naming the remote in the repo config on rename and remove.
    if (op is RemoteRename || op is RemoteRemove) {
      await _reread(trunkKey);
      await recountImmutable();
    }
    return warning;
  }

  /// Remove…: the sheet asks about [name].
  void askRemove(String name) {
    remoteNotes.clear();
    removing = name;
    removeClosing = false;
    _notify();
  }

  /// The sheet's answer: it leaves, and [confirm] removes the remote.
  void answerRemove({required bool confirm}) {
    final String? name = removing;
    if (name == null || removeClosing) {
      return;
    }
    removeClosing = true;
    _notify();
    if (confirm) {
      unawaited(runRemote(RemoteRemove(name)));
    }
  }

  /// The sheet's exit ended.
  void removeClosed() {
    removing = null;
    removeClosing = false;
    _notify();
  }

  /// Registers [flush], [owner]'s pending write, for the window's close.
  void registerFlush(Object owner, SettingsFlush flush) => _flushes[owner] = flush;

  /// Removes [owner]'s pending write.
  void unregisterFlush(Object owner) => _flushes.remove(owner);

  /// Runs every pending write (a valid one writes, an invalid one is dropped).
  Future<void> flushPending() async {
    for (final flush in List<SettingsFlush>.of(_flushes.values)) {
      try {
        await flush();
        // One failing write must not keep the window from closing; it is logged and the others still run.
      } on Object catch (error, stack) {
        _log.severe('a pending Settings write failed', error, stack);
      }
    }
  }

  /// Writes [change] to the store; a failed write keeps the value for the session (the store logs it).
  void updatePreferences(SettingsChange<AppSettings> change) =>
      unawaited(store.update(change).onError<Object>((_, _) {}));

  /// Persists the theme [mode]; every window's root follows the store, the native window chrome through
  /// `WindowAppearanceSync`.
  void setThemeMode(ThemeMode mode) => updatePreferences((s) => s.copyWith.appearance(themeMode: mode));

  /// Sets the open project's "Check for remote changes automatically".
  void setRemotePoll(RemotePollSetting poll) {
    if (root case final String path) {
      unawaited(session.registry.setRemotePoll(path, poll));
    }
  }

  /// Clears the open project's view state (Story 10.37): its Viewed marks and stack toggles; the graph and the
  /// inspector follow at once.
  void resetViewState() {
    if (root case final String path) {
      unawaited(store.projectStates.of(path)?.update((_) => const ProjectState()));
    }
  }

  /// The editor launchers [detect] finds; it runs once per page, when the Editor group first builds.
  List<String> editorsFound(DetectEditors detect) => _editorsFound ??= detect();

  /// General's Editor chose Custom ([custom]) or another choice.
  void chooseEditorCustom({required bool custom}) {
    editorCustom = custom;
    _notify();
  }

  /// Project's Trunk chose Custom….
  void chooseTrunkCustom() {
    trunkCustom = true;
    _notify();
  }

  /// The window shows another tab, page or project: the page's choices start over, as a new page's would. Nothing is
  /// notified, because the change itself rebuilds the page.
  void pageChanged() {
    editorCustom = false;
    trunkCustom = false;
    _editorsFound = null;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _sessionChanged() {
    if (!identical(session.repo, _repo)) {
      unawaited(_load());
    } else {
      _notify();
    }
  }

  /// Follows the bound graph's view model; the operation it is at now was read by the load.
  void _bind() {
    final GraphViewModel? model = graph.value?.model;
    if (identical(model, _model)) {
      return;
    }
    _model?.removeListener(_graphChanged);
    _model = model;
    _op = model?.layout?.operationId;
    _graphRefused = _refuses(model);
    model?.addListener(_graphChanged);
  }

  /// An operation can add or remove a remote (`jj git remote add`): the remotes are read again when the graph's layout
  /// lands at a new one; the first layout after a bind follows the load's read. What refuses the graph's load (a broken
  /// template) refuses the project's reads too, so they run again once the graph loads, at whatever operation.
  void _graphChanged() {
    final bool refused = _refuses(_model);
    final bool cleared = _graphRefused && !refused;
    _graphRefused = refused;
    final String? op = _model?.layout?.operationId;
    if (cleared) {
      _op = op ?? _op;
      unawaited(_readProject(_generation));
      return;
    }
    if (op == null || op == _op) {
      return;
    }
    final String? was = _op;
    _op = op;
    final SettingsRepoReads? reads = _reads;
    if (was != null && reads != null) {
      unawaited(_readRemotes(reads, _generation));
    }
  }

  Future<void> _load() async {
    final int generation = ++_generation;
    _repo = session.repo;
    final ProjectRepo? repo = _repo;
    _reads = repo == null ? null : _readsOf(repo);
    // Nothing of the project before survives the switch.
    projectConfig = <String, List<ConfigEntry>>{};
    repoPath = null;
    remoteList = const <Remote>[];
    remotesRead = null;
    remoteNotes.clear();
    removing = null;
    removeClosing = false;
    fetchDefault = const <String>[];
    pushDefault = const <String>[];
    trunkChoices = const <String>[];
    bookmarks = const <String>[];
    immutableCount = null;
    builtinMatches = <String, List<String>>{};
    immutableHeadLabels = null;
    errors.clear();
    workingCopyAuthor = null;
    _notify();
    await Future.wait(<Future<void>>[_readGeneral(generation), if (repo != null) _readProject(generation)]);
  }

  Future<void> _readGeneral(int generation) async {
    try {
      final String path = await environment.configPath(ConfigScope.user);
      final config = <String, List<ConfigEntry>>{
        for (final String key in SettingsKeys.general) key: await environment.configList(name: key),
      };
      if (generation != _generation) {
        return;
      }
      userPath = path;
      userConfig = config;
    } on ZanshinFfiException catch (error, stack) {
      _log
        ..warning('reading the user config failed: ${error.code}')
        ..fine('user config failure', error, stack);
    }
    _notify();
  }

  Future<void> _readProject(int generation) async {
    final String? workspace = root;
    final SettingsRepoReads? reads = _reads;
    if (workspace == null || reads == null) {
      return;
    }
    try {
      final String path = await environment.configPath(ConfigScope.repo, workspaceRoot: workspace);
      final config = <String, List<ConfigEntry>>{
        for (final String key in SettingsKeys.project)
          key: await environment.configList(name: key, workspaceRoot: workspace),
      };
      if (generation != _generation) {
        return;
      }
      repoPath = path;
      projectConfig = config;
    } on ZanshinFfiException catch (error, stack) {
      _log
        ..warning('reading the repo config failed: ${error.code}')
        ..fine('repo config failure', error, stack);
    }
    _notify();
    await Future.wait(<Future<void>>[
      _readRemotes(reads, generation),
      _readBookmarks(reads, generation),
      for (final String term in immutableBuiltins.skip(1)) _readBuiltinMatches(reads, generation, term),
      recountImmutable(),
    ]);
  }

  Future<void> _readBuiltinMatches(SettingsRepoReads reads, int generation, String term) async {
    try {
      final List<String> names = matchNames(await reads.revsetMembers(term), term);
      if (generation != _generation) {
        return;
      }
      builtinMatches = <String, List<String>>{...builtinMatches, term: names};
    } on ZanshinFfiException catch (error) {
      _log.fine('reading $term failed: ${error.code}');
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    }
    _notify();
  }

  Future<void> _readRemotes(SettingsRepoReads reads, int generation) async {
    try {
      final List<Remote> list = await reads.remotes();
      final List<String> fetch = await _namesOrNone(reads.defaultFetchRemotes);
      final List<String> push = await _namesOrNone(reads.defaultPushRemotes);
      final String? remote = fetch.firstOrNull;
      final trunk = remote == null
          ? const <String>[]
          : <String>[
              for (final String name in await _namesOrNone(() => reads.remoteBookmarks(remote)))
                trunkChoice(name, remote),
            ];
      if (generation != _generation) {
        return;
      }
      remoteList = list;
      fetchDefault = fetch;
      pushDefault = push;
      trunkChoices = trunk;
      remotesRead = true;
    } on ZanshinFfiException catch (error) {
      _log.fine('reading the remotes failed: ${error.code}');
      if (generation != _generation) {
        return;
      }
      // A project without a Git backend has no remotes.
      remotesRead = error.code == 'jj.not_a_git_repo';
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    }
    _notify();
  }

  /// [read]'s names, none when jj refuses: a default it cannot read (`git.fetch = 1`) must not hide the remotes it can.
  Future<List<String>> _namesOrNone(AsyncValueGetter<List<String>> read) async {
    try {
      return await read();
    } on ZanshinFfiException catch (error) {
      _log.fine('reading the default remotes or their bookmarks failed: ${error.code}');
      return const <String>[];
    }
  }

  Future<void> _readBookmarks(SettingsRepoReads reads, int generation) async {
    try {
      final List<String> names = await reads.localBookmarks();
      if (generation != _generation) {
        return;
      }
      bookmarks = names;
    } on ZanshinFfiException catch (error) {
      _log.fine('reading the bookmarks failed: ${error.code}');
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return;
    }
    _notify();
  }

  Future<void> _written(ConfigScope scope, String name) async {
    errors.remove(name);
    final GraphMenuBinding? window = graph.value;
    if (SettingsKeys.graphKeys.contains(name)) {
      window?.model.configChanged();
    }
    final bool remoteDefault = name == SettingsKeys.gitFetch || name == SettingsKeys.gitPush;
    if (remoteDefault) {
      unawaited(window?.sync?.reloadRemotes());
    }
    await _reread(name);
    // The Trunk choices are the default fetch remote's bookmarks.
    if (_reads case final SettingsRepoReads reads when remoteDefault) {
      await _readRemotes(reads, _generation);
    }
    if (name == immutableHeadsKey || name == trunkKey) {
      await recountImmutable();
    }
  }

  Future<void> _reread(String name) async {
    try {
      if (SettingsKeys.general.contains(name)) {
        userConfig = <String, List<ConfigEntry>>{...userConfig, name: await environment.configList(name: name)};
      }
      if (root case final String workspace when SettingsKeys.project.contains(name)) {
        projectConfig = <String, List<ConfigEntry>>{
          ...projectConfig,
          name: await environment.configList(name: name, workspaceRoot: workspace),
        };
      }
    } on ZanshinFfiException catch (error) {
      _log.fine('reading $name again failed: ${error.code}');
    }
    _notify();
  }
}

/// The config keys of Settings' jj rows.
abstract final class SettingsKeys {
  /// Identity › Name.
  static const userName = 'user.name'; // l10n-ignore: jj's config key

  /// Identity › Email.
  static const userEmail = 'user.email'; // l10n-ignore: jj's config key

  /// Remotes › Fetch from.
  static const gitFetch = 'git.fetch'; // l10n-ignore: jj's config key

  /// Remotes › Push to.
  static const gitPush = 'git.push'; // l10n-ignore: jj's config key

  /// `jj log`'s default revset; a write re-requests the graph too.
  static const revsetsLog = 'revsets.log'; // l10n-ignore: jj's config key

  /// Diffs › Context lines.
  static const String diffContext = diffContextKey;

  /// Diffs › Inline changes.
  static const diffInline = 'diff.color-words.max-inline-alternation'; // l10n-ignore: jj's config key

  /// The keys whose write re-requests the graph's layout once.
  static const graphKeys = <String>{trunkKey, immutableHeadsKey, revsetsLog};

  /// The keys the Project tab reads; the diff keys only for the General rows' override note.
  static const project = <String>[
    gitFetch,
    gitPush,
    trunkKey,
    immutableHeadsKey,
    userEmail,
    diffContext,
    diffInline,
  ];

  /// The keys the General tab reads.
  static const general = <String>[userName, userEmail, diffContext, diffInline];
}

/// What Settings reads of the open repository besides the config, and its remote verbs (a port, so tests pass a fake).
abstract interface class SettingsRepoReads {
  /// The remotes (`jj git remote list`), URLs unredacted.
  Future<List<Remote>> remotes();

  /// `jj git remote add`; the call's warnings.
  Future<List<ZanshinWarning>> remoteAdd({required String name, required String url, String? pushUrl});

  /// `jj git remote rename`; the call's warnings.
  Future<List<ZanshinWarning>> remoteRename(String oldName, String newName);

  /// `jj git remote set-url`, a null side left as it is; the call's warnings.
  Future<List<ZanshinWarning>> remoteSetUrl({required String name, String? url, String? pushUrl});

  /// `jj git remote remove`; the call's warnings.
  Future<List<ZanshinWarning>> remoteRemove(String name);

  /// The remotes `jj git fetch` without `--remote` fetches from.
  Future<List<String>> defaultFetchRemotes();

  /// The remotes `jj git push` without `--remote` pushes to.
  Future<List<String>> defaultPushRemotes();

  /// The names of [remote]'s bookmarks.
  Future<List<String>> remoteBookmarks(String remote);

  /// The local bookmarks' names.
  Future<List<String>> localBookmarks();

  /// How many commits each of [expressions] denotes at the head operation, at most [cap] each.
  Future<RevsetCounts> revsetCounts(List<String> expressions, {required int cap});

  /// The commits [revset] denotes, each with its refs, change id and root flag.
  Future<List<RevsetMember>> revsetMembers(String revset);
}

/// The [SettingsRepoReads] of an open [ProjectRepo]: [RepoSettingsReads.new] in the app, fakes in tests.
typedef SettingsReadsOf = SettingsRepoReads Function(ProjectRepo repo);

/// [SettingsRepoReads] over an open repository's handle.
class RepoSettingsReads implements SettingsRepoReads {
  /// The reads of [_repo].
  RepoSettingsReads(this._repo);

  final ProjectRepo _repo;

  @override
  Future<List<Remote>> remotes() => _repo.handle.remotes();

  @override
  Future<List<ZanshinWarning>> remoteAdd({required String name, required String url, String? pushUrl}) async =>
      (await _repo.handle.gitRemoteAdd(name: name, url: url, pushUrl: pushUrl)).warnings;

  @override
  Future<List<ZanshinWarning>> remoteRename(String oldName, String newName) async =>
      (await _repo.handle.gitRemoteRename(oldName, newName)).warnings;

  @override
  Future<List<ZanshinWarning>> remoteSetUrl({required String name, String? url, String? pushUrl}) async =>
      (await _repo.handle.gitRemoteSetUrl(name: name, url: url, pushUrl: pushUrl)).warnings;

  @override
  Future<List<ZanshinWarning>> remoteRemove(String name) async => (await _repo.handle.gitRemoteRemove(name)).warnings;

  @override
  Future<List<String>> defaultFetchRemotes() => _repo.handle.gitFetchRemotes();

  @override
  Future<List<String>> defaultPushRemotes() => _repo.handle.gitPushRemotes();

  @override
  Future<List<String>> remoteBookmarks(String remote) async => <String>{
    for (final Bookmark bookmark in await _repo.handle.bookmarks(remotes: <String>['exact:$remote']))
      if (bookmark.kind case RemoteBookmark(:final remoteName) when remoteName == remote) bookmark.name,
  }.toList();

  @override
  Future<List<String>> localBookmarks() async => <String>{
    for (final Bookmark bookmark in await _repo.handle.bookmarks())
      if (bookmark.kind is LocalBookmark) bookmark.name,
  }.toList();

  @override
  Future<RevsetCounts> revsetCounts(List<String> expressions, {required int cap}) async {
    final RepoHandle handle = _repo.handle;
    final String operation = (await handle.opLog(limit: 1)).first.id;
    return handle.revsetCounts(operation, expressions, cap: cap);
  }

  @override
  Future<List<RevsetMember>> revsetMembers(String revset) async {
    final RepoHandle handle = _repo.handle;
    final LogDefaults defaults = await handle.logDefaults();
    final GraphTopologyView view = await handle.graphTopology(
      revset: revset,
      shortPrefixes: defaults.shortPrefixes,
      anchors: const <String>[],
      withTimestamps: false,
    );
    return <RevsetMember>[
      for (var i = 0; i < view.nodeCount; i++)
        RevsetMember(
          refs: view.refsOf(i),
          changeId: ZsChangeId(
            view.changeId(i),
            prefix: view.changeIdPrefixLength(i),
            offset: view.isHidden(i) || view.isDivergent(i) ? view.changeOffset(i) : null,
          ),
          isRoot: view.isRoot(i),
        ),
    ];
  }
}

/// The trunk choice for [remote]'s bookmark [name], as jj's `format_remote_symbol` spells `name@remote`.
String trunkChoice(String name, String remote) => '${jjRevsetSymbol(name)}@${jjRevsetSymbol(remote)}';

/// The text of an [error] for a row.
String settingsErrorText(ZanshinFfiException error) => error.context ?? error.code;

// DS RemotesGroup.jsx `zsRemScrub`, but up to the LAST `@` before the path: a password may hold an unencoded `@`.
final _remoteCredential = RegExp(r'^([a-z][a-z0-9+.-]*://)[^/]*@', caseSensitive: false);

/// [url] with a credential hidden as `•••` (`https://•••@host/…`); every remote URL Settings shows goes through it.
String scrubRemoteUrl(String url) => url.replaceFirstMapped(_remoteCredential, (match) => '${match[1]}•••@');

/// Whether [url] holds a credential [scrubRemoteUrl] hides.
bool remoteUrlHasCredential(String? url) => url != null && scrubRemoteUrl(url) != url;

/// A remote verb (Story 11.18), as a Remotes form or the Remove sheet issues it.
sealed class RemoteOp {
  const RemoteOp(this.name);

  /// The remote the verb is about; for an add, the new remote's name.
  final String name;

  /// The name the user typed, which jj validates (the new name for a rename).
  String get typedName => name;

  /// `jj git remote …` as the CLI takes it, each word shell-quoted, credentials hidden, missing values as
  /// placeholders.
  String get command => jjCommand(<String>['git', 'remote', ..._args]); // l10n-ignore: jj command

  List<String> get _args;
}

/// `jj git remote add <name> <url> [--push-url <push>]`.
final class RemoteAdd extends RemoteOp {
  /// Adds [name] at [url], pushing to [pushUrl] when given.
  const RemoteAdd(super.name, {required this.url, this.pushUrl});

  /// The fetch URL.
  final String url;

  /// The push URL, or null to push to [url].
  final String? pushUrl;

  @override
  List<String> get _args => <String>[
    'add', // l10n-ignore: jj command
    if (name.isEmpty) '<name>' else name, // l10n-ignore: jj command placeholder
    if (url.isEmpty) '<url>' else scrubRemoteUrl(url), // l10n-ignore: jj command placeholder
    if (pushUrl case final String push) ...<String>['--push-url', scrubRemoteUrl(push)],
  ];
}

/// `jj git remote rename <old> <new>`.
final class RemoteRename extends RemoteOp {
  /// Renames [name] to [newName].
  const RemoteRename(super.name, this.newName);

  /// The new name.
  final String newName;

  @override
  String get typedName => newName;

  @override
  List<String> get _args => <String>[
    'rename', // l10n-ignore: jj command
    name,
    if (newName.isEmpty) '<new name>' else newName, // l10n-ignore: jj command placeholder
  ];
}

/// `jj git remote set-url <name> [<url>] [--push <push>]`; a null side stays as it is.
final class RemoteSetUrl extends RemoteOp {
  /// Re-points [name]'s [url] and/or [pushUrl].
  const RemoteSetUrl(super.name, {this.url, this.pushUrl});

  /// The new fetch URL, or null to keep it.
  final String? url;

  /// The new push URL, or null to keep it.
  final String? pushUrl;

  @override
  List<String> get _args => <String>[
    'set-url', // l10n-ignore: jj command
    name,
    if (url case final String url) scrubRemoteUrl(url),
    if (pushUrl case final String push) ...<String>['--push', scrubRemoteUrl(push)],
  ];
}

/// `jj git remote remove <name>`.
final class RemoteRemove extends RemoteOp {
  /// Removes [name].
  const RemoteRemove(super.name);

  @override
  List<String> get _args => <String>['remove', name]; // l10n-ignore: jj command
}

/// What a remote verb left to show: a [RemoteRefusal] or a [RemoteWarning].
sealed class RemoteOutcome {
  const RemoteOutcome(this.message);

  /// jj's text, verbatim.
  final String message;
}

/// The plain sentence after a refusal, where the DS defines one.
enum RemoteHelp {
  /// The reserved name `git`.
  reservedName,

  /// A remote with git keys jj doesn't manage.
  nonstandardConfig,
}

/// jj refused the verb: its [message], and the [help] sentence about [name] where one is defined.
final class RemoteRefusal extends RemoteOutcome {
  /// The refusal [message].
  const RemoteRefusal(super.message, {this.help, this.name});

  /// The sentence after it, or null.
  final RemoteHelp? help;

  /// The remote the help names.
  final String? name;
}

/// jj warned after the verb landed: its [message] and its [hint].
final class RemoteWarning extends RemoteOutcome {
  /// The warning [message] with jj's [hint].
  const RemoteWarning(super.message, {required this.hint});

  /// jj's hint.
  final String hint;
}

/// jj's text for [error], a remote verb's failure, as the bridge sends it (the parity oracle proves it is the CLI's);
/// [typedName] is the name the user typed. The three remote codes carry `"<name>\n<jj's message>"`, the help keyed by
/// the code (never parsed from text).
RemoteRefusal remoteRefusal(ZanshinFfiException error, String typedName) =>
    switch ((error.code, error.context?.split('\n'))) {
      ('jj.remote_exists' || 'jj.remote_not_found', [_, final String message]) => RemoteRefusal(message),
      ('jj.remote_nonstandard_config', [final String name, final String message]) => RemoteRefusal(
        message,
        help: RemoteHelp.nonstandardConfig,
        name: name,
      ),
      ('jj.invalid_input', _) => RemoteRefusal(
        settingsErrorText(error),
        help: typedName == 'git' ? RemoteHelp.reservedName : null, // l10n-ignore: jj's reserved remote name
      ),
      _ => RemoteRefusal(settingsErrorText(error)),
    };

/// Starts the jj verb [op] names through [reads]; the future holds jj's warnings.
Future<List<ZanshinWarning>> _remoteVerb(SettingsRepoReads reads, RemoteOp op) => switch (op) {
  RemoteAdd(:final String name, :final String url, :final String? pushUrl) => reads.remoteAdd(
    name: name,
    url: url,
    pushUrl: pushUrl,
  ),
  RemoteRename(:final String name, :final String newName) => reads.remoteRename(name, newName),
  RemoteSetUrl(:final String name, :final String? url, :final String? pushUrl) => reads.remoteSetUrl(
    name: name,
    url: url,
    pushUrl: pushUrl,
  ),
  RemoteRemove(:final String name) => reads.remoteRemove(name),
};
