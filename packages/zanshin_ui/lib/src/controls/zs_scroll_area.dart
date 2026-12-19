// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox, RenderStack, StackParentData;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../design/zs_shell_scope.dart';
import 'zs_control.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';

/// A scroll area with the macOS overlay scroll bar (DS components/controls/ScrollArea.{d.ts,jsx,prompt.md};
/// controls.css:120-133), over any scrollable [child] that runs on [controller], sideways on [horizontalController],
/// or on both.
///
/// **Bar.** An overlay that never takes width: a 14 px gutter (`--scroll-gutter`) 2 px in from the ends, a pill
/// thumb at least 24 long — `--scroll-w` 6 wide, 4 from the edge; with the pointer in the gutter or while dragged
/// `--scroll-w-hover` 10 wide, 2 from the edge (geometry on `--dur-nudge` / glide, 0 under reduce motion), in
/// `--scroll-thumb`, `--scroll-thumb-hover`, `--scroll-thumb-drag`, over a `--scroll-track` while hovered or dragged
/// (colours on `--dur-hover`). Hidden at rest: it fades in on `--dur-hover` while scrolling or with the pointer in
/// the gutter and out on `--dur-exit-lg` `--delay-scroll-hide` after the last scroll — unless the shell reports the
/// legacy scroller style ("Show scroll bars: Always") or [alwaysShowScrollBars] is set. With
/// [trailingHorizontalController] the bottom bar is one bar in two parts, split at the middle: the left part scrolls
/// [horizontalController], the right part the trailing one; the pointer in the gutter or a drag widens both. The wheel
/// and the trackpad scroll over the gutter as they do over the content beside it. A press on a bar, with any button, is
/// the bar's alone: no click, right-click or drag reaches the content or a gesture around the area. It closes an open
/// right-click menu.
///
/// **Track press.** One page (the viewport less 40 — the DS's Page Down) toward the press, or with "Jump to the spot
/// that's clicked" the thumb centred on the press (story 11.11 item 2, r4out a11y KVS-14); ⌥ does the other; the
/// press continues as a thumb drag. The behaviour is [jumpToClickedSpot], else the shell's
/// `ShellTheme.jumpToClickedSpot` from `ZsShellScope`, read at the moment of the press. Every move jumps; nothing
/// tweens. Claude's proposal (Story 11.11): a bar of its own over the caller's scrollable, because `RawScrollbar`'s
/// track tap pages 0.8 × the viewport with a tween and never continues as a drag (`scrollbar.dart:1916-1956`,
/// `:2460-2469`); and the page amount of the keys for the track.
///
/// **Keys.** The viewport is a Tab stop only while it scrolls and holds nothing focusable itself (r4out a11y KVS-1;
/// V2 §4), with the ring inside; while it has focus ↑ ↓ (and ← → with a horizontal controller, both horizontal ones
/// with [trailingHorizontalController]) move 40, Page Up / Page Down and Space / ⇧Space one page less 40, Home / End
/// to the ends. A key the focused area has no scroll position for moves the area around it, so one that only scrolls
/// sideways does not end the keyboard scrolling of the area it stands in. VoiceOver: a region named [label]; the bars are
/// decoration.
// WHY: Flutter needs a State for the viewport's FocusNode it owns.
// ignore: extra_lints/avoid_stateful_widget
class ZsScrollArea extends StatefulWidget implements ZsControl {
  /// A scroll area over [child].
  const ZsScrollArea({
    required this.child,
    this.controller,
    this.horizontalController,
    this.trailingHorizontalController,
    this.label,
    this.jumpToClickedSpot,
    this.alwaysShowScrollBars,
    this.identifier,
    super.key,
  }) : assert(controller != null || horizontalController != null, 'an area scrolls along at least one axis');

  /// A key or page step's margin and an arrow key's step (DS components/controls/ScrollArea.jsx:9, :47, :56).
  static const double _keyStep = 40;

  /// The gutter's inset from the ends of the area (DS components/controls/controls.css:124).
  static const double _inset = 2;

