---
title: 'Bridge and FFI — close order, guards and what the log says [fix]'
type: bugfix
ticket: '7'
created: '2026-12-04'
status: done
baseline_revision: 'c5f686692c12c9f22d057513fdeaaa501d91f5b1'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md
warnings: [oversized]
deferred:
  - summary: 'R7-B1 has no witness: no test seam observes that `_doClose` clears the event sink before it kills the worker isolate on the ack-timeout path, short of a hook only for the test; the order is fixed in code and matches `_onWorkerDeath`.'
    evidence: '`packages/zanshin_core/lib/src/worker/zanshin_worker.dart` `_doClose`; `_shutdownAckTimeout` is a `static const` and every `ShutdownCommand` is answered, so a test cannot reach the ack-timeout path.'
    resolved: >-
      2026-12-04 — handed on: note on 14.22, whether a seam only for the test is allowed (Ralph).
  - summary: >-
      project-context.md still calls the Rust side single-threaded with the worker isolate as the sole consumer, while the new safety comments say one isolate at a time per handle (the worker, or a helper isolate its network scheduler hands the handle to).
    evidence: |-
      `_bmad-output/project-context.md` lines 311-313 ("The Dart worker isolate is the sole consumer (AD-2) … one isolate serializes all access") and 853-854 ("single-threaded Rust-side"); the story rewrote the same claim in `envelope.rs`, `handle.rs`, `repo.rs` and added a `RepoSession: Send` assert. The fix edits the agent ruleset, so it is deferred to Ralph.
    location: >-
      _bmad-output/project-context.md:311
    severity: low
    resolved: >-
      2026-12-04 — handed on: note on 14.16, which corrects project-context.md (Ralph).
---

<intent-contract>

## Intent

**Traces:** R7

**Problem:** Low-severity findings in the Dart bridge (`packages/zanshin_core`), the FFI crate (`crates/zanshin-ffi`) and the app's handle callers (code review 2026-11-30, §2.5 B1–B4, B6–B8 and §10.2 D1, D2, D3, D5, D6, plus the note of 2026-12-03 on closed handles): close clears the event sink after killing the worker, some adapters cut a string at an interior NUL, the dispatch log prints the refused value, `RepoSession: Send` is held only by comments, a panic never reaches the log file, the watcher can drop a whole event kind, decoders hand out lazy FlatBuffers lists, closed or never-started calls leave a precondition or a cancel token behind, `diffLines` drops its warnings, an unknown `ResolveTool` gets the wrong code, and most app callers of `repo.handle.*` let a closed-handle error escape.

**Approach:** Reproduce each finding with a witness test at the level of the defect, then make the smallest fix per finding. D3 is already fixed (commit `bcb1e206`): it is recorded as not reproducing. Cancel tokens get one owner: the caller that allocated a token releases it after the call, through one new FFI export.

## Boundaries & Constraints

