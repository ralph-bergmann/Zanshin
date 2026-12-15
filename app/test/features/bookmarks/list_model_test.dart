// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsChangeId;

import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/scripted_graph_source.dart';
import '../graph/graph_harness.dart';

void main() {
  test(
    'every non-git row in the source order, keyed by (name, remote); a target outside the layout is dimmed',
    () async {
      final BookmarkRig rig = await _rig(_rows());
      expect(rig.model.loaded, isTrue);
      final List<BookmarkRow> rows = rig.model.rows;
      expect(rows.map((r) => r.display), <String>[
        'feat',
        'feat@origin',
        'main',
        'main@origin',
        'release/1.5.x@origin',
      ]);
      expect(rows.map((r) => r.remote), <String?>[null, 'origin', null, 'origin', 'origin']);
      final BookmarkRow main = _row(rig, 'main');
      final BookmarkRow release = _row(rig, 'release/1.5.x@origin');
      expect(main.key, 'k1');
      expect(main.visible, isTrue);
      expect(release.visible, isFalse);
      // One content page at the layout's operation.
      expect(rig.source.contents.single.operationId, 'op1');
      expect(rig.source.contents.single.commitIds, <String>['ck2', 'ck1', 'chid']);
      expect(release.subject, 'about chid');
      expect(release.commitId, 'chid');
    },
  );

  test('the state comes from 9.29\'s flags and distances only, never from pairing the targets', () async {
    final BookmarkRig rig = await _rig(_rows());
    // feat and feat@origin share a change id but synced is false: arrows, no ✓.
    final BookmarkRow feat = _row(rig, 'feat');
    final BookmarkRow featOrigin = _row(rig, 'feat@origin');
    expect(
      (feat.state, feat.count, feat.other),
      (
        BookmarkRowState.ahead,
        '1',
        'origin',
      ),
    );
    expect(
      (featOrigin.state, featOrigin.count, featOrigin.other),
      (
        BookmarkRowState.behind,
        '1',
        'feat',
      ),
    );
    expect(_row(rig, 'main').state, BookmarkRowState.synced);
    expect(_row(rig, 'main@origin').state, BookmarkRowState.synced);
    expect(_row(rig, 'release/1.5.x@origin').state, BookmarkRowState.remote);
  });

  test('bookmarkRowState: local only, deleted, not created yet, conflicted, diverged, N+ and not pushed', () {
    (BookmarkRowState, String?, String?) of(Bookmark b, List<Bookmark> all, {bool divergent = false}) =>
        bookmarkRowState(b, all, divergent: divergent);
    final Bookmark solo = localRow('solo', 'a');
    expect(of(solo, <Bookmark>[solo]).$1, BookmarkRowState.local);
    // The untracked remote of that name does not count.
    expect(of(solo, <Bookmark>[solo, remoteRow('solo', 'origin', 'b', tracked: false)]).$1, BookmarkRowState.local);
    expect(of(localRow('gone', null, synced: false), const <Bookmark>[]).$1, BookmarkRowState.deleted);
    expect(of(remoteRow('new', 'origin', null, synced: false), const <Bookmark>[]).$1, BookmarkRowState.notCreated);
    expect(of(localRow('c', 'a', conflicted: true), const <Bookmark>[]).$1, BookmarkRowState.conflicted);
    expect(of(solo, <Bookmark>[solo], divergent: true).$1, BookmarkRowState.divergent);
    final Bookmark both = remoteRow(
      'x',
      'origin',
      'b',
      synced: false,
      ahead: const RefDistance(lower: 2),
      behind: const RefDistance(lower: 1, upper: 1),
    );
    final Bookmark local = localRow('x', 'a', synced: false);
    expect(of(local, <Bookmark>[local, both]), (BookmarkRowState.diverged, null, 'origin'));
    expect(of(both, <Bookmark>[local, both]), (BookmarkRowState.diverged, null, 'x'));
    final Bookmark far = remoteRow('y', 'origin', 'b', synced: false, ahead: const RefDistance(lower: 2));
    expect(of(far, <Bookmark>[far]), (BookmarkRowState.ahead, '2+', 'y'));
    final Bookmark unpushed = localRow('z', 'a', synced: false);
    expect(
      of(unpushed, <Bookmark>[unpushed, remoteRow('z', 'origin', null, synced: false)]).$1,
      BookmarkRowState.notPushed,
    );
  });

  test('a local bookmark compares with its first tracked remote that is out of sync, not with the first one', () {
    final Bookmark main = localRow('main', 'k1', synced: false);
    final rows = <Bookmark>[
      main,
      remoteRow(
        'main',
        'origin',
        'k1',
        ahead: const RefDistance(lower: 0, upper: 0),
        behind: const RefDistance(lower: 0, upper: 0),
      ),
      remoteRow(
        'main',
        'upstream',
        'k0',
        synced: false,
        ahead: const RefDistance(lower: 0, upper: 0),
        behind: const RefDistance(lower: 2, upper: 2),
      ),
    ];
    expect(bookmarkRowState(main, rows, divergent: false), (BookmarkRowState.ahead, '2', 'upstream'));
    // Every tracked remote in sync: synced, named after the first.
    final Bookmark inSync = localRow('main', 'k1');
    expect(
      bookmarkRowState(inSync, <Bookmark>[inSync, rows[1], remoteRow('main', 'upstream', 'k1')], divergent: false),
      (BookmarkRowState.synced, null, 'origin'),
    );
  });

  test('unknown or zero distances on both sides differ, they never read diverged', () {
    final Bookmark local = localRow('x', 'a', synced: false);
    final Bookmark unknown = remoteRow('x', 'origin', 'b', synced: false);
    expect(bookmarkRowState(local, <Bookmark>[local, unknown], divergent: false), (
      BookmarkRowState.differs,
      null,
      'origin',
    ));
    expect(bookmarkRowState(unknown, <Bookmark>[local, unknown], divergent: false), (
      BookmarkRowState.differs,
      null,
      'x',
    ));
    final Bookmark zero = remoteRow(
      'x',
      'origin',
      'b',
      synced: false,
      ahead: const RefDistance(lower: 0, upper: 0),
      behind: const RefDistance(lower: 0, upper: 0),
    );
    expect(bookmarkRowState(local, <Bookmark>[local, zero], divergent: false).$1, BookmarkRowState.differs);
  });

  test('a visible pick selects, reveals and pulses without a request, and enters no Recent', () async {
    final BookmarkRig rig = await _rig(_rows());
    final int requests = rig.graphSource.requests.length;
    rig.model.pick(_row(rig, 'main'));
    expect(rig.graph.selected, 'k1');
    expect(rig.graph.pulse.value?.key, 'k1');
    expect(rig.graphSource.requests, hasLength(requests));
    expect(rig.search.recent, isEmpty);
  });

  test('a hidden pick asks once for all(), persists it and lands the target, not @', () async {
    final BookmarkRig rig = await _rig(_rows());
    final int requests = rig.graphSource.requests.length;
    rig.model.pick(_row(rig, 'release/1.5.x@origin'));
    await pumpEventQueue();
    expect(rig.graphSource.requests, hasLength(requests + 1));
    expect(rig.graphSource.requests.last.revset, 'all()');
    final Matcher allView = isA<GraphAllView>();
    expect(rig.search.view, allView);
    expect(rig.store.loadView(), allView);
    expect(rig.graph.selected, 'hid');
    expect(rig.graph.reveal?.key, 'hid');
    expect(rig.search.recent, isEmpty);
    // The landed all() shows it: the row is no longer dimmed, without another read.
    expect(_row(rig, 'release/1.5.x@origin').visible, isTrue);
    expect(rig.source.reads, 1);
    // A later relayout (Card width issues none at all) keeps the anchor: no jump to @ (prototype defect 1).
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.graph.reveal, isNull);
  });

  test('a divergent target reads "divergent"; a pick selects its first node', () async {
    GraphLayout layout(GraphRequest request) => handLayout(
      const <(String, int, int)>[('k0', 2, 0), ('cdv1', 1, 0), ('cdv2', 0, 1)],
      workingCopy: 0,
      changeIds: const <String>['k0', 'dv', 'dv'],
      commitIds: const <String>['ck0', 'cdv1', 'cdv2'],
      flags: const <int>[0, RecordedGraphLayout.flagDivergent, RecordedGraphLayout.flagDivergent],
      offsets: const <int?>[null, 0, 1],
      operationId: 'op1',
    );
    final rig = BookmarkRig(
      FakeBookmarkListSource(<Bookmark>[localRow('dv', 'dv', commit: 'cdv1', offset: 0)]),
      respond: layout,
    );
    addTearDown(rig.dispose);
    await pumpEventQueue();
    final BookmarkRow row = rig.model.rows.single;
    expect(row.state, BookmarkRowState.divergent);
    expect(row.key, 'cdv1');
    rig.model.pick(row);
    expect(rig.graph.selected, 'cdv1');
    // New runs on the name; the pending card, the anchor and the selection follow the layout key, not the change id.
    await rig.model.newHere(row);
    final action = rig.actions.ran.single as GraphNew;
    expect(action.command, 'jj new dv');
    expect(action.revsetTarget, 'cdv1');
    expect(action.pendingKeys, <String>{'cdv1'});
  });

  test('a bookmark on the commit a divergent change draws second picks and hangs New on that card', () async {
    GraphLayout layout(GraphRequest request) => handLayout(
      const <(String, int, int)>[('k0', 2, 0), ('cdv1', 1, 0), ('cdv2', 0, 1)],
      workingCopy: 0,
      changeIds: const <String>['k0', 'dv', 'dv'],
      commitIds: const <String>['ck0', 'cdv1', 'cdv2'],
      flags: const <int>[0, RecordedGraphLayout.flagDivergent, RecordedGraphLayout.flagDivergent],
      offsets: const <int?>[null, 0, 1],
      operationId: 'op1',
    );
    final rig = BookmarkRig(
      FakeBookmarkListSource(<Bookmark>[localRow('dv', 'dv', commit: 'cdv2', offset: 1)]),
      respond: layout,
    );
    addTearDown(rig.dispose);
    await pumpEventQueue();
    final BookmarkRow row = rig.model.rows.single;
    expect((row.key, row.commitId, row.subject), ('cdv2', 'cdv2', 'about cdv2'));
    rig.model.pick(row);
    expect(rig.graph.selected, 'cdv2');
    await rig.model.newHere(row);
    final action = rig.actions.ran.single as GraphNew;
    expect(action.command, 'jj new dv');
    expect(action.pendingKeys, <String>{'cdv2'});
  });

  test('a remote bookmark on a commit rewritten since keeps its distance, not "divergent", and its pick lands on the '
      'card of the change', () async {
    const one = RefDistance(lower: 1, upper: 1);
    final source = FakeBookmarkListSource(<Bookmark>[
      localRow('feature', 'hid', synced: false),
      remoteRow('feature', 'origin', 'hid', commit: 'cold', offset: 1, synced: false, ahead: one, behind: one),
      localRow('dv', 'xsyt', offset: 0),
      localRow('main', 'k1'),
    ])..rewritten = const <String>{'hid'};
    final rig = BookmarkRig(source);
    addTearDown(rig.dispose);
    await pumpEventQueue();
    expect(
      <BookmarkRowState>[for (final BookmarkRow row in rig.model.rows.take(3)) row.state],
      <BookmarkRowState>[
        BookmarkRowState.diverged,
        BookmarkRowState.diverged,
        BookmarkRowState.divergent,
      ],
    );
    expect(source.finds.single, (operationId: 'op1', expression: 'change_id(hid) | change_id(xsyt)'));
    rig.model.pick(rig.model.rows[1]);
    await pumpEventQueue();
    expect(rig.graph.selected, 'hid');
  });

  test('without a /n in the list nothing is asked about divergence', () async {
    final source = FakeBookmarkListSource(<Bookmark>[localRow('main', 'k1'), remoteRow('main', 'origin', 'k1')]);
    final rig = BookmarkRig(source);
    addTearDown(rig.dispose);
    await pumpEventQueue();
    expect(rig.model.rows, hasLength(2));
    expect(source.finds, isEmpty);
  });

  test('a bookmark whose name a tag shares hints at the tag, and New hangs on the tag\'s card', () async {
    final rig = BookmarkRig(
      FakeBookmarkListSource(<Bookmark>[
        localRow('v1', 'k2'),
        localRow('main', 'k1'),
        remoteRow('name', 'origin', 'k1'),
        remoteRow('solo', 'origin', 'k1'),
      ]),
      tags: FakeBookmarkListSource(<Bookmark>[
        localRow('v1', 'k0'),
        remoteRow('name', 'origin', 'k2'),
        // A local tag does not shadow `solo@origin`: jj reads that symbol as a remote ref only.
        localRow('solo', 'k2'),
      ]),
    );
    addTearDown(rig.dispose);
    await pumpEventQueue();
    final RefTagTwin? v1 = _row(rig, 'v1').tag;
    expect((v1?.key, v1?.changeId), ('k0', const ZsChangeId('k0', prefix: 2)));
    expect(_row(rig, 'main').tag, isNull);
    expect(_row(rig, 'name@origin').tag?.key, 'k2');
    expect(_row(rig, 'solo@origin').tag, isNull);
    await rig.model.newHere(_row(rig, 'v1'));
    final action = rig.actions.ran.single as GraphNew;
    expect(action.command, 'jj new v1');
    expect(action.pendingKeys, <String>{'k0'});
  });

  test('a conflicted tag gives no hint: jj refuses it as a revision, so the name means no tag commit', () async {
    final rig = BookmarkRig(
      FakeBookmarkListSource(<Bookmark>[localRow('v1', 'k2')]),
      tags: FakeBookmarkListSource(<Bookmark>[localRow('v1', 'k0', conflicted: true)]),
    );
    addTearDown(rig.dispose);
    await pumpEventQueue();
    expect(_row(rig, 'v1').tag, isNull);
  });

  test('the hint follows the tag list when only it reloads: it comes with the tag and goes with it', () async {
    final tags = FakeBookmarkListSource(<Bookmark>[localRow('v1', 'k0')])..gate = Completer<void>();
    final rig = BookmarkRig(FakeBookmarkListSource(<Bookmark>[localRow('v1', 'k2')]), tags: tags);
    addTearDown(rig.dispose);
    await pumpEventQueue();
    expect(_row(rig, 'v1').tag, isNull, reason: 'the bookmarks are read, the tags not yet');
    tags.gate!.complete();
    await pumpEventQueue();
    expect(_row(rig, 'v1').tag?.key, 'k0');

    tags
      ..list = const <Bookmark>[]
      ..gate = Completer<void>();
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graphSource.emit(const OpHeadsChangedEvent(0, <String>[]));
    await pumpEventQueue();
    expect(_row(rig, 'v1').tag?.key, 'k0', reason: 'the bookmarks reread, the tags still on the old list');
    tags.gate!.complete();
    await pumpEventQueue();
    expect(_row(rig, 'v1').tag, isNull);
  });

  test('a row without a target is not pickable and is dimmed', () async {
    final BookmarkRig rig = await _rig(<Bookmark>[
      localRow('gone', null, synced: false),
      remoteRow('gone', 'origin', 'k1', synced: false),
    ]);
    final BookmarkRow gone = _row(rig, 'gone');
    expect((gone.pickable, gone.visible, gone.state), (false, false, BookmarkRowState.deleted));
    rig.model.pick(gone);
    expect(rig.graph.selected, isNull);
  });

  test('stale: the last rows stay; a visible pick works, a hidden pick is blocked', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.error = staleError('stale');
    rig.graphSource.respond = (_) => throw staleError('stale');
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.graph.stale, isNotNull);
    expect(rig.model.rows, hasLength(5));
    final BookmarkRow hidden = _row(rig, 'release/1.5.x@origin');
    expect(rig.model.pickBlocked(hidden), isTrue);
    expect(rig.model.pickBlocked(_row(rig, 'main')), isFalse);
    final int requests = rig.graphSource.requests.length;
    rig.model.pick(hidden);
    expect(rig.graphSource.requests, hasLength(requests));
    final BookmarkRow main = _row(rig, 'main');
    rig.model.pick(main);
    expect(rig.graph.selected, 'k1');
  });

  test('a stale read sets stale and keeps the rows; the next operation reads again and clears it', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.error = staleError('stale');
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.model.stale, isTrue);
    expect(rig.model.rows, hasLength(5));
    // The graph is not stale: a selection, a reveal or a pulse notifies it, and starts no read.
    final int reads = rig.source.reads;
    rig.graph
      ..select('k1')
      ..goTo('k2');
    await pumpEventQueue();
    expect(rig.source.reads, reads);
    rig.source.error = null;
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op3');
    rig.graph.reload();
    await pumpEventQueue();
    final bool staleAfterRetry = rig.model.stale;
    expect(staleAfterRetry, isFalse);
  });

  test('a failure after a stale read replaces stale with its error', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.error = staleError('stale');
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.model.stale, isTrue);
    rig.source.error = const ZanshinFfiException('jj.io_error', 'disk');
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op3');
    rig.graph.reload();
    await pumpEventQueue();
    expect((rig.model.stale, rig.model.error?.code), (false, 'jj.io_error'));
  });

  test('a failure jj did not report after a stale read replaces stale with an unknown error', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.error = staleError('stale');
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.model.stale, isTrue);
    rig.source.error = StateError('closed');
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op3');
    rig.graph.reload();
    await pumpEventQueue();
    expect((rig.model.stale, rig.model.error?.code), (false, 'ffi.unknown'));
  });

  test('a read refused with the graph runs again once the graph loads, at the same operation', () async {
    final BookmarkRig rig = await _rig(_rows());
    const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
    rig.source.error = broken;
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graph.reload();
    await pumpEventQueue();
    rig.graphSource.respond = (_) => throw broken;
    rig.graph.reload();
    await pumpEventQueue();
    expect((rig.model.error, rig.graph.error), (broken, broken));
    rig.source.error = null;
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graph.retry();
    await pumpEventQueue();
    expect((rig.model.error, rig.graph.error), (null, null));
  });

  test('another failure keeps the rows with the error; the next operation retries', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.error = const ZanshinFfiException('jj.io_error', 'disk');
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.model.error?.code, 'jj.io_error');
    expect(rig.model.rows, hasLength(5));
    rig.source.error = null;
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op3');
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.model.error, isNull);
  });

  test('an external jj bookmark create: the row appears once the graph reloads at the new operation', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.list = <Bookmark>[..._rows(), localRow('new', 'k0')];
    // A reload at the same operation reads nothing.
    rig.graph.reload();
    await pumpEventQueue();
    expect(rig.source.reads, 1);
    rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
    rig.graphSource.emit(const OpHeadsChangedEvent(0, <String>[]));
    await pumpEventQueue();
    final int readsAfterNewOp = rig.source.reads;
    expect(readsAfterNewOp, 2);
    expect(rig.model.rows.last.display, 'new');
  });

  test('reads coalesce: at most one runs and one is queued', () async {
    final BookmarkRig rig = await _rig(_rows());
    rig.source.gate = Completer<void>();
    for (var op = 2; op <= 4; op++) {
      rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op$op');
      rig.graph.reload();
      await pumpEventQueue();
    }
    expect(rig.source.reads, 2);
    rig.source.gate!.complete();
    rig.source.gate = null;
    await pumpEventQueue();
    final int readsAfterGate = rig.source.reads;
    expect(readsAfterGate, 3);
  });

  test(
    'Track runs GraphBookmarkTrack through the graph\'s runner; Untrack on a tracked row; none on a local row',
    () async {
      final BookmarkRig rig = await _rig(_rows());
      await rig.model.track(_row(rig, 'release/1.5.x@origin'));
      await rig.model.track(_row(rig, 'main@origin'));
      expect(rig.model.track(_row(rig, 'main')), isNull);
      final List<GraphAction> ran = rig.actions.ran;
      expect(ran.map((a) => a.command), <String>[
        'jj bookmark track release/1.5.x@origin',
        'jj bookmark untrack main@origin',
      ]);
      expect(ran.first, isA<GraphBookmarkTrack>());
    },
  );

  group('Story 10.44', () {
    /// A row of [b] in the flat list, kind [kind].
    BookmarkRow row(Bookmark b, {RefKind kind = RefKind.bookmark}) =>
        BookmarkRow(bookmark: b, state: BookmarkRowState.local, kind: kind);

    String show(RefTreeRow r) => switch (r) {
      RefFolderRow(:final String name, :final bool open, :final int depth) => '${'  ' * depth}$name${open ? '' : ' +'}',
      RefLeafRow(:final String label, :final BookmarkRow row, :final int depth) =>
        '${'  ' * depth}$label${row.remote == null ? '' : '@${row.remote}'}',
    };

    final rows = <BookmarkRow>[
      row(localRow('main', 'k1')),
      row(localRow('onboarding/step-1', 'k0')),
      row(remoteRow('onboarding/step-2', 'origin', 'k0')),
      row(localRow('feature/auth-flow', 'k2')),
      row(localRow('a/b/', 'k2')),
    ];

    test('the tree: folders first by name, then the leaves in list order; a remote row beside the local one', () {
      expect(refTree(rows).map(show), <String>[
        'a/',
        '  b/',
        '    a/b/',
        'feature/',
        '  auth-flow',
        'onboarding/',
        '  step-1',
        '  step-2@origin',
        'main',
      ]);
      final RefLeafRow leaf = refTree(rows).whereType<RefLeafRow>().singleWhere((r) => r.label == 'step-2');
      expect((leaf.index, leaf.depth), (2, 1), reason: 'the index is the flat list\'s');
      expect(refTree(rows).whereType<RefFolderRow>().map((f) => f.path), <String>[
        'a/',
        'a/b/',
        'feature/',
        'onboarding/',
      ]);
    });

    test('the filter keeps the matching leaves and their folders, all open; a folded folder hides its rows', () {
      expect(refTree(rows, filter: 'ONB').map(show), <String>['onboarding/', '  step-1', '  step-2@origin']);
      expect(refTree(rows, filter: 'step-2@orig').map(show), <String>['onboarding/', '  step-2@origin']);
      expect(refTree(rows, filter: 'x'), isEmpty);
      final Iterable<String> folded = refTree(rows, collapsed: <String>{'onboarding/'}).map(show);
      expect(folded, contains('onboarding/ +'));
      expect(folded, isNot(contains('  step-1')));
      expect(
        refTree(rows, filter: 'step', collapsed: <String>{'onboarding/'}).map(show),
        <String>['onboarding/', '  step-1', '  step-2@origin'],
        reason: 'a filter opens every folder it keeps',
      );
    });

    test('the model keeps the filter and the folded folders, and its tree follows them', () async {
      final BookmarkRig rig = await _rig(_rows());
      var notified = 0;
      rig.model.addListener(() => notified++);
      final List<RefTreeRow> treeOpen = rig.model.tree;
      expect(treeOpen.map(show), <String>[
        'release/',
        '  1.5.x@origin',
        'feat',
        'feat@origin',
        'main',
        'main@origin',
      ]);
      rig.model.toggleFolder('release/');
      final List<RefTreeRow> treeFolded = rig.model.tree;
      expect(treeFolded.map(show), <String>['release/ +', 'feat', 'feat@origin', 'main', 'main@origin']);
      rig.model.filter = 'mai';
      final List<RefTreeRow> treeFiltered = rig.model.tree;
      expect(treeFiltered.map(show), <String>['main', 'main@origin']);
      rig.model.filter = 'mai';
      rig.model.toggleFolder('release/');
      expect(rig.model.collapsed, isEmpty);
      expect(notified, 3);
    });

    test(
      'row verbs: New and Delete… on a local row, Track or Untrack then New on a remote one, none without target',
      () {
        final BookmarkRow main = row(localRow('main', 'k1'));
        expect(main.actions, <RefRowAction>[RefRowAction.newHere, RefRowAction.delete]);
        expect(row(remoteRow('main', 'origin', 'k1')).actions, <RefRowAction>[
          RefRowAction.track,
          RefRowAction.newHere,
        ]);
        expect(row(localRow('gone', null)).actions, isEmpty);
        final BookmarkRow untargeted = row(remoteRow('new', 'origin', null));
        expect(untargeted.actions, <RefRowAction>[RefRowAction.track]);
        expect(untargeted.trackAction?.command, 'jj bookmark untrack new@origin');
        expect(main.renamable, isTrue);
        expect(row(localRow('v1', 'k1'), kind: RefKind.tag).renamable, isFalse);
        // The shown command is the one that runs: on the ref's name, as jj resolves it.
        expect(ListModel.newCommand(main), 'jj new main');
        expect(ListModel.newCommand(row(localRow('my topic', 'k1'))), 'jj new \'"my topic"\'');
        expect(ListModel.newCommand(row(localRow('ümlaut', 'k1'))), "jj new 'ümlaut'");
        expect(ListModel.newCommand(row(remoteRow('main', 'origin', 'k2'))), 'jj new main@origin');
        expect(ListModel.newCommand(row(localRow('v1.0', 'k1'), kind: RefKind.tag)), 'jj new v1.0');
        final BookmarkRow remoteTag = row(remoteRow('v1', 'origin', 'k1'), kind: RefKind.tag);
        expect(
          ListModel.newCommand(remoteTag),
          'jj new v1@origin',
        );
        // A tag row's track verbs are jj tag's.
        expect(
          remoteTag.trackAction?.command,
          'jj tag untrack v1@origin',
        );
        expect(
          row(remoteRow('v1', 'origin', 'k1', tracked: false), kind: RefKind.tag).trackAction?.command,
          'jj tag track v1@origin',
        );
      },
    );

    test(
      'New runs on the ref name, its target the pending change; Delete… without a tracked remote deletes at once',
      () async {
        final BookmarkRig rig = await _rig(<Bookmark>[
          localRow('wip', 'k0'),
          remoteRow('wip', 'origin', 'k0', tracked: false, synced: false),
          remoteRow('wip', 'git', 'k0'),
        ]);
        final BookmarkRow wip = _row(rig, 'wip');
        await rig.model.newHere(wip);
        final BookmarkRow wipOrigin = _row(rig, 'wip@origin');
        await rig.model.newHere(wipOrigin);
        rig.model.delete(_row(rig, 'wip@origin'));
        rig.model.delete(_row(rig, 'wip'));
        await pumpEventQueue();
        final List<GraphAction> ran = rig.actions.ran;
        expect(ran.map((a) => a.command), <String>[
          'jj new wip',
          'jj new wip@origin',
          'jj bookmark delete wip',
        ]);
        final List<GraphNew> news = ran.whereType<GraphNew>().toList();
        expect(news.map((a) => '${a.parents} ${a.revsets} ${a.revsetTarget}'), <String>[
          '[] [wip] k0',
          '[] [wip@origin] k0',
        ]);
        expect(news.first.pendingKeys, <String>{'k0'});
        expect(rig.deletes.pending, isNull);
      },
    );

    test('a tag row maps jj tag list --all-remotes: a remote tag is a remote row without distances', () {
      final Bookmark local = tagRow(
        const Tag(
          name: 'v1',
          target: 'k1',
          targetCommitId: 'c1',
          targetPrefixLen: 2,
          targetOffset: 1,
          kind: LocalTag(),
          conflicted: false,
          synced: true,
        ),
      );
      expect((local.name, local.target, local.targetCommitId, local.synced), ('v1', 'k1', 'c1', true));
      expect((local.targetPrefixLen, local.targetOffset), (2, 1));
      expect(local.kind, isA<LocalBookmark>());
      final Bookmark remote = tagRow(
        const Tag(name: 'v1', target: 'k2', kind: RemoteTag('origin', tracked: true), conflicted: true, synced: false),
      );
      final kind = remote.kind as RemoteBookmark;
      expect(
        (kind.remoteName, kind.tracked, kind.ahead, kind.behind, remote.conflicted),
        ('origin', true, null, null, true),
      );
      expect(bookmarkRowState(remote, <Bookmark>[remote], divergent: false).$1, BookmarkRowState.conflicted);
      // A tracked remote tag that points elsewhere has no distances: it differs, never diverged.
      final Bookmark moved = tagRow(
        const Tag(name: 'v1', target: 'k2', kind: RemoteTag('origin', tracked: true), conflicted: false, synced: false),
      );
      expect(bookmarkRowState(moved, <Bookmark>[moved], divergent: false).$1, BookmarkRowState.differs);
    });

    test('ListModel.tag lists tags: its rows carry the tag kind', () async {
      final rig = BookmarkRig(FakeBookmarkListSource(<Bookmark>[localRow('v1', 'k1')]), kind: RefKind.tag);
      addTearDown(rig.dispose);
      await pumpEventQueue();
      expect(rig.model.kind, RefKind.tag);
      final BookmarkRow v1 = rig.model.rows.single;
      expect(v1.kind, RefKind.tag);
      rig.model.delete(v1);
      await pumpEventQueue();
      expect(rig.actions.ran.single.command, 'jj tag delete v1');
    });
  });
}

/// local main (synced with main@origin), feat rewritten locally (one commit ahead of feat@origin, both on change k2),
/// the untracked release/1.5.x@origin beyond the view, and jj's `git` mirror.
List<Bookmark> _rows() => <Bookmark>[
  localRow('feat', 'k2', synced: false),
  remoteRow('feat', 'git', 'k2'),
  remoteRow(
    'feat',
    'origin',
    'k2',
    synced: false,
    ahead: const RefDistance(lower: 0, upper: 0),
    behind: const RefDistance(lower: 1, upper: 1),
  ),
  localRow('main', 'k1'),
  remoteRow('main', 'git', 'k1'),
  remoteRow('main', 'origin', 'k1'),
  remoteRow('release/1.5.x', 'origin', 'hid', tracked: false, synced: false),
];

Future<BookmarkRig> _rig(List<Bookmark> rows, {GraphLayoutReply? respond}) async {
  final rig = BookmarkRig(FakeBookmarkListSource(rows), respond: respond);
  addTearDown(rig.dispose);
  await pumpEventQueue();
  return rig;
}

BookmarkRow _row(BookmarkRig rig, String display) => rig.model.rows.singleWhere((r) => r.display == display);
