---
title: 'A remote poll at open does not hold the project'
type: bugfix
ticket: '29'
created: '2026-12-02'
status: done
baseline_revision: '887e59c82b9aaa0e014e68de79ddbc5a18309981'
route: full
route_source: auto
risk: high
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-remote-poll-at-open-does-not-hold-the-project-fix.md'
warnings: [oversized]
deferred:
  - summary: >-
      Running-app check (criterion 4 and the rerun of 14.3's check): open a repository whose origin is
      ssh://git@10.255.255.1/x.git right after start with a second project listed, activate the app, see the cards
      while the poll runs, switch (returns at once, log shows the poll ending jj.cancelled); close and switch during a
      fetch to that remote; ⌘⌫ with Projects key changes nothing. Not run unattended: it drives the real app on the
      user's own project registry, and the app activation and ⌘⌫ need Computer Use, which asks the user for access.
    resolved: >-
      2026-12-02 — checked in the running app (Ralph asked for it after the loop; Marionette and Computer Use, test
      repos, settings restored): the activation's poll ran beside the refresh's reads; a switch during the poll returned
      at once and the poll ended jj.cancelled, the old handle closed; a switch and a close during a fetch with a Reload
      queued behind it cancelled the fetch (jj.cancelled) and closed the handle; ⌘⌫ with Projects key changed nothing.
  - summary: >-
      Question for Ralph: the ticket's boundary says "only reads stop waiting behind a poll"; the run lets mutations
      go on beside a poll too (the close still waits). Keep that? (Recommendation: keep it. The poll runs on a
      repository of its own and touches no session, and on the worker a jj read also snapshots, so reads and
      mutations are no separate classes there; holding mutations back would need a per-command list.)
    evidence: |-
      `_NetworkScheduler._waits` (zanshin_worker.dart): while a poll runs, only network calls and the close wait;
      every other handle-scoped command runs when nothing is queued before it.
    location: >-
      packages/zanshin_core/lib/src/worker/zanshin_worker.dart (_NetworkScheduler)
    severity: low
    resolved: >-
      2026-12-02 — decided (Ralph): keep it; reads and mutations both go on beside a poll, network calls and the close
      still wait.
  - summary: >-
      A network call cancelled while queued keeps its id in `_NetworkScheduler._cancelledWhileQueued` when it never
      reaches `run` (its handle lookup or, new with the poll, its root read refuses).
    evidence: |-
      `cancel` adds the id; only `run` removes it. `_lookUp` refusals of a fetch, push or fix already skip `run`
      (pre-existing); `_gitRemoteChanges` now also replies to a refused root read without `run`. One int per such
      call, for the worker's lifetime; no wrong behaviour, as ids are not reused.
    location: >-
      packages/zanshin_core/lib/src/worker/zanshin_worker.dart (_gitRemoteChanges, _lookUp, _NetworkScheduler.cancel)
    severity: low
    resolved: >-
      2026-12-02 — fixed (plan-14-29-closing-run, commit bcb1e206): `_drain` drops the cancel once it dispatched the
      call.
---

<intent-contract>

## Intent

**Problem:** The worker marks a handle busy for a remote poll, so every read queues behind it: at app activation the poll and a session refresh start together, the refresh's read waits behind a poll that never answers, the cards stay skeletons, and a switch waits on the session queue while the poll is cancelled only after the switch (circular wait). The same wait happens for a fetch or push with a refresh behind it. `SyncModel.poll` also starts a remote call after its model was disposed.

**Approach:** (1) The poll runs on a repository of its own, opened at the workspace root, and holds only the handle's network calls; reads, mutations and close go on. (2) `ProjectSession` signals "leaving" before a switching or closing call waits its turn; `SyncModel` cancels its fetch, polls and pushes (the sheet's too) on that signal. (3) `SyncModel.poll` checks `_disposed` before each remote call.

## Boundaries & Constraints

**Always:** Witness rule: every behaviour change has a test seen red without the change, listed under Verification › Witnesses with its failure line; criterion 1's witness runs against the real worker with a remote not named `origin`. Stand-ins follow the worker's rule: a read waits behind the handle's running fetch or push, never behind a poll. A fetch, push or fix still queues behind a running poll, and a poll still queues behind them. Result and warnings of a successful poll stay what they were (the open's fix-up warnings come first in the envelope). Update every doc comment and `project-context.md` line that says the poll holds the handle. `docs/rust-error-codes.md` gains the codes the poll can now emit (`jj.path_not_found`, `jj.repo_not_found` from the open) and loses `ffi.invalid_handle` for it.

