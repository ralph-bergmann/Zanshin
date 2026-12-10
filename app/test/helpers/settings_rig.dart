// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/src/widgets/_window.dart' show BaseWindowController, WindowScope;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/active_graph.dart' show ActiveGraph, GraphMenuBinding;
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/project_files.dart' show DetectEditors;
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/settings/settings_author_fact.dart';
import 'package:zanshin/src/features/settings/settings_config_file_page.dart';
import 'package:zanshin/src/features/settings/settings_general_tab.dart';
import 'package:zanshin/src/features/settings/settings_immutable_page.dart';
import 'package:zanshin/src/features/settings/settings_project_tab.dart';
import 'package:zanshin/src/features/settings/settings_remotes_group.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/settings/settings_window.dart';
import 'package:zanshin/src/features/settings/settings_window_state.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin_core/zanshin_core.dart' show ConfigEntry, ConfigScope, ConfigValueSource;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';

import 'fake_projects.dart';
import 'fake_projects_environment.dart';
import 'fake_settings_reads.dart';
import 'fake_windows.dart';
import 'recording_shell.dart';
import 'settle_settings.dart';
import 'shell_host.dart';

/// The project the rig opens.
const settingsRigProject = '/r/zanshin';

/// A graph view model counting `configChanged`. A test that starts it (`init`, whose minute tick is a timer) disposes
/// it before the test's end; the rig's own dispose then does nothing.
class SettingsRigGraph extends GraphViewModel {
  var configChanges = 0;
  var _disposed = false;

  @override
  void configChanged() => configChanges++;

  @override
  void dispose() {
    if (!_disposed) {
      _disposed = true;
      super.dispose();
    }
  }
}

