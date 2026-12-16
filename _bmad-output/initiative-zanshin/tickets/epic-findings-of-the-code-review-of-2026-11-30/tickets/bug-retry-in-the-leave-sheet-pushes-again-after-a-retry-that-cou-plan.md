---
title: 'Retry in the leave sheet pushes again after a Retry that could not; "Copied" goes with its command; the Push window''s rows stay in their place'
type: bugfix
ticket: '121'
created: '2026-12-16'
status: built
baseline_revision: 'a9b92b6b7f1b323bba328ea348bfdfd8463e6385'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      A push, also the leave sheet's Retry, that finds jj's default push remotes changed outside the app pushes
      nothing, but the project closes as if it had pushed.
    evidence: |-
      Seen on 2026-12-16 with a throwaway test in leave_sheet_model_test.dart: jj refused the push, then the remotes
      became origin and upstream with upstream as the default, then Retry. The result was no push, and the leave sheet
      let the leave go (`([], LeavePhase.waiting, true)`).
      `PushSheetModel.push` finds in `_goesElsewhere` that the command would go to another remote, runs `load()` and
      returns. `SyncModel._followSheetPush` then sees neither a result nor a `pushError` and ends the operation without
      a failure, which the leave sheet takes for success. Older than this change.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart (push), app/lib/src/features/sync/sync_model.dart
      (_followSheetPush)
    severity: medium
    resolved: >-
      2026-12-16 — fixed (plan-14-121-closing-run, commit dd9a353d): such a push ends as a failure in the leave sheet,
      which says why; the project stays open, and Retry pushes to the new remotes.
  - summary: >-
      With several remotes and the Push window's list scrolled to its end, every tick moves the rows, because the note
      about remotes that get nothing goes while the dry run is out.
    evidence: |-
      Measured on 2026-12-16 with a throwaway test in push_sheet_test.dart: 30 rows, two default remotes of which one
      gets nothing, the mode already custom, the list at its end. A tick moved the rows by 86 px (top 133 to 219).
      The notes about signing had the same effect before this change; `_KeptHeight` in push_sheet.dart now holds their
      room. `push-empty-remotes` and "Nothing to push" stand outside it. Older than this change; the ticket names the
      notes about signing only.
    location: >-
      app/lib/src/features/sync/push_sheet.dart (_Body)
    severity: medium
    resolved: >-
      2026-12-16 — fixed (plan-14-121-closing-run, commit dd9a353d): every note below the rows and the footer's command
      keep their room, so no tick moves the rows.
---

<intent-contract>

## Intent

**Traces:** R5, R18

**Problem:** Three small bugs. (1) In the leave sheet, every Retry after one that could not push does nothing. (2) In jj log Configurations, "Copied" can stand beside a command that was not copied. (3) In the Push window, the notes about signing stand above the rows and move them when the dry run answers.

**Approach:** (1) The Push window's model remembers that a push of it failed, so each Retry plans again and pushes once the plan allows it. (2) "Copied" belongs to the copied command and shows only beside that command. (3) The notes about signing go to the end of the Push window's body, and the rows stand still when the notes change.

## Boundaries & Constraints

**Always:**

