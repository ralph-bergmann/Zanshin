// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerScrollEvent, kSecondaryMouseButton;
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

  /// Where the page shows: between the scope line and the buttons below the page.
  Rect get room => Rect.fromLTRB(
    0,
    tester.getRect(find.byKey(const ValueKey<String>('settings-scope'))).bottom,
    tester.view.physicalSize.width,
    tester.getRect(id('settings-config-revert')).top,
  );

  /// The editor's area in the well.
  Rect get area => tester.getRect(find.ancestor(of: editor, matching: find.byType(ZsScrollArea)).first);

  /// How far the text's last line is above the editor's bottom edge: the text's padding while the editor is at the end
  /// of its text, more while it bounces there.
  double get belowText => area.bottom - caretAt(editorText.length).bottom;

  /// How far the text's first line is below the editor's top edge, as [belowText] at the start of the text.
  double get aboveText => caretAt(0).top - area.top;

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

  /// The config page on a file of [_longText], in a window of [size].
  Future<void> openConfigIn(Size size) async {
    env.configFileTexts[_userPath] = _longText;
    await openConfig();
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  /// Puts [_longDraft] into the editor and lets it scroll to its caret, at the end.
  Future<void> editLong() async {
    await edit(_longDraft);
    await tester.pumpAndSettle();
  }

  /// Has jj refuse every Save with a message of [lines] lines, at [spot] in the draft when given.
  void refuse({int? spot, int lines = 2, String code = 'jj.config_parse_error'}) {
    final String message = <String>[for (var line = 1; line <= lines; line++) 'reason $line'].join('\n');
    env.configFileWriteFailure = ZanshinFfiException(code, spot == null ? message : '$spot..${spot + 1}\n$message');
  }

  /// A click with the mouse, which takes the focus from the editor, and what it starts.
  Future<void> click(String identifier) async {
    await tester.tap(id(identifier), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
  }

  /// A key with ⌘ held.
  Future<void> command(LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
    await tester.pumpAndSettle();
  }

  /// Where the caret stands at [offset] of the text.
  Rect caretAt(int offset) {
    final RenderEditable box = tester.state<EditableTextState>(editor).renderEditable;
    return MatrixUtils.transformRect(box.getTransformTo(null), box.getLocalRectForCaret(TextPosition(offset: offset)));
  }

  /// Whether the caret at [offset] is in view, in the editor and in the page.
  bool caretShows(int offset) => area.intersect(room).contains(caretAt(offset).center);

  /// The wheel over the page's margin, where only the page can take it.
  Future<void> scrollPage(double delta) => _wheel(Offset(8, room.center.dy), delta);

  /// The wheel over the editor.
  Future<void> scrollEditor(double delta) => _wheel(area.intersect(room).center, delta);

  /// Two fingers on the trackpad over the editor, which scroll by [delta] and then rest, so nothing rolls on;
  /// [whileDown] runs before they lift.
  Future<void> trackpad(double delta, {VoidCallback? whileDown}) async {
    await pull(area.intersect(room).center, Offset(0, delta), whileDown: whileDown);
    await tester.pumpAndSettle();
  }

  /// A flick on the trackpad over the editor: two fingers scroll by [delta] and lift while they move.
  Future<void> flick(double delta) async {
    await fling(area.intersect(room).center, Offset(0, delta), 4000);
    await tester.pumpAndSettle();
  }

  /// [trackpad] at [at], up to the lift of the fingers.
  Future<void> pull(Offset at, Offset delta, {VoidCallback? whileDown}) async {
    await _pointAt(at);
    final pointer = TestPointer(9, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pointer.panZoomStart(at));
    for (var i = 1; i <= 10; i++) {
      await tester.sendEventToBinding(
        pointer.panZoomUpdate(
          at,
          pan: -delta * (i / 10),
          timeStamp: Duration(milliseconds: 100 * i),
        ),
      );
      await tester.pump();
    }
    whileDown?.call();
    await tester.sendEventToBinding(pointer.panZoomEnd(timeStamp: const Duration(seconds: 3)));
  }

  /// [flick] at [at] with [speed], up to the lift of the fingers.
  Future<void> fling(Offset at, Offset delta, double speed) async {
    await _pointAt(at);
    await tester.trackpadFlingFrom(at, -delta, speed);
  }

  /// Runs [gesture] with the text at one of its ends, and checks how the text springs back, in frames at 60 Hz from the
  /// end of [gesture]: it has one peak, and from there it falls to its place without a jump.
  Future<void> expectSmoothBounce(String reason, AsyncCallback gesture) async {
    final Offset rest = caretAt(0).topLeft;
    double overscroll() => (caretAt(0).topLeft - rest).distance;
    await gesture();
    final frames = <double>[overscroll()];
    while (tester.binding.hasScheduledFrame && frames.length < 300) {
      await tester.pump(const Duration(microseconds: 16667));
      frames.add(overscroll());
    }
    final double peak = frames.reduce(math.max);
    final all = '$reason:${frames.map((frame) => frame.round()).join(', ')}';
    expect(peak, greaterThan(20), reason: 'the text leaves its end, $all');
    for (final (int i, double frame) in frames.indexed.skip(1)) {
      final double before = frames[i - 1];
      if (i <= frames.indexOf(peak)) {
        expect(frame, greaterThanOrEqualTo(before), reason: 'rising, $all');
      } else {
        expect(frame, inInclusiveRange(before - peak / 4, before), reason: 'falling, $all');
      }
    }
    expect(frames.last, 0, reason: all);
  }

  /// Rests the mouse pointer at [at], where it is on a Mac while the fingers scroll.
  Future<void> _pointAt(Offset at) async {
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(at);
    await tester.pump();
  }

  Future<void> _wheel(Offset at, double delta) async {
    await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: Offset(0, delta)));
    await tester.pumpAndSettle();
  }
}

