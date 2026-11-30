// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:zanshin/src/features/graph/graph_cuts.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';

import 'fake_content.dart';

/// The scale sizes of the catalogue and the tests (Story 10.1 item 13(b)).
const syntheticSizes = <int>[10000, 50000, 100000];

/// A deterministic synthetic layout of [nodeCount] nodes over [lanes] columns (≥ 100 by default), seeded by [seed]:
/// several cards per row, branches, merges, indirect edges and Missing stubs. With [free] the rows are spread in
/// 1/16 pitch units (U = 16) by seeded gaps of one to two and a half pitches, and every 25 rows above the root make one
/// day bucket; the topology and columns stay the same. Every node carries [fakeContent] and [fakeRefs].
///
/// This is test and demo data written directly as a layout (the spike's 10k–100k outputs are not committed), not a
/// layout of a topology; the invariant checker gates it like every fixture.
///
/// With [longGapEvery] > 0 (Free only, Story 10.31's long history) every [longGapEvery]-th row starts after a quiet
/// stretch of 40 pitches and 400 days, and the rows come back shortened as the worker's layout shortens them
/// ([GraphCuts]). Keep it a multiple of 25 so the gaps fall between day buckets.
RecordedGraphLayout syntheticLayout(
  int nodeCount, {
  bool free = false,
  int seed = 101,
  int lanes = 120,
  int longGapEvery = 0,
}) {
  assert(longGapEvery % 25 == 0, 'a long gap starts a day bucket');
  final topology = _SyntheticTopology(nodeCount, seed: seed, lanes: lanes);
  return _SyntheticLayout(topology, free: free, seed: seed, longGapEvery: longGapEvery).layout();
}

/// Turns a [_SyntheticTopology] into a [RecordedGraphLayout]: row positions, nodes, edges, day buckets and cuts.
class _SyntheticLayout {
  /// Lays out [_topology] in Free or Compact mode ([free]); [seed] seeds the gaps and the Missing stubs.
  _SyntheticLayout(this._topology, {required bool free, required int seed, required this._longGapEvery})
    : _free = free,
      _unit = free ? 16 : 1,
      _gaps = math.Random(seed + 1),
      _missing = math.Random(seed + 2),
      _y = Int32List(_topology.rowCount),
      _skippedDays = Int32List(_topology.rowCount),
      _cols = Int32List(_topology.nodeCount),
      _nodeRows = Int32List(_topology.nodeCount),
      _parentCounts = Int32List(_topology.nodeCount),
      _elided = Uint8List(_topology.nodeCount);

  final _SyntheticTopology _topology;
  final bool _free;
  final int _longGapEvery;
  final int _unit;
  final math.Random _gaps;
  final math.Random _missing;

  /// The y of each row.
  final Int32List _y;

  /// The days skipped by the long gaps up to and including each row.
  final Int32List _skippedDays;

  final _keys = <String>[];
  final Int32List _cols;
  final Int32List _nodeRows;
  final Int32List _parentCounts;
  final Uint8List _elided;
  final _timestamps = <int?>[];
  final _edgeChildren = <int>[];
  final _edgeParents = <int>[];
  final _edgeKinds = <GraphEdgeKind>[];
  final _edgeShapes = <GraphEdgeShape>[];
  final _bucketValues = <int>[];
  final _bucketFirstRows = <int>[];
  final _bucketLastRows = <int>[];
  var _colCount = 0;

  /// The layout of the topology.
  RecordedGraphLayout layout() {
    final int nodeCount = _topology.nodeCount;
    final int rowCount = _topology.rowCount;
    _spreadRows();
    for (var i = 0; i < nodeCount; i++) {
      _emitNode(i);
    }
    if (_free) {
      _emitBuckets();
    }
    // The long history comes back shortened, as BackendGraphLayout shortens a worker layout.
    final GraphCuts cuts = _longGapEvery > 0 && _free ? GraphCuts.compute(_nodeRows, _unit) : GraphCuts.none;
    _shorten(cuts);
    return RecordedGraphLayout(
      mode: _free ? GraphMode.free : GraphMode.compact,
      unit: _unit,
      rows: nodeCount == 0 ? 0 : cuts.map(_y[rowCount - 1]) + _unit,
      colCount: _colCount,
      keys: _keys,
      cols: _cols,
      nodeRows: _nodeRows,
      parentCounts: _parentCounts,
      elided: _elided,
      timestamps: _timestamps,
      edgeChildren: Int32List.fromList(_edgeChildren),
      edgeParents: Int32List.fromList(_edgeParents),
      edgeKinds: _edgeKinds,
      edgeShapes: _edgeShapes,
      bucketValues: _bucketValues,
      bucketFirstRows: Int32List.fromList(_bucketFirstRows),
      bucketLastRows: Int32List.fromList(_bucketLastRows),
      rootIndex: nodeCount == 0 ? null : nodeCount - 1,
      workingCopyIndex: nodeCount == 0 ? null : nodeCount - 1 - _topology.head.first,
      // The root is in immutable() (GraphLayout.isImmutable).
      flags: nodeCount == 0 ? null : (Uint8List(nodeCount)..[nodeCount - 1] = RecordedGraphLayout.flagImmutable),
      contents: <GraphCommitContent?>[for (var i = 0; i < nodeCount; i++) fakeContent(i, _keys[i])],
      refs: <List<GraphRef>>[for (var i = 0; i < nodeCount; i++) fakeRefs(i, _keys[i])],
    );
  }

