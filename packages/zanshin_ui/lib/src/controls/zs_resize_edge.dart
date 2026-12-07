// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/zs_localizations.dart';
import '../design/zs_colors.dart';
import '../design/zs_metrics.dart';
import '../design/zs_motion.dart';
import '../zs_strings.dart';
import 'zs_control.dart';
import 'zs_control_core.dart';
import 'zs_focus_ring.dart';
import 'zs_lerp_builder.dart';

/// The grab zone on a floating island's edge toward the graph (DS components/surfaces/ResizeEdge.{jsx,prompt.md};
/// surfaces.css:61-69; decisions 16.22, 16.24, 16.42 (k) (q)): the inspector's left edge (10.8) and a pinned panel's
/// right edge (11.3).
///
/// **Geometry.** A sibling of its island, `--resize-hit` (10) wide — `--resize-hit-out` (7) in the gap, 3 over the
/// island — as high as its parent makes it; the host places it along the straight part of the edge, the
/// `--radius-panel` corners left out.
///
/// **Line.** A 2 px pill in `--edge-hov` on the island's 1 px edge (x 1.5–3.5 of the strip on the right side,
/// 6.5–8.5 on the left), the strip's full height. It fades in on `--dur-hover` once the hover has lasted
/// `--delay-resize`, shows without the wait while dragging, and fades out on `--dur-hover`. No accent: it is a
/// handle, not a selection. An inactive window paints no hover, so no line either.
///
/// **Cursor.** `resizeColumn` at once; at the minimum or the maximum the one direction left (`resizeRight` /
/// `resizeLeft`, mirrored on the left side); while dragging the cursor holds for the whole window through an
/// `OverlayPortal` (skipped without an `Overlay`), because a clamped drag leaves the 10 pt zone.
///
/// **Drag.** The width follows the pointer with no tween, rounded to whole points and clamped to [min] … [max] (the
/// host passes the limit that keeps `--graph-min-w` of graph as [max]); [onChanged] runs per move, [onDragStart] and
/// [onDragEnd] bracket the drag, and [onChangeEnd] runs once on release when the drag ran [onChanged], also back at
/// its start (a host that stores the widths [onChanged] reports saves what it stored). A double-click resets
/// to [defaultValue] itself (not clamped to [max]: the host limits what shows, the default is what is remembered) on
/// `--dur-expand` (a jump under reduce motion, DS tokens/motion.css:72) on `--ease-glide` (Claude's proposal for the
/// curve: the DS names none, and glide is its curve for what resizes).
///
/// **Keys** (a Tab stop, the ring outside the strip): ← → by 10 (⇧ 50) — on the right side → widens, on the left
/// side → narrows (the edge follows the arrow); Home / End the minimum / maximum; ↩ the animated reset. Each step
/// that changes the width runs [onChanged] and [onChangeEnd]; a step against a limit reports nothing.
///
/// **VoiceOver** (decision 16.24; Claude's proposal): an adjustable value, not a splitter — `slider` named [label],
/// the value "300 points", increase = 10 wider.
///
/// [inert] (during item drags, decision 16.42 (k)): no pointer, no hover, no line.
// WHY: Flutter needs a State as the vsync of the reset's AnimationController.
// ignore: extra_lints/avoid_stateful_widget
class ZsResizeEdge extends StatefulWidget implements ZsControl {
  /// An edge on the [side] of an island [value] wide.
  const ZsResizeEdge({
    required this.side,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.label,
    required this.onChanged,
    this.onChangeEnd,
    this.onDragStart,
    this.onDragEnd,
    this.inert = false,
    this.statesController,
    this.identifier,
    super.key,
  });

  /// A key step and the double step with ⇧ (DS components/surfaces/ResizeEdge.jsx:13, :25).
  static const double _step = 10;
  static const double _bigStep = 50;

  /// `width:2px` (DS components/surfaces/surfaces.css:65).
  static const double _lineWidth = 2;

  /// The island side the edge is on.
  final ZsResizeSide side;

  /// The island's width.
  final double value;

  /// The smallest width.
  final double min;

  /// The largest width, the drag limit included.
  final double max;

