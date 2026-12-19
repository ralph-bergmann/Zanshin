// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/app/menu/app_menu_model.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLayoutReply, RepoGraphSource;
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_search_focus.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/active_window_tracker.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_window_manager.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/sheet_windows.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../features/graph/graph_harness.dart';
import '../../helpers/fake_projects.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_undo_timeline.dart' show testOperation;
import '../../helpers/fake_windows.dart';
import '../../helpers/recording_shell.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/test_worker.dart';

const _wc = 'wwwwwwwwyyyyyyyy';
const _mid = 'kmnvxoqpzzzzzzzz';
const _base = 'pppppppprrrrrrrr';

/// The AppKit selector of Zanshin › About Zanshin.
const _about = 'orderFrontStandardAboutPanel:';

const _undoKeys = SingleActivator(LogicalKeyboardKey.keyZ, meta: true);
const _redoKeys = SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true);

/// A session that counts its refreshes and records its opens instead of opening.
class _Session extends ProjectSession {
  _Session(ProjectRegistry registry) : super(registry: registry, repos: FakeProjectRepos());
  final opens = <String>[];

  var refreshes = 0;

  /// The open repository the menu sees, when set.
  ProjectRepo? openRepo;

  @override
  ProjectRepo? get repo => openRepo ?? super.repo;

  @override
  void refresh() => refreshes++;

  @override
  Future<ProjectOpenOutcome> open(String path, {String? group, int? index, ValueGetter<bool>? opens}) async {
    this.opens.add(path);
    return const ProjectOpened();
  }
}

class _WindowActions implements AppWindowActions {
  final settings = <SettingsTarget?>[];

  var projects = 0;
  var configurations = 0;
  var pushes = 0;

  @override
  Future<void> openProjects() async => projects++;

  @override
  Future<void> openRevsetConfigs() async => configurations++;

  @override
  Future<void> openPush() async => pushes++;

  @override
  Future<void> openSettings({SettingsTarget? target}) async => settings.add(target);

  @override
  Future<void> openProjectConfigFile(ProjectConfigFile file) async {}
}

/// Each run writes operation `op<n>`, the head following.
class _GraphActions implements GraphActions {
  final ran = <GraphAction>[];
  var head = 'op0';

  /// While set, a run waits for it (the runner stays busy).
  Completer<void>? gate;

  @override
  Future<String> headOpId() async => head;

  @override
  Future<MutationResult> run(GraphAction action) async {
    await gate?.future;
    ran.add(action);
    head = 'op${ran.length}';
    return MutationResult(
      newOpId: head,
      committed: true,
      newChangeIds: const <String>[],
      abandonedChangeIds: const <String>[],
      workingCopyChangeId: null,
      finish: null,
    );
  }

  @override
  Future<AbsorbResult> absorb(String from) async => AbsorbResult(
    mutation: await run(GraphAbsorb(from)),
    rewrittenChangeIds: const <String>[],
    sourceChangeId: from,
    numRebased: 0,
    skippedPaths: const <SkippedPath>[],
  );
}

