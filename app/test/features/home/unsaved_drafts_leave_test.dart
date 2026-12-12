// SPDX-License-Identifier: MIT

// The inspector's kept drafts when the open project is left, and when their change leaves the repository: the project
// window's graph and inspector over the REAL worker and a temporary repository. The text is typed into the inspector's
// fields. Worker I/O runs in real time, what the widgets start in the fake zone: `_settle` alternates both.

// The windowing API is experimental and only reachable through implementation imports
// (https://github.com/flutter/flutter/issues/30701).
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncValueGetter;
import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/home/project_graph_host.dart';
import 'package:zanshin/src/features/home/project_scope.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_work.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/sheet_windows.dart';
import 'package:zanshin_core/zanshin_core.dart' show RepoDetectResult, RepoHandle, ShowEntry;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_component.dart';

const _one = 'Discard your unsaved description?';
const _two = 'Discard 2 unsaved descriptions?';

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late bool windowingWasEnabled;

  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
  });

  tearDown(() => isWindowingEnabled = windowingWasEnabled);

  for (final kind in const <LeaveKind>[LeaveKind.close, LeaveKind.switchProject, LeaveKind.quit]) {
    testWidgets('a typed description asks before a ${kind.name}: Cancel keeps it in its field, Discard lets it go on', (
      tester,
    ) async {
      final _Project project = await _Project.open(tester);
      await project.describe(project.first, 'typed, not saved');
      expect(project.edited, isTrue, reason: 'the dot');

      final ValueGetter<bool?> cancelled = project.leave(kind);
      await project.sheetIn();
      expect(find.text(_one), findsOneWidget);
      expect(
        find.text('You typed it in the inspector and haven’t saved it. Cancel keeps it here.'),
        findsOneWidget,
      );
      expect(project.main.isActivated, isTrue, reason: 'the project window comes to the front');
      expect(cancelled(), isNull, reason: 'nothing is left before the answer');

      await project.press('Cancel');
      expect(cancelled(), isFalse);
      expect(find.text(_one), findsNothing);
      expect(project.summary, 'typed, not saved');
      expect(project.edited, isTrue);

      final ValueGetter<bool?> discarded = project.leave(kind);
      await project.sheetIn();
      await project.press('Discard description');
      expect(discarded(), isTrue);
      await project.close();
    });
  }

  for (final kind in const <LeaveKind>[LeaveKind.close, LeaveKind.switchProject, LeaveKind.quit]) {
    testWidgets('a combined description typed in the Squash form asks before a ${kind.name}: Cancel keeps the form '
        'open with it, Discard lets it go on', (tester) async {
      final _Project project = await _Project.open(tester);
      await project.squash(project.second, 'typed, not squashed');

      final ValueGetter<bool?> cancelled = project.leave(kind);
      await project.sheetIn();
      expect((find.text(_one).evaluate().length, cancelled()), (1, null), reason: 'the question, and nothing left yet');
      expect(project.edited, isTrue, reason: 'the dot');

      await project.press('Cancel');
      expect(cancelled(), isFalse);
      expect(project.scope.inspector.squashFormOf(project.second), isNotNull, reason: 'the form is still open');
      expect(project.summary, 'typed, not squashed');
      expect(project.edited, isTrue);

      final ValueGetter<bool?> discarded = project.leave(kind);
      await project.sheetIn();
      await project.press('Discard description');
      expect(discarded(), isTrue);
      await project.close();
    });
  }

  testWidgets("another change's typed description and an edited Squash form are two", (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    await project.squash(project.second, 'typed, not squashed');

    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_two), findsOneWidget);
    await project.press('Discard descriptions');
    expect(left(), isTrue);
    await project.close();
  });

  testWidgets('a Squash form opened and not edited shows no dot and asks nothing', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.squash(project.second, null);
    expect(project.edited, isFalse);

    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(left(), isTrue);
    await project.close();
  });

  testWidgets("the dot goes when the Squash form's prefill is typed back, and when the edited form closes", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    await project.squash(project.second, null);
    final String prefill = project.summary;
    for (final (String text, bool edited) in <(String, bool)>[('mine', true), (prefill, false), ('mine', true)]) {
      await tester.enterText(_field('inspector-summary'), text);
      await tester.pump();
      expect(project.edited, edited, reason: text);
    }

    await project.press('Cancel');
    expect(project.scope.inspector.squashFormOf(project.second), isNull);
    expect(project.edited, isFalse);
    await project.close();
  });

  testWidgets('a description typed in the form and one in the composer of one change are two', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.second, 'in the form');
    await project.compose('in the composer');

    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_two), findsOneWidget);
    expect(
      find.text('You typed them in the inspector and haven’t saved them. Cancel keeps them here.'),
      findsOneWidget,
    );
    await project.press('Discard descriptions');
    expect(left(), isTrue);
    await project.close();
  });

  for (final (String name, LogicalKeyboardKey key, bool command, bool leaves)
      in const <(String, LogicalKeyboardKey, bool, bool)>[
        ('Esc cancels', LogicalKeyboardKey.escape, false, false),
        ('↩ cancels', LogicalKeyboardKey.enter, false, false),
        ('⌘↩ discards', LogicalKeyboardKey.enter, true, true),
      ]) {
    testWidgets('in the question $name', (tester) async {
      final _Project project = await _Project.open(tester);
      await project.describe(project.first, 'typed, not saved');
      final ValueGetter<bool?> left = project.leave(LeaveKind.close);
      await project.sheetIn();
      expect(find.text(_one), findsOneWidget);

      if (command) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      }
      await tester.sendKeyEvent(key);
      if (command) {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      }
      await project.sheetIn();
      expect(find.text(_one), findsNothing);
      expect(left(), leaves);
      expect(project.summary, 'typed, not saved');
      await project.close();
    });
  }

  testWidgets('a second leaving joins the question showing, brings the project window back to the front and gets the '
      'same answer', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    final ValueGetter<bool?> close = project.leave(LeaveKind.close);
    await project.sheetIn();
    project.windows.activate(settingsWindowKey);
    expect(project.main.isActivated, isFalse);

    final ValueGetter<bool?> quit = project.leave(LeaveKind.quit);
    await project.sheetIn();
    expect(project.main.isActivated, isTrue);
    expect(find.text(_one), findsOneWidget);
    await project.press('Cancel');
    expect((close(), quit()), (false, false));
    expect(find.text(_one), findsNothing);
    await project.close();
  });

  testWidgets('a project that closes under the question lets the waiting leaving go on', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    final ValueGetter<bool?> left = project.leave(LeaveKind.quit);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);
    expect(left(), isNull);

    await project.close();
    await tester.pump();
    expect(left(), isTrue);
    expect(await project.windows.mayClose(), isTrue, reason: 'the question went with its project');
  });

  testWidgets('a quit goes on when its project closes while an earlier window still asks', (tester) async {
    final _Project project = await _Project.open(tester, front: const <String>[settingsWindowKey, mainWindowKey]);
    await project.describe(project.first, 'typed, not saved');
    final settings = Completer<bool>();
    project.windows.addCloseGuard(() => settings.future, window: settingsWindowKey);
    final ValueGetter<bool?> left = project.leave(LeaveKind.quit);
    await project.sheetIn();
    expect(find.text(_one), findsNothing, reason: 'the window in front asks first');

    await project.close();
    settings.complete(true);
    await tester.pump();
    expect(left(), isTrue);
  });

  testWidgets('the question goes and the leaving goes on once the last unsaved text went under it', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.second, 'typed, not saved');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);

    await tester.runAsync(() => project.outside.abandon(<String>[project.second]));
    await _settle(tester, () => left() != null, reason: 'nothing is left to ask about');
    expect(left(), isTrue);
    expect(find.text(_one), findsNothing);
    await project.close();
  });

  testWidgets('the question goes and the leaving goes on once a running Save wrote the text', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.second, 'typed, then saved');
    await tester.tap(find.byWidgetPredicate((widget) => widget is ZsButton && widget.identifier == 'inspector-save'));
    // The worker answers only in real time, so the Save still runs when the question opens.
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);
    expect(left(), isNull);

    await _settle(tester, () => left() != null, reason: 'nothing is left to ask about');
    expect(left(), isTrue);
    final ShowEntry saved = (await tester.runAsync(() => project.outside.show(revset: project.second)))!.single;
    expect(saved.change.description, 'typed, then saved\n');
    await project.close();
  });

  testWidgets('the question goes and the leaving goes on once an emptied text gives way to a newer description', (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.second, '');
    expect(project.edited, isTrue);
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);

    // The inspector drops the emptied text while it builds the form over the newer description.
    await tester.runAsync(() => project.outside.describe(changeId: project.second, description: 'theirs'));
    await _settle(tester, () => left() != null, reason: 'nothing is left to ask about');
    expect(left(), isTrue);
    expect(find.text(_one), findsNothing);
    expect(project.summary, 'theirs');
    await project.close();
  });

  testWidgets('Cancel holds when the last unsaved text goes while the question leaves', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    await tester.tap(find.widgetWithText(ZsButton, 'Cancel').hitTestable());
    await tester.pump();
    expect(left(), isNull, reason: 'the question still leaves');

    project.scope.inspector.dropDrafts(<String>{project.first});
    await project.sheetIn();
    expect(left(), isFalse);
    await project.close();
  });

  testWidgets('opening another project asks first: Cancel keeps the open one, Discard switches', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    final String other = (await tester.runAsync(_newRepository))!;

    Future<ProjectOpenOutcome> open(String answer) async {
      ProjectOpenOutcome? outcome;
      unawaited(project.session.open(other).then((opened) => outcome = opened));
      await _settle(tester, () => find.text(_one).evaluate().isNotEmpty || outcome != null);
      expect(outcome, isNull, reason: 'nothing is switched before the answer');
      await project.press(answer);
      await _settle(tester, () => outcome != null);
      return outcome!;
    }

    expect(await open('Cancel'), isA<ProjectSwitchCancelled>());
    expect(project.summary, 'typed, not saved');
    expect(project.edited, isTrue);
    expect(await open('Discard description'), isA<ProjectOpened>());
    await project.close();
  });

  for (final _Work work in _Work.values) {
    for (final typedFirst in <bool>[true, false]) {
      testWidgets(
        'a description typed ${typedFirst ? 'before' : 'while'} a ${work.name} runs is asked about once, at the '
        'switch: Cancel keeps it and lists the new project, Discard switches',
        (tester) async {
          final _Project project = await _Project.open(tester);

          /// Runs the work with the description typed, answers its one question with [answer].
          Future<(String, ProjectOpenOutcome)> run(String answer) async {
            final _HeldRepos repos = project.repos..hold = Completer<void>();
            final (String path, AsyncValueGetter<ProjectOpenOutcome> start) = (await tester.runAsync(
              () => work.prepare(project.session),
            ))!;
            // After a Cancel the text is still there.
            if (typedFirst && !project.edited) {
              await project.describe(project.first, 'typed, not saved');
            }
            ProjectOpenOutcome? outcome;
            unawaited(start().then((ended) => outcome = ended));
            await _settle(tester, () => repos.holding || find.text(_one).evaluate().isNotEmpty);
            expect(find.text(_one), findsNothing, reason: 'it starts without a question');
            if (!project.edited) {
              await project.describe(project.first, 'typed, not saved');
            }
            await project.sheetIn();
            expect(find.text(_one), findsNothing, reason: 'it still runs');

            repos.hold!.complete();
            await _settle(tester, () => find.text(_one).evaluate().isNotEmpty || outcome != null);
            expect((find.text(_one).evaluate().length, outcome), (1, null), reason: 'the question at the switch');
            expect(project.session.current?.path, project.path, reason: 'nothing is switched before the answer');
            await project.press(answer);
            await _settle(tester, () => find.text(_one).evaluate().isNotEmpty || outcome != null);
            expect(find.text(_one), findsNothing, reason: 'asked once');
            return (path, outcome!);
          }

          final (String listed, ProjectOpenOutcome cancelled) = await run('Cancel');
          expect(cancelled, isA<ProjectAdded>().having((o) => o.path, 'path', listed));
          expect(project.session.registry.entry(listed), isNotNull, reason: 'the new project is in the list');
          expect(Directory('$listed/.jj').existsSync(), isTrue, reason: 'nothing is undone');
          expect(project.session.current?.path, project.path);
          expect((project.summary, project.edited), ('typed, not saved', true));

          final (String opened, ProjectOpenOutcome discarded) = await run('Discard description');
          expect(discarded, isA<ProjectOpened>());
          expect(project.session.current?.path, opened);
          await project.close();
        },
      );
    }
  }

  testWidgets('a creation that fails asks nothing about a typed description and keeps it', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');

    ProjectOpenOutcome? outcome;
    // The folder of the open project holds a repository already.
    unawaited(project.session.initRepo(project.path).then((ended) => outcome = ended));
    await _settle(tester, () => find.text(_one).evaluate().isNotEmpty || outcome != null);
    expect(find.text(_one), findsNothing);
    expect(outcome, isA<ProjectOpenFailed>());
    expect((project.summary, project.edited), ('typed, not saved', true));
    await project.close();
  });

  testWidgets('the question shows in a dialog window of its own where the window root provides one, whose close '
      'request is Cancel', (tester) async {
    final _Project project = await _Project.open(tester, sheetWindows: true);
    await project.describe(project.first, 'typed, not saved');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(project.windows.isOpen('confirm-1'), isTrue);
    expect(find.text(_one), findsNothing, reason: 'nothing of it in the project window');

    project.windows.requestClose('confirm-1');
    await project.sheetIn();
    expect(left(), isFalse);
    expect(project.windows.isOpen('confirm-1'), isFalse);
    await project.close();
  });

  testWidgets('a running fetch is asked about after Discard; Cancel there keeps the text and the dot, and the next '
      'leaving asks again', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    project.remotes.fetchGate = Completer<void>();
    unawaited(project.scope.sync.fetch());
    await tester.pump();

    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    final Finder fetch = find.text('Close while the fetch runs?');
    expect(find.text(_one), findsOneWidget);
    expect(fetch, findsNothing, reason: 'the drafts question first');

    await project.press('Discard description');
    expect(find.text(_one), findsNothing);
    expect(fetch, findsOneWidget);
    expect(left(), isNull);
    await project.press('Cancel');
    expect(left(), isFalse);
    expect(project.summary, 'typed, not saved');
    expect(project.edited, isTrue);

    final ValueGetter<bool?> again = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);
    await project.press('Cancel');
    expect(again(), isFalse);
    project.remotes.fetchGate!.complete();
    await project.close();
  });

  testWidgets('a quit during a clone with the Projects window in front asks about the typed description first', (
    tester,
  ) async {
    final _Project project = await _Project.open(tester, front: const <String>[projectsWindowKey, mainWindowKey]);
    await project.describe(project.first, 'typed, not saved');
    project.scope.leave.startWork(
      ProjectsOperation(kind: ProjectsOperationKind.clone, folder: '~/repo', url: 'https://example.com/repo.git'),
    );

    final ValueGetter<bool?> left = project.leave(LeaveKind.quit);
    await project.sheetIn();
    expect(project.scope.leave.shown, isFalse, reason: 'the leave sheet goes away by itself, so it comes second');
    expect(find.text(_one), findsOneWidget);
    await project.press('Discard description');
    expect((project.scope.leave.shown, project.scope.leave.window), (true, projectsWindowKey));
    project.scope.leave.cancel();
    await tester.pump();
    expect(left(), isFalse);
    expect(project.summary, 'typed, not saved');
    await project.close();
  });

  testWidgets('a text typed back to the description it started from asks nothing', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    await tester.enterText(_field('inspector-summary'), 'first');
    await tester.pump();

    final ValueGetter<bool?> left = project.leave(LeaveKind.quit);
    await project.sheetIn();
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(left(), isTrue);
    expect(project.main.isActivated, isFalse, reason: 'no window comes to the front');
    await project.close();
  });

  for (final (String by, Future<void> Function(_Project project, String id) abandon)
      in <(String, Future<void> Function(_Project, String))>[
        ('in the app', (project, id) async => unawaited(project.scope.model.run(GraphAbandon(<String>[id])))),
        (
          'by another program',
          (project, id) => project.tester.runAsync(() => project.outside.abandon(<String>[id])),
        ),
      ]) {
    testWidgets('a change abandoned $by takes its typed texts and the dot with it, and leaving asks nothing', (
      tester,
    ) async {
      final _Project project = await _Project.open(tester);
      await project.describe(project.second, 'in the form');
      await project.compose('in the composer');
      expect(project.edited, isTrue);

      await abandon(project, project.second);
      await _settle(tester, () => !project.shows(project.second));
      await _settle(tester, () => !project.edited, reason: 'the dot goes');
      expect(project.scope.inspector.draftOf(project.second), isNull);
      expect(project.scope.inspector.composerDraftOf(project.second), isNull);
      expect(project.scope.inspector.isOpen(project.second), isFalse);

      final ValueGetter<bool?> left = project.leave(LeaveKind.close);
      await project.sheetIn();
      expect(find.byType(ZsConfirmDialog), findsNothing);
      expect(left(), isTrue);
      await project.close();
    });
  }

  testWidgets("an abandoned change leaves the other change's typed text and the dot", (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'stays');
    await project.describe(project.second, 'goes');

    await tester.runAsync(() => project.outside.abandon(<String>[project.second]));
    await _settle(tester, () => project.scope.inspector.draftOf(project.second) == null, reason: 'its text goes');
    expect(project.edited, isTrue);
    project.scope.model.select(project.first);
    await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
    expect(project.summary, 'stays');
    await project.close();
  });

  testWidgets('one check drops the text of an abandoned change and keeps that of a change the search hides', (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'stays');
    await project.describe(project.second, 'goes');
    project.scope.model.setRevset('~${project.first}');
    await _settle(tester, () => !project.shows(project.first));

    await tester.runAsync(() => project.outside.abandon(<String>[project.second]));
    await _settle(tester, () => project.scope.inspector.draftOf(project.second) == null, reason: 'its text goes');
    expect(project.shows(project.first), isFalse);
    expect(project.scope.inspector.draftOf(project.first)?.summary, 'stays');
    expect(project.edited, isTrue);
    await project.close();
  });

  testWidgets('a typed text whose change the search hides stays while operations land', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.describe(project.first, 'typed, not saved');
    project.scope.model.setRevset(project.second);
    await _settle(tester, () => !project.shows(project.first));

    // Two operations, so the check of the first is done when the second one's layout lands.
    for (final text in const <String>['second, again', 'second, once more']) {
      final String? before = project.scope.model.layout!.operationId;
      await tester.runAsync(() => project.outside.describe(changeId: project.second, description: text));
      await _settle(tester, () => project.scope.model.layout!.operationId != before && !project.scope.model.loading);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
    }
    expect(project.shows(project.first), isFalse);
    expect(project.edited, isTrue);

    project.scope.model.setRevset('all()');
    await _settle(tester, () => project.shows(project.first));
    project.scope.model.select(project.first);
    await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
    expect(project.summary, 'typed, not saved');
    await project.close();
  });
}

