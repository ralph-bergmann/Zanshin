// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show JjMessage, ZsChangeId;

import '../../l10n/strings.dart';
import '../projects/project_repos.dart';
import 'graph_layout.dart' show jjRevsetSymbol;

/// Runs verbs on the graph's changes (Story 10.9). A refusal throws [ZanshinFfiException].
abstract interface class GraphActions {
  /// Runs [action].
  Future<MutationResult> run(GraphAction action);

  /// `jj absorb --from <from>` with the CLI's defaults (Story 10.36): [GraphAbsorb]'s verb, whose result names the
  /// changes the hunks went into.
  Future<AbsorbResult> absorb(String from);

  /// The op-log head's id (`jj op log -n 1`, which snapshots first).
  Future<String> headOpId();
}

/// One jj verb on the graph's changes (Story 10.9): its parameters passed through with the CLI's defaults, the one jj
/// v0.46.0 [command] it runs (change ids included, POSIX shell-quoted) and the cards it makes [pendingKeys]. Callers
/// pass the target; nothing here guesses one.
@immutable
sealed class GraphAction {
  const GraphAction();

  /// The full jj command, as the user would type it.
  String get command;

  /// The cards shown pending while it runs.
  Set<String> get pendingKeys;
}

/// `jj edit <id>`.
final class GraphEdit extends GraphAction {
  /// Edits [id].
  const GraphEdit(this.id);

  /// The change to edit.
  final String id;

  @override
  String get command => _jj(<String>['edit', id]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => <String>{id};
}

/// `jj describe <id> -m <paragraph>…`.
final class GraphDescribe extends GraphAction {
  /// Sets [id]'s description to [description], shown as one `-m` unless [paragraphs] says how it was joined.
  const GraphDescribe(this.id, this.description, {this.paragraphs});

  /// The CLI's `-m` [paragraphs], joined as `jj describe -m … -m …` joins them ([joinMessageParagraphs]).
  GraphDescribe.fromParagraphs(this.id, List<String> this.paragraphs) : description = joinMessageParagraphs(paragraphs);

  /// The change to describe.
  final String id;

  /// The new description.
  final String description;

  /// The `-m` paragraphs [description] was joined from; null shows [description] as one.
  final List<String>? paragraphs;

  @override
  String get command => _jj(<String>[
    'describe', id, // l10n-ignore: jj command
    for (final String paragraph in paragraphs ?? <String>[description]) ..._message(paragraph),
  ]);

  @override
  Set<String> get pendingKeys => <String>{id};
}

/// `jj new <parents>`, `jj new -A <insertAfter> -B <insertBefore>`, `jj new <revsets>`.
final class GraphNew extends GraphAction {
  /// A new change on [parents], inserted after [insertAfter] / before [insertBefore], or on the commits [revsets] name.
  const GraphNew({
    this.parents = const <String>[],
    this.insertAfter = const <String>[],
    this.insertBefore = const <String>[],
    this.revsets = const <String>[],
    this.revsetTarget,
  });

  /// The new change's parents.
  final List<String> parents;

  /// `-A`.
  final List<String> insertAfter;

  /// `-B`.
  final List<String> insertBefore;

  /// Positional revsets (a bookmark or tag symbol): they run as given and show shell-quoted; jj resolves them, not
  /// Zanshin.
  final List<String> revsets;

  /// The change key [revsets] name now — the pending card, the reload anchor and the selection follow.
  final String? revsetTarget;

  @override
  String get command => _jj(<String>[
    'new', // l10n-ignore: jj command
    ...parents,
    ...revsets,
    for (final id in insertAfter) ...<String>['-A', id],
    for (final id in insertBefore) ...<String>['-B', id],
  ]);

  @override
  Set<String> get pendingKeys => <String>{...parents, ?revsetTarget, ...insertAfter, ...insertBefore};
}

/// `jj rebase -s <source>` or `-r <revisions>`, with `-o <onto>` or `-A <insertAfter>` / `-B <insertBefore>` (Story
/// 10.10); the CLI's defaults for the rest.
final class GraphRebase extends GraphAction {
  /// A rebase of [source] (with descendants) or [revisions] (alone) to [onto], or after / before.
  const GraphRebase({
    this.source = const <String>[],
    this.revisions = const <String>[],
    this.onto = const <String>[],
    this.insertAfter = const <String>[],
    this.insertBefore = const <String>[],
  });

  /// `-s`.
  final List<String> source;

  /// `-r`.
  final List<String> revisions;

  /// `-o`.
  final List<String> onto;

  /// `-A`.
  final List<String> insertAfter;

  /// `-B`.
  final List<String> insertBefore;

  @override
  String get command => _jj(<String>[
    'rebase', // l10n-ignore: jj command
    for (final id in source) ...<String>['-s', id],
    for (final id in revisions) ...<String>['-r', id],
    for (final id in onto) ...<String>['-o', id],
    for (final id in insertAfter) ...<String>['-A', id],
    for (final id in insertBefore) ...<String>['-B', id],
  ]);

  @override
  Set<String> get pendingKeys => <String>{...source, ...revisions, ...onto, ...insertAfter, ...insertBefore};
}

/// `jj duplicate <revisions> -o <onto>` (Story 10.10).
final class GraphDuplicate extends GraphAction {
  /// Duplicates [revisions] onto [onto].
  const GraphDuplicate({required this.revisions, required this.onto});

  /// The changes to duplicate.
  final List<String> revisions;

  /// `-o`.
  final List<String> onto;

  @override
  String get command => _jj(<String>[
    'duplicate', // l10n-ignore: jj command
    ...revisions,
    for (final id in onto) ...<String>['-o', id],
  ]);

  @override
  Set<String> get pendingKeys => <String>{...revisions, ...onto};
}

/// `jj abandon <ids>` (no confirmation, as the CLI).
final class GraphAbandon extends GraphAction {
  /// Abandons [ids].
  const GraphAbandon(this.ids);