  /// The thumb's smallest length (DS components/controls/ScrollArea.jsx:22).
  static const double _minThumb = 24;

  /// The vertical scroll position of [child]; null for an area that only scrolls sideways.
  final ScrollController? controller;

  /// The horizontal scroll position, for an area that scrolls sideways; it adds a bar along the bottom.
  final ScrollController? horizontalController;

  /// A second horizontal scroll position, for an area whose right half scrolls on its own: the bottom bar splits at
  /// the middle, its left half on [horizontalController], its right half on this one. ← and → move both.
  final ScrollController? trailingHorizontalController;

  /// A scrollable on [controller], [horizontalController] or both.
  final Widget child;

  /// The region's accessible name.
  final String? label;

  /// Whether a track press jumps to the spot; null follows the shell.
  final bool? jumpToClickedSpot;

  /// Whether the bars always show; null follows the shell's scroller style.
  final bool? alwaysShowScrollBars;

  @override
  final String? identifier;

  @override
  State<ZsScrollArea> createState() => _ZsScrollAreaState();
}

class _ZsScrollAreaState extends State<ZsScrollArea> {
  final _view = _ScrollAreaView();

  @override
  void initState() {
    super.initState();
    _view.attach(widget.controller, widget.horizontalController, widget.trailingHorizontalController);
  }

  @override
  void didUpdateWidget(ZsScrollArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    _view.follow(widget.controller, widget.horizontalController, widget.trailingHorizontalController);
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => _AreaBody(area: widget, view: _view),
  );
}

/// Whether [controller] has a scrollable that can move.
bool _scrolls(ScrollController? controller) {
  if (controller == null || !controller.hasClients) {
    return false;
  }
  final ScrollPosition position = controller.position;
  return position.hasContentDimensions && position.maxScrollExtent > position.minScrollExtent;
}

/// Whether [controller] had a scrollable to move; without one the key is left to the areas around.
bool _jump(ScrollController? controller, double delta) {
  if (controller == null || !controller.hasClients) {
    return false;
  }
  final ScrollPosition position = controller.position;
  controller.jumpTo((position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent));
  return true;
}

/// Whether [controller] had a scrollable to move, as [_jump].
bool _jumpTo(ScrollController? controller, {required bool end}) {
  if (controller == null || !controller.hasClients) {
    return false;
  }
  final ScrollPosition position = controller.position;
  controller.jumpTo(end ? position.maxScrollExtent : position.minScrollExtent);
  return true;
}

/// The focus of an area's viewport, a type of its own so an area around tells it from a focused control.
class _ViewportNode extends FocusNode {
  _ViewportNode() : super(debugLabel: 'ZsScrollArea');
}

/// What the scroll area owns beside its widget: the viewport's focus node, whether it is a Tab stop and focused,
/// the bars' scroll, hover and drag looks with their hide timer, the shell's bar preferences and the bars' drags. It
/// keeps the scroll controllers it was last handed, for its listeners, its post-frame check and the hit test, and
/// notifies where the area used to rebuild.
class _ScrollAreaView extends ChangeNotifier {
  /// The viewport's focus.
  final viewport = _ViewportNode();

  /// The vertical bar's drag.
  late final vertical = _BarDrag(this, Axis.vertical);

  /// The horizontal bar's drag, and its right half's when it splits.
  late final horizontal = _BarDrag(this, Axis.horizontal);
  late final trailing = _BarDrag(this, Axis.horizontal);

  /// The vertical scroll position, the horizontal one and the trailing horizontal one, as last handed in.
  ScrollController? _controller;
  ScrollController? _horizontalController;
  ScrollController? _trailingController;

  /// Whether the viewport is a Tab stop.
  var tabStop = false;

  /// Whether the viewport has the primary focus.
  var focused = false;

  var _scrolling = false;

  /// The bar under the pointer, and the bar dragged.
  Axis? hover;
  Axis? drag;

  Timer? _hide;

