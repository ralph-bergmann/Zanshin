// SPDX-License-Identifier: MIT

import 'dart:typed_data';

import 'graph_grid_view.dart';
import 'layout_engine.dart';
import 'layout_input.dart';

// Commit stacks (Story 4.13): docs/graph-layout.md §4.8 over a finished ungrouped layout — linear
// runs grouped into stack nodes, the columns kept, only the rows recomputed. Flat typed arrays and
// CSR, no per-node objects, and no sort: every order comes from the ungrouped visit order or the
// free walk.

/// Request bits per node: named in `expanded`, `collapsed` or `keep_open`.
const _markExpanded = 1;
const _markCollapsed = 2;
const _markKeepOpen = 4;

/// The stack pass of docs/graph-layout.md §4.8 over [engine], a finished ungrouped layout (every
/// phase of `computeGraphGrid` run): the runs and their state (steps 1–3), the grouped graph G′
/// with the fixed columns (steps 4–5), its least rows (step 6), and its routes, `blocked` flags and
/// buckets (step 7). Public for the engine's tests; callers use `computeGraphGrid`.
final class StackLayout {
  /// The pass over [engine] with the facts and request of [stacks], which must be valid
  /// ([validateStackInput]); [run] computes it.
  StackLayout(this.engine, this.stacks) : n = engine.n, unit = engine.unit;

  /// The finished ungrouped layout.
  final LayoutEngine engine;

  /// The facts and the resolved request.
  final StackInput stacks;

  /// n, the topology nodes.
  final int n;

  /// U (§1).
  final int unit;

  /// R, the runs (§4.8 steps 1–3: the runs and their state).
  late final int runCount;

  /// The runs' member CSR offsets (R + 1); the runs are ordered by their newest member.
  late final Int32List runStart;

  /// Every run's members, oldest (m_1) first.
  late final Int32List runMembers;

  /// Each run's state: [GraphGridView.runExpanded] or [GraphGridView.runCollapsed].
  late final Uint8List runState;

  /// Each run's stack node, or −1 for an expanded run.
  late final Int32List runNode;

  /// Each topology node's run, or −1.
  late final Int32List nodeRun;

  /// S, the stack nodes n … n + S − 1 (the collapsed runs, in run order).
  late final int stackCount;

  /// Each stack node's run (S entries).
  late final Int32List stackRun;

  /// 1 for a hidden node (a member of a collapsed run).
  late final Uint8List hidden;

  /// img(v): v itself, or the stack node of a hidden node's run (n entries).
  late final Int32List image;

  /// n + S, the nodes of the grouped graph G′ (§4.8 steps 4–5).
  late final int nodeTotal;

  /// The grouped edges' CSR offsets by child (n + S + 1); a hidden node has none.
  late final Int32List edgeStart;

  /// Each grouped edge's parent, in §3's order (child ascending, then position).
  late final Int32List edgeFrom;

  /// Each grouped edge's child.
  late final Int32List edgeTo;

  /// Each grouped edge's kind ([parentDirect] or [parentIndirect]).
  late final Uint8List edgeKind;

  /// The grouped children's CSR offsets (n + S + 1).
  late final Int32List childStart;

  /// The grouped children of every node, ascending per node.
  late final Int32List childIdx;

  /// The grouped edge's position among its child's grouped parents, per entry of [childIdx].
  late final Int32List childPos;

  /// Each grouped node's lane (a stack node: its newest member's); −1 for a hidden node.
  late final Int32List laneOf;

  /// Each grouped node's column (a stack node: its newest member's); −1 for a hidden node.
  late final Int32List colOf;

  /// The grouped nodes in the ungrouped visit order through img: ascending in Y (§4.8 steps 6–7:
  /// rows, routes, buckets).
  late final Int32List levelOrder;

  /// y′, the grouped rows; −1 for a hidden node.
  late final Int64List rowOf;

  /// How many sweeps step 6 took until every (C) constraint held.
  late final int sweeps;

  /// `blocked` per grouped edge (0 or 1).
  late final Uint8List blocked;

  /// The route per grouped edge.
  late final Uint8List routes;

