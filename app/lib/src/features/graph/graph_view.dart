// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show ConfigFault, ConfigScope, ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../shell/calm_controller.dart';
import '../shell/graph_insets.dart';
import '../shell/shell_controller.dart';
import '../shell/shell_scope.dart';
import '../window/app_window_actions.dart';
import 'graph_at_pill.dart';
import 'graph_behind_error.dart';
import 'graph_canvas.dart';
import 'graph_card.dart';
import 'graph_card_menu.dart';
import 'graph_drag.dart';
import 'graph_error_card.dart';
import 'graph_inspector.dart';
import 'graph_layout.dart';
import 'graph_search_controller.dart';
import 'graph_view_model.dart';
import 'stale_notice.dart';

/// The commit graph bound to its [GraphViewModel] (Story 10.5): the model's layout and reveal on a [GraphCanvas], the
/// selection kept in step with the cards, the model's "now" copied into the cards (refreshed when the window turns
/// active), and the shell's [GraphInsets] as the viewport's insets — so the visible rect the reveals centre in is the
/// rect the chrome leaves free — or [insets] outside a shell. Pans and flings go to the shell's calm scrolling.
///
/// The empty state shows a caption centred in the visible rect, a failed load a [GraphErrorCard] there, over the old
/// graph, which is dimmed and takes no input; loading shows nothing, and the stale state is [StaleNotice]'s.
///
/// Story 10.6: the graph is one Tab stop; while it has focus the selection (else @) carries the keyboard ring, Enter
/// or Space selects it, and Esc closes an open card menu, then clears the selection (no window-level listener). A
/// double-click runs [GraphViewModel.edit]. Hover is off during calm scrolling and in an inactive window. The @ pill
/// is [GraphAtPill]'s.
///
/// Story 10.9: the card affordances follow [GraphViewModel.actionsEnabled]; the running action's cards paint at
/// `--disabled-opacity` (Claude's proposal for 10.3 design question (e)) and its reload is anchored on
/// [GraphViewModel.anchorHint].
///
/// The card menu, the bookmark popover and the tag popover ([GraphCardMenu]) float over the graph; a scroll over it, a
/// window resize and the window turning inactive close them; the context-menu key and ⇧F10 open the focused card's
/// menu.
// WHY: Flutter needs a State for the graph's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class GraphView extends StatefulWidget {
  /// The graph of [model].
  const GraphView({
    required this.model,
    this.options = const GraphViewOptions(),
    this.insets = EdgeInsets.zero,
    this.inspectorModel,
    this.bookmarks,
    this.deleteBookmark,
    this.tags,
    this.deleteTag,
    this.tagUnsigned,
    this.search,
    super.key,
  });

  /// The graph search a gap's "Show in `all()`" switches; without one the model switches alone. The card of a failing
  /// search leads to it.
  final GraphSearchController? search;

  /// The view model; its owner initialises and disposes it.
  final GraphViewModel model;

  /// The inspector the card menu's Describe… opens (Story 10.15); not `inspector`, the shell slot's name.
  final InspectorViewModel? inspectorModel;

  /// `jj bookmark list --all-remotes`, read by the bookmark popover for Track / Untrack (Story 10.15).
  final GraphRefsRead? bookmarks;

  /// The bookmark popover's Delete through the project's delete flow (Story 10.44).
  final GraphDeleteBookmark? deleteBookmark;

  /// `jj tag list --all-remotes` as bookmark-shaped rows, read by the tag popover (Story 10.45).
  final GraphRefsRead? tags;

  /// The tag popover's Delete… through the project's delete flow (Story 10.45).
  final GraphDeleteBookmark? deleteTag;

  /// The unsigned commits a tag would make immutable, for the tag sheets' notice (Story 11.30).
  final GraphTagUnsigned? tagUnsigned;

  /// The card width and detail.
  final GraphViewOptions options;

  /// The insets outside a shell.
  final EdgeInsets insets;

  @override
  State<GraphView> createState() => _GraphViewState();
}

