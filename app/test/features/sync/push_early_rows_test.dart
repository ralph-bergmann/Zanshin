// SPDX-License-Identifier: MIT

// The early rows against the REAL worker isolate and cdylib: what they name is compared with what the dry runs of the
// four modes name for the same repository, whose refs are moved, new, deleted, conflicted, untracked and unchanged.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/sync/push_early_rows.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart' show PushRowKey;
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../../helpers/test_worker.dart';

void main() {
  late ZanshinWorker worker;
  late Directory temp;
  late RepoHandle handle;
  late RemoteSync sync;
  late List<Bookmark> bookmarks;
  late List<Tag> tags;

  setUpAll(() async {
    worker = await startTestWorker();
    temp = Directory.systemTemp.createTempSync('zanshin_push_early_');
    handle = await _mixedRepo(worker, temp);
    sync = RepoRemoteSync(() => handle, config: (_) async => null);
    bookmarks = await sync.bookmarks();
    tags = await sync.tags();
  });

  tearDownAll(() async {
    await handle.close();
    await worker.close();
    temp.deleteSync(recursive: true);
  });

  for (final remotes in <List<String>>[
    <String>['origin'],
    <String>['upstream'],
    <String>['origin', 'upstream'],
  ]) {
    test("the early rows for ${remotes.join(' and ')} name what the four modes' dry runs name", () async {
      final planned = <(String, PushRowKey), PushRef>{
        for (final PushMode mode in PushMode.values)
          if (mode != PushMode.custom)
            for (final PushRemote remote
                in (await sync
                        .push(
                          PushRequest(remotes: remotes, mode: mode, dryRun: true),
                        )
                        .result)
                    .remotes)
              for (final PushRef ref in remote.refs) (remote.name, (kind: ref.kind, name: ref.name)): ref,
      };
      final early = <(String, PushRowKey), PushLine>{
        for (final PushEarlyRow row in pushEarlyRows(bookmarks: bookmarks, tags: tags, remotes: remotes))
          for (final MapEntry<String, PushLine>(key: remote, value: line) in row.lines.entries) (remote, row.key): line,
      };
      expect(early.keys.toSet(), planned.keys.toSet());
      for (final MapEntry<(String, PushRowKey), PushRef>(:key, value: ref) in planned.entries) {
        final PushLine line = early[key]!;
        // The lists count no commits for a tag and for an untracked bookmark, so they do not tell where it moves.
        final bool open =
            ref.before != null && ref.after != null && (ref.kind == PushRefKind.tag || ref.untracked != null);
        expect(line.kind, open ? isNull : ref.actionKind, reason: '$key');
        // jj leaves both out for a ref it refuses as conflicted or untracked; the early row then shows what exists.
        if (ref.before != null || ref.after != null) {
          expect(pushLineOf(ref), (kind: ref.actionKind, from: line.from, to: line.to), reason: '$key');
        }
      }
    });
  }

  test('each early row has its move per remote: a side that does not exist or is conflicted has no id, and an unknown '
      'direction or a conflict no kind', () {
    String side(PushLineTarget? target) => target == null ? '-' : _commits[target.commit] ?? target.commit;
    String show(PushEarlyRow row) => <String>[
      '${row.key.kind.name} ${row.key.name}',
      for (final MapEntry<String, PushLine>(key: remote, value: line) in row.lines.entries)
        '$remote ${side(line.from)}>${side(line.to)} ${line.kind?.name ?? '?'}',
    ].join(' | ');

    // The bookmarks stand as the repository's `ui.bookmark-list-sort-keys` (`name-`) has them.
    expect(
      pushEarlyRows(bookmarks: bookmarks, tags: tags, remotes: <String>['origin', 'upstream']).map(show),
      <String>[
        'bookmark same | upstream ->A add',
        'bookmark pending | origin ->B add | upstream ->B add',
        'bookmark new | origin ->B add | upstream ->B add',
        'bookmark moved | origin A>B forward | upstream B>B ?',
        'bookmark loose | origin A>B ? | upstream ->B add',
        'bookmark gone | origin A>- delete',
        'bookmark equal | origin A>A ? | upstream ->A add',
        'bookmark clash | origin C>- ? | upstream ->- ?',
        'bookmark back | origin B>A backward | upstream ->A add',
        'bookmark aside | origin C>B sideways | upstream ->B add',
        'tag t-gone | origin A>- delete',
        'tag t-moved | origin A>B ? | upstream ->B add',
        'tag t-new | origin ->B add | upstream ->B add',
        'tag t-same | upstream ->A add',
      ],
    );
  });

  test('the row order is the order of the lists: every local bookmark, then every local tag', () {
    expect(pushRowOrder(bookmarks: bookmarks, tags: tags).map((key) => '${key.kind.name} ${key.name}'), <String>[
      for (final name in <String>[
        'same',
        'pending',
        'new',
        'moved',
        'main',
        'loose',
        'gone',
        'equal',
        'clash',
        'back',
        'aside',
      ])
        'bookmark $name',
      for (final name in <String>['t-gone', 't-moved', 't-new', 't-same']) 'tag $name',
    ]);
  });
}

