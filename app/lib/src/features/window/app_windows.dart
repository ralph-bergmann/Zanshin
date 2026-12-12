// SPDX-License-Identifier: MIT

// The windowing API is experimental and only reachable through implementation
// imports; see https://github.com/flutter/flutter/issues/30701.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'dart:async';
import 'dart:math' show min;
import 'dart:ui' show AppExitType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/src/widgets/_window_macos.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'remembered_dialog_window_controller.dart';
import 'remembered_window_controller.dart';

export 'remembered_window_controller.dart'
    show DialogWindowPlan, NativeWindowPlan, ProjectWindowPlan, WindowChromeKind, WindowFrameMode, WindowLevel;

final _log = Logger('zanshin.window');

/// The one project window's key, which is also its frame key whichever project it shows (decision 16.42 j).
const mainWindowKey = 'main';

/// Title of the main window.
const mainWindowTitle = 'Zanshin'; // l10n-ignore: the product name

/// The Projects window's key (Story 11.6; decision 16.13).
const projectsWindowKey = 'projects';

/// The Settings window's key (Story 11.7).
const settingsWindowKey = 'settings';

/// The jj log Configurations window's key (Story 10.22; decision 16.19).
const revsetConfigsWindowKey = 'revset-configs';

/// The Push window's key (Story 11.31).
const pushWindowKey = 'push';

/// First-launch content size of a project window; afterwards the frame
/// remembered under the window's key wins.
const defaultWindowSize = Size(1200, 800);

/// Smallest content size of the project window (decision 16.37; DS readme.md:193), the default of every project
/// window; a dialog window passes its own ([DialogWindowSpec.constraints]) and never takes this one.
const defaultWindowConstraints = BoxConstraints(minWidth: 880, minHeight: 560);

/// The project window's traffic-light centre line at [zoom], in native points from the window's top edge: the top
/// bar's centre, `--tl-mid-y` × the zoom (30.6 · 34 · 37.4 · 42.5 · 51 at 90–150 %), so the bar keeps 12 × zoom to the
/// top edge (Story 11.27).
double projectButtonMidY(double zoom) => ZsMetrics.standard.tlMidY * zoom;

/// The app's windows, keyed so the same window never opens twice.
///
/// Every window is created from Dart and lives in the [WindowRegistry] that [WindowManager] owns. A destroyed
/// window removes itself again.
///
/// - **Kinds:** a project window (the regular `WindowController`, the main chrome, [defaultWindowConstraints]) or,
///   with a [DialogWindowSpec], a parentless dialog window with its own constraints.
/// - **Exit rule** (decision 16.42 f): the process ends when a window unregisters and no open window keeps it alive.
///   A project window always does; a dialog window as its spec says (Projects yes, Settings and Configurations no).
///   The runner no longer terminates on its own when the last window closes.
/// - **Close requests** (the red button) go to the key's close handler ([setCloseHandler]); a key without one is
///   destroyed at once.
/// - **Close guards** ([addCloseGuard], [mayClose]) are the hook for 10.22's "Discard changes?": closing the project
///   and quitting ask them first.
/// - **Leave guards** ([addLeaveGuard]) are asked with the [LeaveKind]: the app's leave sheet asks whether to wait
///   for the open project's push or fetch, and on a quit also for the Projects window's clone or creation, or to stop
///   them. A close or a switch asks every close guard first and the leave guards after them; a quit asks all guards
///   of both kinds front window first, each guard naming the window it asks in. A close guard can ask to come before
///   every leave guard on a quit too: the leave sheet goes away by itself when its work ends, so a question that must
///   not be missed comes before it.
class AppWindows {
  AppWindows({
    this.createController = createRememberedWindow,
    this.exitProcess = _exitProcess,
    this.placeButtons = placeRememberedWindowButtons,
    this.followDialog = followRememberedDialog,
    this.stackWindows = stackRememberedWindows,
    this.markEdited = markRememberedWindowEdited,
  });

  static void _activate(BaseWindowController controller) {
    switch (controller) {
      case final WindowController window:
        window.activate();
      case final DialogWindowController dialog:
        dialog.activate();
      case _:
        break;
    }
  }

  /// Builds the native window controller. Defaults to the real one; a test
  /// passes a factory over the generic controllers instead.
  final AppWindowFactory createController;

  /// Ends the process once no window keeps it alive. Injected for tests as
  /// well: the test binding refuses a required application exit outright.
  final AsyncCallback exitProcess;

  /// Moves a project window's traffic lights to the zoomed line; a test records the calls instead.
  final WindowButtonPlacer placeButtons;

