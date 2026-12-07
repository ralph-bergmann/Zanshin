// SPDX-License-Identifier: MIT

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'graph_cuts.dart';
import 'graph_layout.dart';

/// The content of the recorded [node] with [key]; null leaves the node without content.
typedef RecordedContentOf = GraphCommitContent? Function(int node, String key);

/// The refs of the recorded [node] with [key].
typedef RecordedRefsOf = List<GraphRef> Function(int node, String key);

/// An array-backed [GraphLayout]: the recorded layouts (Story 10.1 item 13) and the synthetic scale fixtures.
///
/// It stores what a source computed and never lays anything out itself; the CSR child ranges are an index over the
/// given edges.
class RecordedGraphLayout extends GraphLayout {
  /// A layout from typed arrays, one entry per node or edge. Edges must be ordered by child ascending.
  RecordedGraphLayout({
    required this.mode,
    required this.unit,
    required this.rows,
    required this.colCount,
    required this._keys,
    required this._cols,
    required Int32List nodeRows,
    required this._parentCounts,
    required this._elided,
    required this._edgeChildren,
    required this._edgeParents,
    required this._edgeKinds,
    required this._edgeShapes,
    this._timestamps,
    List<int>? bucketValues,
    Int32List? bucketFirstRows,
    Int32List? bucketLastRows,
    this.utcOffsetMinutes = 0,
    this.rootIndex,
    this.workingCopyIndex,
    this.totalCount,
    this.operationId,
    this._changeIds,
    this._commitIds,
    Int32List? changeIdPrefixLengths,
    this._commitIdPrefixLengths,
    this._changeOffsets,
    this._flags,
    this._refs,
    this._tags,
    this._workingCopies,
    this._contents,
    this.workspaceName,
    this._runMembers = const <List<int>>[],
    List<int?>? runStackNodes,
  }) : _runStackNodes = runStackNodes ?? List<int?>.filled(_runMembers.length, null),
       _givenPrefixLengths = changeIdPrefixLengths,
       _rows = nodeRows,
       _bucketValues = bucketValues ?? const <int>[],
       _bucketFirstRows = bucketFirstRows ?? Int32List(0),
       _bucketLastRows = bucketLastRows ?? Int32List(0),
       version = nextGraphLayoutVersion() {
    assert(_nodeLengthsMatch(this));
    assert(_edgeLengthsMatch(this));
    assert(_offsetsMatchFlags(this), 'exactly the hidden and the divergent nodes have an offset, as in jj');
    _buildIndexes();
  }

  /// Joins a docs/graph-layout.md §2 input (the view facts: `key` ?? `id`, `parent_count` ?? the parent entries,
  /// `working_copy == "this"`, a Missing parent, `ts_ms`) with the engine's §3 output for it (rows, unit, lanes,
  /// columns, edges with their routes, buckets). `immutable` goes into the flags (the root is immutable); the
  /// recordings carry no content and no refs, so [content], [refs] and [tags] may supply them per node. A grouped output
  /// (format 4, `--stacks`, Story 10.17) carries n + S nodes and `runs`: a folded member gets row and column −1, and
  /// each stack node the key [graphStackKey] of its oldest member, its newest member's timestamp, one parent, and the
  /// immutable flag when every member has it. [operationId] pins the layout to an operation, as a worker layout is
  /// (the search's counts and lookups need one); [totalCount] is `|all()|` as a worker layout carries it.
  factory RecordedGraphLayout.fromSpec(
    String inputJson,
    String outputJson, {
    RecordedContentOf? content,
    RecordedRefsOf? refs,
    RecordedRefsOf? tags,
    String? operationId,
    int? totalCount,
  }) {
    final input = jsonDecode(inputJson) as Map<String, Object?>;
    final output = jsonDecode(outputJson) as Map<String, Object?>;
    final _SpecRuns runs = _readRuns(output);
    final nodes = _SpecNodes.read(input['nodes']! as List<Object?>, output['nodes']! as List<Object?>, runs);
    final _SpecEdges edges = _readEdges(output['edges']! as List<Object?>);
    final _SpecBuckets buckets = _readBuckets(output['buckets']! as List<Object?>);
    final GraphMode mode = GraphMode.values.byName(output['mode']! as String);
    final unit = output['unit']! as int;
    final rows = output['rows']! as int;
    final GraphCuts cuts = _shorten(mode, unit, nodes.rows, buckets);
    return RecordedGraphLayout(
      mode: mode,
      unit: unit,
      rows: rows == 0 ? 0 : cuts.map(rows - unit) + unit,
      colCount: output['lanes']! as int,
      keys: nodes.keys,
      cols: nodes.cols,
      nodeRows: nodes.rows,
      parentCounts: nodes.parentCounts,
      elided: nodes.elided,
      timestamps: nodes.timestamps,
      edgeChildren: edges.children,
      edgeParents: edges.parents,
      edgeKinds: edges.kinds,
      edgeShapes: edges.shapes,
      bucketValues: buckets.values,
      bucketFirstRows: buckets.firstRows,
      bucketLastRows: buckets.lastRows,
      utcOffsetMinutes: (input['utc_offset_min'] as int?) ?? 0,
      rootIndex: nodes.root,
      workingCopyIndex: nodes.workingCopy,
      operationId: operationId,
      totalCount: totalCount,
      flags: nodes.flags,
      // A stack node has no content and no refs of its own: the card reads its members'.
      contents: nodes.perNode(content, null),
      refs: nodes.perNode(refs, const <GraphRef>[]),
      tags: nodes.perNode(tags, const <GraphRef>[]),
      runMembers: runs.members,
      runStackNodes: runs.stackNodes,
    );
  }