  /// max y′ + U, or 0 without nodes.
  late final int rows;

  /// The ungrouped `lanes`.
  late final int lanes;

  /// `free`'s day buckets over W′: each bucket's value; empty in `compact`.
  var bucketValue = Int64List(0);

  /// Each bucket's least member y′.
  var bucketStart = Int64List(0);

  /// Each bucket's largest member y′.
  var bucketEnd = Int64List(0);

  // (C)'s constraints by target while they are built: counted, then filled.
  late Int32List _cStart;
  Int32List? _cCursor;
  late Int32List _cSource;
  late Int64List _cDelta;

  /// §4.8 steps 1–7, bench phase `stacks`.
  void run() {
    _runs();
    _state();
    _graph();
    _rows();
    _route();
    _buckets();
  }

  /// The grid buffer of the grouped layout (format version [GraphGridView.stackFormatVersion]).
  Uint8List toGrid() => writeStackGrid(
    mode: engine.mode,
    unit: unit,
    rows: rows,
    lanes: lanes,
    nodeRows: rowOf,
    nodeLanes: laneOf,
    nodeCols: colOf,
    nodeDays: _nodeDays(),
    edgeFroms: edgeFrom,
    edgeTos: edgeTo,
    edgeKinds: edgeKind,
    edgeRoutes: routes,
    edgeBlocked: blocked,
    bucketValues: bucketValue,
    bucketStarts: bucketStart,
    bucketEnds: bucketEnd,
    nodeRuns: nodeRun,
    runStates: runState,
    runNodes: runNode,
    runStarts: runStart,
    runMembers: runMembers,
  );

  /// The newest member m_k of run [r].
  int _newest(int r) => runMembers[runStart[r + 1] - 1];

  /// The first grouped parent fp′([v]), or −1.
  int _firstParent(int v) => edgeStart[v] < edgeStart[v + 1] ? edgeFrom[edgeStart[v]] : -1;

  /// Steps 1–2: the candidates, the links and the runs, numbered by newest member ascending.
  void _runs() {
    final Int32List fp = engine.fp;
    final Uint8List cand = _candidates();
    // link(i) = c; linked[c] = 1 ⇔ c is some node's link, whose only layout parent is then fp(c).
    final next = Int32List(n)..fillRange(0, n, -1);
    final linked = Uint8List(n);
    _link(cand, next, linked);
    // A run's newest member is linked and links on to nothing: ascending i numbers the runs.
    var runCount = 0;
    var memberCount = 0;
    for (var i = 0; i < n; i++) {
      if (linked[i] == 0 || next[i] >= 0) {
        continue;
      }
      runCount++;
      memberCount++;
      for (var v = i; linked[v] != 0; v = fp[v]) {
        memberCount++;
      }
    }
    final runStart = Int32List(runCount + 1);
    final runMembers = Int32List(memberCount);
    final nodeRun = Int32List(n)..fillRange(0, n, -1);
    runStart[runCount] = _fillRuns(next, linked, runStart, runMembers, nodeRun);
    this.runCount = runCount;
    this.runStart = runStart;
    this.runMembers = runMembers;
    this.nodeRun = nodeRun;
  }

  /// Step 1: 1 for each candidate — a non-root node in no working copy and without refs, with one
  /// direct parent and one child.
  Uint8List _candidates() {
    final LayoutInput input = engine.input;
    final Uint8List isRoot = input.isRoot;
    final Int32List parStart = input.parStart;
    final Uint8List parKind = input.parKind;
    final Int32List chStart = engine.chStart;
    final Int32List parentCount = stacks.parentCount;
    final Uint8List hasRef = stacks.hasRef;
    final Uint8List workingCopy = stacks.workingCopy;
    final cand = Uint8List(n);
    for (var i = 0; i < n; i++) {
      if (isRoot[i] == 0 &&
          workingCopy[i] == workingCopyNone &&
          hasRef[i] == 0 &&
          parentCount[i] == 1 &&
          parStart[i + 1] - parStart[i] == 1 &&
          parKind[parStart[i]] == parentDirect &&
          chStart[i + 1] - chStart[i] == 1) {
        cand[i] = 1;
      }
    }
    return cand;
  }