  /// Moves the open dialog, called again, over the visible project window when it sits on another display, limited to
  /// the visible area there, and answers whether it moved it; a test records the calls instead (the real follower,
  /// [followRememberedDialog], needs the runner).
  final DialogFollower followDialog;

  /// Answers the keys of the open windows front to back, for the order a quit asks the guards in; a test answers a
  /// given order instead (the real one, [stackRememberedWindows], needs the runner).
  final WindowStacking stackWindows;

  /// Tells the native window whether it holds unsaved edits; a test records the calls instead (the real marker,
  /// [markRememberedWindowEdited], needs the runner).
  final WindowEditedMarker markEdited;

  /// The open windows by key.
  final _open = <String, _OpenWindow>{};

  /// The keys reported as holding unsaved edits ([setEdited]); a key is forgotten when its open window closes.
  final _edited = <String>{};

  /// The windows being created, by key, so a second open of the same key waits for the first, and a window on its
  /// way counts for the exit rule.
  final _creating = <String, ({Future<WindowEntry> future, bool keepsAppAlive})>{};

  final _closeHandlers = <String, CloseHandler>{};
  final _moveHandlers = <String, MoveHandler>{};
  final _guards = <_GuardEntry>[];
  final _leaveGuards = <({LeaveGuard guard, LeaveGuardWindow? window})>[];
  final _attached = Completer<void>();

  /// The registry [WindowManager] owns — see [attach].
  WindowRegistry? _registry;
  double _zoom = 1;

  /// Completes once a registry is attached: from then on windows can be registered.
  Future<void> get attached => _attached.future;

  /// The app-wide zoom factor (Story 11.20; 1 is Actual Size): every window's minimum is its spec's × the zoom.
  double get zoom => _zoom;

  /// Sets the zoom: every open window with a minimum, except one sized to its content (whose content scales its own),
  /// gets its spec's constraints × [value]; a window below its new minimum grows to it, a larger one keeps its frame.
  /// The project window's traffic lights move to [projectButtonMidY] at [value]; dialog windows keep the system's.
  set zoom(double value) {
    if (value == _zoom) {
      return;
    }
    _zoom = value;
    for (final _OpenWindow open in _open.values) {
      _applyZoom(open, value);
    }
  }

  /// The captured registry, or a loud failure.
  ///
  /// Both callers are on the dangerous side of the seam: without a registry a
  /// created window would never be rendered, and the exit rule would never fire
  /// — the app would sit there with no window and no way to quit. Better to blow
  /// up than to do nothing.
  WindowRegistry get _attachedRegistry {
    final WindowRegistry? registry = _registry;
    if (registry == null) {
      throw StateError(
        'No WindowRegistry attached. The first window built must pass through '
        'capture() (or attach() must be called) before windows are registered.',
      );
    }
    return registry;
  }

  /// Takes over the registry of the running [WindowManager].
  ///
  /// [WindowManager] keeps its registry private; the only way in is
  /// [WindowRegistry.of] from a window's content, so [capture] wraps every
  /// window builder and hands it over on the first build. The first call wins:
  /// every window resolves the same registry.
  void attach(WindowRegistry registry) {
    if (_registry != null) {
      return;
    }
    _registry = registry;
    _attached.complete();
  }

  /// Wraps [builder] so the window it builds hands its registry to [attach].
  WidgetBuilder capture(WidgetBuilder builder) => (context) {
    attach(WindowRegistry.of(context));
    return builder(context);
  };

  /// Whether the window [key] is open (or being created).
  bool isOpen(String key) => _open.containsKey(key) || _creating.containsKey(key);

  /// The controller of the open window [key], or null.
  BaseWindowController? controllerOf(String key) => _open[key]?.entry.controller;