/// The path of a new, empty folder.
String _newFolder() {
  final Directory dir = Directory.systemTemp.createTempSync('zanshin_unsaved_drafts_');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir.resolveSymbolicLinksSync();
}

/// The path of a new, empty repository.
Future<String> _newRepository() async {
  final String path = _newFolder();
  await (await testWorker.initRepo(path, backend: 0)).close();
  return path;
}

/// The path of a new Git repository with one commit.
Future<String> _newGitRepository() async {
  final String path = _newFolder();
  File('$path/README.md').writeAsStringSync('hello\n');
  for (final args in const <List<String>>[
    <String>['init', '-b', 'main'],
    <String>['add', '.'],
    <String>['-c', 'user.name=Test', '-c', 'user.email=test@test.invalid', 'commit', '-m', 'init', '--no-gpg-sign'],
  ]) {
    final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  }
  return path;
}

/// What makes a new project beside the open one.
enum _Work {
  creation,
  conversion,
  clone;

  /// The new project's path, and what starts the work in [session].
  Future<(String, AsyncValueGetter<ProjectOpenOutcome>)> prepare(ProjectSession session) async {
    switch (this) {
      case creation:
        final String path = _newFolder();
        return (path, () => session.initRepo(path));
      case conversion:
        final String path = await _newGitRepository();
        return (path, () => session.convert(path));
      case clone:
        final String url = await _newGitRepository();
        final path = '${_newFolder()}/cloned';
        return (path, () => session.clone(url: url, destination: path));
    }
  }
}

