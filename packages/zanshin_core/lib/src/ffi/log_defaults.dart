// SPDX-License-Identifier: MIT

import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../worker/worker_response.dart';
import 'bindings.dart';
import 'envelope_zanshin.ffi_generated.dart' as fbs;
import 'precondition.dart' show decodeEnvelopeErrorInternal;
import 'request_bytes.dart';
import 'zanshin_warning.dart';

// ── FFI adapter ───────────────────────────────────────────────────────────────

/// Call `zanshin_log_defaults` with the raw `u64` handle and return the
/// FlatBuffers `Envelope` bytes.
///
/// Only the worker isolate calls this — raw handles never leave the worker
/// (Model A, Story 3.9). No CString argument: log-defaults is handle-only,
/// exactly like `zanshinRemotes`.
Uint8List zanshinLogDefaults(int rawHandle) => readToken(zanshin_log_defaults(rawHandle));

// ── Dart models ───────────────────────────────────────────────────────────────

/// The repo's EFFECTIVE `jj log` defaults (Story 4.9) — the values the user's own
/// `jj` CLI would apply, after their `[revsets]` / `[ui]` config overrides.
///
/// These are pre-fills for `RepoHandle.graphTopology`'s `revset` / `prioritize`
/// / `shortPrefixes` pass-throughs (FR-JJ-17), never applied silently — the UI
/// shows them and the user edits them. The compile-time constants in
/// `graph_topology_view.dart` (`defaultLogRevset`, `defaultGraphPrioritize`,
/// `defaultShortPrefixes`) are the *builtin* values and stay available for a
/// pre-config pre-fill; this model is the config-resolved source the UI should
/// prefer.
final class LogDefaults {
  /// Wrap the four effective values.
  const LogDefaults({
    required this.log,
    required this.logGraphPrioritize,
    required this.shortPrefixes,
    required this.syntheticElided,
    this.warnings = const [],
  });

  /// `revsets.log` — the revset `jj log` shows without `-r`.
  final String log;

  /// `revsets.log-graph-prioritize` — the branch emitted first.
  final String logGraphPrioritize;

  /// `revsets.short-prefixes` — the shortest-prefix disambiguation set.
  ///
  /// Falls back to [log] when the config key is absent from every layer; an
  /// EMPTY string means disambiguation is DISABLED and is returned verbatim.
  final String shortPrefixes;

  /// `ui.log-synthetic-elided-nodes` — render elided ancestry as synthetic rows.
  final bool syntheticElided;

  /// The call's warnings (Story 9.32), in the CLI's print order; empty when
  /// there were none.
  final List<ZanshinWarning> warnings;
}

// ── Decoder ───────────────────────────────────────────────────────────────────

/// Decode a `LogDefaults` `Envelope` buffer into a [LogDefaults].
///
/// Exposed for decode-contract tests with synthetic buffers; production calls
/// go through `ZanshinWorker.logDefaults`.
@visibleForTesting
LogDefaults decodeLogDefaultsEnvelope(Uint8List bytes) => _decodeLogDefaultsEnvelope(bytes);

/// Internal decoder used by production code in `zanshin_worker.dart`.
LogDefaults decodeLogDefaultsEnvelopeInternal(Uint8List bytes) => _decodeLogDefaultsEnvelope(bytes);

LogDefaults _decodeLogDefaultsEnvelope(Uint8List bytes) {
  final env = fbs.Envelope(bytes);
  if (!env.ok) {
    throw decodeEnvelopeErrorInternal(env);
  }
  final Object? payload = env.data;
  if (payload is! fbs.LogDefaults) {
    throw ZanshinFfiException(
      'ffi.unknown',
      'expected LogDefaults payload, got ${env.dataType}',
    );
  }
  return _mapLogDefaults(payload, decodeEnvelopeWarningsInternal(env));
}

LogDefaults _mapLogDefaults(fbs.LogDefaults d, List<ZanshinWarning> warnings) => LogDefaults(
  log: d.log ?? '',
  logGraphPrioritize: d.logGraphPrioritize ?? '',
  shortPrefixes: d.shortPrefixes ?? '',
  syntheticElided: d.syntheticElided,
  warnings: warnings,
);