  /// The shell's scroll bar preferences as the last build read them, so a track press reads the current ones.
  var _shellAlwaysShows = false;
  var _shellJumps = false;
  var _evaluating = false;

  /// `--delay-scroll-hide` as the last build read it, for the hide timer a scroll starts.
  Duration _hideDelay = Duration.zero;

  // A scroll, the hide timer or a post-frame check may still call after the area is gone.
  var _disposed = false;

  /// Whether a track press jumps to the spot: [jumpToClickedSpot], else the shell's preference.
  bool jumpToSpot(bool? jumpToClickedSpot) => jumpToClickedSpot ?? _shellJumps;

  /// Whether the bars show: [alwaysShowScrollBars] (else the shell's preference), a scroll, a hover or a drag.
  bool show(bool? alwaysShowScrollBars) =>
      (alwaysShowScrollBars ?? _shellAlwaysShows) || _scrolling || hover != null || drag != null;

  /// Starts following the viewport's focus and the scroll positions [controller], [horizontalController] and
  /// [trailingController].
  void attach(
    ScrollController? controller,
    ScrollController? horizontalController,
    ScrollController? trailingController,
  ) {
    viewport.addListener(_focusChanged);
    _controller = controller?..addListener(_scrolled);
    _horizontalController = horizontalController?..addListener(_scrolled);
    _trailingController = trailingController?..addListener(_scrolled);
  }