/// The fixture's commits by id: `A`, its child `B`, and `C` beside `B`.
final _commits = <String, String>{};

Future<String> _git(String path, List<String> args) async {
  final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
  if (result.exitCode != 0) {
    fail('git ${args.join(' ')} failed: ${result.stderr}');
  }
  return (result.stdout as String).trim();
}

/// A colocated repository below [temp] whose local bookmarks and tags differ in every way from its remotes `origin` and
/// `upstream`, two bare repositories.
Future<RepoHandle> _mixedRepo(ZanshinWorker worker, Directory temp) async {
  final path = '${temp.resolveSymbolicLinksSync()}/repo';
  final (:String a, :String b) = await _createGitRepo(path);
  final RepoHandle handle = await worker.convert(path);
  await worker.configSet(
    const ConfigScopeTarget(ConfigScope.repo),
    'ui.bookmark-list-sort-keys',
    '["name-"]',
    workspaceRoot: path,
  );
  await handle.gitFetch(remotes: const AllFetchRemotes()).result;
  await handle.tagSet(<String>['t-new'], revision: b);
  // Tracking the diverged `clash@origin` leaves the local bookmark conflicted. Origin does not have `pending` yet.
  await handle.bookmarkTrack(<String>[
    for (final name in <String>['same', 'pending', 'moved', 'gone', 'clash', 'main', 'back', 'aside']) '$name@origin',
    'main@upstream',
  ]);
  await handle.tagTrack(<String>['t-same@origin', 't-gone@origin', 't-moved@origin']);
  await handle.bookmarkDelete(<String>['gone']);
  await handle.tagDelete(<String>['t-gone']);
  // Both are tracked where origin has them; tracking a bookmark that is already elsewhere would merge the two.
  await handle.bookmarkSet(<String>['back'], revision: a);
  await handle.bookmarkSet(<String>['aside'], revision: b);
  await handle.tagSet(<String>['t-moved'], revision: b, allowMove: true);
  return handle;
}

/// Creates [_mixedRepo]'s Git repository at [path], with its remotes beside it; answers the ids of `A` and `B`.
Future<({String a, String b})> _createGitRepo(String path) async {
  final String root = Directory(path).parent.path;
  await Directory(path).create();
  await _git(path, <String>['init', '-b', 'main']);
  await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
  await _git(path, <String>['config', 'user.name', 'Test']);
  Future<String> commit(String name, List<String> onto) async {
    await _git(path, <String>['checkout', '--detach', ...onto]);
    await _git(path, <String>['commit', '--allow-empty', '-m', name, '--no-gpg-sign']);
    final String id = await _git(path, <String>['rev-parse', 'HEAD']);
    _commits[id] = name;
    return id;
  }

  await _git(path, <String>['commit', '--allow-empty', '-m', 'A', '--no-gpg-sign']);
  final String a = await _git(path, <String>['rev-parse', 'HEAD']);
  _commits[a] = 'A';
  final String b = await commit('B', <String>[a]);
  final String c = await commit('C', <String>[a]);
  await _git(path, <String>['checkout', 'main']);
  for (final remote in <String>['origin', 'upstream']) {
    await _git(root, <String>['init', '--bare', '-b', 'main', '$remote.git']);
    await _git(path, <String>['remote', 'add', remote, 'file://$root/$remote.git']);
  }
  await _git(path, <String>[
    'push',
    'origin',
    for (final name in <String>['same', 'moved', 'gone', 'equal', 'loose', 'theirs', 'main']) '$a:refs/heads/$name',
    '$b:refs/heads/back',
    for (final name in <String>['clash', 'aside']) '$c:refs/heads/$name',
    for (final name in <String>['t-same', 't-gone', 't-moved']) '$a:refs/tags/$name',
  ]);
  await _git(path, <String>['push', 'upstream', '$b:refs/heads/moved', '$a:refs/heads/main']);
  for (final (String name, String at) in <(String, String)>[
    ('same', a),
    ('gone', a),
    ('moved', b),
    ('clash', b),
    ('equal', a),
    ('loose', b),
    ('new', b),
    ('pending', b),
    ('back', b),
    ('aside', c),
  ]) {
    await _git(path, <String>['branch', name, at]);
  }
  return (a: a, b: b);
}