  /// The `flags` bit of an immutable node.
  static const flagImmutable = 1;

  /// The `flags` bit of a hidden node.
  static const flagHidden = 2;

  /// The `flags` bit of a divergent node.
  static const flagDivergent = 4;

  /// Whether every per-node array of [layout] that is given holds one entry per node.
  static bool _nodeLengthsMatch(RecordedGraphLayout layout) {
    final int n = layout._keys.length;
    return layout._cols.length == n &&
        layout._rows.length == n &&
        layout._parentCounts.length == n &&
        layout._elided.length == n &&
        _fits(layout._timestamps, n) &&
        _fits(layout._changeIds, n) &&
        _fits(layout._commitIds, n) &&
        _fits(layout._givenPrefixLengths, n) &&
        _fits(layout._commitIdPrefixLengths, n) &&
        _fits(layout._changeOffsets, n) &&
        _fits(layout._flags, n) &&
        _fits(layout._refs, n) &&
        _fits(layout._tags, n) &&
        _fits(layout._workingCopies, n) &&
        _fits(layout._contents, n);
  }

  /// Whether [layout]'s per-edge arrays hold one entry per edge, its bucket arrays one per bucket and its stack nodes
  /// one per run.
  static bool _edgeLengthsMatch(RecordedGraphLayout layout) {
    final int e = layout._edgeChildren.length;
    final int b = layout._bucketValues.length;
    return layout._edgeParents.length == e &&
        layout._edgeKinds.length == e &&
        layout._edgeShapes.length == e &&
        layout._bucketFirstRows.length == b &&
        layout._bucketLastRows.length == b &&
        layout._runStackNodes.length == layout._runMembers.length;
  }

  /// Whether [layout] gives an offset to its hidden and its divergent nodes, and to no other.
  static bool _offsetsMatchFlags(RecordedGraphLayout layout) {
    for (var node = 0; node < layout.nodeCount; node++) {
      if ((layout.changeOffsetOf(node) != null) != (layout.isHidden(node) || layout.isDivergent(node))) {
        return false;
      }
    }
    return true;
  }

  /// Whether [list] is absent or holds [n] entries.
  static bool _fits(List<Object?>? list, int n) => list == null || list.length == n;

  @override
  final String? workspaceName;

  final List<String>? _changeIds;
  final List<String>? _commitIds;
  final Int32List? _givenPrefixLengths;
  final Int32List? _commitIdPrefixLengths;
  final List<int?>? _changeOffsets;
  final Uint8List? _flags;
  final List<List<GraphRef>>? _refs;
  final List<List<GraphRef>>? _tags;
  final List<List<String>>? _workingCopies;
  final List<GraphCommitContent?>? _contents;

  // A fixture stand-in for jj's `changeIdPrefixLen`: the shortest prefix unique among this layout's change ids (the
  // stack nodes' synthetic keys left out), from its sorted neighbours, computed once on first use.
  late final Int32List _prefixLengths = _givenPrefixLengths ?? _shortestPrefixes();

  @override
  final GraphMode mode;

  @override
  final int unit;

  @override
  final int rows;

  @override
  final int colCount;

  @override
  final int utcOffsetMinutes;

  @override
  final int? rootIndex;

  @override
  final int? workingCopyIndex;

  @override
  final int? totalCount;

  @override
  final String? operationId;

  @override
  final int version;

