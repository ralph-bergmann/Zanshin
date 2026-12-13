// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin/src/features/projects/projects_search_focus.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show AppWindows, projectsWindowKey;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell/zanshin_shell.dart';

import 'catalogue_view_model.dart';

/// The Projects window demo's registry under [home] (Claude's proposal; names from the floating export's
/// design/data.js:305-338): nested groups, every status, a missing project, long names and a project without a
/// bookmark.
ProjectsSettings demoProjectsSettings(String home) {
  final now = DateTime.now();
  return ProjectsSettings(
    groups: const <ProjectGroup>[
      ProjectGroup(id: 'g1', name: 'Work'),
      ProjectGroup(id: 'g2', name: 'Mobile', parent: 'g1'),
      ProjectGroup(id: 'g3', name: 'Backend', parent: 'g1', order: 1),
      ProjectGroup(id: 'g4', name: 'Personal', order: 1),
    ],
    projects: <ProjectEntry>[
      ..._mobileProjects(home, now),
      ..._backendProjects(home, now),
      ..._otherProjects(home, now),
    ],
  );
}

/// The demo's open project under [home].
String demoOpenProject(String home) => '$home/code/work/mobile/myapp';

/// The demo's Git repository under [home], which Add directory offers to convert.
String demoGitRepository(String home) => '$home/code/legacy-git';

/// The demo's project under [home] that does not open because its config file is no TOML.
ProjectConfigFile demoBrokenConfigFile(String home) =>
    (root: '$home/code/zanshin', file: '$home/.config/jj/repos/9c2e/config.toml', name: 'zanshin');

/// Runs on the Projects content's [state] once the demo project in [home] is open.
typedef DemoProjectsSetup = void Function(ProjectsWindowState state, String home);

/// The Projects window's content over the demo: a temp-folder settings store holding [demoProjectsSettings] (or none
/// when [empty]), [DemoProjectRepos] and [DemoProjectsEnvironment] with [identity]; it opens [demoOpenProject] and
/// then runs [setup] on the content's state (the catalogue's states). [busyClone] holds every clone, and each clone
/// warns with [cloneWarnings].
class DemoProjectsWindow extends StatelessWidget {
  /// The demo content.
  const DemoProjectsWindow({
    this.empty = false,
    this.identity,
    this.setup,
    this.busyClone = false,
    this.cloneWarnings = const <ZanshinWarning>[],
    super.key,
  });

  /// Whether the registry is empty.
  final bool empty;

  /// The identity the footer shows; Ralph's when null.
  final JjIdentity? identity;

  /// Runs on the content's state once the demo project is open.
  final DemoProjectsSetup? setup;

  /// Whether a clone never finishes (the busy form).
  final bool busyClone;

  /// jj's warnings about a clone that succeeds.
  final List<ZanshinWarning> cloneWarnings;

  @override
  Widget build(BuildContext context) =>
      catalogueViewModelFactory(
        () => _DemoProjectsModel(empty: empty, busyClone: busyClone, cloneWarnings: cloneWarnings, setup: setup),
      )(
        init: (model) => model.start(),
        builder: (context, model, _) {
          final ProjectSession? session = model.session;
          final ProjectRegistry? registry = model.registry;
          if (session == null || registry == null) {
            return const SizedBox.expand();
          }
          // Settings… and Set identity… show enabled and open nothing: the catalogue has no Settings window behind
          // them.
          return AppWindowActionsScope(
            actions: const NoWindowActions(),
            child: LeaveSheetHost(
              model: model.leave,
              window: projectsWindowKey,
              child: ProjectsWindow(
                key: model.content,
                session: session,
                registry: registry,
                environment: DemoProjectsEnvironment(model.home, identity: identity),
                searchFocus: model.searchFocus,
                windows: model.windows,
                work: model.leave,
              ),
            ),
          );
        },
      );
}

/// [ProjectRepos] for the catalogue: [demoGitRepository] is a Git repository, a path under `plain` a plain folder,
/// everything else a jj workspace; creations succeed (a clone after [cloneGate], when set, with [cloneWarnings]) and read
/// clean. As in jj, a clone into a file or a folder that is not empty is refused.
class DemoProjectRepos implements ProjectRepos {
  /// Repositories under [home].
  DemoProjectRepos(this.home, {this.cloneWarnings = const <ZanshinWarning>[]});

