// SPDX-License-Identifier: MIT

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/bookmarks/bookmark_row_tile.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/bookmarks/list_rail_item.dart';
import 'package:zanshin/src/features/bookmarks/ref_delete_flow.dart';
import 'package:zanshin/src/features/bookmarks/ref_delete_sheet.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../catalogue_view_model.dart';
import '../graph/fake_graph_search_source.dart';
import '../graph/fake_graph_source.dart';

/// The "Bookmarks" folder (Story 10.14): the rail item's hover preview and pinned panel over a fake bookmark list and
/// a five-change graph — every state of the state column, a row beyond the view (dimmed), a deleted one. Story 10.44:
/// the panel's tree with a filter, the narrowest panel after a read that failed with a diagram of jj's, rows with their
/// hover-only buttons shown, the Tags preview and panel, and the delete sheet for a bookmark and for a tag on two
/// remotes.
final bookmarksFolder = WidgetbookFolder(
  name: 'Bookmarks',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Bookmarks',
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
  filtered('Panel, filtered'),
  rowButtons('Row buttons'),
  empty('Empty'),
  stale('Stale'),
  failed('Failed read, jj diagram'),
  tagsPreview('Tags preview'),
  tagsPanel('Tags panel'),
  deleteBookmark('Delete sheet, bookmark'),
  deleteTag('Delete sheet, tag on two remotes');

  const _Demo(this.label);

  final String label;

  bool get tags => this == tagsPreview || this == tagsPanel;
}

const _changes = <String>['wkmxrlpq', 'ovknlmro', 'vruxwmqvz', 'kxqpsytn', 'qzpwolnt'];
const _subjects = <String>['Graph lanes', 'Fix cache eviction', '', 'Onboarding copy', 'Release 1.5'];

/// jj's error for a broken alias: its reason stands below the diagram.
const _diagram =
    'Invalid `revset-aliases.immutable_heads()`:  --> 1:9\n  |\n1 | main & (\n  |         ^---\n  |\n'
    '  = expected `::`, `..`, `~`, or <primary>';

/// Four of the changes, newest first, at [op] (@ the newest); [all] adds `tlxsuorz` (the release branch).
GraphLayout _layout({required bool all, String op = 'op1'}) {
  final keys = <String>[..._changes.take(4), if (all) 'tlxsuorz'];
  final int n = keys.length;
  return RecordedGraphLayout(
    mode: GraphMode.compact,
    unit: 1,
    rows: n,
    colCount: 1,
    keys: keys,
    cols: Int32List(n),
    nodeRows: Int32List.fromList(<int>[for (var i = 0; i < n; i++) n - 1 - i]),
    // One parent each, none for the oldest.
    parentCounts: Int32List(n)..fillRange(0, n - 1, 1),
    elided: Uint8List(n),
    edgeChildren: Int32List.fromList(<int>[for (var i = 0; i + 1 < n; i++) i]),
    edgeParents: Int32List.fromList(<int>[for (var i = 0; i + 1 < n; i++) i + 1]),
    edgeKinds: <GraphEdgeKind>[for (var i = 0; i + 1 < n; i++) GraphEdgeKind.direct],
    edgeShapes: <GraphEdgeShape>[for (var i = 0; i + 1 < n; i++) GraphEdgeShape.straight],
    workingCopyIndex: 0,
    operationId: op,
    commitIds: <String>[for (final String k in keys) 'c$k'],
    changeIdPrefixLengths: Int32List.fromList(<int>[for (final _ in keys) 2]),
  );
}

List<Bookmark> _bookmarks() {
  Bookmark local(String name, String? target, {bool synced = true, bool conflicted = false}) => Bookmark(
    name: name,
    target: target,
    targetCommitId: target == null ? null : 'c$target',
    targetPrefixLen: target == null ? 0 : 2,
    kind: const LocalBookmark(),
    conflicted: conflicted,
    synced: synced,
  );
  Bookmark remote(String name, String? target, {bool tracked = true, bool synced = true, int? ahead, int? behind}) =>
      Bookmark(
        name: name,
        target: target,
        targetCommitId: target == null ? null : 'c$target',
        targetPrefixLen: target == null ? 0 : 2,
        kind: RemoteBookmark(
          'origin',
          tracked: tracked,
          ahead: ahead == null ? null : RefDistance(lower: ahead, upper: ahead),
          behind: behind == null ? null : RefDistance(lower: behind, upper: behind),
        ),
        conflicted: false,
        synced: synced,
      );
  return <Bookmark>[
    local('feat/graph-lanes', 'wkmxrlpq', synced: false),
    remote('feat/graph-lanes', 'ovknlmro', synced: false, ahead: 0, behind: 2),
    local('fix/cache', 'ovknlmro', synced: false),
    remote('fix/cache', 'vruxwmqvz', synced: false, ahead: 1, behind: 0),
    local('main', 'kxqpsytn'),
    remote('main', 'kxqpsytn'),
    local('old-spike', null, synced: false),
    remote('old-spike', 'vruxwmqvz', synced: false),
    remote('release/1.5.x', 'tlxsuorz', tracked: false, synced: false),
    local('wip', 'vruxwmqvz'),
  ];
}

