// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderEditable, RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart' show immutableHeadsKey;
import 'package:zanshin/src/features/settings/settings_config_file_page.dart';
import 'package:zanshin/src/features/settings/settings_window_state.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show LeaveKind, settingsWindowKey;
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show GeneralSettings;
import 'package:zanshin_ui/zanshin_ui.dart' show ZsScrollArea, ZsType;

import '../../helpers/bold_marks.dart';
import '../../helpers/fake_projects.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/settings_rig.dart';
import '../../helpers/tab_walk.dart';

const _userPath = '/Users/me/.config/jj/config.toml';
const _repoPath = '/Users/me/.config/jj/repos/r-zanshin/config.toml';
const _userText = '[ui]\npager = "less -FRX"\n';

/// The config file of a project that does not open because of it.
const ProjectConfigFile _broken = (
  root: '/r/broken',
  file: '/Users/me/.config/jj/repos/r-broken/config.toml',
  name: 'broken',
);
const _brokenText = '[ui]\npager = "less\n';

extension on SettingsRig {
  /// The page's one text field, the editor.
  Finder get editor => find.byType(EditableText);

  String get editorText => tester.widget<EditableText>(editor).controller.text;

  /// The Settings window on [_broken]'s file, whose save is to open its project; [project] opens the rig's project.
  Future<void> openBroken({bool project = false}) async {
    env.configFileTexts[_broken.file] = _brokenText;
    env.configFileTexts[_repoPath] = '# zanshin\n';
    await pump(project: project);
    session.startRepair((path: _broken.root, file: _broken.file, group: null, index: null, opens: true));
    state.showProjectFile(_broken);
    await settle();
  }

  /// Lets the session finish what a save started (its settings writes are real file IO).
  Future<void> settleSession() async {
    var done = false;
    unawaited(session.refreshed().whenComplete(() => done = true));
    await settleUntil(() => done);
  }

