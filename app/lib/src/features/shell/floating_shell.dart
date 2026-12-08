// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'calm_controller.dart';
import 'graph_insets.dart';
import 'island_traversal_policy.dart';
import 'rail_preview.dart';
import 'shell_controller.dart';
import 'shell_layout.dart';
import 'shell_panel_motion.dart';
import 'shell_panels.dart';
import 'shell_rail.dart';
import 'shell_scope.dart';
import 'shell_top_bar.dart';

/// How long the minimap card takes to follow a new width (design float.css `.gmini`, 200 ms on `--ease-state`).
const _minimapResize = Duration(milliseconds: 200);

/// The project window's floating overlay host (epics.md Story 11.3; DS readme.md:84, :100; ui_kits/desktop/kit.css):
/// the graph fills the window and every control floats over it on glass islands, in named slots the other stories
/// fill. It owns no graph semantics.
///
/// **Layers**, bottom to top: [canvas] (a plain `--canvas-base` fill for a host that passes none; the project window
/// passes `ZsCanvas`), [graph] inside the calm-scrolling listener, [barRow] over the bar's row (`0` to
/// `--chrome-top`; the window's drag region, Story 11.4), the chrome (`--z-chrome`: the top bar
/// Place · View · Action, the inspector, the minimap, the rail with its pinned panel, edge and flyout, the stale
/// notice, the @ pill and the toast) and the rail's preview (`--z-preview`). Sheets, menus and tooltips mount
/// through the window's `Overlay` above. One `BackdropGroup` holds every island; pointer events pass through
/// wherever no island is, so a press below the bar row between islands reaches the graph.
///
/// **Geometry** from 11.1's tokens and the [ShellLayout] width model; the slots read the [GraphInsets] through
/// [ShellScope.insetsOf] and reach the [controller] through [ShellScope.of]. The inspector sits at right 12 with the
/// effective width, the minimap at right 12, both from `--chrome-top` to 12 above the bottom; the stale notice
/// centred at `--chrome-top`; the @ pill and the toast centred on the visible rect, 20 above the bottom (DS
/// ui_kits/desktop/kit.css:167, :169), the pill hidden while a toast shows and faded out while the flyout, which may lie
/// there, is open; a toast stays above the flyout. The corner item's island sits 12 from the left and the bottom edge,
/// under the rail.
///
/// **Calm scrolling** (decisions 16.4, 16.45; DS tokens/motion.css:65-69; kit.css:177-187). The listener around the
/// canvas and the graph counts wheel scrolling (|dx| + |dy|) and the trackpad's pan (|pan delta|, only while it
/// neither zooms nor rotates), never with ⌃ held. While a phase runs, PLACE, VIEW and ACTION fade and drift −6 px up,
/// the rail and the panels −8 px left, the inspector +16 px right (unless pinned for the phase), the @ pill fades in
/// `--dur-exit`; out on `--dur-calm-out` / `--ease-exit`, back after `--delay-calm-in` over `--dur-calm-in` (fade on
/// `--ease-state`, drift on `--ease-glide`), each drift × `--motion`, the glass faded through [ZsFade]. Groups aside
/// ignore the pointer; the preview closes outright; the toast, the stale notice and the minimap stay — the minimap
/// comes forward while the inspector is aside. VIEW stays while focus is inside it.
///
/// **Keys and the window.** Esc closes the preview, then the flyout, then the corner item's pinned panel (only this
/// window's); a rail item's pinned panel stays. F6 moves focus to the
/// toast's first button while a toast shows (Story 10.23; the toast keeps its buttons out of Tab until then), and back
/// to where it was when the toast goes. Tab goes through the pinned panel and through the inspector in the order of their
/// widgets, each with its resize edge last, and reaches the @ pill after every island. While the window is not key no
/// preview opens and an open one closes.
///
/// **What a slot must bring** (Story 11.3 review):
/// - Content that steps aside draws on Zs materials, which fade through [ZsFade]; anything else in a group fades
///   itself with an `Opacity` of [ZsFade.of] (the panel's resize edge does).
/// - The bar's slots report intrinsic widths: the bar measures their max-content with `getMaxIntrinsicWidth`, so a
///   `LayoutBuilder` directly in a bar slot throws.
/// - A slot's menus, popovers, selects and sheets hold calm while open through `ShellScope.of(context).openSurface()`,
///   and its item drags through `startItemDrag()` (the shell sees neither on its own).
/// - A panel and the inspector list their controls in the tree in their order on screen, which Tab follows; a part that
///   cannot, such as a `Stack` in paint order, gets a `FocusTraversalGroup` of its own.
/// - The inspector is exactly its effective width, so its resize edge lies beside it in the slot, as `ShellPanels` does
///   for the panel's edge — `ZsResizeEdge(side: left)` at the inspector's left
///   edge, "Inspector width", bound to `ShellLayout.inspectorMax`, `ShellController.inspectorWidth`,
///   `commitInspectorWidth`, `edgeDragStarted`/`edgeDragEnded` and `itemDragging`. The slot open means non-null: the
///   inspector enters and leaves through [ShellPanelMotion] with a 12 px slide from the right; the shell keeps the
///   last one mounted for its exit and removes the edge as the exit starts.
// WHY: Flutter needs a State for the shell's FocusNodes (the View island, the inspector, the bottom slot, Esc and F6).
// ignore: extra_lints/avoid_stateful_widget
class FloatingShell extends StatefulWidget {
  /// The shell over [controller]; every slot left null stays empty (an empty island in the bar).
  const FloatingShell({
    required this.controller,
    this.railItems = const <ShellRailItem>[],
    this.cornerItem,
    this.canvas,
    this.graph,
    this.barRow,
    this.projectCapsule,
    this.view,
    this.syncGroup,
    this.newChange,
    this.inspector,
    this.inspectorOwner,
    this.minimap,
    this.minimapWidth,
    this.atPill,
    this.toast,
    this.staleNotice,
    super.key,
  });

