// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse, ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/app/app_exit_handler.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin/src/features/projects/projects_module.dart';
import 'package:zanshin/src/features/projects/projects_search_focus.dart';
import 'package:zanshin/src/features/projects/projects_tree.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/projects/tree_drop_placement.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_projects.dart';
import '../../helpers/fake_projects_environment.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/recording_shell.dart';
import '../../helpers/settle_settings.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';
import '../../helpers/test_component.dart';

const ZsMotion _m = ZsMotion.full;

final _en = AppLocalizationsEn();

/// How long `_Rig.settle` waits, in real time, for work started in the fake zone.
const _settleBudget = Duration(seconds: 10);

void main() {
  setUpIconRegistry();
  late RecordingShell shell;
  setUp(() {
    ZanshinShellPlatform.instance = shell = RecordingShell();
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  });
  tearDown(() async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
    ZsTooltip.resetWarmWindow();
    await shell.close();
  });

  group('layout', () {
    testWidgets('at 900 × 640: the 200 px sidebar, the 52 px header, the toolbar and the tree in registry order', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(openUnderHome: 'code/work/mobile/myapp');

      expect(tester.getRect(rig.id('projects-window')), const Rect.fromLTWH(0, 0, 900, 640));
      final Finder title = find.text('Projects').last;
      final Finder search = rig.id('projects-search');
      final Matcher onBlockLine = moreOrLessEquals(26);
      expect(tester.getTopLeft(title).dx, 212, reason: 'the title at sidebar + 12');
      expect(tester.getCenter(title).dy, onBlockLine, reason: 'on the block line');
      expect(tester.getSize(search).width, 230);
      expect(tester.getRect(search).center.dy, 26, reason: 'centred in the 52 pt header row');
      expect(tester.getCenter(rig.id('projects-add-directory')).dy, onBlockLine);
      expect(find.text('Add folder'), findsOneWidget);
      expect(find.text('Clone…'), findsOneWidget);
      expect(find.text('New group'), findsNothing, reason: 'New group is icon-only');
      expect(find.byType(ZsNamiMark), findsOneWidget);
      expect(find.text('Zanshin'), findsOneWidget);
      expect(find.text('2026.9.1 · Build 1'), findsOneWidget);
      expect(find.text('Ralph Stein'), findsOneWidget);
      expect(find.text('ralph@example.com'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Zanshin')).dy,
        greaterThan(52),
        reason: 'the brand sits below the header row',
      );

      final order = <String>[
        for (final String name in <String>['WORK', 'MOBILE', 'MyApp', 'design-kit', 'api-server', 'top', 'gone']) name,
      ]..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
      expect(order, <String>['WORK', 'MOBILE', 'MyApp', 'design-kit', 'api-server', 'top', 'gone']);
      expect(find.text('1 · 1 group'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);
      final Finder myApp = rig.row('MyApp');
      final Finder work = rig.row('WORK');
      expect(tester.getSemantics(myApp), isSemantics(label: 'MyApp', value: 'uncommitted changes, open'));
      expect(find.text('feature/new-ui'), findsOneWidget);
      expect(find.text('~/code/work/mobile/myapp'), findsOneWidget);
      expect(find.text('now'), findsOneWidget, reason: 'opened just now');
      final Size myAppCompact = tester.getSize(myApp);
      expect(myAppCompact.height, ProjectsTree.projectHeight);
      final Size workCompact = tester.getSize(work);
      expect(workCompact.height, ProjectsTree.groupHeight);
      // Story 11.20: at comfy density both rows gain the step.
      await rig.showIn(const ZsAppearance(density: ZsDensity.comfy));
      final Size myAppComfy = tester.getSize(myApp);
      expect(myAppComfy.height, 50);
      final Size workComfy = tester.getSize(work);
      expect(workComfy.height, 34);
      await rig.showIn(const ZsAppearance());
      expect(tester.getTopLeft(myApp).dx - tester.getTopLeft(work).dx, 0);
      expect(
        tester.getTopLeft(find.text('MOBILE')).dx - tester.getTopLeft(find.text('WORK')).dx,
        ProjectsTree.indent,
        reason: '16 per level',
      );
      final Text gone = tester.widget<Text>(find.text('gone'));
      expect(gone.style?.decoration, TextDecoration.lineThrough);
      expect(gone.style?.color, ZsColors.night.textFaint);
    });

    testWidgets("at a measured traffic-light block (centre y 27) the header centres on the block's line", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(appearance: const ZsAppearance(trafficLights: Rect.fromLTWH(20, 20, 60, 14)));
      final Finder title = find.text('Projects').last;
      final ZsColors colors = ZsColors.of(tester.element(title));
      final Finder header = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border == Border(bottom: BorderSide(color: colors.flBorder)),
      );

      expect(tester.getTopLeft(title).dx, 212, reason: 'the title still at sidebar + 12');
      expect(tester.getRect(header.first), const Rect.fromLTWH(200, 0, 700, 52), reason: 'the header still 52');
      for (final (String label, Finder item) in <(String, Finder)>[
        ('the title', title),
        ('the search', rig.id('projects-search')),
        ('Add folder', rig.id('projects-add-directory')),
        ('Clone…', rig.id('projects-clone')),
        ('New group', rig.id('projects-new-group')),
      ]) {
        expect(tester.getCenter(item).dy, moreOrLessEquals(27), reason: '$label on the block line');
      }
    });

    testWidgets('at 680 × 440 the search is 120 and Clone… is icon-only', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(size: const Size(680, 440));

      expect(tester.getSize(rig.id('projects-search')).width, 120);
      expect(find.text('Clone…'), findsNothing);
      expect(find.text('Add folder'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an empty registry says how to add one', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(demo: false);

      expect(find.text(_en.treeEmpty), findsOneWidget);
    });
  });

  group('keys', () {
    testWidgets('nothing has focus on open; ↓ from the search moves into the tree at the open project; ↑ ↓ Home End', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(openUnderHome: 'code/work/api-server');
      expect(rig.focused, isNot('projects search'), reason: 'Ralph, 2026-10-29: a focused search on open looks odd');
      await rig.focusSearch();
      expect(rig.focused, 'projects search');

      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row project:${rig.home}/code/work/api-server');

      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row project:${rig.home}/code/top');
      await rig.key(LogicalKeyboardKey.home);
      expect(rig.focused, 'projects row group:g1');
      await rig.key(LogicalKeyboardKey.end);
      expect(rig.focused, 'projects row project:${rig.home}/code/gone');
      await rig.key(LogicalKeyboardKey.arrowUp);
      expect(rig.focused, 'projects row project:${rig.home}/code/top');
      expect(
        tester.getSemantics(rig.row('top')),
        isSemantics(isSelected: true, isFocused: true, label: 'top', value: 'clean'),
      );
    });

    testWidgets('a click focuses its row and the keys continue from there; a group click still toggles', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();

      await tester.tap(find.text('top'));
      await tester.pump();
      expect(rig.focused, 'projects row project:${rig.home}/code/top');
      await tester.pump(kDoubleTapTimeout);
      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row project:${rig.home}/code/gone');
      expect(tester.getSemantics(rig.row('gone')), isSemantics(isSelected: true, isFocused: true));

      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      expect(rig.focused, 'projects row group:g2');
      expect(find.text('MyApp'), findsNothing, reason: 'the click collapsed Mobile');
    });

    testWidgets("after a click, another row's context menu or ••• leaves focus and selection on that row; a focused "
        '••• keeps its focus', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final apiServer = 'project:${rig.home}/code/work/api-server';
      Future<void> closeMenu() async {
        await tester.pump();
        await tester.pump(_m.durMenu);
        await rig.key(LogicalKeyboardKey.escape);
        await tester.pump(_m.durExit);
        expect(rig.focused, 'projects row $apiServer');
        expect(tester.getSemantics(rig.row('api-server')), isSemantics(isSelected: true));
        expect(tester.getSemantics(rig.row('top')), isSemantics(isSelected: false));
      }

      await tester.tap(find.text('top'));
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(find.text('api-server'), buttons: kSecondaryButton);
      await closeMenu();

      await tester.tap(find.text('top'));
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(rig.id('projects-row-4-more'));
      await closeMenu();

      await rig.key(LogicalKeyboardKey.tab);
      expect(rig.focused, 'projects more $apiServer');
      await rig.key(LogicalKeyboardKey.enter);
      await tester.pump(_m.durMenu);
      await rig.key(LogicalKeyboardKey.escape);
      await tester.pump(_m.durExit);
      expect(rig.focused, 'projects more $apiServer');
    });

    testWidgets('a context menu opened while the search has focus hands focus back to it; the row stays selected', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusSearch();

      await tester.tap(find.text('top'), buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(_m.durMenu);
      await rig.key(LogicalKeyboardKey.escape);
      await tester.pump(_m.durExit);
      expect(rig.focused, 'projects search');
      expect(tester.getSemantics(rig.row('top')), isSemantics(isSelected: true));
    });

    testWidgets('← collapses a group or steps to the parent; → expands or steps in; ↩ toggles a group', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      // Story 10.42: no chevron; the folder glyph alone tells open from closed.
      Iterable<String> glyphs(Finder row) => tester
          .widgetList<ZanshinIcon>(find.descendant(of: row, matching: find.byType(ZanshinIcon)))
          .map((i) => i.name);
      expect(
        find.byWidgetPredicate((w) => w is ZanshinIcon && (w.name == ZI.chevronRight || w.name == ZI.chevronDown)),
        findsNothing,
      );
      final Finder mobile = rig.row('MOBILE');
      final Finder myApp = find.text('MyApp');
      final Iterable<String> glyphsAtStart = glyphs(mobile);
      expect(glyphsAtStart, contains(ZI.folderOpen));
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row group:g1', reason: 'without a selection the first row');

      await rig.key(LogicalKeyboardKey.arrowRight);
      expect(rig.focused, 'projects row group:g2', reason: 'expanded: → steps in');
      await rig.key(LogicalKeyboardKey.arrowLeft);
      expect(myApp, findsNothing, reason: '← collapses Mobile');
      expect(tester.getSemantics(mobile), isSemantics(isExpanded: false, hasExpandedState: true));
      final Iterable<String> glyphsCollapsed = glyphs(mobile);
      expect(glyphsCollapsed, allOf(contains(ZI.folder), isNot(contains(ZI.folderOpen))));
      await rig.key(LogicalKeyboardKey.arrowLeft);
      expect(rig.focused, 'projects row group:g1', reason: 'collapsed: ← steps to the parent');
      await rig.key(LogicalKeyboardKey.arrowDown);
      await rig.key(LogicalKeyboardKey.arrowRight);
      expect(myApp, findsOneWidget, reason: '→ expands');
      final Iterable<String> glyphsExpanded = glyphs(mobile);
      expect(glyphsExpanded, contains(ZI.folderOpen));
      await rig.key(LogicalKeyboardKey.enter);
      expect(myApp, findsNothing, reason: '↩ toggles a group');
      await rig.key(LogicalKeyboardKey.arrowDown);
      await rig.key(LogicalKeyboardKey.arrowLeft);
      expect(rig.focused, 'projects row group:g1', reason: 'from a project, ← steps to its group');
    });

    testWidgets('a held ↩ toggles a group once', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row group:g1');
      Matcher expanded(bool on) => isSemantics(isExpanded: on, hasExpandedState: true);
      expect(tester.getSemantics(rig.row('WORK')), expanded(true));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tester.getSemantics(rig.row('WORK')), expanded(false), reason: 'the key down toggles Work');
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tester.getSemantics(rig.row('WORK')), expanded(false), reason: 'the repeat does not toggle it back');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(tester.getSemantics(rig.row('WORK')), expanded(false), reason: 'the key up does not toggle it back');
      expect(find.text('MOBILE'), findsNothing);
    });

    testWidgets('→ on a project changes nothing', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);
      await rig.key(LogicalKeyboardKey.end);
      await rig.key(LogicalKeyboardKey.arrowUp);
      final top = 'projects row project:${rig.home}/code/top';
      expect(rig.focused, top);

      await rig.key(LogicalKeyboardKey.arrowRight);
      expect(rig.focused, top, reason: '→ on a project keeps the focus');
      expect(find.text('MOBILE'), findsOneWidget, reason: '→ on a project leaves the tree as it is');
      expect(find.text('MyApp'), findsOneWidget);
    });

    testWidgets('↩ opens a project; a missing one does not open', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);
      await rig.key(LogicalKeyboardKey.end);

      await rig.key(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(rig.repos.log, isEmpty, reason: 'gone is missing');

      await rig.key(LogicalKeyboardKey.arrowUp);
      await rig.key(LogicalKeyboardKey.enter);
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, '${rig.home}/code/top');
      expect(rig.opened, hasLength(1));
      expect(find.text('OPEN'), findsOneWidget);
    });

    for (final (String what, String name, List<LogicalKeyboardKey> way)
        in const <(String, String, List<LogicalKeyboardKey>)>[
          ("a project's row", 'top', <LogicalKeyboardKey>[LogicalKeyboardKey.end, LogicalKeyboardKey.arrowUp]),
          ("a group's row", 'WORK', <LogicalKeyboardKey>[LogicalKeyboardKey.home]),
          (
            'a focused •••',
            'top',
            <LogicalKeyboardKey>[LogicalKeyboardKey.end, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.tab],
          ),
        ]) {
      /// The content with the focus on [what], which the keys reach from the search.
      Future<_Rig> focused(WidgetTester tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await rig.focusSearch();
        for (final key in <LogicalKeyboardKey>[LogicalKeyboardKey.arrowDown, ...way]) {
          await rig.key(key);
        }
        expect(rig.focused, startsWith(what == 'a focused •••' ? 'projects more' : 'projects row'));
        return rig;
      }

      testWidgets(
        "$what: the context-menu key and ⇧F10 open the row's menu below the row and select the row, a held key "
        'once; Esc gives the focus back',
        (tester) async {
          final _Rig rig = await focused(tester);
          final String? opener = rig.focused;
          final Finder row = rig.row(name);
          final Finder menu = rig.id('projects-menu');
          Future<void> shown(String reason) async {
            await tester.pump();
            await tester.pump(_m.durMenu);
            expect(menu, findsOneWidget, reason: reason);
            final Offset below = tester.getTopLeft(menu) - tester.getBottomLeft(row);
            expect(below.dx, 0, reason: reason);
            expect(below.dy, inInclusiveRange(0, 8), reason: '$reason: below the row');
          }

          Future<void> escape() async {
            await rig.key(LogicalKeyboardKey.escape);
            await tester.pump(_m.durExit);
            await tester.pump();
            expect(menu, findsNothing);
            expect(rig.focused, opener);
          }

          for (final shift in <bool>[false, true]) {
            // A click below the rows leaves the focus and clears the selection, so the key has a row to select.
            await tester.tapAt(tester.getRect(rig.row('gone')).bottomCenter + const Offset(0, 30));
            await tester.pump();
            expect(tester.getSemantics(row), isSemantics(isSelected: false));
            expect(rig.focused, opener);
            if (shift) {
              await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
            }
            await rig.key(shift ? LogicalKeyboardKey.f10 : LogicalKeyboardKey.contextMenu);
            if (shift) {
              await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
            }
            await shown(shift ? '⇧F10' : 'the context-menu key');
            await escape();
            expect(tester.getSemantics(row), isSemantics(isSelected: true));
          }

          await tester.sendKeyDownEvent(LogicalKeyboardKey.contextMenu);
          await shown('the key down');
          await escape();
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.contextMenu);
          await tester.pump();
          await tester.pump(_m.durMenu);
          expect(menu, findsNothing, reason: 'the repeat after Esc does not bring the menu back');
          await tester.sendKeyUpEvent(LogicalKeyboardKey.contextMenu);
        },
      );

      testWidgets('$what: ⌃↩ is left unhandled, for AppKit to turn into its context-menu key', (tester) async {
        final _Rig rig = await focused(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await rig.idle();
        expect(rig.repos.log, isEmpty, reason: 'no project opens');
        expect(find.text('MOBILE'), findsOneWidget, reason: 'no group toggles');
        expect(rig.id('projects-menu'), findsNothing);
        expect(handled, isFalse);
      });
    }

    testWidgets('the context-menu key brings a row that was scrolled away back and opens its menu there', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.runAsync(() async {
        for (var i = 0; i < 20; i++) {
          await rig.registry.add('${rig.home}/code/extra$i');
        }
      });
      await tester.pump();
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);
      await rig.key(LogicalKeyboardKey.home);
      final Finder row = rig.row('WORK');
      final Rect tree = tester.getRect(rig.id('projects-tree'));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(tree.center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(find.text('WORK'), findsNothing, reason: 'the row is out of view');
      expect(rig.focused, 'projects row group:g1', reason: 'and keeps the focus');

      await rig.key(LogicalKeyboardKey.contextMenu);
      await tester.pump(_m.durMenu);
      expect(rig.id('projects-menu'), findsOneWidget);
      expect(find.text('WORK'), findsOneWidget, reason: 'the row is back in view');
      expect(tester.getRect(row).top, greaterThanOrEqualTo(tree.top));
      final Offset below = tester.getTopLeft(rig.id('projects-menu')) - tester.getBottomLeft(row);
      expect(below.dx, 0);
      expect(below.dy, inInclusiveRange(0, 8), reason: 'below the row');
    });

    testWidgets('typing a prefix within --dur-typeahead selects the next row starting with it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);

      await rig.key(LogicalKeyboardKey.keyD);
      expect(rig.focused, 'projects row project:${rig.home}/code/work/mobile/design-kit');
      await tester.pump(_m.durTypeahead);
      await rig.key(LogicalKeyboardKey.keyT);
      await rig.key(LogicalKeyboardKey.keyO);
      expect(rig.focused, 'projects row project:${rig.home}/code/top');
    });

    testWidgets('the tree is one Tab stop; Tab from the selected row reaches its ••• and then leaves the tree', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump(callbacks: false);
      final Finder newGroupButton = find.byWidgetPredicate(
        (widget) => widget is ZsButton && widget.label == 'New group',
      );
      Focus.of(tester.element(find.descendant(of: newGroupButton, matching: find.byType(CustomPaint)).first))
          .requestFocus();
      await tester.pump();

      await rig.key(LogicalKeyboardKey.tab);
      expect(rig.focused, 'projects row group:g1', reason: 'no selection: the first row');
      await rig.key(LogicalKeyboardKey.arrowDown);
      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row project:${rig.home}/code/work/mobile/myapp');
      await rig.key(LogicalKeyboardKey.tab);
      expect(rig.focused, 'projects more project:${rig.home}/code/work/mobile/myapp');
      await rig.key(LogicalKeyboardKey.tab);
      expect(
        rig.focused,
        isNot(anyOf(startsWith('projects row'), startsWith('projects more'))),
        reason: 'no other row or ••• is a Tab stop',
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await rig.key(LogicalKeyboardKey.tab);
      await rig.key(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      expect(rig.focused, 'projects row project:${rig.home}/code/work/mobile/myapp');
    });

    testWidgets('Tab runs through the header, then the tree, then the sidebar', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder newGroupButton = find.byWidgetPredicate(
        (widget) => widget is ZsButton && widget.label == 'New group',
      );
      Focus.of(tester.element(find.descendant(of: newGroupButton, matching: find.byType(CustomPaint)).first))
          .requestFocus();
      await tester.pump();

      await rig.key(LogicalKeyboardKey.tab);
      expect(rig.focused, 'projects row group:g1', reason: 'from the header into the body');
      // The selected group row's ••• (Story 11.15 item 3), then the next Tab leaves the tree.
      await rig.key(LogicalKeyboardKey.tab);
      expect(rig.focused, 'projects more group:g1');
      await rig.key(LogicalKeyboardKey.tab);
      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
      expect(
        find.ancestor(
          of: find.byElementPredicate((element) => identical(element, focused)),
          matching: rig.id('projects-settings'),
        ),
        findsOneWidget,
        reason: 'from the body into the sidebar: Settings…',
      );
    });

    testWidgets('typeahead continues across a space in a name', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.runAsync(() => rig.registry.add('${rig.home}/code/my-project', name: 'my project'));
      await tester.pump();
      await rig.focusSearch();
      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row group:g1');

      for (final key in <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyM,
        LogicalKeyboardKey.keyY,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyP,
      ]) {
        await rig.key(key);
      }
      expect(rig.focused, 'projects row project:${rig.home}/code/my-project', reason: '"my p", not "myp"');
    });
  });

  group('search', () {
    testWidgets('filters by name and path across groups; no match says so; Esc clears it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder field = find.descendant(of: rig.id('projects-search'), matching: find.byType(EditableText));

      await tester.enterText(field, 'mobile/d');
      await tester.pump();
      expect(find.text('design-kit'), findsOneWidget);
      expect(find.text('MyApp'), findsNothing);
      expect(find.text('WORK'), findsOneWidget, reason: 'its groups stay, expanded');
      final Finder top = find.text('top');
      expect(top, findsNothing);

      await tester.enterText(field, 'code/zzz');
      await tester.pump();
      expect(find.text('No projects match “code/zzz”'), findsOneWidget);

      await rig.key(LogicalKeyboardKey.escape);
      expect(top, findsOneWidget);
      expect(rig.focused, 'projects search', reason: 'Esc clears and keeps focus; it closes nothing');
    });

    testWidgets("the registered search focus (the menu bar's Find) focuses the search with its text selected", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder field = find.descendant(of: rig.id('projects-search'), matching: find.byType(EditableText));
      await tester.enterText(field, 'design');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(rig.focused, isNot('projects search'));

      rig.searchFocus.focus!();
      await tester.pump();
      expect(rig.focused, 'projects search');
      expect(
        tester.widget<EditableText>(field).controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );
    });

    testWidgets('the content registers its search while mounted; its dispose drops only its own registration', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final ProjectsSearchFocus searchFocus = rig.searchFocus;
      expect(searchFocus.focus, tester.state<ProjectsWindowState>(find.byType(ProjectsWindow)).controller.focusSearch);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(searchFocus.focus, isNull, reason: 'the content went');

      await rig.pump();
      void other() {}
      searchFocus.register(other);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(searchFocus.focus, other, reason: "another content's registration stays");
    });

    testWidgets('a rebuild over another search focus moves the registration there', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder window = find.byType(ProjectsWindow);
      final ProjectsWindow shown = tester.widget<ProjectsWindow>(window);
      final ProjectsWindowState state = tester.state<ProjectsWindowState>(window);
      final moved = ProjectsSearchFocus();

      await tester.pumpWidget(
        shellHost(
          AppWindowActionsScope(
            actions: rig.actions,
            child: rig.host(
              ProjectsWindow(
                key: shown.key,
                session: shown.session,
                registry: shown.registry,
                environment: shown.environment,
                searchFocus: moved,
                windows: shown.windows,
                work: shown.work,
                onOpened: shown.onOpened,
              ),
            ),
          ),
        ),
      );
      expect(tester.state<ProjectsWindowState>(window), same(state), reason: 'the same content');
      expect(rig.searchFocus.focus, isNull);
      expect(moved.focus, state.controller.focusSearch);
    });

    testWidgets('a group toggled during a search keeps its state for when the search is cleared', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder field = find.descendant(of: rig.id('projects-search'), matching: find.byType(EditableText));

      await tester.enterText(field, 'design');
      await tester.pump();
      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      expect(find.text('design-kit'), findsOneWidget, reason: 'a search shows its groups open');

      await tester.enterText(field, '');
      await tester.pump();
      expect(find.text('MyApp'), findsOneWidget, reason: 'Mobile is still expanded');
    });
  });

  group('Add folder', () {
    testWidgets('a jj workspace is registered in the selected group and opened', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      rig.env.pickerAnswers.add('${rig.home}/new-repo');

      await tester.tap(rig.id('projects-add-directory'));
      await rig.settle(() => rig.session.current != null);

      expect(rig.repos.log, <String>[
        'detect ${rig.home}/new-repo',
        'open ${rig.home}/new-repo',
        'read ${rig.home}/new-repo',
      ]);
      expect(rig.registry.entry('${rig.home}/new-repo')!.group, 'g2');
      expect(rig.opened.single.warnings, isEmpty);
      expect(rig.env.pickerCalls.single, '${tester.view.viewId} null Add', reason: 'the panel button reads Add');
    });

    testWidgets('a cancelled picker does nothing', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      expect(rig.repos.log, isEmpty);
    });

    testWidgets('a Git repository gets the conversion sheet; Cancel changes nothing; Convert converts and opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final git = '${rig.home}/legacy';
      rig.repos.detections[git] = const RepoDetectResult(kind: RepoKind.git);
      rig.repos.creationWarnings[git] = const <ZanshinWarning>[
        ZanshinWarning(code: ZanshinWarningCode.identityMissing, message: 'Name and email not configured.'),
      ];
      final ProjectsSettings before = rig.registry.value;
      final List<String?> pickerAnswers = rig.env.pickerAnswers;
      final Finder addDirectory = rig.id('projects-add-directory');

      pickerAnswers.add(git);
      await tester.tap(addDirectory);
      await tester.pump();
      await rig.sheetIn();
      expect(find.text('Convert legacy to a jj repository?'), findsOneWidget);
      expect(find.text("jj git init --colocate '$git'"), findsOneWidget);
      expect(
        find.text('~/legacy stays a Git repository; jj joins it and shares its working copy.', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await rig.sheetOut();
      expect(rig.id('projects-offer'), findsNothing);
      expect(rig.registry.value, before);
      expect(rig.repos.log, <String>['detect $git']);

      pickerAnswers.add(git);
      await tester.tap(addDirectory);
      await tester.pump();
      await rig.sheetIn();
      await tester.tap(find.text('Convert'));
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      expect(rig.repos.log.sublist(1), <String>['detect $git', 'convert $git', 'read $git']);
      expect(rig.registry.entry(git), isNotNull);
      expect(rig.opened.single.warnings.single.message, 'Name and email not configured.');
      expect(find.text('Converted legacy'), findsNothing, reason: "the project window's toast says it");
    });

    testWidgets('a plain folder gets the init sheet with jj git init --no-colocate', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final plain = '${rig.home}/plain';
      rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
      rig.env.pickerAnswers.add(plain);

      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      expect(find.text('Create a jj repository in plain?'), findsOneWidget);
      expect(find.text("jj git init --no-colocate '$plain'"), findsOneWidget);
      expect(
        find.text('~/plain becomes a jj repository, its Git store inside .jj.', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.text('Create'));
      await rig.settle(() => rig.session.current != null);
      expect(rig.repos.log, <String>['detect $plain', 'init $plain', 'read $plain']);
    });

    testWidgets('a folder inside a repository gets the enclosing sheet; Add opens the repository', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final root = '${rig.home}/root';
      rig.repos.detections['$root/src'] = RepoDetectResult(
        kind: RepoKind.neither,
        suggestedRoot: root,
        suggestedKind: RepoKind.jj,
      );
      rig.env.pickerAnswers.add('$root/src');

      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      expect(find.text('Add the enclosing repository root?'), findsOneWidget);
      expect(
        find.text('~/root/src lies inside the jj repository at ~/root.', findRichText: true),
        findsOneWidget,
        reason: 'the chosen folder first, then the repository',
      );
      await tester.tap(find.text('Add'));
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, root);
    });

    testWidgets('a folder inside a Git repository gets the conversion sheet for that repository', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final root = '${rig.home}/legacy';
      rig.repos.detections['$root/src'] = RepoDetectResult(
        kind: RepoKind.neither,
        suggestedRoot: root,
        suggestedKind: RepoKind.git,
      );
      rig.env.pickerAnswers.add('$root/src');

      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      expect(find.text('Convert legacy to a jj repository?'), findsOneWidget);
      expect(find.text("jj git init --colocate '$root'"), findsOneWidget);
      expect(find.textContaining('lies inside the Git repository at'), findsOneWidget, reason: 'the sheet says why');
      expect(
        find.text(
          '~/legacy/src lies inside the Git repository at ~/legacy. It stays a Git repository; jj joins it and shares '
          'its working copy.',
          findRichText: true,
        ),
        findsOneWidget,
        reason: 'the chosen folder first, then the repository',
      );
      await tester.tap(find.text('Convert'));
      await rig.settle(() => rig.session.current != null);
      expect(rig.repos.log, <String>['detect $root/src', 'convert $root', 'read $root']);
      expect(rig.session.current?.path, root);
    });

    testWidgets('a path that is gone says so; a failed conversion shows its context and warnings', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Map<String, RepoDetectResult> detections = rig.repos.detections;
      final List<String?> pickerAnswers = rig.env.pickerAnswers;
      final Finder addDirectory = rig.id('projects-add-directory');
      detections['${rig.home}/gone2'] = const RepoDetectResult(kind: RepoKind.pathNotFound);
      pickerAnswers.add('${rig.home}/gone2');
      await tester.tap(addDirectory);
      await tester.pump();
      await tester.pump();
      expect(rig.failureText(), <String>['${rig.home}/gone2 does not exist.']);
      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);

      final git = '${rig.home}/broken';
      detections[git] = const RepoDetectResult(kind: RepoKind.git);
      rig.repos.creationFailures[git] = const ZanshinFfiException.withReport(
        'jj.convert_failed',
        'the import failed',
        precondition: null,
        warnings: <ZanshinWarning>[ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.')],
      );
      pickerAnswers.add(git);
      await tester.tap(addDirectory);
      await tester.pump();
      await rig.sheetIn();
      await tester.tap(find.text('Convert'));
      await tester.pump();
      await rig.sheetOut();
      expect(rig.failureText(), <String>['Conversion failed', 'the import failed', 'Failed to import refs.']);
      expect(rig.registry.entry(git), isNull);
    });

    testWidgets("a conversion that fails with a diagram of jj's: the marker stands under the part it marks, VoiceOver "
        'says the reason in words', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final git = '${rig.home}/broken';
      rig.repos.detections[git] = const RepoDetectResult(kind: RepoKind.git);
      rig.repos.creationFailures[git] = ZanshinFfiException('jj.config_error', wideJjError);
      rig.env.pickerAnswers.add(git);
      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      await tester.tap(find.text('Convert'));
      await tester.pump();
      await rig.sheetOut();

      await rig.sheetIn();
      // The sheet's panel, inside the window the dialog fills.
      final Finder panel = find.descendant(of: rig.failure, matching: find.byType(ZsSurface)).first;
      expectWideJjError(tester, panel);
      final Finder reason = find.descendant(
        of: rig.failure,
        matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)),
      );
      expect(tester.getSemantics(reason), isSemantics(isLiveRegion: true, label: wideJjErrorSpoken));
    });
  });

  group('failed opens made outside Projects (Ralph, 2026-11-01)', () {
    testWidgets("one reported while the window is up shows as its dialog: the reason, jj's hints, then its warnings", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.session.reportFailedOpen(
        '${rig.home}/code/top',
        const ProjectOpenFailed(
          'jj.jj_lib_error',
          'the store is broken',
          hints: <String>['Check the config file: /c.toml'],
          warnings: <ZanshinWarning>[
            ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.'),
          ],
        ),
      );
      await tester.pump();
      expect(rig.failureText(), <String>[
        'Could not open top',
        'the store is broken',
        'Check the config file: /c.toml',
        'Failed to import refs.',
      ]);
      expect(rig.failureButtons(), <String>['OK']);
      expect(rig.session.failedOpens.value, isEmpty, reason: 'taken: shown once');
    });

    testWidgets('without a context, the code stands above the hints; without hints, it stays out', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.session.reportFailedOpen(
        '${rig.home}/code/top',
        const ProjectOpenFailed('jj.config_error', null, hints: <String>['Check the config file: /c.toml']),
      );
      await tester.pump();
      expect(rig.failureText(), <String>['Could not open top', 'jj.config_error', 'Check the config file: /c.toml']);
      await rig.pressFailure('OK');

      rig.session.reportFailedOpen('${rig.home}/code/top', const ProjectOpenFailed('jj.jj_lib_error', null));
      await tester.pump();
      expect(rig.failureText(), <String>['Could not open top'], reason: 'as before: no hints, no code line');
    });

    testWidgets('a pending one shows when the window mounts; a missing folder says so', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.pumpWidget(const SizedBox());
      rig.session.reportFailedOpen('${rig.home}/code/gone', const ProjectNotARepo(RepoKind.pathNotFound));
      await rig.showIn(const ZsAppearance());
      expect(rig.failureText(), <String>['${rig.home}/code/gone does not exist.']);
      expect(rig.failureButtons(), <String>['OK']);
      expect(rig.session.failedOpens.value, isEmpty);
    });

    testWidgets('two from before the window mounts both show, in the order of the opens', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.pumpWidget(const SizedBox());
      rig.session
        ..reportFailedOpen('${rig.home}/code/gone', const ProjectNotARepo(RepoKind.pathNotFound))
        ..reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await rig.showIn(const ZsAppearance());

      expect(rig.failureText(), <String>['${rig.home}/code/gone does not exist.']);
      await rig.pressFailure('OK');
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);
    });

    testWidgets('one reported while another window is key waits until this window is key again', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusOther();
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await tester.pump();
      expect(rig.failure, findsNothing, reason: 'Settings or the project window is key');

      await rig.focusWindow();
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });

    testWidgets('one reported while Zanshin is in the background waits until this window is key again', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.unfocusWindow();
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await tester.pump();
      expect(rig.failure, findsNothing, reason: 'no window of the app is key');

      await rig.focusWindow();
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });

    testWidgets('a red button while one waits behind another window asks this window to the front, then shows it', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusOther();
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await tester.pump();
      expect(rig.failure, findsNothing);

      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, isEmpty, reason: 'the failure is not seen yet');
      expect(rig.windows.activated, <String>[projectsWindowKey]);
      await rig.focusWindow();
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });

    testWidgets('one reported while this window is key shows at once', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusOther();
      await rig.focusWindow();
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await tester.pump();
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });

    testWidgets('another window resigning key leaves this one key: one reported then shows at once', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.focusOther();
      await rig.focusWindow();
      // AppKit may report the old key window's resign after the new one's focus.
      await rig.unfocusOther();
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await tester.pump();
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });
  });

  group("a failure's dialog", () {
    /// Adds `~/new`, detected as [kind], and presses the offer's [button] when there is one.
    Future<void> add(_Rig rig, RepoKind kind, {String? button}) async {
      rig.repos.detections['${rig.home}/new'] = RepoDetectResult(kind: kind);
      await rig.add('${rig.home}/new');
      if (button != null) {
        await rig.pressOffer(button);
        await rig.sheetOut();
      }
    }

    Future<void> clone(_Rig rig) async {
      await rig.startClone();
      rig.repos.cloneGate!.complete();
    }

    const failure = ZanshinFfiException('jj.io_error', 'Permission denied');
    const reason = <String>['Permission denied'];
    for (final (String what, String title, List<String> lines, Future<void> Function(_Rig rig) act)
        in <(String, String, List<String>, Future<void> Function(_Rig rig))>[
          (
            'a clone into a folder that is not empty',
            'Clone failed',
            const <String>['Destination path exists and is not an empty directory'],
            (rig) {
              rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.destination_not_empty');
              return clone(rig);
            },
          ),
          (
            'a clone that failed with a hint and a warning',
            'Clone failed',
            const <String>['no route', 'Check your network.', 'Failed to import refs.'],
            (rig) {
              rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException.withReport(
                'jj.network_error',
                'no route',
                precondition: null,
                hints: <String>['Check your network.'],
                warnings: <ZanshinWarning>[
                  ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.'),
                ],
              );
              return clone(rig);
            },
          ),
          (
            'a project that did not open',
            'Could not open new',
            reason,
            (rig) {
              rig.repos.openFailures['${rig.home}/new'] = failure;
              return add(rig, RepoKind.jj);
            },
          ),
          (
            'a repository that was not created',
            _en.projectsInitFailed,
            reason,
            (rig) {
              rig.repos.creationFailures['${rig.home}/new'] = failure;
              return add(rig, RepoKind.neither, button: 'Create');
            },
          ),
          (
            'a conversion that failed',
            'Conversion failed',
            reason,
            (rig) {
              rig.repos.creationFailures['${rig.home}/new'] = failure;
              return add(rig, RepoKind.git, button: 'Convert');
            },
          ),
          (
            'a folder that does not exist',
            '/new does not exist.',
            const <String>[],
            (rig) => add(rig, RepoKind.pathNotFound),
          ),
        ]) {
      testWidgets('$what shows its title and reason with OK; ↩ closes it', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await act(rig);
        await rig.settle(() => rig.failure.evaluate().isNotEmpty);
        await rig.sheetIn();

        final shown = title.startsWith('/') ? '${rig.home}$title' : title;
        expect(rig.failureText(), <String>[shown, ...lines]);
        expect(rig.failureButtons(), <String>['OK']);
        expect(_focusOf(tester, 'OK').hasPrimaryFocus, isTrue);

        await rig.key(LogicalKeyboardKey.enter);
        await rig.sheetOut();
        expect(rig.failure, findsNothing);
      });
    }

    for (final (String way, Future<void> Function(_Rig rig) close) in <(String, Future<void> Function(_Rig rig))>[
      ('OK', (rig) => rig.pressFailure('OK')),
      ('Esc', (rig) => rig.key(LogicalKeyboardKey.escape)),
    ]) {
      testWidgets('$way closes it', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
        await rig.sheetIn();
        expect(rig.failure, findsOneWidget);

        await close(rig);
        await rig.sheetOut();
        expect(rig.failure, findsNothing);
        expect(rig.windows.closed, isEmpty);
      });
    }

    testWidgets('a reason longer than the window scrolls; the button stays in view', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(size: const Size(680, 440));
      rig.session.reportFailedOpen(
        rig.top,
        ProjectOpenFailed(
          'jj.jj_lib_error',
          'the store is broken',
          hints: <String>[for (var i = 1; i <= 40; i++) 'Failed to import ref $i.'],
        ),
      );
      await rig.sheetIn();

      expect(tester.takeException(), isNull, reason: 'no overflow');
      final Finder button = find.descendant(of: rig.failure, matching: find.widgetWithText(ZsButton, 'OK'));
      expect(tester.getRect(button).bottom, lessThan(440));
      final Finder last = find.text('Failed to import ref 40.');
      expect(tester.getRect(last).top, greaterThan(tester.getRect(button).bottom));
      await tester.ensureVisible(last);
      await tester.pump();
      expect(tester.getRect(last).bottom, lessThan(tester.getRect(button).top));
      // Past the scroll bar's hide delay.
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a Finder drop waits for its answer, as behind an offer', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await rig.sheetIn();
      final added = '${rig.home}/new';

      shell.folderDragHandler!(
        FolderDragEntered(
          viewId: tester.view.viewId,
          position: tester.getCenter(rig.row('MOBILE')),
          paths: <String>[added],
        ),
      );
      await tester.pump();
      expect(find.text('Drop to add folder'), findsNothing);
      expect(rig.repos.log, isEmpty);
    });

    testWidgets('a refused clone keeps the URL and the destination as typed', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final destination = '${rig.home}/full';
      rig.repos.creationFailures[destination] = const ZanshinFfiException('jj.destination_not_empty');
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      final Finder url = find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText));
      final Finder folder = find.descendant(
        of: rig.id('projects-clone-destination'),
        matching: find.byType(EditableText),
      );
      await tester.enterText(url, 'https://example.com/repo.git');
      await tester.enterText(folder, destination);
      await tester.pump();
      await tester.tap(rig.id('projects-clone-submit'));
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      await rig.pressFailure('OK');

      expect(tester.widget<EditableText>(url).controller.text, 'https://example.com/repo.git');
      expect(tester.widget<EditableText>(folder).controller.text, destination);
    });
  });

  group('a broken config file', () {
    const file = '/c/repos/top/config.toml';
    const userFile = '/c/config.toml';
    const hint = 'Check the config file: $file';
    const open = 'Open config file';

    /// The shown dialog's lines that name [text].
    List<String> naming(_Rig rig, String text) => rig.failureText().where((line) => line.contains(text)).toList();

    /// The rig whose project `top` does not open because of [broken], with its dialog up.
    Future<_Rig> failed(
      WidgetTester tester, {
      ZanshinFfiException? broken,
      String? openUnderHome,
    }) async {
      final rig = _Rig(tester);
      await rig.pump(openUnderHome: openUnderHome);
      rig.repos.openFailures[rig.top] = broken ?? _brokenFile(file);
      await rig.doubleClick('top');
      await rig.settle(() => find.text('Could not open top').evaluate().isNotEmpty);
      return rig;
    }

    Future<void> save(_Rig rig, String file) async {
      await rig.tester.runAsync(() => rig.session.configFileSaved(file));
      await rig.tester.pump();
      await rig.tester.pump();
    }

    /// Removes the project at [path] from the list by the menu of its [row].
    Future<void> remove(_Rig rig, int row, String path) async {
      await rig.askRemove(row);
      await rig.answer('Remove');
      await rig.settle(() => rig.registry.entry(path) == null);
    }

    for (final (String way, Future<void> Function(_Rig rig) act) in <(String, Future<void> Function(_Rig rig))>[
      ('from Projects', (rig) => rig.doubleClick('top')),
      (
        "from File › Open Recent or the project menu's recents",
        (rig) => openRecentProject(rig.session, rig.actions, rig.top),
      ),
      ('at the start of the app', (rig) => rig.session.reopenLast()),
    ]) {
      testWidgets("an open $way keeps its title and jj's text, names the file and leads to it", (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        rig.repos.openFailures[rig.top] = _brokenFile(file);
        // The project the app had open last, for its start.
        await tester.runAsync(() => rig.registry.setOpen(rig.top));
        await tester.runAsync(() => act(rig));
        await tester.pump();

        expect(naming(rig, 'Could not open top'), hasLength(1));
        expect(naming(rig, 'TOML parse error at line 2, column 6'), hasLength(1));
        expect(naming(rig, 'unclosed table, expected `]`'), hasLength(1));
        expect(naming(rig, file), <String>[hint], reason: "jj's hint names the file; no second line does");
        expect(
          rig.failureText().where((line) => line.isEmpty || line.endsWith('\n')),
          isEmpty,
          reason: "the line break that ends jj's text adds no empty line",
        );

        expect(rig.failureButtons(), <String>['Cancel', open]);
        await rig.pressFailure(open);
        expect(rig.actions.configFiles, <ProjectConfigFile>[(root: rig.top, file: file, name: 'top')]);
        expect(rig.actions.settings, isEmpty);
      });
    }

    testWidgets('↩ presses Open config file; Settings is asked for the file only once the dialog is gone', (
      tester,
    ) async {
      final _Rig rig = await failed(tester);
      await rig.sheetIn();
      expect(_focusOf(tester, open).hasPrimaryFocus, isTrue);

      await rig.key(LogicalKeyboardKey.enter);
      expect(rig.failure, findsOneWidget, reason: 'it plays its exit');
      expect(rig.actions.configFiles, isEmpty);
      await rig.sheetOut();
      expect(rig.failure, findsNothing);
      expect(rig.actions.configFiles, hasLength(1));
    });

    testWidgets("the button leads to the user's file when that one is broken", (tester) async {
      final _Rig rig = await failed(tester, broken: _brokenFile(userFile, scope: ConfigScope.user));

      await rig.pressFailure(open);

      expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
      expect(rig.actions.configFiles, isEmpty);
    });

    testWidgets('a file Settings does not edit is named, with only OK; another failure names none', (tester) async {
      final _Rig rig = await failed(tester, broken: _brokenFile(file, scope: null, hints: const <String>[]));
      expect(naming(rig, file), <String>[file], reason: 'no hint names it');
      expect(rig.failureButtons(), <String>['OK']);
      await rig.pressFailure('OK');

      rig.repos.openFailures[rig.top] = const ZanshinFfiException('jj.jj_lib_error', 'the store is broken');
      await rig.doubleClick('top');
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
      expect(rig.failureButtons(), <String>['OK']);
    });

    testWidgets('saving the repaired file opens the project, and the open is reported once', (tester) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      rig.repos.openFailures.clear();

      await save(rig, userFile);
      expect(rig.session.current, isNull, reason: 'another file');

      await save(rig, file);
      expect(rig.session.current?.path, rig.top);
      expect(rig.failure, findsNothing);
      expect(rig.opened, hasLength(1), reason: 'the window closes as after any open');
    });

    testWidgets('saving the repaired file before the dialog is gone opens nothing: the repair starts with Settings', (
      tester,
    ) async {
      final _Rig rig = await failed(tester);
      await rig.sheetIn();
      await rig.key(LogicalKeyboardKey.enter);
      rig.repos.openFailures.clear();
      expect(rig.session.repair.value, isNull);
      await save(rig, file);
      expect(rig.session.current, isNull);
      await rig.sheetOut();
      expect(rig.session.repair.value?.file, file);
    });

    testWidgets('removing another project leaves the repair: saving the file still opens the project', (tester) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      await remove(rig, 6, '${rig.home}/code/gone');

      rig.repos.openFailures.clear();
      // Not by `save`: its writes would wait in real time for the removal's, which ended in the fake zone.
      unawaited(rig.session.configFileSaved(file));
      await rig.settle(() => rig.session.current?.path == rig.top);
    });

    testWidgets(
      "OK on another project's failure that waited already leaves the repair: saving the file still opens the "
      'project',
      (tester) async {
        final _Rig rig = await failed(tester);
        rig.session.reportFailedOpen(
          '${rig.home}/code/work/api-server',
          const ProjectOpenFailed('jj.x', 'no operation'),
        );
        await rig.pressFailure(open);
        await rig.backFromSettings();
        expect(rig.failureText().first, 'Could not open api-server');
        await rig.pressFailure('OK');

        rig.repos.openFailures.clear();
        await save(rig, file);
        expect(rig.session.current?.path, rig.top);
      },
    );

    testWidgets(
      'after Open config file the next dialog waits for another window to take the keyboard, then for this one',
      (tester) async {
        final _Rig rig = await failed(tester);
        rig.session.reportFailedOpen('${rig.home}/code/gone', const ProjectOpenFailed('jj.x', 'gone'));
        await rig.pressFailure(open);
        expect(rig.failure, findsNothing, reason: 'Settings is not key yet');

        // AppKit gives the key back to this window as the dialog's window closes, before Settings shows.
        await rig.focusWindow();
        expect(rig.failure, findsNothing, reason: 'Settings is about to come in front');
        await rig.focusOther();
        expect(rig.failure, findsNothing, reason: 'Settings is key');

        await rig.focusWindow();
        expect(rig.failureText(), <String>['Could not open gone', 'gone']);
      },
    );

    testWidgets('after Open config file the next dialog shows when the user leaves this window for another app and '
        'comes back, as when Settings never came in front', (tester) async {
      final _Rig rig = await failed(tester);
      rig.session.reportFailedOpen('${rig.home}/code/gone', const ProjectOpenFailed('jj.x', 'gone'));
      await rig.pressFailure(open);
      await rig.focusWindow();
      await rig.unfocusWindow();
      expect(rig.failure, findsNothing);

      await rig.focusWindow();
      expect(rig.failureText(), <String>['Could not open gone', 'gone']);
    });

    testWidgets('a red button after Open config file, before another window took the keyboard, shows the next dialog', (
      tester,
    ) async {
      final _Rig rig = await failed(tester);
      rig.session.reportFailedOpen('${rig.home}/code/gone', const ProjectOpenFailed('jj.x', 'gone'));
      await rig.pressFailure(open);
      expect(rig.failure, findsNothing);

      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, isEmpty, reason: 'the failure is not seen yet');
      expect(rig.failureText(), <String>['Could not open gone', 'gone']);
    });

    testWidgets('a first failure after the waiting ones went shows at once, also right after Open config file', (
      tester,
    ) async {
      final _Rig rig = await failed(tester);
      rig.session.reportFailedOpen('${rig.home}/code/gone', const ProjectOpenFailed('jj.x', 'gone'));
      await rig.pressFailure(open);
      await remove(rig, 6, '${rig.home}/code/gone');
      expect(rig.failure, findsNothing, reason: 'the waiting failure went with its project');

      rig.session.reportFailedOpen('${rig.home}/code/work/api-server', const ProjectOpenFailed('jj.x', 'no operation'));
      await tester.pump();
      expect(rig.failureText(), <String>['Could not open api-server', 'no operation']);
    });

    testWidgets('a save that opens the repaired project brings no dialog over the project window; the next one waits '
        'for this window', (tester) async {
      final _Rig rig = await failed(tester);
      rig.session.reportFailedOpen('${rig.home}/code/gone', const ProjectOpenFailed('jj.x', 'gone'));
      await rig.pressFailure(open);
      await rig.focusWindow();
      await rig.focusOther();
      rig.repos.openFailures.clear();
      await save(rig, file);
      expect(rig.session.current?.path, rig.top);
      // The project window comes in front.
      await rig.focusOther();
      expect(rig.failure, findsNothing);
      expect(rig.opened, isEmpty, reason: 'a failure waits');

      await rig.focusWindow();
      expect(rig.failureText(), <String>['Could not open gone', 'gone']);
    });

    for (final (String end, bool broken) in <(String, bool)>[('Cancel', true), ('OK', false), ('Esc', false)]) {
      testWidgets('$end in the next dialog leaves Settings where it is', (tester) async {
        final _Rig rig = await failed(tester);
        rig.session.reportFailedOpen(
          '${rig.home}/code/work/api-server',
          ProjectOpenFailed(
            'jj.x',
            'no operation',
            configFault: broken ? const ConfigFault(path: userFile, scope: ConfigScope.user) : null,
          ),
        );
        await rig.pressFailure(open);
        await rig.backFromSettings();
        expect(rig.failureText().first, 'Could not open api-server');

        if (end == 'Esc') {
          await rig.sheetIn();
          await rig.key(LogicalKeyboardKey.escape);
          await rig.sheetOut();
        } else {
          await rig.pressFailure(end);
        }
        await rig.focusWindow();
        expect(rig.failure, findsNothing);
        expect(rig.actions.settings, isEmpty, reason: 'Settings is not brought to the front');
        expect(rig.actions.configFiles, hasLength(1), reason: 'the file opened once');
      });
    }

    testWidgets('a clone, also one that is cancelled, leaves the repair: saving the file still opens the project', (
      tester,
    ) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      await rig.startClone();
      expect(rig.progress(), findsOneWidget, reason: 'the clone runs');
      await tester.tap(rig.id('projects-clone-cancel'));
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      expect(rig.repos.log, contains('cancel clone'));

      rig.repos.openFailures.clear();
      await save(rig, file);
      expect(rig.session.current?.path, rig.top);
    });

    testWidgets('a clone that is only listed leaves the repair of another project: saving the file still opens that '
        'project', (tester) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      await rig.startClone();
      final other = '${rig.home}/other';
      rig.repos.detections[other] = const RepoDetectResult(kind: RepoKind.neither);
      await rig.add(other);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect((rig.registry.entry('${rig.home}/repo') != null, rig.session.current), (true, null), reason: 'listed');

      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      rig.repos.openFailures.clear();
      // Not by `save`: its writes would wait in real time for the listing's, which ended in the fake zone.
      unawaited(rig.session.configFileSaved(file));
      await rig.settle(() => rig.session.current?.path == rig.top);
    });

    testWidgets(
      'a project that still does not open shows the new reason and leads to its file; until then another save '
      'of the first file tries again',
      (tester) async {
        final _Rig rig = await failed(tester);
        await rig.pressFailure(open);
        rig.repos.openFailures[rig.top] = _brokenFile(userFile, scope: ConfigScope.user);

        await save(rig, file);
        expect(rig.failureText().first, 'Could not open top');
        expect((naming(rig, userFile).length, naming(rig, file).length), (1, 0));
        expect(rig.opened, isEmpty);
        rig.repos.log.clear();
        await save(rig, file);
        expect(rig.repos.log, <String>['detect ${rig.top}', 'open ${rig.top}']);

        await rig.pressFailure(open);
        expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
        await rig.backFromSettings();
        expect(naming(rig, userFile), hasLength(1), reason: "the second save's failure follows");
        rig.repos.openFailures.clear();
        await save(rig, userFile);
        expect(rig.session.current?.path, rig.top);
        await rig.sheetOut();
        expect(rig.failure, findsNothing);
      },
    );

    testWidgets("a save that repairs the project while its 'still broken' dialog is open takes that dialog away, then "
        'the window ends', (tester) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      await save(rig, file);
      await rig.sheetIn();
      expect(rig.failureText().first, 'Could not open top');

      rig.repos.openFailures.clear();
      await save(rig, file);
      expect(rig.session.current?.path, rig.top);
      expect(rig.opened, isEmpty, reason: 'the dialog still leaves');
      await rig.sheetOut();
      expect(rig.failure, findsNothing);
      expect(rig.opened, hasLength(1));
    });

    testWidgets('a save that repairs the project while its dialog leaves after Open config file: Settings is not asked '
        'again', (tester) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      await save(rig, file);
      await rig.sheetIn();

      rig.repos.openFailures.clear();
      await rig.key(LogicalKeyboardKey.enter);
      await save(rig, file);
      expect((rig.failure.evaluate().length, rig.session.current?.path), (1, rig.top), reason: 'the dialog leaves');
      await rig.sheetOut();
      expect(rig.failure, findsNothing);
      expect(rig.actions.configFiles, hasLength(1));
      expect(rig.session.repair.value, isNull);
    });

    testWidgets('with another project open a save keeps that project, and the repaired one opens when picked', (
      tester,
    ) async {
      final _Rig rig = await failed(tester, openUnderHome: 'code/work/api-server');
      await rig.pressFailure(open);
      rig.repos.openFailures.clear();

      await save(rig, file);
      expect(rig.failure, findsNothing);
      expect(rig.session.current?.path, '${rig.home}/code/work/api-server');
      expect(rig.opened, isEmpty);

      await rig.doubleClick('top');
      await rig.settle(() => rig.session.current?.path == rig.top);
    });

    testWidgets('with another project open, a save of the first file leaves the dialog about a second one', (
      tester,
    ) async {
      final _Rig rig = await failed(tester, openUnderHome: 'code/work/api-server');
      await rig.pressFailure(open);
      rig.repos.openFailures[rig.top] = _brokenFile(userFile, scope: ConfigScope.user);
      await rig.doubleClick('top');
      await rig.settle(() => naming(rig, userFile).isNotEmpty);

      await save(rig, file);
      expect(naming(rig, userFile), hasLength(1), reason: 'that file is still broken');

      await rig.pressFailure(open);
      expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
    });

    testWidgets('a new project keeps its group through a save that does not repair it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final added = '${rig.home}/new';
      rig.repos.openFailures[added] = _brokenFile(file);
      rig.env.pickerAnswers.add(added);
      await tester.tap(find.text('WORK'));
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await tester.pump();
      await rig.pressFailure(open);
      rig.repos.openFailures[added] = _brokenFile(userFile, scope: ConfigScope.user);
      await save(rig, file);
      await rig.pressFailure(open);
      rig.repos.openFailures.clear();

      await save(rig, userFile);

      expect(rig.registry.entry(added)?.group, 'g1');
    });

    testWidgets('a folder dropped between rows keeps its place through a save that does not repair it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final added = '${rig.home}/new';
      rig.repos.openFailures[added] = _brokenFile(file);
      final Offset beforeTop = tester.getRect(rig.row('top')).topCenter + const Offset(0, 2);
      final int view = tester.view.viewId;
      shell.folderDragHandler!(FolderDragEntered(viewId: view, position: beforeTop, paths: <String>[added]));
      await tester.pump();
      shell.folderDragHandler!(FolderDropped(viewId: view, position: beforeTop, paths: <String>[added]));
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      await rig.pressFailure(open);
      rig.repos.openFailures[added] = _brokenFile(userFile, scope: ConfigScope.user);
      await save(rig, file);
      await rig.pressFailure(open);
      rig.repos.openFailures.clear();

      await save(rig, userFile);

      expect((rig.registry.entry(added)?.order, rig.registry.entry(rig.top)?.order), (1, 2));
    });

    testWidgets('an enclosing repository that did not open opens once its file is repaired', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final root = '${rig.home}/root';
      rig.repos.detections['$root/src'] = RepoDetectResult(
        kind: RepoKind.neither,
        suggestedRoot: root,
        suggestedKind: RepoKind.jj,
      );
      rig.repos.openFailures[root] = _brokenFile(file);
      rig.env.pickerAnswers.add('$root/src');
      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      await tester.tap(find.text('Add'));
      await tester.pump();
      await rig.sheetOut();
      await rig.pressFailure(open);
      expect(rig.actions.configFiles, <ProjectConfigFile>[(root: root, file: file, name: 'root')]);
      rig.repos.openFailures.clear();

      await save(rig, file);

      expect(rig.session.current?.path, root);
    });

    for (final (String end, Future<void> Function(_Rig rig) act) in <(String, Future<void> Function(_Rig rig))>[
      ('Cancel', (rig) => rig.pressFailure('Cancel')),
      (
        'Esc',
        (rig) async {
          await rig.sheetIn();
          await rig.key(LogicalKeyboardKey.escape);
          await rig.sheetOut();
        },
      ),
      (
        'a save that did not repair it and Cancel',
        (rig) async {
          await rig.pressFailure(open);
          await save(rig, file);
          await rig.pressFailure('Cancel');
        },
      ),
      (
        'Open config file and the end of the window',
        (rig) async {
          await rig.pressFailure(open);
          await rig.tester.pumpWidget(const SizedBox.shrink());
        },
      ),
      (
        'Open config file and a failure of another project',
        (rig) async {
          await rig.pressFailure(open);
          rig.repos.openFailures['${rig.home}/code/work/api-server'] = const ZanshinFfiException('jj.jj_lib_error');
          await rig.doubleClick('api-server');
          expect(rig.failureText(), <String>['Could not open api-server']);
        },
      ),
      (
        'Open config file and Remove from list',
        (rig) async {
          await rig.pressFailure(open);
          await remove(rig, 5, rig.top);
        },
      ),
      (
        'Open config file, OK under the dialog about its missing folder',
        (rig) async {
          await rig.pressFailure(open);
          rig.repos.detections[rig.top] = const RepoDetectResult(kind: RepoKind.pathNotFound);
          await save(rig, file);
          expect(rig.failureText(), <String>['${rig.top} does not exist.']);
          await rig.pressFailure('OK');
          rig.repos.detections.clear();
        },
      ),
    ]) {
      testWidgets('after $end, a save opens nothing', (tester) async {
        final _Rig rig = await failed(tester);
        await act(rig);
        await tester.pump();
        expect(find.text('Could not open top'), findsNothing);
        rig.repos
          ..openFailures.clear()
          ..log.clear();

        await save(rig, file);

        expect(rig.repos.log, isEmpty);
        expect(rig.session.current, isNull);
        expect(rig.registry.entry(rig.top)?.lastOpened, isNull);
      });
    }

    for (final (String cause, String suffix, ProjectOpenOutcome outcome)
        in const <(String, String, ProjectOpenOutcome)>[
          (
            'a broken file',
            '',
            ProjectOpenFailed(
              'jj.config_error',
              'broken',
              configFault: ConfigFault(path: file, scope: ConfigScope.repo),
            ),
          ),
          ('anything else', '', ProjectOpenFailed('jj.jj_lib_error', 'the store is broken')),
          ('its missing folder', '', ProjectNotARepo(RepoKind.pathNotFound)),
          ('its missing folder in another spelling', '/', ProjectNotARepo(RepoKind.pathNotFound)),
        ]) {
      testWidgets('removing a project takes a waiting failure about $cause away, and no other', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await rig.askRemove(5);
        rig.session.reportFailedOpen('${rig.top}$suffix', outcome);
        await tester.pump();
        rig.session.reportFailedOpen('${rig.home}/code/work/api-server', const ProjectOpenFailed('jj.x', 'other'));
        await tester.pump();
        expect(rig.failure, findsNothing, reason: 'the question is open');

        await rig.answer('Remove');
        await rig.settle(() => rig.registry.entry(rig.top) == null);

        expect(rig.failureText(), <String>['Could not open api-server', 'other']);
        await rig.pressFailure('OK');
        expect(rig.failure, findsNothing);
      });
    }

    testWidgets('removing a project takes the waiting failure of a clone refused for its folder away', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures[rig.top] = const ZanshinFfiException('jj.destination_not_empty');
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      for (final (String field, String text) in <(String, String)>[
        ('url', 'https://example.com/repo.git'),
        ('destination', rig.top),
      ]) {
        await tester.enterText(
          find.descendant(of: rig.id('projects-clone-$field'), matching: find.byType(EditableText)),
          text,
        );
        await tester.pump();
      }
      rig.repos.cloneGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      await rig.askRemove(5);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect(rig.failure, findsNothing, reason: 'the question is open');
      await rig.answer('Remove');
      await rig.settle(() => rig.registry.entry(rig.top) == null);

      expect(rig.failure, findsNothing);
    });

    testWidgets('removing another project leaves the waiting failure about a folder that is gone', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.askRemove(6);
      rig.session.reportFailedOpen(rig.top, const ProjectNotARepo(RepoKind.pathNotFound));
      await tester.pump();

      await rig.answer('Remove');
      await rig.settle(() => rig.registry.entry('${rig.home}/code/gone') == null);

      expect(rig.failureText(), <String>['${rig.top} does not exist.']);
    });

    testWidgets('a clone that is only listed takes the waiting failure that its folder does not exist away', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final path = '${rig.home}/repo';
      await rig.startClone();
      await rig.askRemove(6);
      rig.session.reportFailedOpen(path, const ProjectNotARepo(RepoKind.pathNotFound));
      await tester.pump();

      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect((rig.registry.entry(path) != null, rig.session.current), (true, null), reason: 'listed');
      await rig.answer('Cancel');
      expect(rig.failure, findsNothing);
    });

    testWidgets('a project whose folder is gone at the save opens at a later save, once the folder is back', (
      tester,
    ) async {
      final _Rig rig = await failed(tester);
      await rig.pressFailure(open);
      rig.repos.detections[rig.top] = const RepoDetectResult(kind: RepoKind.pathNotFound);
      await save(rig, file);
      expect(rig.failureText(), <String>['${rig.top} does not exist.']);

      rig.repos
        ..detections.clear()
        ..openFailures.clear();
      await save(rig, file);

      expect(rig.session.current?.path, rig.top);
      await rig.sheetOut();
      expect(rig.failure, findsNothing);
      expect(rig.opened, hasLength(1));
    });

    for (final (String what, RepoKind kind, String confirm, String title) in <(String, RepoKind, String, String)>[
      ('conversion', RepoKind.git, 'Convert', 'Conversion failed'),
      ('new project', RepoKind.neither, 'Create', _en.projectsInitFailed),
    ]) {
      testWidgets('a failed $what leads to the file; saving it repeats nothing', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        final path = '${rig.home}/new';
        rig.repos.detections[path] = RepoDetectResult(kind: kind);
        rig.repos.creationFailures[path] = _brokenFile(userFile, scope: ConfigScope.user);
        rig.env.pickerAnswers.add(path);
        await tester.tap(rig.id('projects-add-directory'));
        await tester.pump();
        await rig.sheetIn();
        await tester.tap(find.descendant(of: rig.id('projects-offer'), matching: find.text(confirm)));
        await tester.pump();
        await rig.sheetOut();
        expect(rig.failureText().first, title);
        await rig.pressFailure(open);
        expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
        rig.repos
          ..creationFailures.clear()
          ..log.clear();

        await save(rig, userFile);

        expect(rig.failure, findsNothing);
        expect(rig.repos.log, isEmpty);
      });
    }

    testWidgets('a failed clone leads to the file; saving it repeats nothing and keeps the form', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = _brokenFile(userFile, scope: ConfigScope.user);
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      final Finder url = find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText));
      await tester.enterText(url, 'https://example.com/repo');
      await tester.pump();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      await tester.pump();
      expect(rig.failureText().first, 'Clone failed');
      await rig.pressFailure(open);
      rig.repos
        ..creationFailures.clear()
        ..log.clear();

      await save(rig, userFile);

      expect(rig.failure, findsNothing);
      expect(rig.repos.log, isEmpty);
      expect(tester.widget<EditableText>(url).controller.text, 'https://example.com/repo');
    });

    testWidgets('cloning again before the file is repaired fails on it again and leads to it again', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = _brokenFile(userFile, scope: ConfigScope.user);
      await rig.startClone();
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      await rig.pressFailure(open);

      rig.repos.cloneGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      expect(rig.progress(), findsOneWidget, reason: 'the second clone runs');
      expect(rig.failure, findsNothing);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      await rig.pressFailure(open);
      expect(rig.actions.settings, hasLength(2));
    });

    for (final work in const <_Work>[_Work.creation, _Work.conversion]) {
      testWidgets('a ${work.name} whose Retry fails on the broken file after the sheet is gone leads to the file', (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump(openUnderHome: 'code/work/api-server');
        await rig.startCreationWithoutOffer(work: work);
        expect(rig.failure, findsNothing);
        rig.repos.creationFailures[rig.made(work)] = _brokenFile(userFile, scope: ConfigScope.user);
        rig.through(work);
        await rig.settle(() => rig.failure.evaluate().isNotEmpty);

        await rig.pressFailure(open);
        expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
      });
    }

    testWidgets('without window actions there is only OK', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(callbacks: false);
      rig.repos.openFailures[rig.top] = _brokenFile(file);
      await rig.doubleClick('top');

      expect(naming(rig, hint), hasLength(1));
      expect(rig.failureButtons(), <String>['OK']);
    });
  });

  group('failures and listed projects one after another', () {
    const userFile = '/c/config.toml';
    const importFailed = 'Failed to import refs.';
    const broken = ProjectOpenFailed('jj.jj_lib_error', 'the store is broken');
    final Finder leaveFailed = find.text('The clone failed. Close anyway?');

    List<ZanshinWarning> warnings(List<String> texts) => <ZanshinWarning>[
      for (final text in texts) ZanshinWarning(code: 'jj.git_import_failed', message: text),
    ];

    /// Opens the project [name], whose open fails.
    Future<void> failOpen(_Rig rig, String name) async {
      await rig.doubleClick(name);
      await rig.settle(() => find.text('Could not open $name').evaluate().isNotEmpty);
    }

    /// Drops [names], folders under the home folder, from Finder on a group.
    void drop(_Rig rig, List<String> names) => shell.folderDragHandler!(
      FolderDropped(
        viewId: rig.tester.view.viewId,
        position: rig.tester.getCenter(rig.row('MOBILE')),
        paths: <String>[for (final name in names) '${rig.home}/$name'],
      ),
    );

    /// Has a clone fail with [failure] under "Close while the clone runs?", and leaves the sheet with that failure.
    Future<void> failUnderClose(
      _Rig rig, {
      ZanshinFfiException failure = const ZanshinFfiException('jj.network_error', 'no route'),
    }) async {
      rig.repos.creationFailures['${rig.home}/repo'] = failure;
      await rig.startClone();
      rig.redButton();
      await rig.choose('Wait and Close');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => leaveFailed.evaluate().isNotEmpty);
      expect(rig.failure, findsNothing, reason: 'the leave sheet shows it');
    }

    testWidgets("Wait and Open: the failed open's dialog shows once the leave sheet is gone; the listed clone's "
        'warnings go to the project window', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos
        ..creationWarnings['${rig.home}/repo'] = warnings(<String>[importFailed])
        ..openFailures[rig.top] = const ZanshinFfiException('jj.jj_lib_error', 'the store is broken');
      await rig.startClone();
      await rig.doubleClick('top');
      await rig.choose('Wait and Open');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.repos.log.contains('open ${rig.top}'));
      await tester.pump();
      expect(rig.sheets(), <String>['leave-sheet'], reason: 'it plays its exit');
      expect(rig.failure, findsNothing);
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      expect(rig.sheets(), isEmpty);
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
      expect(rig.listed(), <String>['Cloned repo']);
    });

    testWidgets("a failure behind a list question shows once that question's dialog is gone", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.askRemove(6);
      rig.session.reportFailedOpen(rig.top, broken);
      await tester.pump();
      expect(rig.failure, findsNothing);

      await rig.answer('Cancel');
      expect(rig.id('projects-question'), findsNothing);
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });

    testWidgets('a clone that fails while the folder picker is open shows its dialog once the picker is cancelled', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();
      final Completer<void> picker = rig.env.pickerGate = Completer<void>();
      await tester.tap(rig.id('projects-add-directory'));
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect(rig.failure, findsNothing);

      picker.complete();
      await rig.sheetIn();
      expect(rig.failureText(), <String>['Clone failed', 'no route']);
    });

    testWidgets("a failure behind the clone form's folder picker shows once the picker is cancelled", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      final Completer<void> picker = rig.env.pickerGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-choose'));
      rig.session.reportFailedOpen(rig.top, broken);
      await rig.sheetIn();
      expect(rig.failure, findsNothing);

      picker.complete();
      await rig.sheetIn();
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
    });

    testWidgets('a folder picker that ends after the window is gone shows nothing', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Completer<void> picker = rig.env.pickerGate = Completer<void>();
      await tester.tap(rig.id('projects-add-directory'));
      rig.session.reportFailedOpen(rig.top, broken);
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());

      picker.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets("an open from outside the window takes that project's failure away; the next one shows", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.session
        ..reportFailedOpen(rig.top, broken)
        ..reportFailedOpen('${rig.home}/code/work/api-server', broken);
      await rig.sheetIn();
      expect(rig.failureText().first, 'Could not open top');

      await tester.runAsync(() => rig.session.open(rig.top));
      await rig.sheetOut();
      expect(rig.failureText().first, 'Could not open api-server');
    });

    testWidgets('a clone refused for the folder of a listed project keeps its dialog when that project opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures[rig.top] = const ZanshinFfiException('jj.destination_not_empty');
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      for (final (String field, String text) in <(String, String)>[
        ('url', 'https://example.com/repo.git'),
        ('destination', rig.top),
      ]) {
        await tester.enterText(
          find.descendant(of: rig.id('projects-clone-$field'), matching: find.byType(EditableText)),
          text,
        );
        await tester.pump();
      }
      await tester.tap(rig.id('projects-clone-submit'));
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      await tester.runAsync(() => rig.session.open(rig.top));
      await rig.sheetOut();
      expect(rig.session.current?.path, rig.top);
      expect(rig.failureText().first, 'Clone failed');
    });

    testWidgets("a failure behind an offer shows once the offer is gone, and the offer's own failure after it", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/plain'] = const ZanshinFfiException('jj.io_error', 'Permission denied');
      await rig.startCreation(
        RepoKind.neither,
        'Create',
        first: () async {
          rig.session.reportFailedOpen(rig.top, broken);
          await tester.pump();
          expect(rig.failure, findsNothing);
        },
      );
      rig.repos.creationGate!.complete();
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      expect(rig.sheets(), isEmpty);
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
      await rig.pressFailure('OK');
      expect(rig.failureText(), <String>[_en.projectsInitFailed, 'Permission denied']);
      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);
    });

    testWidgets("an offer that comes while a failure's dialog is open shows after it", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final other = '${rig.home}/other';
      rig.repos
        ..detections[other] = const RepoDetectResult(kind: RepoKind.neither)
        ..detectGate = Completer<void>();
      await rig.add(other);
      rig.session.reportFailedOpen(rig.top, broken);
      await rig.sheetIn();
      rig.repos.detectGate!.complete();
      await rig.sheetIn();
      expect(rig.sheets(), isEmpty);
      expect(rig.failure, findsOneWidget);

      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);
      await rig.sheetIn();
      expect(rig.sheets(), <String>['projects-offer']);
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
    });

    testWidgets('dropped folders that fail show their dialogs in order; the window ends after the last one', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos
        ..detections['${rig.home}/plain'] = const RepoDetectResult(kind: RepoKind.neither)
        ..detectFailures['${rig.home}/three'] = const ZanshinFfiException('jj.detect_failed', 'second')
        ..detectFailures['${rig.home}/four'] = const ZanshinFfiException('jj.detect_failed', 'third');
      drop(rig, <String>['plain', 'three', 'four']);
      await rig.sheetIn();
      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      expect(rig.failureText(), <String>['Could not open three', 'second']);
      await rig.pressFailure('OK');
      expect(rig.failureText(), <String>['Could not open four', 'third']);
      expect(rig.opened, isEmpty, reason: 'the open would close the window');
      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/plain'));
    });

    testWidgets('Open config file in the last dialog after a dropped folder opened: Settings is asked for the file '
        'after the open is reported', (tester) async {
      final rig = _Rig(tester);
      var askedBefore = -1;
      rig.whenOpened = (_) => askedBefore = rig.actions.settings.length;
      await rig.pump();
      rig.repos
        ..detections['${rig.home}/plain'] = const RepoDetectResult(kind: RepoKind.neither)
        ..detectFailures['${rig.home}/three'] = _brokenFile(userFile, scope: ConfigScope.user);
      drop(rig, <String>['plain', 'three']);
      await rig.sheetIn();
      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      await rig.pressFailure('Open config file');
      expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
      expect((rig.opened.length, askedBefore), (1, 0), reason: 'the open brings the project window to the front');
    });

    testWidgets('Open config file in an earlier dialog: the last one shows once the user is back, and its OK reports '
        'the open without bringing Settings to the front', (tester) async {
      final rig = _Rig(tester);
      var askedBefore = -1;
      rig.whenOpened = (_) => askedBefore = rig.actions.settings.length;
      await rig.pump();
      rig.repos
        ..detections['${rig.home}/plain'] = const RepoDetectResult(kind: RepoKind.neither)
        ..detectFailures['${rig.home}/three'] = _brokenFile(userFile, scope: ConfigScope.user)
        ..detectFailures['${rig.home}/four'] = const ZanshinFfiException('io.x', 'third');
      drop(rig, <String>['plain', 'three', 'four']);
      await rig.sheetIn();
      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);

      await rig.pressFailure('Open config file');
      expect(rig.opened, isEmpty, reason: 'a failure waits');
      await rig.backFromSettings();
      await rig.pressFailure('OK');
      expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
      expect((rig.opened.length, askedBefore), (1, 1), reason: 'the open brings the project window to the front');
    });

    testWidgets('the red button keeps the window for a failure the user has not seen', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.session
        ..reportFailedOpen(rig.top, broken)
        ..reportFailedOpen('${rig.home}/code/work/api-server', broken);
      await rig.sheetIn();

      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, isEmpty);
      await rig.pressFailure('OK');
      expect(rig.failureText().first, 'Could not open api-server');
      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, <String>[projectsWindowKey], reason: 'the last failure is on screen');
    });

    testWidgets('a clone that ends while a failure is open only joins the list; the dialog stays', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();
      rig.session.reportFailedOpen(rig.top, broken);
      await rig.sheetIn();
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);

      expect((rig.registry.entry('${rig.home}/repo') != null, rig.session.current), (true, null), reason: 'listed');
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
      expect(rig.opened, isEmpty);
      await rig.pressFailure('OK');
      expect(rig.session.current, isNull);
    });

    testWidgets('a failure and a listed project with warnings leave the list right under the header', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Rect before = tester.getRect(find.byType(ProjectsTree));
      rig.repos.creationWarnings['${rig.home}/repo'] = warnings(<String>[importFailed]);
      await rig.startClone();
      rig.session.reportFailedOpen(rig.top, broken);
      await rig.sheetIn();
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect(rig.failure, findsOneWidget);
      expect(tester.getRect(find.byType(ProjectsTree)), before, reason: 'also while the dialog is open');
      await rig.pressFailure('OK');

      expect(rig.listed(), <String>['Cloned repo']);
      expect(rig.progress(), findsNothing, reason: 'the form went with the clone');
      expect(tester.getRect(find.byType(ProjectsTree)), before);
      expect(find.text(importFailed), findsNothing);
    });

    testWidgets('a failure the leave sheet showed has no dialog after Keep Open', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await failUnderClose(rig);
      await rig.choose('Keep Open');
      expect(rig.sheets(), isEmpty);
      expect(rig.failure, findsNothing);
      expect(rig.windows.closed, isEmpty);
    });

    testWidgets('a config failure the leave sheet showed has its dialog after Keep Open', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await failUnderClose(rig, failure: _brokenFile(userFile, scope: ConfigScope.user));
      await rig.choose('Keep Open');
      expect(rig.failureText().first, 'Clone failed');
      await rig.pressFailure('Open config file');
      expect(rig.actions.settings, <SettingsTarget?>[SettingsTarget.userConfigFile]);
    });

    testWidgets('Close Anyway closes the window with no dialog, also after a config failure', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await failUnderClose(rig, failure: _brokenFile(userFile, scope: ConfigScope.user));
      await rig.choose('Close Anyway');
      expect(rig.failure, findsNothing);
      expect(rig.windows.closed, <String>[projectsWindowKey]);
    });

    testWidgets('a Retry that fails after the sheet is gone has its dialog, the failure before it has none', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await failUnderClose(rig, failure: _brokenFile(userFile, scope: ConfigScope.user));
      rig.repos
        ..creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route')
        ..cloneGate = Completer<void>();
      await rig.choose('Retry');
      await rig.choose('Cancel');
      expect(rig.failure, findsNothing, reason: 'the clone runs again');

      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      expect(rig.failureText(), <String>['Clone failed', 'no route']);
      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);
    });

    testWidgets(
      'two creations listed around a cancelled close sheet that waited for them: both report their warnings',
      (
        tester,
      ) async {
        final rig = _Rig(tester)..mayLeave = () async => false;
        await rig.pump(openUnderHome: 'code/work/api-server');
        rig.repos
          ..creationWarnings['${rig.home}/plain'] = warnings(<String>['Name and email not configured.'])
          ..creationWarnings['${rig.home}/repo'] = warnings(<String>[importFailed]);
        await rig.startCreationWithoutOffer();
        await rig.startClone();
        rig.redButton();
        await rig.choose('Wait and Close');
        // The clone's turn comes after the creation's. Both cannot end under the sheet: it closes the window then.
        rig.through(_Work.creation);
        await rig.settle(() => rig.listed().isNotEmpty);
        expect(rig.sheets(), <String>['leave-sheet']);
        await rig.choose('Cancel');
        rig.through(_Work.clone);
        await rig.settle(() => !rig.leave.working);

        expect(rig.listed(), unorderedEquals(<String>['Cloned repo', 'Created a repository in plain']));
        expect(
          <String>[for (final report in rig.session.listedReports.value) report.warnings.single.message],
          unorderedEquals(<String>['Name and email not configured.', importFailed]),
        );
        expect(rig.windows.closed, isEmpty);
      },
    );

    for (final work in const <_Work>[_Work.creation, _Work.conversion]) {
      testWidgets('a waiting failure about a project goes when a ${work.name} lists that project', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await rig.startCreationWithoutOffer(work: work);
        await rig.askRemove(6);
        rig.session
          ..reportFailedOpen(rig.made(work), const ProjectNotARepo(RepoKind.pathNotFound))
          ..reportFailedOpen(rig.top, broken);
        await tester.pump();
        rig.through(work);
        await rig.settle(() => !rig.leave.working);
        expect(rig.registry.entry(rig.made(work)), isNotNull);

        await rig.answer('Cancel');
        expect(rig.failureText().first, 'Could not open top');
        await rig.pressFailure('OK');
        expect(rig.failure, findsNothing);
      });
    }

    testWidgets("a failure that comes while another's dialog is open shows after it", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.session.reportFailedOpen(rig.top, broken);
      await rig.sheetIn();
      rig.session.reportFailedOpen('${rig.home}/code/work/api-server', const ProjectOpenFailed('jj.x', 'no operation'));
      await tester.pump();
      expect(rig.failure, findsOneWidget);
      expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);

      await rig.pressFailure('OK');
      expect(rig.failureText(), <String>['Could not open api-server', 'no operation']);
      await rig.sheetIn();
      expect(_focusOf(tester, 'OK').hasPrimaryFocus, isTrue);
    });

    testWidgets('a second project that fails on the file the user is repairing for the first shows its failure', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final ZanshinFfiException broken = _brokenFile(userFile, scope: ConfigScope.user);
      rig.repos.openFailures
        ..[rig.top] = broken
        ..['${rig.home}/code/work/api-server'] = broken;
      await failOpen(rig, 'top');
      await rig.pressFailure('Open config file');

      await rig.doubleClick('api-server');
      await tester.pump();
      expect(rig.failureText().first, 'Could not open api-server');
    });
  });

  group('two offers one after another', () {
    /// The rig whose window offers to create a repository in `~/one` while File › Open Recent picked `~/two`, a plain
    /// folder too.
    Future<_Rig> offered(WidgetTester tester, {CloseGuard? mayLeave}) async {
      final rig = _Rig(tester)..mayLeave = mayLeave;
      await rig.pump();
      for (final name in <String>['one', 'two']) {
        rig.repos.detections['${rig.home}/$name'] = const RepoDetectResult(kind: RepoKind.neither);
      }
      await rig.add('${rig.home}/one');
      unawaited(openRecentProject(rig.session, rig.actions, '${rig.home}/two'));
      await rig.settle(() => rig.repos.log.contains('detect ${rig.home}/two'));
      await rig.sheetIn();
      expect(find.text(_en.initTitle('one')), findsOneWidget, reason: 'the open offer stays');
      expect(find.text(_en.initTitle('two')), findsNothing);
      return rig;
    }

    /// Creates the repository in `~/one`; the offer about `~/two` then shows.
    Future<void> createFirst(_Rig rig) async {
      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.sheetIn();
      expect(rig.session.current?.path, '${rig.home}/one');
      expect(find.text(_en.initTitle('two')), findsOneWidget);
      expect(rig.opened, isEmpty, reason: 'the open would close the window under the offer');
    }

    testWidgets('the second waits until the first is cancelled; its Create creates in the second folder', (
      tester,
    ) async {
      final _Rig rig = await offered(tester);
      final State first = tester.state(find.byType(ZsConfirmDialog));
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      await rig.sheetIn();
      expect(find.text(_en.initTitle('one')), findsNothing);
      expect(find.text(_en.initTitle('two')), findsOneWidget);
      expect(tester.state(find.byType(ZsConfirmDialog)), isNot(same(first)), reason: 'a sheet of its own');

      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      expect(rig.repos.log, contains('init ${rig.home}/two'));
      expect(rig.repos.log, isNot(contains('init ${rig.home}/one')));
      expect(rig.session.current?.path, '${rig.home}/two');
      expect(rig.opened, hasLength(1));
    });

    testWidgets('once the first opened its project the window stays for the second; its Cancel ends the window', (
      tester,
    ) async {
      final _Rig rig = await offered(tester);
      await createFirst(rig);

      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/one'));
    });

    testWidgets('a creation from the second that fails shows its dialog before the window ends', (tester) async {
      final _Rig rig = await offered(tester);
      rig.repos.creationFailures['${rig.home}/two'] = const ZanshinFfiException('jj.io_error', 'Permission denied');
      await createFirst(rig);

      await rig.pressOffer('Create');
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      expect(rig.failureText(), <String>[_en.projectsInitFailed, 'Permission denied']);
      expect(rig.opened, isEmpty);
      await rig.pressFailure('OK');
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/one'));
    });

    testWidgets('a creation from the second that is only listed ends the window with the open of the first', (
      tester,
    ) async {
      final _Rig rig = await offered(tester, mayLeave: () async => false);
      await createFirst(rig);

      await rig.pressOffer('Create');
      // The last step of a creation that is only listed: the sheet leaves after it.
      await rig.settle(() => rig.repos.log.contains('close ${rig.home}/two'));
      await rig.sheetOut();
      expect(rig.registry.entry('${rig.home}/two'), isNotNull, reason: 'listed');
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/one'));
    });

    testWidgets('a project closed before the second is cancelled is not reported; the window stays', (tester) async {
      final _Rig rig = await offered(tester);
      await createFirst(rig);
      unawaited(rig.session.closeProject());
      await rig.settle(() => rig.session.current == null);

      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.opened, isEmpty);
    });

    testWidgets('Create in both: the second project is the open one, and one open ends the window', (tester) async {
      final _Rig rig = await offered(tester);
      await createFirst(rig);

      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current?.path == '${rig.home}/two');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.repos.log, containsAll(<String>['init ${rig.home}/one', 'init ${rig.home}/two']));
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/two'));
    });

    testWidgets('a folder picked twice has one offer', (tester) async {
      final _Rig rig = await offered(tester);
      final detected = 'detect ${rig.home}/two';
      unawaited(openRecentProject(rig.session, rig.actions, '${rig.home}/two'));
      await rig.settle(() => rig.repos.log.where((entry) => entry == detected).length == 2);
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      await rig.sheetIn();

      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.sheetIn();
      expect(rig.sheets(), isEmpty, reason: 'the folder holds a repository now');
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/two'));
    });

    testWidgets('a folder picked again through a symbolic link has one offer', (tester) async {
      final _Rig rig = await offered(tester);
      final alias = '${rig.home}/alias';
      Directory('${rig.home}/two').createSync();
      Link(alias).createSync('${rig.home}/two');
      unawaited(openRecentProject(rig.session, rig.actions, alias));
      // The session reads the folder the link names.
      await rig.settle(() => rig.repos.log.where((entry) => entry == 'detect ${rig.home}/two').length == 2);
      for (var offer = 0; offer < 2; offer++) {
        await rig.pressOffer('Cancel');
        await rig.sheetOut();
        await rig.sheetIn();
      }
      expect(rig.sheets(), isEmpty);
    });

    testWidgets('the red button keeps the window for an offer that came up under the close sheet', (tester) async {
      final _Rig rig = await offered(tester);
      rig.repos.creationGate = Completer<void>();
      await rig.pressOffer('Create');
      await rig.settle(() => rig.repos.log.contains('init ${rig.home}/one'));
      rig.redButton();
      await rig.choose('Wait and Close');
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => !rig.leave.working);
      await rig.sheetOut();
      await rig.sheetIn();

      expect(rig.sheets(), <String>['projects-offer']);
      expect(find.text(_en.initTitle('two')), findsOneWidget);
      expect(rig.windows.closed, isEmpty);
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/one'));
    });

    testWidgets('the red button keeps the window for an offer the user has not seen', (tester) async {
      final _Rig rig = await offered(tester);
      var asked = 0;
      rig.windows.addCloseGuard(() async {
        asked++;
        return true;
      });
      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, isEmpty);
      expect(asked, 0, reason: 'a guard may drop edits, so it is not asked while the window stays');

      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      await rig.sheetIn();
      expect(find.text(_en.initTitle('two')), findsOneWidget);
      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, <String>[projectsWindowKey], reason: 'the last offer is on screen');
      expect(asked, 1);
    });

    testWidgets("the red button keeps the window for an offer behind a failure's dialog", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.detections['${rig.home}/two'] = const RepoDetectResult(kind: RepoKind.neither);
      rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
      await rig.sheetIn();
      unawaited(openRecentProject(rig.session, rig.actions, '${rig.home}/two'));
      await rig.settle(() => rig.repos.log.contains('detect ${rig.home}/two'));
      expect(rig.failure, findsOneWidget);
      expect(rig.sheets(), isEmpty);

      rig.redButton();
      await tester.pump();
      expect(rig.windows.closed, isEmpty);
      await rig.pressFailure('OK');
      await rig.sheetIn();
      expect(find.text(_en.initTitle('two')), findsOneWidget);
    });

    group('a creation from the second fails under the close sheet', () {
      final Finder leaveFailed = find.text('Creating the project failed. Close anyway?');

      /// The first offer opened its project; the creation from the second failed while the close sheet waited for it.
      Future<_Rig> failedUnderClose(WidgetTester tester) async {
        final _Rig rig = await offered(tester);
        rig.repos.creationFailures['${rig.home}/two'] = const ZanshinFfiException('jj.io_error', 'Permission denied');
        await createFirst(rig);
        rig.repos.creationGate = Completer<void>();
        await rig.pressOffer('Create');
        await rig.settle(() => rig.repos.log.contains('init ${rig.home}/two'));
        rig.redButton();
        await rig.choose('Wait and Close');
        rig.repos.creationGate!.complete();
        await rig.sheetOut();
        await rig.settle(() => leaveFailed.evaluate().isNotEmpty);
        await rig.sheetIn();
        return rig;
      }

      testWidgets('the window stays while the sheet asks', (tester) async {
        final _Rig rig = await failedUnderClose(tester);
        expect(rig.opened, isEmpty, reason: 'the open would close the window under the sheet');
        expect(rig.sheets(), <String>['leave-sheet']);
        expect(rig.leave.window, projectsWindowKey);
        expect(rig.windows.closed, isEmpty);
      });

      testWidgets('Keep Open keeps the window, although the first offer opened its project', (tester) async {
        final _Rig rig = await failedUnderClose(tester);
        await rig.choose('Keep Open');
        expect(rig.sheets(), isEmpty);
        expect(rig.failure, findsNothing, reason: 'the sheet showed it');
        expect(rig.opened, isEmpty, reason: 'the open would close the window the user keeps');
        expect(rig.windows.closed, isEmpty);
      });

      testWidgets('Retry: the window stays for the creation, and the sheet shows that it failed again', (tester) async {
        final _Rig rig = await failedUnderClose(tester);
        rig.repos.creationGate = Completer<void>();
        await rig.choose('Retry');
        expect((leaveFailed.evaluate().length, rig.leave.working), (0, true));
        expect(rig.opened, isEmpty, reason: 'the open would close the window under the creation');

        rig.repos.creationGate!.complete();
        await rig.settle(() => leaveFailed.evaluate().isNotEmpty);
        expect(rig.leave.window, projectsWindowKey);
        expect(rig.opened, isEmpty);
        expect(rig.windows.closed, isEmpty);
      });
    });
  });

  group('the project closes before its open is reported', () {
    testWidgets("behind a failure's dialog: its end reports no open", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos
        ..detections['${rig.home}/plain'] = const RepoDetectResult(kind: RepoKind.neither)
        ..detectFailures['${rig.home}/three'] = const ZanshinFfiException('jj.detect_failed', 'second');
      shell.folderDragHandler!(
        FolderDropped(
          viewId: tester.view.viewId,
          position: tester.getCenter(rig.row('MOBILE')),
          paths: <String>['${rig.home}/plain', '${rig.home}/three'],
        ),
      );
      await rig.sheetIn();
      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      unawaited(rig.session.closeProject());
      await rig.settle(() => rig.session.current == null);

      await rig.pressFailure('OK');
      expect(rig.failure, findsNothing);
      expect(rig.opened, isEmpty);
    });

    testWidgets("while its offer's sheet leaves: no open is reported", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreation(RepoKind.neither, 'Create');
      rig.repos.creationGate!.complete();
      // Without a frame's time: the sheet's exit must not end before the project is closed.
      await rig.settle(() => rig.session.current != null);
      unawaited(rig.session.closeProject());
      await rig.settle(() => rig.session.current == null);
      expect(rig.sheets(), <String>['projects-offer'], reason: 'it plays its exit');

      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.opened, isEmpty);
    });
  });

  group('an open while a clone runs keeps the window for it', () {
    const noRoute = ZanshinFfiException('jj.network_error', 'no route');

    /// Ends the clone, which fails, and checks its dialog, which comes after [first], and the form.
    Future<void> cloneFails(_Rig rig, {AsyncCallback? first}) async {
      rig.repos.cloneGate!.complete();
      await first?.call();
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      expect(rig.failureText(), <String>['Clone failed', 'no route']);
      await rig.pressFailure('OK');
      expect(rig.opened, isEmpty, reason: 'the form stays to clone again');
      for (final (String field, String text) in <(String, String)>[
        ('url', 'https://example.com/repo.git'),
        ('destination', '${rig.home}/repo'),
      ]) {
        final Finder input = find.descendant(
          of: rig.id('projects-clone-$field'),
          matching: find.byType(EditableText),
        );
        expect(rig.tester.widget<EditableText>(input).controller.text, text);
      }
    }

    /// The rig with a clone running, after a save in Settings opened the repaired project `top`, with [behindOffer]
    /// while the offer about a plain folder from File › Open Recent shows.
    Future<_Rig> repairedWhileCloning(WidgetTester tester, {bool behindOffer = false}) async {
      const file = '/c/repos/top/config.toml';
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.openFailures[rig.top] = _brokenFile(file);
      await rig.doubleClick('top');
      await rig.settle(() => rig.failure.evaluate().isNotEmpty);
      await rig.pressFailure('Open config file');
      await rig.startClone();
      if (behindOffer) {
        final plain = '${rig.home}/plain';
        rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
        unawaited(openRecentProject(rig.session, rig.actions, plain));
        await rig.settle(() => rig.repos.log.contains('detect $plain'));
        await rig.sheetIn();
        expect(rig.sheets(), <String>['projects-offer']);
      }
      rig.repos.openFailures.clear();
      unawaited(rig.session.configFileSaved(file));
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, rig.top);
      expect(rig.opened, isEmpty, reason: 'the open would close the window under the clone');
      expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');
      return rig;
    }

    testWidgets('a save opened the repaired project; the clone that fails shows its dialog and keeps the form', (
      tester,
    ) async {
      final _Rig rig = await repairedWhileCloning(tester);
      rig.repos.creationFailures['${rig.home}/repo'] = noRoute;
      await cloneFails(rig);
      expect(rig.session.current?.path, rig.top);
    });

    testWidgets('a save opened the repaired project behind an offer; the clone that failed before the offer is '
        'cancelled keeps the window and the form', (tester) async {
      final _Rig rig = await repairedWhileCloning(tester, behindOffer: true);
      rig.repos.creationFailures['${rig.home}/repo'] = noRoute;
      await cloneFails(
        rig,
        first: () async {
          await rig.settle(() => !rig.leave.working);
          await rig.pressOffer('Cancel');
          await rig.sheetOut();
        },
      );
      expect(rig.session.current?.path, rig.top);
    });

    testWidgets('a save opened the repaired project; the clone that succeeds opens its own, which ends the window', (
      tester,
    ) async {
      final _Rig rig = await repairedWhileCloning(tester);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect((rig.opened.length, rig.session.current?.path), (1, '${rig.home}/repo'));
    });

    testWidgets('a creation without its offer opened its project; the clone that fails shows its dialog', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreationWithoutOffer();
      rig.repos.creationFailures['${rig.home}/repo'] = noRoute;
      await rig.startClone();
      rig.through(_Work.creation);
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, '${rig.home}/plain');
      expect(rig.opened, isEmpty, reason: 'the open would close the window under the clone');
      await cloneFails(rig);
    });

    testWidgets('a dropped folder opened its project; the batch that ends during the clone keeps the window', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = noRoute;
      for (final name in <String>['one', 'two']) {
        rig.repos.detections['${rig.home}/$name'] = const RepoDetectResult(kind: RepoKind.neither);
      }
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.pump();
      shell.folderDragHandler!(
        FolderDropped(
          viewId: tester.view.viewId,
          position: tester.getCenter(rig.row('MOBILE')),
          paths: <String>['${rig.home}/one', '${rig.home}/two'],
        ),
      );
      await rig.sheetIn();
      await rig.pressOffer('Create');
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => find.text(_en.initTitle('two')).evaluate().isNotEmpty);
      await rig.sheetIn();
      // The offer covers the form: its Clone runs as a clone started elsewhere would.
      rig.repos.cloneGate = Completer<void>();
      tester
          .widget<ZsButton>(find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'projects-clone-submit'))
          .onPressed!();
      await tester.pump();

      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.opened, isEmpty, reason: 'the open would close the window under the clone');
      await cloneFails(rig);
    });
  });

  testWidgets('a clone that succeeds while the folder picker is open is only listed; the picked folder then opens', (
    tester,
  ) async {
    final rig = _Rig(tester);
    await rig.pump();
    await rig.startClone();
    final Completer<void> picker = rig.env.pickerGate = Completer<void>();
    rig.env.pickerAnswers.add(rig.top);
    await tester.tap(rig.id('projects-add-directory'));
    rig.repos.cloneGate!.complete();
    await rig.settle(() => !rig.leave.working);
    expect((rig.registry.entry('${rig.home}/repo') != null, rig.session.current), (true, null), reason: 'listed');
    expect(rig.opened, isEmpty, reason: 'the open would close the window under the picker');

    picker.complete();
    await rig.settle(() => rig.opened.isNotEmpty);
    expect((rig.opened.length, rig.session.current?.path), (1, rig.top));
  });

  group('drops', () {
    testWidgets(
      'folders dropped on a group: the jj one registered inside, the Git one offered, the listed one skipped',
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump();
        final jj = '${rig.home}/dropped-jj';
        final git = '${rig.home}/dropped-git';
        final listed = '${rig.home}/code/top';
        rig.repos.detections[git] = const RepoDetectResult(kind: RepoKind.git);
        final Offset mobile = tester.getCenter(rig.row('MOBILE'));
        final int view = tester.view.viewId;

        final Finder dropHint = find.text('Drop to add folder');
        expect(dropHint, findsNothing);
        shell.folderDragHandler!(FolderDragEntered(viewId: view, position: mobile, paths: <String>[jj, git, listed]));
        await tester.pump();
        expect(dropHint, findsOneWidget, reason: 'the hint shows only during a drag');
        expect(rig.row('MOBILE'), paints..drrect(color: ZsColors.of(tester.element(rig.row('MOBILE'))).accentLiveLine));

        shell.folderDragHandler!(FolderDropped(viewId: view, position: mobile, paths: <String>[jj, git, listed]));
        await rig.settle(() => find.text('Convert dropped-git to a jj repository?').evaluate().isNotEmpty);
        await rig.sheetIn();
        expect(dropHint, findsNothing);
        expect(rig.registry.entry(jj)!.group, 'g2');
        expect(rig.session.current, isNull, reason: 'several folders are registered, not opened');
        expect(find.text('Convert dropped-git to a jj repository?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await rig.sheetOut();
        expect(rig.repos.log, <String>['detect $jj', 'detect $git'], reason: 'the listed folder is skipped');
        expect(rig.registry.value.projects.where((project) => project.path == listed), hasLength(1));
      },
    );

    testWidgets('one jj folder dropped between rows opens there; a drag that leaves hides the hint', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final jj = '${rig.home}/one';
      final Finder topRow = rig.row('top');
      final Rect top = tester.getRect(topRow);
      final int view = tester.view.viewId;

      shell.folderDragHandler!(
        FolderDragEntered(viewId: view, position: top.topCenter + const Offset(0, 2), paths: <String>[jj]),
      );
      await tester.pump();
      final Color line = ZsColors.of(tester.element(topRow)).accentLiveLine;
      expect(
        topRow,
        paints..something(
          (method, arguments) => method == #drawRRect && (arguments[1] as Paint).color.toARGB32() == line.toARGB32(),
        ),
      );
      shell.folderDragHandler!(FolderDragExited(viewId: view));
      await tester.pump();
      expect(find.text('Drop to add folder'), findsNothing);

      shell.folderDragHandler!(
        FolderDropped(viewId: view, position: top.topCenter + const Offset(0, 2), paths: <String>[jj]),
      );
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, jj);
      expect(rig.registry.entry(jj)!.order, 1, reason: 'before top at the top level');
      expect(rig.registry.entry('${rig.home}/code/top')!.order, 2);
    });

    testWidgets('a row dragged onto a group moves into it; a group never moves into itself', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();

      final Finder mobileRow = rig.row('MOBILE');
      final Offset topCentre = tester.getCenter(rig.row('top'));
      final Offset mobileBeforeMove = tester.getCenter(mobileRow);
      await tester.timedDragFrom(
        topCentre,
        mobileBeforeMove - topCentre,
        const Duration(milliseconds: 300),
      );
      await rig.settle(() => rig.registry.entry('${rig.home}/code/top')!.group == 'g2');
      expect(rig.registry.entry('${rig.home}/code/top')!.order, 2, reason: 'last inside Mobile');

      final ProjectsSettings before = rig.registry.value;
      final Offset workCentre = tester.getCenter(rig.row('WORK'));
      final Offset mobileAfterMove = tester.getCenter(mobileRow);
      await tester.timedDragFrom(
        workCentre,
        mobileAfterMove - workCentre,
        const Duration(milliseconds: 300),
      );
      await tester.pump();
      expect(rig.registry.value, before);
    });

    testWidgets('folders dropped together keep their order; a confirmed offer reports its open after the batch', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final a = '${rig.home}/a';
      final git = '${rig.home}/git';
      final b = '${rig.home}/b';
      rig.repos.detections[git] = const RepoDetectResult(kind: RepoKind.git);
      bool? bRegisteredAtOpen;
      rig.whenOpened = (_) => bRegisteredAtOpen = rig.registry.entry(b) != null;
      final Offset beforeTop = tester.getRect(rig.row('top')).topCenter + const Offset(0, 2);
      final int view = tester.view.viewId;

      shell.folderDragHandler!(FolderDragEntered(viewId: view, position: beforeTop, paths: <String>[a, git, b]));
      await tester.pump();
      shell.folderDragHandler!(FolderDropped(viewId: view, position: beforeTop, paths: <String>[a, git, b]));
      await rig.settle(() => find.text('Convert git to a jj repository?').evaluate().isNotEmpty);
      await rig.sheetIn();
      expect(rig.opened, isEmpty);
      await tester.tap(find.text('Convert'));
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => rig.registry.entry(b) != null && rig.opened.isNotEmpty);

      expect(
        <String, int>{
          for (final String path in <String>[a, git, b, '${rig.home}/code/top'])
            path.substring(rig.home.length + 1): rig.registry.entry(path)!.order,
        },
        <String, int>{'a': 1, 'git': 2, 'b': 3, 'code/top': 4},
      );
      expect(rig.opened, hasLength(1));
      expect(bRegisteredAtOpen, isTrue, reason: 'onOpened runs once the whole batch is through');
      expect(rig.session.current?.path, git, reason: 'the converted repository opens, as Convert always does');
    });

    testWidgets('a folder dropped on an empty Projects window lands at the top level and opens', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(demo: false);
      final path = '${rig.home}/first';
      final Offset middle = tester.getCenter(rig.id('projects-tree'));
      final int view = tester.view.viewId;

      shell.folderDragHandler!(FolderDragEntered(viewId: view, position: middle, paths: <String>[path]));
      await tester.pump();
      final Finder dropHint = find.text('Drop to add folder');
      expect(dropHint, findsOneWidget);
      shell.folderDragHandler!(FolderDropped(viewId: view, position: middle, paths: <String>[path]));
      await rig.settle(() => rig.session.current != null);

      expect(rig.repos.log, <String>['detect $path', 'open $path', 'read $path']);
      expect(rig.registry.entry(path), isA<ProjectEntry>().having((e) => e.group, 'group', isNull));
      expect(dropHint, findsNothing);
    });

    testWidgets('a row dragged before another takes its place; below the last row it goes last at the top level', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final top = '${rig.home}/code/top';
      final gone = '${rig.home}/code/gone';
      final myApp = '${rig.home}/code/work/mobile/myapp';

      final Finder topRow = rig.row('top');
      final Offset goneCentre = tester.getCenter(rig.row('gone'));
      final Rect topBeforeMove = tester.getRect(topRow);
      await tester.timedDragFrom(
        goneCentre,
        topBeforeMove.topCenter + const Offset(0, 6) - goneCentre,
        const Duration(milliseconds: 300),
      );
      await rig.settle(() => rig.registry.entry(gone)!.order == 1);
      expect(rig.registry.entry(top)!.order, 2);

      final Rect topAfterMove = tester.getRect(topRow);
      final Offset below = topAfterMove.bottomCenter + const Offset(0, 20);
      final Offset myAppCentre = tester.getCenter(rig.row('MyApp'));
      await tester.timedDragFrom(
        myAppCentre,
        below - myAppCentre,
        const Duration(milliseconds: 300),
      );
      await rig.settle(() => rig.registry.entry(myApp)!.group == null);
      expect(rig.registry.entry(myApp)!.order, 3, reason: 'after Work, gone and top');
    });
  });

  group('the ••• menu', () {
    Future<void> openMenu(WidgetTester tester, _Rig rig, int row) async {
      await tester.tap(rig.id('projects-row-$row-more'));
      await tester.pump();
      await tester.pump(_m.durMenu);
    }

    Future<void> choose(WidgetTester tester, String identifier) async {
      await tester.tap(find.bySemanticsIdentifier(identifier));
      await tester.pump(_m.durBlink * 2);
      await tester.pump(_m.durExit);
      await tester.pump();
    }

    testWidgets('Reveal in Finder asks the environment; Remove from list takes only the entry out', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final path = '${rig.home}/code/top';

      await openMenu(tester, rig, 5);
      await choose(tester, 'projects-menu-reveal');
      expect(rig.env.revealed, <String>[path]);

      await openMenu(tester, rig, 5);
      await choose(tester, 'projects-menu-remove');
      await rig.sheetIn();
      expect(find.text('Remove top from the list?'), findsOneWidget);
      final Finder body = find.text('~/code/top stays on disk; only the list forgets it.', findRichText: true);
      expect(body, findsOneWidget);
      TextSpan? pathSpan;
      tester.widget<RichText>(body).text.visitChildren((span) {
        if (span is TextSpan && span.text == '~/code/top') {
          pathSpan = span;
        }
        return pathSpan == null;
      });
      expect(pathSpan?.style?.fontFamily, ZsType.id.fontFamily, reason: 'the path stays mono');
      await tester.tap(find.descendant(of: rig.id('projects-question'), matching: find.text('Cancel')));
      await rig.sheetOut();
      expect(rig.registry.entry(path), isNotNull, reason: 'Cancel changes nothing');

      await openMenu(tester, rig, 5);
      await choose(tester, 'projects-menu-remove');
      await rig.answer('Remove');
      await rig.settle(() => rig.registry.entry(path) == null);
      expect(find.text('top'), findsNothing);
      expect(rig.registry.entry('${rig.home}/code/gone')!.order, 1, reason: 'its siblings renumbered');
    });

    testWidgets('Move to group › moves the project; Open opens it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final path = '${rig.home}/code/top';

      await openMenu(tester, rig, 5);
      await tester.tap(find.bySemanticsIdentifier('projects-menu-move'));
      await tester.pump();
      await tester.pump(_m.durMenu);
      expect(find.text('Work / Mobile'), findsOneWidget);
      await choose(tester, 'projects-menu-move-g1');
      await rig.settle(() => rig.registry.entry(path)!.group == 'g1');

      final List<String> log = rig.repos.log;
      final int index = log.length;
      await tester.tap(find.text('top'), buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(_m.durMenu);
      await choose(tester, 'projects-menu-open');
      await rig.settle(() => rig.session.current?.path == path);
      expect(log.sublist(index).first, 'detect $path');
    });

    testWidgets('Open and Reveal are disabled for a missing project, Remove for the open one', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.runAsync(() => rig.session.open('${rig.home}/code/top'));
      await tester.pump();

      await openMenu(tester, rig, 6);
      final Matcher disabled = isSemantics(isEnabled: false);
      final Finder removeItem = find.bySemanticsIdentifier('projects-menu-remove');
      expect(tester.getSemantics(find.bySemanticsIdentifier('projects-menu-open')), disabled);
      expect(tester.getSemantics(find.bySemanticsIdentifier('projects-menu-reveal')), disabled);
      final SemanticsNode removeForMissing = tester.getSemantics(removeItem);
      expect(removeForMissing, isSemantics(isEnabled: true));
      await rig.key(LogicalKeyboardKey.escape);
      await tester.pump(_m.durExit);

      await openMenu(tester, rig, 5);
      final SemanticsNode removeForOpen = tester.getSemantics(removeItem);
      expect(removeForOpen, disabled);
    });

    testWidgets('a double-click opens a project; a missing one does not', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();

      final Finder gone = find.text('gone');
      final Finder top = find.text('top');
      await tester.tap(gone);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(gone);
      await tester.pump();
      expect(rig.repos.log, isEmpty);

      await tester.pump(kDoubleTapTimeout);
      await tester.tap(top);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(top);
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, '${rig.home}/code/top');
    });
  });

  group('New group', () {
    testWidgets('↩ creates the group inside the selected group; Esc or an empty name cancels', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder field = find.descendant(of: rig.id('projects-new-group-name'), matching: find.byType(EditableText));
      final Finder newGroup = rig.id('projects-new-group');

      await tester.tap(newGroup);
      await tester.pump();
      await tester.pump();
      expect(field, findsOneWidget);
      await rig.key(LogicalKeyboardKey.escape);
      expect(field, findsNothing);

      await tester.tap(newGroup);
      await tester.pump();
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(field, findsNothing, reason: 'an empty name cancels');
      final ProjectsSettings afterEmptyName = rig.registry.value;
      expect(afterEmptyName.groups, hasLength(2));

      await tester.tap(find.text('WORK'));
      await tester.pump();
      await tester.tap(newGroup);
      await tester.pump();
      await tester.pump();
      await tester.enterText(field, 'Clients');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await rig.settle(() => rig.registry.value.groups.length == 3);
      final ProjectsSettings afterCreate = rig.registry.value;
      expect(afterCreate.groups.last, const ProjectGroup(id: 'g3', name: 'Clients', parent: 'g1', order: 2));
      expect(find.text('CLIENTS'), findsOneWidget);
    });

    testWidgets('switching to another app keeps the name being typed', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      final Finder field = find.descendant(of: rig.id('projects-new-group-name'), matching: find.byType(EditableText));

      await tester.tap(rig.id('projects-new-group'));
      await tester.pump();
      await tester.pump();
      await tester.enterText(field, 'Clients');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(field, findsOneWidget, reason: 'the field stays while the app is in the background');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(field, findsOneWidget);
      expect(tester.widget<EditableText>(field).controller.text, 'Clients');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'projects group name', reason: 'focus came back to it');
      // macOS: Flutter's FocusManager parks focus at the root while the app is inactive (focus_manager.dart).
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  group('Story 11.15', () {
    Future<void> openMenu(WidgetTester tester, _Rig rig, int row) async {
      await tester.tap(rig.id('projects-row-$row-more'));
      await tester.pump();
      await tester.pump(_m.durMenu);
    }

    Future<void> openSubmenu(WidgetTester tester) async {
      await tester.tap(find.bySemanticsIdentifier('projects-menu-move'));
      await tester.pump();
      await tester.pump(_m.durMenu);
    }

    Future<void> choose(WidgetTester tester, String identifier) async {
      await tester.tap(find.bySemanticsIdentifier(identifier));
      await tester.pump(_m.durBlink * 2);
      await tester.pump(_m.durExit);
      await tester.pump();
    }

    Matcher selected(bool value) => isSemantics(isSelected: value);

    ProjectsTreeController tree(WidgetTester tester) =>
        tester.state<ProjectsTreeState>(find.byType(ProjectsTree)).controller;

    /// Presses a mouse on [from] and moves it a little, so the row's drag starts.
    Future<TestGesture> grab(WidgetTester tester, Offset from) async {
      final TestGesture gesture = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await gesture.moveBy(const Offset(0, 4));
      await tester.pump();
      return gesture;
    }

    Future<void> hoverAt(WidgetTester tester, TestGesture gesture, Offset to) async {
      await gesture.moveTo(to);
      await tester.pump();
      await gesture.moveTo(to + const Offset(1, 0));
      await tester.pump();
    }

    String? ghostText(WidgetTester tester) {
      final Finder text = find.descendant(of: find.byType(ZsDragGhost), matching: find.byType(Text));
      return text.evaluate().length < 2 ? null : tester.widget<Text>(text.last).data;
    }

    /// The opacity of the tree row named [name] while in hand: the first one under its draggable (the controls in the
    /// row hold an opacity of their own).
    double rowOpacity(WidgetTester tester, String name) {
      final Finder draggable = find
          .ancestor(
            of: find.descendant(of: find.byType(ProjectsTree), matching: find.text(name)),
            matching: find.byWidgetPredicate((widget) => widget is Draggable),
          )
          .first;
      return tester.widget<Opacity>(find.descendant(of: draggable, matching: find.byType(Opacity)).first).opacity;
    }

    testWidgets('a click below the last row deselects; New group then lands at the end of the top level', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(find.text('top'));
      await tester.pump(kDoubleTapTimeout);
      final Finder topRow = rig.id('projects-row-5');
      final Finder goneRow = rig.row('gone');
      final SemanticsNode topClicked = tester.getSemantics(topRow);
      expect(topClicked, selected(true));

      final Rect goneBeforeDeselect = tester.getRect(goneRow);
      await tester.tapAt(goneBeforeDeselect.bottomCenter + const Offset(0, 30));
      await tester.pump();
      final SemanticsNode topAfterDeselect = tester.getSemantics(topRow);
      expect(topAfterDeselect, selected(false));
      tree(tester).focusTabStop();
      await tester.pump();
      expect(rig.focused, 'projects row group:g1', reason: 'the Tab stop is the first row');

      await tester.tap(find.text('gone'));
      await tester.pump(kDoubleTapTimeout);
      final Rect goneSelected = tester.getRect(goneRow);
      await tester.tapAt(goneSelected.bottomCenter + const Offset(0, 30));
      await tester.pump();
      await tester.tap(rig.id('projects-new-group'));
      await tester.pump();
      await tester.pump();
      final Finder field = find.descendant(of: rig.id('projects-new-group-name'), matching: find.byType(EditableText));
      expect(tester.getTopLeft(field).dy, greaterThan(tester.getBottomLeft(goneRow).dy));
      await tester.enterText(field, 'Last');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await rig.settle(() => rig.registry.value.groups.length == 3);
      expect(rig.registry.value.groups.last, const ProjectGroup(id: 'g3', name: 'Last', order: 3));
    });

    testWidgets('with a project inside a group selected, New group goes into that group', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(find.text('MyApp'));
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(rig.id('projects-new-group'));
      await tester.pump();
      await tester.pump();
      final Finder field = find.descendant(of: rig.id('projects-new-group-name'), matching: find.byType(EditableText));
      final double fieldTop = tester.getTopLeft(field).dy;
      expect(fieldTop, greaterThan(tester.getBottomLeft(rig.row('design-kit')).dy));
      expect(fieldTop, lessThan(tester.getTopLeft(rig.row('api-server')).dy));
      await tester.enterText(field, 'X');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await rig.settle(
        () =>
            find.ancestor(of: find.text('X'), matching: find.byType(ZsControlCore)).evaluate().isNotEmpty &&
            selected(true).matches(tester.getSemantics(rig.row('X')), <Object?, Object?>{}),
      );
      expect(rig.registry.value.groups.last, const ProjectGroup(id: 'g3', name: 'X', parent: 'g2', order: 2));
    });

    testWidgets('a group row shows ••• on hover; a right-click selects it and opens its menu', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      double more() => tester
          .widget<AnimatedOpacity>(
            find.descendant(of: rig.id('projects-row-1-more'), matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      final double moreAtRest = more();
      expect(moreAtRest, 0);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(rig.row('MOBILE')));
      await tester.pump();
      final double moreOnHover = more();
      expect(moreOnHover, 1);
      await mouse.moveTo(Offset.zero);
      await tester.pump();

      await tester.tap(find.text('MOBILE'), buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(_m.durMenu);
      expect(tester.getSemantics(rig.id('projects-row-1')), selected(true));
      expect(find.bySemanticsIdentifier('projects-menu-rename'), findsOneWidget);
      expect(find.bySemanticsIdentifier('projects-menu-delete'), findsOneWidget);
      expect(find.bySemanticsIdentifier('projects-menu-open'), findsNothing);
    });

    testWidgets('Rename…: ↩ and a click elsewhere keep the new name; Esc and an empty name keep the old one', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder field = find.descendant(
        of: rig.id('projects-rename-group-name'),
        matching: find.byType(EditableText),
      );
      Future<void> rename() async {
        await openMenu(tester, rig, 0);
        await choose(tester, 'projects-menu-rename');
        await tester.pump();
      }

      final Finder mobileRow = rig.row('MOBILE');
      final Offset mobileBeforeRename = tester.getTopLeft(mobileRow);
      final double mobileTop = mobileBeforeRename.dy;
      await rename();
      expect(field, findsOneWidget);
      final Offset mobileWhileRenaming = tester.getTopLeft(mobileRow);
      expect(
        mobileWhileRenaming.dy - mobileTop,
        ProjectsTree.newGroupHeight - ProjectsTree.groupHeight,
        reason: 'the row is the 34 high field row',
      );
      final TextEditingValue value = tester.widget<EditableText>(field).controller.value;
      expect(value.text, 'Work');
      expect(value.selection, const TextSelection(baseOffset: 0, extentOffset: 4), reason: 'the name selected');
      await rig.key(LogicalKeyboardKey.escape);
      expect(field, findsNothing);
      final ProjectGroup? afterEscape = rig.registry.group('g1');
      expect(afterEscape!.name, 'Work');

      await rename();
      await tester.enterText(field, '  ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(field, findsNothing);
      final ProjectGroup? afterEmptyName = rig.registry.group('g1');
      expect(afterEmptyName!.name, 'Work', reason: 'an empty name keeps the old one');

      await rename();
      await tester.enterText(field, 'Clients');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await rig.settle(() => rig.registry.group('g1')!.name == 'Clients');
      expect(find.text('CLIENTS'), findsOneWidget);

      await rename();
      await tester.enterText(field, 'Agency');
      // A mouse click outside a text field unfocuses it (EditableText's tap-outside action).
      await tester.tap(find.text('top'), kind: PointerDeviceKind.mouse);
      await rig.settle(() => rig.registry.group('g1')!.name == 'Agency');
      expect(field, findsNothing, reason: 'a click elsewhere keeps what was typed');
    });

    testWidgets('Delete group puts what it holds in its place, in order, and clears the selection', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Set<String> paths = rig.registry.value.projects.map((project) => project.path).toSet();
      await openMenu(tester, rig, 0);
      await choose(tester, 'projects-menu-delete');
      await rig.sheetIn();
      expect(find.text('Delete the group Work?'), findsOneWidget);
      await tester.tap(find.descendant(of: rig.id('projects-question'), matching: find.text('Cancel')));
      await rig.sheetOut();
      expect(rig.registry.group('g1'), isNotNull, reason: 'Cancel changes nothing');

      await openMenu(tester, rig, 0);
      await choose(tester, 'projects-menu-delete');
      await rig.answer('Delete group');
      await rig.settle(() => rig.registry.group('g1') == null);

      final ProjectsSettings value = rig.registry.value;
      final ProjectGroup mobile = rig.registry.group('g2')!;
      expect(mobile.parent, isNull);
      expect(mobile.order, 0);
      expect(
        rig.registry.entry('${rig.home}/code/work/api-server'),
        isA<ProjectEntry>().having((e) => e.order, 'order', 1),
      );
      expect(rig.registry.entry('${rig.home}/code/top')!.order, 2);
      expect(rig.registry.entry('${rig.home}/code/gone')!.order, 3);
      expect(value.projects.map((project) => project.path).toSet(), paths);
      for (var i = 0; i < 6; i++) {
        expect(tester.getSemantics(rig.id('projects-row-$i')), selected(false));
      }
    });

    testWidgets('an empty group opens and closes like any other (Ralph, 2026-10-29)', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.runAsync(() => rig.registry.addGroup('Empty'));
      await tester.pump();
      Matcher open(bool expanded) => isSemantics(isExpanded: expanded, hasExpandedState: true);
      final Finder emptyRow = rig.row('EMPTY');
      final Matcher opened = open(true);
      final SemanticsNode emptyAtStart = tester.getSemantics(emptyRow);
      expect(emptyAtStart, opened, reason: 'open by default, showing it holds nothing');
      await tester.tap(emptyRow);
      await tester.pump();
      final SemanticsNode emptyAfterClose = tester.getSemantics(emptyRow);
      expect(emptyAfterClose, open(false));
      await tester.tap(emptyRow);
      await tester.pump();
      final SemanticsNode emptyAfterReopen = tester.getSemantics(emptyRow);
      expect(emptyAfterReopen, opened);
    });

    testWidgets('Move to group › of a group lists neither itself nor what it holds; its place is checked', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await openMenu(tester, rig, 1);
      await openSubmenu(tester);
      expect(find.text('Work / Mobile'), findsNothing);
      expect(tester.getSemantics(find.bySemanticsIdentifier('projects-menu-move-top')), isSemantics(isChecked: false));
      expect(tester.getSemantics(find.bySemanticsIdentifier('projects-menu-move-g1')), isSemantics(isChecked: true));
      expect(find.bySemanticsIdentifier('projects-menu-move-new'), findsOneWidget);

      final ProjectsSettings before = rig.registry.value;
      await choose(tester, 'projects-menu-move-g1');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(rig.registry.value, before, reason: 'the current place changes nothing');

      await openMenu(tester, rig, 1);
      await openSubmenu(tester);
      await choose(tester, 'projects-menu-move-top');
      await rig.settle(() => rig.registry.group('g2')!.parent == null);
      expect(tester.getSemantics(rig.row('MOBILE')), selected(true), reason: 'the moved row ends selected');
    });

    testWidgets('New group… on a project: Esc changes nothing; ↩ creates the group around it, selected', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final top = '${rig.home}/code/top';
      final Finder field = find.descendant(of: rig.id('projects-new-group-name'), matching: find.byType(EditableText));
      final ProjectsSettings before = rig.registry.value;

      await openMenu(tester, rig, 5);
      await openSubmenu(tester);
      await choose(tester, 'projects-menu-move-new');
      await tester.pump();
      expect(field, findsOneWidget);
      expect(tester.getTopLeft(field).dy, greaterThan(tester.getBottomLeft(rig.row('gone')).dy));
      await rig.key(LogicalKeyboardKey.escape);
      expect(field, findsNothing);
      expect(rig.registry.value, before);

      await openMenu(tester, rig, 5);
      await openSubmenu(tester);
      await choose(tester, 'projects-menu-move-new');
      await tester.pump();
      await tester.enterText(field, 'Mobile2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await rig.settle(() => rig.registry.entry(top)!.group == 'g3');
      expect(rig.registry.group('g3'), const ProjectGroup(id: 'g3', name: 'Mobile2', order: 2));
      expect(rig.registry.entry(top)!.order, 0);
      expect(tester.getSemantics(rig.row('top')), selected(true));
    });

    testWidgets('no drag starts while searching', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.enterText(find.descendant(of: rig.id('projects-search'), matching: find.byType(EditableText)), 'o');
      await tester.pump();
      final ProjectsSettings before = rig.registry.value;
      final TestGesture gesture = await grab(tester, tester.getCenter(rig.row('top')));
      await hoverAt(tester, gesture, tester.getCenter(rig.row('MOBILE')));
      expect(find.byType(ZsDragGhost), findsNothing);
      await gesture.up();
      await tester.pump();
      expect(rig.registry.value, before);
    });

    testWidgets('Esc during a drag hides the ghost and the drop look and keeps the order', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final ProjectsSettings before = rig.registry.value;
      final TestGesture gesture = await grab(tester, tester.getCenter(rig.row('gone')));
      final Finder topRow = rig.row('top');
      final Rect topBeforeEsc = tester.getRect(topRow);
      await hoverAt(tester, gesture, topBeforeEsc.topCenter + const Offset(0, 6));
      expect(ghostText(tester), _en.treeTopLevel);
      expect(tree(tester).dropHover?.placement, TreeDropPlacement.before);
      final String? focusedBefore = rig.focused;

      double goneOpacity() => rowOpacity(tester, 'gone');
      final double goneInHand = goneOpacity();
      expect(goneInHand, .4);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(ZsDragGhost), findsNothing);
      final ProjectsTreeController treeAfterEsc = tree(tester);
      expect(treeAfterEsc.dropHover, isNull);
      expect(rig.focused, focusedBefore);
      final double goneAfterEsc = goneOpacity();
      expect(goneAfterEsc, 1, reason: 'the row in hand is back once Esc cancelled the drag');
      final Rect topAfterEsc = tester.getRect(topRow);
      await hoverAt(tester, gesture, topAfterEsc.topCenter + const Offset(0, 8));
      final ProjectsTreeController treeAfterHover = tree(tester);
      expect(treeAfterHover.dropHover, isNull);
      await gesture.up();
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(rig.registry.value, before);
    });

    testWidgets('the ghost names the destination; below the last row is the end of the top level', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final myApp = '${rig.home}/code/work/mobile/myapp';
      final gone = '${rig.home}/code/gone';
      final Finder myAppRow = rig.row('MyApp');
      final TestGesture gesture = await grab(tester, tester.getCenter(myAppRow));
      expect(find.byType(ZsDragGhost), findsOneWidget);
      expect(rowOpacity(tester, 'MyApp'), .4);

      final Rect work = tester.getRect(rig.row('WORK'));
      await hoverAt(tester, gesture, Offset(work.center.dx, work.top + work.height * .85));
      expect(ghostText(tester), 'Into Work', reason: 'an expanded group with children: its lower part is inside');
      expect(tree(tester).dropHover?.placement, TreeDropPlacement.inside);
      expect(
        rig.row('WORK'),
        paints..drrect(color: ZsColors.of(tester.element(rig.row('WORK'))).accentLiveLine),
      );

      final Finder goneRow = rig.row('gone');
      final Rect goneOverWork = tester.getRect(goneRow);
      await hoverAt(tester, gesture, goneOverWork.topCenter + const Offset(0, 6));
      expect(ghostText(tester), _en.treeTopLevel, reason: 'between top and gone');

      final Rect goneBetween = tester.getRect(goneRow);
      await hoverAt(tester, gesture, goneBetween.bottomCenter + const Offset(0, 30));
      expect(ghostText(tester), _en.treeTopLevel, reason: 'below the last row');
      expect(tree(tester).dropHover, (id: 'project:$gone', placement: TreeDropPlacement.after, depth: 0));
      await gesture.up();
      await rig.settle(() => rig.registry.entry(myApp)!.group == null);
      expect(rig.registry.entry(myApp)!.order, 3, reason: 'last at the top level');
      expect(tester.getSemantics(myAppRow), selected(true), reason: 'the moved row ends selected');
    });

    testWidgets('over the dragged group’s own subtree the ghost gives the hint and a drop changes nothing', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final ProjectsSettings before = rig.registry.value;
      final TestGesture gesture = await grab(tester, tester.getCenter(rig.row('WORK')));
      await hoverAt(tester, gesture, tester.getCenter(rig.row('MyApp')));
      expect(ghostText(tester), _en.treeDropHint);
      expect(tree(tester).dropHover, isNull);
      await gesture.up();
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(rig.registry.value, before);
    });

    testWidgets('the top quarter of an expanded group with children drops before it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final gone = '${rig.home}/code/gone';
      final TestGesture gesture = await grab(tester, tester.getCenter(rig.row('gone')));
      await hoverAt(tester, gesture, tester.getRect(rig.row('WORK')).topCenter + const Offset(0, 4));
      expect(tree(tester).dropHover?.placement, TreeDropPlacement.before);
      expect(ghostText(tester), _en.treeTopLevel);
      await gesture.up();
      await rig.settle(() {
        final ProjectEntry goneEntry = rig.registry.entry(gone)!;
        return goneEntry.group == null && goneEntry.order == 0;
      });
    });

    testWidgets('after a click, focus follows a selection a drag moves; ↓ continues from there', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final gone = '${rig.home}/code/gone';
      final top = '${rig.home}/code/top';
      await tester.tap(find.text('MyApp'));
      await tester.pump(kDoubleTapTimeout);
      expect(rig.focused, 'projects row project:${rig.home}/code/work/mobile/myapp');

      final TestGesture gesture = await grab(tester, tester.getCenter(rig.row('gone')));
      await hoverAt(tester, gesture, tester.getRect(rig.row('top')).topCenter + const Offset(0, 4));
      expect(tree(tester).dropHover?.placement, TreeDropPlacement.before);
      await gesture.up();
      await rig.settle(() => rig.registry.entry(gone)!.order < rig.registry.entry(top)!.order);
      await tester.pump();
      expect(rig.focused, 'projects row project:$gone');

      await rig.key(LogicalKeyboardKey.arrowDown);
      expect(rig.focused, 'projects row project:$top');
      expect(tester.getSemantics(rig.row('top')), selected(true));
    });

    testWidgets('a row moved into a collapsed group expands it and ends selected', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final top = '${rig.home}/code/top';
      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      final Finder myApp = find.text('MyApp');
      expect(myApp, findsNothing, reason: 'Mobile collapsed');

      await openMenu(tester, rig, 3);
      await openSubmenu(tester);
      await choose(tester, 'projects-menu-move-g2');
      await rig.settle(() => rig.registry.entry(top)!.group == 'g2');
      expect(myApp, findsOneWidget, reason: 'Mobile expanded');
      expect(tester.getSemantics(rig.row('top')), selected(true));
    });

    testWidgets('New group… on a group: the field last in its group; ↩ puts the group into the new one', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder field = find.descendant(of: rig.id('projects-new-group-name'), matching: find.byType(EditableText));
      await openMenu(tester, rig, 1);
      await openSubmenu(tester);
      await choose(tester, 'projects-menu-move-new');
      await tester.pump();
      final double fieldTop = tester.getTopLeft(field).dy;
      expect(fieldTop, greaterThan(tester.getBottomLeft(rig.row('api-server')).dy));
      expect(fieldTop, lessThan(tester.getTopLeft(rig.row('top')).dy));

      await tester.enterText(field, 'Phones');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await rig.settle(() => rig.registry.group('g2')!.parent == 'g3');
      // Last in Work (after api-server, once Mobile has left it).
      expect(rig.registry.group('g3'), const ProjectGroup(id: 'g3', name: 'Phones', parent: 'g1', order: 1));
      expect(rig.registry.group('g2')!.order, 0);
      expect(tester.getSemantics(rig.row('MOBILE')), selected(true));
    });

    testWidgets('a drag released on a group does not toggle it; the moved row is selected', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final top = '${rig.home}/code/top';
      final Finder topRow = rig.row('top');
      final TestGesture gesture = await grab(tester, tester.getCenter(topRow));
      await hoverAt(tester, gesture, tester.getCenter(rig.row('MOBILE')));
      expect(ghostText(tester), 'Into Mobile');
      await gesture.up();
      await rig.settle(() => rig.registry.entry(top)!.group == 'g2');
      expect(find.text('MyApp'), findsOneWidget, reason: 'Mobile stays expanded');
      expect(tester.getSemantics(topRow), selected(true));
    });

    group('closing — focus', () {
      Finder nameField(_Rig rig, String identifier) =>
          find.descendant(of: rig.id(identifier), matching: find.byType(EditableText));

      void expectNothingSelected(WidgetTester tester, _Rig rig) {
        var checked = 0;
        final ProjectsSettings value = rig.registry.value;
        for (var i = 0; i < value.groups.length + value.projects.length; i++) {
          if (rig.id('projects-row-$i').evaluate().isNotEmpty) {
            expect(tester.getSemantics(rig.id('projects-row-$i')), selected(false), reason: 'row $i');
            checked++;
          }
        }
        expect(checked, greaterThan(0), reason: 'no row was checked');
        expect(tester.widget<ProjectsTree>(find.byType(ProjectsTree)).selected, isNull, reason: 'rows not built too');
      }

      testWidgets('Rename… ↩: focus on the renamed row, still selected', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await openMenu(tester, rig, 0);
        await choose(tester, 'projects-menu-rename');
        await tester.pump();
        expect(rig.focused, 'projects group name');
        await tester.enterText(nameField(rig, 'projects-rename-group-name'), 'Clients');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await rig.settle(() => rig.registry.group('g1')!.name == 'Clients');
        await tester.pump();
        expect(rig.focused, 'projects row group:g1');
        expect(tester.getSemantics(rig.row('CLIENTS')), selected(true));
      });

      testWidgets('Rename… Esc: focus on the row, its name kept', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await openMenu(tester, rig, 0);
        await choose(tester, 'projects-menu-rename');
        await tester.pump();
        await rig.key(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(rig.focused, 'projects row group:g1');
        expect(rig.registry.group('g1')!.name, 'Work');
        expect(tester.getSemantics(rig.row('WORK')), selected(true));
      });

      testWidgets('New group ↩: focus follows the selection to the new group once it exists', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.tap(find.text('MyApp'));
        await tester.pump(kDoubleTapTimeout);
        await tester.tap(rig.id('projects-new-group'));
        await tester.pump();
        await tester.pump();
        expect(rig.focused, 'projects group name');
        await tester.enterText(nameField(rig, 'projects-new-group-name'), 'X');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await rig.settle(
          () =>
              find.ancestor(of: find.text('X'), matching: find.byType(ZsControlCore)).evaluate().isNotEmpty &&
              selected(true).matches(tester.getSemantics(rig.row('X')), <Object?, Object?>{}),
        );
        await tester.pump();
        expect(rig.focused, 'projects row group:g3');
        expect(tester.getSemantics(rig.row('MyApp')), selected(false));
      });

      testWidgets('New group Esc without a selection: focus on the first row, nothing selected', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.tapAt(tester.getRect(rig.row('gone')).bottomCenter + const Offset(0, 30));
        await tester.pump();
        await tester.tap(rig.id('projects-new-group'));
        await tester.pump();
        await tester.pump();
        expect(rig.focused, 'projects group name');
        await rig.key(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(nameField(rig, 'projects-new-group-name'), findsNothing);
        expect(rig.focused, 'projects row group:g1');
        expectNothingSelected(tester, rig);
      });

      testWidgets('New group… ↩: focus and selection on the moved row inside the new group', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        final top = '${rig.home}/code/top';
        await openMenu(tester, rig, 5);
        await openSubmenu(tester);
        await choose(tester, 'projects-menu-move-new');
        await tester.pump();
        expect(rig.focused, 'projects group name');
        await tester.enterText(nameField(rig, 'projects-new-group-name'), 'Mobile2');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await rig.settle(() => rig.registry.entry(top)!.group == 'g3');
        await tester.pump();
        expect(rig.focused, 'projects row project:$top');
        expect(tester.getSemantics(rig.row('top')), selected(true));
      });

      testWidgets('Delete group by keyboard: focus on the first row, nothing selected on the way', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await rig.focusSearch();
        await rig.key(LogicalKeyboardKey.arrowDown);
        await rig.key(LogicalKeyboardKey.arrowDown);
        await rig.key(LogicalKeyboardKey.arrowDown);
        await rig.key(LogicalKeyboardKey.arrowUp);
        await rig.key(LogicalKeyboardKey.arrowUp);
        expect(rig.focused, 'projects row group:g1');
        await rig.key(LogicalKeyboardKey.tab);
        expect(rig.focused, 'projects more group:g1');
        await rig.key(LogicalKeyboardKey.enter);
        await tester.pump(_m.durMenu);
        expect(find.bySemanticsIdentifier('projects-menu-delete'), findsOneWidget);
        await rig.key(LogicalKeyboardKey.end);
        await rig.key(LogicalKeyboardKey.enter);
        await tester.pump(_m.durBlink * 2);
        await tester.pump(_m.durExit);
        await rig.confirmByKeys();
        await rig.settle(() => rig.registry.group('g1') == null);
        await tester.pump();
        expect(rig.focused, 'projects row group:g2');
        expectNothingSelected(tester, rig);
      });

      testWidgets('a click into the search closing New group keeps focus in the search', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.tap(rig.id('projects-new-group'));
        await tester.pump();
        await tester.pump();
        expect(rig.focused, 'projects group name');
        await tester.tap(nameField(rig, 'projects-search'), kind: PointerDeviceKind.mouse);
        await tester.pump();
        await tester.pump();
        expect(nameField(rig, 'projects-new-group-name'), findsNothing);
        expect(rig.focused, 'projects search');
      });

      testWidgets('a hand-back to a row scrolled out of the built range does not select it', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.runAsync(() async {
          for (var i = 0; i < 20; i++) {
            await rig.registry.add('${rig.home}/code/extra$i');
          }
        });
        await tester.pump();
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(tester.getCenter(rig.row('top'))));
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 5000)));
        await tester.pump();
        expect(find.text('WORK'), findsNothing, reason: 'Work is not built');
        await tester.tap(rig.id('projects-new-group'));
        await tester.pump();
        await tester.pump();
        expect(rig.focused, 'projects group name');

        await rig.key(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump();
        expect(rig.focused, 'projects row group:g1');
        expectNothingSelected(tester, rig);
      });

      testWidgets('New group… chosen by keyboard during a search keeps focus in the new field', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.enterText(
          find.descendant(of: rig.id('projects-search'), matching: find.byType(EditableText)),
          // The search reads the path too, and the temp folder's random name can hold "top".
          'code/top',
        );
        await tester.pump();
        await rig.key(LogicalKeyboardKey.arrowDown);
        expect(rig.focused, 'projects row project:${rig.home}/code/top');
        await rig.key(LogicalKeyboardKey.tab);
        await rig.key(LogicalKeyboardKey.enter);
        await tester.pump(_m.durMenu);
        await rig.key(LogicalKeyboardKey.keyM);
        await rig.key(LogicalKeyboardKey.arrowRight);
        await tester.pump(_m.durMenu);
        await rig.key(LogicalKeyboardKey.end);
        await rig.key(LogicalKeyboardKey.enter);
        await tester.pump(_m.durBlink * 2);
        await tester.pump(_m.durExit);
        await tester.pump();
        expect(nameField(rig, 'projects-new-group-name'), findsOneWidget);
        expect(rig.focused, 'projects group name');
      });

      testWidgets('focus moved off the handed-back row does not follow a later selection', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.tap(rig.id('projects-new-group'));
        await tester.pump();
        await tester.pump();
        await rig.key(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(rig.focused, 'projects row group:g1');

        await tester.tap(nameField(rig, 'projects-search'), kind: PointerDeviceKind.mouse);
        await tester.pump();
        expect(rig.focused, 'projects search');
        final top = '${rig.home}/code/top';
        await tester.runAsync(() => rig.session.open(top));
        await rig.settle(() => selected(true).matches(tester.getSemantics(rig.row('top')), <Object?, Object?>{}));
        await tester.pump();
        expect(rig.focused, 'projects search');
      });

      testWidgets('Delete group far down a long list: focus on the first row, no row arrowed through selected', (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.runAsync(() async {
          for (var i = 0; i < 20; i++) {
            await rig.registry.add('${rig.home}/code/extra$i');
          }
          await rig.registry.addGroup('Last');
        });
        await tester.pump();
        await rig.focusSearch();
        await rig.key(LogicalKeyboardKey.arrowDown);
        await rig.key(LogicalKeyboardKey.end);
        await rig.key(LogicalKeyboardKey.arrowUp);
        await rig.key(LogicalKeyboardKey.arrowDown);
        expect(rig.focused, 'projects row group:g3');
        expect(find.text('WORK'), findsNothing, reason: 'the first row is not built');
        await rig.key(LogicalKeyboardKey.tab);
        await rig.key(LogicalKeyboardKey.enter);
        await tester.pump(_m.durMenu);
        await rig.key(LogicalKeyboardKey.end);
        await rig.key(LogicalKeyboardKey.enter);
        await tester.pump(_m.durBlink * 2);
        await tester.pump(_m.durExit);
        await rig.confirmByKeys();
        await rig.settle(() => rig.registry.group('g3') == null);
        await tester.pump();
        await tester.pump();
        expect(rig.focused, 'projects row group:g1');
        expectNothingSelected(tester, rig);
      });

      testWidgets('a focused row that is not selected keeps focus when a row lands above it', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        await tester.tap(rig.id('projects-new-group'));
        await tester.pump();
        await tester.pump();
        await rig.key(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(rig.focused, 'projects row group:g1');
        expectNothingSelected(tester, rig);

        final top = '${rig.home}/code/top';
        await tester.runAsync(() => rig.registry.move(top, index: 0));
        await tester.pump();
        await tester.pump();
        expect(rig.id('projects-row-0'), findsOneWidget);
        expect(find.descendant(of: rig.id('projects-row-0'), matching: find.text('top')), findsOneWidget);
        expect(rig.focused, 'projects row group:g1');
        expectNothingSelected(tester, rig);
      });
    });
  });

  group('Clone', () {
    testWidgets('Clone… puts the cursor into the URL field, each time the form opens', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final Finder url = find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText));
      for (final typed in <String>['https://example.com/one.git', 'https://example.com/two.git']) {
        await tester.tap(rig.id('projects-clone'));
        await tester.pump();
        await tester.pump();
        expect(tester.widget<EditableText>(url).focusNode.hasPrimaryFocus, isTrue);
        tester.testTextInput.enterText(typed);
        await tester.pump();
        expect(tester.widget<EditableText>(url).controller.text, typed);
        await tester.tap(rig.id('projects-clone'));
        await tester.pump();
        expect(url, findsNothing, reason: 'the second press closes the form');
      }
    });

    testWidgets('the form pre-fills the destination; Clone is busy until the clone opens; its tooltip is the command', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      final Finder editable = find.byType(EditableText);
      final Finder submit = rig.id('projects-clone-submit');
      final Finder url = find.descendant(of: rig.id('projects-clone-url'), matching: editable);
      final Finder destination = find.descendant(
        of: rig.id('projects-clone-destination'),
        matching: editable,
      );

      await tester.enterText(url, 'https://example.com/team/repo.git');
      await tester.pump();
      expect(tester.widget<EditableText>(destination).controller.text, '${rig.home}/repo');
      final ZsTooltip tooltip = tester.widget<ZsTooltip>(
        find.ancestor(of: submit, matching: find.byType(ZsTooltip)).first,
      );
      expect(tooltip.cmd, "jj git clone --no-colocate 'https://example.com/team/repo.git' '${rig.home}/repo'");
      expect(
        tooltip.message,
        'Copies the remote repository into the folder and opens it as a project (Git: clone).',
      );

      rig.repos.cloneGate = Completer<void>();
      await tester.tap(submit);
      await tester.pump();
      expect(tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Clone')).busy, isTrue);
      expect(tester.widget<ZsTextField>(find.ancestor(of: url, matching: find.byType(ZsTextField))).enabled, isFalse);
      final Finder progress = rig.progress();
      final ZsProgressBar progressAtStart = tester.widget<ZsProgressBar>(progress);
      expect(progressAtStart.value, isNull);
      rig.repos.cloneProgress!.add(const ProgressEvent(1, 'clone', 0.25, ''));
      await tester.pump();
      final ZsProgressBar progressAfterEvent = tester.widget<ZsProgressBar>(progress);
      expect(progressAfterEvent.value, 0.25);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, '${rig.home}/repo');
      expect(rig.id('projects-clone-url'), findsNothing, reason: 'the form closes');
    });

    testWidgets('Cancel stops a running clone; it ends with no failure and the form stays', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.pump();
      rig.repos.cloneGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();

      rig.repos.cancelGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-cancel'));
      await tester.pump();
      expect(
        tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Cancel')).onPressed,
        isNull,
        reason: 'Cancel greys once pressed',
      );
      rig.repos.cancelGate!.complete();
      await rig.settle(() => !tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Clone')).busy);
      expect(rig.repos.log, contains('cancel clone'));
      expect(find.text('Clone failed'), findsNothing);
      expect(rig.progress(), findsNothing);
      expect(rig.id('projects-clone-url'), findsOneWidget, reason: 'the form stays');
      expect(rig.session.current, isNull);
    });

    testWidgets('↩ with the focus on Cancel clones; with the form not ready it does nothing', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      final Finder url = find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText));
      await tester.showKeyboard(url);
      await tabTo(tester, 'projects-clone-cancel');
      await rig.key(LogicalKeyboardKey.enter);
      expect(rig.id('projects-clone-url'), findsOneWidget, reason: 'Clone is off: ↩ does nothing, Cancel included');
      expect(rig.repos.log, isEmpty);

      await tester.enterText(url, 'https://example.com/repo.git');
      await tester.pump();
      await tabTo(tester, 'projects-clone-cancel');
      await rig.key(LogicalKeyboardKey.enter);
      await rig.settle(() => rig.session.current != null);
      expect(rig.repos.log.first, 'clone https://example.com/repo.git ${rig.home}/repo');
    });

    testWidgets('↩ on Cancel while the clone runs does nothing', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.pump();
      await tabTo(tester, 'projects-clone-cancel');
      rig.repos.cloneGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      await rig.key(LogicalKeyboardKey.enter);
      expect(rig.repos.log, isNot(contains('cancel clone')), reason: 'Clone is busy: ↩ does nothing, Cancel included');
      expect(tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Clone')).busy, isTrue);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.current != null);
    });

    testWidgets('↩ in the URL field clones', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.pump();
      await rig.key(LogicalKeyboardKey.enter);
      await rig.settle(() => rig.session.current != null);
      expect(rig.repos.log.first, 'clone https://example.com/repo.git ${rig.home}/repo');
    });

    testWidgets('↩ while the destination holds a composition commits it and clones nothing; the next ↩ clones', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.showKeyboard(
        find.descendant(of: rig.id('projects-clone-destination'), matching: find.byType(EditableText)),
      );
      final destination = '${rig.home}/ime-にほn';
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: destination,
          selection: TextSelection.collapsed(offset: destination.length),
          composing: TextRange(start: destination.length - 3, end: destination.length),
        ),
      );
      await tester.pump();
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse, reason: 'the input method commits');
      await tester.pump();
      expect(rig.repos.log, isEmpty);

      final committed = '${rig.home}/ime-にほん';
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: committed,
          selection: TextSelection.collapsed(offset: committed.length),
        ),
      );
      await tester.pump();
      await rig.key(LogicalKeyboardKey.enter);
      await rig.settle(() => rig.session.current != null);
      expect(rig.repos.log.first, 'clone https://example.com/repo.git $committed');
    });

    testWidgets("a destination that is not empty is refused by the verb with jj's text", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.destination_not_empty');
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();

      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo',
      );
      await tester.pump();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Clone failed'), findsOneWidget);
      expect(find.text('Destination path exists and is not an empty directory'), findsOneWidget);
      expect(rig.repos.log, <String>['clone https://example.com/repo ${rig.home}/repo']);
      expect(rig.id('projects-clone-url'), findsOneWidget, reason: 'the form stays');
    });

    testWidgets('cloning again after a refused clone; cancelling that clone shows no failure', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.refusedThenCloning();
      expect(rig.progress(), findsOneWidget, reason: 'the second clone runs');

      await tester.tap(rig.id('projects-clone-cancel'));
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      expect(rig.repos.log, contains('cancel clone'));
      expect(find.text('Clone failed'), findsNothing);
    });

    testWidgets('a clone that is only listed shows no failure after the refused one before it', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final plain = '${rig.home}/plain';
      rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
      await rig.refusedThenCloning();

      await rig.add(plain);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      expect(rig.registry.entry('${rig.home}/other'), isNotNull, reason: 'the clone is listed');
      expect(rig.session.current, isNull);
      expect(find.text('Clone failed'), findsNothing);
    });

    testWidgets('a URL without a name leaves the destination empty; ~ is the home folder', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      final Finder editable = find.byType(EditableText);
      final Finder url = find.descendant(of: rig.id('projects-clone-url'), matching: editable);
      final Finder destination = find.descendant(
        of: rig.id('projects-clone-destination'),
        matching: editable,
      );

      await tester.enterText(url, 'git@github.com:');
      await tester.pump();
      expect(tester.widget<EditableText>(destination).controller.text, isEmpty);
      expect(tester.widget<ZsButton>(find.widgetWithText(ZsButton, 'Clone')).onPressed, isNull);

      await tester.enterText(destination, '~/elsewhere/repo');
      await tester.enterText(url, 'https://example.com/repo.git');
      await tester.pump();
      final Finder submit = rig.id('projects-clone-submit');
      final ZsTooltip tooltip = tester.widget<ZsTooltip>(
        find.ancestor(of: submit, matching: find.byType(ZsTooltip)).first,
      );
      expect(tooltip.cmd, "jj git clone --no-colocate 'https://example.com/repo.git' '${rig.home}/elsewhere/repo'");
      await tester.tap(submit);
      await rig.settle(() => rig.session.current != null);
      expect(rig.repos.log.first, 'clone https://example.com/repo.git ${rig.home}/elsewhere/repo');
    });

    testWidgets('a clone lands in the selected group; Clone… is disabled while it runs', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      final Finder cloneButton = rig.id('projects-clone');
      await tester.tap(cloneButton);
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.pump();

      rig.repos.cloneGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      expect(tester.getSemantics(cloneButton), isSemantics(isEnabled: false));
      await tester.tap(cloneButton, warnIfMissed: false);
      await tester.pump();
      expect(rig.id('projects-clone-url'), findsOneWidget, reason: 'the running clone keeps its form');

      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.current != null);
      expect(rig.registry.entry('${rig.home}/repo')!.group, 'g2');
    });
  });

  group('closing the window', () {
    testWidgets('with nothing running the red button closes the window at once', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();

      await rig.windows.redButton!();
      await tester.pump();
      expect(rig.windows.closed, <String>[projectsWindowKey]);
      expect(rig.id('leave-sheet'), findsNothing);
    });

    testWidgets(
      'during a clone it asks with Cancel, Stop and Close and Wait and Close; Esc keeps the window and clone',
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump();
        await rig.startClone();

        final ValueGetter<bool> closeAsked = rig.redButton();
        await rig.sheetIn();
        expect(find.text('Close while the clone runs?'), findsOneWidget);
        expect(find.text('https://example.com/repo.git into ~/repo', findRichText: true), findsOneWidget);
        expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Close', 'Wait and Close']);
        for (final old in <String>['Stop Clone', 'Close When Done', 'Keep Open']) {
          expect(find.text(old), findsNothing, reason: old);
        }
        expect(_focusOf(tester, 'Wait and Close').hasPrimaryFocus, isTrue, reason: 'Wait and Close is the default');

        await rig.key(LogicalKeyboardKey.escape);
        await rig.sheetOut();
        expect(closeAsked(), isTrue);
        expect(rig.id('leave-sheet'), findsNothing);
        expect(rig.windows.closed, isEmpty);
        expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');
        rig.repos.cloneGate!.complete();
        await rig.settle(() => rig.session.current != null);
        expect(rig.windows.closed, isEmpty, reason: 'Cancel asked for nothing more');
      },
    );

    testWidgets('↩ chooses Wait and Close: the sheet waits, and the window closes once the clone opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      rig.redButton();
      await rig.sheetIn();
      await rig.key(LogicalKeyboardKey.enter);
      expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Close', 'Wait and Close']);
      expect(rig.windows.closed, isEmpty, reason: 'the clone still runs');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(rig.windows.closed, <String>[projectsWindowKey]);
      expect(rig.session.current?.path, '${rig.home}/repo');
    });

    testWidgets("the waiting sheet shows the clone's progress", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      final Finder bar = find.byWidgetPredicate((w) => w is ZsProgressBar && w.identifier == 'leave-progress');
      expect(tester.widget<ZsProgressBar>(bar).value, isNull);
      rig.repos.cloneProgress!.add(const ProgressEvent(1, 'clone', 0.25, ''));
      await tester.pump();
      expect(tester.widget<ZsProgressBar>(bar).value, 0.25);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.windows.closed.isNotEmpty);
    });

    testWidgets("Stop and Close stops the clone as the form's Cancel does, then closes the window", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      rig.redButton();
      await rig.choose('Stop and Close');
      expect(rig.repos.log, contains('cancel clone'));
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(rig.windows.closed, <String>[projectsWindowKey]);
      expect(rig.session.current, isNull, reason: 'the clone stopped');
    });

    testWidgets(
      'a clone that fails while the sheet waits shows its reason; Keep Open keeps the window, with no second dialog',
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump();
        rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route');
        await rig.startClone();

        rig.redButton();
        await rig.choose('Wait and Close');
        rig.repos.cloneGate!.complete();
        await rig.settle(() => find.text('The clone failed. Close anyway?').evaluate().isNotEmpty);
        await rig.sheetIn();
        expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('no route')), findsOneWidget);
        expect(find.text('jj recorded nothing.'), findsNothing);
        expect(rig.leaveButtons(), <String>['Keep Open', 'Retry', 'Close Anyway']);
        expect(_focusOf(tester, 'Keep Open').hasPrimaryFocus, isTrue);
        expect(rig.windows.closed, isEmpty);

        await rig.key(LogicalKeyboardKey.enter);
        await rig.sheetOut();
        expect(rig.id('leave-sheet'), findsNothing);
        expect(rig.failure, findsNothing);
        expect(rig.windows.closed, isEmpty);
        await rig.windows.redButton!();
        await tester.pump();
        expect(rig.windows.closed, <String>[projectsWindowKey], reason: 'nothing runs now');
      },
    );

    testWidgets('a clone that opens while the sheet still asks takes the sheet away and closes the window', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      final ValueGetter<bool> closeAsked = rig.redButton();
      await rig.sheetIn();
      expect(find.text('Close while the clone runs?'), findsOneWidget);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(closeAsked(), isTrue);
      expect(rig.windows.closed, <String>[projectsWindowKey]);
      await rig.sheetOut();
      expect(rig.id('leave-sheet'), findsNothing);
    });

    testWidgets("a clone refused for a destination that is not empty shows jj's text in the failed sheet", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.destination_not_empty');
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Close anyway?').evaluate().isNotEmpty);
      await rig.sheetIn();
      expect(
        find.descendant(
          of: rig.id('leave-sheet'),
          matching: find.text('Destination path exists and is not an empty directory'),
        ),
        findsOneWidget,
      );
      expect(rig.leaveButtons(), <String>['Keep Open', 'Retry', 'Close Anyway']);
      expect(rig.windows.closed, isEmpty);

      await rig.choose('Keep Open');
      expect(rig.failure, findsNothing, reason: 'the sheet showed it');
    });

    testWidgets('a clone that fails while the sheet still asks shows its failure in the sheet', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      rig.redButton();
      await rig.sheetIn();
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Close anyway?').evaluate().isNotEmpty);
      expect(rig.windows.closed, isEmpty);
    });

    testWidgets('Retry clones again with the same URL, destination and group, waits, then closes the window', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      final destination = '${rig.home}/repo';
      rig.repos.creationFailures[destination] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Close anyway?').evaluate().isNotEmpty);
      await rig.sheetIn();
      rig.repos
        ..creationFailures.remove(destination)
        ..cloneGate = Completer<void>()
        ..log.clear();
      await rig.choose('Retry');
      expect(rig.repos.log, <String>['clone https://example.com/repo.git $destination']);
      expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
      expect(find.text('Clone failed'), findsNothing, reason: 'the clone runs again');
      expect(rig.windows.closed, isEmpty);

      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(rig.registry.entry(destination)!.group, 'g2');
      expect(rig.windows.closed, <String>[projectsWindowKey]);
    });

    testWidgets('Close Anyway closes the window after a failed clone', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Close anyway?').evaluate().isNotEmpty);
      await rig.choose('Close Anyway');
      expect(rig.windows.closed, <String>[projectsWindowKey]);
    });

    // A clone that opens closes Projects in the app whatever the answer (the window coordinator's rule); a cancelled
    // one is where Cancel and Wait and Close differ.
    testWidgets("Cancel after Wait and Close keeps the window open when the form's Cancel then stops the clone", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      await rig.choose('Cancel');
      await rig.sheetOut();
      await tester.tap(rig.id('projects-clone-cancel'));
      await rig.settle(() => rig.repos.log.contains('cancel clone') && rig.progress().evaluate().isEmpty);
      await tester.pump();
      expect(rig.windows.closed, isEmpty);
    });

    testWidgets('Wait and Close closes the window when the clone is only listed: leaving a project was refused', (
      tester,
    ) async {
      final rig = _Rig(tester);
      final answers = <bool>[false];
      rig.mayLeave = () async => answers.removeAt(0);
      await rig.pump();
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      final opened = '${rig.home}/code/top';
      rig.repos.readings[opened] = const ProjectReading(status: ProjectStatus.clean);
      await tester.runAsync(() => rig.session.open(opened));
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(answers, isEmpty, reason: 'leaving ~/code/top was asked and refused');
      expect(rig.session.current?.path, opened);
      expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
    });

    testWidgets('Wait and Close closes the window once the clone ended cancelled', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.cancelled');
      await rig.startClone();

      rig.redButton();
      await rig.choose('Wait and Close');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(rig.windows.closed, <String>[projectsWindowKey]);
      expect(rig.session.current, isNull);
    });

    testWidgets('during a creation it asks without Stop; Wait and Close closes once the project opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreation(RepoKind.neither, 'Create');

      rig.redButton();
      await rig.sheetIn();
      expect(find.text('Close while the project is created?'), findsOneWidget);
      expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('~/plain')), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Wait and Close']);
      expect(_focusOf(tester, 'Wait and Close').hasPrimaryFocus, isTrue);

      await rig.choose('Wait and Close');
      expect(find.text('Waiting for ~/plain to be created…'), findsOneWidget);
      expect(rig.windows.closed, isEmpty);
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current != null);
      expect(rig.windows.closed, isEmpty, reason: 'the creation ends once its offer sheet has left');
      await rig.sheetOut();
      expect(rig.session.current?.path, '${rig.home}/plain');
      expect(rig.windows.closed, <String>[projectsWindowKey]);
    });

    testWidgets('during a conversion it asks without Stop; Wait and Close closes once the project opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreation(RepoKind.git, 'Convert');

      rig.redButton();
      await rig.sheetIn();
      expect(find.text('Close while the project is created?'), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Wait and Close']);

      await rig.choose('Wait and Close');
      expect(rig.windows.closed, isEmpty);
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      expect(rig.session.current?.path, '${rig.home}/plain');
      expect(rig.windows.closed, <String>[projectsWindowKey]);
    });

    for (final (RepoKind kind, String button, String verb) in <(RepoKind, String, String)>[
      (RepoKind.neither, 'Create', 'init'),
      (RepoKind.git, 'Convert', 'convert'),
    ]) {
      testWidgets('a failed $verb shows its reason; Retry runs the same $verb again and waits', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        final plain = '${rig.home}/plain';
        rig.repos.creationFailures[plain] = const ZanshinFfiException('jj.io_error', 'Permission denied');
        await rig.startCreation(kind, button);

        rig.redButton();
        await rig.choose('Wait and Close');
        rig.repos.creationGate!.complete();
        await rig.sheetOut();
        await rig.settle(() => find.text('Creating the project failed. Close anyway?').evaluate().isNotEmpty);
        await rig.sheetIn();
        expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('Permission denied')), findsOneWidget);
        expect(rig.leaveButtons(), <String>['Keep Open', 'Retry', 'Close Anyway']);

        rig.repos
          ..creationFailures.remove(plain)
          ..creationGate = Completer<void>()
          ..log.clear();
        await rig.choose('Retry');
        expect(rig.repos.log, <String>['$verb $plain']);
        expect(find.text('Waiting for ~/plain to be created…'), findsOneWidget);
        rig.repos.creationGate!.complete();
        await rig.settle(() => rig.windows.closed.isNotEmpty);
        expect(rig.session.current?.path, plain);
      });

      for (final (String cause, ZanshinFfiException failure, bool hasDialog) in <(String, ZanshinFfiException, bool)>[
        ('', const ZanshinFfiException('jj.io_error', 'Permission denied'), false),
        (' on a config file Settings can edit', _brokenFile('/c/config.toml', scope: ConfigScope.user), true),
      ]) {
        testWidgets(
          'a failed $verb whose Retry fails again under the sheet$cause has ${hasDialog ? 'its' : 'no'} dialog after '
          'Keep Open',
          (tester) async {
            final rig = _Rig(tester);
            await rig.pump();
            rig.repos.creationFailures['${rig.home}/plain'] = failure;
            await rig.startCreation(kind, button);
            final Finder failed = find.text('Creating the project failed. Close anyway?');

            rig.redButton();
            await rig.choose('Wait and Close');
            rig.repos.creationGate!.complete();
            await rig.sheetOut();
            await rig.settle(() => failed.evaluate().isNotEmpty);
            rig.repos.creationGate = Completer<void>();
            await rig.choose('Retry');
            expect(failed, findsNothing, reason: 'it runs again');
            rig.repos.creationGate!.complete();
            await rig.settle(() => failed.evaluate().isNotEmpty);
            expect(rig.failure, findsNothing);

            await rig.choose('Keep Open');
            expect(rig.sheets(), isEmpty);
            expect(rig.failureButtons(), hasDialog ? <String>['Cancel', 'Open config file'] : isEmpty);
            if (hasDialog) {
              await rig.pressFailure('Cancel');
              expect(rig.failure, findsNothing, reason: 'one dialog, not one for each try');
            }
          },
        );
      }
    }
  });

  group('quitting', () {
    testWidgets(
      '⌘Q during a clone asks on the Projects window; Cancel keeps the app and the clone, Wait and Quit quits',
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
        await rig.pump();
        await rig.startClone();

        final ValueGetter<AppExitResponse?> first = rig.quit();
        await rig.sheetIn();
        expect(rig.leave.window, projectsWindowKey);
        expect(find.text('Quit while the clone runs?'), findsOneWidget);
        expect(find.text('https://example.com/repo.git into ~/repo', findRichText: true), findsOneWidget);
        expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Quit', 'Wait and Quit']);
        expect(_focusOf(tester, 'Wait and Quit').hasPrimaryFocus, isTrue);
        expect(first(), isNull, reason: 'the app does not quit yet');

        await rig.choose('Cancel');
        expect(first(), AppExitResponse.cancel);
        await rig.sheetOut();
        expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');

        final ValueGetter<AppExitResponse?> second = rig.quit();
        await rig.choose('Wait and Quit');
        expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
        expect(second(), isNull);
        rig.repos.cloneGate!.complete();
        await rig.settle(() => second() != null);
        expect(second(), AppExitResponse.exit);
        expect(rig.session.current?.path, '${rig.home}/repo', reason: "the clone's own switch went");
      },
    );

    testWidgets("Stop and Quit stops the clone as the form's Cancel does, then quits", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await rig.choose('Stop and Quit');
      expect(rig.repos.log, contains('cancel clone'));
      await rig.settle(() => answer() != null);
      expect(answer(), AppExitResponse.exit);
      expect(rig.session.current, isNull);
    });

    testWidgets('a clone that fails while the quit sheet waits keeps the app; Retry clones again and quits after it', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final destination = '${rig.home}/repo';
      rig.repos.creationFailures[destination] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await rig.choose('Wait and Quit');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Quit anyway?').evaluate().isNotEmpty);
      await rig.sheetIn();
      expect(answer(), isNull);
      expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('no route')), findsOneWidget);
      expect(find.text('jj recorded nothing.'), findsNothing);
      expect(rig.leaveButtons(), <String>['Keep Open', 'Retry', 'Quit Anyway']);

      rig.repos
        ..creationFailures.remove(destination)
        ..cloneGate = Completer<void>()
        ..log.clear();
      await rig.choose('Retry');
      expect(rig.repos.log, <String>['clone https://example.com/repo.git $destination']);
      expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => answer() != null);
      expect(answer(), AppExitResponse.exit);
    });

    testWidgets('⌘Q during a creation asks without Stop', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreation(RepoKind.neither, 'Create');

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await rig.sheetIn();
      expect(find.text('Quit while the project is created?'), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Wait and Quit']);
      await rig.choose('Wait and Quit');
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
      await rig.settle(() => answer() != null);
      expect(answer(), AppExitResponse.exit);
    });

    testWidgets('⌘Q with a clone and a push asks once in one sheet naming both; Wait and Quit waits for both', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
      await rig.pump(mainHost: true);
      await rig.startClone();
      final FakeRemoteSync remotes = await rig.holdPush();

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await rig.sheetIn();
      expect(rig.leave.window, mainWindowKey, reason: 'neither window is key: the project window');
      expect(rig.id('leave-sheet'), findsOneWidget);
      expect(find.text('Quit while 2 actions run?'), findsOneWidget);
      expect(find.text('Pushing to origin. A stopped push may already have reached it.'), findsOneWidget);
      expect(find.text('https://example.com/repo.git into ~/repo', findRichText: true), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Quit', 'Wait and Quit']);
      expect(await rig.windows.mayClose(kind: LeaveKind.quit), isFalse, reason: 'a second ⌘Q is refused');
      await tester.pump();
      expect(find.text('Quit while 2 actions run?'), findsOneWidget, reason: 'the sheet stays');

      await rig.choose('Wait and Quit');
      expect(find.text('Waiting for 2 actions…'), findsOneWidget);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.registry.entry('${rig.home}/repo') != null);
      expect(answer(), isNull, reason: 'the push still runs');
      remotes.pushGate!.complete();
      await rig.settle(() => answer() != null);
      expect(answer(), AppExitResponse.exit);
    });

    for (final (String cause, ZanshinFfiException failure, bool hasDialog) in <(String, ZanshinFfiException, bool)>[
      ('', const ZanshinFfiException('jj.network_error', 'no route'), false),
      (' on a config file Settings can edit', _brokenFile('/c/config.toml', scope: ConfigScope.user), true),
    ]) {
      testWidgets('a clone that fails$cause under the quit sheet on the project window has no dialog while the push '
          'runs, and ${hasDialog ? 'its' : 'none'} after Keep Open', (tester) async {
        final rig = _Rig(tester);
        rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
        await rig.pump(mainHost: true);
        rig.repos.creationFailures['${rig.home}/repo'] = failure;
        await rig.startClone();
        final FakeRemoteSync remotes = await rig.holdPush();

        rig.quit();
        await rig.choose('Wait and Quit');
        expect(rig.leave.window, mainWindowKey);
        rig.repos.cloneGate!.complete();
        await rig.settle(() => !rig.leave.working);
        expect(rig.failure, findsNothing, reason: 'the push still runs');

        remotes.pushGate!.complete();
        await rig.settle(() => find.text('The clone failed. Quit anyway?').evaluate().isNotEmpty);
        expect(rig.failure, findsNothing);
        await rig.choose('Keep Open');
        expect(rig.sheets(), isEmpty);
        expect(rig.failureButtons(), hasDialog ? <String>['Cancel', 'Open config file'] : isEmpty);
      });
    }

    testWidgets('a clone and a push that both fail under the quit sheet: its title counts them', (tester) async {
      const failure = ZanshinFfiException('jj.network_error', 'no route');
      final rig = _Rig(tester);
      await rig.pump(mainHost: true);
      rig.repos.creationFailures['${rig.home}/repo'] = failure;
      await rig.startClone();
      final FakeRemoteSync remotes = await rig.holdPush();
      remotes.pushAnswer = (_) => throw failure;

      rig.quit();
      await rig.choose('Wait and Quit');
      rig.repos.cloneGate!.complete();
      remotes.pushGate!.complete();
      await rig.settle(() => rig.leaveButtons().contains('Quit Anyway'));
      expect(find.text('2 actions failed. Quit anyway?'), findsOneWidget);
      await rig.choose('Keep Open');
    });

    testWidgets('⌘Q with a creation and a push asks once in one sheet without Stop', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(mainHost: true);
      await rig.startCreation(RepoKind.neither, 'Create');
      final FakeRemoteSync remotes = await rig.holdPush();

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await rig.sheetIn();
      expect(rig.id('leave-sheet'), findsOneWidget);
      expect(find.text('Quit while 2 actions run?'), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Wait and Quit']);
      expect(find.text('Stop and Quit'), findsNothing);

      await rig.choose('Cancel');
      expect(answer(), AppExitResponse.cancel);
      remotes.pushGate!.complete();
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current != null);
      await rig.sheetOut();
    });

    testWidgets('⌘Q while the close sheet waits for a clone asks with Quit verbs', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      final ValueGetter<bool> closeAsked = rig.redButton();
      await rig.choose('Wait and Close');
      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await rig.sheetIn();
      expect(closeAsked(), isTrue, reason: 'the quit took the sheet over');
      expect(find.text('Quit while the clone runs?'), findsOneWidget);
      expect(answer(), isNull);
      await rig.choose('Cancel');
      expect(answer(), AppExitResponse.cancel);
      expect(rig.windows.closed, isEmpty);
    });

    testWidgets('a clone that outlives the Projects window still asks on ⌘Q, on the project window, until it ends', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();
      // Opening a project from the list closes the Projects window; only the project window's host is left.
      await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.leave, child: const SizedBox.expand())));
      await tester.pump();

      final ValueGetter<AppExitResponse?> first = rig.quit();
      await rig.sheetIn();
      expect(find.text('Quit while the clone runs?'), findsOneWidget);
      expect(first(), isNull);
      await rig.choose('Cancel');
      expect(first(), AppExitResponse.cancel);
      await rig.sheetOut();

      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
      expect(rig.session.current, isNull, reason: 'nobody comes back to the closed window');
      final ValueGetter<AppExitResponse?> second = rig.quit();
      await tester.pump();
      expect(second(), AppExitResponse.exit);
      expect(rig.id('leave-sheet'), findsNothing);
    });

    testWidgets('a creation that outlives the Projects window still asks on ⌘Q, until it ends', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreation(RepoKind.neither, 'Create');
      await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.leave, child: const SizedBox.expand())));
      await tester.pump();

      final ValueGetter<AppExitResponse?> first = rig.quit();
      await rig.sheetIn();
      expect(find.text('Quit while the project is created?'), findsOneWidget);
      await rig.choose('Cancel');
      expect(first(), AppExitResponse.cancel);

      rig.repos.creationGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect(rig.registry.entry(rig.made(_Work.creation)), isNotNull);
      expect(rig.session.current, isNull, reason: 'nobody comes back to the closed window');
      final ValueGetter<AppExitResponse?> second = rig.quit();
      await tester.pump();
      expect(second(), AppExitResponse.exit);
    });

    testWidgets('a creation through while its offer sheet still leaves ends when the Projects window goes then', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreation(RepoKind.neither, 'Create');
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current != null);
      // The window goes before the offer sheet's exit ended.
      await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.leave, child: const SizedBox.expand())));
      await tester.pump();

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await tester.pump();
      expect(answer(), AppExitResponse.exit);
      expect(rig.id('leave-sheet'), findsNothing);
    });

    testWidgets('⌘Q with nothing running quits without a sheet', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();

      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await tester.pump();
      expect(answer(), AppExitResponse.exit);
      expect(rig.id('leave-sheet'), findsNothing);
    });
  });

  group('opening during a clone', () {
    testWidgets('opening a project asks on the Projects window and opens nothing; Esc keeps all, the clone runs on', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.sheetIn();
      expect(rig.leave.window, projectsWindowKey);
      expect(find.text('Open while the clone runs?'), findsOneWidget);
      expect(find.text('https://example.com/repo.git into ~/repo', findRichText: true), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Open', 'Wait and Open']);
      expect(_focusOf(tester, 'Wait and Open').hasPrimaryFocus, isTrue, reason: 'Wait and Open is the default');
      expect(rig.opened, isEmpty);
      expect(rig.session.current, isNull);

      await rig.key(LogicalKeyboardKey.escape);
      await rig.sheetOut();
      expect(rig.id('leave-sheet'), findsNothing);
      expect(rig.opened, isEmpty);
      expect(rig.session.current, isNull);
      expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.current != null);
      expect(rig.session.current?.path, '${rig.home}/repo', reason: 'the clone opens its own project as before');
    });

    testWidgets('Wait and Open waits; the clone ends only listed, then the chosen project opens', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.choose('Wait and Open');
      expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
      expect(rig.opened, isEmpty);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
      expect(rig.opened, hasLength(1), reason: 'the clone did not open');
      expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
    });

    testWidgets('Cancel while it waits opens nothing; the clone then opens its own project', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.choose('Wait and Open');
      await rig.choose('Cancel');
      expect(rig.id('leave-sheet'), findsNothing);
      expect(rig.opened, isEmpty);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, '${rig.home}/repo');
      expect(rig.opened, hasLength(1), reason: 'the chosen project did not open');
    });

    testWidgets('a quit while the open sheet shows is refused; the open sheet stays', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.sheetIn();
      final ValueGetter<AppExitResponse?> answer = rig.quit();
      await tester.pump();
      expect(answer(), AppExitResponse.cancel);
      await rig.sheetIn();
      expect(find.text('Open while the clone runs?'), findsOneWidget);
      expect(find.text('Quit while the clone runs?'), findsNothing);
      expect(rig.leave.kind, LeaveKind.open);
    });

    testWidgets('several folders dropped during a clone are listed without asking', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();
      final jj = '${rig.home}/dropped-jj';
      final other = '${rig.home}/dropped-other';

      shell.folderDragHandler!(
        FolderDropped(
          viewId: tester.view.viewId,
          position: tester.getCenter(rig.row('MOBILE')),
          paths: <String>[jj, other],
        ),
      );
      await rig.settle(() => rig.registry.entry(other) != null);
      expect(rig.id('leave-sheet'), findsNothing);
      expect(rig.registry.entry(jj), isNotNull);
      expect(rig.opened, isEmpty);
      expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.current != null);
    });

    testWidgets("Stop and Open stops the clone as the form's Cancel does, then opens the project", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.choose('Stop and Open');
      expect(rig.repos.log, contains('cancel clone'));
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
      expect(rig.registry.entry('${rig.home}/repo'), isNull, reason: 'the clone stopped');
    });

    testWidgets('a clone that fails while it waits shows its reason; Retry clones again, lists it, then opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.tap(find.text('MOBILE'));
      await tester.pump();
      final destination = '${rig.home}/repo';
      rig.repos.creationFailures[destination] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.choose('Wait and Open');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Open anyway?').evaluate().isNotEmpty);
      await rig.sheetIn();
      expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('no route')), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Keep Open', 'Retry', 'Open Anyway']);
      expect(_focusOf(tester, 'Keep Open').hasPrimaryFocus, isTrue);
      expect(rig.opened, isEmpty);

      rig.repos
        ..creationFailures.remove(destination)
        ..cloneGate = Completer<void>()
        ..log.clear();
      await rig.choose('Retry');
      expect(rig.repos.log, <String>['clone https://example.com/repo.git $destination']);
      expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
      expect(rig.opened, isEmpty);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
      expect(rig.opened, hasLength(1), reason: 'the retried clone did not open');
      expect(rig.registry.entry(destination)!.group, 'g2');
    });

    testWidgets('after a failed clone Keep Open opens nothing, and Open Anyway opens the project', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      rig.repos.creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      await rig.doubleClick('top');
      await rig.choose('Wait and Open');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Open anyway?').evaluate().isNotEmpty);
      await rig.sheetIn();
      await rig.key(LogicalKeyboardKey.enter);
      await rig.sheetOut();
      expect(rig.id('leave-sheet'), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.opened, isEmpty, reason: 'Keep Open');
      expect(rig.failure, findsNothing, reason: 'the leave sheet showed it');

      // The form keeps the failed clone's URL: Clone runs it again.
      rig.repos.cloneGate = Completer<void>();
      await tester.tap(rig.id('projects-clone-submit'));
      await tester.pump();
      await rig.doubleClick('top');
      await rig.choose('Wait and Open');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('The clone failed. Open anyway?').evaluate().isNotEmpty);
      await rig.choose('Open Anyway');
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
    });

    testWidgets('Add folder asks too; Cancel opens nothing', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      rig.env.pickerAnswers.add(rig.top);
      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      expect(find.text('Open while the clone runs?'), findsOneWidget);
      await rig.choose('Cancel');
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.opened, isEmpty);
      expect(rig.repos.log, isNot(contains('open ${rig.top}')));
    });

    for (final (String name, String folder, String? root, RepoKind kind, String button, String call, bool drop)
        in <(String, String, String?, RepoKind, String, String, bool)>[
          ('a plain folder', 'plain', null, RepoKind.neither, 'Create', 'init', false),
          ('a Git repository dropped from Finder', 'legacy', null, RepoKind.git, 'Convert', 'convert', true),
          ('a folder inside a jj repository', 'root/src', 'root', RepoKind.jj, 'Add', 'open', false),
          ('a folder inside a Git repository', 'legacy/src', 'legacy', RepoKind.git, 'Convert', 'convert', false),
        ]) {
      testWidgets('$name shows its offer first; confirming it asks, Cancel keeps the offer, Wait and Open waits', (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump();
        final path = '${rig.home}/$folder';
        final target = '${rig.home}/${root ?? folder}';
        rig.repos.detections[path] = root == null
            ? RepoDetectResult(kind: kind)
            : RepoDetectResult(kind: RepoKind.neither, suggestedRoot: target, suggestedKind: kind);
        await rig.startClone();

        await rig.add(path, drop: drop);
        expect(rig.sheets(), <String>['projects-offer']);

        await rig.pressOffer(button);
        await rig.sheetIn();
        expect(rig.sheets(), <String>['leave-sheet', 'projects-offer']);
        expect(find.text('Open while the clone runs?'), findsOneWidget);
        await rig.choose('Cancel');
        expect(rig.sheets(), <String>['projects-offer'], reason: 'the offer stays');
        expect(rig.repos.log, isNot(contains('$call $target')));

        await rig.pressOffer(button);
        await rig.choose('Wait and Open');
        expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
        expect(rig.repos.log, isNot(contains('$call $target')));
        rig.repos.cloneGate!.complete();
        await rig.settle(() => rig.session.current != null);
        await rig.sheetOut();
        expect(rig.repos.log, contains('$call $target'));
        expect(rig.session.current?.path, target);
        expect(rig.registry.entry(target)!.group, drop ? 'g2' : null, reason: 'it lands where it was dropped');
        expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
        expect(rig.opened, hasLength(1), reason: 'the clone did not open');
      });
    }

    for (final (String name, RepoKind kind) in <(String, RepoKind)>[
      ('a jj repository', RepoKind.jj),
      ('a plain folder', RepoKind.neither),
    ]) {
      testWidgets('the Projects window going while $name is being checked asks and opens nothing', (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        final path = '${rig.home}/added';
        rig.repos.detections[path] = RepoDetectResult(kind: kind);
        await rig.startClone();
        final Completer<void> check = rig.repos.detectGate = Completer<void>();
        await rig.add(path);
        await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.leave, child: const SizedBox.expand())));
        await tester.pump();

        check.complete();
        await rig.sheetIn();
        expect(tester.takeException(), isNull);
        expect(rig.leave.shown, isFalse);
        expect(rig.session.current, isNull);
        expect(rig.opened, isEmpty);
        expect(rig.repos.log, isNot(contains('open $path')));

        rig.repos.cloneGate!.complete();
        await rig.settle(() => !rig.leave.working);
        expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
        expect(rig.session.current, isNull, reason: 'nobody comes back to the closed window');
      });
    }

    testWidgets('cancelling the offer asks nothing and opens nothing; the clone runs on and opens its own project', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final plain = '${rig.home}/plain';
      rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
      await rig.startClone();

      await rig.add(plain);
      expect(rig.sheets(), <String>['projects-offer']);
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.opened, isEmpty);
      expect(rig.session.current, isNull);
      expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');

      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, '${rig.home}/repo');
      expect(rig.registry.entry(plain), isNull);
    });

    testWidgets(
      "a clone that succeeds behind the offer is only listed, with jj's warnings for the project window; the offer "
      'stays and can be confirmed',
      (tester) async {
        final rig = _Rig(tester);
        await rig.pump();
        final plain = '${rig.home}/plain';
        rig.repos
          ..detections[plain] = const RepoDetectResult(kind: RepoKind.neither)
          ..creationWarnings['${rig.home}/repo'] = const <ZanshinWarning>[
            ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.'),
          ];
        await rig.startClone();

        await rig.add(plain);
        expect(rig.sheets(), <String>['projects-offer']);
        rig.repos.cloneGate!.complete();
        await rig.settle(() => rig.progress().evaluate().isEmpty);
        expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
        expect(rig.listed(), <String>['Cloned repo']);
        expect(rig.session.listedReports.value.single.warnings.single.message, 'Failed to import refs.');
        expect(find.text('Cloned repo'), findsNothing);
        expect(rig.session.current, isNull);
        expect(rig.opened, isEmpty);
        expect(rig.sheets(), <String>['projects-offer']);

        await rig.pressOffer('Create');
        expect(rig.sheets(), <String>['projects-offer'], reason: 'nothing runs any more');
        await rig.settle(() => rig.session.current != null);
        await rig.sheetOut();
        expect(rig.session.current?.path, plain);
        expect(rig.opened, hasLength(1));
      },
    );

    testWidgets('cancelling the offer once the clone behind it is listed shows no clone form; Clone… opens it empty', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final plain = '${rig.home}/plain';
      rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
      await rig.startClone();

      await rig.add(plain);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
      expect(rig.opened, isEmpty);
      expect(rig.id('projects-clone-url'), findsNothing, reason: 'the clone is through: its form closes');

      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      for (final field in <String>['projects-clone-url', 'projects-clone-destination']) {
        final Finder text = find.descendant(of: rig.id(field), matching: find.byType(EditableText));
        expect(tester.widget<EditableText>(text).controller.text, isEmpty, reason: field);
      }
    });

    testWidgets('a clone that fails behind the offer shows its dialog once the offer is gone', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final plain = '${rig.home}/plain';
      rig.repos
        ..detections[plain] = const RepoDetectResult(kind: RepoKind.neither)
        ..creationFailures['${rig.home}/repo'] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();

      await rig.add(plain);
      expect(rig.sheets(), <String>['projects-offer']);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.leave.working);
      expect(rig.failure, findsNothing);
      expect(rig.sheets(), <String>['projects-offer']);

      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.failureText(), <String>['Clone failed', 'no route']);
      expect(find.text('https://example.com/repo.git'), findsOneWidget, reason: 'the form stays filled');
    });

    testWidgets('a folder that is missing or cannot be read shows its failure and asks nothing; the clone runs on', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final missing = '${rig.home}/missing';
      final locked = '${rig.home}/locked';
      rig.repos
        ..detections[missing] = const RepoDetectResult(kind: RepoKind.pathNotFound)
        ..detectFailures[locked] = const ZanshinFfiException('jj.detect_failed', 'Permission denied');
      await rig.startClone();

      await rig.add(missing);
      expect(rig.sheets(), isEmpty);
      expect(rig.failureText(), <String>['$missing does not exist.']);
      await rig.pressFailure('OK');

      await rig.add(locked);
      expect(rig.sheets(), isEmpty);
      expect(rig.failureText(), <String>['Could not open locked', 'Permission denied']);
      await rig.pressFailure('OK');
      expect(rig.progress(), findsOneWidget, reason: 'the clone runs on');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.current != null);
    });

    testWidgets('a clone that succeeds while the folder is being checked is only listed; then the folder opens', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startClone();

      final Completer<void> check = rig.repos.detectGate = Completer<void>();
      await rig.add(rig.top);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
      expect(rig.session.current, isNull);
      expect(rig.opened, isEmpty);
      expect(rig.sheets(), isEmpty, reason: 'nothing is known about the folder yet');
      expect(rig.id('projects-clone-url'), findsNothing, reason: 'the clone is through: its form closes');

      check.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
      expect(rig.opened, hasLength(1));
    });

    testWidgets(
      "a clone that succeeds while the folder is being checked is only listed; then the folder's offer shows",
      (
        tester,
      ) async {
        final rig = _Rig(tester);
        await rig.pump();
        final plain = '${rig.home}/plain';
        rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
        await rig.startClone();

        final Completer<void> check = rig.repos.detectGate = Completer<void>();
        await rig.add(plain);
        rig.repos.cloneGate!.complete();
        await rig.settle(() => rig.progress().evaluate().isEmpty);
        expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
        expect(rig.session.current, isNull);
        expect(rig.opened, isEmpty);

        check.complete();
        await rig.sheetIn();
        expect(rig.sheets(), <String>['projects-offer']);
      },
    );

    testWidgets("an offer's Create asks when a clone started while the offer showed; Cancel keeps the offer", (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      final plain = '${rig.home}/plain';
      rig.repos.detections[plain] = const RepoDetectResult(kind: RepoKind.neither);
      await tester.tap(rig.id('projects-clone'));
      await tester.pump();
      await tester.enterText(
        find.descendant(of: rig.id('projects-clone-url'), matching: find.byType(EditableText)),
        'https://example.com/repo.git',
      );
      await tester.pump();
      rig.env.pickerAnswers.add(plain);
      await tester.tap(rig.id('projects-add-directory'));
      await tester.pump();
      await rig.sheetIn();
      expect(rig.id('projects-offer'), findsOneWidget);
      // The offer covers the form: its Clone runs as a clone started elsewhere would.
      rig.repos.cloneGate = Completer<void>();
      tester
          .widget<ZsButton>(find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'projects-clone-submit'))
          .onPressed!();
      await tester.pump();

      await tester.tap(find.descendant(of: rig.id('projects-offer'), matching: find.text('Create')));
      await tester.pump();
      await rig.sheetIn();
      expect(find.text('Open while the clone runs?'), findsOneWidget);
      await rig.choose('Cancel');
      await tester.pump(const Duration(milliseconds: 100));
      expect(rig.repos.log, isNot(contains('init $plain')));
      expect(rig.id('projects-offer'), findsOneWidget, reason: 'the offer stays');
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.registry.entry('${rig.home}/repo') != null);
    });

    testWidgets('with a push of the open project one sheet on the Projects window names both; the clone is listed', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
      await rig.pump(openUnderHome: 'code/work/api-server', mainHost: true);
      final open = '${rig.home}/code/work/api-server';
      await rig.startClone();
      final FakeRemoteSync remotes = await rig.holdPush();

      await rig.doubleClick('top');
      await rig.sheetIn();
      expect(rig.leave.window, projectsWindowKey);
      expect(rig.id('leave-sheet'), findsOneWidget);
      expect(find.text('Open while 2 actions run?'), findsOneWidget);
      expect(find.text('Pushing to origin. A stopped push may already have reached it.'), findsOneWidget);
      expect(find.text('https://example.com/repo.git into ~/repo', findRichText: true), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Open', 'Wait and Open']);

      await rig.choose('Wait and Open');
      expect(find.text('Waiting for 2 actions…'), findsOneWidget);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.registry.entry('${rig.home}/repo') != null);
      expect(rig.session.current?.path, open);
      expect(rig.opened, isEmpty, reason: 'the push still runs');
      remotes.pushGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
      expect(rig.opened, hasLength(1));
    });

    testWidgets('cancelling the open sheet after the clone was listed, while a push still runs, shows no clone form', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
      await rig.pump(openUnderHome: 'code/work/api-server', mainHost: true);
      await rig.startClone();
      final FakeRemoteSync remotes = await rig.holdPush();

      await rig.doubleClick('top');
      await rig.sheetIn();
      expect(find.text('Open while 2 actions run?'), findsOneWidget);
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      await rig.choose('Cancel');
      expect(rig.sheets(), isEmpty);
      expect(rig.registry.entry('${rig.home}/repo'), isNotNull, reason: 'the clone is listed');
      expect(rig.session.current?.path, '${rig.home}/code/work/api-server');
      expect(rig.opened, isEmpty);
      expect(rig.id('projects-clone-url'), findsNothing, reason: 'the clone is through: its form closes');
      remotes.pushGate!.complete();
      await tester.pump();
    });

    testWidgets('a creation running after its offer asks without Stop: "Open while the project is created?"', (
      tester,
    ) async {
      final rig = _Rig(tester);
      await rig.pump();
      await rig.startCreationWithoutOffer();

      await rig.doubleClick('top');
      await rig.sheetIn();
      expect(find.text('Open while the project is created?'), findsOneWidget);
      expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('~/plain')), findsOneWidget);
      expect(rig.leaveButtons(), <String>['Cancel', 'Wait and Open']);
      await rig.choose('Wait and Open');
      expect(find.text('Waiting for ~/plain to be created…'), findsOneWidget);
      rig.repos.creationGate!.complete();
      await rig.settle(() => rig.session.current?.path == rig.top);
    });

    testWidgets('while a creation runs a plain folder shows its offer first, and a jj repository asks', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      final other = '${rig.home}/other';
      rig.repos.detections[other] = const RepoDetectResult(kind: RepoKind.neither);
      await rig.startCreationWithoutOffer();
      // jj has created the repository; its project is still being read.
      rig.repos
        ..readGate = Completer<void>()
        ..creationGate!.complete();
      await rig.settle(() => rig.repos.log.contains('read ${rig.home}/plain'));

      await rig.add(other);
      expect(rig.sheets(), <String>['projects-offer']);
      await rig.pressOffer('Create');
      await rig.sheetIn();
      expect(find.text('Open while the project is created?'), findsOneWidget);
      await rig.choose('Cancel');
      await rig.pressOffer('Cancel');
      await rig.sheetOut();
      expect(rig.sheets(), isEmpty);
      expect(rig.repos.log, isNot(contains('init $other')));

      await rig.add(rig.top);
      expect(rig.sheets(), <String>['leave-sheet']);
      expect(find.text('Open while the project is created?'), findsOneWidget);
      await rig.choose('Cancel');
      rig.repos.readGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, '${rig.home}/plain');
    });

    testWidgets('with nothing running opening goes at once; a push of the open project asks to switch as before', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
      await rig.pump(openUnderHome: 'code/work/api-server', mainHost: true);
      final FakeRemoteSync remotes = await rig.holdPush();

      await rig.doubleClick('top');
      await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
      expect(rig.leave.window, mainWindowKey);
      await rig.choose('Wait and Switch');
      remotes.pushGate!.complete();
      await rig.settle(() => rig.opened.isNotEmpty);
      expect(rig.session.current?.path, rig.top);
    });

    testWidgets('a clone that ends during a push with no open sheet asks to switch; Cancel lists the clone', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
      await rig.pump(openUnderHome: 'code/work/api-server', mainHost: true);
      final open = '${rig.home}/code/work/api-server';
      await rig.startClone();
      final FakeRemoteSync remotes = await rig.holdPush();

      rig.repos.cloneGate!.complete();
      await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
      expect(rig.leave.window, mainWindowKey);
      await rig.choose('Cancel');
      await rig.settle(() => rig.progress().evaluate().isEmpty);
      expect(rig.registry.entry('${rig.home}/repo'), isNotNull);
      expect(rig.session.current?.path, open);
      expect(rig.opened, isEmpty);
      expect(rig.id('projects-clone-url'), findsNothing, reason: 'the clone is through: its form closes');
      remotes.pushGate!.complete();
      await rig.settle(() => find.byType(ZsSpinner).evaluate().isEmpty);
    });
  });

  group('with a project open', () {
    /// The rig with `api-server` open, its path, and the leavings its windows' guards were asked about since. Without
    /// [mainHost] the project window's leave sheet does not show in this view.
    Future<(_Rig, String, List<LeaveKind>)> opened(WidgetTester tester, {bool mainHost = true}) async {
      final rig = _Rig(tester);
      final asked = <LeaveKind>[];
      rig.windows.addLeaveGuard((kind) async {
        asked.add(kind);
        return true;
      });
      rig.mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject);
      await rig.pump(openUnderHome: 'code/work/api-server', mainHost: mainHost);
      return (rig, '${rig.home}/code/work/api-server', asked);
    }

    for (final _Work work in _Work.values) {
      testWidgets('a ${work.name} starts at once while a push runs and asks about the push when it is through: Cancel '
          'lists the new project', (tester) async {
        final (_Rig rig, String open, _) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();

        await rig.start(work);
        await rig.sheetIn();
        expect(rig.id('leave-sheet'), findsNothing, reason: 'it runs without a question');

        rig.through(work);
        await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
        expect(rig.leave.window, mainWindowKey);
        await rig.choose('Cancel');
        await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed);
        await rig.sheetOut();
        expect(rig.sheets(), isEmpty, reason: 'its offer closes');
        expect(rig.row(work.folder), findsOneWidget, reason: 'the list shows it');
        expect(rig.session.current?.path, open);
        expect(<Object>[...rig.opened, ...rig.windows.closed], isEmpty, reason: 'the Projects window stays');
        remotes.pushGate!.complete();
        await rig.settle(() => find.byType(ZsSpinner).evaluate().isEmpty);
      });

      for (final warns in <bool>[true, false]) {
        testWidgets(
          'a ${work.name} that is only listed ${warns ? "reports jj's warnings about it and" : 'without a warning'} '
          'leaves a failure about another project',
          (tester) async {
            final (_Rig rig, _, _) = await opened(tester);
            if (warns) {
              rig.repos.creationWarnings[rig.made(work)] = const <ZanshinWarning>[
                ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.'),
                ZanshinWarning(code: 'jj.identity', message: 'Name and email not configured.'),
              ];
            }
            final FakeRemoteSync remotes = await rig.holdPush();
            await rig.start(work);
            rig.through(work);
            await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
            rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
            await rig.choose('Cancel');
            await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed);
            await rig.sheetOut();
            expect(rig.row(work.folder), findsOneWidget, reason: 'the list shows it');
            final String title = switch (work) {
              _Work.clone => 'Cloned repo',
              _Work.creation => 'Created a repository in plain',
              _Work.conversion => 'Converted plain',
            };
            expect(rig.listed(), warns ? <String>[title] : isEmpty);
            expect(
              <String>[
                for (final report in rig.session.listedReports.value)
                  for (final warning in report.warnings) warning.message,
              ],
              warns ? <String>['Failed to import refs.', 'Name and email not configured.'] : isEmpty,
            );
            expect(rig.failureText().first, 'Could not open top');
            remotes.pushGate!.complete();
            await rig.settle(() => find.byType(ZsSpinner).evaluate().isEmpty);
          },
        );
      }

      testWidgets('a ${work.name} that is through after Wait and Switch opens', (tester) async {
        final (_Rig rig, _, List<LeaveKind> asked) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.start(work);
        expect(asked, isEmpty);

        rig.through(work);
        await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
        await rig.choose('Wait and Switch');
        remotes.pushGate!.complete();
        await rig.settle(() => rig.session.current?.path == rig.made(work));
        await rig.sheetOut();
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(rig.opened, hasLength(1));
        expect(asked, <LeaveKind>[LeaveKind.switchProject]);
      });

      testWidgets('a ${work.name} that fails shows its failure and asks nothing', (tester) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        rig.repos.creationFailures[rig.made(work)] = const ZanshinFfiException('jj.io_error', 'Permission denied');
        final FakeRemoteSync remotes = await rig.holdPush();

        await rig.start(work);
        rig.through(work);
        await rig.sheetOut();
        await rig.settle(() => find.text('Permission denied').evaluate().isNotEmpty);
        await rig.sheetIn();
        expect(rig.sheets(), isEmpty);
        expect(asked, isEmpty);
        expect(rig.session.current?.path, open);
        expect(rig.registry.entry(rig.made(work)), isNull);
        remotes.pushGate!.complete();
        await rig.settle(() => find.byType(ZsSpinner).evaluate().isEmpty);
      });

      testWidgets('a ${work.name} that is through while a quit waits for it is only listed; the quit asked once and '
          'goes on', (tester) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        await rig.start(work);

        final ValueGetter<AppExitResponse?> answer = rig.quit();
        await rig.choose('Wait and Quit');
        expect(asked, <LeaveKind>[LeaveKind.quit]);
        rig.through(work);
        await rig.settle(() => rig.repos.opened.any((repo) => repo.path == rig.made(work)));
        // The listing's handle closes at its end; a switch would ask or open instead.
        await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed || asked.length > 1);
        expect(asked, <LeaveKind>[LeaveKind.quit]);
        await rig.sheetOut();
        await rig.settle(() => answer() != null);
        expect(answer(), AppExitResponse.exit);
        expect(rig.session.current?.path, open);
        expect(rig.registry.entry(rig.made(work)), isNotNull);
        expect(rig.opened, isEmpty);
      });

      testWidgets('a quit that joins the question of a ${work.name} that is through: after Discard the new project is '
          'only listed and the quit goes on', (tester) async {
        final (_Rig rig, String open, _) = await opened(tester);
        // As the question about unsaved descriptions: a second leaving joins the one that shows.
        final question = Completer<bool>();
        var joined = 0;
        rig.windows.addCloseGuard(
          () async {
            joined++;
            return question.future;
          },
          window: mainWindowKey,
          beforeLeaveGuards: true,
        );
        await rig.start(work);
        rig.through(work);
        await rig.settle(() => joined == 1);
        final ValueGetter<AppExitResponse?> answer = rig.quit();
        await rig.settle(() => joined == 2);

        question.complete(true);
        await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed || rig.session.current?.path != open);
        expect(rig.session.current?.path, open);
        expect(rig.registry.entry(rig.made(work)), isNotNull);
        expect(rig.opened, isEmpty);
        await rig.sheetOut();
        await rig.settle(() => answer() != null);
        expect(answer(), AppExitResponse.exit);
      });

      testWidgets('a ${work.name} that is through while closing the project waits for a push is only listed; the close '
          'asked once and goes on', (tester) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.start(work);

        bool? answer;
        unawaited(rig.windows.mayClose().then((closes) => answer = closes));
        await rig.choose('Wait and Close');
        expect(asked, <LeaveKind>[LeaveKind.close]);
        rig.through(work);
        await rig.settle(() => rig.repos.opened.any((repo) => repo.path == rig.made(work)));
        await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed);
        expect(asked, <LeaveKind>[LeaveKind.close]);
        expect(rig.session.current?.path, open);
        expect(rig.registry.entry(rig.made(work)), isNotNull);

        remotes.pushGate!.complete();
        await rig.settle(() => answer != null);
        expect(answer, isTrue);
        await rig.sheetOut();
      });

      testWidgets('a ${work.name} leaves a running check of the remotes alone until it is through', (tester) async {
        final (_Rig rig, _, _) = await opened(tester);
        late final FakeRemoteSync remotes;
        // Adding a folder stops the checks itself, as any open does, so this one starts once the offer shows.
        await rig.start(work, first: () async => remotes = await rig.holdCheck());
        final Matcher stopped = contains('cancel changes origin');
        await rig.sheetIn();
        expect(remotes.log, isNot(stopped));

        rig.through(work);
        await rig.settle(() => rig.session.current?.path == rig.made(work));
        expect(remotes.log, stopped);
        await rig.sheetOut();
        await rig.settle(() => rig.opened.isNotEmpty);
      });
    }

    /// Asks to close the Projects window and waits for the running [work]; then has it through while the push runs, which
    /// asks about the switch.
    Future<void> switchOverClose(_Rig rig, _Work work) async {
      rig.redButton();
      await rig.choose('Wait and Close');
      rig.through(work);
      await rig.settle(() => rig.repos.opened.any((repo) => repo.path == rig.made(work)));
      await rig.settle(
        () => find.text('Switch while the push runs?').evaluate().isNotEmpty || rig.repos.repoAt(rig.made(work)).closed,
      );
      await rig.sheetIn();
    }

    for (final _Work work in _Work.values) {
      testWidgets(
        "a ${work.name} that is through while the window's close waits for it asks about the push in the close "
        "sheet's place; Cancel lists the new project and the window closes",
        (tester) async {
          final (_Rig rig, String open, _) = await opened(tester);
          final FakeRemoteSync remotes = await rig.holdPush();
          await rig.start(work);
          await switchOverClose(rig, work);

          expect(find.text('Switch while the push runs?'), findsOneWidget);
          expect(find.text('Pushing to origin. A stopped push may already have reached it.'), findsOneWidget);
          expect(rig.leaveButtons(), <String>['Cancel', 'Stop and Switch', 'Wait and Switch']);
          expect((rig.leave.window, rig.id('leave-sheet').evaluate().length), (projectsWindowKey, 1));
          expect(rig.windows.closed, isEmpty);

          await rig.choose('Cancel');
          await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed);
          // A creation ends once its offer sheet is gone.
          await rig.sheetOut();
          await rig.settle(() => rig.windows.closed.isNotEmpty);
          expect(rig.windows.closed, <String>[projectsWindowKey]);
          expect(rig.session.current?.path, open);
          expect(rig.registry.entry(rig.made(work)), isNotNull);
          expect(rig.opened, isEmpty);
          remotes.pushGate!.complete();
          await rig.sheetOut();
        },
      );
    }

    for (final answer in const <String>['Wait and Switch', 'Stop and Switch']) {
      testWidgets(
        "$answer over the window's waiting close opens the clone, and the window closes without another press",
        (
          tester,
        ) async {
          final (_Rig rig, String open, _) = await opened(tester);
          final FakeRemoteSync remotes = await rig.holdPush();
          await rig.startClone();
          await switchOverClose(rig, _Work.clone);

          await rig.choose(answer);
          if (answer == 'Wait and Switch') {
            expect(find.text('Waiting for the push to origin…'), findsOneWidget);
            expect(rig.session.current?.path, open);
            remotes.pushGate!.complete();
          }
          await rig.settle(() => rig.windows.closed.isNotEmpty);
          expect(rig.windows.closed, <String>[projectsWindowKey]);
          expect(rig.session.current?.path, rig.made(_Work.clone));
          expect(rig.opened, hasLength(1));
          await rig.sheetOut();
          expect(rig.sheets(), isEmpty);
        },
      );
    }

    testWidgets("a push that fails while the switch waits over the window's close shows its failure there; Keep Open "
        'lists the clone and the window closes', (tester) async {
      final (_Rig rig, String open, _) = await opened(tester);
      final FakeRemoteSync remotes = await rig.holdPush();
      remotes.pushAnswer = (_) => throw const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();
      await switchOverClose(rig, _Work.clone);

      await rig.choose('Wait and Switch');
      remotes.pushGate!.complete();
      await rig.settle(() => find.text('The push failed. Switch anyway?').evaluate().isNotEmpty);
      expect(rig.leave.window, projectsWindowKey);
      await rig.choose('Keep Open');
      await rig.settle(() => rig.windows.closed.isNotEmpty);
      expect(rig.session.current?.path, open);
      expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
      await rig.sheetOut();
    });

    for (final (String answer, bool switches) in const <(String, bool)>[('Cancel', false), ('Stop and Switch', true)]) {
      testWidgets("a listed project opened while the window's close waits for a clone asks about the push in the close "
          "sheet's place; after $answer the close waits again until the clone is through", (tester) async {
        final (_Rig rig, String open, _) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.startClone();
        rig.redButton();
        await rig.choose('Wait and Close');

        // From the project window's menu.
        ProjectOpenOutcome? outcome;
        unawaited(rig.session.open(rig.top).then((ended) => outcome = ended));
        await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty || outcome != null);
        expect(find.text('Switch while the push runs?'), findsOneWidget);
        expect((rig.leave.window, rig.id('leave-sheet').evaluate().length), (projectsWindowKey, 1));
        await rig.choose(answer);
        await rig.settle(() => outcome != null);
        expect(rig.session.current?.path, switches ? rig.top : open);
        expect(find.text('Waiting for the clone into ~/repo…'), findsOneWidget);
        expect(rig.windows.closed, isEmpty);

        if (!remotes.pushGate!.isCompleted) {
          remotes.pushGate!.complete();
          await tester.pump();
        }
        rig.through(_Work.clone);
        await rig.settle(() => rig.windows.closed.isNotEmpty);
        expect(rig.windows.closed, <String>[projectsWindowKey]);
        await rig.sheetOut();
      });
    }

    testWidgets('a clone that fails while a switch asks over the waiting close shows its failure there after the '
        'answer', (tester) async {
      final (_Rig rig, _, _) = await opened(tester);
      final FakeRemoteSync remotes = await rig.holdPush();
      rig.repos.creationFailures[rig.made(_Work.clone)] = const ZanshinFfiException('jj.network_error', 'no route');
      await rig.startClone();
      rig.redButton();
      await rig.choose('Wait and Close');
      ProjectOpenOutcome? outcome;
      unawaited(rig.session.open(rig.top).then((ended) => outcome = ended));
      await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty || outcome != null);
      expect(find.text('Switch while the push runs?'), findsOneWidget);

      rig.through(_Work.clone);
      await rig.settle(() => !rig.leave.working);
      expect(find.text('Switch while the push runs?'), findsOneWidget, reason: 'it stays until its answer');
      await rig.choose('Cancel');
      expect(find.text('The clone failed. Close anyway?'), findsOneWidget);
      expect(find.descendant(of: rig.id('leave-sheet'), matching: find.text('no route')), findsOneWidget);
      expect(rig.windows.closed, isEmpty);
      await rig.choose('Close Anyway');
      expect(rig.windows.closed, <String>[projectsWindowKey]);
      remotes.pushGate!.complete();
      await rig.sheetOut();
    });

    testWidgets('a clone is only listed when a folder gets its offer while the clone waits to switch; the offer and '
        'the window stay', (tester) async {
      final (_Rig rig, String open, _) = await opened(tester, mainHost: false);
      final FakeRemoteSync remotes = await rig.holdPush();
      await rig.startClone();
      rig.through(_Work.clone);
      await rig.settle(() => rig.leave.shown);
      expect((rig.leave.kind, rig.leave.window), (LeaveKind.switchProject, mainWindowKey));
      rig.leave.wait();

      final other = '${rig.home}/other';
      rig.repos.detections[other] = const RepoDetectResult(kind: RepoKind.neither);
      await rig.add(other);
      expect(rig.sheets(), <String>['projects-offer']);
      remotes.pushGate!.complete();
      await rig.settle(() => !rig.leave.working);
      await rig.sheetOut();

      expect(rig.session.current?.path, open);
      expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
      expect(rig.sheets(), <String>['projects-offer']);
      expect(<Object>[...rig.opened, ...rig.windows.closed], isEmpty);
    });

    for (final work in const <_Work>[_Work.creation, _Work.conversion]) {
      testWidgets('the failure of a ${work.name} that the leave sheet showed has no dialog while its Retry runs; a '
          'second failure shows its own', (tester) async {
        final (_Rig rig, _, _) = await opened(tester);
        await rig.startCreationWithoutOffer(work: work);
        expect(rig.failure, findsNothing);

        rig.repos.creationFailures[rig.made(work)] = const ZanshinFfiException('jj.io_error', 'No space left');
        rig.through(work);
        await rig.settle(() => !rig.leave.working);
        final title = work == _Work.creation ? 'Creating a repository failed' : 'Conversion failed';
        expect(rig.failureText(), <String>[title, 'No space left']);
      });

      testWidgets('the Retry of a failed ${work.name} leaves a failure about another project', (tester) async {
        final (_Rig rig, _, _) = await opened(tester);
        await rig.startCreationWithoutOffer(
          work: work,
          beforeRetry: () async => rig.session.reportFailedOpen(
            rig.top,
            const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'),
          ),
        );
        expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
        rig.through(work);
        await rig.settle(() => !rig.leave.working);
        expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
      });

      testWidgets("a retried ${work.name} that is through behind another folder's offer is only listed; the offer and "
          'the window stay, and the offer can be confirmed', (tester) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        // A reading of the open project holds the retried creation's turn, so the folder is checked before it.
        await rig.startCreationWithoutOffer(work: work, behindReading: true);
        final FakeRemoteSync remotes = await rig.holdCheck();
        final other = '${rig.home}/other';
        rig.repos.detections[other] = const RepoDetectResult(kind: RepoKind.neither);
        await rig.add(other);
        expect(rig.sheets(), <String>['projects-offer']);

        rig.repos.readGate!.complete();
        rig.through(work);
        await rig.settle(() => !rig.leave.working);
        expect(rig.registry.entry(rig.made(work)), isNotNull);
        expect(rig.sheets(), <String>['projects-offer']);
        expect(rig.session.current?.path, open);
        expect(<Object>[...rig.opened, ...asked, ...rig.windows.closed], isEmpty);
        expect(remotes.log, isNot(contains('cancel changes origin')), reason: 'nothing was left');

        await rig.pressOffer('Create');
        await rig.settle(() => rig.session.current?.path == other);
        await rig.sheetOut();
        expect(rig.opened, hasLength(1));
        expect(asked, <LeaveKind>[LeaveKind.switchProject]);
      });

      testWidgets('a retried ${work.name} that is through while another folder is being checked is only listed; then '
          "the folder's offer shows", (tester) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        await rig.startCreationWithoutOffer(work: work);
        final other = '${rig.home}/other';
        rig.repos.detections[other] = const RepoDetectResult(kind: RepoKind.neither);
        final Completer<void> check = rig.repos.detectGate = Completer<void>();
        await rig.add(other);
        expect(rig.sheets(), isEmpty);

        rig.through(work);
        await rig.settle(() => !rig.leave.working);
        expect(rig.registry.entry(rig.made(work)), isNotNull);
        check.complete();
        await rig.sheetIn();
        expect(rig.sheets(), <String>['projects-offer']);
        expect(rig.session.current?.path, open);
        expect(<Object>[...rig.opened, ...asked], isEmpty);
      });

      for (final waits in <bool>[false, true]) {
        testWidgets('a retried ${work.name} that is through while the open sheet ${waits ? 'waits' : 'asks'} is only '
            'listed; the chosen project opens', (tester) async {
          final (_Rig rig, _, List<LeaveKind> asked) = await opened(tester);
          await rig.startCreationWithoutOffer(work: work);
          await rig.doubleClick('top');
          await rig.sheetIn();
          expect(find.text('Open while the project is created?'), findsOneWidget);
          if (waits) {
            await rig.choose('Wait and Open');
          }

          rig.through(work);
          await rig.settle(() => rig.opened.isNotEmpty);
          expect(rig.session.current?.path, rig.top);
          expect(rig.registry.entry(rig.made(work)), isNotNull);
          expect(rig.opened, hasLength(1));
          expect(asked, <LeaveKind>[LeaveKind.switchProject], reason: 'asked for top alone');
          await rig.sheetOut();
        });
      }
    }

    group('what ends while the window is not key', () {
      /// Has [work] through, which ends as a listing, or (what must not happen) with its project open.
      Future<void> ends(_Rig rig, _Work work) async {
        final String? open = rig.session.current?.path;
        final String made = rig.made(work);
        rig.through(work);
        await rig.settle(() => rig.repos.opened.any((repo) => repo.path == made));
        await rig.settle(() => rig.repos.repoAt(made).closed || rig.session.current?.path != open);
        await rig.sheetOut();
      }

      /// The rig of [opened] after [work] ended while another window was key.
      Future<(_Rig, String, List<LeaveKind>)> endedAway(WidgetTester tester, _Work work) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        await rig.start(work);
        await rig.focusOther();
        await ends(rig, work);
        expect(rig.session.current?.path, open);
        return (rig, open, asked);
      }

      void offerPlainFolder(_Rig rig, String name) =>
          rig.repos.detections['${rig.home}/$name'] = const RepoDetectResult(kind: RepoKind.neither);

      for (final _Work work in _Work.values) {
        for (final background in <bool>[false, true]) {
          testWidgets(
            'a ${work.name} that is through ${background ? 'behind another app' : 'behind another window'} only joins '
            'the list; its project opens when the user comes back',
            (tester) async {
              final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
              await rig.start(work);
              await (background ? rig.unfocusWindow() : rig.focusOther());

              await ends(rig, work);
              expect(rig.session.current?.path, open);
              expect(rig.registry.entry(rig.made(work)), isNotNull);
              expect(rig.row(work.folder), findsOneWidget, reason: 'the list shows it at once');
              expect(<Object>[...asked, ...rig.opened, ...rig.windows.activated, ...rig.windows.closed], isEmpty);

              await rig.focusWindow();
              await rig.settle(() => rig.opened.isNotEmpty);
              expect(rig.session.current?.path, rig.made(work));
              await rig.focusOther();
              await rig.focusWindow();
              await rig.idle();
              expect(asked, <LeaveKind>[LeaveKind.switchProject], reason: 'asked once');
              expect(rig.opened, hasLength(1));
            },
          );
        }

        testWidgets(
          'a ${work.name} that is through while the window is key opens, also when its question brings another '
          'window to the front',
          (tester) async {
            final (_Rig rig, String open, _) = await opened(tester);
            final question = Completer<bool>();
            var asks = 0;
            rig.windows.addCloseGuard(() {
              asks++;
              return question.future;
            });
            await rig.start(work);
            rig.through(work);
            await rig.settle(() => asks == 1);
            await rig.focusOther();

            question.complete(true);
            await rig.settle(() => rig.repos.repoAt(rig.made(work)).closed || rig.session.current?.path != open);
            expect(rig.session.current?.path, rig.made(work));
            await rig.sheetOut();
            await rig.settle(() => rig.opened.isNotEmpty);
          },
        );
      }

      for (final work in const <_Work>[_Work.creation, _Work.conversion]) {
        testWidgets("a ${work.name} from the leave sheet's Retry that is through behind another window only joins the "
            'list; its project opens when the user comes back', (tester) async {
          final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
          await rig.startCreationWithoutOffer(work: work);
          await rig.focusOther();
          await ends(rig, work);
          expect(rig.session.current?.path, open);
          expect(rig.row(work.folder), findsOneWidget);
          expect(<Object>[...asked, ...rig.opened, ...rig.windows.closed], isEmpty);

          await rig.focusWindow();
          await rig.settle(() => rig.opened.isNotEmpty);
          expect(rig.session.current?.path, rig.made(work));
          expect(asked, <LeaveKind>[LeaveKind.switchProject]);
        });

        for (final away in <bool>[false, true]) {
          testWidgets(
            "a ${work.name} that is through ${away ? 'behind another app' : "while its offer's window is key"} "
            "${away ? "after its offer's window was key only joins the list" : 'opens'}",
            (tester) async {
              final bool windowingWasEnabled = isWindowingEnabled;
              isWindowingEnabled = true;
              addTearDown(() => isWindowingEnabled = windowingWasEnabled);
              final (_Rig rig, String open, _) = await opened(tester);
              await rig.windows.create(
                key: 'confirm-1',
                title: 'Create?',
                builder: (_) => const SizedBox.shrink(),
                dialog: confirmWindowSpec,
                over: projectsWindowKey,
              );
              final int confirmation = rig.windows.viewIdOf('confirm-1')!;
              expect(confirmation, isNot(tester.view.viewId));
              await rig.start(work, first: () => rig.focusView(confirmation));
              if (away) {
                await rig.focusView(confirmation, state: ViewFocusState.unfocused);
              }
              await ends(rig, work);
              expect(rig.session.current?.path, away ? open : rig.made(work));
            },
          );
        }
      }

      for (final work in const <_Work>[_Work.creation, _Work.conversion]) {
        testWidgets('a ${work.name}, then a clone through behind another window: only the clone opens when the user '
            'comes back', (tester) async {
          final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
          await rig.startCreationWithoutOffer(work: work);
          await rig.startClone();
          await rig.focusOther();
          await ends(rig, work);
          await ends(rig, _Work.clone);
          expect(rig.session.current?.path, open);

          await rig.focusWindow();
          await rig.settle(() => rig.opened.isNotEmpty);
          await rig.idle();
          expect(rig.session.current?.path, rig.made(_Work.clone));
          expect(rig.repos.log, isNot(contains('open ${rig.made(work)}')));
          expect(rig.row(work.folder), findsOneWidget);
          expect(asked, <LeaveKind>[LeaveKind.switchProject]);
        });
      }

      testWidgets('a refused question is not asked again: the clone stays listed', (tester) async {
        final (_Rig rig, String open, _) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.clone);
        expect(rig.sheets(), isEmpty, reason: 'the push is not asked about while another window is key');
        expect(rig.session.current?.path, open);

        await rig.focusWindow();
        await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
        await rig.choose('Cancel');
        await rig.focusOther();
        await rig.focusWindow();
        await rig.idle();
        await rig.sheetIn();
        expect(rig.sheets(), isEmpty);
        expect(rig.session.current?.path, open);
        expect(rig.row('repo'), findsOneWidget);
        remotes.pushGate!.complete();
        await rig.settle(() => find.byType(ZsSpinner).evaluate().isEmpty);
      });

      testWidgets('a running push is asked about when the user comes back; after Wait and Switch the clone opens', (
        tester,
      ) async {
        final (_Rig rig, String open, _) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.clone);
        expect(rig.sheets(), isEmpty);
        expect(rig.session.current?.path, open);
        expect(rig.row('repo'), findsOneWidget);

        await rig.focusWindow();
        await rig.settle(() => find.text('Switch while the push runs?').evaluate().isNotEmpty);
        await rig.choose('Wait and Switch');
        remotes.pushGate!.complete();
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(rig.session.current?.path, rig.made(_Work.clone));
        await rig.sheetOut();
      });

      testWidgets('an open that fails when the user comes back shows its dialog', (tester) async {
        final (_Rig rig, String open, _) = await endedAway(tester, _Work.clone);
        rig.repos.openFailures[rig.made(_Work.clone)] = const ZanshinFfiException('jj.io_error', 'Permission denied');
        await rig.focusWindow();
        await rig.settle(() => rig.failure.evaluate().isNotEmpty);
        expect(rig.failureText(), <String>['Could not open repo', 'Permission denied']);
        await rig.pressFailure('OK');
        await rig.idle();
        expect(rig.failure, findsNothing);
        expect(rig.session.current?.path, open);
      });

      for (final underWay in <bool>[false, true]) {
        testWidgets(
          'another project ${underWay ? 'on its way' : 'opened'} when the user comes back stays: the clone is '
          'only listed',
          (tester) async {
            final (_Rig rig, _, List<LeaveKind> asked) = await endedAway(tester, _Work.clone);
            final Completer<void> gate = rig.repos.openGate = Completer<void>();
            unawaited(openRecentProject(rig.session, rig.actions, rig.top));
            await rig.settle(() => rig.repos.log.contains('open ${rig.top}'));
            if (underWay) {
              await rig.focusWindow();
            }
            gate.complete();
            await rig.settle(() => rig.session.current?.path == rig.top);
            await rig.focusWindow();
            await rig.idle(unopened: rig.made(_Work.clone));
            expect(rig.session.current?.path, rig.top);
            expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
            expect(asked, <LeaveKind>[LeaveKind.switchProject], reason: 'asked for top alone');
          },
        );
      }

      testWidgets('a repaired project that a save opened stays when the user comes back; the clone is only listed', (
        tester,
      ) async {
        const file = '/c/repos/top/config.toml';
        final rig = _Rig(tester);
        await rig.pump();
        rig.session.startRepair((path: rig.top, file: file, group: null, index: null, opens: true));
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.clone);
        expect(rig.session.current, isNull);

        unawaited(rig.session.configFileSaved(file));
        await rig.settle(() => rig.opened.isNotEmpty);
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, rig.top);
        expect(rig.row('repo'), findsOneWidget);
      });

      testWidgets('a clone removed from the list before the user comes back does not open', (tester) async {
        final (_Rig rig, String open, _) = await endedAway(tester, _Work.clone);
        unawaited(rig.registry.remove(rig.made(_Work.clone)));
        await rig.settle(() => rig.registry.entry(rig.made(_Work.clone)) == null);
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);
        expect(rig.registry.entry(rig.made(_Work.clone)), isNull);
      });

      testWidgets('a failure that waits when the user comes back shows; the clone is only listed, also after OK', (
        tester,
      ) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await endedAway(tester, _Work.clone);
        rig.session.reportFailedOpen(rig.top, const ProjectOpenFailed('jj.jj_lib_error', 'the store is broken'));
        await rig.sheetIn();
        expect(rig.failure, findsNothing);

        await rig.focusWindow();
        await rig.sheetIn();
        expect(rig.failureText(), <String>['Could not open top', 'the store is broken']);
        await rig.pressFailure('OK');
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.failure, findsNothing);
        expect(rig.session.current?.path, open);
        expect(rig.row('repo'), findsOneWidget);
        expect(asked, isEmpty);
      });

      testWidgets('behind an offer the clone waits; it opens once the offer is cancelled', (tester) async {
        final (_Rig rig, String open, _) = await endedAway(tester, _Work.clone);
        offerPlainFolder(rig, 'other');
        unawaited(openRecentProject(rig.session, rig.actions, '${rig.home}/other'));
        await rig.settle(() => find.byType(ZsConfirmDialog).evaluate().isNotEmpty);
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);

        await rig.sheetIn();
        await rig.pressOffer('Cancel');
        await rig.sheetOut();
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(rig.session.current?.path, rig.made(_Work.clone));
      });

      testWidgets('behind the question about a list edit the clone waits; it opens once that is cancelled', (
        tester,
      ) async {
        final (_Rig rig, String open, _) = await opened(tester);
        await rig.startClone();
        await rig.askRemove(5);
        await rig.focusOther();
        await ends(rig, _Work.clone);
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);

        await rig.answer('Cancel');
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(rig.session.current?.path, rig.made(_Work.clone));
      });

      testWidgets('while an added folder is checked the creation waits; it opens once the offer about that folder is '
          'cancelled', (tester) async {
        final (_Rig rig, String open, _) = await opened(tester);
        await rig.startCreationWithoutOffer();
        // A running clone has the folder checked before it opens.
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.creation);
        offerPlainFolder(rig, 'other');
        final Completer<void> check = rig.repos.detectGate = Completer<void>();
        // A drop from the Finder leaves the window behind it.
        await rig.add('${rig.home}/other', drop: true);
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.creation));
        // The fake's gate holds every detect, so it is the first trace of the open here.
        expect(rig.repos.log.last, 'detect ${rig.home}/other');

        check.complete();
        await rig.settle(() => find.byType(ZsConfirmDialog).evaluate().isNotEmpty);
        await rig.sheetIn();
        await rig.pressOffer('Cancel');
        await rig.sheetOut();
        await rig.settle(() => rig.session.current?.path != open);
        expect(rig.session.current?.path, rig.made(_Work.creation));
      });

      testWidgets('under the leave sheet on the window the creation waits; it opens once the sheet is gone', (
        tester,
      ) async {
        final (_Rig rig, String open, _) = await opened(tester);
        await rig.startCreationWithoutOffer();
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.creation);
        rig.redButton();
        await rig.sheetIn();
        expect(rig.sheets(), <String>['leave-sheet']);
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.creation));
        expect(rig.session.current?.path, open);

        await rig.choose('Cancel');
        await rig.settle(() => rig.session.current?.path != open);
        expect(rig.session.current?.path, rig.made(_Work.creation));
      });

      testWidgets('while the close of the open project waits the clone waits; it opens once that project is closed', (
        tester,
      ) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.clone);
        expect(rig.session.current?.path, open);
        // The project window's red button.
        unawaited(
          rig.windows.mayClose().then((closes) async {
            if (closes) {
              await rig.session.closeProject();
            }
          }),
        );
        await rig.sheetIn();
        await rig.choose('Wait and Close');
        await rig.focusWindow();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);

        remotes.pushGate!.complete();
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(rig.session.current?.path, rig.made(_Work.clone));
        expect(asked, <LeaveKind>[LeaveKind.close], reason: 'the close asked already');
        await rig.sheetOut();
      });

      testWidgets('a window that is key only for a moment opens nothing; the clone waits for the next return', (
        tester,
      ) async {
        final (_Rig rig, String open, _) = await endedAway(tester, _Work.clone);
        // A reading of the open project holds the turn of the clone's open until the user is away again.
        final Completer<void> reading = rig.repos.readGate = Completer<void>();
        rig.session.refresh();
        await rig.focusWindow();
        await rig.focusOther();
        reading.complete();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);

        await rig.focusWindow();
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(rig.session.current?.path, rig.made(_Work.clone));
      });

      testWidgets('closing the window while the open of the clone waits its turn opens nothing', (tester) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await endedAway(tester, _Work.clone);
        final Completer<void> reading = rig.repos.readGate = Completer<void>();
        rig.session.refresh();
        await rig.focusWindow();
        await tester.pumpWidget(shellHost(LeaveSheetHost(model: rig.leave, child: const SizedBox.expand())));
        reading.complete();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);
        expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
        expect(asked, isEmpty);
      });

      testWidgets('a clone stays listed when the folder picker opens while the question about the switch waits', (
        tester,
      ) async {
        final (_Rig rig, String open, _) = await opened(tester, mainHost: false);
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.startClone();
        await rig.focusOther();
        await ends(rig, _Work.clone);
        await rig.focusWindow();
        await rig.settle(() => rig.leave.shown);
        expect((rig.leave.kind, rig.leave.window), (LeaveKind.switchProject, mainWindowKey));
        rig.leave.wait();

        final Completer<void> picker = rig.env.pickerGate = Completer<void>();
        await tester.tap(rig.id('projects-add-directory'));
        await tester.pump();
        remotes.pushGate!.complete();
        await rig.idle(unopened: rig.made(_Work.clone));
        picker.complete();
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current?.path, open);
        expect(rig.row('repo'), findsOneWidget);
        expect(<Object>[...rig.opened, ...rig.windows.closed], isEmpty);
      });

      testWidgets('a close of the open project that shares the question about the switch closes it; the clone stays '
          'listed', (tester) async {
        final (_Rig rig, _, _) = await endedAway(tester, _Work.clone);
        final question = Completer<bool>();
        var asks = 0;
        rig.windows.addCloseGuard(() {
          asks++;
          return question.future;
        });
        await rig.focusWindow();
        await rig.settle(() => asks == 1);
        unawaited(
          rig.windows.mayClose().then((closes) async {
            if (closes) {
              await rig.session.closeProject();
            }
          }),
        );
        await rig.settle(() => asks == 2);

        question.complete(true);
        await rig.idle(unopened: rig.made(_Work.clone));
        expect(rig.session.current, isNull);
        expect(rig.registry.entry(rig.made(_Work.clone)), isNotNull);
        expect(rig.opened, isEmpty);
      });

      for (final older in <bool>[false, true]) {
        testWidgets(
          'a clone that is through behind an offer stays listed after the offer is cancelled'
          '${older ? ', and so does the creation through before it' : ''}',
          (tester) async {
            final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
            if (older) {
              await rig.startCreationWithoutOffer();
            }
            await rig.startClone();
            await rig.focusOther();
            if (older) {
              await ends(rig, _Work.creation);
            }
            offerPlainFolder(rig, 'other');
            unawaited(openRecentProject(rig.session, rig.actions, '${rig.home}/other'));
            await rig.settle(() => find.byType(ZsConfirmDialog).evaluate().isNotEmpty);
            await ends(rig, _Work.clone);

            await rig.focusWindow();
            await rig.sheetIn();
            await rig.pressOffer('Cancel');
            await rig.sheetOut();
            await rig.idle(unopened: rig.made(_Work.clone));
            expect(rig.repos.log, isNot(contains('open ${rig.made(_Work.creation)}')));
            expect(rig.session.current?.path, open);
            expect(rig.row('repo'), findsOneWidget);
            expect(asked, isEmpty);
          },
        );
      }

      testWidgets('a clone that is through while a dialog of the project window is key only joins the list', (
        tester,
      ) async {
        final bool windowingWasEnabled = isWindowingEnabled;
        isWindowingEnabled = true;
        addTearDown(() => isWindowingEnabled = windowingWasEnabled);
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        for (final (String key, String owner) in const <(String, String)>[
          ('confirm-1', projectsWindowKey),
          ('confirm-2', mainWindowKey),
        ]) {
          await rig.windows.create(
            key: key,
            title: key,
            builder: (_) => const SizedBox.shrink(),
            dialog: confirmWindowSpec,
            over: owner,
          );
        }
        await rig.startClone();
        await rig.focusView(rig.windows.viewIdOf('confirm-1')!);
        await rig.focusView(rig.windows.viewIdOf('confirm-2')!);
        await ends(rig, _Work.clone);
        expect(rig.session.current?.path, open);
        expect(rig.row('repo'), findsOneWidget);
        expect(asked, isEmpty);
      });

      testWidgets('a clone that is still being listed when the user comes back opens once it is listed', (
        tester,
      ) async {
        final (_Rig rig, String open, List<LeaveKind> asked) = await opened(tester);
        await rig.startClone();
        await rig.focusOther();
        var back = false;
        void comeBack() {
          if (!back && rig.registry.entry(rig.made(_Work.clone)) != null) {
            back = true;
            expect(rig.session.current?.path, open);
            expect(asked, isEmpty);
            tester.binding.handleViewFocusChanged(
              ViewFocusEvent(
                viewId: tester.view.viewId,
                state: ViewFocusState.focused,
                direction: ViewFocusDirection.undefined,
              ),
            );
          }
        }

        rig.registry.addListener(comeBack);
        addTearDown(() => rig.registry.removeListener(comeBack));
        rig.through(_Work.clone);
        await rig.settle(() => rig.opened.isNotEmpty);
        expect(back, isTrue);
        expect(rig.session.current?.path, rig.made(_Work.clone));
        expect(asked, <LeaveKind>[LeaveKind.switchProject]);
      });

      testWidgets('a clone that fails shows its dialog once the user comes back', (tester) async {
        final (_Rig rig, _, _) = await opened(tester);
        rig.repos.creationFailures[rig.made(_Work.clone)] = const ZanshinFfiException('jj.network_error', 'no route');
        await rig.startClone();
        await rig.focusOther();
        rig.through(_Work.clone);
        await rig.settle(() => !rig.leave.working);
        await rig.sheetIn();
        expect(rig.failure, findsNothing);

        await rig.focusWindow();
        await rig.sheetIn();
        expect(rig.failureText(), <String>['Clone failed', 'no route']);
      });

      testWidgets('a failure that the leave sheet releases shows its dialog once the user comes back', (tester) async {
        final (_Rig rig, _, _) = await opened(tester);
        rig.repos.creationFailures[rig.made(_Work.clone)] = const ZanshinFfiException('jj.network_error', 'no route');
        final FakeRemoteSync remotes = await rig.holdPush();
        await rig.startClone();
        final ValueGetter<AppExitResponse?> answer = rig.quit();
        await rig.choose('Wait and Quit');
        await rig.focusOther();
        rig.through(_Work.clone);
        await rig.settle(() => !rig.leave.working);
        await rig.choose('Cancel');
        expect(answer(), AppExitResponse.cancel);
        await rig.sheetIn();
        expect(rig.failure, findsNothing);

        await rig.focusWindow();
        await rig.sheetIn();
        expect(rig.failureText(), <String>['Clone failed', 'no route']);
        remotes.pushGate!.complete();
        await rig.settle(() => !rig.leave.shown);
        await rig.pressFailure('OK');
      });

      testWidgets('a project that still does not open after a save in Settings shows its dialog once the user comes '
          'back', (tester) async {
        const file = '/c/repos/top/config.toml';
        final rig = _Rig(tester);
        await rig.pump();
        rig.repos.openFailures[rig.top] = _brokenFile(file);
        rig.session.startRepair((path: rig.top, file: file, group: null, index: null, opens: true));
        await rig.focusOther();
        await tester.runAsync(() => rig.session.configFileSaved(file));
        await rig.sheetIn();
        expect(rig.failure, findsNothing);

        await rig.focusWindow();
        await rig.sheetIn();
        expect(rig.failureText().first, 'Could not open top');
      });
    });
  });

  testWidgets('a minute later an idle window shows the new "last opened" times', (tester) async {
    final rig = _Rig(tester);
    await rig.pump();
    expect(find.text('2h ago'), findsOneWidget);

    rig.now = rig.now.add(const Duration(hours: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('3h ago'), findsOneWidget, reason: 'no model changed; the minute tick read the clock');
  });

  group('sidebar', () {
    testWidgets("the brand shows Zanshin, the app's version line and jj-lib's, top to bottom", (tester) async {
      final rig = _Rig(tester);
      await rig.pump();

      final Rect zanshin = tester.getRect(find.text('Zanshin'));
      final Rect app = tester.getRect(find.text('2026.9.1 · Build 1'));
      final Rect jjLib = tester.getRect(find.text('jj-lib 0.46.0'));
      final Matcher onePoint = moreOrLessEquals(1);
      expect(app.top - zanshin.bottom, onePoint);
      expect(jjLib.top - app.bottom, onePoint);
      expect(jjLib.left, app.left);
    });

    testWidgets('a version that cannot be read leaves its line out', (tester) async {
      final rig = _Rig(tester);
      rig.env.jjLib = null;
      await rig.pump();
      final Finder appVersion = find.text('2026.9.1 · Build 1');
      expect(appVersion, findsOneWidget);
      expect(find.textContaining('jj-lib'), findsNothing);

      final rig2 = _Rig(tester);
      rig2.env.version = null;
      await rig2.pump();
      expect(appVersion, findsNothing);
      expect(
        tester.getRect(find.text('jj-lib 0.46.0')).top - tester.getRect(find.text('Zanshin')).bottom,
        moreOrLessEquals(1),
        reason: 'directly under "Zanshin"',
      );
    });

    testWidgets('without window actions Settings… is disabled and no link shows; with them both open Settings', (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.identityAnswer = JjIdentity(name: '', email: '');
      await rig.pump(callbacks: false);

      final Finder settingsButton = rig.id('projects-settings');
      expect(tester.getSemantics(settingsButton), isSemantics(isEnabled: false, label: 'Settings…'));
      expect(find.text('Name and email not configured.'), findsOneWidget);
      expect(find.text('Set identity…'), findsNothing);

      await rig.pump();
      await tester.tap(settingsButton);
      await tester.tap(find.text('Set identity…'));
      await tester.pump();
      expect(rig.actions.settings, <SettingsTarget?>[null, SettingsTarget.general], reason: 'last tab, then General');
    });

    testWidgets("the identity footer gives the CLI's phrase for what is missing; a failed read hides it", (
      tester,
    ) async {
      final rig = _Rig(tester);
      rig.env.identityAnswer = JjIdentity(name: 'Ralph', email: '');
      await rig.pump();
      expect(find.text('Email not configured.'), findsOneWidget);

      final records = <LogRecord>[];
      final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
      addTearDown(logs.cancel);
      final rig2 = _Rig(tester);
      rig2.env.identityFailure = const ZanshinFfiException('jj.config_error', '/Users/me/.config/jj/config.toml');
      await rig2.pump();
      expect(find.text('IDENTITY'), findsNothing);
      final LogRecord warning = records.singleWhere((record) => record.level == Level.WARNING);
      expect(warning.message, 'reading the identity failed: jj.config_error');
    });

    testWidgets('the identity is read for the open project and again when it changes', (tester) async {
      final rig = _Rig(tester);
      await rig.pump();
      await tester.runAsync(() => rig.session.open('${rig.home}/code/top'));
      await tester.pump();
      expect(rig.env.identityReads, <String?>[null, '${rig.home}/code/top']);
    });

    testWidgets('the identity is read again after a config write in Settings (Story 11.7, I4)', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(openUnderHome: 'code/top');
      final top = '${rig.home}/code/top';
      final List<String?> identityReads = rig.env.identityReads;
      expect(identityReads, <String?>[top]);

      rig.env.identityAnswer = JjIdentity(name: 'Ralph', email: 'ralph@work.example');
      await tester.runAsync(() => rig.env.configSet(ConfigScope.user, 'user.email', 'ralph@work.example'));
      await tester.pump();
      await tester.pump();

      expect(identityReads, <String?>[top, top]);
      expect(find.text('ralph@work.example'), findsOneWidget);
    });

    testWidgets('the identity is read again when the window becomes key, and only then', (tester) async {
      final rig = _Rig(tester);
      await rig.pump(openUnderHome: 'code/top', appearance: const ZsAppearance(inactive: true));
      final top = '${rig.home}/code/top';
      final List<String?> identityReads = rig.env.identityReads;
      expect(identityReads, <String?>[top]);

      rig.env.identityAnswer = JjIdentity(name: 'Ralph', email: 'ralph@elsewhere.example');
      await rig.showIn(const ZsAppearance());
      expect(identityReads, <String?>[top, top], reason: 'inactive → active: the window became key');
      expect(find.text('ralph@elsewhere.example'), findsOneWidget);

      await rig.showIn(const ZsAppearance(inactive: true));
      await rig.showIn(const ZsAppearance(theme: ZsTheme.paper));
      expect(identityReads, <String?>[top, top, top]);

      await rig.showIn(const ZsAppearance(theme: ZsTheme.paper, increasedContrast: true));
      expect(identityReads, hasLength(3), reason: 'another appearance change, still key');
    });

    test('JjIdentity: an empty value is null; the phrases are the CLI\'s', () {
      expect(JjIdentity(name: '', email: '').missingPhrase, 'Name and email not configured.');
      expect(JjIdentity(email: 'a@b').missingPhrase, 'Name not configured.');
      expect(JjIdentity(name: 'A', email: '').missingPhrase, 'Email not configured.');
      expect(JjIdentity(name: 'A', email: 'a@b').missingPhrase, isNull);
      expect(JjIdentity(name: 'A', email: 'a@b'), JjIdentity(name: 'A', email: 'a@b'));
    });
  });

  testWidgets('the inactive window dims the title and neutralises the selection', (tester) async {
    final rig = _Rig(tester);
    await rig.pump(openUnderHome: 'code/top', appearance: const ZsAppearance(inactive: true));

    final Finder titleText = find.text('Projects').last;
    final Text title = tester.widget<Text>(titleText);
    final ZsColors colors = ZsColors.of(tester.element(titleText));
    expect(title.style?.color, colors.textDim);
    expect(colors.accentSoft, isNot(ZsColors.night.accentSoft), reason: 'the inactive delta');
  });

  group('the DI graph', () {
    setUpTestWorker();

    testWidgets("builds the content over the component's one session and registry", (tester) async {
      final TestComponent component = await testComponent(tester);

      final ProjectsWindow window = component.projectsWindowFactory.create();

      expect(window.session, same(component.session));
      expect(window.registry, same(component.session.registry));
      expect(window.registry, same(component.registry));
      expect(window.environment, same(component.environment));
      final ProjectsWindow other = component.projectsWindowFactory.create();
      expect(other.session, same(window.session), reason: 'singletons');
      expect(other.searchFocus, same(window.searchFocus), reason: "one search focus: the menu bar's Find");

      // The app's own bindings, which the test component's fakes replace.
      final module = ProjectsModule();
      expect(module.projectRepos(testWorker), isA<WorkerProjectRepos>());
      expect(module.projectsEnvironment(testWorker, component.diagnostics), isA<DesktopProjectsEnvironment>());
    });
  });
}

