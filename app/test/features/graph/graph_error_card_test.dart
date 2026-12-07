// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_at_pill.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_peek.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';

const _userPath = '/Users/me/.config/jj/config.toml';

/// The graph over a scripted source, with the app's window actions recorded.
class _Rig {
  _Rig(this.tester);

  final WidgetTester tester;
  final source = ScriptedGraphSource();
  final windows = FakeWindowActions();
  late final model = GraphViewModel()..init(source, clock: () => DateTime.utc(2026, 12, 6, 12));
  EdgeInsets insets = EdgeInsets.zero;

  GraphCardController get cards => tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;

  Finder cardOf(String key) => find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key);

  /// [extra] floats at the bottom, above the graph.
  Future<void> pump({Size size = const Size(1000, 700), ZsTheme theme = ZsTheme.night, Widget? extra}) async {
    useShellWindow(tester, size);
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
                GraphView(model: model, insets: insets),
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
        // Without the line break at its end, which would show as an empty line.
        find.descendant(of: _card, matching: find.text(_noToml.trimRight())),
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

  for (final (String fails, String revset, String code, RevsetErrorKind kind, String message)
      in const <(String, String, String, RevsetErrorKind, String)>[
        (
          'does not parse',
          'gone(',
          'jj.revset_parse_error',
          RevsetErrorKind.syntaxError,
          ' --> 1:6\n  |\n1 | gone(\n  |      ^---\n  |\n  = expected <argument>',
        ),
        (
          'names a missing revision',
          'gone',
          'jj.revset_resolution_error',
          RevsetErrorKind.noSuchRevision,
          "Revision `gone` doesn't exist",
        ),
        (
          'fails on evaluation',
          'exactly(none(), 1)',
          'jj.revset_resolution_error',
          RevsetErrorKind.other,
          'The revset has fewer than the expected 1 revisions (got 0)',
        ),
      ]) {
    testWidgets("jj's own log revset that $fails gets the card; the same failure of a search does not", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.source.respond = (_) => throw ZanshinFfiException.withReport(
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
      );
      await rig.pump();
      expect(_text('The graph could not be loaded'), findsOneWidget);
      expect(_text(message), findsOneWidget);
      expect(_retry, findsOneWidget);

      rig.model.setRevset(revset);
      await tester.pumpAndSettle();
      expect(_card, findsNothing);
      expect(rig.model.revsetError, isNotNull);
      await rig.finish();
    });
  }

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
}

Finder get _card => find.bySemanticsIdentifier('graph-error');
Finder get _retry => find.text('Retry');
Finder get _open => find.text('Open config file');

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
