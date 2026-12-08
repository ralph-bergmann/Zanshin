// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_out_of_date_notice.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

const _message = 'Input/output error (os error 5) about ["/r/.jj/repo/op_heads/heads"]';

void main() {
  setUpIconRegistry();

  testWidgets("the sentence with the watcher's message in its tooltip; a quiet Reload with ⌘R runs the Reload", (
    tester,
  ) async {
    var reloads = 0;
    await _pump(tester, GraphOutOfDateNotice(message: _message, onReload: () => reloads++));
    expect(find.text('The graph may be out of date'), findsOneWidget);
    expect(find.text('·'), findsOneWidget);
    expect(find.text('live updates missed a change'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is ZsTooltip && w.message == _message), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is ZsTooltip &&
            w.message ==
                'Reads the project and the graph again and asks the remotes what changed there. Downloads nothing.' &&
            w.shortcut == '⌘R',
      ),
      findsOneWidget,
    );
    final Finder mark = find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.conflict);
    expect(tester.widget<ZanshinIcon>(mark).color, ZsColors.of(tester.element(mark)).warn, reason: 'the warn mark');
    final ZsButton button = tester.widget<ZsButton>(find.byType(ZsButton));
    expect(
      (button.icon, button.size, button.iconOnly, button.variant),
      (ZI.reload, ZsButtonSize.md, false, ZsButtonVariant.quiet),
    );
    expect(tester.getSize(find.byType(ZsGlass)).height, 44);
    await tester.tap(find.bySemanticsIdentifier('graph-out-of-date.reload'));
    expect(reloads, 1);
  });

  testWidgets('busy: the button shows busy and ignores presses', (tester) async {
    var reloads = 0;
    await _pump(tester, GraphOutOfDateNotice(message: _message, onReload: () => reloads++, busy: true));
    expect(tester.widget<ZsButton>(find.byType(ZsButton)).busy, isTrue);
    await tester.tap(find.text('Reload'));
    expect(reloads, 0);
  });

  testWidgets("a live region labelled with the sentence and the watcher's message; the button a focusable", (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester, GraphOutOfDateNotice(message: _message, onReload: () {}));
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('graph-out-of-date')),
      isSemantics(isLiveRegion: true, label: 'The graph may be out of date · live updates missed a change. $_message'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Reload')),
      isSemantics(isFocusable: true, isButton: true),
    );
    semantics.dispose();
  });
}

Future<void> _pump(WidgetTester tester, GraphOutOfDateNotice notice) async {
  useShellWindow(tester);
  await tester.pumpWidget(shellHost(Align(alignment: Alignment.topCenter, child: notice)));
}