**Never:** Change what a successful poll, fetch or push returns, or when and how often the poll runs. Let a fetch, push or fix stop holding its handle. Touch the worker's close queuing beyond the poll (14.7). Share a Rust session between threads (no `Arc<Mutex>`, no field read through the raw pointer from the helper). Run the full gate.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|---|---|---|---|
| Read during poll | poll's git held, `status()` / `opLog()` on the same handle | read answers while the poll still runs | — |
| Network call during poll | poll held, `gitFetch()` / `gitPush()` same handle | waits until the poll ends | cancelled while queued → starts cancelled |
| Close during poll | poll held, `close()` | close answers at once; poll still ends (cancel → `jj.cancelled`) | queued network calls after the close answer `ffi.invalid_handle` |
| Poll whose root no longer opens | folder gone | `jj.path_not_found` / `jj.repo_not_found` | silent in `SyncModel` (fine log) |
| Switch with refresh behind fetch | fetch held, `refresh()` queued, `open(other)` | returns; `cancel fetch` logged; old `close` requested | cancelled fetch ends `jj.cancelled` |
| Close with refresh behind push | sheet push or `pushNow` held, refresh queued, `closeProject()` | returns; push cancelled | push answers `PushFailureKind.cancelled` |
| Open of the open project | `open(currentPath)` | nothing cancelled | — |
| Poll disposed mid-lookup | `fetchRemotes()` held, model disposed, released | no `remoteChanges` call starts | — |

</intent-contract>

## Code Map

- `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` -- `_NetworkScheduler` (~5435): `accept` queues a `HandleScopedCommand` when `_busy` holds its handle. Add a second set for polls: a handle polling queues only `GitFetchCommand`/`GitRemoteChangesCommand`/`GitPushCommand`/`FixCommand`. `run` takes whether the call holds the whole handle. `_gitRemoteChanges` (~4566): after `_lookUp`, read the root synchronously on the worker with `repo_ffi_workspace.zanshinWorkspaceRoot(raw)` + `decodeWorkspaceRootEnvelopeInternal` (on `ZanshinFfiException` reply those bytes), then `_runOnHelper` with the root. `_remoteChangesOnHelper` (~5569) passes the root. Docs of `remoteChanges` (~1241).
- `packages/zanshin_core/lib/src/ffi/remote.dart` -- `zanshinGitRemoteChanges(int rawHandle, …)` → `(String workspaceRoot, String remoteName, {cancelToken})`, both strings through `rejectInteriorNul` + `toNativeUtf8`.
- `crates/zanshin-ffi/src/remotes.rs` -- `zanshin_git_remote_changes(handle, …)` (~304) → `(workspace_root: *const c_char, remote_name, cancel_token)`: `Repo::open_with_report(root)`; on error `map_repo_err(e).with_report(CallReport::warnings(outcome.warnings))`; on success `remote_changes`, `CallReport::take`, prepend the open's warnings, `remote_changes_to_envelope`. Error/safety docs follow. `map_repo_err` in `repo.rs:47` becomes `pub(crate)`.
- `crates/zanshin-ffi/tests/it/remote_changes_ffi.rs` -- `poll(handle, …)` helper → poll by root; the invalid-handle case becomes a root that is no repo.
- Codegen: `cargo make codegen` regenerates `crates/zanshin-ffi/include/zanshin_ffi.h` and `packages/zanshin_core/lib/src/ffi/bindings.dart`.
- `packages/zanshin_core/lib/src/worker/repo_handle.dart:870-889`, `worker_command.dart:~817` -- docs say later calls, close included, wait for the poll.
- `packages/zanshin_core/test/worker/network_operation_test.dart` -- real-worker rig: `repoWithOrigin`, `slowGit`, marker pattern (test at ~219). Add the criterion-1 witness here.
- `app/lib/src/features/projects/project_session.dart` -- `open` (132), `convert` (142), `initRepo` (148), `closeProject` (168), `_clone`'s switch `_serial` (392). Add `Listenable get leaving` (a `ValueNotifier<int>` bumped while a repo is open; `open` only when `_target(path) != _path`), disposed in `dispose`.
- `app/lib/src/features/sync/sync_model.dart` -- new optional `Listenable? leaving` → cancels `_running` and the sheet's running calls; `poll` (271): `if (_disposed) return;` before each `_sync.remoteChanges`. `dispose` removes the listener.
- `app/lib/src/features/sync/push_sheet_model.dart` -- `dispose` (545) cancels `_running`: expose that loop as a public method the sync model calls.
- `app/lib/src/features/home/project_scope.dart:317-336` -- pass `leaving: session.leaving`.
- `app/test/helpers/fake_remote_sync.dart` -- add a gate for `fetchRemotes()` and a `Future<void> handleFree` (completes when no fetch, push or dry run of it runs; polls excluded).
- `app/test/helpers/fake_projects.dart` -- `FakeProjectRepo.read` (216): add `FakeProjectRepos.readBehind` (`Future<void> Function(String path)?`) awaited first.
- `app/test/features/home/home_page_test.dart:245-278` -- the 14.3 switch/close witness; model criterion 2's witness on it with `session.refresh()` queued behind the held fetch.
- Tests: `app/test/features/projects/project_session_test.dart`, `app/test/features/sync/sync_model_test.dart`, `app/test/features/sync/push_sheet_model_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_core/test/worker/network_operation_test.dart` -- witness first (red): a poll of remote `upstream` held by a slow git; `status()` and `opLog()` on the same handle answer within 5 s; a `gitFetch` on it does not finish before the poll is cancelled; `close()` answers while the poll runs; the poll ends `jj.cancelled` -- criterion 1 at the level of the defect.
- [x] `crates/zanshin-ffi/src/remotes.rs`, `repo.rs`, `tests/it/remote_changes_ffi.rs`, `docs/rust-error-codes.md`, then `cargo make codegen` -- the poll by workspace root on a repository of its own.
- [x] `packages/zanshin_core/lib/src/ffi/remote.dart`, `worker/zanshin_worker.dart`, `worker/repo_handle.dart`, `worker/worker_command.dart` -- root lookup on the worker, poll lane in the scheduler, docs.
- [x] `app/test/helpers/fake_remote_sync.dart`, `fake_projects.dart` -- stand-ins get the worker's read rule and the `fetchRemotes` gate.
- [x] `app/test/features/home/home_page_test.dart` -- witness (red): open, held fetch, `session.refresh()` queued behind it, `open('/r/jj')` returns, `cancel fetch` logged, `close /r/zanshin` requested; then held push via `pushNow` + refresh + `closeProject()` returns with the push cancelled -- criterion 2.
- [x] `app/lib/src/features/projects/project_session.dart` (+ `project_session_test.dart`) -- `leaving` fires for open of another path, convert, init, close and a clone's switch; not for an open of the open project, nor without an open project.
- [x] `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart`, `app/lib/src/features/home/project_scope.dart` (+ `sync_model_test.dart`, `push_sheet_model_test.dart`) -- cancel on leaving (the model stays usable: a later fetch runs); criterion 3 witness (red): `fetchRemotes` held, poll, dispose, release → no `changes` entry.
- [x] `_bmad-output/project-context.md` -- the network-call bullet (~144-148): a poll holds only the handle's network calls.
- [ ] Running app (criterion 4, high-risk check): build and run the app, open a repository whose origin is `ssh://git@10.255.255.1/x.git` right after start with a second project listed, activate; cards show descriptions while the poll runs; a switch returns at once; the log shows the poll ending `jj.cancelled`. Rerun 14.3's check (close/switch during a fetch to an unreachable remote; ⌘⌫ with Projects key changes nothing). If the app cannot be run unattended, record why and add a `deferred:` item.

