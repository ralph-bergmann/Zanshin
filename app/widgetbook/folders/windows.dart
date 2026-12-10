// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:inject_flutter/inject_flutter.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/graph/active_graph.dart' show ActiveGraph, GraphMenuBinding;
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_preferences.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_source.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/graph/project_files.dart' show DetectEditors;
import 'package:zanshin/src/features/graph/recorded_graph_layout.dart';
import 'package:zanshin/src/features/graph/revset_configs/revset_configs_window.dart';
import 'package:zanshin/src/features/projects/project_registry.dart';
import 'package:zanshin/src/features/projects/project_session.dart';
import 'package:zanshin/src/features/settings/immutable_heads.dart' show RevsetMember;
import 'package:zanshin/src/features/settings/settings_author_fact.dart';
import 'package:zanshin/src/features/settings/settings_config_file_page.dart';
import 'package:zanshin/src/features/settings/settings_general_tab.dart';
import 'package:zanshin/src/features/settings/settings_immutable_page.dart';
import 'package:zanshin/src/features/settings/settings_project_tab.dart';
import 'package:zanshin/src/features/settings/settings_remotes_group.dart';
import 'package:zanshin/src/features/settings/settings_view_model.dart' show SettingsRepoReads, SettingsViewModel;
import 'package:zanshin/src/features/settings/settings_window.dart';
import 'package:zanshin/src/features/settings/settings_window_state.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/features/sync/push_window.dart';
import 'package:zanshin/src/features/sync/sync_model.dart';
import 'package:zanshin/src/features/window/active_window_tracker.dart';
import 'package:zanshin/src/features/window/app_window_actions.dart' show ProjectConfigFile, SettingsTarget;
import 'package:zanshin/src/features/window/app_windows.dart';
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart'
    show
        ConfigScope,
        Remote,
        RevsetCount,
        RevsetCounts,
        TopologyRef,
        TopologyRefKind,
        ZanshinFfiException,
        ZanshinWarning,
        ZanshinWarningCode;
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../catalogue_view_model.dart';
import '../catalogue_window_root.dart';
import '../demo_projects_window.dart';
import '../graph/fake_graph_search_source.dart';
import '../graph/fake_graph_source.dart';
import '../graph/graph_recordings.g.dart';
import 'graph.dart' show catalogueOperationId, recordedLayout, requestedLayout;
import 'shell.dart' show FloatingShellDemo, ShellDemoState;
import 'sync.dart' show demoPushSync;

typedef _ScopeRead<T> = T Function(CatalogueWindows scope);

/// Hands the catalogue's [AppWindows] and its [ActiveWindowTracker] to the use cases that open real windows.
class CatalogueWindows extends InheritedWidget {
  /// Provides [windows] and [tracker] to [child].
  @assistedInject
  const CatalogueWindows({
    @assisted required this.windows,
    @assisted required this.tracker,
    @assisted required super.child,
    @assisted super.key,
  });

  /// The nearest windows (read from callbacks; they never change, so nothing depends on them).
  static AppWindows _of(BuildContext context) => _scope(context, (scope) => scope.windows);

  /// The nearest tracker, read like [_of].
  static ActiveWindowTracker _trackerOf(BuildContext context) => _scope(context, (scope) => scope.tracker);

  // Reads one value off the scope rather than returning the scope itself, which is a widget.
  static T _scope<T>(BuildContext context, _ScopeRead<T> read) {
    final CatalogueWindows? scope = context.getInheritedWidgetOfExactType<CatalogueWindows>();
    assert(scope != null, 'No CatalogueWindows above the catalogue.');
    return read(scope!);
  }

  /// The catalogue process's windows.
  final AppWindows windows;

  /// Which catalogue window is key, for the opened windows' inactive look (Story 11.12).
  final ActiveWindowTracker tracker;

  @override
  bool updateShouldNotify(CatalogueWindows oldWidget) =>
      !identical(windows, oldWidget.windows) || !identical(tracker, oldWidget.tracker);
}

