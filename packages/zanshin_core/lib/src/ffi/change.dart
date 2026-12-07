// SPDX-License-Identifier: MIT

import 'dart:ffi' as ffi;
import 'dart:typed_data'; // explicit for Uint8List clarity

import 'package:ffi/ffi.dart';
import 'package:meta/meta.dart';

import '../worker/worker_response.dart';
import 'bindings.dart';
import 'envelope_zanshin.ffi_generated.dart' as fbs;
import 'precondition.dart' show decodeEnvelopeErrorInternal;
import 'request_bytes.dart';
import 'zanshin_warning.dart';

// ── FFI adapter ───────────────────────────────────────────────────────────────

/// Call `zanshin_change` with the raw `u64` handle and a jj reverse-hex
/// [changeId] string, and return the FlatBuffers `Envelope` bytes.
///
/// Only the worker isolate calls this — raw handles never leave the worker
/// (Model A, Story 3.9). The C string for [changeId] is allocated by Dart
/// via `toNativeUtf8` and freed by Dart via `calloc.free` (AR-P-5 inbound
/// rule — Rust only borrows it for the duration of the call).
///
/// Errors: `ffi.null_pointer` (never — we always pass a valid pointer),
/// `ffi.invalid_handle`, `jj.change_not_found`, `jj.revset_resolution_error`
/// (an ambiguous change-id prefix, or a `revsets.short-prefixes` that fails to
/// load), `jj.jj_lib_error`.
Uint8List zanshinChange(int rawHandle, String changeId) {
  rejectInteriorNul(changeId, 'changeId');
  final ffi.Pointer<Utf8> p = changeId.toNativeUtf8();
  try {
    return readToken(zanshin_change(rawHandle, p.cast()));
  } finally {
    calloc.free(p); // outer: free the C string we allocated
  }
}

// ── Dart models ───────────────────────────────────────────────────────────────

/// Full metadata for one jj change (FR-JJ-6).
///
/// [id] is the stable reverse-hex change identifier (e.g. `"qpvuntsm…"`);
/// [commitId] is the Git-backend SHA that changes on every rebase.
final class Change {
  const Change({
    required this.id,
    required this.commitId,
    required this.parents,
    required this.parentCommitIds,
    required this.description,
    required this.author,
    required this.committer,
    required this.isSigned,
    required this.conflict,
    required this.conflictedPaths,
    required this.isAnonymous,
    required this.divergent,
    this.changePrefixLen = 0,
    this.changeOffset,
    this.parentPrefixLens = const [],
    this.parentOffsets = const [],
    this.warnings = const [],
  });

  /// Stable jj change identifier in reverse-hex form (e.g. `"qpvuntsm…"`).
  final String id;

  /// Git-backend commit hash in hex form (changes on rebase).
  final String commitId;

  /// Parent change ids in jj order; empty list for the root change.
  final List<String> parents;

  /// Parent commit ids in hex form, in the order of [parents]. A parent's change id may name more than one commit (a
  /// divergent or rewritten change); its commit id names exactly the parent.
  final List<String> parentCommitIds;

  /// The length of [id]'s shortest unique prefix; 0 when unknown.
  final int changePrefixLen;

  /// The `/n` jj prints after [id]: only for a divergent or hidden commit, 0 is the change's newest.
  final int? changeOffset;

  /// [changePrefixLen] of each parent, in the order of [parents].
  final List<int> parentPrefixLens;

  /// [changeOffset] of each parent, in the order of [parents].
  final List<int?> parentOffsets;

  /// Commit description; always present but may be empty (jj convention).
  final String description;

  final Signature author;
  final Signature committer;

  /// `true` if a cryptographic (GPG/SSH) signature is present (presence-only).
  final bool isSigned;

  /// Whether the change has merge conflicts.
  final ConflictState conflict;

  /// Conflicted file paths; empty when [conflict] is [ConflictState.clean].
  final List<String> conflictedPaths;

  /// `true` when the description is empty and no local bookmark targets this commit.
  final bool isAnonymous;

  /// `true` when this change id resolves to more than one visible commit.
  final bool divergent;

  /// The call's warnings (Story 9.32), in the CLI's print order; empty when
  /// there were none, and always empty on a change nested in another payload.
  final List<ZanshinWarning> warnings;

  /// Milliseconds since the Unix epoch when the change was authored.
  /// Derived from `author.timestampMillis`.
  int get authoredAt => author.timestampMillis;