  /// The drift of the top bar's groups (DS ui_kits/desktop/kit.css:181, `translateY(calc(-6px * var(--motion)))`).
  static const barDrift = Offset(0, -6);

  /// The drift of the rail and the panels (DS ui_kits/desktop/kit.css:182, `translateX(calc(-8px * …))`).
  static const sideDrift = Offset(-8, 0);

  /// The drift of the inspector (DS ui_kits/desktop/kit.css:183, `translateX(calc(16px * …))`).
  static const inspectorDrift = Offset(16, 0);

  /// The inspector's entrance slide and mirrored exit drift, before × `--motion` (epics.md Story 10.8, 2026-10-16
  /// note; DS tokens/motion.css:31).
  static const double inspectorSlide = 12;

  /// The bottom slot's distance from the window's bottom (DS ui_kits/desktop/kit.css:167, :169, `bottom:20px`).
  static const double bottomSlot = 20;

  /// The preview's left edge and its offset from the button's centre: its arrow tip lies 22 below its top (DS
  /// ui_kits/desktop/kit.css:67, `left:76px;transform:translateY(-22px)`).
  static const double previewLeft = 76;
  static const double previewArrowY = 22;

  /// The callout's width (DS components/surfaces/surfaces.css:16, `width:290px`).
  static const double previewWidth = 290;

  /// The corner item's callout is wider: it holds messages.
  static const double cornerPreviewWidth = 320;

  /// The shell's state; its owner disposes it.
  final ShellController controller;

  /// The rail's items; none hides the rail.
  final List<ShellRailItem> railItems;

  /// One more item, in an island of its own in the window's bottom left corner; it pins and previews as [railItems] do.
  final ShellRailItem? cornerItem;

  /// The window canvas; a plain `--canvas-base` fill while null (the project window passes `ZsCanvas`, Story 11.4).
  final Widget? canvas;

  /// The graph view (Epic 10).
  final Widget? graph;

  /// The bar's row, under the islands: the window's drag region (Story 11.4).
  final Widget? barRow;

  /// PLACE: the project capsule island (11.5).
  final Widget? projectCapsule;

  /// VIEW: the View island's content (10.21, 10.7).
  final Widget? view;

  /// ACTION: the sync group island (11.8).
  final Widget? syncGroup;

  /// ACTION: the New change island (10.7).
  final Widget? newChange;

  /// The inspector (10.8), shown while not null.
  final Widget? inspector;

  /// What the inspector's models belong to, such as the open project, compared by identity: pass the same object for
  /// as long as those models live. When [inspector] turns null, the last inspector is kept for its exit only while
  /// the owner stays; under another owner it goes at once, because its models went with the old one. A change of
  /// owner also closes the rail preview and the flyout at once: the next owner shows no preview until the pointer enters
  /// a rail item, and no flyout until a click. The pin and the panel's width stay.
  final Object? inspectorOwner;

  /// The minimap (10.16).
  final Widget? minimap;

  /// The minimap card's width (Story 10.31: it follows the graph's columns); the token `--minimap-w` (134) while
  /// null.
  final ValueListenable<double>? minimapWidth;

  /// The @ pill (10.6).
  final Widget? atPill;

  /// The toast (10.23).
  final Widget? toast;

  /// The stale-working-copy notice (10.5).
  final Widget? staleNotice;

  @override
  State<FloatingShell> createState() => _FloatingShellState();
}

