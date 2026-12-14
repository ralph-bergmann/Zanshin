// SPDX-License-Identifier: MIT

// WHY: this file holds the adapters of the three ignore calls; its first type, `IgnorePlace`, is
// only one of their arguments, so a file named after it would hide the adapters.
// ignore_for_file: extra_lints/prefer_match_file_name

import 'dart:typed_data';

import '../worker/worker_response.dart';
import 'bindings.dart';
import 'envelope_zanshin.ffi_generated.dart' as fbs;
import 'precondition.dart' show decodeEnvelopeErrorInternal;
import 'request_bytes.dart';

// The interior-NUL checks below are the direct-caller backstop, as in `file_ops.dart`: the primary
// ones are on the calling side, in `ZanshinWorker`.

// ── FFI adapters ─────────────────────────────────────────────────────────────

/// Call `zanshin_ignore_options` with the raw `u64` handle and an `IgnoreOptionsRequest` request
/// buffer, and return the FlatBuffers `Envelope` bytes. [folder] says that [path] is a folder.
Uint8List zanshinIgnoreOptions(int rawHandle, String path, {required bool folder}) {
  rejectInteriorNul(path, 'path');
  final Uint8List request = fbs.IgnoreOptionsRequestObjectBuilder(
    kind: fbs.RequestKind.IgnoreOptions,
    path: path,
    folder: folder,
  ).toBytes();
  return callWithRequest(request, (ptr, len) => zanshin_ignore_options(rawHandle, ptr, len));
}

/// Call `zanshin_ignore_matches` with the raw `u64` handle and an `IgnoreMatchesRequest` request
/// buffer, and return the FlatBuffers `Envelope` bytes.
Uint8List zanshinIgnoreMatches(int rawHandle, String path, IgnorePlace place, String rule) {
  rejectInteriorNul(path, 'path');
  rejectInteriorNul(rule, 'rule');
  final Uint8List request = fbs.IgnoreMatchesRequestObjectBuilder(
    kind: fbs.RequestKind.IgnoreMatches,
    path: path,
    place: place.wire,
    rule: rule,
  ).toBytes();
  return callWithRequest(request, (ptr, len) => zanshin_ignore_matches(rawHandle, ptr, len));
}

/// Call `zanshin_ignore` with the raw `u64` handle and an `IgnoreRequest` request buffer, and
/// return the FlatBuffers `Envelope` bytes; an ok one carries an `UntrackResult`.
Uint8List zanshinIgnore(int rawHandle, String path, IgnorePlace place, String rule, List<String> untrack) {
  rejectInteriorNul(path, 'path');
  rejectInteriorNul(rule, 'rule');
  rejectInteriorNuls(untrack, 'untrack');
  final Uint8List request = fbs.IgnoreRequestObjectBuilder(
    kind: fbs.RequestKind.Ignore,
    path: path,
    place: place.wire,
    rule: rule,
    untrack: untrack,
  ).toBytes();
  return callWithRequest(request, (ptr, len) => zanshin_ignore(rawHandle, ptr, len));
}

// ── Dart models ──────────────────────────────────────────────────────────────

/// The ignore file a rule goes to (mirrors `zanshin_jj::IgnorePlace`).
enum IgnorePlace {
  /// The `.gitignore` in the project's folder.
  project(fbs.IgnorePlace.Project),

  /// The `.gitignore` in the folder that holds the path.
  folder(fbs.IgnorePlace.Folder),

  /// `info/exclude` in the Git directory: not committed.
  infoExclude(fbs.IgnorePlace.InfoExclude),

  /// The global excludes file: for every repository of the user.
  global(fbs.IgnorePlace.Global);

  const IgnorePlace(this.wire);

  /// The wire value.
  final fbs.IgnorePlace wire;
}

/// What a rule names (mirrors `zanshin_jj::IgnoreChoice`).
enum IgnoreChoice {
  /// Only this file.
  file(fbs.IgnoreChoice.File),

  /// Every file with this name.
  name(fbs.IgnoreChoice.Name),

  /// Every file with this extension.
  extension(fbs.IgnoreChoice.Extension),

  /// Every file with its last two extensions (`*.g.dart`).
  doubleExtension(fbs.IgnoreChoice.DoubleExtension),

  /// Every file with this extension in the folder of the path.
  extensionHere(fbs.IgnoreChoice.ExtensionHere),

  /// The folder: the path itself when it is one, else the one that holds it.
  folder(fbs.IgnoreChoice.Folder);

  const IgnoreChoice(this.wire);

  /// The wire value.
  final fbs.IgnoreChoice wire;
}

/// One ignore file a rule can go to (mirrors `zanshin_jj::IgnoreTarget`).
final class IgnoreTarget {
  const IgnoreTarget({required this.place, required this.path});

  /// Which one it is.
  final IgnorePlace place;

  /// Its path to show: relative to the project, or with `~` for the home folder, or absolute. The
  /// file need not exist.
  final String path;
}

/// The ways to ignore one path (mirrors `zanshin_jj::IgnoreOptions`).
final class IgnoreOptions {
  const IgnoreOptions({required this.targets, required this.rules});

  /// The ignore files this project has for the path.
  final List<IgnoreTarget> targets;

  /// The line of each choice in the file of each place. A missing pair means that the choice cannot
  /// be written there.
  final Map<(IgnoreChoice, IgnorePlace), String> rules;
}

/// One tracked file a rule matches (mirrors `zanshin_jj::IgnoreMatch`).
final class IgnoreMatch {
  const IgnoreMatch({required this.path, required this.committed});

  /// Repo-relative path in jj's internal (`/`-separated) form.
  final String path;

  /// Whether a parent of `@` has the file; else it is new in `@`.
  final bool committed;
}

// ── Decoders ─────────────────────────────────────────────────────────────────

/// Decode an `IgnoreOptions` `Envelope` buffer.
IgnoreOptions decodeIgnoreOptionsEnvelopeInternal(Uint8List bytes) {
  final fbs.IgnoreOptions payload = _payload(bytes);
  return IgnoreOptions(
    targets: [
      for (final fbs.IgnoreTarget target in payload.targets ?? const [])
        IgnoreTarget(place: _place(target.place), path: target.path ?? ''),
    ],
    rules: {
      for (final fbs.IgnoreRule rule in payload.rules ?? const [])
        (_choice(rule.choice), _place(rule.place)): rule.rule ?? '',
    },
  );
}

/// Decode an `IgnoreMatches` `Envelope` buffer.
List<IgnoreMatch> decodeIgnoreMatchesEnvelopeInternal(Uint8List bytes) => [
  for (final fbs.IgnoreMatch file in _payload<fbs.IgnoreMatches>(bytes).files ?? const [])
    IgnoreMatch(path: file.path ?? '', committed: file.committed),
];

T _payload<T>(Uint8List bytes) {
  final env = fbs.Envelope(bytes);
  if (!env.ok) {
    throw decodeEnvelopeErrorInternal(env);
  }
  final Object? payload = env.data;
  if (payload is! T) {
    throw ZanshinFfiException('ffi.unknown', 'expected $T payload, got ${env.dataType}');
  }
  return payload;
}

IgnorePlace _place(fbs.IgnorePlace wire) => IgnorePlace.values.firstWhere((place) => place.wire == wire);

IgnoreChoice _choice(fbs.IgnoreChoice wire) => IgnoreChoice.values.firstWhere((choice) => choice.wire == wire);