class _GraphViewState extends State<GraphView> {
  late final _view = _GraphViewController(model: widget.model);

  @override
  void initState() {
    super.initState();
    _view
      ..attach()
      // The drag's start and its ghost look up the shell and the overlay when the drag changes.
      ..dragTicks.addListener(
        () => _view.dragChanged(
          shell: ShellScope.maybeOf(context),
          overlay: Overlay.maybeOf(context, rootOverlay: true),
        ),
      );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _view.dependenciesChanged(
      inactive: ZsAppearance.of(context).inactive,
      windowSize: MediaQuery.maybeSizeOf(context),
      // A registered dependency, so a swapped shell controller runs this again and the calm listener follows it.
      calm: context.dependOnInheritedWidgetOfExactType<ShellScope>()?.controller.calm,
    );
  }

  @override
  void didUpdateWidget(GraphView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _view.follow(widget.model);
  }

  // Debug only (hot reload): a changed layout or router shows without a jj operation.
  @override
  void reassemble() {
    super.reassemble();
    widget.model.reload();
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => _GraphBody(graph: widget, view: _view),
  );
}

/// What the graph view owns beside its model: the cards, the graph's focus, the hover gate, the drag's calm hold and
/// ghost. The model comes in with [follow], the window's state with [dependenciesChanged]; the shell and the overlay a
/// drag needs come in through the listener the view adds to [dragTicks]. It notifies where the view used to rebuild.
class _GraphViewController extends ChangeNotifier {
  _GraphViewController({required this._model});

  /// The cards' selection, focus, hover and menus.
  late final cards = GraphCardController(now: _model.now.value)..onEdit = _edit;

  /// The graph's one Tab stop.
  final focus = FocusNode(debugLabel: 'graph');

  // Ticks when the model's drag changes.
  final _dragTicks = ValueNotifier<int>(0);

  GraphViewModel _model;

  /// The focus came from a press: no focus card (no ring, no reveal) until Enter or Space, or focus leaves.
  var _pointerFocus = false;

  /// Whether the last load failed, to close the menus once when it does.
  var _failed = false;
  bool? _inactive;
  Size? _windowSize;
  ValueListenable<CalmPhase>? _calm;

  // Story 10.10: the shell's item-drag hold while a drag (or its after-drop menu) lasts, and the ghost's overlay entry.
  CalmHold? _dragHold;
  OverlayEntry? _ghost;

  // A post-frame callback may still run after the controller is disposed.
  var _disposed = false;

  /// Notifies when the model's drag changes; the view's listener then calls [dragChanged].
  Listenable get dragTicks => _dragTicks;

  /// Whether the visible rect shows the empty graph's words: not over a revset error or a failed load.
  bool get showsCaption => _model.error == null && _model.empty && _model.revsetError == null;

  /// Starts following the model, the selection and the focus.
  void attach() {
    _attach(_model);
    cards.selected.addListener(_selectionChanged);
    focus.addListener(_focusChanged);
  }

  /// Follows the window's activity ([inactive]) and [windowSize], and the shell's [calm] scrolling.
  void dependenciesChanged({
    required bool inactive,
    required Size? windowSize,
    required ValueListenable<CalmPhase>? calm,
  }) {
    final WidgetsBinding binding = WidgetsBinding.instance;
    if (_inactive == true && !inactive) {
      // After this build: the new "now" rebuilds the canvas's day axis; the reload's snapshot takes in what other
      // apps changed in the working copy meanwhile.
      binding.addPostFrameCallback((_) {
        if (!_disposed) {
          _model
            ..refreshNow()
            ..reload();
        }
      });
    }
    // A window that turns inactive or changes size closes an open card menu or bookmark popover (Story 10.15); after
    // this build, since the menus close through setState.
    if ((inactive && _inactive == false) || (_windowSize != null && windowSize != _windowSize)) {
      binding.addPostFrameCallback((_) {
        if (!_disposed) {
          cards.closeMenus();
        }
      });
    }
    _windowSize = windowSize;
    _inactive = inactive;
    if (!identical(calm, _calm)) {
      _calm?.removeListener(_hoverGate);
      _calm = calm?..addListener(_hoverGate);
    }
    _hoverGate();
  }

