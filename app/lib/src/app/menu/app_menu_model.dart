// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show ProjectEntry, SettingsStore;
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../features/graph/active_graph.dart';
import '../../features/graph/graph_actions.dart';
import '../../features/graph/graph_card.dart' show graphRunKey;
import '../../features/graph/graph_card_menu.dart' show GraphActionFor;
import '../../features/graph/graph_layout.dart';
import '../../features/graph/graph_preferences.dart';
import '../../features/graph/graph_view_model.dart';
import '../../features/projects/project_session.dart';
import '../../features/projects/projects_search_focus.dart';
import '../../features/window/active_window_tracker.dart';
import '../../features/window/app_window_actions.dart';
import '../../features/window/app_windows.dart';
import '../../features/window/sheet_windows.dart' show isConfirmWindowKey;
import '../../features/window/window_zoom_box.dart';
import '../../l10n/strings.dart';
import '../../links.dart';

final _log = Logger('zanshin.menu');

/// The channel the menu bar sends what the engine cannot express over (Story 11.17): checkmarks, the system items'
/// enabled state and the full-screen item's title (Story 11.28); the runner applies it to `NSApp.mainMenu`.
const menuStateChannel = MethodChannel('zanshin/menu_state');

/// The AppKit selectors of Zanshin › About Zanshin, Window › Minimize, Window › Zoom and View › Enter Full Screen.
const _about = 'orderFrontStandardAboutPanel:'; // l10n-ignore: an AppKit selector
const _minimize = 'performMiniaturize:'; // l10n-ignore: an AppKit selector
const _zoom = 'performZoom:'; // l10n-ignore: an AppKit selector
const _fullScreen = 'toggleFullScreen:'; // l10n-ignore: an AppKit selector

/// The menu bar's state (Story 11.13; DS readme.md:196–209): the menus follow the key window, the open project, the
/// sheets ([ZsSheet.openViews]), the focused text field and the [graph] the project window publishes. Every item runs
/// its handler or is grey (`onSelected == null`) when none is reachable.
///
/// - **Key window** ([ActiveWindowTracker.keyView] through [AppWindows.keyOfView]): Close Window asks it to close as
///   its red button does ([AppWindows.requestClose]); grey before the first focus event.
/// - **An open dialog** ([ZsSheet.openViews]), in whichever window, is answered first: every item that would open
///   another window, bring one to the front or act in one is grey. These are About Zanshin (the system's own item, so
///   [nativeState] greys it), Settings…, All Projects…, Open Recent, Project Settings…, Close Window, Find, Edit
///   Configurations…, Reload, Projects and the graph items. Zoom In, Zoom Out, Actual Size (they scale the dialog too)
///   and Bring All to Front stay on.
/// - **Graph items** (Undo/Redo, View-graph, Change, Go) are also grey while no graph is bound, while the runner is
///   busy, while the working copy is stale and while a failed load stands ([GraphViewModel.actionsEnabled]), and while
///   another window or none is key, Undo and Redo with their plain titles and only without a focused text field.
/// - **Change items** act on [GraphViewModel.actionTarget] (the selection, else @), pass its id in full and name it:
///   "@", else max(prefix, 8) characters of the change id. Edit and Revert are grey while the target is @.
/// - **Text first:** Undo and Redo act on a focused text field, in any window, before the graph; Cut, Copy, Paste and
///   Select All send their text intents to the focused text field and are grey without one.
/// - Items whose handler story has not landed stay grey: Describe… and the app's Help. Edit Configurations… opens the
///   jj log Configurations window (Story 10.22). Change › Fetch and Push… run the bound graph's sync (Story 11.8) while
///   it allows them.
///
/// Its listeners hear a change after the current frame's work (a microtask): sheets come and go while the tree builds.
@inject
@singleton
class AppMenuModel extends ChangeNotifier {
  /// The model over [_tracker], [_session], [_settings], the project window's [graph], [_projectsSearch], the app's
  /// [_windows], the window [_actions] (the coordinator) and [_openUrl] (Help › jj Documentation).
  AppMenuModel(
    this._tracker,
    this._session,
    this._settings,
    this.graph,
    this._projectsSearch,
    this._windows,
    this._actions,
    this._openUrl,
  ) {
    _tracker.addListener(_changed);
    _session.addListener(_changed);
    _settings.addListener(_changed);
    ZsSheet.openViews.addListener(_changed);
    graph.addListener(_graphChanged);
    FocusManager.instance.addListener(_changed);
    _chromeChanges = ZanshinShell.onWindowChromeChanged.listen(_chromeChanged);
    // The injected graph may hold a binding already.
    _graphChanged();
  }