  /// Free: one day per 25 row indices above the root (which is in no day), oldest first.
  void _emitBuckets() {
    final int rowCount = _topology.rowCount;
    for (var first = 1; first < rowCount; first += 25) {
      _bucketValues.add(_baseMidnight + (_bucketValues.length + _skippedDays[first]) * 86400000);
      _bucketFirstRows.add(_y[first]);
      _bucketLastRows.add(_y[math.min(first + 24, rowCount - 1)]);
    }
  }

  /// Emits the edges of node [i] (id [id]) to its parents.
  void _emitEdges(int i, int id) {
    final Int32List laneOf = _topology.laneOf;
    final List<int> parents = _topology.parents[id];
    for (var position = 0; position < parents.length; position++) {
      final int parent = parents[position];
      _edgeChildren.add(i);
      _edgeParents.add(_topology.nodeCount - 1 - parent);
      // WHY: each call draws a new random number.
      // ignore: extra_lints/prefer_moving_to_variable
      _edgeKinds.add(_missing.nextDouble() < .05 ? GraphEdgeKind.indirect : GraphEdgeKind.direct);
      _edgeShapes.add(switch (position) {
        0 when laneOf[parent] == laneOf[id] => GraphEdgeShape.straight,
        0 => GraphEdgeShape.branchOff,
        _ => GraphEdgeShape.merge,
      });
    }
  }

  /// Emits node [i] and its edges.
  void _emitNode(int i) {
    final int id = _topology.nodeCount - 1 - i;
    final int lane = _topology.laneOf[id];
    final int row = _topology.rowOf[id];
    _keys.add('n$id');
    _cols[i] = lane;
    _colCount = math.max(_colCount, lane + 1);
    _nodeRows[i] = _y[row];
    // WHY: each call draws a new random number.
    // ignore: extra_lints/prefer_moving_to_variable
    final bool stub = id > 0 && _missing.nextDouble() < .01;
    _elided[i] = stub ? 1 : 0;
    _parentCounts[i] = _topology.parents[id].length + (stub ? 1 : 0);
    // Half an hour per row inside its day bucket (25 rows per day, below), so a card's time falls in its day.
    _timestamps.add(
      id == 0 ? null : _baseMidnight + ((row - 1) ~/ 25 + _skippedDays[row]) * 86400000 + (row - 1) % 25 * 1800000,
    );
    _emitEdges(i, id);
  }

  /// Maps the node rows and the bucket rows through [cuts].
  void _shorten(GraphCuts cuts) {
    for (var i = 0; i < _topology.nodeCount; i++) {
      _nodeRows[i] = cuts.map(_nodeRows[i]);
    }
    for (var b = 0; b < _bucketValues.length; b++) {
      _bucketFirstRows[b] = cuts.map(_bucketFirstRows[b]);
      _bucketLastRows[b] = cuts.map(_bucketLastRows[b]);
    }
  }

  /// Free: strictly increasing y with gaps of 16–40 (one to two and a half pitches), so every invariant still holds.
  void _spreadRows() {
    for (var r = 1; r < _topology.rowCount; r++) {
      final bool longGap = _free && _longGapEvery > 0 && r > 1 && (r - 1) % _longGapEvery == 0;
      _skippedDays[r] = _skippedDays[r - 1] + (longGap ? 400 : 0);
      _y[r] = _free ? _y[r - 1] + 16 + _gaps.nextInt(25) + (longGap ? 40 * 16 : 0) : r;
    }
  }
}

/// The topology of a synthetic layout, grown row by row: several cards per row, branches and merges.
///
/// Generated bottom-up: id 0 is the root (the oldest); the layout's node index is nodeCount − 1 − id.
class _SyntheticTopology {
  /// Grows [nodeCount] nodes over [lanes] columns from the random numbers of [seed].
  _SyntheticTopology(this.nodeCount, {required int seed, required int lanes})
    : _rng = math.Random(seed),
      _lanes = lanes,
      rowOf = Int32List(nodeCount),
      laneOf = Int32List(nodeCount),
      parents = List<List<int>>.generate(nodeCount, (_) => const <int>[]),
      head = Int32List(lanes)..fillRange(0, lanes, -1) {
    if (nodeCount > 0) {
      _place(0, 0, const <int>[]);
      head[0] = 0;
      _active.add(0);
    }
    while (_made < nodeCount) {
      if (_growRow()) {
        rowCount++;
      }
    }
  }