  /// The width a double-click and ↩ go back to.
  final double defaultValue;

  /// The accessible name ("Panel width").
  final String label;

  /// Runs with each new width.
  final ValueChanged<double> onChanged;

  /// Runs with the width a drag, a reset or a key step ends at.
  final ValueChanged<double>? onChangeEnd;

  /// Runs when a drag starts.
  final VoidCallback? onDragStart;

  /// Runs when a drag ends or is cancelled.
  final VoidCallback? onDragEnd;

  /// Whether the edge ignores the pointer and shows no line.
  final bool inert;

  /// A states controller; the catalogue's state matrix forces states through it (a forced hover or press shows the
  /// line at once, as the DS matrix's `.st-hover` does, DS components/surfaces/surfaces.css:69).
  final WidgetStatesController? statesController;

  @override
  final String? identifier;

  @override
  State<ZsResizeEdge> createState() => _ZsResizeEdgeState();
}

/// The side of its island a [ZsResizeEdge] sits on.
enum ZsResizeSide {
  /// The island's left edge (the inspector): the island lies to the right, dragging left widens it.
  left,

  /// The island's right edge (a pinned panel): the island lies to the left, dragging right widens it.
  right;

  /// The pointer direction that widens the island (DS components/surfaces/ResizeEdge.jsx:17).
  double get _grow => this == left ? -1 : 1;
}

class _ZsResizeEdgeState extends State<ZsResizeEdge> with SingleTickerProviderStateMixin {
  late final _edge = _EdgeDrag(this);

  @override
  void initState() {
    super.initState();
    _edge
      ..attach(value: widget.value, min: widget.min, max: widget.max)
      ..reset.addListener(() => _edge.resetTick(widget.onChanged))
      ..reset.addStatusListener((status) => _edge.resetStatus(status, widget.onChanged, widget.onChangeEnd));
  }

  @override
  void didUpdateWidget(ZsResizeEdge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _edge.follow(
      value: widget.value,
      min: widget.min,
      max: widget.max,
      inert: widget.inert,
      wasInert: oldWidget.inert,
    );
  }

  @override
  void dispose() {
    _edge.dispose(onDragEnd: widget.onDragEnd, onChangeEnd: widget.onChangeEnd);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _edge,
    builder: (context, _) => _EdgeStrip(resize: widget, edge: _edge),
  );
}

// One decimal at most; the ARB's `decimalPattern` drops a zero fraction ("300", "300.5").
String _points(ZsLocalizations strings, double value) => strings.resizePoints((value * 10).round() / 10);

/// What the edge owns beside its widget: the window-wide cursor's portal, the animated reset, the drag, the value it
/// last reported and how long the pointer has rested on it. It is built with the edge's vsync, keeps the width and
/// limits it was last handed for the reset's ticks, and notifies where the edge used to rebuild: when a drag starts
/// and ends and when the hover ages or ends. The edge's callbacks come in with each call; the reset's ticks reach them
/// through the listeners the edge adds to [reset].
class _EdgeDrag extends ChangeNotifier {
  _EdgeDrag(TickerProvider vsync) : reset = AnimationController(vsync: vsync);

  /// Holds the cursor for the whole window while dragging.
  final portal = OverlayPortalController(debugLabel: 'ZsResizeEdge');

  /// The animated reset.
  final AnimationController reset;

  /// Whether a drag runs.
  var dragging = false;

  var _dragX = 0.0;
  var _dragValue = 0.0;

  /// Whether the drag ran `onChanged`: only then does it commit. A drag held at a limit, or one whose width only the
  /// host changed, set nothing; one that moved commits even back at its start, because a squeezed width on screen is
  /// not the host's remembered width, which the moves already replaced.
  var _dragMoved = false;

  /// The width and its limits as last handed in.
  var _value = 0.0;
  var _min = 0.0;
  var _max = 0.0;

  /// The last width this edge reported, which the parent may not have passed back yet.
  double? _reported;

  var _resetFrom = 0.0;
  var _resetTo = 0.0;

  /// Whether the pointer is over the strip, and whether that hover has lasted `--delay-resize`.
  var inside = false;
  var aged = false;
  Timer? _ageing;

