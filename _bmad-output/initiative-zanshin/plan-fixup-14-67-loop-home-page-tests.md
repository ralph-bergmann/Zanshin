---
title: 'Fix-up: home page tests that fetch before the remotes are read, after the 14.62 to 14.67 story loop'
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: '01e82af6b14b04273de6d180ddc1bf3ff457b46b'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      A failed test in home_page_test.dart also makes the next test fail, with "A ActiveGraph was used after being disposed".
    evidence: |-
      pumpHome disposes the ActiveGraph in a teardown. A failed test leaves its widget tree mounted, and the next test's first pumpWidget unmounts it, so ProjectGraphHostViewModel._drop reads the disposed ActiveGraph. Two of the five failures of this fix-up (1d and 1e) were only that; both pass alone. Unmounting the tree in a teardown that runs before the dispose would fix it. Only tests are affected.
    location: >-
      app/test/features/home/home_page_test.dart:136
    severity: low
    resolved: >-
      2026-12-08 — handed on: noted on Story 14.22 (Ralph).
  - summary: >-
      The helper settle in home_page_test.dart reports "settings writes not done" whatever it waited for.
    evidence: |-
      Tests also use settle to wait for a running fetch, a switch or a widget. When a fetch did not start, the message pointed at file writes. A neutral message, or one that names the condition, would fix it.
    location: >-
      app/test/features/home/home_page_test.dart:158
    severity: low
    resolved: >-
      2026-12-08 — handed on: noted on Story 14.22 (Ralph).
---

<intent-contract>

## Intent

**Problem:** The final `cargo make test` of the story loop 14.62 to 14.67 fails at `test-flutter` with five tests of `app/test/features/home/home_page_test.dart`. The app behaves correctly; three tests are out of date, and the other two fail only because a failed test runs before them.

- (1a) "a switch and a close during a fetch that never ends return at once and cancel the fetch", (1b) "a switch and a close with a refresh waiting behind a fetch or a push cancel it before they wait" and (1c) "a switch from the capsule menu with the inspector open throws nothing, also after the window closes (a fetch running)" call `fetch()` before the sync has read the project's remotes. The app then starts no fetch, as it must: the Fetch button and the menu item are disabled until then.
- (1d) the same test as 1c with "(no fetch)" and (1e) "closing the project with the inspector open throws nothing; the inspector goes with the graph" pass when they run alone. The failed test before each leaves its widget tree behind, and the next test unmounts it after the `ActiveGraph` was disposed.

**Approach:** Change these tests only. They must wait until the project's remotes are read before they fetch, and expect the check of the remotes that opening a project now runs. They must still demand that a switch and a close return at once and cancel the running fetch or push, and that nothing is used after it was disposed. Do not change production code, lower `coverage-baseline.txt` or add an `exclude_prefix`. Finish with a green `cargo make test`.

</intent-contract>

## Implementation Notes

Oneshot: about 30 lines in one test file, and later a few in a second one (the sixth failure below).

Cause, verified before any change:

- The five tests fail with `app` at `f234afba` (Story 14.65), run here. The loop's report says that they pass at `514b8985`, the commit before it. So the story's commit broke them, not its follow-up review `5592412e`.
- `f234afba` made `SyncModel` take jj's three answers about the remotes at once. Before, the default fetch remotes counted as soon as the first answer came. That is the story's intent and stays.
- The three tests open the project inside `tester.runAsync`, so the reads go on in the real zone, and `tester.pump()` does not run that zone's microtasks. One answer arrived before `runAsync` returned, three do not. A temporary probe in test 1a showed `canFetch` false after the test's two pumps and after two more, and true after an empty `runAsync`.
- With the remotes read, the fetch starts and the call log begins with `changes origin`, the check that opening a project runs since Story 14.67.
- The tests of the group "the bell" in the same file open the project with the helper `go`, in the fake zone, where a pump runs everything. They were never red.

Fix of the five tests, in `app/test/features/home/home_page_test.dart`:

