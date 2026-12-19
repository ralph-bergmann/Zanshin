// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/l10n/app_localizations_en.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_canvas.dart';
import 'package:zanshin/src/features/graph/graph_card.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart';
import 'package:zanshin/src/features/graph/graph_drag.dart';
import 'package:zanshin/src/features/graph/graph_inspector.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_move_sheet.dart';
import 'package:zanshin/src/features/graph/graph_name_sheet.dart';
import 'package:zanshin/src/features/graph/graph_ref_popover.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_toasts.dart';
import 'package:zanshin/src/features/graph/graph_view.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/immutable_reasons.dart';
import 'package:zanshin/src/features/graph/inspector_viewed_store.dart';
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/render_graph_card.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart' show DiffContext;
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_bookmark_list.dart';
import '../../helpers/fake_graph_drops.dart';
import '../../helpers/fake_window_actions.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/immutable_refusal.dart';
import '../../helpers/peek_ids.dart' show recordAnnouncements;
import '../../helpers/scripted_graph_source.dart';
import '../../helpers/shell_host.dart';
import 'graph_harness.dart';

final _en = AppLocalizationsEn();

const _at = 'wwwwwwwwwwww';
// The fixture card of test-fixtures/commands/card-menu.txt: unique prefix 2, shown as `kmnvxoqp`.
const _b = 'kmnvxoqpzzzzzzzzzzzzzzzzzzzzzzzz';
const _side = 'ssssssssssss';
const _empty = 'aaaaaaaaaaaa';
const _merge = 'mmmmmmmmmmmm';
const _imm = 'iiiiiiiiiiii';
const _immChild = 'jjjjjjjjjjjj';
const _root = 'zzzzzzzzzzzz';
const _immParent = 'kkkkkkkkkkkk';
const _onImm = 'pppppppppppp';
// A divergent change's card and a hidden commit's card: jj's layout keys each by its commit id, not its change id.
const _div = 'd0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0';
const _hid = 'e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0';

const _keys = <String>[_at, _b, _side, _empty, _merge, _imm, _immChild, _root, _immParent, _onImm, _div, _hid];

/// The change id of each card keyed by its commit id.
const _changeOf = <String, String>{_div: 'vvvvvvvvvvvv', _hid: 'hhhhhhhhhhhh'};

