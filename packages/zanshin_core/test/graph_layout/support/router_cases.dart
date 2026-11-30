// SPDX-License-Identifier: MIT

// The line router's test cases for the tests and the router CLI: the recording inputs laid out by
// the product engine, the line gate's card sizes, and the router's full output as canonical bytes
// and FNV-1a 64 digests (the committed goldens in goldens/router/expected.json).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:zanshin_core/src/graph_layout/graph_grid_view.dart';
import 'package:zanshin_core/src/graph_layout/layout_engine.dart';
import 'package:zanshin_core/src/graph_layout/layout_input.dart';
import 'package:zanshin_core/src/graph_layout/layout_mode.dart';
import 'package:zanshin_core/src/graph_layout/route_classes.dart';

import 'spec_json.dart';

const _goldens = 'test/graph_layout/goldens';

/// The committed router goldens, relative to `packages/zanshin_core`.
const routerGoldensPath = '$_goldens/router/expected.json';

/// The recording inputs, laid out by the product engine, ready to route.
typedef RouterRecording = ({String name, GraphGridView grid, Int32List parentCounts});

/// Every card size the line gate routes at: the widths 160, 240 and 400, each with every card
/// height and gap the densities give — compact (the default), balanced, comfy.
final List<RouteMetrics> lineGateCardSizes = [
  for (final double width in const [160, 240, 400])
    for (final (double height, double gapX, double gapY) in const [
      (40.0, 56.0, 48.0),
      (62.0, 56.0, 48.0),
      (44.0, 62.0, 54.0),
      (68.0, 62.0, 54.0),
      (48.0, 68.0, 60.0),
      (74.0, 68.0, 60.0),
    ])
      RouteMetrics(width: width, height: height, gapX: gapX, gapY: gapY),
];

/// The recordings in [mode]: the stack design samples with and without the mixed stack request,
/// the design sample and the medium fixture dump.
List<RouterRecording> routerRecordings(LayoutMode mode) {
  final out = <RouterRecording>[];
  for (final name in ['stacks/design-default.json', 'stacks/design-all.json']) {
    out.addAll(_stackRecordings(name, mode));
  }
  for (final name in ['design/design-default.json', 'fixtures/medium-narrow.input.json']) {
    final LayoutInput input = parseSpecInput(File('$_goldens/$name').readAsBytesSync()).input;
    out.add((
      name: name,
      grid: GraphGridView.fromBytes(computeGraphGrid(input, mode: mode)),
      parentCounts: inputParentCounts(input),
    ));
  }
  return out;
}

/// Each node's number of parent entries in [input].
Int32List inputParentCounts(LayoutInput input) {
  final counts = Int32List(input.n);
  for (var i = 0; i < input.n; i++) {
    counts[i] = input.parStart[i + 1] - input.parStart[i];
  }
  return counts;
}

/// The per-layout stage of [grid] with [parentCounts].
RouteClasses routeGrid(GraphGridView grid, Int32List parentCounts) => RouteClasses.compute(
  nodeRows: grid.nodeRows,
  nodeCols: grid.nodeCols,
  unit: grid.unit,
  edgeFroms: grid.edgeFroms,
  edgeTos: grid.edgeTos,
  edgeKinds: grid.edgeKinds,
  parentCounts: parentCounts,
);

/// The canonical bytes of [g] and its classes: every output array prefixed by its length and every
/// count, as 64-bit integers, in a fixed order. Typed arrays go in as their bytes (doubles as their
/// exact 64-bit pattern) in host byte order, which is little-endian on every Mac Zanshin runs on.
Uint8List routeBytes(RouteGeometry g) {
  final RouteClasses c = g.classes;
  final out = BytesBuilder();
  for (final int count in [c.maxRow, c.columns, c.unit]) {
    _addCount(out, count);
  }
  for (final TypedDataList<num> list in [
    c.slots,
    c.deep,
    c.firstParents,
    c.goesOn,
    c.columnStarts,
    c.columnNodes,
    c.columnPos,
    g.pointStarts,
    g.points,
    g.portStarts,
    g.portXs,
    g.verticalXs,
    g.verticalTops,
    g.verticalBottoms,
    g.verticalEdges,
    g.horizontalYs,
    g.horizontalLefts,
    g.horizontalRights,
    g.horizontalEdges,
    g.behindEdges,
    g.sharedEdges,
  ]) {
    _addCount(out, list.length);
    out.add(list.buffer.asUint8List(list.offsetInBytes, list.lengthInBytes));
  }
  for (final int count in [g.behindCards, g.sharedStretches, g.tightFans, g.unavoidableCrossings, g.unsettledPorts]) {
    _addCount(out, count);
  }
  return out.takeBytes();
}