  // The ageing timer may still run after the edge is gone.
  var _disposed = false;

  /// The width as last reported, else as the widget has it.
  double get value => _reported ?? _value;

  /// Takes the widget's first [value] and its limits.
  void attach({required double value, required double min, required double max}) {
    _value = value;
    _min = min;
    _max = max;
  }

  /// Takes the new widget's [value] and limits and forgets the reported width, and drops the aged hover once the edge
  /// turns [inert] ([wasInert] is the old widget's).
  void follow({
    required double value,
    required double min,
    required double max,
    required bool inert,
    required bool wasInert,
  }) {
    attach(value: value, min: min, max: max);
    _reported = null;
    if (inert && !wasInert) {
      _ageing?.cancel();
      aged = false;
    }
  }

  /// Ends the edge; a drag that runs reports its end to [onDragEnd] and [onChangeEnd].
  @override
  void dispose({VoidCallback? onDragEnd, ValueChanged<double>? onChangeEnd}) {
    _disposed = true;
    _ageing?.cancel();
    reset.dispose();
    if (portal.isShowing) {
      portal.hide();
    }
    // A host that removes the edge mid-drag (the inspector closing) still gets the drag's end; deferred, because the
    // host's callbacks may set state, which the tree being torn down forbids.
    if (dragging) {
      final double value = this.value;
      final ValueChanged<double>? changeEnd = _dragMoved ? onChangeEnd : null;
      scheduleMicrotask(() {
        onDragEnd?.call();
        changeEnd?.call(value);
      });
    }
    super.dispose();
  }

  /// `resizeColumn`, or the one direction left at a limit, for an edge on [side].
  MouseCursor cursor(ZsResizeSide side) {
    final double value = this.value;
    final bool atMin = value <= _min;
    final bool atMax = value >= _max;
    final right = side == ZsResizeSide.right;
    if (atMin && atMax) {
      return SystemMouseCursors.basic;
    }
    if (atMin) {
      return right ? SystemMouseCursors.resizeRight : SystemMouseCursors.resizeLeft;
    }
    if (atMax) {
      return right ? SystemMouseCursors.resizeLeft : SystemMouseCursors.resizeRight;
    }
    return SystemMouseCursors.resizeColumn;
  }

  double clamp(double value) => math.max(_min, math.min(_max, value));

  // The value at the moment of the key, which a step earlier in the same frame may already have moved.
  void by(double delta, ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) =>
      settle(value + delta, onChanged, onChangeEnd);

  /// Jumps to the minimum.
  void toMin(ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) => settle(_min, onChanged, onChangeEnd);

  /// Jumps to the maximum.
  void toMax(ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) => settle(_max, onChanged, onChangeEnd);

  /// A key step or a jump: changes the width at once and ends the change — only when it changed, so a step against a
  /// limit never reports the clamped width as the user's.
  void settle(double value, ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) {
    reset.stop();
    final double next = clamp(value);
    if (next == this.value) {
      return;
    }
    _report(next, onChanged);
    onChangeEnd?.call(next);
  }

  /// The reset goes to [defaultValue] itself, not clamped to the maximum: a narrow window's limit is the host's to
  /// apply to what shows, and the default is what the user asked to be remembered. It plays over [duration]; its
  /// ticks report through the listeners on [reset].
  void startReset(
    double defaultValue,
    Duration duration,
    ValueChanged<double> onChanged,
    ValueChanged<double>? onChangeEnd,
  ) {
    reset.stop();
    final double target = math.max(_min, defaultValue);
    if (duration == Duration.zero || target == value) {
      _report(target, onChanged);
      onChangeEnd?.call(target);
      return;
    }
    _resetFrom = value;
    _resetTo = target;
    reset
      ..duration = duration
      ..forward(from: 0);
  }

  /// A drag starts; the cursor holds for the whole window when there is an overlay ([hasOverlay]).
  void dragStart(DragStartDetails details, {required bool hasOverlay, required VoidCallback? onDragStart}) {
    reset.stop();
    _dragX = details.globalPosition.dx;
    _dragValue = value;
    _dragMoved = false;
    if (hasOverlay) {
      portal.show();
    }
    dragging = true;
    notifyListeners();
    onDragStart?.call();
  }