/// The "Windows" folder: use cases that open a real window of their own, as the app's dialog windows do.
///
/// Stories 11.12 (window chrome kinds, dialog windows, the Window scaffold), 11.6 (Projects), 11.7 (Settings) and
/// 10.22 (Configurations) add their windows here. Each window's builder returns a [CatalogueWindowRoot] over its
/// content.
final windowsFolder = WidgetbookFolder(
  name: 'Windows',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Window fill',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Window fill',
          builder: (context) => const Center(child: _OpenWindowFill()),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Window scaffold',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Resizable',
          builder: (context) => const _ScaffoldUseCase(kind: _ScaffoldKind.resizable),
        ),
        WidgetbookUseCase(
          name: 'Content-sized',
          builder: (context) => const _ScaffoldUseCase(kind: _ScaffoldKind.contentSized),
        ),
        WidgetbookUseCase(
          name: 'Floating',
          builder: (context) => const _ScaffoldUseCase(kind: _ScaffoldKind.floating),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Floating shell',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Floating shell',
          builder: (context) => const Center(child: _OpenFloatingShell()),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Projects window',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Projects window',
          builder: (context) => const Center(child: _OpenProjectsWindow()),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Settings window',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Settings window',
          builder: (context) => const Center(child: _OpenSettingsWindow()),
        ),
        WidgetbookUseCase(
          name: "Another project's config file",
          builder: (context) => const Center(child: _OpenSettingsWindow(brokenFile: true)),
        ),
        WidgetbookUseCase(
          name: 'Remotes not read',
          builder: (context) => const Center(child: _OpenSettingsWindow(unreadableRemotes: true)),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Configurations window',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Configurations window',
          builder: (context) => const Center(child: _OpenRevsetConfigsWindow()),
        ),
      ],
    ),
    WidgetbookComponent(
      name: 'Push window',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'Push window',
          builder: (context) => const Center(child: _OpenPushWindow()),
        ),
      ],
    ),
  ],
);

/// Opens [content] in the catalogue window [key] titled [title]: a dialog window of [dialog]'s spec, or a project
/// window of [size] without one; the new window is no descendant of the catalogue's, so it takes the shell theme and
/// the tracker as they are when [context]'s button is pressed.
void _open(
  BuildContext context, {
  required String key,
  required String title,
  required Widget content,
  DialogWindowSpec? dialog,
  Size? size,
}) {
  final ZsShellScope? shell = context.getInheritedWidgetOfExactType<ZsShellScope>();
  final ActiveWindowTracker tracker = CatalogueWindows._trackerOf(context);
  final root = CatalogueWindowRoot(
    windowKey: key,
    tracker: tracker,
    shellTheme: shell?.shellTheme,
    // The use case's theme (the Appearance addon's), not macOS's: a paper use case opens a paper window.
    theme: ZsAppearance.maybeOf(context)?.theme,
    sizeToContent: dialog != null && dialog.size == null,
    child: content,
  );
  unawaited(
    CatalogueWindows._of(context).openOrActivate(
      key: key,
      title: title,
      size: size,
      dialog: dialog,
      builder: (context) => root,
    ),
  );
}

class _OpenWindowFill extends StatelessWidget {
  const _OpenWindowFill();

  /// A resizable dialog window: its first size and its smallest.
  static const _spec = DialogWindowSpec(
    size: Size(560, 360),
    constraints: BoxConstraints(minWidth: 320, minHeight: 200),
  );

  @override
  Widget build(BuildContext context) => ZsButton(
    label: 'Open a window',
    variant: ZsButtonVariant.primary,
    identifier: 'open-window-fill',
    onPressed: () => _open(
      context,
      key: 'widgetbook-window-fill',
      title: 'Window fill',
      dialog: _spec,
      content: const ZsWindowFill(child: Center(child: Text('A window on ZsWindowFill'))),
    ),
  );
}

/// The Window scaffold's three native modes (Story 11.12 items 2, 3, 6, 8).
enum _ScaffoldKind {
  /// Titled | Closable | Resizable, the full frame remembered.
  resizable(
    title: 'Resizable',
    key: 'widgetbook-window-scaffold-resizable',
    spec: DialogWindowSpec(
      size: Size(720, 480),
      constraints: BoxConstraints(minWidth: 560, minHeight: 320),
    ),
  ),

  /// Titled | Closable, 620 wide, the height following the content up to 740, only the position remembered with
  /// its top edge held (Settings' shape, DS readme.md:189). No minimum (see `DialogWindowSpec.size`): the scaffold's
  /// stretched column takes the 620.
  contentSized(
    title: 'Content-sized',
    key: 'widgetbook-window-scaffold-content-sized',
    spec: DialogWindowSpec(
      constraints: BoxConstraints(maxWidth: 620, maxHeight: 740),
      resizable: false,
      frame: WindowFrameMode.position,
    ),
  ),

  /// Resizable and floating while Zanshin is active (Configurations' level, decision 16.19).
  floating(
    title: 'Floating',
    key: 'widgetbook-window-scaffold-floating',
    spec: DialogWindowSpec(
      size: Size(520, 340),
      constraints: BoxConstraints(minWidth: 400, minHeight: 260),
      level: WindowLevel.floatingWhileActive,
    ),
  );