/// jj's refusal of the config [file] that is no TOML, as the bridge sends it.
ZanshinFfiException _brokenFile(String file, {ConfigScope? scope = ConfigScope.repo, List<String>? hints}) =>
    ZanshinFfiException.withReport(
      'jj.config_error',
      'Configuration cannot be parsed as TOML document\nCaused by: TOML parse error at line 2, column 6\n  |\n'
          '2 | [user\n  |      ^\nunclosed table, expected `]`\n',
      precondition: null,
      warnings: const <ZanshinWarning>[],
      hints: hints ?? <String>['Check the config file: $file'],
      configFault: ConfigFault(path: file, scope: scope),
    );

/// What makes a new project from the Projects window, in [folder] under the home folder.
enum _Work {
  clone('repo'),
  creation('plain'),
  conversion('plain');

  const _Work(this.folder);

  final String folder;
}

/// The window content over a fresh settings store, a session on fake repositories and a fake environment.
class _Rig {
  _Rig(this.tester) {
    addTearDown(() => leave.dispose());
  }

  final WidgetTester tester;
  final repos = FakeProjectRepos();
  final env = FakeProjectsEnvironment();
  final opened = <ProjectOpened>[];

  /// The failure's dialog, also while it leaves.
  final Finder failure = find.byWidgetPredicate((w) => w is ZsConfirmDialog && w.identifier == 'projects-failure');

