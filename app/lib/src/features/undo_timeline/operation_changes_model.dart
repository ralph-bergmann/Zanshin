// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart'
    show DiffLayoutSetting, DiffWhitespaceSetting, FileMask, GeneralSettings, SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_message_text.dart';
import '../../l10n/strings.dart';
import '../graph/file_mask_matcher.dart';
import '../graph/file_masks_anchor.dart';
import '../graph/file_masks_hint.dart';
import '../graph/graph_actions.dart' show jjOpShowCommand, shortOperationId;
import '../graph/graph_change_id.dart';
import '../graph/graph_layout.dart' show jjRefSymbol, jjRemoteRefSymbol;
import '../graph/inspector_check_reveal.dart';
import '../graph/inspector_diff_view.dart';
import '../graph/inspector_file_row.dart';
import '../projects/project_repos.dart';
import '../projects/projects_environment.dart';

part 'operation_changes_model.factory.dart';

final _log = Logger('zanshin.operation_changes');

/// Builds the view of one operation: [OperationChangesModelFactory.create] in the app, a stand-in in tests and the
/// catalogue.
typedef OperationChangesOf = OperationChangesModel Function({required String operation});

/// Builds the operation view over its model: [OperationChangesViewFactory.create] in the app, a stand-in in tests and
/// the catalogue.
typedef OperationChangesViewOf = OperationChangesView Function({
  required OperationChangesModel model,
  required Operation operation,
  required VoidCallback onBack,
  Key? key,
});

/// The operation view's state (Story 10.29): one `opShow` of [operation] at creation, then one `show` of every commit
/// it references for the summaries ("change id commit id first line", the commit id alone after a refusal). The first
/// changed commit starts selected; a selection reads its files (a summary diff) and the first file's diff, both as
/// `jj op show --patch` diffs it (`show_change_diff`): an abandoned commit against its parents, a created one as an
/// interdiff from no predecessor, a rewritten one from its first predecessor — the inter-diffs with their description
/// block ([Diff.description] of [files]). Refusals are kept per read. The layout is `general.diffLayout` in
/// [settings], written and followed; `general.diffWordMarks` ([wordMarks], Story 5.14) is followed and only changes
/// how the loaded diffs are drawn. Story 10.33: `general.diffWhitespace` ([whitespace]) is written and followed — while
/// it ignores whitespace the focused file is also read at `-b` / `-w` ([focusedIgnoring]); the summary stays exact — and
/// the diff options menu writes `diff.color-words.context` ([contextLines]) through the source.
/// `general.fileMasks` ([fileMasks]) is followed — the list shows [shownFiles] (every file while [showMasked], per
/// selected commit), the first shown file starts focused, and the focus moves off a file that gets hidden.
class OperationChangesModel extends ChangeNotifier {
  /// The view of [operation] (an id), reading through [_source].
  @assistedInject
  OperationChangesModel(this._source, {@assisted required this.operation, required this.settings})
    : _layout = settings.value.general.diffLayout,
      _wordMarks = settings.value.general.diffWordMarks,
      _scrollTogether = settings.value.general.diffScrollTogether,
      _whitespace = settings.value.general.diffWhitespace,
      _masks = FileMaskMatcher(settings.value.general.fileMasks) {
    settings.addListener(_settingsChanged);
    _source.configWrites.addListener(_configChanged);
    unawaited(_load());
    unawaited(_readContext());
  }

  /// A working copy's commit as a ref target: absent when null.
  static OpRefTarget commitTarget(String? id) =>
      OpRefTarget(adds: <String>[?id], removes: const <String>[], conflicted: false);

  final OperationChangesSource _source;

  /// The operation's id.
  final String operation;

  /// The app settings: the diff layout and the word-mark switch.
  final SettingsStore settings;

  /// The diff's options menu.
  final diffOptions = ZsMenuController();

  /// The file masks popover.
  final masks = MenuController();

  DiffLayoutSetting _layout;
  bool _wordMarks;
  bool _scrollTogether;
  DiffWhitespaceSetting _whitespace;
  FileMaskMatcher _masks;
  var _showMasked = false;
  DiffContext _context = (lines: 3, fromRepo: false);
  var _contextSerial = 0;
  FileDiff? _focusedIgnoring;
  OpShow? _show;
  ZanshinFfiException? _error;
  var _closed = false;
  var _summaries = const <String, ShowEntry>{};
  var _names = const <String, FoundChange>{};
  int? _selected;
  Diff? _files;
  ZanshinFfiException? _filesError;
  String? _focused;
  FileDiff? _focusedDiff;
  ZanshinFfiException? _focusError;
  var _serial = 0;
  var _focusSerial = 0;
  var _disposed = false;

  /// What `opShow` returned; null while it loads and after a refusal.
  OpShow? get show => _show;

  /// `opShow`'s refusal.
  ZanshinFfiException? get error => _error;

  /// Whether the project closed before `opShow` answered.
  bool get closed => _closed;

  /// The changed commits; empty without a commit section.
  List<OpChangedCommit> get changes => _show?.diff?.commits?.changes ?? const <OpChangedCommit>[];

  /// The selected entry of [changes].
  int? get selected => _selected;

  /// The selection's summary diff (its files); null while it loads and after a refusal.
  Diff? get files => _files;

  /// The summary diff's refusal.
  ZanshinFfiException? get filesError => _filesError;

  /// The compiled `general.fileMasks`.
  FileMaskMatcher get fileMasks => _masks;

