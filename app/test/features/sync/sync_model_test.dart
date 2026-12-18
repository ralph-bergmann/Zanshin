// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLoad;
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/leave_operation.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_bookmark_list.dart' show bookmarkLayout;
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/push_repo.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/toast_lines.dart';

/// A sync model over a fake port, a graph view model and a toast queue; [setting] is the project's poll interval.
class _Rig {
  _Rig({
    RemotePollSetting setting = RemotePollSetting.fiveMinutes,
    ValueSetter<FakeRemoteSync>? configure,
    ProjectRefresh? refresh,
    FakeRemoteSync? sync,
  }) : setting = ValueNotifier(setting),
       sync = sync ?? FakeRemoteSync() {
    configure?.call(this.sync);
    _rigs.add(this);
    model = SyncModel(
      sync: this.sync,
      graph: graph,
      toasts: toasts,
      pollSetting: () => this.setting.value,
      pollChanged: this.setting,
      syncing: <T>(run) async {
        syncs++;
        try {
          return await run();
        } finally {
          syncs--;
        }
      },
      refresh: refresh,
      leaving: leaving,
    );
  }

  final FakeRemoteSync sync;
  final graph = _Graph();
  final toasts = ShellToasts();
  final ValueNotifier<RemotePollSetting> setting;

  /// The project session's leaving signal.
  final leaving = ValueNotifier<int>(0);
  late final SyncModel model;

  /// The runs inside the syncing dot.
  var syncs = 0;

  var _left = false;

  /// The project is left: its toasts and the model go as its scope takes them, the messages stay.
  void leave() {
    _left = true;
    toasts.leave();
    model.dispose();
  }

  void dispose() {
    if (!_left) {
      model.dispose();
    }
    graph.dispose();
    toasts.dispose();
    setting.dispose();
    leaving.dispose();
  }
}

/// A graph view model whose `undoOperation` is recorded and answers [undoAnswer].
class _Graph extends GraphViewModel {
  final undos = <(String, GraphLoggedOperation)>[];

  /// How many operations each of [undos] takes back.
  final undoSteps = <int>[];
  GraphActionResult undoAnswer = const GraphActionRefused(ZanshinFfiException('jj.demo'));

  @override
  Future<GraphActionResult> undoOperation(String head, GraphLoggedOperation of, {int steps = 1}) async {
    undos.add((head, of));
    undoSteps.add(steps);
    return undoAnswer;
  }
}

final _rigs = <_Rig>[];

