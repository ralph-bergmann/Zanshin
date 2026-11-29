// SPDX-License-Identifier: MIT

// Story 4.13's invariant checks (docs/graph-layout.md §4.8, §7.3 as amended): a naive, literal
// reading of the run rule and the state, every grouped edge, I1–I7, y′ ≤ y, the rows as the least
// solution of the constraints — rebuilt from scratch with library sorts and a plain fixed-point
// iteration, independent of the engine's level sweep — the branch checks over the grouped rows, and
// the seeded stack-shaped DAGs they run on.

import 'dart:math';
import 'dart:typed_data';

import 'package:zanshin_core/src/graph_layout/graph_grid_view.dart';
import 'package:zanshin_core/src/graph_layout/layout_engine.dart';
import 'package:zanshin_core/src/graph_layout/layout_input.dart';
import 'package:zanshin_core/src/graph_layout/layout_mode.dart';

import 'invariants.dart' show clampedT, layoutParents, naiveBranches, naiveContinuations;
import 'support/spec_json.dart';

/// A run of §4.8 read literally: its members, oldest first, and whether it is collapsed.
typedef NaiveRun = ({List<int> members, bool collapsed});

/// §4.8 steps 1–3, literally: the candidates, the maximal link chains of at least two members
/// (ordered by newest member), and each run's state under [s]'s request.
List<NaiveRun> naiveRuns(LayoutInput g, StackInput s) {
  final List<List<int>> lp = layoutParents(g);
  final List<List<int>> chains = _chains(g, s, lp);
  final Set<int> inA = _reachedFromWorkingCopy(s, lp);
  final Set<int> ex = s.expandedNodes.toSet();
  final Set<int> co = s.collapsedNodes.toSet();
  final Set<int> ko = s.keepOpenNodes.toSet();
  return [
    for (final List<int> m in chains)
      (
        members: m,
        collapsed: !(m.any(ko.contains) || ex.contains(m.first) || (!co.contains(m.first) && inA.contains(m.last))),
      ),
  ];
}

/// The failures of §4.8 and the amended §7.3 for the grouped grid [r] laid out from [g] with [s],
/// against the ungrouped grid [off] of the same mode; empty when every check holds.
List<String> stackInvariantFailures(LayoutInput g, StackInput s, GraphGridView off, GraphGridView r) {
  final fails = <String>[];
  final int n = g.n;
  final List<NaiveRun> runs = naiveRuns(g, s);
  final List<NaiveRun> stacks = [
    for (final NaiveRun run in runs)
      if (run.collapsed) run,
  ];
  final int total = n + stacks.length;
  _checkHeader(fails, off, r, n, stacks.length, runs.length);
  if (fails.isNotEmpty) {
    return fails;
  }
  _check(fails, r.lanes == off.lanes, 'I7 lanes ${r.lanes} ≠ ${off.lanes}');

  // The runs, their state and stack nodes, and img.
  final List<int> image = List.generate(n, (i) => i);
  final stackOf = <int, NaiveRun>{};
  _checkRuns(fails, r, runs, stacks, image, stackOf);
  if (fails.isNotEmpty) {
    return fails;
  }

  // Y, hidden members, I7, y′ ≤ Y.
  final Int32List y = r.nodeRows;
  final List<int> big = List.filled(total, 0);
  final List<bool> visible = List.filled(total, true);
  _checkPositions(fails, off, r, image, stackOf, big, visible);
  final Iterable<int> live = Iterable<int>.generate(total).where((v) => visible[v]);
  _check(fails, r.rows == (n == 0 ? 0 : live.map((v) => y[v]).reduce(max) + r.unit), 'rows = max y′ + U');

  // G′'s edges in §3's order, with their pos.
  final List<List<int>> lp = layoutParents(g);
  final List<(int, int, int, int)> edges = _groupedEdges(g, lp, image, visible, stacks); // (parent, child, kind, pos)
  _check(fails, r.edgeCount == edges.length, 'edge count ${r.edgeCount} ≠ ${edges.length}');
  if (fails.isNotEmpty) {
    return fails;
  }
  final List<int> fp = _checkedFirstParents(fails, r, edges, total);

  // The rows: the least solution of (E), (F) and (C), by a plain fixed-point iteration.
  final List<int>? walk = r.mode == LayoutMode.free ? _freeWalk(g, image, stackOf, n, total) : null;
  final List<(int, int, int)> constraints = _rowConstraints(g, r, edges, walk, stackOf, live, fp, big);
  _checkLeastSolution(fails, r, constraints, big, live);

  // I1–I4 on G′, `blocked` literally.
  _checkLanes(fails, r, edges, live);
  fails.addAll(_groupedBranchFailures(g, off, r, y, live, edges, fp, stackOf));

  // I5 / I6 over W′.
  if (walk == null) {
    _check(fails, r.bucketCount == 0, 'I5 compact: no buckets');
  } else {
    _checkWalk(fails, g, r, lp, walk, stackOf);
  }

  // With nothing collapsed the grouped layout is the ungrouped one.
  if (stacks.isEmpty) {
    _checkAllExpanded(fails, off, r);
  }
  return fails;
}

