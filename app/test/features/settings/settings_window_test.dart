// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:zanshin/src/features/graph/graph_actions.dart' show GraphBookmarkTrack;
import 'package:zanshin/src/features/graph/project_files.dart' show DetectEditors;
import 'package:zanshin/src/features/settings/immutable_heads.dart';
import 'package:zanshin/src/features/settings/settings_general_tab.dart';
import 'package:zanshin/src/features/settings/settings_group.dart';
import 'package:zanshin/src/features/settings/settings_row.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart';
import 'package:zanshin/src/features/settings/settings_window_state.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/window_zoom_box.dart' show bindWindowZoom;
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart'
    show
        ZI,
        ZanshinIcon,
        ZsAppearance,
        ZsChangeId,
        ZsDensity,
        ZsNamiMark,
        ZsRoot,
        ZsScrollArea,
        ZsSwitch,
        ZsTooltip,
        ZsType;

import '../../helpers/bold_marks.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/settings_rig.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();

  group('General', () {
    testWidgets('the scope line names the user config; preferences write the store and the theme', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);

      expect(find.textContaining('/Users/me/.config/jj/config.toml', findRichText: true), findsOneWidget);
      expect(find.textContaining('For Zanshin on this Mac', findRichText: true), findsOneWidget);
      expect(
        boldMarks(
          tester.widget<Text>(find.byKey(const ValueKey<String>('settings-scope'))).textSpan!,
          weight: ZsType.fwSemibold,
        ),
        startsWith('For *Zanshin* on this Mac · '),
      );
      expect(find.textContaining('View options', findRichText: true), findsOneWidget);

      await tester.tap(find.text('Night'));
      await rig.settle();
      final AppSettings afterNight = rig.store.value;
      expect(afterNight.appearance.themeMode, ThemeMode.dark);

      await tester.tap(find.text('Comfy'));
      await tester.tap(find.text('Zanshin'));
      await tester.tap(find.text('Side by side'));
      await rig.tap('settings-hide-controls');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      final AppSettings afterPicks = rig.store.value;
      expect(afterPicks.appearance.density, DensitySetting.comfy);
      expect(afterPicks.appearance.accentSource, AccentSource.zanshin);
      expect(afterPicks.general.diffLayout, DiffLayoutSetting.sideBySide);
      expect(afterPicks.general.hideControls, isFalse);
      expect(rig.calls, isEmpty, reason: 'app preferences are not jj config');
    });

    testWidgets('Changed words: a switch, on by default, writes general.diffWordMarks and no jj config (Story 5.14)', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      expect(rig.store.value.general.diffWordMarks, isTrue);
      expect(find.text('Changed words'), findsOneWidget);
      expect(find.text('Marks the words that changed inside a line, where jj diff underlines them.'), findsOneWidget);
      final Finder marks = find.byWidgetPredicate((w) => w is ZsSwitch && w.identifier == 'settings-diff-marks');
      expect(tester.widget<ZsSwitch>(marks).value, isTrue);
      for (final on in <bool>[false, true]) {
        await rig.tap('settings-diff-marks');
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await rig.settle();
        final AppSettings afterTap = rig.store.value;
        expect(afterTap.general.diffWordMarks, on);
      }
      expect(rig.calls, isEmpty, reason: 'an app preference, not jj config');
    });

    testWidgets('Scroll sides together: a switch under Layout, on by default, writes general.diffScrollTogether, '
        'follows a write from elsewhere', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      expect(rig.store.value.general.diffScrollTogether, isTrue);
      expect(find.text('Scroll sides together'), findsOneWidget);
      expect(find.text('Side by side: one horizontal scroll moves both sides.'), findsOneWidget);
      final Finder together = find.byWidgetPredicate(
        (w) => w is ZsSwitch && w.identifier == 'settings-diff-scroll-together',
      );
      expect(tester.widget<ZsSwitch>(together).value, isTrue);
      final double layout = tester.getTopLeft(rig.id('settings-diff-layout')).dy;
      expect(tester.getTopLeft(together).dy, greaterThan(layout));
      expect(tester.getTopLeft(together).dy, lessThan(tester.getTopLeft(rig.id('settings-code-font')).dy));
      for (final on in <bool>[false, true]) {
        await rig.tap('settings-diff-scroll-together');
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await rig.settle();
        expect(rig.store.value.general.diffScrollTogether, on);
        expect(tester.widget<ZsSwitch>(together).value, on);
      }
      unawaited(rig.store.update((s) => s.copyWith.general(diffScrollTogether: false)));
      await rig.settle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await rig.settle();
      expect(tester.widget<ZsSwitch>(together).value, isFalse, reason: 'a write from elsewhere');
      expect(rig.calls, isEmpty, reason: 'an app preference, not jj config');
    });

    testWidgets(
      'Density says it is space only; the Zoom row offers the steps and writes appearance.zoom (Story 11.20)',
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);

        expect(find.text('Space between rows and cards. Text keeps its size.'), findsOneWidget);
        expect(find.text('Text and everything with it, in every window. ⌘+ ⌘− ⌘0'), findsOneWidget);
        expect(find.text('100% (Actual Size)'), findsOneWidget);

        await rig.tap('settings-zoom');
        await rig.settle();
        for (final label in <String>['90%', '110%', '125%', '150%']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        await tester.tap(find.text('125%'));
        // The picked row blinks before it applies.
        await tester.pump(const Duration(seconds: 1));
        await rig.settle();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        expect(rig.store.value.appearance.zoom, 125);
        expect(rig.calls, isEmpty, reason: 'an app preference, not jj config');
      },
    );

    testWidgets('Appearance ends with Show and Hide tooltips after; a choice writes the timing (Story 11.32)', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      double top(String identifier) => tester.getRect(rig.id(identifier)).top;
      expect(top('settings-accent'), lessThan(top('settings-tooltip-show')));
      expect(top('settings-tooltip-show'), lessThan(top('settings-tooltip-hide')));
      expect(top('settings-tooltip-hide'), lessThan(top('settings-hide-controls')), reason: 'the last rows');
      expect(find.text('How long the pointer rests on a control before its tooltip shows.'), findsOneWidget);
      expect(
        find.text('Even while the pointer stays. Leave the control and come back to see it again.'),
        findsOneWidget,
      );
      expect(find.text('0.7 s · default'), findsOneWidget);
      expect(find.text('5 s · default'), findsOneWidget);

      Future<void> pick(String identifier, String label, {List<String> offered = const <String>[]}) async {
        await rig.tap(identifier);
        await rig.settle();
        for (final shown in offered) {
          expect(find.text(shown), findsOneWidget, reason: shown);
        }
        await tester.tap(find.text(label).last);
        // The picked row blinks before it applies.
        await tester.pump(const Duration(seconds: 1));
        await rig.settle();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        // The list fades out.
        await tester.pump(const Duration(seconds: 1));
        await rig.settle();
      }

      await pick('settings-tooltip-show', '1.5 s', offered: <String>['0.3 s', '0.5 s', '1 s', '1.5 s', '2 s']);
      expect(rig.store.value.appearance.tooltipShowMs, 1500);
      await pick('settings-tooltip-hide', 'Never');
      expect(rig.store.value.appearance.tooltipHideMs, 0);
      await pick('settings-tooltip-hide', '30 s');
      expect(rig.store.value.appearance.tooltipHideMs, 30000);
      expect(rig.calls, isEmpty, reason: 'an app preference, not jj config');

      // Hand-edited values: off the list shows "—", a hide of 0 or less shows Never.
      Future<void> store({int show = 700, int hide = 5000}) async {
        unawaited(rig.store.update((s) => s.copyWith.appearance(tooltipShowMs: show, tooltipHideMs: hide)));
        await rig.settle();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await rig.settle();
      }

      Finder shows(String identifier, String text) =>
          find.descendant(of: rig.id(identifier), matching: find.text(text));
      await store(show: 800);
      expect(shows('settings-tooltip-show', '—'), findsOneWidget, reason: 'a hand-edited off-list value');
      await store(hide: -1);
      expect(shows('settings-tooltip-hide', 'Never'), findsOneWidget, reason: 'a hide below 0 is Never');
      await store(hide: 4000);
      expect(shows('settings-tooltip-hide', '—'), findsOneWidget, reason: 'a hand-edited off-list hide');
    });

    testWidgets('a settings row gains the density step: its minimum and half the step above and below', (tester) async {
      Future<(double, double)> row(ZsDensity density, {String? hint}) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ZsRoot(
              appearance: ZsAppearance(density: density),
              // No size limit, as in a settings group (the SizedBox fixes the width): the row takes its own height.
              child: UnconstrainedBox(
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(
                  width: 500,
                  child: SettingsRow(
                    label: 'Label',
                    hint: hint,
                    child: const SizedBox(key: ValueKey<String>('control'), width: 40, height: 20),
                  ),
                ),
              ),
            ),
          ),
        );
        final Rect rect = tester.getRect(find.byType(SettingsRow));
        return (rect.height, tester.getRect(find.text('Label')).top - rect.top);
      }

      expect((await row(ZsDensity.compact)).$1, 46);
      expect((await row(ZsDensity.comfy)).$1, 52, reason: 'min 46 + 6');
      final (double compactHeight, double compactTop) = await row(ZsDensity.compact, hint: 'A hint on its line.');
      final (double comfyHeight, double comfyTop) = await row(ZsDensity.comfy, hint: 'A hint on its line.');
      expect(comfyTop - compactTop, 3, reason: 'padding 8 + 3');
      expect(comfyHeight - compactHeight, 6, reason: 'a row with a hint grows too');
    });

    testWidgets('Name writes once at user scope on ↩; an unchanged blur writes nothing; the author fact shows', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.configEntries['user.name'] = <ConfigEntry>[_entry('user.name', '"Ralph"', ConfigValueSource.user)];
      rig.env.workingCopyAuthor = const WorkingCopyAuthor(name: 'Ralph', email: 'old@example.com');
      var writes = 0;
      rig.env.configWrites.addListener(() => writes++);
      await rig.pump(target: SettingsTarget.general);

      await tester.tap(rig.field('settings-user-name'));
      await rig.settle();
      FocusManager.instance.primaryFocus?.unfocus();
      await rig.settle();
      expect(rig.calls, isEmpty, reason: 'the text is the value read');

      await rig.submit('settings-user-name', 'Ralph Stein');
      expect(rig.calls, <String>['set user user.name "Ralph Stein"']);
      expect(writes, 1, reason: 'the Projects footer reads again');
      expect(
        find.text('@ keeps the author Ralph <old@example.com>. jj metaedit --update-author changes it.'),
        findsOneWidget,
      );

      FocusManager.instance.primaryFocus?.unfocus();
      await rig.settle();
      expect(rig.calls, hasLength(1), reason: 'the blur after the write changes nothing');
    });

    testWidgets('a failed write shows its error on the row and keeps the text', (tester) async {
      final rig = _Rig(tester);
      rig.env.configFailure = const ZanshinFfiException('jj.config_error', 'Failed to write the config');
      await rig.pump(project: false);

      await rig.submit('settings-user-email', 'me@example.com');

      expect(find.text('Failed to write the config'), findsWidgets);
      expect(tester.widget<EditableText>(rig.field('settings-user-email')).controller.text, 'me@example.com');
    });

    testWidgets("a failed write with a diagram of jj's: the field, which cannot scroll it, says the reason in words", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.configFailure = ZanshinFfiException('jj.config_error', wideJjError);
      await rig.pump(project: false);

      await rig.submit('settings-user-email', 'me@example.com');

      expect(find.text(wideJjErrorSpoken), findsOneWidget);
      expect(find.textContaining('^---'), findsNothing);
      expect(tester.getSemantics(rig.id('settings-user-email')), isSemantics(hint: wideJjErrorSpoken));
    });

    testWidgets('an edited field writes once when it loses focus', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      final Finder email = rig.field('settings-user-email');

      await tester.tap(email);
      await rig.settle();
      await tester.enterText(email, 'me@example.com');
      await rig.settle();
      expect(rig.calls, isEmpty, reason: 'typing writes nothing');

      FocusManager.instance.primaryFocus?.unfocus();
      await rig.settle();
      expect(rig.calls, <String>['set user user.email "me@example.com"']);
    });

    testWidgets('Name and Email send their text as a TOML string, so jj stores it as typed', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);

      await rig.submit('settings-user-name', 'Jane Doe [C]');
      await rig.submit('settings-user-email', r'a\b');
      expect(rig.calls, <String>['set user user.name "Jane Doe [C]"', r"set user user.email 'a\b'"]);
    });

    testWidgets('without an author fact the General tab ends with Identity: no gap after it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      final Rect identity = tester.getRect(_group('Identity'));
      expect(tester.getRect(find.byType(SettingsGeneralTab)).bottom, identity.bottom);
    });
  });

  group("Diffs: jj's color-words keys (Story 5.12)", () {
    const context = 'diff.color-words.context';
    const conflict = 'diff.color-words.conflict';
    const inline = 'diff.color-words.max-inline-alternation';
    const contextHint = 'Unchanged lines shown around each part.';
    const inlineHint =
        'How often a line may switch between removed and added words before it shows as an old and a new line. '
        'Experimental in jj.';

    // Opens the select [identifier] and picks the row [label].
    Future<void> pick(WidgetTester tester, _Rig rig, String identifier, String label) async {
      await rig.tap(identifier);
      await rig.settle();
      await tester.tap(find.text(label).last);
      // The picked row blinks before it applies.
      await tester.pump(const Duration(seconds: 1));
      await rig.settle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      // The list fades out.
      await tester.pump(const Duration(seconds: 1));
      await rig.settle();
    }

    double top(_Rig rig, String identifier) => rig.tester.getRect(rig.id(identifier)).top;

    // The General tab of [rig]'s window alone, its editors detected by [editors], over a view model of its own: the
    // window's goes with the window, and the editor's choice lives in the view model.
    Future<void> pumpGeneral(WidgetTester tester, _Rig rig, DetectEditors editors) async {
      final SettingsGeneralTab tab = tester.widget<SettingsGeneralTab>(find.byType(SettingsGeneralTab));
      final SettingsViewModel window = tab.vm;
      final vm = SettingsViewModel.withReads(
        store: window.store,
        environment: window.environment,
        session: window.session,
        graph: window.graph,
        codeFonts: window.codeFonts,
        readsOf: (_) => rig.reads,
      );
      addTearDown(vm.dispose);
      await tester.pumpWidget(
        shellHost(
          ListenableBuilder(
            // As the window does: the tab follows the view model and the store.
            listenable: Listenable.merge(<Listenable>[vm, rig.store]),
            builder: (context, _) => SingleChildScrollView(
              child: SettingsGeneralTab(vm: vm, authorFacts: tab.authorFacts, editors: editors),
            ),
          ),
        ),
      );
      await rig.settle();
    }

    testWidgets("fresh config: jj's defaults, no source note, each row shows its key; no Conflicts row", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      expect(find.text('3'), findsOneWidget, reason: 'Context lines');
      expect(find.text(contextHint), findsOneWidget);
      expect(find.text(context), findsOneWidget);
      expect(find.text('Up to 3'), findsOneWidget);
      expect(find.text(inline), findsOneWidget);
      expect(find.text(inlineHint), findsOneWidget);
      // Story 5.14: the diff still reads `diff.color-words.conflict`, but no row writes it.
      expect(find.text('Conflicts'), findsNothing);
      expect(find.text(conflict), findsNothing);
      expect(rig.id('settings-diff-conflict'), findsNothing);
      expect(rig.calls, isEmpty);
    });

    testWidgets('the rows run Layout, Whitespace, Changed words, Inline changes, Context lines', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      final List<double> rows = <String>[
        'settings-diff-layout',
        'settings-diff-whitespace',
        'settings-diff-marks',
        'settings-diff-inline',
        'settings-diff-context',
      ].map((id) => top(rig, id)).toList();
      expect(rows, List<double>.of(rows)..sort());
      expect(rows.toSet(), hasLength(5));
    });

    group('Code font and Code size', () {
      const builtIn = 'JetBrains Mono · built in';

      testWidgets('they sit right after Layout: the built-in font and 11 pt · default', (tester) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);
        final List<double> rows = <String>[
          'settings-diff-layout',
          'settings-code-font',
          'settings-code-size',
          'settings-diff-whitespace',
        ].map((id) => top(rig, id)).toList();
        expect(rows, List<double>.of(rows)..sort());
        expect(rows.toSet(), hasLength(4));
        expect(find.text(builtIn), findsOneWidget);
        expect(find.text('11 pt · default'), findsOneWidget);
        expect(find.text('The monospaced fonts on this Mac.'), findsOneWidget);
        expect(find.text('Diffs and the config file. Zoom scales it like everything else.'), findsOneWidget);
      });

      testWidgets('a pick writes codeFont and codeSize; the built-in font writes null; no jj config', (tester) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);

        await pick(tester, rig, 'settings-code-font', 'Menlo');
        final AppSettings afterFont = rig.store.value;
        expect(afterFont.general.codeFont, 'Menlo');
        await pick(tester, rig, 'settings-code-size', '14 pt');
        final AppSettings afterSize = rig.store.value;
        expect(afterSize.general.codeSize, 14);
        expect(find.text('14 pt'), findsOneWidget);
        await pick(tester, rig, 'settings-code-font', builtIn);
        final AppSettings afterBuiltIn = rig.store.value;
        expect(afterBuiltIn.general.codeFont, isNull);
        expect(rig.calls, isEmpty);
      });

      testWidgets('a saved font the Mac lacks shows as not installed and stays saved', (tester) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);
        await tester.runAsync(() => rig.store.update((s) => s.copyWith.general(codeFont: 'Gone Mono')));
        await rig.settle();
        expect(find.text('Gone Mono · not installed'), findsOneWidget);
        expect(find.text('Gone Mono is not installed. The code uses JetBrains Mono.'), findsOneWidget);
        expect(find.text('The monospaced fonts on this Mac.'), findsNothing);
        expect(rig.store.value.general.codeFont, 'Gone Mono');
      });

      testWidgets('while the list is unknown the saved font shows plain', (tester) async {
        final rig = _Rig(tester)..codeFamilies = null;
        await rig.pump(project: false);
        await tester.runAsync(() => rig.store.update((s) => s.copyWith.general(codeFont: 'Gone Mono')));
        await rig.settle();
        expect(find.text('Gone Mono'), findsOneWidget);
        expect(find.textContaining('not installed'), findsNothing);
      });

      testWidgets('a hand-edited size outside 6…72 shows as it draws, clamped', (tester) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);
        await tester.runAsync(() => rig.store.update((s) => s.copyWith.general(codeSize: 500)));
        await rig.settle();
        expect(find.text('72 pt'), findsOneWidget);
        expect(find.text('500 pt'), findsNothing);
        expect(rig.store.value.general.codeSize, 500, reason: 'nothing is written');
      });

      testWidgets('an installed JetBrains Mono shows once, as the built-in font', (tester) async {
        final rig = _Rig(tester)..codeFamilies = const ['JetBrains Mono', 'Menlo'];
        await rig.pump(project: false);
        await rig.tap('settings-code-font');
        await rig.settle();
        expect(find.text('JetBrains Mono'), findsNothing);
        expect(find.text(builtIn), findsWidgets);
        expect(find.text('Menlo'), findsOneWidget);
      });

      testWidgets('an installed JetBrains Mono that is saved shows as itself', (tester) async {
        final rig = _Rig(tester)..codeFamilies = const ['JetBrains Mono', 'Menlo'];
        await rig.pump(project: false);
        await tester.runAsync(() => rig.store.update((s) => s.copyWith.general(codeFont: 'JetBrains Mono')));
        await rig.settle();
        expect(find.text('JetBrains Mono'), findsOneWidget);
      });

      testWidgets('the families show when the list arrives after the window settled', (tester) async {
        final families = Completer<List<String>?>();
        final rig = _Rig(tester)..codeFontReader = () => families.future;
        await rig.pump(project: false);
        await tester.runAsync(() => rig.store.update((s) => s.copyWith.general(codeFont: 'Gone Mono')));
        await rig.settle();
        expect(find.text('Gone Mono'), findsOneWidget, reason: 'the list is still unknown');

        families.complete(const ['Menlo']);
        await rig.settle();
        expect(find.text('Gone Mono · not installed'), findsOneWidget);
      });

      testWidgets('a hand-edited size off the list shows, added in order', (tester) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);
        await tester.runAsync(() => rig.store.update((s) => s.copyWith.general(codeSize: 17)));
        await rig.settle();
        expect(find.text('17 pt'), findsOneWidget);
        await rig.tap('settings-code-size');
        await rig.settle();
        final List<double> rows = <String>[
          '16 pt',
          '17 pt',
          '18 pt',
        ].map((label) => tester.getRect(find.text(label).last).top).toList();
        expect(rows, List<double>.of(rows)..sort());
        expect(rows.toSet(), hasLength(3));
      });
    });

    testWidgets('Story 10.33: Whitespace shows the app setting and writes it; no jj config', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      expect(find.text('Show all whitespace'), findsOneWidget);

      await pick(tester, rig, 'settings-diff-whitespace', 'Ignore all whitespace');
      expect(rig.store.value.general.diffWhitespace, DiffWhitespaceSetting.ignoreAll);
      expect(find.text('Ignore all whitespace'), findsOneWidget);
      expect(rig.calls, isEmpty);
    });

    testWidgets('Story 10.39: File list writes general.diffFileList; no jj config', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(project: false);
      expect(rig.store.value.general.diffFileList, DiffFileListSetting.flat);
      await tester.tap(find.text('Tree').last);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await rig.settle();
      final AppSettings afterTree = rig.store.value;
      expect(afterTree.general.diffFileList, DiffFileListSetting.tree);
      expect(rig.calls, isEmpty);
    });

    testWidgets(
      'Story 10.39: Editor offers None, the stored launcher and Custom; a command without {file} is refused',
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump(project: false);
        // The tab again with a detection of its own, so nothing reads the host's PATH.
        await pumpGeneral(tester, rig, () => const <String>['idea']);
        expect(find.text('Open files in'), findsOneWidget);
        expect(find.text('None'), findsOneWidget, reason: 'no editor by default');
        final Finder commandField = rig.id('settings-editor-command');
        expect(commandField, findsNothing);

        // A detected launcher is offered and written by its program.
        await pick(tester, rig, 'settings-editor', 'IntelliJ IDEA — idea');
        final AppSettings afterDetected = rig.store.value;
        expect(afterDetected.general.editor, 'idea');

        // A stored launcher shows even when it is not detected. The store has the value at once; the write queued behind
        // the last one ends in the rig's teardown.
        unawaited(rig.store.update((s) => s.copyWith.general(editor: 'zed')));
        await rig.settle();
        expect(find.text('Zed — zed'), findsOneWidget);

        await pick(tester, rig, 'settings-editor', 'Custom command');
        final AppSettings afterCustom = rig.store.value;
        expect(afterCustom.general.editor, 'zed', reason: 'Custom writes nothing until a command is committed');
        expect(find.text('{file} and {line} are replaced; IntelliJ: idea --line {line} {file}'), findsOneWidget);
        await rig.submit('settings-editor-command', 'subl');
        expect(find.text('The command must hold {file}.'), findsOneWidget);
        final AppSettings afterRefused = rig.store.value;
        expect(afterRefused.general.editor, 'zed');
        await rig.submit('settings-editor-command', 'subl {file}:{line}');
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await rig.settle();
        final AppSettings afterCommand = rig.store.value;
        expect(afterCommand.general.editor, 'subl {file}:{line}');
        expect(find.text('Custom command'), findsOneWidget);

        await pick(tester, rig, 'settings-editor', 'None');
        final AppSettings afterNone = rig.store.value;
        expect(afterNone.general.editor, isNull);
        expect(commandField, findsNothing);
        expect(rig.calls, isEmpty, reason: 'an app preference, not jj config');
      },
    );

    testWidgets("a tab, page or project switch starts the Editor's Custom choice and Trunk's Custom… field over", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder command = rig.id('settings-editor-command');
      final Finder trunk = rig.id('settings-trunk-custom');

      await pick(tester, rig, 'settings-editor', 'Custom command');
      expect(command, findsOneWidget);
      rig.state.selectTab(SettingsTab.project);
      await rig.settle();
      await pick(tester, rig, 'settings-trunk', 'Custom…');
      expect(trunk, findsOneWidget);

      rig.state.selectTab(SettingsTab.general);
      await rig.settle();
      expect(command, findsNothing, reason: 'the tab switch');
      rig.state.selectTab(SettingsTab.project);
      await rig.settle();
      expect(trunk, findsNothing, reason: 'the tab switch');

      await pick(tester, rig, 'settings-trunk', 'Custom…');
      rig.state.openPage(SettingsPage.immutableCommits);
      await rig.settle();
      rig.state.closePage();
      await rig.settle();
      expect(trunk, findsNothing, reason: 'the page');

      await pick(tester, rig, 'settings-trunk', 'Custom…');
      expect(trunk, findsOneWidget);
      await tester.runAsync(() => rig.session.open('/r/other'));
      await rig.settle();
      expect(rig.state.tab, SettingsTab.project);
      expect(trunk, findsNothing, reason: 'the project switch');
      expect(rig.calls, isEmpty, reason: 'choosing Custom writes nothing');
    });

    testWidgets('the editor launchers are detected once per page and again after a tab or project switch', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final SettingsViewModel vm = tester.widget<SettingsGeneralTab>(find.byType(SettingsGeneralTab)).vm;
      var detects = 0;
      List<String> counting() {
        detects++;
        return const <String>['zed'];
      }

      vm.editorsFound(counting);
      expect(detects, 0, reason: 'the General tab detected them when it built');

      rig.state.selectTab(SettingsTab.project);
      await rig.settle();
      expect(vm.editorsFound(counting), const <String>['zed']);
      vm.editorsFound(counting);
      expect(detects, 1, reason: 'the tab switch: detected again, once');

      await tester.runAsync(() => rig.session.open('/r/other'));
      await rig.settle();
      vm.editorsFound(counting);
      expect(detects, 2, reason: 'the project switch');
    });

    testWidgets('Story 10.33: the user config\'s context 5 shows in the Context lines row', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[context] = <ConfigEntry>[_entry(context, '5', ConfigValueSource.user)];
      await rig.pump(project: false);
      expect(find.text('5'), findsOneWidget);
    });

    testWidgets('a choice writes at user scope, defaults too, and the row shows it', (tester) async {
      final rig = _Rig(tester)..listWrites();
      await rig.pump(project: false);

      await pick(tester, rig, 'settings-diff-context', '10');
      await pick(tester, rig, 'settings-diff-inline', 'Never');
      await pick(tester, rig, 'settings-diff-inline', 'Always');

      expect(rig.calls, <String>[
        'set user $context 10',
        'set user $inline 0',
        'set user $inline -1',
      ]);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('Always'), findsOneWidget);
    });

    testWidgets('an off-list value is its own option, in order, chosen', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[context] = <ConfigEntry>[_entry(context, '7', ConfigValueSource.user)];
      await rig.pump(project: false);
      expect(find.text('7'), findsOneWidget);

      await rig.tap('settings-diff-context');
      await rig.settle();
      final double five = tester.getRect(find.text('5').last).top;
      final double seven = tester.getRect(find.text('7').last).top;
      final double ten = tester.getRect(find.text('10').last).top;
      expect(five < seven && seven < ten, isTrue);
    });

    testWidgets("a value jj can't read chooses nothing and says so; picking the default writes it", (tester) async {
      final rig = _Rig(tester)..listWrites();
      rig.env.configEntries[context] = <ConfigEntry>[_entry(context, '"many"', ConfigValueSource.user)];
      await rig.pump(project: false);
      expect(find.text('jj can’t read "many".'), findsOneWidget);
      final Finder three = find.text('3');
      expect(three, findsNothing);

      await pick(tester, rig, 'settings-diff-context', '3');
      expect(rig.calls, <String>['set user $context 3']);
      expect(find.textContaining('jj can’t read'), findsNothing);
      expect(three, findsOneWidget);
    });

    testWidgets('the open project setting its own value adds a note; the General row shows the user value', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.configEntries[context] = <ConfigEntry>[
        _entry(context, '5', ConfigValueSource.user),
        _entry(context, '7', ConfigValueSource.repo),
      ];
      await rig.pump(target: SettingsTarget.general);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('$contextHint The open project sets its own value.'), findsOneWidget);
    });

    testWidgets('a value from another layer names it after the hint', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[context] = <ConfigEntry>[_entry(context, '3', ConfigValueSource.envBase)];
      await rig.pump(project: false);
      expect(find.text('$contextHint From environment config'), findsOneWidget);
    });

    test('the source hint says "repository" for jj’s layer repo, and names the other layers as jj does', () {
      String? hint(ConfigValueSource source) =>
          settingsSourceHint(platformStrings(), _entry(context, '3', source), ConfigValueSource.system);
      expect(hint(ConfigValueSource.repo), 'From repository config');
      expect(hint(ConfigValueSource.user), 'From user config');
    });

    testWidgets('a failed write shows its error under the row and keeps the value', (tester) async {
      final rig = _Rig(tester);
      rig.env.configFailure = const ZanshinFfiException('jj.config_error', 'Failed to write the config');
      await rig.pump(project: false);

      await pick(tester, rig, 'settings-diff-context', '10');
      expect(find.text('Failed to write the config'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('10'), findsNothing);
    });

    testWidgets("a failed write with a diagram of jj's: the marker stands under the part it marks, VoiceOver says the "
        'reason in words', (tester) async {
      final rig = _Rig(tester);
      rig.env.configFailure = ZanshinFfiException('jj.config_error', wideJjError);
      await rig.pump(project: false);

      await pick(tester, rig, 'settings-diff-context', '10');
      final Finder row = find.byWidgetPredicate((widget) => widget is SettingsRow && widget.error != null);
      expectWideJjError(tester, row);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(wideJjErrorSpoken))), findsOneWidget);
    });

    testWidgets('an off-list Inline value sits before Always, which stays last', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[inline] = <ConfigEntry>[_entry(inline, '8', ConfigValueSource.user)];
      await rig.pump(project: false);
      expect(find.text('Up to 8'), findsOneWidget);

      await rig.tap('settings-diff-inline');
      await rig.settle();
      final double five = tester.getRect(find.text('Up to 5').last).top;
      final double eight = tester.getRect(find.text('Up to 8').last).top;
      final double always = tester.getRect(find.text('Always').last).top;
      expect(five < eight && eight < always, isTrue);
    });

    testWidgets("a value from jj's defaults shows no source note", (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[context] = <ConfigEntry>[_entry(context, '3', ConfigValueSource.defaults)];
      await rig.pump(project: false);
      expect(find.text(contextHint), findsOneWidget);
    });

    testWidgets('the project note also for a workspace value', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[context] = <ConfigEntry>[
        _entry(context, '5', ConfigValueSource.user),
        _entry(context, '7', ConfigValueSource.workspace),
      ];
      await rig.pump(target: SettingsTarget.general);
      expect(find.text('$contextHint The open project sets its own value.'), findsOneWidget);
    });
  });

  group('Project', () {
    testWidgets('the scope line names the repo config; Fetch from shows the CLI default, a list read-only', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.configEntries['git.push'] = <ConfigEntry>[
        _entry('git.push', '["origin", "upstream"]', ConfigValueSource.repo),
      ];
      await rig.pump(target: SettingsTarget.project);

      expect(find.textContaining('For zanshin only', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('/Users/me/.config/jj/repos/r-zanshin/config.toml', findRichText: true),
        findsOneWidget,
      );
      expect(find.descendant(of: rig.id('settings-git-fetch'), matching: find.text('origin')), findsOneWidget);
      expect(find.text('["origin", "upstream"]'), findsOneWidget);
      expect(rig.id('settings-git-push'), findsNothing);
    });

    testWidgets('a Trunk pick writes <name>@<remote> at repo scope and re-requests the graph once', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.project);

      await rig.tap('settings-trunk');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('main@origin'));
      // The picked row blinks before the menu closes and reports it.
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      expect(rig.calls, <String>['set repo revset-aliases."trunk()" "main@origin"']);
      expect(rig.model.configChanges, 1);
    });

    for (final (String name, String symbol, String call) in const <(String, String, String)>[
      ('c++20', '"c++20"@origin', 'set repo revset-aliases."trunk()" \'"c++20"@origin\''),
      ('ümlaut', 'ümlaut@origin', 'set repo revset-aliases."trunk()" "ümlaut@origin"'),
    ]) {
      testWidgets('a Trunk pick of $name shows it without quotes and writes $symbol, as the Track command spells it', (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump(target: SettingsTarget.project);

        await rig.tap('settings-trunk');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('$name@origin'));
        await tester.pump(const Duration(milliseconds: 500));
        await rig.settle();

        expect(rig.calls, <String>[call]);
        expect(GraphBookmarkTrack(name, 'origin').symbol, symbol);
      });
    }

    for (final (String trunk, String shown) in const <(String, String)>[
      ('ümlaut@"fork|origin"', 'ümlaut@fork|origin'),
      ('"fix/#123"', 'fix/#123'),
      // More than one name: the quotes say where each one ends.
      ('"a|b"@origin | main', '"a|b"@origin | main'),
      ('bookmarks("a|b")', 'bookmarks("a|b")'),
    ]) {
      testWidgets('a trunk() of $trunk that is not among the choices shows as $shown', (tester) async {
        final rig = _Rig(tester);
        rig.env.configEntries[trunkKey] = <ConfigEntry>[_entry(trunkKey, "'$trunk'", ConfigValueSource.repo)];
        await rig.pump(target: SettingsTarget.project);
        expect(find.descendant(of: rig.id('settings-trunk'), matching: find.text(shown)), findsOneWidget);
      });
    }

    testWidgets('Trunk › Custom sends its text as a TOML string; empty with only a user trunk removes nothing', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.configEntries[trunkKey] = <ConfigEntry>[_entry(trunkKey, '"main@origin"', ConfigValueSource.user)];
      await rig.pump(target: SettingsTarget.project);
      await rig.tap('settings-trunk');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Custom…'));
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      await rig.submit('settings-trunk-custom', '');
      expect(rig.calls, isEmpty, reason: 'the repo file holds no trunk to remove');
      expect(find.textContaining("doesn't exist"), findsNothing);

      rig.reads.resolves.add('"my trunk"');
      await rig.submit('settings-trunk-custom', '"my trunk"');
      expect(rig.calls, <String>['set repo revset-aliases."trunk()" \'"my trunk"\'']);
      expect(rig.env.configCallRoots, <String?>[settingsRigProject], reason: "the write reaches the project's repo");
    });

    testWidgets("Trunk › Custom that jj cannot parse shows jj's message on one line and writes nothing", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.reads.errors['bad(('] = _unparsed('bad((');
      await rig.pump(target: SettingsTarget.project);
      await rig.tap('settings-trunk');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Custom…'));
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      await rig.submit('settings-trunk-custom', 'bad((');
      expect(rig.calls, isEmpty);
      expect(find.text('Syntax error at 6: expected <expression>'), findsOneWidget);
      expect(find.textContaining('^---'), findsNothing);
    });

    testWidgets("Trunk › Custom that fails only on evaluation shows jj's reason and writes nothing; none() is saved", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.reads
        ..evaluationErrors[_failing] = _unevaluated
        ..resolves.add('none()');
      await rig.pump(target: SettingsTarget.project);
      await rig.tap('settings-trunk');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Custom…'));
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      await rig.submit('settings-trunk-custom', _failing);
      expect(rig.calls, isEmpty);
      expect(find.text(_unevaluated.context!), findsOneWidget);

      await rig.submit('settings-trunk-custom', 'none()');
      expect(rig.calls, <String>['set repo revset-aliases."trunk()" "none()"']);
      expect(find.text(_unevaluated.context!), findsNothing);
    });

    testWidgets("Trunk › Custom while another setting's diagram fails the check says that reason in words", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.project);
      await rig.tap('settings-trunk');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Custom…'));
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      rig.reads.readError = ZanshinFfiException('jj.config_error', wideJjError);
      await rig.submit('settings-trunk-custom', 'main');
      expect(rig.calls, isEmpty);
      expect(find.text(wideJjErrorSpoken), findsOneWidget);
      expect(find.textContaining('^---'), findsNothing);
    });

    testWidgets("Trunk › Custom empty with the repo's own trunk unsets it at repo scope", (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[trunkKey] = <ConfigEntry>[_entry(trunkKey, '"main@origin"', ConfigValueSource.repo)];
      await rig.pump(target: SettingsTarget.project);
      await rig.tap('settings-trunk');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Custom…'));
      await tester.pump(const Duration(milliseconds: 500));
      await rig.settle();

      await rig.submit('settings-trunk-custom', '');
      expect(rig.calls, <String>['unset repo revset-aliases."trunk()"']);
    });

    testWidgets('without an author fact Identity and View state stand one gap apart', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.project);
      expect(tester.getRect(_group('View state')).top - tester.getRect(_group('Identity')).bottom, 18);
    });

    testWidgets('the identity switch sets and unsets the repo email', (tester) async {
      final rig = _Rig(tester)..listWrites();
      rig.env.configEntries['user.email'] = <ConfigEntry>[
        _entry('user.email', '"ralph@example.com"', ConfigValueSource.user),
      ];
      await rig.pump(target: SettingsTarget.project);
      expect(find.text('From user config'), findsNothing, reason: 'no Email row while off');

      await rig.tap('settings-own-email');
      expect(rig.calls, <String>['set repo user.email "ralph@example.com"']);
      final Finder emailRow = rig.id('settings-project-email');
      expect(emailRow, findsOneWidget);
      await rig.submit('settings-project-email', r'a\b');
      expect(rig.calls.last, r"set repo user.email 'a\b'", reason: 'the Email field sends a TOML string');

      await rig.tap('settings-own-email');
      expect(rig.calls.last, 'unset repo user.email');
      expect(emailRow, findsNothing);
    });

    testWidgets('Check for remote changes automatically writes the project entry', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.project);
      expect(find.text('Check for remote changes automatically'), findsOneWidget);

      await tester.tap(find.text('Off'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await rig.settle();

      expect(rig.store.value.projects.projects.single.remotePoll, RemotePollSetting.off);
    });

    testWidgets('Story 10.37: Reset view state clears the open project\'s marks and toggles', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.project);
      final ProjectStateStore state = rig.store.projectStates.of(settingsRigProject)!;
      unawaited(
        state.update(
          (_) => const ProjectState(
            viewedFiles: <String>['k:ff:a'],
            expandedStacks: <String>['x'],
            collapsedStacks: <String>['y'],
          ),
        ),
      );
      await rig.settle();
      expect(find.text('Clears the files marked Viewed and the stacks you expanded or collapsed.'), findsOneWidget);

      await tester.ensureVisible(rig.id('settings-reset-view-state'));
      await rig.tap('settings-reset-view-state');

      expect(state.value, const ProjectState());
      expect(rig.calls, isEmpty, reason: 'view state, not jj config');
    });
  });

  group('Immutable commits', () {
    testWidgets('the navigation row opens the page; back and ⌘[ return; General hides it, Project shows it', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.project);
      expect(find.text('14'), findsOneWidget, reason: 'the count beside the row');

      await rig.tap('settings-immutable-commits');
      expect(rig.state.page, SettingsPage.immutableCommits);
      expect(find.text('Immutable commits'), findsOneWidget);
      expect(find.bySemanticsLabel('Back to zanshin'), findsOneWidget);

      await rig.tap('settings-page-back');
      final SettingsPage? pageAfterBack = rig.state.page;
      expect(pageAfterBack, isNull);

      await rig.tap('settings-immutable-commits');
      await tester.tap(rig.field('settings-immutable-custom'));
      await rig.settle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
      await rig.settle();
      final SettingsPage? pageAfterShortcut = rig.state.page;
      expect(pageAfterShortcut, isNull, reason: '⌘[ goes back');

      rig.state
        ..openPage(SettingsPage.immutableCommits)
        ..selectTab(SettingsTab.general);
      await rig.settle();
      final Finder toml = find.byKey(const ValueKey<String>('settings-immutable-toml'));
      expect(toml, findsNothing);
      rig.state.selectTab(SettingsTab.project);
      await rig.settle();
      expect(toml, findsOneWidget);
    });

    testWidgets('switches write the alias at repo scope, each re-requests the graph once; Reset unsets it', (
      tester,
    ) async {
      final rig = _Rig(tester)..listWrites();
      await rig.pump(target: SettingsTarget.immutableCommits);
      expect(rig.id('settings-immutable-reset'), findsNothing, reason: "jj's default");

      await rig.tap('settings-immutable-tags');
      expect(rig.calls, <String>[
        'set repo revset-aliases."immutable_heads()" "trunk() | untracked_remote_bookmarks() | untracked_remote_tags()"',
      ]);
      expect(rig.model.configChanges, 1);
      expect(
        find.textContaining('"immutable_heads()" = "trunk() | untracked_remote_bookmarks()', findRichText: true),
        findsOneWidget,
      );

      await rig.tap('settings-immutable-reset');
      expect(rig.calls.last, 'unset repo revset-aliases."immutable_heads()"');
      final int changesAfterReset = rig.model.configChanges;
      expect(changesAfterReset, 2);
    });

    testWidgets('the alias maps onto the controls; a chip and Other people write in order', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[immutableHeadsKey] = <ConfigEntry>[
        _entry(
          immutableHeadsKey,
          '"builtin_immutable_heads() | present(develop) | heads(foo)"',
          ConfigValueSource.repo,
        ),
      ];
      await rig.pump(target: SettingsTarget.immutableCommits);

      expect(rig.id('settings-immutable-chip-develop'), findsOneWidget);
      expect(tester.widget<EditableText>(rig.field('settings-immutable-custom')).controller.text, 'heads(foo)');

      await rig.tap('settings-immutable-others');
      expect(
        rig.calls.single,
        'set repo revset-aliases."immutable_heads()" '
        '"builtin_immutable_heads() | present(develop) | (trunk().. & ~mine()) | heads(foo)"',
      );
    });

    testWidgets('a chip whose name is no identifier is written quoted, the alias as a TOML string', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.immutableCommits);

      await rig.tap('settings-immutable-add');
      await tester.pumpAndSettle();
      await tester.tap(rig.id('settings-immutable-add-c++20'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(rig.calls, <String>[
        'set repo revset-aliases."immutable_heads()" \'builtin_immutable_heads() | present("c++20")\'',
      ]);
    });

    testWidgets('a chip a tag shares its name with warns before its ✕ and still writes present(<name>)', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final rig = _Rig(tester);
      rig.reads.members['tags()'] = <RevsetMember>[
        RevsetMember(refs: <TopologyRef>[_ref('main', kind: TopologyRefKind.tag)]),
      ];
      rig.env.configEntries[immutableHeadsKey] = <ConfigEntry>[
        _entry(immutableHeadsKey, '"trunk() | present(main) | present(develop)"', ConfigValueSource.repo),
      ];
      await rig.pump(target: SettingsTarget.immutableCommits);

      const sentence = 'A tag is named main too. jj reads present(main) as the tag.';
      Iterable<String> glyphs(String chip) => tester
          .widgetList<ZanshinIcon>(find.descendant(of: rig.id(chip), matching: find.byType(ZanshinIcon)))
          .map((icon) => icon.name);
      expect(glyphs('settings-immutable-chip-main'), <String>[ZI.tag, ZI.close]);
      expect(glyphs('settings-immutable-chip-develop'), <String>[ZI.close], reason: 'no tag of that name');
      expect(
        tester
            .widget<ZsTooltip>(
              find.descendant(of: rig.id('settings-immutable-chip-main'), matching: find.byType(ZsTooltip)),
            )
            .message,
        sentence,
      );
      expect(tester.getSemantics(rig.id('settings-immutable-chip-main')), isSemantics(label: 'main', hint: sentence));

      await rig.tap('settings-immutable-others');
      expect(
        rig.calls.single,
        'set repo revset-aliases."immutable_heads()" "trunk() | present(main) | present(develop) | (trunk().. & ~mine())"',
      );
      handle.dispose();
    });

    testWidgets("a custom revset jj cannot parse shows jj's message on one line, its column counted in the field, and "
        'writes nothing', (tester) async {
      final rig = _Rig(tester);
      for (final revset in <String>['bad((', '  bad((', 'builtin_immutable_heads() | bad((']) {
        rig.reads.errors[revset] = _unparsed(revset);
      }
      await rig.pump(target: SettingsTarget.immutableCommits);

      await rig.submit('settings-immutable-custom', 'bad((');

      expect(rig.calls, isEmpty);
      expect(find.text('Syntax error at 6: expected <expression>'), findsOneWidget);
      expect(find.textContaining('^---'), findsNothing);

      await rig.submit('settings-immutable-custom', '  bad((');

      expect(rig.calls, isEmpty);
      expect(find.text('Syntax error at 8: expected <expression>'), findsOneWidget);
    });

    testWidgets("a custom revset jj refuses only within the alias shows the alias's error and writes nothing", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.reads.resolves.add('foo');
      rig.reads.errors['builtin_immutable_heads() | foo'] = const ZanshinFfiException('jj.revset_parse_error', 'No');
      await rig.pump(target: SettingsTarget.immutableCommits);

      await rig.submit('settings-immutable-custom', 'foo');

      expect(rig.calls, isEmpty);
      expect(find.text('No'), findsOneWidget);
    });

    testWidgets("a custom revset that fails only on evaluation shows jj's reason and writes nothing; none() is saved", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.reads
        ..evaluationErrors[_failing] = _unevaluated
        ..evaluationErrors['builtin_immutable_heads() | $_failing'] = _unevaluated
        ..resolves.add('builtin_immutable_heads() | none()');
      await rig.pump(target: SettingsTarget.immutableCommits);

      await rig.submit('settings-immutable-custom', _failing);
      expect(rig.calls, isEmpty);
      expect(find.text(_unevaluated.context!), findsOneWidget);

      await rig.submit('settings-immutable-custom', 'none()');
      expect(rig.calls, <String>['set repo revset-aliases."immutable_heads()" "builtin_immutable_heads() | none()"']);
      expect(find.text(_unevaluated.context!), findsNothing);
    });

    testWidgets('a pending valid custom revset is written when the window closes; the page goes with it', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.reads.resolves.add('builtin_immutable_heads() | heads(foo)');
      await rig.pump(target: SettingsTarget.immutableCommits);

      await tester.enterText(rig.field('settings-immutable-custom'), 'heads(foo)');
      await tester.runAsync(rig.content.close);
      await rig.settle();

      expect(rig.calls, <String>[
        'set repo revset-aliases."immutable_heads()" "builtin_immutable_heads() | heads(foo)"',
      ]);
      expect(rig.state.page, isNull);
      expect(rig.state.tab, SettingsTab.project);
    });

    testWidgets('a pending invalid custom revset is dropped when the window closes', (tester) async {
      final rig = _Rig(tester);
      const alias = 'builtin_immutable_heads() | bad((';
      rig.reads.errors[alias] = _unparsed(alias);
      await rig.pump(target: SettingsTarget.immutableCommits);

      await tester.enterText(rig.field('settings-immutable-custom'), 'bad((');
      await tester.runAsync(rig.content.close);
      await rig.settle();

      expect(rig.calls, isEmpty);
      expect(rig.state.page, isNull);
    });

    testWidgets('a capped count reads 10,000+', (tester) async {
      final rig = _Rig(tester);
      rig.reads.count = const RevsetCount(n: 10000, capped: true, error: null);
      await rig.pump(target: SettingsTarget.project);

      expect(find.text('10,000+'), findsOneWidget);
    });

    testWidgets('an alias from the user config hides Reset (jj config unset --repo cannot reach it)', (tester) async {
      final rig = _Rig(tester);
      rig.env.configEntries[immutableHeadsKey] = <ConfigEntry>[
        _entry(immutableHeadsKey, '"trunk()"', ConfigValueSource.user),
      ];
      await rig.pump(target: SettingsTarget.immutableCommits);

      expect(find.byKey(const ValueKey<String>('settings-immutable-toml')), findsOneWidget);
      expect(rig.id('settings-immutable-reset'), findsNothing);
    });

    testWidgets("the hints name this repository's matches; the heads stand under the count and follow a write", (
      tester,
    ) async {
      final rig = _Rig(tester);
      final TopologyRef v100 = _ref('v1.0.0', kind: TopologyRefKind.tag);
      final TopologyRef main = _ref('main');
      // The fake's one map: later writes change what the next read answers.
      final Map<String, List<RevsetMember>> members = rig.reads.members
        ..['tags()'] = <RevsetMember>[
          RevsetMember(refs: <TopologyRef>[v100]),
          RevsetMember(refs: <TopologyRef>[_ref('v1.4.2', kind: TopologyRefKind.tag)]),
        ]
        ..['untracked_remote_bookmarks()'] = <RevsetMember>[]
        ..['untracked_remote_tags()'] = <RevsetMember>[]
        ..['immutable_heads()'] = <RevsetMember>[
          RevsetMember(
            refs: <TopologyRef>[
              main,
              _ref('main', remote: 'origin', synced: true),
            ],
          ),
          RevsetMember(refs: <TopologyRef>[v100]),
          const RevsetMember(changeId: ZsChangeId('kxyzlmnopqrs', prefix: 2, offset: 1)),
        ];
      await rig.pump(target: SettingsTarget.immutableCommits);

      expect(find.text('Released versions: v1.0.0, v1.4.2.'), findsOneWidget);
      expect(find.text('Fetched, but not yours to rewrite: none here.'), findsOneWidget);
      expect(find.text('None in this repository.'), findsOneWidget);
      final Finder heads = find.byKey(const ValueKey<String>('settings-immutable-heads'));
      expect(paintedMarks(tester, of: heads), <String>['main · v1.0.0 · *kx*yzlmno*/1*']);

      members['immutable_heads()'] = <RevsetMember>[
        RevsetMember(refs: <TopologyRef>[main]),
        for (var i = 0; i < 9; i++) RevsetMember(changeId: ZsChangeId('${'klmnopqrs'[i]}xyzxyzxyz', prefix: 1)),
      ];
      await rig.tap('settings-immutable-tags');
      expect(
        paintedMarks(tester, of: heads).single,
        allOf(startsWith('main · *k*xyzxyzx · '), endsWith(' · *q*xyzxyzx · 2 more')),
        reason: 'the heads line is read again with the count',
      );

      members.remove('immutable_heads()');
      await rig.tap('settings-immutable-tags');
      expect(heads, findsNothing, reason: 'a failed re-read drops the heads line');
    });

    testWidgets('the remote hints name the untracked remote refs', (tester) async {
      final rig = _Rig(tester);
      rig.reads.members
        ..['untracked_remote_bookmarks()'] = <RevsetMember>[
          RevsetMember(refs: <TopologyRef>[_ref('release', remote: 'origin')]),
        ]
        ..['untracked_remote_tags()'] = <RevsetMember>[
          RevsetMember(
            refs: <TopologyRef>[_ref('t1', kind: TopologyRefKind.tag, remote: 'upstream')],
          ),
        ];
      await rig.pump(target: SettingsTarget.immutableCommits);

      expect(find.text('Fetched, but not yours to rewrite: release@origin.'), findsOneWidget);
      expect(find.text('Fetched, but not yours to move: t1@upstream.'), findsOneWidget);
    });

    testWidgets('an unread repository keeps the fixed hints and shows no heads line', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(target: SettingsTarget.immutableCommits);

      expect(find.text('Released versions.'), findsOneWidget);
      expect(find.text('Fetched, but not yours to rewrite.'), findsOneWidget);
      expect(find.text('Fetched, but not yours to move.'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('settings-immutable-heads')), findsNothing);
    });

    for (final (int n, String line) in const <(int, String)>[
      (14, '14 commits are immutable'),
      (1, '1 commit is immutable'),
    ]) {
      testWidgets('the count line reads "$line"', (tester) async {
        final rig = _Rig(tester);
        rig.reads.count = RevsetCount(n: n, capped: false, error: null);
        await rig.pump(target: SettingsTarget.immutableCommits);

        final Text count = tester.widget(find.byKey(const ValueKey<String>('settings-immutable-result-count')));
        expect(count.textSpan?.toPlainText(), line);
      });
    }
  });

  testWidgets('the Project segment draws the Nami mark, no folder glyph', (tester) async {
    final rig = _Rig(tester);
    await rig.pump(target: SettingsTarget.project);

    final Finder tabs = rig.id('settings-tabs');
    final Finder namiMark = find.byType(ZsNamiMark);
    expect(find.descendant(of: tabs, matching: namiMark), findsOneWidget);
    expect(tester.getSize(namiMark), const Size(14, 14));
    expect(
      tester.getRect(namiMark).right,
      lessThanOrEqualTo(tester.getRect(find.descendant(of: tabs, matching: find.text('zanshin'))).left),
    );
  });

  testWidgets('a switch to no project drops everything the project read', (tester) async {
    final rig = _Rig(tester);
    rig.env.configEntries['git.fetch'] = <ConfigEntry>[_entry('git.fetch', '"origin"', ConfigValueSource.repo)];
    rig.reads.members
      ..['tags()'] = <RevsetMember>[
        RevsetMember(refs: <TopologyRef>[_ref('v1.0.0', kind: TopologyRefKind.tag)]),
      ]
      ..['immutable_heads()'] = <RevsetMember>[
        RevsetMember(refs: <TopologyRef>[_ref('main')]),
      ];
    await rig.pump(target: SettingsTarget.project);
    final SettingsViewModel vm = rig.content.viewModel;
    expect(vm.projectConfig, isNotEmpty);
    expect(vm.remotes, isNotEmpty);
    expect(vm.remotesRead, isTrue);
    expect(vm.immutableCount, isNotNull);
    expect(vm.builtinMatches, isNotEmpty);
    expect(vm.immutableHeadLabels, isNotNull);

    await tester.runAsync(rig.session.closeProject);
    await rig.settle();

    expect(vm.projectConfig, isEmpty);
    expect(vm.repoPath, isNull);
    expect(vm.remotes, isEmpty);
    expect(vm.remotesRead, isNull);
    expect(vm.fetchDefault, isEmpty);
    expect(vm.pushDefault, isEmpty);
    expect(vm.trunkChoices, isEmpty);
    expect(vm.bookmarks, isEmpty);
    expect(vm.immutableCount, isNull);
    expect(vm.builtinMatches, isEmpty);
    expect(vm.immutableHeadLabels, isNull);
    expect(rig.state.tab, SettingsTab.general);
  });

  Future<void> tapTab(WidgetTester tester, _Rig rig, String label) async {
    await tester.tap(find.descendant(of: rig.id('settings-tabs'), matching: find.text(label)));
    await rig.settle();
  }

  group("the window's size", () {
    /// The footer's text, 15 above the window's bottom edge.
    final Finder footer = find.textContaining('How the graph looks', findRichText: true);

    /// The Settings window of the app's spec in [size], which the runner read back (null: its first size), and every
    /// size it takes from then on; the view is always as large as the window.
    Future<(_Rig, DialogWindowController, Set<Size>)> opened(WidgetTester tester, {Size? size}) async {
      final bool windowingWasEnabled = isWindowingEnabled;
      isWindowingEnabled = true;
      addTearDown(() => isWindowingEnabled = windowingWasEnabled);
      final rig = _Rig(tester);
      final registry = WindowRegistry();
      addTearDown(registry.dispose);
      rig.windows.attach(registry);
      final WindowEntry entry = await rig.windows.create(
        key: settingsWindowKey,
        title: 'Settings',
        builder: (_) => const SizedBox(),
        dialog: settingsWindowSpec,
      );
      addTearDown(entry.controller.destroy);
      final window = entry.controller as DialogWindowController;
      if (size != null) {
        window.setSize(size);
      }
      final sizes = <Size>{window.contentSize};
      void fit() {
        sizes.add(window.contentSize);
        tester.view.physicalSize = window.contentSize;
      }

      rig.windowController = window..addListener(fit);
      for (final path in <String>['config.toml', 'repos/r-zanshin/config.toml']) {
        rig.env.configFileTexts['/Users/me/.config/jj/$path'] = 'a = 1\n' * 60;
      }
      await rig.pump();
      fit();
      await rig.settle();
      return (rig, window, sizes);
    }

    /// Scrolls the shown page to its end as a mouse wheel does; over the Config file page's editor the first turn scrolls
    /// the editor, the second the page.
    Future<void> scrollToEnd(WidgetTester tester) async {
      final Finder areas = find.byType(ZsScrollArea);
      final Offset at = tester.getRect(areas.first).intersect(tester.getRect(areas.last)).center;
      final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
      for (var turn = 0; turn < 2; turn++) {
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 5000)));
        await tester.pumpAndSettle();
      }
    }

    /// Taps from General through every tab and page and back, and runs [onPage] on each with its lowest row.
    Future<void> visitAll(WidgetTester tester, _Rig rig, _OnPage onPage) async {
      Future<void> visit(String page, Finder last) async {
        await scrollToEnd(tester);
        onPage(page, last);
      }

      final Finder editor = rig.id('settings-config-editor');
      await visit('General', _group('Identity'));
      await rig.tap('settings-config-edit');
      await visit("the user's config file", editor);
      await rig.tap('settings-page-back');
      await tapTab(tester, rig, 'zanshin');
      await visit('Project', _group('View state'));
      await tester.ensureVisible(rig.id('settings-immutable-commits'));
      await rig.settle();
      await rig.tap('settings-immutable-commits');
      await visit('Immutable commits', find.byKey(const ValueKey<String>('settings-immutable-toml')));
      await rig.tap('settings-config-edit');
      await visit("the project's config file", editor);
      await rig.tap('settings-page-back');
      await tapTab(tester, rig, 'General');
      await visit('General again', _group('Identity'));
    }

    for (final size in <Size?>[null, const Size(620, 420), const Size(900, 1000)]) {
      testWidgets('no tab and no page changes it: ${size ?? 'the first size'}', (tester) async {
        final (_Rig rig, DialogWindowController window, Set<Size> sizes) = await opened(tester, size: size);
        final Size kept = size ?? const Size(620, 740);
        expect(window.contentSize, kept, reason: 'as it opens');

        await visitAll(tester, rig, (page, _) => expect(sizes, <Size>{kept}, reason: page));
      });
    }

    testWidgets('at 620 × 420 every page scrolls to its lowest row between the tabs and the footer, which stay in the '
        'window', (tester) async {
      final (_Rig rig, DialogWindowController window, _) = await opened(tester, size: const Size(620, 420));

      await visitAll(tester, rig, (page, last) {
        final Rect shown = Offset.zero & window.contentSize;
        expect(shown.size, const Size(620, 420), reason: page);
        final Rect tabs = tester.getRect(rig.id('settings-tabs'));
        final Rect foot = tester.getRect(footer);
        expect(shown.contains(tabs.topLeft) && shown.contains(tabs.bottomRight), isTrue, reason: '$page: $tabs');
        expect(shown.contains(foot.topLeft) && shown.contains(foot.bottomRight), isTrue, reason: '$page: $foot');
        expect(tester.getRect(last).bottom, inExclusiveRange(tabs.bottom, foot.top), reason: page);
      });
    });

    /// How far the top of [row] is below the top of the scrolling body; below 0 it is out of view.
    double below(WidgetTester tester, Finder row) =>
        tester.getRect(row).top - tester.getRect(find.byType(ZsScrollArea).first).top;

    testWidgets('at 620 × 420 Immutable commits, opened from its row, shows ‹ and its title', (tester) async {
      final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 420));
      await tapTab(tester, rig, 'zanshin');
      await tester.ensureVisible(rig.id('settings-immutable-commits'));
      await rig.settle();
      expect(below(tester, _group('Remotes')), lessThan(0), reason: 'the row is below the first screen');

      await rig.tap('settings-immutable-commits');
      final double height = tester.getSize(find.byType(ZsScrollArea).first).height;
      expect(below(tester, rig.id('settings-page-back')), inInclusiveRange(0, height - 26));
      expect(below(tester, find.text('Immutable commits')), inInclusiveRange(0, height - 26));
    });

    testWidgets('at 620 × 420 the Project tab is at its top after ⌘[ on Immutable commits scrolled down', (
      tester,
    ) async {
      final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 420));
      await tapTab(tester, rig, 'zanshin');
      final double top = below(tester, _group('Remotes'));
      await tester.ensureVisible(rig.id('settings-immutable-commits'));
      await rig.settle();
      await rig.tap('settings-immutable-commits');
      await tester.ensureVisible(rig.field('settings-immutable-custom'));
      await rig.settle();
      await tester.tap(rig.field('settings-immutable-custom'));
      await rig.settle();
      expect(below(tester, rig.id('settings-page-back')), lessThan(0), reason: '‹ is out of view');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
      await rig.settle();
      expect(below(tester, _group('Remotes')), top);
    });

    testWidgets('at 620 × 420 a setting changed on a scrolled page leaves the page where it is', (tester) async {
      final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 420));
      rig.listWrites();
      await tapTab(tester, rig, 'zanshin');
      await tester.ensureVisible(rig.id('settings-own-email'));
      await rig.settle();
      final double scrolled = below(tester, _group('Remotes'));
      expect(scrolled, lessThan(0));

      await rig.tap('settings-own-email');
      expect(rig.id('settings-project-email'), findsOneWidget, reason: 'the setting changed');
      expect(below(tester, _group('Remotes')), scrolled);
    });

    testWidgets('at 620 × 420 a tab opens at its top, however far the other one was scrolled', (tester) async {
      final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 420));
      final double top = below(tester, _group('Appearance'));
      expect(top, greaterThanOrEqualTo(0), reason: 'as the window opens');

      await scrollToEnd(tester);
      expect(below(tester, _group('Appearance')), lessThan(0), reason: 'General scrolled');
      await tapTab(tester, rig, 'zanshin');
      expect(below(tester, _group('Remotes')), top, reason: 'the Project tab');

      await scrollToEnd(tester);
      await tapTab(tester, rig, 'General');
      expect(below(tester, _group('Appearance')), top, reason: 'General again');
    });

    for (final (String what, String first, bool closes) in <(String, String, bool)>[
      ("another project's tab opens at its top", 'Remotes', false),
      ('General opens at its top when the project closes on the Project tab', 'Appearance', true),
    ]) {
      testWidgets('at 620 × 420 $what', (tester) async {
        final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 420));
        await tapTab(tester, rig, 'zanshin');
        final double top = below(tester, _group('Remotes'));
        await scrollToEnd(tester);
        expect(below(tester, _group('Remotes')), lessThan(top), reason: 'scrolled');

        await tester.runAsync(closes ? rig.session.closeProject : () => rig.session.open('/r/other'));
        await rig.settle();
        expect(below(tester, _group(first)), top);
      });
    }

    testWidgets('at 620 × 420 General keeps its position when the project switches, closes or opens', (tester) async {
      final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 420));
      await scrollToEnd(tester);
      final double scrolled = below(tester, _group('Appearance'));
      expect(scrolled, lessThan(0));

      await tester.runAsync(() => rig.session.open('/r/other'));
      await rig.settle();
      expect(below(tester, _group('Appearance')), scrolled, reason: 'another project');

      await tester.runAsync(rig.session.closeProject);
      await rig.settle();
      expect(below(tester, _group('Appearance')), scrolled, reason: 'the project closed');

      await tester.runAsync(() => rig.session.open('/r/other'));
      await rig.settle();
      expect(below(tester, _group('Appearance')), scrolled, reason: 'a project opened');
    });

    testWidgets("in a window higher than its page the footer is at the window's bottom edge", (tester) async {
      final (_Rig rig, _, _) = await opened(tester, size: const Size(620, 1000));

      await visitAll(tester, rig, (page, _) {
        expect(tester.getRect(footer).bottom, 1000 - 15, reason: page);
      });

      await tapTab(tester, rig, 'zanshin');
      expect(
        tester.getRect(footer).top - tester.getRect(_group('View state')).bottom,
        greaterThan(50),
        reason: 'the Project tab is lower than the window',
      );
    });

    testWidgets(
      'where it fits, the Config file page gives its editor all the height: 160 more in a window 160 higher',
      (
        tester,
      ) async {
        final (_Rig rig, DialogWindowController window, _) = await opened(tester);
        await rig.tap('settings-config-edit');
        double height() => tester.getSize(find.byType(ZsScrollArea).last).height;
        final double first = height();
        expect(first, greaterThan(0));

        window.setSize(const Size(620, 900));
        await rig.settle();
        expect(height() - first, 160);
      },
    );

    testWidgets("a pick in the Zoom row scales the open window's minimum", (tester) async {
      final (_Rig rig, DialogWindowController window, _) = await opened(tester);
      addTearDown(bindWindowZoom(rig.store, rig.windows));
      // A touch would drag the page, which scrolls at this height, and so close the list.
      await tester.tap(rig.id('settings-zoom'), kind: PointerDeviceKind.mouse);
      await rig.settle();
      await tester.tap(find.text('125%'), kind: PointerDeviceKind.mouse);
      // The picked row blinks before it applies.
      await tester.pump(const Duration(seconds: 1));
      await rig.settle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

      // The test controller keeps its constraints private; a request below them shows the minimum.
      window.setSize(Size.zero);
      expect(window.contentSize, const Size(775, 525));
    });
  });

  group("the window's title says whose settings it shows (Window menu, Mission Control)", () {
    late DialogWindowController window;

    Future<_Rig> pumped(WidgetTester tester) async {
      final bool windowingWasEnabled = isWindowingEnabled;
      isWindowingEnabled = true;
      addTearDown(() => isWindowingEnabled = windowingWasEnabled);
      window = DialogWindowController(
        size: const Size(620, 400),
        title: 'Zanshin',
        delegate: DialogWindowControllerDelegate(),
      );
      addTearDown(window.destroy);
      final rig = _Rig(tester)..windowController = window;
      await rig.pump();
      return rig;
    }

    testWidgets("General and the user's config file read Settings; the project's tab and pages read "
        '‹project› Settings', (tester) async {
      final _Rig rig = await pumped(tester);
      expect(window.title, 'Settings', reason: 'the General tab');

      await rig.tap('settings-config-edit');
      expect(window.title, 'Settings', reason: "the user's config file");
      await rig.tap('settings-page-back');

      await tapTab(tester, rig, 'zanshin');
      expect(window.title, 'zanshin Settings', reason: "the project's tab");

      await rig.tap('settings-immutable-commits');
      expect(window.title, 'zanshin Settings', reason: 'the Immutable commits page');
      await rig.tap('settings-page-back');

      await rig.tap('settings-config-edit');
      expect(window.title, 'zanshin Settings', reason: "the project's config file");
      await rig.tap('settings-page-back');

      await tapTab(tester, rig, 'General');
      expect(window.title, 'Settings', reason: 'back on General');
    });

    testWidgets('the title follows the project shown: another project, or a config file opened from Projects', (
      tester,
    ) async {
      final _Rig rig = await pumped(tester);
      await tapTab(tester, rig, 'zanshin');
      expect(window.title, 'zanshin Settings');

      await tester.runAsync(() => rig.session.open('/r/other'));
      await rig.settle();
      expect(window.title, 'other Settings', reason: 'the project switch');

      rig.state.showProjectFile((root: '/r/broken', file: '/c/broken.toml', name: 'broken'));
      await rig.settle();
      expect(window.title, 'broken Settings', reason: 'a config file of a project that need not be open');
      await rig.tap('settings-page-back');
      expect(window.title, 'Settings', reason: 'back on General');

      await tapTab(tester, rig, 'other');
      expect(window.title, 'other Settings');
      await tester.runAsync(rig.session.closeProject);
      await rig.settle();
      expect(window.title, 'Settings', reason: 'the project closed');
    });
  });
}

