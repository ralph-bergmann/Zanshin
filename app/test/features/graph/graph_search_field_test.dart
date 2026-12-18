// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_field.dart';
import 'package:zanshin/src/features/graph/graph_search_shortcuts.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart' show GraphReveal;
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/shell/calm_controller.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/bold_marks.dart';
import '../../helpers/fake_bookmark_list.dart' show RecordingGraphActions;
import '../../helpers/fake_graph_search_source.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/recorded_fixture_layout.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

const _pause = Duration(milliseconds: 160);

void main() {
  setUpIconRegistry();
  tearDown(ZsTooltip.resetWarmWindow);

  group('the field', () {
    _testWidgets('the default search: empty, the placeholder and ⌘F, no ✕', (tester) async {
      await _start(tester);
      expect(_fieldText(tester), isEmpty);
      expect(find.text('Search changes, bookmarks, tags, authors, files…'), findsOneWidget);
      expect(find.text('⌘F'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == 'graph-search-clear'),
        findsNothing,
      );
    });

    _testWidgets('a typed filter: scope label and value, ✕ back to the default search — one request', (tester) async {
      final _Rig rig = await _start(tester, view: GraphFilterView(GraphFilter.author('Lena König')));
      expect(rig.source.requests.single.revset, 'author(exact:"Lena König")');
      expect(_fieldText(tester), 'Lena König');
      expect(find.text('Author'), findsOneWidget);
      expect(_tooltip('Back to the default configuration — jj log'), findsOneWidget);
      await tester.tap(_tooltip('Back to the default configuration — jj log'));
      await tester.pump();
      expect(rig.source.requests, hasLength(2));
      expect(rig.source.requests.last.revset, rig.source.defaults.log);
      expect(rig.search.view, GraphShownView.defaultSearch);
    });

    _testWidgets('all(): \$ and all() in the field', (tester) async {
      await _start(tester, view: const GraphAllView());
      expect(find.text(r'$'), findsOneWidget);
      expect(find.text('all()'), findsOneWidget);
    });

    _testWidgets('Story 10.30: the pill has no tint at a non-default view — the default\'s fill and text', (
      tester,
    ) async {
      await _start(tester, view: const GraphAllView());
      final Finder dollar = find.text(r'$');
      final ZsColors colors = ZsColors.of(tester.element(dollar));
      final DecoratedBox box = tester.widget<DecoratedBox>(
        find.descendant(of: _pill(), matching: find.byType(DecoratedBox)).first,
      );
      expect((box.decoration as BoxDecoration).color, const Color(0x00000000));
      expect(tester.widget<Text>(dollar).style!.color, colors.textDim, reason: "the default's any-scope text");
    });

    _testWidgets('stale: the field is disabled with the reason', (tester) async {
      final rig = _Rig()..source.respond = (_) => throw staleError('stale');
      _rigs.add(rig);
      useShellWindow(tester);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      expect(rig.model.stale, isNotNull);
      expect(find.ancestor(of: find.byType(GraphSearchField), matching: find.byType(IgnorePointer)), findsWidgets);
      expect(tester.widget<ZsTooltip>(_tooltip(rig.model.stale!.message!)).cmd, 'jj workspace update-stale');
      expect(rig.search.focusField(), isFalse);
    });

    _testWidgets('stale without jj\'s message or hint: the tooltip reads the title, with no command line', (
      tester,
    ) async {
      final rig = _Rig()..source.respond = (_) => throw const ZanshinFfiException('jj.stale_working_copy', 'stale');
      _rigs.add(rig);
      useShellWindow(tester);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      expect((rig.model.stale?.message, rig.model.stale?.command), (null, ''));
      expect(tester.widget<ZsTooltip>(_tooltip('Working copy is stale')).cmd, isNull);
    });

    _testWidgets('another search handed to the mounted field: the field follows it and lets go of the old one', (
      tester,
    ) async {
      final firstRig = _Rig();
      final secondRig = _Rig();
      _rigs
        ..add(firstRig)
        ..add(secondRig);
      final GraphSearchController first = firstRig.search;
      final GraphSearchController second = secondRig.search;
      useShellWindow(tester);
      await tester.pumpWidget(shellHost(GraphSearchField(search: first)));
      await tester.pump();
      final SearchFieldFocus? firstFocusBefore = first.fieldFocus;
      expect(firstFocusBefore, isNotNull);

      await tester.pumpWidget(shellHost(GraphSearchField(search: second)));
      await tester.pump();
      final SearchFieldFocus? firstFocusAfter = first.fieldFocus;
      final SearchFieldFocus? secondFocusMounted = second.fieldFocus;
      expect(firstFocusAfter, isNull, reason: 'the old search no longer reaches the field');
      expect(secondFocusMounted, isNotNull);
      second.show(GraphFilterView(GraphFilter.author('Lena König')));
      await tester.pump();
      final String textAfterNew = _fieldText(tester);
      expect(textAfterNew, 'Lena König', reason: 'the new search drives the field');
      first.showAll();
      await tester.pump();
      final String textAfterOld = _fieldText(tester);
      expect(textAfterOld, 'Lena König', reason: 'the old search does not');

      await tester.pumpWidget(const SizedBox());
      final SearchFieldFocus? secondFocusGone = second.fieldFocus;
      expect(secondFocusGone, isNull);
    });

    for (final (double width, double input, bool label, bool hint) in <(double, double, bool, bool)>[
      (1181, 320, true, true),
      (1180, 250, true, true),
      (1101, 250, true, true),
      (1100, 250, false, true),
      (981, 250, false, true),
      (980, 170, false, false),
    ]) {
      _testWidgets('at a ${width.toInt()} px window the input is ${input.toInt()}', (tester) async {
        await _start(tester, window: Size(width, 900));
        final Finder field = _field();
        final double w = tester.getSize(find.ancestor(of: field, matching: find.byType(SizedBox)).first).width;
        expect(w, input);
        expect(graphSearchInputWidth(width), input);
        expect(find.text('⌘F'), hint ? findsOneWidget : findsNothing);
        expect(find.text(hint ? 'Search changes, bookmarks, tags, authors, files…' : 'Search…'), findsOneWidget);
        await tester.enterText(field, 'a:');
        await tester.pump();
        expect(find.descendant(of: _pill(), matching: find.text('Author')), label ? findsOneWidget : findsNothing);
      });
    }
  });

  group('the menu', () {
    _testWidgets('order, Default tag, the check on what the graph shows; variants send their revset', (tester) async {
      final _Rig rig = await _start(tester);
      final Finder pill = _pill();
      final CalmController calm = rig.shell.calm;
      await tester.tap(pill);
      await tester.pump();
      expect(_rows(tester).map((r) => r.identifier), <String>[
        'graph-search-menu-log',
        'graph-search-menu-all',
        'graph-search-menu-change',
        'graph-search-menu-bookmark',
        'graph-search-menu-tag',
        'graph-search-menu-author',
        'graph-search-menu-file',
        'graph-search-menu-description',
        'graph-search-menu-edit',
      ]);
      expect(find.text('Default'), findsOneWidget);
      final List<ZsFieldListRow> rowsOnOpen = _rows(tester);
      expect(rowsOnOpen.where((r) => r.shown).single.identifier, 'graph-search-menu-log');
      final ZsTooltip allTip = tester.widget<ZsTooltip>(
        find
            .ancestor(
              of: find.byWidgetPredicate((w) => w is ZsFieldListRow && w.identifier == 'graph-search-menu-all'),
              matching: find.byType(ZsTooltip),
            )
            .first,
      );
      expect((allTip.message, allTip.cmd), ('Shows these changes in the graph.', "jj log -r 'all()'"));
      expect(_rows(tester).first.active, isTrue, reason: 'the keyboard row starts on the current row');
      expect(calm.held, isTrue);
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await _key(tester, LogicalKeyboardKey.enter);
      final List<GraphRequest> requests = rig.source.requests;
      final GraphRequest toAll = requests.last;
      expect(toAll.revset, 'all()');
      expect(calm.held, isFalse);
      await tester.tap(pill);
      await tester.pump();
      final List<ZsFieldListRow> rowsOnReopen = _rows(tester);
      expect(rowsOnReopen.where((r) => r.shown).single.identifier, 'graph-search-menu-all');
      await _key(tester, LogicalKeyboardKey.end);
      expect(_rows(tester).where((r) => r.active).single.identifier, 'graph-search-menu-description');
      await _key(tester, LogicalKeyboardKey.home);
      await _key(tester, LogicalKeyboardKey.enter);
      final GraphRequest toDefault = requests.last;
      expect(toDefault.revset, rig.source.defaults.log);
      expect(requests, hasLength(3));
    });

    _testWidgets('Story 10.22: the default search first, tagged Default, then jj log, all() and the configurations '
        'in order; a configuration shows `\$ name`; ✕ returns to the default; Edit Configurations… opens', (
      tester,
    ) async {
      var edits = 0;
      final _Rig rig = await _start(
        tester,
        settings: const AppSettings(
          graph: GraphSettings(
            revsetConfigs: <RevsetConfiguration>[
              RevsetConfiguration(
                id: 'c1',
                name: 'Mine',
                rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
              ),
              RevsetConfiguration(id: 'c2', name: 'Locks'),
              RevsetConfiguration(
                id: 'c3',
                name: 'Stack',
                rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.revset, value: 'trunk()..@')],
              ),
            ],
            revsetDefault: 'c2',
          ),
        ),
        onEdit: () => edits++,
      );
      final List<GraphRequest> requests = rig.source.requests;
      final GraphSearchController search = rig.search;
      final Finder pill = _pill();
      expect(requests.single.revset, 'all()', reason: 'c2 has no rules: all()');
      await tester.tap(pill);
      await tester.pump();
      expect(_rows(tester).map((r) => r.identifier), <String>[
        'graph-search-menu-config-c2',
        'graph-search-menu-log',
        'graph-search-menu-all',
        'graph-search-menu-config-c1',
        'graph-search-menu-config-c3',
        'graph-search-menu-change',
        'graph-search-menu-bookmark',
        'graph-search-menu-tag',
        'graph-search-menu-author',
        'graph-search-menu-file',
        'graph-search-menu-description',
        'graph-search-menu-edit',
      ]);
      expect(find.text('Default'), findsOneWidget);
      expect(
        find.descendant(of: find.bySemanticsIdentifier('graph-search-menu-config-c2'), matching: find.text('Default')),
        findsOneWidget,
      );
      expect(_rows(tester).first.shown, isTrue);
      expect(find.text('mine()'), findsOneWidget, reason: "a configuration's row shows its expression");
      expect(find.text('trunk()..@'), findsOneWidget, reason: 'a raw rule shows verbatim (Story 10.28)');

      await tester.tap(find.bySemanticsIdentifier('graph-search-menu-config-c1'));
      await tester.pump();
      expect(search.view, const GraphConfigView('c1'));
      final GraphRequest toMine = requests.last;
      expect(toMine.revset, 'mine()');
      expect(find.text('Mine'), findsOneWidget, reason: 'the field reads `\$ Mine`');

      await tester.tap(_tooltip('Back to the default configuration — Locks'));
      await tester.pump();
      expect(search.view, GraphShownView.defaultSearch);
      final GraphRequest backToDefault = requests.last;
      expect(backToDefault.revset, 'all()');

      await tester.tap(pill);
      await tester.pump();
      await tester.tap(find.bySemanticsIdentifier('graph-search-menu-edit'));
      await tester.pump();
      expect(edits, 1);
    });

    _testWidgets('Esc closes the menu and restores the field; a scope pick keeps focus in the field', (tester) async {
      final _Rig rig = await _start(tester);
      final Finder pill = _pill();
      final Finder bookmark = find.text('Bookmark');
      await tester.tap(pill);
      await tester.pump();
      await tester.tap(bookmark);
      await tester.pump();
      expect(find.descendant(of: pill, matching: bookmark), findsOneWidget);
      expect(tester.widget<TextField>(_field()).focusNode!.hasFocus, isTrue);
      await tester.tap(pill);
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(ZsFieldListRow), findsNothing);
      expect(rig.shell.calm.held, isFalse);
    });
  });

  group('the text menu', () {
    final TestVariant<Object?> macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

    _testWidgets('⌃↩ opens it over the suggestions; ↓ and ↩ run a row, and no suggestion', (tester) async {
      final _Rig rig = await _startTyped(tester);
      final int requests = rig.source.requests.length;
      await _controlReturn(tester);
      expect(find.text('⌘A'), findsOneWidget, reason: 'the Zs menu with its shortcuts');
      expect(_fieldText(tester), 'lena');
      // Without a history, a selection or a clipboard, Select all is the one enabled row.
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await _key(tester, LogicalKeyboardKey.enter);
      await _afterBlink(tester);
      expect(_selection(tester), const TextSelection(baseOffset: 0, extentOffset: 4));
      expect(find.text('⌘A'), findsNothing);
      expect(rig.source.requests, hasLength(requests));
      expect(_rows(tester), isNotEmpty, reason: 'the suggestions stay');
      expect(_hasFocus(tester), isTrue);
    }, variant: macOS);

    _testWidgets('a click on a row runs it and keeps the field focused and its suggestions open', (tester) async {
      await _startTyped(tester);
      await _controlReturn(tester);
      await tester.tap(find.text('Select all'), kind: PointerDeviceKind.mouse);
      await _afterBlink(tester);
      expect(_hasFocus(tester), isTrue);
      expect(_selection(tester), const TextSelection(baseOffset: 0, extentOffset: 4));
      expect(_rows(tester), isNotEmpty);
    }, variant: macOS);

    _testWidgets('Esc closes it only; the next Esc closes the suggestions', (tester) async {
      await _startTyped(tester);
      await _controlReturn(tester);
      await _key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Select all'), findsNothing);
      expect(_rows(tester), isNotEmpty);
      expect(_fieldText(tester), 'lena');
      expect(_hasFocus(tester), isTrue);
      await _key(tester, LogicalKeyboardKey.escape);
      expect(_rows(tester), isEmpty);
    }, variant: macOS);

    _testWidgets('a press on the scope pill closes it: the keys are the scope menu’s', (tester) async {
      await _startTyped(tester);
      await _controlReturn(tester);
      await tester.tap(_pill(), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text('⌘A'), findsNothing);
      expect(_hasFocus(tester), isTrue);
    }, variant: macOS);

    _testWidgets('a right-click opens it too; its Undo brings back the query before the last edit', (tester) async {
      await _start(tester);
      await tester.tap(_field());
      // The history takes a new entry after a pause.
      await _type(tester, 'le');
      await tester.pump(const Duration(seconds: 1));
      await _type(tester, 'lena');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(_field(), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'), kind: PointerDeviceKind.mouse);
      await _afterBlink(tester);
      expect(_fieldText(tester), 'le');
    }, variant: macOS);
  });

  group('filters, go-to, Recent', () {
    _testWidgets('a: lena, Enter on Lena König: one request for the footer expression and a recent', (tester) async {
      final _Rig rig = await _start(tester);
      await tester.tap(_field());
      await tester.pump();
      expect(rig.shell.calm.held, isFalse, reason: 'no Recent yet: nothing opens');
      await _type(tester, 'a:');
      expect(find.descendant(of: _pill(), matching: find.text('Author')), findsOneWidget);
      await _type(tester, 'lena');
      expect(find.text('Lena König'), findsOneWidget);
      expect(find.text('''jj log -r 'author(exact:"Lena König")\''''), findsOneWidget);
      expect(
        tester.widget<ZsTooltip>(_tooltip('Shows only the changes this filter matches.')).cmd,
        '''jj log -r 'author(exact:"Lena König")\'''',
      );
      final int before = rig.source.requests.length;
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.source.requests, hasLength(before + 1));
      expect(rig.source.requests.last.revset, 'author(exact:"Lena König")');
      expect(rig.store.loadRecent().first, GraphRecentFilter(GraphFilter.author('Lena König')));
      expect(_fieldText(tester), 'Lena König');
    });

    _testWidgets('one author: the popover hugs its row and footer; the row shows the initial avatar', (tester) async {
      await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'a:lena');
      expect(_rows(tester), hasLength(1), reason: 'exactly one name matches: no "Authors containing" row');
      expect(tester.getSize(find.byType(ZsMenuMaterial)).height, lessThan(560));
      final Finder initial = find.descendant(of: find.byType(ZsFieldListRow), matching: find.text('L'));
      final ZsColors colors = ZsColors.of(tester.element(initial));
      expect(tester.widget<Text>(initial).style!.color, colors.accentText, reason: 'the keyboard row');
      final Finder circle = find.ancestor(of: initial, matching: find.byType(Container)).first;
      expect(tester.getSize(circle), const Size(18, 18));
      final decoration = tester.widget<Container>(circle).decoration! as BoxDecoration;
      expect(decoration.border, Border.all(color: colors.accentRing));
    });

    _testWidgets('two authors: the "Authors containing" row; a resting avatar is flOn without a ring', (tester) async {
      await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'a:l');
      expect(find.text('Authors containing “l”'), findsOneWidget);
      final Finder rows = find.byType(ZsFieldListRow);
      final Finder initial = find.descendant(of: rows, matching: find.text('R'));
      final ZsColors colors = ZsColors.of(tester.element(initial));
      final ZsFieldListRow row = tester.widget(find.ancestor(of: initial, matching: rows));
      expect(row.active, isFalse);
      expect(tester.widget<Text>(initial).style!.color, colors.textMuted);
      final decoration =
          tester.widget<Container>(find.ancestor(of: initial, matching: find.byType(Container)).first).decoration!
              as BoxDecoration;
      expect(decoration.color, colors.flOn);
      expect(decoration.border, isNull);
    });

    _testWidgets('no match in the picked scope: the note names the scope and the text, then the other scopes', (
      tester,
    ) async {
      await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'b: lena');
      expect(find.text('No bookmark matches “lena” — found elsewhere:'), findsOneWidget);
    });

    _testWidgets('a change row reads the first name and the relative date', (tester) async {
      await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'fix cache');
      expect(find.text('Lena · 2d'), findsOneWidget);
      await _type(tester, 'work k');
      expect(find.text('Ralph'), findsWidgets, reason: 'no timestamp: the first name alone');
      expect(find.text('2d'), findsOneWidget, reason: 'no author: the date alone');
    });

    _testWidgets("VoiceOver gets a change row's age in the graph card's words", (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      String spoken(String shown) =>
          tester.getSemantics(find.ancestor(of: find.text(shown), matching: find.byType(ZsFieldListRow))).label;
      await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'fix cache');
      expect(spoken('Lena · 2d'), allOf(endsWith('Lena · 2 days ago'), isNot(contains('2d'))));
      await _type(tester, 'work k');
      expect(spoken('2d'), allOf(endsWith('2 days ago'), isNot(contains('2d'))), reason: 'no author: the date alone');
      semantics.dispose();
    });

    _testWidgets('the menu ends after its last row, below its max height', (tester) async {
      await _start(tester);
      await tester.tap(_pill());
      await tester.pump();
      expect(tester.getSize(find.byType(ZsMenuMaterial)).height, lessThan(640));
    });

    _testWidgets('Backspace in an empty field returns to Any; Esc closes, a second Esc restores and blurs', (
      tester,
    ) async {
      await _start(tester);
      final Finder field = _field();
      final Finder fileScope = find.descendant(of: _pill(), matching: find.text('File'));
      final Finder rows = find.byType(ZsFieldListRow);
      await tester.tap(field);
      await _type(tester, 'f: ');
      expect(fileScope, findsOneWidget);
      await _key(tester, LogicalKeyboardKey.backspace);
      expect(fileScope, findsNothing);
      await _type(tester, 'xyz');
      expect(rows, findsWidgets);
      await _key(tester, LogicalKeyboardKey.escape);
      expect(rows, findsNothing);
      expect(_fieldText(tester), 'xyz');
      await _key(tester, LogicalKeyboardKey.escape);
      expect(_fieldText(tester), isEmpty);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
    });

    _testWidgets('a visible go-to target is selected and pulsed, without a request', (tester) async {
      final _Rig rig = await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'c: k2');
      final int before = rig.source.requests.length;
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.source.requests, hasLength(before));
      expect(rig.model.selected, 'k2');
      expect(rig.model.pulse.value?.key, 'k2');
      expect(rig.store.loadRecent().first, const GraphRecentGoTo('k2'));
      expect(_fieldText(tester), isEmpty, reason: 'the field returns to what the graph shows');
    });

    _testWidgets('a hidden one: one request for all(), selected and pulsed when it lands; no re-centre on @', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.find = (expression, limit) => FoundChanges(
        entries: <FoundChange>[
          if (expression == 'hid1')
            const FoundChange(commitId: 'chid1', changeId: 'hid1', commitPrefixLen: 2, changePrefixLen: 3),
        ],
        truncated: false,
        warnings: const <ZanshinWarning>[],
      );
      await tester.tap(_field());
      await _type(tester, 'c: hid1');
      expect(rig.searchSource.findCalls.map((c) => c.expression), contains('hid1'));
      expect(find.text('not in the graph'), findsOneWidget);
      final int before = rig.source.requests.length;
      await _key(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      expect(rig.source.requests, hasLength(before + 1));
      expect(rig.source.requests.last.revset, 'all()');
      expect(rig.model.selected, 'hid1');
      expect(rig.model.pulse.value?.key, 'hid1');
      expect(rig.model.reveal?.key, 'hid1');
      expect(rig.search.view, const GraphAllView());
    });

    for (final (String what, String key) in <(String, String)>[('shown', 'k2'), ('hidden', 'hid1')]) {
      _testWidgets('while a failed load stands a pick of a $what change changes nothing', (tester) async {
        final _Rig rig = await _start(tester);
        rig.searchSource.find = (expression, limit) => FoundChanges(
          entries: <FoundChange>[
            if (expression == 'hid1')
              const FoundChange(commitId: 'chid1', changeId: 'hid1', commitPrefixLen: 2, changePrefixLen: 3),
          ],
          truncated: false,
          warnings: const <ZanshinWarning>[],
        );
        rig.model.select('k1');
        await tester.tap(_field());
        await _type(tester, 'c: $key');
        expect(_rows(tester), isNotEmpty);
        rig.source.respond = (_) => throw const ZanshinFfiException('jj.config_error', 'broken');
        rig.model.reload();
        await tester.pump();
        await tester.pump();
        expect(rig.model.error, isNotNull);
        final int requests = rig.source.requests.length;
        final GraphReveal? reveal = rig.model.reveal;
        await _key(tester, LogicalKeyboardKey.enter);
        await tester.pump();
        expect(
          (rig.model.selected, rig.model.reveal, rig.model.pulse.value, rig.source.requests.length),
          ('k1', reveal, null, requests),
        );
        expect(rig.search.view, GraphShownView.defaultSearch);
        expect(rig.store.loadRecent(), isEmpty);
      });
    }

    _testWidgets('an ambiguous prefix is jj\'s refusal row; Enter does nothing', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.find = (expression, limit) => expression == 'zz'
          ? throw const ZanshinFfiException.withReport(
              'jj.revset_resolution_error',
              'Change ID prefix `zz` is ambiguous',
              precondition: null,
              warnings: <ZanshinWarning>[],
              revsetError: RevsetErrorDetail(
                kind: RevsetErrorKind.ambiguousChangeIdPrefix,
                span: null,
                symbol: 'zz',
                candidates: <String>[],
              ),
            )
          : const FoundChanges(entries: <FoundChange>[], truncated: false, warnings: <ZanshinWarning>[]);
      await tester.tap(_field());
      await _type(tester, 'c: zz');
      expect(find.text('Change ID prefix `zz` is ambiguous'), findsWidgets);
      final int before = rig.source.requests.length;
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.source.requests, hasLength(before));
      expect(rig.model.selected, isNull);
    });

    _testWidgets('Recent: per scope, 6 shown of 10 stored, Clear; a bookmark go-to keeps its name', (tester) async {
      final _Rig rig = await _start(
        tester,
        recent: <GraphRecent>[
          const GraphRecentGoTo('k1', bookmark: 'main'),
          for (var i = 0; i < 8; i++) GraphRecentFilter(GraphFilter.author('A$i')),
          const GraphRecentGoTo('k2'),
        ],
      );
      expect(rig.search.recentFor(GraphSearchScope.any), hasLength(GraphSearchController.shownRecent));
      expect(rig.search.recentFor(GraphSearchScope.bookmark).single, const GraphRecentGoTo('k1', bookmark: 'main'));
      expect(rig.search.recentFor(GraphSearchScope.change).single, const GraphRecentGoTo('k2'));
      expect(rig.search.recentFor(GraphSearchScope.file), isEmpty);
      final Finder field = _field();
      await tester.tap(field);
      await tester.pump();
      expect(find.text('RECENT'), findsOneWidget);
      expect(find.text('main'), findsOneWidget);
      expect(rig.shell.calm.held, isTrue);
      await tester.tap(find.text('Clear'));
      await tester.pump();
      final List<GraphRecent> cleared = rig.store.loadRecent();
      expect(cleared, isEmpty);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      for (var i = 0; i < 12; i++) {
        rig.search.apply(GraphFilter.author('B$i'));
      }
      final List<GraphRecent> capped = rig.store.loadRecent();
      expect(capped, hasLength(GraphSearchController.maxRecent));
    });
  });

  group('review follow-ups', () {
    _testWidgets('b: ma lists local and remote bookmarks (a null target skipped); Enter keeps the name in Recent', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      rig.searchSource
        ..bookmarkList = <Bookmark>[
          localBookmark('main', 'k1'),
          remoteBookmark('main', 'origin', 'k2'),
          localBookmark('mangled', null),
        ]
        ..email = 'lena@x.org';
      final Finder field = _field();
      await tester.tap(field);
      await tester.pump();
      await _type(tester, 'b: ma');
      expect(find.text('main'), findsOneWidget);
      expect(find.text('main@origin'), findsOneWidget);
      expect(find.text('mangled'), findsNothing);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.store.loadRecent().first, const GraphRecentGoTo('k1', bookmark: 'main'));
      expect(rig.model.selected, 'k1');
      await tester.tap(field);
      await tester.pump();
      await _type(tester, 'a: lena');
      expect(find.text('you · mine()'), findsOneWidget);
    });

    _testWidgets('a Recent bookmark go-to goes where the bookmark points now', (tester) async {
      final _Rig rig = await _start(tester, recent: <GraphRecent>[const GraphRecentGoTo('k3', bookmark: 'main')]);
      rig.searchSource.bookmarkList = <Bookmark>[localBookmark('main', 'k1')];
      await tester.tap(_field());
      await tester.pump();
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.model.selected, 'k1');
    });

    _testWidgets('Recent hides a go-to absent from a shown all() layout; re-applying a filter moves it to the front', (
      tester,
    ) async {
      final _Rig rig = await _start(
        tester,
        view: const GraphAllView(),
        recent: <GraphRecent>[const GraphRecentGoTo('gone'), const GraphRecentGoTo('k2')],
      );
      expect(rig.search.recentFor(GraphSearchScope.any), <GraphRecent>[const GraphRecentGoTo('k2')]);
      final a = GraphFilter.author('A');
      rig.search
        ..apply(a)
        ..apply(GraphFilter.author('B'))
        ..apply(a);
      final List<GraphRecent> recent = rig.store.loadRecent();
      expect(recent.first, GraphRecentFilter(a));
      expect(recent.where((r) => r == GraphRecentFilter(a)), hasLength(1));
    });

    _testWidgets('after a layout at a new operation, typing asks counts, finds and bookmarks again there', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'lena');
      expect(rig.searchSource.countCalls.last.operationId, 'op1');
      expect(rig.searchSource.findCalls.last.operationId, 'op1');
      final int reads = rig.searchSource.bookmarkReads;
      rig.respond = (request) => _layout(op: 'op2');
      rig.source.respond = rig.respond;
      rig.model.reload();
      await tester.pump();
      await _type(tester, 'lenax');
      await _type(tester, 'lena');
      expect(rig.searchSource.countCalls.last.operationId, 'op2');
      expect(rig.searchSource.countCalls.last.expressions, contains('author(exact:"Lena König")'));
      expect(rig.searchSource.findCalls.last.operationId, 'op2');
      expect(rig.searchSource.bookmarkReads, greaterThan(reads));
    });
  });

  group('second review follow-ups', () {
    FoundChanges found(List<FoundChange> entries) =>
        FoundChanges(entries: entries, truncated: false, warnings: const <ZanshinWarning>[]);

    _testWidgets('a change found beyond the view by its description shows its loaded content', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.find = (expression, limit) => found(<FoundChange>[
        if (expression == 'description(substring-i:"deep")')
          const FoundChange(commitId: 'chid2', changeId: 'hid2', commitPrefixLen: 2, changePrefixLen: 3),
      ]);
      rig.searchSource.foundContent = <String, GraphCommitContent>{
        'chid2': const GraphCommitContent(subject: 'Deep fix', authorName: 'Lena König', authorEmail: 'lena@x.org'),
      };
      await tester.tap(_field());
      await _type(tester, 'd: deep');
      await tester.pump();
      expect(find.text('Deep fix'), findsOneWidget);
      expect(rig.searchSource.contentCalls, <List<String>>[
        <String>['chid2'],
      ]);
    });

    _testWidgets('a hidden go-to lands on its commit id when all() keys the change that way', (tester) async {
      final _Rig rig = await _start(tester);
      rig.respond = (request) => _layout(extra: request.revset == 'all()', hidden: 'chid1');
      rig.source.respond = rig.respond;
      rig.searchSource.find = (expression, limit) => found(<FoundChange>[
        if (expression == 'hid1')
          const FoundChange(
            commitId: 'chid1',
            changeId: 'hid1',
            commitPrefixLen: 2,
            changePrefixLen: 3,
            changeOffset: 1,
          ),
      ]);
      await tester.tap(_field());
      await _type(tester, 'c: hid1');
      await _key(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      expect(rig.source.requests.last.revset, 'all()');
      expect(rig.model.selected, 'chid1');
      expect(rig.model.pulse.value?.key, 'chid1');
    });

    _testWidgets('a failed count batch shows no count and does not dim the row', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.count = (_) => throw const ZanshinFfiException('jj.internal', 'counting failed');
      await tester.tap(_field());
      await _type(tester, 'lena');
      expect(rig.searchSource.countCalls, isNotEmpty);
      expect(find.text('Lena König'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Text && RegExp(r'^[\d,]+\+? changes?$').hasMatch(w.data ?? '')),
        findsNothing,
      );
      expect(
        find.ancestor(
          of: find.text('Lena König'),
          matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity == .5),
        ),
        findsNothing,
      );
    });

    _testWidgets('an "N more" row narrows the search to its scope', (tester) async {
      await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'k');
      expect(find.text('1 more in Change'), findsOneWidget);
      await tester.tap(find.text('1 more in Change'));
      await tester.pump();
      expect(find.descendant(of: _pill(), matching: find.text('Change')), findsOneWidget);
      expect(_fieldText(tester), 'k');
      expect(find.text('Work k3'), findsOneWidget);
    });

    _testWidgets('with the default search failing: the jj log row is marked broken; no reads without a layout', (
      tester,
    ) async {
      final rig = _Rig();
      rig.source.respond = (request) =>
          throw const ZanshinFfiException('jj.revset_parse_error', 'Failed to parse revset');
      _rigs.add(rig);
      useShellWindow(tester);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      expect(rig.model.layout, isNull);
      await tester.tap(_pill());
      await tester.pump();
      await tester.pump();
      expect(find.text('Fails: Failed to parse revset'), findsOneWidget);
      expect(rig.searchSource.bookmarkReads, 0, reason: 'nothing to pin the reads to: no loop of reads either');
    });

    _testWidgets("Story 10.22: with a shown configuration failing, its row reads jj's message", (tester) async {
      final rig = _Rig(
        view: const GraphConfigView('c1'),
        settings: const AppSettings(
          graph: GraphSettings(
            revsetConfigs: <RevsetConfiguration>[
              RevsetConfiguration(
                id: 'c1',
                name: 'Mine',
                rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
              ),
            ],
          ),
        ),
      );
      rig.source.respond = (request) =>
          throw const ZanshinFfiException('jj.revset_parse_error', 'Failed to parse revset');
      _rigs.add(rig);
      useShellWindow(tester);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      await tester.tap(_pill());
      await tester.pump();
      await tester.pump();
      final Finder c1Row = find.bySemanticsIdentifier('graph-search-menu-config-c1');
      expect(find.descendant(of: c1Row, matching: find.text('Fails: Failed to parse revset')), findsOneWidget);
      expect(
        find.descendant(of: c1Row, matching: find.text('mine()')),
        findsNothing,
        reason: 'the message replaces the expression in the row',
      );
    });

    _testWidgets('Enter during an input method composition commits it, not a row', (tester) async {
      final _Rig rig = await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'a: lena');
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'lena',
          selection: TextSelection.collapsed(offset: 4),
          composing: TextRange(start: 0, end: 4),
        ),
      );
      await tester.pump();
      final int before = rig.source.requests.length;
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.source.requests, hasLength(before));
    });

    _testWidgets('Edit › Find on the focused field with its list closed opens the suggestions again', (tester) async {
      final _Rig rig = await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'lena');
      await _key(tester, LogicalKeyboardKey.escape);
      final Finder rows = find.byType(ZsFieldListRow);
      expect(rows, findsNothing);
      // The menu's ⌘F runs GraphMenuBinding.focusSearch, the search's focusField (Story 10.12).
      expect(rig.search.focusField(), isTrue);
      await tester.pump();
      expect(rows, findsWidgets);
    });
  });

  group('Story 10.47: tags and the actions of a ref row', () {
    final features = <Bookmark>[
      localBookmark('feature/auth-flow', 'k1'),
      localBookmark('feature/search-tags', 'k2'),
      localBookmark('feature/move-picker-v2', 'k3'),
    ];

    Finder id(String identifier) =>
        find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == identifier);

    /// The identifiers of the shown Track and New buttons.
    List<String> buttons(WidgetTester tester) => <String>[
      for (final Semantics s in tester.widgetList<Semantics>(
        find.byWidgetPredicate(
          (w) => w is Semantics && (w.properties.identifier?.startsWith(RegExp('graph-search-(track|new)-')) ?? false),
        ),
      ))
        s.properties.identifier!,
    ];

    Future<void> metaEnter(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    _testWidgets('t:v1. lists the tags with their icon; Enter selects one and Recent keeps it as a tag', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.tagList = <Tag>[localTag('v1.4.2', 'k1'), localTag('v1.5.0-rc1', 'k2')];
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 't:v1.');
      expect(find.descendant(of: _pill(), matching: find.text('Tag')), findsOneWidget);
      expect(_rows(tester).map((r) => r.icon), <String>[ZI.tag, ZI.tag]);
      expect(find.text('v1.4.2'), findsOneWidget);
      expect(find.text('v1.5.0-rc1'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.model.selected, 'k1');
      expect(rig.store.loadRecent().first, const GraphRecentGoTo('k1', bookmark: 'v1.4.2', tag: true));
      expect(rig.search.recentFor(GraphSearchScope.tag), hasLength(1));
      expect(rig.search.recentFor(GraphSearchScope.bookmark), isEmpty);
    });

    _testWidgets('Any: the Tags group shows two and "1 more in Tag", which narrows to Tag', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.tagList = <Tag>[localTag('v1.4.2', 'k1'), localTag('v1.5.0', 'k2'), localTag('v1.6.0', 'k3')];
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'v1');
      expect(find.text('TAGS'), findsOneWidget);
      await tester.tap(find.text('1 more in Tag'));
      await tester.pump();
      expect(find.descendant(of: _pill(), matching: find.text('Tag')), findsOneWidget);
      expect(_rows(tester), hasLength(3));
    });

    _testWidgets('the menu lists Tag after Bookmark; picking it switches the scope', (tester) async {
      await _start(tester);
      final Finder pill = _pill();
      final Finder tagRow = id('graph-search-menu-tag');
      await tester.tap(pill);
      await tester.pump();
      expect(find.descendant(of: tagRow, matching: find.text('t:')), findsOneWidget);
      await tester.tap(tagRow);
      await tester.pump();
      expect(find.descendant(of: pill, matching: find.text('Tag')), findsOneWidget);
      expect(find.text('Tag name'), findsOneWidget, reason: "the scope's placeholder");
    });

    _testWidgets('the buttons show on the active row only: the hovered one, else the keyboard row', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.bookmarkList = features;
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:feat');
      final List<ZsFieldListRow> typed = _rows(tester);
      expect(typed.first.active, isTrue);
      expect(buttons(tester), <String>['graph-search-new-0']);

      final Finder row2 = id('graph-search-row-2');
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      final Offset row2First = tester.getCenter(row2);
      await mouse.moveTo(row2First);
      await tester.pump();
      expect(buttons(tester), <String>['graph-search-new-2']);
      final List<ZsFieldListRow> hovered = _rows(tester);
      expect(hovered.first.active, isTrue, reason: 'hover never moves the keyboard row');

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(buttons(tester), <String>['graph-search-new-0'], reason: 'the pointer left: back to the keyboard row');

      final Offset row2Second = tester.getCenter(row2);
      await mouse.moveTo(row2Second);
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(buttons(tester), <String>['graph-search-new-1'], reason: 'a keyboard move ends the hover claim');

      final Offset row2Third = tester.getCenter(row2);
      await mouse.moveTo(row2Third);
      await tester.pump();
      expect(buttons(tester), <String>['graph-search-new-2']);
      await _type(tester, 'feature/a');
      expect(_rows(tester), hasLength(1), reason: 'the hovered row is gone, the pointer stayed');
      expect(buttons(tester), <String>['graph-search-new-0'], reason: 'a new list drops the hover claim');
    });

    _testWidgets('New on a hovered row that is not the keyboard row runs that row\'s jj new and closes', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.bookmarkList = features;
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:feat');
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(id('graph-search-row-2')));
      await tester.pump();
      expect(_rows(tester).first.active, isTrue, reason: 'the keyboard row stays on row 0');
      final String cmd = tester.widget<ZsTooltip>(_tooltip(_newHereTip)).cmd!;
      expect(cmd, isNot('jj new feature/auth-flow'), reason: "the hovered row's command, not the keyboard row's");
      await tester.tap(id('graph-search-new-2'));
      await tester.pump();
      final action = rig.actions.ran.single as GraphNew;
      expect(action.command, cmd);
      expect(action.revsetTarget, rig.searchSource.bookmarkList.singleWhere((b) => cmd.endsWith(b.name)).target);
      expect(find.byType(ZsFieldListRow), findsNothing);
    });

    _testWidgets('⌘↩ runs jj new on the keyboard ref row and closes; the footer shows both keys', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.bookmarkList = features;
      final Finder field = _field();
      await tester.tap(field);
      await tester.pump();
      await _type(tester, 'b:feat');
      expect(find.text('Select'), findsOneWidget);
      expect(find.text('⌘↵'), findsOneWidget);
      expect(find.descendant(of: find.byType(ZsMenuMaterial), matching: find.text('New change here')), findsOneWidget);
      expect(_tooltip(_newHereTip), findsOneWidget);
      expect(
        tester.widget<ZsTooltip>(_tooltip(_newHereTip)).cmd,
        'jj new feature/auth-flow',
        reason: "the button's tooltip carries the command",
      );
      await metaEnter(tester);
      final action = rig.actions.ran.single as GraphNew;
      expect(action.command, 'jj new feature/auth-flow');
      expect(action.revsets, <String>['feature/auth-flow']);
      expect(action.revsetTarget, 'k1');
      expect(find.byType(ZsFieldListRow), findsNothing);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
      expect(rig.model.selected, isNull, reason: 'not a pick');
    });

    _testWidgets('New on a bookmark row hangs on the card jj new starts from: a divergent change\'s second card, or '
        'the card of the tag of its name, which the row hints at; the height stays', (tester) async {
      final RecordedGraphLayout shapes = recordedFixtureLayout('real-shapes');
      final rig = _Rig()..source.respond = (_) => shapes;
      _rigs.add(rig);
      useShellWindow(tester);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      final nodes = <int>[for (var node = 0; node < shapes.nodeCount; node++) node];
      final int divergent = nodes.where(shapes.isDivergent).elementAt(1);
      final int bookmarkV1 = nodes.singleWhere((n) => shapes.refsOf(n).any((r) => r.name == 'v1' && r.remote == null));
      final int tagV1 = nodes.singleWhere((n) => shapes.tagsOf(n).any((r) => r.name == 'v1'));
      Bookmark bookmarkOn(String name, int node) => Bookmark(
        name: name,
        target: shapes.changeIdOf(node),
        targetCommitId: shapes.commitIdOf(node),
        targetPrefixLen: shapes.changeIdPrefixLengthOf(node),
        targetOffset: shapes.changeOffsetOf(node),
        kind: const LocalBookmark(),
        conflicted: false,
        synced: true,
      );
      rig.searchSource
        ..bookmarkList = <Bookmark>[bookmarkOn('again', divergent), bookmarkOn('v1', bookmarkV1)]
        ..tagList = <Tag>[
          Tag(
            name: 'v1',
            target: shapes.changeIdOf(tagV1),
            targetCommitId: shapes.commitIdOf(tagV1),
            kind: const LocalTag(),
            conflicted: false,
            synced: true,
          ),
        ];
      final Finder glyph = find.byKey(const ValueKey<String>('graph-search-tag-0'));

      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:again');
      expect(glyph, findsNothing, reason: 'no tag is named again');
      final double height = tester.getSize(id('graph-search-row-0')).height;
      await tester.tap(id('graph-search-new-0'));
      await tester.pump();
      expect((rig.actions.ran.last as GraphNew).pendingKeys, <String>{shapes.keyOf(divergent)});

      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:v1');
      const hint =
          'A tag is named v1 too. jj reads the name as the tag, so New change here starts on the tag’s commit, pxnqtknr.';
      expect(tester.widget<ZanshinIcon>(glyph).color, ZsColors.of(tester.element(glyph)).warn);
      expect(tester.widget<ZsTooltip>(find.ancestor(of: glyph, matching: find.byType(ZsTooltip)).first).message, hint);
      expect(tester.getSemantics(id('graph-search-row-0')).label, contains(hint));
      expect(tester.getSize(id('graph-search-row-0')).height, height);
      await tester.tap(id('graph-search-new-0'));
      await tester.pump();
      final action = rig.actions.ran.last as GraphNew;
      expect(action.command, 'jj new v1');
      expect(action.pendingKeys, <String>{shapes.keyOf(tagV1)});
    });

    _testWidgets('a row shows its change id with the bold prefix and /n, and finds a divergent change by it', (
      tester,
    ) async {
      final RecordedGraphLayout shapes = recordedFixtureLayout('real-shapes');
      final rig = _Rig()..source.respond = (_) => shapes;
      _rigs.add(rig);
      useShellWindow(tester);
      await tester.pumpWidget(rig.host());
      await tester.pump();
      const change = 'xsytzwlpqyyrxxymnunsotsyzwqylrpm';
      const second = '6f0da20758eb351bc9bc22c5fd04eb23042f0595';
      rig.searchSource
        ..bookmarkList = <Bookmark>[
          const Bookmark(
            name: 'again',
            target: change,
            targetCommitId: second,
            targetPrefixLen: 2,
            targetOffset: 1,
            kind: LocalBookmark(),
            conflicted: false,
            synced: true,
          ),
          const Bookmark(
            name: 'beyond',
            target: 'qqonrsvtpmwl',
            targetCommitId: 'beyond1',
            targetPrefixLen: 3,
            targetOffset: 0,
            kind: LocalBookmark(),
            conflicted: false,
            synced: true,
          ),
        ]
        ..tagList = <Tag>[
          const Tag(
            name: 'again',
            target: change,
            targetCommitId: second,
            targetPrefixLen: 2,
            targetOffset: 1,
            kind: LocalTag(),
            conflicted: false,
            synced: true,
          ),
        ]
        ..find = (expression, limit) => FoundChanges(
          entries: <FoundChange>[
            if (expression.contains('twins'))
              for (final (int offset, String commit) in <(int, String)>[(0, 'beyond1'), (1, 'beyond2')])
                FoundChange(
                  commitId: commit,
                  changeId: 'qqonrsvtpmwl',
                  commitPrefixLen: 2,
                  changePrefixLen: 3,
                  changeOffset: offset,
                ),
          ],
          truncated: false,
          warnings: const <ZanshinWarning>[],
        );
      List<String> marks(int row) => paintedMarks(tester, of: id('graph-search-row-$row'));

      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'c:xsy');
      expect(
        <String>[marks(0).first, marks(1).first],
        unorderedEquals(<String>['*xs*ytzwlp*/0*', '*xs*ytzwlp*/1*']),
      );

      await _type(tester, 'b:again');
      expect(marks(0), contains('*xs*ytzwlp*/1*'));
      final ZsTooltip hint = tester.widget<ZsTooltip>(
        find
            .ancestor(
              of: find.byKey(const ValueKey<String>('graph-search-tag-0')),
              matching: find.byType(ZsTooltip),
            )
            .first,
      );
      expect(hint.message, endsWith('commit, xsytzwlp/1.'));
      expect(hint.changeId, const ZsChangeId(change, prefix: 2, offset: 1));
      expect(tester.getSemantics(id('graph-search-row-0')).label, contains('commit, xsytzwlp/1.'));

      await _type(tester, 'b:beyond');
      expect(marks(0), contains('*qqo*nrsvt*/0*'));

      await _type(tester, 'd:twins');
      expect(
        <String>[marks(1).first, marks(2).first],
        unorderedEquals(<String>['*qqo*nrsvt*/0*', '*qqo*nrsvt*/1*']),
        reason: 'both commits of a divergent change beyond the view',
      );
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(tester.getSemantics(_field()).hint, startsWith('qqonrsvt/'), reason: 'VoiceOver reads the keyboard row');
    });

    for (final (int prefix, String shown, String beyond) in const <(int, String, String)>[
      (3, '*012*34567', '*012*fedcb'),
      (9, '*012345678*', '*012fedcba*'),
      (0, '01234567', '012fedcb'),
    ]) {
      _testWidgets('a hit by commit id sets the unique prefix of $prefix of the commit id off, in the view and beyond '
          'it', (tester) async {
        final _Rig rig = await _start(tester);
        rig.source.respond = (_) => handLayout(
          const <(String, int, int)>[('k0', 1, 0), ('k1', 0, 0)],
          edges: const <(int, int)>[(0, 1)],
          commitIds: const <String>['c0ffee', '0123456789abcdef0123456789abcdef01234567'],
          commitPrefixLengths: <int>[2, prefix],
          operationId: 'op2',
        );
        rig.model.reload();
        await tester.pump();
        rig.searchSource.find = (expression, limit) => FoundChanges(
          entries: <FoundChange>[
            if (expression == '012')
              for (final (String commit, String change) in const <(String, String)>[
                ('0123456789abcdef0123456789abcdef01234567', 'k1'),
                ('012fedcba9876543210fedcba9876543210fedcb', 'qqonrsvtpmwl'),
              ])
                FoundChange(commitId: commit, changeId: change, commitPrefixLen: prefix, changePrefixLen: 2),
          ],
          truncated: false,
          warnings: const <ZanshinWarning>[],
        );
        await tester.tap(_field());
        await _type(tester, 'c:012');
        final List<String> marks = paintedMarks(
          tester,
          of: find.byWidgetPredicate((w) => w is ZsFieldListRow && (w.identifier ?? '').startsWith('graph-search-row')),
        );
        expect(marks, containsAll(<String>[shown, beyond]));
        if (prefix == 3) {
          final ZsColors colors = ZsColors.of(tester.element(id('graph-search-row-0')));
          expect(
            paintedLooks(tester, id('graph-search-row-0')),
            containsAllInOrder(<(String, FontWeight, Color, double)>[
              ('012', FontWeight.w700, colors.text, ZsType.fsMd),
              ('34567', ZsType.id.fontWeight!, colors.textFaint, ZsType.fsMd),
            ]),
            reason: 'the size of the change id beside it',
          );
        }
      });
    }

    for (final inView in <bool>[true, false]) {
      _testWidgets('a remote bookmark and a hit on a commit rewritten since show its /n and go to the card of its '
          'change, ${inView ? 'in' : 'beyond'} the view', (tester) async {
        const change = 'qqonrsvtpmwl';
        for (final query in <String>['b:feature', 'c:old1']) {
          final rig = _Rig()
            ..source.respond = (request) => _layout(extra: inView || request.revset == 'all()', hidden: change);
          _rigs.add(rig);
          rig.searchSource
            ..bookmarkList = <Bookmark>[
              const Bookmark(
                name: 'feature',
                target: change,
                targetCommitId: 'old1',
                targetPrefixLen: 3,
                targetOffset: 1,
                kind: RemoteBookmark('origin', tracked: true),
                conflicted: false,
                synced: false,
              ),
            ]
            ..find = (expression, limit) => FoundChanges(
              entries: <FoundChange>[
                // jj resolves the commit id of a hidden commit.
                if (expression == 'old1')
                  const FoundChange(
                    commitId: 'old1',
                    changeId: change,
                    commitPrefixLen: 2,
                    changePrefixLen: 3,
                    changeOffset: 1,
                  ),
              ],
              truncated: false,
              warnings: const <ZanshinWarning>[],
            );
          useShellWindow(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(rig.host());
          await tester.pump();
          await tester.tap(_field());
          await tester.pump();
          await _type(tester, query);
          if (query.startsWith('b:')) {
            expect(paintedMarks(tester, of: id('graph-search-row-0')), contains('*qqo*nrsvt*/1*'));
          }
          await _key(tester, LogicalKeyboardKey.enter);
          await tester.pump();
          expect(rig.model.selected, change, reason: query);
          expect(rig.search.view, inView ? GraphShownView.defaultSearch : isA<GraphAllView>());
        }
      });
    }

    _testWidgets(
      'a Recent go-to of a divergent commit beyond the view shows its change id with /n, never its commit id',
      (
        tester,
      ) async {
        const change = 'qqonrsvtpmwlqqonrsvtpmwlqqonrsvt';
        const commit = '6f0da20758eb351bc9bc22c5fd04eb23042f0595';
        const gone = 'd08c542fd08c542fd08c542fd08c542fd08c542f';
        final _Rig rig = await _start(
          tester,
          recent: <GraphRecent>[
            const GraphRecentGoTo(commit),
            const GraphRecentGoTo(commit, bookmark: 'deleted'),
            const GraphRecentGoTo(gone),
            const GraphRecentGoTo('k2'),
          ],
        );
        rig.searchSource.find = (expression, limit) => FoundChanges(
          entries: <FoundChange>[
            if (expression.contains('commit_id($commit)'))
              const FoundChange(
                commitId: commit,
                changeId: change,
                commitPrefixLen: 2,
                changePrefixLen: 3,
                changeOffset: 1,
              ),
          ],
          truncated: false,
          warnings: const <ZanshinWarning>[],
        );
        await tester.tap(_field());
        await tester.pump();
        expect(find.byType(ZsFieldListRow), findsOneWidget, reason: 'the commit ids are not named yet');
        await tester.pump(_pause);
        await tester.pump();
        expect(find.byType(ZsFieldListRow), findsNWidgets(3), reason: 'jj no longer knows one of the four');
        expect(paintedMarks(tester, of: id('graph-search-row-0')), contains('*qqo*nrsvt*/1*'));
        expect(paintedMarks(tester, of: id('graph-search-row-1')), contains('*qqo*nrsvt*/1*'));
        expect(paintedMarks(tester).join(), isNot(contains(commit.substring(0, 8))));
      },
    );

    _testWidgets('a Recent go-to of a change beyond the view shows its unique prefix once jj found it', (tester) async {
      const change = 'qqonrsvtpmwlqqonrsvtpmwlqqonrsvt';
      final _Rig rig = await _start(tester, recent: <GraphRecent>[const GraphRecentGoTo(change)]);
      rig.searchSource.find = (expression, limit) => FoundChanges(
        entries: <FoundChange>[
          if (expression.contains('change_id($change)'))
            const FoundChange(commitId: 'c0ffee', changeId: change, commitPrefixLen: 2, changePrefixLen: 3),
        ],
        truncated: false,
        warnings: const <ZanshinWarning>[],
      );
      await tester.tap(_field());
      await tester.pump();
      await tester.pump(_pause);
      await tester.pump();
      expect(paintedMarks(tester, of: id('graph-search-row-0')), contains('*qqo*nrsvt'));
    });

    _testWidgets('a Recent row that arrives late leaves the keyboard row on its entry', (tester) async {
      const commit = '6f0da20758eb351bc9bc22c5fd04eb23042f0595';
      final _Rig rig = await _start(
        tester,
        recent: <GraphRecent>[const GraphRecentGoTo(commit), const GraphRecentGoTo('k1'), const GraphRecentGoTo('k2')],
      );
      rig.searchSource.find = (expression, limit) => const FoundChanges(
        entries: <FoundChange>[
          FoundChange(
            commitId: commit,
            changeId: 'qqonrsvtpmwlqqonrsvtpmwlqqonrsvt',
            commitPrefixLen: 2,
            changePrefixLen: 3,
            changeOffset: 1,
          ),
        ],
        truncated: false,
        warnings: <ZanshinWarning>[],
      );
      await tester.tap(_field());
      await tester.pump();
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(find.byType(ZsFieldListRow), findsNWidgets(2));
      await tester.pump(_pause);
      await tester.pump();
      expect(find.byType(ZsFieldListRow), findsNWidgets(3), reason: 'the first entry arrived');
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.model.selected, 'k2');
    });

    _testWidgets('⌘↩ on a row without New does nothing; plain ↩ still picks', (tester) async {
      final _Rig rig = await _start(tester);
      await tester.tap(_field());
      await _type(tester, 'c: k2');
      expect(find.text('⌘↵'), findsNothing);
      await metaEnter(tester);
      expect(rig.actions.ran, isEmpty);
      expect(find.byType(ZsFieldListRow), findsWidgets, reason: 'the list stays open');
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.model.selected, 'k2');
    });

    _testWidgets('an untracked remote ref: the "untracked" pill, Track and New; Track runs jj bookmark track', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.bookmarkList = <Bookmark>[
        localBookmark('main', 'k1'),
        remoteBookmark('main', 'git', 'k1'),
        remoteBookmark('release/1.4.x', 'origin', 'k2', tracked: false),
      ];
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:ma');
      expect(find.text('main@git'), findsNothing, reason: "jj's Git mirror is no remote");
      expect(buttons(tester), <String>['graph-search-new-0'], reason: 'a local ref has no Track');
      await _type(tester, 'b:rel');
      expect(find.text('untracked'), findsOneWidget);
      expect(buttons(tester), <String>['graph-search-track-0', 'graph-search-new-0']);
      expect(tester.widget<ZsTooltip>(_tooltip(_trackBookmarkTip)).cmd, 'jj bookmark track release/1.4.x@origin');
      await tester.tap(id('graph-search-track-0'));
      await tester.pump();
      expect(rig.actions.ran.single.command, 'jj bookmark track release/1.4.x@origin');
      expect(find.byType(ZsFieldListRow), findsNothing);
    });

    _testWidgets('an untracked remote tag: Track runs jj tag track; New runs jj new on name@remote', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.tagList = <Tag>[remoteTag('v1.5.0', 'origin', 'k2', tracked: false)];
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 't:v1.5');
      expect(tester.widget<ZsTooltip>(_tooltip(_trackTagTip)).cmd, 'jj tag track v1.5.0@origin');
      expect(tester.widget<ZsTooltip>(_tooltip(_newHereTip)).cmd, 'jj new v1.5.0@origin');
      await tester.tap(id('graph-search-track-0'));
      await tester.pump();
      expect(rig.actions.ran.single.command, 'jj tag track v1.5.0@origin');
    });

    _testWidgets('while a failed load stands the buttons are disabled and name it', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.bookmarkList = features;
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:feat');
      rig.source.respond = (_) => throw const ZanshinFfiException('jj.config_error', 'broken');
      rig.model.reload();
      await tester.pump();
      await tester.pump();
      final ZsIconButton add = tester.widget(
        find.ancestor(of: id('graph-search-new-0'), matching: find.byType(ZsIconButton)),
      );
      expect((add.onPressed, add.disabledReason), (null, 'The graph could not be loaded'));
    });

    _testWidgets('while an action runs the buttons are disabled with the reason and ⌘↩ runs nothing', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.bookmarkList = features;
      rig.actions.gate = Completer<void>();
      unawaited(rig.model.run(const GraphNew(parents: <String>['k0'])));
      await tester.pump();
      expect(rig.model.actionsEnabled, isFalse);
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'b:feat');
      final Finder new0 = id('graph-search-new-0');
      final Finder rows = find.byType(ZsFieldListRow);
      final List<GraphAction> ran = rig.actions.ran;
      final ZsIconButton add = tester.widget(find.ancestor(of: new0, matching: find.byType(ZsIconButton)));
      expect(add.onPressed, isNull);
      expect(add.disabledReason, 'Another action is running');
      expect(
        tester.widget<ZsTooltip>(find.byWidgetPredicate((w) => w is ZsTooltip && w.cmd == 'jj new feature/auth-flow')),
        isA<ZsTooltip>().having((t) => t.message, 'message', 'Another action is running'),
      );
      expect(find.text('⌘↵'), findsNothing, reason: '⌘↩ runs nothing while busy: the footer offers no ⌘↵');
      await metaEnter(tester);
      expect(ran, isEmpty);
      expect(rows, findsWidgets, reason: 'nothing ran: the list stays open');
      final String? selected = rig.model.selected;
      await tester.tap(new0);
      await tester.pump();
      expect(rig.model.selected, selected, reason: "a click on the disabled button does not reach the row's pick");
      expect(rows, findsWidgets);
      expect(ran, isEmpty);
      rig.actions.gate!.complete();
      await tester.pump();
    });

    _testWidgets('a Recent tag go-to reopens as a tag: its icon, New, ↩ to where the tag is now, tag kept', (
      tester,
    ) async {
      final _Rig rig = await _start(
        tester,
        recent: <GraphRecent>[const GraphRecentGoTo('k3', bookmark: 'v1.4.2', tag: true)],
      );
      rig.searchSource.tagList = <Tag>[localTag('v1.4.2', 'k1')];
      await tester.tap(_field());
      await tester.pump();
      await tester.pump();
      expect(_rows(tester).single.icon, ZI.tag);
      expect(buttons(tester), <String>['graph-search-new-0']);
      expect(tester.widget<ZsTooltip>(_tooltip(_newHereTip)).cmd, 'jj new v1.4.2');
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.model.selected, 'k1');
      expect(rig.store.loadRecent().first, const GraphRecentGoTo('k1', bookmark: 'v1.4.2', tag: true));
    });

    _testWidgets('a Recent ref that is gone goes to its recorded change and shows no buttons', (tester) async {
      final _Rig rig = await _start(tester, recent: <GraphRecent>[const GraphRecentGoTo('k3', bookmark: 'old-name')]);
      await tester.tap(_field());
      await tester.pump();
      await tester.pump();
      expect(find.text('old-name'), findsOneWidget);
      expect(buttons(tester), isEmpty);
      expect(find.text('⌘↵'), findsNothing);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(rig.model.selected, 'k3');
    });
  });

  test('a stored non-default view reaches the first request through GraphPreferences', () async {
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_search_prefs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final SettingsStore settings = await SettingsStore.load(File('${dir.path}/settings.json'));
    final source = ScriptedGraphSource();
    final model = GraphViewModel();
    final search = GraphSearchController(
      model: model,
      source: FakeGraphSearchSource(),
      store: MemoryGraphSearchStore(view: const GraphAllView()),
    );
    final preferences = GraphPreferences(settings)..init(model, source, revset: search.revset);
    await Future<void>.delayed(Duration.zero);
    expect(source.requests.first.revset, 'all()');
    preferences.dispose();
    search.dispose();
    model.dispose();
  });

  group('counts', () {
    _testWidgets('requested once per (operation, expression) after the pause; a zero count dims its row', (
      tester,
    ) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.count = (e) =>
          RevsetCount(n: e.startsWith('author') ? 0 : 12000, capped: !e.startsWith('author'), error: null);
      final Finder field = _field();
      await tester.tap(field);
      await tester.enterText(field, 'lena');
      await tester.pump();
      expect(rig.searchSource.countCalls, isEmpty, reason: 'rows render before their counts');
      expect(find.text('Lena König'), findsOneWidget);
      await tester.pump(_pause);
      await tester.pump();
      expect(rig.searchSource.countCalls.single.operationId, 'op1');
      expect(rig.searchSource.countCalls.single.expressions, <String>[
        'author(exact:"Lena König")',
        'description(substring-i:"lena")',
      ]);
      expect(find.text('10,000+ changes'), findsOneWidget);
      expect(find.ancestor(of: find.text('Lena König'), matching: find.byType(Opacity)), findsWidgets);
      await _type(tester, 'lenax');
      await _type(tester, 'lena');
      expect(
        rig.searchSource.countCalls.expand((c) => c.expressions).where((e) => e.startsWith('author')),
        hasLength(1),
      );
    });

    _testWidgets('a File row is counted only as the keyboard row', (tester) async {
      final _Rig rig = await _start(tester);
      rig.searchSource.paths = <String>['lib/cache.dart'];
      await tester.tap(_field());
      await tester.pump();
      await _type(tester, 'f: lib');
      List<String> counted() => rig.searchSource.countCalls.expand((c) => c.expressions).toList();
      final List<String> onType = counted();
      expect(onType, <String>['files(cwd:"lib/")']);
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await tester.pump(_pause);
      await tester.pump();
      final List<String> onArrowDown = counted();
      expect(onArrowDown, <String>['files(cwd:"lib/")', 'files(file:"lib/cache.dart")']);
    });
  });

  _testWidgets('a revset error: jj\'s message in the footer, the span underlined at UTF-16 offsets', (tester) async {
    final _Rig rig = await _start(tester);
    rig.source.respond = (request) => request.revset.startsWith('author')
        ? throw const ZanshinFfiException.withReport(
            'jj.revset_parse_error',
            ' --> 1:20\n  |\n1 | author("Lena König")\n  |                    ^---',
            precondition: null,
            warnings: <ZanshinWarning>[],
            // `König"` from byte 19 ("ö" is two bytes), 7 bytes long.
            revsetError: RevsetErrorDetail(
              kind: RevsetErrorKind.syntaxError,
              span: RevsetSpan(offset: 19, length: 7),
              symbol: null,
              candidates: <String>[],
              message: 'Syntax error at 20: expected <EOI>',
            ),
          )
        : _layout();
    rig.search.apply(GraphFilter.author('Lena König'));
    await tester.pump();
    expect(rig.model.revsetError, isNotNull);
    expect(rig.model.layout, isNotNull, reason: 'the graph keeps its last layout');
    await tester.tap(_field());
    await tester.pump();
    // Story 10.30 follow-up: the one-line message, never jj's pest render in `context`.
    expect(find.text('Syntax error at 20: expected <EOI>'), findsOneWidget);
    expect(find.textContaining('-->'), findsNothing);
    final RichText span = tester.widget<RichText>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('graph-search-error-span')),
        matching: find.byType(RichText),
      ),
    );
    final underlined = <String>[];
    span.text.visitChildren((s) {
      if (s is TextSpan && s.style?.decoration == TextDecoration.underline) {
        underlined.add(s.text!);
      }
      return true;
    });
    expect(underlined, <String>['König"']);
  });

  group('shortcuts', () {
    _testWidgets('⌘F is the menu\'s alone: the shortcuts ignore it, Edit › Find focuses the field, text selected', (
      tester,
    ) async {
      final _Rig rig = await _start(tester, view: GraphFilterView(GraphFilter.author('Lena König')));
      rig.plain.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      final TextField field = tester.widget<TextField>(_field());
      final FocusNode focus = field.focusNode!;
      expect(focus.hasFocus, isFalse, reason: 'the menu bar owns ⌘F (Story 10.12)');
      expect(rig.search.focusField(), isTrue);
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      expect(field.controller!.selection, const TextSelection(baseOffset: 0, extentOffset: 10));
    });

    _testWidgets('/ outside a text field focuses the field; inside one it does not', (tester) async {
      final _Rig rig = await _start(tester);
      final Finder field = _field();
      await tester.tap(find.byType(ZsTextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pump();
      final TextField fromTextField = tester.widget<TextField>(field);
      expect(fromTextField.focusNode!.hasFocus, isFalse);
      rig.plain.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pump();
      final TextField fromOutside = tester.widget<TextField>(field);
      expect(fromOutside.focusNode!.hasFocus, isTrue);
    });

    _testWidgets('? (Shift + slash) does not focus the field', (tester) async {
      final _Rig rig = await _start(tester);
      rig.plain.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(tester.widget<TextField>(_field()).focusNode!.hasFocus, isFalse);
    });
  });

  test('ProjectSearchStore keeps the view and Recent on the registry entry, per repository', () async {
    final Directory dir = Directory.systemTemp.createTempSync('zanshin_graph_search');
    addTearDown(() => dir.deleteSync(recursive: true));
    final SettingsStore settings = await SettingsStore.load(File('${dir.path}/settings.json'));
    addTearDown(() => settings.settled);
    await settings.update(
      (s) => s.copyWith(
        projects: const ProjectsSettings(
          projects: <ProjectEntry>[
            ProjectEntry(path: '/a', name: 'a'),
            ProjectEntry(path: '/b', name: 'b'),
          ],
        ),
      ),
    );
    final a = ProjectSearchStore(settings, '/a');
    final b = ProjectSearchStore(settings, '/b');
    a
      ..saveView(const GraphAllView())
      ..saveRecent(<GraphRecent>[const GraphRecentGoTo('kx', bookmark: 'main')]);
    expect(a.loadView(), const GraphAllView());
    expect(a.loadRecent(), <GraphRecent>[const GraphRecentGoTo('kx', bookmark: 'main')]);
    expect(b.loadView(), GraphShownView.defaultSearch);
    expect(b.loadRecent(), isEmpty);
    final outside = ProjectSearchStore(settings, '/c')..saveView(const GraphAllView());
    expect(outside.loadView(), const GraphAllView());
    expect(settings.value.projects.projects.map((p) => p.path), <String>['/a', '/b']);
    unawaited(Future<void>.value());
  });
}

class _Rig {
  _Rig({
    GraphShownView view = GraphShownView.defaultSearch,
    List<GraphRecent>? recent,
    AppSettings? settings,
    this.onEdit,
  }) : settings = settings == null ? null : ValueNotifier<AppSettings>(settings) {
    source.respond = respond;
    store = MemoryGraphSearchStore(view: view, recent: recent);
    search = GraphSearchController(model: model, source: searchSource, store: store, settings: this.settings);
    model.init(source, actions: actions, clock: () => DateTime.utc(2026, 10, 31), revset: search.revset);
  }

  /// The runner's actions; [_GatedActions.gate] holds one running (Story 10.47).
  final actions = _GatedActions();

  /// The jj log configurations (Story 10.22), or none.
  final ValueNotifier<AppSettings>? settings;

  /// Edit Configurations…, or null (disabled).
  final VoidCallback? onEdit;

  final source = ScriptedGraphSource();
  final searchSource = FakeGraphSearchSource();
  final model = GraphViewModel();
  final shell = ShellController();
  final other = ZsTextEditingController();
  final plain = FocusNode(debugLabel: 'plain');
  late final MemoryGraphSearchStore store;
  late final GraphSearchController search;

  GraphLayoutReply respond = (request) => _layout(extra: request.revset == 'all()');

  Widget host() => shellHost(
    GraphSearchShortcuts(
      search: search,
      child: Focus(
        focusNode: plain,
        child: FloatingShell(
          controller: shell,
          graph: GraphView(model: model),
          view: GraphSearchField(search: search, onEditConfigurations: onEdit),
          newChange: SizedBox(
            width: 120,
            child: ZsTextField(controller: other, label: 'Other'),
          ),
        ),
      ),
    ),
  );

  void dispose() {
    search.dispose();
    settings?.dispose();
    model.dispose();
    shell.dispose();
    other.dispose();
    plain.dispose();
  }
}

/// [RecordingGraphActions] whose runs wait on [gate] while it is set, before they are recorded.
class _GatedActions extends RecordingGraphActions {
  @override
  Future<MutationResult> run(GraphAction action) async {
    await gate?.future;
    return super.run(action);
  }
}

final _rigs = <_Rig>[];

/// `k0` (@) … `k3`, newest first; `k1` is Lena König's "Fix cache"; [extra] adds `hid1` (what `all()` shows more).
GraphLayout _layout({bool extra = false, String op = 'op1', String hidden = 'hid1'}) {
  final keys = <String>['k0', 'k1', 'k2', 'k3', if (extra) hidden];
  return handLayout(
    <(String, int, int)>[for (var i = 0; i < keys.length; i++) (keys[i], keys.length - 1 - i, 0)],
    edges: <(int, int)>[for (var i = 0; i + 1 < keys.length; i++) (i, i + 1)],
    workingCopy: 0,
    commitIds: <String>[for (final String k in keys) 'c$k'],
    prefixLengths: <int>[for (final _ in keys) 2],
    operationId: extra ? 'op-all' : op,
    contents: <GraphCommitContent?>[for (final String k in keys) _layoutContent(k)],
  );
}

/// The content of [_layout]'s card [k].
GraphCommitContent _layoutContent(String k) => GraphCommitContent(
  subject: k == 'k1' ? 'Fix cache' : 'Work $k',
  // k3 has no author: its row reads the date alone.
  authorName: k == 'k1' ? 'Lena König' : (k == 'k3' ? '' : 'Ralph'),
  authorEmail: k == 'k1' ? 'lena@x.org' : (k == 'k3' ? '' : 'ralph@x.org'),
  // Two days before the rig's clock.
  timestampMs: k == 'k1' || k == 'k3' ? DateTime.utc(2026, 10, 29).millisecondsSinceEpoch : null,
);

Future<_Rig> _start(
  WidgetTester tester, {
  Size window = shellWindow,
  GraphShownView? view,
  List<GraphRecent>? recent,
  AppSettings? settings,
  VoidCallback? onEdit,
}) async {
  useShellWindow(tester, window);
  final rig = _Rig(view: view ?? GraphShownView.defaultSearch, recent: recent, settings: settings, onEdit: onEdit);
  _rigs.add(rig);
  await tester.pumpWidget(rig.host());
  await tester.pump();
  return rig;
}

void _testWidgets(
  String description,
  WidgetTesterCallback body, {
  TestVariant<Object?> variant = const DefaultTestVariant(),
}) => testWidgets(description, variant: variant, (tester) async {
  await body(tester);
  await tester.pumpWidget(const SizedBox());
  for (final _Rig rig in _rigs) {
    rig.dispose();
  }
  _rigs.clear();
});

/// The field with "lena" typed and its suggestions open.
Future<_Rig> _startTyped(WidgetTester tester) async {
  final _Rig rig = await _start(tester);
  await tester.tap(_field());
  await _type(tester, 'lena');
  expect(_rows(tester), isNotEmpty);
  return rig;
}

/// Presses ⌃↩. Flutter must report it handled: AppKit's text input inserts a line separator for a key left to it.
Future<void> _controlReturn(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.enter), isTrue);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