  /// Step 2's links: [next] holds each candidate's link, [linked] marks each linked node.
  void _link(Uint8List cand, Int32List next, Uint8List linked) {
    final Int32List chStart = engine.chStart;
    final Int32List chIdx = engine.chIdx;
    final Uint8List immutable = stacks.immutable;
    for (var i = 0; i < n; i++) {
      if (cand[i] == 0) {
        continue;
      }
      final int c = chIdx[chStart[i]];
      if (cand[c] != 0 && (immutable[c] != 0) == (immutable[i] != 0)) {
        next[i] = c;
        linked[c] = 1;
      }
    }
  }

  /// Fills the runs' member CSR and [nodeRun], runs by newest member ascending; returns the member
  /// count.
  int _fillRuns(Int32List next, Uint8List linked, Int32List runStart, Int32List runMembers, Int32List nodeRun) {
    final Int32List fp = engine.fp;
    var r = 0;
    var m = 0;
    for (var i = 0; i < n; i++) {
      if (linked[i] == 0 || next[i] >= 0) {
        continue;
      }
      var k = 1;
      for (var v = i; linked[v] != 0; v = fp[v]) {
        k++;
      }
      runStart[r] = m;
      // Oldest first: m_k = i goes last, m_1 (the largest index) first.
      var v = i;
      for (int j = m + k - 1; j >= m; j--) {
        runMembers[j] = v;
        nodeRun[v] = r;
        v = fp[v];
      }
      m += k;
      r++;
    }
    return m;
  }

  /// Step 3: every run's state from the request and the default, the stack nodes and img.
  void _state() {
    final Uint8List inA = _reachableFromWorkingCopy();
    final Uint8List marks = _requestMarks();
    final runState = Uint8List(runCount);
    final runNode = Int32List(runCount)..fillRange(0, runCount, -1);
    final hidden = Uint8List(n);
    final image = Int32List(n);
    for (var i = 0; i < n; i++) {
      image[i] = i;
    }
    var stackCount = 0;
    for (var r = 0; r < runCount; r++) {
      if (_isExpanded(r, marks, inA)) {
        runState[r] = GraphGridView.runExpanded;
        continue;
      }
      runState[r] = GraphGridView.runCollapsed;
      final int s = n + stackCount++;
      runNode[r] = s;
      for (int j = runStart[r]; j < runStart[r + 1]; j++) {
        hidden[runMembers[j]] = 1;
        image[runMembers[j]] = s;
      }
    }
    final stackRun = Int32List(stackCount);
    for (var r = 0; r < runCount; r++) {
      if (runNode[r] >= 0) {
        stackRun[runNode[r] - n] = r;
      }
    }
    this.runState = runState;
    this.runNode = runNode;
    this.hidden = hidden;
    this.image = image;
    this.stackCount = stackCount;
    this.stackRun = stackRun;
  }

  /// A: 1 for this workspace's @ and every node reached from it through mutable layout parents.
  Uint8List _reachableFromWorkingCopy() {
    final Int32List lpStart = engine.lpStart;
    final Int32List edgeParent = engine.edgeParent;
    final Uint8List immutable = stacks.immutable;
    final Uint8List workingCopy = stacks.workingCopy;
    final inA = Uint8List(n);
    final work = Int32List(n);
    var top = 0;
    for (var i = 0; i < n; i++) {
      if (workingCopy[i] == workingCopyThis) {
        inA[i] = 1;
        work[top++] = i;
      }
    }
    while (top > 0) {
      final int v = work[--top];
      for (int e = lpStart[v]; e < lpStart[v + 1]; e++) {
        final int p = edgeParent[e];
        if (inA[p] == 0 && immutable[p] == 0) {
          inA[p] = 1;
          work[top++] = p;
        }
      }
    }
    return inA;
  }