  const _ScaffoldKind({required this.title, required this.key, required this.spec});

  /// The use case's and the window's title.
  final String title;

  /// The window's key, its frame key.
  final String key;

  /// The window.
  final DialogWindowSpec spec;
}

/// A Window scaffold use case: the button that opens the real window and, below it, the same scaffold in a panel of
/// the window's size, which follows the Appearance addon (theme, inactive) for the comparison with the DS window card.
class _ScaffoldUseCase extends StatelessWidget {
  const _ScaffoldUseCase({required this.kind});

  final _ScaffoldKind kind;

  @override
  Widget build(BuildContext context) {
    final Size? size = kind.spec.size;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: <Widget>[
          ZsButton(
            label: 'Open the ${kind.title.toLowerCase()} window',
            variant: ZsButtonVariant.primary,
            identifier: 'open-${kind.key.substring('widgetbook-'.length)}',
            onPressed: () => _open(
              context,
              key: kind.key,
              title: kind.title,
              dialog: kind.spec,
              content: _ScaffoldDemo(kind: kind),
            ),
          ),
          SizedBox(
            width: size?.width ?? kind.spec.constraints.maxWidth,
            height: size?.height,
            child: _ScaffoldDemo(kind: kind),
          ),
        ],
      ),
    );
  }
}

/// The window content of a Window scaffold use case.
// WHY: owns the text controllers of its search field and text field.
// ignore: extra_lints/avoid_stateful_widget
class _ScaffoldDemo extends StatefulWidget {
  const _ScaffoldDemo({required this.kind});

  final _ScaffoldKind kind;

  @override
  State<_ScaffoldDemo> createState() => _ScaffoldDemoState();
}

class _ScaffoldDemoState extends State<_ScaffoldDemo> {
  final _search = ZsTextEditingController();
  final _note = ZsTextEditingController();
  var _tab = 'general';
  var _moreRows = false;

  @override
  void dispose() {
    _search.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (widget.kind) {
    _ScaffoldKind.resizable => ZsWindowScaffold(
      title: widget.kind.title,
      header: <Widget>[
        SizedBox(
          width: 200,
          child: ZsSearchField(controller: _search, placeholder: 'Search…', identifier: 'scaffold-search'),
        ),
        ZsButton(
          label: 'Add',
          variant: ZsButtonVariant.primary,
          size: ZsButtonSize.md,
          icon: ZI.plus,
          identifier: 'scaffold-primary',
          onPressed: () {},
        ),
      ],
      body: _NoteBody(note: _note),
    ),
    _ScaffoldKind.contentSized => ZsWindowScaffold(
      title: 'General',
      titleHidden: true,
      align: ZsWindowHeaderAlign.center,
      header: <Widget>[
        ZsSegmented<String>(
          variant: ZsSegmentedVariant.tabs,
          label: 'Scope',
          identifier: 'scaffold-tabs',
          segments: const <ZsSegment<String>>[
            ZsSegment<String>(value: 'general', label: 'General'),
            ZsSegment<String>(value: 'project', label: 'Project'),
          ],
          value: _tab,
          onChanged: (tab) => setState(() => _tab = tab),
        ),
      ],
      body: _RowsBody(moreRows: _moreRows, onMoreRows: (more) => setState(() => _moreRows = more)),
    ),
    _ScaffoldKind.floating => ZsWindowScaffold(
      title: widget.kind.title,
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Floats above the other windows while Zanshin is active, and drops back when it resigns.'),
        ),
      ),
    ),
  };
}

/// The resizable scaffold's body: a text field on [note] that takes typed input.
class _NoteBody extends StatelessWidget {
  const _NoteBody({required this.note});

  final ZsTextEditingController note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: <Widget>[
        const Text('A text field in a window that is not the catalogue takes typed input.'),
        SizedBox(
          width: 320,
          child: ZsTextField(
            controller: note,
            placeholder: 'Type here',
            label: 'Note',
            identifier: 'scaffold-text-field',
          ),
        ),
      ],
    ),
  );
}

/// The content-sized scaffold's body: two rows, or eight with [moreRows], which the switch sets through
/// [onMoreRows].
class _RowsBody extends StatelessWidget {
  const _RowsBody({required this.moreRows, required this.onMoreRows});

  final bool moreRows;
  final ValueChanged<bool> onMoreRows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: <Widget>[
        Row(
          spacing: 12,
          children: <Widget>[
            const Expanded(child: Text('More rows — the height follows, the top edge stays')),
            ZsSwitch(value: moreRows, label: 'More rows', identifier: 'scaffold-more-rows', onChanged: onMoreRows),
          ],
        ),
        for (var i = 1; i <= (moreRows ? 8 : 2); i++) Text('Row $i'),
      ],
    ),
  );
}

