// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_hover_press_builder.dart';

import '../helpers/controls.dart';

/// A row named [name] reading its hover and press, in the centre of the surface.
Widget _row(String name) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: ZsHoverPressBuilder(
      key: ValueKey<String>(name),
      builder: (context, {required hovered, required pressed}) => SizedBox(
        width: 120,
        height: 20,
        child: Text('$name ${hovered ? 'hover' : 'rest'} ${pressed ? 'down' : 'up'}'),
      ),
    ),
  ),
);

void main() {
  testWidgets('hover and the primary press reach the builder', (tester) async {
    final Finder rest = find.text('a rest up');
    final Finder hovered = find.text('a hover up');
    await tester.pumpWidget(_row('a'));
    expect(rest, findsOneWidget);
    final Finder row = find.byType(ZsHoverPressBuilder);
    final TestGesture mouse = await hover(tester, row);
    expect(hovered, findsOneWidget);
    await mouse.down(tester.getCenter(row));
    await tester.pump();
    expect(find.text('a hover down'), findsOneWidget);
    await mouse.up();
    await tester.pump();
    expect(hovered, findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(rest, findsOneWidget);
  });

  testWidgets('a row that takes the place of a hovered, pressed one starts at rest', (tester) async {
    await tester.pumpWidget(_row('a'));
    final Finder row = find.byType(ZsHoverPressBuilder);
    final TestGesture mouse = await hover(tester, row);
    await mouse.down(tester.getCenter(row));
    await tester.pump();
    expect(find.text('a hover down'), findsOneWidget);
    await tester.pumpWidget(_row('b'));
    expect(find.text('b rest up'), findsOneWidget);
    // The release reaches the gone row's listener; the new row never saw the press and hovers on its own enter.
    await mouse.up();
    await tester.pump();
    expect(find.text('b hover up'), findsOneWidget);
  });
}