  /// What the content asked of the windows while it sits in their scope.
  final actions = FakeWindowActions();

  /// Where the content registers its search.
  final searchFocus = ProjectsSearchFocus();

  /// The app's windows: they record the close handler and every close.
  late final windows = _Windows(projectOpen: () => session.repo != null);

  /// The app's leave sheet, its guard in [windows], shown over the content as the app shows it.
  late final leave = LeaveSheetModel(windows: windows);

  /// "Now" for the content's clock; the demo's times are relative to it.
  var now = DateTime.now();
  late Directory dir;
  late SettingsStore store;
  late ProjectRegistry registry;
  late ProjectSession session;

  /// Runs when the content reports an open, after it is recorded in [opened].
  ValueChanged<ProjectOpened>? whenOpened;

  /// The session's leave guard, set before [pump].
  CloseGuard? mayLeave;

  late Widget _content;
  var _mainHost = false;

  String get home => env.home;

  /// The demo's project in no group.
  String get top => '$home/code/top';

  String? get focused => FocusManager.instance.primaryFocus?.debugLabel;

  /// Pumps the content; with [callbacks] it reports its opens and sits in an [AppWindowActionsScope] over [actions].
  Future<void> pump({
    Size size = const Size(900, 640),
    bool demo = true,
    String? openUnderHome,
    bool callbacks = true,
    ZsAppearance appearance = const ZsAppearance(),
    bool mainHost = false,
  }) async {
    _mainHost = mainHost;
    useShellWindow(tester, size);
    final Directory created = (await tester.runAsync(() => Directory.systemTemp.createTemp('projects_window_test')))!;
    dir = created;
    addTearDown(() => created.deleteSync(recursive: true));
    env.home = dir.resolveSymbolicLinksSync();
    store = (await tester.runAsync(() => SettingsStore.load(File('${dir.path}/settings.json'))))!;
    final SettingsStore loaded = store;
    addTearDown(() => settleSettingsWrites(tester, loaded));
    if (demo) {
      await tester.runAsync(() => store.update((settings) => settings.copyWith(projects: _demo(home, now))));
    }
    registry = ProjectRegistry(store);
    session = ProjectSession(registry: registry, repos: repos, mayLeave: mayLeave);
    addTearDown(session.dispose);
    if (openUnderHome != null) {
      final path = '$home/$openUnderHome';
      // The reading keeps what the demo stores for it.
      final ProjectEntry? stored = registry.entry(path);
      repos.readings[path] = ProjectReading(status: stored?.status ?? ProjectStatus.clean, bookmark: stored?.bookmark);
      await tester.runAsync(() => session.open(path));
    }
    final content = ProjectsWindow(
      key: UniqueKey(),
      session: session,
      registry: registry,
      environment: env,
      searchFocus: searchFocus,
      windows: windows,
      work: leave,
      clock: () => now,
      onOpened: callbacks
          ? (outcome) {
              opened.add(outcome);
              whenOpened?.call(outcome);
            }
          : null,
    );
    _content = callbacks ? AppWindowActionsScope(actions: actions, child: host(content)) : host(content);
    await tester.pumpWidget(shellHost(_content, appearance: appearance));
    await tester.pump();
    await tester.pump();
  }

