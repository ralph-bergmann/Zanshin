// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../../helpers/fake_remote_sync.dart';
import '../../helpers/push_answers.dart';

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
      expect(model.skippedOn(_wip, 'origin'), isNull, reason: 'a commit-check skip carries no refusal');
      expect(model.rejectionOf(_wip)?.reasonKinds, <PushRejectReason>[PushRejectReason.noDescription]);
      expect(model.request.command, 'jj git push');
      expect(model.canPush, isTrue, reason: 'the dry run of the command passed');
    },
  );

  test('a hand-picked refused row cannot be ticked', () async {
    final (PushSheetModel model, _, _) = await _sheet();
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
    expect(model.request.command, 'jj git push --allow-empty-description');
  });

  test('a hand-pick makes "As jj git push" inactive and names the refs; a bulk flag waits for its dry run', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
    model.toggle(_main);
    expect(model.mode, PushMode.custom);
    expect(model.request.command, 'jj git push --tag v1', reason: 'main unticked, v1 still named');
    model.toggle(_main);
    final String commandAfterRetick = model.request.command;
    expect(commandAfterRetick, 'jj git push --bookmark main --tag v1');

    final gate = Completer<void>();
    sync.pushAnswer = (request) {
      unawaited(gate.future);
      return _plans(request);
    };
    model.setMode(PushMode.tracked);
    final String commandTracked = model.request.command;
    expect(commandTracked, 'jj git push --tracked');
    expect(model.canPush, isFalse, reason: 'its dry run is still out');
    await pumpEventQueue();
    expect(sync.log.last, 'jj git push --tracked --dry-run');
    expect(model.canPush, isTrue);
  });

  test('two remotes: one line each; a new remote ref the bare plan leaves out is no skip', () async {
    final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet(
      configure: (sync) => sync.names = <String>['origin', 'upstream'],
    );
    expect(model.chosen, <String>['origin']);
    model.toggleRemote('upstream');
    await pumpEventQueue();
    expect(model.chosen, <String>['origin', 'upstream']);
    expect(model.request.command, 'jj git push --remote origin --remote upstream');
    expect(model.refOn(_main, 'origin'), isNotNull);
    expect(model.refOn(_main, 'upstream'), isNotNull);
    expect(model.skippedOn(_feature, 'upstream'), isNull, reason: 'naming a new remote ref pushes it');
    expect(model.skippedOn(_feature, 'origin'), isNull);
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
    expect(model.request.command, 'jj git push --tracked', reason: 'no sent ref needs the flag yet');
    model.setChange(true);
    expect(model.mode, PushMode.custom, reason: 'the change is named, so the refs are too');
    final String commandWithChange = model.request.command;
    expect(commandWithChange, 'jj git push --bookmark main --change @ --allow-empty-description');

    model.setName('mine');
    final String commandNamed = model.request.command;
    expect(commandNamed, 'jj git push --bookmark main --named mine=@ --allow-empty-description');
    model.setName('push-ovknlmro');
    expect(model.named, isFalse, reason: 'the generated name typed back stays generated');
    final String commandGeneratedAgain = model.request.command;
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
    expect((model.phase, model.result?.failure?.kind), (PushSheetPhase.done, PushFailureKind.pushError));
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
            failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Failed to push some bookmarks'),
            errors: <String, String>{'upstream': 'Could not resolve host'},
            finished: <String>{'origin'},
          );
    await model.push();
    expect(model.phase, PushSheetPhase.done);
    expect(model.result?.recorded, isFalse);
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
      expect(model.result?.failure?.kind, PushFailureKind.cancelled);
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

    test('a stop while the default push remotes are read: the push never starts, nothing was sent', () async {
      final (PushSheetModel model, FakeRemoteSync sync, _) = await _sheet();
      final Future<void> push = model.push();
      model.cancel();
      await push;
      expect(sync.pushes, isEmpty);
      expect((model.phase, model.pushError, model.stopped), (PushSheetPhase.ready, null, const <String>[]));
    });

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
                recorded: true,
                failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Failed to push some bookmarks'),
                errors: <String, String>{'upstream': 'Could not resolve host'},
                finished: <String>{'origin'},
              );
      model.cancel();
      sync.pushGate!.complete();
      await push;
      expect(model.phase, PushSheetPhase.done);
      expect(model.stopped, isNull);
      expect(model.result?.failure?.kind, PushFailureKind.pushError);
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
      final model = PushSheetModel(sync: sync, onPushed: pushed.add, fetch: ({remotes}) async {});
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
                recorded: true,
                failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Failed to push some bookmarks'),
                errors: <String, String>{'upstream': 'Could not resolve host'},
                finished: <String>{'origin'},
              );
      final Future<void> push = model.push();
      await pumpEventQueue();

      model.dispose();
      sync.pushGate!.complete();
      await push;
      expect(pushed, hasLength(1));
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
      expect(out, hasLength(4), reason: "the four modes' dry runs");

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

    test('Track runs jj bookmark track on the refusal\'s remote, then re-plans', () async {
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

  test("a change refusal, a fix-it failure and a commit-check failure thrown with hints show jj's hints", () async {
    // Each path refuses with its own text, so no getter can pass on another path's error.
    ZanshinFfiException hinted(String path) => ZanshinFfiException.withReport(
      'jj.invalid_input',
      '$path refused',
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
    expect(model.changeRefusal, 'change refused\nchange h1\nchange h2');

    await model.track(_main, 'main@origin');
    expect(model.fixErrorOf(_main), 'fix refused\nfix h1\nfix h2');

    model.toggle(_main);
    await pumpEventQueue();
    expect(model.checkError, 'check refused\ncheck h1\ncheck h2');
    expect(sync.pushes, isEmpty);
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
        action: null,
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
      expect(model.skippedOn(side, 'origin'), isNull);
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
      expect(model.request.command, 'jj git push --bookmark side --tag v2');
    });

    test(
      'a new ref that naming still refuses (tracked on another remote) keeps its refusal and stays unticked',
      () async {
        const newRemote = PushRefusal(
          kind: PushRefusalKind.newRemote,
          message: 'Refusing to create new remote bookmark side@origin',
          hint: 'Run `jj bookmark track side@origin` and try again.',
        );
        final (PushSheetModel model, _, _) = await _sheet(
          configure: (sync) => sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[
              pushRef('side', path: PushPath.skip, refusal: newRemote, explicitRefusal: newRemote),
            ],
          }),
        );
        expect(model.skippedOn(side, 'origin'), isNull, reason: "the mode's new-remote skip is no line of its own");
        expect(model.explicitRefusalOf(side), (refusal: newRemote, remote: 'origin'));
        expect(model.tickable(side), isFalse);
      },
    );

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
      expect(model.request.command, 'jj git push --bookmark side --change @');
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
        expect(model.request.command, 'jj git push --remote origin --remote upstream');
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

      test('equal on origin, new on upstream: the row cannot be ticked, as jj creates no new remote ref once it '
          'tracks one', () async {
        final (PushSheetModel model, _, _) = await _sheet(
          configure: (sync) => sync
            ..names = <String>['origin', 'upstream']
            ..pushAnswer = (request) => pushResult(<String, List<PushRef>>{
              'origin': <PushRef>[pushRef('main'), untracked('side', PushUntracked.equal)],
              'upstream': <PushRef>[
                pushRef('side', action: 'add to bbbbbbbbbbbb', actionKind: PushActionKind.add, after: 'b' * 40),
              ],
            }),
        );
        model.toggleRemote('upstream');
        await pumpEventQueue();
        expect(model.splitOf(side), (tracked: 'origin', fresh: 'upstream'));
        expect(model.tickable(side), isFalse);
        model.toggleRemote('upstream');
        await pumpEventQueue();
        expect(model.splitOf(side), isNull, reason: 'one remote at a time');
        expect(model.tickable(side), isTrue);
      });

      test('a remote whose only row is a local-ahead to-track row is not named as getting nothing', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{'upstream': PushUntracked.localAhead});
        model.toggle(side);
        await pumpEventQueue();
        expect(model.tracks.map((track) => track.remote), <String>['upstream']);
        expect(model.request.command, 'jj git push --remote origin --remote upstream --bookmark main --bookmark side');
        expect(model.emptyRemotes, isEmpty);
      });

      test('a remote whose only row is an equal to-track row gets nothing and is named', () async {
        final (PushSheetModel model, _) = await sheet(<String, PushUntracked?>{'upstream': PushUntracked.equal});
        model.toggle(side);
        await pumpEventQueue();
        expect(model.tracks.map((track) => track.remote), <String>['upstream']);
        expect(model.emptyRemotes, <String>['upstream']);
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
/// and refused when named: tracked nowhere is fine, here it is tracked elsewhere) and the tag `v1`.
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
      pushRef('v1', kind: PushRefKind.tag, action: 'add to dddddddddddd', actionKind: PushActionKind.add),
      if (upstream)
        pushRef(
          'feature',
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
        action: 'add to eeeeeeeeeeee',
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
          action: 'add to ffffffffffff',
          actionKind: PushActionKind.add,
          path: request.allowEmptyDescription ? PushPath.push : PushPath.abort,
          rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription], workingCopy: true),
        ),
      for (final String name in request.bookmarks) pushRef(name),
      for (final String name in request.tags) pushRef(name, kind: PushRefKind.tag),
    ],
  };
}

/// The sheet over a fake port answering [_plans], with @ as its change row.
Future<(PushSheetModel, FakeRemoteSync, List<GitPushResult>)> _sheet({
  ValueChanged<FakeRemoteSync>? configure,
}) async {
  final sync = FakeRemoteSync()..pushAnswer = _plans;
  configure?.call(sync);
  final pushed = <GitPushResult>[];
  final model = PushSheetModel(
    sync: sync,
    change: (shown: const ZsChangeId('@'), rev: '@'),
    onPushed: pushed.add,
    // The project's fetch, as `SyncModel.fetch` runs it.
    fetch: ({remotes}) => sync.fetch(remotes: remotes).result,
  );
  addTearDown(model.dispose);
  await model.load();
  await pumpEventQueue();
  return (model, sync, pushed);
}
