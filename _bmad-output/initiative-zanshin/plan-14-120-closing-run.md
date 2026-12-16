---
title: 'Story 14.120 closing run: every tab and page of the Settings window opens at its top'
type: bugfix
ticket: ''
created: '2026-12-16'
status: built
baseline_revision: 'e462cbb1c730e47e2c52fa2255fb6bdaba2afeff'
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

**Problem:** One item Story 14.120 deferred. All tabs and pages of the Settings window but the Config file page share one scroll position. A tab or page opens where the one before it was scrolled to, so in a low window Immutable commits can open with its title and the ‹ back link out of view.

**Approach:** When the window shows another tab, another page or another project's settings, the body starts at its top. The General tab keeps its position when a project opens or closes behind it, because it stays the same page. A widget test opens the pages in a low window the way a user does and finds their first rows in view.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); a scroll position remembered per tab or page; any other change of Story 14.120's code.

</intent-contract>

## Implementation Notes

Oneshot: a few lines in `app/lib/src/features/settings/settings_window.dart` and their tests in `app/test/features/settings/settings_window_test.dart`.

- Item 1 verified real. `_SettingsBody` hands the one `ScrollController` of `SettingsWindowContentState` to one `SingleChildScrollView`. Only the page inside is keyed (`_PageShown`), so the scroll view and its offset stay when the page changes. The Config file page has no such scroll view; coming back from it starts at the top already.
- `SettingsWindowController._pageInputsChanged` already sees every change of the shown page, before the content rebuilds. The jump to the top belongs there.
- A new key for the scroll view would also start it at the top, but for one frame two scroll positions would hang on the one controller, and `ZsScrollArea` reads `controller.position`, which allows only one.
- `SettingsWindowController` now owns the `ScrollController` and jumps to 0 in `_pageInputsChanged`, unless General shows before and after. General's page is keyed by the open project too (its choices start over), so without that exception it would jump while the user reads it.
- Moving the `ScrollController` into the controller came out of the review: with it in the content's state, two widgets were handed the same object twice.
- The design system says nothing about where a page opens, and its mock does not scroll, so no file of it changes.
- The tests share `scrollToEnd`, taken out of `visitAll`.
- Accepted cost: going back from Immutable commits shows the Project tab from its top, not at the row that was clicked. The item asks for the top on every change of the page; a remembered position per page would be new behaviour.

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass
- verdicts: 23 findings — high 0, medium 0, low 18, false 5, maybe-false 0
- findings:
  - Blind hunter:
    - `[low]` `[patch]` The class doc says the position starts over on every change of the project, the code leaves General alone — the controller's doc names the position only, the exception stands at the code, and the window's **Body** doc names the new rule.
    - `[low]` `[patch]` "General shows the same rows whatever project is open" is not quite true, the author fact goes — the comment now gives the real reason: General is not about the project.
    - `[low]` `[patch]` ‹ and ⌘[ back to the Project tab have no test, and the user's place there is lost — test added; the cost is in the Implementation Notes and the residual risks.
    - `[low]` `[reject]` General → Edit… → ‹ loses General's position — true, older than this run, and the fix is a remembered position, which the item does not ask for.
    - `[low]` `[reject]` The jump shows the overlay scroll bar for a moment — true. macOS flashes the scrollers of new content as well, and to suppress it `ZsScrollArea` would need a new parameter.
    - `[low]` `[patch]` Two tests assert less than their names say — the project test compares with the exact top, the Immutable commits test also checks the lower edge.
    - `[low]` `[patch]` No test for the project closing while the scrolled Project tab shows, nor for a direct project switch on General — both added.
    - `[false]` `[reject]` The General test cannot have failed — it was seen failing with the exception taken out (Witnesses).
    - `[low]` `[patch]` The scroll controller reaches two widgets twice — the controller owns it now, both parameters are gone.
    - `[low]` `[patch]` A comment line has 122 characters — rewritten; no line this run wrote is longer than 120.
    - `[low]` `[patch]` `scrollToEnd` says "as a trackpad does" but sends a mouse wheel step — the doc says so now.
  - Edge case hunter:
    - `[low]` `[reject]` A project switch while the user drags the scroll bar: the next move jumps back to the old offset — it takes a drag in Settings at the moment another window switches the project, and the fix is a guard in the shared scroll bar.
    - `[low]` `[reject]` Rows at General's end (Custom command, author fact) go with a project switch, so the kept offset may be clamped — true and as before this run; it takes an unfinished edit at the end of the page.
    - `[low]` `[reject]` "It stays the same page" is not literally true, General is built anew and loses text not yet written — true and as before this run. `a tab, page or project switch starts the Editor's Custom choice …` holds it on purpose; text in a field is lost only when a project opens in the middle of typing.
  - Verification gaps:
    - `[low]` `[patch]` No test that a scrolled page stays where it is when a setting on it changes — added (the "own email" switch near the end of the Project tab).
    - `[low]` `[patch]` No test of the way back from a scrolled Immutable commits page — the same gap as the blind hunter's third finding, the same test.
    - `[false]` `[reject]` The plan has no witnesses and no results yet — about the plan file; both are written at Finalize.
    - `[low]` `[reject]` The scroll bar shows for a moment — the same as the blind hunter's fifth finding.
  - Intent alignment:
    - `[low]` `[patch]` The Immutable commits test checks only the upper edge — the same as the blind hunter's sixth finding, the same change.
    - `[low]` `[patch]` No test for back, for entry points into an open window, or for coming back from the Config file page — back has one now. An entry point runs the same code. The Config file page replaces the scroll view, so nothing is left to keep.
    - `[false]` `[reject]` The General test passes without the change — it guards the exception and was seen failing without it.
    - `[false]` `[reject]` No record of the red runs, the checks and the result — written at Finalize.
    - `[false]` `[reject]` The project switch is triggered through the session, not a control — the Settings window has no control for it; the project window does that.

## Verification

**Commands:**
- `cargo make test-app test/features/settings` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib/src/features/settings app/test/features/settings` -- expected: 0 changed

**Witnesses** (`app/test/features/settings/settings_window_test.dart`, group "the window's size"; the numbers are the distance from the top of the scrolling body).

Seen failing on the code before the change:

- `at 620 × 420 Immutable commits, opened from its row, shows ‹ and its title`: Expected: be in range from 0 (inclusive) to 231.0 (inclusive), Actual: <-412.0>
- `at 620 × 420 the Project tab is at its top after ⌘[ on Immutable commits scrolled down`: Expected: <12.0>, Actual: <-465.0>
- `at 620 × 420 a tab opens at its top, however far the other one was scrolled`: Expected: <12.0>, Actual: <-465.0>
- `at 620 × 420 another project's tab opens at its top`: Expected: <12.0>, Actual: <-339.0>
- `at 620 × 420 General opens at its top when the project closes on the Project tab`: Expected: <12.0>, Actual: <-465.0>

These two hold what must not change. They pass on the old code and were seen failing with the jump made on every notification:

- `at 620 × 420 a setting changed on a scrolled page leaves the page where it is`: Expected: <-465.0>, Actual: <12.0>
- `at 620 × 420 General keeps its position when the project switches, closes or opens`: Expected: <-1301.0>, Actual: <12.0>. An earlier version of this test also failed with a jump on every change of the page but no exception for General.

**Results:**

- `cargo make test-app test/features/settings`: 206 passed
- `cargo make test-app test/app/app_window_coordinator_test.dart`: 35 passed
- `cargo make test-app test/widgetbook/catalogue_windows_test.dart`: 19 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed app/lib/src/features/settings app/test/features/settings`: 27 files, 0 changed
- The running catalogue, in a copy with its own bundle id and home folder, through Marionette: with General scrolled to its end the project's tab opens at Remotes, and with that tab scrolled to its end Immutable commits opens with ‹ and its title in view (620 × 740, night).
- Not run, by the gate rule: the full gate. No Rust file and no other Dart package changed.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`3397c4aa5c082b924e00c001e0fd3c8b0cb4c5f4`): each tab and page of the Settings window opens at its top, so Immutable commits shows its title and ‹.

**Summary:** The fault was there as described. The controller of the window's content sees every change of the shown page and now sends the body to its top on it. General is the exception: it keeps its position when a project opens, closes or switches, as before.

**Files changed:**
- `app/lib/src/features/settings/settings_window.dart` -- the controller owns the body's scroll position and starts it over when another tab, page or project's settings show.
- `app/test/features/settings/settings_window_test.dart` -- seven new tests at 620 × 420; `scrollToEnd` taken out of `visitAll`.

**Review:** four lenses, 23 findings. Twelve were patched, in nine entries, all low: four docs and comments, the owner of the scroll controller, and the tests. Nothing was deferred. Eleven were rejected, each with its reason in the Review Triage Log: General's position after its config file, the scroll bar that shows for a moment (twice), a project switch during a drag, rows that go with the project, unwritten text on General, the General test (twice), the plan's state at review time (twice), and the trigger of the project switch. Follow-up review recommended: false (patched entries: high 0, medium 0, low 9).

**Residual risk:** Going back from Immutable commits shows the Project tab from its top, not at the row that was clicked. That follows from the item's "start at the top"; if it bothers Ralph, a remembered position per tab is a small story of its own.