void main() {
  setUpIconRegistry();

  group('graphCardMenuEntries', () {
    test('a mutable change: the rows, each command with the short id', () {
      final List<ZsMenuEntry> entries = _menu(_b);
      expect(_shape(entries), <String>[
        'New change on top',
        'Insert after',
        'Insert before',
        '—',
        'Edit',
        'Describe…',
        'Squash into parent',
        'Absorb into ancestors',
        'Copy',
        '—',
        'Revert',
        'Abandon',
        '—',
        'Create bookmark here…',
        'Create tag here…',
      ]);
      expect(_items(entries).every((i) => i.enabled), isTrue);
      expect(_row(entries, 'Absorb into ancestors').cmd, 'jj absorb --from kmnvxoqp');
      expect(_row(entries, 'Absorb into ancestors').icon, ZI.squashInto);
      expect(_row(entries, 'Revert').cmd, 'jj revert -r kmnvxoqp -B @', reason: 'B is an ancestor of @');
      expect(_row(entries, 'Abandon').danger, isTrue);
      expect(_row(entries, 'Copy').submenu!.map((e) => (e as ZsMenuItem).label), <String>['Change ID', 'Description']);
      expect(_row(entries, 'Copy').cmd, isNull);
    });

    // A divergent card and a hidden one are keyed by their commit id: their rows run on it.
    for (final key in <String>[_b, _div, _hid]) {
      test('every enabled row runs its action with the full key, field by field ($key)', () {
        final ran = <GraphAction>[];
        final described = <String>[];
        final List<ZsMenuEntry> entries = _menu(key, run: ran.add, onDescribe: described.add);
        for (final ZsMenuItem item in _items(entries)) {
          if (item.submenu == null && item.enabled) {
            item.onSelected!();
          }
        }
        expect(described, <String>[key]);
        // Revert lands below @: only B is in @'s history.
        // `jj new <id>` prints the same with `parents` and with `revsets`: only the fields tell them apart.
        expect(ran, <Matcher>[
          _isNew(parents: <String>[key]),
          _isNew(insertAfter: <String>[key]),
          _isNew(insertBefore: <String>[key]),
          isA<GraphEdit>().having((a) => a.id, 'id', key),
          isA<GraphSquash>()
              .having((a) => a.revision, 'revision', key)
              .having((a) => a.from, 'from', isEmpty)
              .having((a) => a.into, 'into', isNull),
          isA<GraphAbsorb>().having((a) => a.id, 'id', key),
          if (key == _b) isA<GraphRevert>().having((a) => a.id, 'id', key),
          isA<GraphAbandon>().having((a) => a.ids, 'ids', <String>[key]),
        ]);
      });
    }

    test('a card keyed by its commit id shows its change id with /n in each command', () {
      for (final (key, short) in const <(String, String)>[(_div, 'vvvvvvvv/1'), (_hid, 'hhhhhhhh/2')]) {
        final List<ZsMenuEntry> entries = _menu(key);
        expect(_row(entries, 'New change on top').cmd, 'jj new $short', reason: key);
        expect(_row(entries, 'Abandon').cmd, 'jj abandon $short', reason: key);
      }
    });

    test('with onSquash, Squash into parent calls it with the key instead of running (Story 10.25)', () {
      final ran = <GraphAction>[];
      final squashed = <String>[];
      final ZsMenuItem row = _row(_menu(_b, run: ran.add, onSquash: squashed.add), 'Squash into parent');
      expect(row.cmd, 'jj squash -r kmnvxoqp');
      row.onSelected!();
      expect(squashed, <String>[_b]);
      expect(ran, isEmpty);
    });

    test('@: Edit and Revert disabled with their reasons', () {
      final List<ZsMenuEntry> entries = _menu(_at);
      expect(_row(entries, 'Edit').enabled, isFalse);
      expect(_row(entries, 'Edit').tooltip, 'Already the working copy');
      expect(_row(entries, 'Revert').enabled, isFalse);
      expect(_row(entries, 'Revert').tooltip, 'The revert lands below @ — @ itself can’t be reverted');
      expect(_row(entries, 'Abandon').enabled, isTrue);
    });

    test("Revert: off outside @'s history and on an empty change", () {
      expect(_row(_menu(_side), 'Revert').tooltip, 'The revert lands below @ — only changes in @’s history');
      expect(_row(_menu(_empty), 'Revert').tooltip, 'Nothing to revert — the change is empty');
    });

    test('Squash: off on a merge and on an immutable parent', () {
      expect(_row(_menu(_merge), 'Squash into parent').tooltip, 'A merge has more than one parent');
      expect(_row(_menu(_onImm), 'Squash into parent').tooltip, 'The parent is immutable');
      expect(_row(_menu(_b), 'Squash into parent').tooltip, isNull);
    });

    test('Absorb into ancestors carries no preview: on where Squash is off (Story 10.36)', () {
      for (final key in <String>[_merge, _onImm, _at]) {
        expect(_row(_menu(key), 'Absorb into ancestors').enabled, isTrue, reason: key);
      }
    });

    test('an immutable change: the locked menu; Insert after only without an immutable child', () {
      final List<ZsMenuEntry> entries = _menu(_imm, immutableReason: 'trunk()');
      expect(_shape(entries), <String>[
        'New change on top',
        'Insert after',
        'Revert',
        '—',
        'note: Immutable · trunk()',
        'Immutable commits…',
        '—',
        'Create bookmark here…',
        'Create tag here…',
      ]);
      expect(_row(entries, 'Revert').enabled, isTrue, reason: 'an immutable ancestor of @');
      expect((entries[4] as ZsMenuNote).leading, isNotNull);
      expect(_row(entries, 'Immutable commits…').enabled, isFalse, reason: 'no window actions');
      expect(_row(entries, 'Immutable commits…').icon, ZI.settings);
      var opened = 0;
      final ZsMenuItem open = _row(_menu(_imm, onImmutableCommits: () => opened++), 'Immutable commits…');
      expect(open.enabled, isTrue);
      open.onSelected!();
      expect(opened, 1, reason: "Story 11.7: Settings' Immutable commits page");
      expect(_shape(_menu(_immParent, immutableReason: 'tags()')), <String>[
        'New change on top',
        'Revert',
        '—',
        'note: Immutable · tags()',
        'Immutable commits…',
        '—',
        'Create bookmark here…',
        'Create tag here…',
      ]);
      expect(_shape(_menu(_imm)), contains('note: Immutable'), reason: 'no reason known: the bare word');
    });

    test('Story 10.45: the last group creates a bookmark or a tag through the name sheet; disabled without one', () {
      for (final key in <String>[_b, _imm]) {
        final asked = <GraphNameRequest>[];
        final List<ZsMenuEntry> entries = _menu(key, ask: (r) => asked.add(r as GraphNameRequest));
        final ZsMenuItem bookmark = _row(entries, 'Create bookmark here…');
        final ZsMenuItem tag = _row(entries, 'Create tag here…');
        expect((bookmark.icon, bookmark.identifier), (ZI.bookmark, 'card-menu-create-bookmark'), reason: key);
        expect((tag.icon, tag.identifier), (ZI.tag, 'card-menu-create-tag'), reason: key);
        final short = key == _b ? 'kmnvxoqp' : 'iiiiiiii';
        expect((bookmark.cmd, tag.cmd), (null, null), reason: 'the name sheet shows the live command');
        bookmark.onSelected!();
        tag.onSelected!();
        expect(asked.map((r) => r.title), <String>['Create bookmark here', 'Create tag here']);
        expect(asked.map((r) => r.label), <String>['Bookmark name', 'Tag name']);
        expect(asked.first.action('x', key), isA<GraphBookmarkCreate>().having((a) => a.revision, 'revision', key));
        expect(asked[1].action('v9', short).command, 'jj tag set v9 -r $short');
      }
      final ZsMenuItem without = _row(
        graphCardMenuEntries(_en, _l, _node(_b), blocked: null, run: (_) {}),
        'Create tag here…',
      );
      expect(without.enabled, isFalse, reason: 'no name sheet');
    });

    test('the root: New change on top only', () {
      final List<ZsMenuEntry> rootMenu = _menu(_root);
      expect(_shape(rootMenu), <String>['New change on top']);
      expect(_row(rootMenu, 'New change on top').cmd, 'jj new zzzzzzzz');
    });

    test('busy or stale: every jj row disabled with the reason; nothing runs; Copy stays on', () {
      final ran = <GraphAction>[];
      for (final key in <String>[_b, _imm, _root]) {
        for (final ZsMenuItem item in _items(_menu(key, blocked: 'Another action is running', run: ran.add))) {
          if (item.label == 'Copy') {
            expect(item.enabled, isTrue, reason: 'read-only');
            expect(item.submenu!.every((e) => (e as ZsMenuItem).enabled), isTrue);
            continue;
          }
          if (item.label == 'Immutable commits…') {
            // Opens Settings, no jj action; enabled whenever the window actions are there.
            continue;
          }
          expect(item.enabled, isFalse, reason: '$key ${item.label}');
          expect(item.tooltip, 'Another action is running', reason: '$key ${item.label}');
        }
      }
      expect(ran, isEmpty);
    });

    test('Copy › Change ID and Description write the full id and description; Description waits for content', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final copied = <String?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map<Object?, Object?>)['text'] as String?);
          }
          return null;
        },
      );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final List<ZsMenuEntry> copy = _row(_menu(_b), 'Copy').submenu!;
      _row(copy, 'Change ID').onSelected!();
      _row(copy, 'Description').onSelected!();
      await Future<void>.delayed(Duration.zero);
      expect(copied, <String>[_b, 'about $_b\n']);

      final GraphLayout bare = handLayout(<(String, int, int)>[(_b, 0, 0)], changeIds: const <String>[_b]);
      final ZsMenuItem description = _row(
        _row(graphCardMenuEntries(_en, bare, 0, blocked: null, run: (_) {}), 'Copy').submenu!,
        'Description',
      );
      expect(description.enabled, isFalse, reason: 'no content yet');
    });
  });

  group('graphBookmarkMenuEntries', () {
    test('a local bookmark: Rename…, Move to…, Delete; the remote row waits for the read; git is left out', () {
      final List<ZsMenuEntry> entries = _popover();
      expect(_shape(entries), <String>['b-mark', 'b-mark@origin', '—', 'Create bookmark here…', 'Move existing here…']);
      expect(_row(entries, 'b-mark').mono, isTrue);
      expect(_shape(_row(entries, 'b-mark').submenu!), <String>['Rename…', 'Move to…', 'Delete']);
      expect(_row(entries, 'b-mark@origin').enabled, isFalse);
      expect(_row(entries, 'b-mark@origin').tooltip, 'Reading bookmarks…');
    });

    test('Track for an untracked remote, Untrack for a tracked one; Delete', () {
      final ran = <GraphAction>[];
      final List<ZsMenuEntry> untracked = _popover(bookmarks: _rows(tracked: false), run: ran.add);
      final ZsMenuItem track = _row(_row(untracked, 'b-mark@origin').submenu!, 'Track');
      track.onSelected!();
      expect(
        ran.single,
        isA<GraphBookmarkTrack>().having((a) => a.name, 'name', 'b-mark').having((a) => a.remote, 'remote', 'origin'),
      );
      final List<ZsMenuEntry> tracked = _popover(bookmarks: _rows(tracked: true), run: ran.add);
      expect(_shape(_row(tracked, 'b-mark@origin').submenu!), <String>['Untrack']);
      _row(_row(untracked, 'b-mark').submenu!, 'Delete').onSelected!();
      expect(ran.last, isA<GraphBookmarkDelete>().having((a) => a.names, 'names', <String>['b-mark']));
    });

    test('Story 10.44: with the delete flow, Delete… hands the name over; a failed read or a block disables it', () {
      final deleted = <String>[];
      final ran = <GraphAction>[];
      ZsMenuItem delete({required bool readFailed, String? blocked}) => _row(
        _row(
          graphBookmarkMenuEntries(
            _en,
            _l,
            _node(_b),
            blocked: blocked,
            run: ran.add,
            bookmarks: readFailed ? null : _rows(tracked: true),
            readFailed: readFailed,
            ask: (_) {},
            delete: deleted.add,
          ),
          'b-mark',
        ).submenu!,
        'Delete…',
      );
      final ZsMenuItem item = delete(readFailed: false);
      expect((item.enabled, item.cmd, item.danger), (true, 'jj bookmark delete b-mark', true));
      item.onSelected!();
      expect(deleted, <String>['b-mark']);
      expect(ran, isEmpty, reason: 'the flow runs it');
      final ZsMenuItem failed = delete(readFailed: true);
      expect((failed.enabled, failed.tooltip), (false, 'Couldn’t read the bookmarks'));
      final ZsMenuItem stale = delete(readFailed: false, blocked: 'stale');
      expect((stale.enabled, stale.tooltip), (false, 'stale'));
    });

    test('Create… asks for a name; the action names the change', () {
      final GraphNameRequest create = _nameRequest('create');
      expect(create.title, 'Create bookmark here');
      expect(create.action('x', _b), isA<GraphBookmarkCreate>().having((a) => a.revision, 'revision', _b));
    });

    test(
      'Story 10.46: Rename… and Create… take a ref name, Move to… a revision; Move existing here… asks the picker',
      () {
        expect(_nameRequest('rename').refName, isTrue);
        expect(_nameRequest('create').refName, isTrue);
        expect(_nameRequest('moveTo').refName, isFalse);
        expect(_requests()['moveHere'], isA<GraphMoveRequest>().having((r) => r.tag, 'tag', false));
      },
    );

    test('a failed read: the remote row disabled with the failure', () {
      final ZsMenuItem remote = _row(
        graphBookmarkMenuEntries(
          _en,
          _l,
          _node(_b),
          blocked: null,
          run: (_) {},
          bookmarks: null,
          readFailed: true,
          ask: (_) {},
        ),
        'b-mark@origin',
      );
      expect(remote.enabled, isFalse);
      expect(remote.tooltip, 'Couldn’t read the bookmarks');
    });

    test('busy: every row disabled', () {
      for (final ZsMenuItem item in _items(_popover(bookmarks: _rows(tracked: false), blocked: 'stale'))) {
        expect(item.enabled, isFalse, reason: item.label);
        expect(item.tooltip, 'stale');
      }
    });
  });

  group('graphTagMenuEntries (Story 10.45)', () {
    final GraphLayout tagged = handLayout(
      <(String, int, int)>[(_b, 0, 0)],
      changeIds: const <String>[_b],
      prefixLengths: const <int>[2],
      tags: const <List<GraphRef>>[
        <GraphRef>[
          GraphRef('v1'),
          GraphRef('v2'),
          GraphRef('v1', remote: 'origin'),
          GraphRef('v1', remote: 'git'),
        ],
      ],
    );
    final tagRows = <Bookmark>[
      localRow('v1', _b),
      remoteRow('v1', 'origin', _b),
      remoteRow('v1', 'git', _b),
      localRow('v2', _b),
      remoteRow('v2', 'upstream', null, tracked: false),
    ];

    List<ZsMenuEntry> tags({
      List<Bookmark>? rows,
      bool readFailed = false,
      String? blocked,
      ValueChanged<GraphAction>? run,
      ValueChanged<GraphSheetRequest>? ask,
      ValueChanged<String>? delete,
    }) => graphTagMenuEntries(
      _en,
      tagged,
      0,
      blocked: blocked,
      run: run ?? (_) {},
      tags: rows,
      readFailed: readFailed,
      ask: ask ?? (_) {},
      delete: delete,
    );

    test('a row per local tag with its state, the remote tag (not git), then Create and Move', () {
      final List<ZsMenuEntry> entries = tags(rows: tagRows);
      expect(_shape(entries), <String>['v1', 'v2', 'v1@origin', '—', 'Create tag here…', 'Move existing here…']);
      expect(_row(entries, 'v1').shortcut, 'on origin');
      expect(_row(entries, 'v2').shortcut, 'local only', reason: 'a remote row without a target holds nothing');
      expect(_row(entries, 'v1').mono, isTrue);
      expect(_row(entries, 'v1').identifier, 'tag-menu-v1');
      expect(_items(entries).every((i) => i.enabled), isTrue);
    });

    test('while the read is pending "Reading tags…", after a failure the failure; Delete… then off', () {
      final List<ZsMenuEntry> pending = tags(delete: (_) {});
      expect(_row(pending, 'v1').shortcut, 'Reading tags…');
      expect(_row(pending, 'v1@origin').enabled, isFalse);
      expect(_row(_row(pending, 'v1').submenu!, 'Delete…').enabled, isTrue, reason: 'the flow reads first');
      final List<ZsMenuEntry> failed = tags(readFailed: true, delete: (_) {});
      expect(_row(failed, 'v2').shortcut, 'Couldn’t read the tags');
      final ZsMenuItem delete = _row(_row(failed, 'v1').submenu!, 'Delete…');
      expect((delete.enabled, delete.tooltip), (false, 'Couldn’t read the tags'));
    });

    test('Delete… goes to the delete flow, or runs jj tag delete without one', () {
      final deleted = <String>[];
      final ran = <GraphAction>[];
      final ZsMenuItem flow = _row(_row(tags(rows: tagRows, delete: deleted.add), 'v1').submenu!, 'Delete…');
      expect((flow.cmd, flow.danger, flow.identifier), ('jj tag delete v1', true, 'tag-menu-delete'));
      flow.onSelected!();
      expect(deleted, <String>['v1']);
      _row(_row(tags(rows: tagRows, run: ran.add), 'v2').submenu!, 'Delete…').onSelected!();
      expect(ran.single, isA<GraphTagDelete>().having((a) => a.names, 'names', <String>['v2']));
    });

    test('Track or Untrack the remote tag as the read says', () {
      final ran = <GraphAction>[];
      _row(_row(tags(rows: tagRows, run: ran.add), 'v1@origin').submenu!, 'Untrack').onSelected!();
      final GraphAction untrack = ran.last;
      expect(untrack.command, 'jj tag untrack v1@origin');
      final untracked = <Bookmark>[localRow('v1', _b), remoteRow('v1', 'origin', _b, tracked: false)];
      _row(_row(tags(rows: untracked, run: ran.add), 'v1@origin').submenu!, 'Track').onSelected!();
      final GraphAction track = ran.last;
      expect(track.command, 'jj tag track v1@origin');
    });

    test('Create tag here… asks for a name (jj tag set -r), Move existing here… for the tag picker', () {
      final asked = <GraphSheetRequest>[];
      final List<ZsMenuEntry> entries = tags(rows: tagRows, ask: asked.add);
      _row(entries, 'Create tag here…').onSelected!();
      _row(entries, 'Move existing here…').onSelected!();
      final create = asked.first as GraphNameRequest;
      expect((create.title, create.refName), ('Create tag here', true));
      expect(create.action('v9', 'kmnvxoqp').command, 'jj tag set v9 -r kmnvxoqp');
      expect(asked[1], isA<GraphMoveRequest>().having((r) => r.tag, 'tag', true));
    });

    test('busy: every row disabled with the reason', () {
      for (final ZsMenuItem item in _items(tags(rows: tagRows, blocked: 'stale'))) {
        expect((item.enabled, item.tooltip), (false, 'stale'), reason: item.label);
      }
    });
  });

  test("a remote bookmark's and a remote tag's row shows the name without quotes; its command keeps jj's", () {
    const refs = <GraphRef>[GraphRef('fix/#123', remote: 'origin'), GraphRef('foo--bar', remote: 'origin')];
    final GraphLayout layout = handLayout(
      <(String, int, int)>[(_b, 0, 0)],
      changeIds: const <String>[_b],
      refs: const <List<GraphRef>>[refs],
      tags: const <List<GraphRef>>[refs],
    );
    final rows = <Bookmark>[for (final GraphRef ref in refs) remoteRow(ref.name, 'origin', _b, tracked: false)];
    for (final (String kind, List<ZsMenuEntry> entries) in <(String, List<ZsMenuEntry>)>[
      (
        'bookmark',
        graphBookmarkMenuEntries(_en, layout, 0, blocked: null, run: (_) {}, bookmarks: rows, ask: (_) {}),
      ),
      ('tag', graphTagMenuEntries(_en, layout, 0, blocked: null, run: (_) {}, tags: rows, ask: (_) {})),
    ]) {
      expect(_shape(entries).take(2), <String>['fix/#123@origin', 'foo--bar@origin'], reason: kind);
      expect(
        _row(_row(entries, 'fix/#123@origin').submenu!, 'Track').cmd,
        '''jj $kind track '"fix/#123"@origin\'''',
      );
    }
  });

  test('test-fixtures/commands/card-menu.txt holds the commands the menu, the popover and the sheets show', () {
    final List<ZsMenuEntry> menu = _menu(_b);
    final List<ZsMenuEntry> untrackedPopover = _popover(bookmarks: _rows(tracked: false));
    final ZsMenuItem local = _row(untrackedPopover, 'b-mark');
    const short = 'kmnvxoqp';
    // Story 10.45: the card menu's Create tag here….
    final tagSheets = <GraphSheetRequest>[];
    _row(_menu(_b, ask: tagSheets.add), 'Create tag here…').onSelected!();
    final commands = <String>[
      for (final ZsMenuItem item in _items(menu))
        if (item.cmd case final String cmd) cmd,
      _row(local.submenu!, 'Delete').cmd!,
      _row(_row(untrackedPopover, 'b-mark@origin').submenu!, 'Track').cmd!,
      _row(_row(_popover(bookmarks: _rows(tracked: true)), 'b-mark@origin').submenu!, 'Untrack').cmd!,
      for (final name in const <String>['feature/x', 'fix/#123', 'ü'])
        _nameRequest('rename').action(name, short).command,
      _nameRequest('moveTo').action('@', short).command,
      _nameRequest('create').action('ü', short).command,
      // Story 10.46: the move picker's command, the same in every direction.
      graphMoveAction(tag: false, name: 'b-mark', id: short).command,
      (tagSheets.single as GraphNameRequest).action('ü', short).command,
      graphMoveAction(tag: true, name: 'v1', id: short).command,
    ];
    final List<String> lines = File('../test-fixtures/commands/card-menu.txt').readAsLinesSync();
    expect(commands, lines);
  });

  group('in the graph', () {
    late ScriptedGraphSource source;
    late GraphViewModel model;
    late _Actions actions;
    InspectorViewModel? inspector;
    GraphToasts? graphToasts;
    late Widget view;
    const ZsMotion m = ZsMotion.full;

    Future<void> pump(
      WidgetTester tester, {
      GraphRefsRead? bookmarks,
      AppWindowActions? windowActions,
      GraphDeleteBookmark? deleteBookmark,
      GraphRefsRead? tags,
      GraphDeleteBookmark? deleteTag,
      GraphTagUnsigned? tagUnsigned,
      bool textShortcuts = false,
      GraphDrops? drops,
      ImmutableReasons? reasons,
      List<String>? changeIds,
      ShellToasts? toasts,
    }) async {
      source = ScriptedGraphSource(respond: (_) => _layout(changeIds: changeIds));
      actions = _Actions();
      model = GraphViewModel()
        ..init(source, actions: actions, drops: drops, clock: () => DateTime.utc(2026, 10, 30, 12));
      graphToasts = toasts == null ? null : GraphToasts(model, toasts);
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_card_menu');
      addTearDown(() => dir.deleteSync(recursive: true));
      final SettingsStore settings = await SettingsStore.load(File('${dir.path}/settings.json'));
      inspector = InspectorViewModel(
        graph: model,
        details: _Details(),
        viewed: ProjectViewedStore(settings, '/r'),
        settings: settings,
      );
      tester.view
        ..physicalSize = surface
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      view = GraphView(
        model: model,
        inspectorModel: inspector,
        bookmarks: bookmarks,
        deleteBookmark: deleteBookmark,
        tags: tags,
        deleteTag: deleteTag,
        tagUnsigned: tagUnsigned,
      );
      // Unwrapped without reasons or toasts: some tests pump `shellHost(view)` again and must find the same tree.
      Widget scoped = reasons == null ? view : ImmutableReasonScope(reasons: reasons, child: view);
      if (toasts != null) {
        // The project window shows the graph's toasts over it, as here.
        scoped = BackdropGroup(
          child: Stack(
            children: <Widget>[
              scoped,
              Center(
                child: ListenableBuilder(
                  listenable: toasts,
                  builder: (context, _) => toasts.occupied ? ShellToastView(toasts: toasts) : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
      }
      final Widget host = shellHost(
        windowActions == null ? scoped : AppWindowActionsScope(actions: windowActions, child: scoped),
      );
      // The app's WidgetsApp brings the text shortcuts (⌘V); the shell host does not.
      await tester.pumpWidget(textShortcuts ? DefaultTextEditingShortcuts(child: host) : host);
      await tester.pump();
      await tester.pump();
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      graphToasts?.dispose();
      inspector?.dispose();
      model.dispose();
    }

    GraphCardController cards(WidgetTester tester) => tester.widget<GraphCanvas>(find.byType(GraphCanvas)).cards;

    Finder card(String key) =>
        find.byWidgetPredicate((w) => w is GraphCard && w.layout.keyOf(w.node) == key, skipOffstage: false);

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(m.durMenu);
      await tester.pump(m.durExit);
    }

    /// A command in a terminal wrote [operationId], and the graph lands at it with [layout], the same graph by default.
    Future<void> landAt(WidgetTester tester, String operationId, {RecordedGraphLayout? layout}) async {
      source
        ..respond = ((_) => layout ?? _layout(operationId: operationId))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await tester.pump();
      await tester.pump();
      expect(model.layout?.operationId, operationId);
    }

    /// The confirm button of the open name popover.
    ZsButton confirm(WidgetTester tester) =>
        tester.widget<ZsButton>(find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'name-sheet-confirm'));

    testWidgets('a right-click opens the menu at the pointer; Esc closes it and clears menuOpen', (tester) async {
      await pump(tester);
      // @, the top card: its menu fits below the pointer.
      final Offset at = tester.getCenter(card(_at));
      await tester.tapAt(at, buttons: kSecondaryButton);
      await settle(tester);
      final GraphCardController cardsOpen = cards(tester);
      expect(cardsOpen.menuOpen.value, _at);
      final Finder insertBefore = find.text('Insert before');
      expect(insertBefore, findsOneWidget);
      expect(find.text('about $_at'), findsOneWidget, reason: 'the subject heads the menu');
      final Rect panel = tester.getRect(find.byType(ZsMenuMaterial));
      expect(panel.topLeft, at, reason: 'at the pointer');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(insertBefore, findsNothing);
      final GraphCardController cardsClosed = cards(tester);
      expect(cardsClosed.menuOpen.value, isNull);
      await finish(tester);
    });

    testWidgets('openMenu twice opens then closes; a scroll and a new selection close it', (tester) async {
      await pump(tester);
      final GraphCardController c = cards(tester);
      final ValueNotifier<String?> menuOpen = c.menuOpen;
      final Finder insertBefore = find.text('Insert before');
      // @, the top card: its menu fits below the anchor.
      final more = Rect.fromCenter(center: tester.getCenter(card(_at)), width: 18, height: 18);
      c.openMenu(_b, more);
      await settle(tester);
      expect(insertBefore, findsOneWidget);
      expect(tester.getRect(find.byType(ZsMenuMaterial)).top, more.bottom + 4, reason: 'below the anchor');
      c.openMenu(_b, more);
      await settle(tester);
      expect(insertBefore, findsNothing);
      expect(menuOpen.value, isNull);

      c.openMenu(_b, more);
      await settle(tester);
      // Over the graph beside the menu, which hangs from the anchor to the right.
      final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(more.bottomLeft + const Offset(-40, 60));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 40)));
      await settle(tester);
      expect(insertBefore, findsNothing);
      expect(menuOpen.value, isNull);

      c.openMenu(_b, more);
      await settle(tester);
      c.select(_side);
      await settle(tester);
      expect(insertBefore, findsNothing);
      await tester.pump(graphDoubleClickWindow);
      await finish(tester);
    });

    testWidgets("Story 11.7: an immutable card's Immutable commits… opens Settings on that page", (tester) async {
      final windows = FakeWindowActions();
      await pump(tester, windowActions: windows);
      cards(tester).openMenu(_imm, Rect.fromCenter(center: tester.getCenter(card(_imm)), width: 18, height: 18));
      await settle(tester);
      await tester.tap(find.text('Immutable commits…'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(windows.settings, <SettingsTarget?>[SettingsTarget.immutableCommits]);
      await finish(tester);
    });

    testWidgets("an immutable card's menu note names the reason once it is read; the bare word before", (tester) async {
      final answer = Completer<RevsetCounts>();
      final reasons = ImmutableReasons(
        readAlias: () async => 'trunk()', // l10n-ignore: jj revset
        counts: (operation, expressions, {required cap}) => answer.future,
      );
      await pump(tester, reasons: reasons);
      cards(tester).openMenu(_imm, Rect.fromCenter(center: tester.getCenter(card(_imm)), width: 18, height: 18));
      await settle(tester);
      expect(find.text('Immutable'), findsOneWidget, reason: 'before the reason has loaded');
      answer.complete(
        RevsetCounts(const <RevsetCount>[RevsetCount(n: 1, capped: false, error: null)], const <ZanshinWarning>[]),
      );
      await settle(tester);
      expect(find.text('Immutable · trunk()'), findsOneWidget);
      await finish(tester);
    });

    testWidgets("after a new operation the open menu shows the bare word until that operation's reason is read", (
      tester,
    ) async {
      final answers = <Completer<RevsetCounts>>[];
      final reasons = ImmutableReasons(
        readAlias: () async => 'trunk()', // l10n-ignore: jj revset
        counts: (operation, expressions, {required cap}) => (answers..add(Completer<RevsetCounts>())).last.future,
      );
      final RevsetCounts found = RevsetCounts(const <RevsetCount>[
        RevsetCount(n: 1, capped: false, error: null),
      ], const <ZanshinWarning>[]);
      await pump(tester, reasons: reasons);
      final GraphCardController c = cards(tester)
        ..openMenu(_imm, Rect.fromCenter(center: tester.getCenter(card(_imm)), width: 18, height: 18));
      await settle(tester);
      answers.last.complete(found);
      await settle(tester);
      expect(find.text('Immutable · trunk()'), findsOneWidget);
      source
        ..respond = ((_) => _layout(operationId: 'op2'))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await settle(tester);
      expect(model.layout?.operationId, 'op2');
      expect(c.menuOpen.value, _imm);
      expect(find.text('Immutable'), findsOneWidget, reason: "not the previous operation's reason");
      answers.last.complete(found);
      await settle(tester);
      expect(find.text('Immutable · trunk()'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Abandon runs GraphAbandon with the key and closes the menu; Describe… opens the form', (tester) async {
      await pump(tester);
      final GraphCardController c = cards(tester)
        ..openMenu(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 18, height: 18));
      await settle(tester);
      await tester.tap(find.text('Abandon'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(actions.ran.single, isA<GraphAbandon>().having((a) => a.ids, 'ids', <String>[_b]));
      expect(c.menuOpen.value, isNull);
      expect(find.text('Insert before'), findsNothing);
      await tester.pump();
      await tester.pump();

      c.openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 18, height: 18));
      await settle(tester);
      await tester.tap(find.text('Describe…'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(model.selected, _side);
      expect(inspector!.isOpen(_side), isTrue);
      await finish(tester);
    });

    testWidgets(
      "jj's refusal of Abandon shows in the warn toast; Abandon of a hidden card writes nothing and says so in "
      "the CLI's words",
      (tester) async {
        final toasts = ShellToasts();
        addTearDown(toasts.dispose);
        await pump(tester, toasts: toasts);
        final ZanshinFfiException refusal = immutableError();
        actions.refuse['jj abandon $_b'] = refusal;
        actions.noOp['jj abandon $_hid'] = 1;
        Future<void> abandon(String key) async {
          cards(tester).openMenu(key, Rect.fromCenter(center: tester.getCenter(card(key)), width: 18, height: 18));
          await settle(tester);
          await tester.tap(find.text('Abandon'));
          await tester.pump(m.durBlink);
          await tester.pump(m.durBlink);
          await settle(tester);
          await tester.pump(const Duration(milliseconds: 300));
        }

        await abandon(_b);
        expect(actions.ran.single, isA<GraphAbandon>().having((a) => a.ids, 'ids', <String>[_b]));
        expect(
          find.text(
            <String>['Commit 1234567890ab is immutable', ...refusal.hints].join('\n'),
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(toasts.current!.tone, ZsToastTone.warn);
        expect(await actions.headOpId(), 'op0', reason: 'a refusal writes nothing');

        await abandon(_hid);
        expect(actions.ran.last, isA<GraphAbandon>().having((a) => a.ids, 'ids', <String>[_hid]));
        expect(
          find.text('Skipping 1 revisions that are already hidden.\nNo revisions to abandon.', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Undo'), findsNothing, reason: 'nothing to undo');
        expect(await actions.headOpId(), 'op0', reason: 'a no-op writes nothing');
        await finish(tester);
      },
    );

    testWidgets('a tap on New change on top runs `jj new` with the card as its parent, not as a revset', (
      tester,
    ) async {
      await pump(tester);
      cards(tester).openMenu(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 18, height: 18));
      await settle(tester);
      await tester.tap(find.text('New change on top'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(actions.ran.last, _isNew(parents: <String>[_b]));
      await finish(tester);
    });

    testWidgets('Squash into parent goes through the inspector: it selects the change, asks the plan, squashes', (
      tester,
    ) async {
      await pump(tester);
      cards(tester).openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 18, height: 18));
      await settle(tester);
      await tester.tap(find.text('Squash into parent'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(model.selected, _side);
      expect((inspector!.details as _Details).plans, <String>[_side]);
      expect(actions.ran.single, isA<GraphSquash>().having((a) => a.revision, 'revision', _side));
      await finish(tester);
    });

    testWidgets("in the real fonts Revert's command reads in full and the menu stays within 360", (tester) async {
      await loadAppFonts(tester);
      await pump(tester);
      cards(tester).openMenu(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 18, height: 18));
      await settle(tester);
      const revert = 'jj revert -r kmnvxoqp -B @';
      expect(tester.renderObject<RenderParagraph>(find.text(revert)).didExceedMaxLines, isFalse);
      expect(tester.getSize(find.byType(ZsMenuMaterial)).width, lessThanOrEqualTo(360));
      await finish(tester);
    });

    testWidgets('an open menu closes when the window turns inactive and when the view size changes', (tester) async {
      await pump(tester);
      final GraphCardController c = cards(tester);
      final ValueNotifier<String?> menuOpen = c.menuOpen;
      final Finder menu = find.byType(ZsMenuMaterial);
      final Finder bCard = card(_b);
      final Offset bCentre = tester.getCenter(bCard);
      final more = Rect.fromCenter(center: bCentre, width: 18, height: 18);
      c.openMenu(_b, more);
      await settle(tester);
      expect(menu, findsOneWidget);
      await tester.pumpWidget(shellHost(view, appearance: const ZsAppearance(inactive: true)));
      await settle(tester);
      expect(menuOpen.value, isNull);
      expect(menu, findsNothing);

      await tester.pumpWidget(shellHost(view));
      await settle(tester);
      final Offset bCentreAfterRebuild = tester.getCenter(bCard);
      c.openMenu(_b, Rect.fromCenter(center: bCentreAfterRebuild, width: 18, height: 18));
      await settle(tester);
      expect(menu, findsOneWidget);
      tester.view.physicalSize = const Size(900, 640);
      await tester.pump();
      await settle(tester);
      expect(menuOpen.value, isNull);
      expect(menu, findsNothing);
      await finish(tester);
    });

    testWidgets("a reload whose layout lacks the open card's key closes its menu", (tester) async {
      await pump(tester);
      final GraphCardController c = cards(tester)
        ..openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 18, height: 18));
      await settle(tester);
      final Finder menu = find.byType(ZsMenuMaterial);
      expect(menu, findsOneWidget);
      source
        ..respond = ((_) => handLayout(
          <(String, int, int)>[(_at, 1, 0), (_root, 0, 0)],
          edges: const <(int, int)>[(0, 1)],
          workingCopy: 0,
          root: 1,
          flags: const <int>[0, RecordedGraphLayout.flagImmutable],
          operationId: 'op1',
        ))
        ..emit(const OpHeadsChangedEvent(0, <String>[]));
      await tester.pump();
      await tester.pump();
      await settle(tester);
      expect(c.menuOpen.value, isNull);
      expect(menu, findsNothing);
      await finish(tester);
    });

    testWidgets('Story 10.10: a local bookmark row of the popover drags; the popover closes, the drag goes on', (
      tester,
    ) async {
      await pump(tester, bookmarks: () async => _rows(tracked: false));
      final GraphCardController c = cards(tester)
        ..openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
      await settle(tester);
      final Offset row = tester.getCenter(find.text('b-mark'));
      final TestGesture mouse = await tester.startGesture(row, kind: PointerDeviceKind.mouse);
      await mouse.moveBy(const Offset(30, 30));
      await settle(tester);
      final GraphDrag drag = model.drag;
      expect(drag.payload, isA<GraphBookmarkDrag>().having((p) => p.name, 'name', 'b-mark'));
      expect(c.bookmarksOpen.value, isNull, reason: 'the drag start closes the popover');
      await mouse.moveBy(const Offset(30, 30));
      await tester.pump();
      expect(drag.active, isTrue, reason: 'the drag follows the mouse without its row');
      await mouse.up();
      await settle(tester);
      expect(drag.payload, isNull);
      expect(actions.ran, isEmpty);
      await finish(tester);
    });

    testWidgets('Story 10.44: the popover\'s Delete goes to the delete flow with the --all-remotes rows', (
      tester,
    ) async {
      final deleted = <(String, List<Bookmark>)>[];
      await pump(
        tester,
        bookmarks: () async => _rows(tracked: true),
        deleteBookmark: (name, rows) => deleted.add((name, rows)),
      );
      cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
      await settle(tester);
      await tester.tap(find.text('b-mark'));
      await settle(tester);
      await tester.tap(find.text('Delete…'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(deleted.single.$1, 'b-mark');
      expect(deleted.single.$2.map((b) => (b.name, b.kind is RemoteBookmark)), <(String, bool)>[
        ('b-mark', false),
        ('b-mark', true),
        ('at-mark', false),
      ]);
      expect(actions.ran, isEmpty, reason: 'the flow decides what runs');
      await finish(tester);
    });

    testWidgets('Story 10.44: Delete before the read lands waits for it; a failed read deletes nothing', (
      tester,
    ) async {
      var read = Completer<List<Bookmark>>();
      final deleted = <(String, List<Bookmark>)>[];
      await pump(
        tester,
        bookmarks: () => read.future,
        deleteBookmark: (name, rows) => deleted.add((name, rows)),
      );
      Future<void> tapDelete() async {
        cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
        await settle(tester);
        await tester.tap(find.text('b-mark'));
        await settle(tester);
        await tester.tap(find.text('Delete…'));
        await tester.pump(m.durBlink);
        await tester.pump(m.durBlink);
        await settle(tester);
      }

      await tapDelete();
      expect(deleted, isEmpty, reason: 'the read has not landed');
      read.complete(_rows(tracked: true));
      await tester.pump();
      expect(deleted.single.$1, 'b-mark');
      expect(
        deleted.single.$2
            .where((b) => b.kind is RemoteBookmark && (b.kind as RemoteBookmark).tracked)
            .map((b) => b.name),
        <String>['b-mark'],
        reason: 'the flow gets the tracked remote row',
      );

      deleted.clear();
      read = Completer<List<Bookmark>>();
      await tapDelete();
      read.completeError(const ZanshinFfiException('jj.io_error', 'disk'));
      await tester.pump();
      await tester.pump();
      expect(deleted, isEmpty);
      // The popover now knows the read failed: Delete is disabled with the failure, so a tap deletes nothing.
      await tapDelete();
      await tester.pump();
      expect(deleted, isEmpty);
      await finish(tester);
    });

    testWidgets('the popover: Track after the read; Create… asks in the name sheet and runs create', (tester) async {
      final read = Completer<List<Bookmark>>();
      await pump(tester, bookmarks: () => read.future);
      final GraphCardController c = cards(tester);
      final pill = Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16);
      c.openBookmarks(_b, pill);
      await settle(tester);
      expect(find.text('b-mark@origin'), findsOneWidget);
      read.complete(_rows(tracked: false));
      await tester.pump();
      await tester.tap(find.text('b-mark@origin'));
      await settle(tester);
      await tester.tap(find.text('Track'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await settle(tester);
      expect(actions.ran.single, isA<GraphBookmarkTrack>().having((a) => a.symbol, 'symbol', 'b-mark@origin'));
      expect(c.bookmarksOpen.value, isNull);
      await tester.pump();
      await tester.pump();

      c.openBookmarks(_b, pill);
      await settle(tester);
      await tester.tap(find.text('Create bookmark here…'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await tester.pump();
      await tester.pump(m.durPop);
      final Finder nameSheet = find.byType(GraphNameSheet);
      expect(nameSheet, findsOneWidget);
      final ZsButton confirm = tester.widget<ZsButton>(
        find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'name-sheet-confirm'),
      );
      expect(confirm.onPressed, isNull, reason: 'the field is empty');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark create … -r kmnvxoqp',
        reason: 'an empty field shows "…" where the name goes',
      );
      await tester.enterText(find.byType(EditableText), 'feature');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark create feature -r kmnvxoqp',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(
        actions.ran.last,
        isA<GraphBookmarkCreate>()
            .having((a) => a.names, 'names', <String>['feature'])
            .having((a) => a.revision, 'revision', _b),
      );
      expect(nameSheet, findsNothing);
      await finish(tester);
    });

    testWidgets('a divergent card: Create bookmark here… shows its change id with /n and runs on its commit', (
      tester,
    ) async {
      await pump(tester, bookmarks: () async => const <Bookmark>[]);
      cards(tester).openBookmarks(_div, Rect.fromCenter(center: tester.getCenter(card(_div)), width: 40, height: 16));
      await settle(tester);
      await tester.tap(find.text('Create bookmark here…'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await tester.pump();
      await tester.pump(m.durPop);
      await tester.enterText(find.byType(EditableText), 'feature');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark create feature -r ${_changeOf[_div]!.substring(0, 8)}/1',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.last, isA<GraphBookmarkCreate>().having((a) => a.revision, 'revision', _div));
      await finish(tester);
    });

    testWidgets('a divergent @ (its card keyed by its commit id): Create bookmark here… runs and shows `-r @`', (
      tester,
    ) async {
      await pump(
        tester,
        bookmarks: () async => const <Bookmark>[],
        changeIds: _changeIds(at: 'dddddddddddd'),
      );
      cards(tester).openBookmarks(_at, Rect.fromCenter(center: tester.getCenter(card(_at)), width: 40, height: 16));
      await settle(tester);
      await tester.tap(find.text('Create bookmark here…'));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await tester.pump();
      await tester.pump(m.durPop);
      await tester.enterText(find.byType(EditableText), 'feature');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj bookmark create feature -r @',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.last, isA<GraphBookmarkCreate>().having((a) => a.revision, 'revision', '@'));
      await finish(tester);
    });

    Future<void> tapRow(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump(m.durBlink);
      await tester.pump(m.durBlink);
      await tester.pump();
      await tester.pump(m.durPop);
    }

    /// The shown name popover's material, in global coordinates.
    Rect namePopover(WidgetTester tester) =>
        tester.getRect(find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(ZsMenuMaterial)));

    /// Where [graphRefPopoverOffset] puts a popover of [size] beside [card] at [chip], in global coordinates.
    Offset placed(WidgetTester tester, Size size, Rect card, Rect? chip) {
      final Rect overlay = tester.getRect(find.byType(Overlay).first);
      return overlay.topLeft +
          graphRefPopoverOffset(
            overlay: overlay.size,
            child: size,
            card: card.shift(-overlay.topLeft),
            chip: chip?.shift(-overlay.topLeft),
          );
    }

    testWidgets('Story 11.31: Create bookmark here… from the bookmark circle is a popover beside the card at the chip, '
        'nothing dimmed; ↩ creates', (tester) async {
      await pump(tester, bookmarks: () async => _rows(tracked: false));
      final GraphCardController c = cards(tester);
      final Rect cardRect = c.cardRect!(_b)!;
      final pill = Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16);
      c.openBookmarks(_b, pill);
      await settle(tester);
      await tapRow(tester, 'Create bookmark here…');
      expect(find.byType(ZsSheet), findsNothing);
      expect(find.descendant(of: find.byType(GraphNameSheet), matching: find.byType(BackdropFilter)), findsNothing);
      final Rect popover = namePopover(tester);
      expect(popover.width, 320);
      expect(popover.topLeft, placed(tester, popover.size, cardRect, pill));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-on'))).textSpan!.toPlainText(),
        'on kmnvxoqp about kmnvxoqpzzzzzzzzzzzzzzzzzzzzzzzz',
        reason: 'the head names the card the verb acts on and its subject',
      );
      expect(find.text('↩ Create · Esc cancels'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing, reason: 'a popover has no Cancel button');
      await tester.enterText(find.byType(EditableText), 'fix/a');
      await tester.pump();
      // ↩ in the field.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.last.command, 'jj bookmark create fix/a -r $_b');
      expect(find.byType(GraphNameSheet), findsNothing);
      await finish(tester);
    });

    testWidgets('Story 11.31: Create tag here… from the card menu hangs beside the card at its top − 11; Esc and a '
        'click outside cancel', (tester) async {
      await pump(tester);
      final GraphCardController c = cards(tester);
      final Rect cardRect = c.cardRect!(_side)!;
      final at = Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0);
      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      final Rect popover = namePopover(tester);
      expect(popover.topLeft, placed(tester, popover.size, cardRect, null));
      await tester.enterText(find.byType(EditableText), 'v9');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(find.byType(GraphNameSheet), findsNothing);
      expect(actions.ran, isEmpty, reason: 'Esc runs nothing');

      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      expect(find.byType(GraphNameSheet), findsOneWidget);
      final Rect shown = namePopover(tester);
      // Beside the popover, where no menu shows.
      await tester.tapAt(Offset(shown.left - 4 < 0 ? shown.right + 4 : shown.left - 4, shown.bottom + 20));
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(find.byType(GraphNameSheet), findsNothing);
      expect(actions.ran, isEmpty, reason: 'a click outside runs nothing');
      await finish(tester);
    });

    Future<void> confirmName(WidgetTester tester, String name) async {
      expect(find.byType(GraphNameSheet), findsOneWidget);
      await tester.enterText(find.byType(EditableText), name);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
    }

    testWidgets('Story 10.45: the card menu\'s Create tag here… and Create bookmark here… run through the name sheet', (
      tester,
    ) async {
      await pump(tester);
      final GraphCardController c = cards(tester);
      final at = Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0);
      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('name-sheet-command'))).data,
        'jj tag set … -r ssssssss',
        reason: 'while the field is empty, "…" stands where the name goes',
      );
      await confirmName(tester, 'v9');
      final GraphAction tagSet = actions.ran.last;
      expect(tagSet.command, 'jj tag set v9 -r $_side');
      expect(find.byType(GraphNameSheet), findsNothing);

      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create bookmark here…');
      await confirmName(tester, 'feat');
      final GraphAction bookmarkCreate = actions.ran.last;
      expect(bookmarkCreate.command, 'jj bookmark create feat -r $_side');
      await finish(tester);
    });

    testWidgets('↩ and Space typed in the name sheet stay there: the graph behind it selects no card', (tester) async {
      await pump(tester);
      final GraphCardController c = cards(tester)
        ..openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
      await settle(tester);
      await tapRow(tester, 'Create bookmark here…');
      await tester.enterText(find.byType(EditableText), 'feat');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(c.selected.value, isNull, reason: 'the keys belong to the field');
      expect(find.byType(GraphNameSheet), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.single.command, 'jj bookmark create feat -r $_side');
      await finish(tester);
    });

    testWidgets('a pan or pinch of the graph closes the name popover, which no longer hangs beside its card', (
      tester,
    ) async {
      await pump(tester);
      final GraphCardController c = cards(tester)
        ..openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
      await settle(tester);
      await tapRow(tester, 'Create bookmark here…');
      expect(find.byType(GraphNameSheet), findsOneWidget);
      await tester.sendEventToBinding(
        PointerScrollEvent(position: tester.getCenter(card(_side)), scrollDelta: const Offset(0, 40)),
      );
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(find.byType(GraphNameSheet), findsNothing);
      expect(actions.ran, isEmpty, reason: 'closing creates nothing');
      expect(c.menuOpen.value, isNull);
      await finish(tester);
    });

    testWidgets('Story 11.30: Create tag here… warns about the commits the typed tag leaves unsigned; Create still '
        'sets it', (tester) async {
      final reads = <(String, String)>[];
      await pump(
        tester,
        tagUnsigned: (name, revision) async {
          reads.add((name, revision));
          return <UnsignedCommit>[
            for (final String change in <String>['k', 'l'])
              UnsignedCommit(commitId: 'a' * 40, changeId: change * 12, changePrefixLen: 2),
          ];
        },
      );
      final GraphCardController c = cards(tester);
      final at = Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0);
      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      final Finder notice = find.byKey(const ValueKey<String>('name-sheet-unsigned'));
      await tester.enterText(find.byType(EditableText), 'v');
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'v9');
      await tester.pump(const Duration(milliseconds: 100));
      expect(reads, isEmpty, reason: 'the read waits for typing to pause');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(reads, <(String, String)>[('v9', _side)], reason: 'only the name typing paused on');
      expect(tester.widget<Text>(notice).data, startsWith('Tagging makes 2 commits immutable'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.last.command, 'jj tag set v9 -r $_side', reason: 'a notice, never a refusal');
      await finish(tester);
    });

    testWidgets('Story 11.30: a failed read and Create bookmark here… show no notice', (tester) async {
      await pump(
        tester,
        tagUnsigned: (name, revision) async => throw const ZanshinFfiException('jj.jj_lib_error', 'x'),
      );
      final GraphCardController c = cards(tester);
      final at = Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0);
      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      await tester.enterText(find.byType(EditableText), 'v9');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('name-sheet-unsigned')), findsNothing);
      await confirmName(tester, 'v9');
      expect(actions.ran.last.command, 'jj tag set v9 -r $_side', reason: 'a failed read never holds the confirm');

      c.openMenu(_side, at);
      await settle(tester);
      await tapRow(tester, 'Create bookmark here…');
      await tester.enterText(find.byType(EditableText), 'feat');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('name-sheet-unsigned')), findsNothing);
      await confirmName(tester, 'feat');
      await finish(tester);
    });

    testWidgets('Story 11.30: an immediate ↩ on Create tag here… reads first and shows the notice; the next ↩ sets '
        'the tag', (tester) async {
      final reads = <(String, String)>[];
      await pump(
        tester,
        tagUnsigned: (name, revision) async {
          reads.add((name, revision));
          return <UnsignedCommit>[UnsignedCommit(commitId: 'a' * 40, changeId: 'k' * 12, changePrefixLen: 2)];
        },
      );
      cards(tester).openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      await tester.enterText(find.byType(EditableText), 'v9');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();
      expect(reads, <(String, String)>[('v9', _side)], reason: 'the confirm reads at once');
      final Finder notice = find.byKey(const ValueKey<String>('name-sheet-unsigned'));
      expect(tester.widget<Text>(notice).data, startsWith('Tagging makes 1 commit immutable'));
      expect(tester.widget<Text>(notice).data, endsWith('Push first, then tag.'));
      expect(actions.ran, isEmpty, reason: 'the notice shows before the tag is set');
      expect(find.byType(GraphNameSheet), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.single.command, 'jj tag set v9 -r $_side');
      expect(reads, hasLength(1), reason: 'the known count is not read again');
      await finish(tester);
    });

    testWidgets('Story 11.30: while a confirm waits for its read, ↩ does nothing; a name changed meanwhile drops it', (
      tester,
    ) async {
      final pending = <String, Completer<List<UnsignedCommit>>>{};
      await pump(
        tester,
        tagUnsigned: (name, revision) => (pending[name] = Completer<List<UnsignedCommit>>()).future,
      );
      cards(tester).openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      await tester.enterText(find.byType(EditableText), 'v1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      pending['v1']!.complete(const <UnsignedCommit>[]);
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'v9');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(pending.keys, contains('v9'), reason: 'the confirm reads v9 at once');
      await tester.enterText(find.byType(EditableText), 'v1');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(actions.ran, isEmpty, reason: 'a held confirm takes no other confirm, even for a known name');
      pending['v9']!.complete(const <UnsignedCommit>[]);
      await tester.pump();
      await tester.pump(m.durExitLg);
      expect(actions.ran, isEmpty, reason: 'v9 is no longer the name, so its held confirm drops');
      expect(find.byType(GraphNameSheet), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Story 11.30: with nothing left unsigned an immediate ↩ on Create tag here… sets the tag', (
      tester,
    ) async {
      await pump(tester, tagUnsigned: (name, revision) async => const <UnsignedCommit>[]);
      cards(tester).openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
      await settle(tester);
      await tapRow(tester, 'Create tag here…');
      await confirmName(tester, 'v9');
      expect(actions.ran.single.command, 'jj tag set v9 -r $_side');
      expect(find.byKey(const ValueKey<String>('name-sheet-unsigned')), findsNothing);
      await finish(tester);
    });

    testWidgets('Story 10.45: the tag popover lists the tags with their state; Delete… goes to the delete flow; '
        'Move existing here… runs jj tag set --allow-move', (tester) async {
      final deleted = <(String, List<Bookmark>)>[];
      final rows = <Bookmark>[
        localRow('v1', _b),
        remoteRow('v1', 'origin', _b),
        localRow('v2', _b),
        localRow('v3', _side),
        remoteRow('v3', 'origin', _side),
      ];
      await pump(tester, tags: () async => rows, deleteTag: (name, rows) => deleted.add((name, rows)));
      final GraphCardController c = cards(tester);
      final Finder bCard = card(_b);
      final RenderGraphCard render = tester.renderObject(bCard);
      final Rect pill = render.debugSlots.firstWhere((s) => s.kind == GraphCardSlot.tagLegend).rect;
      await tester.tapAt(render.localToGlobal(pill.center));
      await settle(tester);
      expect(c.tagsOpen.value, _b, reason: 'a click on the pill opens it');
      expect(find.bySemanticsIdentifier('tag-menu'), findsWidgets);
      expect(find.text('on origin'), findsOneWidget);
      expect(find.text('local only'), findsOneWidget);
      expect(find.text('Create tag here…'), findsOneWidget);
      await tester.tap(find.text('v1'));
      await settle(tester);
      await tapRow(tester, 'Delete…');
      await settle(tester);
      expect(deleted.single.$1, 'v1');
      expect(deleted.single.$2, rows);
      expect(actions.ran, isEmpty, reason: 'the flow decides what runs');

      final chip = Rect.fromCenter(center: tester.getCenter(bCard), width: 40, height: 16);
      c.openTags(_b, chip);
      await settle(tester);
      await tapRow(tester, 'Move existing here…');
      // The tag picker offers the tags of other changes; v3 is on origin, so it warns before it moves.
      final Finder moveSheet = find.byType(GraphMoveSheet);
      expect(moveSheet, findsOneWidget);
      // Story 11.31: a 360-wide popover beside the card at the chip it came from.
      final Rect picker = tester.getRect(find.descendant(of: moveSheet, matching: find.byType(ZsMenuMaterial)));
      expect(picker.width, 360);
      expect(picker.topLeft, placed(tester, picker.size, c.cardRect!(_b)!, chip));
      await tester.enterText(find.byType(EditableText), 'v1');
      await tester.pump();
      expect(find.bySemanticsIdentifier('move-sheet-row-v1'), findsNothing, reason: 'v1 is on this change already');
      await tester.enterText(find.byType(EditableText), 'v3');
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('move-sheet-published')), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(
        actions.ran.last,
        isA<GraphTagSet>()
            .having((a) => a.names, 'names', <String>['v3'])
            .having((a) => a.revision, 'revision', _b)
            .having((a) => a.allowMove, 'allowMove', isTrue),
      );
      expect(actions.ran.last.command, 'jj tag set v3 -r $_b --allow-move');
      expect(moveSheet, findsNothing);
      await finish(tester);
    });

    testWidgets("the tag popover's Track and Untrack show their jj command, as the bookmark popover's rows do", (
      tester,
    ) async {
      await pump(
        tester,
        tags: () async => <Bookmark>[
          localRow('v1', _b),
          remoteRow('v1', 'origin', _b, tracked: false),
          localRow('v2', _b),
          remoteRow('v2', 'origin', _b),
        ],
      );
      final chip = Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16);
      cards(tester).openTags(_b, chip);
      await settle(tester);
      await tester.tap(find.text('v1@origin'));
      await settle(tester);
      expect(find.text('Track'), findsOneWidget);
      expect(find.text('jj tag track v1@origin'), findsOneWidget);
      await tester.tap(find.text('v2@origin'));
      await settle(tester);
      expect(find.text('Untrack'), findsOneWidget);
      expect(find.text('jj tag untrack v2@origin'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Story 11.30: the tag popover\'s Move existing here… warns about the commits the picked tag leaves '
        'unsigned; Move still runs', (tester) async {
      final reads = <(String, String)>[];
      await pump(
        tester,
        tags: () async => <Bookmark>[localRow('v1', _b), localRow('v2', _b), localRow('v3', _side)],
        tagUnsigned: (name, revision) async {
          reads.add((name, revision));
          return <UnsignedCommit>[UnsignedCommit(commitId: 'a' * 40, changeId: 'k' * 12, changePrefixLen: 2)];
        },
      );
      cards(tester).openTags(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
      await settle(tester);
      await tapRow(tester, 'Move existing here…');
      await tester.enterText(find.byType(EditableText), 'v3');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(reads.last, ('v3', _b), reason: 'the picked tag, on this card');
      final Finder notice = find.byKey(const ValueKey<String>('move-sheet-unsigned'));
      expect(tester.widget<Text>(notice).data, startsWith('Moving the tag here makes 1 commit immutable'));
      expect(tester.widget<Text>(notice).data, endsWith('Push first, then move the tag.'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(actions.ran.last.command, 'jj tag set v3 -r $_b --allow-move', reason: 'a notice, never a refusal');
      await finish(tester);
    });

    testWidgets('Story 10.46: the bookmark popover\'s Move existing here… checks through the graph\'s drops; a '
        'backwards move runs without a flag', (tester) async {
      await pump(tester, bookmarks: () async => _rows(tracked: false), drops: _drops());
      cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
      await settle(tester);
      await tapRow(tester, 'Move existing here…');
      expect(find.byType(GraphMoveSheet), findsOneWidget);
      await tester.pump();
      expect(find.bySemanticsIdentifier('move-sheet-row-b-mark'), findsNothing, reason: 'on this change already');
      // at-mark sits on @, a child of B: the move goes backwards.
      expect(find.text('backwards'), findsOneWidget);
      ZsButton move() => tester.widget<ZsButton>(
        find.byWidgetPredicate((w) => w is ZsButton && w.identifier == 'move-sheet-confirm'),
      );
      expect(move().onPressed, isNotNull);
      expect(find.byKey(const ValueKey<String>('move-sheet-reason')), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text(_en.dragBackwardsWarning), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('move-sheet-confirm'));
      await tester.pump();
      await tester.pump(m.durExitLg);
      await tester.pump();
      expect(
        actions.ran.last,
        isA<GraphBookmarkMove>()
            .having((a) => a.names, 'names', <String>['at-mark'])
            .having((a) => a.from, 'from', isEmpty)
            .having((a) => a.to, 'to', _b),
      );
      expect(actions.ran.last.command, 'jj bookmark move at-mark --to $_b');
      await finish(tester);
    });

    group('Story 10.46: the name field', () {
      Future<void> openCreate(WidgetTester tester, {bool textShortcuts = false}) async {
        await pump(tester, textShortcuts: textShortcuts);
        cards(tester).openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
        await settle(tester);
        await tapRow(tester, 'Create bookmark here…');
      }

      String field(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;
      Finder note() => find.byKey(const ValueKey<String>('name-sheet-replaced'));

      testWidgets('typed: refused characters become _ with the note; emptying the field hides it', (tester) async {
        await openCreate(tester);
        final Finder replacedNote = note();
        final Finder editable = find.byType(EditableText);
        expect(replacedNote, findsNothing);
        await tester.enterText(editable, 'feature/my new:idea?');
        await tester.pump();
        expect(field(tester), 'feature/my_new_idea_');
        expect(replacedNote, findsOneWidget);
        expect(find.text('Spaces and ~ ^ : ? * [ \\ become _'), findsOneWidget);
        await tester.enterText(editable, '');
        await tester.pump();
        expect(replacedNote, findsNothing);
        await tester.enterText(editable, 'feature');
        await tester.pump();
        expect(replacedNote, findsNothing, reason: 'nothing replaced since the field was empty');
        await finish(tester);
      });

      testWidgets('a replacement that leaves the text as it was still shows the note', (tester) async {
        await openCreate(tester);
        final Finder replacedNote = note();
        await tester.enterText(find.byType(EditableText), 'a_b');
        await tester.pump();
        expect(replacedNote, findsNothing);
        // A space typed over the selected `_`: the cleaned text equals the old one, so no onChanged fires.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(text: 'a b', selection: TextSelection.collapsed(offset: 2)),
        );
        await tester.pump();
        expect(field(tester), 'a_b');
        expect(replacedNote, findsOneWidget);
        await finish(tester);
      });

      testWidgets('pasted with ⌘V: the same replacement', (tester) async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => switch (call.method) {
            'Clipboard.getData' => <String, Object?>{'text': 'fix/login ~ crash'},
            'Clipboard.hasStrings' => <String, Object?>{'value': true},
            _ => null,
          },
        );
        addTearDown(
          () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await openCreate(tester, textShortcuts: true);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
        await tester.pump();
        await tester.pump();
        expect(field(tester), 'fix/login___crash');
        expect(note(), findsOneWidget);
        await finish(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

      testWidgets('a broken rule shows as the error, hides the note and turns Create and ↩ off', (tester) async {
        await openCreate(tester);
        final Finder editable = find.byType(EditableText);
        await tester.enterText(editable, 'release/1.5.');
        await tester.pump();
        expect(find.text('Must not end with “.”'), findsOneWidget);
        expect(note(), findsNothing, reason: 'the error wins');
        final ZsButton confirmOnError = confirm(tester);
        expect(confirmOnError.onPressed, isNull);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(actions.ran, isEmpty);
        expect(find.byType(GraphNameSheet), findsOneWidget);
        await tester.enterText(editable, '@');
        await tester.pump();
        expect(find.text('Must not be “@” alone'), findsOneWidget);
        await tester.enterText(editable, 'a@b');
        await tester.pump();
        final ZsButton confirmOnValid = confirm(tester);
        expect(confirmOnValid.onPressed, isNotNull, reason: '@ inside a name stays allowed');
        await finish(tester);
      });

      testWidgets('Story 10.51: Rename… starts on the old name, fully selected; typing replaces it', (tester) async {
        await pump(tester, bookmarks: () async => _rows(tracked: false));
        cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
        await settle(tester);
        await tester.tap(find.text('b-mark'));
        await settle(tester);
        await tapRow(tester, 'Rename…');
        final TextEditingValue value = tester.widget<EditableText>(find.byType(EditableText)).controller.value;
        expect(value.text, 'b-mark');
        expect(value.selection, const TextSelection(baseOffset: 0, extentOffset: 6));
        // The same name: jj refuses it, so Rename and ↩ do nothing.
        expect(confirm(tester).onPressed, isNull);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(actions.ran, isEmpty);
        expect(find.byType(GraphNameSheet), findsOneWidget);
        // ↩ closed the input connection: focus the field again.
        await tester.showKeyboard(find.byType(EditableText));
        // What the platform sends when `x` is typed over the selection.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(text: 'x', selection: TextSelection.collapsed(offset: 1)),
        );
        await tester.pump();
        expect(field(tester), 'x');
        expect(find.text('jj bookmark rename b-mark x'), findsOneWidget);
        expect(confirm(tester).onPressed, isNotNull);
        await finish(tester);
      });

      testWidgets('Move to… takes a revision as typed: no replacement, no rule', (tester) async {
        await pump(tester, bookmarks: () async => _rows(tracked: false));
        cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
        await settle(tester);
        await tester.tap(find.text('b-mark'));
        await settle(tester);
        await tapRow(tester, 'Move to…');
        final Finder editable = find.byType(EditableText);
        await tester.enterText(editable, '@- ');
        await tester.pump();
        expect(field(tester), '@- ');
        expect(note(), findsNothing);
        await tester.enterText(editable, '@');
        await tester.pump();
        expect(find.text('Must not be “@” alone'), findsNothing);
        expect(confirm(tester).onPressed, isNotNull);
        await finish(tester);
      });
    });

    group('Move to… says before the move that the bookmark leaves commits behind', () {
      /// Opens Move to… of `b-mark` over [drops].
      Future<void> open(WidgetTester tester, FakeGraphDrops? drops) async {
        await pump(tester, bookmarks: () async => _rows(tracked: true), drops: drops);
        cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
        await settle(tester);
        await tester.tap(find.text('b-mark'));
        await settle(tester);
        await tapRow(tester, 'Move to…');
      }

      Future<void> type(WidgetTester tester, String text) async {
        await tester.enterText(find.byType(EditableText), text);
        await tester.pump();
      }

      /// Types [text] and pauses, so jj is asked about it.
      Future<void> typeAndPause(WidgetTester tester, String text) async {
        await type(tester, text);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
      }

      /// Lets an answer arrive and the popover leave, if it does.
      Future<void> land(WidgetTester tester) async {
        await tester.pump();
        await tester.pump(m.durExitLg);
        await tester.pump();
      }

      Future<void> enter(WidgetTester tester) async {
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await land(tester);
      }

      final Finder warning = find.text(_en.dragBackwardsWarning);
      final Finder anyWarning = find.textContaining(_en.dragBackwardsWarning);

      testWidgets('behind: the warning below the field; ahead: none, not even while that answer is out', (
        tester,
      ) async {
        final FakeGraphDrops drops = _drops();
        await open(tester, drops);
        await typeAndPause(tester, '@--');
        expect(warning, findsOneWidget);
        expect(tester.widget<Text>(warning).style!.color, ZsColors.of(tester.element(warning)).warn);
        expect(
          tester.getTopLeft(warning).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byType(ZsTextField)).dy),
        );
        final gate = Completer<void>();
        drops.gates[DropsQuestion.commit] = gate;
        await typeAndPause(tester, '@');
        expect(drops.asked.last, (DropsQuestion.commit, '@'));
        expect(anyWarning, findsNothing, reason: 'the answer for @ is out');
        gate.complete();
        await tester.pump();
        await tester.pump();
        expect(anyWarning, findsNothing, reason: '@ is ahead');
        await finish(tester);
      });

      for (final (where, text) in <(String, String)>[('behind', '@--'), ('beside', 'side')]) {
        testWidgets('$where and pushed: both sentences', (tester) async {
          await open(tester, _drops(tracked: true));
          await typeAndPause(tester, text);
          expect(find.text(_en.dragBackwardsWarningRemote), findsOneWidget);
          await finish(tester);
        });
      }

      testWidgets('when only the question about the push fails: the first sentence', (tester) async {
        await open(tester, _drops(tracked: true)..failing.add(DropsQuestion.push));
        await typeAndPause(tester, 'side');
        expect(warning, findsOneWidget);
        await finish(tester);
      });

      testWidgets('its own change, a forward move and a text jj cannot read: no warning; jj answers on Move', (
        tester,
      ) async {
        await open(tester, _drops());
        for (final text in <String>['b-mark', '@', 'nope']) {
          await typeAndPause(tester, text);
          expect(anyWarning, findsNothing, reason: text);
        }
        await enter(tester);
        expect(actions.ran.single.command, 'jj bookmark move b-mark --to nope');
        await finish(tester);
      });

      for (final question in <DropsQuestion>[DropsQuestion.commit, DropsQuestion.direction]) {
        testWidgets('the question about the ${question.name} fails: no warning, and one ↩ moves', (tester) async {
          await open(tester, _drops()..failing.add(question));
          await typeAndPause(tester, '@--');
          expect(anyWarning, findsNothing);
          await enter(tester);
          expect(actions.ran.single.command, 'jj bookmark move b-mark --to @--');
          await finish(tester);
        });

        testWidgets('↩ before the question about the ${question.name} fails: one ↩ moves, once it failed', (
          tester,
        ) async {
          final gate = Completer<void>();
          await open(
            tester,
            _drops()
              ..failing.add(question)
              ..gates[question] = gate,
          );
          await type(tester, '@--');
          await enter(tester);
          expect(actions.ran, isEmpty, reason: 'the answer is out');
          gate.complete();
          await land(tester);
          expect(actions.ran.single.command, 'jj bookmark move b-mark --to @--');
          await finish(tester);
        });

        testWidgets('the question about the ${question.name} failed once: ↩ asks again, so the warning and no move', (
          tester,
        ) async {
          final FakeGraphDrops drops = _drops()..failing.add(question);
          await open(tester, drops);
          await typeAndPause(tester, '@--');
          expect(anyWarning, findsNothing);
          drops.failing.clear();
          await enter(tester);
          expect(actions.ran, isEmpty);
          expect(warning, findsOneWidget);
          await finish(tester);
        });
      }

      testWidgets('↩ before the answer of a backwards move: the warning and no move; the next ↩ moves', (
        tester,
      ) async {
        final FakeGraphDrops drops = _drops();
        await open(tester, drops);
        await type(tester, '@--');
        await enter(tester);
        expect(actions.ran, isEmpty);
        expect(warning, findsOneWidget);
        await enter(tester);
        expect(actions.ran.single.command, 'jj bookmark move b-mark --to @--');
        expect(drops.asked.where((asked) => asked.$1 == DropsQuestion.commit), hasLength(1), reason: 'asked once');
        await finish(tester);
      });

      testWidgets('↩ before the answer of a forward move: one ↩ moves, once the answer is there', (tester) async {
        final gate = Completer<void>();
        await open(tester, _drops()..gates[DropsQuestion.direction] = gate);
        await type(tester, '@');
        await enter(tester);
        expect(actions.ran, isEmpty, reason: 'the answer is out');
        gate.complete();
        await land(tester);
        expect(actions.ran.single.command, 'jj bookmark move b-mark --to @');
        await finish(tester);
      });

      testWidgets('Esc while ↩ waits for the answer: the bookmark stays', (tester) async {
        final gate = Completer<void>();
        await open(tester, _drops()..gates[DropsQuestion.direction] = gate);
        await type(tester, '@');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(find.byType(GraphNameSheet), findsOneWidget, reason: 'it still fades');
        gate.complete();
        await land(tester);
        expect(actions.ran, isEmpty);
        expect(find.byType(GraphNameSheet), findsNothing);
        await finish(tester);
      });

      testWidgets('VoiceOver hears the warning each time it appears', (tester) async {
        final List<String> announced = recordAnnouncements(tester);
        await open(tester, _drops());
        final String text = _en.dragBackwardsWarning;
        await typeAndPause(tester, '@--');
        expect(announced, <String>[text]);
        await typeAndPause(tester, '@');
        expect(announced, <String>[text]);
        await typeAndPause(tester, 'side');
        expect(announced, <String>[text, text]);
        // Its answer is known, so one warning replaces the other at once.
        await type(tester, '@--');
        expect(announced, <String>[text, text, text]);
        await finish(tester);
      });

      testWidgets('without the previews ↩ moves at once', (tester) async {
        await open(tester, null);
        await type(tester, '@--');
        await enter(tester);
        expect(actions.ran.single.command, 'jj bookmark move b-mark --to @--');
        await finish(tester);
      });

      group('the graph lands at another operation', () {
        /// `jj edit` in a terminal puts @ on [commit], and the graph lands at that operation.
        Future<void> editInTerminal(WidgetTester tester, FakeGraphDrops drops, String commit) async {
          drops.revisions['@'] = <String>[commit];
          await landAt(tester, 'op7');
        }

        /// The questions about a direction so far.
        Iterable<(DropsQuestion, String)> directions(FakeGraphDrops drops) =>
            drops.asked.where((question) => question.$1 == DropsQuestion.direction);

        testWidgets('@ is behind now: the warning shows by itself, and ↩ still moves', (tester) async {
          final FakeGraphDrops drops = _drops();
          await open(tester, drops);
          await typeAndPause(tester, '@');
          expect(anyWarning, findsNothing, reason: '@ is ahead');
          await editInTerminal(tester, drops, _empty);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
          expect(warning, findsOneWidget);
          await enter(tester);
          expect(actions.ran.single.command, 'jj bookmark move b-mark --to @');
          await finish(tester);
        });

        testWidgets('@ is behind now: ↩ at once waits and shows the warning; the next ↩ moves', (tester) async {
          final FakeGraphDrops drops = _drops();
          await open(tester, drops);
          await typeAndPause(tester, '@');
          await editInTerminal(tester, drops, _empty);
          await enter(tester);
          expect(actions.ran, isEmpty);
          expect(warning, findsOneWidget);
          await enter(tester);
          expect(actions.ran.single.command, 'jj bookmark move b-mark --to @');
          await finish(tester);
        });

        testWidgets('the warning goes until jj has confirmed it, and stays away when @ is ahead now', (tester) async {
          final FakeGraphDrops drops = _drops();
          drops.revisions['@'] = <String>[_empty];
          await open(tester, drops);
          await typeAndPause(tester, '@');
          expect(warning, findsOneWidget);
          await editInTerminal(tester, drops, _at);
          expect(anyWarning, findsNothing);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
          expect(anyWarning, findsNothing);
          await finish(tester);
        });

        testWidgets('the new question fails: no warning, and one ↩ moves', (tester) async {
          final FakeGraphDrops drops = _drops();
          drops.revisions['@'] = <String>[_empty];
          await open(tester, drops);
          await typeAndPause(tester, '@');
          expect(warning, findsOneWidget);
          drops.failing.add(DropsQuestion.commit);
          await editInTerminal(tester, drops, _empty);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
          expect(anyWarning, findsNothing);
          await enter(tester);
          expect(actions.ran.single.command, 'jj bookmark move b-mark --to @');
          await finish(tester);
        });

        for (final fails in <bool>[false, true]) {
          testWidgets('an old answer that ${fails ? 'fails' : 'has nothing to warn of'} lands after it: jj is asked '
              'again', (tester) async {
            final gate = Completer<void>();
            final FakeGraphDrops drops = _drops()..gates[DropsQuestion.direction] = gate;
            await open(tester, drops);
            await typeAndPause(tester, '@');
            drops.gates.clear();
            await editInTerminal(tester, drops, _empty);
            if (fails) {
              drops.failing.add(DropsQuestion.direction);
            }
            gate.complete();
            await tester.pump();
            drops.failing.clear();
            await tester.pump(const Duration(milliseconds: 300));
            await tester.pump();
            expect(warning, findsOneWidget);
            await finish(tester);
          });
        }

        testWidgets('an old answer that warns lands after it: it never shows', (tester) async {
          final gate = Completer<void>();
          final FakeGraphDrops drops = _drops()..gates[DropsQuestion.direction] = gate;
          drops.revisions['@'] = <String>[_empty];
          await open(tester, drops);
          await typeAndPause(tester, '@');
          drops.gates.clear();
          await editInTerminal(tester, drops, _at);
          gate.complete();
          await tester.pump();
          await tester.pump();
          expect(anyWarning, findsNothing);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
          expect(directions(drops), hasLength(2), reason: 'jj was asked again');
          expect(anyWarning, findsNothing, reason: '@ is ahead now');
          await finish(tester);
        });

        testWidgets('an old answer lands while the new one is out: ↩ waits for that one and asks nothing more', (
          tester,
        ) async {
          final old = Completer<void>();
          final FakeGraphDrops drops = _drops()..gates[DropsQuestion.direction] = old;
          await open(tester, drops);
          await typeAndPause(tester, '@');
          final next = Completer<void>();
          drops.gates[DropsQuestion.direction] = next;
          await editInTerminal(tester, drops, _empty);
          await tester.pump(const Duration(milliseconds: 300));
          old.complete();
          await tester.pump();
          await enter(tester);
          next.complete();
          await land(tester);
          expect(directions(drops), hasLength(2));
          expect(warning, findsOneWidget);
          await finish(tester);
        });

        for (final fails in <bool>[false, true]) {
          testWidgets(
            'a waiting ↩, and the old answer ${fails ? 'fails' : 'has nothing to warn of'}: jj is asked again, '
            'so the warning and no move',
            (tester) async {
              final old = Completer<void>();
              final FakeGraphDrops drops = _drops()..gates[DropsQuestion.direction] = old;
              await open(tester, drops);
              await type(tester, '@');
              await enter(tester);
              final next = Completer<void>();
              drops.gates[DropsQuestion.direction] = next;
              await editInTerminal(tester, drops, _empty);
              if (fails) {
                drops.failing.add(DropsQuestion.direction);
              }
              old.complete();
              await tester.pump();
              drops.failing.clear();
              next.complete();
              await land(tester);
              expect(actions.ran, isEmpty);
              expect(warning, findsOneWidget);
              await tester.pump(const Duration(milliseconds: 300));
              expect(directions(drops), hasLength(2), reason: 'once at each operation');
              await finish(tester);
            },
          );
        }

        testWidgets('a waiting ↩, and both answers have nothing to warn of: one move', (tester) async {
          final old = Completer<void>();
          final FakeGraphDrops drops = _drops()..gates[DropsQuestion.direction] = old;
          await open(tester, drops);
          await type(tester, '@');
          await enter(tester);
          final next = Completer<void>();
          drops.gates[DropsQuestion.direction] = next;
          await editInTerminal(tester, drops, _at);
          old.complete();
          await land(tester);
          expect(actions.ran, isEmpty, reason: 'the old answer does not count');
          next.complete();
          await land(tester);
          expect(actions.ran.single.command, 'jj bookmark move b-mark --to @');
          await finish(tester);
        });

        testWidgets('the graph loads again at the same operation: the answer stays', (tester) async {
          final FakeGraphDrops drops = _drops();
          await open(tester, drops);
          await typeAndPause(tester, '@--');
          final int asked = drops.asked.length;
          final GraphLayout? before = model.layout;
          await landAt(tester, 'op0');
          expect(model.layout, isNot(same(before)));
          expect(warning, findsOneWidget);
          await tester.pump(const Duration(milliseconds: 300));
          expect(drops.asked, hasLength(asked));
          await finish(tester);
        });
      });

      group('while ↩ waits for the answer', () {
        for (final (text, after) in <(String, String)>[('@--', 'the warning'), ('nope', 'a failure')]) {
          testWidgets('Move is busy, its label, the hint and the focus stay; $after ends it', (tester) async {
            final gate = Completer<void>();
            final FakeGraphDrops drops = _drops()..gates[DropsQuestion.commit] = gate;
            if (text == 'nope') {
              drops.failing.add(DropsQuestion.commit);
            }
            await open(tester, drops);
            await type(tester, text);
            expect(confirm(tester).busy, isFalse);
            await enter(tester);
            expect(confirm(tester).busy, isTrue);
            expect(confirm(tester).label, 'Move');
            expect(find.text('↩ Move · Esc cancels'), findsOneWidget);
            expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
            gate.complete();
            await tester.pump();
            await tester.pump();
            expect(confirm(tester).busy, isFalse);
            await finish(tester);
          });
        }

        testWidgets('and the popover is gone: the answer does nothing, and jj is not asked again', (tester) async {
          final gate = Completer<void>();
          final FakeGraphDrops drops = _drops()..gates[DropsQuestion.commit] = gate;
          await open(tester, drops);
          await type(tester, '@');
          await enter(tester);
          await landAt(tester, 'op7');
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await land(tester);
          expect(find.byType(GraphNameSheet), findsNothing);
          final int asked = drops.asked.length;
          gate.complete();
          await land(tester);
          // The question that waited goes on to the direction; no second one starts.
          expect(drops.asked.skip(asked), <(DropsQuestion, String)>[(DropsQuestion.direction, 'b-mark')]);
          expect(actions.ran, isEmpty);
          await finish(tester);
        });

        testWidgets('and the graph view goes: the answer does nothing', (tester) async {
          final gate = Completer<void>();
          final FakeGraphDrops drops = _drops()..gates[DropsQuestion.commit] = gate;
          await open(tester, drops);
          await type(tester, '@');
          await enter(tester);
          await finish(tester);
          final logged = <LogRecord>[];
          final StreamSubscription<LogRecord> log = Logger('zanshin.graph.warning').onRecord.listen(logged.add);
          addTearDown(log.cancel);
          gate.complete();
          await tester.pump();
          expect(actions.ran, isEmpty);
          expect(logged, isEmpty, reason: 'the error of a notify after dispose would be logged');
        });
      });
    });

    group('the tag popover when the graph lands at another operation', () {
      List<UnsignedCommit> commits(int count) => <UnsignedCommit>[
        for (var i = 0; i < count; i++) UnsignedCommit(commitId: 'a' * 40, changeId: 'k' * 12, changePrefixLen: 2),
      ];

      testWidgets('a tag left nothing unsigned and now does: the line shows by itself; Create is busy while ↩ waits', (
        tester,
      ) async {
        final answers = <Completer<List<UnsignedCommit>>>[];
        await pump(
          tester,
          tagUnsigned: (name, revision) => (answers..add(Completer<List<UnsignedCommit>>())).last.future,
        );
        cards(tester).openMenu(_side, Rect.fromCenter(center: tester.getCenter(card(_side)), width: 0, height: 0));
        await settle(tester);
        await tapRow(tester, 'Create tag here…');
        await tester.enterText(find.byType(EditableText), 'v9');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        answers.single.complete(commits(0));
        await tester.pump();
        final Finder notice = find.byKey(const ValueKey<String>('name-sheet-unsigned'));
        expect(notice, findsNothing);

        await landAt(tester, 'op7');
        await tester.pump(const Duration(milliseconds: 300));
        expect(answers, hasLength(2));
        expect(confirm(tester).busy, isFalse, reason: 'no confirm waits');
        answers.last.complete(commits(2));
        await tester.pump();
        await tester.pump();
        expect(tester.widget<Text>(notice).data, startsWith('Tagging makes 2 commits immutable'));

        await landAt(tester, 'op8');
        expect(notice, findsNothing);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(confirm(tester).busy, isTrue);
        answers.last.complete(commits(1));
        await tester.pump();
        await tester.pump();
        expect(confirm(tester).busy, isFalse);
        expect(tester.widget<Text>(notice).data, startsWith('Tagging makes 1 commit immutable'));
        expect(actions.ran, isEmpty);
        await finish(tester);
      });

      for (final (what, commit, workingCopy, to) in <(String, String, int, String)>[
        // The question itself took the snapshot: @ has a new commit, so the card the popover is for is gone.
        ('that the snapshot rewrites: the tag still runs on @', 'b' * 40, 0, '@'),
        // `jj edit` in a terminal: the card is still there.
        ('that is @ no longer: the tag runs on its commit', _at, 1, _at),
      ]) {
        testWidgets('↩ waits on a divergent @ $what', (tester) async {
          final answers = <Completer<List<UnsignedCommit>>>[];
          await pump(
            tester,
            changeIds: _changeIds(at: 'dddddddddddd'),
            tagUnsigned: (name, revision) => (answers..add(Completer<List<UnsignedCommit>>())).last.future,
          );
          cards(tester).openMenu(_at, Rect.fromCenter(center: tester.getCenter(card(_at)), width: 0, height: 0));
          await settle(tester);
          await tapRow(tester, 'Create tag here…');
          await tester.enterText(find.byType(EditableText), 'v9');
          await tester.pump();
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pump();
          await landAt(
            tester,
            'op7',
            layout: handLayout(
              <(String, int, int)>[(commit, 1, 0), (_b, 0, 0)],
              edges: const <(int, int)>[(0, 1)],
              workingCopy: workingCopy,
              changeIds: const <String>['dddddddddddd', _b],
              operationId: 'op7',
            ),
          );
          answers.first.complete(commits(0));
          await tester.pump();
          answers.last.complete(commits(0));
          await tester.pump();
          expect(actions.ran.single, isA<GraphTagSet>().having((a) => a.revision, 'revision', to));
          await finish(tester);
        });
      }
    });

    testWidgets('the picker when the graph lands at another operation: that operation\'s refs, pills and warning', (
      tester,
    ) async {
      final FakeGraphDrops drops = _drops();
      var rows = <Bookmark>[localRow('b-mark', _b), localRow('at-mark', _at), localRow('old', _empty)];
      drops.bookmarks['old'] = _empty;
      await pump(tester, bookmarks: () async => rows, drops: drops);
      cards(tester).openBookmarks(_b, Rect.fromCenter(center: tester.getCenter(card(_b)), width: 40, height: 16));
      await settle(tester);
      await tapRow(tester, 'Move existing here…');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      final Finder oldRow = find.bySemanticsIdentifier('move-sheet-row-old');
      expect(find.text('backwards'), findsOneWidget, reason: 'at-mark is on @, above B');
      expect(find.text(_en.dragBackwardsWarning), findsOneWidget);
      expect(oldRow, findsOneWidget);

      // In a terminal: at-mark moves below B, `old` goes and `new` comes beside B.
      drops.bookmarks
        ..['at-mark'] = _empty
        ..remove('old')
        ..['new'] = _side;
      rows = <Bookmark>[localRow('b-mark', _b), localRow('at-mark', _empty), localRow('new', _side)];
      await landAt(tester, 'op7');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(oldRow, findsNothing);
      expect(find.bySemanticsIdentifier('move-sheet-row-new'), findsOneWidget);
      expect(find.text('backwards'), findsNothing);
      expect(find.text('sideways'), findsOneWidget);
      expect(find.textContaining(_en.dragBackwardsWarning), findsNothing, reason: 'at-mark moves forward now');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(actions.ran.single.command, 'jj bookmark move at-mark --to $_b');
      await finish(tester);
    });
  });

  testWidgets('menu hosts mounted while their card is open clear it after the first frame: its anchor is gone', (
    tester,
  ) async {
    final cards = GraphCardController(now: 0)
      ..menuOpen.value = _b
      ..bookmarksOpen.value = _side;
    final model = GraphViewModel();
    addTearDown(() {
      cards.dispose();
      model.dispose();
    });
    await tester.pumpWidget(
      shellHost(
        Stack(
          children: <Widget>[GraphCardMenu(cards: cards, model: model)],
        ),
      ),
    );
    expect(cards.menuOpen.value, isNull);
    expect(cards.bookmarksOpen.value, isNull);
    expect(find.byType(ZsMenuMaterial), findsNothing);
  });
}

final GraphLayout _l = _layout();

/// @ → B → A (empty) → the merge of I and J (both immutable); S beside B on A; I → root; J → K (immutable) → root;
/// P on I; D (divergent) and H (hidden) on A, each keyed by its commit id; at [operationId]. A card keyed by its
/// change id has the commit `c<key>`. @ holds `at-mark`, S the tag `v3`, so a ref can move from them onto B.
RecordedGraphLayout _layout({String operationId = 'op0', List<String>? changeIds}) => handLayout(
  <(String, int, int)>[
    (_at, 6, 0),
    (_b, 5, 0),
    (_side, 5, 1),
    (_empty, 4, 0),
    (_merge, 3, 0),
    (_imm, 2, 0),
    (_immChild, 2, 1),
    (_root, 0, 0),
    (_immParent, 1, 1),
    (_onImm, 3, 2),
    (_div, 5, 2),
    (_hid, 5, 3),
  ],
  edges: _edges,
  workingCopy: 0,
  root: 7,
  parentCounts: const <int>[1, 1, 1, 1, 2, 1, 1, 0, 1, 1, 1, 1],
  flags: const <int>[0, 0, 0, 0, 0, _immFlag, _immFlag, _immFlag, _immFlag, 0, _divergentFlag, _hiddenFlag],
  prefixLengths: const <int>[1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
  offsets: const <int?>[null, null, null, null, null, null, null, null, null, null, 1, 2],
  commitIds: <String>[
    for (final key in _keys)
      if (_changeOf.containsKey(key)) key else 'c$key',
  ],
  refs: <List<GraphRef>>[for (final key in _keys) _refsOf[key] ?? const <GraphRef>[]],
  tags: <List<GraphRef>>[for (final key in _keys) _tagsOf[key] ?? const <GraphRef>[]],
  contents: <GraphCommitContent?>[
    for (final key in _keys)
      if (key == _root)
        null
      else
        GraphCommitContent(subject: 'about $key', description: 'about $key\n', empty: key == _empty),
  ],
  operationId: operationId,
  changeIds: changeIds ?? _changeIds(),
);

/// The edges of [_layout], by node index.
const _edges = <(int, int)>[
  (0, 1),
  (1, 3),
  (2, 3),
  (3, 4),
  (4, 5),
  (4, 6),
  (5, 7),
  (6, 8),
  (8, 7),
  (9, 5),
  (10, 3),
  (11, 3),
];

const int _immFlag = RecordedGraphLayout.flagImmutable;
const int _divergentFlag = RecordedGraphLayout.flagDivergent;
const int _hiddenFlag = RecordedGraphLayout.flagHidden;

/// The bookmarks of the cards that hold any.
const _refsOf = <String, List<GraphRef>>{
  _b: <GraphRef>[GraphRef('b-mark'), GraphRef('b-mark', remote: 'origin'), GraphRef('b-mark', remote: 'git')],
  _at: <GraphRef>[GraphRef('at-mark')],
};

/// The tags of the cards that hold any.
const _tagsOf = <String, List<GraphRef>>{
  _b: <GraphRef>[GraphRef('v1'), GraphRef('v2'), GraphRef('v1', remote: 'origin'), GraphRef('v2', remote: 'origin')],
  _side: <GraphRef>[GraphRef('v3'), GraphRef('v3', remote: 'origin')],
};

/// The change id of each card of [_keys]; [at] gives @ another one, which keys its card by its commit id.
List<String> _changeIds({String? at}) => <String>[
  for (final key in _keys)
    if (key == _at && at != null) at else _changeOf[key] ?? key,
];

int _node(String key) => _l.indexOfKey(key)!;

List<ZsMenuEntry> _menu(
  String key, {
  String? blocked,
  ValueChanged<GraphAction>? run,
  ValueChanged<String>? onDescribe,
  ValueChanged<String>? onSquash,
  VoidCallback? onImmutableCommits,
  String? immutableReason,
  ValueChanged<GraphSheetRequest>? ask,
}) => graphCardMenuEntries(
  _en,
  _l,
  _node(key),
  blocked: blocked,
  run: run ?? (_) {},
  onDescribe: onDescribe ?? (_) {},
  onSquash: onSquash,
  onImmutableCommits: onImmutableCommits,
  immutableReason: immutableReason,
  ask: ask ?? (_) {},
);

/// A [GraphNew] with exactly these fields; the others empty.
Matcher _isNew({
  List<String> parents = const <String>[],
  List<String> insertAfter = const <String>[],
  List<String> insertBefore = const <String>[],
  List<String> revsets = const <String>[],
}) => isA<GraphNew>()
    .having((a) => a.parents, 'parents', parents)
    .having((a) => a.insertAfter, 'insertAfter', insertAfter)
    .having((a) => a.insertBefore, 'insertBefore', insertBefore)
    .having((a) => a.revsets, 'revsets', revsets);

List<ZsMenuItem> _items(List<ZsMenuEntry> entries) => entries.whereType<ZsMenuItem>().toList();

ZsMenuItem _row(List<ZsMenuEntry> entries, String label) => _items(entries).singleWhere((i) => i.label == label);

/// The label of each entry: a row's label, `—` for a separator, `note: …` for a note.
List<String> _shape(List<ZsMenuEntry> entries) => <String>[
  for (final ZsMenuEntry entry in entries)
    switch (entry) {
      ZsMenuItem(:final String label) => label,
      ZsMenuSeparator() => '—',
      ZsMenuNote(:final String label) => 'note: $label',
      ZsMenuHeader(:final String label) => 'header: $label',
    },
];

List<ZsMenuEntry> _popover({
  List<Bookmark>? bookmarks,
  String? blocked,
  ValueChanged<GraphAction>? run,
  ValueChanged<GraphSheetRequest>? ask,
}) => graphBookmarkMenuEntries(
  _en,
  _l,
  _node(_b),
  blocked: blocked,
  run: run ?? (_) {},
  bookmarks: bookmarks,
  ask: ask ?? (_) {},
);

/// jj's bookmark read: `b-mark` on B, its origin row [tracked] or not; `at-mark` on @. Each row targets a change id
/// and fills its commit `c<id>`, as the layout's.
List<Bookmark> _rows({required bool tracked}) => <Bookmark>[
  localRow('b-mark', _b),
  remoteRow('b-mark', 'origin', _b, tracked: tracked),
  localRow('at-mark', _at),
];

/// The requests Create…, Move existing here… and the bookmark's Rename… and Move to… ask for, by label.
Map<String, GraphSheetRequest> _requests() {
  final asked = <GraphSheetRequest>[];
  final List<ZsMenuEntry> entries = _popover(bookmarks: _rows(tracked: false), ask: asked.add);
  final List<ZsMenuEntry> local = _row(entries, 'b-mark').submenu!;
  for (final item in <ZsMenuItem>[
    _row(local, 'Rename…'),
    _row(local, 'Move to…'),
    _row(entries, 'Create bookmark here…'),
    _row(entries, 'Move existing here…'),
  ]) {
    item.onSelected!();
  }
  return <String, GraphSheetRequest>{
    'rename': asked.first,
    'moveTo': asked[1],
    'create': asked[2],
    'moveHere': asked[3],
  };
}

/// The moves of [_rows]' bookmarks in [_layout]'s history around B; `b-mark` is on origin at B too when it is
/// [tracked].
FakeGraphDrops _drops({bool tracked = false}) => FakeGraphDrops(
  parents: const <String, List<String>>{
    _at: <String>[_b],
    _b: <String>[_empty],
    _side: <String>[_empty],
    _empty: <String>[],
  },
  // Not const: a test moves a bookmark or @, as a command in a terminal does.
  bookmarks: <String, String>{'b-mark': _b, 'at-mark': _at},
  tracked: <String, String>{if (tracked) 'b-mark': _b},
  revisions: <String, List<String>>{
    '@': <String>[_at],
    '@--': <String>[_empty],
    'side': <String>[_side],
  },
);

/// Runs every action as the worker does: each writes one operation `op<n>` (the head follows), except a command jj
/// refuses ([refuse]: it throws jj's refusal, writing nothing) and one that writes no operation ([noOp]: it answers
/// `committed: false` at the old head, with the hidden revisions an abandon skipped).
class _Actions implements GraphActions {
  final ran = <GraphAction>[];

  /// The commands jj refuses, with jj's refusal.
  final refuse = <String, ZanshinFfiException>{};

  /// The commands that write no operation, with the count of already hidden revisions each skips (an abandon's).
  final noOp = <String, int>{};

  var _ops = 0;

  @override
  Future<String> headOpId() async => 'op$_ops';

  @override
  Future<MutationResult> run(GraphAction action) async {
    ran.add(action);
    if (refuse[action.command] case final ZanshinFfiException refusal) {
      throw refusal;
    }
    final int? skipped = noOp[action.command];
    if (skipped == null) {
      _ops++;
    }
    return MutationResult(
      newOpId: 'op$_ops',
      committed: skipped == null,
      newChangeIds: const <String>[],
      abandonedChangeIds: const <String>[],
      workingCopyChangeId: null,
      finish: null,
      skippedHidden: action is GraphAbandon ? skipped ?? 0 : 0,
    );
  }

  @override
  Future<AbsorbResult> absorb(String from) async => AbsorbResult(
    mutation: await run(GraphAbsorb(from)),
    rewrittenChangeIds: const <String>[],
    sourceChangeId: from,
    numRebased: 0,
    skippedPaths: const <SkippedPath>[],
  );
}

/// Reads that never answer: the inspector's fetch stays pending.
class _Details implements GraphDetails {
  /// Every plan asked for, by change id; none combines a description, so the squash runs at once.
  final plans = <String>[];

  @override
  Future<ShowEntry> show(String commitId) => Completer<ShowEntry>().future;

  @override
  Future<ChangeActions> changeActions(String changeId) => Completer<ChangeActions>().future;

  @override
  Future<Diff> diff(
    String commitId, {
    List<String> paths = const [],
    bool summary = false,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) => Completer<Diff>().future;

  @override
  Future<List<HunkLine>> diffLines(
    String commitId, {
    required String path,
    required int start,
    required int end,
    DiffWhitespace whitespace = DiffWhitespace.exact,
  }) => Completer<List<HunkLine>>().future;

  @override
  Future<DiffContext> diffContext() async => (lines: 3, fromRepo: false);

  @override
  Future<void> setDiffContext(int lines) async {}

  @override
  Future<bool?> splitLegacyBookmarks() async => true;

  @override
  Future<SquashPlan> squashPlan(GraphSquash squash) async {
    plans.add(squash.revision!);
    return const SquashPlan(combinedDescription: null);
  }
}

GraphNameRequest _nameRequest(String label) => _requests()[label]! as GraphNameRequest;
