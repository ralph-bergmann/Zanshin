// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_badge.dart';
import 'package:zanshin_ui/src/controls/zs_button.dart';
import 'package:zanshin_ui/src/controls/zs_focus_ring.dart';
import 'package:zanshin_ui/src/controls/zs_icon_button.dart';
import 'package:zanshin_ui/src/controls/zs_spinner.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_metrics.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';
import 'package:zanshin_ui/src/materials/zs_surface.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

void main() {
  setUpIconRegistry();
  useMacFocus();
  const ZsColors night = ZsColors.night;
  const ZsColors paper = ZsColors.paper;

  testWidgets('quiet: rest --fl-hover, hover --fl-on, pressed --fl-press; the label turns --text', (tester) async {
    for (final (Set<WidgetState> states, Color fill, Color text) in <(Set<WidgetState>, Color, Color)>[
      (<WidgetState>{}, night.flHover, night.textMuted),
      (<WidgetState>{WidgetState.hovered}, night.flOn, night.text),
      (<WidgetState>{WidgetState.pressed}, night.flPress, night.text),
    ]) {
      await tester.pumpWidget(_button(states: states));
      await tester.pumpAndSettle();
      expect(find.byType(ZsButton), paints..something(rrectOf(color: fill)));
      expect(tester.widget<Text>(find.text('Describe…')).style?.color, text);
    }
  });

  testWidgets('ghost and danger stay quiet until hover; danger tints red, never a solid fill', (tester) async {
    await tester.pumpWidget(_button(variant: ZsButtonVariant.ghost));
    final Finder label = find.text('Describe…');
    final Text ghostLabel = tester.widget<Text>(label);
    expect(ghostLabel.style?.color, night.textDim);
    await tester.pumpWidget(_button(variant: ZsButtonVariant.danger, states: <WidgetState>{WidgetState.hovered}));
    await tester.pumpAndSettle();
    expect(find.byType(ZsButton), paints..something(rrectOf(color: night.dangerHover)));
    final Text dangerLabel = tester.widget<Text>(label);
    expect(dangerLabel.style?.color, night.rem);
  });

  testWidgets('the gold primary steps fill and inset ring together, in paper too', (tester) async {
    await tester.pumpWidget(
      _button(
        variant: ZsButtonVariant.primary,
        appearance: const ZsAppearance(theme: ZsTheme.paper),
      ),
    );
    final Finder button = find.byType(ZsButton);
    expect(button, paints..something(ringOf(color: paper.primaryRing, inset: 1)));
    await tester.pumpWidget(
      _button(
        variant: ZsButtonVariant.primary,
        states: <WidgetState>{WidgetState.hovered},
        appearance: const ZsAppearance(theme: ZsTheme.paper),
      ),
    );
    await tester.pumpAndSettle();
    expect(button, paints..something(ringOf(color: paper.primaryRingHover, inset: 1)));
    expect(tester.widget<ZanshinIcon>(find.byType(ZanshinIcon)).color, paper.primaryIcon);
  });

  testWidgets('destructive is the primary build in red with a --rem icon', (tester) async {
    await tester.pumpWidget(_button(variant: ZsButtonVariant.destructive));
    expect(find.byType(ZsButton), paints..something(ringOf(color: night.destructiveRing, inset: 1)));
    expect(tester.widget<ZanshinIcon>(find.byType(ZanshinIcon)).color, night.rem);
  });

  testWidgets("iconColor overrides the variant's icon colour; the label keeps the variant's", (tester) async {
    await tester.pumpWidget(
      zsHost(
        ZsButton(label: 'Copied', icon: ZI.check, iconColor: night.add, onPressed: () {}),
        icons: true,
        overlay: true,
      ),
    );
    expect(tester.widget<ZanshinIcon>(find.byType(ZanshinIcon)).color, night.add);
    expect(tester.widget<Text>(find.text('Copied')).style?.color, night.textMuted);
  });

  testWidgets('a disabled or busy button keeps its own icon colour over iconColor', (tester) async {
    await tester.pumpWidget(
      zsHost(
        ZsButton(label: 'Copied', icon: ZI.check, iconColor: night.add),
        icons: true,
        overlay: true,
      ),
    );
    expect(tester.widget<ZanshinIcon>(find.byType(ZanshinIcon)).color, isNot(night.add));
    await tester.pumpWidget(
      zsHost(
        ZsButton(label: 'Copied', icon: ZI.check, iconColor: night.add, busy: true, onPressed: () {}),
        icons: true,
        overlay: true,
      ),
    );
    expect(tester.widget<ZsSpinner>(find.byType(ZsSpinner)).color, isNot(night.add));
  });

  testWidgets('the gold stays in an inactive window', (tester) async {
    await tester.pumpWidget(_button(variant: ZsButtonVariant.primary, appearance: const ZsAppearance(inactive: true)));
    expect(find.byType(ZsButton), paints..something(ringOf(color: night.primaryRing, inset: 1)));
  });

  testWidgets('increased contrast adds a --border-strong edge to every variant but the gold and the red', (
    tester,
  ) async {
    const contrast = ZsAppearance(increasedContrast: true);
    final c = ZsColors.resolve(contrast);
    await tester.pumpWidget(_button(appearance: contrast));
    final Finder button = find.byType(ZsButton);
    final PaintPatternPredicate edge = ringOf(color: c.borderStrong, inset: 1);
    expect(button, paints..something(edge));
    await tester.pumpWidget(_button(variant: ZsButtonVariant.primary, appearance: contrast));
    await tester.pumpAndSettle();
    expect(button, isNot(paints..something(edge)));
  });

  testWidgets('lg is 44 high on --radius-island; the large primary lays the gold over the island glass', (
    tester,
  ) async {
    await tester.pumpWidget(_button(variant: ZsButtonVariant.primary, size: ZsButtonSize.lg));
    expect(tester.getSize(find.byType(ZsButton)).height, 44);
    expect(find.byType(ZsSurface), findsOneWidget);
  });

  testWidgets('the disabled large primary keeps its glass blur and fades whole through ZsFade, its ring too', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget large({VoidCallback? onPressed}) => zsHost(
      ZsButton(
        label: 'New change',
        variant: ZsButtonVariant.primary,
        size: ZsButtonSize.lg,
        focusNode: node,
        onPressed: onPressed,
      ),
      icons: true,
      overlay: true,
    );
    await tester.pumpWidget(large(onPressed: () {}));
    node.requestFocus();
    await tester.pumpAndSettle();
    await tester.pumpWidget(large());
    await tester.pumpAndSettle();
    final Finder blur = find.byType(BackdropFilter);
    expect(blur, findsOneWidget, reason: 'the backdrop under it is blurred');
    expect(find.ancestor(of: blur, matching: find.byType(Opacity)), findsNothing);
    expect(find.ancestor(of: blur, matching: find.byType(FadeTransition)), findsNothing);
    final double dim = ZsMetrics.standard.disabledOpacity;
    expect(tester.widget<Opacity>(find.descendant(of: blur, matching: find.byType(Opacity)).first).opacity, dim);
    final Color ring = night.focusRing;
    expect(
      find.byType(ZsButton),
      paints..something(ringOf(color: ring.withValues(alpha: ring.a * dim))),
      reason: 'the focus ring it keeps fades with it',
    );
  });

  testWidgets('focused outside a default-button scope: ↩ and Space press it', (tester) async {
    var presses = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(zsHost(ZsButton(label: 'Push', focusNode: node, onPressed: () => presses++), icons: true));
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(presses, 3);
  });

  testWidgets('a focused button disabled keeps its focus and ring and takes no key', (tester) async {
    var presses = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget button({String? reason, bool enabled = true}) => zsHost(
      ZsButton(label: 'Push', focusNode: node, disabledReason: reason, onPressed: enabled ? () => presses++ : null),
      icons: true,
      overlay: true,
    );
    for (final (bool enabled, String? reason) in <(bool, String?)>[(false, null), (true, 'Nothing to push')]) {
      await tester.pumpWidget(button());
      node.requestFocus();
      await tester.pumpAndSettle();
      await tester.pumpWidget(button(enabled: enabled, reason: reason));
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue, reason: 'reason: $reason');
      expect(find.byType(ZsFocusRing), paints..something(ringOf(color: night.focusRing)));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(presses, 0);
    }
  });

  testWidgets('busy: a spinner in the icon slot, the label and width hold, the progress cursor', (tester) async {
    await tester.pumpWidget(_button());
    final Finder button = find.byType(ZsButton);
    final Size idle = tester.getSize(button);
    await tester.pumpWidget(_button(busy: true));
    expect(find.byType(ZsSpinner), findsOneWidget);
    expect(find.byType(ZanshinIcon), findsNothing);
    expect(find.text('Describe…'), findsOneWidget);
    final Size busy = tester.getSize(button);
    expect(busy, idle);
    await hover(tester, button);
    expect(activeCursor(), SystemMouseCursors.progress);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the arrow over every button', (tester) async {
    await tester.pumpWidget(_button(variant: ZsButtonVariant.primary, size: ZsButtonSize.lg));
    await hover(tester, find.byType(ZsButton));
    expect(activeCursor(), SystemMouseCursors.basic);
  });

  testWidgets('icon-only: square, named and tooltipped by its label', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      zsHost(
        ZsButton(label: 'Copy command', icon: ZI.copy, iconOnly: true, onPressed: () {}, identifier: 'copy'),
        icons: true,
        overlay: true,
      ),
    );
    expect(tester.getSize(find.byType(ZsButton)), const Size(30, 30));
    expect(find.byType(ZsTooltip), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('copy')),
      matchesSemantics(
        identifier: 'copy',
        label: 'Copy command',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a semanticLabel is the VoiceOver name in place of the label, which it still shows', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      zsHost(ZsButton(label: 'Stop', semanticLabel: 'Stop the push', onPressed: () {}, identifier: 'stop')),
    );
    expect(find.text('Stop'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsIdentifier('stop')).label, 'Stop the push');
    handle.dispose();
  });

  group('ZsIconButton', () {
    Widget iconButton({
      bool active = false,
      Set<WidgetState> states = const <WidgetState>{},
      ZsIconButtonSize size = ZsIconButtonSize.md,
      Object? badge,
      ZsAppearance appearance = const ZsAppearance(),
    }) => zsHost(
      ZsIconButton(
        icon: ZI.fetch,
        label: 'Fetch',
        size: size,
        active: active,
        badge: badge,
        onPressed: () {},
        statesController: _forced(states),
        identifier: 'fetch',
      ),
      appearance: appearance,
      icons: true,
      overlay: true,
    );

    testWidgets('sizes 30 · 36 · 40', (tester) async {
      for (final (ZsIconButtonSize size, double side) in <(ZsIconButtonSize, double)>[
        (ZsIconButtonSize.sm, 30),
        (ZsIconButtonSize.md, 36),
        (ZsIconButtonSize.lg, 40),
      ]) {
        await tester.pumpWidget(iconButton(size: size));
        expect(tester.getSize(find.byType(ZsIconButton)), Size.square(side));
      }
    });

    testWidgets('hover --fl-hover; on --fl-on → hover --fl-on-hover → pressed --fl-press', (tester) async {
      for (final (bool active, Set<WidgetState> states, Color fill) in <(bool, Set<WidgetState>, Color)>[
        (false, <WidgetState>{WidgetState.hovered}, night.flHover),
        (true, <WidgetState>{}, night.flOn),
        (true, <WidgetState>{WidgetState.hovered}, night.flOnHover),
        (true, <WidgetState>{WidgetState.pressed}, night.flPress),
      ]) {
        await tester.pumpWidget(iconButton(active: active, states: states));
        await tester.pumpAndSettle();
        expect(find.byType(ZsIconButton), paints..something(rrectOf(color: fill, size: const Size.square(36))));
      }
    });

    testWidgets('an active button gets a --border-strong edge under increased contrast', (tester) async {
      const contrast = ZsAppearance(increasedContrast: true);
      await tester.pumpWidget(iconButton(active: true, appearance: contrast));
      expect(
        find.byType(ZsIconButton),
        paints..something(ringOf(color: ZsColors.resolve(contrast).borderStrong, inset: 1)),
      );
    });

    testWidgets('the badge joins the name; the button is toggled while active', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(iconButton(badge: 3, active: true));
      await tester.pumpAndSettle();
      expect(find.byType(ZsBadge), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('fetch')),
        isSemantics(label: 'Fetch, 3', isButton: true, hasToggledState: true, isToggled: true),
      );
      handle.dispose();
    });

    testWidgets('the badge takes badgeTone', (tester) async {
      await tester.pumpWidget(
        zsHost(
          ZsIconButton(icon: ZI.fetch, label: 'Fetch', badge: 3, badgeTone: ZsBadgeTone.error, onPressed: () {}),
          icons: true,
          overlay: true,
        ),
      );
      expect(tester.widget<ZsBadge>(find.byType(ZsBadge)).tone, ZsBadgeTone.error);
    });

    testWidgets('a dot badge adds nothing to the name', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(iconButton(badge: true));
      await tester.pumpAndSettle();
      expect(find.byType(ZsBadge), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsIdentifier('fetch')), isSemantics(label: 'Fetch', isButton: true));
      handle.dispose();
    });

    testWidgets('busy: a spinner replaces the icon, presses are ignored, the progress cursor', (tester) async {
      var presses = 0;
      await tester.pumpWidget(
        zsHost(
          ZsIconButton(icon: ZI.fetch, label: 'Fetch', busy: true, onPressed: () => presses++, identifier: 'fetch'),
          icons: true,
          overlay: true,
        ),
      );
      expect(find.byType(ZsSpinner), findsOneWidget);
      expect(find.byType(ZanshinIcon), findsNothing);
      final Finder button = find.byType(ZsIconButton);
      expect(tester.getSize(button), const Size.square(36));
      await tester.tap(button);
      expect(presses, 0);
      await hover(tester, button);
      expect(activeCursor(), SystemMouseCursors.progress);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'busy with onStop: the spinner shows, and a click, Space, ↩ and VoiceOver stop instead of pressing; the '
      'node reads busy under its name alone, also while a reason disables the press',
      (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final node = FocusNode();
        addTearDown(node.dispose);
        var presses = 0;
        var stops = 0;
        Widget button({required bool busy, VoidCallback? onPressed, String? reason}) => zsHost(
          ZsIconButton(
            icon: ZI.fetch,
            label: 'Stop the fetch',
            badge: 3,
            busy: busy,
            onPressed: onPressed,
            onStop: () => stops++,
            disabledReason: reason,
            focusNode: node,
            identifier: 'fetch',
          ),
          icons: true,
          overlay: true,
        );
        final Finder fetch = find.bySemanticsIdentifier('fetch');
        for (final (VoidCallback? onPressed, String? reason) in <(VoidCallback?, String?)>[
          (() => presses++, null),
          (null, 'Working copy is stale'),
        ]) {
          stops = 0;
          await tester.pumpWidget(button(busy: true, onPressed: onPressed, reason: reason));
          expect(find.byType(ZsSpinner), findsOneWidget);
          await tester.tap(find.byType(ZsIconButton));
          expect(stops, 1, reason: 'the click');
          node.requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          expect(stops, 3, reason: 'the keys');
          tester.semantics.tap(find.semantics.byLabel('Stop the fetch'));
          expect((stops, presses), (4, 0), reason: 'VoiceOver');
          expect(
            tester.getSemantics(fetch),
            isSemantics(label: 'Stop the fetch', value: 'busy', isButton: true, isEnabled: true, hasTapAction: true),
          );
        }
        await hover(tester, find.byType(ZsIconButton));
        expect(activeCursor(), SystemMouseCursors.basic, reason: 'a click does something');

        await tester.pumpWidget(button(busy: false, onPressed: () => presses++));
        await tester.tap(find.byType(ZsIconButton));
        expect((stops, presses), (4, 1), reason: 'no longer busy: the press');
        await tester.pumpWidget(const SizedBox());
        handle.dispose();
      },
    );

    testWidgets('without its tooltip (the rail) it shows none on hover, and the label stays its name', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        zsHost(
          ZsIconButton(
            icon: ZI.branch,
            label: 'Bookmarks',
            size: ZsIconButtonSize.lg,
            tooltip: false,
            onPressed: () {},
            identifier: 'rail-bookmarks',
          ),
          icons: true,
          overlay: true,
        ),
      );
      expect(find.byType(ZsTooltip), findsNothing);
      await hover(tester, find.byType(ZsIconButton));
      await tester.pump(ZsMotion.full.delayTooltip);
      await tester.pump(ZsMotion.full.durHover);
      expect(find.text('Bookmarks'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('rail-bookmarks')),
        isSemantics(label: 'Bookmarks', isButton: true),
      );
      handle.dispose();
    });
  });
}

WidgetStatesController _forced(Set<WidgetState> states) {
  final controller = WidgetStatesController(states);
  addTearDown(controller.dispose);
  return controller;
}

Widget _button({
  ZsButtonVariant variant = ZsButtonVariant.quiet,
  Set<WidgetState> states = const <WidgetState>{},
  ZsAppearance appearance = const ZsAppearance(),
  ZsButtonSize size = ZsButtonSize.sm,
  bool busy = false,
}) => zsHost(
  ZsButton(
    label: 'Describe…',
    icon: ZI.describe,
    variant: variant,
    size: size,
    busy: busy,
    onPressed: () {},
    statesController: _forced(states),
  ),
  appearance: appearance,
  icons: true,
  overlay: true,
);