- `go` moved out of the group "the bell", and the tests of 1a, 1b, 1c and 1d open their projects with it. The lists of expected calls hold the `changes origin` of each opening and stay complete lists.
- 1d needed no fix of its own and shares its body with 1c. 1e is unchanged.
- The tests still demand the cancel. Without `SyncModel`'s listener on leaving, 1b fails: the switch does not return. Without the cancel of the running calls, 1a fails too: expected `cancel fetch`, actual log `changes origin`, `fetch`. Both changes were taken back.

A sixth failure, found by the first gate run of this fix-up: `coverage`, `packages/zanshin_core/test/worker/change_id_look_test.dart`, "a divergent parent", expected `(2, 1)`, actual `(3, 1)`.

- The task is a green gate with each failure fixed at its cause, so this run fixes it too. The change is in the test only, as for the others.
- It is the chance failure that the plan `plan-fixup-14-60-loop-change-id-prefix.md` deferred, and older than this loop. The app is right. The test adds a change with a random id, and an id that starts like the parent's makes the parent's unique prefix longer.
- Verified before the change with a temporary test over 3000 new changes. 2989 shared at most one letter with the parent, whose prefix was 2. 10 shared two letters (prefix 3) and one shared three (prefix 4). In those 11 cases the topology gave the same prefix as the reply.
- The test now reads the topology again after the new change and expects that prefix, as the other tests of the file do, and still `/1`.
- Story 14.22 has a note about this test, which is now done. This run writes no ticket file.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 18 findings — high 0, medium 0, low 11, false 7, maybe-false 0; verification-gap reported none
- findings:
  - `[false]` `[reject]` blind-hunter: `go` does not wait for the remotes to be read — the stand-in's reads have no timer and no file access, and a pump runs every microtask of the fake zone. A fetch that does not start still fails the test.
  - `[false]` `[reject]` blind-hunter: the second fetch of 1a and the log after the switch are unchecked — the same: the pump in `settle` that ends the switch also runs the new sync's reads and its check. The exact log proves the check ran, which needs the remotes read.
  - `[low]` `[defer]` blind-hunter: `settle` always says "settings writes not done", also when it waits for a fetch — true and older than this run; recorded in `deferred`.
  - `[low]` `[defer]` blind-hunter: a failed test of the file still makes the next one fail — true (that was 1d and 1e) and older than this run; recorded in `deferred`.
  - `[low]` `[reject]` blind-hunter: 1c does not check that the fetch was cancelled — its name claims only that nothing throws; 1a and 1b check the cancel.
  - `[low]` `[reject]` blind-hunter: no page test switches while the opening's check still runs — the task allows only what a failure needs, and the group "leaving" in `sync_model_test.dart` covers the cancel of a running check.
  - `[low]` `[reject]` blind-hunter: the full call lists depend on the background check — the tests demanded full lists before, and a shorter one would check less.
  - `[low]` `[patch]` blind-hunter: the comment of `go` is hard to follow and does not say when to use it — rewritten: a test that fetches must open the project with it.
  - `[false]` `[reject]` blind-hunter: "a divergent parent" has no independent prefix length, so a wrong one in both replies would pass — the first test of the file pins the topology's value for this commit to `(2, 1)`.
  - `[low]` `[reject]` blind-hunter: the longer prefix is covered only by chance — true, as before; `newChange` takes no change id, so a fixed case needs a new fixture. The temporary test met the case 11 times.
  - `[false]` `[reject]` blind-hunter: `divergent.last` is read again after the list was rebuilt — the list is sorted by the offset, which a new child does not change, and the check of `parentCommitIds` would fail otherwise.
  - `[low]` `[patch]` blind-hunter: the offset is checked twice and the reason is a bare id — now one check of the pair, and the reason names the new change.
  - `[low]` `[reject]` edge-case-hunter: the Intent does not name the sixth test — a finding about this plan, not about the code; Implementation Notes and the result name it.
  - `[low]` `[reject]` intent-alignment: the sixth failure is not among the five listed — it made this run's gate red, and the task is a green gate with each failure fixed at its cause.
  - `[false]` `[reject]` intent-alignment: the teardown order that lets a failure spread is unchanged — no divergence from the intent, which asks for the failures' cause; the harm is the deferred finding above.
  - `[false]` `[reject]` intent-alignment: a switch while a fetch waits behind the opening's check is not exercised — no divergence: the intent gives the queue as background, and `sync_model_test.dart` covers the cancel of both calls.
  - `[low]` `[reject]` intent-alignment: no changed test asserts that Fetch is disabled before the remotes are read — the app did not change there, so no failure needs it.
  - `[false]` `[reject]` intent-alignment: the plan has no `## Auto Run Result` and no green gate — both are written after the review.

