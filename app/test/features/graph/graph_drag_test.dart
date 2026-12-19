// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show FlutterMemoryAllocations, ObjectCreated, ObjectDisposed, ObjectEvent;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart'
    show GraphCanvas, graphAutoScrollStep, graphAutoScrollZone;
import 'package:zanshin/src/features/graph/graph_card.dart' show GraphCardController;
import 'package:zanshin/src/features/graph/graph_drag.dart';
import 'package:zanshin/src/features/graph/graph_drop_menu.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLoad;
import 'package:zanshin/src/features/graph/graph_stack_card.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/render_graph_card.dart';
import 'package:zanshin/src/features/graph/render_graph_viewport.dart';
import 'package:zanshin/src/features/shell/graph_insets.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_layout.dart';
import 'package:zanshin/src/features/shell/shell_scope.dart';
import 'package:zanshin/src/features/window/window_zoom_box.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/immutable_refusal.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/recorded_fixture_layout.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

final _en = AppLocalizationsEn();

const _available = ActionOutcome(
  status: ActionStatus.available,
  refusal: null,
  combinedDescriptionNeeded: false,
  movesBackwards: false,
);
const _noOp = ActionOutcome(
  status: ActionStatus.noOp,
  refusal: null,
  combinedDescriptionNeeded: false,
  movesBackwards: false,
);
const _backwards = ActionOutcome(
  status: ActionStatus.available,
  refusal: null,
  combinedDescriptionNeeded: false,
  movesBackwards: true,
);
void main() {
  group('graphDropRows', () {
    test('only the eight rows, only Available, in the fixed order; commands with short ids, actions with keys', () {
      final GraphDropPreview p = graphDropRows(
        _source,
        targetKey: 'vruxwmqvzz',
        targetShort: 'vruxwmqv',
        actions: _changeRows(_available),
      );
      expect(p.rows.map((r) => r.kind), GraphDropKind.values.take(GraphDropKind.duplicate.index + 1));
      expect(p.rows.map((r) => r.group).toSet(), <GraphDropGroup>{
        GraphDropGroup.move,
        GraphDropGroup.place,
        GraphDropGroup.combine,
        GraphDropGroup.copy,
      });
      final GraphDropRow firstRow = p.rows.first;
      expect(firstRow.command, 'jj rebase -s kmnvxoqp -o vruxwmqv');
      final first = firstRow.action as GraphRebase;
      expect(first.source, <String>['kmnvxoqpzz']);
      expect(first.onto, <String>['vruxwmqvzz']);
      expect((p.rows[5].action as GraphNew).parents, <String>['vruxwmqvzz', 'kmnvxoqpzz']);
      expect(p.refusal, isNull);
    });

    test('NoOp and Refused rows drop out; with none Available the first refusal is the words', () {
      final GraphDropPreview some = graphDropRows(
        _source,
        targetKey: 't',
        targetShort: 't',
        actions: _changeRows(
          _noOp,
          except: <(DropVerb, int), ActionOutcome>{(DropVerb.duplicate, 0): _available},
        ),
      );
      expect(some.rows.map((r) => r.kind), <GraphDropKind>[GraphDropKind.duplicate]);
      final GraphDropPreview none = graphDropRows(
        _source,
        targetKey: 't',
        targetShort: 't',
        actions: _changeRows(
          _refused(immutableRefusal()),
          except: <(DropVerb, int), ActionOutcome>{(DropVerb.rebaseSource, 0): _noOp},
        ),
      );
      expect(none.rows, isEmpty);
      expect(none.refusal, 'Commit 1234567890ab is immutable');
      final GraphDropPreview coded = graphDropRows(
        _source,
        targetKey: 't',
        targetShort: 't',
        actions: _changeRows(_refused(const ActionRefusal('jj.no_working_copy', null))),
      );
      expect(coded.refusal, 'jj.no_working_copy');
    });

    test('⌥ makes Move only this change the default when it is there', () {
      final List<GraphDropRow> rows = graphDropRows(
        _source,
        targetKey: 't',
        targetShort: 't',
        actions: _changeRows(_available),
      ).rows;
      expect(graphDropDefault(rows, alt: false), 0);
      expect(rows[graphDropDefault(rows, alt: true)].command, 'jj rebase -r kmnvxoqp -o t');
      final List<GraphDropRow> without = rows.where((r) => r.kind != GraphDropKind.moveOnly).toList();
      expect(graphDropDefault(without, alt: true), 0);
    });

    test('a backwards bookmark row carries its note and no flag; a glob name is exact:', () {
      final GraphDropRow back = graphDropRows(
        const GraphBookmarkDrag('b-mark'),
        targetKey: 'tt',
        targetShort: 't',
        actions: _bookmarkRows(_backwards),
      ).rows.single;
      expect(back.backwards, isTrue);
      expect(back.command, 'jj bookmark move b-mark --to t');
      expect(back.label(_en), 'Move b-mark here');
      expect((back.action as GraphBookmarkMove).to, 'tt');
      final GraphDropRow glob = graphDropRows(
        const GraphBookmarkDrag('feat*'),
        targetKey: 't',
        targetShort: 't',
        actions: _bookmarkRows(_available),
      ).rows.single;
      expect(glob.command, '''jj bookmark move 'exact:"feat*"' --to t''');
    });

    test('test-fixtures/commands/drop-menu.txt holds every command the drop menu shows', () {
      const target = 'vruxwmqv';
      final List<GraphDropRow> change = graphDropRows(
        _source,
        targetKey: target,
        targetShort: target,
        actions: _changeRows(_available),
      ).rows;
      GraphDropRow bookmark(String name, String to, ActionOutcome outcome) => graphDropRows(
        GraphBookmarkDrag(name),
        targetKey: to,
        targetShort: to,
        actions: _bookmarkRows(outcome),
      ).rows.single;
      final commands = <String>[
        for (final GraphDropRow row in change) row.command,
        bookmark('b-mark', 'kmnvxoqp', _available).command,
        bookmark('b-mark', target, _backwards).command,
        bookmark('feat{x}', 'kmnvxoqp', _available).command,
      ];
      expect(commands, File('../test-fixtures/commands/drop-menu.txt').readAsLinesSync());
    });

    test('Story 10.27: a diff gets Move into, after and before; a refused one drops out; whole files run paths', () {
      final GraphDropPreview p = graphDropRows(
        _wholeDiff(),
        targetKey: 'vruxwmqvzz',
        targetShort: 'vruxwmqv',
        actions: _selectionRows(after: _refused(immutableRefusal())),
      );
      expect(p.rows.map((r) => r.kind), <GraphDropKind>[GraphDropKind.moveInto, GraphDropKind.newBefore]);
      expect(p.rows.map((r) => r.label(_en)), <String>['Move into this change', 'Into a new change before']);
      expect(p.rows.map((r) => r.short), <String>['squash', 'split -B']);
      expect(p.rows.map((r) => r.glyph), <String>[ZI.squashInto, ZI.insertBefore]);
      expect(p.refusal, isNull, reason: 'a refusal shows only when no row is left');
      expect(p.rows.first.command, 'jj squash --from kmnvxoqp --into vruxwmqv root-file:a.txt');
      final squash = p.rows.first.action as GraphSquash;
      expect(squash.from, <String>['kmnvxoqpzz']);
      expect(squash.into, 'vruxwmqvzz');
      expect(squash.paths, <String>['a.txt']);
      expect(squash.hunks, isNull);
      expect(squash.what, _wholeDiff().what);
      expect(p.rows.last.command, 'jj split -r kmnvxoqp -B vruxwmqv root-file:a.txt', reason: 'no -m');
      final split = p.rows.last.action as GraphSplit;
      expect(split.insertBefore, <String>['vruxwmqvzz']);
      expect(split.message, isNull);
      expect(p.rows.every((r) => !r.combine), isTrue);

      final GraphDropPreview after = graphDropRows(
        _wholeDiff(),
        targetKey: 't',
        targetShort: 't',
        actions: _selectionRows(
          squash: _noOp,
          before: _refused(immutableRefusal(commitId: '0' * 40)),
        ),
      );
      expect(after.rows.single.command, 'jj split -r kmnvxoqp -A t root-file:a.txt');
      final GraphDropPreview none = graphDropRows(
        _wholeDiff(),
        targetKey: 't',
        targetShort: 't',
        actions: _selectionRows(squash: _refused(immutableRefusal()), after: _noOp, before: _noOp),
      );
      expect(none.rows, isEmpty);
      expect(none.refusal, 'Commit 1234567890ab is immutable');
    });

    test('Story 10.27: a partial pick runs -i with the selection; only a whole Move into combines', () {
      const combines = ActionOutcome(
        status: ActionStatus.available,
        refusal: null,
        combinedDescriptionNeeded: true,
        movesBackwards: false,
      );
      final GraphDropPreview partial = graphDropRows(
        _partialDiff,
        targetKey: 'tt',
        targetShort: 't',
        actions: _selectionRows(squash: combines),
      );
      expect(partial.rows.map((r) => r.command), <String>[
        'jj squash -i --from kmnvxoqp --into t',
        'jj split -r kmnvxoqp -A t -i',
        'jj split -r kmnvxoqp -B t -i',
      ]);
      final squash = partial.rows.first.action as GraphSquash;
      expect(squash.paths, isEmpty);
      expect(squash.hunks?.left, <String>['p0']);
      expect(squash.hunks?.files.map((f) => (f.path, f.whole, f.hunks)), <(String, bool, List<HunkKey>)>[
        ('a.txt', true, const <HunkKey>[]),
        ('b.txt', false, const <HunkKey>[_k2]),
      ]);
      expect(partial.rows.first.combine, isFalse, reason: 'a partial pick never empties its source');
      final GraphDropPreview whole = graphDropRows(
        _wholeDiff(),
        targetKey: 'tt',
        targetShort: 't',
        actions: _selectionRows(squash: combines),
      );
      expect(whole.rows.first.combine, isTrue);
      expect(_partialDiff.source, isA<SelectionDropSource>());
      expect((_partialDiff.source as SelectionDropSource).paths, <String>['a.txt', 'b.txt']);
    });

    test('Story 10.27: the label names one file, N files, a part of x, N parts of x or N parts from M files', () {
      String label(int files, int hunks, {bool whole = true, String? name}) =>
          graphDiffLabel(_en, GraphDiffWhat(files: files, hunks: hunks, whole: whole, name: name));
      expect(label(1, 3, name: 'a.txt'), 'a.txt');
      expect(label(3, 7), '3 files');
      expect(label(1, 1, whole: false, name: 'a.txt'), 'a part of a.txt');
      expect(label(1, 2, whole: false, name: 'a.txt'), '2 parts of a.txt');
      expect(label(2, 4, whole: false), '4 parts from 2 files');
    });

    test('bookmarks with @ or a remote never drag', () {
      expect(graphBookmarkDraggable('main'), isTrue);
      expect(graphBookmarkDraggable('main', remote: 'origin'), isFalse);
      expect(graphBookmarkDraggable('a@b'), isFalse);
    });
  });

  group('the drop menu geometry', () {
    final List<GraphDropRow> rows = graphDropRows(
      _source,
      targetKey: 't',
      targetShort: 't',
      actions: _changeRows(_available),
    ).rows;

    test('below: the footer first, then top-down with hairlines between groups; above: bottom-up, the footer last', () {
      final ({Size size, List<Rect> rows, Rect footer}) below = graphDropMenuGeometry(rows, above: false, rowStep: 0);
      final Rect belowFirst = below.rows.first;
      expect(belowFirst.top, lessThan(below.rows[1].top));
      expect(below.rows[2].top - below.rows[1].bottom, greaterThan(below.rows[1].top - belowFirst.bottom));
      expect(below.footer.bottom, lessThanOrEqualTo(belowFirst.top), reason: 'the footer on the card side');
      final ({Size size, List<Rect> rows, Rect footer}) above = graphDropMenuGeometry(rows, above: true, rowStep: 0);
      final Rect aboveFirst = above.rows.first;
      expect(aboveFirst.top, greaterThan(above.rows[1].top), reason: 'the default row nearest the card below');
      expect(above.footer.top, greaterThanOrEqualTo(aboveFirst.bottom), reason: 'the footer on the card side');
      expect(above.size, below.size);
      final ({Size size, List<Rect> rows, Rect footer}) comfy = graphDropMenuGeometry(rows, above: false, rowStep: 6);
      expect(comfy.rows.first.height, belowFirst.height + 6, reason: 'a row gains the density step');
    });

    test('12 px above the card when it fits under the area top, else below; centred and clamped', () {
      const area = Rect.fromLTWH(0, 60, 800, 600);
      const size = Size(graphDropMenuWidth, 200);
      final ({Offset topLeft, bool above}) up = graphDropMenuPlacement(
        const Rect.fromLTWH(300, 400, 240, 62),
        size,
        area,
      );
      expect(up.above, isTrue);
      expect(up.topLeft.dy, 400 - graphDropMenuGap - 200);
      expect(up.topLeft.dx, 420 - graphDropMenuWidth / 2);
      final ({Offset topLeft, bool above}) down = graphDropMenuPlacement(
        const Rect.fromLTWH(0, 100, 240, 62),
        size,
        area,
      );
      expect(down.above, isFalse);
      expect(down.topLeft.dy, 162 + graphDropMenuGap);
      expect(down.topLeft.dx, 0, reason: 'clamped into the area');
      // A tall menu below a card near the bottom stays inside the area, never above its top.
      final ({Offset topLeft, bool above}) low = graphDropMenuPlacement(
        const Rect.fromLTWH(0, 100, 240, 62),
        const Size(graphDropMenuWidth, 560),
        area,
      );
      expect(low.above, isFalse);
      expect(low.topLeft.dy, area.bottom - 560);
      final ({Offset topLeft, bool above}) huge = graphDropMenuPlacement(
        const Rect.fromLTWH(0, 100, 240, 62),
        const Size(graphDropMenuWidth, 700),
        area,
      );
      expect(huge.topLeft.dy, area.top);
    });
  });

  test('auto-scroll: ceil((56 − d) / 4) px per frame inside the zone, up to 24 px outside, else 0', () {
    expect(graphAutoScrollStep(0, 1000, 500), 0);
    expect(graphAutoScrollStep(0, 1000, 0), -14);
    expect(graphAutoScrollStep(0, 1000, 50), -2);
    expect(graphAutoScrollStep(0, 1000, -24), -20);
    expect(graphAutoScrollStep(0, 1000, -25), 0);
    expect(graphAutoScrollStep(0, 1000, 990), 12);
  });

  group('GraphDrag', () {
    setUpIconRegistry();
    late _Drops drops;
    late _Ran ran;
    late GraphDrag drag;
    var op = 'op1';

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      drops = _Drops();
      ran = _Ran();
      op = 'op1';
      drag = GraphDrag()
        ..drops = drops
        ..operationId = (() => op)
        ..run = ran.call;
    });
    tearDown(() => drag.dispose());

    test('debounced 60 ms after the target changes, one query in flight, cached per target and operation', () {
      fakeAsync((async) {
        drops.hold = true;
        drag
          ..start(_source, Offset.zero)
          ..hover('t1');
        async.elapse(const Duration(milliseconds: 59));
        expect(drops.calls, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        final Matcher oneCall = hasLength(1);
        final Matcher twoCalls = hasLength(2);
        final DropActions available = _changeRows(_available);
        expect(drops.calls, oneCall);
        expect(drops.calls.single.$2.map((l) => '${l.onto} ${l.insertAfter} ${l.insertBefore}'), <String>[
          '[t1] [] []',
          '[] [t1] []',
          '[] [] [t1]',
        ]);
        drag.hover('t2');
        async.elapse(const Duration(milliseconds: 100));
        expect(drops.calls, oneCall, reason: 'one in flight');
        drops.held.single.complete(available);
        async.flushMicrotasks();
        expect(drops.calls, twoCalls, reason: 't2 goes next');
        drops.held.last.complete(available);
        async.flushMicrotasks();
        expect(drag.highlightedTarget, 't2');
        drag.hover('t1');
        expect(drag.highlightedTarget, 't1', reason: 'cached');
        async.elapse(const Duration(seconds: 1));
        expect(drops.calls, twoCalls);
        op = 'op2';
        drag.hover('t2');
        expect(drag.rows, isNull, reason: 'a new operation clears the cache');
      });
    });

    for (final (String name, GraphDragPayload payload, DropActions rows, String command)
        in <(String, GraphDragPayload, DropActions, String)>[
          ('change', _source, _changeRows(_available), 'jj rebase -s kmnvxoqpzz -o t'),
          ('bookmark', const GraphBookmarkDrag('b-mark'), _bookmarkRows(_available), 'jj bookmark move b-mark --to t'),
        ]) {
      test('a $name released before its target is highlighted runs nothing, also later; from then on its default', () {
        fakeAsync((async) {
          drops.hold = true;
          drag
            ..start(payload, Offset.zero)
            ..hover('t');
          async.elapse(graphDropDebounce);
          expect(drag.highlightedTarget, isNull);
          unawaited(drag.drop());
          expect(drag.payload, isNull);
          drops.held.single.complete(rows);
          async.elapse(const Duration(seconds: 1));
          expect(ran.ran, isEmpty);
          drag
            ..start(payload, Offset.zero)
            ..hover('t');
          expect(drag.highlightedTarget, 't', reason: 'the late answer was cached');
          expect(drag.menuOpen, isFalse);
          unawaited(drag.drop());
          async.flushMicrotasks();
          expect(ran.ran.single.$1.command, command);
        });
      });
    }

    test('a change released on the card with the menu open runs the default row', () {
      fakeAsync((async) {
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce + graphDropMenuDelay);
        expect(drag.menuOpen, isTrue);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran.single.$1.command, 'jj rebase -s kmnvxoqpzz -o t', reason: 'released on the card');
      });
    });

    test('Story 10.27: a diff released before the menu runs Move into; the menu arms as for a change', () {
      fakeAsync((async) {
        drops.answer = (_, _) => _selectionRows();
        drag
          ..start(_wholeDiff(), Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drag.highlightedRow?.kind, GraphDropKind.moveInto);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran.single.$1.command, 'jj squash --from kmnvxoqpzz --into t root-file:a.txt');
        expect(ran.ran.single.$2, isNull, reason: 'no card glides');
        drag
          ..start(_wholeDiff(), Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce + graphDropMenuDelay);
        expect(drag.menuOpen, isTrue);
        drag.hover('t', menuRow: 2);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran.last.$1.command, 'jj split -r kmnvxoqpzz -B t root-file:a.txt');
      });
    });

    test('Story 10.27: a combine row goes to combine with its command; run is not called', () {
      fakeAsync((async) {
        final combined = <(GraphSquash, String)>[];
        drag.combine = (squash, command) async => combined.add((squash, command));
        drops.answer = (_, _) => _selectionRows(
          squash: const ActionOutcome(
            status: ActionStatus.available,
            refusal: null,
            combinedDescriptionNeeded: true,
            movesBackwards: false,
          ),
        );
        drag
          ..shortOf = ((key) => key.substring(0, 1))
          ..start(_wholeDiff(), Offset.zero)
          ..hover('tt');
        async.elapse(graphDropDebounce);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran, isEmpty);
        expect(combined.single.$1.into, 'tt');
        expect(combined.single.$2, 'jj squash --from kmnvxoqp --into t root-file:a.txt');
        expect(drag.holding, isFalse);
      });
    });

    test('Story 10.27: a combine row with no combine set runs its squash', () {
      fakeAsync((async) {
        drops.answer = (_, _) => _selectionRows(
          squash: const ActionOutcome(
            status: ActionStatus.available,
            refusal: null,
            combinedDescriptionNeeded: true,
            movesBackwards: false,
          ),
        );
        drag
          ..start(_wholeDiff(), Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drag.highlightedRow?.combine, isTrue);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran.single.$1.command, 'jj squash --from kmnvxoqpzz --into t root-file:a.txt');
      });
    });

    test('the menu opens after 260 ms on a target with rows; a release on a row runs that row', () {
      fakeAsync((async) {
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drag.highlightedRow?.kind, GraphDropKind.moveHere);
        async.elapse(const Duration(milliseconds: 259));
        expect(drag.menuOpen, isFalse);
        async.elapse(const Duration(milliseconds: 1));
        expect(drag.menuOpen, isTrue);
        drag.hover('t', menuRow: 3);
        expect(drag.highlight, 3);
        expect(drag.target, 't', reason: 'the pointer over the menu keeps the target');
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran.single.$1.command, 'jj rebase -r kmnvxoqpzz -B t', reason: 'the action runs on the keys');
        expect(drag.holding, isFalse);
      });
    });

    test('a release without rows, on nothing or before they arrived cancels; nothing runs', () {
      fakeAsync((async) {
        drops.answer = (_, _) => _changeRows(_noOp);
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drag.highlightedTarget, isNull);
        unawaited(drag.drop());
        async.flushMicrotasks();
        drag
          ..start(_source, Offset.zero)
          ..hover('t2');
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran, isEmpty);
        expect(drag.payload, isNull);
      });
    });

    for (final (String name, ActionOutcome outcome, String command) in <(String, ActionOutcome, String)>[
      ('forward', _available, 'jj bookmark move b-mark --to t'),
      ('backwards', _backwards, 'jj bookmark move b-mark --to t'),
    ]) {
      test('a bookmark drag never opens the menu; a $name release runs its row', () {
        fakeAsync((async) {
          drops.answer = (_, _) => _bookmarkRows(outcome);
          drag
            ..start(const GraphBookmarkDrag('b-mark'), Offset.zero)
            ..hover('t');
          async.elapse(graphDropDebounce + const Duration(seconds: 1));
          expect(drag.highlightedTarget, 't');
          expect(drag.menuOpen, isFalse);
          unawaited(drag.drop());
          async.flushMicrotasks();
          expect(ran.ran.single.$1.command, command);
          expect(drag.menuOpen, isFalse);
        });
      });
    }

    test('holding lasts until the verb finished; the ghost stays at the drop point meanwhile', () {
      fakeAsync((async) {
        ran.gate = Completer<GraphActionResult>();
        drag
          ..start(_source, const Offset(10, 10))
          ..hover('t');
        async.elapse(graphDropDebounce + graphDropMenuDelay);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(drag.holding && drag.running, isTrue);
        expect(drag.ghost, _source);
        expect(drag.dropPoint, const Offset(10, 10));
        ran.gate!.complete(const GraphActionDisabled(GraphDisabledReason.busy));
        async.flushMicrotasks();
        expect(drag.holding, isFalse);
        expect(drag.ghost, isNull);
      });
    });

    test('a new drag whose first query found the old drag\'s in flight is queried when that one returns', () {
      fakeAsync((async) {
        drops.hold = true;
        drag
          ..start(_source, Offset.zero)
          ..hover('t1');
        async.elapse(graphDropDebounce);
        drag
          ..cancel()
          ..start(const GraphBookmarkDrag('b-mark'), Offset.zero)
          ..hover('t2');
        async.elapse(graphDropDebounce);
        expect(drops.calls, hasLength(1));
        drops.held.single.complete(_changeRows(_available));
        async.flushMicrotasks();
        expect(drops.calls, hasLength(2));
        expect(drops.calls.last.$1, isA<BookmarkDropSource>());
        drops.held.last.complete(_bookmarkRows(_available));
        async.flushMicrotasks();
        expect(drag.highlightedTarget, 't2');
      });
    });

    test('a preview answered for an older operation is not shown; the target is queried again', () {
      fakeAsync((async) {
        drops.hold = true;
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        op = 'op2';
        final DropActions available = _changeRows(_available);
        drops.held.single.complete(available);
        async.flushMicrotasks();
        expect(drag.rows, isNull);
        expect(drag.highlightedTarget, isNull);
        async.elapse(graphDropDebounce);
        expect(drops.calls, hasLength(2));
        drops.held.last.complete(available);
        async.flushMicrotasks();
        expect(drag.highlightedTarget, 't');
      });
    });

    test('any error of the preview is a failed preview', () {
      fakeAsync((async) {
        drops.answer = (_, _) => throw StateError('boom');
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drag.rows, isEmpty);
        expect(drag.highlightedTarget, isNull);
      });
    });

    test('a failed preview leaves the target un-highlighted', () {
      fakeAsync((async) {
        drops.answer = (_, _) => throw const ZanshinFfiException('jj.io_error');
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drag.highlightedTarget, isNull);
        expect(drag.refusal, isNull);
      });
    });

    test('a backwards bookmark does not drop while it is unknown what a push takes along', () {
      fakeAsync((async) {
        var warned = 0;
        drops
          ..answer = ((_, _) => _bookmarkRows(_backwards))
          ..pushError = const ZanshinFfiException('jj.io_error');
        drag
          ..onBackwards = (() => warned++)
          ..start(const GraphBookmarkDrag('b-mark'), Offset.zero)
          ..hover('t');
        async.elapse(graphDropDebounce);
        expect(drops.pushes, <(String, String)>[('b-mark', 't')]);
        expect(drag.highlightedTarget, isNull);
        unawaited(drag.drop());
        async.flushMicrotasks();
        expect(ran.ran, isEmpty);
        expect(warned, 0);
      });
    });

    testWidgets('⌥ switches the default live; ↑/↓ move the highlight; Esc cancels', (tester) async {
      drag
        ..start(_source, Offset.zero)
        ..hover('t');
      await tester.pump(graphDropDebounce);
      await tester.pump();
      final GraphDropKind? atStart = drag.highlightedRow?.kind;
      expect(atStart, GraphDropKind.moveHere);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      final GraphDropKind? withAlt = drag.highlightedRow?.kind;
      expect(withAlt, GraphDropKind.moveOnly);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      final GraphDropKind? altReleased = drag.highlightedRow?.kind;
      expect(altReleased, GraphDropKind.moveHere);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      final GraphDropKind? twoDown = drag.highlightedRow?.kind;
      expect(twoDown, GraphDropKind.insertAfter);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(drag.payload, isNull);
      expect(ran.ran, isEmpty);
    });

    for (final altAtOpen in <bool>[false, true]) {
      testWidgets('the menu opened ${altAtOpen ? 'with' : 'without'} ⌥ keeps its row when ⌥ changes', (tester) async {
        if (altAtOpen) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        }
        drag
          ..start(_source, Offset.zero)
          ..hover('t');
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        expect(drag.menuOpen, isTrue);
        final GraphDropKind opened = altAtOpen ? GraphDropKind.moveOnly : GraphDropKind.moveHere;
        final GraphDropKind? atOpen = drag.highlightedRow?.kind;
        expect(atOpen, opened);
        if (altAtOpen) {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        } else {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        }
        expect(drag.alt, !altAtOpen);
        final GraphDropKind? altChanged = drag.highlightedRow?.kind;
        expect(altChanged, opened);
        if (!altAtOpen) {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        }
        drag.cancel();
      });
    }

    testWidgets('the drop menu enters like the command menus: --dur-menu, glide, from scale .97', (tester) async {
      final List<GraphDropRow> rows = graphDropRows(
        _source,
        targetKey: 't',
        targetShort: 't',
        actions: _changeRows(_available),
      ).rows;
      await tester.pumpWidget(shellHost(Center(child: GraphDropMenu(rows: rows, highlight: 0, above: false))));
      double scale() => tester
          .widget<Transform>(find.descendant(of: find.byType(GraphDropMenu), matching: find.byType(Transform)).first)
          .transform
          .entry(0, 0);
      const ZsMotion motion = ZsMotion.full;
      final Duration half = motion.durMenu ~/ 2;
      await tester.pump(half);
      final double t = half.inMicroseconds / motion.durMenu.inMicroseconds;
      final double halfway = scale();
      expect(halfway, closeTo(1 - .03 * (1 - motion.easeGlide.transform(t)), 1e-6));
      await tester.pump(motion.durMenu);
      final double entered = scale();
      expect(entered, 1);
    });
  });

  test('the view model holds reloads while a drag runs and applies one after it', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final model = GraphViewModel()..init(source, drops: _Drops());
      async.flushMicrotasks();
      final Matcher oneRequest = hasLength(1);
      expect(source.requests, oneRequest);
      model.drag.start(_source, Offset.zero);
      for (var i = 0; i < 3; i++) {
        source.emit(const OpHeadsChangedEvent(0, <String>[]));
        async.flushMicrotasks();
      }
      expect(source.requests, oneRequest);
      model.drag.cancel();
      async.flushMicrotasks();
      expect(source.requests, hasLength(2), reason: 'one held reload');
      model.dispose();
    });
  });

  test('an op-heads event during a drag makes the next hover query again, though the reload is held', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final drops = _Drops();
      final model = GraphViewModel()..init(source, drops: drops);
      async.flushMicrotasks();
      model.drag
        ..start(_source, Offset.zero)
        ..hover('b');
      async.elapse(graphDropDebounce);
      model.drag.hover('c');
      async.elapse(graphDropDebounce);
      model.drag.hover('b');
      async.elapse(graphDropDebounce);
      expect(drops.calls, hasLength(2), reason: 'b came from the cache');
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      model.drag.hover('c');
      async.elapse(graphDropDebounce);
      expect(drops.calls, hasLength(3), reason: 'a new operation: c is queried again');
      expect(source.requests, hasLength(1), reason: 'the reload is held');
      model.dispose();
    });
  });

  test("an op-heads event while the pointer rests on a previewed target queries that target's preview again", () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final drops = _Drops();
      final model = GraphViewModel()..init(source, drops: drops);
      async.flushMicrotasks();
      model.drag
        ..start(_source, Offset.zero)
        ..hover('b');
      async.elapse(graphDropDebounce);
      expect(model.drag.highlightedTarget, 'b');
      expect(drops.calls, hasLength(1));
      drops.answer = (_, _) => _changeRows(_noOp);
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.drag.rows, isNull, reason: "the old operation's rows are gone");
      async.elapse(graphDropDebounce);
      expect(drops.calls, hasLength(2), reason: 'b is queried again without a new hover');
      expect(model.drag.target, 'b');
      expect(model.drag.highlightedTarget, isNull, reason: "the new operation's rows");
      model.dispose();
    });
  });

  test('an op-heads event closes the menu open on the target; it opens again with the rows of the new operation', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final drops = _Drops();
      final model = GraphViewModel()..init(source, drops: drops);
      async.flushMicrotasks();
      model.drag
        ..start(_source, Offset.zero)
        ..hover('b');
      async.elapse(graphDropDebounce + graphDropMenuDelay);
      expect(model.drag.menuOpen, isTrue);
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      expect(model.drag.menuOpen, isFalse, reason: 'its rows answered for the old operation');
      async.elapse(graphDropDebounce + graphDropMenuDelay);
      expect(drops.calls, hasLength(2));
      expect(model.drag.menuOpen, isTrue);
      model.dispose();
    });
  });

  test('a query answered for an old operation leaves no second timer: the next target waits out its debounce', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final drops = _Drops()..hold = true;
      final model = GraphViewModel()..init(source, drops: drops);
      async.flushMicrotasks();
      model.drag
        ..start(_source, Offset.zero)
        ..hover('b');
      async.elapse(graphDropDebounce);
      expect(drops.calls, hasLength(1), reason: "b's query is in flight");
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      drops.hold = false;
      drops.held.single.complete(_changeRows(_available));
      async.flushMicrotasks();
      final Duration half = graphDropDebounce ~/ 2;
      async.elapse(half);
      model.drag.hover('c');
      async.elapse(half + const Duration(milliseconds: 1));
      expect(drops.calls, hasLength(1), reason: 'c waits out its own debounce');
      async.elapse(half);
      expect(drops.calls, hasLength(2));
      expect(drops.calls.last.$2.first.onto, <String>['c']);
      model.dispose();
    });
  });

  test('a layout in flight at the drag start lands only after the drop and its verb', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      async.flushMicrotasks();
      final GraphLayout? before = model.layout;
      source
        ..hold = true
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      model.drag
        ..start(_source, Offset.zero)
        ..hover('c');
      source.held.single.complete(GraphLoad(keysLayout(<String>['x', 'a', 'b', 'c'], at: 'a')));
      async.elapse(graphDropDebounce + graphDropMenuDelay);
      expect(model.layout, same(before), reason: 'held while the drag runs');
      unawaited(model.drag.drop());
      async.flushMicrotasks();
      expect(model.layout, same(before));
      expect(source.requests, hasLength(3), reason: 'one reload after the verb');
      final RecordedGraphLayout after = keysLayout(<String>['y', 'a', 'b', 'c'], at: 'a');
      source.held.last.complete(GraphLoad(after));
      async.flushMicrotasks();
      expect(model.layout, same(after));
      model.dispose();
    });
  });

  test('after a drop the held reload runs once, when the verb finished', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      async.flushMicrotasks();
      model.drag
        ..start(_source, Offset.zero)
        ..hover('c');
      async.elapse(graphDropDebounce);
      source.emit(const OpHeadsChangedEvent(0, <String>[]));
      async.flushMicrotasks();
      unawaited(model.drag.drop());
      async
        ..flushMicrotasks()
        ..elapse(const Duration(seconds: 1));
      expect(source.requests, hasLength(2), reason: 'exactly one reload after the verb');
      model.dispose();
    });
  });

  test('a rebase anchors on T and flashes S, a duplicate reveals its born change; the selection stays', () {
    fakeAsync((async) {
      final source = ScriptedGraphSource();
      final actions = _Actions();
      final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
      async.flushMicrotasks();
      model.select('b');
      unawaited(model.run(const GraphRebase(source: <String>['a'], onto: <String>['c'])));
      async.flushMicrotasks();
      final GraphOutcome? afterRebase = model.outcome.value;
      expect(afterRebase?.anchor, 'c');
      expect(afterRebase?.flash, <String>['a']);
      expect(model.selected, 'b');
      actions.born = const <String>['d'];
      source.respond = (_) => keysLayout(<String>['d', 'a', 'b', 'c'], at: 'a');
      unawaited(model.run(const GraphDuplicate(revisions: <String>['a'], onto: <String>['c'])));
      async.flushMicrotasks();
      final GraphOutcome? afterDuplicate = model.outcome.value;
      expect(afterDuplicate?.anchor, 'c');
      expect(model.selected, 'b');
      expect(model.reveal?.key, 'd');
      model.dispose();
    });
  });

  group('in the graph', () {
    setUpIconRegistry();

    testWidgets('a card released on another with the menu open runs the default row; no command before it; no click', (
      tester,
    ) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
      final drops = _Drops();
      final actions = _Actions();
      final model = GraphViewModel()..init(source, actions: actions, drops: drops);
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      // The verb's operation moves a below c.
      source.respond = (_) => _opLayout(<String>['b', 'c', 'a'], 'op2');

      Offset centre(String key) => _centre(tester, key);

      final GraphDrag drag = model.drag;
      final Finder hint = find.text(_en.dragHintChange);
      final Offset from = centre('a');
      final Offset to = centre('c');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveBy(const Offset(3, 3));
      await tester.pump();
      expect(drag.active, isFalse, reason: 'within the 5 px threshold');
      await mouse.moveTo(Offset.lerp(from, to, .5)!);
      await tester.pump();
      expect(drag.active, isTrue);
      expect(hint, findsOneWidget);
      await mouse.moveTo(to);
      await tester.pump(graphDropDebounce);
      await tester.pump();
      expect(_dropTarget(tester), 'c', reason: 'the target shows its drop look');
      expect(find.text('jj rebase -s a -o c'), findsNothing, reason: 'no command before the menu');
      expect(hint, findsOneWidget);
      await tester.pump(graphDropMenuDelay);
      await tester.pump(const Duration(milliseconds: 300));
      expect(drag.menuOpen, isTrue);
      final RenderGraphViewport viewport = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      final GraphLayout dragged = model.layout!;
      expect(viewport.opacityOf!(dragged.indexOfKey('a')!), graphDragSourceOpacity, reason: 'the source dims');
      expect(viewport.opacityOf!(dragged.indexOfKey('c')!), 1);
      final GraphCardController cardsDragging = _cards(tester);
      expect(cardsDragging.hoverEnabled, isFalse, reason: 'no hover under a drag');
      await mouse.up();
      await tester.pumpAndSettle();
      expect(_dropTarget(tester), isNull);
      expect(
        viewport.opacityOf?.call(model.layout!.indexOfKey('a')!) ?? 1,
        1,
        reason: 'the source no longer dims after the drop',
      );
      final GraphCardController cardsDropped = _cards(tester);
      expect(cardsDropped.hoverEnabled, isTrue);
      expect(actions.ran.single.command, 'jj rebase -s a -o c');
      expect(model.selected, isNull, reason: 'the drag swallowed the click');
      expect(find.byType(ZsDragGhost), findsNothing);
      expect(model.transition?.dropped?.key, 'a', reason: 'the landing glides a from the ghost');
      expect(model.transition?.dropped?.rect.isEmpty, isFalse);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    for (final (bool alt, String command) in <(bool, String)>[
      (false, 'jj rebase -s a -o c'),
      (true, 'jj rebase -r a -o c'),
    ]) {
      testWidgets('a card released as soon as its target lights up${alt ? ', ⌥ held,' : ''} runs $command', (
        tester,
      ) async {
        useShellWindow(tester);
        final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        source.respond = (_) => _opLayout(<String>['b', 'c', 'a'], 'op2');
        if (alt) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        }
        final Offset from = _centre(tester, 'a');
        final Offset to = _centre(tester, 'c');
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump();
        expect(_dropTarget(tester), 'c');
        expect(model.drag.menuOpen, isFalse);
        await mouse.up();
        await tester.pumpAndSettle();
        expect(actions.ran.map((action) => action.command), <String>[command]);
        expect(_dropTarget(tester), isNull);
        expect(find.byType(ZsDragGhost), findsNothing);
        if (alt) {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        }
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
    }

    for (final (String key, String short) in <(String, String)>[(_div, 'vvvvvvvv/1'), (_hid, 'hhhhhhhh/2')]) {
      // b descends from the commit-keyed card, so jj accepts moving it there.
      testWidgets('a card dropped on a card keyed by its commit id ($short) runs on its full key; the command shows '
          'its change id with /n', (tester) async {
        useShellWindow(tester);
        final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        final Offset from = _centre(tester, 'b');
        final Offset to = _centre(tester, key);
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await tester.pump();
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        await tester.pump(const Duration(milliseconds: 300));
        expect(model.drag.menuOpen, isTrue);
        expect(find.text('jj rebase -s b -o $short'), findsWidgets, reason: 'the default row shows the short id');
        await mouse.up();
        await tester.pumpAndSettle();
        expect(
          actions.ran.single,
          isA<GraphRebase>()
              .having((r) => r.source, 'source', <String>['b'])
              .having((r) => r.revisions, 'revisions', isEmpty)
              .having((r) => r.onto, 'onto', <String>[key])
              .having((r) => r.insertAfter, 'insertAfter', isEmpty)
              .having((r) => r.insertBefore, 'insertBefore', isEmpty),
        );
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
    }

    for (final (String key, String short) in <(String, String)>[(_div, 'vvvvvvvv/1'), (_hid, 'hhhhhhhh/2')]) {
      testWidgets('a dragged card keyed by its commit id ($short) runs on its full key; the command shows its change '
          'id with /n', (tester) async {
        useShellWindow(tester);
        final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
        final actions = _Actions();
        // b descends from the dragged card, so jj refuses to take the descendants along.
        final drops = _Drops()
          ..answer = (_, _) => _changeRows(
            _available,
            except: <(DropVerb, int), ActionOutcome>{
              (DropVerb.rebaseSource, 0): _refused(const ActionRefusal('jj.invalid_input', 'onto its descendant')),
            },
          );
        final model = GraphViewModel()..init(source, actions: actions, drops: drops);
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        final Offset from = _centre(tester, key);
        final Offset to = _centre(tester, 'b');
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await tester.pump();
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        await tester.pump(const Duration(milliseconds: 300));
        final Finder row = find.text('jj rebase -r $short -o b');
        expect(row, findsWidgets);
        await mouse.moveTo(tester.getCenter(row.last));
        await tester.pump();
        await mouse.up();
        await tester.pumpAndSettle();
        expect(
          actions.ran.single,
          isA<GraphRebase>().having((r) => r.revisions, 'revisions', <String>[key]).having(
            (r) => r.onto,
            'onto',
            <String>['b'],
          ),
        );
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
    }

    testWidgets("a card drag holds the shell's item drag until the drag is over", (tester) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      final shell = ShellController();
      addTearDown(shell.dispose);
      await tester.pumpWidget(
        shellHost(
          ShellScope(
            controller: shell,
            layout: const ShellLayout(
              panelWidth: 300,
              inspectorWidth: 460,
              collapsed: false,
              insets: GraphInsets(top: 0, left: 0, right: 0, bottom: 0, inspectorWidth: 0, minimapWidth: 0),
              panelMax: 440,
              inspectorMax: 720,
            ),
            child: GraphView(model: model),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(shell.itemDragging, isFalse);

      final GraphDrag drag = model.drag;
      final Offset from = _centre(tester, 'a');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(Offset.lerp(from, _centre(tester, 'c'), .5)!);
      await tester.pump();
      expect(drag.active, isTrue);
      expect(shell.itemDragging, isTrue, reason: 'the drag holds the shell');

      await mouse.moveTo(from);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(drag.active, isFalse);
      expect(shell.itemDragging, isFalse, reason: 'the drag released the shell');
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets("Story 10.27: a diff drag holds the shell's item drag until it ends", (tester) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      final shell = ShellController();
      addTearDown(shell.dispose);
      await tester.pumpWidget(
        shellHost(
          ShellScope(
            controller: shell,
            layout: const ShellLayout(
              panelWidth: 300,
              inspectorWidth: 460,
              collapsed: false,
              insets: GraphInsets(top: 0, left: 0, right: 0, bottom: 0, inspectorWidth: 0, minimapWidth: 0),
              panelMax: 440,
              inspectorMax: 720,
            ),
            child: GraphView(model: model),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(shell.itemDragging, isFalse);
      expect(model.drag.start(_wholeDiff(key: 'a'), _centre(tester, 'a')), isTrue);
      await tester.pump();
      expect(shell.itemDragging, isTrue, reason: 'the diff drag holds the shell');
      model.drag.cancel();
      await tester.pumpAndSettle();
      expect(shell.itemDragging, isFalse, reason: 'the drag released the shell');
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('under a window zoom the ghost sits at the pointer and the drop origin is the ghost in the viewport '
        '(Story 11.20)', (tester) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      await tester.pumpWidget(WindowZoomBox(scale: 1.25, child: shellHost(GraphView(model: model))));
      await tester.pumpAndSettle();
      source.respond = (_) => _opLayout(<String>['b', 'c', 'a'], 'op2');

      final Offset from = _centre(tester, 'a');
      final Offset to = _centre(tester, 'c');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(Offset.lerp(from, to, .5)!);
      await tester.pump();
      await mouse.moveTo(to);
      await tester.pump(graphDropDebounce);
      await tester.pump(graphDropMenuDelay);
      await tester.pump(const Duration(milliseconds: 300));
      expect(model.drag.menuOpen, isTrue);
      final ghost = model.drag.ghostKey.currentContext!.findRenderObject()! as RenderBox;
      final RenderGraphViewport viewport = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      // The ghost hangs off the pointer by its offset, scaled with everything else.
      final Offset ghostAt = ghost.localToGlobal(Offset.zero);
      expect(ghostAt.dx, greaterThan(to.dx));
      expect(ghostAt.dx - to.dx, lessThan(graphGhostOffset.dx * 1.25 + 30), reason: 'at the pointer, not at ÷ zoom');
      final expected = Rect.fromPoints(
        viewport.globalToLocal(ghost.localToGlobal(Offset.zero)),
        viewport.globalToLocal(ghost.localToGlobal(ghost.size.bottomRight(Offset.zero))),
      );
      expect(expected.size, within(distance: 1e-6, from: ghost.size), reason: 'viewport units are the ghost\'s');

      await mouse.up();
      await tester.pumpAndSettle();
      expect(model.transition?.dropped?.rect, within(distance: 1e-6, from: expected));
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('a rest opens the menu above a low card; a release on a row runs that row', (tester) async {
      useShellWindow(tester);
      final keys = <String>['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
      final source = ScriptedGraphSource(respond: (_) => keysLayout(keys, at: 'a'));
      final actions = _Actions();
      final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final GraphDrag drag = model.drag;
      final Offset from = _centre(tester, 'a');
      final Offset to = _centre(tester, 'h');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(Offset.lerp(from, to, .5)!);
      await tester.pump();
      await mouse.moveTo(to);
      await tester.pump(graphDropDebounce);
      await tester.pump(graphDropMenuDelay);
      await tester.pump(const Duration(milliseconds: 300));
      expect(drag.menuOpen, isTrue);
      expect(
        find.descendant(of: find.byType(ZsDragGhost), matching: find.text('jj rebase -s a -o h')),
        findsNothing,
        reason: 'the ghost hides its words while the menu is open',
      );
      final Finder row = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.identifier == 'graph-drop-insertBefore',
      );
      expect(tester.getCenter(row).dy, lessThan(to.dy), reason: 'above the card');
      final RenderGraphCard h = _card(tester, 'h');
      await mouse.moveTo(h.localToGlobal(h.cardRect.topCenter) - const Offset(0, graphDropMenuGap / 2));
      await tester.pump();
      expect(drag.menuOpen, isTrue, reason: 'the gap between card and menu keeps the target');
      await mouse.moveTo(tester.getCenter(row));
      await tester.pump();
      expect(drag.highlightedRow?.kind, GraphDropKind.insertBefore);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(actions.ran.single.command, 'jj rebase -r a -B h');
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('the pill drags its local bookmark; a remote ref, a tag pill and the root do not drag', (tester) async {
      useShellWindow(tester);
      final RecordedGraphLayout layout = handLayout(
        <(String, int, int)>[('a', 3, 0), ('b', 2, 0), ('c', 1, 0), ('r', 0, 0)],
        edges: <(int, int)>[(0, 1), (1, 2), (2, 3)],
        workingCopy: 0,
        root: 3,
        refs: <List<GraphRef>>[
          <GraphRef>[const GraphRef('main')],
          <GraphRef>[const GraphRef('feat', remote: 'origin')],
          const <GraphRef>[],
          const <GraphRef>[],
        ],
        tags: <List<GraphRef>>[
          <GraphRef>[const GraphRef('v1')],
          const <GraphRef>[],
          const <GraphRef>[],
          const <GraphRef>[],
        ],
      );
      final drops = _Drops()..answer = (_, _) => _bookmarkRows(_available);
      final source = ScriptedGraphSource(respond: (_) => layout);
      final actions = _Actions();
      final model = GraphViewModel()..init(source, actions: actions, drops: drops);
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      Offset pill(String key) {
        final RenderGraphCard card = _card(tester, key);
        final Rect legend = card.debugSlots.firstWhere((s) => s.kind == GraphCardSlot.legend).rect;
        return card.localToGlobal(legend.center);
      }

      Future<void> dragFrom(Offset from, Offset to) async {
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await tester.pump();
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump();
        await mouse.up();
        await tester.pumpAndSettle();
      }

      await dragFrom(pill('b'), _centre(tester, 'c'));
      expect(drops.calls, isEmpty, reason: 'a remote ref does not drag');
      final RenderGraphCard a = _card(tester, 'a');
      final Rect tagPill = a.debugSlots.firstWhere((s) => s.kind == GraphCardSlot.tagLegend).rect;
      await dragFrom(a.localToGlobal(tagPill.center), _centre(tester, 'c'));
      expect(drops.calls, isEmpty, reason: 'a tag does not drag');
      await dragFrom(_centre(tester, 'r'), _centre(tester, 'c'));
      expect(drops.calls, isEmpty, reason: 'the root does not drag');
      await dragFrom(pill('a'), _centre(tester, 'c'));
      expect(drops.calls.single.$1, isA<BookmarkDropSource>());
      expect(actions.ran.single.command, 'jj bookmark move main --to c');
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('a stack card neither drags nor becomes a target (no preview query)', (tester) async {
      useShellWindow(tester);
      final RecordedGraphLayout layout = hugeStackLayout(3);
      final drops = _Drops();
      final source = ScriptedGraphSource(respond: (_) => layout);
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: drops);
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final Offset stack = tester.getCenter(find.byType(GraphStackCard));
      final TestGesture fromStack = await tester.startGesture(stack, kind: PointerDeviceKind.mouse);
      await fromStack.moveBy(const Offset(40, 40));
      await tester.pump();
      expect(model.drag.active, isFalse, reason: 'a stack does not drag');
      await fromStack.up();
      await tester.pumpAndSettle();
      final Offset head = _centre(tester, 'head');
      final TestGesture mouse = await tester.startGesture(head, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(Offset.lerp(head, stack, .5)!);
      await tester.pump();
      await mouse.moveTo(stack);
      await tester.pump(graphDropDebounce);
      await tester.pump();
      expect(model.drag.target, isNull);
      expect(_dropTarget(tester), isNull);
      expect(drops.calls, isEmpty);
      await mouse.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('Story 10.27: a diff drag marks its card "from" at full opacity, shows its words and runs on release', (
      tester,
    ) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => _opLayout(<String>['a', 'b', 'c'], 'op1'));
      final drops = _Drops()..answer = (_, _) => _selectionRows();
      final actions = _Actions();
      final model = GraphViewModel()..init(source, actions: actions, drops: drops);
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final GraphDrag drag = model.drag;
      final Offset from = _centre(tester, 'a');
      expect(drag.start(_wholeDiff(key: 'a'), from), isTrue);
      await tester.pump();
      expect(_cards(tester).dragFrom.value, 'a');
      final RenderGraphViewport viewport = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      expect(viewport.opacityOf?.call(model.layout!.indexOfKey('a')!) ?? 1, 1, reason: 'the source is not dimmed');
      expect(find.descendant(of: find.byType(ZsDragGhost), matching: find.text('a.txt')), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      expect(find.text(_en.dragHintDiff), findsOneWidget);

      // Over its own card nothing is a target.
      drag.move(from + const Offset(1, 1));
      await tester.pump(graphDropDebounce);
      await tester.pump();
      expect(drops.calls, isEmpty);
      expect(_dropTarget(tester), isNull);

      drag.move(_centre(tester, 'c'));
      await tester.pump(graphDropDebounce);
      await tester.pump();
      expect(_dropTarget(tester), 'c');
      expect(
        find.text('jj squash --from a --into c root-file:a.txt'),
        findsOneWidget,
        reason: 'the default row\'s command',
      );
      unawaited(drag.drop());
      await tester.pumpAndSettle();
      expect(actions.ran.single.command, 'jj squash --from a --into c root-file:a.txt');
      expect(_cards(tester).dragFrom.value, isNull);

      // Esc: no call, the "from" state clears.
      drag.start(_wholeDiff(key: 'a'), from);
      await tester.pump();
      expect(_cards(tester).dragFrom.value, 'a');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(drag.payload, isNull);
      expect(_cards(tester).dragFrom.value, isNull);
      expect(actions.ran, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('Esc cancels a card drag and nothing runs', (tester) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => keysLayout(<String>['a', 'b'], at: 'a'));
      final actions = _Actions();
      final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final RenderGraphCard a = tester.allRenderObjects.whereType<RenderGraphCard>().firstWhere(
        (c) => c.data.key == 'a',
      );
      final TestGesture mouse = await tester.startGesture(
        a.localToGlobal(a.cardRect.center),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(40, 40));
      await tester.pump();
      expect(model.drag.active, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(model.drag.payload, isNull);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(actions.ran, isEmpty);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets(
      'a wheel scroll under a resting drag pointer targets the card now under it; the verb runs on that card',
      (
        tester,
      ) async {
        useShellWindow(tester);
        final RecordedGraphLayout shapes = recordedFixtureLayout('real-shapes');
        final source = ScriptedGraphSource(respond: (_) => shapes);
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        final GraphDrag drag = model.drag;
        final RenderGraphViewport render = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
        final Rect area = render.insets.deflateRect(Offset.zero & render.size);
        // The pointer rests on A in the lower part, its menu above it, far from the auto-scroll zone; B lies just below
        // A in the same column, so the scroll moves A and its menu up and away from the pointer.
        final String dragged = shapes.keyOf(0);
        final String a = shapes.keyOf(10);
        final String b = shapes.keyOf(12);
        final double delta = _centre(tester, b).dy - _centre(tester, a).dy;
        final double y = render.verticalOffset.pixels;
        render.verticalOffset.jumpTo(
          y + _centre(tester, a).dy - render.localToGlobal(Offset(0, area.top + area.height * .7)).dy,
        );
        await tester.pumpAndSettle();
        final Offset from = _centre(tester, dragged);
        final Offset rest = _centre(tester, a);
        expect(area.deflate(graphAutoScrollZone + 1).contains(render.globalToLocal(rest)), isTrue);
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, rest, .5)!);
        await tester.pump();
        await mouse.moveTo(rest);
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        await tester.pump(const Duration(milliseconds: 300));
        expect(drag.target, a);
        expect(drag.menuOpen, isTrue);
        final double before = render.verticalOffset.pixels;
        await tester.sendEventToBinding(
          PointerScrollEvent(position: rest, scrollDelta: Offset(0, delta)),
        );
        await tester.pump();
        expect(render.verticalOffset.pixels, before + delta, reason: 'the wheel scrolled B under the resting pointer');
        expect(_centre(tester, b).dy, moreOrLessEquals(rest.dy));
        await tester.pump();
        expect(drag.target, b, reason: 'the card now under the pointer');
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        await tester.pump(const Duration(milliseconds: 300));
        expect(drag.menuOpen, isTrue, reason: "B's menu");
        expect(drag.target, b);
        await mouse.up();
        await tester.pumpAndSettle();
        expect((actions.ran.single as GraphRebase).onto, <String>[b], reason: 'the verb runs on B');
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      },
    );

    testWidgets(
      'a sideways wheel scroll under a resting drag pointer targets the card of the other column now under it',
      (
        tester,
      ) async {
        useShellWindow(tester);
        final RecordedGraphLayout shapes = recordedFixtureLayout('real-shapes');
        final source = ScriptedGraphSource(respond: (_) => shapes);
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        final GraphDrag drag = model.drag;
        final RenderGraphViewport render = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
        // A (column 1) and B (column 3) sit near the same height, so a sideways scroll brings B under the pointer on A.
        final String dragged = shapes.keyOf(0);
        final String a = shapes.keyOf(7);
        final String b = shapes.keyOf(6);
        final double delta = _centre(tester, b).dx - _centre(tester, a).dx;
        final Offset from = _centre(tester, dragged);
        final Offset rest = _centre(tester, a);
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, rest, .5)!);
        await tester.pump();
        await mouse.moveTo(rest);
        await tester.pump(graphDropDebounce);
        expect(drag.target, a);
        final double before = render.horizontalOffset.pixels;
        await tester.sendEventToBinding(PointerScrollEvent(position: rest, scrollDelta: Offset(delta, 0)));
        await tester.pump();
        expect(
          render.horizontalOffset.pixels,
          before + delta,
          reason: 'the wheel scrolled B under the resting pointer',
        );
        final RenderGraphCard card = _card(tester, b);
        expect((card.localToGlobal(Offset.zero) & card.size).contains(rest), isTrue);
        await tester.pump();
        expect(drag.target, b, reason: 'the card now under the pointer');
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        await tester.pump(const Duration(milliseconds: 300));
        expect(drag.menuOpen, isTrue, reason: "B's menu");
        await mouse.up();
        await tester.pumpAndSettle();
        expect((actions.ran.single as GraphRebase).onto, <String>[b], reason: 'the verb runs on B');
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      },
    );

    for (final end in <String>['drop', 'cancel', 'detach']) {
      testWidgets("the ghost's overlay entry is disposed when the drag ends by a $end", (tester) async {
        useShellWindow(tester);
        final source = ScriptedGraphSource(respond: (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a'));
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: _Drops());
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        final created = <Object>{};
        final disposed = <Object>{};
        void track(ObjectEvent event) {
          if (event is ObjectCreated && event.className == 'OverlayEntry') {
            created.add(event.object);
          } else if (event is ObjectDisposed) {
            disposed.add(event.object);
          }
        }

        FlutterMemoryAllocations.instance.addListener(track);
        addTearDown(() => FlutterMemoryAllocations.instance.removeListener(track));
        final Offset from = _centre(tester, 'a');
        final Offset to = _centre(tester, 'c');
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await tester.pump();
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(ZsDragGhost), findsOneWidget);
        switch (end) {
          case 'drop':
            await mouse.up();
          case 'cancel':
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await mouse.up();
          default:
            await tester.pumpWidget(const SizedBox());
            await mouse.up();
        }
        await tester.pumpAndSettle();
        expect(actions.ran, hasLength(end == 'drop' ? 1 : 0));
        expect(created, isNotEmpty, reason: 'the ghost came on an overlay entry');
        expect(created.difference(disposed), isEmpty);
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
    }

    for (final (String what, ActionRefusal refusal, String words) in <(String, ActionRefusal, String)>[
      ('refused', immutableRefusal(), 'Commit 1234567890ab is immutable'),
      ("refused with jj's diagram", ActionRefusal('jj.config_error', wideJjError), wideJjErrorSpoken),
    ]) {
      testWidgets('a target whose rows are all $what is not highlighted; the ghost says why', (tester) async {
        useShellWindow(tester);
        final source = ScriptedGraphSource(respond: (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a'));
        final drops = _Drops()..answer = (_, _) => _changeRows(_refused(refusal));
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: drops);
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        final Offset from = _centre(tester, 'a');
        final Offset to = _centre(tester, 'c');
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await tester.pump();
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump();
        expect(find.descendant(of: find.byType(ZsDragGhost), matching: find.text(words)), findsOneWidget);
        expect(_dropTarget(tester), isNull);
        await mouse.up();
        await tester.pumpAndSettle();
        expect(actions.ran, isEmpty);
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
    }

    testWidgets('a pointer resting on the open menu inside the auto-scroll zone does not scroll', (tester) async {
      useShellWindow(tester);
      final keys = <String>[for (var i = 0; i < 80; i++) 'k$i'];
      final source = ScriptedGraphSource(respond: (_) => keysLayout(keys, at: 'k0'));
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final GraphDrag drag = model.drag;
      final RenderGraphViewport render = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      final Rect area = render.insets.deflateRect(Offset.zero & render.size);
      final Offset middle = render.localToGlobal(area.center);
      final String target = keys.firstWhere((k) => k != 'k0' && _centre(tester, k).dy > middle.dy);
      final Offset from = _centre(tester, 'k0');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(middle);
      await tester.pump(const Duration(milliseconds: 16));
      await mouse.moveTo(_centre(tester, target));
      await tester.pump(graphDropDebounce);
      await tester.pump(graphDropMenuDelay);
      await tester.pump(const Duration(milliseconds: 300));
      expect(drag.menuOpen, isTrue);
      final Finder rows = find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.identifier?.startsWith('graph-drop-') ?? false),
      );
      Offset topRow() => rows
          .evaluate()
          .map((e) => tester.getCenter(find.byWidget(e.widget)))
          .reduce(
            (a, b) => a.dy < b.dy ? a : b,
          );
      final double top = render.localToGlobal(area.topLeft).dy;
      // A scroll moves the cards under the resting pointer: the card now under it takes the drag, with its own menu.
      render.verticalOffset.jumpTo(render.verticalOffset.pixels + 100);
      await tester.pump();
      await tester.pump();
      final Offset pointer = _centre(tester, target) + const Offset(0, 100);
      final String under = keys.firstWhere((k) {
        final RenderGraphCard card = _card(tester, k);
        return (card.localToGlobal(card.cardRect.topLeft) & card.cardRect.size).contains(pointer);
      });
      expect(under, isNot(target));
      expect(drag.target, under);
      await tester.pump(graphDropDebounce);
      await tester.pump(graphDropMenuDelay);
      await tester.pump(const Duration(milliseconds: 300));
      expect(drag.menuOpen, isTrue, reason: "the new target's menu");
      // With the pointer on that menu, scroll until the menu (still above its card) touches the top: its top row is
      // then in the top zone, and the pointer is still over the menu.
      await mouse.moveTo(topRow());
      await tester.pump();
      expect(drag.overMenu, isTrue);
      final double menuTop = tester.getRect(find.byType(GraphDropMenu)).top;
      render.verticalOffset.jumpTo(render.verticalOffset.pixels + menuTop - (top + 1));
      await tester.pump();
      await tester.pump();
      expect(drag.target, under, reason: 'the pointer stayed on the menu');
      expect(topRow().dy - top, lessThan(graphAutoScrollZone));
      await mouse.moveTo(topRow());
      await tester.pump();
      expect(drag.overMenu, isTrue);
      final double y = render.verticalOffset.pixels;
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(render.verticalOffset.pixels, y, reason: 'the menu does not slide away under the pointer');
      expect(drag.menuOpen, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await mouse.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('no drag starts while the actions are disabled (a verb runs)', (tester) async {
      useShellWindow(tester);
      final source = ScriptedGraphSource(respond: (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a'));
      final drops = _Drops();
      final actions = _Actions()..gate = Completer<void>();
      final model = GraphViewModel()..init(source, actions: actions, drops: drops);
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      unawaited(model.run(const GraphRebase(source: <String>['b'], onto: <String>['c'])));
      await tester.pump();
      expect(model.actionsEnabled, isFalse);
      final Offset from = _centre(tester, 'a');
      final Offset to = _centre(tester, 'c');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(Offset.lerp(from, to, .5)!);
      await tester.pump();
      await mouse.moveTo(to);
      await tester.pump(graphDropDebounce);
      expect(model.drag.payload, isNull);
      expect(drops.calls, isEmpty);
      await mouse.up();
      actions.gate!.complete();
      await tester.pumpAndSettle();
      expect(actions.ran, hasLength(1), reason: 'only the gated verb ran');
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('auto-scroll arms once well inside, then scrolls the vertical axis in the bottom zone', (tester) async {
      useShellWindow(tester);
      final keys = <String>[for (var i = 0; i < 60; i++) 'k$i'];
      final source = ScriptedGraphSource(respond: (_) => keysLayout(keys, at: 'k0'));
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final RenderGraphViewport render = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      final Rect area = render.insets.deflateRect(Offset.zero & render.size);
      final Offset bottom = render.localToGlobal(area.bottomCenter - const Offset(0, 8));
      final Offset middle = render.localToGlobal(area.center);
      final double x = render.horizontalOffset.pixels;
      final double y = render.verticalOffset.pixels;
      final Offset from = _centre(tester, 'k0');
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveBy(const Offset(0, 10));
      expect(model.drag.active, isTrue);
      await mouse.moveTo(bottom);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final double yNotArmed = render.verticalOffset.pixels;
      expect(yNotArmed, y, reason: 'not armed: the pointer was never well inside');
      await mouse.moveTo(middle);
      await tester.pump(const Duration(milliseconds: 16));
      await mouse.moveTo(bottom);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final double yArmed = render.verticalOffset.pixels;
      expect(yArmed, greaterThan(y));
      expect(render.horizontalOffset.pixels, x);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await mouse.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    testWidgets('the auto-scroll moves the target to the card it brings under the resting pointer', (tester) async {
      useShellWindow(tester);
      final keys = <String>[for (var i = 0; i < 60; i++) 'k$i'];
      final source = ScriptedGraphSource(respond: (_) => keysLayout(keys, at: 'k0'));
      final model = GraphViewModel()..init(source, actions: _Actions(), drops: _Drops());
      await tester.pumpWidget(shellHost(GraphView(model: model)));
      await tester.pumpAndSettle();
      final RenderGraphViewport render = tester.allRenderObjects.whereType<RenderGraphViewport>().single;
      final Rect area = render.insets.deflateRect(Offset.zero & render.size);
      final Offset from = _centre(tester, 'k0');
      // In the cards' column, inside the bottom zone.
      final rest = Offset(from.dx, render.localToGlobal(area.bottomLeft).dy - 8);
      String? under() {
        for (final RenderGraphCard card in tester.allRenderObjects.whereType<RenderGraphCard>()) {
          if ((card.localToGlobal(card.cardRect.topLeft) & card.cardRect.size).contains(rest)) {
            return card.data.key;
          }
        }
        return null;
      }

      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(render.localToGlobal(area.center));
      await tester.pump(const Duration(milliseconds: 16));
      await mouse.moveTo(rest);
      await tester.pump(const Duration(milliseconds: 16));
      final String? first = under();
      final double y = render.verticalOffset.pixels;
      // The pointer rests while the auto-scroll runs, until another card lies under it.
      for (var i = 0; i < 60 && under() == first; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(render.verticalOffset.pixels, greaterThan(y), reason: 'the auto-scroll ran');
      final String? now = under();
      expect(now, isNotNull);
      expect(now, isNot(first));
      expect(model.drag.target, now, reason: 'the card now under the pointer, not the one the pointer came to rest on');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await mouse.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });

    for (final (String kind, ActionOutcome outcome, bool onRemote, String? warns)
        in <(String, ActionOutcome, bool, String?)>[
          ('backwards bookmark drag warns', _backwards, false, _en.dragBackwardsWarning),
          ('backwards bookmark drag on a remote warns of the push', _backwards, true, _en.dragBackwardsWarningRemote),
          ('forward bookmark drag does not warn', _available, true, null),
        ]) {
      testWidgets('a $kind in the ghost (announced once per target), never opens the menu and runs on release', (
        tester,
      ) async {
        useShellWindow(tester);
        final announced = <String>[];
        tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
          message,
        ) async {
          final event = message! as Map<Object?, Object?>;
          if (event['type'] == 'announce') {
            announced.add((event['data']! as Map<Object?, Object?>)['message']! as String);
          }
          return null;
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          ),
        );
        final RecordedGraphLayout layout = handLayout(
          <(String, int, int)>[('a', 2, 0), ('b', 1, 0), ('c', 0, 0)],
          edges: <(int, int)>[(0, 1), (1, 2)],
          workingCopy: 0,
          refs: <List<GraphRef>>[
            <GraphRef>[const GraphRef('main')],
            const <GraphRef>[],
            const <GraphRef>[],
          ],
        );
        final drops = _Drops()
          ..answer = ((_, _) => _bookmarkRows(outcome))
          ..onRemote = onRemote;
        final source = ScriptedGraphSource(respond: (_) => layout);
        final actions = _Actions();
        final model = GraphViewModel()..init(source, actions: actions, drops: drops);
        await tester.pumpWidget(shellHost(GraphView(model: model)));
        await tester.pumpAndSettle();
        const command = 'jj bookmark move main --to c';
        final RenderGraphCard a = _card(tester, 'a');
        final Rect legend = a.debugSlots.firstWhere((s) => s.kind == GraphCardSlot.legend).rect;
        final Offset from = a.localToGlobal(legend.center);
        final Offset to = _centre(tester, 'c');
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(from, to, .5)!);
        await tester.pump();
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        await tester.pump(graphDropMenuDelay + const Duration(milliseconds: 100));
        expect(model.drag.menuOpen, isFalse, reason: 'a bookmark drag never opens the menu');
        expect(find.byType(GraphDropMenu), findsNothing);
        expect(find.text(command), findsOneWidget, reason: 'the ghost names the command');
        final Finder warning = find.textContaining(_en.dragBackwardsWarning);
        if (warns == null) {
          expect(warning, findsNothing, reason: 'a fast-forward needs no warning');
        } else {
          expect(tester.widget<Text>(warning).data, warns);
          expect(tester.widget<Text>(warning).style?.color, ZsColors.of(tester.element(warning)).warn);
        }
        await tester.pump(const Duration(milliseconds: 500));
        expect(announced, <String>[?warns], reason: 'staying adds none');
        await mouse.moveTo(_centre(tester, 'b'));
        await tester.pump(graphDropDebounce);
        await tester.pump();
        expect(announced, <String>[?warns, ?warns]);
        await mouse.moveTo(to);
        await tester.pump(graphDropDebounce);
        expect(announced, <String>[?warns, ?warns, ?warns], reason: 'cached');
        expect(drops.pushes, <(String, String)>[
          if (warns != null) ...<(String, String)>[('main', 'c'), ('main', 'b')],
        ], reason: 'asked once per backwards target, never for a fast-forward');
        await mouse.up();
        await tester.pumpAndSettle();
        expect(actions.ran.map((a) => a.command), <String>[command], reason: 'the release runs the row');
        expect(model.drag.payload, isNull);
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
    }
  });
}

ActionOutcome _refused(ActionRefusal refusal) => ActionOutcome(
  status: ActionStatus.refused,
  refusal: refusal,
  combinedDescriptionNeeded: false,
  movesBackwards: false,
);

/// Every verb Rust answers for a change at `-o` / `-A` / `-B`, in Rust's order, all [outcome].
DropActions _changeRows(ActionOutcome outcome, {Map<(DropVerb, int), ActionOutcome> except = const {}}) {
  ActionOutcome of(DropVerb verb, int location) => except[(verb, location)] ?? outcome;
  return DropActions(
    actions: <DropAction>[
      for (final DropVerb verb in <DropVerb>[
        DropVerb.rebaseSource,
        DropVerb.rebaseRevisions,
        DropVerb.squash,
        DropVerb.newMerge,
        DropVerb.duplicate,
        DropVerb.rebaseBranch,
        DropVerb.revert,
        DropVerb.restore,
        DropVerb.absorb,
        DropVerb.interdiff,
      ])
        DropAction(verb: verb, location: 0, outcome: of(verb, 0)),
      for (final int location in <int>[1, 2]) ...<DropAction>[
        DropAction(verb: DropVerb.rebaseRevisions, location: location, outcome: of(DropVerb.rebaseRevisions, location)),
        DropAction(verb: DropVerb.revert, location: location, outcome: of(DropVerb.revert, location)),
      ],
    ],
  );
}

const _source = GraphChangeDrag(key: 'kmnvxoqpzz', id: ZsChangeId('kmnvxoqpzz', prefix: 2));

DropActions _bookmarkRows(ActionOutcome outcome) => DropActions(
  actions: <DropAction>[DropAction(verb: DropVerb.bookmarkMove, location: 0, outcome: outcome)],
);

const _k2 = HunkKey(oldStart: 9, oldCount: 0, newStart: 10, newCount: 3);

/// What Rust answers for a selection (Story 9.31): `squash` at `-o`, `split` at `-A` / `-B`.
DropActions _selectionRows({
  ActionOutcome squash = _available,
  ActionOutcome after = _available,
  ActionOutcome before = _available,
}) => DropActions(
  actions: <DropAction>[
    DropAction(verb: DropVerb.squash, location: 0, outcome: squash),
    DropAction(verb: DropVerb.split, location: 1, outcome: after),
    DropAction(verb: DropVerb.split, location: 2, outcome: before),
  ],
);

/// Story 10.27: `a.txt` whole and part `_k2` of `b.txt`.
const _partialDiff = GraphDiffDrag(
  key: 'kmnvxoqpzz',
  short: 'kmnvxoqp',
  files: <FileSelection>[
    FileSelection.whole('a.txt'),
    FileSelection.hunks('b.txt', <HunkKey>[_k2]),
  ],
  left: <String>['p0'],
  what: GraphDiffWhat(files: 2, hunks: 4, whole: false),
  added: 8,
  removed: 2,
);

/// The drop actions for dropping [source] on [target].
typedef _DropAnswer = DropActions Function(DropSource source, String target);

/// A drop port whose answers a test scripts; each call waits on its own completer while [hold] is set.
class _Drops implements GraphDrops {
  final calls = <(DropSource, List<DropLocation>)>[];
  final held = <Completer<DropActions>>[];

  /// The moves [pushLeavesBehind] was asked about; it answers [onRemote] or throws [pushError].
  final pushes = <(String, String)>[];
  var hold = false;
  var onRemote = false;
  Exception? pushError;
  _DropAnswer answer = (_, _) => _changeRows(_available);

  @override
  Future<String?> commitOf(String revision) => fail('a drag types no revision');

  @override
  Future<DropActions> dropActions(DropSource source, List<DropLocation> locations) {
    calls.add((source, locations));
    if (hold) {
      final completer = Completer<DropActions>();
      held.add(completer);
      return completer.future;
    }
    return Future<DropActions>.value(answer(source, locations.first.onto.single));
  }

  @override
  Future<bool> pushLeavesBehind(String bookmark, {required String to}) async {
    pushes.add((bookmark, to));
    if (pushError case final Exception error) {
      throw error;
    }
    return onRemote;
  }
}

class _Ran {
  final ran = <(GraphAction, GraphDropOrigin?)>[];
  Completer<GraphActionResult>? gate;

  Future<GraphActionResult> call(GraphAction action, GraphDropOrigin? origin) {
    ran.add((action, origin));
    return gate?.future ?? Future<GraphActionResult>.value(const GraphActionDisabled(GraphDisabledReason.busy));
  }
}

/// Story 10.27: `a.txt` whole (3 hunks, +5 −2) out of `kmnvxoqpzz`.
GraphDiffDrag _wholeDiff({String key = 'kmnvxoqpzz'}) => GraphDiffDrag(
  key: key,
  short: key.substring(0, key.length.clamp(0, 8)),
  files: const <FileSelection>[FileSelection.whole('a.txt')],
  left: const <String>['p0'],
  what: const GraphDiffWhat(files: 1, hunks: 3, whole: true, name: 'a.txt'),
  status: 'M',
  added: 5,
  removed: 2,
);

String? _dropTarget(WidgetTester tester) => _cards(tester).dropTarget.value;

GraphCardController _cards(WidgetTester tester) => tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;

/// A divergent card and a hidden one, each keyed by its commit id as the backend keys them.
const _div = 'd0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0';
const _hid = 'e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0';

/// [keys] one per row, newest first, at operation [op]; @ is `a`. Below them sit [_div], reached from the last key
/// by an indirect edge, and its hidden parent [_hid].
RecordedGraphLayout _opLayout(List<String> keys, String op) {
  final int n = keys.length;
  return handLayout(
    <(String, int, int)>[for (var i = 0; i < n; i++) (keys[i], n + 1 - i, 0), (_div, 1, 0), (_hid, 0, 0)],
    edges: <(int, int)>[for (var i = 0; i + 1 < n; i++) (i, i + 1), (n - 1, n), (n, n + 1)],
    indirect: <int>{n - 1},
    workingCopy: keys.indexOf('a'),
    flags: <int>[for (final _ in keys) 0, RecordedGraphLayout.flagDivergent, RecordedGraphLayout.flagHidden],
    offsets: <int?>[for (final _ in keys) null, 1, 2],
    commitIds: <String>[...keys, _div, _hid],
    changeIds: <String>[...keys, 'vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv', 'hhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhh'],
    operationId: op,
  );
}

RenderGraphCard _card(WidgetTester tester, String key) =>
    tester.allRenderObjects.whereType<RenderGraphCard>().firstWhere((c) => c.data.key == key);

Offset _centre(WidgetTester tester, String key) {
  final RenderGraphCard card = _card(tester, key);
  return card.localToGlobal(card.cardRect.center);
}

class _Actions implements GraphActions {
  final ran = <GraphAction>[];
  var born = const <String>[];
  Completer<void>? gate;

  @override
  Future<String> headOpId() async => 'op${ran.length}';

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    await gate?.future;
    return MutationResult(
      newOpId: 'op${ran.length}',
      committed: true,
      newChangeIds: born,
      abandonedChangeIds: <String>[],
      workingCopyChangeId: null,
      finish: null,
    );
  }

  @override
  Future<AbsorbResult> absorb(String from) async => AbsorbResult(
    mutation: await run(GraphAbsorb(from)),
    rewrittenChangeIds: const <String>[],
    sourceChangeId: from,
    numRebased: 0,
    skippedPaths: const <SkippedPath>[],
  );
}
