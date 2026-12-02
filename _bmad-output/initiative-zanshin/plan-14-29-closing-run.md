---
title: 'Story 14.29 closing run: a queued network call cancelled and then refused leaves no cancel behind'
type: bugfix
ticket: ''
created: '2026-12-02'
status: built
baseline_revision: '7e83a5abae6b90bbe4567e0e0ee7d46605df8168'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** One item Story 14.29 (the remote poll no longer holds its project) deferred. `_NetworkScheduler.cancel` records a queued network call's id in `_cancelledWhileQueued`, and only `run` removes it. A queued call whose handler answers without calling `run` (a `_lookUp` refusal of a fetch, push, fix or poll, or the poll's refused root read) leaves its id in the set for the worker's lifetime; a later call that carried the same id would start cancelled.

**Approach:** Every queued command leaves its queue only through `_drain`, and every network handler calls `run` synchronously inside `_dispatch` when it calls it at all. So `_drain` drops the command's id from `_cancelledWhileQueued` right after dispatching it: a call that reached `run` already consumed the entry, one that answered without `run` loses it there. One line, one place, both refusal paths.

</intent-contract>

## Tasks & Acceptance

- [x] `packages/zanshin_core/test/worker/network_operation_test.dart` -- add a witness: a fetch queued behind a running fetch and a close of its handle is cancelled, then refused (`ffi.invalid_handle`, its handle is gone); a remote-change poll on another repo sent with the same command id (through the public `ZanshinWorker.send`) must not refuse with `jj.cancelled`. Ids are never reused in production; reusing one is the only way the stale entry shows outside the worker isolate.
- [x] `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` -- `_NetworkScheduler._drain`: after `_dispatch(command)`, `_cancelledWhileQueued.remove(command.commandId)`; adjust the `_cancelledWhileQueued` doc so the lifetime is stated.

