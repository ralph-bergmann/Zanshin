// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart';

import '../helpers/fake_projects.dart';
import '../helpers/fake_projects_environment.dart';
import '../helpers/fake_windows.dart';
import '../helpers/icon_registry.dart';
import '../helpers/recording_shell.dart';
import '../helpers/shell_host.dart';
import '../helpers/test_component.dart';

const _open = '/r/open';
const _cloned = '/r/cloned';

/// A window that holds unsaved edits: its key, its content, what makes the edits, and its question with its confirm.
typedef _EditedWindow = ({
  String key,
  DialogWindowSpec spec,
  Widget Function(TestComponent component) content,
  Future<void> Function(WidgetTester tester) edit,
  String question,
  String confirm,
});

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

  for (final edited in <_EditedWindow>[
    (
      key: settingsWindowKey,
      spec: settingsWindowSpec,
      content: (component) => component.settingsWindowFactory.create(),
      edit: (tester) async {
        await tester.tap(find.bySemanticsIdentifier('settings-config-edit'));
        await _settle(tester, () => find.bySemanticsIdentifier('settings-config-editor').evaluate().isNotEmpty);
        await tester.enterText(_fieldIn('settings-config-editor'), 'a = 1\n');
      },
      question: 'Discard your edits to config.toml?',
      confirm: 'Discard edits',
    ),
    (
      key: revsetConfigsWindowKey,
      spec: revsetConfigsWindowSpec,
      content: (component) => component.revsetConfigsWindowFactory.create(),
      edit: (tester) async {
        await tester.tap(find.bySemanticsIdentifier('revset-configs-item-c1'));
        await tester.pump();
        await tester.tap(find.bySemanticsIdentifier('revset-configs-default'));
      },
      question: 'Discard your edits?',
      confirm: 'Discard edits',
    ),
  ]) {
    testWidgets('a clone that ends while ${edited.key} is key with unsaved edits asks nothing; "${edited.question}" '
        'comes once the Projects window is key again, and its confirm opens the clone', (tester) async {
      useShellWindow(tester, const Size(1900, 1200));
      final windows = AppWindows(createController: FakeWindowFactory().call, exitProcess: () async {});
      final registry = WindowRegistry();
      windows.attach(registry);
      addTearDown(() {
        for (final WindowEntry entry in registry.windows) {
          entry.controller.destroy();
        }
      });
      final repos = FakeProjectRepos()..cloneGate = Completer<void>();
      final environment = FakeProjectsEnvironment()
        ..configFileTexts['/Users/me/.config/jj/config.toml'] = '[ui]\npager = "less -FRX"\n';
      final TestComponent component = await testComponent(
        tester,
        windows: windows,
        testModule: TestModule(repos: repos, environment: environment),
      );
      addTearDown(component.session.dispose);
      await tester.runAsync(
        () => component.settings.update(
          (settings) => settings.copyWith(
            graph: const GraphSettings(
              revsetConfigs: <RevsetConfiguration>[
                RevsetConfiguration(
                  id: 'c1',
                  name: 'Mine',
                  rules: <RevsetRule>[RevsetRule(fn: RevsetRuleFunction.mine)],
                ),
              ],
            ),
          ),
        ),
      );
      unawaited(component.session.open(_open));
      await _settle(tester, () => component.session.current != null);
      await windows.openOrActivate(
        key: edited.key,
        title: edited.key,
        builder: (_) => const SizedBox(),
        dialog: edited.spec,
      );
      await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: (_) => const SizedBox());
      final window = windows.controllerOf(edited.key)! as DialogWindowController;
      await tester.pumpWidget(
        shellHost(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(width: 900, height: 640, child: component.projectsWindowFactory.create()),
              SizedBox(width: 900, height: 1100, child: edited.content(component)),
            ],
          ),
        ),
      );
      await _sheetIn(tester);

      await tester.tap(find.bySemanticsIdentifier('projects-clone'));
      await tester.pump();
      await tester.enterText(_fieldIn('projects-clone-url'), 'https://example.com/repo.git');
      await tester.enterText(_fieldIn('projects-clone-destination'), _cloned);
      await tester.pump();
      await tester.tap(find.bySemanticsIdentifier('projects-clone-submit'));
      await tester.pump();
      await _focus(tester, windows.viewIdOf(edited.key)!);
      await edited.edit(tester);
      await tester.pump();
      expect(windows.isEdited(edited.key), isTrue);

      final Finder question = find.text(edited.question);
      repos.cloneGate!.complete();
      await _settle(
        tester,
        () => component.registry.entry(_cloned) != null || question.evaluate().isNotEmpty,
      );
      await _settle(tester, () => repos.repoAt(_cloned).closed || question.evaluate().isNotEmpty);
      expect(question, findsNothing);
      expect(window.isActivated, isFalse);
      expect(component.session.current?.path, _open);
      expect(component.registry.entry(_cloned), isNotNull);

      await _focus(tester, tester.view.viewId);
      await _settle(tester, () => question.evaluate().isNotEmpty);
      expect(window.isActivated, isTrue);
      expect(component.session.current?.path, _open, reason: 'nothing is switched before the answer');
      await _sheetIn(tester);
      await tester.tap(find.text(edited.confirm).last);
      await _settle(tester, () => component.session.current?.path == _cloned);
      await _sheetIn(tester);
      expect(question, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}

Finder _fieldIn(String identifier) =>
    find.descendant(of: find.bySemanticsIdentifier(identifier), matching: find.byType(EditableText));

/// The engine's event for the window of the view [viewId] becoming key.
Future<void> _focus(WidgetTester tester, int viewId) async {
  tester.binding.handleViewFocusChanged(
    ViewFocusEvent(viewId: viewId, state: ViewFocusState.focused, direction: ViewFocusDirection.undefined),
  );
  await tester.pump();
}

/// Lets a sheet come in or leave.
Future<void> _sheetIn(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Alternates real time (the settings writes) and pumps (the widgets) until [done] holds.
Future<void> _settle(WidgetTester tester, ValueGetter<bool> done) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 10)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 5));
  }
  expect(done(), isTrue);
}