  /// The pointer moved over the edge's [box]; [grow] is the direction that widens the island.
  void dragUpdate(
    DragUpdateDetails details, {
    required RenderBox box,
    required double grow,
    required ValueChanged<double> onChanged,
  }) {
    if (dragging) {
      // The travel in the edge's own units (a zoomed window scales them); both points through the current transform,
      // so the edge's own movement cancels out.
      final double travel = box.globalToLocal(details.globalPosition).dx - box.globalToLocal(Offset(_dragX, 0)).dx;
      if (_report(clamp((_dragValue + travel * grow).roundToDouble()), onChanged)) {
        _dragMoved = true;
      }
    }
  }

  /// The drag ends, released [over] the strip or not.
  void dragEnd({required VoidCallback? onDragEnd, required ValueChanged<double>? onChangeEnd, bool over = false}) {
    if (!dragging) {
      return;
    }
    if (portal.isShowing) {
      portal.hide();
    }
    dragging = false;
    // The cursor portal hid the strip from the mouse tracker for the drag; its enter comes a frame late and would
    // restart the delay. Released over the strip, the hover is an aged one at once.
    if (over) {
      _ageing?.cancel();
      inside = true;
      aged = true;
    }
    notifyListeners();
    onDragEnd?.call();
    if (_dragMoved) {
      onChangeEnd?.call(value);
    }
  }

  /// The pointer entered or left the strip; a hover ages after [delay] unless the edge is [inert].
  void hover(bool inside, {required bool inert, required Duration delay}) {
    _ageing?.cancel();
    this.inside = inside;
    if (!inside || inert) {
      if (aged) {
        aged = false;
        notifyListeners();
      }
      return;
    }
    _ageing = Timer(delay, () {
      if (!_disposed) {
        aged = true;
        notifyListeners();
      }
    });
  }

  /// A tick of the reset.
  void resetTick(ValueChanged<double> onChanged) {
    final double t = ZsMotion.full.easeGlide.transform(reset.value);
    _report(_resetFrom + (_resetTo - _resetFrom) * t, onChanged);
  }

  /// The reset's status: its end is the change's end.
  void resetStatus(AnimationStatus status, ValueChanged<double> onChanged, ValueChanged<double>? onChangeEnd) {
    if (status == AnimationStatus.completed) {
      _report(_resetTo, onChanged);
      onChangeEnd?.call(_resetTo);
    }
  }

  /// Reports [value] when it differs from the width as last reported; whether it did.
  bool _report(double value, ValueChanged<double> onChanged) {
    if (value == this.value) {
      return false;
    }
    _reported = value;
    onChanged(value);
    return true;
  }
}

/// The strip as [edge] shows it.
class _EdgeStrip extends StatelessWidget {
  const _EdgeStrip({required this.resize, required this.edge});

  final ZsResizeEdge resize;
  final _EdgeDrag edge;

  @override
  Widget build(BuildContext context) {
    final double grow = resize.side._grow;
    final ValueChanged<double> onChanged = resize.onChanged;
    final ValueChanged<double>? onChangeEnd = resize.onChangeEnd;
    final hasOverlay = Overlay.maybeOf(context) != null;
    final ZsMotion edgeMotion = ZsMotion.of(context);
    void startReset() => edge.startReset(resize.defaultValue, edgeMotion.durExpand, onChanged, onChangeEnd);
    final MouseCursor cursor = edge.cursor(resize.side);
    Widget strip = ZsControlCore(
      identifier: resize.identifier,
      statesController: resize.statesController,
      activateOnKeys: false,
      activateOnTap: false,
      shortcuts: _edgeShortcuts(
        edge,
        grow: grow,
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
        startReset: startReset,
      ),
      actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
      cursor: cursor,
      ring: ZsRingPlacement.outside,
      semantics: _edgeSemantics(zsStrings(context), edge, resize.label, onChanged: onChanged, onChangeEnd: onChangeEnd),
      builder: (inner, status) => _EdgeGestures(
        resize: resize,
        edge: edge,
        status: status,
        hasOverlay: hasOverlay,
        delayResize: edgeMotion.delayResize,
        stripBox: () => context.findRenderObject()! as RenderBox,
        onReset: startReset,
      ),
    );
    if (hasOverlay) {
      strip = OverlayPortal(
        controller: edge.portal,
        overlayChildBuilder: (context) => Positioned.fill(child: MouseRegion(cursor: cursor)),
        child: strip,
      );
    }
    return IgnorePointer(ignoring: resize.inert, child: strip);
  }
}

