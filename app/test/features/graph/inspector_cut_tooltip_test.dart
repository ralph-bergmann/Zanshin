// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/inspector_cut_tooltip.dart';
import 'package:zanshin_ui/zanshin_ui.dart' show ZsTooltip;

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

const _label = 'a label far too long for a narrow list';

void main() {
  setUpIconRegistry();

  testWidgets('no tooltip while the label fits; the cut label gets one, and the row keeps its State and focus', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    final Finder tooltip = find.byType(ZsTooltip);
    final Finder focus = find.byWidgetPredicate((w) => w is Focus && w.focusNode == node);

    await _pumpRow(tester, 600, node);
    expect(tooltip, findsNothing, reason: 'the whole label shows');
    node.requestFocus();
    await tester.pump();
    final State<StatefulWidget> before = tester.state(focus);

    await _pumpRow(tester, 60, node);
    expect(tooltip, findsOneWidget, reason: 'cut: the tooltip wraps the row');
    expect(tester.state(focus), same(before), reason: 'the row moved into the tooltip, it was not rebuilt');
    expect(node.hasFocus, isTrue);

    await _pumpRow(tester, 600, node);
    expect(tooltip, findsNothing, reason: 'fits again');
    expect(tester.state(focus), same(before));
    expect(node.hasFocus, isTrue);
  });
}

/// Pumps the cut tooltip around a focusable row [width] wide, the label inside the probe, then lets the probe's
/// report after the frame rebuild the row.
Future<void> _pumpRow(WidgetTester tester, double width, FocusNode node) async {
  await tester.pumpWidget(
    shellHost(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: InspectorCutTooltip(
            message: _label,
            builder: (context, probe) => Focus(
              focusNode: node,
              child: probe(const Text(_label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis)),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}