/// How many runs of [g] (any state) are split in [off]: their members do not share a column. It is
/// always 0 (§4.8 step 4, amended 2026-11-10: a run is a piece of one branch).
int splitRuns(LayoutInput g, StackInput s, GraphGridView off) => naiveRuns(g, s).where((run) {
  final int col = off.nodeCols[run.members.first];
  return run.members.any((m) => off.nodeCols[m] != col);
}).length;

/// A random stack-shaped graph (the last node the root): mostly chains, broken by refs, working
/// copies, the immutable boundary, merges, forks and Indirect child edges, with Indirect,
/// multi-Indirect and Missing parent gaps, non-monotonic timestamps now and then, and, with
/// [split] true, a run rewired in beside its parent's merge reservation, the shape that could split a
/// run before §4.8 step 4 was amended on 2026-11-10; [splitRuns] asserts no run is split any more.
({LayoutInput input, SpecStackFacts facts}) randomStackGraph(Random rnd, int n, {bool split = false}) {
  final double pFork = [0.0, 0.08, 0.2][rnd.nextInt(3)];
  final double pMerge = [0.0, 0.06, 0.15][rnd.nextInt(3)];
  final double pGap = [0.0, 0.08, 0.2][rnd.nextInt(3)];
  final double pRef = [0.0, 0.06, 0.15][rnd.nextInt(3)];
  final int cut = n == 0 ? 0 : n ~/ 3 + rnd.nextInt(n - n ~/ 3 + 1);
  final parents = <List<Object?>>[for (var i = 0; i < n; i++) <Object?>[]];
  final counts = <int, int>{};
  for (int i = n - 2; i >= 0; i--) {
    final List<Object?> ps = _randomFirstParent(rnd, n, i, pFork, pGap);
    counts[i] = _addRandomMerge(rnd, n, i, ps, pMerge) ? 2 : 1;
    parents[i] = ps;
  }
  final List<int> priority = [for (var i = 0; i < n; i++) rnd.nextInt(3)];
  // The split shape's m2 and m1 (j + 3, j + 4), which must stay plain candidates.
  final members = <int>{};
  if (split && n >= 6) {
    _wireSplitShape(rnd, n, parents, counts, priority, members);
  }
  final Set<int> refs = _randomRefs(rnd, n, pRef, members);
  final Set<int> others = _randomOtherWorkingCopies(rnd, n, members);
  final int? at = n > 1 && rnd.nextInt(3) > 0 ? rnd.nextInt(min(n - 1, 6)) : null;
  final int? self = members.contains(at) ? null : at;
  final List<int?> ts = _randomStackTimestamps(rnd, n);
  return specStackGraph(
    parents,
    counts: counts,
    refs: refs,
    self: self,
    others: others,
    immutable: {for (var i = cut; i < n; i++) i},
    priority: priority,
    ts: ts,
    offset: const [0, 120, -300, 330, 1440][rnd.nextInt(5)],
  );
}

