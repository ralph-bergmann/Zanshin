// SPDX-License-Identifier: MIT

import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:meta/meta.dart';

import '../worker/worker_response.dart';
import 'bindings.dart';
import 'envelope_zanshin.ffi_generated.dart' as fbs;
import 'precondition.dart' show FinishFacts, decodeEnvelopeErrorInternal, decodeFinishFactsInternal;
import 'request_bytes.dart';
import 'selected_tree.dart' show SelectTreeVerb, TreeSelection, rejectTreeSelectionNuls, treeSelectionBuilder;
import 'zanshin_warning.dart';

// This file owns the Dart half of the whole mutation surface: the Story 6.5
// adapters (describe/new_change/edit/abandon/undo/git_fetch), Story 9.3's two
// content ops (restore/absorb), the MutationResult / AbsorbResult models, and
// their decoders. `dart:ffi` stays inside `ffi/` — only the worker isolate calls
// these adapters.

// ── FFI adapters ──────────────────────────────────────────────────────────────

/// Call `zanshin_describe` with the raw `u64` handle, [changeId], and
/// [description], and return the FlatBuffers `Envelope` bytes.
Uint8List zanshinDescribe(int rawHandle, String changeId, String description) {
  rejectInteriorNul(changeId, 'changeId');
  rejectInteriorNul(description, 'description');
  final ffi.Pointer<Utf8> changeIdPtr = changeId.toNativeUtf8();
  try {
    final ffi.Pointer<Utf8> descriptionPtr = description.toNativeUtf8();
    try {
      return readToken(zanshin_describe(rawHandle, changeIdPtr.cast(), descriptionPtr.cast()));
    } finally {
      calloc.free(descriptionPtr);
    }
  } finally {
    calloc.free(changeIdPtr);
  }
}

/// Call `zanshin_new_change` with the raw `u64` handle, [parents] and the
/// `jj new -A` / `-B` targets [insertAfter] / [insertBefore] (Story 9.48; empty =
/// the flag not given) or the positional [revsets] (Story 10.44 closing run;
/// revset text, alone), crossed as one `ChangeIdList` request buffer, and return
/// the FlatBuffers `Envelope` bytes.
Uint8List zanshinNewChange(
  int rawHandle,
  List<String> parents, {
  List<String> insertAfter = const [],
  List<String> insertBefore = const [],
  List<String> revsets = const [],
}) {
  rejectInteriorNuls(parents, 'parents');
  rejectInteriorNuls(insertAfter, 'insertAfter');
  rejectInteriorNuls(insertBefore, 'insertBefore');
  rejectInteriorNuls(revsets, 'revsets');
  return _withChangeIdListBytes(
    fbs.RequestKind.NewChange,
    parents,
    (ptr, len) => readToken(zanshin_new_change(rawHandle, ptr, len)),
    insertAfter: insertAfter,
    insertBefore: insertBefore,
    revsets: revsets,
  );
}

/// Call `zanshin_edit` with the raw `u64` handle and [changeId], and return the
/// FlatBuffers `Envelope` bytes.
Uint8List zanshinEdit(int rawHandle, String changeId) {
  rejectInteriorNul(changeId, 'changeId');
  final ffi.Pointer<Utf8> p = changeId.toNativeUtf8();
  try {
    return readToken(zanshin_edit(rawHandle, p.cast()));
  } finally {
    calloc.free(p); // outer: free the C string we allocated
  }
}

/// Call `zanshin_abandon` with the raw `u64` handle and [changeIds] (crossed as
/// a `ChangeIdList` request buffer), and return the FlatBuffers `Envelope` bytes.
Uint8List zanshinAbandon(int rawHandle, List<String> changeIds) {
  rejectInteriorNuls(changeIds, 'changeIds');
  return _withChangeIdListBytes(
    fbs.RequestKind.Abandon,
    changeIds,
    (ptr, len) => readToken(zanshin_abandon(rawHandle, ptr, len)),
  );
}

