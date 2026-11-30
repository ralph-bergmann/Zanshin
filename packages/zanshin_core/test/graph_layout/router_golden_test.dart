// SPDX-License-Identifier: MIT

// The line router (docs/graph-layout.md §14) against its committed goldens: the full output of every
// recording at every line-gate card size and of every layout fuzz case, by FNV-1a 64 hash and byte
// length of its canonical bytes. `dart run benchmark/router_cli.dart goldens` writes them.

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zanshin_core/src/graph_layout/layout_mode.dart';
import 'package:zanshin_core/src/graph_layout/route_classes.dart';

import 'support/router_cases.dart';

void main() {
  test('every_router_case_digests_to_its_golden', () {
    final want = jsonDecode(File(routerGoldensPath).readAsStringSync()) as Map<String, Object?>;
    final Map<String, Map<String, Object>> got = routerDigests();
    expect(got.keys.where((k) => k.startsWith('fuzz ')), hasLength(200));
    expect(got, hasLength(216 + 200));
    expect(got.keys.toList(), want.keys.toList(), reason: 'the case keys, in case order');
    expect(
      [
        for (final MapEntry(:key, :value) in got.entries)
          if (!_sameDigest(value, want[key])) key,
      ],
      isEmpty,
      reason: 'routes changed; if intended, review them, then run `dart run benchmark/router_cli.dart goldens`',
    );
    expect(File(routerGoldensPath).readAsStringSync(), routerGoldensJson(got), reason: 'the file router_cli writes');
  });

  test('router_cli_goldens_rejects_an_argument_with_exit_code_2', () {
    final ProcessResult r = Process.runSync(Platform.resolvedExecutable, [
      'benchmark/router_cli.dart',
      'goldens',
      'extra',
    ]);
    expect(r.exitCode, 2);
    expect(r.stderr, contains('goldens takes no arguments'));
  });

  test('moving_one_point_changes_the_digest', () {
    final RouterRecording rec = routerRecordings(LayoutMode.compact).first;
    final g = RouteGeometry.compute(routeGrid(rec.grid, rec.parentCounts), lineGateCardSizes.first);
    final Map<String, Object> before = routeDigest(g);
    g.points[1] += 1;
    expect(routeDigest(g)['fnv1a64'], isNot(before['fnv1a64']));
    expect(routeDigest(g)['bytes'], before['bytes']);
  });
}

/// Whether the computed digest [got] equals the committed entry [want].
bool _sameDigest(Map<String, Object> got, Object? want) =>
    want is Map<String, Object?> && got['fnv1a64'] == want['fnv1a64'] && got['bytes'] == want['bytes'];