  /// The selection's files a ticked mask hides, in jj's order.
  List<String> get maskedPaths => <String>[
    for (final FileDiff file in _files?.files ?? const <FileDiff>[])
      if (_masks.hides(file.path)) file.path,
  ];

  /// The files the list shows: every file while [showMasked], else the unmasked ones; jj's order.
  List<FileDiff> get shownFiles => <FileDiff>[
    for (final FileDiff file in _files?.files ?? const <FileDiff>[])
      if (_shown(file.path)) file,
  ];

  /// Whether the hidden files are listed anyway (dimmed) for the selected commit.
  bool get showMasked => _showMasked;

  /// The path whose diff shows.
  String? get focusedPath => _focused;

  /// The focused file's diff; null while it loads, after a refusal, and when the reply lists no such file.
  FileDiff? get focusedDiff => _focusedDiff;

  /// The focused diff's refusal.
  ZanshinFfiException? get focusError => _focusError;

  /// Whether the diffs fill the words that changed inside a line (Settings › Changed words, Story 5.14).
  bool get wordMarks => _wordMarks;

  /// Unified or side by side.
  DiffLayoutSetting get layout => _layout;

  /// Whether one horizontal scroll moves both sides of a side-by-side diff: `general.diffScrollTogether` in [settings].
  bool get scrollTogether => _scrollTogether;

  /// How the focused diff treats whitespace: `general.diffWhitespace` in [settings] (Story 10.33).
  DiffWhitespaceSetting get whitespace => _whitespace;

  /// [focusedDiff]'s file as the read at [whitespace] lists it ([ignoringOf]); null while whitespace shows.
  FileDiff? get focusedIgnoring => _focusedIgnoring;

  /// `diff.color-words.context` as `jj diff` in the workspace reads it; null when jj cannot read it.
  int? get contextLines => _context.lines;

  /// Whether the repo or the workspace config sets [contextLines], which then wins over a user-level pick.
  bool get contextFromRepo => _context.fromRepo;

  /// [path] (a repo path) as the absolute path the diff header copies; null without a workspace root (Story 10.39).
  String? absolutePath(String path) => switch (_source.root) {
    final String root => '$root/$path',
    null => null,
  };

  /// Whether a ticked mask hides [path].
  bool isMasked(String path) => _masks.hides(path);

  /// The hint row's Show / Hide; hiding them again moves the focus off a hidden file.
  void toggleShowMasked() {
    _showMasked = !_showMasked;
    _focusShown();
    _notify();
  }

  /// Writes the whitespace mode (a failed write is swallowed; the store keeps the value); the diff reloads once the
  /// store has it.
  void setWhitespace(DiffWhitespaceSetting whitespace) {
    if (whitespace == _whitespace) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffWhitespace: whitespace)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// Writes `diff.color-words.context` at user scope; the config write reloads the diff. A refused write is logged
  /// and the value kept.
  Future<void> setContextLines(int lines) async {
    try {
      await _source.setDiffContext(lines);
    } on ZanshinFfiException catch (error) {
      _log.warning('writing diff.color-words.context refused: ${error.code}');
    }
  }

  /// Writes the layout preference (a failed write is swallowed; the store keeps the value).
  void setLayout(DiffLayoutSetting layout) {
    if (layout == _layout) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffLayout: layout)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// Writes whether the sides scroll together (a failed write is swallowed; the store keeps the value).
  void setScrollTogether(bool together) {
    if (together == _scrollTogether) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffScrollTogether: together)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// The line of [commitId] as jj's `commit_summary` starts it: the change id and commit id (8 each) and the
  /// description's first line or `(no description set)`; the commit id alone when the `show` read gave none. [lead] goes
  /// before it.
  OperationChangeLine lineOf(String commitId, {required bool added, String lead = ''}) {
    final Change? change = _summaries[commitId]?.change;
    if (change == null) {
      return (added: added, lead: lead, changeId: null, commitId: null, text: commitId);
    }
    final String line = change.description.split('\n').first;
    final description = line.isEmpty ? '(no description set)' : line; // l10n-ignore: jj's own words
    final FoundChange? named = _names[commitId];
    return (
      added: added,
      lead: lead,
      changeId: named?.shownId ?? change.shownId,
      commitId: named?.shownCommitId ?? ZsCommitId(change.commitId),
      text: ' $description', // l10n-ignore: jj's text
    );
  }

  /// [change]'s lines: its new commit `+`, then its predecessors (or the abandoned commit) `−`.
  List<OperationChangeLine> linesOf(OpChangedCommit change) => <OperationChangeLine>[
    for (final String id in change.addedCommitIds) lineOf(id, added: true),
    for (final String id in change.removedCommitIds) lineOf(id, added: false),
  ];

  /// [target]'s lines as `jj op show` writes a ref target (`write_ref_target_summary`): `(absent)`, a conflict's
  /// `(added)` / `(removed)` commits, or its commit; [prefix] (`tracked` / `untracked`) before each.
  List<OperationChangeLine> targetLines(OpRefTarget target, {required bool added, String? prefix}) {
    final lead = prefix == null ? '' : '$prefix ';
    if (target.isAbsent) {
      return <OperationChangeLine>[
        (added: added, lead: lead, changeId: null, commitId: null, text: '(absent)'), // l10n-ignore: jj's own words
      ];
    }
    if (target.conflicted) {
      return <OperationChangeLine>[
        for (final String id in target.adds) lineOf(id, added: added, lead: '$lead(added) '), // l10n-ignore: jj's
        for (final String id in target.removes) lineOf(id, added: added, lead: '$lead(removed) '), // l10n-ignore: jj's
      ];
    }
    return <OperationChangeLine>[lineOf(target.adds.first, added: added, lead: lead)];
  }

