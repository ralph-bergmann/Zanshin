// SPDX-License-Identifier: MIT

import 'package:flutter/rendering.dart' show ViewportOffset;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import 'graph_child_delegate.dart';
import 'graph_layout.dart';
import 'graph_metrics.dart';
import 'render_graph_viewport.dart';
import 'vertical_layout.dart';

export 'graph_child_delegate.dart' show GraphCardBuilder, GraphChildDelegate;
export 'render_graph_viewport.dart'
    show
        GraphNodeOpacity,
        GraphPaintHook,
        GraphReveal,
        GraphRevealAlignment,
        GraphTransition,
        GraphViewportController,
        RenderGraphViewport,
        graphArrivalDelay,
        graphArrivalFade,
        graphBirthOpaque,
        graphBirthScale,
        graphCardOverhang;

/// The commit graph's two-axis virtualized viewport (Story 10.1): cards at positions from the data, several per row,
/// extents exact before any card is built, only the cards around the viewport mounted.
///
/// Scrolling: trackpad and touch drags through the framework (`DiagonalDragBehavior.weightedEvent`), a wheel event
/// with dx and dy on both axes, a primary-mouse drag on empty canvas pans both axes 1:1. No scrollbars (the minimap
/// is the scroll indicator). The owner provides and disposes both scroll controllers.
// WHY: Flutter needs a State to own the child delegate the scroll view takes and to dispose it.
// ignore: extra_lints/avoid_stateful_widget
class GraphViewport extends StatefulWidget {
  /// A viewport over [layout].
  const GraphViewport({
    required this.layout,
    required this.metrics,
    required this.cardBuilder,
    required this.verticalController,
    required this.horizontalController,
    this.verticalLayout,
    this.insets = EdgeInsets.zero,
    this.pinnedKeys = const <String>{},
    this.selectedKey,
    this.hoveredKey,
    this.opacityOf,
    this.paintBackground,
    this.paintEdges,
    this.paintOverlay,
    this.anchorKey,
    this.reveal,
    this.controller,
    this.onUserPan,
    this.transition,
    this.transitionElapsed = Duration.zero,
    this.scrollCacheExtent = defaultScrollCacheExtent,
    this.clipBehavior = Clip.hardEdge,
    super.key,
  });

  /// The cache extent on both axes: 250 px.
  static const defaultScrollCacheExtent = ScrollCacheExtent.pixels(250);

  /// Scrolls the pixels in y.
  final ScrollController verticalController;

  /// Scrolls the pixels in x.
  final ScrollController horizontalController;

  /// The cache extent on both axes.
  final ScrollCacheExtent? scrollCacheExtent;

  /// How the viewport clips its cards.
  final Clip clipBehavior;

  /// The layout shown.
  final GraphLayout layout;

  /// The pixels in x and the card size.
  final GraphMetrics metrics;

  /// Builds a node's card; must be stable across builds.
  final GraphCardBuilder cardBuilder;

  /// The pixels in y; null maps the rows with [UniformRows].
  final VerticalLayout? verticalLayout;

  /// The plane's live margins.
  final EdgeInsets insets;

  /// The keys kept alive while scrolled out, painted on top.
  final Set<String> pinnedKeys;

  /// The selected key, painted above `@`.
  final String? selectedKey;

  /// The hovered key, painted on top.
  final String? hoveredKey;

  /// The paint-time opacity per node.
  final GraphNodeOpacity? opacityOf;

  /// Paints below the edges.
  final GraphPaintHook? paintBackground;

  /// Paints below the cards.
  final GraphPaintHook? paintEdges;

  /// Paints above the cards.
  final GraphPaintHook? paintOverlay;

  /// The key that keeps its place across geometry changes; null takes the visible node nearest the centre.
  final String? anchorKey;

  /// The reveal the next relayout applies once, by identity: keep the instance across builds (see [GraphReveal]).
  final GraphReveal? reveal;

  /// Reveal, jump and animate from outside.
  final GraphViewportController? controller;

  /// Called with |dx| + |dy| of each canvas mouse-pan move (user scrolling for calm, Story 10.5).
  final ValueChanged<double>? onUserPan;

  /// The operation's landing it animates, by identity (Story 10.20); keep the instance across builds.
  final GraphTransition? transition;

  /// How far [transition] has run: a change only repaints.
  final Duration transitionElapsed;

  @override
  State<GraphViewport> createState() => _GraphViewportState();
}

class _GraphViewportState extends State<GraphViewport> {
  late var _delegate = GraphChildDelegate(
    layout: widget.layout,
    cardBuilder: widget.cardBuilder,
    pinnedKeys: widget.pinnedKeys,
  );