**Always:**
- Each finding is reproduced first; its witness is seen failing before the change. A finding that does not reproduce gets no fix and is named in `## Auto Run Result` with the reason.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A stand-in that has a conformance test (`app/test/conformance/`) gets the case for its correction, seen failing against the old stand-in first.
- New or changed lines get tests (coverage is not measured in this run, but the loop's final gate measures it).
- A new error case or export is documented where its siblings are (`docs/ffi-abi.md`, the rustdoc bullets the header lifts, `docs/rust-error-codes.md` when a code is added).
- Comments carry no story, epic or finding ids.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Change what any verb does with a valid argument.
- Rename or renumber any existing FFI export or error code (decision 14.f).
- The one call shell, the request reader helpers, the error-constructor helpers and the per-call span (B5, D4): Story 14.10.
- Lower `coverage-baseline.txt` or add an `exclude_prefix`.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R7-B2 | Interior NUL to a C-string or list adapter | `openRepo`, `detect`, `convert`, `getChange`, `abandon` with `'a\u0000b'` | `ArgumentError` on the calling side, no native call | Same `ArgumentError` as `rejectInteriorNul` siblings |
| R7-B2log | Dispatch failure | a command whose adapter throws, value carries a unique marker | log line names `ArgumentError` (the type) and the command id | neither marker nor error text in the log |
| R7-B6 | Busy dispatch thread | 300 heartbeats, then an op-heads change, then two watch errors | exactly one op-heads, one heartbeat, one error event (latest message) | no "channel full" path |
| R7-B8 | Reply after close | handle-scoped call in flight, then `close()` | `lastPreconditionOf(handle)` is null | — |
| R7-B8tok | Network helper never reaches Rust | fetch with a NUL remote through the worker | the call's token is no longer registered | `internal.dispatch_error` answer unchanged |
| R7-D5 | Unknown tool | `ResolveRequest` with `ResolveTool(9)` | `ffi.invalid_argument` | nothing written |
| R7-11 | Closed handle mid-flow | a caller's port throws `RepoHandleClosedError` | no uncaught error, no error text or toast, loading/busy state cleared | — |

</intent-contract>

## Code Map

Dart bridge (`packages/zanshin_core/lib/src/`):
- `worker/zanshin_worker.dart` -- `_doClose` 3794-3818 kills (3809) before `unregisterEventSink()` (3815); `_onWorkerDeath` 3643-3665 has the right order and its comment. `openRepo` 401, `getChange` 664, `detect` 938, `convert` 964, `abandon` 1064 lack the guard (`initRepo` 451 / `cloneRepo` 514 show it; rationale comment at 2971-2977). Dispatcher catch logs `$e\n$st` at 4041; same `$e` pattern at 4350, 4410, 4556. `_lastPreconditions` 365, written in `_recordPrecondition` 3775-3783, removed only in `closeRepo` 620 before the close is sent. `_NetworkScheduler.run` 5513-5560 allocates the token (`zanshinNetworkToken`), `whenComplete` 5549. `diffLines` 1747, arm `_diffLines` 4812.
- `worker/repo_handle.dart` -- 96 verbs start with `throw StateError('RepoHandle is already closed')`; `getChange` 173, `abandon` 650, `diffLines` 1791 (`Future<List<HunkLine>>`); class doc 69-70 promises warnings on every result.
- `ffi/request_bytes.dart` -- `rejectInteriorNul` 75-79 / `rejectInteriorNuls` 87-91 (the guard to reuse).
- `ffi/repo.dart` -- `zanshinRepoOpen` 27, `zanshinNetworkToken` 145, `zanshinRepoDetect` 168, `zanshinRepoConvert` 188.
- `ffi/change.dart` 30 `zanshinChange`; `ffi/mutation_result.dart` 83-87 `zanshinAbandon` (sibling `zanshinNewChange` 55-58 guards).
- `ffi/diff.dart` -- `decodeDiffLinesEnvelopeInternal` 422-432 drops `env.warnings`; `ffi/zanshin_warning.dart` 447-482 `WarnedList`, `decodeEnvelopeWarningsInternal` (example: `bookmark.dart:214`).
- B7 lazy-list sites (store a generated list getter without copying): `commit_views.dart:347-350`, `git_push_result.dart:531, 625, 629`, `git_fetch_result.dart:207-209`, `operation.dart:509, 584-585, 607`, `remote.dart:191, 218`, `selected_tree.dart:276-277`, `workspace.dart:411-412`, `resolve_list.dart:212`, `zanshin_raw_event.dart:85, 88`. Leave `graph_topology_view.dart`'s private lazy fields (deliberate, O(1) decode).

FFI (`crates/zanshin-ffi/src/`):
- `repo.rs` -- `RepoSession` 560-571; `zanshin_network_token` 645-653 (doc 641-642 admits the leak), `zanshin_network_cancel` ~670; SAFETY comment in `zanshin_repo_close` 1022-1029; `spawn_dispatch_thread` 608-620 (`while let Ok(event) = rx.recv()`).
- `envelope.rs` -- SAFETY 796-798 in `session_from_handle`; `catch` 1618-1627, `panic_message` 1641-1649.
- `ffi_strings.rs` -- `ZanshinBuf` 110-120 with `unsafe impl Send/Sync` and their SAFETY comment 116-118 (only ever used as `*mut ZanshinBuf`).
- `handle.rs` -- module doc line 4 and `# Safety` 20-21 also say "single worker isolate".
- `tracing_init.rs` -- `init_with_dir` 62-96 (`Once`, file sink `zanshin.log.YYYY-MM-DD` in `ZANSHIN_LOG_DIR`); no panic hook anywhere.
- `watcher.rs` -- `WatcherEvent` 27-43; `send_or_drop` 85-91 (`try_send` drops the NEWEST, logs "dropping oldest"); `handle` 115-141; `sync_channel(256)` 176; unit test `send_or_drop_fills_then_drops_and_warns` 275-292 (goes with the queue). `events.rs` 98-116 `dispatch` holds the sink lock across the callback.
- `resolve.rs` -- unknown tool 96-101 → `map_mutate_err(MutateError::invalid(..))` (`jj.invalid_input`); reader doc 59-63; wrapper doc 174-198; unit test 312-314 asserts `JJ_INVALID_INPUT`. Sibling pattern: `movement.rs:42-53` (`FfiErrorObj { code: FFI_INVALID_ARGUMENT, context: Some(..) }`).
- `crates/zanshin-jj/src/cancel.rs` -- `register` 84, `attach` 93-105, `cancel` 109 (unknown id no-op), `CancelGuard::drop` 169-173 removes; private `registry()`. `crates/zanshin-jj/tests/it/api_stability.rs:3013-3018` pins the cancel API. `crates/zanshin-jj/src/repo.rs:1245, 1493` comments also say "single worker isolate".
- Tests: `tests/it/resolve_ffi.rs` (`resolve_request` helper 115), `tests/it/events_ffi.rs` (own-process sink), `tests/it/watcher.rs` (reads the receiver with `recv_timeout`; recovery test reads `paths` 212-215), `tests/it/ffi_abi_doc_sync.rs` (`EXPECTED_EXPORTS = 122` at 35; index rows must match rustdoc bullets), `crates/test-helpers` `own_process!`.

Docs: `_bmad-output/project-context.md:335-337` (watcher bullet), `_bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md:250-254` (AD-5), `docs/ffi-abi.md:1038` (undelivered-token bound "256") and § Cancel 1135-1162, `docs/ffi-abi.md` index rows (resolve 689).

App callers of a closed handle (item 11). `RepoHandle` is `final`; tests fake one level up, at the ports. Already safe: `ProjectSession` (serial queue), `UndoTimelineModel`, `ListModel`, `ViewStateCleanup`, `GraphContent`, graph drops / card-menu remote reads / unsigned notice / gap callout (`on Object`), `ImmutableReasons` (FutureBuilder). Need a fix (all under `app/lib/src/features/`):
- `graph/graph_view_model.dart` -- `_execute` 742-755 rethrows (pinned by `app/test/features/graph/graph_view_model_test.dart:841-855`, which must change), `_checkHead` 959-972, `_run` 1054-1094, `updateStale` 558-577, `showGap` 410-420.
- `graph/graph_inspector.dart` -- `InspectorViewModel` `_fetch` 1700, `_previews` 1788, `_summaryRead` 1362, `_readFocus` 1331, `diffLines` 697, `_planSquash` 1611.
- `graph/graph_search_controller.dart` -- `_read` 81 (`prepare` 287), `_countBatch` 502, `_lookupBatch` 530, `_lookupOne` 550.
- `undo_timeline/operation_changes_model.dart` -- `_load` 464 (leaves the view blank for good), `_readSummaries` 505, `_read` 558-571, `_readFocused` 337, `diffLines` 265.
- `sync/sync_model.dart` -- `_read` 500, `fetch` 252, `poll` 289-296; `pushNow` 354 toasts `'$error'`.
- `sync/push_sheet_model.dart` -- `load` 268, `_replan` 584 → `_planModes` 609 / `_planChange` 626 (phase stays `loading`: sheet stuck on "Checking…"), `_recheck` 749; push run 497 and `_fix` 721 show `'$error'`.
- `settings/settings_view_model.dart` -- `recountImmutable` 235, `revsetError` 274, `runRemote` 353, `_readProject` 572, `_readBuiltinMatches` 602, `_readRemotes` 615, `_readBookmarks` 638.
- `home/home_page_view_model.dart:125` `_track` toasts `'$error'`.
- Stand-ins: `app/test/helpers/fake_projects.dart:172-265` `FakeProjectRepo` throws `StateError('RepoHandle is already closed')` (conformance: `app/test/conformance/project_repo_conformance_test.dart`); port fakes (`fake_remote_sync.dart`, `fake_settings_reads.dart`, `fake_graph_search_source.dart`, `fake_undo_timeline.dart`, `scripted_graph_source.dart`, test-local `_Actions`/`_Details`) inject errors through answer/crash hooks.

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` -- B1: in `_doClose` call `unregisterEventSink()` before `_isolate.kill`, matching `_onWorkerDeath` (one comment pointing at the reason there). B2: guard `openRepo`, `detect`, `convert`, `getChange`, `abandon` with `rejectInteriorNul(s)` on the calling side; the dispatcher's catch (4041) and the three helper-failure logs (4350, 4410, 4556) log `${e.runtimeType}` and the command id, not `$e` (keep the stack trace). B8: drop `_lastPreconditions[handleId]` again once the `CloseRepoCommand` reply arrives (all earlier replies are in by FIFO), and clear the map in teardown. B8/D6: `_NetworkScheduler.run`'s `whenComplete` calls the new release adapter for the call's token. D1: `diffLines` returns `WarnedList<HunkLine>`.
- [x] `packages/zanshin_core/lib/src/worker/repo_handle.dart` -- guards for `getChange` and `abandon`; `diffLines` returns `Future<WarnedList<HunkLine>>`; the closed guard throws a new `RepoHandleClosedError` (a `StateError` subtype, same message) in all verbs.
- [x] `packages/zanshin_core/lib/src/ffi/{repo,change,mutation_result}.dart` -- adapter backstop guards for `zanshinRepoOpen/Detect/Convert`, `zanshinChange`, `zanshinAbandon`; new adapter `zanshinNetworkRelease(int token)`.
- [x] `packages/zanshin_core/lib/src/ffi/diff.dart` -- decoder returns `WarnedList(lines, decodeEnvelopeWarningsInternal(env))`.
- [x] B7 sites listed in the Code Map -- copy each lazy list into a plain Dart list (`List.unmodifiable(...)`, keeping the read-only behaviour models had).
- [x] `packages/zanshin_core/lib/...` (where `RepoHandle` lives, exported from the package barrel) -- define `RepoHandleClosedError extends StateError`.
- [x] `crates/zanshin-jj/src/cancel.rs` -- `pub fn release(id: u64) -> bool`: removes the entry when it is registered and not attached; returns whether it removed one. Update `api_stability.rs`.
- [x] `crates/zanshin-ffi/src/repo.rs` -- new export `zanshin_network_release(token: u64) -> bool` (`catch_unwind`, infallible, `false` on panic); update `zanshin_network_token`'s doc (the caller releases its token after the call). B3: compile-time `RepoSession: Send` check next to the struct; rewrite the SAFETY comment at 1022-1029.
- [x] `crates/zanshin-ffi/src/{envelope.rs,ffi_strings.rs,handle.rs}`, `crates/zanshin-jj/src/repo.rs:1245,1493` -- SAFETY/`# Safety`/comment wording names the per-handle scheduler (one isolate at a time per handle, the worker's `_NetworkScheduler` hands a handle to a helper isolate exclusively); remove `ZanshinBuf`'s `unsafe impl Send/Sync` if `cargo check -p zanshin-ffi --all-targets` passes, else state the assumption that holds today.
- [x] `crates/zanshin-ffi/src/tracing_init.rs` -- B4: install a panic hook once (inside the `Once`) that logs `error!` with the panic's location and message, then calls the previous hook.
- [x] `crates/zanshin-ffi/src/watcher.rs`, `repo.rs` `spawn_dispatch_thread` -- B6: replace the 256 channel with one pending slot per kind (op-heads, heartbeat, error with the latest message; each kind keeps the latest batch's paths so the wire is unchanged) behind a `Mutex` + `Condvar`; the dispatch thread takes and delivers whatever is pending (one event per kind) until the watcher stops. Remove `send_or_drop`, its warning and its unit test.
- [x] `crates/zanshin-ffi/src/resolve.rs` -- D5: unknown tool → `ffi.invalid_argument` built like `movement.rs:42-53`; move the case in the reader doc and in the wrapper doc to the `ffi.invalid_argument` bullet; fix the unit test at 312.
- [x] `cargo make codegen` -- regenerate `zanshin_ffi.h` and `bindings.dart` (new export, changed doc bullets); bump `EXPECTED_EXPORTS` to 123; add the `zanshin_network_release` index row and the release step to § Cancel in `docs/ffi-abi.md`; fix the "256" bound at `docs/ffi-abi.md:1038`.
- [x] `_bmad-output/project-context.md:335-337`, `architecture-zanshin.md:250-254` -- describe the pending flags; no "drop-oldest", no 256 channel.
- [x] App callers listed under item 11 in the Code Map -- catch `RepoHandleClosedError` where the caller handles `ZanshinFfiException` today, and treat it as a discarded result: no rethrow, no error text, no toast; clear the busy/loading state the call set (the push sheet leaves `loading` for `ready`; `OperationChangesModel._load` ends without a blank view). `GraphViewModel._execute` stops rethrowing it (update `graph_view_model_test.dart:841-855` for this error type only; other errors still rethrow). For the three toasts/texts, a closed handle shows nothing.
- [x] `app/test/helpers/fake_projects.dart` + `app/test/conformance/project_repo_conformance_test.dart` -- the stand-in throws `RepoHandleClosedError`; the conformance case expects that type (seen failing against the old stand-in first).
- [x] Tests -- one witness per row of the I/O matrix and per Acceptance Criterion below (names in Verification).

**Acceptance Criteria:**
- R7-B1: WHEN `ZanshinWorker.close()` takes the ack-timeout path, the system shall clear the event sink before it kills the worker isolate. (If no test seam can observe this order without a hook only for the test, record the reason under Witnesses and put it in `deferred:`.)
- R7-B3: WHEN `RepoSession` holds a field that is not `Send` (an `Rc`), the crate shall fail to compile (checked once by hand; recorded under Witnesses).
- R7-B4: WHEN a panic is caught inside an FFI call after logging is initialised, the log file shall hold its location (`file:line`) and its message (own-process Rust test with `ZANSHIN_LOG_DIR` in a temp dir).
- R7-B7: WHEN a decoder with a list field returns, each list shall be a plain Dart list (not a `_Fb…` FlatBuffers view), checked per touched decoder.
- R7-B8tok: WHEN a network call ends by any path (answered, refused by the reader, or failed before reaching Rust), its cancel token shall no longer be registered (real-worker Dart test: the token number is the next id after one the test allocates; `zanshinNetworkRelease` on it returns `false`). WHEN `zanshin_network_release` gets an attached, unknown or `0` token, it shall return `false` and change nothing.
- R7-D1: WHEN the diff envelope holds warnings, `RepoHandle.diffLines` shall return a `WarnedList<HunkLine>` with those warnings, and the app's callers keep reading the lines.
- R7-D5: WHEN `zanshin_resolve` gets a `ResolveTool` value it does not know, the system shall refuse with `ffi.invalid_argument`, and the wrapper's rustdoc bullet for that code shall name the case.
- R7-11: WHEN a traced caller's handle closes between its calls, the system shall raise no uncaught error and show no error text; the plan lists each traced caller and the test of each fixed one (widget-level where the defect is visible: the push sheet's "Checking…" and the Show-changes body).

## Implementation Notes

- **`ZanshinBuf`:** its `unsafe impl Send/Sync` is removed; `cargo check`/`clippy -p zanshin-ffi --all-targets` pass without it.
- **Watcher:** `PendingEvents` (one slot per kind behind a `Mutex` + `Condvar`) replaces the channel; `recv_timeout` reuses `std::sync::mpsc::RecvTimeoutError` so the integration tests read it as before.
- **Panic hook:** installed once inside the logging `Once`; it is process-wide and chains to the previous hook.
- **Closed handle, item 11 — every traced caller and its test:**
  - `GraphViewModel`: `_execute` returns `GraphActionDisabled(GraphDisabledReason.closed)` (a new enum value; the runner is free again) — "a closed handle discards the action and leaves the runner free"; the old rethrow test now uses another `StateError`. `_run`, `updateStale`, `showGap` (answers false), `_checkHead` — group "a closed handle ends each read quietly" (4 tests).
  - `InspectorViewModel`: `_readFocus`, `_summaryRead`, `_previews`, `_fetch`, `_planSquash` (runs nothing) — group "a closed handle ends each read quietly" in `graph_inspector_test` (4 widget tests).
  - `diffLines` (the inspector and Show changes): one shared fix in `inspector_diff_view.dart` (`expand`, `_reread`) — "a closed handle leaves the gap closed, its re-read closes it; the controls stay live".
  - `GraphSearchController`: `_read` (answers its fallback), `_countBatch`, `_lookupBatch` (after review: the lookups already kept are still announced), `_lookupOne` — "a closed handle ends every search read quietly and announces the lookups it kept".
  - `OperationChangesModel`: `_load` sets `closed`, and the view shows the new string `operationChangesClosed` ("The project closed before its changes were read.") instead of a blank body; `_readSummaries`, `_read`, `_readFocused` — group "a closed handle" (3 widget tests).
  - `SyncModel`: `pushNow` — "a closed handle: false, no toast, no longer busy"; `fetch`, `poll`, `_loadRemotes` (the lists not read yet keep their values; `_read` lets the closed error through) — "a closed handle: the fetch, the poll and the remote reads end with no toast".
  - `PushSheetModel`: `load`, `push` (checked inside its `on Object` arm: an own arm put `push` over the 50-line limit), `_planModes`, `_planChange`, `_fix`, `_recheck` (the footer then reads as checked, with no result and no error) — group "a closed handle ends each call quietly" (6 tests) and the widget test "a closed handle while it plans: the sheet leaves "Checking…" and shows no error".
  - `SettingsViewModel`: `recountImmutable`, `revsetError`, `runRemote`, `_readBuiltinMatches`, `_readRemotes`, `_readBookmarks` — "a closed handle ends the project reads quietly", "a closed handle: a remove notes nothing, a revset check finds no error". `_readProject` needs no arm: its try makes worker-level environment calls only, no handle call.
  - `HomePageViewModel._track` — "a track on a repository whose close was asked for shows no error toast".
- **`avoid_catching_errors`:** `RepoHandleClosedError` is a `StateError` (the plan's design), so each `on RepoHandleClosedError` arm carries `// ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug` on the line before it (37 sites). `dart format` moves a trailing comment off the `} on` line, so the ignore sits as the last line of the try body.
- **Review patches (applied by the orchestrating run, the implementer could not be resumed in the same turn):** the closed-error type is checked for 17 port verbs; the fetch-helper failure log is checked for the type and against the refused remote, and the fetch test proves its token number; `recountImmutable`'s heads arm gets a case (`FakeSettingsReads.membersError`); the search controller announces lookups kept before a closed content read; the panic hook reuses `envelope::panic_message`; `zanshin_repo_close`'s `# Safety` doc names the per-handle scheduler (codegen rerun); the undelivered-token paragraph in `docs/ffi-abi.md` no longer claims a bound the slots do not give; the closed text in Show changes gets `ValueKey('operation-changes-closed')`; `forwardLogRecord` writes an interior NUL as `\0` instead of cutting the record off.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 33 findings — high 0, medium 4, low 25, false 4, maybe-false 0
- findings:
  - `[medium]` `[patch]` (verification-gap) the closed-handle type is asserted only for `status()`; a verb reverted to a plain `StateError` would slip past the app's `on RepoHandleClosedError` arms — `bridge_guards_test` now asserts `RepoHandleClosedError` for 17 verbs the ports call; seen red with `diffLines`'s guard taken back.
  - `[medium]` `[patch]` (verification-gap) the network-helper failure log is not checked — the fetch test now carries a marker in the refused remote and asserts the `… helper failed for command <id>: ArgumentError` line and no marker; seen red with `$e` put back.
  - `[medium]` `[patch]` (verification-gap) `recountImmutable`'s heads-read arm is never reached — `FakeSettingsReads.membersError` and a case where the count reads and the heads read is closed; seen red with the arm taken back.
  - `[low]` `[patch]` (verification-gap, other) the token witness guesses `before + 1` — the test now asserts the next token is `before + 2`, so the fetch took exactly that id.
  - `[low]` `[reject]` (verification-gap, other) B1 has no witness — already recorded in `deferred:`; not appended twice.
  - `[low]` `[reject]` (blind) `revsetError` answers `null` on a closed handle, so a revset typed while the project closes is written unchecked — the write is what `jj config set` does with the same text, only on a project mid-close; a fix needs a new sentinel through the validators.
  - `[low]` `[reject]` (blind) `runRemote` answers `null` on a closed handle and the remote form closes — the form edits a project that is closing; unlikely in daily use, a fix needs a new result type.
  - `[false]` `[reject]` (blind) the panic hook writes the panic message to the log against the no-user-data rule — requirement 5 of the story asks for exactly this: the log holds the panic's location and message.
  - `[low]` `[patch]` (blind) the panic hook copies `panic_message` with another fallback text — it now calls `envelope::panic_message`.
  - `[low]` `[reject]` (blind) two more log sites print `$e` (`zanshinRepoClose failed during shutdown`, `dropping malformed event`) — neither carries a refused argument value (a close takes only a handle; the other is a decode error), and neither is the dispatch log.
  - `[low]` `[patch]` (blind) AD-2 wording still says single-isolate — `zanshin_repo_close`'s `# Safety` doc rewritten and codegen rerun; the architecture's AD-2 rationale is left (a decision record, not a safety comment).
  - `[low]` `[patch]` (blind) `docs/ffi-abi.md` claims the watcher slots bound undelivered tokens — the paragraph now says the listener queues without waiting for Dart and the leak is shutdown-only.
  - `[low]` `[patch]` (blind) the token witness can pass vacuously — same fix as the `before + 2` row.
  - `[low]` `[patch]` (blind) the search controller keeps a lookup but never announces it after a closed content read — the arm now falls through to `_notify()`; test renamed and asserts a notification, seen red with `return` put back.
  - `[medium]` `[patch]` (blind) the settings witness ends without an assertion — grouped with the `recountImmutable` row; the test now asserts the count and heads stay.
  - `[low]` `[reject]` (blind) B7 copies with `List.unmodifiable` while older decoders use `.toList()` — no harm named; the touched models keep the read-only lists they had.
  - `[low]` `[reject]` (blind) verb docs still say `Throws [StateError]` — still true (`RepoHandleClosedError` is a `StateError`); 96 doc edits for no behaviour.
  - `[low]` `[patch]` (blind) the closed text in Show changes has no stable id — `ValueKey('operation-changes-closed')` added.
  - `[low]` `[reject]` (edge) = the `revsetError` row above.
  - `[low]` `[reject]` (edge) = the `runRemote` row above.
  - `[low]` `[reject]` (edge) `SyncModel.reload` shows its success toast when the remote read hit a closed handle — the project is closing; a fix needs a new flag through `reload`.
  - `[low]` `[patch]` (edge) = the search-announce row above.
  - `[false]` `[reject]` (edge) panic message in the log — as above, required by the story.
  - `[low]` `[reject]` (edge) the panic hook could re-enter tracing if the file writer itself panics — the writer does not panic in practice; a fix needs a thread-local guard.
  - `[low]` `[patch]` (edge) = the `docs/ffi-abi.md` bound row above.
  - `[low]` `[patch]` (edge) = the `before + 2` row above.
  - `[false]` `[reject]` (edge) the precondition witness may pass vacuously because `status()` records none — it was seen red ("Expected: null Actual: <Instance of 'Precondition'>"), so `status()` records one.
  - `[low]` `[reject]` (intent) D6 is fixed by the token's owner releasing it, not by the push/fix exports — the outcome holds for the only caller of the C ABI (the worker releases after every call, every path); the story offers the scalar token as "one way".
  - `[false]` `[reject]` (intent) item 11 catches only closes between calls, and the fakes throw asynchronously — a close does not fail a call already sent (it queues behind it, FIFO), and every caller awaits the port inside its `try`, so a synchronous and an asynchronous throw land in the same arm.
  - `[low]` `[reject]` (intent) B1 has no witness — recorded in `deferred:`.
  - `[low]` `[reject]` (intent) B6 is witnessed at `PendingEvents`, below the dispatch thread, and delivery order is per kind — the kind was lost at the slot level, and every consumer matches each event by type.
  - `[low]` `[reject]` (intent) D1's warnings reach no UI — the story asks only that the caller reads the lines from the `WarnedList`.
  - `[low]` `[patch]` (intent) `forwardLogRecord` still cuts a record at an interior NUL — it writes the NUL as `\0`; witness `log_forwarder_test` "a record with an interior NUL reaches the log whole", seen red (the line ended at `nul-head-…`).

### 2026-12-04 — Review pass (follow-up: witnesses against their tests)
- verdicts: 33 findings — high 0, medium 5, low 24, false 4, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind) project-context.md 311-313 and 853 still say the Rust side is single-threaded with the worker as sole consumer — real; the fix edits the agent ruleset, so it is in `deferred:`.
  - `[low]` `[patch]` (blind) `docs/ffi-abi.md` § `RepoSession` says the dispatch thread drains the watcher's `Receiver` — now names `PendingEvents` and one event per kind.
  - `[low]` `[reject]` (blind) a watcher slot keeps only the latest batch's paths, so the `paths` doc and the recovery test's `recovery_touch` lookup can miss a path — no consumer reads paths (plan Design Notes); the test drains 200 ms of silence before its touch, so a later op-heads batch needs new noise; merging paths would drop the O(1) slot bound, more than a direct correction.
  - `[low]` `[patch]` (blind) the worker released the token in `whenComplete`, after the reply was posted, so a caller reading the token right after its reply races the worker — the release now runs in `answer`, before the reply or the failure is sent. No witness: the window is a scheduling race that no test reaches deterministically; `network_operation_test`'s two token cases now hold without it.
  - `[low]` `[reject]` (blind) a worker close or death still fails handle calls with a plain `StateError` the new arms do not catch — a different event from a closed handle (the intent's note is about closed handles); on quit the UI goes away, and a worker death is an error worth showing; a fix changes the correlator's error type, more than a direct correction.
  - `[false]` `[reject]` (blind) the dispatch and helper logs now drop the error's `name` and `message` — the I/O matrix (R7-B2log) asks for the type and the command id and "neither marker nor error text in the log".
  - `[low]` `[reject]` (blind) every panic is printed to stderr twice (console layer + the chained default hook) — dev console only; skipping the chain would lose the default hook's backtrace, more than a direct correction.
  - `[low]` `[patch]` (blind) the process-wide panic hook is not documented — `docs/ffi-abi.md` § `internal.panic` now says every panic after `zanshin_logging_init` reaches the log at `error` with location and message.
  - `[low]` `[reject]` (blind) 37 `// ignore: avoid_catching_errors` lines at the end of each try body — style only; one boundary conversion is a refactor across the ports, more than a direct correction.
  - `[low]` `[reject]` (blind) `SyncModel._loadRemotes` keeps a partial update when a later read hits the closed handle — the lists belong to a project that is closing and nothing reads them after; the `reload` toast part is the carried row below.
  - `[low]` `[patch]` (blind) the `!closed` guard on the re-plan after a push has no test — `push_sheet_model_test` "a push that hits a closed handle after its tracking re-plans nothing"; seen red with `!closed` taken out ("Expected: empty Actual: WhereIterable<String>:[…dry-run…]").
  - `[low]` `[reject]` (edge) carried — the panic hook could re-enter tracing if the file writer panics (same row in the first pass).
  - `[low]` `[patch]` (edge) a throw from `zanshinNetworkRelease` inside `whenComplete` would skip `_inFlight--` and hold the handle — fixed by the release move above: the release now runs in `answer`, and `whenComplete` holds only the bookkeeping.
  - `[low]` `[reject]` (edge) a worker killed while a helper isolate runs a network call leaks that call's token — the registry is process-wide and the worker is killed only at shutdown or death; `docs/ffi-abi.md` already calls the leak shutdown-only; a fix needs a sweep of `_tokens` before the kill.
  - `[false]` `[reject]` (edge) the exported release called after the call started but before `attach` makes the verb uncancellable — `zanshin_network_release`'s doc says "once the call it was passed to has ended", and the worker, the only caller, releases only after the call answered.
  - `[low]` `[reject]` (edge) carried — `revsetError` answers `null` on a closed handle.
  - `[low]` `[reject]` (edge) carried — `runRemote` answers `null` on a closed handle.
  - `[low]` `[reject]` (edge) carried — `SyncModel.reload` shows its success toast after a closed remote read.
  - `[false]` `[reject]` (edge) carried — the precondition witness passes vacuously because `status()` records none (it was seen red).
  - `[medium]` `[patch]` (verification-gap) the closed-error type is asserted for 17 verbs, not for `graphLayout`, `diff`, `findChanges`, `squashPlan`, `edit`, `describe` or `gitRemoteRemove`, which the fixed callers reach — added to the `verbs` map in `bridge_guards_test`; seen red with `graphLayout`'s guard put back to a plain `StateError` ("threw StateError:<Bad state: RepoHandle is already closed>").
  - `[medium]` `[patch]` (verification-gap) the dispatch thread's per-batch loop has no test; a loop that delivers only the first event passes every sink test — `events_ffi::an_op_heads_change_and_a_heartbeat_together_both_reach_the_sink`; seen red 3 of 3 runs with the loop cut to `batch.iter().take(1)` ("both kinds reach the sink for session 1; got [OpHeadsChanged]"). The test drains whole batches: `collect_until_watcher_event` returns mid-drain and drops the events after its match.
  - `[medium]` `[patch]` (verification-gap) the clone-helper failure log moved to the type with no test — `network_operation_test` "a clone that fails before it reaches Rust logs only the error type and frees its token" (marker in a `user:…@` source); seen red with `$e` put back ("Expected: non-empty").
  - `[low]` `[reject]` (intent) carried — B6 is witnessed at `PendingEvents`, below the dispatch thread (the dispatch loop now has its own sink-level witness, row above).
  - `[low]` `[reject]` (intent) the B4 witness calls `envelope::catch` directly, not an `extern "C"` export, and the hook logs every panic — every export runs its body in `envelope::catch`; logging all panics is what the hook is for (now documented).
  - `[low]` `[reject]` (intent) the worker-level token witness covers only "failed before Rust"; "attached" is shown at `cancel::release`, not through the export — every path ends in the same `answer` call, and the export is a `catch_unwind` around `cancel::release`.
  - `[low]` `[reject]` (intent) "no native call" for a NUL argument is not asserted directly — the guard runs before `_sendCommand`/`toNativeUtf8` and the adapter witnesses saw the native answer turn into a throw.
  - `[medium]` `[patch]` (intent) the clone-helper log and `_answerNetworkError` are untested — grouped with the clone-log row above (same fix); `_answerNetworkError`'s log line stays without a test of its own (the same one-line change as its two tested siblings).
  - `[false]` `[reject]` (intent) `isPlainList` is stricter than "not a `_Fb…` view" — no defect: it pins the read-only lists the models had.
  - `[medium]` `[patch]` (intent) app witnesses inject the closed error at the port; real handles are linked to it for 17 verbs only — grouped with the 17-verbs row above (same fix).
  - `[low]` `[reject]` (intent) Show changes shows a neutral "closed" line rather than nothing — the plan's design (a blank body was the defect); it is not error text.
  - `[low]` `[reject]` (intent) carried — `SyncModel.reload`'s success toast.
  - `[low]` `[reject]` (intent) carried — `revsetError` / `runRemote` answer "no error".
  - `[low]` `[reject]` (intent) the `graph_inspector_test` closed group asserts view-model fields, not rendered text — the inspector is not one of the two surfaces the criterion names for widget level, and its fields drive what renders.

## Design Notes

- **D3 does not reproduce:** commit `bcb1e206` (2026-12-02) already removes a cancel remembered for a queued call that answers without starting (`_drain`), with its test in `network_operation_test.dart:228-267`. No change.
- **Token ownership:** the caller that allocates a token (`zanshin_network_token`) releases it after the call (`zanshin_network_release`). This closes every leak path in one place — the push/fix/fetch/clone reader refusing before `attach` (D6), a helper that throws before the FFI call, and a failed `Isolate.run` (B8) — without changing four export signatures and deprecating four schema fields. `release` skips an attached token, so a late release cannot pull the token from a running call; `cancel` on a released token stays a no-op.
- **`RepoHandleClosedError`:** a subtype keeps every existing `on StateError` / `throwsStateError` working and lets the app catch a closed handle without swallowing other `StateError`s (a `.first` on an empty list, say). No shared app helper: each caller adds one `on RepoHandleClosedError` arm next to its `on ZanshinFfiException` arm.
- **Watcher slots:** a kind's slot holds the latest batch's paths (or the latest error message); no consumer reads paths (all match on type only), so keeping the latest batch loses nothing and leaves the wire unchanged.
- **B2 log witness:** the worker forwards its records to the Rust log file (`ZANSHIN_LOG_DIR`); the witness sends a raw command whose adapter refuses a value carrying a unique marker (`worker.sendRaw`), then reads the file for the command's line.

## Verification

**Commands:**
- `cargo test -p zanshin-ffi` and `cargo test -p zanshin-jj --test it api_stability::` and `cargo test -p zanshin-jj --lib cancel` -- expected: pass.
- `cargo clippy -p zanshin-ffi -p zanshin-jj --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean.
- `cargo make codegen` -- expected: header and bindings regenerated and committed.
- `cargo make test-core` (zanshin_core `dart test` with the gate's env), `cargo make --allow-private test-core-analyze`, `dart format --set-exit-if-changed packages/zanshin_core` -- expected: pass/clean.
- `flutter test` in `app/` for the touched test files (graph, undo_timeline, sync, settings, home, conformance), `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed app` -- expected: pass/clean.

**Checks run (2026-12-04):**
- `cargo test -p zanshin-ffi` -- lib 247 passed, `it` 420 passed.
- `cargo test -p zanshin-jj --test it api_stability::` -- 47 passed. `cargo test -p zanshin-jj --lib cancel` -- 11 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` -- clean. `cargo fmt --all --check` -- clean.
- `cargo make codegen` -- run; a second run changes nothing (the diff hash stays the same).
- `cargo make --allow-private test-core` -- 1246 passed. `cargo make --allow-private test-core-analyze` -- 0 findings. `dart format --set-exit-if-changed packages/zanshin_core` -- clean.
- `cargo make test-app` (the whole app suite) -- 3143 passed. `cargo make --allow-private test-dart-analyze` -- 0 findings. `dart format --set-exit-if-changed app` -- clean.
- `flutter gen-l10n` in `app/` -- the generated files are committed with the new string.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`; the parity oracle (no jj verb changed).

**Witnesses:** (test name: the failure seen before the change)
- `cancel::tests::release_removes_only_a_registered_token_no_verb_holds`: compile error "cannot find function `release`".
- `push_ffi::releasing_a_token_removes_only_one_no_call_holds`: written after the export; with the change taken back for one run (`zanshin_network_release` answering `false`) it failed at push_ffi.rs:396 "the refused call left its token behind", then passed with the change put back.
- `watcher::tests::a_busy_consumer_gets_one_event_per_kind_with_the_latest_values` (against the old channel): "assertion `left == right` failed: the op-heads change is kept".
- `resolve_ffi::an_unknown_tool_is_an_invalid_argument`: left `Some("jj.invalid_input")`, right `Some("ffi.invalid_argument")`.
- `panic_log_ffi::a_caught_panic_is_logged_with_its_location_and_message`: "the log file holds the panic's location panic_log_ffi.rs:22 and message: """.
- R7-B3, by hand: a `witness_rc: std::rc::Rc<()>` field in `RepoSession` gave "error[E0277]: `Rc<()>` cannot be sent between threads safely" at the assert; the field was removed again.
- R7-B1: no witness. No test seam observes the order without a hook only for the test (in `deferred:`).
- `bridge_guards_test` "an interior NUL is refused on the calling side / by the handle-free verbs": "threw ZanshinFfiException(jj.path_not_found: a)".
- `bridge_guards_test` "… / by the handle verbs": "threw ZanshinFfiException(jj.change_not_found: a)" and "(jj.change_not_found: ok)".
- `bridge_guards_test` "a dispatch failure logs the error type and the command id, never the refused value": "Expected: non-empty Actual: []" (the logged line held the refused value).
- `bridge_guards_test` "a reply that arrives while its handle closes leaves no precondition behind": "Expected: null Actual: <Instance of 'Precondition'>".
- `bridge_guards_test` "a verb on a closed handle throws a RepoHandleClosedError, which is a StateError": compile error "'RepoHandleClosedError' isn't a type".
- `interior_nul_adapters_test` "the path adapters refuse an interior NUL", "the change-id adapters refuse an interior NUL": "returned [12, 0, 0, 0, …]" where a throw was expected.
- `network_operation_test` "a fetch that fails before it reaches Rust leaves no cancel token registered": "Expected: false Actual: <true> the worker released the fetch token".
- `warnings_test` "diff_lines_carries_the_calls_warnings": "is not an instance of 'WarnedList<HunkLine>'".
- R7-B7, `isPlainList` asserts in `commit_views_test`, `push_test`, `fetch_test`, `op_log_test` (OpShow, OpAbandonResult), `workspace_test`, `events_test`, `remotes_test` and the new `selected_tree_and_resolve_list_test` (12 tests): "has `runtimeType` with value '_FbGenericList<String>'"; for the remotes, "has `an element write` with value <Closure>".
- Conformance, `project_repo_conformance_test` (5 `FakeProjectRepo` cases): "threw StateError:<Bad state: RepoHandle is already closed>" against the old stand-in.
- `graph_view_model_test` "a closed handle discards the action and leaves the runner free": "Actual: <null>"; group "a closed handle ends each read quietly" (4 tests): an uncaught "Bad state: RepoHandle is already closed".
- `graph_inspector_test` group "a closed handle ends each read quietly" (4 widget tests), `inspector_diff_view_test` "a closed handle leaves the gap closed, …", `operation_changes_model_test` group "a closed handle" (3 widget tests): each red with the uncaught closed error or the error text it showed.
- `graph_search_controller_test` "a closed handle ends every search read quietly and keeps nothing": red at each stage in turn (prepare, count, lookup, content).
- `sync_model_test` "a closed handle: false, no toast, no longer busy" and "a closed handle: the fetch, the poll and the remote reads end with no toast": red (the fetch, poll and remote-read arms were seen red together in the second test, not one by one).
- `push_sheet_model_test` group "a closed handle ends each call quietly" (6 tests) and `push_sheet_test` "a closed handle while it plans: the sheet leaves "Checking…" and shows no error": all red against the old model.
- `settings_remotes_group_test` "a closed handle ends the project reads quietly", "a closed handle: a remove notes nothing, a revset check finds no error": red.
- `home_page_test` "a track on a repository whose close was asked for shows no error toast": red (the error toast showed).
- Review patches, each run once with its change taken back: `bridge_guards_test` "a verb on a closed handle throws a RepoHandleClosedError, …" ("threw StateError:<Bad state: RepoHandle is already closed>" for `diffLines`); `network_operation_test` "a fetch that fails before it reaches Rust …" ("Expected: non-empty Actual: []" with the helper log back on `$e`); `settings_remotes_group_test` "a closed handle: a remove notes nothing, …" ("The following RepoHandleClosedError was thrown" with the heads arm removed); `graph_search_controller_test` "… announces the lookups it kept" ("Expected: a value greater than <0> Actual: <0>"); `log_forwarder_test` "a record with an interior NUL reaches the log whole …" (written first; red: the log line ended at the NUL).

**Checks run after the review patches (2026-12-04):**
- `cargo test -p zanshin-ffi --lib` -- 247 passed; `--test it panic_log_ffi::` 1 passed, `ffi_abi_doc_sync::` 17 passed, `push_ffi::releasing_a_token` 1 passed. `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` clean; `cargo fmt --all --check` clean; `cargo make codegen` rerun (the `zanshin_repo_close` doc).
- `cargo make --allow-private test-core` -- 1247 passed; `test-core-analyze` 0 findings; `dart format --set-exit-if-changed` clean (zanshin_core and app).
- `flutter test` `test/features/graph/graph_search_controller_test.dart test/features/settings test/features/undo_timeline` -- 224 passed; `cargo make --allow-private test-dart-analyze` 0 findings.
- Before the patches, the touched app files (conformance, graph, home, settings remotes, sync, undo timeline): 776 passed.

**Witnesses added by the follow-up pass (2026-12-04),** each seen red with its change taken back for one run, then green with it put back:
- `events_ffi::an_op_heads_change_and_a_heartbeat_together_both_reach_the_sink`: with the dispatch loop cut to `batch.iter().take(1)`, red 3 of 3 runs, "both kinds reach the sink for session 1; got [OpHeadsChanged]".
- `bridge_guards_test` "a verb on a closed handle throws a RepoHandleClosedError, …" (now 24 verbs: `graphLayout`, `diff`, `findChanges`, `squashPlan`, `edit`, `describe`, `gitRemoteRemove` added): with `graphLayout`'s guard back on `StateError`, "threw StateError:<Bad state: RepoHandle is already closed>".
- `network_operation_test` "a clone that fails before it reaches Rust logs only the error type and frees its token": with `$e` back in the clone arm, "Expected: non-empty".
- `push_sheet_model_test` "a push that hits a closed handle after its tracking re-plans nothing": with `!closed` taken out of the re-plan condition, "Expected: empty Actual: WhereIterable<String>:[…--dry-run…]".
- No witness: the token release now runs before the reply instead of in `whenComplete` — the order only closes a scheduling race no test reaches deterministically. The two doc patches (`docs/ffi-abi.md` § `RepoSession`, § `internal.panic`) change no behaviour.

**Checks run in the follow-up pass (2026-12-04):**
- `cargo test -p zanshin-ffi --test it events_ffi::` -- 4 passed (3 runs); `watcher::` 8 passed; `ffi_abi_doc_sync::` 17 passed.
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` -- clean. `cargo fmt --all --check` -- clean (after `cargo fmt --all` on the new test).
- `dart test` (gate env) `test/worker/bridge_guards_test.dart test/worker/network_operation_test.dart` -- 24 passed. Whole zanshin_core suite, `dart test` with the gate env -- 1248 passed.
- `flutter test test/features/sync/push_sheet_model_test.dart` -- 47 passed.
- `cargo make --allow-private test-core-analyze` and `test-dart-analyze` -- 0 findings each. `dart format --set-exit-if-changed` in `packages/zanshin_core` and `app` -- clean.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`; no codegen (no FFI or schema change); no parity oracle (no jj verb changed).

## Auto Run Result

Status: built

- **Not reproduced:** D3 — commit `bcb1e206` already removes a cancel remembered for a queued call that answers without starting; no change.
- **Fixed without a witness:** R7-B1 (sink cleared before the kill on the ack-timeout path; see `deferred:`).
- **Summary:** every other finding of the story is reproduced and fixed with a witness seen red (list under Verification → Witnesses). Cancel tokens are released by the caller that allocated them (new export `zanshin_network_release`, 123 exports, no rename); the push and fix exports themselves do not release a token their reader refuses — the worker does, after every call. A closed handle raises `RepoHandleClosedError` (a `StateError`), and every traced app caller ends quietly on it.
- **Files changed:**
  - `crates/zanshin-jj/src/cancel.rs` — `release`; `crates/zanshin-ffi/src/repo.rs` — `zanshin_network_release`, `RepoSession: Send` check, safety docs; `envelope.rs`, `handle.rs`, `ffi_strings.rs` — safety wording, `ZanshinBuf` impls removed; `tracing_init.rs` — panic hook; `watcher.rs` — one pending slot per kind; `resolve.rs` — unknown tool is `ffi.invalid_argument`; header and bindings regenerated.
  - `packages/zanshin_core`: worker (close order, NUL guards, type-only logs, precondition drop, token release, `diffLines` warnings), `repo_handle.dart` (`RepoHandleClosedError`), adapters (NUL guards, `zanshinNetworkRelease`), 13 decoders (plain lists), `log_forwarder.dart` (NUL kept as `\0`).
  - `app/lib/src/features/{graph,undo_timeline,sync,settings,home}` — closed-handle arms; `GraphDisabledReason.closed`; l10n string `operationChangesClosed`.
  - Tests in `crates/zanshin-ffi/tests/it`, `packages/zanshin_core/test`, `app/test` (fakes, conformance); docs `docs/ffi-abi.md`, `project-context.md`, `architecture-zanshin.md`.
- **Review:** 33 findings — 13 patched (4 medium, 9 low; several rows share one fix), 0 deferred, 20 rejected (4 false, 16 low with their reasons in the Review Triage Log).
- **Follow-up review pass (2026-12-04):** 33 findings — 7 patch entries (3 medium entries carrying 5 medium rows, 4 low, plus 1 low fixed by the same release move), 1 deferred (project-context.md wording, an agent ruleset), 25 rejected (4 false, 21 low, reasons in the Review Triage Log). Patches: sink-level witness for the dispatch loop (`events_ffi`), the closed-error type asserted for 24 verbs (adds `graphLayout`, `diff`, `findChanges`, `squashPlan`, `edit`, `describe`, `gitRemoteRemove`), a clone-helper log witness, a witness for the push sheet's no-re-plan-on-close guard, the worker releases a network token before it sends the answer, and two `docs/ffi-abi.md` corrections (dispatch thread, panic hook). Files: `crates/zanshin-ffi/tests/it/events_ffi.rs`, `packages/zanshin_core/lib/src/worker/zanshin_worker.dart`, `packages/zanshin_core/test/worker/{bridge_guards,network_operation}_test.dart`, `app/test/features/sync/push_sheet_model_test.dart`, `docs/ffi-abi.md`.
- **Follow-up review recommended: false** — this follow-up pass patched no `high` entry (medium 3 entries, low 4).
- **Verification:** see Verification → Checks run, Checks run after the review patches, and Checks run in the follow-up pass. The full gate (`cargo make test`, coverage) was not run, by the gate rule.
- **Residual risks:** the closed-error type is asserted for 24 of the 96 `RepoHandle` verbs (`app/lib` also calls others, such as the remaining mutation verbs and the other `gitRemote*` verbs; each shares the same one-line guard); `_answerNetworkError`'s type-only log has no test of its own; a worker or isolate close still fails calls with a plain `StateError` (rejected: not a closed handle). The panic hook is process-wide and logs the panic message at `error` (the story asks for it; a jj-lib panic text can hold a path); `revsetError` and `runRemote` treat a closed handle as no error (rejected as unlikely); the new Show-changes string is UI text not checked visually in the catalogue.