/// A file far longer than the editor shows.
final String _longText = 'a = 1\n' * 60;

/// [_longText] with an edit in its first line.
final _longDraft = 'b = 2\n${_longText}c = 3';

/// The window's least size, and a higher one the page does not fit either.
const _lowWindows = <Size>[Size(620, 420), Size(620, 500)];

/// The window's footer.
final Finder _windowFooter = find.textContaining('How the graph looks', findRichText: true);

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

      tester.view.physicalSize = const Size(620, 740);
      await rig.settle();
      expect(tester.getTopLeft(find.text('Permission denied')), const Offset(24, 237), reason: "in the well's place");
      expect(tester.getTopLeft(rig.id('settings-config-revert')), const Offset(415, 633));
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
      final Finder well = find.ancestor(of: rig.editor, matching: find.byType(ZsScrollArea)).first;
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
        final Finder intro = find.text('jj’s settings for broken only. They win over your user config.');
        expect(
          boldMarks(
            tester.widget<RichText>(find.descendant(of: intro, matching: find.byType(RichText))).text,
            weight: ZsType.fwSemibold,
          ),
          'jj’s settings for *broken* only. They win over your user config.',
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

  group('the Config file page and the height of its window', () {
    // On the Mac a click outside the editor takes its focus, and the trackpad bounces.
    final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

    testWidgets('at 620 × 740 without a refusal every part has its place; 160 more height go to the editor', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 740));

      for (final (String part, Rect rect, Rect pinned) in <(String, Rect, Rect)>[
        ('‹', tester.getRect(rig.id('settings-page-back')), const Rect.fromLTRB(18, 110, 134.5, 136)),
        ('the title', tester.getRect(find.text('Config file')), const Rect.fromLTRB(28, 140, 213.1, 162)),
        (
          'the intro',
          tester.getRect(find.textContaining('settings for every repository', findRichText: true)),
          const Rect.fromLTRB(28, 166, 528, 223),
        ),
        (
          'the well',
          tester.getRect(find.ancestor(of: find.text(_userPath), matching: find.byType(ClipRRect)).first),
          const Rect.fromLTRB(24, 237, 596, 619),
        ),
        ('the editor', rig.area, const Rect.fromLTRB(24, 267, 596, 619)),
        ('Revert', tester.getRect(rig.id('settings-config-revert')), const Rect.fromLTRB(415, 633, 514, 663)),
        ('Save', tester.getRect(rig.id('settings-config-save')), const Rect.fromLTRB(522, 633, 596, 663)),
      ]) {
        expect(rect, rectMoreOrLessEquals(pinned, epsilon: 0.1), reason: part);
      }
      final double height = rig.area.height;
      tester.view.physicalSize = const Size(620, 900);
      await tester.pumpAndSettle();
      expect(rig.area.height, height + 160);
    });

    testWidgets('at 620 × 740 a refusal of 2 lines fits: the editor gives it the room, and the page stays', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 740));
      rig.refuse(spot: 0);
      await rig.editLong();
      await rig.click('settings-config-save');

      final Rect error = tester.getRect(rig.id('settings-config-error'));
      expect(error.bottom, moreOrLessEquals(rig.room.bottom - 14, epsilon: 0.1));
      expect(rig.area.bottom, moreOrLessEquals(error.top - 14, epsilon: 0.1));
      expect(tester.getRect(rig.id('settings-page-back')).top, 110, reason: 'after the refusal');
      await rig.scrollPage(5000);
      expect(tester.getRect(rig.id('settings-page-back')).top, 110, reason: 'nothing to scroll');
    }, variant: mac);

    for (final size in <Size>[
      ..._lowWindows,
      // Wide enough for the intro, which stays 500 wide, to have fewer lines at the page's width.
      const Size(900, 420),
    ]) {
      for (final codeSize in <int>[11, 20]) {
        testWidgets('at ${size.width.toInt()} × ${size.height.toInt()} the editor has six lines of code size $codeSize, '
            'whatever stands beside it', (tester) async {
          final rig = SettingsRig(tester)..codeStyle = codeTextStyle(GeneralSettings(codeSize: codeSize), const []);
          await rig.openConfigIn(size);
          final double line = tester.state<EditableTextState>(rig.editor).renderEditable.preferredLineHeight;
          expect(line, moreOrLessEquals(1.65 * codeSize, epsilon: 0.5), reason: 'the setup');
          final double least = 6 * line + 16;
          // Not more either: the page would keep room that nothing fills, and scroll for it. Except beside the notice:
          // in the wide test font it has two lines at the width the page is measured with, and one in a wide window.
          void expectSixLines(String state, {bool notice = false}) => expect(
            rig.area.height,
            notice ? greaterThanOrEqualTo(least) : moreOrLessEquals(least, epsilon: 0.1),
            reason: state,
          );

          expectSixLines('as it opens');
          await rig.editLong();
          for (final lines in <int>[2, 30]) {
            rig.refuse(spot: 0, lines: lines);
            await rig.command(LogicalKeyboardKey.keyS);
            expect(find.textContaining('reason $lines'), findsOneWidget);
            expectSixLines('a refusal of $lines lines');
          }
          rig.env.configFileWriteFailure = ZanshinFfiException('jj.config_parse_error', '0..1\n${'a long line ' * 40}');
          await rig.command(LogicalKeyboardKey.keyS);
          expect(find.textContaining('a long line'), findsOneWidget);
          expectSixLines('a refusal whose one line wraps');
          rig.env.configFileTexts[_userPath] = 'c = 3\n';
          rig.env.fileChangeControllers[_userPath]!.add(null);
          await rig.settle();
          expect(rig.id('settings-config-stale'), findsOneWidget);
          expectSixLines('a refusal and the changed-on-disk notice', notice: true);
          await rig.click('settings-config-revert');
          expect(rig.id('settings-config-error'), findsNothing);
          expect(rig.id('settings-config-stale'), findsOneWidget);
          expectSixLines('the changed-on-disk notice', notice: true);
        });
      }
    }

    for (final Size size in _lowWindows) {
      for (final lines in <int>[0, 2, 30]) {
        testWidgets('at 620 × ${size.height.toInt()} with ${lines == 0 ? 'no refusal' : 'a refusal of $lines lines'} '
            'every part scrolls into view, above Revert and Save, which stay and work', (tester) async {
          final rig = SettingsRig(tester);
          await rig.openConfigIn(size);
          Future<void> prepare() async {
            await rig.editLong();
            if (lines > 0) {
              rig.refuse(spot: 0, lines: lines);
              await rig.click('settings-config-save');
            }
          }

          await prepare();
          final parts = <String, ValueGetter<Rect>>{
            '‹': () => tester.getRect(rig.id('settings-page-back')),
            'the title': () => tester.getRect(find.text('Config file')),
            "the well's bar": () => tester.getRect(find.text(_userPath)),
            'the editor': () => rig.area,
            if (lines > 0) ...<String, ValueGetter<Rect>>{
              "the message's heading": () => tester.getRect(find.text('Not saved: line 1, column 1')),
              "the message's end": () => tester.getRect(find.textContaining('jj only writes a file')),
            },
          };
          final seen = <String>{};
          await rig.scrollPage(-5000);
          for (var step = 0; step < 40; step++) {
            final Rect room = rig.room;
            for (final MapEntry(key: name, value: rect) in parts.entries) {
              if (rect().top >= room.top && rect().bottom <= room.bottom) {
                seen.add(name);
              }
            }
            await rig.scrollPage(20);
          }
          expect(seen, parts.keys.toSet());

          for (final (String end, double way) in <(String, double)>[('start', -5000), ('end', 5000)]) {
            await rig.scrollPage(way);
            final Rect foot = tester.getRect(_windowFooter);
            for (final button in <String>['settings-config-revert', 'settings-config-save']) {
              expect(tester.getRect(rig.id(button)).bottom, lessThan(foot.top), reason: '$button at the $end');
              expect(tester.getRect(rig.id(button)).overlaps(rig.area.intersect(rig.room)), isFalse, reason: button);
            }
            await rig.click('settings-config-revert');
            expect(rig.editorText, _longText, reason: 'Revert at the $end');

            await prepare();
            await rig.scrollPage(way);
            rig.env
              ..configFileWriteFailure = null
              ..configFileWrites.clear();
            await rig.click('settings-config-save');
            expect(rig.env.configFileWrites, <String>['$_userPath $_longDraft'], reason: 'Save at the $end');
            await rig.afterSaved();
            rig.env.configFileTexts[_userPath] = _longText;
            rig.env.fileChangeControllers[_userPath]!.add(null);
            await rig.settle();
            await prepare();
          }
        });
      }
    }

    for (final how in <String>['a click on Save', '⌘S']) {
      for (final (String what, int? spot, String code) in <(String, int?, String)>[
        ('a spot on line 1', 0, 'jj.config_parse_error'),
        ('a spot on the last line', _longDraft.length - 1, 'jj.config_parse_error'),
        ('no spot', null, 'jj.config_parse_error'),
        ('another failure', null, 'jj.config_error'),
      ]) {
        testWidgets("$how, refused with $what, shows jj's message from its heading", (tester) async {
          final rig = SettingsRig(tester);
          await rig.openConfigIn(const Size(620, 420));
          for (final lines in <int>[2, 30]) {
            for (final (String from, double way) in <(String, double)>[('start', -5000), ('end', 5000)]) {
              final reason = 'a message of $lines lines, the page at its $from';
              rig.refuse(spot: spot, lines: lines, code: code);
              await rig.editLong();
              await rig.scrollPage(way);
              await (how == '⌘S' ? rig.command(LogicalKeyboardKey.keyS) : rig.click('settings-config-save'));

              final Rect error = tester.getRect(rig.id('settings-config-error'));
              final Rect room = rig.room;
              expect(error.top, greaterThanOrEqualTo(room.top), reason: reason);
              if (lines == 2) {
                expect(error.bottom, lessThanOrEqualTo(room.bottom), reason: reason);
              } else {
                expect(error.top, lessThan(room.top + 8), reason: '$reason: what does not fit stays below');
                expect(error.bottom, greaterThan(room.bottom), reason: 'the setup');
              }
            }
          }
        }, variant: mac);
      }
    }

    testWidgets("Show brings the marked spot into view, from the page's end and from a long message", (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 420));
      for (final spot in <int>[0, _longDraft.length - 1]) {
        for (final lines in <int>[2, 30]) {
          rig.refuse(spot: spot, lines: lines);
          await rig.editLong();
          await rig.click('settings-config-save');
          // The other end of the text, and then back to the message, at whose top Show stands.
          await rig.scrollPage(-5000);
          await rig.scrollEditor(spot == 0 ? 5000 : -5000);
          await rig.scrollPage(
            lines == 2 ? 5000 : tester.getRect(rig.id('settings-config-show')).bottom - rig.room.bottom,
          );
          final reason = 'a spot at $spot, a message of $lines lines';
          expect(rig.caretShows(spot), isFalse, reason: 'the setup: $reason');

          await rig.click('settings-config-show');
          expect(rig.caretShows(spot), isTrue, reason: reason);
        }
      }
    }, variant: mac);

    testWidgets('typing brings the caret back into view', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 420));
      rig.refuse(spot: 0, lines: 30);
      await rig.editLong();
      await rig.command(LogicalKeyboardKey.keyS);
      await rig.scrollPage(5000);
      expect(rig.caretShows(0), isFalse, reason: 'the setup');

      tester.testTextInput.updateEditingValue(
        TextEditingValue(text: 'x$_longDraft', selection: const TextSelection.collapsed(offset: 1)),
      );
      await tester.pumpAndSettle();
      expect(rig.editorText, 'x$_longDraft');
      expect(rig.caretShows(1), isTrue);
    }, variant: mac);

    testWidgets('in the least window a refused text is read, found with Show, corrected and saved', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 420));
      rig.refuse(spot: _longDraft.length - 1);
      await rig.editLong();
      await rig.scrollEditor(-5000);
      await rig.click('settings-config-save');
      final Rect message = tester.getRect(find.textContaining('reason 1'));
      expect(message.top, greaterThanOrEqualTo(rig.room.top));
      expect(message.bottom, lessThanOrEqualTo(rig.room.bottom));

      await rig.click('settings-config-show');
      expect(rig.caretShows(_longDraft.length - 1), isTrue);

      await rig.scrollPage(-5000);
      await rig.scrollEditor(-5000);
      expect(rig.caretShows(_longDraft.length - 1), isFalse, reason: 'the setup');
      rig.env.configFileWriteFailure = null;
      final corrected = '${_longDraft}4';
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: corrected,
          selection: TextSelection.collapsed(offset: corrected.length),
        ),
      );
      await tester.pumpAndSettle();
      expect(rig.caretShows(corrected.length), isTrue);

      await rig.click('settings-config-save');
      expect(rig.env.configFileWrites.last, '$_userPath $corrected');
      expect(rig.id('settings-config-error'), findsNothing);
      await rig.afterSaved();
    }, variant: mac);

    for (final (String how, Future<void> Function(SettingsRig, double) scroll)
        in <(String, Future<void> Function(SettingsRig, double))>[
          (
            'the wheel',
            (rig, way) async {
              await rig.scrollEditor(way * 5000);
              await rig.scrollEditor(way * 5000);
            },
          ),
          (
            'the trackpad in a new gesture',
            (rig, way) async {
              await rig.scrollEditor(way * 5000);
              await rig.trackpad(way * 2000);
            },
          ),
          ('the trackpad in the gesture that reaches it', (rig, way) => rig.trackpad(way * 3000)),
          ('a flick that rolls past it', (rig, way) => rig.flick(way * 100)),
          (
            'a flick there',
            (rig, way) async {
              await rig.scrollEditor(way * 5000);
              await rig.flick(way * 100);
            },
          ),
        ]) {
      testWidgets("at the end of the editor's text $how moves the page on, and at its start back", (tester) async {
        final rig = SettingsRig(tester);
        await rig.openConfigIn(const Size(620, 420));
        rig.refuse(spot: 0);
        await rig.editLong();
        await rig.click('settings-config-save');
        await rig.scrollPage(-5000);
        await rig.scrollEditor(-5000);
        double page() => tester.getRect(rig.id('settings-page-back')).top;
        final double start = page();
        final double above = rig.aboveText;

        await scroll(rig, 1);
        final double end = page();
        expect(end, lessThan(start - 60), reason: 'on');
        expect(rig.belowText, above, reason: 'the editor is at the end of its text');

        await scroll(rig, -1);
        expect(page(), start, reason: 'back');
        expect(rig.aboveText, above, reason: 'the editor is at the start of its text');
      }, variant: mac);
    }

    testWidgets('over a short file, which the editor need not scroll, wheel, trackpad and flick move the page', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 420));
      rig.refuse(spot: 0);
      await rig.edit('b = 2\nc = 3');
      await rig.click('settings-config-save');
      await rig.scrollPage(-5000);
      double page() => tester.getRect(rig.id('settings-page-back')).top;
      final double start = page();
      final double above = rig.aboveText;

      for (final (String how, Future<void> Function(double) scroll) in <(String, Future<void> Function(double))>[
        ('wheel', (way) => rig.scrollEditor(way * 5000)),
        ('trackpad', (way) => rig.trackpad(way * 2000)),
        ('flick', (way) => rig.flick(way * 100)),
      ]) {
        await scroll(1);
        expect(page(), lessThan(start - 60), reason: '$how on');
        expect(rig.aboveText, above, reason: how);
        await scroll(-1);
        expect(page(), start, reason: '$how back');
      }
    }, variant: mac);

    testWidgets('a flick at the end of the text rolls the page as far as a flick beside the well', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 420));
      rig.refuse(spot: 0, lines: 30);
      await rig.editLong();
      await rig.click('settings-config-save');
      double page() => tester.getRect(rig.id('settings-page-back')).top;
      Future<double> flicked(ValueGetter<Offset> at) async {
        await rig.scrollPage(-5000);
        final double start = page();
        await tester.trackpadFlingFrom(at(), const Offset(0, -60), 1000);
        await tester.pumpAndSettle();
        return start - page();
      }

      final double beside = await flicked(() => Offset(8, rig.room.center.dy));
      expect(beside, inExclusiveRange(120, 500), reason: 'it rolls on, and not to the end of the page');
      await rig.scrollPage(-5000);
      await rig.scrollEditor(5000);
      final double over = await flicked(() => rig.area.intersect(rig.room).center);
      expect(over, moreOrLessEquals(beside, epsilon: beside / 10));
    }, variant: mac);

    for (final (String what, Size size) in <(String, Size)>[
      ('cannot move further', const Size(620, 420)),
      ('fits', const Size(620, 740)),
    ]) {
      testWidgets('where the page $what, the trackpad past the end of the text bounces the editor', (tester) async {
        final rig = SettingsRig(tester);
        await rig.openConfigIn(size);
        double page() => tester.getRect(rig.id('settings-page-back')).top;
        for (final way in <double>[1, -1]) {
          await rig.scrollEditor(way * 5000);
          await rig.scrollPage(way * 5000);
          final double there = page();
          final double rest = way > 0 ? rig.belowText : rig.aboveText;
          await rig.trackpad(
            way * 200,
            whileDown: () {
              expect(way > 0 ? rig.belowText : rig.aboveText, greaterThan(rest + 20), reason: 'it bounces');
              expect(page(), there, reason: 'the page stays');
            },
          );
          expect(way > 0 ? rig.belowText : rig.aboveText, rest, reason: 'and comes back');
          expect(page(), there);
        }
      }, variant: mac);
    }

    for (final (double way, String end) in <(double, String)>[(1, 'end'), (-1, 'start')]) {
      for (final (Size size, bool refused) in <(Size, bool)>[
        (const Size(620, 420), false),
        (const Size(620, 420), true),
        (const Size(620, 740), false),
        (const Size(620, 740), true),
        (const Size(821, 841), false),
      ]) {
        testWidgets('at ${size.width.toInt()} × ${size.height.toInt()} ${refused ? 'with' : 'without'} a refusal the '
            'text springs back smoothly from its $end', (tester) async {
          final rig = SettingsRig(tester);
          await rig.openConfigIn(size);
          if (refused) {
            rig.refuse(spot: 0);
            await rig.editLong();
            await rig.click('settings-config-save');
          }
          await rig.scrollEditor(way * 5000);
          await rig.scrollPage(way * 5000);
          final Rect shown = rig.area.intersect(rig.room);
          final near = Offset(shown.center.dx, way > 0 ? shown.bottom - 16 : shown.top + 16);
          final strong = Offset(0, way * 100);
          await rig.expectSmoothBounce('a strong flick near the $end', () => rig.fling(near, strong, 4000));
          await rig.expectSmoothBounce('a strong flick', () => rig.fling(shown.center, strong, 4000));
          await rig.expectSmoothBounce('a weak flick', () => rig.fling(near, Offset(0, way * 60), 1500));
          await rig.expectSmoothBounce('a pull', () => rig.pull(near, Offset(0, way * 200)));
        }, variant: mac);
      }

      testWidgets('sideways the text springs back smoothly from the $end of a long line', (tester) async {
        final rig = SettingsRig(tester);
        rig.env.configFileTexts[_userPath] = 'a = "${'long' * 100}"\n$_longText';
        await rig.openConfig();
        tester.view.physicalSize = const Size(620, 740);
        await tester.pumpAndSettle();
        final Offset at = way > 0
            ? rig.area.centerRight - const Offset(16, 0)
            : rig.area.centerLeft + const Offset(60, 0);
        await rig.pull(at, Offset(way * 9000, 0));
        await tester.pumpAndSettle();
        await rig.expectSmoothBounce('a flick', () => rig.fling(at, Offset(way * 100, 0), 4000));
        await rig.expectSmoothBounce('a pull', () => rig.pull(at, Offset(way * 200, 0)));
      }, variant: mac);
    }

    testWidgets('the text springs back smoothly while the editor loses the focus', (tester) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 740));
      await rig.editLong();
      await rig.scrollEditor(5000);
      await rig.expectSmoothBounce('a flick', () async {
        // Without a mouse pointer, which would rebuild the editor too.
        await tester.trackpadFlingFrom(rig.area.center, const Offset(0, -100), 4000);
        await tester.pump(const Duration(milliseconds: 50));
        expect(focusedIdentifier(), 'settings-config-editor');
        FocusManager.instance.primaryFocus!.unfocus();
      });
    }, variant: mac);

    testWidgets('Tab goes editor → Show → Revert → Save with the page at its start; ⌘[ works on Revert', (
      tester,
    ) async {
      final rig = SettingsRig(tester);
      await rig.openConfigIn(const Size(620, 420));
      rig.refuse(spot: 0, lines: 30);
      await rig.editLong();
      await rig.command(LogicalKeyboardKey.keyS);
      await rig.scrollPage(-5000);
      expect(rig.room.contains(tester.getCenter(rig.id('settings-config-show'))), isFalse, reason: 'the setup');

      expect(focusedIdentifier(), 'settings-config-editor');
      expect(await tabWalk(tester, 1), <String?>['settings-config-show']);
      await tester.pumpAndSettle();
      expect(rig.room.contains(tester.getCenter(rig.id('settings-config-show'))), isTrue, reason: 'Tab shows it');
      await rig.scrollPage(-5000);
      expect(await tabWalk(tester, 2), <String?>['settings-config-revert', 'settings-config-save']);
      expect(await tabWalk(tester, 3, back: true), <String?>[
        'settings-config-revert',
        'settings-config-show',
        'settings-config-editor',
      ]);

      await tabTo(tester, 'settings-config-revert');
      await rig.command(LogicalKeyboardKey.bracketLeft);
      expect(find.text('Discard your edits to config.toml?'), findsOneWidget);
    }, variant: mac);
  });
}