/// The digest of [g] as the goldens hold it: the FNV-1a 64 hash and the byte length of [routeBytes].
Map<String, Object> routeDigest(RouteGeometry g) {
  final Uint8List bytes = routeBytes(g);
  return {'fnv1a64': fnv1a64Hex(bytes), 'bytes': bytes.length};
}

/// The digest of every golden case, by case key, in case order: every recording in both modes at
/// every [lineGateCardSizes] entry, then the 100 layout fuzz cases in both modes at the default
/// card size (W 240, H 62).
Map<String, Map<String, Object>> routerDigests() {
  final out = <String, Map<String, Object>>{};
  for (final LayoutMode mode in LayoutMode.values) {
    for (final RouterRecording rec in routerRecordings(mode)) {
      final RouteClasses c = routeGrid(rec.grid, rec.parentCounts);
      for (final RouteMetrics m in lineGateCardSizes) {
        final key = '${rec.name} ${mode.name} W${_px(m.width)} H${_px(m.height)} gapX${_px(m.gapX)} gapY${_px(m.gapY)}';
        out[key] = routeDigest(RouteGeometry.compute(c, m));
      }
    }
  }
  final List<String> cases = File('$_goldens/fuzz/cases.jsonl').readAsLinesSync();
  for (var i = 0; i < cases.length; i++) {
    final LayoutInput input = parseSpecInput(utf8.encode(cases[i])).input;
    for (final LayoutMode mode in LayoutMode.values) {
      final grid = GraphGridView.fromBytes(computeGraphGrid(input, mode: mode));
      final RouteClasses c = routeGrid(grid, inputParentCounts(input));
      out['fuzz $i ${mode.name}'] = routeDigest(RouteGeometry.compute(c, const RouteMetrics(width: 240, height: 62)));
    }
  }
  return out;
}

/// The text of the goldens file for [digests]: one case per line, in case order.
String routerGoldensJson(Map<String, Map<String, Object>> digests) {
  final String entries = [
    for (final MapEntry(:key, :value) in digests.entries) '  ${jsonEncode(key)}: ${jsonEncode(value)}',
  ].join(',\n');
  return '{\n$entries\n}\n';
}

/// The stack design sample [name] in [mode], without stacks and with the mixed stack request.
List<RouterRecording> _stackRecordings(String name, LayoutMode mode) {
  final ({LayoutInput input, int nowMs, SpecStackFacts? facts}) parsed = parseSpecInput(
    File('$_goldens/$name').readAsBytesSync(),
    stacks: true,
  );
  final Int32List counts = parsed.facts!.parentCount;
  final StackInput mixed = parseSpecStackRequest(
    File('$_goldens/stacks/request-mixed.json').readAsBytesSync(),
    parsed.facts!,
  );
  return [
    (name: name, grid: GraphGridView.fromBytes(computeGraphGrid(parsed.input, mode: mode)), parentCounts: counts),
    (
      name: '$name stacks-mixed',
      grid: GraphGridView.fromBytes(computeGraphGrid(parsed.input, mode: mode, stacks: mixed)),
      parentCounts: counts,
    ),
  ];
}

void _addCount(BytesBuilder out, int count) =>
    out.add((ByteData(8)..setInt64(0, count, Endian.host)).buffer.asUint8List());

/// [v] in a case key: without a fraction when it has none.
String _px(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';
