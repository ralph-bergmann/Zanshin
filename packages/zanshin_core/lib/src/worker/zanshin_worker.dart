// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../ffi/bookmark.dart' as repo_ffi_bookmarks;
import '../ffi/bookmark_ops.dart' as repo_ffi_bookmark_ops;
import '../ffi/change.dart' as repo_ffi_change;
import '../ffi/commit.dart' as repo_ffi_commit;
import '../ffi/commit_content.dart' as repo_ffi_commit_contents;
import '../ffi/commit_views.dart' as repo_ffi_commit_views;
import '../ffi/config.dart' as repo_ffi_config;
import '../ffi/diff.dart' as repo_ffi_diff;
import '../ffi/diffedit.dart' as repo_ffi_diffedit;
import '../ffi/drop_actions.dart' as repo_ffi_drop_actions;
// Alias avoids name collision with repo_handle.dart's RepoHandle wrapper.
import '../ffi/envelope_zanshin.ffi_generated.dart' as fbs;
import '../ffi/ffi_buffer.dart' show FfiBuffer;
import '../ffi/file.dart' as repo_ffi_file;
import '../ffi/file_ops.dart' as repo_ffi_file_ops;
import '../ffi/git.dart' as repo_ffi_git;
import '../ffi/git_fetch_result.dart' as repo_ffi_fetch;
import '../ffi/git_push_result.dart' as repo_ffi_push;
import '../ffi/graph_topology_view.dart' as repo_ffi_graph;
import '../ffi/ignore.dart' as repo_ffi_ignore;
import '../ffi/log_defaults.dart' as repo_ffi_log_defaults;
import '../ffi/log_forwarder.dart';
import '../ffi/metaedit_duplicate_fix.dart' as repo_ffi_metaedit_duplicate_fix;
import '../ffi/movement_targets.dart' as repo_ffi_movement;
import '../ffi/mutation_result.dart' as repo_ffi_mutate;
import '../ffi/operation.dart' as repo_ffi_op_log;
import '../ffi/precondition.dart' as repo_ffi_precondition;
import '../ffi/rebase.dart' as repo_ffi_rebase;
import '../ffi/remote.dart' as repo_ffi_remotes;
import '../ffi/repo.dart' as repo_ffi;
import '../ffi/repo_detect_result.dart' as repo_ffi_detect;
import '../ffi/request_bytes.dart';
import '../ffi/resolve_list.dart' as repo_ffi_resolve;
import '../ffi/revert.dart' as repo_ffi_revert;
import '../ffi/revset_search.dart' as repo_ffi_revset_search;
import '../ffi/selected_tree.dart' as repo_ffi_select_tree;
import '../ffi/squash_split.dart' as repo_ffi_squash_split;
import '../ffi/tag.dart' as repo_ffi_tags;
import '../ffi/working_copy_status.dart' as repo_ffi_status;
import '../ffi/workspace.dart' as repo_ffi_workspace;
import '../ffi/zanshin_raw_event.dart'
    show
        RawOpHeadsChangedEvent,
        RawProgressEvent,
        RawWatchErrorEvent,
        RawWorkingCopyHeartbeatEvent,
        ZanshinRawEvent,
        closeEventSink,
        registerEventSink,
        unregisterEventSink;
import '../ffi/zanshin_warning.dart';
import '../graph_layout/graph_grid_view.dart' show GraphGridView;
import '../graph_layout/layout_input.dart' show maxUtcOffsetMin;
import '../graph_layout/layout_mode.dart' show LayoutContractException, LayoutMode;
import '../graph_layout/layout_reply.dart' show decodeGraphLayoutReplyInternal, layOutTopology;
import '../void_callback.dart';

import 'command_correlator.dart';
import 'network_operation.dart';
import 'repo_event.dart';
import 'repo_handle.dart';
import 'worker_command.dart';
import 'worker_response.dart';

final _log = Logger('zanshin.worker');

// Bootstrap record: all SendPorts the worker needs to communicate with main,
// plus two test-only fault-injection flags (3.9-regression tests, AC 15a/15b;
// always false in production — threaded through because a worker isolate's
// entry point can only receive its initial state via this one message).
typedef _WorkerInit = (SendPort, SendPort, SendPort, bool, bool);

/// Builds a command that carries [commandId], the id its reply answers to.
typedef WorkerCommandBuild = WorkerCommand Function(int commandId);

/// The main-isolate interface to the single long-running worker isolate
/// (AR-AD-4, Story 3.9).
///
/// Spawn via [ZanshinWorker.start]; shut down via [close]. The worker owns all
/// FFI handles for app lifetime — raw pointers never leave the worker (Model A).
///
/// Every command's result exposes the call's `warnings` (Story 9.32) — the jj
/// CLI's `Warning: …` blocks as [ZanshinWarning]s, in the CLI's print order,
/// empty when there were none. A list result is a [WarnedList]; a result that
/// was a bare `String` or `void` is a small class carrying the value and the
/// warnings. The creations — [initRepo], [cloneRepo] and [convert] — return a
/// [CreatedRepoHandle]: a [RepoHandle] that also carries the creating call's
/// warnings and, for [convert], its snapshot report (Story 9.33); [openRepo]
/// returns an [OpenedRepoHandle] carrying the warnings of the jj CLI's start-up
/// secure-config fix-up (Story 9.37). Two kinds of member carry none:
/// [closeRepo] and [close] (lifecycle, no CLI counterpart); and [events] (a
/// stream, not a command).
///
/// A failed command throws [ZanshinFfiException], which carries the error
/// envelope's report the same way for every command (Story 9.35): its
/// `warnings` and its `precondition` (the PARTIAL pre-verb snapshot report).
class ZanshinWorker {
  ZanshinWorker._({
    required this._commandPort,
    required this._responsePort,
    required this._eventPort,
    required this._exitPort,
    required this._errorPort,
    required this._isolate,
    required this._correlator,
  });

  // Max wait for the worker's startup handshake before treating the spawn as
  // failed (guards against a worker that dies during init before its send).
  static const _handshakeTimeout = Duration(seconds: 10);

  // Max wait for the worker's ShutdownCommand ack before the kill() backstop
  // fires unconditionally (Story 3.6 graceful-shutdown protocol).
  static const _shutdownAckTimeout = Duration(seconds: 5);

  /// Spawn the worker isolate and return when it is ready to accept commands.
  ///
  /// If [Isolate.spawn] throws, the returned [Future] completes with the error
  /// (AC-12). The bootstrap fallback for this path uses `dart:developer` since
  /// FFI logging is not yet available at spawn time.
  ///
  /// [failBeforeHandshake] and [throwAsyncErrorAfterHandshake] are test-only
  /// fault-injection hooks for the two Story 3.9 regression tests (AC 15a/15b)
  /// that this story's pre-handshake event-sink registration and shutdown
  /// protocol organically re-enable; production callers never set them.
  static Future<ZanshinWorker> start({
    @visibleForTesting bool failBeforeHandshake = false,
    @visibleForTesting bool throwAsyncErrorAfterHandshake = false,
  }) async {
    final ports = _StartupPorts();
    final Isolate isolate = await _spawn(ports, failBeforeHandshake, throwAsyncErrorAfterHandshake);

    // Resolve the handshake by racing the worker's command-port message against
    // early worker death (exit/error) and a timeout. Without the race, a crash
    // before `bootstrapSP.send` would leave `bootstrap` with no message and
    // hang start() — and therefore app boot — forever.
    final handshake = Completer<SendPort>();
    final ReceivePort bootstrap = ports.bootstrap;
    final StreamSubscription<dynamic> bootstrapSub = bootstrap.listen((msg) {
      if (!handshake.isCompleted) {
        handshake.complete(msg! as SendPort);
      }
    });
    final StreamSubscription<dynamic> exitSub = ports.exit.listen((_) {
      if (!handshake.isCompleted) {
        handshake.completeError(
          StateError('Worker isolate exited before handshake'),
        );
      }
    });
    final StreamSubscription<dynamic> errorSub = ports.error.listen((msg) {
      if (!handshake.isCompleted) {
        handshake.completeError(
          StateError('Worker isolate error before handshake: ${_workerError(msg)}'),
        );
      }
    });

    final SendPort commandPort;
    try {
      commandPort = await handshake.future.timeout(_handshakeTimeout);
    } catch (e, st) {
      await _abortStartup(isolate, ports, [bootstrapSub, exitSub, errorSub], e, st);
      rethrow;
    }

    // Handshake done. Drop the bootstrap channel and repoint the exit/error
    // subscriptions at the permanent death handler. ReceivePort is
    // single-subscription, so we swap onData rather than re-listen. No await
    // between here and the repoint, so no death event can slip past the stale
    // handshake handlers.
    unawaited(bootstrapSub.cancel());
    bootstrap.close();
    return _wireUp(commandPort, ports, isolate, exitSub, errorSub);
  }

  /// Spawns the worker isolate and attaches its exit and error listeners.
  static Future<Isolate> _spawn(
    _StartupPorts ports,
    bool failBeforeHandshake,
    bool throwAsyncErrorAfterHandshake,
  ) async {
    final Isolate isolate;
    try {
      isolate = await Isolate.spawn<_WorkerInit>(
        _workerEntry,
        (
          ports.bootstrap.sendPort,
          ports.response.sendPort,
          ports.event.sendPort,
          failBeforeHandshake,
          throwAsyncErrorAfterHandshake,
        ),
        debugName: 'ZanshinWorker',
        errorsAreFatal: false,
      );
    } catch (e, st) {
      ports.closeAll();
      developer.log(
        'ZanshinWorker: Isolate.spawn failed: $e',
        name: 'zanshin.worker',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }

    // errorsAreFatal:false routes a worker init crash to the error listener;
    // addOnExitListener routes a clean early exit. Attach both before the
    // handshake so neither can be missed.
    isolate
      ..addOnExitListener(ports.exit.sendPort)
      ..addErrorListener(ports.error.sendPort);
    return isolate;
  }

  /// Tears a failed startup down: cancels [subscriptions] in order, kills the
  /// isolate and closes every port.
  static Future<void> _abortStartup(
    Isolate isolate,
    _StartupPorts ports,
    List<StreamSubscription<dynamic>> subscriptions,
    Object e,
    StackTrace st,
  ) async {
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    isolate.kill(priority: Isolate.immediate);
    ports.closeAll();
    developer.log(
      'ZanshinWorker: worker failed during startup: $e',
      name: 'zanshin.worker',
      error: e,
      stackTrace: st,
    );
  }

  /// Builds the live worker on the handshaken [commandPort] and repoints the
  /// exit/error subscriptions at its death handler.
  static ZanshinWorker _wireUp(
    SendPort commandPort,
    _StartupPorts ports,
    Isolate isolate,
    StreamSubscription<dynamic> exitSub,
    StreamSubscription<dynamic> errorSub,
  ) {
    final correlator = CommandCorrelator();
    final worker = ZanshinWorker._(
      commandPort: commandPort,
      responsePort: ports.response,
      eventPort: ports.event,
      exitPort: ports.exit,
      errorPort: ports.error,
      isolate: isolate,
      correlator: correlator,
    );

    exitSub.onData((_) {
      worker._onExitEvent();
    });
    errorSub.onData((msg) {
      worker._onWorkerDeath(
        StateError('Worker isolate error: ${_workerError(msg)}'),
      );
    });
    worker
      .._responseSub = ports.response.listen(worker._onResponse)
      .._eventSub = ports.event.listen(worker._onEvent)
      .._exitSub = exitSub
      .._errorSub = errorSub;

    return worker;
  }

  // addErrorListener delivers [errorString, stackTraceString]; pull out the
  // error object (or fall back to the raw message).
  static Object _workerError(dynamic msg) =>
      (msg is List<dynamic> && msg.isNotEmpty) ? (msg[0] as Object) : msg as Object;

  /// The calling-side guard of [moveWorkingCopy] and [movementTargets]: the
  /// CLI's `[OFFSET]` is a `u64`, so a negative one never reaches the wire.
  static void _rejectNegativeOffset(int? offset) {
    if (offset != null && offset < 0) {
      throw ArgumentError.value(offset, 'offset', 'must not be negative');
    }
  }

  /// The calling-side interior-NUL guard of [gitPush].
  static void _rejectPushNuls(
    List<String>? remotes,
    List<String> bookmarks,
    List<String> tags,
    List<String> revisions,
    List<String> changes,
    List<String> named,
    List<String> options,
    List<String> trackBookmarks,
    List<String> trackTags,
  ) {
    rejectInteriorNuls(remotes ?? const [], 'remotes');
    rejectInteriorNuls(bookmarks, 'bookmarks');
    rejectInteriorNuls(tags, 'tags');
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls(changes, 'changes');
    rejectInteriorNuls(named, 'named');
    rejectInteriorNuls(options, 'options');
    rejectInteriorNuls(trackBookmarks, 'trackBookmarks');
    rejectInteriorNuls(trackTags, 'trackTags');
  }

  /// The calling-side interior-NUL guard of [squash] and [squashPlan].
  static void _rejectSquashNuls(
    String? revision,
    List<String> from,
    String? into,
    List<String> paths,
    List<String>? message,
  ) {
    rejectInteriorNul(revision, 'revision');
    rejectInteriorNuls(from, 'from');
    rejectInteriorNul(into, 'into');
    rejectInteriorNuls(paths, 'paths');
    rejectInteriorNuls(message ?? const [], 'message');
  }

  /// The calling-side NUL guard for a [repo_ffi_config.ConfigFileTarget]'s path.
  static void _rejectTargetNul(repo_ffi_config.ConfigTarget target) {
    if (target case repo_ffi_config.ConfigFileTarget(:final path)) {
      rejectInteriorNul(path, 'path');
    }
  }

  final SendPort _commandPort;
  // Main's receive end for worker responses.
  final ReceivePort _responsePort;
  // Watcher/progress events (Story 3.6), demuxed to handleId by the worker.
  final ReceivePort _eventPort;
  // For detecting unexpected worker death via addOnExitListener.
  final ReceivePort _exitPort;
  // For detecting worker errors via addErrorListener.
  final ReceivePort _errorPort;
  final Isolate _isolate;
  final CommandCorrelator _correlator;
  final _eventsController = StreamController<RepoEvent>.broadcast();
  // Completed by [_onExitEvent] when the worker isolate's exit event arrives;
  // [_teardown] defers closing _exitPort until then (see [workerExited]).
  final _exited = Completer<void>();

  // The handle id of a STARTED network call, by its command id (Story 9.52) —
  // what its NetworkOperation's progress filters on; absent while it is queued.
  final Map<int, int> _announcedHandles = {};

  // Latest pre-verb snapshot report per handle id (Story 9.26); dropped on close.
  final Map<int, repo_ffi_precondition.Precondition> _lastPreconditions = {};

  var _closed = false;
  // Memoized by [close] so concurrent/repeated callers all await the SAME
  // in-progress shutdown instead of an instantly-completed no-op future.
  Future<void>? _closeFuture;

  // Held to satisfy cancel_subscriptions lint; cancelled in _teardown.
  StreamSubscription<dynamic>? _responseSub;
  StreamSubscription<dynamic>? _eventSub;
  StreamSubscription<dynamic>? _exitSub;
  StreamSubscription<dynamic>? _errorSub;

  /// Watcher/progress events (Story 3.6), demuxed to `handleId` by the worker.
  ///
  /// Broadcast: subscribe any number of times. Completes when the worker
  /// isolate shuts down (graceful [close] or unexpected death).
  Stream<RepoEvent> get events => _eventsController.stream;

  /// Completes when the worker isolate's exit event has been observed — i.e.
  /// the isolate is actually GONE, not merely marked closed.
  ///
  /// Test hook (AC 15/15b evidence): both the graceful [close] backstop and
  /// [_onWorkerDeath] kill the isolate; the exit event is the observable proof.
  @visibleForTesting
  Future<void> get workerExited => _exited.future;

  /// Open an existing jj repository at [path].
  ///
  /// Returns an [OpenedRepoHandle] with `handleId` as a small dense integer
  /// (first is `0`). Opening runs the jj CLI's start-up secure-config fix-up
  /// (Story 9.37); its one-shot notices — `jj.config_migrated`,
  /// `jj.config_copied`, `jj.config_regenerated` — are the handle's `warnings`,
  /// and ride a refusal's [ZanshinFfiException] too. Throws
  /// [ZanshinFfiException] on FFI errors (`jj.repo_not_found` /
  /// `jj.path_not_found`). Throws [StateError] synchronously after [close].
  /// Throws [ArgumentError] if [path] contains an interior NUL (U+0000).
  Future<OpenedRepoHandle> openRepo(String path) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    final WorkerResponse response = await _sendCommand(
      OpenRepoCommand(commandId: _correlator.allocateId(), path: path),
    );
    switch (response) {
      case HandleResult(:final int handleId, :final Uint8List bytes):
        final List<ZanshinWarning> warnings = repo_ffi_precondition.decodeCreationReportInternal(bytes).warnings;
        return OpenedRepoHandle(this, handleId, warnings: warnings);
      case BufferResult(:final Uint8List bytes):
        throw _envelopeToException(bytes);
      case TransferResult():
        throw StateError('openRepo received TransferResult — only GraphTopologyCommand replies with one');
      case GraphLayoutResult():
        throw StateError('openRepo received GraphLayoutResult — only GraphLayoutCommand replies with one');
    }
  }

