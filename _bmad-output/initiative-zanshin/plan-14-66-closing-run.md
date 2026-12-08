---
title: 'Story 14.66 closing run: VoiceOver hears the age of an operation and of a notification in words'
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: 'cd510b9e23a84a98339ab76b6bbb5114b5f837a8'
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
deferred:
  - summary: >-
      VoiceOver gets only the name, the status and "open" of a project row, not its bookmark, its path and when it was
      last opened.
    evidence: |-
      `_ProjectFace` puts both text lines under `ExcludeSemantics`, and `_rowSemantics` builds the row's value from the
      status and "open" only. Two projects of the same name sound the same. Older than this run. Read in the code, not
      in the running app.
    location: >-
      app/lib/src/features/projects/projects_tree.dart:1367
    severity: low
    resolved: >-
      2026-12-08 — handed on: noted on Story 14.58 (Ralph).
  - summary: >-
      VoiceOver does not get the command line (the `args` tag) that a row of the Undo Timeline shows.
    evidence: |-
      `_OperationTexts` shows `operationArgs(operation)` under `ExcludeSemantics`. The row's label (`_spokenRow`) has the
      description, the age and the workspace only. Older than this run. Read in the code, not in the running app.
    location: >-
      app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart:402
    severity: low
    resolved: >-
      2026-12-08 — handed on: noted on Story 14.58 (Ralph).
---

<intent-contract>

## Intent

**Problem:** Story 14.66 deferred one item. (1) VoiceOver gets the short age ("5m ago", "2h ago", "3d ago") of an operation in the Undo Timeline and of a notification, not words such as "5 minutes ago".

**Approach:** (1) The row label of the Undo Timeline and the time of a notification give VoiceOver the same age in words, for every unit the short age has (minutes, hours, days, weeks, months, years). The screen keeps the short age.

## Boundaries & Constraints

**Always:**
- Work off only this item. The spoken age names the same unit and number as the age on the screen; "now" and "yesterday" stay as they are.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- A change of the text on the screen. An age for VoiceOver where it gets none today (the project rows, the hover previews).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because one function, three new strings and two call sites change.
- **The item is real** for both places: `undoTimelineRow` and `undoTimelineRowWorkspace` get the text of `lastOpenedLabel`, and the footer of a notification has no `semanticsLabel`, or one with the same short text when the message came more than once.
- **The project rows need no change:** VoiceOver gets no age there. The face's texts are under `ExcludeSemantics`, and the row's node has the name, the status and "open" (`_rowSemantics` in `app/lib/src/features/projects/projects_tree.dart`).
- **The hover previews need no change:** `RailPreview` is under `ExcludeSemantics`.
- `spokenLastOpenedLabel` stands beside `lastOpenedLabel` in `app/lib/src/features/projects/relative_time.dart`. Both take the unit and the number from one function (`_relativeTime`), so the spoken age cannot differ from the one on the screen. Two functions instead of a `spoken` argument, because the argument put `lastOpenedLabel` over the analyzer's complexity limit.
- The strings for minutes, hours and days are the graph card's (`spokenMinutesAgo`, `spokenHoursAgo`, `spokenDaysAgo`). New: `spokenWeeksAgo`, `spokenMonthsAgo`, `spokenYearsAgo`.
- The VoiceOver label of an Undo Timeline row moved from the row's `build` to `_spokenRow`, also for the complexity limit.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 12 findings — high 0, medium 0, low 8, false 4, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind-hunter) VoiceOver never hears when a project was last opened — real and older than this change: the row's texts are under `ExcludeSemantics`, and `_rowSemantics` gives only name, status and "open". The intent allows only the short age that VoiceOver gets today.
  - `[low]` `[defer]` (blind-hunter) The label of an Undo Timeline row leaves out the `args` tag that the row shows — real and older than this change; the old label had the same parts. Outside the item.
  - `[low]` `[reject]` (blind-hunter) The spoken time of a repeated message keeps the "·" and is joined in code — older than this change. The search suggestions give VoiceOver the same separator, and a new string for one label adds more than it gains.
  - `[low]` `[patch]` (blind-hunter) The descriptions of `lastOpenedNow` and `lastOpenedYesterday` do not say that VoiceOver speaks them — both descriptions name it now, with the operation and the message. The other `lastOpened…` strings are not spoken and stay.
  - `[low]` `[reject]` (blind-hunter) The name and the file of `spokenLastOpenedLabel` come from the projects, its callers do not — it is the pair of `lastOpenedLabel`, which the same callers use. A rename of both reaches into unrelated code.
  - `[low]` `[reject]` (blind-hunter) `graphRelativeDate` and `graphSpokenRelativeDate` still repeat their thresholds — outside the item, and the tests of both pin the same steps.
  - `[false]` `[reject]` (blind-hunter) The root is decided in two places for one row — both read `operation.rootOp` of the same operation, so they cannot differ.
  - `[false]` `[reject]` (blind-hunter) Two edge-case tests check only the short label — both labels take unit and number from `_relativeTime`, so those cases cover the spoken one too.
  - `[low]` `[reject]` (intent-alignment) Days, weeks, months and years are tested in the function, not through a row — the rows pass the function's text on without a branch on the unit.
  - `[false]` `[reject]` (intent-alignment) The check of the project rows is not recorded in the diff — it is under Implementation Notes; the auditor did not read the plan.
  - `[low]` `[reject]` (intent-alignment) Nothing shows what VoiceOver says in the running app — the widget tests read the semantics tree, which is the level the witness rule asks for. Named as a residual risk.
  - `[false]` `[reject]` (intent-alignment) Some changes go beyond the item's text (a moved function, comments, descriptions, `_spokenRow`) — each follows from the shared function or the analyzer's limits, and none changes behaviour.