  /// Creates the window for [key] and returns its entry **without**
  /// registering it.
  ///
  /// A project window takes [size] (default [defaultWindowSize]) and [constraints] (default
  /// [defaultWindowConstraints]); with a [dialog] spec the window is a dialog window, which takes its size and
  /// constraints from the spec only — passing [size] or [constraints] as well is an [ArgumentError]. A dialog opens
  /// centred over the open window [over] when given, else over the project window.
  ///
  /// The very first window has to exist before `runWidget`: the engine only
  /// shows a window once it has presented a frame, and only the warm-up frame
  /// is timer-driven — every later frame waits for the display link of a view
  /// that would not exist yet. So the first window goes into
  /// [WindowManager.initialWindows], not into the registry.
  Future<WindowEntry> create({
    required String key,
    required String title,
    required WidgetBuilder builder,
    Size? size,
    BoxConstraints? constraints,
    DialogWindowSpec? dialog,
    String? over,
  }) async {
    if (isOpen(key)) {
      // Overwriting would leave the open window registered but unreachable:
      // no longer activatable, and its key freed for a second native window.
      throw StateError('A window for "$key" is already open; use openOrActivate.');
    }
    if (dialog != null && (size != null || constraints != null)) {
      throw ArgumentError('A dialog window takes its size and constraints from its DialogWindowSpec.');
    }
    if (dialog != null && dialog.size == null && dialog.constraints.smallest != Size.zero) {
      throw ArgumentError('A window sized to its content takes no minimum constraints; it would never show.');
    }
    final BoxConstraints spec = dialog?.constraints ?? constraints ?? defaultWindowConstraints;
    final BoxConstraints zoomed = spec * _zoom;
    final Size? specSize = dialog == null ? size ?? defaultWindowSize : dialog.size;
    // Recorded before the first await, so a second open of the key sees it.
    final Future<WindowEntry> creating = _create(
      key: key,
      title: title,
      builder: builder,
      // At least the zoomed minimum (Story 11.20).
      size: specSize == null
          ? null
          : Size(
              specSize.width < zoomed.minWidth ? zoomed.minWidth : specSize.width,
              specSize.height < zoomed.minHeight ? zoomed.minHeight : specSize.height,
            ),
      constraints: zoomed,
      specConstraints: spec,
      dialog: dialog,
      over: over == null ? null : controllerOf(over),
    );
    _creating[key] = (future: creating, keepsAppAlive: dialog?.keepsAppAlive ?? true);
    try {
      return await creating;
    } finally {
      _creating.remove(key);
    }
  }

  /// Opens the window for [key], or brings it to the front when it is already open; [size], [constraints] and
  /// [dialog] as for [create]. An open dialog window first moves to the project window's display, limited to the visible
  /// area there ([followDialog]), and comes to the front only if it is still open then; a failed move is logged and it
  /// still comes to the front.
  Future<void> openOrActivate({
    required String key,
    required String title,
    required WidgetBuilder builder,
    Size? size,
    BoxConstraints? constraints,
    DialogWindowSpec? dialog,
  }) async {
    if (_creating[key] case (:final Future<WindowEntry> future, keepsAppAlive: _)) {
      // The first open registers the window, and the engine shows it key on its first frame; activating it before
      // that frame would show an empty window.
      await future;
      return;
    }
    if (_open[key]?.entry.controller case final BaseWindowController open) {
      if (open is DialogWindowController) {
        _moveHandlers[key]?.call(DialogMove.started);
        var moved = false;
        try {
          moved = await followDialog(open);
        } catch (error, stackTrace) {
          _log.warning('Moving the window $key to the project window failed', error, stackTrace);
        }
        if (!identical(controllerOf(key), open)) {
          return;
        }
        _moveHandlers[key]?.call(moved ? DialogMove.moved : DialogMove.stayed);
      }
      _activate(open);
      return;
    }
    register(
      await create(key: key, title: title, builder: builder, size: size, constraints: constraints, dialog: dialog),
    );
  }

  /// Brings the open window [key] to the front; nothing when it is not open.
  void activate(String key) {
    if (controllerOf(key) case final BaseWindowController open) {
      _activate(open);
    }
  }

  /// Brings the open window [key] back when it is minimised, then to the front; nothing when it is not open.
  void raise(String key) {
    if (controllerOf(key) case final WindowController window when window.isMinimized) {
      window.setMinimized(false);
    }
    activate(key);
  }

  /// The Flutter view id of the open window [key], or null.
  int? viewIdOf(String key) => controllerOf(key)?.rootView.viewId;

  /// The key of the open window showing the Flutter view [viewId], or null.
  String? keyOfView(int viewId) {
    for (final MapEntry<String, _OpenWindow> open in _open.entries) {
      if (open.value.entry.controller.rootView.viewId == viewId) {
        return open.key;
      }
    }
    return null;
  }

  /// Destroys the window [key] (it unregisters itself); nothing when it is not open.
  void close(String key) => controllerOf(key)?.destroy();

  /// Asks to close the open window [key] as its red button does (⌘W): its close handler, else it is destroyed.
  void requestClose(String key) {
    if (controllerOf(key) case final BaseWindowController controller) {
      _closeRequested(key, controller);
    }
  }

  /// Runs [handler] instead of destroying the window [key] when the user asks to close it (the red button); null
  /// restores the default, which destroys it.
  void setCloseHandler(String key, CloseHandler? handler) {
    if (handler == null) {
      _closeHandlers.remove(key);
    } else {
      _closeHandlers[key] = handler;
    }
  }

