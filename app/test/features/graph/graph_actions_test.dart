// SPDX-License-Identifier: MIT

// RepoGraphSource against the REAL worker isolate and cdylib (project-context "Worker / isolate testing"): temp
// repositories with the native backend; JJ_CONFIG, GIT_CONFIG_GLOBAL and XDG_CONFIG_HOME are pinned by Makefile.toml's
// test-flutter. Since 10.12 the source lays out through the worker; [_Counting] records the requests.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show BackdropGroup, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart' show graphCardMenuEntries;
import 'package:zanshin/src/features/graph/graph_inspector.dart' show InspectorViewModel;
import 'package:zanshin/src/features/graph/graph_layout.dart'
    show GraphCommitContent, GraphEdgeKind, GraphLayout, jjRevsetSymbol;
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/inspector_diff_view.dart'
    show DiffBlock, DiffGapRow, DiffLineRow, DiffRow, diffBlockRows, diffBlocks, exactRows, ignoringOf;
import 'package:zanshin/src/features/graph/inspector_viewed_store.dart';
import 'package:zanshin/src/features/graph/new_change_button.dart';
import 'package:zanshin/src/features/graph/project_stack_store.dart';
import 'package:zanshin/src/features/graph/view_state_cleanup.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart' show diffContextKey;
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/undo_timeline/operation_changes_model.dart' show RepoOperationChangesSource;
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin/src/l10n/strings.dart' show platformStrings;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsMenuItem, ZsTooltip;

import '../../helpers/bold_marks.dart';
import '../../helpers/fake_projects_environment.dart';
import '../../helpers/fake_undo_timeline.dart' show testOperation;
import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';

/// [RepoGraphSource] recording every layout request.
class _Counting implements GraphSource {
  _Counting(ProjectRepo repo) : _source = RepoGraphSource(repo);

  final RepoGraphSource _source;
  final requests = <GraphRequest>[];

  @override
  Stream<RepoEvent> get events => _source.events;

  @override
  Future<GraphLoad> layout(GraphRequest request) {
    requests.add(request);
    return _source.layout(request);
  }

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) =>
      _source.content(operationId, commitIds);

  @override
  Future<LogDefaults> logDefaults() => _source.logDefaults();

  @override
  Future<StaleRecovery> updateStale() => _source.updateStale();

  @override
  Future<ShowEntry> show(String commitId) => _source.show(commitId);

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  }) => _source.findChanges(operationId, expression, limit: limit, shortPrefixes: shortPrefixes, since: since);
}

/// Waits (real time) until [done] holds, at most 10 s.
Future<void> until(ValueGetter<bool> done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

/// What a draft check answers for what jj found.
typedef FoundAnswer = Future<FoundChanges> Function(FoundChanges found);

/// The answers of jj's that a draft check must not use.
final _unusable = <(String, FoundAnswer)>[
  ('refused', (_) async => throw const ZanshinFfiException('jj.revset_parse_error')),
  ('closed', (_) async => throw RepoHandleClosedError()),
  ('truncated', (found) async => FoundChanges(entries: found.entries, truncated: true, warnings: const [])),
];

/// A repository whose change [second] has a typed draft, and the checks whether that change still exists: jj is asked,
/// then [answer] answers.
class _DraftsCheck {
  _DraftsCheck(
    this.repo,
    this.model,
    this.inspector, {
    required this.first,
    required this.second,
    required this.answer,
  });

  final ProjectRepo repo;
  final GraphViewModel model;
  final InspectorViewModel inspector;
  final String first;
  final String second;

  /// The operation of each question [answer] answered; every layout asks again, a second one of an operation too.
  final asked = <String>[];
  FoundAnswer answer;

  /// Which questions [answer] answers: those whose expression contains this. jj's own answer goes to the others.
  var about = '';

  Future<FoundChanges> find(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  }) async {
    final Future<FoundChanges> found = repo.handle.findChanges(
      operationId,
      expression,
      limit: limit,
      shortPrefixes: shortPrefixes,
      since: since,
    );
    if (!expression.contains(about)) {
      return found;
    }
    asked.add(operationId);
    return answer(await found);
  }
}

/// What whitespace-ignoring rows show (Story 10.41): the changed rows' new texts, the context rows', the gap rows and
/// the whitespace-only parts' folds among them.
typedef _RowSummary = ({List<String> changed, List<String> context, int gaps, int folds});

/// Ralph's `text_field.dart` edit (Story 10.41): a `TextField` wrapped in `Semantics(`.
const _textFieldOld =
    '  Widget build(BuildContext context) {\n'
    '    final prefixIcon = this.prefixIcon;\n'
    '    final opacity = enabled ? 1.0 : 0.38;\n'
    '\n'
    '    return TextField(\n'
    '      controller: controller,\n'
    '      enabled: enabled,\n'
    '      style: textStyle,\n'
    '      keyboardType: keyboardType,\n'
    '      textInputAction: textInputAction,\n'
    '      textCapitalization: textCapitalization,\n'
    '      autocorrect: autocorrect,\n'
    '      enableSuggestions: enableSuggestions,\n'
    '      focusNode: focusNode,\n'
    '      obscureText: obscureText,\n'
    '      decoration: InputDecoration(\n'
    '        label: label,\n'
    '        hintText: hintText,\n'
    '        helperText: helperText,\n'
    '        error: error,\n'
    '        prefixIcon: prefixIcon != null ? Opacity(opacity: opacity, child: prefixIcon) : null,\n'
    '        suffixIcon: _buildTrailing(),\n'
    '        counterText: counterText,\n'
    '        alignLabelWithHint: alignLabelWithHint,\n'
    '      ),\n'
    '      onChanged: onChanged,\n'
    '      onSubmitted: onSubmitted,\n'
    '      autofocus: autofocus,\n'
    '      maxLength: maxLength,\n'
    '      minLines: minLines,\n'
    '      maxLines: maxLines,\n'
    '      buildCounter: buildCounter,\n'
    '    );\n'
    '  }\n'
    '}\n';

