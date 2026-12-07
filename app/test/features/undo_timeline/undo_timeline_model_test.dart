// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart'
    show GraphLoggedOperation, operationArgs, shortOperationId;
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../../helpers/fake_undo_timeline.dart';

void main() {
  final now = DateTime(2026, 11, 1, 12);
  List<Operation> log(int count) => <Operation>[for (var i = 0; i < count; i++) testOperation(i, now: now)];

  test('the first read asks for 50; loadMore re-reads from the head with 100, 150, … until every operation shows', () {
    fakeAsync((async) {
      final source = FakeTimelineSource(log(120));
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(source.limits, <int>[50]);
      expect(model.operations, hasLength(50));
      expect(model.loading, isFalse);
      model
        ..loadMore()
        ..loadMore();
      async.flushMicrotasks();
      expect(source.limits, <int>[50, 100], reason: 'a larger page already asked for is not asked again');
      model.loadMore();
      async.flushMicrotasks();
      expect(source.limits, <int>[50, 100, 150]);
      expect(model.operations, hasLength(120));
      model.loadMore();
      async.flushMicrotasks();
      expect(source.limits, hasLength(3), reason: 'every operation shows');
      model.dispose();
    });
  });

  test('an op-heads event reloads once with the current limit; a heartbeat only while stale', () {
    fakeAsync((async) {
      final source = FakeTimelineSource(log(80));
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      model.loadMore();
      async.flushMicrotasks();
      expect(source.limits, <int>[50, 100]);
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(source.limits, <int>[50, 100, 100]);
      source.emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(source.limits, hasLength(3));

      source
        ..refuse = const ZanshinFfiException('jj.stale_working_copy')
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.stale, isTrue);
      expect(model.error, isNull);
      source
        ..refuse = null
        ..emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(source.limits, hasLength(5));
      expect(model.stale, isFalse);
      model.dispose();
    });
  });

  test('at most one read runs and one more is queued, however many events arrive meanwhile', () {
    fakeAsync((async) {
      final source = FakeTimelineSource(log(3))..gate = Completer<void>();
      final model = UndoTimelineModel(source, clock: () => now);
      for (var i = 0; i < 4; i++) {
        source.emit(const OpHeadsChangedEvent(0, <String>[]));
      }
      async.flushMicrotasks();
      expect(source.limits, hasLength(1));
      final Completer<void> gate = source.gate!;
      source.gate = null;
      gate.complete();
      async.flushMicrotasks();
      expect(source.limits, hasLength(2));
      expect(model.loading, isFalse);
      model.dispose();
    });
  });

  test('a failed page keeps the rows and can be asked again', () {
    fakeAsync((async) {
      final source = FakeTimelineSource(log(80));
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      source.refuse = const ZanshinFfiException('jj.io_error', 'disk full');
      model.loadMore();
      async.flushMicrotasks();
      expect(model.operations, hasLength(50));
      expect(model.error?.context, 'disk full');
      model.loadMore();
      async.flushMicrotasks();
      expect(source.limits, <int>[50, 100], reason: 'no page while the last read failed');
      source
        ..refuse = null
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.error, isNull, reason: 'the next event retried');
      model.loadMore();
      async.flushMicrotasks();
      expect(source.limits, <int>[50, 100, 50, 100]);
      expect(model.operations, hasLength(80));
      model.dispose();
    });
  });

  test('a read refused while the graph could not load runs again once the graph loads', () {
    fakeAsync((async) {
      const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
      final source = FakeTimelineSource(log(3))..refuse = broken;
      final graph = FakeTimelineActions(source: source);
      final model = UndoTimelineModel(source, graph: graph, clock: () => now);
      graph.error = broken;
      async.flushMicrotasks();
      expect((model.error, source.limits.length), (broken, 1));

      source.refuse = null;
      graph
        ..error = null
        ..notifyListeners();
      async.flushMicrotasks();
      expect((model.error, model.operations.length, source.limits.length), (null, 3, 2));
      model.dispose();
      graph
        ..error = broken
        ..error = null;
      async.flushMicrotasks();
      expect(source.limits.length, 2, reason: 'a disposed model follows no graph');
    });
  });

  test('a failure after a stale read replaces stale with its error, whatever kind it is', () {
    fakeAsync((async) {
      final source = _ThrowingSource(log(3))..refuse = const ZanshinFfiException('jj.stale_working_copy');
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.stale, isTrue);
      source
        ..refuse = const ZanshinFfiException('jj.io_error', 'disk full')
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect((model.stale, model.error?.code), (false, 'jj.io_error'));
      source
        ..refuse = const ZanshinFfiException('jj.stale_working_copy')
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      source
        ..fail = true
        ..emit(const WorkingCopyHeartbeatEvent(0, <String>[]));
      async.flushMicrotasks();
      expect((model.stale, model.error?.code), (false, 'ffi.unknown'));
      model.dispose();
    });
  });

  test('a failure that is not jj\'s refusal keeps the rows, clears loading and sets an error', () {
    fakeAsync((async) {
      final source = _ThrowingSource(log(3));
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      source
        ..fail = true
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.operations, hasLength(3));
      expect(model.loading, isFalse);
      expect(model.error?.code, 'ffi.unknown');
      model.dispose();
    });
  });

  test("undoTarget and redoTarget follow jj's undo and redo descriptions", () {
    fakeAsync((async) {
      final String secondId = opId(2);
      final Operation undo = testOperation(0, now: now, description: 'undo: restore to operation $secondId');
      final Operation redo = testOperation(0, now: now, description: 'redo: restore to operation ${opId(1)}');
      final String thirdId = opId(3);
      final Operation undoBelow = testOperation(1, now: now, description: 'undo: restore to operation $thirdId');
      final List<Operation> fourOperations = log(4);
      final source = FakeTimelineSource(<Operation>[undo, ...fourOperations.skip(1)]);
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.undoTarget(undo).id, secondId);
      expect(model.redoTarget(undo)?.id, opId(1), reason: "the undo's parent");
      final Operation plain = model.operations[1];
      expect(model.undoTarget(plain), same(plain));
      expect(model.redoTarget(plain), isNull, reason: 'nothing to redo');

      source
        ..operations = <Operation>[redo, undoBelow, ...fourOperations.skip(2)]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.redoTarget(redo)?.id, secondId, reason: 'a redo is followed to the undo it restored to');
      final Operation unknown = testOperation(0, now: now, description: 'undo: restore to operation ${opId(99)}');
      expect(model.undoTarget(unknown), same(unknown), reason: 'a target not shown falls back to the head');

      // redo.rs: an undo whose parent is a redo-operation restores the redo's original operation.
      final Operation undoOfRedo = testOperation(0, now: now, description: 'undo: restore to operation $secondId');
      final Operation redoBelow = testOperation(1, now: now, description: 'redo: restore to operation $thirdId');
      source
        ..operations = <Operation>[undoOfRedo, redoBelow, ...log(5).skip(2)]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.redoTarget(undoOfRedo)?.id, thirdId, reason: "the redo parent's original operation");
      expect(
        GraphLoggedOperation.of(testOperation(0, now: now, description: 'line one\nline two')).command,
        'line one',
      );
      model.dispose();
    });
  });

  test('an undo head whose target lies beyond the page: the target and its parent are read once by id', () {
    fakeAsync((async) {
      final Operation undo = testOperation(0, now: now, description: 'undo: restore to operation ${opId(60)}');
      final source = FakeTimelineSource(<Operation>[undo, ...log(70).skip(1)]);
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.operations, hasLength(50));
      expect(model.undoTarget(undo).id, opId(60), reason: 'jj undo takes back what the undo restored to');
      expect(source.reads, <String>[opId(60), opId(61)]);
      expect(model.headOnRoot, isFalse);
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(source.reads, hasLength(2), reason: 'once per head');

      // The target sits on the root, beyond the page: the kept root-parent guard applies to it.
      source
        ..operations = <Operation>[undo, ...log(60).skip(1), testOperation(60, now: now, parent: rootOpId), testRoot()]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.headOnRoot, isFalse, reason: 'the same head is not read again');
      // Its parent is the operation below it, as in jj's log.
      final Operation undoAgain = testOperation(
        100,
        now: now,
        parent: opId(1),
        description: 'undo: restore to operation ${opId(60)}',
      );
      source
        ..operations = <Operation>[undoAgain, ...source.operations.skip(1)]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.undoTarget(undoAgain).id, opId(60));
      expect(model.headOnRoot, isTrue);
      model.dispose();
    });
  });

  test('an undo head whose target is loaded but whose parent, the root, is not: only the parent is read', () {
    fakeAsync((async) {
      final Operation undo = testOperation(0, now: now, description: 'undo: restore to operation ${opId(49)}');
      final source = FakeTimelineSource(<Operation>[
        undo,
        ...log(49).skip(1),
        testOperation(49, now: now, parent: rootOpId),
        testRoot(),
      ]);
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.operations.last.id, opId(49), reason: 'the target is the last loaded row');
      expect(source.reads, <String>[rootOpId]);
      expect(model.headOnRoot, isTrue, reason: "the undo's target sits on the root");
      model.dispose();
    });
  });

  test('a read beyond the page that lands after dispose notifies nobody', () {
    fakeAsync((async) {
      final Operation undo = testOperation(0, now: now, description: 'undo: restore to operation ${opId(60)}');
      final page = Completer<void>();
      final source = FakeTimelineSource(<Operation>[undo, ...log(70).skip(1)])..gate = page;
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      final read = Completer<void>();
      source.gate = read;
      page.complete();
      async.flushMicrotasks();
      expect(source.reads, <String>[opId(60)], reason: 'the read by id waits');
      model.dispose();
      read.complete();
      async.flushMicrotasks();
    });
  });

  test('a failed read of the target beyond the page keeps the head as the fallback', () {
    fakeAsync((async) {
      final Operation undo = testOperation(0, now: now, description: 'undo: restore to operation ${opId(60)}');
      final source = _ThrowingSource(<Operation>[undo, ...log(70).skip(1)])..failReads = true;
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.undoTarget(undo), same(undo));
      expect(model.error, isNull, reason: 'the rows read fine');
      model.dispose();
    });
  });

  test('a failed read of the parent keeps nothing of the target; the next read of the log tries again', () {
    fakeAsync((async) {
      final Operation undo = testOperation(0, now: now, description: 'undo: restore to operation ${opId(60)}');
      final source = _ThrowingSource(<Operation>[
        undo,
        ...log(60).skip(1),
        testOperation(60, now: now, parent: rootOpId),
        testRoot(),
      ])..failIds.add(rootOpId);
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.undoTarget(undo), same(undo), reason: 'no partial read: the head stays the fallback');
      source
        ..failIds.clear()
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.undoTarget(undo).id, opId(60));
      expect(model.headOnRoot, isTrue, reason: 'read again, the parent is the root');
      model.dispose();
    });
  });

  test('headOnRoot: the head is the root, or its parent is', () {
    fakeAsync((async) {
      final Operation root = testRoot();
      final Operation secondOnRoot = testOperation(1, now: now, parent: rootOpId);
      final source = FakeTimelineSource(<Operation>[root]);
      final model = UndoTimelineModel(source, clock: () => now);
      async.flushMicrotasks();
      expect(model.headOnRoot, isTrue);
      source
        ..operations = <Operation>[testOperation(0, now: now, parent: rootOpId), root]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.headOnRoot, isTrue);
      source
        ..operations = <Operation>[
          testOperation(0, now: now),
          secondOnRoot,
          root,
        ]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.headOnRoot, isFalse);

      // An undo head: jj undo takes back its target, so the guard looks at the target (undo.rs).
      source
        ..operations = <Operation>[
          testOperation(0, now: now, description: 'undo: restore to operation ${opId(2)}'),
          testOperation(1, now: now),
          testOperation(2, now: now, parent: rootOpId),
          root,
        ]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.headOnRoot, isTrue, reason: "the undo's target sits on the root");
      source
        ..operations = <Operation>[
          testOperation(0, now: now, description: 'undo: restore to operation $rootOpId'),
          secondOnRoot,
          root,
        ]
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.headOnRoot, isTrue, reason: "the undo's target is the root");
      model.dispose();
    });
  });

  test('now ticks each minute; dispose cancels the tick and the event subscription', () {
    fakeAsync((async) {
      var clock = now;
      final source = FakeTimelineSource(log(1));
      final model = UndoTimelineModel(source, clock: () => clock);
      async.flushMicrotasks();
      var notified = 0;
      model.addListener(() => notified++);
      clock = now.add(const Duration(minutes: 1));
      async.elapse(const Duration(minutes: 1));
      expect(model.now, clock);
      expect(notified, 1);
      model.dispose();
      expect(async.pendingTimers, isEmpty);
      expect(source.listened, isFalse);
    });
  });

  test('the short id is 12 hex digits; the args tag is read', () {
    expect(shortOperationId(opId(0)), '1a2b3c4d5e6f');
    expect(operationArgs(testOperation(0, now: now, args: 'jj new')), 'jj new');
    expect(operationArgs(testOperation(0, now: now)), isNull);
  });
}

/// [FakeTimelineSource] whose read throws a [RepoHandleClosedError] while [fail] is set.
class _ThrowingSource extends FakeTimelineSource {
  _ThrowingSource(super.operations);

  /// The ids whose read is refused.
  final failIds = <String>{};

  var fail = false;

  /// While set, a read by id is refused.
  var failReads = false;

  @override
  Future<List<Operation>> opLog({required int limit}) {
    if (fail) {
      throw RepoHandleClosedError();
    }
    return super.opLog(limit: limit);
  }

  @override
  Future<Operation> operation(String id) {
    if (failReads || failIds.contains(id)) {
      throw const ZanshinFfiException('jj.io_error', 'disk full');
    }
    return super.operation(id);
  }
}