  final List<String> _keys;
  final Int32List _cols;
  final Int32List _rows;
  final Int32List _parentCounts;
  final Uint8List _elided;
  final List<int?>? _timestamps;
  final Int32List _edgeChildren;
  final Int32List _edgeParents;
  final List<GraphEdgeKind> _edgeKinds;
  final List<GraphEdgeShape> _edgeShapes;
  final List<int> _bucketValues;
  final Int32List _bucketFirstRows;
  final Int32List _bucketLastRows;
  final _indexOfKey = <String, int>{};
  late final GraphEdgeIndex _edges;

  final List<List<int>> _runMembers;
  final List<int?> _runStackNodes;
  late final Int32List _runOf;
  var _stackCount = 0;

  @override
  int get runCount => _runMembers.length;

  @override
  int get nodeCount => _keys.length;

  @override
  int get shownCount => _keys.length - _stackCount;

  @override
  int get edgeCount => _edgeChildren.length;

  @override
  int get bucketCount => _bucketValues.length;

  @override
  String changeIdOf(int node) => _changeIds?[node] ?? _keys[node];

  // shortcut: recordings carry no commit ids, so the key stands in; the worker's BackendGraphLayout has real ones.
  @override
  String commitIdOf(int node) => _commitIds?[node] ?? _keys[node];

  @override
  int changeIdPrefixLengthOf(int node) => _prefixLengths[node];

  @override
  int commitIdPrefixLengthOf(int node) => _commitIdPrefixLengths?[node] ?? super.commitIdPrefixLengthOf(node);

  @override
  int? changeOffsetOf(int node) => _changeOffsets?[node];

  @override
  bool isImmutable(int node) => _flag(node, flagImmutable);

  @override
  bool isHidden(int node) => _flag(node, flagHidden);

  @override
  bool isDivergent(int node) => _flag(node, flagDivergent);

  @override
  List<GraphRef> refsOf(int node) => _refs?[node] ?? const <GraphRef>[];

  @override
  List<GraphRef> tagsOf(int node) => _tags?[node] ?? const <GraphRef>[];

  @override
  List<String> workingCopiesOf(int node) => _workingCopies?[node] ?? const <String>[];

  @override
  GraphCommitContent? contentOf(int node) => _contents?[node];

  @override
  List<int> runMembersOf(int run) => _runMembers[run];

  @override
  int? stackNodeOf(int run) => _runStackNodes[run];

  @override
  int? runOf(int node) => _runOf[node] < 0 ? null : _runOf[node];

  @override
  String keyOf(int node) => _keys[node];

  @override
  int? indexOfKey(String key) => _indexOfKey[key];

  @override
  int colOf(int node) => _cols[node];

  @override
  int rowOf(int node) => _rows[node];

  @override
  int? timestampOf(int node) => _timestamps?[node];

  @override
  int parentCountOf(int node) => _parentCounts[node];

  @override
  bool elidedOf(int node) => missingCountOf(node) > 0;

  @override
  int missingCountOf(int node) =>
      // A stack's edges leave from its oldest member.
      isStackNode(node) ? _elided[runMembersOf(runOf(node)!).first] : _elided[node];

  @override
  int childOf(int edge) => _edgeChildren[edge];

  @override
  int parentOf(int edge) => _edgeParents[edge];

  @override
  GraphEdgeKind kindOf(int edge) => _edgeKinds[edge];

  @override
  GraphEdgeShape shapeOf(int edge) => _edgeShapes[edge];

  @override
  ({int start, int end}) parentEdges(int node) => _edges.parentEdges(node);

  @override
  ({int start, int end}) childEdges(int node) => _edges.childEdgeRange(node);

  @override
  int childEdgeAt(int slot) => _edges.childEdges[slot];

  @override
  GraphBucketKind bucketKindOf(int bucket) => GraphBucketKind.day;

  @override
  int bucketValueOf(int bucket) => _bucketValues[bucket];

  @override
  int bucketFirstRowOf(int bucket) => _bucketFirstRows[bucket];

  @override
  int bucketLastRowOf(int bucket) => _bucketLastRows[bucket];

  Int32List _shortestPrefixes() {
    final order = <int>[
      for (var i = 0; i < _keys.length; i++)
        if (!isStackNode(i)) i,
    ]..sort((a, b) => changeIdOf(a).compareTo(changeIdOf(b)));
    final int n = order.length;
    int common(String a, String b) {
      var k = 0;
      while (k < a.length && k < b.length && a.codeUnitAt(k) == b.codeUnitAt(k)) {
        k++;
      }
      return k;
    }

    final lengths = Int32List(_keys.length);
    for (var r = 0; r < n; r++) {
      final String id = changeIdOf(order[r]);
      final int before = r > 0 ? common(id, changeIdOf(order[r - 1])) : 0;
      final int after = r + 1 < n ? common(id, changeIdOf(order[r + 1])) : 0;
      lengths[order[r]] = math.min(id.length, math.max(before, after) + 1);
    }
    return lengths;
  }

