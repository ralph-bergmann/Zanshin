// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../../helpers/fake_graph_search_source.dart';
import '../../helpers/scripted_graph_source.dart';
import 'graph_harness.dart';

void main() {
  test('goTo enters Recent by default; recent: false (a rail pick, Story 10.14) leaves it as it was', () async {
    final source = ScriptedGraphSource();
    final model = GraphViewModel();
    final store = MemoryGraphSearchStore();
    final search = GraphSearchController(model: model, source: FakeGraphSearchSource(), store: store);
    addTearDown(() {
      search.dispose();
      model.dispose();
    });
    model.init(source, revset: search.revset);
    await pumpEventQueue();

    search.goTo('b', bookmark: 'main', recent: false);
    expect(model.selected, 'b');
    expect(search.recent, isEmpty);
    expect(store.loadRecent(), isEmpty);
    search.goTo('zzz', otherKey: 'czzz', recent: false);
    expect(search.recent, isEmpty);
    final Matcher allView = isA<GraphAllView>();
    expect(search.view, allView, reason: 'a hidden one still switches to all(), persisted');
    expect(store.loadView(), allView);

    search.goTo('c', bookmark: 'dev');
    expect(search.recent, <GraphRecent>[const GraphRecentGoTo('c', bookmark: 'dev')]);
  });

  test(
    'Story 10.47: tags read once per operation with the bookmarks; Recent lists a tag go-to in Tag and Any only',
    () async {
      final source = ScriptedGraphSource(
        respond: (_) => handLayout(
          <(String, int, int)>[('a', 2, 0), ('b', 1, 0), ('c', 0, 0)],
          edges: <(int, int)>[(0, 1), (1, 2)],
          operationId: 'op1',
        ),
      );
      final model = GraphViewModel();
      final searchSource = FakeGraphSearchSource()
        ..bookmarkList = <Bookmark>[localBookmark('main', 'b')]
        ..tagList = <Tag>[localTag('v1.4.2', 'c')];
      final search = GraphSearchController(model: model, source: searchSource, store: MemoryGraphSearchStore());
      addTearDown(() {
        search.dispose();
        model.dispose();
      });
      model.init(source, revset: search.revset);
      await pumpEventQueue();

      await search.prepare();
      await search.prepare();
      expect(searchSource.tagReads, 1);
      expect(searchSource.bookmarkReads, 1);
      expect(search.index(GraphSearchScope.tag, 'v1').tags.single.display, 'v1.4.2');

      search
        ..goTo('b', bookmark: 'main')
        ..goTo('c', bookmark: 'v1.4.2', tag: true)
        ..goTo('a');
      expect(search.recentFor(GraphSearchScope.tag), <GraphRecent>[
        const GraphRecentGoTo('c', bookmark: 'v1.4.2', tag: true),
      ]);
      expect(search.recentFor(GraphSearchScope.bookmark), <GraphRecent>[const GraphRecentGoTo('b', bookmark: 'main')]);
      expect(search.recentFor(GraphSearchScope.change), <GraphRecent>[const GraphRecentGoTo('a')]);
      expect(search.recentFor(GraphSearchScope.any), hasLength(3));
    },
  );

  test(
    'a field opened while the graph could not load has its suggestions once it loads, at the same operation',
    () async {
      const broken = ZanshinFfiException('jj.config_error', 'Failed to parse template');
      GraphLayout layout(GraphRequest _) => handLayout(<(String, int, int)>[('a', 0, 0)], operationId: 'op1');
      final source = ScriptedGraphSource(respond: layout);
      final model = GraphViewModel();
      final searchSource = FakeGraphSearchSource()..bookmarkList = <Bookmark>[localBookmark('main', 'a')];
      final search = GraphSearchController(model: model, source: searchSource, store: MemoryGraphSearchStore());
      addTearDown(() {
        search.dispose();
        model.dispose();
      });
      model.init(source, revset: search.revset);
      await pumpEventQueue();
      searchSource.bookmarkFailure = broken;
      source.respond = (_) => throw broken;
      model.reload();
      await pumpEventQueue();
      await search.prepare();
      expect((model.error, search.index(GraphSearchScope.bookmark, 'm').bookmarks.length), (broken, 0));

      searchSource.bookmarkFailure = null;
      source.respond = layout;
      model.retry();
      await pumpEventQueue();
      await search.prepare();
      expect((model.error, model.layout?.operationId), (null, 'op1'));
      expect(search.index(GraphSearchScope.bookmark, 'm').bookmarks, hasLength(1));
    },
  );

  test('a closed handle ends every search read quietly and announces the lookups it kept', () async {
    final source = ScriptedGraphSource(
      respond: (_) => handLayout(<(String, int, int)>[('a', 0, 0)], operationId: 'op1'),
    );
    final model = GraphViewModel();
    const hidden = FoundChange(commitId: 'chid', changeId: 'hid', commitPrefixLen: 2, changePrefixLen: 3);
    final searchSource = FakeGraphSearchSource()
      ..bookmarkFailure = RepoHandleClosedError()
      ..count = ((_) => throw RepoHandleClosedError())
      ..contentFailure = RepoHandleClosedError();
    final search = GraphSearchController(
      model: model,
      source: searchSource,
      store: MemoryGraphSearchStore(),
      pause: Duration.zero,
    );
    addTearDown(() {
      search.dispose();
      model.dispose();
    });
    model.init(source, revset: search.revset);
    await pumpEventQueue();

    await search.prepare();
    search.wantCounts(<String>['all()']);
    await pumpEventQueue();
    expect(search.countOf('all()'), isNull, reason: 'no count, so no refusal shows');

    // One lookup finds a change the layout lacks, so its content is read; the other is refused.
    searchSource.find = (expression, _) => expression.contains('hid')
        ? const FoundChanges(entries: <FoundChange>[hidden], truncated: false, warnings: <ZanshinWarning>[])
        : throw RepoHandleClosedError();
    var notified = 0;
    search
      ..addListener(() => notified++)
      ..lookup(GraphSearchScope.change, 'hid');
    await pumpEventQueue();
    expect(searchSource.contentCalls, isNotEmpty);
    expect(notified, greaterThan(0), reason: 'the kept lookup is announced although its content read was refused');
  });

  test('Story 10.19: a gap\'s Show in all() reads `\$ all()` and ✕ returns to the default search; a failed show '
      'changes nothing; an active filter is replaced and stays in Recent', () async {
    final source = ScriptedGraphSource();
    final model = GraphViewModel();
    final search = GraphSearchController(
      model: model,
      source: FakeGraphSearchSource(),
      store: MemoryGraphSearchStore(),
    );
    addTearDown(() {
      search.dispose();
      model.dispose();
    });
    model.init(source, revset: search.revset);
    await pumpEventQueue();

    const gap = GraphGapTarget(child: 'a', commitId: 'a', targets: <String>['b']);
    await search.showGap(gap);
    expect(search.view, isNot(isA<GraphAllView>()), reason: 'show refused: nothing changes');
    expect(source.requests, hasLength(1));

    final filter = GraphFilter.author('me');
    search.apply(filter);
    await pumpEventQueue();
    source.parentsOf = <String, List<(String, String)>>{
      'a': <(String, String)>[('h', 'h')],
    };
    await search.showGap(gap);
    await pumpEventQueue();
    expect(search.view, isA<GraphAllView>());
    final List<GraphRequest> requests = source.requests;
    final GraphRequest gapRequest = requests.last;
    expect(gapRequest.revset, 'all()');
    expect(search.recent, contains(GraphRecentFilter(filter)));
    search.showDefault();
    await pumpEventQueue();
    expect(search.view, GraphShownView.defaultSearch);
    final GraphRequest defaultRequest = requests.last;
    expect(defaultRequest.revset, 'L');
  });

  group('Story 10.22: the jj log configurations', () {
    const mine = RevsetConfiguration(
      id: 'c1',
      name: 'Mine',
      rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
    );
    const lena = RevsetConfiguration(
      id: 'c2',
      name: 'Lena',
      rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.author, value: 'lena')],
    );

    test('showAllForNow sends all() once and leaves the stored view; a later start shows it again', () async {
      const stored = GraphConfigView('c2');
      final source = ScriptedGraphSource();
      final model = GraphViewModel();
      final settings = ValueNotifier<AppSettings>(
        const AppSettings(graph: GraphSettings(revsetConfigs: <RevsetConfiguration>[mine, lena])),
      );
      final store = MemoryGraphSearchStore(view: stored);
      GraphSearchController controller() =>
          GraphSearchController(model: model, source: FakeGraphSearchSource(), store: store, settings: settings);
      final GraphSearchController search = controller();
      addTearDown(() {
        search.dispose();
        model.dispose();
        settings.dispose();
      });
      model.init(source, revset: search.revset);
      await pumpEventQueue();

      search.showAllForNow();
      await pumpEventQueue();
      expect(source.requests.map((q) => q.revset), <String?>['author(substring:"lena")', 'all()']);
      expect((search.view, store.loadView()), (const GraphAllView(), stored));
      final GraphSearchController next = controller();
      expect(next.view, stored);
      next.dispose();

      search.showAll();
      expect(store.loadView(), const GraphAllView(), reason: "the menu's all() is stored");
    });

    test('while a failing search leaves no graph, a go-to changes nothing', () async {
      const stored = GraphConfigView('c2');
      final source = ScriptedGraphSource()
        ..respond = (_) => throw const ZanshinFfiException('jj.revset_resolution_error', 'No such author');
      final model = GraphViewModel();
      final settings = ValueNotifier<AppSettings>(
        const AppSettings(graph: GraphSettings(revsetConfigs: <RevsetConfiguration>[mine, lena])),
      );
      final store = MemoryGraphSearchStore(view: stored);
      final search = GraphSearchController(
        model: model,
        source: FakeGraphSearchSource(),
        store: store,
        settings: settings,
      );
      addTearDown(() {
        search.dispose();
        model.dispose();
        settings.dispose();
      });
      model.init(source, revset: search.revset);
      await pumpEventQueue();

      search.goTo('b');
      await pumpEventQueue();
      expect((search.view, store.loadView(), source.requests.length), (stored, stored, 1));
      expect(search.recent, isEmpty);
    });

    Future<({GraphSearchController search, ScriptedGraphSource source, ValueNotifier<AppSettings> settings})> rig({
      String home = revsetDefaultLog,
      GraphShownView view = GraphShownView.defaultSearch,
    }) async {
      final source = ScriptedGraphSource();
      final model = GraphViewModel();
      final settings = ValueNotifier<AppSettings>(
        AppSettings(
          graph: GraphSettings(revsetConfigs: const <RevsetConfiguration>[mine, lena], revsetDefault: home),
        ),
      );
      final store = MemoryGraphSearchStore()..saveView(view);
      final search = GraphSearchController(
        model: model,
        source: FakeGraphSearchSource(),
        store: store,
        settings: settings,
      );
      addTearDown(() {
        search.dispose();
        model.dispose();
        settings.dispose();
      });
      model.init(source, revset: search.revset);
      await pumpEventQueue();
      return (search: search, source: source, settings: settings);
    }

    test('shownConfiguration is the configuration the graph shows, also as the default search', () async {
      for (final (GraphShownView view, String home, String? shown) in <(GraphShownView, String, String?)>[
        (const GraphConfigView('c2'), revsetDefaultLog, 'c2'),
        (GraphShownView.defaultSearch, 'c1', 'c1'),
        (GraphShownView.defaultSearch, revsetDefaultAll, null),
        (const GraphLogView(), 'c1', null),
        (const GraphAllView(), 'c1', null),
        (GraphFilterView(GraphFilter.author('me')), 'c1', null),
      ]) {
        expect(
          (await rig(view: view, home: home)).search.shownConfiguration,
          shown,
          reason: '$view, $home',
        );
      }
    });

    test('the default search resolves through the settings: jj log, all() or a configuration', () async {
      expect((await rig()).source.requests.single.revset, 'L');
      expect((await rig(home: revsetDefaultAll)).source.requests.single.revset, 'all()');
      final ({GraphSearchController search, ValueNotifier<AppSettings> settings, ScriptedGraphSource source}) r =
          await rig(home: 'c2');
      final List<GraphRequest> requests = r.source.requests;
      expect(requests.single.revset, 'author(substring:"lena")');
      expect(r.search.defaultSearchRevset, 'author(substring:"lena")');
      r.search.showLog();
      await pumpEventQueue();
      expect(r.search.view, const GraphLogView());
      final GraphRequest logRequest = requests.last;
      expect(logRequest.revset, 'L');
      r.search.showConfig('c1');
      await pumpEventQueue();
      final GraphRequest configRequest = requests.last;
      expect(configRequest.revset, 'mine()');
    });

    test('a shown configuration that is gone reads as the default search, at load and when removed', () async {
      expect((await rig(view: const GraphConfigView('gone'))).search.view, GraphShownView.defaultSearch);

      final ({GraphSearchController search, ValueNotifier<AppSettings> settings, ScriptedGraphSource source}) r =
          await rig(view: const GraphConfigView('c1'));
      final List<GraphRequest> requests = r.source.requests;
      expect(requests.single.revset, 'mine()');
      r.settings.value = r.settings.value.copyWith(
        graph: r.settings.value.graph.copyWith(revsetConfigs: const <RevsetConfiguration>[lena]),
      );
      await pumpEventQueue();
      expect(r.search.view, GraphShownView.defaultSearch);
      expect(requests.map((q) => q.revset), <String?>['mine()', 'L']);
    });

    test("a change of the shown configuration's expression redraws once; any other change redraws nothing", () async {
      final ({GraphSearchController search, ValueNotifier<AppSettings> settings, ScriptedGraphSource source}) r =
          await rig(view: const GraphConfigView('c2'));
      AppSettings edit(List<RevsetConfiguration> configs, {String? home}) => r.settings.value.copyWith(
        graph: r.settings.value.graph.copyWith(revsetConfigs: configs, revsetDefault: home ?? revsetDefaultLog),
      );
      r.settings.value = edit(<RevsetConfiguration>[
        mine.copyWith(name: 'renamed'),
        lena.copyWith(name: 'also renamed'),
      ]);
      r.settings.value = r.settings.value.copyWith(graph: r.settings.value.graph.copyWith(cardWidth: 300));
      await pumpEventQueue();
      expect(r.source.requests, hasLength(1), reason: 'names, other entries and other settings send nothing');

      r.settings.value = edit(<RevsetConfiguration>[
        mine,
        lena.copyWith(
          rules: const <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.author, value: 'lena', ci: true)],
        ),
      ]);
      await pumpEventQueue();
      expect(r.source.requests.map((q) => q.revset), <String?>[
        'author(substring:"lena")',
        'author(substring-i:"lena")',
      ]);
    });

    test('a change of only the default search redraws a graph that shows the default search, once', () async {
      final ({GraphSearchController search, ValueNotifier<AppSettings> settings, ScriptedGraphSource source}) r =
          await rig();
      r.settings.value = r.settings.value.copyWith(graph: r.settings.value.graph.copyWith(revsetDefault: 'c2'));
      await pumpEventQueue();
      expect(r.search.view, GraphShownView.defaultSearch);
      expect(r.source.requests.map((q) => q.revset), <String?>['L', 'author(substring:"lena")']);
    });

    test('showSaving sends one request with what the save wrote', () async {
      final ({GraphSearchController search, ValueNotifier<AppSettings> settings, ScriptedGraphSource source}) r =
          await rig(view: const GraphConfigView('c2'));
      r.search.showSaving(
        const GraphConfigView('c1'),
        () => r.settings.value = r.settings.value.copyWith(
          graph: r.settings.value.graph.copyWith(
            revsetConfigs: <RevsetConfiguration>[
              mine.copyWith(rules: const <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine, not: true)]),
              lena.copyWith(rules: const <RevsetRule>[]),
            ],
          ),
        ),
      );
      await pumpEventQueue();
      expect(r.source.requests.map((q) => q.revset), <String?>['author(substring:"lena")', '~mine()']);
      expect(r.search.view, const GraphConfigView('c1'));
    });
  });
}