/// The tags, as `RepoTagListSource` maps them: no distances.
List<Bookmark> _tags() {
  Bookmark tag(String name, String target, {String? remote, bool tracked = true, bool synced = true}) => tagRow(
    Tag(
      name: name,
      target: target,
      targetCommitId: 'c$target',
      targetPrefixLen: 2,
      kind: remote == null ? const LocalTag() : RemoteTag(remote, tracked: tracked),
      conflicted: false,
      synced: synced,
    ),
  );
  return <Bookmark>[
    tag('v1.4.2', 'kxqpsytn'),
    tag('v1.5.0', 'ovknlmro'),
    tag('v1.5.0', 'ovknlmro', remote: 'origin'),
    tag('v1.5.0-rc1', 'vruxwmqvz'),
    tag('v1.5.0-rc1', 'vruxwmqvz', remote: 'origin'),
    tag('v1.5.0-rc1', 'vruxwmqvz', remote: 'upstream'),
    tag('nightly/2026-11-15', 'wkmxrlpq', remote: 'origin', tracked: false, synced: false),
    tag('nightly/2026-11-16', 'wkmxrlpq'),
  ];
}

/// The bookmark demos' tags: a tag `main` on another change, so the bookmark row `main` shows its tag hint.
List<Bookmark> _twinTags() => <Bookmark>[
  tagRow(
    const Tag(
      name: 'main',
      target: 'ovknlmro',
      targetCommitId: 'covknlmro',
      targetPrefixLen: 2,
      kind: LocalTag(),
      conflicted: false,
      synced: true,
    ),
  ),
];

class _DemoHost extends StatelessWidget {
  const _DemoHost({required this.demo, required this.viewModelFactory, super.key});

  final _Demo demo;
  final ViewModelFactory<_DemoModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) {
      if (demo == _Demo.deleteBookmark) {
        return _DeleteSheet(
          request: const RefDeleteRequest(
            kind: RefKind.bookmark,
            name: 'feature/auth-flow',
            remotes: <String>['origin'],
          ),
          choice: model.choice,
        );
      }
      if (demo == _Demo.deleteTag) {
        return _DeleteSheet(
          request: const RefDeleteRequest(
            kind: RefKind.tag,
            name: 'v1.5.0-rc1',
            remotes: <String>['origin', 'upstream'],
          ),
          choice: model.choice,
        );
      }
      return ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[model.list, model.graph]),
        builder: (context, _) {
          final ShellRailItem item = ListRailItem(context.l10n, model.list);
          return Center(
            child: switch (demo) {
              _Demo.preview ||
              _Demo.tagsPreview => SizedBox(width: 290, child: RailPreview(item: item, closing: false)),
              _Demo.rowButtons => SizedBox(width: 300, child: _RowButtons(model: model.list)),
              _ => SizedBox(
                // The note must fit the narrowest panel.
                width: demo == _Demo.failed ? ZsMetrics.of(context).panelWMin : 300,
                height: 640,
                child: RefDeleteHost(
                  flow: model.deletes,
                  child: PinnedPanel(item: item, onClose: () {}),
                ),
              ),
            },
          );
        },
      );
    },
  );
}

