// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show SemanticsAction, SemanticsHandle, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_ref_popover.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

/// A focusable [opener] and, while [open], a popover beside a card; [onCancel] runs on Esc and dismiss.
class _Host extends StatelessWidget {
  const _Host(
    this.opener, {
    required this.open,
    this.closing = false,
    this.busy = false,
    this.onConfirm,
    this.onCancel,
  });

  final FocusNode opener;
  final bool open;
  final bool closing;
  final bool busy;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => shellHost(
    Stack(
      children: <Widget>[
        Focus(focusNode: opener, child: const SizedBox(width: 10, height: 10)),
        if (open)
          Positioned.fill(
            child: GraphRefPopover(
              anchor: (card: const Rect.fromLTWH(40, 100, 300, 80), chip: null),
              width: GraphRefPopover.nameWidth,
              title: 'Rename',
              id: const ZsChangeId('srkvzmop'),
              command: '',
              confirmLabel: 'Rename',
              onConfirm: onConfirm ?? () {},
              busy: busy,
              onCancel: onCancel ?? () {},
              identifier: 'popover',
              closing: closing,
              children: const <Widget>[],
            ),
          ),
      ],
    ),
  );
}

void main() {
  setUpIconRegistry();

  testWidgets('Esc gives the focus back to what had it and cancels', (tester) async {
    final opener = FocusNode(debugLabel: 'opener');
    addTearDown(opener.dispose);
    var cancelled = 0;
    await _open(tester, opener, onCancel: () => cancelled++);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(cancelled, 1);
    expect(FocusManager.instance.primaryFocus, opener);
  });

  testWidgets('closing (a confirm) gives the focus back too, and so does leaving', (tester) async {
    final opener = FocusNode(debugLabel: 'opener');
    addTearDown(opener.dispose);
    await _open(tester, opener);
    await tester.pumpWidget(_Host(opener, open: true, closing: true));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, opener);

    await _open(tester, opener);
    await tester.pumpWidget(_Host(opener, open: false));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, opener);
  });

  testWidgets('VoiceOver can dismiss it, not while it closes', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final opener = FocusNode(debugLabel: 'opener');
    addTearDown(opener.dispose);
    var cancelled = 0;
    await _open(tester, opener, onCancel: () => cancelled++);
    tester.semantics.dismiss(find.semantics.byPredicate((node) => node.identifier == 'popover'));
    expect(cancelled, 1);
    await tester.pumpWidget(_Host(opener, open: true, closing: true));
    final SemanticsNode closingNode = tester.getSemantics(find.bySemanticsIdentifier('popover'));
    expect(closingNode.getSemanticsData().hasAction(SemanticsAction.dismiss), isFalse);
    handle.dispose();
  });

  testWidgets('busy: VoiceOver hears it at the button, and a press does nothing', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final opener = FocusNode(debugLabel: 'opener');
    addTearDown(opener.dispose);
    var confirmed = 0;
    final Finder button = find.bySemanticsIdentifier('popover-confirm');
    Future<void> show({required bool busy}) =>
        tester.pumpWidget(_Host(opener, open: true, busy: busy, onConfirm: () => confirmed++));
    await show(busy: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSemantics(button), isSemantics(label: 'Rename', value: 'busy'));
    await tester.tap(button);
    expect(confirmed, 0);
    await show(busy: false);
    expect(tester.getSemantics(button), isSemantics(label: 'Rename', value: ''));
    await tester.tap(button);
    expect(confirmed, 1);
    handle.dispose();
  });

  const overlay = Size(1200, 800);
  const popover = Size(320, 200);

  test('right of the card, 12 apart, its top 11 above the chip', () {
    expect(
      graphRefPopoverOffset(
        overlay: overlay,
        child: popover,
        card: const Rect.fromLTWH(100, 300, 280, 90),
        chip: const Rect.fromLTWH(360, 290, 20, 20),
      ),
      const Offset(392, 279),
    );
  });

  test('from the card menu (no chip) its top sits 11 above the card', () {
    expect(
      graphRefPopoverOffset(overlay: overlay, child: popover, card: const Rect.fromLTWH(100, 300, 280, 90)),
      const Offset(392, 289),
    );
  });

  test('a card whose right side lacks 320 + 12 + 8 puts it on the card\'s left', () {
    // A right side at 860: 860 + 12 + 320 + 8 = 1200 still fits; one pixel further does not.
    expect(
      graphRefPopoverOffset(overlay: overlay, child: popover, card: const Rect.fromLTWH(600, 300, 260, 90)).dx,
      872,
    );
    expect(
      graphRefPopoverOffset(overlay: overlay, child: popover, card: const Rect.fromLTWH(600, 300, 261, 90)).dx,
      600 - 12 - 320,
    );
  });

  test('kept 8 inside the overlay: a card filling the width, a chip at the top, a card at the bottom', () {
    expect(
      graphRefPopoverOffset(overlay: overlay, child: popover, card: const Rect.fromLTWH(0, 300, 1200, 90)).dx,
      8,
    );
    expect(
      graphRefPopoverOffset(
        overlay: overlay,
        child: popover,
        card: const Rect.fromLTWH(100, 2, 280, 90),
        chip: const Rect.fromLTWH(360, 4, 20, 20),
      ).dy,
      8,
    );
    expect(
      graphRefPopoverOffset(overlay: overlay, child: popover, card: const Rect.fromLTWH(100, 760, 280, 90)).dy,
      800 - 8 - 200,
    );
  });
}

/// Focuses [opener], then opens the popover over it.
Future<void> _open(WidgetTester tester, FocusNode opener, {VoidCallback? onCancel}) async {
  await tester.pumpWidget(_Host(opener, open: false));
  opener.requestFocus();
  await tester.pump();
  await tester.pumpWidget(_Host(opener, open: true, onCancel: onCancel));
  await tester.pump();
  await tester.pump(ZsMotion.full.durPop);
  expect(FocusManager.instance.primaryFocus, isNot(opener), reason: 'the popover took the focus');
}