  /// [content] under the leave sheet's host of the Projects window, as the app's frame puts it; with `mainHost` from
  /// [pump] also under the project window's host.
  Widget host(Widget content) {
    final projects = LeaveSheetHost(model: leave, window: projectsWindowKey, child: content);
    return _mainHost ? LeaveSheetHost(model: leave, child: projects) : projects;
  }

  /// Shows the same content under [appearance], as the window's key status changing does.
  Future<void> showIn(ZsAppearance appearance) async {
    await tester.pumpWidget(shellHost(_content, appearance: appearance));
    await tester.pump();
    await tester.pump();
  }

  /// Lets work started in the fake zone finish its settings writes (real file IO) until [done].
  ///
  /// The wait is bounded by [_settleBudget] of real time, not by a number of polls: each write
  /// is fsync'd and chained, so under the full gate's parallel load one can take seconds.
  /// The dart:core `Stopwatch` reads real time here: fake_async fakes timers, microtasks and
  /// `package:clock`, not `Stopwatch` (a `clock.stopwatch()` would never advance in this loop).
  Future<void> settle(ValueGetter<bool> done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < _settleBudget) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      // With a duration, so the session's wait for a turn of the event loop ends.
      await tester.pump(Duration.zero);
    }
    expect(
      done(),
      isTrue,
      reason:
          'settings writes not done after ${watch.elapsedMilliseconds} ms of real time '
          '(budget ${_settleBudget.inSeconds} s)',
    );
    await tester.pump();
  }

  /// Gives what should not come the time to come; the project at [unopened] has not begun to open then.
  Future<void> idle({String? unopened}) async {
    for (var turn = 0; turn < 10; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(Duration.zero);
    }
    if (unopened != null) {
      // The log, not the session: the settings writes of an open can outlast the turns above.
      expect(repos.log, isNot(contains('open $unopened')));
    }
  }

  /// The sheet's entrance and exit.
  Future<void> sheetIn() async {
    await tester.pump();
    await tester.pump(_m.durDialog);
  }

  Future<void> sheetOut() async {
    await tester.pump();
    await tester.pump(_m.durExitLg + const Duration(milliseconds: 1));
    await tester.pump();
  }

  /// Puts focus in the search, where a keyboard user starts (nothing is focused on open; Ralph, 2026-10-29).
  Future<void> focusSearch() async {
    await tester.showKeyboard(find.descendant(of: id('projects-search'), matching: find.byType(EditableText)));
    await tester.pump();
  }

  /// Presses [label] in the list-edit question once its sheet is in, and lets the sheet go.
  Future<void> answer(String label) async {
    await sheetIn();
    await tester.tap(find.descendant(of: id('projects-question'), matching: find.text(label)));
    await sheetOut();
  }

  /// Confirms the list-edit question by ⌘↩ once its sheet is in, and lets the sheet go.
  Future<void> confirmByKeys() async {
    await sheetIn();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await key(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await sheetOut();
  }

  Finder id(String identifier) => find.bySemanticsIdentifier(identifier);

  /// The clone form's progress bar.
  Finder progress() => find.byType(ZsProgressBar);

  /// The visible row named [name].
  Finder row(String name) => find.ancestor(of: find.text(name), matching: find.byType(ZsControlCore)).first;

  Future<void> key(LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }

  /// Double-clicks the row named [name], which opens its project.
  Future<void> doubleClick(String name) async {
    await tester.tap(find.text(name));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text(name));
    await tester.pump(kDoubleTapTimeout);
    await tester.pump();
  }

  /// Starts a clone of `https://example.com/repo.git` into `~/repo` that runs until its gate opens.
  Future<void> startClone() async {
    await tester.tap(id('projects-clone'));
    await tester.pump();
    await tester.enterText(
      find.descendant(of: id('projects-clone-url'), matching: find.byType(EditableText)),
      'https://example.com/repo.git',
    );
    await tester.pump();
    repos.cloneGate = Completer<void>();
    await tester.tap(id('projects-clone-submit'));
    await tester.pump();
  }

  /// Has a clone into `~/repo` refused, then corrects the destination to `~/other` and starts a clone that runs until
  /// its gate opens.
  Future<void> refusedThenCloning() async {
    repos.creationFailures['$home/repo'] = const ZanshinFfiException('jj.destination_not_empty');
    await startClone();
    repos.cloneGate!.complete();
    await settle(() => find.text('Clone failed').evaluate().isNotEmpty);
    await pressFailure('OK');
    await tester.enterText(
      find.descendant(of: id('projects-clone-destination'), matching: find.byType(EditableText)),
      '$home/other',
    );
    await tester.pump();
    repos.cloneGate = Completer<void>();
    await tester.tap(id('projects-clone-submit'));
    await tester.pump();
  }

  /// Adds `~/plain`, detected as [kind], by the offer's [button] (Create or Convert); the creation runs until its
  /// gate opens.
  Future<void> startCreation(RepoKind kind, String button, {AsyncCallback? first}) async {
    final path = '$home/plain';
    repos
      ..detections[path] = RepoDetectResult(kind: kind)
      ..creationGate = Completer<void>();
    env.pickerAnswers.add(path);
    await tester.tap(id('projects-add-directory'));
    // With a project open its open in real time is still the turn before.
    await settle(() => find.byType(ZsConfirmDialog).evaluate().isNotEmpty);
    await sheetIn();
    await first?.call();
    await tester.tap(find.descendant(of: id('projects-offer'), matching: find.text(button)));
    await settle(() => repos.log.contains('${kind == RepoKind.git ? 'convert' : 'init'} $path'));
  }

  /// Starts [work] by the window's controls; it runs until [through]. [first] runs right before: for a creation that is
  /// once its offer shows.
  Future<void> start(_Work work, {AsyncCallback? first}) async {
    switch (work) {
      case _Work.clone:
        await first?.call();
        await startClone();
      case _Work.creation:
        await startCreation(RepoKind.neither, 'Create', first: first);
      case _Work.conversion:
        await startCreation(RepoKind.git, 'Convert', first: first);
    }
  }

  /// Opens the gate that holds [work].
  void through(_Work work) => (work == _Work.clone ? repos.cloneGate! : repos.creationGate!).complete();

  /// The project [work] makes.
  String made(_Work work) => '$home/${work.folder}';

  /// Leaves the creation or conversion [work] of `~/plain` running, until its gate opens, with no offer over the list:
  /// the Retry of a close sheet runs a failed creation again without its offer. [behindReading] it waits its turn until
  /// the reading of the open project ends, which [FakeProjectRepos.readGate] holds. [beforeRetry] runs while the close
  /// sheet offers the Retry.
  Future<void> startCreationWithoutOffer({
    _Work work = _Work.creation,
    bool behindReading = false,
    AsyncCallback? beforeRetry,
  }) async {
    final plain = '$home/plain';
    repos.creationFailures[plain] = const ZanshinFfiException('jj.io_error', 'Permission denied');
    await start(work);
    redButton();
    await choose('Wait and Close');
    repos.creationGate!.complete();
    await sheetOut();
    await settle(() => find.text('Creating the project failed. Close anyway?').evaluate().isNotEmpty);
    await sheetIn();
    repos
      ..creationFailures.remove(plain)
      ..creationGate = Completer<void>();
    if (behindReading) {
      repos.readGate = Completer<void>();
      session.refresh();
    }
    await beforeRetry?.call();
    await choose('Retry');
    await choose('Cancel');
    expect(sheets(), isEmpty);
    expect(windows.closed, isEmpty);
  }

  /// Adds [path] by the Add folder button, or with [drop] by a Finder drop on the list, and lets a sheet come in.
  Future<void> add(String path, {bool drop = false}) async {
    if (drop) {
      (ZanshinShellPlatform.instance as RecordingShell).folderDragHandler!(
        FolderDropped(viewId: tester.view.viewId, position: tester.getCenter(row('MOBILE')), paths: <String>[path]),
      );
    } else {
      env.pickerAnswers.add(path);
      await tester.tap(id('projects-add-directory'));
      await tester.pump();
    }
    await sheetIn();
  }

  /// Presses [label] in the offer sheet.
  Future<void> pressOffer(String label) async {
    await tester.tap(find.descendant(of: id('projects-offer'), matching: find.widgetWithText(ZsButton, label)));
    await tester.pump();
  }

  /// What the failure's dialog says: its title, then its lines.
  List<String> failureText() => <String>[
    for (final Element element in tester.elementList(find.descendant(of: failure, matching: find.byType(Text))))
      if (element.findAncestorWidgetOfExactType<ZsButton>() == null)
        (element.widget as Text).data ?? (element.widget as Text).textSpan!.toPlainText(),
  ];

  /// The buttons of the failure's dialog, in order.
  List<String> failureButtons() => <String>[
    for (final ZsButton button in tester.widgetList<ZsButton>(
      find.descendant(of: failure, matching: find.byType(ZsButton)),
    ))
      button.label,
  ];

  /// Presses [label] in the failure's dialog once it is in, and lets it go.
  Future<void> pressFailure(String label) async {
    await sheetIn();
    await tester.tap(find.descendant(of: failure, matching: find.widgetWithText(ZsButton, label)));
    await sheetOut();
  }

  /// The engine's event for this window becoming the key window.
  Future<void> focusWindow() => focusView(tester.view.viewId);

  /// The engine's event for another window (Settings, the project window) becoming the key window.
  Future<void> focusOther() => focusView(tester.view.viewId + 1);

  /// The engine's event for this window resigning key with no other window of the app taking it (another app came in
  /// front, or the window that was to come in front never did).
  Future<void> unfocusWindow() => focusView(tester.view.viewId, state: ViewFocusState.unfocused);

  /// The engine's event for another window resigning key.
  Future<void> unfocusOther() => focusView(tester.view.viewId + 1, state: ViewFocusState.unfocused);

  /// What follows Open config file: this window is key as the dialog's window closes, then Settings, then the user
  /// comes back to this window.
  Future<void> backFromSettings() async {
    await focusWindow();
    await focusOther();
    await focusWindow();
  }

  /// Opens the question about removing the project in the list's [row], which stays open.
  Future<void> askRemove(int row) async {
    await tester.tap(id('projects-row-$row-more'));
    await tester.pump();
    await tester.pump(_m.durMenu);
    await tester.tap(id('projects-menu-remove'));
    await tester.pump(_m.durBlink * 2);
    await tester.pump(_m.durExit);
    await sheetIn();
    expect(id('projects-question'), findsOneWidget);
  }

  /// The titles of the listed projects' warnings that wait for the project window.
  List<String?> listed() => <String?>[for (final report in session.listedReports.value) report.title];

  /// The sheets that show: the leave sheet, the offer.
  List<String> sheets() => <String>[
    for (final sheet in <String>['leave-sheet', 'projects-offer'])
      if (id(sheet).evaluate().isNotEmpty) sheet,
  ];

  /// Runs the red button's handler; the getter says whether it ended.
  ValueGetter<bool> redButton() {
    var ended = false;
    unawaited(windows.redButton!().then((_) => ended = true));
    return () => ended;
  }

  /// Asks to quit as ⌘Q does; the getter gives the answer, null while the leave sheet holds it.
  ValueGetter<AppExitResponse?> quit() {
    AppExitResponse? response;
    unawaited(
      answerExitRequest(
        mayQuit: () => windows.mayClose(kind: LeaveKind.quit),
        closeWorker: () async {},
      ).then((answer) => response = answer),
    );
    return () => response;
  }

  /// Presses [label] in the leave sheet once it is in, and lets a leaving sheet go.
  Future<void> choose(String label) async {
    await sheetIn();
    await tester.tap(find.descendant(of: id('leave-sheet'), matching: find.widgetWithText(ZsButton, label)));
    await sheetOut();
  }

  /// The leave sheet's buttons, in order.
  List<String> leaveButtons() => <String>[
    for (final ZsButton button in tester.widgetList<ZsButton>(
      find.descendant(of: id('leave-sheet'), matching: find.byType(ZsButton)),
    ))
      button.label,
  ];

  /// The open project's sync over a fake port, attached to the leave sheet as the project's window does.
  Future<(SyncModel, FakeRemoteSync)> attachSync(RemotePollSetting poll) async {
    final remotes = FakeRemoteSync();
    final graph = GraphViewModel();
    final toasts = ShellToasts();
    final sync = SyncModel(
      sync: remotes,
      graph: graph,
      toasts: toasts,
      pollSetting: () => poll,
      leaving: session.leaving,
    );
    final VoidCallback detach = leave.attach(sync);
    addTearDown(() {
      detach();
      sync.dispose();
      toasts.dispose();
      graph.dispose();
    });
    await tester.pump();
    return (sync, remotes);
  }

  /// Starts a check of origin in the open project's sync, which runs until it is cancelled.
  Future<FakeRemoteSync> holdCheck() async {
    final (SyncModel sync, FakeRemoteSync remotes) = await attachSync(RemotePollSetting.fiveMinutes);
    remotes.changesGate = Completer<void>();
    unawaited(sync.poll());
    await tester.pump();
    expect(remotes.log, contains('changes origin'));
    return remotes;
  }

  /// Starts a push to origin in the open project's sync, held until its gate opens.
  Future<FakeRemoteSync> holdPush() async {
    final (SyncModel sync, FakeRemoteSync remotes) = await attachSync(RemotePollSetting.off);
    remotes.pushGate = Completer<void>();
    unawaited(
      sync.pushNow(const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main'])),
    );
    await tester.pump();
    return remotes;
  }

  /// The engine's event for the window of the view [viewId] becoming key, or resigning it.
  Future<void> focusView(int viewId, {ViewFocusState state = ViewFocusState.focused}) async {
    tester.binding.handleViewFocusChanged(
      ViewFocusEvent(viewId: viewId, state: state, direction: ViewFocusDirection.undefined),
    );
    await tester.pump();
  }
}