void main() {
  late bool windowingWasEnabled;
  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
  });
  tearDown(() => isWindowingEnabled = windowingWasEnabled);

  testWidgets('the eight top menus in order with the DS items, and no key equivalent repeats', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    final List<PlatformMenuItem> menus = rig.menus;

    expect(menus.map((m) => m.label), <String>['Zanshin', 'File', 'Edit', 'View', 'Change', 'Go', 'Window', 'Help']);
    expect(_labels(menus, 'Zanshin'), <String>['Settings…']);
    expect(_labels(menus, 'File'), <String>['All Projects…', 'Open Recent', 'Project Settings…', 'Close Window']);
    expect(_labels(menus, 'Edit'), <String>['Undo', 'Redo', 'Cut', 'Copy', 'Paste', 'Select All', 'Find']);
    expect(_labels(menus, 'View'), <String>[
      'Free',
      'Compact',
      'Detailed Cards',
      'Group Stacks',
      'Edit Configurations…',
      'Show Minimap',
      'Reload',
      'Zoom In',
      'Zoom Out',
      'Actual Size',
    ]);
    expect(_labels(menus, 'Change'), <String>[
      'New Change',
      'Describe…',
      'Edit',
      'Squash into Parent',
      'Absorb into Ancestors',
      'Revert',
      'Abandon',
      'Fetch',
      'Push…',
    ]);
    expect(_labels(menus, 'Go'), <String>['Selection', 'Working Copy (@)', 'Parent', 'Child']);
    expect(_labels(menus, 'Window'), <String>['Projects']);
    expect(_labels(menus, 'Help'), <String>['Zanshin Help', 'jj Documentation ↗']);
    expect(
      _all(menus).whereType<PlatformProvidedMenuItem>().map((item) => item.type),
      <PlatformProvidedMenuItemType>[
        .about,
        .servicesSubmenu,
        .hide,
        .hideOtherApplications,
        .showAllApplications,
        .quit,
        .toggleFullScreen,
        .minimizeWindow,
        .zoomWindow,
        .arrangeWindowsInFront,
      ],
    );

    String describe(SingleActivator a) => '${a.control}${a.alt}${a.shift}${a.meta}${a.trigger.keyId}';
    final shortcuts = <String>[
      for (final item in _all(menus))
        if (item.shortcut case final SingleActivator shortcut) describe(shortcut),
    ];
    // The system items' own: ⌘H, ⌥⌘H, ⌘Q, ⌘M, ⌃⌘F.
    final provided = <String>[
      describe(const SingleActivator(LogicalKeyboardKey.keyH, meta: true)),
      describe(const SingleActivator(LogicalKeyboardKey.keyH, meta: true, alt: true)),
      describe(const SingleActivator(LogicalKeyboardKey.keyQ, meta: true)),
      describe(const SingleActivator(LogicalKeyboardKey.keyM, meta: true)),
      describe(const SingleActivator(LogicalKeyboardKey.keyF, meta: true, control: true)),
    ];
    // ⌘− and ⌘0 (Story 11.20); Zoom In's ⌘+ is a character activator, below.
    expect(shortcuts, hasLength(21));
    expect(<String>{...shortcuts, ...provided}, hasLength(shortcuts.length + provided.length));
  });

  testWidgets('View › Zoom In ⌘+, Zoom Out ⌘−, Actual Size ⌘0 step appearance.zoom, each grey at its end', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    expect(rig.item('Zoom In').shortcut, const CharacterActivator('+', meta: true));
    expect(rig.item('Zoom Out').shortcut, const SingleActivator(LogicalKeyboardKey.minus, meta: true));
    expect(rig.item('Actual Size').shortcut, const SingleActivator(LogicalKeyboardKey.digit0, meta: true));
    Future<void> select(String label) async {
      rig.select(label);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    int zoom() => rig.store.value.appearance.zoom;

    // At 100: Actual Size is grey.
    final bool actualSizeAt100 = rig.enabled('Actual Size');
    expect(actualSizeAt100, isFalse);
    final bool zoomInAt100 = rig.enabled('Zoom In');
    expect(zoomInAt100, isTrue);
    final bool zoomOutAt100 = rig.enabled('Zoom Out');
    expect(zoomOutAt100, isTrue);
    await select('Zoom In');
    final int zoomAfterOneIn = zoom();
    expect(zoomAfterOneIn, 110);
    final bool actualSizeAt110 = rig.enabled('Actual Size');
    expect(actualSizeAt110, isTrue);
    await select('Zoom In');
    await select('Zoom In');
    final int zoomAfterThreeIns = zoom();
    expect(zoomAfterThreeIns, 150);
    final bool zoomInAt150 = rig.enabled('Zoom In');
    expect(zoomInAt150, isFalse, reason: 'grey at 150');
    final bool zoomOutAt150 = rig.enabled('Zoom Out');
    expect(zoomOutAt150, isTrue);
    final bool actualSizeAt150 = rig.enabled('Actual Size');
    expect(actualSizeAt150, isTrue);
    await select('Actual Size');
    final int zoomAfterActualSize = zoom();
    expect(zoomAfterActualSize, 100);
    await select('Zoom Out');
    final int zoomAfterOut = zoom();
    expect(zoomAfterOut, 90);
    final bool zoomOutAt90 = rig.enabled('Zoom Out');
    expect(zoomOutAt90, isFalse, reason: 'grey at 90');
  });

  testWidgets(
    'Settings… ⌘, opens Settings on the tab shown last; Project Settings… on Project once a project is open',
    (
      tester,
    ) async {
      final rig = _Rig();
      await rig.setUp(tester);
      final PlatformMenuItem settings = rig.item('Settings…');
      expect(settings.shortcut, const SingleActivator(LogicalKeyboardKey.comma, meta: true));

      rig.select('Settings…');
      await tester.pump();
      final List<SettingsTarget?> openedBySettings = rig.actions.settings;
      expect(openedBySettings, <SettingsTarget?>[null]);
      final bool projectSettingsWithoutProject = rig.enabled('Project Settings…');
      expect(projectSettingsWithoutProject, isFalse);

      rig.session.openRepo = await tester.runAsync(() => FakeProjectRepos().open('/r/zanshin'));
      final bool projectSettingsWithProject = rig.enabled('Project Settings…');
      expect(projectSettingsWithProject, isTrue);
      rig.select('Project Settings…');
      await tester.pump();
      final List<SettingsTarget?> openedByProjectSettings = rig.actions.settings;
      expect(openedByProjectSettings, <SettingsTarget?>[null, SettingsTarget.project]);
    },
  );

  testWidgets("Change › Fetch runs the bound sync's fetch and Push… (⇧⌘P) opens its sheet, again only asks for its "
      'window; nothing pushes', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    final remotes = FakeRemoteSync();
    final toasts = ShellToasts();
    late final SyncModel sync;
    await rig.bindGraph(
      tester,
      sync: (model) => sync = SyncModel(
        sync: remotes,
        graph: model,
        toasts: toasts,
        pollSetting: () => RemotePollSetting.off,
      ),
    );
    await tester.runAsync(sync.reloadRemotes);
    await tester.pump();
    final bool fetchBound = rig.enabled('Fetch');
    expect(fetchBound, isTrue);
    expect(rig.item('Fetch').shortcut, isNull);
    expect(rig.enabled('Push…'), isTrue);

    rig.select('Push…');
    await tester.pump();
    final PushSheetModel? sheet = sync.pushSheet;
    expect(sheet, isNotNull);
    expect(sync.pushRequests, 1);
    final bool fetchWhileSheetOpen = rig.enabled('Fetch');
    expect(fetchWhileSheetOpen, isTrue, reason: "the Push window's Push waits for a fetch");
    final bool pushWhileSheetOpen = rig.enabled('Push…');
    expect(pushWhileSheetOpen, isTrue, reason: 'Push… brings the window forward');
    rig.select('Push…');
    await tester.pump();
    expect(sync.pushSheet, same(sheet), reason: 'the open sheet stays');
    expect(sync.pushRequests, 2, reason: 'a new request: the project window brings the Push window forward');
    sync.pushSheetClosed();
    rig.select('Fetch');
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(remotes.log, contains('fetch'));
    expect(remotes.pushes, isEmpty);

    rig.unbindGraph();
    sync.dispose();
    toasts.dispose();
  });

  testWidgets('Story 10.51: View › Reload (⌘R) with a bound sync runs its reload: the project read, one layout, a '
      'toast; a second ⌘R while it runs starts nothing', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    final remotes = FakeRemoteSync();
    final toasts = ShellToasts();
    final read = Completer<bool>();
    var reads = 0;
    late final SyncModel sync;
    await rig.bindGraph(
      tester,
      sync: (model) => sync = SyncModel(
        sync: remotes,
        graph: model,
        toasts: toasts,
        pollSetting: () => RemotePollSetting.off,
        refresh: () {
          reads++;
          return read.future;
        },
      ),
    );
    await tester.runAsync(sync.reloadRemotes);
    await tester.pump();
    final int requests = rig.source!.requests.length;
    expect(rig.item('Reload').shortcut, const SingleActivator(LogicalKeyboardKey.keyR, meta: true));

    rig.select('Reload');
    await tester.pump();
    expect(sync.reloading, isTrue);
    rig.select('Reload');
    await tester.pump();
    expect((reads, rig.source!.requests.length), (1, requests + 1), reason: 'one run at a time');
    expect(rig.session.refreshes, 0, reason: "the sync's refresh replaces the session refresh");
    read.complete(true);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(sync.reloading, isFalse);
    expect(toasts.current, isNotNull);

    rig.unbindGraph();
    sync.dispose();
    toasts.dispose();
  });

  testWidgets('items without a handler story are grey; graph items are grey while no graph is bound', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    for (final label in <String>[
      // No project open:
      'Project Settings…',
      'Describe…',
      'Fetch',
      'Push…',
      'Zanshin Help',
      // No graph bound:
      'Undo', 'Redo', 'Find', 'Free', 'Compact', 'Detailed Cards', 'Group Stacks', 'Show Minimap', 'Reload',
      'New Change', 'Edit', 'Squash into Parent', 'Absorb into Ancestors', 'Revert', 'Abandon',
      'Selection', 'Working Copy (@)', 'Parent', 'Child',
      // No key window yet; no recent project.
      'Close Window', 'Open Recent',
    ]) {
      expect(rig.enabled(label), isFalse, reason: label);
    }
    expect(rig.item('Open Recent'), isNot(isA<PlatformMenu>()));

    rig
      ..select('All Projects…')
      ..select('Projects');
    expect(rig.actions.projects, 2);
    // Story 10.22: View › Edit Configurations… (⌥⌘L) opens the jj log Configurations window, with or without a graph.
    final PlatformMenuItem configurations = rig.item('Edit Configurations…');
    expect(configurations.shortcut, const SingleActivator(LogicalKeyboardKey.keyL, meta: true, alt: true));
    rig.select('Edit Configurations…');
    await tester.pump();
    expect(rig.actions.configurations, 1);
    rig.select('jj Documentation ↗');
    await tester.pump();
    expect(rig.urls, <Uri>[Uri.parse('https://docs.jj-vcs.dev/v0.48.0/')]);
  });

  testWidgets("Close Window runs the key window's red-button path: the project window's handler, Projects closes", (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    rig
      ..focus(mainWindowKey)
      ..select('Close Window');
    // The close handler runs from a timer (AppWindows._closeRequested).
    await tester.pump(Duration.zero);
    expect(rig.closes, <String>[mainWindowKey]);
    expect(rig.windows.isOpen(mainWindowKey), isTrue);

    rig
      ..focus(projectsWindowKey)
      ..select('Close Window');
    await tester.pump();
    expect(rig.windows.isOpen(projectsWindowKey), isFalse);
  });

  testWidgets('no selection: the Change items read @ and act on its full id; Edit and Revert are grey', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);

    expect(rig.enabled('Edit'), isFalse);
    expect(rig.enabled('Revert'), isFalse);
    expect(rig.enabled('Squash @ into Parent'), isTrue);
    expect(rig.enabled('Selection'), isFalse);
    expect(rig.enabled('Parent'), isFalse);
    rig.select('Abandon @');
    await tester.pump();
    expect(rig.graphActions!.ran.single.command, 'jj abandon $_wc');
    rig.unbindGraph();
  });

  testWidgets('a divergent @ (its card keyed by its commit id): Change › New Change runs `jj new @`', (tester) async {
    const commit = '0123456789abcdef0123456789abcdef01234567';
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(
      tester,
      respond: (_) => handLayout(
        <(String, int, int)>[(commit, 2, 0), (_mid, 1, 0), (_base, 0, 0)],
        edges: <(int, int)>[(0, 1), (1, 2)],
        workingCopy: 0,
        changeIds: const <String>[_wc, _mid, _base],
        flags: const <int>[RecordedGraphLayout.flagDivergent, 0, 0],
        offsets: const <int?>[0, null, null],
      ),
    );
    rig.select('New Change');
    await tester.pump();
    expect(rig.graphActions!.ran.single, isA<GraphNew>().having((a) => a.parents, 'parents', <String>['@']));
    rig.unbindGraph();
  });

  testWidgets(
    'a divergent selection: the Change items and Undo name its change id with /n, the verb gets its commit id; after a '
    'describe Undo names the /n that moved',
    (
      tester,
    ) async {
      const commit = '0123456789abcdef0123456789abcdef01234567';
      const described = 'fedcba9876543210fedcba9876543210fedcba98';
      final rig = _Rig();
      await rig.setUp(tester);
      // A describe rewrites the commit: its card has a new key, and the newest commit of a change is /0.
      bool rewritten() => rig.graphActions?.ran.any((action) => action is GraphDescribe) ?? false;
      await rig.bindGraph(
        tester,
        respond: (_) => handLayout(
          <(String, int, int)>[(_wc, 1, 0), (rewritten() ? described : commit, 0, 0)],
          edges: <(int, int)>[(0, 1)],
          workingCopy: 0,
          changeIds: const <String>[_wc, _mid],
          flags: const <int>[0, RecordedGraphLayout.flagDivergent],
          offsets: <int?>[null, if (rewritten()) 0 else 1],
          operationId: rig.graphActions?.head ?? 'op0',
        ),
      );
      rig.model!.select(commit);
      expect(rig.enabled('Abandon kmnvxoqp/1'), isTrue);
      rig.select('Edit kmnvxoqp/1');
      await tester.runAsync(rig.model!.reloaded);
      await tester.pump();
      expect(rig.graphActions!.ran.single.command, 'jj edit $commit');
      expect(rig.enabled('Undo Edit kmnvxoqp/1'), isTrue);

      rig.source!.commits = const <FoundChange>[
        FoundChange(
          commitId: described,
          sinceCommitId: commit,
          changeId: _mid,
          commitPrefixLen: 1,
          changePrefixLen: 2,
          changeOffset: 0,
        ),
      ];
      await tester.runAsync(() => rig.model!.run(const GraphDescribe(commit, 'x')));
      await tester.runAsync(rig.model!.reloaded);
      await tester.pump();
      expect(rig.model!.layout?.indexOfKey(commit), isNull);
      expect(rig.enabled('Undo Describe kmnvxoqp/0'), isTrue);
      rig.unbindGraph();
    },
  );

  testWidgets('Squash into Parent goes through the bound squash callback (the inspector) when there is one', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    final squashed = <String>[];
    await rig.bindGraph(tester, squash: squashed.add);
    rig.model!.select(_mid);
    rig.select('Squash kmnvxoqp into Parent');
    await tester.pump();
    expect(squashed, <String>[_mid]);
    expect(rig.graphActions!.ran, isEmpty);
    rig.unbindGraph();
  });

  testWidgets('a selection: the Change items name its id, Go › Selection, Parent and Child are enabled', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.model!.select(_mid);

    expect(rig.enabled('Selection'), isTrue);
    rig.select('Edit kmnvxoqp');
    await tester.pump();
    rig.select('Revert kmnvxoqp');
    await tester.pump();
    rig.select('Squash kmnvxoqp into Parent');
    await tester.pump();
    // Story 10.36: enabled like Squash; it runs through the absorb port.
    expect(rig.enabled('Absorb kmnvxoqp into Ancestors'), isTrue);
    rig.select('Absorb kmnvxoqp into Ancestors');
    await tester.pump();
    rig.select('New Change');
    await tester.pump();
    expect(rig.graphActions!.ran.map((a) => a.command), <String>[
      'jj edit $_mid',
      'jj revert -r $_mid -B @',
      'jj squash -r $_mid',
      'jj absorb --from $_mid',
      'jj new $_mid',
    ]);

    final GraphViewModel model = rig.model!;
    rig.select('Parent');
    expect(model.selected, _base);
    rig.select('Child');
    expect(model.selected, _mid);
    rig.unbindGraph();
  });

  testWidgets('with Projects key the Change, Go and graph View items are grey; with the project window key they act', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    final remotes = FakeRemoteSync();
    final toasts = ShellToasts();
    late final SyncModel sync;
    final squashed = <String>[];
    await rig.bindGraph(
      tester,
      // The squash sheet the app binds: Squash takes it, not the plain verb, so its own gate is tested too.
      squash: squashed.add,
      sync: (model) => sync = SyncModel(
        sync: remotes,
        graph: model,
        toasts: toasts,
        pollSetting: () => RemotePollSetting.off,
      ),
    );
    await tester.runAsync(sync.reloadRemotes);
    await tester.pump();
    rig.model!.select(_mid);
    const graphItems = <String>[
      'New Change', 'Edit kmnvxoqp', 'Squash kmnvxoqp into Parent', 'Absorb kmnvxoqp into Ancestors',
      'Revert kmnvxoqp', 'Abandon kmnvxoqp', 'Fetch', 'Push…', //
      'Selection', 'Working Copy (@)', 'Parent', 'Child', //
      'Free', 'Compact', 'Detailed Cards', 'Group Stacks', 'Show Minimap',
    ];

    rig.focus(projectsWindowKey);
    await tester.pump();
    for (final label in graphItems) {
      expect(rig.enabled(label), isFalse, reason: '$label while Projects is key');
    }
    expect(rig.item('Abandon kmnvxoqp').shortcut, const SingleActivator(LogicalKeyboardKey.backspace, meta: true));
    for (final label in <String>['Reload', 'Edit Configurations…', 'Zoom In', 'All Projects…']) {
      expect(rig.enabled(label), isTrue, reason: '$label is no graph item');
    }

    rig.focus(mainWindowKey);
    await tester.pump();
    for (final label in graphItems) {
      expect(rig.enabled(label), isTrue, reason: '$label while the project window is key');
    }
    expect(rig.graphActions!.ran, isEmpty, reason: 'nothing acted on the graph');
    expect(squashed, isEmpty);

    rig.unbindGraph();
    sync.dispose();
    toasts.dispose();
  });

  testWidgets('Go › Selection and Working Copy request the scroll and leave the selection', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.model!.select(_mid);

    (String?, String?) revealAndSelection() => (rig.model!.reveal?.key, rig.model!.selected);
    rig.select('Selection');
    final (String?, String?) afterSelection = revealAndSelection();
    expect(afterSelection, (_mid, _mid));
    rig.select('Working Copy (@)');
    final (String?, String?) afterWorkingCopy = revealAndSelection();
    expect(afterWorkingCopy, (_wc, _mid));
    rig.unbindGraph();
  });

  test('Undo and Redo name an absorb "Absorb ‹target›" (Story 10.36)', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    expect(AppMenuModel.actionName(s, model, const GraphAbsorb('abc')), 'Absorb abc');
    expect(AppMenuModel.actionName(s, model, const GraphUndo(GraphAbsorb('abc'))), 'Absorb abc');
  });

  test('Undo and Redo name Track / Untrack by the remote bookmark (Story 10.14)', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    expect(AppMenuModel.actionName(s, model, const GraphBookmarkTrack('main', 'origin')), 'Track main@origin');
    expect(
      AppMenuModel.actionName(s, model, const GraphUndo(GraphBookmarkUntrack('main', 'origin'))),
      'Untrack main@origin',
    );
  });

  test('Undo and Redo name forget and the tag verbs (Story 10.44)', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    String name(GraphAction action) => AppMenuModel.actionName(s, model, action);
    expect(name(const GraphBookmarkForget('feat')), 'Forget Bookmark feat');
    expect(name(const GraphTagDelete(<String>['v1', 'v2'])), 'Delete Tag v1, v2');
    expect(name(const GraphTagTrack('v1', 'origin')), 'Track Tag v1@origin');
    expect(name(const GraphUndo(GraphTagUntrack('v1', 'origin'))), 'Untrack Tag v1@origin');
  });

  testWidgets('the Edit menu names a new tag as created and a moved one as moved', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    for (final (bool allowMove, String verb) in const <(bool, String)>[(false, 'Create'), (true, 'Move')]) {
      await tester.runAsync(
        () => rig.model!.run(GraphTagSet(const <String>['v1.5.0'], revision: _mid, allowMove: allowMove)),
      );
      await tester.pump();
      expect(rig.enabled('Undo $verb Tag v1.5.0'), isTrue);
      await tester.runAsync(rig.model!.undoLast);
      await tester.pump();
      expect(rig.enabled('Redo $verb Tag v1.5.0'), isTrue);
    }
    rig.unbindGraph();
  });

  test('Undo and Redo name a remote bookmark or tag that jj quotes without quotes', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    for (final (String name, String shown) in const <(String, String)>[
      ('foo--bar', 'foo--bar@origin'),
      ('main', 'main@origin'),
    ]) {
      for (final (GraphAction action, String label) in <(GraphAction, String)>[
        (GraphBookmarkTrack(name, 'origin'), 'Track $shown'),
        (GraphBookmarkUntrack(name, 'origin'), 'Untrack $shown'),
        (GraphTagTrack(name, 'origin'), 'Track Tag $shown'),
        (GraphTagUntrack(name, 'origin'), 'Untrack Tag $shown'),
      ]) {
        expect(AppMenuModel.actionName(s, model, GraphUndo(action)), label);
        expect(AppMenuModel.actionName(s, model, GraphRedo(action)), label);
      }
    }
  });

  test('Undo and Redo name the files an ignore stopped tracking, which is all they take back', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    String name(List<String> untrack) => AppMenuModel.actionName(
      s,
      model,
      GraphIgnore(path: 'a', place: IgnorePlace.project, rule: 'a', untrack: untrack),
    );
    expect(name(const <String>['a']), 'Stop Tracking 1 File');
    expect(name(const <String>['a', 'b']), 'Stop Tracking 2 Files');
  });

  test('Undo and Redo name the bookmark create, delete, move and rename verbs', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    String name(GraphAction action) => AppMenuModel.actionName(s, model, action);
    expect(name(const GraphBookmarkCreate(<String>['a', 'b'])), 'Create Bookmark a, b');
    expect(name(const GraphBookmarkDelete(<String>['a'])), 'Delete Bookmark a');
    expect(name(const GraphUndo(GraphBookmarkMove(<String>['a']))), 'Move Bookmark a');
    expect(name(const GraphBookmarkRename('old', 'new')), 'Rename Bookmark old');
  });

  test('Undo and Redo name the drop verbs (Story 10.10)', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    String name(GraphAction action) => AppMenuModel.actionName(s, model, action);
    const s1 = <String>['kmnvxoqpzzzz'];
    const t1 = <String>['vruxwmqvzzzz'];
    expect(name(const GraphRebase(source: s1, onto: t1)), 'Move kmnvxoqp onto vruxwmqv');
    expect(name(const GraphRebase(revisions: s1, insertAfter: t1)), 'Insert kmnvxoqp after vruxwmqv');
    expect(name(const GraphUndo(GraphRebase(revisions: s1, insertBefore: t1))), 'Insert kmnvxoqp before vruxwmqv');
    expect(name(const GraphDuplicate(revisions: s1, onto: t1)), 'Duplicate kmnvxoqp onto vruxwmqv');
    expect(
      name(const GraphNew(parents: <String>['vruxwmqvzzzz', 'kmnvxoqpzzzz'])),
      'New Merge Change of kmnvxoqp and vruxwmqv',
    );
  });

  test('Undo and Redo name Commit / Split by the change (Story 10.25)', () {
    final model = GraphViewModel();
    addTearDown(model.dispose);
    final AppLocalizations s = platformStrings();
    expect(
      AppMenuModel.actionName(s, model, const GraphCommit('kmnvxoqpzzzz', message: <String>['Fix'])),
      'Commit kmnvxoqp',
    );
    expect(
      AppMenuModel.actionName(s, model, const GraphSplit('kmnvxoqpzzzz', message: <String>[''], paths: <String>['a'])),
      'Split kmnvxoqp',
    );
    expect(
      AppMenuModel.actionName(s, model, const GraphRedo(GraphCommit('kmnvxoqpzzzz', message: <String>['']))),
      'Commit kmnvxoqp',
    );
    // Story 10.53: the composer's Discard.
    expect(
      AppMenuModel.actionName(
        s,
        model,
        const GraphRestore(
          'kmnvxoqpzzzz',
          what: GraphDiffWhat(files: 1, hunks: 1, whole: true),
          paths: <String>['a'],
        ),
      ),
      'Discard in kmnvxoqp',
    );
  });

  testWidgets('Undo names the own operation and runs undoLast; after a foreign operation it is grey', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    final bool undoBeforeAnyOperation = rig.enabled('Undo');
    expect(undoBeforeAnyOperation, isFalse, reason: 'no own operation yet');
    rig.model!.select(_mid);
    rig.select('Abandon kmnvxoqp');
    await tester.pump();

    expect(rig.enabled('Undo Abandon kmnvxoqp'), isTrue);
    rig.select('Undo Abandon kmnvxoqp');
    await tester.pump();
    expect(rig.graphActions!.ran.last, isA<GraphUndo>());
    expect(rig.enabled('Redo Abandon kmnvxoqp'), isTrue);

    rig.graphActions!.head = 'foreign';
    rig.source!.emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pump();
    expect(rig.enabled('Redo'), isFalse);
    final bool undoAfterForeignOperation = rig.enabled('Undo');
    expect(undoAfterForeignOperation, isFalse);
    rig.unbindGraph();
  });

  testWidgets('Redo, and Undo after a Redo, name a commit the graph does not show by its change id and /n', (
    tester,
  ) async {
    const commit = '0123456789abcdef0123456789abcdef01234567';
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.source!.commits = const <FoundChange>[
      FoundChange(commitId: commit, changeId: _mid, commitPrefixLen: 1, changePrefixLen: 2, changeOffset: 1),
    ];
    await tester.runAsync(() => rig.model!.run(const GraphAbandon(<String>[commit])));
    await tester.runAsync(rig.model!.undoLast);
    await tester.pump();
    expect(rig.enabled('Redo Abandon kmnvxoqp/1'), isTrue);
    await tester.runAsync(rig.model!.redoLast);
    await tester.pump();
    expect(rig.enabled('Undo Abandon kmnvxoqp/1'), isTrue);
    rig.unbindGraph();
  });

  testWidgets("the Undo Timeline's verbs name themselves: Redo ‹command› after an undo, Undo Restore to ‹id›", (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    unawaited(
      rig.model!.undoOperation('op0', const GraphLoggedOperation('op0', 'new empty commit', args: 'jj new main')),
    );
    await tester.pump();
    expect(rig.enabled('Redo jj new main'), isTrue);
    unawaited(rig.model!.restoreOperation(testOperation(0, now: DateTime(2026))));
    await tester.pump();
    expect(rig.enabled('Undo Restore to 1a2b3c4d5e6f'), isTrue);
    rig.unbindGraph();
  });

  testWidgets('while an action runs the Change and Undo items are grey', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.select('Abandon @');
    await tester.pump();
    expect(rig.enabled('Undo Abandon @'), isTrue);

    final Completer<void> gate = rig.graphActions!.gate = Completer<void>();
    rig.select('New Change');
    await tester.pump();
    // A busy graph is not offered at all, so the items lose their target too.
    for (final label in <String>['New Change', 'Abandon', 'Squash into Parent', 'Undo', 'Working Copy (@)']) {
      expect(rig.enabled(label), isFalse, reason: label);
    }
    gate.complete();
    await tester.pump();
    expect(rig.enabled('New Change'), isTrue);
    rig.unbindGraph();
  });

  for (final (String owner, DialogWindowSpec spec) in <(String, DialogWindowSpec)>[
    (projectsWindowKey, projectsWindowSpec),
    (settingsWindowKey, settingsWindowSpec),
    (revsetConfigsWindowKey, revsetConfigsWindowSpec),
  ]) {
    testWidgets('a dialog over the window $owner greys every item that would reach a window behind it', (tester) async {
      final rig = _Rig();
      await rig.setUp(
        tester,
        projects: <ProjectEntry>[ProjectEntry(path: '/p/other', name: 'other', lastOpened: DateTime.utc(2026, 10))],
      );
      await rig.bindGraph(tester);
      rig.session.openRepo = await tester.runAsync(() => FakeProjectRepos().open('/r/zanshin'));
      rig.projectsSearch.register(() {});
      final asks = ValueNotifier<bool>(false);
      // Projects anew, so that its dialog too gets a window of its own.
      rig.windows.close(projectsWindowKey);
      await rig.windows.openOrActivate(
        key: owner,
        title: owner,
        builder: (_) => ZsSheetWindowScope(
          windows: SheetWindows(
            rig.windows,
            root: (key, child) => Directionality(textDirection: TextDirection.ltr, child: child),
          ),
          child: _content(asks),
        ),
        dialog: spec,
      );
      addTearDown(() {
        rig.windows.controllerOf('confirm-1')?.destroy();
        rig.windows.controllerOf(owner)?.destroy();
      });
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await tester.pump(Duration.zero);
        }
      }

      await settle();
      const items = <String>[
        'Settings…',
        'All Projects…',
        'Open Recent',
        'Project Settings…',
        'Close Window',
        'Find',
        'Edit Configurations…',
        'Reload',
        'Projects',
      ];
      List<String> on() => items.where((label) => rig.item(label) is PlatformMenu || rig.enabled(label)).toList();
      rig.focus(owner);
      expect(on(), items);

      asks.value = true;
      await settle();
      rig.focus('confirm-1');
      expect(on(), isEmpty);

      asks.value = false;
      await settle();
      rig.focus(owner);
      expect(on(), items);
      rig.unbindGraph();
    });
  }

  testWidgets('a dialog in the project window greys the project items, whichever window is key', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(
      tester,
      projects: <ProjectEntry>[ProjectEntry(path: '/p/other', name: 'other', lastOpened: DateTime.utc(2026, 10))],
    );
    await rig.bindGraph(tester);
    rig.focus(mainWindowKey);
    final PlatformMenuItem openRecentWithoutSheet = rig.item('Open Recent');
    expect(openRecentWithoutSheet, isA<PlatformMenu>());
    expect(rig.enabled('Find'), isTrue);

    rig.mainSheet.value = true;
    await tester.pump();
    for (final label in <String>[
      'Close Window',
      'Open Recent',
      'Reload',
      'Find',
      'Undo',
      'Redo',
      'Free',
      'Group Stacks',
      'New Change',
      'Squash into Parent',
      'Abandon',
      'Working Copy (@)',
    ]) {
      expect(rig.enabled(label), isFalse, reason: label);
    }
    final PlatformMenuItem openRecentUnderSheet = rig.item('Open Recent');
    expect(openRecentUnderSheet, isNot(isA<PlatformMenu>()));

    rig.focus(projectsWindowKey);
    final bool closeWindowSheetElsewhere = rig.enabled('Close Window');
    expect(closeWindowSheetElsewhere, isFalse, reason: 'the dialog is answered first, also with Projects key');
    rig.mainSheet.value = false;
    await tester.pump();
    final bool closeWindowAfterSheet = rig.enabled('Close Window');
    expect(closeWindowAfterSheet, isTrue);
    rig.unbindGraph();
  });

  testWidgets('View › Reload refreshes the session once and reloads the bound graph; Find focuses the graph search', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(
      tester,
      projects: <ProjectEntry>[ProjectEntry(path: '/p/other', name: 'other', lastOpened: DateTime.utc(2026, 10))],
    );
    await rig.bindGraph(tester);
    final int requests = rig.source!.requests.length;

    rig.select('Reload');
    await tester.pump();
    expect(rig.session.refreshes, 1);
    expect(rig.source!.requests, hasLength(requests + 1));

    rig.select('Find');
    expect(rig.searches, 1);

    (rig.item('Open Recent') as PlatformMenu).menus.single.onSelected!();
    await tester.pump();
    expect(rig.session.opens, <String>['/p/other']);

    rig
      ..select('Free')
      ..select('Detailed Cards');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(rig.store.value.graph.detailedCards, isNot(const GraphSettings().detailedCards));
    rig.unbindGraph();
  });

  testWidgets("Find while Projects is key runs the Projects content's registered search focus; grey under its sheet", (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    var projectsFinds = 0;
    void focus() => projectsFinds++;
    rig.projectsSearch.register(focus);
    rig
      ..focus(projectsWindowKey)
      ..select('Find');
    expect(projectsFinds, 1);

    rig.projectsSheet.value = true;
    await tester.pump();
    final bool findUnderSheet = rig.enabled('Find');
    expect(findUnderSheet, isFalse, reason: 'a sheet shows in Projects');
    rig.projectsSheet.value = false;
    await tester.pump();

    // No Projects content registered: the graph search, as from any other window.
    rig.projectsSearch.unregister(focus);
    final bool findWithoutSearch = rig.enabled('Find');
    expect(findWithoutSearch, isFalse, reason: 'no graph bound either');
    await rig.bindGraph(tester);
    rig.select('Find');
    expect((projectsFinds, rig.searches), (1, 1));
    expect(
      (rig.windows.controllerOf(mainWindowKey)! as WindowController).isActivated,
      isTrue,
      reason: 'the graph search activates the project window',
    );
    rig.unbindGraph();
  });

  testWidgets('a menu made over an already published graph listens to it at once', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    final menu = AppMenuModel(
      rig.tracker,
      rig.session,
      rig.store,
      rig.graph,
      rig.projectsSearch,
      rig.windows,
      rig.actions,
      rig.openUrl,
    );
    addTearDown(menu.dispose);
    var notified = 0;
    menu.addListener(() => notified++);
    await tester.pump();
    notified = 0;

    rig.model!.select(_mid);
    await tester.pump();
    expect(notified, 1, reason: "the bound graph's model notified");
    rig.unbindGraph();
  });

  testWidgets('the ActiveGraph outlives a disposed menu: dispose only stops listening', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    AppMenuModel(
      rig.tracker,
      rig.session,
      rig.store,
      rig.graph,
      rig.projectsSearch,
      rig.windows,
      rig.actions,
      rig.openUrl,
    ).dispose();

    await rig.bindGraph(tester);
    expect(rig.enabled('New Change'), isTrue, reason: "the graph still publishes to the rig's menu");
    rig.unbindGraph();
  });

  testWidgets('a focused text field comes first: plain Undo acts on the text, the text items enable', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.select('Abandon @');
    await tester.pump();
    expect(rig.enabled('Undo Abandon @'), isTrue);
    for (final label in <String>['Cut', 'Copy', 'Paste', 'Select All']) {
      expect(rig.enabled(label), isFalse, reason: '$label without a text field');
    }

    rig.field.requestFocus();
    await tester.pump();
    expect(rig.item('Undo').onSelected, isNotNull, reason: 'plain "Undo" for the text field');
    final bool selectAllInField = rig.enabled('Select All');
    expect(selectAllInField, isTrue);
    final bool copyInField = rig.enabled('Copy');
    expect(copyInField, isTrue);
    final int ran = rig.graphActions!.ran.length;
    rig.select('Undo');
    await tester.pump();
    expect(rig.graphActions!.ran, hasLength(ran), reason: 'no GraphUndo');

    rig.field.unfocus();
    await tester.pump();
    final bool selectAllAfterField = rig.enabled('Select All');
    expect(selectAllAfterField, isFalse);
    final bool copyAfterField = rig.enabled('Copy');
    expect(copyAfterField, isFalse);
    rig.unbindGraph();
  });

  testWidgets('Undo and Redo act only while the project window is key; with another window or none key they are grey '
      'and plain', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester, menuBar: true);
    const others = <String, DialogWindowSpec>{
      projectsWindowKey: projectsWindowSpec,
      settingsWindowKey: settingsWindowSpec,
      pushWindowKey: pushWindowSpec,
      revsetConfigsWindowKey: revsetConfigsWindowSpec,
      'confirm-1': confirmWindowSpec,
    };
    for (final MapEntry<String, DialogWindowSpec>(:key, value: spec) in others.entries) {
      // Projects is open already.
      if (!rig.windows.isOpen(key)) {
        await rig.windows.openOrActivate(key: key, title: key, builder: (_) => const SizedBox(), dialog: spec);
        addTearDown(() => rig.windows.controllerOf(key)?.destroy());
      }
    }
    // The model tells its listeners after a microtask, so the menu bar rebuilds on the next frame.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump();
    }

    Future<void> expectOff(String reason) async {
      await settle();
      final int ran = rig.graphActions!.ran.length;
      rig
        ..press(_undoKeys)
        ..press(_redoKeys);
      await settle();
      expect(rig.graphActions!.ran, hasLength(ran), reason: 'no operation: $reason');
      expect(rig.undoRedo, _plainAndGrey, reason: reason);
    }

    Future<void> expectOffOutsideTheProject(_UndoRedo inProject) async {
      for (final String key in others.keys) {
        rig.focus(key);
        await expectOff('$key is key');
        rig.focus(mainWindowKey);
        await settle();
        expect(rig.undoRedo, inProject, reason: 'the project window is key again after $key');
      }
      rig.resignKey();
      await expectOff('no window is key');
      rig.focus(mainWindowKey);
      await settle();
      expect(rig.undoRedo, inProject, reason: 'the project window is key again');
    }

    await rig.bindGraph(tester, focusMain: false);
    await rig.model!.run(const GraphAbandon(<String>[_mid]));
    expect(rig.model!.undoable, isNotNull);
    await expectOff('no focus event yet');

    rig.focus(mainWindowKey);
    await settle();
    const _UndoRedo undoable = (undo: 'Undo Abandon kmnvxoqp', undoOn: true, redo: 'Redo', redoOn: false);
    expect(rig.undoRedo, undoable);
    await expectOffOutsideTheProject(undoable);

    rig.press(_undoKeys);
    await settle();
    expect(rig.graphActions!.ran.last, isA<GraphUndo>());
    const _UndoRedo redoable = (undo: 'Undo', undoOn: false, redo: 'Redo Abandon kmnvxoqp', redoOn: true);
    expect(rig.undoRedo, redoable);
    await expectOffOutsideTheProject(redoable);

    rig.press(_redoKeys);
    await settle();
    expect(rig.graphActions!.ran.last, isA<GraphRedo>());
    rig.unbindGraph();
  });

  testWidgets('a real repository: ⌘Z and ⇧⌘Z with Projects key leave the op log as it is; with the project window key '
      'they undo and redo', (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    final (ZanshinWorker worker, Directory dir, ProjectRepo repo) = (await tester.runAsync(() async {
      final ZanshinWorker worker = await startTestWorker();
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_menu_undo_');
      final String path = dir.resolveSymbolicLinksSync();
      await (await worker.initRepo(path, backend: 0)).close();
      return (worker, dir, await WorkerProjectRepos(worker).open(path));
    }))!;
    final RepoHandle handle = repo.handle;
    // first ← @: the operation to take back is on first, not on jj's default, @.
    final String first = (await tester.runAsync(() async {
      final String first = (await handle.status()).workingCopyChangeId!;
      await handle.describe(changeId: first, description: 'first');
      await handle.newChange(<String>[first]);
      return first;
    }))!;
    final GraphViewModel model = rig.model = GraphViewModel();
    final GraphPreferences preferences = rig.preferences = GraphPreferences(rig.store);
    await tester.runAsync(
      () async => preferences.init(model, RepoGraphSource(repo), actions: RepoGraphActions(repo)),
    );
    rig.menu.graph.value = GraphMenuBinding(model: model, preferences: preferences);
    await _settle(tester, () => model.layout != null);

    Future<List<String>> opLog() async =>
        (await tester.runAsync(() async => <String>[for (final operation in await handle.opLog()) operation.id]))!;
    Future<String> description() async =>
        (await tester.runAsync(() => handle.show(revset: first)))!.single.change.description.trim();
    // Presses [shortcut] with the window [key] key and waits for the action it may have started.
    Future<void> press(SingleActivator shortcut, {required String key}) async {
      rig
        ..focus(key)
        ..press(shortcut);
      await _settle(tester, () => model.actionsEnabled);
    }

    await tester.runAsync(() => model.run(GraphDescribe(first, 'described again')));
    await _settle(tester, () => model.undoable != null && model.actionsEnabled);
    final List<String> described = await opLog();
    await press(_undoKeys, key: projectsWindowKey);
    await press(_redoKeys, key: projectsWindowKey);
    final List<String> afterKeysInProjects = await opLog();
    expect(afterKeysInProjects, described, reason: 'nothing to undo from Projects');

    await press(_undoKeys, key: mainWindowKey);
    final List<String> undone = await opLog();
    final String undoneDescription = await description();
    expect(undone.skip(1), described, reason: '⌘Z wrote one operation');
    expect(undoneDescription, 'first');

    await press(_undoKeys, key: projectsWindowKey);
    await press(_redoKeys, key: projectsWindowKey);
    final List<String> afterKeysOnUndone = await opLog();
    expect(afterKeysOnUndone, undone, reason: 'nothing to redo from Projects');

    await press(_redoKeys, key: mainWindowKey);
    final List<String> redone = await opLog();
    final String redoneDescription = await description();
    expect(redone.skip(1), undone, reason: '⇧⌘Z wrote one operation');
    expect(redoneDescription, 'described again');

    rig.unbindGraph();
    await tester.runAsync(() async {
      await repo.close();
      await worker.close();
      dir.deleteSync(recursive: true);
    });
  });

  testWidgets('a text field in Projects, Projects key: ⌘Z and ⇧⌘Z undo and redo the typed text, not the operation', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.select('Abandon @');
    await tester.pump();
    expect(rig.enabled('Undo Abandon @'), isTrue);
    final int ran = rig.graphActions!.ran.length;

    rig.focus(projectsWindowKey);
    rig.projectsField.requestFocus();
    // The field takes a text into its undo history after half a second.
    const history = Duration(milliseconds: 500);
    await tester.pump();
    await tester.pump(history);
    tester.testTextInput.enterText('abc typed');
    await tester.pump(history);
    expect(rig.projectsText.text, 'abc typed');

    rig.press(_undoKeys);
    await tester.pump();
    final String undone = rig.projectsText.text;
    expect(undone, 'abc');
    rig.press(_redoKeys);
    await tester.pump();
    final String redone = rig.projectsText.text;
    expect(redone, 'abc typed');
    expect(rig.graphActions!.ran, hasLength(ran), reason: 'no operation');

    await rig.windows.openOrActivate(
      key: settingsWindowKey,
      title: settingsWindowKey,
      builder: (_) => const SizedBox(),
      dialog: settingsWindowSpec,
    );
    addTearDown(() => rig.windows.controllerOf(settingsWindowKey)?.destroy());
    await tester.pump();
    for (final (String reason, VoidCallback leave) in <(String, VoidCallback)>[
      ('Settings is key', () => rig.focus(settingsWindowKey)),
      ('no window is key', rig.resignKey),
    ]) {
      leave();
      await tester.pump();
      expect(rig.undoRedo, _plainAndGrey, reason: reason);
      // The text is read after each shortcut: ⇧⌘Z would hide what ⌘Z did.
      for (final shortcut in <SingleActivator>[_undoKeys, _redoKeys]) {
        rig.press(shortcut);
        await tester.pump();
        expect(rig.projectsText.text, 'abc typed', reason: reason);
      }
      expect(rig.graphActions!.ran, hasLength(ran), reason: 'no operation: $reason');

      rig.focus(projectsWindowKey);
      await tester.pump();
      expect(rig.projectsField.hasPrimaryFocus, isTrue, reason: 'Projects is key again after: $reason');
      rig.press(_undoKeys);
      await tester.pump();
      expect(rig.projectsText.text, 'abc', reason: 'Projects is key again after: $reason');
      rig.press(_redoKeys);
      await tester.pump();
      expect(rig.projectsText.text, 'abc typed', reason: 'Projects is key again after: $reason');
    }
    expect(rig.graphActions!.ran, hasLength(ran), reason: 'no operation');

    rig.projectsField.unfocus();
    await tester.pump(history);
    rig.unbindGraph();
  });

  testWidgets("AppMenuBar hands the platform the model's menus and rebuilds when the key window changes", (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester, menuBar: true);
    await tester.pump();
    List<PlatformMenuItem> last() => rig.delegate!.sets.last;
    PlatformMenuItem close() =>
        _all(last()).firstWhere((item) => item.label == 'Close Window' && item is! PlatformMenuItemGroup);

    int setCount() => rig.delegate!.sets.length;

    expect(last().map((m) => m.label), <String>['Zanshin', 'File', 'Edit', 'View', 'Change', 'Go', 'Window', 'Help']);
    final PlatformMenuItem closeWithoutKeyWindow = close();
    expect(closeWithoutKeyWindow.onSelected, isNull);

    final int sets = setCount();
    rig.focus(mainWindowKey);
    // The model tells its listeners after a microtask, so the rebuild lands on the next frame.
    await tester.pump();
    await tester.pump();
    final int setsAfterFocus = setCount();
    expect(setsAfterFocus, greaterThan(sets));
    final PlatformMenuItem closeInMainWindow = close();
    expect(closeInMainWindow.onSelected, isNotNull);
  });

  test('windowItemsEnabled follows the key window (Story 11.17)', () {
    Map<String, bool> e({required bool minimize, required bool zoom, required bool fullScreen}) => <String, bool>{
      'performMiniaturize:': minimize,
      'performZoom:': zoom,
      'toggleFullScreen:': fullScreen,
    };
    final Map<String, bool> allGrey = e(minimize: false, zoom: false, fullScreen: false);
    final Map<String, bool> zoomOnly = e(minimize: false, zoom: true, fullScreen: false);
    expect(AppMenuModel.windowItemsEnabled(null), allGrey);
    expect(AppMenuModel.windowItemsEnabled(mainWindowKey), e(minimize: true, zoom: true, fullScreen: true));
    expect(AppMenuModel.windowItemsEnabled(projectsWindowKey), zoomOnly);
    expect(AppMenuModel.windowItemsEnabled(settingsWindowKey), allGrey);
    expect(
      AppMenuModel.windowItemsEnabled(revsetConfigsWindowKey),
      zoomOnly,
    );
    // Story 11.31: the Push window floats like Configurations; it neither minimises nor goes full screen.
    expect(AppMenuModel.windowItemsEnabled(pushWindowKey), zoomOnly);
    // A confirmation's window has no title-bar buttons and a fixed size.
    expect(AppMenuModel.windowItemsEnabled('confirm-1'), allGrey);
    expect(AppMenuModel.windowItemsEnabled('confirm-12'), allGrey);

    // Story 11.28: in full screen Minimize and Zoom are grey; the full-screen item keeps its rule.
    expect(
      AppMenuModel.windowItemsEnabled(mainWindowKey, fullScreen: true),
      e(minimize: false, zoom: false, fullScreen: true),
    );
    expect(AppMenuModel.windowItemsEnabled(null, fullScreen: true), allGrey);
    expect(
      AppMenuModel.windowItemsEnabled(settingsWindowKey, fullScreen: true),
      allGrey,
    );
  });

  testWidgets("nativeState titles and greys the window items after the key window's full screen (Story 11.28)", (
    tester,
  ) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await tester.pump();
    // The key window's revset-configs entry comes from a window the rig opens on demand.
    await rig.windows.openOrActivate(
      key: revsetConfigsWindowKey,
      title: 'Configurations',
      builder: (_) => const SizedBox(),
      dialog: revsetConfigsWindowSpec,
    );
    addTearDown(() => rig.windows.controllerOf(revsetConfigsWindowKey)?.destroy());
    await tester.pump();
    Map<String, Object> state() => rig.menu.nativeState(platformStrings());
    void expectState({required String title, required bool minimize, required bool zoom, required bool full}) {
      final Map<String, Object> current = state();
      expect(current['titles'], <String, String>{'toggleFullScreen:': title});
      expect(current['enabled'], <String, bool>{
        'performMiniaturize:': minimize,
        'performZoom:': zoom,
        'toggleFullScreen:': full,
        _about: true,
      });
    }

    expectState(title: 'Enter Full Screen', minimize: false, zoom: false, full: false);

    rig.focus(mainWindowKey);
    expectState(title: 'Enter Full Screen', minimize: true, zoom: true, full: true);

    rig.fullScreen(mainWindowKey, on: true);
    await tester.pump();
    expectState(title: 'Exit Full Screen', minimize: false, zoom: false, full: true);

    // A dialog key over the full-screen project window: the dialog's own rules and title.
    rig.focus(revsetConfigsWindowKey);
    expectState(title: 'Enter Full Screen', minimize: false, zoom: true, full: false);

    rig.focus(mainWindowKey);
    expectState(title: 'Exit Full Screen', minimize: false, zoom: false, full: true);

    rig.fullScreen(mainWindowKey, on: false);
    await tester.pump();
    expectState(title: 'Enter Full Screen', minimize: true, zoom: true, full: true);

    // A key view without a live window (a closed full-screen window's id stays in the set): no key window.
    const gone = 999;
    rig.shell.chromeChanges.add((viewId: gone, chrome: const WindowChrome(fullScreen: true)));
    await tester.pump();
    rig.tracker.didChangeViewFocus(
      const ViewFocusEvent(viewId: gone, state: ViewFocusState.focused, direction: ViewFocusDirection.undefined),
    );
    expectState(title: 'Enter Full Screen', minimize: false, zoom: false, full: false);
  });

  testWidgets("nativeState checks the View toggles after the bound graph's preferences", (tester) async {
    final rig = _Rig();
    await rig.setUp(tester);
    await rig.bindGraph(tester);
    rig.preferences!
      ..setDetailedCards(true)
      ..setGroupStacks(false);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    Map<String, bool> checked() => <String, bool>{
      for (final entry in rig.menu.nativeState(platformStrings())['checked']! as List<Map<String, Object>>)
        if (entry['menu'] == 'View') entry['item']! as String: entry['checked']! as bool,
    };
    final Map<String, bool> checkedAtStart = checked();
    expect(checkedAtStart, <String, bool>{'Detailed Cards': true, 'Group Stacks': false, 'Show Minimap': true});

    // Story 10.16: View › Show Minimap flips the stored preference, and its check follows.
    rig.select('Show Minimap');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(rig.store.value.graph.showMinimap, isFalse);
    final Map<String, bool> checkedAfterMinimap = checked();
    expect(checkedAfterMinimap, <String, bool>{'Detailed Cards': true, 'Group Stacks': false, 'Show Minimap': false});

    rig.unbindGraph();
    final Map<String, bool> checkedUnbound = checked();
    expect(checkedUnbound, <String, bool>{'Detailed Cards': false, 'Group Stacks': false, 'Show Minimap': false});
  });

  testWidgets('a dialog over the project window or Projects greys About Zanshin until it is gone', (tester) async {
    final rig = _Rig();
    final List<Map<Object?, Object?>> applied = _recordApplied(tester, rig);
    await rig.setUp(tester, menuBar: true);
    await tester.pump();
    bool? about() => (applied.last['enabled']! as Map<Object?, Object?>)[_about] as bool?;
    expect(about(), isTrue, reason: 'on without a dialog, also with no key window');

    for (final (String key, ValueNotifier<bool> sheet) in <(String, ValueNotifier<bool>)>[
      (mainWindowKey, rig.mainSheet),
      (projectsWindowKey, rig.projectsSheet),
    ]) {
      rig.focus(key);
      sheet.value = true;
      await tester.pump();
      await tester.pump();
      expect(about(), isFalse, reason: 'a dialog over $key');
      final int lastApply = rig.events.lastIndexOf('apply');
      expect(lastApply, greaterThan(rig.events.lastIndexOf('setMenus')), reason: 'setMenus turns the item on again');

      sheet.value = false;
      await tester.pump();
      await tester.pump();
      expect(about(), isTrue, reason: 'no dialog over $key any more');
    }
  });

  testWidgets('AppMenuBar applies the native state after each build, following the key window', (tester) async {
    final rig = _Rig();
    final List<Map<Object?, Object?>> applied = _recordApplied(tester, rig);
    await rig.setUp(tester, menuBar: true);
    await tester.pump();
    // The window items; About follows the dialogs, not the key window.
    Map<Object?, Object?> enabled() =>
        Map<Object?, Object?>.of(applied.last['enabled']! as Map<Object?, Object?>)..remove(_about);
    bool? detailedCards() =>
        <Object?, Object?>{
              for (final entry in (applied.last['checked']! as List<Object?>).cast<Map<Object?, Object?>>())
                entry['item']: entry['checked'],
            }['Detailed Cards']
            as bool?;
    int setCount() => rig.delegate!.sets.length;
    final Map<Object?, Object?> enabledWithoutKeyWindow = enabled();
    expect(enabledWithoutKeyWindow.values, everyElement(isFalse), reason: 'no key window yet');

    rig.focus(mainWindowKey);
    await tester.pump();
    await tester.pump();
    final Map<Object?, Object?> enabledInMain = enabled();
    expect(enabledInMain, <String, bool>{'performMiniaturize:': true, 'performZoom:': true, 'toggleFullScreen:': true});

    rig.focus(projectsWindowKey);
    await tester.pump();
    await tester.pump();
    final Map<Object?, Object?> enabledInProjects = enabled();
    expect(
      enabledInProjects,
      <String, bool>{'performMiniaturize:': false, 'performZoom:': true, 'toggleFullScreen:': false},
    );
    final int applyInProjects = rig.events.lastIndexOf('apply');
    final int setMenusInProjects = rig.events.lastIndexOf('setMenus');
    expect(applyInProjects, greaterThan(setMenusInProjects), reason: 'after setMenus');

    await rig.bindGraph(tester);
    for (final on in <bool>[true, false]) {
      rig.preferences!.setDetailedCards(on);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump();
      expect(detailedCards(), on);
    }

    // Story 11.28: the full-screen item's title and the greyed items follow the key window's full screen, and every
    // apply after a new setMenus carries them again.
    Object? titles() => applied.last['titles'];
    final Object? titlesBeforeFullScreen = titles();
    expect(titlesBeforeFullScreen, <String, String>{'toggleFullScreen:': 'Enter Full Screen'});
    rig
      ..focus(mainWindowKey)
      ..fullScreen(mainWindowKey, on: true);
    await tester.pump();
    await tester.pump();
    final Object? titlesInFullScreen = titles();
    expect(titlesInFullScreen, <String, String>{'toggleFullScreen:': 'Exit Full Screen'});
    final Map<Object?, Object?> enabledInFullScreen = enabled();
    expect(
      enabledInFullScreen,
      <String, bool>{'performMiniaturize:': false, 'performZoom:': false, 'toggleFullScreen:': true},
    );

    final int sets = setCount();
    rig.preferences!.setShowMinimap(!rig.preferences!.showMinimap);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump();
    final int setsAfterToggle = setCount();
    expect(setsAfterToggle, greaterThan(sets), reason: 'the toggle rebuilt the menus');
    final int applyAfterToggle = rig.events.lastIndexOf('apply');
    final int setMenusAfterToggle = rig.events.lastIndexOf('setMenus');
    expect(applyAfterToggle, greaterThan(setMenusAfterToggle), reason: 'after setMenus');
    final Object? titlesAfterToggle = titles();
    expect(titlesAfterToggle, <String, String>{'toggleFullScreen:': 'Exit Full Screen'});

    // Reports that leave the full-screen set as it is rebuild nothing.
    final int unchanged = setCount();
    rig
      ..fullScreen(mainWindowKey, on: true)
      ..fullScreen(projectsWindowKey, on: false);
    await tester.pump();
    await tester.pump();
    final int setsAfterSameReports = setCount();
    expect(setsAfterSameReports, unchanged);

    rig.fullScreen(mainWindowKey, on: false);
    await tester.pump();
    await tester.pump();
    final Object? titlesAfterFullScreen = titles();
    expect(titlesAfterFullScreen, <String, String>{'toggleFullScreen:': 'Enter Full Screen'});
    final Map<Object?, Object?> enabledAfterFullScreen = enabled();
    expect(
      enabledAfterFullScreen,
      <String, bool>{'performMiniaturize:': true, 'performZoom:': true, 'toggleFullScreen:': true},
    );
    rig.unbindGraph();
  });
}

