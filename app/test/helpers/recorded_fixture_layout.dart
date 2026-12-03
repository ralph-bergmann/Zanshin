// SPDX-License-Identifier: MIT

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';

/// The file a layout recorded from the fixture repository [name] lives in, relative to `app/`.
File fixtureLayoutFile(String name) => File('../test-fixtures/layouts/$name.json');

/// [layout] as the JSON a [recordedFixtureLayout] reads back: everything [GraphLayout] answers per node, edge and
/// bucket, except content, which a worker layout loads later.
String fixtureLayoutJson(GraphLayout layout) {
  final json = <String, Object?>{
    'mode': layout.mode.name,
    'unit': layout.unit,
    'rows': layout.rows,
    'colCount': layout.colCount,
    'utcOffsetMinutes': layout.utcOffsetMinutes,
    'rootIndex': layout.rootIndex,
    'workingCopyIndex': layout.workingCopyIndex,
    'totalCount': layout.totalCount,
    'operationId': layout.operationId,
    'workspaceName': layout.workspaceName,
    'nodes': <Object?>[for (var i = 0; i < layout.nodeCount; i++) _nodeJson(layout, i)],
    'edges': <Object?>[
      for (var e = 0; e < layout.edgeCount; e++)
        <String, Object?>{
          'child': layout.childOf(e),
          'parent': layout.parentOf(e),
          'kind': layout.kindOf(e).name,
          'shape': layout.shapeOf(e).name,
        },
    ],
    'buckets': <Object?>[
      for (var b = 0; b < layout.bucketCount; b++)
        <String, Object?>{
          'value': layout.bucketValueOf(b),
          'firstRow': layout.bucketFirstRowOf(b),
          'lastRow': layout.bucketLastRowOf(b),
        },
    ],
  };
  return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
}

/// The layout recorded from the fixture repository [name] (`test-fixtures/layouts/<name>.json`, written by
/// `real_shapes_layout_test.dart` from a real worker), with the key, change id and commit id jj gave each node.
RecordedGraphLayout recordedFixtureLayout(String name) {
  final json = jsonDecode(fixtureLayoutFile(name).readAsStringSync()) as Map<String, Object?>;
  final List<Map<String, Object?>> nodes = _maps(json['nodes']);
  final List<Map<String, Object?>> edges = _maps(json['edges']);
  final List<Map<String, Object?>> buckets = _maps(json['buckets']);
  return RecordedGraphLayout(
    mode: GraphMode.values.byName(json['mode']! as String),
    unit: json['unit']! as int,
    rows: json['rows']! as int,
    colCount: json['colCount']! as int,
    utcOffsetMinutes: json['utcOffsetMinutes']! as int,
    rootIndex: json['rootIndex'] as int?,
    workingCopyIndex: json['workingCopyIndex'] as int?,
    totalCount: json['totalCount'] as int?,
    operationId: json['operationId'] as String?,
    workspaceName: json['workspaceName'] as String?,
    keys: _strings(nodes, 'key'),
    changeIds: _strings(nodes, 'changeId'),
    commitIds: _strings(nodes, 'commitId'),
    changeIdPrefixLengths: _ints(nodes, 'changeIdPrefixLength'),
    commitIdPrefixLengths: _ints(nodes, 'commitIdPrefixLength'),
    changeOffsets: <int?>[for (final node in nodes) node['changeOffset'] as int?],
    cols: _ints(nodes, 'col'),
    nodeRows: _ints(nodes, 'row'),
    timestamps: <int?>[for (final node in nodes) node['timestamp'] as int?],
    parentCounts: _ints(nodes, 'parentCount'),
    elided: Uint8List.fromList(_ints(nodes, 'missing')),
    flags: Uint8List.fromList(<int>[for (final node in nodes) _flags(node)]),
    refs: <List<GraphRef>>[for (final node in nodes) _refs(node['refs'])],
    tags: <List<GraphRef>>[for (final node in nodes) _refs(node['tags'])],
    workingCopies: <List<String>>[for (final node in nodes) (node['workingCopies']! as List<Object?>).cast<String>()],
    edgeChildren: _ints(edges, 'child'),
    edgeParents: _ints(edges, 'parent'),
    edgeKinds: <GraphEdgeKind>[for (final edge in edges) GraphEdgeKind.values.byName(edge['kind']! as String)],
    edgeShapes: <GraphEdgeShape>[for (final edge in edges) GraphEdgeShape.values.byName(edge['shape']! as String)],
    // A bucket value is a timestamp in milliseconds, wider than an Int32List holds.
    bucketValues: <int>[for (final bucket in buckets) bucket['value']! as int],
    bucketFirstRows: _ints(buckets, 'firstRow'),
    bucketLastRows: _ints(buckets, 'lastRow'),
  );
}

Map<String, Object?> _nodeJson(GraphLayout layout, int i) => <String, Object?>{
  'key': layout.keyOf(i),
  'changeId': layout.changeIdOf(i),
  'commitId': layout.commitIdOf(i),
  'changeIdPrefixLength': layout.changeIdPrefixLengthOf(i),
  'commitIdPrefixLength': layout.commitIdPrefixLengthOf(i),
  'changeOffset': layout.changeOffsetOf(i),
  'col': layout.colOf(i),
  'row': layout.rowOf(i),
  'timestamp': layout.timestampOf(i),
  'parentCount': layout.parentCountOf(i),
  'missing': layout.missingCountOf(i),
  'immutable': layout.isImmutable(i),
  'hidden': layout.isHidden(i),
  'divergent': layout.isDivergent(i),
  'refs': <Object?>[for (final GraphRef r in layout.refsOf(i)) _refJson(r)],
  'tags': <Object?>[for (final GraphRef r in layout.tagsOf(i)) _refJson(r)],
  'workingCopies': layout.workingCopiesOf(i),
};

Map<String, Object?> _refJson(GraphRef r) => <String, Object?>{
  'name': r.name,
  'remote': r.remote,
  'synced': r.synced,
  'conflicted': r.conflicted,
};

List<Map<String, Object?>> _maps(Object? list) => (list! as List<Object?>).cast<Map<String, Object?>>();

List<String> _strings(List<Map<String, Object?>> rows, String field) => <String>[
  for (final row in rows) row[field]! as String,
];

Int32List _ints(List<Map<String, Object?>> rows, String field) =>
    Int32List.fromList(<int>[for (final row in rows) row[field]! as int]);

int _flags(Map<String, Object?> node) =>
    (node['immutable']! as bool ? RecordedGraphLayout.flagImmutable : 0) |
    (node['hidden']! as bool ? RecordedGraphLayout.flagHidden : 0) |
    (node['divergent']! as bool ? RecordedGraphLayout.flagDivergent : 0);

List<GraphRef> _refs(Object? list) => <GraphRef>[
  for (final Map<String, Object?> r in _maps(list))
    GraphRef(
      r['name']! as String,
      remote: r['remote'] as String?,
      synced: r['synced']! as bool,
      conflicted: r['conflicted']! as bool,
    ),
];
