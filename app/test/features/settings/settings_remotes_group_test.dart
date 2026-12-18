// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart' show HeadLabel, tomlStringValue, trunkKey;
import 'package:zanshin/src/features/settings/settings_project_tab.dart' show SettingsProjectTab;
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/sync_island.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_bookmark_list.dart' show bookmarkLayout;
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/settings_rig.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

const _credential = Remote(name: 'mirror', url: 'https://ralph:tok@git.example.com/t.git', pushUrl: null);

/// jj's refusal of every command while the config has a broken template.
const _broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');

const _noRemotesYet = 'No remotes yet. Fetch and push need one.';
const _unreadable = 'The remotes could not be read';

void main() {
  setUpIconRegistry();

  test('scrubRemoteUrl hides everything between scheme:// and @, case-insensitively', () {
    expect(scrubRemoteUrl('https://ralph:tok@git.example.com/t.git'), 'https://•••@git.example.com/t.git');
    expect(scrubRemoteUrl('HTTPS://tok@h/x'), 'HTTPS://•••@h/x');
    expect(scrubRemoteUrl('https://u:p@ss@host/x.git'), 'https://•••@host/x.git', reason: 'an unencoded @');
    expect(scrubRemoteUrl('git@github.com:ralph/x.git'), 'git@github.com:ralph/x.git');
    expect(scrubRemoteUrl('https://github.com/a@b/x'), 'https://github.com/a@b/x', reason: 'an @ after the host');
  });

  test('remoteRefusal shows the message the bridge carries, the help by code', () {
    expect(
      remoteRefusal(
        const ZanshinFfiException('jj.remote_exists', "origin\nGit remote named 'origin' already exists"),
        'origin',
      ).message,
      "Git remote named 'origin' already exists",
    );
    expect(
      remoteRefusal(
        const ZanshinFfiException('jj.remote_not_found', "a b\nNo git remote named '\"a b\"'"),
        'x',
      ).message,
      "No git remote named '\"a b\"'",
    );
    final RemoteRefusal nonstandard = remoteRefusal(
      const ZanshinFfiException(
        'jj.remote_nonstandard_config',
        "old\nGit remote named 'old' has nonstandard configuration",
      ),
      'new',
    );
    expect(nonstandard.message, "Git remote named 'old' has nonstandard configuration");
    expect((nonstandard.help, nonstandard.name), (RemoteHelp.nonstandardConfig, 'old'));
    expect(
      remoteRefusal(const ZanshinFfiException('jj.remote_exists'), 'x').message,
      'jj.remote_exists',
      reason: 'a context without the message shows what came',
    );
    final RemoteRefusal reserved = remoteRefusal(
      const ZanshinFfiException('jj.invalid_input', "Git remote named 'git' is reserved for local Git repository"),
      'git',
    );
    expect(reserved.message, "Git remote named 'git' is reserved for local Git repository");
    expect(reserved.help, RemoteHelp.reservedName);
    expect(remoteRefusal(const ZanshinFfiException('jj.invalid_input', 'Invalid Git remote name'), 'a~').help, isNull);
    expect(remoteRefusal(const ZanshinFfiException('jj.other'), 'x').message, 'jj.other');
  });

  testWidgets('the list: name, scrubbed URL, push URL; Add remote… after; a credential shows nowhere', (tester) async {
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) => rig.reads.remoteList = <Remote>[
        const Remote(name: 'origin', url: 'git@github.com:ralph/myapp.git', pushUrl: null),
        const Remote(name: 'upstream', url: 'https://github.com/acme/x.git', pushUrl: 'git@github.com:ralph/x.git'),
        _credential,
      ],
    );

    expect(find.text('git@github.com:ralph/myapp.git', findRichText: true), findsOneWidget);
    expect(find.textContaining('git@github.com:ralph/x.git', findRichText: true), findsOneWidget);
    expect(find.text('https://•••@git.example.com/t.git', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel('mirror, https://•••@git.example.com/t.git'), findsOneWidget);
    expect(
      find.bySemanticsLabel('upstream, https://github.com/acme/x.git, push git@github.com:ralph/x.git'),
      findsOneWidget,
      reason: 'VoiceOver reads a push URL that differs',
    );
    expect(rig.id('settings-remote-add'), findsOneWidget);
    // Its tooltip says what Add remote does, over the command; not the row's label.
    final ZsTooltip addTip = tester.widget(
      find.ancestor(of: rig.id('settings-remote-add'), matching: find.byType(ZsTooltip)).first,
    );
    expect(addTip.message, 'Adds a repository under a name, to fetch from and push to.');
    expect(addTip.cmd, 'jj git remote add');
    expect(addTip.message, isNot(contains('Add remote')));
    expect(_texts(tester).where((text) => text.contains('tok')), isEmpty);
    expect(
      tester.widgetList<ZsTooltip>(find.byType(ZsTooltip)).where((tip) => tip.message.contains('tok')),
      isEmpty,
    );
    // The group's other rows follow.
    expect(
      tester.getRect(rig.id('settings-remote-add')).bottom,
      lessThanOrEqualTo(tester.getRect(rig.id('settings-git-fetch')).top),
    );
  });

  for (final (String name, ValueChanged<SettingsRig> configure) in <(String, ValueChanged<SettingsRig>)>[
    ('no remotes', (rig) => rig.reads.remoteList = <Remote>[]),
    ('no Git backend', (rig) => rig.reads.readError = const ZanshinFfiException('jj.not_a_git_repo')),
  ]) {
    testWidgets('$name: the empty row, then Add remote…; Fetch from and Push to say there are none', (tester) async {
      final SettingsRig rig = await _pump(tester, configure: configure);
      expect(find.text(_noRemotesYet), findsOneWidget);
      expect(find.text('No remotes'), findsNWidgets(2));
      expect(find.text(_unreadable), findsNothing);
      expect(rig.id('settings-remote-add'), findsOneWidget);
    });
  }

  testWidgets('remotes jj refuses to read: the three rows say so, until the graph loads again', (tester) async {
    final source = ScriptedGraphSource(respond: (_) => throw _broken);
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.model.init(source);
        rig.reads.readError = _broken;
      },
    );
    try {
      final Finder unreadable = find.text(_unreadable);
      expect(unreadable, findsNWidgets(3), reason: 'the list, Fetch from and Push to');
      expect(find.textContaining('No remotes'), findsNothing);

      rig.reads.readError = null;
      source.respond = bookmarkLayout;
      rig.model.retry();
      await rig.settle();
      expect(unreadable, findsNothing);
      expect(_shown(rig, 'settings-git-fetch', 'origin'), findsOneWidget);
      expect(_shown(rig, 'settings-git-push', 'upstream'), findsOneWidget);
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets('a configured remote is not called "not a remote" while jj refuses the remotes', (tester) async {
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.env.configEntries['git.fetch'] = _repoEntry('git.fetch', '"origin"');
        rig.reads.readError = _broken;
      },
    );
    expect(_shown(rig, 'settings-git-fetch', 'origin'), findsOneWidget);
    expect(find.text(_unreadable), findsNWidgets(2), reason: 'the list and Push to');
  });

  testWidgets('jj refuses only the default fetch remotes: the remotes and Push to show as ever', (tester) async {
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.env.configEntries['git.fetch'] = _repoEntry('git.fetch', '1');
        rig.reads.fetchDefaultError = const ZanshinFfiException('jj.config_error', 'Invalid type or value');
      },
    );
    expect(find.text(_unreadable), findsNothing);
    expect(find.textContaining('No remotes'), findsNothing);
    expect(rig.id('settings-remote-origin'), findsOneWidget);
    expect(_shown(rig, 'settings-git-push', 'upstream'), findsOneWidget);
  });

  for (final (String what, ValueChanged<SettingsRig> configure) in <(String, ValueChanged<SettingsRig>)>[
    (
      'the default push remotes',
      (rig) {
        rig.env.configEntries['git.push'] = _repoEntry('git.push', '1');
        rig.reads.pushDefaultError = const ZanshinFfiException('jj.config_error', 'Invalid type or value');
      },
    ),
    ("the remote's bookmarks", (rig) => rig.reads.remoteBookmarksError = _broken),
  ]) {
    testWidgets('jj refuses only $what: the remotes and Fetch from show as ever', (tester) async {
      final SettingsRig rig = await _pump(tester, configure: configure);
      expect(find.text(_unreadable), findsNothing);
      expect(find.textContaining('No remotes'), findsNothing);
      expect(rig.id('settings-remote-origin'), findsOneWidget);
      expect(_shown(rig, 'settings-git-fetch', 'origin'), findsOneWidget);
    });
  }

  testWidgets('remotes read before stay when jj refuses the next read; a name not among them is not judged', (
    tester,
  ) async {
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.env.configEntries['git.fetch'] = _repoEntry('git.fetch', '"fork"');
        rig.model.init(source);
      },
    );
    try {
      expect(_shown(rig, 'settings-git-fetch', 'fork — not a remote'), findsOneWidget);
      rig.reads.readError = _broken;
      source.emitOperation('op2');
      await rig.settle();
      expect(rig.id('settings-remote-origin'), findsOneWidget);
      expect(_shown(rig, 'settings-git-push', 'upstream'), findsOneWidget);
      expect(_shown(rig, 'settings-git-fetch', 'fork'), findsOneWidget);
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets('before the first answer no row claims anything about the remotes', (tester) async {
    final gate = Completer<void>();
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.env.configEntries['git.fetch'] = _repoEntry('git.fetch', '"origin"');
        rig.reads.remotesGate = gate;
      },
    );
    expect(_shown(rig, 'settings-git-fetch', 'origin'), findsOneWidget);
    expect(find.textContaining('No remotes'), findsNothing);
    expect(find.text(_unreadable), findsNothing);

    gate.complete();
    await rig.settle();
    expect(rig.id('settings-remote-origin'), findsOneWidget);
    expect(_shown(rig, 'settings-git-push', 'upstream'), findsOneWidget);
  });

  testWidgets('remotes without a default: both selects show — and offer them; a pick enables Fetch', (tester) async {
    final FakeRemoteSync sync = _noDefaultSync();
    final SettingsRig rig = await _pump(tester, sync: sync, configure: _noDefault);
    rig.env.onConfigSet = (_, name, value) {
      rig.env.configEntries[name] = _repoEntry(name, value);
      sync.fetchRemoteNames = <String>['mirror'];
      rig.reads.fetchDefault = <String>['mirror'];
    };
    for (final id in <String>['settings-git-fetch', 'settings-git-push']) {
      expect(_shown(rig, id, '—'), findsOneWidget, reason: id);
    }
    expect(find.textContaining('No remotes'), findsNothing);

    await rig.tap('settings-git-fetch');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('fork'), findsNWidgets(2), reason: 'its row and the option');
    await tester.tap(find.text('mirror').last);
    // The picked row blinks before the menu closes and reports it.
    await tester.pump(const Duration(milliseconds: 500));
    await rig.settle();
    expect(rig.calls, <String>['set repo git.fetch "mirror"'], reason: 'jj would store a bare `1` as a number');
    expect(_shown(rig, 'settings-git-fetch', 'mirror'), findsOneWidget);

    await rig.tap('settings-trunk');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('main@mirror'), findsOneWidget, reason: "Trunk offers the picked remote's bookmarks");

    await _expectFetchesFrom(tester, rig, 'mirror');
  });

  testWidgets('a picked default push remote is named by Push', (tester) async {
    final FakeRemoteSync sync = _noDefaultSync();
    final SettingsRig rig = await _pump(tester, sync: sync, configure: _noDefault);
    rig.env.onConfigSet = (_, name, value) {
      rig.env.configEntries[name] = _repoEntry(name, value);
      sync.pushRemoteNames = <String>['mirror'];
    };
    await rig.tap('settings-git-push');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('mirror').last);
    // The picked row blinks before the menu closes and reports it.
    await tester.pump(const Duration(milliseconds: 500));
    await rig.settle();
    expect(rig.calls, <String>['set repo git.push "mirror"']);

    await tester.pumpWidget(shellHost(SyncIsland(onReload: null, sync: rig.sync)));
    expect(
      tester.getSemantics(rig.id('sync-push')),
      isSemantics(isEnabled: true, tooltip: 'Choose what to push to mirror\njj git push'),
    );
  });

  for (final (String name, String pattern) in const <(String, String)>[
    ('c++', '"c++"'),
    ('fork|origin', '"fork|origin"'),
    ('{fork}', 'exact:"{fork}"'),
  ]) {
    testWidgets('a pick of the remote $name writes the pattern of that remote alone, and the row shows its name', (
      tester,
    ) async {
      final SettingsRig rig = await _pump(
        tester,
        configure: (rig) => rig.reads.remoteList = <Remote>[
          for (final remote in <String>['origin', name])
            Remote(name: remote, url: 'https://e.com/x.git', pushUrl: null),
        ],
      );
      rig.env.onConfigSet = (_, key, value) => rig.env.configEntries[key] = _repoEntry(key, value);
      await rig.tap('settings-git-push');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(name).last);
      // The picked row blinks before the menu closes and reports it.
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      expect(tomlStringValue(rig.env.configEntries['git.push']!.single.value), pattern);
      expect(_shown(rig, 'settings-git-push', name), findsOneWidget);
      expect(find.textContaining('not a remote'), findsNothing);
    });
  }

  testWidgets('a default that is an expression shows as it is, not as the remote of that name', (tester) async {
    await _pump(
      tester,
      configure: (rig) {
        rig.reads.remoteList = <Remote>[
          for (final remote in <String>['fork', 'origin', 'fork|origin'])
            Remote(name: remote, url: 'https://e.com/x.git', pushUrl: null),
        ];
        rig.env.configEntries['git.push'] = _repoEntry('git.push', '"fork|origin"');
      },
    );
    expect(find.text('"fork|origin"'), findsOneWidget, reason: 'jj pushes to fork and origin');
  });

  testWidgets('a saved config file that names the default remote enables Fetch', (tester) async {
    final FakeRemoteSync sync = _noDefaultSync();
    final SettingsRig rig = await _pump(tester, sync: sync, configure: _noDefault);
    rig.env.onConfigFileWrite = (_, _) => sync.fetchRemoteNames = <String>['mirror'];
    rig.state.show(SettingsTarget.projectConfigFile);
    await rig.settle();
    await tester.enterText(find.byType(EditableText), 'git.fetch = "mirror"\n');
    await rig.settle();
    await rig.tap('settings-config-save');
    expect(rig.env.configFileWrites, hasLength(1));
    // "✓ Saved" goes.
    await tester.pump(const Duration(seconds: 2));

    await _expectFetchesFrom(tester, rig, 'mirror');
  });

  testWidgets('Add issues the verb with its command; the row appears; the sync reads the remotes again', (
    tester,
  ) async {
    final sync = FakeRemoteSync()..names = <String>[];
    final SettingsRig rig = await _pump(tester, sync: sync);
    expect(rig.sync!.hasRemote, isFalse);

    await rig.tap('settings-remote-add');
    expect(rig.command, "jj git remote add '<name>' '<url>'");
    expect(_run(tester).onPressed, isNull, reason: 'off until name and URL');
    await rig.type('Name', 'fork');
    await rig.type('URL', 'https://github.com/ralph/x.git');
    await rig.type('Push URL', 'git@github.com:ralph/x.git');
    expect(rig.command, 'jj git remote add fork https://github.com/ralph/x.git --push-url git@github.com:ralph/x.git');

    sync.names = <String>['fork'];
    await rig.run();
    expect(rig.reads.verbs, <String>['add fork https://github.com/ralph/x.git git@github.com:ralph/x.git']);
    expect(rig.id('settings-remote-form'), findsNothing);
    expect(rig.id('settings-remote-fork'), findsOneWidget);
    final bool hasRemoteAfterRun = rig.sync!.hasRemote;
    expect(hasRemoteAfterRun, isTrue, reason: 'the project window sync re-read the remotes');
  });

  testWidgets('a remote added outside the app shows in the list and the sync once the graph lands at a new operation', (
    tester,
  ) async {
    final sync = FakeRemoteSync()
      ..fetchRemoteNames = <String>[]
      ..pushRemoteNames = <String>[]
      ..names = <String>[];
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final SettingsRig rig = await _pump(
      tester,
      sync: sync,
      configure: (rig) {
        rig.model.init(source);
        rig.reads
          ..remoteList = <Remote>[]
          ..fetchDefault = const <String>[];
      },
    );
    try {
      expect(find.text('No remotes yet. Fetch and push need one.'), findsOneWidget);
      expect(rig.sync!.hasRemote, isFalse);

      // `jj git remote add` in a terminal: a new operation, which the graph reloads at.
      rig.reads
        ..remoteList = <Remote>[const Remote(name: 'origin', url: 'git@github.com:ralph/myapp.git', pushUrl: null)]
        ..fetchDefault = const <String>['origin'];
      sync
        ..fetchRemoteNames = <String>['origin']
        ..pushRemoteNames = <String>['origin']
        ..names = <String>['origin'];
      source
        ..respond = ((request) => bookmarkLayout(request, op: 'op2'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await rig.settle();
      expect(rig.id('settings-remote-origin'), findsOneWidget);
      final bool hasRemoteAfterOperation = rig.sync!.hasRemote;
      expect(hasRemoteAfterOperation, isTrue);
      expect(rig.reads.verbs, isEmpty, reason: 'no verb ran');

      // A graph no longer bound is no longer followed.
      rig.graph.value = null;
      rig.reads.remoteList = <Remote>[];
      source
        ..respond = ((request) => bookmarkLayout(request, op: 'op3'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await rig.settle();
      expect(rig.id('settings-remote-origin'), findsOneWidget);
    } finally {
      // Its minute tick is a timer, which must be gone before the test's end.
      rig.model.dispose();
    }
  });

  testWidgets('remotes refused while the graph could not load show once it loads, at whatever operation', (
    tester,
  ) async {
    const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
    final source = ScriptedGraphSource(respond: (_) => throw broken);
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.model.init(source);
        rig.reads.readError = broken;
      },
    );
    try {
      expect(rig.id('settings-remote-origin'), findsNothing);

      // The file is repaired in an editor, then Retry: no operation is written.
      rig.reads.readError = null;
      source.respond = bookmarkLayout;
      rig.model.retry();
      await rig.settle();
      expect(rig.id('settings-remote-origin'), findsOneWidget);
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets('a closed Settings window no longer follows the graph', (tester) async {
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final SettingsRig rig = await _pump(tester, configure: (rig) => rig.model.init(source));
    try {
      final int before = rig.reads.remotesReads;
      source
        ..respond = ((request) => bookmarkLayout(request, op: 'op2'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await rig.settle();
      expect(rig.reads.remotesReads, before + 1, reason: 'while open, a new operation re-reads the remotes');

      await tester.pumpWidget(const SizedBox());
      source
        ..respond = ((request) => bookmarkLayout(request, op: 'op3'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await rig.settle();
      expect(rig.reads.remotesReads, before + 1, reason: 'the graph is still bound, the window is gone');
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets("a taken name: the form stays, jj's text under the command; the next edit clears it", (tester) async {
    final SettingsRig rig = await _pump(tester);
    rig.reads.verbError = const ZanshinFfiException(
      'jj.remote_exists',
      "origin\nGit remote named 'origin' already exists",
    );

    await rig.tap('settings-remote-add');
    await rig.type('Name', 'origin');
    await rig.type('URL', 'https://github.com/jj-vcs/jj.git');
    await rig.run();

    expect(rig.id('settings-remote-form'), findsOneWidget);
    final Finder takenName = find.text("Git remote named 'origin' already exists");
    expect(takenName, findsOneWidget);
    await rig.type('Name', 'origin2');
    expect(takenName, findsNothing);
  });

  testWidgets('the reserved name: jj-lib\'s reason and the help sentence', (tester) async {
    final SettingsRig rig = await _pump(tester);
    rig.reads.verbError = const ZanshinFfiException(
      'jj.invalid_input',
      "Git remote named 'git' is reserved for local Git repository",
    );
    await rig.tap('settings-remote-add');
    await rig.type('Name', 'git');
    await rig.type('URL', 'https://x/y.git');
    await rig.run();

    expect(find.text("Git remote named 'git' is reserved for local Git repository"), findsOneWidget);
    expect(
      find.text('jj uses the name git for the repository on disk. Choose another name.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets("Add's duplicate URL warning shows under the new row with jj's hint until the next verb", (tester) async {
    final SettingsRig rig = await _pump(tester);
    rig.reads.addWarnings = const <ZanshinWarning>[
      ZanshinWarning(code: ZanshinWarningCode.remoteUrlDuplicate, message: 'Remote origin already uses the same URL.'),
    ];
    await rig.tap('settings-remote-add');
    await rig.type('Name', 'dup');
    await rig.type('URL', 'git@github.com:ralph/myapp.git');
    await rig.run();

    expect(
      find.text(
        'Remote origin already uses the same URL. If this was a mistake, run `jj git remote remove dup`.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await rig.menu('dup', 'rename');
    expect(find.textContaining('already uses the same URL', findRichText: true), findsNothing);
  });

  testWidgets('Rename selects the name; off until it differs; runs and renames the row; not found is verbatim', (
    tester,
  ) async {
    final SettingsRig rig = await _pump(tester);
    await rig.menu('upstream', 'rename');
    final EditableText field = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(field.controller.text, 'upstream');
    expect(field.controller.selection, const TextSelection(baseOffset: 0, extentOffset: 8));
    expect(_run(tester).onPressed, isNull);
    expect(rig.command, 'jj git remote rename upstream upstream');

    await rig.type('New name', 'fork');
    expect(rig.command, 'jj git remote rename upstream fork');
    expect(find.text('Its remote bookmarks follow: main@upstream becomes main@fork.'), findsOneWidget);
    await rig.run();
    expect(rig.reads.verbs, <String>['rename upstream fork']);
    expect(rig.id('settings-remote-fork'), findsOneWidget);

    rig.reads.verbError = const ZanshinFfiException('jj.remote_not_found', "fork\nNo git remote named 'fork'");
    await rig.menu('fork', 'rename');
    await rig.type('New name', 'x');
    await rig.run();
    expect(find.text("No git remote named 'fork'"), findsOneWidget);
  });

  testWidgets('Rename and Remove name the bookmarks of a remote that jj quotes without quotes', (tester) async {
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) => rig.reads.remoteList = const <Remote>[
        Remote(name: 'up--stream', url: 'https://x.invalid/a.git', pushUrl: null),
      ],
    );
    await rig.menu('up--stream', 'remove');
    expect(find.textContaining('(main@up--stream and the rest)', findRichText: true), findsOneWidget);
    await rig.answer('Cancel');
    await rig.menu('up--stream', 'rename');
    await rig.type('New name', 'my--fork');
    expect(find.text('Its remote bookmarks follow: main@up--stream becomes main@my--fork.'), findsOneWidget);
  });

  testWidgets('Set URL sends only the changed side; a credential URL starts empty under its scrubbed placeholder', (
    tester,
  ) async {
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) => rig.reads.remoteList = <Remote>[...rig.reads.remoteList, _credential],
    );
    await rig.menu('upstream', 'set-url');
    expect(_run(tester).onPressed, isNull, reason: 'nothing changes');
    await rig.type('Push URL', 'git@github.com:ralph/x.git');
    expect(rig.command, 'jj git remote set-url upstream --push git@github.com:ralph/x.git');
    await rig.run();
    expect(rig.reads.verbs, <String>['set-url upstream null git@github.com:ralph/x.git']);

    await rig.menu('mirror', 'set-url');
    final ZsTextField url = tester.widget<ZsTextField>(find.byType(ZsTextField).first);
    expect(url.controller!.text, isEmpty);
    expect(url.placeholder, 'https://•••@git.example.com/t.git');
    expect(find.text('Holds a credential, so it stays hidden. Type a new URL to replace it.'), findsOneWidget);
    await rig.type('URL', 'https://ralph:new@git.example.com/t.git');
    expect(rig.command, "jj git remote set-url mirror 'https://•••@git.example.com/t.git'");
    expect(_texts(tester).where((text) => text.contains('tok')), isEmpty);
  });

  testWidgets('Esc cancels the form and returns focus to the row\'s •••', (tester) async {
    final SettingsRig rig = await _pump(tester);
    await rig.menu('origin', 'rename');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await rig.settle();
    expect(rig.id('settings-remote-form'), findsNothing);
    expect(rig.reads.verbs, isEmpty);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'remote origin more');
  });

  testWidgets('Remove asks on the window first; Cancel changes nothing; confirm removes the row', (tester) async {
    final SettingsRig rig = await _pump(tester);
    await rig.menu('upstream', 'remove');
    final Finder removeTitle = find.text('Remove upstream?');
    expect(removeTitle, findsOneWidget);
    expect(find.text('jj git remote remove upstream'), findsOneWidget);

    await rig.answer('Cancel');
    expect(removeTitle, findsNothing);
    expect(rig.reads.verbs, isEmpty);

    await rig.menu('upstream', 'remove');
    await rig.answer('Remove remote');
    final List<String> verbsAfterRemove = rig.reads.verbs;
    expect(verbsAfterRemove, <String>['remove upstream']);
    expect(rig.id('settings-remote-upstream'), findsNothing);
  });

  testWidgets('a refused remove shows jj\'s text and the help under the row', (tester) async {
    final SettingsRig rig = await _pump(tester);
    rig.reads.verbError = const ZanshinFfiException(
      'jj.remote_nonstandard_config',
      "upstream\nGit remote named 'upstream' has nonstandard configuration",
    );
    await rig.menu('upstream', 'remove');
    await rig.answer('Remove remote');

    expect(find.text("Git remote named 'upstream' has nonstandard configuration"), findsOneWidget);
    expect(find.textContaining('git remote remove upstream removes it.', findRichText: true), findsOneWidget);
    expect(rig.id('settings-remote-upstream'), findsOneWidget);
  });

  testWidgets(
    "a refused remove with a diagram of jj's: the marker stands under the part it marks, the live region says "
    'the reason in words',
    (tester) async {
      final SettingsRig rig = await _pump(tester);
      rig.reads.verbError = ZanshinFfiException('jj.config_error', wideJjError);
      await rig.menu('upstream', 'remove');
      await rig.answer('Remove remote');

      expectWideJjError(tester, find.byType(SettingsProjectTab));
      expect(find.semantics.byLabel(wideJjErrorSpoken), isSemantics(isLiveRegion: true));
    },
  );

  testWidgets('a closed handle ends the project reads quietly', (tester) async {
    final SettingsRig rig = await _pump(tester, configure: (rig) => rig.reads.readError = RepoHandleClosedError());
    expect(rig.reads.remotesReads, greaterThan(0));
    expect(rig.id('settings-remote-upstream'), findsNothing);
  });

  testWidgets('a closed handle: a remove notes nothing, a revset check finds no error', (tester) async {
    final SettingsRig rig = await _pump(tester);
    rig.reads.verbError = RepoHandleClosedError();
    await rig.menu('upstream', 'remove');
    await rig.answer('Remove remote');
    expect(find.textContaining('RepoHandle'), findsNothing);
    expect(rig.id('settings-remote-upstream'), findsOneWidget);

    rig.reads.readError = RepoHandleClosedError();
    final SettingsViewModel vm = tester.widget<SettingsProjectTab>(find.byType(SettingsProjectTab)).vm;
    expect(await vm.revsetError('main'), isNull);
    final RevsetCount? count = vm.immutableCount;
    final List<HeadLabel>? labels = vm.immutableHeadLabels;
    await vm.recountImmutable();
    expect(vm.immutableCount, same(count), reason: 'a closed count read keeps what shows');
    expect(vm.immutableHeadLabels, same(labels));

    // The count is read, then the handle closes before the heads are.
    rig.reads
      ..readError = null
      ..membersError = RepoHandleClosedError();
    await vm.recountImmutable();
    expect(vm.immutableHeadLabels, same(labels), reason: 'a closed heads read keeps what shows');
  });

  testWidgets('↩ runs the form; ↩ while the verb is off issues nothing', (tester) async {
    final SettingsRig rig = await _pump(tester);
    await rig.tap('settings-remote-add');
    await rig.type('Name', 'fork');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await rig.settle();
    expect(rig.reads.verbs, isEmpty, reason: 'no URL yet');

    await rig.type('URL', 'https://x/y.git');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await rig.settle();
    final List<String> verbsAfterUrl = rig.reads.verbs;
    expect(verbsAfterUrl, <String>['add fork https://x/y.git null']);
  });

  testWidgets('↩ on a focused Cancel runs the gold verb, not Cancel', (tester) async {
    final SettingsRig rig = await _pump(tester);
    await rig.tap('settings-remote-add');
    await rig.type('Name', 'fork');
    await rig.type('URL', 'https://x/y.git');
    await tabTo(tester, 'settings-remote-cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await rig.settle();
    expect(rig.reads.verbs, <String>['add fork https://x/y.git null']);
  });

  testWidgets('↩ on a focused Cancel does nothing while the verb is off or runs', (tester) async {
    final SettingsRig rig = await _pump(tester);
    await rig.tap('settings-remote-add');
    await rig.type('Name', 'fork');
    await tabTo(tester, 'settings-remote-cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle();
    expect(rig.reads.verbs, isEmpty, reason: 'no URL yet');
    expect(rig.id('settings-remote-form'), findsOneWidget, reason: 'Cancel did not run');

    rig.reads.verbGate = Completer<void>();
    await rig.type('URL', 'https://x/y.git');
    await rig.tap('settings-remote-run');
    await tabTo(tester, 'settings-remote-cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await rig.settle();
    expect(rig.reads.verbs, hasLength(1), reason: 'the running verb is not run again');
    expect(rig.id('settings-remote-form'), findsOneWidget, reason: 'Cancel did not run');
    rig.reads.verbGate!.complete();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await rig.settle();
  });

  testWidgets('a rename re-reads the trunk alias and recounts the immutable commits', (tester) async {
    final SettingsRig rig = await _pump(tester);
    expect(find.text('14'), findsOneWidget);
    rig.env.configEntries[trunkKey] = <ConfigEntry>[
      const ConfigEntry(
        name: trunkKey,
        value: '"main@fork"',
        source: ConfigValueSource.repo,
        path: null,
        overridden: false,
      ),
    ];
    rig.reads.count = const RevsetCount(n: 20, capped: false, error: null);

    await rig.menu('upstream', 'rename');
    await rig.type('New name', 'fork');
    await rig.run();

    expect(find.descendant(of: rig.id('settings-trunk'), matching: find.text('main@fork')), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
  });

  testWidgets('an open form keeps its text when the remote above it goes', (tester) async {
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final SettingsRig rig = await _pump(tester, configure: (rig) => rig.model.init(source));
    try {
      await rig.menu('upstream', 'set-url');
      await rig.type('Push URL', 'git@github.com:ralph/x.git');

      // `jj git remote remove origin` in a terminal.
      rig.reads.remoteList = <Remote>[
        for (final Remote remote in rig.reads.remoteList)
          if (remote.name != 'origin') remote,
      ];
      source.emitOperation('op2');
      await rig.settle();

      expect(rig.id('settings-remote-origin'), findsNothing);
      expect(rig.command, 'jj git remote set-url upstream --push git@github.com:ralph/x.git');
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets('a landed rename closes its form while the recount still runs; the old name opens no form', (
    tester,
  ) async {
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final SettingsRig rig = await _pump(tester, configure: (rig) => rig.model.init(source));
    try {
      await rig.menu('upstream', 'rename');
      await rig.type('New name', 'fork');
      // The recount after the re-read waits, so the page rebuilds with the renamed list before the verb returns.
      rig.reads.countGate = Completer<void>();
      await rig.run();
      expect(rig.id('settings-remote-fork'), findsOneWidget);
      rig.reads.countGate!.complete();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await rig.settle();
      expect(rig.id('settings-remote-form'), findsNothing);

      // `jj git remote add upstream …` in a terminal.
      rig.reads.remoteList = <Remote>[
        ...rig.reads.remoteList,
        const Remote(name: 'upstream', url: 'https://github.com/acme/myapp.git', pushUrl: null),
      ];
      source.emitOperation('op2');
      await rig.settle();
      expect(rig.id('settings-remote-upstream'), findsOneWidget);
      expect(rig.id('settings-remote-form'), findsNothing);
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets('a form whose remote another window removes closes, and the empty list says so', (tester) async {
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) {
        rig.model.init(source);
        rig.reads.remoteList = <Remote>[rig.reads.remoteList.first];
      },
    );
    try {
      await rig.menu('origin', 'rename');
      expect(rig.id('settings-remote-form'), findsOneWidget);

      rig.reads.remoteList = <Remote>[];
      source.emitOperation('op2');
      await rig.settle();
      expect(rig.id('settings-remote-form'), findsNothing);
      expect(find.text('No remotes yet. Fetch and push need one.'), findsOneWidget);
    } finally {
      rig.model.dispose();
    }
  });

  testWidgets('a project switch while a verb runs drops its results', (tester) async {
    final sync = FakeRemoteSync()..names = <String>[];
    final SettingsRig rig = await _pump(tester, sync: sync);
    rig.reads.verbGate = Completer<void>();
    await rig.tap('settings-remote-add');
    await rig.type('Name', 'fork');
    await rig.type('URL', 'https://x/y.git');
    await rig.tap('settings-remote-run');

    await tester.runAsync(rig.session.closeProject);
    await rig.settle();
    sync.names = <String>['fork'];
    rig.reads.verbGate!.complete();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await rig.settle();

    final SettingsViewModel vm = rig.content.viewModel;
    expect(rig.reads.verbs, hasLength(1));
    expect(vm.remoteList, isEmpty, reason: "the old project's remotes stay out");
    expect(vm.remoteNotes, isEmpty);
    expect(rig.sync!.hasRemote, isFalse, reason: 'no sync reload for the old project');
  });

  testWidgets('a refusal that arrives after the project was left says nothing about the next one', (tester) async {
    final gate = Completer<void>();
    final SettingsRig rig = await _pump(tester, configure: (rig) => rig.reads.remotesGate = gate);
    await tester.runAsync(rig.session.closeProject);
    await rig.settle();
    rig.reads.readError = _broken;
    gate.complete();
    await rig.settle();
    expect(rig.content.viewModel.remotesRead, isNull);
  });

  testWidgets('a Fetch from naming a remote no longer there reads "— not a remote"', (tester) async {
    final SettingsRig rig = await _pump(
      tester,
      configure: (rig) => rig.env.configEntries['git.fetch'] = <ConfigEntry>[
        const ConfigEntry(
          name: 'git.fetch',
          value: '"gone"',
          source: ConfigValueSource.repo,
          path: null,
          overridden: false,
        ),
      ],
    );
    expect(
      find.descendant(of: rig.id('settings-git-fetch'), matching: find.text('gone — not a remote')),
      findsOneWidget,
    );
  });
}

extension on SettingsRig {
  String get command =>
      tester.widget<Text>(find.descendant(of: id('settings-remote-command'), matching: find.byType(Text))).data!;

  /// Picks [item] (`rename`, `set-url`, `remove`) from [remote]'s ••• menu.
  Future<void> menu(String remote, String item) async {
    await tap('settings-remote-more-$remote');
    await tester.pumpAndSettle();
    await tester.tap(id('settings-remote-$item-$remote'));
    // The picked row blinks (a timer) before the menu closes and reports it.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  /// Taps the Remove sheet's [button] and lets the sheet leave and the verb land.
  Future<void> answer(String button) async {
    await tester.tap(find.text(button).last);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }

  Future<void> type(String label, String text) async {
    await tester.enterText(
      // The field beside its label on the form's 72 px column.
      find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
        matching: find.byType(EditableText),
      ),
      text,
    );
    await settle();
  }

  Future<void> run() async {
    await tap('settings-remote-run');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await settle();
  }
}

extension on ScriptedGraphSource {
  /// The graph lands at the operation [op], as after a jj command in a terminal: the Settings window reads the remotes
  /// again.
  void emitOperation(String op) => this
    ..respond = ((request) => bookmarkLayout(request, op: op))
    ..emit(const OpHeadsChangedEvent(0, <String>[]));
}

/// The rig on Settings › Project with a project window sync over [sync] (no remotes until a test names some).
Future<SettingsRig> _pump(
  WidgetTester tester, {
  FakeRemoteSync? sync,
  ValueChanged<SettingsRig>? configure,
}) async {
  final rig = SettingsRig(tester);
  configure?.call(rig);
  if (sync != null) {
    final toasts = ShellToasts();
    final model = SyncModel(
      sync: sync,
      graph: rig.model,
      toasts: toasts,
      pollSetting: () => RemotePollSetting.off,
    );
    rig.sync = model;
    addTearDown(toasts.dispose);
  }
  await rig.pump(target: SettingsTarget.project);
  if (rig.sync case final SyncModel model) {
    addTearDown(model.dispose);
  }
  return rig;
}

/// The effective entry of [name] in the repo config, [value] as TOML.
List<ConfigEntry> _repoEntry(String name, String value) => <ConfigEntry>[
  ConfigEntry(name: name, value: value, source: ConfigValueSource.repo, path: null, overridden: false),
];

/// [text] in the select [id].
Finder _shown(SettingsRig rig, String id, String text) => find.descendant(of: rig.id(id), matching: find.text(text));

/// The rig's project has two remotes and no default among them.
void _noDefault(SettingsRig rig) => rig.reads.remoteList = <Remote>[
  const Remote(name: 'fork', url: 'https://github.com/ralph/x.git', pushUrl: null),
  const Remote(name: 'mirror', url: 'https://git.example.com/x.git', pushUrl: null),
];

/// The project window's reads of [_noDefault]'s project.
FakeRemoteSync _noDefaultSync() => FakeRemoteSync()
  ..fetchRemoteNames = <String>[]
  ..pushRemoteNames = <String>[]
  ..names = <String>['fork', 'mirror'];

/// Shows the project window's island in place of the Settings window: its Fetch is enabled and names [remote].
Future<void> _expectFetchesFrom(WidgetTester tester, SettingsRig rig, String remote) async {
  await tester.pumpWidget(shellHost(SyncIsland(onReload: null, sync: rig.sync)));
  expect(
    tester.getSemantics(rig.id('sync-fetch')),
    isSemantics(
      isEnabled: true,
      hint: '',
      tooltip: 'Downloads new commits and bookmarks from $remote; your own changes stay as they are.\njj git fetch',
    ),
  );
}

/// The remote form's Run button.
ZsButton _run(WidgetTester tester) =>
    tester.widget<ZsButton>(find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'settings-remote-run'));

/// Every text on screen, rich text included.
List<String> _texts(WidgetTester tester) => <String>[
  for (final RichText text in tester.widgetList<RichText>(find.byType(RichText))) text.text.toPlainText(),
  for (final EditableText field in tester.widgetList<EditableText>(find.byType(EditableText))) field.controller.text,
];