/// The worker's repositories; a creation or clone waits for [hold] before it goes to the worker.
class _HeldRepos implements ProjectRepos {
  final _repos = WorkerProjectRepos(testWorker);

  Completer<void>? hold;

  /// Whether a creation or clone waits for [hold].
  var holding = false;

  @override
  Future<RepoDetectResult> detect(String path) => _repos.detect(path);

  @override
  Future<ProjectRepo> open(String path) => _repos.open(path);

  @override
  Future<ProjectCreation> convert(String path) => _held(() => _repos.convert(path));

  @override
  Future<ProjectCreation> init(String path) => _held(() => _repos.init(path));

  @override
  Future<ProjectCreation> clone({required String url, required String destination, CloneTicket? ticket}) =>
      _held(() => _repos.clone(url: url, destination: destination, ticket: ticket));

  Future<ProjectCreation> _held(AsyncValueGetter<ProjectCreation> call) async {
    holding = true;
    await hold?.future;
    holding = false;
    return call();
  }
}

/// The text field of the control [identifier].
Finder _field(String identifier) => find.descendant(of: _control(identifier), matching: find.byType(EditableText));

Finder _control(String identifier) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    final ZsControl control => control.identifier == identifier,
    final ZsControlCore core => core.identifier == identifier,
    _ => false,
  },
);