/// The branch checks of §7.3 (restated 2026-11-10) over the grouped rows [y] of [r]: the main branch
/// alone in column 0, one column per branch, and two branches of one column keeping one pitch between
/// their reserved rows, which [live] nodes and the grouped [edges] (with fp′ [fp]) give.
List<String> _groupedBranchFailures(
  LayoutInput g,
  GraphGridView off,
  GraphGridView r,
  Int32List y,
  Iterable<int> live,
  List<(int, int, int, int)> edges,
  List<int> fp,
  Map<int, NaiveRun> stackOf,
) {
  final int u = r.unit;
  final int n = g.n;
  final (:List<int> branchOf, :List<int> bottom, lo: _, hi: _, :int main) = naiveBranches(
    g,
    off.nodeRows,
    u,
    naiveContinuations(g, layoutParents(g)),
  );
  final int count = bottom.length;
  final List<int> columnOf = List.filled(count, -1);
  final List<int> lowest = List.filled(count, -1);
  final List<int> hi = List.filled(count, -(1 << 60));
  final fails = <String>[];
  for (final v in live) {
    _scanGroupedNode(r, y, v, _branchAt(branchOf, stackOf, n, v), columnOf, lowest, hi, fails);
  }
  for (final (int p, int c, _, int pos) in edges) {
    if (pos >= 1) {
      final int b = _branchAt(branchOf, stackOf, n, p);
      hi[b] = max(hi[b], y[c] - u);
    }
  }
  final List<int> lo = [
    for (final int h in lowest)
      if (fp[h] >= 0) y[fp[h]] + u else y[h],
  ];
  _addPitchFailures(fails, columnOf, lo, hi, main, u);
  return fails;
}

/// W′ (§4.8 step 6): §4.2's walk by (T ascending, i descending), hidden nodes dropped and each
/// newest member replaced by its stack node.
List<int> _freeWalk(LayoutInput g, List<int> image, Map<int, NaiveRun> stackOf, int n, int total) {
  final List<int> tt = clampedT(g, layoutParents(g));
  final List<int> order = List.generate(n, (i) => i)..sort((a, b) => tt[a] != tt[b] ? tt[a].compareTo(tt[b]) : b - a);
  return [
    for (final int w in order)
      if (image[w] == w) w else if (stackOf[image[w]]!.members.last == w) image[w],
  ];
}

/// X along the ungrouped walk: the steps summed (§4.8 step 6, (F)); a step across a day change is
/// at least one pitch (§4.2 free.3, amended 2026-10-31, Story 4.16).
List<int> _walkX(LayoutInput g) {
  final int n = g.n;
  final List<int> tt = clampedT(g, layoutParents(g));
  final List<int> order = List.generate(n, (i) => i)..sort((a, b) => tt[a] != tt[b] ? tt[a].compareTo(tt[b]) : b - a);
  final List<int> x = List.filled(n, 0);
  for (var k = 1; k < n; k++) {
    final int a = tt[order[k - 1]];
    final int b = tt[order[k]];
    final int gap = freeGap(b - a);
    final newDay = dayKey(a, g.utcOffsetMin) != dayKey(b, g.utcOffsetMin);
    x[order[k]] = x[order[k - 1]] + (newDay ? max(gap, modelUnits[1]) : gap);
  }
  return x;
}

bool _same(List<int> a, List<int> b) =>
    a.length == b.length && Iterable<int>.generate(a.length).every((k) => a[k] == b[k]);

int _idx(Object p) => p is Ind ? p.idx : p as int;

/// The maximal link chains of [g] under [s] with at least two members, oldest member first,
/// ordered by newest member (§4.8 steps 1–2).
List<List<int>> _chains(LayoutInput g, StackInput s, List<List<int>> lp) {
  final int n = g.n;
  final List<List<int>> children = List.generate(n, (_) => <int>[]);
  for (var i = 0; i < n; i++) {
    for (final int p in lp[i]) {
      children[p].add(i);
    }
  }
  final Set<int> linkedTo = {
    for (var i = 0; i < n; i++)
      if (_link(g, s, children, i) != null) _link(g, s, children, i)!,
  };
  final chains = <List<int>>[];
  for (var i = 0; i < n; i++) {
    if (_link(g, s, children, i) == null || linkedTo.contains(i)) {
      continue;
    }
    final members = [i];
    for (int? next = _link(g, s, children, i); next != null; next = _link(g, s, children, next)) {
      members.add(next);
    }
    chains.add(members);
  }
  return chains..sort((a, b) => a.last - b.last);
}

/// Whether node [i] of [g] is a run candidate under [s]; [children] lists every node's layout
/// children.
bool _isCandidate(LayoutInput g, StackInput s, List<List<int>> children, int i) =>
    g.isRoot[i] == 0 &&
    s.workingCopy[i] == workingCopyNone &&
    s.hasRef[i] == 0 &&
    s.parentCount[i] == 1 &&
    g.parStart[i + 1] - g.parStart[i] == 1 &&
    g.parKind[g.parStart[i]] == parentDirect &&
    children[i].length == 1;

