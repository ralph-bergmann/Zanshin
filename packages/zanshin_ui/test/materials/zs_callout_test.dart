// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/materials/zs_callout.dart';
import 'package:zanshin_ui/src/materials/zs_menu_material.dart';

import '../helpers/zs_host.dart';

void main() {
  testWidgets('the callout is its body on the menu material, with the arrow unless arrow is false', (tester) async {
    await tester.pumpWidget(zsHost(const ZsCallout(child: Text('body'))));
    expect(find.descendant(of: find.byType(ZsMenuMaterial), matching: find.text('body')), findsOneWidget);
    expect(tester.widget<ZsMenuMaterial>(find.byType(ZsMenuMaterial)).arrow, isTrue, reason: "the DS's default");

    await tester.pumpWidget(zsHost(const ZsCallout(arrow: false, child: Text('body'))));
    expect(tester.widget<ZsMenuMaterial>(find.byType(ZsMenuMaterial)).arrow, isFalse, reason: 'inline: no arrow');
  });
}
