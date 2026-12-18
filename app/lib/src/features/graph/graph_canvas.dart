// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart' show RouteGeometry;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'graph_card.dart';
import 'graph_content.dart';
import 'graph_day_axis.dart';
import 'graph_drag.dart';
import 'graph_drop_menu.dart';
import 'graph_edge_painter.dart';
import 'graph_focus.dart';
import 'graph_gap_callout.dart';
import 'graph_gaps.dart';
import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'graph_minimap.dart' show GraphMinimapFrame, GraphMinimapSource;
import 'graph_peek.dart';
import 'graph_stack_card.dart';
import 'graph_stack_popover.dart';
import 'graph_view_model.dart' show GraphDirection, GraphFlash, GraphGapTarget, GraphPulse;
import 'graph_viewport.dart';
import 'vertical_layout.dart';

const _dayMs = 86400000;

/// One go-to pulse (Story 10.6 item 12): 650 ms, three times.
const graphPulseCycle = Duration(milliseconds: 650);

/// How long the viewport rests before the canvas loads the content on screen (Story 10.11).
const graphContentSettle = Duration(milliseconds: 100);

/// The content page's horizontal buffer beside the visible window: the cache extent (Story 10.11). Vertically it is
/// one viewport height.
const double graphContentBufferX = 250;

/// When the born card's edges start drawing in during a transition (Story 10.20).
const graphBornEdgeDelay = Duration(milliseconds: 140);

/// How long the born card's edges take to draw in.
const graphBornEdgeDraw = Duration(milliseconds: 520);

/// The drag's auto-scroll zone inside the unobscured area (Story 10.10).
const double graphAutoScrollZone = 56;

/// How far outside the unobscured area the auto-scroll still runs (Story 10.10).
const double graphAutoScrollOutside = 24;

/// One axis of the drag's auto-scroll per frame (Story 10.10): toward [lo] or [hi] when [v] lies within
/// [graphAutoScrollZone] inside that edge, or up to [graphAutoScrollOutside] outside it, `ceil((56 − d) / 4)` px; else 0.
double graphAutoScrollStep(double lo, double hi, double v) {
  final double toLo = v - lo;
  final double toHi = hi - v;
  if (toLo < graphAutoScrollZone && toLo >= -graphAutoScrollOutside) {
    return -((graphAutoScrollZone - toLo) / 4).ceilToDouble();
  }
  if (toHi < graphAutoScrollZone && toHi >= -graphAutoScrollOutside) {
    return ((graphAutoScrollZone - toHi) / 4).ceilToDouble();
  }
  return 0;
}

/// A transition's length under [motion]: its longest part (Story 10.20; 720 ms, 540 ms under reduce motion).
Duration graphTransitionDuration(ZsMotion motion) => <Duration>[
  motion.durFlip + motion.durSlide,
  motion.durBirth,
  graphArrivalDelay + graphArrivalFade,
  if (motion.durFlip > Duration.zero) graphBornEdgeDelay + graphBornEdgeDraw,
].reduce((a, b) => a > b ? a : b);

/// A viewport over [layout] with commit cards (Story 10.3), the router's edges (Story 10.4) and Free's day axis (Story
/// 10.2): the composition the catalogue and `GraphView` share (Story 10.5). It owns its scroll controllers, its rows
/// (once per layout, remapped per metrics change), its day-axis painter (rebuilt when the rows, the theme or the local
/// day of [cards]' "now" change) and its edge painter; its [GraphRouteCache] runs the route's per-layout stage once per
/// layout and its geometry once per card size (in `Isolate.run` above `routeSyncNodeLimit` nodes; edges appear when it
/// completes). @'s lineage is on, the selection is the anchor while it is on screen.
///
/// Story 10.6, all paint-only for the cards:
/// - **Focus path:** the hovered card, its ancestors and descendants stay; every other card paints at .4 and every
///   other edge dims, fading on `--dur-hover`. The set is computed once per hovered key.
/// - **Peek and tooltips:** a layer above the viewport opens the [GraphPeek] after `--delay-peek` of rest on a card
///   body, and an affordance's tooltip after `--delay-tooltip`; never while a card menu is open or a pan runs. The
///   peek's card stays pinned; entering the peek keeps the hover.
/// - **Reveals:** a user select reveals a covered card ([GraphRevealAlignment.covered]), the keyboard focus card is
///   revealed minimally.
/// - **Pulse:** each new [pulse] rings its card 3 × 650 ms ease-out in the accent role, growing 2 → 22 px (2 px held
///   under reduce motion) while fading 80 % → 0 %, painted in the overlay hook with the card raised and pinned.
/// - **@:** where @ lies outside the unobscured area deflated by 8 px goes to [onWorkingCopyDirection].
///
/// **Content (Story 10.11):** with a [content] cache, once the viewport has settled — no scroll change for
/// [graphContentSettle], no canvas pan held, no drag or fling on either axis — and after a new layout or card size, it
/// loads the content of the visible nodes plus a buffer (one viewport height, [graphContentBufferX] beside); cards and
/// the peek read the cache.
///
/// **Operations (Story 10.20):** each new [transition] of the shown layout runs once on one ticker
/// ([graphTransitionDuration]): the viewport glides, grows and fades the cards, paint-only; the edge layer is hidden
/// for `--dur-flip` and fades back over `--dur-slide` on `--ease-state` while the born card's edges draw in from their
/// parent end ([graphBornEdgeDelay], [graphBornEdgeDraw]; under reduce motion they come with the layer); its flash
/// keys run 10.19's flash; the born card is revealed (covered, animated) after `--dur-flip`; the peek waits for the
/// end. A [GraphTransition.continued] one keeps the running transition going onto its layout; a layout without one
/// ends it at once and still reveals its covered born card, unless that layout brings a [reveal].
///
/// User scrolling it reports to [onUserScroll]: canvas mouse pans (|dx| + |dy| per move) and fling glides (per axis,
/// the updates without drag details that follow ones with them, until that axis's scroll end). Wheel and trackpad
/// pans are the shell's own; programmatic scrolls are never reported.
// WHY: Flutter needs a State as the vsync of the canvas's AnimationControllers and its auto-scroll Ticker.
// ignore: extra_lints/avoid_stateful_widget
class GraphCanvas extends StatefulWidget {
  /// A canvas over [layout] whose cards read [cards].
  const GraphCanvas({
    required this.layout,
    required this.cards,
    this.options = const GraphViewOptions(),
    this.insets = EdgeInsets.zero,
    this.reveal,
    this.pulse,
    this.pendingKeys = const <String>{},
    this.anchorHint,
    this.content,
    this.onUserScroll,
    this.onWorkingCopyDirection,
    this.minimapSource,
    this.inspectorOpen = false,
    this.entering,
    this.onExpandStack,
    this.onCollapseStack,
    this.flash,
    this.onShowGap,
    this.showChange,
    this.transition,
    this.drag,
    super.key,
  });

  /// The graph's drag-and-drop (Story 10.10): the canvas resolves its target, pins and dims its source, highlights
  /// its target, shows its menu and auto-scrolls; null drags nothing.
  final GraphDrag? drag;

  /// The operation's landing of [layout] (Story 10.20); each new instance runs once.
  final GraphTransition? transition;

  /// The gap reveals' flashes (Story 10.19); each new value runs once.
  final ValueListenable<GraphFlash?>? flash;

  /// A gap callout's "Show in `all()`" (Story 10.19); null disables it.
  final ValueChanged<GraphGapTarget>? onShowGap;

  /// `jj show` of a commit id: a Missing edge's hidden parents in the gap callout (Story 10.19).
  final GraphShowChange? showChange;

  /// The keys that fade in once with [layout] (Story 10.17: an expand's members but its anchor); each new set runs
  /// once, by identity.
  final Set<String>? entering;

  /// Expands the stack of a key (a stack card's click, Enter or Space); null leaves stacks closed.
  final ValueChanged<String>? onExpandStack;

  /// Collapses the expanded run of a key (its bracket's button); null shows no button.
  final ValueChanged<String>? onCollapseStack;

  /// Whether the inspector covers the plane's right side (Story 10.8): when it opens, a selection it covers scrolls
  /// clear ([GraphRevealAlignment.covered], animated); a width change moves nothing.
  final bool inspectorOpen;

  /// The layout shown.
  final GraphLayout layout;

  /// The cards' shared state, "now" included; its owner disposes it.
  final GraphCardController cards;

  /// The card width and detail (the mode belongs to the layout).
  final GraphViewOptions options;

  /// The plane's live margins: the visible rect is the viewport inside them.
  final EdgeInsets insets;

  /// The reveal the next relayout applies once, by identity.
  final GraphReveal? reveal;

  /// The go-to pulses; each new value runs once.
  final ValueListenable<GraphPulse?>? pulse;

  /// The cards of a running action (10.9): they paint at `--disabled-opacity`.
  final Set<String> pendingKeys;

  /// The anchor of a running action's reload (10.9); null anchors on the selection.
  final String? anchorHint;

  /// The card content cache it loads into (Story 10.11); null shows the layout's own content.
  final GraphContent? content;

  /// Receives user scrolling.
  final ValueChanged<double>? onUserScroll;

  /// Receives where @ lies off screen, on each change.
  final ValueChanged<GraphDirection?>? onWorkingCopyDirection;

  /// Receives this canvas's geometry and scroll controllers after each build that changed them (Story 10.16).
  final GraphMinimapSource? minimapSource;

  @override
  State<GraphCanvas> createState() => _GraphCanvasState();
}

class _GraphCanvasState extends State<GraphCanvas> with TickerProviderStateMixin {
  late final _canvas = _CanvasController(vsync: this);

  @override
  void initState() {
    super.initState();
    _canvas.attach(_inputsOf(widget));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _canvas.dependenciesChanged(
      motion: ZsMotion.of(context),
      tooltips: ZsAppearance.of(context).tooltips,
      tokens: ZsMetrics.of(context),
      view: View.of(context),
      strings: context.l10n,
      textDirection: Directionality.of(context),
    );
  }

  @override
  void didUpdateWidget(GraphCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _canvas.follow(_inputsOf(widget));
  }

  @override
  void dispose() {
    _canvas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _canvas,
    builder: (context, _) => _Canvas(
      controller: _canvas,
      pendingKeys: widget.pendingKeys,
      anchorHint: widget.anchorHint,
      onShowGap: widget.onShowGap,
    ),
  );
}

/// The canvas's inputs the controller keeps: its timers, listeners, post-frame callbacks and the card controller's
/// callbacks read them after the build that handed them in, and [_CanvasController.follow] diffs against them.
typedef _CanvasInputs = ({
  GraphLayout layout,
  GraphCardController cards,
  GraphViewOptions options,
  EdgeInsets insets,
  GraphReveal? reveal,
  ValueListenable<GraphPulse?>? pulse,
  GraphContent? content,
  ValueChanged<double>? onUserScroll,
  ValueChanged<GraphDirection?>? onWorkingCopyDirection,
  GraphMinimapSource? minimapSource,
  bool inspectorOpen,
  Set<String>? entering,
  ValueChanged<String>? onExpandStack,
  ValueChanged<String>? onCollapseStack,
  ValueListenable<GraphFlash?>? flash,
  GraphShowChange? showChange,
  GraphTransition? transition,
  GraphDrag? drag,
});