  /// Follows [model] when it is another one than the model followed so far.
  void follow(GraphViewModel model) {
    if (!identical(model, _model)) {
      _detach(_model);
      _model = model;
      _attach(model);
    }
  }

  /// A press in the graph gives it focus (Esc acts then), without showing the keyboard ring.
  void pointerDown(PointerDownEvent _) {
    _pointerFocus = true;
    focus.hasFocus ? _focusChanged() : focus.requestFocus();
  }

  /// Closes an open card menu or bookmark popover.
  void closeMenus(PointerEvent _) => cards.viewMoved();

  /// The model's drag changed: a starting drag closes the menus and holds the [shell]'s calm scrolling, an ending one
  /// releases it; the ghost comes and goes on [overlay].
  void dragChanged({required ShellController? shell, required OverlayState? overlay}) {
    final GraphDrag drag = _model.drag;
    if (drag.active && _dragHold == null) {
      // Drag start: menus and popovers close, a pending click-select is dropped, hover goes off.
      cards
        ..closeMenus()
        ..cancelClick();
      _dragHold = shell?.startItemDrag() ?? CalmHold(() {});
    } else if (drag.payload == null && _dragHold != null) {
      _dragHold!.release();
      _dragHold = null;
    }
    _hoverGate();
    if (drag.ghost != null && _ghost == null) {
      _ghost = OverlayEntry(builder: (context) => _GraphDragGhostLayer(drag: drag));
      overlay!.insert(_ghost!);
    } else if (drag.ghost == null && _ghost != null) {
      _ghost!
        ..remove()
        ..dispose();
      _ghost = null;
    }
  }