/// The strip as a VoiceOver slider named [label], stepping by a step.
SemanticsProperties _edgeSemantics(
  ZsLocalizations strings,
  _EdgeDrag edge,
  String label, {
  required ValueChanged<double> onChanged,
  required ValueChanged<double>? onChangeEnd,
}) {
  final double value = edge.value;
  return SemanticsProperties(
    slider: true,
    label: label,
    value: _points(strings, value),
    increasedValue: _points(strings, edge.clamp(value + ZsResizeEdge._step)),
    decreasedValue: _points(strings, edge.clamp(value - ZsResizeEdge._step)),
    onIncrease: () => edge.by(ZsResizeEdge._step, onChanged, onChangeEnd),
    onDecrease: () => edge.by(-ZsResizeEdge._step, onChanged, onChangeEnd),
  );
}

/// The strip's keys: ← → by a step (with Shift by a big step), Home End to the ends, Return to the default.
Map<ShortcutActivator, Intent> _edgeShortcuts(
  _EdgeDrag edge, {
  required double grow,
  required ValueChanged<double> onChanged,
  required ValueChanged<double>? onChangeEnd,
  required VoidCallback startReset,
}) => <ShortcutActivator, Intent>{
  const SingleActivator(LogicalKeyboardKey.arrowLeft): VoidCallbackIntent(
    () => edge.by(-grow * ZsResizeEdge._step, onChanged, onChangeEnd),
  ),
  const SingleActivator(LogicalKeyboardKey.arrowRight): VoidCallbackIntent(
    () => edge.by(grow * ZsResizeEdge._step, onChanged, onChangeEnd),
  ),
  const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): VoidCallbackIntent(
    () => edge.by(-grow * ZsResizeEdge._bigStep, onChanged, onChangeEnd),
  ),
  const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): VoidCallbackIntent(
    () => edge.by(grow * ZsResizeEdge._bigStep, onChanged, onChangeEnd),
  ),
  const SingleActivator(LogicalKeyboardKey.home): VoidCallbackIntent(() => edge.toMin(onChanged, onChangeEnd)),
  const SingleActivator(LogicalKeyboardKey.end): VoidCallbackIntent(() => edge.toMax(onChanged, onChangeEnd)),
  const SingleActivator(LogicalKeyboardKey.enter): VoidCallbackIntent(startReset),
  const SingleActivator(LogicalKeyboardKey.numpadEnter): VoidCallbackIntent(startReset),
};

/// The strip's hover, drag and double tap around its line, shown while hovered, pressed or dragged.
class _EdgeGestures extends StatelessWidget {
  const _EdgeGestures({
    required this.resize,
    required this.edge,
    required this.status,
    required this.hasOverlay,
    required this.delayResize,
    required this.stripBox,
    required this.onReset,
  });

  final ZsResizeEdge resize;
  final _EdgeDrag edge;
  final ZsControlStatus status;
  final bool hasOverlay;

  /// `--delay-resize`, read where the strip reads its tokens.
  final Duration delayResize;

