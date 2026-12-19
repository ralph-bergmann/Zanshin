// SPDX-License-Identifier: MIT

// What closing the Projects window asks: the app's window coordinator and the real contents of Projects, Settings and
// jj log Configurations side by side, with fake repositories and an exit that is only recorded.
// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/app/app_window_coordinator.dart';
import 'package:zanshin/src/app/boot/zanshin_boot_sequence.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/settings/settings_window.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart' show SettingsTarget;
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinFfiException;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart' show ZanshinShellPlatform;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../helpers/app_fonts.dart';
import '../helpers/fake_projects.dart';
import '../helpers/fake_projects_environment.dart';
import '../helpers/fake_windows.dart';
import '../helpers/icon_registry.dart';
import '../helpers/recording_shell.dart';
import '../helpers/shell_host.dart';
import '../helpers/test_component.dart';

const _project = '/r/open';
const _cloned = '/r/cloned';
const _typed = 'a = 1\n';
const _configuration = RevsetConfiguration(
  id: 'c1',
  name: 'Mine',
  rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
);
const _graph = GraphSettings(revsetConfigs: <RevsetConfiguration>[_configuration]);

/// A window that can hold unsaved edits: its key, what opens it and makes the edits, and its question.
typedef _EditedWindow = ({String key, Future<void> Function(_Rig rig) edit, String question});

const _EditedWindow _settings = (
  key: settingsWindowKey,
  edit: _editConfigFile,
  question: 'Discard your edits to config.toml?',
);

