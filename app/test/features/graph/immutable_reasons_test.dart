// SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/graph/immutable_reasons.dart';
import 'package:zanshin_core/zanshin_core.dart';

void main() {
  group('splitRevsetUnion', () {
    test('splits at top-level | only, not inside parentheses or quotes', () {
      expect(splitRevsetUnion('builtin_immutable_heads() | present(develop) | heads(foo)'), <String>[
        'builtin_immutable_heads()',
        'present(develop)',
        'heads(foo)',
      ]);
      expect(splitRevsetUnion('(a | b) | description("x | y") | c'), <String>['(a | b)', 'description("x | y")', 'c']);
      expect(splitRevsetUnion('  '), isEmpty);
    });
  });

  test('a custom alias is split at its top-level terms; a failed count answers null', () async {
    final asked = <List<String>>[];
    var fail = false;
    final reasons = ImmutableReasons(
      readAlias: () async => 'present(develop) | heads(foo)',
      counts: (operation, expressions, {required cap}) async {
        asked.add(expressions);
        if (fail) {
          throw const ZanshinFfiException('jj.jj_lib_error', 'boom');
        }
        return RevsetCounts(<RevsetCount>[
          for (final String expression in expressions)
            RevsetCount(n: expression.contains('heads(foo)') ? 1 : 0, capped: false, error: null),
        ], const <ZanshinWarning>[]);
      },
    );

    expect(await reasons.reasonOf('op1', 'c1'), 'heads(foo)');
    expect(asked.single, <String>['c1 & ::(present(develop))', 'c1 & ::(heads(foo))']);

    fail = true;
    expect(await reasons.reasonOf('op2', 'c1'), isNull, reason: 'a new operation reads again; a failure is no reason');
  });

  test('invalidate re-reads the alias at the same operation (a config write writes no operation)', () async {
    var alias = 'trunk()';
    var reads = 0;
    final reasons = ImmutableReasons(
      readAlias: () async {
        reads++;
        return alias;
      },
      counts: (operation, expressions, {required cap}) async => RevsetCounts(<RevsetCount>[
        for (final String _ in expressions) const RevsetCount(n: 1, capped: false, error: null),
      ], const <ZanshinWarning>[]),
    );

    // ignore: prefer-moving-to-variable, the test asks twice to check the cache
    expect(await reasons.reasonOf('op1', 'c1'), 'trunk()');
    // ignore: prefer-moving-to-variable, the test asks twice to check the cache
    expect(await reasons.reasonOf('op1', 'c1'), 'trunk()');
    expect(reads, 1, reason: 'cached');

    alias = 'tags()';
    reasons.invalidate();
    // ignore: prefer-moving-to-variable, asks again after the cache was invalidated
    expect(await reasons.reasonOf('op1', 'c1'), 'tags()');
    expect(reads, 2);
  });
}