  /// The whole strip's box, which a drag measures against.
  final ValueGetter<RenderBox> stripBox;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    final double grow = resize.side._grow;
    final ValueChanged<double>? onChangeEnd = resize.onChangeEnd;
    // A hover the pointer makes waits `--delay-resize`; a forced one (the state matrix) shows at once.
    // An aged hover shows without the core's hover too: after a release over the strip that one comes a frame late.
    final bool shown =
        !resize.inert &&
        (edge.dragging ||
            status.pressed ||
            (status.hovered && (edge.aged || !edge.inside)) ||
            (edge.inside && edge.aged && !status.inactive));
    return MouseRegion(
      onEnter: (_) => edge.hover(true, inert: resize.inert, delay: delayResize),
      onExit: (_) => edge.hover(false, inert: resize.inert, delay: delayResize),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (details) =>
            edge.dragStart(details, hasOverlay: hasOverlay, onDragStart: resize.onDragStart),
        onHorizontalDragUpdate: (details) =>
            edge.dragUpdate(details, box: stripBox(), grow: grow, onChanged: resize.onChanged),
        onHorizontalDragEnd: (details) => edge.dragEnd(
          onDragEnd: resize.onDragEnd,
          onChangeEnd: onChangeEnd,
          over: (Offset.zero & (context.size ?? Size.zero)).contains(details.localPosition),
        ),
        onHorizontalDragCancel: () => edge.dragEnd(onDragEnd: resize.onDragEnd, onChangeEnd: onChangeEnd),
        onDoubleTap: onReset,
        child: ZsLerpBuilder<double>(
          value: shown ? 1 : 0,
          lerp: (a, b, t) => a + (b - a) * t,
          duration: motion.durHover,
          curve: motion.easeState,
          builder: (context, opacity, _) => _EdgeLine(
            side: resize.side,
            color: ZsColors.of(context).edgeHov,
            opacity: opacity,
            metrics: ZsMetrics.of(context),
          ),
        ),
      ),
    );
  }
}

class _EdgeLine extends LeafRenderObjectWidget {
  const _EdgeLine({required this.side, required this.color, required this.opacity, required this.metrics});

  final ZsResizeSide side;
  final Color color;
  final double opacity;
  final ZsMetrics metrics;

  /// The line's left edge in the strip: centred on the island's 1 px edge, `right` (or `left`) `calc(--resize-hit-out
  /// - .5px)` (DS components/surfaces/surfaces.css:66-67).
  double get _lineLeft => switch (side) {
    ZsResizeSide.right => metrics.resizeHit - (metrics.resizeHitOut - .5) - ZsResizeEdge._lineWidth,
    ZsResizeSide.left => metrics.resizeHitOut - .5,
  };

  @override
  _RenderEdgeLine createRenderObject(BuildContext context) =>
      _RenderEdgeLine(width: metrics.resizeHit, lineLeft: _lineLeft, color: color, opacity: opacity);

  @override
  void updateRenderObject(BuildContext context, _RenderEdgeLine renderObject) {
    renderObject
      ..width = metrics.resizeHit
      ..lineLeft = _lineLeft
      ..color = color
      ..opacity = opacity;
  }
}

/// The strip: `--resize-hit` wide, as high as its parent allows, painting the line at [opacity].
class _RenderEdgeLine extends RenderBox {
  _RenderEdgeLine({required this._width, required this._lineLeft, required this._color, required this._opacity});
  double _width;
  double _lineLeft;
  Color _color;
  double _opacity;

  double get width => _width;
  set width(double value) {
    if (value != _width) {
      _width = value;
      markNeedsLayout();
    }
  }

  double get lineLeft => _lineLeft;
  set lineLeft(double value) {
    if (value != _lineLeft) {
      _lineLeft = value;
      markNeedsPaint();
    }
  }

  Color get color => _color;
  set color(Color value) {
    if (value != _color) {
      _color = value;
      markNeedsPaint();
    }
  }

  double get opacity => _opacity;
  set opacity(double value) {
    if (value != _opacity) {
      _opacity = value;
      markNeedsPaint();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(_width, constraints.hasBoundedHeight ? constraints.maxHeight : 0));

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  double computeMinIntrinsicWidth(double height) => _width;

  @override
  double computeMaxIntrinsicWidth(double height) => _width;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_opacity <= 0) {
      return;
    }
    final rect = Rect.fromLTWH(offset.dx + _lineLeft, offset.dy, ZsResizeEdge._lineWidth, size.height);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(ZsResizeEdge._lineWidth / 2)),
      Paint()..color = _color.withValues(alpha: _color.a * _opacity),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DoubleProperty('opacity', _opacity));
  }
}
