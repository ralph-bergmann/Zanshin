// SPDX-License-Identifier: MIT

// The inspector's kept drafts when the open project is left, and when their change leaves the repository: the project
// window's graph and inspector over the REAL worker and a temporary repository. The text is typed into the inspector's
// fields. Worker I/O runs in real time, what the widgets start in the fake zone: `_settle` alternates both.

// The windowing API is experimental and only reachable through implementation imports
// (https://github.com/flutter/flutter/issues/30701).
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/foundation.dart' show AsyncValueGetter;
import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/graph_actions.dart';
import 'package:zanshin/src/features/graph/graph_change_id.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/home/project_graph_host.dart';
import 'package:zanshin/src/features/home/project_scope.dart';
import 'package:zanshin/src/features/projects/project_repos.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_work.dart';
import 'package:zanshin/src/features/projects/worker_project_repos.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart' show PushRequest;
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/sheet_windows.dart';
import 'package:zanshin_core/zanshin_core.dart'
    show Change, ConfigScope, ConfigScopeTarget, Operation, RepoDetectResult, RepoHandle, ShowEntry, WorkspaceAddResult;
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart' show ZanshinShellPlatform;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/recording_shell.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_component.dart';

const _one = 'Discard your unsaved description?';
const _two = 'Discard 2 unsaved descriptions?';
const _changed = 'The description changed since you opened this.';