/// Call `zanshin_undo` with the raw `u64` handle and [allowCrossWorkspace] (the
/// CLI's `--allow-cross-workspace`, a plain C `bool` — ADR-0001's scalar rule),
/// and return the FlatBuffers `Envelope` bytes.
Uint8List zanshinUndo(int rawHandle, {bool allowCrossWorkspace = false}) =>
    readToken(zanshin_undo(rawHandle, allowCrossWorkspace));

/// Call `zanshin_redo` with the raw `u64` handle and [allowCrossWorkspace]
/// (Story 9.21, `zanshinUndo`'s counterpart), and return the FlatBuffers
/// `Envelope` bytes.
Uint8List zanshinRedo(int rawHandle, {bool allowCrossWorkspace = false}) =>
    readToken(zanshin_redo(rawHandle, allowCrossWorkspace));

/// Call `zanshin_restore` with the raw `u64` handle and a `RestoreRequest`
/// request buffer, and return the FlatBuffers `Envelope` bytes.
///
/// A `null` [from]/[into]/[changesIn] is the wire form of "the user did not
/// supply it", which is what applies the CLI's own defaults: if exactly one of
/// [from]/[into] is given the other is `@`; if neither is, the destination
/// ([changesIn], else `@`) is restored from its PARENT tree. [changesIn] may not
/// be combined with [from]/[into]. An empty [paths] means all paths; entries are
/// repo-relative PREFIXES — and an empty-STRING entry is the repository root, which
/// prefixes everything, so `paths: ['']` matches all paths just as `paths: []` does.
/// [exactPaths] matches each entry as one whole file instead (the CLI's
/// `root-file:`), so `foo` leaves `foo/a.txt` alone.
///
/// A non-null [tree] is the tree arm, `jj restore -i`: the destination takes
/// that tree — what `selectTree` returned with [SelectTreeVerb.restore] against
/// the restore's source tree — and [right] is the destination's tree ids the
/// selection saw (its `ShowEntry.treeIds`); not with a non-empty [paths].
Uint8List zanshinRestore(
  int rawHandle, {
  String? from,
  String? into,
  String? changesIn,
  List<String> paths = const <String>[],
  bool exactPaths = false,
  bool restoreDescendants = false,
  TreeSelection? tree,
  List<String> right = const <String>[],
}) {
  rejectInteriorNul(from, 'from');
  rejectInteriorNul(into, 'into');
  rejectInteriorNul(changesIn, 'changesIn');
  rejectInteriorNuls(paths, 'paths');
  if (tree != null) {
    rejectTreeSelectionNuls(tree);
  }
  rejectInteriorNuls(right, 'right');
  final Uint8List request = fbs.RestoreRequestObjectBuilder(
    kind: fbs.RequestKind.Restore,
    from: from,
    into: into,
    changesIn: changesIn,
    paths: paths,
    exactPaths: exactPaths,
    restoreDescendants: restoreDescendants,
    tree: tree == null ? null : treeSelectionBuilder(tree),
    right: tree == null ? null : right,
  ).toBytes();
  return withRequestBytes(request, (ptr, len) => readToken(zanshin_restore(rawHandle, ptr, len)));
}

/// Call `zanshin_absorb` with the raw `u64` handle and an `AbsorbRequest`
/// request buffer, and return the FlatBuffers `Envelope` bytes.
///
/// A `null` [from] means the source is `@`. A `null` [into] applies the CLI's own
/// `--into` default, the `mutable()` ALIAS, resolved through the repo's effective
/// config — so the user's `[revset-aliases]` decides what it denotes. Unlike
/// every other mutation argument [into] is a revset EXPRESSION, not a change id.
/// [paths] behaves exactly as in [zanshinRestore], empty-string entry included.
Uint8List zanshinAbsorb(
  int rawHandle, {
  String? from,
  String? into,
  List<String> paths = const <String>[],
}) {
  rejectInteriorNul(from, 'from');
  rejectInteriorNul(into, 'into');
  rejectInteriorNuls(paths, 'paths');
  final Uint8List request = fbs.AbsorbRequestObjectBuilder(
    kind: fbs.RequestKind.Absorb,
    from: from,
    into: into,
    paths: paths,
  ).toBytes();
  return withRequestBytes(request, (ptr, len) => readToken(zanshin_absorb(rawHandle, ptr, len)));
}

