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
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [multiple-goals]
deferred:
  - summary: >-
      The first tick in the Push window moves every row below a bookmark the bulk mode skips, because that bookmark's
      explanation and its chip go with the mode.
    evidence: |-
      A deleted bookmark that `jj git push` skips shows "tick it to push it anyway", a sentence of help and the chip
      "Push with --deleted". `PushSheetModel.skippedOn` answers null in the custom mode, and the first tick by hand turns
      the mode custom, so these lines go at once. Measured on 2026-12-16 with a throwaway widget test, a deleted bookmark
      above four others, the list at its top: the rows below moved up by 80 px (230 to 150) in the frame of the tick, so
      the next click can land on another row's checkbox. The code is older than Story 14.121: the story and this run keep
      the room of what stands below the rows, not of lines inside a row.
    location: >-
      app/lib/src/features/sync/push_sheet.dart (_rowSubs), app/lib/src/features/sync/push_sheet_model.dart (skippedOn)
    severity: medium
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.124, item 1.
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
- That holds only after a failure that said the remotes changed (follow-up review). After any other failed push, a Retry during which the window's remotes become others pushes nothing and shows the earlier failure again; the window shows the new remotes, and the next Retry pushes there. When the remotes stay the same, such a Retry waits for the read and pushes.
- The operation the leave sheet waits for takes the window's remotes when the push starts, not when Retry is pressed (follow-up review), so the sheet names the remote that gets the push.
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

### 2026-12-16 — Review pass (follow-up)

The lenses got the diff without the two planning files. `carried` marks a claim the pass above has already judged; the code there still reads the same.

- verdicts: 41 findings — high 0, medium 8, low 28, false 5, maybe-false 0
- findings (blind-hunter):
  - `[medium]` `[patch]` The leave sheet names the wrong remote while a Retry pushes — real: the operation took the window's remotes when Retry was pressed, and the Retry can wait for other ones. The sheet said "Waiting for the push to origin…" while upstream got the push. It takes them when the push starts now, seen failing first.
  - `[medium]` `[patch]` Retry can push to remotes the user never saw — real after another failure than changed remotes: with the window reading its remotes again, a Retry of a push to origin and upstream pushed `jj git push` to a new default `backup`, and nothing had said so. Such a Retry pushes nothing now, seen failing first. After the failure that names the change the user has been told, and the window shows the remotes before the push goes out.
  - `[low]` `[reject]` Retry on the new remotes can also run a tracking nobody asked for — it runs what the Push window's footer shows then, tracking lines included, as Push there does. Asking in the leave sheet needs a new step for a rare case.
  - `[low]` `[reject]` The Retry race is fixed in one order only — real: a read that starts while the Retry already plans drops that plan, and the Retry shows the earlier failure again. Nothing is pushed and the next Retry works; the fix is a loop for a rare overlap.
  - `[low]` `[reject]` An early push can report a change that did not happen — carried: nothing was pushed then either, only the reason is imprecise.
  - `[low]` `[reject]` The reason promises a result before it exists, and no test covers a refused read — carried: true until the read ends, or when jj refuses that read; the window then shows jj's reason.
  - `[low]` `[patch]` `PushDialog.prompt.md` does not describe a push that finds other defaults — one passage added to its "Remotes" point.
  - `[low]` `[patch]` The Retry documentation contradicts itself ("as it ran", "pushes to those") — `ConfirmDialog.prompt.md` and the doc comment of `retryOperation` say now that the window's push runs as the window shows it.
  - `[low]` `[patch]` The doc of `_sheetFailure` leaves out an early push that found nothing to send — named now. That such a push lets the project close is carried: jj ends it as a success.
  - `[low]` `[reject]` The kept room covers more of the footer than its command, and it only grows — real and needed: a tick that takes jj's error text out of the footer must not move the rows either. `PushDialog.prompt.md` says "together with the footer". The cost is empty space at the end of the list until the width changes.
  - `[low]` `[reject]` The whole list builds again on every frame of a window resize — real for a change of height; before, that was only a layout. There are a few dozen rows at most in everyday use, and the fix needs a second way to hand the footer's height down.
  - `[low]` `[patch]` The second new host test does not prove where the push went, and both repeat a helper — the fallback that could hide a missing window is gone, the real push is held and the sheet must name upstream, and the helper stands once.
  - `[low]` `[reject]` The name `wentElsewhere` says the opposite of what happened — the getter's doc says what it means, and it matches the older `_goesElsewhere`. A matter of taste.