## Verification

**Commands:**
- `cargo make test-app test/features/projects test/features/undo_timeline test/features/notifications test/features/graph/graph_card_test.dart test/l10n test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: 0 changed

**Checks run (2026-12-08):**
- `cargo make test-app test/features/projects test/features/undo_timeline test/features/notifications test/features/graph/graph_card_test.dart test/l10n test/architecture test/widgetbook`: 1105 passed
- The command under **Commands**, after the review's patch (two descriptions in the ARB file): 519 passed; analyze and format repeated with the results below
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed
- `flutter gen-l10n` in `app`: the generated files are part of the change
- Not run: the full gate and coverage (gate rule), the Rust checks and the parity oracle (no Rust and no jj verb changed), the running app with VoiceOver

**Witnesses**, each seen failing without its change:
- `undo_timeline_rail_item_test.dart`, "VoiceOver reads each row as one node: description, time in words and workspace; the row shows the short time": expected `operation 2, 2 hours ago`, actual `operation 2, 2h ago`. The row with a workspace was asserted as `operation 1, 1h ago, workspace default` before this run.
- `notifications_rail_item_test.dart`, "VoiceOver gets a message's time in words; the row shows the short time": expected `['Fetched from origin', '3 minutes ago']`, actual `['Fetched from origin', '3m ago']`
- `notifications_rail_item_test.dart`, "in the real fonts, at the narrowest panel, time and count stand whole on one line…": expected label `4 minutes ago · Happened 3 times`, actual `4m ago · Happened 3 times`
- `relative_time_test.dart`, the 13 ages with a unit and the fall-back day, run while the spoken variant still gave the short text: for example expected `1 week ago`, actual `1w ago`

## Auto Run Result

Status: built

**Items**
1. Fixed (d0a8776c). VoiceOver gets the age of an operation in the Undo Timeline and of a notification in words ("5 minutes ago"), also for weeks, months and years. The screen still shows the short age. The project rows needed no change: VoiceOver gets no age there.

**Files changed**
- `app/lib/src/features/projects/relative_time.dart` -- `spokenLastOpenedLabel`; both labels take unit and number from one function
- `app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart` -- the row's VoiceOver label
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- the VoiceOver label of a message's time
- `app/lib/l10n/app_en.arb` and the two generated files -- the strings for weeks, months and years, and descriptions
- `app/test/features/projects/relative_time_test.dart`, `app/test/features/undo_timeline/undo_timeline_rail_item_test.dart`, `app/test/features/notifications/notifications_rail_item_test.dart` -- the tests under Witnesses

**Review:** 12 findings from four lenses; the edge-case and the verification-gap lens had none.
- Patched: 1 low (the descriptions of two strings that VoiceOver speaks now).
- Deferred: 2 low, both older than this run: what VoiceOver gets of a project row, and the command line of an Undo Timeline row.
- Rejected, 9:
  - The "·" in the spoken time of a repeated message: older than this change, and the same as in the search suggestions.
  - The name of the new function: it is the pair of `lastOpenedLabel`.
  - The repeated thresholds in the graph's two functions: outside the item.
  - The root decided in two places: both read the same field.
  - Two edge-case tests for the short label only: both labels share that code.
  - Days to years tested in the function only: the rows pass its text on.
  - The check of the project rows not in the diff: it is in this plan.
  - The running app not checked: the widget tests read the semantics tree.
  - Changes beyond the item's text: none changes behaviour.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 1).

**Verification:** the targeted checks above; all passed.

**Residual risks**
- VoiceOver itself was not heard in the running app.