/// One demo's graph, search, delete flow and list, wired the way the app wires them.
class _DemoModel extends ChangeNotifier {
  _DemoModel(_Demo demo) {
    _source = FakeGraphSource((request) => _layout(all: request.revset == 'all()', op: _op));
    _search = GraphSearchController(
      model: graph,
      source: FakeGraphSearchSource(() => _layout(all: true)),
      store: MemoryGraphSearchStore(),
    );
    graph.init(_source, actions: _DemoActions(), revset: _search.revset);
    deletes = RefDeleteFlow(graph: graph);
    final source = _DemoSource(
      switch (demo) {
        _Demo.empty => const <Bookmark>[],
        _ when demo.tags => _tags(),
        _ => _bookmarks(),
      },
      error: switch (demo) {
        _Demo.stale => const ZanshinFfiException('jj.stale_working_copy'),
        _Demo.failed => const ZanshinFfiException('jj.config_error', _diagram),
        _ => null,
      },
    );
    // As the app wires it: the bookmark list reads the tag list for its tag hints.
    _tagList = demo.tags || demo == _Demo.empty
        ? null
        : ListModel.tag(_DemoSource(_twinTags()), search: _search, deletes: deletes);
    list = demo.tags
        ? ListModel.tag(source, search: _search, deletes: deletes)
        : ListModel.bookmark(source, search: _search, deletes: deletes, tags: _tagList);
    if (demo == _Demo.filtered) {
      list.filter = 'fe';
    }
    if (demo == _Demo.stale || demo == _Demo.failed) {
      list.addListener(_readAgain);
    }
  }

  final graph = GraphViewModel();
  late final FakeGraphSource _source;
  late final GraphSearchController _search;
  late final ListModel list;
  late final ListModel? _tagList;

  late final RefDeleteFlow deletes;

  /// The delete sheet demos' chosen option.
  final choice = ValueNotifier<RefDeleteChoice>(RefDeleteChoice.onPush);
  var _op = 'op1';

  @override
  void dispose() {
    list
      ..removeListener(_readAgain)
      ..dispose();
    // After the bookmark list, which listens to it.
    _tagList?.dispose();
    deletes.dispose();
    choice.dispose();
    _search.dispose();
    graph.dispose();
    super.dispose();
  }

  /// The stale and the failed demo: after the first read, an operation the list's read fails at; when stale, then the
  /// graph's refusal too.
  void _readAgain() {
    if (list.loaded && _op == 'op1') {
      _op = 'op2';
      graph.reload();
    } else if (list.stale && _source.staleCause == null) {
      list.removeListener(_readAgain);
      _source.staleCause = 'stale';
      graph.reload();
    }
  }
}

/// A local, a tracked and an untracked remote row with their hover-only buttons shown.
class _RowButtons extends StatelessWidget {
  const _RowButtons({required this.model});

  final ListModel model;

  @override
  Widget build(BuildContext context) {
    final List<BookmarkRow> rows = model.rows;
    return ZsIsland(
      shape: ZsIslandShape.panel,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final String display in <String>['main', 'main@origin', 'release/1.5.x@origin'])
              if (rows.indexWhere((r) => r.display == display) case final int i when i >= 0)
                BookmarkRowTile(row: rows[i], index: i, model: model, label: rows[i].bookmark.name, showActions: true),
          ],
        ),
      ),
    );
  }
}

class _DeleteSheet extends StatelessWidget {
  const _DeleteSheet({required this.request, required this.choice});

  final RefDeleteRequest request;
  final ValueNotifier<RefDeleteChoice> choice;

  @override
  Widget build(BuildContext context) =>
      RefDeleteSheet(request: request, choice: choice, onConfirm: (_) {}, onCancel: () {});
}

/// The demo list: [list], or after one good read jj's [error].
class _DemoSource implements BookmarkListSource {
  _DemoSource(this.list, {this.error});

  final List<Bookmark> list;
  final ZanshinFfiException? error;
  var _reads = 0;

  @override
  Future<List<Bookmark>> bookmarks() async {
    if (error case final ZanshinFfiException error when _reads++ > 0) {
      throw error;
    }
    return list;
  }

  @override
  Future<FoundChanges> findChanges(
    String operationId,
    String expression, {
    required int limit,
    required String shortPrefixes,
  }) async => const FoundChanges(entries: <FoundChange>[], truncated: false, warnings: <ZanshinWarning>[]);

  @override
  Future<Map<String, GraphCommitContent>> content(String operationId, List<String> commitIds) async =>
      <String, GraphCommitContent>{
        for (final String id in commitIds)
          id: GraphCommitContent(
            subject: switch (_changes.indexOf(id.substring(1))) {
              -1 => 'Release 1.5', // l10n-ignore: demo data
              final int i => _subjects[i],
            },
          ),
      };
}

/// A runner that runs nothing.
class _DemoActions implements GraphActions {
  @override
  Future<String> headOpId() async => 'op1';

  @override
  Future<MutationResult> run(GraphAction action) async => throw const ZanshinFfiException('jj.demo', 'a demo');

  @override
  Future<AbsorbResult> absorb(String from) async => throw const ZanshinFfiException('jj.demo', 'a demo');
}