  /// The unchanged lines a gap row of [path] opens (Story 10.43): the selected change's lines in the revision form
  /// [_diffOf] chose for its diff, at the current whitespace mode. A refusal is logged like the diff's and rethrown: the
  /// gap stays closed.
  Future<List<HunkLine>> diffLines(String path, int start, int end) async {
    final int? selected = _selected;
    if (_disposed || selected == null) {
      return const <HunkLine>[];
    }
    final OpChangedCommit change = changes[selected];
    final DiffWhitespace whitespace = diffWhitespaceOf(_whitespace);
    final String? predecessor = change.removedCommitIds.firstOrNull;
    try {
      return await (change.abandoned
          ? _source.diffLines(path: path, start: start, end: end, revision: change.commitId, whitespace: whitespace)
          : _source.diffLines(
              path: path,
              start: start,
              end: end,
              revision: predecessor == null ? change.commitId : null,
              from: predecessor,
              to: predecessor == null ? null : change.commitId,
              interdiff: true,
              whitespace: whitespace,
            ));
    } on ZanshinFfiException catch (error) {
      _log.warning('file diff lines refused: ${error.code}');
      rethrow;
    }
  }

  /// Selects [changes]' entry [index]: reads its files and focuses the first.
  void select(int index) {
    if (_disposed || (index == _selected && _filesError == null)) {
      return;
    }
    _read(index);
  }

  /// Shows [path]'s diff (one read); on the focused path after a refusal it reads again.
  void focus(String path) {
    final int? selected = _selected;
    if (_disposed || selected == null || (path == _focused && _focusError == null)) {
      return;
    }
    _focused = path;
    _focusedDiff = null;
    _focusedIgnoring = null;
    _focusError = null;
    final int serial = _serial;
    final int focusSerial = ++_focusSerial;
    final OpChangedCommit change = changes[selected];
    final DiffWhitespace mode = diffWhitespaceOf(_whitespace);
    unawaited(_readFocused(change, path, mode, serial: serial, focusSerial: focusSerial));
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    // A read still in flight drops its reply and starts no further read.
    _serial++;
    settings.removeListener(_settingsChanged);
    _source.configWrites.removeListener(_configChanged);
    diffOptions.dispose();
    super.dispose();
  }