  /// Lets a session go on (its settings writes are real file IO) until [done].
  Future<void> settleUntil(ValueGetter<bool> done) async {
    while (!done()) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
      // With a duration, so the session's wait for a turn of the event loop ends.
      await tester.pump(Duration.zero);
    }
    await settle();
  }

  /// The Settings window on [target] with Edit… pressed.
  Future<void> openConfig({SettingsTarget target = SettingsTarget.general}) async {
    env.configFileTexts[_userPath] ??= _userText;
    await pump(target: target);
    await tap('settings-config-edit');
  }

  Future<void> edit(String text) async {
    await tester.enterText(editor, text);
    await settle();
  }

  /// Taps [button] in the Discard sheet and lets the sheet leave.
  Future<void> answer(String button) async {
    await tester.tap(find.text(button).last);
    await tester.pumpAndSettle();
  }

  /// Lets "✓ Saved" go.
  Future<void> afterSaved() => tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpIconRegistry();

  group('ConfigParseFailure', () {
    test("maps jj's byte span onto the draft's characters, past non-ASCII text", () {
      const draft = 'name = "Rälph"\nx = y';
      final ConfigParseFailure failure = ConfigParseFailure.of(
        const ZanshinFfiException('jj.config_parse_error', '20..21\ninvalid string\nexpected `"`, `\'`'),
        draft,
      )!;

      expect(failure.range, const TextRange(start: 19, end: 20));
      expect(failure.range!.textInside(draft), 'y');
      expect((failure.line, failure.column), (2, 5));
      expect(failure.message, 'invalid string\nexpected `"`, `\'`');
    });

    test('a span on the first line; a context without a span is only the message; other codes are none', () {
      final ConfigParseFailure failure = ConfigParseFailure.of(
        const ZanshinFfiException('jj.config_parse_error', '8..12\ninvalid string'),
        'pager = less',
      )!;
      expect((failure.line, failure.column, failure.range), (1, 9, const TextRange(start: 8, end: 12)));

      final ConfigParseFailure bare = ConfigParseFailure.of(
        const ZanshinFfiException('jj.config_parse_error', 'expected newline'),
        'a = 1 2',
      )!;
      expect((bare.message, bare.range, bare.line), ('expected newline', null, null));

      expect(ConfigParseFailure.of(const ZanshinFfiException('jj.config_error', 'nope'), ''), isNull);
    });
  });

  group('SettingsWindowState', () {
    test('a config page per tab; leaving one with edits asks, a refusal stays, a left page closes', () async {
      final answers = <bool>[false, true];
      var asked = 0;
      final state = SettingsWindowState()
        ..projectOpen = true
        ..confirmDiscard = () async {
          asked++;
          return answers.removeAt(0);
        };
      addTearDown(state.dispose);

      state.openPage(SettingsPage.configFile);
      expect((state.tab, state.page), (SettingsTab.general, SettingsPage.configFile));
      state.selectTab(SettingsTab.project);
      expect((state.tab, state.page), (SettingsTab.project, null), reason: 'no edits: it just leaves, and closes');
      state.selectTab(SettingsTab.general);
      expect(state.page, isNull, reason: 'coming back shows the tab');

      state
        ..openPage(SettingsPage.configFile)
        ..editing = true
        ..selectTab(SettingsTab.project);
      await Future<void>.delayed(Duration.zero);
      expect((asked, state.tab, state.page), (1, SettingsTab.general, SettingsPage.configFile), reason: 'Cancel');

      state.show(SettingsTarget.project);
      await Future<void>.delayed(Duration.zero);
      expect((asked, state.tab, state.page), (2, SettingsTab.project, null), reason: 'Discard');
      expect(state.editing, isFalse);
    });

    test('an entry point staying on the page does not ask; a closed window and a closed project drop the pages', () {
      final state = SettingsWindowState()
        ..projectOpen = true
        ..confirmDiscard = () => throw StateError('asked');
      addTearDown(state.dispose);

      state
        ..openPage(SettingsPage.configFile)
        ..editing = true
        ..show(SettingsTarget.general);
      expect(state.page, SettingsPage.configFile);

      state
        ..editing = false
        ..showProjectFile(_broken)
        ..editing = true
        ..show(SettingsTarget.general);
      expect((state.page, state.projectFile, state.editing), (SettingsPage.configFile, _broken, true));

      state.windowClosed();
      expect((state.page, state.editing), (null, false));

      state
        ..selectTab(SettingsTab.project)
        ..openPage(SettingsPage.configFile)
        ..editing = true
        ..projectOpen = false;
      expect((state.tab, state.page, state.editing), (SettingsTab.general, null, false));
    });

    test("a project's file is a page of its own: another file asks first, the same one does not", () async {
      final answers = <bool>[];
      final state = SettingsWindowState()..confirmDiscard = () async => answers.removeAt(0);
      addTearDown(state.dispose);
      const ProjectConfigFile other = (root: '/r/other', file: '/c/other.toml', name: 'other');
      Future<void> leaveTo(VoidCallback change, {required bool discard}) async {
        answers.add(discard);
        state.editing = true;
        change();
        await Future<void>.delayed(Duration.zero);
        expect(answers, isEmpty, reason: 'asked once');
      }

      state
        ..openPage(SettingsPage.configFile)
        ..showProjectFile(_broken);
      expect((state.tab, state.page, state.projectFile), (SettingsTab.general, SettingsPage.configFile, _broken));

      state
        ..editing = true
        ..showProjectFile(_broken);
      expect((state.projectFile, state.editing), (_broken, true), reason: 'the same file: the edits stay');

      await leaveTo(() => state.showProjectFile(other), discard: false);
      expect((state.projectFile, state.editing), (_broken, true));
      await leaveTo(() => state.showProjectFile(other), discard: true);
      expect((state.projectFile, state.editing), (other, false));
      await leaveTo(() => state.show(SettingsTarget.userConfigFile), discard: false);
      expect(state.projectFile, other);
      await leaveTo(() => state.show(SettingsTarget.userConfigFile), discard: true);
      expect((state.page, state.projectFile, state.editing), (SettingsPage.configFile, null, false));
      await leaveTo(() => state.showProjectFile(_broken), discard: false);
      expect(state.projectFile, isNull, reason: "the user's file has edits");
    });

    test("a project's file goes when its page is left: back, the other tab, a closed window", () {
      for (final (String way, ValueSetter<SettingsWindowState> leave) in <(String, ValueSetter<SettingsWindowState>)>[
        ('back', (state) => state.closePage()),
        ('the other tab', (state) => state.selectTab(SettingsTab.project)),
        ('a closed window', (state) => state.windowClosed()),
      ]) {
        final state = SettingsWindowState()
          ..projectOpen = true
          ..showProjectFile(_broken);
        addTearDown(state.dispose);
        leave(state);
        expect((state.page, state.projectFile), (null, null), reason: way);
      }
    });
  });

  group('the Config file page', () {
    testWidgets("General › Edit… shows the user file's exact text, Save and Revert off; no Edit… on the page", (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();

      expect(rig.state.page, SettingsPage.configFile);
      expect(find.text('Config file'), findsWidgets);
      expect(find.text(_userPath), findsOneWidget, reason: "the well's bar");
      expect(rig.editorText, _userText);
      expect(find.text('1\n2\n3', findRichText: true), findsOneWidget, reason: 'line numbers, the last line empty');
      expect(rig.id('settings-config-edit'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^Contents of $_userPath')), findsOneWidget);

      await rig.tap('settings-config-save');
      await rig.tap('settings-config-revert');
      expect(rig.env.configFileWrites, isEmpty, reason: 'both off while nothing changed');
    });

    testWidgets("the editor and the gutter draw in the scope's code style; the gutter widens to fit", (
      tester,
    ) async {
      double gutter() => tester.getTopLeft(find.byType(EditableText)).dx;
      final rig = SettingsRig(tester);
      await rig.openConfig();
      final double narrow = gutter();
      expect(tester.widget<EditableText>(rig.editor).style.fontSize, 11, reason: 'ZsType.code without a scope');

      final big = SettingsRig(tester)
        ..codeStyle = codeTextStyle(const GeneralSettings(codeFont: 'Menlo', codeSize: 40), const ['Menlo']);
      // 11 lines: two digits.
      big.env.configFileTexts[_userPath] = '\n' * 10;
      await big.openConfig();
      final EditableText editor = tester.widget<EditableText>(big.editor);
      final TextStyle style = editor.style;
      expect((style.fontFamily, style.fontSize), ('Menlo', 40));
      final StrutStyle strut = editor.strutStyle;
      expect((strut.fontSize, strut.height, strut.forceStrutHeight), (40, 1.65, true), reason: 'lines 1.65 × size');
      final Finder numbersText = find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().endsWith('10\n11'),
      );
      final RichText numbers = tester.widget<RichText>(numbersText);
      final TextStyle numbersStyle = numbers.text.style!;
      expect((numbersStyle.fontFamily, numbersStyle.fontSize), ('Menlo', 40));
      expect(numbers.strutStyle, strut, reason: 'the numbers stay level with their lines');
      expect(gutter(), greaterThan(narrow), reason: 'two digits at 40 are wider than 44 px');
      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(numbersText);
      expect(
        paragraph.size.width - paragraph.getMaxIntrinsicWidth(double.infinity),
        greaterThanOrEqualTo(10),
        reason: "wide numbers keep off the well's left edge",
      );
    });

    testWidgets('Project › Edit… edits the repo file', (tester) async {
      final rig = SettingsRig(tester);
      rig.env.configFileTexts[_repoPath] = '[revset-aliases]\n';
      await rig.openConfig(target: SettingsTarget.project);

      expect(find.text(_repoPath), findsOneWidget);
      expect(rig.editorText, '[revset-aliases]\n');
      expect(find.textContaining('jj’s settings for zanshin only', findRichText: true), findsOneWidget);
    });

    testWidgets('a failed read shows its text and no editor', (tester) async {
      final rig = SettingsRig(tester);
      rig.env.configFileReadFailure = const ZanshinFfiException('jj.config_error', 'Permission denied');
      await rig.openConfig();

      expect(find.text('Permission denied'), findsOneWidget);
      expect(rig.id('settings-config-editor'), findsNothing);
    });

    testWidgets('Save writes the draft to the path read, shows Saved, re-reads the rows and tells the graph', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      var writes = 0;
      rig.env.configWrites.addListener(() => writes++);
      rig.env.onConfigFileWrite = (path, text) => rig.env.configEntries['user.name'] = <ConfigEntry>[
        const ConfigEntry(
          name: 'user.name',
          value: '"Ralph"',
          source: ConfigValueSource.user,
          path: null,
          overridden: false,
        ),
      ];
      await rig.openConfig();

      await rig.edit('[user]\nname = "Ralph"\n');
      final Finder edited = find.text('Edited');
      expect(edited, findsOneWidget);
      await rig.tap('settings-config-save');

      expect(rig.env.configFileWrites, <String>['$_userPath [user]\nname = "Ralph"\n']);
      final Finder saved = find.text('Saved');
      expect(saved, findsOneWidget);
      expect(edited, findsNothing);
      expect(writes, 1, reason: 'other windows read again');
      expect(rig.model.configChanges, 1);
      expect(rig.content.viewModel.stringValue('user.name', project: false), 'Ralph');
      expect(rig.state.editing, isFalse);

      await rig.afterSaved();
      expect(saved, findsNothing);
    });

    testWidgets(
      "a right click opens the DS text menu; its Undo reverts the editor's last edit",
      (tester) async {
        final rig = SettingsRig(tester);
        await rig.openConfig();
        // The undo history records an edit once its throttle (500 ms) has passed.
        await rig.edit('a = 1\n');
        await tester.pump(const Duration(seconds: 1));
        await rig.edit('a = 2\n');
        await tester.pump(const Duration(seconds: 1));

        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(rig.editor),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.up();
        await tester.pumpAndSettle();
        for (final label in <String>['Undo', 'Redo', 'Cut', 'Copy', 'Paste', 'Select all']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        await tester.tap(find.text('Undo'));
        // The activation blink, then the command.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(rig.editorText, 'a = 1\n');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('⌃↩ opens the text menu and leaves the text as it is; ↩ in it runs a row', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await tester.showKeyboard(rig.editor);
      await tester.pump();
      final FocusNode focus = tester.widget<EditableText>(rig.editor).focusNode;

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      // AppKit's text input inserts a line separator for a key that Flutter leaves to it.
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.enter), isTrue);
      expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter), isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Select all'), findsOneWidget);
      expect(rig.editorText, _userText);
      expect(focus.hasPrimaryFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(find.text('Select all'), findsNothing);
      expect(
        tester.widget<EditableText>(rig.editor).controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: _userText.length),
      );
      expect(rig.editorText, _userText);
      expect(focus.hasPrimaryFocus, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('⌘S saves', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
      await rig.settle();

      expect(rig.env.configFileWrites, <String>['$_userPath a = 1\n']);
      await rig.afterSaved();
    });

    testWidgets('↩ on a focused Revert saves the draft, not reverts it', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');
      await tabTo(tester, 'settings-config-revert');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await rig.settle();

      expect(rig.env.configFileWrites, <String>['$_userPath a = 1\n']);
      expect(rig.editorText, 'a = 1\n');
      await rig.afterSaved();
    });

    testWidgets('a clean draft: ↩ on the focused back link does nothing', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await tester.showKeyboard(rig.editor);
      await tabTo(tester, 'settings-page-back');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await rig.settle();

      expect(rig.env.configFileWrites, isEmpty);
      expect(rig.id('settings-config-editor'), findsOneWidget, reason: 'the page stays');
    });

    testWidgets('↩ in the editor is left to it (a new line) and saves nothing', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
      await rig.settle();

      expect(rig.env.configFileWrites, isEmpty);
    });

    testWidgets("a parse error writes nothing and shows jj's message at its line and column; Show; Revert clears it", (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      rig.env.configFileWriteFailure = const ZanshinFfiException(
        'jj.config_parse_error',
        '8..12\ninvalid string\nexpected `"`, `\'`',
      );
      await rig.openConfig();
      await rig.edit('pager = less');

      await rig.tap('settings-config-save');

      expect(rig.env.configFileWrites, isEmpty);
      expect(find.text('Not saved: line 1, column 9'), findsOneWidget);
      expect(find.text('invalid string\nexpected `"`, `\'`'), findsOneWidget);
      expect(
        find.text('jj only writes a file it can read back. Fix the marked spot, or Revert to the saved file.'),
        findsOneWidget,
      );
      final Finder errorRow = rig.id('settings-config-error');
      expect(errorRow, findsOneWidget);
      final EditableText editor = tester.widget<EditableText>(rig.editor);
      expect(editor.focusNode.hasFocus, isTrue, reason: 'the caret goes to the spot');
      expect(editor.controller.selection, const TextSelection.collapsed(offset: 8));

      editor.controller.selection = const TextSelection.collapsed(offset: 0);
      await rig.tap('settings-config-show');
      final TextSelection selectionAfterShow = editor.controller.selection;
      expect(selectionAfterShow, const TextSelection.collapsed(offset: 8));

      await rig.tap('settings-config-revert');
      expect(rig.editorText, _userText);
      expect(errorRow, findsNothing);
    });

    testWidgets('a refused Save and Show bring a marked spot out of view onto the screen', (tester) async {
      final rig = SettingsRig(tester);
      final draft = '${'a = 1\n' * 200}${'k' * 300} = bad';
      final int spot = draft.length - 3;
      rig.env.configFileWriteFailure = ZanshinFfiException('jj.config_parse_error', '$spot..${spot + 3}\ninvalid');
      await rig.openConfig();
      await rig.edit(draft);
      final Finder well = find.ancestor(of: rig.editor, matching: find.byType(ZsScrollArea));
      final EditableTextState editor = tester.state<EditableTextState>(rig.editor);
      Rect caret() {
        final RenderEditable box = editor.renderEditable;
        return MatrixUtils.transformRect(
          box.getTransformTo(null),
          box.getLocalRectForCaret(TextPosition(offset: spot)),
        );
      }

      // Both scroll views back to the start: the spot, at the end of the last line, is out of view.
      Future<void> scrollHome() async {
        for (final ScrollableState scrollable in tester.stateList<ScrollableState>(
          find.descendant(of: well, matching: find.byType(Scrollable)),
        )) {
          scrollable.position.jumpTo(0);
        }
        await rig.settle();
      }

      await scrollHome();
      expect(tester.getRect(well).contains(caret().center), isFalse, reason: 'the setup');

      await rig.tap('settings-config-save');
      expect(tester.getRect(well).contains(caret().center), isTrue, reason: 'the refused Save');

      await scrollHome();
      await rig.tap('settings-config-show');
      expect(tester.getRect(well).contains(caret().center), isTrue, reason: 'Show');
    });

    testWidgets('a parse error without a span and another failure show "Not saved" and the text, nothing marked', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      rig.env.configFileWriteFailure = const ZanshinFfiException('jj.config_parse_error', 'expected newline');
      await rig.openConfig();
      await rig.edit('a = 1 2');

      await rig.tap('settings-config-save');
      final Finder notSaved = find.text('Not saved');
      expect(notSaved, findsOneWidget);
      expect(find.text('expected newline'), findsOneWidget);
      expect(rig.id('settings-config-show'), findsNothing);

      rig.env.configFileWriteFailure = const ZanshinFfiException('jj.config_error', 'Permission denied');
      await rig.tap('settings-config-save');
      expect(notSaved, findsOneWidget);
      expect(find.text('Permission denied'), findsOneWidget);
    });

    testWidgets('back with edits asks; Cancel stays with the edits; Discard leaves', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');

      await rig.tap('settings-page-back');
      expect(find.text('Discard your edits to config.toml?'), findsOneWidget);
      expect(find.text('The file stays as you last saved it.'), findsOneWidget);
      await rig.answer('Cancel');
      expect(rig.state.page, SettingsPage.configFile);
      expect(rig.editorText, 'a = 1\n');

      await rig.tap('settings-page-back');
      await rig.answer('Discard edits');
      final SettingsPage? pageAfterDiscard = rig.state.page;
      expect(pageAfterDiscard, isNull);
      expect(rig.env.configFileWrites, isEmpty);
    });

    testWidgets('the window shows unsaved edits from the first edit until Save, Revert, the saved text or Discard', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      bool edited() => rig.windows.isEdited(settingsWindowKey);
      expect(edited(), isFalse, reason: 'an open page alone is no edit');

      await rig.edit('a = 1\n');
      expect(edited(), isTrue, reason: 'the first edit');
      await rig.tap('settings-config-save');
      expect(edited(), isFalse, reason: 'saved');
      await rig.afterSaved();

      await rig.edit('a = 2\n');
      expect(edited(), isTrue);
      await rig.tap('settings-config-revert');
      expect(edited(), isFalse, reason: 'reverted');

      await rig.edit('a = 3\n');
      expect(edited(), isTrue);
      await rig.edit('a = 1\n');
      expect(edited(), isFalse, reason: 'typed back to the saved text');

      await rig.edit('a = 4\n');
      await rig.tap('settings-page-back');
      await rig.answer('Discard edits');
      expect(rig.state.page, isNull);
      expect(edited(), isFalse, reason: 'discarded');
    });

    testWidgets('the other tab with edits asks first', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');

      await tester.tap(find.descendant(of: rig.id('settings-tabs'), matching: find.text('zanshin')));
      await rig.settle();
      expect(find.text('Discard your edits to config.toml?'), findsOneWidget);
      await rig.answer('Discard edits');

      expect((rig.state.tab, rig.state.page), (SettingsTab.project, null));
      rig.state.selectTab(SettingsTab.general);
      await rig.settle();
      expect(rig.state.page, isNull, reason: 'the left page closed');
    });

    testWidgets('closing the window with edits asks; Cancel keeps it, Discard closes', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');

      Future<void> closing = rig.content.close();
      await rig.settle();
      await rig.answer('Cancel');
      await closing;
      expect(rig.state.page, SettingsPage.configFile);

      closing = rig.content.close();
      await rig.settle();
      await rig.answer('Discard edits');
      await closing;
      final SettingsPage? pageAfterDiscard = rig.state.page;
      expect(pageAfterDiscard, isNull);
    });

    testWidgets('closing the project or quitting (the close guard) asks with edits, and only then', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();

      expect(await rig.windows.mayClose(), isTrue, reason: 'no edits');
      final Finder discardQuestion = find.text('Discard your edits to config.toml?');
      expect(discardQuestion, findsNothing);

      await rig.edit('a = 1\n');
      Future<bool> asking = rig.windows.mayClose();
      await rig.settle();
      expect(discardQuestion, findsOneWidget);
      await rig.answer('Cancel');
      expect(await asking, isFalse);

      asking = rig.windows.mayClose();
      await rig.settle();
      await rig.answer('Discard edits');
      expect(await asking, isTrue);
    });

    for (final keeps in <bool>[true, false]) {
      testWidgets('a project created while edits are open asks about them once, when it is through: '
          '${keeps ? 'Cancel keeps them and lists it' : 'Discard edits opens it'}', (tester) async {
        final rig = SettingsRig(tester);
        await rig.openConfig();
        final repos = FakeProjectRepos();
        final registry = ProjectRegistry(rig.store);
        final session = ProjectSession(
          registry: registry,
          repos: repos,
          mayLeave: () => rig.windows.mayClose(kind: LeaveKind.switchProject),
        );
        addTearDown(session.dispose);
        await tester.runAsync(() => session.open(settingsRigProject));
        await rig.edit('a = 1\n');

        repos.creationGate = Completer<void>();
        ProjectOpenOutcome? outcome;
        unawaited(session.initRepo('/r/new').then((ended) => outcome = ended));
        final Finder question = find.text('Discard your edits to config.toml?');
        await rig.settleUntil(() => repos.log.contains('init /r/new') || question.evaluate().isNotEmpty);
        expect(question, findsNothing, reason: 'it starts without a question');

        repos.creationGate!.complete();
        await rig.settleUntil(() => question.evaluate().isNotEmpty || outcome != null);
        expect(question, findsOneWidget);
        await rig.answer(keeps ? 'Cancel' : 'Discard edits');
        await rig.settleUntil(() => outcome != null);
        expect(question, findsNothing);
        expect(outcome, keeps ? isA<ProjectAdded>() : isA<ProjectOpened>());
        expect(registry.entry('/r/new'), isNotNull);
        expect(session.current?.path, keeps ? settingsRigProject : '/r/new');
        expect(rig.state.editing, keeps);
      });
    }

    testWidgets("the mark and Show follow the refused draft only; jj's message stays", (tester) async {
      final rig = SettingsRig(tester);
      rig.env.configFileWriteFailure = const ZanshinFfiException('jj.config_parse_error', '8..12\ninvalid string');
      await rig.openConfig();
      await rig.edit('pager = less');
      await rig.tap('settings-config-save');
      final Finder show = rig.id('settings-config-show');
      expect(show, findsOneWidget);

      await rig.edit('pager = lesss');
      expect(show, findsNothing);
      expect(find.text('invalid string'), findsOneWidget);
    });

    testWidgets("the open project's page, dropped with edits by a project switch, reports no edits", (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig(target: SettingsTarget.project);
      await rig.edit('a = 1\n');
      expect(rig.state.editing, isTrue);

      await tester.runAsync(() => rig.session.open('/r/other'));
      await rig.settle();
      expect((rig.state.tab, rig.state.page), (SettingsTab.project, SettingsPage.configFile));
      final bool editingAfterSwitch = rig.state.editing;
      expect(editingAfterSwitch, isFalse);
      expect(rig.editorText, isEmpty, reason: "the other project's file");
    });

    testWidgets("the user's page keeps its edits when a project closes, unless the close discarded them", (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      await rig.edit('a = 1\n');

      await tester.runAsync(rig.session.closeProject);
      await rig.settle();
      expect((rig.editorText, rig.state.editing), ('a = 1\n', true));

      final Future<bool> asking = rig.windows.mayClose();
      await rig.settle();
      await rig.answer('Discard edits');
      expect(await asking, isTrue);
      await rig.settle();
      expect((rig.editorText, rig.state.editing), (_userText, false));
    });

    for (final project in <bool>[false, true]) {
      testWidgets("a project's own file shows as on disk and names its project, with "
          '${project ? 'another' : 'no'} project open', (tester) async {
        final rig = SettingsRig(tester);
        await rig.openBroken(project: project);

        expect(rig.editorText, _brokenText);
        expect(find.text(_broken.file), findsOneWidget, reason: "the well's bar");
        final Finder intro = find.text('jj’s settings for broken only. They win over your user file.');
        expect(
          boldMarks(
            tester.widget<RichText>(find.descendant(of: intro, matching: find.byType(RichText))).text,
            weight: ZsType.fwSemibold,
          ),
          'jj’s settings for *broken* only. They win over your user file.',
        );
        final Finder scope = find.byKey(const ValueKey<String>('settings-scope'));
        expect(
          boldMarks(tester.widget<Text>(scope).textSpan!, weight: ZsType.fwSemibold),
          'For *broken* only · ${_broken.file}',
        );
        expect(find.bySemanticsLabel('Back to General'), findsOneWidget);

        await rig.edit('a = 1\n');
        await rig.tap('settings-config-save');
        expect(rig.env.configFileWrites, <String>['${_broken.file} a = 1\n']);
        await rig.settleSession();
        await rig.afterSaved();
        expect(rig.session.current?.path, project ? settingsRigProject : _broken.root);
      });
    }

    testWidgets("edits of another file stay until Discard: a project's file asks first", (tester) async {
      final rig = SettingsRig(tester);
      rig.env.configFileTexts[_broken.file] = _brokenText;
      await rig.openConfig();
      await rig.edit('a = 1\n');

      rig.state.showProjectFile(_broken);
      await rig.settle();
      expect(find.text('Discard your edits to config.toml?'), findsOneWidget);
      await rig.answer('Cancel');
      expect((rig.editorText, find.text(_userPath).evaluate().length), ('a = 1\n', 1));

      rig.state.showProjectFile(_broken);
      await rig.settle();
      await rig.answer('Discard edits');
      await rig.settle();
      expect((rig.editorText, find.text(_broken.file).evaluate().length), (_brokenText, 1));
      expect(rig.env.configFileWrites, isEmpty);
    });

    testWidgets('a save that opens the project keeps the page, its "Saved" and what is typed after it', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openBroken();
      await rig.edit('a = 1\n');
      await rig.tap('settings-config-save');
      await rig.settleSession();
      expect(rig.session.current?.path, _broken.root);
      expect((rig.editorText, find.text('Saved').evaluate().length), ('a = 1\n', 1));
      await rig.afterSaved();

      // Once more, typing while the project opens.
      unawaited(rig.session.closeProject());
      await rig.settleSession();
      rig.session.startRepair((path: _broken.root, file: _broken.file, group: null, index: null, opens: true));
      await rig.edit('a = 2\n');
      await rig.tap('settings-config-save');
      expect(rig.session.current, isNull, reason: 'the open still runs');
      await rig.edit('a = 23\n');
      await rig.settleSession();
      expect(rig.session.current?.path, _broken.root);
      expect((rig.editorText, rig.state.editing), ('a = 23\n', true));
      expect(rig.env.configFileTexts[_broken.file], 'a = 2\n');
      await rig.afterSaved();
    });

    testWidgets('a refused save opens nothing and keeps the repair', (tester) async {
      final rig = SettingsRig(tester);
      rig.env.configFileWriteFailure = const ZanshinFfiException('jj.config_parse_error', '8..12\ninvalid string');
      await rig.openBroken();
      await rig.edit('pager = less');

      await rig.tap('settings-config-save');
      await rig.settleSession();

      expect(find.text('Not saved: line 1, column 9'), findsOneWidget);
      expect(rig.session.current, isNull);
      expect(rig.session.repair.value?.file, _broken.file);
    });

    testWidgets('a save that lands after the window closed still opens the project', (tester) async {
      final rig = SettingsRig(tester);
      final held = Completer<void>();
      rig.env.configFileWriteHeld = held.future;
      await rig.openBroken();
      await rig.edit('a = 1\n');
      await rig.tap('settings-config-save');

      await tester.pumpWidget(const SizedBox());
      held.complete();
      await tester.pump();
      await rig.settleSession();

      expect(rig.session.current?.path, _broken.root);
    });

    testWidgets('a change on disk shows without edits, and raises the notice with Reload over edits', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      final StreamController<void> disk = rig.env.fileChangeControllers[_userPath]!;
      addTearDown(disk.close);

      final Map<String, String> texts = rig.env.configFileTexts;
      texts[_userPath] = 'b = 2\n';
      disk.add(null);
      await rig.settle();
      expect(rig.editorText, 'b = 2\n');
      final Finder staleNotice = rig.id('settings-config-stale');
      expect(staleNotice, findsNothing);

      await rig.edit('c = 3\n');
      texts[_userPath] = 'd = 4\n';
      disk.add(null);
      await rig.settle();
      expect(find.text('The file changed on disk while you edited it.'), findsOneWidget);
      expect(rig.editorText, 'c = 3\n');

      await rig.tap('settings-config-reload');
      expect(rig.editorText, 'd = 4\n');
      expect(staleNotice, findsNothing);
      expect(find.text('Edited'), findsNothing);
    });

    testWidgets('a change on disk and back to the saved text drops the notice; the draft and saved text stay', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfig();
      final StreamController<void> disk = rig.env.fileChangeControllers[_userPath]!;
      addTearDown(disk.close);
      await rig.edit('c = 3\n');

      final Map<String, String> texts = rig.env.configFileTexts;
      texts[_userPath] = 'd = 4\n';
      disk.add(null);
      await rig.settle();
      final Finder staleNotice = rig.id('settings-config-stale');
      expect(staleNotice, findsOneWidget);

      texts[_userPath] = _userText;
      disk.add(null);
      await rig.settle();
      expect(staleNotice, findsNothing);
      expect(rig.editorText, 'c = 3\n');
      await rig.tap('settings-config-revert');
      expect(rig.editorText, _userText, reason: 'the saved text is still the file');
    });

    testWidgets('a saved alias reaches the Immutable commits page', (tester) async {
      final rig = SettingsRig(tester);
      const alias = '"trunk() | tags()"';
      rig.env.onConfigFileWrite = (path, text) => rig.env.configEntries[immutableHeadsKey] = <ConfigEntry>[
        ConfigEntry(
          name: immutableHeadsKey,
          value: alias,
          source: ConfigValueSource.repo,
          path: path,
          overridden: false,
        ),
      ];
      await rig.openConfig(target: SettingsTarget.project);
      expect(rig.state.page, SettingsPage.configFile);
      expect(find.text(_repoPath), findsOneWidget);
      expect(rig.editor, findsOneWidget);

      await rig.edit('[revset-aliases]\n"immutable_heads()" = $alias\n');
      await rig.tap('settings-config-save');
      await rig.afterSaved();
      await rig.tap('settings-page-back');
      final SettingsPage? pageAfterBack = rig.state.page;
      expect(pageAfterBack, isNull, reason: 'saved: no question');
      rig.state.openPage(SettingsPage.immutableCommits);
      await rig.settle();

      expect(rig.model.configChanges, 1);
      expect(find.textContaining('"immutable_heads()" = "trunk() | tags()"', findRichText: true), findsOneWidget);
    });
  });
}
