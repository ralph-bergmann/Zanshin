// SPDX-License-Identifier: MIT

import 'dart:math' as math;
import 'dart:ui' show Color, Offset, lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show BoxShadow;

/// One part of a CSS `box-shadow`, as the design system writes it: offsets, blur and spread in logical pixels.
///
/// Inset parts (such as `--fl-shadow`'s 1 px highlight, DS tokens/effects.css:25) have no [BoxShadow]; `ZsSurface`
/// paints them, see [ZsShadowStack.inset].
@immutable
class ZsShadow {
  /// Creates a shadow part.
  const ZsShadow({
    required this.dx,
    required this.dy,
    required this.blur,
    required this.spread,
    required this.color,
    this.inset = false,
  });

  /// Interpolates every value; parts of different kinds switch at the midpoint.
  factory ZsShadow.lerp(ZsShadow a, ZsShadow b, double t) {
    if (a.inset != b.inset) {
      return t < .5 ? a : b;
    }
    return ZsShadow(
      dx: lerpDouble(a.dx, b.dx, t)!,
      dy: lerpDouble(a.dy, b.dy, t)!,
      blur: lerpDouble(a.blur, b.blur, t)!,
      spread: lerpDouble(a.spread, b.spread, t)!,
      color: Color.lerp(a.color, b.color, t)!,
      inset: a.inset,
    );
  }

  /// The [BoxShadow.blurRadius] that blurs like CSS's [cssBlur]: CSS uses σ = blur / 2 while [BoxShadow] maps a
  /// radius r to σ = 0.57735·r + 0.5, so r = (σ − 0.5) / 0.57735, never below 0 (`0 14px 36px` → σ 18 → ≈ 30.31).
  static double blurRadiusFor(double cssBlur) => math.max(0, (cssBlur / 2 - 0.5) / 0.57735);

  /// Horizontal offset.
  final double dx;

  /// Vertical offset.
  final double dy;

  /// The CSS blur length; CSS blurs with σ = blur / 2.
  final double blur;

  /// The spread; negative values shrink the shadow.
  final double spread;

  /// The shadow's colour.
  final Color color;

  /// Whether this part is drawn inside the box (`inset`).
  final bool inset;

  @override
  int get hashCode => Object.hash(dx, dy, blur, spread, color, inset);

  /// This part with a fully transparent colour; what a part fades from or to.
  ZsShadow get _clear => ZsShadow(
    dx: dx,
    dy: dy,
    blur: blur,
    spread: spread,
    color: color.withValues(alpha: 0),
    inset: inset,
  );

  /// This outer part as a [BoxShadow]; an inset part has none.
  BoxShadow toBoxShadow() {
    assert(!inset, 'An inset shadow has no BoxShadow; paint it from ZsShadowStack.inset.');
    return BoxShadow(color: color, offset: Offset(dx, dy), blurRadius: blurRadiusFor(blur), spreadRadius: spread);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZsShadow &&
          other.dx == dx &&
          other.dy == dy &&
          other.blur == blur &&
          other.spread == spread &&
          other.color == color &&
          other.inset == inset;

  @override
  String toString() => 'ZsShadow(${inset ? 'inset ' : ''}$dx $dy $blur $spread $color)';
}

/// A CSS shadow list: every part in the DS's order, inset parts kept.
@immutable
class ZsShadowStack {
  /// Creates a shadow list.
  const ZsShadowStack(this.parts);

  /// Interpolates part by part; a part only one side has fades in or out.
  factory ZsShadowStack.lerp(ZsShadowStack a, ZsShadowStack b, double t) {
    final List<ZsShadow> aParts = a.parts;
    final List<ZsShadow> bParts = b.parts;
    final int count = math.max(aParts.length, bParts.length);
    return ZsShadowStack(<ZsShadow>[
      for (var i = 0; i < count; i++)
        ZsShadow.lerp(
          i < aParts.length ? aParts[i] : bParts[i]._clear,
          i < bParts.length ? bParts[i] : aParts[i]._clear,
          t,
        ),
    ]);
  }

  /// The parts, front first, as in CSS.
  final List<ZsShadow> parts;

  /// The outer parts converted to [BoxShadow]s (see [ZsShadow.blurRadiusFor]); the inset parts are dropped.
  List<BoxShadow> get boxShadows => <BoxShadow>[
    for (final ZsShadow part in parts)
      if (!part.inset) part.toBoxShadow(),
  ];

  /// The inset parts, which no [BoxShadow] can draw; `ZsSurface` paints them.
  List<ZsShadow> get inset => <ZsShadow>[
    for (final ZsShadow part in parts)
      if (part.inset) part,
  ];

  @override
  int get hashCode => Object.hashAll(parts);

  @override
  bool operator ==(Object other) => identical(this, other) || other is ZsShadowStack && listEquals(other.parts, parts);

  @override
  String toString() => 'ZsShadowStack($parts)';
}