- findings (edge-case-hunter):
  - `[medium]` `[patch]` Retry of a push to remotes chosen by hand while a load reads changed remotes pushes to a remote never chosen — the same defect as the second finding, the same fix; the new test has this case.
  - `[low]` `[reject]` A newer load during the Retry's own load ends the Retry without a push — see the fourth finding.
  - `[medium]` `[patch]` The operation keeps the old remotes — the same defect as the first finding, the same fix.
  - `[low]` `[reject]` Every Retry repeats "remotes changed" when the new remote needs nothing or its dry run is refused — carried: a Retry that cannot push shows the earlier failure, the Push window shows the reason.
  - `[low]` `[reject]` An early push fails although the changed `git.push` names the same remotes — carried, see the fifth finding.
  - `[low]` `[reject]` jj refuses the read after the push — carried, see the sixth finding.
  - `[low]` `[reject]` The notification outlives the Push window it names — carried: true after Close Anyway, not worth a second text.
  - `[low]` `[reject]` Without a leave sheet the press silently sends nothing — carried: the intent excludes a new message in the Push window; its chips change before the user's eyes.
  - `[medium]` `[defer]` The first tick takes the skip lines out of a row, and the rows jump — real and measured, 80 px, but older than this change: `deferred`. The readme entry of this run claimed more than the code does ("a tick moves no row"); it speaks only of the notes and the footer now.
  - `[low]` `[reject]` The list keeps a tall error text's height — see the tenth finding.
  - `[low]` `[reject]` Claim "the next Retry pushes to the remotes the Push window shows now" fails once after a refused read — real: that Retry finds the remotes changed again, says so truthfully and loads, and the one after it pushes. It needs jj to refuse a read right after the push.
- findings (verification-gap):
  - `[low]` `[patch]` No test stops a push while it finds that the default remotes changed — added as a second case of the stop test; seen failing with the check before that branch taken out.
  - `[medium]` `[patch]` The leave sheet can name the wrong remote while a Retry pushes — the same defect as the first finding, the same fix.
  - `[low]` `[patch]` A fallback weakens one assertion — gone, see the twelfth finding.
- findings (intent-alignment):
  - `[low]` `[patch]` A Retry pressed before the window shows the new remotes pushes there in one press, and the test does not show the order — the push goes out only after the window has read and checked the new remotes, and the failure had named the change, so the intent's "never" holds. The test now holds the push and reads the window's remotes and the sheet's sentence meanwhile.
  - `[medium]` `[patch]` The leave sheet's text does not match the state — "Waiting for the push to origin…" is the first finding; "The Push window shows the new ones." during the read is carried.
  - `[medium]` `[patch]` The change of `replanFailed` reaches further than a push that found other remotes — real, the second finding. Where the remotes stay the same, the Retry pushes now instead of failing again; that had no test and has one now.
  - `[low]` `[reject]` An early push judges by the config's text — carried, see the fifth finding.
  - `[false]` `[reject]` The failure also shows in the project's notifications — every failure of a watched push does, and the model test asserts it; nothing goes wrong.
  - `[low]` `[reject]` The footer is outside the named surfaces, and the room is kept without signing too — carried: the intent's problem is that every tick moves the rows, and the footer's command goes with the same tick.
  - `[low]` `[reject]` "Nothing to push" is tested by a tick, not by a dry run that is out, and not together with the signing notes — one condition in one widget takes the line away in both cases; the combination is carried.
  - `[false]` `[reject]` Keep Open and Close Anyway are only listed after this failure — the buttons do not depend on the reason, and other tests in the file press them after a failed push.
  - `[low]` `[reject]` The push from the Push window is started on the model — the defect is in the leave sheet, which the test reads and clicks; the Push button calls that method.
  - `[false]` `[reject]` The host tests do not render the Push window — `push_sheet_test.dart`, "outside the app: Push pushes nothing and shows upstream; the next Push pushes there", taps Push there and reads chips and command.
  - `[low]` `[patch]` The target of the next Retry is only inferred from `chosen` — the sheet's sentence names it now while the push is held.
  - `[low]` `[reject]` The real worker's test covers the checked path only and pushes twice instead of pressing Retry — what jj reads and sends is shown there; Retry calls the same `push`. The early path compares a config value.
  - `[false]` `[reject]` No test runs leave sheet, Retry and real worker together — carried.
  - `[false]` `[reject]` The diff does not show the witnesses — they are in this plan, which only the edge-case lens may see.
