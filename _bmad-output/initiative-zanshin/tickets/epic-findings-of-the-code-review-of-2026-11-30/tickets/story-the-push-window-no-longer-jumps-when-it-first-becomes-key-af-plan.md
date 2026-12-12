---
title: 'The Push window no longer jumps when it first becomes key after a confirmation'
type: bugfix
ticket: '83'
created: '2026-12-12'
status: done
baseline_revision: 'e94053073c9bbe763ebb97f00ad2aca6994a69b0'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-push-window-no-longer-jumps-when-it-first-becomes-key-af.md
warnings: []
deferred:
  - summary: >-
      A Push or Settings window that grows on screen keeps its top edge without a lower limit, so on a small display, or
      over a project window near the bottom of the screen, its buttons may end up below the screen's visible frame.
    evidence: |-
      Review of 2026-12-12 (blind and edge lenses). The resize observer re-anchors the top edge only; nothing clamps the
      bottom. It is so today for a window that is key while it grows. For a window that grows before it was ever key, the
      first-key centring used to clamp it once; a window on screen now stays where it is, as the ticket asks. By the
      numbers: Push opens centred at 279 points and may grow to 740, so its bottom lies up to 600 points below the
      project window's middle; half a 14-inch display's visible height is about 530. Unverified: settle by opening Push
      with a long list on a laptop display.
    location: >-
      app/macos/Runner/WindowFrameStore.swift observe (didResizeNotification)
    severity: medium (unverified)
    resolved: >-
      2026-12-12 — handed on: Story 14.95
  - summary: >-
      The runner test testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront failed once and passed in every other
      run.
    evidence: |-
      1 of 13 full runs with this change failed ("1 is not equal to 0 - nothing is made key while a window the store does
      not hold is in front"), in the run right after the app check had stopped the app; 3 runs of the test alone and 8
      full baseline runs did not show it. The test reads keyFrontmost, which this change does not touch; the cause was
      not found. A red gate with this test only is likely this flake.
    location: >-
      app/macos/RunnerTests/RunnerTests.swift testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront
    severity: low
    resolved: >-
      2026-12-12 — fixed (plan-14-83-closing-run, commit 3811670d): the test puts the panel in front itself, so it passes on an active and on an inactive test host.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** `WindowFrameStore` centres a dialog window again when it first becomes key. A window that was shown without becoming key (opened while Zanshin was not active, then a confirmation held the key) has been on screen and has grown by then, so it jumps.

**Approach:** The first-key centring in `app/macos/Runner/WindowFrameStore.swift` applies only to a window that becomes key as it comes on screen. Once a dialog has been on screen, its place is final: becoming key leaves its position and size as they are. The rule sits in the one store every dialog window goes through (Push, Settings, Projects, Configurations, confirmations).

**Requirements** (from the ticket):

1. The plan records the position of a window that is shown, grows and becomes key for the first time, before and after that moment.
2. WHEN a dialog window that is on screen, has grown since its first frame and has never been key becomes key, the system shall leave its position and size as they were.
3. WHEN a dialog window becomes key as it comes on screen, the system shall centre it over the window it belongs to, or over the project window, as today.
4. Requirements 2 and 3 hold for the Push, Settings, Projects and Configurations windows and the confirmations: both frame modes (`position`, `full`), all three levels, both dialog chromes.

## Boundaries & Constraints

**Always:**

- Unchanged: the project window's remembered frame, the sizes the other windows remember, a window keeps its top edge while it grows, where a window opens the first time.
- Comments name no story or ticket. Files are edited with Edit/Write only.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A change in Dart code, in the engine, or in where a window opens.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- Route `oneshot`: the change is a few lines in one Swift file plus XCTests in another, under 100 lines.
- Found in planning: the engine shows a dialog in one go (`FlutterWindowController.mm`, `onFirstFrame`: `setContentSize` while hidden, `setIsVisible:YES`, `makeKeyAndOrderFront:`). While Zanshin is active the window is already visible when it becomes key, so `isVisible` in the key observer cannot tell a window that opens from one that has been on screen.
- **Reproduction (requirement 1).** In the runner's XCTest, AppKit coordinates: a dialog first sized 560 × 279, shown without key, grown to 560 × 563, has its frame at (1224, 597); the first key change moves it to (1224, 739), 142 points up, the size unchanged. The same for all five kinds of dialog window. In the running app on the baseline build (screen coordinates, y from the top): the Push window opened behind another app at y 751, 560 × 464, and stayed at y 751 (560 × 461) under the confirmation; Cancel made it key and it moved to y 660.
- **Cause.** The store already stopped centring when a shown window *moved*. A window that grows posts no move: AppKit's `setContentSize` keeps the top edge, so the store's own top-edge correction (which would post one) has nothing to do.
- **Change**, two places that end the centring in `WindowFrameStore.observe`: a resize of a window that is on screen (the ticket's case, also while another app covers the window), and `NSWindow.didChangeOcclusionStateNotification` for a window that is on screen (a dialog that did not grow, whose project window was moved meanwhile, jumped too). AppKit posts the second on a later turn than the one that shows the window (seen in a probe: after `makeKeyAndOrderFront` returned), so a dialog that opens key still gets its first-key centring.
- Considered and not taken: removing the first-key centring. It still places a dialog whose project window moves, shows or closes between the dialog's last hidden resize and the moment it shows; requirement 3 keeps that.
- Files: `app/macos/Runner/WindowFrameStore.swift`, `app/macos/RunnerTests/RunnerTests.swift`. No design-system change: the DS says only where a window opens.
- The class comment said `setContentSize` keeps the bottom-left origin; the tests show it keeps the top edge (the `full` dialogs, which the store does not re-anchor, keep theirs). Corrected, because it hid the cause; the re-anchoring itself stays.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 10, false 3, maybe-false 3
- findings:
  - `[maybe-false]` `[defer]` (blind) A dialog that grew without being key is no longer clamped onto the screen at first key — requirement 2 asks that it stays where it is; the missing lower limit while a window grows on screen is older than this change. Deferred, medium (unverified): settle by opening Push with a long list on a laptop display.
  - `[low]` `[patch]` (blind) The comments say "has been on screen", but a dialog that another app covers completely and that did not grow is still centred — both comments now name what ends the centring: seen, moved or resized on screen.
  - `[low]` `[patch]` (blind) That AppKit posts the occlusion change after the key change is tested nowhere — a test would depend on the display being awake; the code comment now says the order was observed. If it ever flips, a dialog only loses its second centring, not the first.
  - `[low]` `[patch]` (blind) The `isVisible` guard in the occlusion observer has no test — the opening test now posts the notification for the hidden dialog; with the guard taken out it fails (1504 ≠ 1464).
  - `[low]` `[reject]` (blind) No XCTest runs Push under a confirmation that closes — the test host cannot make a window key, so the last step stays synthetic; the app check ran exactly this, before and after.
  - `[low]` `[patch]` (blind) The helper's comment says every dialog is sized by its first frame, which Projects and Configurations are not — comment corrected.
  - `[low]` `[reject]` (blind) "Visible ends the centring" stands in three observers — one assignment each; a helper would add more than it removes. The occlusion observer's comment now says why it is there.
  - `[low]` `[patch]` (blind) The class comment's "then" lost its reference, and its claim about `setContentSize` is wrong — the top-edge rule is a point of its own now, the claim is corrected.
  - `[maybe-false]` `[defer]` (edge) A position dialog shown without key grows past the bottom of the visible frame — same entry as the first row.
  - `[false]` `[reject]` (edge) An occlusion change reports a dialog covered before it was ever seen, and it loses its centring — a new window starts as not visible (probe: `occ false` before it shows), so its first change is the one to visible.
  - `[false]` `[reject]` (verification-gap, other finding) The plan's Verification has no witnesses and outcomes yet — names no defect in the code; filled in at finalize.
  - `[low]` `[reject]` (intent) The key change in the tests is posted by hand — the test host is never the active app, as the existing tests record; the app check covers the real key change.
  - `[maybe-false]` `[reject]` (intent) Whether AppKit posts the occlusion change for a dialog shown behind another app is not shown — a probe saw it for a dialog shown in the inactive test host; for a completely covered, ungrown dialog it may not come, and then only a window the user never saw moves. If true, low.
  - `[low]` `[patch]` (intent) The order of occlusion and key change rests on a probe — same entry as the blind row; comment patched.
  - `[low]` `[reject]` (intent) No test uses an oversized `full` window — the rule does not read the size; hidden sizing and clamping have their own test.
  - `[false]` `[reject]` (intent) The failing assertion and the app check's outcome are not in the plan — pending at review time, recorded below.

## Verification

**Commands:**

- `cargo make --allow-private test-runner` (from the repo root) -- expected: the RunnerTests pass
- `cargo make test-app test/features/window/remembered_window_args_test.dart test/macos` -- expected: green (both read `WindowFrameStore.swift`)

**Manual checks:**

- The running app: click Push, switch to another app before the Push window shows, switch back, answer a confirmation; the Push window does not move.

**Verification notes (2026-12-12):**

Witnesses (RunnerTests, each over all five kinds of dialog window):

- `testADialogThatGrewOnScreenStaysWhereItIsWhenItFirstBecomesKey`: red before the change, and again with only the resize rule taken back: `(1224.0, 739.0, 560.0, 563.0)` is not equal to `(1224.0, 597.0, 560.0, 563.0)` "neither moved nor resized".
- `testADialogTheUserHasSeenStaysWhereItIsWhenItFirstBecomesKeyAfterItsOwnerMoved`: red before the change, and again with only the occlusion rule taken back: `(1184.0, 841.0, 560.0, 279.0)` is not equal to `(1224.0, 881.0, 560.0, 279.0)` "neither moved nor resized".
- `testADialogThatBecomesKeyAsItComesOnScreenIsCentredOverItsOwner` pins requirement 3 and was green before the change. With the first-key centring removed it failed: 1504 is not equal to 1464 "centred over its owner"; with the `isVisible` guard of the occlusion observer removed, the same failure.

Checks:

- `cargo make --allow-private test-runner`: 50 XCTests passed, on the final tree. Across the run one other test failed once (see `deferred:`).
- `cargo make test-app test/features/window test/macos`: +114, all passed. `cargo make test-app test/features/window/remembered_window_args_test.dart test/macos` on the final tree: +19, all passed.
- No Dart or Rust file changed, so no analyze, format, clippy or oracle step applies.
- Not run, by the gate rule: `cargo make test` / `test-full` / `coverage`.

App check (debug build, scratch home, `scripts/test-repos/slow-push.sh` with 300 s; Marionette for the taps, the window list from `CGWindowListCopyWindowInfo`; y from the top). Another app in front, then Push, push, switch to the other project (the leave sheet shows), Zanshin in front, Cancel:

| Push window | Baseline build | With the change |
|---|---|---|
| opened behind the other app, grown | y 751, 560 × 464 | y 751, 560 × 464 |
| under the leave sheet | y 751, 560 × 461 | y 751, 560 × 461 |
| after Cancel (first key) | **y 660**, 560 × 461 | **y 751**, 560 × 461 |

- With the change and Zanshin active, Settings opened at (-1601, 521), 620 × 740: centred over the project window (-2380, 173), 2179 × 1435.
- The taps came from Marionette, not from a real mouse. The Projects and Configurations windows were checked by the XCTests only.

## Auto Run Result

Status: built

**Summary.** A dialog window that has been on screen no longer moves when it first becomes key. `WindowFrameStore` ends its first-key centring once such a window grows on screen or the user has seen it. A dialog that becomes key as it opens is still centred over its window, as before. The rule holds for Push, Settings, Projects, Configurations and the confirmations, which all go through this store.

**Files changed.**
- `app/macos/Runner/WindowFrameStore.swift`: the resize observer and a new occlusion observer end the centring of a window on screen; class comment corrected.
- `app/macos/RunnerTests/RunnerTests.swift`: three tests over all five kinds of dialog window, and their helper.

**Review findings.** 16 findings from four lenses (high 0, medium 0, low 10, false 3, maybe-false 3). Patched, 5 entries, all low: wording of the centring rule; the observed order in the occlusion comment; a test for the `isVisible` guard; the test helper's comment; the class comment's top-edge rule. Deferred, 1 entry (medium, unverified): no lower limit while a window grows on screen. Rejected, with reasons in the Review Triage Log: an XCTest of the whole confirmation scenario, a helper for the repeated assignment, a covered dialog's first occlusion change, hand-posted key changes, the occlusion change of a covered dialog, an oversized `full` window, and two notes on plan sections that were still open.

**Follow-up review recommended: false.** Patched entries: high 0, medium 0, low 5.

**Verification.** Targeted checks green (50 XCTests, +114 and +19 Dart tests). The app check shows the jump on the baseline build and none with the change.

**Residual risks.**
- A dialog that another app covers completely, and that has not grown, may still be centred at its first key change. The user has not seen it until then.
- The two entries in `deferred:`.
