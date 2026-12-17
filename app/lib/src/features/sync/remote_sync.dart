// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../graph/graph_actions.dart' show exactNamePattern, jjCommand;
import '../settings/immutable_heads.dart' show tomlStringValue;

/// How the sync slice reaches a repository's remotes (Story 11.8): the CLI's default fetch and push remotes, every
/// remote's name, `jj git fetch` with the default remotes, the read-only remote-change poll and `jj git push`. The app's
/// adapter is [RepoRemoteSync] over the open handle; the tests pass a fake.
abstract interface class RemoteSync {
  /// The remotes `jj git fetch` without `--remote` fetches from (`RepoHandle.gitFetchRemotes`).
  Future<List<String>> fetchRemotes();

  /// The remotes `jj git push` without `--remote` pushes to (`RepoHandle.gitPushRemotes`).
  Future<List<String>> pushRemotes();

  /// Every configured remote's name (`RepoHandle.remotes`).
  Future<List<String>> remoteNames();

  /// The local and the remote bookmarks, in the order `jj bookmark list` prints them (`RepoHandle.bookmarks` with
  /// `allRemotes`).
  Future<List<Bookmark>> bookmarks();

  /// The local and the remote tags, in the order `jj tag list` prints them (`RepoHandle.tags`).
  Future<List<Tag>> tags();

  /// `jj git fetch` with the CLI's default remotes: no remote is passed (decision 16.44); with [remotes], `--remote`
  /// each of them, as an exact name pattern ([fetchCommand]).
  NetworkOperation<GitFetchResult> fetch({List<String>? remotes});

  /// What [remote] has now against the view, without fetching (`RepoHandle.remoteChanges`).
  NetworkOperation<WarnedList<RemoteRefChange>> remoteChanges(String remote);

  /// `jj git push` as [request] says (a dry run while [PushRequest.dryRun]).
  NetworkOperation<GitPushResult> push(PushRequest request);

  /// What the Push sheet needs from the config: the effective `revsets.git-sign-on-push`, `revsets.git-push` and
  /// `git.push`. The read needs no handle, so no running call holds it back.
  Future<PushConfig> pushConfig();

  /// The newest [limit] operations, the head first (`RepoHandle.opLog`, which snapshots first).
  Future<List<Operation>> operations({required int limit});

  /// `jj bookmark track` of the `NAME@REMOTE` [symbols] (`RepoHandle.bookmarkTrack`): what the Push sheet's push runs
  /// first, and its "Bring it in".
  Future<void> track(List<String> symbols);

  /// `jj tag track` of the `NAME@REMOTE` [symbols] (`RepoHandle.tagTrack`).
  Future<void> trackTags(List<String> symbols);

  /// `jj bookmark rename` of [oldName] to [newName] (`RepoHandle.bookmarkRename`; the Push sheet's "Rename mine…").
  Future<void> rename(String oldName, String newName);
}

/// The config the Push sheet reads.
@immutable
class PushConfig {
  /// The [signOnPushRevset], the [gitPushRevset] and [gitPush].
  const PushConfig({this.signOnPushRevset, this.gitPushRevset, this.gitPush});

  /// `revsets.git-sign-on-push`, the commits the push signs (it rebases their descendants); null when unset (jj's
  /// default `none()`) or unread. A deprecated `git.sign-on-push` arrives here migrated, as jj migrates it.
  final String? signOnPushRevset;

  /// `revsets.git-push`, the bare push's revset; null when unread.
  final String? gitPushRevset;

  /// `git.push`, the default push remotes, as its TOML text: only compared, never read; null when unset or unread.
  final String? gitPush;

  /// Whether the push can sign anything: [signOnPushRevset] is read and not jj's default `none()`.
  // shortcut: a text compare, so a revset that only evaluates to nothing still counts; a dry run's sign plan says
  // what it signs.
  bool get signOnPush => switch (signOnPushRevset?.trim()) {
    null || 'none()' => false, // l10n-ignore: jj's default revset
    _ => true,
  };
}

/// Which refs a push sends: the bare `jj git push`, a bulk flag, or refs named one by one.
enum PushMode {
  /// `jj git push` alone: `revsets.git-push` per remote and the tracked tags in it.
  bare,

  /// `--tracked`.
  tracked,

  /// `--all`.
  all,

  /// `--deleted`.
  deleted,

  /// `--bookmark` / `--tag` / `--change` / `--named` by hand.
  custom,
}

