---
title: 'Story 14.121 closing run: a push that went nowhere keeps the project open, the rows stand still when the note below them goes'
type: bugfix
ticket: ''
created: '2026-12-16'
status: built
baseline_revision: 'd63efe7da23bcdbc521ee5d2e9d54facb245167f'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - _bmad-output/project-context.md
warnings: [multiple-goals]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Two items Story 14.121 deferred. (1) A push from the Push window, also the leave sheet's Retry, that finds jj's default push remotes changed outside the app pushes nothing, but the leave sheet takes its end for a success and lets the project close. (2) With several remotes and the Push window's list scrolled to its end, every tick moves the rows, because the note about remotes that get nothing goes while the dry run is out; the line "Nothing to push" does the same.

**Approach:** (1) Such a push ends as a failure with a reason of its own, so the leave sheet stays open with Keep Open, Retry and Close Anyway, and the next Retry pushes to the remotes the Push window shows now. (2) The note and the line share the room that the notes about signing already keep.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); a new message in the Push window itself; a Retry that pushes to remotes the Push window has not shown yet; room kept for what stands above the rows; any other change of Story 14.121's code.

</intent-contract>

## Implementation Notes

Oneshot: about 60 lines of app code in `app/lib/src/features/sync/` (`push_sheet_model.dart`, `sync_model.dart`, `push_sheet.dart`) and one string, plus their tests in `app/test/features/sync/`.

- Item 1 verified real by reading. `PushSheetModel.push` finds in `_goesElsewhere` that jj would push elsewhere, leaves the pushing state, loads again and returns. Nothing in the sheet says so, and `SyncModel._followSheetPush` ends the operation without a failure.
- Item 2 verified real by reading. `push-empty-remotes` comes from the current command's dry run, `push-nothing` shows only while the sheet is ready. Both stand outside `_KeptHeight`, so the list gets shorter when they go, and a scroll view at its end moves its content then.

Decisions, item 1:

- `PushSheetModel.wentElsewhere` says that the last push sent nothing for this reason. `SyncModel` turns it into a failure with the app's own text (`pushRemotesChanged`), `recorded: false`. The leave sheet then shows what it shows for every failed push: Keep Open, Retry, Close Anyway, and "jj recorded nothing.".
- The text is the same after a first push and after a Retry. The refusal that came before a Retry is no longer the reason why nothing was pushed.
- Such a push counts as a failed one (`_pushHasFailed`), so Retry works after a first push that went elsewhere too. Retry pushes to the new remotes. Pressed while the Push window still reads them, it reads them again, waits until the window shows them, and then pushes there (changed after the review; before, it ended with the same failure).
- The Push window itself gets no new message: its remotes change before the user's eyes, as before. The toast "The push failed: …" comes only while the leave sheet watches, as for a refused push.
- A push pressed before the dry run answered compares `git.push` instead of the remotes (older than this run). If another program wrote the same value there, the text says "changed" too.

Decisions, item 2:

- One `_KeptHeight` holds all notes below the rows, not one each: a note that comes while another goes then uses the same room. The gap of 14 belongs to its note, so a window without notes looks as before.
- The room stays after the notes went, also after a partial push and after a remote was turned off. It is blank space at the end of the list until the window gets another width, as Story 14.121 decided for the notes about signing.

- The footer counts too (added after the review). The footer shows the command only while something is ticked, and a longer command takes more lines. Measured on 2026-12-16 with a throwaway test, 30 rows, the list at its end: an untick that made the command a line shorter moved the rows by 18 px, in the old code as well. An untick that took the command away moved them by 44 px once "Nothing to push" had shown before; in the old code they stood still there, because the line came as new content. `_KeptHeight` now holds the greatest height of the notes and the footer together. The spare room is at the end of the list, and the footer looks as before.