/// What `apply` gets on [menuStateChannel] from now on, each call also in the events of [rig].
List<Map<Object?, Object?>> _recordApplied(WidgetTester tester, _Rig rig) {
  final applied = <Map<Object?, Object?>>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(menuStateChannel, (call) async {
    if (call.method == 'apply') {
      applied.add(call.arguments as Map<Object?, Object?>);
      rig.events.add('apply');
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(menuStateChannel, null));
  return applied;
}

/// Records what [PlatformMenuBar] hands the platform, instead of the channel.
class _MenuDelegate extends PlatformMenuDelegate {
  _MenuDelegate(this.events);

  final sets = <List<PlatformMenuItem>>[];

  /// The rig's shared log of what reaches the platform, in order.
  final List<String> events;

  @override
  void setMenus(List<PlatformMenuItem> topLevelMenus) {
    sets.add(topLevelMenus);
    events.add('setMenus');
  }

  @override
  void clearMenus() {}

  @override
  bool debugLockDelegate(BuildContext context) => true;

  @override
  bool debugUnlockDelegate(BuildContext context) => true;
}

/// A window's stand-in content: a sheet while [sheet] says so, and a text field when [field] is given.
Widget _content(ValueNotifier<bool> sheet, {FocusNode? field, TextEditingController? text}) => Directionality(
  textDirection: TextDirection.ltr,
  child: ValueListenableBuilder<bool>(
    valueListenable: sheet,
    builder: (context, show, _) =>
        // The test window's view is unbounded; the sheet fills its parent.
        SizedBox(
          width: 400,
          height: 300,
          child: Stack(
            children: <Widget>[
              if (field != null)
                EditableText(
                  controller: text!,
                  focusNode: field,
                  style: const TextStyle(),
                  cursorColor: const Color(0xFF000000),
                  backgroundCursorColor: const Color(0xFF000000),
                ),
              if (show) ZsSheet(semanticLabel: 'Sheet', onCancel: () {}, child: const SizedBox()),
            ],
          ),
        ),
  ),
);

/// Every item of [items], menus and groups included, depth first.
Iterable<PlatformMenuItem> _all(List<PlatformMenuItem> items) sync* {
  for (final item in items) {
    yield item;
    if (item is PlatformMenu) {
      yield* _all(item.menus);
    } else if (item is PlatformMenuItemGroup) {
      yield* _all(item.members);
    }
  }
}

/// Lets real worker replies and pumps alternate until [done].
Future<void> _settle(WidgetTester tester, ValueGetter<bool> done) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 15)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  expect(done(), isTrue);
  await tester.pump();
}