class _FloatingShellState extends State<FloatingShell> {
  final _view = _ShellView();

  @override
  void initState() {
    super.initState();
    _view.attach(widget.controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.controller.inactive = ZsAppearance.of(context).inactive;
  }

  @override
  void didUpdateWidget(FloatingShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _view
        ..detach()
        ..attach(widget.controller);
      widget.controller.inactive = ZsAppearance.of(context).inactive;
    }
    // The rail button under the pointer may be gone with the old owner, so no exit would close its preview. The
    // notify is safe here: the controller's listeners all sit in or below the shell.
    if (!identical(oldWidget.inspectorOwner, widget.inspectorOwner)) {
      widget.controller
        ..closePreview()
        ..closeFlyout()
        // No exit either: the flyout's item reads models that went with the old owner, and the preview's would play
        // over the new owner's items.
        ..shownFlyout = null;
      _view.shownPreview = null;
    }
  }

  @override
  void dispose() {
    _view
      ..detach()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShellController controller = widget.controller;
    return BackdropGroup(
      child: FocusTraversalGroup(
        policy: _view.traversal,
        child: Focus(
          focusNode: _view.escape,
          autofocus: true,
          includeSemantics: false,
          onKeyEvent: (_, event) => _view.key(event, widget),
          child: LayoutBuilder(
            builder: (context, box) => ListenableBuilder(
              listenable: Listenable.merge(<Listenable?>[
                controller,
                controller.calm,
                _view.viewFocus,
                widget.minimapWidth,
              ]),
              builder: (context, _) => _Layers(shell: widget, view: _view, size: box.biggest),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tab through the window in reading order, the stops below [pill] last: it lies beside the inspector, so in reading
/// order it would come before the inspector.
class _ShellTraversalPolicy extends ReadingOrderTraversalPolicy with RevealedControlsTraversal {
  _ShellTraversalPolicy({required this.pill});

  /// The @ pill's focus.
  final FocusNode pill;

  @override
  Iterable<FocusNode> sortDescendants(Iterable<FocusNode> descendants, FocusNode currentNode) {
    final Set<FocusNode> last = pill.descendants.toSet();
    final Iterable<FocusNode> sorted = super.sortDescendants(descendants, currentNode);
    return <FocusNode>[...sorted.where((node) => !last.contains(node)), ...sorted.where(last.contains)];
  }
}

/// Whether ⌃ is held: a scroll or pan with it is no user scrolling.
bool get _controlHeld => HardwareKeyboard.instance.isControlPressed;

/// What the shell owns beside its controller: the focus of the View island, the inspector slot, the bottom slot, the @
/// pill and the shell itself, the window's and the inspector's Tab order, the rail's tap-region group, the last
/// inspector, stale notice and preview kept for their exits, and where focus was before F6. Its handlers take the shell
/// or its controller as an argument; only [_takeFocusFromPill] hears the controller [attach] gave it.
class _ShellView {
  /// The View island's focus: VIEW stays while focus is inside it.
  final viewFocus = FocusNode(debugLabel: 'View island', canRequestFocus: false, skipTraversal: true);

  /// The inspector slot's focus: typing in it pins the inspector for a calm phase.
  final inspectorFocus = FocusNode(debugLabel: 'Inspector', canRequestFocus: false, skipTraversal: true);

  /// The bottom slot's focus: F6 moves into it.
  final bottomFocus = FocusNode(debugLabel: 'Bottom slot', canRequestFocus: false, skipTraversal: true);

  /// The @ pill's focus, which an opening flyout takes away.
  final pillFocus = FocusNode(debugLabel: '@ pill', canRequestFocus: false, skipTraversal: true);

  /// The shell's own focus, which hears Esc and F6.
  final escape = FocusNode(debugLabel: 'FloatingShell', skipTraversal: true);

  /// The window's Tab order; kept here, as a new policy forgets the arrow keys' way.
  late final traversal = _ShellTraversalPolicy(pill: pillFocus);

  /// The inspector slot's Tab order, kept for the same reason.
  final inspectorTraversal = IslandTraversalPolicy();

  /// The tap-region group of the rail and the flyout.
  final railGroup = Object();

  /// The id of the last preview's item, kept for its exit. Not the item: the shell gets new ones while it rebuilds.
  String? shownPreview;

  /// The last stale notice, kept for its exit.
  Widget? shownStale;

  /// The last inspector, kept for its exit.
  Widget? shownInspector;

  /// The owner of [shownInspector]'s models.
  Object? shownInspectorOwner;

  /// Where focus was before F6, until it leaves the toast.
  FocusNode? _beforeToast;

  ShellController? _controller;

  /// Hears [controller] until [detach].
  void attach(ShellController controller) {
    _controller = controller
      ..addListener(_takeFocusFromPill)
      ..calm.decideInspectorPinned = typingInInspector;
  }

  /// Lets go of the controller [attach] took.
  void detach() {
    _controller!
      ..removeListener(_takeFocusFromPill)
      ..calm.decideInspectorPinned = null;
    _controller = null;
  }

  /// Whether a text field inside the inspector slot has focus (the phase pins the inspector, GV:944-946).
  bool typingInInspector() {
    final FocusNode? primary = FocusManager.instance.primaryFocus;
    final BuildContext? context = primary?.context;
    if (context == null || !inspectorFocus.hasFocus) {
      return false;
    }
    return context.widget is EditableText || context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Sets [shownInspector]: [inspector] while there is one, else the last one for its exit while [owner] stays the
  /// owner of its models; null once another owner came, as the old one's models are gone.
  void keepInspector(Widget? inspector, Object? owner) {
    if (inspector != null) {
      shownInspector = inspector;
      shownInspectorOwner = owner;
    } else if (!identical(shownInspectorOwner, owner)) {
      shownInspector = null;
      shownInspectorOwner = null;
    }
  }

  /// Esc closes [shell]'s preview, then its flyout, then the corner item's panel; F6 moves to its toast.
  KeyEventResult key(KeyEvent event, FloatingShell shell) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.f6) {
      return _focusToast(hasToast: shell.toast != null) ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    return shell.controller.handleEscape(cornerId: shell.cornerItem?.id)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// Focus leaving the toast because it went (×, its action, the hold) returns to where F6 took it from.
  void bottomFocusChanged(bool focused) {
    if (focused) {
      return;
    }
    final FocusNode? before = _beforeToast;
    _beforeToast = null;
    final FocusNode? primary = FocusManager.instance.primaryFocus;
    if (before != null &&
        before.context != null &&
        before.canRequestFocus &&
        (primary == null || primary is FocusScopeNode)) {
      before.requestFocus();
    }
  }

  /// Wheel scrolling counts as [controller]'s user scrolling.
  void signal(PointerSignalEvent event, ShellController controller) {
    if (event is PointerScrollEvent && !_controlHeld) {
      final Offset delta = event.scrollDelta;
      controller.reportUserScroll(delta.dx.abs() + delta.dy.abs());
    }
  }

  /// The trackpad's pan counts as [controller]'s user scrolling while it neither zooms nor rotates.
  void panZoom(PointerPanZoomUpdateEvent event, ShellController controller) {
    if (event.scale == 1 && event.rotation == 0 && !_controlHeld) {
      final Offset delta = event.panDelta;
      controller.reportUserScroll(delta.dx.abs() + delta.dy.abs());
    }
  }

  /// Disposes the focus nodes.
  void dispose() {
    viewFocus.dispose();
    inspectorFocus.dispose();
    bottomFocus.dispose();
    pillFocus.dispose();
    escape.dispose();
  }

  /// An opening flyout takes the pill out of focus. Left to Flutter, focus would go back to where it was before, such as
  /// the inspector, which takes Esc for itself; on the shell, Esc closes the flyout.
  void _takeFocusFromPill() {
    if (_controller!.flyoutOpen && pillFocus.hasFocus) {
      escape.requestFocus();
    }
  }

  /// F6 moves to the toast region (DS components/overlays/Toast.prompt.md:15) while the shell [hasToast]: focus lands
  /// on its first button.
  bool _focusToast({required bool hasToast}) {
    if (!hasToast) {
      return false;
    }
    for (final FocusNode node in bottomFocus.descendants) {
      if (node.canRequestFocus) {
        if (!bottomFocus.hasFocus) {
          _beforeToast = FocusManager.instance.primaryFocus;
        }
        node.requestFocus();
        return true;
      }
    }
    return false;
  }
}

/// Every item of [shell] that pins and previews: the rail's, then the corner's.
List<ShellRailItem> _items(FloatingShell shell) => <ShellRailItem>[...shell.railItems, ?shell.cornerItem];

/// The item of [items] with [id], or null.
ShellRailItem? _railItem(List<ShellRailItem> items, String? id) {
  for (final item in items) {
    if (item.id == id) {
      return item;
    }
  }
  return null;
}

/// Whether the inspector and its edge step aside in [phase], so the minimap comes forward: calm, unless typing pinned
/// the inspector for the phase.
bool _inspectorAside(CalmPhase phase) => phase.calm && !phase.inspectorPinned;

/// The shell's layers in a [size] window: the canvas and the graph, the bar row, the chrome and the rail's preview.
class _Layers extends StatelessWidget {
  const _Layers({required this.shell, required this.view, required this.size});

  final FloatingShell shell;
  final _ShellView view;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final ShellController controller = shell.controller;
    final metrics = ZsMetrics.of(context);
    final ShellLayout layout = controller.layoutFor(
      windowWidth: size.width,
      metrics: metrics,
      inspectorOpen: shell.inspector != null,
      minimapWidth: shell.minimap == null ? 0 : shell.minimapWidth?.value ?? metrics.minimapW,
    );
    final bool calm = controller.calm.value.calm;
    final Widget? barRow = shell.barRow;
    return ShellScope(
      controller: controller,
      layout: layout,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            key: const ValueKey<String>('shell-graph-layer'),
            child: _GraphLayer(shell: shell, view: view),
          ),
          if (barRow != null)
            Positioned(
              key: const ValueKey<String>('shell-bar-row'),
              left: 0,
              right: 0,
              top: 0,
              height: metrics.chromeTop,
              child: barRow,
            ),
          Positioned.fill(
            key: const ValueKey<String>('shell-chrome'),
            child: _Chrome(shell: shell, view: view, layout: layout),
          ),
          if (!calm) _PreviewLayer(shell: shell, view: view, size: size),
        ],
      ),
    );
  }
}

/// The chrome layer in [layout]: the top bar, the inspector and its edge, the minimap, the rail with its panels, the
/// stale notice and the bottom slot.
class _Chrome extends StatelessWidget {
  const _Chrome({required this.shell, required this.view, required this.layout});

  final FloatingShell shell;
  final _ShellView view;
  final ShellLayout layout;

  @override
  Widget build(BuildContext context) {
    final bool calm = shell.controller.calm.value.calm;
    view.keepInspector(shell.inspector, shell.inspectorOwner);
    final Widget? shownInspector = view.shownInspector;
    final Widget? minimap = shell.minimap;
    final Widget? stale = shell.staleNotice;
    if (stale != null) {
      view.shownStale = stale;
    }
    final Widget? shownStale = view.shownStale;

    // Every child is keyed: the conditional ones would otherwise shift the others' elements, and a rail or panel
    // matched to another slot's element loses its state (Story 11.3 review).
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _BarSlot(key: const ValueKey<String>('shell-bar'), shell: shell, view: view, calm: calm),
        if (shownInspector != null)
          _InspectorSlot(
            key: const ValueKey<String>('shell-inspector'),
            shell: shell,
            view: view,
            layout: layout,
            child: shownInspector,
          ),
        if (minimap != null)
          _MinimapSlot(key: const ValueKey<String>('shell-minimap'), shell: shell, layout: layout, child: minimap),
        if (shell.railItems.isNotEmpty || shell.cornerItem != null) ...<Widget>[
          _RailSlot(key: const ValueKey<String>('shell-rail'), shell: shell, view: view, calm: calm),
          _PanelsSlot(key: const ValueKey<String>('shell-panels'), shell: shell, view: view, layout: layout),
        ],
        if (shownStale != null)
          _StaleSlot(key: const ValueKey<String>('shell-stale'), open: stale != null, child: shownStale),
        if (shell.toast != null || shell.atPill != null)
          _BottomSlot(key: const ValueKey<String>('shell-bottom'), shell: shell, view: view, insets: layout.insets),
      ],
    );
  }
}

/// The canvas and the graph inside the listener that counts calm scrolling.
class _GraphLayer extends StatelessWidget {
  const _GraphLayer({required this.shell, required this.view});

  final FloatingShell shell;
  final _ShellView view;

  @override
  Widget build(BuildContext context) {
    final ShellController controller = shell.controller;
    final Widget? graph = shell.graph;
    return Listener(
      onPointerSignal: (event) => view.signal(event, controller),
      onPointerPanZoomUpdate: (event) => view.panZoom(event, controller),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          shell.canvas ?? ColoredBox(color: ZsColors.of(context).canvasBase),
          // Every overlay hosted from the graph slot joins the rail group, among them the delete sheet the flyout
          // opens; the graph's own widgets get no tap region, so a tap on the graph still closes the flyout.
          if (graph != null) ZsOverlayTapGroup(groupId: view.railGroup, child: graph),
        ],
      ),
    );
  }
}

