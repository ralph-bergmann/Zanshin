---
title: 'Story 14.24 closing run: commit prefixes in the recorded layout, the fake read refusal, reads after dispose'
type: bugfix
ticket: ''
created: '2026-12-03'
status: built
baseline_revision: 'd85fd9db37cd4eee93219e9609d2f03ef643acfc'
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
deferred:
  - summary: >-
      Product code that calls a verb through `ProjectRepo.handle` (graph, bookmarks, settings, operation changes,
      project scope) may reach a repository after its close and meet the `StateError` a closed `RepoHandle` throws;
      no caller was traced and no test shows how they take it.
    evidence: |-
      Unverified (intent-alignment lens, review pass 2026-12-03). This run traced only `ProjectSession._read`
      (its `_serial` queue takes the error) and `UndoTimelineModel._read` (catch-all). Settles it: for each
      `repo.handle.*` caller in `app/lib`, a trace or test that shows whether it can run after
      `ProjectSession.closeProject`, a switch or `dispose` closed the handle, and whether an unawaited call would
      surface the `StateError` uncaught.
    location: >-
      app/lib (callers of ProjectRepo.handle)
    severity: medium (unverified)
    resolved: >-
      2026-12-07 — fixed (Story 14.7, commit bc2984e3): a closed handle raises RepoHandleClosedError, and every app
      caller ends quietly on it.
---

<intent-contract>

## Intent

**Problem:** Three items Story 14.24 deferred. (1) `RecordedGraphLayout` has no commit-id prefix lengths, so the recorded real-shapes layout answers commit prefix 0 and a UI test built from it (the peek's commit id) shows nothing. (2) `FakeProjectRepo.read` logs, counts and waits on `readBehind` before it refuses a read after close; the real `RepoHandle` throws its `StateError` before it sends anything. (3) `ProjectSession.refresh` reads `_repo` even after `dispose()` closed it (a refresh queued before dispose, or one a sync's `finally` asks for after it), and `_read` catches only `ZanshinFfiException`, so the `StateError` surfaces uncaught.

