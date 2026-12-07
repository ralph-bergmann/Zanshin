// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart' show UndoTimelineActions;
import 'package:zanshin/src/features/projects/projects_environment.dart' show ConfigWrites, DiffContext;
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/undo_timeline/operation_changes_model.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_model.dart';
import 'package:zanshin/src/features/undo_timeline/undo_timeline_rail_item.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show SettingsStore;

import '../catalogue_view_model.dart';

/// The "Undo Timeline" folder (Story 11.9): the rail item's hover preview and pinned panel over a fake op log and a
/// fake runner — the preview as the rail's callout (290 wide), the panel at the default 300. "Show changes" (Story
/// 10.29) shows the panel with an operation's view open, wider (420) for its diff.
final undoTimelineFolder = WidgetbookFolder(
  name: 'Undo Timeline',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Undo Timeline',
      useCases: <WidgetbookUseCase>[
        for (final _Demo demo in _Demo.values)
          WidgetbookUseCase(
            name: demo.label,
            builder: (context) => _DemoHost(
              key: ValueKey<_Demo>(demo),
              demo: demo,
              viewModelFactory: catalogueViewModelFactory(() => _DemoModel(demo)),
            ),
          ),
      ],
    ),
  ],
);

enum _Demo {
  preview('Preview'),
  panel('Panel'),
  panelMany('Panel 1,000 ops'),
  rootParent('Root parent'),
  stale('Stale'),
  noRunner('No runner'),
  changes('Show changes');

  const _Demo(this.label);

  final String label;
}

class _DemoHost extends StatelessWidget {
  const _DemoHost({required this.demo, required this.viewModelFactory, super.key});

  final _Demo demo;
  final ViewModelFactory<_DemoModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final SettingsStore? settings = model.settings;
      if (settings == null) {
        return const SizedBox.shrink();
      }
      final ShellRailItem timeline = UndoTimelineRailItem(
        context.l10n,
        model.timeline,
        changes: ({required operation}) =>
            OperationChangesModel(model.changes, operation: operation, settings: settings),
        changesView: OperationChangesView.new,
        actions: model.actions,
      );
      final OperationChangesModel? open = model.open;
      final item = open == null
          ? timeline
          : ShellRailItem(
              id: timeline.id,
              label: timeline.label,
              icon: timeline.icon,
              scrolls: true,
              preview: timeline.preview,
              panel: OperationChangesView(model: open, operation: model.operations[1], onBack: () {}),
            );
      return Center(
        child: demo == _Demo.preview
            ? SizedBox(width: 290, child: RailPreview(item: item, closing: false))
            : SizedBox(
                width: open == null ? 300 : 420,
                height: 640,
                child: PinnedPanel(item: item, onClose: () {}),
              ),
      );
    },
  );
}

/// One demo's op log, runner and settings store; the store loads from a temp folder after the demo is built.
class _DemoModel extends ChangeNotifier {
  _DemoModel(this._demo) {
    final now = DateTime.now();
    operations = switch (_demo) {
      _Demo.panelMany => demoOperations(now, 1000),
      _Demo.rootParent => <Operation>[demoOperation(now, 0, parent: _rootId), demoRoot(now)],
      _ => demoOperations(now, 12),
    };
    timeline = UndoTimelineModel(_DemoSource(operations, stale: _demo == _Demo.stale), clock: () => now);
    actions = _demo == _Demo.noRunner ? null : _DemoActions(redo: _demo == _Demo.panel);
  }

  final _Demo _demo;
  late final UndoTimelineModel timeline;
  late final _DemoActions? actions;
  late final List<Operation> operations;
  final changes = _DemoChanges();
  final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_undo_timeline');
  SettingsStore? settings;
  OperationChangesModel? open;
  var _disposed = false;

  void start() => unawaited(_load());

  @override
  void dispose() {
    _disposed = true;
    open?.dispose();
    timeline.dispose();
    actions?.dispose();
    try {
      _dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A catalogue temp dir; the system cleans it up otherwise.
    }
    super.dispose();
  }

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    if (_disposed) {
      return;
    }
    settings = store;
    if (_demo == _Demo.changes) {
      open = OperationChangesModel(changes, operation: operations[1].id, settings: store);
    }
    notifyListeners();
  }
}

/// `jj op show` of a describe: one rewritten commit (its interdiff changes two files), the working copy moved, a
/// bookmark moved with it.
class _DemoChanges implements OperationChangesSource {
  static final String _new = '7c2e91d4'.padRight(40, '3');
  static final String _old = '5b0a77e2'.padRight(40, '9');
  static final String _wcOld = '1f4d6c08'.padRight(40, '0');

