// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/projects/project_capsule.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/projects/projects_environment.dart';
import 'package:zanshin/src/features/projects/projects_window.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart' show ProjectConfigFile;
import 'package:zanshin/src/features/window/app_windows.dart' show LeaveKind;
import 'package:zanshin_core/zanshin_core.dart' show ConfigFault, ConfigScope, ZanshinWarning, ZanshinWarningCode;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../catalogue_view_model.dart';
import '../demo_projects_window.dart';

/// The "Projects" folder (Story 11.5): the project capsule in its states, and with the Project menu open — the menu
/// opens after the first frame, as Marionette cannot click it open in a review. Story 11.6 adds the Projects window's
/// content over the demo registry (`demo_projects_window.dart`) at 900 × 640 (680 × 440 for Narrow), scaled down when
/// the panel is smaller; each state is set up once the demo project is open, as Marionette cannot hover, drag a Finder
/// folder or type into the window in a review.
final projectsFolder = WidgetbookFolder(
  name: 'Projects',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Project capsule',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'States',
          builder: (context) => _CapsuleStates(viewModelFactory: catalogueViewModelFactory(_CapsuleStatesModel.new)),
        ),
        WidgetbookUseCase(
          name: 'Menu open',
          builder: (context) =>
              _CapsuleMenuOpen(viewModelFactory: catalogueViewModelFactory(_CapsuleMenuOpenModel.new)),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Projects window',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(name: 'Tree', builder: (context) => const _Sized(DemoProjectsWindow())),
        WidgetbookUseCase(
          name: 'Search',
          builder: (context) => _Sized(DemoProjectsWindow(setup: (state, _) => state.controller.search('backend'))),
        ),
        WidgetbookUseCase(
          name: 'No results',
          builder: (context) => _Sized(DemoProjectsWindow(setup: (state, _) => state.controller.search('zzz'))),
        ),
        WidgetbookUseCase(name: 'Empty', builder: (context) => const _Sized(DemoProjectsWindow(empty: true))),
        WidgetbookUseCase(
          name: 'Narrow',
          builder: (context) => const _Sized(DemoProjectsWindow(), size: Size(680, 440)),
        ),
        WidgetbookUseCase(
          name: 'Convert offer',
          builder: (context) => _Sized(
            DemoProjectsWindow(setup: (state, home) => state.controller.addDirectory(demoGitRepository(home))),
          ),
        ),
        WidgetbookUseCase(
          name: 'Clone form',
          builder: (context) {
            final bool busy = context.knobs.boolean(label: 'busy');
            return _Sized(
              DemoProjectsWindow(
                key: ValueKey<bool>(busy),
                busyClone: busy,
                setup: (state, _) => _openCloneForm(state, busy: busy),
              ),
            );
          },
        ),
        WidgetbookUseCase(
          name: 'Failed clone',
          builder: (context) => const _Sized(DemoProjectsWindow(setup: _failClone)),
        ),
        // The red button and ⌘Q while a clone runs (Marionette cannot press them).
        WidgetbookUseCase(
          name: 'Close prompt',
          builder: (context) => const _Sized(DemoProjectsWindow(busyClone: true, setup: _closeDuringClone)),
        ),
        WidgetbookUseCase(
          name: 'Quit prompt',
          builder: (context) => const _Sized(DemoProjectsWindow(busyClone: true, setup: _quitDuringClone)),
        ),
        // A plain folder added while a clone runs: its offer comes first, and Create asks the leave sheet.
        WidgetbookUseCase(
          name: 'Adding during a clone',
          builder: (context) => const _Sized(DemoProjectsWindow(busyClone: true, setup: _addDuringClone)),
        ),
        WidgetbookUseCase(
          name: 'Broken config file',
          builder: (context) => const _Sized(DemoProjectsWindow(setup: _failOpen)),
        ),
        // Both together are higher than half of the height under the header, so they scroll.
        WidgetbookUseCase(
          name: 'Several messages',
          builder: (context) =>
              const _Sized(DemoProjectsWindow(cloneWarnings: _cloneWarnings, setup: _cloneThenFailOpen)),
        ),
        WidgetbookUseCase(
          name: 'Drop hint',
          builder: (context) => _Sized(DemoProjectsWindow(setup: (state, _) => state.controller.previewDrop())),
        ),
        WidgetbookUseCase(
          name: 'No identity',
          builder: (context) => _Sized(
            DemoProjectsWindow(
              identity: JjIdentity(name: '', email: ''),
            ),
          ),
        ),
        // Story 11.15: Work's row as its name field, and a row in hand over a group.
        WidgetbookUseCase(
          name: 'Rename group',
          builder: (context) => _Sized(DemoProjectsWindow(setup: (state, _) => state.controller.renameGroup('g1'))),
        ),
        WidgetbookUseCase(
          name: 'Moving',
          builder: (context) => _Sized(DemoProjectsWindow(setup: (state, _) => _holdDrag(state))),
        ),
      ],
    ),
  ],
);