- The text of the notes about signing does not change, nor when each of them shows (also after a push that failed in part).
- jj's error text (`push-plan-error`, `push-error`) and the note after a push (`push-done-note`) stay above the rows.
- "Copied" ends 1.2 s (`ZsMotion.durCopied`) after the click.
- A Retry repeats only a push that the user pressed in that Push window. In a window in which no push failed, a Retry pushes nothing and ends with the earlier failure, as today.
- After a Retry, jj's text of the refused push does not show in the Push window, as today; it also goes with the user's next choice or a fix-it.
- Comments say why in plain words and name no story, epic, ticket or finding.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour
gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then
make the change. Where a test comes after its change, take the change back for one run of that test and put
it back. The test runs at the level of the defect: a widget test taps or types into the control and reads
the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with
arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in
for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests
under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no
behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No change to a row whose own lines change (a refusal, an untracked note): it still moves the rows below it.
- No change for Story 14.122 (the Push window takes the remote and the mode at once) or Story 14.123 (its words for a new and a deleted ref).
- No publishing to claude.ai: design changes go to the files under `_bmad-output/implementation-artifacts/design_system/` only.
- Edit files with Edit/Write only, never with `sed`, `perl`, `python` or heredocs; no inline scripts. Never change git config.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
`cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This
overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this
run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or
`--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run
`--test it <module>::` to select one former test file) for every touched crate and its dependents'
affected tests, `cargo clippy -p <crate>
--all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema
changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a
jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each
touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for
`packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test
that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for
`app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on
every finding.
Coverage is not measured here: still add the tests a new or changed line needs. Record every
check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, BUG-02 | Two Retries after a refusal | jj refuses the push; Retry while the dry runs fail; Retry while they work | The second Retry plans again and sends exactly one push | First Retry: no push |
| BUG-01, BUG-02 | The same with rows ticked by hand | Custom mode, `main` ticked and `wip` not | The second Retry sends the same command as the failed push (`--bookmark main`) | The failed plans leave the ticks |
| BUG-03 | Retry that cannot push, twice | The dry runs fail | The leave sheet shows the earlier failure with Retry after each | No push |
| BUG-04 | Partial push, then two Retries | jj recorded the push in part; first Retry cannot push, second can | The partial result is reported once, the new push once | – |
| – | Retry in a window in which nothing failed | A fresh Push window | No push; the earlier failure shows | As today |
| BUG-05 | Copy | Click Copy | "Copied" for 1.2 s beside the copied command | – |
| BUG-06 | Another command within 1.2 s | Another configuration selected, or a rule edited | "Copy" at once | – |
| BUG-07, BUG-08 | The dry run answers | Sign-on-push set, with and without skipped commits; a row ticked afterwards | Every row has the same top before and after each answer, from the first frame on | – |
| BUG-08 | The list is scrolled to its end | More rows than fit; a row ticked; the notes get shorter, then longer | The rows on screen do not move | – |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/push_sheet_model.dart` -- `replanFailed` (guard on `phase == done || _pushError != null`, then sets `_result` and `_pushError` to null: the cause); `_pushErrorOutdated` with its getter `pushError` and its writers `toggleRemote`, `_chose`, `_fix`, `_pushFailed`; `_pushEnded` (partial push); `push()`; `_applyPlans` (`_custom.removeWhere` drops every tick when the plans failed, as `_rows` is then empty); class doc lines 46–54.
- `app/lib/src/features/sync/sync_model.dart` -- `retryOperation`, `_pushAgain`, `_followSheetPush`: read only. A Retry that cannot push already ends with the earlier failure; `_sheetOperation` already keeps a second Retry out while one runs.
- `app/lib/src/features/sync/leave_sheet_model.dart` -- `retry()`: read only.
- `app/lib/src/features/sync/push_sheet.dart` -- `_Body` (the Column with the notes, `_Rows`, `_ChangeRow`, `push-empty-remotes`, `_NothingToPush`), `_SigningNote`, `_SkippedCommits`, `_Note`; `_SheetWindow` holds the `SingleChildScrollView`.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- `_copiedTimer`, `_copied`, `_copy`; `_CountRow` shows the link. The command comes from `_preview()` and reaches `_CountRow` as `command`.
- `app/test/features/sync/leave_sheet_model_test.dart` -- `_Rig.holdWindowPush`, `_settle`, `_rejected`, `_pushed`, `_refused`; the Retry tests from line 334 on.
- `app/test/features/sync/sync_model_test.dart` -- line 2107: "A sheet with nothing failed cannot retry" must stay green.
- `app/test/features/sync/push_sheet_test.dart` -- `open`, `_id`, `_bare`, `unsigned`; the signing tests from line 1621 on. `FakeRemoteSync.dryRunGate` holds the dry runs; early rows have the identifier `push-early-bookmark-<name>`, the dry run's rows `push-row-bookmark-<name>`.
- `app/test/features/graph/revset_configs/revset_configs_window_test.dart` -- line 231: the Copy test; `_Rig.tap`, `_Rig.type` (each pumps 80 ms), `_mine` (c1) and `_lena` (c2).
- `app/widgetbook/folders/sync.dart` -- use case "Sign-on-push skips immutable" for the check by eye; no change expected.
- `_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md`, `_bmad-output/implementation-artifacts/design_system/readme.md` -- neither mentions signing; `PushDialog.jsx` has no such notes.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/sync/leave_sheet_model_test.dart` -- write the tests of the matrix rows BUG-01 to BUG-04 (refused push, push ticked by hand, partial push) and see them fail -- the defect shows in the leave sheet.
- [x] `app/lib/src/features/sync/push_sheet_model.dart` -- replace `_pushErrorOutdated` by one flag that a push of this sheet failed (set where a push is refused or ends in part; never for a closed handle); `replanFailed` asks the flag and that no push runs and the sheet does not leave; choices and fix-its set `_pushError` to null. `_applyPlans` drops ticks only when plans came. Update the docs of the class and of `replanFailed` -- every Retry plans again, and a failed plan does not change what the next one pushes.
- [x] `app/test/features/graph/revset_configs/revset_configs_window_test.dart` -- extend or add widget tests for BUG-05 and BUG-06 (another configuration, an edited rule, and the 1.2 s) and see them fail.
- [x] `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- keep the copied command in place of the flag; `_CountRow` compares it with `command`.
- [x] `app/test/features/sync/push_sheet_test.dart` -- write the widget tests for BUG-07 and BUG-08, the scrolled list included, and see them fail; check in one test that the notes stand below the rows and the change row and that jj's error text stays above.
- [x] `app/lib/src/features/sync/push_sheet.dart` -- move both notes about signing to the end of `_Body`'s Column, in one private widget that keeps the greatest height it had at its width; update the doc of `_Body`.
- [x] `_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md`, `_bmad-output/implementation-artifacts/design_system/readme.md` -- a bullet on the notes about signing (what they say, where they stand, why) and a dated Sync line -- BUG-09.

