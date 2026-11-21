// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;
import 'dart:ui' show Color, Offset, Rect, Shader, TileMode, lerpDouble;

import 'package:flutter/foundation.dart';

/// A CSS `linear-gradient`: its angle in degrees and its stops.
@immutable
class ZsLinearGradient {
  /// Creates a linear gradient.
  const ZsLinearGradient({required this.angle, required this.stops});

  /// Interpolates the angle and, for equally long stop lists, every stop.
  factory ZsLinearGradient.lerp(ZsLinearGradient a, ZsLinearGradient b, double t) =>
      ZsLinearGradient(angle: lerpDouble(a.angle, b.angle, t)!, stops: _lerpStops(a.stops, b.stops, t));

  /// The CSS angle in degrees (180 runs top to bottom).
  final double angle;

  /// The stops, in order.
  final List<ZsGradientStop> stops;

  @override
  int get hashCode => Object.hash(angle, Object.hashAll(stops));

  /// The paint inputs of this gradient over [rect], the box it fills (CSS Images 3 §3.1).
  ///
  /// The gradient line runs through the box's centre at [angle] (0 points up, 90 right) and is |w·sin θ| + |h·cos θ|
  /// long; the stops sit on it by the CSS rules ([_stopPositions]). The result runs from the first stop (`from`) to
  /// the last (`to`), with the stops normalised to that span — what `ui.Gradient.linear` takes.
  ({Offset from, Offset to, List<Color> colors, List<double> stops}) resolve(Rect rect) {
    final double radians = angle * math.pi / 180;
    final direction = Offset(math.sin(radians), -math.cos(radians));
    final double length = (rect.width * math.sin(radians)).abs() + (rect.height * math.cos(radians)).abs();
    final Offset start = rect.center - direction * (length / 2);
    final List<double> positions = _stopPositions(stops, length);
    final double first = positions.first;
    final double span = positions.last - first;
    return (
      from: start + direction * first,
      to: start + direction * positions.last,
      colors: <Color>[for (final ZsGradientStop stop in stops) stop.color],
      stops: <double>[
        for (final double at in positions)
          if (span == 0) 0 else (at - first) / span,
      ],
    );
  }

  /// A shader that paints this gradient over [rect] (see [resolve]); past the first and the last stop it keeps their
  /// colours, as CSS does.
  Shader createShader(Rect rect) {
    final ({Offset from, Offset to, List<Color> colors, List<double> stops}) line = resolve(rect);
    return ui.Gradient.linear(line.from, line.to, line.colors, line.stops);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ZsLinearGradient && other.angle == angle && listEquals(other.stops, stops);

  @override
  String toString() => 'ZsLinearGradient($angle, $stops)';
}

/// One colour stop of a CSS gradient, with its position as written: in percent ([percent]), in pixels ([px]), or
/// none (CSS spreads unpositioned stops evenly).
@immutable
class ZsGradientStop {
  /// Creates a stop.
  const ZsGradientStop(this.color, {this.percent, this.px});

  /// Interpolates the colour, and a position both sides have; otherwise the position switches at the midpoint.
  factory ZsGradientStop.lerp(ZsGradientStop a, ZsGradientStop b, double t) => ZsGradientStop(
    Color.lerp(a.color, b.color, t)!,
    percent: _lerpNullable(a.percent, b.percent, t),
    px: _lerpNullable(a.px, b.px, t),
  );

  /// The stop's colour.
  final Color color;

  /// The position in percent of the gradient line, if the DS gives one.
  final double? percent;

  /// The position in logical pixels, if the DS gives one (the sheen's 46 px band).
  final double? px;

  @override
  int get hashCode => Object.hash(color, percent, px);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZsGradientStop && other.color == color && other.percent == percent && other.px == px;

  @override
  String toString() => 'ZsGradientStop($color, percent: $percent, px: $px)';
}

/// A CSS `radial-gradient(<width>% <height>% at <x>% <y>%, …)`: the ellipse and its centre in percent of the box,
/// and its stops.
@immutable
class ZsRadialGradient {
  /// Creates a radial gradient.
  const ZsRadialGradient({
    required this.width,
    required this.height,
    required this.centerX,
    required this.centerY,
    required this.stops,
  });

  /// Interpolates the geometry and, for equally long stop lists, every stop.
  factory ZsRadialGradient.lerp(ZsRadialGradient a, ZsRadialGradient b, double t) => ZsRadialGradient(
    width: lerpDouble(a.width, b.width, t)!,
    height: lerpDouble(a.height, b.height, t)!,
    centerX: lerpDouble(a.centerX, b.centerX, t)!,
    centerY: lerpDouble(a.centerY, b.centerY, t)!,
    stops: _lerpStops(a.stops, b.stops, t),
  );

  /// The ellipse's horizontal radius in percent of the box width.
  final double width;

  /// The ellipse's vertical radius in percent of the box height.
  final double height;

  /// The centre's x in percent of the box width.
  final double centerX;

  /// The centre's y in percent of the box height (negative: above the box).
  final double centerY;

