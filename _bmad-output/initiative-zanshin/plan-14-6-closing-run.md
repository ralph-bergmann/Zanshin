---
title: 'Story 14.6 closing run: a late full-screen entry hides the toolbar and the overlay again'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: '25750be09613193c2677f4719c57b5e843f14cb9'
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
      WindowChromeHost does not keep a wrong report after a late full-screen entry; it reports "not in full screen" with the traffic-light block only between its failure check and the late didEnterFullScreen.
    evidence: |-
      Read on 2026-12-06 at 25750be09613193c2677f4719c57b5e843f14cb9. `WindowChromeWatch` derives each report in `measure()` from `entering || window.styleMask.contains(.fullScreen)`. A late `didEnterFullScreen` runs `endEntry()`, which calls `update()`; by then `styleMask` holds `.fullScreen`, so the report goes back to `fullScreen: true` with no traffic-light block. Unlike `MainWindowChrome`, it holds no state that only the will-enter handler sets, so the gap fixed here does not exist there. What remains is a transient: if the entry takes longer than `enterFullScreenTimeout` (2 s) and `styleMask` lacks `.fullScreen` when the check fires, `endFailedEntry()` sends `fullScreen: false` with a traffic-light block until didEnter. Whether AppKit ever leaves `.fullScreen` out of `styleMask` that long is unverified (needs `styleMask` logged over a real slow entry). No fix proposed; nothing for Ralph to decide unless that logging shows the transient.
    location: >-
      packages/zanshin_shell_macos/macos/zanshin_shell_macos/Sources/zanshin_shell_macos/WindowChromeHost.swift:205-218,252
    severity: low
  - summary: >-
      Every chrome window builds its toolbar with the same identifier "Toolbar", so hiding the toolbar of one window entering full screen may hide the toolbars of the other windows too.
    evidence: |-
      Pre-existing since Story 14.6 (`handleWindowWillEnterFullScreen` already hides the toolbar). `setupWindowAppearance` creates `NSToolbar(identifier: "Toolbar")` for both `.main` and `.secondary` windows, and the runner tests carry the comment "Toolbars with one identifier share their visibility", seen there across test windows. In the app this would show up as other project windows or open dialogs losing their toolbar band (their buttons moving up) while one window is in full screen. Not checked in the running app. A fix would give each window its own identifier; this run does not change it.
    location: >-
      app/macos/Runner/MainWindowChrome.swift:151
    severity: medium
    resolved: >-
      2026-12-06 — ticketed (Ralph): Story 14.49, reproduce first.
---

<intent-contract>

## Intent

**Problem:** Story 14.6 deferred one item. `MainWindowChrome.handleWindowWillEnterFullScreen` hides the toolbar, suppresses the traffic-light overlay and schedules a failure check (`fullScreenEntryTimeout`, 2 s). When the check fires and `styleMask` has no `.fullScreen`, it calls `restoreAfterFullScreen()` (toolbar shown, overlay unsuppressed). `handleWindowDidEnterFullScreen` only cancels the check, so a `didEnterFullScreen` that arrives after the check has fired leaves the toolbar (a 66 pt bar) over the full-screen content until exit.