**Acceptance Criteria:**
- Given an open project whose remote poll never ends, when the graph, the inspector or a refresh reads the project, then the reads return while the poll runs, and a fetch or push on it still waits for the poll.
- Given a fetch, push or poll that never ends with a session refresh pending behind it, when the user switches or closes the project, then the call returns without waiting, each cancelled call ends `jj.cancelled` (a push as `PushFailureKind.cancelled`), and the old handle's close is requested.
- Given a poll still looking up its remotes, when the sync is disposed, then no remote call starts.
- Given the running app with an unreachable origin opened right after start, when the app becomes active, then the cards show while the poll runs and a switch returns at once with the poll ending `jj.cancelled`.

## Implementation Notes

- The poll's FFI call takes `(workspace_root, remote_name, cancel_token)` and opens its own `Repo`; the open's
  fix-up warnings come first in the envelope, an open failure carries them on the refusal. The worker reads the root
  through `zanshinWorkspaceRoot(raw)` before the helper starts and answers that read's refusal as the poll's reply.
- A folder already gone refuses in that root read (`jj.jj_lib_error` "There is no Jujutsu repo in …", the handle's
  start-up), not in the poll's open: `jj.path_not_found` / `jj.repo_not_found` come only when the folder goes between
  the two. `remote_changes_test.dart` pins the first case; the Rust `remote_changes_ffi.rs` tests pin the open's
  `jj.repo_not_found`. `SyncModel` stays silent either way (fine log).
- The scheduler's `_drain` now runs every queued command that no longer waits and keeps the waiting ones in order:
  without it a read queued during a fetch, behind a fetch that then waits for a poll, waited for the poll (the circular
  wait again). Witnessed by its own real-worker test (below).
- Edge left as is: a root read that the handle's start-up runs could report fix-up warnings of its own; they are not
  forwarded (the handle ran the same fix-up at open, so it has nothing left to report in practice).
- `PushSheetModel.cancelRunning` is the dispose loop made public; a sheet whose push it cancelled shows the cancelled
  push (phase done, `PushFailureKind.cancelled`), as Ralph's design note expects for a refused switch.
- Running-app check (criterion 4): not run, see `deferred:`.
- After review (2026-12-02), superseding the `_drain` note above: a `CloseRepoCommand` waits for a running poll on
  its handle, as the network calls do, so the handle closes only once the poll ended (criterion 2; the rest of close
  stays with 14.7). Arrival order holds again: `accept` queues a handle-scoped command whenever its handle already has
  a waiting queue, and `_drain` runs the queue in order up to the first command that still waits. A read that arrives
  after a fetch waiting for a poll therefore waits for that fetch; in the app the switch or close cancels both first
  (`leaving`). Reads and mutations that arrive with nothing queued still go on during a poll.