  /// The request bits of every node.
  Uint8List _requestMarks() {
    final marks = Uint8List(n);
    for (final int v in stacks.expandedNodes) {
      marks[v] |= _markExpanded;
    }
    for (final int v in stacks.collapsedNodes) {
      marks[v] |= _markCollapsed;
    }
    for (final int v in stacks.keepOpenNodes) {
      marks[v] |= _markKeepOpen;
    }
    return marks;
  }

  /// Whether run [r] stays expanded: a member is kept open, else m_1 is named expanded, else — when
  /// m_1 is not named collapsed — its newest member is in [inA].
  bool _isExpanded(int r, Uint8List marks, Uint8List inA) {
    final int m1 = runMembers[runStart[r]];
    var expanded = false;
    for (int j = runStart[r]; j < runStart[r + 1]; j++) {
      if (marks[runMembers[j]] & _markKeepOpen != 0) {
        expanded = true;
      }
    }
    if (!expanded) {
      if (marks[m1] & _markExpanded != 0) {
        expanded = true;
      } else if (marks[m1] & _markCollapsed == 0) {
        expanded = inA[_newest(r)] != 0;
      }
    }
    return expanded;
  }

  /// Steps 4–5: the grouped edges in §3's order, their children, and the fixed columns.
  void _graph() {
    final int total = n + stackCount;
    final int edgeTotal = _groupedEdgeCount();
    final edgeStart = Int32List(total + 1);
    final edgeFrom = Int32List(edgeTotal);
    final edgeTo = Int32List(edgeTotal);
    final edgeKind = Uint8List(edgeTotal);
    _fillGroupedEdges(edgeStart, edgeFrom, edgeTo, edgeKind);

    // Children CSR: a scan over the edges, which are ordered by child, keeps every list ascending.
    final childStart = Int32List(total + 1);
    final childIdx = Int32List(edgeTotal);
    final childPos = Int32List(edgeTotal);
    _fillGroupedChildren(edgeStart, edgeFrom, edgeTo, childStart, childIdx, childPos);

    final laneOf = Int32List(total);
    final colOf = Int32List(total);
    _fixColumns(laneOf, colOf);
    nodeTotal = total;
    this.edgeStart = edgeStart;
    this.edgeFrom = edgeFrom;
    this.edgeTo = edgeTo;
    this.edgeKind = edgeKind;
    this.childStart = childStart;
    this.childIdx = childIdx;
    this.childPos = childPos;
    this.laneOf = laneOf;
    this.colOf = colOf;
  }

  /// The number of grouped edges: every visible node's layout edges and one per stack node.
  int _groupedEdgeCount() {
    final Int32List lpStart = engine.lpStart;
    int edgeTotal = stackCount;
    for (var v = 0; v < n; v++) {
      if (hidden[v] == 0) {
        edgeTotal += lpStart[v + 1] - lpStart[v];
      }
    }
    return edgeTotal;
  }

  /// Fills the grouped edges in §3's order: a visible node's layout edges with their parents
  /// through img, then each stack node's edge to img(fp(m_1)).
  void _fillGroupedEdges(Int32List edgeStart, Int32List edgeFrom, Int32List edgeTo, Uint8List edgeKind) {
    final Int32List lpStart = engine.lpStart;
    final Int32List edgeParent = engine.edgeParent;
    final Uint8List kinds = engine.edgeKind;
    final Int32List fp = engine.fp;
    var e = 0;
    for (var v = 0; v < n; v++) {
      edgeStart[v] = e;
      if (hidden[v] != 0) {
        continue;
      }
      for (int k = lpStart[v]; k < lpStart[v + 1]; k++) {
        edgeFrom[e] = image[edgeParent[k]];
        edgeTo[e] = v;
        edgeKind[e] = kinds[k];
        e++;
      }
    }
    for (var s = 0; s < stackCount; s++) {
      final int r = stackRun[s];
      edgeStart[n + s] = e;
      edgeFrom[e] = image[fp[runMembers[runStart[r]]]];
      edgeTo[e] = n + s;
      edgeKind[e] = parentDirect;
      e++;
    }
    edgeStart[n + stackCount] = e;
  }