  /// Tells [handler] when the open dialog window [key] is called again: [DialogMove.started] before [followDialog] runs,
  /// then by its answer [DialogMove.moved] or [DialogMove.stayed], which a window that closed meanwhile does not hear.
  /// A size the window takes in between is the runner's, not the user's. Null removes the handler.
  void setMoveHandler(String key, MoveHandler? handler) {
    if (handler == null) {
      _moveHandlers.remove(key);
    } else {
      _moveHandlers[key] = handler;
    }
  }

  /// Adds [guard], which asks in the window [window], to what [mayClose] asks; the returned callback removes it again.
  /// With [beforeLeaveGuards] a quit asks it before every leave guard, whichever window lies in front.
  VoidCallback addCloseGuard(CloseGuard guard, {String? window, bool beforeLeaveGuards = false}) {
    final _GuardEntry entry = (guard: guard, window: window, beforeLeaveGuards: beforeLeaveGuards);
    _guards.add(entry);
    return () => _guards.remove(entry);
  }

  /// Adds [guard], which asks for a kind of leaving in the window [window] answers for it, to what [mayClose] asks
  /// after the close guards; the returned callback removes it again.
  VoidCallback addLeaveGuard(LeaveGuard guard, {LeaveGuardWindow? window}) {
    final ({LeaveGuard guard, LeaveGuardWindow? window}) entry = (guard: guard, window: window);
    _leaveGuards.add(entry);
    return () => _leaveGuards.remove(entry);
  }

  /// Asks every close guard in the order they were added, then every leave guard with [kind]; answers false at the
  /// first that refuses. A quit asks them front window first ([stackWindows]; a stable sort, a guard whose window is
  /// not open last), since each guard brings its window to the front before it asks. A close guard added to come before
  /// the leave guards moves up to the first of them.
  Future<bool> mayClose({LeaveKind kind = LeaveKind.close}) async {
    final leaveAsks = <_GuardEntry>[
      for (final (:LeaveGuard guard, :LeaveGuardWindow? window) in _leaveGuards)
        (guard: () => guard(kind), window: window?.call(kind), beforeLeaveGuards: false),
    ];
    final asks = <_GuardEntry>[..._guards, ...leaveAsks];
    // Guards of one window keep their order without asking the runner.
    if (kind == LeaveKind.quit && <String?>{for (final ask in asks) ask.window}.nonNulls.length > 1) {
      final List<String> front = await _frontToBack();
      int place(String? window) => switch (front.indexOf(window ?? '')) {
        -1 => front.length,
        final int index => index,
      };
      final int firstLeave = leaveAsks.map((ask) => place(ask.window)).fold(front.length, min);
      int turn(_GuardEntry ask) => ask.beforeLeaveGuards ? min(place(ask.window), firstLeave) : place(ask.window);
      mergeSort(asks, compare: (a, b) => turn(a).compareTo(turn(b)));
    }
    for (final ask in asks) {
      if (!await ask.guard()) {
        return false;
      }
    }
    return true;
  }

  /// Whether [key] was last reported as holding unsaved edits ([setEdited]) and its window has not closed since.
  bool isEdited(String key) => _edited.contains(key);

  /// Keeps whether [key] holds unsaved edits, whether or not its window is open. On a change it tells the native
  /// window only while that window is open ([markEdited]), which shows the dot in its close button and the mark in the
  /// Window menu. The state is forgotten when the open window closes. A failing marker is logged; the state still
  /// follows.
  void setEdited(String key, {required bool edited}) {
    if (edited == isEdited(key)) {
      return;
    }
    if (edited) {
      _edited.add(key);
    } else {
      _edited.remove(key);
    }
    if (controllerOf(key) case final BaseWindowController controller) {
      unawaited(_markEdited(key, controller, edited));
    }
  }

  /// Adds [entry] to the registry, which renders its window.
  void register(WindowEntry entry) => _attachedRegistry.register(entry);

  /// Removes [entry] from the registry; once no open window keeps the app alive the process ends, because in this
  /// runner shape AppKit no longer does it.
  ///
  /// Also takes windows this instance does not key, so the splash goes through the same exit rule.
  void unregister(WindowEntry entry) {
    _open.removeWhere((key, open) {
      final bool closed = identical(open.entry, entry);
      if (closed) {
        _edited.remove(key);
      }
      return closed;
    });
    _attachedRegistry.unregister(entry);
    if (!_open.values.any((open) => open.keepsAppAlive) && !_creating.values.any((open) => open.keepsAppAlive)) {
      unawaited(exitProcess());
    }
  }