/// The node a candidate [i] links to: its only child when that is a candidate on the same side of
/// the immutable boundary; null otherwise.
int? _link(LayoutInput g, StackInput s, List<List<int>> children, int i) {
  if (!_isCandidate(g, s, children, i)) {
    return null;
  }
  final int c = children[i].single;
  return _isCandidate(g, s, children, c) && (s.immutable[c] != 0) == (s.immutable[i] != 0) ? c : null;
}

/// A: this workspace's @ and what it reaches through mutable layout parents [lp].
Set<int> _reachedFromWorkingCopy(StackInput s, List<List<int>> lp) {
  final inA = <int>{};
  final List<int> work = [
    for (var i = 0; i < lp.length; i++)
      if (s.workingCopy[i] == workingCopyThis) i,
  ];
  inA.addAll(work);
  while (work.isNotEmpty) {
    for (final int p in lp[work.removeLast()]) {
      if (s.immutable[p] == 0 && inA.add(p)) {
        work.add(p);
      }
    }
  }
  return inA;
}

/// Records one invariant in [fails]: [message] when [ok] is false, up to eight failures.
void _check(List<String> fails, bool ok, String message) {
  if (!ok && fails.length < 8) {
    fails.add(message);
  }
}

/// Checks the stack arrays, the header echo of the ungrouped [off] and the counts of the grouped
/// grid [r]: [n] input nodes, [stackCount] stacks, [runCount] runs.
void _checkHeader(List<String> fails, GraphGridView off, GraphGridView r, int n, int stackCount, int runCount) {
  final int total = n + stackCount;
  _check(fails, r.hasStacks, 'no stack arrays');
  _check(fails, r.mode == off.mode && r.unit == off.unit, 'header echo');
  _check(
    fails,
    r.nodeCount == n && r.stackCount == stackCount && r.runCount == runCount && r.nodeRows.length == total,
    'counts: n ${r.nodeCount}/$n, S ${r.stackCount}/$stackCount, R ${r.runCount}/$runCount',
  );
}

/// Checks the [runs] of the grouped grid [r], their state and stack nodes, and fills img [image]
/// and every stack node's run [stackOf]; [stacks] are the collapsed runs.
void _checkRuns(
  List<String> fails,
  GraphGridView r,
  List<NaiveRun> runs,
  List<NaiveRun> stacks,
  List<int> image,
  Map<int, NaiveRun> stackOf,
) {
  final int n = image.length;
  final List<int> runOf = List.filled(n, -1);
  for (var k = 0; k < runs.length; k++) {
    final NaiveRun run = runs[k];
    final List<int> got = r.runMembers!.sublist(r.runStarts![k], r.runStarts![k + 1]);
    _check(fails, _same(got, run.members), 'run $k members $got ≠ ${run.members}');
    _check(
      fails,
      r.runStates![k] == (run.collapsed ? GraphGridView.runCollapsed : GraphGridView.runExpanded),
      'run $k state',
    );
    final int node = run.collapsed ? n + stacks.indexOf(run) : -1;
    _check(fails, r.runNodes![k] == node, 'run $k node ${r.runNodes![k]} ≠ $node');
    for (final int m in run.members) {
      runOf[m] = k;
      if (run.collapsed) {
        image[m] = node;
      }
    }
    if (run.collapsed) {
      stackOf[node] = run;
    }
  }
  for (var i = 0; i < n; i++) {
    _check(fails, r.nodeRuns![i] == runOf[i], 'node run $i');
  }
}

