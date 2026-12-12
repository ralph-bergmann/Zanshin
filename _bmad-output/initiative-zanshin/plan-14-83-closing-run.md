---
title: "Story 14.83 closing run: the panel test passes whether or not the test host is the active app"
type: bugfix
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: '309482cf892e198d66a99555826ececb114ccd60'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.83 deferred one item. (1) The runner test `testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront` failed in 1 of 13 full runs ("1 is not equal to 0 - nothing is made key while a window the store does not hold is in front"). The cause was not found, and such a failure makes the gate red.

**Approach:** (1) Find the state that makes the test fail, and make the test set up the state it describes itself: the panel lies in front when the store looks for the frontmost window, whether or not the test host is the active app.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.83's code only as far as the item needs.
- The test still fails when the store reads the window order from a list that leaves panels out (`NSApp.orderedWindows`).
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Skip, delete, retry or loosen the test.
- A test in the repo that makes the test host the active app: it would take the keyboard away from the user at every gate run.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change is a few lines in one test.
- **The item is real. Cause, found with temporary probes (not committed):** the test host is the whole app, and it asks to become the active app when it starts. macOS refuses that while another app is in front, so the host is normally inactive and AppKit changes no key window; `KeyChanges` stands in for it. When the frontmost app has just quit (the app check in the failing run), macOS can grant the request. AppKit then answers `settings.close()` itself: it makes the project window key and orders it in front of the panel. `KeyChanges` says Projects is key, so `keyFrontmost()` finds the project window in front and makes it key, as it must. The test's premise (the panel in front) is gone, not the store's rule.
- **Reproduced:** with the host made active through `NSWorkspace.openApplication` in a temporary `setUp`, the whole suite fails in this one test only, in 2 of 2 runs (49 others pass). Window order in the probe, host active: `about > settings > project > projects` before the close, `project > about > projects` right after it. Host inactive: `about > project > projects`.
- **Change:** the test orders the panel in front again between the close and the store's next turn. Its last message now claims only what it checks: the store raises nothing over the panel. The comments in the same file that said the test host is never active are corrected, because that claim hid the cause. No production code changed.
- **Considered and not taken:** keeping the host inactive for all tests. No other test fails on an active host, and a macOS decision is not the test's to control.
- **In the running app,** Zanshin is normally active, so AppKit itself may put the project window over the About panel when Settings closes. That is AppKit's own choice of the next window, not the store's, and was not looked at on the real screen.
- **Files:** `app/macos/RunnerTests/RunnerTests.swift`.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 9, false 7, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) "The panel stays in front" claims more than the test shows, because the test puts the panel back itself — the message now says the store raises nothing over the panel.
  - `[false]` `[reject]` (blind-hunter) The test can pass without exercising the store, because `keyFrontmost()` returns early when no window is key — `KeyChanges.close` makes Projects key by construction, and with the store reading `NSApp.orderedWindows` the test fails on an inactive and on an active host, so the store does get that far.
  - `[false]` `[reject]` (blind-hunter) The other close tests can meet an active host and fail — the whole suite passed on an active host, 50 of 50 in 3 of 3 runs; before the change only this test failed there.
  - `[low]` `[reject]` (blind-hunter) No test covers the active host on purpose, and the new line looks redundant on an inactive one — such a test would take the keyboard away from the user at every gate run; the comment says why the line is there.
  - `[low]` `[patch]` (blind-hunter) Five other comments still say the test host is never active — corrected.
  - `[low]` `[patch]` (blind-hunter) The new `KeyChanges` comment is hard to follow and does not say what a test must do — rewritten in two paragraphs, with the rule for a test that needs a window order after `close`.
  - `[false]` `[reject]` (edge-case-hunter) macOS can make the host active during either `turn()`, and the order fails again — with AppKit's events pumped by hand it would (tried at four points, two fail), but `turn()` only runs the run loop: the same request left the host inactive through 60 turns (3 s) at each of the four points.
  - `[false]` `[reject]` (edge-case-hunter) The unconditional `orderFront` would hide a store that raises a window inside `close` — the finding itself says the store does not do this; it acts on the next turn, after the new line.
  - `[low]` `[reject]` (verification-gap) `KeyChanges.close` makes the window that was key before key, while AppKit on an active host picked the project window — known: the ticket for Bug 14.92 says the tests for Bug 14.90 simulate what AppKit does not do, and decides whether `keyFrontmost()` and its tests stay.
  - `[low]` `[patch]` (verification-gap) "The panel stays in front" may not hold in the running app — same entry as the blind hunter's first.
  - `[low]` `[patch]` (verification-gap) Older comments contradict the corrected one — same entry as the blind hunter's fifth.
  - `[false]` `[reject]` (verification-gap) The plan has no results and no witnesses yet — names no defect in the code; recorded below.
  - `[false]` `[reject]` (intent-alignment) The diff does not show that the cause was observed — it was; see the Implementation Notes and the witnesses.
  - `[low]` `[reject]` (intent-alignment) The order the test sets may not be the order the running app has after such a close — true, and AppKit's own choice; the item is the test. Named under residual risks.
  - `[low]` `[patch]` (intent-alignment) Only one test changes its behaviour, and nearby comments keep the old wording — the comments: same entry as the blind hunter's fifth; the other tests pass on an active host.
  - `[false]` `[reject]` (intent-alignment) The run result is not in the diff — names no defect in the code; recorded below.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` (from the repo root) -- expected: the RunnerTests pass
- the RunnerTests with the temporary activating `setUp` (then removed) -- expected: all pass on an active host
- the same test with `keyFrontmost()` reading `NSApp.orderedWindows` (then put back) -- expected: it fails, on an inactive and on an active host

**Checks run (2026-12-12):**
- `cargo make --allow-private test-runner` on the final tree: 50 passed, 3 of 3 runs
- RunnerTests with the temporary `setUp`, host active in all 50 tests: 50 passed, 3 of 3 runs. Without activation: 50 passed, 3 of 3 runs; in one of them the host was active for 17 tests without being asked to in that run. These six ran before the review patches, which changed only comments and one message
- No Dart or Rust file changed, so no analyze, format, clippy or oracle step applies
- Not run: the full gate and coverage (gate rule), the running app

**Witnesses:** this run changes no behaviour of the app, only a test. `testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront` was seen failing:
- on an active host without the change, 2 of 2 runs of the whole suite with these messages, and 2 of 2 before the plan was written: `("1") is not equal to ("0") - nothing is made key while a window the store does not hold is in front`, and the order `[KeyRecordingWindow, NSPanel]` is not equal to `[NSPanel, KeyRecordingWindow]`
- with the change and the store reading `NSApp.orderedWindows`, on an inactive and on an active host: the same two assertions

## Auto Run Result

Status: built

**Items**
1. Fixed (3811670d). The test failed whenever macOS made the test host the active app: AppKit then raised the project window over the panel as Settings closed, and the store rightly made it key. The test now puts the panel in front itself before the store looks, so it passes on an active and on an inactive host. The store was right all along and is unchanged.

**Files changed**
- `app/macos/RunnerTests/RunnerTests.swift` -- the panel is ordered in front again after the close; one assertion message; the comments about the test host's activation

**Review:** 16 findings from four lenses. Three entries patched (six findings), all `low`: the last assertion's message, the five comments that said the host is never active, and the wording of the `KeyChanges` comment. None deferred. Ten findings rejected:
- The test can pass without exercising the store: a changed store makes it fail in both states.
- The other close tests can fail on an active host: they pass there.
- No test covers the active host on purpose: it would take the keyboard away at every gate run.
- The host can become active in the middle of the test: `turn()` does not process an activation.
- The new line hides a raise inside `close`: the store does not act there.
- The stand-in picks another window than AppKit: known, part of Bug 14.92.
- The running app may have another window order: AppKit's own choice, not the item.
- The cause is not in the diff, and the plan had no results yet (three findings): recorded now.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 3).

**Verification:** the checks above, all passed.

**Residual risks:** that the one failure Story 14.83 saw had this cause is inferred: the same test, alone, with the same message, right after the frontmost app had quit. In the running app AppKit itself may put the project window over the About panel when Settings closes; not looked at.