/// One `jj git push` with the parameters the Push sheet passes through (no `-r`, no `-o`; Story 11.8): the request the
/// port runs and the [command] the footer shows, which are the same.
@immutable
class PushRequest {
  /// A push to [remotes] (null: the default remotes, no flag) in [mode].
  const PushRequest({
    this.remotes,
    this.mode = PushMode.bare,
    this.bookmarks = const <String>[],
    this.tags = const <String>[],
    this.changes = const <String>[],
    this.named = const <String>[],
    this.allowEmptyDescription = false,
    this.allowPrivate = false,
    this.allowConflicts = false,
    this.dryRun = false,
    this.trackBookmarks = const <String>[],
    this.trackTags = const <String>[],
  });

  /// `--remote` names, each sent as an exact pattern; null for the default remotes.
  final List<String>? remotes;

  /// The mode; [bookmarks], [tags], [changes] and [named] belong to [PushMode.custom].
  final PushMode mode;

  /// `--bookmark` names, each sent as an exact pattern.
  final List<String> bookmarks;

  /// `--tag` names, each sent as an exact pattern.
  final List<String> tags;

  /// `--change` revisions.
  final List<String> changes;

  /// `--named NAME=REVISION` values.
  final List<String> named;

  /// `--allow-empty-description`.
  final bool allowEmptyDescription;

  /// `--allow-private`.
  final bool allowPrivate;

  /// `--allow-conflicts`.
  final bool allowConflicts;

  /// `--dry-run`: the plan only. The footer never shows it.
  final bool dryRun;

  /// No jj flag: the `NAME@REMOTE` bookmark symbols a dry run tracks before it plans, so it checks the push the
  /// tracking leads to. Kept by dry runs only; the footer never shows it.
  final List<String> trackBookmarks;

  /// No jj flag: the `NAME@REMOTE` tag symbols a dry run tracks before it plans, as [trackBookmarks].
  final List<String> trackTags;

  /// The patterns `--remote` passes; null for the default remotes.
  List<String>? get remotePatterns => remotes?.map(exactNamePattern).toList();

  /// The patterns `--bookmark` passes.
  List<String> get bookmarkPatterns => bookmarks.map(exactNamePattern).toList();

  /// The patterns `--tag` passes.
  List<String> get tagPatterns => tags.map(exactNamePattern).toList();

  /// This request as a dry run.
  PushRequest get asDryRun => _copy(dryRun: true);

  /// This request run for real, without tracking.
  PushRequest get asPush => _copy(dryRun: false);

  /// The command, shell-quoted, without `--dry-run`.
  String get command => jjCommand(<String>[
    'git', 'push', // l10n-ignore: jj command
    for (final String pattern in remotePatterns ?? const <String>[]) ...<String>[
      '--remote', // l10n-ignore: jj flag
      pattern,
    ],
    ?switch (mode) {
      PushMode.tracked => '--tracked', // l10n-ignore: jj flag
      PushMode.all => '--all', // l10n-ignore: jj flag
      PushMode.deleted => '--deleted', // l10n-ignore: jj flag
      PushMode.bare || PushMode.custom => null,
    },
    for (final String pattern in bookmarkPatterns) ...<String>['--bookmark', pattern], // l10n-ignore: jj flag
    for (final String pattern in tagPatterns) ...<String>['--tag', pattern], // l10n-ignore: jj flag
    for (final String change in changes) ...<String>['--change', change], // l10n-ignore: jj flag
    for (final String value in named) ...<String>['--named', value], // l10n-ignore: jj flag
    if (allowEmptyDescription) '--allow-empty-description', // l10n-ignore: jj flag
    if (allowPrivate) '--allow-private', // l10n-ignore: jj flag
    if (allowConflicts) '--allow-conflicts', // l10n-ignore: jj flag
  ]);

  @override
  int get hashCode => Object.hash(command, dryRun, Object.hashAll(trackBookmarks), Object.hashAll(trackTags));

  @override
  bool operator ==(Object other) =>
      other is PushRequest &&
      other.dryRun == dryRun &&
      other.command == command &&
      listEquals(other.trackBookmarks, trackBookmarks) &&
      listEquals(other.trackTags, trackTags);

  /// This request as a dry run that tracks the bookmark symbols [bookmarks] and the tag symbols [tags] first.
  PushRequest dryRunTracking({required List<String> bookmarks, required List<String> tags}) =>
      _copy(dryRun: true, trackBookmarks: bookmarks, trackTags: tags);

  /// This request in [mode] with nothing named (a mode's plan).
  PushRequest inMode(PushMode mode) => PushRequest(remotes: remotes, mode: mode, dryRun: true);

  @override
  String toString() {
    final tracking = <String>[
      if (trackBookmarks.isNotEmpty) 'track ${trackBookmarks.join(' ')}', // l10n-ignore: jj command
      if (trackTags.isNotEmpty) 'track tags ${trackTags.join(' ')}', // l10n-ignore: jj command
    ];
    return <String>[
      command,
      if (tracking.isNotEmpty) '(${tracking.join('; ')})',
      if (dryRun) '--dry-run', // l10n-ignore: jj flag
    ].join(' ');
  }

