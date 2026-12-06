---
title: "Hiding one window's toolbar leaves the other windows' toolbars alone"
type: bugfix
ticket: '49'
created: '2026-12-06'
status: built
baseline_revision: 'd94aeb8c15c5fbae5185c6b9717fc582b2caaacf'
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
      Check in the running app that Settings opened from a full-screen project window shows its toolbar (window buttons at the system position, drag area intact).
    evidence: |-
      The witnesses drive full screen by posting willEnter/didEnter/didExitFullScreen notifications, as the existing single-window tests do; AppKit's real full-screen transition was not run. The story is tagged [UI], and this unattended run did not drive the app. Unverified: the real transition could behave differently, though the defect sits in toolbar creation, which the witness exercises directly.
    location: >-
      app/macos/Runner/MainWindowChrome.swift:153
    severity: medium (unverified)
  - summary: >-
      Ralph to confirm that the creation-time form of the finding counts as "the finding reproduced".
    evidence: |-
      The ticket's literal scenario (live sync between two open windows while one enters, fails to enter, or leaves full screen) did not reproduce: both two-window tests passed with the shared "Toolbar" identifier. The shared identifier does hide toolbars at creation: a dialog or project window opened while another window is in full screen opened with its toolbar hidden (testAWindowOpenedWhileAnotherIsInFullScreenShowsItsToolbar, red for both kinds). The run treated that as the ticket's finding (its Motivation names the shared identifier and dialogs; its evidence, the 14.6 test comment, was a creation-time leak) and applied Scope 2's fix.
    location: >-
      app/macos/RunnerTests/RunnerTests.swift:385
---

<intent-contract>

## Intent

**Traces:** R6

**Problem:** Every chrome window builds `NSToolbar(identifier: "Toolbar")`, and AppKit syncs the visibility of toolbars that share an identifier. So when one window enters full screen and the chrome hides its toolbar, the toolbars of other project windows and dialogs may hide too.

**Approach:** Reproduce first with an XCTest of two chrome windows (C1). If the other window's toolbar hides, give each chrome window's toolbar its own identifier, so full screen hides only its own window's toolbar. If it does not reproduce, change no code and keep the test as a guard.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- The full-screen behaviour of one window stays: `testFullScreenHidesTheToolbar` and the failed-entry tests pass unchanged; the traffic-light position and the drag area do not change.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No `.autoHideToolbar` or other change to how one window hides its toolbar; no change to Dart code.

</intent-contract>

## Tasks & Acceptance

**Execution:**
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- add the two-window witnesses: two `.main` chrome windows (one enters full screen, fails to enter it, leaves it; the other's toolbar stays visible throughout), and a `.main` window plus a `.secondary` dialog (the dialog's toolbar stays visible while the project window enters full screen). Run red first.
- [x] `app/macos/Runner/MainWindowChrome.swift` -- only if the witness is red: build each window's toolbar with an identifier of its own.

**Acceptance Criteria:**
- WHEN one chrome window starts entering full screen, fails to enter it, or leaves it, the other chrome window's toolbar shall stay visible.
- WHEN a project window enters full screen, a dialog window's toolbar shall stay visible.
- WHEN one window enters and leaves full screen, it shall hide and show its own toolbar as before.
- IF the other toolbar stays visible without a code change, THEN the story shall change no product code and `## Auto Run Result` shall name the finding as not reproduced, with the test's result as the reason.

## Implementation Notes

Oneshot: one identifier in `MainWindowChrome.setupWindowAppearance()` plus two XCTests, well under 100 lines.

