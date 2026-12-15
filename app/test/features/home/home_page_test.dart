// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:flutter/foundation.dart' show AsyncCallback, AsyncValueSetter, ValueListenable;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart' show RefKind;
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_out_of_date_notice.dart';
import 'package:zanshin/src/features/graph/graph_search_field.dart';
import 'package:zanshin/src/features/graph/graph_search_shortcuts.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_controls.dart';
import 'package:zanshin/src/features/graph/new_change_button.dart';
import 'package:zanshin/src/features/graph/stale_notice.dart';
import 'package:zanshin/src/features/home/home_page.dart';
import 'package:zanshin/src/features/home/project_scope.dart' show GraphSourceOf, RefListSourceOf, RemoteSyncOf;
import 'package:zanshin/src/features/projects/project_capsule.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart' show ShellController;
import 'package:zanshin/src/features/shell/shell_empty_island.dart';
import 'package:zanshin/src/features/shell/shell_rail.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart' show PushRequest;
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_rail_item.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart'
    show
        Bookmark,
        GitRefUpdate,
        GitRefUpdateKind,
        OpHeadsChangedEvent,
        RepoDetectResult,
        RepoKind,
        WatchErrorEvent,
        ZanshinFfiException,
        ZanshinWarning,
        ZanshinWarningCode;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart' show ZanshinShellPlatform;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/fake_projects.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/recording_shell.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_component.dart';
import '../../helpers/toast_lines.dart';

/// How long `settle` waits, in real time, for work started in the fake zone.
const _settleBudget = Duration(seconds: 10);

/// Counts the windows the page asks for.
class _Actions implements AppWindowActions {
  final settings = <SettingsTarget?>[];

  var projects = 0;

  var configurations = 0;

  @override
  Future<void> openProjects() async => projects++;

  @override
  Future<void> openRevsetConfigs() async => configurations++;

  @override
  Future<void> openPush() async {}

  @override
  Future<void> openSettings({SettingsTarget? target}) async => settings.add(target);

  @override
  Future<void> openProjectConfigFile(ProjectConfigFile file) async {}
}