/// The demo's capsule over [demoProjects] with [menu], which its caller owns; its rows open nothing.
class DemoCapsule extends StatelessWidget {
  /// The capsule of [project] (null: the first demo project).
  const DemoCapsule({required this.menu, this.project, super.key});

  /// The capsule's menu.
  final ProjectCapsuleMenu menu;

  /// The open project.
  final ProjectEntry? project;

  @override
  Widget build(BuildContext context) =>
      ProjectCapsule(project: project ?? demoProjects.first, recent: demoProjects, onOpen: (_) {}, menu: menu);
}

/// Opens the clone form with jj's URL; when [busy], submits it, so the clone the demo holds keeps running.
void _openCloneForm(ProjectsWindowState state, {required bool busy}) {
  state.controller.openCloneForm(url: 'https://github.com/jj-vcs/jj.git');
  if (busy) {
    unawaited(state.controller.submitClone());
  }
}

/// Clones into a folder of the demo's home that holds a repository: jj refuses it.
void _failClone(ProjectsWindowState state, String home) {
  Directory('$home/jj/.jj').createSync(recursive: true);
  _openCloneForm(state, busy: true);
}

/// Starts a clone the demo holds, then asks to close the window as its red button does: the leave sheet asks.
void _closeDuringClone(ProjectsWindowState state, String _) {
  _openCloneForm(state, busy: true);
  unawaited(state.controller.requestClose());
}

/// Starts a clone the demo holds, then asks to quit as ⌘Q does: the leave sheet asks with the quit's verbs.
void _quitDuringClone(ProjectsWindowState state, String _) {
  _openCloneForm(state, busy: true);
  unawaited(state.widget.windows.mayClose(kind: LeaveKind.quit));
}

/// Starts a clone the demo holds, then adds a plain folder as the folder picker's answer does.
void _addDuringClone(ProjectsWindowState state, String home) {
  _openCloneForm(state, busy: true);
  unawaited(state.controller.addDirectory('$home/code/plain'));
}

/// Reports that the project of [demoBrokenConfigFile] did not open, in jj's words.
void _failOpen(ProjectsWindowState state, String home) {
  final ProjectConfigFile broken = demoBrokenConfigFile(home);
  state.widget.session.reportFailedOpen(
    broken.root,
    ProjectOpenFailed(
      'jj.config_error',
      'Configuration cannot be parsed as TOML document\nCaused by: TOML parse error at line 2, column 6\n  |\n'
          '2 | [user\n  |      ^\nunclosed table, expected `]`\n',
      hints: <String>['Check the config file: ${broken.file}'],
      configFault: ConfigFault(path: broken.file, scope: ConfigScope.repo),
    ),
  );
}

/// jj's warnings about the clone of [_cloneThenFailOpen].
const _cloneWarnings = <ZanshinWarning>[
  ZanshinWarning(
    code: ZanshinWarningCode.gitImportFailed,
    message: 'Failed to import some Git refs:\n  refs/heads/feature/.hidden\n  refs/heads/@',
  ),
  ZanshinWarning(
    code: ZanshinWarningCode.identityMissing,
    message:
        'Name and email not configured. Until configured, your commits will be created with the empty identity, and '
        "can't be pushed to remotes.",
  ),
];