  /// Fills the grouped children's CSR and each child entry's position among its child's parents.
  void _fillGroupedChildren(
    Int32List edgeStart,
    Int32List edgeFrom,
    Int32List edgeTo,
    Int32List childStart,
    Int32List childIdx,
    Int32List childPos,
  ) {
    final int edgeTotal = edgeFrom.length;
    final int total = childStart.length - 1;
    for (var k = 0; k < edgeTotal; k++) {
      childStart[edgeFrom[k] + 1]++;
    }
    for (var v = 0; v < total; v++) {
      childStart[v + 1] += childStart[v];
    }
    final cursor = Int32List.fromList(childStart);
    for (var k = 0; k < edgeTotal; k++) {
      final int slot = cursor[edgeFrom[k]]++;
      childIdx[slot] = edgeTo[k];
      childPos[slot] = k - edgeStart[edgeTo[k]];
    }
  }

  /// Step 5: the ungrouped lanes and columns, −1 for a hidden node, a stack node its newest member's.
  void _fixColumns(Int32List laneOf, Int32List colOf) {
    final Int32List lane = engine.lane;
    final Int32List col = engine.col;
    for (var v = 0; v < n; v++) {
      laneOf[v] = hidden[v] != 0 ? -1 : lane[v];
      colOf[v] = hidden[v] != 0 ? -1 : col[v];
    }
    for (var s = 0; s < stackCount; s++) {
      final int newest = _newest(stackRun[s]);
      laneOf[n + s] = lane[newest];
      colOf[n + s] = col[newest];
    }
  }

  /// Step 6: the least rows y′ under (E), (F) and (C), level by level in Y.
  void _rows() {
    final int total = nodeTotal;

    // Y, and the visit order through img (ascending in Y): every grouped node once — the n + S
    // indices less the hidden ones.
    final level = Int64List(total);
    final visit = Int32List(total);
    final order = Int32List.sublistView(visit, 0, _levels(level, visit));
    levelOrder = order;
    _buildColumnConstraints(order);

    // (F), `free` only: each node's predecessor in W′ and the summed gaps of the ungrouped walk.
    final walkPrev = Int32List(total)..fillRange(0, total, -1);
    final walkDelta = Int64List(total);
    _walkPredecessors(walkPrev, walkDelta);

    // The least solution, one group of equal Y at a time; within a group, passes until nothing
    // changes (the direction alternates: it changes only the number of passes, never the result).
    // A (C) constraint with δ = −U can have its source above its target, which one sweep cannot
    // honour, so the sweeps repeat until (C) holds; values only rise and stay ≤ Y (§4.8, amended
    // 2026-11-10).
    final rowOf = Int64List(total)..fillRange(0, total, -1);
    var sweeps = 0;
    do {
      sweeps++;
      _sweep(order, level, rowOf, walkPrev, walkDelta);
    } while (_unmetColumnConstraint(rowOf));
    this.sweeps = sweeps;
    var maxRow = 0;
    for (var v = 0; v < total; v++) {
      if (rowOf[v] > maxRow) {
        maxRow = rowOf[v];
      }
    }
    var maxLane = 0;
    for (var i = 0; i < n; i++) {
      if (engine.lane[i] > maxLane) {
        maxLane = engine.lane[i];
      }
    }
    this.rowOf = rowOf;
    rows = n == 0 ? 0 : maxRow + unit;
    lanes = n == 0 ? 0 : maxLane + 1;
  }

  /// Fills [level] with each grouped node's Y and [visit] with the grouped nodes in the ungrouped
  /// visit order through img; returns how many it visited.
  int _levels(Int64List level, Int32List visit) {
    final Int64List y = engine.y;
    final Int32List visitOrder = engine.visitOrder;
    var k = 0;
    for (var j = 0; j < n; j++) {
      final int v = visitOrder[j];
      if (hidden[v] == 0) {
        level[v] = y[v];
        visit[k++] = v;
      } else if (_newest(nodeRun[v]) == v) {
        final int s = image[v];
        level[s] = y[v];
        visit[k++] = s;
      }
    }
    return k;
  }