void main() {
  setUpIconRegistry();

  test('requests that differ only in their track lists are not equal', () {
    const base = PushRequest(mode: PushMode.custom, bookmarks: <String>['x'], tags: <String>['v'], dryRun: true);
    const bookmarks = PushRequest(
      mode: PushMode.custom,
      bookmarks: <String>['x'],
      tags: <String>['v'],
      dryRun: true,
      trackBookmarks: <String>['x@origin'],
    );
    const tags = PushRequest(
      mode: PushMode.custom,
      bookmarks: <String>['x'],
      tags: <String>['v'],
      dryRun: true,
      trackTags: <String>['v@origin'],
    );
    expect(bookmarks, isNot(base));
    expect(tags, isNot(base));
    expect(tags, isNot(bookmarks));
    final PushRequest same = base.dryRunTracking(bookmarks: <String>['x@origin'], tags: const <String>[]);
    expect(same, bookmarks);
    expect(same.hashCode, bookmarks.hashCode);
  });

  group('fetch', () {
    _rigTest('runs once with the default remotes; busy and syncing until the result; then the toast', (
      tester,
    ) async {
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      expect(rig.model.canFetch, isTrue);
      rig.sync
        ..fetchGate = Completer<void>()
        ..fetchAnswer = () => fetchResult(bookmarks: <String>['main', 'x']);

      final Future<void> fetch = rig.model.fetch();
      await tester.pump();
      expect(rig.sync.log, <String>['fetch'], reason: 'one call, no remote passed (DefaultFetchRemotes)');
      expect(rig.model.fetching, isTrue);
      expect(rig.syncs, 1, reason: 'the dot reads syncing');
      rig.sync.emitProgress(const ProgressEvent(1, 'fetch', 0.4, ''));
      await tester.pump();
      expect(rig.model.fetchProgress, 0.4);

      rig.sync.fetchGate!.complete();
      await fetch;
      final bool fetchingAfterResult = rig.model.fetching;
      expect(fetchingAfterResult, isFalse);
      expect(rig.syncs, 0);
      expect(rig.toasts.current?.tone, ZsToastTone.success);
      expect(await _toastText(tester, rig.toasts), 'Fetched from origin · 2 bookmarks changed');
    });

    _rigTest("a fetch that changed nothing says jj's \"Nothing changed.\"", (tester) async {
      final rig = _Rig();
      await tester.pump();
      await rig.model.fetch();
      expect(await _toastText(tester, rig.toasts), 'Nothing changed.');
    });

    _rigTest("a fetched toast with jj's warning counts in the badge; one without does not", (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.fetchAnswer = () => fetchResult(
        bookmarks: <String>['main'],
        warnings: const <ZanshinWarning>[
          ZanshinWarning(code: ZanshinWarningCode.gitImportFailed, message: 'Failed to import some Git refs'),
        ],
      );
      await rig.model.fetch();
      expect(rig.toasts.current?.tone, ZsToastTone.warn);
      expect(rig.toasts.current?.warned, isTrue);

      final quiet = _Rig();
      await tester.pump();
      await quiet.model.fetch();
      expect(quiet.toasts.current?.warned, isFalse);
    });

    _rigTest("a fetched toast paints every line of jj's conflict list, the list in mono", (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.fetchAnswer = () => fetchResult(
        bookmarks: <String>['main'],
        warnings: const <ZanshinWarning>[_conflictsWarning],
      );
      await rig.model.fetch();
      expect(
        await _toastText(tester, rig.toasts),
        'Fetched from origin · 1 bookmark changed · ${_conflictsWarning.message}',
      );
      _expectWarningPainted(tester, _conflictsWarning);
    });

    _rigTest('a fetched toast shows a warning of one line that is wider than the toast whole', (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.fetchAnswer = () => fetchResult(
        bookmarks: <String>['main'],
        warnings: const <ZanshinWarning>[_identityWarning],
      );
      await rig.model.fetch();
      await _toastText(tester, rig.toasts);
      expectToastLinesPainted(tester);
    });

    _rigTest("a failure shows jj's text with Retry, keeps the badge; Retry fetches again", (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.changes['origin'] = <RemoteRefChange>[_change('main')];
      await rig.model.poll();
      expect(rig.model.badge, 1);
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'Could not resolve host');

      await rig.model.fetch();
      expect(rig.toasts.current?.tone, ZsToastTone.error);
      final int? badgeAfterFailure = rig.model.badge;
      expect(badgeAfterFailure, 1, reason: 'nothing else changes');
      expect(await _toastText(tester, rig.toasts), 'Could not resolve host');
      final ZsToastAction retry = tester.widget<ZsToast>(find.byType(ZsToast)).actions.single;
      expect(
        (retry.tooltip, retry.cmd),
        (
          'Tries again to download new commits and bookmarks from the remotes.',
          'jj git fetch',
        ),
      );
      rig.sync.fetchAnswer = fetchResult;
      await tester.tap(find.bySemanticsIdentifier('sync-toast-retry'));
      await tester.pump();
      await tester.pump();
      expect(rig.sync.log.where((call) => call == 'fetch'), hasLength(2));
      final int? badgeAfterRetry = rig.model.badge;
      expect(badgeAfterRetry, isNull, reason: 'a successful fetch clears the badge');
    });

    _rigTest('a fetch from named remotes runs without a default fetch remote; its Retry fetches from them again', (
      tester,
    ) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.fetchRemoteNames = <String>[];
      await rig.model.reloadRemotes();
      expect(rig.model.canFetch, isFalse, reason: 'no default fetch remote');
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'Could not resolve host');

      await rig.model.fetch(remotes: <String>['origin', 'upstream']);
      expect(rig.sync.log.last, 'fetch origin upstream');
      expect(await _toastText(tester, rig.toasts), 'Could not resolve host');
      final ZsToastAction retry = tester.widget<ZsToast>(find.byType(ZsToast)).actions.single;
      expect(retry.cmd, 'jj git fetch --remote origin --remote upstream');
      rig.sync.fetchAnswer = fetchResult;
      await tester.tap(find.bySemanticsIdentifier('sync-toast-retry'));
      await tester.pump();
      await tester.pump();
      expect(rig.sync.log.where((call) => call == 'fetch origin upstream'), hasLength(2));
    });

    _rigTest('a fetch from named remotes clears only their changes: the badge keeps the others', (tester) async {
      final rig = _Rig(configure: (sync) => sync.fetchRemoteNames = <String>['origin', 'upstream']);
      await tester.pump();
      rig.sync.changes
        ..['origin'] = <RemoteRefChange>[_change('main')]
        ..['upstream'] = <RemoteRefChange>[_change('dev')];
      await rig.model.poll();
      expect(rig.model.badge, 2);
      await rig.model.fetch(remotes: <String>['origin']);
      expect(rig.model.remoteChanges.keys, <String>['upstream']);
      expect(rig.model.badge, 1);
    });

    _rigTest('a failure offers Retry only while a fetch can run', (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'Could not resolve host');
      await rig.model.fetch();
      final ShellToastEntry failure = rig.toasts.current!;
      await tester.pumpWidget(
        shellHost(
          ListenableBuilder(listenable: failure.listenable!, builder: (context, _) => failure.build(context, () {})),
        ),
      );
      final Finder retry = find.bySemanticsIdentifier('sync-toast-retry');
      expect(retry, findsOneWidget);

      rig.sync.pushGate = Completer<void>();
      final Future<bool> push = rig.model.pushNow(
        const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']),
      );
      await tester.pump();
      expect(retry, findsNothing, reason: 'a push runs: Retry would do nothing');
      rig.sync.pushGate!.complete();
      await push;
      await tester.pump();
      expect(retry, findsOneWidget);
    });

    _rigTest('after a click on Retry the leaving toast keeps the button and its width until it is gone; a standing one '
        'loses the button when a fetch starts elsewhere', (tester) async {
      final rig = _Rig();
      await tester.pumpWidget(shellHost(Center(child: ShellToastView(toasts: rig.toasts))));
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'Could not resolve host');
      await rig.model.fetch();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final Finder retry = find.text('Retry');
      final Finder toast = find.byType(ZsToast);
      final double width = tester.getSize(toast).width;

      rig.sync.fetchGate = Completer<void>();
      await tester.tap(retry);
      expect((rig.model.canFetch, rig.toasts.current), (false, null), reason: 'the click did both before a frame');
      await tester.pump();
      // The exit is 180 ms.
      for (var ms = 0; ms < 170; ms += 34) {
        expect((retry.evaluate().length, tester.getSize(toast).width), (1, width), reason: 'after $ms ms');
        await tester.pump(const Duration(milliseconds: 34));
      }
      await tester.pump(const Duration(milliseconds: 34));
      expect(toast, findsNothing);

      rig.sync.fetchGate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(retry, findsOneWidget, reason: 'the second fetch failed too');
      rig.sync.fetchGate = Completer<void>();
      final Future<void> elsewhere = rig.model.fetch();
      await tester.pump();
      expect((toast.evaluate().length, retry.evaluate().length), (1, 0));
      expect(tester.getSize(toast).width, lessThan(width));
      rig.sync.fetchGate!.complete();
      await elsewhere;
    });

    _rigTest("a failure with hints shows jj's text, then each hint, and keeps Retry", (tester) async {
      final rig = _Rig();
      await tester.pump();
      // jj's text for a file that is no TOML ends with a line break.
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException.withReport(
        'jj.config_error',
        'Config error\n',
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>['Check the config file: /c.toml', 'second hint'],
      );

      await rig.model.fetch();
      expect(await _toastText(tester, rig.toasts), 'Config error\nCheck the config file: /c.toml\nsecond hint');
      expect(
        tester.widget<ZsToast>(find.byType(ZsToast)).tooltip,
        'Config error\nCheck the config file: /c.toml\nsecond hint',
        reason: 'the toast draws one line: its tooltip shows the hints',
      );
      expect(find.bySemanticsIdentifier('sync-toast-retry'), findsOneWidget);

      rig.sync.fetchAnswer = () => throw const ZanshinFfiException.withReport(
        'jj.config_error',
        null,
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>['a hint'],
      );
      await rig.model.fetch();
      expect(
        await _toastText(tester, rig.toasts),
        'jj.config_error\na hint',
        reason: 'no context: the code, then the hints',
      );
    });

    for (final (String what, String stderr, String said) in <(String, String, String)>[
      ('nothing', '', 'Git process failed: External git program failed:'),
      (
        'two lines',
        'ssh: Could not resolve host\nfatal: Could not read\n',
        'Git process failed: External git program failed:\nssh: Could not resolve host\nfatal: Could not read',
      ),
    ]) {
      _rigTest("git fails a fetch and says $what: the toast and its tooltip end with the text's last line", (
        tester,
      ) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.fetchAnswer = () => throw gitFetchRefusal(stderr);
        await rig.model.fetch();
        final String text = await _toastText(tester, rig.toasts);
        expect(
          (text, tester.widget<ZsToast>(find.byType(ZsToast)).tooltip),
          (said, said.contains('\n') ? said : null),
        );
      });
    }

    _rigTest('no remote disables Fetch and Push; a stale working copy disables both', (tester) async {
      final rig = _Rig();
      rig.sync
        ..fetchRemoteNames = <String>[]
        ..names = <String>[];
      await rig.model.reloadRemotes();
      expect(rig.model.canFetch, isFalse);
      expect(rig.model.canPush, isFalse);

      final stale = _Rig();
      final source = ScriptedGraphSource()..respond = (_) => throw staleError('stale');
      stale.graph.init(source);
      await tester.pump();
      await tester.pump();
      expect(stale.graph.stale, isNotNull);
      expect(stale.model.stale, isTrue);
      expect(stale.model.canFetch, isFalse);
      expect(stale.model.canPush, isFalse);
    });

    _rigTest('a project opened while jj refuses every command: Fetch and Push come back when the graph loads', (
      tester,
    ) async {
      const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
      final rig = _Rig(configure: (sync) => sync.remotesError = broken);
      final source = ScriptedGraphSource()..respond = (_) => throw broken;
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      expect((rig.graph.error, rig.model.canFetch, rig.model.canPush), (broken, false, false));

      rig.sync.remotesError = null;
      source.respond = bookmarkLayout;
      rig.graph.retry();
      await tester.pump();
      await tester.pump();
      expect((rig.graph.error, rig.model.canFetch, rig.model.canPush), (null, true, true));
    });

    _rigTest('a failed load that turns stale reads no remotes; they are read once the first layout lands', (
      tester,
    ) async {
      const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
      final rig = _Rig(configure: (sync) => sync.remotesError = broken);
      final source = ScriptedGraphSource()..respond = (_) => throw broken;
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      expect((rig.graph.error, rig.sync.remoteReads), (broken, 1));

      rig.sync.remotesError = staleError('stale');
      source.respond = (_) => throw staleError('stale');
      rig.graph.retry();
      await tester.pump();
      await tester.pump();
      expect((rig.model.stale, rig.sync.remoteReads), (true, 1), reason: 'jj still refuses the reads');

      rig.sync.remotesError = null;
      source.respond = bookmarkLayout;
      rig.graph.retry();
      await tester.pump();
      await tester.pump();
      expect((rig.sync.remoteReads, rig.model.canFetch, rig.model.canPush), (2, true, true));
    });

    _rigTest('a graph that loads again at a new operation reads the remotes once', (tester) async {
      final rig = _Rig();
      final source = ScriptedGraphSource()..respond = bookmarkLayout;
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      source.respond = (_) => throw const ZanshinFfiException('jj.config_error', 'Failed to parse template');
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      final int reads = rig.sync.remoteReads;

      source.respond = (request) => bookmarkLayout(request, op: 'op2');
      rig.graph.retry();
      await tester.pump();
      await tester.pump();
      expect((rig.graph.error, rig.graph.layout?.operationId, rig.sync.remoteReads - reads), (null, 'op2', 1));
    });
  });

  group('reload (Story 10.51)', () {
    _rigTest('busy until the project read, the graph and the remotes land; a second press starts nothing; then '
        '"Up to date"', (tester) async {
      final reads = <Completer<bool>>[];
      final rig = _Rig(
        refresh: () {
          final read = Completer<bool>();
          reads.add(read);
          return read.future;
        },
      );
      final source = ScriptedGraphSource(respond: bookmarkLayout);
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      source.hold = true;
      final int layouts = source.requests.length;

      final Future<void> reload = rig.model.reload();
      await tester.pump();
      expect(rig.model.reloading, isTrue);
      unawaited(rig.model.reload());
      await tester.pump();
      expect((reads.length, source.requests.length), (1, layouts + 1), reason: 'one run at a time');

      source.held.single.complete(GraphLoad(bookmarkLayout(source.requests.last)));
      await tester.pump();
      expect(rig.model.reloading, isTrue, reason: 'the project read is still out');
      reads.single.complete(true);
      await reload;
      expect(rig.model.reloading, isFalse);
      expect(rig.sync.log.where((call) => call == 'fetch'), isEmpty, reason: 'Reload fetches nothing');
      expect(await _toastText(tester, rig.toasts), 'Up to date');
    });

    _rigTest('a new operation, changed remotes, or both, say so', (tester) async {
      final rig = _Rig();
      final source = ScriptedGraphSource(respond: bookmarkLayout);
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();

      source.respond = (request) => bookmarkLayout(request, op: 'op2');
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'The graph is at a new operation');

      rig.sync.names = <String>['origin', 'fork'];
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'The remotes changed');

      source.respond = (request) => bookmarkLayout(request, op: 'op3');
      rig.sync.pushRemoteNames = <String>['fork'];
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'The graph is at a new operation and the remotes changed');
    });

    _rigTest('a failed project or remote read warns and names it instead of comparing', (tester) async {
      var projectOk = false;
      final rig = _Rig(refresh: () async => projectOk);
      final source = ScriptedGraphSource(respond: bookmarkLayout);
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();

      await rig.model.reload();
      expect(rig.toasts.current?.tone, ZsToastTone.warn);
      expect(await _toastText(tester, rig.toasts), 'Reload could not read the project’s state');
      rig.toasts.hide(rig.toasts.current!);
      expect(rig.toasts.badge, 1, reason: 'it counts until it is seen');
      expect(rig.toasts.badgeTone, ZsBadgeTone.warn);

      projectOk = true;
      rig.sync.namesError = const ZanshinFfiException('jj.demo');
      await rig.model.reload();
      expect(
        await _toastText(tester, rig.toasts),
        'Reload could not read the remotes',
        reason: 'an empty remote list after a failed read is not "The remotes changed"',
      );

      projectOk = false;
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'Reload could not read the project’s state or the remotes');

      projectOk = true;
      rig.sync.namesError = null;
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'The remotes changed', reason: 'the read works again');
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'Up to date');
    });

    _rigTest('a project without a Git backend has no remotes, which is no failed read', (tester) async {
      final rig = _Rig(configure: (sync) => sync.remotesError = const ZanshinFfiException('jj.not_a_git_repo'));
      rig.graph.init(ScriptedGraphSource(respond: bookmarkLayout));
      await tester.pump();
      await tester.pump();
      await rig.model.reload();
      expect(await _toastText(tester, rig.toasts), 'Up to date');
    });

    _rigTest('a failed read carries a kind, so a second one replaces the first', (tester) async {
      final rig = _Rig(refresh: () async => false);
      final source = ScriptedGraphSource(respond: bookmarkLayout);
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      await rig.model.reload();
      final ShellToastEntry first = rig.toasts.current!;
      expect(first.kind, isNotNull);
      await rig.model.reload();
      expect(rig.toasts.shown, hasLength(1), reason: 'the second failed read replaced the first');
      expect(rig.toasts.shows(first), isFalse);
    });

    _rigTest('a graph that ends in an error shows no toast', (tester) async {
      final rig = _Rig();
      final source = ScriptedGraphSource(respond: bookmarkLayout);
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      source.respond = (_) => throw const ZanshinFfiException('jj.demo', 'broken');
      await rig.model.reload();
      expect(rig.graph.error, isNotNull);
      expect(rig.toasts.current, isNull);
    });
  });

  group('poll', () {
    _rigTest('ticks at the interval: remoteChanges per fetch remote, never a mutating call; the badge counts '
        'bookmarks, not tags', (tester) async {
      final rig = _Rig(configure: (sync) => sync.fetchRemoteNames = <String>['origin', 'upstream']);
      await tester.pump();
      // After the check at the opening. The recorder's list: each read below sees the calls made so far.
      final List<String> log = rig.sync.log..clear();
      rig.sync.changes['origin'] = <RemoteRefChange>[
        _change('main'),
        _change('x'),
        _change('v1', kind: RemoteRefKind.tag),
      ];

      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(log, <String>['changes origin', 'changes upstream']);
      expect(rig.model.badge, 2);
      expect(rig.model.remoteChanges, <String, List<String>>{
        'origin': <String>['main', 'x'],
      });
      expect(rig.sync.pushes, isEmpty);
      expect(log.where((call) => call == 'fetch'), isEmpty);
    });

    _rigTest('Off runs no tick, not even on resume', (tester) async {
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump(const Duration(hours: 1));
      await rig.model.poll();
      expect(rig.sync.log, isEmpty);

      // An earlier poll's findings go with the setting.
      final on = _Rig(configure: (sync) => sync.changes['origin'] = <RemoteRefChange>[_change('main')]);
      await on.model.poll();
      expect(on.model.badge, 1);
      on.setting.value = RemotePollSetting.off;
      final int? badgeAfterOff = on.model.badge;
      expect(badgeAfterOff, isNull);
      expect(on.model.remoteChanges, isEmpty);
    });

    _rigTest('a poll that began before a fetch drops its result and asks no further remote; the badge stays clear', (
      tester,
    ) async {
      final rig = _Rig(
        configure: (sync) => sync
          ..fetchRemoteNames = <String>['origin', 'upstream']
          ..changes['origin'] = <RemoteRefChange>[_change('main')],
      );
      await tester.pump();
      rig.sync
        ..log.clear()
        ..changesGate = Completer<void>();
      final Future<void> poll = rig.model.poll();
      await tester.pump();
      final Future<void> fetch = rig.model.fetch();
      rig.sync.changesGate!.complete();
      await poll;
      await fetch;
      expect(rig.model.badge, isNull);
      expect(rig.sync.log, <String>['changes origin', 'fetch']);
    });

    _rigTest('a closed handle: the fetch, the poll and the remote reads end with no toast', (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.changes['origin'] = <RemoteRefChange>[_change('main')];
      await rig.model.poll();
      expect(rig.model.badge, 1);

      rig.sync.fetchAnswer = () => throw RepoHandleClosedError();
      await rig.model.fetch();
      expect(rig.toasts.current, isNull);
      expect(rig.model.canFetch, isTrue, reason: 'no longer busy');

      rig.sync.changesErrors['origin'] = RepoHandleClosedError();
      await rig.model.poll();
      expect(rig.model.badge, 1, reason: 'the findings stay');

      rig.sync.namesError = RepoHandleClosedError();
      await rig.model.reloadRemotes();
      expect(rig.toasts.current, isNull);
      expect(rig.model.canFetch, isTrue, reason: 'the remotes stay as they were');
    });

    _rigTest('a failing tick is silent and leaves the badge; the next tick runs', (tester) async {
      final rig = _Rig();
      final Map<String, List<RemoteRefChange>> changes = rig.sync.changes;
      changes['origin'] = <RemoteRefChange>[_change('main')];
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(rig.model.badge, 1);

      rig.sync.changesErrors['origin'] = const ZanshinFfiException('jj.network_error', 'offline');
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(rig.toasts.current, isNull);
      final int? badgeAfterFailedTick = rig.model.badge;
      expect(badgeAfterFailedTick, 1);

      rig.sync.changesErrors.clear();
      changes['origin'] = <RemoteRefChange>[];
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(
        rig.sync.log.where((call) => call == 'changes origin'),
        hasLength(4),
        reason: 'at the opening and three ticks',
      );
      final int? badgeAfterNextTick = rig.model.badge;
      expect(badgeAfterNextTick, isNull);
    });

    _rigTest(
      'remotes jj refused: a tick asks again and leaves the badge; once jj answers, Fetch and Push are enabled',
      (
        tester,
      ) async {
        final rig = _Rig(configure: (sync) => sync.changes['origin'] = <RemoteRefChange>[_change('main')]);
        await tester.pump();
        await rig.model.poll();
        rig.sync
          ..remotesError = const ZanshinFfiException('jj.config_error', 'Failed to parse template')
          ..log.clear();
        await rig.model.reloadRemotes();
        await tester.pump(const Duration(minutes: 5));
        await tester.pump();
        expect((rig.model.badge, rig.model.fetchMissing), (1, MissingRemote.unreadable));
        expect(rig.sync.log, isEmpty, reason: 'no remote to ask');

        // The config file is repaired in an editor: no operation is written.
        rig.sync
          ..remotesError = null
          ..changes['origin'] = <RemoteRefChange>[_change('main'), _change('x')];
        await tester.pump(const Duration(minutes: 5));
        await tester.pump();
        expect((rig.model.canFetch, rig.model.canPush, rig.model.badge), (true, true, 2));
      },
    );

    _rigTest('a tick while one runs is skipped', (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync
        ..log.clear()
        ..changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await tester.pump();
      await rig.model.poll();
      await tester.pump(const Duration(minutes: 5));
      expect(rig.sync.log, <String>['changes origin']);
      rig.sync.changesGate!.complete();
      await tester.pump();
    });

    _rigTest('a stale working copy runs no tick and hides the badge', (tester) async {
      final rig = _Rig();
      rig.sync.changes['origin'] = <RemoteRefChange>[_change('main')];
      await rig.model.poll();
      expect(rig.model.badge, 1);
      final source = ScriptedGraphSource()..respond = (_) => throw staleError('stale');
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      final int? badgeWhenStale = rig.model.badge;
      expect(badgeWhenStale, isNull);
      rig.sync.log.clear();
      await tester.pump(const Duration(minutes: 5));
      expect(rig.sync.log, isEmpty);
    });

    _rigTest('a changed interval reschedules', (tester) async {
      final rig = _Rig(setting: RemotePollSetting.fifteenMinutes);
      await tester.pump();
      // After the check at the opening. The recorder's list: each read below sees the calls made so far.
      final List<String> log = rig.sync.log..clear();
      await tester.pump(const Duration(minutes: 5));
      expect(log, isEmpty);
      rig.setting.value = RemotePollSetting.fiveMinutes;
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(log, <String>['changes origin']);
    });

    _rigTest('a check that runs when another app comes to the front goes on with its next remote', (tester) async {
      final rig = _Rig(
        configure: (sync) => sync
          ..fetchRemoteNames = <String>['origin', 'upstream']
          ..changes['origin'] = <RemoteRefChange>[_change('main')]
          ..changes['upstream'] = <RemoteRefChange>[_change('dev')]
          ..changesGates['origin'] = Completer<void>(),
      );
      await tester.pump();
      expect(rig.sync.log, <String>['changes origin'], reason: 'the check at the opening hangs');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      rig.sync.changesGates['origin']!.complete();
      await tester.pump();
      expect(rig.sync.log, <String>['changes origin', 'changes upstream'], reason: 'no cancel');
      expect(rig.model.badge, 2);
    });
  });

  group('the log of the checks', () {
    _rigTest('each start is one record that names what started it', (tester) async {
      final List<LogRecord> records = _logRecords();
      final rig = _Rig();
      rig.graph.init(ScriptedGraphSource(respond: bookmarkLayout));
      await tester.pump();
      await tester.pump();
      expect(_released(records), <String>['a check of the remotes starts: the project opened']);

      records.clear();
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      expect(_released(records), <String>['a check of the remotes starts: the timer']);

      records.clear();
      await rig.model.poll();
      expect(_released(records), <String>['a check of the remotes starts: the app turned active']);

      records.clear();
      await rig.model.reload();
      expect(_released(records), <String>['a check of the remotes starts: Reload']);
    });

    _rigTest('a Reload while a check runs says that it joined, not that a check starts', (tester) async {
      final rig = _Rig();
      rig.graph.init(ScriptedGraphSource(respond: bookmarkLayout));
      await tester.pump();
      await tester.pump();
      rig.sync.changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await tester.pump();

      final List<LogRecord> records = _logRecords();
      final Future<void> reload = rig.model.reload();
      await tester.pump();
      rig.sync.changesGate!.complete();
      await reload;
      expect(_released(records), <String>['Reload joins the check of the remotes that runs']);
    });

    _rigTest('without a default fetch remote nothing is asked, so no record says that a check starts', (tester) async {
      final List<LogRecord> records = _logRecords();
      final rig = _Rig(configure: (sync) => sync.fetchRemoteNames = <String>[]);
      rig.graph.init(ScriptedGraphSource(respond: bookmarkLayout));
      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      await rig.model.poll();
      await rig.model.reload();
      expect(_released(records), isEmpty);
    });

    _rigTest('a Reload the user stops is no failure in the log', (tester) async {
      final rig = _Rig();
      rig.graph.init(ScriptedGraphSource(respond: bookmarkLayout));
      await tester.pump();
      await tester.pump();
      rig.sync.changesGate = Completer<void>();
      final List<LogRecord> records = _logRecords();
      final Future<void> reload = rig.model.reload();
      await tester.pump();
      rig.model.stopReload();
      await reload;
      expect(rig.sync.log.last, 'cancel changes origin');
      expect(_released(records), <String>['a check of the remotes starts: Reload']);
    });

    _rigTest("a failure is a record with its error code; no record holds git's text or a URL", (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.changesErrors['origin'] = const ZanshinFfiException.withReport(
        'jj.network_error',
        "External git program failed:\nfatal: unable to access 'https://ralph@git.example.com/zanshin.git'",
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>['Check https://git.example.com'],
      );
      final List<LogRecord> records = _logRecords();
      await rig.model.poll();
      expect(_released(records), contains('checking a remote failed: jj.network_error'));
      expect(
        records.map((record) => '${record.message} ${record.error}'),
        everyElement(isNot(anyOf(contains('example.com'), contains('git program'), contains('origin')))),
      );
      expect(rig.toasts.messages, isEmpty);
    });
  });

  _rigTest('reloadRemotes (a Settings remote verb) drops the poll findings of a remote no longer fetched', (
    tester,
  ) async {
    final rig = _Rig(
      configure: (sync) => sync
        ..fetchRemoteNames = <String>['origin', 'upstream']
        ..changes['origin'] = <RemoteRefChange>[_change('main')]
        ..changes['upstream'] = <RemoteRefChange>[_change('dev'), _change('x')],
    );
    await tester.pump();
    await rig.model.poll();
    expect(rig.model.badge, 3);

    rig.sync
      ..fetchRemoteNames = <String>['origin']
      ..names = <String>['origin'];
    await rig.model.reloadRemotes();
    expect(rig.model.remoteChanges, <String, List<String>>{
      'origin': <String>['main'],
    });
    final int? badgeAfterReload = rig.model.badge;
    expect(badgeAfterReload, 1);
  });

  _rigTest('a refused read of the fetch remotes keeps the poll findings', (tester) async {
    final rig = _Rig(configure: (sync) => sync.changes['origin'] = <RemoteRefChange>[_change('main')]);
    await tester.pump();
    await rig.model.poll();
    expect(rig.model.badge, 1);

    rig.sync.remotesError = const ZanshinFfiException('jj.config_error', 'Failed to parse template');
    await rig.model.reloadRemotes();
    expect(rig.model.canFetch, isFalse);
    expect(rig.model.remoteChanges, <String, List<String>>{
      'origin': <String>['main'],
    });
  });

  _rigTest('a remote added outside the app enables Fetch and Push once the graph lands at a new operation', (
    tester,
  ) async {
    final rig = _Rig(
      configure: (sync) => sync
        ..fetchRemoteNames = <String>[]
        ..pushRemoteNames = <String>[]
        ..names = <String>[],
    );
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    rig.graph.init(source);
    await tester.pump();
    await tester.pump();
    expect(rig.model.hasRemote, isFalse);

    rig.sync
      ..fetchRemoteNames = <String>['origin']
      ..pushRemoteNames = <String>['origin']
      ..names = <String>['origin'];
    rig.graph.reload();
    await tester.pump();
    await tester.pump();
    expect(rig.model.hasRemote, isFalse, reason: 'a reload at the same operation reads nothing');

    source
      ..respond = ((request) => bookmarkLayout(request, op: 'op2'))
      ..emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pump();
    await tester.pump();
    expect((rig.model.hasRemote, rig.model.canPush, rig.model.canFetch), (true, true, true));
  });

  _rigTest("a new operation re-reads the model's remotes and re-plans an open Push sheet, its remotes and ticks kept", (
    tester,
  ) async {
    final rig = _Rig(
      configure: (sync) => sync
        ..names = <String>['origin', 'fork']
        ..pushRemoteNames = <String>['origin', 'fork']
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          for (final String remote in request.remotes ?? const <String>['origin', 'fork'])
            remote: <PushRef>[pushRef('main'), pushRef('feature')],
        }),
    );
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    rig.graph.init(source);
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    rig.model.openPush();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    final PushSheetModel sheet = rig.model.pushSheet!..toggleRemote('fork');
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    const PushRowKey feature = (kind: PushRefKind.bookmark, name: 'feature');
    sheet.toggle(feature);
    expect(sheet.chosen, <String>['origin']);
    expect((sheet.mode, sheet.sent(feature)), (PushMode.custom, false));
    final int plansBefore = rig.sync.log.where((entry) => entry.endsWith('--dry-run')).length;

    rig.sync
      ..names = <String>['origin', 'fork', 'mirror']
      ..pushRemoteNames = <String>['origin', 'fork', 'mirror'];
    source
      ..respond = ((request) => bookmarkLayout(request, op: 'op2'))
      ..emit(const OpHeadsChangedEvent(0, <String>[]));
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(rig.model.pushRemotes, <String>['origin', 'fork', 'mirror']);
    expect(
      rig.sync.log.where((entry) => entry.endsWith('--dry-run')).length,
      greaterThan(plansBefore),
      reason: 'the preview read again at the new operation',
    );
    expect(sheet.phase, PushSheetPhase.ready);
    expect(sheet.chosen, <String>['origin'], reason: 'the remotes chosen in the sheet stay');
    expect((sheet.mode, sheet.sent(feature)), (PushMode.custom, false), reason: 'the ticks stay');
    expect(sheet.sent((kind: PushRefKind.bookmark, name: 'main')), isTrue);
  });

  _rigTest('a Push sheet opened while jj refuses every command reads its remotes and plan once the graph loads', (
    tester,
  ) async {
    const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
    final rig = _Rig();
    final source = ScriptedGraphSource(respond: bookmarkLayout);
    rig.graph.init(source);
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    rig.sync.remotesError = broken;
    source.respond = (_) => throw broken;
    rig.graph.reload();
    rig.model.openPush();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    final PushSheetModel sheet = rig.model.pushSheet!;
    expect((rig.graph.error, sheet.planError, sheet.remoteNames.length), (broken, broken, 0));

    rig.sync.remotesError = null;
    source.respond = bookmarkLayout;
    rig.graph.retry();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect((rig.graph.error, sheet.planError), (null, null));
    expect(sheet.remoteNames, <String>['origin']);
    expect(sheet.chosen, <String>['origin']);
  });

  _rigTest('with the Push sheet open, Fetch and Push stay enabled; Push again keeps the sheet and counts it', (
    tester,
  ) async {
    final rig = _Rig();
    await tester.pump();
    rig.model.openPush();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    final PushSheetModel sheet = rig.model.pushSheet!;
    expect((rig.model.canFetch, rig.model.canPush, rig.model.pushRequests), (true, true, 1));
    rig.model.openPush();
    expect(rig.model.pushSheet, same(sheet));
    expect(rig.model.pushRequests, 2);
    rig.model.pushSheetClosed();
    expect(rig.model.pushSheet, isNull);
  });

  _rigTest("a fetch beside the open Push sheet holds the sheet's Push, then the sheet checks its preview again", (
    tester,
  ) async {
    final rig = _Rig();
    await tester.pump();
    rig.model.openPush();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    final PushSheetModel sheet = rig.model.pushSheet!;
    final bool could = sheet.canPush;
    int dryRuns() => rig.sync.log.where((entry) => entry.endsWith('--dry-run')).length;
    final int checks = dryRuns();
    rig.sync.fetchGate = Completer<void>();
    final Future<void> fetched = rig.model.fetch();
    await tester.pump();
    expect((sheet.fetching, sheet.canPush), (true, false), reason: 'the push would race the fetch');
    rig.sync.fetchGate!.complete();
    await fetched;
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect((sheet.fetching, sheet.canPush), (false, could));
    expect(dryRuns(), greaterThan(checks), reason: 'the preview read again after the fetch');
  });

  _rigTest('reloadRemotes re-reads an open, idle Push sheet', (tester) async {
    final rig = _Rig();
    await tester.pump();
    rig.model.openPush();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    final PushSheetModel sheet = rig.model.pushSheet!;
    expect(sheet.remoteNames, <String>['origin']);

    rig.sync.names = <String>['origin', 'fork'];
    await rig.model.reloadRemotes();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(sheet.remoteNames, <String>['origin', 'fork']);
    expect(sheet.phase, PushSheetPhase.ready, reason: 'replanned');
  });

  _rigTest('a fetch refused for a stale working copy shows no toast and ends not fetching', (tester) async {
    final rig = _Rig();
    await tester.pump();
    rig.sync.fetchAnswer = () => throw staleError('stale');
    await rig.model.fetch();
    expect(rig.toasts.current, isNull);
    expect(rig.model.fetching, isFalse);
  });

  group('push', () {
    /// Opens the sheet over a plan pushing `main`, pushes, and answers the real push with [result].
    Future<void> push(WidgetTester tester, _Rig rig, GitPushResult result) async {
      rig.sync.pushAnswer = (request) => request.dryRun
          ? pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main')],
            })
          : result;
      await tester.pump();
      rig.model.openPush();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      final PushSheetModel openSheet = rig.model.pushSheet!;
      expect(openSheet.canPush, isTrue);
      await openSheet.push();
      final PushSheetModel sheet = rig.model.pushSheet!;
      if (sheet.phase == PushSheetPhase.done) {
        sheet.done();
      }
    }

    _rigTest('the pushed toast names the refs and remotes; Undo while recorded runs undoOperation at the push', (
      tester,
    ) async {
      final rig = _Rig();
      await push(
        tester,
        rig,
        pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        }, recorded: true),
      );
      expect(rig.toasts.current?.tone, ZsToastTone.success);
      expect(await _toastText(tester, rig.toasts), 'Pushed main to origin');
      final ZsToastAction undo = tester.widget<ZsToast>(find.byType(ZsToast)).actions.single;
      expect((undo.tooltip, undo.cmd), ('Takes back the last operation.', 'jj undo'));
      await tester.tap(find.bySemanticsIdentifier('sync-toast-undo'));
      await tester.pump();
      expect(rig.graph.undos.single.$1, 'pushop');
      expect(rig.graph.undos.single.$2.id, 'pushop');
    });

    _rigTest('the pushed toast keeps its Undo at the push\'s operation and loses it once the graph lands at a newer '
        'one', (tester) async {
      final rig = _Rig();
      final source = ScriptedGraphSource(respond: bookmarkLayout);
      rig.graph.init(source);
      await tester.pump();
      await tester.pump();
      await push(
        tester,
        rig,
        pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        }, recorded: true),
      );
      final ShellToastEntry pushed = rig.toasts.current!;
      expect(pushed.listenable, rig.graph);
      Future<List<String>> labels() async {
        await tester.pumpWidget(shellHost(Builder(builder: (context) => pushed.build(context, () {}))));
        return <String>[
          for (final ZsToastAction action in tester.widget<ZsToast>(find.byType(ZsToast)).actions) action.label,
        ];
      }

      expect(await labels(), <String>['Undo'], reason: 'the graph still shows the operation it saw');
      source.respond = (request) => bookmarkLayout(request, op: 'pushop');
      await rig.graph.reloaded();
      expect(await labels(), <String>['Undo'], reason: 'the push is the current operation');
      source.respond = (request) => bookmarkLayout(request, op: 'op3');
      await rig.graph.reloaded();
      expect(await labels(), isEmpty, reason: 'a newer operation exists');
      expect(await _toastText(tester, rig.toasts), 'Pushed main to origin', reason: 'the text stays');
    });

    _rigTest('a failed fetch carries a kind, so a second one replaces the first', (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'Could not resolve host');
      await rig.model.fetch();
      final ShellToastEntry first = rig.toasts.current!;
      expect(first.kind, isNotNull);
      await rig.model.fetch();
      expect(rig.toasts.shown, hasLength(1), reason: 'the second failed fetch replaced the first');
      expect(rig.toasts.shows(first), isFalse);
    });

    _rigTest("a pushed toast with jj's warning counts in the badge; one without does not", (tester) async {
      final rig = _Rig();
      await push(
        tester,
        rig,
        pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
          },
          warnings: const <ZanshinWarning>[
            ZanshinWarning(
              code: ZanshinWarningCode.pushSigningSkippedImmutable,
              message: 'Skipped signing 1 immutable commits:',
            ),
          ],
        ),
      );
      expect(rig.toasts.current?.tone, ZsToastTone.warn);
      expect(rig.toasts.current?.warned, isTrue);

      final quiet = _Rig();
      await push(
        tester,
        quiet,
        pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        }),
      );
      expect(quiet.toasts.current?.warned, isFalse);
    });

    _rigTest('a pushed toast paints every line of a jj warning of several lines, in mono', (tester) async {
      const warning = ZanshinWarning(
        code: ZanshinWarningCode.pushSigningSkippedImmutable,
        message: 'Skipped signing 2 immutable commits:\n  vruxwmqv 1234abcd one\n  ovknlmro 5678abcd two',
      );
      final rig = _Rig();
      await push(
        tester,
        rig,
        pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
          },
          recorded: true,
          warnings: const <ZanshinWarning>[warning],
        ),
      );
      expect(await _toastText(tester, rig.toasts), 'Pushed main to origin · ${warning.message}');
      _expectWarningPainted(tester, warning);
    });

    _rigTest('a pushed toast shows a wide warning of one line whole; names wider than the toast keep it on one line', (
      tester,
    ) async {
      Future<void> pushed(List<String> names) async {
        final rig = _Rig();
        await push(
          tester,
          rig,
          pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[for (final String name in names) pushRef(name, status: PushRefStatus.pushed)],
            },
            warnings: const <ZanshinWarning>[_identityWarning],
          ),
        );
        await _toastText(tester, rig.toasts);
      }

      await pushed(<String>['main']);
      expectToastLinesPainted(tester);

      await pushed(<String>[for (var i = 0; i < 12; i++) 'a-long-bookmark-name-$i']);
      expect(toastParagraph(tester).didExceedMaxLines, isTrue);
    });

    _rigTest("the sheet's Fetch fix-it runs as the project's fetch: fetching, the dot syncing, the badge cleared", (
      tester,
    ) async {
      final rig = _Rig(configure: (sync) => sync.changes['origin'] = <RemoteRefChange>[_change('main')]);
      await tester.pump();
      await rig.model.poll();
      expect(rig.model.badge, 1);
      rig.model.openPush();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      rig.sync.fetchGate = Completer<void>();

      final Future<void> fix = rig.model.pushSheet!.fetchAndReplan((kind: PushRefKind.bookmark, name: 'main'));
      await tester.pump();
      expect(rig.model.fetching, isTrue);
      expect(rig.syncs, 1, reason: 'the dot reads syncing');

      rig.sync.fetchGate!.complete();
      await fix;
      final bool fetchingAfter = rig.model.fetching;
      expect(fetchingAfter, isFalse);
      expect(rig.model.badge, isNull);
      expect(rig.sync.log.where((call) => call == 'fetch'), hasLength(1));
    });

    _rigTest('a real push runs inside the syncing dot', (tester) async {
      final rig = _Rig();
      rig.sync
        ..pushGate = Completer<void>()
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            pushRef('main', status: request.dryRun ? PushRefStatus.notReached : PushRefStatus.pushed),
          ],
        });
      await tester.pump();
      rig.model.openPush();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(rig.syncs, 0, reason: 'dry runs are not a sync');
      final Future<void> push = rig.model.pushSheet!.push();
      await tester.pump();
      expect(rig.syncs, 1);
      rig.sync.pushGate!.complete();
      await push;
      expect(rig.syncs, 0);
    });

    _rigTest('an unrecorded push offers no Undo', (tester) async {
      final rig = _Rig();
      await push(
        tester,
        rig,
        pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        }),
      );
      await _toastText(tester, rig.toasts);
      expect(find.bySemanticsIdentifier('sync-toast-undo'), findsNothing);
    });

    _rigTest('a failed push that recorded nothing shows no toast', (tester) async {
      final rig = _Rig();
      await push(
        tester,
        rig,
        pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main')],
          },
          failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
        ),
      );
      expect(rig.toasts.current, isNull);
    });

    group('Story 10.44: pushNow', () {
      const request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']);

      _rigTest('runs the request inside the syncing dot; the pushed toast with Undo when recorded', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync
          ..pushGate = Completer<void>()
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat', status: PushRefStatus.pushed)],
          }, recorded: true);
        final Future<bool> pushed = rig.model.pushNow(request);
        await tester.pump();
        expect(rig.syncs, 1);
        expect(rig.model.canFetch, isFalse, reason: 'busy while it pushes');
        expect(rig.model.canPush, isFalse, reason: 'busy while it pushes');
        expect(await rig.model.pushNow(request), isFalse, reason: 'one push at a time');
        expect(await _toastText(tester, rig.toasts), 'The push failed: another fetch or push is running');
        rig.sync.pushGate!.complete();
        expect(await pushed, isTrue);
        expect(rig.sync.pushes, <String>['jj git push --remote origin --bookmark feat']);
        expect(rig.syncs, 0);
        expect(await _toastText(tester, rig.toasts), 'Pushed feat to origin');
        expect(find.bySemanticsIdentifier('sync-toast-undo'), findsOneWidget);
      });

      _rigTest('with the Push window open it pushes there: the window comes forward, no push and no toast', (
        tester,
      ) async {
        final rig = _Rig();
        await tester.pump();
        rig.model.openPush();
        await tester.pump();
        final int requests = rig.model.pushRequests;
        expect(await rig.model.pushNow(request), isFalse, reason: 'nothing pushed here');
        expect(rig.model.pushRequests, requests + 1, reason: 'the window comes to the front');
        expect(rig.sync.pushes, isEmpty);
        expect(rig.toasts.current, isNull, reason: 'no refusal: the push happens in the window');
      });

      _rigTest('stopPush stops it: a neutral toast names the remotes it reached, nothing recorded', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync
          ..pushGate = Completer<void>()
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat')],
          });
        final Future<bool> pushed = rig.model.pushNow(request);
        await tester.pump();
        expect(rig.model.pushing, isTrue);
        rig.model.stopPush();
        expect(await pushed, isFalse);
        expect(rig.sync.log, contains('cancel jj git push --remote origin --bookmark feat'));
        expect(rig.model.pushing, isFalse);
        expect(rig.toasts.current?.tone, ZsToastTone.success);
        expect(
          await _toastText(tester, rig.toasts),
          'Push stopped. origin may already have taken some bookmarks or tags; jj recorded none of them. A Fetch '
          'shows what origin has.',
        );
      });

      _rigTest('stopPush while the push waits behind a dry run: the neutral toast says nothing was sent', (
        tester,
      ) async {
        final rig = _Rig();
        await tester.pump();
        final Completer<void> dryRun = rig.sync.dryRunGate = Completer<void>();
        final NetworkOperation<GitPushResult> before = rig.sync.push(const PushRequest(dryRun: true));
        rig.sync.pushAnswer = (_) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('feat')],
        });
        final Future<bool> pushed = rig.model.pushNow(request);
        await tester.pump();
        rig.model.stopPush();
        dryRun.complete();
        await before.result;
        expect(await pushed, isFalse);
        expect(rig.toasts.current?.tone, ZsToastTone.success);
        expect(await _toastText(tester, rig.toasts), 'Push stopped. Nothing was sent.');
      });

      _rigTest('a stopPush that comes too late changes nothing: the pushed toast with Undo', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync
          ..cancelTooLate = true
          ..pushGate = Completer<void>()
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat', status: PushRefStatus.pushed)],
          }, recorded: true);
        final Future<bool> pushed = rig.model.pushNow(request);
        await tester.pump();
        rig.model.stopPush();
        rig.sync.pushGate!.complete();
        expect(await pushed, isTrue);
        expect(await _toastText(tester, rig.toasts), 'Pushed feat to origin');
        expect(find.bySemanticsIdentifier('sync-toast-undo'), findsOneWidget);
      });

      _rigTest('a stopPush that comes too late on a failed push changes nothing: the error toast', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync
          ..cancelTooLate = true
          ..pushGate = Completer<void>()
          ..pushAnswer = (_) => pushResult(
            const <String, List<PushRef>>{},
            failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
          );
        final Future<bool> pushed = rig.model.pushNow(request);
        await tester.pump();
        rig.model.stopPush();
        rig.sync.pushGate!.complete();
        expect(await pushed, isFalse);
        expect(rig.toasts.current?.tone, ZsToastTone.error);
        expect(await _toastText(tester, rig.toasts), 'The push failed: Could not resolve host');
      });

      _rigTest('a failure that recorded nothing shows jj\'s text in the error toast', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => pushResult(
          const <String, List<PushRef>>{},
          failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
        );
        expect(await rig.model.pushNow(request), isFalse);
        expect(rig.toasts.current?.tone, ZsToastTone.error);
        expect(await _toastText(tester, rig.toasts), 'The push failed: Could not resolve host');
      });

      for (final (String what, String said) in <(String, String)>[
        ('one line', 'Could not resolve host'),
        (
          'several lines',
          'Git process failed: External git program failed:\nssh: Could not resolve host\nfatal: Could not read',
        ),
      ]) {
        _rigTest("git's text of $what ends with line breaks: the toast and its tooltip end with the last line", (
          tester,
        ) async {
          final rig = _Rig();
          await tester.pump();
          for (final ending in <String>['\n', '\n\n']) {
            rig.sync.pushAnswer = (_) => pushResult(
              const <String, List<PushRef>>{},
              failure: PushFailure(kind: PushFailureKind.pushError, message: '$said$ending'),
            );
            expect(await rig.model.pushNow(request), isFalse);
            expect(await _toastText(tester, rig.toasts), 'The push failed: $said');
            expect(
              tester.widget<ZsToast>(find.byType(ZsToast)).tooltip,
              said.contains('\n') ? 'The push failed: $said' : isNull,
            );
          }
        });
      }

      _rigTest('a failed push carries a kind, so a second one replaces the first', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => pushResult(
          const <String, List<PushRef>>{},
          failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
        );
        await rig.model.pushNow(request);
        final ShellToastEntry first = rig.toasts.current!;
        expect(first.kind, isNotNull);
        await rig.model.pushNow(request);
        expect(rig.toasts.shown, hasLength(1), reason: 'the second failed push replaced the first');
        expect(rig.toasts.shows(first), isFalse);
      });

      _rigTest("two warned pushes both show: a later push never removes an earlier one's jj warnings", (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat', status: PushRefStatus.pushed)],
          },
          warnings: const <ZanshinWarning>[
            ZanshinWarning(code: ZanshinWarningCode.pushSigningSkippedImmutable, message: 'Skipped signing 1 commits:'),
          ],
        );
        await rig.model.pushNow(request);
        await rig.model.pushNow(request);
        expect(rig.toasts.shown, hasLength(2));
        expect(rig.toasts.shown.map((entry) => entry.kind), everyElement(isNull));
        expect(rig.toasts.messages, hasLength(2), reason: 'the list keeps both too');
      });

      _rigTest('a failure jj still recorded: false, and the pushed toast keeps its Undo', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat', status: PushRefStatus.pushed)],
          },
          failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
          recorded: true,
        );
        expect(await rig.model.pushNow(request), isFalse);
        await _toastText(tester, rig.toasts);
        expect(find.bySemanticsIdentifier('sync-toast-undo'), findsOneWidget);
      });

      _rigTest('nothing pushes while the working copy is stale; the error toast says why', (tester) async {
        final rig = _Rig();
        final source = ScriptedGraphSource()..respond = (_) => throw staleError('stale');
        rig.graph.init(source);
        await tester.pump();
        await tester.pump();
        expect(await rig.model.pushNow(request), isFalse);
        expect(rig.sync.pushes, isEmpty);
        expect(rig.toasts.current?.tone, ZsToastTone.error);
      });

      _rigTest('a skip while a fetch runs shows the error toast', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.fetchGate = Completer<void>();
        final Future<void> fetch = rig.model.fetch();
        await tester.pump();
        expect(await rig.model.pushNow(request), isFalse);
        expect(rig.sync.pushes, isEmpty);
        expect(await _toastText(tester, rig.toasts), 'The push failed: another fetch or push is running');
        rig.sync.fetchGate!.complete();
        await fetch;
      });

      _rigTest('a thrown refusal: false and jj\'s text; a stale refusal shows no toast', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => throw const ZanshinFfiException('jj.network_error', 'x');
        expect(await rig.model.pushNow(request), isFalse);
        expect(rig.toasts.current?.tone, ZsToastTone.error);
        expect(await _toastText(tester, rig.toasts), 'The push failed: x');
        final Finder toast = find.byType(ZsToast);
        final ZsToast oneLineToast = tester.widget<ZsToast>(toast);
        expect(oneLineToast.tooltip, isNull, reason: 'one line: no tooltip');

        // jj's text for a config file that is no TOML ends with a line break.
        rig.sync.pushAnswer = (_) => throw const ZanshinFfiException.withReport(
          'jj.config_error',
          'x\n',
          precondition: null,
          warnings: <ZanshinWarning>[],
          hints: <String>['h1', 'h2'],
        );
        expect(await rig.model.pushNow(request), isFalse);
        expect(await _toastText(tester, rig.toasts), 'The push failed: x\nh1\nh2');
        final ZsToast hintsToast = tester.widget<ZsToast>(toast);
        expect(hintsToast.tooltip, 'The push failed: x\nh1\nh2');

        final quiet = _Rig();
        await tester.pump();
        quiet.sync.pushAnswer = (_) => throw const ZanshinFfiException('jj.stale_working_copy', 'stale');
        expect(await quiet.model.pushNow(request), isFalse);
        expect(quiet.toasts.current, isNull);
      });

      _rigTest('a closed handle: false, no toast, no longer busy', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => throw RepoHandleClosedError();
        expect(await rig.model.pushNow(request), isFalse);
        expect(rig.toasts.current, isNull);
        expect(rig.model.canPush, isTrue, reason: 'no longer busy');
      });

      _rigTest('any other error: false and the error toast', (tester) async {
        final rig = _Rig();
        await tester.pump();
        rig.sync.pushAnswer = (_) => throw StateError('a programming error');
        expect(await rig.model.pushNow(request), isFalse);
        expect(rig.toasts.current?.tone, ZsToastTone.error);
        expect(rig.model.canPush, isTrue, reason: 'no longer busy');
      });
    });

    _rigTest('Undo after a foreign operation shows "nothing undone"', (tester) async {
      final rig = _Rig();
      rig.graph.undoAnswer = const GraphActionDisabled(GraphDisabledReason.foreignOperation);
      await push(
        tester,
        rig,
        pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        }, recorded: true),
      );
      await _toastText(tester, rig.toasts);
      await tester.tap(find.bySemanticsIdentifier('sync-toast-undo'));
      await tester.pump();
      expect(rig.toasts.current?.tone, ZsToastTone.warn);
      expect(await _toastText(tester, rig.toasts), 'Nothing undone — another operation came after it');
    });
  });

  group('two pushes of one click', () {
    /// A rig whose Push window sends `main` to both remotes, then `beta`, which upstream does not have, to origin alone.
    Future<(_Rig, PushRepo, PushSheetModel)> twoPushes(WidgetTester tester) async {
      final repo = PushRepo(<RepoRef>[
        RepoRef('main', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
        RepoRef('beta', on: const <String, OnRemote>{'origin': OnRemote.older}),
        RepoRef('docs', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
      ]);
      final rig = _Rig(setting: RemotePollSetting.off, sync: repo);
      await tester.pump();
      rig.model.openPush();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      final PushSheetModel sheet = rig.model.pushSheet!..toggle((kind: PushRefKind.bookmark, name: 'docs'));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(sheet.requests, hasLength(2));
      return (rig, repo, sheet);
    }

    Future<void> undo(WidgetTester tester, _Rig rig) async {
      await _toastText(tester, rig.toasts);
      await tester.tap(find.bySemanticsIdentifier('sync-toast-undo'));
      await tester.pump();
      await tester.pump();
    }

    _rigTest('the toast names each bookmark with the remotes it went to; Undo takes back both pushes', (tester) async {
      final (_Rig rig, _, PushSheetModel sheet) = await twoPushes(tester);
      await sheet.push();
      expect(await _toastText(tester, rig.toasts), 'Pushed main to origin, upstream; beta to origin');
      await undo(tester, rig);
      expect(rig.graph.undos.single.$1, 'push2');
      expect(rig.graph.undoSteps, <int>[2]);
    });

    _rigTest('refs of one push that went to different remotes are named with theirs', (tester) async {
      final (_Rig rig, _, PushSheetModel sheet) = await twoPushes(tester);
      sheet.setMode(PushMode.bare);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      await sheet.push();
      expect(await _toastText(tester, rig.toasts), 'Pushed main and docs to origin, upstream; beta to origin');
    });

    _rigTest('the signing jj runs before a push is taken back with it', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo.answerPush = (_, result) {
        repo.operationRows.insert(
          0,
          pushOperation('sign${repo.operationRows.length}', description: 'sign commits before push'),
        );
        return result;
      };
      await sheet.push();
      await undo(tester, rig);
      expect(rig.graph.undos.single.$1, 'push2');
      expect(rig.graph.undoSteps, <int>[3], reason: "the first push's signing stays, as after one push");
    });

    for (final (String name, int at, String description) in <(String, int, String)>[
      ('another operation between the pushes', 1, 'snapshot working copy'),
      ('another operation after them', 0, 'snapshot working copy'),
      ('the signing of another push after them', 0, 'sign commits before push'),
    ]) {
      _rigTest('$name: nothing is undone, and the toast says so', (tester) async {
        final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
        await sheet.push();
        repo.operationRows.insert(at, pushOperation('other', description: description));
        await undo(tester, rig);
        expect(rig.graph.undos, isEmpty);
        expect(rig.toasts.current?.tone, ZsToastTone.warn);
        expect(await _toastText(tester, rig.toasts), 'Nothing undone — another operation came after it');
      });
    }

    _rigTest('jj refuses the read of the op log: its reason shows, and nothing is undone', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      await sheet.push();
      repo.operationsError = const ZanshinFfiException.withReport(
        'jj.backend_error',
        'No such operation',
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>['Try again'],
      );
      await undo(tester, rig);
      expect(rig.graph.undos, isEmpty);
      expect(rig.toasts.current?.tone, ZsToastTone.error);
      expect(await _toastText(tester, rig.toasts), 'No such operation\nTry again');
    });

    _rigTest('the second push fails: the toast names the first one alone, whose Undo takes back one operation', (
      tester,
    ) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo.answerPush = (request, result) => request.bookmarks.contains('beta')
          ? pushResult(
              <String, List<PushRef>>{
                'origin': <PushRef>[pushRef('beta', status: PushRefStatus.remoteRejected)],
              },
              failure: const PushFailure(kind: PushFailureKind.someRefsFailed, message: 'rejected'),
              opId: 'push1',
            )
          : result;
      await sheet.push();
      expect(sheet.phase, PushSheetPhase.done);
      expect(rig.toasts.current, isNull, reason: 'the window shows it');
      sheet.done();
      expect(await _toastText(tester, rig.toasts), 'Pushed main to origin, upstream');
      await undo(tester, rig);
      expect(rig.graph.undos.single.$1, 'push1');
      expect(rig.graph.undoSteps, <int>[1]);
    });

    _rigTest('the second one signs and then fails: Undo takes back its signing and the first push', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo.answerPush = (request, result) {
        if (!request.bookmarks.contains('beta')) {
          return result;
        }
        repo.operationRows.insert(0, pushOperation('sign', description: 'sign commits before push'));
        return pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('beta')],
          },
          failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
          opId: 'sign',
        );
      };
      await sheet.push();
      sheet.done();
      expect(await _toastText(tester, rig.toasts), 'Pushed main to origin, upstream');
      await undo(tester, rig);
      expect((rig.graph.undos.single.$1, rig.graph.undoSteps.single), ('sign', 2));
    });

    _rigTest('jj refuses the first one before the network: Done closes the window without a toast', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo.answerPush = (_, _) => throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
      await sheet.push();
      expect(sheet.phase, PushSheetPhase.done);
      sheet.done();
      expect((sheet.closing, rig.toasts.messages.length), (true, 0));
    });

    _rigTest('the project is left while the first one runs, which still goes through: the messages have it, and the '
        'second one does not run', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo
        ..cancelTooLate = true
        ..pushGate = Completer<void>();
      final ValueGetter<bool> ended = _ended(sheet.push());
      await tester.pump();
      rig.leave();
      repo.pushGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(ended(), isTrue);
      expect(repo.pushes, hasLength(1));
      expect(await _messages(tester, rig), <String>['Pushed main to origin, upstream']);
    });

    _rigTest('a push that goes to one of two chosen remotes: its entry in the leave sheet names that one, as its Retry '
        'does', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      sheet.toggle((kind: PushRefKind.bookmark, name: 'main'));
      await tester.pump();
      repo
        ..pushGate = Completer<void>()
        ..answerPush = (_, _) => throw const ZanshinFfiException('jj.network_error', 'Could not resolve host');
      unawaited(sheet.push());
      await tester.pump();
      final SyncOperation push = rig.model.operations.single;
      expect(push.remotes, <String>['origin']);
      repo.pushGate!.complete();
      await tester.pump();
      expect(push.ended, isTrue);
      expect(rig.model.retryOperation(push)?.remotes, <String>['origin']);
      await tester.pump();
    });

    _rigTest('in the leave sheet they are one push from the first until the last ends, with one progress', (
      tester,
    ) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo.pushGate = Completer<void>();
      final ValueGetter<bool> pushed = _ended(sheet.push());
      await tester.pump();
      final SyncOperation push = rig.model.operations.single;
      repo.emitProgress(const ProgressEvent(1, 'push', 1, ''));
      await tester.pump();
      expect(push.progress, 0.5, reason: 'the first of two');

      final Completer<void> first = repo.pushGate!;
      repo.pushGate = Completer<void>();
      first.complete();
      await tester.pump();
      await tester.pump();
      expect(repo.pushes, hasLength(2));
      expect((rig.model.operations.single, push.ended), (push, false), reason: 'the second one runs');
      repo.emitProgress(const ProgressEvent(1, 'push', 0.5, ''));
      await tester.pump();
      expect(push.progress, 0.75, reason: 'the second one goes on where the first ended');

      repo.pushGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(pushed(), isTrue);
      expect((push.ended, push.failure), (true, null));
      expect(rig.model.operations, isEmpty);
    });

    _rigTest('a stop during the second push is no failure; the toast says what the second one may have sent', (
      tester,
    ) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      repo.answerPush = (_, result) {
        repo.pushGate = Completer<void>();
        return result;
      };
      unawaited(sheet.push());
      await tester.pump();
      await tester.pump();
      expect(repo.pushes, hasLength(2));
      final SyncOperation push = rig.model.operations.single;
      rig.model.stopOperation(push);
      await tester.pump();
      await tester.pump();
      expect((push.ended, push.failure), (true, null));
      expect(
        await _toastText(tester, rig.toasts),
        'Push stopped. origin may already have taken more bookmarks or tags; jj recorded none of those. A Fetch '
        'shows what origin has.',
      );
    });

    _rigTest('a second push that fails ends the entry as recorded; Retry sends only its bookmark', (tester) async {
      final (_Rig rig, PushRepo repo, PushSheetModel sheet) = await twoPushes(tester);
      var fail = true;
      repo
        ..answerPush = ((request, result) => fail && request.bookmarks.contains('beta')
            ? throw const ZanshinFfiException('jj.network_error', 'Could not resolve host')
            : result)
        ..pushGate = Completer<void>();
      unawaited(sheet.push());
      await tester.pump();
      final SyncOperation push = rig.model.operations.single;
      repo.pushGate!.complete();
      repo.pushGate = null;
      await tester.pump();
      await tester.pump();
      expect((push.ended, push.failure), (true, (reason: 'Could not resolve host', recorded: true)));

      fail = false;
      repo.log.clear();
      final SyncOperation again = rig.model.retryOperation(push)!;
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect((again.ended, again.failure), (true, null));
      expect(repo.pushes.single, contains('beta'));
      expect(repo.pushes.single, isNot(contains('main')));
      expect(repo.onRemotes, <String>{'origin main', 'upstream main', 'origin beta'});
    });
  });

  group('dispose (the project closed or switched)', () {
    _rigTest('cancels a running fetch; it ends without a toast', (tester) async {
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      rig.sync.fetchGate = Completer<void>();
      final ValueGetter<bool> fetched = _ended(rig.model.fetch());
      await tester.pump();

      _disposeEarly(rig);
      await tester.pump();
      expect(fetched(), isTrue);
      expect(rig.sync.log, <String>['fetch', 'cancel fetch']);
      expect(rig.toasts.messages, isEmpty);
    });

    _rigTest('a fetch and a push that the cancel no longer stops join the list of the project they belong to', (
      tester,
    ) async {
      const request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']);
      for (final (String name, Future<void> Function(_Rig rig) call, ShellToastKind? kind)
          in <(String, Future<void> Function(_Rig), ShellToastKind?)>[
            ('fetch', (rig) => rig.model.fetch(), ShellToastKind.syncFetchFailed),
            ('push', (rig) => rig.model.pushNow(request), null),
          ]) {
        final rig = _Rig();
        await tester.pump();
        rig.sync
          ..cancelTooLate = true
          ..fetchGate = Completer<void>()
          ..fetchAnswer = (() => throw const ZanshinFfiException('jj.network_error', 'no route to host'))
          ..pushGate = Completer<void>()
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat')],
          });
        final ValueGetter<bool> ended = _ended(call(rig));
        await tester.pump();
        rig.leave();
        // The project is open again before the call ends: its new objects own the toasts now.
        rig.toasts.enter();
        rig.sync.fetchGate!.complete();
        rig.sync.pushGate!.complete();
        await tester.pump();
        expect(ended(), isTrue, reason: name);
        final ShellMessage message = rig.toasts.messages.single;
        expect(message.entry.kind, kind, reason: name);
        expect(message.live, isFalse, reason: '$name: its actions would run on the disposed model');
        expect(rig.toasts.current, isNull, reason: name);
      }
    });

    _rigTest("what the Push sheet's push ends with after the project was left joins the list, its failure too", (
      tester,
    ) async {
      const failed = PushFailure(kind: PushFailureKind.pushError, message: 'no route to host');
      const cancelled = PushFailure(kind: PushFailureKind.cancelled, message: 'Cancelled');
      for (final (PushFailure failure, bool recorded, List<String> said) in <(PushFailure, bool, List<String>)>[
        (failed, false, <String>['The push failed: no route to host']),
        (failed, true, <String>['The push failed: no route to host', 'Pushed main to origin']),
        (cancelled, true, <String>['Pushed main to origin']),
        (cancelled, false, <String>[]),
      ]) {
        final rig = _Rig();
        rig.sync
          ..cancelTooLate = true
          ..pushGate = Completer<void>()
          ..pushAnswer = (request) => request.dryRun
              ? pushResult(<String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('main')],
                })
              : pushResult(
                  <String, List<PushRef>>{
                    'origin': <PushRef>[
                      pushRef('main', status: recorded ? PushRefStatus.pushed : PushRefStatus.notReached),
                    ],
                  },
                  failure: failure,
                  recorded: recorded,
                );
        await tester.pump();
        rig.model.openPush();
        for (var i = 0; i < 5; i++) {
          await tester.pump();
        }
        final ValueGetter<bool> ended = _ended(rig.model.pushSheet!.push());
        await tester.pump();
        rig.leave();
        rig.sync.pushGate!.complete();
        await tester.pump();
        expect(ended(), isTrue);
        expect(await _messages(tester, rig), said, reason: '${failure.kind.name}, recorded: $recorded');
      }
    });

    _rigTest('cancels a running poll', (tester) async {
      final rig = _Rig();
      await tester.pump();
      rig.sync
        ..log.clear()
        ..changesGate = Completer<void>();
      final ValueGetter<bool> polled = _ended(rig.model.poll());
      await tester.pump();

      _disposeEarly(rig);
      await tester.pump();
      expect(polled(), isTrue);
      expect(rig.sync.log, <String>['changes origin', 'cancel changes origin']);
    });

    _rigTest('cancels a running pushNow', (tester) async {
      const request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']);
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      rig.sync.pushGate = Completer<void>();
      final Future<bool> pushed = rig.model.pushNow(request);
      final ValueGetter<bool> ended = _ended(pushed);
      await tester.pump();

      _disposeEarly(rig);
      await tester.pump();
      expect(ended(), isTrue);
      expect(await pushed, isFalse);
      expect(rig.sync.log, <String>[request.asPush.toString(), 'cancel ${request.asPush}']);
      expect(rig.toasts.messages, isEmpty);
    });

    _rigTest('a call that already ended is not cancelled', (tester) async {
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      await rig.model.fetch();

      _disposeEarly(rig);
      await tester.pump();
      expect(rig.sync.log, <String>['fetch']);
    });

    _rigTest('a poll still looking up its remotes starts no remote call', (tester) async {
      final rig = _Rig(configure: (sync) => sync.fetchRemotesGate = Completer<void>());
      await tester.pump();
      final ValueGetter<bool> polled = _ended(rig.model.poll());
      await tester.pump();

      final Completer<void> gate = rig.sync.fetchRemotesGate!;
      _disposeEarly(rig);
      gate.complete();
      await tester.pump();
      expect(polled(), isTrue);
      expect(rig.sync.log, isNot(contains(startsWith('changes'))));
    });
  });

  group('leaving (the project is about to close or switch)', () {
    _rigTest('stops the poll; a fetch and a pushNow run on to their result', (tester) async {
      const request = PushRequest(remotes: <String>['upstream'], mode: PushMode.custom, bookmarks: <String>['feat']);
      final rig = _Rig(refresh: () => Completer<bool>().future);
      await tester.pump();
      rig.sync
        ..log.clear()
        ..changesGate = Completer<void>()
        ..fetchGate = Completer<void>()
        ..fetchAnswer = () => fetchResult(bookmarks: <String>['main']);
      final ValueGetter<bool> polled = _ended(rig.model.poll());
      await tester.pump();
      rig.leaving.value++;
      await tester.pump();
      expect(polled(), isTrue);
      expect(rig.sync.log, <String>['changes origin', 'cancel changes origin']);

      final ValueGetter<bool> fetched = _ended(rig.model.fetch(remotes: <String>['upstream']));
      await tester.pump();
      rig.leaving.value++;
      await tester.pump();
      expect(fetched(), isFalse, reason: 'the fetch runs on');
      rig.sync.fetchGate!.complete();
      await tester.pump();
      expect(fetched(), isTrue);

      rig.sync
        ..pushGate = Completer<void>()
        ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
          'upstream': <PushRef>[pushRef('feat', status: PushRefStatus.pushed)],
        }, recorded: true);
      final Future<bool> pushed = rig.model.pushNow(request);
      await tester.pump();
      rig.leaving.value++;
      await tester.pump();
      rig.sync.pushGate!.complete();
      expect(await pushed, isTrue, reason: 'the push runs on');
      expect(rig.sync.log, isNot(contains(startsWith('cancel jj git push'))));
      expect(rig.sync.log, isNot(contains('cancel fetch upstream')));
      expect(
        rig.toasts.messages.map((message) => message.entry.kind),
        everyElement(isNot(ShellToastKind.syncFetchFailed)),
      );
    });

    _rigTest("the open sheet's dry runs and its push run on", (tester) async {
      final rig = _Rig(setting: RemotePollSetting.off);
      rig.sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
        'origin': <PushRef>[pushRef('main')],
      });
      await tester.pump();
      // The sheet's plans wait for the remote.
      rig.sync.dryRunGate = Completer<void>();
      rig.model.openPush();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      final PushSheetModel sheet = rig.model.pushSheet!;
      expect(rig.sync.log, contains(endsWith('--dry-run')), reason: 'the plans wait for the remote');
      rig.leaving.value++;
      await tester.pump();
      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(rig.sync.log.where((entry) => entry.startsWith('cancel ')), isEmpty, reason: 'the plans run on');
      // After leaving its plans answer, so Push is enabled in a sheet that a refused leave keeps.
      expect((sheet.canPush, sheet.checkError, sheet.planError), (true, null, null));

      rig.sync
        ..pushGate = Completer<void>()
        ..log.clear();
      final ValueGetter<bool> sheetPushed = _ended(sheet.push());
      await tester.pump();
      rig.leaving.value++;
      await tester.pump();
      expect(sheetPushed(), isFalse, reason: 'the push runs on');
      expect(rig.sync.log.where((entry) => entry.startsWith('cancel ')), isEmpty);
      rig.sync.pushGate!.complete();
      await tester.pump();
      expect(sheetPushed(), isTrue);
    });
  });

  group('operations (what leaving the project asks about)', () {
    _rigTest('a fetch and a pushNow run as operations with their remotes and progress, and end without a failure', (
      tester,
    ) async {
      const request = PushRequest(remotes: <String>['upstream'], mode: PushMode.custom, bookmarks: <String>['feat']);
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      expect(rig.model.operations, isEmpty);
      rig.sync.fetchGate = Completer<void>();
      final ValueGetter<bool> fetched = _ended(rig.model.fetch());
      await tester.pump();
      final SyncOperation fetch = rig.model.operations.single;
      expect((fetch.kind, fetch.remotes.join(), fetch.ended), (SyncOperationKind.fetch, 'origin', false));
      rig.sync.emitProgress(const ProgressEvent(1, 'fetch', 0.4, ''));
      await tester.pump();
      expect(fetch.progress, 0.4);
      rig.sync.fetchGate!.complete();
      await tester.pump();
      expect(fetched(), isTrue);
      expect((fetch.ended, fetch.failure), (true, null));
      expect(rig.model.operations, isEmpty);

      rig.sync.pushGate = Completer<void>();
      final ValueGetter<bool> pushed = _ended(rig.model.pushNow(request));
      await tester.pump();
      final SyncOperation push = rig.model.operations.single;
      expect((push.kind, push.remotes.join()), (SyncOperationKind.push, 'upstream'));
      rig.sync.emitProgress(const ProgressEvent(1, 'push', 0.7, ''));
      await tester.pump();
      expect(push.progress, 0.7);
      rig.sync.pushGate!.complete();
      await tester.pump();
      expect(pushed(), isTrue);
      expect((push.ended, push.failure), (true, null));
    });

    _rigTest("a failed fetch, a refused push and a push that failed after it recorded end with jj's reason", (
      tester,
    ) async {
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException.withReport(
        'jj.network_error',
        'no route to host',
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>['Check the network'],
      );
      unawaited(rig.model.fetch());
      final SyncOperation fetch = rig.model.operations.single;
      await tester.pump();
      expect(fetch.failure, (reason: 'no route to host\nCheck the network', recorded: false));

      const request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']);
      for (final recorded in <bool>[false, true]) {
        rig.sync.pushAnswer = (_) => pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[pushRef('feat')],
          },
          recorded: recorded,
          failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected', hint: 'Fetch first'),
        );
        unawaited(rig.model.pushNow(request));
        final SyncOperation push = rig.model.operations.single;
        await tester.pump();
        expect(push.failure, (reason: 'rejected\nFetch first', recorded: recorded));
      }
    });

    _rigTest(
      'stopOperation stops a fetch and a pushNow as their own Stop does, with its toast; a cancel is no failure',
      (
        tester,
      ) async {
        const request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']);
        final rig = _Rig(setting: RemotePollSetting.off);
        await tester.pump();
        rig.sync.fetchGate = Completer<void>();
        unawaited(rig.model.fetch());
        await tester.pump();
        final SyncOperation fetch = rig.model.operations.single;
        rig.model.stopOperation(fetch);
        await tester.pump();
        expect((fetch.ended, fetch.failure), (true, null));
        expect(await _toastText(tester, rig.toasts), 'Fetch stopped');

        rig.sync.pushGate = Completer<void>();
        unawaited(rig.model.pushNow(request));
        await tester.pump();
        final SyncOperation push = rig.model.operations.single;
        rig.model.stopOperation(push);
        await tester.pump();
        expect((push.ended, push.failure), (true, null));
        expect(await _toastText(tester, rig.toasts), 'Push stopped. Nothing was sent.');
      },
    );

    _rigTest('retryOperation runs a failed fetch from the same remotes and a failed pushNow with the same request', (
      tester,
    ) async {
      const request = PushRequest(remotes: <String>['upstream'], mode: PushMode.custom, bookmarks: <String>['feat']);
      final rig = _Rig(setting: RemotePollSetting.off);
      await tester.pump();
      rig.sync.fetchAnswer = () => throw const ZanshinFfiException('jj.network_error', 'no route to host');
      unawaited(rig.model.fetch(remotes: <String>['upstream']));
      final SyncOperation fetch = rig.model.operations.single;
      await tester.pump();
      expect(fetch.failure, isNotNull);
      rig.sync
        ..fetchAnswer = fetchResult
        ..log.clear();
      final SyncOperation? fetchAgain = rig.model.retryOperation(fetch);
      expect(fetchAgain?.kind, SyncOperationKind.fetch);
      expect(fetchAgain?.ended, isFalse);
      await tester.pump();
      expect(rig.sync.log, <String>['fetch upstream']);
      expect(fetchAgain?.failure, isNull);

      rig.sync.pushAnswer = (_) => pushResult(
        <String, List<PushRef>>{
          'upstream': <PushRef>[pushRef('feat')],
        },
        failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected'),
      );
      unawaited(rig.model.pushNow(request));
      final SyncOperation push = rig.model.operations.single;
      await tester.pump();
      rig.sync.log.clear();
      final SyncOperation? pushAgain = rig.model.retryOperation(push);
      expect(pushAgain?.remotes, <String>['upstream']);
      await tester.pump();
      expect(rig.sync.pushes, <String>[request.asPush.toString()]);
    });

    group("the Push window's push", () {
      /// A rig with the sheet open and ready, its real push held until [FakeRemoteSync.pushGate] opens.
      Future<(_Rig, PushSheetModel)> sheetRig(WidgetTester tester, {PushAnswer? answer}) async {
        final rig = _Rig(setting: RemotePollSetting.off);
        rig.sync.pushAnswer = (request) => request.dryRun
            ? pushResult(<String, List<PushRef>>{
                'origin': <PushRef>[pushRef('main')],
              })
            : (answer ??
                  (_) => pushResult(<String, List<PushRef>>{
                    'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
                  }, recorded: true))(request);
        await tester.pump();
        rig.model.openPush();
        for (var i = 0; i < 5; i++) {
          await tester.pump();
        }
        rig.sync.pushGate = Completer<void>();
        return (rig, rig.model.pushSheet!);
      }

      _rigTest('runs as an operation to its chosen remotes from its start until it ends', (tester) async {
        final (_Rig rig, PushSheetModel sheet) = await sheetRig(tester);
        expect(rig.model.operations, isEmpty, reason: 'nothing pushes yet');
        final ValueGetter<bool> pushed = _ended(sheet.push());
        await tester.pump();
        final SyncOperation push = rig.model.operations.single;
        expect((push.kind, push.remotes.join(), push.ended), (SyncOperationKind.push, 'origin', false));
        rig.sync.emitProgress(const ProgressEvent(1, 'push', 0.5, ''));
        await tester.pump();
        expect(push.progress, 0.5);
        rig.sync.pushGate!.complete();
        await tester.pump();
        expect(pushed(), isTrue);
        expect((push.ended, push.failure), (true, null));
        expect(rig.model.operations, isEmpty);
      });

      _rigTest('a push that fails in part ends with its failure; watched, the project shows it too', (tester) async {
        for (final watched in <bool>[false, true]) {
          final (_Rig rig, PushSheetModel sheet) = await sheetRig(
            tester,
            answer: (_) => pushResult(
              <String, List<PushRef>>{
                'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
              },
              failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected', hint: 'Fetch first'),
            ),
          );
          unawaited(sheet.push());
          await tester.pump();
          final SyncOperation push = rig.model.operations.single..watched = watched;
          rig.sync.pushGate!.complete();
          await tester.pump();
          expect(sheet.phase, PushSheetPhase.done);
          expect(push.failure, (reason: 'rejected\nFetch first', recorded: false));
          expect(
            rig.toasts.messages.map((message) => message.entry.kind),
            watched ? <ShellToastKind>[ShellToastKind.syncPushFailed] : isEmpty,
            reason: 'watched: $watched',
          );
        }
      });

      _rigTest("stopOperation stops it as the window's Stop does; the project's notifications show the stop too", (
        tester,
      ) async {
        final (_Rig rig, PushSheetModel sheet) = await sheetRig(tester);
        unawaited(sheet.push());
        await tester.pump();
        final SyncOperation push = rig.model.operations.single;
        rig.model.stopOperation(push);
        await tester.pump();
        expect(sheet.stopped, isNotNull, reason: "the window's stop note");
        expect((push.ended, push.failure), (true, null));
        expect(
          await _toastText(tester, rig.toasts),
          startsWith('Push stopped. origin may already have taken some bookmarks or tags'),
        );
      });

      _rigTest('retryOperation plans again and pushes; a Retry that cannot push ends with the earlier failure', (
        tester,
      ) async {
        var fail = true;
        final (_Rig rig, PushSheetModel sheet) = await sheetRig(
          tester,
          answer: (_) => fail
              ? pushResult(
                  <String, List<PushRef>>{
                    'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
                  },
                  failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected'),
                )
              : pushResult(<String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
                }, recorded: true),
        );
        rig.sync.pushGate = null;
        await sheet.push();
        await tester.pump();
        expect(sheet.phase, PushSheetPhase.done);
        const SyncFailure failure = (reason: 'rejected', recorded: false);

        fail = false;
        rig.sync.log.clear();
        final SyncOperation again = rig.model.retryOperation(
          SyncOperation(kind: SyncOperationKind.push, remotes: const <String>['origin'], failure: failure),
        )!;
        for (var i = 0; i < 8; i++) {
          await tester.pump();
        }
        expect(rig.sync.pushes, hasLength(1), reason: 'pushed again');
        expect((again.ended, again.failure), (true, null));

        // A sheet with nothing failed cannot retry: the run ends with the failure it had.
        final (_Rig other, _) = await sheetRig(tester);
        final SyncOperation refused = other.model.retryOperation(
          SyncOperation(kind: SyncOperationKind.push, remotes: const <String>['origin'], failure: failure),
        )!;
        for (var i = 0; i < 8; i++) {
          await tester.pump();
        }
        expect(other.sync.pushes, isEmpty);
        expect(refused.failure, failure);
      });

      _rigTest('a stop of a Retry that has not pushed yet ends it and nothing pushes', (tester) async {
        final (_Rig rig, PushSheetModel sheet) = await sheetRig(
          tester,
          answer: (_) => pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
            },
            failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected'),
          ),
        );
        rig.sync.pushGate = null;
        await sheet.push();
        await tester.pump();
        rig.sync.log.clear();
        final SyncOperation again = rig.model.retryOperation(
          SyncOperation(
            kind: SyncOperationKind.push,
            remotes: const <String>['origin'],
            failure: (reason: 'rejected', recorded: false),
          ),
        )!;
        rig.model.stopOperation(again);
        expect((again.ended, again.failure), (true, null));
        for (var i = 0; i < 8; i++) {
          await tester.pump();
        }
        expect(rig.sync.pushes, isEmpty);
      });
    });
  });
}