  /// Indexes the keys, the runs (each member and stack node to its run, counting the stack nodes) and the edges.
  void _buildIndexes() {
    final int n = _keys.length;
    for (var i = 0; i < n; i++) {
      _indexOfKey[_keys[i]] = i;
    }
    _runOf = Int32List(n)..fillRange(0, n, -1);
    for (var r = 0; r < _runMembers.length; r++) {
      for (final int member in _runMembers[r]) {
        _runOf[member] = r;
      }
      final int? stack = _runStackNodes[r];
      if (stack != null) {
        _runOf[stack] = r;
        _stackCount++;
      }
    }
    _edges = GraphEdgeIndex.build(_edgeChildren, _edgeParents, n);
  }

  bool _flag(int node, int bit) => (_flags?[node] ?? 0) & bit != 0;
}

/// The runs of a §3 output: each run's members and its stack node (null for an expanded run).
typedef _SpecRuns = ({List<List<int>> members, List<int?> stackNodes});

/// The edges of a §3 output, one entry per edge.
typedef _SpecEdges = ({Int32List children, Int32List parents, List<GraphEdgeKind> kinds, List<GraphEdgeShape> shapes});

/// A value of the recorded [node] with [key]: its content, refs or tags.
typedef _PerNodeOf<T> = T Function(int node, String key);

/// The day buckets of a §3 output, one entry per bucket.
typedef _SpecBuckets = ({List<int> values, Int32List firstRows, Int32List lastRows});

/// The runs of [output]. Format 4 (§3 amended): n + S nodes, a folded member null, then the stack nodes in run order.
_SpecRuns _readRuns(Map<String, Object?> output) {
  final runMembers = <List<int>>[];
  final runStackNodes = <int?>[];
  for (final Object? entry in (output['runs'] as List<Object?>?) ?? const <Object?>[]) {
    final run = entry! as Map<String, Object?>;
    runMembers.add(<int>[for (final Object? m in run['members']! as List<Object?>) m! as int]);
    runStackNodes.add(run['node'] as int?);
    if ((run['node'] == null) != (run['state'] == 'expanded')) {
      throw FormatException('run ${runMembers.length - 1} is ${run['state']} with node ${run['node']}');
    }
  }
  return (members: runMembers, stackNodes: runStackNodes);
}

/// The edges of [outEdges], each with its kind and its route's shape.
_SpecEdges _readEdges(List<Object?> outEdges) {
  final int e = outEdges.length;
  final edgeChildren = Int32List(e);
  final edgeParents = Int32List(e);
  final edgeKinds = <GraphEdgeKind>[];
  final edgeShapes = <GraphEdgeShape>[];
  for (var k = 0; k < e; k++) {
    final edge = outEdges[k]! as Map<String, Object?>;
    edgeChildren[k] = edge['to']! as int;
    edgeParents[k] = edge['from']! as int;
    edgeKinds.add(GraphEdgeKind.values.byName(edge['kind']! as String));
    edgeShapes.add(switch (edge['route']) {
      'straight' => GraphEdgeShape.straight,
      'merge' => GraphEdgeShape.merge,
      'branch_off' => GraphEdgeShape.branchOff,
      final Object? route => throw FormatException('unknown route $route'),
    });
  }
  return (children: edgeChildren, parents: edgeParents, kinds: edgeKinds, shapes: edgeShapes);
}

/// The day buckets of [outBuckets].
_SpecBuckets _readBuckets(List<Object?> outBuckets) {
  final bucketValues = <int>[];
  final bucketFirstRows = Int32List(outBuckets.length);
  final bucketLastRows = Int32List(outBuckets.length);
  for (var b = 0; b < outBuckets.length; b++) {
    final bucket = outBuckets[b]! as Map<String, Object?>;
    if (bucket['kind'] != 'day') {
      throw FormatException('unknown bucket kind ${bucket['kind']}');
    }
    bucketValues.add(bucket['value']! as int);
    bucketFirstRows[b] = bucket['start']! as int;
    bucketLastRows[b] = bucket['end']! as int;
  }
  return (values: bucketValues, firstRows: bucketFirstRows, lastRows: bucketLastRows);
}

