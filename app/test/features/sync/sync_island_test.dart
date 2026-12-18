// SPDX-License-Identifier: MIT

// The remote check as the user meets it: the island's Reload and Fetch, the toasts and the badge over a scripted port.

import 'dart:async';

import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart';
import 'package:zanshin/src/features/bookmarks/ref_links.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLoad;
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart' show PushSheetPhase;
import 'package:zanshin/src/features/sync/remote_sync.dart' show PushMode, PushRequest;
import 'package:zanshin/src/features/sync/sync_island.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/fake_graph_search_source.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart' show spokenIn;
import '../../helpers/notification_rows.dart';
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/toast_lines.dart';

const RemotePollSetting _five = RemotePollSetting.fiveMinutes;
const RemotePollSetting _off = RemotePollSetting.off;

/// git's words when the login was refused.
const _denied =
    'git@example.com: Permission denied (publickey).\n'
    'fatal: Could not read from remote repository.\n'
    '\n'
    'Please make sure you have the correct access rights\n'
    'and the repository exists.';

const _asking = 'Asking the remotes what changed there. Click to stop.';

/// The island and the toasts of one project over a scripted port and graph.
class _Rig {
  _Rig._(this.tester, RemotePollSetting poll, ProjectRefresh? refresh, {required this.list})
    : poll = ValueNotifier(poll) {
    graph.init(source);
    _refresh = refresh;
  }

  final WidgetTester tester;

  /// Whether the notifications list shows beside the toasts.
  final bool list;
  final ticks = ValueNotifier<int>(0);
  final sync = FakeRemoteSync();
  final source = ScriptedGraphSource(respond: bookmarkLayout);
  final graph = GraphViewModel();
  final toasts = ShellToasts();

  /// The project's setting; the session notifies on every change of the project, this one's or not.
  final ValueNotifier<RemotePollSetting> poll;
  final sessionChanged = ValueNotifier<int>(0);
  final leaving = ValueNotifier<int>(0);
  late final ProjectRefresh? _refresh;
  late final SyncModel model;

  /// The project's bookmarks and tags, where the names in the list lead.
  final bookmarks = FakeBookmarkListSource(const <Bookmark>[]);
  final tags = FakeBookmarkListSource(const <Bookmark>[]);
  late final _search = GraphSearchController(
    model: graph,
    source: FakeGraphSearchSource(),
    store: MemoryGraphSearchStore(),
  );
  late final _bookmarkList = ListModel.bookmark(bookmarks, search: _search);
  late final _tagList = ListModel.tag(tags, search: _search);
  late final _links = RefLinks(bookmarks: _bookmarkList, tags: _tagList);
  var _closed = false;

  /// The names in the list that are links.
  List<String?> get links => <String?>[
    for (final ZsControlCore link in tester.widgetList<ZsControlCore>(_linkFinder)) link.semantics.label,
  ];

  Object? get badge => button('sync-fetch').badge;

  /// The toasts on screen.
  List<(ZsToastTone, String)> get said => <(ZsToastTone, String)>[
    for (final ZsToast toast in tester.widgetList<ZsToast>(find.byType(ZsToast)))
      (toast.tone, toast.message.toPlainText()),
  ];

  /// The text of each row in the notifications list, top to bottom.
  List<String> get rows => notificationTexts(tester).map(drawnText).toList();

  /// What the one toast draws, its tooltip, and the text of its row in the notifications list.
  ({String toast, String? tooltip, String row}) get told => (
    toast: toastDrawnLines(tester),
    tooltip: tester.widget<ZsToast>(find.byType(ZsToast)).tooltip,
    row: rows.single,
  );

  /// How many lines the first row's text, one without names, is cut to; null while it shows all.
  int? get rowLines => notificationTexts(tester).first.single.maxLines;

  Finder get _linkFinder =>
      find.byWidgetPredicate((widget) => widget is ZsControlCore && (widget.identifier ?? '').contains('-link-'));

  /// The style of the piece of the first row's text that holds [piece].
  TextStyle? styleOf(String piece) {
    TextStyle? found;
    for (final Text text in notificationTexts(tester).first) {
      text.textSpan?.visitChildren((span) {
        if (span is TextSpan && (span.text ?? '').contains(piece)) {
          found = text.style?.merge(span.style) ?? span.style;
          return false;
        }
        return true;
      });
    }
    return found;
  }

  ZsIconButton button(String id) =>
      tester.widget<ZsIconButton>(find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == id));

  /// What the button [id] is called and its tooltip, as VoiceOver gets them.
  (String, String) heard(String id) {
    final SemanticsNode node = tester.getSemantics(find.bySemanticsIdentifier(id));
    return (node.label, node.tooltip);
  }

  /// The calls that asked [remote].
  int asked(String remote) => sync.log.where((call) => call == 'changes $remote').length;

  /// Lets every answer that is due arrive and shows it.
  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  Future<void> click(String id) async {
    await tester.tap(find.bySemanticsIdentifier(id));
    await settle();
  }

  /// Clicks the link [name] in the list and returns the change the graph then selects.
  Future<String?> follow(String name) async {
    await tester.tap(_linkFinder.at(links.indexOf(name)));
    await settle();
    return graph.selected;
  }

  /// Pushes without the Push window; jj answers [result].
  Future<void> push(GitPushResult result) async {
    sync.pushAnswer = (_) => result;
    expect(await model.pushNow(const PushRequest()), isTrue);
    await settle();
  }

  /// Fetches; jj refuses with [error]. The toast has faded in then, so its buttons can be found.
  Future<void> failFetch(ZanshinFfiException error) async {
    sync.fetchAnswer = () => throw error;
    await click('sync-fetch');
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Pushes without the Push window, as after a delete; jj answers [failure].
  Future<void> failPush(PushFailure failure) async {
    sync.pushAnswer = (_) => pushResult(const <String, List<PushRef>>{}, failure: failure);
    expect(await model.pushNow(const PushRequest()), isFalse);
    await settle();
  }

  /// Sends the toasts away.
  Future<void> clear() async {
    toasts.shown.toList().forEach(toasts.hide);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(said, isEmpty);
  }

  /// The project closes: its objects go, its messages stay.
  Future<void> closeProject() async {
    if (_closed) {
      return;
    }
    _closed = true;
    await tester.pumpWidget(const SizedBox());
    toasts.leave();
    _bookmarkList.dispose();
    _tagList.dispose();
    _search.dispose();
    model.dispose();
    graph.dispose();
  }

  /// The notifications list alone, as it shows once the project closed.
  Future<void> showList() async {
    await tester.pumpWidget(shellHost(_list()));
    await settle();
  }

  Widget _list() => SizedBox(
    width: 320,
    height: 600,
    child: NotificationsRailItem(AppLocalizationsEn(), toasts, now: ticks, links: _closed ? null : _links).panel,
  );

  Future<void> _start() async {
    model = SyncModel(
      sync: sync,
      graph: graph,
      toasts: toasts,
      pollSetting: () => poll.value,
      pollChanged: Listenable.merge(<Listenable>[poll, sessionChanged]),
      changeTarget: () => const (shown: ZsChangeId('@'), rev: '@'),
      refresh: _refresh,
      leaving: leaving,
    );
    await tester.pumpWidget(
      shellHost(
        Column(
          children: <Widget>[
            SyncIsland(onReload: () => unawaited(model.reload()), sync: model),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(width: 720, height: 600, child: ShellToastView(toasts: toasts)),
                if (list) _list(),
              ],
            ),
          ],
        ),
      ),
    );
    await settle();
  }

  Future<void> _dispose() async {
    await closeProject();
    // The list shown after the close goes before its toasts.
    await tester.pumpWidget(const SizedBox());
    toasts.dispose();
    ticks.dispose();
    poll.dispose();
    sessionChanged.dispose();
    leaving.dispose();
  }
}

typedef _IslandTestBody = Future<void> Function(WidgetTester tester, _Rig rig);

