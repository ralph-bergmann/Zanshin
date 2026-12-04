---
title: 'Story 14.4 closing run: the watcher keeps a watch error in arrival order'
type: bugfix
ticket: ''
created: '2026-12-04'
status: built
baseline_revision: 'c865cff9209eb3573ed5a938c3fb177de601a292'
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

**Problem:** One item Story 14.4 deferred. `Slots::take` (`crates/zanshin-ffi/src/watcher.rs`) builds each batch in kind order (op-heads, heartbeat, error), and the dispatch thread (`spawn_dispatch_thread`, `crates/zanshin-ffi/src/repo.rs`) forwards it in that order. When a watch error arrives before an op-heads change or a heartbeat in the same pending batch, Dart sees the error last; `GraphViewModel._onEvent` (`app/lib/src/features/graph/graph_view_model.dart`) clears `degraded` on op-heads and heartbeat events and sets it on an error, so the out-of-date pill stays although the watcher delivered after the error.

**Approach:** The slots remember whether the pending error arrived before a successful event that is still pending. `take` then hands the error out first; otherwise last, as now. One kind per slot stays as it is.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the Dart side, the FFI schema, or the one-slot-per-kind queue; touch Story 14.4's graph code.

</intent-contract>

## Tasks & Acceptance

- [x] `crates/zanshin-ffi/src/watcher.rs` -- inline unit test first (red): an error, then an op-heads change and a heartbeat, taken in one batch, give the error first; an error after them gives it last. Then the fix in `Slots` (a flag set when a successful event lands while an error is pending, cleared on a new error and on `take`) and the `recv` / `PendingEvents` doc comments that name the order.

**Acceptance Criteria:**
- Given a pending watch error, when an op-heads change or heartbeat arrives before the consumer takes the batch, then the batch hands the error out before that event.
- Given pending successful events, when a watch error arrives after them, then the batch hands the error out last, as before.

## Implementation Notes

Oneshot: one flag and its use in `watcher.rs`, one unit test.

- Item 1 verified real at the baseline: `Slots::take` builds `[op_heads, heartbeat, error]` regardless of arrival; `spawn_dispatch_thread` forwards the batch in that order; Dart's `_onEvent` sets `degraded` on `WatchErrorEvent` and clears it on the other two, so the last event decides the pill.
- Fix in `crates/zanshin-ffi/src/watcher.rs` only: `Slots::error_first`, set by a delivery that lands while an error is pending, cleared by a new error and by `take`; `take` then puts the error first. Only the order between the error and the deliveries is kept; op-heads still comes before the heartbeat, which Dart treats alike for `degraded`. The `recv` doc comment names the new order.
- Review patches: the reset of the flag in `take` was unobservable (both write paths set it before the next batch can hold an error), so `take` now reads it plainly; the `recv` and field doc comments state the real rule (error first when a delivery arrived after it, else last); the test is renamed `an_error_is_handed_out_before_deliveries_that_arrived_after_it` and gained two steps: error then heartbeat only, and op-heads, error, heartbeat.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 13 findings — high 0, medium 0, low 6, false 7, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) No test covers an error followed by a heartbeat-only delivery — added the step `error`, `batch(&[&ck])` -> `["error", "heartbeat"]` to the test.
  - `[false]` `[reject]` (verification-gap, other) Plan has no `## Auto Run Result` — written at Finalize, as the workflow orders.
  - `[false]` `[reject]` (intent-alignment) Witness at the Rust queue, not at the Dart pill — the defect is the order `Slots::take` builds; the Dart side is unchanged and already tested for an event after an error (`graph_view_model_test.dart` "$name clears degraded", "a heartbeat while degraded requests a layout"); the queue order is the level of the defect.
  - `[false]` `[reject]` (intent-alignment) Strict arrival order not kept (op-heads, error, heartbeat -> error first) — the only consumer acts on the last event and on op-heads unconditionally; arrival order and the new order end in the same state (not degraded, one layout requested). The intent asks for the error's position, which the change keeps.
  - `[false]` `[reject]` (intent-alignment) `## Auto Run Result` and commit hash missing — written at Finalize.
  - `[low]` `[patch]` (blind-hunter) The reset in `take` has no effect — verified: the `Ok` arm sets the flag from `error.is_some()`, the `Err` arm sets it `false`, so a stale value never reaches a batch with an error; `take` now reads `self.error_first`.
  - `[low]` `[patch]` (blind-hunter) Doc comments overpromise "keeps its place" — reworded on `recv` and on `error_first` to the real rule.
  - `[low]` `[patch]` (blind-hunter) No test for a delivery, an error, then a delivery — added the step op-heads, error, heartbeat -> `["error", "op-heads", "heartbeat"]`.
  - `[low]` `[patch]` (blind-hunter) No witness for the `Err`-arm clear — took the line out for one run; the last block failed (`left: ["error", "heartbeat"]`, `right: ["heartbeat", "error"]`); recorded under Witnesses.
  - `[low]` `[patch]` (blind-hunter) Test name circular — renamed to `an_error_is_handed_out_before_deliveries_that_arrived_after_it`; the last block's comment now reads "A newer error goes last again".
  - `[false]` `[reject]` (blind-hunter) Plan bookkeeping out of step — names no code defect; Finalize ticks the task and fills the logs.
  - `[false]` `[reject]` (blind-hunter) Nothing checks Dart with the new order — `app/test/features/graph/graph_view_model_test.dart` covers a `WatchErrorEvent` followed by op-heads and heartbeat events (clears degraded) and the heartbeat-while-degraded layout request; the Dart code is unchanged.
  - `[false]` `[reject]` (blind-hunter) `PendingEvents` doc not updated — that doc names no order (one event per kind, latest value wins), so nothing in it went wrong; the `recv` doc carries the order.

