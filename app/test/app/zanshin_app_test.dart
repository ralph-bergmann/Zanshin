// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zanshin/src/features/graph/active_graph.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/revset_configs/revset_configs_window.dart';
import 'package:zanshin/src/features/home/home_page.dart';
import 'package:zanshin/src/features/home/project_graph_host.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/settings/settings_window.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_empty_island.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_window.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/zanshin_window_root.dart';
import 'package:zanshin/src/links.dart';
import 'package:zanshin_core/zanshin_core.dart' show PushRef;
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_shell/zanshin_shell.dart' show WindowDragArea;
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../helpers/fake_remote_sync.dart';
import '../helpers/icon_registry.dart';
import '../helpers/recording_shell.dart';
import '../helpers/test_component.dart';

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late RecordingShell shell;
  // The menu model follows full screen through the shell; a test that answers the shell installs its own.
  setUp(() {
    final fresh = RecordingShell();
    ZanshinShellPlatform.instance = fresh;
    addTearDown(fresh.close);
  });

  /// Pumps the app over persisted [settingsJson] in a 1440 × 900 window, answers the shell with [theme] (or leaves it
  /// pending when null) and the window's chrome watch with [chrome], and returns a context below the app root (the
  /// home page's floating shell). The project window's content is the DI graph's ([TestComponent.appFactory]). File IO
  /// runs outside the fake-async zone; the shell is made inside it, so its answers arrive on the fake clock's
  /// microtasks.
  Future<BuildContext> pumpApp(
    WidgetTester tester,
    String settingsJson,
    ShellTheme? theme, {
    WindowChrome chrome = const WindowChrome(),
  }) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    shell = RecordingShell()..chrome = chrome;
    ZanshinShellPlatform.instance = shell;
    addTearDown(shell.close);
    final TestComponent component = await testComponent(tester, settingsJson: settingsJson);
    addTearDown(component.tracker.dispose);
    await tester.pumpWidget(component.appFactory.create());
    if (theme == null) {
      // The shell has not answered yet: the first frame.
      await tester.pump();
    } else {
      shell.theme.complete(theme);
      await tester.pumpAndSettle();
    }
    return tester.element(find.byType(FloatingShell));
  }

  /// A test component whose tracker and menu are disposed after the test.
  Future<TestComponent> component(WidgetTester tester, {AppWindows? windows}) async {
    final TestComponent component = await testComponent(tester, windows: windows);
    addTearDown(component.tracker.dispose);
    addTearDown(component.application.menu.dispose);
    return component;
  }

  testWidgets("the graph builds the project window's content: HomePage under the window:main root, over the one "
      'session, store and graph', (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    shell = RecordingShell();
    ZanshinShellPlatform.instance = shell;
    addTearDown(shell.close);
    final TestComponent graph = await component(tester);

    await tester.pumpWidget(graph.coordinator.buildProject());
    shell.theme.complete(_shell());
    await tester.pumpAndSettle();

    final ProjectSession session = graph.session;
    final Finder homePage = find.byType(HomePage);
    final Matcher sameSession = same(session);
    final HomePage home = tester.widget<HomePage>(homePage);
    expect(home.projects, sameSession);
    expect(graph.session, sameSession, reason: 'a singleton');
    final ProjectGraphHost host = tester.widget<ProjectGraphHost>(find.byType(ProjectGraphHost));
    expect(host.activeGraph, same(graph.activeGraph));
    expect(
      host.activeGraph,
      same(graph.application.menu.graph),
      reason: 'the menu bar reads the graph the page publishes',
    );
    expect(find.byKey(const ValueKey<String>('window:main')), findsOneWidget, reason: "the project window's root key");
    expect(
      find.descendant(of: find.byKey(const ValueKey<String>('window:main')), matching: homePage),
      findsOneWidget,
    );
  });

  testWidgets('the graph builds Projects under the window:projects root, onOpened handed through', (tester) async {
    final TestComponent graph = await component(tester);
    void onOpened(ProjectOpened outcome) {}

    final Widget root = graph.coordinator.buildProjects(onOpened);

    expect(root, isA<ZanshinWindowRoot>().having((root) => root.windowKey, 'windowKey', projectsWindowKey));
    final Widget host = (root as ZanshinWindowRoot).child;
    expect(host, isA<LeaveSheetHost>().having((host) => host.window, 'window', projectsWindowKey));
    final Widget content = (host as LeaveSheetHost).child;
    expect(content, isA<ProjectsWindow>());
    expect((content as ProjectsWindow).onOpened, same(onOpened));
    expect(content.work, same(host.model), reason: 'the Projects window reports its work to the sheet over it');
    expect(content.session, same(graph.session));
    expect(content.registry, same(graph.registry));
    expect(content.environment, same(graph.environment));
    final next =
        ((graph.coordinator.buildProjects(onOpened) as ZanshinWindowRoot).child as LeaveSheetHost).child
            as ProjectsWindow;
    expect(next.searchFocus, same(content.searchFocus), reason: "one ProjectsSearchFocus: the menu bar's Find");
    expect(content.searchFocus, same(graph.searchFocus));
  });

  testWidgets('the graph builds jj log Configurations under its root over the settings, the graph and the opener', (
    tester,
  ) async {
    final windows = AppWindows(exitProcess: () async {});
    final TestComponent graph = await component(tester, windows: windows);

    final Widget root = graph.coordinator.buildRevsetConfigs();

    expect(root, isA<ZanshinWindowRoot>().having((root) => root.windowKey, 'windowKey', revsetConfigsWindowKey));
    final Widget content = (root as ZanshinWindowRoot).child;
    expect(content, isA<RevsetConfigsWindow>());
    expect((content as RevsetConfigsWindow).settings, same(graph.settings));
    expect(content.graph, same(graph.activeGraph));
    expect(content.windows, same(windows));
    expect(content.windowKey, revsetConfigsWindowKey);
    expect(content.openUrl, same(openInBrowser), reason: 'the Revset reference opens in the browser');
  });

  testWidgets('the graph builds the Push window under its root over the graph and the windows', (tester) async {
    final windows = AppWindows(exitProcess: () async {});
    final TestComponent graph = await component(tester, windows: windows);

    final Widget root = graph.coordinator.buildPush();

    expect(root, isA<ZanshinWindowRoot>().having((root) => root.windowKey, 'windowKey', pushWindowKey));
    expect((root as ZanshinWindowRoot).sizeToContent, isNull, reason: 'the content never sizes the window');
    final Widget content = root.child;
    expect(content, isA<PushWindow>());
    expect((content as PushWindow).graph, same(graph.activeGraph));
    expect(content.windows, same(windows));
    expect(content.windowKey, pushWindowKey);
  });

  testWidgets('the Push window fills its root at every size, Push has the focus and ↩ pushes', (tester) async {
    tester.view
      ..physicalSize = pushWindowSpec.size!
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    shell = RecordingShell();
    ZanshinShellPlatform.instance = shell;
    addTearDown(shell.close);
    final TestComponent graph = await component(tester);
    final sync = FakeRemoteSync()
      ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
        'origin': <PushRef>[pushRef('main')],
      });
    final model = GraphViewModel();
    final toasts = ShellToasts();
    final preferences = GraphPreferences(graph.settings);
    final syncModel = SyncModel(
      sync: sync,
      graph: model,
      toasts: toasts,
      pollSetting: () => RemotePollSetting.off,
    );
    addTearDown(() {
      graph.activeGraph.value = null;
      syncModel.dispose();
      preferences.dispose();
      toasts.dispose();
      model.dispose();
    });
    await tester.pump();
    syncModel.openPush();
    graph.activeGraph.value = GraphMenuBinding(model: model, preferences: preferences, sync: syncModel);

    await tester.pumpWidget(graph.coordinator.buildPush());
    shell.theme.complete(_shell());
    await tester.pumpAndSettle();

    for (final size in <Size>[pushWindowSpec.size!, const Size(560, 360), const Size(900, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(PushSheet)), Offset.zero & size);
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'Push');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sync.pushes, hasLength(1));
  });

  testWidgets('the graph builds Settings under its content-sized root over the session and the graph', (tester) async {
    final windows = AppWindows(exitProcess: () async {});
    final TestComponent graph = await component(tester, windows: windows);

    final Widget root = graph.coordinator.buildSettings();

    expect(root, isA<ZanshinWindowRoot>().having((root) => root.windowKey, 'windowKey', settingsWindowKey));
    expect((root as ZanshinWindowRoot).sizeToContent, isTrue);
    final Widget content = root.child;
    expect(content, isA<SettingsWindow>());
    expect((content as SettingsWindow).state, same(graph.coordinator.settingsState));
    expect(content.viewModel.store, same(graph.settings));
    expect(content.viewModel.session, same(graph.session));
    expect(content.viewModel.environment, same(graph.environment));
    expect(content.viewModel.graph, same(graph.activeGraph));
    expect(content.windows, same(windows));
    expect(content.windowKey, settingsWindowKey);
    final next = (graph.coordinator.buildSettings() as ZanshinWindowRoot).child as SettingsWindow;
    expect(next.viewModel, isNot(same(content.viewModel)), reason: 'each window owns its view model');
    expect(next.state, same(content.state), reason: 'the tab survives a close');
  });

  testWidgets('the four window contents the coordinator builds share one session, one store and one graph', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    shell = RecordingShell();
    ZanshinShellPlatform.instance = shell;
    addTearDown(shell.close);
    final TestComponent graph = await component(tester);

    await tester.pumpWidget(graph.coordinator.buildProject());
    shell.theme.complete(_shell());
    await tester.pumpAndSettle();
    final HomePage home = tester.widget<HomePage>(find.byType(HomePage));
    final ProjectGraphHost host = tester.widget<ProjectGraphHost>(find.byType(ProjectGraphHost));
    final projects =
        ((graph.coordinator.buildProjects((_) {}) as ZanshinWindowRoot).child as LeaveSheetHost).child
            as ProjectsWindow;
    final configurations = (graph.coordinator.buildRevsetConfigs() as ZanshinWindowRoot).child as RevsetConfigsWindow;
    final settingsRoot = graph.coordinator.buildSettings() as ZanshinWindowRoot;
    final settings = settingsRoot.child as SettingsWindow;

    expect(<Object>{home.projects, projects.session, settings.viewModel.session}, <Object>{graph.session});
    expect(<Object>{configurations.settings, settings.viewModel.store}, <Object>{graph.settings});
    expect(projects.registry, same(graph.session.registry), reason: "the Projects content's registry over that store");
    expect(<Object>{host.activeGraph, configurations.graph, settings.viewModel.graph}, <Object>{graph.activeGraph});
    expect((settingsRoot.windowKey, settingsRoot.sizeToContent), (settingsWindowKey, true));
  });

  testWidgets("a switch away from the open project asks the windows' close guards: refused, the project stays", (
    tester,
  ) async {
    final TestComponent graph = await component(tester);
    final ProjectSession session = graph.session;
    addTearDown(session.dispose);
    var asked = 0;
    graph.windows.addCloseGuard(() async {
      asked++;
      return false;
    });

    expect(await tester.runAsync(() => session.open('/r/zanshin')), isA<ProjectOpened>());
    expect(asked, 0, reason: 'nothing to leave yet');

    expect(await tester.runAsync(() => session.open('/r/other')), isA<ProjectSwitchCancelled>());
    expect(asked, 1);
    expect(session.current?.path, '/r/zanshin');
  });

  testWidgets('a switch away from the open project asks the leave guards as a switch', (tester) async {
    final TestComponent graph = await component(tester);
    final ProjectSession session = graph.session;
    addTearDown(session.dispose);
    final kinds = <LeaveKind>[];
    graph.windows.addLeaveGuard((kind) async {
      kinds.add(kind);
      return false;
    });

    expect(await tester.runAsync(() => session.open('/r/zanshin')), isA<ProjectOpened>());
    expect(await tester.runAsync(() => session.open('/r/other')), isA<ProjectSwitchCancelled>());
    expect(kinds, <LeaveKind>[LeaveKind.switchProject]);
  });

  testWidgets('the home is HomePage over the floating shell, titled Zanshin; the Yaru test page is gone', (
    tester,
  ) async {
    await pumpApp(tester, '{}', _shell());

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.descendant(of: find.byType(HomePage), matching: find.byType(FloatingShell)), findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title, 'Zanshin');
    expect(find.byType(Scaffold), findsNothing);
    expect(find.byType(AppBar), findsNothing);
  });

  for (final (String mode, ZsTheme expected) in const <(String, ZsTheme)>[
    ('light', ZsTheme.paper),
    ('dark', ZsTheme.night),
    ('system', ZsTheme.night),
  ]) {
    testWidgets('the setting $mode with the shell in dark shows ${expected.name}, with the token extensions', (
      tester,
    ) async {
      final BuildContext probe = await pumpApp(tester, '{"appearance": {"themeMode": "$mode"}}', _shell());

      expect(ZsAppearance.of(probe).theme, expected);
      final ThemeData theme = Theme.of(probe);
      final ZsColors? colors = theme.extension<ZsColors>();
      expect(colors, expected == ZsTheme.paper ? ZsColors.paper : ZsColors.night);
      expect(theme.extension<ZsElevation>(), isNotNull);
      expect(theme.brightness, expected.brightness);
    });
  }

  testWidgets('before the shell answers, setting system follows the platform brightness', (tester) async {
    // The test platform's brightness is light.
    final BuildContext probe = await pumpApp(tester, '{"appearance": {"themeMode": "system"}}', null);

    expect(shell.calls, contains('getTheme'));
    expect(ZsAppearance.of(probe).theme, ZsTheme.paper);
    expect(ZsColors.of(probe), ZsColors.paper);
  });

  testWidgets("the shell's text selection colour reaches the window root", (tester) async {
    const selection = Color(0xFF3F638B);
    final BuildContext probe = await pumpApp(
      tester,
      '{"appearance": {"themeMode": "dark"}}',
      const ShellTheme(
        brightness: Brightness.dark,
        accentColor: Color(0xFF4757A1),
        selectedTextBackgroundDark: selection,
      ),
    );

    expect(DefaultSelectionStyle.of(probe).selectionColor, selection);
  });

  testWidgets('a shell reporting reduce motion disables animations below the app root, live', (tester) async {
    final BuildContext probe = await pumpApp(
      tester,
      '{"appearance": {"themeMode": "dark"}}',
      _shell(reduceMotion: true),
    );

    expect(MediaQuery.disableAnimationsOf(probe), isTrue);
    final ZsMotion reduced = ZsMotion.of(probe);
    expect(reduced.motion, 0);
    expect(
      <Duration>[reduced.durNudge, reduced.durToggle, reduced.durExpand, reduced.durMove, reduced.durFlip],
      <Duration>[
        Duration.zero,
        Duration.zero,
        Duration.zero,
        Duration.zero,
        Duration.zero,
      ],
    );
    expect(reduced.durHover, ZsMotion.full.durHover);
    expect(reduced.durFlash, ZsMotion.full.durFlash);

    shell.changes.add(_shell());
    await tester.pumpAndSettle();

    final BuildContext after = tester.element(find.byType(FloatingShell));
    expect(MediaQuery.disableAnimationsOf(after), isFalse);
    expect(ZsMotion.of(after), ZsMotion.full);
  });

  /// The first island's rect, the bar's top-left island (PLACE's empty island).
  Rect firstIsland(WidgetTester tester) => tester.getRect(find.byType(ShellEmptyIsland).first);

  // The runner puts the project window's buttons on the reference line (Stories 11.26, 11.27), so whatever y a report
  // carries, the bar stays 12 from the top; only the first island's x follows the block.
  for (final (WindowChrome chrome, double firstX) in const <(WindowChrome, double)>[
    (WindowChrome(trafficLights: Rect.fromLTWH(19, 27, 60, 14)), 91),
    (WindowChrome(trafficLights: Rect.fromLTWH(19, 19, 60, 14)), 91),
    (WindowChrome(trafficLights: Rect.fromLTWH(20, 20, 60, 14)), 92),
  ]) {
    testWidgets('the block ${chrome.trafficLights} reaches the window root: first island $firstX, bar 12, top 68', (
      tester,
    ) async {
      final BuildContext probe = await pumpApp(tester, '{}', _shell(), chrome: chrome);
      final Rect block = chrome.trafficLights!;

      expect(shell.calls, contains('watchWindowChrome:${tester.view.viewId}'));
      expect(ZsAppearance.of(probe).trafficLights, block);
      final metrics = ZsMetrics.of(probe);
      expect(<double>[metrics.chromeFirstX, metrics.chromeBarY, metrics.chromeTop], <double>[firstX, 12, 68]);
      final Rect island = firstIsland(tester);
      expect(island.topLeft, Offset(firstX, 12));
      expect(island.left, block.right + 12, reason: 'the first island starts at block end + 12');
      expect(island.center.dy, moreOrLessEquals(34, epsilon: 1), reason: 'the bar centres on the reference line');
      expect(tester.getRect(find.byType(WindowDragArea)), const Rect.fromLTWH(0, 0, 1440, 68));
      expect(island.bottom + 12, 68, reason: 'the content starts at bar bottom + 12');
    });
  }

  testWidgets('full screen reaches the window root and moves the chrome; leaving it brings the block back', (
    tester,
  ) async {
    const block = WindowChrome(trafficLights: Rect.fromLTWH(19, 19, 60, 14));
    await pumpApp(tester, '{}', _shell(), chrome: const WindowChrome(fullScreen: true));
    ZsAppearance appearance() => ZsAppearance.of(tester.element(find.byType(FloatingShell)));
    final Finder dragArea = find.byType(WindowDragArea);

    final ZsAppearance inFullScreen = appearance();
    expect(inFullScreen.fullScreen, isTrue);
    final Rect islandInFullScreen = firstIsland(tester);
    expect(islandInFullScreen.topLeft, const Offset(12, 12));
    final Rect dragAreaInFullScreen = tester.getRect(dragArea);
    expect(dragAreaInFullScreen, const Rect.fromLTWH(0, 0, 1440, 68));

    final int viewId = tester.view.viewId;
    shell.chromeChanges.add((viewId: viewId, chrome: block));
    await tester.pumpAndSettle();
    final ZsAppearance withBlock = appearance();
    expect(withBlock.fullScreen, isFalse);
    final Rect islandWithBlock = firstIsland(tester);
    expect(islandWithBlock.topLeft, const Offset(91, 12));
    final Rect dragAreaWithBlock = tester.getRect(dragArea);
    expect(dragAreaWithBlock, const Rect.fromLTWH(0, 0, 1440, 68));

    shell.chromeChanges.add((viewId: viewId, chrome: const WindowChrome(fullScreen: true)));
    await tester.pumpAndSettle();
    final ZsAppearance backInFullScreen = appearance();
    expect(backInFullScreen.fullScreen, isTrue);
    final Rect islandBackInFullScreen = firstIsland(tester);
    expect(islandBackInFullScreen.topLeft, const Offset(12, 12));
  });

  testWidgets('a chrome report for another view changes nothing in this window', (tester) async {
    await pumpApp(tester, '{}', _shell());
    ZsAppearance appearance() => ZsAppearance.of(tester.element(find.byType(FloatingShell)));
    final ZsAppearance before = appearance();
    expect(before.fullScreen, isFalse);

    shell.chromeChanges.add((viewId: tester.view.viewId + 1, chrome: const WindowChrome(fullScreen: true)));
    await tester.pumpAndSettle();

    final ZsAppearance afterOtherReport = appearance();
    expect(afterOtherReport.fullScreen, isFalse);
    expect(firstIsland(tester).topLeft, const Offset(91, 12));
  });

  final ShellTheme appleBlue = _shell(appleAccentColor: 4);
  for (final (String label, String settingsJson, ShellTheme theme, Color accent)
      in <(String, String, ShellTheme, Color)>[
        ('AppleAccentColor 4 shows Blue', '{}', appleBlue, const Color(0xFF67AFFD)),
        (
          'no key and the app accent shows moon',
          '{}',
          _shell(),
          const Color(0xFFAEBCEC),
        ),
        (
          'no key and an iMac orange shows Orange',
          '{}',
          _shell(accentColor: const Color(0xFFF7821B)),
          const Color(0xFFFE8954),
        ),
        (
          'the setting Zanshin shows moon whatever the shell reports',
          '{"appearance": {"accentSource": "zanshin"}}',
          appleBlue,
          const Color(0xFFAEBCEC),
        ),
      ]) {
    testWidgets('accent: $label', (tester) async {
      final BuildContext probe = await pumpApp(tester, settingsJson, theme);
      expect(ZsColors.of(probe).accent, accent);
      expect(Theme.of(probe).colorScheme.primary, accent);
    });
  }
}

/// A dark shell; by default macOS on Multicolor with Zanshin's app accent (`--accent-native`) as the reported colour.
ShellTheme _shell({bool reduceMotion = false, int? appleAccentColor, Color accentColor = const Color(0xFF4757A1)}) =>
    ShellTheme(
      brightness: Brightness.dark,
      accentColor: accentColor,
      appleAccentColor: appleAccentColor,
      reduceMotion: reduceMotion,
    );
