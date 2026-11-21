// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';

import '../design/zs_colors.dart';

/// The separator between groups of an island's controls: a 1 × 20 line in `--fl-border` with 4 px margins on
/// either side, 9 × 20 in all (DS components/surfaces/surfaces.css:6). It has no semantics (`aria-hidden`, DS
/// components/surfaces/Island.jsx:15).
class ZsIslandSeparator extends StatelessWidget {
  /// Creates a separator.
  const ZsIslandSeparator({super.key});

  @override
  Widget build(BuildContext context) => _Separator(color: ZsColors.of(context).flBorder);
}

class _Separator extends LeafRenderObjectWidget {
  const _Separator({required this.color});

  final Color color;

  @override
  _RenderSeparator createRenderObject(BuildContext context) => _RenderSeparator(color: color);

  @override
  void updateRenderObject(BuildContext context, _RenderSeparator renderObject) {
    renderObject.color = color;
  }
}

class _RenderSeparator extends RenderBox {
  _RenderSeparator({required this._color});

  /// `width:1px;height:20px` (DS components/surfaces/surfaces.css:6).
  static const _line = Size(1, 20);

  /// `margin:0 4px` (DS components/surfaces/surfaces.css:6).
  static const double _margin = 4;
  Color _color;

  Color get color => _color;
  set color(Color value) {
    if (value != _color) {
      _color = value;
      markNeedsPaint();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(_line.width + 2 * _margin, _line.height));

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  double computeMinIntrinsicWidth(double height) => _line.width + 2 * _margin;

  @override
  double computeMaxIntrinsicWidth(double height) => _line.width + 2 * _margin;

  @override
  double computeMinIntrinsicHeight(double width) => _line.height;

  @override
  double computeMaxIntrinsicHeight(double width) => _line.height;

  @override
  void paint(PaintingContext context, Offset offset) {
    final Offset centre = offset + size.center(Offset.zero);
    context.canvas.drawRect(
      Rect.fromCenter(center: centre, width: _line.width, height: _line.height),
      Paint()..color = _color,
    );
  }
}