/// The titles of Edit › Undo and Redo, and whether each is on.
typedef _UndoRedo = ({String undo, bool undoOn, String redo, bool redoOn});

const _UndoRedo _plainAndGrey = (undo: 'Undo', undoOn: false, redo: 'Redo', redoOn: false);

/// Builds the sync model over [graph].
typedef _SyncOf = SyncModel Function(GraphViewModel graph);

class _Rig {
  late final SettingsStore store;
  late final _Session session;
  late final AppWindows windows;
  late final ActiveWindowTracker tracker;
  late final AppMenuModel menu;
  final graph = ActiveGraph();
  final shell = RecordingShell();
  final projectsSearch = ProjectsSearchFocus();
  final factory = FakeWindowFactory();
  final actions = _WindowActions();
  final mainSheet = ValueNotifier<bool>(false);
  final projectsSheet = ValueNotifier<bool>(false);
  final closes = <String>[];
  final urls = <Uri>[];

  /// The text field in the project window.
  final field = FocusNode(debugLabel: 'field');
  final text = TextEditingController(text: 'abc');

  /// The text field in the Projects window.
  final projectsField = FocusNode(debugLabel: 'projectsField');
  final projectsText = TextEditingController(text: 'abc');

  /// `setMenus` and `apply` in the order they reach the platform.
  final events = <String>[];
  GraphViewModel? model;
  GraphPreferences? preferences;
  ScriptedGraphSource? source;
  _GraphActions? graphActions;
  var searches = 0;