  static ShowEntry _entry(String change, String commit, String description) {
    const signature = Signature(name: 'Ralph', email: 'ralph@example.com', timestampMillis: 0, tzOffsetMinutes: 0);
    return ShowEntry(
      change: Change(
        id: change,
        commitId: commit,
        parents: const <String>[],
        parentCommitIds: const <String>[],
        description: description,
        author: signature,
        committer: signature,
        isSigned: false,
        conflict: ConflictState.clean,
        conflictedPaths: const <String>[],
        isAnonymous: false,
        divergent: false,
      ),
      fileChanges: const <FileChange>[],
    );
  }

  static FileDiff _file(String path, String old, String now) => FileDiff(
    path: path,
    kind: FileChangeKind.modified,
    fromPath: null,
    binary: false,
    modeChange: false,
    sections: const <HunkKey>[],
    hunks: <Hunk>[
      Hunk(
        before: (start: 3, end: 4),
        after: (start: 3, end: 4),
        symbol: null,
        sections: const <HunkKey>[],
        removed: 1,
        added: 1,
        lines: <HunkLine>[
          // Story 5.10: color-words lines, with their numbers.
          const HunkLine(
            kind: HunkLineKind.context,
            text: '// lanes\n',
            left: 3,
            right: 3,
            segments: <Segment>[Segment(kind: SegmentKind.equal, text: '// lanes\n')],
          ),
          HunkLine(
            kind: HunkLineKind.removed,
            text: old,
            left: 4,
            segments: <Segment>[Segment(kind: SegmentKind.removed, text: old)],
          ),
          HunkLine(
            kind: HunkLineKind.added,
            text: now,
            right: 4,
            segments: <Segment>[Segment(kind: SegmentKind.added, text: now)],
          ),
        ],
      ),
    ],
    removed: 1,
    added: 1,
    fingerprint: path,
    // Story 10.43: a top gap of 2 lines and a bottom gap of 36.
    leftLineCount: 40,
  );

  final _writes = ConfigWrites();

  // The demo's `diff.color-words.context`: the menu writes it here, never to a real config.
  var _context = 3;

  // A stand-in has no workspace: the diff header's path stays plain text.
  @override
  String? get root => null;

  @override
  Listenable get configWrites => _writes;

  @override
  Future<DiffContext> diffContext() async => (lines: _context, fromRepo: false);

  @override
  Future<void> setDiffContext(int lines) async {
    _context = lines;
    _writes.fire();
  }

  @override
  Future<OpShow> opShow(String operation) async => OpShow(
    operation: demoOperation(DateTime.now(), 1),
    diff: OpDiff(
      commits: OpCommitsDiff(
        changes: <OpChangedCommit>[
          OpChangedCommit(
            commitId: _new,
            abandoned: false,
            addedCommitIds: <String>[_new],
            removedCommitIds: <String>[_old],
          ),
        ],
        elidedNewlyVisible: const RefDistance(lower: 0, upper: 0),
        elidedNewlyHidden: const RefDistance(lower: 2, upper: 2),
      ),
      workingCopies: <OpWorkingCopyChange>[OpWorkingCopyChange(workspace: 'default', from: _wcOld, to: _new)],
      localBookmarks: <OpRefChange>[
        OpRefChange(
          name: 'feat/lanes',
          from: OpRefTarget(adds: <String>[_old], removes: const <String>[], conflicted: false),
          to: OpRefTarget(adds: <String>[_new], removes: const <String>[], conflicted: false),
        ),
      ],
      localTags: const <OpRefChange>[],
      remoteBookmarks: const <OpRemoteRefChange>[],
      remoteTags: const <OpRemoteRefChange>[],
    ),
  );

  @override
  Future<List<ShowEntry>> show(String revset) async => <ShowEntry>[
    _entry('qpvuntsmwlqt', _new, 'Graph lanes\n'),
    _entry('qpvuntsmwlqt', _old, ''),
    _entry('zzmrkyvlxnop', _wcOld, 'Toolbar spacing\n'),
  ];

  @override
  Future<List<FoundChange>> names(String operation, Set<String> commitIds) async => <FoundChange>[
    for (final (String change, String commit, int prefix, int? offset) in <(String, String, int, int?)>[
      ('qpvuntsmwlqt', _new, 2, null),
      // The describe hid it.
      ('qpvuntsmwlqt', _old, 2, 1),
      ('zzmrkyvlxnop', _wcOld, 3, null),
    ])
      FoundChange(
        commitId: commit,
        changeId: change,
        commitPrefixLen: 2,
        changePrefixLen: prefix,
        changeOffset: offset,
      ),
  ];

