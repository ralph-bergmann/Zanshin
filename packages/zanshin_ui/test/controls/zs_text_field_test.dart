// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:zanshin_ui/src/controls/zs_field_list_row.dart';
import 'package:zanshin_ui/src/controls/zs_kbd.dart';
import 'package:zanshin_ui/src/controls/zs_menu_panel.dart';
import 'package:zanshin_ui/src/controls/zs_search_field.dart';
import 'package:zanshin_ui/src/controls/zs_text_field.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_metrics.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

void main() {
  setUpIconRegistry();
  useMacFocus();
  const ZsColors c = ZsColors.night;
  const ZsMetrics m = ZsMetrics.standard;

  group('ZsTextField', () {
    testWidgets('rest: --field-bg with a 1 px --fl-border; hover --border-strong', (tester) async {
      await tester.pumpWidget(_field(const ZsTextField(placeholder: 'Summary')));
      final Finder field = find.byType(ZsTextField);
      expect(tester.getSize(field).height, 30);
      expect(
        field,
        paints
          ..something(rrectOf(color: c.fieldBg))
          ..something(ringOf(color: c.flBorder, inset: 1)),
      );
      expect(tester.widget<Text>(find.text('Summary')).style?.color, c.textFaint);
      await hover(tester, field);
      await tester.pumpAndSettle();
      expect(field, paints..something(ringOf(color: c.borderStrong, inset: 1)));
      expect(activeCursor(), SystemMouseCursors.text);
    });

    testWidgets('any focus, a click included: an --accent-line edge and a 3 px --accent-ring halo', (tester) async {
      await tester.pumpWidget(_field(const ZsTextField()));
      final Finder field = find.byType(ZsTextField);
      await tester.tap(field);
      await tester.pumpAndSettle();
      final RRect well = _well(tester, field);
      expect(field, paints..drrect(outer: well.inflate(m.fieldHalo), inner: well, color: c.accentRing));
      expect(field, paints..something(ringOf(color: c.accentLine, inset: 1)));
    });

    testWidgets('a forced states controller adds hover and focus (the catalogue matrix)', (tester) async {
      final states = WidgetStatesController(<WidgetState>{WidgetState.hovered});
      addTearDown(states.dispose);
      await tester.pumpWidget(_field(ZsTextField(statesController: states)));
      final Finder field = find.byType(ZsTextField);
      await tester.pumpAndSettle();
      expect(field, paints..something(ringOf(color: c.borderStrong, inset: 1)));
      states.value = <WidgetState>{WidgetState.focused};
      await tester.pumpAndSettle();
      expect(field, paints..something(ringOf(color: c.accentLine, inset: 1)));
    });

    testWidgets('a new text controller and focus node take over from the old ones', (tester) async {
      final first = ZsTextEditingController();
      final second = ZsTextEditingController();
      final firstFocus = FocusNode();
      final secondFocus = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      addTearDown(firstFocus.dispose);
      addTearDown(secondFocus.dispose);
      await tester.pumpWidget(_field(ZsTextField(controller: first, focusNode: firstFocus, placeholder: 'Summary')));
      await tester.pumpWidget(_field(ZsTextField(controller: second, focusNode: secondFocus, placeholder: 'Summary')));
      await tester.pumpAndSettle();
      first.text = 'old';
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'the old controller no longer drives the field');
      firstFocus.requestFocus();
      await tester.pumpAndSettle();
      final Finder field = find.byType(ZsTextField);
      expect(field, paints..something(ringOf(color: c.flBorder, inset: 1)), reason: 'nor does the old focus node');
      second.text = 'new';
      await tester.pump();
      expect(find.text('Summary'), findsNothing);
      secondFocus.requestFocus();
      await tester.pumpAndSettle();
      expect(field, paints..something(ringOf(color: c.accentLine, inset: 1)));
    });

    testWidgets('error: an --error edge, an --error-ring halo when focused, and the message line', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _field(const ZsTextField(error: 'Unknown function', identifier: 'revset', label: 'Revset')),
      );
      final Finder field = find.byType(ZsTextField);
      expect(field, paints..something(ringOf(color: c.error, inset: 1)));
      expect(tester.widget<Text>(find.text('Unknown function')).style?.color, c.rem);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(field, paints..something(ringOf(color: c.errorRing)));
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('revset')),
        isSemantics(label: 'Revset', hint: 'Unknown function', isTextField: true),
      );
      handle.dispose();
    });

    testWidgets('Story 10.46: input formatters rewrite entered text', (tester) async {
      final controller = ZsTextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _field(
          ZsTextField(
            controller: controller,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.deny(' ', replacementString: '_')],
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'a b c');
      expect(controller.text, 'a_b_c');
    });

    testWidgets('Story 10.30: a message appearing and going keeps focus, caret and typing', (tester) async {
      final controller = ZsTextEditingController();
      addTearDown(controller.dispose);
      Widget field(String? error) => _field(ZsTextField(controller: controller, error: error));
      final Widget noMessage = field(null);
      await tester.pumpWidget(noMessage);
      final Finder textField = find.byType(TextField);
      await tester.tap(textField);
      await tester.pump();
      await tester.enterText(textField, 'a :');
      final Finder editableText = find.byType(EditableText);
      final EditableTextState editable = tester.state<EditableTextState>(editableText);
      final Matcher sameState = same(editable);

      await tester.pumpWidget(field('Syntax error at 3: expected <EOI>'));
      final EditableTextState withMessage = tester.state<EditableTextState>(editableText);
      expect(withMessage, sameState, reason: 'state kept');
      final EditableText widgetWithMessage = editable.widget;
      expect(widgetWithMessage.focusNode.hasFocus, isTrue);
      await tester.pumpWidget(noMessage);
      final EditableTextState withoutMessage = tester.state<EditableTextState>(editableText);
      expect(withoutMessage, sameState);
      final EditableText widgetWithoutMessage = editable.widget;
      expect(widgetWithoutMessage.focusNode.hasFocus, isTrue);
      expect(controller.selection, const TextSelection.collapsed(offset: 3), reason: 'caret kept');
      tester.testTextInput.enterText('a :: b');
      await tester.pump();
      expect(controller.text, 'a :: b', reason: 'typing still lands in the field');
    });

    testWidgets("Story 10.30: an errorRange draws its glyphs in --rem, a selection's in --selection-text", (
      tester,
    ) async {
      final controller = ZsTextEditingController(text: 'a ::: b');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _field(
          ZsTextField(controller: controller, error: 'x', errorRange: const TextRange(start: 4, end: 5)),
        ),
      );
      TextSpan span() => controller.buildTextSpan(context: tester.element(find.byType(TextField)), withComposing: true);
      final TextSpan collapsed = span();
      final List<InlineSpan> parts = collapsed.children!;
      expect(<String?>[for (final p in parts) (p as TextSpan).text], <String>['a ::', ':', ' b']);
      expect((parts[1] as TextSpan).style?.color, c.rem);
      expect((parts.first as TextSpan).style, isNull);
      final TextSpan unfocused = controller.buildTextSpan(
        context: tester.element(find.byType(TextField)),
        withComposing: false,
      );
      expect((unfocused.children![1] as TextSpan).style?.color, c.rem, reason: 'an unfocused field marks too');

      controller.selection = const TextSelection(baseOffset: 3, extentOffset: 5);
      final TextSpan withSelection = span();
      final List<InlineSpan> selected = withSelection.children!;
      expect(<String?>[for (final p in selected) (p as TextSpan).text], <String>['a :', ':', ':', ' b']);
      expect((selected[1] as TextSpan).style?.color, c.selectionText);
      expect((selected[2] as TextSpan).style?.color, c.selectionText, reason: 'the selection wins');
    });

    testWidgets('without a row label the placeholder names the field', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_field(const ZsTextField(placeholder: 'Summary', identifier: 'summary')));
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('summary')),
        isSemantics(label: 'Summary', isTextField: true),
      );
      handle.dispose();
    });

    testWidgets('read-only: no fill, a dashed edge, --text-muted, still the I-beam', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final controller = ZsTextEditingController(text: '~/.config/jj/config.toml');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _field(
          ZsTextField(
            controller: controller,
            readOnly: true,
            identifier: 'path',
          ),
        ),
      );
      final Finder field = find.byType(ZsTextField);
      expect(
        field,
        paints
          ..something(rrectOf(color: const Color(0x00000000)))
          ..path(color: c.flBorder),
      );
      expect(tester.widget<TextField>(find.byType(TextField)).style?.color, c.textMuted);
      await hover(tester, field);
      expect(activeCursor(), SystemMouseCursors.text);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('path')),
        isSemantics(isTextField: true, isReadOnly: true),
      );
      handle.dispose();
    });

    testWidgets('an inactive window: a focused field looks at rest, no halo and no caret', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      const inactive = ZsAppearance(inactive: true);
      await tester.pumpWidget(_field(ZsTextField(focusNode: focus), appearance: inactive));
      focus.requestFocus();
      await tester.pumpAndSettle();
      final Finder field = find.byType(ZsTextField);
      expect(field, paints..something(ringOf(color: c.flBorder, inset: 1)));
      expect(field, isNot(paints..something(ringOf(color: ZsColors.resolve(inactive).accentRing))));
      expect(tester.widget<TextField>(find.byType(TextField)).cursorColor, const Color(0x00000000));
    });

    testWidgets('the selected glyphs are drawn in --selection-text while the field has focus', (tester) async {
      final controller = ZsTextEditingController(text: 'abc');
      addTearDown(controller.dispose);
      await tester.pumpWidget(_field(ZsTextField(controller: controller)));
      controller.selection = const TextSelection(baseOffset: 1, extentOffset: 2);
      final BuildContext context = tester.element(find.byType(TextField));
      final TextSpan span = controller.buildTextSpan(context: context, withComposing: true);
      expect(span.children, hasLength(3));
      expect((span.children![1] as TextSpan).text, 'b');
      expect((span.children![1] as TextSpan).style?.color, c.selectionText);
      expect(controller.buildTextSpan(context: context, withComposing: false).children, isNull);
    });

    testWidgets('disabled with a reason: .4, no focus, the reason as hint', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_field(const ZsTextField(disabledReason: 'Working copy is stale', identifier: 'f')));
      await tester.tap(find.byType(ZsTextField), warnIfMissed: false);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('ZsTextField'));
      expect(find.byType(Opacity), findsWidgets);
      expect(tester.getSemantics(find.bySemanticsIdentifier('f')), isSemantics(hint: 'Working copy is stale'));
      handle.dispose();
    });

    testWidgets(
      'the context menu: Undo · Redo — Cut · Copy · Paste — Select all, shortcuts in the column',
      (tester) async {
        final controller = ZsTextEditingController(text: 'feat');
        addTearDown(controller.dispose);
        await tester.pumpWidget(_field(ZsTextField(controller: controller)));
        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(find.byType(TextField)),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.up();
        await tester.pumpAndSettle();
        for (final label in <String>['Undo', 'Redo', 'Cut', 'Copy', 'Paste', 'Select all']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('⌘A'), findsOneWidget);
        await tester.tap(find.text('Select all'));
        // The activation blink: off, then on, then the command.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(controller.selection, const TextSelection(baseOffset: 0, extentOffset: 4));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'the context menu enables each row by the field: no history, nothing selected, then everything selected',
      (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final controller = ZsTextEditingController(text: 'feat');
        addTearDown(controller.dispose);
        await tester.pumpWidget(_field(ZsTextField(controller: controller)));
        Future<void> openMenu() async {
          final TestGesture mouse = await tester.startGesture(
            tester.getCenter(find.byType(TextField)),
            kind: PointerDeviceKind.mouse,
            buttons: kSecondaryMouseButton,
          );
          await mouse.up();
          await tester.pumpAndSettle();
        }

        Matcher enabled({required bool on}) => isSemantics(hasEnabledState: true, isEnabled: on);
        await openMenu();
        expect(controller.selection.isCollapsed, isTrue);
        for (final label in <String>['Undo', 'Redo', 'Cut', 'Copy']) {
          expect(tester.getSemantics(find.bySemanticsLabel(label)), enabled(on: false), reason: label);
        }
        final Matcher isOn = enabled(on: true);
        final Finder selectAll = find.bySemanticsLabel('Select all');
        final SemanticsNode selectAllCollapsed = tester.getSemantics(selectAll);
        expect(selectAllCollapsed, isOn);
        await tester.tap(find.text('Select all'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        await openMenu();
        expect(controller.selection, const TextSelection(baseOffset: 0, extentOffset: 4));
        for (final label in <String>['Cut', 'Copy']) {
          expect(tester.getSemantics(find.bySemanticsLabel(label)), isOn, reason: label);
        }
        final SemanticsNode selectAllSelected = tester.getSemantics(selectAll);
        expect(selectAllSelected, enabled(on: false));
        handle.dispose();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('with a field list attached ↓ ↑ Home End ↩ drive the list and the first Esc detaches it', (
      tester,
    ) async {
      final list = ZsFieldListController();
      addTearDown(list.dispose);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final activated = <int>[];
      list.attach(count: 3, enabled: (i) => i != 1, onActivate: activated.add);
      await tester.pumpWidget(_field(ZsTextField(focusNode: focus, fieldList: list)));
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(list.active, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(list.active, 2, reason: 'the disabled row is skipped');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(list.active, 0, reason: 'wrapping');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      expect(list.active, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(activated, <int>[2]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(list.attached, isFalse);
      expect(focus.hasFocus, isTrue, reason: 'focus stays in the field');
    });
  });

  group('the text menu by key', () {
    final fields = <String, _BuildField>{
      'single-line': (controller, focus) => ZsTextField(controller: controller, focusNode: focus),
      'multi-line': (controller, focus) => ZsTextField(controller: controller, focusNode: focus, multiline: true),
      'search': (controller, focus) => ZsSearchField(controller: controller, focusNode: focus),
    };

    for (final MapEntry<String, _BuildField>(key: String name, value: _BuildField build) in fields.entries) {
      testWidgets('⌃↩ in a $name field, also held: the menu opens once and the text stays', (tester) async {
        final _KeyRig rig = await _keyRig(tester, build);
        final List<bool> handled = await _controlReturn(tester, repeats: 2);
        expect(handled, <bool>[true, true, true], reason: 'AppKit inserts a line separator for a key left to it');
        expect(rig.controller.text, 'b');
        expect(_menu, findsOneWidget);
        expect(rig.focus.hasPrimaryFocus, isTrue, reason: 'the focus stays in the field');
      }, variant: _macOS);

      testWidgets('the menu of a $name field opened by key: ↓ and ↩ run a row, the focus stays', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final _KeyRig rig = await _keyRig(tester, build, text: 'b c');
        rig.controller.selection = const TextSelection.collapsed(offset: 0);
        await tester.pump();
        await _controlReturn(tester);
        Matcher highlighted({required bool on}) => isSemantics(isSelected: on);
        // Nothing is selected and there is no history: the first row to highlight is Paste, then Select all.
        await _press(tester, LogicalKeyboardKey.arrowDown);
        expect(tester.getSemantics(find.bySemanticsLabel('Paste')), highlighted(on: true));
        await _press(tester, LogicalKeyboardKey.arrowDown);
        expect(tester.getSemantics(find.bySemanticsLabel('Paste')), highlighted(on: false));
        expect(tester.getSemantics(find.bySemanticsLabel('Select all')), highlighted(on: true));
        expect(rig.controller.selection, const TextSelection.collapsed(offset: 0), reason: 'the caret does not move');
        await _press(tester, LogicalKeyboardKey.enter);
        // The activation blink, then the command.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(rig.controller.selection, const TextSelection(baseOffset: 0, extentOffset: 3));
        expect(rig.controller.text, 'b c');
        expect(_menu, findsNothing);
        expect(rig.focus.hasPrimaryFocus, isTrue);
        handle.dispose();
      }, variant: _macOS);
    }

    testWidgets('↩ in the menu does not submit the field', (tester) async {
      final submitted = <String>[];
      await _keyRig(
        tester,
        (controller, focus) => ZsTextField(controller: controller, focusNode: focus, onSubmitted: submitted.add),
      );
      await _controlReturn(tester);
      await _press(tester, LogicalKeyboardKey.end);
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(_menu, findsNothing);
      expect(submitted, isEmpty);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(submitted, <String>['b'], reason: 'with the menu closed ↩ is the field’s again');
    }, variant: _macOS);

    testWidgets('a field without a menu: ⌃↩ does nothing', (tester) async {
      final _KeyRig rig = await _keyRig(
        tester,
        (controller, focus) => ZsTextField(controller: controller, focusNode: focus, contextMenu: false),
      );
      expect(await _controlReturn(tester, repeats: 1), <bool>[true, true]);
      expect(rig.controller.text, 'b');
      expect(_menu, findsNothing);
    }, variant: _macOS);

    testWidgets("the menu opens at the caret's bottom, not at an earlier right-click; the keypad's ⌃⌅ opens it too", (
      tester,
    ) async {
      await _keyRig(tester, fields['single-line']!);
      await _rightClick(tester, at: tester.getBottomRight(find.byType(TextField)) - const Offset(4, 4));
      final Offset clicked = tester.getTopLeft(_menu);
      await _controlReturn(tester, enter: LogicalKeyboardKey.numpadEnter);
      expect(_menu, findsOneWidget, reason: 'the menu by key replaces the one by right-click');
      final Offset atCaret = tester.getTopLeft(_menu);
      expect(atCaret, within<Offset>(distance: .01, from: _caretBottom(tester)));
      expect(atCaret.dx, lessThan(clicked.dx - 50));
      expect(await _press(tester, LogicalKeyboardKey.arrowDown), isTrue, reason: 'and takes the keys');
    }, variant: _macOS);

    testWidgets("during an input method's composition ⌃↩ opens no menu: its keys are the composition's", (
      tester,
    ) async {
      final _KeyRig rig = await _keyRig(tester, fields['single-line']!);
      const composing = TextEditingValue(
        text: 'bに',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 1, end: 2),
      );
      tester.testTextInput.updateEditingValue(composing);
      await tester.pumpAndSettle();
      expect(await _controlReturn(tester), <bool>[true]);
      expect(_menu, findsNothing);
      expect(rig.controller.value, composing);
    }, variant: _macOS);

    testWidgets('the menu by key stays 8 inside the window', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(800, 300);
      addTearDown(tester.view.reset);
      await _keyRig(tester, fields['single-line']!);
      await _controlReturn(tester);
      expect(tester.getBottomLeft(_menu).dy, 292);
    }, variant: _macOS);

    testWidgets('a caret scrolled out of the field: ⌃↩ brings it back and shows the menu there', (tester) async {
      final _KeyRig rig = await _keyRig(tester, fields['single-line']!, text: 'word ' * 40);
      rig.controller.selection = const TextSelection.collapsed(offset: 0);
      await tester.pumpAndSettle();
      final Finder scrollable = find.descendant(of: find.byType(EditableText), matching: find.byType(Scrollable));
      tester.state<ScrollableState>(scrollable).position.jumpTo(400);
      await tester.pumpAndSettle();
      await _controlReturn(tester);
      final FadeTransition fade = tester.widget<FadeTransition>(
        find.ancestor(of: _menu, matching: find.byType(FadeTransition)).last,
      );
      expect(fade.opacity.value, 1, reason: 'Flutter fades out the menu of a caret out of view');
      final Offset menuAt = tester.getTopLeft(_menu);
      expect(menuAt, within<Offset>(distance: .01, from: _caretBottom(tester)));
      expect(menuAt.dx, closeTo(tester.getTopLeft(find.byType(TextField)).dx, 2));
    }, variant: _macOS);

    testWidgets('the context-menu key and ⇧F10 open the same menu', (tester) async {
      final _KeyRig rig = await _keyRig(tester, fields['single-line']!);
      expect(await _press(tester, LogicalKeyboardKey.contextMenu), isTrue);
      expect(_menu, findsOneWidget);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_menu, findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      expect(await _press(tester, LogicalKeyboardKey.f10), isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(_menu, findsOneWidget);
      expect(tester.getTopLeft(_menu), within<Offset>(distance: .01, from: _caretBottom(tester)));
      expect(rig.controller.text, 'b');
    }, variant: _macOS);

    testWidgets('with a field list attached the arrows move in the menu, not in the list', (tester) async {
      final list = ZsFieldListController();
      addTearDown(list.dispose);
      final activated = <int>[];
      list.attach(count: 3, onActivate: activated.add, active: 1);
      await _keyRig(
        tester,
        (controller, focus) => ZsTextField(controller: controller, focusNode: focus, fieldList: list),
      );
      await _controlReturn(tester);
      expect(activated, isEmpty, reason: '⌃↩ does not run the list’s row');
      expect(_menu, findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(list.active, 1);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_menu, findsNothing);
      expect(list.attached, isTrue, reason: 'Esc closes the menu only');
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(list.active, 2, reason: 'the keys are the list’s again');
    }, variant: _macOS);

    testWidgets('other keys leave the text alone: a letter is typeahead, ⌫ nothing, ⌘ keys go on', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final _KeyRig rig = await _keyRig(tester, fields['single-line']!);
      await _controlReturn(tester);
      expect(await _press(tester, LogicalKeyboardKey.keyP, inserts: 'p'), isTrue);
      expect(tester.getSemantics(find.bySemanticsLabel('Paste')), isSemantics(isSelected: true));
      expect(await _press(tester, LogicalKeyboardKey.keyX, inserts: 'x'), isTrue);
      expect(await _press(tester, LogicalKeyboardKey.backspace), isTrue);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      expect(await _press(tester, LogicalKeyboardKey.keyL, inserts: '@'), isTrue, reason: '⌥ types characters too');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      expect(rig.controller.text, 'b');
      expect(_menu, findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      for (final key in <LogicalKeyboardKey>[LogicalKeyboardKey.keyW, LogicalKeyboardKey.enter]) {
        expect(await tester.sendKeyDownEvent(key), isFalse, reason: 'the app’s shortcut');
        await tester.sendKeyUpEvent(key);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      handle.dispose();
    }, variant: _macOS);

    testWidgets('Esc closes the menu of a search field and keeps its query', (tester) async {
      final _KeyRig rig = await _keyRig(tester, fields['search']!);
      await _controlReturn(tester);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_menu, findsNothing);
      expect(rig.controller.text, 'b');
      expect(rig.focus.hasPrimaryFocus, isTrue);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(rig.controller.text, isEmpty, reason: 'with the menu closed Esc is the field’s again');
    }, variant: _macOS);

    testWidgets('by right-click the keys go to the field, also after a menu by key', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final _KeyRig rig = await _keyRig(tester, fields['search']!);
      await _controlReturn(tester);
      // Over the open menu by key: one panel may follow the other without a frame between them.
      await _rightClick(tester, at: tester.getTopLeft(find.byType(TextField)) + const Offset(2, 4));
      expect(_menu, findsOneWidget);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown), isFalse, reason: 'left to the field');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      for (final label in <String>['Paste', 'Select all']) {
        expect(tester.getSemantics(find.bySemanticsLabel(label)), isSemantics(isSelected: false), reason: label);
      }
      await _press(tester, LogicalKeyboardKey.escape);
      expect(rig.controller.text, isEmpty, reason: 'Esc clears the query');
      handle.dispose();
    }, variant: _macOS);

    testWidgets('the clear button keeps ⌃↩ to itself: it has no menu and opens none', (tester) async {
      final _KeyRig rig = await _keyRig(tester, fields['search']!);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(rig.focus.hasFocus, isFalse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      expect(
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter),
        isFalse,
        reason: 'the runner gets it and sends the context-menu key',
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(await _press(tester, LogicalKeyboardKey.contextMenu), isFalse, reason: 'that key has no use here either');
      expect(_menu, findsNothing);
      expect(rig.controller.text, 'b');
    }, variant: _macOS);
  });

  group('ZsSearchField', () {
    testWidgets('a quiet --fl-hover fill at rest, --fl-on on hover, the placeholder a rung up on hover', (
      tester,
    ) async {
      await tester.pumpWidget(_field(const ZsSearchField(placeholder: 'Search projects')));
      final Finder field = find.byType(ZsSearchField);
      expect(tester.getSize(field).height, 30);
      expect(field, paints..something(rrectOf(color: c.flHover)));
      final Finder placeholder = find.text('Search projects');
      final Text placeholderAtRest = tester.widget<Text>(placeholder);
      expect(placeholderAtRest.style?.color, c.textFaint);
      await hover(tester, field);
      await tester.pumpAndSettle();
      expect(field, paints..something(rrectOf(color: c.flOn)));
      final Text placeholderHovered = tester.widget<Text>(placeholder);
      expect(placeholderHovered.style?.color, c.textDim);
    });

    testWidgets('a forced states controller adds hover and focus', (tester) async {
      final states = WidgetStatesController(<WidgetState>{WidgetState.hovered});
      addTearDown(states.dispose);
      await tester.pumpWidget(_field(ZsSearchField(statesController: states)));
      final Finder field = find.byType(ZsSearchField);
      await tester.pumpAndSettle();
      expect(field, paints..something(rrectOf(color: c.flOn)));
      states.value = <WidgetState>{WidgetState.focused};
      await tester.pumpAndSettle();
      expect(field, paints..something(ringOf(color: c.accentLine)));
    });

    testWidgets('a forced focus hides the key cap, as real focus does', (tester) async {
      final states = WidgetStatesController(<WidgetState>{WidgetState.focused});
      addTearDown(states.dispose);
      await tester.pumpWidget(_field(ZsSearchField(statesController: states, shortcutLabel: '/')));
      expect(find.byType(ZsKbd), findsNothing);
    });

    testWidgets('a new text controller and focus node take over from the old ones', (tester) async {
      final first = ZsTextEditingController();
      final second = ZsTextEditingController();
      final firstFocus = FocusNode();
      final secondFocus = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      addTearDown(firstFocus.dispose);
      addTearDown(secondFocus.dispose);
      await tester.pumpWidget(
        _field(ZsSearchField(controller: first, focusNode: firstFocus, shortcutLabel: '/')),
      );
      await tester.pumpWidget(
        _field(ZsSearchField(controller: second, focusNode: secondFocus, shortcutLabel: '/')),
      );
      await tester.pumpAndSettle();
      first.text = 'old';
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'the old controller no longer drives the field');
      final Finder keyCap = find.byType(ZsKbd);
      firstFocus.requestFocus();
      await tester.pumpAndSettle();
      expect(keyCap, findsOneWidget, reason: 'nor does the old focus node');
      secondFocus.requestFocus();
      await tester.pumpAndSettle();
      expect(keyCap, findsNothing);
      second.text = 'zan';
      await tester.pump();
      expect(find.bySemanticsLabel('Clear'), findsOneWidget);
    });

    testWidgets('the key cap shows while empty and unfocused; the ✕ replaces it with a query', (tester) async {
      final controller = ZsTextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(_field(ZsSearchField(controller: controller, shortcutLabel: '/')));
      final Finder keyCap = find.byType(ZsKbd);
      expect(keyCap, findsOneWidget);
      final Finder textField = find.byType(TextField);
      await tester.tap(textField);
      await tester.pump();
      expect(keyCap, findsNothing);
      await tester.enterText(textField, 'zan');
      await tester.pump();
      expect(find.bySemanticsLabel('Clear'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Clear'));
      await tester.pump();
      expect(controller.text, isEmpty);
    });

    testWidgets('Esc clears; Esc on an empty field leaves it', (tester) async {
      final controller = ZsTextEditingController(text: 'zan');
      addTearDown(controller.dispose);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_field(ZsSearchField(controller: controller, focusNode: focus)));
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(controller.text, isEmpty);
      expect(focus.hasFocus, isTrue);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(focus.hasFocus, isFalse);
    });

    testWidgets('increased contrast edges it with --border-strong; inactive: no edge, no halo, no caret', (
      tester,
    ) async {
      const contrast = ZsAppearance(increasedContrast: true);
      await tester.pumpWidget(_field(const ZsSearchField(), appearance: contrast));
      final Finder field = find.byType(ZsSearchField);
      expect(
        field,
        paints..something(ringOf(color: ZsColors.resolve(contrast).borderStrong, inset: 1)),
      );
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_field(ZsSearchField(focusNode: focus), appearance: const ZsAppearance(inactive: true)));
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(field, isNot(paints..something(ringOf(color: c.accentLine))));
      expect(tester.widget<TextField>(find.byType(TextField)).cursorColor, const Color(0x00000000));
    });
  });
}

