// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/graph/at_pill.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_count.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_search_field.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphRequest;
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_controls.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/graph_view_options_button.dart';
import 'package:zanshin/src/features/graph/new_change_button.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/render_graph_viewport.dart';
import 'package:zanshin/src/features/graph/stale_notice.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../widgetbook/folders/graph.dart' show catalogueOperationId, requestedLayout;
import '../../widgetbook/graph/fake_graph_source.dart';
import '../../widgetbook/zanshin_catalogue.dart';
import '../helpers/app_fonts.dart';
import '../helpers/catalogue.dart';
import '../helpers/icon_registry.dart';
import '../helpers/recording_shell.dart';
import '../helpers/tab_walk.dart';

void main() {
  setUpIconRegistry();
  late RecordingShell shell;
  setUp(() => ZanshinShellPlatform.instance = shell = RecordingShell());
  tearDown(() => shell.close());

  final paths = <String>[
    for (final WidgetbookUseCase useCase in WidgetbookRoot(
      children: catalogueDirectories,
    ).leaves.whereType<WidgetbookUseCase>())
      useCase.path,
  ];

  test(
    'the folders are Controls, Materials, Shell, Projects, Bookmarks, Sync, Undo Timeline, Notifications, Windows, Icons '
    'and Graph, and every use case has its own path',
    () {
      expect(catalogueDirectories.map((node) => node.name), <String>[
        'Controls',
        'Materials',
        'Shell',
        'Projects',
        'Bookmarks',
        'Sync',
        'Undo Timeline',
        'Notifications',
        'Windows',
        'Icons',
        'Graph',
      ]);
      expect(paths.toSet(), hasLength(paths.length));
      expect(paths, contains('controls/switch/state-matrix'));
      expect(
        paths,
        containsAll(<String>[
          'shell/floating-shell/layout',
          'shell/floating-shell/preview-open',
          'shell/floating-shell/pinned-panel',
          'shell/floating-shell/flyout',
          'shell/floating-shell/calm',
          'shell/floating-shell/slots',
          'projects/project-capsule/states',
          'projects/project-capsule/menu-open',
          'controls/resize-edge/state-matrix',
          'materials/island/fade',
          'materials/canvas/window-canvas',
          'windows/floating-shell/floating-shell',
          'projects/projects-window/tree',
          'projects/projects-window/search',
          'projects/projects-window/no-results',
          'projects/projects-window/empty',
          'projects/projects-window/narrow',
          'projects/projects-window/convert-offer',
          'projects/projects-window/clone-form',
          'projects/projects-window/drop-hint',
          'projects/projects-window/no-identity',
          'projects/projects-window/rename-group',
          'projects/projects-window/moving',
          'materials/drag-ghost/kinds',
          'windows/projects-window/projects-window',
          'windows/window-fill/window-fill',
          'windows/window-scaffold/resizable',
          'windows/window-scaffold/content-sized',
          'windows/window-scaffold/floating',
          'graph/viewport/recording',
          'graph/viewport/scale',
          'graph/viewport/view-model',
          'graph/card/states',
          'graph/peek/open',
          'graph/@-pill/directions',
          'graph/stale-notice/variants',
          'graph/load-error/variants',
          'graph/load-error/over-the-graph',
          'graph/floating-shell/controls',
          'undo-timeline/undo-timeline/preview',
          'undo-timeline/undo-timeline/panel',
          'undo-timeline/undo-timeline/panel-1,000-ops',
          'undo-timeline/undo-timeline/root-parent',
          'undo-timeline/undo-timeline/stale',
          'undo-timeline/undo-timeline/no-runner',
          'bookmarks/bookmarks/preview',
          'bookmarks/bookmarks/panel',
          'bookmarks/bookmarks/empty',
          'bookmarks/bookmarks/stale',
          'notifications/bell/no-badge',
          'notifications/bell/warning-badge',
          'notifications/bell/error-badge',
          'notifications/bell/callout',
          'notifications/bell/pinned',
          'notifications/list/filled',
          'notifications/list/folded',
          'notifications/list/repeated',
          'notifications/list/with-names',
          'notifications/list/many-names',
          'notifications/list/empty',
        ]),
      );
      expect(catalogueUseCasePaths, paths.toSet());
    },
  );

  for (final path in paths) {
    for (final ZsTheme theme in ZsTheme.values) {
      testWidgets('$path builds in ${theme.name}', (tester) async {
        useCatalogueWindow(tester);
        await tester.pumpWidget(catalogueAt('/?path=$path&appearance={theme:${theme.name}}'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(canvasOf(theme), findsWidgets, reason: 'the use case shows under the Appearance addon');
        if (path.startsWith('graph/')) {
          expect(find.byType(ZsCanvas), findsOneWidget, reason: 'the window canvas behind the viewport');
        }
      });
    }

    testWidgets('$path builds with every system flag and the inactive window', (tester) async {
      useCatalogueWindow(tester);
      await tester.pumpWidget(
        catalogueAt(
          '/?path=$path&appearance={accent:green,contrast:true,reduceMotion:true,reduceTransparency:true,'
          'inactive:true}',
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  test('the fakes\' layouts carry an operation, so the search asks counts and lookups', () {
    for (final stacks in <bool>[false, true]) {
      final RecordedGraphLayout layout = requestedLayout(
        'design-default',
        GraphRequest(
          revset: 'all()',
          prioritize: FakeGraphSource.defaults.logGraphPrioritize,
          shortPrefixes: FakeGraphSource.defaults.shortPrefixes,
          anchors: const <String>[],
          utcOffsetMin: 0,
          stacks: stacks,
        ),
      );
      expect(layout.operationId, catalogueOperationId, reason: 'stacks: $stacks');
    }
  });

  testWidgets('controls/split-divider/interactive drags side by side, its maximum above its minimum', (tester) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=controls/split-divider/interactive'));
    await tester.pump();
    final Finder divider = find.byType(ZsSplitDivider);
    final ZsSplitDivider before = tester.widget(divider);
    expect(before.axis, Axis.horizontal);
    expect(before.max, greaterThan(before.min));
    await tester.drag(divider, const Offset(60, 0));
    await tester.pump();
    expect(tester.widget<ZsSplitDivider>(divider).value, greaterThan(before.value));
    // Past the double-click window the divider's reset listens for.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('notifications/list/with-names: the name of the first changed bookmark is a link', (tester) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=notifications/list/with-names'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsIdentifier('notification-0-link-0'), findsOneWidget);
  });

  testWidgets('graph/viewport/recording paints edges (Story 10.4)', (tester) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=graph/viewport/recording&appearance={theme:night}'));
    await tester.pump();
    expect(
      tester.allRenderObjects.whereType<RenderGraphViewport>().single,
      paints..path(color: GraphTheme.night.edge, strokeWidth: 1.5),
    );
  });

  testWidgets('graph/viewport/scale at 50k paints its edges once the isolate has routed them (Story 10.4)', (
    tester,
  ) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=graph/viewport/scale&appearance={theme:night}&knobs={nodes:50k}'));
    await tester.pump();
    PaintPattern edges() => paints..path(color: GraphTheme.night.edge, strokeWidth: 1.5);
    RenderGraphViewport render() => tester.allRenderObjects.whereType<RenderGraphViewport>().single;
    bool painted() {
      try {
        expect(render(), edges());
        return true;
      } on TestFailure {
        return false;
      }
    }

    expect(painted(), isFalse, reason: 'no edge before the route completes');
    // Real time for Isolate.run, then pumps to deliver its result and repaint.
    for (var i = 0; i < 300 && !painted(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      await tester.pump();
    }
    expect(render(), edges());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'graph/viewport/view-model keeps its model across knob changes: a stale cause stands over the layout; a re-open '
    'starts afresh',
    (tester) async {
      useCatalogueWindow(tester);
      const route = '/?path=graph/viewport/view-model&appearance={theme:night}';
      await tester.pumpWidget(catalogueAt(route));
      await tester.pump();
      await tester.pump();
      final Finder graphCards = find.byType(GraphCard);
      final Finder staleNotice = find.byType(StaleNotice);
      final Finder graphView = find.byType(GraphView);
      expect(graphCards, findsWidgets, reason: 'the first layout landed');
      expect(staleNotice, findsNothing);
      final GraphViewModel model = tester.widget<GraphView>(graphView).model;

      // What the knob panel does on a pick: the route's query changes, so Widgetbook rebuilds the use case afresh.
      WidgetbookState.of(
        tester.element(graphView),
      ).updateQueryField(group: 'knobs', field: 'stale cause', value: 'stale');
      await tester.pump();
      await tester.pump();
      expect(staleNotice, findsOneWidget);
      expect(graphCards, findsWidgets, reason: 'the notice stands over the last layout');
      final GraphView viewAfterKnob = tester.widget<GraphView>(graphView);
      expect(viewAfterKnob.model, same(model), reason: 'the knob kept the model');

      tester.widget<ZanshinCatalogue>(find.byType(ZanshinCatalogue)).model.open(route);
      await tester.pump();
      await tester.pump();
      final GraphView viewAfterReopen = tester.widget<GraphView>(graphView);
      expect(
        viewAfterReopen.model,
        isNot(same(model)),
        reason: 'a re-open of the route shown starts afresh',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'graph/floating-shell/controls at 1440: VIEW shows the search, the count, separators and View options; ACTION '
    'shows New change',
    (tester) async {
      useCatalogueWindow(tester);
      await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&appearance={theme:night}'));
      await tester.pump();
      await tester.pump();
      final Finder view = find.byType(GraphViewControls);
      expect(find.descendant(of: view, matching: find.byType(GraphSearchField)), findsOneWidget);
      expect(find.descendant(of: view, matching: find.byType(GraphCount)), findsOneWidget);
      expect(find.descendant(of: view, matching: find.byType(ZsIslandSeparator)), findsNWidgets(2));
      expect(find.descendant(of: view, matching: find.byType(GraphViewOptionsButton)), findsOneWidget);
      expect(find.descendant(of: find.byType(NewChangeButton), matching: find.text('New change')), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The parent link's content fetch is in flight on the fake's latency: let it finish after the tree is gone.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets(
    'graph/floating-shell/controls opens with a mutable change selected: the inspector at top 68 with its header, '
    'title, meta, action row and files (Story 10.8)',
    (tester) async {
      useCatalogueWindow(tester);
      await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&appearance={theme:night}'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final Finder inspector = find.byType(GraphInspector);
      expect(inspector, findsOneWidget);
      final GraphViewModel model = tester.widget<GraphView>(find.byType(GraphView)).model;
      expect(model.selected, isNotNull);
      final Finder island = find.descendant(of: inspector, matching: find.byType(ZsIsland)).first;
      final Rect shell = tester.getRect(find.byType(FloatingShell));
      // The use case scales the window into the catalogue's frame: compare in the shell's own coordinates.
      final double scale = shell.width / 1440;
      expect((tester.getRect(island).top - shell.top) / scale, moreOrLessEquals(68, epsilon: 0.5));
      Finder within(String identifier) => find.descendant(
        of: inspector,
        matching: find.byWidgetPredicate((w) => w is ZsButton && w.identifier == identifier),
      );
      expect(within('inspector-edit'), findsOneWidget);
      expect(
        find.descendant(
          of: inspector,
          matching: find.byWidgetPredicate((w) => w is ZsSplitButton && w.identifier == 'inspector-squash-button'),
        ),
        findsOneWidget,
      );
      expect(within('inspector-abandon'), findsOneWidget);
      expect(find.descendant(of: inspector, matching: find.byKey(const ValueKey<String>('inspector-meta'))), findsOne);
      expect(find.byWidgetPredicate((w) => w is ZsResizeEdge && w.identifier == 'inspector-edge'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('graph/floating-shell/controls: Save in the squash form runs the squash and closes the form', (
    tester,
  ) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&appearance={theme:night}'));
    await tester.pumpAndSettle();
    final GraphInspector inspector = tester.widget(find.byType(GraphInspector));
    final String key = inspector.model.graph.selected!;
    unawaited(inspector.model.squash(key));
    await tester.pumpAndSettle();
    expect(inspector.model.squashShows(key), isTrue);

    await tester.tap(find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'inspector-save'));
    await tester.pumpAndSettle();
    expect(inspector.model.squashShows(key), isFalse);
    expect(inspector.model.graph.undoable?.action, isA<GraphSquash>());
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets("graph/floating-shell/controls: the inspector's meta line shows a Missing parent as not in the shown "
      'graph, as jj show names it', (tester) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&appearance={theme:night}'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // design-default's oldest change: its parent ttnlkwrs (change id rtmswzvk) is only in design-all.
    tester.widget<GraphView>(find.byType(GraphView)).model.select('wqnwkozp');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final Finder parent = find.byKey(const ValueKey<String>('inspector-parent-0'));
    expect(tester.widget<ZsChangeIdText>(parent).changeId.short(), 'rtmswzvk');
    expect(
      tester.widget<ZsTooltip>(find.ancestor(of: parent, matching: find.byType(ZsTooltip)).first).message,
      'Parent rtmswzvk is not in the shown graph',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph/floating-shell/controls keeps its model across a window width change', (tester) async {
    useCatalogueWindow(tester);
    await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&appearance={theme:night}'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final Finder graphView = find.byType(GraphView);
    final GraphViewModel model = tester.widget<GraphView>(graphView).model;

    WidgetbookState.of(tester.element(graphView))
        .updateQueryField(group: 'knobs', field: 'window width', value: '1400');
    await tester.pump();
    await tester.pump();
    final GraphView viewAfterKnob = tester.widget<GraphView>(graphView);
    expect(viewAfterKnob.model, same(model), reason: 'the knob kept the model');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph/floating-shell/controls lays out without an overflow at a window width of 1000', (tester) async {
    useCatalogueWindow(tester);
    // Between the 980 and 1040 window-width steps the VIEW island gets less room than the search field's 250 px input.
    await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&knobs={window width:1000}'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (String name, double width) in <(String, double)>[
    ('its default width', 460),
    ('900, files beside', 900),
  ]) {
    testWidgets('graph/floating-shell/controls, the inspector at $name: Tab goes through it as on screen, then to its '
        'edge, then to the @ pill; also for a change selected again and an inspector opened again', (tester) async {
      useCatalogueWindow(tester);
      await tester.pumpWidget(catalogueAt('/?path=graph/floating-shell/controls&appearance={theme:night}'));
      await tester.pumpAndSettle();
      final FloatingShell shell = tester.widget(find.byType(FloatingShell));
      shell.controller.inspectorWidth = width;
      await tester.pumpAndSettle();
      final Rect window = tester.getRect(find.byType(FloatingShell));
      final pointer = TestPointer(9, PointerDeviceKind.mouse, 9)..hover(window.centerLeft + const Offset(150, 0));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 2000)));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(AtPill), findsOneWidget);

      const stops = <String?>[
        'inspector-commit-id',
        'inspector-close',
        'inspector-title',
        'inspector-parent-0-menu',
        'inspector-edit',
        'inspector-squash-button',
        'inspector-squash-button-more',
        'inspector-abandon',
        'inspector-select-all',
        'inspector-file-masks',
        'inspector-file-list',
        // The list of files.
        null,
        'inspector-file-check',
        'inspector-file-check',
        'inspector-file-check',
        'inspector-file-check',
        'inspector-split',
        'inspector-diff-layout',
        'inspector-viewed',
        'inspector-diff-options',
        // The code.
        null,
        'inspector-unchanged-show',
        'inspector-unchanged-down',
        'inspector-unchanged-up',
        'inspector-unchanged-all',
        'inspector-unchanged-down',
        'inspector-unchanged-all',
        'inspector-edge',
        'graph.at-pill',
      ];
      await expectTabWalk(tester, 'inspector-change-id', stops);

      final GraphViewModel model = tester.widget<GraphView>(find.byType(GraphView)).model;
      final String? selected = model.selected;
      for (final other in <String?>['wqnwkozp', null]) {
        model.select(other);
        await tester.pumpAndSettle();
        expect(find.byType(GraphInspector), other == null ? findsNothing : findsOneWidget);
        model.select(selected);
        await tester.pumpAndSettle();
        await expectTabWalk(tester, 'inspector-change-id', stops);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  for (final (String state, String title, List<String> buttons) in const <(String, String, List<String>)>[
    ('failed-clone', 'Clone failed', <String>['OK']),
    ('broken-config-file', 'Could not open zanshin', <String>['Cancel', 'Open config file']),
  ]) {
    testWidgets("projects/projects-window/$state shows the failure's dialog with ${buttons.join(' and ')}", (
      tester,
    ) async {
      useCatalogueWindow(tester);
      await tester.pumpWidget(catalogueAt('/?path=projects/projects-window/$state'));
      final Finder failure = find.byWidgetPredicate(
        (widget) => widget is ZsConfirmDialog && widget.identifier == 'projects-failure',
      );
      // Real time for the files of the load and the clone, then pumps to show their result, with a duration so the
      // session's wait for a turn of the event loop ends.
      for (var i = 0; i < 200 && failure.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(Duration.zero);
      }
      expect(find.descendant(of: failure, matching: find.text(title)), findsOneWidget);
      expect(
        tester
            .widgetList<ZsButton>(find.descendant(of: failure, matching: find.byType(ZsButton)))
            .map((button) => button.label),
        buttons,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final (String path, Type loaded) in <(String, Type)>[
    ('graph/inspector/narrow', GraphInspector),
    ('undo-timeline/undo-timeline/panel', PinnedPanel),
    ('projects/projects-window/tree', ProjectsWindow),
  ]) {
    testWidgets('$path leaves its placeholder once its model has loaded', (tester) async {
      useCatalogueWindow(tester);
      await tester.pumpWidget(catalogueAt('/?path=$path'));
      final Finder content = find.byType(loaded);
      // Real time for the file reads of the load, then pumps to show their result.
      for (var i = 0; i < 100 && content.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(content, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      // graph/inspector/narrow's parent link fetch may still be in flight on the fake's latency: let it finish.
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  }

  // Last, because it loads the app's fonts for the rest of the file: the test font is wider than the dialog.
  for (final (String state, String text) in const <(String, String)>[
    ('new-files', 'New in @'),
    ('committed-file-checked', 'Ignore and stop tracking'),
    ('several-hundred-files', '312 of 312'),
    ('refused', "'build/out.log' is not ignored."),
  ]) {
    testWidgets('graph/ignore-dialog/$state shows "$text"', (tester) async {
      await loadAppFonts(tester);
      useCatalogueWindow(tester);
      await tester.pumpWidget(catalogueAt('/?path=graph/ignore-dialog/$state'));
      await tester.pumpAndSettle();
      expect(find.textContaining(text, findRichText: true), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