**Approach:** `handleWindowDidEnterFullScreen` also hides the toolbar and suppresses the overlay, as `handleWindowWillEnterFullScreen` does. For an entry that succeeds in time both are already in that state, so nothing changes there. An XCTest drives will-enter, waits past a shortened failure check, then posts did-enter, and reads the toolbar and the overlay.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. For a change under app/macos/, run `cargo make --allow-private test-runner` (the runner's XCTests). Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Do not change `WindowChromeHost` (`packages/zanshin_shell_macos/.../WindowChromeHost.swift`): whether it has the same gap is recorded in `deferred:` with evidence. Change Story 14.6's code only as far as the item needs.

</intent-contract>

## Implementation Notes

Oneshot: one deferred item, a few lines in one handler plus one XCTest.

- Files: `app/macos/Runner/MainWindowChrome.swift` (`handleWindowDidEnterFullScreen`), `app/macos/RunnerTests/RunnerTests.swift` (new test beside `testASuccessfulFullScreenEntryKeepsTheToolbarAndTheOverlayHidden`).
- Item 1 verified real against the code: `handleWindowDidEnterFullScreen` only cancelled `failedEntryCheck`; once the check had fired, `restoreAfterFullScreen()` had shown the toolbar and unsuppressed the overlay, and nothing hid them again before exit.
- The fix adds `trafficLightOverlay?.setSuppressed(true)` and `window?.toolbar?.isVisible = false` to the did-enter handler. For an entry in time both are already in that state (`setSuppressed` returns early on no change), so the existing `testASuccessfulFullScreenEntryKeepsTheToolbarAndTheOverlayHidden` stays green unchanged.
- The new test ends with a did-exit like its neighbour, because toolbars with one identifier share their visibility across tests.
- `WindowChromeHost` was read, not changed: it has no lasting gap (see `deferred`).

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 11 findings — high 0, medium 1, low 5, false 4, maybe-false 1 (the verification-gap lens reported none)
- findings:
  - `[false]` `[reject]` (blind) The late entry leaves the button container at the custom frame that the failure check's `placeWindowButtons()` set. — The container sits at that frame before every entry too: placement runs all the time in a window, and `handleWindowWillEnterFullScreen` never resets it. A late entry ends in the same container state as an entry in time; in full screen AppKit owns the buttons (the guard at line 231).
  - `[maybe-false]` `[reject]` (blind) The toolbar still flashes between the 2 s check and a late did-enter. — Depends on AppKit leaving `.fullScreen` out of `styleMask` for over 2 s, unverified (log `styleMask` over a real slow entry). If true it is a short flash in a rare slow transition, low; changing the heuristic is beyond this item.
  - `[low]` `[reject]` (blind) The hide lines are now in both will-enter and did-enter. — Two lines; a helper for them is no less code, and will-enter also schedules the check, so the handlers are not the same.
  - `[false]` `[reject]` (blind) The new test does not assert button placement as the failure test does. — The change does not touch placement, and the test window never enters full screen, so a placement assertion would only repeat the windowed case the failure test already pins.
  - `[low]` `[reject]` (blind) The test waits a fixed 0.3 s for a 100 ms check. — Same pattern and margin as the two existing full-screen tests; a polling helper is new test code for a flake not seen.
  - `[low]` `[reject]` (blind) Neither the failure check nor the late recovery logs anything. — New diagnostics nobody asked for; the deferred `WindowChromeHost` entry already names `styleMask` logging as the way to settle the timing.
  - `[low]` `[reject]` (blind) The test setup and cleanup are copied a third time. — Matches the neighbouring tests; a fixture would rewrite untouched tests.
  - `[medium]` `[defer]` (edge) The shared toolbar identifier "Toolbar" may sync the hide to other windows. — Pre-existing since Story 14.6 (will-enter hides too); this change adds no new window to it. Recorded in `deferred`.
  - `[low]` `[reject]` (edge) The 0.3 s run-loop wait can flake on a loaded machine. — Same as the blind timing finding.
  - `[false]` `[reject]` (intent) The test drives notifications on a window that never enters full screen, not a real transition. — The intent prescribes exactly this handler-level test and says the run cannot watch a real entry.
  - `[false]` `[reject]` (intent) The plan lacks `## Auto Run Result` and the Witnesses line. — Written at Finalize; names no code defect.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` -- expected: all runner XCTests pass, the new test red before the fix

**Checks run (2026-12-06):**
- `cargo make --allow-private test-runner` with the new test and without the fix -- 17 passed, 1 failed (the new test).
- `xcodebuild test ... -resultBundlePath ... -only-testing:RunnerTests/RunnerTests/testAFullScreenEntryAfterTheFailureCheckHidesTheToolbarAndTheOverlayAgain` without the fix, read with `xcresulttool` -- the two assertion messages below (`test-runner` runs `-quiet`, which hides them).
- `cargo make --allow-private test-runner` with the fix -- 18 passed, 0 failed.
- No Rust, Dart, FFI, schema or jj verb change: no cargo test, clippy, fmt, codegen, parity oracle, flutter test or analyze. No Swift lint step exists in the repo. No full gate (gate rule of this run).

**Witnesses:**
- `RunnerTests.testAFullScreenEntryAfterTheFailureCheckHidesTheToolbarAndTheOverlayAgain` -- red without the fix: `XCTAssertFalse failed - hidden again once the late entry arrives` and `XCTAssertEqual failed: ("[0.0, 0.0, 0.0]") is not equal to ("[1.0, 1.0, 1.0]") - the overlay suppressed again`; green with it.

## Auto Run Result

Status: built

**Items:**
1. Fixed (1333cd477670b84a88c1e72f362ffd240506fc21). `handleWindowDidEnterFullScreen` now also hides the toolbar and suppresses the overlay, so a did-enter that arrives after the failure check has restored the window hides them again. An entry in time is unchanged (both are already in that state). `WindowChromeHost` has no lasting gap: its report is re-derived from `styleMask` on did-enter; only an unverified transient remains, recorded in `deferred`.

**Summary:** A slow full-screen entry no longer leaves the toolbar over the full-screen content. One XCTest drives will-enter, the failure check and a late did-enter.

**Files changed:**
- `app/macos/Runner/MainWindowChrome.swift` -- the did-enter handler hides the toolbar and suppresses the overlay
- `app/macos/RunnerTests/RunnerTests.swift` -- new test for the late entry

**Review findings:** 11 (high 0, medium 1, low 5, false 4, maybe-false 1). No patches. Deferred 1 medium, pre-existing: every window's toolbar shares the identifier "Toolbar", so hiding one may hide the others. Rejected: the container placement after a late entry (same state as an entry in time); the toolbar flash before a late did-enter (unverified, low if true, beyond the item); the duplicated hide lines, the fixed 0.3 s wait (twice), missing logs and the copied test setup (low, not worth new code); the missing placement assertion (the change does not touch placement); the handler-level test (prescribed by the intent); the missing result section (written at Finalize).

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 0, low 0.

**Verification:** see Checks run above; the full gate is left to the story loop.

**Residual risks:** Whether AppKit ever posts did-enter more than 2 s after will-enter with `.fullScreen` missing from `styleMask` is still unverified; the fix holds either way. The shared toolbar identifier (see `deferred`) is untouched.

