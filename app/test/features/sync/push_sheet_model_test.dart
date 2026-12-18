// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/features/sync/push_early_rows.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../../helpers/fake_bookmark_list.dart' show localRow, remoteRow;
import '../../helpers/fake_graph_search_source.dart' show localTag;
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/push_answers.dart';
import '../../helpers/push_repo.dart';

const ({PushRefKind kind, String name}) _main = (kind: PushRefKind.bookmark, name: 'main');
const ({PushRefKind kind, String name}) _wip = (kind: PushRefKind.bookmark, name: 'wip');
const ({PushRefKind kind, String name}) _feature = (kind: PushRefKind.bookmark, name: 'feature');
const ({PushRefKind kind, String name}) _v1 = (kind: PushRefKind.tag, name: 'v1');

void main() {
  test(
    'opening plans with dry runs only; the preselection is the bare plan, a skipped ref keeps `jj git push`',
    () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();

      expect(sync.pushes, isEmpty, reason: 'nothing pushes before Push');
      expect(sync.log, everyElement(endsWith('--dry-run')));
      expect(model.rows, containsAll(<PushRowKey>[_main, _wip, _v1, _feature]));
      expect(model.sent(_main), isTrue);
      expect(model.sent(_v1), isTrue, reason: 'a tag row');
      expect(model.sent(_wip), isFalse);
      expect(model.rejectionOf(_wip)?.reasonKinds, <PushRejectReason>[PushRejectReason.noDescription]);
      expect(model.command, 'jj git push');
      expect(model.canPush, isTrue, reason: 'the dry run of the command passed');
    },
  );

  test('a row jj refuses by name cannot be ticked', () async {
    const conflicted = PushRefusal(kind: PushRefusalKind.localConflicted, message: 'Bookmark feature is conflicted');
    final (PushSheetModel model, _, _) = await _sheet(
      configure: (sync) => sync.pushAnswer = (_) => pushResult(<String, List<PushRef>>{
        'origin': <PushRef>[
          pushRef('feature', path: PushPath.skip, refusal: conflicted, explicitRefusal: conflicted),
        ],
      }),
    );
    expect(model.tickable(_feature), isFalse);
    model.toggle(_feature);
    expect(model.mode, PushMode.bare);
    expect(model.sent(_feature), isFalse);
  });

  test('an allowed reason adds its flag, also on the bare command, and sends the skipped ref', () async {
    final (PushSheetModel model, _, _) = await _sheet();
    model.setAllow(PushAllow.emptyDescription, true);
    expect(model.sent(_wip), isTrue);
    expect(model.mode, PushMode.bare);
    expect(model.command, 'jj git push --allow-empty-description');
  });

  test('a hand-pick makes "As jj git push" inactive and names the refs; a bulk flag names none', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    model.toggle(_main);
    expect(model.mode, PushMode.custom);
    expect(model.command, 'jj git push --tag v1', reason: 'main unticked, v1 still named');
    model.toggle(_main);
    final String commandAfterRetick = model.command;
    expect(commandAfterRetick, 'jj git push --bookmark main --tag v1');

    model.setMode(PushMode.tracked);
    final String commandTracked = model.command;
    expect(commandTracked, 'jj git push --tracked');
    expect((model.checking, model.canPush), (true, true), reason: 'its dry run is still out');
    await pumpEventQueue();
    expect(sync.log.last, 'jj git push --tracked --dry-run');
    expect((model.checking, model.canPush), (false, true));
  });

  test('two remotes: one line each', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync.names = <String>['origin', 'upstream'],
    );
    expect(model.chosen, <String>['origin']);
    model.toggleRemote('upstream');
    await pumpEventQueue();
    expect(model.chosen, <String>['origin', 'upstream']);
    expect(model.command, 'jj git push --remote origin --remote upstream');
    expect(model.refOn(_main, 'origin'), isNotNull);
    expect(model.refOn(_main, 'upstream'), isNotNull);
    expect(sync.log, contains('jj git push --remote origin --remote upstream --dry-run'));
  });

  test('several remotes where one gets nothing: the sheet names it, Push stays enabled (I4)', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync.names = <String>['origin', 'upstream'],
    );
    expect(model.emptyRemotes, isEmpty, reason: 'one remote warns nothing');
    sync.pushAnswer = (request) => request.mode == PushMode.tracked && (request.remotes?.length ?? 1) > 1
        ? pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main')],
            'upstream': const <PushRef>[],
          })
        : _plans(request);
    model.toggleRemote('upstream');
    await pumpEventQueue();
    model.setMode(PushMode.tracked);
    await pumpEventQueue();
    expect(model.emptyRemotes, <String>['upstream']);
    expect(model.canPush, isTrue, reason: 'the verb keeps the CLI behaviour; the sheet only warns');
  });

  test('an undescribed change is refused with an Allow; the flag joins once it is ticked', () async {
    final (PushSheetModel model, _, _) = await _sheet();
    expect(model.generatedName, 'push-ovknlmro');
    expect(model.changeRejection?.reasons, <String>['has no description']);
    expect(model.changeTickable, isFalse);
    model.setChange(true);
    expect(model.changeOn, isFalse);

    model.setAllow(PushAllow.emptyDescription, true);
    expect(model.changeTickable, isTrue);
    model.setMode(PushMode.tracked);
    expect(model.command, 'jj git push --tracked', reason: 'no sent ref needs the flag yet');
    model.setChange(true);
    expect(model.mode, PushMode.custom, reason: 'the change is named, so the refs are too');
    final String commandWithChange = model.command;
    expect(commandWithChange, 'jj git push --bookmark main --change @ --allow-empty-description');

    model.setName('mine');
    final String commandNamed = model.command;
    expect(commandNamed, 'jj git push --bookmark main --named mine=@ --allow-empty-description');
    model.setName('push-ovknlmro');
    expect(model.named, isFalse, reason: 'the generated name typed back stays generated');
    final String commandGeneratedAgain = model.command;
    expect(commandGeneratedAgain, 'jj git push --bookmark main --change @ --allow-empty-description');
  });

  test('Push runs the command once; a full success finishes and reports', () async {
    final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet();
    sync
      ..pushAnswer = ((request) => request.dryRun
          ? _plans(request)
          : pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
            }, recorded: true))
      ..pushGate = Completer<void>();
    final Future<void> push = model.push();
    await pumpEventQueue();
    expect(model.phase, PushSheetPhase.pushing);
    sync.pushGate!.complete();
    await push;
    expect(sync.pushes, <String>['jj git push']);
    expect(pushed.single.recorded, isTrue);
    expect(model.closing, isTrue);
  });

  test('reloadRemotes reads the remotes again while idle, never while a push runs', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    sync
      ..names = <String>['origin', 'fork']
      ..pushAnswer = ((request) => request.dryRun ? _plans(request) : pushResult(const <String, List<PushRef>>{}))
      ..pushGate = Completer<void>();
    final Future<void> push = model.push();
    await pumpEventQueue();
    await model.reloadRemotes();
    expect(model.remoteNames, <String>['origin'], reason: 'busy: the push runs');
    sync.pushGate!.complete();
    await push;

    final (PushSheetModel idle, FakeRemoteSync idleSync, _) = await _sheet();
    idleSync.names = <String>['origin', 'fork'];
    await idle.reloadRemotes();
    expect(idle.remoteNames, <String>['origin', 'fork']);
  });

  test('reloadRemotes keeps the chosen remotes while the remotes and the default stay, else starts over', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync.names = <String>['origin', 'upstream'],
    );
    model.toggleRemote('upstream');
    await pumpEventQueue();
    // The worker answers with new lists.
    sync
      ..names = <String>['origin', 'upstream']
      ..pushRemoteNames = <String>['origin'];
    await model.reloadRemotes();
    expect(model.chosen, <String>['origin', 'upstream'], reason: 'only `git.fetch` changed, say');

    sync.pushRemoteNames = <String>['upstream'];
    await model.reloadRemotes();
    final List<String> chosenAfterNewDefault = model.chosen;
    expect(chosenAfterNewDefault, <String>['upstream']);
  });

  test('a sheet whose config jj refused chooses the default once reloadRemotes reads it', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync.configError = const ZanshinFfiException('jj.config_error', 'Invalid type or value'),
    );
    expect((model.planError?.code, model.chosen.length), ('jj.config_error', 0));
    sync.configError = null;
    await model.reloadRemotes();
    expect(model.planError, isNull);
    expect(model.chosen, <String>['origin']);
  });

  test('a fix-it that lands while the remotes are read again leaves the sheet busy until they are', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    final Completer<void> names = sync.namesGate = Completer<void>();
    sync.pushRemoteNames = <String>['upstream'];
    final Future<void> reload = model.reloadRemotes();
    await model.track(_main, 'main@origin');
    await pumpEventQueue();
    expect(model.ready, isFalse);
    names.complete();
    await reload;
    expect((model.ready, model.chosen.single), (true, 'upstream'));
  });

  test("a fix-it that lands while the remotes are read again takes a refused push's text away at once", () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    sync.pushAnswer = (request) =>
        request.dryRun ? _plans(request) : throw const ZanshinFfiException('jj.git_push_failed', 'hung up');
    await model.push();
    final Completer<void> names = sync.namesGate = Completer<void>();
    final Future<void> load = model.load();
    ZanshinFfiException? shown = model.pushError;
    expect(shown, isNotNull, reason: 'the reload alone leaves it');
    model.addListener(() => shown = model.pushError);
    await model.track(_main, 'main@origin');
    expect(shown, isNull, reason: 'what the window drew last');
    names.complete();
    await load;
  });

  test('of two overlapping reloads the older one does not make the sheet ready, also when jj refuses it', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    for (final refused in <bool>[false, true]) {
      final Completer<void> first = sync.namesGate = Completer<void>();
      final Future<void> older = model.reloadRemotes();
      await pumpEventQueue();
      final Completer<void> second = sync.namesGate = Completer<void>();
      final Future<void> newer = model.reloadRemotes();
      sync.namesError = refused ? const ZanshinFfiException('jj.config_error', 'Invalid type or value') : null;
      first.complete();
      await older;
      await pumpEventQueue();
      expect(model.ready, isFalse, reason: 'refused: $refused');
      sync.namesError = null;
      second.complete();
      await newer;
      expect((model.ready, model.planError), (true, null), reason: 'refused: $refused');
    }
  });

  test('a reload jj refuses during a re-plan leaves no older plan or check that Push could run with', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    unawaited(model.replan());
    sync
      ..namesError = const ZanshinFfiException('jj.config_error', 'Invalid type or value')
      ..pushAnswer = (_) => throw const ZanshinFfiException('jj.config_error', 'Invalid type or value');
    await model.reloadRemotes();
    await pumpEventQueue();
    expect(model.planError?.code, 'jj.config_error');
    expect((model.rows.length, model.canPush), (0, false));
  });

  test('a push that finds another default remote tracks nothing either', () async {
    const untracked = PushRefusal(kind: PushRefusalKind.remoteUntracked, message: 'Non-tracking remote main@origin');
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync
        ..names = <String>['origin', 'upstream']
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          for (final String remote in request.remotes ?? sync.pushRemoteNames)
            remote: <PushRef>[
              pushRef(
                'main',
                path: PushPath.skip,
                untracked: PushUntracked.localAhead,
                refusal: untracked,
                explicitRefusal: untracked,
              ),
            ],
        }),
    );
    model.toggle(_main);
    await pumpEventQueue();
    expect((model.tracks.single.symbol, model.canPush), ('main@origin', true));
    sync.pushRemoteNames = <String>['upstream'];
    final int before = sync.log.length;
    await model.push();
    expect(sync.log.skip(before), everyElement(endsWith('--dry-run')));
    expect(model.chosen, <String>['upstream']);
  });

  test('a reload during a push that ends in part, and one after it, keep the result until Done', () async {
    final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet();
    sync
      ..pushGate = Completer<void>()
      ..pushAnswer = (request) => request.dryRun
          ? _plans(request)
          : pushResult(
              <String, List<PushRef>>{
                'origin': <PushRef>[pushRef('main')],
              },
              failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Failed to push some bookmarks'),
            );
    final Future<void> push = model.push();
    await pumpEventQueue();
    sync.pushRemoteNames = <String>['upstream'];
    await model.reloadRemotes();
    sync.pushGate!.complete();
    await push;
    expect(model.phase, PushSheetPhase.done);
    await model.reloadRemotes();
    expect((model.phase, model.outcome?.failure?.kind), (PushSheetPhase.done, PushFailureKind.pushError));
    model.done();
    expect(pushed, hasLength(1));
  });

  test('reloadRemotes does nothing while the sheet leaves', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    model.cancel();
    expect(model.closing, isTrue);
    final PushSheetPhase phase = model.phase;
    sync.names = <String>['origin', 'fork'];
    await model.reloadRemotes();
    expect(model.remoteNames, <String>['origin']);
    expect(model.phase, phase);
  });

  test('Story 11.31: replan dry-runs again with the ticks kept, never while a push runs or the sheet leaves', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    int dryRuns() => sync.log.where((entry) => entry.endsWith('--dry-run')).length;
    model.toggle(_main);
    await pumpEventQueue();
    final int before = dryRuns();
    await model.replan();
    await pumpEventQueue();
    expect(dryRuns(), greaterThan(before));
    expect((model.mode, model.sent(_main)), (PushMode.custom, false), reason: 'the ticks stay');

    sync
      ..pushAnswer = ((request) => request.dryRun ? _plans(request) : pushResult(const <String, List<PushRef>>{}))
      ..pushGate = Completer<void>();
    final Future<void> push = model.push();
    await pumpEventQueue();
    final int pushing = dryRuns();
    await model.replan();
    expect(dryRuns(), pushing, reason: 'busy: the push runs');
    sync.pushGate!.complete();
    await push;

    final (PushSheetModel leaving, FakeRemoteSync leavingSync, _) = await _sheet();
    leaving.cancel();
    final int closing = leavingSync.log.length;
    await leaving.replan();
    expect(leavingSync.log.length, closing, reason: 'the sheet leaves');
  });

  test('a partial push stays as done until Done; nothing recorded is reported as such', () async {
    final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet(
      configure: (sync) => sync.names = <String>['origin', 'upstream'],
    );
    sync.pushAnswer = (request) => request.dryRun
        ? _plans(request)
        : pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
              'upstream': <PushRef>[pushRef('main')],
            },
            failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
            stoppedAt: 'upstream',
            finished: <String>{'origin'},
          );
    await model.push();
    expect(model.phase, PushSheetPhase.done);
    expect(model.outcome?.recorded, 0);
    expect(pushed, isEmpty);
    model.done();
    expect(pushed, hasLength(1));
    expect(model.closing, isTrue);
  });

  test('a refusal before the network keeps the sheet ready with jj\'s text', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    sync.pushAnswer = (request) => request.dryRun
        ? _plans(request)
        : throw const ZanshinFfiException('jj.push_commit_rejected', "Won't push commit cccccccccccc");
    await model.push();
    expect(model.phase, PushSheetPhase.ready);
    expect(model.pushError?.code, 'jj.push_commit_rejected');
  });

  test(
    'cancelRunning (the project is about to close or switch) cancels the running push; the sheet shows it',
    () async {
      final sync = FakeRemoteSync()..pushAnswer = _plans;
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      addTearDown(model.dispose);
      await model.load();
      await pumpEventQueue();
      sync.pushGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();

      model.cancelRunning();
      await push;
      expect(sync.log, contains('cancel jj git push'));
      expect(model.phase, PushSheetPhase.done, reason: 'not disposed: the sheet reports the cancelled push');
      expect(model.outcome?.failure?.kind, PushFailureKind.cancelled);
    },
  );

  test('cancelRunning right after Push, before the default remotes are read: nothing is pushed', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    final Future<void> push = model.push();
    model.cancelRunning();
    await push;
    expect(sync.pushes, isEmpty);
    expect((model.phase, model.pushError?.code), (PushSheetPhase.ready, 'jj.cancelled'));

    await model.push();
    expect(sync.pushes, <String>['jj git push'], reason: 'the project stayed open: Push works again');
  });

  group('Stop (Cancel or Esc while the push runs)', () {
    /// The sheet pushing to origin and upstream, held while git runs for the remote after [done] finished ones.
    Future<(PushSheetModel, FakeRemoteSync, List<GitPushResult>, Future<void>)> pushing({int done = 0}) async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet(
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..pushRemotesDone = done,
      );
      model.toggleRemote('upstream');
      await pumpEventQueue();
      sync.pushGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();
      expect(model.phase, PushSheetPhase.pushing);
      return (model, sync, pushed, push);
    }

    test('stops the push: the sheet is ready, plans again and names only the remotes the push reached', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed, Future<void> push) =
          await pushing();
      final int before = sync.log.length;
      model.cancel();
      await push;
      await pumpEventQueue();
      expect(sync.log[before], 'cancel jj git push --remote origin --remote upstream');
      expect(model.phase, PushSheetPhase.ready);
      expect(model.closing, isFalse);
      expect(pushed, isEmpty, reason: 'nothing was recorded');
      expect(model.stopped, <String>['origin'], reason: 'git ran for origin; upstream was never reached');
      expect(sync.log.skip(before + 1), contains(endsWith('--dry-run')), reason: 'the sheet plans again');
      expect(model.canPush, isTrue);

      sync.pushGate = null;
      await model.push();
      expect(model.stopped, isNull, reason: 'the next push clears the note');
      expect(sync.pushes, hasLength(2));
    });

    test('a remote git finished counts as reached, beside the one git ran for', () async {
      final (PushSheetModel model, _, _, Future<void> push) = await pushing(done: 1);
      model.cancel();
      await push;
      expect(model.stopped, <String>['origin', 'upstream']);
    });

    for (final changed in <bool>[false, true]) {
      test('a stop while the default push remotes are read${changed ? ', which changed' : ''}: the push never starts, '
          'nothing was sent', () async {
        final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
        if (changed) {
          sync
            ..names = <String>['origin', 'upstream']
            ..pushRemoteNames = <String>['upstream'];
        }
        final Future<void> push = model.push();
        model.cancel();
        await push;
        expect(sync.pushes, isEmpty);
        expect((model.phase, model.pushError, model.stopped), (PushSheetPhase.ready, null, const <String>[]));
        expect(model.wentElsewhere, isFalse, reason: 'a stop is no failure');
      });
    }

    test('a stop while a Track runs: the push never starts, nothing was sent', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            if (request.mode == PushMode.bare)
              pushRef('side', path: PushPath.skip, untracked: PushUntracked.localAhead),
            if (request.mode == PushMode.custom) pushRef('side'),
          ],
        }),
      );
      model.toggle((kind: PushRefKind.bookmark, name: 'side'));
      await pumpEventQueue();
      sync.trackGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();
      model.cancel();
      sync.trackGate!.complete();
      await push;
      expect(sync.log, contains('track side@origin'));
      expect(sync.pushes, isEmpty);
      expect((model.phase, model.pushError, model.stopped), (PushSheetPhase.ready, null, const <String>[]));
    });

    test('a stop during the first of two Tracks: the second Track and the push never run', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            for (final name in <String>['side', 'docs'])
              if (request.mode == PushMode.bare)
                pushRef(name, path: PushPath.skip, untracked: PushUntracked.localAhead)
              else if (request.mode == PushMode.custom)
                pushRef(name),
          ],
        }),
      );
      model
        ..toggle((kind: PushRefKind.bookmark, name: 'side'))
        ..toggle((kind: PushRefKind.bookmark, name: 'docs'));
      await pumpEventQueue();
      expect(model.tracks, hasLength(2));
      sync.trackGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();
      model.cancel();
      sync.trackGate!.complete();
      await push;
      expect(sync.log.where((entry) => entry.startsWith('track')), hasLength(1));
      expect(sync.pushes, isEmpty);
      expect((model.phase, model.pushError, model.stopped), (PushSheetPhase.ready, null, const <String>[]));
    });

    test('leaving while a Track runs: the push never starts; the sheet is ready with jj.cancelled, no note', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            if (request.mode == PushMode.bare)
              pushRef('side', path: PushPath.skip, untracked: PushUntracked.localAhead),
            if (request.mode == PushMode.custom) pushRef('side'),
          ],
        }),
      );
      model.toggle((kind: PushRefKind.bookmark, name: 'side'));
      await pumpEventQueue();
      sync.trackGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();
      model.cancelRunning();
      sync.trackGate!.complete();
      await push;
      expect(sync.pushes, isEmpty);
      expect((model.phase, model.pushError?.code, model.stopped), (PushSheetPhase.ready, 'jj.cancelled', null));
    });

    test('a stop that comes too late is no stop: the push ends as any other', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed, Future<void> push) =
          await pushing();
      sync
        ..cancelTooLate = true
        ..pushAnswer = (request) => request.dryRun
            ? _plans(request)
            : pushResult(<String, List<PushRef>>{
                'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
              }, recorded: true);
      model.cancel();
      sync.pushGate!.complete();
      await push;
      expect(pushed.single.recorded, isTrue);
      expect(model.closing, isTrue);
      expect(model.stopped, isNull);
    });

    test('a stop that comes too late on a partial push is no stop: the sheet shows the partial push', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed, Future<void> push) =
          await pushing();
      sync
        ..cancelTooLate = true
        ..pushAnswer = (request) => request.dryRun
            ? _plans(request)
            : pushResult(
                <String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
                  'upstream': <PushRef>[pushRef('main')],
                },
                failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
                stoppedAt: 'upstream',
                finished: <String>{'origin'},
              );
      model.cancel();
      sync.pushGate!.complete();
      await push;
      expect(model.phase, PushSheetPhase.done);
      expect(model.stopped, isNull);
      expect(model.outcome?.failure?.kind, PushFailureKind.pushError);
      expect(pushed, isEmpty, reason: 'Done reports it');
    });

    test("the note's Fetch fetches from the remotes the push reached", () async {
      final (PushSheetModel model, FakeRemoteSync sync, _, Future<void> push) = await pushing(done: 1);
      model.cancel();
      await push;
      await pumpEventQueue();
      await model.fetchStopped();
      expect(sync.log.last, 'fetch origin upstream');
    });
  });

  group('dispose (the project closed or switched)', () {
    test('while the remotes are read: nothing is planned any more', () async {
      final sync = FakeRemoteSync()..namesGate = Completer<void>();
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      final Future<void> load = model.load();
      model.dispose();
      sync.namesGate!.complete();
      await load;
      expect(sync.log, isEmpty);
    });

    test('cancels the running push', () async {
      final sync = FakeRemoteSync()..pushAnswer = _plans;
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      await model.load();
      await pumpEventQueue();
      sync.pushGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();

      model.dispose();
      await push;
      expect(sync.log, contains('cancel jj git push'));
    });

    test('after a Stop while a Track runs: no note and nothing planned any more', () async {
      final sync = FakeRemoteSync()
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[
            if (request.mode == PushMode.bare)
              pushRef('side', path: PushPath.skip, untracked: PushUntracked.localAhead),
            if (request.mode == PushMode.custom) pushRef('side'),
          ],
        });
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      await model.load();
      await pumpEventQueue();
      model.toggle((kind: PushRefKind.bookmark, name: 'side'));
      await pumpEventQueue();
      sync.trackGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();
      model
        ..cancel()
        ..dispose();
      final int before = sync.log.length;
      sync.trackGate!.complete();
      await push;
      expect(sync.pushes, isEmpty);
      expect(model.stopped, isNull);
      expect(sync.log.skip(before), isNot(contains(endsWith('--dry-run'))));
    });

    test('right after Push, before the default remotes are read: nothing is pushed', () async {
      final sync = FakeRemoteSync()..pushAnswer = _plans;
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      await model.load();
      await pumpEventQueue();
      expect(model.canPush, isTrue);
      final Future<void> push = model.push();
      model.dispose();
      await push;
      expect(sync.pushes, isEmpty, reason: 'no cancel would reach it');
    });

    test('reports a partial push that the cancel no longer stopped: nobody can press Done', () async {
      final sync = FakeRemoteSync()
        ..names = <String>['origin', 'upstream']
        ..pushAnswer = _plans;
      final pushed = <GitPushResult>[];
      final model = PushSheetModel(sync: sync, onPushed: pushed.addAll, fetch: ({remotes}) async {});
      await model.load();
      await pumpEventQueue();
      sync
        ..cancelTooLate = true
        ..pushGate = Completer<void>()
        ..pushAnswer = (request) => request.dryRun
            ? _plans(request)
            : pushResult(
                <String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
                  'upstream': <PushRef>[pushRef('main')],
                },
                failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
                stoppedAt: 'upstream',
                finished: <String>{'origin'},
              );
      final Future<void> push = model.push();
      await pumpEventQueue();

      model.dispose();
      sync.pushGate!.complete();
      await push;
      expect(pushed, hasLength(1));
    });

    test('reports an early push that sends nothing: nobody sees the sheet that would say so', () async {
      final sync = FakeRemoteSync()
        ..dryRunGate = Completer<void>()
        ..cancelTooLate = true
        ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{}, nothingChanged: !request.dryRun);
      final pushed = <GitPushResult>[];
      final model = PushSheetModel(sync: sync, onPushed: pushed.addAll, fetch: ({remotes}) async {});
      final Future<void> load = model.load();
      await pumpEventQueue();
      final Completer<void> gate = sync.pushGate = Completer<void>();
      final Future<void> push = model.push();
      await _answer(sync);
      await load;
      expect(sync.pushes, hasLength(1));

      model.dispose();
      gate.complete();
      await push;
      expect(pushed.map((result) => result.nothingChanged), <bool>[true]);
    });

    test('drops the dry runs still out and plans nothing more', () async {
      final sync = FakeRemoteSync()
        ..pushAnswer = _plans
        ..dryRunGate = Completer<void>();
      final model = PushSheetModel(
        sync: sync,
        change: (shown: const ZsChangeId('@'), rev: '@'),
        onPushed: (_) {},
        fetch: ({remotes}) async {},
      );
      final Future<void> load = model.load();
      await pumpEventQueue();
      final out = List<String>.of(sync.log);
      expect(out, hasLength(5), reason: "the four modes' dry runs and the change row's");

      model.dispose();
      // The sheet sends no cancel to a dry run (the bridge has no cancel checkpoint for one); the plans that arrive are
      // dropped.
      sync.dryRunGate!.complete();
      await load;
      await pumpEventQueue();
      expect(sync.log.skip(out.length), isEmpty);
      expect(model.phase, PushSheetPhase.loading, reason: 'the plans were not applied');
    });

    test("drops the change row's dry run still out", () async {
      final gate = Completer<void>();
      final sync = FakeRemoteSync();
      sync.pushAnswer = (request) {
        // The last of the four modes' dry runs holds the change row's dry run, which starts after them.
        if (request.mode == PushMode.deleted) {
          sync.dryRunGate = gate;
        }
        return _plans(request);
      };
      final model = PushSheetModel(
        sync: sync,
        change: (shown: const ZsChangeId('@'), rev: '@'),
        onPushed: (_) {},
        fetch: ({remotes}) async {},
      );
      final Future<void> load = model.load();
      await pumpEventQueue();
      final int out = sync.log.length;
      expect(sync.log.last, contains('--change'), reason: "the change row's dry run is out");

      model.dispose();
      gate.complete();
      await load;
      await pumpEventQueue();
      expect(sync.log.skip(out), isEmpty);
    });

    test("drops the command's check still out", () async {
      final sync = FakeRemoteSync()..pushAnswer = _plans;
      final model = PushSheetModel(sync: sync, onPushed: (_) {}, fetch: ({remotes}) async {});
      await model.load();
      await pumpEventQueue();
      sync.dryRunGate = Completer<void>();
      model.setMode(PushMode.tracked);
      await pumpEventQueue();
      final int out = sync.log.length;
      expect(sync.log.last, 'jj git push --tracked --dry-run', reason: 'the check is out');

      model.dispose();
      sync.dryRunGate!.complete();
      await pumpEventQueue();
      expect(sync.log.skip(out), isEmpty);
    });
  });

  group('a closed handle ends each call quietly', () {
    test('at load: ready, no plan error', () async {
      final (PushSheetModel model, _, _) = await _sheet(configure: (sync) => sync.namesError = RepoHandleClosedError());
      expect(model.phase, PushSheetPhase.ready);
      expect(model.planError, isNull);
    });

    test('at the bookmark and tag lists: ready with the rows in plan order, no plan error, no log record', () async {
      final List<String> logged = _log();
      final (PushSheetModel model, _, _) = await _sheet(
        configure: (sync) => _refs(sync)
          ..bookmarksError = RepoHandleClosedError()
          ..tagsError = RepoHandleClosedError(),
      );
      expect(model.phase, PushSheetPhase.ready);
      expect(model.planError, isNull);
      expect(model.rows, <PushRowKey>[_main, _wip, _feature, _v1]);
      expect(logged, isEmpty);
    });

    test('at the plans: ready, no plan error', () async {
      final (PushSheetModel model, _, _) = await _sheet(
        configure: (sync) =>
            sync.pushAnswer = (request) => request.changes.isEmpty ? throw RepoHandleClosedError() : _plans(request),
      );
      expect(model.phase, PushSheetPhase.ready);
      expect(model.planError, isNull);
    });

    test("at the change's plan: ready, no change error", () async {
      final (PushSheetModel model, _, _) = await _sheet(
        configure: (sync) =>
            sync.pushAnswer = (request) => request.changes.isNotEmpty ? throw RepoHandleClosedError() : _plans(request),
      );
      expect(model.phase, PushSheetPhase.ready);
      expect(model.changeError, isNull);
    });

    test('at the check: no longer checking, no check error', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
      sync.pushAnswer = (_) => throw RepoHandleClosedError();
      model.setMode(model.mode == PushMode.all ? PushMode.tracked : PushMode.all);
      await pumpEventQueue();
      expect(model.checking, isFalse);
      expect(model.checkError, isNull);
    });

    test('at the push: ready, no push error', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
      sync.pushAnswer = (request) => request.dryRun ? _plans(request) : throw RepoHandleClosedError();
      await model.push();
      expect(model.phase, PushSheetPhase.ready);
      expect(model.pushError, isNull);
    });

    test('at a fix-it: not fixing, no text on the row', () async {
      final (PushSheetModel model, _, _) = await _sheet(
        configure: (sync) => sync.trackError = RepoHandleClosedError(),
      );
      await model.track(_main, 'main@origin');
      expect(model.fixing, isNull);
      expect(model.fixErrorOf(_main), isNull);
    });
  });

  test("a default remote no remote carries passes no --remote and shows jj's refusal", () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync
        ..names = <String>['upstream']
        ..pushAnswer = (request) => request.remotes == null
            ? throw const ZanshinFfiException('jj.invalid_input', 'No git remote named \'origin\'')
            : _plans(request),
    );
    expect(model.chosen, <String>['origin']);
    expect(sync.log, isNotEmpty);
    expect(sync.log, everyElement(isNot(contains('--remote'))), reason: 'no explicit --remote list');
    expect(model.planError?.context, "No git remote named 'origin'");
    expect(model.canPush, isFalse);
  });

  group('Story 11.22 fix-its', () {
    const untracked = PushRefusal(
      kind: PushRefusalKind.remoteUntracked,
      message: 'Non-tracking remote bookmark main@origin exists',
      hint: 'Run `jj bookmark track main@origin` to import the remote bookmark.',
    );

    const conflicted = PushRefusal(
      kind: PushRefusalKind.localConflicted,
      message: 'Bookmark main is conflicted',
      hint: 'Run `jj bookmark list` to inspect, and use `jj bookmark set` to fix it up.',
    );

    /// The unclassified untracked `main@origin` of [ralphUnclassified], from a sync whose log never sees a Track: the
    /// tracked state never comes.
    PushAnswer neverTracked() => ralphUnclassified(FakeRemoteSync());

    test('a fix-it that tracks plans again: the conflict it merged into the bookmark refuses the row', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = ralphUnclassified(sync),
      );
      expect(model.explicitRefusalOf(_main), (refusal: untracked, remote: 'origin'));
      expect(model.sent(_main), isFalse);

      await model.track(_main, 'main@origin');
      expect(sync.log, contains('track main@origin'));
      // Tracking merged the conflicted main@origin into main, which jj then refuses to push.
      final PushRemoteRefusal? refusalAfterTrack = model.explicitRefusalOf(_main);
      expect(refusalAfterTrack, (refusal: conflicted, remote: 'origin'));
      final bool sentAfterTrack = model.sent(_main);
      expect(sentAfterTrack, isFalse);
    });

    test('a failed Track keeps the sheet ready with jj\'s text on the row', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync
          ..pushAnswer = neverTracked()
          ..trackError = const ZanshinFfiException('jj.invalid_input', 'No such remote bookmark'),
      );
      final int plans = sync.log.length;
      await model.track(_main, 'main@origin');
      expect(model.phase, PushSheetPhase.ready);
      expect(model.fixing, isNull);
      expect(model.fixErrorOf(_main), 'No such remote bookmark');
      expect(sync.log.length, plans + 1, reason: 'no re-plan after a failed fix-it');
    });

    test(
      'while a Track runs the sheet is busy: no Push, a second Track is ignored; a re-plan clears an old error',
      () async {
        final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushAnswer = neverTracked()
            ..trackError = const ZanshinFfiException('jj.invalid_input', 'refused'),
        );
        await model.track(_main, 'main@origin');
        expect(model.fixErrorOf(_main), 'refused');
        model.toggleRemote('upstream');
        await pumpEventQueue();
        final String? errorAfterReplan = model.fixErrorOf(_main);
        expect(errorAfterReplan, isNull, reason: 'the plans changed');
        model.toggleRemote('upstream');
        await pumpEventQueue();

        sync
          ..trackError = null
          ..trackGate = Completer<void>();
        final Future<void> first = model.track(_main, 'main@origin');
        await pumpEventQueue();
        expect(model.fixing, _main);
        expect(model.canPush, isFalse);
        await model.track(_main, 'main@origin');
        expect(sync.log.where((entry) => entry.startsWith('track')), hasLength(2), reason: 'the second is ignored');
        sync.trackGate!.complete();
        await first;
        expect(model.fixing, isNull);
        final String? errorAfterTrack = model.fixErrorOf(_main);
        expect(errorAfterTrack, isNull);
      },
    );

    test('a non-FFI failure of a fix-it does not leave the sheet busy', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = neverTracked(),
      );
      sync.fetchAnswer = () => throw StateError('closed');
      await model.fetchAndReplan(_main);
      expect(model.fixing, isNull);
      expect(model.fixErrorOf(_main), contains('closed'));
    });

    test('Fetch fetches, then re-plans', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
      final int before = sync.log.length;
      await model.fetchAndReplan(_main);
      expect(sync.log[before], 'fetch');
      expect(sync.log.skip(before + 1), contains(endsWith('--dry-run')));
      expect(model.phase, PushSheetPhase.ready);
    });

    test('Allow is chosen by the reason kind, not by jj\'s text', () {
      expect(PushAllow.of(PushRejectReason.noDescription), PushAllow.emptyDescription);
      expect(PushAllow.of(PushRejectReason.private), PushAllow.private);
      expect(PushAllow.of(PushRejectReason.conflicts), PushAllow.conflicts);
      expect(PushAllow.of(PushRejectReason.noAuthor), isNull);
    });
  });

  group('before the first dry runs answer', () {
    const PushRowKey zeta = (kind: PushRefKind.bookmark, name: 'zeta');

    /// The sheet with its dry runs held out, over [_refs]; its load ends with them.
    Future<(PushSheetModel, FakeRemoteSync, List<GitPushResult>)> opening({
      ValueChanged<FakeRemoteSync>? configure,
    }) => _sheet(
      dryRunsOut: true,
      configure: (sync) {
        _refs(sync);
        configure?.call(sync);
      },
    );

    test("the refs that differ are listed in jj's order; the dry runs' rows replace them in that order", () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await opening();
      expect(model.phase, PushSheetPhase.loading);
      expect(model.earlyRows.map((row) => row.key), <PushRowKey>[zeta, _wip, _main, _v1]);
      final PushLine line = model.earlyRows.first.lines['origin']!;
      expect((line.from?.change.id, line.to?.change.id), ('old', 'new'));
      expect(model.rows, isEmpty, reason: 'the early rows are a preview: they are no rows to choose from');

      await _answer(sync);
      expect(model.earlyRows, isEmpty);
      expect(model.rows, <PushRowKey>[_wip, _main, _feature, _v1], reason: 'no zeta: the dry runs do not name it');
      model
        ..toggle(_main)
        ..toggle(_main);
      expect(model.command, 'jj git push --bookmark main --tag v1');
    });

    test("the change's dry run is sent with the modes', so an early push comes after all of them", () async {
      final (_, FakeRemoteSync sync, _) = await opening();
      expect(sync.log, <String>[
        'jj git push --dry-run',
        'jj git push --tracked --dry-run',
        'jj git push --all --dry-run',
        'jj git push --deleted --dry-run',
        'jj git push --change @ --dry-run',
      ]);
    });

    const refusal = ZanshinFfiException('jj.jj_lib_error', 'secret-name');
    for (final (String list, ValueChanged<FakeRemoteSync> refuse) in <(String, ValueChanged<FakeRemoteSync>)>[
      ('bookmark', (sync) => sync.bookmarksError = refusal),
      ('tag', (sync) => sync.tagsError = refusal),
    ]) {
      test(
        'a $list list jj refuses: no early rows; the rows are the bookmarks, then the tags, in plan order',
        () async {
          final List<String> logged = _log();
          final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
            configure: (sync) => refuse(
              sync
                ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('v1', kind: PushRefKind.tag), pushRef('main'), pushRef('wip')],
                }),
            ),
          );
          expect(model.earlyRows, isEmpty);
          expect(logged.where((line) => line.contains('jj.jj_lib_error')), hasLength(1));
          expect(logged, everyElement(isNot(contains('secret-name'))));

          await _answer(sync);
          expect(model.rows, <PushRowKey>[_main, _wip, _v1], reason: "jj's lists would have wip first");
          expect(model.planError, isNull);
        },
      );
    }

    test("dry runs jj refuses leave no row, early or not, and jj's text", () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
        configure: (sync) => sync.pushAnswer = (_) => throw const ZanshinFfiException('jj.invalid_input', 'no remote'),
      );
      expect(model.earlyRows, isNotEmpty);
      await _answer(sync);
      expect((model.earlyRows.length, model.rows.length, model.planError?.context), (0, 0, 'no remote'));
      expect((model.empty, model.canPush), (true, false));
    });

    test("a refusal of the mode's dry run alone gives no tick; its text shows once all dry runs are in", () async {
      const bare = 'jj git push --dry-run';
      final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
        configure: (sync) => sync
          ..pushAnswer = ((request) => request.mode == PushMode.bare
              ? throw const ZanshinFfiException('jj.invalid_input', 'bad revset')
              : _plans(request))
          ..dryRunGates[bare] = (Completer<void>()..complete()),
      );
      expect(sync.log, contains(bare));
      expect(model.earlyRows.map((row) => model.tickOf(row.key)).toSet(), <bool?>{null});
      expect((model.planError, model.canPush), (null, true));
      await _answer(sync);
      expect((model.planError?.context, model.canPush), ('bad revset', false));
    });

    test('Push sends the shown command at once; the dry runs that answer while it runs stop nothing', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await opening();
      expect((model.canPush, model.ready, model.empty), (true, false, false));
      final String command = model.command;
      sync.pushGate = Completer<void>();
      final Future<void> push = model.push();
      await pumpEventQueue();
      expect(sync.pushes, <String>[command]);
      expect(command, 'jj git push');

      await _answer(sync);
      expect(model.phase, PushSheetPhase.pushing);
      expect((model.ready, model.canPush), (false, false));
      expect(model.rows, isNotEmpty, reason: 'the dry runs answered');
      model.setMode(PushMode.all);
      await model.push();
      expect(model.mode, PushMode.bare, reason: 'no choice while it pushes');
      expect(sync.pushes, <String>[command], reason: 'no second push');

      model.cancel();
      await push;
      expect(sync.log, contains('cancel jj git push'));
      expect(model.stopped, isNotNull);
      expect((model.closing, pushed.length), (false, 0));
      await pumpEventQueue();
      expect((model.phase, model.checking, model.canPush), (PushSheetPhase.ready, false, true));
    });

    test('an early push that succeeds finishes and reports as any other', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await opening(
        configure: (sync) => sync.pushAnswer = (request) => request.dryRun
            ? _plans(request)
            : pushResult(<String, List<PushRef>>{
                'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
              }, recorded: true),
      );
      final Future<void> push = model.push();
      await _answer(sync);
      await push;
      expect((pushed.single.recorded, model.closing), (true, true));
    });

    test('a git.push changed since the remotes were read: nothing is pushed, the sheet loads again', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..config = const PushConfig(gitPush: '"origin"'),
      );
      sync
        ..config = const PushConfig(gitPush: '"upstream"')
        ..pushRemoteNames = <String>['upstream'];
      final Future<void> push = model.push();
      await _answer(sync);
      await push;
      await pumpEventQueue();
      expect(sync.pushes, isEmpty);
      expect(model.chosen, <String>['upstream']);
      expect((model.phase, model.canPush), (PushSheetPhase.ready, true));
    });

    test('a git.push changed between the reads of the config and of the default remotes counts as changed', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        over: _MovingPushSync(),
        dryRunsOut: true,
      );
      final Future<void> push = model.push();
      await _answer(sync);
      await push;
      await pumpEventQueue();
      expect(sync.pushes, isEmpty);
      final int plans = sync.log.where((entry) => entry == 'jj git push --all --dry-run').length;
      expect(plans, 2, reason: 'the sheet loads again');
      expect(model.chosen, <String>['upstream']);
      expect((model.phase, model.canPush), (PushSheetPhase.ready, true));
    });

    test("jj refuses an early push: its text stays over the new dry runs' rows, and the sheet is usable", () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await opening(
        configure: (sync) => sync.pushAnswer = (request) => request.dryRun
            ? _plans(request)
            : throw const ZanshinFfiException('jj.invalid_input', 'Bookmark already exists'),
      );
      final Future<void> push = model.push();
      await _answer(sync);
      await push;
      await pumpEventQueue();
      expect((model.pushError?.context, model.closing, pushed.length), ('Bookmark already exists', false, 0));
      expect((model.phase, model.checking, model.rows.isEmpty), (PushSheetPhase.ready, false, false));
      expect(model.canPush, isTrue);
      final int plans = sync.log.where((entry) => entry == 'jj git push --all --dry-run').length;
      expect(plans, 2, reason: 'the dry runs are read again');
    });

    test('an early push that sends nothing: the sheet stays, plans again and says so; nobody hears of it', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await opening(
        configure: (sync) =>
            sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{}, nothingChanged: !request.dryRun),
      );
      final Future<void> push = model.push();
      await _answer(sync);
      await push;
      await pumpEventQueue();
      expect(sync.pushes, hasLength(1));
      expect((pushed.length, model.closing), (0, false));
      expect((model.phase, model.empty, model.canPush), (PushSheetPhase.ready, true, false));
    });

    test('Push is off while the remotes are read and with nothing chosen', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
      expect(model.canPush, isTrue);
      final Completer<void> names = sync.namesGate = Completer<void>();
      final Future<void> load = model.load();
      await pumpEventQueue();
      expect(model.canPush, isFalse);
      sync.namesGate = null;
      names.complete();
      await load;
      expect(model.canPush, isTrue);
      model
        ..toggle(_main)
        ..toggle(_v1);
      expect((model.empty, model.canPush), (true, false));
    });

    test('a mode has its ticks once its own dry run answered; back to the bare push they are there at once', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
        configure: (sync) => sync.dryRunGates['jj git push --dry-run'] = Completer<void>()..complete(),
      );
      List<bool?> ticks() => <bool?>[for (final PushEarlyRow row in model.earlyRows) model.tickOf(row.key)];
      expect(ticks(), <bool?>[false, false, true, true], reason: 'wip is skipped for its commit check');
      model.setMode(PushMode.all);
      expect(model.command, 'jj git push --all');
      expect(ticks(), <bool?>[null, null, null, null]);
      model.setMode(PushMode.bare);
      expect(ticks(), <bool?>[false, false, true, true]);

      model.setMode(PushMode.all);
      sync.dryRunGates['jj git push --deleted --dry-run'] = Completer<void>();
      await _answer(sync);
      expect(model.phase, PushSheetPhase.loading, reason: 'two dry runs are still out');
      expect(ticks(), <bool?>[false, false, true, false], reason: 'All leaves the tag out');
      sync.dryRunGates.values.last.complete();
      await pumpEventQueue();
      expect((model.phase, model.earlyRows.length, model.rows.length), (PushSheetPhase.ready, 0, 4));
    });

    for (final (String what, PushAnswer old) in <(String, PushAnswer)>[
      ('answers', _plans),
      ('is refused', (_) => throw const ZanshinFfiException('jj.invalid_input', 'no such remote')),
    ]) {
      test('a dry run for the remotes chosen before that $what late changes nothing', () async {
        const both = 'jj git push --remote origin --remote upstream --dry-run';
        final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushAnswer = ((request) => request.remotes == null ? old(request) : _plans(request))
            ..dryRunGates[both] = Completer<void>(),
        );
        model.toggleRemote('upstream');
        expect(model.command, 'jj git push --remote origin --remote upstream');
        await _answer(sync);
        expect(model.phase, PushSheetPhase.loading);
        expect((model.rows.length, model.planError), (0, null));
        expect(model.earlyRows, isNotEmpty);
        expect(model.earlyRows.where((row) => model.tickOf(row.key) != null), isEmpty);

        sync.dryRunGates[both]!.complete();
        await pumpEventQueue();
        expect((model.phase, model.planError), (PushSheetPhase.ready, null));
        expect(model.refOn(_main, 'upstream'), isNotNull);
      });
    }

    test('a ticked early row whose commit check is allowed puts its flag into the command that Push sends', () async {
      const PushRowKey fresh = (kind: PushRefKind.bookmark, name: 'fresh');
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..bookmarkRows = <Bookmark>[
            localRow('main', 'new', synced: false),
            remoteRow('main', 'origin', 'old', synced: false),
            remoteRow('main', 'upstream', 'old', synced: false),
            localRow('fresh', 'new'),
            remoteRow('fresh', 'origin', 'new'),
          ]
          ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            for (final String remote in request.remotes ?? const <String>['origin'])
              remote: <PushRef>[
                pushRef('main'),
                if (remote == 'upstream')
                  pushRef(
                    'fresh',
                    path: request.allowEmptyDescription ? PushPath.push : PushPath.skip,
                    rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription]),
                  ),
              ],
          }),
      );
      model.setAllow(PushAllow.emptyDescription, true);
      await pumpEventQueue();
      expect(model.command, 'jj git push');
      expect(model.rows, <PushRowKey>[_main]);

      sync
        ..dryRunGate = Completer<void>()
        ..dryRunGates['jj git push --remote origin --remote upstream --dry-run'] = (Completer<void>()..complete());
      model.toggleRemote('upstream');
      expect(model.command, 'jj git push --remote origin --remote upstream');
      await pumpEventQueue();
      const command = 'jj git push --remote origin --remote upstream --allow-empty-description';
      expect((model.phase, model.tickOf(fresh), model.command), (PushSheetPhase.loading, true, command));
      unawaited(model.push());
      await _answer(sync);
      expect(sync.pushes, <String>[command]);
    });

    test('a remote chosen before the first read of the refs answers: its early rows come with that read', () async {
      final bookmarks = Completer<void>();
      final (PushSheetModel model, FakeRemoteSync sync, _) = await opening(
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream']
          ..bookmarksGate = bookmarks,
      );
      model
        ..toggleRemote('upstream')
        ..toggleRemote('origin');
      expect(model.chosen, <String>['upstream']);
      expect(model.earlyRows, isEmpty);

      sync.bookmarksGate = null;
      bookmarks.complete();
      await pumpEventQueue();
      expect(model.phase, PushSheetPhase.loading);
      expect(model.earlyRows, hasLength(5));
      expect(model.earlyRows.expand((row) => row.lines.keys).toSet(), <String>{'upstream'});
      await _answer(sync);
    });

    test('a load that brings another default remote lists its early rows, and no row of the remotes before', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => _refs(sync).names = <String>['origin', 'upstream'],
      );
      expect((model.rows.length, model.earlyRows.length), (4, 0));
      sync
        ..pushRemoteNames = <String>['upstream']
        ..dryRunGate = Completer<void>();
      unawaited(model.reloadRemotes());
      await pumpEventQueue();
      expect(model.chosen, <String>['upstream']);
      expect(model.rows, isEmpty);
      expect(model.earlyRows.expand((row) => row.lines.keys).toSet(), <String>{'upstream'});
      await _answer(sync);
      expect((model.rows.length, model.earlyRows.length), (4, 0));
    });

    test('a load that brings a remote nobody chose keeps the rows while its dry runs are out', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(configure: _refs);
      sync
        ..names = <String>['origin', 'fork']
        ..dryRunGate = Completer<void>();
      unawaited(model.reloadRemotes());
      await pumpEventQueue();
      expect(model.remoteNames, <String>['origin', 'fork']);
      expect(model.chosen, <String>['origin']);
      expect((model.phase, model.rows.length, model.earlyRows.length), (PushSheetPhase.loading, 4, 0));
      await _answer(sync);
    });

    test('a load that brings a new default remote lists its early rows from the refs read after it', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(configure: _refs);
      final bookmarks = Completer<void>();
      _refs(sync)
        ..names = <String>['origin', 'upstream']
        ..pushRemoteNames = <String>['upstream']
        ..bookmarkRows = <Bookmark>[...sync.bookmarkRows, remoteRow('main', 'upstream', 'new')]
        ..bookmarksGate = bookmarks
        ..dryRunGate = Completer<void>();
      unawaited(model.reloadRemotes());
      await pumpEventQueue();
      expect(model.chosen, <String>['upstream']);
      expect(model.earlyRows, isEmpty, reason: 'the refs read before do not know that upstream has main');

      sync.bookmarksGate = null;
      bookmarks.complete();
      await pumpEventQueue();
      expect(model.earlyRows, hasLength(4));
      expect(model.earlyRows.map((row) => row.key), isNot(contains(_main)));
      await _answer(sync);
    });

    test(
      'a re-plan for the same remotes keeps the rows; a mode chosen in it ticks them as its last plan does',
      () async {
        final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(configure: _refs);
        sync.dryRunGate = Completer<void>();
        unawaited(model.replan());
        await pumpEventQueue();
        expect((model.phase, model.earlyRows.length, model.rows.length), (PushSheetPhase.loading, 0, 4));
        model.setMode(PushMode.all);
        expect(model.command, 'jj git push --all');
        expect(model.rows.where(model.sent), <PushRowKey>[_main, _feature]);
        await _answer(sync);
        expect(sync.log.last, 'jj git push --all --dry-run', reason: 'the chosen mode is checked');
      },
    );

    test('a change of the remotes takes the refusal of the dry runs for the remotes before away', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => _refs(sync)
          ..names = <String>['origin', 'upstream']
          ..pushAnswer = (_) => throw const ZanshinFfiException('jj.invalid_input', 'no such remote'),
      );
      expect((model.planError?.context, model.canPush), ('no such remote', false));
      sync.dryRunGate = Completer<void>();
      model.toggleRemote('upstream');
      expect((model.planError, model.earlyRows.length, model.canPush), (null, 5, true));
      await _answer(sync);
      expect((model.planError?.context, model.earlyRows.length), ('no such remote', 0));
    });

    test('neither a remote nor a mode can be chosen while the remotes are read', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.names = <String>['origin', 'upstream'],
      );
      final Completer<void> names = sync.namesGate = Completer<void>();
      final Future<void> load = model.load();
      await pumpEventQueue();
      expect(model.choosable, isFalse);
      model
        ..toggleRemote('upstream')
        ..setMode(PushMode.all);
      expect(model.command, 'jj git push');
      sync.namesGate = null;
      names.complete();
      await load;
      expect(model.choosable, isTrue);
    });
  });

  test('another choice leaves Push on while its dry run is out, and Push sends the new command', () async {
    final choices = <String, ValueChanged<PushSheetModel>>{
      'jj git push --tracked': (model) => model.setMode(PushMode.tracked),
      'jj git push --remote origin --remote upstream': (model) => model.toggleRemote('upstream'),
      'jj git push --tag v1': (model) => model.toggle(_main),
      'jj git push --allow-empty-description': (model) => model.setAllow(PushAllow.emptyDescription, true),
    };
    for (final MapEntry<String, ValueChanged<PushSheetModel>>(key: command, value: choose) in choices.entries) {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.names = <String>['origin', 'upstream'],
      );
      sync.dryRunGate = Completer<void>();
      choose(model);
      await pumpEventQueue();
      expect((model.command, model.canPush), (command, true));
      unawaited(model.push());
      await pumpEventQueue();
      expect(sync.pushes, <String>[command]);
      await _answer(sync);
    }
  });

  test('a remote with nothing to push, then another one ticked: Push is on while their dry runs are out', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync
        ..names = <String>['origin', 'upstream']
        ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{'origin': <PushRef>[]}),
    );
    expect((model.empty, model.canPush), (true, false));
    sync.dryRunGate = Completer<void>();
    model.toggleRemote('upstream');
    expect((model.empty, model.canPush), (false, true));
    expect(model.command, 'jj git push --remote origin --remote upstream');
    await _answer(sync);
    expect((model.empty, model.canPush), (true, false));
  });

  test('replanFailed answers false when another choice, not checked yet, replaced the command it waited for', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    final check = Completer<void>();
    sync.pushAnswer = (request) {
      // The change row's dry run, the last of the plans, holds the command's dry run, which starts after it.
      if (request.changes.isNotEmpty) {
        sync.dryRunGate = check;
      }
      return request.dryRun ? _plans(request) : throw const ZanshinFfiException('jj.git_push_failed', 'hung up');
    };
    await model.push();
    expect(model.pushError, isNotNull);
    final Future<bool> again = model.replanFailed();
    await pumpEventQueue();
    expect((model.phase, model.checking), (PushSheetPhase.ready, true), reason: 'the dry run of the command is out');

    sync.dryRunGate = Completer<void>();
    model.setMode(PushMode.tracked);
    check.complete();
    expect(await again, isFalse);
    expect((model.checking, model.canPush), (true, true), reason: 'the user can still press Push');
    await _answer(sync);
  });

  test('replanFailed answers false when the mode changed while it planned again', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    sync.pushAnswer = (request) =>
        request.dryRun ? _plans(request) : throw const ZanshinFfiException('jj.git_push_failed', 'hung up');
    await model.push();
    sync.dryRunGate = Completer<void>();
    final Future<bool> again = model.replanFailed();
    await pumpEventQueue();
    model.setMode(PushMode.all);
    expect(model.command, 'jj git push --all');
    await _answer(sync);
    expect(await again, isFalse);
    expect((model.checking, model.canPush), (false, true), reason: 'the user can press Push for All');
  });

  test(
    'replanFailed answers false while failed dry runs hide rows ticked by hand: the change alone was not pushed',
    () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
      model
        ..setAllow(PushAllow.emptyDescription, true)
        ..setChange(true);
      await pumpEventQueue();
      const command = 'jj git push --bookmark main --bookmark wip --tag v1 --change @ --allow-empty-description';
      expect(model.command, command);
      var broken = true;
      sync.pushAnswer = (request) => !request.dryRun
          ? throw const ZanshinFfiException('jj.git_push_failed', 'hung up')
          : broken && request.mode != PushMode.custom
          ? throw const ZanshinFfiException('jj.revset_parse_error', 'revsets.git-push does not parse')
          : _plans(request);
      await model.push();
      expect(await model.replanFailed(), isFalse);
      broken = false;
      expect(await model.replanFailed(), isTrue);
      expect(model.command, command);
    },
  );

  test('a re-plan whose dry runs fail hides the rows, and the next one shows them with the same ticks', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    model.toggle(_main);
    await pumpEventQueue();
    const command = 'jj git push --tag v1';
    expect(model.command, command);
    sync.pushAnswer = (_) => throw const ZanshinFfiException('jj.config_error', 'Failed to parse template');
    await model.replan();
    expect((model.rows.length, model.canPush), (0, false));
    sync.pushAnswer = _plans;
    await model.replan();
    expect(model.command, command);
  });

  test('a Retry repeats the command the window showed, without the ticks that failed dry runs hid then', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    model
      ..setAllow(PushAllow.emptyDescription, true)
      ..setChange(true);
    await pumpEventQueue();
    var broken = true;
    sync.pushAnswer = (request) => !request.dryRun
        ? throw const ZanshinFfiException('jj.git_push_failed', 'hung up')
        : broken && request.mode != PushMode.custom
        ? throw const ZanshinFfiException('jj.revset_parse_error', 'revsets.git-push does not parse')
        : _plans(request);
    await model.replan();
    const command = 'jj git push --change @ --allow-empty-description';
    expect(model.command, command);
    await model.push();
    for (broken in <bool>[true, false]) {
      expect((await model.replanFailed(), model.command), (true, command), reason: 'the bulk dry runs fail: $broken');
    }
  });

  test('a push that is not early and sends nothing finishes as before', () async {
    final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet();
    sync.pushAnswer = (request) =>
        request.dryRun ? _plans(request) : pushResult(<String, List<PushRef>>{}, nothingChanged: true);
    await model.push();
    expect((pushed.length, model.closing), (1, true));
  });

  test("the result's rows, the tracking and the named refs stand in jj's order", () async {
    const PushRowKey docs = (kind: PushRefKind.bookmark, name: 'docs');
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => _refs(sync)
        ..bookmarkRows = <Bookmark>[localRow('wip', 'new'), localRow('main', 'new'), localRow('docs', 'new')]
        ..pushAnswer = (request) => pushResult(
          <String, List<PushRef>>{
            'origin': <PushRef>[
              for (final name in <String>['push-made', 'docs', 'main', 'wip'])
                if (name != 'push-made' || !request.dryRun) pushRef(name, untracked: PushUntracked.localAhead),
            ],
          },
          failure: request.dryRun
              ? null
              : const PushFailure(kind: PushFailureKind.someRefsFailed, message: 'Failed to push some bookmarks'),
        ),
    );
    model
      ..toggle(_main)
      ..toggle(_main);
    await pumpEventQueue();
    expect(model.command, 'jj git push --bookmark wip --bookmark main --bookmark docs');
    expect(model.tracks.map((track) => track.key), <PushRowKey>[_wip, _main, docs]);
    await model.push();
    expect(model.phase, PushSheetPhase.done);
    expect(model.resultRows, <PushRowKey>[_wip, _main, docs, (kind: PushRefKind.bookmark, name: 'push-made')]);
  });

  test('a failing dry run of the composed command keeps Push disabled with its text', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    sync.pushAnswer = (request) => request.mode == PushMode.custom
        ? throw const ZanshinFfiException('jj.invalid_input', 'bad pattern')
        : _plans(request);
    model.toggle(_main);
    await pumpEventQueue();
    expect(model.canPush, isFalse);
    expect(model.checkError, 'bad pattern');

    sync.pushAnswer = (request) => request.mode == PushMode.tracked
        ? pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', path: PushPath.abort)],
            },
            failure: const PushFailure(kind: PushFailureKind.refRefused, message: 'refused', hint: 'a hint'),
          )
        : _plans(request);
    model.setMode(PushMode.tracked);
    await pumpEventQueue();
    expect(model.canPush, isFalse);
    expect(model.checkError, 'refused\na hint');
  });

  test("a change refusal, a fix-it failure and a failed check, thrown or answered, show jj's hints", () async {
    // Each path refuses with its own text, so no getter can pass on another path's error. Some of jj's texts end with a
    // line break.
    ZanshinFfiException hinted(String path) => ZanshinFfiException.withReport(
      'jj.invalid_input',
      '$path refused\nCaused by: $path\n',
      precondition: null,
      warnings: const <ZanshinWarning>[],
      hints: <String>['$path h1', '$path h2'],
    );
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync
        ..pushAnswer = ((request) => request.mode != PushMode.custom
            ? _plans(request)
            : throw hinted(request.changes.isNotEmpty ? 'change' : 'check'))
        ..trackError = hinted('fix'),
    );
    final said = <String?>[model.changeRefusal];
    await model.track(_main, 'main@origin');
    said.add(model.fixErrorOf(_main));
    model.toggle(_main);
    await pumpEventQueue();
    said.add(model.checkError);

    sync.pushAnswer = (request) => request.mode != PushMode.tracked
        ? _plans(request)
        : pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main', path: PushPath.abort)],
            },
            failure: const PushFailure(
              kind: PushFailureKind.refRefused,
              message: 'answer refused\nCaused by: answer\n',
              hint: 'answer h1',
            ),
          );
    model.setMode(PushMode.tracked);
    await pumpEventQueue();
    said.add(model.checkError);
    expect(said, <String>[
      'change refused\nCaused by: change\nchange h1\nchange h2',
      'fix refused\nCaused by: fix\nfix h1\nfix h2',
      'check refused\nCaused by: check\ncheck h1\ncheck h2',
      'answer refused\nCaused by: answer\nanswer h1',
    ]);
    expect(sync.pushes, isEmpty);
  });

  group('two pushes by hand', () {
    const PushRowKey beta = (kind: PushRefKind.bookmark, name: 'beta');
    const PushRowKey docs = (kind: PushRefKind.bookmark, name: 'docs');

    /// `docs` unticked: `main` goes to both remotes and `beta`, which upstream does not have, to origin alone, as do
    /// [more].
    Future<(PushSheetModel, PushRepo)> twoPushes({
      List<RepoRef> more = const <RepoRef>[],
      ValueChanged<List<String>>? onPush,
    }) async {
      const onBoth = <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older};
      final repo = PushRepo(<RepoRef>[
        RepoRef('beta', on: const <String, OnRemote>{'origin': OnRemote.older}),
        RepoRef('docs', on: onBoth),
        RepoRef('main', on: onBoth),
        ...more,
      ]);
      final PushAnswer planned = repo.pushAnswer;
      final (PushSheetModel model, _, _) = await _sheet(
        over: repo,
        configure: (sync) => sync.pushAnswer = planned,
        onPush: onPush,
      );
      model.toggle(docs);
      await pumpEventQueue();
      expect(model.requests, hasLength(2));
      return (model, repo);
    }

    test('the sign plan has the commits of both, each once', () async {
      UnsignedCommit commit(String id) => UnsignedCommit(commitId: id, changeId: 'zzzz', changePrefixLen: 2);
      final (PushSheetModel model, PushRepo repo) = await twoPushes();
      final PushAnswer planned = repo.pushAnswer;
      repo.pushAnswer = (request) => pushResult(
        <String, List<PushRef>>{
          for (final PushRemote remote in planned(request).remotes) remote.name: remote.refs,
        },
        signPlan: PushSignPlan(
          toSign: <UnsignedCommit>[commit('both'), for (final String name in request.bookmarks) commit(name)],
          skipped: <UnsignedCommit>[commit('old')],
        ),
      );
      await model.replan();
      await pumpEventQueue();
      expect(model.signPlan?.toSign.map((commit) => commit.commitId), <String>['both', 'main', 'beta']);
      expect(model.signPlan?.skipped.map((commit) => commit.commitId), <String>['old']);
    });

    test('jj refuses the dry run of one of them: no sign note counts the other one alone', () async {
      final (PushSheetModel model, PushRepo repo) = await twoPushes();
      final PushAnswer planned = repo.pushAnswer;
      repo.pushAnswer = (request) {
        if (request.remotes != null) {
          throw const ZanshinFfiException('jj.backend_error', 'No such operation');
        }
        return pushResult(
          <String, List<PushRef>>{for (final PushRemote remote in planned(request).remotes) remote.name: remote.refs},
          signPlan: const PushSignPlan(
            toSign: <UnsignedCommit>[UnsignedCommit(commitId: 'main', changeId: 'zzzz', changePrefixLen: 2)],
            skipped: <UnsignedCommit>[],
          ),
        );
      };
      await model.replan();
      await pumpEventQueue();
      expect(model.checkError, 'No such operation');
      expect((model.signPlan, model.emptyRemotes.length), (null, 0));
    });

    test('dry runs that fail in between: a bookmark that another program pushed to origin meanwhile is not created on '
        'upstream', () async {
      final (PushSheetModel model, PushRepo repo) = await twoPushes();
      model
        ..toggle(beta)
        ..toggle(beta);
      final PushAnswer planned = repo.pushAnswer;
      repo.pushAnswer = (_) => throw const ZanshinFfiException('jj.backend_error', 'No such operation');
      await model.replan();
      await pumpEventQueue();
      expect(model.planError?.context, 'No such operation');
      repo.pushAnswer = planned;
      repo.refs.firstWhere((ref) => ref.name == 'beta').on['origin'] = OnRemote.synced;
      await model.replan();
      await pumpEventQueue();
      expect((model.tickOf(beta), model.tracks.length, model.command), (false, 0, 'jj git push --bookmark main'));
    });

    for (final whileItRuns in <bool>[true, false]) {
      test(
        'another program changes the remotes while ${whileItRuns ? 'they run' : 'the result shows'}: Push again reads '
        'them first, and sends nothing to other ones',
        () async {
          final (PushSheetModel model, PushRepo repo) = await twoPushes();
          repo
            ..pushGate = Completer<void>()
            ..answerPush = (request, result) => request.remotes == null
                ? result
                : throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
          Future<void> change() async {
            repo
              ..names = <String>['upstream']
              ..pushRemoteNames = <String>['upstream'];
            await model.reloadRemotes();
          }

          final Future<void> push = model.push();
          await pumpEventQueue();
          if (whileItRuns) {
            await change();
          }
          repo.pushGate!.complete();
          await push;
          expect(model.phase, PushSheetPhase.done);
          if (!whileItRuns) {
            await change();
          }
          expect(model.phase, PushSheetPhase.done, reason: 'the result stays until the user goes on');

          repo
            ..answerPush = ((_, result) => result)
            ..log.clear();
          await model.pushAgain();
          await pumpEventQueue();
          expect((model.chosen.join(', '), model.phase), ('upstream', PushSheetPhase.ready));
          expect(repo.pushes, isEmpty);
        },
      );
    }

    test('a refused track sends none of them', () async {
      final (PushSheetModel model, PushRepo repo) = await twoPushes(
        more: <RepoRef>[
          RepoRef('next', on: const <String, OnRemote>{'origin': OnRemote.older}),
        ],
      );
      repo.trackError = const ZanshinFfiException('jj.invalid_input', 'No such remote bookmark');
      model.toggleCreate(beta, 'upstream');
      await pumpEventQueue();
      expect(
        model.command,
        'jj git push --bookmark beta --bookmark main\njj git push --remote origin --bookmark next',
      );
      await model.push();
      expect(repo.pushes, isEmpty);
      expect((model.phase, model.outcome), (PushSheetPhase.ready, null));
      expect(model.pushError?.context, 'No such remote bookmark');
    });

    test('Push before the check answers tracks first too', () async {
      final (PushSheetModel model, PushRepo repo) = await twoPushes();
      model.toggleCreate(beta, 'upstream');
      expect(model.checking, isTrue);
      repo.log.clear();
      await model.push();
      await pumpEventQueue();
      final List<String> ran = repo.log.where((call) => !call.endsWith('--dry-run')).toList();
      expect(ran, <String>['track beta@upstream', 'jj git push --bookmark beta --bookmark main']);
      expect(repo.onRemotes, containsAll(<String>['origin beta', 'upstream beta']));
    });

    test(
      'jj refuses a push sent before the check answered: the result has the row with each remote it was to go to, as '
      'the lists tell it',
      () async {
        final (PushSheetModel model, PushRepo repo) = await twoPushes(
          more: <RepoRef>[
            RepoRef(
              'next',
              on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.untrackedEqual},
            ),
          ],
        );
        model.toggleRemote('upstream');
        await pumpEventQueue();
        repo
          ..answerPush = ((_, _) => throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up'))
          ..dryRunGate = Completer<void>();
        model.toggleRemote('upstream');
        await pumpEventQueue();
        expect(
          (model.checking, model.command),
          (true, 'jj git push --bookmark main --bookmark next\njj git push --remote origin --bookmark beta'),
        );
        final Future<void> push = model.push();
        await _answer(repo);
        await push;
        expect(model.phase, PushSheetPhase.done);
        expect(
          <String>[
            for (final PushRemote remote in model.outcome!.remotes)
              for (final PushRef ref in remote.refs)
                '${remote.name} ${ref.name} ${ref.before?[0]} ${ref.after?[0]} ${ref.status.name}',
          ],
          <String>[
            'origin main a b notReached',
            'origin next a b notReached',
            'origin beta a b notReached',
            'upstream main a b notReached',
          ],
          reason: 'next has nothing to send to upstream',
        );
      },
    );

    test('each push tells the remotes it goes to as it is sent, and none that is only chosen', () async {
      final told = <List<String>>[];
      final (PushSheetModel model, _) = await twoPushes(onPush: told.add);
      await model.push();
      expect(told, <List<String>>[
        <String>['origin', 'upstream'],
        <String>['origin'],
      ]);
    });

    test('another program changes the remotes: a bookmark that goes to none of them loses its tick, and is created on '
        'none', () async {
      final (PushSheetModel model, PushRepo repo) = await twoPushes();
      Future<void> change(List<String> remotes) async {
        repo
          ..names = remotes
          ..pushRemoteNames = remotes;
        await model.reloadRemotes();
        await pumpEventQueue();
      }

      await change(<String>['upstream']);
      expect((model.tickOf(beta), model.command), (false, 'jj git push --bookmark main'));
      await change(<String>['origin', 'upstream']);
      expect((model.tickOf(beta), model.command), (false, 'jj git push --bookmark main'));
    });

    test('another program adds a default remote: a bookmark that it does not have is not created there', () async {
      final repo = PushRepo(
        <RepoRef>[
          RepoRef('beta', on: const <String, OnRemote>{'origin': OnRemote.older}),
        ],
        remotes: const <String>['origin'],
      );
      final PushAnswer planned = repo.pushAnswer;
      final (PushSheetModel model, _, _) = await _sheet(over: repo, configure: (sync) => sync.pushAnswer = planned);
      model
        ..toggle(beta)
        ..toggle(beta);
      await pumpEventQueue();
      expect((model.tickOf(beta), model.command), (true, 'jj git push --bookmark beta'));
      repo
        ..names = <String>['origin', 'upstream']
        ..pushRemoteNames = <String>['origin', 'upstream'];
      await model.reloadRemotes();
      await pumpEventQueue();
      expect((model.tickOf(beta), model.goesTo(beta, 'upstream')), (true, false));
      expect(model.command, 'jj git push --remote origin --bookmark beta');
    });

    test(
      'another program replaces the default remote: a bookmark that the new one does not have loses its tick',
      () async {
        final repo = PushRepo(
          <RepoRef>[
            RepoRef('beta', on: const <String, OnRemote>{'origin': OnRemote.older}),
            RepoRef('main', on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older}),
          ],
          remotes: const <String>['origin'],
        );
        final PushAnswer planned = repo.pushAnswer;
        final (PushSheetModel model, _, _) = await _sheet(over: repo, configure: (sync) => sync.pushAnswer = planned);
        model
          ..toggle(beta)
          ..toggle(beta);
        repo
          ..names = <String>['upstream']
          ..pushRemoteNames = <String>['upstream'];
        await model.reloadRemotes();
        await pumpEventQueue();
        expect((model.tickOf(beta), model.command), (false, 'jj git push --bookmark main'));
      },
    );
  });

  group('untracked same-name refs', () {
    const ({PushRefKind kind, String name}) side = (kind: PushRefKind.bookmark, name: 'side');
    const ({PushRefKind kind, String name}) docs = (kind: PushRefKind.bookmark, name: 'docs');
    const ({PushRefKind kind, String name}) tag = (kind: PushRefKind.tag, name: 'v2');
    PushRef untracked(String name, PushUntracked kind, {PushRefKind refKind = PushRefKind.bookmark}) {
      final refusal = PushRefusal(kind: PushRefusalKind.remoteUntracked, message: 'Non-tracking remote $name@origin');
      return pushRef(
        name,
        kind: refKind,
        actionKind: null,
        path: PushPath.skip,
        untracked: kind,
        refusal: refusal,
        explicitRefusal: refusal,
      );
    }

    /// `side` equal to origin's untracked `side`, `docs` behind origin's, the tag `v2` ahead of origin's; nothing else
    /// to push.
    GitPushResult plan(PushRequest request) => pushResult(<String, List<PushRef>>{
      'origin': <PushRef>[
        if (request.mode == PushMode.bare) ...<PushRef>[
          untracked('side', PushUntracked.equal),
          untracked('docs', PushUntracked.remoteAhead),
          untracked('v2', PushUntracked.localAhead, refKind: PushRefKind.tag),
        ],
        if (request.mode == PushMode.custom)
          for (final String name in request.bookmarks) pushRef(name),
      ],
    });

    test('equal or behind ticks and is tracked first; remote ahead blocks the row', () async {
      final (PushSheetModel model, _, _) = await _sheet(configure: (sync) => sync.pushAnswer = plan);
      expect(model.untrackedOf(side), <String, PushUntracked>{'origin': PushUntracked.equal});
      expect(model.explicitRefusalOf(side), isNull, reason: 'a classified untracked ref is no refusal');
      expect(model.tickable(side), isTrue);
      expect(model.blockedOf(docs), (untracked: PushUntracked.remoteAhead, remote: 'origin'));
      expect(model.tickable(docs), isFalse);
      expect(model.tracks, isEmpty, reason: 'nothing ticked yet');

      model
        ..toggle(side)
        ..toggle(tag);
      expect(model.tracks.map((track) => track.command), <String>[
        'jj bookmark track side@origin',
        'jj tag track v2@origin',
      ]);
      expect(model.command, 'jj git push --bookmark side --tag v2');
    });

    test(
      'a new ref that jj refuses by name, as it tracks a remote that is not chosen, ticks and is tracked first',
      () async {
        const newRemote = PushRefusal(
          kind: PushRefusalKind.newRemote,
          message: 'Refusing to create new remote bookmark side@origin',
          hint: 'Run `jj bookmark track side@origin` and try again.',
        );
        final (PushSheetModel model, _, _) = await _sheet(
          configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[
              pushRef(
                'side',
                actionKind: PushActionKind.add,
                path: PushPath.skip,
                refusal: newRemote,
                explicitRefusal: newRemote,
              ),
            ],
          }),
        );
        expect(model.explicitRefusalOf(side), isNull);
        expect(model.isSecond(side, 'origin'), isFalse, reason: 'no other chosen remote has it');
        model.toggle(side);
        expect(model.sent(side), isTrue);
        expect(model.tracks.map((track) => track.command), <String>['jj bookmark track side@origin']);
      },
    );

    test('a remote chosen while its dry runs are out: a new ref is tracked there first if it tracks another remote, or '
        'will; jj\'s own @git is none', () async {
      const newRemote = PushRefusal(
        kind: PushRefusalKind.newRemote,
        message: 'Refusing to create new remote bookmark topic@origin',
      );
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync
          ..names = <String>['origin', 'upstream', 'mirror']
          ..bookmarkRows = <Bookmark>[
            localRow('even', 'new'),
            remoteRow('even', 'origin', 'new', tracked: false),
            localRow('plain', 'new'),
            remoteRow('plain', 'git', 'new'),
            localRow('topic', 'new'),
            remoteRow('topic', 'mirror', 'new'),
          ]
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[
              untracked('even', PushUntracked.equal),
              pushRef('plain', actionKind: PushActionKind.add, path: PushPath.skip),
              pushRef(
                'topic',
                actionKind: PushActionKind.add,
                path: PushPath.skip,
                refusal: newRemote,
                explicitRefusal: newRemote,
              ),
            ],
          }),
      );
      for (final name in <String>['even', 'plain', 'topic']) {
        model.toggle((kind: PushRefKind.bookmark, name: name));
      }
      await pumpEventQueue();
      sync.dryRunGate = Completer<void>();
      model.toggleRemote('upstream');
      await pumpEventQueue();
      expect(model.checking, isTrue);
      expect(
        model.command,
        'jj git push --remote origin --remote upstream --bookmark even --bookmark plain --bookmark topic',
      );
      expect(model.tracks.map((track) => track.symbol), <String>[
        'even@origin',
        'even@upstream',
        'topic@origin',
        'topic@upstream',
      ]);
    });

    test('only to-track rows: one check dry run tracks both; Push tracks each, then pushes', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet(
        configure: (sync) => sync.pushAnswer = plan,
      );
      final int before = sync.log.length;
      model
        ..toggle(side)
        ..toggle(tag);
      await pumpEventQueue();
      const check = 'jj git push --bookmark side --tag v2 (track side@origin; track tags v2@origin) --dry-run';
      expect(sync.log.skip(before).where((entry) => entry.endsWith('--dry-run')).last, check);
      expect(model.checking, isFalse);
      expect(model.checkError, isNull);
      expect(model.canPush, isTrue);

      final int checked = sync.log.length;
      await model.push();
      expect(sync.log.skip(checked), <String>[
        'track side@origin',
        'track tags v2@origin',
        'jj git push --bookmark side --tag v2',
      ]);
      expect(pushed, hasLength(1));
    });

    test('a push that hits a closed handle after its tracking re-plans nothing', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(configure: (sync) => sync.pushAnswer = plan);
      model
        ..toggle(side)
        ..toggle(tag);
      await pumpEventQueue();
      sync.pushAnswer = (request) => request.dryRun ? plan(request) : throw RepoHandleClosedError();
      final int checked = sync.log.length;
      await model.push();
      await pumpEventQueue();
      expect(sync.log.skip(checked).where((entry) => entry.endsWith('--dry-run')), isEmpty);
      expect(model.phase, PushSheetPhase.ready);
      expect(model.pushError, isNull);
    });

    test('a to-track row beside another: the check dry-runs the whole command after the tracking', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(configure: (sync) => sync.pushAnswer = plan);
      model
        ..toggle(side)
        ..setChange(true);
      await pumpEventQueue();
      expect(model.command, 'jj git push --bookmark side --change @');
      expect(sync.log.last, 'jj git push --bookmark side --change @ (track side@origin) --dry-run');
      expect(model.canPush, isTrue);
    });

    test('a to-track row whose commit jj rejects: the check fails, Push stays off and tracks nothing', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet(
        configure: (sync) => sync.pushAnswer = (request) => request.trackTags.isEmpty
            ? plan(request)
            : pushResult(
                <String, List<PushRef>>{'origin': const <PushRef>[]},
                failure: const PushFailure(
                  kind: PushFailureKind.commitRejected,
                  message: "Won't push commit 0123456789ab since it has no description",
                ),
              ),
      );
      model.toggle(tag);
      await pumpEventQueue();
      expect(model.checkError, "Won't push commit 0123456789ab since it has no description");
      expect(model.canPush, isFalse);

      final int before = sync.log.length;
      await model.push();
      expect(sync.log.skip(before), isEmpty, reason: 'no track, no push');
      expect(pushed, isEmpty);
    });

    test("sign-on-push: the sign plan is the check's, the to-track row's commits included", () async {
      const toSign = UnsignedCommit(commitId: 'c0ffee', changeId: 'zzzz', changePrefixLen: 2);
      final (PushSheetModel model, _, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = (request) => request.trackTags.contains('v2@origin')
            ? pushResult(
                <String, List<PushRef>>{
                  'origin': <PushRef>[pushRef('v2', kind: PushRefKind.tag)],
                },
                signPlan: const PushSignPlan(toSign: <UnsignedCommit>[toSign], skipped: <UnsignedCommit>[]),
              )
            : plan(request),
      );
      model.toggle(tag);
      await pumpEventQueue();
      expect(model.signPlan?.toSign.map((commit) => commit.commitId), <String>['c0ffee']);
    });

    test('a failed track stops before the push and keeps the sheet ready with jj\'s text', () async {
      final (PushSheetModel model, FakeRemoteSync sync, List<GitPushResult> pushed) = await _sheet(
        configure: (sync) => sync
          ..pushAnswer = plan
          ..trackError = const ZanshinFfiException('jj.invalid_input', 'No such remote bookmark'),
      );
      model.toggle(side);
      await pumpEventQueue();
      await model.push();
      expect(sync.pushes, isEmpty, reason: 'the push did not run');
      expect(model.phase, PushSheetPhase.ready);
      expect(model.pushError?.context, 'No such remote bookmark');
      expect(pushed, isEmpty);
    });

    test('a push that fails after the track keeps the tracking, shows the error and re-plans', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
        configure: (sync) => sync.pushAnswer = (request) =>
            request.dryRun ? plan(request) : throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up'),
      );
      model.toggle(side);
      await pumpEventQueue();
      await model.push();
      final int tracked = sync.log.indexOf('track side@origin');
      expect(tracked, isNonNegative);
      expect(sync.log.skip(tracked), contains('jj git push --dry-run'), reason: 'the plans changed with the track');
      expect(model.pushError?.context, 'remote hung up', reason: 'the re-plan keeps the error');
      expect(model.phase, PushSheetPhase.ready);
    });

    group('two remotes', () {
      /// [request]'s plan: `main` pushed to origin; `side` on each remote of [sideOn]: pushed (null) or untracked with
      /// that class. Named and tracked by the check, an equal `side` already matches and is left out.
      GitPushResult twoRemotes(Map<String, PushUntracked?> sideOn, PushRequest request) =>
          pushResult(<String, List<PushRef>>{
            for (final String remote in request.remotes ?? const <String>['origin'])
              remote: <PushRef>[
                if (request.mode == PushMode.bare) ...<PushRef>[
                  if (remote == 'origin') pushRef('main'),
                  if (sideOn.containsKey(remote))
                    switch (sideOn[remote]) {
                      null => pushRef('side'),
                      final PushUntracked kind => untracked('side', kind),
                    },
                ],
                if (request.mode == PushMode.custom)
                  for (final String name in request.bookmarks)
                    if ((name != 'main' || remote == 'origin') &&
                        !(name == 'side' &&
                            sideOn[remote] == PushUntracked.equal &&
                            request.trackBookmarks.contains('side@$remote')))
                      pushRef(name),
              ],
          });
      Future<(PushSheetModel, FakeRemoteSync)> sheet(Map<String, PushUntracked?> sideOn) async {
        final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushAnswer = ((request) => twoRemotes(sideOn, request)),
        );
        model.toggleRemote('upstream');
        await pumpEventQueue();
        return (model, sync);
      }

      test('a bulk mode tracks nothing, even for a row untracked on the other remote', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{
          'origin': null,
          'upstream': PushUntracked.equal,
        });
        expect(model.mode, PushMode.bare);
        expect(model.sent(side), isTrue);
        expect(model.tracks, isEmpty);
        expect(model.command, 'jj git push --remote origin --remote upstream');
      });

      test('equal on both: ticked, it is tracked on each remote', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{
          'origin': PushUntracked.equal,
          'upstream': PushUntracked.equal,
        });
        model.toggle(side);
        expect(model.tracks.map((track) => track.command), <String>[
          'jj bookmark track side@origin',
          'jj bookmark track side@upstream',
        ]);
      });

      test('equal on origin, diverged on upstream: the row cannot be ticked and tracks nothing', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{
          'origin': PushUntracked.equal,
          'upstream': PushUntracked.diverged,
        });
        expect(model.tickable(side), isFalse);
        model
          ..toggle(_main)
          ..toggle(side);
        expect(model.sent(side), isFalse);
        expect(model.tracks, isEmpty);
      });

      test('equal on origin, new on upstream: one tick sends it, tracked on both, as jj creates no new remote ref once '
          'it tracks one', () async {
        final (PushSheetModel model, _, _) = await _sheet(
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main'), untracked('side', PushUntracked.equal)],
              'upstream': <PushRef>[
                if (request.mode != PushMode.tracked)
                  pushRef(
                    'side',
                    actionKind: PushActionKind.add,
                    path: request.mode == PushMode.bare ? PushPath.skip : PushPath.push,
                  ),
              ],
            }),
        );
        model.toggleRemote('upstream');
        await pumpEventQueue();
        expect(model.isSecond(side, 'upstream'), isFalse, reason: 'origin has nothing to get');
        model.toggle(side);
        expect(model.tracks.map((track) => track.symbol), <String>['side@origin', 'side@upstream']);
        expect(model.command, 'jj git push --remote origin --remote upstream --bookmark main --bookmark side');
      });

      test('a remote whose only row is a local-ahead to-track row is not named as getting nothing', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{'upstream': PushUntracked.localAhead});
        model.toggle(side);
        await pumpEventQueue();
        expect(model.tracks.map((track) => track.remote), <String>['upstream']);
        expect(model.command, 'jj git push --remote origin --remote upstream --bookmark main --bookmark side');
        expect(model.emptyRemotes, isEmpty);
      });

      test('a remote whose only row is an equal to-track row gets nothing and is named', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{'upstream': PushUntracked.equal});
        model.toggle(side);
        await pumpEventQueue();
        expect(model.tracks.map((track) => track.remote), <String>['upstream']);
        expect(model.emptyRemotes, <String>['upstream']);
      });

      test('a remote unticked while the dry runs are out: the footer and Push track nothing on it any more', () async {
        final (PushSheetModel model, FakeRemoteSync sync) = await sheet(<String, PushUntracked?>{
          'origin': PushUntracked.localAhead,
          'upstream': PushUntracked.localAhead,
        });
        model.toggle(side);
        await pumpEventQueue();
        expect(model.tracks.map((track) => track.symbol), <String>['side@origin', 'side@upstream']);

        sync.dryRunGate = Completer<void>();
        model.toggleRemote('upstream');
        expect((model.command, model.canPush), ('jj git push --bookmark main --bookmark side', true));
        expect(model.tracks.map((track) => track.symbol), <String>['side@origin']);
        final Future<void> push = model.push();
        await _answer(sync);
        await push;
        expect(sync.log.where((entry) => !entry.endsWith('--dry-run')), <String>[
          'track side@origin',
          'jj git push --bookmark main --bookmark side',
        ]);
      });
    });

    test('Rename mine… renames the bookmark, then re-plans; a failure lands on the row', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(configure: (sync) => sync.pushAnswer = plan);
      final int before = sync.log.length;
      await model.rename(docs, 'docs-mine');
      expect(sync.log[before], 'rename docs docs-mine');
      expect(sync.log.skip(before + 1), contains(endsWith('--dry-run')));

      sync.renameError = const ZanshinFfiException('jj.invalid_input', 'Bookmark already exists: docs-mine');
      await model.rename(docs, 'docs-mine');
      expect(model.fixErrorOf(docs), 'Bookmark already exists: docs-mine');
    });
  });
}