const _EditedWindow _configurations = (
  key: revsetConfigsWindowKey,
  edit: _editConfigurations,
  question: 'Discard your edits?',
);

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late bool windowingWasEnabled;

  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
    ZanshinShellPlatform.instance = RecordingShell();
  });

  tearDown(() => isWindowingEnabled = windowingWasEnabled);

  for (final edited in const <_EditedWindow>[_settings, _configurations]) {
    group('Projects closes as the last window with unsaved edits in ${edited.key}:', () {
      testWidgets('that window comes to the front and asks, and Cancel keeps both windows and the edits', (
        tester,
      ) async {
        final _Rig rig = await _Rig.launch(tester);
        await edited.edit(rig);
        final window = rig.windows.controllerOf(edited.key)! as DialogWindowController;
        // The user goes back to Projects to close it.
        rig.windows.activate(projectsWindowKey);
        expect(window.isActivated, isFalse);

        await rig.closeProjects();
        expect(find.text(edited.question), findsOneWidget);
        expect(window.isActivated, isTrue);
        expect(rig.windows.isOpen(projectsWindowKey), isTrue, reason: 'it waits for the answer');

        await rig.press('Cancel');
        expect(find.text(edited.question), findsNothing);
        expect(rig.open, <String>[projectsWindowKey, edited.key]);
        expect(rig.windows.isEdited(edited.key), isTrue);
        expect(rig.exits, isEmpty);
        await rig.end();
      });

      testWidgets('Discard edits closes Projects, and the app ends', (tester) async {
        final _Rig rig = await _Rig.launch(tester);
        await edited.edit(rig);

        await rig.closeProjects();
        await rig.press('Discard edits');

        expect(rig.windows.isOpen(projectsWindowKey), isFalse);
        expect(rig.exits, <String>['exit']);
        expect(rig.environment.configFileWrites, isEmpty);
        expect(rig.component.settings.value.graph, _graph);
        await rig.end();
      });
    });
  }

  testWidgets('Projects closes as the last window with unsaved edits in two windows: the one in front asks first, and '
      'the app ends after both', (tester) async {
    final _Rig rig = await _Rig.launch(
      tester,
      stack: <String>[projectsWindowKey, revsetConfigsWindowKey, settingsWindowKey],
    );
    await _editConfigFile(rig);
    await _editConfigurations(rig);

    await rig.closeProjects();
    expect(find.text(_configurations.question), findsOneWidget);
    expect(find.text(_settings.question), findsNothing);

    await rig.press('Discard edits');
    expect(find.text(_configurations.question), findsNothing);
    expect(find.text(_settings.question), findsOneWidget);
    expect(rig.windows.isOpen(projectsWindowKey), isTrue);
    expect(rig.exits, isEmpty);

    await rig.press('Discard edits');
    expect(rig.windows.isOpen(projectsWindowKey), isFalse);
    expect(rig.exits, <String>['exit']);
    await rig.end();
  });

  testWidgets('Projects closes as the last window with nothing unsaved: no question, and the app ends', (
    tester,
  ) async {
    final _Rig rig = await _Rig.launch(tester);
    await rig.openConfigFile();

    await rig.closeProjects();

    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(rig.windows.isOpen(projectsWindowKey), isFalse);
    expect(rig.exits, <String>['exit']);
    await rig.end();
  });

  testWidgets('Projects closes beside an open project with unsaved text: no question, and the app goes on', (
    tester,
  ) async {
    final _Rig rig = await _Rig.launch(tester, openProject: _project);
    unawaited(rig.coordinator.openProjects());
    await rig.settle(() => rig.windows.isOpen(projectsWindowKey));
    await _editConfigFile(rig);

    await rig.closeProjects();

    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(rig.open, <String>[mainWindowKey, settingsWindowKey]);
    expect(rig.configText, _typed);
    expect(rig.exits, isEmpty);
    await rig.end();
  });

  testWidgets(
    'Projects closes while the project window is on its way, with unsaved text: no question, and the app goes '
    'on',
    (tester) async {
      final _Rig rig = await _Rig.launch(tester);
      await _editConfigFile(rig);
      final Completer<void> gate = rig.factory.gate = Completer<void>();
      unawaited(rig.component.session.open(_project));
      await rig.settle(() => rig.windows.isOpen(mainWindowKey));
      expect(rig.windows.controllerOf(mainWindowKey), isNull, reason: 'the window is still being created');

      await rig.closeProjects();

      expect(find.byType(ZsConfirmDialog), findsNothing);
      expect(rig.windows.isOpen(projectsWindowKey), isFalse);
      expect(rig.configText, _typed);
      expect(rig.exits, isEmpty);

      gate.complete();
      await rig.settle(() => rig.windows.controllerOf(mainWindowKey) != null);
      await rig.end();
    },
  );

  testWidgets('a stopped clone: Projects asks about the clone first, then Settings about its text, and Cancel there '
      'keeps both windows', (tester) async {
    final _Rig rig = await _Rig.launch(tester);
    await _editConfigFile(rig);
    await rig.startClone();

    await rig.closeProjects();
    expect(find.text('Close while the clone runs?'), findsOneWidget);
    expect(find.text(_settings.question), findsNothing);

    await rig.press('Stop and Close');
    await rig.settle(() => find.text(_settings.question).evaluate().isNotEmpty);
    expect(rig.repos.log, contains('cancel clone'));

    await rig.press('Cancel');
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(rig.open, <String>[projectsWindowKey, settingsWindowKey]);
    expect(rig.configText, _typed);
    expect(rig.exits, isEmpty);
    await rig.end();
  });

  testWidgets('a clone that succeeds after Wait and Close opens its project: no question in Settings, and the app goes '
      'on', (tester) async {
    final _Rig rig = await _Rig.launch(tester);
    await _editConfigFile(rig);
    await rig.startClone();

    await rig.closeProjects();
    await rig.press('Wait and Close');
    rig.repos.cloneGate!.complete();
    await rig.settle(() => !rig.windows.isOpen(projectsWindowKey));
    await rig.dialog();

    expect(rig.component.session.current?.path, _cloned);
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(rig.open, <String>[mainWindowKey, settingsWindowKey]);
    expect(rig.configText, _typed);
    expect(rig.exits, isEmpty);
    await rig.end();
  });

  testWidgets('a failure nobody has seen keeps Projects open before Settings asks about its text', (tester) async {
    final _Rig rig = await _Rig.launch(tester);
    await _editConfigFile(rig);
    rig.repos.creationFailures[_cloned] = const ZanshinFfiException('jj.io_error', 'Permission denied');
    await rig.startClone();
    await rig.focus(rig.windows.viewIdOf(settingsWindowKey)!);
    rig.repos.cloneGate!.complete();
    await rig.settle(() => !rig.cloning);
    expect(find.byType(ZsConfirmDialog), findsNothing, reason: 'it waits until Projects is key');

    await rig.closeProjects();
    expect(find.text(_settings.question), findsNothing);
    expect((rig.windows.controllerOf(projectsWindowKey)! as DialogWindowController).isActivated, isTrue);
    await rig.focus(tester.view.viewId);
    await rig.dialog();

    expect(find.text('Clone failed'), findsOneWidget);
    expect(find.text(_settings.question), findsNothing);
    expect(rig.open, <String>[projectsWindowKey, settingsWindowKey]);
    expect(rig.configText, _typed);
    expect(rig.exits, isEmpty);
    await rig.end();
  });

  testWidgets('an answer that comes after Projects went leaves a Projects window opened again alone', (tester) async {
    final _Rig rig = await _Rig.launch(tester);
    await _editConfigFile(rig);
    await rig.closeProjects();
    expect(find.text(_settings.question), findsOneWidget);

    unawaited(rig.component.session.open(_project));
    await rig.settle(() => rig.windows.isOpen(mainWindowKey));
    rig.windows.close(projectsWindowKey);
    await tester.pump();
    unawaited(rig.coordinator.openProjects());
    await rig.settle(() => rig.windows.isOpen(projectsWindowKey));
    await rig.press('Discard edits');

    expect(rig.open, <String>[mainWindowKey, projectsWindowKey, settingsWindowKey]);
    await rig.end();
  });
}