  /// The keys of the open windows front to back; none when the order cannot be read, which keeps the guards' order.
  Future<List<String>> _frontToBack() async {
    try {
      return await stackWindows(<String, BaseWindowController>{
        for (final MapEntry<String, _OpenWindow>(:String key, :_OpenWindow value) in _open.entries)
          key: value.entry.controller,
      });
    } catch (error, stackTrace) {
      _log.warning('Reading the order of the windows failed', error, stackTrace);
      return const <String>[];
    }
  }

  Future<void> _markEdited(String key, BaseWindowController controller, bool edited) async {
    try {
      await markEdited(controller, edited);
    } catch (error, stackTrace) {
      _log.warning('Setting the edited state of the window $key to $edited failed', error, stackTrace);
    }
  }

  Future<WindowEntry> _create({
    required String key,
    required String title,
    required WidgetBuilder builder,
    required Size? size,
    required BoxConstraints constraints,
    required BoxConstraints specConstraints,
    required DialogWindowSpec? dialog,
    required BaseWindowController? over,
  }) async {
    final lifecycle = AppWindowLifecycle._(this, key);
    final BaseWindowController controller = await createController(
      AppWindowRequest(
        key: key,
        title: title,
        delegate: lifecycle,
        constraints: constraints,
        size: size,
        dialog: dialog,
        zoom: _zoom,
        over: over,
      ),
    );
    final entry = WindowEntry(controller: controller, builder: capture(builder));
    lifecycle._entry = entry;
    _open[key] = (
      entry: entry,
      keepsAppAlive: dialog?.keepsAppAlive ?? true,
      constraints: specConstraints,
      contentSized: size == null,
    );
    return entry;
  }

  /// Gives the [open] window its spec's constraints × [factor] unless it is sized to its content; a window below its
  /// new minimum grows to it, and a project window's traffic lights move to [projectButtonMidY] at [factor].
  void _applyZoom(_OpenWindow open, double factor) {
    if (open.contentSized) {
      return;
    }
    final BaseWindowController controller = open.entry.controller;
    final BoxConstraints constraints = open.constraints * factor;
    final Size current = controller.contentSize;
    final grown = Size(
      current.width < constraints.minWidth ? constraints.minWidth : current.width,
      current.height < constraints.minHeight ? constraints.minHeight : current.height,
    );
    switch (controller) {
      case final WindowController window:
        window.setConstraints(constraints);
        if (grown != current) {
          window.setSize(grown);
        }
        unawaited(
          placeButtons(window, projectButtonMidY(factor)).catchError((Object error, StackTrace stackTrace) {
            _log.warning("Moving the project window's traffic lights failed", error, stackTrace);
          }),
        );
      case final DialogWindowController dialog:
        dialog.setConstraints(constraints);
        if (grown != current) {
          dialog.setSize(grown);
        }
      case _:
        break;
    }
  }

  void _closeRequested(String key, BaseWindowController controller) {
    final CloseHandler? handler = _closeHandlers[key];
    if (handler == null) {
      controller.destroy();
      return;
    }
    // WHY a timer: Flutter's macOS windowing calls the red button's delegate straight from AppKit
    // (`FlutterWindowOwner windowShouldClose:`), outside an engine task, and the engine drains microtasks only after
    // its own tasks — in an inactive app the next one is the focus event, so every `await` of the handler would stall
    // until then. A timer is such a task, posted now. Upstream: https://github.com/flutter/flutter/issues/195963
    // (drop the timer once it is fixed).
    Timer.run(
      () => unawaited(
        handler().catchError((Object error, StackTrace stackTrace) {
          _log.severe('Closing the window $key failed', error, stackTrace);
        }),
      ),
    );
  }
}

/// How a dialog window is made: a parentless `DialogWindowControllerMacOS` (Story 11.12 item 1).
///
/// - [constraints] are required: a dialog window passes its own minimum and never inherits the project window's
///   (Claude's proposal, 11.4's note).
/// - [size] null sizes the window to its content; it then needs finite maximum [constraints] (r3out windows.md C3)
///   and no minimum: the engine reports the window's still empty view first, and metrics below a minimum are refused
///   (`FlutterEngineSendWindowMetricsEvent`: "Width and height must be within the specified constraints"), so the
///   window would never get its first frame. Its width comes from the content (a stretched column takes the maximum).
///   The runner places it once its content size is known.
/// - [chrome], [frame] and [level] reach the runner's `restore`; [keepsAppAlive] decides the exit rule (decision
///   16.42 f): Projects keeps the app alive, Settings and Configurations do not.
@immutable
class DialogWindowSpec {
  /// A dialog within [constraints]; see the class for the rest.
  const DialogWindowSpec({
    required this.constraints,
    this.size,
    this.resizable = true,
    this.chrome = WindowChromeKind.secondary,
    this.frame = WindowFrameMode.full,
    this.level = WindowLevel.normal,
    this.keepsAppAlive = false,
  });