  /// The demo's home folder.
  final String home;

  /// The warnings of a clone.
  final List<ZanshinWarning> cloneWarnings;

  /// While set, a clone waits for it (the busy form).
  Completer<void>? cloneGate;

  @override
  Future<RepoDetectResult> detect(String path) async {
    if (path == demoGitRepository(home)) {
      return const RepoDetectResult(kind: RepoKind.git);
    }
    if (path.contains('/plain')) {
      return const RepoDetectResult(kind: RepoKind.neither);
    }
    return const RepoDetectResult(kind: RepoKind.jj);
  }

  @override
  Future<ProjectRepo> open(String path) async => _DemoRepo();

  @override
  Future<ProjectCreation> convert(String path) async => ProjectCreation(repo: _DemoRepo());

  @override
  Future<ProjectCreation> init(String path) async => ProjectCreation(repo: _DemoRepo());

  @override
  Future<ProjectCreation> clone({required String url, required String destination, CloneTicket? ticket}) async {
    final folder = Directory(destination);
    if (File(destination).existsSync() || (folder.existsSync() && folder.listSync().isNotEmpty)) {
      throw const ZanshinFfiException('jj.destination_not_empty');
    }
    await cloneGate?.future;
    return ProjectCreation(repo: _DemoRepo(), warnings: cloneWarnings);
  }
}

class _DemoRepo implements ProjectRepo {
  @override
  RepoHandle get handle => throw UnsupportedError('the catalogue has no worker');

  @override
  Stream<void> get changes => const Stream<void>.empty();

  @override
  Stream<RepoEvent> get events => const Stream<RepoEvent>.empty();

  @override
  Future<ProjectReading> read() async => const ProjectReading(status: ProjectStatus.dirty, bookmark: 'feature/new-ui');

  @override
  Future<void> trackBookmarks(List<String> symbols) async {}

  @override
  Future<List<String>> stillUntracked(List<String> symbols) async => symbols;

  @override
  Future<void> close() async {}
}

/// [ProjectsEnvironment] for the catalogue: fixed versions and [identity], the real folder picker and Reveal in
/// Finder (`ZanshinShell`), and [home].
class DemoProjectsEnvironment implements ProjectsEnvironment {
  /// The demo environment under [home] with [identity].
  DemoProjectsEnvironment(this.home, {JjIdentity? identity})
    : _identity = identity ?? JjIdentity(name: 'Ralph Stein', email: 'ralph@example.com');

  // The DS card's check (remotes-config.card.html): a value that is no string, table, list, boolean or number.
  static final _unquoted = RegExp(r'''^[\w.-]+ = (?!["'\[{]|true|false|\d)(\S+)''', multiLine: true);

  final JjIdentity _identity;

  @override
  final String home;

  /// The demo's jj config, in memory: the user scope's and the repo scope's values as TOML text, by name.
  final config = <ConfigScope, Map<String, String>>{
    ConfigScope.user: <String, String>{'user.name': '"Ralph Stein"', 'user.email': '"ralph@example.com"'},
    ConfigScope.repo: <String, String>{'revset-aliases."trunk()"': '"main@origin"'},
  };

  final _writes = ConfigWrites();

  /// The demo's config files' text, in memory, by path.
  late final configFiles = <String, String>{
    '$home/.config/jj/config.toml': '[user]\nname = "Ralph Stein"\nemail = "ralph@example.com"\n\n[ui]\npager = "less -FRX"\ndefault-command = "log"\n',
    '$home/.config/jj/repos/1f3a/config.toml': '[revset-aliases]\n"trunk()" = "main@origin"\n',
    demoBrokenConfigFile(home).file: '# zanshin\n[user\nemail = "ralph@example.com"\n',
  };

  @override
  Listenable get configWrites => _writes;

  @override
  Future<String?> appVersion() async => '2026.9.1 · Build 1';

  @override
  Future<String?> jjLibVersion() async => '0.46.0';

  @override
  Future<JjIdentity> identity({String? workspaceRoot}) async => _identity;