/// Types into the user's config file in Settings.
Future<void> _editConfigFile(_Rig rig) async {
  await rig.openConfigFile();
  await rig.tester.enterText(rig.configEditor, _typed);
  await rig.tester.pump();
  expect(rig.windows.isEdited(settingsWindowKey), isTrue);
}

/// Makes the configuration of the rig's settings the default in jj log Configurations, without Apply.
Future<void> _editConfigurations(_Rig rig) async {
  unawaited(rig.coordinator.openRevsetConfigs());
  await rig.settle(() => rig.id('revset-configs-item-c1').evaluate().isNotEmpty);
  await rig.tester.tap(rig.id('revset-configs-item-c1'));
  await rig.tester.pump();
  await rig.tester.tap(rig.id('revset-configs-default'));
  await rig.tester.pump();
  expect(rig.windows.isEdited(revsetConfigsWindowKey), isTrue);
}

/// The app's windows as its coordinator opens them, each open one's content side by side; the project window is empty.
class _Rig {
  _Rig._(this.tester, this.factory, this.windows, this.component, this.repos, this.environment, this.exits);

  /// The app right after its start: with the project window for [openProject], else with Projects. [stack] is the
  /// windows' order, front window first.
  static Future<_Rig> launch(
    WidgetTester tester, {
    String? openProject,
    List<String> stack = const <String>[projectsWindowKey, settingsWindowKey, revsetConfigsWindowKey],
  }) async {
    useShellWindow(tester, const Size(2700, 1000));
    // The test font is too wide for the dialogs' buttons side by side.
    await loadAppFonts(tester);
    final exits = <String>[];
    final registry = WindowRegistry();
    final factory = FakeWindowFactory();
    final windows = AppWindows(
      createController: factory.call,
      exitProcess: () async => exits.add('exit'),
      stackWindows: (open) async => stack,
    )..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    final repos = FakeProjectRepos();
    final environment = FakeProjectsEnvironment()
      ..configFileTexts[FakeProjectsEnvironment.userConfigFile] = '[ui]\npager = "less -FRX"\n';
    final TestComponent component = await testComponent(
      tester,
      windows: windows,
      testModule: TestModule(repos: repos, environment: environment),
    );
    addTearDown(component.session.dispose);
    await tester.runAsync(
      () => component.settings.update(
        (settings) => settings.copyWith(
          graph: _graph,
          projects: ProjectsSettings(
            projects: <ProjectEntry>[if (openProject != null) ProjectEntry(path: openProject, name: 'open')],
            openProject: openProject,
          ),
        ),
      ),
    );
    final rig = _Rig._(tester, factory, windows, component, repos, environment, exits);
    await rig._start(registry);
    return rig;
  }

  final WidgetTester tester;
  final FakeWindowFactory factory;
  final AppWindows windows;
  final TestComponent component;
  final FakeProjectRepos repos;
  final FakeProjectsEnvironment environment;

  /// The exits of the process, which goes on here.
  final List<String> exits;

  late final AppWindowCoordinator coordinator;