/// Checks the hidden members, I7 and y′ ≤ Y of the grouped grid [r] against the ungrouped [off],
/// and fills Y [big] and [visible] for every node of [r].
void _checkPositions(
  List<String> fails,
  GraphGridView off,
  GraphGridView r,
  List<int> image,
  Map<int, NaiveRun> stackOf,
  List<int> big,
  List<bool> visible,
) {
  final Int32List y = r.nodeRows;
  for (var i = 0; i < image.length; i++) {
    final hidden = image[i] != i;
    _check(fails, r.isHidden(i) == hidden, 'isHidden($i)');
    // Story 4.14: every input node keeps its own day key, a hidden one too.
    _check(fails, r.nodeDays[i] == off.nodeDays[i], 'day key of $i');
    if (hidden) {
      visible[i] = false;
      _check(fails, y[i] == -1 && r.nodeLanes[i] == -1 && r.nodeCols[i] == -1, 'hidden $i has a position');
      continue;
    }
    big[i] = off.nodeRows[i];
    _check(fails, r.nodeLanes[i] == off.nodeLanes[i] && r.nodeCols[i] == off.nodeCols[i], 'I7 node $i');
    _check(fails, y[i] <= off.nodeRows[i], 'y′ ≤ y at $i: ${y[i]} > ${off.nodeRows[i]}');
  }
  for (final MapEntry(key: int sNode, value: NaiveRun run) in stackOf.entries) {
    final int mk = run.members.last;
    big[sNode] = off.nodeRows[mk];
    _check(
      fails,
      r.nodeLanes[sNode] == off.nodeLanes[mk] && r.nodeCols[sNode] == off.nodeCols[mk],
      'I7 stack $sNode',
    );
    _check(fails, y[sNode] <= off.nodeRows[mk], 'y′ ≤ y(m_k) at stack $sNode');
    _check(fails, r.nodeDays[sNode] == off.nodeDays[mk], 'day key of stack $sNode = its newest member\'s');
  }
  _check(fails, r.rows <= off.rows, 'rows ${r.rows} > ${off.rows}');
}

/// G′'s edges in §3's order as (parent, child, kind, pos): every [visible] node's layout parents
/// through img [image], then one Direct edge per stack in [stacks].
List<(int, int, int, int)> _groupedEdges(
  LayoutInput g,
  List<List<int>> lp,
  List<int> image,
  List<bool> visible,
  List<NaiveRun> stacks,
) {
  final int n = g.n;
  final edges = <(int, int, int, int)>[];
  for (var v = 0; v < n; v++) {
    if (!visible[v]) {
      continue;
    }
    var pos = 0;
    for (int k = g.parStart[v]; k < g.parStart[v + 1]; k++) {
      if (g.parIdx[k] >= 0) {
        edges.add((image[g.parIdx[k]], v, g.parKind[k], pos++));
      }
    }
  }
  for (var k = 0; k < stacks.length; k++) {
    edges.add((image[lp[stacks[k].members.first].single], n + k, parentDirect, 0));
  }
  return edges;
}

/// Checks the grouped grid [r]'s edges against [edges] and returns fp′ of its [total] nodes (−1
/// without a first parent).
List<int> _checkedFirstParents(List<String> fails, GraphGridView r, List<(int, int, int, int)> edges, int total) {
  final List<int> fp = List.filled(total, -1);
  for (var e = 0; e < edges.length; e++) {
    final (int p, int c, int kind, int pos) = edges[e];
    _check(
      fails,
      r.edgeFroms[e] == p && r.edgeTos[e] == c && r.edgeKinds[e] == kind,
      'edge $e is not $p→$c ($kind)',
    );
    if (pos == 0) {
      fp[c] = p;
    }
  }
  return fp;
}

/// The constraints (E), (F) and (C) on the rows of the grouped grid [r] as (source, target, delta):
/// one per edge, one per step of the walk [walk] (`free` only), then (C) per column of the [live]
/// nodes by Y [big].
List<(int, int, int)> _rowConstraints(
  LayoutInput g,
  GraphGridView r,
  List<(int, int, int, int)> edges,
  List<int>? walk,
  Map<int, NaiveRun> stackOf,
  Iterable<int> live,
  List<int> fp,
  List<int> big,
) {
  final int n = g.n;
  final int u = r.unit;
  final constraints = <(int, int, int)>[];
  for (final (int p, int c, _, _) in edges) {
    constraints.add((p, c, u));
  }
  if (walk != null) {
    final List<int> x = _walkX(g);
    int xOf(int v) => v < n ? x[v] : x[stackOf[v]!.members.last];
    for (var k = 1; k < walk.length; k++) {
      constraints.add((walk[k - 1], walk[k], xOf(walk[k]) - xOf(walk[k - 1])));
    }
  }
  final byCol = <int, List<int>>{};
  for (final v in live) {
    (byCol[r.nodeCols[v]] ??= []).add(v);
  }
  for (final List<int> col in byCol.values) {
    col.sort((a, b) => big[a].compareTo(big[b]));
    _addColumnConstraints(constraints, col, edges, fp, u);
  }
  return constraints;
}