  PushRequest _copy({required bool dryRun, List<String>? trackBookmarks, List<String>? trackTags}) => PushRequest(
    remotes: remotes,
    mode: mode,
    bookmarks: bookmarks,
    tags: tags,
    changes: changes,
    named: named,
    allowEmptyDescription: allowEmptyDescription,
    allowPrivate: allowPrivate,
    allowConflicts: allowConflicts,
    dryRun: dryRun,
    trackBookmarks: dryRun ? trackBookmarks ?? this.trackBookmarks : const <String>[],
    trackTags: dryRun ? trackTags ?? this.trackTags : const <String>[],
  );
}

/// `jj git fetch` as [RemoteSync.fetch] runs it: no remote, else `--remote` with each of [remotes] as an exact name
/// pattern (a bare word is a glob to jj).
String fetchCommand(List<String>? remotes) => jjCommand(<String>[
  'git', 'fetch', // l10n-ignore: jj command
  for (final String remote in remotes ?? const <String>[]) ...<String>[
    '--remote', // l10n-ignore: jj flag
    exactNamePattern(remote),
  ],
]);

/// How many `jj undo` take back [pushes], operation ids of one click in order, from the head of [log]; null when one of
/// them would take back anything but those pushes and the signing jj ran before one.
int? undoSteps(List<Operation> log, List<String> pushes) {
  final int first = log.indexWhere((operation) => operation.id == pushes.first);
  final Iterable<Operation> taken = log.take(first + 1);
  final bool own = taken.every(
    (operation) =>
        pushes.contains(operation.id) ||
        operation.description == 'sign commits before push', // l10n-ignore: jj's operation
  );
  return first >= 0 && own ? first + 1 : null;
}

/// Reads the config value [name]; null when it is not set.
typedef ConfigValueRead = Future<String?> Function(String name);

/// [RemoteSync] over the open repository's handle; `config` reads one config name's effective value as TOML (the
/// environment's `configList`).
class RepoRemoteSync implements RemoteSync {
  /// The remotes of the repository [_open] returns the handle of (read at each call, as the project's handle is).
  RepoRemoteSync(this._open, {required this._config});

  final ValueGetter<RepoHandle> _open;
  final ConfigValueRead _config;

  RepoHandle get _handle => _open();

  @override
  Future<List<String>> fetchRemotes() async => await _handle.gitFetchRemotes();

  @override
  Future<List<String>> pushRemotes() async => await _handle.gitPushRemotes();

  @override
  Future<List<String>> remoteNames() async => <String>[
    for (final Remote remote in await _handle.remotes()) remote.name,
  ];

  @override
  Future<List<Bookmark>> bookmarks() async => await _handle.bookmarks(allRemotes: true);

  @override
  Future<List<Tag>> tags() async => await _handle.tags();

  @override
  NetworkOperation<GitFetchResult> fetch({List<String>? remotes}) => _handle.gitFetch(
    remotes: remotes == null ? const DefaultFetchRemotes() : NamedFetchRemotes(remotes.map(exactNamePattern).toList()),
  );

  @override
  NetworkOperation<WarnedList<RemoteRefChange>> remoteChanges(String remote) => _handle.remoteChanges(remote);

  @override
  NetworkOperation<GitPushResult> push(PushRequest request) => _handle.gitPush(
    remotes: request.remotePatterns,
    bookmarks: request.bookmarkPatterns,
    tags: request.tagPatterns,
    all: request.mode == PushMode.all,
    tracked: request.mode == PushMode.tracked,
    deleted: request.mode == PushMode.deleted,
    allowEmptyDescription: request.allowEmptyDescription,
    allowPrivate: request.allowPrivate,
    allowConflicts: request.allowConflicts,
    changes: request.changes,
    named: request.named,
    dryRun: request.dryRun,
    trackBookmarks: request.trackBookmarks,
    trackTags: request.trackTags,
  );

  @override
  Future<List<Operation>> operations({required int limit}) async => await _handle.opLog(limit: limit);

  @override
  Future<void> track(List<String> symbols) async => await _handle.bookmarkTrack(symbols);

  @override
  Future<void> trackTags(List<String> symbols) async => await _handle.tagTrack(symbols);

  @override
  Future<void> rename(String oldName, String newName) async => await _handle.bookmarkRename(oldName, newName);

  @override
  Future<PushConfig> pushConfig() async => PushConfig(
    signOnPushRevset: tomlStringValue(await _config('revsets.git-sign-on-push')), // l10n-ignore: jj config name
    gitPushRevset: tomlStringValue(await _config('revsets.git-push')), // l10n-ignore: jj config name
    gitPush: await _config('git.push'), // l10n-ignore: jj config name
  );
}