  /// Builds (C)'s constraints by target over the grouped nodes per column, ascending in Y (a
  /// counting sort of [order] by column): one pass counts them, one fills them.
  void _buildColumnConstraints(Int32List order) {
    final int total = nodeTotal;
    final int count = order.length;
    var columns = 0;
    for (var v = 0; v < total; v++) {
      if (colOf[v] >= columns) {
        columns = colOf[v] + 1;
      }
    }
    final colStart = Int32List(columns + 1);
    for (var j = 0; j < count; j++) {
      colStart[colOf[order[j]] + 1]++;
    }
    for (var c = 0; c < columns; c++) {
      colStart[c + 1] += colStart[c];
    }
    final colCursor = Int32List.fromList(colStart);
    final colNodes = Int32List(count);
    for (var j = 0; j < count; j++) {
      final int v = order[j];
      colNodes[colCursor[colOf[v]]++] = v;
    }
    _cStart = Int32List(total + 1);
    _cCursor = null;
    _segmentConstraints(colStart, colNodes);
    for (var v = 0; v < total; v++) {
      _cStart[v + 1] += _cStart[v];
    }
    _cSource = Int32List(_cStart[total]);
    _cDelta = Int64List(_cStart[total]);
    _cCursor = Int32List.fromList(_cStart);
    _segmentConstraints(colStart, colNodes);
  }

  /// (F), `free` only: fills [walkPrev] with each grouped node's predecessor in W′ and [walkDelta]
  /// with the summed gaps of the ungrouped walk since it.
  void _walkPredecessors(Int32List walkPrev, Int64List walkDelta) {
    final Int32List? walk = engine.freeOrder;
    final Int64List? t = engine.freeT;
    if (walk != null && t != null) {
      var x = 0;
      var prev = -1;
      var prevX = 0;
      for (var j = 0; j < n; j++) {
        final int w = walk[j];
        if (j > 0) {
          x += freeStep(t[walk[j - 1]], t[w], engine.input.utcOffsetMin);
        }
        if (hidden[w] != 0 && _newest(nodeRun[w]) != w) {
          continue;
        }
        final int v = image[w];
        if (prev >= 0) {
          walkPrev[v] = prev;
          walkDelta[v] = x - prevX;
        }
        prev = v;
        prevX = x;
      }
    }
  }

  /// One sweep of step 6 over [order]: each group of equal Y in turn, until it settles.
  void _sweep(Int32List order, Int64List level, Int64List rowOf, Int32List walkPrev, Int64List walkDelta) {
    final int count = order.length;
    var start = 0;
    while (start < count) {
      final int y0 = level[order[start]];
      int end = start + 1;
      while (end < count && level[order[end]] == y0) {
        end++;
      }
      _settleGroup(start, end, order, level, rowOf, walkPrev, walkDelta);
      start = end;
    }
  }

  /// Passes over the group `order[start ..< end]`, alternating direction, until no value changes.
  void _settleGroup(
    int start,
    int end,
    Int32List order,
    Int64List level,
    Int64List rowOf,
    Int32List walkPrev,
    Int64List walkDelta,
  ) {
    var forward = true;
    var changed = true;
    var passes = 0;
    while (changed) {
      // §4.8 step 6: at most |group| + 1 passes (only constraints with δ ≤ 0 inside a group).
      assert(++passes <= end - start + 1, 'a group of equal Y did not settle');
      changed = false;
      for (var j = 0; j < end - start; j++) {
        final int v = order[forward ? start + j : end - 1 - j];
        final int value = _least(v, rowOf, walkPrev, walkDelta);
        if (value != rowOf[v]) {
          // Y solves every constraint on branch columns, so y′ never exceeds Y. A larger value means the
          // columns were built some other way, and these sweeps would never end.
          if (value > level[v]) {
            throw StateError('§4.8 (C) has no solution: node $v exceeds Y, so the columns are not branch columns');
          }
          rowOf[v] = value;
          changed = true;
        }
      }
      forward = !forward;
    }
  }

