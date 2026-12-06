// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:zanshin_ui/src/controls/zs_menu_anchor.dart';
import 'package:zanshin_ui/src/controls/zs_overlay_tap_group.dart';
import 'package:zanshin_ui/src/controls/zs_select.dart';
import 'package:zanshin_ui/src/controls/zs_text_field.dart';

import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

void main() {
  setUpIconRegistry();

  const surface = #surface;

  /// [child] in a surface that counts its outside taps in [outside]; inside its group when [grouped].
  Widget host(Widget child, {required bool grouped, required List<int> outside}) => zsHost(
    TapRegion(
      groupId: surface,
      onTapOutside: (_) => outside[0]++,
      child: grouped ? ZsOverlayTapGroup(groupId: surface, child: child) : child,
    ),
    overlay: true,
    icons: true,
  );

  for (final grouped in <bool>[false, true]) {
    final where = grouped ? 'inside it' : 'outside it without a group';

    testWidgets('a tap in a menu, and in its submenu, opened inside a surface is $where', (tester) async {
      final outside = <int>[0];
      final controller = ZsMenuController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        host(
          ZsMenuAnchor(
            controller: controller,
            entries: const <ZsMenuEntry>[
              ZsMenuItem(label: 'Copy'),
              ZsMenuItem(
                label: 'More',
                submenu: <ZsMenuEntry>[ZsMenuItem(label: 'Amend')],
              ),
            ],
            builder: (context, _) => const SizedBox(width: 40, height: 20),
          ),
          grouped: grouped,
          outside: outside,
        ),
      );
      controller.open();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(outside[0], grouped ? 0 : 1, reason: 'the menu');
      await tester.pump(const Duration(milliseconds: 300));

      outside[0] = 0;
      controller.open();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('More'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final int beforeSubmenu = outside[0];
      await tester.tap(find.text('Amend'));
      await tester.pump();
      expect(outside[0] - beforeSubmenu, grouped ? 0 : 1, reason: 'the submenu');
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('a tap in a select list opened inside a surface is $where', (tester) async {
      final outside = <int>[0];
      String? picked;
      await tester.pumpWidget(
        host(
          ZsSelect<String>(
            options: const <ZsSelectEntry<String>>[
              ZsSelectOption<String>(value: 'origin', label: 'origin'),
              ZsSelectOption<String>(value: 'upstream', label: 'upstream'),
            ],
            value: 'origin',
            onChanged: (value) => picked = value,
            label: 'Fetch from',
          ),
          grouped: grouped,
          outside: outside,
        ),
      );
      await tester.tap(find.byType(ZsSelect<String>));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('upstream').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(picked, 'upstream');
      expect(outside[0], grouped ? 0 : 1);
    });

    testWidgets(
      "a tap in a text field's context menu inside a surface is $where",
      (tester) async {
        final outside = <int>[0];
        final controller = ZsTextEditingController(text: 'feat');
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          host(
            SizedBox(width: 240, child: ZsTextField(controller: controller)),
            grouped: grouped,
            outside: outside,
          ),
        );
        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(find.byType(TextField)),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.up();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select all'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(outside[0], grouped ? 0 : 1);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }
}