/// The plans of a repository with `main` to push, `wip` skipped for its empty description, `feature` new (only `--all`,
/// and refused when named, as it tracks a remote that is not chosen) and the tag `v1`.
GitPushResult _plans(PushRequest request) {
  final List<String> remotes = request.remotes ?? const <String>['origin'];
  return pushResult(
    <String, List<PushRef>>{for (final String remote in remotes) remote: _planRows(request, remote)},
    created: <PushCreatedBookmark>[
      if (request.changes.isNotEmpty) const PushCreatedBookmark(name: 'push-ovknlmro', changeId: 'ovknlmro'),
    ],
  );
}

/// The rows [_plans] plans for [request] on [remote].
List<PushRef> _planRows(PushRequest request, String remote) {
  final upstream = remote == 'upstream';
  return switch (request.mode) {
    PushMode.bare => <PushRef>[
      pushRef('main'),
      pushRef('wip', path: PushPath.skip, rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription])),
      pushRef('v1', kind: PushRefKind.tag, actionKind: PushActionKind.add),
      if (upstream)
        pushRef(
          'feature',
          actionKind: PushActionKind.add,
          path: PushPath.skip,
          refusal: const PushRefusal(
            kind: PushRefusalKind.newRemote,
            message: 'Refusing to create new remote bookmark feature@upstream',
            hint: 'Run `jj bookmark track feature@upstream` and try again.',
          ),
        ),
    ],
    PushMode.tracked => <PushRef>[pushRef('main')],
    PushMode.all => <PushRef>[
      pushRef('main'),
      pushRef(
        'feature',
        actionKind: PushActionKind.add,
        explicitRefusal: const PushRefusal(
          kind: PushRefusalKind.newRemote,
          message: 'Refusing to create new remote bookmark feature@origin',
          hint: 'Run `jj bookmark track feature@origin` and try again.',
        ),
      ),
    ],
    PushMode.deleted => const <PushRef>[],
    PushMode.custom => <PushRef>[
      if (request.changes.isNotEmpty || request.named.isNotEmpty)
        pushRef(
          'push-ovknlmro',
          actionKind: PushActionKind.add,
          path: request.allowEmptyDescription ? PushPath.push : PushPath.abort,
          rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription], workingCopy: true),
        ),
      for (final String name in request.bookmarks) pushRef(name),
      for (final String name in request.tags) pushRef(name, kind: PushRefKind.tag),
    ],
  };
}