/// Adds (C) for one column [col], its nodes by Y: each segment S against the next one T.
void _addColumnConstraints(
  List<(int, int, int)> constraints,
  List<int> col,
  List<(int, int, int, int)> edges,
  List<int> fp,
  int u,
) {
  var segment = 0;
  for (var j = 1; j < col.length; j++) {
    final int h = col[j];
    if (fp[h] == col[j - 1]) {
      continue;
    }
    // (C), amended 2026-11-10: S's top node and merge children against T's fork, or T's lowest
    // card when T has no first parent.
    final bool hasParent = fp[h] >= 0;
    final int t = hasParent ? fp[h] : h;
    constraints.add((col[j - 1], t, hasParent ? 0 : u));
    _addMergeConstraints(constraints, col, segment, j, t, edges, hasParent ? -u : 0);
    segment = j;
  }
}

/// Adds (C) for the merge children of the segment `col[segment..j)` against [t], each with [delta].
void _addMergeConstraints(
  List<(int, int, int)> constraints,
  List<int> col,
  int segment,
  int j,
  int t,
  List<(int, int, int, int)> edges,
  int delta,
) {
  for (var k = segment; k < j; k++) {
    for (final (int p, int c, _, int pos) in edges) {
      if (p == col[k] && pos >= 1) {
        constraints.add((c, t, delta));
      }
    }
  }
}

/// Checks that Y [big] meets every constraint and that the [live] rows of [r] are their least
/// solution, by a plain fixed-point iteration.
void _checkLeastSolution(
  List<String> fails,
  GraphGridView r,
  List<(int, int, int)> constraints,
  List<int> big,
  Iterable<int> live,
) {
  final int total = big.length;
  for (final (int src, int dst, int delta) in constraints) {
    _check(fails, big[dst] >= big[src] + delta, 'Y violates $src→$dst +$delta');
  }
  constraints.sort((a, b) => big[a.$1].compareTo(big[b.$1]));
  final List<int> least = List.filled(total, 0);
  var rounds = 0;
  for (var changed = true; changed && rounds <= total + 1; rounds++) {
    changed = false;
    for (final (int src, int dst, int delta) in constraints) {
      if (least[dst] < least[src] + delta) {
        least[dst] = least[src] + delta;
        changed = true;
      }
    }
  }
  _check(fails, rounds <= total + 1, 'the constraints have no least solution');
  final Int32List y = r.nodeRows;
  for (final v in live) {
    _check(fails, y[v] == least[v], "y′($v) ${y[v]} is not the least solution's ${least[v]}");
  }
}

/// I1–I4 on G′ for the grouped grid [r], `blocked` literally.
void _checkLanes(List<String> fails, GraphGridView r, List<(int, int, int, int)> edges, Iterable<int> live) {
  final int u = r.unit;
  final Int32List y = r.nodeRows;
  final byLane = <int, List<int>>{};
  for (final v in live) {
    (byLane[r.nodeLanes[v]] ??= []).add(v);
  }
  for (var e = 0; e < edges.length; e++) {
    final (int p, int c, _, int pos) = edges[e];
    _check(fails, y[c] >= y[p] + u, 'I1 $p→$c');
    final same = r.nodeLanes[p] == r.nodeLanes[c];
    final int route = r.edgeRoutes[e];
    final blocked = r.edgeBlocked[e] != 0;
    final bool naiveBlocked = !same && byLane[r.nodeLanes[p]]!.any((o) => y[p] < y[o] && y[o] <= y[c]);
    _check(fails, blocked == naiveBlocked, 'blocked $p→$c');
    _check(fails, (route == routeStraight) == same, 'I3 straight ⇔ same lane $p→$c');
    _check(fails, route != routeMerge || (pos >= 1 && !blocked), 'I3 merge $p→$c');
    _check(fails, route != routeBranchOff || !same, 'I3 branch-off $p→$c');
  }
  for (final List<int> lane in byLane.values) {
    lane.sort((a, b) => y[a].compareTo(y[b]));
    for (var k = 1; k < lane.length; k++) {
      _check(fails, y[lane[k]] - y[lane[k - 1]] >= u, 'I2 ${lane[k - 1]}, ${lane[k]}');
    }
  }
  for (final v in live) {
    _check(fails, r.nodeCols[v] == r.nodeLanes[v], 'I4 col = lane at $v');
  }
}