_CanvasInputs _inputsOf(GraphCanvas canvas) => (
  layout: canvas.layout,
  cards: canvas.cards,
  options: canvas.options,
  insets: canvas.insets,
  reveal: canvas.reveal,
  pulse: canvas.pulse,
  content: canvas.content,
  onUserScroll: canvas.onUserScroll,
  onWorkingCopyDirection: canvas.onWorkingCopyDirection,
  minimapSource: canvas.minimapSource,
  inspectorOpen: canvas.inspectorOpen,
  entering: canvas.entering,
  onExpandStack: canvas.onExpandStack,
  onCollapseStack: canvas.onCollapseStack,
  flash: canvas.flash,
  showChange: canvas.showChange,
  transition: canvas.transition,
  drag: canvas.drag,
);

bool _scrolling(ScrollController controller) => controller.hasClients && controller.position.isScrollingNotifier.value;

bool _laidOut(ScrollController controller) {
  if (!controller.hasClients) {
    return false;
  }
  final ScrollPosition position = controller.position;
  return position.hasViewportDimension && position.hasPixels;
}

/// The edges of [transition]'s born card in its `to`, when it grows (the viewport's rule: a key new in `from` grown
/// out of an anchor `from` shows).
Set<int> _bornEdgesOf(GraphTransition transition) {
  final GraphLayout layout = transition.to;
  final String? key = transition.born;
  final GraphLayout from = transition.from;
  final bool grows =
      key != null &&
      from.indexOfKey(key) == null &&
      transition.anchor != null &&
      from.placeOfKey(transition.anchor!) != null;
  final int? born = grows ? layout.placeOfKey(key) : null;
  if (born == null) {
    return const <int>{};
  }
  final ({int start, int end}) parents = layout.parentEdges(born);
  final ({int start, int end}) children = layout.childEdges(born);
  return <int>{
    for (int e = parents.start; e < parents.end; e++) e,
    for (int s = children.start; s < children.end; s++) layout.childEdgeAt(s),
  };
}

/// A canvas axis's scroll controller. The viewport corrects the offset during layout (a far reveal, the anchor), which
/// notifies no listener, and notifying inside layout would schedule a build during the frame: [announce] tells the
/// listeners after the frame instead.
class _CanvasScrollController extends ScrollController {
  _CanvasScrollController() {
    addListener(_heard);
  }

  // The offset the listeners last heard.
  double _pixels = 0;

  /// Notifies the listeners when the offset moved since they last heard.
  void announce() {
    if (hasClients && position.hasPixels && position.pixels != _pixels) {
      notifyListeners();
    }
  }

  void _heard() {
    if (hasClients && position.hasPixels) {
      _pixels = position.pixels;
    }
  }
}

/// What the canvas owns beside its widget: the scroll controllers, the rows, painters and gaps it caches, the
/// animations (on the vsync it is given), the timers, and the hover, peek, tooltip, gap, stack, transition and drag
/// state. It keeps the canvas's inputs and lookups as [attach], [follow] and [dependenciesChanged] last handed them in,
/// and notifies where the canvas used to rebuild.
class _CanvasController extends ChangeNotifier {
  _CanvasController({required this._vsync});

  final TickerProvider _vsync;

  final _vertical = _CanvasScrollController();
  final _horizontal = _CanvasScrollController();
  final _viewport = GraphViewportController();
  late final _routes = GraphRouteCache(onRouted: notifyListeners);

  // The hovered gap target (paint-only).
  final _gapHover = ValueNotifier<int?>(null);

  // The gap reveal's flash.
  late final _flash = AnimationController(vsync: _vsync)..addStatusListener(_flashStatus);

  // The axes whose drag has delivered an update since their last scroll end.
  final _dragged = <Axis>{};

  // The focus path's dim.
  late final _dim = AnimationController(vsync: _vsync, duration: ZsMotion.full.durHover)..addStatusListener(_dimStatus);

  // The pulse.
  late final _pulse = AnimationController(vsync: _vsync, duration: graphPulseCycle * 3)
    ..addStatusListener(_pulseStatus);

  // The expand's fade-in (one ticker for every entering card) and the hovered bracket's run.
  late final _enter = AnimationController(vsync: _vsync, value: 1);
  final _bracketRun = ValueNotifier<int?>(null);

  // The running transition (one ticker).
  late final _transition = AnimationController(vsync: _vsync)
    ..addListener(_transitionTicked)
    ..addStatusListener(_transitionStatus);

  // The drag's auto-scroll.
  late final Ticker _autoScroll = _vsync.createTicker(_autoScrollTick);

  /// The canvas's inputs as last handed in.
  late _CanvasInputs _inputs;

  // The rows, the day axis and its rows and day, the edge painter and the gaps the canvas caches.
  VerticalLayout? _rows;
  GraphDayAxisPainter? _axis;
  VerticalLayout? _axisRows;
  int? _axisDay;
  GraphEdgePainter? _edges;
  GraphGaps? _gaps;

  // The gap callout's open gap and its target point (plane), the timers; _gapHover holds the hovered target.
  int? _gapOpen;
  Offset? _gapPoint;
  Offset? _gapPendingPoint;
  Timer? _gapTimer;
  Timer? _gapCloseTimer;
  var _inGapCallout = false;

  // The open stub's hidden parents: one `jj show` per open, kept while it stays open.
  Future<List<ZsChangeId>>? _gapHidden;

  // The gap reveal's last flash, which _flash animates, and the keys it flashes.
  GraphFlash? _lastFlash;
  var _flashKeys = const <String>{};

  // The focus path: the set of the hovered key in this layout, kept while _dim fades it out.
  Uint8List? _focus;
  String? _focusKey;
  GraphLayout? _focusLayout;

  // The last pulse, which _pulse animates, and the key it pulses.
  GraphPulse? _lastPulse;
  String? _pulseKey;

  // The peek: the open key, the one shown while it leaves, and the pending one.
  String? _peekKey;

  /// The peek that shows, open or leaving.
  String? shownPeekKey;
  Timer? _peekTimer;
  String? _peekTimerKey;

  // An affordance's tooltip: the open one, the pending one, the timer that hides the open one by itself, and the one
  // it hid, which shows again only after the hovered area changed (Story 11.32).
  ({String key, GraphCardHoverArea area})? _tip;
  Timer? _tipTimer;
  ({String key, GraphCardHoverArea area})? _tipPending;
  Timer? _tipHideTimer;
  ({String key, GraphCardHoverArea area})? _tipSpent;

  GraphDirection? _direction;
  var _directionReported = false;

  // The content settle: restarted by every scroll change, a new layout or card size.
  Timer? _settle;

  // The cards the expand fades in with _enter.
  var _enterKeys = const <String>{};

  // The transition _transition runs, its born card's edges, the after-glide reveal.
  GraphTransition? _moving;
  var _bornEdges = const <int>{};
  String? _bornReveal;

  // The drag seen last, the arming of the _autoScroll ticker, the open menu's rect and placement.
  var _dragActive = false;
  Offset? _dragPointer;
  var _autoScrollArmed = false;
  var _resolvePending = false;
  Rect? _menuRect;
  var _menuAbove = false;

  // The canvas's lookups as last handed in: the timers, the drag listener and the backwards announcement read them.
  ZsMotion _motion = ZsMotion.full;
  var _tooltips = const ZsTooltipTiming();
  ZsMetrics? _tokens;
  late FlutterView _view;
  late AppLocalizations _strings;
  late TextDirection _textDirection;

  Object? _dragSeen;

  // Timers, post-frame callbacks and animation statuses may run after this controller is disposed.
  var _disposed = false;

  /// The placed gaps of the shown layout; null while a new layout is still being routed (the old placement's indices
  /// belong to the old layout).
  GraphGaps? get _currentGaps => identical(_gaps?.layout, _inputs.layout) ? _gaps : null;

  /// Where the plane's (0, 0) sits in the canvas's local coordinates.
  Offset get _planeShift => _inputs.insets.topLeft - Offset(_horizontal.offset, _vertical.offset);

  /// How far the running transition is; null when none runs.
  Duration? get _transitionElapsed =>
      _moving != null && _transition.isAnimating ? _transition.duration! * _transition.value : null;

  /// Keeps [inputs] and starts following their listenables and the scroll controllers.
  void attach(_CanvasInputs inputs) {
    _inputs = inputs;
    _listen(inputs.cards);
    _attachDrag(inputs.drag);
    inputs.pulse?.addListener(_pulseChanged);
    inputs.flash?.addListener(_flashChanged);
    _vertical
      ..addListener(_measureDirection)
      ..addListener(_scheduleContent)
      ..addListener(_scrolledUnderDrag);
    _horizontal
      ..addListener(_measureDirection)
      ..addListener(_scheduleContent)
      ..addListener(_scrolledUnderDrag);
    _scheduleContent();
  }

  /// Takes the motion tokens' durations and the tooltip timing, and keeps the lookups the drag reads; a density
  /// change reloads the content.
  void dependenciesChanged({
    required ZsMotion motion,
    required ZsTooltipTiming tooltips,
    required ZsMetrics tokens,
    required FlutterView view,
    required AppLocalizations strings,
    required TextDirection textDirection,
  }) {
    _view = view;
    _strings = strings;
    _textDirection = textDirection;
    _motion = motion;
    _tooltips = tooltips;
    _dim.duration = motion.durHover;
    _enter.duration = motion.durSlide;
    _flash.duration = motion.durFlash;
    _transition.duration = graphTransitionDuration(motion);
    // A density change moves the cards: the visible page is another one.
    final ZsMetrics? old = _tokens;
    if (old != null &&
        (tokens.cardHCompact != old.cardHCompact ||
            tokens.cardHDetailed != old.cardHDetailed ||
            tokens.graphGapX != old.graphGapX ||
            tokens.graphGapY != old.graphGapY)) {
      _scheduleContent();
    }
    _tokens = tokens;
  }