/// The pinned panel host over the whole window, stepping aside with the rail while calm.
class _PanelsSlot extends StatelessWidget {
  const _PanelsSlot({required this.shell, required this.view, required this.layout, super.key});

  final FloatingShell shell;
  final _ShellView view;
  final ShellLayout layout;

  @override
  Widget build(BuildContext context) {
    final ShellController controller = shell.controller;
    return Positioned.fill(
      child: _CalmGroup(
        aside: controller.calm.value.calm,
        drift: FloatingShell.sideDrift,
        child: ShellPanels(controller: controller, layout: layout, items: _items(shell), railGroup: view.railGroup),
      ),
    );
  }
}

/// The top bar's slot: Place · View · Action, each group stepping aside while [calm] (View stays while focus is
/// inside it).
class _BarSlot extends StatelessWidget {
  const _BarSlot({required this.shell, required this.view, required this.calm, super.key});

  final FloatingShell shell;
  final _ShellView view;
  final bool calm;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    return Positioned(
      left: metrics.chromeFirstX,
      right: metrics.chromeInset,
      top: metrics.chromeBarY,
      height: metrics.chromeH,
      child: ShellTopBar(
        projectCapsule: shell.projectCapsule,
        view: shell.view,
        syncGroup: shell.syncGroup,
        newChange: shell.newChange,
        viewFocus: view.viewFocus,
        decorate: (group, child) => _CalmGroup(
          aside: calm && !(group == TopBarGroup.view && view.viewFocus.hasFocus),
          drift: FloatingShell.barDrift,
          child: child,
        ),
      ),
    );
  }
}

