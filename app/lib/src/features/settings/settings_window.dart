// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation imports
// (https://github.com/flutter/flutter/issues/30701): the dialog controller's size, constraints and activation.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import 'dart:async';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;

import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/src/widgets/_window.dart' show DialogWindowController;
import 'package:flutter/src/widgets/_window_macos.dart' show BaseWindowControllerMacOS;
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show ConfigScope;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../graph/graph_layout.dart' show jjRefSymbol;
import '../projects/project_window_title.dart';
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;
import '../window/app_windows.dart';
import '../window/window_zoom_box.dart';
import 'settings_config_file_page.dart';
import 'settings_general_tab.dart';
import 'settings_height_follower.dart';
import 'settings_immutable_page.dart';
import 'settings_project_tab.dart';
import 'settings_view_model.dart';
import 'settings_window_state.dart';

part 'settings_window.factory.dart';

/// The Settings window's content (Story 11.7; DS ui_kits/desktop/dialogs.jsx:206-261, components/window): window-agnostic,
/// hosted by the coordinator in the parentless, content-sized `settings` dialog window.
///
/// - **Header:** the tabs `[⚙ General | <project>]` centred, the title hidden; the window's title (Window menu,
///   Mission Control) is "General", the project's name, or the page's name. Project is disabled with "Open a project
///   first" while no project is open.
/// - **Body:** the scope line (where the tab's jj settings go, from `jj config path`, and " · Edit…" opening the tab's
///   Config file page, Story 11.19), the tab's groups — or its page — scrolling, then the footer pointing at View
///   options. The Config file page takes the window's height and scrolls inside its editor.
/// - **Size** (Story 11.19): the window is resizable; until the user resizes or zooms it, its height follows the shown
///   tab (at most 740, at least 420; [SettingsHeightFollower]); afterwards it keeps its size and the body fills it.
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

  @override
  State<SettingsWindow> createState() => SettingsWindowContentState();
}

/// The content's state; [controller] for tests.
class SettingsWindowContentState extends State<SettingsWindow> {
  final _scroll = ScrollController();