  /// The window's content constraints, its minimum included.
  final BoxConstraints constraints;

  /// The first-launch content size, or null for a window sized to its content.
  final Size? size;

  /// Whether the user can resize the window (and zoom it).
  final bool resizable;

  /// The chrome the runner gives the window.
  final WindowChromeKind chrome;

  /// What the runner remembers of the window's frame.
  final WindowFrameMode frame;

  /// The window's level.
  final WindowLevel level;

  /// Whether an open window of this kind keeps the process running.
  final bool keepsAppAlive;
}

/// A confirmation's window (DS ConfirmDialog.prompt.md): sized to its content at most 420 wide and 740 high, not
/// resizable, opening centred over the window it belongs to, without title-bar buttons, above every window of the app
/// while Zanshin is active and app-modal while open, and it does not keep the app alive.
const confirmWindowSpec = DialogWindowSpec(
  constraints: BoxConstraints(maxWidth: 420, maxHeight: 740),
  resizable: false,
  chrome: WindowChromeKind.alert,
  frame: WindowFrameMode.position,
  level: WindowLevel.modalWhileActive,
);

/// The Projects window's title, for the Window menu and Mission Control (Story 11.6), in the platform's strings.
String get projectsWindowTitle => platformStrings().projectsTitle;

/// The Projects window (DS readme.md:191): 900 × 640, resizable down to 680 × 440, its size
/// remembered (it opens centred over the project window), the normal level, and it keeps the app alive.
const projectsWindowSpec = DialogWindowSpec(
  size: Size(900, 640),
  constraints: BoxConstraints(minWidth: 680, minHeight: 440),
  keepsAppAlive: true,
);

/// The Settings window (DS readme.md:189, Window.prompt.md): sized to its content at 620 wide
/// and at most 740 high, resizable (and zoomable), opening centred over the project window (nothing of its frame
/// remembered), and it does not keep the app alive.
/// No minimum at creation: a window sized to its content takes none (see [DialogWindowSpec.size]); the content sets
/// [settingsWindowMinimum] once its first frame is up and keeps its height following the shown tab until the user
/// resizes it (`SettingsHeightFollower`).
const settingsWindowSpec = DialogWindowSpec(
  constraints: BoxConstraints(maxWidth: 620, maxHeight: 740),
  frame: WindowFrameMode.position,
);

/// The Settings window's smallest content size (Story 11.19), set after its first frame.
const settingsWindowMinimum = Size(620, 420);

/// The jj log Configurations window (DS RevsetDialog.prompt.md, its 820 px minimum): 880 × 580,
/// resizable down to 820 × 460, its size remembered (it opens centred over the project window), floating above the
/// project window while Zanshin is active, and it does not keep the app alive.
const revsetConfigsWindowSpec = DialogWindowSpec(
  size: Size(880, 580),
  constraints: BoxConstraints(minWidth: 820, minHeight: 460),
  level: WindowLevel.floatingWhileActive,
);

/// The Push window (DS readme.md, Feedback Study 4c): not modal, sized to its content at 560 wide and at
/// most 740 high, resizable (and zoomable) like Settings, opening centred over the project window, floating above
/// the project window while Zanshin is active like jj log Configurations, and it does not keep the app alive. No
/// minimum at creation (see [DialogWindowSpec.size]); the content sets [pushWindowMinimum] after its first frame and
/// keeps its height following the list until the user resizes it.
const pushWindowSpec = DialogWindowSpec(
  constraints: BoxConstraints(maxWidth: 560, maxHeight: 740),
  frame: WindowFrameMode.position,
  level: WindowLevel.floatingWhileActive,
);

/// The Push window's smallest content size (Story 11.31), set after its first frame.
const pushWindowMinimum = Size(560, 360);

/// What [AppWindows] asks its [AppWindowFactory] for: the window [key] titled [title], with [dialog]'s spec or, for a
/// project window, of [size] within [constraints]; its lifecycle runs through [delegate], at [zoom]; a dialog opens
/// over the window [over] when given.
@immutable
class AppWindowRequest {
  /// The request for the window [key].
  const AppWindowRequest({
    required this.key,
    required this.title,
    required this.delegate,
    required this.constraints,
    this.size,
    this.dialog,
    this.zoom = 1,
    this.over,
  });