/// Alternates real time (the worker) and pumps (the widgets) until [done] holds.
Future<void> _settle(WidgetTester tester, ValueGetter<bool> done, {String? reason}) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 15)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue, reason: reason);
  await tester.pump();
}

/// An open project in the mounted project window: `first` ← `second`, which is @ and holds a file.
class _Project {
  _Project._(
    this.tester,
    this._component,
    this._outside,
    this.path, {
    required this.repos,
    required this.remotes,
    required this.first,
    required this.second,
  });

  /// Opens it; a quit finds the app's windows stacked as [front], front first. With [sheetWindows] a confirmation opens
  /// in a window of its own, as under the app's window root.
  static Future<_Project> open(
    WidgetTester tester, {
    List<String> front = const <String>[mainWindowKey],
    bool sheetWindows = false,
  }) async {
    useShellWindow(tester);
    // The test font is too wide for the buttons side by side.
    await loadAppFonts(tester);
    final registry = WindowRegistry();
    final windows = AppWindows(
      createController: FakeWindowFactory().call,
      exitProcess: () async {},
      stackWindows: (_) async => front,
    )..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    final repos = _HeldRepos();
    final remotes = FakeRemoteSync();
    final TestComponent component = await testComponent(
      tester,
      windows: windows,
      testModule: TestModule(repos: repos, remoteSyncs: (_, _) => remotes),
    );
    addTearDown(component.session.dispose);
    addTearDown(component.activeGraph.dispose);
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: (_) => const SizedBox());
    // Another window has the key, so a test sees when the project window comes to the front.
    await windows.openOrActivate(
      key: settingsWindowKey,
      title: 'Settings',
      builder: (_) => const SizedBox(),
      dialog: settingsWindowSpec,
    );