/// What another program does in the repository.
typedef _RepoCall<T> = Future<T> Function(RepoHandle repo);

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late bool windowingWasEnabled;

  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
    ZanshinShellPlatform.instance = RecordingShell();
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

  testWidgets('an edited Squash form stays open with its text when another program starts a new change elsewhere; Save '
      'then squashes that change into the same parent', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.squash(project.second, 'typed, not squashed');

    // @ moves away from `second`, so the Save below squashes a change that is not jj's default.
    await project.lands((repo) => repo.newChange(<String>[project.first]));
    project.expectSquashForm('typed, not squashed');

    final String parent = (await project.commitsOf(project.first)).single;
    await project.saveSquash();
    expect((await project.elsewhere((repo) => repo.opLog(limit: 1))).single.description, 'squash commits into $parent');
    expect(await project.read(project.first), ('typed, not squashed\n\nsecond\n', 'a.txt'));
    expect(await project.commitsOf(project.second), isEmpty, reason: 'jj abandoned the emptied change');
    await project.close();
  });

  testWidgets("an edited Squash form stays open with its text when a snapshot takes in the change's own files", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    await project.squash(project.second, 'typed, not squashed');

    await project.lands((repo) async {
      File('${project.path}/b.txt').writeAsStringSync('two\n');
      await repo.status();
    });
    expect(
      project.scope.inspector.entry!.fileChanges.map((file) => file.path),
      <String>['a.txt', 'b.txt'],
      reason: 'the snapshot changed the squashed change',
    );
    project.expectSquashForm('typed, not squashed');
    await project.close();
  });

  testWidgets('an edited Squash form whose change another program moves onto another parent still squashes into the '
      'first one', (tester) async {
    final _Project project = await _Project.open(tester);
    final String other = await project.elsewhere((repo) async {
      final String made = (await repo.newChange(const <String>[], revsets: <String>['root()'])).newChangeIds.single;
      await repo.describe(changeId: made, description: 'other');
      return made;
    });
    await _settle(tester, () => project.shows(other));
    await project.squash(project.second, 'typed, not squashed');

    await project.lands((repo) => repo.rebase(revisions: <String>[project.second], onto: <String>[other]));
    project.expectSquashForm('typed, not squashed');
    expect(
      find.text(
        'jj squash --from ${project.shortOf(project.second)} --into ${project.shortOf(project.first)}',
      ),
      findsOneWidget,
    );

    await project.saveSquash();
    expect(await project.read(project.first), ('typed, not squashed\n\nsecond\n', 'a.txt'));
    expect(await project.read(other), ('other', ''), reason: 'nothing went into the new parent');
    await project.close();
  });

  testWidgets(
    'an edited Squash form says so when another program describes the parent; Load new shows what jj combines '
    'now',
    (tester) async {
      final _Project project = await _Project.open(tester);
      await project.squash(project.second, 'typed, not squashed');

      await project.lands((repo) => repo.describe(changeId: project.first, description: 'first, again'));
      await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'the hint');
      expect((project.summary, project.scope.inspector.unsavedDraftCount), ('typed, not squashed', 1));

      await tester.tap(
        find.byWidgetPredicate((widget) => widget is ZsButton && widget.identifier == 'inspector-load-new'),
      );
      await _settle(tester, () => !project.edited);
      expect((project.summary, project.scope.inspector.unsavedDraftCount), ('first, again', 0));
      expect(find.text(_changed), findsNothing);
      await project.close();
    },
  );

  testWidgets("a drop's Squash form keeps its text when its file no longer differs and the squash changes nothing", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    await project.dropFile('typed, not squashed');

    await project.lands((repo) async {
      File('${project.path}/a.txt').deleteSync();
      File('${project.path}/b.txt').writeAsStringSync('two\n');
      await repo.status();
    });
    project.expectSquashForm('typed, not squashed', of: project.first);
    await project.tapSave();
    await _settle(tester, () => project.scope.model.outcome.value != null);
    expect(project.scope.model.outcome.value!.result?.committed, isFalse, reason: 'nothing changed');
    project.expectSquashForm('typed, not squashed', of: project.first);
    await project.close();
  });

  testWidgets("a squash jj refuses after its Save's check took in a saved file leaves the Squash form open with its "
      'text', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.squash(project.second, 'typed, not squashed');
    // Without an operation, so the app learns of it from jj's refusal.
    await tester.runAsync(
      () => testWorker.configSet(
        const ConfigScopeTarget(ConfigScope.repo),
        'revset-aliases."immutable_heads()"',
        project.first,
        workspaceRoot: project.path,
      ),
    );
    File('${project.path}/b.txt').writeAsStringSync('two\n');
    final String? before = project.scope.model.layout!.operationId;

    await project.tapSave();
    String? shown;
    void refused() => shown = project.scope.model.layout!.operationId;
    project.scope.model.outcome.addListener(refused);
    await _settle(tester, () => project.scope.model.outcome.value?.error != null, reason: 'jj refuses');
    project.scope.model.outcome.removeListener(refused);
    expect(project.scope.model.outcome.value!.error!.code, 'jj.immutable');
    expect(shown, isNot(before), reason: 'the graph showed the snapshot before the squash ran');
    final Operation written = (await project.elsewhere((repo) => repo.opLog(limit: 1))).single;
    expect(written.isSnapshot, isTrue);
    project.expectSquashForm('typed, not squashed');
    await project.close();
  });

  testWidgets('a squash refused as stale keeps the text: the form shows it again once the working copy is updated, and '
      'Save then works', (tester) async {
    final _Project project = await _Project.open(tester);
    final RepoHandle other = await project.elsewhere((repo) async {
      final WorkspaceAddResult added = await repo.workspaceAdd(destination: '${_newFolder()}/other');
      File('${added.workspaceRoot}/b.txt').writeAsStringSync('two\n');
      final RepoHandle handle = await testWorker.openRepo(added.workspaceRoot);
      await handle.status();
      return handle;
    });
    await _settle(tester, () => project.scope.model.layout!.nodeCount == 4, reason: "the other workspace's change");
    await project.squash(project.second, 'typed, not squashed');

    // The other workspace rewrites this one's @: its files are older than its change now.
    await tester.runAsync(() => other.restore(into: project.second));
    expect(project.scope.model.stale, isNull, reason: 'the app does not know yet');
    await project.tapSave();
    await _settle(tester, () => project.scope.model.stale != null, reason: 'jj refuses');
    await _settle(tester, () => project.scope.model.outcome.value?.error?.code == 'jj.stale_working_copy');
    expect(_field('inspector-summary'), findsNothing, reason: 'no form while the working copy is stale');
    expect((project.edited, project.scope.inspector.unsavedDraftCount), (true, 1));

    unawaited(project.scope.model.updateStale());
    await _settle(
      tester,
      () => project.scope.model.stale == null && _field('inspector-summary').evaluate().isNotEmpty,
      reason: 'the form is back',
    );
    project.expectSquashForm('typed, not squashed');
    await project.saveSquash();
    expect(await project.read(project.first), ('typed, not squashed\n\nsecond\n', 'b.txt'));
    await tester.runAsync(other.close);
    await project.close();
  });

  for (final kind in const <LeaveKind>[LeaveKind.close, LeaveKind.switchProject, LeaveKind.quit]) {
    testWidgets("an operation that lands under the question about the Squash form's text does not answer it "
        '(${kind.name})', (tester) async {
      final _Project project = await _Project.open(tester);
      await project.squash(project.second, 'typed, not squashed');
      final ValueGetter<bool?> left = project.leave(kind);
      await project.sheetIn();
      expect(find.text(_one), findsOneWidget);

      await project.lands((repo) => repo.newChange(<String>[project.first]));
      await project.sheetIn();
      expect((find.text(_one).evaluate().length, left()), (1, null), reason: 'it waits for the user');

      await project.press('Cancel');
      expect(left(), isFalse);
      project.expectSquashForm('typed, not squashed');
      await project.close();
    });
  }

  testWidgets("the question about the Squash form's text goes and the leaving goes on once the change is abandoned", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    await project.squash(project.second, 'typed, not squashed');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);

    await project.elsewhere((repo) => repo.abandon(<String>[project.second]));
    await _settle(tester, () => left() != null, reason: 'nothing is left to ask about');
    expect(left(), isTrue);
    expect(find.text(_one), findsNothing);
    await project.close();
  });

  testWidgets('an edited Squash form whose change an operation takes out of the search shows again with its card; Save '
      'then squashes that change into the same parent', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.searchWorkingCopy();
    await project.squash(project.second, 'typed, not squashed');

    await project.lands((repo) => repo.newChange(<String>[project.first]));
    await project.answered();
    expect(project.shows(project.second), isFalse);
    expect((project.scope.inspector.unsavedDraftCount, project.edited), (1, true));

    project.scope.model.setRevset('all()');
    await _settle(tester, () => project.shows(project.second));
    await project.selectsSquashForm(project.second, 'typed, not squashed');
    await project.saveSquash();
    expect(await project.read(project.first), ('typed, not squashed\n\nsecond\n', 'a.txt'));
    expect(await project.commitsOf(project.second), isEmpty, reason: 'jj abandoned the emptied change');
    await project.close();
  });

  testWidgets('an edited Squash form shows under the commit it was opened for once its change becomes divergent, and '
      'Save squashes that commit', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.rewrite();
    await project.squash(project.second, 'typed, not squashed');

    await project.elsewhere((repo) => repo.newChange(<String>[older]));
    await _settle(tester, () => project.shows(newer) && project.shows(older));
    await project.answered();
    expect(project.scope.inspector.squashFormOf(older), isNull);
    await project.selectsSquashForm(newer, 'typed, not squashed');
    await project.saveSquash(of: newer);
    expect(await project.read(project.first), ('typed, not squashed\n\nafter $older\n', 'a.txt'));
    expect((await project.read(project.second)).$1, 'second', reason: 'the other commit is left');
    await project.close();
  });

  testWidgets("an edited Squash form on a divergent change's commit follows it when another program rewrites it, and "
      'Save squashes the rewritten commit', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.squash(newer, 'typed, not squashed');

    await project.elsewhere((repo) => repo.describe(changeId: newer, description: 'theirs'));
    final String rewritten = (await project.commitsOf(project.second)).singleWhere((commit) => commit != older);
    await _settle(tester, () => project.scope.inspector.squashFormOf(rewritten) != null, reason: 'the form moves');
    expect((project.scope.inspector.unsavedDraftCount, project.edited), (1, true));
    project.scope.model.select(rewritten);
    await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'jj combines to another text now');
    expect(project.summary, 'typed, not squashed');
    await project.saveSquash(of: rewritten);
    expect(await project.read(project.first), ('typed, not squashed\n\nafter $older\n', 'a.txt'));
    expect((await project.read(project.second)).$1, 'second', reason: 'the other commit is left');
    await project.close();
  });

  testWidgets('an edited Squash form on a divergent working copy follows it when a snapshot rewrites its commit', (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.edit(newer);
    await project.squash(newer, 'typed, not squashed');

    await project.lands((repo) async {
      File('${project.path}/b.txt').writeAsStringSync('two\n');
      await repo.status();
    });
    final String rewritten = (await project.commitsOf(project.second)).singleWhere((commit) => commit != older);
    await _settle(tester, () => project.scope.inspector.squashFormOf(rewritten) != null, reason: 'the form moves');
    await project.selectsSquashForm(rewritten, 'typed, not squashed');
    await project.saveSquash(of: rewritten);
    expect(await project.read(project.first), ('typed, not squashed\n\nafter $older\n', 'a.txt b.txt'));
    await project.close();
  });

  testWidgets("a drop's edited Squash form stays open while the search hides its source; Save squashes the same source "
      'into the same destination', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.dropFile('typed, not squashed');
    project.scope.model.setRevset('::${project.first}');
    await _settle(tester, () => !project.shows(project.second));

    await project.lands((repo) => repo.newChange(const <String>[], revsets: <String>['root()']));
    await project.answered();
    project.expectSquashForm('typed, not squashed', of: project.first);
    // @ is elsewhere, so the squash is not the one jj runs without arguments.
    await project.saveSquash(of: project.first);
    expect(await project.read(project.first), ('typed, not squashed\n\nsecond\n', 'a.txt'));
    expect(await project.commitsOf(project.second), isEmpty, reason: 'jj abandoned the emptied change');
    await project.close();
  });

  testWidgets("a drop's edited Squash form follows the commit of a divergent change it goes into when another program "
      'rewrites it; Save squashes the same source into the rewritten commit', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    final String third = await project.elsewhere((repo) async => (await repo.status()).workingCopyChangeId!);
    await project.lands((repo) => repo.describe(changeId: third, description: 'third'));
    await project.lands((repo) async {
      File('${project.path}/c.txt').writeAsStringSync('three\n');
      await repo.status();
    });
    await project.dropFile('typed, not squashed', path: 'c.txt', from: third, into: newer);

    await project.elsewhere((repo) => repo.describe(changeId: newer, description: 'theirs'));
    final String rewritten = (await project.commitsOf(project.second)).singleWhere((commit) => commit != older);
    await _settle(tester, () => project.scope.inspector.squashFormOf(rewritten) != null, reason: 'the form moves');
    project.scope.model.select(rewritten);
    await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'jj combines to another text now');
    expect(project.summary, 'typed, not squashed');
    await project.saveSquash(of: rewritten);
    final List<String> commits = await project.commitsOf(project.second);
    expect(commits, hasLength(2), reason: 'no hidden commit came back');
    expect(
      await project.read(commits.singleWhere((commit) => commit != older)),
      ('typed, not squashed\n\nthird\n', 'a.txt c.txt'),
    );
    expect(await project.read(older), ('second', 'a.txt'), reason: 'the other commit is as before');
    expect(await project.commitsOf(third), isEmpty, reason: 'jj abandoned the emptied change');
    await project.close();
  });

  testWidgets("the question about the Squash form's text stays when an operation takes the change out of the search, "
      'and goes once the change is abandoned', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.searchWorkingCopy();
    await project.squash(project.second, 'typed, not squashed');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_one), findsOneWidget);

    await project.lands((repo) => repo.newChange(<String>[project.first]));
    await project.answered();
    await project.sheetIn();
    expect(project.shows(project.second), isFalse);
    expect((find.text(_one).evaluate().length, left()), (1, null), reason: 'it waits for the user');

    await project.elsewhere((repo) => repo.abandon(<String>[project.second]));
    await _settle(tester, () => left() != null, reason: 'nothing is left to ask about');
    expect(left(), isTrue);
    await project.close();
  });

  testWidgets("a drop's edited Squash form stays while the search hides its source, and closes once the source is "
      'abandoned', (tester) async {
    final _Project project = await _Project.open(tester);
    await project.dropFile('typed, not squashed');
    project.scope.model.setRevset('::${project.first}');
    await _settle(tester, () => !project.shows(project.second));
    await project.lands((repo) => repo.newChange(const <String>[], revsets: <String>['root()']));
    await project.answered();
    project.expectSquashForm('typed, not squashed', of: project.first);

    await project.elsewhere((repo) => repo.abandon(<String>[project.second]));
    await _settle(tester, () => !project.edited, reason: 'the source is gone');
    expect(project.scope.inspector.squashFormOf(project.first), isNull);
    expect(_field('inspector-summary'), findsNothing);
    await project.close();
  });

  for (final edited in const <bool>[true, false]) {
    testWidgets(
      'Save of ${edited ? 'an edited' : 'an untouched'} Squash form squashes into its destination when another '
      'program moved the change and the app does not know yet',
      (tester) async {
        final _Project project = await _Project.open(tester);
        final String other = await project.elsewhere((repo) async {
          final String made = (await repo.newChange(const <String>[], revsets: <String>['root()'])).newChangeIds.single;
          await repo.describe(changeId: made, description: 'other');
          return made;
        });
        await _settle(tester, () => project.shows(other));
        await project.squash(project.second, edited ? 'typed, not squashed' : null);

        final String? before = project.scope.model.layout!.operationId;
        await project.elsewhere((repo) => repo.rebase(revisions: <String>[project.second], onto: <String>[other]));
        expect(project.scope.model.layout!.operationId, before, reason: 'the graph still shows the old parent');
        await project.saveSquash();
        expect(
          await project.read(project.first),
          ('${edited ? 'typed, not squashed' : 'first'}\n\nsecond\n', 'a.txt'),
        );
        expect(await project.read(other), ('other', ''), reason: 'nothing went into the new parent');
        await project.close();
      },
    );
  }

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

  testWidgets("while the Projects window's close waits for a clone, its switch asks about the typed description and, "
      "after Discard, about the running push in the close sheet's place", (tester) async {
    final _Project project = await _Project.open(tester, projectsSheet: true);
    await project.describe(project.first, 'typed, not saved');
    project.remotes.pushGate = Completer<void>();
    unawaited(project.scope.sync.pushNow(const PushRequest()));
    await tester.pump();
    final (String path, AsyncValueGetter<ProjectOpenOutcome> start) = (await tester.runAsync(
      () => _Work.clone.prepare(project.session),
    ))!;
    final clone = ProjectsOperation(kind: ProjectsOperationKind.clone, folder: path, url: 'file:///repo');
    final LeaveSheetModel leave = project.scope.leave..startWork(clone);
    bool? closes;
    unawaited(leave.askProjectsClose().then((answer) => closes = answer));
    await project.sheetIn();
    await project.press('Wait and Close');

    ProjectOpenOutcome? outcome;
    unawaited(
      start().then((ended) {
        outcome = ended;
        leave.endWork(clone);
      }),
    );
    await _settle(tester, () => find.text(_one).evaluate().isNotEmpty || outcome != null);
    await project.press('Discard description');
    await _settle(tester, () => find.text('Switch while the push runs?').evaluate().isNotEmpty || outcome != null);
    expect(find.text('Switch while the push runs?'), findsOneWidget);
    expect((leave.window, outcome, closes), (projectsWindowKey, null, null));
    await project.sheetIn();
    await project.press('Cancel');
    await _settle(tester, () => closes != null);
    expect(outcome, isA<ProjectAdded>());
    expect(closes, isTrue);
    expect((project.session.current?.path, project.summary), (project.path, 'typed, not saved'));
    project.remotes.pushGate!.complete();
    await project.sheetIn();
    await project.close();
  });

  testWidgets(
    'a clone that ends while the project window is key leaves the typed description alone; the question comes '
    'once the Projects window is key, and Discard opens the clone',
    (tester) async {
      final _Project project = await _Project.open(tester, projectsWindow: true);
      final String url = (await tester.runAsync(_newGitRepository))!;
      final path = '${_newFolder()}/cloned';
      project.repos.hold = Completer<void>();
      await tester.tap(_control('projects-clone').first);
      await tester.pump();
      await tester.enterText(_field('projects-clone-url'), url);
      await tester.enterText(_field('projects-clone-destination'), path);
      await tester.pump();
      await tester.tap(_control('projects-clone-submit').first);
      await _settle(tester, () => project.repos.holding);
      await project.focus(project.windows.viewIdOf(mainWindowKey)!);
      await project.describe(project.first, 'typed, not saved');

      project.repos.hold!.complete();
      await _settle(
        tester,
        () => project.session.registry.entry(path) != null || find.text(_one).evaluate().isNotEmpty,
      );
      await project.sheetIn();
      expect(find.text(_one), findsNothing);
      expect(project.session.registry.entry(path), isNotNull);
      expect(project.session.current?.path, project.path);
      expect((project.summary, project.edited), ('typed, not saved', true));

      await project.focus(tester.view.viewId);
      await _settle(tester, () => find.text(_one).evaluate().isNotEmpty);
      expect(project.session.current?.path, project.path, reason: 'nothing is switched before the answer');
      await project.sheetIn();
      await project.press('Discard description');
      await _settle(tester, () => project.session.current?.path == path);
      await project.close();
    },
  );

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

  for (final shown in <bool>[true, false]) {
    testWidgets(
      'a typed text of a change that another program makes immutable ${shown ? 'in' : 'out of'} view shows no dot and '
      'is not asked about; once the change is mutable again its form shows the text and the dot is back',
      (tester) async {
        final _Project project = await _Project.open(tester);
        await project.describe(project.first, 'typed, not saved');
        if (shown) {
          project.scope.model.select(project.second);
          await project.compose('typed, not committed');
        } else {
          project.scope.model.setRevset(project.second);
          await _settle(tester, () => !project.shows(project.first));
        }

        // A tag on `second` makes `first` immutable too.
        await project.elsewhere(
          (repo) => repo.tagSet(<String>['v1'], revision: shown ? project.second : project.first),
        );
        await _settle(tester, () => !project.edited, reason: 'the dot goes');
        expect(project.shows(project.first), shown);
        final ValueGetter<bool?> left = project.leave(LeaveKind.close);
        await project.sheetIn();
        expect(find.byType(ZsConfirmDialog), findsNothing);
        expect(left(), isTrue);

        await project.elsewhere((repo) => repo.tagDelete(<String>['v1']));
        await _settle(tester, () => project.edited, reason: 'the dot is back');
        project.scope.model.setRevset('all()');
        await _settle(tester, () => project.shows(project.first));
        await project.showsText(project.first, 'typed, not saved');
        expect(project.scope.inspector.unsavedDraftCount, shown ? 2 : 1);
        if (shown) {
          await project.edit(project.second);
          expect(project.composed, 'typed, not committed');
        }
        await project.close();
      },
    );
  }

  for (final typedGoes in <bool>[false, true]) {
    testWidgets(
      'a text typed on one commit of a divergent change shows under the change once the ${typedGoes ? 'typed' : 'other'} '
      'commit is abandoned',
      (tester) async {
        final _Project project = await _Project.open(tester);
        final (String newer, String older) = await project.diverge();
        await project.describe(newer, 'typed, not saved');

        await project.elsewhere((repo) => repo.abandon(<String>[if (typedGoes) newer else older]));
        await _settle(tester, () => project.shows(project.second));
        await project.showsText(project.second, 'typed, not saved');
        expect((project.edited, project.scope.inspector.unsavedDraftCount), (true, 1));
        await project.close();
      },
    );
  }

  testWidgets("the form's text and the composer's show under their commit once their change becomes divergent", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.rewrite();
    await project.describe(project.second, 'in the form');
    await project.compose('in the composer');

    await project.elsewhere((repo) => repo.newChange(<String>[older]));
    await _settle(tester, () => project.shows(newer) && project.shows(older));
    await project.showsText(newer, 'in the form');
    await project.edit(newer);
    expect(project.composed, 'in the composer');
    expect(project.scope.inspector.unsavedDraftCount, 2);
    expect(project.scope.inspector.draftOf(older), isNull);
    expect(project.scope.inspector.composerDraftOf(older), isNull);
    await project.close();
  });

  for (final (:bool onNewer, :bool hiddenShown) in <({bool onNewer, bool hiddenShown})>[
    (onNewer: true, hiddenShown: false),
    (onNewer: false, hiddenShown: false),
    (onNewer: true, hiddenShown: true),
  ]) {
    testWidgets(
      "a text typed on a divergent change's ${onNewer ? 'newer' : 'older'} commit follows that commit when another "
      'program rewrites it${hiddenShown ? ', also while the graph still shows the hidden one' : ''}',
      (tester) async {
        final _Project project = await _Project.open(tester);
        final (String newer, String older) = await project.diverge();
        final (String typed, String other) = onNewer ? (newer, older) : (older, newer);
        if (hiddenShown) {
          project.scope.model.setRevset('all() | $typed');
        }
        await project.describe(typed, 'typed, not saved');

        await project.elsewhere((repo) => repo.describe(changeId: typed, description: 'theirs'));
        final String rewritten = (await project.commitsOf(project.second)).singleWhere((commit) => commit != other);
        await _settle(tester, () => project.shows(rewritten) && project.scope.inspector.draftOf(typed) == null);
        expect(project.shows(typed), hiddenShown);
        await project.showsText(rewritten, 'typed, not saved');
        await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'a Save would overwrite theirs');
        expect(project.scope.inspector.draftOf(other), isNull);
        expect(project.edited, isTrue);
        await project.close();
      },
    );
  }

  for (final shown in <bool>[true, false]) {
    testWidgets(
      'a text typed on an abandoned commit of a divergent change that keeps two goes to the one the user may describe, '
      '${shown ? 'into its open form' : 'once the graph shows it'}',
      (tester) async {
        final _Project project = await _Project.open(tester);
        final (String newer, String older) = await project.diverge();
        final String oldest = await project.revive(older);
        // The newer one left comes first in jj's order, but is immutable.
        await project.elsewhere((repo) => repo.tagSet(<String>['v1'], revision: older));
        await project.describe(newer, 'typed, not saved');
        if (shown) {
          project.scope.model.select(oldest);
          await _settle(tester, () => project.scope.inspector.entry?.change.commitId == oldest);
          await tester.tap(_control('inspector-title').first);
          await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
        } else {
          project.scope.model.setRevset(project.first);
          await _settle(tester, () => !project.shows(newer));
        }

        final String? before = project.scope.model.layout!.operationId;
        await project.elsewhere((repo) => repo.abandon(<String>[newer]));
        if (shown) {
          await _settle(tester, () => project.summary == 'typed, not saved', reason: 'the open form shows the text');
        } else {
          await _settle(tester, () => project.scope.model.layout!.operationId != before);
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
          await tester.pump();
          expect(project.edited, isTrue, reason: 'it stays kept and counts');
          project.scope.model.setRevset('all()');
          await _settle(tester, () => project.shows(oldest) && project.scope.inspector.draftOf(oldest) != null);
          await project.showsText(oldest, 'typed, not saved');
        }
        expect(project.scope.inspector.draftOf(older), isNull);
        expect((project.edited, project.scope.inspector.unsavedDraftCount), (true, 1));
        await project.close();
      },
    );
  }

  testWidgets("the composer's text of an abandoned commit goes into the open composer of the commit that gets it", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    final (String older, String oldest) = await project.rewrite();
    final (String newer, _) = await project.rewrite();
    await project.elsewhere((repo) => repo.newChange(<String>[oldest]));
    await project.elsewhere((repo) => repo.newChange(<String>[older]));
    await project.elsewhere((repo) => repo.tagSet(<String>['v1'], revision: oldest));

    await project.edit(newer);
    await project.compose('typed, not committed');
    await project.edit(older);
    expect(project.composed, isNot('typed, not committed'));

    await project.elsewhere((repo) => repo.abandon(<String>[newer]));
    await _settle(tester, () => project.scope.inspector.composerDraftOf(older) != null);
    expect(project.composed, 'typed, not committed');
    await project.close();
  });

  testWidgets("a composer's text on a divergent change's commit follows it when another program rewrites it, and says "
      'the description changed', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.edit(newer);
    await project.compose('typed, not committed');

    await project.elsewhere((repo) => repo.describe(changeId: newer, description: 'theirs'));
    final String rewritten = (await project.commitsOf(project.second)).singleWhere((commit) => commit != older);
    await _settle(tester, () => project.scope.inspector.composerDraftOf(rewritten) != null);
    project.scope.model.select(rewritten);
    await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'the hint');
    expect(project.composed, 'typed, not committed');
    expect(project.scope.inspector.composerDraftOf(older), isNull);
    await project.close();
  });

  testWidgets('a text typed on an abandoned commit counts again once one of the immutable commits left is mutable', (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    final String oldest = await project.revive(older);
    await project.elsewhere((repo) => repo.tagSet(<String>['v1'], revision: older));
    await project.elsewhere((repo) => repo.tagSet(<String>['v2'], revision: oldest));
    await project.describe(newer, 'typed, not saved');

    await project.elsewhere((repo) => repo.abandon(<String>[newer]));
    await _settle(tester, () => !project.edited, reason: 'the dot goes');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.byType(ZsConfirmDialog), findsNothing);
    expect(left(), isTrue);

    await project.elsewhere((repo) => repo.tagDelete(<String>['v2']));
    await _settle(tester, () => project.edited, reason: 'the dot is back');
    await _settle(tester, () => project.scope.inspector.draftOf(oldest) != null);
    await project.showsText(oldest, 'typed, not saved');
    await project.close();
  });

  for (final edited in <bool>[true, false]) {
    testWidgets(
      'a text typed on an abandoned commit goes ${edited ? 'past the first commit left, which has a text of its own' : 'to '
                'the first commit left, whose text was typed back to its description'}',
      (tester) async {
        final _Project project = await _Project.open(tester);
        final (String newer, String older) = await project.diverge();
        final String oldest = await project.revive(older);
        await project.describe(older, 'on the older');
        if (!edited) {
          await project.typeBack();
        }
        await project.describe(newer, 'on the newer');

        await project.elsewhere((repo) => repo.abandon(<String>[newer]));
        await _settle(tester, () => !project.shows(newer) && project.scope.inspector.draftOf(newer) == null);
        await project.showsText(edited ? oldest : older, 'on the newer');
        if (edited) {
          await project.showsText(older, 'on the older');
        }
        expect(project.scope.inspector.unsavedDraftCount, edited ? 2 : 1);
        await project.close();
      },
    );
  }

  testWidgets('a text typed on an abandoned commit of a change that keeps five shows on one of them', (tester) async {
    final _Project project = await _Project.open(tester);
    for (var i = 0; i < 3; i++) {
      await project.rewrite();
    }
    final (String newer, String older) = await project.diverge();
    var oldest = older;
    for (var i = 0; i < 4; i++) {
      oldest = await project.revive(oldest);
    }
    await project.describe(newer, 'typed, not saved');

    await project.elsewhere((repo) => repo.abandon(<String>[newer]));
    await _settle(tester, () => !project.shows(newer) && project.scope.inspector.draftOf(newer) == null);
    expect(await project.commitsOf(project.second), hasLength(5));
    await project.showsText(older, 'typed, not saved');
    await project.close();
  });

  testWidgets("a commit's text typed back to its description gives way to the other commit's once divergence ends", (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.describe(newer, 'on the newer');
    await project.typeBack();
    await project.describe(older, 'on the older');
    expect(project.scope.inspector.unsavedDraftCount, 1);

    await project.elsewhere((repo) => repo.abandon(<String>[older]));
    await _settle(tester, () => project.shows(project.second));
    await _settle(tester, () => project.scope.inspector.draftOf(project.second)?.summary == 'on the older');
    await project.showsText(project.second, 'on the older');
    expect(project.scope.inspector.unsavedDraftCount, 1);
    await project.close();
  });

  for (final saved in <bool>[true, false]) {
    testWidgets(
      'of two texts for one card the second shows once ${saved ? 'the first is saved unchanged' : '"Load new" drops the '
                'first'}',
      (tester) async {
        final _Project project = await _Project.open(tester);
        final (String newer, String older) = await project.diverge();
        await project.describe(newer, 'on the newer');
        await project.describe(older, 'on the older');
        await project.elsewhere((repo) => repo.abandon(<String>[older]));
        await _settle(tester, () => project.shows(project.second));
        await project.elsewhere((repo) => repo.describe(changeId: project.second, description: 'theirs'));
        await project.showsText(project.second, 'on the newer');
        await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'the hint');
        await _settle(tester, () => project.scope.inspector.draftsOutOfView.isEmpty, reason: 'both belong to the card');

        if (saved) {
          await tester.enterText(_field('inspector-summary'), 'theirs');
          await tester.pump();
        }
        await tester.tap(_control(saved ? 'inspector-save' : 'inspector-load-new').first);
        await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
        expect(project.summary, 'on the older');
        expect((project.edited, project.scope.inspector.unsavedDraftCount), (true, 1));
        await project.close();
      },
    );
  }

  testWidgets('of two texts for one card the second shows once a Save wrote the first', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.describe(newer, 'on the newer');
    await project.describe(older, 'on the older');
    await project.elsewhere((repo) => repo.abandon(<String>[older]));
    await _settle(tester, () => project.shows(project.second));
    await project.showsText(project.second, 'on the newer');
    await _settle(tester, () => project.scope.inspector.draftsOutOfView.isEmpty, reason: 'both belong to the card');

    await tester.tap(_control('inspector-save').first);
    await _settle(tester, () => project.scope.inspector.draftOf(project.second)?.summary == 'on the older');
    final ShowEntry saved = (await project.elsewhere((repo) => repo.show(revset: project.second))).single;
    expect(saved.change.description, 'on the newer\n');
    await project.showsText(project.second, 'on the older');
    expect((project.edited, project.scope.inspector.unsavedDraftCount), (true, 1));
    await project.close();
  });

  testWidgets('of two composer texts for one card the second stays once a commit wrote the first', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.edit(older);
    await project.compose('on the older');
    await project.edit(newer);
    await project.compose('on the newer');
    await project.elsewhere((repo) => repo.abandon(<String>[older]));
    await _settle(tester, () => project.shows(project.second));
    project.scope.model.select(project.second);
    await _settle(tester, () => project.selected(project.second) && !project.scope.inspector.loading);
    await _settle(tester, () => project.scope.inspector.draftsOutOfView.isEmpty, reason: 'both belong to the card');
    expect(project.composed, 'on the newer');

    await tester.tap(_control('inspector-composer-run').first);
    await _settle(tester, () => project.scope.inspector.composerDraftOf(project.second)?.summary == 'on the older');
    final ShowEntry committed = (await project.elsewhere((repo) => repo.show(revset: project.second))).single;
    expect(committed.change.description, 'on the newer\n');
    expect((project.edited, project.scope.inspector.unsavedDraftCount), (true, 1));
    await project.close();
  });

  testWidgets('of two composer texts for one card the second shows once "Load new" drops the first', (tester) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.edit(older);
    await project.compose('on the older');
    await project.edit(newer);
    await project.compose('on the newer');
    await project.elsewhere((repo) => repo.abandon(<String>[older]));
    await _settle(tester, () => project.shows(project.second));
    await project.elsewhere((repo) => repo.describe(changeId: project.second, description: 'theirs'));
    project.scope.model.select(project.second);
    await _settle(tester, () => find.text(_changed).evaluate().isNotEmpty, reason: 'the hint');
    await _settle(tester, () => project.scope.inspector.draftsOutOfView.isEmpty, reason: 'both belong to the card');
    expect(project.composed, 'on the newer');

    await tester.tap(_control('inspector-composer-load-new').first);
    await tester.pump();
    expect(project.composed, 'on the older');
    expect(project.scope.inspector.unsavedDraftCount, 1);
    await project.close();
  });

  testWidgets('texts typed on both commits of a divergent change stay two once one commit is abandoned', (
    tester,
  ) async {
    final _Project project = await _Project.open(tester);
    final (String newer, String older) = await project.diverge();
    await project.describe(newer, 'on the newer');
    await project.describe(older, 'on the older');

    await project.elsewhere((repo) => repo.abandon(<String>[older]));
    await _settle(tester, () => project.shows(project.second));
    await project.showsText(project.second, 'on the newer');
    final ValueGetter<bool?> left = project.leave(LeaveKind.close);
    await project.sheetIn();
    expect(find.text(_two), findsOneWidget);
    await project.press('Discard descriptions');
    expect(left(), isTrue);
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
  /// in a window of its own, as under the app's window root; with [projectsSheet] the view also shows the leave sheet
  /// the Projects window would show, with [projectsWindow] the Projects window's content itself.
  static Future<_Project> open(
    WidgetTester tester, {
    List<String> front = const <String>[mainWindowKey],
    bool sheetWindows = false,
    bool projectsSheet = false,
    bool projectsWindow = false,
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
    await project.mount(sheetWindows: sheetWindows, projectsSheet: projectsSheet, projectsWindow: projectsWindow);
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
  late final Widget _projects = _component.projectsWindowFactory.create();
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

  /// What the composer's Summary holds.
  String get composed => tester.widget<EditableText>(_field('inspector-composer-summary')).controller.text;

  /// Opens the project and mounts its window, both changes shown.
  Future<void> mount({
    required bool sheetWindows,
    required bool projectsSheet,
    required bool projectsWindow,
  }) async {
    var opened = false;
    unawaited(_component.session.open(path).then((_) => opened = true));
    await _settle(tester, () => opened);
    final Widget graph = _component.graphHosts.create(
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
            if (projectsWindow)
              Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: 900, height: 640, child: _projects),
              ),
          ],
        );
      },
    );
    final Widget window = projectsSheet
        ? LeaveSheetHost(
            // The graph's one leave sheet, which the Projects window reports its work to.
            model: _component.projectsWindowFactory.create().work as LeaveSheetModel,
            window: projectsWindowKey,
            child: graph,
          )
        : graph;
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

  /// Whether the inspector holds the change or commit [key].
  bool selected(String key) => switch (scope.inspector.entry?.change) {
    final Change change => change.id == key || change.commitId == key,
    null => false,
  };

  /// Runs [change] in another program.
  Future<T> elsewhere<T>(_RepoCall<T> change) async => (await tester.runAsync(() => change(outside))) as T;

  /// The visible commits of the change [id].
  Future<List<String>> commitsOf(String id) => elsewhere(
    (repo) async => <String>[
      for (final ShowEntry entry in await repo.show(revset: 'change_id($id)')) entry.change.commitId,
    ],
  );

  /// Rewrites `second` in another program; its commit now, and the one before, which is hidden.
  Future<(String newer, String older)> rewrite() async {
    final String older = (await commitsOf(second)).single;
    await elsewhere((repo) => repo.describe(changeId: second, description: 'after $older'));
    final String newer = (await commitsOf(second)).single;
    await _settle(tester, () => scope.model.layout!.indexOfCommitId(newer) != null);
    return (newer, older);
  }

  /// Makes `second` divergent: [rewrite], and a new change on the older commit, which makes that one visible again.
  Future<(String newer, String older)> diverge() async {
    final (String newer, String older) = await rewrite();
    await elsewhere((repo) => repo.newChange(<String>[older]));
    await _settle(tester, () => shows(newer) && shows(older));
    return (newer, older);
  }

  /// Makes the commit [commit] was rewritten from visible again, by a new change on it; its id.
  Future<String> revive(String commit) async {
    final String before = await elsewhere(
      (repo) async => (await repo.evolog(revset: commit)).first.predecessorCommitIds.single,
    );
    await elsewhere((repo) => repo.newChange(<String>[before]));
    await _settle(tester, () => shows(before));
    return before;
  }

  /// Selects [key] and reads [text] in its describe form, which comes back open.
  Future<void> showsText(String key, String text) async {
    scope.model.select(key);
    // The form of the change selected before may still show.
    await _settle(
      tester,
      () => selected(key) && _field('inspector-summary').evaluate().length == 1,
      reason: 'the form of $key',
    );
    expect(summary, text);
  }

  /// Selects [key], opens its describe form and types [text] into Summary.
  Future<void> describe(String key, String text) async {
    scope.model.select(key);
    await _settle(tester, () => selected(key) && !scope.inspector.loading);
    await tester.tap(_control('inspector-title').first);
    await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
    await tester.enterText(_field('inspector-summary'), text);
    await tester.pump();
  }

  /// Types the selected change's description into the open describe form: its draft stays kept, without an edit.
  Future<void> typeBack() async {
    await tester.enterText(_field('inspector-summary'), scope.inspector.entry!.change.description.trim());
    await tester.pump();
  }

  /// Makes [key] the working copy in another program, as the composer of @ needs no pick, and selects it.
  Future<void> edit(String key) async {
    await elsewhere((repo) => repo.edit(key));
    await _settle(tester, () {
      final GraphLayout? layout = scope.model.layout;
      final int? at = layout?.workingCopyIndex;
      return at != null && layout!.keyOf(at) == key;
    });
    scope.model.select(key);
    await _settle(tester, () => selected(key) && _field('inspector-composer-summary').evaluate().length == 1);
  }

  /// Selects [key], presses its Squash button, which opens the Squash form, and types [text] into Summary; null leaves
  /// the form as jj filled it.
  Future<void> squash(String key, String? text) async {
    scope.model.select(key);
    await _settle(tester, () => selected(key) && !scope.inspector.loading);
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

  /// Runs [change] in another program and waits until the inspector has read the operation it wrote.
  Future<void> lands(_RepoCall<void> change) async {
    final String? before = scope.model.layout!.operationId;
    await elsewhere(change);
    await _settle(tester, () => scope.model.layout!.operationId != before && !scope.inspector.loading);
  }

  /// The edited Squash form of the change [of], else `second`, is open with [text] in Summary, counts as unsaved and
  /// does not say that the description changed.
  void expectSquashForm(String text, {String? of}) {
    expect(scope.inspector.squashFormOf(of ?? second), isNotNull, reason: 'the form is open');
    expect((summary, scope.inspector.unsavedDraftCount, edited), (text, 1, true));
    expect(find.text(_changed), findsNothing);
  }

  /// Selects [key] and expects its edited Squash form, as [expectSquashForm].
  Future<void> selectsSquashForm(String key, String text) async {
    scope.model.select(key);
    await _settle(tester, () => selected(key) && _field('inspector-summary').evaluate().isNotEmpty);
    expectSquashForm(text, of: key);
  }

  /// Drops the file [path] of [from], else of `second`, on [into], else on `first`, which opens the Squash form there,
  /// and types [text] into Summary.
  Future<void> dropFile(String text, {String path = 'a.txt', String? from, String? into}) async {
    unawaited(
      scope.inspector.combineDrop(
        GraphSquash(from: <String>[from ?? second], into: into ?? first, paths: <String>[path]),
        'jj squash',
      ),
    );
    await _settle(tester, () => _field('inspector-summary').evaluate().isNotEmpty);
    await tester.enterText(_field('inspector-summary'), text);
    await tester.pump();
  }

  /// Searches for @ and its parent: `first` and `second`, until @ moves away.
  Future<void> searchWorkingCopy() async {
    scope.model.setRevset('@-::@');
    await _settle(tester, () => scope.model.layout!.nodeCount == 2);
  }

  /// Gives jj the time to answer what the cleanup asked about the layout that landed last.
  Future<void> answered() async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
  }

  /// Presses the Squash form's Squash button.
  Future<void> tapSave() => tester.tap(
    find.byWidgetPredicate((widget) => widget is ZsButton && widget.identifier == 'inspector-save'),
  );

  /// Presses the Squash form's Squash button and waits until jj squashed; the form is the change [of]'s, else
  /// `second`'s.
  Future<void> saveSquash({String? of}) async {
    await tapSave();
    await _settle(tester, () => scope.inspector.squashFormOf(of ?? second) == null, reason: 'the squash ran');
    expect(scope.model.outcome.value?.error, isNull);
    await _settle(tester, () => !edited);
  }

  /// The description of the change [id] and the files it changes, as jj has them.
  Future<(String, String)> read(String id) async {
    final ShowEntry entry = (await elsewhere((repo) => repo.show(revset: id))).single;
    return (entry.change.description, entry.fileChanges.map((file) => file.path).join(' '));
  }

  /// How a command names the change [id].
  String shortOf(String id) {
    final GraphLayout layout = scope.model.layout!;
    return graphShortId(layout, layout.indexOfKey(id)!);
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

  /// The engine's event for the window of the view [viewId] becoming key.
  Future<void> focus(int viewId) async {
    tester.binding.handleViewFocusChanged(
      ViewFocusEvent(viewId: viewId, state: ViewFocusState.focused, direction: ViewFocusDirection.undefined),
    );
    await tester.pump();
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
