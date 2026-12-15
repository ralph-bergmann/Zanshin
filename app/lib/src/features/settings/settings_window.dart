// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation imports
// (https://github.com/flutter/flutter/issues/30701): the dialog controller.
// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:flutter/src/widgets/_window.dart' show DialogWindowController;
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show ConfigScope;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_layout.dart' show shownRefName;
import '../projects/project_window_title.dart';
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;
import '../window/app_window_actions.dart' show ProjectConfigFile;
import '../window/app_windows.dart';
import 'height_following_window.dart';
import 'settings_config_file_page.dart';
import 'settings_general_tab.dart';
import 'settings_height_follower.dart';
import 'settings_immutable_page.dart';
import 'settings_page.dart' show settingsNameSpan;
import 'settings_project_tab.dart';
import 'settings_view_model.dart';
import 'settings_window_state.dart';

part 'settings_window.factory.dart';

/// The Settings window's content (Story 11.7; DS ui_kits/desktop/dialogs.jsx:206-261, components/window): window-agnostic,
/// hosted by the coordinator in the parentless, content-sized `settings` dialog window.
///
/// - **Header:** the tabs `[⚙ General | <project>]` centred, the title hidden; the window's title (Window menu,
///   Mission Control) is "‹project› Settings" while a project's settings show, else "Settings". Project is disabled
///   with "Open a project first" while no project is open.
/// - **Body:** the scope line (where the tab's jj settings go, from `jj config path`, and " · Edit…" opening the tab's
///   Config file page, Story 11.19), the tab's groups — or its page — scrolling, then the footer pointing at View
///   options. The Config file page takes the window's height and scrolls inside its editor.
/// - **Size** (Story 11.19): the window is resizable; until the user resizes or zooms it, its height follows the shown
///   tab (at most 740, at least 420; [SettingsHeightFollower]); on a display too low for that the footer stays in the
///   window and the body scrolls. Afterwards it keeps its size and the body fills it.
/// - **Leaving:** the red button and ⌘W run the close handler, which asks first while the Config file page has edits
///   (the Discard sheet; also on closing the project or quitting, an [AppWindows] close guard), then writes a pending
///   valid text field; Esc does nothing (changes apply at once).
///
/// Identifiers: `settings-window` (also the content's key), `settings-tabs`, and the rows' `settings-*`.
// WHY: Flutter needs a State for the body's ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class SettingsWindow extends StatefulWidget {
  /// The content showing [state] through [viewModel], which it disposes; [windowKey] defaults to [settingsWindowKey].
  @assistedInject
  const SettingsWindow({
    required this.windows,
    required this.state,
    required this.viewModel,
    required this.configFilePages,
    required this.generalTabs,
    required this.immutablePages,
    required this.projectTabs,
    @assisted String? windowKey,
    @assisted super.key,
  }) : windowKey = windowKey ?? settingsWindowKey;

  /// The tab and page shown.
  final SettingsWindowState state;

  /// The app's windows (the close handler).
  final AppWindows windows;

  /// The window's key.
  final String windowKey;

  /// The window's data and writes.
  final SettingsViewModel viewModel;

  /// Creates the Config file page.
  final SettingsConfigFilePageFactory configFilePages;

  /// Creates the General tab.
  final SettingsGeneralTabFactory generalTabs;

  /// Creates the Immutable commits page.
  final SettingsImmutablePageFactory immutablePages;

  /// Creates the Project tab.
  final SettingsProjectTabFactory projectTabs;

  @override
  State<SettingsWindow> createState() => SettingsWindowContentState();
}

/// The content's state; [controller] for tests.
class SettingsWindowContentState extends State<SettingsWindow> {
  final _scroll = ScrollController();

  /// What the content does beside showing it; created in [initState], disposed in [dispose].
  @visibleForTesting
  late final SettingsWindowController controller;

  @override
  void initState() {
    super.initState();
    controller = SettingsWindowController._(
      windows: widget.windows,
      windowKey: widget.windowKey,
      state: widget.state,
      viewModel: widget.viewModel,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[widget.state, widget.viewModel, controller]),
    builder: (context, _) => _SettingsContent(window: widget, controller: controller, scroll: _scroll),
  );
}

