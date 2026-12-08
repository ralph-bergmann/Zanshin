// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Presses Tab ([back]: ⇧Tab); no frame follows.
Future<void> pressTab(WidgetTester tester, {bool back = false}) async {
  if (back) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  }
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  if (back) {
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  }
}

/// Presses Tab ([back]: ⇧Tab) [presses] times and returns the identifier of the focused control after each press. Two
/// frames follow a press: a list row shows its buttons in the first, and ⇧Tab moves on to them after it. ⇧Tab into a long
/// list that is not at its end can take more: use [pressTab] and `pumpAndSettle` there.
Future<List<String?>> tabWalk(WidgetTester tester, int presses, {bool back = false}) async {
  final stops = <String?>[];
  for (var i = 0; i < presses; i++) {
    await pressTab(tester, back: back);
    await tester.pump();
    await tester.pump();
    stops.add(focusedIdentifier());
  }
  return stops;
}

/// Presses Tab ([back]: ⇧Tab) until the control [identifier] has the focus.
Future<void> tabTo(WidgetTester tester, String identifier, {bool back = false}) async {
  for (var i = 0; i < 60 && focusedIdentifier() != identifier; i++) {
    await tabWalk(tester, 1, back: back);
  }
  expect(focusedIdentifier(), identifier);
}

/// Presses Tab until [first] has the focus, walks on to [stops]' last one and back with ⇧Tab, and expects [first] and
/// [stops] in this order, and in the opposite one on the way back.
Future<void> expectTabWalk(WidgetTester tester, String first, List<String?> stops) async {
  await tabTo(tester, first);
  expect(await tabWalk(tester, stops.length), stops);
  expect(await tabWalk(tester, stops.length, back: true), <String?>[...stops.reversed.skip(1), first], reason: '⇧Tab');
}

/// The identifier of the focused control: a list row's own, which lies below its focus, else the nearest one around the
/// focus (a tooltip around a button is a control without a name). Null while the focus is on no Tab stop, as on the
/// shell's own focus around every row.
String? focusedIdentifier() {
  final FocusNode? node = FocusManager.instance.primaryFocus;
  if (node == null || node.skipTraversal) {
    return null;
  }
  final focused = node.context as Element?;
  String? identifier;
  void findRow(Element element) {
    final String? id = _identifierOf(element.widget);
    if (id != null && _row.hasMatch(id)) {
      identifier ??= id;
    }
    if (identifier == null) {
      element.visitChildren(findRow);
    }
  }

  focused?.visitChildren(findRow);
  if (identifier == null) {
    focused?.visitAncestorElements((element) => (identifier = _identifierOf(element.widget)) == null);
  }
  return identifier;
}

final _row = RegExp(r'-row-\d+$');

String? _identifierOf(Widget widget) => switch (widget) {
  final Semantics semantics => semantics.properties.identifier,
  final ZsControl control => control.identifier,
  _ => null,
};
