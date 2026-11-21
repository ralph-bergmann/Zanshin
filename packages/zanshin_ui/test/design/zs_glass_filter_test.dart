// SPDX-License-Identifier: MIT

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/design/zs_glass_filter.dart';

/// Matches a colour matrix entry by entry within 1e-9.
Matcher _matrix(List<double> expected) => pairwiseCompare<double, double>(
  expected,
  (expected, actual) => (expected - actual).abs() < 1e-9,
  'within 1e-9 of',
);

void main() {
  test('saturate 1.4 is the CSS Filter Effects matrix', () {
    expect(
      ZsGlassFilter.saturateMatrix(1.4),
      _matrix(<double>[
        ...<double>[1.3148, -.286, -.0288, 0, 0],
        ...<double>[-.0852, 1.114, -.0288, 0, 0],
        ...<double>[-.0852, -.286, 1.3712, 0, 0],
        ...<double>[0, 0, 0, 1, 0],
      ]),
    );
  });

  test('saturate 1.2 is the CSS Filter Effects matrix, and alpha scales only the alpha row', () {
    expect(
      ZsGlassFilter.saturateMatrix(1.2, alpha: .25),
      _matrix(<double>[
        ...<double>[1.1574, -.143, -.0144, 0, 0],
        ...<double>[-.0426, 1.057, -.0144, 0, 0],
        ...<double>[-.0426, -.143, 1.1856, 0, 0],
        ...<double>[0, 0, 0, .25, 0],
      ]),
    );
  });

  test('a glass filter blurs first, at sigma = blur, then saturates', () {
    const filter = ZsGlassFilter(blur: 18, saturate: 1.4);
    expect(
      filter.toImageFilter(),
      ImageFilter.compose(
        outer: ColorFilter.matrix(ZsGlassFilter.saturateMatrix(1.4)),
        inner: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      ),
    );
    expect(
      filter.toImageFilter(alpha: .5),
      ImageFilter.compose(
        outer: ColorFilter.matrix(ZsGlassFilter.saturateMatrix(1.4, alpha: .5)),
        inner: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      ),
    );
  });
}