/// Opens Story 11.3's floating shell with a demo island in every slot in a real 1440 × 900 window, resizable down to
/// the project window's 880 × 560 minimum (decision 16.37, `defaultWindowConstraints`), so a reviewer drags it through
/// the collapse widths. Its [CatalogueWindowRoot] lays the shell out on the window's chrome report: the measured
/// traffic-light block, and full screen.
class _OpenFloatingShell extends StatelessWidget {
  const _OpenFloatingShell();

  static const _size = Size(1440, 900);

  @override
  Widget build(BuildContext context) => ZsButton(
    label: 'Open the floating shell',
    variant: ZsButtonVariant.primary,
    identifier: 'open-floating-shell',
    onPressed: () => _open(
      context,
      key: 'widgetbook-floating-shell',
      title: 'Floating shell',
      size: _size,
      content: const FloatingShellDemo(state: ShellDemoState.slots),
    ),
  );
}

/// Opens Story 11.6's Projects window content over the demo registry in a real dialog window with the app's own
/// spec ([projectsWindowSpec]: 900 × 640, resizable down to 680 × 440), so a reviewer drags it through the narrow
/// header, a Finder folder onto it and presses Add directory for the real folder picker.
class _OpenProjectsWindow extends StatelessWidget {
  const _OpenProjectsWindow();

  @override
  Widget build(BuildContext context) => ZsButton(
    label: 'Open the Projects window',
    variant: ZsButtonVariant.primary,
    identifier: 'open-projects-window',
    onPressed: () => _open(
      context,
      key: 'widgetbook-projects-window',
      title: projectsWindowTitle,
      dialog: projectsWindowSpec,
      content: const DemoProjectsWindow(),
    ),
  );
}

/// Opens the Settings window over the demo project (a temp-folder settings store, an in-memory jj config, two remotes, a
/// few bookmarks) in a real dialog window with the app's spec ([settingsWindowSpec]: 620 wide, the height following the
/// tab up to 740) on the content-sized root; with [brokenFile] on the config file of [demoBrokenConfigFile], a project
/// that is not open; with [unreadableRemotes] on the Project tab while jj refuses to read the remotes.
class _OpenSettingsWindow extends StatelessWidget {
  const _OpenSettingsWindow({this.brokenFile = false, this.unreadableRemotes = false});

  static const _key = 'widgetbook-settings';

  final bool brokenFile;
  final bool unreadableRemotes;

  @override
  Widget build(BuildContext context) => ZsButton(
    label: 'Open the Settings window',
    variant: ZsButtonVariant.primary,
    identifier: 'open-settings-window',
    onPressed: () => _open(
      context,
      key: _key,
      title: platformStrings().settingsWindowTitle,
      dialog: settingsWindowSpec,
      content: _DemoSettingsWindow(
        windows: CatalogueWindows._of(context),
        windowKey: _key,
        viewModelFactory: catalogueViewModelFactory(
          () => _DemoSettingsModel(brokenFile: brokenFile, unreadableRemotes: unreadableRemotes),
        ),
      ),
    ),
  );
}

/// The Settings window's repository reads over fixed demo answers; the remote verbs change an in-memory list of the
/// DS card's three remotes (`upstream` with a push URL, `mirror` with a credential) and refuse as jj does. With
/// [unreadableRemotes] jj refuses to read the list.
class _DemoSettingsReads implements SettingsRepoReads {
  _DemoSettingsReads({required this.unreadableRemotes});

  static RevsetMember _tag(String name) => RevsetMember(
    refs: <TopologyRef>[
      TopologyRef(
        node: 0,
        kind: TopologyRefKind.tag,
        name: name,
        remote: null,
        synced: true,
        conflicted: false,
        tracked: false,
      ),
    ],
  );

  final bool unreadableRemotes;

  final _remotes = <Remote>[
    const Remote(name: 'origin', url: 'git@github.com:ralph/myapp.git', pushUrl: null),
    const Remote(
      name: 'upstream',
      url: 'https://github.com/acme-platform/myapp-monorepo-with-a-rather-long-name.git',
      pushUrl: 'git@github.com:ralph/myapp-monorepo-with-a-rather-long-name.git',
    ),
    const Remote(name: 'mirror', url: 'https://ralph:secret@git.example.com/team/myapp.git', pushUrl: null),
  ];

