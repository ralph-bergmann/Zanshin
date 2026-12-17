---
title: 'A tick in the Push window changes only its own row, and a small checkbox creates a bookmark on a second remote [fix] [UI]'
type: bugfix
ticket: '126'
created: '2026-12-17'
status: built
baseline_revision: '25b91e7cc1370b076c50cddb139559bc9f2d8e7c'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-the-push-window-says-beforehand-which-bookmark-a-tick-by-han.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      When git fails at a remote, the note in the Push window's result view shows git's error text twice.
    evidence: |-
      `push_remotes` in `crates/zanshin-jj/src/push.rs` puts the same text into `failure.message` and into the remote's
      `error`, and `_DoneNote` in `app/lib/src/features/sync/push_sheet.dart` prints both. The window did so before
      ticket 126.
    location: >-
      app/lib/src/features/sync/push_sheet.dart, _DoneNote
    severity: low
    resolved: >-
      2026-12-17 — fixed (plan-14-126-closing-run, commit e10f4071): the note shows git's error text once.
---

<intent-contract>

## Intent

**Traces:** R18 (BUG-01 to BUG-34 of the ticket)

**Problem:** With two remotes, the first tick by hand in the Push window takes out of the push a bookmark the user did not touch, because the window knows only one push command and jj refuses to create a named bookmark on a remote once it tracks another one. Two bulk tooltips leave out the deleted bookmarks, and an untracked bookmark that is conflicted on the remote offers "Track", which makes the local one conflicted too.

**Approach:** The window pushes exactly what is ticked: it tracks first where jj needs it and runs one `jj git push` per set of remotes, as one push with one progress, one result, one toast, one Undo and one Redo. A bookmark or tag that does not exist on one of the chosen remotes yet (a *second remote*, defined in the ticket) gets a small checkbox for that remote. The two tooltips say what they leave out, and the conflicted row offers "Fetch".

## Boundaries & Constraints

**Always:**

- The ticket's definition of a *second remote*, its table *Texts* (word for word) and its *Invariants & Boundaries* bind. What the four modes push, and their commands, stay; one set of remotes stays one `jj git push`; a row that is behind or diverged, the Allow chips and the line of a deleted bookmark stay; tracking an equal or older untracked ref stays.
- The `--remote` rule stays: a set equal to jj's default push remotes has no flag, any other set names each remote. The defaults are checked once, before the first push runs.
- No row and no id moves when the user changes a checkbox or when the dry runs answer.
- Matching jj's observable behavior (v0.48.0) is done, not asked.
- What nothing uses afterwards goes, the strings too.
- Texts are short, true and whole. UI strings live in `app_en.arb`; jj's words stay literals with `// l10n-ignore:`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A checkbox for every remote; any publish to claude.ai (Ralph's, after the loop); an Undo of the tracking; a change of `_bmad-output/.../bug-the-push-window-says-beforehand-which-bookmark-a-tick-by-han.md` (the ticket).
- An Undo that takes back an operation that is not this click's push or its signing (see Design Notes, Undo).
- Running the user's normal app bundle. Look at the window in the Widgetbook catalogue or in a picture from a temporary widget test, and stop every server you start.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

`beta` tracks `origin`, has moved, and is new on `upstream`. `docs` and `main` are on both and have moved. Both remotes are chosen and are jj's defaults, unless the row says otherwise.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18, BUG-01, 02, 03 | Open | Mode *As jj git push* | `upstream`'s line of `beta` starts with a small checkbox, off, line dimmed, "will not be pushed"; `jj git push` | — |
| R18, BUG-11, 12, 17, 18 | First tick by hand | Untick `docs` | `beta` ticked, its small checkbox off, no row moved; `jj git push --bookmark main`, then `jj git push --remote origin --bookmark beta` | — |
| R18, BUG-04, 15 | Then the small checkbox | Tick it | `jj bookmark track beta@upstream`, then `jj git push --bookmark beta --bookmark main` | — |
| R18, BUG-02, 11 | *All*, then by hand | Untick `docs` | `--all` with the small checkbox on; it stays on | — |
| R18, BUG-04, 05 | Row off, small on | Untick `beta`, tick its small checkbox | Both off, then both on | — |
| R18, BUG-06 | Commit without description | Allow, then take it back | Disabled; enabled; off and disabled | — |
| R18, BUG-07, 16 | Only `upstream` chosen | `beta` moved; `beta` up to date on `origin`; a bookmark on no remote | One checkbox each; a track line for the first two, none for the third | — |
| R18, BUG-13, 14 | Other remotes | By hand with the small checkbox off; `origin` off, then on again | `beta` unticked, and never created on `upstream` | — |
| R18, BUG-08, 09, 10 | Preview, keyboard, VoiceOver | Early rows, then the dry runs' rows; Tab, Space; semantics | No id moves; each control is reached and read | — |
| R18, BUG-19 | jj refuses the second dry run | Two pushes in the footer | Push off | The footer shows jj's reason |
| R18, BUG-20, 21, 22 | One of two pushes fails or is stopped | First fails; second fails; Stop during the second; then push again | The result per ticked row and remote; the next push sends only the rest | The next push does not run |
| R18, BUG-23 | Leave the project | During the second push: wait, stop, Retry | One entry in the leave sheet; it ends with the last push | — |
| R18, BUG-24, 25, 26 | Two pushes, Undo, Redo | `main` to both, `beta` to `origin` | The toast names no ref beside a remote it did not go to; both undone; both brought back | A foreign operation between the pushes: nothing is undone, and the toast says so |
| R18, BUG-27 | A mode sends a ref to one of two remotes that have it | *As jj git push* | "not sent" on the other line | — |
| R18, BUG-28 | Tooltips | Bookmarks only; with tags | The words of *Texts* | — |
| R18, BUG-29, 30, 31 | Untracked, conflicted on `upstream` | Bookmark; tag | The sentence and "Fetch"; `jj git fetch --remote upstream`, then the rows read again; no Track chip | — |

</intent-contract>

## Code Map

Rust (the dry run must plan what the real track leads to):

- `crates/zanshin-jj/src/push.rs` -- `track_preview` (1046) skips a remote ref that is absent, so a dry run after `beta@upstream` is still refused. jj's rule is `resolve_trackable` in `bookmark_ops.rs` (1150) and `tag_ops.rs` (263): present, or the local ref is present and the remote has a view. Docs: `GitPushArgs::track_bookmarks` (109–119), `repo.rs` (2081), `packages/zanshin_core/lib/src/worker/repo_handle.dart` (932), the comment in the `.fbs` schema if it says the same (then `cargo make codegen`).
- `crates/zanshin-jj/tests/it/push.rs` (553–730) -- the track-preview tests; `a_track_preview_plans_like_a_real_track_first` compares with a real track.
- Read only: `explicit_refusal` (574) and `refused_update` (593). A ref of kind `RemoteUntracked` with no `untracked` is exactly one that is conflicted on the remote: a conflicted local ref is classified before it, an absent one matches.

The sheet's model, `app/lib/src/features/sync/push_sheet_model.dart`:

- State `_custom` (93); `request`, `command`, `tracks` (262–274); `checking`, `checkError`, `emptyRemotes`, `signPlan` (281–302); `_neededAllows`, `_remotesArg`, `_dryRun`, `_currentCheck` (328–362); `toggleRemote` (435), `_takeRemotes` (784); `refOn`, `rejectionOf`, `explicitRefusalOf`, `untrackedOf`, `blockedOf`, `splitOf` (453–512); `tickable`, `sent`, `tickOf`, `toggle`, `setAllow` (515–592); `fetchAndReplan` (603); `push` (619), `replanFailed` (677), `_requestOf` (739), `_goesElsewhere`, `_pushFailed`, `_pushEnded`, `_stoppedAt`, `_takeRequest`, `_push`, `_tracksOf`, `_customNames` (739–912); `_applyPlans` (1035), `_toCustom` (1086), `_recheck` (1154), `_finish` (1189); `PushSplit` (1237), `reachedRemotes` (1245), `_classified` (1251). Its class doc describes all of this and must follow.
- `push_early_rows.dart` -- `PushEarlyRow.lines` per remote; `kind == add` means the ref is not on that remote. Reuse it for the preview; do not change its rules.
- `remote_sync.dart` -- `PushRequest` (`remotes` null = defaults), `fetchCommand(remotes)`, `RemoteSync` (port), `RepoRemoteSync`.