Widget _field(
  Widget field, {
  ZsAppearance appearance = const ZsAppearance(),
}) => zsHost(SizedBox(width: 240, child: field), appearance: appearance, overlay: true, icons: true);

typedef _BuildField = Widget Function(ZsTextEditingController controller, FocusNode focus);

typedef _KeyRig = ({ZsTextEditingController controller, FocusNode focus});

final TestVariant<TargetPlatform?> _macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

final Finder _menu = find.byType(ZsMenuPanel);

/// Shows the field of [build] with [text], the focus in it and the caret at the text's end, under the text shortcuts a
/// `WidgetsApp` has: on the Mac they leave the editing keys to AppKit. The clipboard holds text, so Paste is enabled.
Future<_KeyRig> _keyRig(WidgetTester tester, _BuildField build, {String text = 'b'}) async {
  final TestDefaultBinaryMessenger messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.hasStrings' ? <String, bool>{'value': true} : null,
    );
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  final controller = ZsTextEditingController(text: text);
  final focus = FocusNode();
  addTearDown(controller.dispose);
  addTearDown(focus.dispose);
  await tester.pumpWidget(_field(DefaultTextEditingShortcuts(child: build(controller, focus))));
  await tester.showKeyboard(find.byType(EditableText));
  await tester.pumpAndSettle();
  return (controller: controller, focus: focus);
}

