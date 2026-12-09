// SPDX-License-Identifier: MIT

// The remote check as the user meets it: the island's Reload and Fetch, the toasts and the badge over a scripted port.

import 'dart:async';

import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_source.dart' show GraphLoad;
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart' show PushSheetPhase;
import 'package:zanshin/src/features/sync/remote_sync.dart' show PushMode, PushRequest;
import 'package:zanshin/src/features/sync/sync_island.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show RemotePollSetting;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/fake_bookmark_list.dart' show bookmarkLayout;
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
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
  _Rig._(this.tester, RemotePollSetting poll, ProjectRefresh? refresh) : poll = ValueNotifier(poll) {
    graph.init(source);
    _refresh = refresh;
  }

  final WidgetTester tester;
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
  var _closed = false;

  Object? get badge => button('sync-fetch').badge;

  /// The toasts on screen.
  List<(ZsToastTone, String)> get said => <(ZsToastTone, String)>[
    for (final ZsToast toast in tester.widgetList<ZsToast>(find.byType(ZsToast)))
      (toast.tone, toast.message.toPlainText()),
  ];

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
    model.dispose();
    graph.dispose();
  }

  Future<void> _start() async {
    model = SyncModel(
      sync: sync,
      graph: graph,
      toasts: toasts,
      pollSetting: () => poll.value,
      pollChanged: Listenable.merge(<Listenable>[poll, sessionChanged]),
      refresh: _refresh,
      leaving: leaving,
    );
    await tester.pumpWidget(
      shellHost(
        Column(
          children: <Widget>[
            SyncIsland(onReload: () => unawaited(model.reload()), sync: model),
            SizedBox(width: 720, height: 600, child: ShellToastView(toasts: toasts)),
          ],
        ),
      ),
    );
    await settle();
  }

  Future<void> _dispose() async {
    await closeProject();
    toasts.dispose();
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
        expect((rig.toasts.current?.warned, rig.toasts.current?.kind), (true, ShellToastKind.syncReloadReadFailed));
        expect(rig.badge, 6);

        // Both refuse: each on a line of its own; the second warning takes the first one's place.
        rig.sync.changesErrors['origin'] = gitRefusal('fatal: no route to host\n');
        await rig.click('graph.reload');
        await tester.pump(const Duration(milliseconds: 400));
        expect(rig.said, <(ZsToastTone, String)>[
          (
            ZsToastTone.warn,
            'Could not check origin: fatal: no route to host\nCould not check upstream: $_denied',
          ),
        ]);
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
        (ZsToastTone.warn, "Reload could not read the project's state · 4 bookmarks changed on origin"),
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
            'Push stopped. origin may already have taken some refs; jj recorded none of them. A Fetch shows what '
                'origin has.',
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
      expect(rig.sync.log, <String>['changes origin'], reason: 'a dry run behind the check would hold up every read');

      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.success, 'The remotes changed · Stopped checking the remotes'),
      ]);
      expect(rig.model.pushSheet!.remoteNames, <String>['origin', 'fork']);
    });

    _islandTest('with the Push window open and the graph at a new operation Reload can be stopped too', poll: _five, (
      tester,
      rig,
    ) async {
      rig.model.openPush();
      await rig.settle();
      rig.source.hold = true;
      rig.sync
        ..changesGate = Completer<void>()
        ..fetchRemotesGate = Completer<void>();
      unawaited(rig.model.poll());
      await rig.click('graph.reload');
      expect(rig.heard('graph.reload').$1, 'Reload');
      // The graph lands before Reload's other reads are done; the window plans again, behind the check.
      rig.source.held.single.complete(GraphLoad(bookmarkLayout(rig.source.requests.last, op: 'op2')));
      await rig.settle();
      expect(rig.model.pushSheet!.phase, PushSheetPhase.loading);
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
      rig.sync.fetchRemotesGate!.complete();
      await rig.settle();
      expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));

      await rig.click('graph.reload');
      expect(rig.said, <(ZsToastTone, String)>[
        (ZsToastTone.success, 'The graph is at a new operation · Stopped checking the remotes'),
      ]);
      expect(rig.model.pushSheet!.phase, PushSheetPhase.ready);
    });

    for (final opened in <bool>[false, true]) {
      _islandTest(
        'Reload can be stopped too while a dry run of the Push window waits behind the check in the background; '
        'the window opened before the check: $opened',
        poll: _five,
        (tester, rig) async {
          rig.sync.pushAnswer = (_) => pushResult(<String, List<PushRef>>{
            'origin': <PushRef>[pushRef('main')],
          });
          if (opened) {
            rig.model.openPush();
            await rig.settle();
            expect(rig.model.pushSheet!.canPush, isTrue);
          }
          rig.sync
            ..log.clear()
            ..changesGate = Completer<void>();
          unawaited(rig.model.poll());
          await rig.settle();
          if (opened) {
            rig.model.pushSheet!.setMode(PushMode.all);
            expect(rig.model.pushSheet!.checking, isTrue);
          } else {
            rig.model.openPush();
          }
          await rig.settle();
          await rig.click('graph.reload');
          expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking));
          await rig.click('graph.reload');
          expect(rig.sync.log, contains('cancel changes origin'));
          expect(rig.button('graph.reload').busy, isFalse);
          expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.success, 'Stopped checking the remotes')]);
        },
      );
    }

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

      // The stop was that fetch's: the next one ends as ever when leaving cancels it.
      await rig.clear();
      rig.sync
        ..cancelTooLate = false
        ..fetchGate = Completer<void>();
      await rig.click('sync-fetch');
      rig.leaving.value++;
      await rig.settle();
      expect(rig.said, <(ZsToastTone, String)>[(ZsToastTone.error, 'Cancelled')]);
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
  ProjectRefresh? refresh,
}) => testWidgets(description, (tester) async {
  final SemanticsHandle semantics = tester.ensureSemantics();
  useShellWindow(tester);
  final rig = _Rig._(tester, poll, refresh);
  configure?.call(rig.sync);
  await rig._start();
  try {
    await body(tester, rig);
  } finally {
    await rig._dispose();
    semantics.dispose();
  }
});

RemoteRefChange _change(String name, [RemoteRefKind kind = RemoteRefKind.bookmark]) => RemoteRefChange(
  kind: kind,
  name: name,
  change: RemoteRefChangeKind.moved,
  oldCommitIds: const <String>['a'],
  newCommitId: 'b',
);

List<RemoteRefChange> _changes({int bookmarks = 0, int tags = 0}) => <RemoteRefChange>[
  for (var i = 0; i < bookmarks; i++) _change('b$i'),
  for (var i = 0; i < tags; i++) _change('v$i', RemoteRefKind.tag),
];

void _twoRemotes(FakeRemoteSync sync) => sync
  ..fetchRemoteNames = <String>['origin', 'upstream']
  ..names = <String>['origin', 'upstream'];