**Acceptance Criteria:**

- BUG-07: The notes about signing shall stand below the rows and below "Push @ as a new bookmark".
- BUG-09: The design system's files shall describe where the notes about signing stand.
- BUG-10: WHEN the test suite runs, the new regression tests shall fail without the fix and pass with it.
- BUG-11: IF a reproduction passes on current code, THEN the run's result shall record the proof.

## Implementation Notes

- **Retry.** The flag is `_pushHasFailed`. `pushError` is now the field itself, as choices and fix-its clear it.
- **One condition more than the plan asks for.** `replanFailed` also answers false while failed plans hide a ticked row (`_custom.every(_rows.contains)`). The ticks now survive failed plans, and the change row has a dry run of its own. If the plans of the modes failed and the change's dry run worked, a Retry would have pushed only `--change @`, which the user never pressed.
- **Ticks in the Push window.** They also survive a failed plan that no Retry caused, such as a reload while jj's config is broken. The next plan that works shows them again.
- **A push drops hidden ticks (from the review).** Push runs the command the window shows. `_takeRequest` drops the ticks that failed plans hide, else a later Retry would have pushed those rows too.
- **Notes about signing.** `_SigningNotes` holds both notes, `_KeptHeight` with `_RenderKeptHeight` keeps their height.
- **Below the fold.** At the window's first size (560 × 640), four rows and a refused change row fill the list, so the notes about signing are visible only after scrolling. This follows from the place the plan gives them.
- **Not covered.** `push-empty-remotes` and "Nothing to push" also come and go below the rows. With the list scrolled to its end they can still move the rows; the plan covers the notes about signing only (see `deferred`).

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass

