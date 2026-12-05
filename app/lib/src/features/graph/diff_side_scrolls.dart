// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The lines of a diff that stay in view while their texts scroll sideways: the content under one horizontal scroll
/// view over the whole width (unified, or side by side with the sides together) or one over each half (the sides apart,
/// "Scroll sides together" off), each on its side's controller. One scroll view over the whole width reaches as far as
/// the widest text of either side overflows its slot ([widths]), one over a half as far as its side's widest text does;
/// it holds nothing and paints nothing, and each side's texts follow its controller.
///
/// A point is on a scroll view and on the lines at once: a wheel, Shift + wheel or a trackpad pan reaches the scroll
/// view; clicks, the selection, menus and the vertical scroll reach the lines. Why not a scroll view inside each slot:
/// the innermost scroll view would take every wheel and pan, and Flutter routes none of them by region.
class DiffSideScrolls extends Stack {
  /// [content] under one scroll view on [left] across [viewport]; with [right], under one scroll view per half, on
  /// [left] and [right].
  DiffSideScrolls({
    required Widget content,
    required ScrollController left,
    required ScrollController? right,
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
             width: right == null ? viewport : viewport / 2,
             child: SingleChildScrollView(
               // A new controller starts at its own initial offset: a kept scroll view would carry the old one's over.
               key: ObjectKey(left),
               controller: left,
               scrollDirection: Axis.horizontal,
               child: _SideExtent(
                 widths: widths,
                 left: right == null ? null : true,
                 width: right == null ? viewport : viewport / 2,
               ),
             ),
           ),
           if (right != null)
             Positioned(
               right: 0,
               top: 0,
               bottom: 0,
               width: viewport / 2,
               child: SingleChildScrollView(
                 controller: right,
                 scrollDirection: Axis.horizontal,
                 child: _SideExtent(widths: widths, left: false, width: viewport / 2),
               ),
             ),
         ],
       );

  /// Each side's widest overflow, which the text slots below report.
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

/// How far each side's widest text overflows its slot, as the lines' `DiffSideTextViewport`s report it (unified, every
/// text is on the left side; side by side a band or conflict header spanning both sides is too). A [DiffSideScrolls]
/// publishes the maxima while it lays out; its scroll views listen.
class DiffSideWidths extends ChangeNotifier {
  final _left = <Object, double>{};
  final _right = <Object, double>{};
  var _leftMax = 0.0;
  var _rightMax = 0.0;

  /// The widest overflow on the [left] or right side, as last published.
  double overflow({required bool left}) => left ? _leftMax : _rightMax;

  /// The text slot [cell]: its text overflows it by [overflow] on the [left] or right side.
  void report(Object cell, {required bool left, required double overflow}) {
    (left ? _right : _left).remove(cell);
    (left ? _left : _right)[cell] = overflow;
  }

  /// The text slot [cell] is gone.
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
      // Only so that any change inside the lines lays this box out again: a text slot that lays out anew clears the cached
      // intrinsic widths up to here, and the widths are published again.
      content
        ..getMaxIntrinsicWidth(double.infinity)
        ..layout(constraints, parentUsesSize: true);
    }
    // The scroll views read the fresh widths; marking them for layout is legal only inside a layout callback.
    invokeLayoutCallback<BoxConstraints>((_) => _widths.publish());
    super.performLayout();
  }

  // Every child, topmost first: a point is on a scroll view and on the lines.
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

/// An empty box as wide as its scroll view's [width] plus the [left] or right side's widest overflow, either side's
/// without [left]: one scroll view's extent.
class _SideExtent extends LeafRenderObjectWidget {
  const _SideExtent({required this.widths, required this.left, required this.width});

  final DiffSideWidths widths;
  final bool? left;
  final double width;

  @override
  _RenderSideExtent createRenderObject(BuildContext context) =>
      _RenderSideExtent(widths: widths, left: left, width: width);

  @override
  void updateRenderObject(BuildContext context, _RenderSideExtent renderObject) => renderObject
    ..widths = widths
    ..left = left
    ..width = width;
}

class _RenderSideExtent extends RenderBox {
  _RenderSideExtent({required this._widths, required this._left, required this._width});

  DiffSideWidths _widths;
  bool? _left;
  double _width;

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

  bool? get left => _left;
  set left(bool? value) {
    if (value != _left) {
      _left = value;
      markNeedsLayout();
    }
  }

  double get width => _width;
  set width(double value) {
    if (value != _width) {
      _width = value;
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
  Size computeDryLayout(BoxConstraints constraints) {
    final double overflow = switch (_left) {
      final bool left => _widths.overflow(left: left),
      null => math.max(_widths.overflow(left: true), _widths.overflow(left: false)),
    };
    return constraints.constrain(Size(_width + overflow, 0));
  }

  @override
  void performLayout() => size = computeDryLayout(constraints);
}
