// SPDX-License-Identifier: MIT

// One set of expectations for what "Move to…" says before a bookmark moves to a typed revision, run against
// FakeGraphDrops and against RepoGraphDrops on the REAL worker isolate and cdylib. The real side then runs the move as
// well: jj's own warning has to come exactly where the popover warned.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_card_menu.dart' show graphTypedMoveLeavesBehind;
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../helpers/fake_graph_drops.dart';
import '../helpers/test_worker.dart';

/// Stands in a case for the short change ID of `a`, as its card shows it.
const _shortOfA = 'short ID of a';

/// Each case: the bookmark, the typed text, and what the popover makes of it: no warning (null), the first sentence
/// (false) or both (true).
///
/// `old` is on a, `main` on c and `side` on d. Origin has `main` at b, tracked. The other two are on no remote.
///
///     a ← b ← c
///     │   └ @
///     └ d
const _cases = <(String, String, bool?)>[
  ('main', '@-', false),
  ('main', 'side', true),
  ('main', _shortOfA, true),
  ('side', 'old', false),
  ('main', 'main', null),
  ('old', 'main', null),
  ('old', '@', null),
  ('main', 'gone', null),
  ('main', 'side(', null),
  ('main', 'none()', null),
  ('main', 'main | side', null),
];

void main() {
  group('FakeGraphDrops', () {
    for (final (String name, String typed, bool? leavesBehind) in _cases) {
      test('$name to $typed', () async {
        final drops = FakeGraphDrops(
          parents: const <String, List<String>>{
            'a': <String>[],
            'b': <String>['a'],
            'c': <String>['b'],
            'd': <String>['a'],
            '@': <String>['b'],
          },
          bookmarks: const <String, String>{'old': 'a', 'main': 'c', 'side': 'd'},
          tracked: const <String, String>{'main': 'b'},
          revisions: const <String, List<String>>{
            '@-': <String>['b'],
            _shortOfA: <String>['a'],
            'none()': <String>[],
            'main | side': <String>['c', 'd'],
          },
        );
        expect(await graphTypedMoveLeavesBehind(drops, name: name, revision: typed), leavesBehind);
      });
    }
  });

  group('RepoGraphDrops', () {
    late ZanshinWorker worker;
    late ProjectRepo repo;
    late String path;
    late String shortOfA;

    setUpAll(() async => worker = await startTestWorker());

    tearDownAll(() => worker.close());

    setUp(() async {
      final Directory dir = Directory.systemTemp.createTempSync('zanshin_drops_conformance_');
      addTearDown(() => dir.delete(recursive: true));
      path = dir.resolveSymbolicLinksSync();
      await _git(path, <String>['init', '-b', 'main']);
      await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
      await _git(path, <String>['config', 'user.name', 'Test']);
      Future<void> commit(String subject) =>
          _git(path, <String>['commit', '--allow-empty', '-m', subject, '--no-gpg-sign']);
      for (final subject in <String>['a', 'b', 'c']) {
        await commit(subject);
      }
      await _git(path, <String>['update-ref', 'refs/remotes/origin/main', 'main~1']);
      await _git(path, <String>['branch', 'old', 'main~2']);
      await _git(path, <String>['checkout', '-b', 'side', 'old']);
      await commit('d');
      repo = (await WorkerProjectRepos(worker).convert(path)).repo;
      addTearDown(repo.close);
      await RepoGraphActions(repo).run(const GraphBookmarkTrack('main', 'origin'));
      await repo.handle.newChange(<String>[(await repo.handle.show(revset: 'main-')).single.change.id]);
      final FoundChange a = (await repo.handle.findChanges(
        (await repo.handle.opLog(limit: 1)).first.id,
        'old',
        limit: 1,
        shortPrefixes: (await repo.handle.logDefaults()).shortPrefixes,
      )).entries.single;
      shortOfA = a.changeId.substring(0, a.changePrefixLen);
    });

    /// What the popover makes of [name] moving to [typed], then what jj says when it moves there: whether it warns, or
    /// null when it refuses.
    Future<(bool?, bool?)> ask(String name, String typed) async {
      final bool? leavesBehind = await graphTypedMoveLeavesBehind(RepoGraphDrops(repo), name: name, revision: typed);
      try {
        final MutationResult moved = await repo.handle.bookmarkMove(<String>[name], to: typed);
        return (
          leavesBehind,
          moved.warnings.any((warning) => warning.code == ZanshinWarningCode.bookmarkMovedBackwards),
        );
      } on ZanshinFfiException {
        return (leavesBehind, null);
      }
    }

    for (final (String name, String typed, bool? leavesBehind) in _cases) {
      test('$name to $typed', () async {
        final (bool? told, bool? warned) = await ask(name, typed == _shortOfA ? shortOfA : typed);
        expect(told, leavesBehind);
        expect(warned ?? false, leavesBehind != null, reason: "jj's own warning");
      });
    }

    test('a file edited since the last snapshot: @ is the change jj moves to, not the one before the edit', () async {
      await repo.handle.bookmarkCreate(<String>['here'], revision: (await repo.handle.status()).workingCopyChangeId);
      File('$path/edited').writeAsStringSync('since');
      expect(await ask('here', '@'), (null, false));
    });
  });
}

Future<void> _git(String path, List<String> args) async {
  final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
  if (result.exitCode != 0) {
    fail('git ${args.join(' ')} failed: ${result.stderr}');
  }
}