/// Whether [call] has ended, read later: a test cannot await a call that may be held.
ValueGetter<bool> _ended(Future<Object?> call) {
  var ended = false;
  unawaited(call.whenComplete(() => ended = true));
  return () => ended;
}

/// Disposes [rig] inside the test, as the project's scope goes when the project closes.
void _disposeEarly(_Rig rig) {
  _rigs.remove(rig);
  rig.dispose();
}

/// A widget test whose rigs are disposed at its end, before the pending-timer check.
void _rigTest(String description, WidgetTesterCallback body) => testWidgets(description, (tester) async {
  try {
    await body(tester);
  } finally {
    for (final _Rig rig in _rigs) {
      rig.dispose();
    }
    _rigs.clear();
  }
});

/// The log's records of every level from now until the test ends.
List<LogRecord> _logRecords() {
  final Level level = Logger.root.level;
  Logger.root.level = Level.ALL;
  final records = <LogRecord>[];
  final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
  addTearDown(() async {
    Logger.root.level = level;
    await logs.cancel();
  });
  return records;
}

/// The sync's messages among [records] that the release app writes to its log.
List<String> _released(List<LogRecord> records) => <String>[
  for (final LogRecord record in records)
    if (record.loggerName == 'zanshin.sync' && record.level >= Level.INFO) record.message,
];

