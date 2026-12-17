// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show AsyncValueGetter, ValueGetter;
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/clock.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_drag.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart' show GraphRevealAlignment, GraphTransition;
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../../helpers/fake_undo_timeline.dart' show testOperation;
import '../../helpers/immutable_refusal.dart';
import '../../helpers/recorded_fixture_layout.dart';
import '../../helpers/scripted_graph_source.dart';
import 'graph_harness.dart';

const _dragged = GraphChangeDrag(key: 'b', id: ZsChangeId('b', prefix: 1));

/// Story 10.5's view model on fake ports: the I/O matrix and the epic's witnesses.
void main() {
  late ScriptedGraphSource source;
  setUp(() => source = ScriptedGraphSource());

  final noon = DateTime.utc(2026, 10, 30, 12);

  /// A model on [source] at fake time (noon UTC plus the elapsed time unless [clock] says otherwise), settled.
  GraphViewModel start(FakeAsync async, {Clock? clock, GraphActions? actions}) {
    final model = GraphViewModel()..init(source, clock: clock ?? () => noon.add(async.elapsed), actions: actions);
    async.flushMicrotasks();
    return model;
  }

  void heads(FakeAsync async) {
    source.emit(const OpHeadsChangedEvent(0, <String>[]));
    async.flushMicrotasks();
  }

  test('first load: the pass-throughs come from logDefaults and zanshin_core, @ is centred without animation', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      expect(source.requests, hasLength(1));
      final GraphRequest request = source.requests.single;
      expect(request.revset, 'L');
      expect(request.prioritize, 'P');
      expect(request.shortPrefixes, 'S');
      expect(request.anchors, <String>['trunk()', 'present(@)']);
      expect(request.anchors, defaultGraphAnchors);
      expect(request.mode, GraphMode.free);
      expect(request.utcOffsetMin, 0);
      expect(model.revset, 'L');
      expect(model.layout, isNotNull);
      expect(model.loading, isFalse);
      expect(model.reveal?.key, 'a');
      expect(model.reveal?.animate, isFalse);
      expect(model.shown, 3);
      model.dispose();
    });
  });

  test('loading until the first layout lands', () {
    fakeAsync((async) {
      source.hold = true;
      final GraphViewModel model = start(async);
      expect(model.loading, isTrue);
      source.held.single.complete(GraphLoad(keysLayout(<String>['a'], at: 'a')));
      async.flushMicrotasks();
      expect(model.loading, isFalse);
      model.dispose();
    });
  });

  test('burst: three events during a load cause exactly one more request; the in-flight result is dropped', () {
    fakeAsync((async) {
      source.hold = true;
      final GraphViewModel model = start(async);
      for (var i = 0; i < 3; i++) {
        heads(async);
      }
      expect(source.requests, hasLength(1));
      final RecordedGraphLayout stale = keysLayout(<String>['old'], at: 'old');
      source.held.first.complete(GraphLoad(stale));
      async.flushMicrotasks();
      expect(model.layout, isNull, reason: 'superseded');
      final Matcher twoRequests = hasLength(2);
      expect(source.requests, twoRequests);
      final RecordedGraphLayout fresh = keysLayout(<String>['new'], at: 'new');
      source.held[1].complete(GraphLoad(fresh));
      async.flushMicrotasks();
      expect(model.layout, same(fresh));
      expect(model.reveal?.key, 'new', reason: 'the re-centre of the first layout survived the dropped result');
      expect(source.requests, twoRequests);
      model.dispose();
    });
  });

  test("the view's own snapshot converges: one event during the first layout call gives two requests, then quiet", () {
    fakeAsync((async) {
      var calls = 0;
      source.onLayout = (_) {
        if (calls++ == 0) {
          source.emit(const OpHeadsChangedEvent(0, <String>[]));
        }
      };
      final GraphViewModel model = start(async);
      async.elapse(const Duration(seconds: 5));
      expect(source.requests, hasLength(2));
      expect(model.layout, isNotNull);
      model.dispose();
    });
  });

  test('a revset error keeps the layout and sets revsetError, no retry state; the next success clears it', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      final GraphLayout? before = model.layout;
      source.respond = (_) => throw const ZanshinFfiException('jj.revset_parse_error', 'bad');
      model.setRevset('bad(');
      async.flushMicrotasks();
      expect(model.layout, same(before));
      expect(model.revsetError?.code, 'jj.revset_parse_error');
      expect(model.error, isNull);
      source.respond = (_) => keysLayout(<String>['a'], at: 'a');
      model.setRevset('all()');
      async.flushMicrotasks();
      expect(model.revsetError, isNull);
      expect(model.layout, isNot(same(before)));
      model.dispose();
    });
  });

  test('a revset resolution error is a revset error too, and without a search also the error', () {
    fakeAsync((async) {
      source.respond = (_) => throw const ZanshinFfiException('jj.revset_resolution_error', 'x');
      final GraphViewModel model = start(async);
      expect(model.revsetError?.code, 'jj.revset_resolution_error');
      expect(model.error, same(model.revsetError));
      expect((model.layout, model.failedSearch), (null, null));
      model.dispose();
    });
  });

  test("without a layout a search's revset error is the error too; failedSearch is its text until the next result", () {
    fakeAsync((async) {
      source.respond = (_) => throw const ZanshinFfiException('jj.revset_resolution_error', 'x');
      final model = GraphViewModel()..init(source, revset: 'gone');
      async.flushMicrotasks();
      expect(model.error?.code, 'jj.revset_resolution_error');
      expect(model.error, same(model.revsetError));
      expect((model.failedSearch, model.actionsEnabled), ('gone', false));

      source.hold = true;
      model.setRevset('all()');
      async.flushMicrotasks();
      expect(model.failedSearch, 'gone', reason: 'the failure that stands, not the request in flight');
      source.held.removeLast().completeError(const ZanshinFfiException('jj.io_error'));
      async.flushMicrotasks();
      expect((model.error?.code, model.failedSearch), ('jj.io_error', null));

      source.hold = false;
      model.setRevset('gone');
      async.flushMicrotasks();
      expect(model.failedSearch, 'gone');
      source.respond = (_) => keysLayout(<String>['a'], at: 'a');
      model.setRevset('all()');
      async.flushMicrotasks();
      expect((model.error, model.failedSearch, model.actionsEnabled), (null, null, true));

      source.respond = (_) => throw const ZanshinFfiException('jj.revset_resolution_error', 'x');
      model.setRevset('gone');
      async.flushMicrotasks();
      expect(model.revsetError, isNotNull);
      expect((model.error, model.failedSearch), (null, null), reason: 'a layout shows');
      model.dispose();
    });
  });

  for (final layout in <bool>[false, true]) {
    test("an error that names revsets.log-graph-prioritize is never the search's, ${layout ? 'with' : 'without'} a "
        'layout', () {
      fakeAsync((async) {
        GraphLayout broken(GraphRequest _) => throw const ZanshinFfiException.withReport(
          'jj.revset_parse_error',
          'bad',
          precondition: null,
          warnings: <ZanshinWarning>[],
          configFault: ConfigFault(setting: 'revsets.log-graph-prioritize'),
        );
        if (!layout) {
          source.respond = broken;
        }
        final model = GraphViewModel()..init(source, revset: 'all()');
        async.flushMicrotasks();
        if (layout) {
          source.respond = broken;
          heads(async);
        }
        expect(model.layout != null, layout);
        expect((model.error?.code, model.failedSearch, model.revsetError), ('jj.revset_parse_error', null, null));
        model.dispose();
      });
    });
  }

  test('an empty layout is the empty state, not an error', () {
    fakeAsync((async) {
      source.respond = (_) => keysLayout(const <String>[]);
      final GraphViewModel model = start(async);
      expect(model.empty, isTrue);
      expect(model.shown, 0);
      expect(model.error, isNull);
      expect(model.reveal, isNull, reason: 'no @ to centre');
      model.dispose();
    });
  });

  test('another error keeps the layout and sets error; retry requests once', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      final GraphLayout? before = model.layout;
      source.respond = (_) => throw const ZanshinFfiException('jj.io_error');
      heads(async);
      expect(model.error?.code, 'jj.io_error');
      expect(model.layout, same(before));
      expect(model.empty, isFalse);
      source.respond = (_) => keysLayout(<String>['a'], at: 'a');
      final int count = source.requests.length;
      model.retry();
      async.flushMicrotasks();
      expect(source.requests, hasLength(count + 1));
      expect(model.error, isNull);
      model.dispose();
    });
  });

  test('a failed logDefaults is an error, and retry reads them again', () {
    fakeAsync((async) {
      final LogDefaults realDefaults = source.defaults;
      var fail = true;
      final failing = _FailingDefaults(source, () => fail);
      final model = GraphViewModel()..init(failing, clock: () => noon);
      async.flushMicrotasks();
      expect(model.error?.code, 'jj.io_error');
      expect(source.requests, isEmpty);
      fail = false;
      model.retry();
      async.flushMicrotasks();
      expect(model.error, isNull);
      expect(source.requests.single.revset, realDefaults.log);
      model.dispose();
    });
  });

  group('a closed handle ends each read quietly', () {
    test('a layout: no error, not loading, the layout kept', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        final GraphLayout? before = model.layout;
        source.respond = (_) => throw RepoHandleClosedError();
        heads(async);
        expect(model.error, isNull);
        expect(model.loading, isFalse);
        expect(model.layout, same(before));
        model.dispose();
      });
    });

    test('updateStale: not updating, no error, no reload', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        final int requests = source.requests.length;
        source.update = () async => throw RepoHandleClosedError();
        unawaited(model.updateStale());
        async.flushMicrotasks();
        expect(model.staleUpdating, isFalse);
        expect(model.staleUpdateError, isNull);
        expect(source.requests, hasLength(requests));
        model.dispose();
      });
    });

    test("a gap's show answers false", () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        source.showFailure = RepoHandleClosedError();
        bool? shown;
        unawaited(model.showGap(const GraphGapTarget(child: 'a', commitId: 'a')).then((r) => shown = r));
        async.flushMicrotasks();
        expect(shown, isFalse);
        model.dispose();
      });
    });

    test('the head check keeps the undo', () {
      fakeAsync((async) {
        final actions = _Actions();
        final GraphViewModel model = start(async, actions: actions);
        unawaited(model.run(const GraphEdit('b')));
        async.flushMicrotasks();
        final GraphOutcome? undoable = model.undoable;
        expect(undoable, isNotNull);
        actions.headFailure = RepoHandleClosedError();
        heads(async);
        expect(model.undoable, same(undoable));
        model.dispose();
      });
    });
  });

  group('stale', () {
    test('stale at open: no layout, the sibling cause with jj op integrate; a heartbeat reloads, success clears', () {
      fakeAsync((async) {
        source.respond = (_) => throw staleError('sibling_operation');
        final GraphViewModel model = start(async);
        expect(model.layout, isNull);
        expect(model.stale?.cause, GraphStaleCause.siblingOperation);
        expect(model.stale?.command, 'jj op integrate aaaaaaaaaaaa');
        expect(
          model.stale?.message,
          "The repo was loaded at operation bbbbbbbbbbbb, which seems to be a sibling of the working copy's "
          'operation aaaaaaaaaaaa',
        );
        expect(model.error, isNull, reason: 'no retry state');
        source
          ..respond = ((_) => keysLayout(<String>['a'], at: 'a'))
          ..emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
        async.flushMicrotasks();
        expect(source.requests, hasLength(2));
        expect(model.stale, isNull);
        expect(model.layout, isNotNull);
        model.dispose();
      });
    });

    test('a heartbeat outside the stale state requests nothing', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        source.emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
        async.flushMicrotasks();
        expect(source.requests, hasLength(1));
        model.dispose();
      });
    });

    test('a stale working copy after a layout keeps it', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        final GraphLayout? before = model.layout;
        source.respond = (_) => throw staleError('stale');
        heads(async);
        expect(model.layout, same(before));
        expect(model.stale?.command, 'jj workspace update-stale');
        expect(model.stale?.message, 'The working copy is stale (not updated since operation aaaaaaaaaaaa).');
        model.dispose();
      });
    });

    test('the refusal reads as the cause, Rust message and the hint command', () {
      expect(
        GraphStale.fromError(
          const ZanshinFfiException.withReport(
            'jj.stale_working_copy',
            'operation_not_found\nw\nr\nmessage from Rust',
            precondition: null,
            warnings: <ZanshinWarning>[],
            hints: <String>['Run `some command` to recover.\nSee `elsewhere`.', 'Run `second`.'],
          ),
        ),
        const GraphStale(
          cause: GraphStaleCause.operationNotFound,
          message: 'message from Rust',
          command: 'some command',
        ),
      );
      expect(GraphStale.fromError(staleError('sibling_operation')).cause, GraphStaleCause.siblingOperation);
      // An older or hand-built error: no fourth line, no hint.
      expect(
        GraphStale.fromError(const ZanshinFfiException('jj.stale_working_copy', 'stale\nabc\ndef')),
        const GraphStale(cause: GraphStaleCause.stale, message: null, command: ''),
      );
      expect(
        GraphStale.fromError(const ZanshinFfiException('jj.stale_working_copy')),
        const GraphStale(cause: GraphStaleCause.stale, message: null, command: ''),
      );
    });

    test('updateStale: busy, then the recovery and one reload; a failure keeps it stale, logged, no reload', () {
      fakeAsync((async) {
        source.respond = (_) => throw staleError('stale');
        final GraphViewModel model = start(async);
        final gate = Completer<StaleRecovery>();
        source.update = () => gate.future;
        unawaited(model.updateStale());
        async.flushMicrotasks();
        expect(model.staleUpdating, isTrue);
        source.respond = (_) => keysLayout(<String>['a'], at: 'a');
        gate.complete(
          const StaleRecovery(
            outcome: StaleRecoveryOutcome.updated,
            commitId: 'c',
            checkout: null,
            gitHeadResetOpId: null,
            snapshotStats: SnapshotStats(untracked: <UntrackedPath>[], invalidUtf8Paths: <String>[]),
            opId: 'o',
          ),
        );
        async.flushMicrotasks();
        expect(model.staleUpdating, isFalse);
        expect(model.lastStaleRecovery?.commitId, 'c');
        expect(source.requests, hasLength(2));
        expect(model.stale, isNull);

        source.respond = (_) => throw staleError('stale');
        heads(async);
        source.update = () async => throw const ZanshinFfiException('jj.io_error');
        unawaited(model.updateStale());
        async.flushMicrotasks();
        expect(model.staleUpdateError?.code, 'jj.io_error');
        expect(model.stale, isNotNull);
        expect(source.requests, hasLength(3), reason: 'no reload after a failed update');
        model.dispose();
      });
    });
  });

  group('scroll precedence', () {
    test(
      'a revset switch with a reveal lands the reveal, not @; an absent key still names it (the anchor falls back)',
      () {
        fakeAsync((async) {
          final GraphViewModel model = start(async);
          source.respond = (_) => keysLayout(<String>['a', 'k'], at: 'a');
          model.setRevset('all()', reveal: 'k');
          async.flushMicrotasks();
          final GraphRequest request = source.requests.last;
          expect(request.revset, 'all()');
          expect(request.keepOpenKeys, <String>{'k'});
          final String? revealedAfterSwitch = model.reveal?.key;
          expect(revealedAfterSwitch, 'k');

          model.setRevset('L', reveal: 'gone');
          async.flushMicrotasks();
          expect(model.reveal?.key, 'gone');
          model.dispose();
        });
      },
    );

    test('a revset switch re-centres on @; an event-driven reload after it does not, even when @ moved', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async)..setRevset('all()');
        async.flushMicrotasks();
        expect(model.reveal?.key, 'a');
        source.respond = (_) => keysLayout(<String>['b', 'a'], at: 'b');
        heads(async);
        expect(model.reveal, isNull, reason: 'jj edit moved @: the anchor holds');
        model.dispose();
      });
    });

    test('a mode switch re-centres on @; with @ absent it keeps the anchor', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async)..setMode(GraphMode.compact);
        async.flushMicrotasks();
        final GraphRequest compactRequest = source.requests.last;
        expect(compactRequest.mode, GraphMode.compact);
        expect(model.reveal?.key, 'a');
        source.respond = (_) => keysLayout(<String>['x', 'y']);
        model.setMode(GraphMode.free);
        async.flushMicrotasks();
        expect(source.requests.last.mode, GraphMode.free);
        expect(model.reveal, isNull);
        final int count = source.requests.length;
        model.setMode(GraphMode.free);
        async.flushMicrotasks();
        expect(source.requests, hasLength(count), reason: 'no switch, no request');
        model.dispose();
      });
    });

    test('a stacks switch issues one request and keeps the anchor; no switch, no request', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        expect(source.requests.single.stacks, isFalse);
        expect(model.stacks, isFalse);
        model.setStacks(true);
        async.flushMicrotasks();
        final Matcher twoRequests = hasLength(2);
        expect(source.requests, twoRequests);
        expect(source.requests.last.stacks, isTrue);
        expect(model.stacks, isTrue);
        expect(model.reveal, isNull, reason: 'no re-centre on @');
        model.setStacks(true);
        async.flushMicrotasks();
        expect(source.requests, twoRequests);
        model.dispose();
      });
    });

    test('init sends the given mode and stacks with the first request', () {
      fakeAsync((async) {
        final model = GraphViewModel()..init(source, clock: () => noon, mode: GraphMode.compact, stacks: true);
        async.flushMicrotasks();
        final GraphRequest request = source.requests.single;
        expect(request.mode, GraphMode.compact);
        expect(request.stacks, isTrue);
        expect(model.mode, GraphMode.compact);
        expect(model.reveal?.key, 'a', reason: 'the first layout still re-centres on @');
        model.dispose();
      });
    });

    test('a pending reveal survives a superseded request and is consumed once', () {
      fakeAsync((async) {
        source.hold = true;
        final GraphViewModel model = start(async)..setRevset('all()', reveal: 'k');
        source.held.first.complete(GraphLoad(keysLayout(<String>['a', 'k'], at: 'a')));
        async.flushMicrotasks();
        expect(model.layout, isNull);
        source.held[1].complete(GraphLoad(keysLayout(<String>['a', 'k'], at: 'a')));
        async.flushMicrotasks();
        expect(model.reveal?.key, 'k');
        source.hold = false;
        heads(async);
        expect(model.reveal, isNull);
        model.dispose();
      });
    });

    test('scroll targets apply at once without a pending request and leave the selection alone', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async)..scrollToSelection();
        final String? firstReveal = model.reveal?.key;
        expect(firstReveal, 'a', reason: 'nothing without a selection: the first reveal stays');
        model
          ..select('c')
          ..scrollToWorkingCopy();
        final String? onWorkingCopy = model.reveal?.key;
        expect(onWorkingCopy, 'a');
        expect(model.reveal?.animate, isTrue);
        model.scrollToSelection();
        final String? onSelection = model.reveal?.key;
        expect(onSelection, 'c');
        expect(model.selected, 'c');
        model.revealKey('b');
        expect(model.reveal?.key, 'b');
        expect(source.requests, hasLength(1));
        model.dispose();
      });
    });

    test('a scroll target during a request lands with its layout', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        source.hold = true;
        heads(async);
        model.scrollToWorkingCopy();
        source.held.single.complete(GraphLoad(keysLayout(<String>['b', 'a'], at: 'b')));
        async.flushMicrotasks();
        expect(model.reveal?.key, 'b');
        expect(model.reveal?.animate, isFalse);
        model.dispose();
      });
    });
  });

  test('the selection survives a reload that keeps its key and clears when a layout lacks it', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async)..select('b');
      heads(async);
      expect(model.selected, 'b');
      expect(source.requests.last.keepOpenKeys, <String>{'b'});
      source.respond = (_) => keysLayout(<String>['a', 'c'], at: 'a');
      heads(async);
      expect(model.selected, isNull);
      model.dispose();
    });
  });

  test('a WatchErrorEvent sets degraded', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      source.emit(const WatchErrorEvent(0, 'x'));
      expect(model.degraded, 'x');
      model.dispose();
    });
  });

  group('a failed watcher clears once it delivers again or a Reload lands', () {
    for (final (String name, RepoEvent event) in <(String, RepoEvent)>[
      ('an op-heads event', const OpHeadsChangedEvent(0, <String>[])),
      ('a heartbeat', const WorkingCopyHeartbeatEvent(0, <String>[])),
    ]) {
      test('$name clears degraded', () {
        fakeAsync((async) {
          final GraphViewModel model = start(async);
          source
            ..emit(const WatchErrorEvent(0, 'x'))
            ..emit(event);
          async.flushMicrotasks();
          expect(model.degraded, isNull);
          model.dispose();
        });
      });
    }

    test('a heartbeat while degraded requests a layout; a heartbeat after it requests none', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        final int before = source.requests.length;
        source
          ..emit(const WatchErrorEvent(0, 'x'))
          ..emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
        async.flushMicrotasks();
        expect(source.requests, hasLength(before + 1), reason: 'the layout reads what the watcher missed');
        source.emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
        async.flushMicrotasks();
        expect(source.requests, hasLength(before + 1));
        model.dispose();
      });
    });

    test('a progress event keeps degraded', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        source
          ..emit(const WatchErrorEvent(0, 'x'))
          ..emit(const ProgressEvent(0, 'fetch', .5, 'm'));
        async.flushMicrotasks();
        expect(model.degraded, 'x');
        model.dispose();
      });
    });

    test('a Reload that lands clears degraded; a plain layout landing does not', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        source.emit(const WatchErrorEvent(0, 'x'));
        model.setMode(GraphMode.compact);
        async.flushMicrotasks();
        expect(model.degraded, 'x', reason: 'a layout that is no Reload');
        unawaited(model.reloaded());
        async.flushMicrotasks();
        expect(model.degraded, isNull);
        model.dispose();
      });
    });

    for (final (String name, Object failure, bool isError) in <(String, Object, bool)>[
      ('an error', const ZanshinFfiException('jj.io_error'), true),
      ("a search's revset error", const ZanshinFfiException('jj.revset_parse_error', 'bad'), false),
      ('a stale working copy', staleError('working_copy_stale'), false),
    ]) {
      test('a Reload that fails with $name keeps degraded', () {
        fakeAsync((async) {
          final GraphViewModel model = start(async)..setRevset('all()');
          async.flushMicrotasks();
          source
            ..emit(const WatchErrorEvent(0, 'x'))
            ..respond = (_) => throw failure;
          unawaited(model.reloaded());
          async.flushMicrotasks();
          expect(model.error != null, isError);
          expect(model.degraded, 'x');
          model.dispose();
        });
      });
    }
  });

  group('a layout landing during a drag waits for its end', () {
    test('a load completing while the drag holds is not applied; after the cancel one lands', () {
      fakeAsync((async) {
        TestWidgetsFlutterBinding.ensureInitialized();
        final GraphViewModel model = start(async);
        final GraphLayout? before = model.layout;
        source.hold = true;
        heads(async);
        expect(model.drag.start(_dragged, Offset.zero), isTrue);
        source.held.single.complete(GraphLoad(keysLayout(<String>['x', 'a', 'b', 'c'], at: 'a')));
        async.flushMicrotasks();
        expect(model.layout, same(before), reason: 'held while the drag runs');
        expect(source.requests, hasLength(2));
        model.drag.cancel();
        async.flushMicrotasks();
        expect(source.requests, hasLength(3), reason: 'one reload after the drag');
        final RecordedGraphLayout after = keysLayout(<String>['y', 'a', 'b', 'c'], at: 'a');
        source.held.last.complete(GraphLoad(after));
        async.flushMicrotasks();
        expect(model.layout, same(after));
        expect(source.requests, hasLength(3));
        model.dispose();
      });
    });

    test('a failure completing while the drag holds is held too; reloaded() settles after the held reload', () {
      fakeAsync((async) {
        TestWidgetsFlutterBinding.ensureInitialized();
        final GraphViewModel model = start(async);
        source.hold = true;
        var settled = false;
        unawaited(model.reloaded().then((_) => settled = true));
        async.flushMicrotasks();
        model.drag.start(_dragged, Offset.zero);
        source.held.single.completeError(const ZanshinFfiException('jj.io_error'));
        async.flushMicrotasks();
        expect(model.error, isNull, reason: 'held while the drag runs');
        expect(settled, isFalse);
        model.drag.cancel();
        async.flushMicrotasks();
        expect(source.requests, hasLength(3));
        expect(settled, isFalse);
        source.held.last.complete(GraphLoad(keysLayout(<String>['a', 'b'], at: 'a')));
        async.flushMicrotasks();
        expect(settled, isTrue);
        model.dispose();
      });
    });
  });

  test('Story 10.21: every request re-reads logDefaults; setRevset(null) sends the effective revsets.log', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async)..setRevset('all()');
      async.flushMicrotasks();
      source.defaults = const LogDefaults(
        log: 'L2',
        logGraphPrioritize: 'P',
        shortPrefixes: 'S',
        syntheticElided: false,
      );
      model.setRevset(null);
      async.flushMicrotasks();
      expect(source.defaultsReads, 3);
      expect(source.requests.map((r) => r.revset), <String>['L', 'all()', 'L2']);
      model.dispose();
    });
  });

  test(
    'Story 10.21: once read, a failed re-read of logDefaults keeps the cached defaults and the request goes out',
    () {
      fakeAsync((async) {
        var fail = false;
        final failing = _FailingDefaults(source, () => fail);
        final model = GraphViewModel()..init(failing, clock: () => noon);
        async.flushMicrotasks();
        fail = true;
        model.setRevset('all()');
        async.flushMicrotasks();
        expect(model.error, isNull);
        expect(source.requests.map((r) => r.revset), <String>['L', 'all()']);
        expect(source.requests.last.prioritize, 'P');
        model.dispose();
      });
    },
  );

  test('Story 10.21: goToHidden lands on the commit-id key when all() keys the change by its commit id', () {
    fakeAsync((async) {
      source.respond = (request) => keysLayout(<String>['a', 'b', if (request.revset == 'all()') 'cid'], at: 'a');
      final GraphViewModel model = start(async)..goToHidden('h', otherKey: 'cid');
      async.flushMicrotasks();
      expect(model.selected, 'cid');
      expect(model.reveal?.key, 'cid');
      expect(model.pulse.value?.key, 'cid');
      model.dispose();
    });
  });

  test('goToHidden keeps the stack open that holds the target under its other key', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async)..goToHidden('cid', otherKey: 'h');
      async.flushMicrotasks();
      expect(source.requests.last.keepOpenKeys, <String>{'cid', 'h'});
      model.dispose();
    });
  });

  test('Story 10.21: goToHidden asks for all() once and selects, reveals and pulses the key when it lands', () {
    fakeAsync((async) {
      source.respond = (request) => keysLayout(<String>[
        'a',
        'b',
        if (request.revset == 'all()') 'h',
      ], at: 'a');
      final GraphViewModel model = start(async)..goToHidden('h');
      async.flushMicrotasks();
      expect(source.requests, hasLength(2));
      final GraphRequest request = source.requests.last;
      expect(request.revset, 'all()');
      expect(request.keepOpenKeys, contains('h'));
      expect(model.selected, 'h');
      expect(model.reveal?.key, 'h');
      expect(model.pulse.value?.key, 'h');
      heads(async);
      expect(model.reveal, isNull, reason: 'no later re-centre on @');
      model.dispose();
    });
  });

  test('configChanged re-reads logDefaults: one request, no reveal, the log revset follows; an explicit one stays', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      source.defaults = const LogDefaults(
        log: 'L2',
        logGraphPrioritize: 'P2',
        shortPrefixes: 'S2',
        syntheticElided: false,
      );
      model.configChanged();
      async.flushMicrotasks();
      expect(source.defaultsReads, 2);
      expect(source.requests, hasLength(2));
      final GraphRequest afterConfig = source.requests.last;
      expect(afterConfig.revset, 'L2');
      expect(afterConfig.prioritize, 'P2');
      expect(model.reveal, isNull);

      model.setRevset('all()');
      async.flushMicrotasks();
      source.defaults = const LogDefaults(
        log: 'L3',
        logGraphPrioritize: 'P',
        shortPrefixes: 'S',
        syntheticElided: false,
      );
      model.configChanged();
      async.flushMicrotasks();
      expect(source.requests.last.revset, 'all()');
      model.dispose();
    });
  });

  test('an explicit revset equal to the old revsets.log stays when the log changes; only the default follows', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      final String old = source.defaults.log;
      model.setRevset(old);
      async.flushMicrotasks();
      source.defaults = const LogDefaults(
        log: 'L2',
        logGraphPrioritize: 'P',
        shortPrefixes: 'S',
        syntheticElided: false,
      );
      model.configChanged();
      async.flushMicrotasks();
      final GraphRequest afterLogChange = source.requests.last;
      expect(afterLogChange.revset, old);
      model.setRevset(null);
      async.flushMicrotasks();
      expect(source.requests.last.revset, 'L2');
      model.dispose();
    });
  });

  test('now: fresh on each layout and on refreshNow, ticked at each minute boundary, midnight on time', () {
    final start0 = DateTime(2026, 10, 30, 23, 59, 30);
    fakeAsync((async) {
      final GraphViewModel model = start(async, clock: () => start0.add(async.elapsed));
      final int atStart = model.now.value;
      expect(atStart, start0.millisecondsSinceEpoch);
      async.elapse(const Duration(seconds: 29));
      final int beforeMidnight = model.now.value;
      expect(beforeMidnight, start0.millisecondsSinceEpoch);
      async.elapse(const Duration(seconds: 1));
      final int atMidnight = model.now.value;
      expect(atMidnight, DateTime(2026, 10, 31).millisecondsSinceEpoch);
      async.elapse(const Duration(seconds: 10));
      model.refreshNow();
      final int afterRefresh = model.now.value;
      expect(afterRefresh, DateTime(2026, 10, 31, 0, 0, 10).millisecondsSinceEpoch);
      async.elapse(const Duration(seconds: 5));
      heads(async);
      final int afterLayout = model.now.value;
      expect(afterLayout, DateTime(2026, 10, 31, 0, 0, 15).millisecondsSinceEpoch);
      async.elapse(const Duration(seconds: 45));
      expect(model.now.value, DateTime(2026, 10, 31, 0, 1).millisecondsSinceEpoch);
      model.dispose();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('the request carries the local UTC offset at issue time', () {
    fakeAsync((async) {
      final local = DateTime(2026, 10, 30, 12);
      final GraphViewModel model = start(async, clock: () => local);
      expect(source.requests.single.utcOffsetMin, local.timeZoneOffset.inMinutes);
      model.dispose();
    });
  });

  group('Story 10.9: the action runner', () {
    late _Actions actions;
    setUp(() => actions = _Actions());

    /// Runs [action] on [model] and settles; the result.
    GraphActionResult? run(FakeAsync async, GraphViewModel model, GraphAction action) {
      GraphActionResult? result;
      unawaited(model.run(action).then((r) => result = r));
      async.flushMicrotasks();
      return result;
    }

    test('edit: one port call, then exactly one layout request; no selection change, no anchor, no reveal', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        final anchors = <String?>[];
        model.addListener(() => anchors.add(model.anchorHint));
        final GraphActionResult? result = run(async, model, const GraphEdit('b'));
        expect(result, isA<GraphActionDone>());
        expect(actions.ran.single, isA<GraphEdit>().having((a) => a.id, 'id', 'b'));
        expect(source.requests, hasLength(2));
        expect(model.selected, isNull);
        expect(anchors, everyElement(isNull));
        expect(model.reveal, isNull);
        model.dispose();
      });
    });

    test(
      'new on the selected parent: anchored on it during the reload, the new change selected and revealed covered',
      () {
        fakeAsync((async) {
          final GraphViewModel model = start(async, actions: actions)..select('b');
          actions.born = <String>['n'];
          source.hold = true;
          run(async, model, const GraphNew(parents: <String>['b']));
          expect(model.anchorHint, 'b', reason: 'held while the reload runs');
          expect(model.selected, 'n');
          expect(source.requests.last.keepOpenKeys, contains('n'));
          source.held.single.complete(GraphLoad(keysLayout(<String>['n', 'a', 'b', 'c'], at: 'n')));
          async.flushMicrotasks();
          expect(model.anchorHint, isNull);
          expect(model.selected, 'n');
          expect(model.reveal?.key, 'n');
          expect(model.reveal?.alignment, GraphRevealAlignment.covered);
          final GraphOutcome? outcome = model.outcome.value;
          expect(outcome?.born, <String>['n']);
          expect(outcome?.anchor, 'b');
          model.dispose();
        });
      },
    );

    test('new on a ref name: its target change is pending, the anchor and what the selection follows', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.born = <String>['n'];
        source.hold = true;
        run(async, model, const GraphNew(revsets: <String>['main'], revsetTarget: 'b'));
        expect(model.anchorHint, 'b');
        expect(model.selected, 'n');
        source.held.single.complete(GraphLoad(keysLayout(<String>['n', 'a', 'b', 'c'], at: 'n')));
        async.flushMicrotasks();
        expect(model.outcome.value?.anchor, 'b');
        model.dispose();
      });
    });

    test('new on a parent that is not selected: the selection stays, the new change is revealed covered', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['n', 'a', 'b', 'c'], at: 'a');
        final GraphViewModel model = start(async, actions: actions)..select('c');
        actions.born = <String>['n'];
        run(async, model, const GraphNew(parents: <String>['b']));
        expect(model.selected, 'c');
        expect(model.reveal?.key, 'n');
        expect(model.reveal?.alignment, GraphRevealAlignment.covered);
        model.dispose();
      });
    });

    test("abandon: the selection clears, the reload is anchored on the change's first shown parent", () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        source.hold = true;
        run(async, model, const GraphAbandon(<String>['b']));
        expect(model.selected, isNull);
        expect(model.anchorHint, 'c');
        model.dispose();
      });
    });

    test('abandon of another change keeps the selection; abandon of the selected key clears it', () {
      fakeAsync((async) {
        final RecordedGraphLayout shapes = recordedFixtureLayout('real-shapes');
        source.respond = (_) => shapes;
        // A hidden or divergent node's key is its commit id, not its change id.
        final String selected = shapes.keyOf(2);
        expect(selected, shapes.commitIdOf(2));
        expect(selected, isNot(shapes.changeIdOf(2)));
        final GraphViewModel model = start(async, actions: actions)..select(selected);
        run(async, model, GraphAbandon(<String>[shapes.keyOf(5)]));
        expect(model.selected, selected);
        run(async, model, GraphAbandon(<String>[selected]));
        expect(model.selected, isNull);
        model.dispose();
      });
    });

    test('squash -r: the vanished source hands the selection to its parent, the destination is anchor and flash', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.abandoned = <String>['b'];
        run(async, model, const GraphSquash(revision: 'b'));
        expect(model.selected, 'c');
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'c');
        expect(outcome?.flash, <String>['c']);
        model.dispose();
      });
    });

    test('squash -r whose parent is hidden: no card is the destination, nothing flashes, the selection stays', () {
      fakeAsync((async) {
        // c is reached from b over an indirect edge: b's parent is hidden, so c is not where jj squashes into.
        source.respond = (_) => handLayout(
          <(String, int, int)>[('a', 2, 0), ('b', 1, 0), ('c', 0, 0)],
          edges: <(int, int)>[(0, 1), (1, 2)],
          indirect: const <int>{1},
          workingCopy: 0,
        );
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.abandoned = <String>['b'];
        run(async, model, const GraphSquash(revision: 'b'));
        expect(model.selected, 'b');
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.flash, isEmpty);
        expect(outcome?.anchor, isNull);
        model.dispose();
      });
    });

    test('squash -r of a merge: no card is the destination, nothing flashes, the selection stays', () {
      fakeAsync((async) {
        // jj squashes a merge into no single parent: its first shown parent is not the destination.
        source.respond = (_) => handLayout(
          <(String, int, int)>[('m', 2, 0), ('p', 1, 0), ('q', 0, 1)],
          edges: <(int, int)>[(0, 1), (0, 2)],
          workingCopy: 0,
          parentCounts: const <int>[2, 0, 0],
        );
        final GraphViewModel model = start(async, actions: actions)..select('m');
        actions.abandoned = <String>['m'];
        run(async, model, const GraphSquash(revision: 'm'));
        expect(model.selected, 'm');
        expect(model.outcome.value?.flash, isEmpty);
        model.dispose();
      });
    });

    test('squash --from --into: the selection moves to the destination when the source vanished', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.abandoned = <String>['b'];
        run(async, model, const GraphSquash(from: <String>['b'], into: 'a'));
        expect(model.selected, 'a');
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'a');
        expect(outcome?.flash, <String>['a']);

        // A kept source keeps the selection.
        actions.abandoned = const <String>[];
        run(async, model, const GraphSquash(from: <String>['c'], into: 'b', keepEmptied: true));
        expect(model.selected, 'a');
        model.dispose();
      });
    });

    test('squash with the defaults: @ into its first parent, which takes the selection, the anchor and the flash', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('a');
        actions.abandoned = <String>['a'];
        run(async, model, const GraphSquash());
        expect(model.selected, 'b');
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'b');
        expect(outcome?.flash, <String>['b']);
        model.dispose();
      });
    });

    test('squash --from without --into goes into @: @ is anchor and flash', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        run(async, model, const GraphSquash(from: <String>['b']));
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'a');
        expect(outcome?.flash, <String>['a']);
        model.dispose();
      });
    });

    test('absorb (Story 10.36): anchored on the first shown parent; the changes it went into flash; Undo offered', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.absorbedInto = <String>['c', 'd'];
        final GraphActionResult? result = run(async, model, const GraphAbsorb('b'));
        expect(result, isA<GraphActionDone>());
        expect(actions.ran.single.command, 'jj absorb --from b');
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'c');
        expect(outcome?.flash, <String>['c', 'd']);
        expect(model.selected, 'b', reason: 'the source kept its other hunks');
        expect(model.undoable, same(outcome));
        model.dispose();
      });
    });

    test('absorb that empties the source: jj abandons it and the selection clears, as after Abandon', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions
          ..absorbedInto = <String>['c']
          ..sourceAbandoned = true;
        run(async, model, const GraphAbsorb('b'));
        expect(model.selected, isNull);

        // Another change selected stays selected.
        model.select('a');
        run(async, model, const GraphAbsorb('b'));
        expect(model.selected, 'a');
        model.dispose();
      });
    });

    test('absorb with nothing absorbable writes no operation: no flash, no Undo, the selection stays', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions
          ..noOp = true
          ..sourceAbandoned = true;
        run(async, model, const GraphAbsorb('b'));
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.undoable, isFalse);
        expect(outcome?.flash, isEmpty);
        expect(model.undoable, isNull);
        expect(model.selected, 'b');
        model.dispose();
      });
    });

    test('new -A after the selected change selects the new change', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['a', 'n', 'b', 'c'], at: 'n');
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.born = <String>['n'];
        run(async, model, const GraphNew(insertAfter: <String>['b']));
        expect(model.selected, 'n');
        model.dispose();
      });
    });

    test('a closed handle discards the action and leaves the runner free', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        actions.crash = RepoHandleClosedError();
        expect(
          run(async, model, const GraphEdit('b')),
          isA<GraphActionDisabled>().having((r) => r.reason, 'reason', GraphDisabledReason.closed),
        );
        expect(model.actionsEnabled, isTrue);
        expect(model.pendingKeys, isEmpty);
        expect(model.anchorHint, isNull);
        expect(model.outcome.value, isNull, reason: 'no outcome, so no toast');
        model.dispose();
      });
    });

    test('a non-jj error from the port is rethrown and leaves the runner free', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        actions.crash = StateError('a programming error');
        Object? thrown;
        unawaited(model.run(const GraphEdit('b')).then<void>((_) {}, onError: (Object error) => thrown = error));
        async.flushMicrotasks();
        expect(thrown, isA<StateError>());
        expect(model.actionsEnabled, isTrue);
        expect(model.pendingKeys, isEmpty);
        expect(model.anchorHint, isNull);
        actions.crash = null;
        expect(run(async, model, const GraphEdit('b')), isA<GraphActionDone>());
        model.dispose();
      });
    });

    test('revert: anchored on the reverted change, the new change born and revealed covered, no selection change', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['a', 'n', 'b', 'c'], at: 'a');
        final GraphViewModel model = start(async, actions: actions);
        actions.born = <String>['n'];
        run(async, model, const GraphRevert('b'));
        expect(actions.ran.single.command, 'jj revert -r b -B @');
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'b');
        expect(outcome?.born, <String>['n']);
        expect(model.reveal?.key, 'n');
        expect(model.reveal?.alignment, GraphRevealAlignment.covered);
        expect(model.selected, isNull);
        model.dispose();
      });
    });

    test('revert with a selection (the inspector open) selects the born change (Story 10.8 I5)', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['a', 'n', 'b', 'c'], at: 'a');
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.born = <String>['n'];
        run(async, model, const GraphRevert('b'));
        expect(model.selected, 'n');
        model.dispose();
      });
    });

    test('commit on the selected @: anchored on it and flashing it, the new @ born, selected and revealed covered', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['n', 'a', 'b', 'c'], at: 'n');
        final GraphViewModel model = start(async, actions: actions)..select('a');
        actions.born = <String>['n'];
        run(async, model, const GraphCommit('a', message: <String>['Fix']));
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'a');
        expect(outcome?.flash, <String>['a']);
        expect(outcome?.born, <String>['n']);
        expect(model.selected, 'n');
        expect(model.reveal?.key, 'n');
        expect(model.reveal?.alignment, GraphRevealAlignment.covered);
        model.dispose();
      });
    });

    test('commit while another change is selected: the selection stays', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['n', 'a', 'b', 'c'], at: 'n');
        final GraphViewModel model = start(async, actions: actions)..select('c');
        actions.born = <String>['n'];
        run(async, model, const GraphCommit('a', message: <String>['Fix']));
        expect(model.selected, 'c');
        model.dispose();
      });
    });

    test('split: anchored on the change and flashing it, the rest born, the selection stays', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['a', 'r', 'b', 'c'], at: 'a');
        final GraphViewModel model = start(async, actions: actions)..select('b');
        actions.born = <String>['r'];
        run(async, model, const GraphSplit('b', message: <String>['Part'], paths: <String>['x.txt']));
        expect(actions.ran.single.pendingKeys, <String>{'b'});
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'b');
        expect(outcome?.flash, <String>['b']);
        expect(outcome?.born, <String>['r']);
        expect(model.selected, 'b');
        model.dispose();
      });
    });

    test('Story 10.53: discard: anchored on the change and flashing it, the selection stays', () {
      fakeAsync((async) {
        source.respond = (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a');
        final GraphViewModel model = start(async, actions: actions)..select('a');
        run(
          async,
          model,
          const GraphRestore(
            'b',
            what: GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'x.txt'),
            changesIn: 'b',
            paths: <String>['x.txt'],
          ),
        );
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.anchor, 'b');
        expect(outcome?.flash, <String>['b']);
        expect(model.selected, 'a');
        model.dispose();
      });
    });

    test('a refusal is published verbatim and reloads nothing; a stale refusal reloads into the stale state', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        final ZanshinFfiException refusal = immutableError(
          warnings: const <ZanshinWarning>[ZanshinWarning(code: 'jj.identity_missing', message: 'w')],
        );
        actions.refuse = refusal;
        final GraphActionResult? result = run(async, model, const GraphEdit('c'));
        final Matcher isRefusal = same(refusal);
        expect(result, isA<GraphActionRefused>().having((r) => r.error, 'error', isRefusal));
        final GraphOutcome? outcome = model.outcome.value;
        expect(outcome?.error, isRefusal);
        expect(outcome?.warnings, refusal.warnings);
        expect(source.requests, hasLength(1));
        expect(model.actionsEnabled, isTrue);
        expect(model.anchorHint, isNull);

        actions.refuse = staleError('stale');
        source.respond = (_) => throw staleError('stale');
        run(async, model, const GraphEdit('c'));
        expect(source.requests, hasLength(2));
        expect(model.stale, isNotNull);
        expect(model.actionsEnabled, isFalse);
        model.dispose();
      });
    });

    test("a success's warnings are on the outcome", () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        actions.warnings = const <ZanshinWarning>[
          ZanshinWarning(code: ZanshinWarningCode.identityMissing, message: 'm'),
        ];
        run(async, model, const GraphNew(parents: <String>['a']));
        expect(model.outcome.value?.warnings.single.code, 'jj.identity_missing');
        model.dispose();
      });
    });

    test('pending: the action keys and no actions while the port runs; cleared after', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        final Completer<MutationResult> gate = actions.gate = Completer<MutationResult>();
        unawaited(model.run(const GraphAbandon(<String>['b', 'c'])));
        async.flushMicrotasks();
        expect(model.pendingKeys, <String>{'b', 'c'});
        expect(model.actionsEnabled, isFalse);
        gate.complete(_result('op1'));
        async.flushMicrotasks();
        expect(model.pendingKeys, isEmpty);
        expect(model.actionsEnabled, isTrue);
        model.dispose();
      });
    });

    test('a divergent @ (its card keyed by its commit id): `@` names that card for pending, selection and abandon', () {
      fakeAsync((async) {
        const wcKey = 'ab12ab12ab12';
        source.respond = (_) => handLayout(
          // n stands in for the change New is about to bear, so the reload keeps it.
          <(String, int, int)>[('n', 3, 0), (wcKey, 2, 0), ('b', 1, 0), ('c', 0, 0)],
          edges: <(int, int)>[(0, 1), (1, 2), (2, 3)],
          workingCopy: 1,
          changeIds: <String>['n', 'dddddddddddd', 'b', 'c'],
        );
        final GraphViewModel model = start(async, actions: actions)..select(wcKey);
        final Completer<MutationResult> gate = actions.gate = Completer<MutationResult>();
        unawaited(model.run(const GraphNew(parents: <String>['@'])));
        async.flushMicrotasks();
        expect(model.pendingKeys, <String>{wcKey});
        gate.complete(_result('op1', born: <String>['n']));
        async.flushMicrotasks();
        expect(model.selected, 'n', reason: 'the selection follows New on the selected @ to the born change');

        model.select(wcKey);
        actions.gate = null;
        run(async, model, const GraphAbandon(<String>['@']));
        expect(model.selected, isNull);

        model.select(wcKey);
        actions.abandoned = <String>[wcKey];
        run(async, model, const GraphSquash(revision: '@'));
        expect(model.outcome.value?.flash, <String>['b'], reason: "the card's direct parent is the destination");
        expect(model.selected, 'b');

        model.select(wcKey);
        actions
          ..absorbedInto = <String>['b']
          ..sourceAbandoned = true;
        run(async, model, const GraphAbsorb('@'));
        expect(model.selected, isNull, reason: 'jj abandoned the emptied source');
        model.dispose();
      });
    });

    test('a second double-click while edit runs calls nothing and reports busy (I2)', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        final Completer<MutationResult> gate = actions.gate = Completer<MutationResult>();
        unawaited(model.edit('b'));
        GraphActionResult? second;
        unawaited(model.edit('b').then((r) => second = r));
        async.flushMicrotasks();
        expect(actions.ran, hasLength(1));
        expect(second, isA<GraphActionDisabled>().having((r) => r.reason, 'reason', GraphDisabledReason.busy));
        gate.complete(_result('op1'));
        async.flushMicrotasks();
        expect(source.requests, hasLength(2));
        model.dispose();
      });
    });

    for (final (GraphDisabledReason reason, ZanshinFfiException error) in <(GraphDisabledReason, ZanshinFfiException)>[
      (GraphDisabledReason.stale, staleError('stale')),
      (GraphDisabledReason.failed, const ZanshinFfiException('jj.config_error', 'broken')),
    ]) {
      test('${reason.name}: run, undoLast and redoLast are disabled with the reason and touch no port', () {
        fakeAsync((async) {
          source.respond = (_) => throw error;
          final GraphViewModel model = start(async, actions: actions);
          expect(model.actionsEnabled, isFalse);
          for (final trigger in <AsyncValueGetter<GraphActionResult>>[
            () => model.run(const GraphEdit('b')),
            model.undoLast,
            model.redoLast,
          ]) {
            GraphActionResult? result;
            unawaited(trigger().then((r) => result = r));
            async.flushMicrotasks();
            expect(result, isA<GraphActionDisabled>().having((r) => r.reason, 'reason', reason));
          }
          expect(actions.ran, isEmpty);
          expect(actions.headReads, 0);
          model.dispose();
        });
      });
    }

    test('undo while the head is the own operation: jj undo of that action, then redo is offered', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        expect(model.undoable, isNull);
        GraphActionResult? result;
        unawaited(model.undoLast().then((r) => result = r));
        async.flushMicrotasks();
        expect(result, isA<GraphActionDisabled>().having((r) => r.reason, 'reason', GraphDisabledReason.nothingToUndo));

        run(async, model, const GraphEdit('b'));
        final GraphOutcome? own = model.undoable;
        expect(own?.action, isA<GraphEdit>());
        expect(own?.undoable, isTrue);
        unawaited(model.undoLast().then((r) => result = r));
        async.flushMicrotasks();
        expect(result, isA<GraphActionDone>());
        final Matcher ofOwnAction = same(own!.action);
        final TypeMatcher<GraphUndo> undo = isA<GraphUndo>();
        final Matcher undoOfOwn = undo.having((a) => a.of, 'of', ofOwnAction);
        final GraphAction undoRan = actions.ran.last;
        expect(undoRan, undoOfOwn);
        expect(model.outcome.value?.action, undo);
        expect(model.undoable, isNull);
        expect(model.redoable?.action, undo);
        expect(source.requests, hasLength(3));

        unawaited(model.redoLast());
        async.flushMicrotasks();
        final GraphAction redoRan = actions.ran.last;
        expect(redoRan, isA<GraphRedo>().having((a) => a.of, 'of', ofOwnAction));
        expect(model.redoable, isNull);
        expect(model.undoable?.action, isA<GraphRedo>());
        unawaited(model.undoLast());
        async.flushMicrotasks();
        expect(actions.ran.last, undoOfOwn, reason: 'unwrapped');
        model.dispose();
      });
    });

    test('an undo of several steps: its redo and the undo after that carry as many', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        unawaited(model.undoOperation('op0', const GraphLoggedOperation('op0', 'push'), steps: 2));
        async.flushMicrotasks();
        unawaited(model.redoLast());
        async.flushMicrotasks();
        unawaited(model.undoLast());
        async.flushMicrotasks();
        expect(
          <int>[
            for (final GraphAction ran in actions.ran)
              switch (ran) {
                GraphUndo(:final int steps) || GraphRedo(:final int steps) => steps,
                _ => 0,
              },
          ],
          <int>[2, 2, 2],
        );
        run(async, model, const GraphEdit('b'));
        unawaited(model.undoLast());
        async.flushMicrotasks();
        expect(actions.ran.last, isA<GraphUndo>().having((a) => a.steps, 'steps', 1));
        model.dispose();
      });
    });

    test('a foreign operation drops the undo: on the op-heads event, and on demand', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        run(async, model, const GraphEdit('b'));
        expect(model.undoable, isNotNull);
        actions.head = 'foreign';
        heads(async);
        expect(model.undoable, isNull);
        GraphActionResult? result;
        unawaited(model.undoLast().then((r) => result = r));
        async.flushMicrotasks();
        final TypeMatcher<GraphActionDisabled> disabled = isA<GraphActionDisabled>();
        expect(result, disabled.having((r) => r.reason, 'reason', GraphDisabledReason.nothingToUndo));

        run(async, model, const GraphEdit('c'));
        expect(model.undoable, isNotNull);
        actions.head = 'foreign2';
        unawaited(model.undoLast().then((r) => result = r));
        async.flushMicrotasks();
        expect(
          result,
          disabled.having((r) => r.reason, 'reason', GraphDisabledReason.foreignOperation),
        );
        expect(model.undoable, isNull);
        expect(actions.ran.whereType<GraphUndo>(), isEmpty);
        model.dispose();
      });
    });

    test(
      'undoOperation: jj undo of the logged head once, published with Redo; a moved head or a refusal runs none',
      () {
        fakeAsync((async) {
          final GraphViewModel model = start(async, actions: actions);
          const head = GraphLoggedOperation('op0', 'describe commit 1', args: 'jj describe -m wip');
          GraphActionResult? result;
          unawaited(model.undoOperation('op0', head).then((r) => result = r));
          async.flushMicrotasks();
          expect(result, isA<GraphActionDone>());
          final Matcher oneRun = hasLength(1);
          expect(actions.ran, oneRun);
          final TypeMatcher<GraphUndo> undo = isA<GraphUndo>();
          expect(actions.ran.single, undo.having((a) => a.of, 'of', same(head)));
          final GraphOutcome? undone = model.outcome.value;
          expect(undone?.action, undo.having((a) => a.of.command, 'of', 'jj describe -m wip'));
          expect(model.redoable?.action, undo);

          unawaited(model.undoOperation('op0', head).then((r) => result = r));
          async.flushMicrotasks();
          expect(
            result,
            isA<GraphActionDisabled>().having((r) => r.reason, 'reason', GraphDisabledReason.foreignOperation),
            reason: 'op0 is no longer the head',
          );
          expect(actions.ran, oneRun);

          actions.refuse = const ZanshinFfiException('jj.user_error', 'Cannot undo a merge operation');
          unawaited(
            model.undoOperation(actions.head, GraphLoggedOperation(actions.head, 'merge')).then((r) => result = r),
          );
          async.flushMicrotasks();
          expect(result, isA<GraphActionRefused>());
          expect(model.outcome.value?.error?.context, 'Cannot undo a merge operation');
          model.dispose();
        });
      },
    );

    test('redoOperation: jj redo once while the head is the expected one, then undoable; a moved head runs none', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        const undone = GraphLoggedOperation('opX', 'new empty commit', args: 'jj new');
        GraphActionResult? result;
        unawaited(model.redoOperation('elsewhere', undone).then((r) => result = r));
        async.flushMicrotasks();
        expect(
          result,
          isA<GraphActionDisabled>().having((r) => r.reason, 'reason', GraphDisabledReason.foreignOperation),
        );
        expect(actions.ran, isEmpty);

        unawaited(model.redoOperation('op0', undone).then((r) => result = r));
        async.flushMicrotasks();
        expect(result, isA<GraphActionDone>());
        expect(actions.ran.single, isA<GraphRedo>().having((a) => a.of, 'of', same(undone)));
        expect(model.undoable?.action, isA<GraphRedo>());
        model.dispose();
      });
    });

    test('restoreOperation runs jj op restore of the id, undoable', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        unawaited(model.restoreOperation(testOperation(0, now: DateTime(2026))));
        async.flushMicrotasks();
        expect(
          actions.ran.single,
          isA<GraphOpRestore>().having((a) => a.command, 'command', 'jj op restore 1a2b3c4d5e6f'),
        );
        expect(model.undoable?.action, isA<GraphOpRestore>());
        model.dispose();
      });
    });

    test('an own operation still at the head survives its op-heads event', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        run(async, model, const GraphEdit('b'));
        heads(async);
        expect(model.undoable, isNotNull);
        model.dispose();
      });
    });

    test('a verb that wrote no operation is not undoable', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        actions.noOp = true;
        final GraphActionResult? result = run(async, model, const GraphEdit('a'));
        expect((result! as GraphActionDone).outcome.undoable, isFalse);
        expect(model.undoable, isNull);
        model.dispose();
      });
    });

    test('a foreign operation before a verb that writes nothing: not undoable, the own undo kept', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        run(async, model, const GraphEdit('b'));
        final GraphOutcome? own = model.undoable;
        expect(own, isNotNull);
        actions
          ..noOp = true
          ..foreign = 'foreign';
        final GraphActionResult? result = run(async, model, const GraphAbsorb('b'));
        final GraphOutcome outcome = (result! as GraphActionDone).outcome;
        expect(outcome.undoable, isFalse, reason: 'the head moved, but not by this call');
        expect(outcome.flash, isEmpty);
        expect(model.undoable, same(own));
        model.dispose();
      });
    });

    test('updateStale drops the undo', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        run(async, model, const GraphEdit('b'));
        unawaited(model.updateStale());
        async.flushMicrotasks();
        expect(model.undoable, isNull);
        model.dispose();
      });
    });

    test('the action target is the selection, else @', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async, actions: actions);
        expect(model.actionTarget, 'a');
        model.select('c');
        expect(model.actionTarget, 'c');
        model.dispose();
      });
    });

    test('edit without an actions port does nothing', () {
      fakeAsync((async) {
        final GraphViewModel bare = start(async);
        GraphActionResult? result = const GraphActionDisabled(GraphDisabledReason.busy);
        unawaited(bare.edit('b').then((r) => result = r));
        async.flushMicrotasks();
        expect(result, isNull);
        bare.dispose();
      });
    });
  });

  test('goTo selects, reveals centred with animation and pulses; again restarts it; an absent key does nothing', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async)..goTo('c');
      expect(model.selected, 'c');
      expect(model.reveal?.key, 'c');
      expect(model.reveal?.animate, isTrue);
      final GraphPulse? first = model.pulse.value;
      expect(first?.key, 'c');
      model.goTo('c');
      final GraphPulse? repeated = model.pulse.value;
      expect(repeated, isNot(first), reason: 'a repeat is a new pulse');
      final GraphPulse? second = model.pulse.value;
      model.goTo('zzz');
      expect(model.pulse.value, second);
      expect(model.selected, 'c');
      model.dispose();
    });
  });

  test('workingCopyDirection is what the view reports', () {
    fakeAsync((async) {
      final GraphViewModel model = start(async);
      final GraphDirection? atStart = model.workingCopyDirection.value;
      expect(atStart, isNull);
      model.setWorkingCopyDirection(GraphDirection.down);
      expect(model.workingCopyDirection.value, GraphDirection.down);
      model.dispose();
    });
  });

  test('disposed while logDefaults is pending: no request follows', () {
    fakeAsync((async) {
      final Completer<LogDefaults> gate = source.defaultsGate = Completer<LogDefaults>();
      start(async).dispose();
      gate.complete(source.defaults);
      async.flushMicrotasks();
      expect(source.defaultsReads, 1);
      expect(source.requests, isEmpty);
    });
  });

  test('after dispose no event requests anything and no timer is left', () {
    fakeAsync((async) {
      start(async).dispose();
      heads(async);
      expect(source.requests, hasLength(1));
      expect(async.pendingTimers, isEmpty);
    });
  });

  group('Story 10.19: Show in all()', () {
    /// A model whose default revset shows [shown] and whose `all()` shows [all].
    GraphViewModel gapModel(FakeAsync async, RecordedGraphLayout shown, RecordedGraphLayout all) {
      source.respond = (request) => request.revset == 'all()' ? all : shown;
      return start(async);
    }

    test('an Indirect gap: one show, one all() request with the hidden parent kept open, it is revealed and exactly '
        'the hidden commits on the path flash', () {
      fakeAsync((async) {
        // Shown: c --dashed--> a. All: c → h1 → h2 → a, and x → a beside the gap.
        final RecordedGraphLayout shown = handLayout(
          <(String, int, int)>[('c', 1, 0), ('a', 0, 0)],
          edges: <(int, int)>[(0, 1)],
          indirect: <int>{0},
          parentCounts: <int>[1, 0],
          workingCopy: 0,
        );
        final RecordedGraphLayout all = handLayout(
          <(String, int, int)>[('c', 3, 0), ('x', 2, 1), ('h1', 2, 0), ('h2', 1, 0), ('a', 0, 0)],
          edges: <(int, int)>[(0, 2), (2, 3), (3, 4), (1, 4)],
          parentCounts: <int>[1, 1, 1, 1, 0],
          workingCopy: 0,
        );
        source.parentsOf = <String, List<(String, String)>>{
          'c': <(String, String)>[('h1', 'h1')],
        };
        final GraphViewModel model = gapModel(async, shown, all);
        expect(
          model.showGap(const GraphGapTarget(child: 'c', commitId: 'c', targets: <String>['a'])),
          completion(isTrue),
        );
        async.flushMicrotasks();
        expect(source.shows, <String>['c']);
        expect(source.requests, hasLength(2));
        final GraphRequest request = source.requests.last;
        expect(request.revset, 'all()');
        expect(request.keepOpenKeys, contains('h1'));
        expect(model.reveal?.key, 'h1');
        expect(model.reveal?.alignment, GraphRevealAlignment.centre);
        expect(model.flash.value?.keys, <String>{'h1', 'h2'});
        model.dispose();
      });
    });

    test('a hidden merge: the merge is revealed and flashes, and the paths to both targets', () {
      fakeAsync((async) {
        final RecordedGraphLayout shown = handLayout(
          <(String, int, int)>[('c', 1, 0), ('a', 0, 0), ('b', 0, 1)],
          edges: <(int, int)>[(0, 1), (0, 2)],
          indirect: <int>{0, 1},
          parentCounts: <int>[1, 0, 0],
          workingCopy: 0,
        );
        final RecordedGraphLayout all = handLayout(
          <(String, int, int)>[('c', 3, 0), ('m', 2, 0), ('n', 1, 1), ('a', 0, 0), ('b', 0, 1)],
          edges: <(int, int)>[(0, 1), (1, 3), (1, 2), (2, 4)],
          parentCounts: <int>[1, 2, 1, 0, 0],
          workingCopy: 0,
        );
        source.parentsOf = <String, List<(String, String)>>{
          'c': <(String, String)>[('m', 'm')],
        };
        final GraphViewModel model = gapModel(async, shown, all);
        unawaited(model.showGap(const GraphGapTarget(child: 'c', commitId: 'c', targets: <String>['a', 'b'])));
        async.flushMicrotasks();
        expect(source.requests, hasLength(2));
        expect(model.reveal?.key, 'm');
        expect(model.flash.value?.keys, <String>{'m', 'n'});
        model.dispose();
      });
    });

    test('a Missing gap: the hidden parent is revealed, it and its new ancestors flash', () {
      fakeAsync((async) {
        final RecordedGraphLayout shown = handLayout(
          <(String, int, int)>[('c', 0, 0)],
          parentCounts: <int>[1],
          workingCopy: 0,
        );
        final RecordedGraphLayout all = handLayout(
          <(String, int, int)>[('c', 2, 0), ('p', 1, 0), ('q', 0, 0)],
          edges: <(int, int)>[(0, 1), (1, 2)],
          parentCounts: <int>[1, 1, 0],
          workingCopy: 0,
        );
        source.parentsOf = <String, List<(String, String)>>{
          'c': <(String, String)>[('p', 'p')],
        };
        final GraphViewModel model = gapModel(async, shown, all);
        unawaited(model.showGap(const GraphGapTarget(child: 'c', commitId: 'c')));
        async.flushMicrotasks();
        expect(source.requests.last.keepOpenKeys, contains('p'));
        expect(model.reveal?.key, 'p');
        expect(model.flash.value?.keys, <String>{'p', 'q'});
        model.dispose();
      });
    });

    test('a hidden parent whose change has another, shown commit is kept open by its commit id, and that other '
        'commit is not revealed', () {
      fakeAsync((async) {
        // A hidden card (keyed by its commit id) over an older commit of p's change; p's card shows its newer commit.
        final RecordedGraphLayout shown = handLayout(
          <(String, int, int)>[('ccommit', 1, 0), ('pchange', 0, 0)],
          parentCounts: <int>[1, 0],
          changeIds: <String>['cchange', 'pchange'],
          commitIds: <String>['ccommit', 'pnew'],
          workingCopy: 1,
        );
        // all() holds no hidden commit.
        final RecordedGraphLayout all = handLayout(
          <(String, int, int)>[('pchange', 0, 0)],
          parentCounts: <int>[0],
          changeIds: <String>['pchange'],
          commitIds: <String>['pnew'],
          workingCopy: 0,
        );
        source.parentsOf = <String, List<(String, String)>>{
          'ccommit': <(String, String)>[('pchange', 'pold')],
        };
        final GraphViewModel model = gapModel(async, shown, all);
        unawaited(model.showGap(const GraphGapTarget(child: 'ccommit', commitId: 'ccommit')));
        async.flushMicrotasks();
        expect(source.requests.last.keepOpenKeys, contains('pold'));
        expect(source.requests.last.keepOpenKeys, isNot(contains('pchange')), reason: "p's card is another commit");
        expect(model.reveal?.key, isNot('pchange'));
        expect(model.flash.value, isNull);
        model.dispose();
      });
    });

    test(
      'a Missing parent keyed by its change id is kept open by it, found by its commit id, revealed and flashed',
      () {
        fakeAsync((async) {
          final RecordedGraphLayout shown = handLayout(
            <(String, int, int)>[('c', 0, 0)],
            parentCounts: <int>[1],
            changeIds: <String>['c'],
            commitIds: <String>['ccommit'],
            workingCopy: 0,
          );
          final RecordedGraphLayout all = handLayout(
            <(String, int, int)>[('c', 1, 0), ('pchange', 0, 0)],
            edges: <(int, int)>[(0, 1)],
            parentCounts: <int>[1, 0],
            changeIds: <String>['c', 'pchange'],
            commitIds: <String>['ccommit', 'pcommit'],
            workingCopy: 0,
          );
          source.parentsOf = <String, List<(String, String)>>{
            'ccommit': <(String, String)>[('pchange', 'pcommit')],
          };
          final GraphViewModel model = gapModel(async, shown, all);
          unawaited(model.showGap(const GraphGapTarget(child: 'c', commitId: 'ccommit')));
          async.flushMicrotasks();
          expect(source.requests.last.keepOpenKeys, contains('pchange'));
          expect(model.reveal?.key, 'pchange');
          expect(model.flash.value?.keys, <String>{'pchange'});
          model.dispose();
        });
      },
    );

    test('a hidden divergent parent is kept open, revealed and flashed by its commit id', () {
      fakeAsync((async) {
        // The divergent change p: its shown commit is the card keyed by its commit id p1; c's parent is p2.
        final RecordedGraphLayout shown = handLayout(
          <(String, int, int)>[('c', 1, 0), ('p1', 0, 1)],
          parentCounts: <int>[1, 0],
          changeIds: <String>['cchange', 'pchange'],
          commitIds: <String>['ccommit', 'p1'],
          workingCopy: 0,
        );
        final RecordedGraphLayout all = handLayout(
          <(String, int, int)>[('c', 1, 0), ('p2', 0, 0), ('p1', 0, 1)],
          edges: <(int, int)>[(0, 1)],
          parentCounts: <int>[1, 0, 0],
          changeIds: <String>['cchange', 'pchange', 'pchange'],
          commitIds: <String>['ccommit', 'p2', 'p1'],
          workingCopy: 0,
        );
        source.parentsOf = <String, List<(String, String)>>{
          'ccommit': <(String, String)>[('pchange', 'p2')],
        };
        final GraphViewModel model = gapModel(async, shown, all);
        unawaited(model.showGap(const GraphGapTarget(child: 'c', commitId: 'ccommit')));
        async.flushMicrotasks();
        expect(source.requests.last.keepOpenKeys, contains('p2'));
        expect(model.reveal?.key, 'p2');
        expect(model.flash.value?.keys, <String>{'p2'});
        model.dispose();
      });
    });

    test('hidden commits folded into a stack in all(): the open parent is revealed and the stack flashes as one', () {
      fakeAsync((async) {
        final RecordedGraphLayout shown = handLayout(
          <(String, int, int)>[('c', 1, 0), ('a', 0, 0)],
          edges: <(int, int)>[(0, 1)],
          indirect: <int>{0},
          parentCounts: <int>[1, 0],
          workingCopy: 0,
        );
        final String stackKey = graphStackKey('h3');
        // All: c → h1 → [h2 (newest), h3 (oldest) folded] → a; h1 stays open (it is in keepOpenKeys).
        final all = RecordedGraphLayout(
          mode: GraphMode.compact,
          unit: 1,
          rows: 4,
          colCount: 1,
          keys: <String>['c', 'h1', 'h2', 'h3', 'a', stackKey],
          cols: Int32List.fromList(<int>[0, 0, -1, -1, 0, 0]),
          nodeRows: Int32List.fromList(<int>[3, 2, -1, -1, 0, 1]),
          parentCounts: Int32List.fromList(<int>[1, 1, 1, 1, 0, 1]),
          elided: Uint8List(6),
          commitIds: const <String>['c', 'h1', 'h2', 'h3', 'a', 's'],
          edgeChildren: Int32List.fromList(<int>[0, 1, 5]),
          edgeParents: Int32List.fromList(<int>[1, 5, 4]),
          edgeKinds: const <GraphEdgeKind>[GraphEdgeKind.direct, GraphEdgeKind.direct, GraphEdgeKind.direct],
          edgeShapes: const <GraphEdgeShape>[GraphEdgeShape.straight, GraphEdgeShape.straight, GraphEdgeShape.straight],
          runMembers: <List<int>>[
            <int>[3, 2],
          ],
          runStackNodes: <int?>[5],
          workingCopyIndex: 0,
        );
        source.parentsOf = <String, List<(String, String)>>{
          'c': <(String, String)>[('h1', 'h1')],
        };
        final GraphViewModel model = gapModel(async, shown, all);
        unawaited(model.showGap(const GraphGapTarget(child: 'c', commitId: 'c', targets: <String>['a'])));
        async.flushMicrotasks();
        expect(model.reveal?.key, 'h1');
        expect(model.flash.value?.keys, <String>{'h1', stackKey});
        model.dispose();
      });
    });

    test(
      'a target stack folded under another oldest member in all(): its member key still flashes the hidden path',
      () {
        fakeAsync((async) {
          // Shown: c --dashed--> a1, the newest member of the stack [a0, a1] (stack:a0).
          final RecordedGraphLayout shown = handLayout(
            <(String, int, int)>[('c', 1, 0), ('a1', 0, 0)],
            edges: <(int, int)>[(0, 1)],
            indirect: <int>{0},
            parentCounts: <int>[1, 0],
            workingCopy: 0,
          );
          // All: c → h1 → [a1, a0, z] folded as stack:z — the shown stack key stack:a0 is gone.
          final all = RecordedGraphLayout(
            mode: GraphMode.compact,
            unit: 1,
            rows: 3,
            colCount: 1,
            keys: <String>['c', 'h1', 'a1', 'a0', 'z', graphStackKey('z')],
            cols: Int32List.fromList(<int>[0, 0, -1, -1, -1, 0]),
            nodeRows: Int32List.fromList(<int>[2, 1, -1, -1, -1, 0]),
            parentCounts: Int32List.fromList(<int>[1, 1, 1, 1, 0, 0]),
            elided: Uint8List(6),
            commitIds: const <String>['c', 'h1', 'a1', 'a0', 'z', 's'],
            edgeChildren: Int32List.fromList(<int>[0, 1]),
            edgeParents: Int32List.fromList(<int>[1, 5]),
            edgeKinds: const <GraphEdgeKind>[GraphEdgeKind.direct, GraphEdgeKind.direct],
            edgeShapes: const <GraphEdgeShape>[GraphEdgeShape.straight, GraphEdgeShape.straight],
            runMembers: <List<int>>[
              <int>[4, 3, 2],
            ],
            runStackNodes: <int?>[5],
            workingCopyIndex: 0,
          );
          source.parentsOf = <String, List<(String, String)>>{
            'c': <(String, String)>[('h1', 'h1')],
          };
          final GraphViewModel model = gapModel(async, shown, all);
          unawaited(model.showGap(const GraphGapTarget(child: 'c', commitId: 'c', targets: <String>['a1'])));
          async.flushMicrotasks();
          expect(model.reveal?.key, 'h1');
          expect(model.flash.value?.keys, <String>{'h1'});
          model.dispose();
        });
      },
    );

    test('a failed show issues no request and answers false', () {
      fakeAsync((async) {
        final GraphViewModel model = start(async);
        expect(model.showGap(const GraphGapTarget(child: 'a', commitId: 'a')), completion(isFalse));
        async.flushMicrotasks();
        expect(source.shows, <String>['a']);
        expect(source.requests, hasLength(1));
        expect(model.revset, 'L');
        model.dispose();
      });
    });
  });

  group('Story 10.20: the transition', () {
    late _Actions actions;
    setUp(() => actions = _Actions());

    /// [keys] newest first in column 0 at operation [op], @ at [at].
    RecordedGraphLayout opLayout(List<String> keys, String op, {String? at = 'a'}) => handLayout(
      <(String, int, int)>[for (var i = 0; i < keys.length; i++) (keys[i], keys.length - 1 - i, 0)],
      edges: <(int, int)>[for (var i = 0; i + 1 < keys.length; i++) (i, i + 1)],
      workingCopy: at == null ? null : keys.indexOf(at),
      operationId: op,
    );

    GraphViewModel opModel(FakeAsync async) {
      source.respond = (_) => opLayout(<String>['a', 'b', 'c'], 'op0');
      final GraphViewModel model = start(async, actions: actions);
      expect(model.transition, isNull, reason: 'the first layout animates nothing');
      return model;
    }

    void run(FakeAsync async, GraphViewModel model, GraphAction action) {
      unawaited(model.run(action));
      async.flushMicrotasks();
    }

    test("an own verb's layout carries its anchor and born change; the born change is not in reveal", () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async)..select('b');
        final GraphLayout? before = model.layout;
        actions.born = <String>['n'];
        source.respond = (_) => opLayout(<String>['n', 'a', 'b', 'c'], 'op1', at: 'n');
        run(async, model, const GraphNew(parents: <String>['b']));
        final GraphTransition? t = model.transition;
        expect(t?.from, same(before));
        expect(t?.to, same(model.layout));
        expect(t?.anchor, 'b');
        expect(t?.born, 'n');
        expect(t?.flash, isEmpty);
        expect(model.selected, 'n');
        expect(model.reveal, isNull, reason: 'the canvas reveals it after the glide');
        model.dispose();
      });
    });

    test("a squash's destination flashes with its layout", () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async)..select('b');
        actions.abandoned = <String>['b'];
        source.respond = (_) => opLayout(<String>['a', 'c'], 'op1');
        run(async, model, const GraphSquash(revision: 'b'));
        expect(model.transition?.anchor, 'c');
        expect(model.transition?.flash, <String>{'c'});
        expect(model.transition?.born, isNull);
        model.dispose();
      });
    });

    test("the watcher's layout waits while the toast's names are read, so the outcome's hints ride with it", () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async)..select('b');
        final GraphLayout? before = model.layout;
        actions.abandoned = <String>['b'];
        source
          ..respond = ((_) => opLayout(<String>['a', 'c'], 'op1'))
          ..findGate = Completer<void>();
        run(async, model, const GraphSquash(revision: 'b'));
        heads(async);
        var reloaded = false;
        unawaited(model.reloaded().then((_) => reloaded = true));
        async.flushMicrotasks();
        expect(model.outcome.value, isNull, reason: 'the names are still being read');
        expect(model.layout, same(before));
        expect(reloaded, isFalse);

        source.findGate!.complete();
        async.flushMicrotasks();
        expect(model.layout?.operationId, 'op1');
        expect(model.selected, 'c');
        expect(model.transition?.anchor, 'c');
        expect(model.transition?.flash, <String>{'c'});
        expect(reloaded, isTrue);
        model.dispose();
      });
    });

    test("a layout asked for before the verb waits too when it answers while the toast's names are read", () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async)..select('b');
        final GraphLayout? before = model.layout;
        actions.abandoned = <String>['b'];
        source
          ..hold = true
          ..findGate = Completer<void>();
        heads(async);
        run(async, model, const GraphSquash(revision: 'b'));
        source.held.single.complete(GraphLoad(opLayout(<String>['a', 'c'], 'op1')));
        async.flushMicrotasks();
        expect(model.layout, same(before));

        source
          ..hold = false
          ..respond = ((_) => opLayout(<String>['a', 'c'], 'op1'));
        source.findGate!.complete();
        async.flushMicrotasks();
        expect(model.layout?.operationId, 'op1');
        expect(model.transition?.anchor, 'c');
        expect(model.transition?.flash, <String>{'c'});
        model.dispose();
      });
    });

    test('the outcome of a verb on `@` names the @ it ran on, not the one of a layout that landed meanwhile', () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async);
        final Completer<MutationResult> gate = actions.gate = Completer<MutationResult>();
        run(async, model, const GraphBookmarkCreate(<String>['main'], revision: '@'));
        source.respond = (_) => opLayout(<String>['n', 'a', 'b', 'c'], 'ext', at: 'n');
        heads(async);
        expect(model.layout?.operationId, 'ext');
        gate.complete(_result('op1'));
        async.flushMicrotasks();
        expect(model.outcome.value?.workingCopyKey, 'a');
        model.dispose();
      });
    });

    test('an external operation and an undo animate with no hints', () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async);
        source.respond = (_) => opLayout(<String>['x', 'a', 'b', 'c'], 'ext');
        heads(async);
        final GraphTransition? external = model.transition;
        expect(external, isNotNull);
        expect(external?.anchor, isNull);
        expect(external?.born, isNull);

        actions.born = <String>['n'];
        source.respond = (_) => opLayout(<String>['n', 'x', 'a', 'b', 'c'], 'op1');
        run(async, model, const GraphNew(parents: <String>['a']));
        actions.born = const <String>[];
        source.respond = (_) => opLayout(<String>['x', 'a', 'b', 'c'], 'op2');
        unawaited(model.undoLast());
        async.flushMicrotasks();
        expect(actions.ran.last, isA<GraphUndo>());
        expect(model.transition?.to, same(model.layout));
        expect(model.transition?.born, isNull, reason: "the undo's own outcome, not the new's");
        model.dispose();
      });
    });

    test("the watcher's reload of the same operation after an own verb continues its transition", () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async)..select('b');
        actions.born = <String>['n'];
        source.respond = (_) => opLayout(<String>['n', 'a', 'b', 'c'], 'op1', at: 'n');
        run(async, model, const GraphNew(parents: <String>['b']));
        final GraphTransition first = model.transition!;
        heads(async);
        final GraphTransition? t = model.transition;
        expect(t, isNot(same(first)));
        expect(t?.isContinued, isTrue);
        expect(t?.continues(first), isTrue);
        expect(t?.to, same(model.layout));
        expect(t?.from, same(first.from));
        expect(t?.anchor, 'b');
        expect(t?.born, 'n');
        expect(t?.flash, first.flash);
        expect(model.reveal, isNull, reason: 'the continuation reveals nothing of its own');
        model.dispose();
      });
    });

    test('an explicit reveal of the born change landing with a same-op layout reaches reveal', () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async)..select('b');
        actions.born = <String>['n'];
        source.respond = (_) => opLayout(<String>['n', 'a', 'b', 'c'], 'op1', at: 'n');
        run(async, model, const GraphNew(parents: <String>['b']));
        expect(model.reveal, isNull);
        source.emit(const OpHeadsChangedEvent(0, <String>[]));
        // While the reload is in flight: it lands with that layout.
        model.revealKey('n');
        async.flushMicrotasks();
        expect(model.transition?.isContinued, isTrue);
        expect(model.reveal?.key, 'n');
        model.dispose();
      });
    });

    test('no transition for a revset or mode switch; a same-op reload or stack toggle continues the last one', () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async);
        var op = 0;
        source.respond = (_) => opLayout(<String>['a', 'b', 'c'], 'switch${op++}');
        model.setRevset('all()');
        async.flushMicrotasks();
        expect(model.transition, isNull, reason: 'a revset switch, even at a new operation');
        model.setMode(GraphMode.compact);
        async.flushMicrotasks();
        expect(model.transition, isNull, reason: 'a mode switch');
        source.respond = (_) => opLayout(<String>['b', 'a', 'c'], 'switch${op++}');
        model.setMode(GraphMode.free);
        async.flushMicrotasks();
        expect(model.transition, isNull, reason: 'a mode switch, even when cards move');

        source.respond = (_) => opLayout(<String>['a', 'b', 'c'], 'same');
        model.reload();
        async.flushMicrotasks();
        final GraphTransition landed = model.transition!;
        expect(landed.isContinued, isFalse, reason: 'a new operation that moves cards');
        model.reload();
        async.flushMicrotasks();
        final GraphTransition? afterReload = model.transition;
        expect(afterReload?.continues(landed), isTrue, reason: 'the same operation continues it');
        expect(afterReload?.isContinued, isTrue);
        model.setStacks(true);
        async.flushMicrotasks();
        expect(model.transition?.continues(landed), isTrue, reason: 'a stack toggle writes no operation');
        expect(model.transition?.to, same(model.layout));
        model.setRevset('L');
        async.flushMicrotasks();
        expect(model.transition, isNull, reason: 'a revset switch at the same operation');
        model.reload();
        async.flushMicrotasks();
        expect(model.transition, isNull, reason: 'nothing to continue');
        model.dispose();
      });
    });

    test('revert: the transition carries the reverted change as anchor and the new change as born', () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async);
        actions.born = <String>['n'];
        source.respond = (_) => opLayout(<String>['a', 'n', 'b', 'c'], 'op1');
        run(async, model, const GraphRevert('b'));
        expect(model.transition?.anchor, 'b');
        expect(model.transition?.born, 'n');
        model.dispose();
      });
    });

    test('a new operation that moves nothing (a describe) does not animate; its flash goes out through flash', () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async);
        source.respond = (_) => opLayout(<String>['a', 'b', 'c'], 'op1');
        run(async, model, const GraphDescribe('b', 'x'));
        expect(model.transition, isNull);
        expect(model.flash.value, isNull);

        source.respond = (_) => opLayout(<String>['a', 'b', 'c'], 'op2');
        run(async, model, const GraphBookmarkMove(<String>['main'], to: 'c'));
        expect(model.transition, isNull);
        expect(model.flash.value?.keys, <String>{'c'});
        model.dispose();
      });
    });

    test("an own verb's layout landing under a revset switch takes its hints along: a later operation has none", () {
      fakeAsync((async) {
        final GraphViewModel model = opModel(async);
        actions.born = <String>['n'];
        source.hold = true;
        run(async, model, const GraphNew(parents: <String>['b']));
        model.setRevset('all()');
        source.held.first.complete(GraphLoad(opLayout(<String>['n', 'a', 'b', 'c'], 'op1')));
        async.flushMicrotasks();
        source.held[1].complete(GraphLoad(opLayout(<String>['n', 'a', 'b', 'c'], 'op1')));
        async.flushMicrotasks();
        expect(model.transition, isNull, reason: 'the revset switch');
        source
          ..hold = false
          ..respond = (_) => opLayout(<String>['x', 'n', 'a', 'b', 'c'], 'ext');
        heads(async);
        expect(model.transition, isNotNull);
        expect(model.transition?.anchor, isNull);
        expect(model.transition?.born, isNull);
        expect(model.transition?.flash, isEmpty);
        model.dispose();
      });
    });
  });
}