/// Clones jj's repository, which warns, then does as [_failOpen]. Nothing closes the window after the clone here, so its
/// message stays as one about a project that was only listed does in the app.
Future<void> _cloneThenFailOpen(ProjectsWindowState state, String home) async {
  state.controller.openCloneForm(url: 'https://github.com/jj-vcs/jj.git');
  await state.controller.submitClone();
  if (state.mounted) {
    _failOpen(state, home);
  }
}

/// Presses a mouse on the row "workers…" and moves it to the middle of PERSONAL two frames later, never releasing
/// it, so the ghost and the drop look stay on screen (Marionette cannot drag). Nothing happens when a row is missing.
void _holdDrag(ProjectsWindowState state) => _nextFrame(() => _nextFrame(() => _pressAndMove(state)));

/// The held pointer of [_holdDrag].
const _dragPointer = 0x11500;

/// The mouse of [_holdDrag].
const _dragDevice = 0x11500;

/// Runs [then] after the next frame.
void _nextFrame(VoidCallback then) => WidgetsBinding.instance.addPostFrameCallback((_) => then());

/// Presses the mouse on the row "workers…" and moves it to the middle of PERSONAL, never releasing it; nothing happens
/// when [state] is gone or a row is missing.
void _pressAndMove(ProjectsWindowState state) {
  if (!state.mounted) {
    return;
  }
  final Offset? from = _textCentre(state.context, (text) => text.startsWith('workers'));
  final Offset? to = _textCentre(state.context, (text) => text == 'PERSONAL');
  if (from == null || to == null) {
    return;
  }
  final int viewId = View.of(state.context).viewId;
  final GestureBinding gestures = GestureBinding.instance
    ..handlePointerEvent(
      PointerAddedEvent(viewId: viewId, device: _dragDevice, kind: PointerDeviceKind.mouse, position: from),
    )
    ..handlePointerEvent(
      PointerDownEvent(
        viewId: viewId,
        pointer: _dragPointer,
        device: _dragDevice,
        kind: PointerDeviceKind.mouse,
        position: from,
      ),
    );
  Offset last = from;
  for (final at in <Offset>[from + const Offset(0, 6), to, to + const Offset(1, 0)]) {
    // The drag moves its ghost by each event's delta, which a synthesised event must carry itself.
    gestures.handlePointerEvent(
      PointerMoveEvent(
        viewId: viewId,
        pointer: _dragPointer,
        device: _dragDevice,
        kind: PointerDeviceKind.mouse,
        position: at,
        delta: at - last,
      ),
    );
    last = at;
  }
  _releaseWhenGone(state, viewId);
}

/// Once the use case of [state] is gone, cancels the held pointer in view [viewId], so its ghost does not outlive it.
void _releaseWhenGone(ProjectsWindowState state, int viewId) => _nextFrame(() {
  if (state.mounted) {
    _releaseWhenGone(state, viewId);
    return;
  }
  GestureBinding.instance
    ..handlePointerEvent(
      PointerCancelEvent(viewId: viewId, pointer: _dragPointer, device: _dragDevice, kind: PointerDeviceKind.mouse),
    )
    ..handlePointerEvent(PointerRemovedEvent(viewId: viewId, device: _dragDevice, kind: PointerDeviceKind.mouse));
});

/// [child] at [size] (the Projects window's default 900 × 640), centred and scaled down to fit the panel.
class _Sized extends StatelessWidget {
  const _Sized(this.child, {this.size = const Size(900, 640)});

  final Widget child;
  final Size size;

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox.fromSize(size: size, child: child),
    ),
  );
}

/// The demo registry: the open project and four others across the statuses, one without a bookmark (names from the
/// floating export's design/data.js:305-338; Claude's proposal for the demo).
final demoProjects = <ProjectEntry>[
  ProjectEntry(
    path: '/Users/me/code/work/mobile/myapp',
    name: 'MyApp',
    status: ProjectStatus.dirty,
    bookmark: 'feature/new-ui',
    lastOpened: DateTime.utc(2026, 10, 18, 9),
  ),
  ProjectEntry(
    path: '/Users/me/code/work/backend/api-server',
    name: 'api-server',
    status: ProjectStatus.clean,
    bookmark: 'develop',
    lastOpened: DateTime.utc(2026, 10, 18, 8),
  ),
  ProjectEntry(
    path: '/Users/me/code/work/backend/workers',
    name: 'workers',
    status: ProjectStatus.conflict,
    bookmark: 'fix/queue-retries-after-a-dropped-connection',
    lastOpened: DateTime.utc(2026, 10, 17),
  ),
  ProjectEntry(
    path: '/Users/me/code/work/mobile/design-kit',
    name: 'design-kit',
    status: ProjectStatus.stale,
    lastOpened: DateTime.utc(2026, 10, 13),
  ),
  ProjectEntry(
    path: '/Users/me/code/work/infra',
    name: 'infra',
    bookmark: 'main',
    lastOpened: DateTime.utc(2026, 10, 11),
  ),
];