void main() {
  setUpIconRegistry();

  group('Reload asks the remotes', () {
    for (final (int bookmarks, int tags, String text) in <(int, int, String)>[
      (4, 0, '4 bookmarks changed on origin'),
      (0, 2, '2 tags changed on origin'),
      (4, 2, '4 bookmarks and 2 tags changed on origin'),
      (1, 1, '1 bookmark and 1 tag changed on origin'),
      (1, 0, '1 bookmark changed on origin'),
      (0, 1, '1 tag changed on origin'),
    ]) {
      _islandTest(
        '$text: the toast says it and the badge counts the bookmarks, also while the automatic check is Off',
        (
          tester,
          rig,
        ) async {
          expect(rig.badge, isNull);
          expect(rig.sync.log, isEmpty);
          rig.sync.changes['origin'] = _changes(bookmarks: bookmarks, tags: tags);
          await rig.click('graph.reload');
          expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, text)]);
          expect(rig.badge, bookmarks == 0 ? null : bookmarks);
          expect(rig.sync.log, <String>['changes origin'], reason: 'nothing is downloaded');

          rig.sessionChanged.value++;
          await tester.pump();
          expect(rig.badge, bookmarks == 0 ? null : bookmarks, reason: 'Off did not change');
        },
      );
    }

    _islandTest('the local result stands before the remotes, in their order', configure: _twoRemotes, (
      tester,
      rig,
    ) async {
      rig.sync.changes
        ..['upstream'] = _changes(tags: 2)
        ..['origin'] = _changes(bookmarks: 4);
      rig.source.respond = (request) => bookmarkLayout(request, op: 'op2');
      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[
        (
          ZsToastTone.success,
          'The graph is at a new operation · 4 bookmarks changed on origin · 2 tags changed on upstream',
        ),
      ]);
    });

    _islandTest('a message wider than the toast shows whole, on several lines', (tester, rig) async {
      final remotes = <String>[for (var i = 0; i < 6; i++) 'a-remote-with-a-long-name-$i'];
      rig.sync
        ..fetchRemoteNames = remotes
        ..names = remotes;
      for (final remote in remotes) {
        rig.sync.changes[remote] = _changes(bookmarks: 4, tags: 2);
      }
      await rig.click('graph.reload');
      expect(rig.said.single.$2, endsWith('4 bookmarks and 2 tags changed on ${remotes.last}'));
      expect(toastParagraph(tester).size.width, lessThan(720));
      expectToastLinesPainted(tester);
    });

    _islandTest('the local result is the one the reads found, not what came while the check waited', (
      tester,
      rig,
    ) async {
      rig.sync.changesGate = Completer<void>();
      await rig.click('graph.reload');
      rig.source
        ..respond = ((request) => bookmarkLayout(request, op: 'op2'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await rig.settle();
      expect(rig.graph.layout?.operationId, 'op2');
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Up to date')]);
    });

    _islandTest('"Up to date" shows only once every remote answered without a change', configure: _twoRemotes, (
      tester,
      rig,
    ) async {
      rig.sync.changesGate = Completer<void>();
      await rig.click('graph.reload');
      expect(rig.said, isEmpty);
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Up to date')]);
      expect(rig.sync.log, <String>['changes origin', 'changes upstream']);
    });

    _islandTest(
      'a project without a remote is up to date',
      configure: (sync) => sync
        ..fetchRemoteNames = <String>[]
        ..pushRemoteNames = <String>[]
        ..names = <String>[],
      (tester, rig) async {
        await rig.click('graph.reload');
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Up to date')]);
      },
    );

    _islandTest(
      "a remote that refuses: a warning with git's reason beside what the other answered; it keeps its number",
      poll: _five,
      configure: (sync) {
        _twoRemotes(sync);
        sync.changes
          ..['origin'] = _changes(bookmarks: 1)
          ..['upstream'] = _changes(bookmarks: 2);
      },
      (tester, rig) async {
        expect(rig.badge, 3);
        rig.sync
          ..changes['origin'] = _changes(bookmarks: 4)
          ..changesErrors['upstream'] = gitRefusal('$_denied\n');
        await rig.click('graph.reload');
        const text = '4 bookmarks changed on origin · Could not check upstream: $_denied';
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, text)]);
        expectToastLinesPainted(tester);
        expect(tester.widget<ZsToast>(find.byType(ZsToast)).tooltip, text);
        // It names refs, so it is a result: a later Reload keeps it.
        expect((rig.toasts.current?.warned, rig.toasts.current?.kind), (true, null));
        expect(rig.badge, 6);

        // Both refuse: each on a line of its own; a warning without names has the kind that a later one replaces.
        rig.sync.changesErrors['origin'] = gitRefusal('fatal: no route to host\n');
        await rig.click('graph.reload');
        await tester.pump(const Duration(milliseconds: 400));
        const both = 'Could not check origin: fatal: no route to host\nCould not check upstream: $_denied';
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, text), (ZsToastTone.warn, both)]);
        expect((rig.toasts.current?.warned, rig.toasts.current?.kind), (true, ShellToastKind.syncReloadReadFailed));
        expect(rig.badge, 6);
      },
    );

    _islandTest('a git that says nothing still gives a reason', (tester, rig) async {
      rig.sync.changesErrors['origin'] = gitRefusal('');
      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.warn, 'Could not check origin: External git program failed:'),
      ]);
    });

    for (final (String what, ZanshinFfiException error, String reason) in <(String, ZanshinFfiException, String)>[
      (
        "a refusal of jj's keeps its first line and its hint",
        const ZanshinFfiException.withReport(
          'jj.config_error',
          'Invalid type or value for remotes.origin.fetch-bookmarks\nCaused by: expected a string',
          precondition: null,
          warnings: <ZanshinWarning>[],
          hints: <String>['Check the config file.'],
        ),
        'Invalid type or value for remotes.origin.fetch-bookmarks\nCaused by: expected a string\nCheck the config file.',
      ),
      (
        'a single line',
        gitRefusal("fatal: unable to access 'https://example.com/a.git/': Could not resolve host: example.com\n"),
        "fatal: unable to access 'https://example.com/a.git/': Could not resolve host: example.com",
      ),
    ]) {
      _islandTest('the tooltip has the whole reason: $what', (tester, rig) async {
        rig.sync.changesErrors['origin'] = error;
        await rig.click('graph.reload');
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, 'Could not check origin: $reason')]);
        expect(tester.widget<ZsToast>(find.byType(ZsToast)).tooltip, 'Could not check origin: $reason');
      });
    }

    _islandTest(
      'a remote added since the last read is asked; one no longer fetched is not',
      configure: _twoRemotes,
      (tester, rig) async {
        rig.sync
          ..fetchRemoteNames = <String>['fork', 'origin']
          ..names = <String>['fork', 'origin', 'upstream']
          ..changes['fork'] = _changes(bookmarks: 1);
        await rig.click('graph.reload');
        expect(rig.sync.log, <String>['changes fork', 'changes origin']);
        expect(rig.said, <(ZsToastTone, String)>[
          (ZsToastTone.success, 'The remotes changed · 1 bookmark changed on fork'),
        ]);
      },
    );
  });

  group('a failed local read', () {
    _islandTest('keeps its warning before what the remotes answered', refresh: () async => false, (tester, rig) async {
      rig.sync.changes['origin'] = _changes(bookmarks: 4);
      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.warn, 'Reload could not read the project’s state · 4 bookmarks changed on origin'),
      ]);
    });

    _islandTest('a graph that ends in an error shows only what the remotes answered, never "Up to date"', (
      tester,
      rig,
    ) async {
      rig.source.respond = (_) => throw const ZanshinFfiException('jj.demo', 'broken');
      await rig.click('graph.reload');
      expect(rig.graph.error, isNotNull);
      expect(rig.said, isEmpty);
      expect(rig.asked('origin'), 1);

      rig.sync.changes['origin'] = _changes(bookmarks: 4);
      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, '4 bookmarks changed on origin')]);
    });

    _islandTest('unreadable fetch remotes: none is asked', (tester, rig) async {
      rig.sync.fetchRemotesError = const ZanshinFfiException('jj.config_error', 'wrong type');
      await rig.click('graph.reload');
      expect(rig.sync.log, isEmpty);
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, 'Reload could not read the remotes')]);
    });

    for (final (String what, ValueSetter<FakeRemoteSync> refuse) in <(String, ValueSetter<FakeRemoteSync>)>[
      ('default push remotes', (sync) => sync.pushRemotesError = const ZanshinFfiException('jj.config_error', 'bad')),
      ('remote names', (sync) => sync.namesError = const ZanshinFfiException('jj.config_error', 'bad')),
    ]) {
      _islandTest('unreadable $what: the fetch remotes are asked all the same', (tester, rig) async {
        refuse(rig.sync);
        rig.sync.changes['origin'] = _changes(bookmarks: 4);
        await rig.click('graph.reload');
        expect(rig.said, <(ZsToastTone, String)>[
          (ZsToastTone.warn, 'Reload could not read the remotes · 4 bookmarks changed on origin'),
        ]);
        expect(rig.badge, 4);
      });
    }

    _islandTest('a stale working copy: none is asked; once Reload finds it repaired, they are', (tester, rig) async {
      rig.source
        ..respond = ((_) => throw staleError('stale'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      // jj refuses the default remotes too: it snapshots before it reads them.
      rig.sync
        ..fetchRemotesError = staleError('stale')
        ..pushRemotesError = staleError('stale');
      await rig.settle();
      expect(rig.model.stale, isTrue);
      await rig.click('graph.reload');
      expect(rig.sync.log, isEmpty);
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, 'Reload could not read the remotes')]);

      await rig.clear();
      rig.source.hold = true;
      rig.sync
        ..fetchRemotesError = null
        ..pushRemotesError = null
        ..changes['origin'] = _changes(bookmarks: 4);
      await rig.click('graph.reload');
      expect(rig.sync.log, isEmpty, reason: 'only the graph tells that it was repaired');
      rig.source.held.single.complete(GraphLoad(bookmarkLayout(rig.source.requests.last)));
      await rig.settle();
      expect(rig.said.single.$2, endsWith('4 bookmarks changed on origin'));
      expect(rig.badge, 4);
    });
  });

  group('stopping', () {
    for (final (String how, Future<void> Function(WidgetTester, String) press)
        in <(String, Future<void> Function(WidgetTester, String))>[
          ('a click', (tester, id) => tester.tap(find.bySemanticsIdentifier(id))),
          (
            'Space',
            (tester, id) async {
              tester
                  .widget<FocusableActionDetector>(
                    find.descendant(
                      of: find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == id),
                      matching: find.byType(FocusableActionDetector),
                    ),
                  )
                  .focusNode!
                  .requestFocus();
              await tester.pump();
              await tester.sendKeyEvent(LogicalKeyboardKey.space);
            },
          ),
          (
            'VoiceOver',
            (tester, id) async => tester.semantics.tap(
              find.semantics.byLabel(tester.getSemantics(find.bySemanticsIdentifier(id)).label),
            ),
          ),
        ]) {
      _islandTest('$how on Reload while it waits for the remotes stops the check without a warning', (
        tester,
        rig,
      ) async {
        final (String, String) idle = rig.heard('graph.reload');
        expect(idle, (
          'Reload',
          'Reads the project and the graph again and asks the remotes what changed there. Downloads nothing.',
        ));
        ZsTooltip tooltip() => tester.widget<ZsTooltip>(
          find.ancestor(of: find.byWidget(rig.button('graph.reload')), matching: find.byType(ZsTooltip)).first,
        );
        expect(tooltip().shortcut, '⌘R');
        rig.sync.changesGate = Completer<void>();
        await rig.click('graph.reload');
        expect(rig.button('graph.reload').busy, isTrue);
        expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
        expect(tooltip().shortcut, isNull, reason: '⌘R does not stop it');

        await press(tester, 'graph.reload');
        await rig.settle();
        expect(rig.sync.log, <String>['changes origin', 'cancel changes origin']);
        expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (false, idle));
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Stopped checking the remotes')]);
      });

      _islandTest('$how on Fetch while it fetches stops it without an error', (tester, rig) async {
        final (String, String) idle = rig.heard('sync-fetch');
        rig.sync.fetchGate = Completer<void>();
        await rig.click('sync-fetch');
        expect(rig.heard('sync-fetch'), ('Stop the fetch', 'Fetching…\nClick to stop.\njj git fetch'));
        rig.sync.emitProgress(const ProgressEvent(1, 'fetch', 0.4, ''));
        await rig.settle();
        expect(rig.heard('sync-fetch'), ('Stop the fetch', 'Fetching… 40%\nClick to stop.\njj git fetch'));

        await press(tester, 'sync-fetch');
        await rig.settle();
        expect(rig.sync.log, <String>['fetch', 'cancel fetch']);
        expect((rig.button('sync-fetch').busy, rig.heard('sync-fetch')), (false, idle));
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Fetch stopped')]);
        expect(rig.toasts.current?.counts, isFalse);
      });

      _islandTest('$how on Push while a push without the window runs stops it; a neutral toast says what it reached', (
        tester,
        rig,
      ) async {
        final (String, String) idle = rig.heard('sync-push');
        rig.sync
          ..pushGate = Completer<void>()
          ..pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('old')],
          });
        unawaited(
          rig.model.pushNow(
            const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['old']),
          ),
        );
        await rig.settle();
        expect(rig.button('sync-push').busy, isTrue);
        expect(rig.heard('sync-push'), ('Stop the push', 'Pushing…\nClick to stop.\njj git push'));

        await press(tester, 'sync-push');
        await rig.settle();
        expect(rig.sync.log, <String>[
          'jj git push --remote origin --bookmark old',
          'cancel jj git push --remote origin --bookmark old',
        ]);
        expect((rig.button('sync-push').busy, rig.heard('sync-push')), (false, idle));
        expect(rig.model.pushSheet, isNull, reason: 'a press while it pushes does not open the Push window');
        expect(rig.said, <(ZsToastTone, String)>[
          (
            ZsToastTone.success,
            'Push stopped. origin may already have taken some bookmarks or tags; jj recorded none of them. A '
                'Fetch shows what origin has.',
          ),
        ]);
      });
    }

    _islandTest('a stopped Reload keeps the local result and what a remote answered, and drops a failure before it', (
      tester,
      rig,
    ) async {
      rig.sync
        ..fetchRemoteNames = <String>['fork', 'origin', 'upstream']
        ..names = <String>['fork', 'origin', 'upstream']
        ..changes['fork'] = _changes(bookmarks: 1)
        ..changesErrors['origin'] = gitRefusal(_denied)
        ..changesGates['upstream'] = Completer<void>();
      await rig.click('graph.reload');
      await rig.click('graph.reload');
      expect(rig.sync.log.last, 'cancel changes upstream');
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.success, 'The remotes changed · 1 bookmark changed on fork · Stopped checking the remotes'),
      ]);
      expect(rig.toasts.current?.counts, isFalse);
    });

    _islandTest('a stop asks no further remote, also when the cancel came too late', configure: _twoRemotes, (
      tester,
      rig,
    ) async {
      rig.sync
        ..cancelTooLate = true
        ..changesGate = Completer<void>();
      await rig.click('graph.reload');
      await rig.click('graph.reload');
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.asked('upstream'), 0);
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Stopped checking the remotes')]);
    });

    _islandTest('a stop that came too late for the last remote shows its answer', (tester, rig) async {
      rig.sync
        ..cancelTooLate = true
        ..changes['origin'] = _changes(bookmarks: 4)
        ..changesGate = Completer<void>();
      await rig.click('graph.reload');
      await rig.click('graph.reload');
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, '4 bookmarks changed on origin')]);
    });

    _islandTest('a Reload that joined the check in the background: a stop ends it, and nothing is asked again', (
      tester,
      rig,
    ) async {
      rig.poll.value = _five;
      rig.sync.changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.settle();
      await rig.click('graph.reload');
      await rig.click('graph.reload');
      expect(rig.sync.log, <String>['changes origin', 'cancel changes origin']);
      expect(rig.button('graph.reload').busy, isFalse);
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Stopped checking the remotes')]);
    });

    _islandTest('a stopped Reload lets the Fetch that waits behind its check run', (tester, rig) async {
      rig.sync.changesGate = Completer<void>();
      await rig.click('graph.reload');
      await rig.click('sync-fetch');
      await rig.click('graph.reload');
      expect(rig.sync.log, <String>['changes origin', 'fetch', 'cancel changes origin']);
      expect(
        rig.said.map((toast) => toast.$2),
        unorderedEquals(<String>['Stopped checking the remotes', 'Nothing changed.']),
      );
    });

    _islandTest('with the Push window open Reload can be stopped too; the window reads the remotes after the check', (
      tester,
      rig,
    ) async {
      rig.model.openPush();
      await rig.settle();
      rig.sync
        ..log.clear()
        ..names = <String>['origin', 'fork']
        ..changesGate = Completer<void>();
      await rig.click('graph.reload');
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
      expect(rig.sync.log, <String>['changes origin'], reason: "a dry run would hold up Reload's own reads");

      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.success, 'The remotes changed · Stopped checking the remotes'),
      ]);
      expect(rig.model.pushSheet!.remoteNames, <String>['origin', 'fork']);
    });

    _islandTest(
      'with the graph at a new operation the Push window plans beside the check; Reload can be stopped once '
      'its own reads are done',
      poll: _five,
      (tester, rig) async {
        rig.model.openPush();
        await rig.settle();
        rig.source.hold = true;
        rig.sync
          ..changesGate = Completer<void>()
          ..fetchRemotesGate = Completer<void>();
        unawaited(rig.model.poll());
        await rig.click('graph.reload');
        expect(rig.heard('graph.reload').$1, 'Reload');
        // The graph lands before Reload's other reads are done.
        final int plans = rig.sync.log.length;
        rig.source.held.single.complete(GraphLoad(bookmarkLayout(rig.source.requests.last, op: 'op2')));
        await rig.settle();
        expect(rig.sync.log.skip(plans), contains('jj git push --dry-run'));
        expect(rig.model.pushSheet!.phase, PushSheetPhase.ready);
        expect(rig.heard('graph.reload').$1, 'Reload');
        rig.sync.fetchRemotesGate!.complete();
        await rig.settle();
        expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));

        await rig.click('graph.reload');
        expect(rig.said, <(ZsToastTone, String)>[
          (ZsToastTone.success, 'The graph is at a new operation · Stopped checking the remotes'),
        ]);
      },
    );

    _islandTest("Reload offers no stop while its reads wait for the Push window's dry runs beside the check", (
      tester,
      rig,
    ) async {
      rig.poll.value = _five;
      rig.sync
        ..changesGate = Completer<void>()
        ..dryRunGate = Completer<void>();
      unawaited(rig.model.poll());
      rig.model.openPush();
      await rig.settle();
      expect(rig.sync.log.last, 'jj git push --change @ --dry-run');
      final (String, String) idle = rig.heard('graph.reload');
      await rig.click('graph.reload');
      expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (true, idle));

      rig.sync.dryRunGate!.complete();
      rig.sync.dryRunGate = null;
      await rig.settle();
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
      await rig.click('graph.reload');
      expect(rig.button('graph.reload').busy, isFalse);
    });

    _islandTest('Reload offers no stop while it waits for a push that runs before the check', poll: _five, (
      tester,
      rig,
    ) async {
      rig.sync.pushGate = Completer<void>();
      unawaited(rig.model.pushNow(const PushRequest()));
      rig.sync.changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.settle();
      expect(rig.sync.log.skip(1), <String>['jj git push', 'changes origin']);
      final (String, String) idle = rig.heard('graph.reload');
      await rig.click('graph.reload');
      expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (true, idle));

      rig.sync.pushGate!.complete();
      await rig.settle();
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
    });

    _islandTest('Reload offers no stop while the Push window only reads the remotes: no read waits behind the check', (
      tester,
      rig,
    ) async {
      rig.poll.value = _five;
      rig.sync
        ..changesGate = Completer<void>()
        ..namesGate = Completer<void>();
      unawaited(rig.model.poll());
      rig.model.openPush();
      await rig.settle();
      final (String, String) idle = rig.heard('graph.reload');
      await rig.click('graph.reload');
      expect(rig.model.pushSheet!.phase, PushSheetPhase.loading);
      expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (true, idle));

      rig.sync.namesGate!.complete();
      await rig.settle();
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
    });

    _islandTest("after a refused dry run of the Push window a second press during Reload's own reads stops nothing", (
      tester,
      rig,
    ) async {
      rig.sync.pushAnswer = (_) => throw const ZanshinFfiException('jj.invalid_input', 'refused');
      rig.model.openPush();
      await rig.settle();
      expect(rig.model.pushSheet!.planError, isNotNull);
      final (String, String) idle = rig.heard('graph.reload');
      rig.source.hold = true;
      rig.sync.changesGate = Completer<void>();
      await rig.click('graph.reload');
      expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (true, idle));
      await rig.click('graph.reload');
      expect(rig.sync.log, isNot(contains('cancel changes origin')));
    });

    _islandTest("a second press during Reload's own reads stops nothing", (tester, rig) async {
      final (String, String) idle = rig.heard('graph.reload');
      rig.source.hold = true;
      rig.sync.changesGate = Completer<void>();
      await rig.click('graph.reload');
      expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (true, idle));
      await rig.click('graph.reload');
      expect(rig.sync.log, <String>['changes origin']);

      rig.source.held.single.complete(GraphLoad(bookmarkLayout(rig.source.requests.last)));
      await rig.settle();
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Up to date')]);
    });

    _islandTest('⌘R while Reload waits for the remotes neither stops nor asks again', (tester, rig) async {
      rig.sync.changesGate = Completer<void>();
      await rig.click('graph.reload');
      // What ⌘R and View › Reload run.
      unawaited(rig.model.reload());
      await rig.settle();
      expect(rig.sync.log, <String>['changes origin']);
      expect(rig.button('graph.reload').busy, isTrue);
      expect(rig.said, isEmpty);
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Up to date')]);
    });

    _islandTest('a fetch the stop came too late for shows its result', (tester, rig) async {
      rig.sync
        ..cancelTooLate = true
        ..fetchGate = Completer<void>()
        ..fetchAnswer = () => fetchResult(bookmarks: <String>['main']);
      await rig.click('sync-fetch');
      await rig.click('sync-fetch');
      rig.sync.fetchGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Fetched from origin · 1 bookmark changed')]);

      // The stop was that fetch's: the next one ends as ever, a leave asked for meanwhile runs it on.
      await rig.clear();
      rig.sync
        ..cancelTooLate = false
        ..fetchGate = Completer<void>();
      await rig.click('sync-fetch');
      rig.leaving.value++;
      await rig.settle();
      expect(rig.said, isEmpty);
      rig.sync.fetchGate!.complete();
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Fetched from origin · 1 bookmark changed')]);
    });

    _islandTest('a stopped Fetch that waits behind a check with its login dialog open is ready at once', poll: _five, (
      tester,
      rig,
    ) async {
      rig.sync.changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.click('sync-fetch');
      await rig.click('sync-fetch');
      expect(rig.button('sync-fetch').busy, isFalse);
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Fetch stopped')]);
    });
  });

  group('a push beside a check', () {
    for (final (String what, :bool opened, :ValueChanged<SyncModel> push)
        in <(String, {bool opened, ValueChanged<SyncModel> push})>[
          (
            'a push without the window',
            opened: false,
            push: (model) => unawaited(
              model.pushNow(
                const PushRequest(remotes: <String>['origin'], mode: PushMode.custom, bookmarks: <String>['main']),
              ),
            ),
          ),
          (
            "the Push window's push",
            opened: true,
            push: (model) => unawaited(model.pushSheet!.push()),
          ),
        ]) {
      /// Opens the Push window when [push] needs it and lets every check from now on wait for its remote's gate.
      Future<void> prepare(_Rig rig) async {
        rig.sync.pushAnswer = (_) => pushResult(<String, List<PushRef>>{
          'origin': <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        });
        if (opened) {
          rig.model.openPush();
          await rig.settle();
          expect(rig.model.pushSheet!.canPush, isTrue);
        }
        rig.sync
          ..log.clear()
          ..changesGates['origin'] = Completer<void>()
          ..changesGates['upstream'] = Completer<void>();
      }

      for (final late in <bool>[false, true]) {
        _islandTest(
          '$what ends the check in the background, which asks no further remote; an answer in spite of it: $late',
          configure: _twoRemotes,
          (tester, rig) async {
            await prepare(rig);
            rig.poll.value = _five;
            rig.sync
              ..cancelTooLate = late
              ..changes['origin'] = _changes(bookmarks: 4);
            unawaited(rig.model.poll());
            await rig.settle();
            push(rig.model);
            await rig.settle();
            rig.sync.changesGates['origin']!.complete();
            await rig.settle();
            expect(rig.sync.pushes, hasLength(1));
            expect(rig.sync.log, contains('cancel changes origin'));
            expect(rig.asked('upstream'), 0);
            expect(rig.badge, isNull);
            expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Pushed main to origin')]);
          },
        );
      }

      for (final (String answer, int changed, ZanshinFfiException? error) in <(String, int, ZanshinFfiException?)>[
        ('a change', 4, null),
        ('no change', 0, null),
        ('a failure', 0, gitRefusal(_denied)),
      ]) {
        for (final changedElsewhere in <int>[0, 2]) {
          _islandTest(
            "$what to origin during a Reload's check: the check goes on, origin's answer ($answer) is dropped, upstream "
            'counts with $changedElsewhere changes',
            configure: _twoRemotes,
            (tester, rig) async {
              await prepare(rig);
              rig.sync
                ..changes['origin'] = _changes(bookmarks: changed)
                ..changes['upstream'] = _changes(bookmarks: changedElsewhere);
              if (error != null) {
                rig.sync.changesErrors['origin'] = error;
              }
              await rig.click('graph.reload');
              push(rig.model);
              await rig.settle();
              rig.sync.changesGates['origin']!.complete();
              await rig.settle();
              expect(rig.sync.log.where((call) => call.startsWith('cancel ')), isEmpty);
              expect(rig.asked('upstream'), 1);
              await rig.clear();
              rig.sync.changesGates['upstream']!.complete();
              await rig.settle();
              expect(rig.button('graph.reload').busy, isFalse);
              expect(rig.badge, changedElsewhere == 0 ? null : changedElsewhere);
              expect(rig.said, <(ZsToastTone, String)>[
                if (changedElsewhere != 0) (ZsToastTone.success, '2 bookmarks changed on upstream'),
              ], reason: 'not "Up to date": nobody asked origin since the push');
            },
          );
        }
      }

      _islandTest(
        "$what to origin once origin answered a Reload's check changes nothing in it",
        configure: _twoRemotes,
        (tester, rig) async {
          await prepare(rig);
          rig.sync.changes['origin'] = _changes(bookmarks: 4);
          rig.sync.changesGates.remove('origin');
          await rig.click('graph.reload');
          expect(rig.badge, 4);
          push(rig.model);
          await rig.settle();
          await rig.clear();
          rig.sync.changesGates['upstream']!.complete();
          await rig.settle();
          expect(rig.badge, 4);
          expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, '4 bookmarks changed on origin')]);
        },
      );

      _islandTest('$what while no check runs cancels nothing; the next check asks its remote', (tester, rig) async {
        await prepare(rig);
        push(rig.model);
        await rig.settle();
        expect(rig.sync.log.where((call) => call.startsWith('cancel ')), isEmpty);

        rig.sync
          ..changes['origin'] = _changes(bookmarks: 4)
          ..changesGates.clear();
        await rig.click('graph.reload');
        expect(rig.badge, 4);
      });
    }

    _islandTest(
      "the Push window's push to upstream alone, which is not the default, during Reload's check of both remotes: "
      "origin's answer counts, upstream is not asked any more",
      configure: _twoRemotes,
      (tester, rig) async {
        rig.sync.pushAnswer = (request) => pushResult(<String, List<PushRef>>{
          for (final String remote in request.remotes ?? const <String>['origin'])
            remote: <PushRef>[pushRef('main', status: PushRefStatus.pushed)],
        });
        rig.model.openPush();
        await rig.settle();
        for (final remote in <String>['upstream', 'origin']) {
          rig.model.pushSheet!.toggleRemote(remote);
          await rig.settle();
        }
        expect(rig.model.pushSheet!.command, 'jj git push --remote upstream');
        rig.sync
          ..log.clear()
          ..changes['origin'] = _changes(bookmarks: 4)
          ..changes['upstream'] = _changes(bookmarks: 2)
          ..changesGate = Completer<void>();
        await rig.click('graph.reload');
        unawaited(rig.model.pushSheet!.push());
        await rig.settle();
        await rig.clear();
        rig.sync.changesGate!.complete();
        await rig.settle();
        expect((rig.asked('origin'), rig.asked('upstream')), (1, 0));
        expect(rig.badge, 4);
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, '4 bookmarks changed on origin')]);
      },
    );

    _islandTest(
      "a check that a push ended still waits for jj as a Reload starts its own: a second push's remote counts "
      'for neither',
      (tester, rig) async {
        _twoRemotes(rig.sync);
        await rig.model.reloadRemotes();
        rig.poll.value = _five;
        rig.sync
          ..log.clear()
          ..cancelTooLate = true
          ..changesGate = Completer<void>()
          ..changes['origin'] = _changes(bookmarks: 4);
        unawaited(rig.model.poll());
        await rig.settle();
        unawaited(rig.model.pushNow(const PushRequest(remotes: <String>['fork'])));
        await rig.click('graph.reload');
        // The check the first push ended still waits for origin as the second push goes there.
        unawaited(rig.model.pushNow(const PushRequest(remotes: <String>['origin'])));
        await rig.settle();
        rig.sync.changesGate!.complete();
        await rig.settle();
        expect(rig.badge, isNull, reason: 'both answers for origin are older than the push to it');
        expect(rig.asked('upstream'), 1);
      },
    );

    _islandTest('a press on Push that sends nothing leaves the check in the background alone', (tester, rig) async {
      rig.sync.pushAnswer = (_) => pushResult(<String, List<PushRef>>{
        'origin': <PushRef>[pushRef('main')],
      });
      rig.model.openPush();
      await rig.settle();
      rig.poll.value = _five;
      rig.sync
        ..changesGate = Completer<void>()
        // The window loads again, as jj would push to another remote than it shows.
        ..names = <String>['origin', 'fork']
        ..pushRemoteNames = <String>['fork'];
      unawaited(rig.model.poll());
      await rig.settle();
      await rig.model.pushSheet!.push();
      await rig.settle();
      expect(rig.sync.pushes, isEmpty);
      expect(rig.sync.log, isNot(contains('cancel changes origin')));
    });
  });

  group('one check at a time', () {
    _islandTest('Reload reports the check that already runs and asks only the remotes it did not', poll: _five, (
      tester,
      rig,
    ) async {
      rig.sync
        ..log.clear()
        ..changes['origin'] = _changes(bookmarks: 4)
        ..changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.settle();
      _twoRemotes(rig.sync);
      await rig.click('graph.reload');
      expect(rig.sync.log, <String>['changes origin']);
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.sync.log, <String>['changes origin', 'changes upstream']);
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.success, 'The remotes changed · 4 bookmarks changed on origin'),
      ]);
      expect(rig.badge, 4);
    });

    _islandTest("a check in the background that fails during Reload's local reads: its failure, no second call", (
      tester,
      rig,
    ) async {
      rig.poll.value = _five;
      rig.sync
        ..changesErrors['origin'] = gitRefusal('fatal: no route to host\n')
        ..changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.settle();
      rig.source.hold = true;
      await rig.click('graph.reload');
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.said, isEmpty, reason: 'the graph is still out');
      rig.source.held.single.complete(GraphLoad(bookmarkLayout(rig.source.requests.last)));
      await rig.settle();
      expect(rig.asked('origin'), 1);
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.warn, 'Could not check origin: fatal: no route to host'),
      ]);
    });

    _islandTest('while Reload waits, a tick or the app turning active starts no check', poll: _five, (
      tester,
      rig,
    ) async {
      rig.sync
        ..log.clear()
        ..changesGate = Completer<void>();
      await rig.click('graph.reload');
      unawaited(rig.model.poll());
      await tester.pump(const Duration(minutes: 5));
      expect(rig.sync.log, <String>['changes origin']);
      rig.sync.changesGate!.complete();
      await rig.settle();
      unawaited(rig.model.poll());
      await rig.settle();
      expect(rig.asked('origin'), 2, reason: 'the next check runs');
    });

    for (final newOp in <bool>[false, true]) {
      _islandTest('while a Fetch runs, Reload reads only locally; new operation: $newOp', (tester, rig) async {
        rig.sync
          ..changes['origin'] = _changes(bookmarks: 4)
          ..fetchGate = Completer<void>();
        await rig.click('sync-fetch');
        await rig.click('graph.reload');
        if (newOp) {
          rig.source.respond = (request) => bookmarkLayout(request, op: 'op2');
          rig.graph.reload();
          await rig.settle();
        }
        rig.sync.fetchGate!.complete();
        await rig.settle();
        expect(rig.sync.log, <String>['fetch']);
        expect(rig.model.reloading, isFalse);
        expect(rig.said.map((toast) => toast.$2), <String>[
          'Nothing changed.',
          if (newOp) 'The graph is at a new operation',
        ]);
      });
    }

    for (final fails in <bool>[false, true]) {
      _islandTest('a Fetch that starts before the check ends: the Fetch reports the remotes; the check fails: $fails', (
        tester,
        rig,
      ) async {
        rig.sync
          ..changes['origin'] = _changes(bookmarks: 4)
          ..changesGate = Completer<void>();
        if (fails) {
          rig.sync.changesErrors['origin'] = gitRefusal(_denied);
        }
        await rig.click('graph.reload');
        await rig.click('sync-fetch');
        rig.sync.changesGate!.complete();
        await rig.settle();
        expect(rig.model.reloading, isFalse);
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Nothing changed.')]);
        expect(rig.badge, isNull);
      });
    }
  });

  group('the check in the background', () {
    _islandTest(
      'runs once when a project opens, for each default remote, without a message',
      poll: _five,
      configure: (sync) {
        _twoRemotes(sync);
        sync.changes['upstream'] = _changes(bookmarks: 2);
      },
      (tester, rig) async {
        expect(rig.sync.log, <String>['changes origin', 'changes upstream']);
        expect(rig.badge, 2);
        expect(rig.said, isEmpty);
        await tester.pump(const Duration(minutes: 4));
        expect(rig.sync.log, hasLength(2));
      },
    );

    _islandTest(
      'fails without a message and goes on to the next remote',
      poll: _five,
      configure: (sync) {
        _twoRemotes(sync);
        sync
          ..changesErrors['origin'] = gitRefusal(_denied)
          ..changes['upstream'] = _changes(bookmarks: 2);
      },
      (tester, rig) async {
        expect(rig.sync.log, <String>['changes origin', 'changes upstream']);
        expect(rig.badge, 2);
        expect(rig.toasts.messages, isEmpty);
      },
    );

    _islandTest('does not run while Off, neither at the opening nor later', (tester, rig) async {
      await tester.pump(const Duration(hours: 1));
      await rig.model.poll();
      expect(rig.sync.log, isEmpty);
    });

    _islandTest(
      'turned Off while it runs: the badge clears, the answer is dropped and no further remote is asked',
      poll: _five,
      configure: (sync) {
        _twoRemotes(sync);
        sync.changes['origin'] = _changes(bookmarks: 1);
      },
      (tester, rig) async {
        expect(rig.badge, 1);
        rig.sync
          ..log.clear()
          ..changesGate = Completer<void>();
        unawaited(rig.model.poll());
        await rig.settle();
        rig.poll.value = _off;
        await tester.pump();
        expect(rig.badge, isNull);
        rig.sync.changesGate!.complete();
        await rig.settle();
        expect(rig.badge, isNull);
        expect(rig.sync.log, <String>['changes origin']);
      },
    );

    _islandTest('asks no further remote once the working copy is stale', poll: _five, configure: _twoRemotes, (
      tester,
      rig,
    ) async {
      rig.sync
        ..log.clear()
        ..changesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.settle();
      rig.source
        ..respond = ((_) => throw staleError('stale'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await rig.settle();
      expect(rig.model.stale, isTrue);
      rig.sync.changesGate!.complete();
      await rig.settle();
      expect(rig.sync.log, <String>['changes origin']);
    });

    _islandTest(
      'turned Off between two answers, then joined by Reload: the badge counts what the toast says',
      poll: _five,
      configure: _twoRemotes,
      (tester, rig) async {
        rig.sync
          ..changes['origin'] = _changes(bookmarks: 4)
          ..changesGates['upstream'] = Completer<void>();
        unawaited(rig.model.poll());
        await rig.settle();
        expect(rig.badge, 4);
        rig.poll.value = _off;
        await rig.click('graph.reload');
        rig.sync.changesGates['upstream']!.complete();
        await rig.settle();
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, '4 bookmarks changed on origin')]);
        expect(rig.badge, 4);
      },
    );
  });

  group('the notifications list names the refs', () {
    _islandTest(
      "a Fetch: jj's line per changed bookmark and tag, in mono and in the result's order; the toast is as before",
      list: true,
      (tester, rig) async {
        rig.sync.fetchAnswer = () => fetchResult(
          updates: <GitRefUpdate>[
            _update('feat', GitRefUpdateKind.created),
            _update('main', GitRefUpdateKind.updated, tracked: true),
            _update('old-topic', GitRefUpdateKind.deleted),
          ],
          tags: <GitRefUpdate>[_update('v1', GitRefUpdateKind.created)],
        );
        await rig.click('sync-fetch');
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Fetched from origin · 3 bookmarks changed')]);
        expect(tester.widget<ZsToast>(find.byType(ZsToast)).maxLines, 1);
        await rig.click('notification-fold-0');
        expect(rig.rows.single.split('\n'), <String>[
          'Fetched from origin · 3 bookmarks changed',
          'bookmark: feat@origin [new] untracked',
          'bookmark: main@origin [updated] tracked',
          'bookmark: old-topic@origin [deleted] untracked',
          'tag: v1@origin [new] untracked',
        ]);
        expect(rig.styleOf('bookmark: ')?.fontFamily, ZsType.monoFamily);
        expect(rig.styleOf('feat@origin')?.fontFamily, ZsType.monoFamily);
      },
    );

    _islandTest(
      "a Reload: jj's line per ref its check found, by remote, without the tracked part; a reason follows them",
      list: true,
      configure: (sync) => sync
        ..fetchRemoteNames = <String>['origin', 'upstream', 'fork']
        ..names = <String>['origin', 'upstream', 'fork'],
      (tester, rig) async {
        rig.sync
          ..changes['origin'] = <RemoteRefChange>[
            _change('b0'),
            _change('gone', RemoteRefKind.bookmark, RemoteRefChangeKind.deleted),
          ]
          ..changes['upstream'] = <RemoteRefChange>[_change('v0', RemoteRefKind.tag, RemoteRefChangeKind.created)]
          ..changesErrors['fork'] = gitRefusal('fatal: no route to host\n');
        await rig.click('graph.reload');
        const text = '2 bookmarks changed on origin · 1 tag changed on upstream';
        const reason = 'Could not check fork: fatal: no route to host';
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, '$text · $reason')]);
        expect(tester.widget<ZsToast>(find.byType(ZsToast)).tooltip, '$text · $reason');
        await rig.click('notification-fold-0');
        expect(rig.rows.single.split('\n'), <String>[
          text,
          'bookmark: b0@origin [updated]',
          'bookmark: gone@origin [deleted]',
          'tag: v0@upstream [new]',
          reason,
        ]);
      },
    );

    _islandTest(
      'a Fetch and a Reload show the name and the remote that jj quotes without quotes, and the name is still a link',
      list: true,
      configure: (sync) => sync
        ..fetchRemoteNames = <String>['up--stream']
        ..names = <String>['up--stream'],
      configureRig: (rig) {
        rig.bookmarks.list = <Bookmark>[remoteRow('foo--bar', 'up--stream', 'k1')];
        rig.tags.list = <Bookmark>[remoteRow('v1--rc', 'up--stream', 'k2')];
      },
      (tester, rig) async {
        rig.sync
          ..fetchAnswer = (() => fetchResult(
            updates: const <GitRefUpdate>[
              GitRefUpdate(name: 'foo--bar', remote: 'up--stream', kind: GitRefUpdateKind.updated, tracked: true),
            ],
          ))
          ..changes['up--stream'] = <RemoteRefChange>[_change('foo--bar'), _change('v1--rc', RemoteRefKind.tag)];
        await rig.click('sync-fetch');
        expect(rig.rows.single.split('\n').last, 'bookmark: foo--bar@up--stream [updated] tracked');
        expect(rig.links, <String>['foo--bar@up--stream']);
        expect(await rig.follow('foo--bar@up--stream'), 'k1');
        await rig.click('graph.reload');
        await rig.click('notification-fold-0');
        expect(rig.rows.first.split('\n').skip(1), <String>[
          'bookmark: foo--bar@up--stream [updated]',
          'tag: v1--rc@up--stream [updated]',
        ]);
        expect(await rig.follow('v1--rc@up--stream'), 'k2');
      },
    );

    _islandTest(
      'a later warned Reload keeps the row of an earlier one: each with its name, folded behind "Show more", the reason '
      'after it',
      list: true,
      configure: (sync) => sync
        ..fetchRemoteNames = <String>['origin', 'fork']
        ..names = <String>['origin', 'fork'],
      (tester, rig) async {
        const reason = 'Could not check fork: fatal: no route to host';
        rig.sync
          ..changes['origin'] = <RemoteRefChange>[_change('first')]
          ..changesErrors['fork'] = gitRefusal('fatal: no route to host\n');
        await rig.click('graph.reload');
        rig.sync.changes['origin'] = <RemoteRefChange>[_change('second')];
        await rig.click('graph.reload');
        expect(rig.rows, <String>[
          '1 bookmark changed on origin\nbookmark: second@origin [updated]',
          '1 bookmark changed on origin\nbookmark: first@origin [updated]',
        ]);
        expect(find.bySemanticsIdentifier('notification-fold-1'), findsOneWidget);
        await rig.click('notification-fold-0');
        expect(rig.rows.first, '1 bookmark changed on origin\nbookmark: second@origin [updated]\n$reason');
      },
    );

    _islandTest('a Fetch and a Reload without names show their toast\'s text, with nothing to unfold', list: true, (
      tester,
      rig,
    ) async {
      // Short enough for two lines, so that no fold of today's comes in.
      rig.sync.changesErrors['origin'] = gitRefusal('fatal\n');
      await rig.click('graph.reload');
      await rig.click('sync-fetch');
      expect(rig.rows, <String>['Nothing changed.', 'Could not check origin: fatal']);
      expect(find.bySemanticsIdentifier('notification-fold-0'), findsNothing);
      expect(find.bySemanticsIdentifier('notification-fold-1'), findsNothing);
    });

    _islandTest('a Fetch that changed only tags names them', list: true, (tester, rig) async {
      rig.sync.fetchAnswer = () => fetchResult(tags: <GitRefUpdate>[_update('v1', GitRefUpdateKind.created)]);
      await rig.click('sync-fetch');
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Fetched from origin')]);
      expect(rig.rows, <String>['Fetched from origin\ntag: v1@origin [new] untracked']);
      expect(find.bySemanticsIdentifier('notification-fold-0'), findsNothing, reason: 'nothing more to show');
    });

    _islandTest('25 changed refs: 20 lines, then "… and 5 more"', list: true, (tester, rig) async {
      String name(int i) => 'b${'$i'.padLeft(2, '0')}';
      rig.sync.fetchAnswer = () => fetchResult(bookmarks: <String>[for (var i = 0; i < 25; i++) name(i)]);
      await rig.click('sync-fetch');
      await rig.click('notification-fold-0');
      expect(rig.rows.single.split('\n'), <String>[
        'Fetched from origin · 25 bookmarks changed',
        for (var i = 0; i < 20; i++) 'bookmark: ${name(i)}@origin [updated] tracked',
        '… and 5 more',
      ]);
    });

    _islandTest(
      "jj's warning follows the names; folded, the row shows the message and the first name, and VoiceOver reads all",
      list: true,
      (tester, rig) async {
        rig.sync.fetchAnswer = () => fetchResult(
          bookmarks: <String>['feat', 'main'],
          warnings: const <ZanshinWarning>[
            ZanshinWarning(code: ZanshinWarningCode.gitImportFailed, message: 'Failed to import some Git refs'),
          ],
        );
        await rig.click('sync-fetch');
        const message = 'Fetched from origin · 2 bookmarks changed';
        expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, '$message · Failed to import some Git refs')]);
        const whole =
            '$message\n'
            'bookmark: feat@origin [updated] tracked\n'
            'bookmark: main@origin [updated] tracked\n'
            'Failed to import some Git refs';
        expect(rig.rows, <String>['$message\nbookmark: feat@origin [updated] tracked']);
        expect(spokenIn(tester, find.bySemanticsIdentifier('notification-0')).first, whole);
        await rig.click('notification-fold-0');
        expect(rig.rows, <String>[whole]);
        expect(
          rig.styleOf('Failed to import')?.color,
          ZsColors.of(tester.element(find.byType(ShellToastView))).warn,
        );
      },
    );

    _islandTest('a later Fetch and Reload and a closed project keep the names of an earlier row', list: true, (
      tester,
      rig,
    ) async {
      rig.sync.fetchAnswer = () => fetchResult(bookmarks: <String>['main']);
      await rig.click('sync-fetch');
      rig.sync.fetchAnswer = () => fetchResult(bookmarks: <String>['feat']);
      await rig.click('sync-fetch');
      rig.sync.changes['origin'] = _changes(bookmarks: 1);
      await rig.click('graph.reload');
      final rows = <String>[
        '1 bookmark changed on origin\nbookmark: b0@origin [updated]',
        'Fetched from origin · 1 bookmark changed\nbookmark: feat@origin [updated] tracked',
        'Fetched from origin · 1 bookmark changed\nbookmark: main@origin [updated] tracked',
      ];
      expect(rig.rows, rows);
      await rig.closeProject();
      await rig.showList();
      expect(rig.rows, rows);
    });

    _islandTest(
      'a Fetch: each name that has a commit here is a link to it; a deleted ref is plain text',
      list: true,
      configureRig: (rig) {
        rig.bookmarks.list = <Bookmark>[
          localRow('main', 'k0'),
          remoteRow('main', 'origin', 'k1'),
          remoteRow('v1', 'origin', 'k0'),
        ];
        rig.tags.list = <Bookmark>[remoteRow('v1', 'origin', 'k2')];
      },
      (tester, rig) async {
        rig.sync.fetchAnswer = () => fetchResult(
          updates: <GitRefUpdate>[
            _update('main', GitRefUpdateKind.updated, tracked: true),
            _update('old-topic', GitRefUpdateKind.deleted),
          ],
          tags: <GitRefUpdate>[_update('v1', GitRefUpdateKind.created)],
        );
        await rig.click('sync-fetch');
        expect(rig.links, <String>['main@origin'], reason: 'folded: the first name');
        await rig.click('notification-fold-0');
        expect(rig.links, <String>['main@origin', 'v1@origin']);
        expect(await rig.follow('main@origin'), 'k1');
        expect(await rig.follow('v1@origin'), 'k2');
      },
    );

    _islandTest(
      'a Fetch of one new ref: its name becomes a link once the lists have read it',
      list: true,
      (tester, rig) async {
        rig.sync.fetchAnswer = () => fetchResult(
          updates: <GitRefUpdate>[_update('feat', GitRefUpdateKind.created)],
        );
        await rig.click('sync-fetch');
        expect(rig.links, isEmpty);
        rig.bookmarks.list = <Bookmark>[remoteRow('feat', 'origin', 'k2')];
        rig.source.respond = (request) => bookmarkLayout(request, op: 'op2');
        rig.graph.reload();
        await rig.settle();
        expect(rig.links, <String>['feat@origin']);
        expect(await rig.follow('feat@origin'), 'k2');
      },
    );

    _islandTest(
      'a Reload: a name leads to the commit its ref has here; a ref new on the remote is plain text until it is fetched',
      list: true,
      configureRig: (rig) => rig.bookmarks.list = <Bookmark>[remoteRow('main', 'origin', 'k1')],
      (tester, rig) async {
        rig.sync.changes['origin'] = <RemoteRefChange>[
          _change('main'),
          _change('feat', RemoteRefKind.bookmark, RemoteRefChangeKind.created),
        ];
        await rig.click('graph.reload');
        await rig.click('notification-fold-0');
        expect(rig.links, <String>['main@origin']);
        expect(await rig.follow('main@origin'), 'k1');
        rig.bookmarks.list = <Bookmark>[...rig.bookmarks.list, remoteRow('feat', 'origin', 'k2')];
        rig.source.respond = (request) => bookmarkLayout(request, op: 'op2');
        rig.graph.reload();
        await rig.settle();
        expect(rig.links, <String>['main@origin', 'feat@origin']);
      },
    );

    _islandTest(
      'a Push: each pushed name is a link to the local ref, of the kind named first; the skipped ones are not',
      list: true,
      configureRig: (rig) {
        rig.bookmarks.list = <Bookmark>[
          localRow('main', 'k1'),
          remoteRow('main', 'origin', 'k2'),
          localRow('wip', 'k0'),
          localRow('v1', 'k0'),
        ];
        rig.tags.list = <Bookmark>[localRow('v1', 'k2'), localRow('main', 'k0')];
      },
      (tester, rig) async {
        await rig.push(
          pushResult(
            <String, List<PushRef>>{
              'origin': <PushRef>[
                pushRef('main', status: PushRefStatus.pushed),
                pushRef('v1', kind: PushRefKind.tag, status: PushRefStatus.pushed),
                pushRef('main', kind: PushRefKind.tag, status: PushRefStatus.pushed),
                _skipped('wip', PushRefusalKind.newRemote),
              ],
            },
            recorded: true,
            warnings: const <ZanshinWarning>[
              ZanshinWarning(
                code: ZanshinWarningCode.pushRefSkipped,
                message: 'Refusing to create new remote bookmark wip@origin',
              ),
            ],
          ),
        );
        expect(rig.links, <String>['main', 'v1']);
        expect(await rig.follow('main'), 'k1');
        expect(await rig.follow('v1'), 'k2');
      },
    );
  });

  group('a push that skips refs', () {
    const pushed = 'Pushed main to origin';
    for (final (PushRef Function(String name) skipped, String clause) in <(PushRef Function(String), String)>[
      for (final (PushRefusalKind reason, PushRefKind kind, String clause) in <(PushRefusalKind, PushRefKind, String)>[
        (PushRefusalKind.newRemote, PushRefKind.bookmark, 'Refusing to create 30 new remote bookmarks on origin'),
        (PushRefusalKind.newRemote, PushRefKind.tag, 'Refusing to create 30 new remote tags on origin'),
        (PushRefusalKind.remoteUntracked, PushRefKind.bookmark, '30 non-tracking remote bookmarks exist on origin'),
        (PushRefusalKind.remoteUntracked, PushRefKind.tag, '30 non-tracking remote tags exist on origin'),
        (PushRefusalKind.localConflicted, PushRefKind.bookmark, '30 bookmarks are conflicted'),
        (PushRefusalKind.localConflicted, PushRefKind.tag, '30 tags are conflicted'),
        (PushRefusalKind.remoteConflicted, PushRefKind.bookmark, '30 bookmarks are conflicted on origin'),
        (PushRefusalKind.remoteConflicted, PushRefKind.tag, '30 tags are conflicted on origin'),
        (PushRefusalKind.deleted, PushRefKind.bookmark, 'Refusing to push 30 deleted bookmarks'),
        (PushRefusalKind.deleted, PushRefKind.tag, 'Refusing to push 30 deleted tags'),
      ])
        ((name) => _skipped(name, reason, kind: kind), clause),
      for (final (PushRefKind kind, String refs) in <(PushRefKind, String)>[
        (PushRefKind.bookmark, 'bookmarks'),
        (PushRefKind.tag, 'tags'),
      ])
        for (final (List<PushRejectReason> reasons, String commit) in <(List<PushRejectReason>, String)>[
          (<PushRejectReason>[PushRejectReason.noDescription], 'has no description'),
          (<PushRejectReason>[PushRejectReason.noAuthor], 'has no author and/or committer set'),
          (<PushRejectReason>[PushRejectReason.conflicts], 'has conflicts'),
          (<PushRejectReason>[PushRejectReason.private], 'is private'),
          (
            <PushRejectReason>[PushRejectReason.noDescription, PushRejectReason.conflicts],
            'has no description and has conflicts',
          ),
          (
            PushRejectReason.values,
            'has no description and has no author and/or committer set and has conflicts and is private',
          ),
        ])
          (
            (name) => _notReady(name, reasons: reasons, kind: kind),
            "Won't push 30 $refs with a commit that $commit",
          ),
    ]) {
      _islandTest(
        '"$clause": the toast and VoiceOver say it once, the list keeps every warning behind "Show more"',
        list: true,
        (tester, rig) async {
          final GitPushResult result = _skippingPush(<String, List<PushRef>>{
            'origin': <PushRef>[for (var i = 0; i < 30; i++) skipped('b$i')],
          });
          await rig.push(result);
          final text = '$pushed · $clause';
          expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.warn, text)]);
          expectToastLinesPainted(tester);
          expect(spokenIn(tester, find.bySemanticsIdentifier('sync-toast')).first, text);

          final String all = <String>[pushed, for (final ZanshinWarning w in result.warnings) w.message].join(' · ');
          expect(result.warnings, hasLength(30));
          expect(rig.rows, <String>[all]);
          expect(rig.rowLines, 2);
          expect(spokenIn(tester, find.bySemanticsIdentifier('notification-0')).first, all);
          await rig.click('notification-fold-0');
          expect(rig.rows, <String>[all]);
          expect(rig.rowLines, isNull, reason: 'unfolded');
        },
      );
    }

    // Each case: the refs skipped per remote, and what the toast says after the push.
    for (final (String scenario, Map<String, List<PushRef>> skipped, List<String> clauses)
        in <(String, Map<String, List<PushRef>>, List<String>)>[
          (
            "two refs: jj's own texts",
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b']) _skipped(name, PushRefusalKind.newRemote),
              ],
            },
            <String>[
              'Refusing to create new remote bookmark a@origin',
              'Refusing to create new remote bookmark b@origin',
            ],
          ),
          (
            'several groups: each by itself',
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b', 'c']) _skipped(name, PushRefusalKind.newRemote),
                _skipped('d', PushRefusalKind.localConflicted),
              ],
              'upstream': <PushRef>[
                for (final name in <String>['a', 'b', 'c'])
                  _skipped(name, PushRefusalKind.newRemote, remote: 'upstream'),
              ],
            },
            <String>[
              'Refusing to create 3 new remote bookmarks on origin',
              'Bookmark d is conflicted',
              'Refusing to create 3 new remote bookmarks on upstream',
            ],
          ),
          (
            "two bookmarks and two tags: jj's own texts",
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b']) _skipped(name, PushRefusalKind.newRemote),
                for (final name in <String>['v1', 'v2'])
                  _skipped(name, PushRefusalKind.newRemote, kind: PushRefKind.tag),
              ],
            },
            <String>[
              'Refusing to create new remote bookmark a@origin',
              'Refusing to create new remote bookmark b@origin',
              'Refusing to create new remote tag v1@origin',
              'Refusing to create new remote tag v2@origin',
            ],
          ),
          (
            "two conflicted bookmarks on three remotes: jj's own texts, each once",
            <String, List<PushRef>>{
              for (final remote in <String>['fork', 'origin', 'upstream'])
                remote: <PushRef>[
                  for (final name in <String>['a', 'b'])
                    _skipped(name, PushRefusalKind.localConflicted, remote: remote),
                ],
            },
            <String>['Bookmark a is conflicted', 'Bookmark b is conflicted'],
          ),
          (
            'three deleted bookmarks on two remotes: three, not six',
            <String, List<PushRef>>{
              for (final remote in <String>['origin', 'upstream'])
                remote: <PushRef>[
                  for (final name in <String>['a', 'b', 'c']) _skipped(name, PushRefusalKind.deleted, remote: remote),
                ],
            },
            <String>['Refusing to push 3 deleted bookmarks'],
          ),
          for (final (PushRefusalKind reason, String what, String clause) in <(PushRefusalKind, String, String)>[
            (PushRefusalKind.deleted, 'deleted', 'Refusing to push 3 deleted bookmarks'),
            (PushRefusalKind.localConflicted, 'conflicted', '3 bookmarks are conflicted'),
          ])
            (
              'two $what bookmarks on each of two remotes, one on both: three together',
              <String, List<PushRef>>{
                'origin': <PushRef>[
                  for (final name in <String>['a', 'b']) _skipped(name, reason),
                ],
                'upstream': <PushRef>[
                  for (final name in <String>['b', 'c']) _skipped(name, reason, remote: 'upstream'),
                ],
              },
              <String>[clause],
            ),
          (
            "a commit without a description too: jj's text about it stays",
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b', 'c']) _skipped(name, PushRefusalKind.newRemote),
                _notReady('wip'),
              ],
            },
            <String>[
              'Refusing to create 3 new remote bookmarks on origin',
              "Won't push bookmark wip: commit cccccccccccc has no description",
            ],
          ),
          (
            "two bookmarks without a description: jj's own texts",
            <String, List<PushRef>>{
              'origin': <PushRef>[_notReady('a'), _notReady('b')],
            },
            <String>[
              "Won't push bookmark a: commit cccccccccccc has no description",
              "Won't push bookmark b: commit cccccccccccc has no description",
            ],
          ),
          (
            'three without a description, three with conflicts, one with both: each group by itself',
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b', 'c']) _notReady(name, commit: name),
                for (final name in <String>['d', 'e', 'f'])
                  _notReady(name, reasons: <PushRejectReason>[PushRejectReason.conflicts], commit: 'd'),
                _notReady(
                  'g',
                  reasons: <PushRejectReason>[PushRejectReason.noDescription, PushRejectReason.conflicts],
                  commit: 'e',
                ),
              ],
            },
            <String>[
              "Won't push 3 bookmarks with a commit that has no description",
              "Won't push 3 bookmarks with a commit that has conflicts",
              "Won't push bookmark g: commit eeeeeeeeeeee has no description and has conflicts",
            ],
          ),
          (
            "two bookmarks and two tags without a description: jj's own texts",
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b']) _notReady(name),
                for (final name in <String>['v1', 'v2']) _notReady(name, kind: PushRefKind.tag),
              ],
            },
            <String>[
              "Won't push bookmark a: commit cccccccccccc has no description",
              "Won't push bookmark b: commit cccccccccccc has no description",
              "Won't push tag v1: commit cccccccccccc has no description",
              "Won't push tag v2: commit cccccccccccc has no description",
            ],
          ),
          (
            'three without a description and three new on origin: a clause for each',
            <String, List<PushRef>>{
              'origin': <PushRef>[
                for (final name in <String>['a', 'b', 'c']) _notReady(name),
                for (final name in <String>['d', 'e', 'f']) _skipped(name, PushRefusalKind.newRemote),
              ],
            },
            <String>[
              "Won't push 3 bookmarks with a commit that has no description",
              'Refusing to create 3 new remote bookmarks on origin',
            ],
          ),
          // A remote that already has the first commit names the next one.
          for (final (String commits, String other) in <(String, String)>[
            ('the same commit', 'c'),
            ('another commit', 'd'),
          ])
            (
              'three bookmarks without a description on two remotes, $commits on each: three, not six',
              <String, List<PushRef>>{
                for (final (String remote, String commit) in <(String, String)>[('origin', 'c'), ('upstream', other)])
                  remote: <PushRef>[
                    for (final name in <String>['a', 'b', 'c']) _notReady(name, commit: commit),
                  ],
              },
              <String>["Won't push 3 bookmarks with a commit that has no description"],
            ),
          (
            'two bookmarks without a description on each of two remotes, one on both: three together',
            <String, List<PushRef>>{
              'origin': <PushRef>[_notReady('a'), _notReady('b')],
              'upstream': <PushRef>[_notReady('b'), _notReady('c')],
            },
            <String>["Won't push 3 bookmarks with a commit that has no description"],
          ),
          (
            "two bookmarks on two remotes, another commit without a description on each: jj's own texts",
            <String, List<PushRef>>{
              for (final (String remote, String commit) in <(String, String)>[('origin', 'c'), ('upstream', 'd')])
                remote: <PushRef>[
                  for (final name in <String>['a', 'b']) _notReady(name, commit: commit),
                ],
            },
            <String>[
              "Won't push bookmark a: commit cccccccccccc has no description",
              "Won't push bookmark b: commit cccccccccccc has no description",
              "Won't push bookmark a: commit dddddddddddd has no description",
              "Won't push bookmark b: commit dddddddddddd has no description",
            ],
          ),
        ]) {
      _islandTest(scenario, list: true, (tester, rig) async {
        final GitPushResult result = _skippingPush(skipped);
        await rig.push(result);
        final pushedTo = 'Pushed main to ${skipped.keys.join(', ')}';
        expect(rig.said, <(ZsToastTone, String)>[
          (ZsToastTone.warn, <String>[pushedTo, ...clauses].join(' · ')),
        ]);
        expect(rig.rows, <String>[
          <String>[
            pushedTo,
            ...<String>{for (final ZanshinWarning w in result.warnings) w.message},
          ].join(' · '),
        ]);
      });
    }
  });

  group('a failed fetch or push', () {
    const jjsLine = 'Git process failed: External git program failed:';
    const reason =
        "fatal: unable to access 'https://nowhere.invalid/a/b.git/': Could not resolve host: nowhere.invalid";
    Finder retry() => find.bySemanticsIdentifier('sync-toast-retry');

    for (final (String what, String said) in <(String, String)>[
      ('one line', reason),
      ('two lines', '$reason\nfatal: the remote end hung up unexpectedly'),
    ]) {
      _islandTest(
        "git fails a fetch with $what: the toast draws git's first line, its tooltip and its row have all of git's",
        list: true,
        (tester, rig) async {
          await rig.failFetch(gitFetchRefusal('$said\n'));
          expect(rig.told, (toast: reason, tooltip: said, row: said));
          expect(rig.styleOf('fatal')?.fontFamily, ZsType.monoFamily);
          expect(retry(), findsOneWidget);
        },
      );

      _islandTest(
        "git fails a push with $what: the toast draws git's first line, its tooltip and its row have all of git's",
        list: true,
        (tester, rig) async {
          await rig.failPush(PushFailure(kind: PushFailureKind.pushError, message: '$jjsLine\n$said\n'));
          const lead = 'The push failed: ';
          expect(rig.told, (toast: '$lead$reason', tooltip: '$lead$said', row: '$lead$said'));
          expect(rig.styleOf('fatal')?.fontFamily, ZsType.monoFamily);
          expect(rig.said.single.$1, ZsToastTone.error);
        },
      );
    }

    for (final ending in <String>['', '\n']) {
      _islandTest(
        "git fails and writes nothing, ${ending.isEmpty ? 'no' : 'a'} line break after jj's line: that line shows",
        list: true,
        (tester, rig) async {
          await rig.failFetch(ZanshinFfiException('jj.network_error', '$jjsLine$ending'));
          expect(rig.told, (toast: jjsLine, tooltip: null, row: jjsLine));
          expect(retry(), findsOneWidget);

          await rig.clear();
          rig.toasts.clear();
          await rig.failPush(PushFailure(kind: PushFailureKind.pushError, message: '$jjsLine$ending'));
          const text = 'The push failed: $jjsLine';
          expect(rig.told, (toast: text, tooltip: null, row: text));
        },
      );
    }

    for (final (String what, String first, String rest) in <(String, String, String)>[
      (
        'a config that jj refuses, with a hint',
        'Invalid type or value for remotes.origin.fetch-bookmarks',
        '\nCaused by: expected a string\nCheck the config file.',
      ),
      (
        'another object format, with a hint',
        'The remote repository uses a different object format',
        '\njj cannot convert between object formats. To use this remote, clone it into a new repository with '
            '`jj git clone`.',
      ),
      ("git's answer that jj cannot read", 'Git process failed: Line 3: unexpected end of line', ''),
    ]) {
      _islandTest('$what: the text shows as jj wrote it', list: true, (tester, rig) async {
        final List<String> lines = '$first$rest'.split('\n');
        // The last line of several is the hint.
        final String text = lines.length == 1 ? first : lines.take(lines.length - 1).join('\n');
        final String? hint = lines.length == 1 ? null : lines.last;
        await rig.failFetch(
          ZanshinFfiException.withReport(
            'jj.config_error',
            text,
            precondition: null,
            warnings: const <ZanshinWarning>[],
            hints: <String>[?hint],
          ),
        );
        expect(rig.told, (toast: first, tooltip: rest.isEmpty ? null : '$first$rest', row: '$first$rest'));

        await rig.clear();
        rig.toasts.clear();
        await rig.failPush(PushFailure(kind: PushFailureKind.pushError, message: text, hint: hint));
        const lead = 'The push failed: ';
        expect(rig.told, (
          toast: '$lead$first',
          tooltip: rest.isEmpty ? null : '$lead$first$rest',
          row: '$lead$first$rest',
        ));
      });
    }
  });

  _islandTest('a Reload after the project stayed open joins no check that leaving cancelled', poll: _five, (
    tester,
    rig,
  ) async {
    final held = Completer<void>();
    rig.sync
      ..log.clear()
      ..cancelTooLate = true
      ..changesGate = held;
    unawaited(rig.model.poll());
    await rig.settle();
    rig.leaving.value++;
    rig.sync.changes['origin'] = _changes(bookmarks: 4);
    await rig.click('graph.reload');
    held.complete();
    await rig.settle();
    expect(rig.sync.log, <String>['changes origin', 'cancel changes origin', 'changes origin']);
    expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, '4 bookmarks changed on origin')]);
  });

  for (final stays in <bool>[true, false]) {
    // The read that waits behind the switch; null before it.
    Completer<bool>? turn;
    _islandTest(
      'leaving the project cancels the check of a Reload, which says so only if the project stays open: $stays',
      refresh: () async => await turn?.future ?? true,
      configure: _twoRemotes,
      (tester, rig) async {
        rig.sync.changesGate = Completer<void>();
        await rig.click('graph.reload');
        final Completer<bool> switching = turn = Completer<bool>();
        rig.leaving.value++;
        await rig.settle();
        expect(rig.sync.log, <String>['changes origin', 'cancel changes origin']);
        expect(rig.button('graph.reload').busy, isFalse);
        expect(rig.said, isEmpty);
        if (!stays) {
          await rig.closeProject();
        }
        switching.complete(true);
        await rig.settle();
        expect(
          <String>[for (final (_, String text) in rig.said) text],
          <String>[
            if (stays) 'Stopped checking the remotes',
          ],
        );
        expect(rig.toasts.messages, hasLength(stays ? 1 : 0));
      },
    );
  }
}