Files: `push_sheet_model.dart`, `sync_model.dart`, `push_sheet.dart` (`app/lib/src/features/sync/`), `leave_operation.dart` (a doc comment), `app_en.arb` and the two generated files, four test files in `app/test/features/sync/`, and in the design system `ConfirmDialog.prompt.md`, `PushDialog.prompt.md` and `readme.md`.

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass

The lenses got the diff without this plan file, because only the edge-case lens may see it.

- verdicts: 37 findings — high 0, medium 5, low 29, false 3, maybe-false 0
- findings (blind-hunter):
  - `[medium]` `[patch]` A quick Retry does nothing while the sheet still reads the new remotes — real: `replanFailed` planned for the old remotes, the load's own plan replaced that one, and the old failure came back. `replanFailed` now loads again while a load reads, seen failing first.
  - `[low]` `[reject]` Retry is a dead end when the new remote needs nothing — real, and wanted since Story 14.121: a Retry that cannot push shows the earlier failure again (test "each Retry while the dry runs find nothing to push …"). The Push window says "Nothing to push". Another text needs a new branch for a rare case.
  - `[low]` `[reject]` "The Push window shows the new ones." is not always true — only until the read ends, or when jj refuses that read. Then the Push window shows jj's reason, and the next Retry gets it as its failure.
  - `[low]` `[reject]` The leave sheet does not say where Retry will push — the text sends the user to the Push window, which names the remotes. Naming them here needs the failure to wait for the read.
  - `[low]` `[reject]` An early push can report a change that did not happen — only when another program writes the same remotes in another form before the dry run answers. Nothing was pushed then either, so staying open is right; only the reason is imprecise.
  - `[low]` `[patch]` The Push window itself says nothing, and a comment claims it does — the comment in `_followSheetPush` is corrected. A message in the window is outside the item ("nothing else"); its remotes change before the user's eyes, as before.
  - `[low]` `[reject]` An early push that jj ends with nothing to send still lets the project close — jj ends that push as a success (exit 0, "Nothing changed."), and a success lets the leave go. It is older than this run and not in the item.
  - `[low]` `[patch]` The design system claims more than the code does — fixed from the code's side: the footer's height is kept too, and the sentences name it.
  - `[low]` `[patch]` The "Nothing to push" test avoids the case that still fails — that case has its own test now and no longer fails.
  - `[low]` `[patch]` The notes have no keys, so the note about signing takes over the node of the note above it — real: its semantics node changed with each tick (27 to 26), and it is a live region. The note is keyed now, seen failing first.
  - `[low]` `[reject]` The kept room stays after a partial push — empty space below the results, seen only by a user who scrolls there. Story 14.121 decided that the room stays until the window gets another width.
  - `[low]` `[reject]` The shared room has no test — separate boxes would keep the rows still too; one box only needs less room. The missing gap without notes is 14 px at the end of the list.
  - `[low]` `[reject]` The app's own sentence shows in mono — the leave sheet shows every reason that way, also the app's own for a refused project. A second style needs the kind of the reason in `SyncFailure`.
  - `[low]` `[reject]` The second sentence of the notification shows only in its tooltip — the visible line has the point: the remotes changed and nothing was pushed.
  - `[low]` `[patch]` The class doc of `PushSheetModel` lacks the new outcome — added to its "Push" point.
- findings (edge-case-hunter):
  - `[medium]` `[patch]` Retry while the reload still reads the remotes — the same defect as the first finding, the same fix.
  - `[low]` `[reject]` `git.push` names no remote, or jj refuses the reload — the Push window shows jj's reason; see the third finding.
  - `[low]` `[reject]` An early push reports changed remotes although only the text of `git.push` changed — see the fifth finding.
  - `[medium]` `[patch]` The last tick removed at the list's end moves the rows — confirmed by measurement: 44 px, and 0 px in the old code. `_KeptHeight` holds the footer's height too, seen failing first.
  - `[low]` `[reject]` Empty room below the results after a partial push — see above.
  - `[low]` `[reject]` The notification outlives the Push window it names — true after Close Anyway. A second, shorter text for this one case is not worth it.
  - `[low]` `[reject]` Unsetting sign-on-push while the window is open leaves the room — rare, and empty space at the end of the list until the window gets another width.
  - `[low]` `[reject]` Claim "the next Retry pushes to the new remotes" fails when there is nothing to push there — see the second finding.