**Approach:** (1) Add an optional `commitIdPrefixLengths` to `RecordedGraphLayout` (absent → the base class's 0), record and read it in `recorded_fixture_layout.dart`, re-record `test-fixtures/layouts/real-shapes.json` from the real worker. (2) Move `_throwIfClosed()` to the top of `FakeProjectRepo.read`. (3) A refresh task returns when the session is disposed. `UndoTimelineModel` already catches every error of its read (catch-all after `on ZanshinFfiException`), so that half of item 3 needs no change.

</intent-contract>

## Tasks & Acceptance

- [x] `app/test/features/graph/real_shapes_layout_test.dart` -- witness: the peek built from the recording's plain node shows jj's commit id prefix (`peek-commit`, `max(prefix, 8)` hex).
- [x] `app/lib/src/features/graph/recorded_graph_layout.dart` -- optional `commitIdPrefixLengths`, length-checked, answered by `commitIdPrefixLengthOf`.
- [x] `app/test/helpers/recorded_fixture_layout.dart` -- write and read `commitIdPrefixLength` per node; `test-fixtures/layouts/real-shapes.json` -- re-recorded (`ZANSHIN_RECORD_LAYOUTS=1`).
- [x] `app/lib/src/features/graph/graph_peek.dart` -- the comment that says a recording carries no commit ids names the spec recordings only.
- [x] `app/test/conformance/project_repo_conformance_test.dart` -- witness (FakeProjectRepo group): a read after close neither waits on `readBehind` nor counts nor logs.
- [x] `app/test/helpers/fake_projects.dart` -- `read` refuses first.
- [x] `app/test/features/projects/project_session_test.dart` -- a refresh queued when the session is disposed raises nothing (kept as a guard; see Implementation Notes).
- [x] `app/lib/src/features/projects/project_session.dart` -- dropped, not changed: verification refuted item 3 (Implementation Notes).

**Acceptance Criteria:**
- Given the recorded real-shapes layout, when the peek of its plain node renders, then it shows the commit id's first `max(prefix, 8)` hex digits with jj's prefix from the real worker.
- Given a closed `FakeProjectRepo` with `readBehind` set, when it is read, then it throws `StateError('RepoHandle is already closed')` without calling `readBehind`, counting or logging the read.
- Given an open project, when `refresh()` and then `dispose()` run, then no read reaches the closed repository and no error is uncaught. (Outcome: item 3 was refuted, so only "no error is uncaught" holds and is tested; the refused read still reaches the closed handle, with no observable effect. See Implementation Notes.)

## Implementation Notes

Oneshot: three small, independent changes of a few lines each plus their tests and a re-recorded fixture.

- Item 1 real: `RecordedGraphLayout.commitIdPrefixLengthOf` answered the base class's 0. Added the optional `commitIdPrefixLengths` (absent → `super`, so the spec recordings and scale fixtures still answer 0), recorded and read `commitIdPrefixLength` per node, re-recorded `real-shapes.json` with the real worker under `cargo make test-app` (`ZANSHIN_RECORD_LAYOUTS=1`): the diff adds only the 15 `commitIdPrefixLength` lines.
- Item 2 real: `RepoHandle` checks `_closed` before it sends a call (`packages/zanshin_core/lib/src/worker/repo_handle.dart`), so a read after close never queues. `_throwIfClosed()` moved to the top of `FakeProjectRepo.read`. The old check after `readBehind` also refused a read whose close was asked while it waited; the real worker runs a call it already queued, so that refusal is dropped too. All 403 tests of the 15 files that use the fake still pass.
- Item 3 refuted, no product change: a refresh can run after `dispose()` closed the repository (dispose closes `_repo` without clearing it; a refresh queued before it, or one a sync's `finally` asks for, reads it), and the closed handle throws `StateError`. But `_serial` registers `onError` on the task's future when it chains `_queue`, so the error is taken there and never reaches the zone; nothing is recorded, as `_record` is not reached. `UndoTimelineModel._read` already has a catch-all after `on ZanshinFfiException` (it logs and keeps its rows). With the stand-in now refusing before it logs or counts, a disposed-session guard would change nothing anyone can observe, so the plan's guard in `refresh` was not added. A guard test, `a refresh still queued when the session is disposed raises nothing from the closed repository`, keeps the evidence; it fails when the `onError` in `_serial` is removed.
- Review patches: the move of `_throwIfClosed()` had also dropped the refusal of a read whose close is asked while it waits; the real read is several handle calls (`show`, `graphTopology`, `bookmarks`, `gitPushRemotes`), and each one after the close throws. The check after `onRead` is back, so the fake refuses at both points. `FakeProjectRepo.trackBookmarks` refused after it logged; it now refuses first, as `bookmarkTrack` does. The peek test is renamed for what it checks, and its precondition runs first. The peek comment and the conformance file header are reworded.

## Plan Change Log

## Review Triage Log

### 2026-12-03 — Review pass
- verdicts: 26 findings — high 0, medium 3, low 14, false 8, maybe-false 1
- findings:
  - `[low]` `[patch]` (blind-hunter) The peek test cannot tell jj's prefix from another 1–8 prefix (`max(prefix, 8)` is 8) — renamed to "the peek shows the commit id: the recording carries jj's commit prefix"; the prefix values themselves are checked against jj by the real-worker recording test.
  - `[low]` `[patch]` (blind-hunter) The peek test's `prefix > 0` precondition runs after the lookup — moved before the pump.
  - `[low]` `[patch]` (blind-hunter) A fake-only test in a conformance file whose header promises shared expectations — header now says the fake-only tests check the fake's bookkeeping against RepoHandle's rule.
  - `[medium]` `[patch]` (blind-hunter) Moving `_throwIfClosed()` dropped the refusal of a read whose close is asked while it waits — the real read is several handle calls, each refused after the close; the check after `onRead` is restored, with the test "a read whose close is asked while it waits is refused" (red before the patch).
  - `[false]` `[reject]` (blind-hunter) The session guard test does not show the refused read happened — the test claims only "raises nothing", which holds whether the refresh reads or is skipped; it fails when `_serial`'s `onError` is removed (seen).
  - `[low]` `[reject]` (blind-hunter) AC3 says no read reaches the closed repository — plan text, no code defect: item 3 was refuted; the AC now records the outcome.
  - `[low]` `[patch]` (blind-hunter) `graph_harness.dart` layouts carry commit ids without prefixes, so the peek comment was inaccurate — comment reworded to "a layout without commit prefixes (prefix 0) shows none"; extending the harness rejected: no test needs it and item 1 names the recorded fixture only.
  - `[low]` `[reject]` (blind-hunter) No unit test for the new field's fallback and length assert — the absent-field path returns `super` (0), the unchanged behaviour of every spec and harness layout; the length assert is the same `_fits` every field uses. Not worth a test of its own.
  - `[low]` `[reject]` (blind-hunter) Commit prefixes fall back to 0 while change prefixes are computed — a computed fallback is new code no caller needs; 0 keeps the prior behaviour.
  - `[false]` `[reject]` (blind-hunter) Stack nodes are not zeroed — `RecordedGraphLayout` returns what its source gave, as for `changeIdPrefixLengths`; the only source of the field, `fixtureLayoutJson`, records the backend's 0 for stacks.
  - `[medium]` `[patch]` (edge-case-hunter) The fake no longer refuses a read when close arrives mid-read — same defect and patch as the blind-hunter row above.
  - `[false]` `[reject]` (edge-case-hunter) The session guard test passes vacuously if the refresh is skipped — a skipped refresh also raises nothing, which is all the test claims; it was seen failing without `_serial`'s `onError`.
  - `[low]` `[reject]` (edge-case-hunter) A refresh after dispose still calls read on the closed repository — true and recorded; plan text only, no observable defect: the error is taken by `_serial` and nothing is recorded.
  - `[low]` `[patch]` (edge-case-hunter) The peek witness checks only `prefix > 0` — same as the blind-hunter rename row.
  - `[low]` `[patch]` (verification-gap) `FakeProjectRepo.trackBookmarks` logs before it refuses after close — now refuses first, as `RepoHandle.bookmarkTrack` does; test "trackBookmarks after close is refused before it logs" (red before the patch).
  - `[low]` `[patch]` (verification-gap) The fake-only conformance test is not checked against the real worker — same as the blind-hunter header row.
  - `[false]` `[reject]` (intent-alignment) Item 3: a reader can run after close, so the intent's rule asks for the product fix — the intent's premise is an uncaught `StateError`, which does not happen (`_serial` takes it; `UndoTimelineModel` has a catch-all); a guard would change nothing observable, so no witness could fail. Rejected as false, as the intent allows.
  - `[low]` `[reject]` (intent-alignment) The plan contradicts itself on AC3 — plan text; the AC now records the outcome.
  - `[false]` `[reject]` (intent-alignment) The session test witnesses no behaviour change of this run — it is a guard for a rejection, not a witness; item 3 changes no behaviour.
  - `[low]` `[reject]` (intent-alignment) `_serial` drops the `StateError` with no log and leaves `_refreshFailed` as it was — pre-existing; after dispose nothing reads either.
  - `[maybe-false]` `[defer]` (intent-alignment) Other `repo.handle.*` verb callers were not traced after close — if true, medium; deferred (unverified) with what would settle it.
  - `[medium]` `[patch]` (intent-alignment) The dropped refusal of an in-flight read has no test — same defect and patch as the blind-hunter row.
  - `[low]` `[patch]` (intent-alignment) `trackBookmarks` keeps log-then-refuse — same as the verification-gap row.
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result` or Witnesses list yet — written at Finalize.
  - `[false]` `[reject]` (intent-alignment) Changes uncommitted, so no commit hashes — committed at Finalize.
  - `[false]` `[reject]` (intent-alignment) Item 3's guard test fits neither fixed nor rejected — item 3 is rejected; the test is its evidence.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/real_shapes_layout_test.dart` (with `ZANSHIN_RECORD_LAYOUTS=1` once to re-record) -- expected: pass.
- `cargo make test-app test/conformance/project_repo_conformance_test.dart test/features/projects/project_session_test.dart` -- expected: pass.
- `flutter test` over every test file that uses `FakeProjectRepos` or `RecordedGraphLayout` -- expected: pass.
- `cargo make --allow-private test-dart-analyze` and `dart format --set-exit-if-changed` on the touched files -- expected: clean.

**Verification notes:**
- `ZANSHIN_RECORD_LAYOUTS=1 cargo make test-app test/features/graph/real_shapes_layout_test.dart`: 6 passed, the real-worker test ran (pinned config under cargo make); `real-shapes.json` gained only the 15 `commitIdPrefixLength` lines.
- `cargo make test-app test/features/graph test/widgetbook/catalogue_smoke_test.dart test/features/bookmarks/list_model_test.dart` (every user of `RecordedGraphLayout`): 1892 passed.
- `cargo make test-app` over the 15 files that use `FakeProjectRepos` plus `real_shapes_layout_test.dart` and `graph_peek_test.dart`, after the review patches: 438 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed` on the 7 touched Dart files: 0 changed.
- Full gate not run, per the loop's gate rule. No Rust changed.

**Witnesses:**
- `real_shapes_layout_test.dart` "the peek shows the commit id: the recording carries jj's commit prefix" (first named "the peek shows the commit id to jj's prefix") — before the change: `Bad state: No element` at `tester.widget<Text>(find.byKey('peek-commit'))` (prefix 0, no commit shown).
- `project_repo_conformance_test.dart` "a read after close is refused before it waits, counts or logs" — before the change: `Expected: empty  Actual: ['/repo']` (`readBehind` was awaited).
- `project_repo_conformance_test.dart` "a read whose close is asked while it waits is refused" — with the first move only: `emitted ProjectReading:<ProjectReading(ProjectStatus.clean, null)>` instead of the `StateError`.
- `project_repo_conformance_test.dart` "trackBookmarks after close is refused before it logs" — before the change: `Actual: ['open /repo', 'close /repo', 'track /repo main@origin']`.
- Guard, not a witness (item 3 changes no behaviour): `project_session_test.dart` "a refresh still queued when the session is disposed raises nothing from the closed repository" — with `_serial`'s `onError` removed for one run: `Expected: empty  Actual: [StateError:Bad state: RepoHandle is already closed]`; put back afterwards.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`971cc77f6129f85ef77c344ece3860d6d72f801e`): `RecordedGraphLayout` takes optional `commitIdPrefixLengths` (absent → 0); `fixtureLayoutJson` and `recordedFixtureLayout` write and read `commitIdPrefixLength`; `real-shapes.json` re-recorded from the real worker. A peek built from the recording now shows the commit id.
2. Fixed (`ac5960498fa3af0c5d92ffed34464a231ad06812`): `FakeProjectRepo.read` refuses after close before it waits on `readBehind`, counts or logs, and still refuses when the close is asked mid-read (the real read is several handle calls). Review added the same order to `trackBookmarks`.
3. Rejected: the claim is false. A refresh can run after `dispose()` closed the repository, and the closed handle throws `StateError`, but `ProjectSession._serial` registers `onError` on the task's future, so nothing reaches the zone and nothing is recorded; `UndoTimelineModel._read` already has a catch-all. A disposed-session guard would change nothing observable. Guard test committed in `e3c761c8db5a7c9307ce29c86433d0ae410ca90c`.

**Files changed:**
- `app/lib/src/features/graph/recorded_graph_layout.dart` -- optional `commitIdPrefixLengths`, answered by `commitIdPrefixLengthOf`.
- `app/lib/src/features/graph/graph_peek.dart` -- comment only.
- `app/test/helpers/recorded_fixture_layout.dart` -- records and reads `commitIdPrefixLength`.
- `test-fixtures/layouts/real-shapes.json` -- re-recorded with commit prefixes.
- `app/test/features/graph/real_shapes_layout_test.dart` -- peek test from the recording.
- `app/test/helpers/fake_projects.dart` -- `read` and `trackBookmarks` refuse first after close; `read` also refuses mid-read.
- `app/test/conformance/project_repo_conformance_test.dart` -- three fake-only refusal tests; header reworded.
- `app/test/features/projects/project_session_test.dart` -- guard test for a refresh queued at dispose.

**Review:** four lenses, 26 findings (medium 3, low 14, false 8, maybe-false 1). Patched: the dropped mid-read refusal (one medium entry, three rows), `trackBookmarks` order, the peek test's name and precondition order, the peek comment and the conformance header. Deferred: other `repo.handle.*` callers after close (medium, unverified). Rejected with reasons in the Review Triage Log: the session test as vacuous, AC3 plan text, harness extension, fallback unit test, computed commit-prefix fallback, stack-node zeroing, the item-3 product fix, the silent `_serial` drop, and the finalize-time reporting rows. Follow-up review recommended: false (patched: 1 medium entry, low entries only otherwise).

**Verification:** see Verification notes; all targeted runs green, analyze 0 findings, format clean. Full gate not run, per the loop's gate rule.

**Residual risks:** the deferred `repo.handle.*` callers after close are untraced; the fake-only refusal tests check the fake against `RepoHandle`'s rule as read in `repo_handle.dart`, not against a real handle with a running call.
