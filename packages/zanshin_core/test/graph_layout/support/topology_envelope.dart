// SPDX-License-Identifier: MIT

// Synthetic GraphTopology envelopes for the input builder's tests (Story 4.11), built with the
// generated `fbs.GraphTopologyObjectBuilder` (pattern of test/ffi/graph_test.dart).

import 'dart:typed_data';

import 'package:zanshin_core/src/ffi/envelope_zanshin.ffi_generated.dart' as fbs;
import 'package:zanshin_core/src/ffi/graph_topology_view.dart';
import 'package:zanshin_core/src/graph_layout/layout_input.dart';

/// A synthetic `GraphTopology` envelope of `edges.length` nodes: node i's edges are `edges[i]`,
/// each `(target, kind)` (a Missing edge's target is −1 unless given otherwise); [roots] carry the
/// root flag; [timestamps] (one per node) are present iff given; [anchors] are node lists. For the
/// stack facts (Story 4.13): [flags] adds flag bits per node, [parentCounts] overrides a node's
/// parent count (default: its edge count), [refs] are `(node, kind, remote)` entries (a null
/// remote is the local one), [workingCopies] `(node, workspace)` entries; node i's change id is
/// 16 bytes of `changeIds[i] ?? i` (two nodes may share one) and its commit id 20 bytes of i.
Uint8List topologyEnvelope(
  List<List<(int, fbs.GraphEdgeKind)>> edges, {
  Set<int> roots = const {},
  List<int>? timestamps,
  List<List<int>> anchors = const [],
  Map<int, int> flags = const {},
  Map<int, int> parentCounts = const {},
  List<(int, fbs.TopologyRefKind, String?)> refs = const [],
  List<(int, String)> workingCopies = const [],
  Map<int, int> changeIds = const {},
}) {
  final int n = edges.length;
  final edgeStart = <int>[0];
  for (final e in edges) {
    edgeStart.add(edgeStart.last + e.length);
  }
  final anchorStart = <int>[0];
  for (final a in anchors) {
    anchorStart.add(anchorStart.last + a.length);
  }
  return fbs.EnvelopeObjectBuilder(
    ok: true,
    dataType: fbs.PayloadTypeId.GraphTopology,
    data: fbs.GraphTopologyObjectBuilder(
      operationId: 'ab' * 64,
      allCount: n,
      commitIds: [for (var i = 0; i < n; i++) ...List.filled(20, i & 0xFF)],
      changeIds: [for (var i = 0; i < n; i++) ...List.filled(16, (changeIds[i] ?? i) & 0xFF)],
      commitIdStride: 20,
      changeIdStride: 16,
      flags: [
        for (var i = 0; i < n; i++) (roots.contains(i) ? GraphTopologyView.flagRoot : 0) | (flags[i] ?? 0),
      ],
      changeOffset: List.filled(n, 0),
      changeIdPrefixLen: List.filled(n, 1),
      commitIdPrefixLen: List.filled(n, 1),
      parentCount: [for (var i = 0; i < n; i++) parentCounts[i] ?? edges[i].length],
      edgeStart: edgeStart,
      edgeTarget: [
        for (final List<(int, fbs.GraphEdgeKind)> e in edges)
          for (final (int target, _) in e) target,
      ],
      edgeKind: [
        for (final List<(int, fbs.GraphEdgeKind)> e in edges)
          for (final (_, fbs.GraphEdgeKind kind) in e) kind,
      ],
      timestamps: timestamps,
      refs: [
        for (final (int node, fbs.TopologyRefKind kind, String? remote) in refs)
          fbs.TopologyRefObjectBuilder(node: node, kind: kind, name: 'ref$node', remote: remote, synced: true),
      ],
      workingCopies: [
        for (final (int node, String workspace) in workingCopies)
          fbs.TopologyWorkingCopyObjectBuilder(node: node, workspace: workspace),
      ],
      anchorStart: anchorStart,
      anchorNode: [for (final List<int> a in anchors) ...a],
      extraOperationIds: const [],
    ),
  ).toBytes();
}

/// Node [i]'s parents in [input] as `(idx, kind)` pairs.
List<(int, int)> parentsOf(LayoutInput input, int i) => [
  for (int k = input.parStart[i]; k < input.parStart[i + 1]; k++) (input.parIdx[k], input.parKind[k]),
];