  /// The value of [v] in one pass: the maximum of 0 and of y′(source) + δ over every constraint on
  /// [v] whose source is set (≥ 0 in [rowOf]).
  int _least(int v, Int64List rowOf, Int32List walkPrev, Int64List walkDelta) {
    var value = 0;
    for (int e = edgeStart[v]; e < edgeStart[v + 1]; e++) {
      final int p = rowOf[edgeFrom[e]];
      if (p >= 0 && p + unit > value) {
        value = p + unit;
      }
    }
    final int u = walkPrev[v];
    if (u >= 0 && rowOf[u] >= 0 && rowOf[u] + walkDelta[v] > value) {
      value = rowOf[u] + walkDelta[v];
    }
    for (int c = _cStart[v]; c < _cStart[v + 1]; c++) {
      final int s = rowOf[_cSource[c]];
      if (s >= 0 && s + _cDelta[c] > value) {
        value = s + _cDelta[c];
      }
    }
    return value;
  }

  /// Whether a (C) constraint is unmet in [rowOf], where every node is set after a sweep.
  bool _unmetColumnConstraint(Int64List rowOf) {
    for (var v = 0; v < nodeTotal; v++) {
      for (int c = _cStart[v]; c < _cStart[v + 1]; c++) {
        if (rowOf[_cSource[c]] + _cDelta[c] > rowOf[v]) {
          return true;
        }
      }
    }
    return false;
  }

  /// (C) of step 6 (amended 2026-11-10) over the per-column lists [colNodes] (CSR [colStart]): for
  /// each two adjacent segments, S below (top u) and T above (lowest h), with t = fp′(h):
  /// y′(t) ≥ y′(u) and y′(t) ≥ y′(c) − U, or without t, y′(h) ≥ y′(u) + U and y′(h) ≥ y′(c), for every
  /// grouped edge (x, c) with x in S and pos ≥ 1. Counts per target while [_cCursor] is null, fills
  /// afterwards.
  void _segmentConstraints(Int32List colStart, Int32List colNodes) {
    final int columns = colStart.length - 1;
    for (var c = 0; c < columns; c++) {
      int segment = colStart[c];
      for (int j = colStart[c] + 1; j < colStart[c + 1]; j++) {
        final int h = colNodes[j];
        final int parent = _firstParent(h);
        if (parent == colNodes[j - 1]) {
          continue;
        }
        _addSegmentConstraints(h, parent, colNodes, segment, j);
        segment = j;
      }
    }
  }

  /// (C) between the segment `colNodes[segment ..< j]` below and the segment above, whose lowest
  /// node is `h = colNodes[j]` with t = [parent] (−1 without t).
  void _addSegmentConstraints(int h, int parent, Int32List colNodes, int segment, int j) {
    final target = parent < 0 ? h : parent;
    final int below = parent < 0 ? unit : 0;
    final int merges = parent < 0 ? 0 : -unit;
    _addConstraint(target, colNodes[j - 1], below);
    for (var x = segment; x < j; x++) {
      final int node = colNodes[x];
      for (int s = childStart[node]; s < childStart[node + 1]; s++) {
        if (childPos[s] >= 1) {
          _addConstraint(target, childIdx[s], merges);
        }
      }
    }
  }

  void _addConstraint(int target, int source, int delta) {
    final Int32List? cursor = _cCursor;
    if (cursor == null) {
      _cStart[target + 1]++;
      return;
    }
    final int slot = cursor[target]++;
    _cSource[slot] = source;
    _cDelta[slot] = delta;
  }

  /// Step 7: §4.4 `blocked` over per-lane y′ lists and §4.5 routes on G′, with the fixed lanes.
  void _route() {
    final (Int32List laneYStart, Int64List laneYs) = _laneYLists();
    final int edgeTotal = edgeFrom.length;
    final blocked = Uint8List(edgeTotal);
    final routes = Uint8List(edgeTotal);
    for (var e = 0; e < edgeTotal; e++) {
      final int p = edgeFrom[e];
      final int i = edgeTo[e];
      final int lp = laneOf[p];
      if (laneOf[i] == lp) {
        routes[e] = routeStraight;
        continue;
      }
      // First y′ > y′(p) in lane(p)'s list.
      final int end = laneYStart[lp + 1];
      final int lo = _firstAbove(laneYs, laneYStart[lp], end, rowOf[p]);
      if (lo < end && laneYs[lo] <= rowOf[i]) {
        blocked[e] = 1;
      }
      routes[e] = e - edgeStart[i] >= 1 && blocked[e] == 0 ? routeMerge : routeBranchOff;
    }
    this.blocked = blocked;
    this.routes = routes;
  }