  /// "‹verb› ‹target›" of [action], for Undo and Redo; [outcome], what it did, names the cards the graph lacks since.
  // WHY: exhaustive switch over a sealed type: one case per subtype keeps the compile-time check.
  // ignore: extra_lints/avoid_long_functions, extra_lints/avoid_high_cyclomatic_complexity
  static String actionName(AppLocalizations s, GraphViewModel model, GraphAction action, {GraphOutcome? outcome}) {
    String name(String key) => targetName(model, key, outcome: outcome).short();
    String names(List<String> ids) => ids.map(name).join(', ');
    return switch (action) {
      GraphAbandon(:final List<String> ids) => s.menuAbandonTarget(names(ids)),
      GraphEdit(:final String id) => s.menuChangeEditTarget(name(id)),
      GraphDescribe(:final String id) => s.menuDescribeTarget(name(id)),
      GraphNew(:final List<String> parents) when parents.length > 1 => s.menuNewMerge(
        name(parents.last),
        names(parents.sublist(0, parents.length - 1)),
      ),
      GraphNew() => s.menuNewChange,
      GraphRebase(
        :final List<String> source,
        :final List<String> revisions,
        :final List<String> onto,
        :final List<String> insertAfter,
        :final List<String> insertBefore,
      ) =>
        insertAfter.isNotEmpty
            ? s.menuRebaseAfter(names(<String>[...source, ...revisions]), names(insertAfter))
            : insertBefore.isNotEmpty
            ? s.menuRebaseBefore(names(<String>[...source, ...revisions]), names(insertBefore))
            : s.menuRebaseOnto(names(<String>[...source, ...revisions]), names(onto)),
      GraphDuplicate(:final List<String> revisions, :final List<String> onto) => s.menuDuplicateOnto(
        names(revisions),
        names(onto),
      ),
      GraphRevert(:final String id) => s.menuRevertTarget(name(id)),
      GraphSquash(:final String? revision, :final List<String> from) => s.menuSquashTarget(
        revision != null
            ? name(revision)
            : from.isNotEmpty
            ? names(from)
            : '@', // l10n-ignore: jj's symbol
      ),
      GraphAbsorb(:final String id) => s.menuAbsorbName(name(id)),
      GraphCommit(:final String id) => s.menuCommitTarget(name(id)),
      GraphSplit(:final String id) => s.menuSplitTarget(name(id)),
      GraphRestore(:final String id) => s.menuDiscardTarget(name(id)),
      GraphIgnore(:final List<String> untrack) => s.menuStopTracking(untrack.length),
      GraphBookmarkCreate() ||
      GraphBookmarkDelete() ||
      GraphBookmarkMove() ||
      GraphBookmarkRename() ||
      GraphBookmarkTrack() ||
      GraphBookmarkUntrack() ||
      GraphBookmarkForget() ||
      GraphTagSet() ||
      GraphTagDelete() ||
      GraphTagTrack() ||
      GraphTagUntrack() ||
      GraphUndo() ||
      GraphRedo() ||
      GraphLoggedOperation() ||
      GraphOpRestore() => _refOrOperationName(s, model, action, outcome),
    };
  }