/// The cuts of a [mode] layout, applied in place to [nodeRows] and [buckets]' rows. Free rows read shortened, as
/// BackendGraphLayout reads a worker's reply.
GraphCuts _shorten(GraphMode mode, int unit, Int32List nodeRows, _SpecBuckets buckets) {
  final GraphCuts cuts = mode == GraphMode.free ? GraphCuts.compute(nodeRows, unit) : GraphCuts.none;
  for (var i = 0; i < nodeRows.length; i++) {
    nodeRows[i] = cuts.map(nodeRows[i]);
  }
  for (var b = 0; b < buckets.values.length; b++) {
    buckets.firstRows[b] = cuts.map(buckets.firstRows[b]);
    buckets.lastRows[b] = cuts.map(buckets.lastRows[b]);
  }
  return cuts;
}

/// The per-node arrays of a §2 input joined with its §3 output: the input's nodes, then the stack nodes.
class _SpecNodes {
  _SpecNodes(this.inputCount, int total)
    : cols = Int32List(total),
      rows = Int32List(total),
      parentCounts = Int32List(total),
      elided = Uint8List(total),
      flags = Uint8List(total);

  /// The nodes of [inNodes] joined with [outNodes], then [runs]' stack nodes.
  factory _SpecNodes.read(List<Object?> inNodes, List<Object?> outNodes, _SpecRuns runs) {
    final int n = inNodes.length;
    final int total = n + runs.stackNodes.nonNulls.length;
    if (outNodes.length != total) {
      throw FormatException('input has $n nodes and ${total - n} stacks, output ${outNodes.length} nodes');
    }
    return _SpecNodes(n, total)
      .._readInput(inNodes, outNodes)
      .._addStacks(runs, outNodes);
  }

  final int inputCount;
  final Int32List cols;
  final Int32List rows;
  final Int32List parentCounts;
  final Uint8List elided;
  final Uint8List flags;
  final keys = <String>[];
  final timestamps = <int?>[];
  int? workingCopy;
  int? root;

  /// One entry per node: [of]'s for an input node, [empty] for a stack node; null without [of].
  List<T>? perNode<T>(_PerNodeOf<T>? of, T empty) => of == null
      ? null
      : <T>[
          for (var i = 0; i < inputCount; i++) of(i, keys[i]),
          for (var i = inputCount; i < cols.length; i++) empty,
        ];

  /// Reads the input's nodes, each with its output cell (row and column −1 for a folded member).
  void _readInput(List<Object?> inNodes, List<Object?> outNodes) {
    for (var i = 0; i < inputCount; i++) {
      final node = inNodes[i]! as Map<String, Object?>;
      final parents = node['parents']! as List<Object?>;
      keys.add((node['key'] ?? node['id'])! as String);
      if (node['immutable'] == true || node['is_root'] == true) {
        flags[i] = RecordedGraphLayout.flagImmutable;
      }
      parentCounts[i] = (node['parent_count'] as int?) ?? parents.length;
      elided[i] = parents.where((p) => (p! as Map<String, Object?>)['kind'] == 'missing').length;
      timestamps.add(node['ts_ms'] as int?);
      if (node['working_copy'] == 'this') {
        workingCopy = i;
      }
      if (node['is_root'] == true) {
        root = i;
      }
      final cell = outNodes[i] as Map<String, Object?>?;
      cols[i] = (cell?['col'] as int?) ?? -1;
      rows[i] = (cell?['row'] as int?) ?? -1;
    }
  }

  /// Adds [runs]' stack nodes: each its oldest member's stack key, its newest member's timestamp, one parent, and
  /// immutable when every member is.
  void _addStacks(_SpecRuns runs, List<Object?> outNodes) {
    for (var r = 0; r < runs.members.length; r++) {
      final int? s = runs.stackNodes[r];
      if (s == null) {
        continue;
      }
      if (s != keys.length) {
        throw FormatException('run $r has stack node $s, expected ${keys.length}');
      }
      final List<int> members = runs.members[r];
      keys.add(graphStackKey(keys[members.first]));
      timestamps.add(timestamps[members.last]);
      parentCounts[s] = 1;
      if (members.every((m) => flags[m] & RecordedGraphLayout.flagImmutable != 0)) {
        flags[s] = RecordedGraphLayout.flagImmutable;
      }
      final cell = outNodes[s]! as Map<String, Object?>;
      cols[s] = cell['col']! as int;
      rows[s] = cell['row']! as int;
    }
  }
}