/// Lets a picked menu row blink and run.
Future<void> _afterBlink(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

TextSelection _selection(WidgetTester tester) => tester.widget<TextField>(_field()).controller!.selection;

bool _hasFocus(WidgetTester tester) => tester.widget<TextField>(_field()).focusNode!.hasPrimaryFocus;

/// The sentences of a ref row's New change here and Track tooltips, above their commands.
const _newHereTip = 'Starts an empty change on top of the commit this points at.';
const _trackBookmarkTip =
    'Makes a local bookmark of this name follow this remote one: a fetch moves it (Git: upstream tracking).';
const _trackTagTip = 'Makes a local tag of this name follow this remote one: a fetch moves it.';
Finder _tooltip(String message) => find.byWidgetPredicate((w) => w is ZsTooltip && w.message == message);
Finder _field() => find.descendant(of: find.byType(GraphSearchField), matching: find.byType(TextField));
String _fieldText(WidgetTester tester) => tester.widget<TextField>(_field()).controller!.text;
Finder _pill() => find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == 'graph-search-pill');

List<ZsFieldListRow> _rows(WidgetTester tester) =>
    tester.widgetList<ZsFieldListRow>(find.byType(ZsFieldListRow)).toList();

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_field(), text);
  await tester.pump();
  await tester.pump(_pause);
  await tester.pump();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}