  /// The per-lane y′ lists in CSR, each ascending.
  (Int32List, Int64List) _laneYLists() {
    final int total = nodeTotal;
    final Int32List order = levelOrder;
    final int count = order.length;
    var laneCount = 0;
    for (var v = 0; v < total; v++) {
      if (laneOf[v] >= laneCount) {
        laneCount = laneOf[v] + 1;
      }
    }
    // [order] is ascending in Y, and within a lane y′ ascends with Y, so each list comes out sorted.
    final laneYStart = Int32List(laneCount + 1);
    for (var j = 0; j < count; j++) {
      laneYStart[laneOf[order[j]] + 1]++;
    }
    for (var l = 0; l < laneCount; l++) {
      laneYStart[l + 1] += laneYStart[l];
    }
    final cursor = Int32List.fromList(laneYStart);
    final laneYs = Int64List(count);
    for (var j = 0; j < count; j++) {
      final int v = order[j];
      laneYs[cursor[laneOf[v]]++] = rowOf[v];
    }
    return (laneYStart, laneYs);
  }

  /// The first index in `laneYs[from ..< to]`, which ascends, whose value is above [yp]; [to] when
  /// there is none.
  int _firstAbove(Int64List laneYs, int from, int to, int yp) {
    var lo = from;
    var hi = to;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (laneYs[mid] <= yp) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Step 7, `free` only: §4.2 step 4's day buckets over W′ — the visible non-root nodes and the
  /// stack nodes, a stack node in the day of T(m_k). T and y′ never decrease along W′.
  void _buckets() {
    final Int32List? walk = engine.freeOrder;
    final Int64List? t = engine.freeT;
    if (walk == null || t == null) {
      return;
    }
    final LayoutInput input = engine.input;
    final Uint8List isRoot = input.isRoot;
    final int utcOffsetMin = input.utcOffsetMin;
    var count = 0;
    var last = 0;
    for (var j = 0; j < n; j++) {
      final int w = walk[j];
      if (_offGroupedWalk(w, isRoot)) {
        continue;
      }
      final int key = dayKey(t[w], utcOffsetMin);
      if (count == 0 || key != last) {
        count++;
        last = key;
      }
    }
    final bucketValue = Int64List(count);
    final bucketStart = Int64List(count);
    final bucketEnd = Int64List(count);
    var b = -1;
    for (var j = 0; j < n; j++) {
      final int w = walk[j];
      if (_offGroupedWalk(w, isRoot)) {
        continue;
      }
      final int key = dayKey(t[w], utcOffsetMin);
      final int y = rowOf[image[w]];
      if (b < 0 || key != bucketValue[b]) {
        b++;
        bucketValue[b] = key;
        bucketStart[b] = y;
      }
      bucketEnd[b] = y;
    }
    this.bucketValue = bucketValue;
    this.bucketStart = bucketStart;
    this.bucketEnd = bucketEnd;
  }

  /// Whether walk node [w] has no place in W′: a root, or a hidden node other than its run's newest
  /// member.
  bool _offGroupedWalk(int w, Uint8List isRoot) => isRoot[w] != 0 || (hidden[w] != 0 && _newest(nodeRun[w]) != w);

  /// The day key of every grouped node (Story 4.14): an input node's own — hidden ones included —
  /// and a stack node its newest member's.
  Int64List _nodeDays() {
    final Int64List own = engine.nodeDays();
    final days = Int64List(rowOf.length)..setRange(0, n, own);
    for (var r = 0; r < runNode.length; r++) {
      if (runNode[r] >= 0) {
        days[runNode[r]] = own[runMembers[runStart[r + 1] - 1]];
      }
    }
    return days;
  }
}
