// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/projects/projects_work.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/active_window_tracker.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/leave_operation.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/push_repo.dart';
import '../../helpers/shell_host.dart';

/// A leave sheet over a sync model with a fake port; the windows' leave guards reach it.
class _Rig {
  _Rig({this.poll = RemotePollSetting.off, FakeRemoteSync? sync}) : sync = sync ?? FakeRemoteSync() {
    sheet = LeaveSheetModel(sync: model, windows: windows);
  }

  final RemotePollSetting poll;
  final FakeRemoteSync sync;
  final toasts = ShellToasts();
  final graph = GraphViewModel();
  final windows = AppWindows(exitProcess: () async {});
  late final model = SyncModel(
    sync: sync,
    graph: graph,
    toasts: toasts,
    pollSetting: () => poll,
  );
  late final LeaveSheetModel sheet;

  /// Whether the test disposed [sheet] itself.
  var sheetDisposed = false;

  /// The kinds of the project's notifications.
  List<ShellToastKind?> get toastKinds => <ShellToastKind?>[
    for (final message in toasts.messages) message.entry.kind,
  ];

  /// Starts a fetch held until [FakeRemoteSync.fetchGate] opens.
  Future<void> holdFetch(WidgetTester tester) async {
    // The model reads the remotes first.
    await tester.pump();
    sync.fetchGate = Completer<void>();
    unawaited(model.fetch());
    await tester.pump();
  }

  /// Opens the Push window with [rows] to push to origin, lets the user [choose] there and starts its push, held until
  /// [FakeRemoteSync.pushGate] opens; [push] answers the real push. The dry runs find nothing to push while [canPlan] is
  /// false, and jj refuses them with what it throws.
  Future<PushSheetModel> holdWindowPush(
    WidgetTester tester,
    PushAnswer push, {
    ValueGetter<bool>? canPlan,
    List<String> rows = const <String>['main'],
    ValueChanged<PushSheetModel>? choose,
  }) async {
    sync.pushAnswer = (request) =>
        !request.dryRun ? push(request) : _planned(request, canPlan?.call() ?? true ? rows : const <String>[]);
    await tester.pump();
    model.openPush();
    await _settle(tester);
    final PushSheetModel window = model.pushSheet!;
    if (choose != null) {
      choose(window);
      await _settle(tester);
    }
    sync.pushGate = Completer<void>();
    unawaited(window.push());
    await tester.pump();
    return window;
  }

  /// Starts [_request] without the window, held until [FakeRemoteSync.pushGate] opens; [push] answers it.
  Future<void> holdPushNow(WidgetTester tester, PushAnswer push) async {
    sync
      ..pushAnswer = push
      ..pushGate = Completer<void>();
    await tester.pump();
    unawaited(model.pushNow(_request));
    await tester.pump();
  }

  void dispose() {
    if (!sheetDisposed) {
      sheet.dispose();
    }
    model.dispose();
    toasts.dispose();
    graph.dispose();
  }
}

/// A test's body over its rig.
typedef _RigBody = Future<void> Function(WidgetTester tester, _Rig rig);

const _refused = ZanshinFfiException('jj.network_error', 'no route to host');

/// jj's refusal of every dry run while the config has a broken template.
const _broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');

/// Why a push sent nothing: another program changed the remotes it would go to.
const _remotesChanged =
    'jj’s default push remotes changed, so nothing was pushed.\nThe Push window shows the new ones.';

const _request = PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['feat']);