/// The inspector and its resize edge, one Tab group no wider than the two, so it keeps its place among the islands.
/// [child] has the layout's inspector width, enters while the shell has an inspector and is kept for its exit; it steps
/// aside during calm scrolling.
class _InspectorSlot extends StatelessWidget {
  const _InspectorSlot({
    required this.shell,
    required this.view,
    required this.layout,
    required this.child,
    super.key,
  });

  final FloatingShell shell;
  final _ShellView view;
  final ShellLayout layout;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final open = shell.inspector != null;
    return Positioned(
      right: metrics.chromeInset,
      top: metrics.chromeTop,
      bottom: metrics.chromeInset,
      width: layout.inspectorWidth + metrics.resizeHitOut,
      child: FocusTraversalGroup(
        policy: view.inspectorTraversal,
        child: Stack(
          // The shadow and the drift reach out of the slot.
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: layout.inspectorWidth,
              child: Focus(
                focusNode: view.inspectorFocus,
                includeSemantics: false,
                child: _CalmGroup(
                  aside: _inspectorAside(shell.controller.calm.value),
                  drift: FloatingShell.inspectorDrift,
                  child: ZsPresence(
                    open: open,
                    exit: ZsMotion.of(context).durExitLg,
                    builder: (context, closing) =>
                        ShellPanelMotion(closing: closing, drift: FloatingShell.inspectorSlide, child: child),
                  ),
                ),
              ),
            ),
            // The edge goes as the exit starts; removing it mid-drag ends the drag (`ZsResizeEdge.dispose`).
            if (open) _InspectorEdge(shell: shell, layout: layout),
          ],
        ),
      ),
    );
  }
}