  /// The canvas got new [inputs]: follows their listenables, layout, entering keys, transition, inspector and content
  /// against the ones last handed in.
  void follow(_CanvasInputs inputs) {
    final _CanvasInputs old = _inputs;
    _inputs = inputs;
    _followListenables(old, inputs);
    final bool newLayout = !identical(old.layout, inputs.layout);
    _followLayout(old, inputs, newLayout: newLayout);
    _followTransition(old, inputs, newLayout: newLayout);
    if (inputs.inspectorOpen && !old.inspectorOpen) {
      // After the frame that hands the viewport the inspector's inset.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final String? key = _inputs.cards.selected.value;
        if (!_disposed && key != null) {
          _viewport.reveal(key, alignment: GraphRevealAlignment.covered, animate: true);
        }
      });
    }
    // A reveal or an anchor jump corrects the offset without notifying its listeners.
    final GraphViewOptions oldOptions = old.options;
    final GraphViewOptions options = inputs.options;
    if (newLayout ||
        !identical(old.reveal, inputs.reveal) ||
        !identical(old.content, inputs.content) ||
        oldOptions.cardWidth != options.cardWidth ||
        oldOptions.detailedCards != options.detailedCards ||
        old.insets != inputs.insets) {
      _scheduleContent();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _detachDrag(_inputs.drag);
    _autoScroll.dispose();
    _unlisten(_inputs.cards);
    _inputs.minimapSource?.retract(_vertical);
    _inputs.pulse?.removeListener(_pulseChanged);
    _inputs.flash?.removeListener(_flashChanged);
    _peekTimer?.cancel();
    _tipTimer?.cancel();
    _tipHideTimer?.cancel();
    _gapTimer?.cancel();
    _gapCloseTimer?.cancel();
    _settle?.cancel();
    _transition.dispose();
    _dim.dispose();
    _pulse.dispose();
    _flash.dispose();
    _gapHover.dispose();
    _enter.dispose();
    _bracketRun.dispose();
    _routes.dispose();
    _axis?.dispose();
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  /// Moves the listeners from [old]'s card controller, drag, pulse and flash to [inputs]' where they changed.
  void _followListenables(_CanvasInputs old, _CanvasInputs inputs) {
    if (!identical(old.cards, inputs.cards)) {
      _unlisten(old.cards);
      _listen(inputs.cards);
    }
    if (!identical(old.drag, inputs.drag)) {
      _detachDrag(old.drag);
      _attachDrag(inputs.drag);
    }
    if (!identical(old.pulse, inputs.pulse)) {
      old.pulse?.removeListener(_pulseChanged);
      inputs.pulse?.addListener(_pulseChanged);
    }
    if (!identical(old.flash, inputs.flash)) {
      old.flash?.removeListener(_flashChanged);
      inputs.flash?.addListener(_flashChanged);
    }
  }

  /// A [newLayout] closes the gap callout, refocuses and drops the bracket run; new entering keys start the entrance.
  void _followLayout(_CanvasInputs old, _CanvasInputs inputs, {required bool newLayout}) {
    if (newLayout) {
      // A gap index belongs to its layout.
      _closeGap();
      _updateFocus();
      if (_bracketRun.value != null) {
        _bracketRun.value = null;
      }
    }
    final Set<String>? entering = inputs.entering;
    if (!identical(old.entering, entering) && entering != null && entering.isNotEmpty) {
      // Before this build lays the new layout's cards out: they read the set.
      _enterKeys = entering;
      _enter.forward(from: 0);
    } else if (newLayout) {
      _enterKeys = const <String>{};
    }
  }

  /// A transition that landed on [inputs]' layout starts or keeps going; a [newLayout] without one ends the running one.
  void _followTransition(_CanvasInputs old, _CanvasInputs inputs, {required bool newLayout}) {
    final GraphTransition? transition = inputs.transition;
    final bool landed =
        !identical(old.transition, transition) && transition != null && identical(transition.to, inputs.layout);
    if (landed && !transition.isContinued) {
      _startTransition(transition);
    } else if (landed && transition.continues(_moving)) {
      // A later layout of the running landing (a same-op reload): it keeps going onto that layout.
      _moving = transition;
      _bornEdges = _bornEdgesOf(transition);
      if (inputs.reveal != null && !identical(old.reveal, inputs.reveal)) {
        _bornReveal = null; // The layout's own reveal (a go-to, an expand) wins over the born card's.
      }
    } else if (newLayout && _moving != null) {
      _endTransition(old, inputs);
    }
  }

  /// A layout without a transition ends the running one; its covered born card is still revealed, unless the layout
  /// brings a new reveal of its own.
  void _endTransition(_CanvasInputs old, _CanvasInputs inputs) {
    final String? born = _bornReveal;
    _moving = null;
    _bornEdges = const <int>{};
    _bornReveal = null;
    _transition.stop();
    _openWaitingPeek();
    if (born != null && (inputs.reveal == null || identical(old.reveal, inputs.reveal))) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && _moving == null && _inputs.layout.placeOfKey(born) != null) {
          _viewport.reveal(born, alignment: GraphRevealAlignment.covered, animate: true);
        }
      });
    }
  }

  /// After this frame's layout: measures where @ lies and hands the minimap the frame of [rows] and [metrics].
  void _scheduleAfterLayout(VerticalLayout rows, GraphMetrics metrics) {
    // After layout: the layout, the insets or the size may have moved @ in or out of view, and a reveal or an anchor
    // may have corrected the offsets without telling their listeners.
    final SchedulerBinding scheduler = SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (!_disposed) {
          _vertical.announce();
          _horizontal.announce();
        }
        _measureDirection();
      });
    final _CanvasInputs inputs = _inputs;
    final GraphMinimapSource? minimap = inputs.minimapSource;
    if (minimap != null) {
      final frame = GraphMinimapFrame(
        layout: inputs.layout,
        rows: rows,
        metrics: metrics,
        geometry: _routes.geometryFor(inputs.layout, metrics),
        insets: inputs.insets,
        vertical: _vertical,
        horizontal: _horizontal,
      );
      // After this frame: the minimap is a sibling slot, which must not rebuild while this one builds.
      scheduler.addPostFrameCallback((_) {
        if (!_disposed && identical(_inputs.minimapSource, minimap)) {
          minimap.publish(frame);
        }
      });
    }
  }

  void _scheduleContent() {
    _settle?.cancel();
    _settle = _inputs.content == null ? null : Timer(graphContentSettle, _loadContent);
  }

  void _loadContent() {
    _settle = null;
    final GraphContent? content = _inputs.content;
    if (_disposed || content == null || !_laidOut(_vertical)) {
      return;
    }
    // A held pan or a drag without movement changes no offset: look again after another rest.
    if (_viewport.isPanning || _scrolling(_vertical) || _scrolling(_horizontal)) {
      _scheduleContent();
      return;
    }
    final List<int> nodes = _viewport.nodesNear(graphContentBufferX, _vertical.position.viewportDimension);
    // An empty window (no size yet) must not supersede the page in flight.
    if (nodes.isNotEmpty) {
      content.load(_inputs.layout, nodes);
    }
  }

  void _listen(GraphCardController cards) {
    cards.now.addListener(_nowChanged);
    cards.hovered.addListener(_hoverChanged);
    cards.hoverArea.addListener(_hoverChanged);
    cards.menuOpen.addListener(_hoverChanged);
    cards.userSelections.addListener(_userSelected);
    cards.focused.addListener(_focusedChanged);
    cards
      ..onExpandStack = _expandStack
      ..onCollapseStack = _collapseStackOf
      ..cardRect = _viewport.globalCardRectOf;
  }

  void _unlisten(GraphCardController cards) {
    cards.now.removeListener(_nowChanged);
    cards.hovered.removeListener(_hoverChanged);
    cards.hoverArea.removeListener(_hoverChanged);
    cards.menuOpen.removeListener(_hoverChanged);
    cards.userSelections.removeListener(_userSelected);
    cards.focused.removeListener(_focusedChanged);
    if (cards.onExpandStack == _expandStack) {
      cards.onExpandStack = null;
    }
    if (cards.onCollapseStack == _collapseStackOf) {
      cards.onCollapseStack = null;
    }
    if (cards.cardRect == _viewport.globalCardRectOf) {
      cards.cardRect = null;
    }
  }

  void _attachDrag(GraphDrag? drag) {
    drag
      ?..addListener(_dragChanged)
      ..toViewport = _toViewport
      ..onBackwards = _announceBackwards;
  }

  void _detachDrag(GraphDrag? drag) {
    drag?.removeListener(_dragChanged);
    if (drag != null && drag.toViewport == _toViewport) {
      drag.toViewport = null;
    }
    if (drag != null && drag.onBackwards == _announceBackwards) {
      drag.onBackwards = null;
    }
  }

  /// The ghost is excluded from semantics, so its backwards warning reaches VoiceOver only as an announcement.
  void _announceBackwards() {
    if (_inputs.drag?.highlightedRow?.warning(_strings) case final String warning) {
      unawaited(SemanticsService.sendAnnouncement(_view, warning, _textDirection));
    }
  }

  Rect? _toViewport(Rect global) {
    // Both corners through the transform: a zoomed window scales global sizes.
    final Offset? topLeft = _viewport.toLocal(global.topLeft);
    final Offset? bottomRight = _viewport.toLocal(global.bottomRight);
    return topLeft == null || bottomRight == null ? null : Rect.fromPoints(topLeft, bottomRight);
  }

  void _dragChanged() {
    final GraphDrag drag = _inputs.drag!;
    final bool active = drag.active;
    if (active && !_dragActive) {
      // Drag start: no peek, no tooltip, no gap callout; the auto-scroll arms once the pointer is well inside.
      _closeGap();
      _peekTimer?.cancel();
      _tipTimer?.cancel();
      _peekTimer = _tipTimer = null;
      _peekTimerKey = null;
      _tipPending = null;
      _peekKey = null;
      _tip = null;
      _autoScrollArmed = false;
      if (!_autoScroll.isActive) {
        _autoScroll.start();
      }
    } else if (!active && _dragActive) {
      _autoScroll.stop();
      _dragPointer = null;
    }
    _dragActive = active;
    if (active && drag.pointer != _dragPointer) {
      _dragPointer = drag.pointer;
      _resolveDropTarget();
    }
    final GraphCardController cards = _inputs.cards;
    cards.dropTarget.value = drag.menuOpen || active ? drag.highlightedTarget : null;
    // Story 10.27: the card files or hunks come from draws its "from" border.
    cards.dragFrom.value = switch (drag.payload) {
      final GraphDiffDrag diff when active => diff.key,
      _ => null,
    };
    if (!drag.menuOpen) {
      // A menu is hit-tested only once its layer was built for the current target.
      _menuRect = null;
    }
    // Only what the build reads rebuilds the canvas; a pointer move alone does not.
    final Object seen = (
      active,
      drag.payload,
      drag.target,
      drag.menuOpen,
      drag.highlight,
      drag.rows,
    );
    if (!_disposed && seen != _dragSeen) {
      _dragSeen = seen;
      notifyListeners();
    }
  }

  /// Any scroll during a drag (the wheel, a trackpad, the auto-scroll, a reveal) moves the cards under a resting
  /// pointer: the target is resolved again after the frame, once the menu's rect follows the new offset.
  void _scrolledUnderDrag() {
    if (!_dragActive || _resolvePending) {
      return;
    }
    _resolvePending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _resolvePending = false;
      if (!_disposed && _dragActive) {
        _resolveDropTarget();
      }
    });
  }

  /// The drag's target from its pointer: the open menu's row, else the top-most card in the unobscured area that is
  /// neither the source nor a stack.
  void _resolveDropTarget() {
    final GraphDrag drag = _inputs.drag!;
    final Offset? local = _viewport.toLocal(drag.pointer);
    final Rect? area = _viewport.unobscured;
    final Rect? menu = drag.menuOpen ? _menuRect : null;
    if (local != null && menu != null && menu.contains(local)) {
      final List<GraphDropRow> rows = drag.rows ?? const <GraphDropRow>[];
      final List<Rect> rects = graphDropMenuGeometry(
        rows,
        above: _menuAbove,
        rowStep: _tokens!.rowStep,
      ).rows;
      final Offset inMenu = local - menu.topLeft;
      drag.hover(drag.target, menuRow: rects.indexWhere((r) => r.contains(inMenu)));
      return;
    }
    if (local != null && menu != null && menu.inflate(graphDropMenuGap).contains(local)) {
      // The gap between the card and its menu keeps the target, so the pointer can cross it.
      drag.hover(drag.target);
      return;
    }
    String? key = local != null && area != null && area.contains(local) ? _viewport.keyAt(drag.pointer) : null;
    final GraphLayout layout = _inputs.layout;
    final int? node = key == null ? null : layout.indexOfKey(key);
    if (key == drag.payload?.key || (node != null && layout.isStackNode(node))) {
      key = null;
    }
    drag.hover(key);
  }

  /// One frame of the auto-scroll: a 56 px zone inside the unobscured area, still active up to 24 px outside it,
  /// `ceil((56 − d) / 4)` px per frame per axis; armed once the pointer was more than 56 px inside on all sides.
  void _autoScrollTick(Duration _) {
    final GraphDrag? drag = _inputs.drag;
    final Offset? p = drag == null || !drag.active ? null : _viewport.toLocal(drag.pointer);
    final Rect? area = _viewport.unobscured;
    if (p == null || area == null || !_laidOut(_vertical) || !_laidOut(_horizontal)) {
      return;
    }
    if (!_autoScrollArmed) {
      _autoScrollArmed = area.deflate(graphAutoScrollZone).contains(p);
      return;
    }
    if (drag!.overMenu) {
      // A pointer resting on the open menu chooses a row; scrolling would slide the menu away under it.
      return;
    }
    final step = Offset(
      graphAutoScrollStep(area.left, area.right, p.dx),
      graphAutoScrollStep(area.top, area.bottom, p.dy),
    );
    if (step == Offset.zero) {
      return;
    }
    for (final (ScrollController c, double d) in <(ScrollController, double)>[
      (_horizontal, step.dx),
      (_vertical, step.dy),
    ]) {
      if (d != 0) {
        final ScrollPosition position = c.position;
        c.jumpTo(clampDouble(position.pixels + d, position.minScrollExtent, position.maxScrollExtent));
      }
    }
  }

  /// The local day of [nowMs] at the layout's fixed offset.
  int _dayOf(int nowMs) => ((nowMs + _inputs.layout.utcOffsetMinutes * 60000) / _dayMs).floor();

  void _nowChanged() {
    if (_dayOf(_inputs.cards.now.value) != _axisDay) {
      notifyListeners();
    }
  }

  void _hoverChanged() {
    _updateFocus();
    _syncPeek();
    // A card menu suppresses the gap callout; a card under the pointer takes the hover from a gap.
    final GraphCardController cards = _inputs.cards;
    if (cards.menuOpen.value != null) {
      _closeGap();
    } else if (cards.hovered.value != null && _gapHover.value != null) {
      _setGapHover(null, null);
    }
  }

  /// The focus set of the hovered key in this layout (cached per key and layout), and the dim toward it.
  void _updateFocus() {
    final String? key = _inputs.cards.hovered.value;
    final GraphLayout layout = _inputs.layout;
    final int? node = key == null ? null : layout.indexOfKey(key);
    if (node != null) {
      if (key != _focusKey || !identical(_focusLayout, layout)) {
        _focus = graphFocusSet(layout, node);
        _focusKey = key;
        _focusLayout = layout;
      }
      _dim.forward();
    } else {
      _dim.reverse();
    }
  }

  void _dimStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !_disposed) {
      // The last fade frame painted the set at dim 0; dropping it ends the hovered edge tone too.
      _focus = null;
      _focusKey = null;
      notifyListeners();
    }
  }

  void _syncPeek() {
    final GraphCardController cards = _inputs.cards;
    final String? key = cards.hovered.value;
    final GraphCardHoverArea? area = cards.hoverArea.value;
    final menu = cards.menuOpen.value != null;
    _syncPeekTimer(key != null && !menu && area?.part == GraphCardHoverPart.body ? key : null);
    _syncTip(key, area, menu: menu);
  }

  /// The peek follows the card [bodyKey] whose body is hovered (null while no body is): a shown peek of another card
  /// closes, and the peek's (or a stack's member list's) delay starts.
  void _syncPeekTimer(String? bodyKey) {
    if (_peekKey != null && _peekKey != bodyKey) {
      _peekKey = null;
      notifyListeners();
    }
    if (_peekKey == null && bodyKey != null) {
      if (_peekTimerKey != bodyKey) {
        _peekTimer?.cancel();
        _peekTimerKey = bodyKey;
        // A stack opens its member list instead of the peek, sooner (Story 10.17).
        final GraphLayout layout = _inputs.layout;
        final int? node = layout.indexOfKey(bodyKey);
        final bool stack = node != null && layout.isStackNode(node);
        _peekTimer = Timer(stack ? _motion.delayStackList : _motion.delayPeek, _openPeek);
      }
    } else if (bodyKey == null || _peekKey != null) {
      _peekTimer?.cancel();
      _peekTimer = null;
      _peekTimerKey = null;
    }
  }

  /// The tooltip follows the hovered affordance [area] of card [key] while no card [menu] is open: a shown tooltip of
  /// another affordance closes, and the tooltip's delay starts unless this one was spent.
  void _syncTip(String? key, GraphCardHoverArea? area, {required bool menu}) {
    final String? tooltip = area?.tooltip;
    final ({String key, GraphCardHoverArea area})? wanted =
        key != null && !menu && area != null && area.part != GraphCardHoverPart.body && (tooltip?.isNotEmpty ?? false)
        ? (key: key, area: area)
        : null;
    if (_tip != null && _tip != wanted) {
      _tip = null;
      notifyListeners();
    }
    if (_tipSpent != wanted) {
      _tipSpent = null;
    }
    if (_tip == null && wanted != null && wanted != _tipSpent) {
      if (_tipPending != wanted) {
        _tipTimer?.cancel();
        _tipPending = wanted;
        _tipTimer = Timer(_tooltips.delay, _openTip);
      }
    } else {
      _tipTimer?.cancel();
      _tipTimer = null;
      _tipPending = null;
    }
  }

  void _openPeek() {
    final String? key = _peekTimerKey;
    _peekTimer = null;
    // A running transition holds the peek (its key stays pending) until it ends (Story 10.20).
    if (!_disposed && _moving != null && _transition.isAnimating) {
      return;
    }
    _peekTimerKey = null;
    if (_disposed || key == null || _viewport.isPanning || _inputs.cards.hovered.value != key) {
      return;
    }
    _peekKey = shownPeekKey = key;
    notifyListeners();
  }

  void _openTip() {
    final ({String key, GraphCardHoverArea area})? tip = _tipPending;
    _tipTimer = null;
    _tipPending = null;
    if (_disposed || tip == null || _viewport.isPanning) {
      return;
    }
    _tip = tip;
    _tipHideTimer?.cancel();
    final Duration? hide = _tooltips.hide;
    _tipHideTimer = hide == null ? null : Timer(hide, _hideTip);
    notifyListeners();
  }

  /// The hide time is over: the open tip goes, and stays gone while the pointer rests on its area.
  void _hideTip() {
    _tipHideTimer = null;
    final ({String key, GraphCardHoverArea area})? tip = _tip;
    if (_disposed || tip == null) {
      return;
    }
    _tipSpent = tip;
    _tip = null;
    notifyListeners();
  }

  /// The run [key] is a member or the stack of, with the member a toggle keeps in place.
  ({int run, String anchor})? _runOfKey(String key) {
    final GraphLayout layout = _inputs.layout;
    final int? node = layout.indexOfKey(key);
    final int? run = node == null ? null : layout.runOf(node);
    return run == null ? null : (run: run, anchor: graphStackAnchorKey(layout, run));
  }

  /// A stack card asked to expand: its anchor member keeps the card's viewport rect, then the owner relays out.
  void _expandStack(String key) {
    final ValueChanged<String>? expand = _inputs.onExpandStack;
    final ({int run, String anchor})? run = _runOfKey(key);
    if (expand == null || run == null) {
      return;
    }
    _viewport.holdAnchor(run.anchor);
    expand(key);
  }

  /// A member's VoiceOver collapse action: as the bracket's button.
  void _collapseStackOf(String key) {
    final ({int run, String anchor})? run = _runOfKey(key);
    if (run != null && _inputs.layout.stackNodeOf(run.run) == null) {
      _collapseStack(run.run);
    }
  }

  /// A bracket's button: the stack takes the anchor member's viewport rect.
  void _collapseStack(int run) {
    final ValueChanged<String>? collapse = _inputs.onCollapseStack;
    if (collapse == null) {
      return;
    }
    final GraphLayout layout = _inputs.layout;
    _viewport.holdAnchor(graphStackAnchorKey(layout, run));
    _bracketRun.value = null;
    collapse(layout.keyOf(layout.runMembersOf(run).first));
  }

  /// The pointer left the hover strip of [run]'s bracket.
  void _leaveBracket(int run) {
    if (_bracketRun.value == run) {
      _bracketRun.value = null;
    }
  }

  /// The expanded run whose bracket is hot: a member hovered, or the bracket itself.
  int? _hotRun() {
    final String? hovered = _inputs.cards.hovered.value;
    final GraphLayout layout = _inputs.layout;
    final int? node = hovered == null ? null : layout.indexOfKey(hovered);
    final int? run = node == null ? null : layout.runOf(node);
    if (run != null && layout.stackNodeOf(run) == null) {
      return run;
    }
    return _bracketRun.value;
  }

  /// The brackets of the expanded runs (plane coordinates): 7 px wide at the leftmost member's x − 16, from the newest
  /// member's top + 6 to the oldest member's bottom − 6.
  List<(int, Rect)> _brackets(VerticalLayout rows, GraphMetrics metrics) {
    final GraphLayout layout = _inputs.layout;
    return <(int, Rect)>[
      for (var run = 0; run < layout.runCount; run++)
        if (layout.stackNodeOf(run) == null) (run, _bracketOf(layout.runMembersOf(run), rows, metrics)),
    ];
  }

  Rect _bracketOf(List<int> members, VerticalLayout rows, GraphMetrics metrics) {
    double left = double.infinity;
    for (final member in members) {
      left = math.min(left, metrics.x(_inputs.layout.colOf(member)));
    }
    return Rect.fromLTRB(
      left - 16,
      rows.top(members.last) + 6,
      left - 9,
      rows.top(members.first) + metrics.cardHeight - 6,
    );
  }

  void _paintBrackets(Canvas canvas, Offset origin, Rect visible, List<(int, Rect)> brackets, GraphTheme theme) {
    if (brackets.isEmpty) {
      return;
    }
    final int? hot = _hotRun();
    for (final (int run, Rect rect) in brackets) {
      if (!rect.inflate(2).overlaps(visible)) {
        continue;
      }
      final Rect r = rect.shift(origin);
      final double radius = math.min(7, r.height / 2);
      canvas.drawPath(
        Path()
          ..moveTo(r.right, r.top)
          ..arcToPoint(Offset(r.left, r.top + radius), radius: Radius.circular(radius), clockwise: false)
          ..lineTo(r.left, r.bottom - radius)
          ..arcToPoint(Offset(r.right, r.bottom), radius: Radius.circular(radius), clockwise: false),
        Paint()
          ..color = run == hot ? theme.cardBorderHover : theme.cardBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  /// A hover over the canvas: the gap target under it (never over a card, while a menu is open or a pan runs).
  void _hoverAt(Offset local) {
    final GraphGaps? gaps = _currentGaps;
    final GraphEdgePainter? edges = identical(_edges?.layout, _inputs.layout) ? _edges : null;
    if (gaps == null || edges == null || !_vertical.hasClients || !_horizontal.hasClients) {
      return;
    }
    final GraphCardController cards = _inputs.cards;
    final Offset plane = local - _planeShift;
    final int? gap = cards.hovered.value != null || cards.menuOpen.value != null || _viewport.isPanning
        ? null
        : gaps.gapAt(plane, edges);
    _setGapHover(gap, plane);
  }

  void _setGapHover(int? gap, Offset? plane) {
    if (_gapHover.value != gap) {
      _gapHover.value = gap;
      _gapTimer?.cancel();
      _gapTimer = null;
      if (gap != null && gap != _gapOpen) {
        _gapPendingPoint = plane;
        _gapTimer = Timer(_motion.delayStackList, () => _openGap(gap));
      }
    }
    if (gap != null && gap == _gapOpen) {
      _gapCloseTimer?.cancel();
      _gapCloseTimer = null;
    } else if (_gapOpen != null && !_inGapCallout) {
      _scheduleGapClose();
    }
  }

  void _openGap(int gap) {
    _gapTimer = null;
    final GraphGaps? gaps = _currentGaps;
    if (_disposed || gaps == null || gap >= gaps.gaps.length || _viewport.isPanning || _gapHover.value != gap) {
      return;
    }
    final GraphGap g = gaps.gaps[gap];
    _gapCloseTimer?.cancel();
    _gapCloseTimer = null;
    _gapOpen = gap;
    // A mark's point is its centre; a band's where the pointer rests.
    final Offset? at = _gapPendingPoint;
    _gapPoint = at == null || g.box.contains(at) ? g.point : at;
    final GraphShowChange? show = _inputs.showChange;
    _gapHidden = g.isStub && show != null ? graphGapHiddenParents(_inputs.layout, g, show) : null;
    notifyListeners();
  }

  void _scheduleGapClose() {
    _gapCloseTimer ??= Timer(const Duration(milliseconds: 180), () {
      _gapCloseTimer = null;
      if (!_disposed && !_inGapCallout && _gapHover.value != _gapOpen) {
        _closeGap();
      }
    });
  }

  /// Closes the callout and drops the pending one (a pan, a menu, a new layout).
  void _closeGap() {
    _gapTimer?.cancel();
    _gapCloseTimer?.cancel();
    _gapTimer = _gapCloseTimer = null;
    _inGapCallout = false;
    if (_gapHover.value != null) {
      _gapHover.value = null;
    }
    if (_gapOpen != null) {
      _gapOpen = null;
      _gapPoint = null;
      _gapHidden = null;
      notifyListeners();
    }
  }

  /// The pointer entered the gap callout: it stays open.
  void _enterGapCallout(PointerEnterEvent _) {
    _inGapCallout = true;
    _gapCloseTimer?.cancel();
    _gapCloseTimer = null;
  }

  /// The pointer left the gap callout: it closes unless the pointer went back to its gap.
  void _exitGapCallout(PointerExitEvent _) {
    _inGapCallout = false;
    if (_gapHover.value != _gapOpen) {
      _scheduleGapClose();
    }
  }

  void _showGap(GraphGap gap, ValueChanged<GraphGapTarget> show) {
    final GraphLayout layout = _inputs.layout;
    // Member keys, never a stack key: all() may fold a stack under another oldest member. An edge into a stack enters
    // its newest member.
    int entry(int node) => layout.isStackNode(node) ? layout.runMembersOf(layout.runOf(node)!).last : node;
    final int child = graphGapCommitNode(layout, gap.node);
    show(
      GraphGapTarget(
        child: layout.keyOf(child),
        commitId: layout.commitIdOf(child),
        targets: <String>[for (final int edge in gap.edges) layout.keyOf(entry(layout.parentOf(edge)))],
      ),
    );
  }

  /// Runs [transition] from its start; a running one ends at once (the viewport starts from its landed rects).
  void _startTransition(GraphTransition transition) {
    _moving = transition;
    final String? key = transition.born;
    _bornEdges = _bornEdgesOf(transition);
    // After the glide, so the reveal scrolls from where the cards landed.
    _bornReveal = key;
    _transition.forward(from: 0);
    if (transition.flash.isNotEmpty) {
      _flashKeys = transition.flash;
      _flash.forward(from: 0);
    }
    if (key != null && _motion.durFlip == Duration.zero) {
      // No glide: after the frame that lays the new layout out.
      SchedulerBinding.instance.addPostFrameCallback((_) => _revealBorn(transition));
    }
  }

  /// Reveals the born card of [transition] once, while it (or a continuation of it) still runs or just completed.
  void _revealBorn(GraphTransition transition) {
    final String? key = _bornReveal;
    if (_disposed || key == null || !transition.continues(_moving)) {
      return;
    }
    _bornReveal = null;
    if (_inputs.layout.placeOfKey(key) != null) {
      _viewport.reveal(key, alignment: GraphRevealAlignment.covered, animate: true);
    }
  }

  /// The transition's tick: the born reveal when the glide has landed.
  void _transitionTicked() {
    final GraphTransition? moving = _moving;
    if (moving != null &&
        _bornReveal != null &&
        _motion.durFlip > Duration.zero &&
        _transition.duration! * _transition.value >= _motion.durFlip) {
      _revealBorn(moving);
    }
  }

  void _transitionStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_disposed) {
      _moving = null;
      notifyListeners();
      _openWaitingPeek();
    }
  }

  /// A peek that waited for the transition opens now.
  void _openWaitingPeek() {
    if (_peekTimerKey != null && _peekTimer == null) {
      _openPeek();
    }
  }

  void _flashChanged() {
    final GraphFlash? flash = _inputs.flash?.value;
    if (flash == null || flash == _lastFlash) {
      return;
    }
    _lastFlash = flash;
    _flashKeys = flash.keys;
    notifyListeners();
    _flash.forward(from: 0);
  }

  void _flashStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_disposed) {
      _flashKeys = const <String>{};
      notifyListeners();
    }
  }

  /// The flash (DS components/graph/graph.css:83-85): a 2 px `--accent-live-line` ring plus a 6 px
  /// `--accent-live-ring` one, held for 35 % of `--dur-flash`, then fading out; the rings shrink with the fade, held
  /// at their size under reduce motion. A collapsed stack with a flashed member flashes as one card.
  void _paintFlash(Canvas canvas, Offset origin, Rect visible, VerticalLayout rows, GraphMetrics metrics, ZsColors c) {
    if (_flashKeys.isEmpty || !_flash.isAnimating) {
      return;
    }
    final double t = _flash.value;
    final double fade = t <= .35 ? 1 : 1 - _motion.easeState.transform((t - .35) / .65);
    final double size = _motion.motion == 0 ? 1 : fade;
    final GraphLayout layout = _inputs.layout;
    final painted = <int>{};
    for (final String key in _flashKeys) {
      final int? node = layout.placeOfKey(key);
      if (node == null || !painted.add(node) || layout.rowOf(node) < 0) {
        continue;
      }
      final card = Rect.fromLTWH(
        metrics.x(layout.colOf(node)),
        rows.top(node),
        metrics.cardWidth,
        metrics.cardHeight,
      );
      if (!card.inflate(8).overlaps(visible)) {
        continue;
      }
      final Rect r = card.shift(origin);
      final radius = Radius.circular(metrics.radius);
      final inner = RRect.fromRectAndRadius(r, radius);
      final double ring = 6 * size;
      final double line = 2 * size;
      final Color liveRing = c.accentLiveRing;
      final Color liveLine = c.accentLiveLine;
      canvas
        ..drawDRRect(
          RRect.fromRectAndRadius(r.inflate(ring), Radius.circular(metrics.radius + ring)),
          inner,
          Paint()..color = liveRing.withValues(alpha: liveRing.a * fade),
        )
        ..drawDRRect(
          RRect.fromRectAndRadius(r.inflate(line), Radius.circular(metrics.radius + line)),
          inner,
          Paint()..color = liveLine.withValues(alpha: liveLine.a * fade),
        );
    }
  }

  /// A canvas pan: no peek, no tooltip, no gap callout.
  void _userPanned(double amount) {
    _closeGap();
    _peekTimer?.cancel();
    _tipTimer?.cancel();
    _peekTimer = _tipTimer = null;
    _peekTimerKey = null;
    _tipPending = null;
    if (_peekKey != null || _tip != null) {
      _peekKey = null;
      _tip = null;
      notifyListeners();
    }
    _inputs.onUserScroll?.call(amount);
  }

  void _userSelected() {
    final String? key = _inputs.cards.selected.value;
    if (key != null) {
      _viewport.reveal(key, alignment: GraphRevealAlignment.covered, animate: true);
    }
  }

  void _focusedChanged() {
    final String? key = _inputs.cards.focused.value;
    // Only keyboard focus scrolls; a click that gives the graph focus must not jump to an old selection.
    if (key != null && FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      _viewport.reveal(key, alignment: GraphRevealAlignment.minimal, animate: true);
    }
  }

  void _pulseChanged() {
    final GraphPulse? pulse = _inputs.pulse?.value;
    if (pulse == null || pulse == _lastPulse) {
      return;
    }
    _lastPulse = pulse;
    _pulseKey = pulse.key;
    notifyListeners();
    _pulse.forward(from: 0);
  }

  void _pulseStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_disposed) {
      _pulseKey = null;
      notifyListeners();
    }
  }

  void _measureDirection() {
    final ValueChanged<GraphDirection?>? report = _inputs.onWorkingCopyDirection;
    if (report == null || _disposed) {
      return;
    }
    final GraphLayout layout = _inputs.layout;
    final int? at = layout.workingCopyIndex;
    final Rect? card = at == null ? null : _viewport.cardRectOf(layout.keyOf(at));
    final Rect? area = _viewport.unobscured?.deflate(8);
    final GraphDirection? direction = card != null && area != null && !card.overlaps(area)
        ? _directionOf(card, area)
        : null;
    // The first measurement always goes out: a new canvas must not leave the last one's direction standing.
    if (direction != _direction || !_directionReported) {
      _direction = direction;
      _directionReported = true;
      report(direction);
    }
  }

  void _paintPulse(Canvas canvas, Offset origin, VerticalLayout rows, GraphMetrics metrics, Color accent) {
    final String? key = _pulseKey;
    final GraphLayout layout = _inputs.layout;
    final int? node = key == null ? null : layout.placeOfKey(key);
    if (node == null || !_pulse.isAnimating) {
      return;
    }
    final Rect card = Rect.fromLTWH(
      metrics.x(layout.colOf(node)),
      rows.top(node),
      metrics.cardWidth,
      metrics.cardHeight,
    ).shift(origin);
    final double eased = Curves.easeOut.transform((_pulse.value * 3) % 1);
    final double spread = 2 + 20 * eased * _motion.motion;
    canvas.drawDRRect(
      RRect.fromRectAndRadius(card.inflate(spread), Radius.circular(metrics.radius + spread)),
      RRect.fromRectAndRadius(card, Radius.circular(metrics.radius)),
      Paint()..color = accent.withValues(alpha: accent.a * .8 * (1 - eased)),
    );
  }

  // A viewport resize changes the window without changing an offset.
  bool _onMetrics(ScrollMetricsNotification notification) {
    _scheduleContent();
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    final Axis axis = notification.metrics.axis;
    if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) {
        _dragged.add(axis);
      } else if (_dragged.contains(axis)) {
        _inputs.onUserScroll?.call((notification.scrollDelta ?? 0).abs());
      }
    } else if (notification is ScrollEndNotification) {
      _dragged.remove(axis);
    }
    return false;
  }

  // A tear-off of this controller's method is equal across builds, so the delegate rebuilds no card.
  Widget _card(BuildContext context, int node) => _CanvasCard(controller: this, node: node);

  /// The rows, built once per layout and remapped once per metrics change.
  VerticalLayout _rowsFor(GraphMetrics metrics) {
    final VerticalLayout? rows = _rows;
    if (rows != null && rows.layout == _inputs.layout) {
      return rows.metrics == metrics ? rows : _rows = rows.withMetrics(metrics);
    }
    // The end stub under the oldest row needs room (Story 10.19).
    return _rows = UniformRows(_inputs.layout, metrics, bottomExtra: graphGapsBottomExtraOf(_inputs.layout));
  }

  /// The day-axis painter, recreated (the old one disposed) when the rows, the theme, the strings or the local day
  /// change.
  GraphDayAxisPainter _axisFor(VerticalLayout rows, GraphTheme theme, ZsColors colors, AppLocalizations strings) {
    final int nowMs = _inputs.cards.now.value;
    final int day = _dayOf(nowMs);
    final GraphDayAxisPainter? axis = _axis;
    if (axis != null &&
        identical(_axisRows, rows) &&
        axis.theme == theme &&
        axis.colors == colors &&
        identical(axis.strings, strings) &&
        _axisDay == day) {
      return axis;
    }
    axis?.dispose();
    _axisRows = rows;
    _axisDay = day;
    return _axis = GraphDayAxisPainter(
      axis: GraphDayAxis.of(_inputs.layout, rows),
      theme: theme,
      colors: colors,
      strings: strings,
      nowMs: nowMs,
      utcOffsetMinutes: _inputs.layout.utcOffsetMinutes,
    );
  }

  /// The edge painter of the current layout, metrics and theme (recreated when one changes), or null while its
  /// geometry is being routed; with it the gaps placed on that geometry (Story 10.19, once per geometry and
  /// clearance), whose cuts the painter breaks its dashed lines with.
  GraphEdgePainter? _edgesFor(GraphMetrics metrics, GraphTheme theme, VerticalLayout rows) {
    final RouteGeometry? geometry = _routes.geometryFor(_inputs.layout, metrics);
    if (geometry == null) {
      return null;
    }
    GraphGaps? gaps = _gaps;
    if (gaps == null || !identical(gaps.geometry, geometry) || gaps.clearance != theme.gapClearance) {
      gaps = _gaps = GraphGaps.compute(
        layout: _inputs.layout,
        geometry: geometry,
        rows: rows,
        clearance: theme.gapClearance,
      );
    }
    final GraphEdgePainter? edges = _edges;
    if (edges != null &&
        identical(edges.geometry, geometry) &&
        edges.theme == theme &&
        identical(edges.gapCuts, gaps.cuts)) {
      return edges;
    }
    return _edges = GraphEdgePainter(layout: _inputs.layout, geometry: geometry, theme: theme, gapCuts: gaps.cuts);
  }
}