  /// The menus before the model exists (the boot): the system's items only.
  static List<PlatformMenuItem> bootMenus(AppLocalizations s) => <PlatformMenuItem>[
    _appMenu(s, onSettings: null),
    PlatformMenu(
      label: s.menuWindow,
      menus: const <PlatformMenuItem>[
        PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.minimizeWindow),
        PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.zoomWindow),
        PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.arrangeWindowsInFront),
      ],
    ),
  ];

  /// Whether Minimize, Zoom and Enter Full Screen act on the window [key] (epics.md 11.13 scope 3), by selector: all
  /// grey with no key window and for Settings and a confirmation, Zoom only for Projects, Configurations and Push, all
  /// for the project window. While that window is in [fullScreen], Minimize and Zoom are grey too, as AppKit greys them
  /// there (Story 11.28).
  static Map<String, bool> windowItemsEnabled(String? key, {bool fullScreen = false}) {
    final bool all = key != null && key != settingsWindowKey && !isConfirmWindowKey(key);
    final bool resizableDialog = key == projectsWindowKey || key == revsetConfigsWindowKey || key == pushWindowKey;
    return <String, bool>{
      _minimize: all && !resizableDialog && !fullScreen,
      _zoom: all && !fullScreen,
      _fullScreen: all && !resizableDialog,
    };
  }

  /// The primary focus's context while it is inside a text field.
  static BuildContext? get _textField {
    final BuildContext? focus = FocusManager.instance.primaryFocus?.context;
    return focus?.findAncestorStateOfType<EditableTextState>() == null ? null : focus;
  }

  /// [actionName] of the bookmark, tag and operation actions; the change verbs never reach here.
  static String _refOrOperationName(
    AppLocalizations s,
    GraphViewModel model,
    GraphAction action,
    GraphOutcome? outcome,
  ) => switch (action) {
    GraphBookmarkCreate(:final List<String> names) => s.menuBookmarkCreate(names.join(', ')),
    GraphBookmarkDelete(:final List<String> names) => s.menuBookmarkDelete(names.join(', ')),
    GraphBookmarkMove(:final List<String> names) => s.menuBookmarkMove(names.join(', ')),
    GraphBookmarkRename(:final String oldName) => s.menuBookmarkRename(oldName),
    GraphBookmarkTrack(:final String name, :final String remote) => s.menuBookmarkTrack(shownRefName(name, remote)),
    GraphBookmarkUntrack(:final String name, :final String remote) => s.menuBookmarkUntrack(shownRefName(name, remote)),
    GraphBookmarkForget(:final String name) => s.menuBookmarkForget(name),
    GraphTagSet(:final List<String> names, :final bool allowMove) =>
      allowMove ? s.menuTagMove(names.join(', ')) : s.menuTagSet(names.join(', ')),
    GraphTagDelete(:final List<String> names) => s.menuTagDelete(names.join(', ')),
    GraphTagTrack(:final String name, :final String remote) => s.menuTagTrack(shownRefName(name, remote)),
    GraphTagUntrack(:final String name, :final String remote) => s.menuTagUntrack(shownRefName(name, remote)),
    GraphUndo(:final GraphAction of) || GraphRedo(:final GraphAction of) => actionName(s, model, of, outcome: outcome),
    GraphLoggedOperation(:final String command) => command,
    GraphOpRestore(:final String operation) => s.menuRestoreOperation(operation),
    // actionName sends only the ref and operation verbs here.
    _ => throw StateError('actionName handles ${action.runtimeType}'),
  };

  /// Sends [intent] to the focused text field; grey without one.
  static VoidCallback? _intent(Intent intent) {
    final BuildContext? focus = _textField;
    return focus == null ? null : () => Actions.maybeInvoke(focus, intent);
  }

  static VoidCallback _run(AsyncValueGetter<Object?> action) =>
      () => unawaited(
        action().catchError((Object error, StackTrace stackTrace) {
          _log.severe('A menu command failed', error, stackTrace);
          return null;
        }),
      );

  static PlatformMenu _appMenu(AppLocalizations s, {required VoidCallback? onSettings}) => PlatformMenu(
    label: mainWindowTitle,
    menus: <PlatformMenuItem>[
      const PlatformMenuItemGroup(
        members: <PlatformMenuItem>[PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.about)],
      ),
      PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformMenuItem(
            label: s.settingsEllipsis,
            shortcut: const SingleActivator(LogicalKeyboardKey.comma, meta: true),
            onSelected: onSettings,
          ),
        ],
      ),
      const PlatformMenuItemGroup(
        members: <PlatformMenuItem>[PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.servicesSubmenu)],
      ),
      const PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hide),
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hideOtherApplications),
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.showAllApplications),
        ],
      ),
      const PlatformMenuItemGroup(
        members: <PlatformMenuItem>[PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit)],
      ),
    ],
  );

  /// The first parent and first child of [node] in [layout], for Go.
  static ({String? parent, String? child}) _goTargets(GraphLayout layout, int node) {
    final ({int start, int end}) parents = layout.parentEdges(node);
    // A folded stack's node has a synthetic key no jj verb may get: it counts as none.
    String? real(int target) => layout.isStackNode(target) ? null : layout.keyOf(target);
    final String? parent = parents.start < parents.end ? real(layout.parentOf(parents.start)) : null;
    final ({int start, int end}) children = layout.childEdges(node);
    final String? child = children.start < children.end
        ? real(layout.childOf(layout.childEdgeAt(children.start)))
        : null;
    return (parent: parent, child: child);
  }

  /// Edit › Undo and Redo: a text field first, else Zanshin's own operation ([m]'s undoable and redoable).
  static PlatformMenuItemGroup _undoRedoGroup(AppLocalizations s, _MenuState m) {
    final BuildContext? text = _textField;
    final GraphViewModel? model = m.model;
    final GraphOutcome? undoable = m.undoable;
    final GraphOutcome? redoable = m.redoable;
    return PlatformMenuItemGroup(
      members: <PlatformMenuItem>[
        PlatformMenuItem(
          label: text != null || undoable == null
              ? s.menuUndoPlain
              : s.menuUndo(actionName(s, model!, undoable.action, outcome: undoable)),
          shortcut: const SingleActivator(LogicalKeyboardKey.keyZ, meta: true),
          onSelected: text != null
              ? () => Actions.maybeInvoke(text, const UndoTextIntent(SelectionChangedCause.keyboard))
              : undoable == null
              ? null
              : _run(model!.undoLast),
        ),
        PlatformMenuItem(
          label: text != null || redoable == null
              ? s.menuRedoPlain
              : s.menuRedo(actionName(s, model!, redoable.action, outcome: redoable)),
          shortcut: const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true),
          onSelected: text != null
              ? () => Actions.maybeInvoke(text, const RedoTextIntent(SelectionChangedCause.keyboard))
              : redoable == null
              ? null
              : _run(model!.redoLast),
        ),
      ],
    );
  }

  /// Change: the verbs on [m]'s target, then Fetch and Push.
  static PlatformMenu _changeMenu(AppLocalizations s, _MenuState m) => PlatformMenu(
    label: s.menuChange,
    menus: <PlatformMenuItem>[
      _changeVerbs(s, m),
      _syncGroup(s, m.projectKey ? m.ready?.sync : null),
    ],
  );

  /// Change's verbs on [m]'s target; Edit and Revert grey while it is @.
  static PlatformMenuItemGroup _changeVerbs(AppLocalizations s, _MenuState m) {
    final String? target = m.target;
    final String? named = m.named;
    final bool targetIsAt = m.targetIsAt;
    return PlatformMenuItemGroup(
      members: <PlatformMenuItem>[
        PlatformMenuItem(
          label: s.menuNewChange,
          shortcut: const SingleActivator(LogicalKeyboardKey.keyN, meta: true),
          onSelected: m.change((id) => GraphNew(parents: <String>[id])),
        ),
        PlatformMenuItem(label: s.menuDescribe),
        PlatformMenuItem(
          label: named == null || targetIsAt ? s.menuChangeEdit : s.menuChangeEditTarget(named),
          onSelected: m.change(GraphEdit.new, notOnAt: true),
        ),
        PlatformMenuItem(
          label: named == null ? s.menuSquash : s.menuSquashTarget(named),
          onSelected: switch (m.projectKey ? m.ready?.squash : null) {
            final ValueChanged<String> squash when target != null => () => squash(target),
            _ => m.change((id) => GraphSquash(revision: id)),
          },
        ),
        PlatformMenuItem(
          label: named == null ? s.menuAbsorb : s.menuAbsorbTarget(named),
          onSelected: m.change(GraphAbsorb.new),
        ),
        PlatformMenuItem(
          label: named == null || targetIsAt ? s.menuRevert : s.menuRevertTarget(named),
          onSelected: m.change(GraphRevert.new, notOnAt: true),
        ),
        PlatformMenuItem(
          label: named == null ? s.menuAbandon : s.menuAbandonTarget(named),
          shortcut: const SingleActivator(LogicalKeyboardKey.backspace, meta: true),
          onSelected: m.change((id) => GraphAbandon(<String>[id])),
        ),
      ],
    );
  }

  /// Change › Fetch and Push…, through the bound graph's [graphSync] while it allows them.
  static PlatformMenuItemGroup _syncGroup(AppLocalizations s, GraphMenuSync? graphSync) => PlatformMenuItemGroup(
    members: <PlatformMenuItem>[
      PlatformMenuItem(
        label: s.menuFetch,
        onSelected: switch (graphSync) {
          final GraphMenuSync sync when sync.canFetch => _run(sync.fetch),
          _ => null,
        },
      ),
      PlatformMenuItem(
        label: s.menuPush,
        shortcut: const SingleActivator(LogicalKeyboardKey.keyP, meta: true, shift: true),
        onSelected: switch (graphSync) {
          final GraphMenuSync sync when sync.canPush => sync.openPush,
          _ => null,
        },
      ),
    ],
  );

  /// Go: the selection, the working copy, and the selection's first parent and first child.
  static PlatformMenu _goMenu(AppLocalizations s, _MenuState m) {
    final GraphViewModel? model = m.model;
    return PlatformMenu(
      label: s.menuGo,
      menus: <PlatformMenuItem>[
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            PlatformMenuItem(
              label: s.menuGoSelection,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyJ, meta: true),
              onSelected: !m.projectKey || m.selected == null ? null : model!.scrollToSelection,
            ),
            PlatformMenuItem(
              label: s.menuGoWorkingCopy,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyJ, meta: true, shift: true),
              onSelected: !m.projectKey || m.atNode == null ? null : model!.scrollToWorkingCopy,
            ),
          ],
        ),
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            PlatformMenuItem(label: s.menuGoParent, onSelected: m.goTo(m.parent)),
            PlatformMenuItem(label: s.menuGoChild, onSelected: m.goTo(m.child)),
          ],
        ),
      ],
    );
  }

  /// Window: the system's items around Projects ([openProjects]; null: grey).
  static PlatformMenu _windowMenu(AppLocalizations s, {required VoidCallback? openProjects}) => PlatformMenu(
    label: s.menuWindow,
    menus: <PlatformMenuItem>[
      const PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.minimizeWindow),
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.zoomWindow),
        ],
      ),
      PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformMenuItem(
            label: s.projectsTitle,
            onSelected: openProjects,
          ),
        ],
      ),
      const PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.arrangeWindowsInFront),
        ],
      ),
    ],
  );

  /// The views whose windows are in full screen, after the shell's chrome reports. Each window root watches its view
  /// before anyone can enter full screen, and the model is made before the first window opens (`main.dart` builds
  /// `component.application` before `app.start()`), so the change stream alone sees every entry and exit. The engine
  /// never reuses a view id, so a closed window's id left here is harmless.
  final _fullScreenViews = <int>{};
  late final StreamSubscription<WindowChromeChange> _chromeChanges;

  final ActiveWindowTracker _tracker;
  final ProjectSession _session;

  /// The settings, whose `appearance.zoom` View › Zoom In, Zoom Out and Actual Size read and write (Story 11.20).
  final SettingsStore _settings;

  /// The Projects content's search, for Edit › Find while Projects is key.
  final ProjectsSearchFocus _projectsSearch;
  final AppWindows _windows;
  final AppWindowActions _actions;

  /// Opens a URL in the browser.
  final OpenUrl _openUrl;

  /// The project window's graph, once it publishes one; the model reads it and never disposes it.
  final ActiveGraph graph;
  GraphMenuBinding? _bound;

  var _scheduled = false;
  var _disposed = false;

  /// The key of the key window, or null.
  String? get _keyWindow => switch (_tracker.keyView) {
    final int view => _windows.keyOfView(view),
    null => null,
  };

  /// Whether a dialog is open over any window.
  bool get _dialogOpen => ZsSheet.openViews.value.isNotEmpty;

  /// The bound graph while its items may act: no dialog open, no action running, not stale, no failed load.
  GraphMenuBinding? get _ready {
    final GraphMenuBinding? bound = graph.value;
    return bound != null && !_dialogOpen && bound.model.actionsEnabled ? bound : null;
  }

  /// The eight top menus in [s]'s strings.
  List<PlatformMenuItem> menus(AppLocalizations s) {
    final _MenuState m = _menuState();
    return <PlatformMenuItem>[
      _appMenu(s, onSettings: _runUnlessDialog(_actions.openSettings)),
      _fileMenu(s, m),
      _editMenu(s, m),
      _viewMenu(s, m),
      _changeMenu(s, m),
      _goMenu(s, m),
      _windowMenu(s, openProjects: m.openProjects),
      _helpMenu(s),
    ];
  }

  /// What `zanshin/menu_state`'s `apply` gets: the toggles' checked state, by top-menu and item title in [s]'s strings,
  /// [windowItemsEnabled] of the key window, About Zanshin as on while no dialog is open, and the full-screen item's
  /// title by selector: "Exit Full Screen" while the key window is in full screen, else "Enter Full Screen". The engine
  /// builds its menus without validation, so AppKit never retitles or greys these items itself.
  Map<String, Object> nativeState(AppLocalizations s) {
    final GraphPreferences? preferences = graph.value?.preferences;
    final String? key = _keyWindow;
    // A key view without a live window counts as no key window, as for `enabled`.
    final bool fullScreen = key != null && _fullScreenViews.contains(_tracker.keyView);
    Map<String, Object> toggle(String item, bool checked) => <String, Object>{
      'menu': s.menuView,
      'item': item,
      'checked': checked,
    };
    return <String, Object>{
      'checked': <Map<String, Object>>[
        toggle(s.menuDetailedCards, preferences?.options.detailedCards ?? false),
        toggle(s.menuGroupStacks, preferences?.groupStacks ?? false),
        toggle(s.menuShowMinimap, preferences?.showMinimap ?? false),
      ],
      'enabled': <String, bool>{...windowItemsEnabled(key, fullScreen: fullScreen), _about: !_dialogOpen},
      'titles': <String, String>{_fullScreen: fullScreen ? s.menuExitFullScreen : s.menuEnterFullScreen},
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _tracker.removeListener(_changed);
    _session.removeListener(_changed);
    ZsSheet.openViews.removeListener(_changed);
    FocusManager.instance.removeListener(_changed);
    unawaited(_chromeChanges.cancel());
    _settings.removeListener(_changed);
    graph.removeListener(_graphChanged);
    _bound?.model.removeListener(_changed);
    _bound?.preferences.removeListener(_changed);
    _bound?.sync?.removeListener(_changed);
    super.dispose();
  }

  void _chromeChanged(WindowChromeChange change) {
    final bool changed = change.chrome.fullScreen
        ? _fullScreenViews.add(change.viewId)
        : _fullScreenViews.remove(change.viewId);
    if (changed) {
      _changed();
    }
  }

  /// Sets the zoom to [percent]; null (grey) when [percent] is the zoom already.
  VoidCallback? _zoomTo(int percent) {
    if (percent == zoomStepOf(_settings.value.appearance.zoom)) {
      return null;
    }
    return () => unawaited(_settings.update((s) => s.copyWith.appearance(zoom: percent)));
  }

  void _graphChanged() {
    _bound?.model.removeListener(_changed);
    _bound?.preferences.removeListener(_changed);
    _bound?.sync?.removeListener(_changed);
    _bound = graph.value;
    _bound?.model.addListener(_changed);
    _bound?.preferences.addListener(_changed);
    _bound?.sync?.addListener(_changed);
    _changed();
  }

  void _changed() {
    if (_scheduled || _disposed) {
      return;
    }
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  /// [_run] of [action], which shows another window; null (grey) while a dialog is open.
  VoidCallback? _runUnlessDialog(AsyncValueGetter<Object?> action) => _dialogOpen ? null : _run(action);

  /// File › Open Recent: the session's Recent, each opening as the capsule's row does; grey while a dialog is open or
  /// without a recent project.
  PlatformMenuItem _openRecent(AppLocalizations s) {
    final List<ProjectEntry> recent = _session.recent;
    if (_dialogOpen || recent.isEmpty) {
      return PlatformMenuItem(label: s.menuOpenRecent);
    }
    return PlatformMenu(
      label: s.menuOpenRecent,
      menus: <PlatformMenuItem>[
        for (final ProjectEntry project in recent)
          PlatformMenuItem(
            label: project.name,
            onSelected: _run(() => openRecentProject(_session, _actions, project.path)),
          ),
      ],
    );
  }

  /// The values the top menus share, read once per [menus] call.
  _MenuState _menuState() {
    final GraphMenuBinding? ready = _ready;
    final GraphViewModel? model = ready?.model;
    final GraphLayout? layout = model?.layout;
    // Change: the target, and whether it is @.
    final String? target = model != null && model.hasActions ? model.actionTarget : null;
    final int? atNode = layout?.workingCopyIndex;
    // Go: the selection's first parent and first child.
    final String? selected = model?.selected;
    final int? selectedNode = selected == null ? null : layout?.indexOfKey(selected);
    final ({String? parent, String? child}) go = selectedNode == null
        ? (parent: null, child: null)
        : _goTargets(layout!, selectedNode);
    final String? key = _keyWindow;
    final projectKey = key == mainWindowKey;
    final bool canUndoRedo = projectKey && model != null && model.hasActions;
    return _MenuState(
      key: key,
      projectKey: projectKey,
      ready: ready,
      model: model,
      target: target,
      atNode: atNode,
      targetIsAt: target != null && atNode != null && layout!.keyOf(atNode) == target,
      named: target == null ? null : targetName(model!, target).short(),
      // Undo and Redo: Zanshin's own operation while the project window is key, unless a text field has focus.
      undoable: canUndoRedo ? model.undoable : null,
      redoable: canUndoRedo ? model.redoable : null,
      selected: selected,
      parent: go.parent,
      child: go.child,
      openProjects: _runUnlessDialog(_actions.openProjects),
    );
  }

  /// File: All Projects, Open Recent, Project Settings and Close Window.
  PlatformMenu _fileMenu(AppLocalizations s, _MenuState m) {
    final String? key = m.key;
    return PlatformMenu(
      label: s.menuFile,
      menus: <PlatformMenuItem>[
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            PlatformMenuItem(
              label: s.capsuleAllProjects,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyO, meta: true, shift: true),
              onSelected: m.openProjects,
            ),
            _openRecent(s),
            PlatformMenuItem(
              label: s.capsuleProjectSettings,
              onSelected: _session.repo == null
                  ? null
                  : _runUnlessDialog(() => _actions.openSettings(target: SettingsTarget.project)),
            ),
          ],
        ),
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            PlatformMenuItem(
              label: s.menuCloseWindow,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyW, meta: true),
              onSelected: key == null || _dialogOpen ? null : () => _windows.requestClose(key),
            ),
          ],
        ),
      ],
    );
  }

  /// Edit: Undo and Redo, the text field's items and Find.
  PlatformMenu _editMenu(AppLocalizations s, _MenuState m) => PlatformMenu(
    label: s.menuEdit,
    menus: <PlatformMenuItem>[
      _undoRedoGroup(s, m),
      PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformMenuItem(
            label: s.menuCut,
            shortcut: const SingleActivator(LogicalKeyboardKey.keyX, meta: true),
            onSelected: _intent(const CopySelectionTextIntent.cut(SelectionChangedCause.keyboard)),
          ),
          PlatformMenuItem(
            label: s.menuCopy,
            shortcut: const SingleActivator(LogicalKeyboardKey.keyC, meta: true),
            onSelected: _intent(CopySelectionTextIntent.copy),
          ),
          PlatformMenuItem(
            label: s.menuPaste,
            shortcut: const SingleActivator(LogicalKeyboardKey.keyV, meta: true),
            onSelected: _intent(const PasteTextIntent(SelectionChangedCause.keyboard)),
          ),
          PlatformMenuItem(
            label: s.menuSelectAll,
            shortcut: const SingleActivator(LogicalKeyboardKey.keyA, meta: true),
            onSelected: _intent(const SelectAllTextIntent(SelectionChangedCause.keyboard)),
          ),
        ],
      ),
      PlatformMenuItemGroup(
        members: <PlatformMenuItem>[
          PlatformMenuItem(
            label: s.menuFind,
            shortcut: const SingleActivator(LogicalKeyboardKey.keyF, meta: true),
            onSelected: _find(m.key, m.ready),
          ),
        ],
      ),
    ],
  );

  /// Edit › Find: Projects' own search while it is the [key] window, else the graph search of [ready] in the project
  /// window; grey while a dialog is open.
  VoidCallback? _find(String? key, GraphMenuBinding? ready) {
    final VoidCallback? projects = key == projectsWindowKey ? _projectsSearch.focus : null;
    final VoidCallback? focusSearch = ready?.focusSearch;
    return projects != null
        ? (_dialogOpen ? null : projects)
        : focusSearch == null
        ? null
        : () {
            _windows.activate(mainWindowKey);
            focusSearch();
          };
  }

  /// View: the layout, the card toggles, the tools, Zoom and full screen.
  PlatformMenu _viewMenu(AppLocalizations s, _MenuState m) {
    final GraphPreferences? preferences = m.projectKey ? m.ready?.preferences : null;
    return PlatformMenu(
      label: s.menuView,
      menus: <PlatformMenuItem>[
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            PlatformMenuItem(
              label: s.menuFree,
              shortcut: const SingleActivator(LogicalKeyboardKey.digit1, meta: true),
              onSelected: preferences == null ? null : () => preferences.setLayout(GraphMode.free),
            ),
            PlatformMenuItem(
              label: s.menuCompact,
              shortcut: const SingleActivator(LogicalKeyboardKey.digit2, meta: true),
              onSelected: preferences == null ? null : () => preferences.setLayout(GraphMode.compact),
            ),
          ],
        ),
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            PlatformMenuItem(
              label: s.menuDetailedCards,
              onSelected: preferences == null
                  ? null
                  : () => preferences.setDetailedCards(!preferences.options.detailedCards),
            ),
            PlatformMenuItem(
              label: s.menuGroupStacks,
              onSelected: preferences == null ? null : () => preferences.setGroupStacks(!preferences.groupStacks),
            ),
          ],
        ),
        _viewTools(s, preferences),
        // Zoom (DS readme › View): Settings › General › Zoom's steps, in every window; each item grey at its end.
        _zoomGroup(s),
        const PlatformMenuItemGroup(
          members: <PlatformMenuItem>[PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.toggleFullScreen)],
        ),
      ],
    );
  }

  /// View › Edit Configurations…, Show Minimap (through [preferences]) and Reload.
  PlatformMenuItemGroup _viewTools(AppLocalizations s, GraphPreferences? preferences) {
    final bool canReload = (_session.repo != null || graph.value != null) && !_dialogOpen;
    return PlatformMenuItemGroup(
      members: <PlatformMenuItem>[
        PlatformMenuItem(
          label: s.menuEditConfigurations,
          shortcut: const SingleActivator(LogicalKeyboardKey.keyL, meta: true, alt: true),
          onSelected: _runUnlessDialog(_actions.openRevsetConfigs),
        ),
        PlatformMenuItem(
          label: s.menuShowMinimap,
          onSelected: preferences == null ? null : () => preferences.setShowMinimap(!preferences.showMinimap),
        ),
        PlatformMenuItem(
          label: s.menuReload,
          shortcut: const SingleActivator(LogicalKeyboardKey.keyR, meta: true),
          onSelected: canReload
              ? () {
                  final GraphMenuBinding? bound = graph.value;
                  // A mounted graph's sync runs the Reload the top bar runs, with its toast.
                  if (bound?.sync case final GraphMenuSync sync) {
                    unawaited(sync.reload());
                    return;
                  }
                  _session.refresh();
                  bound?.model.reload();
                }
              : null,
        ),
      ],
    );
  }

  /// View › Zoom In, Zoom Out and Actual Size, each grey at its end.
  PlatformMenuItemGroup _zoomGroup(AppLocalizations s) {
    final int zoom = zoomStepOf(_settings.value.appearance.zoom);
    return PlatformMenuItemGroup(
      members: <PlatformMenuItem>[
        PlatformMenuItem(
          label: s.menuZoomIn,
          shortcut: const CharacterActivator('+', meta: true),
          onSelected: _zoomTo(zoomInFrom(zoom)),
        ),
        PlatformMenuItem(
          label: s.menuZoomOut,
          shortcut: const SingleActivator(LogicalKeyboardKey.minus, meta: true),
          onSelected: _zoomTo(zoomOutFrom(zoom)),
        ),
        PlatformMenuItem(
          label: s.menuActualSize,
          shortcut: const SingleActivator(LogicalKeyboardKey.digit0, meta: true),
          onSelected: _zoomTo(zoomActualSize),
        ),
      ],
    );
  }

  /// Help: the app's help (grey) and jj's documentation.
  PlatformMenu _helpMenu(AppLocalizations s) => PlatformMenu(
    label: s.menuHelp,
    menus: <PlatformMenuItem>[
      PlatformMenuItem(label: s.menuAppHelp(mainWindowTitle)),
      PlatformMenuItem(
        label: s.menuToolDocumentation('jj'), // l10n-ignore: jj's name
        onSelected: _run(() => _openUrl(jjDocumentationUrl)),
      ),
    ],
  );
}