  /// The keys of the open windows.
  List<String> get open => <String>[
    for (final key in <String>[mainWindowKey, projectsWindowKey, settingsWindowKey, revsetConfigsWindowKey])
      if (windows.isOpen(key)) key,
  ];

  /// The editor of the Config file page.
  Finder get configEditor => _fieldIn('settings-config-editor');

  /// What the Config file page's editor holds.
  String get configText => tester.widget<EditableText>(configEditor).controller.text;

  /// Whether a clone runs in Projects.
  bool get cloning => tester.any(find.byType(ZsProgressBar));

  Finder id(String identifier) => find.bySemanticsIdentifier(identifier);

  /// Opens Settings on the user's config file.
  Future<void> openConfigFile() async {
    unawaited(coordinator.openSettings(target: SettingsTarget.userConfigFile));
    await settle(() => configEditor.evaluate().isNotEmpty);
  }

  /// Starts a clone in Projects, which runs until [FakeProjectRepos.cloneGate] opens.
  Future<void> startClone() async {
    repos.cloneGate = Completer<void>();
    await tester.tap(id('projects-clone'));
    await tester.pump();
    await tester.enterText(_fieldIn('projects-clone-url'), 'https://example.com/repo.git');
    await tester.enterText(_fieldIn('projects-clone-destination'), _cloned);
    await tester.pump();
    await tester.tap(id('projects-clone-submit'));
    await tester.pump();
    expect(cloning, isTrue);
  }

  /// Closes Projects as ⌘W does, and lets a question come in.
  Future<void> closeProjects() async {
    windows.requestClose(projectsWindowKey);
    await dialog();
  }

  /// Presses [label] in the dialog that shows, and lets it go.
  Future<void> press(String label) async {
    await tester.tap(find.descendant(of: find.byType(ZsConfirmDialog), matching: find.widgetWithText(ZsButton, label)));
    await dialog();
  }

  /// The engine's event for the window of the view [viewId] becoming key.
  Future<void> focus(int viewId) async {
    tester.binding.handleViewFocusChanged(
      ViewFocusEvent(viewId: viewId, state: ViewFocusState.focused, direction: ViewFocusDirection.undefined),
    );
    await tester.pump();
  }

  /// Lets a dialog come in or leave.
  Future<void> dialog() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Alternates real time (the settings writes) and pumps until [done] holds, and lets a dialog come in.
  Future<void> settle(ValueGetter<bool> done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
    await dialog();
  }

  /// Takes the contents down, so their timers end.
  Future<void> end() => tester.pumpWidget(const SizedBox());

  Finder _fieldIn(String identifier) => find.descendant(of: id(identifier), matching: find.byType(EditableText));

  /// Starts the coordinator, opens its first window as the boot does, and shows the content of each window of
  /// [registry].
  Future<void> _start(WindowRegistry registry) async {
    const channel = MethodChannel('test/window_frames');
    addTearDown(() => channel.setMethodCallHandler(null));
    final SettingsWindow settings = component.settingsWindowFactory.create();
    coordinator = AppWindowCoordinator(
      windows: windows,
      session: component.session,
      settingsState: settings.state,
      buildProject: () => const SizedBox(),
      buildProjects: (onOpened) {
        final ProjectsWindow projects = component.projectsWindowFactory.create(onOpened: onOpened);
        return LeaveSheetHost(model: projects.work as LeaveSheetModel, window: projectsWindowKey, child: projects);
      },
      buildRevsetConfigs: component.revsetConfigsWindowFactory.create,
      buildPush: () => const SizedBox(),
      buildSettings: () => settings,
      folderExists: (_) => true,
      channel: channel,
    );
    final BootFirstWindow first = coordinator.start();
    final project = first.kind == BootWindowKind.project;
    await windows.openOrActivate(
      key: project ? mainWindowKey : projectsWindowKey,
      title: 'Zanshin',
      builder: (_) => first.content,
      dialog: project ? null : projectsWindowSpec,
    );
    await tester.pumpWidget(
      shellHost(
        ListenableBuilder(
          listenable: registry,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final WindowEntry entry in registry.windows)
                SizedBox(
                  key: ObjectKey(entry),
                  width: 890,
                  height: 1000,
                  child: Builder(builder: entry.builder),
                ),
            ],
          ),
        ),
      ),
    );
    var started = false;
    unawaited(first.onShown!().then((_) => started = true));
    await settle(() => started);
  }
}