- witness check (asked for by the dispatch, beside the lenses): each change was taken back and its listed tests run.
  - Every listed test fails on the change it is listed for, with the failure recorded below.
  - `[low]` `[patch]` The reset of `wentElsewhere` by the next push had no entry — its assertion existed; seen failing and listed now.
  - `[medium]` `[patch]` A Retry during a reload after another failure had changed without a test or an entry — the second finding and the third intent finding.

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

Follow-up review. All of the tests above were run again with their change taken back, and each failed as listed. New or added:

- `leave_sheet_host_test.dart`, `Retry while the Push window still reads jj's new default push remotes waits for them and pushes there`, the new expectation while the push is held, on the code before the fix: Expected: exactly one matching candidate, Actual: Found 0 widgets with text "Waiting for the push to upstream…"
- `leave_sheet_model_test.dart`, `Retry while the Push window reads its remotes again after a refused push pushes nothing when they are others now, which nobody has said`, on the code before the fix: Expected: [], Actual: ['jj git push']
- `leave_sheet_model_test.dart`, `Retry while the Push window reads its remotes again after a refused push pushes the same again`, with the load in `replanFailed` taken back: Expected: ['jj git push --remote origin --remote upstream'], Actual: []
- `push_sheet_model_test.dart`, `a stop while the default push remotes are read, which changed: the push never starts, nothing was sent`, with the cancel check after `_goesElsewhere` taken out: Expected: (PushSheetPhase.ready, null, []), Actual: (PushSheetPhase.ready, null, null)
- `remote_sync_test.dart`, real worker, `a git.push written while the Push window is open: Push goes only to the remote the window shows`, with the reset of `_wentElsewhere` in `push` taken back: Expected: false, Actual: <true>

**Results of the follow-up review** (after its patches):

