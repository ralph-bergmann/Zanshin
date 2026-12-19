// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_button.dart';
import 'package:zanshin_ui/src/controls/zs_checkbox.dart';
import 'package:zanshin_ui/src/controls/zs_chip.dart';
import 'package:zanshin_ui/src/controls/zs_control_core.dart';
import 'package:zanshin_ui/src/controls/zs_default_button_scope.dart';
import 'package:zanshin_ui/src/controls/zs_disclosure.dart';
import 'package:zanshin_ui/src/controls/zs_focus_ring.dart';
import 'package:zanshin_ui/src/controls/zs_icon_button.dart';
import 'package:zanshin_ui/src/controls/zs_link.dart';
import 'package:zanshin_ui/src/controls/zs_option_link.dart';
import 'package:zanshin_ui/src/controls/zs_radio_group.dart';
import 'package:zanshin_ui/src/controls/zs_search_field.dart';
import 'package:zanshin_ui/src/controls/zs_segmented.dart';
import 'package:zanshin_ui/src/controls/zs_select.dart';
import 'package:zanshin_ui/src/controls/zs_slider.dart';
import 'package:zanshin_ui/src/controls/zs_switch.dart';
import 'package:zanshin_ui/src/controls/zs_text_field.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_metrics.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

/// A 60 × 30 control on the core that records its last status.
class _Probe extends StatelessWidget {
  const _Probe({
    required this.onStatus,
    this.onActivate,
    this.disabledReason,
    this.busy = false,
    this.enabled = true,
    this.statesController,
    this.focusNode,
    this.child,
    this.shortcuts,
    this.actions,
  });

  final ValueChanged<ZsControlStatus> onStatus;
  final VoidCallback? onActivate;
  final String? disabledReason;
  final bool busy;
  final bool enabled;
  final WidgetStatesController? statesController;
  final FocusNode? focusNode;

  /// What the control paints, in place of the plain 60 × 30 box.
  final Widget? child;

  /// The control's own keys and what they do.
  final Map<ShortcutActivator, Intent>? shortcuts;
  final Map<Type, Action<Intent>>? actions;

  @override
  Widget build(BuildContext context) => ZsControlCore(
    identifier: 'probe',
    shortcuts: shortcuts,
    actions: actions,
    onActivate: onActivate,
    enabled: enabled,
    disabledReason: disabledReason,
    busy: busy,
    statesController: statesController,
    focusNode: focusNode,
    semantics: const SemanticsProperties(button: true, label: 'Probe'),
    ring: ZsRingPlacement.outside,
    ringRadius: 9,
    builder: (context, status) {
      onStatus(status);
      return child ?? const SizedBox(width: 60, height: 30);
    },
  );
}

