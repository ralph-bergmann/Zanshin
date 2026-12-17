// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'diff_side_scrolls.dart';

/// A line's text slot, in either layout: it keeps the slot's size, lays its text out as wide as the text, from the
/// slot's left edge, and paints and hit-tests it moved left by [controller]'s offset, so every point of the slot reaches
/// the text shown there. While the scroll is past its left end, the text moves right instead, and the gap left of it
/// reaches no text. With [widths] (every layout of the diff view) it reports how far the text overflows the slot
/// on the [left] or right side after each layout. Without [controller] nothing moves. With [widths],
/// `Scrollable.ensureVisible` and `showOnScreen` scroll [controller] to reveal a target in the slot. With [controller]
/// the whole text stays in the semantics tree; a text wholly out of view is hidden.
///
/// It paints the text past its own size and does not clip, so a [ClipRect] must wrap it (as in every line's slot).
class DiffSideTextViewport extends SingleChildRenderObjectWidget {
  /// The line's text [child], scrolled by [controller].
  const DiffSideTextViewport({
    required this.controller,
    required this.widths,
    required this.left,
    super.child,
    super.key,
  });

  /// The side's horizontal scroll; null when nothing scrolls.
  final ScrollController? controller;

  /// Where the overflow goes; null: nowhere.
  final DiffSideWidths? widths;

  /// Whether the text is on the left side.
  final bool left;

  @override
  RenderBox createRenderObject(BuildContext context) =>
      _RenderDiffSideTextViewport(controller: controller, widths: widths, left: left);

  @override
  void updateRenderObject(BuildContext context, RenderBox renderObject) => (renderObject as _RenderDiffSideTextViewport)
    ..controller = controller
    ..widths = widths
    ..left = left;
}

// A viewport: the sideways scroll views lie over the lines, so no Scrollable around the slot reveals a target in it.
class _RenderDiffSideTextViewport extends RenderShiftedBox implements RenderAbstractViewport {
  _RenderDiffSideTextViewport({required this._controller, required this._widths, required this._left}) : super(null);

  static BoxConstraints _inner(BoxConstraints constraints) =>
      BoxConstraints(minHeight: constraints.minHeight, maxHeight: constraints.maxHeight);

  ScrollController? _controller;
  DiffSideWidths? _widths;
  bool _left;

  ScrollController? get controller => _controller;
  set controller(ScrollController? value) {
    if (value != _controller) {
      if (attached) {
        _controller?.removeListener(_scrolled);
        value?.addListener(_scrolled);
      }
      _controller = value;
      _scrolled();
    }
  }

  DiffSideWidths? get widths => _widths;
  set widths(DiffSideWidths? value) {
    if (value != _widths) {
      _widths?.drop(this);
      _widths = value;
      markNeedsLayout();
    }
  }

  bool get left => _left;
  set left(bool value) {
    if (value != _left) {
      _left = value;
      markNeedsLayout();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => switch (child) {
    final RenderBox child => constraints.constrain(child.getDryLayout(_inner(constraints))),
    null => constraints.smallest,
  };

  @override
  double? computeDryBaseline(covariant BoxConstraints constraints, TextBaseline baseline) {
    final RenderBox? child = this.child;
    if (child == null) {
      return null;
    }
    final BoxConstraints inner = _inner(constraints);
    if (child.getDryBaseline(inner, baseline) case final double childBaseline) {
      return childBaseline + (getDryLayout(constraints).height - child.getDryLayout(inner).height) / 2;
    }
    return null;
  }

  @override
  void performLayout() {
    final RenderBox? child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_inner(constraints), parentUsesSize: true);
    final Size text = child.size;
    size = constraints.constrain(text);
    (child.parentData! as BoxParentData).offset = Offset(0, (size.height - text.height) / 2);
    _widths?.report(this, left: _left, overflow: math.max(0, text.width - size.width));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child case final RenderBox child) {
      context.paintChild(child, offset + _shown(child));
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => switch (child) {
    final RenderBox child => result.addWithPaintOffset(
      offset: _shown(child),
      position: position,
      hitTest: (result, transformed) => child.hitTest(result, position: transformed),
    ),
    null => false,
  };

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final Offset shown = _shown(child);
    transform.translateByDouble(shown.dx, shown.dy, 0, 1);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller?.addListener(_scrolled);
    // A text slot that moves under another parent reports again: a move alone may not lay it out.
    if (_widths != null) {
      markNeedsLayout();
    }
  }

  @override
  void detach() {
    _controller?.removeListener(_scrolled);
    _widths?.drop(this);
    super.detach();
  }

  // `Scrollable.ensureVisible` asks the target's nearest viewport, this slot: it reveals the target sideways, then
  // answers for the viewport around it.
  @override
  RevealedOffset getOffsetToReveal(RenderObject target, double alignment, {Rect? rect, Axis? axis}) {
    _reveal(target, rect);
    return RenderAbstractViewport.of(parent).getOffsetToReveal(target, alignment, rect: rect, axis: axis);
  }

  // The slot's clip, and the vertical scroll's where it is only as wide as the body, would drop a text scrolled
  // out of the slot. Like a horizontal scroll view's, this clip keeps the whole text; it takes the place of
  // every semantics clip above it, the vertical one too, and the paint clips still mark a text wholly out of view hidden.
  @override
  Rect? describeSemanticsClip(RenderObject? child) => switch (this.child) {
    final RenderBox text when _controller != null => (Offset.zero & size).expandToInclude(_shown(text) & text.size),
    _ => null,
  };

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    if (descendant != null) {
      _reveal(descendant, rect);
    }
    super.showOnScreen(descendant: descendant, rect: rect, duration: duration, curve: curve);
  }

  /// Where [child] shows: its place in the slot, moved left by the scroll; right of its place while the scroll is past
  /// its left end.
  Offset _shown(RenderBox child) {
    final ScrollController? controller = _controller;
    // A scroll view built after the text attaches the controller later, at its initial offset.
    final double scroll = controller == null
        ? 0
        : controller.hasClients
        ? controller.offset
        : controller.initialScrollOffset;
    return (child.parentData! as BoxParentData).offset - Offset(scroll, 0);
  }

  void _scrolled() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  /// Scrolls the side just far enough that [rect] of [target] (all of it without [rect]) lies inside the slot; one
  /// wider than the slot shows from its left edge. Only where the scroll views lie over the lines ([widths]), in every
  /// layout of the diff view.
  void _reveal(RenderObject target, Rect? rect) {
    final ScrollController? controller = _controller;
    if (_widths == null || controller == null || !controller.hasClients) {
      return;
    }
    final Rect shown = MatrixUtils.transformRect(target.getTransformTo(this), rect ?? target.paintBounds);
    final double by = shown.left < 0
        ? shown.left
        : shown.right > size.width
        ? math.min(shown.right - size.width, shown.left)
        : 0;
    controller.jumpTo(clampDouble(controller.offset + by, 0, controller.position.maxScrollExtent));
  }
}