/// The window's title, which tells it apart from the project window in the Window menu: "‹[project]› Settings" while a
/// project's settings show, else "Settings".
String settingsWindowTitleFor(AppLocalizations s, String? project) =>
    project == null ? s.settingsWindowTitle : s.settingsWindowTitleProject(project);

/// The window's content for its tab and page: the title, the scaffold with the shown page, and the sheets over it.
class _SettingsContent extends StatelessWidget {
  const _SettingsContent({required this.window, required this.controller, required this.scroll});

  final SettingsWindow window;
  final SettingsWindowController controller;

  /// The body's scroll position, owned by the content's state.
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final SettingsWindowState state = window.state;
    final SettingsViewModel vm = window.viewModel;
    final String? project = vm.projectName;
    final bool onProject = state.tab == SettingsTab.project && project != null;
    final onConfig = state.page == SettingsPage.configFile;
    final bool onPage = onProject && state.page == SettingsPage.immutableCommits;
    final String? tabProject = onProject ? project : null;
    final ProjectConfigFile? file = state.projectFile;
    final String? filePath = file?.file ?? (onProject ? vm.repoPath : vm.userPath);
    final String? scopeProject = file?.name ?? tabProject;
    final String title = settingsWindowTitleFor(s, scopeProject);
    // Keyed by the project too: a switch disposes the old project's fields, pending edits included, so none
    // writes into the new project's config. The controller starts the page's choices in the view model over on
    // the same key.
    final Widget page = KeyedSubtree(
      key: ValueKey<Object>(controller._pageShown),
      child: _TabContent(window: window, project: tabProject, onConfig: onConfig, onPage: onPage),
    );
    return ProjectWindowTitle(
      title: title,
      child: Semantics(
        identifier: 'settings-window',
        container: true,
        child: KeyedSubtree(
          key: const ValueKey<String>('settings-window'),
          child: NaturalHeight(
            measuring: controller.measuring,
            limited: controller.limited,
            onHeight: controller.contentHeight,
            child: _SettingsStack(
              controller: controller,
              vm: vm,
              state: state,
              title: title,
              project: project,
              onProject: onProject,
              lead: scopeProject == null
                  ? settingsNameSpan(context, s.settingsScopeGeneral(toastSlot(0)), mainWindowTitle)
                  : settingsNameSpan(context, s.settingsScopeProject(toastSlot(0)), scopeProject),
              path: filePath,
              onConfig: onConfig,
              scroll: scroll,
              page: page,
            ),
          ),
        ),
      ),
    );
  }
}

/// The shown page: the Config file page, the General tab, the Immutable commits page or the Project tab.
class _TabContent extends StatelessWidget {
  const _TabContent({required this.window, required this.project, required this.onConfig, required this.onPage});

  final SettingsWindow window;

  /// The open project's name while its tab shows, else null.
  final String? project;
  final bool onConfig;

  /// Whether the Project tab shows the Immutable commits page.
  final bool onPage;

  @override
  Widget build(BuildContext context) {
    final SettingsWindowState state = window.state;
    final SettingsViewModel vm = window.viewModel;
    final String? project = this.project;
    if (onConfig) {
      final ProjectConfigFile? file = state.projectFile;
      return window.configFilePages.create(
        vm: vm,
        scope: project != null || file != null ? ConfigScope.repo : ConfigScope.user,
        back: project ?? context.l10n.settingsTabGeneral,
        onBack: state.closePage,
        onEditing: (editing) {
          state.editing = editing;
          window.windows.setEdited(window.windowKey, edited: editing);
        },
        projectFile: file,
      );
    }
    if (project == null) {
      return window.generalTabs.create(vm: vm);
    }
    return onPage
        ? window.immutablePages.create(vm: vm, project: project, onBack: state.closePage)
        : window.projectTabs.create(vm: vm, onImmutableCommits: () => state.openPage(SettingsPage.immutableCommits));
  }
}

/// The scaffold with the tabs and the body, and the Remove or Discard sheet over it while one asks.
class _SettingsStack extends StatelessWidget {
  const _SettingsStack({
    required this.controller,
    required this.vm,
    required this.state,
    required this.title,
    required this.project,
    required this.onProject,
    required this.lead,
    required this.path,
    required this.onConfig,
    required this.scroll,
    required this.page,
  });