- Reproduction (C1), part 1 — live sync does not reproduce: with two shown windows, programmatic `isVisible = false` on one toolbar leaves the other toolbar visible. `testFullScreenInOneWindowLeavesTheOtherWindowsToolbarShown` (two project windows: entry start, failed entry, full screen, exit) and `testFullScreenInTheProjectWindowLeavesTheDialogsToolbarShown` (project window + dialog) both passed before any code change. They stay as guards (criteria 1 and 3).
- Reproduction, part 2 — the finding reproduces at window creation: a toolbar created with an identifier that another toolbar shares takes over that toolbar's visibility. So a window opened while a project window is in full screen (Settings from the full-screen window, a second project) opens with its toolbar hidden. This is also what made a hidden toolbar leak into the next XCTest in Story 14.6. Added `testAWindowOpenedWhileAnotherIsInFullScreenShowsItsToolbar`, red before the fix for both a dialog and a project window.
- Fix: `app/macos/Runner/MainWindowChrome.swift` builds `NSToolbar(identifier: "Toolbar-<UUID>")`, one identifier per window. No toolbar autosave or configuration is used, so nothing keyed on the old identifier is lost.
- The two existing tests end with a `didExitFullScreen` post whose comment said toolbars with one identifier share their visibility. Review patch: the comment now says the post ends the window out of full screen; the post and every assertion stay, so those tests are unchanged in what they check.
- Touched: `app/macos/Runner/MainWindowChrome.swift`, `app/macos/RunnerTests/RunnerTests.swift`.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 6, false 5, maybe-false 5
- findings:
  - `[low]` `[patch]` (blind) The comment "Toolbars with one identifier share their visibility: leave it shown for the next test." in two existing tests is stale after the fix — reworded to "Leave full screen, so the window ends as the other tests' windows do."; post and assertions kept.
  - `[low]` `[patch]` (blind) The new guard's doc comment claims AppKit syncs visibility live, which the run disproved — reworded: a guard, AppKit hands the visibility on only to a toolbar created later.
  - `[false]` `[reject]` (blind) The two live-sync tests guard almost nothing; cut them — the ticket's decision (Ralph, 2026-12-06) keeps the two-window test as a guard; criterion 3 asks for the dialog case.
  - `[false]` `[reject]` (blind) The plan does not describe what was fixed (tasks, unticked boxes, empty change log, missing Auto Run Result) — plan-file only, no code deviation; Implementation Notes describe the creation-time defect, boxes and Auto Run Result are written at Finalize, no bad_plan loopback happened so the change log stays empty.
  - `[low]` `[patch]` (blind) `try XCTUnwrap` inside `XCTAssert` autoclosures gives a double failure — unwrapped into locals first, as the other tests do.
  - `[low]` `[patch]` (blind) The rewritten comment "Add toolbar with custom invisible item" is wrong: the toolbar is empty, the accessory view blocks the drag — reworded.
  - `[false]` `[reject]` (blind) Lost toolbar configuration in user defaults under the old identifier not checked — `autosavesConfiguration` is never set (repo search finds no use), so AppKit wrote nothing under "Toolbar".
  - `[maybe-false]` `[defer]` (blind) No hand check in the running app with real full screen — would settle by opening Settings from a full-screen project window in the app; deferred as medium (unverified).
  - `[maybe-false]` `[defer]` (edge) Criterion 4 says no product code when the other toolbar stays visible, yet the code changed — grouped with the intent-alignment rows below; deferred as a question for Ralph.
  - `[low]` `[patch]` (edge) Doc comment presents a guard as a witness — same fix as row 2.
  - `[low]` `[patch]` (verification-gap) Stale teardown comments at RunnerTests.swift:289 and :314 — same fix as row 1.
  - `[false]` `[reject]` (verification-gap, other) Guard doc comment states live sync — fixed by row 2's patch; the remaining claim (guards would not catch a return to a shared identifier) is covered by the creation-time witness, which does.
  - `[maybe-false]` `[defer]` (intent) Criterion 1's no-code branch taken, then overridden — the window opened during full screen is "the other window" whose toolbar did not stay visible; whether that counts as the finding reproduced is Ralph's reading; deferred as a question.
  - `[maybe-false]` `[defer]` (intent) The specified witness shape (two open windows) never went red; the red witness has another shape — same root and deferral as the row above.
  - `[false]` `[reject]` (intent) No `## Auto Run Result` in the diff — written at Finalize, below.
  - `[maybe-false]` `[defer]` (intent) Tests post notifications instead of a real full-screen transition — same convention as the existing tests; grouped with the hand-check deferral.

