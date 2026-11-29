// SPDX-License-Identifier: MIT

import 'dart:typed_data';

import 'layout_mode.dart';

/// A `direct` parent in [LayoutInput.parKind] (docs/graph-layout.md §2).
const parentDirect = 0;

/// An `indirect` parent in [LayoutInput.parKind].
const parentIndirect = 1;

/// A `missing` parent in [LayoutInput.parKind]; its [LayoutInput.parIdx] is −1.
const parentMissing = 2;

/// 2^53: every integer of an input lies in [−2^53, 2^53] (docs/graph-layout.md §1).
const maxSafeInt = 9007199254740992;

/// |utcOffsetMin| ≤ one day (docs/graph-layout.md §2 V4).
const maxUtcOffsetMin = 1440;

/// The layout engine's input (docs/graph-layout.md §2) as flat typed arrays (§8.3): per node its
/// timestamp, root flag and priority class, and every parent — `missing` ones included — in CSR
/// form. `now_ms` is not part of it: no shipped mode reads it (§12).
final class LayoutInput {
  /// An input of `ts.length` nodes; [validateLayoutInput] checks the values.
  LayoutInput({
    required this.utcOffsetMin,
    required this.ts,
    required this.hasTs,
    required this.isRoot,
    required this.priority,
    required this.parStart,
    required this.parIdx,
    required this.parKind,
  }) : n = ts.length;

  /// The viewer's fixed UTC offset in minutes for calendar days (D7): `free`'s day buckets and,
  /// in both modes, every node's day key (Story 4.14).
  final int utcOffsetMin;

  /// The node count.
  final int n;

  /// Each node's committer timestamp in epoch ms; meaningful only where [hasTs] is 1.
  final Int64List ts;

  /// 1 where the node has a timestamp, 0 where it has none (`ts_ms` null).
  final Uint8List hasTs;

  /// 1 for the repository's root commit.
  final Uint8List isRoot;

  /// Each node's ordering class (§11.2), 0 ≤ priority < 2^31; lower wins a branch's continuation and
  /// the main branch (§4.3).
  final Int32List priority;

  /// Node i's parents are `parStart[i] ..< parStart[i + 1]`, in jj's stream order (n + 1 entries).
  final Int32List parStart;

  /// Each parent's target node index, −1 for a `missing` parent.
  final Int32List parIdx;

  /// Each parent's kind: [parentDirect], [parentIndirect] or [parentMissing].
  final Uint8List parKind;
}

/// A [StackInput.workingCopy] code: the node is no workspace's working copy.
const workingCopyNone = 0;

/// A [StackInput.workingCopy] code: another workspace's working copy.
const workingCopyOther = 1;

/// A [StackInput.workingCopy] code: this workspace's `@`.
const workingCopyThis = 2;

/// The stack request of docs/graph-layout.md §4.8 (Story 4.13) with the per-node facts its run rule
/// reads (§2, amended), as flat typed arrays index-aligned with the [LayoutInput]. The request is
/// already resolved to node indices: the engine never sees a key.
final class StackInput {
  /// A request over the facts; [validateStackInput] checks the values.
  StackInput({
    required this.immutable,
    required this.parentCount,
    required this.hasRef,
    required this.workingCopy,
    required this.expandedNodes,
    required this.collapsedNodes,
    required this.keepOpenNodes,
  });

  /// 1 where the commit is immutable (in `::(immutable_heads() | root())`), else 0.
  final Uint8List immutable;

  /// Each commit's real parent count, Missing parents included (Story 4.10's `parent_count`).
  final Int32List parentCount;

  /// 1 where a bookmark (local or remote) or a tag points at the commit, else 0.
  final Uint8List hasRef;

  /// Each node's working-copy code: [workingCopyNone], [workingCopyOther] or [workingCopyThis].
  final Uint8List workingCopy;

  /// The nodes the request names as expanded (a run's oldest member expands that run).
  final Int32List expandedNodes;

  /// The nodes the request names as collapsed (a run's oldest member collapses that run).
  final Int32List collapsedNodes;

  /// The nodes whose run stays expanded whatever else holds (the selection, a go-to target).
  final Int32List keepOpenNodes;
}

