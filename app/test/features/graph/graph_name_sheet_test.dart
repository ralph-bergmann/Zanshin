// SPDX-License-Identifier: MIT

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_backwards_line.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart';
import 'package:zanshin/src/features/graph/graph_name_sheet.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();

  /// The rename popover of `fix`, starting on `fix-2`, [proposed] or not; what ↩ without typing confirms.
  Future<List<String>> confirmUntyped(WidgetTester tester, {required bool proposed}) async {
    useShellWindow(tester);
    final confirmed = <String>[];
    await tester.pumpWidget(
      shellHost(
        GraphNameSheet(
          request: GraphNameRequest(
            title: 'Rename fix',
            label: 'Name',
            confirm: 'Rename',
            action: (text, _) => GraphBookmarkRename('fix', text),
            initialText: 'fix-2',
            proposed: proposed,
          ),
          anchor: (card: const Rect.fromLTWH(200, 200, 240, 40), chip: null),
          id: null,
          onConfirm: confirmed.add,
          onCancel: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final TextEditingValue value = tester.widget<EditableText>(find.byType(EditableText)).controller.value;
    expect(value.selection, const TextSelection(baseOffset: 0, extentOffset: 5), reason: 'fully selected');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    return confirmed;
  }

  testWidgets('a proposed start text confirms as it stands', (tester) async {
    expect(await confirmUntyped(tester, proposed: true), <String>['fix-2']);
  });

  testWidgets('a start text that is the old name does not confirm unchanged', (tester) async {
    expect(await confirmUntyped(tester, proposed: false), isEmpty);
  });

  testWidgets('its own action lands while it closes: the line stays, and jj is asked nothing', (tester) async {
    useShellWindow(tester);
    final asked = <String>[];
    Future<bool?> backwards(String text) async {
      asked.add(text);
      return true;
    }

    Future<void> show(String operationId, {bool closing = false}) => tester.pumpWidget(
      shellHost(
        GraphNameSheet(
          request: GraphNameRequest(
            title: 'Move fix',
            label: 'Revision',
            confirm: 'Move',
            action: (text, _) => GraphBookmarkMove(const <String>['fix'], to: text),
            refName: false,
          ),
          initialText: '@-',
          anchor: (card: const Rect.fromLTWH(200, 200, 240, 40), chip: null),
          id: null,
          operationId: operationId,
          backwards: backwards,
          closing: closing,
          onConfirm: (_) {},
          onCancel: () {},
        ),
      ),
    );
    await show('op1');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(GraphBackwardsLine), findsOneWidget);
    await show('op2', closing: true);
    expect(find.byType(GraphBackwardsLine), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(asked, <String>['@-']);
  });
}