/// Where [card], wholly outside [area], lies: above, below, left or right of it.
GraphDirection _directionOf(Rect card, Rect area) => card.bottom <= area.top
    ? GraphDirection.up
    : card.top >= area.bottom
    ? GraphDirection.down
    : card.right <= area.left
    ? GraphDirection.left
    : GraphDirection.right;

/// The canvas as its state built it: the viewport with its paint hooks, the gap targets' hover, the brackets, the
/// peek and tooltip, the gap callout and the drop menu.
class _Canvas extends StatelessWidget {
  const _Canvas({
    required this.controller,
    required this.pendingKeys,
    required this.anchorHint,
    required this.onShowGap,
  });

  final _CanvasController controller;

  /// The cards of a running action, painted at `--disabled-opacity`.
  final Set<String> pendingKeys;

  /// The anchor of a running action's reload; null anchors on the selection.
  final String? anchorHint;

  /// A gap callout's "Show in `all()`"; null disables it.
  final ValueChanged<GraphGapTarget>? onShowGap;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    final _CanvasInputs inputs = c._inputs;
    // The card heights and gaps follow the density (Story 11.20).
    final metrics = GraphMetrics.fromOptions(inputs.options, tokens: ZsMetrics.of(context));
    final VerticalLayout rows = c._rowsFor(metrics);
    final GraphTheme theme = GraphTheme.of(context);
    final GraphDayAxisPainter axis = c._axisFor(rows, theme, ZsColors.of(context), context.l10n);
    final GraphEdgePainter? edges = c._edgesFor(metrics, theme, rows);
    final List<(int, Rect)> brackets = c._brackets(rows, metrics);
    c._scheduleAfterLayout(rows, metrics);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _CanvasViewportLayer(
          controller: c,
          metrics: metrics,
          rows: rows,
          axis: axis,
          edges: edges,
          brackets: brackets,
          pendingKeys: pendingKeys,
          anchorHint: anchorHint,
        ),
        _GapTargets(controller: c),
        if (brackets.isNotEmpty)
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[c._vertical, c._horizontal, inputs.cards.hovered, c._bracketRun]),
            builder: (context, _) => _BracketLayer(controller: c, brackets: brackets),
          ),
        if (c.shownPeekKey != null || c._tip != null)
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable?>[c._vertical, c._horizontal, inputs.content]),
            builder: (context, _) => _PeekTipStack(controller: c),
          ),
        if (c._gapOpen != null)
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable?>[c._vertical, c._horizontal, inputs.content]),
            builder: (context, _) => _GapLayer(controller: c, onShowGap: onShowGap),
          ),
        if (inputs.drag case final GraphDrag drag when drag.menuOpen)
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[c._vertical, c._horizontal, drag]),
            builder: (context, _) => _DropMenuLayer(controller: c, drag: drag),
          ),
      ],
    );
  }
}

