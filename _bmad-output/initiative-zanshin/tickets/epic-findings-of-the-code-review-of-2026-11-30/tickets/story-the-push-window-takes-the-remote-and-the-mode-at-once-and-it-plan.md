---
title: 'The Push window takes the remote and the mode at once, and its ticks come with the first dry run [UI]'
type: feature
ticket: '122'
created: '2026-12-16'
status: built
baseline_revision: '33fe4043d968739f81a9ad28cdcca043ce27435a'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-push-window-takes-the-remote-and-the-mode-at-once-and-it.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      When the dry runs' rows replace the early rows of the Push window, a line that then reads "not sent" is about 2 px
      taller than its early line, so the rows below it move by that much.
    evidence: |-
      Seen in the pictures of the window with two remotes (Night and Paper) that were taken for this story. It is the line
      of a remote that already has the ref. The cause is older than this story, but a change of the remotes now brings the
      early rows back, so the step shows more often. The ticks move nothing.
    location: >-
      app/lib/src/features/sync/push_sheet.dart, _EarlyLine and _RemoteLine
    severity: low
    resolved: >-
      2026-12-17 — fixed (plan-14-122-closing-run, commit 9f116322): the text at the end of a remote's line has the line
      height of the ids, so no row moves when the dry runs' rows come; it is also drawn in weight 500 now, as its style
      asked for.
  - summary: >-
      The design system's render checks fail at random while the Browser pane is hidden, and SKILL.md does not say that the
      pane must be in view.
    evidence: |-
      On 2026-12-17, with the pane hidden, the same page gave 15 failures in one run and 12 entirely different ones in the
      next, most of them in components that had not changed. Measured in that page: no animation frame in 3 s. The same
      checks on the same files in the cached headless Chromium gave 327 passed, 0 failed, in a few seconds
      (chrome-headless-shell --window-size=1600,1000 --virtual-time-budget=900000 --dump-dom on a page that runs
      render_check.js and writes its report into the document). Section E of SKILL.md should name that way, or say that
      the pane must be visible.
    location: >-
      .claude/skills/design-artifacts/SKILL.md, section E
    severity: low
    resolved: >-
      2026-12-17 — fixed (plan-14-122-closing-run, commit d6579aea): section E says that the pane must be in view and
      names a headless Chromium command in real time (render_check.html); the command with virtual time fails at random
      too.
---

<intent-contract>

## Intent

**Traces:** R18 (Push sheet), REQ-01 to REQ-13 of the ticket

**Problem:** Push works before the dry runs answer, but the window does not say what it would push. The remotes, the modes and the checkboxes are locked until all five dry runs are in, and the early rows list everything that differs although `jj git push` may send only a part.

**Approach:** The remotes and the modes can be chosen as soon as the remotes are read, and the footer follows at once. The early rows show the chosen mode's ticks as soon as that mode's dry run has answered, as disabled checkboxes; once all dry runs are in, the real rows with their refusals come and the checkboxes work. After a change of the remotes the same preview starts again for the new remotes.

## Boundaries & Constraints

**Always:**