/// Whether [text] is the one looked for.
typedef _TextMatch = bool Function(String text);

/// The global centre of the first [Text] under [root] whose text [matches], or null.
Offset? _textCentre(BuildContext root, _TextMatch matches) {
  Offset? found;
  void visit(Element element) {
    if (found != null) {
      return;
    }
    final Widget widget = element.widget;
    final RenderObject? box = element.renderObject;
    if (widget is Text && matches(widget.data ?? '') && box is RenderBox && box.hasSize) {
      found = box.localToGlobal(box.size.center(Offset.zero));
      return;
    }
    element.visitChildren(visit);
  }

  root.visitChildElements(visit);
  return found;
}

/// The capsule's states: clean, dirty, ahead, behind, diverged, conflict, stale, no status and a name past 220 px.
final _capsuleStates = <ProjectEntry>[
  demoProjects.first.copyWith(status: ProjectStatus.clean),
  demoProjects.first,
  demoProjects.first.copyWith(status: ProjectStatus.ahead),
  demoProjects.first.copyWith(status: ProjectStatus.behind),
  demoProjects.first.copyWith(status: ProjectStatus.diverged),
  demoProjects.first.copyWith(status: ProjectStatus.conflict),
  demoProjects.first.copyWith(status: ProjectStatus.stale),
  // Not redundant: the generated copyWith tells an explicit null from no argument.
  // ignore: avoid_redundant_argument_values
  demoProjects.first.copyWith(status: null),
  demoProjects.first.copyWith(name: 'a-project-whose-name-is-far-too-long-for-the-capsule'),
];

/// The capsule in each of [_capsuleStates].
class _CapsuleStates extends StatelessWidget {
  const _CapsuleStates({required this.viewModelFactory});

  final ViewModelFactory<_CapsuleStatesModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    builder: (context, model, _) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: <Widget>[
          for (final (int i, ProjectEntry project) in _capsuleStates.indexed)
            DemoCapsule(project: project, menu: model.menus[i]),
        ],
      ),
    ),
  );
}

/// One menu for each capsule of [_CapsuleStates].
class _CapsuleStatesModel extends ChangeNotifier {
  final menus = List<ProjectCapsuleMenu>.generate(_capsuleStates.length, (_) => ProjectCapsuleMenu());

  @override
  void dispose() {
    for (final ProjectCapsuleMenu menu in menus) {
      menu.dispose();
    }
    super.dispose();
  }
}

/// The capsule at the bar's PLACE position with the Project menu open.
class _CapsuleMenuOpen extends StatelessWidget {
  const _CapsuleMenuOpen({required this.viewModelFactory});

  final ViewModelFactory<_CapsuleMenuOpenModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) => Align(
      key: model.key,
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(ZsMetrics.of(context).chromeFirstX, ZsMetrics.of(context).chromeBarY, 0, 0),
        child: DemoCapsule(menu: model.menu),
      ),
    ),
  );
}

/// Opens the Project menu after the first frame; [key] gives it the context the menu's position reads its metrics
/// from.
class _CapsuleMenuOpenModel extends ChangeNotifier {
  final GlobalKey key = GlobalKey();
  final menu = ProjectCapsuleMenu();
  var _disposed = false;

  void start() => WidgetsBinding.instance.addPostFrameCallback(_open);

  @override
  void dispose() {
    _disposed = true;
    menu.dispose();
    super.dispose();
  }

  void _open(Duration _) {
    final BuildContext? context = key.currentContext;
    if (!_disposed && context != null) {
      menu.menu.open(position: ProjectCapsule.menuPositionOf(context));
    }
  }
}