  @override
  Future<Diff> diff({
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    bool summary = false,
    List<String> paths = const <String>[],
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) async {
    final files = <FileDiff>[
      _file('src/graph/lanes.dart', 'final lanes = <Lane>[];\n', 'final lanes = <Lane>[...seed];\n'),
      _file('README.md', 'Graph view.\n', 'Graph view with lanes.\n'),
    ];
    return Diff(
      files: <FileDiff>[
        for (final file in files)
          if (paths.isEmpty || paths.contains(file.path)) file,
      ],
      operationId: '',
      commitIds: <String>[?to],
      fromCommitId: from,
    );
  }

  /// Story 10.43: a gap row's lines, made up for the demo (the files' hunks keep left and right numbers equal).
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
  }) async => <HunkLine>[
    for (var left = start + 1; left <= end; left++)
      HunkLine(
        kind: HunkLineKind.context,
        text: '// line $left\n',
        left: left,
        right: left,
        segments: <Segment>[Segment(kind: SegmentKind.equal, text: '// line $left\n')],
      ),
  ];
}

final String _rootId = '0' * 128;

/// Operation [i] of a demo log, newest first: every third a snapshot, the others a CLI command with its `args` tag.
Operation demoOperation(DateTime now, int i, {String? parent}) {
  const commands = <(String, String)>[
    ('new empty commit', 'jj new main'),
    ('squash commits into 3f9a0c1b', 'jj squash --into @-'),
    ('describe commit 7c2e91d4', "jj describe -m 'Graph lanes'"),
    ('fetch from git remote(s) origin', 'jj git fetch'),
    ('create bookmark feat/onboarding pointing to commit 9d1b20aa', 'jj bookmark create feat/onboarding'),
  ];
  final snapshot = i % 3 == 2;
  final (String description, String args) = commands[i % commands.length];
  return Operation(
    id: (0x1a2b3c4d5e6f + i * 7919).toRadixString(16).padRight(128, '0'),
    parentIds: <String>[parent ?? (0x1a2b3c4d5e6f + (i + 1) * 7919).toRadixString(16).padRight(128, '0')],
    timestampMillis: now.subtract(Duration(minutes: i * 23)).millisecondsSinceEpoch,
    tzOffsetMinutes: 60,
    user: 'ralph',
    host: 'mac',
    description: snapshot ? 'snapshot working copy' : description,
    rootOp: false,
    isSnapshot: snapshot,
    workspaceName: 'default',
    tags: snapshot ? const <OperationTag>[] : <OperationTag>[OperationTag(key: 'args', value: args)],
  );
}

/// [count] demo operations, newest first.
List<Operation> demoOperations(DateTime now, int count) => <Operation>[
  for (var i = 0; i < count; i++) demoOperation(now, i),
];

/// The root operation.
Operation demoRoot(DateTime now) => Operation(
  id: _rootId,
  parentIds: const <String>[],
  timestampMillis: 0,
  tzOffsetMinutes: 0,
  user: '',
  host: '',
  description: '',
  rootOp: true,
  isSnapshot: false,
);

class _DemoSource implements UndoTimelineSource {
  _DemoSource(this.operations, {required this.stale});

  final List<Operation> operations;
  final bool stale;

  @override
  Stream<RepoEvent> get events => const Stream<RepoEvent>.empty();

  @override
  Future<List<Operation>> opLog({required int limit}) async {
    if (stale) {
      throw const ZanshinFfiException('jj.stale_working_copy');
    }
    return operations.take(limit).toList();
  }

  @override
  Future<Operation> operation(String id) async => operations.firstWhere((operation) => operation.id == id);
}

/// A runner that runs nothing: idle, with an own undo to redo when asked for one.
class _DemoActions extends ChangeNotifier implements UndoTimelineActions {
  _DemoActions({required bool redo})
    : redoable = redo ? const GraphOutcome(GraphUndo(GraphLoggedOperation('', 'new empty commit'))) : null;

  @override
  final GraphOutcome? redoable;

  @override
  bool get actionsEnabled => true;

  @override
  ZanshinFfiException? get error => null;

  @override
  Future<GraphActionResult> undoOperation(String head, GraphLoggedOperation of) async =>
      const GraphActionDisabled(GraphDisabledReason.busy);

  @override
  Future<GraphActionResult> redoLast() async => const GraphActionDisabled(GraphDisabledReason.busy);

  @override
  Future<GraphActionResult> redoOperation(String head, GraphLoggedOperation of) async =>
      const GraphActionDisabled(GraphDisabledReason.busy);

  @override
  Future<GraphActionResult> restoreOperation(Operation operation) async =>
      const GraphActionDisabled(GraphDisabledReason.busy);
}