  final SettingsWindowController controller;
  final SettingsViewModel vm;
  final SettingsWindowState state;
  final String title;

  /// The open project's name, or null.
  final String? project;

  /// Whether the Project tab shows.
  final bool onProject;

  /// The scope line's words before the path.
  final InlineSpan lead;

  /// The config file of the tab or of the project whose file shows, or null while unknown.
  final String? path;
  final bool onConfig;
  final ScrollController scroll;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    final String? removing = vm.removing;
    final _Discard? asking = controller._asking;
    return Stack(
      children: <Widget>[
        ZsWindowScaffold(
          title: title,
          titleHidden: true,
          align: ZsWindowHeaderAlign.center,
          header: <Widget>[_SettingsTabs(state: state, project: project, onProject: onProject)],
          body: _SettingsBody(
            state: state,
            lead: lead,
            path: path,
            onConfig: onConfig,
            // Until the user resizes the window its height follows the tab; afterwards the body fills it.
            following: controller.following,
            scroll: scroll,
            page: page,
          ),
        ),
        if (removing != null)
          Positioned.fill(
            child: _RemoveSheet(vm: vm, name: removing),
          ),
        if (asking != null)
          Positioned.fill(
            child: _DiscardSheet(controller: controller, asking: asking, path: path),
          ),
      ],
    );
  }
}

/// The header's tabs `[⚙ General | <project>]`; Project is off with "Open a project first" while none is open.
class _SettingsTabs extends StatelessWidget {
  const _SettingsTabs({required this.state, required this.project, required this.onProject});

  final SettingsWindowState state;

  /// The open project's name, or null.
  final String? project;

  /// Whether the Project tab shows.
  final bool onProject;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return ZsSegmented<SettingsTab>(
      variant: ZsSegmentedVariant.tabs,
      label: s.settingsTabsLabel,
      identifier: 'settings-tabs',
      segments: <ZsSegment<SettingsTab>>[
        ZsSegment<SettingsTab>(
          value: SettingsTab.general,
          label: s.settingsTabGeneral,
          icon: ZI.settings,
        ),
        ZsSegment<SettingsTab>(
          value: SettingsTab.project,
          label: project ?? s.settingsTabProject,
          leading: const ZsNamiMark(size: 14),
          disabledReason: state.projectOpen ? null : s.settingsOpenProjectFirst,
        ),
      ],
      value: onProject ? SettingsTab.project : SettingsTab.general,
      onChanged: state.selectTab,
    );
  }
}

/// The body: the scope line, the [page] — filling the window on the Config file page, else scrolling — and the footer.
class _SettingsBody extends StatelessWidget {
  const _SettingsBody({
    required this.state,
    required this.lead,
    required this.path,
    required this.onConfig,
    required this.following,
    required this.scroll,
    required this.page,
  });

  final SettingsWindowState state;

  /// The scope line's words before the path.
  final InlineSpan lead;

  /// The config file of the tab or of the project whose file shows, or null while unknown.
  final String? path;
  final bool onConfig;

  /// Whether the window's height follows the tab.
  final bool following;
  final ScrollController scroll;
  final Widget page;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: following ? MainAxisSize.min : MainAxisSize.max,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _ScopeLine(
        lead: lead,
        path: path,
        onEdit: onConfig ? null : () => state.openPage(SettingsPage.configFile),
      ),
      // The config page takes the window's height and scrolls inside its editor.
      if (onConfig)
        Expanded(
          child: Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 18), child: page),
        )
      else
        Flexible(
          fit: following ? FlexFit.loose : FlexFit.tight,
          child: ZsScrollArea(
            controller: scroll,
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
              child: page,
            ),
          ),
        ),
      const _Footer(),
    ],
  );
}

/// What keys the content's page: the tab, the page, the project or config file it is of, and the edits let go so far.
typedef _PageShown = ({SettingsTab tab, SettingsPage? page, Object? of, int discards});

