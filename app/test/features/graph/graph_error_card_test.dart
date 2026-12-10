// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_at_pill.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_graph_search_source.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

const _userPath = '/Users/me/.config/jj/config.toml';

/// The graph over a scripted source, with the app's window actions recorded.
class _Rig {
  _Rig(this.tester, {GraphShownView view = GraphShownView.defaultSearch, String query = 'all()'})
    : store = MemoryGraphSearchStore(view: view),
      _settings = ValueNotifier<AppSettings>(
        AppSettings(
          graph: GraphSettings(
            revsetConfigs: <RevsetConfiguration>[
              RevsetConfiguration(
                id: 'own',
                name: 'Own',
                rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.revset, value: query)],
              ),
            ],
          ),
        ),
      );

  final WidgetTester tester;
  final source = ScriptedGraphSource();
  final windows = FakeWindowActions();
  final model = GraphViewModel();

  /// Holds the shown view.
  final MemoryGraphSearchStore store;
  final ValueNotifier<AppSettings> _settings;

  /// The graph's search, whose configuration `own` is the query.
  late final search = GraphSearchController(
    model: model,
    source: FakeGraphSearchSource(),
    store: store,
    settings: _settings,
  );
  EdgeInsets insets = EdgeInsets.zero;

  GraphCardController get cards => tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;

  Finder cardOf(String key) => find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key);

  /// [extra] floats at the bottom, above the graph.
  Future<void> pump({Size size = const Size(1000, 700), ZsTheme theme = ZsTheme.night, Widget? extra}) async {
    useShellWindow(tester, size);
    model.init(source, clock: () => DateTime.utc(2026, 12, 6, 12), revset: search.revset);
    await tester.pumpWidget(
      shellHost(
        // The focus scope of a window's route, from which Tab starts.
        FocusScope(
          autofocus: true,
          child: AppWindowActionsScope(
            actions: windows,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                GraphView(model: model, insets: insets, search: search),
                if (extra != null) Align(alignment: Alignment.bottomCenter, child: extra),
              ],
            ),
          ),
        ),
        appearance: ZsAppearance(theme: theme),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// The next load answers [error].
  Future<void> fail(ZanshinFfiException error) async {
    source.respond = (_) => throw error;
    await reload();
  }

  Future<void> reload() async {
    source.emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pumpAndSettle();
  }

  /// Unmounts the view before the model goes: its minute timer must not outlive the test.
  Future<void> finish() async {
    await tester.pumpWidget(const SizedBox());
    search.dispose();
    _settings.dispose();
    model.dispose();
  }
}