/// The inspector's resize edge at its left side; it steps aside with the inspector.
class _InspectorEdge extends StatelessWidget {
  const _InspectorEdge({required this.shell, required this.layout});

  final FloatingShell shell;
  final ShellLayout layout;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ShellController controller = shell.controller;
    return Positioned(
      left: 0,
      top: metrics.radiusPanel,
      bottom: metrics.radiusPanel,
      width: metrics.resizeHit,
      child: _CalmGroup(
        aside: _inspectorAside(controller.calm.value),
        drift: FloatingShell.inspectorDrift,
        // Not a material: it fades with the inspector itself, its line and focus ring included (`ZsFade`).
        child: Builder(
          builder: (context) => Opacity(
            opacity: ZsFade.of(context),
            child: ZsResizeEdge(
              side: ZsResizeSide.left,
              value: layout.inspectorWidth,
              min: metrics.inspectorWMin,
              max: layout.inspectorMax,
              defaultValue: metrics.inspectorW,
              label: context.l10n.inspectorWidth,
              identifier: 'inspector-edge',
              inert: controller.itemDragging,
              onChanged: (width) => controller.inspectorWidth = width,
              onChangeEnd: controller.commitInspectorWidth,
              onDragStart: controller.edgeDragStarted,
              onDragEnd: controller.edgeDragEnded,
            ),
          ),
        ),
      ),
    );
  }
}

/// The minimap slot at the layout's minimap width: its [child] shows while the inspector is closed or aside.
class _MinimapSlot extends StatelessWidget {
  const _MinimapSlot({required this.shell, required this.layout, required this.child, super.key});

  final FloatingShell shell;
  final ShellLayout layout;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    return AnimatedPositioned(
      // Design float.css `.gmini`: the card's width follows the graph's columns.
      duration: motion.motion == 0 ? Duration.zero : _minimapResize,
      curve: motion.easeState,
      right: metrics.chromeInset,
      top: metrics.chromeTop,
      bottom: metrics.chromeInset,
      width: layout.insets.minimapWidth,
      child: _MinimapMotion(
        visible: shell.inspector == null || _inspectorAside(shell.controller.calm.value),
        child: child,
      ),
    );
  }
}