    final _Project project = (await tester.runAsync(() => _create(tester, component, repos, remotes)))!;
    await project.mount(sheetWindows: sheetWindows);
    return project;
  }

  /// Makes the repository of the two changes.
  static Future<_Project> _create(
    WidgetTester tester,
    TestComponent component,
    _HeldRepos repos,
    FakeRemoteSync remotes,
  ) async {
    final String path = await _newRepository();
    final ProjectRepo outside = await repos.open(path);
    final RepoHandle handle = outside.handle;
    final String first = (await handle.status()).workingCopyChangeId!;
    await handle.describe(changeId: first, description: 'first');
    final String second = (await handle.newChange(<String>[first])).newChangeIds.single;
    await handle.describe(changeId: second, description: 'second');
    File('$path/a.txt').writeAsStringSync('one\n');
    await handle.status();
    return _Project._(tester, component, outside, path, repos: repos, remotes: remotes, first: first, second: second);
  }

  final WidgetTester tester;
  final TestComponent _component;

  /// The repository through a second handle: another program.
  final ProjectRepo _outside;
  final String path;
  final _HeldRepos repos;
  final FakeRemoteSync remotes;
  final String first;
  final String second;
  ProjectGraphSlots? _slots;
  ProjectScope? _opened;

  ProjectScope get scope => _opened ??= _slots!.scope!;

  RepoHandle get outside => _outside.handle;

  ProjectSession get session => _component.session;

  AppWindows get windows => _component.windows;

  WindowController get main => windows.controllerOf(mainWindowKey)! as WindowController;

  /// The project window's dot.
  bool get edited => windows.isEdited(mainWindowKey);

  /// What the describe form's Summary holds.
  String get summary => tester.widget<EditableText>(_field('inspector-summary')).controller.text;

  /// Opens the project and mounts its window, both changes shown.
  Future<void> mount({required bool sheetWindows}) async {
    var opened = false;
    unawaited(_component.session.open(path).then((_) => opened = true));
    await _settle(tester, () => opened);
    final Widget window = _component.graphHosts.create(
      builder: (context, slots) {
        _slots = slots;
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ?slots.graph,
            Align(
              alignment: Alignment.topRight,
              child: SizedBox(width: 460, height: 840, child: slots.inspector),
            ),
          ],
        );
      },
    );
    await tester.pumpWidget(
      shellHost(
        sheetWindows
            ? ZsSheetWindowScope(
                windows: SheetWindows(windows, root: (key, child) => child),
                child: window,
              )
            : window,
      ),
    );
    await _settle(tester, () => _slots?.scope?.model.layout != null);
    scope.model.setRevset('all()');
    await _settle(tester, () => shows(first) && shows(second));
  }

  /// Whether the graph shows [key].
  bool shows(String key) => scope.model.layout?.indexOfKey(key) != null;

  /// Selects [key], opens its describe form and types [text] into Summary.
  Future<void> describe(String key, String text) async {
    scope.model.select(key);
    await _settle(tester, () => scope.inspector.entry?.change.id == key && !scope.inspector.loading);
    await tester.tap(_control('inspector-title').first);
    await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
    await tester.enterText(_field('inspector-summary'), text);
    await tester.pump();
  }

  /// Selects [key], presses its Squash button, which opens the Squash form, and types [text] into Summary; null leaves
  /// the form as jj filled it.
  Future<void> squash(String key, String? text) async {
    scope.model.select(key);
    await _settle(tester, () => scope.inspector.entry?.change.id == key && !scope.inspector.loading);
    await tester.tap(
      find.byWidgetPredicate((widget) => widget is ZsControlCore && widget.identifier == 'inspector-squash-button'),
    );
    await _settle(
      tester,
      () => scope.inspector.squashFormOf(key) != null && _field('inspector-summary').evaluate().isNotEmpty,
    );
    if (text != null) {
      await tester.enterText(_field('inspector-summary'), text);
      await tester.pump();
    }
  }

  /// Types [text] into the composer's Summary.
  Future<void> compose(String text) async {
    await _settle(tester, () => _field('inspector-composer-summary').evaluate().isNotEmpty);
    await tester.enterText(_field('inspector-composer-summary'), text);
    await tester.pump();
  }

  /// Asks to leave as [kind] does; the answer once there is one.
  ValueGetter<bool?> leave(LeaveKind kind) {
    bool? answer;
    unawaited(windows.mayClose(kind: kind).then((leave) => answer = leave));
    return () => answer;
  }

  /// Lets a sheet come in, or one leave and the next come in.
  Future<void> sheetIn() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Presses the sheet's button [label]: the form under it has a Cancel of its own.
  Future<void> press(String label) async {
    await tester.tap(find.widgetWithText(ZsButton, label).hitTestable());
    await sheetIn();
  }

  /// Closes the project and unmounts the window.
  Future<void> close() async {
    var closed = false;
    unawaited(_component.session.closeProject().then((_) => closed = true));
    await _settle(tester, () => closed);
    expect(edited, isFalse, reason: 'the drafts went with the project');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(_outside.close);
  }
}