  /// What the content does beside showing it; created in [initState], disposed in [dispose].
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
    builder: (context, _) {
      final AppLocalizations s = context.l10n;
      final SettingsWindowState state = widget.state;
      final SettingsViewModel vm = widget.viewModel;
      final String? project = vm.projectName;
      final bool onProject = state.tab == SettingsTab.project && project != null;
      final onConfig = state.page == SettingsPage.configFile;
      final bool onPage = onProject && state.page == SettingsPage.immutableCommits;
      final String title = onConfig
          ? s.settingsConfigTitle
          : !onProject
          ? s.settingsTabGeneral
          : onPage
          ? s.settingsImmutableTitle
          : project;
      final Widget content = onConfig
          ? SettingsConfigFilePage(
              vm: vm,
              scope: onProject ? ConfigScope.repo : ConfigScope.user,
              back: onProject ? project : s.settingsTabGeneral,
              onBack: state.closePage,
              onEditing: (editing) => state.editing = editing,
            )
          : !onProject
          ? SettingsGeneralTab(vm: vm)
          : onPage
          ? SettingsImmutablePage(vm: vm, project: project, onBack: state.closePage)
          : SettingsProjectTab(vm: vm, onImmutableCommits: () => state.openPage(SettingsPage.immutableCommits));
      final String? removing = vm.removing;
      final _Discard? asking = controller._asking;
      final String? filePath = onProject ? vm.repoPath : vm.userPath;
      final SettingsHeightFollower? follower = controller._follower;
      // Until the user resizes the window its height follows the tab; afterwards the body fills it.
      final bool following = follower?.following ?? true;
      // Keyed by the project too: a switch disposes the old project's fields, pending edits included, so none
      // writes into the new project's config. The controller starts the page's choices in the view model over on
      // the same key.
      final Widget page = KeyedSubtree(key: ValueKey<Object>(controller._pageShown), child: content);
      return ProjectWindowTitle(
        title: title,
        child: Semantics(
          identifier: 'settings-window',
          container: true,
          child: KeyedSubtree(
            key: const ValueKey<String>('settings-window'),
            child: NaturalHeight(
              measuring: follower != null && following,
              onHeight: (height) => controller._follower?.contentHeight(height),
              child: Stack(
                children: <Widget>[
                  ZsWindowScaffold(
                    title: title,
                    titleHidden: true,
                    align: ZsWindowHeaderAlign.center,
                    header: <Widget>[
                      ZsSegmented<SettingsTab>(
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
                      ),
                    ],
                    body: Column(
                      mainAxisSize: following ? MainAxisSize.min : MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _ScopeLine(
                          lead: onProject ? s.settingsScopeProject(project) : s.settingsScopeGeneral,
                          path: filePath,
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
                              controller: _scroll,
                              child: SingleChildScrollView(
                                controller: _scroll,
                                padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
                                child: page,
                              ),
                            ),
                          ),
                        const _Footer(),
                      ],
                    ),
                  ),
                  if (removing != null)
                    Positioned.fill(
                      child: _RemoveSheet(vm: vm, name: removing),
                    ),
                  if (asking != null)
                    Positioned.fill(
                      child: _DiscardSheet(controller: controller, asking: asking, path: filePath),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// What the Settings window's content does beside showing it: the close handler and close guard, the Discard sheet's
/// question, the window's height follower, and the page's choices starting over when the tab, the page or the project
/// changes. Notifies when the sheet or the follower changes, so the content rebuilds; lives and dies with the content's
/// [State].
class SettingsWindowController extends ChangeNotifier with WidgetsBindingObserver {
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
    _removeGuard = windows.addCloseGuard(_guard);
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

  /// The tab, page and project the page was last keyed by.
  late (SettingsTab, SettingsPage?, String?) _shown;

  VoidCallback? _removeGuard;

  /// The Discard sheet's question while it shows.
  _Discard? _asking;

  /// The window (null without one, as in tests) and its height follower, bound after the first frame.
  DialogWindowController? _window;
  SettingsHeightFollower? _follower;

  /// The window calls waiting for a frame to end, in order.
  final _waiting = <VoidCallback>[];

  /// Whether this controller is disposed.
  var _disposed = false;

  /// The tab, page and project the content keys its page by.
  (SettingsTab, SettingsPage?, String?) get _pageShown => (state.tab, state.page, viewModel.root);

  double get _zoom => zoomScaleOf(viewModel.store.value.appearance.zoom);

  void _sessionChanged() => state.projectOpen = viewModel.session.repo != null;

  void _pageInputsChanged() {
    final (SettingsTab, SettingsPage?, String?) shown = _pageShown;
    if (shown != _shown) {
      _shown = shown;
      viewModel.pageChanged();
    }
  }

  /// The red button and ⌘W: a config page with edits asks first; then a pending valid field is written, and the
  /// window goes and its pages with it.
  Future<void> close() async {
    if (!await state.mayLeave()) {
      return;
    }
    await viewModel.flushPending();
    state.windowClosed();
    _unbindWindow();
    windows.close(windowKey);
  }

  /// Closing the project or quitting: the window comes forward and asks while a config page has edits.
  Future<bool> _guard() async {
    if (!state.asksBeforeLeaving) {
      return true;
    }
    windows.activate(windowKey);
    return state.mayLeave();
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
    if (!asking.result.isCompleted) {
      asking.result.complete(asking.confirmed);
    }
  }

  void _bindWindow() {
    if (_disposed || _window != null) {
      return;
    }
    if (windows.controllerOf(windowKey) case final DialogWindowController window) {
      _window = window..addListener(_windowChanged);
      // A native resize runs the engine's next frame synchronously, which asserts inside a frame (the first-frame
      // binding and the content's height arrive in post-frame callbacks): there it waits for the frame to end, and
      // every call after it waits too, so the calls keep their order.
      void outsideFrame(VoidCallback call) {
        if (_waiting.isEmpty && SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
          call();
          return;
        }
        _waiting.add(call);
        if (_waiting.length == 1) {
          // A microtask runs once the engine's frame callback has returned, the phase idle again.
          scheduleMicrotask(() {
            final calls = List<VoidCallback>.of(_waiting);
            _waiting.clear();
            if (identical(_window, window)) {
              for (final c in calls) {
                c();
              }
            }
          });
        }
      }

      _follower = SettingsHeightFollower(
        setSize: (size) => outsideFrame(() => window.setSize(size)),
        setConstraints: (constraints) => outsideFrame(() => window.setConstraints(constraints)),
        zoom: _zoom,
      )..addListener(_followingChanged);
      // The window is sized to its content, so its minimum scales here, not in AppWindows (Story 11.20).
      viewModel.store.addListener(_zoomChanged);
      WidgetsBinding.instance.addObserver(this);
      _windowChanged();
    }
  }

  void _zoomChanged() => _follower?.zoom = _zoom;

  void _unbindWindow() {
    viewModel.store.removeListener(_zoomChanged);
    _window?.removeListener(_windowChanged);
    _window = null;
    _follower?.dispose();
    _follower = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  /// The window notified (a resize, a title, its first frame): the follower learns its size — from its first frame
  /// on, which is when it first became key.
  void _windowChanged() {
    final DialogWindowController? window = _window;
    final SettingsHeightFollower? follower = _follower;
    if (window == null || follower == null || (window is BaseWindowControllerMacOS && window.isDestroyed)) {
      return;
    }
    if (!follower.ready) {
      if (window.isActivated) {
        // The window becomes key inside the engine's first-frame callback; the first size sets the minimum, and a
        // resize in there re-enters that callback and crashes the engine (EXC_BAD_ACCESS in
        // -[FlutterWindowOwner onFirstFrame]). A microtask still runs inside it, so the first size waits for a task.
        Timer.run(() {
          if (identical(_window, window) && identical(_follower, follower) && !follower.ready) {
            follower.windowSized(window.contentSize);
          }
        });
      }
      return;
    }
    follower.windowSized(window.contentSize);
  }

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.viewId == _window?.rootView.viewId && event.state == ViewFocusState.focused) {
      _windowChanged();
    }
  }

  void _followingChanged() => notifyListeners();

  @override
  void dispose() {
    viewModel.session.removeListener(_sessionChanged);
    _pageInputs.removeListener(_pageInputsChanged);
    windows.setCloseHandler(windowKey, null);
    if (state.confirmDiscard == _confirmDiscard) {
      state.confirmDiscard = null;
    }
    _removeGuard?.call();
    if (_asking case final _Discard asking when !asking.result.isCompleted) {
      asking.result.complete(true);
    }
    _unbindWindow();
    viewModel.dispose();
    _disposed = true;
    super.dispose();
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
          TextSpan(text: 'main@${jjRefSymbol(name)}', style: mono), // l10n-ignore: example bookmark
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

  final String lead;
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
          text: lead,
          children: <InlineSpan>[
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