  /// The window's key, also its frame key.
  final String key;

  /// The window's title.
  final String title;

  /// The window's lifecycle: hand it to the controller as its delegate.
  final AppWindowLifecycle delegate;

  /// The content constraints: the project window's, or [dialog]'s, × the zoom.
  final BoxConstraints constraints;

  /// The first-launch content size, at least the zoomed minimum; null only for a dialog sized to its content.
  final Size? size;

  /// The dialog window's spec, or null for a project window.
  final DialogWindowSpec? dialog;

  /// The app-wide zoom the window opens at; a project window's traffic lights follow it ([projectButtonMidY]).
  final double zoom;

  /// The open window a dialog opens centred over, or null for the project window.
  final BaseWindowController? over;
}

/// Creates the native window behind [AppWindows.create]: a `WindowController` for a project window, a
/// `DialogWindowController` for a dialog window.
///
/// The seam exists for tests: the real factory ([createRememberedWindow]) reaches the engine through FFI and a
/// method channel, neither of which a widget test can serve.
typedef AppWindowFactory = Future<BaseWindowController> Function(AppWindowRequest request);

/// What the native window for [request] is made of: for a project window a [ProjectWindowPlan] of [request]'s size
/// ([defaultWindowSize] without one) within its constraints, its traffic lights on [projectButtonMidY] at the
/// request's zoom; for a dialog window a [DialogWindowPlan] from its [DialogWindowSpec] — size, constraints,
/// resizable, frame and level.
///
/// Pure, so a test pins every request kind's plan; [createRememberedWindow] only carries it out.
NativeWindowPlan planNativeWindow(AppWindowRequest request) {
  final DialogWindowSpec? dialog = request.dialog;
  if (dialog == null) {
    return ProjectWindowPlan(
      key: request.key,
      title: request.title,
      size: request.size ?? defaultWindowSize,
      constraints: request.constraints,
      buttonMidY: projectButtonMidY(request.zoom),
    );
  }
  return DialogWindowPlan(
    key: request.key,
    title: request.title,
    // The request's: the spec's, zoomed (Story 11.20).
    size: request.size,
    constraints: request.constraints,
    resizable: dialog.resizable,
    chrome: dialog.chrome,
    frame: dialog.frame,
    level: dialog.level,
  );
}

/// The real [AppWindowFactory]: carries out [planNativeWindow]'s plan — a [RememberedWindowController] for a project
/// window, a [RememberedDialogWindowController] for a dialog window, over the NSWindow of the request's `over`.
///
/// The plan is the tested part; what needs the engine is the controller's constructor call with the plan's values and
/// the channel call with its runner arguments.
Future<BaseWindowController> createRememberedWindow(AppWindowRequest request) => switch (planNativeWindow(request)) {
  final ProjectWindowPlan plan => RememberedWindowController.create(plan, delegate: request.delegate),
  final DialogWindowPlan plan => RememberedDialogWindowController.create(
    plan,
    delegate: request.delegate,
    over: _handleOf(request.over),
  ),
};

/// The real [AppWindows.stackWindows]: the keys of the [open] windows in the order the runner answers their NSWindow
/// handles, front first; a window the runner does not list, or one without a native window, is left out.
Future<List<String>> stackRememberedWindows(Map<String, BaseWindowController> open) async {
  final keys = <int, String>{
    for (final MapEntry<String, BaseWindowController>(:String key, :BaseWindowController value) in open.entries)
      if (_handleOf(value) case final int handle) handle: key,
  };
  return <String>[for (final int handle in await sendOrder()) ?keys[handle]];
}

/// Answers the keys of the open windows front to back; see [AppWindows.stackWindows].
///
/// The seam exists for tests: the real one ([stackRememberedWindows]) needs the runner.
typedef WindowStacking = Future<List<String>> Function(Map<String, BaseWindowController> open);

/// The real [WindowButtonPlacer]: tells the runner through a [RememberedWindowController]; any other controller has
/// no runner chrome to move.
Future<void> placeRememberedWindowButtons(WindowController window, double buttonMidY) async {
  if (window is RememberedWindowController) {
    await window.placeButtons(buttonMidY);
  }
}

/// Moves the project [window]'s traffic lights to [buttonMidY] native points from its top edge, after a zoom change.
///
/// The seam exists for tests: the real placer ([placeRememberedWindowButtons]) needs the runner.
typedef WindowButtonPlacer = Future<void> Function(WindowController window, double buttonMidY);