MutationResult _result(
  String op, {
  bool committed = true,
  List<String> born = const <String>[],
  List<String> abandoned = const <String>[],
  List<ZanshinWarning> warnings = const <ZanshinWarning>[],
}) => MutationResult(
  newOpId: op,
  committed: committed,
  newChangeIds: born,
  abandonedChangeIds: abandoned,
  workingCopyChangeId: null,
  finish: null,
  warnings: warnings,
);

/// A fake port: each run writes operation `op<n>` (the head follows) with [born], [abandoned] and [warnings], or
/// nothing ([noOp]), or throws [refuse], or waits on [gate]; [foreign] lands first.
class _Actions implements GraphActions {
  final ran = <GraphAction>[];
  var head = 'op0';
  var headReads = 0;
  ZanshinFfiException? refuse;
  Object? crash;
  Completer<MutationResult>? gate;
  var noOp = false;

  /// A foreign operation that lands after any head read and before the verb runs.
  String? foreign;
  var born = const <String>[];
  var abandoned = const <String>[];
  var warnings = const <ZanshinWarning>[];

  /// The changes an absorb's hunks went into (none when [noOp]); whether jj abandoned the emptied source.
  var absorbedInto = const <String>[];
  var sourceAbandoned = false;

  /// While set, a head read throws it.
  Object? headFailure;