  /// Reads [path]'s diff in [change] for [focus]; the reply is dropped once another read ([serial]) or focus
  /// ([focusSerial]) came since, or another path is focused.
  Future<void> _readFocused(
    OpChangedCommit change,
    String path,
    DiffWhitespace mode, {
    required int serial,
    required int focusSerial,
  }) async {
    bool current() => serial == _serial && focusSerial == _focusSerial && path == _focused;
    try {
      // Exact, and while whitespace is ignored at the mode too, in parallel.
      final List<Diff> diffs = await Future.wait<Diff>(<Future<Diff>>[
        _diffOf(change, paths: <String>[path]),
        if (mode != DiffWhitespace.exact) _diffOf(change, paths: <String>[path], whitespace: mode),
      ]);
      FileDiff? fileOf(Diff diff) => diff.files.where((file) => file.path == path).firstOrNull;
      if (current()) {
        _focusedDiff = fileOf(diffs.first);
        _focusedIgnoring = diffs.length > 1 ? ignoringOf(path, fileOf(diffs.last)) : null;
        _notify();
      }
    } on ZanshinFfiException catch (error) {
      _log.warning('file diff refused: ${error.code}');
      if (current()) {
        _focusError = error;
        _notify();
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: no diff to show.
    }
  }

  bool _shown(String path) => _showMasked || !_masks.hides(path);

  /// The shown file nearest [path] in jj's order: the next one, else the previous one; the first one for a path the
  /// selection does not list; null when none shows.
  String? _shownNear(String? path) {
    final paths = <String>[for (final FileDiff file in _files?.files ?? const <FileDiff>[]) file.path];
    final int at = path == null ? -1 : paths.indexOf(path);
    for (int i = at + 1; i < paths.length; i++) {
      if (_shown(paths[i])) {
        return paths[i];
      }
    }
    for (int i = at - 1; i >= 0; i--) {
      if (_shown(paths[i])) {
        return paths[i];
      }
    }
    return null;
  }

  /// Moves the focus off a file that got hidden; files shown again after all were hidden focus the first one.
  void _focusShown() {
    final String? focused = _focused;
    if (focused == null) {
      if (_shownNear(null) case final String first) {
        focus(first);
      }
      return;
    }
    if (_shown(focused)) {
      return;
    }
    if (_shownNear(focused) case final String next) {
      focus(next);
      return;
    }
    _focused = null;
    _focusedDiff = null;
    _focusedIgnoring = null;
    _focusError = null;
    _focusSerial++;
  }

  Future<void> _readContext() async {
    final int serial = ++_contextSerial;
    DiffContext context;
    try {
      context = await _source.diffContext();
    } on ZanshinFfiException catch (error) {
      _log.warning('reading diff.color-words.context refused: ${error.code}');
      context = (lines: null, fromRepo: false);
    }
    if (serial == _contextSerial && context != _context) {
      _context = context;
      _notify();
    }
  }

  void _settingsChanged() {
    final GeneralSettings general = settings.value.general;
    final DiffLayoutSetting layout = general.diffLayout;
    if (layout != _layout) {
      _layout = layout;
      _notify();
    }
    final bool wordMarks = general.diffWordMarks;
    if (wordMarks != _wordMarks) {
      _wordMarks = wordMarks;
      _notify();
    }
    final bool scrollTogether = general.diffScrollTogether;
    if (scrollTogether != _scrollTogether) {
      _scrollTogether = scrollTogether;
      _notify();
    }
    final DiffWhitespaceSetting whitespace = general.diffWhitespace;
    if (whitespace != _whitespace) {
      _whitespace = whitespace;
      _refocus();
    }
    final List<FileMask> masks = general.fileMasks;
    if (!listEquals(masks, _masks.masks)) {
      _masks = FileMaskMatcher(masks);
      _focusShown();
      _notify();
    }
  }

  // A jj config write may change `diff.color-words.*`.
  void _configChanged() {
    _rereadSelection();
    unawaited(_readContext());
  }

  /// Reads the focused file's diff again (the whitespace mode changed); the summary stays exact.
  void _refocus() {
    if (_focused case final String path when !_disposed) {
      _focused = null;
      focus(path);
    }
  }

  void _rereadSelection() {
    // The summary read carries lines too: the inter-diffs' description block.
    if (_selected case final int index when !_disposed) {
      _read(index, keep: _focused);
    }
  }

  Future<void> _load() async {
    try {
      _show = await _source.opShow(shortOperationId(operation));
    } on ZanshinFfiException catch (error) {
      _log.warning('op show refused: ${error.code}');
      _error = error;
      _notify();
      return;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      _closed = true;
      _notify();
      return;
    }
    if (_disposed) {
      return;
    }
    if (changes.isNotEmpty) {
      select(0);
    }
    _notify();
    await _readSummaries();
  }

  /// One `show` of every commit the diff names, by full commit id (hidden ones resolve).
  Future<void> _readSummaries() async {
    final OpDiff? diff = _show?.diff;
    if (diff == null) {
      return;
    }
    final ids = <String>{
      for (final OpChangedCommit change in changes) ...<String>[...change.addedCommitIds, ...change.removedCommitIds],
      for (final OpWorkingCopyChange wc in diff.workingCopies) ...<String>[?wc.from, ?wc.to],
      for (final OpRefChange(:OpRefTarget from, :OpRefTarget to) in <OpRefChange>[
        ...diff.localBookmarks,
        ...diff.localTags,
      ]) ...<String>[...from.adds, ...from.removes, ...to.adds, ...to.removes],
      for (final OpRemoteRefChange(:OpRefTarget from, :OpRefTarget to) in <OpRemoteRefChange>[
        ...diff.remoteBookmarks,
        ...diff.remoteTags,
      ]) ...<String>[...from.adds, ...from.removes, ...to.adds, ...to.removes],
    };
    if (ids.isEmpty) {
      return;
    }
    final Future<Map<String, FoundChange>> names = _readNames(ids);
    try {
      final List<ShowEntry> entries = await _source.show(ids.join(' | '));
      _names = await names;
      _summaries = <String, ShowEntry>{for (final ShowEntry entry in entries) entry.change.commitId: entry};
      _notify();
    } on ZanshinFfiException catch (error) {
      _log.warning('show of the changed commits refused: ${error.code}');
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: the rows keep their commit ids.
    }
  }

  /// The ids of [commitIds] by commit id, as `jj op show` prints them: `show` reads the head, where a later operation
  /// may have moved `/n`, and gives no unique prefix of a commit id. Empty after a refusal.
  Future<Map<String, FoundChange>> _readNames(Set<String> commitIds) async {
    try {
      final List<FoundChange> found = await _source.names(operation, commitIds);
      return <String, FoundChange>{for (final FoundChange each in found) each.commitId: each};
    } on ZanshinFfiException catch (error) {
      _log.warning('the ids at the operation refused: ${error.code}');
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: the rows keep what they have.
    }
    return const <String, FoundChange>{};
  }

  /// `jj op show --patch`'s diff of [change] (`show_change_diff`, cli/src/commands/operation/diff.rs:845 @ v0.46.0):
  /// an abandoned commit as `show_patch` (with copy records), a rewritten or created one as `show_inter_diff` from
  /// its first predecessor or from none (no copy records, with the description block).
  Future<Diff> _diffOf(
    OpChangedCommit change, {
    bool summary = false,
    List<String> paths = const <String>[],
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) {
    if (change.abandoned) {
      return _source.diff(revision: change.commitId, summary: summary, paths: paths, whitespace: whitespace);
    }
    final String? predecessor = change.removedCommitIds.firstOrNull;
    return predecessor == null
        ? _source.diff(
            revision: change.commitId,
            interdiff: true,
            summary: summary,
            paths: paths,
            whitespace: whitespace,
          )
        : _source.diff(
            from: predecessor,
            to: change.commitId,
            interdiff: true,
            summary: summary,
            paths: paths,
            whitespace: whitespace,
          );
  }

  /// Reads entry [index]'s files and focuses [keep] while they list and show it, else the first shown file.
  void _read(int index, {String? keep}) {
    if (index != _selected) {
      _showMasked = false;
    }
    _selected = index;
    _files = null;
    _filesError = null;
    _focused = null;
    _focusedDiff = null;
    _focusedIgnoring = null;
    _focusError = null;
    final int serial = ++_serial;
    final OpChangedCommit change = changes[index];
    unawaited(() async {
      try {
        final Diff files = await _diffOf(change, summary: true);
        if (serial != _serial) {
          return;
        }
        _files = files;
        final String? first = keep != null && files.files.any((file) => file.path == keep) && _shown(keep)
            ? keep
            : _shownNear(keep);
        if (first != null) {
          focus(first);
        }
      } on ZanshinFfiException catch (error) {
        _log.warning('diff of a changed commit refused: ${error.code}');
        if (serial == _serial) {
          _filesError = error;
        }
        // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
      } on RepoHandleClosedError {
        // The project closed: no files to show.
      }
      _notify();
    }());
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

/// What the operation view reads (Story 10.29). A failed call throws [ZanshinFfiException].
abstract interface class OperationChangesSource {
  /// Fires after every jj config write, which may change how [diff] reads (`diff.color-words.*`).
  Listenable get configWrites;

  /// The workspace root the diff header's path copy starts from (Story 10.39); null: the path is plain text.
  String? get root;

  /// `jj op show <operation>` as data, `--show-changes-in` the effective `revsets.op-diff-changes-in`.
  Future<OpShow> opShow(String operation);

  /// `jj show <revset>`'s entries.
  Future<List<ShowEntry>> show(String revset);

  /// The commits [commitIds] (full ids) with their change ids as they are at [operation] (a full id); one that operation
  /// does not know is left out.
  Future<List<FoundChange>> names(String operation, Set<String> commitIds);

  /// `jj diff -r <revision>`, or `--from` / `--to` read as `jj interdiff` when [interdiff]; [revision] with
  /// [interdiff] is a created commit's inter-diff (no predecessors).
  Future<Diff> diff({
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    bool summary = false,
    List<String> paths = const <String>[],
    DiffWhitespace whitespace = DiffWhitespace.exact,
  });

  /// The unchanged lines of [path] in the [diff] of the same revision form at [whitespace] whose left number − 1 lies in
  /// [start] to [end] (0-based, half-open), as that diff prints them as context (Story 10.43): what a gap row opens.
  Future<List<HunkLine>> diffLines({
    required String path,
    required int start,
    required int end,
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  });

  /// `diff.color-words.context` as `jj diff` in the workspace reads it ([readWorkspaceDiffContext]).
  Future<DiffContext> diffContext();

  /// `jj config set --user diff.color-words.context [lines]` ([writeDiffContext]); fires [configWrites].
  Future<void> setDiffContext(int lines);
}

/// [OperationChangesSource] over an open [ProjectRepo] at [root], the config through [_environment].
class RepoOperationChangesSource implements OperationChangesSource {
  /// The reads of [_repo]; its config writes are [_environment]'s.
  RepoOperationChangesSource(this._repo, {required this._environment, required this.root});

  final ProjectRepo _repo;
  final ProjectsEnvironment _environment;

  @override
  final String root;

  @override
  Listenable get configWrites => _environment.configWrites;

  @override
  Future<DiffContext> diffContext() => readWorkspaceDiffContext(_environment, root);

  @override
  Future<void> setDiffContext(int lines) => writeDiffContext(_environment, lines);

  @override
  Future<OpShow> opShow(String operation) => _repo.handle.opShow(operation: operation);

  @override
  Future<List<ShowEntry>> show(String revset) => _repo.handle.show(revset: revset);

  @override
  Future<List<FoundChange>> names(String operation, Set<String> commitIds) async {
    final RepoHandle handle = _repo.handle;
    final LogDefaults defaults = await handle.logDefaults();
    final FoundChanges found = await handle.findChanges(
      operation,
      commitIds.map((id) => 'commit_id($id)').join(' | '),
      limit: commitIds.length,
      shortPrefixes: defaults.shortPrefixes,
    );
    return found.entries;
  }

  @override
  Future<Diff> diff({
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    bool summary = false,
    List<String> paths = const <String>[],
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) => _repo.handle.diff(
    revision: revision,
    from: from,
    to: to,
    interdiff: interdiff,
    summary: summary,
    paths: paths,
    whitespace: whitespace,
  );

  @override
  Future<List<HunkLine>> diffLines({
    required String path,
    required int start,
    required int end,
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) => _repo.handle.diffLines(
    path: path,
    start: start,
    end: end,
    revision: revision,
    from: from,
    to: to,
    interdiff: interdiff,
    whitespace: whitespace,
  );
}

/// One line of a changed commit or ref: jj's `+` / `−` marker, jj's words before the commit, its change id and commit id
/// (both null without a commit, or when its summary is unknown) and the text after them.
typedef OperationChangeLine = ({bool added, String lead, ZsChangeId? changeId, ZsCommitId? commitId, String text});

/// The elided counts' line as `jj op show` writes it (`write_elided_commit_counts`), or null when none was elided.
String? elidedLine(OpCommitsDiff commits) {
  String? count(RefDistance d) => switch ((d.lower, d.upper)) {
    (0, 0) => null,
    (0, _) => 'some', // l10n-ignore: jj's own words
    (final int lower, final int upper) when upper == lower => '$lower',
    (final int lower, _) => '$lower+',
  };
  final parts = <String>[
    if (count(commits.elidedNewlyVisible) case final String c) '$c newly added', // l10n-ignore: jj's own words
    if (count(commits.elidedNewlyHidden) case final String c) '$c newly removed', // l10n-ignore: jj's own words
  ];
  return parts.isEmpty ? null : '(Elided ${parts.join(' and ')} revisions)'; // l10n-ignore: jj's own words
}

/// The Undo Timeline's operation view (Story 10.29): in the pinned panel instead of the list, a header (Back, the
/// operation's first line, `jj op show <id>` in mono) over what `jj op show` lists — the changed commits (`+` new, `−`
/// predecessors or abandoned) with the elided count, the changed working copies, local bookmarks and tags, remote
/// bookmarks and tags, under jj's own headings. The selected commit (click, ↩) shows its files and the focused file's
/// diff in 10.24's components, without Viewed. Esc or Back runs [onBack].
class OperationChangesView extends StatelessWidget {
  /// The view of [model]'s operation, [operation] its row.
  @assistedInject
  const OperationChangesView({
    @assisted required this.model,
    @assisted required this.operation,
    @assisted required this.onBack,
    @assisted super.key,
  });

  /// The view's state.
  final OperationChangesModel model;

  /// The operation, as the list read it.
  final Operation operation;

  /// Returns to the list.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (node, event) => _escapeTo(onBack, event),
    child: ListenableBuilder(
      listenable: model,
      builder: (context, _) => _OperationChangesList(model: model, operation: operation, onBack: onBack),
    ),
  );
}

/// Esc runs [onBack].
KeyEventResult _escapeTo(VoidCallback onBack, KeyEvent event) {
  if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
    onBack();
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

String _tracking(bool tracked) => tracked ? 'tracked' : 'untracked'; // l10n-ignore: jj's own words

/// The rows under the header for [show]: jj's warnings, then the merge note, the sections of what changed, or the note
/// that nothing did.
List<Widget> _showBody(AppLocalizations strings, ZsColors colors, OperationChangesModel model, OpShow show) {
  final warnings = <Widget>[
    for (final ZanshinWarning warning in show.warnings) _Text(warning.message, color: colors.warn),
  ];
  final OpDiff? diff = show.diff;
  if (diff == null) {
    return <Widget>[...warnings, _Text(strings.operationChangesMerge)];
  }
  final List<Widget> sections = _diffSections(model, diff);
  return <Widget>[
    ...warnings,
    if (sections.isEmpty && warnings.isEmpty) _Text(strings.operationChangesNone),
    ...sections,
  ];
}

/// The sections of [diff] under jj's own headings: the changed commits, working copies, local bookmarks and tags,
/// remote bookmarks and tags; a section without entries is left out.
List<Widget> _diffSections(OperationChangesModel model, OpDiff diff) {
  final OpCommitsDiff? commits = diff.commits;
  final String? elided = commits == null ? null : elidedLine(commits);
  final List<OpChangedCommit> changes = model.changes;
  return <Widget>[
    if (changes.isNotEmpty || elided != null) _CommitsSection(model: model, count: changes.length, elided: elided),
    for (final OpWorkingCopyChange wc in diff.workingCopies)
      _RefSection(
        heading: 'Changed working copy ${jjRefSymbol(wc.workspace)}@:', // l10n-ignore: jj's own words
        lines: <OperationChangeLine>[
          ...model.targetLines(OperationChangesModel.commitTarget(wc.to), added: true),
          ...model.targetLines(OperationChangesModel.commitTarget(wc.from), added: false),
        ],
      ),
    if (diff.localBookmarks.isNotEmpty)
      _Refs(
        model: model,
        heading: 'Changed local bookmarks:', // l10n-ignore: jj's own words
        refs: diff.localBookmarks,
      ),
    if (diff.localTags.isNotEmpty)
      _Refs(
        model: model,
        heading: 'Changed local tags:', // l10n-ignore: jj's own words
        refs: diff.localTags,
      ),
    if (diff.remoteBookmarks.isNotEmpty)
      _RemoteRefs(
        model: model,
        heading: 'Changed remote bookmarks:', // l10n-ignore: jj's own words
        refs: diff.remoteBookmarks,
      ),
    if (diff.remoteTags.isNotEmpty)
      _RemoteRefs(
        model: model,
        heading: 'Changed remote tags:', // l10n-ignore: jj's own words
        refs: diff.remoteTags,
      ),
  ];
}

/// The header over what `jj op show` lists, in one list.
class _OperationChangesList extends StatelessWidget {
  const _OperationChangesList({required this.model, required this.operation, required this.onBack});

  /// The list's padding (the Undo Timeline's).
  static const _padding = EdgeInsets.fromLTRB(6, 0, 6, 10);

  final OperationChangesModel model;
  final Operation operation;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final List<Widget> body;
    final OpShow? show = model.show;
    if (model.error case final ZanshinFfiException error?) {
      body = <Widget>[_Text(error.context ?? error.code, key: const ValueKey<String>('operation-changes-error'))];
    } else if (model.closed) {
      body = <Widget>[
        _Text(context.l10n.operationChangesClosed, key: const ValueKey<String>('operation-changes-closed')),
      ];
    } else if (show == null) {
      body = const <Widget>[];
    } else {
      body = _showBody(context.l10n, ZsColors.of(context), model, show);
    }
    return ListView(
      primary: true,
      padding: _padding,
      children: <Widget>[
        _Header(operation: operation, onBack: onBack),
        ...body,
      ],
    );
  }
}

/// The changed commits' section: each commit's rows, the selected one with its files, then jj's elided counts.
class _CommitsSection extends StatelessWidget {
  const _CommitsSection({required this.model, required this.count, required this.elided});

  final OperationChangesModel model;

  /// How many changed commits there are.
  final int count;

  /// The elided counts' line, or null when none was elided.
  final String? elided;

  @override
  Widget build(BuildContext context) {
    final String? elided = this.elided;
    return _Section(
      heading: 'Changed commits:', // l10n-ignore: jj's own words
      children: <Widget>[
        for (var i = 0; i < count; i++) ...<Widget>[
          _CommitRow(model: model, index: i),
          if (model.selected == i) _Files(model: model),
        ],
        if (elided != null) _Text(elided),
      ],
    );
  }
}

/// A section of local refs: jj's [heading] over each ref's name and its `+` / `−` lines.
class _Refs extends StatelessWidget {
  const _Refs({required this.model, required this.heading, required this.refs});

  final OperationChangesModel model;
  final String heading;
  final List<OpRefChange> refs;

  @override
  Widget build(BuildContext context) => _Section(
    heading: heading,
    children: <Widget>[
      for (final OpRefChange ref in refs)
        _RefSection(
          heading: '${jjRefSymbol(ref.name)}:', // l10n-ignore: a ref name
          lines: <OperationChangeLine>[
            ...model.targetLines(ref.to, added: true),
            ...model.targetLines(ref.from, added: false),
          ],
        ),
    ],
  );
}

/// A section of remote refs: jj's [heading] over each `name@remote` and its `+` / `−` lines with the tracking state.
class _RemoteRefs extends StatelessWidget {
  const _RemoteRefs({required this.model, required this.heading, required this.refs});

  final OperationChangesModel model;
  final String heading;
  final List<OpRemoteRefChange> refs;

  @override
  Widget build(BuildContext context) => _Section(
    heading: heading,
    children: <Widget>[
      for (final OpRemoteRefChange ref in refs)
        _RefSection(
          heading: '${jjRemoteRefSymbol(ref.name, ref.remote)}:', // l10n-ignore: a ref symbol
          lines: <OperationChangeLine>[
            ...model.targetLines(ref.to, added: true, prefix: _tracking(ref.toTracked)),
            ...model.targetLines(ref.from, added: false, prefix: _tracking(ref.fromTracked)),
          ],
        ),
    ],
  );
}

/// Back, the operation's first line and `jj op show <id>` in mono.
class _Header extends StatelessWidget {
  const _Header({required this.operation, required this.onBack});

  final Operation operation;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String line = operation.rootOp
        ? 'root()' // l10n-ignore: jj's text
        : operation.description.split('\n').first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: <Widget>[
          ZsButton(
            label: context.l10n.operationChangesBack,
            icon: ZI.chevronLeft,
            identifier: 'operation-changes-back',
            onPressed: onBack,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              line,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ZsType.secondary.copyWith(color: colors.text),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              jjOpShowCommand(shortOperationId(operation.id)),
              style: ZsType.id.copyWith(color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// A section: jj's heading over its rows.
class _Section extends StatelessWidget {
  const _Section({required this.heading, required this.children});

  final String heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            heading,
            style: ZsType.secondary.copyWith(
              fontWeight: FontWeight.w600,
              fontVariations: const <FontVariation>[FontVariation.weight(600)],
              color: ZsColors.of(context).text,
            ),
          ),
        ),
        ...children,
      ],
    ),
  );
}

/// A ref's or working copy's name over its `+` / `−` lines.
class _RefSection extends StatelessWidget {
  const _RefSection({required this.heading, required this.lines});

  final String heading;
  final List<OperationChangeLine> lines;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(heading, style: ZsType.id.copyWith(color: ZsColors.of(context).text)),
        for (final OperationChangeLine line in lines) _Line(line),
      ],
    ),
  );
}

/// One `+` / `−` line in mono, the marker in the add / remove ink.
class _Line extends StatelessWidget {
  const _Line(this.line);