  @override
  void didUpdateWidget(GraphViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A fresh delegate per build, as the scroll view expects: its `shouldRebuild` decides from the old one whether the
    // cards rebuild. The old one may go now: the render viewport only reads it and removes its listener.
    _delegate.dispose();
    _delegate = GraphChildDelegate(
      layout: widget.layout,
      cardBuilder: widget.cardBuilder,
      pinnedKeys: widget.pinnedKeys,
    );
  }

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _GraphScrollView(owner: widget, delegate: _delegate);
}

/// The scroll view of [owner] over [delegate].
class _GraphScrollView extends TwoDimensionalScrollView {
  _GraphScrollView({required this.owner, required GraphChildDelegate super.delegate})
    : super(
        verticalDetails: ScrollableDetails.vertical(controller: owner.verticalController),
        horizontalDetails: ScrollableDetails.horizontal(controller: owner.horizontalController),
        diagonalDragBehavior: DiagonalDragBehavior.weightedEvent,
        scrollCacheExtent: owner.scrollCacheExtent,
        clipBehavior: owner.clipBehavior,
      );

  final GraphViewport owner;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
    child: super.build(context),
  );

  @override
  Widget buildViewport(BuildContext context, ViewportOffset verticalOffset, ViewportOffset horizontalOffset) =>
      _GraphViewportWidget(
        owner: owner,
        motion: ZsMotion.of(context),
        verticalOffset: verticalOffset,
        verticalAxisDirection: verticalDetails.direction,
        horizontalOffset: horizontalOffset,
        horizontalAxisDirection: horizontalDetails.direction,
        delegate: delegate,
        mainAxis: mainAxis,
        scrollCacheExtent: scrollCacheExtent,
        clipBehavior: clipBehavior,
      );
}

class _GraphViewportWidget extends TwoDimensionalViewport {
  const _GraphViewportWidget({
    required this.owner,
    required this.motion,
    required super.verticalOffset,
    required super.verticalAxisDirection,
    required super.horizontalOffset,
    required super.horizontalAxisDirection,
    required super.delegate,
    required super.mainAxis,
    super.scrollCacheExtent,
    super.clipBehavior,
  });

  final GraphViewport owner;
  final ZsMotion motion;

  @override
  RenderGraphViewport createRenderObject(BuildContext context) => RenderGraphViewport(
    graphLayout: owner.layout,
    metrics: owner.metrics,
    verticalLayout: owner.verticalLayout,
    insets: owner.insets,
    pinnedKeys: owner.pinnedKeys,
    selectedKey: owner.selectedKey,
    hoveredKey: owner.hoveredKey,
    opacityOf: owner.opacityOf,
    paintBackground: owner.paintBackground,
    paintEdges: owner.paintEdges,
    paintOverlay: owner.paintOverlay,
    anchorKey: owner.anchorKey,
    reveal: owner.reveal,
    controller: owner.controller,
    onUserPan: owner.onUserPan,
    motion: motion,
    transition: owner.transition,
    transitionElapsed: owner.transitionElapsed,
    horizontalOffset: horizontalOffset,
    horizontalAxisDirection: horizontalAxisDirection,
    verticalOffset: verticalOffset,
    verticalAxisDirection: verticalAxisDirection,
    delegate: delegate,
    mainAxis: mainAxis,
    childManager: context as TwoDimensionalChildManager,
    scrollCacheExtent: scrollCacheExtent,
    clipBehavior: clipBehavior,
  );

  @override
  void updateRenderObject(BuildContext context, RenderGraphViewport renderObject) => renderObject
    ..graphLayout = owner.layout
    ..metrics = owner.metrics
    ..verticalLayout = owner.verticalLayout
    ..insets = owner.insets
    ..pinnedKeys = owner.pinnedKeys
    ..selectedKey = owner.selectedKey
    ..hoveredKey = owner.hoveredKey
    ..opacityOf = owner.opacityOf
    ..paintBackground = owner.paintBackground
    ..paintEdges = owner.paintEdges
    ..paintOverlay = owner.paintOverlay
    ..anchorKey = owner.anchorKey
    ..reveal = owner.reveal
    ..controller = owner.controller
    ..onUserPan = owner.onUserPan
    ..motion = motion
    ..transition = owner.transition
    ..transitionElapsed = owner.transitionElapsed
    ..horizontalOffset = horizontalOffset
    ..horizontalAxisDirection = horizontalAxisDirection
    ..verticalOffset = verticalOffset
    ..verticalAxisDirection = verticalAxisDirection
    ..delegate = delegate
    ..mainAxis = mainAxis
    ..scrollCacheExtent = scrollCacheExtent
    ..clipBehavior = clipBehavior;
}