FocusNode _focusOf(WidgetTester tester, String label) =>
    Focus.of(tester.element(find.descendant(of: find.widgetWithText(ZsButton, label), matching: find.text(label))));

/// The app's windows, recording the close handler set for Projects and every close instead of destroying a window. As in
/// the app, the project window is open while a project is.
class _Windows extends AppWindows {
  _Windows({required this.projectOpen}) : super(createController: FakeWindowFactory().call, exitProcess: () async {});

  final ValueGetter<bool> projectOpen;

  final closed = <String>[];

  /// The windows asked to the front.
  final activated = <String>[];

  /// The handler the red button and ⌘W run.
  CloseHandler? redButton;

  @override
  bool isOpen(String key) => key == mainWindowKey ? projectOpen() : super.isOpen(key);

  @override
  void activate(String key) => activated.add(key);

  @override
  void close(String key) => closed.add(key);

  @override
  void setCloseHandler(String key, CloseHandler? handler) {
    if (key == projectsWindowKey) {
      redButton = handler;
    }
    super.setCloseHandler(key, handler);
  }
}

/// Work › (Mobile › MyApp, design-kit), api-server · top · gone (missing): the floating export's shape.
ProjectsSettings _demo(String home, DateTime now) => ProjectsSettings(
  groups: const <ProjectGroup>[
    ProjectGroup(id: 'g1', name: 'Work'),
    ProjectGroup(id: 'g2', name: 'Mobile', parent: 'g1'),
  ],
  projects: <ProjectEntry>[
    ProjectEntry(
      path: '$home/code/work/mobile/myapp',
      name: 'MyApp',
      group: 'g2',
      status: ProjectStatus.dirty,
      bookmark: 'feature/new-ui',
      lastOpened: now.subtract(const Duration(hours: 2)),
    ),
    ProjectEntry(
      path: '$home/code/work/mobile/design-kit',
      name: 'design-kit',
      group: 'g2',
      order: 1,
      status: ProjectStatus.clean,
    ),
    ProjectEntry(
      path: '$home/code/work/api-server',
      name: 'api-server',
      group: 'g1',
      order: 1,
      status: ProjectStatus.conflict,
      bookmark: 'develop',
    ),
    ProjectEntry(path: '$home/code/top', name: 'top', order: 1, status: ProjectStatus.clean),
    ProjectEntry(path: '$home/code/gone', name: 'gone', order: 2, status: ProjectStatus.missing),
  ],
);
