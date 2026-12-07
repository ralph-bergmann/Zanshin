// SPDX-License-Identifier: MIT

// The bridge's guards against the REAL worker isolate and the REAL cdylib: an
// interior NUL is refused on the calling side, a dispatch failure logs the
// error's type but not its text, and a reply that arrives while a handle closes
// leaves no precondition behind.
//
// JJ_CONFIG / GIT_CONFIG_GLOBAL / ZANSHIN_LOG_DIR are pinned externally by
// Makefile.toml.

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zanshin_core/src/ffi/diagnostics.dart';
import 'package:zanshin_core/src/ffi/envelope_zanshin.ffi_generated.dart' as fbs;
import 'package:zanshin_core/src/ffi/precondition.dart' show decodeEnvelopeErrorInternal;
import 'package:zanshin_core/src/ffi/working_copy_status.dart' show WorkingCopyStatus;
import 'package:zanshin_core/src/worker/repo_handle.dart';
import 'package:zanshin_core/src/worker/worker_command.dart';
import 'package:zanshin_core/src/worker/worker_response.dart';
import 'package:zanshin_core/src/worker/zanshin_worker.dart';

import '../support/test_worker.dart';

const _nul = 'a\u0000b';

final Matcher _nulRefused = throwsA(isA<ArgumentError>().having((e) => e.invalidValue, 'invalidValue', _nul));

void main() {
  late ZanshinWorker worker;
  late Directory tempDir;

  setUp(() async {
    worker = await startTestWorker();
    tempDir = Directory.systemTemp.createTempSync('zanshin_bridge_guards_test_');
  });

  tearDown(() async {
    await worker.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('an interior NUL is refused on the calling side', () {
    test('by the handle-free verbs', () async {
      await expectLater(worker.openRepo(_nul), _nulRefused);
      await expectLater(worker.detect(_nul), _nulRefused);
      await expectLater(worker.convert(_nul), _nulRefused);
    });

    test('by the handle verbs', () async {
      final RepoHandle handle = await worker.initRepo(tempDir.path, backend: 0);
      expect(() => handle.getChange(_nul), _nulRefused);
      expect(() => handle.abandon(const ['ok', _nul]), _nulRefused);
      await expectLater(worker.getChange(handle.handleId, _nul), _nulRefused);
      await expectLater(worker.abandon(handle.handleId, const [_nul]), _nulRefused);
      await handle.close();
    });
  });

  test('a dispatch failure logs the error type and the command id, never the refused value', () async {
    final String logDir = ZanshinDiagnosticsModule().zanshinDiagnostics()().logPath;
    final RepoHandle handle = await worker.initRepo(tempDir.path, backend: 0);
    final marker = 'refused-marker-${DateTime.now().microsecondsSinceEpoch}';
    final Map<String, int> before = {
      for (final MapEntry(:key, :value) in _logFiles(logDir).entries) key: value.lengthSync(),
    };

    late final int commandId;
    final WorkerResponse response = await worker.sendRaw((id) {
      commandId = id;
      // Past the calling side's guard: the worker's adapter refuses the value.
      return EditCommand(commandId: id, handleId: handle.handleId, changeId: '$marker\u0000');
    });
    final Uint8List bytes = (response as BufferResult).bytes;
    expect(decodeEnvelopeErrorInternal(fbs.Envelope(bytes)).code, 'internal.dispatch_error');

    final String logged = [
      for (final MapEntry(:key, :value) in _logFiles(logDir).entries)
        String.fromCharCodes(value.readAsBytesSync().skip(before[key] ?? 0)),
    ].join();
    final List<String> lines = logged.split('\n');
    expect(
      lines.where((line) => line.contains('dispatch error for command $commandId: ArgumentError')),
      isNotEmpty,
      reason: 'the line names the command and the error type:\n$logged',
    );
    expect(lines.where((line) => line.contains(marker)), isEmpty, reason: 'the refused value stays out of the log');
    await handle.close();
  });

  test('a verb on a closed handle throws a RepoHandleClosedError, which is a StateError', () async {
    final RepoHandle handle = await worker.initRepo(tempDir.path, backend: 0);
    await handle.close();
    expect(
      handle.status,
      throwsA(isA<RepoHandleClosedError>().having((e) => e.message, 'message', 'RepoHandle is already closed')),
    );
    // The verbs the app's ports call: each must raise exactly this type, which the app catches.
    final Map<String, Function> verbs = {
      'diffLines': () => handle.diffLines(path: 'f', start: 0, end: 1),
      'show': () => handle.show(revset: '@'),
      'opShow': handle.opShow,
      'opLog': handle.opLog,
      'bookmarks': handle.bookmarks,
      'tags': handle.tags,
      'remotes': handle.remotes,
      'gitPushRemotes': handle.gitPushRemotes,
      'gitFetchRemotes': handle.gitFetchRemotes,
      'logDefaults': handle.logDefaults,
      'revsetCounts': () => handle.revsetCounts('op', const ['@'], cap: 1),
      'commitContents': () => handle.commitContents(operationId: 'op', commitIds: const []),
      'changeActions': () => handle.changeActions('x'),
      'workspaceUpdateStale': handle.workspaceUpdateStale,
      'gitFetch': handle.gitFetch,
      'gitPush': handle.gitPush,
      'remoteChanges': () => handle.remoteChanges('origin'),
      'graphLayout': () => handle.graphLayout(revset: '@', anchors: const [], utcOffsetMin: 0),
      'diff': handle.diff,
      'findChanges': () => handle.findChanges('op', 'x', limit: 1, shortPrefixes: ''),
      'squashPlan': handle.squashPlan,
      'edit': () => handle.edit('x'),
      'describe': () => handle.describe(changeId: 'x', description: ''),
      'gitRemoteRemove': () => handle.gitRemoteRemove('origin'),
    };
    for (final MapEntry(key: name, value: call) in verbs.entries) {
      expect(call, throwsA(isA<RepoHandleClosedError>()), reason: name);
    }
  });

  test('a reply that arrives while its handle closes leaves no precondition behind', () async {
    final RepoHandle handle = await worker.initRepo(tempDir.path, backend: 0);
    final Future<WorkingCopyStatus> inFlight = handle.status();
    await handle.close();
    await inFlight;
    expect(worker.lastPreconditionOf(handle.handleId), isNull);
  });
}

/// Every `zanshin.log*` file of the tracing sink's directory, by path.
Map<String, File> _logFiles(String dir) => {
  for (final FileSystemEntity entity in Directory(dir).listSync())
    if (entity is File && entity.uri.pathSegments.last.startsWith('zanshin.log')) entity.path: entity,
};