  /// Follows [controller], [horizontalController] and [trailingController] when they are other ones than the area
  /// follows.
  void follow(
    ScrollController? controller,
    ScrollController? horizontalController,
    ScrollController? trailingController,
  ) {
    if (controller != _controller) {
      _controller?.removeListener(_scrolled);
      _controller = controller?..addListener(_scrolled);
    }
    if (horizontalController != _horizontalController) {
      _horizontalController?.removeListener(_scrolled);
      _horizontalController = horizontalController?..addListener(_scrolled);
    }
    if (trailingController != _trailingController) {
      _trailingController?.removeListener(_scrolled);
      _trailingController = trailingController?..addListener(_scrolled);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _hide?.cancel();
    _controller?.removeListener(_scrolled);
    _horizontalController?.removeListener(_scrolled);
    _trailingController?.removeListener(_scrolled);
    viewport
      ..removeListener(_focusChanged)
      ..dispose();
    super.dispose();
  }

  /// Reads the shell's scroll bar preferences and the hide delay for the build in [context].
  void readShell(BuildContext context) {
    _shellAlwaysShows = ZsShellScope.alwaysShowsScrollBars(context);
    _shellJumps = ZsShellScope.jumpsToClickedSpot(context);
    _hideDelay = ZsMotion.of(context).delayScrollHide;
  }

  /// Whether the viewport is a Tab stop: it scrolls and nothing below it takes focus (r4out a11y KVS-1).
  void scheduleTabStop() {
    if (_evaluating) {
      return;
    }
    _evaluating = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _evaluating = false;
      if (_disposed) {
        return;
      }
      final bool scrolls = _scrolls(_controller) || _scrolls(_horizontalController) || _scrolls(_trailingController);
      final bool holdsFocusable = viewport.descendants.any((node) => node.canRequestFocus && !node.skipTraversal);
      final bool stop = scrolls && !holdsFocusable;
      if (stop != tabStop) {
        tabStop = stop;
        notifyListeners();
      }
    });
  }

  /// Whether the widget's vertical scrollable can move, asked at hit-test time.
  bool scrollsVertically() => _scrolls(_controller);

  /// A change of a scroll's metrics, its offset's or its content's size: the Tab stop may change, and the bars
  /// rebuild, since a scroll controller does not notify a change of the content's size; the notification goes on up.
  bool metricsChanged(ScrollMetricsNotification notification) {
    scheduleTabStop();
    notifyListeners();
    return false;
  }

  KeyEventResult handleKey(FocusNode node, KeyEvent event) {
    // This viewport, or the one of an area inside that left the key; a focused button or field keeps its keys.
    if (event is KeyUpEvent || FocusManager.instance.primaryFocus is! _ViewportNode) {
      return KeyEventResult.ignored;
    }
    final ScrollController? vertical = _controller;
    final ScrollController? horizontal = _horizontalController;
    final ScrollController? trailing = _trailingController;
    // Both horizontal scrolls move: `|` so the trailing one moves too when the first one did.
    bool sideways(double delta) => _jump(horizontal, delta) | _jump(trailing, delta);
    final double page = vertical != null && vertical.hasClients
        ? math.max(0, vertical.position.viewportDimension - ZsScrollArea._keyStep)
        : 0;
    final LogicalKeyboardKey key = event.logicalKey;
    final bool moved = switch (key) {
      LogicalKeyboardKey.arrowDown => _jump(vertical, ZsScrollArea._keyStep),
      LogicalKeyboardKey.arrowUp => _jump(vertical, -ZsScrollArea._keyStep),
      LogicalKeyboardKey.arrowRight => sideways(ZsScrollArea._keyStep),
      LogicalKeyboardKey.arrowLeft => sideways(-ZsScrollArea._keyStep),
      LogicalKeyboardKey.pageDown => _jump(vertical, page),
      LogicalKeyboardKey.pageUp => _jump(vertical, -page),
      LogicalKeyboardKey.space => _jump(vertical, HardwareKeyboard.instance.isShiftPressed ? -page : page),
      LogicalKeyboardKey.home => _jumpTo(vertical, end: false),
      LogicalKeyboardKey.end => _jumpTo(vertical, end: true),
      _ => false,
    };
    return moved ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// The bar under the pointer at [local] in an area of [size] with a [gutter] wide gutter.
  void pointerHover(Offset local, Size size, double gutter) {
    Axis? hover;
    if (size.width - local.dx <= gutter && _scrolls(_controller)) {
      hover = Axis.vertical;
    } else if (size.height - local.dy <= gutter && (_scrolls(_horizontalController) || _scrolls(_trailingController))) {
      hover = Axis.horizontal;
    }
    if (hover != this.hover) {
      this.hover = hover;
      notifyListeners();
    }
  }

  /// The pointer left the area: no bar is under it.
  void pointerExit(PointerExitEvent event) {
    if (hover != null) {
      hover = null;
      notifyListeners();
    }
  }

  /// The bar along [axis] starts or ends a drag.
  void dragged(Axis axis, {required bool dragging}) {
    drag = dragging ? axis : null;
    notifyListeners();
  }

  void _focusChanged() {
    final bool focused = viewport.hasPrimaryFocus;
    if (focused != this.focused) {
      this.focused = focused;
      notifyListeners();
    }
  }

  void _scrolled() {
    if (_disposed) {
      return;
    }
    _hide?.cancel();
    _hide = Timer(_hideDelay, () {
      if (!_disposed) {
        _scrolling = false;
        notifyListeners();
      }
    });
    _scrolling = true;
    notifyListeners();
  }
}

/// The area as [view] shows it: the content with its bars, the focus ring and the keys.
class _AreaBody extends StatelessWidget {
  const _AreaBody({required this.area, required this.view});

  final ZsScrollArea area;
  final _ScrollAreaView view;

  @override
  Widget build(BuildContext context) {
    view
      ..readShell(context)
      ..scheduleTabStop();
    final metrics = ZsMetrics.of(context);
    final bool show = view.show(area.alwaysShowScrollBars);
    final bool jumpToSpot = view.jumpToSpot(area.jumpToClickedSpot);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: view.metricsChanged,
      child: Semantics(
        container: true,
        identifier: area.identifier,
        label: area.label,
        child: Focus(
          focusNode: view.viewport,
          canRequestFocus: view.tabStop,
          skipTraversal: !view.tabStop,
          onKeyEvent: view.handleKey,
          child: ZsFocusRing(
            visible: view.focused,
            placement: ZsRingPlacement.inside,
            child: _AreaContent(area: area, view: view, metrics: metrics, show: show, jumpToSpot: jumpToSpot),
          ),
        ),
      ),
    );
  }
}