/// The viewport under its scroll listeners, rebuilt (no card with it) when the card controller or the animations
/// tick. The pending and dragged cards' looks are taken once per canvas build.
class _CanvasViewportLayer extends StatelessWidget {
  const _CanvasViewportLayer({
    required this.controller,
    required this.metrics,
    required this.rows,
    required this.axis,
    required this.edges,
    required this.brackets,
    required this.pendingKeys,
    required this.anchorHint,
  });

  /// What rebuilds the viewport: the card controller's selection, hover and menu, and the canvas's animations.
  static Listenable _ticks(_CanvasController c) {
    final GraphCardController cards = c._inputs.cards;
    return Listenable.merge(<Listenable>[
      cards.selected,
      cards.hovered,
      cards.menuOpen,
      c._dim,
      c._pulse,
      c._flash,
      c._bracketRun,
      c._gapHover,
      c._transition,
    ]);
  }

  final _CanvasController controller;
  final GraphMetrics metrics;
  final VerticalLayout rows;
  final GraphDayAxisPainter axis;
  final GraphEdgePainter? edges;
  final List<(int, Rect)> brackets;
  final Set<String> pendingKeys;
  final String? anchorHint;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    final _CanvasInputs inputs = c._inputs;
    final GraphLayout layout = inputs.layout;
    final GraphTheme theme = GraphTheme.of(context);
    final ZsColors colors = ZsColors.of(context);
    final elided = '~ ${context.l10n.gapElided}'; // l10n-ignore: jj's end-of-history mark
    final double disabledOpacity = ZsMetrics.of(context).disabledOpacity;
    final pending = <int>{
      // A pending folded member gives its stack card the pending look.
      for (final String key in pendingKeys) ?layout.placeOfKey(key),
    };
    // The dragged card paints at .35; it and the target stay laid out (pinned). The card a diff drag comes from stays
    // at full opacity (its border shows the "from" state).
    final GraphDrag? drag = inputs.drag;
    final bool dragging = drag != null && drag.active;
    final GraphDragPayload? dragged = dragging ? drag.payload : null;
    final String? dragSource = dragged?.key;
    final int? sourceNode = dragged is GraphChangeDrag ? layout.placeOfKey(dragged.key) : null;
    final String? dragTarget = dragging ? drag.target : null;
    final GraphGaps? gaps = edges == null ? null : c._gaps;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: c._onMetrics,
      child: NotificationListener<ScrollNotification>(
        onNotification: c._onScroll,
        child: ListenableBuilder(
          listenable: _ticks(c),
          builder: (context, _) => _CanvasViewport(
            controller: c,
            metrics: metrics,
            rows: rows,
            theme: theme,
            colors: colors,
            axis: axis,
            edges: edges,
            gaps: gaps,
            elided: elided,
            brackets: brackets,
            pending: pending,
            disabledOpacity: disabledOpacity,
            dragSource: dragSource,
            sourceNode: sourceNode,
            dragTarget: dragTarget,
            anchorHint: anchorHint,
          ),
        ),
      ),
    );
  }
}