- findings (verification-gap, all under "Other findings"; it filed no gap):
  - `[low]` `[patch]` The failure text can show before it is true — the harm was the Retry without effect, which is fixed; the text itself is early for the length of one read.
  - `[medium]` `[patch]` A Retry during `load()` makes the sheet ready for the old remotes — the same defect as the first finding, the same fix.
  - `[low]` `[patch]` The comment on the rows' keys gives a reason that no longer applies — reworded.
- findings (intent-alignment):
  - `[low]` `[patch]` The first push is tested only through the model — the new host test starts with a first push and reads and clicks the leave sheet.
  - `[false]` `[reject]` The leave sheet runs only on the fake, not on a real worker — what jj reads and sends is shown against a real worker in `remote_sync_test.dart`, with `git.push` changed to `mirror`; the leave sheet only reads the model.
  - `[false]` `[reject]` One press of Retry does not push at once — the item asks that the project does not close as if it had pushed. Push goes only to remotes the window has shown, which is an older rule with its own test.
  - `[low]` `[reject]` The Push window does not explain it — outside the item, see the sixth finding.
  - `[low]` `[patch]` The host test leaves the fake's `git.push` unset although jj's default is upstream — set now, as jj needs it for that default.
  - `[low]` `[reject]` No test covers a refused read after the push — see the third finding.
  - `[low]` `[reject]` An early push with nothing to send counts as no failure — see the seventh finding.
  - `[medium]` `[patch]` A tick can still move the rows through the footer — the same defect as the edge-case lens's, the same fix.
  - `[low]` `[patch]` The "Nothing to push" test starts without a command box — covered by the new footer test.
  - `[low]` `[reject]` The kept room applies without sign-on-push too — intended; empty space at the end of the list.
  - `[false]` `[reject]` The plan has no witnesses, outcomes or result yet — the plan was not finished when the lens read it; this names no defect in the code.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: pass
- `cargo make test-app test/l10n` -- expected: pass
- `cargo make test-app test/widgetbook` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: 0 changed

**Witnesses:**

Item 1, seen failing on the code before the change:

- `leave_sheet_model_test.dart`, `a push that finds jj's default push remotes changed pushes nothing and turns the sheet to its failure; Retry pushes to the new default`, both variants (pressed on a checked command, pressed while the dry runs are out): Expected: (LeavePhase.failed, null), Actual: (LeavePhase.waiting, true). With only `_pushHasFailed = true` taken back: Expected: ['jj git push'], Actual: []
- `leave_sheet_host_test.dart`, `Retry after jj's default push remotes changed pushes nothing and says so; the next Retry pushes there`: Expected: null, Actual: <true> (the answer to the leave)
- `leave_sheet_host_test.dart`, `Retry while the Push window still reads jj's new default push remotes waits for them and pushes there`: Expected: exactly one matching candidate, Actual: Found 0 widgets with text "Waiting for the push to origin…"
- `remote_sync_test.dart`, real worker, `a git.push written while the Push window is open: Push goes only to the remote the window shows`, the new expectation, with `_wentElsewhere = true` taken back: Expected: true, Actual: <false>

Item 2, `push_sheet_test.dart`, group "the notes below the rows", seen failing before their change:

- `in a list scrolled to its end no row moves when a tick takes the note about empty remotes away and the dry run brings it back`: at location ['push-row-bookmark-b0'] is <-1611.0> instead of <-1679.0>
- `in a list scrolled to its end no row moves when a tick takes "Nothing to push" away`: at location ['push-row-bookmark-b0'] is <-1011.0> instead of <-1028.0>
- `in a list scrolled to its end no row moves when an untick takes the command out of the footer`: at location ['push-row-bookmark-b0'] is <-1028.0> instead of <-1072.0>
- `in a list scrolled to its end no row moves when an untick makes the command a line shorter`: at location ['push-row-bookmark-b0'] is <-1072.0> instead of <-1090.0>
- `a tick that takes the note about empty remotes away leaves the note about signing as it is`: Expected: <27>, Actual: <26> (the id of its semantics node)