- `remote_changes_test.dart`'s refused-poll probe is a second poll (a network call a leaked poll hold would stop), not
  `status()`. `zanshin_git_remote_changes` logs its `workspace_root` at debug once parsed.
- `_bookmarkNames` stays extracted from `SyncModel.poll`: inlined, `poll` reports `avoid_high_cognitive_complexity`
  (16, limit 15).

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 33 findings — high 0, medium 5, low 17, false 8, maybe-false 3
- note: the close and order patches below follow the ticket (criterion 2: "the old handle is closed once it has ended"; boundary: the worker side of close stays 14.7's) over this plan's own matrix row "Close during poll: close answers at once", which misread it; the row is superseded, the `<intent-contract>` block is left as written.
- findings (blind-hunter):
  - `[medium]` `[patch]` `_drain` runs commands out of arrival order (a mutation or close overtakes a fetch/push waiting for a poll) — patched: `accept` queues behind a non-empty waiting queue, `_drain` runs in order and stops at the first waiting command; witness (b) red with the queue check off.
  - `[low]` `[patch]` `_drain` could overwrite commands re-queued during its loop — patched with the same change (the queue is drained in place again).
  - `[low]` `[reject]` the root read runs a start-up on the worker per poll — a few ms every 5–15 min; caching the root adds per-handle state for no measured gain.
  - `[low]` `[reject]` each poll opens the repository again, unmeasured — one open per poll interval and remote; not worth a benchmark here.
  - `[maybe-false]` `[reject]` the poll's open may write (fix-up, op-heads reconcile) while the handle mutates — jj's on-disk model is built for concurrent processes (FR-MCP-9: GUI, MCP and CLI on one repo); a fix-up is needed only if the workspace moved after open; if true it would be low.
  - `[false]` `[reject]` the fresh repository may see other config than the handle — `remote_changes` calls `refresh_settings` on the handle path too, so the old poll also re-read the config from disk; no in-memory override survived it.
  - `[false]` `[reject]` "folder gone" has two codes, undocumented — `RepoHandle.remoteChanges` documents both (the root read's `jj.jj_lib_error` and the open's `jj.path_not_found` / `jj.repo_not_found`).
  - `[low]` `[patch]` `ffi.null_pointer` / `ffi.utf8_error` rows do not name the poll — patched: both rows name `zanshin_git_remote_changes`.
  - `[low]` `[reject]` a fetch started between leaving and the switch's turn holds the handle again — with arrival order kept, a fetch that arrives after the queued read runs after it, and the switch then disposes the model, which cancels it; the leftover window needs extra state.
  - `[low]` `[reject]` a creation that then fails still cancels a running push — the ticket decides the cancel happens before the queue (Ralph, 2026-12-02); rare.
  - `[low]` `[reject]` "open of the open project" has no end-to-end test — `SyncModel` cancels only on the signal, which `project_session_test` pins not firing.
  - `[low]` `[patch]` the `cancelRunning` test was never seen red — red run done (empty body: `TimeoutException after 0:00:30`), recorded under Witnesses.
  - `[medium]` `[defer]` criterion 4 and 14.3's rerun not run — already in `deferred:` (needs Computer Use access, which an unattended run cannot ask for).
  - `[low]` `[patch]` the FFI debug line no longer names the polled repository — patched: logs `workspace_root` at debug level once parsed.
  - `[low]` `[reject]` `_bookmarkNames` is an unrequested extraction — inlined, `poll` exceeds the analyzer's cognitive-complexity limit (16 > 15), a gate failure; the extraction stays.
- findings (edge-case-hunter):
  - `[low]` `[reject]` leaving cancels a sheet dry run; after a refused switch Push stays disabled — needs a refused switch while a dry run checks; closing and reopening the sheet re-runs it; the fix adds a recheck branch.
  - `[low]` `[reject]` a fetch started after leaving re-creates the wait — same as the blind-hunter row above.
  - `[false]` `[reject]` `open(A)` queued behind `open(B)` sends no leaving for B — B's sync exists only after B's switch, and A's turn follows at once, so B has no network call to cancel.
  - `[medium]` `[patch]` a mutation overtakes an earlier queued push while a poll runs — same root and patch as the order row above.
  - `[maybe-false]` `[reject]` the poll's open and a session start-up may run the secure-config fix-up concurrently — only when the workspace moved after open; if true low.
  - `[low]` `[reject]` the root read's fix-up warnings are dropped — the app never reads poll warnings and the handle ran the fix-up at open (Implementation Notes).
  - `[false]` `[reject]` an ok root envelope without a `WorkspaceRoot` payload — `zanshin_workspace_root` always writes that payload on ok.
- findings (verification-gap):
  - `[medium]` `[patch]` the refused-poll test probes with `status()`, which never waits for a poll — patched: the probe is a second `remoteChanges('origin')` within 5 s.
- findings (intent-alignment):
  - `[false]` `[reject]` criterion 1 is witnessed on the worker, not the cards/inspector — those reads are `HandleScopedCommand`s under the same scheduler rule; the witness rule puts "what jj reads" on the real worker.
  - `[low]` `[reject]` no test of a push behind a poll — `GitPushCommand` takes the same `_isNetwork` predicate as the fetch the test covers.
  - `[maybe-false]` `[reject]` mutations go on during a poll though the boundary says "only reads stop waiting" — the ticket's note asks for "a lane or a handle of its own"; on the worker a jj read also snapshots, so reads and mutations are not two classes there; the poll touches no session, so a mutation beside it is safe. Recorded as a reading taken in `## Auto Run Result`.
  - `[medium]` `[patch]` the handle closes before the poll ended — patched: a `CloseRepoCommand` waits for a running poll; witnesses (a) and "a close during a poll waits for it" red without it.
  - `[low]` `[patch]` a fetch queued behind the poll answered `ffi.invalid_handle` after the close, not `jj.cancelled` — fixed by the same close patch; test (a) checks `jj.cancelled`.
  - `[low]` `[reject]` the home-page witness cannot show close-after-end — that order is the worker's and is witnessed there.
  - `[low]` `[reject]` the activation path and the poll variant of criterion 2 have no app test — activation calls `session.refresh()`, which the witness calls; a held poll no longer holds a read.
  - `[false]` `[reject]` criterion 4 not done — duplicate of the deferred row above.
  - `[false]` `[reject]` successful-poll equality unverified, failure codes changed — the Rust round-trip test checks the full diff through the new path; the boundary names only a successful poll.
  - `[false]` `[reject]` C ABI changed without a concurrency test — the ABI change is regenerated and committed; concurrency is the open-vs-mutation row above.

### 2026-12-02 — Review pass (follow-up)
- verdicts: 35 findings — high 0, medium 1, low 24, false 9, maybe-false 1
- note: the dispatch asked this pass to read the Witnesses entries against their tests; those rows come last (witness-check). Every existing entry was found able to fail on its change (each asserts the outcome the change brings, and the sync-model test fails at the sheet push when only `_push?.cancelRunning()` is dropped); the gaps are rows W1–W3.
- findings (blind-hunter):
  - `[false]` `[reject]` a gone folder answers `jj.jj_lib_error`, not the documented `jj.path_not_found` / `jj.repo_not_found` — carried: `RepoHandle.remoteChanges` documents both; `ffi-abi.md` and `rust-error-codes.md` document the FFI call, whose open does answer them (now pinned by both Rust tests).
  - `[low]` `[reject]` the root is read again on every poll — carried: a few ms per 5–15 min; caching adds per-handle state.
  - `[low]` `[reject]` each poll opens the repository once per remote — carried: one open per remote per interval.
  - `[maybe-false]` `[reject]` the poll's open may write to disk beside the handle's mutations — carried: jj's on-disk model takes concurrent processes; a fix-up runs only after the workspace moved; if true low.
  - `[low]` `[reject]` remote, ref and colocation mutations run during a poll and can leave a stale badge — a rename or remove mid-poll yields one badge keyed by the old name until the next poll; rare, and holding them back needs a per-command list; the open question to Ralph in `deferred:` covers mutations beside a poll.
  - `[low]` `[reject]` leaving does not stop a fetch or push started before the switch's turn — carried (first pass).
  - `[low]` `[reject]` a refused switch still cancels the user's push or fetch — carried: decided before the queue (Ralph, 2026-12-02).
  - `[low]` `[patch]` `jj.not_a_git_repo` doc of `zanshin_git_remote_changes` still says "the open workspace" — patched in `remotes.rs` ("the workspace at `workspace_root`"); header and bindings regenerated with `cargo make codegen`.
  - `[low]` `[patch]` no Rust test pins `jj.path_not_found` for a missing root, nor the open's warnings first — patched: `remote_changes_on_a_missing_root_returns_jj_path_not_found` (red seen, Witnesses); the warning order stays untested (a fix-up warning needs a moved workspace's secure config, and no caller reads poll warnings).
  - `[low]` `[reject]` a null or non-UTF-8 argument is no longer logged at debug — the refusal reaches the caller with its code and Dart logs it; a pre-parse log line would only duplicate that.