/// The viewport of one tick: the selection, hover, dim, pulse, flash and transition as they stand, with the paint
/// hooks of this tick.
class _CanvasViewport extends StatelessWidget {
  const _CanvasViewport({
    required this.controller,
    required this.metrics,
    required this.rows,
    required this.theme,
    required this.colors,
    required this.axis,
    required this.edges,
    required this.gaps,
    required this.elided,
    required this.brackets,
    required this.pending,
    required this.disabledOpacity,
    required this.dragSource,
    required this.sourceNode,
    required this.dragTarget,
    required this.anchorHint,
  });

  /// This tick's paint hooks: the edge highlight of [hoveredKey] toward [focus] at [dim], and the edge layer and the
  /// born edges of a transition [elapsed] this far.
  static _CanvasPaint _paintOf(
    _CanvasViewport v, {
    required String? hoveredKey,
    required Uint8List? focus,
    required double dim,
    required Duration? elapsed,
  }) {
    final _CanvasController c = v.controller;
    final _CanvasInputs inputs = c._inputs;
    final ZsMotion motion = c._motion;
    final Curve easeState = motion.easeState;
    final double ms = (elapsed?.inMicroseconds ?? 0) / 1000;
    // The edge layer: hidden while the cards glide, then fading back.
    final double layer = elapsed == null
        ? 1
        : elapsed < motion.durFlip
        ? 0
        : easeState.transform(clampDouble((ms - motion.durFlip.inMilliseconds) / motion.durSlide.inMilliseconds, 0, 1));
    // The born card's edges draw in on their own, except under reduce motion.
    final Set<int>? born = elapsed == null || motion.durFlip == Duration.zero || c._bornEdges.isEmpty
        ? null
        : c._bornEdges;
    final double drawn = born == null
        ? 1
        : easeState.transform(
            clampDouble((ms - graphBornEdgeDelay.inMilliseconds) / graphBornEdgeDraw.inMilliseconds, 0, 1),
          );
    return _CanvasPaint(
      controller: c,
      edges: v.edges,
      gaps: v.gaps,
      elided: v.elided,
      highlight: GraphEdgeHighlight(
        hoveredNode: hoveredKey == null ? null : inputs.layout.indexOfKey(hoveredKey),
        focus: focus,
        dim: dim,
      ),
      layer: layer,
      born: born,
      drawn: drawn,
      brackets: v.brackets,
      theme: v.theme,
      rows: v.rows,
      metrics: v.metrics,
      colors: v.colors,
      axis: v.axis,
      leftInset: inputs.insets.left,
      accent: v.colors.accent,
    );
  }