// ── Dart model ────────────────────────────────────────────────────────────────

/// Outcome of a successful mutation (mirrors `zanshin_jj::MutationResult`).
final class MutationResult {
  const MutationResult({
    required this.newOpId,
    required this.committed,
    required this.newChangeIds,
    required this.abandonedChangeIds,
    required this.workingCopyChangeId,
    required this.finish,
    this.warnings = const [],
    this.skippedRebases = 0,
    this.skippedHidden = 0,
    this.opSummary,
    this.opSummaryDefault = false,
  });

  /// The op-log head after this mutation: the operation it committed, or the
  /// head it found when it wrote nothing.
  final String newOpId;

  /// Whether this call's own transaction committed an operation — the CLI's
  /// `tx.finish` path, not its "Nothing changed." path. A snapshot or Git
  /// import operation the same call wrote before the verb does not count.
  /// Read this rather than comparing [newOpId] with a head read earlier: a
  /// foreign operation may land in between. The flag describes the operation
  /// of the result it sits in, so a nested precondition `gitRefs` result
  /// reports its own import or export operation.
  final bool committed;

  /// Change ids of genuinely new changes minted by this mutation. Empty for a
  /// rewrite ([MutationResult] of `describe`) or a pointer move (`edit`); empty
  /// for `abandon` — and `squash` — unless `@` itself was abandoned (then the
  /// replacement `@`); for `split` the one part with a new change id; for
  /// `metaedit` the ids `updateChangeId` minted, for `duplicate` the
  /// duplicates (parents before children); always
  /// empty for `undo`, `git_fetch` and `git_import` (jj-lib's import stats have
  /// no minted-change concept, and a replacement `@` is reported through
  /// [workingCopyChangeId]).
  final List<String> newChangeIds;

  /// The changes `abandon` abandoned, as full change ids in the evaluated
  /// revset's order (descendants before ancestors), each once, as `jj abandon`
  /// lists them — whatever order and repetition the caller's ids had. Always empty
  /// for every other mutation EXCEPT `git_fetch` and `squash`, which have no
  /// second place for them (a fetch's `GitFetchResult` nests this result) and
  /// so report jj-lib's OWN abandonments here: for
  /// `git_fetch` the commits the import dropped because they became unreachable
  /// in git (what `git.abandon-unreachable-commits` governs) — empty when that
  /// key is off, or when the fetch made nothing unreachable; for `squash` the
  /// sources it abandoned (Story 9.15). `git_import` keeps its
  /// abandonments in `GitImportResult.abandonedChangeIds` instead.
  final List<String> abandonedChangeIds;

  /// Change id of the working-copy commit (`@`) after this mutation; `null`
  /// when the workspace has no working-copy commit afterwards (e.g.
  /// `opRestore('000000000000')`, an undo to the root view — Story 9.12).
  final String? workingCopyChangeId;

  /// The colocated Git export failures this mutation's commit hit — the jj
  /// CLI's `finish_transaction` export report as data (Story 9.26). `null` when
  /// nothing failed to export, and always outside a colocated workspace. Every
  /// other `finish_transaction` caveat (the empty-identity note, `@` becoming
  /// immutable, a failed Git HEAD update) is one of the [warnings].
  final FinishFacts? finish;

  /// The call's warnings (Story 9.32), in the CLI's print order — empty when
  /// there were none, and always empty on a result nested in another payload
  /// (the enclosing result carries them).
  final List<ZanshinWarning> warnings;

  /// The commits `rebase` left in place because their parents did not change —
  /// the CLI's "Skipped rebase of {n} commits that were already in place."; 0
  /// for every other verb.
  final int skippedRebases;