  final OperationChangeLine line;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle style = ZsType.id.copyWith(color: colors.textMuted);
    return Text.rich(
      TextSpan(
        style: style,
        children: <InlineSpan>[
          TextSpan(
            text: line.added ? '+ ' : '− ', // l10n-ignore: jj's markers
            style: TextStyle(color: line.added ? colors.add : colors.rem),
          ),
          TextSpan(text: line.lead),
          ?line.changeId?.span(style, strong: colors.text),
          if (line.commitId case final ZsCommitId commitId) ...<InlineSpan>[
            const TextSpan(text: ' '),
            commitId.span(style.copyWith(color: colors.textFaint), strong: colors.text),
          ],
          TextSpan(text: line.text),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// A changed commit's lines; a click or ↩ selects it.
class _CommitRow extends StatelessWidget {
  const _CommitRow({required this.model, required this.index});

  /// [line] as it shows, in plain text.
  static String _spoken(OperationChangeLine line) {
    final String ids = <String>[?line.changeId?.short(), ?line.commitId?.short()].join(' ');
    return '${line.added ? '+' : '−'} ${line.lead}$ids${line.text}'; // l10n-ignore: jj's
  }

  final OperationChangesModel model;
  final int index;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final List<OperationChangeLine> lines = model.linesOf(model.changes[index]);
    final selected = model.selected == index;
    return ZsControlCore(
      identifier: 'operation-changes-commit-$index',
      onActivate: () => model.select(index),
      ring: ZsRingPlacement.inside,
      ringRadius: metrics.radiusMd,
      selected: selected,
      semantics: SemanticsProperties(
        button: true,
        selected: selected,
        label: lines.map(_spoken).join('\n'),
      ),
      builder: (context, status) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? colors.flOn
              : status.hovered
              ? colors.flHover
              : colors.flOn.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(metrics.radiusMd),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[for (final OperationChangeLine line in lines) _Line(line)],
        ),
      ),
    );
  }
}

/// The selected commit's files and the focused file's diff, or the refusal in their place. Only the shown
/// files are rows (hidden ones dimmed while shown); while ticked masks hide files the hint row follows the rows, without
/// a checkbox, its Masks… the popover's anchor.
class _Files extends StatelessWidget {
  const _Files({required this.model});

