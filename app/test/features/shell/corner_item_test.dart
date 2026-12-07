// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';

void main() {
  setUpIconRegistry();
  setUp(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional);
  tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

  testWidgets('it has an island of its own, 12 from the left and the bottom edge, as wide as the rail', (tester) async {
    await _pump(tester);
    expect(_islandOf(tester, 'bell'), const Rect.fromLTRB(12, 900 - 12 - 52, 12 + 52, 900 - 12));
    final Rect rail = _islandOf(tester, 'bookmarks');
    expect(rail.topLeft, const Offset(12, 68));
    expect(rail.height, lessThan(200), reason: 'the bell is not in the rail');
  });

  testWidgets('without rail items it still shows', (tester) async {
    await _pump(tester, railItems: const <ShellRailItem>[]);
    expect(_islandOf(tester, 'bell').bottomLeft, const Offset(12, 900 - 12));
  });

  testWidgets('its button shows the badge in its tone, and VoiceOver reads the name and the number', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await _pump(tester, badge: 2);
    final ZsBadge badge = tester.widget<ZsBadge>(find.descendant(of: _button('bell'), matching: find.byType(ZsBadge)));
    expect(badge.count, 2);
    expect(badge.tone, ZsBadgeTone.error);
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('rail-bell')),
      isSemantics(label: 'Notifications, 2', isButton: true),
    );
    final Finder panels = find.bySemanticsLabel('Panels');
    expect(panels, findsOneWidget);
    expect(find.descendant(of: panels, matching: _button('bookmarks')), findsOneWidget);
    expect(
      find.descendant(of: panels, matching: _button('bell')),
      findsNothing,
      reason: 'it is no rail panel',
    );
    handle.dispose();
  });

  testWidgets('its callout is 320 wide, stands 12 above the bottom edge and points at the middle of the button', (
    tester,
  ) async {
    await _pump(tester);
    final TestGesture mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(_button('bell')));
    await _ms(tester, 90);
    await tester.pumpAndSettle();
    final Finder material = find.descendant(of: find.byType(RailPreview), matching: find.byType(ZsMenuMaterial));
    final Rect callout = tester.getRect(material);
    expect(callout.left, 76);
    expect(callout.width, 320);
    expect(callout.bottom, 900 - 12);
    expect(callout.top, greaterThan(700), reason: 'as high as its content');
    final double? fromBottom = tester.widget<ZsMenuMaterial>(material).arrowFromBottom;
    expect(callout.bottom - fromBottom!, tester.getCenter(_button('bell')).dy);
  });

  testWidgets('a callout higher than the window stays inside it', (tester) async {
    await _pump(tester, preview: const SingleChildScrollView(child: SizedBox(height: 2000)));
    final TestGesture mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(_button('bell')));
    await _ms(tester, 90);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(RailPreview)), const Rect.fromLTRB(76, 12, 76 + 320, 900 - 12));
  });

  testWidgets('an open callout follows its item, and its exit shows the item as it is now', (tester) async {
    final _Rig rig = await _pump(tester, preview: const Text('one message'));
    final TestGesture mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(_button('bell')));
    await _ms(tester, 90);
    await tester.pumpAndSettle();
    await tester.pumpWidget(rig.shell(preview: const Text('two messages')));
    expect(find.text('two messages'), findsOneWidget);
    await mouse.moveTo(const Offset(700, 500));
    await _ms(tester, 201);
    await tester.pumpWidget(rig.shell(preview: const Text('three messages')));
    await _ms(tester, 20);
    expect(find.text('three messages'), findsOneWidget, reason: 'the exit plays on over a rebuild');
    await tester.pumpAndSettle();
    expect(find.byType(RailPreview), findsNothing);
  });

  testWidgets('a click pins it where the rail panels show; a pinned panel gives way to it, and the other way round', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester);
    await tester.tap(_button('bookmarks'));
    await tester.pumpAndSettle();
    final Finder panel = find.byType(PinnedPanel);
    final Rect place = tester.getRect(panel);
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    expect(tester.getRect(panel), place);
    expect(find.text('The messages'), findsOneWidget);
    expect(find.text('The bookmark list'), findsNothing);
    expect(tester.widget<ZsIconButton>(_button('bell')).active, isTrue);
    expect(tester.widget<ZsIconButton>(_button('bookmarks')).active, isFalse);
    await tester.tap(_button('bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('The messages'), findsNothing);
    expect(find.text('The bookmark list'), findsOneWidget);
    expect(rig.controller.pinnedId, 'bookmarks');
  });

  testWidgets("the panel's header shows the item's action before the close button", (tester) async {
    var cleared = 0;
    await _pump(
      tester,
      panelAction: GestureDetector(onTap: () => cleared++, child: const Text('Clear')),
    );
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    final Finder action = find.text('Clear');
    final Finder close = _iconButton('panel-close');
    expect(tester.getRect(action).right, lessThanOrEqualTo(tester.getRect(close).left));
    expect(tester.getCenter(action).dy, closeTo(tester.getCenter(close).dy, 1));
    await tester.tap(action);
    expect(cleared, 1);
  });

  testWidgets('Tab reaches it right after the rail; Space and Enter pin and unpin it', (tester) async {
    // This button lies between the rail and the bell in reading order.
    final _Rig rig = await _pump(
      tester,
      graph: Center(
        child: ZsIconButton(icon: ZI.close, label: 'Other', identifier: 'other', onPressed: () {}),
      ),
    );
    await tester.pumpAndSettle();
    for (final id in <String>['bookmarks', 'undo', 'bell']) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_focused(), 'rail-$id');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(rig.controller.pinnedId, 'bell');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(rig.controller.pinnedId, isNull);
  });

  testWidgets('Esc closes it pinned and as the flyout, where the pin stays; a pinned rail panel ignores Esc', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester);
    final ShellController controller = rig.controller;
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.pinnedId, isNull);
    expect(find.byType(PinnedPanel), findsNothing);

    await tester.tap(_button('bookmarks'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.pinnedId, 'bookmarks');

    useShellWindow(tester, const Size(620, 900));
    await tester.pumpAndSettle();
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    expect(controller.flyoutOpen, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.flyoutOpen, isFalse);
    expect(controller.pinnedId, 'bell');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.pinnedId, 'bell', reason: 'nothing of it shows, so there is nothing to close');
  });

  testWidgets('a click on it keeps the flyout rules; a press between it and the rail reaches the graph and closes it', (
    tester,
  ) async {
    final _Rig rig = await _pump(tester, size: const Size(620, 900));
    final ShellController controller = rig.controller;
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    expect(controller.flyoutOpen, isTrue);
    await tester.tapAt(const Offset(38, 500));
    await tester.pumpAndSettle();
    expect(rig.presses, 1);
    expect(controller.flyoutOpen, isFalse);
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    expect(controller.flyoutOpen, isTrue);
    await tester.tap(_button('bell'));
    await tester.pumpAndSettle();
    expect(controller.pinnedId, isNull, reason: 'its own press is no press outside the flyout');
  });

  testWidgets('it steps aside with the rail while the graph scrolls', (tester) async {
    final _Rig rig = await _pump(tester);
    rig.controller.reportUserScroll(40);
    await tester.pump();
    await _ms(tester, 180);
    final double rail = _islandOf(tester, 'bookmarks').left;
    expect(rail, closeTo(12 - 8, .01));
    expect(_islandOf(tester, 'bell').left, rail);
    expect(ZsFade.of(tester.element(_button('bell'))), 0);
    await tester.pumpAndSettle();
  });
}