  /// Esc closes an open card menu, then clears the selection (the 2026-10-14 order); Enter or Space selects the focus
  /// card; ← collapses the focused member's expanded run, → expands a focused stack card. Only while the graph has
  /// focus.
  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (_model.drag.consumed(event)) {
      return KeyEventResult.handled;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    if (_onEscape(key) case final KeyEventResult result) {
      return result;
    }
    // The card keys act only on the graph itself: a sheet in an OverlayPortal (the name sheet) is the graph's focus
    // child, and the ↩ or Space its field leaves to the text input would otherwise select the focus card.
    if (!node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    // The order of the key groups is load-bearing: each returns null for a key it leaves to the next.
    return _onContextMenu(key) ?? _onActivate(key) ?? _onArrow(key) ?? KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _disposed = true;
    _calm?.removeListener(_hoverGate);
    _detach(_model);
    _dragTicks.dispose();
    focus.dispose();
    cards.dispose();
    super.dispose();
  }

  /// No hover while calm scrolling runs, the window is not key, a drag runs or a failed load stands; turning it off
  /// clears the hover.
  void _hoverGate() => cards.hoverEnabled =
      !(_inactive ?? false) && !(_calm?.value.calm ?? false) && _model.drag.payload == null && _model.error == null;

  void _dragTick() => _dragTicks.value++;

  void _edit(String key) => unawaited(_model.edit(key));

  /// Esc closes an open card menu, else clears the selection; null for every other key.
  KeyEventResult? _onEscape(LogicalKeyboardKey key) {
    if (key != LogicalKeyboardKey.escape) {
      return null;
    }
    // A click still in its double-click window must not select after Esc.
    cards.cancelClick();
    final ValueNotifier<String?> menuOpen = cards.menuOpen;
    if (menuOpen.value != null) {
      menuOpen.value = null;
      return KeyEventResult.handled;
    }
    final ValueNotifier<String?> selected = cards.selected;
    if (selected.value != null) {
      selected.value = null;
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The context-menu key or ⇧F10, the keyboard's right-click: the focused card's menu, anchored at the
  /// card; null for every other key.
  KeyEventResult? _onContextMenu(LogicalKeyboardKey key) {
    if (!(key == LogicalKeyboardKey.contextMenu ||
        (key == LogicalKeyboardKey.f10 && HardwareKeyboard.instance.isShiftPressed))) {
      return null;
    }
    _endPointerFocus();
    final String? focused = cards.focused.value;
    final GraphLayout? layout = _model.layout;
    final int? node = focused == null ? null : layout?.indexOfKey(focused);
    final Rect? rect = node == null || layout!.isStackNode(node) ? null : cards.cardRect?.call(focused!);
    if (rect == null) {
      return KeyEventResult.ignored;
    }
    cards.openMenu(focused!, rect);
    return KeyEventResult.handled;
  }

  /// Enter or Space selects the focus card, or expands a focused stack card; null when it does neither.
  KeyEventResult? _onActivate(LogicalKeyboardKey key) {
    if (key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter && key != LogicalKeyboardKey.space) {
      return null;
    }
    // AppKit turns an unhandled ⌃↩ into its context-menu command, which reaches the graph as the context-menu key.
    if (HardwareKeyboard.instance.isControlPressed) {
      return null;
    }
    _endPointerFocus();
    final String? focused = cards.focused.value;
    final GraphLayout? layout = _model.layout;
    final int? node = focused == null ? null : layout?.indexOfKey(focused);
    if (node != null && layout!.isStackNode(node)) {
      // A stack card expands; it is never selected.
      cards.onExpandStack?.call(focused!);
      return KeyEventResult.handled;
    }
    if (focused != null) {
      cards.select(focused);
      return KeyEventResult.handled;
    }
    return null;
  }

  /// The macOS outline convention: ← collapses a focused member's expanded run, → expands a focused stack card; null
  /// when it does neither.
  KeyEventResult? _onArrow(LogicalKeyboardKey key) {
    if (key != LogicalKeyboardKey.arrowLeft && key != LogicalKeyboardKey.arrowRight) {
      return null;
    }
    _endPointerFocus();
    final String? focused = cards.focused.value;
    final GraphLayout? layout = _model.layout;
    final int? node = focused == null ? null : layout?.indexOfKey(focused);
    final int? run = node == null ? null : layout!.runOf(node);
    if (run == null) {
      return KeyEventResult.ignored;
    }
    final collapsed = layout!.stackNodeOf(run) != null;
    if (key == LogicalKeyboardKey.arrowLeft && !collapsed) {
      cards.onCollapseStack?.call(focused!);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight && layout.isStackNode(node!)) {
      cards.onExpandStack?.call(focused!);
      return KeyEventResult.handled;
    }
    return null;
  }

  /// A card key ends a press's focus: the focus card shows again.
  void _endPointerFocus() {
    if (_pointerFocus) {
      _pointerFocus = false;
      _focusChanged();
    }
  }

  /// While the graph has focus, the focus card is the selection, else @ (the roving focus rests there, design
  /// question (c)).
  void _focusChanged() {
    final ValueNotifier<String?> focusedCard = cards.focused;
    // An inactive app parks the focus on the root scope and gives it back on resume: that is no focus change of its
    // own, so a press's hidden focus card stays hidden.
    final AppLifecycleState? lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!focus.hasFocus && (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
      _pointerFocus = false;
    }
    // macOS's highlight mode stays traditional under a mouse, so a press must hide the focus card itself.
    if (!focus.hasFocus || _pointerFocus) {
      focusedCard.value = null;
      return;
    }
    final GraphLayout? layout = _model.layout;
    final int? at = layout?.workingCopyIndex;
    final String? current = focusedCard.value;
    // A folded focus key moves to its stack card (Story 10.17), which is shown and expands on Enter.
    final int? place = current == null ? null : layout?.placeOfKey(current);
    // A cleared selection keeps the focus card where it is, so Esc scrolls nothing.
    focusedCard.value =
        cards.selected.value ??
        (place != null ? layout!.keyOf(place) : null) ??
        (at == null ? null : layout!.keyOf(at));
  }

  void _attach(GraphViewModel model) {
    model
      ..addListener(_modelChanged)
      ..now.addListener(_nowChanged)
      ..drag.addListener(_dragTick);
    cards
      ..drag = model.drag
      ..selected.value = model.selected
      ..now.value = model.now.value
      ..actionsEnabled.value = model.actionsEnabled;
  }

  void _detach(GraphViewModel model) {
    model
      ..removeListener(_modelChanged)
      ..now.removeListener(_nowChanged)
      ..drag.removeListener(_dragTick)
      ..drag.cancel();
    _dragHold?.release();
    _dragHold = null;
    _ghost
      ?..remove()
      ..dispose();
    _ghost = null;
  }

  void _modelChanged() {
    cards
      ..selected.value = _model.selected
      ..actionsEnabled.value = _model.actionsEnabled;
    final failed = _model.error != null;
    if (failed && !_failed) {
      // The old graph takes no more input, so nothing that floats over it may stay open.
      cards
        ..viewMoved()
        ..cancelClick();
    }
    _failed = failed;
    _hoverGate();
    _focusChanged();
    notifyListeners();
  }

  void _nowChanged() => cards.now.value = _model.now.value;

  void _selectionChanged() {
    _model.select(cards.selected.value);
    _focusChanged();
  }
}

/// The graph's focus and pointer handling around its layers, and the error card over them.
class _GraphBody extends StatelessWidget {
  const _GraphBody({required this.graph, required this.view});

  final GraphView graph;
  final _GraphViewController view;

  @override
  Widget build(BuildContext context) {
    final GraphViewModel model = graph.model;
    final GraphInsets? shell = context.dependOnInheritedWidgetOfExactType<ShellScope>()?.layout.insets;
    final EdgeInsets insets = shell == null
        ? graph.insets
        : EdgeInsets.fromLTRB(shell.left, shell.top, shell.right, shell.bottom);
    final ZanshinFfiException? error = model.error;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        GraphBehindError(
          error: error,
          child: Focus(
            focusNode: view.focus,
            onKeyEvent: view.onKey,
            child: Listener(
              onPointerDown: view.pointerDown,
              // A wheel or trackpad scroll over the graph closes an open card menu or bookmark popover, and a name
              // popover beside a card.
              onPointerSignal: view.closeMenus,
              onPointerPanZoomStart: view.closeMenus,
              child: _GraphLayers(
                graph: graph,
                view: view,
                insets: insets,
                inspectorOpen: (shell?.inspectorWidth ?? 0) > 0,
              ),
            ),
          ),
        ),
        // Outside the graph's focus and pointer handling: its keys and presses are the card's own.
        if (error != null)
          Padding(
            padding: insets + const EdgeInsets.all(12),
            child: Center(
              child: switch ((model.failedSearch, graph.search)) {
                (final String failed, final GraphSearchController search) => GraphErrorCard.search(
                  error: error,
                  search: failed,
                  onShowAll: search.showAllForNow,
                  onEditSearch: () => _editSearch(search, AppWindowActionsScope.maybeOf(context)),
                ),
                _ => GraphErrorCard(
                  error: error,
                  onRetry: model.retry,
                  onOpenConfigFile: _openConfigFile(context, error.configFault),
                ),
              },
            ),
          ),
      ],
    );
  }
}

/// Leads to where the view [search] shows is edited: its configuration in the jj log Configurations window, which opens
/// there or goes there when it is open; the search field for every other view.
void _editSearch(GraphSearchController search, AppWindowActions? windows) {
  if (search.shownConfiguration case final String id) {
    search.selectConfiguration?.call(id);
    unawaited(windows?.openRevsetConfigs());
  } else {
    search.focusField();
  }
}

/// Opens Settings on [fault]'s file; null without a fault or for a file Settings does not edit.
VoidCallback? _openConfigFile(BuildContext context, ConfigFault? fault) {
  final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
  final SettingsTarget? target = switch (fault?.scope) {
    ConfigScope.user => SettingsTarget.userConfigFile,
    ConfigScope.repo => SettingsTarget.projectConfigFile,
    ConfigScope.workspace || null => null,
  };
  return windows == null || target == null ? null : () => unawaited(windows.openSettings(target: target));
}

/// The canvas, the card menus over it and the empty graph's caption.
class _GraphLayers extends StatelessWidget {
  const _GraphLayers({required this.graph, required this.view, required this.insets, required this.inspectorOpen});