/// Gives [sync] bookmarks and a tag that differ from origin, in an order that is not by name, and `same`, which does not.
FakeRemoteSync _refs(FakeRemoteSync sync) => sync
  ..bookmarkRows = <Bookmark>[
    localRow('zeta', 'new', synced: false),
    remoteRow('zeta', 'origin', 'old', synced: false),
    localRow('wip', 'new'),
    localRow('same', 'new'),
    remoteRow('same', 'origin', 'new'),
    localRow('main', 'new'),
  ]
  ..tagRows = <Tag>[localTag('v1', 'new')];

/// Lets the held dry runs of [sync] answer.
Future<void> _answer(FakeRemoteSync sync) async {
  final Completer<void>? gate = sync.dryRunGate;
  sync.dryRunGate = null;
  gate?.complete();
  await pumpEventQueue();
}

/// The messages the sync writes to the log from now until the test ends.
List<String> _log() {
  final messages = <String>[];
  final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen((record) => messages.add(record.message));
  addTearDown(logs.cancel);
  return messages;
}

/// A port whose `git.push` moves from `origin` to `upstream` after the first read of the config or of the default push
/// remotes, so the two reads of one load differ.
class _MovingPushSync extends FakeRemoteSync {
  _MovingPushSync() {
    names = <String>['origin', 'upstream'];
    config = const PushConfig(gitPush: '"origin"');
  }