/// Wraps the [home] page in what a test needs above it.
typedef _HomeWrap = Widget Function(Widget home);

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late RecordingShell shell;
  setUp(() => ZanshinShellPlatform.instance = shell = RecordingShell());
  tearDown(() => shell.close());

  late ActiveGraph activeGraph;
  late HomePageFactory homePages;

  /// Pumps the DI graph's home page over a fresh settings store and the graph's project session on fake repositories
  /// ([repos], a fresh one when null) in a 1440 × 900 window showing [appearance], wrapped by [wrap]; returns the
  /// session, which [before] sees first. The graph is published to [activeGraph], the graph's. [graphSources],
  /// [refListSources] and [remoteSyncs] replace what the graph, the Bookmarks and Tags lists and the sync read, the
  /// app's when null.
  Future<ProjectSession> pumpHome(
    WidgetTester tester, {
    ZsAppearance appearance = const ZsAppearance(),
    _HomeWrap? wrap,
    FakeProjectRepos? repos,
    AsyncValueSetter<ProjectSession>? before,
    GraphSourceOf? graphSources,
    RefListSourceOf? refListSources,
    RemoteSyncOf? remoteSyncs,
  }) async {
    useShellWindow(tester);
    final TestComponent component = await testComponent(
      tester,
      testModule: TestModule(
        repos: repos,
        graphSources: graphSources,
        refListSources: refListSources,
        remoteSyncs: remoteSyncs,
      ),
    );
    final ProjectSession session = component.session;
    addTearDown(session.dispose);
    if (before != null) {
      await tester.runAsync(() => before(session));
    }
    activeGraph = component.activeGraph;
    addTearDown(activeGraph.dispose);
    homePages = component.homePageFactory;
    final Widget home = shellHost(homePages.create(), appearance: appearance);
    await tester.pumpWidget(wrap?.call(home) ?? home);
    return session;
  }

  /// Lets an open the page started in the fake zone finish its settings writes (real file IO) until [done].
  ///
  /// The wait is bounded by [_settleBudget] of real time, not by a number of polls: each write is fsync'd and
  /// chained, so under the full gate's parallel load one can take seconds. The dart:core `Stopwatch` reads real
  /// time here: fake_async fakes timers, microtasks and `package:clock`, not `Stopwatch`.
  Future<void> settle(WidgetTester tester, ValueGetter<bool> done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < _settleBudget) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      // With a duration, so the session's wait for a turn of the event loop ends.
      await tester.pump(Duration.zero);
    }
    expect(
      done(),
      isTrue,
      reason:
          'settings writes not done after ${watch.elapsedMilliseconds} ms of real time '
          '(budget ${_settleBudget.inSeconds} s)',
    );
  }

  /// Opens [path], or closes the project for null, and lets the page follow.
  ///
  /// A test that fetches must open the project with it: Fetch starts only once the sync has read the remotes. The pumps
  /// finish those reads here, in the fake zone, but not the reads of a project opened in `runAsync`.
  Future<void> go(WidgetTester tester, ProjectSession session, String? path) async {
    var done = false;
    unawaited((path == null ? session.closeProject() : session.open(path)).then((_) => done = true));
    await settle(tester, () => done);
    await tester.pump();
    await tester.pump();
  }

  /// Waits for the leave sheet a switch asks with while a push or fetch runs, then presses its [button].
  Future<void> answerLeave(WidgetTester tester, String button) async {
    final Finder pressed = find.widgetWithText(ZsButton, button);
    await settle(tester, () => pressed.evaluate().isNotEmpty);
    // The sheet's entrance, and the exit of a menu the switch came from.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(pressed);
    await tester.pump();
  }

  Finder capsuleName(String name) => find.descendant(of: find.byType(ProjectCapsule), matching: find.text(name));

  testWidgets(
    'the home is the floating shell: the window canvas, a drag row over the bar, three empty islands and a disabled '
    'Reload, no rail',
    (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpHome(tester);

      expect(find.byType(FloatingShell), findsOneWidget);
      final Finder canvas = find.byType(ZsCanvas);
      expect(canvas, findsOneWidget);
      expect(tester.getRect(canvas), const Rect.fromLTWH(0, 0, 1440, 900));
      expect(tester.getRect(find.byType(WindowDragArea)), const Rect.fromLTWH(0, 0, 1440, 68));
      final RenderObject canvasBox = tester.renderObject(canvas);
      bool reachesCanvas(Offset at) => tester.hitTestOnBinding(at).path.any((entry) => entry.target == canvasBox);
      expect(reachesCanvas(const Offset(600, 30)), isFalse, reason: 'a press in the bar row moves the window only');
      expect(reachesCanvas(const Offset(600, 400)), isTrue, reason: 'below it the canvas (the graph) takes it');
      final Finder empty = find.byType(ShellEmptyIsland);
      expect(empty, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(tester.getSize(empty.at(i)), const Size.square(44));
      }
      expect(tester.getTopLeft(empty.first), const Offset(91, 12));
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('graph.reload')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        reason: 'no project open: nothing to reload',
      );
      expect(find.byType(GraphView), findsNothing);
      expect(find.byType(ShellRail), findsNothing);
      expect(find.byType(PinnedPanel), findsNothing);
      handle.dispose();
    },
  );

  for (final (ZsTheme theme, ZsColors colors) in <(ZsTheme, ZsColors)>[
    (ZsTheme.night, ZsColors.night),
    (ZsTheme.paper, ZsColors.paper),
  ]) {
    testWidgets('in ${theme.name} the canvas sits under the theme whose --canvas it paints', (tester) async {
      await pumpHome(tester, appearance: ZsAppearance(theme: theme));
      expect(ZsColors.of(tester.element(find.byType(ZsCanvas))).canvas, colors.canvas);
    });
  }

  testWidgets('a pan in the bar row starts a window drag; a double tap runs the titlebar action', (tester) async {
    await pumpHome(tester);

    await tester.dragFrom(const Offset(600, 30), const Offset(80, 20));
    expect(shell.calls, <String>['startWindowDrag']);

    await tester.tapAt(const Offset(600, 30));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(600, 30));
    await tester.pumpAndSettle();
    expect(shell.calls, <String>['startWindowDrag', 'performTitlebarDoubleClickAction']);

    await tester.dragFrom(const Offset(600, 400), const Offset(80, 20));
    expect(shell.calls, hasLength(2), reason: 'below the row a pan reaches the canvas, not the window');
  });

  testWidgets('with a project open PLACE is its capsule at 91, 12 and the graph fills VIEW and ACTION; closing it '
      'empties them', (
    tester,
  ) async {
    final ProjectSession session = await pumpHome(tester);
    final Finder capsule = find.byType(ProjectCapsule);
    final Finder floatingShell = find.byType(FloatingShell);
    final Finder emptyIsland = find.byType(ShellEmptyIsland);
    final Finder graphView = find.byType(GraphView);
    final Finder searchShortcuts = find.byType(GraphSearchShortcuts);
    expect(capsule, findsNothing);
    final State shellState = tester.state(floatingShell);
    final Matcher sameShell = same(shellState);

    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();

    expect(capsule, findsOneWidget);
    expect(tester.getTopLeft(capsule), const Offset(91, 12));
    expect(find.descendant(of: capsule, matching: find.text('zanshin')), findsOneWidget);
    expect(emptyIsland, findsNothing);
    expect(graphView, findsOneWidget);
    expect(find.byType(GraphViewControls), findsOneWidget);
    expect(find.byType(NewChangeButton), findsOneWidget);
    expect(tester.widget<GraphSearchShortcuts>(searchShortcuts).search, isNotNull);
    expect(session.current?.status, ProjectStatus.clean);
    final State shellAfterOpen = tester.state(floatingShell);
    expect(shellAfterOpen, sameShell, reason: 'opening remounts no shell');

    await tester.runAsync(session.closeProject);
    await tester.pump();
    expect(capsule, findsNothing);
    expect(graphView, findsNothing);
    final GraphSearchShortcuts shortcutsAfterClose = tester.widget<GraphSearchShortcuts>(searchShortcuts);
    expect(shortcutsAfterClose.search, isNull);
    expect(emptyIsland, findsNWidgets(3));
    final State shellAfterClose = tester.state(floatingShell);
    expect(shellAfterClose, sameShell, reason: 'closing remounts no shell');
  });

  testWidgets('a switch during a fetch that never ends asks first; Stop and Switch and a close return at once and '
      'cancel the fetch', (
    tester,
  ) async {
    final remotes = FakeRemoteSync()..fetchGate = Completer<void>();
    final repos = FakeProjectRepos();
    final ProjectSession session = await pumpHome(tester, repos: repos, remoteSyncs: (_, _) => remotes);
    await go(tester, session, '/r/zanshin');
    // The worker closes a handle only after its running call: its close waits as long as the fetch does.
    repos.closeGate = Completer<void>();
    addTearDown(repos.closeGate!.complete);

    unawaited(activeGraph.value!.sync!.fetch());
    await settle(tester, () => session.current?.status == ProjectStatus.syncing);
    expect(remotes.log, <String>['changes origin', 'fetch'], reason: 'the opening asks the remote');
    var switched = false;
    unawaited(session.open('/r/jj').then((_) => switched = true));
    await answerLeave(tester, 'Stop and Switch');
    await settle(tester, () => switched);
    expect(session.current?.path, '/r/jj');
    expect(remotes.log, <String>['changes origin', 'fetch', 'cancel fetch', 'changes origin']);
    expect(repos.log, contains('close /r/zanshin'));

    await tester.pump();
    unawaited(activeGraph.value!.sync!.fetch());
    await settle(tester, () => session.current?.status == ProjectStatus.syncing);
    var closed = false;
    unawaited(session.closeProject().then((_) => closed = true));
    await settle(tester, () => closed);
    expect(session.current, isNull);
    expect(remotes.log, <String>['changes origin', 'fetch', 'cancel fetch', 'changes origin', 'fetch', 'cancel fetch']);
    expect(repos.log, contains('close /r/jj'));
    expect(find.bySemanticsIdentifier('sync-toast'), findsNothing, reason: 'a cancelled fetch shows no toast');
  });

  testWidgets('a refresh asked for during a fetch or a push holds neither the leave sheet of a switch nor a close', (
    tester,
  ) async {
    final remotes = FakeRemoteSync()
      ..fetchGate = Completer<void>()
      ..pushGate = Completer<void>();
    // As the worker: a read of the handle runs only once no fetch or push holds it.
    final repos = FakeProjectRepos()..readBehind = (_) => remotes.handleFree;
    final ProjectSession session = await pumpHome(tester, repos: repos, remoteSyncs: (_, _) => remotes);
    await go(tester, session, '/r/zanshin');

    unawaited(activeGraph.value!.sync!.fetch());
    await settle(tester, () => session.current?.status == ProjectStatus.syncing);
    // The app turned active: no reading goes to the worker while the fetch runs.
    session.refresh();
    var switched = false;
    unawaited(session.open('/r/jj').then((_) => switched = true));
    await answerLeave(tester, 'Stop and Switch');
    await settle(tester, () => switched);
    expect(session.current?.path, '/r/jj');
    expect(remotes.log, <String>['changes origin', 'fetch', 'cancel fetch', 'changes origin']);
    expect(repos.log, contains('close /r/zanshin'));

    await tester.pump();
    final sync = activeGraph.value!.sync! as SyncModel;
    unawaited(sync.pushNow(const PushRequest()));
    await settle(tester, () => session.current?.status == ProjectStatus.syncing);
    session.refresh();
    var closed = false;
    unawaited(session.closeProject().then((_) => closed = true));
    await settle(tester, () => closed);
    expect(session.current, isNull);
    expect(remotes.log, <String>[
      'changes origin',
      'fetch',
      'cancel fetch',
      'changes origin',
      'jj git push',
      'cancel jj git push',
    ]);
    expect(repos.log, contains('close /r/jj'));
  });

  for (final fetching in <bool>[false, true]) {
    testWidgets('a switch from the capsule menu with the inspector open throws nothing, also after the window closes '
        '(${fetching ? 'a fetch running' : 'no fetch'})', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final remotes = FakeRemoteSync();
      if (fetching) {
        final Completer<void> gate = remotes.fetchGate = Completer<void>();
        addTearDown(gate.complete);
      }
      final ProjectSession session = await pumpHome(
        tester,
        graphSources: (_) => ScriptedGraphSource(),
        remoteSyncs: (_, _) => remotes,
      );
      await go(tester, session, '/r/jj');
      await go(tester, session, '/r/zanshin');
      activeGraph.value!.model.select('b');
      await tester.pump();
      await tester.pump(ZsMotion.full.durExitLg);
      expect(find.byType(GraphInspector), findsOneWidget);
      if (fetching) {
        unawaited(activeGraph.value!.sync!.fetch());
        await settle(tester, () => session.current?.status == ProjectStatus.syncing);
      }

      await tester.tap(find.bySemanticsIdentifier('project-capsule'));
      await tester.pump();
      await tester.pump(ZsMotion.full.durMenu);
      await tester.tap(find.bySemanticsIdentifier('project-menu-recent-1'));
      await tester.pump(ZsMotion.full.durBlink * 2);
      if (fetching) {
        await answerLeave(tester, 'Stop and Switch');
      }
      await settle(tester, () => session.current?.path == '/r/jj');
      expect(find.byType(GraphInspector), findsNothing, reason: "the old project's inspector goes with its graph");
      for (var i = 0; i < 10; i++) {
        await tester.pump(ZsMotion.full.durExitLg ~/ 5);
      }

      expect(capsuleName('jj'), findsOneWidget);
      expect(find.byType(ErrorWidget), findsNothing);
      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });
  }

  testWidgets('closing the project with the inspector open throws nothing; the inspector goes with the graph', (
    tester,
  ) async {
    final ProjectSession session = await pumpHome(tester, graphSources: (_) => ScriptedGraphSource());
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    await tester.pump();
    activeGraph.value!.model.select('b');
    await tester.pump();
    await tester.pump(ZsMotion.full.durExitLg);
    expect(find.byType(GraphInspector), findsOneWidget);

    await tester.runAsync(session.closeProject);
    await tester.pump();
    expect(find.byType(GraphInspector), findsNothing);
    for (var i = 0; i < 10; i++) {
      await tester.pump(ZsMotion.full.durExitLg ~/ 5);
    }
    expect(find.byType(ErrorWidget), findsNothing);
  });

  for (final shown in <String>['out-of-date notice', 'stale notice', 'rail preview', 'fading rail preview']) {
    for (final close in <bool>[false, true]) {
      testWidgets('${close ? 'closing the project' : 'a switch to another project'} with the $shown shown throws '
          'nothing; a notice stays for its exit, a preview of the old project goes at once', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        ScriptedGraphSource? source;
        final ProjectSession session = await pumpHome(tester, graphSources: (_) => source = ScriptedGraphSource());
        await tester.runAsync(() => session.open('/r/jj'));
        await tester.runAsync(() => session.open('/r/zanshin'));
        await tester.pump();
        await tester.pump();
        final Finder slot = switch (shown) {
          'out-of-date notice' => find.byType(GraphOutOfDateNotice),
          'stale notice' => find.byType(StaleNotice),
          _ => find.byType(RailPreview),
        };
        switch (shown) {
          case 'out-of-date notice':
            source!.emit(const WatchErrorEvent(0, 'watch failed'));
            await tester.pump();
            expect(find.byType(GraphOutOfDateNotice), findsOneWidget);
          case 'stale notice':
            source!
              ..respond = ((_) => throw staleError('stale'))
              ..emit(const OpHeadsChangedEvent(0, <String>[]));
            await settle(tester, () => find.byType(StaleNotice).evaluate().isNotEmpty);
          default:
            final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
            addTearDown(mouse.removePointer);
            await mouse.addPointer(location: Offset.zero);
            await mouse.moveTo(tester.getCenter(find.bySemanticsIdentifier('rail-bookmarks')));
            await tester.pump(ZsMotion.full.delayCallout);
            await tester.pump(ZsMotion.full.durExitLg);
            expect(slot, findsOneWidget);
            if (shown == 'fading rail preview') {
              await mouse.moveTo(Offset.zero);
              await tester.pump(ZsMotion.full.delayCalloutOut);
              await tester.pump();
              expect(tester.widget<FloatingShell>(find.byType(FloatingShell)).controller.previewId, isNull);
              expect(slot, findsOneWidget, reason: 'its exit plays');
            }
        }

        // The switch or close lands while a fading preview's exit still plays.
        await tester.runAsync(close ? session.closeProject : () => session.open('/r/jj'));
        await tester.pump();
        if (close) {
          expect(session.current, isNull);
        } else {
          expect(capsuleName('jj'), findsOneWidget);
        }
        if (shown.endsWith('notice')) {
          expect(slot, findsOneWidget, reason: "the old project's notice is kept for its exit");
        } else {
          expect(slot, findsNothing, reason: "the old project's preview goes at once, also under the pointer");
        }
        for (var i = 0; i < 10; i++) {
          await tester.pump(ZsMotion.full.durExitLg ~/ 5);
        }

        expect(slot, findsNothing);
        expect(find.byType(ErrorWidget), findsNothing);
        await tester.pumpWidget(const SizedBox());
        handle.dispose();
      });
    }
  }

  for (final close in <bool>[true, false]) {
    testWidgets('${close ? 'closing the project' : 'a switch to another project'} with the rail preview open: the next '
        'project shows no preview and holds no calm until a rail item is hovered', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final ProjectSession session = await pumpHome(tester, graphSources: (_) => ScriptedGraphSource());
      await tester.runAsync(() => session.open('/r/jj'));
      await tester.runAsync(() => session.open('/r/zanshin'));
      await tester.pump();
      await tester.pump();
      final Finder preview = find.byType(RailPreview);
      ShellController controller() => tester.widget<FloatingShell>(find.byType(FloatingShell)).controller;
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      Future<void> hoverBookmarks() async {
        await mouse.moveTo(tester.getCenter(find.bySemanticsIdentifier('rail-bookmarks')));
        await tester.pump(ZsMotion.full.delayCallout);
        await tester.pump(ZsMotion.full.durExitLg);
      }

      await hoverBookmarks();
      expect(preview, findsOneWidget);

      if (close) {
        await tester.runAsync(session.closeProject);
        await tester.pump();
        expect(controller().previewId, isNull, reason: 'closed with its project, not on the next open');
        expect(controller().calm.held, isFalse);
      }
      // The pointer leaves the rail for the graph; a switch lands before the preview's close wait ends.
      await mouse.moveTo(const Offset(700, 500));
      await tester.runAsync(() => session.open('/r/jj'));
      await tester.pump();
      await tester.pump();
      expect(capsuleName('jj'), findsOneWidget);
      expect(preview, findsNothing, reason: 'the next project shows no preview without a hover');
      expect(controller().previewId, isNull);
      expect(controller().calm.held, isFalse, reason: 'the closed preview holds calm no longer');
      for (var i = 0; i < 10; i++) {
        await tester.pump(ZsMotion.full.durExitLg ~/ 5);
      }
      expect(preview, findsNothing);

      await hoverBookmarks();
      expect(preview, findsOneWidget, reason: 'a hover opens the preview as before');
      expect(
        tester.widget<FloatingShell>(find.byType(FloatingShell)).railItems,
        contains(same(tester.widget<RailPreview>(preview).item)),
      );
      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });
  }

  for (final close in <bool>[true, false]) {
    testWidgets(
      '${close ? 'closing the project' : 'a switch to another project'} with the flyout open: it goes at once '
      'with its calm hold, the pin and the width stay, and the next project shows it only after a click',
      (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final ProjectSession session = await pumpHome(tester, graphSources: (_) => ScriptedGraphSource());
        useShellWindow(tester, const Size(1000, 900));
        await tester.runAsync(() => session.open('/r/jj'));
        await tester.runAsync(() => session.open('/r/zanshin'));
        await tester.pump();
        await tester.pump();
        final Finder flyout = find.byWidgetPredicate((w) => w is PinnedPanel && w.identifier == 'flyout');
        ShellController controller() => tester.widget<FloatingShell>(find.byType(FloatingShell)).controller;
        // The inspector takes the room a pinned panel needs.
        Future<void> openInspector() async {
          activeGraph.value!.model.select('b');
          await tester.pump();
          await tester.pump(ZsMotion.full.durExitLg);
        }

        Future<void> clickBookmarks() async {
          await tester.tap(find.bySemanticsIdentifier('rail-bookmarks'));
          await tester.pump();
          await tester.pump(ZsMotion.full.durExitLg);
        }

        controller().panelWidth = 280;
        await openInspector();
        await clickBookmarks();
        expect(flyout, findsOneWidget);
        expect(controller().calm.held, isTrue);

        void expectGone() {
          expect(flyout, findsNothing, reason: "the old project's flyout plays no exit");
          expect(controller().flyoutOpen, isFalse);
          expect(controller().calm.held, isFalse);
          expect((controller().pinnedId, controller().panelWidth), ('bookmarks', 280));
        }

        if (close) {
          await tester.runAsync(session.closeProject);
          await tester.pump();
          expect(session.current, isNull);
          expectGone();
        }
        await tester.runAsync(() => session.open('/r/jj'));
        await tester.pump();
        expect(capsuleName('jj'), findsOneWidget);
        expectGone();
        await tester.pump();
        await openInspector();
        expectGone();

        await clickBookmarks();
        expect(flyout, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        handle.dispose();
      },
    );
  }

  testWidgets("Edit › Find's binding focuses the graph search field", (tester) async {
    final ProjectSession session = await pumpHome(tester);
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    final Finder field = find.descendant(of: find.byType(GraphSearchField), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isFalse);

    activeGraph.value!.focusSearch!();
    await tester.pump();
    final EditableText fieldAfterFind = tester.widget<EditableText>(field);
    expect(fieldAfterFind.focusNode.hasFocus, isTrue);
  });

  testWidgets('the graph is published to ActiveGraph per repository and cleared when the project switches or closes', (
    tester,
  ) async {
    final ProjectSession session = await pumpHome(tester);
    expect(activeGraph.value, isNull);

    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    final GraphMenuBinding? first = activeGraph.value;
    expect(first, isNotNull);
    final Finder graphView = find.byType(GraphView);
    final Finder searchField = find.byType(GraphSearchField);
    expect(tester.widget<GraphView>(graphView).model, same(first!.model));
    expect(first.focusSearch, isNotNull);
    expect(first.search, isNotNull, reason: 'the Configurations window counts through it (Story 10.22)');
    final State graphState = tester.state(graphView);
    final State searchState = tester.state(searchField);

    await tester.runAsync(() => session.open('/r/jj'));
    await tester.pump();
    expect(tester.state(graphView), isNot(same(graphState)), reason: 'a fresh graph state');
    expect(tester.state(searchField), isNot(same(searchState)), reason: 'no old search text');
    final GraphMenuBinding? second = activeGraph.value;
    expect(second, isNotNull);
    expect(second!.model, isNot(same(first.model)), reason: 'a new set of graph objects for the new repository');
    final GraphView viewAfterSwitch = tester.widget<GraphView>(graphView);
    expect(viewAfterSwitch.model, same(second.model));
    expect(() => first.model.addListener(() {}), throwsFlutterError, reason: 'the old model is disposed');

    await tester.runAsync(session.closeProject);
    await tester.pump();
    expect(activeGraph.value, isNull);
  });

  testWidgets('the Undo Timeline runs through the graph model; Reload refreshes the session and reloads the graph', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final repos = FakeProjectRepos();
    final ProjectSession session = await pumpHome(tester, repos: repos);
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();

    final FloatingShell shell = tester.widget<FloatingShell>(find.byType(FloatingShell));
    final panel = shell.railItems.singleWhere((item) => item.id == 'undo').panel as UndoTimelinePanel;
    expect(panel.actions, same(activeGraph.value!.model));

    final FakeProjectRepo repo = repos.repoAt('/r/zanshin');
    final Finder reload = find.bySemanticsIdentifier('graph.reload');
    expect(
      tester.getSemantics(reload),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: true),
    );
    final int reads = repo.reads;
    final int handleReads = repo.handleReads;
    await tester.tap(reload);
    var drained = false;
    unawaited(session.open('/r/zanshin').then((_) => drained = true));
    await settle(tester, () => drained);
    expect(repo.reads, reads + 1, reason: 'one ProjectSession.refresh');
    expect(
      repo.handleReads,
      handleReads + 4,
      reason: "one layout request, reading the handle's logDefaults; the sync's three remote reads (Story 11.8)",
    );
    handle.dispose();
  });

  testWidgets("the shell's minimap card width is the open graph's minimapSource.cardWidth", (tester) async {
    FloatingShell shell() => tester.widget<FloatingShell>(find.byType(FloatingShell));
    final ProjectSession session = await pumpHome(tester, repos: FakeProjectRepos());
    final FloatingShell shellWithoutProject = shell();
    expect(shellWithoutProject.minimapWidth, isNull, reason: 'no project, no graph');

    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    final GraphMenuBinding firstGraph = activeGraph.value!;
    final ValueListenable<double> first = firstGraph.model.minimapSource.cardWidth;
    final FloatingShell shellWithFirst = shell();
    expect(shellWithFirst.minimap, isNotNull, reason: 'the shell only sizes a shown minimap');
    expect(shellWithFirst.minimapWidth, same(first));

    await tester.runAsync(() => session.open('/r/jj'));
    await tester.pump();
    final GraphMenuBinding secondGraph = activeGraph.value!;
    final FloatingShell shellWithSecond = shell();
    expect(shellWithSecond.minimapWidth, same(secondGraph.model.minimapSource.cardWidth));
    expect(shellWithSecond.minimapWidth, isNot(same(first)), reason: "the old project's model is disposed");
  });

  testWidgets("a creation's warnings show as the toast \"Opened ‹name›\" with a warn clause, reported once", (
    tester,
  ) async {
    const warning = ZanshinWarning(
      code: ZanshinWarningCode.identityMissing,
      message:
          'Name and email not configured. Until configured, your commits will be created with the empty identity, and '
          "can't be pushed to remotes.",
    );
    final repos = FakeProjectRepos()..creationWarnings['/r/fresh'] = const <ZanshinWarning>[warning];
    final ProjectSession session = await pumpHome(tester, repos: repos);

    await tester.runAsync(() => session.initRepo('/r/fresh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final ZsToast toast = tester.widget(find.byType(ZsToast));
    expect(toast.message.toPlainText(), 'Opened fresh · ${warning.message}');
    expectToastLinesPainted(tester);
    expect(toast.tooltip, warning.message);
    expect(toast.actions, isEmpty);
    expect(session.openReport.value, isNull, reason: 'taken');

    // Its longest hold, then its exit.
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ZsToast), findsNothing);
  });

  testWidgets("the open toast paints every line of a jj warning of several lines, also before an untracked bookmark's "
      'clause', (tester) async {
    const warning = ZanshinWarning(
      code: ZanshinWarningCode.unresolvedConflicts,
      message: 'There are unresolved conflicts at these paths:\na.txt    2-sided conflict\nb.txt    2-sided conflict',
    );
    final repos = FakeProjectRepos()
      ..creationWarnings['/r/git'] = const <ZanshinWarning>[warning]
      ..creationTrackable['/r/git'] = const <String>['main@origin'];
    final ProjectSession session = await pumpHome(tester, repos: repos);

    await tester.runAsync(() => session.convert('/r/git'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final ZsToast toast = tester.widget(find.byType(ZsToast));
    expect(toast.message.toPlainText(), "Opened git · ${warning.message} · main@origin isn't tracked");
    expect(toast.tooltip, startsWith(warning.message));
    expectToastLinesPainted(tester);
  });

  testWidgets("the open toast's tooltip is in mono while a warning holds jj's diagram", (tester) async {
    const alias = ZanshinWarning(
      code: ZanshinWarningCode.configAliasInvalid,
      message:
          'Failed to load `revset-aliases.bad(`:  --> 1:5\n  |\n1 | bad(\n  |     ^---\n  |\n'
          '  = expected <strict_identifier>',
    );
    const plain = ZanshinWarning(
      code: ZanshinWarningCode.unresolvedConflicts,
      message: 'There are unresolved conflicts at these paths:\na.txt    2-sided conflict',
    );
    final repos = FakeProjectRepos()
      ..creationWarnings['/r/alias'] = const <ZanshinWarning>[alias]
      ..creationWarnings['/r/plain'] = const <ZanshinWarning>[plain];
    final ProjectSession session = await pumpHome(tester, repos: repos);
    for (final (String path, ZanshinWarning warning, bool mono, String spoken)
        in <(String, ZanshinWarning, bool, String)>[
          (
            '/r/alias',
            alias,
            true,
            'Opened alias · Failed to load `revset-aliases.bad(`: Expected <strict_identifier>.',
          ),
          ('/r/plain', plain, false, 'Opened plain · ${plain.message}'),
        ]) {
      await tester.runAsync(() => session.convert(path));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final Finder toast = find.byType(ZsToast);
      final ZsTooltip tooltip = tester.widget(
        find.descendant(
          of: toast,
          matching: find.byWidgetPredicate((w) => w is ZsTooltip && w.message == warning.message),
        ),
      );
      expect(tooltip.mono, mono, reason: path);
      expect(tester.getSemantics(toast).label, spoken);
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    }
  });

  testWidgets('Story 11.22: a conversion that left main@origin untracked names it, warns and offers Track', (
    tester,
  ) async {
    final repos = FakeProjectRepos()
      ..creationTrackable['/r/git'] = const <String>['main@origin']
      ..creationTrackable['/r/two'] = const <String>['main@origin', 'dev@origin'];
    final ProjectSession session = await pumpHome(tester, repos: repos);

    await tester.runAsync(() => session.convert('/r/git'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final Finder toastFinder = find.byType(ZsToast);
    final ZsToast gitToast = tester.widget(toastFinder);
    expect(gitToast.message.toPlainText(), "Opened git · main@origin isn't tracked");
    expect(gitToast.tone, ZsToastTone.warn);
    final ZsToastAction track = gitToast.actions.single;
    expect(track.label, 'Track');
    expect(
      track.tooltip,
      'Keeps your local bookmark updated from the remote on future fetches (Git: upstream tracking).',
    );
    expect(track.cmd, 'jj bookmark track main@origin');
    expect(
      gitToast.tooltip,
      contains("The following remote bookmarks aren't associated with the existing local bookmarks:\n  main@origin"),
    );
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.runAsync(() => session.convert('/r/two'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final ZsToast twoToast = tester.widget(toastFinder);
    expect(twoToast.message.toPlainText(), "Opened two · 2 remote bookmarks aren't tracked");
    final ZsToastAction trackAll = twoToast.actions.single;
    expect(trackAll.label, 'Track all');
    expect(
      trackAll.tooltip,
      'Keeps your local bookmarks updated from their remotes on future fetches (Git: upstream tracking).',
    );
    expect(trackAll.cmd, 'jj bookmark track main@origin dev@origin');
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 300));
  });

  for (final (String name, String command) in const <(String, String)>[
    ('a b', '''jj bookmark track '"a b"@origin\''''),
    ('ümlaut', "jj bookmark track 'ümlaut@origin'"),
    ('foo--bar', 'jj bookmark track foo--bar@origin'),
  ]) {
    testWidgets("the open toast shows $name without jj's quotes; its tooltip keeps jj's hint, Track's command is "
        "spelled as the app's other ones", (tester) async {
      final repos = FakeProjectRepos()..creationTrackable['/r/git'] = <String>['"$name"@origin'];
      final ProjectSession session = await pumpHome(tester, repos: repos);

      await tester.runAsync(() => session.convert('/r/git'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final ZsToast toast = tester.widget(find.byType(ZsToast));
      expect(toast.message.toPlainText(), "Opened git · $name@origin isn't tracked");
      expect(toast.actions.single.cmd, command);
      expect(
        toast.tooltip,
        allOf(contains('\n  "$name"@origin\n'), contains('''\n  jj bookmark track '"$name"@origin'\n''')),
      );
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 300));
    });
  }

  testWidgets('the open toast and its tooltip say a warning jj gives twice once', (tester) async {
    const warning = ZanshinWarning(
      code: ZanshinWarningCode.identityMissing,
      message: 'Name and email not configured.',
    );
    final repos = FakeProjectRepos()..creationWarnings['/r/git'] = const <ZanshinWarning>[warning, warning];
    final ProjectSession session = await pumpHome(tester, repos: repos);

    await tester.runAsync(() => session.convert('/r/git'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final ZsToast toast = tester.widget(find.byType(ZsToast));
    expect((toast.message.toPlainText(), toast.tooltip), ('Opened git · ${warning.message}', warning.message));
  });

  testWidgets("Story 11.22 closing: the linked-worktree warning follows jj's trackable hint in the tooltip", (
    tester,
  ) async {
    const identity = ZanshinWarning(
      code: ZanshinWarningCode.identityMissing,
      message: 'Name and email not configured.',
    );
    const worktree = ZanshinWarning(
      code: ZanshinWarningCode.colocatedInGitWorktree,
      message: 'This is a linked Git worktree.',
    );
    final repos = FakeProjectRepos()
      ..creationWarnings['/r/wt'] = const <ZanshinWarning>[identity, worktree]
      ..creationTrackable['/r/wt'] = const <String>['main@origin'];
    final ProjectSession session = await pumpHome(tester, repos: repos);

    await tester.runAsync(() => session.convert('/r/wt'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final ZsToast toast = tester.widget(find.byType(ZsToast));
    expect(
      toast.tooltip,
      <String>[
        'Name and email not configured.',
        "Hint: The following remote bookmarks aren't associated with the existing local bookmarks:",
        '  main@origin',
        'Hint: Run the following command to keep local bookmarks updated on future pulls:',
        '  jj bookmark track main@origin',
        ('In Git a branch follows its remote counterpart; jj links a local bookmark to its remote one only once you '
            'track it — then fetches and pushes keep them together.'),
        'This is a linked Git worktree.',
      ].join('\n'),
    );
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('Story 11.22: Track all tracks every symbol in one call and dismisses; a refusal shows an error toast', (
    tester,
  ) async {
    final repos = FakeProjectRepos()..creationTrackable['/r/two'] = const <String>['main@origin', 'dev@origin'];
    final ProjectSession session = await pumpHome(tester, repos: repos);

    await tester.runAsync(() => session.convert('/r/two'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final Finder toast = find.byType(ZsToast);
    tester.widget<ZsToast>(toast).actions.single.onPressed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repos.log.where((entry) => entry.startsWith('track')), <String>['track /r/two main@origin dev@origin']);
    expect(find.bySemanticsIdentifier('project-toast'), findsNothing, reason: 'dismissed');
    expect(toast, findsNothing);
    final Finder bell = find.byWidgetPredicate(
      (widget) => widget is ZsIconButton && widget.identifier == 'rail-notifications',
    );
    await tester.tap(bell);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final Finder list = find.byType(PinnedPanel);
    expect(find.descendant(of: list, matching: find.textContaining('Opened two')), findsOneWidget);
    expect(
      find.descendant(of: list, matching: find.text('Track all')),
      findsNothing,
      reason: 'it ran',
    );
    await tester.tap(bell);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    repos.creationTrackable['/r/bad'] = const <String>['main@origin'];
    await tester.runAsync(() => session.convert('/r/bad'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    repos.repoAt('/r/bad').trackError = const ZanshinFfiException.withReport(
      'jj.invalid_input',
      'No such remote bookmark',
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['a hint'],
    );
    final ZsToast badToast = tester.widget<ZsToast>(toast);
    badToast.actions.single.onPressed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final ZsToast error = tester.widget(toast);
    expect(error.identifier, 'project-toast-track-error');
    expect(error.message.toPlainText(), 'No such remote bookmark\na hint', reason: "jj's hint under its text");
    expect(
      error.tooltip,
      'No such remote bookmark\na hint',
      reason: 'the toast draws one line: its tooltip shows the hint',
    );
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 300));
  });

  for (final (List<String> left, String message, String label) in const <(List<String>, String, String)>[
    (<String>['main@origin'], "Opened two · main@origin isn't tracked", 'Track'),
    (<String>['main@origin', 'dev@origin'], "Opened two · 2 remote bookmarks aren't tracked", 'Track all'),
  ]) {
    testWidgets('a conversion that was only listed offers $label on its first opening, and nothing on the second', (
      tester,
    ) async {
      final repos = FakeProjectRepos()
        ..creationTrackable['/r/two'] = const <String>['main@origin', 'dev@origin', 'old@origin']
        ..settledBookmarks['/r/two'] = <String>{'old@origin', if (left.length == 1) 'dev@origin'};
      final ProjectSession session = await pumpHome(tester, repos: repos);
      final Finder toast = find.byType(ZsToast);
      Future<void> run(AsyncCallback call) async {
        await tester.runAsync(call);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      await run(() => session.open('/r/other'));
      await run(() => session.convert('/r/two', opens: () => false));
      expect(toast, findsNothing);

      await run(() => session.open('/r/two'));
      expect(tester.widget<ZsToast>(toast).message.toPlainText(), message);
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repos.log.where((entry) => entry.startsWith('track')), <String>['track /r/two ${left.join(' ')}']);

      await run(() => session.open('/r/other'));
      await run(() => session.open('/r/two'));
      expect(toast, findsNothing);
    });
  }

  testWidgets('a failed track carries a kind, so a second one replaces the first', (tester) async {
    final repos = FakeProjectRepos()..creationTrackable['/r/bad'] = const <String>['main@origin'];
    final ProjectSession session = await pumpHome(tester, repos: repos);
    await tester.runAsync(() => session.convert('/r/bad'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    repos.repoAt('/r/bad').trackError = const ZanshinFfiException('jj.invalid_input', 'No such remote bookmark');
    final VoidCallback track = tester.widget<ZsToast>(find.byType(ZsToast)).actions.single.onPressed;
    final Finder errors = find.byWidgetPredicate(
      (widget) => widget is ZsToast && widget.identifier == 'project-toast-track-error',
    );

    track();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(errors, findsOneWidget);
    final Element first = tester.element(errors);
    track();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // The first one fades in place.
    await tester.pump(const Duration(milliseconds: 300));
    expect(errors, findsOneWidget, reason: 'the second failed track replaced the first');
    expect(tester.element(errors), isNot(first));
    tester.widget<ZsToast>(errors).onDismiss!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('a track on a repository whose close was asked for shows no error toast', (tester) async {
    final repos = FakeProjectRepos()..creationTrackable['/r/bad'] = const <String>['main@origin'];
    final ProjectSession session = await pumpHome(tester, repos: repos);
    await tester.runAsync(() => session.convert('/r/bad'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final VoidCallback track = tester.widget<ZsToast>(find.byType(ZsToast)).actions.single.onPressed;
    // The close is asked for, but the session has not taken the toast away yet.
    unawaited(repos.repoAt('/r/bad').close());

    track();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byWidgetPredicate((widget) => widget is ZsToast && widget.identifier == 'project-toast-track-error'),
      findsNothing,
    );
  });

  for (final (String how, AsyncValueSetter<ProjectSession> leave) in <(String, AsyncValueSetter<ProjectSession>)>[
    ('a switch to another project', (session) => session.open('/r/other')),
    ('closing the project', (session) => session.closeProject()),
  ]) {
    testWidgets('the "Opened" toast with Track goes with its repository on $how', (tester) async {
      final repos = FakeProjectRepos()..creationTrackable['/r/two'] = const <String>['main@origin'];
      final ProjectSession session = await pumpHome(tester, repos: repos);

      await tester.runAsync(() => session.convert('/r/two'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.bySemanticsIdentifier('project-toast'), findsOneWidget);

      await tester.runAsync(() => leave(session));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.bySemanticsIdentifier('project-toast'),
        findsNothing,
        reason: 'its Track would run on a closed handle',
      );
      expect(repos.log.where((entry) => entry.startsWith('track')), isEmpty);
    });
  }

  testWidgets('a report the session holds before the window mounts shows once it mounts, and is taken', (tester) async {
    const warning = ZanshinWarning(code: ZanshinWarningCode.identityMissing, message: 'Name and email not configured.');
    final repos = FakeProjectRepos()..creationWarnings['/r/fresh'] = const <ZanshinWarning>[warning];
    final ProjectSession session = await pumpHome(
      tester,
      repos: repos,
      before: (session) async {
        await session.initRepo('/r/fresh');
        expect(session.openReport.value, isNotNull);
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final ZsToast toast = tester.widget(find.byType(ZsToast));
    expect(toast.message.toPlainText(), 'Opened fresh · Name and email not configured.');
    expect(session.openReport.value, isNull);
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 300));
  });

  group('the bell', () {
    final Finder bell = find.byWidgetPredicate(
      (widget) => widget is ZsIconButton && widget.identifier == 'rail-notifications',
    );
    final Finder list = find.byType(PinnedPanel);
    final Finder failure = find.descendant(of: list, matching: find.textContaining('no route to host'));
    final Finder retry = find.descendant(of: list, matching: find.text('Retry'));
    Object badge(WidgetTester tester) => tester.widget<ZsIconButton>(bell).badge ?? 0;

    FakeRemoteSync failingSync() =>
        FakeRemoteSync()..fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'no route to host');

    /// Fetches in the open project and lets its toast enter.
    Future<void> fetch(WidgetTester tester) async {
      var done = false;
      unawaited(activeGraph.value!.sync!.fetch().then((_) => done = true));
      await settle(tester, () => done);
      await tester.pump(const Duration(milliseconds: 300));
    }

    /// Clicks the bell and lets the list open or close.
    Future<void> press(WidgetTester tester) async {
      await tester.tap(bell);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('it shows while a project is open, 12 from the left and the bottom edge', (tester) async {
      final ProjectSession session = await pumpHome(tester);
      expect(bell, findsNothing);
      await go(tester, session, '/r/zanshin');
      expect(
        tester.getRect(find.ancestor(of: bell, matching: find.byType(ZsIsland))).bottomLeft,
        const Offset(12, 900 - 12),
      );
      await go(tester, session, null);
      expect(bell, findsNothing);
    });

    testWidgets('each project has its own messages; they come back with it, also in a new window, without Retry', (
      tester,
    ) async {
      final FakeRemoteSync remotes = failingSync();
      final ProjectSession session = await pumpHome(tester, remoteSyncs: (_, _) => remotes);
      await go(tester, session, '/r/zanshin');
      await fetch(tester);
      expect(find.byType(ZsToast), findsOneWidget);
      expect(badge(tester), 0, reason: 'the toast still says it');

      await go(tester, session, '/r/jj');
      expect(find.byType(ZsToast), findsNothing, reason: 'the toast went with its project');
      expect(badge(tester), 0);
      await press(tester);
      expect(failure, findsNothing);
      expect(find.textContaining('No messages yet.'), findsOneWidget);
      await press(tester);

      await go(tester, session, '/r/zanshin');
      expect(badge(tester), 1, reason: 'nobody saw it');
      await go(tester, session, null);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(shellHost(homePages.create()));
      await go(tester, session, '/r/zanshin');
      expect(badge(tester), 1);
      await press(tester);
      expect(badge(tester), 0);
      expect(failure, findsOneWidget);
      expect(retry, findsNothing, reason: 'its sync is gone');
      await press(tester);

      await go(tester, session, '/r/jj');
      await go(tester, session, '/r/zanshin');
      expect(badge(tester), 0, reason: 'seen stays seen');
    });

    testWidgets("a bookmark's and a tag's name in the list are links into the project's lists", (tester) async {
      final remotes = FakeRemoteSync()
        ..fetchAnswer = () => fetchResult(
          bookmarks: <String>['main'],
          tags: <GitRefUpdate>[
            const GitRefUpdate(name: 'v1', remote: 'origin', kind: GitRefUpdateKind.created, tracked: true),
          ],
        );
      final ProjectSession session = await pumpHome(
        tester,
        graphSources: (_) => ScriptedGraphSource(respond: bookmarkLayout),
        refListSources: (_, kind) => FakeBookmarkListSource(<Bookmark>[
          switch (kind) {
            RefKind.bookmark => remoteRow('main', 'origin', 'k1'),
            RefKind.tag => remoteRow('v1', 'origin', 'k2'),
          },
        ]),
        remoteSyncs: (_, _) => remotes,
      );
      await go(tester, session, '/r/zanshin');
      await fetch(tester);
      await press(tester);
      await tester.tap(find.descendant(of: list, matching: find.text('Show more')));
      await tester.pump();
      for (final (int link, String change) in <(int, String)>[(0, 'k1'), (1, 'k2')]) {
        await tester.tap(
          find.byWidgetPredicate(
            (widget) => widget is ZsControlCore && widget.identifier == 'notification-0-link-$link',
          ),
        );
        await tester.pump();
        expect(activeGraph.value!.model.selected, change);
      }
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('Retry in the list fetches again; the repeat is one entry that counts', (tester) async {
      final FakeRemoteSync remotes = failingSync();
      final ProjectSession session = await pumpHome(tester, remoteSyncs: (_, _) => remotes);
      await go(tester, session, '/r/zanshin');
      await fetch(tester);
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ZsToast), findsNothing);
      expect(badge(tester), 1);

      await press(tester);
      await tester.tap(retry);
      await settle(tester, () => find.textContaining('· 2×').evaluate().isNotEmpty);
      expect(remotes.log.where((entry) => entry == 'fetch'), hasLength(2));
      expect(failure, findsOneWidget);
    });

    testWidgets('a result that comes after the project closed is in the list of its own project', (tester) async {
      final FakeRemoteSync remotes = failingSync()
        ..cancelTooLate = true
        ..fetchGate = Completer<void>();
      final ProjectSession session = await pumpHome(tester, remoteSyncs: (_, _) => remotes);
      await go(tester, session, '/r/jj');
      await go(tester, session, '/r/zanshin');
      unawaited(activeGraph.value!.sync!.fetch());
      await settle(tester, () => session.current?.status == ProjectStatus.syncing);
      // A close the windows already agreed to (its leave sheet asks before): the cancel comes too late for the fetch.
      await go(tester, session, null);
      await go(tester, session, '/r/jj');
      remotes.fetchGate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ZsToast), findsNothing);
      expect(badge(tester), 0);

      await go(tester, session, '/r/zanshin');
      expect(badge(tester), 1);
      await press(tester);
      expect(failure, findsOneWidget);
    });

    testWidgets('a switch that does not happen leaves a running fetch alone; it ends with its result', (tester) async {
      final remotes = FakeRemoteSync()
        ..fetchGate = Completer<void>()
        ..fetchAnswer = () => fetchResult(bookmarks: <String>['main']);
      final repos = FakeProjectRepos()..detections['/r/plain'] = const RepoDetectResult(kind: RepoKind.neither);
      final ProjectSession session = await pumpHome(tester, repos: repos, remoteSyncs: (_, _) => remotes);
      await go(tester, session, '/r/zanshin');
      unawaited(activeGraph.value!.sync!.fetch());
      await settle(tester, () => session.current?.status == ProjectStatus.syncing);
      await go(tester, session, '/r/plain');
      expect(session.current?.path, '/r/zanshin');
      expect(remotes.log, <String>['changes origin', 'fetch'], reason: 'the opening asks the remote');
      expect(find.widgetWithText(ZsButton, 'Stop and Switch'), findsNothing, reason: 'no workspace: nothing asks');
      remotes.fetchGate!.complete();
      await settle(tester, () => find.byType(ZsToast).evaluate().isNotEmpty);
      expect(tester.widget<ZsToast>(find.byType(ZsToast)).message.toPlainText(), startsWith('Fetched from origin'));
    });

    testWidgets('a switch straight to a project whose own toast shows at once keeps no toast of the one before', (
      tester,
    ) async {
      const warning = ZanshinWarning(code: ZanshinWarningCode.identityMissing, message: 'Name and email not set.');
      final repos = FakeProjectRepos()..creationWarnings['/r/fresh'] = const <ZanshinWarning>[warning];
      final FakeRemoteSync remotes = failingSync();
      final ProjectSession session = await pumpHome(tester, repos: repos, remoteSyncs: (_, _) => remotes);
      await go(tester, session, '/r/zanshin');
      await fetch(tester);
      expect(find.byType(ZsToast), findsOneWidget);
      var created = false;
      unawaited(session.initRepo('/r/fresh').then((_) => created = true));
      await settle(tester, () => created);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.widget<ZsToast>(find.byType(ZsToast)).message.toPlainText(),
        'Opened fresh · Name and email not set.',
      );
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ZsToast), findsNothing);
      expect(badge(tester), 1, reason: "jj's warning counts until it is seen");
      expect(tester.widget<ZsIconButton>(bell).badgeTone, ZsBadgeTone.warn);
    });

    testWidgets('a project created again at a path that was open before shows its report as a toast', (tester) async {
      const warning = ZanshinWarning(code: ZanshinWarningCode.identityMissing, message: 'Name and email not set.');
      final repos = FakeProjectRepos()..creationWarnings['/r/fresh'] = const <ZanshinWarning>[warning];
      final ProjectSession session = await pumpHome(tester, repos: repos);
      Future<void> create() async {
        var done = false;
        unawaited(session.initRepo('/r/fresh').then((_) => done = true));
        await settle(tester, () => done);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      await create();
      expect(find.byType(ZsToast), findsOneWidget);
      await go(tester, session, null);
      expect(find.byType(ZsToast), findsNothing);
      await create();
      expect(find.byType(ZsToast), findsOneWidget);
    });
  });

  testWidgets('the window turning active again reads the open project once; turning inactive reads nothing', (
    tester,
  ) async {
    final ProjectSession session = await pumpHome(tester);
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    final repo = session.repo! as FakeProjectRepo;
    expect(repo.reads, 1);
    final HomePage home = tester.widget<HomePage>(find.byType(HomePage));

    /// Shows [appearance], then waits for everything the session queued (opening the open project only takes its turn).
    Future<void> show(ZsAppearance appearance) async {
      await tester.pumpWidget(shellHost(home, appearance: appearance));
      var drained = false;
      unawaited(session.open('/r/zanshin').then((_) => drained = true));
      await settle(tester, () => drained);
    }

    await show(const ZsAppearance(inactive: true));
    expect(repo.reads, 1);
    await show(const ZsAppearance());
    expect(repo.reads, 2);
  });

  testWidgets(
    "while the window is inactive an opened project's toast shows at once, a listed project's once the window "
    'turns active',
    (tester) async {
      const warning = ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.');
      final repos = FakeProjectRepos()..creationWarnings['/r/fresh'] = const <ZanshinWarning>[warning];
      final ProjectSession session = await pumpHome(tester, repos: repos);
      final HomePage home = tester.widget<HomePage>(find.byType(HomePage));
      List<String> toasts() => <String>[
        for (final ZsToast toast in tester.widgetList<ZsToast>(find.byType(ZsToast))) toast.message.toPlainText(),
      ];
      await tester.pumpWidget(shellHost(home, appearance: const ZsAppearance(inactive: true)));

      await tester.runAsync(() => session.initRepo('/r/fresh'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(toasts(), <String>['Opened fresh · ${warning.message}']);
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(toasts(), isEmpty);

      session.reportListed(
        const ProjectOpenReport(name: 'repo', title: 'Cloned repo', warnings: <ZanshinWarning>[warning]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(toasts(), isEmpty);
      expect(session.listedReports.value, hasLength(1), reason: 'it waits');

      await tester.pumpWidget(shellHost(home));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(toasts(), <String>['Cloned repo · ${warning.message}']);
      expect(session.listedReports.value, isEmpty);
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    },
  );

  testWidgets('the rail has the Undo Timeline while a project is open, reading the open repository', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final repos = FakeProjectRepos();
    final ProjectSession session = await pumpHome(tester, repos: repos);
    final Finder railUndo = find.bySemanticsIdentifier('rail-undo');
    expect(railUndo, findsNothing);

    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    expect(railUndo, findsOneWidget);
    // Story 10.14: Bookmarks first, then the Undo Timeline (DS chrome.jsx:7-11); Story 10.44: Tags right after
    // Bookmarks.
    expect(tester.widget<FloatingShell>(find.byType(FloatingShell)).railItems.map((item) => item.id), <String>[
      'bookmarks',
      'tags',
      'undo',
    ]);
    expect(find.bySemanticsIdentifier('rail-tags'), findsOneWidget);
    // The op log and the graph's logDefaults.
    final int first = repos.repoAt('/r/zanshin').handleReads;
    final Matcher someReads = greaterThan(0);
    expect(first, someReads, reason: 'its op log was read');

    await tester.runAsync(() => session.open('/r/jj'));
    await tester.pump();
    expect(railUndo, findsOneWidget);
    expect(repos.repoAt('/r/jj').handleReads, someReads, reason: 'the switch reads the new repository');
    final FakeProjectRepo zanshinAfterSwitch = repos.repoAt('/r/zanshin');
    expect(zanshinAfterSwitch.handleReads, first);

    await tester.runAsync(session.closeProject);
    await tester.pump();
    expect(railUndo, findsNothing);
    expect(find.bySemanticsIdentifier('rail-bookmarks'), findsNothing);
    handle.dispose();
  });

  testWidgets('each rail count follows its own list as it loads, the Tags one after the Bookmarks one', (tester) async {
    final bookmarks = FakeBookmarkListSource(<Bookmark>[localRow('main', 'k0'), localRow('topic', 'k1')])
      ..gate = Completer<void>();
    final tags = FakeBookmarkListSource(<Bookmark>[localRow('v1', 'k0'), localRow('v2', 'k1'), localRow('v3', 'k2')])
      ..gate = Completer<void>();
    final ProjectSession session = await pumpHome(
      tester,
      // The lists read once the graph has an operation.
      graphSources: (_) => ScriptedGraphSource(respond: bookmarkLayout),
      refListSources: (_, kind) => switch (kind) {
        RefKind.bookmark => bookmarks,
        RefKind.tag => tags,
      },
    );
    String? count(String id) =>
        tester.widget<FloatingShell>(find.byType(FloatingShell)).railItems.singleWhere((item) => item.id == id).count;
    // The lists read in the real zone the open ran in: let it run, then rebuild.
    Future<void> drain() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
    }

    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    await drain();
    expect((bookmarks.reads, tags.reads), (1, 1), reason: 'both reads started and wait on their gates');
    final String? bookmarksWaiting = count('bookmarks');
    final String? tagsWaiting = count('tags');
    expect(bookmarksWaiting, isNull);
    expect(tagsWaiting, isNull);

    bookmarks.gate!.complete();
    await drain();
    final String? bookmarksLoaded = count('bookmarks');
    final String? tagsStillWaiting = count('tags');
    expect(bookmarksLoaded, '2', reason: "the bookmark list's own load rebuilds the rail");
    expect(tagsStillWaiting, isNull, reason: 'the tags have not loaded yet');

    tags.gate!.complete();
    await drain();
    final String? tagsLoaded = count('tags');
    final String? bookmarksAfterTags = count('bookmarks');
    expect(tagsLoaded, '3', reason: "the tag list's own load rebuilds the rail");
    expect(bookmarksAfterTags, '2');
  });

  testWidgets("a Recent row of the capsule's menu switches the project; the capsule shows the new one", (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final ProjectSession session = await pumpHome(tester);
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.runAsync(() => session.open('/r/jj'));
    await tester.pump();
    final Finder jjCapsule = capsuleName('jj');
    expect(jjCapsule, findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('project-capsule'));
    await tester.pump();
    await tester.pump(ZsMotion.full.durMenu);
    await tester.tap(find.bySemanticsIdentifier('project-menu-recent-1'));
    await tester.pump(ZsMotion.full.durBlink * 2);
    await settle(tester, () => session.current?.path == '/r/zanshin');
    await tester.pump(ZsMotion.full.durExit);
    await tester.pump();

    expect(capsuleName('zanshin'), findsOneWidget);
    expect(jjCapsule, findsNothing);
    handle.dispose();
  });

  final TypeMatcher<ProjectNotARepo> notARepo = isA<ProjectNotARepo>();
  for (final (recent, arrange, reported) in <(String, ValueSetter<FakeProjectRepos>, Matcher)>[
    (
      'whose open fails shows Projects with the failure',
      (repos) => repos.openFailures['/r/zanshin'] = const ZanshinFfiException('jj.jj_lib_error', 'the store is broken'),
      isA<ProjectOpenFailed>().having((f) => f.context, 'context', 'the store is broken'),
    ),
    (
      'whose folder is gone shows Projects with that',
      (repos) => repos.detections['/r/zanshin'] = const RepoDetectResult(kind: RepoKind.pathNotFound),
      notARepo.having((f) => f.kind, 'kind', RepoKind.pathNotFound),
    ),
    // The Projects window answers these three with its convert, init and enclosing offers.
    (
      'that is a Git repository now shows Projects with it',
      (repos) => repos.detections['/r/zanshin'] = const RepoDetectResult(kind: RepoKind.git),
      notARepo.having((f) => f.kind, 'kind', RepoKind.git),
    ),
    (
      'that is a plain folder now shows Projects with it',
      (repos) => repos.detections['/r/zanshin'] = const RepoDetectResult(kind: RepoKind.neither),
      notARepo.having((f) => f.kind, 'kind', RepoKind.neither),
    ),
    (
      'that lies inside a repository now shows Projects with it',
      (repos) => repos.detections['/r/zanshin'] = const RepoDetectResult(
        kind: RepoKind.neither,
        suggestedRoot: '/r',
        suggestedKind: RepoKind.jj,
      ),
      isA<ProjectInsideRepo>().having((f) => f.root, 'root', '/r'),
    ),
  ]) {
    testWidgets(
      'a Recent row $recent; the open project stays',
      (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final actions = _Actions();
        final repos = FakeProjectRepos();
        final ProjectSession session = await pumpHome(
          tester,
          repos: repos,
          wrap: (home) => AppWindowActionsScope(actions: actions, child: home),
        );
        await tester.runAsync(() => session.open('/r/zanshin'));
        await tester.runAsync(() => session.open('/r/jj'));
        await tester.pump();
        arrange(repos);

        await tester.tap(find.bySemanticsIdentifier('project-capsule'));
        await tester.pump();
        await tester.pump(ZsMotion.full.durMenu);
        await tester.tap(find.bySemanticsIdentifier('project-menu-recent-1'));
        await tester.pump(ZsMotion.full.durBlink * 2);
        await settle(tester, () => actions.projects == 1);
        await tester.pump(ZsMotion.full.durExit);
        await tester.pump();

        expect(session.current?.path, '/r/jj');
        final ProjectFailedOpen? failed = session.failedOpens.value.singleOrNull;
        expect(failed?.path, '/r/zanshin');
        expect(failed?.outcome, reported);
        handle.dispose();
      },
    );
  }

  testWidgets("the search menu's Edit Configurations… opens the Configurations window (Story 10.22)", (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final actions = _Actions();
    final ProjectSession session = await pumpHome(
      tester,
      wrap: (home) => AppWindowActionsScope(actions: actions, child: home),
    );
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();

    await tester.tap(find.bySemanticsIdentifier('graph-search-pill'));
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier('graph-search-menu-edit'));
    await tester.pump();

    expect(actions.configurations, 1);
    handle.dispose();
  });

  testWidgets('a Recent row that opens shows no Projects', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final actions = _Actions();
    final ProjectSession session = await pumpHome(
      tester,
      wrap: (home) => AppWindowActionsScope(actions: actions, child: home),
    );
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.runAsync(() => session.open('/r/jj'));
    await tester.pump();

    await tester.tap(find.bySemanticsIdentifier('project-capsule'));
    await tester.pump();
    await tester.pump(ZsMotion.full.durMenu);
    await tester.tap(find.bySemanticsIdentifier('project-menu-recent-1'));
    await tester.pump(ZsMotion.full.durBlink * 2);
    await settle(tester, () => session.current?.path == '/r/zanshin');
    await tester.pump(ZsMotion.full.durExit);
    await tester.pump();

    expect(actions.projects, 0);
    expect(session.failedOpens.value, isEmpty);
    handle.dispose();
  });

  for (final scoped in <bool>[true, false]) {
    testWidgets(
      scoped
          ? "under the coordinator's actions scope All Projects… is enabled and opens Projects"
          : 'without the actions scope All Projects… stays disabled',
      (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final actions = _Actions();
        final ProjectSession session = await pumpHome(
          tester,
          wrap: scoped ? (home) => AppWindowActionsScope(actions: actions, child: home) : null,
        );
        await tester.runAsync(() => session.open('/r/zanshin'));
        await tester.pump();

        await tester.tap(find.bySemanticsIdentifier('project-capsule'));
        await tester.pump();
        await tester.pump(ZsMotion.full.durMenu);
        final Finder allProjects = find.bySemanticsIdentifier('project-menu-all');
        expect(
          tester.getSemantics(allProjects),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: scoped),
        );

        await tester.tap(allProjects, warnIfMissed: false);
        await tester.pump(ZsMotion.full.durBlink * 2);
        await tester.pump(ZsMotion.full.durExit);
        await tester.pump();

        expect(actions.projects, scoped ? 1 : 0);
        handle.dispose();
      },
    );
  }

  testWidgets("under the actions scope the capsule's Project Settings… and Settings… open Settings (Story 11.7)", (
    tester,
  ) async {
    final actions = _Actions();
    final ProjectSession session = await pumpHome(
      tester,
      wrap: (home) => AppWindowActionsScope(actions: actions, child: home),
    );
    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();

    for (final identifier in <String>['project-menu-project-settings', 'project-menu-settings']) {
      await tester.tap(find.bySemanticsIdentifier('project-capsule'));
      await tester.pump();
      await tester.pump(ZsMotion.full.durMenu);
      await tester.tap(find.bySemanticsIdentifier(identifier), warnIfMissed: false);
      await tester.pump(ZsMotion.full.durBlink * 2);
      await tester.pump(ZsMotion.full.durExit);
      await tester.pump();
    }

    expect(actions.settings, <SettingsTarget?>[SettingsTarget.project, null]);
  });

  testWidgets("the window takes the open project's name and returns to Zanshin when it closes", (tester) async {
    final bool windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
    addTearDown(() => isWindowingEnabled = windowingWasEnabled);
    final window = WindowController(
      size: const Size(1440, 900),
      title: 'Zanshin',
      delegate: WindowControllerDelegate(),
    );
    addTearDown(window.destroy);
    final ProjectSession session = await pumpHome(
      tester,
      wrap: (home) => WindowScope(controller: window, child: home),
    );
    expect(window.title, 'Zanshin');

    await tester.runAsync(() => session.open('/r/zanshin'));
    await tester.pump();
    await tester.pump();
    expect(window.title, 'zanshin');

    await tester.runAsync(session.closeProject);
    await tester.pump();
    await tester.pump();
    expect(window.title, 'Zanshin');
  });

  testWidgets('in full screen the drag row ends at 68 and the first island sits at 12, 12', (tester) async {
    await pumpHome(tester, appearance: const ZsAppearance(fullScreen: true));

    expect(tester.getRect(find.byType(WindowDragArea)), const Rect.fromLTWH(0, 0, 1440, 68));
    expect(tester.getTopLeft(find.byType(ShellEmptyIsland).first), const Offset(12, 12));
  });
}