/// What the top menus share in one [AppMenuModel.menus] call: the key window, the bound graph while its items may act,
/// the Change target, Undo and Redo, the Go targets and the Projects command.
@immutable
class _MenuState {
  const _MenuState({
    required this.key,
    required this.projectKey,
    required this.ready,
    required this.model,
    required this.target,
    required this.atNode,
    required this.targetIsAt,
    required this.named,
    required this.undoable,
    required this.redoable,
    required this.selected,
    required this.parent,
    required this.child,
    required this.openProjects,
  });

  /// The key of the key window, or null.
  final String? key;

  /// Whether the project window is key: Undo and Redo of an operation and the graph's Change, Go and View items act only
  /// then, so their shortcuts change neither the repository nor the graph from another window.
  final bool projectKey;

  /// The bound graph while its items may act.
  final GraphMenuBinding? ready;

  /// [ready]'s graph.
  final GraphViewModel? model;

  /// The Change items' target, or null.
  final String? target;

  /// The working copy's node, or null.
  final int? atNode;

  /// Whether [target] is @.
  final bool targetIsAt;

  /// [target]'s name in the item titles.
  final String? named;

  /// Zanshin's own operation Undo acts on; null without [projectKey].
  final GraphOutcome? undoable;

  /// Zanshin's own operation Redo acts on; null without [projectKey].
  final GraphOutcome? redoable;