  /// The targets `abandon` left alone because they were already hidden — the
  /// CLI's "Skipping {n} revisions that are already hidden."; 0 for every other
  /// verb. When every target was hidden, nothing was written ([committed] is
  /// `false`).
  final int skippedHidden;

  /// The summary of the operation `opRestore` restored to — the user's
  /// `templates.op_summary` rendered on it as plain text, what the CLI prints
  /// after "Restored to operation: ". `null` for every other verb.
  final String? opSummary;

  /// Whether [opSummary] comes from jj's default template; its text then
  /// starts with the 12-character short op id. `false` when [opSummary] is
  /// `null`.
  final bool opSummaryDefault;
}

/// Rebuild a [MutationResult] from its table — the ONE spelling every payload
/// that nests the shared mutation contract decodes through. An absent table is
/// an empty contract, not a crash. [warnings] are the enclosing envelope's —
/// only a top-level `MutationResult` decode passes any.
MutationResult decodeMutationResultInternal(
  fbs.MutationResult? m, {
  List<ZanshinWarning> warnings = const [],
}) => MutationResult(
  newOpId: m?.newOpId ?? '',
  committed: m?.committed ?? false,
  newChangeIds: m?.newChangeIds?.toList() ?? const [],
  abandonedChangeIds: m?.abandonedChangeIds?.toList() ?? const [],
  workingCopyChangeId: m?.workingCopyChangeId,
  finish: decodeFinishFactsInternal(m?.finish),
  warnings: warnings,
  skippedRebases: m?.skippedRebases ?? 0,
  skippedHidden: m?.skippedHidden ?? 0,
  opSummary: m?.opSummary,
  opSummaryDefault: m?.opSummaryDefault ?? false,
);

/// One path `absorb` could not split, with jj-lib's verbatim reason
/// (mirrors `zanshin_jj::SkippedPath`).
final class SkippedPath {
  const SkippedPath({required this.path, required this.reason});

  /// Repo-relative path in jj's internal (`/`-separated) form.
  final String path;

  /// jj-lib's own message — e.g. `Is a symlink`, `Is a conflict`,
  /// `Is a Git submodule`, `Access is denied: …`.
  final String reason;
}

/// Outcome of a successful `absorb` (mirrors `zanshin_jj::AbsorbResult`).
final class AbsorbResult {
  const AbsorbResult({
    required this.mutation,
    required this.rewrittenChangeIds,
    required this.sourceChangeId,
    required this.numRebased,
    required this.skippedPaths,
    this.warnings = const [],
  });

  /// The shared mutation contract: op id (the PRE-CALL head when nothing was
  /// absorbed) and the working-copy change id afterwards. Its `newChangeIds` /
  /// `abandonedChangeIds` are always empty for absorb.
  final MutationResult mutation;

  /// Change ids of the destination commits the hunks were absorbed INTO, in
  /// forward topological order. EMPTY means nothing was absorbable — and then no
  /// operation was written either.
  final List<String> rewrittenChangeIds;

  /// Change id of the source commit after the absorbed hunks were removed from
  /// it, or `null` when jj-lib abandoned the source (it became discardable) or
  /// nothing moved.
  final String? sourceChangeId;

  /// Number of descendant commits rebased. Excludes the destinations; includes
  /// the rewritten source.
  ///
  /// Crosses the wire as a `uint`: jj-lib counts in `usize`, and a count above
  /// 4294967295 SATURATES at that value rather than wrapping. It is a progress
  /// figure for the UI, never something a decision should key off.
  final int numRebased;

  /// Paths jj-lib refused to split. The CLI prints one warning per entry — each
  /// is also a `jj.absorb_path_skipped` entry of [warnings]; the remaining paths
  /// still absorb.
  final List<SkippedPath> skippedPaths;

  /// The call's warnings (Story 9.32), in the CLI's print order; empty when
  /// there were none. The nested [mutation] carries none of its own.
  final List<ZanshinWarning> warnings;
}

// ── Decoder ───────────────────────────────────────────────────────────────────

