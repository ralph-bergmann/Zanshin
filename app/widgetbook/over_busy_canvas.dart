// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// [child] over a busy canvas, in a [BackdropGroup] (the per-window group): what a glass blur visibly softens.
class OverBusyCanvas extends StatelessWidget {
  /// [child] over the busy canvas.
  const OverBusyCanvas(this.child, {super.key});

  /// What stands over the canvas.
  final Widget child;

  @override
  Widget build(BuildContext context) => BackdropGroup(
    child: Stack(
      fit: StackFit.expand,
      children: <Widget>[const _BusyCanvas(), child],
    ),
  );
}

/// Stripes in the semantic colours under lines of text.
class _BusyCanvas extends StatelessWidget {
  const _BusyCanvas();

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(painter: _Stripes(<Color>[colors.accentLine, colors.add, colors.rem, colors.warn, colors.gold])),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              List<String>.filled(40, 'jj new main — jj squash --into @- — jj git push --bookmark feat/x').join('  '),
              style: ZsType.code.copyWith(color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  _Stripes(this.colors);

  /// A stripe's width and the gap after it.
  static const double _band = 14;

  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = _band;
    var i = 0;
    for (double x = -size.height; x < size.width; x += _band * 3) {
      paint.color = colors[i++ % colors.length].withValues(alpha: .55);
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_Stripes oldDelegate) => oldDelegate.colors != colors;
}