/// A widget test over an open project whose automatic check is [poll].
void _islandTest(
  String description,
  _IslandTestBody body, {
  RemotePollSetting poll = _off,
  ValueSetter<FakeRemoteSync>? configure,
  ValueSetter<_Rig>? configureRig,
  ProjectRefresh? refresh,
  bool list = false,
}) => testWidgets(description, (tester) async {
  final SemanticsHandle semantics = tester.ensureSemantics();
  useShellWindow(tester);
  final rig = _Rig._(tester, poll, refresh, list: list);
  configure?.call(rig.sync);
  configureRig?.call(rig);
  await rig._start();
  try {
    await body(tester, rig);
  } finally {
    await rig._dispose();
    semantics.dispose();
  }
});

RemoteRefChange _change(
  String name, [
  RemoteRefKind kind = RemoteRefKind.bookmark,
  RemoteRefChangeKind change = RemoteRefChangeKind.moved,
]) => RemoteRefChange(
  kind: kind,
  name: name,
  change: change,
  oldCommitIds: const <String>['a'],
  newCommitId: 'b',
);

List<RemoteRefChange> _changes({int bookmarks = 0, int tags = 0}) => <RemoteRefChange>[
  for (var i = 0; i < bookmarks; i++) _change('b$i'),
  for (var i = 0; i < tags; i++) _change('v$i', RemoteRefKind.tag),
];