  /// The menu bar's delegate, when [setUp] mounts the [AppMenuBar].
  _MenuDelegate? delegate;

  List<PlatformMenuItem> get menus => menu.menus(platformStrings());

  /// Edit › Undo and Redo as the platform has them.
  _UndoRedo get undoRedo {
    final PlatformMenuItem undo = shown(_undoKeys);
    final PlatformMenuItem redo = shown(_redoKeys);
    return (undo: undo.label, undoOn: undo.onSelected != null, redo: redo.label, redoOn: redo.onSelected != null);
  }

  TestPlatformDispatcher get _dispatcher => TestWidgetsFlutterBinding.instance.platformDispatcher;

  /// The browser opener: records the URLs.
  Future<void> openUrl(Uri url) async => urls.add(url);

  Future<void> setUp(
    WidgetTester tester, {
    List<ProjectEntry> projects = const <ProjectEntry>[],
    bool menuBar = false,
  }) async {
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('app_menu_model_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    store = (await tester.runAsync(() async {
      final SettingsStore store = await SettingsStore.load(File('${dir.path}/settings.json'));
      await store.update((s) => s.copyWith(projects: ProjectsSettings(projects: projects)));
      return store;
    }))!;
    addTearDown(() => settleSettingsWrites(tester, store));
    session = _Session(ProjectRegistry(store));
    addTearDown(session.dispose);
    windows = AppWindows(createController: factory.call, exitProcess: () async {});
    tracker = ActiveWindowTracker();
    ZanshinShellPlatform.instance = shell;
    addTearDown(shell.close);
    menu = AppMenuModel(tracker, session, store, graph, projectsSearch, windows, actions, openUrl);
    addTearDown(_disposeAll);
    final WindowEntry main = await windows.create(
      key: mainWindowKey,
      title: 'Zanshin',
      builder: (_) => _content(mainSheet, field: field, text: text),
    );
    Widget root = AppWindowManager(windows: windows, initialWindows: <WindowEntry>[main]);
    if (menuBar) {
      final PlatformMenuDelegate original = WidgetsBinding.instance.platformMenuDelegate;
      WidgetsBinding.instance.platformMenuDelegate = delegate = _MenuDelegate(events);
      addTearDown(() => WidgetsBinding.instance.platformMenuDelegate = original);
      final menuBarModel = ValueNotifier<AppMenuModel?>(menu);
      addTearDown(menuBarModel.dispose);
      root = AppMenuBar(model: menuBarModel, child: root);
    }
    await tester.pumpWidget(root, wrapWithView: false);
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: projectsWindowTitle,
      builder: (_) => _content(projectsSheet, field: projectsField, text: projectsText),
      dialog: projectsWindowSpec,
    );
    await tester.pump();
    windows.setCloseHandler(mainWindowKey, () async => closes.add(mainWindowKey));
  }

  /// Reports the window [key] in or out of full screen, as the shell's chrome stream does.
  void fullScreen(String key, {required bool on}) =>
      shell.chromeChanges.add((viewId: windows.viewIdOf(key)!, chrome: WindowChrome(fullScreen: on)));

  /// Makes the window [key] the key window, as the engine reports it: the old key window's view loses the focus first.
  void focus(String key) {
    final int view = windows.viewIdOf(key)!;
    if (_dispatcher.currentlyFocusedViewIdTestValue == view) {
      return;
    }
    resignKey();
    _dispatcher.notifyViewFocusChanged(
      ViewFocusEvent(viewId: view, state: ViewFocusState.focused, direction: ViewFocusDirection.undefined),
    );
  }

  /// The key window, if any, stops being key and no other window of Zanshin takes over.
  void resignKey() => _dispatcher.resetFocusedViewTestValues();

  /// Binds a graph of `_wc` (@) over `_mid` over `_base`; without [focusMain] no window becomes key.
  Future<void> bindGraph(
    WidgetTester tester, {
    ValueChanged<String>? squash,
    _SyncOf? sync,
    GraphLayoutReply? respond,
    bool focusMain = true,
  }) async {
    final ScriptedGraphSource source = this.source = ScriptedGraphSource(
      respond: respond ?? (_) => keysLayout(<String>[_wc, _mid, _base], at: _wc),
    );
    final GraphViewModel model = this.model = GraphViewModel();
    final GraphPreferences preferences = (this.preferences = GraphPreferences(store))
      ..init(model, source, actions: graphActions = _GraphActions());
    menu.graph.value = GraphMenuBinding(
      model: model,
      preferences: preferences,
      focusSearch: () => searches++,
      squash: squash,
      sync: sync?.call(model),
    );
    // The graph's items act only while the project window is key, as when the user works in it.
    if (focusMain) {
      focus(mainWindowKey);
    }
    await tester.pump();
  }

  /// Disposes the graph (its minute tick is a timer).
  void unbindGraph() {
    menu.graph.value = null;
    model?.dispose();
    preferences?.dispose();
  }

  /// The item [label] below the top menus (so "Edit" is Change › Edit, not the Edit menu).
  PlatformMenuItem item(String label) => _all(
    menus.expand((menu) => (menu as PlatformMenu).menus).toList(),
  ).firstWhere((item) => item.label == label && item is! PlatformMenuItemGroup);

  bool enabled(String label) => item(label).onSelected != null;

  void select(String label) => item(label).onSelected!();

  /// The item with [shortcut] as the platform has it: in the menus [AppMenuBar] handed over last, else the model's.
  PlatformMenuItem shown(SingleActivator shortcut) =>
      _all(delegate?.sets.last ?? menus).firstWhere((item) => item.shortcut == shortcut);

  /// Presses [shortcut] as AppKit does: a grey item takes it and does nothing.
  void press(SingleActivator shortcut) => shown(shortcut).onSelected?.call();

  /// Disposes what [setUp] made and destroys the windows it opened.
  void _disposeAll() {
    resignKey();
    menu.dispose();
    graph.dispose();
    tracker.dispose();
    field.dispose();
    text.dispose();
    projectsField.dispose();
    projectsText.dispose();
    for (final key in <String>[mainWindowKey, projectsWindowKey]) {
      windows.controllerOf(key)?.destroy();
    }
  }
}

/// The plain items' labels of the top menu [menu], in order.
List<String> _labels(List<PlatformMenuItem> menus, String menu) => <String>[
  for (final PlatformMenuItem item in _all(
    (menus.firstWhere((m) => (m as PlatformMenu).label == menu) as PlatformMenu).menus,
  ))
    if (item is! PlatformMenuItemGroup && item is! PlatformProvidedMenuItem) item.label,
];