  @override
  Future<String> headOpId() async {
    headReads++;
    if (headFailure case final error?) {
      throw error;
    }
    return head;
  }

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    if (foreign case final op?) {
      head = op;
      foreign = null;
    }
    if (refuse case final error?) {
      throw error;
    }
    if (crash case final error?) {
      throw error;
    }
    if (gate case final gate?) {
      return gate.future;
    }
    if (!noOp) {
      head = 'op${ran.length}';
    }
    return _result(head, committed: !noOp, born: born, abandoned: abandoned, warnings: warnings);
  }

  @override
  Future<AbsorbResult> absorb(String from) async {
    final MutationResult mutation = await run(GraphAbsorb(from));
    final List<String> into = noOp ? const <String>[] : absorbedInto;
    return AbsorbResult(
      mutation: _result(mutation.newOpId, committed: mutation.committed),
      rewrittenChangeIds: into,
      sourceChangeId: into.isNotEmpty && sourceAbandoned ? null : from,
      numRebased: 0,
      skippedPaths: const <SkippedPath>[],
      warnings: mutation.warnings,
    );
  }
}

/// [source] whose `logDefaults()` fails with `jj.io_error` while [failing] says so.
class _FailingDefaults implements GraphSource {
  _FailingDefaults(this.source, this.failing);

  final ScriptedGraphSource source;
  final ValueGetter<bool> failing;

  @override
  Stream<RepoEvent> get events => source.events;

  @override
  Future<LogDefaults> logDefaults() async {
    if (failing()) {
      throw const ZanshinFfiException('jj.io_error');
    }
    return source.logDefaults();
  }

  @override
  Future<GraphLoad> layout(GraphRequest request) => source.layout(request);

  @override
  Future<Map<String, GraphCommitContent>> content(String? operationId, List<String> commitIds) =>
      source.content(operationId, commitIds);

  @override
  Future<StaleRecovery> updateStale() => source.updateStale();

  @override
  Future<ShowEntry> show(String commitId) => source.show(commitId);

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
    String? since,
  }) => source.findChanges(operationId, expression, limit: limit, shortPrefixes: shortPrefixes, since: since);
}
