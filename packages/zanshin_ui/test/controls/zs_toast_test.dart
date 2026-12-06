// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show RenderParagraph, SemanticsRole;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_control_core.dart';
import 'package:zanshin_ui/src/controls/zs_toast.dart';
import 'package:zanshin_ui/src/controls/zs_toast_stack_header.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';
import 'package:zanshin_ui/src/materials/zs_glass.dart';
import 'package:zanshin_ui/src/materials/zs_surface.dart';

import '../helpers/controls.dart';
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

  testWidgets('warn and error tint the glass and edge it in their tone at 62 %; success stays plain', (tester) async {
    const ZsColors colors = ZsColors.night;
    (Color, Color?, Color?) paint() {
      final ZsSurface surface = tester.widget(find.byType(ZsSurface));
      return (surface.fill, surface.tint, surface.border);
    }

    await tester.pumpWidget(toast());
    expect(tester.widget<ZsGlass>(find.byType(ZsGlass)).tint, isNull);
    expect(paint(), (colors.flBgStrong, null, colors.flBorder));
    await tester.pumpWidget(toast(tone: ZsToastTone.warn));
    expect(paint(), (colors.flBgStrong, colors.warnBg, colors.warn.withValues(alpha: .62)));
    await tester.pumpWidget(toast(tone: ZsToastTone.error));
    expect(paint(), (colors.flBgStrong, colors.remBg, colors.rem.withValues(alpha: .62)));
  });

  group('the stack header', () {
    Future<void> header(
      WidgetTester tester, {
      int more = 0,
      VoidCallback? onMore,
      VoidCallback? onDismissAll,
      bool skip = false,
    }) => tester.pumpWidget(
      zsHost(
        Center(
          child: ZsToastStackHeader(more: more, onMore: onMore, onDismissAll: onDismissAll, actionFocusSkip: skip),
        ),
        overlay: true,
        icons: true,
      ),
    );

    testWidgets('"N more" and "Dismiss all" are 24 high glass pills, 6 apart, in --text-dim', (tester) async {
      await header(tester, more: 2, onMore: () {}, onDismissAll: () {});
      final Finder more = find.text('2 more');
      final Finder all = find.text('Dismiss all');
      expect(find.byType(ZsGlass), findsNWidgets(2));
      for (final ZsGlass glass in tester.widgetList<ZsGlass>(find.byType(ZsGlass))) {
        expect(glass.fill, ZsGlassFill.strong);
        expect(glass.blur, ZsGlassBlur.regular);
      }
      final Finder pills = find.byType(ZsGlass);
      expect(tester.getSize(pills.first).height, 24);
      expect(tester.getTopLeft(pills.last).dx - tester.getTopRight(pills.first).dx, 6);
      expect(tester.widget<Text>(more).style?.color, ZsColors.night.textDim);
      expect(tester.widget<Text>(all).style?.fontSize, 11);
      expect(tester.widget<Text>(all).style?.fontWeight, FontWeight.w500);
    });

    testWidgets('"N more" needs onMore too', (tester) async {
      await header(tester, more: 2, onDismissAll: () {});
      expect(find.textContaining('more'), findsNothing);
      expect(find.text('Dismiss all'), findsOneWidget);
    });

    testWidgets('the pills run their callbacks and are buttons; without more or onDismissAll they are gone', (
      tester,
    ) async {
      var mores = 0;
      var alls = 0;
      await header(tester, more: 1, onMore: () => mores++, onDismissAll: () => alls++);
      await tester.tap(find.text('1 more'));
      await tester.tap(find.bySemanticsLabel('Dismiss all'));
      expect((mores, alls), (1, 1));
      await header(tester, onDismissAll: () {});
      expect(find.textContaining('more'), findsNothing);
      expect(find.text('Dismiss all'), findsOneWidget);
      await header(tester, more: 3, onMore: () {});
      expect(find.text('Dismiss all'), findsNothing);
    });

    testWidgets('actionFocusSkip keeps the pills out of Tab', (tester) async {
      await header(tester, more: 1, onMore: () {}, onDismissAll: () {}, skip: true);
      List<bool> skipped() => <bool>[
        for (final FocusableActionDetector detector in tester.widgetList(
          find.descendant(of: find.byType(ZsControlCore), matching: find.byType(FocusableActionDetector)),
        ))
          detector.focusNode!.skipTraversal,
      ];
      expect(skipped(), <bool>[true, true]);
      await header(tester, more: 1, onMore: () {}, onDismissAll: () {});
      expect(skipped(), <bool>[false, false]);
    });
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

  testWidgets('maxLines 2 paints both lines of the message inside a higher toast, its buttons centred; without it the '
      'toast stays 36 high', (tester) async {
    const first = 'Skipping 1 revisions that are already hidden.';
    Future<void> pump({required int maxLines}) => tester.pumpWidget(
      zsHost(
        Center(
          child: ZsToast(
            message: const TextSpan(text: '$first\nAbandoned ovknlmro'),
            onDismiss: () {},
            maxLines: maxLines,
          ).withActionFocusSkip(true),
        ),
        overlay: true,
        icons: true,
      ),
    );
    final Finder toast = find.byType(ZsToast);

    await pump(maxLines: 2);
    final Finder text = find.descendant(of: toast, matching: find.byType(RichText)).first;
    final RenderParagraph paragraph = tester.renderObject(text);
    expect(paragraph.didExceedMaxLines, isFalse);
    final List<TextBox> second = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: first.length + 1, extentOffset: paragraph.text.toPlainText().length),
    );
    expect(second, isNotEmpty);
    final Rect pill = tester.getRect(toast);
    final Offset origin = tester.getTopLeft(text);
    for (final box in second) {
      final Rect line = box.toRect().shift(origin);
      expect(pill.expandToInclude(line), pill, reason: 'the second line lies inside the toast');
    }
    expect(pill.height, greaterThan(36));
    const double space = ZsSurface.borderWidth + 8;
    expect(origin.dy - pill.top, space);
    expect(pill.bottom - tester.getBottomLeft(text).dy, space);
    expect(tester.getCenter(find.byType(ZanshinIcon)).dy, pill.center.dy);

    await pump(maxLines: 1);
    expect(tester.getSize(toast).height, 36);
  });

  testWidgets(
    'a toast with a lead wraps while the lead fits on one line; when it does not, the toast keeps one line and '
    'its tooltip says the whole message',
    (tester) async {
      String message(String lead) => '$lead · a warning that is wider than the toast together with its lead';
      Future<RenderParagraph> pump(String lead) async {
        await tester.pumpWidget(
          zsHost(
            Center(
              child: ZsToast(
                message: TextSpan(text: message(lead)),
                lead: TextSpan(text: lead),
                maxLines: 12,
                onDismiss: () {},
              ).withActionFocusSkip(true),
            ),
            overlay: true,
            icons: true,
          ),
        );
        return tester.renderObject(find.descendant(of: find.byType(ZsToast), matching: find.byType(RichText)).first);
      }

      final Finder toast = find.byType(ZsToast);
      expect((await pump('Abandoned ovknlmro')).didExceedMaxLines, isFalse);
      expect(tester.getSize(toast).height, greaterThan(36));
      expect(find.byType(ZsTooltip), findsNothing);

      for (final lead in <String>['Deleted ${List<String>.filled(12, 'a-long-name').join(', ')}', 'one\ntwo']) {
        expect((await pump(lead)).didExceedMaxLines, isTrue, reason: lead);
        expect(tester.getSize(toast).height, 36, reason: lead);
        expect(tester.widget<ZsTooltip>(find.byType(ZsTooltip)).message, message(lead));
      }

      final Finder shown = find.text(message('one\ntwo'), findRichText: true);
      expect(shown, findsOneWidget, reason: 'the toast');
      await hover(tester, shown);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(shown, findsNWidgets(2), reason: 'the toast and its tooltip');
    },
  );

  testWidgets('every line of a toast of twelve lines lies inside its rounded corners', (tester) async {
    await tester.pumpWidget(
      zsHost(
        Center(
          child: ZsToast(
            message: TextSpan(text: List<String>.filled(12, 'one of twelve equally wide lines').join('\n')),
            maxLines: 12,
          ),
        ),
        overlay: true,
        icons: true,
      ),
    );
    final Finder text = find.byType(RichText).first;
    final RenderParagraph paragraph = tester.renderObject(text);
    expect(paragraph.didExceedMaxLines, isFalse);
    final ZsGlass glass = tester.widget(find.byType(ZsGlass));
    final shape = RRect.fromRectAndRadius(tester.getRect(find.byType(ZsToast)), Radius.circular(glass.radius));
    final Rect painted = tester.getRect(text);
    for (final corner in <Offset>[painted.topLeft, painted.topRight, painted.bottomLeft, painted.bottomRight]) {
      expect(shape.contains(corner), isTrue, reason: '$corner');
    }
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