  /// Milliseconds since the Unix epoch when the change was committed.
  /// Derived from `committer.timestampMillis`.
  int get committedAt => committer.timestampMillis;
}

/// Whether a change is conflict-free.
enum ConflictState {
  clean,
  conflicted,
}

/// Who authored or committed a change, and when.
final class Signature {
  const Signature({
    required this.name,
    required this.email,
    required this.timestampMillis,
    required this.tzOffsetMinutes,
  });

  /// Author/committer name (jj allows empty).
  final String name;

  /// Author/committer email (jj allows empty).
  final String email;

  /// Milliseconds since the Unix epoch (raw jj timestamp).
  final int timestampMillis;

  /// Timezone offset in minutes east of UTC (raw jj convention).
  final int tzOffsetMinutes;
}

// ── Decoder ───────────────────────────────────────────────────────────────────

/// Decode a `Change` `Envelope` buffer into a [Change].
///
/// Throws [ZanshinFfiException] on `!ok`, or when the payload is not a
/// `Change` table — guarding the union discriminant before the cast (same
/// discipline as `decodeStatusEnvelope`). A non-`Change` payload yields the
/// `ffi.unknown` sentinel rather than a raw `TypeError`.
///
/// Exposed for decode-contract tests with synthetic buffers; production calls
/// go through `ZanshinWorker.getChange`.
@visibleForTesting
Change decodeChangeEnvelope(Uint8List bytes) => _decodeChangeEnvelope(bytes);

/// Internal decoder used by production code in `zanshin_worker.dart`.
Change decodeChangeEnvelopeInternal(Uint8List bytes) => _decodeChangeEnvelope(bytes);

/// Map a generated `Change` TABLE into the Dart model.
///
/// Library-internal: the `Change` table is nested inside other payloads since
/// Story 9.6 (`ShowEntry.change`, `EvologEntry.change`), and both this file's
/// top-level decoder and `commit_views.dart` go through this one mapper — so a
/// field added to `Change` cannot be wired into one decoder only. [warnings] are
/// the enclosing envelope's — only the top-level decode passes any.
Change mapChangeTable(fbs.Change payload, {List<ZanshinWarning> warnings = const []}) => Change(
  id: payload.id ?? '',
  commitId: payload.commitId ?? '',
  parents: payload.parents?.toList() ?? const [],
  parentCommitIds: payload.parentCommitIds?.toList() ?? const [],
  description: payload.description ?? '',
  author: _mapSignature(payload.author),
  committer: _mapSignature(payload.committer),
  isSigned: payload.isSigned,
  conflict: _mapConflictState(payload.conflict),
  conflictedPaths: payload.conflictedPaths?.toList() ?? const [],
  isAnonymous: payload.isAnonymous,
  divergent: payload.divergent,
  changePrefixLen: payload.changePrefixLen,
  changeOffset: decodeChangeOffsetInternal(payload.changeOffset),
  parentPrefixLens: payload.parentPrefixLens?.toList() ?? const [],
  parentOffsets: payload.parentOffsets?.map(decodeChangeOffsetInternal).toList() ?? const [],
  warnings: warnings,
);

/// A change id's offset off the wire, where -1 is none: 0 is a valid offset, and flatc's Dart has no
/// optional scalars.
int? decodeChangeOffsetInternal(int offset) => offset < 0 ? null : offset;

Change _decodeChangeEnvelope(Uint8List bytes) {
  final env = fbs.Envelope(bytes);
  if (!env.ok) {
    throw decodeEnvelopeErrorInternal(env);
  }
  final Object? payload = env.data;
  if (payload is! fbs.Change) {
    throw ZanshinFfiException(
      'ffi.unknown',
      'expected Change payload, got ${env.dataType}',
    );
  }
  return mapChangeTable(payload, warnings: decodeEnvelopeWarningsInternal(env));
}

Signature _mapSignature(fbs.Signature? sig) => Signature(
  name: sig?.name ?? '',
  email: sig?.email ?? '',
  timestampMillis: sig?.timestampMillis ?? 0,
  tzOffsetMinutes: sig?.tzOffsetMinutes ?? 0,
);

ConflictState _mapConflictState(fbs.ConflictState state) => switch (state) {
  fbs.ConflictState.Clean => ConflictState.clean,
  fbs.ConflictState.Conflicted => ConflictState.conflicted,
};