  /// The number of nodes.
  final int nodeCount;

  /// The row of each node, by id.
  final Int32List rowOf;

  /// The lane (column) of each node, by id.
  final Int32List laneOf;

  /// The parent ids of each node, by id.
  final List<List<int>> parents;

  /// The id of each lane's newest node, or -1 for a lane that has none.
  final Int32List head;

  final math.Random _rng;
  final int _lanes;

  /// The lanes that have a head, in the order they got one.
  final _active = <int>[];

  /// The lanes that got a node in the row being grown.
  final _used = <int>{};

  /// The lanes that end after the row being grown.
  final _ended = <int>{};

  /// The number of rows; while the topology grows, the row being grown.
  var rowCount = 1;

  /// The number of nodes placed so far.
  var _made = 0;

  /// Makes the row's new nodes the heads of their lanes, then ends the lanes that end; a lane taken over in this row
  /// keeps its new head.
  void _advanceHeads() {
    for (int id = _made - _used.length; id < _made; id++) {
      if (head[laneOf[id]] < 0) {
        _active.add(laneOf[id]);
      }
      head[laneOf[id]] = id;
    }
    for (final int lane in _ended.difference(_used)) {
      head[lane] = -1;
      _active.remove(lane);
    }
  }

  /// Grows the current row by one to four slots; returns whether it placed a node, as an empty row is grown again.
  bool _growRow() {
    _used.clear();
    _ended.clear();
    final int k = const <int>[1, 1, 1, 2, 2, 2, 3, 3, 4, 4][_rng.nextInt(10)];
    for (var slot = 0; slot < k && _made < nodeCount; slot++) {
      _growSlot();
    }
    if (_used.isEmpty) {
      return false;
    }
    _advanceHeads();
    return true;
  }

  /// Grows one slot of the current row: a branch into a free lane, a merge or a commit on an active lane.
  void _growSlot() {
    final double p = _rng.nextDouble();
    final freeLanes = <int>[
      for (var lane = 1; lane < _lanes; lane++)
        if (head[lane] < 0 && !_used.contains(lane)) lane,
    ];
    if (p < .12 && freeLanes.isNotEmpty) {
      _placeBranch(freeLanes);
    } else if (p < .22 && _active.length >= 2) {
      _placeMerge();
    } else {
      _placeCommit();
    }
  }

  /// Places node [_made] in [row] on [lane] with the parents [of].
  void _place(int row, int lane, List<int> of) {
    rowOf[_made] = row;
    laneOf[_made] = lane;
    parents[_made] = of;
    _made++;
  }

  /// Places a branch off an active lane into one of [freeLanes].
  void _placeBranch(List<int> freeLanes) {
    final int from = _active[_rng.nextInt(_active.length)];
    final int lane = _rng.nextDouble() < .7 ? freeLanes.first : freeLanes[_rng.nextInt(freeLanes.length)];
    _used.add(lane);
    _place(rowCount, lane, <int>[head[from]]);
  }

  /// Places a commit, mostly on the trunk and the lanes next to it, so every row of the left columns is busy; places
  /// nothing when its lane already has a node in this row.
  void _placeCommit() {
    final near = <int>[
      for (final lane in _active)
        if (lane < 3) lane,
    ];
    // WHY: each call draws a new random number.
    // ignore: extra_lints/prefer_moving_to_variable
    final int lane = _rng.nextDouble() < .8 && near.isNotEmpty
        ? near[_rng.nextInt(near.length)]
        : _active[_rng.nextInt(_active.length)];
    if (_used.contains(lane)) {
      return;
    }
    _used.add(lane);
    _place(rowCount, lane, <int>[head[lane]]);
    // WHY: each call draws a new random number.
    // ignore: extra_lints/prefer_moving_to_variable
    if (lane != 0 && _rng.nextDouble() < .04) {
      _ended.add(lane);
    }
  }

  /// Places a merge of two active lanes; places nothing when both draws pick the same lane or the lane merged into
  /// already has a node in this row.
  void _placeMerge() {
    // WHY: each call draws a new random number.
    // ignore: extra_lints/prefer_moving_to_variable
    final int into = _active[_rng.nextInt(_active.length)];
    // WHY: each call draws a new random number.
    // ignore: extra_lints/prefer_moving_to_variable
    final int other = _active[_rng.nextInt(_active.length)];
    if (other == into || _used.contains(into)) {
      return;
    }
    _used.add(into);
    _place(rowCount, into, <int>[head[into], head[other]]);
    if (other != 0 && _rng.nextBool()) {
      _ended.add(other);
    }
  }
}

/// A UTC midnight, the synthetic layouts' oldest day.
const _baseMidnight = 1789948800000;