  final GraphView graph;
  final _GraphViewController view;
  final EdgeInsets insets;
  final bool inspectorOpen;

  @override
  Widget build(BuildContext context) {
    final GraphLayout? layout = graph.model.layout;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (layout != null)
          _GraphCanvasLayer(
            graph: graph,
            layout: layout,
            cards: view.cards,
            insets: insets,
            inspectorOpen: inspectorOpen,
          ),
        if (layout != null)
          GraphCardMenu(
            cards: view.cards,
            model: graph.model,
            inspector: graph.inspectorModel,
            bookmarks: graph.bookmarks,
            deleteBookmark: graph.deleteBookmark,
            tags: graph.tags,
            deleteTag: graph.deleteTag,
            tagUnsigned: graph.tagUnsigned,
          ),
        if (view.showsCaption)
          Padding(
            key: const ValueKey<String>('graph-caption'),
            padding: insets,
            child: const Center(child: _GraphCaption()),
          ),
      ],
    );
  }
}

/// The model's [layout] on a [GraphCanvas], with the shell's [insets] and whether its inspector is open.
class _GraphCanvasLayer extends StatelessWidget {
  const _GraphCanvasLayer({
    required this.graph,
    required this.layout,
    required this.cards,
    required this.insets,
    required this.inspectorOpen,
  });