/// The content with its bars, tracking which bar the pointer is over.
class _AreaContent extends StatelessWidget {
  const _AreaContent({
    required this.area,
    required this.view,
    required this.metrics,
    required this.show,
    required this.jumpToSpot,
  });

  final ZsScrollArea area;
  final _ScrollAreaView view;
  final ZsMetrics metrics;
  final bool show;
  final bool jumpToSpot;

  @override
  Widget build(BuildContext context) {
    final ScrollController? horizontal = area.horizontalController;
    return MouseRegion(
      // The child decides whether its empty space takes the pointer: a scrollable does by default.
      hitTestBehavior: HitTestBehavior.deferToChild,
      onHover: (event) => view.pointerHover(event.localPosition, context.size!, metrics.scrollGutter),
      onExit: view.pointerExit,
      // WHY: the content is the one non-positioned child, so the area takes its size — it fills under tight
      // constraints and hugs a short scrollable under loose ones (a popover below its max height).
      child: _AreaStack(
        children: <Widget>[
          // WHY: on macOS the default scroll behaviour wraps every scrollable in a `RawScrollbar` of its
          // own, a second bar beside this one while scrolling; the area draws the only bar.
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: area.child,
          ),
          if (area.controller case final ScrollController vertical)
            Positioned(
              top: ZsScrollArea._inset,
              bottom: ZsScrollArea._inset,
              right: 0,
              width: metrics.scrollGutter,
              child: _AreaBar(
                axis: Axis.vertical,
                controller: vertical,
                drag: view.vertical,
                active: view.scrollsVertically,
                view: view,
                show: show,
                jumpToSpot: jumpToSpot,
              ),
            ),
          if (horizontal != null)
            Positioned(
              left: ZsScrollArea._inset,
              right: ZsScrollArea._inset,
              bottom: 0,
              height: metrics.scrollGutter,
              child: _HorizontalBar(
                horizontal: horizontal,
                trailing: area.trailingHorizontalController,
                view: view,
                show: show,
                jumpToSpot: jumpToSpot,
              ),
            ),
        ],
      ),
    );
  }
}

/// The content, its first child, under the bars. A bar takes the pointer from the content, but not the wheel and the
/// trackpad's gestures: those go on to the content below the bar.
class _AreaStack extends Stack {
  const _AreaStack({required super.children}) : super(fit: StackFit.passthrough);

  @override
  RenderStack createRenderObject(BuildContext context) =>
      _RenderAreaStack(textDirection: Directionality.maybeOf(context), fit: fit);
}

class _RenderAreaStack extends RenderStack {
  _RenderAreaStack({super.textDirection, super.fit});

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final RenderBox? content = firstChild;
    if (content == null) {
      return false;
    }
    for (RenderBox? bar = lastChild; bar != null && bar != content; bar = childBefore(bar)) {
      if (_hitTestChild(bar, result, position)) {
        // A result of its own, because every entry must be wrapped before it joins the path.
        final below = BoxHitTestResult();
        _hitTestChild(content, below, position);
        for (final HitTestEntry entry in below.path) {
          result.addWithRawTransform(
            transform: entry.transform,
            position: position,
            hitTest: (result, _) {
              result.add(HitTestEntry(_ScrollTarget(entry)));
              return true;
            },
          );
        }
        return true;
      }
    }
    return _hitTestChild(content, result, position);
  }

  bool _hitTestChild(RenderBox child, BoxHitTestResult result, Offset position) => result.addWithPaintOffset(
    offset: (child.parentData! as StackParentData).offset,
    position: position,
    hitTest: (result, transformed) => child.hitTest(result, position: transformed),
  );
}

/// What lies below a bar at the pointer: it gets the wheel and the trackpad's gestures (the stop of a rolling
/// scroll too), and no press or hover.
class _ScrollTarget implements HitTestTarget {
  const _ScrollTarget(this._entry);