/// I5 / I6 over W′ [walk] for the `free` grouped grid [r] of [g].
void _checkWalk(
  List<String> fails,
  LayoutInput g,
  GraphGridView r,
  List<List<int>> lp,
  List<int> walk,
  Map<int, NaiveRun> stackOf,
) {
  final int n = g.n;
  final Int32List y = r.nodeRows;
  final List<int> tt = clampedT(g, lp);
  int tOf(int v) => v < n ? tt[v] : tt[stackOf[v]!.members.last];
  final days = <int>[];
  final lo = <int>[];
  final hi = <int>[];
  for (final v in walk) {
    if (v < n && g.isRoot[v] != 0) {
      continue;
    }
    final int key = dayKey(tOf(v), g.utcOffsetMin);
    if (days.isEmpty || days.last != key) {
      days.add(key);
      lo.add(y[v]);
      hi.add(y[v]);
    }
    lo.last = min(lo.last, y[v]);
    hi.last = max(hi.last, y[v]);
  }
  _check(fails, _same(r.bucketValues, days), 'I5 bucket days');
  _check(fails, _same(r.bucketStarts, lo) && _same(r.bucketEnds, hi), 'I5 bucket ranges');
  for (var b = 1; b < hi.length; b++) {
    _check(fails, hi[b - 1] + modelUnits[1] <= lo[b], 'I5 day band: bucket $b a pitch above ${b - 1}');
  }
  for (var k = 1; k < walk.length; k++) {
    _check(fails, y[walk[k]] >= y[walk[k - 1]], 'I6 at ${walk[k]}');
  }
}

/// With nothing collapsed, the grouped grid [r] must be the ungrouped one [off].
void _checkAllExpanded(List<String> fails, GraphGridView off, GraphGridView r) {
  _check(
    fails,
    _same(r.nodeRows, off.nodeRows) &&
        _same(r.edgeRoutes, off.edgeRoutes) &&
        _same(r.edgeBlocked, off.edgeBlocked) &&
        _same(r.bucketStarts, off.bucketStarts) &&
        _same(r.bucketEnds, off.bucketEnds) &&
        r.rows == off.rows,
    'all expanded ≠ ungrouped',
  );
}

/// Node [i]'s random first parent among the later nodes of an [n]-node graph — forked with
/// [pFork], behind a missing, Indirect or multi-Indirect gap with [pGap] — as its parent list.
List<Object?> _randomFirstParent(Random rnd, int n, int i, double pFork, double pGap) {
  final int fp = rnd.nextDouble() < pFork ? i + 1 + rnd.nextInt(min(6, n - 1 - i)) : i + 1;
  final ps = <Object?>[];
  final double gap = rnd.nextDouble();
  if (gap < pGap / 3) {
    ps.add(null);
  } else if (gap < 2 * pGap / 3 && fp + 1 < n) {
    ps.addAll([Ind(fp), Ind(fp + 1 + rnd.nextInt(n - 1 - fp))]);
  } else if (gap < pGap) {
    ps.add(Ind(fp));
  } else {
    ps.add(fp);
  }
  return ps;
}

/// With [pMerge], adds to node [i]'s parents [ps] a random second parent (now and then missing or
/// Indirect) that repeats no target; whether it added one.
bool _addRandomMerge(Random rnd, int n, int i, List<Object?> ps, double pMerge) {
  if (rnd.nextDouble() < pMerge) {
    final int q = i + 1 + rnd.nextInt(n - 1 - i);
    if (!ps.any((p) => p == q || (p is Ind && p.idx == q))) {
      ps.add(rnd.nextInt(5) == 0 ? null : (rnd.nextInt(5) == 0 ? Ind(q) : q));
      return true;
    }
  }
  return false;
}