- verdicts: 37 findings — high 0, medium 11, low 17, false 9, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` A Retry can push more than the user pressed Push on: ticks that failed plans hide come back — Reproduced: after a refused `--change @`, the Retry's command was `--bookmark main --bookmark wip --tag v1 --change @`. `push()` now drops hidden ticks (`_takeRequest`).
    - `[medium]` `[patch]` In the same state a valid Retry of `--change @` is always refused — Reproduced (`replanFailed` answered false); the same fix.
    - `[low]` `[patch]` The doc of `replanFailed` promises a check for every missing row — With plans, `_applyPlans` has already dropped such ticks; only failed plans are caught. Doc, comment and test name corrected. That a Retry pushes the rest when a row went is older and right after a partial push.
    - `[low]` `[reject]` Taking back an Allow while the plans are missing leaves a refused row ticked — Real, but it needs a broken `revsets.git-push`, ticks and that chip. The next dry run shows jj's refusal, Push is off, and the user can untick the row. The fix adds a branch.
    - `[low]` `[patch]` No test for ticks that survive a failed plan without a Retry — Test added.
    - `[false]` `[reject]` The flag stays after the user stops a later push, so a Retry starts it again — The user chooses that Retry, and BUG-01 asks that every Retry plans again. Before, it did nothing.
    - `[medium]` `[defer]` The quiet lines still move the rows of a list scrolled to its end — Measured: 86 px with several remotes. Older than this change, and BUG-08 names only the notes about signing.
    - `[low]` `[reject]` The kept room stays as long as the window has the width — An empty area at the end of the list, seen only by scrolling there. Giving it back on a choice would move the rows again. Nothing asks the widget for its dry layout or intrinsic height.
    - `[low]` `[reject]` The notes about signing can be out of sight when the user presses Push — Ralph's decision in the ticket, taken over a line in the footer.
    - `[low]` `[patch]` "Copied" comes back after A, B, A within 1.2 s; the design system's mock ends it by its timer only — The first part is what BUG-05 says. For the second, `RevsetDialog.prompt.md` and a Sync line in `readme.md` now state the app's rule.
    - `[false]` `[reject]` The new tests never compare the early rows' Skeleton state — The test "for 300 ms the places … are empty, then they show the Skeleton; no row moves" covers it, and the Skeletons stand in fixed boxes.
  - Edge Case Hunter
    - `[medium]` `[patch]` Hidden ticks return with the plans after `--change @` failed — As the first row.
    - `[medium]` `[patch]` `--change @` alone is never retried while the plans fail — As the second row.
    - `[low]` `[reject]` An Allow taken back while the plans are missing — As the Blind Hunter's row.
    - `[medium]` `[defer]` `git.push` changed outside the app before a Retry: nothing is pushed and the project closes — Reproduced with a throwaway test. Older than this change.
    - `[medium]` `[defer]` `push-empty-remotes` or "Nothing to push" goes and the rows move — As the Blind Hunter's row.
    - `[medium]` `[patch]` The claim "a failed plan does not change what the next one pushes" does not hold after a push made in between — As the first row.
  - Verification Gap Reviewer
    - `[low]` `[patch]` No test that a Retry after a partial push of ticked rows pushes the rest — Test added, seen red with the removal in `_applyPlans` taken out.
    - `[low]` `[patch]` No test that the notes about signing stay away without sign-on-push — Test added, seen red with another condition.
    - `[low]` `[patch]` The kept height is not tested at a second width — Test added, seen red without the reset.
    - `[low]` `[reject]` A taken-back Allow can leave its tick — As the Blind Hunter's row.
    - `[medium]` `[defer]` A Retry can let the project close without a push — As the Edge Case Hunter's row.
  - Intent Alignment Auditor
    - `[false]` `[reject]` After a failed Retry the Push window no longer shows the earlier failure — As before this change; BUG-03 names the leave sheet.
    - `[medium]` `[patch]` The kept ticks reach every re-plan, and the window's own Push can send the change alone — That command is the one the window shows. What was wrong is the later Retry, fixed as in the first row; the test without a Retry is added.
    - `[low]` `[patch]` Doc and behaviour of `replanFailed` differ — As the Blind Hunter's row.
    - `[low]` `[patch]` The tests repeat a Retry only while the dry runs throw — The test now also runs with dry runs that find nothing to push.
    - `[false]` `[reject]` A Retry after a failed, then a stopped push now pushes — As the Blind Hunter's row on the flag.
    - `[false]` `[reject]` A Retry while another push of the window runs does nothing — That keeps BUG-02, one push; unchanged.
    - `[false]` `[reject]` The Retry button itself is not tapped in the new tests — The ticket asks for model tests; the button calls `retry()`, unchanged.
    - `[false]` `[reject]` Going back to the copied command shows "Copied" again — BUG-05 asks for it.
    - `[false]` `[reject]` "At once" is read after 80 ms — The build compares the label with the shown command, so both change in one frame.
    - `[low]` `[reject]` Empty room stays below shorter notes — As the Blind Hunter's row.
    - `[medium]` `[defer]` `push-empty-remotes` can still move rows — As the Blind Hunter's row. `push-plan-error` above the rows is the ticket's invariant.
    - `[low]` `[patch]` The reset for another width has no test — As the Verification Gap Reviewer's row.
    - `[low]` `[reject]` The order test leaves out `push-plan-error` — Its line in `_Body` did not change, and without plans there are no rows below it to compare with.
    - `[low]` `[reject]` Nothing shows the check in the real window — Widget tests measure every frame at the window's size, and the catalogue was looked at. Named under residual risks.
    - `[false]` `[reject]` Only Markdown changed in the design system — BUG-09 asks for a description.

## Design Notes

- **Risk.** The ticket says low; this plan says medium, because a wrong Retry would push to a remote twice, or push something the user did not choose.
- **Retry flag, not "always plan".** A Push window opened after the failure has its own preselection that the user never pressed Push on, so `replanFailed` must still refuse there. The flag needs no reset: a full success closes the sheet, and every later Retry repeats a push the user pressed in it.
- **Ticks.** Without plans the rows are unknown, not gone. `_custom` may keep names that no row shows: the command, `sent` and `empty` go over `_rows` only.
- **Notes last.** They come after `push-empty-remotes` and "Nothing to push", so the room they keep is at the end of the list, where it shows as nothing.
- **Why the notes keep their height.** A scroll view clamps its offset in the same layout in which its content gets shorter. With the list scrolled to its end, the rows would jump by what the notes lost: on a choice (`signPlan` turns null, the second note goes) and on an answer. A small `RenderProxyBox` that never gets shorter than it was at the same width prevents that:

```dart
void performLayout() {
  if (constraints.maxWidth != _width) { _width = constraints.maxWidth; _tallest = 0; }
  child!.layout(constraints, parentUsesSize: true);
  _tallest = math.max(_tallest, child!.size.height);
  size = constraints.constrain(Size(child!.size.width, _tallest));
}
```

- **Design system.** `PushDialog.jsx` has no notes about signing, and the ticket asks for a description only. The bullet says that the component has none, as the bullet on jj's diagrams does.

## Verification

**Commands:**

- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/features/graph/revset_configs` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed <each changed Dart file>` (from `app/`) -- expected: nothing changed

**Manual checks (if no CLI):**

- Catalogue (`flutter run -d macos -t widgetbook/main.dart` in `app/`), use case "Sign-on-push skips immutable": the notes stand below the rows and below the change row, in the paper and the night theme.
- `bundle_check.js` and `render_check.js` of the skill `design-artifacts` on `design-system-preview`: no difference, no failure.

### Verification Notes

Run on the finished code after the review's patches, 2026-12-16:

- `cargo make test-app test/features/sync`: 590 passed, 0 failed.
- `cargo make test-app test/features/graph/revset_configs`: 59 passed, 0 failed.
- `cargo make test-app test/widgetbook` (the catalogue and its match with the design system): 684 passed, 0 failed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on the seven changed Dart files: nothing changed.

Run before the review's patches, which changed neither `push_sheet.dart` nor any file that the two scripts read:

- Catalogue, use case "Sign-on-push skips immutable", paper and night: both notes stand below the rows and below "Push @ as a new bookmark"; no runtime errors.
- `bundle_check.js`: 78 blocks, differing 0, stale hashes 0.
- `render_check.js`: 313 passed, 0 failed.

The full gate did not run, as the gate rule says.

**Witnesses**

`leave_sheet_model_test.dart`, seen without the change in `push_sheet_model.dart`:

- "Retry after a Retry that could not plan plans again and pushes the same push once: a push that jj refused": `Expected: ['jj git push'] Actual: []`
- "… once: a refused push of rows ticked by hand": `Expected: ['jj git push --bookmark main'] Actual: []`. The same failure with the flag in place but the ticks dropped after failed plans.
- "… once: a push that jj recorded in part": `Expected: ['jj git push'] Actual: []`
- "each Retry while jj refuses the dry runs plans again, pushes nothing and shows the earlier failure again": `Expected: contains 'jj git push --dry-run' Actual: [] … Retry 2 plans`
- "each Retry while the dry runs find nothing to push plans again, …": the same failure, with the old guard put back.
- "Retry after a push of rows ticked by hand that jj recorded in part pushes the rows still to push": `Expected: ['jj git push --bookmark wip'] Actual: []`, with the removal of ticks in `_applyPlans` taken out. It passes on the code before this change: it pins what the new condition leans on.

`push_sheet_model_test.dart`, seen without the change in `push_sheet_model.dart`:

- "replanFailed answers false while failed dry runs hide rows ticked by hand: the change alone was not pushed": `Expected: false Actual: <true>`
- "a re-plan whose dry runs fail hides the rows, and the next one shows them with the same ticks": `Expected: 'jj git push --tag v1' Actual: 'jj git push'`
- "a Retry repeats the command the window showed, without the ticks that failed dry runs hid then", without the removal in `_takeRequest`: while the plans fail `(false, jj git push --change @ …)` instead of `(true, …)`; with plans again `(true, jj git push --bookmark main --bookmark wip --tag v1 --change @ …)` instead of `(true, jj git push --change @ …)`

`revset_configs_window_test.dart`, seen without the change in `revset_configs_window.dart`:

- "\"Copied\" goes at once when another configuration gives the preview another command": `Expected: no matching candidates Actual: Found 1 widget with text "Copied"`
- "\"Copied\" goes at once when an edited rule gives the preview another command": the same failure.

`push_sheet_test.dart`, group "the notes about signing are last", seen without the change in `push_sheet.dart`:

- "no row moves from the first frame on when the dry runs answer, also after a tick (0 commits stay unsigned)": `at location ['push-row-bookmark-b0'] is <201.0> instead of <218.0>`
- "… (3 commits stay unsigned)": `at location ['push-row-bookmark-b0'] is <341.0> instead of <218.0>`
- "in a list scrolled to its end no row moves when the notes get shorter, then longer": `is <-803.0> instead of <-1011.0>`. With the notes moved but without the kept height: `is <-1130.0> instead of <-1253.0>`
- "they stand below the rows and the change row; jj's text and the note after a push stay above": `at location [1] is 'push-signing' instead of 'push-row-bookmark-b0'`
- "the room they keep when they get shorter goes once the window has another width", without the reset in `_RenderKeptHeight`: `Expected: <0> Actual: <123.0>`
- "without revsets.git-sign-on-push there is no note about signing, whatever plan the dry run brings" (outside the group), with a condition that also asks for the plan: `Expected: no matching candidates Actual: Found 1 widget with a semantics identifier`. It passes on the code before this change: it pins when the notes show.

**Already right on the code before this change (BUG-11)**

- BUG-05: "Copied" ends exactly 1.2 s after the click. The existing Copy test, tightened to 1 ms, passed on the code before the change.
- BUG-03, in part: after each Retry that cannot push, the leave sheet showed the earlier failure with Retry and nothing was pushed. What was missing was the new plan on the second Retry (the witness above).

## Auto Run Result

Status: built

**Summary.** All three bugs are fixed.

- **Retry in the leave sheet:** every Retry after a failed push of the Push window plans again, and pushes once when the plan allows it. Before, each Retry after one that could not push did nothing. Ticks set by hand survive dry runs that fail, so the Retry sends the same command.
- **"Copied" in jj log Configurations:** it shows only beside the copied command and goes at once when another command shows.
- **Notes about signing in the Push window:** they come last, below the rows and below "Push @ as a new bookmark". They keep the greatest height they had, so no row moves, also in a list scrolled to its end.

**Files changed**

- `app/lib/src/features/sync/push_sheet_model.dart` — the flag for a failed push, ticks that survive failed dry runs, a push that drops hidden ticks
- `app/lib/src/features/sync/push_sheet.dart` — the notes about signing at the end, with their kept height
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` — the copied command in place of a flag
- `app/test/features/sync/leave_sheet_model_test.dart`, `push_sheet_model_test.dart`, `push_sheet_test.dart`, `app/test/features/graph/revset_configs/revset_configs_window_test.dart` — the regression tests
- `_bmad-output/implementation-artifacts/design_system/` — `components/push/PushDialog.prompt.md`, `components/search/RevsetDialog.prompt.md`, `readme.md`; nothing published