- findings (edge-case-hunter):
  - `[false]` `[reject]` `open(A)` queued after `open(B)` skips leaving — carried: B's sync exists only after B's switch, and A's turn follows at once.
  - `[low]` `[reject]` a refused or failed switch shows Cancelled toasts — carried: decided before the queue; the toast offers Retry.
  - `[low]` `[reject]` `cancelRunning` cancels a live sheet's dry runs, which then show a cancelled plan — carried (first pass): closing and reopening the sheet re-runs them.
  - `[false]` `[reject]` the cancelled fetch's `sheet.replan()` holds the handle again before the switch — the worker sends the fetch's reply and then, in the same `whenComplete` chain, `_drain` dispatches the queued read before any later message (the replan's dry run) is handled; the switch's dispose then cancels that dry run.
  - `[low]` `[reject]` a fetch or `pushNow` started after leaving holds the handle again — carried (first pass).
  - `[low]` `[reject]` the root read's fix-up warnings are dropped — carried: the handle ran that fix-up at open; no caller reads poll warnings.
  - `[low]` `[defer]` a poll cancelled while queued whose root read refuses leaves its id in `_cancelledWhileQueued` — real, one int per occurrence; the same leak follows every `_lookUp` refusal of a queued-cancelled fetch, push or fix (pre-existing), so it is deferred as one scheduler issue.
  - `[low]` `[reject]` colocation and remote-config mutations run during a poll — same as the blind-hunter row on mutations.
  - `[false]` `[reject]` the close waits for the poll, unlike the plan's matrix row — carried: the first pass patched this to the ticket's criterion 2 and recorded the matrix row as superseded.
  - `[low]` `[reject]` the doc promises fix-up warnings on the poll that never arrive — the doc speaks of the poll's own open, whose warnings do come first; that the handle's earlier start-up leaves none is the carried warnings row.
  - `[false]` `[reject]` "the open project" means `_path` at call time — carried with the `open(A)`/`open(B)` row.
- findings (verification-gap):
  - `[medium]` `[patch]` the clone's `leaving` is not pinned to its switch (moving `_leave()` above the network part kept the test green) — patched: the leaving test holds the clone at `cloneGate` (count unchanged), releases it (+1), then a cancelled clone (count unchanged); red seen with `_leave()` moved up (Witnesses).
  - `[low]` `[patch]` the close comments in `ProjectSession._open` and `SyncModel.dispose` dropped "poll" though the close now waits for a poll — patched: both say "fetch, poll or push" again.
  - `[low]` `[reject]` `SyncModel.poll` checks only `_disposed` between remotes, so after leaving it may start the next remote's poll — a poll no longer holds reads, and the close it holds is not awaited; dispose follows the switch and cancels it.
- findings (intent-alignment):
  - `[false]` `[reject]` close during a poll waits, against the Approach and matrix — carried: criterion 2 governs (first pass).
  - `[false]` `[reject]` folder gone answers `jj.jj_lib_error` at the worker — carried: both paths documented in `RepoHandle.remoteChanges`; the open's codes are pinned at the FFI.
  - `[low]` `[reject]` criterion 2's poll variant and the close-after-end have no session-level witness — carried: a poll holds no read now; close order is the worker's, witnessed there.
  - `[low]` `[reject]` no new test of a poll behind a fetch or a fix behind a poll — carried: the same `_busy` / `_isNetwork` predicate the fetch test covers.
  - `[low]` `[reject]` the open's warnings first has no test — same as the blind-hunter warning-order part.
  - `[false]` `[reject]` `rust-error-codes.md`'s `ffi.invalid_handle` row never named the poll; `RepoHandle.remoteChanges` still lists `ffi.invalid_handle` — that code still comes from the worker's handle lookup, so the Dart doc is right; the FFI's removal shows in `ffi-abi.md`.
  - `[false]` `[reject]` arrival-order queuing is an addition the intent did not ask for — carried: the first pass patched it to keep a read from overtaking a fetch that waits for a poll.
  - `[low]` `[reject]` leaving fires when the call then leaves nothing — carried: decided before the queue.
- findings (witness-check):
  - `[low]` `[patch]` W1: the root-read refusal reply (`_gitRemoteChanges` on `ZanshinFfiException`) changed behaviour with no Witnesses entry — red run done (decode without the catch: `internal.dispatch_error`), entry added.
  - `[low]` `[patch]` W2: the poll by root answers an open failure (`jj.repo_not_found`, `jj.path_not_found`) with no Witnesses entry — red run done (open error mapped to a backend error: `left: Some("jj.jj_lib_error")`), entry added.
  - `[low]` `[patch]` W3: the clone's leaving placement had a listed test that could not fail on it — grouped with the verification-gap clone row; patched there.

## Design Notes

- Why a repository of its own: the poll's helper isolate would otherwise use the handle's `RepoSession` while the worker runs reads on it — a data race. Opening at the root is what a CLI `jj git fetch`-style process does; `remote_changes` already re-reads the config first, so the result equals the handle's.
- The root is read on the worker before the helper starts: at that moment no helper holds the session (a poll queues behind fetch/push/fix), so the read is single-threaded.
- Leaving fires before the queue on purpose (Ralph, 2026-12-02): a switch that `mayLeave` then refuses has still cancelled the old project's network calls; its fetch shows the "Cancelled" toast with Retry.
- Scheduler sketch:

```dart
bool _waits(WorkerCommand c) => switch (c) {
  HandleScopedCommand(:final handleId) => _busy.contains(handleId) || (_polling.contains(handleId) && _isNetwork(c)),
  _ => false,
};
```

## Verification

**Commands:**
- `cargo test -p zanshin-ffi --test it remote_changes_ffi::` -- passes
- `cargo test -p zanshin-ffi --lib remotes` -- passes
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` and `cargo fmt --all --check` -- clean
- `cargo make codegen` -- header and bindings regenerated, committed
- `cargo make --allow-private test-core` or `dart test test/worker/network_operation_test.dart test/worker/remote_changes_test.dart test/ffi/remotes_test.dart` in `packages/zanshin_core` (env as `Makefile.toml` pins it) -- passes
- `flutter test test/features/home/home_page_test.dart test/features/projects/project_session_test.dart test/features/sync/` in `app/` -- passes
- `cargo make --allow-private test-core-analyze`, `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed` on touched packages -- clean

**Witnesses:** (filled during implementation: test name and the failure seen)

- `network_operation_test.dart` "a running poll lets reads through and holds the network calls and the close"
  (criterion 1, real worker, remote `upstream`): before the story's change `TimeoutException after 0:00:05.000000:
  Future not completed` at `repo.status().timeout(answers)`; against the first implementation (close not held, no
  arrival order) `Expected: empty Actual: ['close']` at the "fetch and close wait for the poll" check.
- `network_operation_test.dart` "a close during a poll waits for it: the handle closes once the poll ended": without
  the close rule `Expected: empty Actual: ['close']` at the "close waits for the poll" check.
- `network_operation_test.dart` "a read that arrives after a fetch waiting for a poll runs after that fetch" (arrival
  order): without `accept`'s queue check `Expected: empty Actual: ['status']`.
- `home_page_test.dart` "a switch and a close with a refresh waiting behind a fetch or a push cancel it before they
  wait" (criterion 2): before the change "settings writes not done after 10005 ms of real time" at
  `settle(tester, () => switched)`; with only the close's signal removed, the same failure at
  `settle(tester, () => closed)` (the push half).
- `project_session_test.dart` "leaving fires as a switch, a creation or a close is asked for, …": with the signal off,
  `Expected: <1> Actual: <0>` after `open('/r/b')`.
- `sync_model_test.dart` "a poll still looking up its remotes starts no remote call" (criterion 3): without the
  `_disposed` check `Expected: not contains a string starting with 'changes' Actual: ['changes origin']`.
- `sync_model_test.dart` "leaving … cancels a running fetch, poll and pushNow, and the sheet's push; the model stays
  usable": without the listener `Expected: true Actual: <false>` at `expect(fetched(), isTrue)`.
- `push_sheet_model_test.dart` "cancelRunning … cancels the running push; the sheet shows it": with an empty
  `cancelRunning` body `TimeoutException after 0:00:30.000000: Test timed out after 30 seconds` (the held push never
  ends).
- Follow-up pass: `project_session_test.dart` "leaving fires …" now holds a clone at `cloneGate`: with `_leave()`
  moved above the clone's network part, `Expected: <4> Actual: <5>` at the held-clone check.
- Follow-up pass: `remote_changes_test.dart` "a poll whose workspace folder is gone answers the refusal of its root
  read": with the root decoded outside the `on ZanshinFfiException` catch, `which has code with value
  'internal.dispatch_error' which is different` (expected `jj.jj_lib_error`).
- Follow-up pass: `remote_changes_ffi.rs` `remote_changes_on_a_folder_that_is_no_repo_returns_jj_repo_not_found` and
  `remote_changes_on_a_missing_root_returns_jj_path_not_found` (new): with the open's error mapped to a backend
  error instead of `map_repo_err(e)`, `left: Some("jj.jj_lib_error") right: Some("jj.repo_not_found")` and
  `right: Some("jj.path_not_found")`. Before the story's change the call took a handle, so neither case existed.

## Auto Run Result

Status: built

**Follow-up review pass (2026-12-02):** 35 findings — high 0, medium 1, low 24, false 9, maybe-false 1. Patched 6
entries (medium 1: the clone's leaving placement now pinned; low 5: the `jj.not_a_git_repo` doc, a Rust
`jj.path_not_found` test, the close comments say "fetch, poll or push" again, two missing Witnesses entries with
their red runs). Deferred 1 (low: queued-cancelled ids leak in `_cancelledWhileQueued` when a call never reaches
`run`, pre-existing). Rejected 28 with reasons in the Review Triage Log (most carried from the first pass).
Follow-up review recommended: false (no high patched on a follow-up pass).
Files changed in this pass: `crates/zanshin-ffi/src/remotes.rs` (doc), `crates/zanshin-ffi/include/zanshin_ffi.h`
and `packages/zanshin_core/lib/src/ffi/bindings.dart` (regenerated), `crates/zanshin-ffi/tests/it/remote_changes_ffi.rs`
(path-not-found test), `app/lib/src/features/projects/project_session.dart` and
`app/lib/src/features/sync/sync_model.dart` (comments), `app/test/features/projects/project_session_test.dart`
(clone leaving).
Verification in this pass (targeted, per the run's gate rule):
- `cargo test -p zanshin-ffi --test it remote_changes_ffi::` — 7 passed; `cargo test -p zanshin-ffi --lib remotes` — 6 passed.
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` — clean.
- `cargo make codegen` — header and bindings regenerated (doc line), committed.
- `packages/zanshin_core`: `dart test test/worker/network_operation_test.dart test/worker/remote_changes_test.dart test/ffi/remotes_test.dart` with the `Makefile.toml` env — 34 passed.
- `app`: `flutter test test/features/home/home_page_test.dart test/features/projects/project_session_test.dart test/features/sync/` — 251 passed (1 skipped).
- `cargo make --allow-private test-dart-analyze` and `test-core-analyze` — 0 findings; `dart format --set-exit-if-changed` — clean in `app` and `packages/zanshin_core`.
- Red runs for the three new Witnesses entries, each reverted after.

(First pass below.)

**Reproduced:** criteria 1–3 reproduced in tests before the change (Witnesses above): a read on a handle with a held
poll timed out on the real worker; a switch with a refresh queued behind a held fetch never returned; a poll disposed
while it read its remotes still started `changes origin`. Criterion 4 (running app) not run; see `deferred:`.

**Change:**
- The remote-change poll (`zanshin_git_remote_changes`) takes the workspace root, not a handle, and opens a
  repository of its own; the worker reads the root first and holds only the handle's network calls and its close
  while the poll runs. Reads and mutations go on (a reading taken; question for Ralph in `deferred:`). Arrival order
  on a handle is kept.
- `ProjectSession.leaving` fires before an open of another project, a creation, a clone's switch or a close waits its
  turn; `SyncModel` cancels its fetch, polls and pushes and the sheet's on it. `SyncModel.poll` starts no remote call
  once disposed.

**Files:**
- `crates/zanshin-ffi/src/remotes.rs`, `repo.rs`, `tests/it/remote_changes_ffi.rs` — poll by root on its own repository.
- `crates/zanshin-ffi/include/zanshin_ffi.h`, `packages/zanshin_core/lib/src/ffi/bindings.dart` — regenerated.
- `packages/zanshin_core/lib/src/ffi/remote.dart` — the adapter takes the root.
- `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` — root read, poll lane, close waits, arrival order.
- `packages/zanshin_core/lib/src/worker/repo_handle.dart`, `worker_command.dart` — docs.
- `packages/zanshin_core/test/worker/network_operation_test.dart`, `remote_changes_test.dart` — real-worker witnesses.
- `app/lib/src/features/projects/project_session.dart` — `leaving`.
- `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart`, `app/lib/src/features/home/project_scope.dart` — cancel on leaving; disposed check in `poll`.
- `app/test/helpers/fake_remote_sync.dart`, `fake_projects.dart` — stand-ins: a read waits behind a fetch or push, not a poll; `fetchRemotes` gate.
- `app/test/features/home/home_page_test.dart`, `projects/project_session_test.dart`, `sync/sync_model_test.dart`, `sync/push_sheet_model_test.dart` — witnesses.
- `docs/ffi-abi.md`, `docs/rust-error-codes.md`, `_bmad-output/project-context.md` — the poll's contract and codes.

**Review:** 33 findings — patched 8 rows in 6 entries (medium: close waits for the poll, arrival order, refused-poll
probe; low: error-code rows, debug line, `cancelRunning` red run); deferred 1 (criterion 4, already listed); 24
rejected with their reasons in the Review Triage Log. The plan's matrix row "Close during poll: close answers at
once" is superseded by the ticket's criterion 2 (the handle closes once the poll ended).

**Follow-up review recommended (first pass):** true — three medium entries were patched; the scheduler's close and
arrival-order rules after the patch got no independent review pass. The follow-up pass above reviewed them.

**Verification (targeted; the full gate runs at the end of the story loop):**
- `cargo test -p zanshin-ffi --test it remote_changes_ffi::` — 6 passed; `cargo test -p zanshin-ffi --lib remotes` — 6 passed.
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` — clean.
- `cargo make codegen` — regenerated, stable on a second run.
- `packages/zanshin_core`: `dart test test/worker/network_operation_test.dart test/worker/remote_changes_test.dart test/ffi/remotes_test.dart` with the `Makefile.toml` env — 34 passed (the implementer also ran all of `test/worker/` plus `test/ffi/remotes_test.dart`, 446 passed, before the review patches).
- `app`: `flutter test test/features/home/home_page_test.dart test/features/projects/project_session_test.dart test/features/sync/` — 251 passed (the implementer ran the full `flutter test`, 3062 passed, before the review patches).
- `cargo make --allow-private test-core-analyze` / `test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed` — clean in both packages.

**Residual risks:**
- Criterion 4 and the rerun of 14.3's running-app check are open (`deferred:`).
- A failed creation or a refused switch still cancels the open project's network calls (decided before the queue).
- Root-read fix-up warnings are not forwarded to the poll's reply (the app does not read them).