void main() {
  setUpIconRegistry();

  testWidgets('a broken template: title, sentence, marked text, reason, hint, path and the buttons, top to bottom', (
    tester,
  ) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _broken();
    await rig.pump();

    final parts = <Finder>[
      _text('A setting in your jj config is broken'),
      _text(
        "jj can't read templates.op_summary, so it refuses every command in this repository. Your changes are safe.",
      ),
      _text('description.frst_line()'),
      _text("Method `frst_line` doesn't exist for type `String`"),
      _text('Did you mean `first_line`?'),
      _text(_userPath),
      _open,
    ];
    final tops = <double>[for (final Finder part in parts) tester.getTopLeft(part).dy];
    expect(tops, [...tops]..sort(), reason: 'top to bottom');
    expect(tester.getTopLeft(_retry).dx, lessThan(tester.getTopLeft(_open).dx), reason: 'Retry stands left');

    final Color error = ZsColors.of(tester.element(_card)).error;
    TextStyle? faulty;
    tester.widget<RichText>(parts[2]).text.visitChildren((span) {
      if (span is TextSpan && span.text == 'frst_line') {
        faulty = span.style;
      }
      return true;
    });
    expect((faulty?.color, faulty?.decorationStyle), (error, TextDecorationStyle.wavy));
    expect(
      find.descendant(
        of: _card,
        matching: find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.alert && w.color == error),
      ),
      findsOneWidget,
    );
    await rig.finish();
  });

  for (final (ConfigScope scope, SettingsTarget target) in <(ConfigScope, SettingsTarget)>[
    (ConfigScope.user, SettingsTarget.userConfigFile),
    (ConfigScope.repo, SettingsTarget.projectConfigFile),
  ]) {
    testWidgets("Open config file leads to the ${scope.name} file's page", (tester) async {
      final rig = _Rig(tester);
      rig.source.respond = (_) => throw _broken(scope: scope);
      await rig.pump();

      await tester.tap(_open);
      expect(rig.windows.settings, <SettingsTarget?>[target]);
      await rig.finish();
    });
  }

  testWidgets('a file Zanshin does not edit: its path and only Retry, which loads again', (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _broken(scope: null, path: '/Users/me/.config/jj/conf.d/x.toml');
    await rig.pump();

    expect(_text('/Users/me/.config/jj/conf.d/x.toml'), findsOneWidget);
    expect(_open, findsNothing);
    rig.source.respond = (_) => keysLayout(<String>['a', 'b'], at: 'a');
    await tester.tap(_retry);
    await tester.pumpAndSettle();
    expect(_card, findsNothing);
    expect(rig.cardOf('a'), findsOneWidget);
    await rig.finish();
  });

  for (final (ConfigScope scope, SettingsTarget target) in <(ConfigScope, SettingsTarget)>[
    (ConfigScope.user, SettingsTarget.userConfigFile),
    (ConfigScope.repo, SettingsTarget.projectConfigFile),
  ]) {
    testWidgets("a broken ${scope.name} file: title, sentence, jj's message, path and the buttons, top to bottom; the "
        'button leads to it', (tester) async {
      final rig = _Rig(tester);
      rig.source.respond = (_) => throw _brokenFile(scope: scope);
      await rig.pump();

      final parts = <Finder>[
        _text('A jj config file is broken'),
        _text("jj can't read this file, so it refuses every command in this repository. Your changes are safe."),
        _text('Configuration cannot be parsed as TOML document\nCaused by: TOML parse error at line 1, column 6'),
        _text('  |\n1 | [user\n  |      ^'),
        // Without the line break at its end, which would show as an empty line.
        find.descendant(of: _card, matching: find.text('unclosed table, expected `]`')),
        find.descendant(of: _card, matching: find.text(_userPath)),
        _open,
      ];
      final tops = <double>[for (final Finder part in parts) tester.getTopLeft(part).dy];
      expect(tops, [...tops]..sort(), reason: 'top to bottom');
      expect(tester.getTopLeft(_retry).dx, lessThan(tester.getTopLeft(_open).dx), reason: 'Retry stands left');
      final ZsButton open = tester.widget<ZsButton>(find.ancestor(of: _open, matching: find.byType(ZsButton)));
      expect(open.variant, ZsButtonVariant.primary);

      await tester.tap(_open);
      expect(rig.windows.settings, <SettingsTarget?>[target]);
      await rig.finish();
    });
  }

  testWidgets('a broken file Zanshin does not edit: its path and only Retry', (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _brokenFile(scope: null);
    await rig.pump();

    expect(_text('A jj config file is broken'), findsOneWidget);
    expect(find.descendant(of: _card, matching: find.text(_userPath)), findsOneWidget);
    expect((_open.evaluate().length, _retry.evaluate().length), (0, 1));
    await rig.finish();
  });

  testWidgets("a broken alias is a broken template: the template's title and sentence", (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _broken(setting: 'template-aliases.f(x)');
    await rig.pump();

    expect(_text('A setting in your jj config is broken'), findsOneWidget);
    expect(_text("jj can't read template-aliases.f(x), so it refuses every command"), findsOneWidget);
    await rig.finish();
  });

  testWidgets("a template setting that is no string shows jj's message in place of the template", (tester) async {
    final rig = _Rig(tester);
    const message = 'Invalid type or value for templates.op_summary';
    rig.source.respond = (_) => throw const ZanshinFfiException.withReport(
      'jj.config_error',
      message,
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Check the config file: $_userPath'],
      configFault: ConfigFault(setting: 'templates.op_summary', path: _userPath, scope: ConfigScope.user),
    );
    await rig.pump();

    expect(_text('A setting in your jj config is broken'), findsOneWidget);
    expect(_text(message), findsOneWidget);
    expect(_open, findsOneWidget);
    await rig.finish();
  });

  testWidgets("another failure: the general title, jj's message, its hints and only Retry", (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw const ZanshinFfiException.withReport(
      'jj.io_error',
      'No space left on device',
      precondition: null,
      warnings: <ZanshinWarning>[],
      hints: <String>['Free some space.'],
    );
    await rig.pump();

    expect(find.text('The graph could not be loaded'), findsOneWidget);
    expect(_text('No space left on device'), findsOneWidget);
    expect(_text('Free some space.'), findsOneWidget);
    expect(_text('jj config is broken'), findsNothing);
    expect(_open, findsNothing);
    expect(_retry, findsOneWidget);

    // An error without a message shows its code.
    await rig.fail(const ZanshinFfiException('ffi.unknown'));
    expect(_text('ffi.unknown'), findsOneWidget);
    await rig.finish();
  });

  for (final (String fails, String revset, String code, RevsetErrorKind kind, String message, List<String> shown)
      in const <(String, String, String, RevsetErrorKind, String, List<String>)>[
        (
          'does not parse',
          'gone(',
          'jj.revset_parse_error',
          RevsetErrorKind.syntaxError,
          _pest,
          <String>[' --> 1:6', '  |\n1 | gone(\n  |      ^---\n  |', '  = expected <argument>'],
        ),
        (
          'names a missing revision',
          'gone',
          'jj.revset_resolution_error',
          RevsetErrorKind.noSuchRevision,
          "Revision `gone` doesn't exist",
          <String>["Revision `gone` doesn't exist"],
        ),
        (
          'fails on evaluation',
          'exactly(none(), 1)',
          'jj.revset_resolution_error',
          RevsetErrorKind.other,
          'The revset has fewer than the expected 1 revisions (got 0)',
          <String>['The revset has fewer than the expected 1 revisions (got 0)'],
        ),
      ]) {
    testWidgets("jj's own log revset that $fails gets the card; a search that does gets its own while there is no "
        'graph, and none over one', (tester) async {
      final rig = _Rig(tester, query: revset);
      GraphLayout failing(GraphRequest request) => throw ZanshinFfiException.withReport(
        code,
        message,
        precondition: null,
        warnings: const <ZanshinWarning>[],
        revsetError: RevsetErrorDetail(
          kind: kind,
          span: null,
          symbol: null,
          candidates: const <String>[],
        ),
        configFault: const ConfigFault(setting: 'revsets.log', path: _userPath, scope: ConfigScope.user),
      );
      rig.source.respond = failing;
      await rig.pump();
      expect(_text('The graph could not be loaded'), findsOneWidget);
      for (final part in shown) {
        expect(find.descendant(of: _card, matching: find.text(part)), findsOneWidget);
      }
      expect((_retry.evaluate().length, _open.evaluate().length), (1, 1));

      // A search with the text of `revsets.log` brings the setting too, which is not what failed.
      rig.search.showConfig('own');
      await tester.pumpAndSettle();
      final parts = <Finder>[
        _text('This search fails'),
        find.descendant(of: _card, matching: find.text(revset)),
        for (final part in shown) find.descendant(of: _card, matching: find.text(part)),
        _edit,
      ];
      final tops = <double>[for (final Finder part in parts) tester.getTopLeft(part).dy];
      expect(tops, [...tops]..sort(), reason: 'top to bottom');
      expect(tester.getTopLeft(_all).dx, lessThan(tester.getTopLeft(_edit).dx), reason: 'all() stands left');
      expect(tester.widget<ZsButton>(_edit).variant, ZsButtonVariant.primary);
      expect((_retry.evaluate().length, _open.evaluate().length), (0, 0));
      expect(_text('revsets.log'), findsNothing);
      expect(_text(_userPath), findsNothing);

      rig.source.respond = (request) =>
          request.revset == 'all()' ? keysLayout(<String>['a', 'b'], at: 'a') : failing(request);
      await tester.tap(_all);
      await tester.pumpAndSettle();
      expect(_card, findsNothing);
      expect(rig.cardOf('a'), findsOneWidget);
      expect((rig.search.view, rig.store.loadView()), (const GraphAllView(), const GraphConfigView('own')));

      rig.search.showConfig('own');
      await tester.pumpAndSettle();
      expect(_card, findsNothing);
      expect(rig.cardOf('a'), findsOneWidget);
      expect(rig.model.revsetError, isNotNull);
      await rig.finish();
    });
  }

  testWidgets("VoiceOver is given the failing search's title, reason and text; Tab reaches its buttons", (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final rig = _Rig(tester, view: const GraphConfigView('own'), query: 'gone(');
    rig.source.respond = (_) => throw _unparsed(_pest);
    await rig.pump();

    expect(_spoken(tester), <String>[
      'This search fails. Expected <argument>.',
      // The scroll area's name.
      'This search fails',
      'gone(',
      'See the docs.',
      'all()',
      'Edit search',
    ]);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.windows.configurations, 1);
    await rig.finish();
    handle.dispose();
  });

  testWidgets('↩ on a focused Retry opens the config file, the gold button', (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _broken();
    await rig.pump();
    await tabTo(tester, 'graph.retry');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(rig.windows.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
    await rig.finish();
  });

  testWidgets('↩ on a focused all() leads to the search, the gold button', (tester) async {
    final rig = _Rig(tester, view: const GraphConfigView('own'), query: 'gone(');
    rig.source.respond = (_) => throw _unparsed(_pest);
    await rig.pump();
    await tabTo(tester, 'graph.show-all');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(rig.windows.configurations, 1);
    expect(rig.search.view, const GraphConfigView('own'), reason: 'all() did not run');
    await rig.finish();
  });

  testWidgets('without a gold button ↩ on a focused Retry loads again', (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _broken(scope: null, path: '/Users/me/.config/jj/conf.d/x.toml');
    await rig.pump();
    await tabTo(tester, 'graph.retry');
    rig.source.respond = (_) => keysLayout(<String>['a', 'b'], at: 'a');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_card, findsNothing);
    await rig.finish();
  });

  testWidgets('another setting at fault: the general title, the setting, its file and Open config file', (
    tester,
  ) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw const ZanshinFfiException.withReport(
      'jj.config_error',
      'Invalid type or value for revsets.log',
      precondition: null,
      warnings: <ZanshinWarning>[],
      configFault: ConfigFault(setting: 'revsets.log', path: _userPath, scope: ConfigScope.user),
    );
    await rig.pump();

    expect(find.text('The graph could not be loaded'), findsOneWidget);
    expect(_text("jj can't use the setting revsets.log."), findsOneWidget);
    expect(_text(_userPath), findsOneWidget);
    expect(_open, findsOneWidget);
    await rig.finish();
  });

  testWidgets('the old graph stays behind the card, dimmed, and takes neither pointer nor keys until a load lands', (
    tester,
  ) async {
    final rig = _Rig(tester);
    await rig.pump();
    final Finder old = rig.cardOf('c');
    final Offset at = tester.getCenter(old);
    final FocusNode graph = tester
        .widget<Focus>(find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'graph'))
        .focusNode!;
    double opacity() => tester
        .widgetList<Opacity>(find.ancestor(of: find.byType(GraphCanvas), matching: find.byType(Opacity)))
        .fold(1, (all, each) => all * each.opacity);
    Future<void> click() async {
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pump(graphDoubleClickWindow);
      await tester.pumpAndSettle();
    }

    graph.requestFocus();
    await tester.pump();
    await rig.fail(_broken());

    expect(old, findsOneWidget);
    expect(opacity(), ZsMetrics.of(tester.element(_card)).disabledOpacity);
    expect(graph.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await click();
    // A card right under the error card: a press on the card reaches no graph card either.
    await tester.tapAt(tester.getTopLeft(_card) + const Offset(30, 8));
    await tester.pump(graphDoubleClickWindow);
    expect((rig.model.selected, rig.cards.menuOpen.value, graph.hasFocus), (null, null, false));
    expect(rig.model.actionsEnabled, isFalse);

    rig.source.respond = (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a');
    await rig.reload();
    expect((_card.evaluate().length, opacity()), (0, 1));
    expect(rig.model.actionsEnabled, isTrue);
    await click();
    expect(rig.model.selected, 'c');
    await rig.finish();
  });

  testWidgets('a click still waiting for its double click selects nothing once the load failed', (tester) async {
    final rig = _Rig(tester);
    await rig.pump();
    await tester.tap(rig.cardOf('c'), kind: PointerDeviceKind.mouse);
    rig.source
      ..respond = ((_) => throw _broken())
      ..emit(const OpHeadsChangedEvent(0, <String>[]));
    await tester.pump();
    await tester.pump();
    expect((rig.model.error?.code, rig.model.selected), ('jj.config_error', null));
    await tester.pump(graphDoubleClickWindow * 2);
    expect(rig.model.selected, isNull);
    await rig.finish();
  });

  testWidgets('the @ pill, which scrolls the old graph, goes while the failed load stands', (tester) async {
    final rig = _Rig(tester);
    await rig.pump(extra: GraphAtPill(model: rig.model));
    final Finder pill = find.text('Working copy');
    rig.model.setWorkingCopyDirection(GraphDirection.down);
    await tester.pumpAndSettle();
    expect(pill, findsOneWidget);

    await rig.fail(_broken());
    expect(pill, findsNothing);

    rig.source.respond = (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a');
    await rig.reload();
    rig.model.setWorkingCopyDirection(GraphDirection.down);
    await tester.pumpAndSettle();
    expect(pill, findsOneWidget);
    await rig.finish();
  });

  testWidgets('a failing load closes an open card menu and the peek, and no hover opens it again', (tester) async {
    final rig = _Rig(tester);
    await rig.pump();
    final Offset at = tester.getCenter(rig.cardOf('b'));
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(at + const Offset(1, 0));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(GraphPeek), findsOneWidget);
    await rig.fail(_broken());
    expect(find.byType(GraphPeek), findsNothing);
    await mouse.moveTo(at + const Offset(2, 0));
    await tester.pump(const Duration(seconds: 1));
    expect(rig.cards.hovered.value, isNull);

    rig.source.respond = (_) => keysLayout(<String>['a', 'b', 'c'], at: 'a');
    await rig.reload();
    rig.cards.openMenu('a', tester.getRect(rig.cardOf('a')));
    await tester.pumpAndSettle();
    final Finder menu = find.bySemanticsIdentifier('card-menu');
    expect(menu, findsWidgets);
    await rig.fail(_broken());
    expect(menu, findsNothing);
    await rig.finish();
  });

  for (final theme in <ZsTheme>[ZsTheme.paper, ZsTheme.night]) {
    testWidgets('880 × 560 in ${theme.name}: the card stays in the visible graph and scrolls a long message', (
      tester,
    ) async {
      // The shell's insets at its smallest window with the inspector open.
      final rig = _Rig(tester)..insets = const EdgeInsets.fromLTRB(76, 60, 484, 12);
      final String long = List<String>.filled(60, 'and a reason that goes on').join(' ');
      rig.source.respond = (_) => throw _broken(reason: long);
      await rig.pump(size: const Size(880, 560), theme: theme);

      const visible = Rect.fromLTRB(76, 60, 880 - 484, 560 - 12);
      final Rect card = tester.getRect(_card);
      expect(visible.expandToInclude(card), visible);
      for (final button in <Finder>[_retry, _open]) {
        expect(card.expandToInclude(tester.getRect(button)), card, reason: 'the buttons do not scroll away');
      }
      final Finder path = _text(_userPath);
      final Finder area = find.descendant(of: _card, matching: find.byType(ZsScrollArea));
      expect(tester.getRect(path).top, greaterThan(tester.getRect(area).bottom), reason: 'below the fold');
      await tester.drag(area, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(tester.getRect(path).bottom, lessThanOrEqualTo(tester.getRect(area).bottom));
      await rig.finish();
    });
  }

  testWidgets('at most 460 wide, in the middle of the visible graph', (tester) async {
    final rig = _Rig(tester)..insets = const EdgeInsets.only(left: 100, top: 60);
    rig.source.respond = (_) => throw _broken(after: ' ++ description' * 20);
    await rig.pump();

    final Rect card = tester.getRect(_card);
    expect(card.width, 460);
    expect(card.center, within(distance: 1, from: const Rect.fromLTRB(100, 60, 1000, 700).center));
    await rig.finish();
  });

  testWidgets('VoiceOver is given the title and the reason; Tab reaches each button, Space presses it', (tester) async {
    final rig = _Rig(tester);
    await rig.pump();
    await rig.fail(_broken());

    expect(
      tester.getSemantics(_card),
      isSemantics(
        isLiveRegion: true,
        label: "A setting in your jj config is broken. Method `frst_line` doesn't exist for type `String`",
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rig.windows.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
    final int requests = rig.source.requests.length;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(rig.source.requests, hasLength(requests + 1));
    await rig.finish();
  });

  testWidgets(
    "VoiceOver hears the reason of a diagram once, in words; the setting's sentence, the hints and the path are "
    'texts of their own',
    (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final rig = _Rig(tester);
      rig.source.respond = (_) => throw _unparsed('Failed to parse revset: Syntax error\nCaused by: $_pest');
      await rig.pump();

      expect(_spoken(tester), <String>[
        'The graph could not be loaded. Failed to parse revset: Syntax error. Expected <argument>.',
        // The scroll area's name.
        'The graph could not be loaded',
        "jj can't use the setting revsets.log.",
        'See the docs.',
        _userPath,
        'Retry',
        'Open config file',
      ]);

      await rig.fail(_broken());
      expect(_spoken(tester), <String>[
        "A setting in your jj config is broken. Method `frst_line` doesn't exist for type `String`",
        'A setting in your jj config is broken',
        "jj can't read templates.op_summary, so it refuses every command in this repository. Your changes are safe.",
        'Did you mean `first_line`?',
        _userPath,
        'Retry',
        'Open config file',
      ]);
      await rig.finish();
      handle.dispose();
    },
  );

  testWidgets(
    'a diagram wider than the card keeps its lines and opens on the marker, on the first frame; its words wrap',
    (
      tester,
    ) async {
      final rig = _Rig(tester);
      final String words = List<String>.filled(30, 'expected').join(' ');
      rig.source.respond = (_) => throw _unparsed(
        ' --> 1:109\n${_drawn(_long, 'nope(x)', ' & all()')}\n  = $words',
        hints: <String>[words],
      );
      double? atFirst;
      void look(_) {
        if (_sideways.evaluate().isEmpty) {
          tester.binding.addPostFrameCallback(look);
        } else {
          atFirst = tester.state<ScrollableState>(_sideways).position.pixels;
        }
      }

      tester.binding.addPostFrameCallback(look);
      await rig.pump();

      for (final box in <Finder>[_card, _diagram]) {
        expectMarkerUnder(tester, box: box, marker: '^-----^', faulty: 'nope(x)');
      }
      final ScrollPosition position = tester.state<ScrollableState>(_sideways).position;
      expect(position.pixels, greaterThan(0));
      expect(atFirst, position.pixels, reason: 'on the first frame');
      final double line = tester.getSize(_text(' --> 1:109')).height;
      expect(tester.getSize(_text('^-----^')).height, moreOrLessEquals(line * 4, epsilon: 1), reason: 'four lines');
      for (final wraps in <Finder>[_text('  = $words'), find.descendant(of: _card, matching: find.text(words))]) {
        expect(tester.getSize(wraps).height, greaterThan(line * 2), reason: 'wraps');
        expect(find.ancestor(of: wraps, matching: _sideways), findsNothing);
      }

      await tester.drag(_diagram, const Offset(2000, 0));
      await tester.pumpAndSettle();
      expect(position.pixels, 0, reason: 'it scrolls sideways');
      await rig.finish();
    },
  );

  testWidgets('a diagram that scrolls is a Tab stop with a name for VoiceOver; its lines stay silent', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _unparsed(' --> 1:109\n${_drawn(_long, 'nope(x)', '')}\n  = Unknown function');
    await rig.pump();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(tester.getSemantics(_diagram), isSemantics(label: 'Diagram', isFocusable: true, isFocused: true));
    expect(_spoken(tester), <String>[
      'The graph could not be loaded. Unknown function.',
      'The graph could not be loaded',
      "jj can't use the setting revsets.log.",
      'Diagram',
      'See the docs.',
      _userPath,
      'Retry',
      'Open config file',
    ]);
    await rig.finish();
    handle.dispose();
  });

  testWidgets('a marker that fits the card shows whole, up to the full width', (tester) async {
    final rig = _Rig(tester);
    final String first = _drawn(_long, 'nope(x)', '');
    rig.source.respond = (_) => throw _unparsed(first);
    await rig.pump();
    final double glyph = tester.getSize(_text('^-----^')).width / '1 | ${_long}nope(x)'.length;
    final int fits = tester.getSize(_diagram).width ~/ glyph;

    for (final length in <int>[fits * 7 ~/ 10, fits]) {
      final faulty = 'f(${'x' * (length - 3)})';
      await rig.fail(_unparsed(_drawn(_long, faulty, ' & all()')));
      expectMarkerUnder(tester, box: _diagram, marker: '^${'-' * (length - 2)}^', faulty: faulty);
    }
    await rig.finish();
  });

  testWidgets('each diagram of a message opens on its own marker', (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _unparsed(
      ' --> 1:109\n${_drawn(_long, 'bad', '')}\n'
      '  = In alias `bad`:  --> 1:5\n${_drawn('x & ', 'nope(x)', _long)}\n  = Function `nope` is unknown',
    );
    await rig.pump();

    expect(_diagram, findsNWidgets(2));
    expectMarkerUnder(tester, box: _diagram.first, marker: '^-^', faulty: 'bad');
    expectMarkerUnder(tester, box: _diagram.last, marker: '^-----^', faulty: 'nope(x)');
    expect(tester.state<ScrollableState>(_sideways.last).position.pixels, 0, reason: 'in view without scrolling');
    await rig.finish();
  });

  testWidgets('a marker wider than the card opens at its start', (tester) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _unparsed(_drawn(_long, 'f($_long)', ''));
    await rig.pump();

    expectMarkerUnder(tester, box: _diagram, marker: '^${'-' * (_long.length + 1)}^', faulty: 'f($_long)');
    await rig.finish();
  });

  testWidgets("another diagram in the card's place opens on its own marker; the scroll bar never covers it", (
    tester,
  ) async {
    final rig = _Rig(tester);
    rig.source.respond = (_) => throw _unparsed(_drawn(_long, 'nope(x)', ''));
    await rig.pump();
    expect(tester.state<ScrollableState>(_sideways).position.pixels, greaterThan(0));
    await rig.fail(_unparsed(_drawn('x & ', 'nope(x)', _long)));
    expectMarkerUnder(tester, box: _diagram, marker: '^-----^', faulty: 'nope(x)');

    // A TOML diagram ends with its marker.
    final toml = '  |\n1 | $_long = = 1\n  | ${' ' * (_long.length + 3)}^';
    await rig.fail(_unparsed('TOML parse error at line 1, column 112\n$toml\nextra `=`'));

    expectMarkerUnder(tester, box: _diagram, marker: '^', faulty: '= 1');
    final double gutter = ZsMetrics.of(tester.element(_card)).scrollGutter;
    expect(tester.getRect(_text(toml)).bottom, lessThanOrEqualTo(tester.getRect(_diagram).bottom - gutter));
    await rig.finish();
  });
}

/// What jj's revset parser says about `gone(`.
const _pest = ' --> 1:6\n  |\n1 | gone(\n  |      ^---\n  |\n  = expected <argument>';

/// Wider than the card.
final String _long = 'author(substring:"lena") & ' * 4;

/// What jj draws for [faulty] between [before] and [after].
String _drawn(String before, String faulty, String after) =>
    '  |\n1 | $before$faulty$after\n  | ${' ' * before.length}^${'-' * (faulty.length - 2)}^\n  |';

/// jj's refusal for a `revsets.log` it cannot read, with [message].
ZanshinFfiException _unparsed(String message, {List<String> hints = const <String>['See the docs.']}) =>
    ZanshinFfiException.withReport(
      'jj.revset_parse_error',
      message,
      precondition: null,
      warnings: const <ZanshinWarning>[],
      hints: hints,
      configFault: const ConfigFault(setting: 'revsets.log', path: _userPath, scope: ConfigScope.user),
    );

/// Every label VoiceOver finds in the card, the card's own first.
List<String> _spoken(WidgetTester tester) {
  final labels = <String>[];
  bool visit(SemanticsNode node) {
    if (node.label.isNotEmpty) {
      labels.add(node.label);
    }
    node.visitChildren(visit);
    return true;
  }

  visit(tester.getSemantics(_card));
  return labels;
}

/// The scroll area of each diagram in the card.
Finder get _diagram => find.descendant(
  of: _card,
  matching: find.byWidgetPredicate((w) => w is ZsScrollArea && w.controller == null),
);

Finder get _sideways => find.descendant(
  of: _card,
  matching: find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.horizontal),
);

