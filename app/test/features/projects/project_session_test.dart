// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncCallback, ValueGetter;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';

import '../../helpers/fake_projects.dart';

/// Long beyond any disk write: a call still out after it waits on something held.
const _held = Duration(seconds: 5);

/// Starts a creation or clone of `/r/new` in a session.
typedef _Start = Future<ProjectOpenOutcome> Function(
  ProjectSession session, {
  String? group,
  int? index,
  ValueGetter<bool>? opens,
});

final _starts = <(String, _Start)>[
  (
    'a conversion',
    (session, {group, index, opens}) => session.convert('/r/new', group: group, index: index, opens: opens),
  ),
  (
    'an init',
    (session, {group, index, opens}) => session.initRepo('/r/new', group: group, index: index, opens: opens),
  ),
  (
    'a clone',
    (session, {group, index, opens}) => session.clone(
      url: 'https://example.invalid/x.git',
      destination: '/r/new',
      group: group,
      index: index,
      opens: opens,
    ),
  ),
];

void main() {
  late Directory dir;
  late SettingsStore store;
  late ProjectRegistry registry;
  late FakeProjectRepos repos;
  late ProjectSession session;
  final warnings = <LogRecord>[];
  late StreamSubscription<LogRecord> logs;
  final now = DateTime(2026, 10, 18, 14, 30);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('project_session_test');
    store = await SettingsStore.load(File('${dir.path}/settings.json'));
    registry = ProjectRegistry(store);
    repos = FakeProjectRepos();
    session = ProjectSession(registry: registry, repos: repos, clock: () => now);
    warnings.clear();
    logs = Logger.root.onRecord.listen((record) {
      if (record.loggerName == 'zanshin.projects' && record.level >= Level.WARNING) {
        warnings.add(record);
      }
    });
  });

  tearDown(() async {
    await logs.cancel();
    session.dispose();
    await dir.delete(recursive: true);
  });

  /// Runs after everything queued so far: opening the open project again does nothing but take its turn.
  Future<void> drain() async {
    final String? open = session.current?.path;
    if (open != null) {
      await session.open(open);
    }
  }

  Future<void> register(List<String> paths) async {
    for (final path in paths) {
      await registry.add(path);
    }
  }

  group('launch', () {
    test('the stored project opens with its first reading; the capsule has its entry', () async {
      await register(<String>['/r/a']);
      await registry.setOpen('/r/a');
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty, bookmark: 'main');

      await session.reopenLast();

      expect(repos.log, <String>['detect /r/a', 'open /r/a', 'read /r/a']);
      expect(
        session.current,
        ProjectEntry(path: '/r/a', name: 'a', lastOpened: now.toUtc(), status: ProjectStatus.dirty, bookmark: 'main'),
      );
      expect(session.repo, same(repos.repoAt('/r/a')));
      expect(registry.value.openProject, '/r/a');
    });

    test('a stored project that is gone opens nothing, is marked missing and is no longer the open one', () async {
      await register(<String>['/r/gone']);
      await registry.recordState('/r/gone', ProjectStatus.clean, 'main');
      await registry.setOpen('/r/gone');
      repos.detections['/r/gone'] = const RepoDetectResult(kind: RepoKind.pathNotFound);

      await session.reopenLast();

      expect(repos.log, <String>['detect /r/gone']);
      expect(session.current, isNull);
      expect(registry.value.openProject, isNull);
      expect(registry.entry('/r/gone')!.status, ProjectStatus.missing);
      expect(registry.entry('/r/gone')!.bookmark, 'main');
      expect(warnings, isEmpty);
    });

    test('a stored project whose open fails stays stored, so the next launch tries again', () async {
      await register(<String>['/r/a']);
      await registry.setOpen('/r/a');
      repos.openFailures['/r/a'] = const ZanshinFfiException('jj.jj_lib_error');

      await session.reopenLast();

      expect(session.current, isNull);
      expect(session.lastFailure?.code, 'jj.jj_lib_error');
      expect(registry.value.openProject, '/r/a');
      final ProjectFailedOpen failed = session.failedOpens.value.single;
      expect(failed.path, '/r/a');
      expect(failed.outcome, same(session.lastFailure), reason: 'the Projects window gets the failure');
      expect(session.takeFailedOpens(), <ProjectFailedOpen>[failed]);
      expect(session.failedOpens.value, isEmpty, reason: 'it is shown once');
    });

    test('two failed opens reported before anyone takes them are both taken, in order, once', () {
      const gone = ProjectNotARepo(RepoKind.pathNotFound);
      const broken = ProjectOpenFailed('jj.jj_lib_error', null);
      session
        ..reportFailedOpen('/r/gone', gone)
        ..reportFailedOpen('/r/a', broken);

      expect(session.takeFailedOpens(), const <ProjectFailedOpen>[
        (path: '/r/gone', outcome: gone),
        (path: '/r/a', outcome: broken),
      ]);
      expect(session.takeFailedOpens(), isEmpty);
    });

    test('a stored project that is gone reports that its folder does not exist', () async {
      await register(<String>['/r/gone']);
      await registry.setOpen('/r/gone');
      repos.detections['/r/gone'] = const RepoDetectResult(kind: RepoKind.pathNotFound);

      await session.reopenLast();

      expect(session.failedOpens.value.single.path, '/r/gone');
      expect(
        session.failedOpens.value.single.outcome,
        isA<ProjectNotARepo>().having((outcome) => outcome.kind, 'kind', RepoKind.pathNotFound),
      );
    });

    for (final (String name, RepoDetectResult detected) in <(String, RepoDetectResult)>[
      ('a Git repository', const RepoDetectResult(kind: RepoKind.git)),
      ('a plain folder', const RepoDetectResult(kind: RepoKind.neither)),
      (
        'a folder inside a repository',
        const RepoDetectResult(kind: RepoKind.neither, suggestedRoot: '/r', suggestedKind: RepoKind.jj),
      ),
    ]) {
      test('a stored path that is now $name is no longer the open project, and nothing is reported', () async {
        await register(<String>['/r/a']);
        await registry.setOpen('/r/a');
        repos.detections['/r/a'] = detected;

        await session.reopenLast();

        expect(registry.value.openProject, isNull);
        expect(session.failedOpens.value, isEmpty);
      });
    }

    test('nothing stored: no detect, no open', () async {
      await register(<String>['/r/a']);

      await session.reopenLast();

      expect(repos.log, isEmpty);
      expect(session.current, isNull);
    });
  });

  group('open and switch', () {
    test('a switch detects, opens and reads the new project, switches to it, then closes the old one', () async {
      await register(<String>['/r/a', '/r/b']);
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty, bookmark: 'main');
      await session.open('/r/a');
      repos.log.clear();
      final notified = <String?>[];
      session.addListener(() {
        final String? path = session.current?.path;
        if (notified.isEmpty || notified.last != path) {
          notified.add(path);
          repos.log.add('current $path');
        }
      });

      final ProjectOpenOutcome outcome = await session.open('/r/b');

      expect(outcome, isA<ProjectOpened>());
      expect(repos.log, <String>[
        'detect /r/b',
        'open /r/b',
        'read /r/b',
        'current /r/a',
        'current /r/b',
        'close /r/a',
      ]);
      expect(repos.repoAt('/r/a').closed, isTrue);
      expect(session.current?.path, '/r/b');
      expect(registry.value.openProject, '/r/b');
      expect(registry.entry('/r/b')!.lastOpened, now.toUtc());
      expect(registry.entry('/r/b')!.lastOpened!.isUtc, isTrue);
      expect(registry.entry('/r/a')!.status, ProjectStatus.dirty, reason: 'a keeps its last state');
      expect(registry.entry('/r/a')!.bookmark, 'main');
      expect(session.recent.map((project) => project.path), <String>['/r/b', '/r/a']);
    });

    test('opening the open project again does nothing', () async {
      await register(<String>['/r/a']);
      await session.open('/r/a');
      repos.log.clear();

      expect(await session.open('/r/a'), isA<ProjectOpened>());
      expect(repos.log, isEmpty);
    });

    test('an open asks whether it may in its turn, after the opens before it: false opens nothing', () async {
      await register(<String>['/r/a', '/r/b', '/r/c']);
      await session.open('/r/a');
      final currentAtAsk = <String?>[];
      ValueGetter<bool> answers(bool answer) => () {
        currentAtAsk.add(session.current?.path);
        return answer;
      };

      final Future<ProjectOpenOutcome> before = session.open('/r/b');
      var left = 0;
      session.leaving.addListener(() => left++);
      final ProjectOpenOutcome refused = await session.open('/r/c', opens: answers(false));
      expect(left, 0, reason: 'nothing is left');
      expect(await before, isA<ProjectOpened>());
      expect(refused, isA<ProjectSwitchCancelled>());
      expect(session.current?.path, '/r/b');
      expect(repos.log, isNot(contains('detect /r/c')));

      expect(await session.open('/r/c', opens: answers(true)), isA<ProjectOpened>());
      expect(left, 1);
      expect(session.current?.path, '/r/c');
      expect(currentAtAsk, <String>['/r/b', '/r/b', '/r/b'], reason: 'refused, then before and after the leave');
    });

    test('an open that asks whether it may does not come before a close that waits its turn', () async {
      await register(<String>['/r/a', '/r/b']);
      await session.open('/r/a');

      final Future<ProjectOpenOutcome> opening = session.open('/r/b', opens: () => true);
      await session.closeProject();
      expect(await opening, isA<ProjectSwitchCancelled>());
      expect(session.current, isNull);
    });

    test('a path the registry does not hold is added when it opens', () async {
      await session.open('/r/new');

      expect(
        session.current,
        ProjectEntry(path: '/r/new', name: 'new', lastOpened: now.toUtc(), status: ProjectStatus.clean),
      );
    });

    test('a failed open keeps the current project, records the failure and logs only its code', () async {
      await register(<String>['/r/a', '/r/b']);
      await session.open('/r/a');
      final ProjectsSettings before = registry.value;
      repos.openFailures['/r/b'] = const ZanshinFfiException('jj.repo_not_found', '/r/b');

      final ProjectOpenOutcome outcome = await session.open('/r/b');

      expect(
        outcome,
        isA<ProjectOpenFailed>()
            .having((o) => o.code, 'code', 'jj.repo_not_found')
            .having((o) => o.context, 'context', '/r/b'),
      );
      expect(session.current?.path, '/r/a');
      expect(session.repo, same(repos.repoAt('/r/a')));
      expect(repos.repoAt('/r/a').closed, isFalse);
      expect(session.lastFailure?.code, 'jj.repo_not_found');
      expect(registry.value, before);
      final String warning = warnings.single.message;
      expect(warning, contains('jj.repo_not_found'));
      expect(warning, isNot(contains('/r/')));

      await session.open('/r/a');
      expect(session.lastFailure, isNotNull, reason: 'the open project again changes nothing');
      repos.openFailures.clear();
      await session.open('/r/b');
      expect(session.lastFailure, isNull, reason: 'a project opened');
    });

    test("a failed open keeps jj's hints, in jj's order", () async {
      await register(<String>['/r/a']);
      repos.openFailures['/r/a'] = const ZanshinFfiException.withReport(
        'jj.config_error',
        'Config error',
        precondition: null,
        warnings: <ZanshinWarning>[],
        hints: <String>['Check the config file: /c.toml', 'second hint'],
      );

      expect(
        await session.open('/r/a'),
        isA<ProjectOpenFailed>().having((o) => o.hints, 'hints', <String>[
          'Check the config file: /c.toml',
          'second hint',
        ]),
      );
      expect(session.lastFailure?.hints, hasLength(2));
    });

    test('a detect that throws is a failed open', () async {
      repos.detectFailures['/r/a'] = const ZanshinFfiException('jj.detect_failed');

      expect(await session.open('/r/a'), isA<ProjectOpenFailed>().having((o) => o.code, 'code', 'jj.detect_failed'));
      expect(repos.log, <String>['detect /r/a']);
      expect(warnings.single.message, contains('jj.detect_failed'));
    });

    test('a path that is gone is not a repository; its entry is missing and leaves Recent', () async {
      await register(<String>['/r/a', '/r/b']);
      await session.open('/r/b');
      await session.open('/r/a');
      final Iterable<String> recentBefore = session.recent.map((project) => project.path);
      expect(recentBefore, <String>['/r/a', '/r/b']);
      repos.detections['/r/b'] = const RepoDetectResult(kind: RepoKind.pathNotFound);

      expect(await session.open('/r/b'), isA<ProjectNotARepo>().having((o) => o.kind, 'kind', RepoKind.pathNotFound));
      expect(registry.entry('/r/b')!.status, ProjectStatus.missing);
      expect(session.current?.path, '/r/a');
      final Iterable<String> recentAfterGone = session.recent.map((project) => project.path);
      expect(recentAfterGone, <String>['/r/a']);

      repos.detections['/r/unregistered'] = const RepoDetectResult(kind: RepoKind.pathNotFound);
      await session.open('/r/unregistered');
      expect(registry.entry('/r/unregistered'), isNull, reason: 'a missing path is not added');
    });

    for (final kind in <RepoKind>[RepoKind.git, RepoKind.neither]) {
      test('a ${kind.name} folder is not opened', () async {
        repos.detections['/r/x'] = RepoDetectResult(kind: kind);

        expect(await session.open('/r/x'), isA<ProjectNotARepo>().having((o) => o.kind, 'kind', kind));
        expect(repos.log, <String>['detect /r/x']);
        expect(session.current, isNull);
      });
    }

    test('a folder inside a repository reports the root for the caller to offer and opens nothing', () async {
      repos.detections['/r/a/src'] = const RepoDetectResult(
        kind: RepoKind.neither,
        suggestedRoot: '/r/a',
        suggestedKind: RepoKind.jj,
      );

      final ProjectOpenOutcome outcome = await session.open('/r/a/src');

      expect(
        outcome,
        isA<ProjectInsideRepo>().having((o) => o.root, 'root', '/r/a').having((o) => o.kind, 'kind', RepoKind.jj),
      );
      expect(repos.log, <String>['detect /r/a/src']);
    });

    test('a check answers how an open would end, opens nothing and does not wait its turn', () async {
      await register(<String>['/r/a', '/r/gone']);
      await session.open('/r/a');
      repos
        ..detections['/r/git'] = const RepoDetectResult(kind: RepoKind.git)
        ..detections['/r/gone'] = const RepoDetectResult(kind: RepoKind.pathNotFound)
        ..openGate = Completer<void>()
        ..log.clear();
      final Future<ProjectOpenOutcome> held = session.open('/r/b');

      expect(await session.check('/r/a').timeout(_held), isNull, reason: 'the open project');
      expect(await session.check('/r/jj').timeout(_held), isNull);
      expect(
        await session.check('/r/git').timeout(_held),
        isA<ProjectNotARepo>().having((o) => o.kind, 'kind', RepoKind.git),
      );
      expect(
        await session.check('/r/gone').timeout(_held),
        isA<ProjectNotARepo>().having((o) => o.kind, 'kind', RepoKind.pathNotFound),
      );
      expect(registry.entry('/r/gone')!.status, ProjectStatus.missing);
      expect(registry.entry('/r/jj'), isNull, reason: 'a check registers nothing');
      expect(session.current?.path, '/r/a');

      repos.openGate!.complete();
      await held;
      expect(repos.log.where((line) => line.startsWith('detect')), <String>[
        'detect /r/b',
        'detect /r/jj',
        'detect /r/git',
        'detect /r/gone',
      ]);
      expect(repos.log.where((line) => line.startsWith('open')), <String>['open /r/b']);
    });

    test('opens and closes run one at a time, in call order', () async {
      await register(<String>['/r/a', '/r/b', '/r/c']);
      await Future.wait(<Future<Object?>>[
        session.open('/r/a'),
        session.open('/r/b'),
        session.closeProject(),
        session.open('/r/c'),
      ]);

      expect(repos.log, <String>[
        'detect /r/a',
        'open /r/a',
        'read /r/a',
        'detect /r/b',
        'open /r/b',
        'read /r/b',
        'close /r/a',
        'close /r/b',
        'detect /r/c',
        'open /r/c',
        'read /r/c',
      ]);
      expect(session.current?.path, '/r/c');
    });

    test('closing the project closes the handle; no project is open, its entry keeps its last state', () async {
      await register(<String>['/r/a']);
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.conflict, bookmark: 'fix');
      await session.open('/r/a');

      await session.closeProject();

      expect(repos.repoAt('/r/a').closed, isTrue);
      expect(session.current, isNull);
      expect(session.repo, isNull);
      expect(registry.value.openProject, isNull);
      expect(registry.entry('/r/a')!.status, ProjectStatus.conflict);
      expect(registry.entry('/r/a')!.bookmark, 'fix');
      await session.closeProject();
      expect(repos.log.where((line) => line.startsWith('close')), hasLength(1));
    });

    test("a switch and a close return while the old handle's close waits on its running call", () async {
      await register(<String>['/r/a', '/r/b']);
      await session.open('/r/a');
      repos.closeGate = Completer<void>();

      // The settings store writes to disk: a timeout, not an emptied event queue, tells waiting from slow.
      await session.open('/r/b').timeout(_held);
      expect(session.current?.path, '/r/b');
      expect(repos.log, contains('close /r/a'), reason: 'the close is asked for at once');
      expect(repos.repoAt('/r/a').closed, isFalse);

      await session.closeProject().timeout(_held);
      expect(session.current, isNull);
      expect(repos.log, contains('close /r/b'));

      repos.closeGate!.complete();
      await pumpEventQueue();
      expect(repos.repoAt('/r/a').closed, isTrue);
      expect(repos.repoAt('/r/b').closed, isTrue);
    });

    test('leaving fires as a switch or a close is asked for, before its turn, and when a creation or clone is through; '
        'not for the open project or with none open', () async {
      var left = 0;
      session.leaving.addListener(() => left++);
      await register(<String>['/r/a', '/r/b']);
      await session.closeProject();
      await session.open('/r/a');
      expect(left, 0, reason: 'no project was open');

      // Every call below waits behind a held reading: the signal comes before its turn.
      repos.readGate = Completer<void>();
      session.refresh();
      final Future<void> again = session.open('/r/a');
      expect(left, 0, reason: 'the open project again leaves nothing');
      final Future<void> switched = session.open('/r/b');
      expect(left, 1);
      final Future<void> closed = session.closeProject();
      expect(left, 2);
      repos.readGate!.complete();
      await Future.wait(<Future<void>>[again, switched, closed]);

      for (final create in <AsyncCallback>[() => session.convert('/r/c'), () => session.initRepo('/r/d')]) {
        await session.open('/r/a');
        left = 0;
        repos.creationGate = Completer<void>();
        final Future<void> created = create();
        await pumpEventQueue();
        expect(left, 0, reason: 'a running creation leaves nothing yet');
        repos.creationGate!.complete();
        await created;
        expect(left, 1, reason: "a creation's switch");
      }

      await session.open('/r/a');
      left = 0;
      repos.cloneGate = Completer<void>();
      final Future<void> cloned = session.clone(url: 'https://example.invalid/x.git', destination: '/r/e');
      await pumpEventQueue();
      expect(left, 0, reason: "a clone's network part runs beside the queue and leaves nothing yet");
      repos.cloneGate!.complete();
      await cloned;
      expect(left, 1, reason: "a clone's switch");

      await session.open('/r/a');
      final ticket = CloneTicket();
      repos.cloneGate = Completer<void>();
      final Future<ProjectOpenOutcome> cancelled = session.clone(
        url: 'https://example.invalid/x.git',
        destination: '/r/f',
        ticket: ticket,
      );
      await pumpEventQueue();
      await ticket.cancel();
      expect(await cancelled, isA<ProjectSwitchCancelled>());
      expect(left, 2, reason: 'only the open of /r/a left; a cancelled clone switches nowhere');
    });
  });

  group('readings', () {
    test('a stale reading marks the project stale and keeps its bookmark label', () async {
      await register(<String>['/r/a']);
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty, bookmark: 'main');
      await session.open('/r/a');
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.stale);

      repos.repoAt('/r/a').emitChange();
      await drain();

      expect(session.current!.status, ProjectStatus.stale);
      expect(session.current!.bookmark, 'main');
    });

    test('any other failed reading keeps the last state and logs its code', () async {
      await register(<String>['/r/a']);
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty, bookmark: 'main');
      await session.open('/r/a');
      repos.readFailures['/r/a'] = const ZanshinFfiException('jj.jj_lib_error', 'detail');

      repos.repoAt('/r/a').emitChange();
      await drain();

      expect(session.current!.status, ProjectStatus.dirty);
      expect(session.current!.bookmark, 'main');
      expect(warnings.single.message, contains('jj.jj_lib_error'));
    });

    test('a first reading that fails opens the project with its stored state', () async {
      await register(<String>['/r/a']);
      await registry.recordState('/r/a', ProjectStatus.clean, 'old');
      repos.readFailures['/r/a'] = const ZanshinFfiException('jj.jj_lib_error');

      expect(await session.open('/r/a'), isA<ProjectOpened>());
      expect(session.current!.status, ProjectStatus.clean);
      expect(session.current!.bookmark, 'old');
    });

    test('an operation reads again; operations during a reading coalesce into one more', () async {
      await register(<String>['/r/a']);
      await session.open('/r/a');
      final FakeProjectRepo repo = repos.repoAt('/r/a');
      repos.onRead = (repo) {
        if (repo.reads == 2) {
          repo
            ..emitChange()
            ..emitChange()
            ..emitChange();
        }
      };
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty, bookmark: 'feat');

      repo.emitChange();
      await drain();
      await drain();

      expect(repo.reads, 3);
      expect(session.current!.status, ProjectStatus.dirty);
      expect(session.current!.bookmark, 'feat');
    });

    test("a reading's own operation reads exactly once more, then it is quiet", () async {
      await register(<String>['/r/a']);
      await session.open('/r/a');
      final FakeProjectRepo repo = repos.repoAt('/r/a');
      repos.onRead = (repo) {
        if (repo.reads == 2) {
          repo.emitChange();
        }
      };

      repo.emitChange();
      await drain();
      await drain();

      expect(repo.reads, 3);
    });

    test('an operation during the first reading reads once more right after the switch', () async {
      await register(<String>['/r/a']);
      repos.onRead = (repo) {
        if (repo.reads == 1) {
          repo.emitChange();
        }
      };

      await session.open('/r/a');
      await drain();

      expect(repos.repoAt('/r/a').reads, 2);
    });

    test(
      'refresh reads the open project once more; calls before it runs coalesce; without a project it reads nothing',
      () async {
        session.refresh();
        await register(<String>['/r/a']);
        await session.open('/r/a');
        expect(repos.log, <String>['detect /r/a', 'open /r/a', 'read /r/a'], reason: 'the queued refresh read nothing');
        final FakeProjectRepo repo = repos.repoAt('/r/a');
        repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty);

        session
          ..refresh()
          ..refresh();
        await drain();

        expect(repo.reads, 2);
        expect(session.current!.status, ProjectStatus.dirty);
      },
    );

    test('Story 10.51: refreshed completes only after its reading ran and was recorded', () async {
      await register(<String>['/r/a']);
      await session.open('/r/a');
      final FakeProjectRepo repo = repos.repoAt('/r/a');
      repos
        ..readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty)
        ..readGate = Completer<void>();
      var done = false;
      final Future<void> refreshed = session.refreshed();
      unawaited(refreshed.then((_) => done = true));
      // Not drain(): it would queue behind the held reading.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((repo.reads, done), (2, false), reason: 'the reading is held');

      repos.readGate!.complete();
      await refreshed;
      expect(session.current!.status, ProjectStatus.dirty, reason: 'recorded before it completed');
    });

    test('refreshed answers whether its reading succeeded', () async {
      await register(<String>['/r/a']);
      await session.open('/r/a');
      expect(await session.refreshed(), isTrue);
      repos.readFailures['/r/a'] = const ZanshinFfiException('jj.demo');
      expect(await session.refreshed(), isFalse);
      repos.readFailures.remove('/r/a');
      expect(await session.refreshed(), isTrue);
    });

    test("the old project's operations no longer read once it was switched away from", () async {
      await register(<String>['/r/a', '/r/b']);
      await session.open('/r/a');
      final FakeProjectRepo a = repos.repoAt('/r/a');
      await session.open('/r/b');
      expect(a.listened, isFalse);

      a.emitChange();
      await drain();

      expect(a.reads, 1);
      expect(repos.log.where((line) => line == 'read /r/a'), hasLength(1));
      expect(repos.repoAt('/r/b').reads, 1);
    });
  });

  test('the store\'s notifications reach the session\'s listeners', () async {
    var notifications = 0;
    session.addListener(() => notifications++);
    await registry.add('/r/a');
    expect(notifications, 1);
  });

  test('disposing the session closes the open repository', () async {
    final local = ProjectSession(registry: registry, repos: repos);
    await local.open('/r/a');
    local.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(repos.repoAt('/r/a').closed, isTrue);
  });

  test('a refresh still queued when the session is disposed raises nothing from the closed repository', () async {
    final local = ProjectSession(registry: registry, repos: repos);
    await local.open('/r/a');
    // The refresh is unawaited: the closed repository's StateError would reach the zone unless the queue takes it.
    final uncaught = <Object>[];
    await runZonedGuarded(() async {
      local
        ..refresh()
        ..dispose();
      await Future<void>.delayed(Duration.zero);
    }, (error, _) => uncaught.add(error));
    expect(uncaught, isEmpty);
  });

  group('Story 11.6: placement, canonical paths and adding', () {
    test('a new path opens at its placement; the open outcome carries no warnings', () async {
      final String group = await registry.addGroup('G');
      await registry.add('/r/a', group: group);

      final ProjectOpenOutcome outcome = await session.open('/r/new', group: group, index: 0);

      expect(outcome, isA<ProjectOpened>().having((o) => o.warnings, 'warnings', isEmpty));
      expect(registry.entry('/r/new')!.group, group);
      expect(registry.entry('/r/new')!.order, 0);
      expect(registry.entry('/r/a')!.order, 1);
    });

    test('another spelling of a registered path opens that entry and adds nothing', () async {
      final String real = (await Directory('${dir.path}/real').create()).resolveSymbolicLinksSync();
      await Link('${dir.path}/alias').create(real);
      await registry.add(real);

      await session.open('$real/');
      await session.closeProject();
      await session.open('${dir.path}/alias');

      expect(registry.value.projects, hasLength(1));
      expect(repos.log.where((line) => line.startsWith('open ')), <String>['open $real', 'open $real']);
      expect(session.current?.path, real);
    });

    test('a new path registers canonical: its symlinks resolved', () async {
      final String real = (await Directory('${dir.path}/real').create()).resolveSymbolicLinksSync();
      await Link('${dir.path}/alias').create(real);

      await session.open('${dir.path}/alias/');

      expect(registry.value.projects.single.path, real);
      expect(repos.log.first, 'detect $real');
    });

    test('add registers a jj workspace without opening it; a listed path is not detected again', () async {
      final String group = await registry.addGroup('G');

      final ProjectOpenOutcome added = await session.add('/r/a', group: group, index: 0);
      final ProjectOpenOutcome again = await session.add('/r/a/');

      final TypeMatcher<ProjectAdded> addedA = isA<ProjectAdded>().having((o) => o.path, 'path', '/r/a');
      expect(added, addedA);
      expect(again, addedA);
      expect(repos.log, <String>['detect /r/a']);
      expect(registry.entry('/r/a')!.group, group);
      expect(session.current, isNull);
    });

    test('add reports a Git repository and registers nothing', () async {
      repos.detections['/r/git'] = const RepoDetectResult(kind: RepoKind.git);

      expect(await session.add('/r/git'), isA<ProjectNotARepo>().having((o) => o.kind, 'kind', RepoKind.git));
      expect(registry.value.projects, isEmpty);
    });
  });

  group('Story 11.6: creations', () {
    const identityMissing = ZanshinWarning(
      code: ZanshinWarningCode.identityMissing,
      message: 'Name and email not configured. Until configured, your commits will be created with the empty identity.',
    );

    test('convert runs without detecting, registers at its placement, opens and carries its warnings', () async {
      final String group = await registry.addGroup('G');
      repos.creationWarnings['/r/git'] = const <ZanshinWarning>[identityMissing];

      final ProjectOpenOutcome outcome = await session.convert('/r/git', group: group, index: 0);

      expect(outcome, isA<ProjectOpened>().having((o) => o.warnings, 'warnings', <ZanshinWarning>[identityMissing]));
      expect(repos.log, <String>['convert /r/git', 'read /r/git']);
      expect(session.current?.path, '/r/git');
      expect(session.repo, same(repos.repoAt('/r/git')));
      expect(registry.entry('/r/git')!.group, group);
      expect(registry.value.openProject, '/r/git');
    });

    test('a creation with warnings sets the open report once; one without, and an open, set none', () async {
      repos.creationWarnings['/r/git'] = const <ZanshinWarning>[identityMissing];
      var reports = 0;
      session.openReport.addListener(() => reports++);

      await session.convert('/r/git');

      final ProjectOpenReport? report = session.openReport.value;
      expect(report?.name, registry.entry('/r/git')!.name);
      expect(report?.warnings, <ZanshinWarning>[identityMissing]);
      expect(session.takeOpenReport(), same(report));
      final ProjectOpenReport? reportAfterTake = session.openReport.value;
      expect(reportAfterTake, isNull);
      expect(session.takeOpenReport(), isNull);

      await session.initRepo('/r/plain');
      await session.open('/r/a');
      final ProjectOpenReport? reportAfterOpen = session.openReport.value;
      expect(reportAfterOpen, isNull);
      expect(reports, 2, reason: 'set once, cleared once');
    });

    test("a later open without warnings drops a pending report: no window shows the earlier project's", () async {
      repos.creationWarnings['/r/git'] = const <ZanshinWarning>[identityMissing];
      await session.convert('/r/git');
      final ProjectOpenReport? reportAfterConvert = session.openReport.value;
      expect(reportAfterConvert, isNotNull);

      await session.open('/r/a');

      final ProjectOpenReport? reportAfterOpen = session.openReport.value;
      expect(reportAfterOpen, isNull);
    });

    test('a failed conversion registers nothing, keeps the open project and carries the failure', () async {
      await session.open('/r/a');
      repos.creationFailures['/r/git'] = const ZanshinFfiException.withReport(
        'jj.convert_failed',
        'detail',
        precondition: null,
        warnings: <ZanshinWarning>[identityMissing],
      );

      final ProjectOpenOutcome outcome = await session.convert('/r/git');

      expect(
        outcome,
        isA<ProjectOpenFailed>()
            .having((o) => o.code, 'code', 'jj.convert_failed')
            .having((o) => o.context, 'context', 'detail')
            .having((o) => o.warnings, 'warnings', <ZanshinWarning>[identityMissing]),
      );
      expect(registry.entry('/r/git'), isNull);
      expect(session.current?.path, '/r/a');
      expect(session.lastFailure?.code, 'jj.convert_failed');
      expect(warnings.single.message, 'converting a project failed: jj.convert_failed');
    });

    test('initRepo creates, registers last at the top level and opens', () async {
      await registry.add('/r/a');

      expect(await session.initRepo('/r/plain'), isA<ProjectOpened>());

      expect(repos.log, <String>['init /r/plain', 'read /r/plain']);
      expect(registry.entry('/r/plain')!.order, 1);
      expect(session.current?.path, '/r/plain');
    });

    test('clone hands a missing destination to the verb as spelled and registers the clone canonical', () async {
      final String root = dir.resolveSymbolicLinksSync();
      final destination = '${dir.path}/code/repo';
      repos.creationWarnings[destination] = const <ZanshinWarning>[identityMissing];

      final ProjectOpenOutcome outcome = await session.clone(
        url: 'https://example.com/repo.git',
        destination: destination,
      );

      expect(outcome, isA<ProjectOpened>().having((o) => o.warnings, 'warnings', <ZanshinWarning>[identityMissing]));
      expect(repos.log.first, 'clone https://example.com/repo.git $destination');
      expect(session.current?.path, '$root/code/repo');
    });

    test("the verb's jj.destination_not_empty reads jj's text; the session touches no folder", () async {
      final Directory full = await Directory('${dir.path}/full').create();
      File('${full.path}/README.md').writeAsStringSync('hello');
      final String target = full.resolveSymbolicLinksSync();
      repos.creationFailures[target] = const ZanshinFfiException('jj.destination_not_empty', 'full');

      expect(
        await session.clone(url: 'https://example.com/repo.git', destination: full.path),
        isA<ProjectRefused>().having(
          (o) => o.message,
          'message',
          'Destination path exists and is not an empty directory',
        ),
      );
      expect(repos.log, <String>['clone https://example.com/repo.git $target']);
      expect(full.listSync(), hasLength(1));
      expect(session.lastFailure, isNull);
    });

    test('a failed clone reports its code and creates or removes no folder', () async {
      repos.creationFailures['${dir.path}/repo'] = const ZanshinFfiException.withReport(
        'jj.jj_lib_error',
        'fetch failed',
        precondition: null,
        warnings: <ZanshinWarning>[],
      );

      final ProjectOpenOutcome outcome = await session.clone(url: 'file:///nowhere', destination: '${dir.path}/repo');

      expect(outcome, isA<ProjectOpenFailed>().having((o) => o.code, 'code', 'jj.jj_lib_error'));
      expect(Directory('${dir.path}/repo').existsSync(), isFalse);
      expect(registry.value.projects, isEmpty);
      expect(warnings.single.message, 'cloning a project failed: jj.jj_lib_error');
    });

    test('a clone reports its progress through the ticket; Cancel ends it silently', () async {
      final ticket = CloneTicket();
      repos.cloneGate = Completer<void>();

      final Future<ProjectOpenOutcome> outcome = session.clone(
        url: 'https://example.com/repo.git',
        destination: '${dir.path}/repo',
        ticket: ticket,
      );
      await pumpEventQueue();
      repos.cloneProgress!.add(const ProgressEvent(1, 'clone', 0.4, ''));
      await pumpEventQueue();
      expect(ticket.progress, 0.4);

      await ticket.cancel();
      expect(await outcome, isA<ProjectSwitchCancelled>());
      expect(repos.log, <String>['clone https://example.com/repo.git ${dir.path}/repo', 'cancel clone']);
      expect(Directory('${dir.path}/repo').existsSync(), isFalse);
      expect(session.lastFailure, isNull);
      expect(warnings, isEmpty);
      expect(registry.value.projects, isEmpty);
    });

    test('a running clone holds no open, close or switch; it still opens when it ends', () async {
      await register(<String>['/r/a', '/r/b']);
      repos.cloneGate = Completer<void>();
      final Future<ProjectOpenOutcome> cloned = session.clone(
        url: 'https://example.com/repo.git',
        destination: '${dir.path}/repo',
      );
      await pumpEventQueue();

      // The settings store writes to disk: a timeout, not an emptied event queue, tells waiting from slow.
      await session.open('/r/a').timeout(_held);
      await session.closeProject().timeout(_held);
      await session.open('/r/b').timeout(_held);
      expect(session.current?.path, '/r/b');

      repos.cloneGate!.complete();
      expect(await cloned, isA<ProjectOpened>());
      expect(session.current?.path, endsWith('/repo'), reason: 'the clone switches when it ends');
      expect(repos.repoAt('/r/b').closed, isTrue);
    });

    test(
      'a clone that ends after another project opened asks to leave it; refused, the clone is only listed',
      () async {
        await register(<String>['/r/a']);
        var asked = 0;
        final guarded = ProjectSession(
          registry: registry,
          repos: repos,
          clock: () => now,
          mayLeave: () async {
            asked++;
            return false;
          },
        );
        addTearDown(guarded.dispose);
        repos.cloneGate = Completer<void>();
        final Future<ProjectOpenOutcome> cloned = guarded.clone(
          url: 'https://example.com/repo.git',
          destination: '${dir.path}/repo',
        );
        await pumpEventQueue();
        await guarded.open('/r/a').timeout(_held);
        expect(asked, 0, reason: 'nothing was open to leave yet');

        repos.cloneGate!.complete();
        final ProjectOpenOutcome outcome = await cloned;
        expect(asked, 1, reason: '/r/a opened while the clone ran');
        expect(outcome, isA<ProjectAdded>());
        expect(guarded.current?.path, '/r/a');
        final String clonePath = (outcome as ProjectAdded).path;
        expect(registry.registered(clonePath), isNotNull);
        await pumpEventQueue();
        expect(repos.opened.last.path, endsWith('/repo'));
        expect(repos.opened.last.closed, isTrue, reason: "the clone's handle is not kept");
      },
    );

    for (final (String name, _Start start) in _starts) {
      /// A session with `/r/a` open whose questions get [answer], after [meanwhile] ran while they show; `asks` logs
      /// each, and each leaving signal.
      Future<(ProjectSession, List<String>)> opened({required bool answer, AsyncCallback? meanwhile}) async {
        final asks = <String>[];
        final guarded = ProjectSession(
          registry: registry,
          repos: repos,
          clock: () => now,
          mayLeave: () async {
            asks.add('ask');
            await meanwhile?.call();
            return answer;
          },
        );
        addTearDown(guarded.dispose);
        await guarded.open('/r/a');
        guarded.leaving.addListener(() => asks.add('leaving'));
        repos.creationGate = repos.cloneGate = Completer<void>();
        return (guarded, asks);
      }

      for (final answer in <bool>[false, true]) {
        test(
          '$name asks once, when it is through; ${answer ? 'allowed, it opens' : 'refused, it is only listed'}',
          () async {
            final String group = await registry.addGroup('G');
            await registry.add('/r/other', group: group);
            final (ProjectSession guarded, List<String> asks) = await opened(answer: answer);

            final Future<ProjectOpenOutcome> started = start(guarded, group: group, index: 0);
            await pumpEventQueue();
            expect(asks, isEmpty, reason: 'it runs without a question');
            expect(repos.log.last, endsWith('/r/new'));

            repos.creationGate!.complete();
            final ProjectOpenOutcome outcome = await started;
            expect(asks, <String>['leaving', 'ask']);
            final ProjectEntry entry = registry.entry('/r/new')!;
            expect((entry.group, entry.order), (group, 0));
            await pumpEventQueue();
            if (answer) {
              expect(outcome, isA<ProjectOpened>());
              expect(guarded.current?.path, '/r/new');
            } else {
              expect(outcome, isA<ProjectAdded>().having((o) => o.path, 'path', '/r/new'));
              expect(guarded.current?.path, '/r/a');
            }
            expect((repos.repoAt('/r/new').closed, repos.repoAt('/r/a').closed), (!answer, answer));
          },
        );
      }

      test(
        '$name that may not open when it is through is only listed, without a question or a leaving signal',
        () async {
          final (ProjectSession guarded, List<String> asks) = await opened(answer: true);
          var opens = true;
          final Future<ProjectOpenOutcome> started = start(guarded, opens: () => opens);
          await pumpEventQueue();
          opens = false;
          repos.creationGate!.complete();

          expect(await started, isA<ProjectAdded>());
          expect(asks, isEmpty);
          expect(guarded.current?.path, '/r/a');
          expect(registry.entry('/r/new'), isNotNull);
        },
      );

      test("$name that is only listed comes with jj's warnings, and reports no open", () async {
        const warning = ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.');
        repos.creationWarnings['/r/new'] = const <ZanshinWarning>[warning];
        final (ProjectSession guarded, _) = await opened(answer: false);
        final Future<ProjectOpenOutcome> started = start(guarded);
        repos.creationGate!.complete();

        expect(
          await started,
          isA<ProjectAdded>().having((added) => added.warnings, 'warnings', const <ZanshinWarning>[warning]),
        );
        expect(guarded.openReport.value, isNull);
      });

      test('$name that is only listed keeps its untracked bookmarks for its first opening', () async {
        repos.creationTrackable['/r/new'] = const <String>['main@origin', 'dev@origin', 'old@origin'];
        var answer = false;
        final guarded = ProjectSession(registry: registry, repos: repos, mayLeave: () async => answer);
        addTearDown(guarded.dispose);
        await guarded.open('/r/a');
        expect(await start(guarded), isA<ProjectAdded>());
        expect(guarded.openReport.value, isNull);
        answer = true;

        // Another program tracked one meanwhile.
        repos.settledBookmarks['/r/new'] = <String>{'dev@origin'};
        // The bookmarks cannot be read: the project opens, the offer waits for the next opening.
        repos.untrackedFailures['/r/new'] = const ZanshinFfiException('jj.io_error', 'detail');
        expect(await guarded.open('/r/new'), isA<ProjectOpened>());
        expect(guarded.openReport.value, isNull);
        expect(
          warnings.map((record) => record.message),
          <String>['reading the untracked bookmarks failed: jj.io_error'],
        );

        repos.untrackedFailures.clear();
        await guarded.open('/r/a');
        await guarded.open('/r/new');
        final ProjectOpenReport? report = guarded.takeOpenReport();
        expect(report?.trackableRemoteBookmarks, <String>['main@origin', 'old@origin']);
        expect(report?.warnings, isEmpty);

        await guarded.open('/r/a');
        await guarded.open('/r/new');
        expect(guarded.openReport.value, isNull, reason: 'offered once');
      });

      test('$name that opens at once drops the offer of an earlier one at its path that was only listed', () async {
        repos.creationTrackable['/r/new'] = const <String>['main@origin'];
        var answer = false;
        final guarded = ProjectSession(registry: registry, repos: repos, mayLeave: () async => answer);
        addTearDown(guarded.dispose);
        await guarded.open('/r/a');
        expect(await start(guarded), isA<ProjectAdded>());
        answer = true;
        expect(await start(guarded), isA<ProjectOpened>());
        expect(guarded.takeOpenReport()?.trackableRemoteBookmarks, <String>['main@origin']);

        await guarded.open('/r/a');
        await guarded.open('/r/new');
        expect(guarded.openReport.value, isNull, reason: 'offered once');
      });

      test('$name that is only listed offers nothing once all its bookmarks are tracked', () async {
        repos.creationTrackable['/r/new'] = const <String>['main@origin'];
        final (ProjectSession guarded, _) = await opened(answer: false);
        final Future<ProjectOpenOutcome> started = start(guarded);
        repos.creationGate!.complete();
        expect(await started, isA<ProjectAdded>());

        repos.settledBookmarks['/r/new'] = <String>{'main@origin'};
        await guarded.closeProject();
        await guarded.open('/r/new');
        expect(guarded.current?.path, '/r/new');
        expect(guarded.openReport.value, isNull);
      });

      test('$name that may not open any more when its question is answered is only listed', () async {
        var opens = true;
        final (ProjectSession guarded, _) = await opened(answer: true, meanwhile: () async => opens = false);
        final Future<ProjectOpenOutcome> started = start(guarded, opens: () => opens);
        repos.creationGate!.complete();

        expect(await started, isA<ProjectAdded>());
        expect(guarded.current?.path, '/r/a');
      });

      test(
        'a close asked for while the question of $name shows closes the project; the new one is only listed',
        () async {
          late final ProjectSession guarded;
          Future<void>? closed;
          (guarded, _) = await opened(
            answer: true,
            meanwhile: () async {
              closed = guarded.closeProject();
            },
          );
          final Future<ProjectOpenOutcome> started = start(guarded);
          repos.creationGate!.complete();

          expect(await started, isA<ProjectAdded>());
          await closed;
          expect(guarded.current, isNull);
        },
      );

      test('$name at a path listed as missing is no longer missing when it is only listed', () async {
        await registry.add('/r/new');
        await registry.recordState('/r/new', ProjectStatus.missing, 'old');
        final (ProjectSession guarded, _) = await opened(answer: false);
        final Future<ProjectOpenOutcome> started = start(guarded);
        repos.creationGate!.complete();

        expect(await started, isA<ProjectAdded>());
        final ProjectEntry entry = registry.entry('/r/new')!;
        expect((entry.status, entry.bookmark), (null, null));
      });

      test('$name that fails asks nothing and signals no leaving', () async {
        repos.creationFailures['/r/new'] = const ZanshinFfiException('jj.io_error', 'Permission denied');
        final (ProjectSession guarded, List<String> asks) = await opened(answer: true);
        final Future<ProjectOpenOutcome> started = start(guarded);
        repos.creationGate!.complete();

        expect(await started, isA<ProjectOpenFailed>());
        expect(asks, isEmpty);
        expect(registry.entry('/r/new'), isNull);
      });

      test('a close that waits while $name ends asks nothing more: the new project is only listed', () async {
        final (ProjectSession guarded, List<String> asks) = await opened(answer: true);
        // The clone's end waits behind a held reading as the creation holds its turn, so the close comes after it.
        repos.readGate = Completer<void>();
        guarded.refresh();
        final Future<ProjectOpenOutcome> started = start(guarded);
        await pumpEventQueue();
        repos.creationGate!.complete();
        await pumpEventQueue();
        final Future<void> closed = guarded.closeProject();
        repos.readGate!.complete();

        expect(await started, isA<ProjectAdded>());
        await closed;
        expect(asks, <String>['leaving'], reason: 'the close');
        expect(guarded.current, isNull);
        expect(registry.entry('/r/new'), isNotNull);

        repos.creationGate = repos.cloneGate = null;
        expect(await start(guarded), isA<ProjectOpened>(), reason: 'no close waits any more');
      });
    }

    test('a clone into a folder listed under another spelling keeps that one entry', () async {
      final String real = (await Directory('${dir.path}/real').create()).resolveSymbolicLinksSync();
      await Link('${dir.path}/alias').create(real);
      await registry.add('${dir.path}/alias/repo');

      expect(await session.clone(url: 'https://example.com/repo.git', destination: '$real/repo'), isA<ProjectOpened>());

      expect(registry.value.projects, hasLength(1));
      expect(repos.log.first, 'clone https://example.com/repo.git $real/repo');
      expect(session.current?.path, '${dir.path}/alias/repo');
    });

    test('syncing keeps the dot on syncing while the run lasts; the reading after it writes the real state', () async {
      await register(<String>['/r/a']);
      await session.open('/r/a');
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.dirty, bookmark: 'main');
      final gate = Completer<void>();

      final Future<int> run = session.syncing(() async {
        await gate.future;
        return 7;
      });
      await pumpEventQueue();
      final ProjectStatus? statusWhileSyncing = session.current?.status;
      expect(statusWhileSyncing, ProjectStatus.syncing);
      session.refresh();
      await pumpEventQueue();
      final ProjectStatus? statusAfterRefresh = session.current?.status;
      expect(statusAfterRefresh, ProjectStatus.syncing);

      gate.complete();
      expect(await run, 7);
      await drain();
      final ProjectStatus? statusAfterRun = session.current?.status;
      expect(statusAfterRun, ProjectStatus.dirty);
      expect(session.current?.bookmark, 'main');
    });

    test(
      'a reading asked while the project syncs waits for the sync to end, so a switch asked for meanwhile reaches its '
      'question at once',
      () async {
        var asked = 0;
        final guarded = ProjectSession(
          registry: registry,
          repos: repos,
          mayLeave: () async {
            asked++;
            return false;
          },
        );
        addTearDown(guarded.dispose);
        await register(<String>['/r/a', '/r/b']);
        await guarded.open('/r/a');
        final gate = Completer<void>();
        final Future<void> run = guarded.syncing(() => gate.future);
        await pumpEventQueue();
        // The worker runs a read of /r/a's handle only after its fetch or push.
        repos.readBehind = (path) => path == '/r/a' ? gate.future : Future<void>.value();
        repos.log.clear();

        guarded.refresh();
        final Future<ProjectOpenOutcome> switched = guarded.open('/r/b');
        await pumpEventQueue();
        expect(asked, 1, reason: 'the switch asks while the sync still runs');
        expect(await switched, isA<ProjectSwitchCancelled>());
        expect(repos.log, isNot(contains('read /r/a')), reason: 'no reading went to the held handle');

        gate.complete();
        await run;
        await guarded.open('/r/a');
        expect(repos.log, contains('read /r/a'), reason: "the sync's end reads");
      },
    );

    test('a project switched away from mid-sync gets its earlier status back', () async {
      await register(<String>['/r/a', '/r/b']);
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.ahead, bookmark: 'main');
      await session.open('/r/a');
      final gate = Completer<void>();

      final Future<void> run = session.syncing(() => gate.future);
      await pumpEventQueue();
      final ProjectStatus? statusWhileSyncing = registry.entry('/r/a')?.status;
      expect(statusWhileSyncing, ProjectStatus.syncing);
      await session.open('/r/b');
      gate.complete();
      await run;
      final ProjectStatus? statusAfterSwitch = registry.entry('/r/a')?.status;
      expect(statusAfterSwitch, ProjectStatus.ahead);
      expect(session.current?.status, ProjectStatus.clean);
    });

    test('a switch that waited for the sync to end leaves the earlier project off syncing', () async {
      final gate = Completer<void>();
      // Wait and Switch: the guard answers once the sync ended, while the switch holds its turn.
      final waiting = ProjectSession(
        registry: registry,
        repos: repos,
        mayLeave: () async {
          await gate.future;
          return true;
        },
      );
      addTearDown(waiting.dispose);
      await register(<String>['/r/a', '/r/b']);
      repos.readings['/r/a'] = const ProjectReading(status: ProjectStatus.ahead, bookmark: 'main');
      await waiting.open('/r/a');
      final Future<void> run = waiting.syncing(() => gate.future);
      await pumpEventQueue();
      final Future<ProjectOpenOutcome> switched = waiting.open('/r/b');
      await pumpEventQueue();
      gate.complete();
      await run;
      expect(await switched, isA<ProjectOpened>());
      await waiting.refreshed();
      final ProjectStatus? status = registry.entry('/r/a')?.status;
      expect(status, ProjectStatus.ahead);
    });

    test('creations run in the serial queue with opens', () async {
      await Future.wait(<Future<Object?>>[
        session.open('/r/a'),
        session.convert('/r/git'),
        session.initRepo('/r/plain'),
      ]);

      expect(repos.log, <String>[
        'detect /r/a',
        'open /r/a',
        'read /r/a',
        'convert /r/git',
        'read /r/git',
        'close /r/a',
        'init /r/plain',
        'read /r/plain',
        'close /r/git',
      ]);
    });
  });

  group('the repair of a broken config file', () {
    const file = '/c/a.toml';
    const other = '/c/user.toml';
    const ProjectRepair repair = (path: '/r/a', file: file, group: null, index: null, opens: true);

    ZanshinFfiException broken(String file, {ConfigScope scope = ConfigScope.repo}) => ZanshinFfiException.withReport(
      'jj.config_error',
      'no TOML',
      precondition: null,
      warnings: const <ZanshinWarning>[],
      hints: <String>['Check the config file: $file'],
      configFault: ConfigFault(path: file, scope: scope),
    );

    late int repaired;

    setUp(() {
      repaired = 0;
      session.repaired.addListener(() => repaired++);
    });

    test('a failed open, conversion, init and clone name the file', () async {
      repos.openFailures['/r/b'] = broken(other, scope: ConfigScope.user);
      repos.creationFailures['/r/b'] = broken(other, scope: ConfigScope.user);

      for (final outcome in <ProjectOpenOutcome>[
        await session.open('/r/b'),
        await session.convert('/r/b'),
        await session.initRepo('/r/b'),
        await session.clone(url: 'https://example.com/b.git', destination: '/r/b'),
      ]) {
        final ConfigFault? fault = (outcome as ProjectOpenFailed).configFault;
        expect((fault?.path, fault?.scope), (other, ConfigScope.user));
      }
    });

    test('a save of the file opens the project at its placement and ends the repair', () async {
      final String group = await registry.addGroup('G');
      await registry.add('/r/b', group: group);
      session.startRepair((path: '/r/a', file: file, group: group, index: 0, opens: true));

      await session.configFileSaved(file);

      expect(session.current?.path, '/r/a');
      expect((registry.entry('/r/a')!.group, registry.entry('/r/a')!.order), (group, 0));
      expect(registry.entry('/r/b')!.order, 1);
      expect((session.repair.value, repaired), (null, 1));
      expect(session.failedOpens.value, isEmpty);
    });

    test('a save that does not repair it reports the new reason, and the next save of the file tries again', () async {
      repos.openFailures['/r/a'] = broken(other, scope: ConfigScope.user);
      session.startRepair(repair);

      await session.configFileSaved(file);

      final ProjectFailedOpen failed = session.takeFailedOpens().single;
      expect(failed.path, '/r/a');
      expect((failed.outcome as ProjectOpenFailed).configFault?.path, other);
      expect((session.current, session.repair.value, repaired), (null, repair, 0));

      repos.openFailures.clear();
      await session.configFileSaved(file);
      expect(session.current?.path, '/r/a');
    });

    test('a message dismissed while the project is being opened does not come back', () async {
      repos
        ..openFailures['/r/a'] = broken(file)
        ..openGate = Completer<void>();
      session.startRepair(repair);

      final Future<void> saved = session.configFileSaved(file);
      await pumpEventQueue();
      session.dropRepair();
      repos.openGate!.complete();
      await saved;

      expect(session.failedOpens.value, isEmpty);
    });

    test('a save of another file, and one without a repair, open nothing', () async {
      await session.configFileSaved(file);
      session.startRepair(repair);
      await session.configFileSaved(other);

      expect(repos.log, isEmpty);
      expect(session.repair.value, repair);
    });

    test('a save ends the repair of a creation, which is not repeated', () async {
      session.startRepair((path: '/r/a', file: file, group: null, index: null, opens: false));

      await session.configFileSaved(file);

      expect(repos.log, isEmpty);
      expect((session.repair.value, repaired), (null, 0));
    });

    test('with another project open, a save ends the repair and leaves that project open', () async {
      await session.open('/r/b');
      repos.log.clear();
      session.startRepair(repair);

      await session.configFileSaved(file);

      expect(repos.log, isEmpty);
      expect((session.current?.path, session.repair.value, repaired), ('/r/b', null, 0));
    });

    test('a project that opens ends a repair: a later save opens nothing', () async {
      session.startRepair(repair);
      await session.open('/r/b');
      expect(session.repair.value, isNull);
      await session.closeProject();
      repos.log.clear();

      await session.configFileSaved(file);

      expect(repos.log, isEmpty);
      expect(repaired, 0);
    });
  });
}