  final OperationChangesModel model;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (model.filesError case final ZanshinFfiException error?) {
      child = _Text(error.context ?? error.code, key: const ValueKey<String>('operation-changes-files-error'));
    } else if (model.files case final Diff diff?) {
      child = _FileList(model: model, diff: diff);
    } else {
      child = const SizedBox.shrink();
    }
    return Padding(padding: const EdgeInsets.fromLTRB(8, 4, 0, 8), child: child);
  }
}

/// The selected commit's description block, its shown file rows with the masks hint, and the focused file's diff; or
/// the note that it has no files.
class _FileList extends StatelessWidget {
  const _FileList({required this.model, required this.diff});

  final OperationChangesModel model;

  /// The selected commit's files.
  final Diff diff;

  @override
  Widget build(BuildContext context) {
    final String? focused = model.focusedPath;
    // `show_inter_diff`'s description block, above the files as the CLI prints it.
    final FileDiff? description = diff.description;
    final List<FileDiff> files = diff.files;
    if (files.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (description != null)
            _DescriptionDiff(
              model: model,
              description: description,
              key: const ValueKey<String>('operation-changes-description'),
            ),
          _Text(context.l10n.operationChangesNoFiles),
        ],
      );
    }
    final List<String> masked = model.maskedPaths;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 1,
      children: <Widget>[
        if (description != null)
          _DescriptionDiff(
            model: model,
            description: description,
            key: const ValueKey<String>('operation-changes-description'),
          ),
        for (final FileDiff file in model.shownFiles)
          _FileRow(model: model, file: file, index: files.indexOf(file), focused: file.path == focused),
        // The anchor stays while the commit has files, so an open popover survives unticking the last
        // hiding mask; the hint shows only while files are hidden.
        FileMasksAnchor(
          settings: model.settings,
          paths: <String>[for (final FileDiff file in files) file.path],
          controller: model.masks,
          builder: (context, open) => masked.isEmpty
              ? const SizedBox.shrink()
              : FileMasksHint(
                  count: masked.length,
                  showing: model.showMasked,
                  onShow: model.toggleShowMasked,
                  onMasks: model.masks.open,
                ),
        ),
        if (focused != null) _FocusedDiff(model: model, path: focused),
      ],
    );
  }
}