  /// Initialise a new jj repository at [path] (Story 9.20: `jj git init` for
  /// [backend] `1`, a native workspace for `0`).
  ///
  /// [colocate] / [noColocate] are the CLI's flags (both is
  /// `jj.invalid_input`); neither = the `git.colocate` config, whose builtin
  /// default colocates. [objectHash] is `--object-hash`. A git init creates a
  /// missing [path] (one level), refuses a directory holding `.git/` with
  /// [noColocate] (`jj.git_repo_exists`) and turns it into a colocated
  /// workspace otherwise. The returned handle's `warnings` are the init's —
  /// the start-up environment's alias-table and `immutable_heads()` warnings,
  /// then the colocated finish's (Story 9.33); its `precondition` is `null`
  /// unless an init over `.git/` imported refs.
  ///
  /// A refused init throws [ZanshinFfiException] carrying its warnings. A
  /// failure is not rolled back: the disk is as `jj git init` leaves it, and
  /// the exception's `leftBehind` names, outermost first, the destination the
  /// call created, the `.jj/` it created and — for a new colocated init — the
  /// `.git/` it created (Story 9.58), each while it still
  /// exists — empty for a refusal that wrote nothing — so the UI can offer to
  /// remove them. A `watcher.io_error` comes after a successful init: the
  /// repository is complete, `leftBehind` is empty, and it can be opened
  /// again.
  ///
  /// Throws [ArgumentError] if [path] contains an interior NUL (U+0000) or
  /// [backend] is not `0`/`1`.
  Future<CreatedRepoHandle> initRepo(
    String path, {
    required int backend,
    bool colocate = false,
    bool noColocate = false,
    repo_ffi.ObjectHash? objectHash,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    if (backend != 0 && backend != 1) {
      throw ArgumentError.value(backend, 'backend', 'must be 0 (native) or 1 (git)');
    }
    final WorkerResponse response = await _sendCommand(
      InitRepoCommand(
        commandId: _correlator.allocateId(),
        path: path,
        backend: backend,
        colocate: colocate,
        noColocate: noColocate,
        objectHash: objectHash,
      ),
    );
    return _createdOrThrow(response);
  }

  /// Clone the Git repository at [source] into [destination] — the CLI's
  /// `jj git clone` (Story 9.20).
  ///
  /// [destination] must be missing or an empty directory
  /// (`jj.destination_not_empty` otherwise, before anything is created).
  /// [remoteName] is `--remote` (`null` = `origin`), [colocate] / [noColocate]
  /// the CLI's flags (neither = `git.colocate`), [depth] `--depth`,
  /// [branches] / [tags] the `-b` / `-t` patterns (`null` = not given),
  /// [objectHash] `--object-hash`. Like the CLI the clone writes three
  /// operations — add the remote, fetch, check out the working branch (the
  /// first exact [branches] name the remote has, else its default branch) — and
  /// the repo presets (`trunk()`, the remote's fetch patterns).
  ///
  /// The returned handle's `warnings` are the clone's, in the jj CLI's order:
  /// the start-up environment's (twice, as the CLI loads it twice),
  /// `jj.clone_branches_unmatched`, `jj.git_import_failed`, then
  /// `jj.identity_missing` once per operation when `user.name`/`user.email` is
  /// empty. A refused clone (`jj.invalid_input`, `jj.destination_not_empty`,
  /// `jj.network_error`, `jj.cancelled`, `jj.jj_lib_error`, `jj.config_error`,
  /// `watcher.io_error`) throws [ZanshinFfiException] carrying the clone's
  /// warnings (Story 9.35) — including `jj.clone_cleanup_failed`, which only an
  /// error envelope carries. A `watcher.io_error` comes after a successful
  /// clone: the repository is complete, `leftBehind` is empty, and it can be
  /// opened again. Progress rides [events] as `operation: "clone"`, under the
  /// handle id the clone gets.
  ///
  /// Returns a [NetworkOperation] (Story 9.52): the clone runs on a helper
  /// isolate, so its `progress` arrives while `result` is pending, and
  /// `cancel()` stops it — `result` then throws `jj.cancelled`, and what the
  /// clone created is removed (a pre-existing empty [destination] stays).
  ///
  /// Throws [ArgumentError] synchronously if a string contains an interior NUL
  /// (U+0000) or [depth] is not in `1..0xFFFFFFFF` (the wire's `uint32`). After
  /// [close] the `result` completes with a [StateError].
  NetworkOperation<CreatedRepoHandle> cloneRepo({
    required String source,
    required String destination,
    String? remoteName,
    bool colocate = false,
    bool noColocate = false,
    int? depth,
    List<String>? branches,
    List<String>? tags,
    repo_ffi.ObjectHash? objectHash,
  }) {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(source, 'source');
    rejectInteriorNul(destination, 'destination');
    rejectInteriorNul(remoteName, 'remoteName');
    rejectInteriorNuls(branches ?? const [], 'branches');
    rejectInteriorNuls(tags ?? const [], 'tags');
    if (depth != null && depth <= 0) {
      throw ArgumentError.value(depth, 'depth', 'must be positive');
    }
    if (depth != null && depth > 0xFFFFFFFF) {
      throw ArgumentError.value(depth, 'depth', 'must fit in 32 bits');
    }
    final int commandId = _correlator.allocateId();
    return _networkOperation(
      commandId: commandId,
      operation: 'clone',
      handleId: () => _announcedHandles[commandId],
      start: () => _sendCommand(
        CloneRepoCommand(
          commandId: commandId,
          source: source,
          destination: destination,
          remoteName: remoteName,
          colocate: colocate,
          noColocate: noColocate,
          depth: depth,
          branches: branches,
          tags: tags,
          objectHash: objectHash,
        ),
      ).then(_createdOrThrow),
    );
  }

  /// Generic path for read commands (Story 3.4b).
  ///
  /// Sends [cmd] to the worker and returns the raw `Envelope` bytes for the
  /// caller to decode via the generated FlatBuffers accessors.
  ///
  /// Throws [StateError] (`'Worker is closed'`) synchronously after [close].
  ///
  /// This is also the ONE choke point that records a handle-scoped reply's
  /// `Envelope.precondition` (Story 9.26) — ok or error — for
  /// [lastPreconditionOf]; a reply without one (a verb that runs no pre-verb
  /// snapshot, or a refusal before Rust was reached) leaves the last one standing.
  Future<Uint8List> send(WorkerCommand cmd) async {
    final WorkerResponse response = await _sendCommand(cmd);
    return switch (response) {
      BufferResult(:final Uint8List bytes) => _recordPrecondition(cmd, bytes),
      // The graph topology's one-copy reply (Story 4.12): materialize() hands the
      // bytes over without a further copy.
      TransferResult(:final TransferableTypedData data) => _recordPrecondition(cmd, data.materialize().asUint8List()),
      HandleResult() => throw StateError('send() received HandleResult — use openRepo/initRepo/cloneRepo'),
      GraphLayoutResult() => throw StateError('send() received GraphLayoutResult — use graphLayout'),
    };
  }

  /// Sends the command [build] makes from a fresh command id and returns the
  /// worker's raw reply, without decoding it or recording its precondition.
  ///
  /// Test hook (Story 4.12): the only way to observe WHICH response type crossed
  /// the isolate boundary — a materialized `TransferableTypedData` and a
  /// `SendPort` copy are indistinguishable once decoded.
  @visibleForTesting
  Future<WorkerResponse> sendRaw(WorkerCommandBuild build) => _sendCommand(build(_correlator.allocateId()));

  /// The pre-verb snapshot report (Story 9.26) of the latest reply for
  /// [handleId] that carried one, or `null` when none has yet. See
  /// [RepoHandle.lastPrecondition].
  repo_ffi_precondition.Precondition? lastPreconditionOf(int handleId) => _lastPreconditions[handleId];

  /// Close the worker isolate and fail all in-flight commands.
  ///
  /// Idempotent: repeated calls return the SAME in-progress future, so every
  /// caller — including the app's `onExitRequested` hook — awaits actual
  /// shutdown completion. Called by [ZanshinWorker] users and (indirectly) by
  /// [RepoHandle]'s Dart [Finalizer].
  ///
  /// Runs the Story 3.6 graceful-shutdown protocol: sends a [ShutdownCommand]
  /// the worker uses to close every open repo (joining each session's Rust
  /// dispatch thread), unregister the event sink, and close its
  /// `NativeCallable` — in that order, so no callback can ever fire after a
  /// closed callable (`NativeCallable.listener`'s close-then-invoke clause is
  /// undefined behaviour, api.dart.dev). Waits for the worker's ack up to
  /// [_shutdownAckTimeout]; ack or timeout, [Isolate.kill] then runs
  /// unconditionally as a backstop, exactly as before this story.
  Future<void> close() {
    final Future<void>? inProgress = _closeFuture;
    if (inProgress != null) {
      return inProgress;
    }
    if (_closed) {
      // _onWorkerDeath already tore everything down — nothing left to await.
      return Future.value();
    }
    return _closeFuture = _doClose();
  }

  /// Close the repository identified by [handleId] on the worker side.
  ///
  /// Called by [RepoHandle.close] and its Dart [Finalizer]. Returns silently
  /// when the worker is already closed (caller swallows [StateError]); a
  /// genuine `ffi.invalid_handle` surfaces as [ZanshinFfiException].
  Future<void> closeRepo(int handleId) async {
    if (_closed) {
      return;
    }
    _lastPreconditions.remove(handleId);
    final WorkerResponse response = await _sendCommand(
      CloseRepoCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    // Replies are FIFO: every reply sent before the close is in by now, and one
    // of them may have recorded a precondition again.
    _lastPreconditions.remove(handleId);
    switch (response) {
      case BufferResult(:final Uint8List bytes):
        final env = fbs.Envelope(bytes);
        if (!env.ok) {
          throw repo_ffi_precondition.decodeEnvelopeErrorInternal(env);
        }
      case HandleResult():
        // Should never happen for a close command — no action needed.
        break;
      case TransferResult():
        throw StateError('closeRepo received TransferResult — only GraphTopologyCommand replies with one');
      case GraphLayoutResult():
        throw StateError('closeRepo received GraphLayoutResult — only GraphLayoutCommand replies with one');
    }
  }

  /// Read the working-copy status for the repo identified by [handleId].
  ///
  /// Sends a [StatusCommand] via the existing [send] path and decodes the
  /// returned FlatBuffers `Envelope<Status>` bytes into a `WorkingCopyStatus`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`); a workspace without @ is no error — both change ids
  /// are then `null`. Completes with a [StateError] after [close] (this
  /// method is `async`, so the close-guard error is delivered via the Future).
  Future<repo_ffi_status.WorkingCopyStatus> status(int handleId) async {
    final Uint8List bytes = await send(
      StatusCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_status.decodeStatusEnvelopeInternal(bytes);
  }

  /// Read full change metadata for [changeId] in the repo identified by [handleId].
  ///
  /// Sends a [GetChangeCommand] via the existing [send] path and decodes the
  /// returned FlatBuffers `Envelope<Change>` bytes into a [repo_ffi_change.Change].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.change_not_found`). Completes with a [StateError] after [close] (this
  /// method is `async`, so the close-guard error is delivered via the Future).
  /// Throws [ArgumentError] if [changeId] contains an interior NUL (U+0000).
  Future<repo_ffi_change.Change> getChange(int handleId, String changeId) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(changeId, 'changeId');
    final Uint8List bytes = await send(
      GetChangeCommand(commandId: _correlator.allocateId(), handleId: handleId, changeId: changeId),
    );
    return repo_ffi_change.decodeChangeEnvelopeInternal(bytes);
  }

  /// Read the whole revset's index-only graph topology in the repo identified by
  /// [handleId] (Story 4.12): every node of [revset] in `jj log` order with its
  /// ids, flags, prefix lengths, parent count, edges, refs and working copies,
  /// the node indices each of [anchors] selects, `|all()|`, and — with
  /// [withTimestamps] — every non-root committer timestamp.
  ///
  /// Every argument is a caller pass-through (FR-JJ-17; `RepoHandle.graphTopology`
  /// pre-fills [prioritize] and [shortPrefixes]). The call runs the pre-verb
  /// snapshot (recorded for [lastPreconditionOf]) and re-derives from head;
  /// nothing is cached here or in Rust (ADR-0002) — re-request when [events]
  /// reports an `OpHeadsChangedEvent`.
  ///
  /// Sends a [GraphTopologyCommand]; its reply crosses the isolate boundary
  /// with ONE copy (a `TransferResult`) and is read through the returned
  /// [repo_ffi_graph.GraphTopologyView], which owns its bytes.
  ///
  /// Throws [ArgumentError] if [revset], [prioritize], [shortPrefixes] or an
  /// anchor contains an interior NUL (U+0000). Throws [ZanshinFfiException] on
  /// FFI errors (e.g. `ffi.invalid_handle`, `jj.revset_parse_error`,
  /// `jj.revset_resolution_error`, `jj.jj_lib_error`; full list: `docs/ffi-abi.md`
  /// § `zanshin_graph_topology`). Completes with a [StateError] after [close];
  /// the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.graphTopology].
  Future<repo_ffi_graph.GraphTopologyView> graphTopology(
    int handleId, {
    required String revset,
    required String prioritize,
    required String shortPrefixes,
    required List<String> anchors,
    required bool withTimestamps,
  }) async {
    // WHY here and not only in the adapter: the adapter runs in the WORKER
    // isolate, where a throw comes back as `internal.dispatch_error` rather than
    // the documented [ArgumentError] (same rule as [commitContents]).
    rejectInteriorNul(revset, 'revset');
    rejectInteriorNul(prioritize, 'prioritize');
    rejectInteriorNul(shortPrefixes, 'shortPrefixes');
    rejectInteriorNuls(anchors, 'anchors');
    final Uint8List bytes = await send(
      GraphTopologyCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revset: revset,
        prioritize: prioritize,
        shortPrefixes: shortPrefixes,
        anchors: anchors,
        withTimestamps: withTimestamps,
      ),
    );
    return repo_ffi_graph.GraphTopologyView.fromEnvelope(bytes);
  }

  /// Lay out the whole revset's graph in the repo identified by [handleId] (Story 4.11): the
  /// topology of [graphTopology] — re-derived from head on every call, with timestamps in every
  /// mode (the node day keys need them) — laid out by the Dart layout engine on the worker isolate
  /// (docs/graph-layout.md).
  ///
  /// Every argument is a caller pass-through (FR-JJ-17; `RepoHandle.graphLayout` pre-fills all
  /// but [revset], [anchors] and [utcOffsetMin]). The call runs the topology call's pre-verb
  /// snapshot, recorded for [lastPreconditionOf]; its warnings are the returned topology's.
  /// Nothing is kept in the worker between commands (ADR-0002). The reply crosses the isolate
  /// boundary as one copy of the topology and one of the grid (`GraphLayoutResult`); both views
  /// own their bytes.
  ///
  /// With [stacks] (Story 4.13) the layout groups linear runs into stack nodes (docs/graph-layout.md
  /// §4.8): [expandedKeys], [collapsedKeys] and [keepOpenKeys] resolve against the topology in the
  /// worker, and the grid has format version 2. With [stacks] false the key lists are ignored.
  ///
  /// Throws [ArgumentError] — before anything is sent — if [revset], [prioritize],
  /// [shortPrefixes] or an anchor contains an interior NUL (U+0000) or if [utcOffsetMin] is not
  /// within ±1440. Throws [ZanshinFfiException] on the topology call's
  /// errors (e.g. `ffi.invalid_handle`, `jj.revset_parse_error`; full list: `docs/ffi-abi.md`
  /// § `zanshin_graph_topology`) and [LayoutContractException] when the topology's values break
  /// a contract rule of docs/graph-layout.md §2. Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by [RepoHandle.graphLayout].
  Future<({repo_ffi_graph.GraphTopologyView topology, GraphGridView grid})> graphLayout(
    int handleId, {
    required String revset,
    required String prioritize,
    required String shortPrefixes,
    required List<String> anchors,
    required LayoutMode mode,
    required int utcOffsetMin,
    required bool stacks,
    required List<String> expandedKeys,
    required List<String> collapsedKeys,
    required List<String> keepOpenKeys,
  }) async {
    // WHY here: the worker isolate would report a throw as `internal.dispatch_error` (same rule as
    // [graphTopology]).
    rejectInteriorNul(revset, 'revset');
    rejectInteriorNul(prioritize, 'prioritize');
    rejectInteriorNul(shortPrefixes, 'shortPrefixes');
    rejectInteriorNuls(anchors, 'anchors');
    RangeError.checkValueInInterval(utcOffsetMin, -maxUtcOffsetMin, maxUtcOffsetMin, 'utcOffsetMin');
    final cmd = GraphLayoutCommand(
      commandId: _correlator.allocateId(),
      handleId: handleId,
      revset: revset,
      prioritize: prioritize,
      shortPrefixes: shortPrefixes,
      anchors: anchors,
      mode: mode,
      utcOffsetMin: utcOffsetMin,
      stacks: stacks,
      expandedKeys: expandedKeys,
      collapsedKeys: collapsedKeys,
      keepOpenKeys: keepOpenKeys,
    );
    final WorkerResponse response = await _sendCommand(cmd);
    switch (response) {
      case GraphLayoutResult(:final TransferableTypedData topology):
        // materialize() hands the one copy over without a further one.
        final Uint8List bytes = _recordPrecondition(cmd, topology.materialize().asUint8List());
        return decodeGraphLayoutReplyInternal(bytes, response);
      case BufferResult(:final Uint8List bytes):
        throw _envelopeToException(_recordPrecondition(cmd, bytes));
      case HandleResult():
        throw StateError('graphLayout received HandleResult');
      case TransferResult():
        throw StateError('graphLayout received TransferResult — only GraphTopologyCommand replies with one');
    }
  }

  /// Read the operation log for the repo identified by [handleId].
  ///
  /// `limit < 0` returns all operations; `limit >= 0` returns at most [limit]
  /// most-recent operations. Sends an [OpLogCommand] via [send] and decodes the
  /// returned FlatBuffers `Envelope<OpLog>` bytes into a `List<Operation>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close].
  /// The close-guard [StateError] is delivered synchronously by [RepoHandle.opLog].
  Future<WarnedList<repo_ffi_op_log.Operation>> opLog(int handleId, int limit) async {
    final Uint8List bytes = await send(
      OpLogCommand(commandId: _correlator.allocateId(), handleId: handleId, limit: limit),
    );
    return repo_ffi_op_log.decodeOpLogEnvelopeInternal(bytes);
  }

  /// Read the bookmarks of the repo identified by [handleId] — the rows
  /// `jj bookmark list` prints for the given arguments, in its order, with their
  /// tracking facts (Stories 9.29 and 9.19). See [RepoHandle.bookmarks].
  ///
  /// Sends a [BookmarksCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<Bookmarks>` bytes into a `List<Bookmark>`.
  ///
  /// Throws [ArgumentError] if any pattern or revset contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.revset_parse_error`,
  /// `jj.config_error`, `jj.jj_lib_error`). Completes with a [StateError] after
  /// [close]. The close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.bookmarks].
  Future<WarnedList<repo_ffi_bookmarks.Bookmark>> bookmarks(
    int handleId, {
    List<String> names = const [],
    List<String> revisions = const [],
    List<String> remotes = const [],
    bool allRemotes = false,
    bool tracked = false,
    bool conflicted = false,
    List<repo_ffi_bookmarks.BookmarkSortKey> sort = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls(remotes, 'remotes');
    final Uint8List bytes = await send(
      BookmarksCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        names: names,
        revisions: revisions,
        remotes: remotes,
        allRemotes: allRemotes,
        tracked: tracked,
        conflicted: conflicted,
        sort: sort,
      ),
    );
    return repo_ffi_bookmarks.decodeBookmarksEnvelopeInternal(bytes);
  }

  /// Read the configured git remotes for the repo identified by [handleId].
  ///
  /// Sends a [RemotesCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<Remotes>` bytes into a `List<Remote>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.not_a_git_repo` for a native-backend repo, `jj.jj_lib_error`).
  /// Completes with a [StateError] after [close].
  /// The close-guard [StateError] is delivered synchronously by [RepoHandle.remotes].
  Future<WarnedList<repo_ffi_remotes.Remote>> remotes(int handleId) async {
    final Uint8List bytes = await send(
      RemotesCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_remotes.decodeRemotesEnvelopeInternal(bytes);
  }

  /// Read the remotes `jj git push` without `--remote` would push to, for the
  /// repo identified by [handleId] (Story 9.54): `git.push`, else the single
  /// remote, else `origin` — each only when it exists, in remote-name order.
  /// Empty when none matches; a non-Git backend is refused.
  ///
  /// Sends a [GitPushRemotesCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<GitPushRemotes>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.config_error`, `jj.invalid_input`, `jj.not_a_git_repo`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.gitPushRemotes].
  Future<WarnedList<String>> gitPushRemotes(int handleId) async {
    final Uint8List bytes = await send(
      GitPushRemotesCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_remotes.decodeGitPushRemotesEnvelopeInternal(bytes);
  }

  /// Read the remotes `jj git fetch` without `--remote` would fetch from, for
  /// the repo identified by [handleId] (Story 9.30): `git.fetch`, else the
  /// single remote, else `origin` — each only when it exists, in remote-name
  /// order. Empty when none matches (the Fetch button's enable rule); a non-Git
  /// backend is refused.
  ///
  /// Sends a [GitFetchRemotesCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<GitFetchRemotes>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.config_error`, `jj.invalid_input`, `jj.not_a_git_repo`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.gitFetchRemotes].
  Future<WarnedList<String>> gitFetchRemotes(int handleId) async {
    final Uint8List bytes = await send(
      GitFetchRemotesCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_remotes.decodeGitFetchRemotesEnvelopeInternal(bytes);
  }

  /// Read the effective `jj log` defaults for the repo identified by [handleId]
  /// (Story 4.9).
  ///
  /// Sends a [LogDefaultsCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<LogDefaults>` bytes into a `LogDefaults`.
  ///
  /// The config stack is re-read Rust-side on every call (never cached), so a
  /// config file edited between two calls is reflected in the second.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.config_error`). Completes with a [StateError] after [close].
  /// The close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.logDefaults].
  Future<repo_ffi_log_defaults.LogDefaults> logDefaults(int handleId) async {
    final Uint8List bytes = await send(
      LogDefaultsCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_log_defaults.decodeLogDefaultsEnvelopeInternal(bytes);
  }

  /// Detect the repository kind at [path] (FR-JJ-17).
  ///
  /// Returns a [repo_ffi_detect.RepoDetectResult] with the classification and,
  /// when `kind` is `neither`/`pathNotFound`, an optional enclosing-repo
  /// suggestion from the consent-gated ancestor walk (FR-JJ-14).
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `jj.detect_failed`).
  /// Throws [ArgumentError] if [path] contains an interior NUL (U+0000).
  Future<repo_ffi_detect.RepoDetectResult> detect(String path) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    final Uint8List bytes = await send(
      DetectRepoCommand(commandId: _correlator.allocateId(), path: path),
    );
    return repo_ffi_detect.decodeRepoDetectEnvelopeInternal(bytes);
  }

  /// Convert the Git repository at [path] to a colocated jj workspace.
  ///
  /// On success returns a [CreatedRepoHandle] backed by the new workspace. Its
  /// `precondition` is the report of the snapshot the conversion runs (the jj
  /// CLI's `jj git init` snapshots the working copy once) and its `warnings`
  /// are the conversion's, in the CLI's order — e.g. `jj.git_import_failed`,
  /// `jj.snapshot_files_refused`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `jj.already_jj_repo`,
  /// `jj.not_a_git_repo`, `jj.convert_failed`, `jj.jj_lib_error` when the
  /// `trunk()` alias step cannot determine the repo's secure config), carrying
  /// the failed
  /// conversion's warnings and its PARTIAL snapshot report (Story 9.35). The
  /// conversion never touches the working copy or `.git/`, and a failure is
  /// not rolled back: the disk is as `jj git init` leaves it, and the
  /// exception's `leftBehind` names the `.jj/` it left (Story 9.57), so the UI
  /// can offer to remove it. A `watcher.io_error` comes after a successful
  /// conversion: the repository is complete, `leftBehind` is empty, and it
  /// can be opened again. Throws [ArgumentError] if [path] contains an
  /// interior NUL (U+0000).
  Future<CreatedRepoHandle> convert(String path) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    final WorkerResponse response = await _sendCommand(
      ConvertRepoCommand(commandId: _correlator.allocateId(), path: path),
    );
    return _createdOrThrow(response);
  }

  /// Rewrite the description of [changeId] in the repo identified by [handleId]
  /// (Story 6.5).
  ///
  /// Sends a [DescribeCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes into a [repo_ffi_mutate.MutationResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`). Completes with a [StateError]
  /// after [close]. The close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.describe].
  Future<repo_ffi_mutate.MutationResult> describe(
    int handleId, {
    required String changeId,
    required String description,
  }) async {
    final Uint8List bytes = await send(
      DescribeCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        changeId: changeId,
        description: description,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Create a new, empty change in the repo identified by [handleId] — on top
  /// of [parents], or inserted after [insertAfter] / before [insertBefore]
  /// (`jj new -A` / `-B`, Story 9.48; empty = the flag not given) — and switch
  /// the working copy to it (Story 6.5).
  ///
  /// Sends a [NewChangeCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes into a [repo_ffi_mutate.MutationResult].
  ///
  /// Throws [ArgumentError] if a [parents] / [insertAfter] / [insertBefore] /
  /// [revsets] entry contains an interior NUL (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`,
  /// `jj.revset_parse_error`, `jj.immutable`, `jj.config_error`). Completes with a [StateError] after
  /// [close]. The close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.newChange].
  Future<repo_ffi_mutate.MutationResult> newChange(
    int handleId,
    List<String> parents, {
    List<String> insertAfter = const [],
    List<String> insertBefore = const [],
    List<String> revsets = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(parents, 'parents');
    rejectInteriorNuls(insertAfter, 'insertAfter');
    rejectInteriorNuls(insertBefore, 'insertBefore');
    rejectInteriorNuls(revsets, 'revsets');
    final Uint8List bytes = await send(
      NewChangeCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        parents: parents,
        insertAfter: insertAfter,
        insertBefore: insertBefore,
        revsets: revsets,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Switch the working copy to [changeId] without creating a new commit, in
  /// the repo identified by [handleId] (Story 6.5).
  ///
  /// Sends an [EditCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes into a [repo_ffi_mutate.MutationResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.change_not_found`, `jj.immutable`, `jj.config_error`). Completes with a
  /// [StateError] after [close]. The close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.edit].
  Future<repo_ffi_mutate.MutationResult> edit(int handleId, String changeId) async {
    final Uint8List bytes = await send(
      EditCommand(commandId: _correlator.allocateId(), handleId: handleId, changeId: changeId),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Abandon [changeIds] in the repo identified by [handleId] (Story 6.5).
  ///
  /// Sends an [AbandonCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes into a [repo_ffi_mutate.MutationResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`). Completes with a [StateError]
  /// after [close]. The close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.abandon]. Throws [ArgumentError] if a change id contains an
  /// interior NUL (U+0000).
  Future<repo_ffi_mutate.MutationResult> abandon(int handleId, List<String> changeIds) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(changeIds, 'changeIds');
    final Uint8List bytes = await send(
      AbandonCommand(commandId: _correlator.allocateId(), handleId: handleId, changeIds: changeIds),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Undo the last operation of the repo identified by [handleId] — the CLI's
  /// `jj undo` with its undo stack (Story 6.5, Story 9.39); see
  /// [RepoHandle.undo] for [allowCrossWorkspace].
  ///
  /// Sends an [UndoCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes into a [repo_ffi_mutate.MutationResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.undo_cross_workspace`, `jj.nothing_to_undo`). Completes with a
  /// [StateError] after [close]. The close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.undo].
  Future<repo_ffi_mutate.MutationResult> undo(
    int handleId, {
    bool allowCrossWorkspace = false,
  }) async {
    final Uint8List bytes = await send(
      UndoCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        allowCrossWorkspace: allowCrossWorkspace,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Redo the most recently undone operation of the repo identified by
  /// [handleId] — the CLI's `jj redo` (Story 9.21); see [RepoHandle.redo].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (`jj.nothing_to_redo`,
  /// `jj.redo_cross_workspace`, …). The close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.redo].
  Future<repo_ffi_mutate.MutationResult> redo(int handleId, {bool allowCrossWorkspace = false}) async {
    final Uint8List bytes = await send(
      RedoCommand(commandId: _correlator.allocateId(), handleId: handleId, allowCrossWorkspace: allowCrossWorkspace),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Show one operation of the repo identified by [handleId] — the CLI's
  /// `jj op show` (Story 9.21); see [RepoHandle.opShow].
  Future<repo_ffi_op_log.OpShow> opShow(int handleId, {String? operation, String? showChangesIn}) async {
    rejectInteriorNul(operation, 'operation');
    rejectInteriorNul(showChangesIn, 'showChangesIn');
    final Uint8List bytes = await send(
      OpShowCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        operation: operation,
        showChangesIn: showChangesIn,
      ),
    );
    return repo_ffi_op_log.decodeOpShowEnvelopeInternal(bytes);
  }

  /// Compare two operations of the repo identified by [handleId] — the CLI's
  /// `jj op diff` (Story 9.21); see [RepoHandle.opDiff].
  Future<repo_ffi_op_log.OpDiffResult> opDiff(
    int handleId, {
    String? operation,
    String? from,
    String? to,
    String? showChangesIn,
  }) async {
    rejectInteriorNul(operation, 'operation');
    rejectInteriorNul(from, 'from');
    rejectInteriorNul(to, 'to');
    rejectInteriorNul(showChangesIn, 'showChangesIn');
    final Uint8List bytes = await send(
      OpDiffCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        operation: operation,
        from: from,
        to: to,
        showChangesIn: showChangesIn,
      ),
    );
    return repo_ffi_op_log.decodeOpDiffResultEnvelopeInternal(bytes);
  }

  /// Abandon operation history of the repo identified by [handleId] — the
  /// CLI's `jj op abandon` (Story 9.21); see [RepoHandle.opAbandon].
  Future<repo_ffi_op_log.OpAbandonResult> opAbandon(int handleId, String operation) async {
    rejectInteriorNul(operation, 'operation');
    final Uint8List bytes = await send(
      OpAbandonCommand(commandId: _correlator.allocateId(), handleId: handleId, operation: operation),
    );
    return repo_ffi_op_log.decodeOpAbandonResultEnvelopeInternal(bytes);
  }

  /// Restore the repo identified by [handleId] to the state at an operation —
  /// the CLI's `jj op restore` (Story 9.12); see [RepoHandle.opRestore].
  Future<repo_ffi_mutate.MutationResult> opRestore(
    int handleId,
    String operation, {
    List<repo_ffi_op_log.RestoreWhat> what = const [],
  }) async {
    rejectInteriorNul(operation, 'operation');
    final Uint8List bytes = await send(
      OpRestoreCommand(commandId: _correlator.allocateId(), handleId: handleId, operation: operation, what: what),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Revert one operation of the repo identified by [handleId] — the CLI's
  /// `jj op revert` (Story 9.12); see [RepoHandle.opRevert].
  Future<repo_ffi_mutate.MutationResult> opRevert(
    int handleId, {
    String operation = '@',
    List<repo_ffi_op_log.RestoreWhat> what = const [],
  }) async {
    rejectInteriorNul(operation, 'operation');
    final Uint8List bytes = await send(
      OpRevertCommand(commandId: _correlator.allocateId(), handleId: handleId, operation: operation, what: what),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Make an operation part of the operation log of the repo identified by
  /// [handleId] — the CLI's `jj op integrate` (Story 9.12); see
  /// [RepoHandle.opIntegrate].
  Future<repo_ffi_op_log.OpIntegrateResult> opIntegrate(int handleId, String operation) async {
    rejectInteriorNul(operation, 'operation');
    final Uint8List bytes = await send(
      OpIntegrateCommand(commandId: _correlator.allocateId(), handleId: handleId, operation: operation),
    );
    return repo_ffi_op_log.decodeOpIntegrateResultEnvelopeInternal(bytes);
  }

  /// Fetch the [remotes] and [refs] selected and import them, in the repo
  /// identified by [handleId] — the CLI's `jj git fetch` (Stories 6.5, 9.30).
  /// See [RepoHandle.gitFetch].
  ///
  /// Progress rides [events] as a `ProgressEvent` with this [handleId], demuxed
  /// by the worker's session-id table (same mechanism as watcher events).
  ///
  /// Sends a [GitFetchCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<GitFetchResult>` bytes into a [repo_ffi_fetch.GitFetchResult].
  ///
  /// The `result` throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input` — "No git remotes to fetch from"
  /// included —, `jj.not_a_git_repo`, `jj.config_error`, `jj.remote_not_found`
  /// — a matched remote that vanished —, `jj.network_error`, `jj.cancelled`,
  /// `jj.jj_lib_error`); a pattern with an interior NUL
  /// (U+0000) is refused inside the helper isolate by the FFI adapter's guard
  /// and answers `internal.dispatch_error`.
  ///
  /// Returns a [NetworkOperation] (Story 9.52): the fetch runs on a helper
  /// isolate — later commands for [handleId] wait for it, other repos do not —
  /// so its `progress` arrives while `result` is pending, and `cancel()` stops
  /// it: `result` then throws `jj.cancelled` and no operation is written.
  /// After [close] the `result` completes with a [StateError]; the
  /// closed-handle [StateError] is thrown synchronously by
  /// [RepoHandle.gitFetch].
  NetworkOperation<repo_ffi_fetch.GitFetchResult> gitFetch(
    int handleId, {
    repo_ffi_fetch.FetchRemotes remotes = const repo_ffi_fetch.DefaultFetchRemotes(),
    repo_ffi_fetch.FetchRefs refs = const repo_ffi_fetch.DefaultFetchRefs(),
  }) {
    final int commandId = _correlator.allocateId();
    return _networkOperation(
      commandId: commandId,
      operation: 'fetch',
      handleId: () => _announcedHandles[commandId],
      start: () => send(
        GitFetchCommand(commandId: commandId, handleId: handleId, remotes: remotes, refs: refs),
      ).then(repo_ffi_fetch.decodeGitFetchResultEnvelopeInternal),
    );
  }

  /// Ask [remoteName] what it has now and diff that against the head view,
  /// without fetching, in the repo identified by [handleId] (Story 9.24). See
  /// [RepoHandle.remoteChanges].
  ///
  /// Sends a [GitRemoteChangesCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<RemoteChanges>` bytes. A [NetworkOperation] like
  /// [gitFetch]: it runs on a helper isolate, on a repository of its own, so
  /// only the next poll, a fetch, `fix` and the close for [handleId] wait for
  /// it, with every command queued behind them — reads, mutations and pushes
  /// (a dry run too) go on — and `cancel()` stops its git (`jj.cancelled`).
  /// git sends no progress for it, so `progress` stays empty.
  NetworkOperation<WarnedList<repo_ffi_remotes.RemoteRefChange>> remoteChanges(int handleId, String remoteName) {
    final int commandId = _correlator.allocateId();
    return _networkOperation(
      commandId: commandId,
      operation: 'remote_changes',
      handleId: () => _announcedHandles[commandId],
      start: () => send(
        GitRemoteChangesCommand(commandId: commandId, handleId: handleId, remoteName: remoteName),
      ).then(repo_ffi_remotes.decodeRemoteChangesEnvelopeInternal),
    );
  }

  /// Push bookmarks and tags to git remotes, in the repo identified by
  /// [handleId] (Story 9.20) — the CLI's `jj git push`. See
  /// [RepoHandle.gitPush].
  ///
  /// Sends a [GitPushCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<GitPushResult>` bytes.
  ///
  /// Returns a [NetworkOperation] (Story 9.52): the push runs on a helper
  /// isolate — later commands for [handleId] wait for it — and `cancel()`
  /// stops it before the next remote; the cancel is data
  /// (`failure.kind == PushFailureKind.cancelled`, nothing recorded).
  ///
  /// Throws [ArgumentError] synchronously if an argument contains an interior
  /// NUL (U+0000). After [close] the `result` completes with a [StateError].
  NetworkOperation<repo_ffi_push.GitPushResult> gitPush(
    int handleId, {
    List<String>? remotes,
    List<String> bookmarks = const [],
    List<String> tags = const [],
    bool all = false,
    bool tracked = false,
    bool deleted = false,
    bool allowEmptyDescription = false,
    bool allowPrivate = false,
    bool allowConflicts = false,
    List<String> revisions = const [],
    List<String> changes = const [],
    List<String> named = const [],
    bool dryRun = false,
    List<String> options = const [],
    List<String> trackBookmarks = const [],
    List<String> trackTags = const [],
  }) {
    // See [bookmarkCreate] for why this guard is on the calling side.
    _rejectPushNuls(remotes, bookmarks, tags, revisions, changes, named, options, trackBookmarks, trackTags);
    final int commandId = _correlator.allocateId();
    return _networkOperation(
      commandId: commandId,
      operation: 'push',
      handleId: () => _announcedHandles[commandId],
      start: () => send(
        GitPushCommand(
          commandId: commandId,
          handleId: handleId,
          remotes: remotes,
          bookmarks: bookmarks,
          tags: tags,
          all: all,
          tracked: tracked,
          deleted: deleted,
          allowEmptyDescription: allowEmptyDescription,
          allowPrivate: allowPrivate,
          allowConflicts: allowConflicts,
          revisions: revisions,
          changes: changes,
          named: named,
          dryRun: dryRun,
          options: options,
          trackBookmarks: trackBookmarks,
          trackTags: trackTags,
        ),
      ).then(repo_ffi_push.decodeGitPushResultEnvelopeInternal),
    );
  }

  /// Give the paths in [paths] the content they have in another commit, in the
  /// repo identified by [handleId] (Story 9.3).
  ///
  /// A `null` [from]/[into]/[changesIn] applies the CLI's own defaults — see
  /// [RepoHandle.restore]. If the resulting tree already equals the
  /// destination's, no operation is written and `newOpId` is the pre-call head.
  /// A non-null [tree] is the tree arm (`jj restore -i`) with its [right].
  ///
  /// Sends a [RestoreCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes into a [repo_ffi_mutate.MutationResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`). Completes with a [StateError] after [close]. The
  /// close-guard [StateError] is delivered synchronously by [RepoHandle.restore].
  Future<repo_ffi_mutate.MutationResult> restore(
    int handleId, {
    String? from,
    String? into,
    String? changesIn,
    List<String> paths = const <String>[],
    bool exactPaths = false,
    bool restoreDescendants = false,
    repo_ffi_select_tree.TreeSelection? tree,
    List<String> right = const <String>[],
  }) async {
    final Uint8List bytes = await send(
      RestoreCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        from: from,
        into: into,
        changesIn: changesIn,
        paths: paths,
        exactPaths: exactPaths,
        restoreDescendants: restoreDescendants,
        tree: tree,
        right: right,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Move each hunk of [from] into the closest commit in [into] where the
  /// corresponding lines were last modified, in the repo identified by
  /// [handleId] (Story 9.3).
  ///
  /// Sends an [AbsorbCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<AbsorbResult>` bytes into a [repo_ffi_mutate.AbsorbResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.revset_parse_error`, `jj.revset_resolution_error`,
  /// `jj.change_not_found`, `jj.immutable`, `jj.config_error`). Completes with a
  /// [StateError] after [close]. The close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.absorb].
  Future<repo_ffi_mutate.AbsorbResult> absorb(
    int handleId, {
    String? from,
    String? into,
    List<String> paths = const <String>[],
  }) async {
    final Uint8List bytes = await send(
      AbsorbCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        from: from,
        into: into,
        paths: paths,
      ),
    );
    return repo_ffi_mutate.decodeAbsorbResultEnvelopeInternal(bytes);
  }

  /// Move changes from one or more revisions into another, in the repo
  /// identified by [handleId] (Story 9.15) — the CLI's `jj squash`, paths only.
  ///
  /// [revision] (`-r`), [from] (`--from`), [into] (`--into`), [paths],
  /// [message] (`-m`; `null` = no `-m`), [useDestinationMessage] (`-u`) and
  /// [keepEmptied] (`-k`) cross unchanged. Without [message], where the CLI
  /// opens its editor, the combined text [squashPlan] returns is written —
  /// or [editedDescription] (Story 9.54), the user's edit of it, written
  /// without trailers (with [message]: `jj.invalid_input`).
  ///
  /// Sends a [SquashCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.squash].
  Future<repo_ffi_mutate.MutationResult> squash(
    int handleId, {
    String? revision,
    List<String> from = const [],
    String? into,
    List<String> paths = const [],
    bool exactPaths = false,
    List<String>? message,
    bool useDestinationMessage = false,
    bool keepEmptied = false,
    String? editedDescription,
    List<repo_ffi_select_tree.SourceTree> trees = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    _rejectSquashNuls(revision, from, into, paths, message);
    rejectInteriorNul(editedDescription, 'editedDescription');
    repo_ffi_select_tree.rejectSourceTreeNuls(trees);
    final Uint8List bytes = await send(
      SquashCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        from: from,
        into: into,
        paths: paths,
        exactPaths: exactPaths,
        message: message,
        useDestinationMessage: useDestinationMessage,
        keepEmptied: keepEmptied,
        editedDescription: editedDescription,
        trees: trees,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// The description [squash] with the same arguments would have to ask for,
  /// in the repo identified by [handleId] (Story 9.15). Writes no operation of
  /// its own.
  ///
  /// Sends a [SquashPlanCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<SquashPlan>` bytes.
  ///
  /// Throws as [squash]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.squashPlan].
  Future<repo_ffi_squash_split.SquashPlan> squashPlan(
    int handleId, {
    String? revision,
    List<String> from = const [],
    String? into,
    List<String> paths = const [],
    bool exactPaths = false,
    List<String>? message,
    bool useDestinationMessage = false,
    bool keepEmptied = false,
    List<repo_ffi_select_tree.SourceTree> trees = const [],
  }) async {
    _rejectSquashNuls(revision, from, into, paths, message);
    repo_ffi_select_tree.rejectSourceTreeNuls(trees);
    final Uint8List bytes = await send(
      SquashPlanCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        from: from,
        into: into,
        paths: paths,
        exactPaths: exactPaths,
        message: message,
        useDestinationMessage: useDestinationMessage,
        keepEmptied: keepEmptied,
        trees: trees,
      ),
    );
    return repo_ffi_squash_split.decodeSquashPlanEnvelopeInternal(bytes);
  }

  /// Which verbs [source] can run at each of [locations], in the repo
  /// identified by [handleId] (Story 9.31). Writes no operation of its own.
  ///
  /// Sends a [DropActionsCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<DropActions>` bytes.
  ///
  /// Throws [ArgumentError] (before anything is sent) when an id, path or name
  /// contains an interior NUL, and [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input` for a malformed location). Completes
  /// with a [StateError] after [close]. The close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.dropActions].
  Future<repo_ffi_drop_actions.DropActions> dropActions(
    int handleId,
    repo_ffi_drop_actions.DropSource source,
    List<repo_ffi_drop_actions.DropLocation> locations,
  ) async {
    repo_ffi_drop_actions.rejectDropActionsNuls(source, locations);
    final Uint8List bytes = await send(
      DropActionsCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        source: source,
        locations: locations,
      ),
    );
    return repo_ffi_drop_actions.decodeDropActionsEnvelopeInternal(bytes);
  }

  /// The card menu's verbs for [changeId], in the repo identified by
  /// [handleId] (Story 9.31). Writes no operation of its own.
  ///
  /// Sends a [ChangeActionsCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<ChangeActions>` bytes.
  ///
  /// Throws [ArgumentError] (before anything is sent) for an interior NUL, and
  /// [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`). Completes
  /// with a [StateError] after [close]. The close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.changeActions].
  Future<repo_ffi_drop_actions.ChangeActions> changeActions(int handleId, String changeId) async {
    rejectInteriorNul(changeId, 'changeId');
    final Uint8List bytes = await send(
      ChangeActionsCommand(commandId: _correlator.allocateId(), handleId: handleId, changeId: changeId),
    );
    return repo_ffi_drop_actions.decodeChangeActionsEnvelopeInternal(bytes);
  }

  /// Split a revision in two, in the repo identified by [handleId] (Story
  /// 9.15) — the CLI's `jj split`.
  ///
  /// [revision] (`-r`, `null` = `@`), [paths] or [tree] (Story 9.50, the tree
  /// arm — one of the two), [message] (`-m`
  /// for the selected commit), [parallel] and the [onto] / [insertAfter] /
  /// [insertBefore] locations (`null` = the flag not given) cross unchanged,
  /// and so do [editedSelectedDescription] / [editedRemainingDescription]
  /// (Story 9.54, both or neither: the user's edits of the two editor texts,
  /// written without trailers).
  ///
  /// Sends a [SplitCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<SplitResult>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.split].
  Future<repo_ffi_squash_split.SplitResult> split(
    int handleId, {
    List<String> paths = const [],
    bool exactPaths = false,
    repo_ffi_select_tree.TreeSelection? tree,
    String? revision,
    List<String>? message,
    bool parallel = false,
    List<String>? onto,
    List<String>? insertAfter,
    List<String>? insertBefore,
    String? editedSelectedDescription,
    String? editedRemainingDescription,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(revision, 'revision');
    rejectInteriorNuls(paths, 'paths');
    rejectInteriorNuls(message ?? const [], 'message');
    rejectInteriorNuls(onto ?? const [], 'onto');
    rejectInteriorNuls(insertAfter ?? const [], 'insertAfter');
    rejectInteriorNuls(insertBefore ?? const [], 'insertBefore');
    rejectInteriorNul(editedSelectedDescription, 'editedSelectedDescription');
    rejectInteriorNul(editedRemainingDescription, 'editedRemainingDescription');
    repo_ffi_select_tree.rejectTreeSelectionNuls(tree);
    final Uint8List bytes = await send(
      SplitCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        paths: paths,
        exactPaths: exactPaths,
        message: message,
        parallel: parallel,
        onto: onto,
        insertAfter: insertAfter,
        insertBefore: insertBefore,
        editedSelectedDescription: editedSelectedDescription,
        editedRemainingDescription: editedRemainingDescription,
        tree: tree,
      ),
    );
    return repo_ffi_squash_split.decodeSplitResultEnvelopeInternal(bytes);
  }

  /// Commit the working-copy commit, in the repo identified by [handleId]
  /// (Story 9.49) — the CLI's `jj commit -m <message> [paths]`.
  ///
  /// [message] (`-m`, required) and [paths] (PREFIXES, empty = every change)
  /// cross unchanged.
  ///
  /// Sends a [CommitCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.no_working_copy`, `jj.invalid_input`, `jj.config_error`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.commit].
  Future<repo_ffi_mutate.MutationResult> commit(
    int handleId, {
    required List<String> message,
    List<String> paths = const [],
    bool exactPaths = false,
    repo_ffi_select_tree.TreeSelection? tree,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(paths, 'paths');
    rejectInteriorNuls(message, 'message');
    repo_ffi_select_tree.rejectTreeSelectionNuls(tree);
    final Uint8List bytes = await send(
      CommitCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        paths: paths,
        exactPaths: exactPaths,
        message: message,
        tree: tree,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Write the tree a hunk selection yields, in the repo identified by
  /// [handleId] (Story 9.50) — the CLI's builtin diff editor applying the same
  /// choice, for the tree arms of [commit], [split] and [squash].
  ///
  /// [revision] (`null` = `@`), [from] (Story 9.17: the revision whose own
  /// tree is the left side; `null` = the revision's parent tree), [left] (that
  /// left tree as `ShowEntry.parentTreeIds` / `ShowEntry.treeIds` reported it)
  /// and [files] cross unchanged.
  ///
  /// Sends a [SelectTreeCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<SelectedTree>` bytes. Writes no operation of its
  /// own.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.stale_selection`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.selectTree].
  Future<repo_ffi_select_tree.SelectedTree> selectTree(
    int handleId, {
    required List<String> left,
    required List<repo_ffi_select_tree.FileSelection> files,
    String? revision,
    String? from,
    repo_ffi_select_tree.SelectTreeVerb? verb,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    repo_ffi_select_tree.rejectSelectTreeNuls(revision, left, files);
    rejectInteriorNul(from, 'from');
    final Uint8List bytes = await send(
      SelectTreeCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        left: left,
        files: files,
        from: from,
        verb: verb,
      ),
    );
    return repo_ffi_select_tree.decodeSelectedTreeEnvelopeInternal(bytes);
  }

  /// `jj diff` as data in the repo identified by [handleId] (Story 5.8):
  /// [revision] (`-r`, `null` = `@`) or [from] / [to] (`--from` / `--to`, a
  /// `null` side `@`), [paths], [context], [whitespace], [summary] and
  /// [interdiff] cross unchanged.
  ///
  /// Sends a [DiffCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<Diff>` bytes. Writes no operation beyond the pre-verb snapshot's.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`,
  /// `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.diff].
  Future<repo_ffi_diff.Diff> diff(
    int handleId, {
    String? revision,
    String? from,
    String? to,
    List<String> paths = const [],
    int? context,
    repo_ffi_diff.DiffWhitespace whitespace = repo_ffi_diff.DiffWhitespace.exact,
    bool summary = false,
    bool interdiff = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(revision, 'revision');
    rejectInteriorNul(from, 'from');
    rejectInteriorNul(to, 'to');
    rejectInteriorNuls(paths, 'paths');
    if (context != null && context < 0) {
      throw ArgumentError.value(context, 'context', 'must not be negative');
    }
    if (context != null && context > 0xFFFFFFFF) {
      throw ArgumentError.value(context, 'context', 'must fit in 32 bits');
    }
    final Uint8List bytes = await send(
      DiffCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        from: from,
        to: to,
        paths: paths,
        context: context,
        whitespace: whitespace,
        summary: summary,
        interdiff: interdiff,
      ),
    );
    return repo_ffi_diff.decodeDiffEnvelopeInternal(bytes);
  }

  /// One file's unchanged lines in a left range, in the repo identified by
  /// [handleId] (Story 10.43): [revision], [from], [to] and [interdiff] as in
  /// [diff], [path], [whitespace] and the 0-based half-open left range
  /// [start]..[end] cross unchanged.
  ///
  /// Sends a [DiffLinesCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<DiffLines>` bytes into the lines with the call's warnings.
  /// Writes no operation beyond the pre-verb snapshot's.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000)
  /// or [start] / [end] does not fit in 32 bits unsigned. Throws
  /// [ZanshinFfiException] on FFI errors as [diff] does. Completes with a
  /// [StateError] after [close].
  Future<WarnedList<repo_ffi_diff.HunkLine>> diffLines(
    int handleId, {
    required String path,
    required int start,
    required int end,
    String? revision,
    String? from,
    String? to,
    bool interdiff = false,
    repo_ffi_diff.DiffWhitespace whitespace = repo_ffi_diff.DiffWhitespace.exact,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(revision, 'revision');
    rejectInteriorNul(from, 'from');
    rejectInteriorNul(to, 'to');
    rejectInteriorNul(path, 'path');
    for (final (String name, int value) in [('start', start), ('end', end)]) {
      if (value < 0 || value > 0xFFFFFFFF) {
        throw ArgumentError.value(value, name, 'must fit in 32 bits unsigned');
      }
    }
    final Uint8List bytes = await send(
      DiffLinesCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        from: from,
        to: to,
        interdiff: interdiff,
        path: path,
        whitespace: whitespace,
        start: start,
        end: end,
      ),
    );
    return repo_ffi_diff.decodeDiffLinesEnvelopeInternal(bytes);
  }

  /// List a revision's conflicts with what a merge editor needs, in the repo
  /// identified by [handleId] (Story 9.17) — the CLI's `jj resolve --list`.
  ///
  /// Sends a [ResolveListCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<ResolveList>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`,
  /// `jj.no_conflicts`, `jj.stale_working_copy`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.resolveList].
  Future<repo_ffi_resolve.ResolveList> resolveList(
    int handleId, {
    String? revision,
    List<String> paths = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(revision, 'revision');
    rejectInteriorNuls(paths, 'paths');
    final Uint8List bytes = await send(
      ResolveListCommand(commandId: _correlator.allocateId(), handleId: handleId, revision: revision, paths: paths),
    );
    return repo_ffi_resolve.decodeResolveListEnvelopeInternal(bytes);
  }

  /// Resolve a revision's conflicts, in the repo identified by [handleId]
  /// (Story 9.17) — the CLI's `jj resolve`.
  ///
  /// Sends a [ResolveCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`,
  /// `jj.no_conflicts`, `jj.immutable`, `jj.stale_selection`,
  /// `jj.conflict_not_resolvable`, `jj.config_error`, `jj.not_a_git_repo`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.resolve].
  Future<repo_ffi_mutate.MutationResult> resolve(
    int handleId, {
    required repo_ffi_resolve.ResolveTool tool,
    String? revision,
    List<String> paths = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    repo_ffi_resolve.rejectResolveNuls(revision, paths, tool);
    final Uint8List bytes = await send(
      ResolveCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        paths: paths,
        tool: tool,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Touch up a revision's content with a GUI-selected tree, in the repo
  /// identified by [handleId] (Story 9.17) — the CLI's `jj diffedit`.
  ///
  /// Sends a [DiffeditCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`,
  /// `jj.immutable`, `jj.stale_selection`, `jj.config_error`,
  /// `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error`).
  /// Completes with a [StateError] after [close]; the close-guard [StateError]
  /// is delivered synchronously by [RepoHandle.diffedit].
  Future<repo_ffi_mutate.MutationResult> diffedit(
    int handleId, {
    required repo_ffi_select_tree.TreeSelection tree,
    required List<String> right,
    String? revision,
    String? from,
    String? to,
    bool restoreDescendants = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    repo_ffi_diffedit.rejectDiffeditNuls(revision, from, to, tree, right);
    final Uint8List bytes = await send(
      DiffeditCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        tree: tree,
        right: right,
        revision: revision,
        from: from,
        to: to,
        restoreDescendants: restoreDescendants,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Move revisions to a new place in the graph, in the repo identified by
  /// [handleId] (Story 9.16) — the CLI's `jj rebase`.
  ///
  /// [branch] / [source] / [revisions] (`-b` / `-s` / `-r`; all empty = `-b
  /// @`), [onto] / [insertAfter] / [insertBefore] (`-o` / `-A` / `-B`) and the
  /// three flags cross unchanged.
  ///
  /// Sends a [RebaseCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an id contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.rebase].
  Future<repo_ffi_mutate.MutationResult> rebase(
    int handleId, {
    List<String> branch = const [],
    List<String> source = const [],
    List<String> revisions = const [],
    List<String> onto = const [],
    List<String> insertAfter = const [],
    List<String> insertBefore = const [],
    bool skipEmptied = false,
    bool keepDivergent = false,
    bool simplifyParents = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(branch, 'branch');
    rejectInteriorNuls(source, 'source');
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls(onto, 'onto');
    rejectInteriorNuls(insertAfter, 'insertAfter');
    rejectInteriorNuls(insertBefore, 'insertBefore');
    final Uint8List bytes = await send(
      RebaseCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        branch: branch,
        source: source,
        revisions: revisions,
        onto: onto,
        insertAfter: insertAfter,
        insertBefore: insertBefore,
        skipEmptied: skipEmptied,
        keepDivergent: keepDivergent,
        simplifyParents: simplifyParents,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Make [changeIds] siblings, in the repo identified by [handleId] (Story
  /// 9.16) — the CLI's `jj parallelize`.
  ///
  /// Sends a [ParallelizeCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an id contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.change_not_found`, `jj.immutable`, `jj.config_error`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.parallelize].
  Future<repo_ffi_mutate.MutationResult> parallelize(int handleId, List<String> changeIds) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(changeIds, 'changeIds');
    final Uint8List bytes = await send(
      ParallelizeCommand(commandId: _correlator.allocateId(), handleId: handleId, changeIds: changeIds),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Rearrange revisions, in the repo identified by [handleId] (Story 9.16) —
  /// the CLI's `jj arrange` with its TUI session as data: [revisions] (empty =
  /// the `revsets.arrange` setting) and the TUI's key [actions], replayed in
  /// order.
  ///
  /// Sends an [ArrangeCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an id contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.revset_parse_error`, `jj.revset_resolution_error`,
  /// `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.arrange].
  Future<repo_ffi_mutate.MutationResult> arrange(
    int handleId, {
    List<String> revisions = const [],
    List<repo_ffi_rebase.ArrangeAction> actions = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls([for (final action in actions) action.changeId], 'actions');
    final Uint8List bytes = await send(
      ArrangeCommand(commandId: _correlator.allocateId(), handleId: handleId, revisions: revisions, actions: actions),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Drop redundant parent edges, in the repo identified by [handleId]
  /// (Story 9.14) — the CLI's `jj simplify-parents`: [source] (`-s`) and
  /// [revisions] (`-r`); both empty = the `revsets.simplify-parents` setting.
  ///
  /// Sends a [SimplifyParentsCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<SimplifyParentsResult>` bytes.
  ///
  /// Throws [ArgumentError] if an id contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.change_not_found`, `jj.immutable`, `jj.revset_parse_error`,
  /// `jj.revset_resolution_error`, `jj.config_error`, `jj.not_a_git_repo`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.simplifyParents].
  Future<repo_ffi_rebase.SimplifyParentsResult> simplifyParents(
    int handleId, {
    List<String> source = const [],
    List<String> revisions = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(source, 'source');
    rejectInteriorNuls(revisions, 'revisions');
    final Uint8List bytes = await send(
      SimplifyParentsCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        source: source,
        revisions: revisions,
      ),
    );
    return repo_ffi_rebase.decodeSimplifyParentsResultEnvelopeInternal(bytes);
  }

  /// Modify revisions' metadata, in the repo identified by [handleId] (Story
  /// 9.9) — the CLI's `jj metaedit`.
  ///
  /// [revisions] (empty = `@`), [message] (`null` = no `-m`), [author] /
  /// [updateAuthor], [authorTimestamp] / [updateAuthorTimestamp],
  /// [updateChangeId] and [forceRewrite] cross unchanged.
  ///
  /// Sends a [MetaeditCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a value contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`,
  /// `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.metaedit].
  Future<repo_ffi_mutate.MutationResult> metaedit(
    int handleId, {
    List<String> revisions = const [],
    bool updateChangeId = false,
    List<String>? message,
    bool updateAuthorTimestamp = false,
    bool updateAuthor = false,
    String? author,
    String? authorTimestamp,
    bool forceRewrite = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls(message ?? const [], 'message');
    rejectInteriorNuls([?author], 'author');
    rejectInteriorNuls([?authorTimestamp], 'authorTimestamp');
    final Uint8List bytes = await send(
      MetaeditCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revisions: revisions,
        updateChangeId: updateChangeId,
        message: message,
        updateAuthorTimestamp: updateAuthorTimestamp,
        updateAuthor: updateAuthor,
        author: author,
        authorTimestamp: authorTimestamp,
        forceRewrite: forceRewrite,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Move the working copy to a child or parent, in the repo identified by
  /// [handleId] (Story 9.10) — the CLI's `jj next` / `jj prev`.
  ///
  /// [direction], [offset] (`null` = the CLI's `1`), [edit], [noEdit],
  /// [conflict] and [target] (the chosen candidate's hex commit id; `null` =
  /// no choice) cross unchanged.
  ///
  /// Sends a [MoveWorkingCopyCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] for a negative [offset] or an interior NUL
  /// (U+0000) in [target]. Throws [ZanshinFfiException] on FFI errors
  /// (`ffi.invalid_handle`, `jj.invalid_input`, `jj.stale_selection`,
  /// `jj.no_working_copy`, `jj.immutable`, `jj.config_error`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.moveWorkingCopy].
  Future<repo_ffi_mutate.MutationResult> moveWorkingCopy(
    int handleId, {
    repo_ffi_movement.MovementDirection direction = repo_ffi_movement.MovementDirection.next,
    int? offset,
    bool edit = false,
    bool noEdit = false,
    bool conflict = false,
    String? target,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls([?target], 'target');
    _rejectNegativeOffset(offset);
    final Uint8List bytes = await send(
      MoveWorkingCopyCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        direction: direction,
        offset: offset,
        edit: edit,
        noEdit: noEdit,
        conflict: conflict,
        target: target,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// List the targets [moveWorkingCopy] chooses from, in the repo identified
  /// by [handleId] (Story 9.10).
  ///
  /// Sends a [MovementTargetsCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MovementTargets>` bytes.
  ///
  /// Throws [ArgumentError] for a negative [offset]. Throws
  /// [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.no_working_copy`, `jj.config_error`,
  /// `jj.stale_working_copy`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.movementTargets].
  Future<repo_ffi_movement.MovementTargets> movementTargets(
    int handleId, {
    repo_ffi_movement.MovementDirection direction = repo_ffi_movement.MovementDirection.next,
    int? offset,
    bool edit = false,
    bool noEdit = false,
    bool conflict = false,
  }) async {
    _rejectNegativeOffset(offset);
    final Uint8List bytes = await send(
      MovementTargetsCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        direction: direction,
        offset: offset,
        edit: edit,
        noEdit: noEdit,
        conflict: conflict,
      ),
    );
    return repo_ffi_movement.decodeMovementTargetsEnvelopeInternal(bytes);
  }

  /// Duplicate revisions, in the repo identified by [handleId] (Story 9.9) —
  /// the CLI's `jj duplicate`: [revisions] (empty = `@`) onto their parents, or
  /// to [onto] / [insertAfter] / [insertBefore] (`-o` / `-A` / `-B`).
  ///
  /// Sends a [DuplicateCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an id contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`,
  /// `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.duplicate].
  Future<repo_ffi_mutate.MutationResult> duplicate(
    int handleId, {
    List<String> revisions = const [],
    List<String> onto = const [],
    List<String> insertAfter = const [],
    List<String> insertBefore = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls(onto, 'onto');
    rejectInteriorNuls(insertAfter, 'insertAfter');
    rejectInteriorNuls(insertBefore, 'insertBefore');
    final Uint8List bytes = await send(
      DuplicateCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revisions: revisions,
        onto: onto,
        insertAfter: insertAfter,
        insertBefore: insertBefore,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Apply the reverse of revisions, in the repo identified by [handleId]
  /// (Story 9.18) — the CLI's `jj revert`: [revisions] (`-r`, required) at
  /// [onto] / [insertAfter] / [insertBefore] (`-o` / `-A` / `-B`, one
  /// required).
  ///
  /// Sends a [RevertCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if an id contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`,
  /// `jj.config_error`, `jj.not_a_git_repo`, `jj.stale_working_copy`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.revert].
  Future<repo_ffi_mutate.MutationResult> revert(
    int handleId, {
    required List<String> revisions,
    List<String> onto = const [],
    List<String> insertAfter = const [],
    List<String> insertBefore = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    repo_ffi_revert.rejectRevertNuls(revisions, onto, insertAfter, insertBefore);
    final Uint8List bytes = await send(
      RevertCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revisions: revisions,
        onto: onto,
        insertAfter: insertAfter,
        insertBefore: insertBefore,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Run the configured fix tools, in the repo identified by [handleId] (Story
  /// 9.9) — the CLI's `jj fix`: [source] (empty = the `revsets.fix` setting),
  /// [paths] (prefixes; empty = every path), [includeUnchangedFiles],
  /// [allLines].
  ///
  /// Sends a [FixCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<FixResult>` bytes. A [NetworkOperation] like [gitFetch]: it
  /// runs on a helper isolate, later commands for [handleId] wait for it, and
  /// `cancel()` kills the running tool's process group (`jj.cancelled`, no
  /// operation — the CLI's Ctrl-C). It sends no progress, so `progress` stays
  /// empty.
  ///
  /// Throws [ArgumentError] synchronously if a value contains an interior NUL
  /// (U+0000). `result` fails with [ZanshinFfiException] on FFI errors
  /// (`ffi.invalid_handle`, `jj.cancelled`, `jj.config_error`,
  /// `jj.invalid_input`, `jj.change_not_found`, `jj.revset_parse_error`,
  /// `jj.revset_resolution_error`, `jj.immutable`, `jj.stale_working_copy`,
  /// `jj.jj_lib_error`), and with a [StateError] after [close]; the
  /// close-guard [StateError] is thrown synchronously by [RepoHandle.fix].
  NetworkOperation<repo_ffi_metaedit_duplicate_fix.FixResult> fix(
    int handleId, {
    List<String> source = const [],
    List<String> paths = const [],
    bool includeUnchangedFiles = false,
    bool allLines = false,
  }) {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(source, 'source');
    rejectInteriorNuls(paths, 'paths');
    final int commandId = _correlator.allocateId();
    return _networkOperation(
      commandId: commandId,
      operation: 'fix',
      handleId: () => _announcedHandles[commandId],
      start: () => send(
        FixCommand(
          commandId: commandId,
          handleId: handleId,
          source: source,
          paths: paths,
          includeUnchangedFiles: includeUnchangedFiles,
          allLines: allLines,
        ),
      ).then(repo_ffi_metaedit_duplicate_fix.decodeFixResultEnvelopeInternal),
    );
  }

  /// List the entries of a revision's tree in the repo identified by [handleId]
  /// (Story 9.4) — the CLI's `jj file list`.
  ///
  /// A `null` [revision] applies the CLI's own `-r` default `@`, snapshotted first
  /// as in the CLI. [paths] entries are repo-relative
  /// PREFIXES; an empty list means all paths. This read writes no operation of its own.
  ///
  /// Sends a [FileListCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<FileList>` bytes into a `List<FileEntry>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.change_not_found`, `jj.invalid_input`). Completes with a [StateError]
  /// after [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.fileList].
  Future<WarnedList<repo_ffi_file.FileEntry>> fileList(
    int handleId, {
    String? revision,
    List<String> paths = const <String>[],
  }) async {
    final Uint8List bytes = await send(
      FileListCommand(commandId: _correlator.allocateId(), handleId: handleId, revision: revision, paths: paths),
    );
    return repo_ffi_file.decodeFileListEnvelopeInternal(bytes);
  }

  /// Read the contents of the files selected by [paths] in the repo identified by
  /// [handleId] (Story 9.4) — the CLI's `jj file show`.
  ///
  /// [paths] may not be empty. Paths that exist but are not renderable as file
  /// content are reported in `FileContents.skipped` rather than failing the call.
  ///
  /// Sends a [FileShowCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<FileContents>` bytes into a [repo_ffi_file.FileContents].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.path_not_found`, `jj.change_not_found`,
  /// `jj.config_error` — this is the only file read that consults the repo's
  /// effective jj config). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by [RepoHandle.fileShow].
  Future<repo_ffi_file.FileContents> fileShow(
    int handleId, {
    required List<String> paths,
    String? revision,
  }) async {
    final Uint8List bytes = await send(
      FileShowCommand(commandId: _correlator.allocateId(), handleId: handleId, revision: revision, paths: paths),
    );
    return repo_ffi_file.decodeFileContentsEnvelopeInternal(bytes);
  }

  /// Annotate [path] line by line in the repo identified by [handleId]
  /// (Story 9.4) — the CLI's `jj file annotate`.
  ///
  /// Sends a [FileAnnotateCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<FileAnnotation>` bytes into a `List<AnnotationLine>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.path_not_found`, `jj.not_a_file`, `jj.change_not_found`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.fileAnnotate].
  Future<WarnedList<repo_ffi_file.AnnotationLine>> fileAnnotate(
    int handleId, {
    required String path,
    String? revision,
  }) async {
    final Uint8List bytes = await send(
      FileAnnotateCommand(commandId: _correlator.allocateId(), handleId: handleId, revision: revision, path: path),
    );
    return repo_ffi_file.decodeFileAnnotationEnvelopeInternal(bytes);
  }

  /// Search the files of a revision for [pattern] in the repo identified by
  /// [handleId] (Story 9.4) — the CLI's `jj file search`.
  ///
  /// Sends a [FileSearchCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<FileSearch>` bytes into a [repo_ffi_file.FileSearch].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`). Completes with a [StateError]
  /// after [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.fileSearch].
  Future<repo_ffi_file.FileSearch> fileSearch(
    int handleId, {
    required String pattern,
    String? revision,
    List<String> paths = const <String>[],
    bool nameOnly = false,
    repo_ffi_file.FileSearchBinary binary = repo_ffi_file.FileSearchBinary.detect,
  }) async {
    final Uint8List bytes = await send(
      FileSearchCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        revision: revision,
        pattern: pattern,
        paths: paths,
        nameOnly: nameOnly,
        binary: binary,
      ),
    );
    return repo_ffi_file.decodeFileSearchEnvelopeInternal(bytes);
  }

  /// Import the backing git repo's refs into jj's view, in the repo identified by
  /// [handleId] (Story 9.5) — the CLI's `jj git import`.
  ///
  /// In a colocated workspace the pre-verb snapshot has already imported the
  /// refs — see [RepoHandle.gitImport]. If nothing needed importing, no operation is written
  /// and `mutation.newOpId` is the pre-call op-log head. A ref that could not be
  /// imported lands in `failedRefNames` and does NOT fail the call.
  ///
  /// Sends a [GitImportCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<GitImportResult>` bytes into a [repo_ffi_git.GitImportResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.not_a_git_repo`, `jj.config_error`). Completes with a [StateError] after
  /// [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.gitImport].
  Future<repo_ffi_git.GitImportResult> gitImport(int handleId) async {
    final Uint8List bytes = await send(GitImportCommand(commandId: _correlator.allocateId(), handleId: handleId));
    return repo_ffi_git.decodeGitImportResultEnvelopeInternal(bytes);
  }

  /// Write jj's bookmarks and tags back to the backing git repo, in the repo
  /// identified by [handleId] (Story 9.5) — the CLI's `jj git export`.
  ///
  /// Sends a [GitExportCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<GitExportResult>` bytes into a [repo_ffi_git.GitExportResult].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.not_a_git_repo`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by [RepoHandle.gitExport].
  Future<repo_ffi_git.GitExportResult> gitExport(int handleId) async {
    final Uint8List bytes = await send(GitExportCommand(commandId: _correlator.allocateId(), handleId: handleId));
    return repo_ffi_git.decodeGitExportResultEnvelopeInternal(bytes);
  }

  /// Report whether the workspace identified by [handleId] is colocated with Git
  /// (Story 9.45) — see [RepoHandle.gitColocationStatus].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.not_a_git_repo`). Completes with a [StateError] after [close].
  Future<repo_ffi_git.GitColocationStatus> gitColocationStatus(int handleId) async {
    final Uint8List bytes = await send(
      GitColocationStatusCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_git.decodeGitColocationStatusEnvelopeInternal(bytes);
  }

  /// Convert the workspace identified by [handleId] into a colocated one (Story
  /// 9.45) — see [RepoHandle.gitColocationEnable].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`). Completes with a [StateError] after [close].
  Future<repo_ffi_git.GitColocationResult> gitColocationEnable(int handleId) async {
    final Uint8List bytes = await send(
      GitColocationEnableCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_git.decodeGitColocationResultEnvelopeInternal(bytes);
  }

  /// Convert the workspace identified by [handleId] into a non-colocated one
  /// (Story 9.45) — see [RepoHandle.gitColocationDisable].
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`). Completes with a [StateError] after [close].
  Future<repo_ffi_git.GitColocationResult> gitColocationDisable(int handleId) async {
    final Uint8List bytes = await send(
      GitColocationDisableCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_git.decodeGitColocationResultEnvelopeInternal(bytes);
  }

  /// Register a new git remote in the repo identified by [handleId] (Story 9.5).
  ///
  /// Sends a [GitRemoteAddCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.remote_exists`, `jj.invalid_input`, `jj.not_a_git_repo`). Completes with
  /// a [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.gitRemoteAdd].
  Future<repo_ffi_mutate.MutationResult> gitRemoteAdd(
    int handleId, {
    required String name,
    required String url,
    String? pushUrl,
  }) async {
    final Uint8List bytes = await send(
      GitRemoteAddCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        name: name,
        url: url,
        pushUrl: pushUrl,
      ),
    );
    return repo_ffi_git.decodeGitRemoteEnvelopeInternal(bytes);
  }

  /// Remove a git remote and forget its bookmarks, in the repo identified by
  /// [handleId] (Story 9.5).
  ///
  /// Sends a [GitRemoteRemoveCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.remote_not_found`, `jj.remote_nonstandard_config`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.gitRemoteRemove].
  Future<repo_ffi_mutate.MutationResult> gitRemoteRemove(int handleId, String name) async {
    final Uint8List bytes = await send(
      GitRemoteRemoveCommand(commandId: _correlator.allocateId(), handleId: handleId, name: name),
    );
    return repo_ffi_git.decodeGitRemoteEnvelopeInternal(bytes);
  }

  /// Rename a git remote in the repo identified by [handleId] (Story 9.5).
  ///
  /// Sends a [GitRemoteRenameCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.remote_not_found`, `jj.remote_exists`, `jj.invalid_input`,
  /// `jj.remote_nonstandard_config`). Completes with a [StateError] after [close];
  /// the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.gitRemoteRename].
  Future<repo_ffi_mutate.MutationResult> gitRemoteRename(int handleId, String oldName, String newName) async {
    final Uint8List bytes = await send(
      GitRemoteRenameCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        oldName: oldName,
        newName: newName,
      ),
    );
    return repo_ffi_git.decodeGitRemoteEnvelopeInternal(bytes);
  }

  /// Re-point a git remote's fetch and/or push URL, in the repo identified by
  /// [handleId] (Story 9.5). Never writes an operation.
  ///
  /// Sends a [GitRemoteSetUrlCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.remote_not_found`, `jj.invalid_input`). Completes with a [StateError]
  /// after [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.gitRemoteSetUrl].
  Future<repo_ffi_mutate.MutationResult> gitRemoteSetUrl(
    int handleId, {
    required String name,
    String? url,
    String? pushUrl,
  }) async {
    final Uint8List bytes = await send(
      GitRemoteSetUrlCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        name: name,
        url: url,
        pushUrl: pushUrl,
      ),
    );
    return repo_ffi_git.decodeGitRemoteEnvelopeInternal(bytes);
  }

  /// Show each revision [revset] denotes with what it changed, in the repo
  /// identified by [handleId] (Story 9.6) — the CLI's `jj show`.
  ///
  /// A `null` [revset] applies the CLI's own default `@`. [revset] is an
  /// EXPRESSION, not a change id, so entries are per COMMIT: a revset naming two
  /// commits of ONE divergent change yields two entries with the same `Change.id`.
  /// A BARE divergent change-id symbol is REFUSED by jj-lib's own `SymbolResolver`
  /// (`jj.revset_resolution_error`), exactly as `jj show <divergent-id>` fails in
  /// the CLI; union the two COMMIT hexes to address both. Unlike [interdiff]'s
  /// two SINGLE revisions, a revset can also name a set and use aliases. This read
  /// writes no operation.
  ///
  /// [limit] is a ZANSHIN-SIDE cap the CLI has no counterpart for, applied in RAW
  /// REVSET order; `null` is the CLI-parity default (unbounded) and `0` is an
  /// empty result, not an error. A limit above the wire field's `uint` ceiling
  /// (4294967295) SATURATES there rather than wrapping to an empty result; a
  /// negative [limit] is an [ArgumentError].
  ///
  /// Sends a [ShowCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<ShowView>` bytes into a `List<ShowEntry>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`).
  /// Completes with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.show].
  Future<WarnedList<repo_ffi_commit_views.ShowEntry>> show(int handleId, {String? revset, int? limit}) async {
    // WHY here and not only in the adapter: the adapter runs in the WORKER
    // isolate, where a throw is caught by the dispatch loop and comes back as
    // `internal.dispatch_error` — not as the [ArgumentError] this method and
    // [RepoHandle.show] both document. Rejecting on the calling side keeps the
    // documented type and spares the round trip. The adapter keeps its own guard
    // as the backstop for a direct caller.
    if (limit != null && limit < 0) {
      throw ArgumentError.value(limit, 'limit', 'must not be negative');
    }
    final Uint8List bytes = await send(
      ShowCommand(commandId: _correlator.allocateId(), handleId: handleId, revset: revset, limit: limit),
    );
    return repo_ffi_commit_views.decodeShowViewEnvelopeInternal(bytes);
  }

  /// Walk the evolution of the changes [revset] denotes, in the repo identified
  /// by [handleId] (Story 9.6) — the CLI's `jj evolog`.
  ///
  /// [limit] is applied in WALK order (the CLI limits before reversing); `0` is an
  /// empty result, not an error, and a limit above the wire field's `uint` ceiling
  /// (4294967295) SATURATES there rather than wrapping to an empty result. A
  /// negative [limit] is an [ArgumentError]. This read writes no operation of its own.
  ///
  /// Sends an [EvologCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<EvologView>` bytes into a `List<EvologEntry>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`).
  /// Completes with a [StateError] after [close]; the close-guard [StateError] is
  /// delivered synchronously by [RepoHandle.evolog].
  Future<WarnedList<repo_ffi_commit_views.EvologEntry>> evolog(int handleId, {String? revset, int? limit}) async {
    // WHY here and not only in the adapter: the adapter runs in the WORKER
    // isolate, where a throw is caught by the dispatch loop and comes back as
    // `internal.dispatch_error` — not as the [ArgumentError] this method and
    // [RepoHandle.evolog] both document. Rejecting on the calling side keeps the
    // documented type and spares the round trip. The adapter keeps its own guard
    // as the backstop for a direct caller.
    if (limit != null && limit < 0) {
      throw ArgumentError.value(limit, 'limit', 'must not be negative');
    }
    final Uint8List bytes = await send(
      EvologCommand(commandId: _correlator.allocateId(), handleId: handleId, revset: revset, limit: limit),
    );
    return repo_ffi_commit_views.decodeEvologViewEnvelopeInternal(bytes);
  }

  /// Compare what two revisions each CHANGE, with the parent difference factored
  /// out, in the repo identified by [handleId] (Story 9.6) — the CLI's
  /// `jj interdiff`.
  ///
  /// Each side is a single revision in one of the two `RevisionRef` currencies: a
  /// `ChangeIdRef` (reverse-hex change-id prefix, resolving only to the currently
  /// VISIBLE commit) or a `CommitIdRef` (commit-id hex prefix, resolved through
  /// the index and therefore reaching a HIDDEN commit — which is how [evolog]'s
  /// predecessors are fed back in). Both inherit the CLI `resolve_single_rev`'s
  /// ambiguity REFUSAL; a revset expression is unaddressable on either arm. An
  /// absent side is `@`;
  /// omitting BOTH is refused with `jj.invalid_input`. No
  /// `renamed`/`copied` entry is ever produced — `interdiff` passes no copy
  /// records, the CLI's own asymmetry with `show`. This read writes no operation of its own.
  ///
  /// `InterdiffView.baseHasConflicts` reports whether the REBASED `from` tree —
  /// the left side of the diff — is conflicted; that never turns the call into a
  /// refusal, and it describes the TREE, not the filtered result.
  ///
  /// Sends an [InterdiffCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<InterdiffView>` bytes into an `InterdiffView`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.change_not_found`). Completes with a [StateError]
  /// after [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.interdiff].
  Future<repo_ffi_commit_views.InterdiffView> interdiff(
    int handleId, {
    repo_ffi_commit_views.RevisionRef? from,
    repo_ffi_commit_views.RevisionRef? to,
    List<String> paths = const <String>[],
  }) async {
    final Uint8List bytes = await send(
      InterdiffCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        from: from,
        to: to,
        paths: paths,
      ),
    );
    return repo_ffi_commit_views.decodeInterdiffViewEnvelopeInternal(bytes);
  }

  /// List every workspace with its working-copy commit and root directory, in the
  /// repo identified by [handleId] (Story 9.7) — the CLI's `jj workspace list`.
  ///
  /// The name/commit columns are `View::wc_commit_ids()`'s own pair, in jj-lib's
  /// lexicographic order; the path half comes from the workspace store. A row's
  /// `root` is `null` when the path cannot be reported (no recorded path, an
  /// unreadable store, or a directory that moved or was deleted) — that never
  /// fails the listing, which is the CLI's own degradation. This read writes no operation of its own —
  /// the pre-verb snapshot may write one.
  ///
  /// Sends a [WorkspaceListCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<WorkspaceList>` bytes into a `List<WorkspaceEntry>`.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.workspaces].
  Future<WarnedList<repo_ffi_workspace.WorkspaceEntry>> workspaces(int handleId) async {
    final Uint8List bytes = await send(
      WorkspaceListCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_workspace.decodeWorkspaceListEnvelopeInternal(bytes);
  }

  /// Return one workspace's absolute root directory, in the repo identified by
  /// [handleId] (Story 9.7) — the CLI's `jj workspace root [--name]`.
  ///
  /// Both forms first run the CLI's command start-up (the secure-config fix-up,
  /// the effective config), which can refuse `jj.config_error`; its warnings
  /// ride the result and the exception. A `null` [name] is the CLI's own
  /// default, the CURRENT workspace, and then reads the workspace loader alone.
  /// A PRESENT [name], even the current workspace's own, also runs the start-up
  /// environment and goes through the workspace store and can REFUSE or WARN,
  /// because the CLI's named path never shortcuts to the loader; a recorded
  /// directory that does not exist comes back with a
  /// `jj.workspace_path_inaccessible` warning. An explicitly empty [name] is a
  /// VALUE, not an absence. This read opens no transaction; only the named
  /// form's head load may write an operation, reconciling divergent heads in
  /// this workspace as the CLI's does.
  ///
  /// Sends a [WorkspaceRootCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<WorkspaceRoot>` bytes into the path and the call's
  /// warnings.
  ///
  /// Throws [ArgumentError] if [name] contains an interior NUL (U+0000). Throws
  /// [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.config_error`, `jj.workspace_not_found`,
  /// `jj.workspace_no_recorded_path`, `jj.jj_lib_error`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.workspaceRoot].
  Future<repo_ffi_workspace.WorkspaceRootResult> workspaceRoot(int handleId, {String? name}) async {
    // WHY here and not only in the adapter: the adapter runs in the WORKER
    // isolate, where a throw is caught by the dispatch loop and comes back as
    // `internal.dispatch_error` — not as the [ArgumentError] this method and
    // [RepoHandle.workspaceRoot] both document. Rejecting on the calling side
    // keeps the documented type and spares the round trip. The adapter keeps its
    // own guard as the backstop for a direct caller. (Same fix Story 9.6's
    // review made for `evolog`'s negative limit.)
    rejectInteriorNul(name, 'name');
    final Uint8List bytes = await send(
      WorkspaceRootCommand(commandId: _correlator.allocateId(), handleId: handleId, name: name),
    );
    return repo_ffi_workspace.decodeWorkspaceRootEnvelopeInternal(bytes);
  }

  /// Add a workspace to the repo identified by [handleId] (Story 9.23) — the
  /// CLI's `jj workspace add`, every argument passed through.
  ///
  /// [destination] is resolved against the current workspace root; a `null`
  /// [name] names the workspace after its final component; [revisions] (the
  /// CLI's `-r` revsets, empty = the current `@`'s parents), [messageParagraphs]
  /// (`-m`), [colocate] (`--colocate` / `--no-colocate`, `null` = the CLI's
  /// default) and [sparse] (`--sparse-patterns`) cross unchanged. The new
  /// workspace is opened with `openRepo(result.workspaceRoot)`.
  ///
  /// Sends a [WorkspaceAddCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<WorkspaceAddResult>` bytes.
  ///
  /// Throws [ArgumentError] if an argument contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (`jj.invalid_input`,
  /// `jj.workspace_exists`, `jj.destination_not_empty`,
  /// `jj.git_worktree_failed`, the revset codes, …). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.workspaceAdd].
  Future<repo_ffi_workspace.WorkspaceAddResult> workspaceAdd(
    int handleId, {
    required String destination,
    String? name,
    List<String> revisions = const [],
    List<String> messageParagraphs = const [],
    bool? colocate,
    repo_ffi_workspace.SparseInheritance sparse = repo_ffi_workspace.SparseInheritance.copy,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(destination, 'destination');
    rejectInteriorNul(name, 'name');
    rejectInteriorNuls(revisions, 'revisions');
    rejectInteriorNuls(messageParagraphs, 'messageParagraphs');
    final Uint8List bytes = await send(
      WorkspaceAddCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        destination: destination,
        name: name,
        revisions: revisions,
        messageParagraphs: messageParagraphs,
        colocate: colocate,
        sparse: sparse,
      ),
    );
    return repo_ffi_workspace.decodeWorkspaceAddEnvelopeInternal(bytes);
  }

  /// Bring the stale working copy of the repo identified by [handleId] up to
  /// date (Story 9.23) — the CLI's `jj workspace update-stale`.
  ///
  /// Runs no pre-verb snapshot — it is the recovery a `jj.stale_working_copy`
  /// refusal names. The reply's `precondition` (recorded for
  /// [lastPreconditionOf]) is the recovery's trailing snapshot report.
  ///
  /// Sends a [WorkspaceUpdateStaleCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<StaleRecovery>` bytes.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (`ffi.invalid_handle`,
  /// `jj.concurrent_working_copy`, `jj.config_error`, `jj.stale_working_copy`,
  /// `jj.jj_lib_error`).
  /// Completes with a [StateError] after [close]; the close-guard [StateError]
  /// is delivered synchronously by [RepoHandle.workspaceUpdateStale].
  Future<repo_ffi_workspace.StaleRecovery> workspaceUpdateStale(int handleId) async {
    final Uint8List bytes = await send(
      WorkspaceUpdateStaleCommand(commandId: _correlator.allocateId(), handleId: handleId),
    );
    return repo_ffi_workspace.decodeStaleRecoveryEnvelopeInternal(bytes);
  }

  /// Forget workspaces of the repo identified by [handleId] (Story 9.13) — the
  /// CLI's `jj workspace forget`. See [RepoHandle.workspaceForget].
  ///
  /// Sends a [WorkspaceRemoveCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<WorkspaceRemoveResult>` bytes.
  ///
  /// Throws [ArgumentError] if a name contains an interior NUL (U+0000). Throws
  /// [ZanshinFfiException] on FFI errors. Completes with a [StateError] after
  /// [close].
  Future<repo_ffi_workspace.WorkspaceRemoveResult> workspaceForget(int handleId, List<String> names) =>
      _workspaceRemove(handleId, names, remove: false);

  /// Remove workspaces of the repo identified by [handleId] and delete their
  /// directories (Story 9.13) — the CLI's `jj workspace remove`. See
  /// [RepoHandle.workspaceRemove]. Throws as [workspaceForget].
  Future<repo_ffi_workspace.WorkspaceRemoveResult> workspaceRemove(int handleId, List<String> names) =>
      _workspaceRemove(handleId, names, remove: true);

  /// Rename the current workspace of the repo identified by [handleId] (Story
  /// 9.13) — the CLI's `jj workspace rename`. See [RepoHandle.workspaceRename].
  ///
  /// Sends a [WorkspaceRenameCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if [newName] contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors. Completes with a [StateError]
  /// after [close].
  Future<repo_ffi_mutate.MutationResult> workspaceRename(int handleId, String newName) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(newName, 'newName');
    final Uint8List bytes = await send(
      WorkspaceRenameCommand(commandId: _correlator.allocateId(), handleId: handleId, newName: newName),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Return the object half of each commit in [commitIds] — author, committer
  /// timestamp, FULL description, conflict, empty — read at the pinned operation
  /// [operationId], in [commitIds]' order, in the repo identified by [handleId]
  /// (Story 4.10).
  ///
  /// The continuation of the graph topology call's `jj log`, pinned to the
  /// operation that call returned: it runs no pre-verb snapshot (so
  /// `lastPrecondition` is untouched), records no warning (the result's
  /// `warnings` is always empty) and writes no operation. Ids are FULL hex only.
  ///
  /// Sends a [CommitContentsCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<CommitContents>` bytes.
  ///
  /// Throws [ArgumentError] if [operationId] or any commit id contains an
  /// interior NUL (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.operation_not_found`,
  /// `jj.change_not_found`, `jj.jj_lib_error`). Completes with a [StateError]
  /// after [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.commitContents].
  Future<WarnedList<repo_ffi_commit_contents.CommitContent>> commitContents(
    int handleId, {
    required String operationId,
    required List<String> commitIds,
    List<String> extraOperationIds = const [],
  }) async {
    // WHY here and not only in the adapter: the adapter runs in the WORKER
    // isolate, where a throw comes back as `internal.dispatch_error` rather than
    // the documented [ArgumentError] (same rule as [workspaceRoot]).
    rejectInteriorNul(operationId, 'operationId');
    rejectInteriorNuls(extraOperationIds, 'extraOperationIds');
    rejectInteriorNuls(commitIds, 'commitIds');
    final Uint8List bytes = await send(
      CommitContentsCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        operationId: operationId,
        commitIds: commitIds,
        extraOperationIds: extraOperationIds,
      ),
    );
    return repo_ffi_commit_contents.decodeCommitContentsEnvelopeInternal(bytes);
  }

  /// Count each revset in [expressions] at the PINNED operation [operationId],
  /// capped at [cap], in the repo identified by [handleId] (Story 9.25).
  ///
  /// Runs no pre-verb snapshot (so `lastPrecondition` is untouched) and writes
  /// no operation. An expression that does not parse, resolve or evaluate
  /// carries its own `RevsetCount.error`; only call-level faults throw.
  ///
  /// Throws [ArgumentError] if [operationId] or an expression contains an
  /// interior NUL (U+0000), or if [cap] is negative. Throws
  /// [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.operation_not_found`, `jj.config_error`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close].
  Future<repo_ffi_revset_search.RevsetCounts> revsetCounts(
    int handleId, {
    required String operationId,
    required List<String> expressions,
    required int cap,
  }) async {
    // WHY here: a throw in the worker isolate comes back as
    // `internal.dispatch_error`, not as the documented [ArgumentError].
    rejectInteriorNul(operationId, 'operationId');
    rejectInteriorNuls(expressions, 'expressions');
    RangeError.checkNotNegative(cap, 'cap');
    final Uint8List bytes = await send(
      RevsetCountsCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        operationId: operationId,
        expressions: expressions,
        cap: cap,
      ),
    );
    return repo_ffi_revset_search.decodeRevsetCountsEnvelopeInternal(bytes);
  }

  /// List at most [limit] commits [expression] denotes at the PINNED operation
  /// [operationId], in the revset's iteration order, in the repo identified by
  /// [handleId] (Story 9.25). [shortPrefixes] disambiguates the symbols and
  /// gives the prefix lengths; empty = none. [since] is the earlier operation
  /// [expression] is evaluated at, see `RepoHandle.findChanges`.
  ///
  /// Runs no pre-verb snapshot (so `lastPrecondition` is untouched) and writes
  /// no operation.
  ///
  /// Throws [ArgumentError] if a string contains an interior NUL (U+0000), or
  /// if [limit] is negative. Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.operation_not_found`,
  /// `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`,
  /// `jj.jj_lib_error`). Completes with a [StateError] after [close].
  Future<repo_ffi_revset_search.FoundChanges> findChanges(
    int handleId, {
    required String operationId,
    required String expression,
    required int limit,
    required String shortPrefixes,
    String? since,
  }) async {
    rejectInteriorNul(operationId, 'operationId');
    rejectInteriorNul(expression, 'expression');
    rejectInteriorNul(shortPrefixes, 'shortPrefixes');
    rejectInteriorNul(since, 'since');
    RangeError.checkNotNegative(limit, 'limit');
    final Uint8List bytes = await send(
      FindChangesCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        operationId: operationId,
        expression: expression,
        limit: limit,
        shortPrefixes: shortPrefixes,
        since: since,
      ),
    );
    return repo_ffi_revset_search.decodeFoundChangesEnvelopeInternal(bytes);
  }

  /// Create local bookmarks pointing at one revision, in the repo identified by
  /// [handleId] (Story 9.8) — the CLI's `jj bookmark create`.
  ///
  /// [names] are EXACT, DECODED bookmark names — the revset quoting the CLI
  /// requires is terminal input syntax the GUI replaces. A `null` [revision] is
  /// the CLI's own `-r` default `@` (snapshotted first, as in the CLI); it is a
  /// jj reverse-hex CHANGE id, so a divergent one is refused, never guessed.
  /// Both per-name preconditions run in ARGUMENT order and are FAIL-FAST: a run
  /// whose second name already exists creates nothing and writes no operation.
  /// A created name is auto-tracked as in the CLI: on every remote with a
  /// remote view whose `remotes.<r>.auto-track-bookmarks` /
  /// `auto-track-created-bookmarks` matches it, the `name@remote` row becomes
  /// tracked. Warnings: `jj.bookmark_target_empty`, then
  /// `jj.bookmark_auto_track_existing` per remote that already holds the name.
  ///
  /// Sends a [BookmarkCreateCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if any name or [revision] contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.change_not_found`,
  /// `jj.bookmark_exists`, `jj.bookmark_tracked_remote_exists`,
  /// `jj.config_error` — e.g. an unparsable `remotes.<r>.auto-track-*` value).
  /// Completes with a [StateError] after [close]; the close-guard [StateError]
  /// is delivered synchronously by [RepoHandle.bookmarkCreate].
  Future<repo_ffi_mutate.MutationResult> bookmarkCreate(
    int handleId,
    List<String> names, {
    String? revision,
  }) async {
    // WHY here and not only in the adapter: the adapter runs in the WORKER
    // isolate, where a throw is caught by the dispatch loop and comes back as
    // `internal.dispatch_error` — not as the [ArgumentError] this method and
    // [RepoHandle.bookmarkCreate] both document. Rejecting on the calling side
    // keeps the documented type and spares the round trip. The adapter keeps its
    // own guard as the backstop for a direct caller. (Same fix Stories 9.6 and
    // 9.7 each had to make in review.)
    rejectInteriorNuls(names, 'names');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      BookmarkCreateCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        names: names,
        revision: revision,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Delete the local bookmarks matching [names], in the repo identified by
  /// [handleId] (Story 9.8) — the CLI's `jj bookmark delete`.
  ///
  /// [names] are string PATTERNS, unioned and passed through verbatim: `exact:`,
  /// `glob:`, `regex:`, `substring:` and the `~`/`&`/`|` operators all work, and
  /// a BARE pattern is a GLOB, so a name containing `*`, `?` or `[` needs
  /// `exact:"…"`. Matching NOTHING is a SUCCESS that writes no operation, so the
  /// returned `newOpId` is the pre-call op-log head. A tracked `name@remote`
  /// survives by design and keeps showing up in [bookmarks].
  ///
  /// Sends a [BookmarkDeleteCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if any name contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`). Completes with a [StateError] after [close]; the
  /// close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.bookmarkDelete].
  Future<repo_ffi_mutate.MutationResult> bookmarkDelete(int handleId, List<String> names) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    final Uint8List bytes = await send(
      BookmarkDeleteCommand(commandId: _correlator.allocateId(), handleId: handleId, names: names),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Move existing local bookmarks to one revision, in the repo identified by
  /// [handleId] (Story 9.19) — the CLI's `jj bookmark move`. See
  /// [RepoHandle.bookmarkMove].
  ///
  /// Sends a [BookmarkMoveCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a name, a [from] revset or [to] contains an
  /// interior NUL (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.revset_parse_error`,
  /// `jj.revset_resolution_error`). Completes with a [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> bookmarkMove(
    int handleId,
    List<String> names, {
    List<String> from = const [],
    String? to,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNuls(from, 'from');
    rejectInteriorNul(to, 'to');
    final Uint8List bytes = await send(
      BookmarkMoveCommand(commandId: _correlator.allocateId(), handleId: handleId, names: names, from: from, to: to),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Advance the closest bookmarks to a revision, in the repo identified by
  /// [handleId] (Story 9.19) — the CLI's `jj bookmark advance`. See
  /// [RepoHandle.bookmarkAdvance].
  ///
  /// Sends a [BookmarkAdvanceCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a name or [to] contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.revset_resolution_error`).
  /// Completes with a [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> bookmarkAdvance(
    int handleId, {
    List<String> names = const [],
    String? to,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNul(to, 'to');
    final Uint8List bytes = await send(
      BookmarkAdvanceCommand(commandId: _correlator.allocateId(), handleId: handleId, names: names, to: to),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Rename a local bookmark, in the repo identified by [handleId] (Story
  /// 9.19) — the CLI's `jj bookmark rename`. See [RepoHandle.bookmarkRename].
  ///
  /// Sends a [BookmarkRenameCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a name contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.bookmark_exists`). Completes with a [StateError]
  /// after [close].
  Future<repo_ffi_mutate.MutationResult> bookmarkRename(
    int handleId,
    String oldName,
    String newName, {
    bool overwriteExisting = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(oldName, 'oldName');
    rejectInteriorNul(newName, 'newName');
    final Uint8List bytes = await send(
      BookmarkRenameCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        oldName: oldName,
        newName: newName,
        overwriteExisting: overwriteExisting,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Create or move local bookmarks to one revision by name, in the repo
  /// identified by [handleId] (Story 9.11) — the CLI's `jj bookmark set`. See
  /// [RepoHandle.bookmarkSet].
  ///
  /// Sends a [BookmarkSetCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a name or [revision] contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`, `jj.change_not_found`).
  /// Completes with a [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> bookmarkSet(
    int handleId,
    List<String> names, {
    String? revision,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      BookmarkSetCommand(commandId: _correlator.allocateId(), handleId: handleId, names: names, revision: revision),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Forget bookmarks, in the repo identified by [handleId] (Story 9.11) — the
  /// CLI's `jj bookmark forget`. See [RepoHandle.bookmarkForget].
  ///
  /// Sends a [BookmarkForgetCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a pattern contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`). Completes with a [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> bookmarkForget(
    int handleId,
    List<String> names, {
    bool includeRemotes = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    final Uint8List bytes = await send(
      BookmarkForgetCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        names: names,
        includeRemotes: includeRemotes,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Start tracking remote bookmarks, in the repo identified by [handleId]
  /// (Story 9.11) — the CLI's `jj bookmark track`. See [RepoHandle.bookmarkTrack].
  ///
  /// Sends a [BookmarkTrackCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a name or remote contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.invalid_input`). Completes with a [StateError]
  /// after [close].
  Future<repo_ffi_mutate.MutationResult> bookmarkTrack(
    int handleId,
    List<String> names, {
    List<String> remotes = const [],
  }) => _bookmarkTrack(handleId, names, remotes, untrack: false);

  /// Stop tracking remote bookmarks, in the repo identified by [handleId]
  /// (Story 9.11) — the CLI's `jj bookmark untrack`. See
  /// [RepoHandle.bookmarkUntrack]. Throws as [bookmarkTrack].
  Future<repo_ffi_mutate.MutationResult> bookmarkUntrack(
    int handleId,
    List<String> names, {
    List<String> remotes = const [],
  }) => _bookmarkTrack(handleId, names, remotes, untrack: true);

  /// Read the tags of the repo identified by [handleId] (Story 9.59) — the rows
  /// `jj tag list --all-remotes` prints, minus the `git` remote's. See
  /// [RepoHandle.tags].
  ///
  /// Sends a [TagsCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<Tags>` bytes. Throws [ZanshinFfiException] on FFI errors (e.g.
  /// `ffi.invalid_handle`, `jj.config_error`, `jj.jj_lib_error`). Completes with
  /// a [StateError] after [close].
  Future<WarnedList<repo_ffi_tags.Tag>> tags(int handleId) async {
    final Uint8List bytes = await send(TagsCommand(commandId: _correlator.allocateId(), handleId: handleId));
    return repo_ffi_tags.decodeTagsEnvelopeInternal(bytes);
  }

  /// Create or move local tags, in the repo identified by [handleId] (Story
  /// 9.59) — the CLI's `jj tag set`. See [RepoHandle.tagSet].
  ///
  /// Sends a [TagSetCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes. Throws [ArgumentError] if a name or
  /// [revision] contains an interior NUL (U+0000). Throws [ZanshinFfiException]
  /// on FFI errors (e.g. `ffi.invalid_handle`, `jj.invalid_input`,
  /// `jj.change_not_found`). Completes with a [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> tagSet(
    int handleId,
    List<String> names, {
    String? revision,
    bool allowMove = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      TagSetCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        names: names,
        revision: revision,
        allowMove: allowMove,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Read the unsigned commits setting tag [name] on [revision] would make
  /// immutable, in the repo identified by [handleId] (Story 11.30). See
  /// [RepoHandle.tagUnsigned].
  ///
  /// Sends a [TagUnsignedCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<UnsignedCommits>` bytes. Throws [ArgumentError] if
  /// [name] or [revision] contains an interior NUL (U+0000). Throws
  /// [ZanshinFfiException] on FFI errors. Completes with a [StateError] after
  /// [close].
  Future<WarnedList<repo_ffi_push.UnsignedCommit>> tagUnsigned(int handleId, String name, {String? revision}) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(name, 'name');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      TagUnsignedCommand(commandId: _correlator.allocateId(), handleId: handleId, name: name, revision: revision),
    );
    return repo_ffi_tags.decodeTagUnsignedEnvelopeInternal(bytes);
  }

  /// Delete local tags, in the repo identified by [handleId] (Story 9.59) — the
  /// CLI's `jj tag delete`. See [RepoHandle.tagDelete].
  ///
  /// Sends a [TagDeleteCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes. Throws [ArgumentError] if a pattern
  /// contains an interior NUL (U+0000). Throws [ZanshinFfiException] on FFI
  /// errors (e.g. `ffi.invalid_handle`, `jj.invalid_input`). Completes with a
  /// [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> tagDelete(int handleId, List<String> names) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    final Uint8List bytes = await send(
      TagDeleteCommand(commandId: _correlator.allocateId(), handleId: handleId, names: names),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Start tracking remote tags, in the repo identified by [handleId] (Story
  /// 9.59) — the CLI's `jj tag track`. See [RepoHandle.tagTrack].
  ///
  /// Sends a [TagTrackCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes. Throws [ArgumentError] if a name or
  /// remote contains an interior NUL (U+0000). Throws [ZanshinFfiException] on
  /// FFI errors (e.g. `ffi.invalid_handle`, `jj.invalid_input`). Completes with
  /// a [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> tagTrack(
    int handleId,
    List<String> names, {
    List<String> remotes = const [],
  }) => _tagTrack(handleId, names, remotes, untrack: false);

  /// Stop tracking remote tags, in the repo identified by [handleId] (Story
  /// 9.59) — the CLI's `jj tag untrack`. See [RepoHandle.tagUntrack]. Throws as
  /// [tagTrack].
  Future<repo_ffi_mutate.MutationResult> tagUntrack(
    int handleId,
    List<String> names, {
    List<String> remotes = const [],
  }) => _tagTrack(handleId, names, remotes, untrack: true);

  /// Start tracking the working-copy paths matching [paths], in the repo
  /// identified by [handleId] (Story 9.22) — the CLI's `jj file track`.
  ///
  /// [paths] are repo-relative PREFIXES; [includeIgnored] is the CLI's
  /// `--include-ignored`. An operation (`track paths`) is ALWAYS written; `@` is
  /// unchanged until the next snapshot (jj's GH #8298).
  ///
  /// Sends a [FileTrackCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<TrackResult>` bytes.
  ///
  /// Throws [ArgumentError] if any path contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.invalid_input`, `jj.concurrent_working_copy`). Completes with a
  /// [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.fileTrack].
  Future<repo_ffi_file_ops.TrackResult> fileTrack(
    int handleId,
    List<String> paths, {
    bool includeIgnored = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(paths, 'paths');
    final Uint8List bytes = await send(
      FileTrackCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        paths: paths,
        includeIgnored: includeIgnored,
      ),
    );
    return repo_ffi_file_ops.decodeTrackResultEnvelopeInternal(bytes);
  }

  /// Stop tracking the working-copy paths matching [paths], in the repo
  /// identified by [handleId] (Story 9.22) — the CLI's `jj file untrack`.
  ///
  /// Every matched path must already be ignored; otherwise the call refuses with
  /// `jj.path_not_ignored` (every offender in the exception's context, one per
  /// line) and writes nothing.
  ///
  /// Sends a [FileUntrackCommand] via [send] and decodes the returned
  /// FlatBuffers `Envelope<UntrackResult>` bytes.
  ///
  /// Throws [ArgumentError] if any path contains an interior NUL (U+0000).
  /// Throws [ZanshinFfiException] on FFI errors. Completes with a [StateError]
  /// after [close]; the close-guard [StateError] is delivered synchronously by
  /// [RepoHandle.fileUntrack].
  Future<repo_ffi_file_ops.UntrackResult> fileUntrack(int handleId, List<String> paths) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(paths, 'paths');
    final Uint8List bytes = await send(
      FileUntrackCommand(commandId: _correlator.allocateId(), handleId: handleId, paths: paths),
    );
    return repo_ffi_file_ops.decodeUntrackResultEnvelopeInternal(bytes);
  }

  /// The ways to ignore [path] in the repo identified by [handleId]. See [RepoHandle.ignoreOptions].
  ///
  /// Throws [ArgumentError] if [path] contains an interior NUL (U+0000). Throws
  /// [ZanshinFfiException] on FFI errors. Completes with a [StateError] after [close].
  Future<repo_ffi_ignore.IgnoreOptions> ignoreOptions(int handleId, String path, {required bool folder}) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    final Uint8List bytes = await send(
      IgnoreOptionsCommand(commandId: _correlator.allocateId(), handleId: handleId, path: path, folder: folder),
    );
    return repo_ffi_ignore.decodeIgnoreOptionsEnvelopeInternal(bytes);
  }

  /// The tracked files [rule] matches in the repo identified by [handleId]. See
  /// [RepoHandle.ignoreMatches].
  ///
  /// Throws [ArgumentError] if [path] or [rule] contains an interior NUL (U+0000). Throws
  /// [ZanshinFfiException] on FFI errors. Completes with a [StateError] after [close].
  Future<List<repo_ffi_ignore.IgnoreMatch>> ignoreMatches(
    int handleId,
    String path,
    repo_ffi_ignore.IgnorePlace place,
    String rule,
  ) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    rejectInteriorNul(rule, 'rule');
    final Uint8List bytes = await send(
      IgnoreMatchesCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        path: path,
        place: place,
        rule: rule,
      ),
    );
    return repo_ffi_ignore.decodeIgnoreMatchesEnvelopeInternal(bytes);
  }

  /// Add [rule] to an ignore file and stop tracking [untrack] in the repo identified by [handleId].
  /// See [RepoHandle.ignore].
  ///
  /// Throws [ArgumentError] if [path], [rule] or a path to untrack contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors. Completes with a [StateError] after
  /// [close].
  Future<repo_ffi_file_ops.UntrackResult> ignore(
    int handleId,
    String path,
    repo_ffi_ignore.IgnorePlace place,
    String rule, {
    List<String> untrack = const [],
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    rejectInteriorNul(rule, 'rule');
    rejectInteriorNuls(untrack, 'untrack');
    final Uint8List bytes = await send(
      IgnoreCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        path: path,
        place: place,
        rule: rule,
        untrack: untrack,
      ),
    );
    return repo_ffi_file_ops.decodeUntrackResultEnvelopeInternal(bytes);
  }

  /// Set ([executable]) or clear the executable bit of the files matching
  /// [paths] in one revision of the repo identified by [handleId] (Story 9.13)
  /// — the CLI's `jj file chmod`. See [RepoHandle.fileChmod].
  ///
  /// Sends a [FileChmodCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a path or [revision] contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors. Completes with a
  /// [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> fileChmod(
    int handleId,
    List<String> paths, {
    required bool executable,
    String? revision,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(paths, 'paths');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      FileChmodCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        paths: paths,
        executable: executable,
        revision: revision,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Replace the content of [path] in one revision of the repo identified by
  /// [handleId] with [content] (Story 9.44) — the CLI's `jj file edit`. See
  /// [RepoHandle.fileEdit].
  ///
  /// Sends a [FileEditCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if [path] or [revision] contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors. Completes with a
  /// [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> fileEdit(
    int handleId,
    String path,
    Uint8List content, {
    String? revision,
    bool restoreDescendants = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNul(path, 'path');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      FileEditCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        path: path,
        content: content,
        revision: revision,
        restoreDescendants: restoreDescendants,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Remove the entries matching [paths] from one revision of the repo
  /// identified by [handleId] (Story 9.44) — the CLI's `jj file delete`. See
  /// [RepoHandle.fileDelete].
  ///
  /// Sends a [FileDeleteCommand] via [send] and decodes the returned FlatBuffers
  /// `Envelope<MutationResult>` bytes.
  ///
  /// Throws [ArgumentError] if a path or [revision] contains an interior NUL
  /// (U+0000). Throws [ZanshinFfiException] on FFI errors. Completes with a
  /// [StateError] after [close].
  Future<repo_ffi_mutate.MutationResult> fileDelete(
    int handleId,
    List<String> paths, {
    String? revision,
    bool restoreDescendants = false,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(paths, 'paths');
    rejectInteriorNul(revision, 'revision');
    final Uint8List bytes = await send(
      FileDeleteCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        paths: paths,
        revision: revision,
        restoreDescendants: restoreDescendants,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  /// Snapshot the working copy of the repo identified by [handleId] right now —
  /// and, in a colocated workspace, import the Git HEAD and refs (Story 9.26) —
  /// the CLI's `jj util snapshot`.
  ///
  /// It is exactly the pre-verb snapshot every other handle-scoped verb runs
  /// first, with nothing after it. A clean tree with unchanged refs writes no
  /// operation and reports `wasSnapshotTaken == false`.
  ///
  /// Sends a [SnapshotCommand] via [send] and decodes the report from the
  /// returned envelope's `precondition`, carrying the envelope's warnings.
  ///
  /// Throws [ZanshinFfiException] on FFI errors (e.g. `ffi.invalid_handle`,
  /// `jj.stale_working_copy`, `jj.config_error`, `jj.jj_lib_error`). Completes
  /// with a [StateError] after [close]; the close-guard [StateError] is delivered
  /// synchronously by [RepoHandle.snapshot].
  Future<repo_ffi_precondition.Precondition> snapshot(int handleId) async {
    final Uint8List bytes = await send(SnapshotCommand(commandId: _correlator.allocateId(), handleId: handleId));
    return repo_ffi_precondition.decodeSnapshotEnvelopeInternal(bytes);
  }

  // The config methods below are handle-free, like [detect]: [workspaceRoot] is
  // the CLI's `-R` (`null` = no workspace), so a config that makes [openRepo]
  // fail can still be listed and repaired through these. Every method throws
  // [ArgumentError] for a string argument with an interior NUL (U+0000) and
  // [ZanshinFfiException] for an FFI error (`jj.config_*`, `jj.path_not_found`,
  // `jj.repo_not_found`, …; see `docs/ffi-abi.md`). A [workspaceRoot] makes
  // every one of them but the `gc` pair run the jj CLI's start-up secure-config
  // fix-up first: it may migrate a legacy config, fork a copied repo's or
  // regenerate a missing secure directory on disk, and reports
  // `jj.config_migrated` / `jj.config_copied` / `jj.config_regenerated` as the
  // call's first warnings, ok or error.

  /// `jj config list [NAME] [--user|--repo|--workspace] [--include-defaults]
  /// [--include-overridden]` — every value of the effective stack with its
  /// source, lowest layer first. A [scope] together with [includeDefaults] is
  /// refused (`jj.invalid_input`).
  Future<WarnedList<repo_ffi_config.ConfigEntry>> configList({
    String? workspaceRoot,
    String? name,
    repo_ffi_config.ConfigScope? scope,
    bool includeDefaults = false,
    bool includeOverridden = false,
  }) async {
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    rejectInteriorNul(name, 'name');
    final Uint8List bytes = await send(
      ConfigListCommand(
        commandId: _correlator.allocateId(),
        workspaceRoot: workspaceRoot,
        name: name,
        scope: scope,
        includeDefaults: includeDefaults,
        includeOverridden: includeOverridden,
      ),
    );
    return repo_ffi_config.decodeConfigListEnvelopeInternal(bytes);
  }

  /// `jj config get NAME` — a string unquoted, anything else as TOML text
  /// (with the call's warnings).
  Future<repo_ffi_config.ConfigGetResult> configGet(String name, {String? workspaceRoot}) async {
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    rejectInteriorNul(name, 'name');
    final Uint8List bytes = await send(
      ConfigGetCommand(commandId: _correlator.allocateId(), workspaceRoot: workspaceRoot, name: name),
    );
    return repo_ffi_config.decodeConfigGetEnvelopeInternal(bytes);
  }

  /// `jj config path --user|--repo|--workspace`. Repo / workspace scope CREATES
  /// the secure config directory and id file when missing (the CLI's side effect).
  Future<WarnedList<String>> configPath(repo_ffi_config.ConfigScope scope, {String? workspaceRoot}) async {
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    final Uint8List bytes = await send(
      ConfigPathCommand(commandId: _correlator.allocateId(), workspaceRoot: workspaceRoot, scope: scope),
    );
    return repo_ffi_config.decodeConfigPathEnvelopeInternal(bytes);
  }

  /// `jj config set --<scope>|--file PATH NAME VALUE`. [value] is TOML text (a
  /// bare string when it does not look like TOML). [target] picks the file as
  /// the CLI does since jj 0.45: a scope's FIRST file, or one named file, which
  /// must be a location jj recognizes (else `jj.config_unrecognized_file`). The
  /// config write itself writes no operation; only the `user.name`/`user.email`
  /// check's snapshot may (a dirty `@`), exactly as the CLI's `check_wc_author`.
  Future<repo_ffi_config.ConfigSetResult> configSet(
    repo_ffi_config.ConfigTarget target,
    String name,
    String value, {
    String? workspaceRoot,
  }) async {
    rejectInteriorNuls([name, value], 'name/value');
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    _rejectTargetNul(target);
    final Uint8List bytes = await send(
      ConfigSetCommand(
        commandId: _correlator.allocateId(),
        workspaceRoot: workspaceRoot,
        target: target,
        name: name,
        value: value,
      ),
    );
    return repo_ffi_config.decodeConfigSetEnvelopeInternal(bytes);
  }

  /// `jj config unset --<scope>|--file PATH NAME`, [target] as in [configSet];
  /// returns the file written (and the call's warnings).
  Future<repo_ffi_config.ConfigUnsetResult> configUnset(
    repo_ffi_config.ConfigTarget target,
    String name, {
    String? workspaceRoot,
  }) async {
    rejectInteriorNul(name, 'name');
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    _rejectTargetNul(target);
    final Uint8List bytes = await send(
      ConfigUnsetCommand(
        commandId: _correlator.allocateId(),
        workspaceRoot: workspaceRoot,
        target: target,
        name: name,
      ),
    );
    return repo_ffi_config.decodeConfigUnsetEnvelopeInternal(bytes);
  }

  /// `jj config edit`, editor half 1: the file [target] picks (as in
  /// [configSet]) and its exact text, creating an absent file first (as the CLI
  /// does before starting the editor).
  Future<repo_ffi_config.ConfigFileText> configFileRead(
    repo_ffi_config.ConfigTarget target, {
    String? workspaceRoot,
  }) async {
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    _rejectTargetNul(target);
    final Uint8List bytes = await send(
      ConfigFileReadCommand(
        commandId: _correlator.allocateId(),
        workspaceRoot: workspaceRoot,
        target: target,
      ),
    );
    return repo_ffi_config.decodeConfigFileTextEnvelopeInternal(bytes);
  }

  /// `jj config edit`, editor half 2: replaces the file's text — refused with
  /// `jj.config_parse_error` (nothing written) unless [text] is valid TOML.
  Future<repo_ffi_config.ConfigFileWriteResult> configFileWrite(
    String path,
    String text, {
    String? workspaceRoot,
  }) async {
    rejectInteriorNuls([path, text], 'path/text');
    rejectInteriorNul(workspaceRoot, 'workspaceRoot');
    final Uint8List bytes = await send(
      ConfigFileWriteCommand(commandId: _correlator.allocateId(), workspaceRoot: workspaceRoot, path: path, text: text),
    );
    return repo_ffi_config.decodeConfigFileWriteEnvelopeInternal(bytes);
  }

  /// `jj config gc`, half 1: the repo, then the workspace config directories whose path is gone.
  Future<WarnedList<repo_ffi_config.MissingRepoConfig>> configGcList() async {
    final Uint8List bytes = await send(ConfigGcListCommand(commandId: _correlator.allocateId()));
    return repo_ffi_config.decodeConfigGcListEnvelopeInternal(bytes);
  }

  /// `jj config gc`, half 2: deletes those of [configDirs] that are still missing
  /// repo or workspace config directories; everything else rides `failed`.
  Future<repo_ffi_config.ConfigGcResult> configGcDelete(List<String> configDirs) async {
    rejectInteriorNuls(configDirs, 'configDirs');
    final Uint8List bytes = await send(
      ConfigGcDeleteCommand(commandId: _correlator.allocateId(), configDirs: configDirs),
    );
    return repo_ffi_config.decodeConfigGcResultEnvelopeInternal(bytes);
  }

  void _onResponse(dynamic msg) {
    if (msg is! (int, WorkerResponse)) {
      _log.warning('ZanshinWorker: unexpected response type');
      return;
    }
    final (int id, WorkerResponse response) = msg;
    _correlator.resolve(id, response);
  }

  void _onEvent(dynamic msg) {
    if (msg is _NetworkHandleAnnouncement) {
      _announcedHandles[msg.commandId] = msg.handleId;
      return;
    }
    if (msg is! RepoEvent) {
      _log.warning('ZanshinWorker: unexpected event type');
      return;
    }
    _eventsController.add(msg);
  }

  void _onWorkerDeath(Object cause) {
    if (_closed) {
      return;
    }
    _log.warning('ZanshinWorker: worker died unexpectedly');
    _closed = true;
    // FFI-only, any-isolate-safe (AD-2 exemption): the worker cannot cooperate
    // in an unexpected death, so main clears the sink itself — BEFORE the
    // kill: events::dispatch holds the sink lock across the callback
    // invocation, so once unregister returns no in-flight dispatch can still
    // reach the callable, and the kill below cannot race a delivery. Any
    // dispatch thread still holding an open session from the dead worker now
    // hits an empty sink and drops; the event-in-flight-at-the-instant-of-death
    // residual race is documented as accepted (docs/ffi-abi.md "Async events").
    unregisterEventSink();
    // Kill the worker: with errorsAreFatal:false an uncaught worker error is
    // reported but does NOT terminate the isolate, so without this the "dead"
    // worker would keep running and leak its FFI handles. Idempotent — the
    // _closed guard above prevents a double kill via close().
    _isolate.kill(priority: Isolate.immediate);
    _correlator.failAll(cause);
    _teardown();
  }

  // Exit-port handler once the handshake is done: the exit event is the proof
  // the isolate actually terminated (naturally, via the graceful-close
  // backstop kill, or via _onWorkerDeath's kill).
  void _onExitEvent() {
    if (!_exited.isCompleted) {
      _exited.complete();
    }
    if (_closed) {
      // Graceful close (or post-death teardown already ran): finish the exit-
      // port cleanup that _teardown deferred so this event could be observed.
      _exitSub?.cancel().ignore();
      _exitSub = null;
      _exitPort.close();
      return;
    }
    _onWorkerDeath(StateError('Worker isolate exited unexpectedly'));
  }

  void _teardown() {
    // Cancel before closing ports; port close also ends subscriptions implicitly.
    _responseSub?.cancel().ignore();
    _eventSub?.cancel().ignore();
    _errorSub?.cancel().ignore();
    _responseSub = null;
    _eventSub = null;
    _errorSub = null;
    _responsePort.close();
    _eventPort.close();
    _errorPort.close();
    _eventsController.close().ignore();
    _lastPreconditions.clear();
    if (_exited.isCompleted) {
      _exitSub?.cancel().ignore();
      _exitSub = null;
      _exitPort.close();
    }
    // else: _onExitEvent completes _exited on the isolate's exit event and
    // closes the exit port itself — keeping it open until then is what lets
    // tests observe that the isolate is actually gone (AC 15/15b).
  }

  /// Sends a network call's command through [start] and wraps it as a
  /// [NetworkOperation] (Story 9.52): its `progress` is [events] filtered by
  /// [operation] and the handle id [handleId] answers (null until the handle is
  /// known), subscribed BEFORE the command goes out so no event is missed. A
  /// closed worker fails the result with a [StateError], as every command's
  /// future does.
  NetworkOperation<T> _networkOperation<T>({
    required int commandId,
    required String operation,
    required ValueGetter<int?> handleId,
    required AsyncValueGetter<T> start,
  }) {
    final progress = StreamController<ProgressEvent>();
    final StreamSubscription<RepoEvent> subscription = _eventsController.stream.listen((event) {
      if (event is ProgressEvent && event.operation == operation && event.handleId == handleId()) {
        progress.add(event);
      }
    });
    final Future<T> result = Future.sync(start);
    var done = false;
    result.whenComplete(() {
      done = true;
      _announcedHandles.remove(commandId);
      subscription.cancel().ignore();
      progress.close().ignore();
    }).ignore();
    return NetworkOperation<T>(
      result: result,
      progress: progress.stream,
      cancel: () => done ? Future<void>.value() : _cancelNetwork(commandId),
    );
  }

  Future<void> _cancelNetwork(int targetCommandId) async {
    if (_closed) {
      return;
    }
    await _sendCommand(
      NetworkCancelCommand(commandId: _correlator.allocateId(), targetCommandId: targetCommandId),
    ).then<void>(
      (_) {},
      // The worker closed or died before it answered: nothing is left to cancel.
      onError: (Object _) {},
    );
  }

  /// A creation's reply: the [CreatedRepoHandle] with the report its ok
  /// envelope carries (Story 9.33), or the refusal as [ZanshinFfiException].
  CreatedRepoHandle _createdOrThrow(WorkerResponse response) {
    switch (response) {
      case HandleResult(:final int handleId, :final Uint8List bytes):
        final repo_ffi_precondition.CreationReport report = repo_ffi_precondition.decodeCreationReportInternal(bytes);
        return CreatedRepoHandle(
          this,
          handleId,
          warnings: report.warnings,
          precondition: report.precondition,
          trackableRemoteBookmarks: report.trackableRemoteBookmarks,
        );
      case BufferResult(:final Uint8List bytes):
        throw _envelopeToException(bytes);
      case TransferResult():
        throw StateError('a creation received TransferResult — only GraphTopologyCommand replies with one');
      case GraphLayoutResult():
        throw StateError('a creation received GraphLayoutResult — only GraphLayoutCommand replies with one');
    }
  }

  Uint8List _recordPrecondition(WorkerCommand cmd, Uint8List bytes) {
    if (cmd case HandleScopedCommand(:final int handleId)) {
      final repo_ffi_precondition.Precondition? p = repo_ffi_precondition.decodeEnvelopePreconditionInternal(bytes);
      if (p != null) {
        _lastPreconditions[handleId] = p;
      }
    }
    return bytes;
  }

  Future<WorkerResponse> _sendCommand(WorkerCommand cmd) {
    if (_closed) {
      throw StateError('Worker is closed');
    }
    final Future<WorkerResponse> future = _correlator.register(cmd.commandId);
    _commandPort.send(cmd);
    return future;
  }

  Future<void> _doClose() async {
    _closed = true;

    // Sent directly (bypassing _sendCommand's now-true _closed guard) so the
    // shutdown handshake itself isn't blocked by the flag it just set.
    final int shutdownId = _correlator.allocateId();
    final Future<WorkerResponse> ack = _correlator.register(shutdownId);
    _commandPort.send(ShutdownCommand(commandId: shutdownId));
    try {
      await ack.timeout(_shutdownAckTimeout);
    } catch (_) {
      // Timeout, or the worker died mid-shutdown — the kill() backstop below
      // covers both; there is nothing more to wait for.
    }

    // On the ack-timeout path the worker never processed ShutdownCommand: its
    // sink is still registered and its sessions' dispatch threads still live —
    // the killed isolate's callable must not stay reachable. Clear the sink
    // from main (unconditional-clear is designed for exactly this any-isolate
    // cleanup, AD-2 exemption) BEFORE the kill, for the reason _onWorkerDeath
    // gives; a no-op after a graceful ack.
    unregisterEventSink();
    _isolate.kill(priority: Isolate.immediate);
    _correlator.failAll(StateError('Worker is closed'));
    _teardown();
  }

  Future<repo_ffi_workspace.WorkspaceRemoveResult> _workspaceRemove(
    int handleId,
    List<String> names, {
    required bool remove,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    final Uint8List bytes = await send(
      WorkspaceRemoveCommand(commandId: _correlator.allocateId(), handleId: handleId, names: names, remove: remove),
    );
    return repo_ffi_workspace.decodeWorkspaceRemoveEnvelopeInternal(bytes);
  }

  Future<repo_ffi_mutate.MutationResult> _bookmarkTrack(
    int handleId,
    List<String> names,
    List<String> remotes, {
    required bool untrack,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNuls(remotes, 'remotes');
    final Uint8List bytes = await send(
      BookmarkTrackCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        names: names,
        remotes: remotes,
        untrack: untrack,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }

  Future<repo_ffi_mutate.MutationResult> _tagTrack(
    int handleId,
    List<String> names,
    List<String> remotes, {
    required bool untrack,
  }) async {
    // See [bookmarkCreate] for why this guard is on the calling side.
    rejectInteriorNuls(names, 'names');
    rejectInteriorNuls(remotes, 'remotes');
    final Uint8List bytes = await send(
      TagTrackCommand(
        commandId: _correlator.allocateId(),
        handleId: handleId,
        names: names,
        remotes: remotes,
        untrack: untrack,
      ),
    );
    return repo_ffi_mutate.decodeMutationResultEnvelopeInternal(bytes);
  }
}

/// The five ports [ZanshinWorker.start] opens on the main isolate, created in
/// this order.
final class _StartupPorts {
  final bootstrap = ReceivePort();
  final response = ReceivePort();
  final event = ReceivePort();
  final exit = ReceivePort();
  final error = ReceivePort();

  void closeAll() {
    bootstrap.close();
    response.close();
    event.close();
    exit.close();
    error.close();
  }
}

// ─── Worker entry point ───────────────────────────────────────────────────────

/// Top-level worker-isolate entry point (AR-AD-4).
///
/// The [_WorkerDispatcher] it creates owns the handle table
/// (`handleId → rawHandle`). Raw `*mut Repo` pointers are extracted from FFI
/// envelopes there and never forwarded to main (Model A).
///
/// [init] carries (bootstrapSP, responseSP, eventSP, failBeforeHandshake,
/// throwAsyncErrorAfterHandshake) as a positional record; the last two are
/// test-only fault-injection flags (AC 15a/15b), always false in production.
void _workerEntry(_WorkerInit init) {
  final (
    SendPort bootstrapSP,
    SendPort responseSP,
    SendPort eventSP,
    bool failBeforeHandshake,
    bool throwAsyncErrorAfterHandshake,
  ) = init;

  if (failBeforeHandshake) {
    // AC 15a regression test: a failure in the pre-handshake window (where
    // registerEventSink now runs, below) must surface through start()'s
    // existing death/timeout race instead of hanging forever.
    throw StateError('failBeforeHandshake test injection');
  }

  // Init log forwarding in the worker. zanshin_log is handle-free and
  // tracing's global subscriber is thread-safe (AR-P-5) — safe from any isolate.
  initLogForwarding(level: Level.ALL);
  final dispatcher = _WorkerDispatcher(responseSP, eventSP);

  // Registration happens BEFORE the handshake send, so a registration
  // failure surfaces through start()'s existing death/timeout race — this is
  // the first worker-side init code that can fail (Story 3.9 review).
  registerEventSink(dispatcher.forwardEvent);

  // Handshake: send the command port back so main can start sending commands.
  bootstrapSP.send(dispatcher.commandSendPort);

  if (throwAsyncErrorAfterHandshake) {
    // AC 15b regression test: an uncaught async error after the handshake
    // must NOT be silently swallowed — errorsAreFatal:false means the
    // isolate itself keeps running, but main's error listener must fire and
    // _onWorkerDeath must kill it (pending commands then fail via failAll).
    scheduleMicrotask(() => throw StateError('throwAsyncErrorAfterHandshake test injection'));
  }

  dispatcher.listen();
}

/// Runs a handle-scoped FFI call on the live raw handle and returns its reply bytes.
typedef _HandleCall = Uint8List Function(int raw);

/// The worker isolate's command loop: the handle table, the event demux and
/// one handler per command.
///
/// Every command family has its own exhaustive `switch`, so a new command
/// fails to compile until it has a handler.
final class _WorkerDispatcher {
  _WorkerDispatcher(this._responseSP, this._eventSP);

  final SendPort _responseSP;
  final SendPort _eventSP;
  final _log = Logger('zanshin.worker.isolate');
  final _commandPort = ReceivePort();

  // Handle table: dense worker-side id → raw u64 (the Rust `*mut RepoSession`
  // value), plus the session-id → handleId map for event demux (keyed by the
  // process-unique session id since 2026-07-04 — the raw address was
  // ABA-unsafe across close→reopen). Only this class ever extracts a raw
  // pointer from an FFI envelope.
  final Map<int, int> _handles = {};
  final Map<int, int> _sessionToId = {};

  // Network calls run on helper isolates; the scheduler keeps every call on
  // one handle serialized while this event loop keeps serving the rest.
  late final _scheduler = _NetworkScheduler(_dispatch, _answerNetworkError);
  var _nextHandleId = 0;

  /// The port main sends its commands to.
  SendPort get commandSendPort => _commandPort.sendPort;

  /// Forwards a Rust event to main under its session's handle id.
  void forwardEvent(ZanshinRawEvent raw) {
    final int? id = _sessionToId[raw.sessionId];
    if (id == null) {
      // Benign close race: the session closed (and left sessionToId) between
      // the Rust dispatch thread reading the event and this handler running.
      // Session ids are process-unique and never reused, so a stale event can
      // ONLY land here (dropped) — never be misattributed to a later session
      // (the former rawToId ABA race, resolved 2026-07-04).
      _log.fine('Worker: event for unknown session ${raw.sessionId} — dropped');
      return;
    }
    _eventSP.send(_rawEventToRepoEvent(id, raw));
  }

  /// Starts serving the commands main sends.
  void listen() {
    _commandPort.listen((msg) {
      if (msg is! WorkerCommand) {
        _log.warning('Worker: received unexpected message type');
        return;
      }
      _scheduler.accept(msg);
    });
  }

  void _dispatch(WorkerCommand msg) {
    try {
      switch (msg) {
        case final RepoLifecycleCommand command:
          _repoLifecycle(command);
        case final WorkerControlCommand command:
          _workerControl(command);
        case final GraphCommand command:
          _graph(command);
        case final RepoViewCommand command:
          _repoView(command);
        case final DiffAndResolveCommand command:
          _diffAndResolve(command);
        case final OperationLogCommand command:
          _operationLog(command);
        case final ChangeMutationCommand command:
          _changeMutation(command);
        case final HistoryRewriteCommand command:
          _historyRewrite(command);
        case final TreeSelectionCommand command:
          _treeSelection(command);
        case final RepoFileCommand command:
          _repoFile(command);
        case final GitInteropCommand command:
          _gitInterop(command);
        case final NetworkCommand command:
          _network(command);
        case final WorkspaceCommand command:
          _workspace(command);
        case final BookmarkOpsCommand command:
          _bookmarkOps(command);
        case final TagOpsCommand command:
          _tagOps(command);
        case final ConfigCommand command:
          _config(command);
      }
    } catch (e, st) {
      final int commandId = msg.commandId;
      // WHY the type only: an error's text can carry the refused value — a whole
      // commit message, say — and user data stays out of the log.
      _log.warning('Worker: dispatch error for command $commandId: ${e.runtimeType}\n$st');
      _reply(commandId, _dispatchErrorEnvelope(e));
    }
  }

  void _repoLifecycle(RepoLifecycleCommand command) {
    switch (command) {
      case final OpenRepoCommand c:
        _openRepo(c);
      case final InitRepoCommand c:
        _initRepo(c);
      case final CloneRepoCommand c:
        _cloneRepo(c);
      case final CloseRepoCommand c:
        _closeRepo(c);
      case final DetectRepoCommand c:
        _detectRepo(c);
      case final ConvertRepoCommand c:
        _convertRepo(c);
    }
  }

  void _workerControl(WorkerControlCommand command) {
    switch (command) {
      case final NetworkCancelCommand c:
        _networkCancel(c);
      case final ShutdownCommand c:
        _shutdown(c);
    }
  }

  void _graph(GraphCommand command) {
    switch (command) {
      case final GraphTopologyCommand c:
        _graphTopology(c);
      case final GraphLayoutCommand c:
        _graphLayout(c);
    }
  }

  void _repoView(RepoViewCommand command) {
    switch (command) {
      case final StatusCommand c:
        _status(c);
      case final GetChangeCommand c:
        _getChange(c);
      case final LogDefaultsCommand c:
        _logDefaults(c);
      case final SnapshotCommand c:
        _snapshot(c);
      case final CommitContentsCommand c:
        _commitContents(c);
      case final RevsetCountsCommand c:
        _revsetCounts(c);
      case final FindChangesCommand c:
        _findChanges(c);
      case final ShowCommand c:
        _show(c);
      case final EvologCommand c:
        _evolog(c);
      case final InterdiffCommand c:
        _interdiff(c);
    }
  }

  void _diffAndResolve(DiffAndResolveCommand command) {
    switch (command) {
      case final DiffCommand c:
        _diff(c);
      case final DiffLinesCommand c:
        _diffLines(c);
      case final ResolveListCommand c:
        _resolveList(c);
      case final ResolveCommand c:
        _resolve(c);
    }
  }

  void _operationLog(OperationLogCommand command) {
    switch (command) {
      case final OpLogCommand c:
        _opLog(c);
      case final OpShowCommand c:
        _opShow(c);
      case final OpDiffCommand c:
        _opDiff(c);
      case final OpAbandonCommand c:
        _opAbandon(c);
      case final OpRestoreCommand c:
        _opRestore(c);
      case final OpRevertCommand c:
        _opRevert(c);
      case final OpIntegrateCommand c:
        _opIntegrate(c);
    }
  }

  void _changeMutation(ChangeMutationCommand command) {
    switch (command) {
      case final DescribeCommand c:
        _describe(c);
      case final NewChangeCommand c:
        _newChange(c);
      case final EditCommand c:
        _edit(c);
      case final AbandonCommand c:
        _abandon(c);
      case final RedoCommand c:
        _redo(c);
      case final UndoCommand c:
        _undo(c);
      case final AbsorbCommand c:
        _absorb(c);
    }
  }

  void _historyRewrite(HistoryRewriteCommand command) {
    switch (command) {
      case final RebaseCommand c:
        _rebase(c);
      case final ParallelizeCommand c:
        _parallelize(c);
      case final ArrangeCommand c:
        _arrange(c);
      case final SimplifyParentsCommand c:
        _simplifyParents(c);
      case final MetaeditCommand c:
        _metaedit(c);
      case final DuplicateCommand c:
        _duplicate(c);
      case final RevertCommand c:
        _revert(c);
      case final DropActionsCommand c:
        _dropActions(c);
      case final ChangeActionsCommand c:
        _changeActions(c);
      case final MoveWorkingCopyCommand c:
        _moveWorkingCopy(c);
      case final MovementTargetsCommand c:
        _movementTargets(c);
    }
  }

  void _treeSelection(TreeSelectionCommand command) {
    switch (command) {
      case final RestoreCommand c:
        _restore(c);
      case final SquashCommand c:
        _squash(c);
      case final SquashPlanCommand c:
        _squashPlan(c);
      case final SplitCommand c:
        _split(c);
      case final CommitCommand c:
        _commit(c);
      case final SelectTreeCommand c:
        _selectTree(c);
      case final DiffeditCommand c:
        _diffedit(c);
    }
  }

  void _repoFile(RepoFileCommand command) {
    switch (command) {
      case final FileListCommand c:
        _fileList(c);
      case final FileShowCommand c:
        _fileShow(c);
      case final FileAnnotateCommand c:
        _fileAnnotate(c);
      case final FileSearchCommand c:
        _fileSearch(c);
      case final FileTrackCommand c:
        _fileTrack(c);
      case final FileUntrackCommand c:
        _fileUntrack(c);
      case final IgnoreOptionsCommand c:
        _ignoreOptions(c);
      case final IgnoreMatchesCommand c:
        _ignoreMatches(c);
      case final IgnoreCommand c:
        _ignore(c);
      case final FileChmodCommand c:
        _fileChmod(c);
      case final FileEditCommand c:
        _fileEdit(c);
      case final FileDeleteCommand c:
        _fileDelete(c);
    }
  }

  void _gitInterop(GitInteropCommand command) {
    switch (command) {
      case final GitImportCommand c:
        _gitImport(c);
      case final GitExportCommand c:
        _gitExport(c);
      case final GitColocationStatusCommand c:
        _gitColocationStatus(c);
      case final GitColocationEnableCommand c:
        _gitColocationEnable(c);
      case final GitColocationDisableCommand c:
        _gitColocationDisable(c);
      case final GitRemoteAddCommand c:
        _gitRemoteAdd(c);
      case final GitRemoteRemoveCommand c:
        _gitRemoteRemove(c);
      case final GitRemoteRenameCommand c:
        _gitRemoteRename(c);
      case final GitRemoteSetUrlCommand c:
        _gitRemoteSetUrl(c);
      case final RemotesCommand c:
        _remotes(c);
      case final GitPushRemotesCommand c:
        _gitPushRemotes(c);
      case final GitFetchRemotesCommand c:
        _gitFetchRemotes(c);
    }
  }

  void _network(NetworkCommand command) {
    switch (command) {
      case final GitFetchCommand c:
        _gitFetch(c);
      case final GitRemoteChangesCommand c:
        _gitRemoteChanges(c);
      case final GitPushCommand c:
        _gitPush(c);
      case final FixCommand c:
        _fix(c);
    }
  }

  void _workspace(WorkspaceCommand command) {
    switch (command) {
      case final WorkspaceListCommand c:
        _workspaceList(c);
      case final WorkspaceRootCommand c:
        _workspaceRoot(c);
      case final WorkspaceAddCommand c:
        _workspaceAdd(c);
      case final WorkspaceUpdateStaleCommand c:
        _workspaceUpdateStale(c);
      case final WorkspaceRemoveCommand c:
        _workspaceRemove(c);
      case final WorkspaceRenameCommand c:
        _workspaceRename(c);
    }
  }

  void _bookmarkOps(BookmarkOpsCommand command) {
    switch (command) {
      case final BookmarksCommand c:
        _bookmarks(c);
      case final BookmarkCreateCommand c:
        _bookmarkCreate(c);
      case final BookmarkDeleteCommand c:
        _bookmarkDelete(c);
      case final BookmarkMoveCommand c:
        _bookmarkMove(c);
      case final BookmarkAdvanceCommand c:
        _bookmarkAdvance(c);
      case final BookmarkRenameCommand c:
        _bookmarkRename(c);
      case final BookmarkSetCommand c:
        _bookmarkSet(c);
      case final BookmarkForgetCommand c:
        _bookmarkForget(c);
      case final BookmarkTrackCommand c:
        _bookmarkTrack(c);
    }
  }

  void _tagOps(TagOpsCommand command) {
    switch (command) {
      case final TagsCommand c:
        _tags(c);
      case final TagSetCommand c:
        _tagSet(c);
      case final TagUnsignedCommand c:
        _tagUnsigned(c);
      case final TagDeleteCommand c:
        _tagDelete(c);
      case final TagTrackCommand c:
        _tagTrack(c);
    }
  }

  void _config(ConfigCommand command) {
    switch (command) {
      case final ConfigListCommand c:
        _configList(c);
      case final ConfigGetCommand c:
        _configGet(c);
      case final ConfigPathCommand c:
        _configPath(c);
      case final ConfigSetCommand c:
        _configSet(c);
      case final ConfigUnsetCommand c:
        _configUnset(c);
      case final ConfigFileReadCommand c:
        _configFileRead(c);
      case final ConfigFileWriteCommand c:
        _configFileWrite(c);
      case final ConfigGcListCommand c:
        _configGcList(c);
      case final ConfigGcDeleteCommand c:
        _configGcDelete(c);
    }
  }

  /// Answers [commandId] with [bytes] as a [BufferResult].
  void _reply(int commandId, Uint8List bytes) => _responseSP.send((commandId, BufferResult(bytes)));

  void _answerNetworkError(int commandId, Object e) {
    _log.warning('Worker: answering network command $commandId failed: ${e.runtimeType}');
    _reply(commandId, _dispatchErrorEnvelope(e));
  }

  /// The raw handle of [handleId], or `null` after answering [commandId] with
  /// `ffi.invalid_handle`; [command] names the command in the warning.
  int? _lookUp(int commandId, int handleId, String command) {
    final int? raw = _handles[handleId]; // lookup — never remove
    if (raw == null) {
      _log.warning('Worker: $command for unknown handleId $handleId');
      _reply(commandId, _invalidHandleEnvelope(handleId));
    }
    return raw;
  }

  /// Runs [call] on the raw handle of [handleId] and answers [commandId] with
  /// its bytes, or with `ffi.invalid_handle` when the handle is unknown.
  void _withHandle(int commandId, int handleId, String command, _HandleCall call) {
    final int? raw = _lookUp(commandId, handleId, command);
    if (raw != null) {
      _reply(commandId, call(raw));
    }
  }

  void _answerRepoOp(int commandId, Uint8List bytes) =>
      _replyRepoOp(bytes, commandId, _handles, _sessionToId, _responseSP, _log, () => _nextHandleId++);

  void _openRepo(OpenRepoCommand c) => _answerRepoOp(c.commandId, repo_ffi.zanshinRepoOpen(c.path));

  void _detectRepo(DetectRepoCommand c) => _reply(c.commandId, repo_ffi.zanshinRepoDetect(c.path));

  void _convertRepo(ConvertRepoCommand c) => _answerRepoOp(c.commandId, repo_ffi.zanshinRepoConvert(c.path));

  void _initRepo(InitRepoCommand c) => _answerRepoOp(
    c.commandId,
    repo_ffi.zanshinRepoInit(
      c.path,
      backend: c.backend,
      colocate: c.colocate,
      noColocate: c.noColocate,
      objectHash: c.objectHash,
    ),
  );

  void _cloneRepo(CloneRepoCommand clone) {
    final int commandId = clone.commandId;
    // The handle id is reserved and the clone's session id (its token)
    // mapped BEFORE the helper runs, so its progress reaches main live.
    final int reserved = _nextHandleId++;
    _scheduler.run(
      commandId: commandId,
      handleId: null,
      call: (token) {
        _sessionToId[token] = reserved;
        _eventSP.send(_NetworkHandleAnnouncement(commandId, reserved));
        return _cloneOnHelper(clone, token);
      },
      reply: (bytes, token) => _answerClone(commandId, reserved, bytes, token),
      fail: (e, token) {
        _sessionToId.remove(token);
        _log.warning('Worker: clone helper failed for command $commandId: ${e.runtimeType}');
        _reply(commandId, _dispatchErrorEnvelope(e));
      },
    );
  }

  void _answerClone(int commandId, int reserved, Uint8List bytes, int token) {
    final env = fbs.Envelope(bytes);
    if (env.ok && env.dataType == fbs.PayloadTypeId.RepoHandle) {
      final rh = env.data as fbs.RepoHandle;
      _handles[reserved] = rh.handle;
      _sessionToId[rh.sessionId] = reserved;
      _log.fine('Worker: repo cloned session=${rh.sessionId} → handleId=$reserved');
      _responseSP.send((commandId, HandleResult(reserved, bytes)));
    } else {
      _sessionToId.remove(token);
      _reply(commandId, bytes);
    }
  }

  void _closeRepo(CloseRepoCommand c) {
    final int commandId = c.commandId;
    final int handleId = c.handleId;
    final int? raw = _handles.remove(handleId);
    _sessionToId.removeWhere((_, id) => id == handleId);
    if (raw == null) {
      _log.warning('Worker: CloseRepoCommand for unknown handleId $handleId');
      _reply(commandId, _invalidHandleEnvelope(handleId));
    } else {
      final Uint8List bytes = repo_ffi.zanshinRepoClose(raw);
      _log.fine('Worker: closed handleId $handleId');
      _reply(commandId, bytes);
    }
  }

  void _networkCancel(NetworkCancelCommand c) {
    _scheduler.cancel(c.targetCommandId);
    _reply(c.commandId, fbs.EnvelopeObjectBuilder(ok: true).toBytes());
  }

  // Story 9.52: every network call is cancelled first, and the repos
  // are closed only once no helper isolate still uses a session.
  void _shutdown(ShutdownCommand c) => _scheduler.shutDown(() => _closeEverything(c.commandId));

  void _closeEverything(int commandId) {
    // Close every repo left open: each join()s its Rust dispatch thread
    // (AC 8) before the loop below unregisters the sink. Best-effort —
    // an individual close failure must not abort the shutdown.
    for (final int raw in _handles.values) {
      try {
        repo_ffi.zanshinRepoClose(raw);
      } catch (e) {
        _log.warning('Worker: zanshinRepoClose failed during shutdown: $e');
      }
    }
    _handles.clear();
    _sessionToId.clear();
    closeEventSink();
    _reply(commandId, fbs.EnvelopeObjectBuilder(ok: true).toBytes());
    _commandPort.close();
  }

  void _graphTopology(GraphTopologyCommand c) {
    final int commandId = c.commandId;
    final int? raw = _lookUp(commandId, c.handleId, 'GraphTopologyCommand');
    if (raw == null) {
      return;
    }
    final FfiBuffer buf = repo_ffi_graph.zanshinGraphTopology(
      raw,
      revset: c.revset,
      prioritize: c.prioritize,
      shortPrefixes: c.shortPrefixes,
      anchors: c.anchors,
      withTimestamps: c.withTimestamps,
    );
    // The ONE copy across the isolate boundary (Story 4.12): out of the native
    // buffer straight into the transferable, then the native buffer is freed.
    final TransferableTypedData data;
    try {
      data = TransferableTypedData.fromList([buf.bytes]);
    } finally {
      buf.dispose();
    }
    _responseSP.send((commandId, TransferResult(data)));
  }

  void _graphLayout(GraphLayoutCommand c) {
    final int commandId = c.commandId;
    final int? raw = _lookUp(commandId, c.handleId, 'GraphLayoutCommand');
    if (raw == null) {
      return;
    }
    final FfiBuffer buf = repo_ffi_graph.zanshinGraphTopology(
      raw,
      revset: c.revset,
      prioritize: c.prioritize,
      shortPrefixes: c.shortPrefixes,
      anchors: c.anchors,
      // Every request: every node's day key needs its time, in both modes.
      withTimestamps: true,
    );
    final TransferableTypedData topology;
    final ({Uint8List? grid, LayoutContractException? violation}) layout;
    try {
      // The ONE copy of the topology across the isolate boundary (Story 4.12's rule), and
      // the layout over the same native bytes — before the native buffer is freed.
      topology = TransferableTypedData.fromList([buf.bytes]);
      layout = layOutTopology(
        buf.bytes,
        mode: c.mode,
        utcOffsetMin: c.utcOffsetMin,
        stacks: c.stacks,
        expandedKeys: c.expandedKeys,
        collapsedKeys: c.collapsedKeys,
        keepOpenKeys: c.keepOpenKeys,
      );
    } finally {
      buf.dispose();
    }
    final Uint8List? grid = layout.grid;
    _responseSP.send((
      commandId,
      GraphLayoutResult(
        topology: topology,
        grid: grid == null ? null : TransferableTypedData.fromList([grid]),
        violation: layout.violation,
      ),
    ));
  }

  /// Runs a network call of [commandId] that holds [handleId] on a helper
  /// isolate; [what] names the call in the failure warning. A call that
  /// [holdsHandle] holds every command for [handleId], one that does not only
  /// its fetch, fix, next poll and close.
  void _runOnHelper(int commandId, int handleId, String what, _NetworkCall helper, {bool holdsHandle = true}) {
    _scheduler.run(
      commandId: commandId,
      handleId: handleId,
      holdsHandle: holdsHandle,
      call: (token) {
        _eventSP.send(_NetworkHandleAnnouncement(commandId, handleId));
        return helper(token);
      },
      reply: (bytes, _) => _reply(commandId, bytes),
      fail: (e, _) {
        _log.warning('Worker: $what helper failed for command $commandId: ${e.runtimeType}');
        _reply(commandId, _dispatchErrorEnvelope(e));
      },
    );
  }

  void _gitFetch(GitFetchCommand fetch) {
    final int commandId = fetch.commandId;
    final int handleId = fetch.handleId;
    final int? raw = _lookUp(commandId, handleId, 'GitFetchCommand');
    if (raw != null) {
      _runOnHelper(commandId, handleId, 'fetch', (token) => _fetchOnHelper(raw, fetch, token));
    }
  }

  void _gitRemoteChanges(GitRemoteChangesCommand c) {
    final int commandId = c.commandId;
    final int handleId = c.handleId;
    final int? raw = _lookUp(commandId, handleId, 'GitRemoteChangesCommand');
    if (raw == null) {
      return;
    }
    // Read here, not on the helper: no helper holds the session now (a poll
    // waits for a fetch, push or fix), so this read is the session's only user.
    final Uint8List rootBytes = repo_ffi_workspace.zanshinWorkspaceRoot(raw);
    final String root;
    try {
      root = repo_ffi_workspace.decodeWorkspaceRootEnvelopeInternal(rootBytes).path;
    } on ZanshinFfiException {
      _reply(commandId, rootBytes);
      return;
    }
    // The poll opens a repository of its own at the root, so the session stays
    // free for reads, mutations and pushes while it runs.
    _runOnHelper(
      commandId,
      handleId,
      'remote-changes',
      (token) => _remoteChangesOnHelper(root, c.remoteName, token),
      holdsHandle: false,
    );
  }

  void _gitPush(GitPushCommand push) {
    final int commandId = push.commandId;
    final int handleId = push.handleId;
    final int? raw = _lookUp(commandId, handleId, 'GitPushCommand');
    if (raw != null) {
      _runOnHelper(commandId, handleId, 'push', (token) => _pushOnHelper(raw, push, token));
    }
  }

  void _fix(FixCommand fix) {
    final int commandId = fix.commandId;
    final int handleId = fix.handleId;
    final int? raw = _lookUp(commandId, handleId, 'FixCommand');
    if (raw != null) {
      _runOnHelper(commandId, handleId, 'fix', (token) => _fixOnHelper(raw, fix, token));
    }
  }

  void _configList(ConfigListCommand c) => _reply(
    c.commandId,
    repo_ffi_config.zanshinConfigList(
      workspaceRoot: c.workspaceRoot,
      name: c.name,
      scope: c.scope,
      includeDefaults: c.includeDefaults,
      includeOverridden: c.includeOverridden,
    ),
  );

  void _configSet(ConfigSetCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigSet(c.target, c.name, c.value, workspaceRoot: c.workspaceRoot));

  void _configGet(ConfigGetCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigGet(c.name, workspaceRoot: c.workspaceRoot));

  void _configPath(ConfigPathCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigPath(c.scope, workspaceRoot: c.workspaceRoot));

  void _configUnset(ConfigUnsetCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigUnset(c.target, c.name, workspaceRoot: c.workspaceRoot));

  void _configFileRead(ConfigFileReadCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigFileRead(c.target, workspaceRoot: c.workspaceRoot));

  void _configFileWrite(ConfigFileWriteCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigFileWrite(c.path, c.text, workspaceRoot: c.workspaceRoot));

  void _configGcList(ConfigGcListCommand c) => _reply(c.commandId, repo_ffi_config.zanshinConfigGcList());

  void _configGcDelete(ConfigGcDeleteCommand c) =>
      _reply(c.commandId, repo_ffi_config.zanshinConfigGcDelete(c.configDirs));

  void _abandon(AbandonCommand c) =>
      _withHandle(c.commandId, c.handleId, 'AbandonCommand', (raw) => repo_ffi_mutate.zanshinAbandon(raw, c.changeIds));

  void _absorb(AbsorbCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'AbsorbCommand',
    (raw) => repo_ffi_mutate.zanshinAbsorb(raw, from: c.from, into: c.into, paths: c.paths),
  );

  void _arrange(ArrangeCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'ArrangeCommand',
    (raw) => repo_ffi_rebase.zanshinArrange(raw, revisions: c.revisions, actions: c.actions),
  );

  void _bookmarkAdvance(BookmarkAdvanceCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkAdvanceCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkAdvance(raw, names: c.names, to: c.to),
  );

  void _bookmarkCreate(BookmarkCreateCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkCreateCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkCreate(raw, c.names, revision: c.revision),
  );

  void _bookmarkDelete(BookmarkDeleteCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkDeleteCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkDelete(raw, c.names),
  );

  void _bookmarkForget(BookmarkForgetCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkForgetCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkForget(
      raw,
      c.names,
      includeRemotes: c.includeRemotes,
    ),
  );

  void _bookmarkMove(BookmarkMoveCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkMoveCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkMove(
      raw,
      c.names,
      from: c.from,
      to: c.to,
    ),
  );

  void _bookmarkRename(BookmarkRenameCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkRenameCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkRename(
      raw,
      c.oldName,
      c.newName,
      overwriteExisting: c.overwriteExisting,
    ),
  );

  void _bookmarkSet(BookmarkSetCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkSetCommand',
    (raw) => repo_ffi_bookmark_ops.zanshinBookmarkSet(
      raw,
      c.names,
      revision: c.revision,
    ),
  );

  void _bookmarkTrack(BookmarkTrackCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarkTrackCommand',
    (raw) => c.untrack
        ? repo_ffi_bookmark_ops.zanshinBookmarkUntrack(raw, c.names, remotes: c.remotes)
        : repo_ffi_bookmark_ops.zanshinBookmarkTrack(raw, c.names, remotes: c.remotes),
  );

  void _bookmarks(BookmarksCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'BookmarksCommand',
    (raw) => repo_ffi_bookmarks.zanshinBookmarks(
      raw,
      names: c.names,
      revisions: c.revisions,
      remotes: c.remotes,
      allRemotes: c.allRemotes,
      tracked: c.tracked,
      conflicted: c.conflicted,
      sort: c.sort,
    ),
  );

  void _changeActions(ChangeActionsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'ChangeActionsCommand',
    (raw) => repo_ffi_drop_actions.zanshinChangeActions(raw, c.changeId),
  );

  void _commit(CommitCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'CommitCommand',
    (raw) =>
        repo_ffi_commit.zanshinCommit(raw, message: c.message, paths: c.paths, exactPaths: c.exactPaths, tree: c.tree),
  );

  void _commitContents(CommitContentsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'CommitContentsCommand',
    (raw) => repo_ffi_commit_contents.zanshinCommitContents(
      raw,
      operationId: c.operationId,
      extraOperationIds: c.extraOperationIds,
      commitIds: c.commitIds,
    ),
  );

  void _describe(DescribeCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'DescribeCommand',
    (raw) => repo_ffi_mutate.zanshinDescribe(raw, c.changeId, c.description),
  );

  void _diff(DiffCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'DiffCommand',
    (raw) => repo_ffi_diff.zanshinDiff(
      raw,
      revision: c.revision,
      from: c.from,
      to: c.to,
      paths: c.paths,
      context: c.context,
      whitespace: c.whitespace,
      summary: c.summary,
      interdiff: c.interdiff,
    ),
  );

  void _diffLines(DiffLinesCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'DiffLinesCommand',
    (raw) => repo_ffi_diff.zanshinDiffLines(
      raw,
      revision: c.revision,
      from: c.from,
      to: c.to,
      interdiff: c.interdiff,
      path: c.path,
      whitespace: c.whitespace,
      start: c.start,
      end: c.end,
    ),
  );

  void _diffedit(DiffeditCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'DiffeditCommand',
    (raw) => repo_ffi_diffedit.zanshinDiffedit(
      raw,
      tree: c.tree,
      right: c.right,
      revision: c.revision,
      from: c.from,
      to: c.to,
      restoreDescendants: c.restoreDescendants,
    ),
  );

  void _dropActions(DropActionsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'DropActionsCommand',
    (raw) => repo_ffi_drop_actions.zanshinDropActions(raw, c.source, c.locations),
  );

  void _duplicate(DuplicateCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'DuplicateCommand',
    (raw) => repo_ffi_metaedit_duplicate_fix.zanshinDuplicate(
      raw,
      revisions: c.revisions,
      onto: c.onto,
      insertAfter: c.insertAfter,
      insertBefore: c.insertBefore,
    ),
  );

  void _edit(EditCommand c) =>
      _withHandle(c.commandId, c.handleId, 'EditCommand', (raw) => repo_ffi_mutate.zanshinEdit(raw, c.changeId));

  void _evolog(EvologCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'EvologCommand',
    (raw) => repo_ffi_commit_views.zanshinEvolog(raw, revset: c.revset, limit: c.limit),
  );

  void _fileAnnotate(FileAnnotateCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileAnnotateCommand',
    (raw) => repo_ffi_file.zanshinFileAnnotate(raw, path: c.path, revision: c.revision),
  );

  void _fileChmod(FileChmodCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileChmodCommand',
    (raw) => repo_ffi_file_ops.zanshinFileChmod(
      raw,
      c.paths,
      executable: c.executable,
      revision: c.revision,
    ),
  );

  void _fileDelete(FileDeleteCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileDeleteCommand',
    (raw) => repo_ffi_file_ops.zanshinFileDelete(
      raw,
      c.paths,
      revision: c.revision,
      restoreDescendants: c.restoreDescendants,
    ),
  );

  void _fileEdit(FileEditCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileEditCommand',
    (raw) => repo_ffi_file_ops.zanshinFileEdit(
      raw,
      c.path,
      c.content,
      revision: c.revision,
      restoreDescendants: c.restoreDescendants,
    ),
  );

  void _fileList(FileListCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileListCommand',
    (raw) => repo_ffi_file.zanshinFileList(raw, revision: c.revision, paths: c.paths),
  );

  void _fileSearch(FileSearchCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileSearchCommand',
    (raw) => repo_ffi_file.zanshinFileSearch(
      raw,
      pattern: c.pattern,
      revision: c.revision,
      paths: c.paths,
      nameOnly: c.nameOnly,
      binary: c.binary,
    ),
  );

  void _fileShow(FileShowCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileShowCommand',
    (raw) => repo_ffi_file.zanshinFileShow(raw, revision: c.revision, paths: c.paths),
  );

  void _fileTrack(FileTrackCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileTrackCommand',
    (raw) => repo_ffi_file_ops.zanshinFileTrack(raw, c.paths, includeIgnored: c.includeIgnored),
  );

  void _fileUntrack(FileUntrackCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FileUntrackCommand',
    (raw) => repo_ffi_file_ops.zanshinFileUntrack(raw, c.paths),
  );

  void _findChanges(FindChangesCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'FindChangesCommand',
    (raw) => repo_ffi_revset_search.zanshinFindChanges(
      raw,
      operationId: c.operationId,
      expression: c.expression,
      limit: c.limit,
      shortPrefixes: c.shortPrefixes,
      since: c.since,
    ),
  );

  void _getChange(GetChangeCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GetChangeCommand', (raw) => repo_ffi_change.zanshinChange(raw, c.changeId));

  void _gitColocationDisable(GitColocationDisableCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitColocationDisableCommand', repo_ffi_git.zanshinGitColocationDisable);

  void _gitColocationEnable(GitColocationEnableCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitColocationEnableCommand', repo_ffi_git.zanshinGitColocationEnable);

  void _gitColocationStatus(GitColocationStatusCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitColocationStatusCommand', repo_ffi_git.zanshinGitColocationStatus);

  void _gitExport(GitExportCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitExportCommand', repo_ffi_git.zanshinGitExport);

  void _gitFetchRemotes(GitFetchRemotesCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitFetchRemotesCommand', repo_ffi_remotes.zanshinGitFetchRemotes);

  void _gitImport(GitImportCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitImportCommand', repo_ffi_git.zanshinGitImport);

  void _gitPushRemotes(GitPushRemotesCommand c) =>
      _withHandle(c.commandId, c.handleId, 'GitPushRemotesCommand', repo_ffi_remotes.zanshinGitPushRemotes);

  void _gitRemoteAdd(GitRemoteAddCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'GitRemoteAddCommand',
    (raw) => repo_ffi_git.zanshinGitRemoteAdd(raw, name: c.name, url: c.url, pushUrl: c.pushUrl),
  );

  void _gitRemoteRemove(GitRemoteRemoveCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'GitRemoteRemoveCommand',
    (raw) => repo_ffi_git.zanshinGitRemoteRemove(raw, c.name),
  );

  void _gitRemoteRename(GitRemoteRenameCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'GitRemoteRenameCommand',
    (raw) => repo_ffi_git.zanshinGitRemoteRename(raw, c.oldName, c.newName),
  );

  void _gitRemoteSetUrl(GitRemoteSetUrlCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'GitRemoteSetUrlCommand',
    (raw) => repo_ffi_git.zanshinGitRemoteSetUrl(raw, name: c.name, url: c.url, pushUrl: c.pushUrl),
  );

  void _ignore(IgnoreCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'IgnoreCommand',
    (raw) => repo_ffi_ignore.zanshinIgnore(raw, c.path, c.place, c.rule, c.untrack),
  );

  void _ignoreMatches(IgnoreMatchesCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'IgnoreMatchesCommand',
    (raw) => repo_ffi_ignore.zanshinIgnoreMatches(raw, c.path, c.place, c.rule),
  );

  void _ignoreOptions(IgnoreOptionsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'IgnoreOptionsCommand',
    (raw) => repo_ffi_ignore.zanshinIgnoreOptions(raw, c.path, folder: c.folder),
  );

  void _interdiff(InterdiffCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'InterdiffCommand',
    (raw) => repo_ffi_commit_views.zanshinInterdiff(raw, from: c.from, to: c.to, paths: c.paths),
  );

  void _logDefaults(LogDefaultsCommand c) =>
      _withHandle(c.commandId, c.handleId, 'LogDefaultsCommand', repo_ffi_log_defaults.zanshinLogDefaults);

  void _metaedit(MetaeditCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'MetaeditCommand',
    (raw) => repo_ffi_metaedit_duplicate_fix.zanshinMetaedit(
      raw,
      revisions: c.revisions,
      updateChangeId: c.updateChangeId,
      message: c.message,
      updateAuthorTimestamp: c.updateAuthorTimestamp,
      updateAuthor: c.updateAuthor,
      author: c.author,
      authorTimestamp: c.authorTimestamp,
      forceRewrite: c.forceRewrite,
    ),
  );

  void _moveWorkingCopy(MoveWorkingCopyCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'MoveWorkingCopyCommand',
    (raw) => repo_ffi_movement.zanshinMoveWorkingCopy(
      raw,
      direction: c.direction,
      offset: c.offset,
      edit: c.edit,
      noEdit: c.noEdit,
      conflict: c.conflict,
      target: c.target,
    ),
  );

  void _movementTargets(MovementTargetsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'MovementTargetsCommand',
    (raw) => repo_ffi_movement.zanshinMovementTargets(
      raw,
      direction: c.direction,
      offset: c.offset,
      edit: c.edit,
      noEdit: c.noEdit,
      conflict: c.conflict,
    ),
  );

  void _newChange(NewChangeCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'NewChangeCommand',
    (raw) => repo_ffi_mutate.zanshinNewChange(
      raw,
      c.parents,
      insertAfter: c.insertAfter,
      insertBefore: c.insertBefore,
      revsets: c.revsets,
    ),
  );

  void _opAbandon(OpAbandonCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'OpAbandonCommand',
    (raw) => repo_ffi_op_log.zanshinOpAbandon(raw, c.operation),
  );

  void _opDiff(OpDiffCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'OpDiffCommand',
    (raw) => repo_ffi_op_log.zanshinOpDiff(
      raw,
      operation: c.operation,
      from: c.from,
      to: c.to,
      showChangesIn: c.showChangesIn,
    ),
  );

  void _opIntegrate(OpIntegrateCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'OpIntegrateCommand',
    (raw) => repo_ffi_op_log.zanshinOpIntegrate(raw, c.operation),
  );

  void _opLog(OpLogCommand c) =>
      _withHandle(c.commandId, c.handleId, 'OpLogCommand', (raw) => repo_ffi_op_log.zanshinOpLog(raw, c.limit));

  void _opRestore(OpRestoreCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'OpRestoreCommand',
    (raw) => repo_ffi_op_log.zanshinOpRestore(raw, c.operation, what: c.what),
  );

  void _opRevert(OpRevertCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'OpRevertCommand',
    (raw) => repo_ffi_op_log.zanshinOpRevert(raw, c.operation, what: c.what),
  );

  void _opShow(OpShowCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'OpShowCommand',
    (raw) => repo_ffi_op_log.zanshinOpShow(
      raw,
      operation: c.operation,
      showChangesIn: c.showChangesIn,
    ),
  );

  void _parallelize(ParallelizeCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'ParallelizeCommand',
    (raw) => repo_ffi_rebase.zanshinParallelize(raw, c.changeIds),
  );

  void _rebase(RebaseCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'RebaseCommand',
    (raw) => repo_ffi_rebase.zanshinRebase(
      raw,
      branch: c.branch,
      source: c.source,
      revisions: c.revisions,
      onto: c.onto,
      insertAfter: c.insertAfter,
      insertBefore: c.insertBefore,
      skipEmptied: c.skipEmptied,
      keepDivergent: c.keepDivergent,
      simplifyParents: c.simplifyParents,
    ),
  );

  void _redo(RedoCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'RedoCommand',
    (raw) => repo_ffi_mutate.zanshinRedo(raw, allowCrossWorkspace: c.allowCrossWorkspace),
  );

  void _remotes(RemotesCommand c) =>
      _withHandle(c.commandId, c.handleId, 'RemotesCommand', repo_ffi_remotes.zanshinRemotes);

  void _resolve(ResolveCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'ResolveCommand',
    (raw) => repo_ffi_resolve.zanshinResolve(raw, revision: c.revision, paths: c.paths, tool: c.tool),
  );

  void _resolveList(ResolveListCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'ResolveListCommand',
    (raw) => repo_ffi_resolve.zanshinResolveList(raw, revision: c.revision, paths: c.paths),
  );

  void _restore(RestoreCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'RestoreCommand',
    (raw) => repo_ffi_mutate.zanshinRestore(
      raw,
      from: c.from,
      into: c.into,
      changesIn: c.changesIn,
      paths: c.paths,
      exactPaths: c.exactPaths,
      restoreDescendants: c.restoreDescendants,
      tree: c.tree,
      right: c.right,
    ),
  );

  void _revert(RevertCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'RevertCommand',
    (raw) => repo_ffi_revert.zanshinRevert(
      raw,
      revisions: c.revisions,
      onto: c.onto,
      insertAfter: c.insertAfter,
      insertBefore: c.insertBefore,
    ),
  );

  void _revsetCounts(RevsetCountsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'RevsetCountsCommand',
    (raw) => repo_ffi_revset_search.zanshinRevsetCounts(
      raw,
      operationId: c.operationId,
      expressions: c.expressions,
      cap: c.cap,
    ),
  );

  void _selectTree(SelectTreeCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'SelectTreeCommand',
    (raw) => repo_ffi_select_tree.zanshinSelectTree(
      raw,
      revision: c.revision,
      left: c.left,
      files: c.files,
      from: c.from,
      verb: c.verb,
    ),
  );

  void _show(ShowCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'ShowCommand',
    (raw) => repo_ffi_commit_views.zanshinShow(raw, revset: c.revset, limit: c.limit),
  );

  void _simplifyParents(SimplifyParentsCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'SimplifyParentsCommand',
    (raw) => repo_ffi_rebase.zanshinSimplifyParents(raw, source: c.source, revisions: c.revisions),
  );

  void _snapshot(SnapshotCommand c) =>
      _withHandle(c.commandId, c.handleId, 'SnapshotCommand', repo_ffi_precondition.zanshinSnapshot);

  void _split(SplitCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'SplitCommand',
    (raw) => repo_ffi_squash_split.zanshinSplit(
      raw,
      revision: c.revision,
      paths: c.paths,
      exactPaths: c.exactPaths,
      message: c.message,
      parallel: c.parallel,
      onto: c.onto,
      insertAfter: c.insertAfter,
      insertBefore: c.insertBefore,
      editedSelectedDescription: c.editedSelectedDescription,
      editedRemainingDescription: c.editedRemainingDescription,
      tree: c.tree,
    ),
  );

  void _squash(SquashCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'SquashCommand',
    (raw) => repo_ffi_squash_split.zanshinSquash(
      raw,
      revision: c.revision,
      from: c.from,
      into: c.into,
      paths: c.paths,
      exactPaths: c.exactPaths,
      message: c.message,
      useDestinationMessage: c.useDestinationMessage,
      keepEmptied: c.keepEmptied,
      editedDescription: c.editedDescription,
      trees: c.trees,
    ),
  );

  void _squashPlan(SquashPlanCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'SquashPlanCommand',
    (raw) => repo_ffi_squash_split.zanshinSquashPlan(
      raw,
      revision: c.revision,
      from: c.from,
      into: c.into,
      paths: c.paths,
      exactPaths: c.exactPaths,
      message: c.message,
      useDestinationMessage: c.useDestinationMessage,
      keepEmptied: c.keepEmptied,
      trees: c.trees,
    ),
  );

  void _status(StatusCommand c) => _withHandle(c.commandId, c.handleId, 'StatusCommand', repo_ffi_status.zanshinStatus);

  void _tagDelete(TagDeleteCommand c) =>
      _withHandle(c.commandId, c.handleId, 'TagDeleteCommand', (raw) => repo_ffi_tags.zanshinTagDelete(raw, c.names));

  void _tagSet(TagSetCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'TagSetCommand',
    (raw) => repo_ffi_tags.zanshinTagSet(raw, c.names, revision: c.revision, allowMove: c.allowMove),
  );

  void _tagTrack(TagTrackCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'TagTrackCommand',
    (raw) => c.untrack
        ? repo_ffi_tags.zanshinTagUntrack(raw, c.names, remotes: c.remotes)
        : repo_ffi_tags.zanshinTagTrack(raw, c.names, remotes: c.remotes),
  );

  void _tagUnsigned(TagUnsignedCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'TagUnsignedCommand',
    (raw) => repo_ffi_tags.zanshinTagUnsigned(raw, c.name, revision: c.revision),
  );

  void _tags(TagsCommand c) => _withHandle(c.commandId, c.handleId, 'TagsCommand', repo_ffi_tags.zanshinTags);

  void _undo(UndoCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'UndoCommand',
    (raw) => repo_ffi_mutate.zanshinUndo(
      raw,
      allowCrossWorkspace: c.allowCrossWorkspace,
    ),
  );

  void _workspaceAdd(WorkspaceAddCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'WorkspaceAddCommand',
    (raw) => repo_ffi_workspace.zanshinWorkspaceAdd(
      raw,
      destination: c.destination,
      name: c.name,
      revisions: c.revisions,
      messageParagraphs: c.messageParagraphs,
      colocate: c.colocate,
      sparse: c.sparse,
    ),
  );

  void _workspaceList(WorkspaceListCommand c) =>
      _withHandle(c.commandId, c.handleId, 'WorkspaceListCommand', repo_ffi_workspace.zanshinWorkspaceList);

  void _workspaceRemove(WorkspaceRemoveCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'WorkspaceRemoveCommand',
    (raw) => c.remove
        ? repo_ffi_workspace.zanshinWorkspaceRemove(raw, c.names)
        : repo_ffi_workspace.zanshinWorkspaceForget(raw, c.names),
  );

  void _workspaceRename(WorkspaceRenameCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'WorkspaceRenameCommand',
    (raw) => repo_ffi_workspace.zanshinWorkspaceRename(raw, c.newName),
  );

  void _workspaceRoot(WorkspaceRootCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'WorkspaceRootCommand',
    (raw) => repo_ffi_workspace.zanshinWorkspaceRoot(raw, name: c.name),
  );

  void _workspaceUpdateStale(WorkspaceUpdateStaleCommand c) => _withHandle(
    c.commandId,
    c.handleId,
    'WorkspaceUpdateStaleCommand',
    repo_ffi_workspace.zanshinWorkspaceUpdateStale,
  );
}

/// The `internal.dispatch_error` envelope the worker answers a command with
/// when its arm threw — on this isolate or on a network call's helper isolate.
Uint8List _dispatchErrorEnvelope(Object e) => fbs.EnvelopeObjectBuilder(
  ok: false,
  error: fbs.FfiErrorObjectBuilder(code: 'internal.dispatch_error', context: '$e'),
).toBytes();

/// Sent on the event port when a network call actually starts (Story 9.52): the
/// handle id of command [commandId] — for a clone the one the worker reserved —
/// so main forwards the call's progress, and only from then on (a call queued
/// behind another on its handle must not take that call's events). Not a
/// [RepoEvent] — main consumes it.
final class _NetworkHandleAnnouncement {
  const _NetworkHandleAnnouncement(this.commandId, this.handleId);

  final int commandId;
  final int handleId;
}

/// Answers the command [commandId] with [error].
typedef _CommandError = void Function(int commandId, Object error);

/// Runs a network call with the cancel [token] on a helper isolate and completes with its reply bytes.
typedef _NetworkCall = Future<Uint8List> Function(int token);

/// Answers a network call with its reply [bytes]; [token] is the call's cancel token.
typedef _NetworkReply = void Function(Uint8List bytes, int token);

/// Answers a network call that threw [error]; [token] is the call's cancel token.
typedef _NetworkFailure = void Function(Object error, int token);

/// Whether [command] runs on a helper isolate as a network call.
bool _isNetwork(WorkerCommand command) =>
    command is GitFetchCommand ||
    command is GitRemoteChangesCommand ||
    command is GitPushCommand ||
    command is FixCommand;

/// The worker's serialization of network calls (Story 9.52).
///
/// A network call — fetch, push, clone, remote-change poll — runs on a
/// short-lived helper isolate ([Isolate.run]) so the worker's event loop keeps
/// forwarding progress and serving other repos. While a fetch, push or fix
/// holds handle H, every [HandleScopedCommand] for H — [CloseRepoCommand]
/// included — waits in arrival order and runs after it, so the helper is the
/// only isolate that touches H's raw session (AD-2: Rust adds no handle
/// locking). A poll touches no session (it opens a repository of its own), so
/// while one runs only H's fetch, fix, next poll and close wait (the handle
/// closes once the poll ended); reads, mutations and pushes — dry runs
/// included — go on, so a push can hold H while a poll runs. Once a command
/// for H waits, every later one for H queues behind it, so arrival order
/// holds.
/// Calls on other handles, handle-free commands and events do not wait.
///
/// Each call carries a cancel token (`zanshin_network_token`, allocated when
/// the call starts, released by `zanshin_network_release` when it ends by any
/// path) that [cancel] cancels; a cancel of a queued call is
/// remembered, so the call starts with a cancelled token. [shutDown] cancels
/// every token and runs the shutdown once no call is in flight.
final class _NetworkScheduler {
  _NetworkScheduler(this._dispatch, this._answerError);

  /// Runs a command on the worker.
  final ValueSetter<WorkerCommand> _dispatch;

  final _CommandError _answerError;

  /// Handles a fetch, push or fix holds: every command for them waits.
  final Set<int> _busy = {};

  /// Handles a poll holds: only their fetch, fix, next poll and close wait. A
  /// push beside the poll puts its handle in [_busy] too.
  final Set<int> _polling = {};
  final Map<int, Queue<WorkerCommand>> _waiting = {};
  final Map<int, int> _tokens = {};

  /// Command ids of queued network calls that were cancelled: [run] takes an
  /// entry when its call starts, [_drain] drops one whose call answered
  /// without starting.
  final Set<int> _cancelledWhileQueued = {};

  /// How long a running poll has held each queued command back, by command id: the user did not start the poll, so a
  /// long wait leaves a record. A command that waits only for a push beside the poll is not here.
  final Map<int, Stopwatch> _heldByPoll = {};
  var _inFlight = 0;
  var _shuttingDown = false;

  /// Frees the worker's sessions; runs once no network call is in flight.
  VoidCallback? _whenIdle;

  /// Runs [command] now, or queues it behind its handle's network call — and
  /// behind every command already queued for that handle, so arrival order
  /// holds.
  void accept(WorkerCommand command) {
    if (command case HandleScopedCommand(:final int handleId)
        when _waits(command) || (_waiting[handleId]?.isNotEmpty ?? false)) {
      final Queue<WorkerCommand> queue = _waiting.putIfAbsent(handleId, Queue.new)..add(command);
      if (_polling.contains(handleId) && queue.any(_waitsForPoll)) {
        _heldByPoll[command.commandId] = Stopwatch()..start();
      }
    } else {
      _dispatch(command);
    }
  }

  /// Starts the network call of [commandId]: allocates its token, holds
  /// [handleId] (if any) — all of it when [holdsHandle], else only what
  /// [_waitsForPoll] — and runs [call] — which must hand the FFI call to a helper
  /// isolate — then hands its bytes to [reply], or its error to [fail], and
  /// releases the handle.
  void run({
    required int commandId,
    required int? handleId,
    required _NetworkCall call,
    required _NetworkReply reply,
    required _NetworkFailure fail,
    bool holdsHandle = true,
  }) {
    final int token = repo_ffi.zanshinNetworkToken();
    _tokens[commandId] = token;
    if (_cancelledWhileQueued.remove(commandId) || _shuttingDown) {
      repo_ffi.zanshinNetworkCancel(token);
    }
    final Set<int> held = holdsHandle ? _busy : _polling;
    if (handleId != null) {
      held.add(handleId);
    }
    _inFlight++;
    Future<Uint8List> running;
    try {
      running = call(token);
    } catch (e) {
      running = Future.error(e);
    }
    // A throw while answering (a decode, say) still answers — `internal.dispatch_error` — and the
    // handle is released below either way.
    void answer(VoidCallback step) {
      // The call may have ended before Rust attached the token (a helper that threw, a request the
      // reader refused): only its owner frees it — before the answer, so its caller finds it gone.
      repo_ffi.zanshinNetworkRelease(token);
      try {
        step();
      } catch (e) {
        _answerError(commandId, e);
      }
    }

    running
        .then((bytes) => answer(() => reply(bytes, token)), onError: (Object e) => answer(() => fail(e, token)))
        .whenComplete(() {
          _tokens.remove(commandId);
          _inFlight--;
          if (handleId != null) {
            _release(handleId, held);
          }
          if (_inFlight == 0) {
            final VoidCallback? idle = _whenIdle;
            _whenIdle = null;
            idle?.call();
          }
        })
        .ignore();
  }

  /// Cancels the network call of [targetCommandId]: its token if it runs, else
  /// — when it waits in a queue — the token it will start with (forgotten if
  /// the call answers without starting). Otherwise a no-op (finished, unknown,
  /// or not a network call).
  void cancel(int targetCommandId) {
    final int? token = _tokens[targetCommandId];
    if (token != null) {
      repo_ffi.zanshinNetworkCancel(token);
    } else if (_waiting.values.any(
      (queue) => queue.any((command) => command.commandId == targetCommandId && _isNetwork(command)),
    )) {
      _cancelledWhileQueued.add(targetCommandId);
    }
  }

  /// Cancels every network call — running or still to start — and runs
  /// [shutdown] once none is in flight, so no session is freed while a helper
  /// still uses it.
  void shutDown(VoidCallback shutdown) {
    _shuttingDown = true;
    _tokens.values.forEach(repo_ffi.zanshinNetworkCancel);
    if (_inFlight == 0) {
      shutdown();
    } else {
      _whenIdle = shutdown;
    }
  }

  /// Whether [command] must wait for a network call on its handle: every
  /// command while a fetch, push or fix runs; while a poll runs, those that
  /// [_waitsForPoll].
  bool _waits(WorkerCommand command) => switch (command) {
    HandleScopedCommand(:final int handleId) =>
      _busy.contains(handleId) || (_polling.contains(handleId) && _waitsForPoll(command)),
    _ => false,
  };

  /// Whether a running poll on its handle holds [command] back: a close and every network call but a push. A push and
  /// its dry run go on, as the user waits for them and the poll shares no session with them.
  bool _waitsForPoll(WorkerCommand command) =>
      command is CloseRepoCommand || (_isNetwork(command) && command is! GitPushCommand);

  /// Frees [handleId] from the call that held it in [held], then runs what
  /// waited for that.
  void _release(int handleId, Set<int> held) {
    held.remove(handleId);
    if (identical(held, _polling)) {
      // A push beside the poll can still hold these back: the poll's part of their wait ends here.
      for (final WorkerCommand command in _waiting[handleId] ?? const <WorkerCommand>[]) {
        _heldByPoll[command.commandId]?.stop();
      }
    }
    _drain(handleId);
  }

  /// Runs the queued commands for [handleId] in arrival order, up to the first
  /// that still waits.
  void _drain(int handleId) {
    final Queue<WorkerCommand>? queue = _waiting[handleId];
    while (queue != null && queue.isNotEmpty && !_waits(queue.first)) {
      final WorkerCommand command = queue.removeFirst();
      final int held = _heldByPoll.remove(command.commandId)?.elapsedMilliseconds ?? 0;
      if (held >= 500) {
        _log.info('Worker: ${command.runtimeType} waited $held ms behind a remote check');
      }
      _dispatch(command);
      // A call that started took its cancel in [run]; one answered without
      // starting (its handle or root refused) must not leave it behind.
      _cancelledWhileQueued.remove(command.commandId);
    }
    if (queue != null && queue.isEmpty) {
      _waiting.remove(handleId);
    }
  }
}

/// The helper-isolate half of a fetch (Story 9.52). Top-level, so the closure
/// [Isolate.run] sends captures nothing but its arguments.
Future<Uint8List> _fetchOnHelper(int raw, GitFetchCommand c, int token) => Isolate.run(
  () => repo_ffi_fetch.zanshinGitFetch(raw, remotes: c.remotes, refs: c.refs, cancelToken: token),
  debugName: 'ZanshinNetwork',
);

/// The helper-isolate half of a remote-change poll (Story 9.24), on the
/// workspace at [root] rather than on a session; see [_fetchOnHelper].
Future<Uint8List> _remoteChangesOnHelper(String root, String remoteName, int token) => Isolate.run(
  () => repo_ffi_remotes.zanshinGitRemoteChanges(root, remoteName, cancelToken: token),
  debugName: 'ZanshinNetwork',
);

/// The helper-isolate half of a `fix` (loop 9.9–9.12 second follow-on): its
/// tools may run long, so it runs like a network call; see [_fetchOnHelper].
Future<Uint8List> _fixOnHelper(int raw, FixCommand c, int token) => Isolate.run(
  () => repo_ffi_metaedit_duplicate_fix.zanshinFix(
    raw,
    source: c.source,
    paths: c.paths,
    includeUnchangedFiles: c.includeUnchangedFiles,
    allLines: c.allLines,
    cancelToken: token,
  ),
  debugName: 'ZanshinFix',
);

/// The helper-isolate half of a push (Story 9.52); see [_fetchOnHelper].
Future<Uint8List> _pushOnHelper(int raw, GitPushCommand c, int token) => Isolate.run(
  () => repo_ffi_push.zanshinGitPush(
    raw,
    remotes: c.remotes,
    bookmarks: c.bookmarks,
    tags: c.tags,
    all: c.all,
    tracked: c.tracked,
    deleted: c.deleted,
    allowEmptyDescription: c.allowEmptyDescription,
    allowPrivate: c.allowPrivate,
    allowConflicts: c.allowConflicts,
    revisions: c.revisions,
    changes: c.changes,
    named: c.named,
    dryRun: c.dryRun,
    options: c.options,
    cancelToken: token,
    trackBookmarks: c.trackBookmarks,
    trackTags: c.trackTags,
  ),
  debugName: 'ZanshinNetwork',
);

/// The helper-isolate half of a clone (Story 9.52); see [_fetchOnHelper].
Future<Uint8List> _cloneOnHelper(CloneRepoCommand c, int token) => Isolate.run(
  () => repo_ffi.zanshinRepoClone(
    source: c.source,
    destination: c.destination,
    remoteName: c.remoteName,
    colocate: c.colocate,
    noColocate: c.noColocate,
    depth: c.depth,
    branches: c.branches,
    tags: c.tags,
    objectHash: c.objectHash,
    cancelToken: token,
  ),
  debugName: 'ZanshinNetwork',
);

/// The synthesized `ffi.invalid_handle` envelope every command arm replies with
/// when [handleId] names no live handle.
///
/// Rust never sees the call — the handle is gone on this side — so the worker
/// builds the refusal itself, in exactly the shape `envelope.rs` would have
/// produced, except that `context` names the Dart-side handle id the caller
/// actually passed. One definition rather than one per arm: 33 copies of a
/// literal error code and context string are 33 chances to desync.
Uint8List _invalidHandleEnvelope(int handleId) => fbs.EnvelopeObjectBuilder(
  ok: false,
  error: fbs.FfiErrorObjectBuilder(
    code: 'ffi.invalid_handle',
    context: 'unknown or closed handleId: $handleId',
  ),
).toBytes();

/// Handle open/init/clone/convert FFI bytes: store the raw handle plus the
/// session-id event-demux mapping and reply with [HandleResult] — carrying the ok
/// envelope, whose report main decodes (Story 9.33) — on success, or forward the
/// error envelope as [BufferResult]. [nextId] hands out the next free handle id.
void _replyRepoOp(
  Uint8List bytes,
  int commandId,
  Map<int, int> handles,
  Map<int, int> sessionToId,
  SendPort responseSP,
  Logger log,
  ValueGetter<int> nextId,
) {
  final env = fbs.Envelope(bytes);
  if (env.ok && env.dataType == fbs.PayloadTypeId.RepoHandle) {
    final rh = env.data as fbs.RepoHandle;
    final int raw = rh.handle;
    final int id = nextId();
    handles[id] = raw;
    sessionToId[rh.sessionId] = id;
    log.fine('Worker: repo opened raw=$raw session=${rh.sessionId} → handleId=$id');
    responseSP.send((commandId, HandleResult(id, bytes)));
  } else {
    responseSP.send((commandId, BufferResult(bytes)));
  }
}

/// Map a worker-decoded [ZanshinRawEvent] to the public [RepoEvent] sent to
/// main, substituting the already-resolved `handleId` for the raw handle.
RepoEvent _rawEventToRepoEvent(int handleId, ZanshinRawEvent raw) => switch (raw) {
  RawOpHeadsChangedEvent(:final List<String> paths) => OpHeadsChangedEvent(handleId, paths),
  RawWorkingCopyHeartbeatEvent(:final List<String> paths) => WorkingCopyHeartbeatEvent(handleId, paths),
  RawWatchErrorEvent(:final String message) => WatchErrorEvent(handleId, message),
  RawProgressEvent(:final String operation, :final double progress, :final String message) => ProgressEvent(
    handleId,
    operation,
    progress,
    message,
  ),
};

ZanshinFfiException _envelopeToException(Uint8List bytes) =>
    repo_ffi_precondition.decodeEnvelopeErrorInternal(fbs.Envelope(bytes));