/// The toast showing, built into [tester]'s tree; returns its text.
Future<String> _toastText(WidgetTester tester, ShellToasts toasts) async {
  await tester.pumpWidget(shellHost(Builder(builder: (context) => toasts.current!.build(context, () {}))));
  return tester
      .widget<RichText>(find.descendant(of: find.byType(ZsToast), matching: find.byType(RichText)).first)
      .text
      .toPlainText();
}

/// The texts of [rig]'s kept messages, also once the project was left.
Future<List<String>> _messages(WidgetTester tester, _Rig rig) async {
  await tester.pumpWidget(shellHost(const SizedBox(key: ValueKey<String>('host'))));
  final BuildContext context = tester.element(find.byKey(const ValueKey<String>('host')));
  return <String>[
    for (final ShellMessage message in rig.toasts.messages) message.entry.build(context, () {}).message.toPlainText(),
  ];
}

/// The conflicts of a checked-out commit, as `zanshin-jj` sends them: the paths padded to the longest one plus 3.
const _conflictsWarning = ZanshinWarning(
  code: ZanshinWarningCode.unresolvedConflicts,
  message:
      'There are unresolved conflicts at these paths:\n'
      'WWW.md           2-sided conflict\n'
      'lib/main.dart    2-sided conflict',
);

/// A warning without a line break that is wider than the toast, as `zanshin-jj` sends it.
const _identityWarning = ZanshinWarning(
  code: ZanshinWarningCode.identityMissing,
  message:
      'Name and email not configured. Until configured, your commits will be created with the empty identity, and '
      "can't be pushed to remotes.",
);

/// The toast showing paints every line of [warning], in mono, so its columns line up.
void _expectWarningPainted(WidgetTester tester, ZanshinWarning warning) {
  expectToastLinesPainted(tester);
  final InlineSpan message = tester.widget<ZsToast>(find.byType(ZsToast)).message;
  final InlineSpan? span = message.getSpanForPosition(
    TextPosition(offset: message.toPlainText().indexOf(warning.message)),
  );
  expect(span?.style?.fontFamily, ZsType.monoFamily);
}

RemoteRefChange _change(String name, {RemoteRefKind kind = RemoteRefKind.bookmark}) => RemoteRefChange(
  kind: kind,
  name: name,
  change: RemoteRefChangeKind.moved,
  oldCommitIds: const <String>['a'],
  newCommitId: 'b',
);