## Verification

**Commands:**
- `cargo test -p zanshin-ffi --lib watcher::` -- expected: the new test red before the fix, all green after.
- `cargo test -p zanshin-ffi --test it events_ffi::` -- expected: green (the dispatch path through the cdylib).
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` -- expected: clean.
- `cargo fmt --all --check` -- expected: clean.

**Verification notes:**
- `cargo test -p zanshin-ffi --lib watcher::`: the new test red on the baseline code, then 7 passed after the fix.
- `cargo test -p zanshin-ffi --lib`: 248 passed.
- `cargo test -p zanshin-ffi --test it events_ffi::`: 4 passed.
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings`: clean.
- `cargo fmt --all --check`: clean (after `cargo fmt --all` rewrapped one assertion in the new test).
- No FFI schema change, so no `cargo make codegen`; no Dart change, so no Dart checks. Full gate not run, per the loop's gate rule.
- After the review patches: `cargo test -p zanshin-ffi --lib` 248 passed; `cargo test -p zanshin-ffi --test it events_ffi::` 4 passed; `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` clean; `cargo fmt --all --check` clean.
- The review lenses ran on the code and plan; the edge-case lens returned no findings.

**Witnesses:**
- `watcher::tests::an_error_is_handed_out_before_deliveries_that_arrived_after_it` (first named `an_error_keeps_its_place_before_or_after_the_events_that_followed_it`) -- red without the fix: `assertion left == right failed, left: ["op-heads", "heartbeat", "error"], right: ["error", "op-heads", "heartbeat"]` (watcher.rs:415).
- Same test, with only `slots.error_first = false;` in the `Err` arm taken out: red in the "A newer error goes last again" block, `left: ["error", "heartbeat"], right: ["heartbeat", "error"]`; put back, green.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`f30b02c0406ee771f9fa37e05f8c4ca762328e55`): verified real; `Slots::take` built every batch as op-heads, heartbeat, error, so an error followed by a delivery reached Dart last and kept the out-of-date pill. The slots now remember that a delivery arrived after the pending error and hand the error out first; otherwise it stays last.

**Files changed:** `crates/zanshin-ffi/src/watcher.rs` -- `Slots::error_first`, its writes in `handle`, the order in `take`, the `recv` doc comment, and the inline test `an_error_is_handed_out_before_deliveries_that_arrived_after_it`.

**Review:** four lenses, 13 findings: 6 `low` patched (heartbeat-only test step, delivery-error-delivery test step, unobservable reset removed, doc wording, test name, witness for the `Err`-arm clear), 7 `false` rejected (reasons in the Review Triage Log); nothing deferred. Follow-up review recommended: false (patched: high 0, medium 0, low 6).

**Verification:** the witness test red without the fix and green with it; `cargo test -p zanshin-ffi --lib` (248 passed), `--test it events_ffi::` (4 passed), clippy and fmt clean. Full gate not run, per the loop's gate rule.

**Residual risk:** the new order is not exercised end to end through the cdylib into `GraphViewModel`; the Dart side is unchanged and its tests cover an event after an error.