/// A ref of origin's that a fetch changed.
GitRefUpdate _update(String name, GitRefUpdateKind kind, {bool tracked = false}) =>
    GitRefUpdate(name: name, remote: 'origin', kind: kind, tracked: tracked);

/// What jj's bare push answers when it pushes `main` to each remote and skips the [skipped] refs there: one warning per
/// skipped ref, in the words of its row.
GitPushResult _skippingPush(Map<String, List<PushRef>> skipped) => pushResult(
  <String, List<PushRef>>{
    for (final MapEntry<String, List<PushRef>>(key: remote, value: refs) in skipped.entries)
      remote: <PushRef>[pushRef('main', status: PushRefStatus.pushed), ...refs],
  },
  recorded: true,
  warnings: <ZanshinWarning>[
    for (final PushRef ref in skipped.values.expand((refs) => refs))
      if (ref.refusal case final PushRefusal refusal)
        ZanshinWarning(code: ZanshinWarningCode.pushRefSkipped, message: refusal.message)
      else
        ZanshinWarning(code: ZanshinWarningCode.pushCommitSkipped, message: ref.rejection!.message),
  ],
);

/// The row of a [kind] that jj's bare push skips on [remote] for [reason], in jj's words (`classify`,
/// crates/zanshin-jj/src/push.rs).
PushRef _skipped(
  String name,
  PushRefusalKind reason, {
  PushRefKind kind = PushRefKind.bookmark,
  String remote = 'origin',
}) {
  final String word = kind.name;
  final String title = switch (kind) {
    PushRefKind.bookmark => 'Bookmark',
    PushRefKind.tag => 'Tag',
  };
  final (String message, PushActionKind? actionKind) = switch (reason) {
    PushRefusalKind.localConflicted => ('$title $name is conflicted', null),
    PushRefusalKind.remoteConflicted => ('$title $name@$remote is conflicted', null),
    PushRefusalKind.remoteUntracked => ('Non-tracking remote $word $name@$remote exists', null),
    PushRefusalKind.newRemote => ('Refusing to create new remote $word $name@$remote', PushActionKind.add),
    PushRefusalKind.deleted => ('Refusing to push deleted $word $name', PushActionKind.delete),
  };
  return pushRef(
    name,
    kind: kind,
    path: PushPath.skip,
    actionKind: actionKind,
    refusal: PushRefusal(kind: reason, message: message),
  );
}

/// The row of a [kind] that jj's bare push skips for [reasons] of its commit, whose id is the digit [commit] repeated,
/// in jj's words (`Rejected::skipped`, crates/zanshin-jj/src/push.rs).
PushRef _notReady(
  String name, {
  List<PushRejectReason> reasons = const <PushRejectReason>[PushRejectReason.noDescription],
  PushRefKind kind = PushRefKind.bookmark,
  String commit = 'c',
}) {
  final List<String> words = rejected(reasons).reasons;
  return pushRef(
    name,
    kind: kind,
    path: PushPath.skip,
    rejection: PushCommitRejection(
      commitId: commit * 40,
      reasons: words,
      reasonKinds: reasons,
      message: "Won't push ${kind.name} $name: commit ${commit * 12} ${words.join(' and ')}",
    ),
  );
}

void _twoRemotes(FakeRemoteSync sync) => sync
  ..fetchRemoteNames = <String>['origin', 'upstream']
  ..names = <String>['origin', 'upstream'];
