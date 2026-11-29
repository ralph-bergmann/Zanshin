// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_option_link.dart';
import 'package:zanshin_ui/src/controls/zs_option_row.dart';
import 'package:zanshin_ui/src/controls/zs_popover.dart';
import 'package:zanshin_ui/src/controls/zs_popover_header.dart';
import 'package:zanshin_ui/src/controls/zs_popover_separator.dart';
import 'package:zanshin_ui/src/controls/zs_switch.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_type.dart';
import 'package:zanshin_ui/src/materials/zs_menu_material.dart';

import '../helpers/controls.dart';
import '../helpers/zs_host.dart';

void main() {
  useMacFocus();
  const ZsColors c = ZsColors.night;

  testWidgets('the menu material, 340 wide, padding 6 8 10; the header caps in --text-dim; rows 36 high', (
    tester,
  ) async {
    await tester.pumpWidget(_popover());
    await tester.pumpAndSettle();
    final Finder material = find.byType(ZsMenuMaterial);
    expect(tester.getSize(material).width, 340);
    expect(tester.widget<ZsMenuMaterial>(material).padding, const EdgeInsets.fromLTRB(8, 6, 8, 10));
    final Text header = tester.widget<Text>(find.text(ZsType.caps('View')));
    expect(header.style?.color, c.textDim);
    expect(tester.getSize(find.byType(ZsOptionRow)).height, 36);
    expect(tester.getSize(find.byType(ZsOptionLink)).height, 36);
  });

  testWidgets('at comfy density the option rows are 42 high (Story 11.20)', (tester) async {
    await tester.pumpWidget(_popover(appearance: const ZsAppearance(density: ZsDensity.comfy)));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ZsOptionRow)).height, 42);
    expect(tester.getSize(find.byType(ZsOptionLink)).height, 42);
  });

  testWidgets('the option link: hover --fl-hover with --text; its faint shortcut steps up a rung', (tester) async {
    var opened = 0;
    await tester.pumpWidget(_popover(onSettings: () => opened++));
    await tester.pumpAndSettle();
    final Finder settings = find.text('Settings…');
    final Finder shortcut = find.text('⌘,');
    final Text settingsAtRest = tester.widget<Text>(settings);
    expect(settingsAtRest.style?.color, c.textDim);
    final Text shortcutAtRest = tester.widget<Text>(shortcut);
    expect(shortcutAtRest.style?.color, c.textFaint);
    final Finder link = find.byType(ZsOptionLink);
    await hover(tester, link);
    await tester.pumpAndSettle();
    expect(link, paints..something(rrectOf(color: c.flHover)));
    expect(tester.widget<Text>(find.text('More options')).style?.color, c.text);
    final Text settingsHovered = tester.widget<Text>(settings);
    expect(settingsHovered.style?.color, c.textDim);
    final Text shortcutHovered = tester.widget<Text>(shortcut);
    expect(shortcutHovered.style?.color, c.textDim, reason: 'faint steps up to dim');
    await tester.tap(link);
    expect(opened, 1);
  });

  testWidgets('VoiceOver: named by its header', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_popover());
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.bySemanticsIdentifier('popover')), isSemantics(label: 'View'));
    handle.dispose();
  });
}

Widget _popover({VoidCallback? onSettings, ZsAppearance appearance = const ZsAppearance()}) => zsHost(
  appearance: appearance,
  ZsPopover(
    label: 'View',
    identifier: 'popover',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ZsPopoverHeader('View'),
        ZsOptionRow(
          label: 'Show elided',
          child: ZsSwitch(value: true, onChanged: (_) {}, label: 'Show elided'),
        ),
        const ZsPopoverSeparator(),
        ZsOptionLink(label: 'More options', action: 'Settings…', shortcut: '⌘,', onPressed: onSettings),
      ],
    ),
  ),
);