  @override
  Future<List<Remote>> remotes() async => unreadableRemotes
      ? throw const ZanshinFfiException('jj.config_error', 'Failed to parse template')
      : List<Remote>.of(_remotes);

  @override
  Future<List<ZanshinWarning>> remoteAdd({required String name, required String url, String? pushUrl}) async {
    _check(name);
    final warnings = <ZanshinWarning>[
      for (final Remote remote in _remotes)
        if (remote.url == url || remote.pushUrl == url)
          ZanshinWarning(
            code: ZanshinWarningCode.remoteUrlDuplicate,
            message: 'Remote ${remote.name} already uses the same URL.',
          ),
    ];
    _remotes.add(Remote(name: name, url: url, pushUrl: pushUrl == url ? null : pushUrl));
    return warnings;
  }

  @override
  Future<List<ZanshinWarning>> remoteRename(String oldName, String newName) async {
    _check(newName);
    final int index = _index(oldName);
    final Remote remote = _remotes[index];
    _remotes[index] = Remote(name: newName, url: remote.url, pushUrl: remote.pushUrl);
    return const <ZanshinWarning>[];
  }

  @override
  Future<List<ZanshinWarning>> remoteSetUrl({required String name, String? url, String? pushUrl}) async {
    final int index = _index(name);
    final Remote remote = _remotes[index];
    final String? fetch = url ?? remote.url;
    final String? push = pushUrl ?? remote.pushUrl;
    _remotes[index] = Remote(name: name, url: fetch, pushUrl: push == fetch ? null : push);
    return const <ZanshinWarning>[];
  }

  @override
  Future<List<ZanshinWarning>> remoteRemove(String name) async {
    final int index = _index(name);
    // jj refuses a remote with a push URL: a git key it doesn't manage.
    if (_remotes[index].pushUrl != null) {
      throw ZanshinFfiException(
        'jj.remote_nonstandard_config',
        "$name\nGit remote named '${jjRefSymbol(name)}' has nonstandard configuration",
      );
    }
    _remotes.removeAt(index);
    return const <ZanshinWarning>[];
  }

  @override
  Future<List<String>> defaultFetchRemotes() async => const <String>['origin'];

  @override
  Future<List<String>> defaultPushRemotes() async => const <String>['origin'];

  @override
  Future<List<String>> remoteBookmarks(String remote) async => const <String>['main', 'release/1.5.x'];

  @override
  Future<List<String>> localBookmarks() async => const <String>['develop', 'main', 'release/1.1.0-rc1'];

  @override
  Future<RevsetCounts> revsetCounts(List<String> expressions, {required int cap}) async => RevsetCounts(
    <RevsetCount>[for (final _ in expressions) const RevsetCount(n: 14, capped: false, error: null)],
    const <ZanshinWarning>[],
  );

  // The DS card's matches: tags v1.0.0 and v1.4.2, release/1.5.x@origin untracked, heads main · v1.0.0 · v1.4.2; then
  // a divergent head without a name.
  @override
  Future<List<RevsetMember>> revsetMembers(String revset) async => switch (revset) {
    'tags()' => <RevsetMember>[_tag('v1.0.0'), _tag('v1.4.2')],
    'untracked_remote_bookmarks()' => const <RevsetMember>[
      RevsetMember(
        refs: <TopologyRef>[
          TopologyRef(
            node: 0,
            kind: TopologyRefKind.bookmark,
            name: 'release/1.5.x',
            remote: 'origin',
            synced: false,
            conflicted: false,
            tracked: false,
          ),
        ],
      ),
    ],
    'immutable_heads()' => <RevsetMember>[
      const RevsetMember(
        refs: <TopologyRef>[
          TopologyRef(
            node: 0,
            kind: TopologyRefKind.bookmark,
            name: 'main',
            remote: null,
            synced: true,
            conflicted: false,
            tracked: false,
          ),
        ],
      ),
      _tag('v1.0.0'),
      _tag('v1.4.2'),
      const RevsetMember(changeId: ZsChangeId('xsytzwlpqyyrxxym', prefix: 2, offset: 1)), // l10n-ignore: demo data
    ],
    _ => const <RevsetMember>[],
  };

  bool _has(String name) => _remotes.any((remote) => remote.name == name);

  void _check(String name) {
    if (name == 'git') {
      throw const ZanshinFfiException(
        'jj.invalid_input',
        "Git remote named 'git' is reserved for local Git repository",
      );
    }
    if (_has(name)) {
      // As Rust sends it: the name, then jj's message.
      throw ZanshinFfiException('jj.remote_exists', "$name\nGit remote named '${jjRefSymbol(name)}' already exists");
    }
  }