  /// The stops, in order.
  final List<ZsGradientStop> stops;

  @override
  int get hashCode => Object.hash(width, height, centerX, centerY, Object.hashAll(stops));

  /// The paint inputs of this gradient over [rect], the box it fills, which must have a width (CSS Images 3 §3.2).
  ///
  /// The ellipse's centre is [rect]'s top left moved by [centerX] % of its width and [centerY] % of its height; its
  /// radii are [width] % of the width (`radius`, the ray the stops sit on by the CSS rules of [_stopPositions],
  /// divided by it) and [height] % of the height. `ui.Gradient.radial` draws a circle, so `matrix` (column-major)
  /// scales it vertically by their ratio about the centre: translate(centre)·scale(1, ry / rx)·translate(−centre).
  ({Offset center, double radius, List<Color> colors, List<double> stops, Float64List matrix}) resolve(Rect rect) {
    assert(rect.width > 0, 'A radial gradient needs a box with a width.');
    final center = Offset(rect.left + rect.width * centerX / 100, rect.top + rect.height * centerY / 100);
    final double rx = rect.width * width / 100;
    final double k = rect.height * height / 100 / rx;
    return (
      center: center,
      radius: rx,
      colors: <Color>[for (final ZsGradientStop stop in stops) stop.color],
      stops: <double>[for (final double at in _stopPositions(stops, rx)) at / rx],
      matrix: Float64List.fromList(<double>[1, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, center.dy * (1 - k), 0, 1]),
    );
  }

  /// A shader that paints this gradient over [rect] (see [resolve]); past the last stop it keeps its colour, as CSS
  /// does.
  Shader createShader(Rect rect) {
    final ({Offset center, double radius, List<Color> colors, List<double> stops, Float64List matrix}) ellipse =
        resolve(rect);
    return ui.Gradient.radial(
      ellipse.center,
      ellipse.radius,
      ellipse.colors,
      ellipse.stops,
      TileMode.clamp,
      ellipse.matrix,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZsRadialGradient &&
          other.width == width &&
          other.height == height &&
          other.centerX == centerX &&
          other.centerY == centerY &&
          listEquals(other.stops, stops);

  @override
  String toString() => 'ZsRadialGradient($width% $height% at $centerX% $centerY%, $stops)';
}

/// The window canvas `--canvas` (DS tokens/colors.css:25): a flat radial lift painted over a linear base.
@immutable
class ZsCanvasGradient {
  /// Creates the canvas.
  const ZsCanvasGradient({required this.radial, required this.linear});

  /// Interpolates both layers.
  factory ZsCanvasGradient.lerp(ZsCanvasGradient a, ZsCanvasGradient b, double t) => ZsCanvasGradient(
    radial: ZsRadialGradient.lerp(a.radial, b.radial, t),
    linear: ZsLinearGradient.lerp(a.linear, b.linear, t),
  );

  /// The radial lift, the upper layer.
  final ZsRadialGradient radial;

  /// The linear base, the lower layer.
  final ZsLinearGradient linear;

  @override
  int get hashCode => Object.hash(radial, linear);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ZsCanvasGradient && other.radial == radial && other.linear == linear;

  @override
  String toString() => 'ZsCanvasGradient($radial, $linear)';
}

/// Where [stops] sit along a gradient line or ray [length] logical pixels long (CSS Images 3 §3.5.1): a stop in
/// percent at that share of [length], one in px that far along; the first stop without a position at 0, the last at
/// [length], a position behind an earlier one moves up to it, and every other run of unpositioned stops is spread
/// evenly between its neighbours.
List<double> _stopPositions(List<ZsGradientStop> stops, double length) {
  final positions =
      <double?>[
          for (final ZsGradientStop stop in stops)
            stop.px ?? (stop.percent == null ? null : stop.percent! / 100 * length),
        ]
        ..first ??= 0
        ..last ??= length;
  double floor = double.negativeInfinity;
  for (var i = 0; i < positions.length; i++) {
    final double? at = positions[i];
    if (at != null) {
      floor = math.max(floor, at);
      positions[i] = floor;
    }
  }
  for (var i = 1; i < positions.length - 1; i++) {
    if (positions[i] != null) {
      continue;
    }
    var next = i;
    while (positions[next] == null) {
      next++;
    }
    final double before = positions[i - 1]!;
    final double after = positions[next]!;
    for (var k = i; k < next; k++) {
      positions[k] = before + (after - before) * (k - i + 1) / (next - i + 1);
    }
    i = next;
  }
  return <double>[for (final double? at in positions) at!];
}

double? _lerpNullable(double? a, double? b, double t) {
  if (a == null || b == null) {
    return t < .5 ? a : b;
  }
  return lerpDouble(a, b, t);
}

List<ZsGradientStop> _lerpStops(List<ZsGradientStop> a, List<ZsGradientStop> b, double t) {
  if (a.length != b.length) {
    return t < .5 ? a : b;
  }
  return <ZsGradientStop>[for (var i = 0; i < a.length; i++) ZsGradientStop.lerp(a[i], b[i], t)];
}