/// Rewires a random spot of the graph into [randomStackGraph]'s split shape and adds its m2 and m1
/// to [members].
void _wireSplitShape(
  Random rnd,
  int n,
  List<List<Object?>> parents,
  Map<int, int> counts,
  List<int> priority,
  Set<int> members,
) {
  // c0 = j ← m2 = j + 3 ← m1 = j + 4 ← p = j + 5; x = j + 2 ← p; c = j + 1 merges x and p.
  final int j = rnd.nextInt(n - 5);
  members.addAll([j + 3, j + 4]);
  parents[j] = [j + 3];
  parents[j + 1] = [j + 2, j + 5];
  parents[j + 2] = [j + 5];
  parents[j + 3] = [j + 4];
  parents[j + 4] = [j + 5];
  counts.addAll({j: 1, j + 1: 2, j + 2: 1, j + 3: 1, j + 4: 1});
  priority[j + 4] = 0;
  priority[j + 2] = 2;
  // Nothing else may hang off m1 or m2: such edges move to c0, without repeating a target.
  for (var i = 0; i < j; i++) {
    parents[i] = _rewiredToSplitBase(parents[i], j);
  }
}

/// The parents [ps] with every edge to m2 (j + 3) or m1 (j + 4) moved to c0 = [j], without
/// repeating a target.
List<Object?> _rewiredToSplitBase(List<Object?> ps, int j) {
  final seen = <int>{};
  final rewired = <Object?>[];
  for (final p in ps) {
    if (p == null) {
      rewired.add(null);
      continue;
    }
    final int target = _idx(p) == j + 3 || _idx(p) == j + 4 ? j : _idx(p);
    if (seen.add(target)) {
      rewired.add(p is Ind ? Ind(target) : target);
    }
  }
  return rewired;
}

/// The non-root nodes of an [n]-node graph that carry a ref, each with [pRef], never one of
/// [members].
Set<int> _randomRefs(Random rnd, int n, double pRef, Set<int> members) => {
  for (var i = 0; i < n - 1; i++)
    if (rnd.nextDouble() < pRef && !members.contains(i)) i,
};

/// The non-root nodes of an [n]-node graph that are another workspace's working copy, one in 40,
/// never one of [members].
Set<int> _randomOtherWorkingCopies(Random rnd, int n, Set<int> members) => {
  for (var i = 0; i < n - 1; i++)
    if (rnd.nextInt(40) == 0 && !members.contains(i)) i,
};

/// [randomStackGraph]'s timestamps of [n] nodes: rising from the root, which has none, a node two
/// days early now and then.
List<int?> _randomStackTimestamps(Random rnd, int n) {
  var t = 1790000000000;
  final List<int?> ts = List.filled(n, null);
  for (int i = n - 2; i >= 0; i--) {
    t += const [0, 1000, 60000, 420000, 3600000, 72000000, 86400000][rnd.nextInt(7)];
    ts[i] = rnd.nextInt(12) == 0 ? t - 2 * 86400000 : t;
  }
  return ts;
}

/// The branch of node [v] of the grouped grid: a stack node's is its newest member's.
int _branchAt(List<int> branchOf, Map<int, NaiveRun> stackOf, int n, int v) =>
    branchOf[v < n ? v : stackOf[v]!.members.last];

/// Records live node [v] of the grouped grid [r] in its branch [b]: the branch's column (a failure
/// when it has two), its top row in [hi] and its lowest card in [lowest].
void _scanGroupedNode(
  GraphGridView r,
  Int32List y,
  int v,
  int b,
  List<int> columnOf,
  List<int> lowest,
  List<int> hi,
  List<String> fails,
) {
  if (columnOf[b] >= 0 && columnOf[b] != r.nodeCols[v] && fails.length < 8) {
    fails.add('branch $b has columns ${columnOf[b]} and ${r.nodeCols[v]}');
  }
  columnOf[b] = r.nodeCols[v];
  hi[b] = max(hi[b], y[v]);
  if (lowest[b] < 0 || y[v] < y[lowest[b]]) {
    lowest[b] = v;
  }
}

/// Adds the failures of the main branch [main] outside column 0 or another branch in it, and of two
/// branches of one column that keep no pitch between their reserved rows [lo] .. [hi].
void _addPitchFailures(List<String> fails, List<int> columnOf, List<int> lo, List<int> hi, int main, int u) {
  for (var b = 0; b < columnOf.length && fails.length < 8; b++) {
    if ((columnOf[b] == 0) != (b == main)) {
      fails.add('branch $b ${b == main ? 'is the main branch but not in' : 'shares'} column 0');
    }
    for (var o = 0; o < b; o++) {
      if (columnOf[o] == columnOf[b] && !(lo[o] >= hi[b] + u || lo[b] >= hi[o] + u)) {
        fails.add('branches $o and $b of column ${columnOf[b]} keep no pitch on the grouped rows');
      }
    }
  }
}
