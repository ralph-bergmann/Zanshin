// SPDX-License-Identifier: MIT

// What the project window says about a clone or creation that only joined the Projects window's list: both windows'
// content over one graph, with fake repositories.
// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show AsyncValueSetter;
import 'package:flutter/src/foundation/_features.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/shell/pinned_panel.dart';
import 'package:zanshin/src/features/sync/leave_sheet_host.dart';
import 'package:zanshin/src/features/sync/leave_sheet_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_shell_platform_interface/zanshin_shell_platform_interface.dart' show ZanshinShellPlatform;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_projects.dart';
import '../../helpers/fake_projects_environment.dart';
import '../../helpers/fake_windows.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/recording_shell.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_component.dart';

const _warning = ZanshinWarning(code: 'jj.git_import_failed', message: 'Failed to import refs.');

void main() {
  setUpIconRegistry();
  setUpTestWorker();
  late bool windowingWasEnabled;
  late RecordingShell shell;

  setUp(() {
    windowingWasEnabled = isWindowingEnabled;
    isWindowingEnabled = true;
    ZanshinShellPlatform.instance = shell = RecordingShell();
  });
  tearDown(() {
    isWindowingEnabled = windowingWasEnabled;
    return shell.close();
  });

  testWidgets("a clone only listed while Projects waits to close shows its warnings in the project window's toast", (
    tester,
  ) async {
    final _Rig rig = await _Rig.pump(tester);
    await rig.startClone();
    rig.redButton();
    await rig.press('Wait and Close');
    rig.repos.cloneGate!.complete();
    await rig.settle(() => !rig.projectsOpen);

    expect(rig.session.current?.path, '${rig.home}/open');
    expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
    final ZsToast toast = tester.widget(find.byType(ZsToast));
    expect(toast.tooltip, _warning.message);
    expect(toast.actions, isEmpty);
    await rig.end();
  });

  testWidgets("two projects only listed while Projects waits to close give two toasts; the conversion's offers no "
      'Track', (tester) async {
    final _Rig rig = await _Rig.pump(tester);
    rig.repos.creationTrackable['${rig.home}/plain'] = const <String>['main@origin'];
    // The Retry of a failed conversion runs without its offer over the list, so a clone can start beside it.
    rig.repos.creationFailures['${rig.home}/plain'] = const ZanshinFfiException('jj.io_error', 'Permission denied');
    await rig.startConversion();
    rig.redButton();
    await rig.press('Wait and Close');
    rig.repos.creationGate!.complete();
    await rig.settle(() => find.text('Creating the project failed. Close anyway?').evaluate().isNotEmpty);
    rig.repos
      ..creationFailures.clear()
      ..creationGate = Completer<void>();
    await rig.press('Retry');
    await rig.press('Cancel');
    await rig.startClone();
    rig.redButton();
    await rig.press('Wait and Close');
    rig.repos.cloneGate!.complete();
    rig.repos.creationGate!.complete();
    await rig.settle(() => !rig.projectsOpen);

    expect(
      rig.toasts(),
      unorderedEquals(<String>['Cloned repo · ${_warning.message}', 'Converted plain · ${_warning.message}']),
    );
    expect(find.text('Track'), findsNothing);
    await rig.end();
  });

  for (final (String how, AsyncValueSetter<_Rig> open) in <(String, AsyncValueSetter<_Rig>)>[
    ('a double-click', (rig) => rig.openOther()),
    ('Add directory', (rig) => rig.addOther()),
    ('the offer to add the repository around a folder', (rig) => rig.addInsideOther()),
  ]) {
    testWidgets('a clone only listed while another project waits to open by $how shows its warnings in that project', (
      tester,
    ) async {
      final _Rig rig = await _Rig.pump(tester);
      await rig.startClone();
      await open(rig);
      await rig.press('Wait and Open');
      rig.refuses = false;
      rig.repos.cloneGate!.complete();
      await rig.settle(() => !rig.projectsOpen);

      expect(rig.session.current?.path, '${rig.home}/other');
      expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
      await rig.end();
    });
  }

  for (final (String moment, bool checked, bool offered) in const <(String, bool, bool)>[
    ("behind an added folder's offer", false, true),
    ('while an added folder is checked that then gets an offer', true, true),
    ('while an added folder is checked that then opens', true, false),
  ]) {
    testWidgets('a clone only listed $moment shows its warnings in the project that opens', (tester) async {
      final _Rig rig = await _Rig.pump(tester);
      await rig.startClone();
      rig.refuses = false;
      final Completer<void> check = rig.repos.detectGate = Completer<void>();
      await (offered ? rig.pickInsideOther() : rig.pickOther());
      if (!checked) {
        check.complete();
        await rig.settle(() => rig._id('projects-offer').evaluate().isNotEmpty);
      }
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.listedReports.value.isNotEmpty);
      if (checked) {
        check.complete();
      }
      if (offered) {
        await rig.confirmOffer();
      }
      await rig.settle(() => !rig.projectsOpen);

      expect(rig.session.current?.path, '${rig.home}/other');
      expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
      await rig.end();
    });
  }

  testWidgets('a listed project reported while no project is open shows its toast in the next one', (tester) async {
    final _Rig rig = await _Rig.pump(tester);
    rig
      ..refuses = false
      ..projectWindowActive.value = true;
    var closed = false;
    unawaited(rig.session.closeProject().then((_) => closed = true));
    await rig.settle(() => closed);
    rig.session.reportListed(
      const ProjectOpenReport(name: 'repo', title: 'Cloned repo', warnings: <ZanshinWarning>[_warning]),
    );
    await tester.pump();
    expect(rig.toasts(), isEmpty);

    var opened = false;
    unawaited(rig.session.open('${rig.home}/other').then((_) => opened = true));
    await rig.settle(() => opened);
    expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
    await rig.end();
  });

  testWidgets('a clone that ends as a listing after Projects went shows the same toast', (tester) async {
    final _Rig rig = await _Rig.pump(tester);
    await rig.startClone();
    rig.windows.close(projectsWindowKey);
    await tester.pump();
    expect(rig.projectsOpen, isFalse);
    rig.repos.cloneGate!.complete();
    await rig.settle(() => rig.toasts().isNotEmpty);

    expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
    await rig.end();
  });

  testWidgets('a conversion that ends as a listing after Projects went shows the same toast', (tester) async {
    final _Rig rig = await _Rig.pump(tester);
    await rig.startConversion();
    rig.windows.close(projectsWindowKey);
    await tester.pump();
    rig.repos.creationGate!.complete();
    await rig.settle(() => rig.toasts().isNotEmpty);

    expect(rig.toasts(), <String>['Converted plain · ${_warning.message}']);
    await rig.end();
  });

  testWidgets('a conversion only listed whose offer still leaves when Projects goes shows the same toast', (
    tester,
  ) async {
    final _Rig rig = await _Rig.pump(tester);
    await rig.startConversion();
    rig.repos.creationGate!.complete();
    await rig.ended('${rig.home}/plain');
    rig.windows.close(projectsWindowKey);
    await rig.settle(() => rig.toasts().isNotEmpty);

    expect(rig.toasts(), <String>['Converted plain · ${_warning.message}']);
    await rig.end();
  });

  for (final (String how, void Function(_Rig rig) activate) in <(String, void Function(_Rig rig))>[
    ('the project window is active, Projects still open', (rig) => rig.projectWindowActive.value = true),
    ('Projects closes', (rig) => rig.redButton()),
  ]) {
    testWidgets('a clone only listed while Projects stays open shows its toast and its row behind the bell once $how', (
      tester,
    ) async {
      final _Rig rig = await _Rig.pump(tester);
      await rig.startClone();
      rig.repos.cloneGate!.complete();
      await rig.settle(() => rig.session.listedReports.value.isNotEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(_warning.message), findsNothing);
      expect(rig.toasts(), isEmpty, reason: 'nobody looks at the project window');
      expect(await rig.bellRows(), isEmpty);

      activate(rig);
      await rig.settle(() => rig.toasts().isNotEmpty);
      expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
      expect(await rig.bellRows(), <String>['Cloned repo · ${_warning.message}']);
      await rig.end();
    });
  }

  testWidgets('a clone only listed while the project window is active shows its toast at once', (tester) async {
    final _Rig rig = await _Rig.pump(tester);
    await rig.startClone();
    rig.projectWindowActive.value = true;
    await tester.pump();
    rig.repos.cloneGate!.complete();
    await rig.settle(() => rig.toasts().isNotEmpty);

    expect(rig.projectsOpen, isTrue);
    expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
    await rig.end();
  });

  testWidgets('a clone only listed while another project waits to open shows its toast also when that open fails', (
    tester,
  ) async {
    final _Rig rig = await _Rig.pump(tester);
    rig.repos.openFailures['${rig.home}/other'] = const ZanshinFfiException('jj.repo_open_failed', 'broken');
    await rig.startClone();
    await rig.openOther();
    await rig.press('Wait and Open');
    rig.refuses = false;
    rig.repos.cloneGate!.complete();
    await rig.settle(() => find.text('broken').evaluate().isNotEmpty);

    expect(rig.projectsOpen, isTrue);
    expect(rig.toasts(), isEmpty);
    rig.projectWindowActive.value = true;
    await rig.settle(() => rig.toasts().isNotEmpty);
    expect(rig.toasts(), <String>['Cloned repo · ${_warning.message}']);
    await rig.end();
  });
}