**Results** (after the review's patches):

- `cargo make test-app test/features/sync test/l10n`: 606 passed
- `cargo make test-app test/widgetbook`: 684 passed
- `cargo make test-app` on the other tests that use the Push window or the leave sheet (five files in `test/app`, `test/features/window`, `projects_window_test.dart`, three files in `test/features/home`, `remote_sync_conformance_test.dart`): 742 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings. A first run found two (a function too long, one too complex), which are fixed.
- `dart format --set-exit-if-changed app/lib/src/features/sync app/lib/src/features/window app/lib/l10n app/test/features/sync app/widgetbook`: 66 files, 0 changed
- The running catalogue, in a copy with its own bundle id and home folder, through Marionette, night: the leave sheet with the new reason in two sentences; the Push window with the notes about signing and with "Nothing to push"; with the list at its end a tick and an untick leave the rows where they are, and the footer looks as before. The new reason was put into the leave sheet's use case for that build only.
- Not run, by the gate rule: the full gate. No Rust file and no other Dart package changed.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`dd9a353d67f0ed8ad9a3658cc2e25d61cbee5320`): a push that finds jj's default push remotes changed ends as a failure in the leave sheet. The project stays open, the sheet says why, and Retry pushes to the new remotes.
2. Fixed (`dd9a353d67f0ed8ad9a3658cc2e25d61cbee5320`): in a list scrolled to its end no tick moves the rows. The note about remotes that get nothing, "Nothing to push" and the footer's command keep their room.

**Summary:** Both faults were there as described. For the first, the sheet's model now says that a push sent nothing for this reason, and the sync model makes a failure of it with the text "jj's default push remotes changed, so nothing was pushed. The Push window shows the new ones.". For the second, everything below the rows shares the room that Story 14.121 gave the notes about signing, and the footer's height is part of it.

**Files changed:**
- `app/lib/src/features/sync/push_sheet_model.dart` -- `wentElsewhere`; such a push counts as failed; a Retry while the remotes are still read reads them again.
- `app/lib/src/features/sync/sync_model.dart` -- how the window's push failed is worked out in `_sheetFailure`, with the new reason.
- `app/lib/src/features/sync/push_sheet.dart` -- all notes below the rows in one `_KeptHeight`, which holds the footer's height too; the note about signing is keyed.
- `app/lib/src/features/window/leave_operation.dart` -- a doc comment.
- `app/lib/l10n/` -- the new text and the generated files.
- `app/test/features/sync/` -- nine new tests and one new expectation in the real worker's test.
- `_bmad-output/implementation-artifacts/design_system/` -- `ConfirmDialog.prompt.md`, `PushDialog.prompt.md` and the change log in `readme.md`. Not published.

**Review:** four lenses, 37 findings, none deferred. Fifteen were patched, in eight entries: two medium (a Retry without effect while the remotes are still read; rows moved by the footer, which this change had made worse in one case) and six low (two comments, a doc, the key of the note about signing, two points in the tests). Twenty-two were rejected, each with its reason in the Review Triage Log. They concern rare cases with an imprecise reason, spare room at the end of the list, the look of the reason, a push that jj itself ends as a success, and messages outside the two items.

**Follow-up review:** recommended, because two medium entries were patched. No lens has read the footer's part in `_KeptHeight` and the two layout builders around the list, which came after the review. They have their own tests and were looked at in the running catalogue, but not while the window's height changes.

**Residual risk:**
- An early push that jj ends with "Nothing changed." still lets the project close, and no message says so. jj counts it as a success.
- When another program writes the same default remotes in another form while the first dry run is out, the reason says "changed" although the remotes are the same.