  int _index(String name) {
    final int index = _remotes.indexWhere((remote) => remote.name == name);
    return index >= 0
        ? index
        : throw ZanshinFfiException('jj.remote_not_found', "$name\nNo git remote named '${jjRefSymbol(name)}'");
  }
}

/// The Settings window over the demo project.
class _DemoSettingsWindow extends StatelessWidget {
  const _DemoSettingsWindow({required this.windows, required this.windowKey, required this.viewModelFactory});

  final AppWindows windows;
  final String windowKey;
  final ViewModelFactory<_DemoSettingsModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final SettingsViewModel? viewModel = model.viewModel;
      if (viewModel == null) {
        return const SizedBox(width: 620, height: 120);
      }
      return SettingsWindow(
        state: model.state,
        windows: windows,
        windowKey: windowKey,
        viewModel: viewModel,
        configFilePages: const _ConfigFilePages(),
        generalTabs: const _GeneralTabs(),
        immutablePages: const _ImmutablePages(),
        projectTabs: const _ProjectTabs(),
      );
    },
  );
}

// The Settings window's page factories, built by hand as the app's graph builds them.

class _ConfigFilePages implements SettingsConfigFilePageFactory {
  const _ConfigFilePages();

  @override
  SettingsConfigFilePage create({
    required SettingsViewModel vm,
    required ConfigScope scope,
    required String back,
    required VoidCallback onBack,
    required ValueChanged<bool> onEditing,
    ProjectConfigFile? projectFile,
    Key? key,
  }) => SettingsConfigFilePage(
    vm: vm,
    scope: scope,
    back: back,
    onBack: onBack,
    onEditing: onEditing,
    projectFile: projectFile,
    key: key,
  );
}

class _GeneralTabs implements SettingsGeneralTabFactory {
  const _GeneralTabs();

  @override
  SettingsGeneralTab create({required SettingsViewModel vm, DetectEditors? editors, Key? key}) =>
      SettingsGeneralTab(vm: vm, authorFacts: const _AuthorFacts(), editors: editors, key: key);
}

class _ImmutablePages implements SettingsImmutablePageFactory {
  const _ImmutablePages();

  @override
  SettingsImmutablePage create({
    required SettingsViewModel vm,
    required String project,
    required VoidCallback onBack,
    Key? key,
  }) => SettingsImmutablePage(vm: vm, project: project, onBack: onBack, key: key);
}

class _ProjectTabs implements SettingsProjectTabFactory {
  const _ProjectTabs();

  @override
  SettingsProjectTab create({required SettingsViewModel vm, required VoidCallback onImmutableCommits, Key? key}) =>
      SettingsProjectTab(
        vm: vm,
        onImmutableCommits: onImmutableCommits,
        remotesGroups: const _RemotesGroups(),
        authorFacts: const _AuthorFacts(),
        key: key,
      );
}

class _AuthorFacts implements SettingsAuthorFactFactory {
  const _AuthorFacts();

  @override
  SettingsAuthorFact create({required SettingsViewModel vm, Key? key}) => SettingsAuthorFact(vm: vm, key: key);
}

class _RemotesGroups implements SettingsRemotesGroupFactory {
  const _RemotesGroups();

  @override
  SettingsRemotesGroup create({required SettingsViewModel vm, required List<Widget> children, Key? key}) =>
      SettingsRemotesGroup(vm: vm, key: key, children: children);
}

/// The Settings demo's temp folder, window state, graph, session and view model.
class _DemoSettingsModel extends ChangeNotifier {
  _DemoSettingsModel({required this.brokenFile, required this.unreadableRemotes});

  /// Whether the window starts on [demoBrokenConfigFile].
  final bool brokenFile;

  /// Whether the window starts on the Project tab, with `git.fetch` set and remotes jj refuses to read.
  final bool unreadableRemotes;
  late final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_settings');
  late final String _home = _dir.resolveSymbolicLinksSync();
  final state = SettingsWindowState();
  final _graph = ActiveGraph();
  final _codeFonts = InstalledCodeFonts();
  ProjectSession? _session;
  SettingsViewModel? viewModel;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _session?.dispose();
    _graph.dispose();
    _codeFonts.dispose();
    state.dispose();
    try {
      _dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A write still under way; the temp folder goes with the system's clean-up.
    }
    super.dispose();
  }

  void start() => unawaited(_load());

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    unawaited(
      store
          .update((settings) => settings.copyWith(projects: demoProjectsSettings(_home)))
          .onError<FileSystemException>((_, _) {}),
    );
    if (_disposed) {
      return;
    }
    final session = ProjectSession(registry: ProjectRegistry(store), repos: DemoProjectRepos(_home));
    _session = session;
    final environment = DemoProjectsEnvironment(_home);
    if (unreadableRemotes) {
      environment.config[ConfigScope.repo]!['git.fetch'] = '"origin"';
    }
    viewModel = SettingsViewModel.withReads(
      store: store,
      environment: environment,
      session: session,
      graph: _graph,
      codeFonts: _codeFonts,
      readsOf: (_) => _DemoSettingsReads(unreadableRemotes: unreadableRemotes),
    );
    if (brokenFile) {
      state.showProjectFile(demoBrokenConfigFile(_home));
    }
    notifyListeners();
    await session.open(demoOpenProject(_home));
    if (unreadableRemotes && !_disposed) {
      state
        ..projectOpen = true
        ..show(SettingsTarget.project);
    }
  }
}

