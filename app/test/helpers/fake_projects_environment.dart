// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin_core/zanshin_core.dart';

/// Runs on a landed config file write with its [path] and [text].
typedef ConfigFileWrite = void Function(String path, String text);

/// Runs on a landed `jj config set` with its [scope], [name] and [value].
typedef ConfigSet = void Function(ConfigScope scope, String name, String value);

/// [ProjectsEnvironment] for the Projects window tests: scripted versions and identity (or an identity read that
/// throws), the folder picker's answers in order, and logs of every picker call and every Reveal in Finder.
class FakeProjectsEnvironment implements ProjectsEnvironment {
  /// The user's config file.
  static const userConfigFile = '/Users/me/.config/jj/config.toml';

  /// The config file of the project at [root]: as in jj, each project has its own.
  static String repoConfigFile(String root) =>
      '/Users/me/.config/jj/repos/${root.substring(1).replaceAll('/', '-')}/config.toml';

  /// The scope's file; as in jj, the project's file needs a workspace.
  static String _configFile(ConfigScope scope, String? workspaceRoot) => switch ((scope, workspaceRoot)) {
    (ConfigScope.user, _) => userConfigFile,
    (ConfigScope.repo, final String root) => repoConfigFile(root),
    _ => throw const ZanshinFfiException('jj.config_path_not_found', 'No repo config path found'),
  };

  static ConfigValueSource _source(ConfigScope scope) => switch (scope) {
    ConfigScope.user => ConfigValueSource.user,
    ConfigScope.repo => ConfigValueSource.repo,
    ConfigScope.workspace => ConfigValueSource.workspace,
  };

  /// The folder picker's answers, first first; an empty list answers null (cancelled).
  final pickerAnswers = <String?>[];

  /// Every picker call as `<viewId> <initialDirectory> <prompt>`.
  final pickerCalls = <String>[];

  /// Every revealed path.
  final revealed = <String>[];

  /// Every identity read's workspace root.
  final identityReads = <String?>[];

  /// What [configList] answers, by name; a missing name answers no entry.
  final configEntries = <String, List<ConfigEntry>>{};

  /// Every write as `set <scope> <name> <value>` (the value's exact bytes) or `unset <scope> <name>`.
  final configCalls = <String>[];

  /// The workspace root each write in [configCalls] was sent with.
  final configCallRoots = <String?>[];

  final _writes = ConfigWrites();

  /// What [configGet] answers, by name; a missing name answers null.
  final configValues = <String, String>{};

  /// Every [configGet] read as `<name> <workspaceRoot>`.
  final configGetReads = <String>[];

  /// What [configFileRead] answers as the text, by path; a missing path is an empty file.
  final configFileTexts = <String, String>{};

  /// Every landed write as `<path> <text>`.
  final configFileWrites = <String>[];

  /// The [fileChanges] streams, by path; a test adds to one to report a change on disk.
  final fileChangeControllers = <String, StreamController<void>>{};

  /// What [appVersion] answers.
  String? version = '2026.9.1 · Build 1';

  /// What [jjLibVersion] answers.
  String? jjLib = '0.46.0';

  /// What [identity] answers.
  var identityAnswer = JjIdentity(name: 'Ralph Stein', email: 'ralph@example.com');

  /// When set, [identity] throws it.
  ZanshinFfiException? identityFailure;

  /// When set, the folder picker stays open until it completes.
  Completer<void>? pickerGate;

  @override
  var home = '/Users/me';

  /// What [configSet] answers as `@`'s author.
  WorkingCopyAuthor? workingCopyAuthor;

  /// When set, [configSet] and [configUnset] throw it.
  ZanshinFfiException? configFailure;

  /// When set, [configGet] throws it.
  ZanshinFfiException? configGetFailure;

  /// When set, [configFileRead] throws it.
  ZanshinFfiException? configFileReadFailure;

  /// When set, [configFileWrite] throws it (nothing is written).
  ZanshinFfiException? configFileWriteFailure;

  /// When set, [configFileWrite] lands once it completes.
  Future<void>? configFileWriteHeld;