  /// The changes to abandon.
  final List<String> ids;

  @override
  String get command => _jj(<String>['abandon', ...ids]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => ids.toSet();
}

/// `jj revert -r <id> -B @`; jj's `templates.revert_description` writes the description.
final class GraphRevert extends GraphAction {
  /// Reverts [id] before @.
  const GraphRevert(this.id);

  /// The change to revert.
  final String id;

  @override
  String get command => _jj(<String>['revert', '-r', id, '-B', '@']); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => <String>{id};
}

/// What a dragged diff carries (Story 10.27), for its label and toast: the [files] (a rename's source not counted), the
/// [hunks] (a whole file counts its sections, a partial one its picked keys, each at least 1), the single file's base
/// [name] (null for several files) and whether every file is [whole].
@immutable
final class GraphDiffWhat {
  /// A diff of [files] files and [hunks] hunks.
  const GraphDiffWhat({required this.files, required this.hunks, required this.whole, this.name});

  /// The files, without rename sources.
  final int files;

  /// The hunks.
  final int hunks;

  /// The single file's base name; null for several.
  final String? name;

  /// Whether every file is whole.
  final bool whole;

  @override
  int get hashCode => Object.hash(files, hunks, name, whole);

  @override
  bool operator ==(Object other) =>
      other is GraphDiffWhat &&
      other.files == files &&
      other.hunks == hunks &&
      other.name == name &&
      other.whole == whole;
}

/// `jj squash`: [revision] into its parent (`-r`), or [from] into [into] (each `null`/empty = @). With [hunks] (Story
/// 10.27) it moves that selection of the one [from] — `-i`, no paths.
final class GraphSquash extends GraphAction {
  /// A squash with the CLI's defaults.
  const GraphSquash({
    this.revision,
    this.from = const <String>[],
    this.into,
    this.paths = const <String>[],
    this.message,
    this.useDestinationMessage = false,
    this.keepEmptied = false,
    this.editedDescription,
    this.hunks,
    this.what,
  });

  /// The hunk selection of the one [from]; null: the paths arm.
  final HunkChoice? hunks;

  /// A dragged diff's files and hunks (Story 10.27): the toast names them; null for every other squash.
  final GraphDiffWhat? what;

  /// `-r`.
  final String? revision;

  /// `--from`.
  final List<String> from;

  /// `--into`.
  final String? into;

  /// Repo-relative paths of whole files (`root-file:` filesets); empty = everything.
  final List<String> paths;

  /// `-m`, one entry per paragraph.
  final List<String>? message;

  /// `-u`.
  final bool useDestinationMessage;

  /// `-k`.
  final bool keepEmptied;

  /// The text saved in the CLI's editor (not part of [command]: the CLI opens its editor for it).
  final String? editedDescription;

  @override
  String get command => _jj(<String>[
    'squash', // l10n-ignore: jj command
    if (hunks != null) '-i',
    if (revision case final String revision) ...<String>['-r', revision],
    for (final id in from) ...<String>['--from', id],
    if (into case final String into) ...<String>['--into', into],
    for (final paragraph in message ?? const <String>[]) ..._message(paragraph),
    if (useDestinationMessage) '-u',
    if (keepEmptied) '-k',
    if (hunks == null)
      for (final path in paths) 'root-file:${_filesetString(path)}', // l10n-ignore: jj command
  ]);

  @override
  Set<String> get pendingKeys => <String>{?revision, ...from, ?into};

  /// This squash with [description] as the editor's saved text.
  GraphSquash withEditedDescription(String description) => GraphSquash(
    revision: revision,
    from: from,
    into: into,
    paths: paths,
    message: message,
    useDestinationMessage: useDestinationMessage,
    keepEmptied: keepEmptied,
    editedDescription: description,
    hunks: hunks,
    what: what,
  );
}

/// `jj absorb --from <id>` with the CLI's defaults: into `mutable()`, all paths (Story 10.36). It runs through
/// [GraphActions.absorb], whose result names the changes the hunks went into.
final class GraphAbsorb extends GraphAction {
  /// Absorbs [id]'s hunks into its mutable ancestors.
  const GraphAbsorb(this.id);

  /// The change to absorb from.
  final String id;

  @override
  String get command => _jj(<String>['absorb', '--from', id]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => <String>{id};
}

/// A hunk selection for a verb's tree arm (Story 10.26): what `RepoHandle.selectTree` takes — the revision's parent
/// tree as the selection saw it ([left], `ShowEntry.parentTreeIds`) and the selected [files].
final class HunkChoice {
  /// [files] selected against [left].
  const HunkChoice({required this.left, required this.files});

  /// The revision's parent tree ids.
  final List<String> left;

  /// The selected files; a changed file not listed keeps its parent side.
  final List<FileSelection> files;
}

/// `jj commit [-i] -m <paragraph>… [root-file:<path>…]`: commits @ — the CLI takes no revision — with [paths]
/// (empty: everything), its description the `-m` [message] paragraphs. With [hunks] (Story 10.26) it commits that
/// selection instead — `-i`, the builtin diff editor's choice, no paths.
final class GraphCommit extends GraphAction {
  /// Commits [paths] (or [hunks]) of @, whose key is [id].
  const GraphCommit(this.id, {required this.message, this.paths = const <String>[], this.hunks});

  /// @'s key: the anchor and the pending card, not part of [command].
  final String id;

  /// `-m`, one entry per paragraph.
  final List<String> message;

  /// Repo-relative paths of whole files (`root-file:` filesets); empty = everything. Ignored with [hunks].
  final List<String> paths;

  /// The hunk selection; null: the paths arm.
  final HunkChoice? hunks;

  @override
  String get command => _jj(<String>[
    'commit', // l10n-ignore: jj command
    if (hunks != null) '-i',
    for (final paragraph in message) ..._message(paragraph),
    if (hunks == null)
      for (final path in paths) 'root-file:${_filesetString(path)}', // l10n-ignore: jj command
  ]);