void main() {
  setUpIconRegistry();

  _rigTest('with nothing running, a leave goes at once and no sheet shows', (tester, rig) async {
    expect(await rig.windows.mayClose(kind: LeaveKind.quit), isTrue);
    expect(rig.sheet.shown, isFalse);
  });

  _rigTest('a running fetch asks; Wait waits for it, its end lets the leave go and the sheet plays its exit', (
    tester,
    rig,
  ) async {
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose(kind: LeaveKind.switchProject));
    await tester.pump();
    expect((rig.sheet.shown, rig.sheet.kind, rig.sheet.phase), (true, LeaveKind.switchProject, LeavePhase.asking));
    expect(rig.sheet.operations.single, _kind(SyncOperationKind.fetch));

    expect(await rig.sheet.ask(LeaveKind.quit), isFalse, reason: 'a second ask leaves the shown sheet alone');
    expect(rig.sheet.kind, LeaveKind.switchProject);

    rig.sheet.wait();
    expect(rig.sheet.phase, LeavePhase.waiting);
    rig.sheet.wait();
    expect(rig.sheet.phase, LeavePhase.waiting, reason: 'a second press does nothing more');
    await tester.pump();
    expect(answer(), isNull);

    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(answer(), isTrue);
    expect((rig.sheet.shown, rig.sheet.closing), (true, true));
    rig.sheet.closed();
    expect(rig.sheet.shown, isFalse);
  });

  _rigTest('Cancel keeps the project open and the fetch runs on', (tester, rig) async {
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.cancel();
    await tester.pump();
    expect(answer(), isFalse);
    expect(rig.model.fetching, isTrue);
    expect(rig.sync.log, isNot(contains('cancel fetch')));
  });

  _rigTest('Stop stops the fetch as its own Stop does, then the leave goes', (tester, rig) async {
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.stop();
    await tester.pump();
    expect(rig.sync.log, contains('cancel fetch'));
    expect(answer(), isTrue);
  });

  _rigTest('a failed fetch turns the sheet to its failure; Retry runs it again and waits, Keep Open stays', (
    tester,
    rig,
  ) async {
    rig.sync.fetchAnswer = () => throw _refused;
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.wait();
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single.failure, (reason: 'no route to host', recorded: false));
    expect(answer(), isNull);

    rig.sync
      ..fetchGate = Completer<void>()
      ..log.clear();
    rig.sheet.retry();
    expect(rig.sheet.phase, LeavePhase.waiting);
    await tester.pump();
    expect(rig.sync.log, <String>['fetch']);
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed, reason: 'it failed again');

    rig.sheet.cancel();
    expect(answer(), isNull);
    await tester.pump();
    expect(answer(), isFalse);
  });

  _rigTest('Close Anyway leaves after a failure; a Retry that succeeds leaves too', (tester, rig) async {
    for (final retry in <bool>[false, true]) {
      rig.sync.fetchAnswer = () => throw _refused;
      await rig.holdFetch(tester);
      final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
      await tester.pump();
      rig.sync.fetchGate!.complete();
      await tester.pump();
      expect(rig.sheet.phase, LeavePhase.failed, reason: 'an end while it asks settles it too');
      if (retry) {
        rig.sync
          ..fetchGate = null
          ..fetchAnswer = fetchResult;
        rig.sheet.retry();
      } else {
        rig.sheet.leaveAnyway();
      }
      await tester.pump();
      expect(answer(), isTrue, reason: 'retry: $retry');
      rig.sheet.closed();
    }
  });

  _rigTest('an operation that succeeds while the sheet asks lets the leave go and the sheet plays its exit', (
    tester,
    rig,
  ) async {
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.asking);
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(answer(), isTrue);
    expect((rig.sheet.shown, rig.sheet.closing), (true, true));
  });

  _rigTest('with only a check of the remotes running, a leave goes at once, no sheet shows and the check runs on', (
    tester,
    rig,
  ) async {
    rig.sync.changesGate = Completer<void>();
    await tester.pump();
    unawaited(rig.model.poll());
    await tester.pump();
    expect(rig.sync.log, contains('changes origin'));
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    expect(answer(), isTrue);
    expect(rig.sheet.shown, isFalse);
    expect(rig.sync.log, isNot(contains('cancel changes origin')));
    rig.sync.changesGate!.complete();
    await tester.pump();
  }, poll: RemotePollSetting.fiveMinutes);

  _rigTest("the Push window's push failing while the sheet waits turns it to the failure, in the notifications too", (
    tester,
    rig,
  ) async {
    await rig.holdWindowPush(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    expect(rig.sheet.operations.single, _kind(SyncOperationKind.push));
    rig.sheet.wait();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single.failure, (reason: 'rejected\nFetch first', recorded: false));
    expect(rig.toastKinds, <ShellToastKind>[ShellToastKind.syncPushFailed]);
    expect(answer(), isNull);
  });

  _rigTest('a push without the window that fails turns the sheet to its failure, recorded by jj or not', (
    tester,
    rig,
  ) async {
    for (final recorded in <bool>[false, true]) {
      await rig.holdPushNow(tester, (request) => _rejected(request, recorded: recorded));
      final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
      await tester.pump();
      rig.sheet.wait();
      rig.sync.pushGate!.complete();
      await tester.pump();
      expect(rig.sheet.phase, LeavePhase.failed, reason: 'recorded: $recorded');
      expect(rig.sheet.operations.single.failure, (reason: 'rejected\nFetch first', recorded: recorded));
      rig.sheet.cancel();
      await tester.pump();
      expect(answer(), isFalse);
      rig.sheet.closed();
    }
  });

  group("the second of the Push window's two pushes runs", () {
    /// Holds the push of `beta` to origin; the one of `main` to both remotes is through. [reply] answers each push.
    Future<(_Rig, PushRepo, ValueGetter<bool?>)> holdSecond(WidgetTester tester, PushReply reply) async {
      final repo = PushRepo(<RepoRef>[
        RepoRef('main', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
        RepoRef('beta', on: const <String, OnRemote>{'origin': OnRemote.older}),
        RepoRef('docs', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
      ]);
      final rig = _Rig(sync: repo);
      addTearDown(rig.dispose);
      await tester.pump();
      rig.model.openPush();
      await _settle(tester);
      final PushSheetModel window = rig.model.pushSheet!..toggle((kind: PushRefKind.bookmark, name: 'docs'));
      await _settle(tester);
      repo.answerPush = (request, result) {
        if (request.bookmarks.contains('main')) {
          repo.pushGate = Completer<void>();
        }
        return reply(request, result);
      };
      unawaited(window.push());
      await _settle(tester);
      expect(repo.pushes, hasLength(2));
      final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
      await tester.pump();
      expect(rig.sheet.operations.single, _kind(SyncOperationKind.push));
      return (rig, repo, answer);
    }

    testWidgets('Wait waits for its end; a failure there keeps the sheet, and Retry sends the rest', (tester) async {
      var fail = true;
      final (_Rig rig, PushRepo repo, ValueGetter<bool?> answer) = await holdSecond(
        tester,
        (request, result) => fail && request.bookmarks.contains('beta') ? throw _refused : result,
      );
      rig.sheet.wait();
      await tester.pump();
      expect((answer(), rig.sheet.phase), (null, LeavePhase.waiting));
      repo.pushGate!.complete();
      repo.pushGate = null;
      await _settle(tester);
      expect(rig.sheet.phase, LeavePhase.failed);
      expect(rig.sheet.operations.single.failure, (reason: 'no route to host', recorded: true));

      fail = false;
      repo.log.clear();
      rig.sheet.retry();
      await _settle(tester);
      await _settle(tester);
      expect(answer(), isTrue);
      expect(repo.pushes, hasLength(1));
      expect(repo.onRemotes, <String>{'origin main', 'upstream main', 'origin beta'});
    });

    testWidgets('Stop stops it, and the leave goes without a failure', (tester) async {
      final (_Rig rig, PushRepo repo, ValueGetter<bool?> answer) = await holdSecond(tester, (_, result) => result);
      rig.sheet.stop();
      await _settle(tester);
      expect(answer(), isTrue);
      expect(rig.sheet.phase, isNot(LeavePhase.failed));
      expect(repo.onRemotes, <String>{'origin main', 'upstream main'});
    });
  });

  _rigTest("Stop stops the Push window's push as the window's Stop does, with its stop note, then the leave goes", (
    tester,
    rig,
  ) async {
    final PushSheetModel window = await rig.holdWindowPush(tester, _pushed);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.stop();
    await tester.pump();
    expect(rig.sync.log.where((entry) => entry.startsWith('cancel jj git push')), hasLength(1));
    expect(window.stopped, isNotNull);
    expect(rig.toastKinds, hasLength(1));
    expect(
      await _toastText(tester, rig.toasts),
      startsWith('Push stopped. origin may already have taken some bookmarks or tags'),
    );
    expect(answer(), isTrue);
  });

  _rigTest('Stop stops the push without the window as its own Stop does, with its stop note, then the leave goes', (
    tester,
    rig,
  ) async {
    await rig.holdPushNow(tester, _pushed);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.stop();
    await tester.pump();
    expect(rig.sync.log.where((entry) => entry.startsWith('cancel jj git push')), hasLength(1));
    expect(
      await _toastText(tester, rig.toasts),
      startsWith('Push stopped. origin may already have taken some bookmarks or tags'),
    );
    expect(answer(), isTrue);
  });

  _rigTest('Retry pushes the push without the window again with the same request', (tester, rig) async {
    await rig.holdPushNow(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    rig.sync
      ..pushGate = null
      ..pushAnswer = _pushed
      ..log.clear();
    rig.sheet.retry();
    await tester.pump();
    expect(rig.sync.pushes, <String>[_request.asPush.toString()]);
    expect(answer(), isTrue);
  });

  _rigTest("Retry plans the Push window's push again and pushes; it stays failed when nothing can push", (
    tester,
    rig,
  ) async {
    for (final canPush in <bool>[false, true]) {
      var fail = true;
      var canPlan = true;
      await rig.holdWindowPush(
        tester,
        (request) => fail ? _rejected(request) : _pushed(request),
        canPlan: () => canPlan,
      );
      final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
      await tester.pump();
      rig.sync.pushGate!.complete();
      await tester.pump();
      expect(rig.sheet.phase, LeavePhase.failed);

      fail = false;
      canPlan = canPush;
      rig.sync
        ..pushGate = null
        ..log.clear();
      rig.sheet.retry();
      expect(rig.sheet.phase, LeavePhase.waiting);
      await _settle(tester);
      expect(rig.sync.pushes, hasLength(canPush ? 1 : 0), reason: 'canPush: $canPush');
      expect(answer(), canPush ? isTrue : isNull);
      if (!canPush) {
        expect(rig.sheet.phase, LeavePhase.failed);
        expect(rig.sheet.operations.single.failure, (reason: 'rejected\nFetch first', recorded: false));
        rig.sheet.cancel();
        await tester.pump();
        rig.sheet.closed();
        rig.model.pushSheetClosed();
        await tester.pump();
      }
    }
  });

  for (final (String name, PushAnswer failed, ValueChanged<PushSheetModel>? choose, String command, int reports)
      in <(String, PushAnswer, ValueChanged<PushSheetModel>?, String, int)>[
        ('a push that jj refused', (_) => throw _refused, null, 'jj git push', 1),
        (
          'a refused push of rows ticked by hand',
          (_) => throw _refused,
          (window) => window.toggle((kind: PushRefKind.bookmark, name: 'wip')),
          'jj git push --bookmark main',
          1,
        ),
        // The part that jj recorded is reported too.
        ('a push that jj recorded in part', (request) => _rejected(request, recorded: true), null, 'jj git push', 2),
      ]) {
    _rigTest('Retry after a Retry that could not plan plans again and pushes the same push once: $name', (
      tester,
      rig,
    ) async {
      var fail = true;
      var broken = false;
      await rig.holdWindowPush(
        tester,
        (request) => fail ? failed(request) : _pushed(request),
        canPlan: () => broken ? throw _broken : true,
        rows: const <String>['main', 'wip'],
        choose: choose,
      );
      final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
      await tester.pump();
      rig.sync.pushGate!.complete();
      await tester.pump();
      expect(rig.sheet.phase, LeavePhase.failed);
      expect(rig.sync.pushes, <String>[command]);

      fail = false;
      broken = true;
      rig.sync
        ..pushGate = null
        ..log.clear();
      rig.sheet.retry();
      await _settle(tester);
      expect((rig.sheet.phase, answer()), (LeavePhase.failed, null));
      expect(rig.sync.pushes, isEmpty);

      broken = false;
      rig.sheet.retry();
      await _settle(tester);
      expect(rig.sync.pushes, <String>[command]);
      expect(answer(), isTrue);
      expect(rig.toastKinds.where((kind) => kind == null), hasLength(reports));
      expect(<int>{for (final message in rig.toasts.messages) message.times}, <int>{1}, reason: 'each reported once');
    });
  }

  for (final (String why, ValueGetter<bool> canPlan) in <(String, ValueGetter<bool>)>[
    ('jj refuses the dry runs', () => throw _broken),
    ('the dry runs find nothing to push', () => false),
  ]) {
    _rigTest('each Retry while $why plans again, pushes nothing and shows the earlier failure again', (
      tester,
      rig,
    ) async {
      var failed = false;
      await rig.holdWindowPush(tester, (_) => throw _refused, canPlan: () => !failed || canPlan());
      final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
      await tester.pump();
      rig.sync.pushGate!.complete();
      await tester.pump();
      failed = true;
      rig.sync.pushGate = null;
      for (final retry in <int>[1, 2]) {
        rig.sync.log.clear();
        rig.sheet.retry();
        expect(rig.sheet.phase, LeavePhase.waiting);
        await _settle(tester);
        expect(rig.sheet.phase, LeavePhase.failed);
        expect(rig.sheet.operations.single.failure, (reason: 'no route to host', recorded: false));
        expect(rig.sync.log, contains('jj git push --dry-run'), reason: 'Retry $retry plans');
        expect(rig.sync.pushes, isEmpty);
        expect(answer(), isNull);
      }
    });
  }

  _rigTest('Retry after a push of rows ticked by hand that jj recorded in part pushes the rows still to push', (
    tester,
    rig,
  ) async {
    var fail = true;
    final rows = <String>['main', 'wip', 'docs'];
    await rig.holdWindowPush(
      tester,
      (request) => fail ? _rejected(request, recorded: true) : _pushed(request),
      rows: rows,
      choose: (window) => window.toggle((kind: PushRefKind.bookmark, name: 'docs')),
    );
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(
      (rig.sheet.phase, rig.sync.pushes.single),
      (
        LeavePhase.failed,
        'jj git push --bookmark main --bookmark wip',
      ),
    );

    // origin took main: jj lists no ref that is up to date.
    rows.remove('main');
    fail = false;
    rig.sync
      ..pushGate = null
      ..log.clear();
    rig.sheet.retry();
    await _settle(tester);
    expect(rig.sync.pushes, <String>['jj git push --bookmark wip']);
    expect(answer(), isTrue);
  });

  _rigTest('Retry after jj refused the push and the user made another choice in the Push window pushes that choice', (
    tester,
    rig,
  ) async {
    var refuse = true;
    final PushSheetModel window = await rig.holdWindowPush(
      tester,
      (request) => refuse ? throw _refused : _pushed(request),
    );
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);

    window.setMode(PushMode.tracked);
    await _settle(tester);
    expect(window.pushError, isNull);
    refuse = false;
    rig.sync
      ..pushGate = null
      ..log.clear();
    rig.sheet.retry();
    await _settle(tester);
    expect(rig.sync.pushes, <String>['jj git push --tracked']);
    expect(answer(), isTrue);
  });

  _rigTest("a Retry of the Push window's push that fails again shows that failure in the notifications too", (
    tester,
    rig,
  ) async {
    await rig.holdWindowPush(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.toastKinds, <ShellToastKind>[ShellToastKind.syncPushFailed]);

    rig.sync.pushGate = null;
    rig.sheet.retry();
    await _settle(tester);
    expect(rig.sync.pushes, hasLength(2));
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.toastKinds, <ShellToastKind>[ShellToastKind.syncPushFailed]);
    expect(rig.toasts.messages.single.times, 2, reason: 'the second failure shows again');
    expect(answer(), isNull);
  });

  _rigTest("a Retry after a push that jj recorded in part reports that push, as the window's Done would", (
    tester,
    rig,
  ) async {
    var fail = true;
    await rig.holdWindowPush(tester, (request) => fail ? _rejected(request, recorded: true) : _pushed(request));
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.toastKinds, <ShellToastKind>[ShellToastKind.syncPushFailed]);

    fail = false;
    rig.sync.pushGate = null;
    rig.sheet.retry();
    await _settle(tester);
    expect(answer(), isTrue);
    expect(rig.toastKinds, <ShellToastKind?>[null, null, ShellToastKind.syncPushFailed], reason: 'both pushes report');
  });

  _rigTest('closing the Push window before its Retry pushes ends that Retry: nothing pushes and the leave goes', (
    tester,
    rig,
  ) async {
    await rig.holdWindowPush(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);

    rig.sync
      ..pushGate = null
      ..log.clear();
    rig.sheet.retry();
    rig.model.pushSheetClosed();
    await _settle(tester);
    expect(rig.sync.pushes, isEmpty);
    expect(answer(), isTrue);
  });

  for (final early in <bool>[false, true]) {
    _rigTest(
      "a push that finds jj's default push remotes changed pushes nothing and turns the sheet to its failure; Retry "
      'pushes to the new default (pressed ${early ? 'while the dry runs are out' : 'on a checked command'})',
      (
        tester,
        rig,
      ) async {
        rig.sync
          ..config = const PushConfig(gitPush: '"origin"')
          ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            for (final String remote in request.remotes ?? rig.sync.pushRemoteNames) remote: <PushRef>[pushRef('main')],
          });
        await tester.pump();
        final Completer<void>? dryRuns = rig.sync.dryRunGate = early ? Completer<void>() : null;
        rig.model.openPush();
        await _settle(tester);
        final PushSheetModel window = rig.model.pushSheet!;
        expect((window.canPush, window.checking), (true, early));

        rig.sync
          ..names = <String>['origin', 'upstream']
          ..pushRemoteNames = <String>['upstream']
          ..config = const PushConfig(gitPush: '"upstream"');
        unawaited(window.push());
        final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
        expect(rig.sheet.operations.single, _kind(SyncOperationKind.push));
        rig.sheet.wait();
        rig.sync.dryRunGate = null;
        dryRuns?.complete();
        await _settle(tester);
        expect(rig.sync.pushes, isEmpty);
        expect((rig.sheet.phase, answer()), (LeavePhase.failed, null));
        expect(rig.sheet.operations.single.failure, (reason: _remotesChanged, recorded: false));
        expect(rig.toastKinds, <ShellToastKind>[ShellToastKind.syncPushFailed]);
        expect(window.phase, PushSheetPhase.ready);
        expect(window.chosen, <String>['upstream']);

        rig.sheet.retry();
        await _settle(tester);
        expect(rig.sync.pushes, <String>['jj git push']);
        expect(answer(), isTrue);
      },
    );
  }

  for (final changed in <bool>[false, true]) {
    _rigTest(
      'Retry while the Push window reads its remotes again after a refused push '
      '${changed ? 'pushes nothing when they are others now, which nobody has said' : 'pushes the same again'}',
      (tester, rig) async {
        const command = 'jj git push --remote origin --remote upstream';
        rig.sync.names = <String>['origin', 'upstream'];
        var refuse = true;
        final PushSheetModel window = await rig.holdWindowPush(
          tester,
          (request) => refuse ? throw _refused : _pushed(request),
          choose: (window) => window.toggleRemote('upstream'),
        );
        expect(rig.sync.pushes, <String>[command]);
        final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
        await tester.pump();
        rig.sync.pushGate!.complete();
        await tester.pump();
        expect(rig.sheet.phase, LeavePhase.failed);

        refuse = false;
        final Completer<void> names = rig.sync.namesGate = Completer<void>();
        rig.sync
          ..pushGate = null
          ..log.clear();
        if (changed) {
          rig.sync
            ..names = <String>['backup', 'origin', 'upstream']
            ..pushRemoteNames = <String>['backup'];
        }
        unawaited(window.reloadRemotes());
        rig.sheet.retry();
        await _settle(tester);
        rig.sync.namesGate = null;
        names.complete();
        await _settle(tester);
        expect(window.chosen, changed ? <String>['backup'] : <String>['origin', 'upstream']);
        expect(rig.sync.pushes, <String>[if (!changed) command]);
        expect(answer(), changed ? isNull : isTrue);
        if (changed) {
          expect(rig.sheet.phase, LeavePhase.failed);
          expect(rig.sheet.operations.single.failure, (reason: 'no route to host', recorded: false));
        }
      },
    );
  }

  _rigTest('a push without the window that throws something other than a jj error turns the sheet to its failure', (
    tester,
    rig,
  ) async {
    await rig.holdPushNow(tester, (_) => throw StateError('the port went away'));
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.wait();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single.failure, (reason: 'Bad state: the port went away', recorded: false));
    expect(answer(), isNull);
  });

  _rigTest('an operation that starts while the sheet shows a failure is not watched; Close Anyway asks about it', (
    tester,
    rig,
  ) async {
    await rig.holdWindowPush(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);

    await rig.holdFetch(tester);
    expect(rig.model.fetching, isTrue);
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single, _kind(SyncOperationKind.push));
    final LeaveOperation fetch = rig.model.operations.singleWhere((operation) => !operation.ended);
    expect(fetch.watched, isFalse);

    rig.sheet.leaveAnyway();
    expect(rig.sheet.phase, LeavePhase.asking);
    expect(rig.sheet.operations, <LeaveOperation>[fetch]);
    expect(fetch.watched, isTrue);
    await tester.pump();
    expect(answer(), isNull, reason: 'the fetch is asked about first');
    rig.sheet.wait();
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(answer(), isTrue);
  });

  _rigTest('Retry on a failure waits for an operation that started meanwhile too', (tester, rig) async {
    await rig.holdWindowPush(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sync.pushGate!.complete();
    await tester.pump();
    await rig.holdFetch(tester);
    final LeaveOperation fetch = rig.model.operations.singleWhere((operation) => !operation.ended);

    rig.sync.pushGate = null;
    rig.sheet.retry();
    expect(rig.sheet.phase, LeavePhase.waiting);
    expect(rig.sheet.operations, contains(fetch));
    expect(fetch.watched, isTrue);
    await _settle(tester);
    expect(answer(), isNull, reason: 'the fetch still runs');
    rig.sync.fetchGate!.complete();
    await _settle(tester);
    expect(answer(), isNull, reason: 'the push could not run while the fetch ran');
  });

  _rigTest("a quit sheet keeps a fetch's failure while a clone starts; Quit Anyway asks about the clone", (
    tester,
    rig,
  ) async {
    rig.sync.fetchAnswer = () => throw _refused;
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);

    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single, _kind(SyncOperationKind.fetch));

    rig.sheet.leaveAnyway();
    expect(rig.sheet.phase, LeavePhase.asking);
    expect(rig.sheet.operations, <LeaveOperation>[clone]);
    await tester.pump();
    expect(answer(), isNull, reason: 'the clone is asked about first');
    rig.sheet
      ..wait()
      ..endWork(clone);
    await tester.pump();
    expect(answer(), isTrue);
  });

  _rigTest("after Cancel the Push window's push is no longer watched: its failure stays in the window", (
    tester,
    rig,
  ) async {
    await rig.holdWindowPush(tester, _rejected);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.cancel();
    await tester.pump();
    expect(answer(), isFalse);
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.model.pushSheet?.phase, PushSheetPhase.done);
    expect(rig.toastKinds, isEmpty);
  });

  _rigTest('Stop after Wait leaves even when the operation, too late to stop, still fails', (tester, rig) async {
    rig.sync
      ..fetchAnswer = (() => throw _refused)
      ..cancelTooLate = true;
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet
      ..wait()
      ..stop();
    await tester.pump();
    expect(answer(), isNull, reason: 'the fetch still runs');
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, isNot(LeavePhase.failed));
    expect(answer(), isTrue);
  });

  _rigTest('a push that jj refuses turns the sheet to its failure, with or without the Push window', (
    tester,
    rig,
  ) async {
    const refusal = ZanshinFfiException('jj.network_error', 'could not read Username');
    await rig.holdPushNow(tester, (_) => throw refusal);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.wait();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single.failure, (reason: 'could not read Username', recorded: false));
    expect(answer(), isNull);
    rig.sheet.cancel();
    await tester.pump();
    rig.sheet.closed();

    final PushSheetModel window = await rig.holdWindowPush(tester, (_) => throw refusal);
    final ValueGetter<bool?> windowAnswer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.wait();
    rig.sync.pushGate!.complete();
    await tester.pump();
    expect(window.pushError, refusal);
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single.failure, (reason: 'could not read Username', recorded: false));
    expect(windowAnswer(), isNull);
  });

  _rigTest("the Projects window's close asks about its clone alone, on that window, and waits for the clone", (
    tester,
    rig,
  ) async {
    await rig.holdFetch(tester);
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> answer = _answer(rig.sheet.askProjectsClose());
    await tester.pump();
    expect((rig.sheet.kind, rig.sheet.window, clone.watched), (LeaveKind.close, projectsWindowKey, true));
    expect(rig.sheet.operations, <LeaveOperation>[clone]);
    rig.sheet.wait();
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect(answer(), isNull, reason: 'the fetch is not its concern');
    rig.sheet.endWork(clone);
    await tester.pump();
    expect(answer(), isTrue);
  });

  _rigTest("a project's close and a switch leave the clone alone; a quit asks about it", (tester, rig) async {
    rig.sheet.startWork(_clone());
    expect(await rig.windows.mayClose(), isTrue);
    expect(await rig.windows.mayClose(kind: LeaveKind.switchProject), isTrue);
    expect(rig.sheet.shown, isFalse);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect((rig.sheet.kind, rig.sheet.window), (LeaveKind.quit, projectsWindowKey));
    expect(answer(), isNull);
    rig.sheet.cancel();
    await tester.pump();
    expect(answer(), isFalse);
  });

  _rigTest('a quit about a fetch and a clone lists the fetch first and shows on the key one of the two windows', (
    tester,
    rig,
  ) async {
    await rig.holdFetch(tester);
    final windows = _KeyWindows();
    final tracker = _Tracker();
    final sheet = LeaveSheetModel(windows: windows, sync: rig.model, tracker: tracker);
    try {
      final ProjectsOperation clone = _clone();
      sheet.startWork(clone);
      Future<String> windowOfQuit() async {
        unawaited(windows.mayClose(kind: LeaveKind.quit));
        await tester.pump();
        final String window = sheet.window;
        sheet.cancel();
        return window;
      }

      expect(await windowOfQuit(), mainWindowKey, reason: 'no key window known');
      expect(sheet.operations, <Matcher>[_kind(SyncOperationKind.fetch), same(clone)]);
      tracker.keyView = 7;
      windows.key = projectsWindowKey;
      expect(await windowOfQuit(), projectsWindowKey);
      windows.key = mainWindowKey;
      expect(await windowOfQuit(), mainWindowKey);
    } finally {
      sheet.dispose();
      tracker.dispose();
      rig.sync.fetchGate!.complete();
      await tester.pump();
    }
  });

  _rigTest('opening from the Projects window with no clone or creation running goes at once, a fetch running or not', (
    tester,
    rig,
  ) async {
    expect(await rig.sheet.askProjectsOpen(), isTrue);
    await rig.holdFetch(tester);
    expect(await rig.sheet.askProjectsOpen(), isTrue);
    expect((rig.sheet.shown, rig.sheet.opening), (false, false));
    expect(rig.sheet.working, isFalse, reason: "a fetch is not the Projects window's work");
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    expect(rig.sheet.working, isTrue);
    expect((rig.sheet.workingBesides(null), rig.sheet.workingBesides(clone)), (true, false));
    final creation = ProjectsOperation(kind: ProjectsOperationKind.creation, folder: '~/plain');
    rig.sheet.startWork(creation);
    expect((rig.sheet.workingBesides(clone), rig.sheet.workingBesides(creation)), (true, true));
    rig.sheet.endWork(creation);
    expect(rig.sheet.workingBesides(clone), isFalse);
    rig.sheet.endWork(clone);
    expect(rig.sheet.working, isFalse);
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest('opening during a clone asks on the Projects window about the clone and the fetch; opening while it shows', (
    tester,
    rig,
  ) async {
    await rig.holdFetch(tester);
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    expect(rig.sheet.opening, isFalse);
    final ValueGetter<bool?> first = _answer(rig.sheet.askProjectsOpen());
    await tester.pump();
    expect((rig.sheet.kind, rig.sheet.window, rig.sheet.opening), (LeaveKind.open, projectsWindowKey, true));
    expect(rig.sheet.operations, <Matcher>[_kind(SyncOperationKind.fetch), same(clone)]);
    rig.sheet.cancel();
    await tester.pump();
    expect((first(), rig.sheet.opening), (false, false));
    rig.sheet.closed();

    final ValueGetter<bool?> second = _answer(rig.sheet.askProjectsOpen());
    rig.sheet.wait();
    expect(rig.sheet.opening, isTrue, reason: 'it waits');
    rig.sheet.endWork(clone, failure: (reason: 'no route', recorded: false));
    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect((rig.sheet.phase, rig.sheet.opening, second()), (LeavePhase.failed, true, null));
    rig.sheet.leaveAnyway();
    await tester.pump();
    expect((second(), rig.sheet.opening), (true, false));
  });

  _rigTest('closesProject while the sheet asks, waits or shows a failure for a quit, not for the Projects window', (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
    expect((rig.sheet.shown, rig.sheet.closesProject), (true, false));

    final ValueGetter<bool?> quit = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect((close(), rig.sheet.phase, rig.sheet.closesProject), (false, LeavePhase.asking, true));
    rig.sheet.wait();
    expect((rig.sheet.phase, rig.sheet.closesProject), (LeavePhase.waiting, true));
    rig.sheet.endWork(clone, failure: (reason: 'no route', recorded: false));
    expect((rig.sheet.phase, rig.sheet.closesProject), (LeavePhase.failed, true));
    rig.sheet.cancel();
    await tester.pump();
    expect((quit(), rig.sheet.shown, rig.sheet.closesProject), (false, true, false), reason: 'only its exit plays');
  });

  _rigTest('closesProject while the sheet asks about the push for closing the project, not for a switch', (
    tester,
    rig,
  ) async {
    await rig.holdPushNow(tester, _pushed);
    for (final (LeaveKind kind, bool closes) in <(LeaveKind, bool)>[
      (LeaveKind.close, true),
      (LeaveKind.switchProject, false),
    ]) {
      unawaited(rig.sheet.ask(kind));
      expect((rig.sheet.shown, rig.sheet.closesProject), (true, closes), reason: '$kind');
      rig.sheet
        ..cancel()
        ..closed();
    }
    rig.sync.pushGate!.complete();
    await tester.pump();
  });

  _rigTest('opening from a Projects window that came back shows its later quit sheet there again', (
    tester,
    rig,
  ) async {
    rig.sheet
      ..startWork(_clone())
      ..projectsWindowGone();
    await tester.pump();
    unawaited(rig.sheet.askProjectsOpen());
    await tester.pump();
    rig.sheet
      ..cancel()
      ..closed();
    unawaited(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect(rig.sheet.window, projectsWindowKey);
    rig.sheet.cancel();
  });

  _rigTest('Stop stops the clone, and its end leaves whatever it was; a creation cannot stop', (tester, rig) async {
    var stopped = 0;
    final ProjectsOperation clone = _clone(stop: () => stopped++);
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> answer = _answer(rig.sheet.askProjectsClose());
    await tester.pump();
    expect(clone.canStop, isTrue);
    rig.sheet.stop();
    expect(stopped, 1);
    expect(answer(), isNull);
    rig.sheet.endWork(clone, failure: (reason: 'cancelled', recorded: false));
    await tester.pump();
    expect(answer(), isTrue);
    expect(ProjectsOperation(kind: ProjectsOperationKind.creation, folder: '~/plain').canStop, isFalse);
  });

  _rigTest('a failed clone asks to leave anyway; Retry waits for the clone its retry starts', (tester, rig) async {
    ProjectsOperation? again;
    var busy = true;
    final ProjectsOperation clone = _clone(
      retry: () {
        if (busy) {
          return null;
        }
        rig.sheet.startWork(again = _clone());
        return again;
      },
    );
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> answer = _answer(rig.sheet.askProjectsClose());
    rig.sheet
      ..wait()
      ..endWork(clone, failure: (reason: 'no route', recorded: false));
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(rig.sheet.operations.single.failure, (reason: 'no route', recorded: false));
    expect(answer(), isNull);

    rig.sheet.retry();
    expect(rig.sheet.phase, LeavePhase.failed, reason: 'no clone could start');
    busy = false;
    rig.sheet.retry();
    expect(rig.sheet.phase, LeavePhase.waiting);
    expect(rig.sheet.operations, <LeaveOperation>[again!]);
    rig.sheet.endWork(again!);
    await tester.pump();
    expect(answer(), isTrue);
  });

  const SyncFailure noRoute = (reason: 'no route', recorded: false);

  for (final (String answer, bool answered, void Function(LeaveSheetModel sheet) press)
      in <(String, bool, void Function(LeaveSheetModel sheet))>[
        ('Keep Open', false, (sheet) => sheet.cancel()),
        ('Close Anyway', true, (sheet) => sheet.leaveAnyway()),
        ('Retry', true, (sheet) => sheet.retry()),
      ]) {
    _rigTest('a failure the sheet shows is seen and covered; $answer ${answered ? 'answers' : 'does not answer'} it', (
      tester,
      rig,
    ) async {
      final ProjectsOperation clone = _clone(
        retry: () {
          final ProjectsOperation again = _clone();
          rig.sheet.startWork(again);
          return again;
        },
      );
      rig.sheet.startWork(clone);
      expect(rig.sheet.covers(clone), isFalse);
      unawaited(rig.sheet.askProjectsClose());
      expect((rig.sheet.covers(clone), clone.seen), (true, false));
      rig.sheet.endWork(clone, failure: noRoute);
      expect((rig.sheet.covers(clone), clone.seen, clone.answered), (true, true, false));

      press(rig.sheet);
      expect((rig.sheet.covers(clone), clone.seen, clone.answered), (false, true, answered));
      rig.sheet.cancel();
      await tester.pump();
    });
  }

  _rigTest('a clone that fails after Stop is seen and answered, although the sheet shows no failure', (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
    rig.sheet
      ..stop()
      ..endWork(clone, failure: noRoute);
    await tester.pump();
    expect((close(), clone.seen, clone.answered), (true, true, true));
  });

  _rigTest('a clone that fails after Cancel is not seen', (tester, rig) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    unawaited(rig.sheet.askProjectsClose());
    rig.sheet
      ..wait()
      ..cancel()
      ..endWork(clone, failure: noRoute);
    await tester.pump();
    expect((clone.seen, rig.sheet.covers(clone)), (false, false));
  });

  _rigTest('Close Anyway that asks about a clone that started meanwhile still covers the failed one; Cancel does not '
      'answer its failure', (tester, rig) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    unawaited(rig.sheet.askProjectsClose());
    rig.sheet
      ..endWork(clone, failure: noRoute)
      ..startWork(_clone())
      ..leaveAnyway();
    expect((rig.sheet.phase, rig.sheet.covers(clone)), (LeavePhase.asking, true));
    rig.sheet.cancel();
    await tester.pump();
    expect((rig.sheet.covers(clone), clone.answered), (false, false));
  });

  _rigTest('the sheet stands on the Projects window until its exit ended; a quit that asks about a fetch does not', (
    tester,
    rig,
  ) async {
    expect(rig.sheet.onProjectsWindow, isFalse);
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    unawaited(rig.sheet.askProjectsClose());
    expect(rig.sheet.onProjectsWindow, isTrue);
    rig.sheet.cancel();
    expect(rig.sheet.onProjectsWindow, isTrue, reason: 'its exit');
    rig.sheet.closed();
    expect(rig.sheet.onProjectsWindow, isFalse);
    rig.sheet.endWork(clone);

    await rig.holdFetch(tester);
    unawaited(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect((rig.sheet.shown, rig.sheet.onProjectsWindow), (true, false));
    rig.sheet.cancel();
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest('while the sheet shows a failure, a second leave is refused and the failure stays', (tester, rig) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    rig.sheet.endWork(clone, failure: (reason: 'no route', recorded: false));
    await tester.pump();
    expect(rig.sheet.phase, LeavePhase.failed);
    expect(await rig.windows.mayClose(kind: LeaveKind.quit), isFalse);
    expect((rig.sheet.phase, answer()), (LeavePhase.failed, null));
  });

  _rigTest("an operation that starts while a sheet shows joins it only when that sheet's ask covers it", (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
    rig.sheet.wait();
    await rig.holdFetch(tester);
    expect(rig.sheet.operations, <LeaveOperation>[clone], reason: "the fetch is not the Projects window's concern");
    rig.sheet.endWork(clone);
    await tester.pump();
    expect(close(), isTrue);
    rig.sheet.closed();

    final ValueGetter<bool?> projectClose = _answer(rig.windows.mayClose());
    await tester.pump();
    rig.sheet.startWork(_clone());
    expect(rig.sheet.operations, <Matcher>[_kind(SyncOperationKind.fetch)], reason: "the clone is not the project's");
    rig.sheet.cancel();
    await tester.pump();
    expect(projectClose(), isFalse);
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  testWidgets(
    'after the Projects window went, a reopened one, its close and its new clone show the sheet there again',
    (
      tester,
    ) async {
      final windows = _KeyWindows();
      final sheet = LeaveSheetModel(windows: windows);
      addTearDown(sheet.dispose);
      Future<String> windowOf(Future<bool> ask) async {
        unawaited(ask);
        await tester.pump();
        final String window = sheet.window;
        sheet
          ..cancel()
          ..closed();
        await tester.pump();
        return window;
      }

      sheet
        ..startWork(_clone())
        ..projectsWindowGone();
      expect(
        await windowOf(windows.mayClose(kind: LeaveKind.quit)),
        mainWindowKey,
        reason: 'the Projects window is gone',
      );
      windows.projectsOpen = true;
      expect(await windowOf(windows.mayClose(kind: LeaveKind.quit)), projectsWindowKey, reason: 'it opened again');
      windows.projectsOpen = false;
      expect(await windowOf(sheet.askProjectsClose()), projectsWindowKey);
      sheet.projectsWindowGone();
      await tester.pump();
      sheet.startWork(_clone());
      expect(await windowOf(windows.mayClose(kind: LeaveKind.quit)), projectsWindowKey);
    },
  );

  _rigTest("a quit takes over the Projects window's close sheet; that close is refused", (tester, rig) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
    rig.sheet.wait();
    final ValueGetter<bool?> quit = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect(close(), isFalse);
    expect(quit(), isNull);
    expect((rig.sheet.kind, rig.sheet.phase, clone.watched), (LeaveKind.quit, LeavePhase.asking, true));
    expect(await rig.sheet.askProjectsClose(), isFalse, reason: 'the quit sheet stays');
    expect(rig.sheet.kind, LeaveKind.quit);
  });

  /// The Projects window's close waiting for [clone], with a switch asking about a fetch in its place: the answers to
  /// the close and to the switch.
  Future<(ValueGetter<bool?>, ValueGetter<bool?>)> switchOverClose(
    WidgetTester tester,
    _Rig rig,
    ProjectsOperation clone,
  ) async {
    await rig.holdFetch(tester);
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
    rig.sheet.wait();
    final ValueGetter<bool?> switched = _answer(rig.windows.mayClose(kind: LeaveKind.switchProject));
    await tester.pump();
    expect((close(), switched()), (null, null));
    expect((rig.sheet.kind, rig.sheet.phase), (LeaveKind.switchProject, LeavePhase.asking));
    expect(rig.sheet.window, projectsWindowKey);
    expect(rig.sheet.operations, <Matcher>[_kind(SyncOperationKind.fetch)]);
    return (close, switched);
  }

  _rigTest("a switch takes the place of the Projects window's waiting close sheet, which comes back after the answer", (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    final (ValueGetter<bool?> close, ValueGetter<bool?> switched) = await switchOverClose(tester, rig, clone);

    expect(await rig.windows.mayClose(kind: LeaveKind.quit), isFalse, reason: 'as over any switch question');
    rig.sheet.cancel();
    await tester.pump();
    expect((switched(), close()), (false, null));
    expect((rig.sheet.kind, rig.sheet.phase, rig.sheet.closing), (LeaveKind.close, LeavePhase.waiting, false));
    expect(rig.sheet.operations, <LeaveOperation>[clone]);
    rig.sheet.endWork(clone);
    await tester.pump();
    expect((close(), rig.sheet.closing), (true, true));
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  for (final phase in const <LeavePhase>[LeavePhase.asking, LeavePhase.failed]) {
    _rigTest(
      "a switch takes the place of the Projects window's close sheet that is ${phase.name}, which comes back so",
      (
        tester,
        rig,
      ) async {
        await rig.holdFetch(tester);
        final ProjectsOperation clone = _clone();
        rig.sheet.startWork(clone);
        final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
        if (phase == LeavePhase.failed) {
          rig.sheet.endWork(clone, failure: (reason: 'no route', recorded: false));
        }
        expect(rig.sheet.phase, phase);

        final ValueGetter<bool?> switched = _answer(rig.windows.mayClose(kind: LeaveKind.switchProject));
        await tester.pump();
        expect((rig.sheet.kind, rig.sheet.phase, switched()), (LeaveKind.switchProject, LeavePhase.asking, null));
        rig.sheet.cancel();
        await tester.pump();
        expect((rig.sheet.kind, rig.sheet.phase), (LeaveKind.close, phase));
        expect(rig.sheet.operations, <LeaveOperation>[clone]);
        expect((switched(), close()), (false, null));
        rig.sheet.cancel();
        rig.sync.fetchGate!.complete();
        await tester.pump();
      },
    );
  }

  _rigTest('a quit takes over the close sheet that came back after a switch question', (tester, rig) async {
    final ProjectsOperation clone = _clone();
    final (ValueGetter<bool?> close, _) = await switchOverClose(tester, rig, clone);
    rig.sheet.cancel();
    final ValueGetter<bool?> quit = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect((close(), quit()), (false, null));
    expect((rig.sheet.kind, rig.sheet.phase), (LeaveKind.quit, LeavePhase.asking));
    expect(rig.sheet.operations, <Matcher>[_kind(SyncOperationKind.fetch), same(clone)]);
    rig.sheet.cancel();
    await tester.pump();
    expect(quit(), isFalse);
    expect(rig.sheet.closing, isTrue, reason: 'no close waits any more');
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest('the close sheet that comes back keeps its Stop: its stopped clone leaves whatever its end was', (
    tester,
    rig,
  ) async {
    await rig.holdFetch(tester);
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> close = _answer(rig.sheet.askProjectsClose());
    rig.sheet.stop();
    final ValueGetter<bool?> switched = _answer(rig.windows.mayClose(kind: LeaveKind.switchProject));
    await tester.pump();
    rig.sheet.endWork(clone, failure: (reason: 'cancelled', recorded: false));
    expect(await rig.sheet.askProjectsClose(), isFalse, reason: 'that close waits already');
    expect((switched(), close()), (null, null));
    rig.sheet.cancel();
    await tester.pump();
    expect((switched(), close()), (false, true));
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest('a clone that failed under the switch question shows its failure in the close sheet that comes back', (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    final (ValueGetter<bool?> close, ValueGetter<bool?> switched) = await switchOverClose(tester, rig, clone);
    rig.sheet.endWork(clone, failure: (reason: 'no route', recorded: false));
    await tester.pump();
    expect(rig.sheet.kind, LeaveKind.switchProject);
    expect((rig.sheet.covers(clone), clone.seen), (true, false), reason: 'the close under the question covers it');

    rig.sync.fetchGate!.complete();
    await tester.pump();
    expect((switched(), close()), (true, null));
    expect((rig.sheet.covers(clone), clone.seen, clone.answered), (true, true, false));
    expect((rig.sheet.kind, rig.sheet.phase), (LeaveKind.close, LeavePhase.failed));
    expect(rig.sheet.operations, <LeaveOperation>[clone]);
    rig.sheet.leaveAnyway();
    await tester.pump();
    expect(close(), isTrue);
  });

  _rigTest('the Projects window going under the switch question lets its close go; the question moves to the project '
      'window', (tester, rig) async {
    final ProjectsOperation clone = _clone();
    final (ValueGetter<bool?> close, ValueGetter<bool?> switched) = await switchOverClose(tester, rig, clone);
    rig.sheet.projectsWindowGone();
    await tester.pump();
    expect((close(), switched()), (true, null));
    expect((rig.sheet.kind, rig.sheet.window), (LeaveKind.switchProject, mainWindowKey));
    rig.sheet.cancel();
    await tester.pump();
    expect((switched(), rig.sheet.closing), (false, true));
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest('a project that goes under the switch question lets the switch go; the close sheet comes back', (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    final VoidCallback detach = rig.sheet.attach(rig.model);
    final (ValueGetter<bool?> close, ValueGetter<bool?> switched) = await switchOverClose(tester, rig, clone);
    detach();
    await tester.pump();
    expect((switched(), close()), (true, null));
    expect((rig.sheet.kind, rig.sheet.phase), (LeaveKind.close, LeavePhase.waiting));
    rig.sheet.endWork(clone);
    await tester.pump();
    expect(close(), isTrue);
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest('dispose lets a switch and the close under it go', (tester, rig) async {
    final (ValueGetter<bool?> close, ValueGetter<bool?> switched) = await switchOverClose(tester, rig, _clone());
    rig
      ..sheet.dispose()
      ..sheetDisposed = true;
    await tester.pump();
    expect((switched(), close()), (true, true));
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });

  _rigTest("while the quit sheet waits for a clone, the clone's own switch goes; with a fetch running it does not", (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> quit = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    rig.sheet.wait();
    expect(await rig.windows.mayClose(kind: LeaveKind.switchProject), isTrue);
    await rig.holdFetch(tester);
    expect(rig.sheet.operations.length, 2, reason: 'the quit took the fetch in');
    expect(await rig.windows.mayClose(kind: LeaveKind.switchProject), isFalse);
    rig.sync.fetchGate!.complete();
    rig.sheet.endWork(clone);
    await tester.pump();
    expect(quit(), isTrue);
  });

  _rigTest("a project's sync that goes takes its operations off the sheet; an old project's detach changes nothing", (
    tester,
    rig,
  ) async {
    final VoidCallback detachFirst = rig.sheet.attach(rig.model);
    await rig.holdFetch(tester);
    final ValueGetter<bool?> first = _answer(rig.windows.mayClose());
    await tester.pump();
    final nextRemotes = FakeRemoteSync();
    final next = SyncModel(sync: nextRemotes, graph: rig.graph, toasts: rig.toasts, pollSetting: () => rig.poll);
    try {
      final VoidCallback detachNext = rig.sheet.attach(next);
      await tester.pump();
      expect(first(), isTrue, reason: "the fetch went with its project's sync");
      detachFirst();
      nextRemotes.fetchGate = Completer<void>();
      unawaited(next.fetch());
      await tester.pump();
      final ValueGetter<bool?> second = _answer(rig.windows.mayClose());
      await tester.pump();
      expect(second(), isNull, reason: "the next project's fetch is still followed");
      detachNext();
      await tester.pump();
      expect(second(), isTrue);
      nextRemotes.fetchGate!.complete();
      rig.sync.fetchGate!.complete();
      await tester.pump();
    } finally {
      next.dispose();
    }
  });

  _rigTest('the Projects window going moves a sheet shown there to the project window; its clone stays watched', (
    tester,
    rig,
  ) async {
    final ProjectsOperation clone = _clone();
    rig.sheet.startWork(clone);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect(rig.sheet.window, projectsWindowKey);
    var notified = 0;
    rig.sheet
      ..addListener(() => notified++)
      ..projectsWindowGone();
    await tester.pump();
    expect((rig.sheet.window, notified, answer()), (mainWindowKey, 1, null));
    rig.sheet
      ..wait()
      ..endWork(clone);
    await tester.pump();
    expect(answer(), isTrue);

    final ProjectsOperation later = _clone();
    rig.sheet
      ..startWork(later)
      ..projectsWindowGone();
    final ValueGetter<bool?> again = _answer(rig.windows.mayClose(kind: LeaveKind.quit));
    await tester.pump();
    expect(again(), isNull, reason: 'a clone that outlives its window is still asked about');
    expect(rig.sheet.operations, <LeaveOperation>[later]);
    expect(rig.sheet.window, mainWindowKey, reason: 'the Projects window is gone');
    rig.sheet.endWork(later);
    await tester.pump();
    expect(again(), isTrue);
  });

  _rigTest('dispose lets a pending leave go and removes the guard', (tester, rig) async {
    await rig.holdFetch(tester);
    final ValueGetter<bool?> answer = _answer(rig.windows.mayClose());
    await tester.pump();
    rig
      ..sheet.dispose()
      ..sheetDisposed = true;
    await tester.pump();
    expect(answer(), isTrue);
    expect(await rig.windows.mayClose(), isTrue, reason: 'no guard asks any more');
    rig.sync.fetchGate!.complete();
    await tester.pump();
  });
}

void _rigTest(String description, _RigBody body, {RemotePollSetting poll = RemotePollSetting.off}) =>
    testWidgets(description, (tester) async {
      final rig = _Rig(poll: poll);
      try {
        await body(tester, rig);
      } finally {
        rig.dispose();
      }
    });

/// The text of the project's latest notification.
Future<String> _toastText(WidgetTester tester, ShellToasts toasts) async {
  await tester.pumpWidget(shellHost(Builder(builder: (context) => toasts.current!.build(context, () {}))));
  return tester
      .widget<RichText>(find.descendant(of: find.byType(ZsToast), matching: find.byType(RichText)).first)
      .text
      .toPlainText();
}

/// A clone of `https://example.com/repo.git` into `~/repo`; [stop] and [retry] as the Projects window gives them.
ProjectsOperation _clone({VoidCallback? stop, ValueGetter<ProjectsOperation?>? retry}) => ProjectsOperation(
  kind: ProjectsOperationKind.clone,
  folder: '~/repo',
  url: 'https://example.com/repo.git',
  stop: stop ?? () {},
  retry: retry,
);

/// Windows whose every view is the window [key]; the Projects window is open while [projectsOpen].
class _KeyWindows extends AppWindows {
  _KeyWindows() : super(exitProcess: () async {});

  String? key;
  var projectsOpen = false;

  @override
  String? keyOfView(int viewId) => key;

  @override
  bool isOpen(String key) => (key == projectsWindowKey && projectsOpen) || super.isOpen(key);
}

/// A tracker whose key view the test sets.
class _Tracker extends ActiveWindowTracker {
  @override
  int? keyView;
}

/// A push or fetch of [kind].
Matcher _kind(SyncOperationKind kind) => isA<SyncOperation>().having((operation) => operation.kind, 'kind', kind);

ValueGetter<bool?> _answer(Future<bool> answer) {
  bool? value;
  unawaited(answer.then((leave) => value = leave));
  return () => value;
}

/// The dry run of [request] over [rows]: a push that names bookmarks sends only those.
GitPushResult _planned(PushRequest request, List<String> rows) => pushResult(<String, List<PushRef>>{
  'origin': <PushRef>[
    for (final name in rows)
      if (request.mode != PushMode.custom || request.bookmarks.contains(name)) pushRef(name),
  ],
});

/// A push that origin rejected; jj recorded it when [recorded].
GitPushResult _rejected(PushRequest request, {bool recorded = false}) => pushResult(
  <String, List<PushRef>>{
    'origin': <PushRef>[pushRef('main', status: PushRefStatus.remoteRejected)],
  },
  recorded: recorded,
  failure: const PushFailure(kind: PushFailureKind.pushError, message: 'rejected', hint: 'Fetch first'),
);

/// A push that origin took.
GitPushResult _pushed(PushRequest request) => pushResult(<String, List<PushRef>>{
  'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
}, recorded: true);

/// Lets the reads and dry runs of an opened Push window run.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump();
  }
}