Finder get _card => find.bySemanticsIdentifier('graph-error');
Finder get _retry => find.text('Retry');
Finder get _open => find.text('Open config file');
Finder get _all => _button('graph.show-all');
Finder get _edit => _button('graph.edit-search');

Finder _button(String identifier) => find.byWidgetPredicate((w) => w is ZsButton && w.identifier == identifier);

/// jj's refusal for a broken `templates.op_summary`, as the worker sends it.
ZanshinFfiException _broken({
  ConfigScope? scope = ConfigScope.user,
  String setting = 'templates.op_summary',
  String path = _userPath,
  String after = '()',
  String reason = "Method `frst_line` doesn't exist for type `String`",
}) => ZanshinFfiException.withReport(
  'jj.config_error',
  'Failed to parse template: $reason\n --> 1:13\n  |\n1 | description.frst_line()\n  |             ^-------^',
  precondition: null,
  warnings: const <ZanshinWarning>[],
  hints: const <String>['Did you mean `first_line`?'],
  configFault: ConfigFault(
    setting: setting,
    path: path,
    scope: scope,
    template: TemplateFault(before: 'description.', faulty: 'frst_line', after: after, reason: reason),
  ),
);

const _noToml =
    'Configuration cannot be parsed as TOML document\nCaused by: TOML parse error at line 1, column 6\n'
    '  |\n1 | [user\n  |      ^\nunclosed table, expected `]`\n';

/// jj's refusal for a config file that is no TOML, as the worker sends it.
ZanshinFfiException _brokenFile({required ConfigScope? scope}) => ZanshinFfiException.withReport(
  'jj.config_error',
  _noToml,
  precondition: null,
  warnings: const <ZanshinWarning>[],
  hints: const <String>['Check the config file: $_userPath'],
  configFault: ConfigFault(path: _userPath, scope: scope),
);

/// Text of the card that contains [text], however it is styled.
Finder _text(String text) => find.descendant(of: _card, matching: find.textContaining(text, findRichText: true));