  final GraphView graph;
  final GraphLayout layout;
  final GraphCardController cards;
  final EdgeInsets insets;
  final bool inspectorOpen;

  @override
  Widget build(BuildContext context) {
    final GraphViewModel model = graph.model;
    return GraphCanvas(
      key: const ValueKey<String>('graph-canvas'),
      layout: layout,
      cards: cards,
      options: graph.options,
      insets: insets,
      reveal: model.reveal,
      pulse: model.pulse,
      pendingKeys: model.pendingKeys,
      anchorHint: model.anchorHint,
      content: model.content,
      onUserScroll: (amount) => ShellScope.maybeOf(context)?.reportUserScroll(amount),
      onWorkingCopyDirection: model.setWorkingCopyDirection,
      minimapSource: model.minimapSource,
      inspectorOpen: inspectorOpen,
      entering: model.entering,
      onExpandStack: model.expandStack,
      onCollapseStack: model.collapseStack,
      flash: model.flash,
      // Through the graph search, else through the model alone.
      onShowGap: (gap) => unawaited(graph.search?.showGap(gap) ?? model.showGap(gap).then((_) {})),
      showChange: model.showChange,
      transition: model.transition,
      drag: model.drag,
    );
  }
}

/// The empty graph's words, centred in the visible rect.
class _GraphCaption extends StatelessWidget {
  const _GraphCaption();

  @override
  Widget build(BuildContext context) =>
      Text(context.l10n.graphEmpty, style: ZsType.control.copyWith(color: ZsColors.of(context).textMuted));
}

