// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/bookmarks/bookmark_row_tile.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/bookmarks/list_rail_item.dart';
import 'package:zanshin/src/features/bookmarks/ref_delete_flow.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_drag.dart';
import 'package:zanshin/src/features/graph/graph_name_sheet.dart';
import 'package:zanshin/src/features/graph/graph_ref_popover.dart';
import 'package:zanshin/src/features/graph/graph_shown_view.dart';
import 'package:zanshin/src/features/graph/graph_viewport.dart' show GraphReveal;
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/shell/rail_preview.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/bold_marks.dart';
import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

/// A test body on a started [rig] in a floating [shell].
typedef _ShellBody = Future<void> Function(BookmarkRig rig, ShellController shell);

void main() {
  setUpIconRegistry();
  final AppLocalizations strings = platformStrings();

  /// Pumps the pinned panel of a rig over [rows] (the delete sheet's host around it), runs [body], then tears it down
  /// before the binding checks its timers.
  Future<void> withPanel(
    WidgetTester tester,
    List<Bookmark> rows,
    AsyncValueSetter<BookmarkRig> body, {
    ZsAppearance appearance = const ZsAppearance(),
    RefKind kind = RefKind.bookmark,
    List<Bookmark>? tags,
    double width = 340,
  }) async {
    useShellWindow(tester);
    final rig = BookmarkRig(
      FakeBookmarkListSource(rows),
      kind: kind,
      tags: tags == null ? null : FakeBookmarkListSource(tags),
    );
    await tester.pumpWidget(
      shellHost(
        appearance: appearance,
        RefDeleteHost(
          flow: rig.deletes,
          child: Center(
            child: SizedBox(
              width: width,
              height: 600,
              child: ListenableBuilder(
                listenable: rig.model,
                builder: (context, _) => PinnedPanel(
                  item: ListRailItem(strings, rig.model),
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await body(rig);
    await tester.pumpWidget(const SizedBox.shrink());
    rig.dispose();
  }

  /// The whole shell with the Bookmarks item, for the preview and the pin, and [view] in its top bar; the list has
  /// [extra] more rows.
  Future<void> withShell(
    WidgetTester tester,
    _ShellBody body, {
    RefKind kind = RefKind.bookmark,
    Widget? view,
    int extra = 2,
  }) async {
    useShellWindow(tester);
    final rig = BookmarkRig(FakeBookmarkListSource(_rows(extra: extra)), kind: kind);
    final shell = ShellController();
    await tester.pumpWidget(
      shellHost(
        ListenableBuilder(
          listenable: rig.model,
          builder: (context, _) => FloatingShell(
            controller: shell,
            railItems: <ShellRailItem>[ListRailItem(strings, rig.model)],
            view: view,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await body(rig, shell);
    await tester.pumpWidget(const SizedBox.shrink());
    shell.dispose();
    rig.dispose();
  }

  TestGesture? mouse;

  /// Moves the one test mouse onto [target].
  Future<void> hover(WidgetTester tester, Finder target) async {
    if (mouse == null) {
      final TestGesture gesture = mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(() async {
        await gesture.removePointer();
        mouse = null;
      });
      await gesture.addPointer(location: Offset.zero);
    }
    await mouse!.moveTo(tester.getCenter(target));
    await tester.pump();
  }

  testWidgets('the tree: folders first, then the leaves in list order; name mono 12, "id · subject", the state', (
    tester,
  ) async {
    await withPanel(tester, _rows(), (rig) async {
      final names = <String>[
        for (final Text t in tester.widgetList<Text>(find.byType(Text)))
          if (t.style?.fontSize == ZsType.fsMd) t.textSpan?.toPlainText() ?? t.data!,
      ];
      expect(names, <String>['1.5.x@origin', 'feat', 'feat@origin', 'main', 'main@origin']);
      expect(_text('release/'), findsOneWidget, reason: 'the folder row with its trailing /');
      expect(_textOf(tester, 'main').style?.fontFamily, ZsType.monoFamily);
      expect(find.text('↑1'), findsOneWidget);
      expect(find.text('↓1'), findsOneWidget);
      final Matcher twoWidgets = findsNWidgets(2);
      expect(find.text('✓'), twoWidgets);
      expect(tester.widget<Text>(find.text('↑1')).style?.color, ZsColors.night.add);
      // An untracked remote row is marked by its dim text alone.
      expect(_stateOf(tester, '1.5.x@origin'), '');
      // Outside the layout (.55) and untracked (.6).
      expect(_opacityOf(tester, '1.5.x@origin'), closeTo(.55 * .6, 1e-9));
      expect(_opacityOf(tester, 'main'), 1);
      expect(find.text('k1 · about ck1', findRichText: true), twoWidgets);
      expect(find.text('hid · about chid', findRichText: true), findsOneWidget);
      // The row's long state is its VoiceOver label; the full name its tooltip.
      expect(tester.getSemantics(_row(4)).label, 'release/1.5.x@origin — remote only, not tracked');
      expect(tester.getSemantics(_row(0)).label, 'feat — ahead of origin by 1');
      final Finder releaseName = _text('1.5.x@origin');
      expect(
        tester.widget<ZsTooltip>(find.ancestor(of: releaseName, matching: find.byType(ZsTooltip))).message,
        'release/1.5.x@origin',
      );
      // No leading glyph in the panel; leaves sit 20 deeper than their folder.
      expect(find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.bookmarkFilled), findsNothing);
      expect(
        tester.getTopLeft(releaseName).dx - tester.getTopLeft(_text('main')).dx,
        14,
        reason: 'one folder deeper',
      );
    });
  });

  testWidgets('two tracked remotes: the row compares with the one out of sync; unknown distances show *', (
    tester,
  ) async {
    const zero = RefDistance(lower: 0, upper: 0);
    await withPanel(
      tester,
      <Bookmark>[
        localRow('main', 'k1', synced: false),
        remoteRow('main', 'origin', 'k1', ahead: zero, behind: zero),
        remoteRow('main', 'upstream', 'k0', synced: false, ahead: zero, behind: const RefDistance(lower: 2, upper: 2)),
        localRow('topic', 'k2', synced: false),
        remoteRow('topic', 'origin', 'k0', synced: false),
      ],
      (rig) async {
        expect(_stateOf(tester, 'main'), '↑2');
        expect(tester.getSemantics(_row(0)).label, 'main — ahead of upstream by 2');
        expect(_stateOf(tester, 'topic'), '*');
        expect(tester.getSemantics(_row(3)).label, 'topic — differs from origin');
      },
    );
    await withPanel(
      tester,
      <Bookmark>[localRow('v1', 'k1', synced: false), remoteRow('v1', 'origin', 'k2', synced: false)],
      kind: RefKind.tag,
      (rig) async {
        expect(_stateOf(tester, 'v1'), '*');
        expect(tester.getSemantics(_row(0, kind: 'tag')).label, 'v1 — differs from origin');
        expect(_stateOf(tester, 'v1@origin'), '*');
        expect(tester.getSemantics(_row(1, kind: 'tag')).label, 'v1@origin — differs from v1');
      },
    );
  });

  testWidgets('a conflicted row shows the conflict glyph in the conflict colour', (tester) async {
    await withPanel(tester, <Bookmark>[localRow('main', 'k1', synced: false, conflicted: true)], (rig) async {
      final ZanshinIcon glyph = tester.widget(
        find.descendant(
          of: _tileOf('main'),
          matching: find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.conflict),
        ),
      );
      expect(glyph.color, ZsColors.night.conflict);
    });
  });

  testWidgets('a folder toggles on click, ↩ and Space; its leaves hide while it is folded', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await withPanel(tester, _rows(), (rig) async {
      expect(tester.getSemantics(find.bySemanticsIdentifier('ref-folder-release/')), isSemantics(isExpanded: true));
      final Finder folder = _text('release/');
      final Finder leaf = _text('1.5.x@origin');
      await tester.tap(folder);
      await tester.pump();
      expect(rig.model.collapsed, <String>{'release/'});
      expect(leaf, findsNothing);
      expect(find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.folder), findsOneWidget);
      tester
          .widget<Focus>(
            find.ancestor(
              of: folder,
              matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'ref folder'),
            ),
          )
          .focusNode!
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(leaf, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(leaf, findsNothing);
    });
    handle.dispose();
  });

  for (final kind in <RefKind>[RefKind.bookmark, RefKind.tag]) {
    testWidgets('${kind.name}s: ⌃↩ on a row or a folder is left unhandled, for AppKit to turn into its context-menu '
        'key; plain ↩ still picks', (tester) async {
      await withPanel(tester, _rows(), kind: kind, (rig) async {
        FocusNode focusOf(String text, String label) => tester
            .widget<Focus>(
              find.ancestor(
                of: _text(text),
                matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == label),
              ),
            )
            .focusNode!;
        Future<bool> controlEnter() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          final bool handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pump();
          return handled;
        }

        focusOf('main', 'bookmark row').requestFocus();
        await tester.pump();
        expect(await controlEnter(), isFalse);
        expect(rig.graph.selected, isNull, reason: 'the row is not picked');

        focusOf('release/', 'ref folder').requestFocus();
        await tester.pump();
        expect(await controlEnter(), isFalse);
        expect(_text('1.5.x@origin'), findsOneWidget, reason: 'the folder stays open');

        focusOf('main', 'bookmark row').requestFocus();
        await tester.pump();
        expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isTrue);
        await tester.pump();
        expect(rig.graph.selected, isNotNull);
      });
    });
  }

  testWidgets('the filter keeps the matching leaves and their folders, open; the match is highlighted; no hit', (
    tester,
  ) async {
    await withPanel(tester, _treeRows(), (rig) async {
      expect(find.byType(ZsSearchField), findsOneWidget);
      expect(tester.widget<ZsSearchField>(find.byType(ZsSearchField)).placeholder, 'Filter bookmarks');
      expect(_stateOf(tester, 'main'), '', reason: 'a local-only bookmark shows no state');
      // A folded folder opens while the filter keeps it.
      rig.model.toggleFolder('onboarding/');
      await tester.pump();
      final Finder filterField = find.byType(EditableText);
      await tester.enterText(filterField, 'onb');
      await tester.pump();
      expect(rig.model.filter, 'onb');
      expect(_text('onboarding/'), findsOneWidget);
      expect(_text('step-1'), findsOneWidget);
      expect(_text('step-2@origin'), findsOneWidget);
      expect(_text('main'), findsNothing);
      expect(_text('feature/'), findsNothing);
      final folder = _textOf(tester, 'onboarding/').textSpan! as TextSpan;
      final hit = folder.children!.first as TextSpan;
      expect(hit.text, 'onb');
      expect(hit.style?.decoration, TextDecoration.underline);
      expect(hit.style?.color, ZsColors.night.accent);

      await tester.enterText(filterField, 'nothing');
      await tester.pump();
      expect(find.text('No bookmark matches “nothing”.'), findsOneWidget);
    });
  });

  testWidgets('Story 10.10: a local row drags its bookmark (no pick); a remote row does not drag', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      Future<void> drag(String text) async {
        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(_text(text)),
          kind: PointerDeviceKind.mouse,
        );
        await mouse.moveBy(const Offset(30, 0));
        await tester.pump();
        await mouse.moveBy(const Offset(30, 0));
        await tester.pump();
      }

      // The graph's one drag: each payload read below is live.
      final GraphDrag graphDrag = rig.graph.drag;
      await drag('main');
      expect(graphDrag.payload, isA<GraphBookmarkDrag>().having((p) => p.name, 'name', 'main'));
      graphDrag.cancel();
      await tester.pump();
      expect(rig.graph.selected, isNull, reason: 'the drag swallowed the pick');
      await drag('1.5.x@origin');
      expect(graphDrag.payload, isNull);
      await tester.pump();
    });
  });

  testWidgets('a pick in the pinned panel selects the visible target, and a hidden one goes to all()', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      await tester.tap(_text('main'));
      await tester.pump();
      expect(rig.graph.selected, 'k1');
      await tester.tap(_text('1.5.x@origin'));
      await tester.pump();
      await tester.pump();
      expect(rig.graphSource.requests.last.revset, 'all()');
      expect(rig.search.view, isA<GraphAllView>());
      final String? selectedHidden = rig.graph.selected;
      expect(selectedHidden, 'hid');
      expect(_opacityOf(tester, '1.5.x@origin'), closeTo(.6, 1e-9), reason: 'all() shows it now; still untracked');
    });
  });

  testWidgets('more than 5: the header shows the total, 5 rows, "+N more" pins; a row click closes and picks', (
    tester,
  ) async {
    await withShell(tester, (rig, shell) async {
      shell.railEnter('bookmarks');
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 300));
      final Finder preview = find.byType(RailPreview);
      expect(tester.widget<RailPreview>(preview).item.count, '7');
      final Finder inPreview = find.descendant(of: preview, matching: find.byType(BookmarkRowTile));
      expect(inPreview, findsNWidgets(5));
      expect(find.text('+2 more'), findsOneWidget);

      await tester.tap(find.descendant(of: preview, matching: _text('main')));
      await tester.pump();
      expect(shell.previewId, isNull);
      expect(rig.graph.selected, 'k1');
      await tester.pump(const Duration(milliseconds: 500));

      shell.railEnter('bookmarks');
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('+2 more'));
      await tester.pump();
      expect(shell.pinnedId, 'bookmarks');
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.descendant(of: find.byType(PinnedPanel), matching: _text('feat')));
      await tester.pump();
      final String? selectedFromPanel = rig.graph.selected;
      expect(selectedFromPanel, 'k2');
      expect(shell.pinnedId, 'bookmarks', reason: 'the panel stays pinned after a pick');
    });
  });

  testWidgets('Story 10.44: the Tags item previews 5 tags with the tag glyph, "+N more" pins the Tags view', (
    tester,
  ) async {
    await withShell(kind: RefKind.tag, tester, (rig, shell) async {
      expect(find.bySemanticsIdentifier('rail-tags'), findsOneWidget);
      shell.railEnter('tags');
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 300));
      final Finder preview = find.byType(RailPreview);
      expect(tester.widget<RailPreview>(preview).item.label, 'Tags');
      expect(
        find.descendant(
          of: preview,
          matching: find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.tag),
        ),
        findsWidgets,
      );
      await tester.tap(find.text('+2 more'));
      await tester.pump();
      expect(shell.pinnedId, 'tags');
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<ZsSearchField>(find.byType(ZsSearchField)).placeholder, 'Filter tags');
    });
  });

  for (final RefKind kind in RefKind.values) {
    testWidgets(
      'after a ${kind.name} came, changed and moved, Tab goes through the rows in list order, each followed by '
      'its buttons, then to the edge',
      (tester) async {
        await withShell(kind: kind, tester, (rig, shell) async {
          final String k = kind.name;
          shell.activate(kind == RefKind.tag ? 'tags' : 'bookmarks');
          await tester.pumpAndSettle();
          rig.source.list = <Bookmark>[
            localRow('alpha', 'k0'),
            localRow('feat', 'k1'),
            localRow('folder/topic-1', 'k0'),
            localRow('main', 'k1'),
            localRow('topic-0', 'k0'),
          ];
          rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
          rig.graph.reload();
          await tester.pumpAndSettle();
          List<String> row(int i) => <String>['$k-row-$i', '$k-row-new-$i', '$k-row-delete-$i'];
          await expectTabWalk(tester, 'panel-close', <String>[
            '$k-filter',
            'ref-folder-folder/',
            for (final i in <int>[2, 0, 1, 3, 4]) ...row(i),
            'panel-edge',
          ]);
        });
      },
    );
  }

  testWidgets("⇧Tab from the top bar into the flyout, which has no edge, reaches the last row's last button", (
    tester,
  ) async {
    final view = ZsButton(label: 'View', identifier: 'view', onPressed: () {});
    await withShell(tester, view: view, (rig, shell) async {
      useShellWindow(tester, const Size(600, 900));
      await tester.pumpAndSettle();
      shell.activate(bookmarksRailId);
      await tester.pumpAndSettle();
      expect(shell.flyoutOpen, isTrue);
      await expectTabWalk(tester, 'bookmark-row-6', <String>[
        'bookmark-row-new-6',
        'bookmark-row-delete-6',
        'view',
      ]);
    });
  });

  testWidgets('⇧Tab from the top bar into a flyout with a long list still at its top reaches its last row', (
    tester,
  ) async {
    final view = ZsButton(label: 'View', identifier: 'view', onPressed: () {});
    await withShell(tester, view: view, extra: 60, (rig, shell) async {
      useShellWindow(tester, const Size(600, 900));
      await tester.pumpAndSettle();
      shell.activate(bookmarksRailId);
      await tester.pumpAndSettle();
      expect(shell.flyoutOpen, isTrue);
      await tabTo(tester, 'view', back: true);
      await pressTab(tester, back: true);
      await tester.pumpAndSettle();
      expect(focusedIdentifier(), 'bookmark-row-delete-64');
    });
  });

  testWidgets('no bookmarks: the DS empty sentence; no tags: the tag one', (tester) async {
    await withPanel(tester, const <Bookmark>[], (rig) async {
      expect(find.text('No bookmarks yet. Create one with `jj bookmark create <name>`.'), findsOneWidget);
    });
    await withPanel(tester, const <Bookmark>[], kind: RefKind.tag, (rig) async {
      expect(find.text('No tags yet. Create one with `jj tag set <name>`.'), findsOneWidget);
    });
  });

  testWidgets('a failed read keeps the rows and shows its note', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      rig.source.error = const ZanshinFfiException('jj.io_error', 'disk full');
      rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      expect(find.text('The bookmarks could not be read: disk full'), findsOneWidget);
      expect(_text('main'), findsOneWidget);
    });
  });

  testWidgets('a failed read after a stale one shows its error instead of "Working copy is stale"', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      rig.source.error = staleError('stale');
      rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      expect(find.text(strings.staleTitle), findsOneWidget);
      rig.source.error = const ZanshinFfiException('jj.io_error', 'disk full');
      rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op3');
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      expect(find.text('The bookmarks could not be read: disk full'), findsOneWidget);
      expect(find.text(strings.staleTitle), findsNothing);
    });
  });

  testWidgets('stale: "Working copy is stale" above the kept rows; a hidden pick and the buttons are disabled', (
    tester,
  ) async {
    await withPanel(tester, _rows(), (rig) async {
      rig.source.error = staleError('stale');
      rig.graphSource.respond = (request) {
        if (request.revset == 'all()') {
          throw staleError('stale');
        }
        return bookmarkLayout(request, op: 'op2');
      };
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      expect(rig.model.stale, isTrue);
      // The graph turns stale too (its next request is refused).
      rig.graphSource.respond = (_) => throw staleError('stale');
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      expect(rig.graph.stale, isNotNull);
      expect(find.text(strings.staleTitle), findsOneWidget);
      final Finder main = _text('main');
      expect(main, findsOneWidget);

      final int requests = rig.graphSource.requests.length;
      await tester.tap(_text('1.5.x@origin'));
      await tester.pump();
      expect(rig.graphSource.requests, hasLength(requests), reason: 'a hidden pick needs all(): disabled');
      expect(tester.getSemantics(_row(4)).label, endsWith(', ${strings.staleTitle}'));
      await tester.tap(main);
      await tester.pump();
      expect(rig.graph.selected, 'k1', reason: 'a visible pick still works');
      final TestGesture mouse = await tester.startGesture(
        tester.getCenter(main),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(30, 0));
      await tester.pump();
      await mouse.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(rig.graph.drag.payload, isNull, reason: 'nothing drags while stale');
      await mouse.up();
      await mouse.removePointer();
      await tester.pump();

      await hover(tester, _text('1.5.x@origin'));
      final ZsButton track = tester.widget<ZsButton>(_button('bookmark-track-4'));
      expect(track.onPressed, isNull);
      expect(track.disabledReason, strings.staleTitle);
      await hover(tester, main);
      expect(tester.widget<ZsIconButton>(_iconButton('bookmark-row-new-2')).disabledReason, strings.staleTitle);

      // A load that fails for another reason: the buttons name it.
      rig.graphSource.respond = (_) => throw const ZanshinFfiException('jj.config_error', 'broken');
      rig.graph.reload();
      await tester.pump();
      await tester.pump();
      expect(tester.widget<ZsIconButton>(_iconButton('bookmark-row-new-2')).disabledReason, strings.graphLoadFailed);
    });
  });

  for (final (String what, String name, int row) in <(String, String, int)>[
    ('shown', 'main', 2),
    ('hidden', '1.5.x@origin', 4),
  ]) {
    testWidgets('while a failed load stands a pick of a $what row changes nothing and names the reason', (
      tester,
    ) async {
      await withPanel(tester, _rows(), (rig) async {
        rig.graph.select('k2');
        rig.graphSource.respond = (_) => throw const ZanshinFfiException('jj.config_error', 'broken');
        rig.graph.reload();
        await tester.pump();
        await tester.pump();
        expect(rig.graph.error, isNotNull);
        final int requests = rig.graphSource.requests.length;
        final GraphReveal? reveal = rig.graph.reveal;
        await tester.tap(_text(name));
        await tester.pump();
        await tester.pump();
        expect(
          (rig.graph.selected, rig.graph.reveal, rig.graph.pulse.value, rig.graphSource.requests.length),
          ('k2', reveal, null, requests),
        );
        expect(rig.model.search.view, GraphShownView.defaultSearch);
        expect(tester.getSemantics(_row(row)).label, endsWith(', ${strings.graphLoadFailed}'));
      });
    });
  }

  testWidgets('a bookmark whose name a tag shares ends in the warn tag glyph with the hint; the height stays', (
    tester,
  ) async {
    await withPanel(
      tester,
      <Bookmark>[localRow('main', 'k1'), localRow('v1', 'k2'), remoteRow('v1', 'origin', 'k2')],
      tags: <Bookmark>[localRow('v1', 'k0'), remoteRow('v1', 'origin', 'k1')],
      (rig) async {
        const hint =
            'A tag is named v1 too. jj reads the name as the tag, so New change here starts on the tag’s commit, k0.';
        final Finder glyph = find.byKey(const ValueKey<String>('bookmark-row-tag-1'));
        expect(tester.widget<ZanshinIcon>(glyph).color, ZsColors.night.warn);
        expect(_tooltipOf(tester, glyph).message, hint);
        expect(tester.getSemantics(_row(1)).label, 'v1 — in sync with origin $hint');
        // The remote row's hint names the remote tag's commit.
        expect(
          _tooltipOf(tester, find.byKey(const ValueKey<String>('bookmark-row-tag-2'))).message,
          'A tag is named v1@origin too. jj reads the name as the tag, so New change here starts on the tag’s commit, '
          'k1.',
        );
        expect(find.byKey(const ValueKey<String>('bookmark-row-tag-0')), findsNothing, reason: 'no tag is named main');
        expect(tester.getSize(_tileOf('v1')).height, tester.getSize(_tileOf('main')).height);
      },
    );
  });

  testWidgets('a row, its tag hint and its rename head show the bold prefix and /n of a divergent commit', (
    tester,
  ) async {
    await withPanel(
      tester,
      <Bookmark>[localRow('v1', 'xsytzwlpqyyr', offset: 1), localRow('plain', 'ytoumxusxxoy')],
      tags: <Bookmark>[localRow('v1', 'mtvmklpoqrst', offset: 0)],
      (rig) async {
        expect(paintedMarks(tester, of: _tileOf('v1')), contains('*xs*ytzwlp*/1* · about cxsytzwlpqyyr'));
        expect(paintedMarks(tester, of: _tileOf('plain')), contains('*yt*oumxus · about cytoumxusxxoy'));
        expect(rig.model.rows.first.state, BookmarkRowState.divergent, reason: 'outside the layout too');
        final ZsTooltip hint = _tooltipOf(tester, find.byKey(const ValueKey<String>('bookmark-row-tag-0')));
        expect(hint.message, endsWith('commit, mtvmklpo/0.'));
        expect(hint.changeId, const ZsChangeId('mtvmklpoqrst', prefix: 2, offset: 0));
        expect(tester.getSemantics(_row(0)).label, contains('mtvmklpo/0'));

        final TestGesture right = await tester.startGesture(
          tester.getCenter(_text('v1')),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await right.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Rename…'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(paintedMarks(tester, of: find.byKey(const ValueKey<String>('name-sheet-on'))), <String>[
          'on *xs*ytzwlp*/1* about cxsytzwlpqyyr',
        ]);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('hover: the buttons replace the state, the height stays; local New + Delete, tracked Untrack + New, '
      'untracked Track + New', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      expect(_button('bookmark-track-4'), findsNothing, reason: 'shown only on hover or focus');
      final Finder releaseTile = _tileOf('1.5.x@origin');
      final double height = tester.getSize(releaseTile).height;
      expect(height, greaterThanOrEqualTo(40));

      await hover(tester, _text('1.5.x@origin'));
      final Size sizeOnHover = tester.getSize(releaseTile);
      expect(sizeOnHover.height, height);
      expect(
        find.descendant(
          of: releaseTile,
          matching: find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == ZsType.fsXs),
        ),
        findsNothing,
        reason: 'the buttons take the state\'s place',
      );
      expect(tester.widget<ZsButton>(_button('bookmark-track-4')).label, 'Track');
      final ZsTooltip trackTip = _tooltipOf(tester, _button('bookmark-track-4'));
      expect(trackTip.cmd, 'jj bookmark track release/1.5.x@origin');
      // What Track does, not its label again.
      expect(
        trackTip.message,
        'Makes a local bookmark of this name follow this remote one: a fetch moves it (Git: upstream tracking).',
      );
      expect(trackTip.message, isNot(contains('Track')));
      // The shown command is the one that runs: jj new on the ref's name.
      expect(_tooltipOf(tester, _iconButton('bookmark-row-new-4')).cmd, 'jj new release/1.5.x@origin');
      expect(_iconButton('bookmark-row-delete-4'), findsNothing);
      await tester.tap(_button('bookmark-track-4'));
      await tester.pump();
      // The recorder's list: each read below sees the actions run so far.
      final List<GraphAction> ran = rig.actions.ran;
      expect(ran.single, isA<GraphBookmarkTrack>());
      expect(ran.single.command, 'jj bookmark track release/1.5.x@origin');

      await hover(tester, _text('main@origin'));
      expect(tester.widget<ZsButton>(_button('bookmark-track-3')).label, 'Untrack');
      expect(_tooltipOf(tester, _iconButton('bookmark-row-new-3')).cmd, 'jj new main@origin');

      await hover(tester, _text('main'));
      expect(_button('bookmark-track-2'), findsNothing);
      expect(_tooltipOf(tester, _iconButton('bookmark-row-new-2')).cmd, 'jj new main');
      final ZsTooltip deleteTip = _tooltipOf(tester, _iconButton('bookmark-row-delete-2'));
      expect(
        (deleteTip.message, deleteTip.cmd),
        (
          'Deletes the bookmark; its commit stays (Git: delete a branch).',
          'jj bookmark delete main',
        ),
      );
      await tester.tap(_iconButton('bookmark-row-new-2'));
      await tester.pump();
      expect(
        ran.last,
        isA<GraphNew>()
            .having((a) => a.revsets, 'revsets', <String>['main'])
            .having((a) => a.revsetTarget, 'revsetTarget', 'k1'),
      );
    });
  });

  testWidgets('keyboard: a focused row shows its buttons and a focus ring; Enter and Space pick', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      // The test host has no WidgetsApp traversal shortcuts: focus the node Tab lands on directly.
      FocusNode rowOf(String name) => tester
          .widget<Focus>(
            find.ancestor(
              of: _text(name),
              matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'bookmark row'),
            ),
          )
          .focusNode!;
      final FocusNode row = rowOf('1.5.x@origin');
      expect((row.canRequestFocus, row.skipTraversal), (true, false));
      row.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_button('bookmark-track-4'), findsOneWidget, reason: 'focus shows the row actions');
      final Iterable<BoxBorder?> borders = <BoxBorder?>[
        for (final DecoratedBox box in tester.widgetList<DecoratedBox>(
          find.ancestor(of: _text('1.5.x@origin'), matching: find.byType(DecoratedBox)),
        ))
          if (box.decoration case BoxDecoration(:final border?)) border,
      ];
      expect(borders, isNotEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(rig.graphSource.requests.last.revset, 'all()');

      rowOf('main').requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(rig.graph.selected, 'k1');
    });
  });

  testWidgets('keyboard: the context-menu key or ⇧F10 opens the row menu at the row; Esc returns focus to the row', (
    tester,
  ) async {
    await withPanel(tester, _rows(), (rig) async {
      final FocusNode row = tester
          .widget<Focus>(
            find.ancestor(
              of: _text('main'),
              matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'bookmark row'),
            ),
          )
          .focusNode!;
      for (final shiftF10 in <bool>[false, true]) {
        row.requestFocus();
        await tester.pump();
        await tester.pump();
        if (shiftF10) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.f10);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Delete…'), findsOneWidget, reason: 'the same entries as a right-click');
        expect(find.text('Rename…'), findsOneWidget);
        expect(find.text('Copy name'), findsOneWidget);
        final Rect box = tester.getRect(find.ancestor(of: _text('main'), matching: find.byType(ZsMenuAnchor)).first);
        final Rect menu = tester.getRect(find.byType(ZsMenuMaterial).last);
        expect(menu.top, inInclusiveRange(box.top, box.bottom + 8), reason: 'the menu hangs at the row');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Copy name'), findsNothing);
        expect(FocusManager.instance.primaryFocus, same(row), reason: 'Esc returns focus to the row');
      }
      // Exactly Shift: ⌘⇧F10 is another shortcut.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Copy name'), findsNothing, reason: '⌘⇧F10 opens no menu');
    });
  });

  for (final (String name, List<LogicalKeyboardKey> keys) in const <(String, List<LogicalKeyboardKey>)>[
    ('the context-menu key', <LogicalKeyboardKey>[LogicalKeyboardKey.contextMenu]),
    ('⇧F10', <LogicalKeyboardKey>[LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.f10]),
  ]) {
    testWidgets('keyboard: $name still held after Esc does not open the row menu again', (tester) async {
      await withPanel(tester, _rows(), (rig) async {
        tester
            .widget<Focus>(
              find.ancestor(
                of: _text('main'),
                matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'bookmark row'),
              ),
            )
            .focusNode!
            .requestFocus();
        await tester.pump();
        for (final key in keys) {
          await tester.sendKeyDownEvent(key);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Copy name'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Copy name'), findsNothing);

        final bool handled = await tester.sendKeyRepeatEvent(keys.last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Copy name'), findsNothing, reason: 'the menu stays closed');
        expect(handled, isTrue, reason: 'the key is still the row’s');
        for (final LogicalKeyboardKey key in keys.reversed) {
          await tester.sendKeyUpEvent(key);
        }
      });
    });
  }

  testWidgets('VoiceOver: a row neither hovered nor focused offers its enabled verbs and Copy name', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final copied = <String?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map<Object?, Object?>)['text'] as String?);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await withPanel(tester, _rows(), (rig) async {
      SemanticsNode node() => tester.getSemantics(_row(2));
      Map<String, int> actions() => <String, int>{
        for (final int id in node().getSemanticsData().customSemanticsActionIds ?? const <int>[])
          CustomSemanticsAction.getAction(id)!.label!: id,
      };
      Future<void> perform(String label) async {
        node().owner!.performAction(node().id, SemanticsAction.customAction, actions()[label]);
        await tester.pump();
        await tester.pump();
      }

      expect(_button('bookmark-row-new-2'), findsNothing, reason: 'neither hovered nor focused');
      // The semantics tree orders custom actions by their ids, not by the menu's order.
      expect(actions().keys, unorderedEquals(<String>['New change here', 'Delete…', 'Rename…', 'Copy name']));
      await perform('Copy name');
      expect(copied, <String>['main']);
      // The runner stays busy with New change here: the verbs are disabled and left out.
      rig.actions.gate = Completer<void>();
      await perform('New change here');
      expect(rig.actions.ran.single.command, startsWith('jj new'));
      expect(actions().keys, <String>['Copy name']);
      rig.actions.gate!.complete();
      await tester.pump();
      await tester.pump();
    });
    handle.dispose();
  });

  testWidgets('Delete… without a tracked remote deletes at once (an untracked remote copy does not ask)', (
    tester,
  ) async {
    await withPanel(tester, _treeRows(), (rig) async {
      await hover(tester, _text('wip'));
      await tester.tap(_iconButton('bookmark-row-delete-5'));
      await tester.pump();
      expect(find.bySemanticsIdentifier('ref-delete-sheet'), findsNothing);
      expect(rig.actions.ran.single.command, 'jj bookmark delete wip');
    });
  });

  testWidgets('Delete… with a tracked remote asks; each choice runs exactly its shown commands', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await withPanel(tester, _treeRows(), (rig) async {
      Future<void> open() async {
        await hover(tester, _text('auth-flow'));
        await tester.tap(_iconButton('bookmark-row-delete-0'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> confirm() async {
        await tester.tap(find.widgetWithText(ZsButton, 'Delete'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await open();
      expect(find.text('Delete feature/auth-flow?'), findsOneWidget);
      expect(find.text('The bookmark is also on origin. Where should it go?'), findsOneWidget);
      expect(find.text('jj bookmark forget feature/auth-flow'), findsOneWidget);
      expect(find.text('jj bookmark delete feature/auth-flow'), findsOneWidget);
      expect(
        find.text('jj bookmark delete feature/auth-flow\njj git push --remote origin --bookmark feature/auth-flow'),
        findsOneWidget,
      );
      expect(find.text('Undo works. origin keeps it; it stays here as an untracked remote bookmark.'), findsOneWidget);
      // The recorder's list: each read below sees the actions run so far.
      final List<GraphAction> ran = rig.actions.ran;
      // The default is the middle choice.
      await confirm();
      final Iterable<String> onPush = ran.map((a) => a.command);
      expect(onPush, <String>['jj bookmark delete feature/auth-flow']);
      expect(rig.pushes, isEmpty);

      ran.clear();
      await open();
      await tester.tap(find.text('Only here — keep it on origin', findRichText: true));
      await tester.pump();
      await confirm();
      final Iterable<String> onlyHere = ran.map((a) => a.command);
      expect(onlyHere, <String>['jj bookmark forget feature/auth-flow']);

      ran.clear();
      await open();
      await tester.tap(find.text('Here and on origin now', findRichText: true));
      await tester.pump();
      await confirm();
      final Iterable<String> now = ran.map((a) => a.command);
      expect(now, <String>['jj bookmark delete feature/auth-flow']);
      expect(rig.pushes.single.command, 'jj git push --remote origin --bookmark feature/auth-flow');

      ran.clear();
      await open();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(ran, isEmpty);
      expect(find.bySemanticsIdentifier('ref-delete-sheet'), findsNothing);
    });
    handle.dispose();
  });

  testWidgets(
    'in the flyout (1000 px, inspector open) the row menu, the delete and rename sheets keep it open; the graph '
    'closes it',
    (
      tester,
    ) async {
      useShellWindow(tester, const Size(1000, 900));
      final rig = BookmarkRig(FakeBookmarkListSource(_rows()));
      final shell = ShellController();
      await tester.pumpWidget(
        shellHost(
          ListenableBuilder(
            listenable: rig.model,
            builder: (context, _) => FloatingShell(
              controller: shell,
              railItems: <ShellRailItem>[ListRailItem(strings, rig.model)],
              // The delete sheet's host sits in the graph slot, as in the project window; the graph takes hits as
              // GraphView does.
              graph: RefDeleteHost(
                flow: rig.deletes,
                child: const ColoredBox(color: Color(0x00000000)),
              ),
              inspector: const SizedBox.expand(),
            ),
          ),
        ),
      );
      shell.activate(bookmarksRailId);
      await tester.pumpAndSettle();
      expect(shell.flyoutOpen, isTrue, reason: 'a pin without room shows as the flyout');

      Future<void> rowMenu(String entry) async {
        final TestGesture right = await tester.startGesture(
          tester.getCenter(_text('main')),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await right.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text(entry));
      }

      // main is tracked on origin: Delete… asks in the sheet.
      await rowMenu('Delete…');
      // The row menu's exit ends (until then it takes the taps outside it), then the sheet's entrance.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Copy name'), findsNothing);
      expect(find.text('Delete main?'), findsOneWidget);
      await tester.tap(find.text('Only here — keep it on origin', findRichText: true));
      await tester.pump();
      expect(shell.flyoutOpen, isTrue, reason: 'a tap in the delete sheet is inside the flyout');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Delete main?'), findsNothing);
      expect(rig.actions.ran, isEmpty);
      expect(shell.flyoutOpen, isTrue, reason: 'Cancel in the delete sheet is inside the flyout');

      await rowMenu('Rename…');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(shell.flyoutOpen, isTrue, reason: 'a tap in the row menu is inside the flyout');
      expect(find.byType(GraphNameSheet), findsOneWidget);
      // The sheet's entrance ends.
      await tester.pump(const Duration(milliseconds: 400));
      final Finder field = find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(EditableText));
      await tester.tap(field);
      await tester.enterText(field, 'trunk');
      await tester.pump();
      await tester.tap(find.widgetWithText(ZsButton, 'Rename'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(rig.actions.ran.single.command, 'jj bookmark rename main trunk');
      expect(shell.flyoutOpen, isTrue, reason: 'a tap in the rename sheet is inside the flyout');

      // Beside the flyout, left of the inspector (at 528): the graph's own column.
      await tester.tapAt(Offset(tester.getRect(find.byType(PinnedPanel)).right + 20, 500));
      await tester.pumpAndSettle();
      expect(shell.flyoutOpen, isFalse, reason: 'a tap on the graph still closes it');
      await tester.pumpWidget(const SizedBox.shrink());
      shell.dispose();
      rig.dispose();
    },
  );

  for (final (String cause, ZanshinFfiException? loadError, String reason) in <(String, ZanshinFfiException?, String)>[
    ('busy', null, strings.bookmarksBusy),
    ('stale', staleError('stale'), strings.staleTitle),
    ('a failed load', const ZanshinFfiException('jj.config_error', 'broken'), strings.graphLoadFailed),
  ]) {
    testWidgets('a confirm that cannot run ($cause): nothing runs, a warn toast says why', (tester) async {
      for (final RefKind kind in RefKind.values) {
        await withPanel(tester, _treeRows(), kind: kind, (rig) async {
          // Another action starts, or the graph's load is refused, while a sheet is open.
          Future<int> block() async {
            if (loadError != null) {
              rig.graphSource.respond = (_) => throw loadError;
              rig.graph.reload();
            } else {
              rig.actions.gate = Completer<void>();
              unawaited(rig.graph.run(const GraphBookmarkDelete(<String>['wip'])));
            }
            await tester.pump();
            await tester.pump();
            expect(rig.graph.actionsEnabled, isFalse);
            return rig.actions.ran.length;
          }

          void expectToast() {
            final ShellToastEntry toast = rig.toasts.current!;
            expect(toast.tone, ZsToastTone.warn);
            final ZsToast toastWidget = toast.build(tester.element(find.byType(PinnedPanel)), () {});
            expect(toastWidget.message.toPlainText(), strings.toastNothingRan(reason));
          }

          await hover(tester, _text('auth-flow'));
          await tester.tap(_iconButton('${kind.name}-row-delete-0'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          final int ran = await block();
          await tester.tap(find.widgetWithText(ZsButton, 'Delete'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(rig.actions.ran, hasLength(ran), reason: '${kind.name} delete: nothing ran');
          expect(rig.deletes.pending, isNull, reason: 'the sheet closed');
          expectToast();
          rig.actions.gate?.complete();
          await tester.pump();
        });
      }

      await withPanel(tester, _treeRows(), (rig) async {
        final TestGesture right = await tester.startGesture(
          tester.getCenter(_text('main')),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await right.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Rename…'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final Finder field = find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(EditableText));
        await tester.enterText(field, 'trunk');
        await tester.pump();
        if (loadError != null) {
          rig.graphSource.respond = (_) => throw loadError;
          rig.graph.reload();
        } else {
          rig.actions.gate = Completer<void>();
          unawaited(rig.graph.run(const GraphBookmarkDelete(<String>['wip'])));
        }
        await tester.pump();
        await tester.pump();
        final int ran = rig.actions.ran.length;
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(rig.actions.ran, hasLength(ran), reason: 'rename: nothing ran');
        expect(find.byType(GraphNameSheet), findsNothing, reason: 'the sheet closed');
        final ShellToastEntry toast = rig.toasts.current!;
        final ZsToast toastWidget = toast.build(tester.element(find.byType(PinnedPanel)), () {});
        expect(toastWidget.message.toPlainText(), strings.toastNothingRan(reason));
        rig.actions.gate?.complete();
        await tester.pump();
      });
    });
  }

  testWidgets('the right-click menu: the row actions, Rename… (local bookmarks), Copy name', (tester) async {
    await withPanel(tester, _rows(), (rig) async {
      final TestGesture right = await tester.startGesture(
        tester.getCenter(_text('main')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await right.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('New change here'), findsWidgets);
      expect(find.text('Delete…'), findsOneWidget);
      expect(find.text('Rename…'), findsOneWidget);
      expect(find.text('Copy name'), findsOneWidget);
      // The row's own box, inside the tile's spacing.
      final Rect row = tester.getRect(find.ancestor(of: _text('main'), matching: find.byType(ZsMenuAnchor)).first);
      await tester.tap(find.text('Rename…'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Rename main'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-on'))).textSpan!.toPlainText(),
        'on k1 about ck1',
        reason: 'the head names the change the bookmark sits on and its subject',
      );
      // Story 11.31: a popover beside the row, nothing dimmed; measured once its entrance ended.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ZsSheet), findsNothing);
      final Rect popover = tester.getRect(
        find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(ZsMenuMaterial)),
      );
      final Rect overlay = tester.getRect(find.byType(Overlay).first);
      expect(
        popover.topLeft,
        overlay.topLeft +
            graphRefPopoverOffset(overlay: overlay.size, child: popover.size, card: row.shift(-overlay.topLeft)),
      );
      final TextEditingValue start = tester
          .widget<EditableText>(find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(EditableText)))
          .controller
          .value;
      expect(start.text, 'main', reason: 'Story 10.51: Rename… starts on the old name');
      expect(start.selection, const TextSelection(baseOffset: 0, extentOffset: 4));
      await tester.enterText(
        find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(EditableText)),
        'trunk',
      );
      await tester.pump();
      expect(find.text('jj bookmark rename main trunk'), findsOneWidget);
      // ↩ in the field: the text input's done action, as the platform sends it.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(rig.actions.ran.single.command, 'jj bookmark rename main trunk');
    });
  });

  testWidgets('a name jj quotes shows without quotes: the leaf, its tooltip and its VoiceOver label', (tester) async {
    await withPanel(tester, _quotedRows(), (rig) async {
      for (final (String leaf, String name) in const <(String, String)>[
        ('#123', 'fix/#123'),
        ('#123@origin', 'fix/#123@origin'),
        ('foo--bar@origin', 'foo--bar@origin'),
      ]) {
        expect(_text(leaf), findsOneWidget);
        expect(
          tester.widget<ZsTooltip>(find.ancestor(of: _text(leaf), matching: find.byType(ZsTooltip)).first).message,
          name,
        );
        expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(name)} — ')), findsOneWidget, reason: name);
      }
    });
  });

  testWidgets('Copy name copies the full name as one shell word that jj reads: name@remote for a remote row', (
    tester,
  ) async {
    final copied = <String?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map<Object?, Object?>)['text'] as String?);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final rows = <Bookmark>[
      ..._rows(),
      ..._quotedRows(),
      remoteRow('ümlaut', 'origin', 'k1', tracked: false, synced: false),
    ];
    await withPanel(tester, rows, (rig) async {
      for (final (String leaf, String text, Matcher rename) in <(String, String, Matcher)>[
        ('1.5.x@origin', 'release/1.5.x@origin', findsNothing),
        ('foo--bar@origin', 'foo--bar@origin', findsNothing),
        ('#123@origin', ''''"fix/#123"@origin\'''', findsNothing),
        ('#123', ''''"fix/#123"\'''', findsOneWidget),
        ('ümlaut@origin', "'ümlaut@origin'", findsNothing),
      ]) {
        final TestGesture right = await tester.startGesture(
          tester.getCenter(_text(leaf)),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await right.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Rename…'), rename, reason: '$leaf: only a local row has a rename');
        await tester.tap(find.text('Copy name'));
        await tester.pump();
        // The row's blink, then the menu's exit.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(copied.last, text);
      }
    });
  });

  testWidgets('Story 10.44: a tag leaf does not drag; its Delete runs the tag commands', (tester) async {
    await withPanel(
      tester,
      <Bookmark>[
        localRow('v1.5.0', 'k1'),
        remoteRow('v1.5.0', 'origin', 'k1'),
        remoteRow('v1.5.0', 'upstream', 'k1'),
        localRow('v1.4', 'k2'),
        remoteRow('nightly', 'origin', 'k0', tracked: false, synced: false),
      ],
      kind: RefKind.tag,
      (rig) async {
        expect(_stateOf(tester, 'v1.4'), '', reason: 'a local-only tag shows no state');
        expect(_stateOf(tester, 'nightly@origin'), '', reason: 'an untracked remote tag shows no mark');
        final TestGesture mouse = await tester.startGesture(
          tester.getCenter(_text('v1.5.0')),
          kind: PointerDeviceKind.mouse,
        );
        await mouse.moveBy(const Offset(30, 0));
        await tester.pump();
        await mouse.moveBy(const Offset(30, 0));
        await tester.pump();
        expect(rig.graph.drag.payload, isNull, reason: 'tags never drag');
        await mouse.up();
        await mouse.removePointer();
        await tester.pump();

        await hover(tester, _text('v1.5.0@origin'));
        expect(tester.widget<ZsButton>(_button('tag-track-1')).label, 'Untrack');
        final ZsTooltip untrackTip = _tooltipOf(tester, _button('tag-track-1'));
        expect(
          (untrackTip.message, untrackTip.cmd),
          (
            'Stops keeping your local tag in step with this remote one; both stay where they are.',
            'jj tag untrack v1.5.0@origin',
          ),
        );
        await hover(tester, _text('nightly@origin'));
        expect(tester.widget<ZsButton>(_button('tag-track-4')).label, 'Track');
        final ZsTooltip trackTip = _tooltipOf(tester, _button('tag-track-4'));
        expect(
          (trackTip.message, trackTip.cmd),
          (
            'Makes a local tag of this name follow this remote one: a fetch moves it.',
            'jj tag track nightly@origin',
          ),
        );

        await hover(tester, _text('v1.5.0'));
        final ZsTooltip deleteTip = _tooltipOf(tester, _iconButton('tag-row-delete-0'));
        expect((deleteTip.message, deleteTip.cmd), ('Deletes the tag; its commit stays.', 'jj tag delete v1.5.0'));
        await tester.tap(_iconButton('tag-row-delete-0'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('The tag is also on origin, upstream. Where should it go?'), findsOneWidget);
        await tester.tap(find.text('Only here — keep it on origin, upstream', findRichText: true));
        await tester.pump();
        await tester.tap(find.widgetWithText(ZsButton, 'Delete'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(rig.actions.ran.map((a) => a.command), <String>[
          'jj tag untrack v1.5.0@origin',
          'jj tag untrack v1.5.0@upstream',
          'jj tag delete v1.5.0',
        ]);
      },
    );
  });

  testWidgets('inactive window: no hover paint', (tester) async {
    await withPanel(tester, _rows(), appearance: const ZsAppearance(inactive: true), (rig) async {
      await hover(tester, _text('main'));
      final Iterable<Color?> painted = <Color?>[
        for (final DecoratedBox box in tester.widgetList<DecoratedBox>(
          find.ancestor(of: _text('main'), matching: find.byType(DecoratedBox)),
        ))
          if (box.decoration case BoxDecoration(:final color)) color,
      ];
      expect(painted, isNot(contains(ZsColors.night.flHover)));
    });
  });

  // Last in the file: the app's fonts, which its line counts need, stay loaded.
  group("a failed read's note in the narrowest panel", () {
    /// Pumps the [kind] panel `panelWMin` wide, lets the next read fail with [error], and runs [body].
    Future<void> withFailure(
      WidgetTester tester,
      String error,
      VoidCallback body, {
      RefKind kind = RefKind.bookmark,
    }) async {
      await loadAppFonts(tester);
      final SemanticsHandle handle = tester.ensureSemantics();
      await withPanel(tester, _rows(), kind: kind, width: ZsMetrics.standard.panelWMin, (rig) async {
        rig.source.error = ZanshinFfiException('jj.config_error', error);
        rig.graphSource.respond = (request) => bookmarkLayout(request, op: 'op2');
        rig.graph.reload();
        await tester.pump();
        await tester.pump();
        // A cut note gets its tooltip after the frame that cut it.
        await tester.pump();
        body();
      });
      handle.dispose();
    }

    /// How many lines the note [text] shows, and whether it is cut.
    (int, bool) linesOf(WidgetTester tester, String text) {
      final RenderParagraph note = tester.renderObject(_text(text));
      final double line = note.getFullHeightForCaret(const TextPosition(offset: 0));
      return ((note.size.height / line).round(), note.didExceedMaxLines);
    }

    /// The tooltips over the note [text].
    Iterable<(String, bool)> tooltipsOf(WidgetTester tester, String text) => tester
        .widgetList<ZsTooltip>(find.ancestor(of: _text(text), matching: find.byType(ZsTooltip)))
        .map((tip) => (tip.message, tip.mono));

    for (final (RefKind kind, String lead) in <(RefKind, String)>[
      (RefKind.bookmark, 'The bookmarks could not be read: '),
      (RefKind.tag, 'The tags could not be read: '),
    ]) {
      testWidgets(
        "${kind.name}s: only the reason below jj's diagram; the whole text is the mono tooltip, its words are "
        "VoiceOver's",
        (tester) async {
          await withFailure(tester, wideJjError, kind: kind, () {
            const reason = 'Function `nope` is unknown.';
            expect(_text(reason), findsOneWidget);
            expect(linesOf(tester, reason), (1, false));
            expect(tooltipsOf(tester, reason), <(String, bool)>[('$lead$wideJjError', true)]);
            expect(tester.getSemantics(_text(reason)).label, '$lead$wideJjErrorSpoken');
          });
        },
      );
    }

    testWidgets('a reason too long for three lines shows its start on three', (tester) async {
      final String tokens = List<String>.generate(40, (i) => '`token$i`').join(', ');
      await withFailure(tester, 'Syntax error\n  |\n1 | x(\n  |   ^---\n  |\n  = expected $tokens', () {
        final reason = 'Expected $tokens.';
        expect(_text(reason), findsOneWidget);
        expect(linesOf(tester, reason), (3, true));
      });
    });

    for (final (String what, String error, (int, bool) lines) in <(String, String, (int, bool))>[
      ('that fits on one line stays as it is', 'io', (1, false)),
      ('on two lines shows whole', 'Cannot access /Users/me/zanshin', (2, false)),
      ('cut after three lines is whole in the tooltip', 'Cannot access /${'projects/' * 30}.jj', (3, true)),
    ]) {
      testWidgets('a text without a diagram $what', (tester) async {
        final text = 'The bookmarks could not be read: $error';
        await withFailure(tester, error, () {
          expect(linesOf(tester, text), lines);
          expect(tester.getSemantics(_text(text)).label, text);
          expect(tooltipsOf(tester, text), <(String, bool)>[if (lines.$2) (text, false)]);
        });
      });
    }
  });
}

List<Bookmark> _rows({int extra = 0}) => <Bookmark>[
  localRow('feat', 'k2', synced: false),
  remoteRow(
    'feat',
    'origin',
    'k2',
    synced: false,
    ahead: const RefDistance(lower: 0, upper: 0),
    behind: const RefDistance(lower: 1, upper: 1),
  ),
  localRow('main', 'k1'),
  remoteRow('main', 'git', 'k1'),
  remoteRow('main', 'origin', 'k1'),
  remoteRow('release/1.5.x', 'origin', 'hid', tracked: false, synced: false),
  for (var i = 0; i < extra; i++) localRow('topic-$i', 'k0'),
];

/// Names jj quotes: one as an argument (`fix/#123`), one only in its own output (`foo--bar`).
List<Bookmark> _quotedRows() => <Bookmark>[
  localRow('fix/#123', 'k1'),
  remoteRow('fix/#123', 'origin', 'k1', tracked: false, synced: false),
  remoteRow('foo--bar', 'origin', 'k1', tracked: false, synced: false),
];

/// The I/O matrix's tree: two folders, a local row on top level and a remote row in a folder.
List<Bookmark> _treeRows() => <Bookmark>[
  localRow('feature/auth-flow', 'k2'),
  remoteRow('feature/auth-flow', 'origin', 'k2'),
  localRow('main', 'k1'),
  localRow('onboarding/step-1', 'k0'),
  remoteRow('onboarding/step-2', 'origin', 'k0', tracked: false, synced: false),
  localRow('wip', 'k0'),
  remoteRow('wip', 'origin', 'k0', tracked: false, synced: false),
];

Finder _button(String identifier) => find.byWidgetPredicate((w) => w is ZsButton && w.identifier == identifier);

Finder _iconButton(String identifier) => find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == identifier);

Finder _row(int index, {String kind = 'bookmark'}) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.identifier == '$kind-row-$index');

Finder _text(String text) => find.text(text, findRichText: true);

/// The `Text.rich` whose plain text is [text].
Text _textOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.ancestor(of: _text(text), matching: find.byType(Text)).first);

double _opacityOf(WidgetTester tester, String text) =>
    tester.widget<Opacity>(find.ancestor(of: _text(text), matching: find.byType(Opacity)).first).opacity;

/// The state mark of the row showing [text] (`--fs-xs` mono).
String? _stateOf(WidgetTester tester, String text) => tester
    .widget<Text>(
      find.descendant(
        of: _tileOf(text),
        matching: find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == ZsType.fsXs),
      ),
    )
    .data;

/// The leaf of [text]'s box: the row's decoration.
Finder _tileOf(String text) => find.ancestor(of: _text(text), matching: find.byType(DecoratedBox)).first;

ZsTooltip _tooltipOf(WidgetTester tester, Finder button) =>
    tester.widget<ZsTooltip>(find.ancestor(of: button, matching: find.byType(ZsTooltip)).first);