  @override
  Set<String> get pendingKeys => <String>{id};
}

/// `jj split -r <id> [-A <t>] [-B <t>] [-i] [-m <paragraph>…] root-file:<path>…`: [paths] go into the selected
/// change, which keeps the change id; the rest becomes its child. With [hunks] (Story 10.26) that selection goes
/// instead — `-i`, no paths. With [insertAfter] / [insertBefore] (Story 10.27) the selection becomes a new change there
/// and the rest keeps the change id.
final class GraphSplit extends GraphAction {
  /// Splits [paths] (or [hunks]) out of [id].
  const GraphSplit(
    this.id, {
    required this.message,
    this.paths = const <String>[],
    this.hunks,
    this.insertAfter = const <String>[],
    this.insertBefore = const <String>[],
    this.what,
  });

  /// The change to split.
  final String id;

  /// `-m`, one entry per paragraph; null: no `-m`, both parts keep the description.
  final List<String>? message;

  /// Repo-relative paths of whole files (`root-file:` filesets) of the selected part. Ignored with [hunks].
  final List<String> paths;

  /// The hunk selection; null: the paths arm.
  final HunkChoice? hunks;

  /// `-A`.
  final List<String> insertAfter;

  /// `-B`.
  final List<String> insertBefore;

  /// A dragged diff's files and hunks (Story 10.27): the toast names them; null for the composer's split.
  final GraphDiffWhat? what;

  @override
  String get command => _jj(<String>[
    'split', '-r', id, // l10n-ignore: jj command
    for (final t in insertAfter) ...<String>['-A', t],
    for (final t in insertBefore) ...<String>['-B', t],
    if (hunks != null) '-i',
    for (final paragraph in message ?? const <String>[]) ..._message(paragraph),
    if (hunks == null)
      for (final path in paths) 'root-file:${_filesetString(path)}', // l10n-ignore: jj command
  ]);

  @override
  Set<String> get pendingKeys => <String>{id, ...insertAfter, ...insertBefore};
}

/// `jj restore [-c <changesIn>] [-i] [root-file:<path>…]`: the composer's Discard. [paths] of [changesIn] (null:
/// @) go back to the parent's content; descendants are rebased (the CLI's default). With [keep] the change gets the
/// tree [keep] selects instead — what stays, the complement of the discarded pick — written by `diffedit` against
/// [right]: `-i`, no paths.
final class GraphRestore extends GraphAction {
  /// Discards [paths] (or all but [keep]) of the change whose key is [id].
  const GraphRestore(
    this.id, {
    required this.what,
    this.changesIn,
    this.paths = const <String>[],
    this.keep,
    this.right = const <String>[],
  });

  /// The change's key: the anchor and the pending card.
  final String id;

  /// `-c`; null on @.
  final String? changesIn;

  /// Repo-relative paths of whole files (`root-file:` filesets) to discard. Ignored with [keep].
  final List<String> paths;

  /// What the change keeps; null: the paths arm.
  final HunkChoice? keep;

  /// The change's tree ids the pick was made in (`ShowEntry.treeIds`): a change edited since is refused.
  final List<String> right;

  /// The discarded files and hunks, for the toast.
  final GraphDiffWhat what;

  @override
  String get command => _jj(<String>[
    'restore', // l10n-ignore: jj command
    if (changesIn case final String changesIn) ...<String>['-c', changesIn],
    if (keep != null) '-i',
    if (keep == null)
      for (final path in paths) 'root-file:${_filesetString(path)}', // l10n-ignore: jj command
  ]);

  @override
  Set<String> get pendingKeys => <String>{id};
}

/// Appends [rule] to the ignore file at [place], then `jj file untrack <untrack>`: one call, because a refused untrack
/// takes the rule out again. An undo takes back only the untracking.
final class GraphIgnore extends GraphAction {
  /// Adds [rule] for [path] at [place] and stops tracking [untrack].
  const GraphIgnore({required this.path, required this.place, required this.rule, this.untrack = const <String>[]});

  /// The file or folder the rule was made for; its folder is where [IgnorePlace.folder] lies.
  final String path;

  /// The ignore file.
  final IgnorePlace place;

  /// The line.
  final String rule;

  /// The files jj stops tracking, each by its own path.
  final List<String> untrack;

  @override
  String get command => untrack.isEmpty
      // Writing the rule alone runs no verb: jj only records the changed ignore file.
      ? _jj(<String>['util', 'snapshot']) // l10n-ignore: jj command
      : _jj(<String>[
          'file', 'untrack', // l10n-ignore: jj command
          for (final path in untrack) 'root-file:${_filesetString(path)}', // l10n-ignore: jj command
        ]);

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj bookmark create <names> [-r <revision>]` (`null` = @).
final class GraphBookmarkCreate extends GraphAction {
  /// Creates [names] on [revision].
  const GraphBookmarkCreate(this.names, {this.revision});

  /// The bookmark names.
  final List<String> names;

  /// The target.
  final String? revision;

  @override
  String get command => _jj(<String>[
    'bookmark', 'create', // l10n-ignore: jj command
    ...names.map(jjRevsetSymbol),
    if (revision case final String revision) ...<String>['-r', revision],
  ]);

  @override
  Set<String> get pendingKeys => <String>{?revision};
}

/// `jj bookmark delete <names>`: exactly these names (a glob-like one as `exact:`).
final class GraphBookmarkDelete extends GraphAction {
  /// Deletes the bookmarks [names].
  const GraphBookmarkDelete(this.names);

  /// The bookmark names.
  final List<String> names;

  /// The patterns jj receives, the same text the command shows.
  List<String> get patterns => names.map(_exactPattern).toList();

  @override
  String get command => _jj(<String>['bookmark', 'delete', ...patterns]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj bookmark move <names> [--from …] [--to <to>]` (`to` `null` = @).
final class GraphBookmarkMove extends GraphAction {
  /// Moves [names] to [to].
  const GraphBookmarkMove(this.names, {this.from = const <String>[], this.to});

