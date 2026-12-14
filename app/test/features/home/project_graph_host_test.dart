// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart' show RefKind;
import 'package:zanshin/src/features/bookmarks/ref_delete_flow.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart' show GraphRef;
import 'package:zanshin/src/features/graph/graph_minimap.dart';
import 'package:zanshin/src/features/graph/graph_out_of_date_notice.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLoad;
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/ignore_host.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/stale_notice.dart';
import 'package:zanshin/src/features/home/project_graph_host.dart';
import 'package:zanshin/src/features/home/project_scope.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart' show PushChangeTarget;
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/undo_timeline/operation_changes_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show mainWindowKey;
import 'package:zanshin_core/zanshin_core.dart'
    show
        Bookmark,
        LocalBookmark,
        OpHeadsChangedEvent,
        RefDistance,
        RemoteBookmark,
        WatchErrorEvent,
        ZanshinFfiException;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsButton, ZsChangeId, ZsColors, ZsIconButton, ZsTooltip;

import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/fake_projects.dart';
import '../../helpers/fake_projects_environment.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_component.dart';
import '../graph/graph_harness.dart' show handLayout;

void main() {
  setUpIconRegistry();
  setUpTestWorker();

  testWidgets('Story 10.51: Reload pressed three times: one run, busy while its layout is in flight; the other presses '
      'start nothing', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    useShellWindow(tester);
    final repos = FakeProjectRepos();
    final source = ScriptedGraphSource();
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(repos: repos, graphSources: (_) => source),
    );
    final ProjectSession session = component.session;
    addTearDown(session.dispose);
    final ActiveGraph activeGraph = component.activeGraph;
    addTearDown(activeGraph.dispose);
    ProjectGraphSlots? lastSlots;
    await tester.runAsync(() => session.open('/r/zanshin'));

    await tester.pumpWidget(
      shellHost(
        component.graphHosts.create(
          builder: (context, slots) {
            lastSlots = slots;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ?slots.graph,
                Align(alignment: Alignment.topRight, child: slots.sync),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(source.requests, hasLength(1));
    expect(activeGraph.value?.model.layout, isNotNull);
    final Finder graphView = find.byType(GraphView);
    final GraphView view = tester.widget<GraphView>(graphView);
    expect(view.inspectorModel, isNotNull, reason: "the card menu's Describe… opens the inspector");
    expect(view.bookmarks, isNotNull, reason: "the bookmark popover's Track / Untrack read");
    // Story 10.44: the popover's Delete goes to the project's delete flow, whose sheet sits above the graph.
    expect(find.ancestor(of: graphView, matching: find.byType(RefDeleteHost)), findsOneWidget);
    final ProjectScope scope = lastSlots!.scope!;
    final IgnoreHost ignoreHost = tester.widget<IgnoreHost>(
      find.ancestor(of: graphView, matching: find.byType(IgnoreHost)),
    );
    expect(ignoreHost.flow, same(scope.ignore), reason: "the file menu's Ignore… opens its dialog there");
    expect(view.search, same(scope.search), reason: "a failing search's card leads to it");
    expect(view.deleteBookmark, isNotNull);
    view.deleteBookmark!('feat', <Bookmark>[
      const Bookmark(name: 'feat', target: 'a', kind: LocalBookmark(), conflicted: false, synced: true),
      const Bookmark(
        name: 'feat',
        target: 'a',
        kind: RemoteBookmark('origin', tracked: true),
        conflicted: false,
        synced: true,
      ),
    ]);
    final RefDeleteRequest? pendingBookmark = scope.refDelete.pending;
    expect(pendingBookmark?.name, 'feat');
    expect(pendingBookmark?.remotes, <String>['origin']);
    scope.refDelete.cancel();
    await tester.pump();
    // Story 10.45: the tag popover reads the project's tags and deletes through the same flow, as a tag.
    expect(view.tags, isNotNull, reason: "the tag popover's states and Track / Untrack read");
    expect(view.deleteTag, isNotNull);
    // Story 11.30: the tag sheets' unsigned-commits notice reads through the project.
    expect(view.tagUnsigned, isNotNull, reason: "the tag sheets' sign-on-push notice read");
    view.deleteTag!('v1', <Bookmark>[
      const Bookmark(name: 'v1', target: 'a', kind: LocalBookmark(), conflicted: false, synced: true),
      const Bookmark(
        name: 'v1',
        target: 'a',
        kind: RemoteBookmark('origin', tracked: true),
        conflicted: false,
        synced: true,
      ),
    ]);
    final RefDeleteRequest? pendingTag = scope.refDelete.pending;
    expect(pendingTag?.kind, RefKind.tag);
    expect(pendingTag?.name, 'v1');
    expect(pendingTag?.remotes, <String>['origin']);
    scope.refDelete.cancel();
    await tester.pump();

    // Story 10.16: the minimap slot follows View › Show Minimap (default on).
    expect(lastSlots?.minimap, isA<GraphMinimap>());
    final GraphPreferences preferences = activeGraph.value!.preferences..setShowMinimap(false);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(lastSlots?.minimap, isNull);
    preferences.setShowMinimap(true);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    source.hold = true;
    final int reads = repos.repoAt('/r/zanshin').reads;
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsIdentifier('graph.reload'));
      await tester.pump();
    }
    expect(source.requests, hasLength(2), reason: 'one in flight; the presses during the run start nothing');
    final Finder reloadButton = find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == 'graph.reload');
    expect(tester.widget<ZsIconButton>(reloadButton).busy, isTrue);
    source.hold = false;
    source.held.single.complete(GraphLoad(keysLayout(<String>['a', 'b', 'c'], at: 'a')));
    await tester.pump();
    await tester.pump();
    expect(source.requests, hasLength(2), reason: 'nothing was queued');

    // The inspector slot follows the selection.
    expect(lastSlots?.inspector, isNull);
    scope.model.select('a');
    await tester.pump();
    expect(lastSlots?.inspector, isA<GraphInspector>());
    scope.model.select(null);
    await tester.pump();
    expect(lastSlots?.inspector, isNull);

    // The stale notice slot follows a stale working copy and its Update runs the recovery.
    expect(lastSlots?.staleNotice, isNull);
    source
      ..respond = ((_) => throw staleError('stale'))
      ..emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pump();
    await tester.pump();
    final Widget? notice = lastSlots?.staleNotice;
    expect(notice, isA<StaleNotice>());
    final staleNotice = notice! as StaleNotice;
    expect(staleNotice.command, 'jj workspace update-stale');
    staleNotice.onUpdate!();
    await tester.pump();
    expect(source.updates, 1);

    // The session's queued work started in the fake zone: alternate real time and pumps until it is done.
    var closed = false;
    unawaited(session.closeProject().then((_) => closed = true));
    final watch = Stopwatch()..start();
    while (!closed && watch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(closed, isTrue);
    final FakeProjectRepo repoAfterPresses = repos.repoAt('/r/zanshin');
    expect(repoAfterPresses.reads, greaterThan(reads), reason: 'the presses refreshed the session');
    expect(activeGraph.value, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });

  testWidgets('a failed watcher shows the out-of-date pill in the stale slot: its Reload runs the Reload; a landed '
      'Reload or a watcher event clears it, a failed Reload keeps it, a stale working copy wins', (tester) async {
    useShellWindow(tester);
    final source = ScriptedGraphSource();
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(graphSources: (_) => source),
    );
    final ProjectSession session = component.session;
    addTearDown(session.dispose);
    final ActiveGraph activeGraph = component.activeGraph;
    addTearDown(activeGraph.dispose);
    ProjectGraphSlots? lastSlots;
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pumpWidget(
      shellHost(
        component.graphHosts.create(
          builder: (context, slots) {
            lastSlots = slots;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ?slots.graph,
                Align(alignment: Alignment.topCenter, child: slots.staleNotice),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump();
    final SyncModel sync = lastSlots!.scope!.sync;
    final Finder pill = find.byType(GraphOutOfDateNotice);
    final Finder reload = find.bySemanticsIdentifier('graph-out-of-date.reload');

    /// The Reload's project and remote reads run in the fake zone: alternate real time and pumps until it is done.
    Future<void> reloadAndSettle() async {
      await tester.tap(reload);
      await tester.pump();
      final watch = Stopwatch()..start();
      while (sync.reloading && watch.elapsed < const Duration(seconds: 10)) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump();
      }
      expect(sync.reloading, isFalse);
      await tester.pump();
    }

    expect(pill, findsNothing);
    source.emit(const WatchErrorEvent(0, 'watch failed'));
    await tester.pump();
    expect(pill, findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is ZsTooltip && w.message == 'watch failed'), findsOneWidget);

    // A failed Reload keeps it.
    source.respond = (_) => throw const ZanshinFfiException('jj.io_error');
    final int requests = source.requests.length;
    await reloadAndSettle();
    expect(source.requests, hasLength(requests + 1), reason: 'its Reload ran the Reload');
    expect(pill, findsOneWidget);

    // While a Reload runs, its button is busy; once it lands, the pill goes.
    source
      ..respond = ((_) => keysLayout(<String>['a', 'b', 'c'], at: 'a'))
      ..hold = true;
    final int heldBefore = source.held.length;
    await tester.tap(reload);
    await tester.pump();
    final running = Stopwatch()..start();
    while (source.held.length == heldBefore && running.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(sync.reloading, isTrue);
    expect(tester.widget<ZsButton>(find.descendant(of: pill, matching: find.byType(ZsButton))).busy, isTrue);
    source.hold = false;
    source.held.last.complete(GraphLoad(keysLayout(<String>['a', 'b', 'c'], at: 'a')));
    while (sync.reloading && running.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    await tester.pump();
    expect(pill, findsNothing);

    // A watcher event clears it.
    source.emit(const WatchErrorEvent(0, 'watch failed'));
    await tester.pump();
    expect(pill, findsOneWidget);
    source.emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pump();
    expect(pill, findsNothing);

    // A stale working copy wins.
    source.emit(const WatchErrorEvent(0, 'watch failed'));
    await tester.pump();
    source.respond = (_) => throw staleError('stale');
    await reloadAndSettle();
    expect(lastSlots?.scope?.model.degraded, 'watch failed');
    expect(pill, findsNothing);
    expect(find.byType(StaleNotice), findsOneWidget);

    var closed = false;
    unawaited(session.closeProject().then((_) => closed = true));
    final watch = Stopwatch()..start();
    while (!closed && watch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(closed, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a project switch publishes the new graph; the host clears only its own binding', (tester) async {
    useShellWindow(tester);
    final source = ScriptedGraphSource()..respond = (_) => keysLayout(<String>['a'], at: 'a');
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(graphSources: (_) => source),
    );
    final ProjectSession session = component.session;
    addTearDown(session.dispose);
    final ActiveGraph activeGraph = component.activeGraph;
    addTearDown(activeGraph.dispose);
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pumpWidget(
      shellHost(
        component.graphHosts.create(
          builder: (context, slots) => Stack(fit: StackFit.expand, children: <Widget>[?slots.graph, slots.sync]),
        ),
      ),
    );
    await tester.pump();
    final GraphMenuBinding first = activeGraph.value!;

    // Opening the scope gave the entry its view state id in a settings write queued in the fake zone (Story 10.37):
    // the open's own writes queue behind it, so alternate real time and pumps until it is done.
    var opened = false;
    unawaited(session.open('/r/jj').then((_) => opened = true));
    final openWatch = Stopwatch()..start();
    while (!opened && openWatch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(opened, isTrue);
    await tester.pump();
    final GraphMenuBinding second = activeGraph.value!;
    expect(second, isNot(same(first)), reason: "the new repository's graph");

    // Another graph took the slot meanwhile: the host's close leaves it alone.
    final foreignModel = GraphViewModel();
    addTearDown(foreignModel.dispose);
    final foreignPreferences = GraphPreferences(component.settings);
    addTearDown(foreignPreferences.dispose);
    final foreign = GraphMenuBinding(model: foreignModel, preferences: foreignPreferences);
    activeGraph.value = foreign;
    var closed = false;
    unawaited(session.closeProject().then((_) => closed = true));
    final watch = Stopwatch()..start();
    while (!closed && watch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(closed, isTrue);
    expect(activeGraph.value, same(foreign));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('each repository gets its own objects, wired to each other and to the app-wide ones', (tester) async {
    final source = ScriptedGraphSource()..respond = (_) => keysLayout(<String>['a'], at: 'a');
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(graphSources: (_) => source),
    );
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    final repos = FakeProjectRepos();
    Future<ProjectScope> scopeAt(String path) async =>
        component.projectScopes.create((await tester.runAsync(() => repos.open(path)))!, path, toasts).scope;

    final ProjectScope one = await scopeAt('/r/one');
    final ProjectScope other = await scopeAt('/r/other');
    await tester.pump();

    expect(source.requests, hasLength(2), reason: 'each scope started its own graph');
    expect(other.model, isNot(same(one.model)));
    expect(other.search, isNot(same(one.search)));
    final Matcher isOneModel = same(one.model);
    final Matcher isOneSearch = same(one.search);
    final Matcher isOneRefDelete = same(one.refDelete);
    final Matcher isAppSettings = same(component.settings);
    expect(one.search.model, isOneModel);
    expect(one.inspector.graph, isOneModel);
    expect(one.bookmarks.graph, isOneModel);
    expect(one.bookmarks.search, isOneSearch);
    // Story 10.44: one delete flow for both lists, over the graph's runner and the sync's push.
    expect(one.bookmarks.kind, RefKind.bookmark);
    expect(one.tags.kind, RefKind.tag);
    expect(one.tags.search, isOneSearch);
    expect(one.bookmarks.deletes, isOneRefDelete);
    expect(one.tags.deletes, isOneRefDelete);
    expect(one.refDelete.graph, isOneModel);
    expect(one.refDelete.push, isNotNull);
    expect(one.refDelete.toasts, same(toasts));
    expect(other.refDelete, isNot(same(one.refDelete)));
    // The file menu's "Ignore…": without `ignore` the row is gone, without the toasts a failed read says nothing.
    expect(one.inspector.ignore, isNotNull);
    expect(one.ignore.graph, isOneModel);
    expect(one.ignore.toasts, same(toasts));
    expect(one.binding.model, isOneModel);
    expect(one.binding.sync, same(one.sync));
    expect(one.inspector.settings, isAppSettings);
    expect(other.inspector.settings, isAppSettings, reason: 'one store for the app');
    // The graph's toasts show the inspector's cleared picks, the scope's own inspector's.
    expect(one.graphToasts.model, isOneModel);
    expect(one.graphToasts.inspector, same(one.inspector));

    final OperationChangesModel changes = one.operationChanges(operation: 'an operation');
    expect(changes.operation, 'an operation');
    expect(changes.settings, isAppSettings);

    changes.dispose();
    one.dispose();
    expect(one.graphToasts.inspector, isNull, reason: "the kept messages must not keep the inspector's diffs");
    expect(() => one.ignore.addListener(() {}), throwsFlutterError, reason: 'the ignore flow ended with its project');
    other.dispose();
  });

  testWidgets("a scope's fetch holds the app's leave until the scope is disposed", (tester) async {
    final source = ScriptedGraphSource()..respond = (_) => keysLayout(<String>['a'], at: 'a');
    final remotes = FakeRemoteSync();
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(graphSources: (_) => source, remoteSyncs: (_, _) => remotes),
    );
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    final repos = FakeProjectRepos();
    final ProjectScope scope = component.projectScopes
        .create((await tester.runAsync(() => repos.open('/r/one')))!, '/r/one', toasts)
        .scope;
    await tester.pump();
    remotes.fetchGate = Completer<void>();
    unawaited(scope.sync.fetch());
    await tester.pump();

    bool? answer;
    unawaited(component.windows.mayClose().then((leave) => answer = leave));
    await tester.pump();
    expect(scope.leave.operations, hasLength(1), reason: "the scope's fetch is on the app's leave sheet");
    expect(answer, isNull);
    scope.dispose();
    await tester.pump();
    expect(answer, isTrue, reason: 'the fetch went with its scope');
    remotes.fetchGate!.complete();
    await tester.pump();
  });

  testWidgets("the open project's unsaved drafts mark the project window until the project closes", (tester) async {
    final source = ScriptedGraphSource()..respond = (_) => keysLayout(<String>['a'], at: 'a');
    final TestComponent component = await testComponent(tester, testModule: TestModule(graphSources: (_) => source));
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    final ProjectScope scope = component.projectScopes
        .create((await tester.runAsync(() => FakeProjectRepos().open('/r/one')))!, '/r/one', toasts)
        .scope;
    await tester.pump();
    bool edited() => component.windows.isEdited(mainWindowKey);
    expect(edited(), isFalse);

    scope.inspector.updateDraft('a', (summary: 'mine', details: ''));
    expect(edited(), isTrue, reason: 'a describe draft');
    scope.inspector.updateDraft('a', (summary: '', details: ''));
    expect(edited(), isFalse, reason: 'typed back');
    scope.inspector.updateComposerDraft('a', (summary: 'mine', details: ''));
    expect(edited(), isTrue, reason: 'a composer draft');

    scope.dispose();
    expect(edited(), isFalse, reason: 'the project closed: its drafts went with it');
  });

  testWidgets("the bookmark list checks the scope's tag list: a bookmark and a tag of one name hint at the tag", (
    tester,
  ) async {
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(
        graphSources: (_) => source,
        refListSources: (_, kind) => FakeBookmarkListSource(<Bookmark>[
          localRow('v1', kind == RefKind.bookmark ? 'k2' : 'k0'),
        ]),
      ),
    );
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    final ProjectScope one = component.projectScopes
        .create((await tester.runAsync(() => FakeProjectRepos().open('/r/one')))!, '/r/one', toasts)
        .scope;
    addTearDown(one.dispose);
    // The two lists read once the graph has an operation.
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    expect(one.bookmarks.rows.singleWhere((row) => row.display == 'v1').tag?.changeId.id, 'k0');
  });

  testWidgets(
    "the inspector's bookmark chips show the Bookmarks panel's states once the list is read; a local bookmark "
    'without a tracked remote reads "local"',
    (tester) async {
      useShellWindow(tester);
      RefDistance exactly(int count) => RefDistance(lower: count, upper: count);
      // A tracked remote's counts are the remote's: its `behind` is what the local bookmark has more.
      Bookmark origin(String name, {int ahead = 0, int behind = 0}) =>
          remoteRow(name, 'origin', 'b', synced: false, ahead: exactly(ahead), behind: exactly(behind));
      final list = FakeBookmarkListSource(<Bookmark>[
        for (final name in const <String>['up', 'down', 'both', 'fresh']) localRow(name, 'a', synced: false),
        origin('up', behind: 2),
        origin('down', ahead: 1),
        origin('both', ahead: 1, behind: 2),
        remoteRow('fresh', 'origin', null, synced: false),
        localRow('main', 'a'),
        remoteRow('main', 'origin', 'a'),
        localRow('solo', 'a'),
        localRow('clash', 'a', synced: false, conflicted: true),
        localRow('torn', 'a', synced: false, conflicted: true),
        localRow('other', 'a', synced: false),
        remoteRow('other', 'origin', 'b', synced: false),
        localRow('twin', 'b'),
      ])..gate = Completer<void>();
      final source = ScriptedGraphSource(
        respond: (_) => handLayout(
          const <(String, int, int)>[('a', 1, 0), ('b', 0, 0)],
          edges: const <(int, int)>[(0, 1)],
          workingCopy: 0,
          operationId: 'op1',
          // jj calls a bookmark without a tracked remote synced.
          refs: const <List<GraphRef>>[
            <GraphRef>[
              GraphRef('up', synced: false),
              GraphRef('down', synced: false),
              GraphRef('both', synced: false),
              GraphRef('fresh', synced: false),
              GraphRef('main'),
              GraphRef('solo'),
              GraphRef('unlisted'),
              GraphRef('main', remote: 'origin'),
              GraphRef('clash', synced: false, conflicted: true),
              // The list read the conflict first.
              GraphRef('torn', synced: false),
              GraphRef('other', synced: false),
            ],
            <GraphRef>[GraphRef('twin')],
          ],
          flags: const <int>[0, RecordedGraphLayout.flagDivergent],
          offsets: const <int?>[null, 0],
        ),
      );
      final TestComponent component = await testComponent(
        tester,
        testModule: TestModule(
          graphSources: (_) => source,
          refListSources: (_, kind) => kind == RefKind.bookmark ? list : FakeBookmarkListSource(const <Bookmark>[]),
        ),
      );
      addTearDown(component.session.dispose);
      addTearDown(component.activeGraph.dispose);
      await tester.runAsync(() => component.session.open('/r/zanshin'));
      await tester.pumpWidget(
        shellHost(
          component.graphHosts.create(
            builder: (context, slots) => Align(
              alignment: Alignment.topRight,
              child: SizedBox(width: 460, height: 840, child: slots.inspector),
            ),
          ),
        ),
      );
      await tester.pump();
      component.activeGraph.value!.model.select('a');
      await tester.pump();

      /// What the chip of [name] shows after the name, its colour, and what VoiceOver reads after the name.
      (String, Color?, String) stateOf(String name) {
        final Finder label = find.text(name);
        final List<Text> texts = tester
            .widgetList<Text>(
              find.descendant(
                of: find.ancestor(of: label, matching: find.byType(Row)).first,
                matching: find.byType(Text),
              ),
            )
            .toList();
        expect(texts.first.data, name);
        final Text? state = texts.elementAtOrNull(1);
        final String spoken = tester.getSemantics(label).label;
        expect(spoken, startsWith(name));
        return (state?.data ?? '', state?.style?.color, spoken.substring(name.length).trim());
      }

      final ZsColors colors = ZsColors.of(tester.element(find.text('main')));
      void expectOwnWords() {
        expect(stateOf('main@origin'), ('remote', colors.remote, 'remote'));
        expect(stateOf('clash'), ('conflicted', colors.conflict, 'conflicted'));
      }

      for (final name in const <String>[
        'up',
        'down',
        'both',
        'fresh',
        'main',
        'solo',
        'torn',
        'other',
        'unlisted',
      ]) {
        expect(stateOf(name), ('', null, ''), reason: 'the list is not read yet');
      }
      expectOwnWords();

      list.gate!.complete();
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      final states = <String, (String, Color?, String)>{
        'up': ('↑2', colors.add, 'ahead of origin by 2'),
        'down': ('↓1', colors.rem, 'behind origin by 1'),
        'both': ('↕', colors.textDim, 'diverged from origin'),
        'fresh': ('↑', colors.add, 'not on origin yet'),
        'main': ('✓', colors.textDim, 'in sync with origin'),
        'solo': ('local', colors.textDim, 'local only'),
        'torn': ('conflicted', colors.conflict, 'conflicted'),
        'other': ('*', colors.textDim, 'differs from origin'),
        // The list lacks the name.
        'unlisted': ('', null, ''),
      };
      expect(<String, (String, Color?, String)>{for (final String name in states.keys) name: stateOf(name)}, states);
      expectOwnWords();

      component.activeGraph.value!.model.select('b');
      await tester.pump();
      expect(stateOf('twin'), ('divergent', colors.textDim, 'divergent'), reason: 'before "local", as in the panel');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets("the Undo Timeline reads again when the scope's graph loads after a failed load", (tester) async {
    final source = ScriptedGraphSource()..respond = (_) => throw const ZanshinFfiException('jj.config_error');
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(graphSources: (_) => source),
    );
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    final ProjectScope one = component.projectScopes
        .create((await tester.runAsync(() => FakeProjectRepos().open('/r/one')))!, '/r/one', toasts)
        .scope;
    addTearDown(one.dispose);
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    expect((one.model.error?.code, one.undoTimeline.loading), ('jj.config_error', false));
    var reads = 0;
    one.undoTimeline.addListener(() => reads += one.undoTimeline.loading ? 1 : 0);

    source.respond = (_) => keysLayout(<String>['a'], at: 'a');
    one.model.retry();
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    expect((one.model.error, reads), (null, 1));
  });

  testWidgets('a jj config write reaches the inspector once, until the scope is disposed (Story 5.12)', (tester) async {
    final source = ScriptedGraphSource()..respond = (_) => keysLayout(<String>['a'], at: 'a');
    final env = _CountingEnvironment();
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(environment: env, graphSources: (_) => source),
    );
    final toasts = ShellToasts();
    addTearDown(toasts.dispose);
    final repos = FakeProjectRepos();
    final ProjectScope one = component.projectScopes
        .create((await tester.runAsync(() => repos.open('/r/one')))!, '/r/one', toasts)
        .scope;
    await tester.pump();
    var notified = 0;
    void count() => notified++;
    one.inspector.addListener(count);
    // One notifier for the test: each read of its count below is live.
    final _CountingWrites writes = env.writes;
    final int listening = writes.listeners;

    writes.fire();
    expect(notified, 1);

    // The operation view listens to the same writes.
    final OperationChangesModel changes = one.operationChanges(operation: 'an operation');
    expect(writes.listeners, listening + 1);
    changes.dispose();
    expect(writes.listeners, listening);

    one.inspector.removeListener(count);
    one.dispose();
    expect(writes.listeners, listening - 2, reason: 'the reasons and the inspector stop listening');
  });

  group('sync wiring (Story 11.8)', () {
    /// The host over an open `/r/zanshin` at [poll], its sync over [remotes]; [layout] replaces the three plain cards.
    Future<(ProjectSession, ActiveGraph)> mount(
      WidgetTester tester,
      FakeRemoteSync remotes, {
      RemotePollSetting poll = RemotePollSetting.fiveMinutes,
      RecordedGraphLayout? layout,
    }) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource()..respond = (_) => layout ?? keysLayout(<String>['a', 'b', 'c'], at: 'a');
      final TestComponent component = await testComponent(
        tester,
        testModule: TestModule(graphSources: (_) => source, remoteSyncs: (_, _) => remotes),
      );
      final ProjectRegistry registry = component.registry;
      final ProjectSession session = component.session;
      addTearDown(session.dispose);
      final ActiveGraph activeGraph = component.activeGraph;
      addTearDown(activeGraph.dispose);
      await tester.runAsync(() => session.open('/r/zanshin'));
      await tester.runAsync(() => registry.setRemotePoll('/r/zanshin', poll));
      await tester.pumpWidget(
        shellHost(
          component.graphHosts.create(
            builder: (context, slots) => Stack(fit: StackFit.expand, children: <Widget>[?slots.graph, slots.sync]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return (session, activeGraph);
    }

    Future<void> unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox.shrink());

    testWidgets('a running fetch puts the dot on syncing; the reading after it writes the real state', (tester) async {
      final remotes = FakeRemoteSync()..fetchGate = Completer<void>();
      final (ProjectSession session, ActiveGraph activeGraph) = await mount(tester, remotes);
      final sync = activeGraph.value!.sync! as SyncModel;
      // The store's writes started in the fake zone: alternate real time and pumps until [done].
      Future<void> settle(ValueGetter<bool> done) async {
        final watch = Stopwatch()..start();
        while (!done() && watch.elapsed < const Duration(seconds: 10)) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
          await tester.pump();
        }
      }

      expect(sync.canFetch, isTrue);
      unawaited(sync.fetch());
      await settle(() => session.current?.status == ProjectStatus.syncing);
      expect(session.current?.status, ProjectStatus.syncing);
      remotes.fetchGate!.complete();
      await settle(() => !sync.fetching && session.current?.status == ProjectStatus.clean);
      expect(sync.fetching, isFalse);
      final ProjectStatus? statusAfterFetch = session.current?.status;
      expect(statusAfterFetch, ProjectStatus.clean);
      await unmount(tester);
    });

    testWidgets('the app turning active polls once; with the poll Off it does not', (tester) async {
      final remotes = FakeRemoteSync();
      await mount(tester, remotes);
      // After the check at the opening.
      remotes.log.clear();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(remotes.log, <String>['changes origin']);
      await unmount(tester);

      final off = FakeRemoteSync();
      await mount(tester, off, poll: RemotePollSetting.off);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(hours: 1));
      expect(off.log, isEmpty);
      await unmount(tester);
    });

    testWidgets('no remote is asked while another app is in front; the return asks each once, then the timer goes on', (
      tester,
    ) async {
      final remotes = FakeRemoteSync()
        ..fetchRemoteNames = <String>['origin', 'upstream']
        ..names = <String>['origin', 'upstream'];
      await mount(tester, remotes);
      // After the check at the opening. The recorder's list: each read below sees the calls made so far.
      final List<String> log = remotes.log..clear();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(log, isEmpty, reason: 'inactive');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(log, isEmpty, reason: 'hidden');

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(log, <String>['changes origin', 'changes upstream']);

      log.clear();
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(log, <String>['changes origin', 'changes upstream'], reason: 'the timer, in front again');
      await unmount(tester);
    });

    testWidgets('a project that opens while another app is in front asks its remotes at the return', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      final remotes = FakeRemoteSync();
      final (_, ActiveGraph activeGraph) = await mount(tester, remotes);
      expect(activeGraph.value!.sync!.canFetch, isTrue, reason: 'its remotes are read');
      expect(remotes.log, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(remotes.log, <String>['changes origin']);
      await unmount(tester);
    });

    testWidgets("the sheet's change row is the selected change, else @", (tester) async {
      final remotes = FakeRemoteSync();
      final (_, ActiveGraph activeGraph) = await mount(tester, remotes, poll: RemotePollSetting.off);
      final sync = activeGraph.value!.sync! as SyncModel;
      final GraphViewModel model = activeGraph.value!.model;

      sync.openPush();
      expect(sync.pushSheet?.change, (shown: const ZsChangeId('@'), rev: '@'));
      sync.pushSheetClosed();

      model.select('b');
      sync.openPush();
      final PushChangeTarget? changeAfterSelect = sync.pushSheet?.change;
      expect(changeAfterSelect, (shown: const ZsChangeId('b', prefix: 1), rev: 'b'));
      sync.pushSheetClosed();
      await unmount(tester);
    });

    testWidgets("a divergent selection's change row shows its change id with /n and runs with its commit id", (
      tester,
    ) async {
      const commit = '6f0da20758eb351bc9bc22c5fd04eb23042f0595';
      final (_, ActiveGraph activeGraph) = await mount(
        tester,
        FakeRemoteSync(),
        poll: RemotePollSetting.off,
        layout: handLayout(
          const <(String, int, int)>[('a', 1, 0), (commit, 0, 0)],
          workingCopy: 0,
          changeIds: const <String>['a', 'xsytzwlpqyyrxxymnunsotsyzwqylrpm'],
          flags: const <int>[0, RecordedGraphLayout.flagDivergent],
          offsets: const <int?>[null, 1],
          prefixLengths: const <int>[1, 2],
        ),
      );
      final sync = activeGraph.value!.sync! as SyncModel;
      activeGraph.value!.model.select(commit);
      sync.openPush();
      final PushChangeTarget? change = sync.pushSheet?.change;
      expect(change, (shown: const ZsChangeId('xsytzwlpqyyrxxymnunsotsyzwqylrpm', prefix: 2, offset: 1), rev: commit));
      sync.pushSheetClosed();
      await unmount(tester);
    });
  });
}

/// Config writes that count their listeners and fire on demand.
class _CountingWrites extends ChangeNotifier {
  var listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }

  void fire() => notifyListeners();
}

/// A [FakeProjectsEnvironment] whose [configWrites] are [writes].
class _CountingEnvironment extends FakeProjectsEnvironment {
  final writes = _CountingWrites();

  @override
  Listenable get configWrites => writes;
}