  final HitTestEntry _entry;

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (event is PointerSignalEvent ||
        event is PointerPanZoomStartEvent ||
        event is PointerPanZoomUpdateEvent ||
        event is PointerPanZoomEndEvent) {
      _entry.target.handleEvent(event, _entry);
    }
  }
}

/// The bottom bar on [horizontal]; with [trailing] one bar in two parts, split at the middle, the right part on
/// [trailing].
class _HorizontalBar extends StatelessWidget {
  const _HorizontalBar({
    required this.horizontal,
    required this.trailing,
    required this.view,
    required this.show,
    required this.jumpToSpot,
  });

  final ScrollController horizontal;
  final ScrollController? trailing;
  final _ScrollAreaView view;
  final bool show;
  final bool jumpToSpot;

  @override
  Widget build(BuildContext context) {
    final ScrollController? trailing = this.trailing;
    final bar = _AreaBar(
      axis: Axis.horizontal,
      controller: horizontal,
      drag: view.horizontal,
      active: () => _scrolls(horizontal),
      view: view,
      show: show,
      jumpToSpot: jumpToSpot,
    );
    if (trailing == null) {
      return bar;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(child: bar),
        Expanded(
          child: _AreaBar(
            axis: Axis.horizontal,
            controller: trailing,
            drag: view.trailing,
            active: () => _scrolls(trailing),
            view: view,
            show: show,
            jumpToSpot: jumpToSpot,
          ),
        ),
      ],
    );
  }
}

/// The bar along [axis], taking the pointer only while [active] says its axis scrolls.
class _AreaBar extends StatelessWidget {
  const _AreaBar({
    required this.axis,
    required this.controller,
    required this.drag,
    required this.active,
    required this.view,
    required this.show,
    required this.jumpToSpot,
  });

  final Axis axis;
  final ScrollController controller;
  final _BarDrag drag;
  final ValueGetter<bool> active;
  final _ScrollAreaView view;
  final bool show;
  final bool jumpToSpot;

  @override
  Widget build(BuildContext context) => _HitWhen(
    active: active,
    child: _Bar(
      axis: axis,
      controller: controller,
      visible: show,
      hovered: view.hover == axis,
      dragging: view.drag == axis,
      drag: drag,
      jumpToSpot: jumpToSpot,
    ),
  );
}

/// Takes the pointer only while [active] says so, asked at hit-test time: a bar whose axis does not scroll leaves
/// the content's clicks and wheel alone, as the DS renders no bar then (components/controls/ScrollArea.jsx:67,
/// :72).
class _HitWhen extends SingleChildRenderObjectWidget {
  const _HitWhen({required this.active, required super.child});

  final ValueGetter<bool> active;

  @override
  _RenderHitWhen createRenderObject(BuildContext context) => _RenderHitWhen(active);

  @override
  void updateRenderObject(BuildContext context, _RenderHitWhen renderObject) => renderObject.active = active;
}

class _RenderHitWhen extends RenderProxyBox {
  _RenderHitWhen(this.active);

  ValueGetter<bool> active;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      active() && super.hitTest(result, position: position);
}

typedef _BarLook = ({double opacity, Color track, Color thumb});

_BarLook _lerpBar(_BarLook a, _BarLook b, double t) => (
  opacity: a.opacity + (b.opacity - a.opacity) * t,
  track: Color.lerp(a.track, b.track, t)!,
  thumb: Color.lerp(a.thumb, b.thumb, t)!,
);