/// Checks [stacks] against docs/graph-layout.md §2 V5 for an input of [n] nodes and throws a
/// [LayoutContractException] with rule `V5`: the four fact arrays have n entries, every
/// working-copy code is one of the three with at most one [workingCopyThis], every parent count is
/// ≥ 0, and every request node lies in [0, n).
void validateStackInput(StackInput stacks, int n) {
  final Uint8List immutable = stacks.immutable;
  final Int32List parentCount = stacks.parentCount;
  final Uint8List hasRef = stacks.hasRef;
  final Uint8List workingCopy = stacks.workingCopy;
  if (immutable.length != n || parentCount.length != n || hasRef.length != n || workingCopy.length != n) {
    throw LayoutContractException(
      'V5',
      'stack facts of ${immutable.length}, ${parentCount.length}, ${hasRef.length} and '
          '${workingCopy.length} entries for $n nodes',
    );
  }
  _validateStackNodeFacts(workingCopy, parentCount, n);
  for (final (name, nodes) in [
    ('expanded', stacks.expandedNodes),
    ('collapsed', stacks.collapsedNodes),
    ('keep-open', stacks.keepOpenNodes),
  ]) {
    for (final node in nodes) {
      if (node < 0 || node >= n) {
        throw LayoutContractException('V5', 'the $name request names node $node, not in [0, $n)');
      }
    }
  }
}

/// Checks [input] against docs/graph-layout.md §2 V1–V4 and throws a [LayoutContractException]
/// naming the first rule it breaks: V4 for the offset, then per node in index order V4 for its
/// timestamp and priority and V1, V2, V3 for each parent in order.
void validateLayoutInput(LayoutInput input) {
  final int n = input.n;
  final int offset = input.utcOffsetMin;
  if (offset < -maxUtcOffsetMin || offset > maxUtcOffsetMin) {
    throw LayoutContractException('V4', 'utcOffsetMin $offset is not within ±$maxUtcOffsetMin');
  }
  final Int64List ts = input.ts;
  final Uint8List hasTs = input.hasTs;
  final Int32List priority = input.priority;
  final Int32List parStart = input.parStart;
  final Int32List parIdx = input.parIdx;
  final Uint8List parKind = input.parKind;
  // V3: seen[idx] == i + 1 ⇔ node i already has a parent with target idx.
  final seen = Int32List(n);
  for (var i = 0; i < n; i++) {
    if (hasTs[i] != 0 && (ts[i] > maxSafeInt || ts[i] < -maxSafeInt)) {
      throw LayoutContractException('V4', 'node $i: timestamp ${ts[i]} is not within ±2^53');
    }
    // An Int32List cannot hold 2^31 or more: such a class wraps to a negative value.
    if (priority[i] < 0) {
      throw LayoutContractException('V4', 'node $i: priority ${priority[i]} is not within [0, 2^31)');
    }
    _validateParents(i, parStart, parIdx, parKind, seen);
  }
}

/// The per-node part of [validateStackInput]: working-copy codes and parent counts, in node order.
void _validateStackNodeFacts(Uint8List workingCopy, Int32List parentCount, int n) {
  var self = -1;
  for (var i = 0; i < n; i++) {
    final int code = workingCopy[i];
    if (code > workingCopyThis) {
      throw LayoutContractException('V5', 'node $i: working-copy code $code is unknown');
    }
    if (code == workingCopyThis) {
      if (self >= 0) {
        throw LayoutContractException('V5', 'nodes $self and $i are both this workspace\'s working copy');
      }
      self = i;
    }
    if (parentCount[i] < 0) {
      throw LayoutContractException('V5', 'node $i: parent count ${parentCount[i]} is negative');
    }
  }
}

/// Checks node [i]'s parents in order against V1, V2 and V3; [seen] holds `i + 1` at each parent
/// target node [i] already has.
void _validateParents(int i, Int32List parStart, Int32List parIdx, Uint8List parKind, Int32List seen) {
  final int n = seen.length;
  for (int k = parStart[i]; k < parStart[i + 1]; k++) {
    final int idx = parIdx[k];
    final int kind = parKind[k];
    if (kind > parentMissing) {
      throw LayoutContractException('V1', 'node $i: parent $k has the unknown kind $kind');
    }
    if ((idx == -1) != (kind == parentMissing)) {
      throw LayoutContractException('V1', 'node $i: parent $k has target $idx with kind $kind');
    }
    if (idx == -1) {
      continue;
    }
    if (idx <= i || idx >= n) {
      throw LayoutContractException('V2', 'node $i: parent target $idx is not in ($i, $n)');
    }
    if (seen[idx] == i + 1) {
      throw LayoutContractException('V3', 'node $i: parent target $idx is repeated');
    }
    seen[idx] = i + 1;
  }
}