  /// The exact bookmark names.
  final List<String> names;

  /// `--from`.
  final List<String> from;

  /// `--to`.
  final String? to;

  @override
  String get command => _jj(<String>[
    'bookmark', 'move', // l10n-ignore: jj command
    ...names.map(_exactPattern),
    for (final id in from) ...<String>['--from', id],
    if (to case final String to) ...<String>['--to', to],
  ]);

  @override
  Set<String> get pendingKeys => <String>{?to};
}

/// `jj bookmark rename <old> <new> [--overwrite-existing]`.
final class GraphBookmarkRename extends GraphAction {
  /// Renames [oldName] to [newName].
  const GraphBookmarkRename(this.oldName, this.newName, {this.overwriteExisting = false});

  /// The current name.
  final String oldName;

  /// The new name.
  final String newName;

  /// `--overwrite-existing`.
  final bool overwriteExisting;

  @override
  String get command => _jj(<String>[
    'bookmark', 'rename', jjRevsetSymbol(oldName), jjRevsetSymbol(newName), // l10n-ignore: jj command
    if (overwriteExisting) '--overwrite-existing',
  ]);

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj bookmark track <name>@<remote>` (Story 10.14): exactly that remote bookmark.
final class GraphBookmarkTrack extends GraphAction {
  /// Tracks [name]@[remote].
  const GraphBookmarkTrack(this.name, this.remote);

  /// The bookmark name.
  final String name;

  /// The remote.
  final String remote;

  /// The `BOOKMARK@REMOTE` symbol jj receives, the same text the command shows.
  String get symbol => remoteBookmarkSymbol(name, remote);

  @override
  String get command => _jj(<String>['bookmark', 'track', symbol]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj bookmark untrack <name>@<remote>` (Story 10.14): exactly that remote bookmark.
final class GraphBookmarkUntrack extends GraphAction {
  /// Stops tracking [name]@[remote].
  const GraphBookmarkUntrack(this.name, this.remote);

  /// The bookmark name.
  final String name;

  /// The remote.
  final String remote;

  /// The `BOOKMARK@REMOTE` symbol jj receives, the same text the command shows.
  String get symbol => remoteBookmarkSymbol(name, remote);