  /// The selected change, or null.
  final String? selected;

  /// The selection's first parent, for Go.
  final String? parent;

  /// The selection's first child, for Go.
  final String? child;

  /// Window › Projects and File › All Projects; null while a dialog is open.
  final VoidCallback? openProjects;

  /// [action] on the target; grey without one, while the target is @ when [notOnAt], and without [projectKey].
  VoidCallback? change(GraphActionFor action, {bool notOnAt = false}) {
    final String? target = this.target;
    final GraphViewModel? model = this.model;
    return !projectKey || target == null || (notOnAt && targetIsAt)
        ? null
        : AppMenuModel._run(() {
            final GraphLayout? layout = model!.layout;
            // A divergent @ runs as `@`: jj resolves it after the pre-verb snapshot.
            return model.run(action(layout == null ? target : graphRunKey(layout, target)));
          });
  }

  /// Selects and reveals [key]; grey without one, and without [projectKey].
  VoidCallback? goTo(String? key) {
    final GraphViewModel? model = this.model;
    return !projectKey || key == null
        ? null
        : () {
            model!
              ..select(key)
              ..revealKey(key);
          };
  }
}

/// The native menu bar over [child]: [model]'s menus, or the boot's system items until it arrives. Its shape stays the
/// same either way, so [child] (the window manager) is never rebuilt from scratch.
class AppMenuBar extends StatelessWidget {
  /// The menu bar of [model] above [child].
  const AppMenuBar({required this.model, required this.child, super.key});

  static Future<void> _apply(Map<String, Object> state) async {
    try {
      await menuStateChannel.invokeMethod<void>('apply', state);
    } on MissingPluginException {
      // No runner handler: tests and other platforms.
    } on PlatformException catch (error) {
      _log.warning('The menu state was not applied', error);
    }
  }

  /// The menus' state; null during the boot. The boot builds the menu bar before the DI graph exists, so the model
  /// arrives through this listenable.
  final ValueListenable<AppMenuModel?> model;

  /// The windows.
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppMenuModel?>(
    valueListenable: model,
    builder: (context, model, child) => ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[model]),
      builder: (context, child) {
        final AppLocalizations strings = platformStrings();
        if (model case final AppMenuModel model) {
          final Map<String, Object> state = model.nativeState(strings);
          // After the frame: behind the engine's `Menu.setMenus` of this build on the same messenger.
          WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_apply(state)));
        }
        return PlatformMenuBar(
          menus: model?.menus(strings) ?? AppMenuModel.bootMenus(strings),
          child: child,
        );
      },
      child: child,
    ),
    child: child,
  );
}