typedef _Rig = SettingsRig;

/// Checks the shown [page], scrolled to its end, whose lowest row is [last].
typedef _OnPage = void Function(String page, Finder last);

TopologyRef _ref(String name, {TopologyRefKind kind = TopologyRefKind.bookmark, String? remote, bool synced = false}) =>
    // A synced remote entry is tracked (synced = tracked AND agrees).
    TopologyRef(
      node: 0,
      kind: kind,
      name: name,
      remote: remote,
      synced: synced,
      conflicted: false,
      tracked: remote != null && synced,
    );

/// The Settings group titled [title].
Finder _group(String title) => find.byWidgetPredicate((widget) => widget is SettingsGroup && widget.title == title);

/// jj's error for [revset], which ends where an expression must follow.
ZanshinFfiException _unparsed(String revset) {
  final int column = revset.length + 1;
  return ZanshinFfiException.withReport(
    'jj.revset_parse_error',
    ' --> 1:$column\n  |\n1 | $revset\n  | ${' ' * revset.length}^---\n  |\n  = expected <expression>',
    precondition: null,
    warnings: const <ZanshinWarning>[],
    revsetError: RevsetErrorDetail(
      kind: RevsetErrorKind.syntaxError,
      span: RevsetSpan(offset: revset.length, length: 0),
      symbol: null,
      candidates: const <String>[],
      message: 'Syntax error at $column: expected <expression>',
    ),
  );
}

/// A revset that resolves and fails on evaluation, and jj's error for it.
const _failing = 'exactly(none(), 1)';
const _unevaluated = ZanshinFfiException(
  'jj.revset_resolution_error',
  'The revset has fewer than the expected 1 revisions (got 0)',
);

ConfigEntry _entry(String name, String value, ConfigValueSource source) =>
    ConfigEntry(name: name, value: value, source: source, path: null, overridden: false);