/// Decode a `MutationResult` `Envelope` buffer into a [MutationResult].
///
/// Exposed for decode-contract tests with synthetic buffers; production calls
/// go through `ZanshinWorker`'s mutation methods.
@visibleForTesting
MutationResult decodeMutationResultEnvelope(Uint8List bytes) => _decodeMutationResultEnvelope(bytes);

/// Internal decoder used by production code in `zanshin_worker.dart`.
MutationResult decodeMutationResultEnvelopeInternal(Uint8List bytes) => _decodeMutationResultEnvelope(bytes);

/// Decode an `AbsorbResult` `Envelope` buffer into an [AbsorbResult].
///
/// Exposed for decode-contract tests with synthetic buffers; production calls
/// go through `ZanshinWorker.absorb`.
@visibleForTesting
AbsorbResult decodeAbsorbResultEnvelope(Uint8List bytes) => _decodeAbsorbResultEnvelope(bytes);

/// Internal decoder used by production code in `zanshin_worker.dart`.
AbsorbResult decodeAbsorbResultEnvelopeInternal(Uint8List bytes) => _decodeAbsorbResultEnvelope(bytes);

MutationResult _decodeMutationResultEnvelope(Uint8List bytes) {
  final env = fbs.Envelope(bytes);
  if (!env.ok) {
    throw decodeEnvelopeErrorInternal(env);
  }
  final Object? payload = env.data;
  if (payload is! fbs.MutationResult) {
    throw ZanshinFfiException(
      'ffi.unknown',
      'expected MutationResult payload, got ${env.dataType}',
    );
  }
  return decodeMutationResultInternal(payload, warnings: decodeEnvelopeWarningsInternal(env));
}

AbsorbResult _decodeAbsorbResultEnvelope(Uint8List bytes) {
  final env = fbs.Envelope(bytes);
  if (!env.ok) {
    throw decodeEnvelopeErrorInternal(env);
  }
  final Object? payload = env.data;
  if (payload is! fbs.AbsorbResult) {
    throw ZanshinFfiException(
      'ffi.unknown',
      'expected AbsorbResult payload, got ${env.dataType}',
    );
  }
  return AbsorbResult(
    mutation: decodeMutationResultInternal(payload.mutation),
    rewrittenChangeIds: payload.rewrittenChangeIds?.toList() ?? const [],
    // Null-for-absence: the field is unset when jj-lib abandoned the source or
    // nothing moved — never coerced to ''.
    sourceChangeId: payload.sourceChangeId,
    numRebased: payload.numRebased,
    skippedPaths:
        payload.skippedPaths?.map((p) => SkippedPath(path: p.path ?? '', reason: p.reason ?? '')).toList() ?? const [],
    warnings: decodeEnvelopeWarningsInternal(env),
  );
}

// ── Request-buffer helpers ───────────────────────────────────────────────────

/// Build a `ChangeIdList` `FlatBuffers` request buffer for [ids] — plus, for
/// `zanshin_new_change` only, [insertAfter] / [insertBefore] (Story 9.48) and
/// [revsets] (Story 10.44 closing run) — and hand it to [fn] through
/// [withRequestBytes].
///
/// [kind] tags the buffer for ONE wrapper: this single table is read by both
/// `zanshin_new_change` (as `parents`) and `zanshin_abandon` (as `change_ids`),
/// and Rust refuses a buffer whose tag is not its own — so mis-routing it can no
/// longer abandon the commits the caller named as parents.
T _withChangeIdListBytes<T>(
  fbs.RequestKind kind,
  List<String> ids,
  RequestBytesCall<T> fn, {
  List<String>? insertAfter,
  List<String>? insertBefore,
  List<String>? revsets,
}) => withRequestBytes(
  fbs.ChangeIdListObjectBuilder(
    kind: kind,
    changeIds: ids,
    insertAfter: insertAfter,
    insertBefore: insertBefore,
    revsets: revsets,
  ).toBytes(),
  fn,
);
