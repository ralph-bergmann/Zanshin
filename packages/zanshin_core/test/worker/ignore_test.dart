// SPDX-License-Identifier: MIT

// The three ignore calls on a real worker and the real cdylib. What jj does with the rules is
// tested in crates/zanshin-jj/tests/it/ignore.rs; here every argument and field crosses.

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/envelope_zanshin.ffi_generated.dart' as fbs;
import 'package:zanshin_core/src/ffi/ignore.dart';
import 'package:zanshin_core/zanshin_core.dart';

import '../support/test_worker.dart';

void main() {
  late ZanshinWorker worker;
  late Directory tempDir;
  late RepoHandle handle;

  File file(String path) => File('${tempDir.path}/$path');

  setUp(() async {
    worker = await startTestWorker();
    tempDir = Directory.systemTemp.createTempSync('zanshin_ignore_test_');
    handle = await worker.initRepo(tempDir.path, backend: 1);
    file('build/zanshin_old.log')
      ..createSync(recursive: true)
      ..writeAsStringSync('old');
    await handle.newChange([(await handle.status()).workingCopyChangeId!]);
    file('build/zanshin_new.log').writeAsStringSync('new');
    await handle.snapshot();
  });

  tearDown(() async {
    await worker.close();
    tempDir.deleteSync(recursive: true);
  });

  test('the options cross with every place and choice', () async {
    final IgnoreOptions options = await handle.ignoreOptions('build/zanshin.new.log', folder: false);

    expect(options.targets.map((t) => t.place), IgnorePlace.values);
    expect(options.targets.take(2).map((t) => t.path), ['.gitignore', 'build/.gitignore']);
    expect(
      {for (final choice in IgnoreChoice.values) choice: options.rules[(choice, IgnorePlace.infoExclude)]},
      {
        IgnoreChoice.file: '/build/zanshin.new.log',
        IgnoreChoice.name: 'zanshin.new.log',
        IgnoreChoice.extension: '*.log',
        IgnoreChoice.doubleExtension: '*.new.log',
        IgnoreChoice.extensionHere: '/build/*.log',
        IgnoreChoice.folder: '/build/',
      },
    );
    expect(options.rules[(IgnoreChoice.folder, IgnorePlace.folder)], isNull);

    final IgnoreOptions folder = await handle.ignoreOptions('build', folder: true);
    expect(folder.rules.keys.map((key) => key.$1).toSet(), {IgnoreChoice.folder});
  });

  test('the matches cross, and the reads leave the last precondition alone', () async {
    final Precondition? before = handle.lastPrecondition;

    final List<IgnoreMatch> matches = await handle.ignoreMatches('build/x', IgnorePlace.folder, 'zanshin_*.log');
    await handle.ignoreOptions('build/x', folder: false);

    expect(matches.map((m) => (m.path, m.committed)), [
      ('build/zanshin_new.log', false),
      ('build/zanshin_old.log', true),
    ]);
    expect(
      await handle.ignoreMatches('build/x', IgnorePlace.project, '/zanshin_*.log'),
      isEmpty,
      reason: 'the place crosses: the rule holds for the root there',
    );
    expect(handle.lastPrecondition, same(before));
  });

  test('ignore writes the rule and stops tracking only the given files', () async {
    final UntrackResult result = await handle.ignore(
      'build/zanshin_new.log',
      IgnorePlace.folder,
      '*.log',
      untrack: ['build/zanshin_new.log', 'nope'],
    );

    expect(result.mutation.committed, isTrue);
    expect(result.unmatchedPaths, ['nope']);
    expect(file('build/.gitignore').readAsStringSync(), '*.log\n');
    expect(file('build/zanshin_new.log').readAsStringSync(), 'new', reason: 'it stays on disk');
    expect((await handle.fileList()).map((e) => e.path), ['build/.gitignore', 'build/zanshin_old.log']);

    final UntrackResult onlyTheRule = await handle.ignore('x', IgnorePlace.project, '/x');
    expect(onlyTheRule.mutation.committed, isFalse);
    expect(file('.gitignore').readAsStringSync(), '/x\n');
  });

  test('a refusal carries the paths and the hint, and takes the rule out', () async {
    await expectLater(
      handle.ignore('build/a', IgnorePlace.project, '/a', untrack: ['build/zanshin_new.log']),
      throwsA(
        isA<ZanshinFfiException>()
            .having((e) => e.code, 'code', 'jj.path_not_ignored')
            .having((e) => e.context, 'context', 'build/zanshin_new.log')
            .having((e) => e.hints.single, 'hint', startsWith('Files that are not ignored will be added back')),
      ),
    );
    expect(file('.gitignore').existsSync(), isFalse);
    await expectLater(
      handle.ignoreMatches('a', IgnorePlace.project, '  '),
      throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'jj.invalid_input')),
    );
  });

  test('the calls guard a closed handle, an unknown one and a NUL', () async {
    final nul = String.fromCharCode(0);
    Matcher argument(String name) => throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name));
    const IgnorePlace place = IgnorePlace.project;
    expect(() => handle.ignoreOptions('a$nul', folder: false), argument('path'));
    expect(() => handle.ignoreMatches('a$nul', place, 'a'), argument('path'));
    expect(() => handle.ignoreMatches('a', place, 'a$nul'), argument('rule'));
    expect(() => handle.ignore('a$nul', place, 'a'), argument('path'));
    expect(() => handle.ignore('a', place, 'a$nul'), argument('rule'));
    expect(() => handle.ignore('a', place, 'a', untrack: ['a$nul']), argument('untrack'));
    expect(() => zanshinIgnoreOptions(0, 'a$nul', folder: false), argument('path'));
    expect(() => zanshinIgnoreMatches(0, 'a', place, 'a$nul'), argument('rule'));
    expect(() => zanshinIgnore(0, 'a', place, 'a', ['a$nul']), argument('untrack'));

    await handle.close();
    expect(() => handle.ignoreOptions('a', folder: false), throwsA(isA<StateError>()));
    expect(() => handle.ignoreMatches('a', place, 'a'), throwsA(isA<StateError>()));
    expect(() => handle.ignore('a', place, 'a'), throwsA(isA<StateError>()));
    for (final Future<Object> Function() call in [
      () => worker.ignoreOptions(9999, 'a', folder: false),
      () => worker.ignoreMatches(9999, 'a', place, 'a'),
      () => worker.ignore(9999, 'a', place, 'a'),
    ]) {
      await expectLater(
        call(),
        throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'ffi.invalid_handle')),
      );
    }
  });

  test('a payload of another type is refused by both decoders', () {
    final Uint8List bytes = fbs.EnvelopeObjectBuilder(
      ok: true,
      dataType: fbs.PayloadTypeId.UnsignedCommits,
      data: fbs.UnsignedCommitsObjectBuilder(),
    ).toBytes();
    final Matcher refused = throwsA(isA<ZanshinFfiException>().having((e) => e.code, 'code', 'ffi.unknown'));
    expect(() => decodeIgnoreOptionsEnvelopeInternal(bytes), refused);
    expect(() => decodeIgnoreMatchesEnvelopeInternal(bytes), refused);
  });
}