  /// Runs on every landed write with its path and text (before [configWrites] fires).
  ConfigFileWrite? onConfigFileWrite;

  /// Runs on every landed [configSet] (before [configWrites] fires). The fake stores nothing: a test that reads a value
  /// back after a write says here what jj lists then.
  ConfigSet? onConfigSet;

  @override
  Listenable get configWrites => _writes;

  @override
  Future<String?> appVersion() async => version;

  @override
  Future<String?> jjLibVersion() async => jjLib;

  @override
  Future<JjIdentity> identity({String? workspaceRoot}) async {
    identityReads.add(workspaceRoot);
    final ZanshinFfiException? failure = identityFailure;
    if (failure != null) {
      throw failure;
    }
    return identityAnswer;
  }

  @override
  Future<String?> chooseDirectory({required int viewId, String? initialDirectory, String? prompt}) async {
    pickerCalls.add('$viewId $initialDirectory $prompt');
    await pickerGate?.future;
    return pickerAnswers.isEmpty ? null : pickerAnswers.removeAt(0);
  }

  @override
  Future<void> revealInFinder(String path) async => revealed.add(path);

  @override
  Future<String?> configGet(String name, {String? workspaceRoot}) async {
    configGetReads.add('$name $workspaceRoot');
    final ZanshinFfiException? failure = configGetFailure;
    if (failure != null) {
      throw failure;
    }
    return configValues[name];
  }

  @override
  Future<List<ConfigEntry>> configList({required String name, String? workspaceRoot}) async => <ConfigEntry>[
    for (final ConfigEntry entry in configEntries[name] ?? const <ConfigEntry>[])
      if (workspaceRoot != null ||
          (entry.source != ConfigValueSource.repo && entry.source != ConfigValueSource.workspace))
        entry,
  ];

  @override
  Future<ConfigSetResult> configSet(ConfigScope scope, String name, String value, {String? workspaceRoot}) async {
    configCalls.add('set ${scope.name} $name $value');
    configCallRoots.add(workspaceRoot);
    if (configFailure case final ZanshinFfiException failure) {
      throw failure;
    }
    onConfigSet?.call(scope, name, value);
    _writes.fire();
    return ConfigSetResult(
      path: _configFile(scope, workspaceRoot),
      workingCopyAuthor: workingCopyAuthor,
      precondition: null,
    );
  }

  @override
  Future<void> configUnset(ConfigScope scope, String name, {String? workspaceRoot}) async {
    configCalls.add('unset ${scope.name} $name');
    configCallRoots.add(workspaceRoot);
    if (configFailure case final ZanshinFfiException failure) {
      throw failure;
    }
    final ConfigValueSource source = _source(scope);
    final List<ConfigEntry> entries = configEntries[name] ?? const <ConfigEntry>[];
    // As jj: the scope's file must hold the key.
    if (!entries.any((entry) => entry.source == source)) {
      throw ZanshinFfiException('jj.config_not_found', '"$name" doesn\'t exist');
    }
    configEntries[name] = <ConfigEntry>[...entries.where((entry) => entry.source != source)];
    _writes.fire();
  }

  @override
  Future<String> configPath(ConfigScope scope, {String? workspaceRoot}) async => _configFile(scope, workspaceRoot);

  @override
  Future<ConfigFileText> configFileRead(ConfigScope scope, {String? workspaceRoot}) async {
    if (configFileReadFailure case final ZanshinFfiException failure) {
      throw failure;
    }
    final String path = _configFile(scope, workspaceRoot);
    return ConfigFileText(path: path, text: configFileTexts[path] ?? '');
  }

  @override
  Future<void> configFileWrite(String path, String text, {String? workspaceRoot}) async {
    if (configFileWriteHeld case final Future<void> held) {
      await held;
    }
    if (configFileWriteFailure case final ZanshinFfiException failure) {
      throw failure;
    }
    configFileWrites.add('$path $text');
    configFileTexts[path] = text;
    onConfigFileWrite?.call(path, text);
    _writes.fire();
  }

  @override
  Stream<void> fileChanges(String path) => (fileChangeControllers[path] ??= StreamController<void>.broadcast()).stream;
}
