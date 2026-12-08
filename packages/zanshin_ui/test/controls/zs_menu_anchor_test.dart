// SPDX-License-Identifier: MIT

import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_button.dart';
import 'package:zanshin_ui/src/controls/zs_confirm_dialog.dart';
import 'package:zanshin_ui/src/controls/zs_menu_anchor.dart';
import 'package:zanshin_ui/src/controls/zs_menu_panel.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip.dart';
import 'package:zanshin_ui/src/controls/zs_tooltip_bubble.dart';
import 'package:zanshin_ui/src/design/zs_appearance.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_motion.dart';
import 'package:zanshin_ui/src/design/zs_type.dart';
import 'package:zanshin_ui/src/icons/zanshin_icon.dart';
import 'package:zanshin_ui/src/materials/zs_menu_material.dart';

import '../helpers/controls.dart';
import '../helpers/icon_registry.dart';
import '../helpers/zs_host.dart';

const ZsMotion _m = ZsMotion.full;

void main() {
  setUpIconRegistry();
  useMacFocus();

  late FocusNode button;
  late ZsMenuController menu;
  late SemanticsHandle handle;
  setUp(() {
    button = FocusNode(debugLabel: 'opener');
    menu = ZsMenuController();
  });
  tearDown(() {
    button.dispose();
    menu.dispose();
  });

  testWidgets('wrap wraps the built row (Story 10.10); the row still activates', (tester) async {
    var ran = 0;
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: <ZsMenuEntry>[
          ZsMenuItem(
            label: 'main',
            onSelected: () => ran++,
            wrap: (row) => KeyedSubtree(key: const ValueKey<String>('wrapped'), child: row),
          ),
        ],
      ),
    );
    await _openByKey(tester, button);
    expect(find.descendant(of: find.byKey(const ValueKey<String>('wrapped')), matching: find.text('main')), findsOne);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(ran, 1);
  });

  testWidgets('a row is 28 high plus the density step (Story 11.20)', (tester) async {
    for (final (ZsDensity density, double height) in const <(ZsDensity, double)>[
      (ZsDensity.compact, 28),
      (ZsDensity.balanced, 31),
      (ZsDensity.comfy, 34),
    ]) {
      await tester.pumpWidget(
        _host(
          button: button,
          controller: menu,
          appearance: ZsAppearance(density: density),
        ),
      );
      await _openByKey(tester, button);
      final Finder row = find.ancestor(of: find.text('Copy id'), matching: find.byType(SizedBox)).first;
      expect(tester.getSize(row).height, height, reason: density.name);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('under a window zoom the safe triangle is the submenu as drawn (Story 11.20)', (tester) async {
    // A zoomed window scales everything below its root; the triangle must use the submenu's transformed rect.
    handle = tester.ensureSemantics();
    await tester.pumpWidget(
      Transform.scale(
        scale: 1.25,
        alignment: Alignment.topLeft,
        child: _host(button: button, controller: menu, alignment: Alignment.topLeft),
      ),
    );
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    final Offset last = tester.getCenter(find.text('More'));
    final Rect commit = tester.getRect(find.bySemanticsLabel('Commit'));
    final Offset point = _inTriangle(tester, last, .15, .1, .75);
    expect(commit.contains(point), isTrue, reason: 'the way to the submenu crosses Commit');
    await mouse.moveTo(point);
    await tester.pump();
    expect(_highlighted(tester, 'Commit'), isFalse);
    expect(_highlighted(tester, 'More'), isTrue);
    handle.dispose();
  });

  testWidgets('↑ ↓ move and wrap, skipping disabled rows; Home End', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    expect(find.text('New change'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_highlighted(tester, 'New change, jj new'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_highlighted(tester, 'Compare'), isTrue, reason: 'Cut is disabled');
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(_highlighted(tester, 'Commit'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_highlighted(tester, 'New change, jj new'), isTrue, reason: 'wrapping');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_highlighted(tester, 'Commit'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(_highlighted(tester, 'New change, jj new'), isTrue);
    handle.dispose();
  });

  testWidgets('typeahead: "co" within --dur-typeahead; a late "c" searches on from the next row', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.pump();
    expect(_highlighted(tester, 'Copy id'), isTrue);
    await tester.pump(_m.durTypeahead);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.pump();
    expect(_highlighted(tester, 'Compare'), isTrue, reason: 'Cut is disabled and skipped');
    await tester.pump(_m.durTypeahead);
    handle.dispose();
  });

  testWidgets('typeahead ignores a letter held with ⌘, ⌃ or ⌥, which reaches the app; W and ⇧W still jump', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    final reached = <String>[];
    final entries = <ZsMenuEntry>[
      const ZsMenuItem(label: 'New change'),
      const ZsMenuItem(label: 'Copy id'),
      const ZsMenuItem(label: 'Write…'),
    ];
    await tester.pumpWidget(
      CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () => reached.add('⌘W'),
          const SingleActivator(LogicalKeyboardKey.keyW, control: true): () => reached.add('⌃W'),
          const SingleActivator(LogicalKeyboardKey.keyW, alt: true): () => reached.add('⌥W'),
        },
        child: _host(button: button, controller: menu, entries: entries),
      ),
    );
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_highlighted(tester, 'New change'), isTrue);
    // The characters macOS reports with the modifier held: ⌘W "w", ⌃W the control character, ⌥W "∑".
    for (final (LogicalKeyboardKey modifier, String character) in <(LogicalKeyboardKey, String)>[
      (LogicalKeyboardKey.metaLeft, 'w'),
      (LogicalKeyboardKey.controlLeft, '\u0017'),
      (LogicalKeyboardKey.altLeft, '∑'),
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW, character: character);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
      expect(_highlighted(tester, 'New change'), isTrue, reason: '${modifier.keyLabel}W moves nothing');
    }
    expect(reached, <String>['⌘W', '⌃W', '⌥W'], reason: 'the menu leaves the keys to the app');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW, character: 'w');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    await tester.pump();
    expect(_highlighted(tester, 'Write…'), isTrue, reason: 'W alone jumps');
    await tester.pump(_m.durTypeahead);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW, character: 'W');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(_highlighted(tester, 'Write…'), isTrue, reason: '⇧W jumps too');
    await tester.pump(_m.durTypeahead);
    handle.dispose();
  });

  testWidgets('a key move scrolls the highlighted row of a tall menu fully into view; ↩ activates it', (tester) async {
    handle = tester.ensureSemantics();
    final activated = <int>[];
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        alignment: Alignment.topCenter,
        entries: <ZsMenuEntry>[
          for (var i = 0; i < 40; i++) ZsMenuItem(label: 'Item $i', onSelected: () => activated.add(i)),
        ],
      ),
    );
    await _openByKey(tester, button);
    for (final (LogicalKeyboardKey key, String row) in <(LogicalKeyboardKey, String)>[
      (LogicalKeyboardKey.end, 'Item 39'),
      (LogicalKeyboardKey.home, 'Item 0'),
      (LogicalKeyboardKey.arrowUp, 'Item 39'),
      (LogicalKeyboardKey.arrowDown, 'Item 0'),
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      await tester.pump();
      expect(_rowFullyVisible(tester, row), isTrue, reason: '$key to $row');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(activated, <int>[39]);
    handle.dispose();
  });

  for (final (String name, List<LogicalKeyboardKey> keys, String moved) in <(String, List<LogicalKeyboardKey>, String)>[
    ('End', <LogicalKeyboardKey>[LogicalKeyboardKey.end], 'Item 39'),
    ('↑', <LogicalKeyboardKey>[LogicalKeyboardKey.home, LogicalKeyboardKey.arrowUp], 'Item 39'),
    ('typeahead', <LogicalKeyboardKey>[LogicalKeyboardKey.keyZ], 'Zoom'),
  ]) {
    testWidgets(
      '$name scrolls the rows under a resting pointer: the highlight stays on its row until the pointer moves, '
      'in the row under it or to another one',
      (tester) async {
        handle = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            button: button,
            controller: menu,
            alignment: Alignment.topCenter,
            entries: <ZsMenuEntry>[
              for (var i = 0; i < 39; i++) ZsMenuItem(label: 'Item $i'),
              ZsMenuItem(label: moved),
            ],
          ),
        );
        await _openByKey(tester, button);
        final TestGesture mouse = await hover(tester, find.text('Item 3'));
        await tester.pump();
        expect(_highlighted(tester, 'Item 3'), isTrue);
        final Offset at = tester.getCenter(find.text('Item 3'));

        Future<void> press() async {
          for (final key in keys) {
            await tester.sendKeyEvent(key);
          }
          await _pumpScroll(tester);
          await tester.pump(_m.durTypeahead);
        }

        await press();
        expect(_rowFullyVisible(tester, moved), isTrue);
        expect(_highlighted(tester, moved), isTrue, reason: 'the pointer rests');

        // 2 right: the row under the pointer gets no new enter event.
        final String row = _itemUnder(tester, at);
        expect(row, isNot('Item 3'), reason: 'the list scrolled');
        await mouse.moveTo(at + const Offset(2, 0));
        await tester.pump();
        expect(_highlighted(tester, row), isTrue, reason: 'the pointer moved in its row');
        expect(_highlighted(tester, moved), isFalse);

        await press();
        expect(_highlighted(tester, moved), isTrue);
        final Offset next = at + const Offset(2, 29);
        await mouse.moveTo(next);
        await tester.pump();
        expect(_highlighted(tester, _itemUnder(tester, next)), isTrue, reason: 'the pointer moved to another row');
        handle.dispose();
      },
    );
  }

  for (final trackpad in <bool>[false, true]) {
    testWidgets(
      'after End a ${trackpad ? 'trackpad' : 'wheel'} scroll does nothing until the resting pointer moves, as in a native '
      'menu',
      (tester) async {
        handle = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            button: button,
            controller: menu,
            alignment: Alignment.topCenter,
            entries: <ZsMenuEntry>[for (var i = 0; i < 40; i++) ZsMenuItem(label: 'Item $i')],
          ),
        );
        await _openByKey(tester, button);
        final TestGesture mouse = await hover(tester, find.text('Item 3'));
        final Offset at = tester.getCenter(find.text('Item 3'));

        Future<void> scrollUp() async {
          if (trackpad) {
            final TestGesture pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
            await pad.panZoomStart(at);
            await pad.panZoomUpdate(at, pan: const Offset(0, 300));
            await pad.panZoomEnd();
          } else {
            await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: const Offset(0, -300)));
          }
          await _pumpScroll(tester);
        }

        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await _pumpScroll(tester);
        final String resting = _itemUnder(tester, at);
        await scrollUp();
        expect(_itemUnder(tester, at), resting, reason: 'the list stays where it is');
        expect(_highlighted(tester, 'Item 39'), isTrue);

        await mouse.moveBy(const Offset(1, 0));
        await tester.pump();
        expect(_highlighted(tester, resting), isTrue, reason: 'the pointer moved');
        await scrollUp();
        final String row = _itemUnder(tester, at);
        expect(row, isNot(resting), reason: 'the list scrolls again');
        expect(_highlighted(tester, row), isTrue);
        handle.dispose();
      },
    );
  }

  testWidgets('a key move stops a list that still rolls after a trackpad fling, so its row stays in view', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        alignment: Alignment.topCenter,
        entries: <ZsMenuEntry>[for (var i = 0; i < 200; i++) ZsMenuItem(label: 'Item $i')],
      ),
    );
    await _openByKey(tester, button);
    await hover(tester, find.text('Item 3'));
    final Offset at = tester.getCenter(find.text('Item 3'));
    await tester.trackpadFling(find.text('Item 3'), const Offset(0, -200), 2000);
    await tester.pump(const Duration(milliseconds: 50));
    final String before = _itemUnder(tester, at);
    await tester.pump(const Duration(milliseconds: 50));
    expect(_itemUnder(tester, at), isNot(before), reason: 'the list rolls');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _pumpScroll(tester);
    final String stopped = _itemUnder(tester, at);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    expect(_itemUnder(tester, at), stopped);
    handle.dispose();
  });

  testWidgets('End keeps the highlight on the last row where the mouse rested on a header before the menu opened', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        alignment: Alignment.topCenter,
        entries: <ZsMenuEntry>[
          for (var i = 0; i < 3; i++) ZsMenuItem(label: 'Item $i'),
          const ZsMenuHeader('Show'),
          for (var i = 3; i < 40; i++) ZsMenuItem(label: 'Item $i'),
        ],
      ),
    );
    await _openByKey(tester, button);
    final Finder header = find.text('SHOW');
    final Offset at = tester.getCenter(header);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await hover(tester, find.text('Actions'), at: at);

    await _openByKey(tester, button);
    expect(tester.getCenter(header), at);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await _pumpScroll(tester);
    expect(_itemUnder(tester, at), isNot('Item 39'), reason: 'another row is under the mouse now');
    expect(_highlighted(tester, 'Item 39'), isTrue);
    handle.dispose();
  });

  for (final (String name, LogicalKeyboardKey key, String moved) in <(String, LogicalKeyboardKey, String)>[
    ('↑', LogicalKeyboardKey.arrowUp, 'Compare'),
    ('↓', LogicalKeyboardKey.arrowDown, 'Commit'),
    ('Home', LogicalKeyboardKey.home, 'New change, jj new'),
    ('End', LogicalKeyboardKey.end, 'Commit'),
    ('typeahead', LogicalKeyboardKey.keyN, 'New change, jj new'),
  ]) {
    testWidgets('$name closes the open submenu and ends the wait of a pointer that aims at it', (tester) async {
      handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(button: button, controller: menu, alignment: Alignment.topLeft));
      final TestGesture mouse = await _openSubmenuByPointer(tester);
      final Offset point = _inTriangle(tester, tester.getCenter(find.text('More')), .3, .1, .6);
      expect(tester.getRect(find.bySemanticsLabel('Commit')).contains(point), isTrue);
      await mouse.moveTo(point);
      await tester.pump();
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(find.text('Change id'), findsNothing);
      expect(_highlighted(tester, moved), isTrue);
      await tester.pump(_m.delaySubmenuOut);
      await tester.pump();
      expect(_highlighted(tester, moved), isTrue, reason: 'the row the pointer crossed does not take it');
      await tester.pump(_m.durTypeahead);
      handle.dispose();
    });

    testWidgets('$name ends the wait for the submenu of the row under the pointer', (tester) async {
      handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(button: button, controller: menu));
      await _openByKey(tester, button);
      await hover(tester, find.text('More'));
      await tester.sendKeyEvent(key);
      await tester.pump(_m.delaySubmenu);
      await tester.pump();
      expect(find.text('Change id'), findsNothing);
      expect(_highlighted(tester, moved), isTrue);
      await tester.pump(_m.durTypeahead);
      handle.dispose();
    });
  }

  testWidgets('a key moves the highlight off the row under the pointer without a scroll; a move in that row takes it '
      'back', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    final TestGesture mouse = await hover(tester, find.text('Copy id'));
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(_highlighted(tester, 'Commit'), isTrue);
    await mouse.moveBy(const Offset(1, 0));
    await tester.pump();
    expect(_highlighted(tester, 'Copy id'), isTrue);
    handle.dispose();
  });

  testWidgets('the menu and its submenu close when the window stops being key; focus is back on the opener', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    var committed = 0;
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: _entries(onCommit: () => committed++),
      ),
    );
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(_m.durMenu);
    expect(find.text('Change id'), findsOneWidget);
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: _entries(onCommit: () => committed++),
        appearance: const ZsAppearance(inactive: true),
      ),
    );
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('New change'), findsNothing);
    expect(find.text('Change id'), findsNothing);
    expect(committed, 0);
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: _entries(onCommit: () => committed++),
      ),
    );
    await tester.pump();
    expect(button.hasPrimaryFocus, isTrue, reason: 'as after Esc');
    handle.dispose();
  });

  testWidgets('a menu opened in a window that is not key stays open', (tester) async {
    handle = tester.ensureSemantics();
    const inactive = ZsAppearance(inactive: true);
    await tester.pumpWidget(_host(button: button, controller: menu, appearance: inactive));
    await _openByKey(tester, button);
    await tester.pumpWidget(_host(button: button, controller: menu, appearance: inactive));
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('New change'), findsOneWidget, reason: 'only the window turning inactive closes it');
    handle.dispose();
  });

  testWidgets('→ opens a submenu with its first row highlighted; ← and Esc close only the submenu', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_highlighted(tester, 'More'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(_m.durMenu);
    final Finder changeId = find.text('Change id');
    expect(changeId, findsOneWidget);
    expect(_highlighted(tester, 'Change id'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.pump(_m.durExit);
    expect(changeId, findsNothing);
    final Finder newChange = find.text('New change');
    expect(newChange, findsOneWidget, reason: 'the top level stays open');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(_m.durExit);
    expect(changeId, findsNothing);
    expect(newChange, findsOneWidget);
    handle.dispose();
  });

  testWidgets('← on the top level does nothing; Esc closes it and focus returns to the opener', (tester) async {
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    expect(button.hasPrimaryFocus, isFalse, reason: 'focus moved into the menu');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(_m.durExit);
    final Finder newChange = find.text('New change');
    expect(newChange, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(newChange, findsNothing);
    expect(button.hasPrimaryFocus, isTrue);
  });

  testWidgets('a click outside closes it', (tester) async {
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('New change'), findsNothing);
  });

  testWidgets("a click inside the anchor's own area closes the menu and is consumed", (tester) async {
    final controller = ZsMenuController();
    addTearDown(controller.dispose);
    var taps = 0;
    await tester.pumpWidget(
      zsHost(
        ColoredBox(
          color: const Color(0x00000000),
          child: SizedBox.expand(
            child: Align(
              child: ZsMenuAnchor(
                controller: controller,
                entries: _entries(),
                builder: (context, _) => Focus(
                  focusNode: button,
                  child: GestureDetector(
                    key: const ValueKey<String>('area'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps++,
                    child: const SizedBox(width: 400, height: 300),
                  ),
                ),
              ),
            ),
          ),
        ),
        overlay: true,
        icons: true,
      ),
    );
    final Rect area = tester.getRect(find.byKey(const ValueKey<String>('area')));
    button.requestFocus();
    await tester.pump();
    controller.open(position: const Offset(10, 10));
    await tester.pump();
    await tester.pump(_m.durMenu);
    final Finder newChange = find.text('New change');
    expect(newChange, findsOneWidget);
    expect(button.hasPrimaryFocus, isFalse, reason: 'focus moved into the menu');
    await tester.tapAt(area.bottomRight - const Offset(10, 10));
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(newChange, findsNothing);
    expect(taps, 0, reason: 'the closing click does not reach the area');
    expect(button.hasPrimaryFocus, isTrue, reason: 'the opener gets focus back, so a list keeps its keys');
    await tester.tapAt(area.bottomRight - const Offset(10, 10));
    await tester.pump();
    expect(taps, 1, reason: 'with the menu closed the area takes clicks again');
  });

  testWidgets('a click in an open submenu keeps the menu open', (tester) async {
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: _entries(
          submenu: const <ZsMenuEntry>[
            ZsMenuNote('A note'),
            ZsMenuItem(label: 'Change id'),
          ],
        ),
      ),
    );
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    final Offset note = tester.getCenter(find.text('A note'));
    // Into the submenu along the row, the way a pointer reaches it.
    await mouse.moveTo(Offset(note.dx, tester.getCenter(find.text('More')).dy));
    await mouse.moveTo(note);
    await tester.pump();
    await mouse.down(note);
    await mouse.up();
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('New change'), findsOneWidget);
    expect(find.text('Change id'), findsOneWidget);
  });

  testWidgets('I3: ↩ blinks the row, refocuses the opener, then runs the command; the dialog it shows returns to the '
      'opener after Cancel', (tester) async {
    handle = tester.ensureSemantics();
    final showDialog = ValueNotifier<bool>(false);
    addTearDown(showDialog.dispose);
    FocusNode? focusAtDialog;
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: _entries(onCommit: () => showDialog.value = true),
        extra: ValueListenableBuilder<bool>(
          valueListenable: showDialog,
          builder: (context, open, _) => open
              ? Positioned.fill(
                  child: _FocusProbe(
                    onBuild: () => focusAtDialog ??= FocusManager.instance.primaryFocus,
                    child: ZsConfirmDialog(
                      title: 'Commit?',
                      confirmLabel: 'Commit',
                      tone: ZsConfirmTone.standard,
                      onConfirm: () {},
                      onCancel: () => showDialog.value = false,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(_highlighted(tester, 'Commit'), isFalse, reason: 'the highlight is off for --dur-blink');
    await tester.pump(_m.durBlink);
    expect(_highlighted(tester, 'Commit'), isTrue, reason: 'then on for --dur-blink');
    expect(showDialog.value, isFalse);
    await tester.pump(_m.durBlink);
    expect(showDialog.value, isTrue);
    await tester.pump();
    expect(focusAtDialog, same(button), reason: 'the opener holds focus before the dialog first builds');
    await tester.pump(_m.durExit);
    await tester.pump(_m.durDialog);
    expect(find.text('New change'), findsNothing, reason: 'the menu faded out');
    expect(button.hasPrimaryFocus, isFalse, reason: 'the dialog took focus');
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(showDialog.value, isFalse);
    expect(button.hasPrimaryFocus, isTrue, reason: 'after Cancel focus is on the opener');
    handle.dispose();
  });

  testWidgets('opened again while it is open, the menu keeps its opener', (tester) async {
    final controller = ZsMenuController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(button: button, controller: controller));
    await _openByKey(tester, button);
    controller.open();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('New change'), findsNothing);
    expect(button.hasPrimaryFocus, isTrue);
  });

  testWidgets('without an actionable row, End and then → do nothing', (tester) async {
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: const <ZsMenuEntry>[ZsMenuItem(label: 'Undo', enabled: false)],
      ),
    );
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('an opener that is gone gets no focus request and nothing throws', (tester) async {
    final controller = ZsMenuController();
    addTearDown(controller.dispose);
    final other = FocusNode();
    addTearDown(other.dispose);
    await tester.pumpWidget(_host(button: button, controller: controller));
    await _openByKey(tester, button);
    // Replace the opener: the button leaves the tree while the menu shows.
    await tester.pumpWidget(
      zsHost(
        SizedBox.expand(
          child: ZsMenuAnchor(
            controller: controller,
            entries: _entries(),
            builder: (context, controller) => Focus(focusNode: other, child: const SizedBox(width: 20, height: 20)),
          ),
        ),
        overlay: true,
        icons: true,
      ),
    );
    controller.close();
    await tester.pump();
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a submenu opens after --delay-submenu on hover', (tester) async {
    await tester.pumpWidget(_host(button: button, controller: menu));
    await tester.tap(find.text('Actions'));
    await tester.pump();
    await tester.pump(_m.durMenu);
    await hover(tester, find.text('More'));
    await tester.pump(_m.delaySubmenu - const Duration(milliseconds: 10));
    final Finder changeId = find.text('Change id');
    expect(changeId, findsNothing);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();
    expect(changeId, findsOneWidget);
  });

  testWidgets('inside the safe triangle the rows the pointer crosses take no highlight; the submenu stays open', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu, alignment: Alignment.topLeft));
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    final Offset last = tester.getCenter(find.text('More'));
    final Rect commit = tester.getRect(find.bySemanticsLabel('Commit'));
    for (final (double a, double b, double c) in const <(double, double, double)>[(.3, .1, .6), (.15, .1, .75)]) {
      final Offset point = _inTriangle(tester, last, a, b, c);
      expect(commit.contains(point), isTrue, reason: 'the way to the submenu crosses Commit');
      await mouse.moveTo(point);
      await tester.pump();
      expect(_highlighted(tester, 'Commit'), isFalse);
      expect(_highlighted(tester, 'More'), isTrue);
      expect(find.text('Change id'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_highlighted(tester, 'Commit'), isFalse);
    expect(find.text('Change id'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('reaching the submenu cancels the pending switch to the row crossed on the way', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu, alignment: Alignment.topLeft));
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    final Offset point = _inTriangle(tester, tester.getCenter(find.text('More')), .3, .1, .6);
    expect(tester.getRect(find.bySemanticsLabel('Commit')).contains(point), isTrue);
    await mouse.moveTo(point);
    await tester.pump(const Duration(milliseconds: 100));
    await mouse.moveTo(tester.getCenter(find.text('Change id')));
    await tester.pump();
    await tester.pump(_m.delaySubmenuOut);
    await tester.pump();
    expect(find.text('Change id'), findsOneWidget, reason: 'the submenu stays open');
    expect(_highlighted(tester, 'More'), isTrue, reason: 'its row keeps the highlight');
    expect(_highlighted(tester, 'Commit'), isFalse);
    handle.dispose();
  });

  testWidgets('resting on a row inside the safe triangle for --delay-submenu-out highlights it; the submenu closes', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu, alignment: Alignment.topLeft));
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    final Offset point = _inTriangle(tester, tester.getCenter(find.text('More')), .3, .1, .6);
    expect(tester.getRect(find.bySemanticsLabel('Commit')).contains(point), isTrue);
    await mouse.moveTo(point);
    await tester.pump(_m.delaySubmenuOut - const Duration(milliseconds: 1));
    final Finder changeId = find.text('Change id');
    expect(_highlighted(tester, 'More'), isTrue, reason: '1 ms before --delay-submenu-out nothing has changed');
    expect(_highlighted(tester, 'Commit'), isFalse);
    expect(changeId, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(
      _highlighted(tester, 'Commit'),
      isTrue,
      reason: 'after --delay-submenu-out the crossed row takes the highlight',
    );
    expect(_highlighted(tester, 'More'), isFalse);
    await tester.pump(_m.durExit);
    await tester.pump();
    expect(changeId, findsNothing);
    handle.dispose();
  });

  testWidgets('resting on a row with a submenu inside the safe triangle opens its submenu in place of the open one', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    // The rows of _entries(), with a submenu on Commit: the same geometry, so the same point lands on Commit.
    final entries = <ZsMenuEntry>[
      ..._entries().take(7),
      const ZsMenuItem(
        label: 'Commit',
        danger: true,
        submenu: <ZsMenuEntry>[ZsMenuItem(label: 'Amend')],
      ),
    ];
    await tester.pumpWidget(_host(button: button, controller: menu, entries: entries, alignment: Alignment.topLeft));
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    final Offset point = _inTriangle(tester, tester.getCenter(find.text('More')), .3, .1, .6);
    expect(tester.getRect(find.bySemanticsLabel('Commit')).contains(point), isTrue);
    await mouse.moveTo(point);
    await tester.pump(_m.delaySubmenuOut - const Duration(milliseconds: 1));
    final Finder changeId = find.text('Change id');
    final Finder amend = find.text('Amend');
    expect(_highlighted(tester, 'More'), isTrue, reason: '1 ms before --delay-submenu-out nothing has changed');
    expect(_highlighted(tester, 'Commit'), isFalse);
    expect(changeId, findsOneWidget);
    expect(amend, findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(
      _highlighted(tester, 'Commit'),
      isTrue,
      reason: 'after --delay-submenu-out the crossed row takes the highlight',
    );
    expect(_highlighted(tester, 'More'), isFalse);
    expect(amend, findsOneWidget, reason: 'its submenu opens as the grace ends');
    await tester.pump(_m.durExit);
    await tester.pump();
    expect(changeId, findsNothing);
    expect(_highlighted(tester, 'Amend'), isFalse, reason: 'opened by pointer, not by key');
    handle.dispose();
  });

  testWidgets('leaving row and triangle for another row closes the submenu after --delay-submenu-out', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu, alignment: Alignment.topLeft));
    final TestGesture mouse = await _openSubmenuByPointer(tester);
    // Left of the pointer's last spot: outside the triangle, which opens toward the submenu on the right.
    final Rect compare = tester.getRect(find.bySemanticsLabel('Compare'));
    await mouse.moveTo(compare.centerLeft + const Offset(4, 0));
    await tester.pump();
    expect(_highlighted(tester, 'Compare'), isTrue);
    await tester.pump(_m.delaySubmenuOut - const Duration(milliseconds: 1));
    final Finder changeId = find.text('Change id');
    expect(changeId, findsOneWidget, reason: 'still open 1 ms before --delay-submenu-out');
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(changeId, findsNothing);
    handle.dispose();
  });

  testWidgets('without room on the right the submenu opens to the left, 8 px inside the window', (tester) async {
    await tester.pumpWidget(_host(button: button, controller: menu, alignment: Alignment.topRight));
    await tester.tap(find.text('Actions'));
    await tester.pump();
    await tester.pump(_m.durMenu);
    await hover(tester, find.text('More'));
    await tester.pump(_m.delaySubmenu);
    await tester.pump();
    await tester.pump(_m.durMenu);
    final Rect more = tester.getRect(find.text('More'));
    final Rect sub = tester.getRect(find.text('Change id'));
    expect(sub.left, lessThan(more.left), reason: 'flipped left');
    expect(sub.left, greaterThanOrEqualTo(8));
  });

  testWidgets('the highlight is solid --accent with --accent-ink; a danger row tints --danger-hover', (tester) async {
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final Finder panel = find.byType(ZsMenuPanel);
    expect(panel, paints..something(rrectOf(color: ZsColors.night.accent)));
    expect(tester.widget<Text>(find.text('New change')).style?.color, ZsColors.night.accentInk);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(panel, paints..something(rrectOf(color: ZsColors.night.dangerHover)));
    expect(tester.widget<Text>(find.text('Commit')).style?.color, ZsColors.night.rem);
  });

  testWidgets('VoiceOver: the menu is named by its subject; a check row is checked', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    expect(find.bySemanticsLabel(_subject), findsWidgets);
    expect(find.bySemanticsLabel('New change, jj new'), findsOneWidget, reason: 'a row with a command reads it last');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Compare')),
      isSemantics(isButton: true, hasCheckedState: true, isChecked: true),
    );
    handle.dispose();
  });

  testWidgets('VoiceOver: semanticLabel names a menu without a subject, which shows no head', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_projectHost(button: button, controller: menu, semanticLabel: 'Project'));
    await _openByKey(tester, button);
    final Finder panel = find.byType(ZsMenuPanel);
    expect(tester.getSemantics(panel), isSemantics(label: 'Project'));
    expect(find.descendant(of: panel, matching: find.text('Project')), findsNothing);
    handle.dispose();
  });

  testWidgets('VoiceOver: semanticLabel names a menu instead of its subject; the head still shows the subject', (
    tester,
  ) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu, semanticLabel: 'Change menu'));
    await _openByKey(tester, button);
    final Finder panel = find.byType(ZsMenuPanel);
    expect(tester.getSemantics(panel), isSemantics(label: 'Change menu'));
    expect(find.descendant(of: panel, matching: find.text(_subject)), findsOneWidget);
    handle.dispose();
  });

  testWidgets('VoiceOver: without semanticLabel the subject names the menu and fills its head', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    final Finder panel = find.byType(ZsMenuPanel);
    expect(tester.getSemantics(panel), isSemantics(label: _subject));
    expect(find.descendant(of: panel, matching: find.text(_subject)), findsOneWidget);
    handle.dispose();
  });

  testWidgets("VoiceOver: a submenu does not take its menu's semanticLabel", (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(button: button, controller: menu, semanticLabel: 'Change menu'));
    await _openSubmenuByPointer(tester);
    final Finder submenu = find.ancestor(of: find.text('Change id'), matching: find.byType(ZsMenuPanel)).first;
    expect(tester.getSemantics(submenu).label, isEmpty);
    expect(find.bySemanticsLabel('Change menu'), findsOneWidget, reason: 'only the top-level menu is named');
    handle.dispose();
  });

  testWidgets('without a width the menu is 250–320 wide; with one it is exactly that wide', (tester) async {
    await tester.pumpWidget(_host(button: button, controller: menu));
    await _openByKey(tester, button);
    final Finder material = find.byType(ZsMenuMaterial);
    final Size free = tester.getSize(material);
    expect(free.width, inInclusiveRange(250, 320));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();

    await tester.pumpWidget(_projectHost(button: button, controller: menu));
    await _openByKey(tester, button);
    final Size fixed = tester.getSize(material);
    expect(fixed.width, 300);
  });

  testWidgets('a row wider than 320 stops at 320 by default and grows up to a given maxWidth', (tester) async {
    const wide = <ZsMenuEntry>[
      ZsMenuItem(label: 'Revert', cmd: 'jj revert -r kxwsnptm -B @ --and-a-long-tail-of-flags'),
    ];
    await tester.pumpWidget(_host(button: button, controller: menu, entries: wide, cmdMaxWidth: 250));
    await _openByKey(tester, button);
    final Finder material = find.byType(ZsMenuMaterial);
    final Size byDefault = tester.getSize(material);
    expect(byDefault.width, ZsMenuPanel.defaultMaxWidth);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(_m.durExit + const Duration(milliseconds: 1));
    await tester.pump();

    await tester.pumpWidget(_host(button: button, controller: menu, entries: wide, cmdMaxWidth: 250, maxWidth: 360));
    await _openByKey(tester, button);
    final Size withMaxWidth = tester.getSize(material);
    expect(withMaxWidth.width, 360);
  });

  testWidgets('a command longer than cmdMaxWidth ends in an ellipsis at 130; a short one is whole', (tester) async {
    await tester.pumpWidget(_projectHost(button: button, controller: menu));
    await _openByKey(tester, button);
    final Finder bookmark = find.text(_longBookmark);
    expect(tester.getSize(bookmark).width, lessThanOrEqualTo(130));
    expect(tester.renderObject<RenderParagraph>(bookmark).didExceedMaxLines, isTrue);
    expect(tester.renderObject<RenderParagraph>(find.text('—')).didExceedMaxLines, isFalse);
  });

  testWidgets('a strong row is semibold, the others regular', (tester) async {
    await tester.pumpWidget(_projectHost(button: button, controller: menu));
    await _openByKey(tester, button);
    expect(tester.widget<Text>(find.text('MyApp')).style?.fontWeight, ZsType.fwSemibold);
    expect(tester.widget<Text>(find.text('api-server')).style?.fontWeight, FontWeight.w400);
  });

  testWidgets('the dot paints 6 px 8 after the label; its --accent-ink ring shows only while the row is highlighted', (
    tester,
  ) async {
    await tester.pumpWidget(_projectHost(button: button, controller: menu));
    await _openByKey(tester, button);
    final Finder panel = find.byType(ZsMenuPanel);
    final PaintPattern ringed = paints..something(circleOf(radius: 3.5, color: ZsColors.night.accentInk));
    final Matcher notRinged = isNot(ringed);
    expect(panel, paints..something(circleOf(radius: 3, color: _dirty)));
    expect(panel, notRinged);
    final Rect label = tester.getRect(find.text('MyApp'));
    final Finder dot = find.descendant(
      of: panel,
      matching: find.byWidgetPredicate((widget) => '${widget.runtimeType}' == '_MenuDot'),
    );
    expect(tester.getSize(dot), const Size.square(6));
    expect(tester.getTopLeft(dot).dx - label.right, closeTo(8, .01));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(panel, ringed);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(panel, notRinged);
  });

  testWidgets(
    "VoiceOver reads the label, the dot's meaning and the command; the rows are radio items, the open one checked",
    (tester) async {
      handle = tester.ensureSemantics();
      await tester.pumpWidget(_projectHost(button: button, controller: menu));
      await _openByKey(tester, button);
      expect(
        tester.getSemantics(find.bySemanticsLabel('MyApp, uncommitted changes, $_longBookmark')),
        isSemantics(isButton: true, hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('api-server, —')),
        isSemantics(isButton: true, hasCheckedState: true, isChecked: false, isInMutuallyExclusiveGroup: true),
      );
      handle.dispose();
    },
  );

  testWidgets('a note is passed by ↓; a disabled row shows its tooltip on hover and reads it as its hint', (
    tester,
  ) async {
    ZsTooltip.resetWarmWindow();
    handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: const <ZsMenuEntry>[
          ZsMenuItem(label: 'New change'),
          ZsMenuNote('Immutable'),
          ZsMenuItem(label: 'Edit'),
          ZsMenuItem(label: 'Revert', enabled: false, tooltip: 'Nothing to revert'),
        ],
      ),
    );
    await _openByKey(tester, button);
    expect(find.text('Immutable'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_highlighted(tester, 'Edit'), isTrue, reason: 'the note is skipped');
    expect(tester.getSemantics(find.bySemanticsLabel('Revert')), isSemantics(hint: 'Nothing to revert'));
    final TestGesture mouse = await hover(tester, find.text('Revert'));
    await tester.pump(_m.delayTooltip);
    await tester.pump(_m.durHover);
    expect(find.byType(ZsTooltipBubble), findsOneWidget);
    expect(find.text('Nothing to revert'), findsOneWidget);
    await mouse.removePointer();
    await tester.pump(_m.durExit);
    ZsTooltip.resetWarmWindow();
    handle.dispose();
  });

  testWidgets('a note is a second line under the label in --text-dim; highlighted it takes the row ink', (
    tester,
  ) async {
    const note = 'feature moves to the new working copy';
    await tester.pumpWidget(
      _host(
        button: button,
        controller: menu,
        entries: const <ZsMenuEntry>[
          ZsMenuItem(label: 'Split', cmd: 'jj split -r abc', note: note, noteIcon: ZI.bookmark),
          ZsMenuItem(label: 'Commit', cmd: 'jj commit'),
        ],
      ),
    );
    await _openByKey(tester, button);
    final Rect label = tester.getRect(find.text('Split'));
    final Finder noteText = find.text(note);
    final Rect line = tester.getRect(noteText);
    expect(line.top, greaterThan(label.bottom));
    expect(line.left, greaterThan(label.left), reason: 'after its 10 px glyph');
    expect(find.bySemanticsLabel('Split, $note, jj split -r abc'), findsOneWidget, reason: 'VoiceOver reads the note');
    expect(tester.getSize(find.bySemanticsLabel(RegExp('^Split'))).height, greaterThan(28));
    expect(tester.getSize(find.bySemanticsLabel(RegExp('^Commit'))).height, 28);
    final Text noteBefore = tester.widget<Text>(noteText);
    expect(noteBefore.style?.color, ZsColors.night.textDim);
    expect(noteBefore.style?.fontSize, 11);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final Text noteHighlighted = tester.widget<Text>(noteText);
    expect(noteHighlighted.style?.color, ZsColors.night.accentInk);
  });

  testWidgets('onHighlight: true when the highlight enters a row by key or pointer, false when it leaves or the menu '
      'closes', (tester) async {
    final heard = <String>[];
    ZsMenuItem row(String label) =>
        ZsMenuItem(label: label, onHighlight: (on) => heard.add('$label ${on ? 'on' : 'off'}'));
    await tester.pumpWidget(
      _host(button: button, controller: menu, entries: <ZsMenuEntry>[row('Split'), row('Commit')]),
    );
    await _openByKey(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(heard, <String>['Split on', 'Split off', 'Commit on']);
    heard.clear();

    final TestGesture mouse = await hover(tester, find.text('Split'));
    await tester.pump();
    expect(heard, <String>['Commit off', 'Split on']);
    heard.clear();
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(heard, <String>['Split off']);
    heard.clear();

    await mouse.moveTo(tester.getCenter(find.text('Commit')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(heard, <String>['Commit on', 'Commit off'], reason: 'the highlight goes when the exit starts');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(ZsMenuPanel), findsNothing);
    expect(heard, <String>['Commit on', 'Commit off']);
    await mouse.removePointer();
  });

  group('a session that its anchor leaving ends', () {
    Widget anchor(ZsMenuController controller, {VoidCallback? onClose}) => zsHost(
      Align(
        child: ZsMenuAnchor(
          controller: controller,
          entries: _entries(),
          onClose: onClose,
          builder: (context, controller) => ZsButton(label: 'Actions', focusNode: button, onPressed: controller.open),
        ),
      ),
      overlay: true,
      icons: true,
    );

    testWidgets('a listener hears the menu open with isOpen already true', (tester) async {
      final heard = <bool>[];
      menu.addListener(() => heard.add(menu.isOpen));
      await tester.pumpWidget(anchor(menu));
      await _openByKey(tester, button);
      expect(heard, contains(true));
      expect(heard.first, isTrue);
    });

    testWidgets('reports onClose once and the close to listeners, after the frame', (tester) async {
      final phases = <SchedulerPhase>[];
      var heard = 0;
      menu
        ..addListener(() => heard++)
        ..open();
      expect(menu.isOpen, isFalse, reason: 'without an anchor open does nothing');
      await tester.pumpWidget(anchor(menu, onClose: () => phases.add(tester.binding.schedulerPhase)));
      await _openByKey(tester, button);
      expect(menu.isOpen, isTrue);
      heard = 0;
      await tester.pumpWidget(zsHost(const SizedBox.shrink(), overlay: true, icons: true));
      expect(phases, <SchedulerPhase>[SchedulerPhase.idle]);
      expect(heard, 1);
      expect(menu.isOpen, isFalse);
      expect(find.text('New change'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(phases, hasLength(1));
      menu.open();
      expect(menu.isOpen, isFalse, reason: 'the anchor is gone');
    });

    testWidgets('a controller handed to a new anchor ends the old session; the new one drives the menu', (
      tester,
    ) async {
      final other = ZsMenuController();
      addTearDown(other.dispose);
      var closes = 0;
      await tester.pumpWidget(anchor(menu, onClose: () => closes++));
      await _openByKey(tester, button);
      await tester.pumpWidget(anchor(other, onClose: () => closes++));
      expect(closes, 1);
      expect(menu.isOpen, isFalse);
      expect(other.isOpen, isFalse);
      menu.open();
      other.open();
      await tester.pump();
      await tester.pump(_m.durMenu);
      expect(menu.isOpen, isFalse);
      expect(other.isOpen, isTrue);
      expect(find.text('New change'), findsOneWidget);
    });

    testWidgets('a controller its owner disposed by then hears nothing and nothing throws', (tester) async {
      final owned = ZsMenuController();
      final shown = ValueNotifier<bool>(true);
      addTearDown(shown.dispose);
      var closes = 0;
      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: shown,
          builder: (context, show, _) =>
              show ? anchor(owned, onClose: () => closes++) : zsHost(const SizedBox.shrink(), overlay: true),
        ),
      );
      await _openByKey(tester, button);
      shown.value = false;
      // One frame without flushing microtasks: the anchor goes, then its owner disposes the controller.
      tester.binding
        ..handleBeginFrame(null)
        ..handleDrawFrame();
      owned.dispose();
      await tester.pump();
      expect(closes, 0);
      expect(tester.takeException(), isNull);
    });
  });
}

const _subject = 'feat(onboarding): swipe gestures';

List<ZsMenuEntry> _entries({VoidCallback? onCommit, List<ZsMenuEntry>? submenu}) => <ZsMenuEntry>[
  const ZsMenuItem(label: 'New change', cmd: 'jj new'),
  const ZsMenuItem(label: 'Copy id'),
  const ZsMenuItem(label: 'Cut', enabled: false),
  const ZsMenuSeparator(),
  const ZsMenuHeader('Show'),
  const ZsMenuItem(label: 'Compare', checked: true),
  ZsMenuItem(
    label: 'More',
    submenu:
        submenu ??
        const <ZsMenuEntry>[
          ZsMenuItem(label: 'Change id'),
          ZsMenuItem(label: 'Description'),
        ],
  ),
  ZsMenuItem(label: 'Commit', danger: true, onSelected: onCommit),
];

/// A button that opens the menu, with a focusable neighbour before it.
Widget _host({
  required FocusNode button,
  required ZsMenuController controller,
  List<ZsMenuEntry>? entries,
  Alignment alignment = Alignment.center,
  Widget? extra,
  String? semanticLabel,
  double maxWidth = ZsMenuPanel.defaultMaxWidth,
  double? cmdMaxWidth,
  ZsAppearance appearance = const ZsAppearance(),
}) => zsHost(
  appearance: appearance,
  // An opaque window background, as the app's window fill is: an outside click needs something to hit.
  ColoredBox(
    color: const Color(0x00000000),
    child: SizedBox.expand(
      child: Stack(
        children: <Widget>[
          Align(
            alignment: alignment,
            child: ZsMenuAnchor(
              controller: controller,
              entries: entries ?? _entries(),
              subject: _subject,
              semanticLabel: semanticLabel,
              maxWidth: maxWidth,
              cmdMaxWidth: cmdMaxWidth,
              identifier: 'menu',
              builder: (context, controller) =>
                  ZsButton(label: 'Actions', focusNode: button, onPressed: controller.open),
            ),
          ),
          ?extra,
        ],
      ),
    ),
  ),
  overlay: true,
  icons: true,
);

/// Whether the row labelled [label] is the highlighted one (VoiceOver reads it selected and focused).
bool _highlighted(WidgetTester tester, String label) => isSemantics(
  isSelected: true,
  isFocused: true,
).matches(tester.getSemantics(find.bySemanticsLabel(label)), <dynamic, dynamic>{});

/// Whether the menu row read as [label] lies wholly inside the menu's scrolling viewport.
bool _rowFullyVisible(WidgetTester tester, String label) {
  final Rect view = tester.getRect(
    find.descendant(of: find.byType(ZsMenuPanel), matching: find.byType(Scrollable)).first,
  );
  final Rect row = tester.getRect(find.bySemanticsLabel(label));
  return row.top >= view.top - .01 && row.bottom <= view.bottom + .01;
}

/// The label "Item n" of the 28 high row at [point].
String _itemUnder(WidgetTester tester, Offset point) => tester
    .widgetList<Text>(find.textContaining(RegExp(r'^Item \d+$')))
    .map((text) => text.data!)
    .singleWhere((label) => (tester.getCenter(find.text(label)).dy - point.dy).abs() < 14);

/// Pumps a scroll of the menu, then the enter events its rows get from it.
Future<void> _pumpScroll(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
  }
}

