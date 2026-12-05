// SPDX-License-Identifier: MIT

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'diff_side_scrolls.dart';

/// A side-by-side cell's text at its full width, from the cell's left edge: an [OverflowBox] that, with [widths]
/// (the sides scroll apart), reports how far its text overflows the cell on the [left] or right side after each
/// layout. Without [widths] it is a plain [OverflowBox].
class DiffSideOverflowBox extends OverflowBox {
  /// The cell's text [child].
  const DiffSideOverflowBox({required this.widths, required this.left, super.child, super.key})
    : super(fit: OverflowBoxFit.deferToChild, minWidth: 0, maxWidth: double.infinity, alignment: Alignment.centerLeft);

  /// Where the overflow goes; null: nowhere.
  final DiffSideWidths? widths;

  /// Whether the cell is on the left side.
  final bool left;

  @override
  RenderConstrainedOverflowBox createRenderObject(BuildContext context) => _RenderDiffSideOverflowBox(
    widths: widths,
    left: left,
    alignment: alignment,
    minWidth: minWidth,
    maxWidth: maxWidth,
    minHeight: minHeight,
    maxHeight: maxHeight,
    fit: fit,
    textDirection: Directionality.maybeOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderConstrainedOverflowBox renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderDiffSideOverflowBox)
      ..widths = widths
      ..left = left;
  }
}

class _RenderDiffSideOverflowBox extends RenderConstrainedOverflowBox {
  _RenderDiffSideOverflowBox({
    required this._widths,
    required this._left,
    required super.alignment,
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    super.fit,
    super.textDirection,
  });

  DiffSideWidths? _widths;
  bool _left;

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
  void performLayout() {
    super.performLayout();
    if ((_widths, child) case (final DiffSideWidths widths, final RenderBox child)) {
      widths.report(this, left: _left, overflow: math.max(0, child.size.width - size.width));
    }
  }

  // A cell that moves under another parent reports again: a move alone may not lay it out.
  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_widths != null) {
      markNeedsLayout();
    }
  }

  @override
  void detach() {
    _widths?.drop(this);
    super.detach();
  }
}