- `cargo make test-app test/features/sync test/l10n`: 609 passed
- `cargo make test-app test/widgetbook`: 684 passed
- `cargo make test-app` on the other tests that use these models (four files in `test/app`, `test/features/home`, `test/features/window`, `projects_window_test.dart`, `settings_remotes_group_test.dart`, `graph_toasts_test.dart`, `remote_sync_conformance_test.dart`): 936 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed app/lib/src/features/sync app/lib/src/features/window app/lib/l10n app/test/features/sync app/widgetbook`: 66 files, 0 changed
- Not looked at in the running app: this pass changes no layout, only which remote an existing sentence names.
- Not run, by the gate rule: the full gate. No Rust file and no other Dart package changed.

**Results of the first pass** (after the review's patches):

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
1. Fixed (`dd9a353d67f0ed8ad9a3658cc2e25d61cbee5320`): a push that finds jj's default push remotes changed ends as a failure in the leave sheet. The project stays open, the sheet says why, and Retry pushes to the new remotes. Corrected in the follow-up review (`55336535025dbda7052cd909060f912d94ec1356`): the sheet names the remotes such a Retry pushes to, and a Retry after any other failure does not go to remotes that changed meanwhile.
2. Fixed (`dd9a353d67f0ed8ad9a3658cc2e25d61cbee5320`): in a list scrolled to its end the rows stand still when the note about remotes that get nothing, "Nothing to push" or the footer's command goes; they keep their room. Lines inside a row that go with the first tick still move the rows below it (deferred).

**Summary:** Both faults were there as described. For the first, the sheet's model now says that a push sent nothing for this reason, and the sync model makes a failure of it with the text "jj's default push remotes changed, so nothing was pushed. The Push window shows the new ones.". For the second, everything below the rows shares the room that Story 14.121 gave the notes about signing, and the footer's height is part of it.

**Files changed:**
- `app/lib/src/features/sync/push_sheet_model.dart` -- `wentElsewhere`; such a push counts as failed; a Retry while the remotes are still read reads them again, and goes to changed remotes only after a failure that said so.
- `app/lib/src/features/sync/sync_model.dart` -- how the window's push failed is worked out in `_sheetFailure`, with the new reason; the operation takes the window's remotes when its push starts.
- `app/lib/src/features/sync/push_sheet.dart` -- all notes below the rows in one `_KeptHeight`, which holds the footer's height too; the note about signing is keyed.
- `app/lib/src/features/window/leave_operation.dart` -- a doc comment.
- `app/lib/l10n/` -- the new text and the generated files.
- `app/test/features/sync/` -- twelve new tests and new expectations in two others, one of them the real worker's.
- `_bmad-output/implementation-artifacts/design_system/` -- `ConfirmDialog.prompt.md`, `PushDialog.prompt.md` and the change log in `readme.md`. Not published.

**Review (follow-up pass):** four lenses, 41 findings. Fifteen were patched, in seven entries: two medium (the leave sheet named the wrong remote while a Retry pushed; a Retry could push to changed remotes nobody had named) and five low (a missing test of a stop, two weak points of a host test, three places in comments and the design system). One medium finding is deferred: the first tick takes the skip lines out of a row, and the rows below it jump. Twenty-five were rejected, each with its reason in the Review Triage Log; about half of them repeat claims the first pass had judged. The others concern a Retry that shows the earlier failure once more in a rare overlap, a tracking the Push window's footer shows, empty room at the end of the list, the cost of resizing the window, a name, and test surfaces that other tests cover.

**Witnesses:** every listed test was run with its change taken back, and each failed as listed. Two changes had no entry and have one now: the reset of `wentElsewhere`, and a Retry during a reload after another failure.

**Review (first pass):** four lenses, 37 findings, none deferred. Fifteen were patched, in eight entries: two medium (a Retry without effect while the remotes are still read; rows moved by the footer, which this change had made worse in one case) and six low (two comments, a doc, the key of the note about signing, two points in the tests). Twenty-two were rejected, each with its reason in the Review Triage Log. They concern rare cases with an imprecise reason, spare room at the end of the list, the look of the reason, a push that jj itself ends as a success, and messages outside the two items.

**Follow-up review:** not recommended. This pass patched no high entry (high 0, medium 2, low 5). The lenses have read the footer's part in `_KeptHeight` and the two layout builders now, and found no wrong layout, only the cost of a rebuild while the window's height changes.

**Verification:** the sync, l10n and widgetbook tests, the other tests that use these models, the analyze step and the format check are green; the numbers are under Verification. The full gate was not run, by the gate rule.

**Residual risk:**
- Once the Push window has read other remotes, Retry pushes to what the window shows, also when the earlier push went to remotes chosen by hand. The leave sheet names them only while it waits. This rule is older than this run.
- A reload that starts while a Retry already plans ends that Retry with the earlier failure, without a push. The next Retry works.
- An early push that jj ends with "Nothing changed." still lets the project close, and no message says so. jj counts it as a success.
- When another program writes the same default remotes in another form while the first dry run is out, the reason says "changed" although the remotes are the same.