/// A 60 × 30 child that counts how often its `State` is created.
// WHY: the test needs a State whose creation it can count.
// ignore: extra_lints/avoid_stateful_widget
class _Counted extends StatefulWidget {
  const _Counted({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 60, height: 30);
}

void main() {
  useMacFocus();

  late ZsControlStatus status;
  void record(ZsControlStatus value) => status = value;

  testWidgets('a click acts, takes no focus and shows no ring', (tester) async {
    var activated = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () => activated++, focusNode: node)));
    await tester.tap(find.byType(_Probe));
    await tester.pump();
    expect(activated, 1);
    expect(node.hasFocus, isFalse);
    expect(status.focusVisible, isFalse);
  });

  testWidgets('pressed is set on pointer down and cleared on up', (tester) async {
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () {})));
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.byType(_Probe)));
    await tester.pump();
    expect(status.pressed, isTrue);
    await gesture.up();
    await tester.pump();
    expect(status.pressed, isFalse);
  });

  testWidgets('Tab focuses it with a visible ring that fades in on --dur-focus while it settles', (tester) async {
    final before = FocusNode();
    addTearDown(before.dispose);
    await tester.pumpWidget(
      zsHost(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _other(before),
            _Probe(onStatus: record, onActivate: () {}),
          ],
        ),
      ),
    );
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(status.focusVisible, isTrue);
    const ZsMetrics metrics = ZsMetrics.standard;
    final box = RRect.fromRectAndRadius(Offset.zero & const Size(60, 30), const Radius.circular(9));
    // Halfway through the fade the ring is part-way transparent and still settling outward.
    await tester.pump(ZsMotion.full.durFocus ~/ 2);
    final double t = ZsMotion.full.easeState.transform(.5);
    final double at = metrics.focusOffset + metrics.focusSettle * (1 - t);
    final Finder ring = find.byType(ZsFocusRing);
    expect(
      ring,
      paints..drrect(outer: box.inflate(at + metrics.focusW), inner: box.inflate(at)),
    );
    await tester.pump(ZsMotion.full.durFocus);
    expect(
      ring,
      paints..drrect(
        outer: box.inflate(metrics.focusOffset + metrics.focusW),
        inner: box.inflate(metrics.focusOffset),
      ),
    );
  });

  testWidgets('↩ and Space activate and show the press while held', (tester) async {
    var activated = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () => activated++, focusNode: node)));
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(activated, 1);
    expect(status.pressed, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(status.pressed, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(activated, 2);
  });

  testWidgets("in a default-button scope ↩ on a focused button runs the scope's default; Space presses the button", (
    tester,
  ) async {
    final calls = <String>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      zsHost(
        ZsDefaultButtonScope(
          onDefault: () => calls.add('default'),
          child: ZsButton(label: 'Cancel', focusNode: node, onPressed: () => calls.add('button')),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(calls, <String>['default']);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    expect(calls, <String>['default', 'default']);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls, <String>['default', 'default', 'button']);
  });

  testWidgets('a held ↩ on a focused button in a default-button scope runs the default once and never the button', (
    tester,
  ) async {
    final calls = <String>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      zsHost(
        ZsDefaultButtonScope(
          onDefault: () => calls.add('default'),
          child: ZsButton(label: 'Cancel', focusNode: node, onPressed: () => calls.add('button')),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, <String>['default']);
  });

  testWidgets('a disabled default takes ↩ and runs nothing; ⌘↩ passes on', (tester) async {
    var outer = 0;
    var button = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    // The sheet around the scope, which counts the ↩ that reach it.
    KeyEventResult sheet(FocusNode _, KeyEvent event) {
      if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter) {
        outer++;
      }
      return KeyEventResult.ignored;
    }

    await tester.pumpWidget(
      zsHost(
        Focus(
          onKeyEvent: sheet,
          child: ZsDefaultButtonScope(
            onDefault: null,
            child: ZsButton(label: 'Push', focusNode: node, onPressed: () => button++),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect((button, outer), (0, 0));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    expect((button, outer), (0, 1), reason: '⌘↩ belongs to the sheet around');
  });

  testWidgets('in a default-button scope ↩ goes to a composing input method first, then runs the default', (
    tester,
  ) async {
    var defaults = 0;
    await tester.pumpWidget(
      zsHost(
        ZsDefaultButtonScope(
          onDefault: () => defaults++,
          child: const SizedBox(width: 160, child: ZsTextField(label: 'Destination')),
        ),
        overlay: true,
      ),
    );
    await tester.showKeyboard(find.byType(EditableText));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'にほn',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 2, end: 3),
      ),
    );
    await tester.pump();
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse, reason: 'the input method commits');
    expect(defaults, 0);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: 'にほん', selection: TextSelection.collapsed(offset: 3)),
    );
    await tester.pump();
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isTrue);
    expect(defaults, 1);
  });

  testWidgets('in a default-button scope ↩ in a multi-line field makes a new line and runs no default', (
    tester,
  ) async {
    var defaults = 0;
    await tester.pumpWidget(
      zsHost(
        ZsDefaultButtonScope(
          onDefault: () => defaults++,
          child: const SizedBox(width: 160, child: ZsTextField(label: 'Details', multiline: true)),
        ),
        overlay: true,
      ),
    );
    await tester.showKeyboard(find.byType(EditableText));
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
    expect(defaults, 0);
  });

  testWidgets('a radio in a default-button scope gives ↩ to the default and chooses nothing', (tester) async {
    var value = 'a';
    var defaults = 0;
    final before = FocusNode();
    addTearDown(before.dispose);
    Widget group() => zsHost(
      ZsDefaultButtonScope(
        onDefault: () => defaults++,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _other(before),
            ZsRadioGroup<String>(
              label: 'Strategy',
              value: value,
              onChanged: (v) => value = v,
              options: const <ZsRadioOption<String>>[
                ZsRadioOption<String>(value: 'a', label: 'Merge'),
                ZsRadioOption<String>(value: 'b', label: 'Rebase'),
              ],
            ),
          ],
        ),
      ),
      overlay: true,
    );
    await tester.pumpWidget(group());
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ZsRadio');
    // The focused radio is the chosen one; choose the other, so that ↩ choosing the focused one would show.
    value = 'b';
    await tester.pumpWidget(group());
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect((value, defaults), ('b', 1));
  });

  testWidgets('a key press whose activation moves focus away ends with the focus', (tester) async {
    final node = FocusNode();
    final elsewhere = FocusNode();
    addTearDown(node.dispose);
    addTearDown(elsewhere.dispose);
    await tester.pumpWidget(
      zsHost(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _Probe(onStatus: record, onActivate: elsewhere.requestFocus, focusNode: node),
            Focus(focusNode: elsewhere, child: const SizedBox.square(dimension: 10)),
          ],
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(elsewhere.hasPrimaryFocus, isTrue);
    expect(status.pressed, isFalse, reason: 'the key-up goes to the node that took focus');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    node.requestFocus();
    await tester.pump();
    await tester.tap(find.byType(_Probe));
    await tester.pump();
    expect(status.pressed, isFalse, reason: 'a click after it ends with its pointer up');
  });

  testWidgets('hover shows, but not in an inactive window', (tester) async {
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () {})));
    await hover(tester, find.byType(_Probe));
    expect(status.hovered, isTrue);
    await tester.pumpWidget(
      zsHost(
        _Probe(onStatus: record, onActivate: () {}),
        appearance: const ZsAppearance(inactive: true),
      ),
    );
    expect(status.hovered, isFalse);
    expect(status.inactive, isTrue);
  });

  testWidgets('hover shows after a click too, while focus rings are hidden (alwaysTouch, as zsRingFollowsInput sets)', (
    tester,
  ) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () {})));
    final TestGesture mouse = await hover(tester, find.byType(_Probe));
    expect(status.hovered, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(status.hovered, isFalse);
  });

  testWidgets('disabled with a reason: no Tab stop, no keys, no click, the reason in a tooltip and the hint', (
    tester,
  ) async {
    var activated = 0;
    final before = FocusNode();
    final after = FocusNode();
    addTearDown(before.dispose);
    addTearDown(after.dispose);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      zsHost(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _other(before),
            _Probe(onStatus: record, onActivate: () => activated++, disabledReason: 'Working copy is stale'),
            _other(after),
          ],
        ),
        overlay: true,
      ),
    );
    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(after.hasPrimaryFocus, isTrue, reason: 'the disabled control is skipped');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.tap(find.byType(_Probe), warnIfMissed: false);
    expect(activated, 0);
    expect(status.disabled, isTrue);
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('probe')),
      matchesSemantics(
        identifier: 'probe',
        label: 'Probe',
        hint: 'Working copy is stale',
        isButton: true,
        hasEnabledState: true,
      ),
    );
    await hover(tester, find.byType(_Probe));
    await tester.pump(ZsMotion.full.delayTooltip);
    await tester.pump(ZsMotion.full.durHover);
    expect(find.text('Working copy is stale'), findsOneWidget);
    expect(find.byType(ZsTooltip), findsOneWidget);
    handle.dispose();
  });

  testWidgets("hands a control's custom action on to VoiceOver, but not while it is disabled", (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    const action = CustomSemanticsAction(label: 'Show menu');
    var ran = 0;
    Widget core({required bool enabled}) => zsHost(
      ZsControlCore(
        identifier: 'probe',
        enabled: enabled,
        semantics: SemanticsProperties(
          label: 'Probe',
          customSemanticsActions: <CustomSemanticsAction, VoidCallback>{action: () => ran++},
        ),
        builder: (context, status) => const SizedBox(width: 60, height: 30),
      ),
    );
    SemanticsNode node() => tester.getSemantics(find.bySemanticsIdentifier('probe'));
    await tester.pumpWidget(core(enabled: true));
    final int id = CustomSemanticsAction.getIdentifier(action);
    expect(node().getSemanticsData().customSemanticsActionIds, <int>[id]);
    node().owner!.performAction(node().id, SemanticsAction.customAction, id);
    expect(ran, 1);
    await tester.pumpWidget(core(enabled: false));
    expect(node().getSemanticsData().customSemanticsActionIds ?? const <int>[], isEmpty);
    handle.dispose();
  });

  testWidgets('hover comes back when the control is enabled again under a resting pointer, with or without a reason', (
    tester,
  ) async {
    Widget probe({bool enabled = true, String? reason}) => zsHost(
      _Probe(onStatus: record, onActivate: () {}, enabled: enabled, disabledReason: reason),
      overlay: true,
    );
    await tester.pumpWidget(probe());
    await hover(tester, find.byType(_Probe));
    expect(status.hovered, isTrue);
    await tester.pumpWidget(probe(enabled: false));
    await tester.pump();
    expect(status.hovered, isFalse, reason: 'no hover while disabled');
    await tester.pumpWidget(probe());
    await tester.pump();
    expect(status.hovered, isTrue, reason: 'enabled again under the pointer');
    await tester.pumpWidget(probe(reason: 'Working copy is stale'));
    await tester.pump();
    expect(status.hovered, isFalse, reason: 'no hover while disabled with a reason');
    await tester.pumpWidget(probe());
    await tester.pump();
    expect(status.hovered, isTrue, reason: 'the reason taken away under the pointer');
  });

  testWidgets('a disabled reason added and taken away keeps the painted child and its State', (tester) async {
    var inits = 0;
    Widget probe({String? reason}) => zsHost(
      _Probe(
        onStatus: record,
        onActivate: () {},
        disabledReason: reason,
        child: _Counted(onInit: () => inits++),
      ),
      overlay: true,
    );
    await tester.pumpWidget(probe());
    await tester.pumpWidget(probe(reason: 'Working copy is stale'));
    expect(status.disabled, isTrue);
    await tester.pumpWidget(probe());
    expect(status.disabled, isFalse);
    expect(inits, 1, reason: 'the child is not built anew');
  });

  for (final why in <String?>[null, 'Working copy is stale']) {
    testWidgets('a focused control disabled ${why == null ? 'without' : 'with'} a reason keeps its focus and ring, '
        'takes no key, and Tab moves on; an unfocused disabled one takes no focus', (tester) async {
      var activated = 0;
      final node = FocusNode();
      final before = FocusNode();
      final after = FocusNode();
      addTearDown(node.dispose);
      addTearDown(before.dispose);
      addTearDown(after.dispose);
      Widget row({bool disabled = false}) => zsHost(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _other(before),
            _Probe(
              onStatus: record,
              onActivate: () => activated++,
              enabled: !disabled || why != null,
              disabledReason: disabled ? why : null,
              focusNode: node,
            ),
            _other(after),
          ],
        ),
        overlay: true,
      );
      await tester.pumpWidget(row());
      before.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      await tester.pumpWidget(row(disabled: true));
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
      expect(status.focusVisible, isTrue, reason: 'and its ring');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(activated, 0, reason: 'no key acts while disabled');
      await tester.pumpWidget(row());
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(activated, 1, reason: 'enabled again it acts at once, without a new Tab');
      await tester.pumpWidget(row(disabled: true));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(after.hasPrimaryFocus, isTrue, reason: 'Tab moves on from it');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(before.hasPrimaryFocus, isTrue, reason: 'unfocused and disabled, Tab skips it');
      await tester.tap(find.byType(_Probe), warnIfMissed: false);
      await tester.pump();
      expect(before.hasPrimaryFocus, isTrue, reason: 'a click on it moves no focus');
      expect(activated, 1);
    });
  }

  testWidgets("a focused control's own key, disabled, reaches neither the app's shortcut nor moves the focus", (
    tester,
  ) async {
    var own = 0;
    var app = 0;
    final node = FocusNode();
    final after = FocusNode();
    addTearDown(node.dispose);
    addTearDown(after.dispose);
    const down = SingleActivator(LogicalKeyboardKey.arrowDown);
    Widget probe({bool enabled = true}) => zsHost(
      // The app's own arrow handling, which a declined key would reach.
      Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{down: DirectionalFocusIntent(TraversalDirection.down)},
        child: Actions(
          actions: <Type, Action<Intent>>{
            DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
              onInvoke: (_) {
                app++;
                after.requestFocus();
                return null;
              },
            ),
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _Probe(
                onStatus: record,
                enabled: enabled,
                focusNode: node,
                shortcuts: const <ShortcutActivator, Intent>{down: VoidCallbackIntent(_noop)},
                actions: <Type, Action<Intent>>{
                  VoidCallbackIntent: CallbackAction<VoidCallbackIntent>(onInvoke: (_) => own++),
                },
              ),
              _other(after),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(probe());
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect((own, app), (1, 0));
    await tester.pumpWidget(probe(enabled: false));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect((own, app), (1, 0), reason: 'the key acts nowhere while disabled');
    expect(node.hasPrimaryFocus, isTrue, reason: 'it keeps the focus');
  });

  testWidgets('a focused control disabled gets its focus back when the app is active again', (tester) async {
    suspendFocusWhileInactive();
    final node = FocusNode();
    final other = FocusNode();
    addTearDown(node.dispose);
    addTearDown(other.dispose);
    Widget probe({bool enabled = true}) => zsHost(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _Probe(onStatus: record, enabled: enabled, focusNode: node),
          _other(other),
        ],
      ),
      overlay: true,
    );
    await tester.pumpWidget(probe());
    node.requestFocus();
    await tester.pump();
    await tester.pumpWidget(probe(enabled: false));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    other.requestFocus();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    node.requestFocus();
    await tester.pump();
    expect(
      other.hasPrimaryFocus,
      isTrue,
      reason: 'the focus went elsewhere meanwhile: the disabled control takes none',
    );
  });

  testWidgets('a disabled control lies at --disabled-opacity; enabled, at full opacity', (tester) async {
    double opacity() => tester.widget<Opacity>(find.byType(Opacity)).opacity;
    await tester.pumpWidget(zsHost(_Probe(onStatus: record)));
    expect(opacity(), 1, reason: 'enabled');
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, enabled: false)));
    expect(opacity(), ZsMetrics.standard.disabledOpacity);
    await tester.pumpWidget(zsHost(_Probe(onStatus: record)));
    expect(opacity(), 1, reason: 'enabled again');
  });

  testWidgets('busy: presses are ignored, the cursor is progress and the value reads busy', (tester) async {
    var activated = 0;
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () => activated++, busy: true)));
    await tester.tap(find.byType(_Probe));
    expect(activated, 0);
    await hover(tester, find.byType(_Probe));
    expect(activeCursor(), SystemMouseCursors.progress);
    expect(status.hovered, isFalse);
    expect(tester.getSemantics(find.bySemanticsIdentifier('probe')), isSemantics(value: 'busy'));
    handle.dispose();
  });

  testWidgets('a forced states controller wins until a real event changes that state', (tester) async {
    final states = WidgetStatesController(<WidgetState>{WidgetState.hovered, WidgetState.focused});
    addTearDown(states.dispose);
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () {}, statesController: states)));
    expect(status.hovered, isTrue);
    expect(status.focusVisible, isTrue, reason: 'a forced focused counts as focus-visible');
    states.update(WidgetState.pressed, true);
    await tester.pump();
    expect(status.pressed, isTrue);
  });

  testWidgets('a new states controller takes over from the old one', (tester) async {
    final first = WidgetStatesController();
    final second = WidgetStatesController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    var builds = 0;
    void count(ZsControlStatus value) {
      builds++;
      status = value;
    }

    await tester.pumpWidget(zsHost(_Probe(onStatus: count, enabled: false, statesController: first)));
    await tester.pumpWidget(zsHost(_Probe(onStatus: count, enabled: false, statesController: second)));
    expect(status.disabled, isTrue, reason: 'the widget seeds the new controller');
    final before = builds;
    first.update(WidgetState.hovered, true);
    await tester.pump();
    expect(builds, before, reason: 'the old controller no longer drives the control');
    second.update(WidgetState.hovered, true);
    await tester.pump();
    expect(builds, greaterThan(before));
    expect(status.hovered, isTrue);
  });

  testWidgets('the cursor is the arrow', (tester) async {
    await tester.pumpWidget(zsHost(_Probe(onStatus: record, onActivate: () {})));
    await hover(tester, find.byType(_Probe));
    expect(activeCursor(), SystemMouseCursors.basic);
  });

  group('every interactive control', () {
    setUpIconRegistry();

    testWidgets('is labelled for its tap target (labeledTapTargetGuideline)', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        zsHost(
          SizedBox(
            width: 420,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ZsButton(label: 'Commit', onPressed: () {}),
                ZsIconButton(icon: ZI.fetch, label: 'Fetch', onPressed: () {}),
                ZsSwitch(value: true, onChanged: (_) {}, label: 'Show elided'),
                ZsCheckbox(value: false, onChanged: (_) {}, label: 'Viewed'),
                ZsRadioGroup<String>(
                  label: 'Strategy',
                  value: 'merge',
                  onChanged: (_) {},
                  options: const <ZsRadioOption<String>>[
                    ZsRadioOption<String>(value: 'merge', label: 'Merge'),
                    ZsRadioOption<String>(value: 'rebase', label: 'Rebase'),
                  ],
                ),
                ZsSegmented<String>(
                  label: 'Density',
                  value: 'free',
                  onChanged: (_) {},
                  segments: const <ZsSegment<String>>[
                    ZsSegment<String>(value: 'free', label: 'Free'),
                    ZsSegment<String>(value: 'compact', label: 'Compact'),
                  ],
                ),
                ZsSlider(value: 40, onChanged: (_) {}, label: 'Card width'),
                ZsSelect<String>(
                  label: 'Fetch from',
                  value: 'origin',
                  onChanged: (_) {},
                  options: const <ZsSelectEntry<String>>[ZsSelectOption<String>(value: 'origin', label: 'origin')],
                ),
                ZsChip(label: 'Aa', onChanged: (_) {}),
                ZsLink(label: 'Open log', onPressed: () {}),
                const SizedBox(width: 160, child: ZsTextField(label: 'Summary')),
                const SizedBox(width: 160, child: ZsSearchField()),
                const SizedBox(
                  width: 160,
                  child: ZsDisclosure(label: 'Conflicts', open: false, child: SizedBox(height: 20)),
                ),
                SizedBox(
                  width: 160,
                  child: ZsOptionLink(label: 'More', onPressed: () {}),
                ),
              ],
            ),
          ),
          overlay: true,
          icons: true,
        ),
      );
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}

void _noop() {}

/// A focusable neighbour, so Tab has somewhere to go.
Widget _other(FocusNode node) => Focus(focusNode: node, child: const SizedBox(width: 20, height: 20));