/// What the Settings window's content does beside showing it: the close handler and close guard, the Discard sheet's
/// question, the window's height follower, and the page's choices starting over when the tab, the page or the project
/// changes. Notifies when the sheet or the follower changes, so the content rebuilds; lives and dies with the content's
/// [State].
class SettingsWindowController extends ChangeNotifier with WidgetsBindingObserver, HeightFollowingWindow {
  /// Starts [viewModel], follows its session, registers the close handler and the close guard of [windowKey] with
  /// [windows], follows [state]'s page, and binds the window after the first frame.
  SettingsWindowController._({
    required this.windows,
    required this.windowKey,
    required this.state,
    required this.viewModel,
  }) {
    viewModel.init();
    viewModel.session.addListener(_sessionChanged);
    _sessionChanged();
    windows.setCloseHandler(windowKey, close);
    state.confirmDiscard = _confirmDiscard;
    _removeGuard = windows.addCloseGuard(_guard, window: windowKey);
    _shown = _pageShown;
    _pageInputs.addListener(_pageInputsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bindWindow());
  }

  /// The app's windows (the close handler).
  final AppWindows windows;

  /// The window's key.
  final String windowKey;

  /// The tab and page shown.
  final SettingsWindowState state;

  /// The window's data and writes.
  final SettingsViewModel viewModel;

  /// What keys the content's page: a change replaces the page, so its choices start over.
  late final _pageInputs = Listenable.merge(<Listenable>[state, viewModel]);

  /// What the page was last keyed by.
  late _PageShown _shown;

  /// How often the close guard let a config page's edits go.
  var _discards = 0;

  VoidCallback? _removeGuard;

  /// The Discard sheet's question while it shows.
  _Discard? _asking;

  /// Whether this controller is disposed.
  var _disposed = false;

  /// What the content keys its page by. General's config page shows a file that is not the open project's, so it stays
  /// when a project opens or closes, with its edits and its "Saved".
  _PageShown get _pageShown => (
    tab: state.tab,
    page: state.page,
    of: state.tab == SettingsTab.general && state.page == SettingsPage.configFile ? state.projectFile : viewModel.root,
    discards: _discards,
  );

  /// The red button and ⌘W: a config page with edits asks first; then a pending valid field is written, and the
  /// window goes and its pages with it.
  Future<void> close() async {
    if (!await state.mayLeave()) {
      return;
    }
    await viewModel.flushPending();
    state.windowClosed();
    unbindFollowedWindow();
    windows.close(windowKey);
  }

  @override
  void dispose() {
    viewModel.session.removeListener(_sessionChanged);
    _pageInputs.removeListener(_pageInputsChanged);
    windows.setCloseHandler(windowKey, null);
    if (state.confirmDiscard == _confirmDiscard) {
      state.confirmDiscard = null;
    }
    _removeGuard?.call();
    if (_asking case _Discard(:final Completer<bool> result) when !result.isCompleted) {
      result.complete(true);
    }
    unbindFollowedWindow();
    viewModel.dispose();
    _disposed = true;
    super.dispose();
  }

  void _sessionChanged() => state.projectOpen = viewModel.session.repo != null;

  void _pageInputsChanged() {
    final _PageShown shown = _pageShown;
    if (shown != _shown) {
      _shown = shown;
      viewModel.pageChanged();
    }
  }

  /// Closing the project or quitting: the window comes forward and asks while a config page has edits.
  Future<bool> _guard() async {
    if (!state.asksBeforeLeaving) {
      return true;
    }
    windows.activate(windowKey);
    if (!await state.mayLeave()) {
      return false;
    }
    // The page may outlive the project: a new one starts without the discarded edits.
    if (!_disposed) {
      _discards++;
      notifyListeners();
    }
    return true;
  }

  /// Shows "Discard your edits to …?" (or joins the one showing); true once Discard let the edits go.
  Future<bool> _confirmDiscard() {
    final _Discard asking = _asking ??= _Discard();
    if (!_disposed) {
      notifyListeners();
    }
    return asking.result.future;
  }

  void _answered(_Discard asking, {required bool discard}) {
    asking
      ..confirmed = discard
      ..closing = true;
    notifyListeners();
  }

  void _askClosed(_Discard asking) {
    if (identical(_asking, asking)) {
      _asking = null;
      notifyListeners();
    }
    final Completer<bool> result = asking.result;
    if (!result.isCompleted) {
      result.complete(asking.confirmed);
    }
  }

  void _bindWindow() {
    if (_disposed || windowBound) {
      return;
    }
    if (windows.controllerOf(windowKey) case final DialogWindowController window) {
      bindFollowedWindow(window, windows: windows, key: windowKey, settings: viewModel.store);
    }
  }
}