## Verification

**Commands:**
- `cargo make test-app test/features/home/home_page_test.dart` -- expected: all 61 tests pass.
- The same file with `SyncModel._cancelRunning` emptied for a moment -- expected: 1a and 1b fail, so they still demand the cancel.
- `cargo make test` -- expected: green.

## Auto Run Result

Status: built

The app behaves correctly. Only tests were out of date, and only tests changed.

Failures:
1. `test-flutter`, `app/test/features/home/home_page_test.dart`:
   - a. "a switch and a close during a fetch that never ends return at once and cancel the fetch": fixed (04413174f32f8fd4984c7a751171277ea417d0dd). The test fetched before the remotes were read, so no fetch started. It now opens the project with `go`, and its call lists hold the check that each opening runs.
   - b. "a switch and a close with a refresh waiting behind a fetch or a push cancel it before they wait": fixed (04413174f32f8fd4984c7a751171277ea417d0dd), same cause and fix.
   - c. "a switch from the capsule menu with the inspector open throws nothing, also after the window closes (a fetch running)": fixed (04413174f32f8fd4984c7a751171277ea417d0dd), same cause; it opens its projects with `go`.
   - d. the same test with "(no fetch)": green since b is fixed (04413174f32f8fd4984c7a751171277ea417d0dd). It passed alone before any change; the failed test before it left its widget tree behind.
   - e. "closing the project with the inspector open throws nothing; the inspector goes with the graph": green since c is fixed (04413174f32f8fd4984c7a751171277ea417d0dd). It also passed alone before any change. The test is unchanged.
2. `coverage`, `packages/zanshin_core/test/worker/change_id_look_test.dart`, "a divergent parent", found by this run's first gate: fixed (1aa9d42ab788e571a1e653c70502bedb96cec889). It failed by chance, in about 1 run of 256, and is older than the loop. The test now expects the prefix that the topology gives after the new change.

Files changed:
- `app/test/features/home/home_page_test.dart`: the helper `go` is shared by the whole file, four tests open their projects with it, and two tests expect the check of the remotes.
- `packages/zanshin_core/test/worker/change_id_look_test.dart`: "a divergent parent" reads the expected prefix length from the topology.

Review: 18 findings, 11 low and 7 false.
- Patched: 2 low. The comment of `go` says when to use it, and "a divergent parent" has one check with a clear reason.
- Deferred: 2 low, see `deferred` in the frontmatter.
- Rejected: 14, each with its reason in the Review Triage Log.

Follow-up review recommended: false (patched: 0 high, 0 medium, 2 low).

Verification:
- Cause and counter-checks: see Implementation Notes. Without the app's cancel, 1a and 1b fail.
- `cargo make test`, first run: red after 655 s, with failure 2 only. All 4005 tests of `app` passed.
- `cargo make test` with both fixes: exit 0, 1428 s.
- `cargo make test` after the review patches, on the committed code: exit 0, 1341 s, "coverage-check: OK — coverage held at 99.64% (40898/41045 lines)". `coverage-baseline.txt` did not change.

Residual risks: none known for the gate. The note on Story 14.22 about "a divergent parent" is done and can be removed; this run writes no ticket file.