/// The project window's page with the project `open` and the Projects window over it, which a close takes away.
class _Rig {
  _Rig._(this.tester, this._component, this.repos, this._env);

  static Future<_Rig> pump(WidgetTester tester) async {
    useShellWindow(tester);
    // The test font is too wide for the sheet's buttons side by side.
    await loadAppFonts(tester);
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('listed_project_toast_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    final env = FakeProjectsEnvironment()..home = dir.resolveSymbolicLinksSync();
    final repos = FakeProjectRepos()
      ..creationWarnings['${env.home}/repo'] = const <ZanshinWarning>[_warning]
      ..creationWarnings['${env.home}/plain'] = const <ZanshinWarning>[_warning];
    final registry = WindowRegistry();
    final factory = FakeWindowFactory();
    final windows = AppWindows(createController: factory.call, exitProcess: () async {})..attach(registry);
    addTearDown(() {
      for (final WindowEntry entry in registry.windows) {
        entry.controller.destroy();
      }
    });
    final TestComponent component = await testComponent(
      tester,
      windows: windows,
      testModule: TestModule(repos: repos, environment: env),
    );
    final ProjectSession session = component.session;
    addTearDown(session.dispose);
    final rig = _Rig._(tester, component, repos, env);
    // One call each: the session's queue runs in the fake zone, which stands still after a real wait inside `runAsync`.
    await tester.runAsync(() => session.registry.add('${env.home}/other'));
    await tester.runAsync(() => session.open('${env.home}/open'));
    addTearDown(component.activeGraph.dispose);
    await windows.openOrActivate(key: mainWindowKey, title: 'Zanshin', builder: (_) => const SizedBox());
    await windows.openOrActivate(
      key: projectsWindowKey,
      title: 'Projects',
      builder: (_) => const SizedBox(),
      dialog: projectsWindowSpec,
    );
    // The open project's unsaved description, say, whose question the user cancels.
    windows.addCloseGuard(() async => !rig.refuses);
    await rig._mount(registry);
    return rig;
  }

  final WidgetTester tester;
  final TestComponent _component;
  final FakeProjectRepos repos;
  final FakeProjectsEnvironment _env;

  /// Whether the user made the project window active while Projects stays open; once Projects is gone it always is.
  final projectWindowActive = ValueNotifier<bool>(false);

  /// Whether the question about leaving the open project is answered with Cancel.
  var refuses = true;

  String get home => _env.home;

  AppWindows get windows => _component.windows;

  ProjectSession get session => _component.session;

  bool get projectsOpen => windows.isOpen(projectsWindowKey);

  /// The messages of the toasts that show.
  List<String> toasts() => <String>[
    for (final ZsToast toast in tester.widgetList<ZsToast>(find.byType(ZsToast))) toast.message.toPlainText(),
  ];

  /// The listed projects' rows in the list behind the bell, which it opens and closes again.
  Future<List<String>> bellRows() async {
    final Finder bell = find.byWidgetPredicate((w) => w is ZsIconButton && w.identifier == 'rail-notifications');
    await tester.tap(bell);
    await _sheet();
    final rows = <String>[
      for (final RichText text in tester.widgetList<RichText>(
        find.descendant(of: find.byType(PinnedPanel), matching: find.byType(RichText)),
      ))
        if (text.text.toPlainText().contains(_warning.message)) text.text.toPlainText(),
    ];
    await tester.tap(bell);
    await _sheet();
    return rows;
  }

  /// Clones into `~/repo`, until [FakeProjectRepos.cloneGate] opens.
  Future<void> startClone() async {
    repos.cloneGate = Completer<void>();
    await tester.tap(_id('projects-clone'));
    await tester.pump();
    await tester.enterText(
      find.descendant(of: _id('projects-clone-url'), matching: find.byType(EditableText)),
      'https://example.com/repo.git',
    );
    await tester.pump();
    await tester.tap(_id('projects-clone-submit'));
    await tester.pump();
  }

  /// Converts `~/plain`, until [FakeProjectRepos.creationGate] opens.
  Future<void> startConversion() async {
    final path = '$home/plain';
    repos
      ..detections[path] = const RepoDetectResult(kind: RepoKind.git)
      ..creationGate = Completer<void>();
    _env.pickerAnswers.add(path);
    await tester.tap(_id('projects-add-directory'));
    await settle(() => _id('projects-offer').evaluate().isNotEmpty);
    await _sheet();
    await tester.tap(find.descendant(of: _id('projects-offer'), matching: find.text('Convert')));
    await settle(() => repos.log.contains('convert $path'));
  }

  /// Double-clicks the listed project `other`.
  Future<void> openOther() async {
    final Finder row = find.descendant(of: find.byType(ProjectsWindow), matching: find.text('other'));
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Adds the folder of the project `other` by the Add directory button.
  Future<void> addOther() async {
    await pickOther();
    await settle(() => _id('leave-sheet').evaluate().isNotEmpty);
  }

  /// Adds a folder inside the project `other` and confirms the offer to add that project.
  Future<void> addInsideOther() async {
    await pickInsideOther();
    await confirmOffer();
    await settle(() => _id('leave-sheet').evaluate().isNotEmpty);
  }

  /// Picks the folder of the project `other` by the Add directory button.
  Future<void> pickOther() async {
    _env.pickerAnswers.add('$home/other');
    await tester.tap(_id('projects-add-directory'));
    await tester.pump();
  }

  /// Picks a folder inside the project `other` by the Add directory button, which gets the offer to add that project.
  Future<void> pickInsideOther() async {
    final path = '$home/other/lib';
    repos.detections[path] = RepoDetectResult(
      kind: RepoKind.neither,
      suggestedRoot: '$home/other',
      suggestedKind: RepoKind.jj,
    );
    _env.pickerAnswers.add(path);
    await tester.tap(_id('projects-add-directory'));
    await tester.pump();
  }

  /// Confirms the offer about an added folder once it shows.
  Future<void> confirmOffer() async {
    await settle(() => _id('projects-offer').evaluate().isNotEmpty);
    await _sheet();
    await tester.tap(
      find.descendant(of: _id('projects-offer'), matching: find.byType(ZsButton)).last,
    );
  }

  /// Waits until the creation at [path] ended as a listing, without the time its offer sheet needs to leave.
  Future<void> ended(String path) async {
    final watch = Stopwatch()..start();
    while (!repos.opened.any((repo) => repo.path == path && repo.closed) &&
        watch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(Duration.zero);
    }
    await tester.pump(Duration.zero);
    expect(_id('projects-offer'), findsOneWidget, reason: 'it still leaves');
  }

  /// Closes Projects as its red button does.
  void redButton() =>
      unawaited(tester.state<ProjectsWindowState>(find.byType(ProjectsWindow)).controller.requestClose());

  /// Presses [label] in the leave sheet and lets the sheet go.
  Future<void> press(String label) async {
    await _sheet();
    await tester.tap(find.descendant(of: _id('leave-sheet'), matching: find.widgetWithText(ZsButton, label)));
    await _sheet();
  }

  /// Alternates real time (the settings writes) and pumps until [done] holds; a toast is in then.
  Future<void> settle(ValueGetter<bool> done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Lets the toasts' timers end.
  Future<void> end() async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 16));
    }
  }

  /// Mounts the project window's page, and Projects over it while [registry] has its window. Each has the appearance of
  /// its own window: one of them is active.
  Future<void> _mount(WindowRegistry registry) async {
    addTearDown(projectWindowActive.dispose);
    final Widget home = _component.homePageFactory.create();
    final ProjectsWindow projects = _component.projectsWindowFactory.create(
      onOpened: (_) => windows.close(projectsWindowKey),
    );
    final projectsContent = LeaveSheetHost(
      // The graph's one leave sheet, which the Projects window reports its work to.
      model: projects.work as LeaveSheetModel,
      window: projectsWindowKey,
      child: projects,
    );
    await tester.pumpWidget(
      shellHost(
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[registry, projectWindowActive]),
          builder: (context, _) {
            final bool active = projectWindowActive.value || !projectsOpen;
            return Stack(
              children: <Widget>[
                Positioned.fill(
                  child: ZsRoot(
                    appearance: ZsAppearance(inactive: !active),
                    child: home,
                  ),
                ),
                if (projectsOpen)
                  Center(
                    child: SizedBox(
                      width: 900,
                      height: 640,
                      child: ZsRoot(
                        appearance: ZsAppearance(inactive: active),
                        child: projectsContent,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Finder _id(String identifier) => find.bySemanticsIdentifier(identifier);

  Future<void> _sheet() async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }
}