/// What AppKit's text input sends the field for a key that Flutter leaves to it.
final _selectors = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.arrowDown: 'moveDown:',
  LogicalKeyboardKey.backspace: 'deleteBackward:',
};

/// Presses and releases [key] as the engine does on the Mac: a key that Flutter reports unhandled goes on to AppKit's
/// text input, which inserts [inserts], submits on ↩ or sends the key's selector. Returns whether Flutter handled it.
Future<bool> _press(WidgetTester tester, LogicalKeyboardKey key, {String? inserts}) async {
  final bool handled = await tester.sendKeyDownEvent(key);
  if (!handled) {
    if (inserts != null) {
      _insert(tester, inserts);
    } else if (key == LogicalKeyboardKey.enter) {
      await tester.testTextInput.receiveAction(TextInputAction.done);
    } else if (_selectors[key] case final String selector) {
      tester.state<EditableTextState>(find.byType(EditableText)).performSelector(selector);
    }
  }
  await tester.sendKeyUpEvent(key);
  await tester.pumpAndSettle();
  return handled;
}

/// Presses ⌃ with [enter], which then repeats [repeats] times, and releases both; AppKit's text input turns each press
/// that Flutter reports unhandled into a line separator. Returns what Flutter reported for each.
Future<List<bool>> _controlReturn(
  WidgetTester tester, {
  int repeats = 0,
  LogicalKeyboardKey enter = LogicalKeyboardKey.enter,
}) async {
  final handled = <bool>[];
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  for (var i = 0; i <= repeats; i++) {
    handled.add(await (i == 0 ? tester.sendKeyDownEvent(enter) : tester.sendKeyRepeatEvent(enter)));
    if (!handled.last) {
      _insert(tester, ' ');
    }
    await tester.pump();
  }
  await tester.sendKeyUpEvent(enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  return handled;
}

/// Puts [text] at the caret, as the platform's text input does.
void _insert(WidgetTester tester, String text) {
  final TextEditingValue value = tester.state<EditableTextState>(find.byType(EditableText)).textEditingValue;
  final TextEditingValue next = value.replaced(value.selection, text);
  tester.testTextInput.updateEditingValue(next);
}

Future<void> _rightClick(WidgetTester tester, {required Offset at}) async {
  final TestGesture mouse = await tester.startGesture(
    at,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await mouse.up();
  await tester.pumpAndSettle();
}

/// The caret's bottom left in the window.
Offset _caretBottom(WidgetTester tester) {
  final RenderEditable editable = tester.state<EditableTextState>(find.byType(EditableText)).renderEditable;
  return editable.localToGlobal(editable.getLocalRectForCaret(editable.selection!.extent).bottomLeft);
}

/// The well: the first rounded rect the field paints.
RRect _well(WidgetTester tester, Finder field) {
  late RRect well;
  var found = false;
  expect(
    field,
    paints..something((method, arguments) {
      if (!found && method == #drawRRect) {
        found = true;
        well = arguments.first as RRect;
        return true;
      }
      return false;
    }),
  );
  return well;
}