/// Lets the watcher's debounced events of what just ran arrive.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  setUpIconRegistry();
  ZanshinWorker? started;
  late Directory temp;

  // Not in a setUpAll: the tests that only build commands need no worker, so they also run without the pinned config.
  Future<ZanshinWorker> worker() async => started ??= await startTestWorker();
  Future<WorkerProjectRepos> repos() async => WorkerProjectRepos(await worker());

  tearDownAll(() => started?.close());

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('graph_actions_test');
  });

  tearDown(() => temp.delete(recursive: true));

  String pathOf(String name) => '${temp.resolveSymbolicLinksSync()}/$name';

  /// A new native-backend (or, with [git], non-colocated Git-backend) repository [name], open through the project
  /// adapter.
  Future<ProjectRepo> openRepo(String name, {bool git = false}) async {
    final String path = pathOf(name);
    await Directory(path).create();
    await (await (await worker()).initRepo(path, backend: git ? 1 : 0, noColocate: git)).close();
    final ProjectRepo repo = await (await repos()).open(path);
    addTearDown(repo.close);
    return repo;
  }

  /// The inspector of [model]'s selection in the repository [name].
  InspectorViewModel inspectorOf(ProjectRepo repo, GraphViewModel model, SettingsStore settings, String name) {
    final inspector = InspectorViewModel(
      graph: model,
      details: RepoGraphDetails(repo, FakeProjectsEnvironment(), root: pathOf(name)),
      viewed: ProjectViewedStore(settings, pathOf(name)),
      settings: settings,
    );
    addTearDown(inspector.dispose);
    return inspector;
  }

  Future<void> describeAt(ProjectRepo repo, String description) async {
    final WorkingCopyStatus status = await repo.handle.status();
    await repo.handle.describe(changeId: status.workingCopyChangeId!, description: description);
  }

  test('a describe through the handle fires exactly one more layout request', () async {
    final ProjectRepo repo = await openRepo('describe');
    final source = _Counting(repo);
    final List<GraphRequest> requests = source.requests;
    final model = GraphViewModel()..init(source);
    addTearDown(model.dispose);
    await until(() => model.layout != null);
    final LogDefaults defaults = await repo.handle.logDefaults();
    expect(requests.first.revset, defaults.log, reason: 'the effective revsets.log, read through the handle');
    await settle();
    final int before = requests.length;

    await describeAt(repo, 'from the graph test');
    // Under load the event can come late: wait for the new request, then give a stray second one time to show.
    await until(() => requests.length > before);
    await settle();
    expect(requests, hasLength(before + 1));
  });

  test("the source's events are its own handle's, every kind", () async {
    final ProjectRepo a = await openRepo('a');
    final ProjectRepo b = await openRepo('b');
    final events = <RepoEvent>[];
    final StreamSubscription<RepoEvent> subscription = RepoGraphSource(a).events.listen(events.add);
    addTearDown(subscription.cancel);

    await describeAt(b, 'in b');
    await settle();
    expect(events, isEmpty);

    await describeAt(a, 'in a');
    await settle();
    expect(events.whereType<OpHeadsChangedEvent>(), isNotEmpty);

    // A heartbeat (the stale state's exit) comes through too: re-write the checkout file with the same bytes, the
    // recipe of worker_project_repos_test.dart's heartbeat test.
    events.clear();
    final checkout = File('${pathOf('a')}/.jj/working_copy/checkout');
    checkout.writeAsBytesSync(checkout.readAsBytesSync());
    await until(() => events.whereType<WorkingCopyHeartbeatEvent>().isNotEmpty);
    expect(events.every((event) => event.handleId == a.handle.handleId), isTrue);
  });

  test('updateStale passes through: a fresh working copy is not stale', () async {
    final ProjectRepo repo = await openRepo('fresh');
    final StaleRecovery recovery = await RepoGraphSource(repo).updateStale();
    expect(recovery.outcome, StaleRecoveryOutcome.notStale);
  });

  // Story 10.19: the gap request matches `Change.parents` against the layout's keys.
  test('show passes through: the child\'s parents are the layout keys of its parent cards', () async {
    final ProjectRepo repo = await openRepo('show');
    final String first = (await repo.handle.status()).workingCopyChangeId!;
    final String second = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
    final model = GraphViewModel()..init(RepoGraphSource(repo));
    addTearDown(model.dispose);
    await until(() => model.layout?.indexOfKey(second) != null && model.layout?.indexOfKey(first) != null);
    final GraphLayout layout = model.layout!;
    final ShowEntry entry = await RepoGraphSource(repo).show(layout.commitIdOf(layout.indexOfKey(second)!));
    expect(entry.change.parents, contains(layout.keyOf(layout.indexOfKey(first)!)));
  });

  test(
    'Story 10.40: diffContext reads the workspace stack as jj diff does and says when the repo sets it; '
    'setDiffContext writes it at user scope',
    () async {
      final ProjectRepo repo = await openRepo('context');
      final env = FakeProjectsEnvironment();
      final details = RepoGraphDetails(repo, env, root: pathOf('context'));
      expect(await details.diffContext(), (lines: 3, fromRepo: false), reason: "no entry: jj's default");
      ConfigEntry entry(String value, ConfigValueSource source) =>
          ConfigEntry(name: diffContextKey, value: value, source: source, path: null, overridden: false);
      for (final (String value, int? lines) in <(String, int?)>[('5', 5), ('"many"', null), ('-1', null)]) {
        env.configEntries[diffContextKey] = <ConfigEntry>[entry(value, ConfigValueSource.user)];
        expect(await details.diffContext(), (lines: lines, fromRepo: false), reason: value);
      }
      final ConfigEntry userThree = entry('3', ConfigValueSource.user);
      // The repo layer wins, as in `jj diff` inside the workspace.
      env.configEntries[diffContextKey] = <ConfigEntry>[
        userThree,
        entry('7', ConfigValueSource.repo),
      ];
      expect(await details.diffContext(), (lines: 7, fromRepo: true));
      env.configEntries[diffContextKey] = <ConfigEntry>[entry('4', ConfigValueSource.workspace)];
      expect(await details.diffContext(), (lines: 4, fromRepo: true));
      env
        ..configEntries[diffContextKey] = <ConfigEntry>[userThree]
        // What jj lists after the write: the user layer holds the value sent.
        ..onConfigSet = (_, name, value) => env.configEntries[name] = <ConfigEntry>[
          entry(value, ConfigValueSource.user),
        ];
      var writes = 0;
      void count() => writes++;
      env.configWrites.addListener(count);
      await details.setDiffContext(10);
      env.configWrites.removeListener(count);
      expect(env.configCalls, <String>['set user diff.color-words.context 10']);
      expect(writes, 1, reason: 'the open diff reloads on it');
      expect(await details.diffContext(), (lines: 10, fromRepo: false));
    },
  );

  test(
    'splitLegacyBookmarks reads split.legacy-bookmark-behavior in the workspace; a non-boolean is null, '
    'a refused read throws',
    () async {
      final ProjectRepo repo = await openRepo('legacy');
      final env = FakeProjectsEnvironment();
      final details = RepoGraphDetails(repo, env, root: pathOf('legacy'));
      const key = 'split.legacy-bookmark-behavior';
      expect(await details.splitLegacyBookmarks(), isNull, reason: 'a missing name');
      expect(env.configGetReads.single, '$key ${pathOf('legacy')}');
      for (final (String value, bool? legacy) in <(String, bool?)>[('true', true), ('false', false), ('"yes"', null)]) {
        env.configValues[key] = value;
        expect(await details.splitLegacyBookmarks(), legacy, reason: value);
      }
      env.configGetFailure = const ZanshinFfiException('jj.config_error', 'bad config');
      await expectLater(details.splitLegacyBookmarks(), throwsA(isA<ZanshinFfiException>()));
    },
  );

  test('Story 10.40: the operation view reads the workspace stack too; the repo or workspace layer says so', () async {
    final ProjectRepo repo = await openRepo('op-context');
    final env = FakeProjectsEnvironment();
    final source = RepoOperationChangesSource(repo, environment: env, root: pathOf('op-context'));
    ConfigEntry entry(String value, ConfigValueSource source) =>
        ConfigEntry(name: diffContextKey, value: value, source: source, path: null, overridden: false);
    expect(await source.diffContext(), (lines: 3, fromRepo: false), reason: "no entry: jj's default");
    env.configEntries[diffContextKey] = <ConfigEntry>[
      entry('3', ConfigValueSource.user),
      entry('7', ConfigValueSource.repo),
    ];
    expect(await source.diffContext(), (lines: 7, fromRepo: true));
    env.configEntries[diffContextKey] = <ConfigEntry>[entry('4', ConfigValueSource.workspace)];
    expect(await source.diffContext(), (lines: 4, fromRepo: true));
    env.configEntries[diffContextKey] = <ConfigEntry>[entry('5', ConfigValueSource.user)];
    expect(await source.diffContext(), (lines: 5, fromRepo: false));
  });

  test('the operation view names each commit as it was at the shown operation, not as a later one left it', () async {
    final ProjectRepo repo = await openRepo('op-names');
    final source = RepoOperationChangesSource(repo, environment: FakeProjectsEnvironment(), root: pathOf('op-names'));
    final Change empty = (await repo.handle.show(revset: '@')).single.change;
    final String first = (await repo.handle.describe(changeId: empty.id, description: 'first')).newOpId;
    final Change described = (await repo.handle.show(revset: '@')).single.change;
    await repo.handle.describe(changeId: empty.id, description: 'second');

    Map<String, int?> offsets(Iterable<(String, int?)> rows) => <String, int?>{for (final (id, n) in rows) id: n};
    final ids = <String>{empty.commitId, described.commitId};
    final List<FoundChange> names = await source.names(first, ids);
    expect(offsets(names.map((n) => (n.commitId, n.changeOffset))), <String, int?>{
      described.commitId: null,
      empty.commitId: 1,
    });
    expect(names.map((n) => n.changePrefixLen), everyElement(prefixBesideRoot(empty.id)), reason: empty.id);
    final List<ShowEntry> atHead = await source.show(ids.join(' | '));
    expect(offsets(atHead.map((e) => (e.change.commitId, e.change.changeOffset))), <String, int?>{
      described.commitId: 1,
      empty.commitId: 2,
    }, reason: 'the second describe hid the first one');
  });

  test("Story 10.24: RepoGraphDetails.diff reads the summary and a focused file's hunks", () async {
    final ProjectRepo repo = await openRepo('diff');
    final String root = pathOf('diff');
    File('$root/a.txt').writeAsStringSync('one\ntwo\n');
    File('$root/b.txt').writeAsStringSync('x\n');
    final details = RepoGraphDetails(repo, FakeProjectsEnvironment(), root: root);
    // A commit id, as the inspector passes it (`show` snapshots the new files first).
    final String commitId = (await details.show('@')).change.commitId;
    final Diff summary = await details.diff(commitId, summary: true);
    expect(summary.commitIds, <String>[commitId]);
    expect(summary.files.map((f) => f.path), <String>['a.txt', 'b.txt']);
    expect(summary.files.map((f) => (f.added, f.removed)), <(int, int)>[(2, 0), (1, 0)]);
    expect(summary.files.every((f) => f.hunks.isEmpty && f.fingerprint.isNotEmpty), isTrue);

    final Diff focused = await details.diff(commitId, paths: <String>['a.txt']);
    final FileDiff file = focused.files.single;
    expect(file.path, 'a.txt');
    expect(file.hunks.single.lines.map((l) => (l.kind, l.text)), <(HunkLineKind, String)>[
      (HunkLineKind.added, 'one\n'),
      (HunkLineKind.added, 'two\n'),
    ]);
    expect(file.fingerprint, summary.files.first.fingerprint);
  });

  // Story 10.9: RepoGraphActions over the opened handle, through GraphViewModel.run, then the reload. `RepoHandle` is a
  // final class with no fake, so the mapping is witnessed here.
  test(
    'GraphEdit through RepoGraphActions and the model moves @, then requests a layout; its undo moves it back',
    () async {
      final ProjectRepo repo = await openRepo('action');
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      final String second = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      final source = _Counting(repo);
      final List<GraphRequest> requests = source.requests;
      final model = GraphViewModel()..init(source, actions: RepoGraphActions(repo));
      addTearDown(model.dispose);
      await until(() => model.layout != null);
      await settle();
      final int before = requests.length;
      final Matcher done = isA<GraphActionDone>();

      expect(await model.run(GraphEdit(first)), done);
      expect((await repo.handle.status()).workingCopyChangeId, first);
      await until(() => requests.length > before);

      expect(model.undoable?.action, isA<GraphEdit>());
      expect(await model.undoLast(), done);
      expect((await repo.handle.status()).workingCopyChangeId, second);
      expect(await model.redoLast(), done);
      expect((await repo.handle.status()).workingCopyChangeId, first);
    },
  );

  group('RepoGraphActions maps each verb to its handle call (real repo)', () {
    /// A repo with `first` (holding a file) under @ `second`, and a model running actions on it.
    Future<(ProjectRepo, GraphViewModel, String, String)> setUpRepo(String name) async {
      final ProjectRepo repo = await openRepo(name);
      File('${pathOf(name)}/a.txt').writeAsStringSync('a\n');
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      final String second = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      final model = GraphViewModel()..init(RepoGraphSource(repo), actions: RepoGraphActions(repo));
      addTearDown(model.dispose);
      await until(() => model.layout != null);
      return (repo, model, first, second);
    }

    test('bookmark delete of a glob-like name deletes only that name', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('delete');
      await repo.handle.bookmarkCreate(<String>['f*', 'foo'], revision: first);
      expect(await model.run(const GraphBookmarkDelete(<String>['f*'])), isA<GraphActionDone>());
      expect((await repo.handle.bookmarks()).map((b) => b.name), <String>['foo']);
    });

    test('bookmark move --to takes revset text: @-, a bookmark name, trunk()', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('move-to');
      await repo.handle.bookmarkCreate(<String>['b'], revision: second);
      Future<String?> targetOf(String name) async =>
          (await repo.handle.bookmarks()).singleWhere((b) => b.name == name).target;
      final Matcher done = isA<GraphActionDone>();
      expect(await model.run(const GraphBookmarkMove(<String>['b'], to: '@-')), done);
      expect(await targetOf('b'), first);
      await repo.handle.bookmarkCreate(<String>['main'], revision: second);
      expect(await model.run(const GraphBookmarkMove(<String>['b'], to: 'main')), done);
      expect(await targetOf('b'), second);
      // No remote: trunk() is root().
      expect(await model.run(const GraphBookmarkMove(<String>['b'], to: 'trunk()')), done);
      expect(await targetOf('b'), 'z' * 32);
    });

    test("revert lands the new change as @'s parent", () async {
      final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('revert');
      final GraphActionResult result = await model.run(GraphRevert(first));
      final String born = (result as GraphActionDone).outcome.born.single;
      expect((await repo.handle.status()).parentChangeId, born);
    });

    test('Story 10.36: absorb moves @\'s hunk into the change that last changed the line, which flashes', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('absorb');
      File('${pathOf('absorb')}/a.txt').writeAsStringSync('changed\n');
      final GraphActionResult result = await model.run(GraphAbsorb(second));
      final GraphOutcome outcome = (result as GraphActionDone).outcome;
      expect(outcome.undoable, isTrue);
      expect(outcome.flash, <String>[first]);
      expect(
        () => RepoGraphActions(repo).run(GraphAbsorb(second)),
        throwsArgumentError,
        reason: 'absorb runs through absorb()',
      );
    });

    Future<String> descriptionOf(ProjectRepo repo, String id) async =>
        (await repo.handle.show(revset: id)).single.change.description.trim();

    Future<Map<String, String?>> bookmarksOf(ProjectRepo repo) async => <String, String?>{
      for (final Bookmark bookmark in await repo.handle.bookmarks()) bookmark.name: bookmark.target,
    };

    Future<List<String>> parentsOf(ProjectRepo repo, String id) async =>
        (await repo.handle.show(revset: id)).single.change.parents;

    test('Story 10.10: rebase -s … -o and -r … -A land the parents the commands name', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('rebase');
      // A sibling `third` on `first`; @ moves to it (second holds a file, so it is not abandoned as an empty @).
      File('${pathOf('rebase')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.show(revset: second);
      final String third = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      final GraphActionResult moved = await model.run(GraphRebase(source: <String>[second], onto: <String>[third]));
      final Matcher done = isA<GraphActionDone>();
      expect(moved, done, reason: moved is GraphActionRefused ? '${moved.error}' : null);
      expect(await parentsOf(repo, second), <String>[third]);
      expect(
        await model.run(GraphRebase(revisions: <String>[second], insertAfter: <String>[first])),
        done,
      );
      expect(await parentsOf(repo, second), <String>[first]);
      expect(await parentsOf(repo, third), <String>[second], reason: '-A inserts it between first and third');
    });

    test('Story 10.10: duplicate … -o puts the copy on the target', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('duplicate');
      File('${pathOf('duplicate')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.show(revset: second);
      final String third = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      final GraphActionResult result = await model.run(
        GraphDuplicate(revisions: <String>[second], onto: <String>[third]),
      );
      final String copy = (result as GraphActionDone).outcome.born.single;
      expect(await parentsOf(repo, copy), <String>[third]);
      expect(await parentsOf(repo, second), <String>[first], reason: 'the original stays');
    });

    test('describe sets the description of its change', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('describe-action');
      expect(await model.run(GraphDescribe(first, 'from the runner')), isA<GraphActionDone>());
      expect(await descriptionOf(repo, first), 'from the runner');
    });

    test('abandon removes its change', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('abandon');
      expect(await model.run(GraphAbandon(<String>[first])), isA<GraphActionDone>());
      expect((await repo.handle.status()).parentChangeId, isNot(first));
    });

    test('squash -r -m -k: the message lands on the destination and the emptied source stays', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('squash');
      // jj squashes nothing (and sets no message) from an empty source kept with -k: give @ a file.
      File('${pathOf('squash')}/b.txt').writeAsStringSync('b\n');
      final GraphActionResult result = await model.run(
        GraphSquash(revision: second, message: const <String>['squashed'], keepEmptied: true),
      );
      expect(result, isA<GraphActionDone>());
      expect(await descriptionOf(repo, first), 'squashed');
      expect((await repo.handle.status()).workingCopyChangeId, second);
    });

    List<String> filesOf(ShowEntry entry) => <String>[for (final FileChange f in entry.fileChanges) f.path];

    test('Story 10.25: commit of one of two files leaves the other in the new @', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('commit');
      final String root = pathOf('commit');
      File('$root/b.txt').writeAsStringSync('b\n');
      File('$root/c.txt').writeAsStringSync('c\n');
      await repo.handle.show(revset: second);
      final GraphActionResult result = await model.run(
        GraphCommit(second, message: const <String>['Fix', 'Body'], paths: const <String>['b.txt']),
      );
      final String born = (result as GraphActionDone).outcome.born.single;
      expect((await repo.handle.status()).workingCopyChangeId, born);
      final ShowEntry committed = (await repo.handle.show(revset: second)).single;
      expect(committed.change.description, 'Fix\n\nBody\n');
      expect(filesOf(committed), <String>['b.txt']);
      expect(filesOf((await repo.handle.show(revset: born)).single), <String>['c.txt']);
    });

    test('Story 10.25: split through the runner keeps the selected files on the change, the rest on a new @', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('split');
      final String root = pathOf('split');
      File('$root/b.txt').writeAsStringSync('b\n');
      File('$root/c.txt').writeAsStringSync('c\n');
      // `show` snapshots the new files into @ first, as the inspector's read does.
      await repo.handle.show(revset: second);
      final GraphActionResult result = await model.run(
        GraphSplit(second, message: const <String>['Part'], paths: const <String>['b.txt']),
      );
      final String rest = (result as GraphActionDone).outcome.born.single;
      expect(result.outcome.undoable, isTrue, reason: 'the split copy carries committed');
      expect(model.undoable?.action, isA<GraphSplit>());
      final ShowEntry selected = (await repo.handle.show(revset: second)).single;
      expect(selected.change.description, 'Part\n');
      expect(filesOf(selected), <String>['b.txt']);
      expect(filesOf((await repo.handle.show(revset: rest)).single), <String>['c.txt']);
      expect((await repo.handle.status()).workingCopyChangeId, rest, reason: '@ ends on the remaining commit');
    });

    test("Story 10.25: split selecting every path carries jj's split-all-selected warning", () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('split-all');
      File('${pathOf('split-all')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.show(revset: second);
      final GraphActionResult result = await model.run(
        GraphSplit(second, message: const <String>['All'], paths: const <String>['b.txt']),
      );
      expect(
        (result as GraphActionDone).outcome.warnings.map((w) => w.code),
        contains(ZanshinWarningCode.splitAllSelected),
      );
    });

    test("an ignore carries jj's warning about a file that is not in @", () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('ignore-gone');
      File('${pathOf('ignore-gone')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.show(revset: second);
      final GraphActionResult result = await model.run(
        const GraphIgnore(
          path: 'b.txt',
          place: IgnorePlace.project,
          rule: '/b.txt',
          untrack: <String>['b.txt', 'nope'],
        ),
      );
      expect(
        (result as GraphActionDone).outcome.warnings.map((w) => w.code),
        contains(ZanshinWarningCode.pathsUnmatched),
      );
    });

    /// A repo whose @ changes lines 2, 15 and 28 of the 30-line `x.txt` of its parent: three sections.
    Future<(ProjectRepo, GraphViewModel, String, List<HunkKey>, List<String>)> threeHunkRepo(String name) async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo(name);
      final file = File('${pathOf(name)}/x.txt');
      final lines = <String>[for (var i = 1; i <= 30; i++) 'line $i\n'];
      file.writeAsStringSync(lines.join());
      await repo.handle.show(revset: second);
      final String at = (await repo.handle.newChange(<String>[second])).newChangeIds.single;
      lines
        ..[1] = 'one\n'
        ..[14] = 'two\n'
        ..[27] = 'three\n';
      final String edited = lines.join();
      file.writeAsStringSync(edited);
      final ShowEntry entry = (await repo.handle.show(revset: at)).single;
      final List<HunkKey> sections = (await repo.handle.diff(revision: at)).files.single.sections;
      expect(sections, hasLength(3));
      return (repo, model, at, sections, entry.parentTreeIds);
    }

    /// The new text of every added or changed (color-words inlined) line.
    Future<List<String>> addedLines(ProjectRepo repo, String id) async => <String>[
      for (final FileDiff file in (await repo.handle.diff(revision: id)).files)
        for (final Hunk hunk in file.hunks)
          for (final HunkLine line in hunk.lines)
            if (line.kind == HunkLineKind.added || line.kind == HunkLineKind.changed)
              <String>[
                for (final Segment segment in line.segments)
                  if (segment.kind != SegmentKind.removed) segment.text,
              ].join(),
    ];

    test('Story 10.26: commit -i of hunks 1 and 3 of three leaves hunk 2 in the new @', () async {
      final (ProjectRepo repo, GraphViewModel model, String at, List<HunkKey> sections, List<String> left) =
          await threeHunkRepo('commit-hunks');
      final GraphActionResult result = await model.run(
        GraphCommit(
          at,
          message: const <String>['Part'],
          hunks: HunkChoice(
            left: left,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections.first, sections[2]]),
            ],
          ),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String born = (result as GraphActionDone).outcome.born.single;
      expect((await repo.handle.status()).workingCopyChangeId, born);
      expect((await repo.handle.show(revset: at)).single.change.description, 'Part\n');
      expect(await addedLines(repo, at), <String>['one\n', 'three\n']);
      expect(await addedLines(repo, born), <String>['two\n'], reason: 'hunk 2 stays in the new @');
    });

    test(
      'Story 10.38: one hunk of three parts at context 3; committing the second part leaves the other two',
      () async {
        final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('commit-part');
        final file = File('${pathOf('commit-part')}/x.txt');
        final lines = <String>[for (var i = 1; i <= 14; i++) 'line $i\n'];
        file.writeAsStringSync(lines.join());
        await repo.handle.show(revset: second);
        final String at = (await repo.handle.newChange(<String>[second])).newChangeIds.single;
        // Three unchanged lines between the changes: context 3 joins them into one hunk.
        lines
          ..[1] = 'one\n'
          ..[5] = 'two\n'
          ..[9] = 'three\n';
        final String edited = lines.join();
        file.writeAsStringSync(edited);
        final ShowEntry entry = (await repo.handle.show(revset: at)).single;
        final FileDiff diff = (await repo.handle.diff(revision: at)).files.single;
        final Hunk hunk = diff.hunks.single;
        expect(hunk.sections, hasLength(3));
        // The part of each changed line, by its new text.
        final parts = <int?>[for (final DiffRow row in exactRows(hunk)) (row as DiffLineRow).part];
        final partOf = <String, int?>{
          for (var i = 0; i < hunk.lines.length; i++)
            if (hunk.lines[i].kind != HunkLineKind.context)
              hunk.lines[i].segments.where((s) => s.kind != SegmentKind.removed).map((s) => s.text).join(): parts[i],
        };
        expect(partOf['one\n'], 0);
        expect(partOf['two\n'], 1);
        expect(partOf['three\n'], 2);

        final GraphActionResult result = await model.run(
          GraphCommit(
            at,
            message: const <String>['Part'],
            hunks: HunkChoice(
              left: entry.parentTreeIds,
              files: <FileSelection>[
                FileSelection.hunks('x.txt', <HunkKey>[hunk.sections[1]]),
              ],
            ),
          ),
        );
        expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
        final String born = (result as GraphActionDone).outcome.born.single;
        expect(await addedLines(repo, at), <String>['two\n']);
        expect(await addedLines(repo, born), <String>['one\n', 'three\n'], reason: 'the other two parts stay');
      },
    );

    /// Story 10.33: a repo whose @ rewrites `x.txt` from [before] to [after]; @'s change id and `show` entry.
    Future<(ProjectRepo, GraphViewModel, String, ShowEntry)> rewriteRepo(
      String name,
      String before,
      String after,
    ) async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo(name);
      final file = File('${pathOf(name)}/x.txt')..writeAsStringSync(before);
      await repo.handle.show(revset: second);
      final String at = (await repo.handle.newChange(<String>[second])).newChangeIds.single;
      file.writeAsStringSync(after);
      return (repo, model, at, (await repo.handle.show(revset: at)).single);
    }

    /// What the inspector shows of `x.txt` at [commitId] with [mode] ignored (Story 10.41): the exact read's hunks as
    /// blocks over the read at [mode] — the inspector's two reads, through [RepoGraphDetails] — and their rows.
    Future<({FileDiff exact, FileDiff ignoring, List<DiffBlock> blocks, List<DiffRow> rows})> shown(
      ProjectRepo repo,
      String commitId,
      DiffWhitespace mode, {
      bool revealed = false,
    }) async {
      final details = RepoGraphDetails(repo, FakeProjectsEnvironment(), root: temp.path);
      final FileDiff exact = (await details.diff(commitId, paths: const <String>['x.txt'])).files.single;
      final Diff read = await details.diff(commitId, paths: const <String>['x.txt'], whitespace: mode);
      final FileDiff ignoring = ignoringOf('x.txt', read.files.where((file) => file.path == 'x.txt').firstOrNull);
      final List<DiffBlock> blocks = diffBlocks(exact, ignoring);
      return (
        exact: exact,
        ignoring: ignoring,
        blocks: blocks,
        rows: <DiffRow>[for (final DiffBlock block in blocks) ...diffBlockRows(block, revealed: revealed)],
      );
    }

    String newText(HunkLine line) =>
        line.segments.where((s) => s.kind != SegmentKind.removed).map((s) => s.text).join();

    /// The new texts (trimmed) of the changed rows and of the context rows, the gap rows and the folds among them.
    _RowSummary summaryOf(List<DiffRow> rows) {
      final Iterable<DiffGapRow> gapRows = rows.whereType<DiffGapRow>();
      return (
        changed: <String>[
          for (final DiffRow row in rows)
            if (row case DiffLineRow(:final HunkLine line) when line.kind != HunkLineKind.context) newText(line).trim(),
        ],
        context: <String>[
          for (final DiffRow row in rows)
            if (row case DiffLineRow(:final HunkLine line) when line.kind == HunkLineKind.context) newText(line).trim(),
        ],
        gaps: gapRows.length,
        folds: gapRows.where((gap) => gap.part != null).length,
      );
    }

    test(
      'Story 10.33: a Padding wrap at -b: only the new lines stay changed, the re-indented ones read as context',
      () async {
        final (ProjectRepo repo, _, _, ShowEntry entry) = await rewriteRepo(
          'padding-b',
          'build(\n  child: Foo(\n    a: 1,\n  ),\n)\n',
          'build(\n  child: Padding(\n    padding: p,\n    child: Foo(\n      a: 1,\n    ),\n  ),\n)\n',
        );
        final (:FileDiff exact, ignoring: _, blocks: _, :List<DiffRow> rows) = await shown(
          repo,
          entry.change.commitId,
          DiffWhitespace.ignoreSpaceChange,
        );
        expect(exact.hunks, isNotEmpty);
        final List<String> changed = summaryOf(rows).changed;
        expect(changed, containsAll(<String>['child: Padding(', 'padding: p,']));
        expect(changed.toSet().difference(<String>{'child: Padding(', 'padding: p,', '),'}), isEmpty);
        expect(summaryOf(rows).context, containsAll(<String>['child: Foo(', 'a: 1,']), reason: 'the re-indented lines');
      },
    );

    test('Story 10.41: text_field.dart under -w shows exactly the ignoring read: one block, one gap of 21, +4 −1, one '
        'part tying both exact sections; committing that part commits the new file whole', () async {
      final (ProjectRepo repo, GraphViewModel model, String at, ShowEntry entry) = await rewriteRepo(
        'text-field',
        _textFieldOld,
        _textFieldNew(),
      );
      final (:FileDiff exact, :FileDiff ignoring, :List<DiffBlock> blocks, :List<DiffRow> rows) = await shown(
        repo,
        entry.change.commitId,
        DiffWhitespace.ignoreAllSpace,
      );
      final DiffBlock block = blocks.single;
      expect(block.exact, same(exact.hunks.single));
      expect((block.hunk.added, block.hunk.removed), (4, 1));
      // Section 2 (old 26–32 removed) pairs with new 28–34 in section 1: tied into one part, one checkbox.
      expect(exact.sections, hasLength(2));
      expect(block.parts, <List<HunkKey>>[exact.sections]);
      expect(block.hunk.sections, exact.sections);
      // The line rows are the ignoring read's lines, in order; one gap stands for the 21 lines jj skips.
      expect(
        <HunkLine>[for (final DiffRow row in rows) ?(row is DiffLineRow ? row.line : null)],
        <HunkLine>[for (final Hunk hunk in ignoring.hunks) ...hunk.lines],
      );
      final DiffGapRow gap = rows.whereType<DiffGapRow>().single;
      final HunkLine firstSkipped = gap.lines.first;
      expect((gap.count, gap.lines.length, firstSkipped.left, firstSkipped.right), (21, 21, 9, 11));
      expect(
        rows.whereType<DiffLineRow>().where((row) => row.line.kind == HunkLineKind.removed && row.line.left! > 25),
        isEmpty,
        reason: 'nothing removed below buildCounter',
      );
      expect(ignoring.whitespaceLines, hasLength(27));

      // A pick opens the gap without Hide.
      final DiffGapRow picked = diffBlockRows(block, revealed: true).whereType<DiffGapRow>().single;
      expect((picked.open, picked.hideable), (true, false));

      final GraphActionResult result = await model.run(
        GraphCommit(
          at,
          message: const <String>['Wrap'],
          hunks: HunkChoice(
            left: entry.parentTreeIds,
            files: <FileSelection>[FileSelection.hunks('x.txt', block.hunk.sections)],
          ),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String committed = utf8.decode(
        (await repo.handle.fileShow(paths: const <String>['x.txt'], revision: at)).files.single.content,
      );
      expect(committed, _textFieldNew(), reason: 'no field twice, balanced brackets');
    });

    test('Story 10.41: under -w a section no row touches joins the pick; committing the hunk commits the new file '
        'whole', () async {
      // Exact anchors on ppp: A removes lll at the top, B re-indents the qs and adds lll. -w anchors on lll and reads
      // ppp as moved, so no row touches A; picking B alone would commit lll twice.
      const after = 'ppp\nlll\n  q1\n  q2\n  q3\n';
      final (ProjectRepo repo, GraphViewModel model, String at, ShowEntry entry) = await rewriteRepo(
        'untouched-section',
        'lll\nppp\nq1\nq2\nq3\n',
        after,
      );
      final (:FileDiff exact, ignoring: _, :List<DiffBlock> blocks, rows: _) = await shown(
        repo,
        entry.change.commitId,
        DiffWhitespace.ignoreAllSpace,
      );
      expect(exact.sections, hasLength(2));
      final DiffBlock block = blocks.single;
      expect(block.parts, <List<HunkKey>>[exact.sections]);
      expect(block.hunk.sections, exact.sections);
      expect(block.foldParts, isEmpty);

      final GraphActionResult result = await model.run(
        GraphCommit(
          at,
          message: const <String>['Move'],
          hunks: HunkChoice(
            left: entry.parentTreeIds,
            files: <FileSelection>[FileSelection.hunks('x.txt', block.hunk.sections)],
          ),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String committed = utf8.decode(
        (await repo.handle.fileShow(paths: const <String>['x.txt'], revision: at)).files.single.content,
      );
      expect(committed, after, reason: 'lll once');
    });

    test('Story 10.33: a b → a  b folds under -b and -w; a b → ab folds under -w, stays changed under -b', () async {
      const lines = 'one\ntwo\na b\nfour\nfive\n';
      final (ProjectRepo amount, _, _, ShowEntry amountEntry) = await rewriteRepo(
        'space-amount',
        lines,
        lines.replaceFirst('a b', 'a  b'),
      );
      for (final mode in <DiffWhitespace>[
        DiffWhitespace.ignoreSpaceChange,
        DiffWhitespace.ignoreAllSpace,
      ]) {
        final _RowSummary summary = summaryOf((await shown(amount, amountEntry.change.commitId, mode)).rows);
        expect(summary.changed, isEmpty, reason: '$mode');
        expect(summary.folds, 1, reason: '$mode');
      }
      final (ProjectRepo removed, _, _, ShowEntry removedEntry) = await rewriteRepo(
        'space-removed',
        lines,
        lines.replaceFirst('a b', 'ab'),
      );
      final _RowSummary w = summaryOf(
        (await shown(removed, removedEntry.change.commitId, DiffWhitespace.ignoreAllSpace)).rows,
      );
      expect(w.changed, isEmpty);
      expect(w.folds, 1);
      final _RowSummary b = summaryOf(
        (await shown(removed, removedEntry.change.commitId, DiffWhitespace.ignoreSpaceChange)).rows,
      );
      expect(b.folds, 0);
      expect(b.changed, contains('ab'));
    });

    test(
      'Story 10.41: under -w a re-indented line in the context shows with its marks, and committing the part takes it',
      () async {
        final (ProjectRepo repo, GraphViewModel model, String at, ShowEntry entry) = await rewriteRepo(
          'pick-reindent',
          'a\nold\nkeep\nb\nc\nd\ne\nf\ng\nh\n',
          'a\nnew\n  keep\nb\nc\nd\ne\nf\ng\nh\n',
        );
        final String commitId = entry.change.commitId;
        final (:FileDiff exact, ignoring: _, blocks: _, :List<DiffRow> rows) = await shown(
          repo,
          commitId,
          DiffWhitespace.ignoreAllSpace,
        );
        final HunkKey part = exact.hunks.single.sections.single;
        final _RowSummary summary = summaryOf(rows);
        expect(summary.changed, contains('new'));
        expect(summary.changed, isNot(contains('keep')), reason: 'it reads as context');
        final HunkLine keep = rows
            .whereType<DiffLineRow>()
            .map((row) => row.line)
            .singleWhere((line) => line.text == '  keep\n');
        expect(keep.segments.map((s) => (s.kind, s.text)), contains((SegmentKind.added, '  ')), reason: "jj's mark");
        expect(summary.gaps, 0, reason: 'inside the context: no gap row');

        final GraphActionResult result = await model.run(
          GraphCommit(
            at,
            message: const <String>['Part'],
            hunks: HunkChoice(
              left: entry.parentTreeIds,
              files: <FileSelection>[
                FileSelection.hunks('x.txt', <HunkKey>[part]),
              ],
            ),
          ),
        );
        expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
        expect(await addedLines(repo, at), containsAll(<String>['new\n', '  keep\n']));
      },
    );

    test('Story 10.41: under -w a whitespace-only part folds; picking its row commits its lines', () async {
      final lines = <String>[for (var i = 1; i <= 30; i++) 'line $i\n'];
      final after = List<String>.of(lines)
        ..[1] = '    line 2\n'
        ..[27] = 'three\n';
      final (ProjectRepo repo, GraphViewModel model, String at, ShowEntry entry) = await rewriteRepo(
        'pick-fold',
        lines.join(),
        after.join(),
      );
      final (exact: _, ignoring: _, :List<DiffBlock> blocks, :List<DiffRow> rows) = await shown(
        repo,
        entry.change.commitId,
        DiffWhitespace.ignoreAllSpace,
      );
      final _RowSummary summary = summaryOf(rows);
      expect(summary.folds, 1);
      expect(summary.changed, <String>['three']);
      // The fold is the first block's row; its part indexes that block's parts.
      final int fold = blocks.first.foldParts.single;
      final List<HunkKey> part = blocks.first.parts[fold];
      expect(diffBlockRows(blocks.first).whereType<DiffGapRow>().single.part, fold);

      final GraphActionResult result = await model.run(
        GraphCommit(
          at,
          message: const <String>['Indent'],
          hunks: HunkChoice(
            left: entry.parentTreeIds,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', part),
            ],
          ),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String born = (result as GraphActionDone).outcome.born.single;
      expect(await addedLines(repo, at), <String>['    line 2\n'], reason: 'the commit holds the folded lines');
      expect(await addedLines(repo, born), <String>['three\n']);
    });

    test('under -w the tied part splits like its sections picked exactly; jj pairs an exact context line, removed at '
        '-w, with an added line of the tied part', () async {
      // Exact: a→A (S0), then the m line and `  pp` added (S1) above the context o line, and pp removed (S2) below it.
      // At -w the pair pp/`  pp` ties S1 and S2, and the o line reads as moved: removed above the m line, added below
      // the pair. Four words a line: with one, jj inlines o→m as one changed line (max-inline-alternation).
      const before = 'a\nc\no1 o2 o3 o4\npp\n';
      const after = 'A\nc\nm1 m2 m3 m4\n  pp\no1 o2 o3 o4\n';
      final (ProjectRepo wRepo, GraphViewModel wModel, String wAt, ShowEntry wEntry) = await rewriteRepo(
        'tied-split-w',
        before,
        after,
      );
      final (:FileDiff exact, ignoring: _, :List<DiffBlock> blocks, :List<DiffRow> rows) = await shown(
        wRepo,
        wEntry.change.commitId,
        DiffWhitespace.ignoreAllSpace,
      );
      expect(exact.sections, hasLength(3));
      final DiffBlock block = blocks.single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[exact.sections[0]],
        <HunkKey>[exact.sections[1], exact.sections[2]],
      ]);
      // The rows as `kind left right part joined`: the shape the side-by-side fixture in inspector_diff_view_test.dart
      // (`_tiedExact` / `_tiedIgnoring`) stands in for. The o line (exact context) takes a→A's part above the tied
      // part's m line: side by side they share a row.
      expect(
        <String>[
          for (final DiffRow row in rows)
            if (row case DiffLineRow(:final HunkLine line, :final int? part, :final bool joined))
              '${line.kind.name} ${line.left} ${line.right} $part${joined ? ' joined' : ''}',
        ],
        <String>[
          'changed 1 1 0',
          'context 2 2 null',
          'removed 3 null 0 joined',
          'added null 3 1',
          'context 4 4 1',
          'added null 5 1 joined',
        ],
      );
      expect(rows.whereType<DiffLineRow>(), hasLength(rows.length), reason: 'no gap row');

      Future<(String, String)> split(
        GraphViewModel model,
        ProjectRepo repo,
        String at,
        ShowEntry entry,
        List<HunkKey> keys,
      ) async {
        final GraphActionResult result = await model.run(
          GraphSplit(
            at,
            message: const <String>['Part'],
            hunks: HunkChoice(
              left: entry.parentTreeIds,
              files: <FileSelection>[FileSelection.hunks('x.txt', keys)],
            ),
          ),
        );
        expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
        final String rest = (result as GraphActionDone).outcome.born.single;
        Future<String> file(String revision) async => utf8.decode(
          (await repo.handle.fileShow(paths: const <String>['x.txt'], revision: revision)).files.single.content,
        );
        return (await file(at), await file(rest));
      }

      final (ProjectRepo xRepo, GraphViewModel xModel, String xAt, ShowEntry xEntry) = await rewriteRepo(
        'tied-split-exact',
        before,
        after,
      );
      final (String, String) underW = await split(wModel, wRepo, wAt, wEntry, block.parts[1]);
      // The exact view's sections, picked one by one.
      final List<HunkKey> sections = (await shown(xRepo, xEntry.change.commitId, DiffWhitespace.exact)).exact.sections;
      final (String, String) picked = await split(xModel, xRepo, xAt, xEntry, <HunkKey>[sections[1], sections[2]]);
      expect(underW, picked);
      expect(underW.$1, isNot(anyOf(before, after)), reason: 'the split keeps a part only');
      expect(underW.$2, after);
    });

    test('Story 10.26: split -i through the runner keeps the hunk on the change, the rest on its child', () async {
      final (ProjectRepo repo, GraphViewModel model, String at, List<HunkKey> sections, List<String> left) =
          await threeHunkRepo('split-hunks');
      final GraphActionResult result = await model.run(
        GraphSplit(
          at,
          message: const <String>['Middle'],
          hunks: HunkChoice(
            left: left,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections[1]]),
            ],
          ),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String rest = (result as GraphActionDone).outcome.born.single;
      expect(await addedLines(repo, at), <String>['two\n']);
      expect(await addedLines(repo, rest), <String>['one\n', 'three\n']);
    });

    test('Story 10.27: a whole file dropped into another change moves there by path', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('drop-whole');
      File('${pathOf('drop-whole')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.show(revset: second);
      final GraphActionResult result = await model.run(
        GraphSquash(
          from: <String>[second],
          into: first,
          paths: const <String>['b.txt'],
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'b.txt'),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect(filesOf((await repo.handle.show(revset: first)).single), <String>['a.txt', 'b.txt']);
    });

    test('Story 10.27: one hunk of three dropped into the parent moves through its tree; the others stay', () async {
      final (ProjectRepo repo, GraphViewModel model, String at, List<HunkKey> sections, List<String> left) =
          await threeHunkRepo('drop-hunk');
      final String parent = (await repo.handle.show(revset: at)).single.change.parents.single;
      final GraphActionResult result = await model.run(
        GraphSquash(
          from: <String>[at],
          into: parent,
          hunks: HunkChoice(
            left: left,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections[1]]),
            ],
          ),
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect(await addedLines(repo, at), <String>['one\n', 'three\n'], reason: 'the other two hunks stay');
      final List<String> moved = await addedLines(repo, parent);
      expect(moved, contains('two\n'));
      expect(moved, isNot(contains('line 15\n')));
    });

    test('Story 10.27: a hunk dropped "into a new change before" T splits -B T with its tree', () async {
      const name = 'drop-before';
      final ProjectRepo repo = await openRepo(name);
      final file = File('${pathOf(name)}/x.txt');
      final lines = <String>[for (var i = 1; i <= 30; i++) 'line $i\n'];
      file.writeAsStringSync(lines.join());
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      final String middle = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      final String at = (await repo.handle.newChange(<String>[middle])).newChangeIds.single;
      lines
        ..[1] = 'one\n'
        ..[14] = 'two\n'
        ..[27] = 'three\n';
      file.writeAsStringSync(lines.join());
      final ShowEntry entry = (await repo.handle.show(revset: at)).single;
      final List<HunkKey> sections = (await repo.handle.diff(revision: at)).files.single.sections;
      final model = GraphViewModel()..init(RepoGraphSource(repo), actions: RepoGraphActions(repo));
      addTearDown(model.dispose);
      await until(() => model.layout != null);
      final GraphActionResult result = await model.run(
        GraphSplit(
          at,
          message: null,
          hunks: HunkChoice(
            left: entry.parentTreeIds,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections[1]]),
            ],
          ),
          insertBefore: <String>[middle],
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String born = (result as GraphActionDone).outcome.born.single;
      final ShowEntry created = (await repo.handle.show(revset: born)).single;
      expect(created.change.parents, <String>[first]);
      expect((await repo.handle.show(revset: middle)).single.change.parents, <String>[born]);
      expect(await addedLines(repo, born), <String>['two\n']);
      expect(await addedLines(repo, at), <String>['one\n', 'three\n']);
    });

    test('Story 10.27: a file dropped "into a new change after" T splits -A T by path, no -m', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('drop-after');
      File('${pathOf('drop-after')}/b.txt').writeAsStringSync('b\n');
      File('${pathOf('drop-after')}/c.txt').writeAsStringSync('c\n');
      await repo.handle.describe(changeId: second, description: 'orig\n');
      final GraphActionResult result = await model.run(
        GraphSplit(
          second,
          message: null,
          paths: const <String>['b.txt'],
          insertAfter: <String>[first],
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'b.txt'),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String born = (result as GraphActionDone).outcome.born.single;
      final ShowEntry created = (await repo.handle.show(revset: born)).single;
      final ShowEntry rest = (await repo.handle.show(revset: second)).single;
      expect(created.change.parents, <String>[first]);
      expect(filesOf(created), <String>['b.txt']);
      expect(filesOf(rest), <String>['c.txt']);
      expect(created.change.description, 'orig\n');
      expect(rest.change.description, 'orig\n');
    });

    test('Story 10.26: a stale left tree is refused as jj.stale_selection', () async {
      final (_, GraphViewModel model, String at, List<HunkKey> sections, _) = await threeHunkRepo('stale');
      final GraphActionResult result = await model.run(
        GraphCommit(
          at,
          message: const <String>['Part'],
          hunks: HunkChoice(
            left: const <String>['0000000000000000000000000000000000000000'],
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections.first]),
            ],
          ),
        ),
      );
      expect((result as GraphActionRefused).error.code, 'jj.stale_selection');
    });

    test('Story 10.26 (I1): committing a rename with its source path leaves no removal in the new @', () async {
      final ProjectRepo repo = await openRepo('rename', git: true);
      final String root = pathOf('rename');
      File('$root/old.txt').writeAsStringSync('content to rename\n');
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      await repo.handle.newChange(<String>[first]);
      File('$root/old.txt').renameSync('$root/new.txt');
      File('$root/other.txt').writeAsStringSync('other\n');
      final WorkingCopyStatus status = await repo.handle.status();
      final String at = status.workingCopyChangeId!;
      expect(
        status.files.map((f) => (f.path, f.kind, f.fromPath)),
        contains(('new.txt', FileChangeKind.renamed, 'old.txt')),
      );
      final model = GraphViewModel()..init(RepoGraphSource(repo), actions: RepoGraphActions(repo));
      addTearDown(model.dispose);
      final GraphActionResult result = await model.run(
        GraphCommit(at, message: const <String>['Move'], paths: const <String>['new.txt', 'old.txt']),
      );
      final String born = (result as GraphActionDone).outcome.born.single;
      expect(filesOf((await repo.handle.show(revset: born)).single), <String>['other.txt']);
    });

    test('Story 10.26 (I1): commit -i of a rename whole (with its source) and one hunk of another file', () async {
      final ProjectRepo repo = await openRepo('rename-tree', git: true);
      final String root = pathOf('rename-tree');
      final lines = <String>[for (var i = 1; i <= 30; i++) 'line $i\n'];
      File('$root/old.txt').writeAsStringSync('content to rename\n');
      File('$root/x.txt').writeAsStringSync(lines.join());
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      await repo.handle.newChange(<String>[first]);
      File('$root/old.txt').renameSync('$root/new.txt');
      lines
        ..[1] = 'one\n'
        ..[27] = 'three\n';
      final String edited = lines.join();
      File('$root/x.txt').writeAsStringSync(edited);
      final String at = (await repo.handle.status()).workingCopyChangeId!;
      final ShowEntry entry = (await repo.handle.show(revset: at)).single;
      expect(entry.fileChanges.map((f) => (f.path, f.kind)), contains(('new.txt', FileChangeKind.renamed)));
      final List<HunkKey> sections = (await repo.handle.diff(
        revision: at,
        paths: const <String>['x.txt'],
      )).files.single.sections;
      expect(sections, hasLength(2));
      final model = GraphViewModel()..init(RepoGraphSource(repo), actions: RepoGraphActions(repo));
      addTearDown(model.dispose);
      final GraphActionResult result = await model.run(
        GraphCommit(
          at,
          message: const <String>['Move'],
          hunks: HunkChoice(
            left: entry.parentTreeIds,
            files: <FileSelection>[
              const FileSelection.whole('new.txt'),
              const FileSelection.whole('old.txt'),
              FileSelection.hunks('x.txt', <HunkKey>[sections.first]),
            ],
          ),
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String born = (result as GraphActionDone).outcome.born.single;
      expect(filesOf((await repo.handle.show(revset: born)).single), <String>['x.txt'], reason: 'no old.txt removal');
      expect(await addedLines(repo, born), <String>['three\n'], reason: 'the unpicked hunk stays');
      expect(await addedLines(repo, at), <String>['one\n']);
    });

    test('Story 10.53: discarding two of three files on @ leaves the third', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('discard-files');
      final String root = pathOf('discard-files');
      for (final name in <String>['b.txt', 'c.txt', 'd.txt']) {
        File('$root/$name').writeAsStringSync('$name\n');
      }
      await repo.handle.show(revset: second);
      final GraphActionResult result = await model.run(
        GraphRestore(
          second,
          what: const GraphDiffWhat(files: 2, hunks: 2, whole: true),
          paths: const <String>['b.txt', 'c.txt'],
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect((result as GraphActionDone).outcome.undoable, isTrue);
      expect((await repo.handle.status()).workingCopyChangeId, second);
      expect(filesOf((await repo.handle.show(revset: second)).single), <String>['d.txt']);
      expect(File('$root/b.txt').existsSync(), isFalse);
    });

    test('discarding the whole file a.txt, now a directory in @, keeps a.txt/x.txt (root-file:)', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('discard-exact');
      final String root = pathOf('discard-exact');
      File('$root/a.txt').deleteSync();
      File('$root/a.txt/x.txt')
        ..parent.createSync()
        ..writeAsStringSync('x\n');
      await repo.handle.show(revset: second);
      const pick = GraphRestore(
        'unused',
        what: GraphDiffWhat(files: 1, hunks: 1, whole: true),
        paths: <String>['a.txt'],
      );
      expect(pick.command, 'jj restore root-file:a.txt');
      final GraphActionResult result = await model.run(
        GraphRestore(second, what: pick.what, paths: pick.paths),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      // Like `jj restore root-file:a.txt`: the file comes back beside the directory, as a conflict.
      final ResolveList conflicts = await repo.handle.resolveList(revision: second);
      expect(
        <(String, String)>[for (final ConflictedFile f in conflicts.files) (f.path, f.description)],
        <(String, String)>[('a.txt', '2-sided conflict including a directory')],
      );
    });

    /// [setUpRepo] with @ (`second`) turning the file a.txt into the directory a.txt/ with a.txt/x.txt.
    Future<(ProjectRepo, GraphViewModel, String, String)> fileBecameDirectory(String name) async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo(name);
      final String root = pathOf(name);
      File('$root/a.txt').deleteSync();
      File('$root/a.txt/x.txt')
        ..parent.createSync()
        ..writeAsStringSync('x\n');
      await repo.handle.show(revset: second);
      return (repo, model, first, second);
    }

    test('committing the whole file a.txt, now a directory in @, leaves a.txt/x.txt in the new @', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await fileBecameDirectory('commit-exact');
      final GraphActionResult result = await model.run(
        GraphCommit(second, message: const <String>['File'], paths: const <String>['a.txt']),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String born = (result as GraphActionDone).outcome.born.single;
      expect(filesOf((await repo.handle.show(revset: born)).single), <String>['a.txt/x.txt']);
    });

    test('splitting off the whole file a.txt, now a directory in @, leaves a.txt/x.txt in the rest', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await fileBecameDirectory('split-exact');
      final GraphActionResult result = await model.run(
        GraphSplit(second, message: const <String>['File'], paths: const <String>['a.txt']),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      final String rest = (result as GraphActionDone).outcome.born.single;
      expect(filesOf((await repo.handle.show(revset: rest)).single), <String>['a.txt/x.txt']);
    });

    test('squashing the whole file a.txt, now a directory in @, leaves a.txt/x.txt in the source', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await fileBecameDirectory('squash-exact');
      final GraphActionResult result = await model.run(
        GraphSquash(revision: second, paths: const <String>['a.txt']),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect((await repo.handle.status()).workingCopyChangeId, second, reason: 'the source is not emptied');
      expect(filesOf((await repo.handle.show(revset: second)).single), <String>['a.txt/x.txt']);
    });

    test('squashPlan of the whole file a.txt, now a directory in @, combines nothing: the source stays', () async {
      final (ProjectRepo repo, _, String first, String second) = await fileBecameDirectory('plan-exact');
      await repo.handle.describe(changeId: first, description: 'parent text\n');
      await repo.handle.describe(changeId: second, description: 'child text\n');
      final details = RepoGraphDetails(repo, FakeProjectsEnvironment(), root: pathOf('plan-exact'));
      final SquashPlan plan = await details.squashPlan(GraphSquash(revision: second, paths: const <String>['a.txt']));
      expect(plan.combinedDescription, isNull);
    });

    test('Story 10.53: discarding one hunk of three on @ (the complement selected) keeps the other two', () async {
      final (ProjectRepo repo, GraphViewModel model, String at, List<HunkKey> sections, List<String> left) =
          await threeHunkRepo('discard-hunk');
      final ShowEntry entry = (await repo.handle.show(revset: at)).single;
      final GraphActionResult result = await model.run(
        GraphRestore(
          at,
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
          keep: HunkChoice(
            left: left,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections.first, sections[2]]),
            ],
          ),
          right: entry.treeIds,
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect((await repo.handle.opLog(limit: 1)).single.description, startsWith('restore into commit '));
      expect((await repo.handle.status()).workingCopyChangeId, at);
      expect(await addedLines(repo, at), <String>['one\n', 'three\n']);
    });

    test('Story 10.53: a change edited after the pick refuses the partial discard as jj.stale_selection', () async {
      final (ProjectRepo repo, GraphViewModel model, String at, List<HunkKey> sections, List<String> left) =
          await threeHunkRepo('discard-stale');
      final ShowEntry entry = (await repo.handle.show(revset: at)).single;
      File('${pathOf('discard-stale')}/y.txt').writeAsStringSync('new on disk\n');
      final GraphActionResult result = await model.run(
        GraphRestore(
          at,
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
          keep: HunkChoice(
            left: left,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections.first, sections[2]]),
            ],
          ),
          right: entry.treeIds,
        ),
      );
      expect((result as GraphActionRefused).error.code, 'jj.stale_selection');
      expect(await addedLines(repo, at), containsAll(<String>['one\n', 'two\n', 'three\n']), reason: 'nothing changed');
    });

    test('Story 10.53: discarding a hunk of the change below @ keeps @\'s own file and rebases @', () async {
      final (ProjectRepo repo, GraphViewModel model, String below, List<HunkKey> sections, List<String> left) =
          await threeHunkRepo('discard-below');
      final String root = pathOf('discard-below');
      final String at = (await repo.handle.newChange(<String>[below])).newChangeIds.single;
      File('$root/y.txt').writeAsStringSync('y\n');
      await repo.handle.show(revset: at);
      final ShowEntry entry = (await repo.handle.show(revset: below)).single;
      final GraphActionResult result = await model.run(
        GraphRestore(
          below,
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'x.txt'),
          changesIn: below,
          keep: HunkChoice(
            left: left,
            files: <FileSelection>[
              FileSelection.hunks('x.txt', <HunkKey>[sections.first, sections[2]]),
            ],
          ),
          right: entry.treeIds,
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect((await repo.handle.opLog(limit: 1)).single.description, startsWith('restore into commit '));
      expect(await addedLines(repo, below), <String>['one\n', 'three\n']);
      final ShowEntry child = (await repo.handle.show(revset: at)).single;
      expect((await repo.handle.status()).workingCopyChangeId, at);
      expect(child.change.parents, <String>[below], reason: '@ was rebased onto the rewritten change');
      expect(filesOf(child), <String>['y.txt']);
      expect(File('$root/x.txt').readAsStringSync(), isNot(contains('two\n')));
    });

    test('Story 10.53: discarding a file of the change below @ by path keeps @\'s own file and rebases @', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String below) = await setUpRepo('discard-below-paths');
      final String root = pathOf('discard-below-paths');
      File('$root/b.txt').writeAsStringSync('b\n');
      File('$root/c.txt').writeAsStringSync('c\n');
      await repo.handle.show(revset: below);
      final String at = (await repo.handle.newChange(<String>[below])).newChangeIds.single;
      File('$root/y.txt').writeAsStringSync('y\n');
      await repo.handle.show(revset: at);
      final GraphActionResult result = await model.run(
        GraphRestore(
          below,
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'b.txt'),
          changesIn: below,
          paths: const <String>['b.txt'],
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect(filesOf((await repo.handle.show(revset: below)).single), <String>['c.txt']);
      final ShowEntry child = (await repo.handle.show(revset: at)).single;
      expect((await repo.handle.status()).workingCopyChangeId, at);
      expect(child.change.parents, <String>[below], reason: '@ was rebased onto the rewritten change');
      expect(filesOf(child), <String>['y.txt']);
      expect(File('$root/b.txt').existsSync(), isFalse);
    });

    test('Story 10.53: a rename discarded whole, with its source, brings the source back', () async {
      final ProjectRepo repo = await openRepo('discard-rename', git: true);
      final String root = pathOf('discard-rename');
      File('$root/old.txt').writeAsStringSync('content to rename\n');
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      await repo.handle.newChange(<String>[first]);
      File('$root/old.txt').renameSync('$root/new.txt');
      File('$root/other.txt').writeAsStringSync('other\n');
      final String at = (await repo.handle.status()).workingCopyChangeId!;
      final model = GraphViewModel()..init(RepoGraphSource(repo), actions: RepoGraphActions(repo));
      addTearDown(model.dispose);
      final GraphActionResult result = await model.run(
        GraphRestore(
          at,
          what: const GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'new.txt'),
          paths: const <String>['new.txt', 'old.txt'],
        ),
      );
      expect(result, isA<GraphActionDone>(), reason: result is GraphActionRefused ? '${result.error}' : null);
      expect(filesOf((await repo.handle.show(revset: at)).single), <String>['other.txt']);
      expect(File('$root/old.txt').existsSync(), isTrue);
      expect(File('$root/new.txt').existsSync(), isFalse);
    });

    test('Story 10.25: squashPlan combines two descriptions; an undescribed child asks nothing', () async {
      final (ProjectRepo repo, _, String first, String second) = await setUpRepo('squash-plan');
      File('${pathOf('squash-plan')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.describe(changeId: first, description: 'parent text\n');
      final details = RepoGraphDetails(repo, FakeProjectsEnvironment(), root: pathOf('squash-plan'));
      expect((await details.squashPlan(GraphSquash(revision: second))).combinedDescription, isNull);
      await repo.handle.describe(changeId: second, description: 'child text\n');
      final String? combined = (await details.squashPlan(GraphSquash(revision: second))).combinedDescription;
      expect(combined, allOf(contains('parent text'), contains('child text')));
    });

    test('Story 10.27: squashPlan of a drop passes --from, --into and the paths', () async {
      final (ProjectRepo repo, _, String first, String second) = await setUpRepo('drop-plan');
      File('${pathOf('drop-plan')}/b.txt').writeAsStringSync('b\n');
      await repo.handle.describe(changeId: first, description: 'target text\n');
      await repo.handle.describe(changeId: second, description: 'source text\n');
      final details = RepoGraphDetails(repo, FakeProjectsEnvironment(), root: pathOf('drop-plan'));
      final String? combined = (await details.squashPlan(
        GraphSquash(from: <String>[second], into: first, paths: const <String>['b.txt']),
      )).combinedDescription;
      expect(combined, allOf(contains('target text'), contains('source text')));
    });

    test('new with no target sits on @ (the CLI default)', () async {
      final (ProjectRepo repo, GraphViewModel model, _, String second) = await setUpRepo('new-at');
      final GraphActionResult result = await model.run(const GraphNew());
      final WorkingCopyStatus status = await repo.handle.status();
      expect(status.workingCopyChangeId, (result as GraphActionDone).outcome.born.single);
      expect(status.parentChangeId, second);
    });

    test('new on a bookmark name passes the revset to jj, which resolves it', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('new-on-name');
      expect(
        await model.run(GraphBookmarkCreate(const <String>['my topic'], revision: first)),
        isA<GraphActionDone>(),
      );
      final GraphActionResult result = await model.run(
        GraphNew(revsets: <String>[jjRevsetSymbol('my topic')], revsetTarget: first),
      );
      final WorkingCopyStatus status = await repo.handle.status();
      expect(status.workingCopyChangeId, (result as GraphActionDone).outcome.born.single);
      expect(status.parentChangeId, first);
    });

    test('bookmark create -r, move of a glob-like name, rename', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('bookmarks');
      final Matcher done = isA<GraphActionDone>();
      expect(
        await model.run(GraphBookmarkCreate(const <String>['f*', 'foo'], revision: first)),
        done,
      );
      expect(await bookmarksOf(repo), <String, String?>{'f*': first, 'foo': first});

      expect(await model.run(GraphBookmarkMove(const <String>['f*'], to: second)), done);
      expect(await bookmarksOf(repo), <String, String?>{'f*': second, 'foo': first});

      expect(await model.run(const GraphBookmarkRename('foo', 'bar')), done);
      expect(await bookmarksOf(repo), <String, String?>{'bar': first, 'f*': second});
    });

    for (final (String name, GraphAction Function(String first, String second) action)
        in <(String, GraphAction Function(String, String))>[
          ('-A', (first, _) => GraphNew(insertAfter: <String>[first])),
          ('-B', (_, second) => GraphNew(insertBefore: <String>[second])),
        ]) {
      test('new $name inserts the new @ between first and second', () async {
        final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('new$name');
        final GraphActionResult result = await model.run(action(first, second));
        final String born = (result as GraphActionDone).outcome.born.single;
        final WorkingCopyStatus status = await repo.handle.status();
        expect(status.workingCopyChangeId, born);
        expect(status.parentChangeId, first);
      });
    }

    test(
      'the Undo Timeline: undoOperation undoes the logged head, restoreOperation restores a logged operation',
      () async {
        final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('timeline');
        final source = RepoUndoTimelineSource(repo);
        final Matcher done = isA<GraphActionDone>();
        final Operation before = (await source.opLog(limit: 1)).single;
        expect(await model.run(GraphDescribe(first, 'described')), done);
        final Operation head = (await source.opLog(limit: 1)).single;
        expect(await model.undoOperation(head.id, GraphLoggedOperation.of(head)), done);
        expect(await descriptionOf(repo, first), isEmpty);

        expect(await model.run(GraphDescribe(first, 'again')), done);
        expect(await model.restoreOperation(before), done);
        expect(await descriptionOf(repo, first), isEmpty);
        expect(
          () => RepoGraphActions(repo).run(const GraphLoggedOperation('ff', 'x')),
          throwsArgumentError,
          reason: 'an op-log entry is not a verb',
        );
      },
    );

    test('an undo of several steps takes back that many operations, redo and undo again as many', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, _) = await setUpRepo('steps');
      final Matcher done = isA<GraphActionDone>();
      for (final text in <String>['zero', 'one', 'two']) {
        expect(await model.run(GraphDescribe(first, text)), done);
      }
      final Operation head = (await repo.handle.opLog(limit: 1)).single;
      expect(await model.undoOperation(head.id, GraphLoggedOperation.of(head), steps: 2), done);
      expect(await descriptionOf(repo, first), 'zero');
      expect(await model.redoLast(), done);
      expect(await descriptionOf(repo, first), 'two');
      expect(await model.undoLast(), done);
      expect(await descriptionOf(repo, first), 'zero');
    });

    test('an undo of several steps stops before an operation that came in between, and says so', () async {
      final (ProjectRepo repo, GraphViewModel model, String first, String second) = await setUpRepo('between');
      for (final text in <String>['zero', 'one', 'two']) {
        expect(await model.run(GraphDescribe(first, text)), isA<GraphActionDone>());
      }
      final Operation head = (await repo.handle.opLog(limit: 1)).single;
      final Future<MutationResult> undone = RepoGraphActions(
        repo,
      ).run(GraphUndo(GraphLoggedOperation.of(head), steps: 2));
      // The worker answers in order: this runs after the first step.
      await repo.handle.describe(changeId: second, description: 'mine');
      expect((await undone).warnings.map((warning) => warning.message), <String>[
        'Stopped after step 1 of 2: another operation came in between.',
      ]);
      expect(await descriptionOf(repo, first), 'one');
      expect(await descriptionOf(repo, second), 'mine');
    });
  });

  test('a typed revision is the one commit that jj reads in it; a failure is no "none" (real repo)', () async {
    final ProjectRepo repo = await openRepo('commit-of');
    final ZanshinWorker started = await worker();
    Future<void> shortPrefixes(String revset) => started.configSet(
      const ConfigScopeTarget(ConfigScope.repo),
      'revsets.short-prefixes',
      revset,
      workspaceRoot: pathOf('commit-of'),
    );
    await shortPrefixes('@');
    // New changes until @ shares its first letter with an older one: that letter is then unique within `@` alone.
    String at = (await repo.handle.status()).workingCopyChangeId!;
    final firstLetters = <String>{};
    while (firstLetters.add(at[0])) {
      at = (await repo.handle.newChange(<String>[at])).newChangeIds.single;
    }
    Future<String> commitAt(String rev) async => (await repo.handle.show(revset: rev)).single.change.commitId;
    final drops = RepoGraphDrops(repo);

    expect(await drops.commitOf('@-'), await commitAt('@-'));
    expect(await drops.commitOf(at[0]), await commitAt('@'), reason: 'the short change ID, as the cards mark it');
    for (final text in <String>['@ | @-', 'none()', 'gone', '@(']) {
      expect(await drops.commitOf(text), isNull, reason: text);
    }

    // Broken for `jj log` alone, so the call before the search still answers.
    await started.configSet(
      const ConfigScopeTarget(ConfigScope.repo),
      '--scope',
      '[{ --when = { commands = ["log"] }, revset-aliases = 1 }]',
      workspaceRoot: pathOf('commit-of'),
    );
    await expectLater(
      drops.commitOf('@'),
      throwsA(isA<ZanshinFfiException>().having((error) => error.code, 'code', 'jj.config_error')),
    );
  });

  test('a push leaves commits behind only where a tracked remote bookmark has them (real repo)', () async {
    // a ← b ← c, the bookmark at c and its one on origin at b. The name is no plain symbol and looks like a glob.
    const name = 'fix/{ui}#1';
    final String path = pathOf('push-leaves');
    await Directory(path).create();
    Future<String> git(List<String> args) async {
      final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
      if (result.exitCode != 0) {
        fail('git ${args.join(' ')} failed: ${result.stderr}');
      }
      return (result.stdout as String).trim();
    }

    await git(<String>['init', '-b', name]);
    await git(<String>['config', 'user.email', 'test@test.invalid']);
    await git(<String>['config', 'user.name', 'Test']);
    for (final subject in <String>['a', 'b', 'c']) {
      await git(<String>['commit', '--allow-empty', '-m', subject, '--no-gpg-sign']);
    }
    await git(<String>['update-ref', 'refs/remotes/origin/$name', 'HEAD~1']);
    final ProjectRepo repo = (await (await repos()).convert(path)).repo;
    addTearDown(repo.close);
    Future<String> changeAt(String rev) async =>
        (await repo.handle.show(revset: await git(<String>['rev-parse', rev]))).single.change.id;
    final String a = await changeAt('HEAD~2');
    final String b = await changeAt('HEAD~1');
    final String c = await changeAt('HEAD');
    final drops = RepoGraphDrops(repo);

    expect(await drops.pushLeavesBehind(name, to: a), isFalse, reason: 'jj refuses to push to an untracked one');
    await RepoGraphActions(repo).run(const GraphBookmarkTrack(name, 'origin'));
    expect(await drops.pushLeavesBehind(name, to: a), isTrue, reason: 'origin has b');
    expect(await drops.pushLeavesBehind(name, to: b), isFalse, reason: 'origin never had c');
    final String beside = (await repo.handle.newChange(<String>[a])).newChangeIds.single;
    expect(await drops.pushLeavesBehind(name, to: beside), isTrue, reason: 'sideways');

    await repo.handle.describe(changeId: b, description: 'b, reworded');
    expect(await drops.pushLeavesBehind(name, to: a), isTrue, reason: 'origin has b as it was before');
    expect(await drops.pushLeavesBehind(name, to: b), isFalse, reason: 'only c stays behind');
    await expectLater(
      drops.pushLeavesBehind(name, to: 'zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzy'),
      throwsA(isA<ZanshinFfiException>()),
      reason: 'a question that fails is no "no"',
    );

    await repo.handle.bookmarkCreate(<String>['local'], revision: c);
    expect(
      (await repo.handle.bookmarks(names: <String>['local'], allRemotes: true)).map((row) => row.kind),
      contains(isA<RemoteBookmark>().having((kind) => kind.remoteName, 'remoteName', 'git')),
      reason: "jj's mirror of the local Git repository has it",
    );
    expect(await drops.pushLeavesBehind('local', to: a), isFalse, reason: 'git is no remote');
  });

  test('Story 10.14 (real repo): the list reads an untracked remote row; Track and Untrack flip it', () async {
    // A Git repository with `main@origin` (an untracked remote bookmark), converted: fixtures have no remotes.
    final String path = pathOf('track');
    await Directory(path).create();
    Future<void> git(List<String> args) async {
      final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
      if (result.exitCode != 0) {
        fail('git ${args.join(' ')} failed: ${result.stderr}');
      }
    }

    await git(<String>['init', '-b', 'main']);
    await git(<String>['config', 'user.email', 'test@test.invalid']);
    await git(<String>['config', 'user.name', 'Test']);
    File('$path/README.md').writeAsStringSync('hello');
    await git(<String>['add', '.']);
    await git(<String>['commit', '-m', 'init', '--no-gpg-sign']);
    await git(<String>['update-ref', 'refs/remotes/origin/main', 'HEAD']);
    final ProjectCreation creation = await (await repos()).convert(path);
    final ProjectRepo repo = creation.repo;
    addTearDown(repo.close);

    Future<RemoteBookmark?> origin() async {
      for (final Bookmark b in await repo.handle.bookmarks(allRemotes: true)) {
        if (b.kind case final RemoteBookmark remote when b.name == 'main' && remote.remoteName == 'origin') {
          return remote;
        }
      }
      return null;
    }

    final source = RepoBookmarkListSource(repo);
    final Bookmark row = (await source.bookmarks()).singleWhere(
      (b) => b.kind is RemoteBookmark && (b.kind as RemoteBookmark).remoteName == 'origin',
    );
    expect((row.name, (row.kind as RemoteBookmark).tracked), ('main', false));

    final actions = RepoGraphActions(repo);
    await actions.run(const GraphBookmarkTrack('main', 'origin'));
    expect((await origin())?.tracked, isTrue);
    await actions.run(const GraphBookmarkUntrack('main', 'origin'));
    expect((await origin())?.tracked, isFalse);

    final String op = (await repo.handle.opLog(limit: 1)).single.id;
    final FoundChanges found = await repo.handle.findChanges(
      op,
      'change_id(${row.target})',
      limit: 10,
      shortPrefixes: (await repo.handle.logDefaults()).shortPrefixes,
    );
    final String commit = found.entries.single.commitId;
    expect((await source.content(op, <String>[commit]))[commit]!.subject, 'init');

    // Story 10.44: the tag list reads `jj tag list --all-remotes` as rows; the tag and forget verbs run.
    await repo.handle.tagSet(<String>['v1'], revision: row.target);
    final tags = RepoTagListSource(repo);
    final Bookmark tag = (await tags.bookmarks()).single;
    expect((tag.name, tag.target), ('v1', row.target));
    expect(tag.kind, isA<LocalBookmark>());
    await actions.run(const GraphTagDelete(<String>['v1']));
    expect(await tags.bookmarks(), isEmpty);
    // Story 10.45: jj tag set creates, refuses an existing name elsewhere, moves it with --allow-move.
    final String elsewhere = (await repo.handle.newChange(<String>[row.target!])).newChangeIds.single;
    await actions.run(GraphTagSet(const <String>['v2'], revision: row.target));
    expect((await tags.bookmarks()).single.target, row.target);
    await expectLater(
      actions.run(GraphTagSet(const <String>['v2'], revision: elsewhere)),
      throwsA(isA<ZanshinFfiException>()),
    );
    await actions.run(GraphTagSet(const <String>['v2'], revision: elsewhere, allowMove: true));
    final String? moved = (await tags.bookmarks()).single.target;
    expect(moved, isNot(row.target));
    await actions.run(const GraphTagDelete(<String>['v2']));
    await actions.run(GraphBookmarkCreate(const <String>['topic'], revision: row.target));
    await actions.run(const GraphBookmarkForget('topic'));
    expect((await source.bookmarks()).where((b) => b.name == 'topic'), isEmpty);
    // Forget, unlike delete, untracks the remote copy at once and leaves it there.
    await actions.run(const GraphBookmarkTrack('main', 'origin'));
    expect((await origin())?.tracked, isTrue);
    await actions.run(const GraphBookmarkForget('main'));
    expect((await source.bookmarks()).where((b) => b.name == 'main' && b.kind is LocalBookmark), isEmpty);
    expect((await origin())?.tracked, isFalse, reason: 'main@origin stays, untracked');

    // A remote tag, fetched from a second Git repository on disk: Track and Untrack flip it.
    final String upstream = pathOf('track-upstream');
    await Directory(upstream).create();
    Future<void> gitAt(String at, List<String> args) async {
      final ProcessResult result = await Process.run('git', <String>['-C', at, ...args]);
      if (result.exitCode != 0) {
        fail('git ${args.join(' ')} failed: ${result.stderr}');
      }
    }

    await gitAt(upstream, <String>['init', '-b', 'main']);
    await gitAt(upstream, <String>['config', 'user.email', 'test@test.invalid']);
    await gitAt(upstream, <String>['config', 'user.name', 'Test']);
    await gitAt(upstream, <String>['commit', '--allow-empty', '-m', 'tagged', '--no-gpg-sign']);
    // A lightweight tag, whatever the user's git config says about signing tags.
    await gitAt(upstream, <String>['-c', 'tag.gpgSign=false', 'tag', '--no-sign', 'v9']);
    await git(<String>['remote', 'add', 'upstream', upstream]);
    await repo.handle.gitFetch(remotes: const NamedFetchRemotes(<String>['upstream'])).result;
    Future<bool?> v9Tracked() async {
      for (final Bookmark b in await tags.bookmarks()) {
        if (b.kind case RemoteBookmark(:final String remoteName, :final bool tracked)
            when b.name == 'v9' && remoteName == 'upstream') {
          return tracked;
        }
      }
      return null;
    }

    final bool? before = await v9Tracked();
    expect(before, isNotNull, reason: 'the fetch brought v9@upstream');
    await actions.run(const GraphTagUntrack('v9', 'upstream'));
    expect(await v9Tracked(), isFalse);
    await actions.run(const GraphTagTrack('v9', 'upstream'));
    expect(await v9Tracked(), isTrue);
  });

  group('a divergent @ (real-shapes, real repo)', () {
    /// real-shapes with @ moved onto the divergent commit "Refactor the parser again", a file then written on disk
    /// with no reload, and a model whose layout shows it: the repo, the model, @'s card key (its commit id) and the
    /// key of the hidden "Draft notes" commit (its commit id). The view shows @, that hidden commit and trunk(), so
    /// the edge from @ to trunk() skips @'s parent and is indirect.
    Future<(ProjectRepo, GraphViewModel, String, String)> divergentAt() async {
      final String path = pathOf('shapes');
      await Directory(path).create();
      final ProcessResult tar = await Process.run('tar', <String>[
        '-xf',
        '../test-fixtures/repos/real-shapes.tar',
        '-C',
        path,
      ]);
      expect(tar.exitCode, 0, reason: '${tar.stderr}');
      final ProjectRepo repo = await (await repos()).open(path);
      addTearDown(repo.close);
      final ShowEntry again = (await repo.handle.show(revset: 'divergent()')).singleWhere(
        (e) => e.change.description.startsWith('Refactor the parser again'),
      );
      await repo.handle.edit(again.change.commitId);
      final String hidden = (await repo.handle.evolog(
        revset: 'description(exact:"Write notes")',
      )).first.predecessorCommitIds.single;
      final model = GraphViewModel()
        ..init(RepoGraphSource(repo), actions: RepoGraphActions(repo), revset: '@ | $hidden | trunk()');
      addTearDown(model.dispose);
      await until(() => model.layout?.workingCopyIndex != null);
      final GraphLayout layout = model.layout!;
      final int at = layout.workingCopyIndex!;
      final String key = layout.keyOf(at);
      expect(key, again.change.commitId, reason: "a divergent @'s card is keyed by its commit id");
      expect(layout.isHidden(layout.indexOfKey(hidden)!), isTrue, reason: 'a hidden card is keyed by its commit id');
      final ({int start, int end}) up = layout.parentEdges(at);
      expect(
        <GraphEdgeKind>[for (var e = up.start; e < up.end; e++) layout.kindOf(e)],
        <GraphEdgeKind>[GraphEdgeKind.indirect],
      );
      File('$path/notes.txt').writeAsStringSync('changed on disk\n');
      return (repo, model, key, hidden);
    }

    test("New change on top from the hidden card's menu hangs the change on that commit", () async {
      final (ProjectRepo repo, GraphViewModel model, _, String hidden) = await divergentAt();
      final GraphLayout layout = model.layout!;
      final ZsMenuItem newOnTop = graphCardMenuEntries(
        platformStrings(),
        layout,
        layout.indexOfKey(hidden)!,
        blocked: null,
        run: (action) => unawaited(model.run(action)),
      ).whereType<ZsMenuItem>().singleWhere((item) => item.identifier == 'card-menu-new');
      expect(newOnTop.cmd, 'jj new mtvmklpo/1');
      newOnTop.onSelected!();
      await until(() => model.actionsEnabled);
      final ShowEntry parent = (await repo.handle.show(revset: '@-')).single;
      expect(parent.change.commitId, hidden);
      expect(parent.change.description.trim(), 'Draft notes');
    });

    test("New change on top from @'s card hangs the change on the snapshot commit", () async {
      final (ProjectRepo repo, GraphViewModel model, String before, _) = await divergentAt();
      final GraphLayout layout = model.layout!;
      final ZsMenuItem newOnTop = graphCardMenuEntries(
        platformStrings(),
        layout,
        layout.workingCopyIndex!,
        blocked: null,
        run: (action) => unawaited(model.run(action)),
      ).whereType<ZsMenuItem>().singleWhere((item) => item.identifier == 'card-menu-new');
      newOnTop.onSelected!();
      await until(() => model.actionsEnabled);
      final ShowEntry parent = (await repo.handle.show(revset: '@-')).single;
      expect(parent.change.commitId, isNot(before), reason: 'the commit @ was before the snapshot');
      expect(parent.fileChanges.map((f) => f.path), contains('notes.txt'));
      expect(await repo.handle.show(revset: 'children($before)'), isEmpty);
      // The shown command is the one that ran.
      expect(newOnTop.cmd, 'jj new @');
    });

    testWidgets('the toolbar New button hangs the change on the snapshot commit', (tester) async {
      final (ProjectRepo repo, GraphViewModel model, String before, _) = (await tester.runAsync(divergentAt))!;
      await tester.pumpWidget(shellHost(NewChangeButton(model: model)));
      final String? shown = tester.widget<ZsTooltip>(find.byType(ZsTooltip).first).cmd;
      await tester.tap(find.bySemanticsIdentifier('graph-new-change'));
      final watch = Stopwatch()..start();
      while (!model.actionsEnabled && watch.elapsed < const Duration(seconds: 15)) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      final ShowEntry parent = (await tester.runAsync(() => repo.handle.show(revset: '@-')))!.single;
      expect(parent.change.commitId, isNot(before), reason: 'the commit @ was before the snapshot');
      expect(await tester.runAsync(() => repo.handle.show(revset: 'children($before)')), isEmpty);
      expect(shown, 'jj new @', reason: 'the shown command is the one that ran');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the toast of a rebase names the divergent commit with the /n it has after the rebase', (tester) async {
      final (_, GraphViewModel model, _, _) = (await tester.runAsync(divergentAt))!;
      await tester.runAsync(() async {
        model.setRevset('all()');
        await model.reloaded();
      });
      final GraphLayout layout = model.layout!;
      // /1 is the commit that was @ before the snapshot.
      final int older = <int>[
        for (var node = 0; node < layout.nodeCount; node++)
          if (layout.isDivergent(node) && layout.changeOffsetOf(node) == 2) node,
      ].single;
      final toasts = ShellToasts();
      final binding = GraphToasts(model, toasts);
      const onto = 'youmxusxxoylmuqpnwzkttrouoqlnkwm';
      await tester.runAsync(
        () => model.run(GraphRebase(revisions: <String>[layout.keyOf(older)], onto: const <String>[onto])),
      );
      await tester.pumpWidget(
        shellHost(BackdropGroup(child: ShellToastView(toasts: toasts))),
      );
      await tester.pump(const Duration(milliseconds: 300));
      // The rebase made the change's older commit its newest.
      expect(paintedMarks(tester), contains('Moved *xs*ytzwlp*/0* onto *y*oumxusx'));
      await tester.pumpWidget(const SizedBox());
      binding.dispose();
      toasts.dispose();
    });

    test(
      'a draft on one commit of a divergent change stays when that commit is abandoned and goes with the last commit',
      () async {
        final (ProjectRepo repo, GraphViewModel model, String key, _) = await divergentAt();
        final String changeId = model.layout!.changeIdOf(model.layout!.indexOfKey(key)!);
        final SettingsStore settings = await SettingsStore.load(File('${temp.path}/shapes-settings.json'));
        final InspectorViewModel inspector = inspectorOf(repo, model, settings, 'shapes')
          ..updateDraft(key, (summary: 'typed', details: ''));
        final asked = <String>[];
        final cleanup = ViewStateCleanup(
          graph: model,
          stacks: ProjectStackStore(settings, pathOf('shapes')),
          viewed: ProjectViewedStore(settings, pathOf('shapes')),
          inspector: inspector,
          find: (op, expression, {required limit, required shortPrefixes, since}) async {
            final FoundChanges found = await repo.handle.findChanges(
              op,
              expression,
              limit: limit,
              shortPrefixes: shortPrefixes,
              since: since,
            );
            asked.add(expression);
            return found;
          },
        );
        addTearDown(cleanup.dispose);

        await repo.handle.abandon(<String>[key]);
        await model.reloaded();
        await until(() => asked.isNotEmpty);
        await settle();
        expect(model.layout!.indexOfKey(key), isNull);
        expect(asked.toSet(), <String>{
          '(change_id($changeId)) & ::visible_heads()',
          '(change_id($changeId)) & ::visible_heads() ~ ::(immutable_heads() | root())',
          'commit_id($key)',
        });
        expect(inspector.unsavedDraftCount, 1, reason: "the change's other commit is still there");

        await repo.handle.abandon(<String>[
          for (final ShowEntry entry in await repo.handle.show(revset: 'change_id($changeId)')) entry.change.commitId,
        ]);
        await model.reloaded();
        await until(() => !inspector.unsavedDrafts.value);
        expect(inspector.draftOf(key), isNull);
      },
    );

    test("a draft typed on a hidden commit's card stays there and goes to no visible commit of its change", () async {
      final (ProjectRepo repo, GraphViewModel model, String key, String hidden) = await divergentAt();
      model.setRevset('all() | $hidden');
      await model.reloaded();
      final String changeId = model.layout!.changeIdOf(model.layout!.indexOfKey(hidden)!);
      final String visible = (await repo.handle.show(revset: 'change_id($changeId)')).single.change.commitId;
      await until(() => model.layout!.indexOfCommitId(visible) != null);
      final SettingsStore settings = await SettingsStore.load(File('${temp.path}/hidden-settings.json'));
      final InspectorViewModel inspector = inspectorOf(repo, model, settings, 'shapes')
        ..updateDraft(hidden, (summary: 'typed', details: ''));
      final cleanup = ViewStateCleanup(
        graph: model,
        stacks: ProjectStackStore(settings, pathOf('shapes')),
        viewed: ProjectViewedStore(settings, pathOf('shapes')),
        inspector: inspector,
        find: repo.handle.findChanges,
      );
      addTearDown(cleanup.dispose);

      await repo.handle.describe(changeId: key, description: 'again');
      await model.reloaded();
      await until(() => model.layout!.indexOfKey(key) == null);
      await settle();
      expect(model.layout!.isHidden(model.layout!.indexOfKey(hidden)!), isTrue);
      expect(inspector.draftOf(hidden), (summary: 'typed', details: ''));
      expect(inspector.draftOf(model.layout!.keyOf(model.layout!.indexOfCommitId(visible)!)), isNull);
    });

    test('Revert lands before @ and New without a target is a child of @, neither refused', () async {
      final (ProjectRepo repo, GraphViewModel model, _, _) = await divergentAt();
      final String c2 = (await repo.handle.show(
        revset: 'description(substring:"Add parser")',
      )).singleWhere((e) => e.change.description.trim() == 'Add parser').change.id;
      final GraphActionResult reverted = await model.run(GraphRevert(c2));
      expect(reverted, isA<GraphActionDone>(), reason: reverted is GraphActionRefused ? '${reverted.error}' : null);
      final String born = (reverted as GraphActionDone).outcome.born.single;
      expect((await repo.handle.show(revset: '@-')).single.change.id, born);
      final String at = (await repo.handle.show(revset: '@')).single.change.commitId;
      final GraphActionResult created = await model.run(const GraphNew());
      expect(created, isA<GraphActionDone>(), reason: created is GraphActionRefused ? '${created.error}' : null);
      expect((await repo.handle.show(revset: '@-')).single.change.commitId, at);
    });
  });

  group('Story 10.37: the view state cleanup (real repo)', () {
    /// A repo where `first` was described (its old commit is hidden), `third` abandoned, and the graph shows only
    /// `second`; the stores hold a key of each, and one that is no id.
    Future<
      ({
        ProjectRepo repo,
        GraphViewModel model,
        ProjectStackStore stacks,
        ProjectViewedStore viewed,
        InspectorViewModel inspector,
        String first,
        String second,
      })
    >
    setUpCleanup(String name) async {
      final ProjectRepo repo = await openRepo(name);
      final String first = (await repo.handle.status()).workingCopyChangeId!;
      final String oldCommit = (await repo.handle.show(revset: first)).single.change.commitId;
      final String second = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      // Described, so leaving it as @ does not abandon it.
      await repo.handle.describe(changeId: second, description: 'second');
      final String third = (await repo.handle.newChange(<String>[first])).newChangeIds.single;
      await repo.handle.describe(changeId: first, description: 'rewritten');
      await repo.handle.abandon(<String>[third]);
      final SettingsStore settings = await SettingsStore.load(File('${temp.path}/$name-settings.json'));
      final stacks = ProjectStackStore(settings, pathOf(name))
        ..save(GraphStackToggles(expanded: <String>{third, first}, collapsed: <String>{oldCommit, 'not-an-id'}));
      final viewed = ProjectViewedStore(settings, pathOf(name))
        ..save(<String>{'$third:fa:a.txt', '$first:fb:a.txt', '$second:fc:b.txt'});
      final model = GraphViewModel()..init(RepoGraphSource(repo), revset: second);
      addTearDown(model.dispose);
      return (
        repo: repo,
        model: model,
        stacks: stacks,
        viewed: viewed,
        inspector: inspectorOf(repo, model, settings, name),
        first: first,
        second: second,
      );
    }

    /// `second` shows with a typed draft, no other view state is kept, and each check of the draft is answered by
    /// [answer].
    Future<_DraftsCheck> draftsCheck(String name, FoundAnswer answer) async {
      final (
        :ProjectRepo repo,
        :GraphViewModel model,
        :ProjectStackStore stacks,
        :ProjectViewedStore viewed,
        :InspectorViewModel inspector,
        :String first,
        :String second,
      ) = await setUpCleanup(
        name,
      );
      stacks.save(const GraphStackToggles());
      viewed.save(const <String>{});
      model.setRevset('all()');
      await model.reloaded();
      await until(() => model.layout?.indexOfKey(second) != null);
      final check = _DraftsCheck(repo, model, inspector, first: first, second: second, answer: answer);
      final cleanup = ViewStateCleanup(
        graph: model,
        stacks: stacks,
        viewed: viewed,
        inspector: inspector,
        find: check.find,
      );
      addTearDown(cleanup.dispose);
      inspector.updateDraft(second, (summary: 'typed', details: ''));
      return check;
    }

    test(
      'the abandoned change and the hidden commit go; existing ones hidden by the search and non-ids stay',
      () async {
        final (
          :ProjectRepo repo,
          :GraphViewModel model,
          :ProjectStackStore stacks,
          :ProjectViewedStore viewed,
          :InspectorViewModel inspector,
          :String first,
          :String second,
        ) = await setUpCleanup(
          'cleanup',
        );
        final cleanup = ViewStateCleanup(
          graph: model,
          stacks: stacks,
          viewed: viewed,
          inspector: inspector,
          find: repo.handle.findChanges,
        );
        addTearDown(cleanup.dispose);
        await until(() => viewed.load().length == 2);
        expect(model.layout!.indexOfKey(first), isNull, reason: 'the search hides first');
        expect(viewed.load(), <String>{'$first:fb:a.txt', '$second:fc:b.txt'});
        expect(stacks.load(), GraphStackToggles(expanded: <String>{first}, collapsed: const <String>{'not-an-id'}));
      },
    );

    test('a change abandoned after the first layout keeps its marks and toggles', () async {
      final (
        :ProjectRepo repo,
        :GraphViewModel model,
        :ProjectStackStore stacks,
        :ProjectViewedStore viewed,
        :InspectorViewModel inspector,
        :String first,
        :String second,
      ) = await setUpCleanup(
        'cleanup-once',
      );
      final cleanup = ViewStateCleanup(
        graph: model,
        stacks: stacks,
        viewed: viewed,
        inspector: inspector,
        find: repo.handle.findChanges,
      );
      addTearDown(cleanup.dispose);
      await until(() => viewed.load().length == 2);
      stacks.save(GraphStackToggles(expanded: <String>{first, second}));
      model.setRevset('all()');
      await model.reloaded();
      await until(() => model.layout!.indexOfKey(second) != null);

      await repo.handle.abandon(<String>[second]);
      await model.reloaded();
      await until(() => model.layout!.indexOfKey(second) == null);
      await settle();
      expect(viewed.load(), <String>{'$first:fb:a.txt', '$second:fc:b.txt'});
      expect(stacks.load(), GraphStackToggles(expanded: <String>{first, second}));
    });

    // A refused query, and a closed handle (the project closed mid-query).
    for (final (String name, Object error) in <(String, Object)>[
      ('cleanup-error', const ZanshinFfiException('jj.revset_parse_error')),
      ('cleanup-closed', StateError('the handle is closed')),
    ]) {
      test('a failed query drops nothing: ${error.runtimeType}', () async {
        final (
          :ProjectRepo repo,
          :GraphViewModel model,
          :ProjectStackStore stacks,
          :ProjectViewedStore viewed,
          :InspectorViewModel inspector,
          first: _,
          second: _,
        ) = await setUpCleanup(
          name,
        );
        final GraphStackToggles toggles = stacks.load();
        final Set<String> keys = viewed.load();
        var asked = false;
        final cleanup = ViewStateCleanup(
          graph: model,
          stacks: stacks,
          viewed: viewed,
          inspector: inspector,
          find: (op, expression, {required limit, required shortPrefixes, since}) async {
            asked = true;
            throw error;
          },
        );
        addTearDown(cleanup.dispose);
        await until(() => asked);
        await settle();
        expect(stacks.load(), toggles);
        expect(viewed.load(), keys);
      });
    }

    test('a truncated result drops nothing', () async {
      final (
        :ProjectRepo repo,
        :GraphViewModel model,
        :ProjectStackStore stacks,
        :ProjectViewedStore viewed,
        :InspectorViewModel inspector,
        first: _,
        second: _,
      ) = await setUpCleanup(
        'cleanup-truncated',
      );
      final GraphStackToggles toggles = stacks.load();
      final Set<String> keys = viewed.load();
      var answered = false;
      final cleanup = ViewStateCleanup(
        graph: model,
        stacks: stacks,
        viewed: viewed,
        inspector: inspector,
        find: (op, expression, {required limit, required shortPrefixes, since}) async {
          final FoundChanges found = await repo.handle.findChanges(
            op,
            expression,
            limit: limit,
            shortPrefixes: shortPrefixes,
          );
          answered = true;
          return FoundChanges(entries: found.entries.take(1).toList(), truncated: true, warnings: const []);
        },
      );
      addTearDown(cleanup.dispose);
      await until(() => answered);
      await settle();
      expect(stacks.load(), toggles);
      expect(viewed.load(), keys);
    });

    test('marks and toggles that land while the query runs stay; the gone ids still go', () async {
      final (
        :ProjectRepo repo,
        :GraphViewModel model,
        :ProjectStackStore stacks,
        :ProjectViewedStore viewed,
        :InspectorViewModel inspector,
        :String first,
        :String second,
      ) = await setUpCleanup(
        'cleanup-race',
      );
      const newMark = 'kkkkkkkkkkkk:ff:new.txt';
      const newToggle = 'zzzzzzzzzzzz';
      final cleanup = ViewStateCleanup(
        graph: model,
        stacks: stacks,
        viewed: viewed,
        inspector: inspector,
        find: (op, expression, {required limit, required shortPrefixes, since}) async {
          viewed.save(<String>{...viewed.load(), newMark});
          final GraphStackToggles toggles = stacks.load();
          stacks.save(
            GraphStackToggles(expanded: <String>{...toggles.expanded, newToggle}, collapsed: toggles.collapsed),
          );
          return repo.handle.findChanges(op, expression, limit: limit, shortPrefixes: shortPrefixes);
        },
      );
      addTearDown(cleanup.dispose);
      // The mark lands first (4 keys), then the abandoned change's goes.
      await until(() {
        final Set<String> marks = viewed.load();
        return marks.contains(newMark) && marks.length == 3;
      });
      expect(viewed.load(), <String>{'$first:fb:a.txt', '$second:fc:b.txt', newMark});
      expect(
        stacks.load(),
        GraphStackToggles(expanded: <String>{first, newToggle}, collapsed: const <String>{'not-an-id'}),
      );
    });

    // A check without a usable answer: refused, a closed handle, truncated.
    for (final (String name, FoundAnswer answer) in _unusable) {
      test("an abandoned change's draft stays while the check gives no usable answer, and goes with the next "
          'operation: $name', () async {
        final warnings = <String>[];
        final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen((record) {
          if (record.level == Level.WARNING && record.message.startsWith('the query for gone changes ')) {
            warnings.add(record.message);
          }
        });
        addTearDown(logs.cancel);
        final _DraftsCheck check = await draftsCheck('drafts-$name', answer);
        await check.repo.handle.abandon(<String>[check.second]);
        await check.model.reloaded();
        await until(() => check.model.layout!.indexOfKey(check.second) == null);
        await settle();
        expect(check.asked.toSet(), hasLength(1), reason: 'the check ran');
        expect(check.inspector.unsavedDraftCount, 1);
        expect(warnings, hasLength(check.asked.length));

        check.answer = (found) async => found;
        await check.repo.handle.describe(changeId: check.first, description: 'first, again');
        await check.model.reloaded();
        await until(() => !check.inspector.unsavedDrafts.value);
        expect(check.asked.toSet(), hasLength(2), reason: 'each check asks at its own operation');
      });
    }

    test("a draft known only by its commit's id stays when that commit is hidden, and is not asked about", () async {
      final _DraftsCheck check = await draftsCheck('drafts-commit', (found) async => found);
      final String commit = (await check.repo.handle.show(revset: check.first)).single.change.commitId;
      check.inspector.updateDraft(commit, (summary: 'typed too', details: ''));
      await check.repo.handle.describe(changeId: check.first, description: 'first, again');
      final String? before = check.model.layout!.operationId;
      await check.model.reloaded();
      await until(() => check.model.layout!.operationId != before);
      await settle();
      expect(check.asked, isEmpty);
      expect(check.inspector.draftOf(commit), (summary: 'typed too', details: ''));
    });

    test('an answer that comes after the next operation landed drops no draft', () async {
      final gate = Completer<void>();
      final _DraftsCheck check = await draftsCheck('drafts-outdated', (found) async {
        await gate.future;
        return found;
      });
      await check.repo.handle.abandon(<String>[check.second]);
      await check.model.reloaded();
      await until(() => check.asked.isNotEmpty);
      await check.repo.handle.undo();
      await check.model.reloaded();
      await until(() => check.model.layout!.indexOfKey(check.second) != null);

      gate.complete();
      await settle();
      expect(check.inspector.draftOf(check.second), (summary: 'typed', details: ''));
    });

    for (final (String name, FoundAnswer answer) in _unusable) {
      test('a draft out of view counts on while jj gives no usable answer whether its change is immutable, and stops '
          'with the next layout: $name', () async {
        final _DraftsCheck check = await draftsCheck('immutable-$name', (found) async => found);
        check.model.setRevset(check.first);
        await check.model.reloaded();
        await until(() => check.model.layout!.indexOfKey(check.second) == null);
        await settle();
        // Its change is there; which are mutable jj does not say.
        check
          ..asked.clear()
          ..about = 'immutable_heads()'
          ..answer = answer;
        await check.repo.handle.tagSet(<String>['v1'], revision: check.second);
        await check.model.reloaded();
        await until(() => check.asked.isNotEmpty);
        await settle();
        expect(check.inspector.unsavedDraftCount, 1);

        // A new layout of the same operation asks again.
        check.answer = (found) async => found;
        check.model.setRevset('${check.first} | root()');
        await check.model.reloaded();
        await until(() => check.inspector.unsavedDraftCount == 0);
        expect(check.asked.toSet(), hasLength(1), reason: 'one operation');
        expect(check.inspector.draftOf(check.second), (summary: 'typed', details: ''));
      });
    }

    for (final (String name, FoundAnswer answer) in <(String, FoundAnswer)>[
      ..._unusable,
      ('outdated', (found) async => found),
    ]) {
      test(
        'a draft on a rewritten divergent commit goes to no other commit while jj gives no usable answer, and to the '
        'rewritten one with the next layout: $name',
        () async {
          final _DraftsCheck check = await draftsCheck('rewritten-$name', (found) async => found);
          final RepoHandle repo = check.repo.handle;
          check.inspector.loadNewDescription(check.second);
          Future<List<String>> commits() async => <String>[
            for (final ShowEntry entry in await repo.show(revset: 'change_id(${check.second})')) entry.change.commitId,
          ];
          final String older = (await commits()).single;
          await repo.describe(changeId: check.second, description: 'second, again');
          final String newer = (await commits()).single;
          await repo.newChange(<String>[older]);
          await check.model.reloaded();
          await until(
            () => check.model.layout!.indexOfKey(older) != null && check.model.layout!.indexOfKey(newer) != null,
          );
          check.inspector.updateDraft(older, (summary: 'typed', details: ''));

          final gate = Completer<void>();
          check
            ..asked.clear()
            ..about = 'commit_id('
            ..answer = (found) async {
              if (name == 'outdated') {
                await gate.future;
              }
              return answer(found);
            };
          await repo.describe(changeId: older, description: 'theirs');
          final String rewritten = (await commits()).singleWhere((commit) => commit != newer);
          await check.model.reloaded();
          await until(() => check.asked.isNotEmpty);
          await settle();
          expect(check.inspector.draftOf(older), (summary: 'typed', details: ''));
          if (name == 'outdated') {
            check.model.setRevset(check.first);
            await check.model.reloaded();
            await until(() => check.model.layout!.indexOfKey(rewritten) == null);
            check.answer = (_) async => throw const ZanshinFfiException('jj.revset_parse_error');
            check.model.setRevset('all()');
            await check.model.reloaded();
            await until(() => check.model.layout!.indexOfKey(rewritten) != null);
            gate.complete();
            await settle();
            expect(check.inspector.draftOf(older), (
              summary: 'typed',
              details: '',
            ), reason: 'asked for an older layout');
          }

          check.answer = (found) async => found;
          check.model.setRevset('all() ~ root()');
          await check.model.reloaded();
          await until(() => check.inspector.draftOf(rewritten) != null);
          expect(check.inspector.draftOf(newer), isNull);
          expect(check.inspector.unsavedDraftCount, 1);
        },
      );
    }
  });

  group('Story 10.9: each action is one jj v0.46.0 command, its ids POSIX shell-quoted', () {
    test('the verbs', () {
      expect(const GraphEdit('kmnvxoqp').command, 'jj edit kmnvxoqp');
      expect(const GraphDescribe('kmnvxoqp', 'fix: x').command, "jj describe kmnvxoqp -m 'fix: x'");
      expect(const GraphNew(parents: <String>['aaa', 'bbb']).command, 'jj new aaa bbb');
      expect(
        const GraphNew(insertAfter: <String>['aaa'], insertBefore: <String>['bbb', 'ccc']).command,
        'jj new -A aaa -B bbb -B ccc',
      );
      expect(GraphNew(revsets: <String>[jjRevsetSymbol('main')], revsetTarget: 'k').command, 'jj new main');
      expect(GraphNew(revsets: <String>[remoteBookmarkSymbol('main', 'origin')]).command, 'jj new main@origin');
      expect(GraphNew(revsets: <String>[jjRevsetSymbol('my topic')]).command, 'jj new \'"my topic"\'');
      expect(const GraphAbandon(<String>['aaa', 'bbb']).command, 'jj abandon aaa bbb');
      expect(const GraphRevert('rrr').command, 'jj revert -r rrr -B @');
      expect(const GraphSquash(revision: 'sss').command, 'jj squash -r sss');
      expect(const GraphSquash().command, 'jj squash');
      expect(
        const GraphSquash(
          from: <String>['s1', 's2'],
          into: 'ttt',
          paths: <String>['src/a.dart', 'my file', r'q"\'],
          message: <String>['one', 'two'],
          keepEmptied: true,
          editedDescription: 'not shown',
        ).command,
        'jj squash --from s1 --from s2 --into ttt -m one -m two -k root-file:src/a.dart \'root-file:"my file"\' '
        r"""'root-file:"q\"\\"'""",
      );
      expect(const GraphSquash(into: 'ttt', useDestinationMessage: true).command, 'jj squash --into ttt -u');
      expect(
        const GraphBookmarkCreate(<String>['main', 'my topic'], revision: 'kkk').command,
        'jj bookmark create main \'"my topic"\' -r kkk',
      );
      expect(const GraphBookmarkCreate(<String>['main']).command, 'jj bookmark create main');
      expect(
        const GraphBookmarkRename('old', 'new', overwriteExisting: true).command,
        'jj bookmark rename old new --overwrite-existing',
      );
      expect(const GraphBookmarkTrack('main', 'origin').command, 'jj bookmark track main@origin');
      expect(const GraphBookmarkTrack('main', 'origin').symbol, 'main@origin');
      expect(const GraphBookmarkUntrack('release/1.5.x', 'origin').command, 'jj bookmark untrack release/1.5.x@origin');
      // A name or remote that is no revset identifier goes as a string literal, as jj reads `BOOKMARK@REMOTE`.
      expect(const GraphBookmarkTrack('my topic', 'up stream').symbol, '"my topic"@"up stream"');
      expect(const GraphBookmarkTrack('my topic', 'origin').command, 'jj bookmark track \'"my topic"@origin\'');
      expect(const GraphBookmarkTrack('a', 'b').pendingKeys, isEmpty);
      // Story 10.44.
      expect(const GraphBookmarkForget('feature/auth-flow').command, 'jj bookmark forget feature/auth-flow');
      expect(const GraphBookmarkForget('fix*').pattern, 'exact:"fix*"');
      expect(const GraphTagDelete(<String>['v1.5.0', 'my tag']).command, 'jj tag delete v1.5.0 \'"my tag"\'');
      expect(const GraphTagDelete(<String>['v*']).patterns, <String>['exact:"v*"']);
      expect(const GraphTagTrack('v1.5.0', 'origin').command, 'jj tag track v1.5.0@origin');
      expect(const GraphTagUntrack('v1.5.0-rc1', 'up stream').command, 'jj tag untrack \'v1.5.0-rc1@"up stream"\'');
      expect(const GraphTagUntrack('v1', 'origin').symbol, 'v1@origin');
      expect(const GraphTagDelete(<String>['v1']).pendingKeys, isEmpty);
      // Story 10.45.
      expect(const GraphTagSet(<String>['v1.5.0']).command, 'jj tag set v1.5.0');
      expect(const GraphTagSet(<String>['v1', 'my tag'], revision: 'kkk').command, 'jj tag set v1 \'"my tag"\' -r kkk');
      expect(
        const GraphTagSet(<String>['v1'], revision: 'kkk', allowMove: true).command,
        'jj tag set v1 -r kkk --allow-move',
      );
      expect(const GraphTagSet(<String>['v1'], revision: 'kkk').pendingKeys, <String>{'kkk'});
      expect(const GraphTagSet(<String>['v1']).pendingKeys, isEmpty);
      const ignore = GraphIgnore(
        path: 'a',
        place: IgnorePlace.folder,
        rule: '/a',
        untrack: <String>['a b/[1].log', 'c'],
      );
      expect(ignore.command, 'jj file untrack \'root-file:"a b/[1].log"\' root-file:c');
      expect(ignore.pendingKeys, isEmpty);
      expect(const GraphIgnore(path: 'a', place: IgnorePlace.project, rule: '/a').command, 'jj util snapshot');
      expect(const GraphUndo(GraphEdit('k')).command, 'jj undo');
      expect(const GraphRedo(GraphEdit('k')).command, 'jj redo');
      expect(GraphOpRestore(testOperation(0, now: DateTime(2026))).command, 'jj op restore 1a2b3c4d5e6f');
      expect(jjOpShowCommand('1a2b3c4d5e6f'), 'jj op show 1a2b3c4d5e6f');
      expect(const GraphLoggedOperation('ff', 'new empty commit', args: 'jj new main').command, 'jj new main');
      expect(const GraphLoggedOperation('ff', 'new empty commit').command, 'new empty commit');
      expect(const GraphUndo(GraphLoggedOperation('ff', 'x')).command, 'jj undo');
    });

    test("a name is spelled as jj's format_symbol prints it: outside ASCII without jj's quotes", () {
      for (final (String name, String symbol) in const <(String, String)>[
        ('main', 'main'),
        ('foo--bar', 'foo--bar'),
        ('c++20', '"c++20"'),
        ('fix/#123', '"fix/#123"'),
        ('a"b', r'"a\"b"'),
        ('ümlaut', 'ümlaut'),
        ('größe/柔術-2', 'größe/柔術-2'),
        ('ü b', '"ü b"'),
      ]) {
        expect(GraphBookmarkTrack(name, 'origin').symbol, '$symbol@origin');
        expect(GraphBookmarkUntrack('main', name).symbol, 'main@$symbol');
        expect(GraphTagTrack(name, name).symbol, '$symbol@$symbol');
        expect(GraphBookmarkDelete(<String>[name]).patterns, <String>[symbol]);
        expect(GraphBookmarkForget(name).pattern, symbol);
      }
    });

    test("a command holds a name outside ASCII in the shell's quotes alone", () {
      expect(const GraphBookmarkTrack('ümlaut', 'origin').command, "jj bookmark track 'ümlaut@origin'");
      expect(const GraphBookmarkUntrack('ümlaut', 'origin').command, "jj bookmark untrack 'ümlaut@origin'");
      expect(const GraphBookmarkCreate(<String>['ümlaut']).command, "jj bookmark create 'ümlaut'");
      expect(const GraphBookmarkRename('ümlaut', 'größe').command, "jj bookmark rename 'ümlaut' 'größe'");
      expect(
        const GraphBookmarkDelete(<String>['ümlaut', 'ü*']).command,
        '''jj bookmark delete 'ümlaut' 'exact:"ü*"\'''',
      );
      expect(const GraphTagSet(<String>['ümlaut']).command, "jj tag set 'ümlaut'");
      expect(copiedRefName('ümlaut', 'origin'), "'ümlaut@origin'");
    });

    test("a control character is escaped as jj's format_string does, in a name and in a path", () {
      expect(const GraphBookmarkForget('a\u0000\u0001\u007f').pattern, r'"a\0\x01\x7f"');
      expect(const GraphSquash(paths: <String>['a\u007f']).command, 'jj squash \'root-file:"a\\x7f"\'');
    });

    test('a bookmark name with glob characters is exact: in the command and in the patterns jj gets', () {
      const delete = GraphBookmarkDelete(<String>['feat*', 'v[1]', 'what?', 'main']);
      expect(delete.patterns, <String>['exact:"feat*"', 'exact:"v[1]"', 'exact:"what?"', 'main']);
      expect(delete.command, 'jj bookmark delete \'exact:"feat*"\' \'exact:"v[1]"\' \'exact:"what?"\' main');
      expect(
        const GraphBookmarkMove(<String>['feat*'], from: <String>['fff'], to: 'kkk').command,
        'jj bookmark move \'exact:"feat*"\' --from fff --to kkk',
      );
      expect(const GraphBookmarkMove(<String>['main']).command, 'jj bookmark move main');
      // jj-core's is_glob_char also counts `]`, `{`, `}`: `{a,b}` bare would delete `a` and `b`.
      expect(const GraphBookmarkDelete(<String>['{a,b}', 'x]']).patterns, <String>['exact:"{a,b}"', 'exact:"x]"']);
    });

    test('shell quoting: a single quote, a leading dash, an empty text, a newline', () {
      expect(const GraphDescribe('k', "it's").command, r"jj describe k -m 'it'\''s'");
      expect(const GraphDescribe('k', '-x').command, 'jj describe k --message=-x');
      expect(const GraphDescribe('k', '').command, "jj describe k -m ''");
      expect(const GraphDescribe('k', '=x').command, "jj describe k -m '=x'", reason: "zsh's EQUALS expansion");
      expect(const GraphDescribe('k', 'a=x').command, 'jj describe k -m a=x');
      expect(const GraphDescribe('k', 'a\nb').command, "jj describe k -m 'a\nb'");
      expect(const GraphBookmarkCreate(<String>['-x']).command, 'jj bookmark create \'"-x"\'');
    });

    test("describe paragraphs: the CLI's join_message_paragraphs and one -m per paragraph (Story 10.8)", () {
      expect(joinMessageParagraphs(<String>['S', 'D']), 'S\n\nD\n');
      expect(joinMessageParagraphs(<String>['S']), 'S\n');
      expect(joinMessageParagraphs(<String>['S\n', 'D']), 'S\n\nD\n', reason: 'a paragraph ending in \\n keeps one');
      expect(joinMessageParagraphs(<String>['']), '');
      final describe = GraphDescribe.fromParagraphs('k', const <String>['S', 'two words']);
      expect(describe.description, 'S\n\ntwo words\n');
      expect(describe.command, "jj describe k -m S -m 'two words'");
      // The exact text the parity oracle's `describe_gui_text` scenario
      // (crates/zanshin-parity/tests/oracle/scenarios.rs) sends against `jj describe -m 'C described' -m Details`.
      expect(
        GraphDescribe.fromParagraphs('k', const <String>['C described', 'Details']).description,
        'C described\n\nDetails\n',
      );
    });

    test('Story 10.25: commit and split, an empty summary as -m \'\', paths as root-file: filesets', () {
      expect(const GraphCommit('w', message: <String>['']).command, "jj commit -m ''");
      expect(
        const GraphCommit('w', message: <String>['Fix', 'Body'], paths: <String>['a.txt']).command,
        'jj commit -m Fix -m Body root-file:a.txt',
      );
      expect(
        const GraphCommit('w', message: <String>['Fix'], paths: <String>['a[1].txt']).command,
        'jj commit -m Fix \'root-file:"a[1].txt"\'',
      );
      expect(
        const GraphSplit('kmnvxoqpzz', message: <String>['Part'], paths: <String>['a.txt', 'b c']).command,
        'jj split -r kmnvxoqpzz -m Part root-file:a.txt \'root-file:"b c"\'',
      );
      expect(
        const GraphSplit('k', message: <String>[''], paths: <String>['a.txt']).command,
        "jj split -r k -m '' root-file:a.txt",
      );
      // Story 10.26: a hunk selection is `-i` right after the verb (after `-r` for split), with no paths.
      const hunks = HunkChoice(left: <String>['t'], files: <FileSelection>[FileSelection.hunks('a.txt', <HunkKey>[])]);
      expect(
        const GraphCommit('w', message: <String>['Fix'], paths: <String>['a.txt'], hunks: hunks).command,
        'jj commit -i -m Fix',
      );
      expect(const GraphSplit('k', message: <String>['Part'], hunks: hunks).command, 'jj split -r k -i -m Part');
      expect(const GraphCommit('w', message: <String>['']).pendingKeys, <String>{'w'});
      expect(const GraphSplit('k', message: <String>[''], paths: <String>['a']).pendingKeys, <String>{'k'});
    });

    test('Story 10.27: a dropped squash (paths or -i) and split (-A / -B, no -m)', () {
      const hunks = HunkChoice(left: <String>['t'], files: <FileSelection>[FileSelection.hunks('a.txt', <HunkKey>[])]);
      expect(
        const GraphSquash(from: <String>['a'], into: 't', paths: <String>['a.txt']).command,
        'jj squash --from a --into t root-file:a.txt',
      );
      expect(
        const GraphSquash(from: <String>['a'], into: 't', paths: <String>['a.txt'], hunks: hunks).command,
        'jj squash -i --from a --into t',
      );
      expect(
        const GraphSplit('a', message: null, paths: <String>['a.txt'], insertAfter: <String>['t']).command,
        'jj split -r a -A t root-file:a.txt',
      );
      expect(
        const GraphSplit('a', message: null, hunks: hunks, insertBefore: <String>['t']).command,
        'jj split -r a -B t -i',
      );
      expect(const GraphSplit('a', message: null, insertBefore: <String>['t']).pendingKeys, <String>{'a', 't'});
      const what = GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'a.txt');
      final GraphSquash edited = const GraphSquash(from: <String>['a'], into: 't', what: what).withEditedDescription(
        'D\n',
      );
      expect((edited.editedDescription, edited.into, edited.what), ('D\n', 't', what));
    });

    test(
      'Story 10.53: discard is jj restore — root-file: paths on @, -c below @, -i with no paths for a partial pick',
      () {
        const what = GraphDiffWhat(files: 2, hunks: 2, whole: true);
        const keep = HunkChoice(left: <String>['t'], files: <FileSelection>[FileSelection.whole('c.txt')]);
        expect(
          const GraphRestore('w', what: what, paths: <String>['a.txt', 'b c']).command,
          'jj restore root-file:a.txt \'root-file:"b c"\'',
        );
        expect(
          const GraphRestore('kmnvxoqpzz', what: what, changesIn: 'kmnvx', paths: <String>['a.txt']).command,
          'jj restore -c kmnvx root-file:a.txt',
        );
        expect(
          const GraphRestore('w', what: what, paths: <String>['a.txt'], keep: keep, right: <String>['r']).command,
          'jj restore -i',
        );
        expect(
          const GraphRestore('kmnvxoqpzz', what: what, changesIn: 'kmnvx', keep: keep).command,
          'jj restore -c kmnvx -i',
        );
        expect(
          const GraphRestore('kmnvxoqpzz', what: what, changesIn: 'kmnvx', paths: <String>['a']).pendingKeys,
          <String>{'kmnvxoqpzz'},
        );
      },
    );

    test('pending keys are the changes the action names', () {
      expect(const GraphEdit('a').pendingKeys, <String>{'a'});
      expect(const GraphNew(parents: <String>['a'], insertBefore: <String>['b']).pendingKeys, <String>{'a', 'b'});
      expect(const GraphNew(revsets: <String>['main'], revsetTarget: 'k').pendingKeys, <String>{'k'});
      expect(const GraphAbandon(<String>['a', 'b']).pendingKeys, <String>{'a', 'b'});
      expect(const GraphSquash(from: <String>['s'], into: 't').pendingKeys, <String>{'s', 't'});
      expect(const GraphSquash().pendingKeys, isEmpty);
      expect(const GraphBookmarkMove(<String>['m'], to: 'k').pendingKeys, <String>{'k'});
      expect(const GraphUndo(GraphEdit('a')).pendingKeys, isEmpty);
    });
  });
}

/// [_textFieldOld] after the edit: old lines 6-32 moved right by two spaces inside `Semantics(child: …)`.
String _textFieldNew() {
  final List<String> lines = _textFieldOld.split('\n');
  return <String>[
    ...lines.take(4),
    '    return Semantics(',
    '      identifier: identifier,',
    '      child: TextField(',
    for (final String line in lines.sublist(5, 32)) '  $line',
    '      ),',
    ...lines.skip(32),
  ].join('\n');
}
