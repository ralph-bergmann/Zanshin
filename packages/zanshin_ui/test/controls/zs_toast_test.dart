// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsRole;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_control_core.dart';
import 'package:zanshin_ui/src/controls/zs_toast.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';
import 'package:zanshin_ui/src/materials/zs_glass.dart';

import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

void main() {
  setUpIconRegistry();
  tearDown(ZsTooltip.resetWarmWindow);

  var undos = 0;
  var dismisses = 0;
  setUp(() => undos = dismisses = 0);

  Widget toast({ZsToastTone tone = ZsToastTone.success, String? tooltip}) => zsHost(
    ZsToast(
      tone: tone,
      tooltip: tooltip,
      message: const TextSpan(
        children: <InlineSpan>[
          TextSpan(text: 'Abandoned '),
          TextSpan(text: 'ovknlmro'),
        ],
      ),
      actions: <ZsToastAction>[
        ZsToastAction(
          label: 'Undo',
          tooltip: 'Takes back the last operation.',
          cmd: 'jj undo',
          onPressed: () => undos++,
        ),
      ],
      onDismiss: () => dismisses++,
    ),
    overlay: true,
    icons: true,
  );

  Semantics root(WidgetTester tester) =>
      tester.widget<Semantics>(find.descendant(of: find.byType(ZsToast), matching: find.byType(Semantics)).first);

  testWidgets('a 36 px strong glass pill; success has no glyph; Undo is 26 high, × a 26 circle', (tester) async {
    await tester.pumpWidget(toast());
    expect(tester.getSize(find.byType(ZsToast)).height, 36);
    final ZsGlass glass = tester.widget(find.byType(ZsGlass));
    expect(glass.fill, ZsGlassFill.strong);
    expect(glass.blur, ZsGlassBlur.regular);
    final Finder glyphs = find.byType(ZanshinIcon);
    final List<ZanshinIcon> icons = tester.widgetList<ZanshinIcon>(glyphs).toList();
    expect(icons.map((icon) => icon.name), <String>[ZI.close]);
    final Finder undo = find.text('Undo');
    final Finder box = find.byType(SizedBox);
    expect(tester.getSize(find.ancestor(of: undo, matching: box).first).height, 26);
    expect(
      tester.getSize(find.ancestor(of: glyphs, matching: box).first),
      const Size.square(26),
    );
    expect(tester.widget<Text>(undo).style?.color, ZsColors.night.text);
  });

  testWidgets('warn shows conflict in --warn, error alert in --rem', (tester) async {
    await tester.pumpWidget(toast(tone: ZsToastTone.warn));
    ZanshinIcon first() => tester.widgetList<ZanshinIcon>(find.byType(ZanshinIcon)).first;
    final ZanshinIcon warnIcon = first();
    expect(warnIcon.name, ZI.conflict);
    expect(warnIcon.color, ZsColors.night.warn);
    await tester.pumpWidget(toast(tone: ZsToastTone.error));
    final ZanshinIcon errorIcon = first();
    expect(errorIcon.name, ZI.alert);
    expect(errorIcon.color, ZsColors.night.rem);
  });

  testWidgets("Undo and × run their callbacks; Undo's tooltip says what it does over its command, × is labelled "
      'Dismiss', (tester) async {
    await tester.pumpWidget(toast());
    final Finder undo = find.text('Undo');
    await tester.tap(undo);
    await tester.tap(find.bySemanticsLabel('Dismiss'));
    expect(undos, 1);
    expect(dismisses, 1);
    final ZsTooltip tip = tester.widget(find.ancestor(of: undo, matching: find.byType(ZsTooltip)).first);
    expect(tip.message, 'Takes back the last operation.');
    expect(tip.cmd, 'jj undo');
  });

  testWidgets('success and warn are a live region, error an alert; the label is the plain text', (tester) async {
    await tester.pumpWidget(toast());
    final Semantics successRoot = root(tester);
    expect(successRoot.properties.liveRegion, isTrue);
    expect(successRoot.properties.role, isNull);
    expect(successRoot.properties.label, 'Abandoned ovknlmro');
    await tester.pumpWidget(toast(tone: ZsToastTone.error));
    final Semantics errorRoot = root(tester);
    expect(errorRoot.properties.liveRegion, isFalse);
    expect(errorRoot.properties.role, SemanticsRole.alert);
  });

  testWidgets('actionFocusSkip keeps the buttons out of Tab, and lifting it puts them back', (tester) async {
    Widget skipping(bool skip) => zsHost(
      ZsToast(
        message: const TextSpan(text: 'Abandoned'),
        actions: <ZsToastAction>[
          ZsToastAction(label: 'Undo', tooltip: 'Takes back the last operation.', cmd: 'jj undo', onPressed: () {}),
        ],
        onDismiss: () {},
        actionFocusSkip: skip,
      ),
      overlay: true,
      icons: true,
    );
    await tester.pumpWidget(skipping(true));
    final nodes = <FocusNode>[
      for (final FocusableActionDetector detector in tester.widgetList(
        find.descendant(of: find.byType(ZsControlCore), matching: find.byType(FocusableActionDetector)),
      ))
        detector.focusNode!,
    ];
    expect(nodes, hasLength(2));
    final Iterable<bool> whileSkipped = nodes.map((node) => node.skipTraversal);
    expect(whileSkipped, <bool>[true, true]);
    await tester.pumpWidget(skipping(false));
    final Iterable<bool> afterLift = nodes.map((node) => node.skipTraversal);
    expect(afterLift, <bool>[false, false]);
  });

  testWidgets('a tooltip sits over the text', (tester) async {
    await tester.pumpWidget(toast(tooltip: 'line one\nline two'));
    expect(
      find.byWidgetPredicate((widget) => widget is ZsTooltip && widget.message == 'line one\nline two' && !widget.mono),
      findsOneWidget,
    );
  });

  testWidgets('tooltipMono shows the tooltip in mono, and withActionFocusSkip keeps it', (tester) async {
    const mono = ZsToast(
      message: TextSpan(text: 'Failed'),
      tooltip: 'Failed\nHint: x',
      tooltipMono: true,
    );
    await tester.pumpWidget(zsHost(mono, overlay: true, icons: true));
    expect(find.byWidgetPredicate((widget) => widget is ZsTooltip && widget.mono), findsOneWidget);
    expect(mono.withActionFocusSkip(true).tooltipMono, isTrue);
  });
}