/// The selected commit's description block, as `jj op show` shows it above the files.
class _DescriptionDiff extends StatelessWidget {
  const _DescriptionDiff({required this.model, required this.description, super.key});

  final OperationChangesModel model;

  /// The description's diff.
  final FileDiff description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: InspectorDiffView(
      path: description.path,
      diff: description,
      wordMarks: model.wordMarks,
      error: null,
      layout: model.layout,
      onLayoutChanged: model.setLayout,
      scrollTogether: model.scrollTogether,
    ),
  );
}

/// The focused file's diff, under the file rows.
class _FocusedDiff extends StatelessWidget {
  const _FocusedDiff({required this.model, required this.path});

  final OperationChangesModel model;

  /// The focused file.
  final String path;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    // The gap rows' controls show while the pointer or focus is in this diff.
    child: InspectorCheckReveal(
      child: InspectorDiffView(
        path: path,
        copyPath: model.absolutePath(path),
        readLines: (start, end) => model.diffLines(path, start, end),
        diff: model.focusedDiff,
        ignoring: model.focusedIgnoring,
        whitespace: model.whitespace,
        onWhitespaceChanged: model.setWhitespace,
        optionsMenu: model.diffOptions,
        contextLines: model.contextLines,
        contextFromRepo: model.contextFromRepo,
        onContextLinesChanged: (lines) => unawaited(model.setContextLines(lines)),
        wordMarks: model.wordMarks,
        error: model.focusError,
        layout: model.layout,
        onLayoutChanged: model.setLayout,
        scrollTogether: model.scrollTogether,
        onScrollTogetherChanged: model.setScrollTogether,
      ),
    ),
  );
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.model, required this.file, required this.index, required this.focused});

  final OperationChangesModel model;
  final FileDiff file;
  final int index;
  final bool focused;

  @override
  Widget build(BuildContext context) => ZsControlCore(
    identifier: 'operation-changes-file-$index',
    onActivate: () => model.focus(file.path),
    ring: ZsRingPlacement.inside,
    ringRadius: ZsMetrics.of(context).radiusMd,
    selected: focused,
    semantics: SemanticsProperties(button: true, selected: focused, label: file.path),
    builder: (context, status) => InspectorFileRow(
      file: FileChange(path: file.path, kind: file.kind, fromPath: file.fromPath),
      focused: focused,
      highlighted: status.hovered,
      masked: model.isMasked(file.path),
    ),
  );
}

/// A line of text in place of content: jj's text or a note, `--text-dim` (or [color]).
class _Text extends StatelessWidget {
  const _Text(this.text, {this.color, super.key});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: JjMessageText(text, style: ZsType.code.copyWith(color: color ?? ZsColors.of(context).textDim)),
  );
}