  final _CanvasController controller;
  final GraphMetrics metrics;
  final VerticalLayout rows;
  final GraphTheme theme;
  final ZsColors colors;
  final GraphDayAxisPainter axis;
  final GraphEdgePainter? edges;
  final GraphGaps? gaps;
  final String elided;
  final List<(int, Rect)> brackets;
  final Set<int> pending;
  final double disabledOpacity;
  final String? dragSource;
  final int? sourceNode;
  final String? dragTarget;
  final String? anchorHint;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    final _CanvasInputs inputs = c._inputs;
    final GraphCardController cards = inputs.cards;
    final String? menu = cards.menuOpen.value;
    final String? hoveredKey = cards.hovered.value;
    // A set of another layout (a reload during the fade) is dropped.
    final Uint8List? focus = identical(c._focusLayout, inputs.layout) ? c._focus : null;
    final double dim = c._dim.value;
    final Duration? elapsed = c._transitionElapsed;
    final _CanvasPaint paint = _paintOf(this, hoveredKey: hoveredKey, focus: focus, dim: dim, elapsed: elapsed);
    final String? selectedKey = cards.selected.value;
    return GraphViewport(
      layout: inputs.layout,
      metrics: metrics,
      verticalLayout: rows,
      cardBuilder: c._card,
      verticalController: c._vertical,
      horizontalController: c._horizontal,
      controller: c._viewport,
      insets: inputs.insets,
      selectedKey: selectedKey,
      hoveredKey: hoveredKey,
      pinnedKeys: <String>{?menu, ?c._peekKey, ?c._pulseKey, ?dragSource, ?dragTarget},
      opacityOf: _opacityOf(
        focus: focus,
        dim: dim,
        pending: pending,
        sourceNode: sourceNode,
        disabledOpacity: disabledOpacity,
      ),
      anchorKey: anchorHint ?? selectedKey,
      reveal: inputs.reveal,
      onUserPan: c._userPanned,
      paintBackground: axis.paintGuides,
      // The gap marks after the edges, the brackets after them, never dimmed; the flash last —
      // under the cards, like the DS's box-shadow, so it never crosses a card's legend pill.
      paintEdges: edges == null && brackets.isEmpty && c._flashKeys.isEmpty ? null : paint.paintEdges,
      transition: elapsed == null ? null : c._moving,
      transitionElapsed: elapsed ?? Duration.zero,
      paintOverlay: paint.paintOverlay,
    );
  }
}

/// The cards' opacity: a drag's [sourceNode], the [pending] cards and the dim away from the hovered card's [focus] set;
/// null while every card is opaque.
GraphNodeOpacity? _opacityOf({
  required Uint8List? focus,
  required double dim,
  required Set<int> pending,
  required int? sourceNode,
  required double disabledOpacity,
}) => (focus == null || dim == 0) && pending.isEmpty && sourceNode == null
    ? null
    : (node) =>
          (node == sourceNode ? graphDragSourceOpacity : 1) *
          (pending.contains(node) ? disabledOpacity : 1) *
          (focus == null || focus[node] != 0 ? 1 : 1 - .6 * dim);

/// The gap targets: a translucent sibling above the viewport that only hovers — it hits nothing, so a
/// press on a band still pans and the cards keep their own hover.
class _GapTargets extends StatelessWidget {
  const _GapTargets({required this.controller});

  final _CanvasController controller;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: MouseRegion(
      opaque: false,
      hitTestBehavior: HitTestBehavior.translucent,
      onHover: (event) => controller._hoverAt(event.localPosition),
      onExit: (_) => controller._setGapHover(null, null),
    ),
  );
}

/// The shown peek, fading out once it closes, and the tooltip.
class _PeekTipStack extends StatelessWidget {
  const _PeekTipStack({required this.controller});

  final _CanvasController controller;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (c.shownPeekKey case final String key)
          ZsPresence(
            key: ValueKey<String>(key),
            open: c._peekKey != null,
            exit: c._motion.durExitLg,
            builder: (context, closing) => _PeekLayer(controller: c, cardKey: key, closing: closing),
          ),
        if (c._tip case final tip?) _TipLayer(controller: c, cardKey: tip.key, hover: tip.area),
      ],
    );
  }
}

/// The viewport's paint hooks of one build. A new instance per build hands the viewport new hooks, so it repaints
/// with this build's values.
class _CanvasPaint {
  _CanvasPaint({
    required this.controller,
    required this.edges,
    required this.gaps,
    required this.elided,
    required this.highlight,
    required this.layer,
    required this.born,
    required this.drawn,
    required this.brackets,
    required this.theme,
    required this.rows,
    required this.metrics,
    required this.colors,
    required this.axis,
    required this.leftInset,
    required this.accent,
  });

  final _CanvasController controller;
  final GraphEdgePainter? edges;
  final GraphGaps? gaps;
  final String elided;
  final GraphEdgeHighlight highlight;

  /// The edge layer's opacity.
  final double layer;

  /// The born card's edges, drawn in on their own; null draws them with the layer.
  final Set<int>? born;

  /// How far [born] is drawn in.
  final double drawn;
  final List<(int, Rect)> brackets;
  final GraphTheme theme;
  final VerticalLayout rows;
  final GraphMetrics metrics;
  final ZsColors colors;
  final GraphDayAxisPainter axis;
  final double leftInset;
  final Color accent;

  /// The edges, the gap marks and the brackets in the edge layer, the born card's edges, then the flash.
  void paintEdges(PaintingContext context, Offset origin, Rect visible) {
    if (layer >= 1) {
      _paintLayer(context, origin, visible);
    } else if (layer > 0) {
      context.pushOpacity(
        Offset.zero,
        Color.getAlphaFromOpacity(layer),
        (context, _) => _paintLayer(context, origin, visible),
      );
    }
    if (born != null && drawn > 0) {
      edges?.paint(context, origin, visible, highlight: highlight, only: born, drawn: drawn);
    }
    controller._paintFlash(context.canvas, origin, visible, rows, metrics, colors);
  }

  /// The day axis's labels, then the pulse.
  void paintOverlay(PaintingContext context, Offset origin, Rect visible) {
    axis.paintLabels(context, origin, visible, leftInset: leftInset);
    controller._paintPulse(context.canvas, origin, rows, metrics, accent);
  }

  void _paintLayer(PaintingContext context, Offset origin, Rect visible) {
    final GraphEdgePainter? edges = this.edges;
    edges?.paint(context, origin, visible, highlight: highlight, except: born);
    if (edges != null) {
      gaps?.paint(
        context.canvas,
        origin,
        visible,
        edges: edges,
        label: elided,
        highlight: highlight,
        hovered: controller._gapHover.value,
      );
    }
    controller._paintBrackets(context.canvas, origin, visible, brackets, theme);
  }
}

/// One card of the viewport: a stack card or a commit card, fading in when it enters with an expand.
class _CanvasCard extends StatelessWidget {
  const _CanvasCard({required this.controller, required this.node});

  final _CanvasController controller;
  final int node;

  @override
  Widget build(BuildContext context) {
    final _CanvasInputs inputs = controller._inputs;
    final GraphLayout layout = inputs.layout;
    final Widget card = layout.isStackNode(node)
        ? GraphStackCard(layout: layout, node: node, controller: inputs.cards, content: inputs.content)
        : GraphCard(layout: layout, node: node, controller: inputs.cards, content: inputs.content);
    return controller._enterKeys.contains(layout.keyOf(node))
        ? _Entering(animation: controller._enter, motion: controller._motion, child: card)
        : card;
  }
}

/// The brackets' hover strips (translucent: a press there still pans) and the hot run's collapse button (opaque).
class _BracketLayer extends StatelessWidget {
  const _BracketLayer({required this.controller, required this.brackets});

  final _CanvasController controller;
  final List<(int, Rect)> brackets;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    // A position has clients before its viewport's first layout; it has no dimension or pixels until then.
    if (!_laidOut(c._vertical) || !_laidOut(c._horizontal)) {
      return const SizedBox.shrink();
    }
    final _CanvasInputs inputs = c._inputs;
    final ScrollController horizontal = c._horizontal;
    final ScrollController vertical = c._vertical;
    final ValueNotifier<int?> bracketRun = c._bracketRun;
    final Offset shift = inputs.insets.topLeft - Offset(horizontal.offset, vertical.offset);
    final size = Size(horizontal.position.viewportDimension, vertical.position.viewportDimension);
    final Rect view = Offset.zero & size;
    final int? hot = c._hotRun();
    final GraphLayout layout = inputs.layout;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (final (int run, Rect rect) in brackets)
          if (Rect.fromLTRB(rect.left - 12, rect.top, rect.right + 8, rect.bottom).shift(shift) case final strip
              when strip.overlaps(view)) ...<Widget>[
            Positioned.fromRect(
              rect: strip,
              child: MouseRegion(
                opaque: false,
                hitTestBehavior: HitTestBehavior.translucent,
                onEnter: (_) => bracketRun.value = run,
                onExit: (_) => c._leaveBracket(run),
              ),
            ),
            if (run == hot && inputs.onCollapseStack != null)
              if (layout.runMembersOf(run) case final List<int> members)
                Positioned(
                  left: strip.left + 12 - 10,
                  // Centred on the strip's visible part: a run taller than the view keeps its button reachable.
                  top: strip.intersect(view).center.dy - 10,
                  width: 20,
                  height: 20,
                  child: _CollapseButton(
                    key: ValueKey<String>('graph-stack-collapse-${layout.keyOf(members.first)}'),
                    count: members.length,
                    onEnter: () => bracketRun.value = run,
                    onPressed: () => c._collapseStack(run),
                  ),
                ),
          ],
      ],
    );
  }
}