class _Rig {
  final controller = ShellController();
  var presses = 0;

  Widget shell({
    List<ShellRailItem> railItems = demoRailItems,
    int badge = 0,
    Widget preview = const Text('The newest messages'),
    Widget? panelAction,
    Widget? graph,
  }) => shellHost(
    FloatingShell(
      controller: controller,
      railItems: railItems,
      cornerItem: ShellRailItem(
        id: 'bell',
        label: 'Notifications',
        icon: ZI.bell,
        badge: badge,
        badgeTone: ZsBadgeTone.error,
        preview: preview,
        panel: const Text('The messages'),
        panelAction: panelAction,
      ),
      graph: Listener(behavior: HitTestBehavior.opaque, onPointerDown: (_) => presses++, child: graph),
    ),
  );
}

Future<_Rig> _pump(
  WidgetTester tester, {
  Size size = shellWindow,
  List<ShellRailItem> railItems = demoRailItems,
  int badge = 0,
  Widget preview = const Text('The newest messages'),
  Widget? panelAction,
  Widget? graph,
}) async {
  useShellWindow(tester, size);
  final rig = _Rig();
  addTearDown(rig.controller.dispose);
  await tester.pumpWidget(
    rig.shell(railItems: railItems, badge: badge, preview: preview, panelAction: panelAction, graph: graph),
  );
  return rig;
}

Finder _iconButton(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsIconButton && widget.identifier == identifier);

Finder _button(String id) => _iconButton('rail-$id');

/// The island around rail button [id].
Rect _islandOf(WidgetTester tester, String id) =>
    tester.getRect(find.ancestor(of: _button(id), matching: find.byType(ZsIsland)));

/// The identifier of the focused icon button.
String? _focused() =>
    FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<ZsIconButton>()?.identifier;

Future<void> _ms(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

/// A mouse resting in the empty middle of the window.
Future<TestGesture> _mouse(WidgetTester tester) async {
  final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(700, 500));
  addTearDown(mouse.removePointer);
  await tester.pump();
  return mouse;
}