  @override
  String get command => _jj(<String>['bookmark', 'untrack', symbol]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj bookmark forget <name>` (Story 10.44): exactly that name (a glob-like one as `exact:`).
final class GraphBookmarkForget extends GraphAction {
  /// Forgets the bookmark [name].
  const GraphBookmarkForget(this.name);

  /// The bookmark name.
  final String name;

  /// The pattern jj receives, the same text the command shows.
  String get pattern => _exactPattern(name);

  @override
  String get command => _jj(<String>['bookmark', 'forget', pattern]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj tag delete <names>` (Story 10.44): exactly these names (a glob-like one as `exact:`).
final class GraphTagDelete extends GraphAction {
  /// Deletes the tags [names].
  const GraphTagDelete(this.names);

  /// The tag names.
  final List<String> names;

  /// The patterns jj receives, the same text the command shows.
  List<String> get patterns => names.map(_exactPattern).toList();

  @override
  String get command => _jj(<String>['tag', 'delete', ...patterns]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj tag set <names> [-r <revision>] [--allow-move]` (Story 10.45; `null` = @).
final class GraphTagSet extends GraphAction {
  /// Sets the tags [names] on [revision]; [allowMove] lets an existing tag move.
  const GraphTagSet(this.names, {this.revision, this.allowMove = false});

  /// The tag names.
  final List<String> names;

  /// The target.
  final String? revision;

  /// `--allow-move`.
  final bool allowMove;

  @override
  String get command => _jj(<String>[
    'tag', 'set', // l10n-ignore: jj command
    ...names.map(jjRevsetSymbol),
    if (revision case final String revision) ...<String>['-r', revision],
    if (allowMove) '--allow-move',
  ]);

  @override
  Set<String> get pendingKeys => <String>{?revision};
}

/// `jj tag track <name>@<remote>` (Story 10.44): exactly that remote tag.
final class GraphTagTrack extends GraphAction {
  /// Tracks the tag [name]@[remote].
  const GraphTagTrack(this.name, this.remote);

  /// The tag name.
  final String name;

  /// The remote.
  final String remote;

  /// The `TAG@REMOTE` symbol jj receives, the same text the command shows.
  String get symbol => remoteBookmarkSymbol(name, remote);

  @override
  String get command => _jj(<String>['tag', 'track', symbol]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj tag untrack <name>@<remote>` (Story 10.44): exactly that remote tag.
final class GraphTagUntrack extends GraphAction {
  /// Stops tracking the tag [name]@[remote].
  const GraphTagUntrack(this.name, this.remote);

  /// The tag name.
  final String name;

  /// The remote.
  final String remote;

  /// The `TAG@REMOTE` symbol jj receives, the same text the command shows.
  String get symbol => remoteBookmarkSymbol(name, remote);

  @override
  String get command => _jj(<String>['tag', 'untrack', symbol]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// [name]@[remote] as a remote bookmark (or tag) symbol in a command or a revset, as `jj bookmark list` prints it
/// (`format_remote_symbol`, dsl/src/revset_parser.rs @ v0.48.0): each part as [jjRevsetSymbol] spells it.
String remoteBookmarkSymbol(String name, String remote) => '${jjRevsetSymbol(name)}@${jjRevsetSymbol(remote)}';

/// The bookmark or tag [name], on [remote] when it is a remote one, as Copy name puts it on the clipboard: one shell
/// word that a jj command reads as that ref. jj itself takes a tag before a bookmark of the same name, and where it
/// takes a name pattern, `{a,b}` in a name is a glob.
String copiedRefName(String name, String? remote) =>
    shellQuote(remote == null ? jjRevsetSymbol(name) : remoteBookmarkSymbol(name, remote));

/// `jj undo` of Zanshin's own latest operation, [of]'s.
final class GraphUndo extends GraphAction {
  /// Undoes [of], which wrote the last [steps] operations.
  const GraphUndo(this.of, {this.steps = 1});

  /// The action undone.
  final GraphAction of;

  /// How many times `jj undo` runs.
  final int steps;

  @override
  String get command => _jj(<String>['undo']); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj redo` of Zanshin's own latest undo, [of]'s action.
final class GraphRedo extends GraphAction {
  /// Redoes [of], whose undo took [steps] steps.
  const GraphRedo(this.of, {this.steps = 1});

  /// The action redone.
  final GraphAction of;

  /// How many times `jj redo` runs.
  final int steps;

  @override
  String get command => _jj(<String>['redo']); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// The value of [operation]'s `args` tag (the command line that wrote it), or null.
String? operationArgs(Operation operation) {
  for (final OperationTag tag in operation.tags) {
    if (tag.key == 'args') {
      return tag.value;
    }
  }
  return null;
}

/// An operation from the op log (Story 11.9), as a [GraphUndo] names what it undid: not a verb of its own — [command]
/// is its `args` tag (the command line that wrote it) or else its description.
final class GraphLoggedOperation extends GraphAction {
  /// The operation [id] (forward hex) with its [description] and `args` tag [args].
  const GraphLoggedOperation(this.id, this.description, {this.args});

  /// [operation] from the op log: its first description line and its `args` tag.
  factory GraphLoggedOperation.of(Operation operation) =>
      GraphLoggedOperation(operation.id, operation.description.split('\n').first, args: operationArgs(operation));

  /// The operation's id.
  final String id;

  /// jj's description of the operation.
  final String description;

  /// The value of its `args` tag, when it has one.
  final String? args;

  @override
  String get command => args ?? description;

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// `jj op restore <operation>` (Story 9.12), with the CLI's defaults.
final class GraphOpRestore extends GraphAction {
  /// Restores the repository to [op].
  const GraphOpRestore(this.op);

  /// The operation, as the op log lists it. Its toast shows the summary in the result ([MutationResult.opSummary]).
  final Operation op;

  /// The operation id, as jj's 12-hex short id.
  String get operation => shortOperationId(op.id);

  @override
  String get command => _jj(<String>['op', 'restore', operation]); // l10n-ignore: jj command

  @override
  Set<String> get pendingKeys => const <String>{};
}

/// [id] as jj shows and takes an operation id: its first 12 hex digits (`format_short_operation_id`).
// change-id-ignore: an operation id
String shortOperationId(String id) => id.substring(0, math.min(12, id.length));

/// `jj op show <operation>`, as the Undo Timeline's disabled Show changes names it (Story 11.9).
String jjOpShowCommand(String operation) => _jj(<String>['op', 'show', operation]); // l10n-ignore: jj command

/// The description `-m` [paragraphs] make (`join_message_paragraphs`, `../jj` v0.46.0 cli/src/description_util.rs:421):
/// each non-empty paragraph ends with a newline, and the paragraphs are joined by one more.
String joinMessageParagraphs(List<String> paragraphs) =>
    paragraphs.map((p) => p.isEmpty || p.endsWith('\n') ? p : '$p\n').join('\n');

/// `jj log -r <revset>`, shell-quoted as the action commands are (Story 10.21's footer).
String jjLogCommand(String revset) => _jj(<String>['log', '-r', revset]); // l10n-ignore: jj command

/// `jj` plus [args], each POSIX shell-quoted (the Push sheet's footer, Story 11.8).
String jjCommand(List<String> args) => _jj(args);

/// [text] as one POSIX shell word, quoted as [jjCommand] quotes its words (Story 11.18's `git remote remove`).
String shellQuote(String text) => _shellQuote(text);

/// [name] as a name pattern matching only itself, the text jj receives and the command shows (Story 11.8).
String exactNamePattern(String name) => _exactPattern(name);

/// `jj` plus [args], each POSIX shell-quoted.
String _jj(List<String> args) => <String>['jj', ...args.map(_shellQuote)].join(' '); // l10n-ignore: jj command

/// `-m <text>`; a text clap would read as a flag goes as `--message=<text>`.
List<String> _message(String text) => text.startsWith('-') ? <String>['--message=$text'] : <String>['-m', text];

// No leading `=`: zsh's EQUALS option expands `=word` to a command path.
final _shellSafe = RegExp(r'^[A-Za-z0-9@%+:,./_-][A-Za-z0-9@%+=:,./_-]*$');

/// [text] as one POSIX shell word: bare when it holds only safe characters, else single-quoted.
String _shellQuote(String text) => _shellSafe.hasMatch(text) ? text : "'${text.replaceAll("'", r"'\''")}'";

/// [name] as a name pattern matching only itself: a bare pattern is a glob, so a name with a glob character (jj-core
/// `is_glob_char` @ v0.48.0: `?*[]{}\`) is `exact:`.
String _exactPattern(String name) => name.contains(RegExp(r'[*?[\]{}\\]'))
    ? 'exact:${revsetStringLiteral(name)}' // l10n-ignore: jj's pattern
    : jjRevsetSymbol(name);

// fileset.pest's `identifier` @ v0.48.0, without the glob characters.
final _filesetIdentifier = RegExp(r'^[A-Za-z0-9+\-.@_/]+$');

// A path takes a revset's string literal: fileset.pest and revset.pest define `string_literal` alike (@ v0.48.0).
String _filesetString(String path) => _filesetIdentifier.hasMatch(path) ? path : revsetStringLiteral(path);

/// How a [GraphAction] ended, as `GraphViewModel.run` reports it.
sealed class GraphActionResult {
  const GraphActionResult();
}

/// The verb ran; [outcome] is what the model published.
final class GraphActionDone extends GraphActionResult {
  /// A finished action.
  const GraphActionDone(this.outcome);

  /// Its outcome.
  final GraphOutcome outcome;
}

/// jj refused, with [error] verbatim.
final class GraphActionRefused extends GraphActionResult {
  /// A refusal.
  const GraphActionRefused(this.error);

  /// jj's error: code, context, hints and warnings.
  final ZanshinFfiException error;
}

/// Nothing ran, for [reason].
final class GraphActionDisabled extends GraphActionResult {
  /// A disabled trigger.
  const GraphActionDisabled(this.reason);

  /// Why.
  final GraphDisabledReason reason;
}

/// Why a trigger runs nothing.
enum GraphDisabledReason {
  /// Another action runs.
  busy,

  /// The working copy is stale; `jj workspace update-stale` recovers it.
  stale,

  /// The graph did not load: what it shows may be old, and jj may refuse every command.
  failed,

  /// No own operation to undo or redo.
  nothingToUndo,

  /// The op-log head is no longer Zanshin's own operation.
  foreignOperation,

  /// The project closed: its handle refuses every call.
  closed,
}

/// What one action did (Story 10.9), for the toast (10.23), the Change menu (11.13) and the animations (10.20): the
/// [action], jj's [result] or [error], whether it is [undoable], and the op hints.
@immutable
class GraphOutcome {
  /// An outcome of [action].
  const GraphOutcome(
    this.action, {
    this.result,
    this.error,
    this.undoable = false,
    this.anchor,
    this.flash = const <String>[],
    this.workingCopyKey,
    this.names = const <String, ZsChangeId>{},
  });

  /// The action; a [GraphUndo] or [GraphRedo] names the action it undid or redid.
  final GraphAction action;

  /// jj's facts on success.
  final MutationResult? result;

  /// jj's refusal, verbatim.
  final ZanshinFfiException? error;

  /// Whether it wrote an operation an undo can take back.
  final bool undoable;

  /// The card the reload was anchored on.
  final String? anchor;

  /// The cards to flash (a squash's destination, a bookmark move's target).
  final List<String> flash;

  /// The working-copy card's key before it ran: the card an action argument `@` named.
  final String? workingCopyKey;

  /// What a toast calls the commits of [action], by their keys (`graphOutcomeNames`).
  final Map<String, ZsChangeId> names;

  /// The changes it created, from [result].
  List<String> get born => result?.newChangeIds ?? const <String>[];

  /// jj's warnings, on success and on a refusal.
  List<ZanshinWarning> get warnings => result?.warnings ?? error?.warnings ?? const <ZanshinWarning>[];

  /// The name of [key], a commit's key or a change id from [result], which knows no commit: that one has a name only
  /// when one commit of the change is named.
  ZsChangeId? nameOf(String key) {
    final Iterable<ZsChangeId> ofChange = names.values.where((name) => name.id == key);
    return names[key] ?? (ofChange.length == 1 ? ofChange.single : null);
  }
}

/// jj's revision symbol of this workspace's working-copy commit.
const graphWorkingCopySymbol = '@'; // l10n-ignore: jj revset

/// [GraphActions] over an open [ProjectRepo]'s handle, one call per action.
class RepoGraphActions implements GraphActions {
  /// The actions of [_repo].
  RepoGraphActions(this._repo);

  /// `-B @`: jj resolves `@` after the pre-verb snapshot, so a divergent `@` names its own commit, not its change.
  static Future<MutationResult> _revertBeforeAt(RepoHandle handle, String id) =>
      handle.revert(revisions: <String>[id], insertBefore: const <String>[graphWorkingCopySymbol]);

  /// The tree [hunks] select in [revision] (`null`: @), for [verb]'s tree arm (Story 9.50's contract).
  static Future<TreeSelection> _tree(RepoHandle handle, String? revision, HunkChoice hunks, SelectTreeVerb verb) async {
    final SelectedTree tree = await handle.selectTree(
      revision: revision,
      left: hunks.left,
      files: hunks.files,
      verb: verb,
    );
    return TreeSelection.of(tree, left: hunks.left);
  }

  /// `jj commit -i`: the selected tree, then the commit's tree arm.
  static Future<MutationResult> _commitTree(RepoHandle handle, List<String> message, HunkChoice hunks) async =>
      handle.commit(message: message, tree: await _tree(handle, null, hunks, SelectTreeVerb.commit));

  /// `jj restore -i`: the tree [keep] selects in [changesIn] (`null`: @), written by restore's tree arm — a change
  /// edited since its [right] tree refuses `jj.stale_selection`.
  static Future<MutationResult> _restoreTree(
    RepoHandle handle,
    String? changesIn,
    HunkChoice keep,
    List<String> right,
  ) async => handle.restore(
    changesIn: changesIn,
    tree: await _tree(handle, changesIn, keep, SelectTreeVerb.restore),
    right: right,
  );

  /// `jj split`: the split's mutation, carrying the call's warnings (the nested result has none); with
  /// [GraphSplit.hunks] the selected tree goes as its tree arm.
  static Future<MutationResult> _split(RepoHandle handle, GraphSplit action) async {
    final String id = action.id;
    final HunkChoice? hunks = action.hunks;
    // An empty location list is the flag not given.
    final List<String>? after = action.insertAfter.isEmpty ? null : action.insertAfter;
    final List<String>? before = action.insertBefore.isEmpty ? null : action.insertBefore;
    final SplitResult split = hunks == null
        ? await handle.split(
            revision: id,
            paths: action.paths,
            exactPaths: true,
            message: action.message,
            insertAfter: after,
            insertBefore: before,
          )
        : await handle.split(
            revision: id,
            message: action.message,
            insertAfter: after,
            insertBefore: before,
            tree: await _tree(handle, id, hunks, SelectTreeVerb.split),
          );
    return _withWarnings(split.mutation, split.warnings);
  }

  /// [m], the result nested in a call's, with the call's [warnings].
  static MutationResult _withWarnings(MutationResult m, List<ZanshinWarning> warnings) => MutationResult(
    newOpId: m.newOpId,
    committed: m.committed,
    newChangeIds: m.newChangeIds,
    abandonedChangeIds: m.abandonedChangeIds,
    workingCopyChangeId: m.workingCopyChangeId,
    finish: m.finish,
    warnings: warnings,
  );

  /// Runs [step] (`jj undo` or `jj redo`) [steps] times, as long as its own operation is still the head: the next one
  /// would take back anything else too, a snapshot of files edited meanwhile for instance. A warning says that it
  /// stopped early.
  static Future<MutationResult> _repeat(
    RepoHandle handle,
    int steps,
    AsyncValueGetter<MutationResult> step,
  ) async {
    MutationResult result = await step();
    final warnings = <ZanshinWarning>[...result.warnings];
    for (var done = 1; done < steps; done++) {
      if ((await handle.opLog(limit: 1)).first.id != result.newOpId) {
        warnings.add(
          ZanshinWarning(code: 'zanshin.steps_stopped', message: platformStrings().toastStepsStopped(done, steps)),
        );
        break;
      }
      result = await step();
      warnings.addAll(result.warnings);
    }
    return _withWarnings(result, warnings);
  }

  /// The rule, then `jj file untrack`, in one call.
  static Future<MutationResult> _ignore(RepoHandle handle, GraphIgnore action) async {
    final UntrackResult result = await handle.ignore(
      action.path,
      action.place,
      action.rule,
      untrack: action.untrack,
    );
    return _withWarnings(result.mutation, result.warnings);
  }

  /// `jj squash`: with [GraphSquash.hunks] the one source's selected tree, then the squash's tree arm.
  static Future<MutationResult> _squash(RepoHandle handle, GraphSquash action) async {
    final HunkChoice? hunks = action.hunks;
    final trees = <SourceTree>[
      if (hunks != null)
        if (action.from.single case final String source)
          SourceTree(source: source, tree: await _tree(handle, source, hunks, SelectTreeVerb.squash)),
    ];
    return handle.squash(
      revision: action.revision,
      from: action.from,
      into: action.into,
      paths: hunks == null ? action.paths : const <String>[],
      exactPaths: true,
      message: action.message,
      useDestinationMessage: action.useDestinationMessage,
      keepEmptied: action.keepEmptied,
      editedDescription: action.editedDescription,
      trees: trees,
    );
  }

  /// `jj new` (the CLI's default parent `@`), which jj resolves after the pre-verb snapshot.
  static Future<MutationResult> _newOnAt(RepoHandle handle) => handle.newChange(const <String>[graphWorkingCopySymbol]);

  final ProjectRepo _repo;

  @override
  // WHY: exhaustive switch over a sealed type: one case per subtype keeps the compile-time check.
  // ignore: extra_lints/avoid_long_functions, extra_lints/avoid_high_cyclomatic_complexity
  Future<MutationResult> run(GraphAction action) {
    final RepoHandle handle = _repo.handle;
    return switch (action) {
      GraphEdit(:final String id) => handle.edit(id),
      GraphDescribe(:final String id, :final String description) => handle.describe(
        changeId: id,
        description: description,
      ),
      GraphNew(
        :final List<String> parents,
        :final List<String> insertAfter,
        :final List<String> insertBefore,
        :final List<String> revsets,
      ) =>
        parents.isEmpty && insertAfter.isEmpty && insertBefore.isEmpty && revsets.isEmpty
            ? _newOnAt(handle)
            : handle.newChange(parents, insertAfter: insertAfter, insertBefore: insertBefore, revsets: revsets),
      GraphRebase(
        :final List<String> source,
        :final List<String> revisions,
        :final List<String> onto,
        :final List<String> insertAfter,
        :final List<String> insertBefore,
      ) =>
        handle.rebase(
          source: source,
          revisions: revisions,
          onto: onto,
          insertAfter: insertAfter,
          insertBefore: insertBefore,
        ),
      GraphDuplicate(:final List<String> revisions, :final List<String> onto) => handle.duplicate(
        revisions: revisions,
        onto: onto,
      ),
      GraphAbandon(:final List<String> ids) => handle.abandon(ids),
      GraphRevert(:final String id) => _revertBeforeAt(handle, id),
      GraphSquash() => _squash(handle, action),
      GraphCommit() || GraphSplit() || GraphRestore() => _runTreeVerb(handle, action),
      GraphIgnore() => _ignore(handle, action),
      GraphBookmarkCreate() ||
      GraphBookmarkDelete() ||
      GraphBookmarkMove() ||
      GraphBookmarkRename() ||
      GraphBookmarkTrack() ||
      GraphBookmarkUntrack() ||
      GraphBookmarkForget() ||
      GraphTagSet() ||
      GraphTagDelete() ||
      GraphTagTrack() ||
      GraphTagUntrack() ||
      GraphUndo() ||
      GraphRedo() ||
      GraphOpRestore() => _runRefOrOperation(handle, action),
      GraphLoggedOperation() => throw ArgumentError.value(action, 'action', 'an op-log entry is not a verb'),
      GraphAbsorb() => throw ArgumentError.value(action, 'action', 'absorb runs through absorb()'),
    };
  }

  @override
  Future<AbsorbResult> absorb(String from) => _repo.handle.absorb(from: from);

  @override
  Future<String> headOpId() async => (await _repo.handle.opLog(limit: 1)).first.id;
}

/// The commit, split and restore verbs of [RepoGraphActions.run], each with or without a hunk selection.
Future<MutationResult> _runTreeVerb(RepoHandle handle, GraphAction action) => switch (action) {
  GraphCommit(:final List<String> message, :final List<String> paths, hunks: null) => handle.commit(
    message: message,
    paths: paths,
    exactPaths: true,
  ),
  GraphCommit(:final List<String> message, :final HunkChoice hunks) => RepoGraphActions._commitTree(
    handle,
    message,
    hunks,
  ),
  GraphSplit() => RepoGraphActions._split(handle, action),
  GraphRestore(:final String? changesIn, :final List<String> paths, keep: null) => handle.restore(
    changesIn: changesIn,
    paths: paths,
    exactPaths: true,
  ),
  GraphRestore(:final String? changesIn, :final HunkChoice keep, :final List<String> right) =>
    RepoGraphActions._restoreTree(handle, changesIn, keep, right),
  // run() sends only the tree verbs here.
  _ => throw StateError('run() handles ${action.runtimeType}'),
};

/// The bookmark, tag and operation verbs of [RepoGraphActions.run].
Future<MutationResult> _runRefOrOperation(RepoHandle handle, GraphAction action) => switch (action) {
  GraphBookmarkCreate(:final List<String> names, :final String? revision) => handle.bookmarkCreate(
    names,
    revision: revision,
  ),
  GraphBookmarkDelete() => handle.bookmarkDelete(action.patterns),
  GraphBookmarkMove(:final List<String> names, :final List<String> from, :final String? to) => handle.bookmarkMove(
    names,
    from: from,
    to: to,
  ),
  GraphBookmarkRename(:final String oldName, :final String newName, :final bool overwriteExisting) =>
    handle.bookmarkRename(
      oldName,
      newName,
      overwriteExisting: overwriteExisting,
    ),
  GraphBookmarkTrack(:final String symbol) => handle.bookmarkTrack(<String>[symbol]),
  GraphBookmarkUntrack(:final String symbol) => handle.bookmarkUntrack(<String>[symbol]),
  GraphBookmarkForget(:final String pattern) => handle.bookmarkForget(<String>[pattern]),
  GraphTagSet(:final List<String> names, :final String? revision, :final bool allowMove) => handle.tagSet(
    names,
    revision: revision,
    allowMove: allowMove,
  ),
  GraphTagDelete() => handle.tagDelete(action.patterns),
  GraphTagTrack(:final String symbol) => handle.tagTrack(<String>[symbol]),
  GraphTagUntrack(:final String symbol) => handle.tagUntrack(<String>[symbol]),
  GraphUndo(:final int steps) => RepoGraphActions._repeat(handle, steps, handle.undo),
  GraphRedo(:final int steps) => RepoGraphActions._repeat(handle, steps, handle.redo),
  GraphOpRestore(:final String operation) => handle.opRestore(operation),
  // run() sends only the ref and operation verbs here.
  _ => throw StateError('run() handles ${action.runtimeType}'),
};

/// What a preview's refusal says in the app.
extension ActionRefusalWords on ActionRefusal {
  /// jj's reason in words, without the diagram it may hold; the code when jj gave no reason.
  String get words => JjMessage(context ?? code).spoken;
}

/// What a drag and the bookmark moves of the ref popovers preview. A failed call throws [ZanshinFfiException].
abstract interface class GraphDrops {
  /// The commit ID of the one commit that [revision], as the user typed it, names. Null when it names none or more
  /// than one, or when jj cannot read it. Takes jj's snapshot first.
  Future<String?> commitOf(String revision);

  /// `RepoHandle.dropActions`: which verbs [source] can run at each of [locations]; writes no operation.
  Future<DropActions> dropActions(DropSource source, List<DropLocation> locations);

  /// Whether `jj bookmark move [bookmark] --to [to]` leaves changes behind that a push then takes off the bookmark on a
  /// remote too. A push moves only the remote bookmarks that [bookmark] tracks.
  Future<bool> pushLeavesBehind(String bookmark, {required String to});
}

/// [GraphDrops] over an open [ProjectRepo]'s handle.
class RepoGraphDrops implements GraphDrops {
  /// The drop previews of [_repo].
  RepoGraphDrops(this._repo);

  final ProjectRepo _repo;

  @override
  Future<String?> commitOf(String revision) async {
    final RepoHandle handle = _repo.handle;
    // Reading the log takes jj's snapshot first, so `@` is the commit that the move will find.
    final String operation = (await handle.opLog(limit: 1)).first.id;
    // The short change IDs on the cards are unique among these revisions only.
    final String shortPrefixes = (await handle.logDefaults()).shortPrefixes;
    try {
      final List<FoundChange> found = (await handle.findChanges(
        operation,
        revision,
        limit: 2,
        shortPrefixes: shortPrefixes,
      )).entries;
      return found.length == 1 ? found.single.commitId : null;
    } on ZanshinFfiException catch (error) {
      if (error.revsetError == null) {
        rethrow;
      }
      return null;
    }
  }

  @override
  Future<DropActions> dropActions(DropSource source, List<DropLocation> locations) =>
      _repo.handle.dropActions(source, locations);

  @override
  Future<bool> pushLeavesBehind(String bookmark, {required String to}) async {
    final RepoHandle handle = _repo.handle;
    final String name = exactNamePattern(bookmark);
    final String operation = (await handle.opLog(limit: 1)).first.id;
    // Changes, not commits: a change rewritten since the last push has an older commit on the remote.
    Future<Set<String>> outside(String tip) async {
      // The limit only keeps the answer small: both lists start with the newest change.
      final FoundChanges found = await handle.findChanges(operation, '$to..$tip', limit: 10000, shortPrefixes: '');
      return <String>{for (final FoundChange change in found.entries) change.changeId};
    }

    final Set<String> left = await outside('bookmarks($name)'); // l10n-ignore: jj's revset
    // `tracked_remote_bookmarks()` leaves out `git`, jj's mirror of the local Git repository.
    final Set<String> pushed = await outside('tracked_remote_bookmarks($name)'); // l10n-ignore: jj's revset
    return left.any(pushed.contains);
  }
}