## Verification

**Commands:**
- `cd app && flutter build macos --debug --config-only && TEST_RUNNER_CFFIXED_USER_HOME=<scratch home> xcodebuild test -workspace macos/Runner.xcworkspace -scheme Runner -destination "platform=macOS,arch=$(uname -m)" -only-testing:RunnerTests -quiet` (the body of `cargo make test-runner`) -- expected: all RunnerTests pass, the new witnesses seen red before the fix.

**Checks run (gate rule: targeted only):**
- RunnerTests, only the two live-sync tests, before any product change: both passed (finding not reproduced as live sync).
- RunnerTests, only `testAWindowOpenedWhileAnotherIsInFullScreenShowsItsToolbar`, before the fix: failed (see Witnesses).
- RunnerTests, whole suite (`-only-testing:RunnerTests`), after the fix: 21 of 21 passed, `testFullScreenHidesTheToolbar` and the three failed/successful-entry tests unchanged and green.
- After the review patches, the fix taken back for one run (identifier "Toolbar" again), whole suite: only the witness failed, with the two assertions below; fix put back, whole suite: 21 of 21 passed.
- No Rust, Dart or FFI file touched: no cargo, flutter test, analyze or format step applies. The repo has no Swift linter in the gate.
- Not done: a hand check in the running app with a real full-screen transition (deferred).

**Witnesses:**
- `RunnerTests.testAWindowOpenedWhileAnotherIsInFullScreenShowsItsToolbar` — before the fix: `XCTAssertTrue failed - a secondary window opened during full screen` and `XCTAssertTrue failed - a main window opened during full screen`.
- `testFullScreenInOneWindowLeavesTheOtherWindowsToolbarShown` and `testFullScreenInTheProjectWindowLeavesTheDialogsToolbarShown` are guards: they passed before the change, because the live-sync form of the finding does not reproduce.

## Auto Run Result

Status: built

**Summary.** Each chrome window now builds its toolbar with an identifier of its own (`Toolbar-<UUID>`). Before, a dialog or project window opened while another window was in full screen opened with its toolbar hidden, because AppKit gives a new toolbar the visibility of toolbars that share its identifier.

**Finding not reproduced (live form).** The ticket's literal scenario did not reproduce: with two open windows that share the identifier, hiding one toolbar programmatically while one window enters, fails to enter, is in, or leaves full screen leaves the other toolbar visible. Both two-window tests passed before any code change. They stay as guards (criteria 1 and 3).

**Finding reproduced (creation form).** A window opened during another's full screen took over the hidden visibility. The witness was red for a dialog and for a project window, and is green after the fix. This is the same shared-identifier finding, and Scope 2's fix covers it. Whether Ralph reads it as "the finding reproduced" is deferred as a question.

**Files changed.**
- `app/macos/Runner/MainWindowChrome.swift`: a per-window toolbar identifier, and a corrected comment.
- `app/macos/RunnerTests/RunnerTests.swift`: three new tests (one witness, two guards), a shared two-window helper, and a reworded teardown comment in two existing tests.

**Review.** 16 findings. 6 low were patched: stale comments (3), double failure from `XCTUnwrap` inside `XCTAssert`, and the toolbar comment. 5 false were rejected: guards wanted by the ticket, plan-only remarks, autosave never used, a claim covered by the witness, and the Auto Run Result written here. 5 maybe-false were deferred in two entries: a hand check with real full screen, and Ralph's reading of "reproduced". Follow-up review recommended: false (no high patched, no medium patched).

**Verification.** RunnerTests, whole suite: 21 of 21 pass. The witness was seen red twice, before the fix and again with the fix taken back after the review patches. No Rust or Dart touched. The full gate was not run (gate rule).

**Residual risks.** The tests post the full-screen notifications and do not run AppKit's real transition. The running app was not checked by hand.
