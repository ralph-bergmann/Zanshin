// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show CheckedState;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show CustomSemanticsAction, SemanticsAction, SemanticsData, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show SelectionArea;
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/diff_word_marks.dart';
import 'package:zanshin/src/features/graph/file_mask_matcher.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_drag.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart' show GraphReveal;
import 'package:zanshin/src/features/graph/hatch_swatch.dart';
import 'package:zanshin/src/features/graph/immutable_reasons.dart';
import 'package:zanshin/src/features/graph/inspector_check_reveal.dart';
import 'package:zanshin/src/features/graph/inspector_checks_shown.dart';
import 'package:zanshin/src/features/graph/inspector_cut_tooltip.dart';
import 'package:zanshin/src/features/graph/inspector_diff_hunk.dart';
import 'package:zanshin/src/features/graph/inspector_diff_view.dart' show InspectorDiffView, diffNewLineAt;
import 'package:zanshin/src/features/graph/inspector_file_row.dart';
import 'package:zanshin/src/features/graph/inspector_folder_row.dart';
import 'package:zanshin/src/features/graph/inspector_loading_code.dart';
import 'package:zanshin/src/features/graph/inspector_loading_diff.dart';
import 'package:zanshin/src/features/graph/inspector_loading_files.dart';
import 'package:zanshin/src/features/graph/inspector_viewed_store.dart';
import 'package:zanshin/src/features/graph/project_files.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart' show DiffContext;
import 'package:zanshin/src/features/shell/island_traversal_policy.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/bold_marks.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/immutable_refusal.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/peek_ids.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';
import '../../helpers/word_marks.dart';
import 'graph_harness.dart';

const _at = 'wwwwwwwwwwww';
const _mutable = 'mmmmmmmmmmmm';
const _merge = 'gggggggggggg';
const _left = 'pppppppppppp';
const _right = 'qqqqqqqqqqqq';
const _root = 'zzzzzzzzzzzz';

const _keys = <String>[_at, _mutable, _merge, _left, _right, _root];

// A divergent change's card and a hidden commit's card: jj's layout keys each by its commit id.
const _div = 'd0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0';
const _hid = 'e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0';

/// The change id of each card keyed by its commit id.
const _commitKeyed = <String, String>{_div: 'vvvvvvvvvvvv', _hid: 'hhhhhhhhhhhh'};

/// The hidden card's parent: a commit the shown graph leaves out.
const _elided = 'xxxxxxxxxxxx';

/// The flag [_layout] gives p, q and the root.
const int _imm = RecordedGraphLayout.flagImmutable;

/// The new working copy a commit or a split of @ starts, as jj does.
const _bornAt = 'nnnnnnnnnnnn';

/// [_bornAt] once a commit or a split of @ started it: [_layout] then shows it on top of [_at] as the working copy.
String? _newAt;

/// The commit-id prefix [_layout] gives every key (`c<key>`); a test sets another one to rewrite every change. The
/// fake details read the key behind the prefix.
var _commit = 'c';

/// The bookmarks on @; none unless a test sets them.
var _atRefs = const <GraphRef>[];

/// A file diff of [path].
FileDiff fileDiff(
  String path, {
  FileChangeKind kind = FileChangeKind.modified,
  int added = 0,
  int removed = 0,
  String fingerprint = 'f0',
  List<Hunk> hunks = const <Hunk>[],
  bool binary = false,
  bool modeChange = false,
  List<HunkKey> sections = const <HunkKey>[],
  int leftLineCount = 0,
}) => FileDiff(
  path: path,
  kind: kind,
  fromPath: null,
  binary: binary,
  modeChange: modeChange,
  sections: sections,
  hunks: hunks,
  removed: removed,
  added: added,
  fingerprint: fingerprint,
  leftLineCount: leftLineCount,
);

/// The inspector's reads: an entry per commit id from [descriptions] and [files]; [hold] parks each `show`.
class _Details implements GraphDetails {
  static const _available = ActionOutcome(
    status: ActionStatus.available,
    refusal: null,
    combinedDescriptionNeeded: false,
    movesBackwards: false,
  );

  /// The parents' layout keys per key; [_elided] is no card.
  static const _parents = <String, List<String>>{
    _at: <String>[_mutable],
    _mutable: <String>[_merge],
    _merge: <String>[_left, _right],
    _left: <String>[_root],
    _right: <String>[_root],
    _root: <String>[],
    _div: <String>[_merge],
    _hid: <String>[_elided],
  };

  final shows = <String>[];
  final previews = <String>[];
  final descriptions = <String, String>{
    for (final String key in <String>[..._keys, ..._commitKeyed.keys]) key: key == _root ? '' : 'about $key\n',
  };
  final files = <String, List<FileChange>>{
    _mutable: const <FileChange>[
      FileChange(path: 'src/a.dart', kind: FileChangeKind.modified),
      FileChange(path: 'src/new.dart', kind: FileChangeKind.renamed, fromPath: 'src/old.dart'),
    ],
  };

  /// Every `diff` call: the commit id, the paths, whether it was the summary.
  final diffs = <(String, List<String>, bool)>[];

  /// The full file diffs per key; a summary drops their hunks.
  final fileDiffs = <String, List<FileDiff>>{
    _mutable: <FileDiff>[
      fileDiff(
        'src/a.dart',
        added: 3,
        removed: 1,
        fingerprint: 'fa',
        hunks: <Hunk>[
          hunk(
            before: (start: 1, end: 3),
            after: (start: 1, end: 5),
            lines: const <HunkLine>[
              HunkLine(kind: HunkLineKind.context, text: 'keep\n'),
              HunkLine(kind: HunkLineKind.removed, text: 'old a\n'),
              HunkLine(kind: HunkLineKind.added, text: 'new a\n'),
              HunkLine(kind: HunkLineKind.added, text: 'new b\n'),
              HunkLine(kind: HunkLineKind.added, text: 'new c\n'),
            ],
          ),
        ],
      ),
      fileDiff(
        'src/new.dart',
        kind: FileChangeKind.renamed,
        added: 2,
        fingerprint: 'fb',
        hunks: <Hunk>[
          hunk(
            before: (start: 0, end: 0),
            after: (start: 0, end: 2),
            symbol: 'fn main()',
            lines: const <HunkLine>[
              HunkLine(kind: HunkLineKind.added, text: 'b one\n'),
              HunkLine(kind: HunkLineKind.added, text: 'b two\n'),
            ],
          ),
        ],
      ),
    ],
  };
  final heldDiffs = <(String, List<String>, Completer<Diff>)>[];

  /// The keys whose entry is conflicted.
  final conflicted = <String>{};
  final held = <(String, Completer<ShowEntry>)>[];

  /// Per-key overrides of the parents `show` answers, each as (change id, commit id).
  final parents = <String, List<(String, String)>>{};

  /// The offset `show` sends for a divergent or hidden parent, by its commit id; each parent's unique prefix is one
  /// character.
  final offsets = <String, int>{_div: 1};

  /// Every `diff` call's whitespace mode, in call order.
  final modes = <DiffWhitespace>[];

  /// The reads at `-b` / `-w` per key; a key without an entry answers its exact files.
  final ignoredDiffs = <String, List<FileDiff>>{};
  final contextWrites = <int>[];

  /// Every `diffLines` call: the commit id, the path, the range and the whitespace mode; [lines] answers it,
  /// [refuseLines] refuses it.
  final lineReads = <(String, String, int, int, DiffWhitespace)>[];

  /// Every `squashPlan` call's change id; [combined] is its answer, [refusePlan] its refusal.
  final plans = <String>[];

  /// Every `squashPlan` call's squash (Story 10.27).
  final plannedSquashes = <GraphSquash>[];

  /// The conflicted paths per key (Story 10.51); a key without an entry has none.
  final conflictedPaths = <String, List<String>>{};
  var hold = false;
  Object? refuseSummary;
  Object? refuseDiff;

  /// While set, each focused-file read (not the summary) parks in [heldDiffs].
  var holdDiff = false;

  /// The operation counter the layouts, the actions and the plans share, as the repo's op log: each write counts one.
  var ops = 0;

  /// Runs when a read writes an operation of its own (the plan's snapshot): the watcher's event.
  VoidCallback? onOperation;

  /// Whether the working copy holds changes no snapshot recorded yet: the next plan snapshots them first, as jj does.
  var dirty = false;

  /// While set, every `squashPlan` waits for it before it answers.
  Completer<void>? holdPlan;
  Object? refuse;

  /// The refusal of `changeActions`.
  Object? refusePreviews;

  /// Change ids the worker refuses as divergent, as jj refuses a divergent
  /// change id as a revision argument.
  var divergent = <String>{};
  ActionOutcome squash = _available;
  ActionOutcome absorb = _available;
  VoidCallback? onShow;

  /// The refusal of the reads at `-b` / `-w`.
  ZanshinFfiException? refuseIgnored;

  /// What `diffContext` answers; [refuseContextWrite] refuses `setDiffContext`, which records in [contextWrites] and
  /// then runs [afterContextWrite] (the environment's config write).
  int? context = 3;
  var contextFromRepo = false;
  ZanshinFfiException? refuseContextWrite;
  VoidCallback? afterContextWrite;

  /// What `splitLegacyBookmarks` answers; [refuseLegacy] refuses it. [legacyReads] counts the reads.
  bool? legacy = true;
  ZanshinFfiException? refuseLegacy;
  var legacyReads = 0;
  var lines = const <HunkLine>[];
  ZanshinFfiException? refuseLines;
  String? combined;
  Object? refusePlan;

  /// The focused-file reads, in call order.
  List<(String, List<String>, bool)> get focusReads => diffs.where((d) => !d.$3).toList();

  /// `show` of [key]'s commit: [commitId] when the read named one, else the one [_layout] gives [key]'s card.
  ShowEntry entryOf(String key, {String? commitId}) {
    const author = Signature(name: 'Ada Lovelace', email: 'ada@example.com', timestampMillis: 0, tzOffsetMinutes: 0);
    // As jj's show: each parent by its change id and its commit id, the ids [_layout] gives its card; [_elided]
    // has no card, and its commit id names none.
    final List<(String, String)> parentIds =
        parents[key] ??
        <(String, String)>[
          for (final String parent in _parents[key]!)
            (_commitKeyed[parent] ?? parent, _commitKeyed.containsKey(parent) ? parent : '$_commit$parent'),
        ];
    return ShowEntry(
      // A card keyed by its commit id names its change by the change id, as jj's show does.
      change: Change(
        id: _commitKeyed[key] ?? key,
        commitId: commitId ?? (_commitKeyed.containsKey(key) ? key : '$_commit$key'),
        parents: <String>[for (final (String change, _) in parentIds) change],
        parentCommitIds: <String>[for (final (_, String commit) in parentIds) commit],
        parentPrefixLens: <int>[for (final _ in parentIds) 1],
        parentOffsets: <int?>[for (final (_, String commit) in parentIds) offsets[commit]],
        description: descriptions[key]!,
        author: author,
        committer: author,
        isSigned: false,
        conflict: conflicted.contains(key) ? ConflictState.conflicted : ConflictState.clean,
        conflictedPaths: conflictedPaths[key] ?? const <String>[],
        isAnonymous: false,
        divergent: key == _div,
      ),
      fileChanges: files[key] ?? const <FileChange>[],
      parentTreeIds: <String>['t$key-'],
      treeIds: <String>['t$key'],
    );
  }

  @override
  Future<ShowEntry> show(String commitId) {
    shows.add(commitId);
    onShow?.call();
    // A revision is a commit id (`c<key>`) or, as jj takes it too, a bare change id.
    final String key = descriptions.containsKey(commitId) ? commitId : commitId.substring(1);
    if (refuse case final error?) {
      return Future<ShowEntry>.error(error);
    }
    if (hold) {
      final completer = Completer<ShowEntry>();
      held.add((key, completer));
      return completer.future;
    }
    return Future<ShowEntry>.value(entryOf(key, commitId: key == commitId ? null : commitId));
  }

  @override
  Future<ChangeActions> changeActions(String changeId) async {
    previews.add(changeId);
    if (refusePreviews case final error?) {
      throw error;
    }
    // As the worker: a divergent change id names more than one commit, so every row refuses it.
    if (divergent.contains(changeId)) {
      throw ZanshinFfiException('jj.revset_resolution_error', 'Change ID `$changeId` is divergent');
    }
    return ChangeActions(
      newOnto: _available,
      newInsertAfter: _available,
      newInsertBefore: _available,
      edit: _available,
      describe: _available,
      squashIntoParent: squash,
      abandon: _available,
      absorb: absorb,
    );
  }

  @override
  Future<DiffContext> diffContext() async => (lines: context, fromRepo: contextFromRepo);

  @override
  Future<bool?> splitLegacyBookmarks() async {
    legacyReads++;
    if (refuseLegacy case final error?) {
      throw error;
    }
    return legacy;
  }

  @override
  Future<void> setDiffContext(int lines) async {
    if (refuseContextWrite case final error?) {
      throw error;
    }
    contextWrites.add(lines);
    context = lines;
    afterContextWrite?.call();
  }

  @override
  Future<Diff> diff(
    String commitId, {
    List<String> paths = const [],
    bool summary = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    // Keyed by commit id as [show]: `c<key>`.
    final String changeId = commitId.substring(1);
    modes.add(whitespace);
    if (whitespace != DiffWhitespace.exact) {
      return _ignoringWhitespace(changeId, paths);
    }
    diffs.add((changeId, paths, summary));
    if ((summary ? refuseSummary : refuseDiff) case final error?) {
      throw error;
    }
    if (holdDiff && !summary) {
      final completer = Completer<Diff>();
      heldDiffs.add((changeId, paths, completer));
      return completer.future;
    }
    return diffOf(changeId, paths: paths, summary: summary);
  }

  @override
  Future<List<HunkLine>> diffLines(
    String commitId, {
    required String path,
    required int start,
    required int end,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    lineReads.add((commitId, path, start, end, whitespace));
    if (refuseLines case final error?) {
      throw error;
    }
    return lines;
  }

  @override
  Future<SquashPlan> squashPlan(GraphSquash squash) async {
    plans.add(squash.revision ?? squash.into!);
    plannedSquashes.add(squash);
    snapshot();
    if (holdPlan case final hold?) {
      await hold.future;
    }
    if (refusePlan case final error?) {
      throw error;
    }
    return SquashPlan(combinedDescription: combined);
  }

  /// jj snapshots the working copy before it plans and before it reads its operation log: a dirty one writes an
  /// operation.
  void snapshot() {
    if (dirty) {
      dirty = false;
      ops++;
      onOperation?.call();
    }
  }

  /// What [diff] answers for [changeId].
  Diff diffOf(String changeId, {List<String> paths = const [], bool summary = false}) {
    final List<FileDiff> files = fileDiffs[changeId] ?? const <FileDiff>[];
    return Diff(
      files: <FileDiff>[
        for (final FileDiff file in files)
          if (paths.isEmpty || paths.contains(file.path))
            if (summary)
              fileDiff(
                file.path,
                kind: file.kind,
                added: file.added,
                removed: file.removed,
                fingerprint: file.fingerprint,
                modeChange: file.modeChange,
                sections: file.sections,
              )
            else
              file,
      ],
      operationId: 'op',
      commitIds: <String>['c$changeId'],
    );
  }

  /// What [diff] answers for [changeId] on [paths] with whitespace ignored: [ignoredDiffs]' files when it has the
  /// change, else the exact diff.
  Diff _ignoringWhitespace(String changeId, List<String> paths) {
    if (refuseIgnored case final error?) {
      throw error;
    }
    final Diff exact = diffOf(changeId, paths: paths);
    final List<FileDiff>? ignored = ignoredDiffs[changeId];
    return ignored == null
        ? exact
        : Diff(
            files: <FileDiff>[
              for (final FileDiff file in ignored)
                if (paths.isEmpty || paths.contains(file.path)) file,
            ],
            operationId: exact.operationId,
            commitIds: exact.commitIds,
          );
  }
}

/// A hunk over [lines], its counts taken from them.
Hunk hunk({
  required ({int start, int end}) before,
  required ({int start, int end}) after,
  required List<HunkLine> lines,
  String? symbol,
  List<HunkKey> sections = const <HunkKey>[],
}) => Hunk(
  before: before,
  after: after,
  symbol: symbol,
  sections: sections,
  removed: lines.where((l) => l.kind == HunkLineKind.removed).length,
  added: lines.where((l) => l.kind == HunkLineKind.added).length,
  lines: lines,
);

void main() {
  setUpIconRegistry();
  late ScriptedGraphSource source;
  late _Details details;
  late _Actions actions;
  late GraphViewModel graph;
  late InspectorViewModel inspector;
  late Directory dir;
  late SettingsStore settings;

  setUp(() async {
    _commit = 'c';
    _atRefs = const <GraphRef>[];
    _newAt = null;
    details = _Details();
    source = ScriptedGraphSource(respond: (_) => _layout('op${details.ops}'));
    details.onOperation = () => source.emit(const OpHeadsChangedEvent(0, <String>[]));
    actions = _Actions(details);
    dir = Directory.systemTemp.createTempSync('zanshin_inspector');
    final file = File('${dir.path}/settings.json')
      ..writeAsStringSync(
        jsonEncode(
          const AppSettings(
            projects: ProjectsSettings(
              projects: <ProjectEntry>[
                ProjectEntry(path: '/r/a', name: 'a'),
                ProjectEntry(path: '/r/b', name: 'b'),
              ],
            ),
          ).toJson(),
        ),
      );
    settings = await SettingsStore.load(file);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pump(
    WidgetTester tester, {
    String? select = _mutable,
    String repo = '/r/a',
    ZsAppearance appearance = const ZsAppearance(),
    ImmutableReasons? reasons,
    // The test font draws every glyph 1 em wide: a full command needs a wider inspector than the app's.
    double width = 460,
    ProjectFiles? files,
    AppWindowActions? windowActions,
    bool checksShown = false,
    // A graph view behind the inspector, on the same model: it inserts the drag ghost into the overlay.
    bool withGraph = false,
    // How far down the window the inspector starts.
    double top = 0,
    // The window's toasts, the graph's toasts with the inspector's in them, under the inspector.
    ShellToasts? toasts,
  }) async {
    // The group's tearDown deletes the folder after postTest; the writes must be done before then.
    addTearDown(() => settleSettingsWrites(tester, settings));
    useShellWindow(tester);
    graph = GraphViewModel()..init(source, actions: actions, clock: () => DateTime.utc(2026, 10, 30, 12));
    inspector = InspectorViewModel(
      graph: graph,
      details: details,
      viewed: ProjectViewedStore(settings, repo),
      settings: settings,
      files: files,
    );
    Widget body = GraphInspector(
      model: inspector,
      // In place of the bookmark list, which the app reads the states from: `main` in sync, `dev` local.
      bookmarkState: (name) => Text(name == 'main' ? '✓' : 'local', style: ZsType.id.copyWith(fontSize: ZsType.fsXs)),
    );
    if (windowActions != null) {
      body = AppWindowActionsScope(actions: windowActions, child: body);
    }
    if (checksShown) {
      body = InspectorChecksShown(child: body);
    }
    Widget host = Padding(
      padding: EdgeInsets.only(top: top),
      child: Align(
        alignment: Alignment.topRight,
        child: SizedBox(
          width: width,
          height: 840,
          // As the shell's inspector slot orders its Tab stops.
          child: FocusTraversalGroup(policy: IslandTraversalPolicy(), child: body),
        ),
      ),
    );
    if (withGraph) {
      host = Stack(
        children: <Widget>[
          Positioned.fill(child: GraphView(model: graph)),
          host,
        ],
      );
    }
    if (toasts != null) {
      final binding = GraphToasts(graph, toasts, inspector: inspector);
      addTearDown(binding.dispose);
      host = BackdropGroup(
        child: Stack(
          children: <Widget>[
            host,
            Align(
              alignment: Alignment.bottomLeft,
              child: ListenableBuilder(
                listenable: toasts,
                builder: (context, _) => toasts.occupied ? ShellToastView(toasts: toasts) : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      );
    }
    await tester.pumpWidget(
      shellHost(
        ImmutableReasonScope(reasons: reasons, child: host),
        appearance: appearance,
      ),
    );
    await tester.pump();
    graph.select(select);
    await tester.pump();
    await tester.pump();
  }

  /// A new operation from outside: the graph reloads, the inspector reads again.
  Future<void> reload(WidgetTester tester) async {
    details.ops++;
    source.emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pump();
    await tester.pump();
  }

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(_id('inspector-title'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> esc(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
  }

  /// Unmounts the inspector, then disposes the models (the graph's minute timer must not outlive the test).
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    inspector.dispose();
    graph.dispose();
  }

  testWidgets('Story 10.30: the header reads the short change id ʲʲ and the short commit id ᵍⁱᵗ, '
      '"Click to copy" over each full id', (tester) async {
    await pump(tester);
    expect(
      paintedMarks(tester, of: find.byKey(const ValueKey<String>('inspector-id'))).first,
      '*mmm*mmmmm',
      reason: 'max(prefix, 8)',
    );
    expect(find.text('jj'), findsOneWidget);
    expect(
      paintedMarks(tester, of: find.byKey(const ValueKey<String>('inspector-commit-id'))).first,
      'cmmmmmmm',
      reason: 'max(commit prefix, 8); no prefix in this layout',
    );
    final Finder git = find.text('git');
    expect(git, findsOneWidget);
    final ZsColors colors = ZsColors.of(tester.element(git));
    expect(tester.widget<Text>(git).style!.color, colors.textFaint);
    final List<ZsTooltip> tips = tester
        .widgetList<ZsTooltip>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('inspector-commit-id')),
            matching: find.byType(ZsTooltip),
          ),
        )
        .toList();
    expect((tips.single.message, tips.single.cmd), ('Click to copy', 'c$_mutable'));
    expect(find.text('about $_mutable'), findsOneWidget, reason: 'the title');
    expect(details.shows, <String>['c$_mutable'], reason: 'one read');
    expect(details.previews, <String>[_mutable]);
    await unmount(tester);
  });

  for (final (int prefix, String strong, String rest) in const <(int, String, String)>[
    (3, 'cmm', 'mmmmm'),
    (9, 'cmmmmmmmm', ''),
  ]) {
    testWidgets('the header sets the unique prefix of $prefix of the commit id off, at max(prefix, 8)', (
      tester,
    ) async {
      source.respond = (_) => _layout('op${details.ops}', commitPrefix: prefix);
      await pump(tester);
      final Finder id = find.byKey(const ValueKey<String>('inspector-commit-id'));
      final ZsColors colors = ZsColors.of(tester.element(id));
      expect(paintedLooks(tester, id), <(String, FontWeight?, Color?, double?)>[
        (strong, FontWeight.w700, colors.text, ZsType.fsMd),
        if (rest.isNotEmpty) (rest, ZsType.id.fontWeight, colors.textFaint, ZsType.fsMd),
        ('git', ZsType.id.fontWeight, colors.textFaint, ZsType.fs2xs),
      ], reason: 'as the change id beside it');
      await unmount(tester);
    });
  }

  testWidgets('the commands of a divergent change name it with /n, and run on its commit', (tester) async {
    await pump(tester, select: _div);
    expect(_tooltipOf(tester, 'inspector-edit').$2, 'jj edit vvvvvvvv/1');
    expect(tester.widget<ZsSplitButton>(_squashMenu).cmd, 'jj squash -r vvvvvvvv/1');
    expect(_squashRow(tester, 'inspector-absorb').cmd, 'jj absorb --from vvvvvvvv/1');
    expect(_tooltipOf(tester, 'inspector-abandon').$2, 'jj abandon vvvvvvvv/1');
    await tester.tap(_button('inspector-edit'));
    await tester.pump();
    expect(actions.ran.single, isA<GraphEdit>().having((a) => a.id, 'id', _div));
    await unmount(tester);
  });

  group('Story 10.30: copying an id', () {
    final Finder copyBubble = find.byWidgetPredicate((w) => w is ZsTooltipBubble && w.message == 'Click to copy');
    final Finder copied = find.byWidgetPredicate((w) => w is ZsTooltipBubble && w.message == 'Copied');

    /// Answers the clipboard write with [onCopy] (which may throw); null restores the platform channel.
    void clipboard(WidgetTester tester, ValueChanged<String>? onCopy) =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          onCopy == null
              ? null
              : (call) async {
                  if (call.method == 'Clipboard.setData') {
                    onCopy((call.arguments as Map<Object?, Object?>)['text']! as String);
                  }
                  return null;
                },
        );

    testWidgets('a click copies the full commit id and "Copied" shows briefly; the change id copies too', (
      tester,
    ) async {
      final copiedTexts = <String>[];
      clipboard(tester, copiedTexts.add);
      addTearDown(() => clipboard(tester, null));
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey<String>('inspector-commit-id')));
      await tester.pump();
      expect(copiedTexts, <String>['c$_mutable']);
      await tester.pump(const Duration(milliseconds: 300));
      expect(copied, findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(copied, findsNothing, reason: 'briefly');

      await tester.tap(find.byKey(const ValueKey<String>('inspector-id')));
      await tester.pump();
      expect(copiedTexts.last, _mutable);
      await tester.pump(const Duration(seconds: 2));
      await unmount(tester);
    });

    for (final key in const <String>['inspector-id', 'inspector-commit-id']) {
      final Finder id = find.byKey(ValueKey<String>(key));

      testWidgets('"Copied" under $key goes for good when another change is selected', (tester) async {
        ZsTooltip.resetWarmWindow();
        addTearDown(ZsTooltip.resetWarmWindow);
        clipboard(tester, (_) {});
        addTearDown(() => clipboard(tester, null));
        await pump(tester);
        await tester.tap(id);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(copied, findsOneWidget);
        final String before = paintedMarks(tester, of: id).first;
        graph.select(_div);
        await tester.pump();
        expect(paintedMarks(tester, of: id).first, isNot(before), reason: 'the other change');
        expect(copied, findsNothing, reason: 'its id was not copied');
        graph.select(_mutable);
        await tester.pump();
        expect(paintedMarks(tester, of: id).first, before);
        expect(copied, findsNothing, reason: 'the clipboard can hold another id by now');
        await tester.pump(const Duration(milliseconds: 1100));
        expect(ZsTooltip.isWarm, isFalse, reason: 'no bubble left when its time was over');
        await tester.tap(id);
        await tester.pump();
        expect(copied, findsOneWidget, reason: 'a new copy');
        await unmount(tester);
      });

      testWidgets('"Copied" does not show under $key when the clipboard answers after another change was selected', (
        tester,
      ) async {
        final answer = Completer<void>();
        answerClipboard(tester, (_) => answer.future);
        final List<String> announced = recordAnnouncements(tester);
        await pump(tester);
        final String before = paintedMarks(tester, of: id).first;
        await tester.tap(id);
        await tester.pump();
        graph.select(_div);
        await tester.pump();
        expect(paintedMarks(tester, of: id).first, isNot(before));
        expect(announced, isEmpty);
        answer.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(announced, <String>['Copied'], reason: 'the copy went through');
        expect(copied, findsNothing);
        await unmount(tester);
      });
    }

    testWidgets('an operation that rewrites the shown change within the time leaves "Copied" under the change id, '
        'and takes it from the commit id', (tester) async {
      clipboard(tester, (_) {});
      addTearDown(() => clipboard(tester, null));
      await pump(tester);
      final Finder changeId = find.byKey(const ValueKey<String>('inspector-id'));
      await tester.tap(changeId);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // The same id, with a longer unique prefix.
      source.respond = (_) => _layout('op${details.ops}', mutablePrefix: 10);
      _commit = 'd';
      await reload(tester);
      expect(paintedMarks(tester, of: changeId).first, '*mmmmmmmmmm*');
      expect(copied, findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 300));
      expect(copied, findsNothing);

      final Finder commitId = find.byKey(const ValueKey<String>('inspector-commit-id'));
      await tester.tap(commitId);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(copied, findsOneWidget);
      _commit = 'e';
      await reload(tester);
      expect(paintedMarks(tester, of: commitId).first, 'emmmmmmm');
      expect(copied, findsNothing);
      await unmount(tester);
    });

    testWidgets("a divergent or hidden commit's change id shows, reads out and copies its /n", (tester) async {
      final copiedTexts = <String>[];
      clipboard(tester, copiedTexts.add);
      addTearDown(() => clipboard(tester, null));
      await pump(tester, select: _div);
      final Finder id = find.byKey(const ValueKey<String>('inspector-id'));
      expect(paintedMarks(tester, of: id).first, '*v*vvvvvvv*/1*');
      expect(tester.getSemantics(_id('inspector-change-id')).label, 'vvvvvvvv/1');
      expect(
        tester.widget<ZsTooltip>(find.descendant(of: id, matching: find.byType(ZsTooltip))).cmd,
        'vvvvvvvvvvvv/1',
      );
      await tester.tap(id);
      await tester.pump();
      expect(copiedTexts, <String>['vvvvvvvvvvvv/1']);
      await tester.pump(const Duration(seconds: 2));
      graph.select(_hid);
      await tester.pump();
      expect(paintedMarks(tester, of: id).first, '*h*hhhhhhh*/2*');

      clipboard(tester, (_) => throw PlatformException(code: 'clipboard'));
      await tester.tap(id);
      await tester.pump();
      await tester.pump();
      expect(find.byType(SelectionArea), findsWidgets);
      expect(find.text('hhhhhhhhhhhh/2'), findsOneWidget, reason: 'the popover offers what the copy would give');
      await unmount(tester);
    });

    testWidgets('"Copied" starts the tooltips\' warm window when it starts to leave', (tester) async {
      ZsTooltip.resetWarmWindow();
      addTearDown(ZsTooltip.resetWarmWindow);
      clipboard(tester, (_) {});
      addTearDown(() => clipboard(tester, null));
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey<String>('inspector-commit-id')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(copied, findsOneWidget);
      expect(ZsTooltip.isWarm, isFalse, reason: '"Copied" still shows');
      await tester.pump(const Duration(milliseconds: 200));
      expect(ZsTooltip.isWarm, isTrue, reason: 'its exit started the warm window');
      await tester.pump(const Duration(seconds: 2));
      expect(ZsTooltip.isWarm, isFalse);
      await unmount(tester);
    });

    testWidgets('a failing write opens a popover with the full id as selectable text until Esc or a tap outside', (
      tester,
    ) async {
      clipboard(tester, (_) => throw PlatformException(code: 'clipboard'));
      addTearDown(() => clipboard(tester, null));
      await pump(tester);
      final Finder popover = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.identifier == 'inspector-commit-id-popover',
      );
      // Another node holds focus before the click (as the graph does): Esc must still reach the popover.
      final FocusNode other = Focus.of(tester.element(find.text('about $_mutable')))..requestFocus();
      await tester.pump();
      expect(other.hasFocus, isTrue);
      final Finder commitId = find.byKey(const ValueKey<String>('inspector-commit-id'));
      await tester.tap(commitId);
      await tester.pump();
      await tester.pump();
      expect(popover, findsOneWidget);
      expect(find.descendant(of: popover, matching: find.byType(SelectionArea)), findsOneWidget);
      expect(find.descendant(of: popover, matching: find.text('c$_mutable')), findsOneWidget);
      expect(copied, findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(popover, findsOneWidget, reason: 'stays until dismissed');
      await esc(tester);
      expect(popover, findsNothing);

      await tester.tap(commitId);
      await tester.pump();
      await tester.pump();
      expect(popover, findsOneWidget);
      await tester.tapAt(tester.getTopLeft(find.byType(GraphInspector)) + const Offset(6, 6));
      await tester.pump();
      expect(popover, findsNothing, reason: 'a tap outside');
      await unmount(tester);
    });

    /// Records every announcement's message; [tester]'s teardown restores the channel.
    List<String> announcements(WidgetTester tester) {
      final messages = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
        message,
      ) async {
        final event = message! as Map<Object?, Object?>;
        if (event['type'] == 'announce') {
          messages.add((event['data']! as Map<Object?, Object?>)['message']! as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility,
          null,
        ),
      );
      return messages;
    }

    testWidgets('an id is a Tab stop: ↩ and Space copy it; the hint says it copies and the result is announced', (
      tester,
    ) async {
      final copiedTexts = <String>[];
      clipboard(tester, copiedTexts.add);
      addTearDown(() => clipboard(tester, null));
      final List<String> announced = announcements(tester);
      await pump(tester);
      final Finder commitId = _id('inspector-commit-id');
      expect(
        tester.getSemantics(commitId),
        isSemantics(label: 'c$_mutable', hint: 'Copies the full ID', isButton: true, isFocusable: true),
      );
      // The control core's own node (↩ / Space act only on its primary focus).
      final FocusNode id = Focus.of(
        tester.element(find.descendant(of: commitId, matching: find.byType(Text)).first),
      )..requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(copiedTexts, <String>['c$_mutable']);
      expect(announced, <String>['Copied']);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(copiedTexts, <String>['c$_mutable', 'c$_mutable']);
      expect(announced, <String>['Copied', 'Copied']);
      await tester.pump(const Duration(seconds: 2));

      clipboard(tester, (_) => throw PlatformException(code: 'clipboard'));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump();
      expect(announced, <String>['Copied', 'Copied', 'Couldn’t copy. Select the ID to copy it.']);
      expect(id.hasFocus, isFalse, reason: 'the popover holds focus');
      await esc(tester);
      expect(id.hasPrimaryFocus, isTrue, reason: 'Esc gives focus back to the id');
      await unmount(tester);
    });

    testWidgets('the id tooltip goes when the pointer leaves the id for the Squash menu', (tester) async {
      await pump(tester);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey<String>('inspector-commit-id'))));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(copyBubble, findsOneWidget);
      await mouse.moveTo(tester.getCenter(_part('inspector-squash-button')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(copyBubble, findsNothing);
      await unmount(tester);
    });
  });

  testWidgets('a mutable change: Edit, the Squash split button, Abandon; tooltips say what they do over the commands', (
    tester,
  ) async {
    await pump(tester);
    expect(_tooltipOf(tester, 'inspector-edit'), (
      'Makes this change your working copy, so your edits go into it (Git: checkout).',
      'jj edit mmmmmmmm',
    ));
    final Finder editButton = _button('inspector-edit');
    final ZsButton edit = tester.widget<ZsButton>(editButton);
    expect(edit.variant, ZsButtonVariant.primary);
    expect(edit.icon, ZI.workingCopyAt);
    final ZsSplitButton split = tester.widget<ZsSplitButton>(_squashMenu);
    expect(
      (split.variant, split.tooltip, split.cmd, split.disabledReason, split.menuDisabledReason),
      (
        ZsButtonVariant.quiet,
        'Moves this change’s work into its parent (Git: squash, fixup).',
        'jj squash -r mmmmmmmm',
        null,
        null,
      ),
    );
    expect(split.tooltip, isNot(contains(split.label)), reason: 'the sentence, not the label again');
    expect(split.onPressed, isNotNull);
    expect(find.descendant(of: _squashMenu, matching: find.text('Squash')), findsOneWidget);
    final ZsMenuItem squash = _squashRow(tester, 'inspector-squash');
    expect(
      (squash.label, squash.cmd, squash.tooltip, squash.enabled),
      (
        'Squash into parent',
        'jj squash -r mmmmmmmm',
        'Moves this change’s work into its parent (Git: squash, fixup).',
        true,
      ),
    );
    final ZsMenuItem absorb = _squashRow(tester, 'inspector-absorb');
    expect(
      (absorb.label, absorb.cmd, absorb.tooltip, absorb.enabled),
      (
        'Absorb into ancestors',
        'jj absorb --from mmmmmmmm',
        'Moves each part of this change into the earlier change that last touched those lines.',
        true,
      ),
    );
    expect(_tooltipOf(tester, 'inspector-abandon'), (
      'Removes this change; its descendants move onto its parent.',
      'jj abandon mmmmmmmm',
    ));
    expect(_button('inspector-new'), findsNothing);
    await tester.tap(editButton);
    await tester.pump();
    expect(actions.ran.single, isA<GraphEdit>().having((a) => a.id, 'id', _mutable));
    await tester.pump();
    await tester.tap(_button('inspector-abandon'));
    await tester.pump();
    expect(actions.ran.last.command, 'jj abandon $_mutable', reason: 'no confirmation');
    await tester.pump();
    expect(graph.selected, isNull, reason: 'abandon clears the selection');
    await unmount(tester);
  });

  testWidgets('Squash refused by the backend: disabled, its tooltip the refusal', (tester) async {
    details.squash = ActionOutcome(
      status: ActionStatus.refused,
      refusal: immutableRefusal(),
      combinedDescriptionNeeded: false,
      movesBackwards: false,
    );
    await pump(tester);
    final ZsMenuItem squash = _squashRow(tester, 'inspector-squash');
    expect((squash.enabled, squash.tooltip), (false, 'Commit 1234567890ab is immutable'));
    expect(_squashRow(tester, 'inspector-absorb').enabled, isTrue, reason: 'each row has its own preview');
    final ZsSplitButton split = tester.widget<ZsSplitButton>(_squashMenu);
    expect(
      (split.onPressed, split.disabledReason, split.tooltip, split.cmd, split.menuDisabledReason),
      (null, 'Commit 1234567890ab is immutable', 'Commit 1234567890ab is immutable', 'jj squash -r mmmmmmmm', null),
    );
    await unmount(tester);
  });

  testWidgets("a divergent card: Squash refused with the preview of the card's own commit", (tester) async {
    // The card is keyed by its commit id; its change id names both commits, which the worker refuses.
    const divergent = 'dddddddddddd';
    details
      ..divergent = <String>{divergent}
      ..squash = ActionOutcome(
        status: ActionStatus.refused,
        refusal: immutableRefusal(),
        combinedDescriptionNeeded: false,
        movesBackwards: false,
      );
    source.respond = (_) => _layout(
      'op${details.ops}',
      changeIds: const <String>[_at, divergent, _merge, _left, _right, _root],
    );
    await pump(tester);
    final ZsMenuItem squash = _squashRow(tester, 'inspector-squash');
    expect((squash.enabled, squash.tooltip), (false, 'Commit 1234567890ab is immutable'));
    await unmount(tester);
  });

  group('the Squash split button', () {
    testWidgets('a click on the label squashes into the parent; nothing opens', (tester) async {
      await pump(tester);
      await tester.tap(_part('inspector-squash-button'));
      await tester.pump();
      await tester.pump();
      expect(details.plans, <String>[_mutable], reason: 'the squash form when both changes carry a description');
      expect(actions.ran.single, isA<GraphSquash>().having((a) => a.revision, 'revision', _mutable));
      expect(find.text('Absorb into ancestors'), findsNothing);
      await unmount(tester);
    });

    testWidgets("on a merge the label is off with jj's refusal; the chevron opens and Absorb runs", (tester) async {
      details.squash = const ActionOutcome(
        status: ActionStatus.refused,
        refusal: ActionRefusal('jj.invalid_input', 'Cannot squash merge commits without a specified destination'),
        combinedDescriptionNeeded: false,
        movesBackwards: false,
      );
      await pump(tester);
      await tester.tap(_part('inspector-squash-button'), warnIfMissed: false);
      await tester.pump();
      expect(actions.ran, isEmpty);
      await _chooseFromSquashMenu(tester, 'Absorb into ancestors');
      expect(actions.ran.single, isA<GraphAbsorb>().having((a) => a.id, 'id', _mutable));
      await unmount(tester);
    });

    testWidgets('both rows off: the chevron is off too, with both reasons', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      details
        ..squash = const ActionOutcome(
          status: ActionStatus.refused,
          refusal: ActionRefusal('jj.invalid_input', 'Cannot squash merge commits without a specified destination'),
          combinedDescriptionNeeded: false,
          movesBackwards: false,
        )
        ..absorb = const ActionOutcome(
          status: ActionStatus.noOp,
          refusal: null,
          combinedDescriptionNeeded: false,
          movesBackwards: false,
        );
      await pump(tester);
      expect(
        tester.getSemantics(_part('inspector-squash-button-more')).hint,
        'Cannot squash merge commits without a specified destination\n'
        'Nothing to absorb: no part belongs to an earlier change.',
      );
      await tester.tap(_part('inspector-squash-button-more'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Absorb into ancestors'), findsNothing);
      await unmount(tester);
      handle.dispose();
    });
  });

  group("refused with jj's diagram, to the eye and to VoiceOver", () {
    final refused = ActionOutcome(
      status: ActionStatus.refused,
      refusal: ActionRefusal('jj.revset_parse_error', wideJjError),
      combinedDescriptionNeeded: false,
      movesBackwards: false,
    );

    testWidgets('Squash and Absorb: both parts of the Squash button say its words once', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      details
        ..squash = refused
        ..absorb = refused;
      await pump(tester);
      expect(tester.getSemantics(_part('inspector-squash-button')).hint, wideJjErrorSpoken);
      expect(
        tester.getSemantics(_part('inspector-squash-button-more')).hint,
        wideJjErrorSpoken,
        reason: 'one shared reason, said once',
      );
      final ZsSplitButton split = tester.widget<ZsSplitButton>(_squashMenu);
      expect((split.tooltip, split.menuDisabledReason), (wideJjErrorSpoken, wideJjErrorSpoken));
      await unmount(tester);
      handle.dispose();
    });

    for (final (String verb, String identifier) in <(String, String)>[
      ('Squash', 'inspector-squash'),
      ('Absorb', 'inspector-absorb'),
    ]) {
      testWidgets("$verb: its row in the button's menu says its words", (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        if (verb == 'Squash') {
          details.squash = refused;
        } else {
          details.absorb = refused;
        }
        await pump(tester);
        await tester.tap(_part('inspector-squash-button-more'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(_squashRow(tester, identifier).tooltip, wideJjErrorSpoken);
        expect(tester.getSemantics(find.bySemanticsIdentifier(identifier)).hint, wideJjErrorSpoken);
        await unmount(tester);
        handle.dispose();
      });
    }
  });

  group('Absorb into ancestors (Story 10.36)', () {
    testWidgets('nothing absorbable: disabled with the reason, the command still its hint', (tester) async {
      details.absorb = const ActionOutcome(
        status: ActionStatus.noOp,
        refusal: null,
        combinedDescriptionNeeded: false,
        movesBackwards: false,
      );
      await pump(tester);
      final ZsMenuItem absorb = _squashRow(tester, 'inspector-absorb');
      expect(
        (absorb.enabled, absorb.tooltip, absorb.cmd),
        (
          false,
          'Nothing to absorb: no part belongs to an earlier change.',
          'jj absorb --from mmmmmmmm',
        ),
      );
      expect(_squashRow(tester, 'inspector-squash').enabled, isTrue);
      await unmount(tester);
    });

    testWidgets("refused: disabled with jj's text", (tester) async {
      details.absorb = const ActionOutcome(
        status: ActionStatus.refused,
        refusal: ActionRefusal('jj.change_not_found', 'Revision `mmmmmmmm` doesn\'t exist'),
        combinedDescriptionNeeded: false,
        movesBackwards: false,
      );
      await pump(tester);
      final ZsMenuItem absorb = _squashRow(tester, 'inspector-absorb');
      expect((absorb.enabled, absorb.tooltip), (false, "Revision `mmmmmmmm` doesn't exist"));
      await unmount(tester);
    });

    testWidgets('the menu opens under the button; choosing Absorb runs jj absorb --from through the runner', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(_part('inspector-squash-button-more'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final Rect button = tester.getRect(_squashMenu);
      // The exact placement (4 below the left edge) is ZsSplitButton's own test.
      final Rect row = tester.getRect(find.text('Squash into parent'));
      expect(row.top, greaterThan(button.bottom));
      expect(row.left, greaterThan(button.left));
      expect(find.text('jj squash -r mmmmmmmm'), findsOneWidget);
      expect(find.text('jj absorb --from mmmmmmmm'), findsOneWidget);
      await tester.tap(find.text('Absorb into ancestors'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(actions.ran.single, isA<GraphAbsorb>().having((a) => a.id, 'id', _mutable));
      expect(details.plans, isEmpty, reason: 'absorb asks no squash plan');
      await unmount(tester);
    });

    testWidgets('busy: both parts of the Squash split button are disabled with the reason', (tester) async {
      await pump(tester);
      actions.hold = Completer<void>();
      unawaited(graph.run(const GraphEdit(_mutable)));
      await tester.pump();
      final ZsSplitButton split = tester.widget<ZsSplitButton>(_squashMenu);
      expect(split.onPressed, isNull);
      expect(split.disabledReason, isNotNull);
      expect(split.menuDisabledReason, split.disabledReason);
      actions.hold!.complete();
      await tester.pump();
      await tester.pump();
      await unmount(tester);
    });
  });

  testWidgets('@ with no files: the flag, the empty text, New change / Squash / Abandon', (tester) async {
    await pump(tester, select: _at);
    expect(find.text('@ Working copy'), findsOneWidget);
    expect(find.text('Empty'), findsOneWidget);
    expect(find.text('No file changes yet — whatever you edit in your editor lands here.'), findsOneWidget);
    final Finder newButton = _button('inspector-new');
    expect(find.descendant(of: newButton, matching: find.text('New change')), findsOneWidget);
    expect(_tooltipOf(tester, 'inspector-new'), ('Starts an empty change on top of this one.', 'jj new wwwwwwww'));
    expect(_squashMenu, findsOneWidget);
    expect(_button('inspector-abandon'), findsOneWidget);
    expect(_button('inspector-edit'), findsNothing);
    await tester.tap(newButton);
    await tester.pump();
    expect(actions.ran.single, isA<GraphNew>().having((a) => a.parents, 'parents', <String>[_at]));
    await tester.pump();
    await unmount(tester);
  });

  testWidgets('a divergent @ (its card keyed by its commit id): New change and Abandon run and show `@`', (
    tester,
  ) async {
    source.respond = (_) => _layout(
      'op${details.ops}',
      changeIds: const <String>['dddddddddddd', _mutable, _merge, _left, _right, _root],
    );
    await pump(tester, select: _at);
    expect(_tooltipOf(tester, 'inspector-new').$2, 'jj new @');
    expect(_tooltipOf(tester, 'inspector-abandon').$2, 'jj abandon @');
    await tester.tap(_button('inspector-new'));
    await tester.pump();
    expect(actions.ran.single, isA<GraphNew>().having((a) => a.parents, 'parents', <String>['@']));
    await tester.pump();
    await tester.tap(_button('inspector-abandon'));
    await tester.pump();
    expect(actions.ran.last, isA<GraphAbandon>().having((a) => a.ids, 'ids', <String>['@']));
    await tester.pump();
    expect(details.previews, contains('@'), reason: 'the previews ask with the id the verbs run with');
    await tester.tap(_part('inspector-squash-button'));
    await tester.pump();
    await tester.pump();
    expect(actions.ran.last, isA<GraphSquash>().having((a) => a.revision, 'revision', '@'));
    await _chooseFromSquashMenu(tester, 'Absorb into ancestors');
    expect(actions.ran.last, isA<GraphAbsorb>().having((a) => a.id, 'id', '@'));
    await inspector.save(_at, (summary: 'S', details: ''));
    await tester.pump();
    expect(actions.ran.last, isA<GraphDescribe>().having((a) => a.id, 'id', '@'));
    await tester.pump();
    await unmount(tester);
  });

  testWidgets('an immutable change: the hatch flag, no ◆, no pen or form, only New change on top', (tester) async {
    await pump(tester, select: _left);
    final Finder flag = find.ancestor(of: find.text('Immutable'), matching: find.byType(ZsTooltip));
    expect(find.descendant(of: flag, matching: find.byType(HatchSwatch)), findsOneWidget);
    expect(tester.widget<ZsTooltip>(flag.first).message, 'Immutable');
    expect(find.textContaining('◆'), findsNothing);
    expect(_id('inspector-title'), findsNothing);
    expect(find.descendant(of: _button('inspector-new'), matching: find.text('New change on top')), findsOneWidget);
    expect(_tooltipOf(tester, 'inspector-new'), ('Starts an empty change on top of this one.', 'jj new pppppppp'));
    expect(_button('inspector-edit'), findsNothing);
    expect(_button('inspector-abandon'), findsNothing);
    expect(details.previews, isEmpty, reason: 'no verb previews for an immutable change');
    await unmount(tester);
  });

  testWidgets('Story 11.7: the Immutable flag names the reason the scope answers', (tester) async {
    await pump(
      tester,
      select: _left,
      reasons: ImmutableReasons(
        readAlias: () async => 'trunk() | tags()',
        counts: (operation, expressions, {required cap}) async => RevsetCounts(<RevsetCount>[
          for (final String expression in expressions)
            RevsetCount(n: expression.endsWith('::(trunk())') ? 1 : 0, capped: false, error: null),
        ], const <ZanshinWarning>[]),
      ),
    );
    await tester.pump();
    final Finder flag = find.ancestor(of: find.text('Immutable'), matching: find.byType(ZsTooltip));
    expect(tester.widget<ZsTooltip>(flag.first).message, 'Immutable · trunk()');
    await unmount(tester);
  });

  testWidgets('the root: no parents, no Immutable flag, its empty text, New change on top', (tester) async {
    await pump(tester, select: _root);
    expect(find.text('Immutable'), findsNothing);
    expect(find.text('The root of all history.'), findsOneWidget);
    expect(find.textContaining('parent'), findsNothing);
    expect(_button('inspector-new'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a merge: the flag, both parents in the meta, its empty text', (tester) async {
    await pump(tester, select: _merge);
    expect(find.text('Merge'), findsOneWidget);
    final String meta = tester
        .widget<Text>(find.byKey(const ValueKey<String>('inspector-meta')))
        .textSpan!
        .toPlainText(includeSemanticsLabels: false);
    expect(
      meta,
      contains('parents \u{FFFC} + \u{FFFC}'),
      reason: 'each parent is a link, no jump follows it (Story 10.54)',
    );
    final Finder metaFinder = find.byKey(const ValueKey<String>('inspector-meta'));
    expect(find.descendant(of: metaFinder, matching: find.text('pppppppp')), findsOneWidget);
    expect(find.descendant(of: metaFinder, matching: find.text('qqqqqqqq')), findsOneWidget);
    // Story 10.35: jj's prefix bold in --text, as the header's change id.
    final ZsColors colors = ZsColors.of(tester.element(metaFinder));
    for (final i in <int>[0, 1]) {
      final prefix =
          (tester
                          .widget<Text>(
                            find.descendant(of: _id('inspector-parent-$i'), matching: find.byType(Text)).first,
                          )
                          .textSpan!
                      as TextSpan)
                  .children!
                  .first
              as TextSpan;
      expect(
        (prefix.text, prefix.style!.fontWeight, prefix.style!.color),
        (i == 0 ? 'pp' : 'qq', FontWeight.w700, colors.text),
      );
      expect(tester.widget<ZsControlCore>(_id('inspector-parent-$i')).onActivate, isNotNull, reason: 'its own link');
    }
    expect(meta, contains('Ada Lovelace'));
    expect(meta, contains('1h'), reason: "the card's relative date");
    expect(find.text('A merge — no file changes of its own.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets("VoiceOver gets the meta line's age in the graph card's words; the line shows the short age", (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pump(tester, select: _merge);
    final Finder meta = find.byKey(const ValueKey<String>('inspector-meta'));
    expect(tester.widget<Text>(meta).textSpan!.toPlainText(includeSemanticsLabels: false), contains('  ·  1h  ·  '));
    final String spoken = spokenIn(tester, meta).join('\n');
    expect(spoken, contains('1 hour ago'));
    expect(spoken, isNot(contains('1h')));
    semantics.dispose();
    await unmount(tester);
  });

  group('Story 10.54: the parent id is a link with a peek', () {
    final Finder link = _id('inspector-parent-0');
    final Finder peek = find.byType(GraphPeek);
    final Finder selectButton = _button('inspector-parent-0-select');

    // macOS's highlight mode: the control core reports hover and focus-visible only in it.
    setUp(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional);
    tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

    /// Answers the clipboard write with [onCopy] (which may throw); null restores the platform channel.
    void clipboard(WidgetTester tester, ValueSetter<String>? onCopy) =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          onCopy == null
              ? null
              : (call) async {
                  if (call.method == 'Clipboard.setData') {
                    onCopy((call.arguments as Map<Object?, Object?>)['text']! as String);
                  }
                  return null;
                },
        );

    /// A mouse resting on [finder]'s centre.
    Future<TestGesture> rest(WidgetTester tester, Finder finder) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(finder));
      await tester.pump();
      return mouse;
    }

    /// Right-clicks [finder] and lets the menu come in.
    Future<void> rightClick(WidgetTester tester, Finder finder) async {
      await tester.tap(finder, buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    /// Chooses the open menu's row labelled [label]; it runs after the row's blink.
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    /// The link's text spans.
    List<InlineSpan> spansOf(WidgetTester tester, Finder finder) =>
        (tester.widget<Text>(find.descendant(of: finder, matching: find.byType(Text)).first).textSpan! as TextSpan)
            .children!;

    testWidgets('a dotted underline and no jump; a click selects and reveals the parent (goTo)', (tester) async {
      await pump(tester);
      final ZsColors colors = ZsColors.of(tester.element(link));
      final TextStyle style = tester
          .widget<Text>(find.descendant(of: link, matching: find.byType(Text)).first)
          .textSpan!
          .style!;
      expect(
        (style.decoration, style.decorationStyle, style.decorationColor, style.color),
        (
          TextDecoration.underline,
          TextDecorationStyle.dotted,
          colors.textFaint.withValues(alpha: colors.textFaint.a * .7),
          colors.textMuted,
        ),
      );
      expect(style.decorationThickness, 2, reason: "dots of the font's own thickness cannot be seen on macOS");
      expect(find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.parent), findsNothing, reason: 'no jump');
      expect(
        tester.getSemantics(link),
        isSemantics(
          label: 'Parent gggggggg, about $_merge. Press to select it.',
          isButton: true,
          isFocusable: true,
        ),
      );
      await tester.tap(link);
      await tester.pump();
      await tester.pump();
      expect(graph.selected, _merge);
      expect(graph.reveal?.key, _merge);
      await unmount(tester);
    });

    testWidgets('↩ on the link selects the parent', (tester) async {
      await pump(tester);
      Focus.of(tester.element(find.descendant(of: link, matching: find.byType(Text)).first)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(graph.selected, _merge);
      await unmount(tester);
    });

    testWidgets('Space on the link selects the parent', (tester) async {
      await pump(tester);
      Focus.of(tester.element(find.descendant(of: link, matching: find.byType(Text)).first)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(graph.selected, _merge);
      await unmount(tester);
    });

    testWidgets('a parent whose subject is empty is read "no description"', (tester) async {
      source
        ..contentRespond = ((_, ids) => <String, GraphCommitContent>{
          for (final String id in ids) id: const GraphCommitContent(subject: ''),
        })
        ..respond = ((_) => _layout('op${details.ops}', unloaded: <String>{_merge}));
      await pump(tester);
      await tester.pump();
      expect(
        tester.getSemantics(link),
        isSemantics(label: 'Parent gggggggg, no description. Press to select it.', isButton: true, isFocusable: true),
      );
      await unmount(tester);
    });

    testWidgets("VoiceOver gets the age in the graph card's words from the peek, which shows the short age", (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pump(tester);
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.descendant(of: peek, matching: find.text('1h')), findsOneWidget);
      final String spoken = spokenIn(tester, peek).join('\n');
      expect(spoken, contains('1 hour ago'));
      expect(spoken, isNot(contains('1h')));
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('after Select parent in the peek, the next parent link opens its peek again', (tester) async {
      await pump(tester);
      final TestGesture mouse = await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await mouse.moveTo(tester.getCenter(selectButton));
      await tester.pump();
      await tester.tap(selectButton);
      await tester.pump();
      await tester.pump();
      expect(graph.selected, _merge);
      expect(peek, findsNothing);
      await mouse.moveTo(tester.getCenter(link));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 460));
      await tester.pump(const Duration(milliseconds: 200));
      expect(peek, findsOneWidget, reason: "the merge's first parent");
      expect(find.descendant(of: peek, matching: find.text('about $_left')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('back on the id while the peek fades out: it stays', (tester) async {
      await pump(tester);
      final TestGesture mouse = await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await mouse.moveTo(const Offset(4, 4));
      // Frame by frame: past the 150 ms close and into the 120 ms fade.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(peek, findsOneWidget, reason: 'fading out, not gone');
      expect(
        tester
            .widget<FadeTransition>(find.ancestor(of: peek, matching: find.byType(FadeTransition)).first)
            .opacity
            .value,
        lessThan(1),
      );
      await mouse.moveTo(tester.getCenter(link));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(peek, findsOneWidget);
      final FadeTransition fade = tester.widget<FadeTransition>(
        find.ancestor(of: peek, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1);
      await unmount(tester);
    });

    testWidgets('reduce motion: the peek shows without its fade', (tester) async {
      await pump(tester, appearance: const ZsAppearance(reduceMotion: true));
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 460));
      await tester.pump();
      expect(peek, findsOneWidget);
      final FadeTransition fade = tester.widget<FadeTransition>(
        find.ancestor(of: peek, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1, reason: 'at full opacity on the first frame it shows');
      await unmount(tester);
    });

    testWidgets('resting 450 ms opens the peek: subject, meta, distance, Select parent at the right end and no Copy '
        'change id; moving into it keeps it; leaving both closes it after 150 ms', (tester) async {
      await pump(tester);
      final TestGesture mouse = await rest(tester, link);
      final ZsColors colors = ZsColors.of(tester.element(link));
      expect(
        tester
            .widget<Text>(find.descendant(of: link, matching: find.byType(Text)).first)
            .textSpan!
            .style!
            .decorationColor,
        colors.accent,
        reason: 'hovered: the solid accent underline',
      );
      await tester.pump(const Duration(milliseconds: 440));
      expect(peek, findsNothing);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 200));
      expect(peek, findsOneWidget);
      expect(find.descendant(of: peek, matching: find.text('about $_merge')), findsOneWidget);
      expect(
        find.descendant(of: peek, matching: find.text('less than a minute earlier · right below')),
        findsOneWidget,
        reason: 'the same timestamps, the next card',
      );
      expect(find.descendant(of: peek, matching: find.text('Copy change ID')), findsNothing);
      expect(tester.getRect(selectButton).right, closeTo(tester.getRect(peek).right - 14, 1));
      expect(tester.getRect(selectButton).bottom, closeTo(tester.getRect(peek).bottom - 10, 1));
      expect(tester.widget<GraphPeek>(peek).descLines, 2);
      // Below the id, its right edge 14 px right of the id's right edge (the window allows it here).
      final Rect id = tester.getRect(link);
      final Rect card = tester.getRect(peek);
      expect(card.top, closeTo(id.bottom + 8, 1));
      expect(card.right, closeTo(id.right + 14, 1));

      await mouse.moveTo(tester.getCenter(peek));
      await tester.pump(const Duration(milliseconds: 400));
      expect(peek, findsOneWidget, reason: 'the pointer is on the peek');
      final TextStyle lit = tester
          .widget<Text>(find.descendant(of: link, matching: find.byType(Text)).first)
          .textSpan!
          .style!;
      expect(
        (lit.decorationStyle, lit.decorationColor, lit.color),
        (TextDecorationStyle.solid, colors.accent, colors.text),
        reason: 'the peek is open: the link stays lit',
      );
      await mouse.moveTo(const Offset(4, 4));
      await tester.pump(const Duration(milliseconds: 140));
      expect(peek, findsOneWidget, reason: 'not yet 150 ms');
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 300));
      expect(peek, findsNothing);
      await unmount(tester);
    });

    testWidgets('Tab onto the link opens the peek after 450 ms; Tab reaches the change id, the commit id and Select '
        'parent; ↩ and Space copy an id and the peek stays; Esc closes it', (tester) async {
      final copied = <String>[];
      answerClipboard(tester, copied.add);
      source.respond = (_) => _layout('op${details.ops}', commitPrefix: 3);
      await pump(tester);
      final FocusNode id = Focus.of(tester.element(find.descendant(of: link, matching: find.byType(Text)).first))
        ..requestFocus();
      await tester.pump();
      await tester.pump(); // the core's focus-visible state lands a frame after the focus
      final ZsColors colors = ZsColors.of(tester.element(link));
      final TextStyle focused = tester
          .widget<Text>(find.descendant(of: link, matching: find.byType(Text)).first)
          .textSpan!
          .style!;
      expect(
        (focused.decorationStyle, focused.decorationColor, focused.color),
        (TextDecorationStyle.solid, colors.accent, colors.text),
        reason: 'keyboard-focused: the link is lit',
      );
      await tester.pump(const Duration(milliseconds: 460));
      await tester.pump(const Duration(milliseconds: 200));
      expect(peek, findsOneWidget);
      expect(await tabWalk(tester, 1), <String>['peek-change-id']);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(await tabWalk(tester, 1), <String>['peek-commit-id']);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(copied, <String>[_merge, 'c$_merge']);
      expect((peek.evaluate().length, graph.selected), (1, _mutable), reason: 'a copy neither closes it nor selects');
      expect(await tabWalk(tester, 1), <String>['inspector-parent-0-select']);
      await tester.pump(const Duration(seconds: 1));
      expect(peek, findsOneWidget, reason: 'focus in the peek keeps it');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(peek, findsNothing);
      expect(id.hasPrimaryFocus, isTrue, reason: 'Esc gives focus back to the id');
      expect(graph.selected, _mutable, reason: "the peek's Esc does not reach the inspector");
      await tester.pump(const Duration(seconds: 1));
      expect(peek, findsNothing, reason: 'stays closed while focus stays');
      await unmount(tester);
    });

    testWidgets('in the peek a click on an id copies it whole; VoiceOver reads both ids; Select parent selects it', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      source.respond = (_) => _layout('op${details.ops}', commitPrefix: 3);
      await pump(tester);
      final TestGesture mouse = await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));
      for (final (String identifier, String label) in const <(String, String)>[
        ('peek-change-id', 'gggggggg'),
        ('peek-commit-id', 'c$_merge'),
      ]) {
        expect(
          tester.getSemantics(find.bySemanticsIdentifier(identifier)),
          isSemantics(label: label, hint: 'Copies the full ID', isButton: true, isFocusable: true),
        );
      }
      semantics.dispose();
      expect(paintedMarks(tester, of: peekIds['jj']).first, '*gg*gggggg');
      expect(paintedMarks(tester, of: peekIds['git']).first, '*cgg*ggggg');
      await checkPeekIds(tester, mouse, change: _merge, commit: 'c$_merge');
      await tester.tap(selectButton);
      await tester.pump();
      await tester.pump();
      expect(graph.selected, _merge);
      expect(peek, findsNothing, reason: 'Select closes the peek');
      await unmount(tester);
    });

    testWidgets('a refused copy in the peek: the popover with the whole id outlives the peek until Esc', (
      tester,
    ) async {
      source.respond = (_) => _layout('op${details.ops}', commitPrefix: 3);
      await pump(tester);
      final TestGesture mouse = await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));
      Focus.of(tester.element(find.text('about $_mutable'))).requestFocus();
      await tester.pump();
      await checkRefusedPeekCopy(tester, mouse, commit: 'c$_merge');
      await unmount(tester);
    });

    testWidgets('a copy refused to the keyboard: Esc in the popover gives the focus back to the id in the open peek', (
      tester,
    ) async {
      refuseClipboard(tester);
      source.respond = (_) => _layout('op${details.ops}', commitPrefix: 3);
      await pump(tester);
      final TestGesture mouse = await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await mouse.moveTo(tester.getRect(peek).topCenter + const Offset(0, 20));
      await tester.pump();
      Focus.of(tester.element(find.descendant(of: link, matching: find.byType(Text)).first)).requestFocus();
      await tester.pump();
      expect(await tabWalk(tester, 1), <String>['peek-change-id']);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      final Finder popover = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.identifier == 'peek-change-id-popover',
      );
      expect(find.descendant(of: popover, matching: find.text(_merge)), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(peek, findsOneWidget, reason: 'a refused copy does not close it; the pointer is on it');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect((popover.evaluate().length, peek.evaluate().length), (0, 1), reason: 'Esc closes the popover alone');
      expect(focusedIdentifier(), 'peek-change-id');
      await unmount(tester);
    });

    testWidgets('a right-click offers Copy change ID and Select parent and closes the peek; no peek opens meanwhile', (
      tester,
    ) async {
      final copiedTexts = <String>[];
      clipboard(tester, copiedTexts.add);
      addTearDown(() => clipboard(tester, null));
      await pump(tester);
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      expect(peek, findsOneWidget);
      await rightClick(tester, link);
      expect(peek, findsNothing, reason: 'the menu closes the peek');
      expect(find.text('Copy change ID'), findsOneWidget);
      expect(find.text('Select parent'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(peek, findsNothing, reason: 'none opens while the menu is up');
      await choose(tester, 'Copy change ID');
      expect(copiedTexts, <String>[_merge]);
      await rightClick(tester, link);
      await choose(tester, 'Select parent');
      expect(graph.selected, _merge);
      await unmount(tester);
    });

    for (final (String name, List<LogicalKeyboardKey> keys) in const <(String, List<LogicalKeyboardKey>)>[
      ('the context-menu key', <LogicalKeyboardKey>[LogicalKeyboardKey.contextMenu]),
      ('⇧F10', <LogicalKeyboardKey>[LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.f10]),
    ]) {
      testWidgets('$name on the link opens its menu below it and closes the peek, a held key once; Esc gives the focus '
          'back', (tester) async {
        await pump(tester);
        final FocusNode id = Focus.of(tester.element(find.descendant(of: link, matching: find.byType(Text)).first))
          ..requestFocus();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 200));
        expect(peek, findsOneWidget);

        for (final key in keys) {
          await tester.sendKeyDownEvent(key);
        }
        for (final LogicalKeyboardKey key in keys.reversed) {
          await tester.sendKeyUpEvent(key);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Copy change ID'), findsOneWidget);
        expect(find.text('Select parent'), findsOneWidget, reason: "the menu's row alone: the peek and its button go");
        expect(tester.getTopLeft(find.text('Copy change ID')).dy, greaterThan(tester.getRect(link).bottom));
        expect(peek, findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Copy change ID'), findsNothing);
        expect(id.hasPrimaryFocus, isTrue);
        expect(graph.selected, _mutable);

        for (final key in keys) {
          await tester.sendKeyDownEvent(key);
        }
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.sendKeyRepeatEvent(keys.last);
        await tester.pump();
        expect(find.text('Copy change ID'), findsNothing, reason: 'the key still held does not bring the menu back');
        for (final LogicalKeyboardKey key in keys.reversed) {
          await tester.sendKeyUpEvent(key);
        }
        await unmount(tester);
      });
    }

    testWidgets('VoiceOver\'s "Show menu" on the link opens its menu: Copy change ID and Select parent', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('Copy change ID'), findsNothing);
      _showMenuByVoiceOver(tester, link);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Copy change ID'), findsOneWidget);
      expect(find.text('Select parent'), findsOneWidget);
      expect(graph.selected, _mutable, reason: 'the menu alone selects no parent');
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('⌃↩ on the link is left unhandled and selects no parent', (tester) async {
      await pump(tester);
      Focus.of(tester.element(find.descendant(of: link, matching: find.byType(Text)).first)).requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(handled, isFalse);
      expect(graph.selected, _mutable);
      expect(find.text('Copy change ID'), findsNothing);
      await unmount(tester);
    });

    testWidgets('no peek opens while the graph drags', (tester) async {
      await pump(tester);
      graph.drag.start(const GraphBookmarkDrag('main'), Offset.zero);
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 600));
      expect(peek, findsNothing);
      graph.drag.cancel();
      await unmount(tester);
    });

    testWidgets('a drag that starts while the peek is open closes it', (tester) async {
      await pump(tester);
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      expect(peek, findsOneWidget);
      graph.drag.start(const GraphBookmarkDrag('main'), Offset.zero);
      await tester.pump();
      expect(peek, findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
      expect(peek, findsNothing, reason: 'none opens again while the drag lasts');
      graph.drag.cancel();
      await unmount(tester);
    });

    testWidgets("an unloaded parent's content is fetched on its own, beside the page queue", (tester) async {
      source
        ..holdContent = true
        ..respond = ((_) => _layout('op${details.ops}', unloaded: <String>{_merge}));
      await pump(tester);
      expect(source.contentRequests.single.commitIds, <String>['c$_merge']);
      expect(
        tester.getSemantics(link),
        isSemantics(label: 'Parent gggggggg. Press to select it.', isButton: true, isFocusable: true),
      );
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: peek, matching: find.byKey(const ValueKey<String>('peek-skeleton'))), findsOneWidget);
      source.heldContent.single.complete(<String, GraphCommitContent>{
        'c$_merge': const GraphCommitContent(subject: 'The merge', description: 'The merge\n\nWhy it was merged.\n'),
      });
      await tester.pump();
      await tester.pump();
      expect(find.descendant(of: peek, matching: find.text('The merge')), findsOneWidget);
      expect(find.descendant(of: peek, matching: find.text('Why it was merged.')), findsOneWidget);
      expect(
        tester.getSemantics(link),
        isSemantics(label: 'Parent gggggggg, The merge. Press to select it.', isButton: true, isFocusable: true),
      );
      await unmount(tester);
    });

    testWidgets('a parent outside the layout: plain text, the reason as tooltip, no peek; '
        'a right-click offers only Copy change ID', (tester) async {
      const outside = 'zzzzzzzzzzzzzzzz';
      details.parents[_mutable] = <(String, String)>[(outside, 'c$outside')];
      details.offsets['c$outside'] = 3;
      final copiedTexts = <String>[];
      clipboard(tester, copiedTexts.add);
      addTearDown(() => clipboard(tester, null));
      await pump(tester);
      final Finder plain = find.byKey(const ValueKey<String>('inspector-parent-0'));
      expect(paintedMarks(tester, of: plain), <String>['*z*zzzzzzz*/3*'], reason: 'cut to 8');
      expect(link, findsNothing, reason: 'no link');
      expect(
        tester.widget<ZsTooltip>(find.ancestor(of: plain, matching: find.byType(ZsTooltip)).first).message,
        'Parent zzzzzzzz/3 is not in the shown graph',
      );
      await rest(tester, plain);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(
        paintedMarks(tester, of: find.byType(ZsTooltipBubble)),
        contains('Parent *z*zzzzzzz*/3* is not in the shown graph'),
      );
      expect(peek, findsNothing);
      await rightClick(tester, plain);
      expect(find.text('Select parent'), findsNothing);
      await choose(tester, 'Copy change ID');
      expect(copiedTexts, <String>['$outside/3']);
      await unmount(tester);
    });

    testWidgets("a hidden card (keyed by its commit id) above an indirect edge: no parent until jj's show answers, "
        'then its own parent, not in the shown graph', (tester) async {
      details.hold = true;
      await pump(tester, select: _hid);
      final Finder parent = find.byKey(const ValueKey<String>('inspector-parent-0'));
      expect(parent, findsNothing, reason: 'the card across the indirect edge is no parent');
      expect(link, findsNothing);
      details.held.single.$2.complete(details.entryOf(_hid));
      await tester.pump();
      await tester.pump();
      expect(paintedMarks(tester, of: parent), <String>['*x*xxxxxxx']);
      expect(link, findsNothing, reason: 'the divergent card behind the edge is not its parent');
      expect(
        tester.widget<ZsTooltip>(find.ancestor(of: parent, matching: find.byType(ZsTooltip)).first).message,
        'Parent xxxxxxxx is not in the shown graph',
      );
      await unmount(tester);
    });

    testWidgets("a hidden parent whose change has another, shown commit: plain text, not that commit's link", (
      tester,
    ) async {
      // The hidden card's parent: an older commit of p's change; p's card shows its newer commit `c<p>`.
      const older = 'b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0';
      details.parents[_hid] = <(String, String)>[(_left, older)];
      details.offsets[older] = 1;
      await pump(tester, select: _hid);
      final Finder plain = find.byKey(const ValueKey<String>('inspector-parent-0'));
      expect(link, findsNothing, reason: "p's card is another commit");
      expect(paintedMarks(tester, of: plain), <String>['*p*ppppppp*/1*']);
      expect(
        tester.widget<ZsTooltip>(find.ancestor(of: plain, matching: find.byType(ZsTooltip)).first).message,
        'Parent pppppppp/1 is not in the shown graph',
      );
      await unmount(tester);
    });

    testWidgets('a merge of two commits of one divergent change, one shown, one hidden: the shown one links its '
        'card, the hidden one is plain text', (tester) async {
      // The divergent change v: its shown commit is the card keyed by its commit id [_div].
      final String v = _commitKeyed[_div]!;
      const other = 'b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1';
      details.parents[_mutable] = <(String, String)>[(v, _div), (v, other)];
      details.offsets[other] = 0;
      await pump(tester);
      expect(tester.widget<ZsControlCore>(link).onActivate, isNotNull, reason: 'the shown commit links its card');
      expect(_id('inspector-parent-1'), findsNothing, reason: 'the hidden commit is no link');
      final Finder plain = find.byKey(const ValueKey<String>('inspector-parent-1'));
      expect(paintedMarks(tester, of: plain), <String>['*v*vvvvvvv*/0*']);
      expect(
        tester.widget<ZsTooltip>(find.ancestor(of: plain, matching: find.byType(ZsTooltip)).first).message,
        'Parent vvvvvvvv/0 is not in the shown graph',
      );
      await unmount(tester);
    });

    testWidgets('a parent outside the layout is a Tab stop whose menu opens from the context-menu key, ⇧F10 and '
        'VoiceOver', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      details.parents[_mutable] = <(String, String)>[('zzzzzzzzzzzzzzzz', 'czzzzzzzzzzzzzzzz')];
      await pump(tester);
      final Finder plain = find.byKey(const ValueKey<String>('inspector-parent-0'));
      await _tabTo(tester, plain);
      await _menuFromKeyboardAndVoiceOver(tester, plain, 'Copy change ID');
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('a divergent parent links its card with the change id and /n its card shows, and copies it whole', (
      tester,
    ) async {
      final copiedTexts = <String>[];
      clipboard(tester, copiedTexts.add);
      addTearDown(() => clipboard(tester, null));
      // The divergent card [_div] is keyed by its commit id; `jj show` names the parent by its change id as well.
      details.parents[_mutable] = <(String, String)>[(_commitKeyed[_div]!, _div)];
      await pump(tester);
      expect(link, findsOneWidget);
      expect(paintedMarks(tester, of: link), <String>['*v*vvvvvvv*/1*']);
      expect(
        tester.getSemantics(link),
        isSemantics(label: 'Parent vvvvvvvv/1, about $_div. Press to select it.', isButton: true),
      );
      await rightClick(tester, link);
      await choose(tester, 'Copy change ID');
      final TestGesture mouse = await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      await clickAt(tester, mouse, tester.getCenter(peekIds['jj']!));
      expect(copiedTexts, <String>['vvvvvvvvvvvv/1', 'vvvvvvvvvvvv/1'], reason: 'the menu, then the peek');
      await tester.pump(const Duration(seconds: 2));
      await unmount(tester);
    });

    testWidgets('a merge: each parent is its own link with its own peek', (tester) async {
      await pump(tester, select: _merge);
      final TestGesture mouse = await rest(tester, _id('inspector-parent-1'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(peek, findsOneWidget);
      expect(find.descendant(of: peek, matching: find.text('about $_right')), findsOneWidget);
      await mouse.moveTo(const Offset(4, 4));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 300));
      expect(peek, findsNothing);
      await mouse.moveTo(tester.getCenter(link));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(peek, findsOneWidget);
      expect(find.descendant(of: peek, matching: find.text('about $_left')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('without room below the id the peek opens above it, inside the window', (tester) async {
      await pump(tester, top: 620);
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      expect(peek, findsOneWidget);
      final Rect id = tester.getRect(link);
      final Rect card = tester.getRect(peek);
      expect(card.bottom, closeTo(id.top - 8, 1), reason: 'above the id, across the bridge');
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(shellWindow.width - 8));
      await unmount(tester);
    });

    testWidgets("while stale the link follows the layout's parent", (tester) async {
      await pump(tester);
      details.parents[_mutable] = <(String, String)>[('not-what-the-layout-says', 'not-what-the-layout-has')];
      source.respond = (_) => throw staleError('stale');
      await reload(tester);
      expect(graph.stale, isNotNull);
      expect(spansOf(tester, link).whereType<TextSpan>().map((s) => s.text).join(), 'gggggggg');
      await unmount(tester);
    });

    testWidgets("after a rewrite, until jj's show answers again, the link follows the layout's parent", (tester) async {
      await pump(tester);
      expect(link, findsOneWidget);
      // An operation rewrites every commit; the new show is held, so the entry on screen names the old commits.
      details.hold = true;
      _commit = 'd';
      await reload(tester);
      expect(details.held, hasLength(1), reason: 'the re-read is pending');
      expect(link, findsOneWidget, reason: "the old entry's parent commit is gone; the layout's parent still links");
      expect(spansOf(tester, link).whereType<TextSpan>().map((s) => s.text).join(), 'gggggggg');
      details.held.single.$2.complete(details.entryOf(_mutable));
      await tester.pump();
      await tester.pump();
      expect(link, findsOneWidget, reason: "the new entry's parent commit is on screen");
      await unmount(tester);
    });

    testWidgets('a parent folded into a stack: a link whose click opens the stack; its distance counts from the '
        'stack card', (tester) async {
      source.respond = (_) => hugeStackLayout(4);
      // The harness reads `show` by the key's tail; hugeStackLayout's commit ids are its keys.
      details.descriptions['ead'] = 'head\n';
      details.parents['ead'] = <(String, String)>[('m2', 'm2')];
      details.descriptions['2'] = 'm2\n';
      details.parents['2'] = <(String, String)>[('m1', 'm1')];
      await pump(tester, select: 'head');
      await rest(tester, link);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: peek, matching: find.textContaining('right below')), findsOneWidget);
      await tester.tap(link);
      await tester.pump();
      expect(graph.selected, 'm2');
      expect(source.requests.last.keepOpenKeys, contains('m2'));
      await unmount(tester);
    });
  });

  testWidgets('Story 10.10: a local chip drags its bookmark; a remote chip does not', (tester) async {
    await pump(tester);
    Future<void> drag(String text) async {
      final TestGesture mouse = await tester.startGesture(
        tester.getCenter(find.text(text)),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(30, 0));
      await tester.pump();
      await mouse.moveBy(const Offset(30, 0));
      await tester.pump();
      await mouse.up();
      await tester.pump();
    }

    await drag('main@origin');
    final GraphDragPayload? payloadOfRemote = graph.drag.payload;
    expect(payloadOfRemote, isNull);
    final TestGesture mouse = await tester.startGesture(
      tester.getCenter(find.text('main')),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(30, 0));
    await tester.pump();
    final GraphDragPayload? payloadWhileDragging = graph.drag.payload;
    expect(payloadWhileDragging, isA<GraphBookmarkDrag>().having((p) => p.name, 'name', 'main'));
    await mouse.up();
    await tester.pump();
    final GraphDragPayload? payloadOnRelease = graph.drag.payload;
    expect(payloadOnRelease, isNull, reason: 'a release on nothing cancels');
    await unmount(tester);
  });

  testWidgets("the chips and the files: a local bookmark's built state, remote, the count, a rename, ↑ ↓ show the next "
      'file', (tester) async {
    await pump(tester);
    expect(find.text('main'), findsOneWidget);
    expect(find.text('✓'), findsOneWidget);
    expect(find.text('local'), findsOneWidget);
    expect(find.text('main@origin'), findsOneWidget);
    expect(find.text('remote'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey<String>('inspector-files-meta'))).data, '2');
    // Story 10.39: a rename shows its new name first, its folder after it, `old → new` as the tooltip.
    // Story 10.42: the quiet word "from old.dart" follows the name (same folder: the old name only).
    final Finder newRow = _fileRow('src/new.dart');
    final Finder aRow = _fileRow('src/a.dart');
    final Finder name = find.descendant(of: newRow, matching: find.textContaining('new.dart'));
    final Finder folder = find.descendant(of: newRow, matching: find.text('src/'));
    expect(name, findsOneWidget);
    final Text nameText = tester.widget<Text>(name);
    expect(nameText.textSpan!.toPlainText(), endsWith('from old.dart'));
    expect(folder, findsOneWidget);
    expect(
      tester
          .widget<InspectorCutTooltip>(find.descendant(of: newRow, matching: find.byType(InspectorCutTooltip)))
          .message,
      'src/old.dart → src/new.dart',
    );
    expect(
      find.descendant(
        of: newRow,
        matching: find.byWidgetPredicate((w) => w is ZsTooltip && w.message == 'src/old.dart → src/new.dart'),
      ),
      findsNothing,
      reason: 'Story 11.32: the whole name shows, so no tooltip',
    );
    final ZsColors colors = ZsColors.of(tester.element(aRow));
    expect(
      nameText.style!.color,
      colors.text,
      reason: 'the name in --text',
    );
    expect(
      tester.widget<Text>(folder).style!.color,
      colors.textFaint,
      reason: 'the folder in --text-faint',
    );
    bool current(String path) => tester.widget<InspectorFileRow>(_fileRow(path)).focused;
    final bool newFirst = current('src/new.dart');
    expect(newFirst, isFalse);
    await tester.tap(aRow);
    await tester.pump();
    final bool aClicked = current('src/a.dart');
    expect(aClicked, isTrue, reason: 'the clicked row is focused');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    final bool newAfterDown = current('src/new.dart');
    expect(newAfterDown, isTrue, reason: 'the current row');
    expect(inspector.focusedPath, 'src/new.dart', reason: '↓ shows the next file at once (Finder)');
    expect(details.focusReads.last.$2, <String>['src/new.dart']);
    final int reads = details.focusReads.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(inspector.focusedPath, 'src/new.dart', reason: '↩ keeps the current row');
    expect(details.focusReads.length, reads, reason: 'no harm: nothing new to read');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final bool aAfterUp = current('src/a.dart');
    expect(aAfterUp, isTrue);
    expect(inspector.focusedPath, 'src/a.dart');
    await unmount(tester);
  });

  testWidgets('Save sends "S\\n\\nD\\n" once as the CLI\'s -m paragraphs; unchanged sends nothing', (tester) async {
    // A unique prefix longer than 8: the short id differs from both the key and an 8-character cut of it.
    source.respond = (_) => _layout('op${details.ops}', mutablePrefix: 10);
    await pump(tester);
    await openForm(tester);
    expect(find.byType(ZsTextField), findsNWidgets(2), reason: 'only Zs controls');
    expect(_button('inspector-edit'), findsNothing, reason: 'the action row hides while the form is open');
    final Finder summary = _id('inspector-summary');
    final Finder editable = find.byType(EditableText);
    final Finder save = _button('inspector-save');
    await tester.enterText(find.descendant(of: summary, matching: editable), 'S');
    await tester.enterText(find.descendant(of: _id('inspector-details'), matching: editable), 'D');
    await tester.pump();
    expect(
      find.text('jj describe mmmmmmmmmm -m S -m D'),
      findsOneWidget,
      reason: 'the footer shows the command, by the short id as the header',
    );
    expect(_tooltipOf(tester, 'inspector-save'), (
      'Sets this change’s description (Git: commit --amend).',
      'jj describe mmmmmmmmmm -m S -m D',
    ));
    await tester.tap(save);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final describe = actions.ran.single as GraphDescribe;
    expect(describe.description, 'S\n\nD\n');
    expect(describe.command, 'jj describe $_mutable -m S -m D');
    expect(summary, findsNothing, reason: 'the form closed');
    expect(find.text('S'), findsOneWidget, reason: 'the title shows the new description');
    expect(find.text('D'), findsOneWidget);

    await openForm(tester);
    await tester.tap(save);
    await tester.pump();
    await tester.pump();
    expect(actions.ran, hasLength(1), reason: 'the unchanged text sends nothing');
    expect(summary, findsNothing);
    await unmount(tester);
  });

  testWidgets('busy while the describe form is open: Save is disabled with the reason and ⌘↩ saves nothing', (
    tester,
  ) async {
    await pump(tester);
    await openForm(tester);
    await tester.enterText(
      find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText)),
      'S',
    );
    await tester.pump();
    actions.hold = Completer<void>();
    unawaited(graph.run(const GraphEdit(_mutable)));
    await tester.pump();
    final ZsButton save = tester.widget<ZsButton>(_button('inspector-save'));
    expect(save.onPressed, isNull);
    expect(save.disabledReason, isNotNull);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(actions.ran.whereType<GraphDescribe>(), isEmpty, reason: '⌘↩ saves nothing while busy');
    actions.hold!.complete();
    await tester.pump();
    await tester.pump();
    await unmount(tester);
  });

  testWidgets('summary only saves "S\\n"; ↩ in Summary saves', (tester) async {
    await pump(tester);
    await openForm(tester);
    final Finder editable = find.byType(EditableText);
    final Finder summary = find.descendant(of: _id('inspector-summary'), matching: editable);
    await tester.enterText(find.descendant(of: _id('inspector-details'), matching: editable), '');
    await tester.enterText(summary, 'S');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump();
    expect((actions.ran.single as GraphDescribe).description, 'S\n');
    await unmount(tester);
  });

  testWidgets('↩ on a focused Cancel saves the describe form, not cancels it', (tester) async {
    await pump(tester);
    await openForm(tester);
    final Finder editable = find.byType(EditableText);
    await tester.enterText(find.descendant(of: _id('inspector-details'), matching: editable), '');
    await tester.enterText(find.descendant(of: _id('inspector-summary'), matching: editable), 'S');
    await tester.pump();
    await tabTo(tester, 'inspector-cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect((actions.ran.single as GraphDescribe).description, 'S\n');
    await unmount(tester);
  });

  testWidgets('↩ on a focused Cancel while Save is blocked does nothing; the form stays', (tester) async {
    await pump(tester);
    await openForm(tester);
    await tester.enterText(find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText)), 'S');
    await tester.pump();
    actions.hold = Completer<void>();
    unawaited(graph.run(const GraphEdit(_mutable)));
    await tester.pump();
    await tabTo(tester, 'inspector-cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(actions.ran.whereType<GraphDescribe>(), isEmpty);
    expect(_id('inspector-summary'), findsOneWidget, reason: 'Cancel did not run');
    actions.hold!.complete();
    await tester.pump();
    await tester.pump();
    await unmount(tester);
  });

  testWidgets('↩ in Details is left to the field (a new line) and saves nothing', (tester) async {
    await pump(tester);
    await openForm(tester);
    final Finder field = find.descendant(of: _id('inspector-details'), matching: find.byType(EditableText));
    await tester.enterText(field, 'D');
    await tester.pump();
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
    await tester.pump();
    expect(actions.ran.whereType<GraphDescribe>(), isEmpty);
    await unmount(tester);
  });

  testWidgets('⌘↩ in Details saves the describe form', (tester) async {
    await pump(tester);
    await openForm(tester);
    final Finder editable = find.byType(EditableText);
    await tester.enterText(find.descendant(of: _id('inspector-summary'), matching: editable), 'S');
    await tester.enterText(find.descendant(of: _id('inspector-details'), matching: editable), 'D');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    await tester.pump();
    expect((actions.ran.single as GraphDescribe).description, 'S\n\nD\n');
    await unmount(tester);
  });

  testWidgets('an undescribed change reads "Describe this change…"; its form starts empty with Summary focused', (
    tester,
  ) async {
    details.descriptions[_mutable] = '';
    await pump(tester);
    expect(find.text('Describe this change…'), findsOneWidget);
    await openForm(tester);
    final EditableText summary = tester.widget<EditableText>(
      find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText)),
    );
    expect(summary.controller.text, isEmpty);
    expect(summary.focusNode.hasFocus, isTrue);
    await unmount(tester);
  });

  testWidgets('a draft survives a selection change and comes back open', (tester) async {
    await pump(tester);
    await openForm(tester);
    final Finder summaryRow = _id('inspector-summary');
    final Finder summaryField = find.descendant(of: summaryRow, matching: find.byType(EditableText));
    await tester.enterText(
      summaryField,
      'draft',
    );
    graph.select(_at);
    await tester.pump();
    await tester.pump();
    expect(summaryRow, findsNothing);
    graph.select(_mutable);
    await tester.pump();
    await tester.pump();
    final EditableText summary = tester.widget<EditableText>(
      summaryField,
    );
    expect(summary.controller.text, 'draft');
    await unmount(tester);
  });

  group('Story 10.35: a form the selection leaves stays open only with a changed draft', () {
    Future<void> leaveAndReturn(WidgetTester tester, String? other) async {
      graph.select(other);
      await tester.pump();
      await tester.pump();
      graph.select(_mutable);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('untouched, then the selection clears: the title label comes back', (tester) async {
      await pump(tester);
      await openForm(tester);
      final Finder summary = _id('inspector-summary');
      expect(summary, findsOneWidget);
      await leaveAndReturn(tester, null);
      expect(summary, findsNothing);
      expect(_id('inspector-title'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('typed and reverted to the description: the title label comes back', (tester) async {
      await pump(tester);
      await openForm(tester);
      final Finder summary = find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText));
      await tester.enterText(summary, 'about ${_mutable}x');
      await tester.enterText(summary, 'about $_mutable');
      await leaveAndReturn(tester, _at);
      expect(_id('inspector-summary'), findsNothing);
      expect(_id('inspector-title'), findsOneWidget);
      await unmount(tester);
    });
  });

  testWidgets('Story 11.23: a stale untouched draft is dropped; a typed one stays with the "changed" hint', (
    tester,
  ) async {
    await pump(tester);
    final Finder summary = find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText));
    String shown() => tester.widget<EditableText>(summary).controller.text;
    const note = 'The description changed since you opened this.';
    final Finder noteText = find.text(note);

    await openForm(tester);
    await tester.enterText(summary, 'about $_mutable');
    inspector.closeForm(_mutable);
    details.descriptions[_mutable] = 'new\n';
    await reload(tester);
    await openForm(tester);
    final String shownUntouched = shown();
    expect(shownUntouched, 'new', reason: 'the draft still held the old prefill: the new description prefills');
    expect(noteText, findsNothing);
    expect(inspector.draftOf(_mutable), isNull);

    await tester.enterText(summary, 'my text');
    inspector.closeForm(_mutable);
    details.descriptions[_mutable] = 'newer\n';
    await reload(tester);
    await openForm(tester);
    final String shownTyped = shown();
    expect(shownTyped, 'my text', reason: 'a typed draft survives');
    expect(noteText, findsOneWidget);
    expect(inspector.describedMeanwhile(_mutable), isTrue);
    await unmount(tester);
  });

  group('the describe form and the composer follow the description', () {
    final Finder summary = find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText));
    final Finder hint = find.text('The description changed since you opened this.');
    String shown(WidgetTester tester, Finder field) => tester.widget<EditableText>(field).controller.text;

    testWidgets('an open, untouched describe form shows a newer description; Save sends nothing for it', (
      tester,
    ) async {
      await pump(tester);
      await openForm(tester);
      expect(shown(tester, summary), 'about $_mutable');
      details.descriptions[_mutable] = 'newer\n';
      await reload(tester);
      expect(shown(tester, summary), 'newer', reason: 'untouched: it follows');
      expect(hint, findsNothing);
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(actions.ran, isEmpty, reason: 'the shown description is the current one: nothing to write');
      await unmount(tester);
    });

    testWidgets('an edited describe form keeps its text under the callout; Load new puts the newest in', (
      tester,
    ) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      details.descriptions[_mutable] = 'newer\n';
      await reload(tester);
      expect(shown(tester, summary), 'my text', reason: 'edited: the text stays');
      expect(hint, findsOneWidget);
      final ZsCallout callout = tester.widget(find.ancestor(of: hint, matching: find.byType(ZsCallout)));
      expect(callout.arrow, isFalse, reason: 'inline, without the arrow');
      await tester.tap(_button('inspector-load-new'));
      await tester.pump();
      expect(shown(tester, summary), 'newer');
      expect(hint, findsNothing);
      expect(inspector.draftOf(_mutable), isNull, reason: 'the draft went');
      await unmount(tester);
    });

    testWidgets('a Save over a description changed unnoticed writes nothing and shows the hint; a second Save writes', (
      tester,
    ) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      // Someone described the change; the graph has not seen that operation yet.
      details.descriptions[_mutable] = 'theirs\n';
      details.ops++;
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(actions.ran, isEmpty, reason: 'the first Save writes nothing');
      expect(hint, findsOneWidget);
      expect(
        find.ancestor(
          of: hint,
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
        ),
        findsOneWidget,
        reason: 'VoiceOver announces why nothing was written',
      );
      expect(shown(tester, summary), 'my text');
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect((actions.ran.single as GraphDescribe).description, 'my text\n', reason: 'the second Save writes');
      await unmount(tester);
    });

    testWidgets('after a Save showed the hint, Load new puts in the description that Save found', (tester) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      // Someone described the change; no watcher event tells the graph.
      details.descriptions[_mutable] = 'theirs\n';
      details.ops++;
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(hint, findsOneWidget);
      await tester.tap(_button('inspector-load-new'));
      await tester.pump();
      await tester.pump();
      expect(shown(tester, summary), 'theirs', reason: 'Save loaded the operation it found');
      await unmount(tester);
    });

    testWidgets('a Save that changes nothing after the hint drops it: the form opens again without it', (tester) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      details.descriptions[_mutable] = 'theirs\n';
      details.ops++;
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(hint, findsOneWidget);
      await tester.enterText(summary, 'theirs');
      await tester.pump();
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(actions.ran, isEmpty, reason: 'the text equals the description');
      expect(inspector.describedMeanwhile(_mutable), isFalse, reason: 'no edit is left for the hint');
      await unmount(tester);
    });

    testWidgets('a draft typed back to its prefill after the hint goes, and the hint with it', (tester) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      details.descriptions[_mutable] = 'theirs\n';
      details.ops++;
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(hint, findsOneWidget);
      await tester.enterText(summary, 'about $_mutable');
      await tester.pump();
      // The next landed layout rebuilds the form: the old prefill is stale and goes.
      await reload(tester);
      expect(shown(tester, summary), 'theirs');
      expect(inspector.describedMeanwhile(_mutable), isFalse, reason: 'no edit is left for the hint');
      expect(hint, findsNothing);
      await unmount(tester);
    });

    testWidgets('a Save whose fresh read is refused writes nothing and reports the refusal as the describe', (
      tester,
    ) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      const refusal = ZanshinFfiException('jj.internal', 'the read failed');
      details.refuse = refusal;
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(actions.ran, isEmpty, reason: 'without the current description nothing is written');
      final GraphOutcome? outcome = graph.outcome.value;
      expect(outcome?.action, isA<GraphDescribe>());
      expect(outcome?.error, refusal);
      expect(shown(tester, summary), 'my text', reason: 'the form stays open with the text');
      await unmount(tester);
    });

    testWidgets('a Save whose description did not change writes at once', (tester) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect((actions.ran.single as GraphDescribe).description, 'my text\n');
      expect(details.shows, contains(_mutable), reason: 'Save read the description fresh first');
      await unmount(tester);
    });

    testWidgets('an untouched composer shows a newer description; an edited one keeps its text under the hint', (
      tester,
    ) async {
      final Finder composerSummary = find.descendant(
        of: _id('inspector-composer-summary'),
        matching: find.byType(EditableText),
      );
      details.files[_at] = const <FileChange>[FileChange(path: 'a.txt', kind: FileChangeKind.added)];
      details.fileDiffs[_at] = <FileDiff>[fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa')];
      details.descriptions[_at] = '';
      await pump(tester, select: _at);
      await tester.pump(const Duration(milliseconds: 300));
      expect(shown(tester, composerSummary), isEmpty);
      details.descriptions[_at] = 'wip\n';
      await reload(tester);
      expect(shown(tester, composerSummary), 'wip', reason: 'untouched: it follows');
      expect(hint, findsNothing);

      await tester.enterText(composerSummary, 'mine');
      await tester.pump();
      details.descriptions[_at] = 'wip 2\n';
      await reload(tester);
      expect(shown(tester, composerSummary), 'mine', reason: 'edited: the text stays');
      expect(hint, findsOneWidget);
      await tester.tap(_button('inspector-composer-load-new'));
      await tester.pump();
      expect(shown(tester, composerSummary), 'wip 2');
      expect(hint, findsNothing);
      expect(inspector.composerDraftOf(_at), isNull);
      await unmount(tester);
    });

    testWidgets('a composer draft typed back to its prefill is dropped when the description changes', (tester) async {
      final Finder composerSummary = find.descendant(
        of: _id('inspector-composer-summary'),
        matching: find.byType(EditableText),
      );
      details.files[_at] = const <FileChange>[FileChange(path: 'a.txt', kind: FileChangeKind.added)];
      details.fileDiffs[_at] = <FileDiff>[fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa')];
      details.descriptions[_at] = 'wip\n';
      await pump(tester, select: _at);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(composerSummary, 'wipx');
      await tester.pump();
      await tester.enterText(composerSummary, 'wip');
      await tester.pump();
      details.descriptions[_at] = 'wip 2\n';
      await reload(tester);
      expect(shown(tester, composerSummary), 'wip 2', reason: 'the draft said what the description said');
      expect(hint, findsNothing);
      expect(inspector.composerDraftOf(_at), isNull);
      await tester.tap(_part('inspector-composer-run'));
      await tester.pump();
      await tester.pump();
      expect((actions.ran.single as GraphCommit).message, <String>['wip 2']);
      await unmount(tester);
    });

    /// The composer of @ with one added file, its summary edited to `mine`; returns the summary field.
    Future<Finder> editComposer(WidgetTester tester) async {
      final Finder composerSummary = find.descendant(
        of: _id('inspector-composer-summary'),
        matching: find.byType(EditableText),
      );
      details.files[_at] = const <FileChange>[FileChange(path: 'a.txt', kind: FileChangeKind.added)];
      details.fileDiffs[_at] = <FileDiff>[fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa')];
      await pump(tester, select: _at);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(composerSummary, 'mine');
      await tester.pump();
      return composerSummary;
    }

    Future<void> runComposer(WidgetTester tester) async {
      await tester.tap(_part('inspector-composer-run'));
      await tester.pump();
      await tester.pump();
    }

    group('unsaved drafts', () {
      bool unsaved() => inspector.unsavedDrafts.value;

      Future<void> save(WidgetTester tester) async {
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        await tester.pump();
      }

      testWidgets('the describe form holds unsaved drafts from the first edit until typed back or a Save that writes', (
        tester,
      ) async {
        await pump(tester);
        await openForm(tester);
        expect(unsaved(), isFalse, reason: 'an open form alone is no edit');
        final String prefill = shown(tester, summary);

        await tester.enterText(summary, 'my text');
        await tester.pump();
        expect(unsaved(), isTrue, reason: 'the first edit');
        await tester.enterText(summary, prefill);
        await tester.pump();
        expect(unsaved(), isFalse, reason: 'typed back to the description');

        await tester.enterText(summary, 'my text');
        await tester.pump();
        await save(tester);
        expect(actions.ran.single, isA<GraphDescribe>());
        expect(unsaved(), isFalse, reason: 'saved');
        await unmount(tester);
      });

      testWidgets('a draft of a change no longer selected still counts as unsaved', (tester) async {
        await pump(tester);
        await openForm(tester);
        final String prefill = shown(tester, summary);
        await tester.enterText(summary, 'my text');
        await tester.pump();

        graph.select(_at);
        await tester.pump();
        await tester.pump();
        expect(unsaved(), isTrue, reason: "the other change's draft stays unsaved");
        // An edit of the selected change, typed back, leaves the other change's draft unsaved.
        await openForm(tester);
        final String atPrefill = shown(tester, summary);
        await tester.enterText(summary, 'x');
        await tester.pump();
        await tester.enterText(summary, atPrefill);
        await tester.pump();
        expect(unsaved(), isTrue, reason: 'the change no longer selected still holds its draft');

        graph.select(_mutable);
        await tester.pump();
        await tester.pump();
        expect(shown(tester, summary), 'my text', reason: 'the changed draft comes back open');
        await tester.enterText(summary, prefill);
        await tester.pump();
        expect(unsaved(), isFalse, reason: 'typed back to the description');
        await unmount(tester);
      });

      testWidgets(
        'a draft whose change turns immutable without an operation is not unsaved until the change is mutable '
        'again',
        (tester) async {
          await pump(tester);
          await openForm(tester);
          await tester.enterText(summary, 'my text');
          await tester.pump();

          for (final flags in const <int>[_imm, 0]) {
            source.respond = (_) => _layout('op${details.ops}', mutableFlags: flags);
            graph.configChanged();
            await tester.pump();
            await tester.pump();
            expect(graph.layout!.isImmutable(graph.layout!.indexOfKey(_mutable)!), flags == _imm);
            expect((inspector.unsavedDraftCount, unsaved()), flags == _imm ? (0, false) : (1, true));
            expect(summary, flags == _imm ? findsNothing : findsOneWidget);
          }
          expect(shown(tester, summary), 'my text');
          await unmount(tester);
        },
      );

      testWidgets('a refused Save keeps the unsaved draft; Load new drops it', (tester) async {
        actions.refuse = immutableError();
        await pump(tester);
        await openForm(tester);
        await tester.enterText(summary, 'my text');
        await tester.pump();
        await save(tester);
        expect(actions.ran.single, isA<GraphDescribe>());
        expect(unsaved(), isTrue, reason: 'refused: the draft stays');

        details.descriptions[_mutable] = 'newer\n';
        await reload(tester);
        expect(hint, findsOneWidget);
        await tester.tap(_button('inspector-load-new'));
        await tester.pump();
        expect(unsaved(), isFalse, reason: 'Load new');
        await unmount(tester);
      });

      testWidgets('the composer holds unsaved drafts from the first edit until typed back or a run that writes', (
        tester,
      ) async {
        final Finder composerSummary = await editComposer(tester);
        expect(unsaved(), isTrue, reason: 'the first edit');
        await tester.enterText(composerSummary, 'about $_at');
        await tester.pump();
        expect(unsaved(), isFalse, reason: 'typed back to the description');

        await tester.enterText(composerSummary, 'mine');
        await tester.pump();
        await runComposer(tester);
        expect(actions.ran.single, isA<GraphCommit>());
        expect(unsaved(), isFalse, reason: 'the run wrote');
        await unmount(tester);
      });

      testWidgets('a refused composer run keeps the unsaved draft; Load new drops it', (tester) async {
        actions.refuse = immutableError();
        await editComposer(tester);
        await runComposer(tester);
        expect(actions.ran.single, isA<GraphCommit>());
        expect(unsaved(), isTrue, reason: 'refused: the draft stays');

        details.descriptions[_at] = 'theirs\n';
        await reload(tester);
        expect(hint, findsOneWidget);
        await tester.tap(_button('inspector-composer-load-new'));
        await tester.pump();
        expect(unsaved(), isFalse, reason: 'Load new');
        await unmount(tester);
      });

      testWidgets(
        "a change's dropped drafts go with their form's open state and their hints, the other change's stay",
        (
          tester,
        ) async {
          final Finder composerSummary = await editComposer(tester);
          await openForm(tester);
          await tester.enterText(summary, 'my text');
          await tester.pump();
          expect(inspector.unsavedDraftCount, 2, reason: 'the form and the composer');
          graph.select(_mutable);
          await tester.pump();
          await tester.pump();
          await openForm(tester);
          await tester.enterText(summary, 'other');
          await tester.pump();
          expect(inspector.unsavedDraftCount, 3);
          graph.select(_at);
          details.descriptions[_at] = 'theirs\n';
          await reload(tester);
          expect(hint, findsWidgets);

          inspector.dropDrafts(<String>{_at});
          await tester.pump();
          expect(inspector.unsavedDraftCount, 1);
          expect(unsaved(), isTrue, reason: "the other change's draft");
          expect(summary, findsNothing, reason: 'the form is closed');
          expect(hint, findsNothing);
          expect(shown(tester, composerSummary), 'theirs');

          inspector.dropDrafts(<String>{_mutable});
          expect((inspector.unsavedDraftCount, unsaved()), (0, false));
          await unmount(tester);
        },
      );

      testWidgets(
        "a change's dropped draft takes the hints of its Save and run and the composer's held text with it",
        (tester) async {
          final Finder composerSummary = find.descendant(
            of: _id('inspector-composer-summary'),
            matching: find.byType(EditableText),
          );
          details.files[_at] = const <FileChange>[FileChange(path: 'a.txt', kind: FileChangeKind.added)];
          details.fileDiffs[_at] = <FileDiff>[
            fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa'),
          ];
          await pump(tester, select: _at);
          await tester.pump(const Duration(milliseconds: 300));
          // Someone described the change twice; each time the graph has not seen that operation yet.
          details.descriptions[_at] = 'theirs\n';
          details.ops++;
          await runComposer(tester);
          await openForm(tester);
          await tester.enterText(summary, 'my text');
          await tester.pump();
          details.descriptions[_at] = 'theirs, again\n';
          details.ops++;
          await save(tester);
          expect(shown(tester, composerSummary), 'about $_at', reason: 'the untouched composer holds its text');
          expect((inspector.describedMeanwhile(_at), inspector.composerDescribedMeanwhile(_at)), (true, true));

          inspector.dropDrafts(<String>{_at});
          expect((inspector.describedMeanwhile(_at), inspector.composerDescribedMeanwhile(_at)), (false, false));
          await tester.pump();
          expect(shown(tester, composerSummary), 'theirs, again');
          await unmount(tester);
        },
      );

      testWidgets('a line break typed after the details is no unsaved draft: Save has nothing to write', (
        tester,
      ) async {
        details.descriptions[_mutable] = 'title\n\nbody\n';
        await pump(tester);
        await openForm(tester);
        final Finder field = find.descendant(of: _id('inspector-details'), matching: find.byType(EditableText));
        await tester.enterText(field, 'body\n');
        await tester.pump();
        expect((inspector.unsavedDraftCount, unsaved()), (0, false));
        await tester.enterText(field, 'body\n\n');
        await tester.pump();
        expect((inspector.unsavedDraftCount, unsaved()), (1, true), reason: 'a second one would be written');
        await unmount(tester);
      });
    });

    testWidgets('a composer run over a description changed unnoticed writes nothing and shows the hint; a second '
        'run writes', (tester) async {
      final Finder composerSummary = await editComposer(tester);
      // Someone described the change; the graph has not seen that operation yet.
      details.descriptions[_at] = 'theirs\n';
      details.ops++;
      await runComposer(tester);
      expect(actions.ran, isEmpty, reason: 'the first run writes nothing');
      expect(hint, findsOneWidget);
      expect(shown(tester, composerSummary), 'mine');
      await runComposer(tester);
      expect((actions.ran.single as GraphCommit).message, <String>['mine'], reason: 'the second run writes');
      await unmount(tester);
    });

    testWidgets('after a composer run showed the hint, Load new puts in the description the run found', (tester) async {
      final Finder composerSummary = await editComposer(tester);
      details.descriptions[_at] = 'theirs\n';
      details.ops++;
      await runComposer(tester);
      expect(hint, findsOneWidget);
      await tester.tap(_button('inspector-composer-load-new'));
      await tester.pump();
      expect(shown(tester, composerSummary), 'theirs');
      expect(hint, findsNothing);
      expect(inspector.composerDescribedMeanwhile(_at), isFalse);
      await unmount(tester);
    });

    testWidgets('a composer draft typed back to its prefill after the run hint goes, and the hint with it', (
      tester,
    ) async {
      final Finder composerSummary = await editComposer(tester);
      details.descriptions[_at] = 'theirs\n';
      details.ops++;
      await runComposer(tester);
      expect(hint, findsOneWidget);
      await tester.enterText(composerSummary, 'about $_at');
      await tester.pump();
      await reload(tester);
      expect(shown(tester, composerSummary), 'theirs');
      expect(inspector.composerDescribedMeanwhile(_at), isFalse, reason: 'no edit is left for the hint');
      expect(hint, findsNothing);
      await unmount(tester);
    });

    testWidgets('a composer run whose description did not change writes at once, after a fresh read', (tester) async {
      await editComposer(tester);
      await runComposer(tester);
      expect((actions.ran.single as GraphCommit).message, <String>['mine']);
      expect(details.shows, contains(_at), reason: 'the run read the description fresh first');
      await unmount(tester);
    });

    testWidgets('a composer run whose fresh read is refused writes nothing and reports the refusal as the commit', (
      tester,
    ) async {
      final Finder composerSummary = await editComposer(tester);
      const refusal = ZanshinFfiException('jj.internal', 'the read failed');
      details.refuse = refusal;
      await runComposer(tester);
      expect(actions.ran, isEmpty, reason: 'without the current description nothing is written');
      final GraphOutcome? outcome = graph.outcome.value;
      expect(outcome?.action, isA<GraphCommit>());
      expect(outcome?.error, refusal);
      expect(inspector.composerError, refusal, reason: 'the composer shows the refusal too');
      expect(shown(tester, composerSummary), 'mine', reason: 'the text stays');
      await unmount(tester);
    });

    testWidgets('an edited composer whose hint already shows writes at the first run', (tester) async {
      await editComposer(tester);
      details.descriptions[_at] = 'newer\n';
      await reload(tester);
      expect(hint, findsOneWidget);
      await runComposer(tester);
      expect((actions.ran.single as GraphCommit).message, <String>['mine']);
      await unmount(tester);
    });

    testWidgets("↩ on the composer's focused Load new runs Commit with the typed text; Space loads the new one", (
      tester,
    ) async {
      final Finder composerSummary = await editComposer(tester);
      details.descriptions[_at] = 'newer\n';
      await reload(tester);
      expect(hint, findsOneWidget);
      await tabTo(tester, 'inspector-composer-load-new');
      actions.refuse = const ZanshinFfiException('jj.internal', 'no');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      expect((actions.ran.single as GraphCommit).message, <String>['mine']);
      expect(shown(tester, composerSummary), 'mine', reason: 'the text typed was not replaced');
      expect(focusedIdentifier(), 'inspector-composer-load-new');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(shown(tester, composerSummary), 'newer');
      expect(actions.ran, hasLength(1));
      await unmount(tester);
    });

    /// The composer of @ with one added file, untouched; returns the summary field.
    Future<Finder> untouchedComposer(WidgetTester tester) async {
      details.files[_at] = const <FileChange>[FileChange(path: 'a.txt', kind: FileChangeKind.added)];
      details.fileDiffs[_at] = <FileDiff>[fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa')];
      await pump(tester, select: _at);
      await tester.pump(const Duration(milliseconds: 300));
      return find.descendant(of: _id('inspector-composer-summary'), matching: find.byType(EditableText));
    }

    testWidgets('an untouched composer split over a description changed unnoticed writes nothing and shows the hint; '
        'a second run splits with the text shown', (tester) async {
      await pump(tester, width: 1000);
      await tester.tap(find.byWidgetPredicate((w) => w is ZsCheckbox && w.label == 'src/a.dart'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final Finder composerSummary = find.descendant(
        of: _id('inspector-composer-summary'),
        matching: find.byType(EditableText),
      );
      expect(shown(tester, composerSummary), 'about $_mutable');
      // Someone described the change; the graph has not seen that operation yet.
      details.descriptions[_mutable] = 'theirs\n';
      details.ops++;
      await runComposer(tester);
      expect(actions.ran, isEmpty, reason: 'the first run writes nothing');
      expect(hint, findsOneWidget);
      expect(inspector.description, 'theirs\n', reason: 'the inspector loaded the newer description');
      expect(shown(tester, composerSummary), 'about $_mutable', reason: 'the text shown stays');
      await runComposer(tester);
      final split = actions.ran.single as GraphSplit;
      expect(split.paths, <String>['src/a.dart']);
      expect(split.message, <String>['about $_mutable'], reason: 'the second run splits with the text shown');
      await unmount(tester);
    });

    testWidgets('after an untouched composer run showed the hint, Load new puts in the description the run found', (
      tester,
    ) async {
      final Finder composerSummary = await untouchedComposer(tester);
      details.descriptions[_at] = 'theirs\n';
      details.ops++;
      await runComposer(tester);
      expect(hint, findsOneWidget);
      expect(inspector.description, 'theirs\n', reason: 'the inspector loaded the newer description');
      expect(shown(tester, composerSummary), 'about $_at');
      await tester.tap(_button('inspector-composer-load-new'));
      await tester.pump();
      await tester.pump();
      expect(shown(tester, composerSummary), 'theirs');
      expect(hint, findsNothing);
      await unmount(tester);
    });

    testWidgets('an untouched composer whose fresh read waits while the graph loads the newer description holds the '
        'text it showed before the read', (tester) async {
      final Finder composerSummary = await untouchedComposer(tester);
      details.descriptions[_at] = 'theirs\n';
      details.ops++;
      details.hold = true;
      await tester.tap(_part('inspector-composer-run'));
      await tester.pump();
      // The fresh read is parked; the graph's reload lands meanwhile and the inspector reads `theirs`.
      details.hold = false;
      await reload(tester);
      expect(inspector.description, 'theirs\n', reason: 'the graph loaded the newer description during the read');
      details.held.single.$2.complete(details.entryOf(_at));
      await tester.pump();
      await tester.pump();
      expect(actions.ran, isEmpty, reason: 'the first run writes nothing');
      expect(hint, findsOneWidget);
      expect(shown(tester, composerSummary), 'about $_at', reason: 'the text shown before the read stays');
      await runComposer(tester);
      expect((actions.ran.single as GraphCommit).message, <String>['about $_at']);
      await unmount(tester);
    });

    testWidgets(
      'an untouched composer whose description did not change commits at the first run, after one fresh read',
      (
        tester,
      ) async {
        await untouchedComposer(tester);
        await runComposer(tester);
        expect((actions.ran.single as GraphCommit).message, <String>['about $_at']);
        expect(details.shows.where((revision) => revision == _at), hasLength(1), reason: 'one fresh read by change id');
        expect(hint, findsNothing);
        await unmount(tester);
      },
    );

    testWidgets(
      'an untouched composer whose fresh read is refused writes nothing and reports the refusal as the commit',
      (
        tester,
      ) async {
        final Finder composerSummary = await untouchedComposer(tester);
        const refusal = ZanshinFfiException('jj.internal', 'the read failed');
        details.refuse = refusal;
        await runComposer(tester);
        expect(actions.ran, isEmpty, reason: 'without the current description nothing is written');
        final GraphOutcome? outcome = graph.outcome.value;
        expect(outcome?.action, isA<GraphCommit>());
        expect(outcome?.error, refusal);
        expect(inspector.composerError, refusal, reason: 'the composer shows the refusal too');
        expect(shown(tester, composerSummary), 'about $_at', reason: 'the text stays');
        await unmount(tester);
      },
    );

    testWidgets('an edited describe form whose hint already shows writes at the first Save', (tester) async {
      await pump(tester);
      await openForm(tester);
      await tester.enterText(summary, 'my text');
      await tester.pump();
      details.descriptions[_mutable] = 'newer\n';
      await reload(tester);
      expect(hint, findsOneWidget);
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect((actions.ran.single as GraphDescribe).description, 'my text\n', reason: 'the hint was seen');
      await unmount(tester);
    });

    testWidgets('describing @ through its title: the open, untouched composer shows the new description', (
      tester,
    ) async {
      final Finder composerSummary = find.descendant(
        of: _id('inspector-composer-summary'),
        matching: find.byType(EditableText),
      );
      details.files[_at] = const <FileChange>[FileChange(path: 'a.txt', kind: FileChangeKind.added)];
      details.fileDiffs[_at] = <FileDiff>[fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa')];
      details.descriptions[_at] = '';
      await pump(tester, select: _at);
      await tester.pump(const Duration(milliseconds: 300));
      await openForm(tester);
      await tester.enterText(summary, 'titled');
      await tester.pump();
      await tester.tap(_button('inspector-save'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect((actions.ran.single as GraphDescribe).description, 'titled\n');
      expect(shown(tester, composerSummary), 'titled');
      expect(hint, findsNothing);
      await unmount(tester);
    });
  });

  testWidgets('Esc: a dirty field only unfocuses, then the form closes, then the selection clears', (tester) async {
    await pump(tester);
    await openForm(tester);
    final Finder summary = _id('inspector-summary');
    final Finder field = find.descendant(of: summary, matching: find.byType(EditableText));
    await tester.enterText(field, 'changed');
    await tester.pump();
    final EditableText fieldTyped = tester.widget<EditableText>(field);
    expect(fieldTyped.focusNode.hasFocus, isTrue);
    await esc(tester);
    expect(summary, findsOneWidget, reason: 'the first Esc leaves the field');
    final EditableText fieldAfterEsc = tester.widget<EditableText>(field);
    expect(fieldAfterEsc.focusNode.hasFocus, isFalse);
    await esc(tester);
    expect(summary, findsNothing, reason: 'the second closes the form');
    expect(graph.selected, _mutable);
    await esc(tester);
    expect(graph.selected, isNull, reason: 'the third clears the selection');
    expect(inspector.draftOf(_mutable)?.summary, 'changed', reason: 'the draft stays for the session');
    await unmount(tester);
  });

  testWidgets('Esc on an unchanged form closes it at once', (tester) async {
    await pump(tester);
    await openForm(tester);
    await esc(tester);
    expect(_id('inspector-summary'), findsNothing);
    expect(graph.selected, _mutable);
    await unmount(tester);
  });

  testWidgets('Close (Esc) clears the selection of the graph and the inspector', (tester) async {
    await pump(tester);
    expect(inspector.graph.selected, isNotNull);
    await tester.tap(find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == 'inspector-close'));
    await tester.pump();
    expect(graph.selected, isNull);
    expect(inspector.graph.selected, isNull);
    await unmount(tester);
  });

  testWidgets('describe(key) selects the change and opens its form (the card menu’s Describe…)', (tester) async {
    await pump(tester, select: null);
    inspector.describe(_mutable);
    await tester.pump();
    await tester.pump();
    expect(graph.selected, _mutable);
    expect(_id('inspector-summary'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the stale state: no read, "Working copy is stale", actions and describe disabled with the reason', (
    tester,
  ) async {
    await pump(tester);
    details.shows.clear();
    source.respond = (_) => throw staleError('stale');
    await reload(tester);
    expect(graph.stale, isNotNull);
    expect(details.shows, isEmpty);
    expect(find.text('Working copy is stale'), findsWidgets);
    expect(tester.widget<ZsButton>(_button('inspector-edit')).disabledReason, 'Working copy is stale');
    expect(tester.widget<ZsButton>(_button('inspector-abandon')).onPressed, isNull);
    expect(tester.widget<ZsControlCore>(_id('inspector-title')).disabledReason, 'Working copy is stale');
    expect(find.text('about $_mutable'), findsOneWidget, reason: 'the title from the view facts');
    await unmount(tester);
  });

  group('a failed load of the graph', () {
    const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');

    /// The graph's next load fails, at the operation shown.
    Future<void> fail(WidgetTester tester) async {
      source.respond = (_) => throw broken;
      graph.reload();
      await tester.pump();
      await tester.pump();
      expect(graph.error, broken);
    }

    /// The graph loads again, at the same operation.
    Future<void> repair(WidgetTester tester) async {
      source.respond = (_) => _layout('op${details.ops}');
      graph.retry();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(graph.error, isNull);
    }

    testWidgets('a refused show is read again once the graph loads, at the same operation; the draft stays', (
      tester,
    ) async {
      details.refuse = broken;
      await pump(tester);
      inspector.updateDraft(_mutable, (summary: 'typed', details: ''));
      await fail(tester);
      expect((inspector.error, inspector.entry), (broken, null));
      details
        ..refuse = null
        ..shows.clear();
      await repair(tester);
      expect((inspector.error, inspector.entry?.change.id), (null, _mutable));
      expect(details.shows, hasLength(1));
      expect(inspector.draftOf(_mutable)?.summary, 'typed');
      graph.reload();
      await tester.pump();
      await tester.pump();
      expect(details.shows, hasLength(1), reason: 'a later load at the same operation reads nothing');
      await unmount(tester);
    });

    testWidgets('a refused file diff is read again once the graph loads; one that was read is not', (tester) async {
      details.refuseDiff = broken;
      await pump(tester);
      await fail(tester);
      expect(inspector.focusError, broken);
      details.refuseDiff = null;
      await repair(tester);
      expect((inspector.focusError, inspector.focusedDiff?.path), (null, inspector.focusedPath));

      details.shows.clear();
      await fail(tester);
      await repair(tester);
      expect(details.shows, isEmpty, reason: 'nothing was refused');
      await unmount(tester);
    });

    testWidgets('the title opens no form and names the reason; a running action leaves it on', (tester) async {
      await pump(tester);
      await fail(tester);
      expect(tester.widget<ZsControlCore>(_id('inspector-title')).disabledReason, 'The graph could not be loaded');
      await tester.tap(_id('inspector-title'));
      await tester.pump();
      expect(inspector.isOpen(_mutable), isFalse);

      await repair(tester);
      actions.hold = Completer<void>();
      unawaited(graph.run(const GraphAbandon(<String>[_at])));
      await tester.pump();
      expect(graph.actionsEnabled, isFalse);
      await tester.tap(_id('inspector-title'));
      await tester.pump();
      expect(inspector.isOpen(_mutable), isTrue);
      actions.hold!.complete();
      await tester.pump();
      await unmount(tester);
    });

    testWidgets('a click on the parent link changes nothing', (tester) async {
      await pump(tester);
      await fail(tester);
      final GraphReveal? reveal = graph.reveal;
      await tester.tap(_id('inspector-parent-0'));
      await tester.pump();
      expect((graph.selected, graph.reveal, graph.pulse.value), (_mutable, reveal, null));
      await unmount(tester);
    });
  });

  testWidgets('a refusal shows its message in the file list', (tester) async {
    details.refuse = const ZanshinFfiException.withReport(
      'jj.revset_resolution_error',
      'Revision `cmmm` does not exist',
      precondition: null,
      warnings: <ZanshinWarning>[],
    );
    await pump(tester);
    expect(find.text('Revision `cmmm` does not exist'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets("a refusal with a diagram of jj's in the file list: the marker stands under the part it marks, VoiceOver "
      'says the reason in words', (tester) async {
    details.refuse = ZanshinFfiException('jj.config_error', wideJjError);
    await pump(tester);
    final Finder note = find.byKey(const ValueKey<String>('inspector-files-note'));
    expectWideJjError(tester, note);
    expect(spokenIn(tester, note), contains(contains(wideJjErrorSpoken)));
    await unmount(tester);
  });

  group('a closed handle ends each read quietly', () {
    testWidgets('the show: not loading, no error text', (tester) async {
      details.refuse = RepoHandleClosedError();
      await pump(tester);
      expect(inspector.loading, isFalse);
      expect(inspector.error, isNull);
      await unmount(tester);
    });

    testWidgets('the summary and the previews: the show still lands', (tester) async {
      details
        ..refuseSummary = RepoHandleClosedError()
        ..refusePreviews = RepoHandleClosedError();
      await pump(tester);
      expect(inspector.entry?.change.id, _mutable);
      expect(inspector.loading, isFalse);
      await unmount(tester);
    });

    testWidgets('the focused diff: no error text in the block', (tester) async {
      details.refuseDiff = RepoHandleClosedError();
      await pump(tester);
      await tester.pump();
      await tester.pump();
      expect(inspector.focusError, isNull);
      await unmount(tester);
    });

    testWidgets('a squash plan runs nothing', (tester) async {
      await pump(tester, select: null);
      details.refusePlan = RepoHandleClosedError();
      await inspector.squash(_mutable);
      await tester.pump();
      expect(actions.ran, isEmpty);
      await unmount(tester);
    });
  });

  testWidgets('a late reply for an older selection is dropped', (tester) async {
    details.hold = true;
    await pump(tester);
    graph.select(_at);
    await tester.pump();
    expect(details.held.map((h) => h.$1), <String>[_mutable, _at]);
    details.held[1].$2.complete(details.entryOf(_at));
    await tester.pump();
    details.held.first.$2.complete(details.entryOf(_mutable));
    await tester.pump();
    expect(inspector.entry?.change.id, _at);
    await unmount(tester);
  });

  testWidgets('while the change loads, the files and the diff show skeletons in the real frame', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    details.hold = true;
    await pump(tester);
    expect(find.byKey(const ValueKey<String>('inspector-loading')), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    expect(tester.widget<InspectorLoadingFiles>(find.byType(InspectorLoadingFiles)).tree, isFalse);
    expect(tester.widget<InspectorLoadingDiff>(find.byType(InspectorLoadingDiff)).sideBySide, isFalse);
    expect(find.byType(ZsSkeleton), findsWidgets);
    expect(find.bySemanticsLabel('Loading files'), findsOneWidget);
    // The bars paint after --delay-skeleton; the sweep runs until the files arrive.
    await tester.pump(const Duration(milliseconds: 200));
    details.held.single.$2.complete(details.entryOf(_mutable));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('inspector-loading')), findsNothing);
    expect(find.byType(ZsSkeleton), findsNothing);
    semantics.dispose();
    await unmount(tester);
  });

  testWidgets('the loading skeleton follows the file list and the diff layout', (tester) async {
    details.hold = true;
    await pump(tester);
    inspector
      ..setFileList(DiffFileListSetting.tree)
      ..setLayout(DiffLayoutSetting.sideBySide);
    await tester.pump();
    expect(tester.widget<InspectorLoadingFiles>(find.byType(InspectorLoadingFiles)).tree, isTrue);
    expect(tester.widget<InspectorLoadingDiff>(find.byType(InspectorLoadingDiff)).sideBySide, isTrue);
    expect(tester.takeException(), isNull);
    details.held.single.$2.complete(details.entryOf(_mutable));
    await tester.pump();
    await unmount(tester);
  });

  testWidgets("while the focused file's diff loads, its box shows the code lines' skeleton", (tester) async {
    details.holdDiff = true;
    await pump(tester);
    expect(find.byKey(const ValueKey<String>('inspector-loading')), findsNothing);
    final Finder box = find.byKey(const ValueKey<String>('inspector-diff'));
    expect(find.descendant(of: box, matching: find.byType(InspectorLoadingCode)), findsOneWidget);
    inspector.setLayout(DiffLayoutSetting.sideBySide);
    await tester.pump();
    expect(tester.widget<InspectorLoadingCode>(find.byType(InspectorLoadingCode)).sideBySide, isTrue);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets("while show loads, the title already shows the graph's description body", (tester) async {
    const description = 'about $_mutable\n\nWhy it changed.\n';
    source.respond = (_) => _layout('op', descriptions: <String, String>{_mutable: description});
    details
      ..descriptions[_mutable] = description
      ..hold = true;
    // Wide enough that the meta line keeps one line when show's author name ("Ada Lovelace") replaces the graph's.
    await pump(tester, width: 900);
    expect(find.text('Why it changed.'), findsOneWidget, reason: 'before show answers');
    final Offset heading = tester.getTopLeft(find.text('Files'));
    details.held.single.$2.complete(details.entryOf(_mutable));
    await tester.pump();
    await tester.pump();
    expect(find.text('Why it changed.'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('inspector-loading')), findsNothing);
    expect(tester.getTopLeft(find.text('Files')), heading, reason: 'the files start where the skeleton did');
    await unmount(tester);
  });

  testWidgets('a change that loads at once shows no skeleton', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey<String>('inspector-loading')), findsNothing);
    expect(find.byType(ZsSkeleton), findsNothing);
    await unmount(tester);
  });

  testWidgets("show()'s snapshot writing an operation reads once more, then settles", (tester) async {
    var bumped = false;
    details.onShow = () {
      if (!bumped) {
        bumped = true;
        // The snapshot wrote an operation: the watcher reports it.
        details.ops++;
        scheduleMicrotask(() => source.emit(const OpHeadsChangedEvent(0, <String>[])));
      }
    };
    await pump(tester);
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(details.shows, <String>['c$_mutable', 'c$_mutable']);
    await unmount(tester);
  });

  testWidgets('a reload that drops the selected change clears the selection; the last panel stays', (tester) async {
    await pump(tester);
    source.respond = (_) => keysLayout(<String>['a', 'b'], at: 'a');
    await reload(tester);
    expect(graph.selected, isNull);
    expect(inspector.graph.selected, isNull);
    expect(find.byType(ZsIsland), findsOneWidget, reason: 'the last panel stays for the exit the shell plays');
    await unmount(tester);
  });

  testWidgets('an untouched form on a description jj would not write from -m ("S\\nD") sends nothing', (tester) async {
    details.descriptions[_mutable] = 'S\nD';
    await pump(tester);
    await openForm(tester);
    await tester.tap(_button('inspector-save'));
    await tester.pump();
    await tester.pump();
    expect(actions.ran, isEmpty);
    expect(_id('inspector-summary'), findsNothing, reason: 'the form closed');
    await unmount(tester);
  });

  testWidgets('a refused Save keeps the form open and the draft', (tester) async {
    actions.refuse = immutableError();
    await pump(tester);
    await openForm(tester);
    final Finder editable = find.byType(EditableText);
    await tester.enterText(find.descendant(of: _id('inspector-summary'), matching: editable), 'S');
    await tester.enterText(find.descendant(of: _id('inspector-details'), matching: editable), 'D');
    await tester.tap(_button('inspector-save'));
    await tester.pump();
    await tester.pump();
    expect(actions.ran.single, isA<GraphDescribe>());
    expect(_id('inspector-summary'), findsOneWidget, reason: 'the form stays open');
    expect(inspector.draftOf(_mutable), (summary: 'S', details: 'D'));
    await unmount(tester);
  });

  testWidgets('a conflicted change shows the Conflict flag in the warn colours, its icon in the conflict colour', (
    tester,
  ) async {
    details.conflicted.add(_mutable);
    await pump(tester);
    final Finder conflict = find.text('Conflict');
    expect(conflict, findsOneWidget);
    final ZsColors colors = ZsColors.of(tester.element(conflict));
    expect(tester.widget<Text>(conflict).style!.color, colors.warn);
    final ZanshinIcon icon = tester.widget(
      find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.conflict),
    );
    expect(icon.color, colors.conflict);
    await unmount(tester);
  });

  group('the diff (Story 10.24)', () {
    String meta(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey<String>('inspector-files-meta'))).data!;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
    }

    testWidgets('the header counts the files, no row shows ±, the first file is focused with one read', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      // Story 10.42: no `+N −M` in the header or on a row; Story 10.43: no hunk header with counts either.
      expect(meta(tester), '2');
      expect(find.text('+3'), findsNothing);
      expect(find.text('−1'), findsNothing);
      expect(find.text('+2'), findsNothing, reason: "new.dart's row has no ±; its hunk does not show");
      expect(inspector.focusedPath, 'src/a.dart');
      expect(details.diffs.map((d) => '${d.$1} ${d.$2} ${d.$3}'), <String>[
        '$_mutable [] true',
        '$_mutable [src/a.dart] false',
      ]);
      expect(find.textContaining('@@'), findsNothing, reason: 'no hunk header');
      expect(find.text('old a'), findsOneWidget, reason: 'the text without its newline');
      expect(find.byType(SelectionArea), findsOneWidget, reason: 'the diff text is selectable');
      await unmount(tester);
    });

    for (final (int count, String spoken) in const <(int, String)>[(1, '1 file'), (6, '6 files')]) {
      testWidgets('the heading "Files" has the number $count alone beside it, which VoiceOver reads as "$spoken"', (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        details.files[_mutable] = <FileChange>[
          for (var i = 0; i < count; i++) FileChange(path: 'f$i.txt', kind: FileChangeKind.modified),
        ];
        await pump(tester);
        await settle(tester);
        expect(find.text('Files'), findsOneWidget);
        expect(meta(tester), '$count');
        // One node reads the heading, the number and the focused file's path.
        expect(
          tester.getSemantics(find.byKey(const ValueKey<String>('inspector-files-meta'))).label,
          'Files\n$spoken\nf0.txt',
        );
        semantics.dispose();
        await unmount(tester);
      });
    }

    testWidgets("Story 10.32: the focused file's word segments, read through the diff port, paint their marks", (
      tester,
    ) async {
      HunkLine line(HunkLineKind kind, List<(SegmentKind, String)> runs) => HunkLine(
        kind: kind,
        text: runs.map((run) => run.$2).join(),
        segments: <Segment>[for (final (SegmentKind run, String text) in runs) Segment(kind: run, text: text)],
      );
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff(
          'src/a.dart',
          added: 2,
          removed: 1,
          fingerprint: 'fa',
          hunks: <Hunk>[
            hunk(
              before: (start: 1, end: 3),
              after: (start: 1, end: 4),
              lines: <HunkLine>[
                line(HunkLineKind.context, <(SegmentKind, String)>[(SegmentKind.equal, 'keep\n')]),
                line(HunkLineKind.removed, <(SegmentKind, String)>[
                  (SegmentKind.removed, 'old'),
                  (SegmentKind.equal, ' a\n'),
                ]),
                line(HunkLineKind.added, <(SegmentKind, String)>[
                  (SegmentKind.added, 'new'),
                  (SegmentKind.equal, ' a\n'),
                ]),
                line(HunkLineKind.added, <(SegmentKind, String)>[(SegmentKind.added, 'new b\n')]),
              ],
            ),
          ],
        ),
        details.fileDiffs[_mutable]![1],
      ];
      await pump(tester);
      await settle(tester);
      expect(inspector.focusedPath, 'src/a.dart');
      expect(find.text('new b'), findsOneWidget, reason: 'an inserted line, unmarked');
      expect(
        paintedWordMarks(tester, ZsColors.of(tester.element(find.byType(DiffWordMarks).first))),
        <String, List<String>>{
          'old a': <String>['-old'],
          'new a': <String>['+new'],
        },
      );
      await unmount(tester);
    });

    testWidgets('a click on another file reads only that file', (tester) async {
      await pump(tester);
      await settle(tester);
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      expect(details.focusReads.map((d) => d.$2), <List<String>>[
        <String>['src/a.dart'],
        <String>['src/new.dart'],
      ]);
      expect(find.text('fn main()'), findsNothing, reason: 'Story 10.43: no hunk header, no symbol');
      expect(find.text('b one'), findsOneWidget);
      expect(find.text('old a'), findsNothing);
      await unmount(tester);
    });

    testWidgets('Viewed folds the block, marks the row and shows the counter; the folded row unfolds it', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      final Finder counter = find.text('1/2 viewed');
      final Finder oldLine = find.text('old a');
      expect(counter, findsNothing, reason: 'the counter appears with the first viewed file');
      await tester.tap(find.byWidgetPredicate((w) => w is ZsControlCore && w.identifier == 'inspector-viewed'));
      await tester.pump();
      expect(find.text('Viewed — diff collapsed. Click to expand it.'), findsOneWidget);
      expect(oldLine, findsNothing);
      expect(find.byKey(const ValueKey<String>('inspector-file-viewed')), findsOneWidget);
      expect(counter, findsOneWidget);
      expect(find.text('Mark all'), findsOneWidget);
      expect(settings.projectStates.of('/r/a')!.value.viewedFiles, <String>['$_mutable:fa:src/a.dart']);
      await tester.tap(find.text('Viewed — diff collapsed. Click to expand it.'));
      await tester.pump();
      expect(inspector.isViewed('src/a.dart'), isFalse);
      expect(oldLine, findsOneWidget);
      expect(counter, findsNothing);
      await unmount(tester);
    });

    testWidgets('Mark all, then "all viewed" with Reset, which clears every mark', (tester) async {
      await pump(tester);
      await settle(tester);
      inspector.setViewed('src/a.dart', true);
      await tester.pump();
      final Finder allViewed = find.text('all viewed');
      await tester.tap(find.text('Mark all'));
      await tester.pump();
      expect(allViewed, findsOneWidget);
      expect(inspector.viewedCount, 2);
      await tester.tap(find.text('Reset'));
      await tester.pump();
      expect(inspector.viewedCount, 0);
      expect(allViewed, findsNothing);
      expect(settings.projectStates.of('/r/a')!.value.viewedFiles, isEmpty);
      await unmount(tester);
    });

    testWidgets('a reload keeps Viewed for the same fingerprint and the focus; a changed one resets it', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      inspector.setViewed('src/new.dart', true);
      await reload(tester);
      await settle(tester);
      expect(inspector.focusedPath, 'src/new.dart');
      expect(inspector.isViewed('src/new.dart'), isTrue);
      expect(details.diffs.where((d) => d.$3), hasLength(2), reason: 'one summary per operation');
      expect(details.focusReads.last.$2, <String>['src/new.dart'], reason: 'the focused file is read again');

      details.fileDiffs[_mutable] = <FileDiff>[
        details.fileDiffs[_mutable]!.first,
        fileDiff('src/new.dart', kind: FileChangeKind.renamed, added: 3, fingerprint: 'fc'),
      ];
      await reload(tester);
      await settle(tester);
      expect(inspector.isViewed('src/new.dart'), isFalse, reason: 'its changed lines reset the mark');
      await unmount(tester);
    });

    group('Story 10.37: a read drops the change\'s marks it no longer shows', () {
      const stale = <String>[
        '$_mutable:fa:src/a.dart',
        '$_mutable:00:src/a.dart',
        '$_mutable:fb:src/gone.dart',
        'kkkkkkkkkkkk:ff:x',
      ];
      List<String> stored() => settings.projectStates.of('/r/a')!.value.viewedFiles;

      testWidgets('an old fingerprint and an unlisted file go; other changes and current marks stay', (tester) async {
        unawaited(settings.projectStates.of('/r/a')!.update((s) => s.copyWith(viewedFiles: stale)));
        await pump(tester);
        await settle(tester);
        expect(stored(), <String>['$_mutable:fa:src/a.dart', 'kkkkkkkkkkkk:ff:x']);
        expect(inspector.isViewed('src/a.dart'), isTrue);
        await unmount(tester);
      });

      testWidgets('a refused summary drops nothing', (tester) async {
        details.refuseSummary = const ZanshinFfiException('jj.internal', 'no');
        unawaited(settings.projectStates.of('/r/a')!.update((s) => s.copyWith(viewedFiles: stale)));
        await pump(tester);
        await settle(tester);
        expect(stored(), stale);
        await unmount(tester);
      });

      testWidgets('a node keyed by its commit id (hidden, divergent) drops nothing', (tester) async {
        source.respond = (_) => _layout(
          'op${details.ops}',
          changeIds: <String>[
            for (final String key in _keys)
              if (key == _mutable) 'dddddddddddd' else key,
          ],
        );
        const divergent = <String>['dddddddddddd:00:src/a.dart'];
        unawaited(settings.projectStates.of('/r/a')!.update((s) => s.copyWith(viewedFiles: divergent)));
        await pump(tester);
        await settle(tester);
        expect(stored(), divergent);
        await unmount(tester);
      });
    });

    testWidgets('a reload without the focused path focuses the first file', (tester) async {
      await pump(tester);
      await settle(tester);
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      details.files[_mutable] = const <FileChange>[FileChange(path: 'src/a.dart', kind: FileChangeKind.modified)];
      await reload(tester);
      await settle(tester);
      expect(inspector.focusedPath, 'src/a.dart');
      expect(find.text('old a'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Viewed is per repository: the same change, path and fingerprint elsewhere is not viewed', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      inspector.setViewed('src/a.dart', true);
      await unmount(tester);
      await pump(tester, repo: '/r/b');
      await settle(tester);
      expect(inspector.isViewed('src/a.dart'), isFalse);
      await unmount(tester);
      await pump(tester);
      await settle(tester);
      expect(inspector.isViewed('src/a.dart'), isTrue, reason: "A's mark stays on A's entry");
      await unmount(tester);
    });

    testWidgets('Viewed follows another writer of the repository\'s view state; another one\'s notifies nothing', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      var notified = 0;
      void count() => notified++;
      inspector.addListener(count);
      void writeViewed(String repo, List<String> keys) =>
          unawaited(settings.projectStates.of(repo)!.update((s) => s.copyWith(viewedFiles: keys)));
      writeViewed('/r/a', <String>['$_mutable:fa:src/a.dart']);
      await tester.pump();
      expect(inspector.isViewed('src/a.dart'), isTrue);
      expect(notified, 1);
      expect(find.text('1/2 viewed'), findsOneWidget);
      // Another repository's marks changed, this one's did not: no notification.
      writeViewed('/r/b', <String>['x:ff:y']);
      await tester.pump();
      expect(notified, 1);
      writeViewed('/r/a', const <String>[]);
      await tester.pump();
      expect(inspector.isViewed('src/a.dart'), isFalse);
      expect(notified, 2);
      inspector.removeListener(count);
      await unmount(tester);
    });

    testWidgets('Side by side: chosen in the bar, written to the settings, follows another writer', (tester) async {
      await pump(tester);
      await settle(tester);
      final Finder split = find.byKey(const ValueKey<String>('inspector-diff-split'));
      expect(split, findsNothing);
      tester.widget<ZsSegmented<DiffLayoutSetting>>(find.byType(ZsSegmented<DiffLayoutSetting>)).onChanged!(
        DiffLayoutSetting.sideBySide,
      );
      await tester.pump();
      expect(settings.value.general.diffLayout, DiffLayoutSetting.sideBySide);
      expect(split, findsOneWidget);
      unawaited(
        settings
            .update((s) => s.copyWith(general: s.general.copyWith(diffLayout: DiffLayoutSetting.unified)))
            .onError<FileSystemException>((_, _) {}),
      );
      await tester.pump();
      expect(inspector.layout, DiffLayoutSetting.unified);
      expect(split, findsNothing);
      await unmount(tester);
    });

    testWidgets('Scroll sides together, tapped in the options menu: on by default the old side scrolls with the new '
        'side; off it stays; on again it moves to the new side\'s offset and both scroll', (tester) async {
      final left = 'old ${'a' * 80}';
      final right = 'new ${'b' * 80}';
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff(
          'src/a.dart',
          added: 1,
          removed: 1,
          fingerprint: 'fa',
          hunks: <Hunk>[
            hunk(
              before: (start: 1, end: 2),
              after: (start: 1, end: 2),
              lines: <HunkLine>[
                HunkLine(
                  kind: HunkLineKind.removed,
                  text: '$left\n',
                  segments: <Segment>[Segment(kind: SegmentKind.equal, text: '$left\n')],
                  left: 1,
                ),
                HunkLine(
                  kind: HunkLineKind.added,
                  text: '$right\n',
                  segments: <Segment>[Segment(kind: SegmentKind.equal, text: '$right\n')],
                  right: 1,
                ),
              ],
            ),
          ],
        ),
        details.fileDiffs[_mutable]![1],
      ];
      await pump(tester);
      await settle(tester);
      inspector.setLayout(DiffLayoutSetting.sideBySide);
      await settle(tester);
      expect(settings.value.general.diffScrollTogether, isTrue, reason: 'a fresh settings store');
      double x(String text) => tester.getTopLeft(find.textContaining(text, findRichText: true)).dx;
      final Rect body = tester.getRect(
        find.byWidgetPredicate((w) => w is ZsScrollArea && w.identifier == 'inspector-diff-body'),
      );
      var pointers = 20;
      // A horizontal wheel over the new side.
      Future<void> scrollNewSide() async {
        final pointer = TestPointer(pointers++, PointerDeviceKind.mouse);
        final over = Offset(
          body.left + body.width * .75,
          tester.getCenter(find.textContaining(right, findRichText: true)).dy,
        );
        await tester.sendEventToBinding(pointer.hover(over));
        await tester.sendEventToBinding(pointer.scroll(const Offset(30, 0)));
        await tester.pump();
      }

      Future<void> toggle() async {
        await tester.tap(find.bySemanticsIdentifier('inspector-diff-options'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Scroll sides together'));
        await settle(tester);
        // The menu's exit.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Scroll sides together'), findsNothing, reason: 'the menu closed');
      }

      final (double leftHome, double rightHome) = (x(left), x(right));
      await scrollNewSide();
      expect((leftHome - x(left), rightHome - x(right)), (30, 30), reason: 'R1: together by default');
      await toggle();
      expect(settings.value.general.diffScrollTogether, isFalse);
      await scrollNewSide();
      expect((leftHome - x(left), rightHome - x(right)), (30, 60), reason: 'R2: the old side stays');
      await toggle();
      expect(settings.value.general.diffScrollTogether, isTrue);
      expect((leftHome - x(left), rightHome - x(right)), (60, 60), reason: 'R4: the old side moves to the new side');
      await scrollNewSide();
      expect((leftHome - x(left), rightHome - x(right)), (90, 90), reason: 'R4: then both scroll');
      await unmount(tester);
    });

    testWidgets(
      'Scroll sides together: the options menu writes it off, a newly built diff stays apart, follows another '
      'writer',
      (tester) async {
        await pump(tester);
        await settle(tester);
        inspector.setLayout(DiffLayoutSetting.sideBySide);
        await settle(tester);
        bool apart() =>
            tester
                .widget<ZsScrollArea>(
                  find.byWidgetPredicate((w) => w is ZsScrollArea && w.identifier == 'inspector-diff-body'),
                )
                .trailingHorizontalController !=
            null;
        ZsMenuItem together() => tester
            .widget<ZsMenuButton>(
              find.byWidgetPredicate(
                (widget) => widget is ZsMenuButton && widget.identifier == 'inspector-diff-options',
              ),
            )
            .entries
            .whereType<ZsMenuItem>()
            .singleWhere((item) => item.identifier == 'diff-options-scroll-together');
        expect(together().checked, isTrue);
        expect(apart(), isFalse);
        together().onSelected!();
        await settle(tester);
        expect(settings.value.general.diffScrollTogether, isFalse);
        expect(inspector.scrollTogether, isFalse);
        expect(together().checked, isFalse);
        expect(apart(), isTrue);
        // Another change and back: the diff view is built anew and stays apart.
        graph.select(_at);
        await settle(tester);
        graph.select(_mutable);
        await settle(tester);
        expect(apart(), isTrue, reason: 'a newly built diff');
        unawaited(
          settings
              .update((s) => s.copyWith(general: s.general.copyWith(diffScrollTogether: true)))
              .onError<FileSystemException>((_, _) {}),
        );
        await tester.pump();
        expect(inspector.scrollTogether, isTrue);
        expect(apart(), isFalse);
        await unmount(tester);
      },
    );

    testWidgets('Changed words: flipping general.diffWordMarks repaints the open diff and calls diff zero times', (
      tester,
    ) async {
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff(
          'src/a.dart',
          added: 1,
          removed: 1,
          fingerprint: 'fa',
          hunks: <Hunk>[
            hunk(
              before: (start: 0, end: 1),
              after: (start: 0, end: 1),
              lines: const <HunkLine>[
                HunkLine(
                  kind: HunkLineKind.changed,
                  text: 'oldnew a\n',
                  segments: <Segment>[
                    Segment(kind: SegmentKind.removed, text: 'old'),
                    Segment(kind: SegmentKind.added, text: 'new'),
                    Segment(kind: SegmentKind.equal, text: ' a\n'),
                  ],
                ),
              ],
            ),
          ],
        ),
        details.fileDiffs[_mutable]![1],
      ];
      await pump(tester);
      await settle(tester);
      final int reads = details.diffs.length;
      expect(inspector.wordMarks, isTrue, reason: 'on by default');
      final Finder diffView = find.byType(InspectorDiffView);
      final Finder marks = find.byType(DiffWordMarks);
      final InspectorDiffView viewOn = tester.widget<InspectorDiffView>(diffView);
      expect(viewOn.wordMarks, isTrue);
      expect(marks, findsOneWidget);
      Future<void> flip(bool on) async {
        unawaited(
          settings
              .update((s) => s.copyWith(general: s.general.copyWith(diffWordMarks: on)))
              .onError<FileSystemException>((_, _) {}),
        );
        await tester.pump();
        await tester.pump();
      }

      await flip(false);
      expect(inspector.wordMarks, isFalse);
      final InspectorDiffView viewOff = tester.widget<InspectorDiffView>(diffView);
      expect(viewOff.wordMarks, isFalse);
      expect(marks, findsNothing, reason: 'repainted without fills');
      expect(find.text('oldnew a', findRichText: true), findsOneWidget, reason: 'the loaded diff stays');
      expect(inspector.focusedPath, 'src/a.dart');
      await flip(true);
      expect(marks, findsOneWidget);
      expect(details.diffs, hasLength(reads), reason: 'the switch reloads nothing');
      await unmount(tester);
    });

    testWidgets('a jj config write reloads the focused diff once, the diff staying meanwhile (Story 5.12)', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      expect(details.focusReads, hasLength(1));
      inspector.configChanged();
      await tester.pump();
      expect(find.byType(InspectorDiffView), findsOneWidget, reason: 'the old diff stays while it loads');
      await tester.pump();
      expect(details.focusReads, hasLength(2));
      expect(details.focusReads.last.$2, <String>['src/a.dart'], reason: 'the focused path stays');
      expect(inspector.focusedDiff, isNotNull);
      await unmount(tester);
    });

    // Story 10.33: the diff options menu.
    Finder optionsMenu() =>
        find.byWidgetPredicate((widget) => widget is ZsMenuButton && widget.identifier == 'inspector-diff-options');
    ZsMenuItem optionsRow(WidgetTester tester, String identifier) => tester
        .widget<ZsMenuButton>(optionsMenu())
        .entries
        .whereType<ZsMenuItem>()
        .singleWhere((item) => item.identifier == identifier);

    testWidgets('Story 10.33: Ignore all whitespace reloads the focused file exact and at -w, the summary stays exact, '
        'the glyph turns accent', (tester) async {
      await pump(tester);
      await settle(tester);
      final Finder menu = optionsMenu();
      final ZsMenuButton menuAtShowAll = tester.widget<ZsMenuButton>(menu);
      expect(menuAtShowAll.active, isFalse);
      expect(optionsRow(tester, 'diff-options-whitespace-showAll').checked, isTrue);
      final int reads = details.modes.length;
      final int summaries = details.diffs.where((d) => d.$3).length;
      optionsRow(tester, 'diff-options-whitespace-ignoreAll').onSelected!();
      await settle(tester);
      expect(settings.value.general.diffWhitespace, DiffWhitespaceSetting.ignoreAll);
      expect(inspector.whitespace, DiffWhitespaceSetting.ignoreAll);
      expect(
        details.modes.skip(reads),
        unorderedEquals(<DiffWhitespace>[DiffWhitespace.exact, DiffWhitespace.ignoreAllSpace]),
      );
      expect(details.diffs.where((d) => d.$3), hasLength(summaries), reason: 'the summary is not read again');
      expect(inspector.focusedIgnoring, isNotNull);
      final InspectorDiffView view = tester.widget(find.byType(InspectorDiffView));
      expect(view.whitespace, DiffWhitespaceSetting.ignoreAll);
      expect(view.ignoring, same(inspector.focusedIgnoring));
      final ZsMenuButton menuAtIgnoreAll = tester.widget<ZsMenuButton>(menu);
      expect(menuAtIgnoreAll.active, isTrue);
      expect(optionsRow(tester, 'diff-options-whitespace-ignoreAll').checked, isTrue);

      // Back to show all: one exact read, no ignoring side.
      final int again = details.modes.length;
      inspector.setWhitespace(DiffWhitespaceSetting.showAll);
      await settle(tester);
      expect(details.modes.skip(again), <DiffWhitespace>[DiffWhitespace.exact]);
      expect(inspector.focusedIgnoring, isNull);
      await unmount(tester);
    });

    testWidgets('Story 10.33: a stored -b reads at -b from the first load', (tester) async {
      await tester.runAsync(
        () => settings.update(
          (s) => s.copyWith(general: s.general.copyWith(diffWhitespace: DiffWhitespaceSetting.ignoreChangesInAmount)),
        ),
      );
      await pump(tester);
      await settle(tester);
      expect(details.modes, contains(DiffWhitespace.ignoreSpaceChange));
      expect(optionsRow(tester, 'diff-options-whitespace-ignoreChangesInAmount').checked, isTrue);
      await unmount(tester);
    });

    testWidgets(
      'Story 10.41: a file picked whole without part picks opens its whitespace gaps, without Hide',
      (
        tester,
      ) async {
        // The ignoring read lists no changed line, only one that changed in whitespace.
        details.ignoredDiffs[_mutable] = <FileDiff>[
          const FileDiff(
            path: 'src/a.dart',
            kind: FileChangeKind.modified,
            fromPath: null,
            binary: false,
            modeChange: false,
            sections: <HunkKey>[],
            hunks: <Hunk>[],
            removed: 0,
            added: 0,
            fingerprint: 'w',
            whitespaceLines: <HunkLine>[
              HunkLine(
                kind: HunkLineKind.context,
                text: '  keep\n',
                segments: <Segment>[
                  Segment(kind: SegmentKind.added, text: '  '),
                  Segment(kind: SegmentKind.equal, text: 'keep\n'),
                ],
                left: 2,
                right: 2,
              ),
            ],
          ),
        ];
        await tester.runAsync(
          () => settings.update(
            (s) => s.copyWith(general: s.general.copyWith(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
          ),
        );
        await pump(tester);
        await settle(tester);
        expect(inspector.hunkable('src/a.dart'), isFalse, reason: 'no sections: it takes no part picks');
        final Finder keepLine = find.text('  keep');
        expect(find.text('1 more line with only whitespace changes'), findsOneWidget);
        expect(keepLine, findsNothing);
        inspector.togglePick('src/a.dart');
        await settle(tester);
        expect(tester.widget<InspectorDiffView>(find.byType(InspectorDiffView)).revealAll, isTrue);
        expect(find.text('1 line with only whitespace changes'), findsOneWidget);
        expect(keepLine, findsOneWidget, reason: 'the whole pick takes every line, so every line shows');
        expect(find.bySemanticsIdentifier('inspector-gap-hide'), findsNothing);
        await unmount(tester);
      },
    );

    testWidgets('Story 10.33: while a reload is held, the view keeps the previous read\'s ignoring side', (
      tester,
    ) async {
      await tester.runAsync(
        () => settings.update(
          (s) => s.copyWith(general: s.general.copyWith(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
        ),
      );
      await pump(tester);
      await settle(tester);
      final Finder diffView = find.byType(InspectorDiffView);
      final InspectorDiffView viewBefore = tester.widget<InspectorDiffView>(diffView);
      final FileDiff? before = viewBefore.ignoring;
      expect(before, isNotNull);
      details.holdDiff = true;
      inspector.configChanged();
      await settle(tester);
      expect(details.heldDiffs, hasLength(1));
      expect(inspector.focusedDiff, isNull);
      expect(inspector.previousDiff, isNotNull);
      final InspectorDiffView viewHeld = tester.widget<InspectorDiffView>(diffView);
      expect(viewHeld.ignoring, same(before));
      final (String key, List<String> paths, Completer<Diff> held) = details.heldDiffs.single;
      held.complete(details.diffOf(key, paths: paths));
      await settle(tester);
      expect(inspector.focusedIgnoring, isNotNull);
      await unmount(tester);
    });

    testWidgets('Story 10.33: a refusal of the read at -w is the diff\'s refusal', (tester) async {
      await tester.runAsync(
        () => settings.update(
          (s) => s.copyWith(general: s.general.copyWith(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
        ),
      );
      details.refuseIgnored = const ZanshinFfiException('jj.jj_lib_error', 'no -w');
      await pump(tester);
      await settle(tester);
      expect(inspector.focusError?.code, 'jj.jj_lib_error');
      expect(inspector.focusedDiff, isNull);
      expect(find.text('no -w'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Story 10.33: the menu checks the user config\'s context; a pick writes it and the diff reloads; a '
        'refused write keeps the value', (tester) async {
      details.context = 5;
      await pump(tester);
      await settle(tester);
      expect(inspector.contextLines, 5);
      expect(optionsRow(tester, 'diff-options-context-5').checked, isTrue);
      final Finder menu = optionsMenu();
      final ZsMenuButton menuAt5 = tester.widget<ZsMenuButton>(menu);
      expect(menuAt5.label, 'Diff options — Show all whitespace, 5 context lines');
      details.afterContextWrite = inspector.configChanged;
      final int reads = details.focusReads.length;
      optionsRow(tester, 'diff-options-context-10').onSelected!();
      await settle(tester);
      expect(details.contextWrites, <int>[10]);
      expect(inspector.contextLines, 10);
      expect(details.focusReads, hasLength(reads + 1), reason: 'the config write reloads the diff');

      details.refuseContextWrite = const ZanshinFfiException('jj.config_error', 'read-only');
      optionsRow(tester, 'diff-options-context-20').onSelected!();
      await settle(tester);
      expect(inspector.contextLines, 10, reason: 'the value kept');
      expect(details.contextWrites, <int>[10]);

      // An off-list value shows in order; an unreadable one checks nothing.
      details.context = 7;
      inspector.configChanged();
      await settle(tester);
      final ZsMenuButton menuOffList = tester.widget<ZsMenuButton>(menu);
      expect(
        menuOffList.entries.whereType<ZsMenuItem>().skip(3).map((item) => item.label),
        <String>['0', '1', '2', '3', '5', '7', '10', '20'],
      );
      details.context = null;
      inspector.configChanged();
      await settle(tester);
      final ZsMenuButton menuUnreadable = tester.widget<ZsMenuButton>(menu);
      expect(
        menuUnreadable.entries.whereType<ZsMenuItem>().skip(3).where((i) => i.checked!),
        isEmpty,
      );
      await unmount(tester);
    });

    testWidgets(
      'Story 10.40: a repo-set context is checked with the note that it wins; a pick writes the user config',
      (
        tester,
      ) async {
        details
          ..context = 7
          ..contextFromRepo = true;
        await pump(tester);
        await settle(tester);
        expect(inspector.contextFromRepo, isTrue);
        expect(optionsRow(tester, 'diff-options-context-7').checked, isTrue);
        const note = 'Set in this repository’s config, which wins';
        final Finder menu = optionsMenu();
        final ZsMenuButton menuFromRepo = tester.widget<ZsMenuButton>(menu);
        expect(
          menuFromRepo.entries.whereType<ZsMenuNote>().map((n) => n.label),
          contains(note),
        );
        optionsRow(tester, 'diff-options-context-5').onSelected!();
        await settle(tester);
        expect(details.contextWrites, <int>[5]);
        details.contextFromRepo = false;
        inspector.configChanged();
        await settle(tester);
        final ZsMenuButton menuFromUser = tester.widget<ZsMenuButton>(menu);
        expect(
          menuFromUser.entries.whereType<ZsMenuNote>().map((n) => n.label),
          isNot(contains(note)),
        );
        await unmount(tester);
      },
    );

    testWidgets('a refused summary: no ±, no totals, no diff block, no focused read', (tester) async {
      details.refuseSummary = const ZanshinFfiException('jj.internal', 'no');
      await pump(tester);
      await settle(tester);
      expect(meta(tester), '2', reason: 'unchanged: the header never shows a total');
      expect(find.text('+3'), findsNothing);
      expect(find.byKey(const ValueKey<String>('inspector-diff')), findsNothing);
      expect(details.focusReads, isEmpty);
      await unmount(tester);
    });

    testWidgets('a node keyed by its commit id (hidden, divergent) reads its own diff by that commit id', (
      tester,
    ) async {
      source.respond = (_) => _layout(
        'op${details.ops}',
        changeIds: <String>[
          for (final String key in _keys)
            if (key == _mutable) 'dddddddddddd' else key,
        ],
      );
      await pump(tester);
      await settle(tester);
      expect(inspector.entry, isNotNull);
      expect(details.diffs.map((d) => d.$1).toSet(), <String>{_mutable});
      expect(find.text('new a'), findsOneWidget, reason: 'its diff shows');
      expect(find.byKey(const ValueKey<String>('inspector-diff')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets("a late read of the previously focused file is dropped: B's diff shows, A's lines never", (
      tester,
    ) async {
      details.holdDiff = true;
      await pump(tester);
      await settle(tester);
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      expect(details.heldDiffs.map((h) => h.$2.single), <String>['src/a.dart', 'src/new.dart']);
      details.heldDiffs[1].$3.complete(details.diffOf(_mutable, paths: <String>['src/new.dart']));
      await settle(tester);
      details.heldDiffs.first.$3.complete(details.diffOf(_mutable, paths: <String>['src/a.dart']));
      await settle(tester);
      expect(find.text('b one'), findsOneWidget);
      expect(find.text('old a'), findsNothing);
      await unmount(tester);
    });

    testWidgets('while another file loads the previous diff stays, dimmed, so the body keeps its height', (
      tester,
    ) async {
      details.holdDiff = true;
      await pump(tester);
      await settle(tester);
      details.heldDiffs.first.$3.complete(details.diffOf(_mutable, paths: <String>['src/a.dart']));
      await settle(tester);
      double opacityOf(String text) =>
          tester.widget<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first).opacity;
      final Finder oldLine = find.text('old a');
      final double oldLoaded = opacityOf('old a');
      expect(oldLoaded, 1);
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      expect(inspector.focusedPath, 'src/new.dart');
      expect(oldLine, findsOneWidget, reason: 'the previous diff stays while the new one loads');
      final double oldWhileLoading = opacityOf('old a');
      expect(oldWhileLoading, lessThan(1));
      details.heldDiffs[1].$3.complete(details.diffOf(_mutable, paths: <String>['src/new.dart']));
      await settle(tester);
      expect(inspector.previousDiff, isNull);
      expect(oldLine, findsNothing);
      expect(opacityOf('b one'), 1);
      await unmount(tester);
    });

    testWidgets("while another file's diff loads, Viewed is disabled: a click marks nothing", (tester) async {
      details.holdDiff = true;
      await pump(tester);
      await settle(tester);
      details.heldDiffs.first.$3.complete(details.diffOf(_mutable, paths: <String>['src/a.dart']));
      await settle(tester);
      final Finder viewed = find.byWidgetPredicate((w) => w is ZsControlCore && w.identifier == 'inspector-viewed');
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      expect(find.text('old a'), findsOneWidget, reason: "src/a.dart's diff shows while src/new.dart loads");
      expect(tester.widget<ZsControlCore>(viewed).enabled, isFalse);
      await tester.tap(viewed, warnIfMissed: false);
      await tester.pump();
      expect(inspector.isViewed('src/new.dart'), isFalse);
      details.heldDiffs[1].$3.complete(details.diffOf(_mutable, paths: <String>['src/new.dart']));
      await settle(tester);
      expect(tester.widget<ZsControlCore>(viewed).enabled, isTrue, reason: 'its own diff shows');
      await unmount(tester);
    });

    testWidgets("a read held across a selection change never lands on the new change's block", (tester) async {
      details
        ..holdDiff = true
        ..files[_at] = const <FileChange>[FileChange(path: 'src/at.dart', kind: FileChangeKind.modified)]
        ..fileDiffs[_at] = <FileDiff>[
          fileDiff(
            'src/at.dart',
            added: 1,
            hunks: <Hunk>[
              hunk(
                before: (start: 0, end: 0),
                after: (start: 0, end: 1),
                lines: const <HunkLine>[HunkLine(kind: HunkLineKind.added, text: 'at line\n')],
              ),
            ],
          ),
        ];
      await pump(tester);
      await settle(tester);
      graph.select(_at);
      await settle(tester);
      expect(details.heldDiffs.map((h) => h.$1), <String>[_mutable, _at]);
      details.heldDiffs.first.$3.complete(details.diffOf(_mutable, paths: <String>['src/a.dart']));
      await settle(tester);
      expect(inspector.focusedDiff, isNull, reason: "the old change's reply is dropped");
      expect(find.text('old a'), findsNothing);
      details.heldDiffs[1].$3.complete(details.diffOf(_at, paths: <String>['src/at.dart']));
      await settle(tester);
      expect(find.text('at line'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets("a refused focused diff shows the refusal's text in the block", (tester) async {
      details.refuseDiff = const ZanshinFfiException('jj.internal', 'the diff failed');
      await pump(tester);
      await settle(tester);
      expect(find.text('the diff failed'), findsOneWidget);
      await unmount(tester);
    });

    for (final (String name, FileDiff file, String text) in <(String, FileDiff, String)>[
      ('binary', fileDiff('src/a.dart', binary: true), 'Binary file'),
      ('mode-only', fileDiff('src/a.dart', modeChange: true), 'Executable bit changed'),
      ('hunk-less', fileDiff('src/a.dart'), 'No line changes'),
    ]) {
      testWidgets('a $name file shows its one-line placeholder', (tester) async {
        details.fileDiffs[_mutable] = <FileDiff>[file];
        await pump(tester);
        await settle(tester);
        expect(find.text(text), findsOneWidget);
        await unmount(tester);
      });
    }
  });

  group('the composer (Story 10.25)', () {
    setUp(() {
      details.files[_at] = const <FileChange>[
        FileChange(path: 'a.txt', kind: FileChangeKind.added),
        FileChange(path: 'b.txt', kind: FileChangeKind.modified),
      ];
      details.fileDiffs[_at] = <FileDiff>[
        fileDiff('a.txt', kind: FileChangeKind.added, added: 2, fingerprint: 'fa'),
        fileDiff('b.txt', added: 1, removed: 1, fingerprint: 'fb'),
      ];
      // A fresh @: the composer starts empty, as the CLI's editor does.
      details.descriptions[_at] = '';
    });

    Finder box(String label) => find.byWidgetPredicate((w) => w is ZsCheckbox && w.label == label);
    bool? checked(WidgetTester tester, String label) => tester.widget<ZsCheckbox>(box(label)).value;
    final Finder composer = find.byKey(const ValueKey<String>('inspector-composer'));
    String shown(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey<String>('inspector-composer-command'))).data!;
    Finder field(String identifier) => find.descendant(of: _id(identifier), matching: find.byType(EditableText));

    /// Taps [finder] and lets the composer's entrance or exit finish.
    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> type(WidgetTester tester, String identifier, String text) async {
      await tester.enterText(field(identifier), text);
      await tester.pump();
    }

    Future<void> runIt(WidgetTester tester) async {
      await tester.tap(_part('inspector-composer-run'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets("Story 10.51: @ opens with nothing checked; the composer shows Commit all and `jj commit -m ''`", (
      tester,
    ) async {
      await pump(tester, select: _at);
      await tester.pump(const Duration(milliseconds: 300));
      expect(checked(tester, 'a.txt'), isFalse);
      expect(checked(tester, 'b.txt'), isFalse);
      expect(checked(tester, 'Pick all'), isFalse);
      expect(inspector.commitsAll, isTrue);
      expect(composer, findsOneWidget);
      expect(find.descendant(of: _button('inspector-composer-run'), matching: find.text('Commit all')), findsOneWidget);
      expect(shown(tester), "jj commit -m ''");
      expect(_tooltipOf(tester, 'inspector-composer-run'), (
        'Records all your work under this description and starts a new, empty @ on top (Git: commit).',
        "jj commit -m ''",
      ));
      expect(_button('inspector-composer-cancel'), findsNothing, reason: 'Cancel only on split');
      expect(tester.widget<ZsTextField>(_id('inspector-composer-summary')).placeholder, 'Subject: what you did');
      for (final text in <String>['New working copy', 'empty', 'stays here to keep working', 'Everything']) {
        expect(
          find.descendant(of: composer, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.descendant(of: composer, matching: find.text('2 files')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('+3')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('−1')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('no description yet')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the row of what goes into the commit reads "Everything" on @ with no pick, "Picked" with one', (
      tester,
    ) async {
      final Finder everything = find.descendant(of: composer, matching: find.text('Everything'));
      final Finder picked = find.descendant(of: composer, matching: find.text('Picked'));
      void expectRow({required bool all, required String reason}) {
        expect(everything, all ? findsOneWidget : findsNothing, reason: reason);
        expect(picked, all ? findsNothing : findsOneWidget, reason: reason);
      }

      await pump(tester, select: _at, width: 1000);
      expectRow(all: true, reason: 'nothing picked: every file goes');
      await tap(tester, box('a.txt'));
      expectRow(all: false, reason: 'one file picked');
      await tap(tester, box('b.txt'));
      expect(inspector.allPicked, isTrue);
      expectRow(all: false, reason: 'every file picked by hand');
      await unmount(tester);

      await pump(tester, width: 1000);
      await tap(tester, box('src/a.dart'));
      expectRow(all: false, reason: 'one file of another change picked');
      await unmount(tester);
    });

    testWidgets('commit all: one commit with both paragraphs and no paths; the draft clears', (tester) async {
      await pump(tester, select: _at);
      await type(tester, 'inspector-composer-summary', 'Fix');
      await type(tester, 'inspector-composer-details', 'Body');
      expect(shown(tester), 'jj commit -m Fix -m Body');
      expect(find.descendant(of: composer, matching: find.text('“Fix”')), findsOneWidget);
      actions.born = const <String>['nnnnnnnnnnnn'];
      await runIt(tester);
      final commit = actions.ran.single as GraphCommit;
      expect(commit.message, <String>['Fix', 'Body']);
      expect(commit.paths, isEmpty);
      expect(commit.command, 'jj commit -m Fix -m Body');
      expect(inspector.composerDraftOf(_at), isNull);
      await unmount(tester);
    });

    testWidgets('Story 11.23: a title draft typed and deleted, then a commit with a message: the title prefills it', (
      tester,
    ) async {
      await pump(tester, select: _at);
      await openForm(tester);
      await type(tester, 'inspector-summary', 'x');
      await type(tester, 'inspector-summary', '');
      inspector.closeForm(_at);
      await tester.pump();
      expect(inspector.draftOf(_at), (summary: '', details: ''), reason: 'the emptied draft is kept');
      await type(tester, 'inspector-composer-summary', 'Fix');
      await runIt(tester);
      await reload(tester);
      expect(inspector.draftOf(_at), isNull, reason: 'the commit described the change: its title draft goes');
      expect(graph.selected, _bornAt, reason: 'the inspector followed the new working copy');
      graph.select(_at);
      await tester.pump();
      await tester.pump();
      await openForm(tester);
      expect(tester.widget<EditableText>(field('inspector-summary')).controller.text, 'Fix');
      await unmount(tester);
    });

    testWidgets('Story 11.23: a typed title draft goes when the composer commits with a message', (tester) async {
      await pump(tester, select: _at);
      await openForm(tester);
      await type(tester, 'inspector-summary', 'abc');
      inspector.closeForm(_at);
      await tester.pump();
      await type(tester, 'inspector-composer-summary', 'Fix');
      await runIt(tester);
      await reload(tester);
      expect(inspector.draftOf(_at), isNull, reason: 'a typed draft survives draftOf, so runComposer drops it');
      expect(graph.selected, _bornAt, reason: 'the inspector followed the new working copy');
      graph.select(_at);
      await tester.pump();
      await tester.pump();
      await openForm(tester);
      expect(tester.widget<EditableText>(field('inspector-summary')).controller.text, 'Fix');
      await unmount(tester);
    });

    testWidgets('a divergent @ (its card keyed by its commit id): the split runs and shows `@`', (tester) async {
      source.respond = (_) => _layout(
        'op${details.ops}',
        changeIds: const <String>['dddddddddddd', _mutable, _merge, _left, _right, _root],
      );
      await pump(tester, select: _at, width: 1000);
      await tester.pump(const Duration(milliseconds: 300));
      await tap(tester, box('a.txt'));
      expect(shown(tester), contains(' @ '));
      await runIt(tester);
      expect(actions.ran.single, isA<GraphSplit>().having((a) => a.id, 'id', '@'));
      await unmount(tester);
    });

    testWidgets('after a split of @ the composer stays disabled until the layout with the new working copy lands', (
      tester,
    ) async {
      await pump(tester, select: _at, width: 1000);
      await tester.pump(const Duration(milliseconds: 300));
      await tap(tester, box('a.txt'));
      source.hold = true;
      await runIt(tester);
      expect(actions.ran.single, isA<GraphSplit>());
      expect(graph.actionsEnabled, isTrue, reason: 'the run finished');
      expect(inspector.commitsAll, isTrue, reason: 'the old @ still shows, with nothing picked');
      expect(tester.widget<ZsButton>(_button('inspector-composer-run')).onPressed, isNull);
      await tester.tap(field('inspector-composer-summary'));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(actions.ran, hasLength(1), reason: '⌘↩ runs nothing');
      source.hold = false;
      for (final Completer<GraphLoad> held in source.held) {
        held.complete(GraphLoad(_layout('op${details.ops}')));
      }
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(graph.layout!.keyOf(graph.layout!.workingCopyIndex!), _bornAt, reason: 'the new working copy landed');
      expect(inspector.composerSettling, isFalse);
      await unmount(tester);
    });

    testWidgets('after a split of @ the composer fields stay as the run left them until the new layout lands', (
      tester,
    ) async {
      details.descriptions[_at] = 'wip\n';
      await pump(tester, select: _at, width: 1000);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<EditableText>(field('inspector-composer-summary')).controller.text, 'wip');
      await tap(tester, box('a.txt'));
      source.hold = true;
      await runIt(tester);
      expect(actions.ran.single, isA<GraphSplit>());
      expect(
        tester.widget<EditableText>(field('inspector-composer-summary')).controller.text,
        isEmpty,
        reason: "the old @'s description does not come back while the layout is held",
      );
      source.hold = false;
      for (final Completer<GraphLoad> held in source.held) {
        held.complete(GraphLoad(_layout('op${details.ops}')));
      }
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(inspector.composerSettling, isFalse, reason: 'the new layout landed');
      await unmount(tester);
    });

    testWidgets('a composer run drops the describe hint with the draft: the form opens again without it', (
      tester,
    ) async {
      final Finder hint = find.text('The description changed since you opened this.');
      await pump(tester, select: _at);
      await openForm(tester);
      await type(tester, 'inspector-summary', 'mine');
      // Someone described @; the graph has not seen that operation yet: Save finds it and shows the hint.
      details.descriptions[_at] = 'theirs\n';
      details.ops++;
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect(actions.ran, isEmpty);
      expect(hint, findsOneWidget);
      inspector.closeForm(_at);
      await tester.pump();
      await type(tester, 'inspector-composer-summary', 'Fix');
      await runIt(tester);
      await reload(tester);
      graph.select(_at);
      await tester.pump();
      await tester.pump();
      await openForm(tester);
      expect(inspector.describedMeanwhile(_at), isFalse);
      expect(hint, findsNothing);
      await unmount(tester);
    });

    testWidgets(
      'a subset on @: Split ▾ Commit; a click splits @ by its key, the command shows the path',
      (
        tester,
      ) async {
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('a.txt'));
        expect(checked(tester, 'b.txt'), isFalse);
        expect(checked(tester, 'Pick all'), isNull, reason: 'some files checked: mixed');
        await type(tester, 'inspector-composer-summary', 'Fix');
        expect(shown(tester), 'jj split -r wwwwwwww -m Fix root-file:a.txt');
        expect((inspector.composerVerb, inspector.composerAlternative), (ComposerVerb.split, ComposerVerb.commit));
        final ZsSplitButton run = tester.widget<ZsSplitButton>(_split('inspector-composer-run'));
        expect(
          (run.label, run.variant, run.tooltip, run.cmd),
          (
            'Split',
            ZsButtonVariant.primary,
            'Splits the picked parts off into a change of their own, with this description.',
            shown(tester),
          ),
        );
        expect(
          run.entries.whereType<ZsMenuItem>().map((row) => (row.label, row.cmd)),
          <(String, String?)>[('Split', 'jj split -r wwwwwwww'), ('Commit', 'jj commit')],
        );
        expect(
          tester.widget<ZsTextField>(_id('inspector-composer-summary')).placeholder,
          'Subject: what the picked parts do',
        );
        expect(_button('inspector-composer-cancel'), findsNothing, reason: 'Cancel only on another change');
        expect(
          find.descendant(of: composer, matching: find.text('1 file')),
          findsNWidgets(2),
          reason: 'rest and selected',
        );
        await runIt(tester);
        final split = actions.ran.single as GraphSplit;
        expect(split.id, _at);
        expect(split.paths, <String>['a.txt']);
        expect(split.message, <String>['Fix']);
        await unmount(tester);
      },
    );

    testWidgets('a subset on @: Commit from the chevron commits the path; Tab reaches the label, then the chevron', (
      tester,
    ) async {
      await pump(tester, select: _at, width: 1000);
      await tap(tester, box('a.txt'));
      await type(tester, 'inspector-composer-summary', 'Fix');
      // The keyboard: Tab from Details reaches Discard (Story 10.53), the label, then the chevron; Space opens the menu.
      String? focusedPart() =>
          FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<ZsControlCore>()?.identifier;
      await tester.tap(field('inspector-composer-details'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focusedPart(), 'inspector-composer-discard');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final String? focusedFirst = focusedPart();
      expect(focusedFirst, 'inspector-composer-run');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final String? focusedSecond = focusedPart();
      expect(focusedSecond, 'inspector-composer-run-more');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(actions.ran, isEmpty, reason: 'the label was passed by');
      expect(find.text('jj commit'), findsOneWidget, reason: 'the menu is open');
      await tester.tap(find.text('Commit').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final commit = actions.ran.single as GraphCommit;
      expect(commit.paths, <String>['a.txt']);
      expect(commit.command, 'jj commit -m Fix root-file:a.txt');
      await unmount(tester);
    });

    testWidgets('everything on @ is a plain Commit; another change with a part is a plain Split', (tester) async {
      final Finder runSplit = _split('inspector-composer-run');
      await pump(tester, select: _at);
      expect(runSplit, findsNothing);
      expect((inspector.composerVerb, inspector.composerAlternative), (ComposerVerb.commit, null));
      expect(inspector.composerActionAs(ComposerVerb.split), isNull, reason: 'no alternative to run');
      await unmount(tester);
      await pump(tester, width: 1000);
      await tap(tester, box('src/a.dart'));
      expect(runSplit, findsNothing);
      expect((inspector.composerVerb, inspector.composerAlternative), (ComposerVerb.split, null));
      await unmount(tester);
    });

    testWidgets(
      'Story 10.53: Discard sits left of the run button only with a pick; the pointer on it shows the restore',
      (
        tester,
      ) async {
        // macOS shows hover highlights always; the test binding starts in touch mode.
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
        final Finder discard = _button('inspector-composer-discard');
        Finder text(String text) => find.descendant(of: composer, matching: find.text(text));
        await pump(tester, select: _at, width: 1000);
        expect(discard, findsNothing, reason: 'Commit all: nothing picked');
        await tap(tester, box('a.txt'));
        await type(tester, 'inspector-composer-summary', 'Keep me');
        expect(discard, findsOneWidget);
        expect(tester.widget<ZsButton>(discard).variant, ZsButtonVariant.danger);
        expect(tester.getCenter(discard).dx, lessThan(tester.getCenter(_part('inspector-composer-run')).dx));
        expect(_tooltipOf(tester, 'inspector-composer-discard'), (
          'Sets the picked parts back to the parent’s content (Git: restore).',
          'jj restore root-file:a.txt',
        ));
        expect(inspector.discardCommand, 'jj restore root-file:a.txt');

        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(discard));
        await tester.pump();
        expect(shown(tester), 'jj restore root-file:a.txt');
        for (final label in <String>['Keeps', 'description and descendants stay', 'Discarded']) {
          expect(text(label), findsOneWidget, reason: label);
        }
        expect(text('set back to the parent’s content'), findsOneWidget);
        expect(text('New working copy'), findsNothing);

        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(shown(tester), "jj split -r wwwwwwww -m 'Keep me' root-file:a.txt");
        expect(text('New working copy'), findsOneWidget);
        expect(text('Discarded'), findsNothing);

        // A run in flight disables Discard with the reason; done clears the picks, the draft stays.
        actions.hold = Completer<void>();
        await tester.tap(discard);
        await tester.pump();
        expect(tester.widget<ZsButton>(discard).onPressed, isNull);
        expect(tester.widget<ZsButton>(discard).disabledReason, isNotNull);
        actions.hold!.complete();
        actions.hold = null;
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final restore = actions.ran.single as GraphRestore;
        expect((restore.id, restore.changesIn, restore.keep), (_at, null, null));
        expect(restore.paths, <String>['a.txt']);
        expect(restore.what, const GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'a.txt'));
        expect(inspector.pickedCount, 0);
        expect(discard, findsNothing);
        expect(inspector.composerDraftOf(_at), (summary: 'Keep me', details: ''));
        expect(tester.widget<EditableText>(field('inspector-composer-summary')).controller.text, 'Keep me');
        expect(text('New working copy'), findsOneWidget, reason: 'the Discard went with its hot preview');
        await unmount(tester);
      },
    );

    testWidgets('keyboard focus on Discard keeps the Split ↩ runs shown; only the pointer on it shows the restore', (
      tester,
    ) async {
      // macOS shows hover highlights always; the test binding starts in touch mode.
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      await pump(tester, width: 1000);
      await tap(tester, box('src/new.dart'));
      await tester.tap(field('inspector-composer-details'));
      await tester.pump();
      final String split = shown(tester);
      expect(split, startsWith('jj split -r mmmmmmmm '));
      Finder text(String text) => find.descendant(of: composer, matching: find.text(text));
      void expectSplit() {
        expect(shown(tester), split);
        expect(text('Rest'), findsOneWidget);
        expect(text('Picked'), findsOneWidget);
        expect(text('Discarded'), findsNothing);
      }

      await tabTo(tester, 'inspector-composer-discard');
      expectSplit();

      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(_button('inspector-composer-discard')));
      await tester.pump();
      expect(shown(tester), 'jj restore -c mmmmmmmm root-file:src/new.dart root-file:src/old.dart');
      expect(text('This change keeps'), findsOneWidget);
      expect(text('Discarded'), findsOneWidget);
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(focusedIdentifier(), 'inspector-composer-discard');
      expectSplit();
      await unmount(tester);
    });

    testWidgets('keyboard focus on Discard of @ keeps the Split shown, and the Commit once everything is picked', (
      tester,
    ) async {
      await pump(tester, select: _at, width: 1000);
      await tap(tester, box('a.txt'));
      await tester.tap(field('inspector-composer-details'));
      await tester.pump();
      final String split = shown(tester);
      expect(split, startsWith('jj split -r wwwwwwww '));
      await tabTo(tester, 'inspector-composer-discard');
      expect(shown(tester), split);
      expect(find.descendant(of: composer, matching: find.text('New working copy')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('Discarded')), findsNothing);

      inspector.pickAll();
      await tester.pump();
      await tester.pump();
      expect((inspector.allPicked, inspector.splitsEverything), (true, false));
      expect(focusedIdentifier(), 'inspector-composer-discard');
      expect(shown(tester), startsWith('jj commit'));
      expect(find.descendant(of: composer, matching: find.text('Discarded')), findsNothing);
      await unmount(tester);
    });

    testWidgets('without a run button the keyboard focus on Discard shows its restore; Tab away shows the hint', (
      tester,
    ) async {
      await pump(tester, width: 1000);
      await tap(tester, box('src/a.dart'));
      await tester.tap(field('inspector-composer-details'));
      await tester.pump();
      await tabTo(tester, 'inspector-composer-discard');
      const restore = 'jj restore -c mmmmmmmm root-file:src/a.dart root-file:src/new.dart root-file:src/old.dart';
      final Finder hint = find.byKey(const ValueKey<String>('inspector-composer-hint'));
      inspector.pickAll();
      await tester.pump();
      await tester.pump();
      expect(inspector.splitsEverything, isTrue);
      expect(shown(tester), restore);
      await tabTo(tester, 'inspector-composer-cancel');
      expect(hint, findsOneWidget);
      await tabTo(tester, 'inspector-composer-discard', back: true);
      expect(hint, findsNothing);
      expect(shown(tester), restore);

      // A file goes again: the run button is back, and with it its command.
      inspector.togglePick('src/new.dart');
      await tester.pump();
      await tester.pump();
      expect(focusedIdentifier(), 'inspector-composer-discard');
      expect(shown(tester), startsWith('jj split -r mmmmmmmm '));
      await unmount(tester);
    });

    testWidgets('Space on the focused Discard of another change runs -c with the rename source', (tester) async {
      await pump(tester, width: 1000);
      await tap(tester, box('src/new.dart'));
      await tester.tap(field('inspector-composer-details'));
      await tester.pump();
      await tabTo(tester, 'inspector-composer-discard');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final restore = actions.ran.single as GraphRestore;
      expect(restore.command, 'jj restore -c $_mutable root-file:src/new.dart root-file:src/old.dart');
      expect((restore.id, restore.changesIn), (_mutable, _mutable));
      expect(inspector.pickedCount, 0);
      expect(composer, findsNothing, reason: 'another change without a pick shows no composer');
      await unmount(tester);
    });

    group('↩ runs the default button', () {
      /// Presses ↩ as macOS delivers it: a key no widget takes goes on to the focused single-line field's submit.
      Future<void> pressReturn(WidgetTester tester) async {
        final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        if (!handled && tester.testTextInput.hasAnyClients) {
          await tester.testTextInput.receiveAction(TextInputAction.done);
        }
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      /// Tabs from Details to the composer's button [identifier].
      Future<void> focusButton(WidgetTester tester, String identifier) async {
        await tester.tap(field('inspector-composer-details'));
        await tester.pump();
        await tabTo(tester, identifier);
      }

      testWidgets('↩ on a focused Cancel runs Split, not Cancel', (tester) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await focusButton(tester, 'inspector-composer-cancel');
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[
          isA<GraphSplit>().having((split) => split.paths, 'paths', <String>['src/a.dart']),
        ]);
        await unmount(tester);
      });

      testWidgets('↩ on the focused menu arrow runs the Split the button names; the menu stays closed', (tester) async {
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('a.txt'));
        await focusButton(tester, 'inspector-composer-run-more');
        await pressReturn(tester);
        expect(find.text('jj commit'), findsNothing, reason: 'the menu did not open');
        expect(actions.ran, <Matcher>[
          isA<GraphSplit>().having((split) => split.paths, 'paths', <String>['a.txt']),
        ]);
        await unmount(tester);
      });

      testWidgets('↩ on a focused Discard runs Split and restores nothing', (tester) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await focusButton(tester, 'inspector-composer-discard');
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[
          isA<GraphSplit>().having((split) => split.paths, 'paths', <String>['src/a.dart']),
        ]);
        await unmount(tester);
      });

      testWidgets('↩ on a focused Cancel while another verb runs does nothing; the picks stay', (tester) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        actions.hold = Completer<void>();
        unawaited(graph.run(const GraphEdit(_mutable)));
        await tester.pump();
        await focusButton(tester, 'inspector-composer-cancel');
        await pressReturn(tester);
        expect(inspector.pickedCount, 1, reason: 'Cancel did not run');
        expect(actions.ran, <Matcher>[isA<GraphEdit>()]);
        expect(inspector.composerError, isNull);
        actions.hold!.complete();
        await tester.pump();
        await tester.pump();
        await unmount(tester);
      });

      testWidgets('↩ in Summary while the composer settles after a split of @ runs nothing', (tester) async {
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('a.txt'));
        source.hold = true;
        await runIt(tester);
        expect(inspector.composerSettling, isTrue);
        await tester.tap(field('inspector-composer-summary'));
        await tester.pump();
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[isA<GraphSplit>()], reason: 'the first run only');
        expect(inspector.composerError, isNull);
        source.hold = false;
        for (final Completer<GraphLoad> held in source.held) {
          held.complete(GraphLoad(_layout('op${details.ops}')));
        }
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await unmount(tester);
      });

      testWidgets('↩ in Summary runs the composer once', (tester) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await type(tester, 'inspector-composer-summary', 'Part');
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[
          isA<GraphSplit>().having((split) => split.message, 'message', <String>['Part']),
        ]);
        await unmount(tester);
      });

      testWidgets('↩ in Details is left to the field (a new line) and runs nothing', (tester) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await type(tester, 'inspector-composer-details', 'More');
        expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
        await tester.pump();
        expect(actions.ran, isEmpty);
        await unmount(tester);
      });

      testWidgets('↩ in the open menu runs the highlighted Commit, not the Split of the button', (tester) async {
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('a.txt'));
        await focusButton(tester, 'inspector-composer-run-more');
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.pump();
        expect(shown(tester), startsWith('jj commit'), reason: 'Commit is highlighted');
        await pressReturn(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(actions.ran, <Matcher>[
          isA<GraphCommit>().having((commit) => commit.paths, 'paths', <String>['a.txt']),
        ]);
        await unmount(tester);
      });

      testWidgets('↩ while Summary holds a composition is left to it; the next ↩ runs the composer', (tester) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await tester.showKeyboard(field('inspector-composer-summary'));
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'にほn',
            selection: TextSelection.collapsed(offset: 3),
            composing: TextRange(start: 0, end: 3),
          ),
        );
        await tester.pump();
        expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse, reason: 'the input method commits');
        await tester.pump();
        expect(actions.ran, isEmpty);

        tester.testTextInput.updateEditingValue(
          const TextEditingValue(text: 'にほん', selection: TextSelection.collapsed(offset: 3)),
        );
        await tester.pump();
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[
          isA<GraphSplit>().having((split) => split.message, 'message', <String>['にほん']),
        ]);
        await unmount(tester);
      });

      testWidgets('with every file of another change picked there is no run button: ↩ on Cancel clears the picks', (
        tester,
      ) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await focusButton(tester, 'inspector-composer-cancel');
        inspector.pickAll();
        await tester.pump();
        await tester.pump();
        expect(inspector.splitsEverything, isTrue);
        expect(focusedIdentifier(), 'inspector-composer-cancel');
        await pressReturn(tester);
        expect(inspector.pickedCount, 0);
        expect(actions.ran, isEmpty);
        await unmount(tester);
      });

      testWidgets('with every file of another change picked there is no run button: ↩ on Discard restores', (
        tester,
      ) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await focusButton(tester, 'inspector-composer-discard');
        inspector.pickAll();
        await tester.pump();
        await tester.pump();
        expect(inspector.splitsEverything, isTrue);
        expect(focusedIdentifier(), 'inspector-composer-discard');
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[isA<GraphRestore>()]);
        await unmount(tester);
      });

      testWidgets('Discard keeps its element and the focus when everything gets picked and when one file goes again', (
        tester,
      ) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        await focusButton(tester, 'inspector-composer-discard');
        final Finder discard = _button('inspector-composer-discard');
        final Element before = tester.element(discard);
        inspector.pickAll();
        await tester.pump();
        await tester.pump();
        expect(inspector.splitsEverything, isTrue);
        expect(focusedIdentifier(), 'inspector-composer-discard');
        expect(tester.element(discard), same(before));
        inspector.togglePick('src/new.dart');
        await tester.pump();
        await tester.pump();
        expect(inspector.splitsEverything, isFalse);
        expect(focusedIdentifier(), 'inspector-composer-discard');
        expect(tester.element(discard), same(before));
        await pressReturn(tester);
        expect(actions.ran, <Matcher>[isA<GraphSplit>()], reason: 'the run button is back, and with it its ↩');
        await unmount(tester);
      });
    });

    testWidgets(
      'Story 10.53: every file of another change picked: the hint row has Discard; hot swaps in the restore',
      (
        tester,
      ) async {
        // macOS shows hover highlights always; the test binding starts in touch mode.
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
        await pump(tester, width: 1000);
        inspector.pickAll();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final Finder hint = find.byKey(const ValueKey<String>('inspector-composer-hint'));
        final Finder discard = _button('inspector-composer-discard');
        expect(hint, findsOneWidget);
        expect(discard, findsOneWidget);
        expect(tester.getCenter(discard).dx, lessThan(tester.getCenter(_button('inspector-composer-cancel')).dx));
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(discard));
        await tester.pump();
        expect(hint, findsNothing);
        expect(
          shown(tester),
          'jj restore -c mmmmmmmm root-file:src/a.dart root-file:src/new.dart root-file:src/old.dart',
        );
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(hint, findsOneWidget);
        await unmount(tester);
      },
    );

    testWidgets('Story 10.53: a Discard that finishes after the selection moved keeps the picks there', (tester) async {
      await pump(tester, select: _at, width: 1000);
      await tap(tester, box('a.txt'));
      actions.hold = Completer<void>();
      final Future<GraphActionResult?> discarding = inspector.runDiscard();
      await tester.pump();
      graph.select(_mutable);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      inspector.togglePick('src/a.dart');
      expect(inspector.pickedCount, 1);
      actions.hold!.complete();
      actions.hold = null;
      expect(await discarding, isA<GraphActionDone>());
      await tester.pump();
      expect(inspector.pickedCount, 1, reason: 'the picks on the change selected since stay');
      await unmount(tester);
    });

    group('where the bookmarks land', () {
      Finder chip(String part, String name) => find.byKey(ValueKey<String>('inspector-composer-bookmark-$part-$name'));
      List<String?> notes(WidgetTester tester) => <String?>[
        for (final ZsMenuItem row
            in tester.widget<ZsSplitButton>(_split('inspector-composer-run')).entries.whereType<ZsMenuItem>())
          row.note,
      ];

      Future<void> openMenu(WidgetTester tester) async {
        await tester.tap(_part('inspector-composer-run-more'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      testWidgets('legacy true: the chip on the new working copy, the two lines; highlighting Commit moves the chip, '
          'the command and the placeholder until the highlight leaves', (tester) async {
        _atRefs = const <GraphRef>[GraphRef('feature'), GraphRef('feature', remote: 'origin')];
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('a.txt'));
        await type(tester, 'inspector-composer-summary', 'Fix');
        expect(inspector.composerBookmarks, <String>['feature'], reason: 'local bookmarks only');
        final Finder restChip = chip('rest', 'feature');
        final Finder selectedChip = chip('selected', 'feature');
        expect(restChip, findsOneWidget);
        expect(selectedChip, findsNothing);
        expect(
          find.byWidgetPredicate((w) => w is ZsTooltip && w.message == 'feature lands here'),
          findsOneWidget,
        );
        expect(notes(tester), <String>[
          'feature moves to the new working copy',
          'feature stays on this change, with what you picked',
        ]);

        await openMenu(tester);
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(find.text('jj commit')));
        await tester.pump();
        expect(selectedChip, findsOneWidget);
        expect(restChip, findsNothing);
        expect(shown(tester), 'jj commit -m Fix root-file:a.txt');
        expect(tester.widget<ZsTextField>(_id('inspector-composer-summary')).placeholder, 'Subject: what you did');
        expect(
          tester.widget<ZsSplitButton>(_split('inspector-composer-run')).cmd,
          'jj split -r wwwwwwww -m Fix root-file:a.txt',
          reason: "the run tooltip names the label's verb",
        );

        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(restChip, findsOneWidget);
        expect(shown(tester), 'jj split -r wwwwwwww -m Fix root-file:a.txt');

        // The keys move the same highlight; closing the menu returns the preview to the label's verb.
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.pump();
        expect(shown(tester), 'jj commit -m Fix root-file:a.txt');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(shown(tester), 'jj split -r wwwwwwww -m Fix root-file:a.txt');
        expect(restChip, findsOneWidget);
        await unmount(tester);
      });

      testWidgets('another change with a part, legacy true: a plain Split, the chips on the rest, no menu', (
        tester,
      ) async {
        await pump(tester, width: 1000);
        await tap(tester, box('src/a.dart'));
        expect(_split('inspector-composer-run'), findsNothing);
        expect(find.descendant(of: _button('inspector-composer-run'), matching: find.text('Split')), findsOneWidget);
        expect(chip('rest', 'main'), findsOneWidget);
        expect(chip('rest', 'dev'), findsOneWidget);
        expect(chip('selected', 'main'), findsNothing);
        await unmount(tester);
      });

      testWidgets('@ with nothing or everything picked: a plain Commit (all), the chip on the selected part', (
        tester,
      ) async {
        _atRefs = const <GraphRef>[GraphRef('feature')];
        await pump(tester, select: _at);
        expect(_split('inspector-composer-run'), findsNothing);
        expect(
          find.descendant(of: _button('inspector-composer-run'), matching: find.text('Commit all')),
          findsOneWidget,
        );
        expect(chip('selected', 'feature'), findsOneWidget);
        expect(chip('rest', 'feature'), findsNothing);
        inspector.pickAll();
        await tester.pump();
        expect(_split('inspector-composer-run'), findsNothing);
        expect(find.descendant(of: _button('inspector-composer-run'), matching: find.text('Commit')), findsOneWidget);
        expect(_tooltipOf(tester, 'inspector-composer-run'), (
          'Puts the picked parts into a change with this description; the rest stays in a new @ (Git: commit).',
          inspector.composerCommand,
        ));
        expect(chip('selected', 'feature'), findsOneWidget);
        await unmount(tester);
      });

      testWidgets('legacy false: the chip on the selected part; the rows carry no lines', (tester) async {
        _atRefs = const <GraphRef>[GraphRef('feature')];
        details.legacy = false;
        await pump(tester, select: _at);
        await tap(tester, box('b.txt'));
        expect(chip('selected', 'feature'), findsOneWidget);
        expect(chip('rest', 'feature'), findsNothing);
        expect(notes(tester), <String?>[null, null]);
        await unmount(tester);
      });

      testWidgets('Discard that goes with the picks under the pointer comes back not hot once the pointer left', (
        tester,
      ) async {
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('b.txt'));
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(_button('inspector-composer-discard')));
        await tester.pump();
        final Finder discarded = find.descendant(of: composer, matching: find.text('Discarded'));
        expect(discarded, findsOneWidget);
        inspector.clearPicks();
        await tester.pump();
        expect(_button('inspector-composer-discard'), findsNothing);
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        inspector.togglePick('b.txt');
        await tester.pump();
        await tester.pump();
        expect(_button('inspector-composer-discard'), findsOneWidget);
        expect(discarded, findsNothing, reason: 'the pointer is not on Discard any more');
        await unmount(tester);
      });

      testWidgets('Story 10.53: the pointer on Discard puts the chip on the Keeps row; leaving puts it back', (
        tester,
      ) async {
        // macOS shows hover highlights always; the test binding starts in touch mode.
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
        _atRefs = const <GraphRef>[GraphRef('feature')];
        details.legacy = false;
        await pump(tester, select: _at, width: 1000);
        await tap(tester, box('b.txt'));
        expect(chip('selected', 'feature'), findsOneWidget);
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(_button('inspector-composer-discard')));
        await tester.pump();
        expect(find.descendant(of: composer, matching: find.text('Discarded')), findsOneWidget);
        expect(chip('rest', 'feature'), findsOneWidget, reason: 'jj restore leaves the bookmark on the change');
        expect(chip('selected', 'feature'), findsNothing);
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(chip('selected', 'feature'), findsOneWidget);
        expect(chip('rest', 'feature'), findsNothing);
        await unmount(tester);
      });

      testWidgets('legacy unreadable: Split shows no chip and no lines; Commit still puts it on the selected part', (
        tester,
      ) async {
        _atRefs = const <GraphRef>[GraphRef('feature')];
        details.refuseLegacy = const ZanshinFfiException('jj.config_error', 'bad config');
        await pump(tester, select: _at);
        await tap(tester, box('b.txt'));
        final Finder selectedChip = chip('selected', 'feature');
        expect(selectedChip, findsNothing);
        expect(chip('rest', 'feature'), findsNothing);
        expect(notes(tester), <String?>[null, null]);
        expect(inspector.bookmarksLandOn(ComposerVerb.commit), ComposerPart.selected);
        await openMenu(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.pump();
        expect(selectedChip, findsOneWidget);
        await unmount(tester);
      });

      testWidgets('the setting is read at start and again after a config write', (tester) async {
        _atRefs = const <GraphRef>[GraphRef('feature')];
        await pump(tester, select: _at);
        await tap(tester, box('b.txt'));
        expect(chip('rest', 'feature'), findsOneWidget);
        final int reads = details.legacyReads;
        details.legacy = false;
        inspector.configChanged();
        await tester.pump();
        await tester.pump();
        expect(details.legacyReads, reads + 1);
        expect(chip('selected', 'feature'), findsOneWidget);
        await unmount(tester);
      });

      testWidgets('two names join with "and", three or more are counted', (tester) async {
        _atRefs = const <GraphRef>[GraphRef('a'), GraphRef('b')];
        final Finder bBox = box('b.txt');
        await pump(tester, select: _at);
        await tap(tester, bBox);
        final List<String?> twoNames = notes(tester);
        expect(twoNames, <String>[
          'a and b move to the new working copy',
          'a and b stay on this change, with what you picked',
        ]);
        await unmount(tester);
        _atRefs = const <GraphRef>[GraphRef('a'), GraphRef('b'), GraphRef('c')];
        await pump(tester, select: _at);
        await tap(tester, bBox);
        final List<String?> threeNames = notes(tester);
        expect(threeNames, <String>[
          '3 bookmarks move to the new working copy',
          '3 bookmarks stay on this change, with what you picked',
        ]);
        await unmount(tester);
      });

      testWidgets('busy: both parts of the composer split button are disabled with the reason', (tester) async {
        await pump(tester, select: _at);
        await tap(tester, box('b.txt'));
        actions.hold = Completer<void>();
        unawaited(graph.run(const GraphEdit(_mutable)));
        await tester.pump();
        final ZsSplitButton run = tester.widget<ZsSplitButton>(_split('inspector-composer-run'));
        expect(run.onPressed, isNull);
        expect(run.disabledReason, isNotNull);
        expect(run.menuDisabledReason, run.disabledReason);
        actions.hold!.complete();
        await tester.pump();
        await tester.pump();
        await unmount(tester);
      });
    });

    testWidgets('Story 10.51: nothing checked on @: Commit all runs bare jj commit, a file listed after opening too; '
        'Pick all checks every file', (tester) async {
      await pump(tester, select: _at);
      details.files[_at] = const <FileChange>[
        FileChange(path: 'a.txt', kind: FileChangeKind.added),
        FileChange(path: 'b.txt', kind: FileChangeKind.modified),
        FileChange(path: 'c.txt', kind: FileChangeKind.added),
      ];
      await reload(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(checked(tester, 'c.txt'), isFalse, reason: 'a file that arrived later is not picked either');
      expect(inspector.commitsAll, isTrue);
      expect(
        find.descendant(of: composer, matching: find.text('3 files')),
        findsOneWidget,
        reason: 'all selected',
      );
      expect(tester.widget<ZsButton>(_button('inspector-composer-run')).onPressed, isNotNull);
      expect(shown(tester), "jj commit -m ''");
      await tap(tester, box('Pick all'));
      expect(checked(tester, 'a.txt'), isTrue);
      expect(checked(tester, 'c.txt'), isTrue);
      await tap(tester, box('Unpick all'));
      await runIt(tester);
      final commit = actions.ran.single as GraphCommit;
      expect(commit.paths, isEmpty);
      expect(commit.hunks, isNull);
      expect(commit.command, "jj commit -m ''");
      await unmount(tester);
    });

    testWidgets('a path with `[` goes as a quoted fileset in the command and verbatim to the call', (tester) async {
      details.files[_at] = const <FileChange>[
        FileChange(path: 'a[1].txt', kind: FileChangeKind.added),
        FileChange(path: 'b.txt', kind: FileChangeKind.modified),
      ];
      await pump(tester, select: _at);
      await tap(tester, box('a[1].txt'));
      expect(shown(tester), 'jj split -r wwwwwwww -m \'\' \'root-file:"a[1].txt"\'');
      await runIt(tester);
      expect((actions.ran.single as GraphSplit).paths, <String>['a[1].txt']);
      await unmount(tester);
    });

    testWidgets('another change: none checked, no composer; one checked shows Split; it runs it by the full id', (
      tester,
    ) async {
      await pump(tester, width: 1000);
      await tester.pump(const Duration(milliseconds: 300));
      expect(checked(tester, 'src/a.dart'), isFalse);
      expect(checked(tester, 'src/new.dart'), isFalse);
      expect(composer, findsNothing);
      await tap(tester, box('src/a.dart'));
      expect(composer, findsOneWidget);
      expect(find.descendant(of: _button('inspector-composer-run'), matching: find.text('Split')), findsOneWidget);
      expect(_button('inspector-composer-cancel'), findsOneWidget);
      expect(
        tester.widget<ZsTextField>(_id('inspector-composer-summary')).placeholder,
        'Subject: what the picked parts do',
      );
      expect(find.descendant(of: composer, matching: find.text('Rest')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('keeps “about mmmmmmmmmmmm”')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('inspector-composer-hint')), findsNothing);
      await type(tester, 'inspector-composer-summary', 'Part');
      final String command = shown(tester);
      expect(command, 'jj split -r mmmmmmmm -m Part root-file:src/a.dart');
      await runIt(tester);
      final split = actions.ran.single as GraphSplit;
      expect(split.id, _mutable);
      expect(split.paths, <String>['src/a.dart']);
      expect(split.message, <String>['Part']);
      // The preview names the short id, the run (its Undo/Redo toast) the full one.
      expect(split.command, 'jj split -r $_mutable -m Part root-file:src/a.dart');
      expect(graph.selected, _mutable, reason: 'the selection stays');
      expect(checked(tester, 'src/a.dart'), isFalse, reason: 'done clears the checks');
      expect(composer, findsNothing);
      await unmount(tester);
    });

    testWidgets('Cancel unchecks everything and keeps the draft; the composer fades out', (tester) async {
      await pump(tester);
      await tap(tester, box('src/a.dart'));
      await type(tester, 'inspector-composer-summary', 'Part');
      await tester.tap(_button('inspector-composer-cancel'));
      await tester.pump();
      expect(checked(tester, 'src/a.dart'), isFalse);
      expect(composer, findsOneWidget, reason: 'the exit plays');
      await tester.pump(const Duration(milliseconds: 200));
      expect(composer, findsNothing);
      expect(inspector.composerDraftOf(_mutable)?.summary, 'Part');
      await unmount(tester);
    });

    testWidgets('an untouched composer that fades out keeps its fields when the description changes', (tester) async {
      await pump(tester);
      await tap(tester, box('src/a.dart'));
      final String before = tester.widget<EditableText>(field('inspector-composer-summary')).controller.text;
      await tester.tap(_button('inspector-composer-cancel'));
      await tester.pump();
      details.descriptions[_mutable] = 'newer\n';
      await reload(tester);
      expect(composer, findsOneWidget, reason: 'the exit still plays');
      expect(tester.widget<EditableText>(field('inspector-composer-summary')).controller.text, before);
      await tester.pump(const Duration(milliseconds: 300));
      await unmount(tester);
    });

    testWidgets('Story 10.40: split with everything picked shows only the hint and Cancel, keeps the draft, and runs '
        'nothing; one file less brings the fields back as typed', (tester) async {
      await pump(tester);
      final Finder aBox = box('src/a.dart');
      await tap(tester, aBox);
      await type(tester, 'inspector-composer-summary', 'Part');
      await type(tester, 'inspector-composer-details', 'More');
      await tap(tester, box('Pick all'));
      expect(inspector.splitsEverything, isTrue);
      expect(
        find.text(
          'Everything is picked — Split needs something left behind. To describe this change, click its description.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('will become empty'), findsNothing, reason: "the hint replaces jj's note");
      expect(find.descendant(of: composer, matching: find.byType(ZsTextField)), findsNothing);
      expect(_button('inspector-composer-run'), findsNothing);
      expect(find.byKey(const ValueKey<String>('inspector-composer-command')), findsNothing);
      expect(find.byKey(const ValueKey<String>('inspector-composer-result')), findsNothing);
      expect(_button('inspector-composer-cancel'), findsOneWidget);
      expect(await inspector.runComposer(), isNull);
      expect(actions.ran, isEmpty);
      expect(
        (inspector.composerAction! as GraphSplit).paths,
        <String>['src/a.dart', 'src/new.dart', 'src/old.dart'],
        reason: "a rename picked whole takes its source's removal (deferred I1)",
      );

      await tap(tester, aBox);
      expect(inspector.splitsEverything, isFalse);
      expect(tester.widget<ZsButton>(_button('inspector-composer-run')).onPressed, isNotNull);
      expect(find.byKey(const ValueKey<String>('inspector-composer-hint')), findsNothing);
      expect(tester.widget<ZsTextField>(_id('inspector-composer-summary')).controller!.text, 'Part');
      expect(tester.widget<ZsTextField>(_id('inspector-composer-details')).controller!.text, 'More');
      await unmount(tester);
    });

    testWidgets('Story 10.35: a long message is cut inside its quotes; the change id and both paths stay', (
      tester,
    ) async {
      // Discard, Cancel and Split share the footer with the line (Story 10.53).
      await pump(tester, width: 1200);
      await tap(tester, box('src/new.dart'));
      await type(tester, 'inspector-composer-summary', 'x' * 200);
      final String full = inspector.composerCommand!;
      expect(full, "jj split -r mmmmmmmm -m ${'x' * 200} root-file:src/new.dart root-file:src/old.dart");
      final String line = shown(tester);
      expect(line, startsWith("jj split -r mmmmmmmm -m 'x"));
      expect(line, endsWith("…' root-file:src/new.dart root-file:src/old.dart"));
      expect(line.length, lessThan(full.length));
      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('inspector-composer-command')),
          matching: find.byType(RichText),
        ),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: 'the cut line fits without an end ellipsis');
      expect(_tooltipOf(tester, 'inspector-composer-run').$2, full, reason: 'the tooltip keeps the full command');
      await unmount(tester);
    });

    testWidgets('Story 10.35: an untouched title form on @ closes after a commit once the selection leaves', (
      tester,
    ) async {
      await pump(tester, select: _at);
      await openForm(tester);
      final Finder summary = _id('inspector-summary');
      expect(summary, findsOneWidget);
      await type(tester, 'inspector-composer-summary', 'Fix');
      await runIt(tester);
      graph.select(_mutable);
      await tester.pump();
      await tester.pump();
      graph.select(_at);
      await tester.pump();
      await tester.pump();
      expect(summary, findsNothing);
      expect(_id('inspector-title'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets("a refusal keeps the draft and the checks; the composer shows jj's text in the warn colour", (
      tester,
    ) async {
      await pump(tester);
      await tap(tester, box('src/a.dart'));
      await type(tester, 'inspector-composer-summary', 'Part');
      actions.refuse = immutableError();
      await runIt(tester);
      final Text error = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('inspector-composer-error')),
          matching: find.byType(Text),
        ),
      );
      expect(error.data, 'Commit 1234567890ab is immutable');
      expect(error.style!.color, ZsColors.of(tester.element(composer)).warn);
      expect(checked(tester, 'src/a.dart'), isTrue);
      expect(inspector.composerDraftOf(_mutable)?.summary, 'Part');
      await tap(tester, box('src/new.dart'));
      expect(
        find.byKey(const ValueKey<String>('inspector-composer-error')),
        findsNothing,
        reason: 'a change clears it',
      );
      await unmount(tester);
    });

    testWidgets(
      "a refusal with a diagram of jj's: the marker stands under the part it marks, VoiceOver says the reason "
      'in words',
      (tester) async {
        await pump(tester);
        await tap(tester, box('src/a.dart'));
        await type(tester, 'inspector-composer-summary', 'Part');
        actions.refuse = ZanshinFfiException('jj.config_error', wideJjError);
        await runIt(tester);
        expectWideJjError(tester, find.byKey(const ValueKey<String>('inspector-composer-error')));
        expect(spokenIn(tester, composer), contains(contains(wideJjErrorSpoken)));
        await unmount(tester);
      },
    );

    testWidgets('a refusal that lands after the selection moved on shows in no composer', (tester) async {
      await pump(tester);
      await tap(tester, box('src/a.dart'));
      final hold = Completer<void>();
      actions
        ..hold = hold
        ..refuse = immutableError();
      final Future<GraphActionResult?> running = inspector.runComposer();
      graph.select(_at);
      await tester.pump();
      hold.complete();
      final GraphActionResult? result = await tester.runAsync<GraphActionResult?>(() => running);
      await tester.pump();
      expect(result, isA<GraphActionRefused>());
      expect(inspector.composerError, isNull, reason: "the refusal is the toast's, not @'s composer's");
      expect(find.byKey(const ValueKey<String>('inspector-composer-error')), findsNothing);
      await unmount(tester);
    });

    testWidgets("a described @ with untouched fields commits its description's paragraphs", (tester) async {
      details.descriptions[_at] = 'Fix it\n\nBecause.\n';
      await pump(tester, select: _at, width: 1000);
      expect(tester.widget<EditableText>(field('inspector-composer-summary')).controller.text, 'Fix it');
      expect(shown(tester), "jj commit -m 'Fix it' -m Because.");
      await runIt(tester);
      expect((actions.ran.single as GraphCommit).message, <String>['Fix it', 'Because.']);
      await unmount(tester);
    });

    testWidgets('the draft survives a selection change and a reload; the checks reset on the change only', (
      tester,
    ) async {
      await pump(tester);
      final Finder aBox = box('src/a.dart');
      final Finder summaryField = field('inspector-composer-summary');
      await tap(tester, aBox);
      await type(tester, 'inspector-composer-summary', 'Keep');
      graph.select(_at);
      await tester.pump();
      await tester.pump();
      graph.select(_mutable);
      await tester.pump();
      await tester.pump();
      expect(checked(tester, 'src/a.dart'), isFalse, reason: 'a selection change resets the checks');
      await tap(tester, aBox);
      final EditableText summaryBack = tester.widget<EditableText>(summaryField);
      expect(summaryBack.controller.text, 'Keep');
      await reload(tester);
      await tester.pump();
      expect(checked(tester, 'src/a.dart'), isTrue, reason: 'a reload keeps the still-listed checks');
      final EditableText summaryReloaded = tester.widget<EditableText>(summaryField);
      expect(summaryReloaded.controller.text, 'Keep');
      await unmount(tester);
    });

    testWidgets('Esc in a composer field with a draft only leaves the field; the next one closes the inspector', (
      tester,
    ) async {
      await pump(tester, select: _at);
      final Finder summaryField = field('inspector-composer-summary');
      await tester.tap(summaryField);
      await type(tester, 'inspector-composer-summary', 'x');
      final EditableText summaryTyped = tester.widget<EditableText>(summaryField);
      expect(summaryTyped.focusNode.hasFocus, isTrue);
      await esc(tester);
      expect(graph.selected, _at);
      final EditableText summaryAfterEsc = tester.widget<EditableText>(summaryField);
      expect(summaryAfterEsc.focusNode.hasFocus, isFalse);
      await esc(tester);
      expect(graph.selected, isNull);
      await unmount(tester);
    });

    double rise(WidgetTester tester) => tester
        .widget<Transform>(find.byKey(const ValueKey<String>('inspector-composer-motion')))
        .transform
        .getTranslation()
        .y;
    double opacity(WidgetTester tester) => tester
        .widget<ZsFade>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('inspector-composer-motion')),
            matching: find.byType(ZsFade),
          ),
        )
        .opacity;

    testWidgets('the composer keeps what it showed while it fades out after the last pick goes', (tester) async {
      final Finder aBox = box('src/a.dart');
      await pump(tester);
      await tester.tap(aBox);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final bool summaryOpen = field('inspector-composer-summary').evaluate().isNotEmpty;
      expect(_button('inspector-composer-discard'), findsOneWidget);
      await tester.tap(aBox);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacity(tester), lessThan(1), reason: 'still leaving');
      expect(_button('inspector-composer-discard'), findsOneWidget, reason: 'no empty-pick form while it leaves');
      expect(field('inspector-composer-summary').evaluate().isNotEmpty, summaryOpen);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey<String>('inspector-composer-motion')), findsNothing);
      await unmount(tester);
    });

    testWidgets('the composer rises 12 px and fades in; under reduce motion it only fades', (tester) async {
      final Finder aBox = box('src/a.dart');
      final Matcher raised = greaterThan(0);
      final Matcher translucent = lessThan(1);
      await pump(tester);
      await tester.tap(aBox);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(rise(tester), raised);
      expect(rise(tester), lessThanOrEqualTo(12));
      await tester.pump(const Duration(milliseconds: 300));
      expect(rise(tester), 0);
      expect(opacity(tester), 1);
      // Out it drifts back down as it fades.
      await tester.tap(_button('inspector-composer-cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(rise(tester), raised);
      expect(opacity(tester), translucent);
      await tester.pump(const Duration(milliseconds: 200));
      await unmount(tester);

      await pump(tester, appearance: const ZsAppearance(reduceMotion: true));
      await tester.tap(aBox);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(rise(tester), 0, reason: 'no movement');
      expect(opacity(tester), translucent, reason: 'the fade keeps its token');
      await tester.pump(const Duration(milliseconds: 300));
      await unmount(tester);
    });
  });

  group('hunk selection (Story 10.26)', () {
    const k1 = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
    const k2 = HunkKey(oldStart: 5, oldCount: 0, newStart: 5, newCount: 2);
    const k3 = HunkKey(oldStart: 10, oldCount: 1, newStart: 12, newCount: 0);
    const k4 = HunkKey(oldStart: 2, oldCount: 1, newStart: 2, newCount: 1);

    /// a.txt: three hunks, one section each (k1 ±1/1, k2 +2, k3 −1).
    FileDiff threeHunks(
      String path, {
      List<HunkKey> sections = const <HunkKey>[k1, k2, k3],
      String? symbol,
    }) => fileDiff(
      path,
      added: 3,
      removed: 2,
      fingerprint: 'f$path',
      sections: sections,
      hunks: <Hunk>[
        hunk(
          before: (start: 0, end: 1),
          after: (start: 0, end: 1),
          sections: const <HunkKey>[k1],
          lines: const <HunkLine>[
            HunkLine(kind: HunkLineKind.removed, text: 'a0\n', left: 1),
            HunkLine(kind: HunkLineKind.added, text: 'A0\n', right: 1),
          ],
        ),
        hunk(
          before: (start: 5, end: 5),
          after: (start: 5, end: 7),
          symbol: symbol,
          sections: const <HunkKey>[k2],
          lines: const <HunkLine>[
            HunkLine(kind: HunkLineKind.added, text: 'n1\n', right: 6),
            HunkLine(kind: HunkLineKind.added, text: 'n2\n', right: 7),
          ],
        ),
        hunk(
          before: (start: 10, end: 11),
          after: (start: 12, end: 12),
          sections: const <HunkKey>[k3],
          lines: const <HunkLine>[HunkLine(kind: HunkLineKind.removed, text: 'gone\n', left: 11)],
        ),
      ],
    );

    setUp(() {
      details.files[_at] = const <FileChange>[
        FileChange(path: 'a.txt', kind: FileChangeKind.modified),
        FileChange(path: 'b.sh', kind: FileChangeKind.modified),
        FileChange(path: 'd.txt', kind: FileChangeKind.added),
        FileChange(path: 'new.txt', kind: FileChangeKind.renamed, fromPath: 'old.txt'),
      ];
      details.fileDiffs[_at] = <FileDiff>[
        threeHunks('a.txt'),
        fileDiff(
          'b.sh',
          added: 1,
          removed: 1,
          fingerprint: 'fbsh',
          modeChange: true,
          sections: const <HunkKey>[k4],
          hunks: <Hunk>[
            hunk(
              before: (start: 2, end: 3),
              after: (start: 2, end: 3),
              sections: const <HunkKey>[k4],
              lines: const <HunkLine>[
                HunkLine(kind: HunkLineKind.removed, text: 'echo a\n', left: 3),
                HunkLine(kind: HunkLineKind.added, text: 'echo b\n', right: 3),
              ],
            ),
          ],
        ),
        fileDiff(
          'd.txt',
          kind: FileChangeKind.added,
          added: 2,
          fingerprint: 'fd',
          hunks: <Hunk>[
            hunk(
              before: (start: 0, end: 0),
              after: (start: 0, end: 2),
              lines: const <HunkLine>[
                HunkLine(kind: HunkLineKind.added, text: 'd1\n'),
                HunkLine(kind: HunkLineKind.added, text: 'd2\n'),
              ],
            ),
          ],
        ),
        fileDiff('new.txt', kind: FileChangeKind.renamed, fingerprint: 'fn'),
      ];
      details.descriptions[_at] = '';
      details.files[_mutable] = const <FileChange>[FileChange(path: 'm.txt', kind: FileChangeKind.modified)];
      details.fileDiffs[_mutable] = <FileDiff>[threeHunks('m.txt')];
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    Finder checkbox(String identifier) => find.byWidgetPredicate((w) => w is ZsCheckbox && w.identifier == identifier);
    // Story 10.43: no hunk header; a hunk of one part has its one part checkbox.
    Finder hunkBox(int i) => checkbox('inspector-part-check').at(i);
    Finder fileBox(String label) => find.byWidgetPredicate((w) => w is ZsCheckbox && w.label == label);
    bool? state(WidgetTester tester, Finder box) => tester.widget<ZsCheckbox>(box).value;
    bool? selectAll(WidgetTester tester) => state(tester, checkbox('inspector-select-all'));
    String shown(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey<String>('inspector-composer-command'))).data!;
    final Finder composer = find.byKey(const ValueKey<String>('inspector-composer'));

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await settle(tester);
    }

    Future<void> focusFile(WidgetTester tester, String path) async {
      // The row (the diff bar names the focused path too); the list scrolls on its own.
      await tester.ensureVisible(_fileRow(path));
      await tester.pump();
      await tester.tap(_fileRow(path));
      await settle(tester);
    }

    Future<void> runIt(WidgetTester tester) async {
      final Finder run = _button('inspector-composer-run');
      await tester.ensureVisible(run);
      await tester.tap(run);
      await settle(tester);
    }

    /// Opens @ (Story 10.51: nothing checked) and checks every file.
    Future<void> pumpAtAll(WidgetTester tester) async {
      await pump(tester, select: _at);
      await settle(tester);
      inspector.pickAll();
      await settle(tester);
    }

    // The pick column of the hunk at [i]'s first part (Hunk Grip Study): `--accent-line` while picked.
    Color? edgeOf(WidgetTester tester, int i) => _pickOf(tester, find.byType(InspectorDiffHunk).at(i));

    String filesOf(HunkChoice? hunks) => <String>[
      for (final FileSelection f in hunks!.files)
        '${f.path}:${f.whole ? 'whole' : '${f.mode ? 'mode+' : ''}${f.hunks.map((k) => k.oldStart).join(',')}'}',
    ].join(' ');

    testWidgets('Story 10.27: diffDragOf — a row or a part alone, the whole selection once it holds them', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      // A file row without a pick: that file whole.
      final GraphDiffDrag row = inspector.diffDragOf('m.txt')!;
      expect(row.key, _mutable);
      expect(row.whole, isTrue);
      expect(row.paths, <String>['m.txt']);
      expect(row.hunks, isNull);
      expect(row.status, 'M');
      expect((row.added, row.removed), (3, 2));
      expect(row.what, const GraphDiffWhat(files: 1, hunks: 3, whole: true, name: 'm.txt'));
      expect((row.source as SelectionDropSource).paths, <String>['m.txt']);
      expect(row.left, <String>['t$_mutable-'], reason: "the entry's parentTreeIds");
      // A part without a pick: that part alone.
      final GraphDiffDrag part = inspector.diffDragOf('m.txt', part: const <HunkKey>[k2], symbol: 'fn two')!;
      expect(part.whole, isFalse);
      expect(filesOf(part.hunks), 'm.txt:5');
      expect(part.what, const GraphDiffWhat(files: 1, hunks: 1, whole: false, name: 'm.txt'));
      expect(part.symbol, 'fn two');
      expect((part.added, part.removed), (2, 0));

      // @ with a.txt partial (k1, k3) and the rest whole: any picked row or a fully picked part carries it all.
      graph.select(_at);
      await settle(tester);
      if (!inspector.isPicked('a.txt')) {
        inspector.pickAll();
      }
      inspector.togglePart('a.txt', k2);
      final GraphDiffDrag all = inspector.diffDragOf('b.sh')!;
      expect(filesOf(all.hunks), 'a.txt:0,10 b.sh:whole d.txt:whole new.txt:whole old.txt:whole');
      expect(all.what, const GraphDiffWhat(files: 4, hunks: 5, whole: false));
      expect(all.status, isNull);
      expect(graphDiffLabel(AppLocalizationsEn(), all.what), '5 parts from 4 files');
      expect(filesOf(inspector.diffDragOf('a.txt', part: const <HunkKey>[k1])!.hunks), filesOf(all.hunks));
      // An unpicked part of a picked file: that part alone.
      expect(filesOf(inspector.diffDragOf('a.txt', part: const <HunkKey>[k2])!.hunks), 'a.txt:5');
      await unmount(tester);
    });

    testWidgets('Story 10.53: a partial Discard keeps the complement — unpicked sections, mode and files — as -i', (
      tester,
    ) async {
      await pump(tester, select: _at);
      await settle(tester);
      inspector
        ..togglePart('a.txt', k2)
        ..toggleMode('b.sh');
      await settle(tester);
      expect(inspector.discardCommand, 'jj restore -i');
      final GraphRestore action = inspector.discardAction!;
      expect(filesOf(action.keep), 'a.txt:0,10 b.sh:2 d.txt:whole new.txt:whole old.txt:whole');
      expect(action.keep!.left, <String>['t$_at-']);
      expect(action.right, <String>['t$_at']);
      expect((action.changesIn, action.paths.isEmpty), (null, true));
      expect(action.what, const GraphDiffWhat(files: 2, hunks: 2, whole: false));

      // A refusal is toasted elsewhere: the picks stay, and so does the hot preview under the pointer.
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      final Finder discarded = find.byKey(const ValueKey<String>('inspector-composer-discarded'));
      actions.refuse = const ZanshinFfiException('jj.stale_selection', 'stale');
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(_button('inspector-composer-discard')));
      await tester.pump();
      expect(discarded, findsOneWidget);
      await mouse.down(tester.getCenter(_button('inspector-composer-discard')));
      await mouse.up();
      await settle(tester);
      expect(actions.ran.single, isA<GraphRestore>());
      expect(inspector.pickedCount, 2);
      expect(inspector.composerError, isNull);
      expect(discarded, findsOneWidget, reason: 'the pointer is still on Discard');
      await mouse.moveTo(Offset.zero);
      await tester.pump();

      // A whole pick is left out of what stays; another change takes -c.
      actions.refuse = null;
      inspector
        ..togglePart('a.txt', k2)
        ..togglePick('a.txt');
      expect(filesOf(inspector.discardAction!.keep), 'b.sh:2 d.txt:whole new.txt:whole old.txt:whole');
      await tester.tap(_button('inspector-composer-discard'));
      await settle(tester);
      expect(filesOf((actions.ran.last as GraphRestore).keep), 'b.sh:2 d.txt:whole new.txt:whole old.txt:whole');
      expect(inspector.pickedCount, 0);
      graph.select(_mutable);
      await settle(tester);
      inspector.togglePart('m.txt', k1);
      expect(inspector.discardCommand, 'jj restore -c mmmmmmmm -i');
      expect(filesOf(inspector.discardAction!.keep), 'm.txt:5,10');
      expect(inspector.discardAction!.changesIn, _mutable);
      await unmount(tester);
    });

    testWidgets('Story 10.27: a part of a one-part file is the file whole', (tester) async {
      details.fileDiffs[_mutable] = <FileDiff>[
        threeHunks('m.txt', sections: const <HunkKey>[k1]),
      ];
      await pump(tester);
      await settle(tester);
      final GraphDiffDrag drag = inspector.diffDragOf('m.txt', part: const <HunkKey>[k1], symbol: 'fn')!;
      expect(drag.whole, isTrue);
      expect(drag.paths, <String>['m.txt']);
      expect(drag.what.name, 'm.txt');
      await unmount(tester);
    });

    testWidgets(
      'Story 10.27: a file row and a part strip drag past 5 px; the rows and hunks lift; a click still works',
      (
        tester,
      ) async {
        await pump(tester);
        await settle(tester);
        double opacityIn(Finder of) => tester
            .widget<AnimatedOpacity>(find.descendant(of: of, matching: find.byType(AnimatedOpacity)).first)
            .opacity;
        final Offset from = tester.getCenter(_fileRow('m.txt'));
        final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
        await mouse.moveBy(const Offset(4, 0));
        await tester.pump();
        expect(graph.drag.payload, isNull, reason: 'within the 5 px threshold');
        await mouse.moveBy(const Offset(2, 0));
        await tester.pump();
        final GraphDragPayload? dragged = graph.drag.payload;
        expect(dragged, isA<GraphDiffDrag>().having((d) => d.paths, 'paths', <String>['m.txt']));
        await tester.pump(const Duration(milliseconds: 300));
        expect(opacityIn(_fileRow('m.txt')), graphLiftedOpacity);
        expect(
          find
              .descendant(of: _fileRow('m.txt'), matching: find.byType(CustomPaint))
              .evaluate()
              .any(
                (e) => (e.widget as CustomPaint).foregroundPainter is GraphLiftedPainter,
              ),
          isTrue,
        );
        for (var i = 0; i < 3; i++) {
          expect(opacityIn(find.byType(InspectorDiffHunk).at(i)), graphLiftedOpacity, reason: 'the whole file lifts');
        }
        await mouse.up();
        await tester.pump(const Duration(milliseconds: 300));
        expect(graph.drag.payload, isNull, reason: 'released on nothing');
        expect(opacityIn(_fileRow('m.txt')), 1);
        expect(actions.ran, isEmpty);

        // A part's grip strip drags that part; only its hunk lifts.
        final Offset strip = tester.getCenter(_gripOf(1));
        final TestGesture part = await tester.startGesture(strip, kind: PointerDeviceKind.mouse);
        await part.moveBy(const Offset(0, 6));
        await tester.pump();
        expect(filesOf((graph.drag.payload! as GraphDiffDrag).hunks), 'm.txt:5');
        await tester.pump(const Duration(milliseconds: 300));
        expect(opacityIn(find.byType(InspectorDiffHunk).at(1)), graphLiftedOpacity);
        expect(opacityIn(find.byType(InspectorDiffHunk).at(0)), 1);
        expect(opacityIn(_fileRow('m.txt')), graphLiftedOpacity, reason: 'its file row lifts too');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(graph.drag.payload, isNull);
        await part.up();
        await settle(tester);

        // A part's checkbox does not drag (Hunk Grip Study): a press that moves starts nothing and picks nothing.
        final TestGesture onBox = await tester.startGesture(
          tester.getCenter(hunkBox(1)),
          kind: PointerDeviceKind.mouse,
        );
        await onBox.moveBy(const Offset(0, 6));
        await tester.pump();
        expect(graph.drag.payload, isNull, reason: 'the checkbox is no drag source');
        await onBox.up();
        await settle(tester);
        expect(state(tester, hunkBox(1)), isFalse);

        // A click still toggles the part and focuses a row.
        await tap(tester, hunkBox(1));
        expect(state(tester, hunkBox(1)), isTrue);
        expect(graph.drag.payload, isNull);
        expect(actions.ran, isEmpty);
        await unmount(tester);
      },
    );

    testWidgets('Esc during a drag with focus in the inspector only cancels the drag', (tester) async {
      await pump(tester);
      await settle(tester);
      final String? selected = graph.selected;
      expect(selected, isNotNull);
      // Esc while a part drags, with focus inside the inspector, whose own Esc clears the picks, then the selection.
      Future<void> escDuringDrag() async {
        final Finder leaf = find
            .descendant(of: _button('inspector-abandon'), matching: find.byWidgetPredicate((_) => true))
            .last;
        Focus.of(tester.element(leaf)).requestFocus();
        await tester.pump();
        final TestGesture part = await tester.startGesture(
          tester.getCenter(_gripOf(1)),
          kind: PointerDeviceKind.mouse,
        );
        await part.moveBy(const Offset(0, 6));
        await tester.pump();
        expect(graph.drag.payload, isNotNull);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(graph.drag.payload, isNull);
        await part.up();
        await settle(tester);
      }

      await tap(tester, hunkBox(1));
      await escDuringDrag();
      expect(state(tester, hunkBox(1)), isTrue, reason: 'the Esc belonged to the drag, the pick stays');
      await tap(tester, hunkBox(1));
      await escDuringDrag();
      expect(graph.selected, selected, reason: 'the Esc belonged to the drag, the selection stays');
      await unmount(tester);
    });

    testWidgets('Hunk Grip Study: a mouse moving 1 px at a time from a part strip starts its drag', (tester) async {
      await pump(tester);
      await settle(tester);
      for (final step in const <Offset>[Offset(0, 1), Offset(1, 0), Offset(-1, 0)]) {
        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(_gripOf(1)),
          kind: PointerDeviceKind.mouse,
        );
        for (var i = 0; i < 8; i++) {
          await mouse.moveBy(step);
          await tester.pump();
        }
        expect(graph.drag.payload, isA<GraphDiffDrag>(), reason: 'moving by $step');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await mouse.up();
        await settle(tester);
        expect(graph.drag.payload, isNull);
      }
      await unmount(tester);
    });

    testWidgets("Story 10.27: a part strip's drag ghost shows its hunk's symbol", (tester) async {
      details.fileDiffs[_mutable] = <FileDiff>[threeHunks('m.txt', symbol: 'fn two')];
      await pump(tester, withGraph: true);
      await settle(tester);
      final TestGesture part = await tester.startGesture(tester.getCenter(_gripOf(1)), kind: PointerDeviceKind.mouse);
      await part.moveBy(const Offset(0, 6));
      await tester.pump();
      final payload = graph.drag.payload! as GraphDiffDrag;
      expect(filesOf(payload.hunks), 'm.txt:5');
      Finder inGhost(String text) => find.descendant(of: find.byType(ZsDragGhost), matching: find.text(text));
      expect(inGhost('fn two'), findsOneWidget);
      expect(inGhost(graphDiffLabel(AppLocalizationsEn(), payload.what)), findsNothing, reason: 'the symbol wins');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(graph.drag.payload, isNull);
      expect(find.byType(ZsDragGhost), findsNothing);
      await part.up();
      await settle(tester);

      // A hunk without a symbol: the ghost falls back to the label.
      final TestGesture plain = await tester.startGesture(tester.getCenter(_gripOf(0)), kind: PointerDeviceKind.mouse);
      await plain.moveBy(const Offset(0, 6));
      await tester.pump();
      final plainPayload = graph.drag.payload! as GraphDiffDrag;
      expect(inGhost(graphDiffLabel(AppLocalizationsEn(), plainPayload.what)), findsOneWidget);
      expect(inGhost('fn two'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(graph.drag.payload, isNull);
      await plain.up();
      await settle(tester);
      await unmount(tester);
    });

    testWidgets('Story 10.27: a combine drop opens the squash form on T; Save runs the drop with the edited text', (
      tester,
    ) async {
      details.combined = 'A\n\nB\n';
      await pump(tester, select: _at);
      await settle(tester);
      expect(graph.drag.combine, isNotNull, reason: 'the inspector handles combine rows');
      const what = GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'a.txt');
      const drop = GraphSquash(from: <String>[_at], into: _mutable, paths: <String>['a.txt'], what: what);
      await graph.drag.combine!(drop, 'jj squash --from wwwwwwww --into mmmmmmmm root-file:a.txt');
      await settle(tester);
      expect(graph.selected, _mutable, reason: 'the inspector selects T');
      expect(details.plannedSquashes.single.from, <String>[_at]);
      expect(details.plannedSquashes.single.paths, <String>['a.txt']);
      expect(find.text('jj squash --from wwwwwwww --into mmmmmmmm root-file:a.txt'), findsOneWidget);
      expect(actions.ran, isEmpty);
      // Cancel runs nothing.
      await tester.tap(_button('inspector-cancel'));
      await settle(tester);
      expect(actions.ran, isEmpty);
      await graph.drag.combine!(drop, 'jj squash --from wwwwwwww --into mmmmmmmm root-file:a.txt');
      await settle(tester);
      await tester.enterText(
        find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText)),
        'mine',
      );
      await settle(tester);
      expect(find.text('jj squash --from wwwwwwww --into mmmmmmmm root-file:a.txt'), findsOneWidget);
      await tester.tap(_button('inspector-save'));
      await settle(tester);
      final squash = actions.ran.single as GraphSquash;
      expect(squash.from, <String>[_at]);
      expect(squash.into, _mutable);
      expect(squash.paths, <String>['a.txt']);
      expect(squash.editedDescription, 'mine\n\nB\n');
      expect(squash.what, what);
      expect(_id('inspector-summary'), findsNothing);

      // No combined description: it runs at once.
      details.combined = null;
      await graph.drag.combine!(drop, 'x');
      await settle(tester);
      expect(actions.ran, hasLength(2));
      expect((actions.ran.last as GraphSquash).editedDescription, isNull);
      await unmount(tester);
    });

    testWidgets('Story 10.51: @ opens with no file or part checked; Pick all checks every part, the selected look on '
        'each', (tester) async {
      await pump(tester, select: _at);
      await settle(tester);
      expect(inspector.focusedPath, 'a.txt');
      expect(state(tester, fileBox('a.txt')), isFalse);
      expect(selectAll(tester), isFalse);
      expect(hunkBox(0), findsOneWidget);
      expect(checkbox('inspector-part-check'), findsNWidgets(3), reason: 'one box per part, one part per hunk');
      expect(find.byKey(const ValueKey<String>('inspector-hunk-header')), findsNothing, reason: 'no hunk header');
      for (var i = 0; i < 3; i++) {
        expect(state(tester, hunkBox(i)), isFalse);
      }
      inspector.pickAll();
      await settle(tester);
      expect(selectAll(tester), isTrue);
      for (var i = 0; i < 3; i++) {
        expect(state(tester, hunkBox(i)), isTrue);
      }
      final ZsColors colors = ZsColors.of(tester.element(composer));
      expect(edgeOf(tester, 0), colors.accentLine);
      await unmount(tester);
    });

    testWidgets('uncheck hunk 2: file and select-all mixed, `-i` in the preview, one tree-arm commit; recheck: '
        'paths arm again', (tester) async {
      await pumpAtAll(tester);
      final Finder secondPart = hunkBox(1);
      final Finder aFile = fileBox('a.txt');
      await tap(tester, secondPart);
      expect(state(tester, secondPart), isFalse);
      expect(state(tester, hunkBox(0)), isTrue);
      expect(state(tester, aFile), isNull, reason: 'mixed');
      expect(selectAll(tester), isNull, reason: 'mixed');
      final ZsColors colors = ZsColors.of(tester.element(composer));
      expect(edgeOf(tester, 1)!.a, 0, reason: "an unpicked part's pick column is clear");
      expect(edgeOf(tester, 0), colors.accentLine);
      // A part on @: the button splits, Commit is the chevron's alternative.
      expect(shown(tester), "jj split -r wwwwwwww -i -m ''");
      // Selected: every file has a pick (a.txt k1+k3: +1 −2, b.sh ±1, d.txt +2); Rest: a.txt's k2 (+2).
      expect(find.descendant(of: composer, matching: find.text('4 files')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('+4')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('−3')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('1 file')), findsOneWidget);
      expect(find.descendant(of: composer, matching: find.text('+2')), findsOneWidget);

      expect(
        (inspector.composerAction! as GraphSplit).hunks!.files.map((f) => f.path),
        <String>['a.txt', 'b.sh', 'd.txt', 'new.txt', 'old.txt'],
      );
      final commit = inspector.composerActionAs(ComposerVerb.commit)! as GraphCommit;
      expect(commit.paths, isEmpty);
      expect(commit.hunks!.left, <String>['t$_at-'], reason: "the entry's parentTreeIds");
      expect(
        filesOf(commit.hunks),
        'a.txt:0,10 b.sh:whole d.txt:whole new.txt:whole old.txt:whole',
        reason: "keys in section order; a rename whole takes its source's removal",
      );
      expect(commit.command, "jj commit -i -m ''");

      await tap(tester, secondPart);
      expect(state(tester, aFile), isTrue, reason: 'full again: whole');
      expect(selectAll(tester), isTrue);
      expect(shown(tester), "jj commit -m ''", reason: 'no -i for an all-whole selection');
      expect((inspector.composerAction! as GraphCommit).hunks, isNull);
      await runIt(tester);
      final ran = actions.ran.single as GraphCommit;
      expect(ran.hunks, isNull);
      expect(ran.paths, isEmpty);
      await unmount(tester);
    });

    testWidgets('mode only: unchecking the content hunk keeps the mode → modeAndHunks(b.sh, [])', (tester) async {
      await pumpAtAll(tester);
      await focusFile(tester, 'b.sh');
      expect(inspector.focusedPath, 'b.sh');
      final Finder modeBox = checkbox('inspector-mode-check');
      final Finder bshFile = fileBox('b.sh');
      final Matcher keepsMode = contains('b.sh:mode+');
      expect(state(tester, modeBox), isTrue);
      await tap(tester, hunkBox(0));
      expect(state(tester, bshFile), isNull);
      expect(state(tester, modeBox), isTrue);
      final commit = inspector.composerActionAs(ComposerVerb.commit)! as GraphCommit;
      expect(filesOf(commit.hunks), keepsMode);
      expect(filesOf((inspector.composerAction! as GraphSplit).hunks), keepsMode);
      final FileSelection bsh = commit.hunks!.files.firstWhere(
        (f) => f.path == 'b.sh',
      );
      expect((bsh.mode, bsh.whole), (true, false));
      expect(bsh.hunks, isEmpty);
      // The mode off too: nothing of the file is left, its pick goes.
      await tap(tester, modeBox);
      expect(state(tester, bshFile), isFalse);
      expect(inspector.hasPick('b.sh'), isFalse);
      await unmount(tester);
    });

    testWidgets('a whole-only file and an immutable change take no hunk checkboxes', (tester) async {
      await pump(tester, select: _at);
      await settle(tester);
      await focusFile(tester, 'd.txt');
      final Finder partBoxes = checkbox('inspector-part-check');
      expect(find.text('d1'), findsOneWidget, reason: 'its hunk shows');
      expect(partBoxes, findsNothing);
      expect(checkbox('inspector-mode-check'), findsNothing);
      await unmount(tester);

      details.files[_left] = const <FileChange>[FileChange(path: 'm.txt', kind: FileChangeKind.modified)];
      details.fileDiffs[_left] = <FileDiff>[threeHunks('m.txt')];
      await pump(tester, select: _left);
      await settle(tester);
      expect(find.text('gone'), findsOneWidget, reason: 'the diff shows');
      expect(partBoxes, findsNothing);
      expect(checkbox('inspector-file-check'), findsNothing, reason: 'no file box either');
      expect(checkbox('inspector-select-all'), findsNothing);
      await unmount(tester);
    });

    testWidgets("the dimmed previous file's diff takes no hunk or mode checkboxes", (tester) async {
      await pump(tester, select: _at);
      await settle(tester);
      final Finder partBoxes = checkbox('inspector-part-check');
      final Finder modeBox = checkbox('inspector-mode-check');
      expect(partBoxes, findsNWidgets(3));
      details.holdDiff = true;
      await focusFile(tester, 'b.sh');
      expect(inspector.previousDiff, isNotNull);
      expect(partBoxes, findsNothing);
      expect(modeBox, findsNothing);
      details.heldDiffs.single.$3.complete(details.diffOf(_at, paths: <String>['b.sh']));
      await settle(tester);
      expect(inspector.previousDiff, isNull);
      expect(modeBox, findsOneWidget);
      expect(partBoxes, findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a renamed file with a mode change stays whole-only; a binary one shows its mode row', (tester) async {
      details.files[_at] = <FileChange>[
        ...details.files[_at]!,
        const FileChange(path: 'bin.dat', kind: FileChangeKind.modified),
      ];
      details.fileDiffs[_at] = <FileDiff>[
        for (final FileDiff file in details.fileDiffs[_at]!)
          if (file.path == 'new.txt')
            fileDiff('new.txt', kind: FileChangeKind.renamed, fingerprint: 'fn', modeChange: true)
          else
            file,
        fileDiff('bin.dat', binary: true, modeChange: true, fingerprint: 'fbin'),
      ];
      await pumpAtAll(tester);
      await focusFile(tester, 'new.txt');
      expect(inspector.focusedPath, 'new.txt');
      expect(inspector.hunkable('new.txt'), isFalse);
      final Finder modeBox = checkbox('inspector-mode-check');
      expect(modeBox, findsNothing);
      await focusFile(tester, 'bin.dat');
      expect(find.text('Binary file'), findsOneWidget);
      expect(state(tester, modeBox), isTrue);
      await tap(tester, modeBox);
      expect(state(tester, fileBox('bin.dat')), isFalse, reason: 'nothing of it is left picked');
      await unmount(tester);
    });

    testWidgets('a toggle on a diff shown from before a reload adds only keys of the current sections', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      await tap(tester, hunkBox(0));
      // A reload drops k2's section while the shown diff (held) still has it.
      const k5 = HunkKey(oldStart: 20, oldCount: 1, newStart: 20, newCount: 1);
      details
        ..fileDiffs[_mutable] = <FileDiff>[
          threeHunks('m.txt', sections: const <HunkKey>[k1, k3, k5]),
        ]
        ..holdDiff = true;
      await reload(tester);
      await settle(tester);
      final Finder secondPart = hunkBox(1);
      await tap(tester, secondPart);
      expect(state(tester, secondPart), isFalse, reason: 'the stale k2 is not added, so it does not show checked');
      expect(filesOf((inspector.composerAction! as GraphSplit).hunks), 'm.txt:0');
      await unmount(tester);
    });

    testWidgets('another change: one hunk checked shows Split with `-i`; it runs with the tree', (tester) async {
      await pump(tester, width: 1000);
      await settle(tester);
      expect(composer, findsNothing);
      final Finder firstPart = hunkBox(0);
      expect(state(tester, firstPart), isFalse);
      await tap(tester, firstPart);
      expect(state(tester, fileBox('m.txt')), isNull);
      expect(composer, findsOneWidget);
      expect(shown(tester), "jj split -r mmmmmmmm -i -m 'about mmmmmmmmmmmm'");
      expect(find.byKey(const ValueKey<String>('inspector-composer-hint')), findsNothing);
      await runIt(tester);
      final split = actions.ran.single as GraphSplit;
      expect(split.id, _mutable);
      expect(split.paths, isEmpty);
      expect(filesOf(split.hunks), 'm.txt:0');
      expect(split.hunks!.left, <String>['t$_mutable-']);
      expect(split.command, "jj split -r $_mutable -i -m 'about mmmmmmmmmmmm'");
      expect(inspector.pickedCount, 0, reason: 'done clears the picks');
      await unmount(tester);
    });

    testWidgets('a rename picked whole in the paths arm: both paths, in the command too', (tester) async {
      await pumpAtAll(tester);
      await tap(tester, fileBox('d.txt'));
      final commit = inspector.composerActionAs(ComposerVerb.commit)! as GraphCommit;
      expect(commit.hunks, isNull);
      expect(commit.paths, <String>['a.txt', 'b.sh', 'new.txt', 'old.txt']);
      expect(commit.command, "jj commit -m '' root-file:a.txt root-file:b.sh root-file:new.txt root-file:old.txt");
      expect(
        shown(tester),
        "jj split -r wwwwwwww -m '' root-file:a.txt root-file:b.sh root-file:new.txt root-file:old.txt",
      );
      await unmount(tester);
    });

    testWidgets('the three states: a file toggle from mixed takes it whole, select-all from mixed takes every file '
        'whole, from all clears', (tester) async {
      await pumpAtAll(tester);
      final Finder firstPart = hunkBox(0);
      final Finder thirdPart = hunkBox(2);
      final Finder aFile = fileBox('a.txt');
      final Finder allBox = checkbox('inspector-select-all');
      await tap(tester, thirdPart);
      expect(state(tester, aFile), isNull);
      await tap(tester, aFile);
      expect(state(tester, aFile), isTrue);
      expect(state(tester, thirdPart), isTrue);
      await tap(tester, aFile);
      expect(state(tester, aFile), isFalse);
      expect(state(tester, firstPart), isFalse);
      expect(selectAll(tester), isNull, reason: 'some files whole, one not');
      await tap(tester, firstPart);
      await tap(tester, allBox);
      expect(selectAll(tester), isTrue);
      expect(state(tester, aFile), isTrue);
      await tap(tester, allBox);
      expect(selectAll(tester), isFalse);
      expect(inspector.pickedCount, 0);
      await unmount(tester);
    });

    testWidgets('Space on a focused hunk checkbox toggles it', (tester) async {
      await pumpAtAll(tester);
      final Finder secondPart = hunkBox(1);
      await tester.ensureVisible(secondPart);
      // The box's own focus node: the nearest one above its innermost widget.
      final FocusNode node = Focus.of(
        tester.element(find.descendant(of: secondPart, matching: find.byWidgetPredicate((_) => true)).last),
      );
      expect(node.skipTraversal, isFalse, reason: 'the hunk checkbox is a Tab stop');
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      expect(state(tester, secondPart), isFalse);
      await unmount(tester);
    });

    testWidgets('a reload re-maps a partial pick by key: a kept key stays picked, a dropped one goes', (tester) async {
      await pump(tester);
      await settle(tester);
      await tap(tester, hunkBox(0));
      await tap(tester, hunkBox(1));
      final splitBefore = inspector.composerAction! as GraphSplit;
      expect(filesOf(splitBefore.hunks), 'm.txt:0,5');
      // m.txt was edited elsewhere: k2's section is gone, a new one came.
      const k5 = HunkKey(oldStart: 20, oldCount: 1, newStart: 20, newCount: 1);
      details.fileDiffs[_mutable] = <FileDiff>[
        threeHunks('m.txt', sections: const <HunkKey>[k1, k3, k5]),
      ];
      await reload(tester);
      await settle(tester);
      final splitAfterReload = inspector.composerAction! as GraphSplit;
      expect(filesOf(splitAfterReload.hunks), 'm.txt:0', reason: 'k1 stays, k2 went');
      expect(state(tester, fileBox('m.txt')), isNull);
      await unmount(tester);
    });

    testWidgets("a stale refusal shows jj's text; draft and picks stay", (tester) async {
      await pump(tester);
      await settle(tester);
      final Finder firstPart = hunkBox(0);
      await tap(tester, firstPart);
      actions.refuse = const ZanshinFfiException('jj.stale_selection', 'The selection was made against another tree');
      await runIt(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('inspector-composer-error')),
          matching: find.text('The selection was made against another tree'),
        ),
        findsOneWidget,
      );
      expect(state(tester, fileBox('m.txt')), isNull, reason: 'the picks stay');
      expect(state(tester, firstPart), isTrue);
      await tap(tester, hunkBox(1));
      expect(find.byKey(const ValueKey<String>('inspector-composer-error')), findsNothing, reason: 'an edit clears it');
      await unmount(tester);
    });

    testWidgets('Esc on another change with picks clears them and keeps the panel; the next Esc closes it', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      await tap(tester, hunkBox(0));
      expect(inspector.pickedCount, 1);
      // The keyboard in the inspector: the file list.
      await focusFile(tester, 'm.txt');
      await esc(tester);
      expect(inspector.pickedCount, 0);
      expect(graph.selected, _mutable);
      await esc(tester);
      expect(graph.selected, isNull);
      await unmount(tester);
    });

    group('Story 10.42: checkboxes on demand', () {
      double opacity(WidgetTester tester, Finder box) =>
          tester.widget<AnimatedOpacity>(find.ancestor(of: box, matching: find.byType(AnimatedOpacity)).first).opacity;

      /// @ with b.sh and d.txt unpicked and a.txt's second hunk unpicked: some boxes off, some on, one mixed.
      Future<void> mixed(WidgetTester tester) async {
        await pumpAtAll(tester);
        inspector
          ..togglePick('b.sh')
          ..togglePick('d.txt')
          ..togglePart('a.txt', k2);
        await settle(tester);
      }

      testWidgets('the pointer outside: unchecked boxes hidden, picked and half-picked shown, no row moves', (
        tester,
      ) async {
        await mixed(tester);
        final Finder bshBox = fileBox('b.sh');
        final Finder dBox = fileBox('d.txt');
        final Finder aBox = fileBox('a.txt');
        final Finder secondPart = hunkBox(1);
        expect(opacity(tester, bshBox), 0);
        expect(opacity(tester, dBox), 0);
        expect(opacity(tester, fileBox('new.txt')), 1, reason: 'picked');
        expect(state(tester, aBox), isNull);
        expect(opacity(tester, aBox), 1, reason: 'half-picked');
        expect(opacity(tester, checkbox('inspector-select-all')), 1, reason: 'the header is half-picked');
        expect(opacity(tester, hunkBox(0)), 1);
        expect(opacity(tester, secondPart), 0);
        final Offset hiddenAt = tester.getCenter(bshBox);
        final Finder name = find.descendant(of: _fileRow('b.sh'), matching: find.byType(Text)).first;
        final Offset nameAt = tester.getTopLeft(name);

        // Hovering the files pane reveals only its boxes.
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(_fileRow('new.txt')));
        await settle(tester);
        expect(opacity(tester, bshBox), 1);
        expect(opacity(tester, dBox), 1);
        expect(opacity(tester, secondPart), 0, reason: "the code pane's boxes stay hidden");
        expect(tester.getCenter(bshBox), hiddenAt, reason: 'the box keeps its place');
        expect(tester.getTopLeft(name), nameAt, reason: 'the name keeps its place');

        // Hovering the code pane reveals only its boxes.
        await mouse.moveTo(tester.getCenter(find.text('n1')));
        await settle(tester);
        expect(opacity(tester, secondPart), 1);
        expect(opacity(tester, bshBox), 0);

        // Out of both.
        await mouse.moveTo(Offset.zero);
        await settle(tester);
        expect(opacity(tester, secondPart), 0);
        expect(opacity(tester, bshBox), 0);
        await unmount(tester);
      });

      /// The pane holding the primary focus: 'files', 'code', or null outside both.
      String? focusedPane() {
        final BuildContext? context = FocusManager.instance.primaryFocus?.context;
        if (context == null || context.findAncestorWidgetOfExactType<InspectorCheckReveal>() == null) {
          return null;
        }
        return context.findAncestorWidgetOfExactType<InspectorDiffView>() != null ? 'code' : 'files';
      }

      /// Tabs (at most 60 times) until focus is in [pane].
      Future<void> tabInto(WidgetTester tester, String pane) async {
        if (FocusManager.instance.primaryFocus == null) {
          // Key events go to the focused node: start on the header's Abandon button, above both panes.
          final Finder leaf = find
              .descendant(of: _button('inspector-abandon'), matching: find.byWidgetPredicate((_) => true))
              .last;
          Focus.of(tester.element(leaf)).requestFocus();
          await tester.pump();
          expect(focusedPane(), isNull, reason: 'the start is outside both panes');
        }
        for (var i = 0; i < 60 && focusedPane() != pane; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(focusedPane(), pane, reason: 'Tab reaches the $pane pane');
        await settle(tester);
      }

      testWidgets('Tab into the file list reveals its boxes only; Tab on into the code reveals its boxes only', (
        tester,
      ) async {
        await mixed(tester);
        final Finder bshBox = fileBox('b.sh');
        final Finder secondPart = hunkBox(1);
        expect(focusedPane(), isNull);
        await tabInto(tester, 'files');
        expect(opacity(tester, bshBox), 1, reason: 'focus inside the files pane');
        expect(opacity(tester, secondPart), 0);
        await tabInto(tester, 'code');
        expect(opacity(tester, secondPart), 1, reason: 'focus inside the code pane');
        expect(opacity(tester, bshBox), 0);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(tester);
        expect(opacity(tester, secondPart), 0, reason: 'focus left');
        await unmount(tester);
      });

      testWidgets('focus a click leaves in the file list reveals nothing once the pointer leaves; the next key does', (
        tester,
      ) async {
        await mixed(tester);
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        final Finder bshRow = _fileRow('b.sh');
        final Finder dBox = fileBox('d.txt');
        final Offset rowOnHover = tester.getCenter(bshRow);
        await mouse.moveTo(rowOnHover);
        final Offset rowOnPress = tester.getCenter(bshRow);
        await mouse.down(rowOnPress);
        await mouse.up();
        await settle(tester);
        expect(focusedPane(), 'files', reason: 'the click focused the list');
        await mouse.moveTo(Offset.zero);
        await settle(tester);
        expect(opacity(tester, dBox), 0, reason: 'focus from a click alone');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await settle(tester);
        expect(opacity(tester, dBox), 1, reason: 'a key in the pane');
        await unmount(tester);
      });

      testWidgets('a hidden box keeps its semantics and its tap', (tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await mixed(tester);
        expect(opacity(tester, fileBox('b.sh')), 0);
        // The checkbox's own node (the row's label node is its ancestor, not this one).
        // The checkbox's own node below the row's: its identifier, its label and its checked state.
        SemanticsNode? box;
        tester.getSemantics(_fileRow('b.sh')).visitChildren((child) {
          if (child.identifier == 'inspector-file-check') {
            box = child;
          }
          return box == null;
        });
        expect(box, isNotNull, reason: 'VoiceOver still reaches it');
        final SemanticsData data = box!.getSemanticsData();
        expect(data.label, 'b.sh');
        expect(data.flagsCollection.isChecked, CheckedState.isFalse);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        await tester.tap(fileBox('b.sh'));
        await settle(tester);
        expect(inspector.fileState('b.sh'), isTrue);
        semantics.dispose();
        await unmount(tester);
      });

      testWidgets('InspectorChecksShown shows every box (the catalogue)', (tester) async {
        await pump(tester, select: _at, checksShown: true);
        await settle(tester);
        inspector
          ..togglePick('b.sh')
          ..togglePart('a.txt', k2);
        await settle(tester);
        for (final box in <Finder>[fileBox('b.sh'), hunkBox(1), checkbox('inspector-select-all')]) {
          expect(opacity(tester, box), 1);
        }
        await unmount(tester);
      });

      testWidgets('an immutable change: no boxes, no check column', (tester) async {
        details.files[_left] = const <FileChange>[FileChange(path: 'i.txt', kind: FileChangeKind.modified)];
        await pump(tester, select: _left);
        await settle(tester);
        expect(
          find.descendant(of: find.byKey(const ValueKey<String>('inspector-files')), matching: find.byType(ZsCheckbox)),
          findsNothing,
        );
        expect(checkbox('inspector-select-all'), findsNothing);
        final Finder iRow = _fileRow('i.txt');
        expect(
          tester.getTopLeft(find.descendant(of: iRow, matching: find.byType(Text)).first).dx -
              tester.getTopLeft(iRow).dx,
          8,
          reason: 'left padding 8, as before',
        );
        await unmount(tester);
      });
    });
  });

  group('Story 10.42: quiet words, no status letter, no counts', () {
    setUp(() {
      details.files[_mutable] = const <FileChange>[
        FileChange(path: 'a/x.dart', kind: FileChangeKind.modified),
        FileChange(path: 'a/new.dart', kind: FileChangeKind.added),
        FileChange(path: 'a/gone.dart', kind: FileChangeKind.removed),
        FileChange(path: 'a/y.dart', kind: FileChangeKind.renamed, fromPath: 'a/w.dart'),
        FileChange(path: 'b/z.dart', kind: FileChangeKind.renamed, fromPath: 'a/z.dart'),
        FileChange(path: 'b/copy.dart', kind: FileChangeKind.copied, fromPath: 'a/orig.dart'),
        FileChange(path: 'a/bare.dart', kind: FileChangeKind.renamed),
      ];
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff('a/x.dart', added: 3, removed: 1, fingerprint: 'fx'),
        fileDiff('a/new.dart', kind: FileChangeKind.added, added: 2, fingerprint: 'fn'),
      ];
    });

    for (final DiffFileListSetting list in DiffFileListSetting.values) {
      testWidgets('${list.name}: "new", "deleted", "from <name>", "from <path>", nothing for a modification', (
        tester,
      ) async {
        unawaited(settings.update((s) => s.copyWith.general(diffFileList: list)));
        await pump(tester);
        for (var i = 0; i < 3; i++) {
          await tester.pump();
        }
        String name(String path) {
          final String file = path.substring(path.lastIndexOf('/') + 1);
          return tester
              .widget<Text>(find.descendant(of: _fileRow(path), matching: find.textContaining(file)).first)
              .textSpan!
              .toPlainText();
        }

        expect(name('a/x.dart'), 'x.dart');
        expect(name('a/new.dart'), endsWith('new'));
        expect(name('a/gone.dart'), endsWith('deleted'));
        expect(name('a/y.dart'), endsWith('from w.dart'), reason: 'same folder: the old name');
        expect(name('b/z.dart'), endsWith('from a/z.dart'), reason: 'another folder: the old path');
        expect(name('b/copy.dart'), endsWith('from a/orig.dart'), reason: 'a copy says where it came from too');
        expect(name('a/bare.dart'), 'bare.dart', reason: 'a rename without its old path: no word');
        for (final gone in <String>['M', 'A', 'D', 'R', '+3', '−1', '+2']) {
          expect(
            find.descendant(of: find.byKey(const ValueKey<String>('inspector-files')), matching: find.text(gone)),
            findsNothing,
            reason: gone,
          );
        }
        final Finder newRow = _fileRow('a/new.dart');
        final ZsColors colors = ZsColors.of(tester.element(newRow));
        final InlineSpan word = tester
            .widget<Text>(find.descendant(of: newRow, matching: find.textContaining('new.dart')).first)
            .textSpan!;
        TextSpan? quiet(InlineSpan span, String text) {
          TextSpan? found;
          span.visitChildren((child) {
            if (child is TextSpan && child.text == text) {
              found = child;
              return false;
            }
            return true;
          });
          return found;
        }

        final TextStyle newStyle = quiet(word, 'new')!.style!;
        expect(newStyle.color, colors.add.withValues(alpha: colors.add.a * .85));
        expect(newStyle.fontSize, 10.5);
        await unmount(tester);
      });
    }

    testWidgets('Story 10.51: a conflicted file and its folder show the conflict glyph, flat and tree; Viewed keeps it '
        'whole', (tester) async {
      details.files[_mutable] = const <FileChange>[
        FileChange(path: 'a/b.txt', kind: FileChangeKind.modified),
        FileChange(path: 'c.txt', kind: FileChangeKind.modified),
      ];
      details.fileDiffs[_mutable] = <FileDiff>[fileDiff('a/b.txt', fingerprint: 'fb'), fileDiff('c.txt')];
      details.conflictedPaths[_mutable] = const <String>['a/b.txt'];
      await pump(tester);
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      Finder glyphIn(Finder row, String key) => find.descendant(of: row, matching: find.byKey(ValueKey<String>(key)));
      expect(glyphIn(_fileRow('a/b.txt'), 'inspector-file-conflict'), findsOneWidget);
      expect(glyphIn(_fileRow('c.txt'), 'inspector-file-conflict'), findsNothing);
      final ZanshinIcon glyph = tester.widget(glyphIn(_fileRow('a/b.txt'), 'inspector-file-conflict'));
      expect((glyph.name, glyph.size), (ZI.conflict, ZsIconSize.sm));
      expect(glyph.color, ZsColors.of(tester.element(_fileRow('a/b.txt'))).conflict);
      expect(
        tester
            .widget<ZsTooltip>(find.descendant(of: _fileRow('a/b.txt'), matching: find.byType(ZsTooltip)).first)
            .message,
        'a/b.txt · conflict',
      );
      Finder labelled(Finder row, String label) => find.descendant(
        of: row,
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
      );
      expect(labelled(_fileRow('a/b.txt'), 'a/b.txt, Conflict'), findsOneWidget);
      expect(labelled(_fileRow('c.txt'), 'c.txt, Conflict'), findsNothing);
      double nameAlpha(String path, String name) => tester
          .widget<Text>(find.descendant(of: _fileRow(path), matching: find.textContaining(name)).first)
          .style!
          .color!
          .a;
      final double unviewed = nameAlpha('c.txt', 'c.txt');
      expect(nameAlpha('a/b.txt', 'b.txt'), unviewed);

      inspector.setViewed('a/b.txt', true);
      await tester.pump();
      expect(inspector.isViewed('a/b.txt'), isTrue);
      expect(nameAlpha('a/b.txt', 'b.txt'), closeTo(unviewed * .55, 1e-6), reason: 'a viewed row still dims');
      final Finder viewedGlyph = glyphIn(_fileRow('a/b.txt'), 'inspector-file-conflict');
      expect(
        find.ancestor(of: viewedGlyph, matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1)),
        findsNothing,
        reason: 'Viewed fades the text, not the glyph',
      );
      expect(tester.widget<ZanshinIcon>(viewedGlyph).color, ZsColors.of(tester.element(viewedGlyph)).conflict);

      inspector.setFileList(DiffFileListSetting.tree);
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      final Finder folderA = find.byKey(const ValueKey<String>('inspector-folder a'));
      expect(glyphIn(folderA, 'inspector-folder-conflict'), findsOneWidget);
      expect(
        tester.widget<ZanshinIcon>(glyphIn(folderA, 'inspector-folder-conflict')).color,
        ZsColors.of(tester.element(folderA)).conflict,
      );
      expect(labelled(folderA, 'a, Conflict'), findsOneWidget);
      expect(
        tester.widget<ZsTooltip>(find.descendant(of: folderA, matching: find.byType(ZsTooltip)).first).message,
        'a · holds a conflict',
      );
      expect(glyphIn(_fileRow('a/b.txt'), 'inspector-file-conflict'), findsOneWidget);
      expect(glyphIn(_fileRow('c.txt'), 'inspector-file-conflict'), findsNothing);
      await unmount(tester);
    });

    testWidgets('Story 11.32: a file or folder row has a tooltip only while its name or folder is cut', (tester) async {
      const longFolder = 'a_folder_whose_name_is_far_too_long_for_the_file_list';
      const longFile = '$longFolder/and_a_file_name_that_is_far_too_long_as_well.txt';
      // The name fits; only its folder is cut.
      const shortName = '$longFolder/c2.txt';
      details.files[_mutable] = const <FileChange>[
        FileChange(path: longFile, kind: FileChangeKind.modified),
        FileChange(path: 'c.txt', kind: FileChangeKind.modified),
        FileChange(path: shortName, kind: FileChangeKind.modified),
      ];
      details.fileDiffs[_mutable] = <FileDiff>[fileDiff(longFile), fileDiff('c.txt'), fileDiff(shortName)];
      await pump(tester);
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      // The row's tooltip wraps its name; the checkbox's own tooltip (its label, the path) sits inside the checkbox.
      Finder tipIn(Finder row, String name, String message) => find.ancestor(
        of: find.descendant(of: row, matching: find.textContaining(name, findRichText: true)).first,
        matching: find.byWidgetPredicate((w) => w is ZsTooltip && w.message == message),
      );
      const fileName = 'and_a_file_name';
      expect(tipIn(_fileRow('c.txt'), 'c.txt', 'c.txt'), findsNothing, reason: 'the whole name shows');
      expect(tipIn(_fileRow(longFile), fileName, longFile), findsOneWidget, reason: 'cut: the full path');
      expect(tipIn(_fileRow(shortName), 'c2.txt', shortName), findsOneWidget, reason: 'a cut folder: the full path');

      inspector.setFileList(DiffFileListSetting.tree);
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      final Finder folder = find.byKey(const ValueKey<String>('inspector-folder $longFolder'));
      expect(tipIn(folder, longFolder, longFolder), findsOneWidget, reason: 'a cut folder name: the folder path');
      expect(tipIn(_fileRow(longFile), fileName, longFile), findsOneWidget, reason: 'a cut name in the tree');
      expect(tipIn(_fileRow('c.txt'), 'c.txt', 'c.txt'), findsNothing);
      expect(tipIn(_fileRow(shortName), 'c2.txt', shortName), findsNothing, reason: 'the tree shows the folders');
      await unmount(tester);
    });

    testWidgets('tree: every box sits centred in the 22 px check column; names line up by depth', (tester) async {
      details.files[_mutable] = const <FileChange>[
        FileChange(path: 'a/x.dart', kind: FileChangeKind.modified),
        FileChange(path: 'a/b/y.dart', kind: FileChangeKind.modified),
        FileChange(path: 'a/c/z.dart', kind: FileChangeKind.modified),
        FileChange(path: 'top.dart', kind: FileChangeKind.modified),
      ];
      unawaited(settings.update((s) => s.copyWith.general(diffFileList: DiffFileListSetting.tree)));
      await pump(tester);
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      Finder folder(String path) => find.byKey(ValueKey<String>('inspector-folder $path'));
      double nameLeft(Finder row) => tester.getTopLeft(find.descendant(of: row, matching: find.byType(Text)).first).dx;
      for (final row in <Finder>[
        folder('a'),
        folder('a/b'),
        _fileRow('a/x.dart'),
        _fileRow('a/b/y.dart'),
        _fileRow('top.dart'),
      ]) {
        expect(
          tester.getCenter(find.descendant(of: row, matching: find.byType(ZsCheckbox))).dx - tester.getTopLeft(row).dx,
          11,
          reason: '$row: the check column is 22 px at the left edge',
        );
      }
      // A file's name sits where a folder's name at its depth sits (the folder glyph 14 + 6).
      expect(nameLeft(_fileRow('top.dart')), nameLeft(folder('a')), reason: 'depth 0');
      final double xLeft = nameLeft(_fileRow('a/x.dart'));
      expect(xLeft, nameLeft(folder('a/b')), reason: 'depth 1');
      expect(nameLeft(_fileRow('a/b/y.dart')) - xLeft, 14, reason: 'one level deeper: 14');
      await unmount(tester);
    });
  });

  group('Squash into parent (Story 10.25)', () {
    testWidgets('two descriptions: the form pre-filled with the combined text; Save sends it as editedDescription', (
      tester,
    ) async {
      details.combined = 'A\n\nB\n';
      await pump(tester);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(details.plans, <String>[_mutable]);
      final Finder editable = find.byType(EditableText);
      final Finder save = _button('inspector-save');
      expect(
        tester.widget<EditableText>(find.descendant(of: _id('inspector-summary'), matching: editable)).controller.text,
        'A',
      );
      expect(
        tester.widget<EditableText>(find.descendant(of: _id('inspector-details'), matching: editable)).controller.text,
        'B',
      );
      expect(find.descendant(of: save, matching: find.text('Squash')), findsOneWidget);
      expect(find.text('jj squash -r mmmmmmmm'), findsOneWidget);
      expect(_tooltipOf(tester, 'inspector-save'), (
        'Moves this change’s work into its parent, with the description written here.',
        'jj squash -r mmmmmmmm',
      ));
      expect(actions.ran, isEmpty);
      await tester.tap(save);
      await tester.pump();
      await tester.pump();
      final squash = actions.ran.single as GraphSquash;
      expect(squash.revision, _mutable);
      expect(squash.editedDescription, 'A\n\nB\n');
      expect(squash.message, isNull);
      expect(_id('inspector-summary'), findsNothing, reason: 'the form closes once it ran');
      await unmount(tester);
    });

    testWidgets('an edited squash form keeps its text when the inspector rebuilds', (tester) async {
      details.combined = 'A\n\nB\n';
      await pump(tester);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final Finder summaryField = find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText));
      await tester.enterText(summaryField, 'mine');
      await tester.pump();
      inspector.setViewed('src/a.dart', true);
      await tester.pump();
      expect(tester.widget<EditableText>(summaryField).controller.text, 'mine');
      await tester.tap(_button('inspector-save'));
      await tester.pump();
      await tester.pump();
      expect((actions.ran.single as GraphSquash).editedDescription, 'mine\n\nB\n');
      await unmount(tester);
    });

    testWidgets('a new operation closes the squash form: its combined description may be gone', (tester) async {
      details.combined = 'A\n\nB\n';
      await pump(tester);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final Finder summary = _id('inspector-summary');
      expect(summary, findsOneWidget);
      await reload(tester);
      expect(summary, findsNothing);
      expect(inspector.squashFormOf(_mutable), isNull);
      expect(actions.ran, isEmpty);
      await unmount(tester);
    });

    testWidgets("the plan's own snapshot operation leaves the squash form open; a later operation closes it", (
      tester,
    ) async {
      details
        ..combined = 'A\n\nB\n'
        ..dirty = true;
      await pump(tester);
      // The layouts wait: the snapshot's layout lands only after the plan answered.
      source.hold = true;
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      expect(details.ops, 1, reason: 'the plan snapshotted the dirty working copy');
      source.hold = false;
      var landed = 0;
      while (landed < source.held.length) {
        source.held[landed++].complete(GraphLoad(_layout('op${details.ops}')));
        await tester.pump();
        await tester.pump();
      }
      await tester.pump();
      final Finder summary = _id('inspector-summary');
      expect(summary, findsOneWidget, reason: "the plan's own operation leaves the form open");
      await reload(tester);
      expect(summary, findsNothing, reason: 'a later operation closes it');
      expect(actions.ran, isEmpty);
      await unmount(tester);
    });

    testWidgets("the selection moving during the plan: the squash's change is selected again and its form opens", (
      tester,
    ) async {
      details
        ..combined = 'A\n\nB\n'
        ..holdPlan = Completer<void>();
      await pump(tester);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      graph.select(_at);
      await tester.pump();
      await tester.pump();
      details.holdPlan!.complete();
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(graph.selected, _mutable);
      expect(inspector.squashFormOf(_mutable), isNotNull);
      expect(_id('inspector-summary'), findsOneWidget);
      expect(actions.ran, isEmpty);
      await unmount(tester);
    });

    testWidgets('the change leaving the layout during the plan: no form, the selection is not moved to it', (
      tester,
    ) async {
      details
        ..combined = 'A\n\nB\n'
        ..holdPlan = Completer<void>();
      await pump(tester);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      source.respond = (_) => keysLayout(<String>['a', 'b'], at: 'a');
      details.holdPlan!.complete();
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(graph.layout!.indexOfKey(_mutable), isNull, reason: 'the reloaded layout lacks the change');
      expect(graph.selected, isNull);
      expect(inspector.squashFormOf(_mutable), isNull);
      expect(actions.ran, isEmpty);
      await unmount(tester);
    });

    testWidgets(
      'the selection moving during a plan with no combined description: the squash runs, the selection stays',
      (
        tester,
      ) async {
        details.holdPlan = Completer<void>();
        await pump(tester);
        await _chooseFromSquashMenu(tester, 'Squash into parent');
        graph.select(_at);
        await tester.pump();
        await tester.pump();
        details.holdPlan!.complete();
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect((actions.ran.single as GraphSquash).revision, _mutable);
        expect(graph.selected, _at);
        await unmount(tester);
      },
    );

    testWidgets('Esc and Cancel close the squash form with no call', (tester) async {
      details.combined = 'A\n\nB\n';
      await pump(tester);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final Finder summary = _id('inspector-summary');
      expect(summary, findsOneWidget);
      await esc(tester);
      expect(summary, findsNothing);
      expect(graph.selected, _mutable);
      await _chooseFromSquashMenu(tester, 'Squash into parent');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.tap(_button('inspector-cancel'));
      await tester.pump();
      expect(summary, findsNothing);
      expect(actions.ran, isEmpty);
      await unmount(tester);
    });

    testWidgets('one description: squash runs at once; a refused plan runs it too so the runner reports jj', (
      tester,
    ) async {
      await pump(tester, select: null);
      await inspector.squash(_mutable);
      await tester.pump();
      expect(graph.selected, _mutable, reason: 'squash(key) selects the change');
      expect(actions.ran.single, isA<GraphSquash>().having((a) => a.editedDescription, 'edited', isNull));
      expect((actions.ran.single as GraphSquash).revision, _mutable);
      await tester.pump();
      details.refusePlan = immutableError();
      await inspector.squash(_mutable);
      await tester.pump();
      expect(actions.ran, hasLength(2));
      expect(details.plans, <String>[_mutable, _mutable]);
      await tester.pump();
      await unmount(tester);
    });

    group('its text counts as an unsaved description', () {
      final Finder summary = find.descendant(of: _id('inspector-summary'), matching: find.byType(EditableText));
      final Finder fieldOfDetails = find.descendant(
        of: _id('inspector-details'),
        matching: find.byType(EditableText),
      );

      (int, bool) unsaved() => (inspector.unsavedDraftCount, inspector.unsavedDrafts.value);

      String shown(WidgetTester tester, Finder field) => tester.widget<EditableText>(field).controller.text;

      Future<void> type(WidgetTester tester, Finder field, String text) async {
        await tester.enterText(field, text);
        await tester.pump();
      }

      final Finder changed = find.text('The description changed since you opened this.');

      /// [reload], and what jj then proposes for the open form.
      Future<void> landed(WidgetTester tester) async {
        await reload(tester);
        await tester.pump();
      }

      /// The form of the change [of], as jj fills it with `A` and `B`.
      Future<void> openSquash(WidgetTester tester, {String of = _mutable}) async {
        details.combined = 'A\n\nB\n';
        await pump(tester, select: of);
        await tester.tap(_part('inspector-squash-button'));
        for (var i = 0; i < 3; i++) {
          await tester.pump();
        }
        expect(summary, findsOneWidget);
      }

      testWidgets('from the first edit of Summary or Details until the prefill is typed back', (tester) async {
        await openSquash(tester);
        expect(unsaved(), (0, false), reason: 'an open form alone is no edit');
        for (final (Finder field, String prefill) in <(Finder, String)>[(summary, 'A'), (fieldOfDetails, 'B')]) {
          await type(tester, field, 'mine');
          expect(unsaved(), (1, true));
          await type(tester, field, prefill);
          expect(unsaved(), (0, false), reason: 'typed back');
        }
        await unmount(tester);
      });

      for (final (String how, Future<void> Function(WidgetTester tester) close)
          in <(String, Future<void> Function(WidgetTester))>[
            ('Squash ran', (tester) => tester.tap(_button('inspector-save'))),
            ('Cancel', (tester) => tester.tap(_button('inspector-cancel'))),
            ('Esc', esc),
            ('another change is selected', (_) async => graph.select(_at)),
            (
              "the app's own New moved the selection",
              (_) async {
                actions.born = const <String>[_at];
                unawaited(graph.run(const GraphNew(parents: <String>[_mutable])));
              },
            ),
            (
              'an operation made the change immutable',
              (tester) {
                source.respond = (_) => _layout('op${details.ops}', mutableFlags: _imm);
                return reload(tester);
              },
            ),
          ]) {
        testWidgets('it goes with the form: $how', (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          expect(unsaved(), (1, true));
          await close(tester);
          await tester.pump();
          await tester.pump();
          expect(summary, findsNothing);
          expect(unsaved(), (0, false));
          await unmount(tester);
        });
      }

      testWidgets('it goes when the change turns immutable without an operation, and the form does not come back', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        expect(unsaved(), (1, true));

        for (final flags in const <int>[_imm, 0]) {
          source.respond = (_) => _layout('op${details.ops}', mutableFlags: flags);
          graph.configChanged();
          await tester.pump();
          await tester.pump();
          expect(graph.layout!.isImmutable(graph.layout!.indexOfKey(_mutable)!), flags == _imm);
          expect(summary, findsNothing);
          expect(unsaved(), (0, false));
        }
        await unmount(tester);
      });

      testWidgets('a squash jj refuses leaves the form with its text, which still counts', (tester) async {
        actions.refuse = immutableError();
        await openSquash(tester);
        await type(tester, summary, 'mine');
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        await tester.pump();
        expect(actions.ran.single, isA<GraphSquash>());
        expect(shown(tester, summary), 'mine');
        expect(unsaved(), (1, true));
        await unmount(tester);
      });

      testWidgets('Squash asked again without a new operation keeps the typed text, which still counts', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        await inspector.squash(_mutable);
        await tester.pump();
        expect(details.plans, hasLength(2));
        expect(shown(tester, summary), 'mine');
        expect(unsaved(), (1, true));
        await unmount(tester);
      });

      for (final edited in const <bool>[false, true]) {
        testWidgets(
          "Squash asked again, the plan's snapshot writing an operation: ${edited ? 'the typed text stays under the '
                    'hint' : 'an unedited form shows the new prefill'}",
          (tester) async {
            await openSquash(tester);
            if (edited) {
              await type(tester, summary, 'mine');
            }
            details
              ..combined = 'C\n\nD\n'
              ..dirty = true;
            // An unedited form closes and opens again without a frame between: its fields stay the same ones.
            await inspector.squash(_mutable);
            await tester.pump();
            expect(details.ops, 1, reason: 'the plan snapshotted the dirty working copy');
            expect((shown(tester, summary), shown(tester, fieldOfDetails)), edited ? ('mine', 'B') : ('C', 'D'));
            expect(unsaved(), edited ? (1, true) : (0, false));
            expect(changed, edited ? findsOneWidget : findsNothing);
            await unmount(tester);
          },
        );
      }

      testWidgets('Squash asked again when jj would ask nothing runs nothing while the form holds a typed text', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        details.combined = null;
        await inspector.squash(_mutable);
        await tester.pump();
        expect(details.plans, hasLength(2));
        expect(actions.ran, isEmpty);
        expect(shown(tester, summary), 'mine');
        expect(unsaved(), (1, true));
        expect(changed, findsNothing);
        await unmount(tester);
      });

      testWidgets('Squash asked again with a refused plan runs the squash, whose refusal leaves the typed text', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        details.refusePlan = immutableError();
        actions.refuse = immutableError();
        await inspector.squash(_mutable);
        await tester.pump();
        expect((actions.ran.single as GraphSquash).editedDescription, isNull);
        expect(graph.outcome.value!.error, isNotNull, reason: "jj's refusal shows");
        expect(shown(tester, summary), 'mine');
        expect(unsaved(), (1, true));
        await unmount(tester);
      });

      testWidgets('Squash asked again after the change got another parent is another squash: the form starts anew', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        source.respond = (_) => _layout('op${details.ops}', mutableParent: 3);
        details.parents[_mutable] = const <(String, String)>[(_left, 'c$_left')];
        await reload(tester);
        expect(shown(tester, summary), 'mine');

        details.combined = 'C\n\nD\n';
        await inspector.squash(_mutable);
        await tester.pump();
        expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('C', 'D'));
        expect(find.text('jj squash -r mmmmmmmm'), findsOneWidget);
        expect(unsaved(), (0, false));
        await unmount(tester);
      });

      testWidgets(
        'an operation that lands leaves the typed text; once jj would combine to another text a hint says so, '
        'and Load new shows that text',
        (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          await landed(tester);
          expect(details.plannedSquashes, hasLength(2), reason: 'jj is asked again');
          expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('mine', 'B'));
          expect(unsaved(), (1, true));
          expect(changed, findsNothing);

          details.combined = 'C\n\nD\n';
          await landed(tester);
          expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('mine', 'B'));
          expect(unsaved(), (1, true));
          expect(changed, findsOneWidget);

          await tester.tap(_button('inspector-load-new'));
          await tester.pump();
          expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('C', 'D'));
          expect(unsaved(), (0, false));
          expect(changed, findsNothing);
          expect(actions.ran, isEmpty);
          await unmount(tester);
        },
      );

      for (final (String how, String? proposed) in const <(String, String?)>[
        ('what the user typed', 'mine\n\nB\n'),
        ('the old text again', 'A\n\nB\n'),
        ('nothing', null),
      ]) {
        testWidgets('the hint goes and the typed text stays once jj proposes $how', (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details.combined = 'C\n\nD\n';
          await landed(tester);
          expect(changed, findsOneWidget);

          details.combined = proposed;
          await landed(tester);
          expect(changed, findsNothing);
          expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('mine', 'B'));
          expect(unsaved(), (1, true));
          expect(actions.ran, isEmpty);
          await unmount(tester);
        });
      }

      testWidgets('Save after an operation runs what the form shows: into the parent while it is the same, else from '
          'the change into the first parent', (tester) async {
        actions.refuse = immutableError();
        await openSquash(tester);
        await type(tester, summary, 'mine');
        for (final (int parent, String command) in const <(int, String)>[
          (2, 'jj squash -r mmmmmmmm'),
          (3, 'jj squash --from mmmmmmmm --into gggggggg'),
          (2, 'jj squash -r mmmmmmmm'),
        ]) {
          source.respond = (_) => _layout('op${details.ops}', mutableParent: parent);
          await landed(tester);
          expect(find.text(command), findsOneWidget);
          final GraphSquash asked = details.plannedSquashes.last;
          await tester.tap(_button('inspector-save'));
          await tester.pump();
          await tester.pump();
          final squash = actions.ran.last as GraphSquash;
          expect(
            (squash.revision, squash.from.firstOrNull, squash.into, squash.editedDescription),
            parent == 2 ? (_mutable, null, null, 'mine\n\nB\n') : (null, _mutable, _merge, 'mine\n\nB\n'),
          );
          expect(
            (asked.revision, asked.from.firstOrNull, asked.into),
            (squash.revision, squash.from.firstOrNull, squash.into),
            reason: 'jj combined the descriptions of the squash that Save runs',
          );
        }
        await unmount(tester);
      });

      testWidgets('Save after an operation names the parent by its change when the graph does not show it', (
        tester,
      ) async {
        const outside = 'zzzzzzzzzzzzzzzz';
        details.parents[_mutable] = const <(String, String)>[(outside, 'c$outside')];
        await openSquash(tester);
        await type(tester, summary, 'mine');
        await landed(tester);
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        await tester.pump();
        final squash = actions.ran.single as GraphSquash;
        expect((squash.revision, squash.from.single, squash.into), (null, _mutable, outside));
        await unmount(tester);
      });

      testWidgets('a refusal to show the change whose parent the form needs is reported; no form opens, nothing runs', (
        tester,
      ) async {
        details.combined = 'A\n\nB\n';
        await pump(tester);
        details.refuse = immutableError();
        await inspector.squash(_mutable);
        await tester.pump();
        expect(graph.outcome.value!.error, isNotNull);
        expect(summary, findsNothing);
        expect(actions.ran, isEmpty);
        await unmount(tester);
      });

      testWidgets('Save of a divergent working copy names its commit once @ moved away', (tester) async {
        source.respond = (_) => _layout('op${details.ops}', workingCopy: _div);
        await openSquash(tester, of: _div);
        expect(find.text('jj squash -r @'), findsOneWidget);
        await type(tester, summary, 'mine');

        source.respond = (_) => _layout('op${details.ops}');
        await landed(tester);
        expect(find.text('jj squash -r vvvvvvvv/1'), findsOneWidget);
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        await tester.pump();
        expect((actions.ran.single as GraphSquash).revision, _div);
        await unmount(tester);
      });

      testWidgets('the form opens for the change it was asked for when @ moves away while jj plans', (tester) async {
        source.respond = (_) => _layout('op${details.ops}', workingCopy: _div);
        details.combined = 'A\n\nB\n';
        await pump(tester, select: _div);
        source.respond = (_) => _layout('op${details.ops}');
        details.dirty = true;
        await tester.tap(_part('inspector-squash-button'));
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect(find.text('jj squash -r vvvvvvvv/1'), findsOneWidget);
        await unmount(tester);
      });

      for (final (String how, Map<String, int> flags, Map<String, String> replaced)
          in const <(String, Map<String, int>, Map<String, String>)>[
            ('left the repository', <String, int>{}, <String, String>{_merge: 'kkkkkkkkkkkk'}),
            ('became immutable', <String, int>{_merge: _imm}, <String, String>{}),
          ]) {
        testWidgets('the form keeps its text when the parent $how, and after the refused Save', (tester) async {
          actions.refuse = immutableError();
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details.refusePlan = immutableError();
          source.respond = (_) => _layout('op${details.ops}', flags: flags, replaced: replaced);
          await landed(tester);
          expect(changed, findsNothing);

          await tester.tap(_button('inspector-save'));
          await tester.pump();
          await tester.pump();
          final squash = actions.ran.single as GraphSquash;
          expect((squash.revision, squash.into), replaced.isEmpty ? (_mutable, null) : (null, _merge));
          expect(shown(tester, summary), 'mine');
          expect(unsaved(), (1, true));
          await unmount(tester);
        });
      }

      /// An operation lands whose layout shows no card of [key].
      Future<void> lose(WidgetTester tester, String key) async {
        source.respond = (_) => _layout('op${details.ops}', replaced: <String, String>{key: 'kkkkkkkkkkkk'});
        await landed(tester);
      }

      /// The graph shows every card again, without a new operation, and [key] is selected.
      Future<void> showAgain(WidgetTester tester, String key) async {
        source.respond = (_) => _layout('op${details.ops}');
        graph.configChanged();
        await tester.pump();
        await tester.pump();
        graph.select(key);
        await tester.pump();
        await tester.pump();
      }

      testWidgets('it stays while the graph shows no card of the change, until jj says that the change is gone', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        await lose(tester, _mutable);
        expect(graph.selected, isNull);
        expect(unsaved(), (1, true));
        expect(inspector.draftsOutOfView, <InspectorLostDraft>{
          (changeId: _mutable, at: (commitId: 'c$_mutable', operationId: 'op0')),
        });

        inspector.dropDrafts(const <String>{_at});
        expect(unsaved(), (1, true), reason: 'another change is gone');
        inspector.dropDrafts(const <String>{_mutable});
        expect(inspector.squashFormOf(_mutable), isNull);
        expect(unsaved(), (0, false));
        await unmount(tester);
      });

      testWidgets('an untouched form goes when the graph shows no card of its change', (tester) async {
        await openSquash(tester);
        await lose(tester, _mutable);
        expect(inspector.draftsOutOfView, isEmpty);
        await showAgain(tester, _mutable);
        expect(summary, findsNothing);
        await unmount(tester);
      });

      testWidgets('out of view it outlives other selections; selected again the form shows it, and the hint when jj '
          'would combine to another text by now', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        await lose(tester, _mutable);
        for (final key in const <String?>[_at, _left, null]) {
          graph.select(key);
          await tester.pump();
          await tester.pump();
          expect(summary, findsNothing);
          expect(unsaved(), (1, true));
        }

        details.combined = 'C\n\nD\n';
        await showAgain(tester, _mutable);
        expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('mine', 'B'));
        expect(changed, findsOneWidget);
        expect(find.text('jj squash -r mmmmmmmm'), findsOneWidget);

        graph.select(_at);
        await tester.pump();
        expect(unsaved(), (0, false), reason: 'the user left the form');
        await unmount(tester);
      });

      testWidgets('out of view it gives way to another Squash form', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        await lose(tester, _mutable);
        graph.select(_at);
        details.combined = 'C\n\nD\n';
        await inspector.squash(_at);
        await tester.pump();
        expect((shown(tester, summary), unsaved()), ('C', (0, false)));
        await showAgain(tester, _mutable);
        expect(summary, findsNothing);
        await unmount(tester);
      });

      testWidgets('an answer for the squash on screen counts when the graph was laid out again meanwhile', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        details
          ..combined = 'C\n\nD\n'
          ..holdPlan = Completer<void>();
        await landed(tester);
        graph.configChanged();
        await tester.pump();
        await tester.pump();
        details.holdPlan!.complete();
        await tester.pump();
        await tester.pump();
        expect(changed, findsOneWidget);
        await unmount(tester);
      });

      // What jj says about a change out of view; the commit its Squash form belongs to then, null once it closed.
      const own = 'c$_mutable';
      const other = 'ceeeeeeeeeeee';
      const third = 'cffffffffffff';
      for (final (String what, InspectorLostChanges found, String? commit)
          in const <(String, InspectorLostChanges, String?)>[
            (
              'its commit is still there',
              (
                left: <String, List<String>>{
                  _mutable: <String>[other, own],
                },
                mutable: <String>{own},
                successors: <String, String?>{},
              ),
              own,
            ),
            (
              'its commit is immutable now, or the root',
              (
                left: <String, List<String>>{
                  _mutable: <String>[own],
                },
                mutable: <String>{},
                successors: <String, String?>{},
              ),
              null,
            ),
            (
              'another commit of the change is the only one left',
              (
                left: <String, List<String>>{
                  _mutable: <String>[other],
                },
                mutable: <String>{other},
                successors: <String, String?>{},
              ),
              other,
            ),
            (
              'its commit was rewritten into one of those left',
              (
                left: <String, List<String>>{
                  _mutable: <String>[third, other],
                },
                mutable: <String>{third, other},
                successors: <String, String?>{own: other},
              ),
              other,
            ),
            (
              'its commit was abandoned and several others are left',
              (
                left: <String, List<String>>{
                  _mutable: <String>[third, other],
                },
                mutable: <String>{third, other},
                successors: <String, String?>{own: null},
              ),
              null,
            ),
            (
              'several others are left, without an answer about its commit',
              (
                left: <String, List<String>>{
                  _mutable: <String>[third, other],
                },
                mutable: <String>{third, other},
                successors: <String, String?>{},
              ),
              own,
            ),
          ]) {
        testWidgets('out of view it ${commit == null ? 'goes' : 'stays'} when $what', (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          await lose(tester, _mutable);
          expect(unsaved(), (1, true));
          inspector.placeDrafts(found);
          expect(unsaved(), commit == null ? (0, false) : (1, true));
          expect(inspector.draftsOutOfView.map((draft) => draft.at?.commitId), <String>[?commit]);
          await unmount(tester);
        });
      }

      group('Save while jj has an operation the graph does not show', () {
        Future<void> save(WidgetTester tester) async {
          await tester.tap(_button('inspector-save'));
          for (var i = 0; i < 4; i++) {
            await tester.pump();
          }
        }

        testWidgets('runs nothing and shows the hint when jj combines to another text by now; a second Save runs', (
          tester,
        ) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details
            ..ops += 1
            ..combined = 'C\n\nD\n';
          await save(tester);
          expect(graph.layout!.operationId, 'op1', reason: 'the graph was read again');
          expect(actions.ran, isEmpty);
          expect(changed, findsOneWidget);
          expect((shown(tester, summary), unsaved()), ('mine', (1, true)));

          await save(tester);
          expect((actions.ran.single as GraphSquash).editedDescription, 'mine\n\nB\n');
          expect(unsaved(), (0, false));
          await unmount(tester);
        });

        testWidgets('runs at once for the text the hint showed already, and stops once more for yet another one', (
          tester,
        ) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details.combined = 'C\n\nD\n';
          await landed(tester);
          expect(changed, findsOneWidget);

          details
            ..ops += 1
            ..combined = 'E\n\nF\n';
          await save(tester);
          expect(actions.ran, isEmpty, reason: 'the hint was about another text');
          expect((changed.evaluate().length, unsaved()), (1, (1, true)));

          details.ops++;
          await save(tester);
          expect((actions.ran.single as GraphSquash).editedDescription, 'mine\n\nB\n');
          expect(unsaved(), (0, false));
          await unmount(tester);
        });

        testWidgets('keeps an untouched form with the hint when jj combines to another text by now', (tester) async {
          await openSquash(tester);
          details
            ..ops += 1
            ..combined = 'C\n\nD\n';
          await save(tester);
          expect(actions.ran, isEmpty);
          expect((shown(tester, summary), changed.evaluate().length), ('A', 1));
          await unmount(tester);
        });

        testWidgets('runs nothing and shows the hint when a further operation lands while jj combines', (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details
            ..ops += 1
            ..holdPlan = Completer<void>();
          await save(tester);
          details.combined = 'C\n\nD\n';
          await landed(tester);
          details.holdPlan!.complete();
          await tester.pump();
          await tester.pump();
          expect(actions.ran, isEmpty);
          expect((changed.evaluate().length, unsaved()), (1, (1, true)));
          await unmount(tester);
        });

        testWidgets('runs an untouched form too: files saved meanwhile are in the snapshot', (tester) async {
          await openSquash(tester);
          details.dirty = true;
          await save(tester);
          expect(details.ops, 2, reason: 'the snapshot and the squash');
          expect((actions.ran.single as GraphSquash).editedDescription, 'A\n\nB\n');
          expect(summary, findsNothing);
          await unmount(tester);
        });

        testWidgets('runs nothing when the graph shows only the hidden commit of the change any more', (tester) async {
          await openSquash(tester, of: _div);
          await type(tester, summary, 'mine');
          details.ops++;
          source.respond = (_) => _layout('op${details.ops}', flags: const <String, int>{_div: _hidden});
          await save(tester);
          expect((graph.selected, graph.layout!.operationId), (_div, 'op1'));
          expect(actions.ran, isEmpty);
          expect((shown(tester, summary), unsaved()), ('mine', (1, true)));
          await unmount(tester);
        });

        for (final edited in const <bool>[true, false]) {
          testWidgets('runs nothing when the graph shows no card of the change any more'
              '${edited ? '' : ', also for an untouched form, which goes'}', (tester) async {
            await openSquash(tester);
            if (edited) {
              await type(tester, summary, 'mine');
            }
            details.ops++;
            source.respond = (_) => _layout(
              'op${details.ops}',
              replaced: const <String, String>{_mutable: 'kkkkkkkkkkkk'},
            );
            await save(tester);
            expect(graph.selected, isNull);
            expect(actions.ran, isEmpty);
            expect(unsaved(), edited ? (1, true) : (0, false));
            expect(inspector.draftsOutOfView, edited ? hasLength(1) : isEmpty);
            await unmount(tester);
          });
        }

        testWidgets("runs the squash when jj refuses to name its newest operation, and reports jj's refusal", (
          tester,
        ) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details.ops++;
          actions
            ..refuseHead = staleError('stale')
            ..refuse = staleError('stale');
          await save(tester);
          expect(actions.ran.single, isA<GraphSquash>());
          expect(graph.outcome.value!.error!.code, 'jj.stale_working_copy');
          expect(unsaved(), (1, true));
          await unmount(tester);
        });

        testWidgets('runs nothing when the graph cannot be read again, which shows; the text stays', (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details.ops++;
          source.respond = (_) => throw const ZanshinFfiException('jj.backend', 'no such object');
          await save(tester);
          expect(graph.error, isNotNull);
          expect(actions.ran, isEmpty);
          expect((shown(tester, summary), unsaved()), ('mine', (1, true)));
          await unmount(tester);
        });

        testWidgets('a refused plan does not hold it up: jj gives its reason on the run', (tester) async {
          await openSquash(tester);
          await type(tester, summary, 'mine');
          details
            ..ops += 1
            ..refusePlan = immutableError();
          actions.refuse = immutableError();
          await save(tester);
          expect(actions.ran.single, isA<GraphSquash>());
          expect(graph.outcome.value!.error, isNotNull);
          expect(unsaved(), (1, true));
          await unmount(tester);
        });
      });

      testWidgets('Save runs at once, without a reload, while the graph shows the newest operation', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        final int reads = source.requests.length;
        actions.hold = Completer<void>();
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        expect(actions.ran.single, isA<GraphSquash>());
        expect(source.requests, hasLength(reads));
        actions.hold!.complete();
        await tester.pump();
        await tester.pump();
        expect(unsaved(), (0, false));
        await unmount(tester);
      });

      testWidgets('while Save checks, a second one starts nothing, and it takes what was typed meanwhile', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        actions.holdHead = Completer<void>();
        await tester.tap(_button('inspector-save'));
        await type(tester, summary, 'mine, longer');
        await tester.tap(_button('inspector-save'));
        expect(actions.headReads, 1);
        actions.holdHead!.complete();
        await tester.pump();
        await tester.pump();
        expect((actions.ran.single as GraphSquash).editedDescription, 'mine, longer\n\nB\n');
        await unmount(tester);
      });

      testWidgets('Save waits for the text jj combines to since the last operation: a new one shows the hint', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        details
          ..combined = 'C\n\nD\n'
          ..holdPlan = Completer<void>();
        await landed(tester);
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        details.holdPlan!.complete();
        await tester.pump();
        await tester.pump();
        expect(actions.ran, isEmpty);
        expect((changed.evaluate().length, unsaved()), (1, (1, true)));
        await unmount(tester);
      });

      testWidgets('another change selected while Save checks does not stop the squash', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        actions.holdHead = Completer<void>();
        await tester.tap(_button('inspector-save'));
        graph.select(_at);
        await tester.pump();
        expect(unsaved(), (1, true));
        actions.holdHead!.complete();
        await tester.pump();
        await tester.pump();
        expect((actions.ran.single as GraphSquash).editedDescription, 'mine\n\nB\n');
        expect((graph.selected, unsaved()), (_at, (0, false)));
        await unmount(tester);
      });

      testWidgets('another change selected while a Save checks that then stops: the text stays, under the hint', (
        tester,
      ) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        details
          ..ops += 1
          ..combined = 'C\n\nD\n';
        actions.holdHead = Completer<void>();
        await tester.tap(_button('inspector-save'));
        graph.select(_at);
        actions.holdHead!.complete();
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect(actions.ran, isEmpty);
        expect(unsaved(), (1, true));
        graph.select(_mutable);
        await tester.pump();
        await tester.pump();
        expect((shown(tester, summary), changed.evaluate().length), ('mine', 1));
        await unmount(tester);
      });

      testWidgets('it goes after its squash ran, also when the change got another card meanwhile', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        actions.hold = Completer<void>();
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        expect(actions.ran.single, isA<GraphSquash>());

        // A divergent change's card has its commit's id for a key.
        const moved = 'kkkkkkkkkkkk';
        source.respond = (_) => _layout(
          'op${details.ops}',
          replaced: const <String, String>{_mutable: moved},
          changeIds: const <String>[_at, _mutable, _merge, _left, _right, _root],
        );
        await landed(tester);
        inspector.placeDrafts((
          left: const <String, List<String>>{
            _mutable: <String>['c$moved', other],
          },
          mutable: const <String>{'c$moved', other},
          successors: const <String, String?>{own: 'c$moved'},
        ));
        expect((inspector.squashFormOf(moved)?.summary, unsaved()), ('mine', (1, true)));

        actions.hold!.complete();
        await tester.pump();
        await tester.pump();
        expect(inspector.squashFormOf(moved), isNull);
        expect(unsaved(), (0, false));
        await unmount(tester);
      });

      testWidgets('a form closed while Save checks runs nothing', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        actions.holdHead = Completer<void>();
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        await tester.tap(_button('inspector-cancel'));
        actions.holdHead!.complete();
        await tester.pump();
        await tester.pump();
        expect(actions.ran, isEmpty);
        expect((summary.evaluate().length, unsaved()), (0, (0, false)));
        await unmount(tester);
      });

      group("a drop's form", () {
        const what = GraphDiffWhat(files: 1, hunks: 1, whole: true, name: 'a.txt');
        const command = 'jj squash --from wwwwwwww --into mmmmmmmm root-file:a.txt';

        Future<void> drop(
          WidgetTester tester, {
          String from = _at,
          List<String> paths = const <String>['a.txt'],
        }) async {
          await inspector.combineDrop(
            GraphSquash(from: <String>[from], into: _mutable, paths: paths, what: what),
            command,
          );
          await tester.pump();
        }

        Future<void> openDrop(WidgetTester tester, {String from = _at}) async {
          details.combined = 'A\n\nB\n';
          await pump(tester);
          await drop(tester, from: from);
          await type(tester, summary, 'mine');
        }

        for (final from in const <String>[_at, '@']) {
          testWidgets(
            'after an operation Save runs the same drop from $from: its files, its source and its destination',
            (
              tester,
            ) async {
              await openDrop(tester, from: from);
              // @ moves away, and the change it goes into gets another parent.
              source.respond = (_) => _layout('op${details.ops}', mutableParent: 3, workingCopy: _div);
              await landed(tester);
              expect(shown(tester, summary), 'mine');
              expect(find.text(command), findsOneWidget);
              await tester.tap(_button('inspector-save'));
              await tester.pump();
              await tester.pump();
              final squash = actions.ran.single as GraphSquash;
              expect(
                (squash.revision, squash.from.single, squash.into, squash.paths.single, squash.what),
                (null, _at, _mutable, 'a.txt', what),
              );
              expect(squash.editedDescription, 'mine\n\nB\n');
              await unmount(tester);
            },
          );
        }

        testWidgets('it goes when its source became immutable', (tester) async {
          await openDrop(tester);
          expect(unsaved(), (1, true));
          source.respond = (_) => _layout('op${details.ops}', flags: const <String, int>{_at: _imm});
          await landed(tester);
          expect(summary, findsNothing);
          expect(unsaved(), (0, false));
          await unmount(tester);
        });

        // Only a card keyed by its commit id, a divergent one's, is still there once its commit is hidden.
        for (final (String how, String from, String changeId, Map<String, int> flags, Map<String, String> replaced)
            in const <(String, String, String, Map<String, int>, Map<String, String>)>[
              ('has no card', _at, _at, <String, int>{}, <String, String>{_at: 'kkkkkkkkkkkk'}),
              ('has only its hidden commit', _div, 'vvvvvvvvvvvv', <String, int>{_div: _hidden}, <String, String>{}),
            ]) {
          final String commit = from == _div ? _div : 'c$from';

          /// The edited form of the drop from [from], whose source then $how.
          Future<void> openLost(WidgetTester tester) async {
            await openDrop(tester, from: from);
            source.respond = (_) => _layout('op${details.ops}', flags: flags, replaced: replaced);
            await landed(tester);
            expect((shown(tester, summary), unsaved()), ('mine', (1, true)));
          }

          testWidgets('it stays while its source $how, and goes once jj says that the source is gone', (tester) async {
            await openLost(tester);
            expect(inspector.draftsOutOfView.single.changeId, changeId);
            inspector.dropDrafts(<String>{changeId});
            await tester.pump();
            expect(summary, findsNothing);
            expect(unsaved(), (0, false));
            await unmount(tester);
          });

          testWidgets('Save while its source $how names the source by its change, and by its commit once jj says which '
              'of several it is', (tester) async {
            actions.refuse = immutableError();
            await openLost(tester);
            for (final named in <String>[changeId, 'cnewer', changeId]) {
              if (named == 'cnewer') {
                inspector.placeDrafts((
                  left: <String, List<String>>{
                    changeId: const <String>['cother', 'cnewer'],
                  },
                  mutable: const <String>{'cother', 'cnewer'},
                  successors: <String, String?>{commit: 'cnewer'},
                ));
                await tester.pump();
              } else if (actions.ran.isNotEmpty) {
                // A newer operation may have rewritten that commit: jj has not said yet.
                await landed(tester);
              }
              expect(details.plannedSquashes.last.from.single, named, reason: 'jj is asked about this squash');
              await tester.tap(_button('inspector-save'));
              await tester.pump();
              await tester.pump();
              final squash = actions.ran.last as GraphSquash;
              expect((squash.from.single, squash.into, squash.paths.single), (named, _mutable, 'a.txt'));
            }
            await unmount(tester);
          });

          testWidgets('while its source $how the form names the source by its change, and Save runs after an operation '
              'the graph does not show', (tester) async {
            await openLost(tester);
            expect(
              find.text('jj squash --from ${changeId.substring(0, 8)} --into mmmmmmmm root-file:a.txt'),
              findsOneWidget,
            );
            details.ops++;
            await tester.tap(_button('inspector-save'));
            for (var i = 0; i < 4; i++) {
              await tester.pump();
            }
            final squash = actions.ran.single as GraphSquash;
            expect((squash.from.single, squash.into, squash.paths.single), (changeId, _mutable, 'a.txt'));
            await unmount(tester);
          });

          testWidgets('it goes when its source $how and is immutable or abandoned with several others left', (
            tester,
          ) async {
            for (final abandoned in const <bool>[false, true]) {
              await openLost(tester);
              inspector.placeDrafts((
                left: <String, List<String>>{
                  changeId: <String>[if (!abandoned) commit, 'cother', 'cthird'],
                },
                mutable: const <String>{'cother', 'cthird'},
                successors: <String, String?>{if (abandoned) commit: null},
              ));
              await tester.pump();
              expect(summary, findsNothing);
              expect(unsaved(), (0, false));
              await unmount(tester);
              source.respond = (_) => _layout('op${details.ops}');
            }
          });

          testWidgets('Save runs nothing when its source $how only since the reload', (tester) async {
            await openDrop(tester, from: from);
            details.ops++;
            source.respond = (_) => _layout('op${details.ops}', flags: flags, replaced: replaced);
            await tester.tap(_button('inspector-save'));
            for (var i = 0; i < 4; i++) {
              await tester.pump();
            }
            expect(graph.layout!.operationId, 'op${details.ops}');
            expect(actions.ran, isEmpty);
            expect((shown(tester, summary), unsaved()), ('mine', (1, true)));
            await unmount(tester);
          });
        }

        testWidgets('Save runs nothing when the reload shows its source again but no card of its change', (
          tester,
        ) async {
          await openDrop(tester);
          source.respond = (_) => _layout('op${details.ops}', replaced: const <String, String>{_at: 'kkkkkkkkkkkk'});
          await landed(tester);
          details.ops++;
          source.respond = (_) => _layout(
            'op${details.ops}',
            replaced: const <String, String>{_mutable: 'kkkkkkkkkkkk'},
          );
          await tester.tap(_button('inspector-save'));
          for (var i = 0; i < 4; i++) {
            await tester.pump();
          }
          expect((graph.layout!.operationId, graph.selected), ('op${details.ops}', null));
          expect(actions.ran, isEmpty);
          expect(unsaved(), (1, true));
          await unmount(tester);
        });

        for (final same in const <bool>[true, false]) {
          testWidgets('the ${same ? 'same drop again keeps the typed text' : 'drop of another file starts anew'}', (
            tester,
          ) async {
            await openDrop(tester);
            details.combined = 'C\n\nD\n';
            await drop(tester, paths: <String>[if (same) 'a.txt' else 'b.txt']);
            expect((shown(tester, summary), shown(tester, fieldOfDetails)), same ? ('mine', 'B') : ('C', 'D'));
            expect(changed, same ? findsOneWidget : findsNothing);
            await unmount(tester);
          });
        }

        testWidgets(
          'the drop of another file that jj combines to the same text keeps the typed one and runs that drop',
          (
            tester,
          ) async {
            await openDrop(tester);
            await drop(tester, paths: const <String>['b.txt']);
            expect(shown(tester, summary), 'mine');
            await tester.tap(_button('inspector-save'));
            await tester.pump();
            await tester.pump();
            final squash = actions.ran.single as GraphSquash;
            expect((squash.paths.single, squash.editedDescription), ('b.txt', 'mine\n\nB\n'));
            await unmount(tester);
          },
        );

        testWidgets('another squash of the change that asks for no description runs', (tester) async {
          await openDrop(tester);
          details.combined = null;
          await inspector.squash(_mutable);
          await tester.pump();
          final squash = actions.ran.single as GraphSquash;
          expect((squash.revision, squash.editedDescription), (_mutable, null));
          await unmount(tester);
        });

        testWidgets("a drop whose source the plan's snapshot hid names it by its change, not by the hidden commit", (
          tester,
        ) async {
          details.combined = 'A\n\nB\n';
          await pump(tester);
          source.respond = (_) => _layout('op${details.ops}', flags: const <String, int>{_div: _hidden});
          details.dirty = true;
          await drop(tester, from: _div);
          expect(inspector.draftsOutOfView.single, (
            changeId: 'vvvvvvvvvvvv',
            at: (commitId: _div, operationId: 'op0'),
          ));
          await tester.tap(_button('inspector-save'));
          await tester.pump();
          await tester.pump();
          expect((actions.ran.single as GraphSquash).from.single, 'vvvvvvvvvvvv');
          await unmount(tester);
        });

        testWidgets('a drop from @ stays the one of that change when @ moves away while jj plans', (tester) async {
          source.respond = (_) => _layout('op${details.ops}', workingCopy: _div);
          details.combined = 'A\n\nB\n';
          await pump(tester);
          source.respond = (_) => _layout('op${details.ops}');
          details.dirty = true;
          await drop(tester, from: '@');
          await tester.tap(_button('inspector-save'));
          await tester.pump();
          await tester.pump();
          expect((actions.ran.single as GraphSquash).from.single, _div);
          await unmount(tester);
        });
      });

      for (final edited in const <bool>[false, true]) {
        testWidgets(
          'a drop that asks for another combined description replaces ${edited ? 'an edited' : 'an unedited'} one',
          (tester) async {
            await openSquash(tester);
            if (edited) {
              await type(tester, summary, 'for the squash into the parent');
            }
            details.combined = 'C\n\nD\n';
            const command = 'jj squash --from wwwwwwww --into mmmmmmmm';
            await inspector.combineDrop(const GraphSquash(from: <String>[_at], into: _mutable), command);
            await tester.pump();
            expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('C', 'D'));
            expect(find.text(command), findsOneWidget);
            expect(unsaved(), (0, false));
            await tester.tap(_button('inspector-save'));
            await tester.pump();
            await tester.pump();
            final squash = actions.ran.single as GraphSquash;
            expect((squash.from.single, squash.into, squash.editedDescription), (_at, _mutable, 'C\n\nD\n'));
            await unmount(tester);
          },
        );
      }

      testWidgets('while the working copy is stale it counts without its form, which Esc does not close unseen; after '
          'the update the form shows it', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        // Esc on another change than @ clears the picks before it closes the inspector.
        inspector.togglePick('src/a.dart');
        source.respond = (_) => throw staleError('stale');
        graph.configChanged();
        await tester.pump();
        await tester.pump();
        expect(graph.stale, isNotNull);
        expect(summary, findsNothing);
        expect(unsaved(), (1, true));

        // The fields took the focus with them: back into the inspector.
        tester
            .widget<Focus>(find.descendant(of: find.byType(GraphInspector), matching: find.byType(Focus)).first)
            .focusNode!
            .requestFocus();
        await tester.pump();
        await esc(tester);
        expect((inspector.pickedCount, graph.selected), (0, _mutable));
        expect(unsaved(), (1, true));

        details.ops++;
        source.respond = (_) => _layout('op${details.ops}');
        unawaited(graph.updateStale());
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect((shown(tester, summary), shown(tester, fieldOfDetails)), ('mine', 'B'));
        expect(unsaved(), (1, true));
        await tester.tap(_button('inspector-save'));
        await tester.pump();
        await tester.pump();
        expect((actions.ran.single as GraphSquash).editedDescription, 'mine\n\nB\n');
        await unmount(tester);
      });

      testWidgets('the typed text stays in the fields while the inspector is resized', (tester) async {
        await openSquash(tester);
        await type(tester, summary, 'mine');
        // The window gets smaller than the inspector: it is laid out again without a change of its model.
        tester.view.physicalSize = const Size(440, 700);
        await tester.pump();
        expect(tester.getSize(find.byType(GraphInspector)), const Size(440, 700));
        expect(shown(tester, summary), 'mine');
        expect(unsaved(), (1, true));
        await unmount(tester);
      });
    });
  });

  group('Story 10.38: the split, Finder keys, the description, parts', () {
    Finder divider() => find.byType(ZsSplitDivider);
    Axis axis(WidgetTester tester) => tester.widget<ZsSplitDivider>(divider()).axis;

    /// Pumps the same tree as `pump` at [width], so the inspector keeps its state.
    Future<void> resize(WidgetTester tester, double width) async {
      await tester.pumpWidget(
        shellHost(
          ImmutableReasonScope(
            reasons: null,
            child: Align(
              alignment: Alignment.topRight,
              child: SizedBox(
                width: width,
                height: 840,
                child: GraphInspector(model: inspector),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
    }

    test('the split keeps the files\' size in points: wide 600 → 220 … 268; a narrow 200 keeps the diff 140', () {
      const wide = InspectorSplit(wide: true, extent: 600);
      expect(wide.files(50), 220, reason: 'the files\' minimum');
      expect(wide.files(250), 250);
      expect(wide.files(1000), 600 - 12 - 320, reason: 'the diff keeps 320');
      expect(const InspectorSplit(wide: true, extent: 900).files(250), 250, reason: 'more room goes to the diff');
      const tiny = InspectorSplit(wide: false, extent: 200);
      expect(tiny.files(160), 200 - 12 - 140, reason: 'the diff\'s minimum wins');
      expect(const InspectorSplit(wide: false, extent: 100).files(160), 0, reason: 'never below 0');
    });

    testWidgets('the files keep their size while the inspector shrinks, give way to the diff\'s 320 and come back', (
      tester,
    ) async {
      unawaited(settings.update((s) => s.copyWith(layout: s.layout.copyWith(inspectorFilesWidth: 450))));
      await pump(tester, width: 900);
      await settle(tester);
      expect(axis(tester), Axis.horizontal);
      double files() => tester.widget<ZsSplitDivider>(divider()).value;
      double total() => tester.widget<ZsSplitDivider>(divider()).total;
      expect(files(), 450);
      await resize(tester, 860);
      await settle(tester);
      expect(files(), 450, reason: 'the diff takes the lost width');
      await resize(tester, 760);
      await settle(tester);
      expect(axis(tester), Axis.horizontal);
      expect(total() - 320, lessThan(450));
      expect(files(), total() - 320, reason: 'past the diff\'s minimum the files give way');
      await resize(tester, 900);
      await settle(tester);
      expect(files(), 450, reason: 'the files get their size back');
      expect(settings.value.layout.inspectorFilesWidth, 450, reason: 'resizing writes nothing');
      await unmount(tester);
    });

    testWidgets('the layout follows the width with hysteresis: 760 narrow, 790 wide, 760 wide, 730 narrow', (
      tester,
    ) async {
      await pump(tester, width: 760);
      await settle(tester);
      expect(axis(tester), Axis.vertical, reason: 'the first build: wide only from 780');
      await resize(tester, 790);
      expect(axis(tester), Axis.horizontal);
      await resize(tester, 760);
      expect(axis(tester), Axis.horizontal, reason: 'between 740 and 780 the last layout stays');
      await resize(tester, 730);
      expect(axis(tester), Axis.vertical);
      await unmount(tester);
    });

    testWidgets('a dragged divider writes its layout\'s size in points once, on release; a restart reads it back', (
      tester,
    ) async {
      await pump(tester, width: 900);
      await settle(tester);
      expect(axis(tester), Axis.horizontal);
      final Finder bar = divider();
      final ZsSplitDivider before = tester.widget(bar);
      expect(before.min, 220);
      expect(before.max, before.total - 320);
      final AppSettings stored = settings.value;
      final TestGesture drag = await tester.startGesture(tester.getCenter(bar), kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(40, 0));
      await tester.pump();
      final double dragged = (before.value + 40).roundToDouble();
      expect(tester.widget<ZsSplitDivider>(bar).value, dragged, reason: 'it follows the pointer');
      expect(settings.value, stored, reason: 'nothing is written per move');
      await drag.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(before.value, 250, reason: 'the default width');
      final LayoutSettings written = settings.value.layout;
      expect(written.inspectorFilesWidth, dragged);
      expect(written.inspectorFilesHeight, 160, reason: 'the other layout keeps its size');
      await unmount(tester);
      await settleSettingsWrites(tester, settings);
      final SettingsStore restarted = (await tester.runAsync(
        () => SettingsStore.load(File('${dir.path}/settings.json')),
      ))!;
      final graphOfSecond = GraphViewModel();
      final second = InspectorViewModel(
        graph: graphOfSecond,
        details: _Details(),
        viewed: ProjectViewedStore(restarted, '/r/a'),
        settings: restarted,
      );
      expect(second.filesSize(wide: true), dragged);
      expect(second.filesSize(wide: false), 160);
      graphOfSecond.dispose();
      second.dispose();
    });

    testWidgets('the split follows another settings writer', (tester) async {
      await pump(tester, width: 900);
      await settle(tester);
      final Finder bar = divider();
      expect(tester.widget<ZsSplitDivider>(bar).value, 250);
      // The value changes at once; the write itself settles at teardown (it cannot finish in the fake zone).
      unawaited(settings.update((s) => s.copyWith(layout: s.layout.copyWith(inspectorFilesWidth: 300))));
      await settle(tester);
      final ZsSplitDivider after = tester.widget<ZsSplitDivider>(bar);
      expect(after.value, 300);
      await unmount(tester);
    });

    testWidgets('a double-click on the divider writes the layout\'s default size: 250 wide, 160 narrow', (
      tester,
    ) async {
      for (final (double width, bool wide, double size) in const <(double, bool, double)>[
        (900, true, 250),
        (460, false, 160),
      ]) {
        unawaited(
          settings.update(
            (s) => s.copyWith(layout: s.layout.copyWith(inspectorFilesWidth: 400, inspectorFilesHeight: 130)),
          ),
        );
        await pump(tester, width: width);
        await settle(tester);
        expect(axis(tester), wide ? Axis.horizontal : Axis.vertical);
        final Finder bar = divider();
        await tester.tap(bar);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(bar);
        await settle(tester);
        final LayoutSettings layout = settings.value.layout;
        expect(wide ? layout.inspectorFilesWidth : layout.inspectorFilesHeight, size);
        expect(
          wide ? layout.inspectorFilesHeight : layout.inspectorFilesWidth,
          wide ? 130 : 400,
          reason: 'the other layout stays',
        );
        await tester.pump(const Duration(milliseconds: 500));
        await unmount(tester);
      }
    });

    testWidgets(
      'a long description shows 3 lines and Show more; open shows all and Show less; a new selection closes it',
      (
        tester,
      ) async {
        final String body = <String>[for (var i = 1; i <= 10; i++) 'line $i'].join('\n');
        details.descriptions[_mutable] = 'Subject\n\n$body\n';
        details.descriptions[_left] = 'Other\n\n$body\n';
        await pump(tester);
        await settle(tester);
        Text text() => tester.widget<Text>(find.text(body));
        final Finder showMore = find.text('Show more');
        final Text closed = text();
        expect(closed.maxLines, 3);
        expect(showMore, findsOneWidget);
        await tester.tap(showMore);
        await tester.pump();
        final Text opened = text();
        expect(opened.maxLines, isNull);
        expect(find.text('Show less'), findsOneWidget);
        expect(inspector.isOpen(_mutable), isFalse, reason: 'the button does not open the describe form');
        graph.select(_left);
        await settle(tester);
        final Text otherSelection = text();
        expect(otherSelection.maxLines, 3, reason: 'another selection starts closed');
        expect(showMore, findsOneWidget);
        details.descriptions[_mutable] = 'Subject\n\nshort\n';
        graph.select(_mutable);
        await settle(tester);
        expect(find.text('short'), findsOneWidget);
        expect(showMore, findsNothing, reason: 'a short body has no button');
        await unmount(tester);
      },
    );

    /// 40 files f0.txt … f39.txt on the mutable change.
    void fortyFiles() {
      details
        ..files[_mutable] = <FileChange>[
          for (var i = 0; i < 40; i++) FileChange(path: 'f$i.txt', kind: FileChangeKind.modified),
        ]
        ..fileDiffs[_mutable] = <FileDiff>[
          for (var i = 0; i < 40; i++)
            fileDiff(
              'f$i.txt',
              added: 1,
              fingerprint: 'f$i',
              hunks: <Hunk>[
                hunk(
                  before: (start: 0, end: 0),
                  after: (start: 0, end: 1),
                  lines: <HunkLine>[HunkLine(kind: HunkLineKind.added, text: 'body $i\n', right: 1)],
                ),
              ],
            ),
        ];
    }

    Future<void> focusList(WidgetTester tester) async {
      await tester.tap(find.text('f0.txt').first);
      await settle(tester);
    }

    testWidgets('↓ ×20 in a 40-file list: row 21 is current, in view, and its diff shows', (tester) async {
      fortyFiles();
      await pump(tester);
      await settle(tester);
      await focusList(tester);
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await settle(tester);
      expect(inspector.focusedPath, 'f20.txt');
      expect(find.text('body 20'), findsOneWidget, reason: 'its diff shows');
      final Finder row = find.text('f20.txt').first;
      final Rect list = tester.getRect(find.ancestor(of: row, matching: find.byType(Scrollable)).first);
      final Rect rect = tester.getRect(row);
      expect(rect.top >= list.top - 0.5 && rect.bottom <= list.bottom + 0.5, isTrue, reason: '$rect in $list');
      expect(tester.getRect(find.byKey(const ValueKey<String>('inspector-diff'))).top, lessThan(840));
      // The current row carries the 1.5 px accent ring while the list has focus, and only then.
      Border? ringOf(String path) {
        final Finder container = find
            .descendant(
              of: find.ancestor(of: find.text(path).first, matching: find.byType(InspectorFileRow)),
              matching: find.byType(Container),
            )
            .first;
        return (tester.widget<Container>(container).foregroundDecoration! as BoxDecoration).border as Border?;
      }

      final ZsColors colors = ZsColors.of(tester.element(row));
      final Border? ringFocused = ringOf('f20.txt');
      expect(ringFocused, Border.all(color: colors.accent, width: 1.5));
      expect(ringOf('f19.txt'), isNull);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      final Border? ringUnfocused = ringOf('f20.txt');
      expect(ringUnfocused, isNull, reason: 'no ring once the list loses focus');
      await unmount(tester);
    });

    testWidgets('a row keeps its own state when the current row moves (one key per file, not per current row)', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      Element rowOf(String path) => tester.element(_fileRow(path));
      await tester.tap(_fileRow('src/a.dart'));
      await settle(tester);
      final Element a = rowOf('src/a.dart');
      const renamed = 'src/new.dart';
      final Element next = rowOf(renamed);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(inspector.focusedPath, 'src/new.dart');
      expect(identical(rowOf('src/a.dart'), a), isTrue, reason: 'the old current row keeps its element');
      expect(identical(rowOf(renamed), next), isTrue, reason: 'the new current row keeps its element');
      await unmount(tester);
    });

    testWidgets('a new file starts its diff at the top and the left; another change starts its list at the top', (
      tester,
    ) async {
      FileDiff long(String path) => fileDiff(
        path,
        added: 80,
        fingerprint: path,
        hunks: <Hunk>[
          hunk(
            before: (start: 0, end: 0),
            after: (start: 0, end: 80),
            lines: <HunkLine>[
              for (var i = 0; i < 80; i++)
                HunkLine(kind: HunkLineKind.added, text: '${'x' * 160} $path $i\n', right: i + 1),
            ],
          ),
        ],
      );
      details
        ..files[_mutable] = <FileChange>[
          for (var i = 0; i < 40; i++) FileChange(path: 'f$i.txt', kind: FileChangeKind.modified),
        ]
        ..fileDiffs[_mutable] = <FileDiff>[for (var i = 0; i < 40; i++) long('f$i.txt')]
        ..files[_left] = const <FileChange>[FileChange(path: 'f1.txt', kind: FileChangeKind.modified)]
        ..fileDiffs[_left] = <FileDiff>[long('f1.txt')];
      await pump(tester, width: 1000);
      await settle(tester);
      final Finder f1Row = find.text('f1.txt').first;
      final Finder scrollable = find.byType(Scrollable);
      final Matcher atTopLeft = everyElement(0);
      await tester.tap(f1Row);
      await settle(tester);
      List<ScrollPosition> diffScrolls() => tester
          .stateList<ScrollableState>(
            find.descendant(of: find.byType(InspectorDiffView), matching: find.byType(Scrollable)),
          )
          .map((s) => s.position)
          .toList();
      Future<void> scrollDiff() async {
        for (final ScrollPosition p in diffScrolls()) {
          p.jumpTo(p.maxScrollExtent);
        }
        await tester.pump();
        expect(diffScrolls().where((p) => p.pixels > 0), hasLength(2), reason: 'down and right');
      }

      await scrollDiff();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(inspector.focusedPath, 'f2.txt');
      final List<ScrollPosition> scrollsOfF2 = diffScrolls();
      expect(scrollsOfF2.map((p) => p.pixels), atTopLeft, reason: 'another file starts at the top left');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await settle(tester);
      expect(inspector.focusedPath, 'f1.txt');
      await scrollDiff();
      final ScrollPosition list = tester
          .state<ScrollableState>(
            find.ancestor(of: find.text('f0.txt').first, matching: scrollable).first,
          )
          .position;
      list.jumpTo(list.maxScrollExtent);
      await tester.pump();
      expect(list.pixels, greaterThan(0));
      graph.select(_left);
      await settle(tester);
      expect(inspector.focusedPath, 'f1.txt', reason: 'the same path on another change');
      final List<ScrollPosition> scrollsOfLeft = diffScrolls();
      expect(scrollsOfLeft.map((p) => p.pixels), atTopLeft, reason: 'another change starts at the top left');
      expect(
        tester
            .state<ScrollableState>(
              find.ancestor(of: f1Row, matching: scrollable).first,
            )
            .position
            .pixels,
        0,
        reason: 'another change\'s list starts at its top',
      );
      await unmount(tester);
    });

    testWidgets('a held key\'s file that goes in a reload during the pause is not read; the row falls back', (
      tester,
    ) async {
      fortyFiles();
      await pump(tester);
      await settle(tester);
      await focusList(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 10));
      expect(inspector.focusedPath, 'f1.txt');
      details
        ..files[_mutable] = details.files[_mutable]!.where((f) => f.path != 'f3.txt').toList()
        ..fileDiffs[_mutable] = details.fileDiffs[_mutable]!.where((f) => f.path != 'f3.txt').toList();
      await reload(tester);
      final int reads = details.focusReads.length;
      await tester.pump(const Duration(milliseconds: 100));
      await settle(tester);
      expect(inspector.focusedPath, 'f1.txt', reason: 'the gone file is not focused');
      expect(details.focusReads.length, reads, reason: 'and not read');
      final Finder f1Row = find.text('f1.txt').first;
      final ZsColors colors = ZsColors.of(tester.element(f1Row));
      expect(tester.widget<Text>(f1Row).style!.color, colors.text, reason: 'the current row');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await unmount(tester);
    });

    testWidgets('the top part takes at most 48 % of the body and scrolls; the split keeps the rest', (tester) async {
      final String body = <String>[for (var i = 1; i <= 80; i++) 'line $i'].join('\n');
      details.descriptions[_mutable] = 'Subject\n\n$body\n';
      await pump(tester);
      await settle(tester);
      await tester.tap(find.text('Show more'));
      await settle(tester);
      final Finder top = find.byWidgetPredicate((w) => w is ZsScrollArea && w.identifier == 'inspector-body');
      final Rect area = tester.getRect(top);
      final double bottom = tester.getRect(find.byType(GraphInspector)).bottom;
      expect(area.height, lessThanOrEqualTo((bottom - area.top) * .48 + .5));
      final ScrollPosition scroll = tester
          .state<ScrollableState>(find.descendant(of: top, matching: find.byType(Scrollable)).first)
          .position;
      expect(scroll.maxScrollExtent, greaterThan(0), reason: 'the top part scrolls');
      expect(tester.getRect(find.byType(ZsSplitDivider)).bottom, lessThan(bottom), reason: 'the split stays in view');
      await unmount(tester);
    });

    testWidgets('a held ↓: the row moves at once, one diff read for the last row after an 80 ms pause', (
      tester,
    ) async {
      fortyFiles();
      await pump(tester);
      await settle(tester);
      await focusList(tester);
      final int reads = details.focusReads.length;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 10));
      }
      final ZsColors colors = ZsColors.of(tester.element(find.text('f0.txt').first));
      expect(tester.widget<Text>(find.text('f6.txt').first).style!.color, colors.text, reason: 'the current row');
      final int readsWhileHeld = details.focusReads.length;
      expect(readsWhileHeld, reads + 1, reason: 'the key down read f1 only');
      expect(inspector.focusedPath, 'f1.txt');
      await tester.pump(const Duration(milliseconds: 100));
      await settle(tester);
      expect(inspector.focusedPath, 'f6.txt');
      final int readsAfterPause = details.focusReads.length;
      expect(readsAfterPause, reads + 2);
      expect(details.focusReads.last.$2, <String>['f6.txt']);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await unmount(tester);
    });

    testWidgets('Space flips the current file\'s pick, V its Viewed mark; on an immutable change Space does nothing', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      await tester.tap(_fileRow('src/a.dart'));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(inspector.focusedPath, 'src/new.dart');
      expect(inspector.fileState('src/new.dart'), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(inspector.fileState('src/new.dart'), isTrue);
      expect(inspector.isViewed('src/new.dart'), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pump();
      expect(inspector.isViewed('src/new.dart'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pump();
      expect(inspector.isViewed('src/new.dart'), isFalse);
      // A held Space or V flips once, not per repeat.
      for (final key in <LogicalKeyboardKey>[LogicalKeyboardKey.space, LogicalKeyboardKey.keyV]) {
        await tester.sendKeyDownEvent(key);
        await tester.sendKeyRepeatEvent(key);
        await tester.sendKeyRepeatEvent(key);
        await tester.sendKeyUpEvent(key);
        await tester.pump();
      }
      expect(inspector.fileState('src/new.dart'), isFalse);
      expect(inspector.isViewed('src/new.dart'), isTrue);
      await unmount(tester);

      details
        ..files[_left] = const <FileChange>[FileChange(path: 'l.txt', kind: FileChangeKind.modified)]
        ..fileDiffs[_left] = <FileDiff>[fileDiff('l.txt', fingerprint: 'fl')];
      await pump(tester, select: _left);
      await settle(tester);
      await tester.tap(find.text('l.txt').first);
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(inspector.hasPick('l.txt'), isFalse);
      await unmount(tester);
    });

    const s1 = HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1);
    const s2 = HunkKey(oldStart: 5, oldCount: 1, newStart: 5, newCount: 1);
    const s3 = HunkKey(oldStart: 9, oldCount: 1, newStart: 9, newCount: 1);
    Finder partBox(int i) =>
        find.byWidgetPredicate((w) => w is ZsCheckbox && w.identifier == 'inspector-part-check').at(i);

    /// The mutable change's one file `p.txt`: one hunk of three parts (sections s1, s2, s3).
    void threeParts() {
      HunkLine line(HunkLineKind kind, String text, {int? left, int? right}) =>
          HunkLine(kind: kind, text: '$text\n', left: left, right: right);
      details
        ..files[_mutable] = const <FileChange>[FileChange(path: 'p.txt', kind: FileChangeKind.modified)]
        ..fileDiffs[_mutable] = <FileDiff>[
          fileDiff(
            'p.txt',
            added: 3,
            removed: 3,
            fingerprint: 'fp',
            sections: const <HunkKey>[s1, s2, s3],
            hunks: <Hunk>[
              hunk(
                before: (start: 0, end: 11),
                after: (start: 0, end: 11),
                sections: const <HunkKey>[s1, s2, s3],
                lines: <HunkLine>[
                  line(HunkLineKind.context, 'c1', left: 1, right: 1),
                  line(HunkLineKind.removed, 'old 2', left: 2),
                  line(HunkLineKind.added, 'new 2', right: 2),
                  line(HunkLineKind.context, 'c3', left: 3, right: 3),
                  line(HunkLineKind.removed, 'old 6', left: 6),
                  line(HunkLineKind.added, 'new 6', right: 6),
                  line(HunkLineKind.context, 'c7', left: 7, right: 7),
                  line(HunkLineKind.removed, 'old 10', left: 10),
                  line(HunkLineKind.added, 'new 10', right: 10),
                ],
              ),
            ],
          ),
        ];
    }

    testWidgets(
      'a file picked whole shows every part checked; toggling one leaves the others checked',
      (
        tester,
      ) async {
        threeParts();
        await pump(tester, width: 1000);
        await settle(tester);
        inspector.togglePick('p.txt');
        await settle(tester);
        expect(
          <bool?>[for (var i = 0; i < 3; i++) tester.widget<ZsCheckbox>(partBox(i)).value],
          <bool?>[
            true,
            true,
            true,
          ],
        );
        final Finder firstPart = partBox(0);
        await tester.ensureVisible(firstPart);
        await tester.pump();
        await tester.tap(firstPart);
        await settle(tester);
        expect(
          <bool?>[for (var i = 0; i < 3; i++) tester.widget<ZsCheckbox>(partBox(i)).value],
          <bool?>[
            false,
            true,
            true,
          ],
        );
        expect(tester.widget<ZsCheckbox>(firstPart).label, 'Pick line 2', reason: 'the part names its lines');
        await unmount(tester);
      },
    );

    testWidgets('a hunk of three parts: the second part alone selects only its section', (tester) async {
      threeParts();
      await pump(tester, width: 1000);
      await settle(tester);
      expect(
        find.byWidgetPredicate((w) => w is ZsCheckbox && w.identifier == 'inspector-part-check'),
        findsNWidgets(3),
        reason: 'one box per part, no hunk box',
      );
      expect(find.text('3 parts'), findsNothing, reason: 'no hunk header');
      final Finder secondPart = partBox(1);
      await tester.ensureVisible(secondPart);
      await tester.pump();
      await tester.tap(secondPart);
      await settle(tester);
      expect(tester.widget<ZsCheckbox>(secondPart).value, isTrue);
      expect(tester.widget<ZsCheckbox>(partBox(0)).value, isFalse);
      final split = inspector.composerAction! as GraphSplit;
      expect(split.hunks!.files.single.hunks, <HunkKey>[s2]);
      // The pick column marks only the second part's lines.
      expect(
        <bool>[
          for (final t in <String>['old 2', 'new 2', 'c3', 'old 6', 'new 6', 'c7', 'old 10']) _lineLit(tester, t),
        ],
        <bool>[
          false,
          false,
          false,
          true,
          true,
          false,
          false,
        ],
      );
      await unmount(tester);
    });

    testWidgets(
      'Story 10.42: an unpicked part box hides with the pointer outside and shows while the code is hovered',
      (
        tester,
      ) async {
        threeParts();
        await pump(tester, width: 1000);
        await settle(tester);
        inspector.togglePart('p.txt', s2);
        await settle(tester);
        double opacity(Finder box) => tester
            .widget<AnimatedOpacity>(find.ancestor(of: box, matching: find.byType(AnimatedOpacity)).first)
            .opacity;
        final Finder firstPart = partBox(0);
        final double firstOutside = opacity(firstPart);
        expect(firstOutside, 0, reason: 'unpicked');
        expect(opacity(partBox(1)), 1, reason: 'picked');
        final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(find.text('c3')));
        await settle(tester);
        final double firstHovered = opacity(firstPart);
        expect(firstHovered, 1, reason: 'the code pane is hovered');
        await mouse.moveTo(Offset.zero);
        await settle(tester);
        final double firstAfterLeave = opacity(firstPart);
        expect(firstAfterLeave, 0);
        await unmount(tester);
      },
    );

    testWidgets("Hunk Grip Study: the pointer on a part's box lights the strip on its rows, and leaving removes it", (
      tester,
    ) async {
      threeParts();
      await pump(tester, width: 1000);
      await settle(tester);
      bool edged(String text) => _lineLit(tester, text);
      const texts = <String>['old 2', 'new 2', 'c3', 'old 6', 'new 6'];
      expect(<bool>[for (final t in texts) edged(t)], <bool>[false, false, false, false, false]);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(partBox(0)));
      await settle(tester);
      expect(<bool>[for (final t in texts) edged(t)], <bool>[true, true, false, false, false], reason: 'part 1 only');
      await mouse.moveTo(Offset.zero);
      await settle(tester);
      expect(<bool>[for (final t in texts) edged(t)], <bool>[false, false, false, false, false]);
      await unmount(tester);
    });

    /// [threeParts] with 40 left lines (a bottom gap of 30) and a second file `q.txt` like it; gap reads answer the
    /// tail lines 11-40.
    void gappedParts() {
      threeParts();
      final FileDiff file = details.fileDiffs[_mutable]!.single;
      FileDiff gapped(String path) => fileDiff(
        path,
        added: 3,
        removed: 3,
        fingerprint: 'f$path',
        sections: file.sections,
        hunks: file.hunks,
        leftLineCount: 40,
      );
      details
        ..files[_mutable] = const <FileChange>[
          FileChange(path: 'p.txt', kind: FileChangeKind.modified),
          FileChange(path: 'q.txt', kind: FileChangeKind.modified),
        ]
        ..fileDiffs[_mutable] = <FileDiff>[gapped('p.txt'), gapped('q.txt')]
        ..lines = <HunkLine>[
          for (var n = 11; n <= 40; n++) HunkLine(kind: HunkLineKind.context, text: 'tail $n\n', left: n, right: n),
        ];
    }

    Future<void> showAll(WidgetTester tester) async {
      final Finder all = find.bySemanticsIdentifier('inspector-unchanged-all');
      await tester.ensureVisible(all);
      await tester.pump();
      await tester.tap(all);
      await settle(tester);
    }

    testWidgets('Story 10.43: a gap row reads its lines through the details port at `-r` the shown change', (
      tester,
    ) async {
      gappedParts();
      await pump(tester, width: 1000);
      await settle(tester);
      final Finder bottomGap = find.text('30 unchanged lines');
      expect(bottomGap, findsOneWidget, reason: 'the bottom gap');
      expect(find.text('2 unchanged lines'), findsNWidgets(2), reason: 'the holes inside the hunk');
      await showAll(tester);
      expect(details.lineReads, <(String, String, int, int, DiffWhitespace)>[
        ('c$_mutable', 'p.txt', 10, 40, DiffWhitespace.exact),
      ]);
      expect(bottomGap, findsNothing, reason: 'opened whole, the row goes');
      expect(find.text('tail 40'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Story 10.43: after "Ignore all whitespace" a gap reads at -w', (tester) async {
      gappedParts();
      await pump(tester, width: 1000);
      await settle(tester);
      inspector.setWhitespace(DiffWhitespaceSetting.ignoreAll);
      await settle(tester);
      await showAll(tester);
      expect(details.lineReads.single.$5, DiffWhitespace.ignoreAllSpace);
      await unmount(tester);
    });

    testWidgets("Story 10.43: the dimmed previous file's gap rows show their counts, no controls, and read nothing", (
      tester,
    ) async {
      gappedParts();
      await pump(tester, width: 1000);
      await settle(tester);
      expect(find.bySemanticsIdentifier('inspector-unchanged-all'), findsOneWidget);
      details.holdDiff = true;
      await tester.tap(_fileRow('q.txt'));
      await settle(tester);
      expect(inspector.previousDiff, isNotNull);
      expect(find.text('30 unchanged lines'), findsOneWidget, reason: 'the count still shows');
      for (final control in <String>[
        'inspector-unchanged-all',
        'inspector-unchanged-show',
        'inspector-unchanged-down',
        'inspector-unchanged-up',
      ]) {
        expect(find.bySemanticsIdentifier(control), findsNothing, reason: control);
      }
      expect(details.lineReads, isEmpty);
      details.heldDiffs.single.$3.complete(details.diffOf(_mutable, paths: <String>['q.txt']));
      await settle(tester);
      await unmount(tester);
    });

    testWidgets('Story 10.43: after a rewrite a gap reads the commit on screen, then the new one, and stays open', (
      tester,
    ) async {
      gappedParts();
      await pump(tester, width: 1000);
      await settle(tester);
      // An operation rewrites the change with the same changes to p.txt; its new diff is held.
      details.holdDiff = true;
      _commit = 'd';
      await reload(tester);
      await settle(tester);
      expect(details.heldDiffs, hasLength(1), reason: 'the new focus read');
      final Finder oldTail = find.text('tail 40');
      await showAll(tester);
      expect(details.lineReads, <(String, String, int, int, DiffWhitespace)>[
        ('c$_mutable', 'p.txt', 10, 40, DiffWhitespace.exact),
      ], reason: 'the diff on screen is still c…');
      expect(oldTail, findsOneWidget);
      details.lines = <HunkLine>[
        for (var n = 11; n <= 40; n++) HunkLine(kind: HunkLineKind.context, text: 'new $n\n', left: n, right: n),
      ];
      details.heldDiffs.single.$3.complete(details.diffOf(_mutable, paths: <String>['p.txt']));
      await settle(tester);
      expect(details.lineReads, <(String, String, int, int, DiffWhitespace)>[
        ('c$_mutable', 'p.txt', 10, 40, DiffWhitespace.exact),
        ('d$_mutable', 'p.txt', 10, 40, DiffWhitespace.exact),
      ]);
      expect(oldTail, findsNothing);
      expect(find.text('new 40'), findsOneWidget, reason: "the new commit's lines");
      expect(find.text('30 unchanged lines'), findsNothing, reason: 'still open whole');
      await unmount(tester);
    });

    testWidgets('Story 10.43: a refused re-read after a rewrite closes the gap', (tester) async {
      gappedParts();
      await pump(tester, width: 1000);
      await settle(tester);
      await showAll(tester);
      final Finder tail = find.text('tail 40');
      expect(tail, findsOneWidget);
      details.refuseLines = const ZanshinFfiException('jj.internal', 'no');
      _commit = 'd';
      await reload(tester);
      await settle(tester);
      expect(details.lineReads.last.$1, 'd$_mutable');
      expect(tail, findsNothing);
      expect(find.text('30 unchanged lines'), findsOneWidget, reason: 'closed again');
      await unmount(tester);
    });

    testWidgets('Story 10.43: an operation that keeps the shown commit reads no gap again', (tester) async {
      gappedParts();
      await pump(tester, width: 1000);
      await settle(tester);
      await showAll(tester);
      await reload(tester);
      await settle(tester);
      expect(details.lineReads, hasLength(1), reason: 'the same commit: its lines stay');
      expect(find.text('tail 40'), findsOneWidget);
      await unmount(tester);
    });
  });

  test('the layout persists in the settings file and opens from it after a restart', () async {
    final model = GraphViewModel();
    final first = InspectorViewModel(
      graph: model,
      details: _Details(),
      viewed: ProjectViewedStore(settings, '/r/a'),
      settings: settings,
    )..setLayout(DiffLayoutSetting.sideBySide);
    // Writes run in order: awaiting a later one awaits the layout's.
    await settings.update((s) => s.copyWith(general: s.general.copyWith(hideControls: false)));
    // The project's new state id is written last. A store that starts without it writes its own after the test, and
    // that write creates the deleted folder again.
    await settings.settled;
    final SettingsStore restarted = await SettingsStore.load(File('${dir.path}/settings.json'));
    final second = InspectorViewModel(
      graph: model,
      details: _Details(),
      viewed: ProjectViewedStore(restarted, '/r/a'),
      settings: restarted,
    );
    expect(second.layout, DiffLayoutSetting.sideBySide);
    first.dispose();
    second.dispose();
    model.dispose();
  });

  test('Story 10.33: the whitespace mode persists in the settings file and opens from it after a restart', () async {
    final model = GraphViewModel();
    final first = InspectorViewModel(
      graph: model,
      details: _Details(),
      viewed: ProjectViewedStore(settings, '/r/a'),
      settings: settings,
    )..setWhitespace(DiffWhitespaceSetting.ignoreAll);
    // Writes run in order: awaiting a later one awaits the mode's.
    await settings.update((s) => s.copyWith(general: s.general.copyWith(hideControls: false)));
    // The state id's write too, as in the layout's test.
    await settings.settled;
    final SettingsStore restarted = await SettingsStore.load(File('${dir.path}/settings.json'));
    final second = InspectorViewModel(
      graph: model,
      details: _Details(),
      viewed: ProjectViewedStore(restarted, '/r/a'),
      settings: restarted,
    );
    expect(second.whitespace, DiffWhitespaceSetting.ignoreAll);
    first.dispose();
    second.dispose();
    model.dispose();
  });

  test('ProjectViewedStore: a path outside the registry keeps its marks in memory; the newest 2000 stay', () {
    addTearDown(() => settings.settled);
    final memory = ProjectViewedStore(settings, '/r/none');
    final AppSettings before = settings.value;
    memory.save(<String>{'k1'});
    expect(memory.load(), <String>{'k1'});
    expect(settings.value, before);
    final stored = ProjectViewedStore(settings, '/r/a')..save(<String>{for (var i = 0; i < 2005; i++) 'k$i'});
    expect(stored.load(), hasLength(2000));
    expect(stored.load().first, 'k5', reason: 'the oldest go');
    expect(viewedKey('abc', 'a:b.dart', 'ff'), 'abc:ff:a:b.dart');
  });

  test('Story 10.37: a Viewed mark writes the project\'s state file, never settings.json', () async {
    final store = ProjectViewedStore(settings, '/r/a');
    // The first open gives the entry its state id: that is the one settings write.
    expect(store.load(), isEmpty);
    await Future<void>.delayed(Duration.zero);
    await settings.settled;
    final file = File('${dir.path}/settings.json');
    final String before = file.readAsStringSync();
    final String id = settings.value.projects.projects.first.stateId!;
    store.save(<String>{'k1', 'k2'});
    await settings.settled;
    expect(file.readAsStringSync(), before);
    expect(
      ProjectState.fromJson(
        jsonDecode(File('${dir.path}/projects/$id.json').readAsStringSync()) as Map<String, Object?>,
      ).viewedFiles,
      <String>['k1', 'k2'],
    );
  });

  group('Story 10.39: name-first rows, tree or flat, copy, Reveal, Open in Editor', () {
    late Directory work;
    late String root;
    late String bin;
    late ShellToasts toasts;
    // Each start as the program followed by its arguments.
    late List<List<String>> started;
    late List<String> copied;

    setUp(() {
      work = Directory.systemTemp.createTempSync('zanshin_files');
      root = '${work.path}/repo';
      bin = '${work.path}/bin';
      Directory('$root/src').createSync(recursive: true);
      File('$root/src/a.dart').writeAsStringSync('a');
      Directory(bin).createSync();
      final idea = File('$bin/idea')..writeAsStringSync('#!/bin/sh\nexit 1\n');
      Process.runSync('chmod', <String>['+x', idea.path]);
      toasts = ShellToasts();
      started = <List<String>>[];
      copied = <String>[];
    });

    tearDown(() {
      toasts.dispose();
      work.deleteSync(recursive: true);
    });

    ProjectFiles files() => ProjectFiles(
      root: root,
      settings: settings,
      toasts: toasts,
      environment: () => <String, String>{'PATH': bin},
      start: (executable, arguments, environment) async => started.add(<String>[executable, ...arguments]),
    );

    /// Records clipboard writes in [copied] until the test ends.
    void recordClipboard(WidgetTester tester) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map<Object?, Object?>)['text']! as String);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    /// Right-clicks [finder] and lets the menu come in.
    Future<void> rightClick(WidgetTester tester, Finder finder) async {
      await tester.tap(finder, buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    /// Chooses the open menu's row labelled [label]; it runs after the row's blink.
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    ZsMenuItem item(WidgetTester tester, String identifier) => tester
        .widgetList<ZsMenuAnchor>(find.byType(ZsMenuAnchor))
        .expand((anchor) => anchor.entries)
        .whereType<ZsMenuItem>()
        .firstWhere((item) => item.identifier == identifier);

    testWidgets('a long path at 460 points keeps the whole name; the folder is cut in its head', (tester) async {
      const long = 'packages/logic_designer/lib/src/presentation/widgets/automation_overview_page.dart';
      details.files[_left] = const <FileChange>[FileChange(path: long, kind: FileChangeKind.modified)];
      await pump(tester, select: _left);
      await settle(tester);
      RenderParagraph paragraph(String text) =>
          tester.renderObject<RenderParagraph>(find.descendant(of: _fileRow(long), matching: find.text(text)));
      final RenderParagraph name = paragraph('automation_overview_page.dart');
      expect(name.size.width, name.getMaxIntrinsicWidth(double.infinity), reason: 'the name whole');
      expect(name.didExceedMaxLines, isFalse);
      final RenderParagraph head = paragraph('packages/logic_designer/lib/src/presentation/');
      expect(head.size.width, lessThan(head.getMaxIntrinsicWidth(double.infinity)), reason: 'the head gives way');
      await unmount(tester);
    });

    testWidgets('the Files header switches to the tree; after a restart the list is a tree of the same files', (
      tester,
    ) async {
      details.files[_mutable] = const <FileChange>[
        FileChange(path: 'src/a.dart', kind: FileChangeKind.modified),
        FileChange(path: 'src/new.dart', kind: FileChangeKind.renamed, fromPath: 'src/old.dart'),
        FileChange(path: 'top.txt', kind: FileChangeKind.added),
      ];
      await pump(tester);
      await settle(tester);
      final Finder folder = find.byKey(const ValueKey<String>('inspector-folder src'));
      expect(folder, findsNothing, reason: 'flat by default');
      await tester.tap(find.bySemanticsLabel('Tree'));
      await settle(tester);
      expect(settings.value.general.diffFileList, DiffFileListSetting.tree);
      expect(folder, findsOneWidget);
      await unmount(tester);
      await settleSettingsWrites(tester, settings);

      // A new store on the same file: the app's restart.
      settings = (await tester.runAsync(() => SettingsStore.load(File('${dir.path}/settings.json'))))!;
      await pump(tester);
      await settle(tester);
      expect(inspector.fileList, DiffFileListSetting.tree);
      expect(folder, findsOneWidget);
      for (final path in <String>['src/a.dart', 'src/new.dart', 'top.txt']) {
        expect(_fileRow(path), findsOneWidget, reason: path);
        expect(tester.widget<InspectorFileRow>(_fileRow(path)).tree, isTrue);
      }
      await unmount(tester);
    });

    testWidgets('tree keys: ← goes to the folder, ← again collapses, → expands; a folder picks its files', (
      tester,
    ) async {
      unawaited(settings.update((s) => s.copyWith.general(diffFileList: DiffFileListSetting.tree)));
      details.files[_mutable] = const <FileChange>[
        FileChange(path: 'src/a.dart', kind: FileChangeKind.modified),
        FileChange(path: 'src/b.dart', kind: FileChangeKind.modified),
        FileChange(path: 'src/c.dart', kind: FileChangeKind.modified),
      ];
      // Viewed needs each file's summary fingerprint.
      details.fileDiffs[_mutable] = <FileDiff>[
        for (final String name in <String>['a', 'b', 'c']) fileDiff('src/$name.dart', added: 1, fingerprint: 'f$name'),
      ];
      await pump(tester);
      await settle(tester);
      final Finder folder = find.byKey(const ValueKey<String>('inspector-folder src'));
      InspectorFolderRow row() => tester.widget<InspectorFolderRow>(folder);
      String glyph() => tester
          .widget<ZanshinIcon>(
            find.descendant(of: folder, matching: find.byKey(const ValueKey<String>('inspector-folder-glyph'))),
          )
          .name;
      // Story 10.42: open / closed in the glyph only — no chevron, no count, no ±.
      final String glyphAtStart = glyph();
      expect(glyphAtStart, ZI.folderOpen);
      for (final gone in <String>[ZI.chevronDown, ZI.chevronRight]) {
        expect(
          find.descendant(of: folder, matching: find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == gone)),
          findsNothing,
        );
      }
      expect(
        find.descendant(of: folder, matching: find.text('3')),
        findsNothing,
        reason: 'no count pill',
      );
      expect(
        find.descendant(of: folder, matching: find.text('+3')),
        findsNothing,
        reason: 'no summed ±',
      );
      final InspectorFolderRow rowAtStart = row();
      expect(rowAtStart.folder.files, hasLength(3));
      // Mixed with one of three picked; a click picks all, the next none.
      inspector.togglePick('src/b.dart');
      await tester.pump();
      final InspectorFolderRow rowMixed = row();
      expect(rowMixed.picked, isNull);
      final Finder folderBox = find.descendant(of: folder, matching: find.byType(ZsCheckbox));
      await tester.tap(folderBox);
      await tester.pump();
      expect(
        <bool?>[
          for (final p in <String>['src/a.dart', 'src/b.dart', 'src/c.dart']) inspector.fileState(p),
        ],
        <bool?>[
          true,
          true,
          true,
        ],
      );
      await tester.tap(folderBox);
      await tester.pump();
      final InspectorFolderRow rowNone = row();
      expect(rowNone.picked, isFalse);

      await tester.tap(_fileRow('src/b.dart'));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      final InspectorFolderRow rowCurrent = row();
      expect(rowCurrent.current, isTrue, reason: '← on a file: its folder is current');
      expect(inspector.focusedPath, 'src/b.dart', reason: 'a folder only becomes current');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      expect(inspector.collapsed, <String>{'src'});
      expect(_fileRow('src/a.dart'), findsNothing);
      final String glyphCollapsed = glyph();
      expect(glyphCollapsed, ZI.folder, reason: 'collapsed: the closed folder');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(inspector.collapsed, isEmpty);
      final String glyphExpanded = glyph();
      expect(glyphExpanded, ZI.folderOpen);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(inspector.focusedPath, 'src/a.dart', reason: '→ on an open folder: its first child');
      // Space on the folder picks all of it; V marks all Viewed; ↩ toggles it.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(inspector.picksState(<String>['src/a.dart', 'src/b.dart', 'src/c.dart']), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pump();
      expect(inspector.viewedCount, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(inspector.collapsed, <String>{'src'});
      await unmount(tester);
    });

    testWidgets('⌘C and the row menu copy paths; Open in IntelliJ IDEA and Reveal run on the absolute path', (
      tester,
    ) async {
      recordClipboard(tester);
      unawaited(settings.update((s) => s.copyWith.general(editor: 'idea')));
      await pump(tester, files: files());
      await settle(tester);
      final Finder aRow = _fileRow('src/a.dart');
      await tester.tap(aRow);
      await settle(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(copied, <String>['$root/src/a.dart']);

      await rightClick(tester, aRow);
      expect(item(tester, 'files-open').label, 'Open in IntelliJ IDEA');
      expect(item(tester, 'files-open').cmd, 'idea');
      expect(item(tester, 'files-copy-path').shortcut, '⌘C');
      expect(
        find.text('Opens the file on disk — @’s version; a later change may have moved its lines.'),
        findsOneWidget,
      );
      await choose(tester, 'Copy relative path');
      expect(copied.last, 'src/a.dart');
      await rightClick(tester, aRow);
      await choose(tester, 'Copy path');
      expect(copied.last, '$root/src/a.dart');
      await rightClick(tester, aRow);
      await choose(tester, 'Open in IntelliJ IDEA');
      expect(started.last, <String>['$bin/idea', '$root/src/a.dart']);
      await rightClick(tester, aRow);
      await choose(tester, 'Reveal in Finder');
      expect(started.last, <String>['/usr/bin/open', '-R', '$root/src/a.dart']);

      // The renamed file is not on disk: Open and Reveal are disabled with the reason.
      await rightClick(tester, _fileRow('src/new.dart'));
      expect(item(tester, 'files-open').enabled, isFalse);
      expect(item(tester, 'files-reveal').tooltip, 'src/new.dart is not in the working copy.');
      expect(inspector.focusedPath, 'src/new.dart', reason: 'a right-click makes the row current');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await unmount(tester);
    });

    testWidgets('without an editor the first row reads Choose editor…, disabled outside a window; @ has no note', (
      tester,
    ) async {
      details.files[_at] = const <FileChange>[FileChange(path: 'src/a.dart', kind: FileChangeKind.modified)];
      await pump(tester, select: _at, files: files());
      await settle(tester);
      await rightClick(tester, _fileRow('src/a.dart'));
      final ZsMenuItem open = item(tester, 'files-open');
      expect((open.label, open.cmd, open.enabled), ('Choose editor…', 'Settings › General › Editor', false));
      expect(find.textContaining('@’s version'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await unmount(tester);
    });

    /// The open menu of the list.
    final Finder menu = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.identifier == 'inspector-files-menu',
    );

    /// What the open menu shows, top to bottom.
    List<String?> menuTexts(WidgetTester tester) => <String?>[
      for (final Text text in tester.widgetList<Text>(find.descendant(of: menu, matching: find.byType(Text))))
        text.data,
    ];

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {LogicalKeyboardKey? holding}) async {
      if (holding != null) {
        await tester.sendKeyDownEvent(holding);
      }
      await tester.sendKeyEvent(key);
      if (holding != null) {
        await tester.sendKeyUpEvent(holding);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    /// Closes the menu with Esc; the list has the keyboard again.
    Future<void> escape(WidgetTester tester) async {
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 500));
      expect(menu, findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'inspector files');
    }

    /// The list of `src/a.dart` to `src/l.dart`, more than it can show at once.
    void manyFiles() => details.files[_mutable] = <FileChange>[
      for (final String name in 'abcdefghijkl'.split(''))
        FileChange(path: 'src/$name.dart', kind: FileChangeKind.modified),
    ];

    testWidgets("the context-menu key and ⇧F10 open the current row's menu below it, with a right-click's rows", (
      tester,
    ) async {
      await pump(tester, files: files());
      await settle(tester);
      final Finder row = _fileRow('src/new.dart');
      await rightClick(tester, row);
      final List<String?> rows = menuTexts(tester);
      expect(rows, contains('Copy relative path'));
      await escape(tester);

      for (final (LogicalKeyboardKey key, LogicalKeyboardKey? holding) in <(LogicalKeyboardKey, LogicalKeyboardKey?)>[
        (LogicalKeyboardKey.contextMenu, null),
        (LogicalKeyboardKey.f10, LogicalKeyboardKey.shiftLeft),
      ]) {
        await press(tester, key, holding: holding);
        expect(menu, findsOneWidget, reason: '$key');
        expect(menuTexts(tester), rows);
        expect(tester.getTopLeft(menu), tester.getRect(row).bottomLeft);
        // Pressed again it changes nothing: the keyboard is in the menu.
        await press(tester, key, holding: holding);
        expect(menu, findsOneWidget);
        await escape(tester);
      }
      expect(inspector.focusedPath, 'src/new.dart');

      // A held key opens the menu once: Esc must not bring it back.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.contextMenu);
      await tester.pump(const Duration(milliseconds: 500));
      expect(menu, findsOneWidget);
      await escape(tester);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.contextMenu);
      await tester.pump(const Duration(milliseconds: 500));
      expect(menu, findsNothing);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.contextMenu);

      for (final (LogicalKeyboardKey key, List<LogicalKeyboardKey> holding)
          in <(LogicalKeyboardKey, List<LogicalKeyboardKey>)>[
            (LogicalKeyboardKey.f10, <LogicalKeyboardKey>[]),
            for (final other in <LogicalKeyboardKey>[
              LogicalKeyboardKey.metaLeft,
              LogicalKeyboardKey.altLeft,
              LogicalKeyboardKey.controlLeft,
            ])
              (LogicalKeyboardKey.f10, <LogicalKeyboardKey>[LogicalKeyboardKey.shiftLeft, other]),
          ]) {
        for (final held in holding) {
          await tester.sendKeyDownEvent(held);
        }
        await press(tester, key);
        for (final held in holding) {
          await tester.sendKeyUpEvent(held);
        }
        expect(menu, findsNothing, reason: '$holding');
      }
      await unmount(tester);
    });

    testWidgets('⌃↩ on the current row is left unhandled, for AppKit to turn into its context-menu key', (
      tester,
    ) async {
      await pump(tester, files: files());
      await settle(tester);
      await tester.tap(_fileRow('src/new.dart'));
      await settle(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'inspector files');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(handled, isFalse);
      expect(menu, findsNothing);
      expect(inspector.focusedPath, 'src/new.dart');
      await unmount(tester);
    });

    for (final (DiffFileListSetting layout, List<LogicalKeyboardKey> way, String current)
        in const <(DiffFileListSetting, List<LogicalKeyboardKey>, String)>[
          (DiffFileListSetting.flat, <LogicalKeyboardKey>[], "a file's row"),
          (DiffFileListSetting.tree, <LogicalKeyboardKey>[], "a file's row"),
          (DiffFileListSetting.tree, <LogicalKeyboardKey>[LogicalKeyboardKey.arrowLeft], "a folder's row"),
        ]) {
      testWidgets(
        'the ${layout.name} file list is one Tab stop: from $current Tab leaves it and one ⇧Tab is back on it',
        (
          tester,
        ) async {
          unawaited(settings.update((s) => s.copyWith.general(diffFileList: layout)));
          await pump(tester, files: files());
          await settle(tester);
          await tester.tap(_fileRow('src/a.dart'));
          await settle(tester);
          for (final key in way) {
            await press(tester, key);
          }
          final FocusNode list = FocusManager.instance.primaryFocus!;
          expect(list.debugLabel, 'inspector files');
          expect(list.descendants, isNotEmpty, reason: 'the checkboxes');
          expect(
            list.descendants.where((node) => node.canRequestFocus),
            isEmpty,
            reason: 'no checkbox takes the focus',
          );
          await tabWalk(tester, 1);
          final FocusNode next = FocusManager.instance.primaryFocus!;
          expect(<FocusNode>[next, ...next.ancestors], isNot(contains(list)), reason: 'Tab leaves the list');
          expect(next.skipTraversal, isFalse, reason: 'it is on the next control');
          await tabWalk(tester, 1, back: true);
          expect(list.hasPrimaryFocus, isTrue, reason: '⇧Tab is back on the list');
          await unmount(tester);
        },
      );
    }

    testWidgets("the context-menu key on a folder opens the folder's menu, and the folder stays current", (
      tester,
    ) async {
      unawaited(settings.update((s) => s.copyWith.general(diffFileList: DiffFileListSetting.tree)));
      await pump(tester, files: files());
      await settle(tester);
      final Finder folder = find.byKey(const ValueKey<String>('inspector-folder src'));
      await tester.tap(_fileRow('src/a.dart'));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      await press(tester, LogicalKeyboardKey.contextMenu);
      expect(tester.getTopLeft(menu), tester.getRect(folder).bottomLeft);
      expect(menuTexts(tester).first, 'Reveal in Finder', reason: 'a folder has no Open');
      await escape(tester);
      expect(tester.widget<InspectorFolderRow>(folder).current, isTrue);
      await unmount(tester);
    });

    testWidgets("VoiceOver's Show menu opens the menu of its own row below it, also while another row is current", (
      tester,
    ) async {
      unawaited(settings.update((s) => s.copyWith.general(diffFileList: DiffFileListSetting.tree)));
      await pump(tester, files: files());
      await settle(tester);
      await tester.tap(_fileRow('src/a.dart'));
      await settle(tester);
      for (final (Finder row, String label, String first) in <(Finder, String, String)>[
        (_fileRow('src/new.dart'), 'src/new.dart', 'Choose editor…'),
        (find.byKey(const ValueKey<String>('inspector-folder src')), 'src', 'Reveal in Finder'),
        (_fileRow('src/a.dart'), 'src/a.dart', 'Choose editor…'),
      ]) {
        expect(tester.getSemantics(row).label, contains(label), reason: 'the node VoiceOver reads');
        _showMenuByVoiceOver(tester, row);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getTopLeft(menu), tester.getRect(row).bottomLeft, reason: label);
        expect(menuTexts(tester).first, first, reason: label);
        await escape(tester);
      }
      expect(inspector.focusedPath, 'src/a.dart');
      await unmount(tester);
    });

    testWidgets('without the files service VoiceOver offers no menu on a file row', (tester) async {
      await pump(tester);
      await settle(tester);
      expect(_showMenuAction(tester.getSemantics(_fileRow('src/new.dart'))), isNull);
      await unmount(tester);
    });

    testWidgets('the context-menu key brings a row that was scrolled away back and opens its menu there', (
      tester,
    ) async {
      manyFiles();
      await pump(tester, files: files());
      await settle(tester);
      final Rect list = tester.getRect(
        find.byWidgetPredicate((widget) => widget is ZsScrollArea && widget.identifier == 'inspector-files-list'),
      );
      final ScrollController scroll = tester
          .widget<SingleChildScrollView>(
            find.ancestor(
              of: find.byKey(const ValueKey<String>('inspector-files')),
              matching: find.byType(SingleChildScrollView),
            ),
          )
          .controller!;
      for (final (String path, ValueGetter<double> away) in <(String, ValueGetter<double>)>[
        ('src/a.dart', () => scroll.position.maxScrollExtent),
        ('src/l.dart', () => 0),
      ]) {
        final Finder row = _fileRow(path);
        await tester.ensureVisible(row);
        await tester.pump();
        await tester.tap(row);
        await settle(tester);
        scroll.jumpTo(away());
        await tester.pump();
        expect(list.overlaps(tester.getRect(row)), isFalse, reason: '$path is away');
        await press(tester, LogicalKeyboardKey.contextMenu);
        final Rect shown = tester.getRect(row);
        expect((shown.top >= list.top, shown.bottom <= list.bottom), (true, true), reason: '$path is back');
        expect(tester.getTopLeft(menu), shown.bottomLeft);
        await escape(tester);
      }
      await unmount(tester);
    });

    testWidgets('a diff line opens at its new line; a removed line copies the next new line', (tester) async {
      recordClipboard(tester);
      unawaited(settings.update((s) => s.copyWith.general(editor: 'idea')));
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff(
          'src/a.dart',
          removed: 1,
          fingerprint: 'fa',
          hunks: <Hunk>[
            hunk(
              before: (start: 10, end: 14),
              after: (start: 10, end: 13),
              lines: const <HunkLine>[
                HunkLine(kind: HunkLineKind.context, text: 'eleven\n', left: 11, right: 11),
                HunkLine(kind: HunkLineKind.context, text: 'twelve\n', left: 12, right: 12),
                HunkLine(kind: HunkLineKind.removed, text: 'gone\n', left: 13),
                HunkLine(kind: HunkLineKind.context, text: 'next\n', left: 14, right: 13),
              ],
            ),
          ],
        ),
      ];
      // The file on disk holds line 12 (Story 10.40: a line past its end opens at the start).
      File('$root/src/a.dart').writeAsStringSync(List<String>.generate(50, (i) => 'line ${i + 1}\n').join());
      await pump(tester, files: files());
      await settle(tester);
      await rightClick(tester, find.textContaining('twelve', findRichText: true));
      expect(find.textContaining('is not in the file on disk'), findsNothing);
      await choose(tester, 'Open in IntelliJ IDEA at line 12');
      expect(started.last, <String>['$bin/idea', '--line', '12', '$root/src/a.dart']);
      await rightClick(tester, find.textContaining('gone', findRichText: true));
      expect(find.textContaining('@’s version'), findsOneWidget, reason: 'not @');
      await choose(tester, 'Copy path:line');
      expect(copied.last, '$root/src/a.dart:13');
      expect(diffNewLineAt(details.fileDiffs[_mutable]!.single.hunks.single, 2), 13);
      await unmount(tester);
    });

    /// One hunk of `src/a.dart` at [line], its line reading `forty`.
    List<FileDiff> lineAt(int line) => <FileDiff>[
      fileDiff(
        'src/a.dart',
        added: 1,
        fingerprint: 'fa',
        hunks: <Hunk>[
          hunk(
            before: (start: line - 1, end: line - 1),
            after: (start: line - 1, end: line),
            lines: <HunkLine>[HunkLine(kind: HunkLineKind.added, text: 'forty\n', right: line)],
          ),
        ],
      ),
    ];

    testWidgets('Story 10.40: a line the file on disk lacks opens the file at its start, a note says so', (
      tester,
    ) async {
      unawaited(settings.update((s) => s.copyWith.general(editor: 'idea')));
      File('$root/src/a.dart').writeAsStringSync(List<String>.generate(10, (i) => 'line ${i + 1}\n').join());
      details.fileDiffs[_mutable] = lineAt(40);
      await pump(tester, files: files());
      await settle(tester);
      await rightClick(tester, find.textContaining('forty', findRichText: true));
      expect(item(tester, 'files-open').label, 'Open in IntelliJ IDEA');
      expect(item(tester, 'files-open').cmd, 'idea');
      expect(find.text('Line 40 is not in the file on disk — opens at its start'), findsOneWidget);
      await choose(tester, 'Open in IntelliJ IDEA');
      expect(started.last, <String>['$bin/idea', '$root/src/a.dart']);
      await unmount(tester);
    });

    testWidgets('Story 10.40: the line right after the end (a removed last line) opens at the last line, no note', (
      tester,
    ) async {
      unawaited(settings.update((s) => s.copyWith.general(editor: 'idea')));
      File('$root/src/a.dart').writeAsStringSync(List<String>.generate(10, (i) => 'line ${i + 1}\n').join());
      details.fileDiffs[_mutable] = lineAt(11);
      await pump(tester, files: files());
      await settle(tester);
      await rightClick(tester, find.textContaining('forty', findRichText: true));
      expect(find.textContaining('is not in the file on disk'), findsNothing);
      await choose(tester, 'Open in IntelliJ IDEA at line 10');
      expect(started.last, <String>['$bin/idea', '--line', '10', '$root/src/a.dart']);
      await unmount(tester);
    });

    testWidgets('Story 10.40: a click beside an open menu closes it: on another file row (the current row stays), on '
        'another diff line', (tester) async {
      unawaited(settings.update((s) => s.copyWith.general(editor: 'idea')));
      final ProjectFiles filesOnRows = files();
      await pump(tester, files: filesOnRows);
      await settle(tester);
      final Finder copyRelative = find.text('Copy relative path');
      // The menu opens down from the lower row, so the row above stays clear of it.
      await rightClick(tester, _fileRow('src/new.dart'));
      expect(copyRelative, findsOneWidget);
      await tester.tap(_fileRow('src/a.dart'));
      await settle(tester);
      expect(copyRelative, findsNothing, reason: 'the menu closed');
      expect(inspector.focusedPath, 'src/new.dart', reason: 'the closing click picks no row');
      await unmount(tester);

      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff(
          'src/a.dart',
          added: 2,
          fingerprint: 'fa',
          hunks: <Hunk>[
            hunk(
              before: (start: 0, end: 0),
              after: (start: 0, end: 2),
              lines: const <HunkLine>[
                HunkLine(kind: HunkLineKind.added, text: 'first\n', right: 1),
                HunkLine(kind: HunkLineKind.added, text: 'second\n', right: 2),
              ],
            ),
          ],
        ),
      ];
      final ProjectFiles filesOnLines = files();
      await pump(tester, files: filesOnLines);
      await settle(tester);
      final Finder copyLine = find.text('Copy path:line');
      await rightClick(tester, find.textContaining('second', findRichText: true));
      expect(copyLine, findsOneWidget);
      await tester.tap(find.textContaining('first', findRichText: true));
      await settle(tester);
      expect(copyLine, findsNothing);
      await unmount(tester);
    });

    testWidgets('Story 10.40: a right-click no line answers (a gap row) throws nothing and opens nothing', (
      tester,
    ) async {
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff('src/a.dart', added: 1, fingerprint: 'fa', leftLineCount: 40, hunks: lineAt(3).single.hunks),
      ];
      await pump(tester, files: files());
      await settle(tester);
      await rightClick(tester, find.byKey(const ValueKey<String>('inspector-unchanged-text')).first);
      expect(tester.takeException(), isNull);
      expect(find.text('Copy path:line'), findsNothing);
      await unmount(tester);
    });

    testWidgets('side by side: a removed left cell copies the next new line, a right cell its own', (tester) async {
      recordClipboard(tester);
      unawaited(settings.update((s) => s.copyWith.general(diffLayout: DiffLayoutSetting.sideBySide)));
      details.fileDiffs[_mutable] = <FileDiff>[
        fileDiff(
          'src/a.dart',
          removed: 1,
          fingerprint: 'fa',
          hunks: <Hunk>[
            hunk(
              before: (start: 10, end: 14),
              after: (start: 10, end: 13),
              // Side by side rebuilds each cell from the line's runs.
              lines: const <HunkLine>[
                HunkLine(
                  kind: HunkLineKind.context,
                  text: 'eleven\n',
                  segments: <Segment>[Segment(kind: SegmentKind.equal, text: 'eleven\n')],
                  left: 11,
                  right: 11,
                ),
                HunkLine(
                  kind: HunkLineKind.context,
                  text: 'twelve\n',
                  segments: <Segment>[Segment(kind: SegmentKind.equal, text: 'twelve\n')],
                  left: 12,
                  right: 12,
                ),
                HunkLine(
                  kind: HunkLineKind.removed,
                  text: 'gone\n',
                  segments: <Segment>[Segment(kind: SegmentKind.removed, text: 'gone\n')],
                  left: 13,
                ),
                HunkLine(
                  kind: HunkLineKind.context,
                  text: 'next\n',
                  segments: <Segment>[Segment(kind: SegmentKind.equal, text: 'next\n')],
                  left: 14,
                  right: 13,
                ),
              ],
            ),
          ],
        ),
      ];
      await pump(tester, files: files());
      await settle(tester);
      expect(find.byKey(const ValueKey<String>('inspector-diff-split')), findsOneWidget);
      await rightClick(tester, find.textContaining('gone', findRichText: true));
      await choose(tester, 'Copy path:line');
      expect(copied.last, '$root/src/a.dart:13', reason: 'where the removed line stood');
      // A context line shows in both cells; the right one is the second.
      await rightClick(tester, find.textContaining('twelve', findRichText: true).last);
      await choose(tester, 'Copy path:line');
      expect(copied.last, '$root/src/a.dart:12');
      await unmount(tester);
    });

    testWidgets('a folder menu has no Open row and no note; Reveal and ⌘C take the folder', (tester) async {
      recordClipboard(tester);
      unawaited(settings.update((s) => s.copyWith.general(diffFileList: DiffFileListSetting.tree, editor: 'idea')));
      details.files[_mutable] = const <FileChange>[FileChange(path: 'src/a.dart', kind: FileChangeKind.modified)];
      await pump(tester, files: files());
      await settle(tester);
      final Finder folder = find.byKey(const ValueKey<String>('inspector-folder src'));
      await rightClick(tester, folder);
      expect(find.text('Open in IntelliJ IDEA'), findsNothing);
      expect(find.textContaining('@’s version'), findsNothing, reason: 'the note is a file\'s');
      await choose(tester, 'Reveal in Finder');
      expect(started.last, <String>['/usr/bin/open', '-R', '$root/src']);
      expect(tester.widget<InspectorFolderRow>(folder).current, isTrue, reason: 'the right-click made it current');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(copied.last, '$root/src');
      await unmount(tester);
    });

    testWidgets('Choose editor… opens Settings on the General tab', (tester) async {
      final windows = FakeWindowActions();
      await pump(tester, files: files(), windowActions: windows);
      await settle(tester);
      await rightClick(tester, _fileRow('src/a.dart'));
      expect(item(tester, 'files-open').enabled, isTrue);
      await choose(tester, 'Choose editor…');
      expect(windows.settings, <SettingsTarget?>[SettingsTarget.general]);
      await unmount(tester);
    });

    testWidgets('a click on the diff header copies the absolute path and shows Copied', (tester) async {
      recordClipboard(tester);
      await pump(tester, files: files());
      await settle(tester);
      final Finder path = _id('inspector-diff-path');
      expect(
        tester.widget<ZsTooltip>(find.ancestor(of: path, matching: find.byType(ZsTooltip)).first).message,
        'Click to copy $root/src/a.dart',
      );
      await tester.tap(path);
      await tester.pump();
      expect(copied, <String>['$root/src/a.dart']);
      final Finder copiedMark = find.byKey(const ValueKey<String>('inspector-diff-path-copied'));
      expect(copiedMark, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1400));
      expect(copiedMark, findsNothing);
      await unmount(tester);
    });

    testWidgets('without files the header path is plain text and rows have no menu', (tester) async {
      await pump(tester);
      await settle(tester);
      expect(_id('inspector-diff-path'), findsNothing);
      await rightClick(tester, _fileRow('src/a.dart'));
      expect(find.text('Copy path'), findsNothing);
      await unmount(tester);
    });

    testWidgets('a chip copies a name that needs no quotes as it is', (tester) async {
      recordClipboard(tester);
      await pump(tester);
      await settle(tester);
      await rightClick(tester, find.text('main@origin'));
      await choose(tester, 'Copy name');
      expect(copied, <String>['main@origin']);
      await unmount(tester);
    });

    testWidgets('a chip shows a name that jj quotes without quotes', (tester) async {
      _atRefs = const <GraphRef>[GraphRef('fix/#123', remote: 'origin'), GraphRef('foo--bar', remote: 'origin')];
      await pump(tester, select: _at);
      await settle(tester);
      expect(find.text('fix/#123@origin'), findsOneWidget);
      expect(find.text('foo--bar@origin'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a chip copies its name as one shell word that jj reads', (tester) async {
      _atRefs = const <GraphRef>[
        GraphRef('fix/#123'),
        GraphRef('fix/#123', remote: 'origin'),
        GraphRef('foo--bar', remote: 'origin'),
        GraphRef('ümlaut'),
      ];
      recordClipboard(tester);
      await pump(tester, select: _at);
      await settle(tester);
      for (final (String shown, String text) in const <(String, String)>[
        ('ümlaut', "'ümlaut'"),
        ('fix/#123', ''''"fix/#123"\''''),
        ('fix/#123@origin', ''''"fix/#123"@origin\''''),
        ('foo--bar@origin', 'foo--bar@origin'),
      ]) {
        await rightClick(tester, find.text(shown));
        await choose(tester, 'Copy name');
        expect(copied.last, text);
      }
      await unmount(tester);
    });

    testWidgets("VoiceOver names a remote bookmark's chip menu with its remote", (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pump(tester);
      await settle(tester);
      final Finder chip = find.text('main@origin');
      await rightClick(tester, chip);
      final Finder panel = find.ancestor(of: find.text('Copy name'), matching: find.bySemanticsLabel('main@origin'));
      expect(panel, findsOneWidget);
      await choose(tester, 'Copy name');
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('Story 10.45: the tag chips follow the bookmark chips: the tag glyph, no state word, no drag', (
      tester,
    ) async {
      recordClipboard(tester);
      await pump(tester);
      await settle(tester);
      final Finder tag = find.text('v1.0@origin');
      expect(find.text('v1.0'), findsOneWidget);
      expect(tag, findsOneWidget);
      expect(tester.getTopLeft(find.text('v1.0')).dx, greaterThan(tester.getTopLeft(find.text('main@origin')).dx));
      final Finder chip = find.ancestor(of: tag, matching: find.byType(Row)).first;
      final glyphs = <String?>[
        for (final ZanshinIcon icon in tester.widgetList<ZanshinIcon>(
          find.descendant(of: chip, matching: find.byType(ZanshinIcon)),
        ))
          icon.name,
      ];
      expect(glyphs, <String>[ZI.tag]);
      expect(
        find.descendant(of: chip, matching: find.byType(Text)),
        findsOneWidget,
        reason: 'no state word',
      );
      expect(find.ancestor(of: tag, matching: find.byType(GraphDragSource)), findsNothing);
      await rightClick(tester, tag);
      await choose(tester, 'Copy name');
      expect(copied, <String>['v1.0@origin']);
      await unmount(tester);
    });

    testWidgets('a bookmark chip and a tag chip are Tab stops whose menu opens from the context-menu key, ⇧F10 and '
        'VoiceOver', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      recordClipboard(tester);
      await pump(tester);
      await settle(tester);
      for (final name in <String>['main@origin', 'v1.0@origin']) {
        await _tabTo(tester, find.text(name));
        await _menuFromKeyboardAndVoiceOver(tester, find.text(name), 'Copy name');
      }
      await rightClick(tester, find.text('main@origin'));
      await choose(tester, 'Copy name');
      expect(copied, <String>['main@origin'], reason: 'the right-click still opens it');
      semantics.dispose();
      await unmount(tester);
    });
  });

  group('file masks', () {
    // The study's 24 files (design extras-study.jsx `MASK_FILES`).
    const study = <String>[
      '.claude/skills/create-package/SKILL.md',
      'app/lib/dependency_registration.dart',
      'app/lib/routing/app_router.dart',
      'app/lib/routing/app_routes.dart',
      'app/lib/routing/app_routes.g.dart',
      'app/lib/screens/buildings/automation_overview_screen.dart',
      'app/pubspec.lock',
      'app/pubspec.yaml',
      'docs/packages.dot',
      'docs/packages.png',
      'packages/design/lib/src/widgets/text_field.dart',
      'packages/localization/l10n/app_de.arb',
      'packages/localization/l10n/app_en.arb',
      'packages/localization/lib/src/l10n/core_localizations.dart',
      'packages/localization/lib/src/l10n/core_localizations_de.dart',
      'packages/localization/lib/src/l10n/core_localizations_en.dart',
      'packages/logic_designer/lib/src/domain/models/automation.dart',
      'packages/logic_designer/lib/src/domain/models/automation.freezed.dart',
      'packages/logic_designer/lib/src/domain/models/automation.g.dart',
      'packages/logic_designer/lib/src/presentation/providers/automations_provider.dart',
      'packages/logic_designer/lib/src/presentation/providers/automations_provider.g.dart',
      'packages/logic_designer/lib/src/presentation/widgets/automation_card.dart',
      'packages/logic_designer/pubspec.yaml',
      'pubspec.lock',
    ];
    const generated = <String>[
      'app/lib/routing/app_routes.g.dart',
      'packages/logic_designer/lib/src/domain/models/automation.freezed.dart',
      'packages/logic_designer/lib/src/domain/models/automation.g.dart',
      'packages/logic_designer/lib/src/presentation/providers/automations_provider.g.dart',
    ];
    final rest = <String>[
      for (final String path in study)
        if (!generated.contains(path)) path,
    ];

    void filesOf(String key, List<String> paths) => details.files[key] = <FileChange>[
      for (final String path in paths) FileChange(path: path, kind: FileChangeKind.modified),
    ];

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    String hint(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey<String>('inspector-masked-text'))).data!;

    testWidgets(
      'the generated files of @ are not listed; the hint reads none picked, the funnel 1; Commit all takes no paths',
      (tester) async {
        filesOf(_at, study);
        await pump(tester, select: _at);
        await settle(tester);
        expect(_id('inspector-masked-hint'), findsNothing, reason: 'the seeds start unticked');
        final Finder funnel = _id('inspector-file-masks');
        expect(find.descendant(of: funnel, matching: find.byType(Text)), findsNothing);
        settings.addFileMask('*.g.dart, *.freezed.dart');
        await settle(tester);
        final GeneralSettings general = settings.value.general;
        expect(general.fileMasks.first, const FileMask(mask: '*.g.dart, *.freezed.dart', active: true));
        expect(general.fileMasks, hasLength(2), reason: 'the seed moved to the top, no double');
        for (final path in generated) {
          expect(_fileRow(path), findsNothing, reason: path);
        }
        for (final path in rest) {
          expect(_fileRow(path), findsOneWidget, reason: path);
        }
        expect(
          tester.widget<Text>(find.byKey(const ValueKey<String>('inspector-files-meta'))).data,
          '24',
          reason: 'the count stays the total',
        );
        expect(hint(tester), '4 files hidden · none picked');
        expect(find.descendant(of: funnel, matching: find.text('1')), findsOneWidget);
        expect(inspector.maskedPaths, generated);
        final commit = inspector.composerAction! as GraphCommit;
        expect(
          commit.paths,
          isEmpty,
          reason: 'nothing picked on @: bare jj commit takes every file, the hidden ones too',
        );
        await unmount(tester);
      },
    );

    testWidgets('the hint box unpicks only the hidden files: Split with the 20 shown paths, none picked', (
      tester,
    ) async {
      filesOf(_at, study);
      settings.addFileMask('*.g.dart, *.freezed.dart');
      await pump(tester, select: _at);
      await settle(tester);
      inspector.pickAll();
      await settle(tester);
      final Finder hintBox = _id('inspector-masked-check').first;
      await tester.tap(hintBox);
      await settle(tester);
      for (final path in generated) {
        expect(inspector.isPicked(path), isFalse, reason: path);
      }
      for (final path in rest) {
        expect(inspector.isPicked(path), isTrue, reason: path);
      }
      expect(inspector.composerVerb, ComposerVerb.split);
      expect((inspector.composerAction! as GraphSplit).paths, rest);
      for (final path in generated) {
        expect(inspector.composerCommand, isNot(contains(path)));
      }
      expect(hint(tester), '4 files hidden · none picked');
      await tester.tap(hintBox);
      await settle(tester);
      expect(hint(tester), '4 files hidden · all picked', reason: 'a second click picks them again');
      await unmount(tester);
    });

    testWidgets('a picked hidden file reaches jj commit; some picked reads in the hint', (tester) async {
      filesOf(_at, <String>['a.dart', 'b.g.dart', 'c.g.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester, select: _at);
      await settle(tester);
      inspector.togglePick('b.g.dart');
      await settle(tester);
      expect(hint(tester), '2 files hidden · some picked');
      expect((inspector.composerActionAs(ComposerVerb.commit)! as GraphCommit).paths, <String>['b.g.dart']);
      await unmount(tester);
    });

    testWidgets('Show lists the hidden rows dimmed with the eye-off glyph; Hide hides them again', (tester) async {
      filesOf(_mutable, <String>['a.dart', 'b.g.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester);
      await settle(tester);
      final Finder generatedRow = _fileRow('b.g.dart');
      final Finder show = _id('inspector-masked-show');
      expect(generatedRow, findsNothing);
      expect(hint(tester), '1 file hidden · none picked');
      await tester.tap(show);
      await settle(tester);
      expect(inspector.showMasked, isTrue);
      final InspectorFileRow row = tester.widget<InspectorFileRow>(generatedRow);
      expect(row.masked, isTrue);
      expect(tester.widget<InspectorFileRow>(_fileRow('a.dart')).masked, isFalse);
      expect(
        find.descendant(
          of: generatedRow,
          matching: find.byKey(const ValueKey<String>('inspector-file-masked')),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Opacity>(find.descendant(of: generatedRow, matching: find.byType(Opacity)).first).opacity,
        .55,
      );
      expect(
        tester.widget<ZsTooltip>(find.descendant(of: generatedRow, matching: find.byType(ZsTooltip)).first).message,
        'b.g.dart · hidden by a file mask',
      );
      expect(hint(tester), '1 file matches your masks · none picked');
      expect(find.text('Hide'), findsOneWidget);
      await tester.tap(show);
      await settle(tester);
      expect(generatedRow, findsNothing);
      await unmount(tester);
    });

    testWidgets('Show is per change: another change starts with it off', (tester) async {
      filesOf(_mutable, <String>['a.dart', 'b.g.dart']);
      filesOf(_at, <String>['c.g.dart', 'd.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester);
      await settle(tester);
      inspector.toggleShowMasked();
      await settle(tester);
      expect(inspector.showMasked, isTrue);
      graph.select(_at);
      await settle(tester);
      expect(inspector.showMasked, isFalse);
      expect(_fileRow('c.g.dart'), findsNothing);
      await unmount(tester);
    });

    testWidgets('the first shown file starts focused; a masked focus moves next, else back, else none (no diff)', (
      tester,
    ) async {
      filesOf(_mutable, <String>['a.g.dart', 'b.dart', 'c.lock', 'd.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester);
      await settle(tester);
      expect(inspector.focusedPath, 'b.dart', reason: 'the first shown file');
      settings.addFileMask('b.dart');
      await settle(tester);
      expect(inspector.focusedPath, 'c.lock', reason: 'the next shown file');
      inspector.focus('d.dart');
      await settle(tester);
      settings.addFileMask('d.dart');
      await settle(tester);
      expect(inspector.focusedPath, 'c.lock', reason: 'no next one: the previous');
      settings.addFileMask('*.lock');
      await settle(tester);
      expect(inspector.focusedPath, isNull, reason: 'every file hidden');
      expect(find.byType(InspectorDiffView), findsNothing);
      expect(find.byType(InspectorFileRow), findsNothing);
      expect(hint(tester), '4 files hidden · none picked');
      inspector.toggleShowMasked();
      await settle(tester);
      expect(inspector.focusedPath, 'a.g.dart', reason: 'files shown again: the first one');
      expect(tester.widget<InspectorDiffView>(find.byType(InspectorDiffView)).path, 'a.g.dart');
      inspector.toggleShowMasked();
      await settle(tester);
      expect(inspector.focusedPath, isNull);
      // The empty list still takes keys without failing.
      tester
          .widget<Focus>(find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'inspector files'))
          .focusNode!
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('a refresh of the same change keeps Show and the focus on a shown hidden file', (tester) async {
      filesOf(_mutable, <String>['a.dart', 'b.g.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester);
      await settle(tester);
      inspector
        ..toggleShowMasked()
        ..focus('b.g.dart');
      await settle(tester);
      details.files[_mutable] = <FileChange>[
        const FileChange(path: 'a.dart', kind: FileChangeKind.modified),
        const FileChange(path: 'b.g.dart', kind: FileChangeKind.modified),
        const FileChange(path: 'c.dart', kind: FileChangeKind.added),
      ];
      await reload(tester);
      await settle(tester);
      expect(_fileRow('c.dart'), findsOneWidget, reason: 'the change was read again');
      expect(inspector.showMasked, isTrue);
      expect(inspector.focusedPath, 'b.g.dart');
      await unmount(tester);
    });

    testWidgets('Hide moves the focus off the shown hidden file to the next shown one', (tester) async {
      filesOf(_mutable, <String>['a.dart', 'b.g.dart', 'c.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester);
      await settle(tester);
      final Finder show = _id('inspector-masked-show');
      await tester.tap(show);
      await settle(tester);
      await tester.tap(_fileRow('b.g.dart'));
      await settle(tester);
      expect(inspector.focusedPath, 'b.g.dart');
      await tester.tap(show);
      await settle(tester);
      expect(inspector.focusedPath, 'c.dart');
      expect(tester.widget<InspectorDiffView>(find.byType(InspectorDiffView)).path, 'c.dart');
      await unmount(tester);
    });

    testWidgets('↓ skips the hidden rows; the tree drops a folder of only hidden files', (tester) async {
      filesOf(_mutable, <String>['gen/x.g.dart', 'gen/y.g.dart', 'src/a.dart', 'src/b.g.dart', 'src/c.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester);
      await settle(tester);
      await tester.tap(_fileRow('src/a.dart'));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(inspector.focusedPath, 'src/c.dart');
      inspector.setFileList(DiffFileListSetting.tree);
      await settle(tester);
      expect(find.byKey(const ValueKey<String>('inspector-folder gen')), findsNothing);
      final InspectorFolderRow folder = tester.widget<InspectorFolderRow>(
        find.byKey(const ValueKey<String>('inspector-folder src')),
      );
      expect(
        <String>[for (final FileChange file in folder.folder.files) file.path],
        <String>['src/a.dart', 'src/c.dart'],
      );
      await unmount(tester);
    });

    testWidgets('an immutable change: the hint has no box and no pick part', (tester) async {
      filesOf(_left, <String>['a.dart', 'b.g.dart']);
      settings.addFileMask('*.g.dart');
      await pump(tester, select: _left);
      await settle(tester);
      expect(hint(tester), '1 file hidden');
      expect(_id('inspector-masked-check'), findsNothing);
      await unmount(tester);
    });

    testWidgets('the funnel and Masks… open one popover; a second inspector on the same store hides the same files', (
      tester,
    ) async {
      filesOf(_mutable, <String>['a.dart', 'b.g.dart']);
      await pump(tester);
      await settle(tester);
      final Finder funnel = _id('inspector-file-masks');
      final Finder popover = _id('file-masks-popover');
      final Finder one = find.text('1');
      await tester.tap(funnel);
      await settle(tester);
      expect(popover, findsOneWidget);
      await tester.enterText(
        find.descendant(of: _id('file-masks-field'), matching: find.byType(EditableText)),
        '*.g.dart',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(_fileRow('b.g.dart'), findsNothing);
      expect(find.descendant(of: funnel, matching: one), findsOneWidget);
      expect(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == 'file-mask-0'),
          matching: one,
        ),
        findsOneWidget,
        reason: '*.g.dart matches one of the change\'s files',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(popover, findsNothing);
      await tester.tap(_id('inspector-masked-masks'));
      await settle(tester);
      expect(popover, findsOneWidget, reason: 'Masks… opens the same popover');
      final second = InspectorViewModel(
        graph: graph,
        details: details,
        viewed: ProjectViewedStore(settings, '/r/a'),
        settings: settings,
      );
      await settle(tester);
      expect(second.maskedPaths, <String>['b.g.dart']);
      second.dispose();
      await unmount(tester);
    });
  });

  group('Story 10.55: picks across a whitespace-mode switch', () {
    // Exact: A changes line 1, B removes old 6–7, C adds new 8–10. At -w new 8–9 pair with old 6–7 (only their indent
    // changed), which ties B and C into one part: two part boxes at -w, three in the exact view.
    const sA = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
    const sB = HunkKey(oldStart: 5, oldCount: 2, newStart: 5, newCount: 0);
    const sC = HunkKey(oldStart: 7, oldCount: 0, newStart: 7, newCount: 3);
    const ignoring = 'Picks cleared — ignoring whitespace splits this change into different parts.';
    const showing = 'Picks cleared — showing all whitespace splits this change into different parts.';

    setUp(() {
      HunkLine line(HunkLineKind kind, String text, {int? left, int? right}) =>
          HunkLine(kind: kind, text: '$text\n', left: left, right: right);
      HunkLine indented(String text, int left, int right) => HunkLine(
        kind: HunkLineKind.context,
        text: '    $text\n',
        segments: <Segment>[
          const Segment(kind: SegmentKind.equal, text: '  '),
          const Segment(kind: SegmentKind.added, text: '  '),
          Segment(kind: SegmentKind.equal, text: '$text\n'),
        ],
        left: left,
        right: right,
      );
      details
        ..files[_mutable] = const <FileChange>[FileChange(path: 'p.txt', kind: FileChangeKind.modified)]
        ..fileDiffs[_mutable] = <FileDiff>[
          fileDiff(
            'p.txt',
            added: 4,
            removed: 3,
            fingerprint: 'fp',
            sections: const <HunkKey>[sA, sB, sC],
            hunks: <Hunk>[
              hunk(
                before: (start: 0, end: 20),
                after: (start: 0, end: 20),
                sections: const <HunkKey>[sA, sB, sC],
                lines: <HunkLine>[
                  line(HunkLineKind.changed, 'A', left: 1, right: 1),
                  line(HunkLineKind.removed, '  x', left: 6),
                  line(HunkLineKind.removed, '  y', left: 7),
                  line(HunkLineKind.added, '    x', right: 8),
                  line(HunkLineKind.added, '    y', right: 9),
                  line(HunkLineKind.added, 'z', right: 10),
                ],
              ),
            ],
          ),
        ]
        ..ignoredDiffs[_mutable] = <FileDiff>[
          FileDiff(
            path: 'p.txt',
            kind: FileChangeKind.modified,
            fromPath: null,
            binary: false,
            modeChange: false,
            sections: const <HunkKey>[],
            hunks: <Hunk>[
              hunk(
                before: (start: 0, end: 20),
                after: (start: 0, end: 20),
                lines: <HunkLine>[
                  line(HunkLineKind.changed, 'A', left: 1, right: 1),
                  line(HunkLineKind.context, 'b', left: 2, right: 2),
                  line(HunkLineKind.added, 'z', right: 10),
                ],
              ),
            ],
            removed: 1,
            added: 2,
            fingerprint: 'w',
            whitespaceLines: <HunkLine>[indented('x', 6, 8), indented('y', 7, 9)],
          ),
        ];
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    Finder partBox(int i) =>
        find.byWidgetPredicate((w) => w is ZsCheckbox && w.identifier == 'inspector-part-check').at(i);
    List<bool?> boxes(WidgetTester tester) => <bool?>[
      for (final Element box
          in find
              .byWidgetPredicate(
                (w) => w is ZsCheckbox && w.identifier == 'inspector-part-check',
              )
              .evaluate())
        (box.widget as ZsCheckbox).value,
    ];
    Future<void> tapPart(WidgetTester tester, int i) async {
      await tester.ensureVisible(partBox(i));
      await tester.pump();
      await tester.tap(partBox(i));
      await settle(tester);
    }

    // The diff options menu's row for [setting], as a click on it runs it.
    Future<void> fromMenu(WidgetTester tester, DiffWhitespaceSetting setting) async {
      tester
          .widget<ZsMenuButton>(
            find.byWidgetPredicate((w) => w is ZsMenuButton && w.identifier == 'inspector-diff-options'),
          )
          .entries
          .whereType<ZsMenuItem>()
          .singleWhere((item) => item.identifier == 'diff-options-whitespace-${setting.name}')
          .onSelected!();
      await settle(tester);
    }

    // The same row reached as a user does: a tap on the options button, then a tap on the row.
    Future<void> fromMenuTaps(WidgetTester tester, DiffWhitespaceSetting setting) async {
      final Finder button = _id('inspector-diff-options').first;
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await settle(tester);
      await tester.tap(find.bySemanticsIdentifier('diff-options-whitespace-${setting.name}'));
      await settle(tester);
      // The menu still shows after the row's tap here; Esc closes it, so the next tap reaches the diff.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.bySemanticsIdentifier('diff-options-whitespace-${setting.name}'), findsNothing, reason: 'closed');
    }

    // Settings › General › Diffs writes the store; the inspector hears it as any other writer.
    Future<void> fromSettings(WidgetTester tester, DiffWhitespaceSetting setting) async {
      unawaited(settings.update((s) => s.copyWith.general(diffWhitespace: setting)));
      await settle(tester);
    }

    Finder toastText(String text) => find.text(text, findRichText: true);

    testWidgets('a pick under -w is cleared by switching to show all from the options menu, a pick in the exact view '
        'by switching to -w; the boxes read unchecked', (tester) async {
      await tester.runAsync(
        () => settings.update((s) => s.copyWith.general(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
      );
      await pump(tester, width: 1000);
      await settle(tester);
      expect(boxes(tester), <bool?>[false, false], reason: 'A, and B+C tied');
      await tapPart(tester, 1);
      expect((inspector.partPicked('p.txt', sB), inspector.partPicked('p.txt', sC)), (true, true));
      expect(boxes(tester), <bool?>[false, true]);

      await fromMenuTaps(tester, DiffWhitespaceSetting.showAll);
      expect(inspector.whitespace, DiffWhitespaceSetting.showAll);
      expect(inspector.pickedCount, 0);
      expect(boxes(tester), <bool?>[false, false, false], reason: 'A, B, C: nothing picked');

      await tapPart(tester, 1);
      expect(inspector.partPicked('p.txt', sB), isTrue);
      await fromMenu(tester, DiffWhitespaceSetting.ignoreAll);
      expect(inspector.pickedCount, 0);
      expect(boxes(tester), <bool?>[false, false], reason: 'the tied box is not half picked');
      await unmount(tester);
    });

    testWidgets('a switch from Settings clears the picks too, -w to -b and -b to show all', (tester) async {
      await tester.runAsync(
        () => settings.update((s) => s.copyWith.general(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
      );
      await pump(tester, width: 1000);
      await settle(tester);
      await tapPart(tester, 0);
      expect(inspector.partPicked('p.txt', sA), isTrue);
      await fromSettings(tester, DiffWhitespaceSetting.ignoreChangesInAmount);
      expect(inspector.whitespace, DiffWhitespaceSetting.ignoreChangesInAmount);
      expect(inspector.pickedCount, 0);
      expect(boxes(tester), everyElement(isFalse));

      inspector.togglePick('p.txt');
      await settle(tester);
      expect(inspector.isPicked('p.txt'), isTrue, reason: 'a whole file pick');
      await fromSettings(tester, DiffWhitespaceSetting.showAll);
      expect(inspector.pickedCount, 0);
      expect(boxes(tester), <bool?>[false, false, false]);
      await unmount(tester);
    });

    testWidgets('the toast says what the switch did, only when something was picked; Undo brings back the mode and the '
        'picks; no new toast', (tester) async {
      final toasts = ShellToasts();
      addTearDown(toasts.dispose);
      await pump(tester, width: 1000, toasts: toasts);
      await settle(tester);
      // Nothing picked: no toast.
      await fromMenu(tester, DiffWhitespaceSetting.ignoreAll);
      expect(toasts.current, isNull);
      expect(toastText(ignoring), findsNothing);

      await tapPart(tester, 1);
      await fromMenu(tester, DiffWhitespaceSetting.showAll);
      expect(toastText(showing), findsOneWidget);
      expect(toasts.current?.tone, ZsToastTone.success);

      await tester.tap(find.bySemanticsIdentifier('inspector-picks-toast-undo'));
      await settle(tester);
      expect(inspector.whitespace, DiffWhitespaceSetting.ignoreAll);
      expect(settings.value.general.diffWhitespace, DiffWhitespaceSetting.ignoreAll);
      expect((inspector.partPicked('p.txt', sB), inspector.partPicked('p.txt', sC)), (true, true));
      expect(boxes(tester), <bool?>[false, true]);
      await tester.pump(const Duration(seconds: 1));
      expect(toasts.current, isNull, reason: 'the toast went and the switch back showed none');
      expect(toastText(showing), findsNothing);

      // The other direction names it.
      await fromMenu(tester, DiffWhitespaceSetting.showAll);
      await tapPart(tester, 0);
      await fromMenu(tester, DiffWhitespaceSetting.ignoreAll);
      expect(toastText(ignoring), findsOneWidget);
      // A switch with nothing picked takes the older toast away.
      await fromMenu(tester, DiffWhitespaceSetting.showAll);
      await tester.pump(const Duration(seconds: 1));
      expect(toasts.current, isNull);
      expect(toastText(ignoring), findsNothing);
      await unmount(tester);
    });

    testWidgets('Undo brings back a file picked whole; a picked file the change no longer lists stays unpicked', (
      tester,
    ) async {
      details
        ..files[_mutable] = <FileChange>[
          ...details.files[_mutable]!,
          const FileChange(path: 'q.txt', kind: FileChangeKind.modified),
        ]
        ..fileDiffs[_mutable] = <FileDiff>[...details.fileDiffs[_mutable]!, fileDiff('q.txt', fingerprint: 'fq')];
      final toasts = ShellToasts();
      addTearDown(toasts.dispose);
      await pump(tester, width: 1000, toasts: toasts);
      await settle(tester);
      inspector
        ..togglePick('p.txt')
        ..togglePick('q.txt');
      await settle(tester);
      expect((inspector.isPicked('p.txt'), inspector.isPicked('q.txt')), (true, true));
      await fromMenu(tester, DiffWhitespaceSetting.ignoreAll);
      expect(inspector.pickedCount, 0);

      // A new operation drops q.txt from the change before Undo.
      details
        ..files[_mutable] = details.files[_mutable]!.where((file) => file.path != 'q.txt').toList()
        ..fileDiffs[_mutable] = details.fileDiffs[_mutable]!.where((file) => file.path != 'q.txt').toList();
      await reload(tester);
      await settle(tester);
      expect(toastText(ignoring), findsOneWidget, reason: 'the same change: Undo still applies');

      await tester.tap(find.bySemanticsIdentifier('inspector-picks-toast-undo'));
      await settle(tester);
      expect(inspector.whitespace, DiffWhitespaceSetting.showAll);
      expect(inspector.isPicked('p.txt'), isTrue, reason: 'picked whole, back whole');
      expect(inspector.isPicked('q.txt'), isFalse, reason: 'no longer listed');
      expect(inspector.pickedCount, 1);
      await unmount(tester);
    });

    testWidgets('Undo puts back only the cleared picks: the picks made after the switch go', (tester) async {
      const qa = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
      const qb = HunkKey(oldStart: 4, oldCount: 1, newStart: 4, newCount: 1);
      details
        ..files[_mutable] = <FileChange>[
          ...details.files[_mutable]!,
          const FileChange(path: 'q.txt', kind: FileChangeKind.modified),
          const FileChange(path: 'r.txt', kind: FileChangeKind.modified),
        ]
        ..fileDiffs[_mutable] = <FileDiff>[
          ...details.fileDiffs[_mutable]!,
          fileDiff('q.txt', fingerprint: 'fq', sections: const <HunkKey>[qa, qb]),
          fileDiff('r.txt', fingerprint: 'fr'),
        ];
      final toasts = ShellToasts();
      addTearDown(toasts.dispose);
      await tester.runAsync(
        () => settings.update((s) => s.copyWith.general(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
      );
      await pump(tester, width: 1000, toasts: toasts);
      await settle(tester);
      await tapPart(tester, 1);
      await fromMenu(tester, DiffWhitespaceSetting.showAll);
      expect(inspector.pickedCount, 0);

      // Picked in the exact view: A of p.txt, a part of q.txt, r.txt whole.
      await tapPart(tester, 0);
      inspector
        ..togglePart('q.txt', qb)
        ..togglePick('r.txt');
      await settle(tester);
      expect(inspector.pickedCount, 3);

      await tester.tap(find.bySemanticsIdentifier('inspector-picks-toast-undo'));
      await settle(tester);
      expect(inspector.whitespace, DiffWhitespaceSetting.ignoreAll);
      expect(
        (
          inspector.partPicked('p.txt', sA),
          inspector.partPicked('p.txt', sB),
          inspector.partPicked('p.txt', sC),
        ),
        (false, true, true),
      );
      expect(inspector.fileState('q.txt'), isFalse, reason: 'its part was picked after the switch');
      expect(inspector.isPicked('r.txt'), isFalse, reason: 'picked after the switch');
      expect(inspector.pickedCount, 1);
      expect(boxes(tester), <bool?>[false, true], reason: 'the tied part is whole again, not half picked');
      await unmount(tester);
    });

    testWidgets('Undo leaves out a partly picked file the change no longer lists', (tester) async {
      const qa = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
      const qb = HunkKey(oldStart: 4, oldCount: 1, newStart: 4, newCount: 1);
      details
        ..files[_mutable] = <FileChange>[
          ...details.files[_mutable]!,
          const FileChange(path: 'q.txt', kind: FileChangeKind.modified),
        ]
        ..fileDiffs[_mutable] = <FileDiff>[
          ...details.fileDiffs[_mutable]!,
          fileDiff('q.txt', fingerprint: 'fq', sections: const <HunkKey>[qa, qb]),
        ];
      final toasts = ShellToasts();
      addTearDown(toasts.dispose);
      await pump(tester, width: 1000, toasts: toasts);
      await settle(tester);
      await tapPart(tester, 0);
      inspector.togglePart('q.txt', qa);
      await settle(tester);
      expect((inspector.partPicked('p.txt', sA), inspector.fileState('q.txt')), (true, null));
      await fromMenu(tester, DiffWhitespaceSetting.ignoreAll);
      expect(inspector.pickedCount, 0);

      // A new operation drops q.txt from the change before Undo.
      details
        ..files[_mutable] = details.files[_mutable]!.where((file) => file.path != 'q.txt').toList()
        ..fileDiffs[_mutable] = details.fileDiffs[_mutable]!.where((file) => file.path != 'q.txt').toList();
      await reload(tester);
      await settle(tester);

      await tester.tap(find.bySemanticsIdentifier('inspector-picks-toast-undo'));
      await settle(tester);
      expect(inspector.whitespace, DiffWhitespaceSetting.showAll);
      expect(inspector.partPicked('p.txt', sA), isTrue, reason: 'a part picked, back');
      expect(inspector.fileState('q.txt'), isFalse, reason: 'no longer listed');
      expect(inspector.pickedCount, 1);
      await unmount(tester);
    });

    testWidgets('a second switch that clears picks leaves one toast, the newer one; -b reads as ignoring', (
      tester,
    ) async {
      final toasts = ShellToasts();
      addTearDown(toasts.dispose);
      await pump(tester, width: 1000, toasts: toasts);
      await settle(tester);
      await tapPart(tester, 0);
      await fromMenu(tester, DiffWhitespaceSetting.ignoreChangesInAmount);
      expect(toastText(ignoring), findsOneWidget);
      final ShellToastEntry older = toasts.messages.single.entry;
      final BuildContext context = tester.element(find.byType(GraphInspector));
      List<String> labels(ShellToastEntry entry) => <String>[
        for (final ZsToastAction action in entry.build(context, () {}).actions) action.label,
      ];
      expect(labels(older), <String>['Undo']);
      // The list of messages follows the entry too, not only this view.
      var told = 0;
      void tell() => told++;
      older.listenable!.addListener(tell);
      addTearDown(() => older.listenable!.removeListener(tell));

      await tapPart(tester, 0);
      await fromMenu(tester, DiffWhitespaceSetting.showAll);
      await tester.pump(const Duration(seconds: 1));
      expect(toastText(showing), findsOneWidget);
      expect(toastText(ignoring), findsNothing, reason: 'the older toast went');
      expect(find.bySemanticsIdentifier('inspector-picks-toast'), findsOneWidget);
      expect(told, isPositive);
      expect(labels(older), isEmpty, reason: 'its Undo would undo the newer switch');
      expect(labels(toasts.messages.first.entry), <String>['Undo']);
      expect(toasts.messages.last.isNew, isTrue, reason: 'the app took it away: nobody closed it');
      await unmount(tester);
    });

    testWidgets('selecting another change takes the toast away; Undo then restores nothing', (tester) async {
      final toasts = ShellToasts();
      addTearDown(toasts.dispose);
      await pump(tester, width: 1000, toasts: toasts);
      await settle(tester);
      await tapPart(tester, 0);
      await fromMenu(tester, DiffWhitespaceSetting.ignoreAll);
      expect(toastText(ignoring), findsOneWidget);
      final BuildContext context = tester.element(find.byType(GraphInspector));
      List<String> kept() => <String>[
        for (final ZsToastAction action in toasts.messages.single.entry.build(context, () {}).actions) action.label,
      ];
      expect(kept(), <String>['Undo']);
      graph.select(_at);
      await settle(tester);
      expect(kept(), isEmpty, reason: 'the inspector no longer offers this undo');
      await tester.pump(const Duration(seconds: 1));
      expect(toasts.current, isNull);
      expect(inspector.picksCleared.value, isNull);
      inspector.undoClearedPicks();
      await settle(tester);
      expect(inspector.whitespace, DiffWhitespaceSetting.ignoreAll, reason: 'nothing to undo for this change');
      graph.select(_mutable);
      await settle(tester);
      expect(inspector.pickedCount, 0);
      await unmount(tester);
    });

    testWidgets('the tied part picked under -w gives the same split as B and C picked in the exact view (unchanged '
        'behaviour)', (tester) async {
      await tester.runAsync(
        () => settings.update((s) => s.copyWith.general(diffWhitespace: DiffWhitespaceSetting.ignoreAll)),
      );
      await pump(tester, width: 1000);
      await settle(tester);
      await tapPart(tester, 1);
      final atW = inspector.composerAction! as GraphSplit;
      final String? commandAtW = inspector.composerCommand;
      inspector.clearPicks();
      await fromMenu(tester, DiffWhitespaceSetting.showAll);
      await tapPart(tester, 1);
      await tapPart(tester, 2);
      final exact = inspector.composerAction! as GraphSplit;
      expect(exact.hunks!.files.single.hunks.toSet(), <HunkKey>{sB, sC});
      expect(atW.hunks!.files.single.hunks.toSet(), exact.hunks!.files.single.hunks.toSet());
      expect(inspector.composerCommand, commandAtW);
      await unmount(tester);
    });
  });

  test('draftFrom splits the first line from the rest after the blank line', () {
    expect(InspectorViewModel.draftFrom('S\n\nD\n'), (summary: 'S', details: 'D'));
    expect(InspectorViewModel.draftFrom('S\n'), (summary: 'S', details: ''));
    expect(InspectorViewModel.draftFrom(''), (summary: '', details: ''));
    expect(InspectorViewModel.draftFrom('S\n\nA\n\nB\n'), (summary: 'S', details: 'A\n\nB'));
  });
}

/// Runs every action, writes one operation each on [details]' counter and applies a describe to [details]; a commit or
/// a split of @ starts a new working copy ([_bornAt]), as jj does.
class _Actions implements GraphActions {
  _Actions(this.details);

  final _Details details;
  final ran = <GraphAction>[];

  /// While set, every run refuses with it.
  ZanshinFfiException? refuse;

  /// While set, every run waits for it before it answers.
  Completer<void>? hold;

  /// The changes each run reports as new.
  var born = const <String>[];

  /// While set, reading the newest operation refuses with it, as jj does for a stale working copy.
  ZanshinFfiException? refuseHead;

  /// While set, each read of the newest operation waits for it before it answers.
  Completer<void>? holdHead;

  /// How often the newest operation was read.
  var headReads = 0;

  @override
  Future<String> headOpId() async {
    headReads++;
    if (holdHead case final hold?) {
      await hold.future;
    }
    if (refuseHead case final error?) {
      throw error;
    }
    details.snapshot();
    return 'op${details.ops}';
  }

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    if (hold case final hold?) {
      await hold.future;
    }
    if (refuse case final error?) {
      throw error;
    }
    // `-m` describes the change it names; a split with -A / -B gives the selected part a new change instead.
    switch (action) {
      case GraphDescribe(:final String id, :final String description):
        details.descriptions[id] = description;
      case GraphCommit(:final String id, :final List<String> message):
        details.descriptions[id] = joinMessageParagraphs(message);
      case GraphSplit(
        :final String id,
        message: final List<String> message?,
        insertAfter: [],
        insertBefore: [],
      ):
        details.descriptions[id] = joinMessageParagraphs(message);
      default:
        break;
    }
    final String at = _newAt ?? _at;
    final bool startsAt = switch (action) {
      GraphCommit(:final String id) => id == at,
      // With -A / -B the selected part moves away and @ keeps its change.
      GraphSplit(:final String id, :final List<String> insertAfter, :final List<String> insertBefore) =>
        id == at && insertAfter.isEmpty && insertBefore.isEmpty,
      _ => false,
    };
    if (startsAt) {
      if (_newAt != null) {
        throw StateError('the stand-in starts one new working copy only');
      }
      _newAt = _bornAt;
      details.descriptions[_bornAt] = '';
      details.parents[_bornAt] = <(String, String)>[(at, '$_commit$at')];
    }
    details.ops++;
    return MutationResult(
      newOpId: 'op${details.ops}',
      committed: true,
      newChangeIds: startsAt ? const <String>[_bornAt] : born,
      abandonedChangeIds: const <String>[],
      workingCopyChangeId: startsAt ? _bornAt : null,
      finish: null,
    );
  }

  @override
  Future<AbsorbResult> absorb(String from) async => AbsorbResult(
    mutation: await run(GraphAbsorb(from)),
    rewrittenChangeIds: const <String>['a'],
    sourceChangeId: from,
    numRebased: 0,
    skippedPaths: const <SkippedPath>[],
  );
}

/// @ → m → the merge of p and q (both immutable) → the root, at operation [op]; beside them [_div] (divergent) on the
/// merge and [_hid] (hidden) on [_div] over an indirect edge (its parent [_elided] is not shown), both keyed by their
/// commit ids; [changeIds] (one per key of [_keys]) replace those keys' change ids. The [unloaded] keys carry no inline
/// content. Once a commit or a split of @ started [_newAt], it is @ on top of [_at]. [mutablePrefix] is m's unique
/// change-id prefix length, [mutableFlags] m's flags, [flags] those of the other keys it names, [commitPrefix] every
/// commit id's. m sits on the node [mutableParent], [workingCopy] is @'s card; each key of [replaced] left the
/// repository, with another change in its place.
RecordedGraphLayout _layout(
  String op, {
  List<String>? changeIds,
  Set<String> unloaded = const <String>{},
  Map<String, String> descriptions = const <String, String>{},
  int mutablePrefix = 3,
  int mutableFlags = 0,
  Map<String, int> flags = const <String, int>{},
  int? commitPrefix,
  int mutableParent = 2,
  String workingCopy = _at,
  Map<String, String> replaced = const <String, String>{},
}) {
  final ownKeys = <String>[for (final key in _keys) replaced[key] ?? key];
  final keys = <String>[?_newAt, ...ownKeys, ..._commitKeyed.keys];
  // The new working copy goes on top: every other node moves one down.
  final s = _newAt == null ? 0 : 1;
  return handLayout(
    _onTop((_bornAt, 6, 0), _cells(replaced)),
    edges: _onTop((0, 1), _edges(mutableParent, shift: s)),
    // The hidden card's edge: the commit between it and the divergent card is not shown.
    indirect: <int>{7 + s},
    workingCopy: _newAt == null ? keys.indexOf(replaced[workingCopy] ?? workingCopy) : 0,
    root: 5 + s,
    parentCounts: _onTop(1, const <int>[1, 1, 2, 1, 1, 0, 1, 1]),
    flags: _onTop(0, _flags(<String, int>{_mutable: mutableFlags, ...flags})),
    prefixLengths: _onTop(1, <int>[1, mutablePrefix, 2, 2, 2, 1, 1, 1]),
    commitPrefixLengths: commitPrefix == null ? null : <int>[for (final _ in keys) commitPrefix],
    offsets: _onTop(null, const <int?>[null, null, null, null, null, null, 1, 2]),
    commitIds: <String>[
      for (final key in keys)
        if (_commitKeyed.containsKey(key)) key else '$_commit$key',
    ],
    changeIds: _onTop(_bornAt, <String>[...changeIds ?? ownKeys, ..._commitKeyed.values]),
    timestamps: <int?>[for (final _ in keys) DateTime.utc(2026, 10, 30, 11).millisecondsSinceEpoch],
    refs: _onTop(const <GraphRef>[], <List<GraphRef>>[
      _atRefs,
      const <GraphRef>[GraphRef('main'), GraphRef('dev', synced: false), GraphRef('main', remote: 'origin')],
      for (var i = 0; i < 6; i++) const <GraphRef>[],
    ]),
    tags: _onTop(const <GraphRef>[], <List<GraphRef>>[
      const <GraphRef>[],
      const <GraphRef>[GraphRef('v1.0'), GraphRef('v1.0', remote: 'origin')],
      for (var i = 0; i < 6; i++) const <GraphRef>[],
    ]),
    contents: _contentsOf(keys, unloaded, descriptions),
    operationId: op,
  );
}

/// The nodes of [_layout] without the working copy a commit or a split starts; [replaced] as there.
List<(String, int, int)> _cells(Map<String, String> replaced) => <(String, int, int)>[
  (replaced[_at] ?? _at, 5, 0),
  (replaced[_mutable] ?? _mutable, 4, 0),
  (replaced[_merge] ?? _merge, 3, 0),
  (_left, 2, 0),
  (_right, 1, 1),
  (_root, 0, 0),
  (_div, 4, 1),
  (_hid, 5, 1),
];

/// The edges of [_layout] without the working copy a commit or a split starts, m's going to [mutableParent]; each node
/// moved down by [shift].
List<(int, int)> _edges(int mutableParent, {required int shift}) => <(int, int)>[
  for (final (int from, int to) in <(int, int)>[
    (0, 1),
    (1, mutableParent),
    (2, 3),
    (2, 4),
    (3, 5),
    (4, 5),
    (6, 2),
    (7, 6),
  ])
    (from + shift, to + shift),
];

/// The flags of [_layout]'s nodes, in the order of [_cells]: [others]' where it names the key.
List<int> _flags(Map<String, int> others) => <int>[
  for (final (String key, int own) in const <(String, int)>[
    (_at, 0),
    (_mutable, 0),
    (_merge, 0),
    (_left, _imm),
    (_right, _imm),
    (_root, _imm),
    (_div, RecordedGraphLayout.flagDivergent),
    (_hid, _hidden),
  ])
    others[key] ?? own,
];

const int _hidden = RecordedGraphLayout.flagHidden;

/// The inline content of [keys], @ first and empty; none for the [unloaded] keys.
List<GraphCommitContent?> _contentsOf(List<String> keys, Set<String> unloaded, Map<String, String> descriptions) =>
    <GraphCommitContent?>[
      for (final String key in keys)
        if (unloaded.contains(key))
          null
        else
          GraphCommitContent(
            subject: 'about $key',
            description: descriptions[key] ?? '',
            authorName: 'Ada',
            empty: key == keys.first,
          ),
    ];

/// [rest] with [top] before it once [_newAt] is on top of the layout.
List<T> _onTop<T>(T top, List<T> rest) => _newAt == null ? rest : <T>[top, ...rest];

Finder _id(String identifier) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    final ZsControl control => control.identifier == identifier,
    final ZsControlCore core => core.identifier == identifier,
    _ => false,
  },
);

/// Presses Tab until keyboard focus is on the control around [target]; fails when no Tab stop holds it.
Future<void> _tabTo(WidgetTester tester, Finder target) async {
  bool focused() {
    final BuildContext? context = FocusManager.instance.primaryFocus?.context;
    return context != null &&
        find.descendant(of: find.byElementPredicate((e) => e == context), matching: target).evaluate().isNotEmpty;
  }

  // Tab moves on from a focused node: start at the first Tab stop of the tree.
  if (FocusManager.instance.primaryFocus == null) {
    tester
        .widgetList<Focus>(find.byType(Focus))
        .map((f) => f.focusNode)
        .firstWhere((node) => node != null && node.canRequestFocus && !node.skipTraversal)!
        .requestFocus();
    await tester.pump();
  }
  for (var i = 0; i < 100 && !focused(); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(focused(), isTrue, reason: 'a Tab stop holds it');
}

/// Opens the menu of the focused control with the context-menu key, then with ⇧F10, and through VoiceOver's action
/// "Show menu" on [target]'s node; each time the menu shows [row], and Esc closes it. A key still held then does not
/// bring it back. ⌃↩ is left unhandled first, for AppKit to turn into its context-menu key.
Future<void> _menuFromKeyboardAndVoiceOver(WidgetTester tester, Finder target, String row) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  final bool controlEnter = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
  expect(controlEnter, isFalse, reason: '⌃↩ is not handled');

  Future<void> shown() async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(row), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(row), findsNothing);
  }

  expect(find.text(row), findsNothing);
  for (final (String name, List<LogicalKeyboardKey> keys) in const <(String, List<LogicalKeyboardKey>)>[
    ('the context-menu key', <LogicalKeyboardKey>[LogicalKeyboardKey.contextMenu]),
    ('⇧F10', <LogicalKeyboardKey>[LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.f10]),
  ]) {
    for (final key in keys) {
      await tester.sendKeyDownEvent(key);
    }
    await shown();
    await tester.sendKeyRepeatEvent(keys.last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(row), findsNothing, reason: '$name, still held, does not bring the menu back');
    for (final LogicalKeyboardKey key in keys.reversed) {
      await tester.sendKeyUpEvent(key);
    }
  }
  _showMenuByVoiceOver(tester, target);
  await shown();
}

/// The id of VoiceOver's action "Show menu" on [node], or null.
int? _showMenuAction(SemanticsNode node) => (node.getSemanticsData().customSemanticsActionIds ?? const <int>[])
    .where((id) => CustomSemanticsAction.getAction(id)!.label == 'Show menu')
    .firstOrNull;

/// Runs VoiceOver's action "Show menu" on [target]'s node.
void _showMenuByVoiceOver(WidgetTester tester, Finder target) {
  final SemanticsNode node = tester.getSemantics(target);
  final int? showMenu = _showMenuAction(node);
  expect(showMenu, isNotNull, reason: 'VoiceOver offers no "Show menu"');
  node.owner!.performAction(node.id, SemanticsAction.customAction, showMenu);
}

/// The inspector's row of the file at [path] (Story 10.39: the row shows the name first, not the path).
Finder _fileRow(String path) => find.byKey(ValueKey<String>('inspector-file $path'));

/// The pick column colour of the first grip strip in [of] (a hunk, or a unified line's stack); null: no strip there.
Color? _pickOf(WidgetTester tester, Finder of) {
  final Finder pick = find.descendant(of: of, matching: find.byKey(const ValueKey<String>('inspector-grip-pick')));
  return pick.evaluate().isEmpty ? null : tester.widget<ColoredBox>(pick.first).color;
}

/// Whether the unified line showing [text] lights its strip's pick column: picked, or the pointer on its part.
bool _lineLit(WidgetTester tester, String text) =>
    (_pickOf(tester, find.ancestor(of: find.text(text), matching: find.byType(Stack)).first)?.a ?? 0) > 0;

/// The grip strip of the hunk at [i]'s first part.
Finder _gripOf(int i) => find
    .descendant(
      of: find.byType(InspectorDiffHunk).at(i),
      matching: find.byKey(const ValueKey<String>('inspector-part-grip')),
    )
    .first;

Finder _button(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsButton && widget.identifier == identifier);

/// The tooltip over button [identifier]: its sentence (or disabled reason) and its command.
(String, String?) _tooltipOf(WidgetTester tester, String identifier) {
  final ZsTooltip tip = tester.widget<ZsTooltip>(
    find.ancestor(of: _button(identifier), matching: find.byType(ZsTooltip)).first,
  );
  return (tip.message, tip.cmd);
}

/// A split button's part by its identifier: the label (`inspector-squash-button`) or the chevron (`…-more`).
Finder _part(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsControlCore && widget.identifier == identifier);

/// The split button [identifier].
Finder _split(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsSplitButton && widget.identifier == identifier);

/// The Squash split button.
Finder get _squashMenu => _split('inspector-squash-button');

/// The Squash split button's menu row [identifier] (`inspector-squash`, `inspector-absorb`).
ZsMenuItem _squashRow(WidgetTester tester, String identifier) => tester
    .widget<ZsSplitButton>(_squashMenu)
    .entries
    .whereType<ZsMenuItem>()
    .singleWhere((item) => item.identifier == identifier);

/// Opens the Squash split button's menu and chooses the row labelled [label]; its command runs after the row's blink.
Future<void> _chooseFromSquashMenu(WidgetTester tester, String label) async {
  await tester.tap(_part('inspector-squash-button-more'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}