  @override
  Future<String?> chooseDirectory({required int viewId, String? initialDirectory, String? prompt}) =>
      ZanshinShell.chooseDirectory(viewId: viewId, initialDirectory: initialDirectory, prompt: prompt);

  @override
  Future<void> revealInFinder(String path) => ZanshinShell.revealInFinder(path);

  /// `jj config get`: the highest scope's value, else jj's built-in default for the keys the catalogue reads. A TOML
  /// string's quotes stay (the demo values are simple).
  @override
  Future<String?> configGet(String name, {String? workspaceRoot}) async =>
      (workspaceRoot == null ? null : config[ConfigScope.repo]?[name]) ??
      config[ConfigScope.user]?[name] ??
      const <String, String>{'split.legacy-bookmark-behavior': 'true'}[name];

  @override
  Future<List<ConfigEntry>> configList({required String name, String? workspaceRoot}) async => <ConfigEntry>[
    for (final ConfigScope scope in <ConfigScope>[ConfigScope.user, if (workspaceRoot != null) ConfigScope.repo])
      if (config[scope]?[name] case final String value)
        ConfigEntry(
          name: name,
          value: value,
          source: scope == ConfigScope.user ? ConfigValueSource.user : ConfigValueSource.repo,
          path: await configPath(scope),
          overridden: false,
        ),
  ];

  @override
  Future<ConfigSetResult> configSet(ConfigScope scope, String name, String value, {String? workspaceRoot}) async {
    // The demo stores strings quoted, as `jj config list` reads them back.
    (config[scope] ??= <String, String>{})[name] = value.startsWith('"') || value.startsWith('[') ? value : '"$value"';
    _writes.fire();
    return ConfigSetResult(path: await configPath(scope), workingCopyAuthor: null, precondition: null);
  }

  @override
  Future<void> configUnset(ConfigScope scope, String name, {String? workspaceRoot}) async {
    config[scope]?.remove(name);
    _writes.fire();
  }

  @override
  Future<String> configPath(ConfigScope scope, {String? workspaceRoot}) async => switch (scope) {
    ConfigScope.user => '$home/.config/jj/config.toml',
    _ when workspaceRoot == demoBrokenConfigFile(home).root => demoBrokenConfigFile(home).file,
    ConfigScope.repo || ConfigScope.workspace => '$home/.config/jj/repos/1f3a/config.toml',
  };

  @override
  Future<ConfigFileText> configFileRead(ConfigScope scope, {String? workspaceRoot}) async {
    final String path = await configPath(scope, workspaceRoot: workspaceRoot);
    return ConfigFileText(path: path, text: configFiles[path] ?? '');
  }

  @override
  Future<void> configFileWrite(String path, String text, {String? workspaceRoot}) async {
    if (_unquoted.firstMatch(text) case final RegExpMatch match) {
      final int start = match.end - match[1]!.length;
      final int bytes = utf8.encode(text.substring(0, start)).length;
      throw ZanshinFfiException(
        'jj.config_parse_error',
        '$bytes..${bytes + utf8.encode(match[1]!).length}\ninvalid string\nexpected `"`, `\'`',
      );
    }
    configFiles[path] = text;
    _writes.fire();
  }

  @override
  Stream<void> fileChanges(String path) => const Stream<void>.empty();
}

/// The Projects demo's temp folder, store, registry and session.
class _DemoProjectsModel extends ChangeNotifier {
  _DemoProjectsModel({
    required this.empty,
    required this.busyClone,
    required this.cloneWarnings,
    required this.setup,
  });

  final bool empty;
  final bool busyClone;
  final List<ZanshinWarning> cloneWarnings;
  final DemoProjectsSetup? setup;
  final content = GlobalKey<ProjectsWindowState>();
  final searchFocus = ProjectsSearchFocus();

  /// Windows with none open: the content's close handler closes nothing in the catalogue.
  final windows = AppWindows();