The sheet's widgets, `push_sheet.dart`:

- `_BulkChips` (the tooltip command at 716 uses `model.request.remotes`), `_EarlyRow` (777), `_Row` (815), `_disabledReason`, `_rowSubs`, `_remoteLines` (878–948), `_Refused`, `_fixFor` (954–1028), `_nameHasError` (1384), `_ResultRow` (1388), `_DoneNote` (1429), `_Footer`, `_Command` (1562), `_FooterActions` (1594), `_refusalHelp` (1673), `_RowShell` (1878), `_RemoteLine` (1984), `_Beside` (2043).
- `packages/zanshin_ui/lib/src/controls/zs_checkbox.dart` -- `ZsCheckboxSize.sm` is the 13 px box. Reuse; no change there. `ZsTooltip(message:, cmd:)`, `ZsSkeleton`.

Around the sheet:

- `sync_model.dart` -- `openPush` (496), `_pushAgain`, `_followSheetPush`, `_sheetFailure` (949–1008), `_pushSent` (1257), `_pushed`, `_pushedEntry`, `_undo` (1285–1366), `_pushedNamesAndRemotes`, `_pushedText`, `_summedUpWarnings` (1517–1588). `pushNow` also reports through `_pushed`. The leave sheet (`leave_sheet_model.dart`) reads `SyncModel.operations`; it needs no change while the phase stays `pushing`.
- `app/lib/src/features/graph/graph_actions.dart` -- `GraphUndo`, `GraphRedo` (762–789), `_runRefOrOperation` (1238). `graph_view_model.dart` -- `undoLast`, `redoLast`, `undoOperation` (652–680). The interface at 1565 has other implementers: an optional parameter on the view model's own method leaves it alone. `GraphActions` has eleven implementers: add no method to it.
- `app/lib/l10n/app_en.arb` (push strings 2906–3376) + `flutter gen-l10n` in `app/`, output committed.
- `app/widgetbook/folders/sync.dart` (the Push sheet's states).

Tests: `app/test/features/sync/push_sheet_test.dart` (`open()`; real-font tests use `loadAppFonts`), `push_sheet_model_test.dart`, `push_sheet_real_worker_test.dart`, `sync_model_test.dart`, `leave_sheet_model_test.dart`, `sync_island_test.dart`, `app/test/conformance/remote_sync_conformance_test.dart`, helpers `fake_remote_sync.dart` (`pushRef`, `pushResult`), `push_answers.dart`.

Design system, `_bmad-output/implementation-artifacts/design_system/`: `components/push/{PushDialog.jsx,PushDialog.d.ts,PushDialog.prompt.md,push.css,push.card.html,push-paper.card.html}`, `readme.md`, `_ds_bundle.js` (block + `sourceHashes`), `_ds_manifest.json`; checks `.claude/skills/design-artifacts/{render_check.js,bundle_check.js}`.

## Tasks & Acceptance

**Execution:** (each with its tests first)

- [x] `crates/zanshin-jj/src/push.rs` + `tests/it/push.rs` -- let `track_preview` track what `jj bookmark track` / `jj tag track` would: also an absent remote ref whose local ref is present and whose remote has a view. Extend the real-track comparison to a bookmark and a tag that are new on the second remote. Correct the docs named in the Code Map -- the check must plan the push the footer shows.
- [x] `app/lib/src/features/sync/push_sheet_model.dart` (and a small file beside it if that keeps it readable) -- picks per row and remote, second remotes, tracks, one request per set, check, run, result, again, as Design Notes say. Remove `splitOf`, `PushSplit` and what goes with them.
- [x] `app/lib/src/features/sync/remote_sync.dart`, `app/test/helpers/fake_remote_sync.dart` -- a read of the op log that says how many `jj undo` take back given pushes (Design Notes, Undo).
- [x] `app/lib/src/features/graph/graph_actions.dart`, `graph_view_model.dart` -- an undo and a redo of several steps.
- [x] `app/lib/src/features/sync/sync_model.dart` -- several results per click: toast, warnings, Undo, stop text, failure of the leave sheet's entry.
- [x] `app/lib/src/features/sync/push_sheet.dart` -- the small checkbox with its place, text, tooltip, focus order and semantics; "not sent"; the conflicted row; the footer; the result view with "Push again".
- [x] `app/lib/l10n/app_en.arb` + generated files -- new and changed strings; delete unused ones (likely `pushSheetSplitNote`, `pushFixTrack`, `tipPushFixTrack`, `pushHelpRemoteUntracked`, `pushHelpRemoteUntrackedTag`, `pushHelpNewRemote`, `pushHelpNewRemoteTag`).
- [x] `app/test/...` -- cover every row of the matrix at the level its ticket row names: widget tests tap the controls; `push_sheet_real_worker_test.dart` shows jj's refusal of the plain push by name, the tracks and both pushes for a bookmark and a tag (the remotes hold exactly what was ticked), and two pushes undone and redone; the conformance test holds the new scripted answers against real plans.
- [x] `app/widgetbook/folders/sync.dart` -- the second remote with its small checkbox off and on, and a result of two pushes.
- [x] Design system files -- show and describe the window as the app has it; correct the card "Two remotes, by hand"; new render checks for the small checkbox, its place in the preview, the two commands and the conflicted row; bundle block, hashes and manifest in step. Run `humanizer` on new prose longer than a paragraph.

**Acceptance Criteria:**

Small checkbox

- BUG-01: The line of a second remote shall start with a small checkbox.
- BUG-02: The small checkbox shall be on only if the chosen mode or the user creates the bookmark or tag on that remote.
- BUG-03: The right end of that line shall show the text and the tooltip of the ticket's table *Texts*; the tooltip of an on checkbox shall name the track command only if the footer shows it.
- BUG-04: WHEN the user ticks the small checkbox, the row's checkbox shall be ticked too.
- BUG-05: WHEN the user unticks the row, its small checkboxes shall turn off.
- BUG-06: WHILE a row cannot be ticked, its small checkbox shall be off and disabled.
- BUG-07: IF no chosen remote is a second remote, THEN the row's checkbox shall create the bookmark or tag wherever it is new.
- BUG-08: WHILE the dry runs are out, the line shall keep the place of the small checkbox free.
- BUG-09: The small checkbox shall be the next Tab stop after the row's checkbox and toggle with Space.
- BUG-10: VoiceOver shall read the small checkbox with the bookmark, the remote, its state and the text at the right.

Other rows

- BUG-11: WHEN the user changes a checkbox, every checkbox of the other rows shall keep its state.
- BUG-12: WHEN the user changes a checkbox, every row shall keep its place.
- BUG-13: WHEN the user chooses other remotes, no small checkbox shall turn on for a remote the bookmark was not picked for.
- BUG-14: IF a row was not picked for any remote that is still chosen, THEN its checkbox shall turn off.

Push

- BUG-15: WHEN a push creates a bookmark or tag that tracks another remote, the window shall track it on the new remote first.
- BUG-16: The window shall run no track command for a bookmark or tag that exists on no remote yet.
- BUG-17: WHEN ticked rows go to different sets of remotes, the window shall run one `jj git push` for each set.
- BUG-18: The footer shall show every command of the push in the order in which they run.
- BUG-19: The dry-run check and the notes about signing shall cover every push the footer shows.
- BUG-20: IF a push does not succeed in full, THEN the window shall not run the next one.
- BUG-21: IF one of several pushes fails or is stopped, THEN the window shall show for each ticked row and remote whether it was pushed.
- BUG-22: WHEN the user pushes again or presses Retry after that, the window shall send only what was not pushed.
- BUG-23: The sheet that asks before the project closes shall show and stop the pushes as one push.

After the push

- BUG-24: The toast shall name each bookmark and tag only with the remotes it was pushed to.
- BUG-25: WHEN the user clicks Undo in that toast, Zanshin shall undo every push of that click.
- BUG-26: WHEN the user then clicks Redo, Zanshin shall bring back every push that Undo took back.

Texts, design system, tests

- BUG-27: WHILE a mode leaves a ticked row out on a remote that has an older state of it, that line shall read "not sent".
- BUG-28: The tooltips of *Tracked* and *All* shall read as the table *Texts* says.
- BUG-29: WHILE an untracked bookmark or tag is conflicted on a chosen remote, its row shall show the sentence of the table *Texts*.
- BUG-30: That row shall offer a "Fetch" chip that fetches from that remote and reads the window's rows again.
- BUG-31: No row shall show a "Track" chip, jj's "Refusing to create new remote …" or "Push to one remote at a time".
- BUG-32: The design system's files shall show and describe the window as the app has it.
- BUG-33: WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- BUG-34: IF a reproduction passes on current code, THEN the implementer shall record proof in `## Auto Run Result`.

## Implementation Notes

Decisions that the plan left open:

- **Other remotes:** a newly chosen remote gets the answer "no" for a ticked row that another chosen remote already has. A "no" counts while it is unknown whether the ref is new there. A row that is on no remote yet still goes wherever it is new (BUG-07).
- **A commit that jj refuses on one remote only:** jj checks only the commits that a push adds to a remote, so a mode can send a row to origin and skip it on upstream. A tick in another row keeps that: the mode's "no" is written down where jj refuses the commit, as where it refuses the name, and counts until Allow takes the reason away.
- **Nothing to push** in a choice by hand needs a row that goes somewhere. A row that goes nowhere loses its tick.
- **The note about a remote that gets nothing** is about each push with its own remotes. With several pushes it needs one more string, `pushSheetEmptyPush`: "One of the pushes sends nothing to upstream. jj still runs git push there, which fails, and then that push is not recorded." "Nothing goes to upstream." would be untrue where another push sends something there.
- **Push again and the change:** once jj recorded the first push, which carries the change, its bookmark exists here, and jj refuses to create it again. *Push again* therefore unticks the change and ticks the row of that bookmark for every chosen remote. A remote that has it gets nothing.
- **Push again and the remotes:** when another program changes the remotes while the pushes run or their result shows, *Push again* reads them first. If others are chosen then, the window waits for the user instead of pushing.
- **Failed dry runs:** before the old plans go, the window writes down which second remotes a ticked row was not picked for. While one of several dry runs has no plan, the window shows no sign note and no note on a remote that gets nothing.
- **The remotes in the progress text, the leave sheet and its Retry** are those that a push goes to, in the order of the chosen ones.
- **Disabled small checkbox:** its tooltip is the row's reason. The result view shows only the commands that ran. A refusal's lines always show, so that no row moves.
- **Room at the right:** with several remotes each line keeps room for the widest text that can stand at its right end. The longest move therefore breaks into two rows up to a width of 655 instead of 596.
- **Undo and Redo of several pushes** read the head of the op log between the steps, and stop with a warning when another operation came in. This needed one more string, `toastStepsStopped`: "Stopped after step 1 of 2: another operation came in between." Undo starts only while the click's last operation is still the head of the op log, because the signing of another program's push has the same description as the click's own. A single push is undone as before, without reading the op log.
- The signing of the first push stays after Undo, as after one push. The Undo toast of two pushes names both descriptions, joined with "; ".
- **A refused track** before several pushes behaves as before one: nothing is sent, and the window is ready again with jj's text.
- The catalogue's demo plan now follows jj: the bare push skips a ref that is new on upstream.
- **Design system:** the component's small checkbox has no tooltip while it is disabled, and a set that equals the preselection again is *As jj git push*; the app does both differently. `PushDialog.prompt.md` says so. The UI kit needed no change, because its rows are the same on both remotes.

Found and left alone: when git fails at a remote, the note in the result view shows git's text twice. The bridge puts the same text in `failure.message` and in the remote's `error` (`push.rs`, `push_remotes`), and the window prints both. It did so before this change.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

- verdicts: 58 findings — high 0, medium 18, low 29, false 11, maybe-false 0
- findings:
  - Blind hunter:
    - `[medium]` `[patch]` A tick elsewhere breaks a row that a mode sends to one remote while jj refuses its commit on the other — the commit check runs per remote (`CommitsValidator::new`), and `_toCustom` wrote down no answer for it. Now it does, and that "no" counts while the commit is not allowed.
    - `[low]` `[reject]` A second undo step that throws hides the first — needs another program between the read of the op log and the step; jj's text shows then, and the graph reads the new operation. A branch of its own for that is not worth it.
    - `[medium]` `[patch]` Push again sends nothing after a recorded first push with a typed bookmark name — jj keeps the bookmark, so `--named` is refused. The change now turns into the row of its bookmark.
    - `[low]` `[patch]` "Pushing to …" and the leave sheet name remotes that no push goes to — both read the chosen remotes; now those the pushes go to.
    - `[false]` `[reject]` Push again during a fetch only discards the result — tried with a throwaway test: its dry runs wait for the fetch, as later calls on the handle do, and then the rest is pushed.
    - `[low]` `[reject]` "Only the first push is recorded" can name the wrong one — only when the first push finds nothing to send although its dry run did; a count by position adds code for that alone.
    - `[low]` `[patch]` Undo takes another program's signing with it — it now runs only while the newest operation is still the click's last one.
    - `[low]` `[reject]` Undo's tooltip shows one `jj undo` — the command is right; how often it runs is known only at the click, from the op log.
    - `[low]` `[patch]` `PushDialog.prompt.md` describes another Undo than the app has — text corrected.
    - `[medium]` `[patch]` The fake cannot refuse a commit on one remote, and several branches have no test — fake and tests added (see the gap findings); the test of a throwing second undo step goes with the rejected finding above.
    - `[low]` `[patch]` The sign note counts the other pushes alone while one dry run has no result — no note then.
    - `[low]` `[patch]` A rewritten doc comment keeps a story reference — dropped.
    - `[low]` `[patch]` A doc line of 175 characters — wrapped.
    - `[false]` `[reject]` Design system text names jj v0.46.0 — it says at which version the parameters of `jj git push` were read, and v0.48.0 has the same ones; this change does not touch that statement.
    - `[low]` `[reject]` Each line measures the same fixed texts again — true; some more short texts for each line and build. A cache or a width handed through four widgets is not worth it without a measurement.
  - Edge case hunter:
    - `[medium]` `[patch]` Failed dry runs lose what the user did not pick, and the next plan creates the bookmark on upstream — `_keepPicks()` now runs before every plan goes.
    - `[medium]` `[patch]` After Push again the window says "Nothing was sent" although the first push went through — the stop goes with the result it belongs to.
    - `[low]` `[reject]` A later step of Undo or Redo throws — same as the blind hunter's second finding.
    - `[medium]` `[patch]` A commit check on one remote and a tick elsewhere — same as the blind hunter's first finding.
    - `[low]` `[reject]` Two remotes refuse different commits of one row, and the row names the allowed one — needs two bad commits of which each remote has the other; the fix changes which Allow chip a row shows.
    - `[low]` `[reject]` "Only the first push is recorded" — same as the blind hunter's sixth finding.
    - `[low]` `[reject]` The note after a stopped second push recommends a Fetch and has no button for it — the project window's Fetch does it; git takes a push again that the remote already has.
    - `[low]` `[reject]` After an early push the footer can list other commands than ran — only if the preview and the dry runs disagree about a row; the window read its command from the current choice before this change too.
    - `[low]` `[patch]` Remotes that change while the result shows are not read before Push again — now they are.
    - `[low]` `[reject]` A project left while the result shows does not list the recorded push in its messages — the window showed it, and a single partial push does the same.
    - `[low]` `[patch]` Another program's signing above the head — same as the blind hunter's seventh finding.
    - `[low]` `[reject]` A ticked row that goes to no remote shows its tick until the plans are in — for a moment, only after the remotes changed elsewhere, and no command contains it.
    - `[medium]` `[patch]` Push again with a typed name — same as the blind hunter's third finding.
    - `[low]` `[reject]` A bookmark that is conflicted on two chosen remotes shows the sentence for the first one only — the second one follows once the first is fetched; both at once need lines and ids of their own.
  - Verification gap reviewer (each gap closed with the test it names):
    - `[medium]` `[patch]` Stop during the first of two pushes that comes too late.
    - `[low]` `[patch]` The project closes during the first of two pushes.
    - `[medium]` `[patch]` Two pushes with the change ticked.
    - `[low]` `[patch]` A typed name, and the refusal of the second dry run.
    - `[medium]` `[patch]` A tick elsewhere beside a row whose name jj refuses on one remote.
    - `[medium]` `[patch]` Which of two pushes gets the Allow flag.
    - `[medium]` `[patch]` A commit refused only on the second remote.
    - `[medium]` `[patch]` The first of two pushes refused before the network.
    - `[medium]` `[patch]` Push again beside a pushed row that stays listed.
    - `[medium]` `[patch]` Undo after a second push that signed and then failed.
    - `[low]` `[patch]` The footer after a partial push.
    - `[medium]` `[patch]` A bookmark that tracks upstream before it exists there.
    - `[low]` `[patch]` Other: the doc line of `PushSheet` — same as the blind hunter's.
  - Intent alignment auditor:
    - `[false]` `[reject]` Push again names `main` for both remotes after a failure jj did not record (BUG-22) — jj knows of no push then; git sends nothing to the remote that has it already.
    - `[false]` `[reject]` An operation between the two pushes makes Undo take back neither (BUG-25) — Undo's rule in this app is that it never goes over another operation; the toast says so.
    - `[low]` `[reject]` One sentence for two conflicted remotes (BUG-29) — same as the edge case hunter's last finding.
    - `[false]` `[reject]` jj's text of a refused push goes with the next choice, and the rows move up (BUG-12) — this is how the window worked before: a text that is no longer true goes. No checkbox moves a row by itself.
    - `[false]` `[reject]` The tooltip of a disabled small checkbox is the row's reason (BUG-03) — the table's text asks for a tick that cannot be given there.
    - `[false]` `[reject]` "not sent" also shows where there is nothing to send (BUG-27) — as before this change.
    - `[false]` `[reject]` Texts that the ticket does not have — BUG-20 to BUG-22 need them: the result of several pushes, its stop, and Push again.
    - `[low]` `[reject]` No Fetch button after a stop among several pushes — same as the edge case hunter's.
    - `[low]` `[patch]` No bookmark that is on no remote in the test against a real worker (BUG-16) — added.
    - `[medium]` `[patch]` BUG-11 beside a row whose name jj refuses on one remote — same as the gap finding.
    - `[false]` `[reject]` BUG-12 is tested with a short list — the list is one column without lazy rows, so its length changes nothing.
    - `[medium]` `[patch]` No test has the change row with two pushes — same as the gap finding.
    - `[false]` `[reject]` Redo is not clicked in the toast of the test against a real worker (BUG-26) — the toast's Redo calls `redoLast`, and `graph_toasts_test.dart` clicks it.
    - `[low]` `[patch]` A test title says that the Fetch ends the conflict — title corrected.
    - `[false]` `[reject]` The gate does not run the render checks (BUG-32) — so by design; they ran here.
    - `[low]` `[patch]` `PushDialog.prompt.md` on Undo — same as the blind hunter's.

### 2026-12-17 — Review pass (follow-up)

- verdicts: 52 findings — high 0, medium 9, low 31, false 12, maybe-false 0
- findings:
  - Blind hunter:
    - `[low]` `[reject]` "Nothing was recorded." although a track ran before the push that failed — the sentence is about the push, and it stood there after a tracked single push before this change too. A truer text needs a string of its own for a rare case.
    - `[false]` `[reject]` Nothing says that the tracking outlives a failed push and Undo — the ticket accepts that: "Undo takes back the pushes, not the tracking, as today".
    - `[low]` `[reject]` The default remotes are checked only before the first push — the intent contract says so: "The defaults are checked once, before the first push runs."
    - `[low]` `[reject]` Push again sends nothing and says nothing when the remotes changed while the result shows — decided so (Implementation Notes). It needs another program; the window then shows the new remotes and an enabled Push. A message needs a state of its own.
    - `[low]` `[reject]` After an early push the window reads its command and remotes from the current choice — carried: only if the preview and the dry runs disagree about a row.
    - `[low]` `[reject]` Each line of a second remote works out the tracks of all rows — true, but it costs something only with very many second remotes; a lookup for one row is one more method on the model without a measurement that asks for it.
    - `[low]` `[patch]` No test has three remotes — added: a small checkbox for each second remote, and a set of remotes that equals the defaults has no `--remote`.
    - `[medium]` `[patch]` Push again never runs against a real worker — added: upstream refuses the change's new bookmark in the first of two pushes, jj records the rest, and Push again sends what is left. jj does what `PushRepo` does.
    - `[low]` `[reject]` `undoSteps` compares jj's "sign commits before push" with a copy that no Dart test pins — the string is Zanshin's own and a Rust test pins it. If it ever differed, Undo would refuse, not undo too much.
    - `[low]` `[reject]` An Undo of several steps loses the count of those done when a later one throws — carried: needs another program between the read of the op log and the step.
    - `[low]` `[reject]` A disabled small checkbox can show the reason of the other remote — needs two bad commits of which each remote has the other; the same cause as the logged row about two remotes that refuse different commits.
    - `[false]` `[reject]` "not sent", "will not be pushed" and "not pushed" for one thing — they are three things, and the table *Texts* and the plan name them: a mode leaves the ref out, the small checkbox is off, the push did not get to it.
    - `[low]` `[reject]` `toastPushedMore` is a part of a sentence, which some languages cannot join — the app is English only.
    - `[false]` `[reject]` The design system text names jj v0.46.0 — carried: it says at which version the parameters of `jj git push` were read.
  - Edge case hunter:
    - `[low]` `[patch]` Unticking the small checkbox of a row that goes nowhere else leaves the row ticked — `toggleCreate` now unticks the row.
    - `[low]` `[patch]` Taking back Allow leaves such a row ticked — `setAllow` now unticks it; same cause as the row above.
    - `[low]` `[reject]` After an early push the footer can list other commands than ran — carried.
    - `[low]` `[reject]` A later step of Undo or Redo throws — carried.
    - `[low]` `[reject]` "Only the first push is recorded" can name the wrong one — carried: only when the first push finds nothing to send although its dry run did.
    - `[low]` `[patch]` "Nothing more was sent." after a first push that had nothing to send — `PushOutcome.later` now counts only a push that sent something, so the note reads "Nothing was sent."
    - `[low]` `[reject]` No Fetch button after a stop among several pushes — carried: the project window's Fetch does it.
    - `[low]` `[reject]` `git.push` changes while the first of several pushes runs — same as the blind hunter's third finding.
    - `[low]` `[reject]` The project is left while the second push starts, jj refuses it, and only the log says so — leaving cancels the push first, and a single push behaves the same.
    - `[false]` `[reject]` `jj bookmark track fresh@origin` for a bookmark that is on no remote but already tracks upstream (BUG-16) — jj refuses the push by name without it, so BUG-15 covers it; the ticket's notes say the same.
  - Verification gap reviewer (each gap closed with the test it names):
    - `[medium]` `[patch]` The progress of the second push.
    - `[medium]` `[patch]` The note about a remote that gets nothing, with several pushes — two tests; they showed the defect in the last row of this list.
    - `[medium]` `[patch]` The footer after a Stop that comes too late.
    - `[medium]` `[patch]` The change ticked, and jj refuses the first of two pushes: its row in the result, and Push again.
    - `[low]` `[patch]` The result of a push that was sent before the dry runs answered.
    - `[medium]` `[patch]` The tracks before the dry runs answered: a ref that tracks another remote, one that will, and jj's own `@git`.
    - `[medium]` `[patch]` Why the checkbox of an untracked conflicted row is disabled.
    - `[low]` `[patch]` The tooltip of a disabled small checkbox.
    - `[low]` `[patch]` A test title still speaks of the Track chip, which is gone — the test checks the fix-it's plan afterwards, and its title says so now.
    - `[medium]` `[patch]` Other: `emptyRemotes` compares the chosen remotes with everything the pushes send — with both remotes chosen and only `beta` ticked the window said "Nothing goes to upstream. jj still runs git push there, which fails …", though no push goes there. And where one push does fail that way, the window said nothing if another one sends something there. Each push now counts with its own remotes, as the plan says; with several pushes the note reads "One of the pushes sends nothing to upstream. …", because another one can send something there.
  - Intent alignment auditor:
    - `[false]` `[reject]` Push again names `main` for both remotes after a failure jj did not record (BUG-22) — carried: jj knows of no push then, and git sends nothing to the remote that has it already.
    - `[low]` `[patch]` `PushDialog.prompt.md` says a pick goes to no remote it was not picked for, but a ref that is only new goes to a remote chosen later too — the behaviour is the one of BUG-07; the text now says both.
    - `[false]` `[reject]` An Undo that is running cannot be taken as one step (BUG-25) — it stops where another operation came in, and its toast says after which step.
    - `[false]` `[reject]` A refused or stopped track before several pushes shows no result per row (BUG-21) — nothing was sent then, and the plan decided it: the window is ready again with jj's text.
    - `[false]` `[reject]` The tooltip of a disabled small checkbox is the row's reason (BUG-03) — carried.
    - `[low]` `[reject]` One sentence for two conflicted remotes (BUG-29) — carried.
    - `[false]` `[reject]` Texts that the ticket does not have — carried: BUG-20 to BUG-22 need them.
    - `[low]` `[patch]` The design system quotes "Pushed 2 of 3 — …" for the result, and the app shows jj's words there (BUG-32) — older than this change; `PushDialog.prompt.md` now names the difference.
    - `[low]` `[reject]` The test of the conflicted row's Fetch shows that the rows are read again, not that the conflict is gone (BUG-30) — BUG-30 asks for the first; what `jj git fetch` does to the conflict is jj's.
    - `[false]` `[reject]` A long move breaks up to a width of 655 instead of 596 (BUG-12) — decided and written down: the room keeps the rows still.
    - `[low]` `[patch]` No test for a set of remotes that equals the defaults, beside others — same as the test with three remotes.
    - `[low]` `[reject]` The notes about signing with two pushes are tested at the model only (BUG-19) — the widgets read one merged plan and have their own tests.
    - `[medium]` `[patch]` BUG-20 to BUG-22 ran only against the stand-in — same as the test of Push again against a real worker.
    - `[false]` `[reject]` Redo is not clicked in the toast of the test against a real worker (BUG-26) — carried.
    - `[low]` `[reject]` Another program's signing between the two pushes counts as this click's own (BUG-25) — its description is the same, so nothing tells them apart; it needs a second program that signs and then records no push within that moment.
    - `[low]` `[reject]` The conformance test leaves out refs that are conflicted on a remote or tracked before they exist there — the Rust test pins the first, and the plans by name after their tracks cover the second.
    - `[false]` `[reject]` Tests read tooltips from the widget, not with a hover — `ZsTooltip` shows the message it has; its own tests hover.
  - Witness entries read against their tests (the dispatch asked for it). Every named test can fail on the change it is listed for. Changes of behaviour without an entry: those of the gap list above, and one more:
    - `[low]` `[patch]` A push tells a running Reload check only the remotes it goes to, no longer every chosen one, and no test says so — added.

## Design Notes

**Picks.** `_custom` becomes a map: ticked row → the user's or the mode's explicit answers per *new* remote (`true` create there, `false` leave out). A ticked row goes to every chosen remote except one where it is new and the answer is `false`, or where it has no answer and the remote is a second one.

- A remote is *new* for a row when the ref is absent there: in the plans `before == null && after != null`, in the preview the early line's `kind == add`. It is a *second remote* when it is new and another chosen remote has the ref and something to send (`before` and `after` both set). An untracked ref that is behind, diverged or equal there has nothing to send.
- Ticking the row answers `true` for each new remote that is not a second one. Ticking a small checkbox answers `true` for that remote and ticks the row. Unticking the row drops its answers.
- From a mode to a choice by hand, every row the mode sends stays ticked, also one that could not be ticked by hand (BUG-11). Its answers are what the mode does on each remote where the ref is new, or where jj refuses the name (conflicted, behind, diverged). Where the ref exists and is only left out by the mode, there is no answer, so it goes there too (accepted in the ticket).
- On another choice of remotes, a ticked row that went to none of the still chosen ones turns off (BUG-14). Also when the remotes change elsewhere (`_takeRemotes`).
- A line of a ticked row that the command does not send says "not sent", unless it is a second remote's or already says behind, diverged or refused.
- Tickable and the Allow flags look at the rejection on the remotes the row would go to. A commit that jj refuses only on the second remote disables only the small checkbox. Taking an Allow back drops the small tick, and the row's tick only if it needs the flag itself.

**Tracks**, in row order, then remote order, before all pushes: each untracked equal or older ref on a remote the row goes to (as today); and each new remote it goes to where jj would refuse to create it, that is where the explicit refusal is `newRemote`, or where the same row gets another track and the remote is not tracked yet (the `--tracked` plan lists a ref only where it is tracked). `newRemote` is no refusal of the row any more.

**Pushes.** Rows with the same set of remotes share one `jj git push`. The whole chosen set comes first and carries `--change` / `--named`; the others follow in row order. Each has only the Allow flags its own rows need. A mode is one push, as today.

**Check.** One dry run per push with the tracks of its rows. The command is checked when all have answered; `checkError` is jj's text of those that failed; the sign plan is the union without duplicates; `emptyRemotes` looks at each push. The error stands under the bookmark name only if it comes from the push with the change.

**Run.** Defaults check once if any push has no `--remote`; tracks; pushes in order, the phase `pushing` throughout, progress over all pushes. After one that does not succeed in full, none runs.

- One push behaves as today in every respect.
- With several, a failure (also jj's refusal before the network) and a stop of any of them end in `PushSheetPhase.done` with one merged result: every ticked row with its remotes, *not pushed* for what did not run. The note gives jj's text and says truthfully what is recorded: the existing sentences when all or none is, else "Only the first push is recorded." (plural: "Only the first 2 pushes are recorded."). It does not say "No remote got its refs." when an earlier push sent some. For a stop it uses the stop text; after an earlier push that reads "Push stopped. Nothing more was sent." or "Push stopped. origin may already have taken more refs; jj recorded none of those. A Fetch shows what origin has." The leave sheet's stop message uses the same text.
- That result view has **Push again** beside Done (Done keeps the focus and ↩). It reports the click so far, plans again and pushes the rest: `replanFailed()`, then `push()`. Planning again drops the rows that are up to date.
- A stop is no failure for the leave sheet, also in `done`.

**Result to the project.** `onPushed` gets the results of the pushes that ran, in order. The toast groups the refs by the set of remotes they went to: "Pushed main to origin, upstream; beta to origin". This also corrects one push whose refs went to different remotes.

**Undo.** `jj undo` once per operation from the head back to the first recorded push of the click; `jj redo` as often. The steps come from the op log at the click: only this click's pushes and jj's own "sign commits before push" may lie between. Anything else (a snapshot of edited files, another program's operation) would be undone too, so then nothing is undone and the existing toast says so. `GraphUndo` and `GraphRedo` carry the number of steps, so Undo after Redo works as well.

**Line.** The small checkbox stands before the remote's name. Its right text can change with a tick and comes only with the dry runs, so the layout of `_Beside` must reserve the widest of the texts that can stand there, also in the preview: otherwise a line breaks on a tick and the rows below move. In the preview the place is free (a Skeleton like the other open places). Off: the line in the dim tone; on: the new tone. Tab order: row checkbox, small checkboxes, then the row's chips, also where a chip stands above the lines.

**Conflicted, untracked:** kind `remoteUntracked` with `untracked == null`. The row shows `pushHelpRemoteConflicted` alone, also while a mode sends it to another remote, and Fetch with `--remote <remote>`. The tracked case keeps jj's words and its bare `jj git fetch`.

## Verification

**Commands:**

- `cargo test -p zanshin-jj --test it push::`, `cargo clippy -p zanshin-jj --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: pass
- `cargo test -p zanshin-ffi push`, `cargo test -p zanshin-parity --test oracle` -- expected: pass
- `cargo make test-app test/features/sync`, `cargo make test-app test/features/graph`, `cargo make test-app test/features/undo_timeline`, `cargo make test-app test/app/menu`, `cargo make test-app test/conformance` -- expected: pass
- `cargo make --allow-private test-dart-analyze`; `test-core-analyze` if `packages/zanshin_core` changed -- expected: no finding
- `dart format --output=none --set-exit-if-changed` on the touched packages -- expected: no change
- `bundle_check.js`, `render_check.js` and `flutter test test/design` in `packages/zanshin_ui` -- expected: `differing 0, stale hashes 0`; `0 failed`, no fewer checks than before (374); pass

**Manual checks:**

- A picture of the window (Widgetbook or a temporary test with the real fonts) at 560 and 760 wide: the small checkbox, its text, the dimmed line and the two commands look as the design system's card.

**Checks run** (2026-12-17; the full gate and coverage were not run, as the gate rule says):

- `cargo test -p zanshin-jj --test it push::`: 54 passed. `cargo clippy -p zanshin-jj --all-targets -- -D warnings` and `cargo fmt --all --check`: pass.
- `cargo test -p zanshin-ffi push`: 5 and 18 passed. `cargo test -p zanshin-parity --test oracle`: 643 passed.
- `cargo make test-app`: `test/features/sync` 689 passed, `test/features/graph` 1998, `test/features/undo_timeline` 104, `test/app/menu` 40, `test/conformance` 123, `test/widgetbook` 693; none failed.
- `cargo make --allow-private test-dart-analyze` and `test-core-analyze`: 0 findings. `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_core`: 0 changed. No FFI or schema change, so no codegen.
- `bundle_check.js`: 78 blocks, `differing 0, stale hashes 0`. `render_check.js` (headless Chromium): `410 passed, 0 failed` (before: 374). `flutter test test/design` in `packages/zanshin_ui`: 83 passed.
- Pictures from a temporary widget test with the real fonts (deleted since): the window at 560 (Night) and 760 (Paper) wide, and the catalogue states *Two remotes, created on the second* and *Two pushes, the second failed*. The small checkbox, its text, the dimmed line and the commands look as in the design system's cards. Both cards were looked at too.

After the fixes from the review (2026-12-17), only the tests of the edited files ran again, with `cargo make test-app`:

- `test/features/sync`: `push_two_remotes_test.dart` 34 passed, `push_sheet_model_test.dart` 118, `push_sheet_test.dart` 178, `sync_model_test.dart` 105, `leave_sheet_model_test.dart` 71, `leave_sheet_host_test.dart` 27, `push_sheet_real_worker_test.dart` 9; none failed.
- `test/conformance/remote_sync_conformance_test.dart` 97 passed, `test/features/graph/graph_view_model_test.dart` 118; none failed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed.
- Of the design system only `PushDialog.prompt.md` changed.

The last run, on the tree that is committed (2026-12-17):

- `cargo make test-app`: `test/features/sync` 713 passed, `test/features/graph` 1998, `test/features/undo_timeline` 104, `test/app/menu` 40, `test/conformance` 128, `test/widgetbook` 693; none failed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed.
- `cargo test -p zanshin-jj --test it push::`: 54 passed. `cargo test -p zanshin-ffi push`: 5 and 18 passed. `cargo clippy -p zanshin-jj --all-targets -- -D warnings` and `cargo fmt --all --check`: pass.
- `render_check.js` (headless Chromium): `410 passed, 0 failed`. `flutter test test/design` in `packages/zanshin_ui`: 83 passed.
- Not repeated, because nothing they read has changed since their run above: the parity oracle (643 passed), `test-core-analyze`, the format of `packages/zanshin_core`, and `bundle_check.js`.

**Witnesses:** each test failed without its part of the change, with this failure:

- `push::a_track_preview_of_a_ref_new_on_a_second_remote_plans_like_a_real_track_first`: `assertion 'left == right' failed`, `path: Abort, refusal: NewRemote "Refusing to create new remote bookmark beta@up"` instead of `path: Push`.
- `push_two_remotes_test.dart` against the old app code, 20 of 20 failed:
  - the window opens · All creates the bookmark · a commit jj refuses · while the dry runs are out · VoiceOver: `StateError`, there is no small checkbox;
  - unticking the row · a tag on a second remote: the small checkbox is not found;
  - the first tick by hand · only upstream chosen · other remotes: `Expected: true Actual: <false>`;
  - a tick moves no row: the rows' places differ;
  - Tab: `Expected: ['push-row-bookmark-beta-upstream-check', 'push-allow-emptyDescription'] Actual: ['push-allow-emptyDescription', 'push-change-check']`;
  - the check covers both pushes · Stop during the second: the command is `'jj git push --bookmark main'` alone;
  - the first fails: `Actual: ['main | origin: pushed | upstream: not pushed']`; the second fails · jj refuses the second before the network: `Actual: []`;
  - "not sent": `Expected: 'not sent' Actual: <null>`;
  - an untracked bookmark or tag that is conflicted on the remote: the sentence is found 0 times.
- `push_sheet_test.dart` against the old app code, 12 failed: 7 Skeletons instead of 6 (two tests); the conflicted `fix/#123` (`Actual: 'Refused\n…'`); a new bookmark whose name jj quotes (`Expected: no matching candidates Actual: Found 1`); the refusal in *As jj git push* (`Actual: 'Non-tracking remote bookmark main@origin exists…'`); untracked on the remote (0 found); the bulk tooltips with and without tags (the old texts); equal on one remote and new on the other (`Expected: true Actual: <false>`); what a line says (no text at the right); the longest move; a long remote name.
- `leave_sheet_model_test.dart`, both new tests: `Expected: length of <2> Actual: ['jj git push --bookmark main']`.
- `push_sheet_model_test.dart`: the sign plan covers every push: `Expected: ['both','main','beta'] Actual: ['both','main']`; another program replaces the default remote: `Expected: (false, jj git push --bookmark main) Actual: (true, jj git push --bookmark beta --bookmark main)`.
- `push_sheet_real_worker_test.dart`: without the tracking of the new remote the commands lack `jj bookmark track beta@upstream` and `jj tag track v2@upstream`; without the steps of Undo: `Expected: {beta@origin: false, main@origin: false, main@upstream: false} Actual: {…main@origin: true, main@upstream: true}`.
- `sync_model_test.dart`: the toast's groups: `Expected: 'Pushed main to origin, upstream; beta to origin' Actual: 'Pushed main and beta to origin, upstream'`; progress over all pushes: `Expected: <0.5> Actual: <1.0>`; the stop text after an earlier push: "more refs; jj recorded none of those" instead of "some refs; jj recorded none of them"; steps of Undo: `Expected: [2] Actual: [1]`, with signing `Expected: [3] Actual: [1]`; another operation between or after the pushes, and an op log that cannot be read: `Expected: empty Actual: [(push2, …)]`; a stop is no failure: `Expected: (true, null) Actual: (true, (reason: Cancelled, recorded: true))`.
- `graph_actions_test.dart`, `graph_view_model_test.dart`: several steps of Undo and Redo: `Expected: [2, 2, 2] Actual: [2, 1, 1]`, `Expected: 'zero' Actual: 'one'`; another operation came in between: `Expected: ['Stopped after step 1 of 2: …'] Actual: []`.
- `render_check.js` against the old bundle: 16 of the new checks failed, among them the small checkbox (`Cannot read properties of null`), the commands after a tick (`got ["jj git push --bookmark beta --bookmark main"]`), the place in the preview (`got [[],0]`), the conflicted row (`got … "jj git fetch"`, `want … "jj git fetch --remote upstream"`), the tooltips of *Tracked* and *All*, and *Push again*. The Skeleton in that place was a check of its own: `got [[[[13,13,0]],0],[[[13,13,0]],0]]`.

Witnesses of the fixes from the review, seen before each fix:

- `push_two_remotes_test.dart`:
  - a commit that only origin has is refused on upstream: `Expected: (null, not sent) Actual: (null, null)`;
  - the window names only the remotes that something goes to: `Found 0 widgets with text "Pushing to origin…"`;
  - Push again after a stop, and jj refuses to plan: `push-stopped-note` is found once, expected none;
  - upstream refuses the new bookmark of the change: `Expected: ['track mine@upstream', 'jj git push --bookmark mine', 'jj git push --remote origin --bookmark beta'] Actual: []`.
- `push_sheet_model_test.dart`:
  - dry runs that fail in between: `Expected: (false, 0, jj git push --bookmark main) Actual: (true, 1, jj git push --bookmark beta --bookmark main)`;
  - another program changes the remotes while they run, and while the result shows: `Expected: (upstream, …) Actual: (origin, upstream, …)`;
  - jj refuses the dry run of one of them: `Expected: (null, 0) Actual: (Instance of 'PushSignPlan', 0)`.
- `sync_model_test.dart`: the signing of another push after them: `Expected: empty Actual: [(other, …)]`; a push that goes to one of two chosen remotes: `Expected: ['origin'] Actual: ['origin', 'upstream']`.
- `leave_sheet_host_test.dart`, the sheet names that one remote: `Found 0 widgets with text "Pushing to origin. A stopped push may already have reached it."`.

Witnesses of the cases that had no test. Each passed at once and failed with the named line changed for one run:

- `push_two_remotes_test.dart`:
  - a Stop that comes too late, `_send` without `_throwIfCancelled()` in its loop: `Expected: ['jj git push --bookmark main'] Actual: ['jj git push --bookmark main', 'jj git push --remote origin --bookmark beta']`;
  - the change goes with the push to every chosen remote alone, `_takesChange` true for every push: the second command ends in `--change @`; without `_changeBecomesRow()`, Push again starts with `'jj git push --change @'`;
  - jj refuses the dry run of the second, `changeCheckError` from all checks: `Found 2 widgets with text containing No such operation`;
  - a bookmark whose name jj refuses on upstream, `_toCustom` without `_refusedOn`: `Expected: 'jj git push --remote origin --bookmark fix' Actual: 'jj git push --bookmark fix'`;
  - only the push whose bookmark needs an Allow flag has it, `_neededAllows` over all rows: the first command also ends in `--allow-empty-description`;
  - a commit jj refuses on the second remote alone: `Expected: (enabled: true, value: false) Actual: (enabled: false, value: false)` without `isSecond` in the row's condition; `Expected: (true, …) Actual: (false, …)` when `setAllow` does not turn the small checkbox off;
  - jj refuses the first before the network, `PushOutcome.several` without the planned rows: `Expected: ['beta | origin: not pushed', 'main | origin: not pushed | upstream: not pushed'] Actual: []`;
  - a pushed bookmark that stays listed, without `_keepPicks()`: Push again starts with `'track beta@upstream'`; `emptyRemotes` from the first plan alone: `Expected: empty Actual: ['upstream']`;
  - the footer of the result, all commands: `Expected: 'jj git push --bookmark main'`, and the command of `beta` follows; `started` without the refused push: the command of `beta` is missing;
  - a bookmark that tracks upstream before it exists there, `_moves` without `before`: a small checkbox is found, expected none.
- `sync_model_test.dart`: the second one signs and then fails, `head` from the last recorded push: `Expected: (sign, 2) Actual: (push1, 1)`; jj refuses the first before the network, a toast for no result: `Bad state: No element`; the project is left, `_notStarted` without `onPushed(results)`: `Expected: ['Pushed main to origin, upstream'] Actual: []`.
- `push_sheet_real_worker_test.dart`, `fresh` without a track, `_refusesNew` always true: the commands start with `'jj bookmark track fresh@origin', 'jj bookmark track fresh@upstream'`.
- `remote_sync_conformance_test.dart`: `PushRepo` without `rejectedOn`, 4 failed: `wip` on origin is `abort … noDescription` instead of `push`; `PushRepo` that does not create the bookmark of `--named`: `Expected: … (jj.bookmark_exists, mine, …) Actual: [true, null, '', null]`.

No reproduction passed on the old code, so there is no proof to record for BUG-34.

**Follow-up review** (2026-12-17). Checks run on the tree that is committed:

- `cargo make test-app`: `test/features/sync` 722 passed; `test/features/sync`, `test/conformance/remote_sync_conformance_test.dart` and `test/widgetbook` together 1512; none failed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed. `flutter test test/design` in `packages/zanshin_ui`: 83 passed.
- Not repeated, because nothing they read has changed since their run above: the Rust checks, the parity oracle, `test-core-analyze`, `test/features/graph`, `test/features/undo_timeline`, `test/app/menu`, `bundle_check.js` and `render_check.js`. Of the design system only `PushDialog.prompt.md` changed.

Witnesses of its fixes, seen before each fix:

- `push_two_remotes_test.dart`:
  - the note names a remote that a push sends nothing to: `Expected: no matching candidates Actual: Found 1 widget with … "push-empty-remotes"`; its text: `Expected: 'One of the pushes sends nothing to upstream. …' Actual: 'Nothing goes to upstream. …'`;
  - a bookmark that only its second remote takes, through the small checkbox and, in a second run, through Allow: `Expected: (enabled: false, value: false) Actual: (enabled: true, value: true)`;
  - a Stop after a first push that had nothing to send: `Expected: 'Push stopped. Nothing was sent.' Actual: 'Push stopped. Nothing more was sent.'`.

Witnesses of the cases that had no test. Each passed at once and failed with the named line changed for one run:

- `push_two_remotes_test.dart`:
  - a Stop that comes too late, `started` without the stop: `Expected: 'jj git push --bookmark main'`, and the command of `beta` follows;
  - jj refuses the first one, which takes the change, `planned` without the change: `does not contain 'mine | origin: not pushed | upstream: not pushed'`; `replanFailed` that turns the change into a row always: Push again starts with `'jj git push --bookmark main'` instead of `'jj git push --bookmark main --named mine=@'`;
  - three remotes, `_argOf` that compares with the chosen remotes instead of the defaults: the command differs;
  - a commit jj refuses, the text's tooltip without the reason: `Expected: (Won't push commit cccccccccccc since it has no description, null) Actual: (beta isn't on upstream yet, …)`;
  - an untracked bookmark or tag that is conflicted on upstream, `_disabledReason` without that case: `Actual: 'Non-tracking remote bookmark fix@upstream exists'`.
- `push_sheet_model_test.dart`:
  - jj refuses a push sent before the check answered, `_unsentOn` without the early line: `upstream main` is missing; without its comparison of the commits: one more row, `next` on upstream;
  - a remote chosen while its dry runs are out, `_refusesNew` without `_tracksAny`: `topic@upstream` is missing; without `merging`: `even@upstream` is missing; `_tracksAny` that counts `@git`: `plain@upstream` is there;
  - each push tells the remotes it goes to, `onPush` with the chosen ones: `Expected: [[origin, upstream], [origin]] Actual: [[origin, upstream], [origin, upstream]]`.
- `sync_model_test.dart`, one progress, `_send` without the pushes before: `Expected: <0.75> Actual: <0.25>`.
- `push_sheet_real_worker_test.dart`, upstream refuses the change's new bookmark, without `_changeBecomesRow()`: the window does not finish (`Expected: true Actual: <false>` while it waits), as jj refuses `--named` for a bookmark that exists.

## Auto Run Result

Status: built

**Summary.** A tick in the Push window changes only its own row. A bookmark or tag that is not on a second chosen remote yet has a small checkbox on that remote's line, off until the user or the mode creates it there. The window pushes what is ticked: it tracks first where jj needs it, then runs one `jj git push` for each set of remotes, as one push with one progress, one result, one toast, one Undo and one Redo. If one of several pushes fails or is stopped, the next does not run, the result says for each row and remote what was pushed, and *Push again* sends the rest. The tooltips of *Tracked* and *All* say what they leave out, and an untracked bookmark or tag that is conflicted on the remote offers "Fetch" instead of "Track". The design system's files show and describe the same window.

**Files changed**

- `crates/zanshin-jj/src/push.rs`: the dry run's track preview also tracks a ref that is new on the remote, as a real track does. `bookmark_ops.rs`, `tag_ops.rs`: the rule it shares with them.
- `crates/zanshin-jj/tests/it/push.rs`: the track preview against a real track, for a bookmark and a tag that are new on the second remote.
- `packages/zanshin_core/lib/src/worker/repo_handle.dart`: the doc of the track preview.
- `app/lib/src/features/sync/push_sheet_model.dart`: the choice for each row and remote, the tracks, the pushes, their check, their run, their result and Push again.
- `app/lib/src/features/sync/push_outcome.dart` (new): the result of the pushes of one click.
- `app/lib/src/features/sync/push_sheet.dart`: the small checkbox, the texts of the lines, the conflicted row, the footer, the result view.
- `app/lib/src/features/sync/remote_sync.dart`: the read of the newest operations, and how many `jj undo` take back given pushes.
- `app/lib/src/features/sync/sync_model.dart`: the toast, the Undo and the leave sheet's entry for several pushes.
- `app/lib/src/features/graph/graph_actions.dart`, `graph_view_model.dart`: an Undo and a Redo of several steps.
- `app/lib/l10n/`: new and changed texts; those that nothing uses any more are gone.
- `app/widgetbook/folders/sync.dart`: the states with two remotes.
- `app/test/`: the new `push_two_remotes_test.dart` and `helpers/push_repo.dart`, and the tests and fakes of the files above.
- `_bmad-output/implementation-artifacts/design_system/`: the component, its cards, its texts, the bundle and the manifest.
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md`: 36 new render checks and their number.

**First review.** 58 findings: 18 medium, 29 low, 11 false. After grouping by cause, the patched entries are 14 medium and 12 low ones, none high. One defect from before this change is deferred (git's error text stands twice in the result note). The rejected findings, with their reasons in the triage log:

- Low, and the fix costs more than the defect: a second undo step that throws; "Only the first push is recorded" when the first found nothing to send; one `jj undo` in the tooltip; repeated measuring of short texts; two remotes that refuse different commits of one row; no Fetch button after a stop among several pushes; the footer after an early push; a project left while the result shows; a tick that shows for a moment after the remotes changed elsewhere; one sentence for two conflicted remotes.
- False: Push again during a fetch; the jj version in the design system; Push again after a push jj did not record; Undo with another operation in between; jj's refusal text that goes with the next choice; the tooltip of a disabled small checkbox; "not sent" where there is nothing to send; texts the ticket does not have; BUG-12 with a short list; Redo in the test against a real worker; the render checks outside the gate.

**Follow-up review** (2026-12-17). 52 findings: 9 medium, 31 low, 12 false. After grouping by cause, the patched entries are 7 medium and 9 low ones, none high; nothing is deferred. What changed in the app:

- The note about a remote that gets nothing looks at each push with its own remotes. Before, it warned of a push to upstream that the window does not run, and it kept silent where one of several pushes does fail that way. With several pushes it has a text of its own (`pushSheetEmptyPush`).
- A row that goes nowhere loses its tick: when the user unticks the small checkbox of its only remote, or takes back the Allow that its other remote needs.
- The note after a stop says "Nothing was sent." if the pushes before had nothing to send.

The other patches are tests and a few sentences of `PushDialog.prompt.md`. *Push again* now runs against a real worker, in the case the first review left open: upstream refuses the change's new bookmark, jj records the rest, and *Push again* tracks the bookmark there, pushes it as a row, and then sends the second push. The rejected findings, with their reasons in the triage log:

- Low, and the fix costs more than the defect: "Nothing was recorded." after a track; *Push again* after the remotes changed; the footer and the remotes after an early push; the tracks worked out for each line; the copied text "sign commits before push"; a second undo step that throws; a disabled small checkbox with the other remote's reason; a part of a sentence as a string; "Only the first push is recorded" when the first found nothing to send; no Fetch button after a stop; a project left while jj refuses the second push; one sentence for two conflicted remotes; another program's signing between the two pushes; and three wishes for more tests (the conflict after the Fetch, the sign notes with two pushes in the window, two states in the conformance test).
- Low, and the intent contract decides it: the default remotes are checked once, before the first push.
- False: the tracking that stays after a failed push or Undo; three texts for three states; the jj version in the design system; the track on origin for a bookmark that tracks upstream already; `main` in *Push again* after a push jj did not record; an Undo that stops halfway; a refused track without a result per row; the tooltip of a disabled small checkbox; texts the ticket does not have; the room at the right of a line; Redo in the test against a real worker; tooltips read without a hover.

**Follow-up review recommended: false.** This pass patched no high finding.

**Verification.** See "Checks run" and "Follow-up review" under Verification: all targeted checks pass. The full gate and coverage were not run, as the gate rule for this run says; the story loop runs them at its end.

**BUG-34.** No reproduction passed on the code before this change, so there is no proof to record.

**Residual risks**

- Undo of a push does not take back the tracking that ran before it, nor the signing of the first push. The ticket accepts the first; the second is as after one push before.
- Publishing the design system to claude.ai is left to Ralph.
