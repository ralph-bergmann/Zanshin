// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The lines of a side-by-side diff whose sides scroll apart ("Scroll sides together" off): the content under a
/// horizontal scroll view over each half, each on its side's controller. Each scroll view reaches as far as its side's
/// widest text overflows its cell ([widths]); it holds nothing and paints nothing, and each side's texts follow its
/// controller.
///
/// A point is on its half's scroll view and on the lines at once: a wheel, Shift + wheel or a trackpad pan reaches the
/// half's scroll view; clicks, the selection, menus and the vertical scroll reach the lines. Why not a scroll view
/// inside each cell: the innermost scroll view would take every wheel and pan, and Flutter routes none of them by
/// region.
class DiffSideScrolls extends Stack {
  /// [content] with a scroll view over each half of [viewport], its width: on [left] and on [right].
  DiffSideScrolls({
    required Widget content,
    required ScrollController left,
    required ScrollController right,
    required this.widths,
    required double viewport,
    super.key,
  }) : super(
         fit: StackFit.passthrough,
         children: <Widget>[
           content,
           Positioned(
             left: 0,
             top: 0,
             bottom: 0,
             width: viewport / 2,
             child: SingleChildScrollView(
               controller: left,
               scrollDirection: Axis.horizontal,
               child: _SideExtent(widths: widths, left: true, half: viewport / 2),
             ),
           ),
           Positioned(
             right: 0,
             top: 0,
             bottom: 0,
             width: viewport / 2,
             child: SingleChildScrollView(
               controller: right,
               scrollDirection: Axis.horizontal,
               child: _SideExtent(widths: widths, left: false, half: viewport / 2),
             ),
           ),
         ],
       );

  /// Each side's widest overflow, which the cells below report.
  final DiffSideWidths widths;

  @override
  RenderStack createRenderObject(BuildContext context) =>
      _RenderDiffSideScrolls(widths: widths, textDirection: Directionality.maybeOf(context), fit: fit);

  @override
  void updateRenderObject(BuildContext context, RenderStack renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderDiffSideScrolls).widths = widths;
  }
}

/// How far each side's widest text overflows its cell, as the cells' `DiffSideOverflowBox`es report it. A
/// [DiffSideScrolls] publishes the maxima while it lays out; its scroll views listen.
class DiffSideWidths extends ChangeNotifier {
  final _left = <Object, double>{};
  final _right = <Object, double>{};
  var _leftMax = 0.0;
  var _rightMax = 0.0;

  /// The widest overflow on the [left] or right side, as last published.
  double overflow({required bool left}) => left ? _leftMax : _rightMax;

  /// [cell]'s text overflows it by [overflow] on the [left] or right side.
  void report(Object cell, {required bool left, required double overflow}) {
    (left ? _right : _left).remove(cell);
    (left ? _left : _right)[cell] = overflow;
  }

  /// [cell] is gone.
  void drop(Object cell) {
    _left.remove(cell);
    _right.remove(cell);
  }

  /// Takes the maxima of the reports; notifies when one changed.
  void publish() {
    final double left = _left.values.fold(0, math.max);
    final double right = _right.values.fold(0, math.max);
    if (left != _leftMax || right != _rightMax) {
      _leftMax = left;
      _rightMax = right;
      notifyListeners();
    }
  }
}

class _RenderDiffSideScrolls extends RenderStack {
  _RenderDiffSideScrolls({required this._widths, super.textDirection, super.fit});

  DiffSideWidths _widths;

  DiffSideWidths get widths => _widths;
  set widths(DiffSideWidths value) {
    if (value != _widths) {
      _widths = value;
      markNeedsLayout();
    }
  }

  @override
  void performLayout() {
    if (firstChild case final RenderBox content) {
      // Only so that any change inside the lines lays this box out again: a cell that lays out anew clears the cached
      // intrinsic widths up to here, and the widths are published again.
      content
        ..getMaxIntrinsicWidth(double.infinity)
        ..layout(constraints, parentUsesSize: true);
    }
    // The scroll views read the fresh widths; marking them for layout is legal only inside a layout callback.
    invokeLayoutCallback<BoxConstraints>((_) => _widths.publish());
    super.performLayout();
  }

  // Every child, topmost first: a point is on its half's scroll view and on the lines.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var hit = false;
    RenderBox? child = lastChild;
    while (child != null) {
      final RenderBox current = child;
      final parentData = current.parentData! as StackParentData;
      final bool childHit = result.addWithPaintOffset(
        offset: parentData.offset,
        position: position,
        hitTest: (result, transformed) => current.hitTest(result, position: transformed),
      );
      hit = childHit || hit;
      child = parentData.previousSibling;
    }
    return hit;
  }
}

/// An empty box as wide as the [half] plus the [left] or right side's widest overflow: one half's scroll extent.
class _SideExtent extends LeafRenderObjectWidget {
  const _SideExtent({required this.widths, required this.left, required this.half});

  final DiffSideWidths widths;
  final bool left;
  final double half;

  @override
  _RenderSideExtent createRenderObject(BuildContext context) =>
      _RenderSideExtent(widths: widths, left: left, half: half);

  @override
  void updateRenderObject(BuildContext context, _RenderSideExtent renderObject) => renderObject
    ..widths = widths
    ..left = left
    ..half = half;
}

class _RenderSideExtent extends RenderBox {
  _RenderSideExtent({required this._widths, required this._left, required this._half});

  DiffSideWidths _widths;
  bool _left;
  double _half;

  DiffSideWidths get widths => _widths;
  set widths(DiffSideWidths value) {
    if (value != _widths) {
      if (attached) {
        _widths.removeListener(markNeedsLayout);
        value.addListener(markNeedsLayout);
      }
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

  double get half => _half;
  set half(double value) {
    if (value != _half) {
      _half = value;
      markNeedsLayout();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _widths.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _widths.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(_half + _widths.overflow(left: _left), 0));

  @override
  void performLayout() => size = computeDryLayout(constraints);
}
