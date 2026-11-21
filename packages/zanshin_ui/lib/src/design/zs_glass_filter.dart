// SPDX-License-Identifier: MIT

import 'dart:ui' show ColorFilter, ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart';

/// The glass filter `blur(<n>px) saturate(<x>)` (DS tokens/effects.css:36-38); a token that is `none` is null.
@immutable
class ZsGlassFilter {
  /// Creates a glass filter.
  const ZsGlassFilter({required this.blur, required this.saturate});

  /// The CSS `saturate(s)` colour matrix (Filter Effects 1 §"saturate"), row-major as [ColorFilter.matrix] takes it,
  /// with [alpha] in the alpha row: below 1 it fades the filtered result into what lies beneath, as CSS opacity does
  /// (`ZsSheet`'s scrim fades its blur this way).
  static List<double> saturateMatrix(double s, {double alpha = 1}) => <double>[
    ...<double>[.213 + .787 * s, .715 - .715 * s, .072 - .072 * s, 0, 0],
    ...<double>[.213 - .213 * s, .715 + .285 * s, .072 - .072 * s, 0, 0],
    ...<double>[.213 - .213 * s, .715 - .715 * s, .072 + .928 * s, 0, 0],
    ...<double>[0, 0, 0, alpha, 0],
  ];

  /// Interpolates two filters; with `none` on one side the filter switches at the midpoint.
  static ZsGlassFilter? lerp(ZsGlassFilter? a, ZsGlassFilter? b, double t) {
    if (a == null || b == null) {
      return t < .5 ? a : b;
    }
    return ZsGlassFilter(blur: lerpDouble(a.blur, b.blur, t)!, saturate: lerpDouble(a.saturate, b.saturate, t)!);
  }

  /// The CSS blur length in logical pixels.
  final double blur;

  /// The saturation factor (1 leaves colours as they are).
  final double saturate;

  @override
  int get hashCode => Object.hash(blur, saturate);

  /// This filter as one [ImageFilter], for a `BackdropFilter`: the blur first (CSS `blur(N)` takes σ = N), then the
  /// saturation ([saturateMatrix], with [alpha]), in the order CSS applies a filter list.
  ImageFilter toImageFilter({double alpha = 1}) => ImageFilter.compose(
    outer: ColorFilter.matrix(saturateMatrix(saturate, alpha: alpha)),
    inner: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ZsGlassFilter && other.blur == blur && other.saturate == saturate;

  @override
  String toString() => 'ZsGlassFilter(blur: $blur, saturate: $saturate)';
}