/// The drag's ghost on the root overlay, above the islands (Story 10.10): at the pointer + [graphGhostOffset], at the
/// drop point while the drop's verb runs. Its words: a bookmark's row command on a target; on a card with no
/// Available row the first refusal; else the hint; a backwards bookmark row adds the warning. A diff drag (Story 10.27)
/// shows the highlighted row's command like a bookmark drag, its hint "Drop on the change it belongs to". They hide while the menu
/// is open, and the ghost fades over it.
class _GraphDragGhostLayer extends StatelessWidget {
  const _GraphDragGhostLayer({required this.drag});

  final GraphDrag drag;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: drag,
    builder: (context, _) {
      final GraphDragPayload? payload = drag.ghost;
      if (payload == null) {
        return const SizedBox.shrink();
      }
      return _GraphDragGhostAt(drag: drag, payload: payload);
    },
  );
}

/// The ghost of [payload] at the pointer, its command or hint taken from [drag].
class _GraphDragGhostAt extends StatelessWidget {
  const _GraphDragGhostAt({required this.drag, required this.payload});

  final GraphDrag drag;
  final GraphDragPayload payload;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    // The pointer is a window position; the overlay's units are zoomed.
    final Offset pointer = drag.dropPoint ?? drag.pointer;
    final RenderObject? overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    final Offset at =
        (overlay is RenderBox && overlay.hasSize ? overlay.globalToLocal(pointer) : pointer) + graphGhostOffset;
    final GraphDropRow? row = drag.highlightedRow;
    // A change drag's menu names the command in its footer, so the ghost shows none.
    final String? command = drag.highlightedTarget == null || payload is GraphChangeDrag ? null : row?.command;
    final String? hint = command != null
        ? null
        : drag.target != null && drag.refusal != null
        ? drag.refusal
        : switch (payload) {
            GraphBookmarkDrag() => strings.dragHintBookmark,
            GraphDiffDrag() => strings.dragHintDiff,
            GraphChangeDrag() => strings.dragHintChange,
          };
    return Stack(
      children: <Widget>[
        Positioned(
          left: at.dx,
          top: at.dy,
          child: _GraphDragGhostChip(drag: drag, payload: payload, row: row, command: command, hint: hint),
        ),
      ],
    );
  }
}

/// The ghost chip for [payload]: a change, a bookmark (with the backwards warning of [row]) or a diff.
class _GraphDragGhostChip extends StatelessWidget {
  const _GraphDragGhostChip({
    required this.drag,
    required this.payload,
    required this.row,
    required this.command,
    required this.hint,
  });

  final GraphDrag drag;
  final GraphDragPayload payload;
  final GraphDropRow? row;
  final String? command;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphDragPayload payload = this.payload;
    return switch (payload) {
      GraphChangeDrag(:final ZsChangeId id, :final String subject, :final bool workingCopy) => ZsDragGhost(
        chipKey: drag.ghostKey,
        kind: ZsDragGhostKind.change,
        label: subject,
        changeId: id,
        workingCopy: workingCopy,
        command: command,
        hint: hint,
        hideWords: drag.menuOpen || drag.running,
        muted: drag.overMenu,
      ),
      GraphBookmarkDrag(:final String name) => ZsDragGhost(
        chipKey: drag.ghostKey,
        kind: ZsDragGhostKind.bookmark,
        label: name,
        command: command,
        warning: command != null && (row?.backwards ?? false) ? strings.dragBackwardsWarning : null,
        hint: hint,
        hideWords: drag.menuOpen || drag.running,
        muted: drag.overMenu,
      ),
      GraphDiffDrag(:final String? status, :final String? symbol, :final int added, :final int removed) => ZsDragGhost(
        chipKey: drag.ghostKey,
        kind: ZsDragGhostKind.diff,
        label: symbol ?? graphDiffLabel(strings, payload.what),
        status: status,
        added: added,
        removed: removed,
        command: command,
        hint: hint,
        hideWords: drag.menuOpen || drag.running,
        muted: drag.overMenu,
      ),
    };
  }
}
