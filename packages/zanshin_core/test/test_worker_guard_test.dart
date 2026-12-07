// SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:test/test.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

import 'support/test_worker.dart';

/// Guards that every test of this package starts a real worker through [startTestWorker]. A worker started any other
/// way under a plain `dart test` reads the developer's own jj config and writes into it.
void main() {
  group('startTestWorker', () {
    test('starts a real worker when the jj config is pinned', () async {
      final ZanshinWorker worker = await startTestWorker();
      await worker.close();
    });

    for (final (String name, Map<String, String> environment) in [
      ('is not set', const <String, String>{}),
      ('is another folder', const {'XDG_CONFIG_HOME': '/Users/dev/.config'}),
      ('is a relative path', const {'XDG_CONFIG_HOME': '../target/test-xdg-config'}),
    ]) {
      test('fails and names the pinned command when XDG_CONFIG_HOME $name', () async {
        await expectLater(
          startTestWorker(environment: environment),
          throwsA(
            isA<TestFailure>().having((failure) => failure.message, 'message', contains('cargo make test-core <path>')),
          ),
        );
      });
    }
  });

  group('the bypass matcher', () {
    test('flags a call, a tear-off and the dot shorthand', () {
      for (final source in [
        'worker = await ZanshinWorker.start();',
        'worker = await ZanshinWorker\n    .start();',
        'final start = ZanshinWorker.start;',
        'worker = await .start();',
        'Future<ZanshinWorker> start() => .start();',
        'worker = await (fresh ? .start() : other);',
        'final List<Future<ZanshinWorker>> workers = [.start()];',
        'final Set<Future<ZanshinWorker>> workers = {.start()};',
      ]) {
        expect(_bypassesHelper(source), isTrue, reason: source);
      }
    });

    test('accepts the helper, other starts and comments', () {
      for (final source in [
        'worker = await startTestWorker();',
        'stopwatch.start();',
        'timer?.start();',
        'final stopwatch = Stopwatch()..start();',
        'Text(text, textAlign: .start)',
        '  // worker = await ZanshinWorker.start();',
        '/// Like [ZanshinWorker.start].',
      ]) {
        expect(_bypassesHelper(source), isFalse, reason: source);
      }
    });
  });

  test('every test file starts a real worker through startTestWorker', () {
    const exempt = {'test/support/test_worker.dart', 'test/test_worker_guard_test.dart'};
    final found = <String>[];
    var scanned = 0;
    for (final File file in Directory('test').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || exempt.contains(file.path)) {
        continue;
      }
      scanned++;
      if (_bypassesHelper(file.readAsStringSync())) {
        found.add(file.path);
      }
    }
    found.sort();
    expect(scanned, greaterThan(0), reason: 'the scan found no Dart file under ${Directory.current.path}/test');
    expect(
      found,
      isEmpty,
      reason: 'start a real worker with startTestWorker (test/support/test_worker.dart):\n${found.join('\n')}',
    );
  });
}

final _lineComment = RegExp(r'^\s*//.*$', multiLine: true);

/// `ZanshinWorker.start`, called or torn off, and the dot shorthand `.start(`, which names no class.
final _workerStart = RegExp(
  r'\bZanshinWorker\s*\.\s*start\b|(?:\bawait|\breturn|[=(,:>\[{]|\?\s)\s*\.\s*start\s*\(',
);

/// Whether [source] starts a real worker itself.
bool _bypassesHelper(String source) => _workerStart.hasMatch(source.replaceAll(_lineComment, ''));