/// Opens Story 10.22's jj log Configurations window over two demo configurations (a temp-folder settings store, no
/// project: no count, `mine()` without an email) in a real dialog window with the app's spec
/// ([revsetConfigsWindowSpec]: 880 × 580, down to 820 × 460, floating while active).
class _OpenRevsetConfigsWindow extends StatelessWidget {
  const _OpenRevsetConfigsWindow();

  static const _key = 'widgetbook-revset-configs';

  @override
  Widget build(BuildContext context) => ZsButton(
    label: 'Open the Configurations window',
    variant: ZsButtonVariant.primary,
    identifier: 'open-revset-configs-window',
    onPressed: () => _open(
      context,
      key: _key,
      title: platformStrings().revsetConfigsTitle,
      dialog: revsetConfigsWindowSpec,
      content: _DemoRevsetConfigsWindow(
        windows: CatalogueWindows._of(context),
        windowKey: _key,
        viewModelFactory: catalogueViewModelFactory(_DemoRevsetConfigsModel.new),
      ),
    ),
  );
}

/// Opens Story 11.31's Push window over the Push sheet's demo plans (sync.dart) in a real dialog window with the app's
/// spec ([pushWindowSpec]: 560 wide, its height following the list, down to 560 × 360, floating while active).
class _OpenPushWindow extends StatelessWidget {
  const _OpenPushWindow();

  static const _key = 'widgetbook-push';

  @override
  Widget build(BuildContext context) => ZsButton(
    label: 'Open the Push window',
    variant: ZsButtonVariant.primary,
    identifier: 'open-push-window',
    onPressed: () => _open(
      context,
      key: _key,
      title: platformStrings().pushSheetTitle,
      dialog: pushWindowSpec,
      content: _DemoPushWindow(
        windows: CatalogueWindows._of(context),
        windowKey: _key,
        viewModelFactory: catalogueViewModelFactory(_DemoPushModel.new),
      ),
    ),
  );
}

/// The Push window over a demo sync with its sheet open, bound like the project window's.
class _DemoPushWindow extends StatelessWidget {
  const _DemoPushWindow({required this.windows, required this.windowKey, required this.viewModelFactory});

  final AppWindows windows;
  final String windowKey;
  final ViewModelFactory<_DemoPushModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final SettingsStore? store = model.store;
      return store == null
          ? const SizedBox(width: 560, height: 360)
          : PushWindow(graph: model.graph, windows: windows, settings: store, windowKey: windowKey);
    },
  );
}

/// The Push demo's temp folder, settings store, sync with its open sheet, and the binding the window reads it from.
class _DemoPushModel extends ChangeNotifier {
  late final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_push');
  final graph = ActiveGraph();
  final _model = GraphViewModel();
  final _toasts = ShellToasts();
  SettingsStore? store;
  GraphPreferences? _preferences;
  SyncModel? _sync;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    graph.value = null;
    _sync?.dispose();
    _preferences?.dispose();
    _model.dispose();
    _toasts.dispose();
    graph.dispose();
    try {
      _dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A write still under way; the temp folder goes with the system's clean-up.
    }
    super.dispose();
  }

  void start() => unawaited(_load());

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    if (_disposed) {
      return;
    }
    final preferences = GraphPreferences(store);
    final sync = SyncModel(
      sync: demoPushSync(),
      graph: _model,
      toasts: _toasts,
      pollSetting: () => RemotePollSetting.off,
      changeTarget: () => (shown: const ZsChangeId('@'), rev: '@'),
    );
    _preferences = preferences;
    _sync = sync;
    await sync.reloadRemotes();
    if (_disposed) {
      return;
    }
    sync.openPush();
    graph.value = GraphMenuBinding(model: _model, preferences: preferences, sync: sync);
    this.store = store;
    notifyListeners();
  }
}