/// The Settings window over fakes: a jj config ([env]), the repository reads ([reads]), a graph binding with an
/// optional [sync].
class SettingsRig {
  /// The rig over [windows]; windows over a [FakeWindowFactory] when null.
  SettingsRig(this.tester, {AppWindows? windows})
    : windows = windows ?? AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {});

  final WidgetTester tester;
  final env = FakeProjectsEnvironment();
  final reads = FakeSettingsReads();
  final state = SettingsWindowState();
  final graph = ActiveGraph();
  final model = SettingsRigGraph();

  /// The app's windows the content registers its close handler and close guard with.
  final AppWindows windows;

  /// The project window's sync the remote verbs reload; set before [pump].
  SyncModel? sync;

  /// The installed fixed-pitch families the runner answers (null: the read fails); set before [pump].
  List<String>? codeFamilies = const ['Monaco', 'Menlo'];

  /// Reads the families instead of [codeFamilies] when set; set before [pump].
  ReadCodeFonts? codeFontReader;

  /// The code style a window root would provide (null: none, so `ZsType.code`); set before [pump].
  TextStyle? codeStyle;

  /// The window the content is in, as the coordinator's window host gives it (null: none); set before [pump].
  BaseWindowController? windowController;
  late SettingsStore store;
  late ProjectSession session;

  SettingsWindowController get content =>
      tester.state<SettingsWindowContentState>(find.byType(SettingsWindow)).controller;

  List<String> get calls => env.configCalls;

  /// From now on `jj config list` shows each value the window sets as the TOML it sent, at the scope's layer: for a
  /// test that reads a row back after a write. Only values that are valid TOML read back as jj would list them.
  void listWrites() => env.onConfigSet = (scope, name, value) {
    final ConfigValueSource source = switch (scope) {
      ConfigScope.user => ConfigValueSource.user,
      ConfigScope.repo => ConfigValueSource.repo,
      ConfigScope.workspace => ConfigValueSource.workspace,
    };
    env.configEntries[name] = <ConfigEntry>[
      ...?env.configEntries[name]?.where((entry) => entry.source != source),
      ConfigEntry(name: name, value: value, source: source, path: null, overridden: false),
    ]..sort((a, b) => a.source.index.compareTo(b.source.index));
  };

  Future<void> pump({bool project = true, SettingsTarget? target}) async {
    // Taller than the window's 740, so every row is on screen without scrolling.
    useShellWindow(tester, const Size(620, 1800));
    ZanshinShellPlatform.instance = RecordingShell();
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('settings_window_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    store = (await tester.runAsync(() => SettingsStore.load(File('${dir.path}/settings.json'))))!;
    final SettingsStore loaded = store;
    addTearDown(() => settleSettingsWrites(tester, loaded));
    session = ProjectSession(registry: ProjectRegistry(store), repos: FakeProjectRepos());
    addTearDown(session.dispose);
    addTearDown(state.dispose);
    final preferences = GraphPreferences(store);
    addTearDown(preferences.dispose);
    addTearDown(model.dispose);
    graph.value = GraphMenuBinding(model: model, preferences: preferences, sync: sync);
    if (project) {
      await tester.runAsync(() => session.open(settingsRigProject));
    }
    state.projectOpen = project;
    if (target != null) {
      state.show(target);
    }
    final InstalledCodeFonts codeFonts = _codeFonts();
    addTearDown(codeFonts.dispose);
    // The window disposes its view model.
    final viewModel = SettingsViewModel.withReads(
      store: store,
      environment: env,
      session: session,
      graph: graph,
      codeFonts: codeFonts,
      readsOf: (_) => reads,
    );
    final BaseWindowController? controller = windowController;
    final Widget content = settingsWindow(state: state, windows: windows, viewModel: viewModel);
    final Widget window = controller == null ? content : WindowScope(controller: controller, child: content);
    final TextStyle? code = codeStyle;
    await tester.pumpWidget(shellHost(code == null ? window : CodeStyleScope(style: code, child: window)));
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  Finder id(String identifier) => find.bySemanticsIdentifier(identifier);

  Finder field(String identifier) => find.descendant(of: id(identifier), matching: find.byType(EditableText));

  Future<void> submit(String identifier, String text) async {
    await tester.enterText(field(identifier), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle();
  }

  Future<void> tap(String identifier) async {
    await tester.tap(id(identifier));
    await settle();
  }

  /// The installed code fonts, read by [codeFontReader] or answered from [codeFamilies].
  InstalledCodeFonts _codeFonts() => InstalledCodeFonts.withReader(
    codeFontReader ??
        () async {
          final List<String>? families = codeFamilies;
          return families ?? (throw PlatformException(code: 'unavailable'));
        },
  );
}

/// The Settings window over [viewModel], which it disposes.
SettingsWindow settingsWindow({
  required SettingsWindowState state,
  required AppWindows windows,
  required SettingsViewModel viewModel,
}) => SettingsWindow(
  state: state,
  windows: windows,
  viewModel: viewModel,
  configFilePages: const _ConfigFilePages(),
  generalTabs: const _GeneralTabs(),
  immutablePages: const _ImmutablePages(),
  projectTabs: const _ProjectTabs(),
);

// The Settings window's page factories, built by hand as the app's graph builds them.

class _ConfigFilePages implements SettingsConfigFilePageFactory {
  const _ConfigFilePages();

  @override
  SettingsConfigFilePage create({
    required SettingsViewModel vm,
    required ConfigScope scope,
    required String back,
    required VoidCallback onBack,
    required ValueChanged<bool> onEditing,
    ProjectConfigFile? projectFile,
    Key? key,
  }) => SettingsConfigFilePage(
    vm: vm,
    scope: scope,
    back: back,
    onBack: onBack,
    onEditing: onEditing,
    projectFile: projectFile,
    key: key,
  );
}

class _GeneralTabs implements SettingsGeneralTabFactory {
  const _GeneralTabs();

  @override
  SettingsGeneralTab create({required SettingsViewModel vm, DetectEditors? editors, Key? key}) =>
      SettingsGeneralTab(vm: vm, authorFacts: const _AuthorFacts(), editors: editors, key: key);
}

class _ImmutablePages implements SettingsImmutablePageFactory {
  const _ImmutablePages();

  @override
  SettingsImmutablePage create({
    required SettingsViewModel vm,
    required String project,
    required VoidCallback onBack,
    Key? key,
  }) => SettingsImmutablePage(vm: vm, project: project, onBack: onBack, key: key);
}

class _ProjectTabs implements SettingsProjectTabFactory {
  const _ProjectTabs();

  @override
  SettingsProjectTab create({required SettingsViewModel vm, required VoidCallback onImmutableCommits, Key? key}) =>
      SettingsProjectTab(
        vm: vm,
        onImmutableCommits: onImmutableCommits,
        remotesGroups: const _RemotesGroups(),
        authorFacts: const _AuthorFacts(),
        key: key,
      );
}

class _AuthorFacts implements SettingsAuthorFactFactory {
  const _AuthorFacts();

  @override
  SettingsAuthorFact create({required SettingsViewModel vm, Key? key}) => SettingsAuthorFact(vm: vm, key: key);
}

class _RemotesGroups implements SettingsRemotesGroupFactory {
  const _RemotesGroups();

  @override
  SettingsRemotesGroup create({required SettingsViewModel vm, required List<Widget> children, Key? key}) =>
      SettingsRemotesGroup(vm: vm, key: key, children: children);
}