Future<void> _openByKey(WidgetTester tester, FocusNode button) async {
  button.requestFocus();
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump();
  await tester.pump(_m.durMenu);
}

/// Opens the menu by a click and its "More" submenu by resting the pointer on that row; returns the mouse, which
/// stays on the row's label.
Future<TestGesture> _openSubmenuByPointer(WidgetTester tester) async {
  await tester.tap(find.text('Actions'));
  await tester.pump();
  await tester.pump(_m.durMenu);
  final TestGesture mouse = await hover(tester, find.text('More'));
  await tester.pump(_m.delaySubmenu);
  await tester.pump();
  await tester.pump(_m.durMenu);
  expect(find.text('Change id'), findsOneWidget);
  return mouse;
}

/// The Project menu's shape (DS components/menus/ProjectMenu.jsx:9-23): fixed width, a command limit, an open project
/// in semibold with a status dot, a row without a dot.
const _dirty = Color(0xFFFACC15);
const _longBookmark = 'feature/a-bookmark-name-long-enough-to-pass-the-limit';

/// The point at weights [a], [b], [c] (summing to 1) of the safe triangle: the pointer's last spot [last] and the
/// open submenu's near corners (DS components/menus/Menu.jsx:48-53).
Offset _inTriangle(WidgetTester tester, Offset last, double a, double b, double c) {
  final Rect sub = tester.getRect(find.ancestor(of: find.text('Change id'), matching: find.byType(ZsMenuPanel)).first);
  final double nearX = sub.left >= last.dx ? sub.left : sub.right;
  return last * a + Offset(nearX, sub.top) * b + Offset(nearX, sub.bottom) * c;
}

Widget _projectHost({required FocusNode button, required ZsMenuController controller, String? semanticLabel}) => zsHost(
  ColoredBox(
    color: const Color(0x00000000),
    child: SizedBox.expand(
      child: Align(
        child: ZsMenuAnchor(
          controller: controller,
          width: 300,
          cmdMaxWidth: 130,
          semanticLabel: semanticLabel,
          entries: const <ZsMenuEntry>[
            ZsMenuHeader('Recent'),
            ZsMenuItem(
              label: 'MyApp',
              checked: true,
              radio: true,
              strong: true,
              dot: _dirty,
              dotLabel: 'uncommitted changes',
              cmd: _longBookmark,
            ),
            ZsMenuItem(label: 'api-server', checked: false, radio: true, cmd: '—'),
          ],
          builder: (context, controller) => ZsButton(label: 'Project', focusNode: button, onPressed: controller.open),
        ),
      ),
    ),
  ),
  overlay: true,
  icons: true,
);

/// Calls [onBuild] whenever it builds, before [child] mounts; the test records the focus of its first build.
class _FocusProbe extends StatelessWidget {
  const _FocusProbe({required this.onBuild, required this.child});

  final VoidCallback onBuild;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    onBuild();
    return child;
  }
}