  @override
  Future<PushConfig> pushConfig() => super.pushConfig().whenComplete(_move);

  @override
  Future<List<String>> pushRemotes() => super.pushRemotes().whenComplete(_move);

  void _move() {
    config = const PushConfig(gitPush: '"upstream"');
    pushRemoteNames = <String>['upstream'];
  }
}

/// The sheet over a fake port answering [_plans], with @ as its change row. With [dryRunsOut] it comes back while its
/// first dry runs are held. [over] replaces the fake port; [onPush] hears the remotes of each push.
Future<(PushSheetModel, FakeRemoteSync, List<GitPushResult>)> _sheet({
  ValueChanged<FakeRemoteSync>? configure,
  bool dryRunsOut = false,
  FakeRemoteSync? over,
  ValueChanged<List<String>>? onPush,
}) async {
  final FakeRemoteSync sync = (over ?? FakeRemoteSync())..pushAnswer = _plans;
  if (dryRunsOut) {
    sync.dryRunGate = Completer<void>();
  }
  configure?.call(sync);
  final pushed = <GitPushResult>[];
  final model = PushSheetModel(
    sync: sync,
    change: (shown: const ZsChangeId('@'), rev: '@'),
    onPushed: pushed.addAll,
    // The project's fetch, as `SyncModel.fetch` runs it.
    fetch: ({remotes}) => sync.fetch(remotes: remotes).result,
    onPush: onPush,
  );
  addTearDown(model.dispose);
  final Future<void> load = model.load();
  if (!dryRunsOut) {
    await load;
  }
  await pumpEventQueue();
  return (model, sync, pushed);
}