**Review.** Four reviewers, 37 findings. The log above has each one with its reason.

- **Patched, 8 entries (1 medium, 7 low).** The medium one: after dry runs failed and the user pushed only the change, a Retry pushed bookmarks and a tag on top. The low ones: the doc of `replanFailed`, the design files' line about Copy, and five tests.
- **Deferred, 2 entries (both medium, both older than this change).** See `deferred`.
- **Rejected, real but small:** an Allow taken back while the dry runs fail leaves its row ticked (rare, and jj's refusal shows); empty room stays below the notes after they were longer (giving it back would move the rows); the notes about signing can be out of sight (Ralph's decision in the ticket); the order test leaves out `push-plan-error` (its place did not change); the real window was not looked at (residual risk).
- **Rejected, not true:** the flag that stays after a stopped push (BUG-01 asks for it); the Skeleton state not compared (another test does); the Push window's own failure text after a Retry (unchanged); no second push while one runs (BUG-02); the button not tapped (model tests asked for); "Copied" again on the copied command (BUG-05); "at once" read after 80 ms (same frame); only Markdown in the design system (BUG-09).

**Follow-up review:** not recommended. One medium entry was patched, none was high.

**Verification.** Targeted checks only, as the gate rule says: 590 sync tests, 59 tests of jj log Configurations, 684 catalogue tests, 0 analyzer findings, format unchanged. The catalogue was looked at in the paper and the night theme, and the design system's bundle and render checks passed. Details and witnesses are above.

**Proof for what was already right (BUG-11):** "Copied" already ended 1.2 s after the click, and the leave sheet already showed the earlier failure after each Retry that could not push.

**Residual risks**

- The full gate and the coverage did not run; the story loop runs them at its end.
- The Retry tests use the stand-in for jj. No Retry ran against a real remote.
- The Push window was not opened in the real app on a repository with sign-on-push. Widget tests measure the rows in every frame at the window's size instead.