/// Leaving the config page with edits (DS ConfigFilePage.prompt.md): a destructive sheet over the window.
class _DiscardSheet extends StatelessWidget {
  const _DiscardSheet({required this.controller, required this.asking, required this.path});

  final SettingsWindowController controller;
  final _Discard asking;
  final String? path;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String? path = this.path;
    return ZsConfirmDialog(
      title: s.settingsConfigDiscardTitle(path == null ? s.settingsConfigTitle : path.split('/').last),
      body: Text(s.settingsConfigDiscardBody),
      confirmLabel: s.settingsConfigDiscardConfirm,
      closing: asking.closing,
      onConfirm: () => controller._answered(asking, discard: true),
      onCancel: () => controller._answered(asking, discard: false),
      onClosed: () => controller._askClosed(asking),
      identifier: 'settings-config-discard',
    );
  }
}

/// Remove…'s question (DS RemotesGroup.jsx:149-153): a destructive sheet over the window.
class _RemoveSheet extends StatelessWidget {
  const _RemoveSheet({required this.vm, required this.name});

  final SettingsViewModel vm;
  final String name;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final TextStyle mono = ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.text);
    return ZsConfirmDialog(
      title: s.settingsRemoteRemoveTitle(name),
      confirmLabel: s.settingsRemoteRemoveConfirm,
      body: Text.rich(
        toastSpan(s.settingsRemoteRemoveBody(toastSlot(0), toastSlot(1)), <InlineSpan>[
          TextSpan(text: shownRefName('main', name), style: mono), // l10n-ignore: example bookmark
          TextSpan(text: 'jj undo', style: mono), // l10n-ignore: jj command
        ]),
      ),
      cmd: RemoteRemove(name).command,
      closing: vm.removeClosing,
      onConfirm: () => vm.answerRemove(confirm: true),
      onCancel: () => vm.answerRemove(confirm: false),
      onClosed: vm.removeClosed,
      identifier: 'settings-remote-remove',
    );
  }
}

/// The Discard sheet's question: its answer, once the sheet has left.
class _Discard {
  final result = Completer<bool>();
  var confirmed = false;
  var closing = false;
}

/// The scope line (DS kit.css:213-214): centred 12 `--text-dim`, the path in mono `--text-muted`, then " · Edit…"
/// opening the Config file page ([onEdit]; none on that page).
class _ScopeLine extends StatelessWidget {
  const _ScopeLine({required this.lead, required this.path, required this.onEdit});

  final InlineSpan lead;
  final String? path;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? path = this.path;
    final VoidCallback? onEdit = this.onEdit;
    final TextStyle style = ZsType.secondary.copyWith(color: colors.textDim);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 12, 28, 4),
      child: Text.rich(
        key: const ValueKey<String>('settings-scope'),
        TextSpan(
          children: <InlineSpan>[
            lead,
            if (path != null) ...<InlineSpan>[
              const TextSpan(text: ' '),
              TextSpan(
                text: path,
                style: ZsType.id.copyWith(color: colors.textMuted),
              ),
              if (onEdit != null) ...<InlineSpan>[
                const TextSpan(text: ' · '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: DefaultTextStyle(
                    style: style,
                    child: ZsLink(
                      label: context.l10n.settingsConfigEdit,
                      onPressed: onEdit,
                      identifier: 'settings-config-edit',
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
        textAlign: TextAlign.center,
        style: style,
      ),
    );
  }
}

/// The footer (DS kit.css:216-217): "How the graph looks lives with the graph: **View options** in the toolbar."
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final AppLocalizations s = context.l10n;
    final String bold = s.settingsFooterViewOptions;
    final List<String> parts = s.settingsFooter(bold).split(bold);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.flBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 15),
        child: Text.rich(
          TextSpan(
            children: <InlineSpan>[
              for (var i = 0; i < parts.length; i++) ...<InlineSpan>[
                if (i > 0)
                  TextSpan(
                    text: bold,
                    style: TextStyle(color: colors.textMuted, fontWeight: FontWeight.w500),
                  ),
                TextSpan(text: parts[i]),
              ],
            ],
          ),
          textAlign: TextAlign.center,
          style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textDim),
        ),
      ),
    );
  }
}
