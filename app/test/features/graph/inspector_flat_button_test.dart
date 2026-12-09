// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/inspector_flat_button.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();

  Future<void> focusFlat(WidgetTester tester, {bool? checked}) async {
    await tester.pumpWidget(
      shellHost(
        Center(
          child: InspectorFlatButton(
            identifier: 'flat',
            label: 'Viewed',
            checked: checked,
            onPressed: () => _presses.add(checked),
            builder: (_) => const Text('Viewed'),
          ),
        ),
      ),
    );
    Focus.of(tester.element(find.text('Viewed'))).requestFocus();
    await tester.pump();
  }

  setUp(_presses.clear);

  testWidgets('as a checkbox: Space runs it, ↩ leaves it to the default button', (tester) async {
    await focusFlat(tester, checked: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    expect(_presses, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(_presses, <bool?>[true]);
  });

  testWidgets('as a button: ↩ and Space run it', (tester) async {
    await focusFlat(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(_presses, <bool?>[null, null]);
  });
}

/// The `checked` value of every press, in order.
final _presses = <bool?>[];