/// The real [AppWindows.followDialog]: tells the runner through a [FollowsProjectWindow] (a
/// [RememberedDialogWindowController]) and hands on its answer; any other controller has no runner frame to move: false.
Future<bool> followRememberedDialog(DialogWindowController dialog) async => switch (dialog) {
  final FollowsProjectWindow following => await following.follow(),
  _ => false,
};

/// Moves an open dialog, called again, over the visible project window when it sits on another display, limited to the
/// visible area there; answers whether it moved it.
///
/// The seam exists for tests: the real follower ([followRememberedDialog]) needs the runner.
typedef DialogFollower = Future<bool> Function(DialogWindowController dialog);

/// The real [AppWindows.markEdited]: tells the runner through the NSWindow handle of [window]; a controller without a
/// native window has nothing to mark.
Future<void> markRememberedWindowEdited(BaseWindowController window, bool edited) async {
  if (_handleOf(window) case final int handle) {
    await sendEdited(window: handle, edited: edited);
  }
}

/// Tells the native window whether it holds unsaved edits; see [AppWindows.setEdited].
///
/// The seam exists for tests: the real marker ([markRememberedWindowEdited]) needs the runner.
typedef WindowEditedMarker = Future<void> Function(BaseWindowController window, bool edited);

/// Runs instead of destroying a window when the user asks to close it (the red button, ⌘W); see
/// [AppWindows.setCloseHandler].
typedef CloseHandler = AsyncCallback;

/// The steps of an open dialog window called again; see [AppWindows.setMoveHandler].
enum DialogMove {
  /// The runner is asked to move the window to the project window's display.
  started,

  /// The runner moved it.
  moved,

  /// The window stayed: it was on that display already, or the move failed.
  stayed,
}

/// Hears the steps of an open dialog window called again; see [AppWindows.setMoveHandler].
typedef MoveHandler = ValueChanged<DialogMove>;

/// Answers whether a window may close, the app may quit or the open project may be left; false refuses.
/// [AppWindows.mayClose] asks every guard added with [AppWindows.addCloseGuard].
typedef CloseGuard = AsyncValueGetter<bool>;

/// Why [AppWindows.mayClose] asks: the project window closes, another project opens, or the app quits.
enum LeaveKind {
  /// The project closes: its window's red button, ⌘W, Project › Close.
  close,

  /// Another project opens or is created in its place.
  switchProject,

  /// A project opens from the Projects window while its clone or creation runs.
  open,

  /// The app quits.
  quit,
}

/// Answers whether the open project may be left for [kind]; false refuses. [AppWindows.mayClose] asks every guard
/// added with [AppWindows.addLeaveGuard]: after the close guards on a close or a switch, among them front window first
/// on a quit.
typedef LeaveGuard = Future<bool> Function(LeaveKind kind);

/// The key of the window a [LeaveGuard] asks in for [kind].
typedef LeaveGuardWindow = String Function(LeaveKind kind);

Future<void> _exitProcess() => ServicesBinding.instance.exitApplication(AppExitType.required);

/// A guard with the window it asks in and whether a quit asks it before every leave guard.
typedef _GuardEntry = ({CloseGuard guard, String? window, bool beforeLeaveGuards});

/// The NSWindow handle of [controller], or null for a controller without a native window.
int? _handleOf(BaseWindowController? controller) => switch (controller) {
  final BaseWindowControllerMacOS native => native.windowHandle.address,
  _ => null,
};

/// A window this instance keys: its `entry`, whether it keeps the process running, its spec `constraints` at Actual
/// Size and whether it is sized to its content (which scales its own minimum, Story 11.20).
typedef _OpenWindow = ({WindowEntry entry, bool keepsAppAlive, BoxConstraints constraints, bool contentSized});

/// A window's lifecycle for [AppWindows]: a close request goes to the key's close handler (none: the window is
/// destroyed), and a destroyed window unregisters, once.
///
/// One class serves both controller kinds: the two delegate mixins' `onWindowCloseRequested` take different
/// controller types, so it implements both with the [BaseWindowController] they share.
final class AppWindowLifecycle implements WindowControllerDelegate, DialogWindowControllerDelegate {
  AppWindowLifecycle._(this._windows, this._key);

  final AppWindows _windows;
  final String _key;

  /// Assigned right after the controller — the entry cannot exist earlier.
  late final WindowEntry _entry;
  var _destroyed = false;

  @override
  void onWindowCloseRequested(BaseWindowController controller) => _windows._closeRequested(_key, controller);

  @override
  void onWindowDestroyed() {
    // `destroy` may be called more than once; the window unregisters on the first.
    if (_destroyed) {
      return;
    }
    _destroyed = true;
    _windows.unregister(_entry);
  }
}