/// The open gap callout over its target point, re-placed on every scroll frame.
class _GapLayer extends StatelessWidget {
  const _GapLayer({required this.controller, required this.onShowGap});

  final _CanvasController controller;

  /// "Show in `all()`"; null disables it.
  final ValueChanged<GraphGapTarget>? onShowGap;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    final int? open = c._gapOpen;
    final GraphGaps? gaps = c._currentGaps;
    final Offset? point = c._gapPoint;
    final Rect? area = c._viewport.unobscured;
    if (open == null || gaps == null || point == null || area == null || open >= gaps.gaps.length) {
      return const SizedBox.shrink();
    }
    final GraphGap gap = gaps.gaps[open];
    final ValueChanged<GraphGapTarget>? show = onShowGap;
    final _CanvasInputs inputs = c._inputs;
    return CustomSingleChildLayout(
      delegate: _GapCalloutLayout(point: point + c._planeShift, area: area),
      child: MouseRegion(
        onEnter: c._enterGapCallout,
        onExit: c._exitGapCallout,
        child: _GapFade(
          key: ValueKey<int>(open),
          child: GraphGapCallout(
            layout: inputs.layout,
            gap: gap,
            content: inputs.content,
            hidden: c._gapHidden,
            onShow: show == null ? null : () => c._showGap(gap, show),
          ),
        ),
      ),
    );
  }
}

/// The drop menu over its target, re-placed on every scroll frame (it scrolls with its card).
class _DropMenuLayer extends StatelessWidget {
  const _DropMenuLayer({required this.controller, required this.drag});

  final _CanvasController controller;
  final GraphDrag drag;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    final String? target = drag.target;
    final List<GraphDropRow>? rows = drag.rows;
    final GraphViewportController viewport = c._viewport;
    final Rect? card = target == null ? null : viewport.cardRectOf(target);
    final Rect? area = viewport.unobscured;
    if (!drag.menuOpen || rows == null || rows.isEmpty || card == null || area == null) {
      c._menuRect = null;
      return const SizedBox.shrink();
    }
    final Size size = graphDropMenuGeometry(rows, above: false, rowStep: ZsMetrics.of(context).rowStep).size;
    final (:Offset topLeft, :bool above) = graphDropMenuPlacement(card, size, area);
    c
      .._menuRect = topLeft & size
      .._menuAbove = above;
    final Widget menu = GraphDropMenu(
      key: ValueKey<String>('graph-drop-menu-$target'),
      rows: rows,
      highlight: drag.highlight,
      above: above,
    );
    return Positioned(
      left: topLeft.dx,
      top: topLeft.dy,
      child: IgnorePointer(child: menu),
    );
  }
}

/// The peek of [cardKey] beside its card, or a stack's member list.
class _PeekLayer extends StatelessWidget {
  const _PeekLayer({required this.controller, required this.cardKey, required this.closing});

  final _CanvasController controller;
  final String cardKey;
  final bool closing;

  @override
  Widget build(BuildContext context) {
    final _CanvasController c = controller;
    final _CanvasInputs inputs = c._inputs;
    final GraphLayout layout = inputs.layout;
    final GraphViewportController viewport = c._viewport;
    final int? node = layout.indexOfKey(cardKey);
    final Rect? card = viewport.cardRectOf(cardKey);
    final Rect? area = viewport.unobscured;
    if (node == null || card == null || area == null) {
      return const SizedBox.shrink();
    }
    final GraphCardController cards = inputs.cards;
    if (layout.isStackNode(node)) {
      return GraphStackPopover(
        layout: layout,
        node: node,
        card: card,
        area: area,
        controller: cards,
        closing: closing,
        content: inputs.content,
      );
    }
    // Not announced (DS PeekCard.prompt.md:14): VoiceOver gets the facts from the card and the inspector.
    return ExcludeSemantics(
      // Clips a peek parked past the corner when no side fits.
      child: ClipRect(
        child: CustomSingleChildLayout(
          delegate: _PeekLayout(card: card, area: area),
          child: IgnorePointer(
            ignoring: closing,
            child: MouseRegion(
              onEnter: (_) => cards.holdHover(),
              onExit: (_) => cards.leave(cardKey),
              child: _PeekMotion(
                closing: closing,
                // The drift on leaving points back at the card.
                drift: card.right + 8 + graphPeekWidth > area.right ? 4 : -4,
                // Its ids are for the pointer alone: the peek opens on the pointer only.
                child: ExcludeFocus(
                  child: GraphPeek(
                    data: GraphCardData.of(layout, node, content: inputs.content),
                    nowMs: cards.now.value,
                    operationId: layout.operationId,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The tooltip of an affordance of [cardKey]'s card.
class _TipLayer extends StatelessWidget {
  const _TipLayer({required this.controller, required this.cardKey, required this.hover});

  final _CanvasController controller;
  final String cardKey;
  final GraphCardHoverArea hover;

  @override
  Widget build(BuildContext context) {
    final GraphViewportController viewport = controller._viewport;
    final Rect? card = viewport.cardRectOf(cardKey);
    final Rect? area = viewport.unobscured;
    if (card == null || area == null) {
      return const SizedBox.shrink();
    }
    final Rect target = hover.rect.shift(card.topLeft);
    return IgnorePointer(
      // Clips a tooltip parked past the corner when neither side fits.
      child: ClipRect(
        child: CustomSingleChildLayout(
          delegate: _TipLayout(target: target, area: area),
          // A new affordance's tooltip is a new bubble with its own fade-in.
          child: _TipBubble(
            key: ValueKey<(String, GraphCardHoverPart)>((cardKey, hover.part)),
            message: hover.tooltip!,
          ),
        ),
      ),
    );
  }
}

class _PeekLayout extends SingleChildLayoutDelegate {
  _PeekLayout({required this.card, required this.area});

  final Rect card;
  final Rect area;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  // No side fits: past the layout's corner, where the ClipRect around it hides it and nothing hit-tests it.
  Offset getPositionForChild(Size size, Size childSize) =>
      graphPeekPosition(card, childSize, area) ?? Offset(size.width, size.height);

  @override
  bool shouldRelayout(_PeekLayout oldDelegate) => card != oldDelegate.card || area != oldDelegate.area;
}

class _TipLayout extends SingleChildLayoutDelegate {
  _TipLayout({required this.target, required this.area});

  final Rect target;
  final Rect area;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  // Neither side fits: past the corner, as [_PeekLayout] does.
  Offset getPositionForChild(Size size, Size childSize) =>
      graphTooltipPosition(target, childSize, area) ?? Offset(size.width, size.height);

  @override
  bool shouldRelayout(_TipLayout oldDelegate) => target != oldDelegate.target || area != oldDelegate.area;
}

class _GapCalloutLayout extends SingleChildLayoutDelegate {
  _GapCalloutLayout({required this.point, required this.area});

  final Offset point;
  final Rect area;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => graphGapCalloutPosition(point, childSize, area);

  @override
  bool shouldRelayout(_GapCalloutLayout oldDelegate) => point != oldDelegate.point || area != oldDelegate.area;
}

/// The gap callout's entrance: a fade on `--dur-pop` (design/graph.css:315 `ggap-in`).
// WHY: Flutter needs a State for the fade's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _GapFade extends StatefulWidget {
  const _GapFade({required this.child, super.key});

  final Widget child;

  @override
  State<_GapFade> createState() => _GapFadeState();
}

class _GapFadeState extends State<_GapFade> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = ZsMotion.of(context).durPop;
    if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _controller, child: widget.child);
}

/// The peek's motion (DS PeekCard.prompt.md:14; decisions 16.4, 16.40): it fades in on `--dur-hover`; it leaves with a
/// fade and a [drift] × `--motion` on `--dur-exit-lg` / `--ease-exit`.
// WHY: Flutter needs a State for the peek's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _PeekMotion extends StatefulWidget {
  const _PeekMotion({required this.closing, required this.drift, required this.child});

  final bool closing;
  final double drift;
  final Widget child;

  @override
  State<_PeekMotion> createState() => _PeekMotionState();
}

class _PeekMotionState extends State<_PeekMotion> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _controller
      ..duration = motion.durHover
      ..reverseDuration = motion.durExitLg;
    if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(_PeekMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing != oldWidget.closing) {
      if (widget.closing) {
        _controller.reverse();
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double v = _controller.value;
        final double opacity = widget.closing ? motion.easeExit.flipped.transform(v) : motion.easeState.transform(v);
        return Transform.translate(
          offset: Offset(widget.closing ? widget.drift * motion.motion * (1 - v) : 0, 0),
          child: Opacity(opacity: opacity.clamp(0, 1), child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// An affordance's tooltip bubble, faded in on `--dur-hover`.
// WHY: Flutter needs a State for the bubble's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _TipBubble extends StatefulWidget {
  const _TipBubble({required this.message, super.key});

  final String message;

  @override
  State<_TipBubble> createState() => _TipBubbleState();
}

class _TipBubbleState extends State<_TipBubble> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _controller.duration = motion.durHover;
    if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ZsTooltipBubble(
    animation: _controller,
    message: widget.message,
    placement: ZsTooltipPlacement.above,
  );
}

/// An expand's entering card (Story 10.17): opacity 0 → 1 on `--dur-slide`, a 6 px rise and scale .98 → 1, all on
/// `--ease-glide`, the distances × `--motion` — paint-only, on the canvas's one ticker.
class _Entering extends StatelessWidget {
  const _Entering({required this.animation, required this.motion, required this.child});

  final Animation<double> animation;
  final ZsMotion motion;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final double rest = 1 - motion.easeGlide.transform(animation.value);
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.translationValues(0, 6 * motion.motion * rest, 0)
          ..scaleByDouble(1 - .02 * motion.motion * rest, 1 - .02 * motion.motion * rest, 1, 1),
        child: Opacity(opacity: 1 - rest, child: child),
      );
    },
    child: child,
  );
}

/// An expanded run's collapse button (Story 10.17): a 20 px circle with the `stack-collapse` glyph on the bracket's
/// left edge, in the card affordances' look; opaque, so a press on it never pans. [onEnter] hears the pointer enter
/// before the button's own hover.
class _CollapseButton extends StatelessWidget {
  const _CollapseButton({required this.count, required this.onEnter, required this.onPressed, super.key});

  final int count;
  final VoidCallback onEnter;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final GraphTheme t = GraphTheme.of(context);
    final String label = context.l10n.stackCollapseTooltip(count);
    return ZsTooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        onTap: onPressed,
        child: MouseRegion(
          onEnter: (_) => onEnter(),
          child: ZsHoverPressBuilder(
            builder: (context, {required hovered, required pressed}) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPressed,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hovered ? t.cardFillHover : t.cardFill,
                  border: Border.all(color: hovered ? t.cardBorderHover : t.cardBorder),
                ),
                child: Center(
                  child: ZanshinIcon(
                    ZI.stackCollapse,
                    size: ZsIconSize.sm,
                    color: hovered ? t.cardText : t.cardTextFaint,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