- The ticks are jj's answer (`revsets.git-push`, tracking, the commit checks). The app never works them out itself. A hand-picked set is the user's own answer and needs no dry run.
- Push is on from the start, and a refusal that the shown command's dry run has reported turns it off, as today.
- A running push, a running fetch and a fix-it lock what they lock today. While the remotes are being read, nothing can be chosen.
- What the window shows once all dry runs have answered stays as it is.
- No row moves sideways or changes its height when the ticks come.
- An early push sends exactly the command that the footer shows, its `jj bookmark track` / `jj tag track` lines and its `--allow-…` flags included.
- Work under the rules of `_bmad-output/project-context.md`. Comments say why; no story, epic or ticket references in them. No new text strings are needed.
- Every server, app or watcher started for a check is stopped again. Never run the normal app bundle (it overwrites Ralph's window frames): use the catalogue or pictures from a temporary widget test.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A click on a row before all dry runs are in; fewer or faster dry runs; cancelling dry runs already sent.
- Ticks, kinds or refusals that the app derives from the bookmark list.
- The Push window's words for a new and a deleted ref: ticket 14.123.
- Publishing to claude.ai (design-artifacts A and B): Ralph's, after the loop. Design changes go to the repo's files only.
- Changes of `_bmad-output/project-context.md`, of `.claude/settings*.json` or of the ticket file.
- Editing files with sed, perl, python or heredocs through Bash, and inline scripts (`python -c`, `node -e`, …): use Read, Edit and Write. Background tasks for tests or checks: run them in the foreground with a raised timeout.
- Commits: the workflow's session commits.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01, 02, 03 | Choose while dry runs are out | Remotes read, no dry run answered; click on `upstream`, then on "All" | Chips are enabled and turn on; the footer reads `jj git push --remote origin --remote upstream`, then the same with `--all`, each in the next frame | No error expected |
| REQ-04 | Early push after these clicks | Click on Push, no dry run answered | jj gets exactly the footer's command | A refusal shows as today over the next dry runs' rows |
| REQ-04 | Early push after a change of the remotes with Allow on | A commit check is allowed; only the new remotes' bare dry run is in and names a ref with that rejection that the old rows did not have | The row is ticked, and the footer and the push carry `--allow-empty-description` | No error expected |
| REQ-05 | Remotes changed before the first answer | `origin` and `upstream` differ in other bookmarks; `upstream` in, `origin` out | Next frame: the rows and lines of `upstream` alone | When jj refused a list: no early rows, as today |
| REQ-05, 08 | Remotes changed after all answers | Rows with ticks; click on `upstream` | Early rows of the new remotes, places empty, after 300 ms the Skeleton; the footer keeps allow flags, hand-picked names and tracking of remotes still chosen | No error expected |
| REQ-06 | Old remotes' dry runs answer late | Remotes changed while all dry runs are out, then the old ones answer | No tick, row or refusal of theirs shows | A late refusal is dropped too |
| REQ-07, 08, 09 | Only the chosen mode's dry run is in | It names one of four early rows | One ticked and three empty checkboxes, all disabled; no Skeleton in their places; all four rows stay where they are | A thrown refusal of it shows once all are in |
| REQ-07 | That dry run skips a row for a commit check that is not allowed | Same | The row is not ticked | The refusal shows with REQ-12 |
| REQ-10 | Another mode while only the bare dry run is in | "All" chosen | Skeletons in the checkbox places at once when they already showed; All's ticks when its dry run answers; back to bare: its ticks at once | No error expected |
| REQ-11 | One dry run still out | Click on a checkbox of an early row | Nothing changes, the command stays | No error expected |
| REQ-12 | That dry run answers | Same window | jj's rows with kinds and refusals; a click ticks a row | When the dry runs fail: jj's text, no rows, as today |
| REQ-01, 02 | Locked as today | Push runs; a fix-it runs; the remotes are being read; a partial push is done | Remote and mode chips are off | No error expected |
| REQ-02 | Retry of the leave sheet | The mode changes while its re-plan runs | `replanFailed` answers false: nothing is pushed in place of the failed push | No error expected |
| REQ-13 | Design system | Push cards and UI kit, Night and Paper | They show and describe the above | No console error |

</intent-contract>

## Code Map

App (all under `app/`):

- `lib/src/features/sync/push_sheet_model.dart` -- the sheet's model. `toggleRemote` (417) and `setMode` (534) return while `_busy` (311); `_replan` (877) sends lists, four bulk dry runs and the change's dry run together and applies them together in `_applyPlans` (982); `_planModes` (941) waits for all four; `_readRefs` (911) drops a list read whose plan was replaced; `_planned` (102) drives `earlyRows`, `empty` and `_readRefs`; `_takeRemotes` (767) changes `_chosen` after a load; `_neededAllows` (314) and `tracks` (259), `_customNames` (869) build the command from `_rows`; `replanFailed` (661). Class doc 22–57 and `PushSheetPhase.loading` (1213) say "nothing can be chosen".
- `lib/src/features/sync/push_sheet.dart` -- the window. `_PushSheetState` (49) owns the 300 ms timer, passed as `skeletons` through `_SheetWindow` (161), `_Body` (398), `_Rows` (572) to `_EarlyRow` (759) and `_EarlyLine` (788). `_RemoteChip` (371) and `_BulkChip` (731) use `model.ready`. `_Row` (847) shows how a row's checkbox is labelled. `ZsCheckbox` is exactly `box.side` wide and high, so it fits the place.
- `lib/src/features/sync/push_early_rows.dart` -- `pushEarlyRows` / `pushRowOrder`; reuse, do not change.
- `lib/src/features/sync/sync_model.dart` -- uses `sheet.chosen`, `replanFailed`; no change expected.
- `test/helpers/fake_remote_sync.dart` -- runs dry runs one after the other as the worker does; `dryRunGate` (112) is read when a dry run's turn comes (284). `changesGates` (39) is the pattern for gates per call.
- `test/features/sync/push_sheet_test.dart` -- group "before the first dry runs answer" (931) with `opening`, `rows`, `textOf`, `settle`, `answer`; "while a fix-it runs the remote, mode and Allow chips …" (3242); "the notes below the rows" (1734) proves that rows stand still.
- `test/features/sync/push_sheet_model_test.dart` -- `_sheet`, `_refs`, `_answer`, `_plans`; group "before the first dry runs answer" (994); `replanFailed` tests (1236+); "a remote unticked while the dry runs are out …" (1710).
- `test/features/sync/push_sheet_real_worker_test.dart` -- `_Rig.open(waitsForPlans: false)`: the sheet over a real worker, its dry runs just sent.
- `widgetbook/folders/sync.dart` -- `_Sheet` (189) lists the use cases; `_DemoSync.holdsDryRuns` (482, 609) holds the dry runs; `_SheetModel` (1059).

Design system (under `_bmad-output/implementation-artifacts/design_system/`):

- `components/push/PushDialog.jsx` (`waited` 98–101, `fixed` 113, `cmd` 119, `pickBulk` 125, `earlyRow` 172–182, chips 199 and 221, change row 249/256, header comment 73–76), `PushDialog.d.ts` (58, 70–75, 85–90), `PushDialog.prompt.md` (16–19), `push.css` (8–9, comment), `push.card.html` / `push-paper.card.html` (cells 69–72, the `@dsCard` subtitle), `ui_kits/desktop/app.jsx` (421–434, 627–633), `readme.md` (dated entries end at 168; rule at 362), `_ds_bundle.js`, `_ds_manifest.json`.
- `.claude/skills/design-artifacts/` -- `SKILL.md` rules C and E (not A and B); `render_check.js`: step "Push, before the dry runs answer" (123–142; line 134 says nothing can be chosen yet) and the kit's step "push" (285–304).

## Tasks & Acceptance

**Execution** (test first, each behaviour; run it red, keep the assertion line for "Witnesses"):

- [x] `app/test/helpers/fake_remote_sync.dart` -- add gates per dry run, keyed by its log entry (`jj git push --all --dry-run`), in place of `dryRunGate` for that call, as `changesGates` does for a poll -- the tests must let one mode's dry run answer and hold the next.
- [x] `app/test/features/sync/push_sheet_model_test.dart` -- tests for the matrix rows REQ-04 (allow flag), REQ-06, REQ-10 (back to bare), the `replanFailed` row, and: a remote change before the lists are read takes the lists of the first read; the remotes cannot be chosen while they are read -- the model's share.
- [x] `app/lib/src/features/sync/push_sheet_model.dart` -- implement the model part of the Design Notes; update the class doc, `ready`, `earlyRows`, `rows`, `empty` and `PushSheetPhase.loading`.
- [x] `app/test/features/sync/push_sheet_test.dart` -- widget tests for REQ-01 to 05 and 07 to 12 as in the matrix, with clicks on the controls; extend "while a fix-it runs …" only where needed; locked chips while a push runs; the 300 ms wait starts anew after a change of the remotes; adapt an existing test only where a requirement changed its expectation, and say so in Implementation Notes.
- [x] `app/lib/src/features/sync/push_sheet.dart` -- implement the widget part of the Design Notes; update the docs and the WHY comments it makes untrue.
- [x] `app/test/features/sync/push_sheet_real_worker_test.dart` -- a repository where `jj git push` and `jj git push --all` send different refs and where All leaves one listed ref out: click "All" right after the remotes are read, then Push at once; the ticks seen while the dry runs came in name exactly the refs that origin then has.
- [x] `app/widgetbook/folders/sync.dart` -- a use case "The first dry run answered": the bare dry run answers, the others are held.
- [x] Design system files above -- see Design Notes; then bundle, manifest and render checks as in `SKILL.md` C and E, with the new number of checks in `SKILL.md` if it changed.

**Acceptance Criteria:**

- REQ-01, REQ-02: WHEN the remotes are read, the remote and mode chips shall take a click while no dry run has answered.
- REQ-03, REQ-04: WHEN the user then clicks Push or presses ↩, jj shall get the command that the footer shows.
- REQ-07, REQ-08, REQ-09: WHILE only the chosen mode's dry run has answered, every early row shall show a disabled checkbox that is ticked exactly where that dry run sends the ref, and the kind's places shall keep their Skeleton.
- REQ-11, REQ-12: WHEN the last dry run answers, the window shall show the same rows, refusals, notes and footer as before this change.
- WHEN ticks come, no row, name or "from" shall change its position.
- REQ-13: The Push cards and the kit shall render in Night and Paper without a console error, `bundle_check.js` shall report `differing 0, stale hashes 0`, and `render_check.js` shall report `0 failed`.

## Implementation Notes

- No expectation of an existing app test changed. In `push_sheet_test.dart` two local helpers of the 300 ms test (`places`, `from`) moved up into the group, because the new tests need them too.
- A change of the remotes also takes away the refusal (`jj` refused the dry runs) that belonged to the remotes before; the plan did not name it, but it would have stood above rows it says nothing about.
- `fake_remote_sync.dart` also got `bookmarksGate`, which holds the read of the bookmarks, for the test with a remote chosen before the first read answers.
- `sync_model.dart` and `push_early_rows.dart` did not change, as expected.
- Design system, beyond the Design Notes:
  - A bulk chip gives `onSelect(null)` always, not only in the preview. The selection follows `bulk` in both states, so one rule is enough, and the kit can tell a mode from a set picked by hand. Only the kit uses the callback.
  - In the preview a set picked by hand keeps its names in the command and shows its ticks without `ticks`, as in the app. Otherwise the kit's footer would have lost the names after a change of the remotes.
  - `Skeleton.prompt.md` named only the opening as the start of the 300 ms; it now names another choice of remotes too.
  - The kit's toast counts what the chosen mode sends, since a mode can now be pushed before the rows are in.
- Seen in the pictures, not changed: when the rows of the dry runs replace the early rows, a line that then reads "not sent" is about 2 px higher than its early line, so the rows below it move by that much. The ticks move nothing. The cause is older than this change (the early line of a remote that already has the ref).

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

- verdicts: 36 findings — high 0, medium 2, low 30, false 4, maybe-false 0
- The diff for the lenses left out this plan (only the edge-case lens may read it) and the generated `_ds_bundle.js` and `_ds_manifest.json` (compared with their sources by `bundle_check.js`). The patches were applied in the main session: the implementing subagent could only have been resumed in the background, which this run forbids.
- findings, Blind Hunter:
  - `[low]` `[reject]` Hand-picked rows show as not ticked when the dry runs were refused before and the remotes then change — real: failed plans empty `_rows`, so `tickOf` and the command both leave the kept picks out until the next answers. The tick agrees with the command, Push is off, nothing is lost. It needs a refused plan, a hand-picked set and a change of the remotes; a fix adds a third state to `tickOf`.
  - `[low]` `[patch]` Picks that the new remotes already have go once their dry runs answer, while `PushDialog.prompt.md` promises that picks stay — the behaviour is older and right (nothing to send); the sentence now says so.
  - `[low]` `[reject]` A bulk command can keep an `--allow-…` flag that only a row of the earlier remotes needed — real until the mode's dry run answers, without harm: the user allowed that check for every commit, the flag alone sends nothing, and the footer shows it.
  - `[low]` `[patch]` A refusal of the chosen mode's own dry run waits for the other dry runs, and no test records that — the wait is REQ-12 and today's behaviour; the missing test is added ("a refusal of the mode's dry run alone gives no tick; …").
  - `[medium]` `[reject]` Quick clicks on remotes queue five dry runs each, and the last choice waits for them — real in a slow repository, but the ticket itself excludes it: "Out of scope: fewer or faster dry runs", and its notes say that the dry runs already sent end first.
  - `[low]` `[patch]` The 300 ms start with the first rows, `Skeleton.prompt.md` says "from its opening" — the document is corrected.
  - `[low]` `[reject]` A preview without early rows is blank under its heading — real for the length of the dry runs, as at the opening since the early rows exist; the footer says "Checking…". A text for it is a new design decision nobody asked for.
  - `[low]` `[patch]` The document says the checkbox of "Push @ as a new bookmark" is off in every preview, but a ticked one stays ticked after a change of the remotes — the document now says so. Its place in the command is unconditional (`_changeOn` in `request`), and nothing in the preview touches it.
  - `[low]` `[reject]` Design system: with Allow taken back, a ticked @ shows ticked in the preview while the command leaves it out — real in the sample for 1.4 s after four particular clicks; the app unticks @ there. A fix adds a second refusal state to the component.
  - `[low]` `[reject]` Design system: a mode's preview command never carries an allow flag — real in the sample for 0.7 s, and only after Allow and then another remote. The app writes the flag, with a test.
  - `[low]` `[reject]` Design system: a hand-picked set in the preview obeys refusals it cannot know yet — needs sample data that refuses a picked ref on one remote alone; no card and no kit state has it.
  - `[low]` `[patch]` Design system: the mode chips lost their effect for an owner that gives `onSelect` without `onBulk` (three cells of both Push cards) — such an owner gets the keys again; render check added.
  - `[low]` `[defer]` "No row moves" does not hold for the 2 px of a "not sent" line when the final rows come — older cause; in `deferred:`.
- findings, Edge Case Hunter:
  - `[low]` `[reject]` Allow on, another remote, Push before the mode's dry run answers: a flag that only a new row needs is missing, so jj skips that row — real, but exactly the footer's command runs (REQ-04), the case is as old as the early push, and it needs an allowed check that no sent row needed before.
  - `[low]` `[reject]` The same without early rows because jj refused a list — needs a refused list on top of it.
  - `[low]` `[reject]` Hand-picked set after refused dry runs, then another remote — as the first finding of the Blind Hunter.
  - `[medium]` `[reject]` Several remote clicks queue dry runs that cannot be cancelled — as above; the ticket excludes fewer dry runs.
  - `[low]` `[reject]` Design system: @ ticked, Allow taken back, another remote — as above.
  - `[low]` `[patch]` Design system: a mode chosen while @ is ticked leaves @ ticked, so the command names refs and `--change` in place of `--all` — a mode now unticks @, as in the app; render check added.
  - `[low]` `[patch]` Design system: the mode chips of three card cells pick the default set — as above, same fix.
  - `[low]` `[patch]` The start of the 300 ms — as above, same fix.
- findings, Verification Gap Reviewer:
  - `[low]` `[patch]` No test sees that a load which brings a remote nobody chose keeps the dry runs' rows — test added, seen failing with the guard taken out.
  - `[low]` `[patch]` No test sees that the early rows of a new default remote wait for a fresh read of the refs — test added, seen failing with `_refs = null` taken out.
- findings, Intent Alignment Auditor:
  - `[low]` `[reject]` The change row keeps the refusal and the name from the earlier remotes until the new dry runs answer — real. The command of a ticked @ needs both, jj's commit check and the generated name do not depend on the remote, and clearing them would change the row's height twice.
  - `[false]` `[reject]` REQ-06 is tested at the model only — the ticket's verification table asks for a model test.
  - `[low]` `[reject]` The footer can gain a flag without a click — real; a push before it sends what the footer showed (REQ-04). The flag is part of the allowed row's tick.
  - `[false]` `[reject]` An early row is ticked although jj's dry run skipped it for an allowed check — the command carries the flag that makes jj send it, so the tick says what the command does (REQ-07).
  - `[low]` `[reject]` A hand-picked set shows its ticks before any dry run, and the footer can name a pick without an early row — intended: the command names the set. For a ref that already matches, jj has nothing to send.
  - `[low]` `[patch]` No test covers a refusal of the mode's dry run while the others are out — as above, same test.
  - `[low]` `[reject]` Without early rows the first answer has no place to show — as the blank preview above.
  - `[low]` `[reject]` The real-worker test reads the ticks through the model and has one remote — the table asks for a push after a change of the mode; the checkboxes themselves are read in the widget tests.
  - `[low]` `[reject]` The ticket's closing look at a live repository with two remotes has no trace — it is the look of the person who accepts the story; this run must not start the normal app. Pictures and position checks stand in for it. Named under residual risks.
  - `[low]` `[patch]` The start of the 300 ms — as above, same fix.
  - `[false]` `[reject]` The bundle check cannot be judged, as the bundle is missing in the diff — the bundle was left out of the diff on purpose and checked: 78 blocks, `differing 0, stale hashes 0`.
  - `[low]` `[reject]` The kit shows the early ticks of the bare push only — All's ticks in the preview are a render check of the component.
  - `[false]` `[reject]` No render or console result is visible — the checks ran, see the verification notes.

## Design Notes

**Model**

- `choosable`: the remotes are read, and no push, finished push or fix-it stands (`_reading == null && !_pushing && _result == null && _fixing == null`). It guards `toggleRemote` and `setMode` and enables their chips. Checkboxes, change row, Allow, fix-its and the name field keep `ready` / `_busy`.
- One flag replaces `_planned`: the sheet *previews* from the start and again whenever `_chosen` really changes (a click, or a load that brings other defaults), until `_applyPlans`. REQ-11 and REQ-12 treat "the opening or a changed remote" alike, and the old remotes' rows would show false "not sent" lines. While it previews, the public `rows` is empty and `earlyRows` has the rows; the internal `_rows` stays, because the hand-picked names, the tracking and the allow flags of the shown command come from it. `empty` does not count a bulk mode as empty while it previews.
- A re-plan for the same remotes (a new operation, a fix-it, a refused early push) keeps its rows and ticks until all answers are in, as today. Only remote and mode are choosable in it.
- Keep the last read bookmarks and tags, so that a change of the remotes works out the early rows at once: the new read waits behind the dry runs already sent. The lists do not depend on the remotes, and the worker answers reads in the order they were sent, so a read whose plan was replaced still counts. A load that brings other remotes drops the kept lists, as it drops the early rows today.
- Each bulk dry run, while the sheet previews and its plan is still the current one, puts its plan into `_plans` at its answer, marks its mode as answered and notifies. A new `_replan` clears the marks, not `_plans` (the shown command needs the allow flags and the tracking of remotes still chosen until the new answers come). All four are still sent in the same turn, and a failed one still waits for the others.
- `tickOf(key)` → `bool?`: hand-picked → whether the command names it; a bulk mode → `sent(key)` once the mode has answered, else null.
- `_neededAllows` looks at the early rows' keys too while the sheet previews: a ticked row whose commit check is allowed needs its flag in the shown command.
- `replanFailed` remembers the mode and answers false when it changed. Until now the mode could not change during its re-plan.

**Widget**

- `_EarlyRow` shows `ZsCheckbox(value: tick, onChanged: null, …)` with `_Row`'s label and the identifier `push-early-<kind>-<name>-check` when `tickOf` is not null, else the place.
- The 300 ms wait moves from `_PushSheetState` into a small stateful widget that holds the early rows, so that it starts with them and starts anew after a change of the remotes. That removes `skeletons` from `_SheetWindow`, `_Body` and `_Rows`.

**Design system**

- `PushDialog`: remote chips are off only with `busy || done`, bulk chips only with `busy`. In the preview the command is `jj git push`, `--remote …` per remote when they are not the defaults, and the bulk flag. New prop `ticks?: boolean`: the shown command's dry run has answered, so each place shows a disabled `Checkbox` with what the command sends; kinds stay open. In the preview a bulk chip gives `onSelect(null)` and `onBulk(…)`, and without `selected` the selection follows `bulk`, so the choice stays when the rows come. The 300 ms start anew with each preview.
- Kit: the bare dry run answers first (ticks after the Skeletons were visible), the rest later; a remote chip starts the preview again. Cards: one new cell "the first dry run answered", the second cell's "nothing can be chosen yet" goes. `.d.ts`, `.prompt.md`, the header comments, the rule at `readme.md` 362 and one dated `readme.md` entry follow. Render checks: line 134's expectation, chips in the preview, ticks, and the kit's ticks.

**Verify by eye:** pictures of the window (Night and Paper, two remotes) in four states: no answer before and after 300 ms, the chosen mode answered, all answered.

## Verification

**Commands:**

- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: all pass (the fake changed)
- `cargo make test-app test/widgetbook` and `cargo make test-app test/app` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: exit 0
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` -- expected: all pass

**Manual checks (if no CLI):**

- `bundle_check.js` and `render_check.js` as in `SKILL.md` C and E -- `differing 0, stale hashes 0`; `0 failed`; no console error
- The pictures of "Verify by eye" -- one tick next to empty checkboxes, no jump between the states

**Verification notes (2026-12-16/17):**

The full gate and the coverage were not run (gate rule). Each check ran on the final code, except the five extra runs of the real-worker file, which came before the last edit of a doc comment:

- `cargo make test-app test/features/sync` -- 622 passed (602 before the change); the real-worker file ran 5 more times, each 5 passed
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- 52 passed
- `cargo make test-app test/app` -- 211 passed
- `cargo make test-app test/widgetbook` -- 687 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --output=none --set-exit-if-changed app` -- exit 0
- `flutter test` in `packages/zanshin_ui` -- 685 passed, `ds_bundle_test.dart` among them (it reads the design system's files; no Dart in that package changed)
- `bundle_check.js` -- 78 blocks, `differing 0, stale hashes 0`
- `render_check.js` -- `325 passed, 0 failed` (313 before; the number in `SKILL.md` follows)
- Both Push cards and the kit's Push window in Night and Paper -- no console error; the kit's rows keep their position from the first frame to the dry runs' rows; the cards still fit their 3550 px
- Pictures of the window in Night and Paper, two remotes, from a temporary widget test (deleted again): no answer before and after 300 ms, the bare dry run answered, all answered -- one tick next to three empty checkboxes; nothing moves when the Skeletons or the ticks come

**After the review (2026-12-17):**

Before the patches every command above was run again in the main session, with the same results (622, 52, 211 and 687 passed, 0 findings, format exit 0, bundle test 2 passed, `bundle_check.js` 0 and 0, `render_check.js` 325 passed). After the patches, which changed no file in `app/lib`:

- `cargo make test-app test/features/sync` -- 625 passed
- `cargo make test-app test/widgetbook` -- 687 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --output=none --set-exit-if-changed app` -- exit 0
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` -- 2 passed
- `bundle_check.js` -- 78 blocks, `differing 0, stale hashes 0`
- `render_check.js` -- `327 passed, 0 failed`, no console error, in the cached headless Chromium. Two runs in the Browser pane before it gave 15 and 12 failures, different ones each time and most in unchanged components: the pane was hidden, and its page drew no frame in 3 s (see `deferred:`).
- Not run again: `test/app` and the conformance test, as nothing they read changed after their run.

**Witnesses** (each was seen failing without the change):

From the review, with the guarded line taken out for one run:

- "a load that brings a remote nobody chose keeps the rows while its dry runs are out" -- `Expected: (PushSheetPhase.loading, 4, 0)  Actual: (PushSheetPhase.loading, 0, 4)`
- "a load that brings a new default remote lists its early rows from the refs read after it" -- `Expected: empty  Actual: [` (the rows of the old lists)
- "a refusal of the mode's dry run alone gives no tick; its text shows once all dry runs are in" -- with the mode marked as answered too early: `Expected: Set:[null]  Actual: Set:[false]`
- `render_check.js`, run on the component before its patch (325 passed, 2 failed): "Push: an owner that keeps no mode gets the keys a mode picks" -- `got [null,null,null], want [["docs","tag:v1"],["old"],null]`; "Push: a mode unticks @" -- `got true, want false`

`push_sheet_model_test.dart`

- "a mode has its ticks once its own dry run answered; back to the bare push they are there at once" -- `Expected: [false, false, true, true]  Actual: [null, null, null, null]`
- "a dry run for the remotes chosen before that answers late changes nothing" -- `Expected: 'jj git push --remote origin --remote upstream'  Actual: 'jj git push'`; with the check of the plan's number taken out: `Expected: empty`, the ticks of the old remotes showed
- "a dry run for the remotes chosen before that is refused late changes nothing" -- the same command assertion
- "a ticked early row whose commit check is allowed puts its flag into the command that Push sends" -- `Expected: (loading, true, …--allow-empty-description)  Actual: (loading, null, jj git push --remote origin --remote upstream)`
- "a remote chosen before the first read of the refs answers: its early rows come with that read" -- `Expected: ['upstream']  Actual: ['origin']`
- "a load that brings another default remote lists its early rows, and no row of the remotes before" -- `Expected: empty`, four rows of the remotes before
- "a re-plan for the same remotes keeps the rows; a mode chosen in it ticks them as its last plan does" -- `Expected: 'jj git push --all'  Actual: 'jj git push'`
- "a change of the remotes takes the refusal of the dry runs for the remotes before away" -- `Expected: (null, 5, true)  Actual: (ZanshinFfiException(jj.invalid_input: no such remote), 0, true)`
- "neither a remote nor a mode can be chosen while the remotes are read" -- with `_reading == null` taken out: `Expected: false  Actual: <true>`
- "replanFailed answers false when the mode changed while it planned again" -- with the chips open but the mode not remembered: `Expected: false  Actual: <true>`

`push_sheet_test.dart`

- "the mode's dry run ticks what it sends, every other row stays empty; the last one brings the rows, their refusals and the choice" -- `Expected: {'zeta': true, 'docs': false, …}  Actual: {'zeta': null, …}`
- "another mode shows the Skeletons at once until its own dry run answers; back to the bare push its ticks are there" -- `'zeta' is <null> instead of <true>`
- "a change of the remotes lists the refs of the chosen ones in the next frame" -- `at location [1] is 'push-early-bookmark-clash' instead of 'push-early-bookmark-docs'`
- "a change of the remotes starts the 300 ms anew, before the first answer and after all of them" -- `Expected: no matching candidates  Actual: Found 8 widgets with type "ZsSkeleton"`; with only the `ObjectKey` taken out: `Found 12 widgets`
- "names picked by hand stay in the footer and ticked when the remotes change" -- `'zeta' is <null> instead of <true>`
- "no remote and no mode can be chosen while the push runs and once it failed in part" -- `Expected: an object with length of <6>  Actual: []` (the chips were off before the push)
- "another remote, then "All", chosen before any answer: the footer follows each click, and (a click on Push | ↩) sends its command" -- `Expected: 'jj git push --remote origin --remote upstream'  Actual: 'jj git push'`
- "no remote and no mode can be chosen while the remotes are read" passed before the change too. It guards what stays; its twin in the model test was seen failing.

`push_sheet_real_worker_test.dart`

- "All chosen before the first dry runs answer: Push sends it at once, and the ticks that came meanwhile named exactly what origin has then" -- with the old lock on the mode: `Expected: ('jj git push --all', true, 0)  Actual: ('jj git push', true, 0)`

`render_check.js` (run against the old bundle and kit: 312 passed, 13 failed)

- "Push: the remotes and the modes can be chosen, @ not yet" -- `got [true ×8], want [false ×6, true, true]`
- "Push: the shown command's dry run ticks what it sends", "Push: another mode's ticks" -- `got []`; "Push: the kinds wait on, no row moves" -- `got [2,2,3], want [1,1,2]`
- "Push: the mode chosen in the preview stays when the rows come" -- `got "jj git push --bookmark docs", want "jj git push --deleted"`
- "Push: a set picked by hand needs no dry run", "Push: another remote keeps it", "Push: the footer follows the remote and the mode, and Push runs it" -- `got "jj git push"` in each
- "Push: another remote starts the 300 ms anew" -- `got [6,6,6], want [7,0,2]`
- "push: the bare dry run ticks the early rows, disabled", "push: back to the bare push, its ticks at once" -- `got [0,false,true], want [9,true,true]`; "push: All's dry run is out, the Skeletons are back" -- `got [0,0,…], want [0,9,…]`; "push: another remote starts the preview again" -- `got [0,0,…], want [9,0,…]`
- "push: the toast counts what the mode sent before its dry run answered" -- run by hand on the kit page with the count taken back: `"Pushed 4 bookmarks to origin"`, want `"Pushed 9 bookmarks to origin"`

## Auto Run Result

Status: built

**What changed:** The remotes and the modes of the Push window take a click as soon as the remotes are read, and the footer follows at once. The early rows show the ticks of the chosen mode as soon as that mode's dry run has answered, as disabled checkboxes. The kinds, the refusals and the choice of rows come when all dry runs are in. Another choice of remotes starts the same preview again, and an answer for the remotes before changes nothing. Push sends exactly the command that the footer shows.

**Files:**

- `app/lib/src/features/sync/push_sheet_model.dart` -- `choosable` for remotes and modes, the preview that starts again with other remotes, ticks per answered mode, allow flags of the ticked early rows, a Retry that gives up when the mode changed
- `app/lib/src/features/sync/push_sheet.dart` -- chips that use `choosable`, disabled checkboxes in the early rows, the 300 ms wait moved to the early rows
- `app/test/features/sync/push_sheet_model_test.dart`, `push_sheet_test.dart`, `push_sheet_real_worker_test.dart` -- 23 new tests
- `app/test/helpers/fake_remote_sync.dart` -- gates per dry run and for the read of the bookmarks
- `app/widgetbook/folders/sync.dart` -- the use case "The first dry run answered"
- Design system: `PushDialog.jsx` / `.d.ts` / `.prompt.md`, `push.css`, both Push cards, `Skeleton.prompt.md`, `readme.md`, the kit's `app.jsx`, `_ds_bundle.js`, `_ds_manifest.json`
- `.claude/skills/design-artifacts/render_check.js` (14 new checks) and `SKILL.md` (their number)

**Review:** 36 findings of four lenses: 2 medium, 30 low, 4 false. Every finding and its reason stands in the Review Triage Log.

- Patched, all low: three tests for behaviour that no test saw (a load with a remote nobody chose, the early rows of a new default remote, a refusal of the mode's own dry run); in the design system the mode chips for an owner without `onBulk`, and a mode that unticks @; three sentences in `PushDialog.prompt.md` and `Skeleton.prompt.md`.
- Deferred: the 2 px step of a "not sent" line when the final rows come; the render checks that fail at random in a hidden Browser pane.
- Rejected as false: the model test for REQ-06 (the ticket asks for one), the tick of an allowed row (the command carries its flag), the two remarks that the bundle and the render checks show no result (both ran).
- Rejected as out of scope, medium: quick clicks on remotes queue five dry runs each. The ticket excludes fewer dry runs.
- Rejected, low: cases that need several rare steps and last only until the dry runs answer (picks after refused dry runs, flags before the mode's answer, a refused list, a blank preview, the change row's old refusal), four states that only the design system's sample can show, and remarks on what the tests read.

**Follow-up review recommended:** false. Patched entries by verdict: high 0, medium 0.

**Verification:** see the verification notes above. The sync tests (625), the catalogue (687), `test/app` (211), the conformance test (52), the analyze step, the format check, the bundle test, the bundle check (0 and 0) and the render checks (327 passed, 0 failed) are green. The full gate and the coverage were not run (gate rule of the loop); no Rust changed.

**Residual risks:**

- Nobody has looked at the window in the real app with a live repository and two remotes, the ticket's last "Verify" line. Pictures from a widget test and position checks stand in for it.
- In a very slow repository several quick clicks on remotes make the last choice wait for the dry runs of the earlier ones.