/// One overlay bar: its gutter takes the pointer, but for the wheel and the trackpad's gestures ([_AreaStack]); a press on
/// the thumb drags it, a press on the track pages or jumps and then drags.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.axis,
    required this.controller,
    required this.visible,
    required this.hovered,
    required this.dragging,
    required this.drag,
    required this.jumpToSpot,
  });

  final Axis axis;
  final ScrollController controller;
  final bool visible;
  final bool hovered;
  final bool dragging;
  final _BarDrag drag;

  /// Whether a track press jumps to the spot.
  final bool jumpToSpot;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool wide = hovered || dragging;
    final _BarLook look = (
      opacity: visible ? 1 : 0,
      track: wide ? colors.scrollTrack : const Color(0x00000000),
      thumb: dragging ? colors.scrollThumbDrag : (hovered ? colors.scrollThumbHover : colors.scrollThumb),
    );
    return ExcludeSemantics(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) =>
            drag.down(event, controller, context.findRenderObject() as RenderBox?, jumpToSpot: jumpToSpot),
        onPointerMove: (event) => drag.move(event, controller, context.findRenderObject() as RenderBox?),
        onPointerUp: drag.up,
        onPointerCancel: drag.up,
        child: _PressTaker(
          child: ZsLerpBuilder<double>(
            value: wide ? metrics.scrollWHover : metrics.scrollW,
            lerp: (a, b, t) => a + (b - a) * t,
            duration: motion.durNudge,
            curve: motion.easeGlide,
            builder: (context, width, _) => ZsLerpBuilder<_BarLook>(
              value: look,
              lerp: _lerpBar,
              duration: visible ? motion.durHover : motion.durExitLg,
              curve: motion.easeState,
              builder: (context, look, _) => ListenableBuilder(
                listenable: controller,
                builder: (context, _) => CustomPaint(
                  size: Size.infinite,
                  painter: _BarPainter(
                    axis: axis,
                    controller: controller,
                    look: look,
                    thumbWidth: width,
                    gutter: metrics.scrollGutter,
                    radius: metrics.radiusChip,
                    thumbOf: _thumb,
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

/// Wins every press on [child] at once. A [Listener] leaves the press to the gestures around it too: a text selection
/// there would take a press on a bar for a click or a drag in the text.
class _PressTaker extends StatelessWidget {
  const _PressTaker({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: <Type, GestureRecognizerFactory>{
      EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
        EagerGestureRecognizer.new,
        (_) {},
      ),
    },
    child: child,
  );
}

/// The bar's position of [controller], once it has its dimensions.
ScrollPosition? _barPosition(ScrollController controller) {
  if (!controller.hasClients) {
    return null;
  }
  // The newest client: while a primary scroll view is swapped for another, both are attached for one frame.
  final ScrollPosition position = controller.positions.last;
  return position.hasContentDimensions && position.hasViewportDimension ? position : null;
}

/// The thumb's start and length along a track [track] long.
(double, double) _thumb(ScrollPosition position, double track) {
  final double content = position.maxScrollExtent - position.minScrollExtent + position.viewportDimension;
  final double length = math.min(
    track,
    math.max(ZsScrollArea._minThumb, track * position.viewportDimension / content),
  );
  final double range = position.maxScrollExtent - position.minScrollExtent;
  final double fraction = range <= 0 ? 0 : ((position.pixels - position.minScrollExtent) / range).clamp(0, 1);
  return (fraction * (track - length), length);
}

/// A bar's drag: a press on the thumb drags it, a press on the track pages or jumps and then drags. It lives with the
/// [_ScrollAreaView] that owns the bars and tells it when the drag starts and ends.
class _BarDrag {
  _BarDrag(this._area, this.axis);

  final _ScrollAreaView _area;

  /// The bar's axis.
  final Axis axis;

  /// The pointer's position along the axis and the scroll offset where the current drag started.
  double? _dragFrom;
  double _offsetFrom = 0;

  bool get _vertical => axis == Axis.vertical;

  /// A press at [event] on a bar of [box] over [controller]; on the track it jumps to the spot when [jumpToSpot] says so
  /// (⌥ does the other), else it pages.
  void down(PointerDownEvent event, ScrollController controller, RenderBox? box, {required bool jumpToSpot}) {
    // On the Mac every press outside a menu closes it. A text selection closes its right-click menu in its own tap, and
    // the bar keeps this press from it ([_PressTaker]).
    ContextMenuController.removeAny();
    final ScrollPosition? position = _barPosition(controller);
    if (position == null ||
        box == null ||
        event.buttons & kPrimaryButton == 0 ||
        position.maxScrollExtent <= position.minScrollExtent) {
      return;
    }
    final double track = _trackLength(box.size);
    final double at = _along(event.localPosition);
    final (double start, double length) = _thumb(position, track);
    if (at < start || at > start + length) {
      final spot = jumpToSpot != HardwareKeyboard.instance.isAltPressed;
      final double range = position.maxScrollExtent - position.minScrollExtent;
      double target;
      if (spot) {
        // The thumb centred on the press.
        final double travel = track - length;
        final double fraction = travel <= 0 ? 0 : ((at - length / 2) / travel).clamp(0, 1);
        target = position.minScrollExtent + fraction * range;
      } else {
        final double page = math.max(0, position.viewportDimension - ZsScrollArea._keyStep);
        target = position.pixels + (at < start ? -page : page);
      }
      controller.jumpTo(target.clamp(position.minScrollExtent, position.maxScrollExtent));
    }
    _dragFrom = at;
    _offsetFrom = controller.position.pixels;
    _area.dragged(axis, dragging: true);
  }

  /// A move of the pressed pointer at [event] on a bar of [box] over [controller].
  void move(PointerMoveEvent event, ScrollController controller, RenderBox? box) {
    final double? from = _dragFrom;
    final ScrollPosition? position = _barPosition(controller);
    if (from == null || position == null || box == null) {
      return;
    }
    final double track = _trackLength(box.size);
    final (double _, double length) = _thumb(position, track);
    final double travel = track - length;
    if (travel <= 0) {
      return;
    }
    final double range = position.maxScrollExtent - position.minScrollExtent;
    final double target = _offsetFrom + (_along(event.localPosition) - from) * range / travel;
    controller.jumpTo(target.clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  /// The pointer's release or cancel ends the drag.
  void up(PointerEvent event) {
    if (_dragFrom != null) {
      _dragFrom = null;
      _area.dragged(axis, dragging: false);
    }
  }

  double _along(Offset local) => _vertical ? local.dy : local.dx;

  double _trackLength(Size size) => _vertical ? size.height : size.width;
}

/// The thumb's offset and length along a scroll bar's [track] for [position].
typedef _ThumbOf = (double, double) Function(ScrollPosition position, double track);

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.axis,
    required this.controller,
    required this.look,
    required this.thumbWidth,
    required this.gutter,
    required this.radius,
    required this.thumbOf,
  });

  final Axis axis;

  /// Read at paint time: a scroll view swapped in gets its dimensions in the layout after the bar's build, and
  /// attaching it notifies nothing.
  final ScrollController controller;
  final _BarLook look;
  final double thumbWidth;
  final double gutter;
  final double radius;
  final _ThumbOf thumbOf;

  /// The thumb's distance from the outer edge: 4 at `--scroll-w`, 2 at `--scroll-w-hover`, in step with the width
  /// (DS components/controls/controls.css:127-129).
  double get _edge => 4 - (thumbWidth - 6) / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final ScrollPosition? at = _barPosition(controller);
    if (look.opacity == 0 || at == null || at.maxScrollExtent <= at.minScrollExtent) {
      return;
    }
    final vertical = axis == Axis.vertical;
    final Rect box = Offset.zero & size;
    final Color track = look.track;
    if (track.a > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(radius)),
        Paint()..color = track.withValues(alpha: track.a * look.opacity),
      );
    }
    final (double start, double length) = thumbOf(at, vertical ? size.height : size.width);
    final thumb = vertical
        ? Rect.fromLTWH(size.width - _edge - thumbWidth, start, thumbWidth, length)
        : Rect.fromLTWH(start, size.height - _edge - thumbWidth, length, thumbWidth);
    final Color thumbColor = look.thumb;
    canvas.drawRRect(
      RRect.fromRectAndRadius(thumb, Radius.circular(thumbWidth / 2)),
      Paint()..color = thumbColor.withValues(alpha: thumbColor.a * look.opacity),
    );
  }

  @override
  bool shouldRepaint(_BarPainter oldDelegate) => true;
}