/// The Configurations window over a temp-folder settings store holding two demo configurations, bound to a graph on
/// the catalogue's fake sources so its preview counts ("N of M changes match").
class _DemoRevsetConfigsWindow extends StatelessWidget {
  const _DemoRevsetConfigsWindow({required this.windows, required this.windowKey, required this.viewModelFactory});

  final AppWindows windows;
  final String windowKey;
  final ViewModelFactory<_DemoRevsetConfigsModel> viewModelFactory;

  @override
  Widget build(BuildContext context) => viewModelFactory(
    init: (model) => model.start(),
    builder: (context, model, _) {
      final SettingsStore? store = model.store;
      return store == null
          ? const SizedBox.expand()
          : RevsetConfigsWindow(
              settings: store,
              graph: model.graph,
              windows: windows,
              windowKey: windowKey,
              openUrl: (_) async {},
            );
    },
  );
}

/// The Configurations demo's temp folder, settings store and graph wiring.
class _DemoRevsetConfigsModel extends ChangeNotifier {
  static const _settings = GraphSettings(
    revsetConfigs: <RevsetConfiguration>[
      RevsetConfiguration(
        id: 'c-mine',
        name: 'My open work',
        rules: <RevsetRule>[
          RevsetRule(fn: RevsetRuleFunction.mine),
          RevsetRule(fn: RevsetRuleFunction.files, mode: RevsetRuleMode.glob, value: '*.lock', not: true),
        ],
      ),
      RevsetConfiguration(
        id: 'c-lena',
        name: 'Lena or fixes',
        op: RevsetCombine.or,
        rules: <RevsetRule>[
          RevsetRule(fn: RevsetRuleFunction.author, value: 'lena', ci: true),
          RevsetRule(fn: RevsetRuleFunction.subject, mode: RevsetRuleMode.regex, value: '^fix'),
        ],
      ),
      RevsetConfiguration(
        id: 'c-stack',
        name: 'My stack, no conflicts',
        rules: <RevsetRule>[
          RevsetRule(fn: RevsetRuleFunction.revset, value: 'trunk()..@'),
          RevsetRule(fn: RevsetRuleFunction.revset, value: 'conflicts()', not: true),
        ],
      ),
    ],
    revsetDefault: 'c-mine',
  );

  late final Directory _dir = Directory.systemTemp.createTempSync('zanshin_catalogue_configurations');
  final graph = ActiveGraph();
  SettingsStore? store;
  GraphViewModel? _model;
  GraphSearchController? _search;
  GraphPreferences? _preferences;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    graph.value = null;
    _preferences?.dispose();
    _search?.dispose();
    _model?.dispose();
    graph.dispose();
    try {
      _dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A write still under way; the temp folder goes with the system's clean-up.
    }
    super.dispose();
  }

  void start() => unawaited(_load());

  Future<void> _load() async {
    final SettingsStore store = await SettingsStore.load(File('${_dir.path}/settings.json'));
    // The demo's writes go to the temp folder; a failed one changes nothing the demo shows.
    unawaited(store.update((s) => s.copyWith(graph: _settings)).onError<FileSystemException>((_, _) {}));
    if (_disposed) {
      return;
    }
    // The graph demo's wiring (graph.dart, "Floating shell / Controls"), without its verbs and inspector.
    final model = GraphViewModel();
    final search = GraphSearchController(
      model: model,
      source: FakeGraphSearchSource(
        () => requestedLayout(
          'design-all',
          GraphRequest(
            revset: 'all()',
            prioritize: FakeGraphSource.defaults.logGraphPrioritize,
            shortPrefixes: FakeGraphSource.defaults.shortPrefixes,
            anchors: const <String>[],
            utcOffsetMin: 0,
          ),
        ),
      ),
      store: MemoryGraphSearchStore(),
    );
    // The window shows no graph; the preview's "of M" is the layout's `|all()|`, which the recordings do not carry.
    const options = GraphViewOptions();
    final (String input, String output) = graphRecordings['design-default ${options.layout.name}']!;
    final layout = RecordedGraphLayout.fromSpec(
      input,
      output,
      operationId: catalogueOperationId,
      totalCount: recordedLayout('design-all', options, inlineContent: false).nodeCount,
    );
    final preferences = GraphPreferences(store)..init(model, FakeGraphSource((_) => layout), revset: search.revset);
    this.store = store;
    _model = model;
    _search = search;
    _preferences = preferences;
    graph.value = GraphMenuBinding(model: model, preferences: preferences, search: search);
    notifyListeners();
  }
}