/// The rail at the top and the corner item's island at the bottom of one column, so Tab goes from the one to the other;
/// both step aside while [calm]. Each is in the tap-region group they share with the flyout; the space between them is
/// the graph's.
class _RailSlot extends StatelessWidget {
  const _RailSlot({required this.shell, required this.view, required this.calm, super.key});

  final FloatingShell shell;
  final _ShellView view;
  final bool calm;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ShellController controller = shell.controller;
    final ShellRailItem? corner = shell.cornerItem;
    return Positioned(
      left: metrics.chromeInset,
      top: metrics.chromeTop,
      bottom: metrics.chromeInset,
      child: _CalmGroup(
        aside: calm,
        drift: FloatingShell.sideDrift,
        child: FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: Column(
            children: <Widget>[
              if (shell.railItems.isNotEmpty)
                TapRegion(
                  groupId: view.railGroup,
                  child: ShellRail(controller: controller, items: shell.railItems),
                ),
              const Spacer(),
              if (corner != null)
                TapRegion(
                  groupId: view.railGroup,
                  child: ShellRail.corner(controller: controller, item: corner),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The stale notice's slot, centred at `--chrome-top`: [child] fades in while [open] and is kept for its exit.
class _StaleSlot extends StatelessWidget {
  const _StaleSlot({required this.open, required this.child, super.key});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    top: ZsMetrics.of(context).chromeTop,
    child: Center(
      heightFactor: 1,
      child: ZsPresence(
        open: open,
        exit: ZsMotion.of(context).durExitLg,
        builder: (context, closing) => _FadeMotion(closing: closing, child: child),
      ),
    ),
  );
}

/// The bottom slot, centred between [insets]' sides: the toast or the @ pill, in the focus region F6 moves into.
class _BottomSlot extends StatelessWidget {
  const _BottomSlot({required this.shell, required this.view, required this.insets, super.key});

  final FloatingShell shell;
  final _ShellView view;
  final GraphInsets insets;

  @override
  Widget build(BuildContext context) {
    // The @ pill fades out on `--dur-exit` while calm and returns with the others (DS ui_kits/desktop/kit.css:185;
    // Claude's proposal for the return); none while a toast shows. It fades the same way while the flyout is open, which
    // it would otherwise cover.
    final Widget? pill = shell.atPill;
    final ShellController controller = shell.controller;
    final bool flyoutOpen = controller.flyoutOpen;
    final Widget? bottom =
        shell.toast ??
        (pill == null
            ? null
            : _CalmGroup(
                aside: controller.calm.value.calm || flyoutOpen,
                drift: Offset.zero,
                outDuration: ZsMotion.of(context).durExit,
                // Only the flyout takes the pill out of focus and semantics: a calm phase comes with every scroll and must
                // not drop the focus.
                child: Focus(
                  focusNode: view.pillFocus,
                  descendantsAreFocusable: !flyoutOpen,
                  includeSemantics: false,
                  child: ExcludeSemantics(excluding: flyoutOpen, child: pill),
                ),
              ));
    return Positioned(
      left: insets.left,
      right: insets.right,
      bottom: FloatingShell.bottomSlot,
      child: Focus(
        focusNode: view.bottomFocus,
        includeSemantics: false,
        onFocusChange: view.bottomFocusChanged,
        child: Center(heightFactor: 1, child: bottom),
      ),
    );
  }
}

/// The preview of a rail item or of the corner item beside its button, kept mounted for its exit. A rail item's hangs
/// from its button's height; the corner's stands on the corner island's bottom edge and grows upwards.
class _PreviewLayer extends StatelessWidget {
  const _PreviewLayer({required this.shell, required this.view, required this.size});

  final FloatingShell shell;
  final _ShellView view;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final ShellController controller = shell.controller;
    final List<ShellRailItem> items = _items(shell);
    final ShellRailItem? open = _railItem(items, controller.previewId);
    if (open != null) {
      view.shownPreview = open.id;
    }
    final ShellRailItem? shown = _railItem(items, view.shownPreview);
    if (shown == null) {
      return const SizedBox.shrink();
    }
    final bool corner = identical(shown, shell.cornerItem);
    final double top = corner
        ? metrics.chromeInset
        : ShellRail.buttonCentre(metrics, items.indexOf(shown)) - FloatingShell.previewArrowY;
    return Positioned(
      key: const ValueKey<String>('rail-preview'),
      left: FloatingShell.previewLeft,
      top: corner ? null : top,
      bottom: corner ? metrics.chromeInset : null,
      width: corner ? FloatingShell.cornerPreviewWidth : FloatingShell.previewWidth,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height - metrics.chromeInset - top),
        child: MouseRegion(
          onEnter: (_) => controller.previewEnter(),
          onExit: (_) => controller.previewExit(),
          child: ZsPresence(
            open: open != null,
            exit: motion.durExit,
            builder: (context, closing) => RailPreview(
              item: shown,
              closing: closing,
              arrowFromBottom: corner ? ShellRail.cornerCentre(metrics) : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// A group of islands that steps aside while [aside] (calm scrolling): it fades through [ZsFade] and drifts by
/// [drift] × `--motion` — out over [outDuration] (`--dur-calm-out` unless given) on `--ease-exit`, back after
/// `--delay-calm-in` over `--dur-calm-in`, the fade on `--ease-state` and the drift on `--ease-glide` — and ignores
/// the pointer while aside. Each change starts from the value on screen, as a CSS transition does.
class _CalmGroup extends StatelessWidget {
  const _CalmGroup({required this.aside, required this.drift, required this.child, this.outDuration});

  final bool aside;
  final Offset drift;
  final Duration? outDuration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    final Duration back = motion.delayCalmIn + motion.durCalmIn;
    final double wait = motion.delayCalmIn.inMicroseconds / back.inMicroseconds;
    final double target = aside ? 1 : 0;
    return IgnorePointer(
      ignoring: aside,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: aside ? outDuration ?? motion.durCalmOut : back,
        curve: aside ? motion.easeExit : Interval(wait, 1, curve: motion.easeState),
        builder: (context, faded, child) => ZsFade(opacity: (1 - faded).clamp(0, 1), child: child!),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: target),
          duration: aside ? motion.durCalmOut : back,
          curve: aside ? motion.easeExit : Interval(wait, 1, curve: motion.easeGlide),
          builder: (context, drifted, child) =>
              Transform.translate(offset: drift * (motion.motion * drifted), child: child),
          child: child,
        ),
      ),
    );
  }
}

/// The minimap's own motion (DS ui_kits/desktop/kit.css:147-148): in, a fade over `--dur-panel` on `--ease-state`
/// and a slide from +18 px × `--motion` over `--dur-slide` on the glide; out, a fade over `--dur-exit-lg` on
/// `--ease-exit` and the slide to +18 px, ignored by the pointer and gone once the slide has ended.
class _MinimapMotion extends StatelessWidget {
  const _MinimapMotion({required this.visible, required this.child});

  /// The slide (DS ui_kits/desktop/kit.css:148, `translateX(calc(18px * var(--motion)))`).
  static const double _slide = 18;

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: visible ? 1 : 0),
          duration: visible ? motion.durPanel : motion.durExitLg,
          curve: visible ? motion.easeState : motion.easeExit,
          builder: (context, shown, child) => ZsFade(opacity: shown.clamp(0, 1), child: child!),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: visible ? 0 : 1),
            duration: motion.durSlide,
            curve: motion.easeGlide,
            // Gone once hidden and slid all the way out: the slide's end value is exact, and a minimap mounted hidden
            // starts there.
            builder: (context, slid, child) => Offstage(
              offstage: !visible && slid == 1,
              child: Transform.translate(offset: Offset(_MinimapMotion._slide * motion.motion * slid, 0), child: child),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A fade with no movement through [ZsFade]: in over `--dur-panel` on `--ease-state`, out while [closing] over
/// `--dur-exit-lg` on `--ease-exit` (the stale notice; DS components/overlays/StaleNotice.prompt.md:13; decision
/// 16.40).
// WHY: Flutter needs a State for the AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _FadeMotion extends StatefulWidget {
  const _FadeMotion({required this.closing, required this.child});

  final bool closing;
  final Widget child;

  @override
  State<_FadeMotion> createState() => _FadeMotionState();
}

class _FadeMotionState extends State<_FadeMotion> with SingleTickerProviderStateMixin {
  late final _motion = ShellEnterExit(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.start(ZsMotion.of(context), closing: widget.closing);
  }

  @override
  void didUpdateWidget(_FadeMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing != oldWidget.closing) {
      _motion.run(ZsMotion.of(context), closing: widget.closing);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    final AnimationController controller = _motion.controller;
    // The exit runs the controller back from 1; flipping its curve keeps the value the remaining opacity.
    final Curve curve = widget.closing ? motion.easeExit.flipped : motion.easeState;
    return IgnorePointer(
      ignoring: widget.closing,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) => ZsFade(opacity: curve.transform(controller.value).clamp(0, 1), child: child!),
        child: widget.child,
      ),
    );
  }
}