  /// The leave sheet the content reports its clone or creation to, shown over it.
  late final leave = LeaveSheetModel(windows: windows);
  late final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_projects');
  late final String home = _dir.resolveSymbolicLinksSync();
  late final _repos = DemoProjectRepos(home, cloneWarnings: cloneWarnings)
    ..cloneGate = busyClone ? Completer<void>() : null;
  ProjectSession? session;
  ProjectRegistry? registry;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    leave.dispose();
    session?.dispose();
    try {
      _dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A write still under way; the temp folder goes with the system's clean-up.
    }
    super.dispose();
  }

  void start() => unawaited(_load());

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    if (!empty) {
      // The demo's writes go to the temp folder; a failed one changes nothing the demo shows.
      unawaited(
        store
            .update((settings) => settings.copyWith(projects: demoProjectsSettings(home)))
            .onError<FileSystemException>((_, _) {}),
      );
    }
    if (_disposed) {
      return;
    }
    final registry = ProjectRegistry(store);
    final session = ProjectSession(registry: registry, repos: _repos);
    this.registry = registry;
    this.session = session;
    notifyListeners();
    if (!empty) {
      await session.open(demoOpenProject(home));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ProjectsWindowState? state = content.currentState;
      if (!_disposed && state != null) {
        setup?.call(state, home);
      }
    });
  }
}

/// Window actions that open nothing.
class NoWindowActions implements AppWindowActions {
  /// The actions.
  const NoWindowActions();

  @override
  Future<void> openProjects() async {}

  @override
  Future<void> openRevsetConfigs() async {}

  @override
  Future<void> openPush() async {}

  @override
  Future<void> openSettings({SettingsTarget? target}) async {}

  @override
  Future<void> openProjectConfigFile(ProjectConfigFile file) async {}
}

/// The demo's projects in the Mobile group under [home], opened relative to [now].
List<ProjectEntry> _mobileProjects(String home, DateTime now) => <ProjectEntry>[
  ProjectEntry(
    path: '$home/code/work/mobile/myapp',
    name: 'MyApp',
    group: 'g2',
    status: ProjectStatus.dirty,
    bookmark: 'feature/new-ui',
    lastOpened: now,
  ),
  ProjectEntry(
    path: '$home/code/work/mobile/design-kit',
    name: 'design-kit',
    group: 'g2',
    order: 1,
    status: ProjectStatus.stale,
    lastOpened: now.subtract(const Duration(days: 5)),
  ),
];

/// The demo's projects in the Backend group under [home], opened relative to [now].
List<ProjectEntry> _backendProjects(String home, DateTime now) => <ProjectEntry>[
  ProjectEntry(
    path: '$home/code/work/backend/api-server',
    name: 'api-server',
    group: 'g3',
    status: ProjectStatus.ahead,
    bookmark: 'develop',
    lastOpened: now.subtract(const Duration(hours: 2)),
  ),
  ProjectEntry(
    path: '$home/code/work/backend/workers-for-the-queue-that-retries-after-a-dropped-connection',
    name: 'workers-for-the-queue-that-retries-after-a-dropped-connection',
    group: 'g3',
    order: 1,
    status: ProjectStatus.conflict,
    bookmark: 'fix/queue-retries-after-a-dropped-connection',
    lastOpened: now.subtract(const Duration(days: 1, hours: 2)),
  ),
  ProjectEntry(
    path: '$home/code/work/backend/billing',
    name: 'billing',
    group: 'g3',
    order: 2,
    status: ProjectStatus.diverged,
    bookmark: 'release/2.4',
    lastOpened: now.subtract(const Duration(days: 3)),
  ),
];

/// The demo's other projects under [home], opened relative to [now]: one directly in Work, two in Personal and one
/// in no group.
List<ProjectEntry> _otherProjects(String home, DateTime now) => <ProjectEntry>[
  ProjectEntry(
    path: '$home/code/work/infra',
    name: 'infra',
    group: 'g1',
    order: 2,
    bookmark: 'main',
    lastOpened: now.subtract(const Duration(days: 40)),
  ),
  ProjectEntry(
    path: '$home/code/dotfiles',
    name: 'dotfiles',
    group: 'g4',
    status: ProjectStatus.behind,
    bookmark: 'main',
    lastOpened: now.subtract(const Duration(days: 400)),
  ),
  ProjectEntry(
    path: '$home/code/old-prototype',
    name: 'old-prototype',
    group: 'g4',
    order: 1,
    status: ProjectStatus.missing,
    bookmark: 'main',
  ),
  ProjectEntry(path: '$home/code/zanshin', name: 'zanshin', order: 2, status: ProjectStatus.clean),
];