**Acceptance Criteria:**
- Given a fetch queued behind another fetch and a close of its handle, when it is cancelled and later refused for its unknown handle, then a later network call carrying its command id starts with an uncancelled token.
- Given a queued call that is cancelled and then runs, when it starts, then it still starts cancelled (the existing tests `a fetch queued behind another and cancelled starts cancelled` and the poll's twin stay green).

## Implementation Notes

Oneshot: a one-line fix in the scheduler plus one worker-level witness test.

- Item 1 verified real: `_NetworkScheduler.cancel` adds the id only while the call waits in `_waiting`; the four network handlers (`_gitFetch`, `_gitRemoteChanges`, `_gitPush`, `_fix`) call `run` synchronously inside `_dispatch` or answer without it (`_lookUp` refusal; the poll's root-read refusal). So dropping the id in `_drain` right after `_dispatch` frees exactly the entries `run` never consumed; a call that started already removed its own.
- Files: `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` (`_drain`, doc on `_cancelledWhileQueued`), `packages/zanshin_core/test/worker/network_operation_test.dart` (witness).
- The witness reuses a command id through the public `ZanshinWorker.send` / `sendRaw`: production callers never reuse ids, so a stale entry has no other effect visible outside the worker isolate. The witness takes the `_lookUp` path; the root-read path leaves through the same line.
- The test was written and run red first; the plan file was written before the code, its status moved to `in-progress` only after.

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 12 findings — high 0, medium 0, low 8, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` blind-hunter: the class and `cancel()` docs describe only a queued cancel that starts the call — fixed: `cancel()` doc now says the remembered cancel is forgotten if the call answers without starting.
  - `[low]` `[patch]` blind-hunter: the `_cancelledWhileQueued` doc says "network calls" and blurs who removes an entry — fixed: the doc now names command ids, `run` taking an entry and `_drain` dropping one.
  - `[low]` `[patch]` blind-hunter: the probe's catch-all accepts any failure code, so a probe refused before `run` would pass vacuously — fixed: the probe must decode or fail with exactly `jj.network_error` / `Failed to wait for the git process` (the reaping failure `remote_changes_test.dart` accepts); re-witnessed red without the fix.
  - `[low]` `[patch]` blind-hunter: the probe's inline comment reads ambiguously — fixed with the previous row: the comment now says the reaping failure is the only one a poll that ran git may have.
  - `[low]` `[reject]` blind-hunter: the root-read refusal path has no test of its own — it leaves the queue through the same `_drain` line the witness drives; forcing `zanshinWorkspaceRoot` to fail on a live handle needs a fixture the item is not worth.
  - `[false]` `[reject]` blind-hunter: nothing shows the fetch was queued when the cancel landed — the `ffi.invalid_handle` assertion shows it: an unqueued fetch would have run on the live handle before the close.
  - `[low]` `[reject]` blind-hunter: the raw `send` leaves a `_NetworkHandleAnnouncement` entry in main's `_announcedHandles` — test-only and gone with the worker in `tearDown`; no production caller sends raw network commands.
  - `[false]` `[reject]` blind-hunter: the test name and comment do not say the id reuse is only a probe — the comment states that ids are never reused and that reuse is the only way to see the stale cancel.
  - `[false]` `[reject]` intent-alignment: the test observes a reply to a reused id rather than the set's contents — the set is private to the worker isolate; a call starting cancelled is the stale entry's only effect, and the test reads it at the worker's public boundary.
  - `[low]` `[reject]` intent-alignment: the poll's root-read refusal, the path new with Story 14.29, has no witness — same as the blind-hunter row above.
  - `[low]` `[patch]` intent-alignment: the assertion only rules out `jj.cancelled` — same root cause and fix as the blind-hunter catch-all row.
  - `[false]` `[reject]` intent-alignment: the plan has no `## Auto Run Result` and nothing is committed — both are Finalize steps, done after this pass.
- edge-case-hunter and verification-gap reported no findings.

## Verification

**Commands:**
- `cargo make --allow-private` env-equivalent run of `flutter test test/worker/network_operation_test.dart` in `packages/zanshin_core` (needs `XDG_CONFIG_HOME` / `JJ_CONFIG` pinned as `Makefile.toml` does) -- expected: all pass, the new witness red without the fix
- `cargo make --allow-private test-core-analyze` -- expected: no findings
- `dart format --set-exit-if-changed packages/zanshin_core` -- expected: no changes

**Verification notes:**
- `dart test test/worker/network_operation_test.dart -N "leaves no cancel behind"` (in `packages/zanshin_core`, with the `test-core` env from `Makefile.toml`), before the fix -- failed as intended (`Expected: not 'jj.cancelled'  Actual: 'jj.cancelled'`, network_operation_test.dart:264).
- `dart test test/worker/network_operation_test.dart test/worker/remote_changes_test.dart test/worker/metaedit_duplicate_fix_test.dart` (same env), after the fix -- `+29: All tests passed!`
- `cargo make --allow-private test-core-analyze` -- `dart analyze: 0 findings.`
- `dart format --set-exit-if-changed --output=none packages/zanshin_core` -- first run flagged the new test's layout; after `dart format` of that file, 0 changed, exit 0.
- After the review patches (tightened probe, docs): the fix taken back for one run of the witness -- red (`Expected: (jj.network_error, Failed to wait for the git process)  Actual: (jj.cancelled, Cancelled)`, network_operation_test.dart:265); fix restored, the three suites again `+29: All tests passed!`, analyze 0 findings, format 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle needed. Full gate not run (gate rule of this run).

**Witnesses:**
- `a queued fetch cancelled and then refused leaves no cancel behind for its command id` (`packages/zanshin_core/test/worker/network_operation_test.dart`) -- without the fix: first `Expected: not 'jj.cancelled'  Actual: 'jj.cancelled'`; in its final form `Expected: (jj.network_error, Failed to wait for the git process)  Actual: (jj.cancelled, Cancelled)`.

## Auto Run Result

Status: built

**Items:**
1. Fixed (bcb1e206e08b44abecd9ad1395e536662bf188d6). Real: a queued network call that was cancelled and then answered without starting (handle lookup refused, or the poll's root read refused) kept its id in `_cancelledWhileQueued`. `_drain`, the only way out of a handle's queue, now drops the id right after dispatching the call; a call that starts still takes its cancel in `run` first, because every network handler calls `run` synchronously.

**Files changed:**
- `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` -- `_NetworkScheduler._drain` drops the cancel of a call that left the queue; docs of `_cancelledWhileQueued` and `cancel()` state the entry's lifetime.
- `packages/zanshin_core/test/worker/network_operation_test.dart` -- witness: a fetch queued behind a fetch and a close, cancelled, refused for its gone handle; a poll reusing its id on another repo must reach git.

**Review:** 12 findings (4 lenses). 5 patched (all low: two doc wordings, the probe's catch-all assertion with its comment, the intent auditor's twin of it); 7 rejected (4 false; 3 low: no own test for the root-read path, a test-only `_announcedHandles` entry, the auditor's twin of the root-read row), reasons in the triage log. Nothing deferred.

**Follow-up review recommended:** false (patched: 0 high, 0 medium, 5 low).

**Verification:** see Verification notes above -- witness red without the fix, three worker suites green, analyze 0 findings, format clean. Full gate not run (gate rule of this run).

**Residual risks:** the witness drives a slow git and a close behind it; timing on a loaded machine is not tested beyond the runs above.
