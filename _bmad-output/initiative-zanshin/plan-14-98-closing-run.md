---
title: "Story 14.98 closing run: the edited Squash form follows its change when the graph loses its card"
type: bugfix
ticket: ''
created: '2026-12-13'
status: built
baseline_revision: 'f674d828a47aa9fd9e5b321b6c836fa78a90c28b'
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
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.98 deferred three items about the inspector's edited Squash form.
1. An operation that makes the graph drop the selection, although the change still exists, closes the form and its text is lost (a custom search no longer shows the change, or its card gets another key because it becomes divergent or its divergent commit is rewritten). The describe form and the composer keep their text there.
2. The same cause (a card missing from the layout counts as a change that is gone): a snapshot of a divergent @ closes its form, a drop's form closes when its source is not shown, and the question about unsaved descriptions is then answered without the user.
3. A Save between another program's operation and the app's reload still runs `jj squash -r`, so a change that was just moved is squashed into its new parent.

**Approach:** (1, 2) The Squash form follows its changes by commit, as the describe and composer drafts do. While a card is out of view the edited form is kept, and it shows again when its card is selected. Only jj's answer about the change, or the user leaving the form, closes it. (3) Save first checks that the graph shows jj's newest operation; if not, it reloads and runs the squash the reloaded form names.

## Boundaries & Constraints

**Always:**
- Work off only these three items. Change Story 14.98's code only as far as an item needs.
- An edited text goes only when: its squash ran, the user closes or leaves the form (Cancel, Esc, another selection while its card is shown, an own verb that moves the selection away), another Squash form opens, or an end of the squash is gone or immutable.
- Design-system changes go to the repo files only; publishing is Ralph's.
- Comments name no story or ticket and say why, in plain language. Files are edited with Edit/Write only, no inline scripts, no sed.
- `git commit` is not the implementer's job: leave the changes in the working tree.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change when the graph clears or moves its selection.
- Several kept Squash forms at once, a new control or text in the UI, a Rust, FFI or schema change, a new dependency.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

"Kept" means: the text still counts as unsaved, and the form shows it when its card is selected again.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | Out of view | Edited form, custom search; an operation takes the change out of the search | Kept; shown again once a layout has the card and it is selected | none |
| 1b | Becomes divergent | Edited form; another commit of the change appears | Kept, under the card of its own commit; Save squashes that commit | none |
| 1c | Divergent commit rewritten, also by a snapshot of a divergent @ | Edited form on that commit | Kept, under the card of the rewritten commit; Save squashes that one | none |
| 1d | Unedited form | Any of 1a to 1c | Closes | none |
| 1e | User leaves | Form shown; Esc, Cancel, another selection, an own verb moves the selection | Closes, as today | none |
| 1f | Other selection while out of view | Kept form, the user selects and leaves other changes | Kept | none |
| 2a | A drop's source not shown, or only its hidden commit | Edited drop form; a layout without the source's card | Form stays open; Save squashes the same source into the same destination | none |
| 2b | The question about unsaved descriptions shows | Any of 1a to 1c, 2a happens meanwhile | The question stays and counts the text | none |
| 2c | Change gone | An end (the form's change, a drop's source) is abandoned, the cards gone | Form closes once jj says so; an open question goes on | Failed query: nothing closes |
| 2d | End immutable or root | Shown as such, or out of view and jj says so | Form closes | none |
| 2e | Own commit abandoned, several others of the change left | Divergent end out of view | Form closes: its squash is gone | none |
| 3a | Change moved by another program, graph not reloaded | Save | The graph reloads first; the change goes into the form's destination, not into its new parent | none |
| 3b | Combined text changed likewise | Save | Nothing runs; the form shows the "description changed" hint; a second Save runs | none |
| 3c | Change or source gone or parked after that reload | Save | Nothing runs | none |
| 3d | jj refuses to name its newest operation (stale working copy) | Save | The squash runs as today and jj's refusal is reported | as today |
| 3e | That reload fails | Save | Nothing runs; the graph shows its failure; the text stays | none |
| 3f | Graph is up to date | Save | Runs at once, no reload | none |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart` (big: read by symbol)
  - `_KeptDraft`, `InspectorDraftCommit`, `_cardOf`, `_placed`, `_followCards`, `_followCard`, `placeDrafts`, `_placeLost`, `dropDrafts` (returns early without draft keys), `draftsOutOfView` -- how a draft follows its commit. Reuse for the form.
  - `_SquashForm` (`key`, `source`, `destination`), `_squashWith`, `_squashEdited`, `_rewritable`, `_planSquash`, `_openSquash`, `_squashEnds`, `_sameSquash`, `_heldSquash` (the cause of 1 and 2), `_squashOn` (names the changes for `-r` or `--from/--into`), `_askPlan`, `_proposeAgain`, `_setSquashForm`, `combinedMeanwhile`, `saveSquash` (item 3), `save` (the describe form's check before its Save, the pattern).
  - `_graphChanged` runs `_selectionChanged` (calls `_heldSquash`; `_key` is still the old selection there), then `_followCards` for a new layout.
  - `_DescribeController.save` -- calls `saveSquash(...).then(...)` and closes when the form is gone.
  - Docs to correct: the class doc's drafts and composer points, `_SquashForm`, `draftsOutOfView`, `dropDrafts`, `placeDrafts`, `saveSquash`, `unsavedDrafts`.
- `app/lib/src/features/graph/graph_view_model.dart` -- `_land` clears the selection when the layout lacks its key (stays so); `_checkHead` (reads `actions.headOpId()`, with the error handling to reuse), `reloaded()`, `onlyDirectParent`.
- `app/lib/src/features/graph/graph_actions.dart` -- `GraphActions.headOpId()`: exists, also in every stand-in. It snapshots the working copy first, as `jj op log` does, and refuses when stale.
- `app/lib/src/features/graph/view_state_cleanup.dart` -- per layout: asks jj about `draftsOutOfView`, then `dropDrafts(gone)` and `placeDrafts(left, mutable, successors)`. `successors` is asked only when several commits are left and the own one is not among them. Likely only its doc changes.
- `app/lib/src/features/graph/unsaved_drafts_question.dart` -- goes on when `unsavedDrafts` turns false; no change.
- Card keys: the change id; the commit id for a divergent or hidden commit. `graphRunKey` gives `@` for a divergent @.
- `app/test/features/graph/graph_inspector_test.dart` -- stand-ins `_Details`, `_Actions` (its `headOpId` follows `details.ops`), `_layout(...)`; keys `_div` (divergent), `_hid` (hidden). Group `Squash into parent` → `its text counts as an unsaved description` with `unsaved()`, `shown`, `type`, `landed`, `openSquash`, `changed`. No cleanup runs in this file: the tests "it goes when the change left the repository" and "a drop's form: it goes when its source …" (gone, hidden) change to what the matrix says and call `dropDrafts` / `placeDrafts` as the describe tests do. The immutable and unedited ones stay as they are.
- `app/test/features/home/unsaved_drafts_leave_test.dart` -- a mounted window over the REAL worker with the cleanup; `_Project` helpers `squash(key, text)`, `lands`, `elsewhere`, `diverge`, `rewrite`, `edit`, `expectSquashForm`, `tapSave`, `saveSquash`, `read`, `leave(kind)`, `sheetIn`. `squash()` waits for `entry.change.id == key`, which a commit-keyed card never has: adjust. The test "… goes and the leaving goes on once the change is abandoned" must keep passing.
- Design system, under `_bmad-output/implementation-artifacts/design_system/`: `components/controls/ConfirmDialog.prompt.md` (the point "Leaving a project with unsaved descriptions" lists what closes the form), `readme.md` (dated entries; the last one is about the Squash form).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/home/unsaved_drafts_leave_test.dart` -- red first, real worker: 1a, 1b, 1c (a rewritten divergent commit, and a snapshot of a divergent @), 2a with a Save, 2b on one leaving kind, 2c, 3a with a destination that is not the new parent. Read the result from jj (which commit holds which content and description).
- [x] `app/test/features/graph/graph_inspector_test.dart` -- red first, the rest: 1d, 1e, 1f, 2a (hidden), 2c to 2e on the form and on a drop's source, 3b to 3f; correct the tests named in the Code Map.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- items 1 and 2 per Design Notes, then item 3; docs.
- [x] `app/lib/src/features/graph/graph_view_model.dart` -- one small method that answers whether jj has a newer operation than the shown layout (a refusal or a closed handle: no).
- [x] `app/lib/src/features/graph/view_state_cleanup.dart` -- doc: the Squash form's changes are asked about too.
- [x] `ConfirmDialog.prompt.md`, `readme.md` -- what closes the form now, that its text counts and shows again while its card is out of view, that opening another Squash form replaces it, and Save's check. One new entry dated 2026-12-13 after the last one, same form; "No component, card or token change."

**Acceptance Criteria:**
- 1: WHEN an operation takes the card of a change with an edited Squash form out of the graph or gives it another key, the system shall keep the text while jj still has the change, as the describe form does.
- 2: WHILE the question about unsaved descriptions shows, the system shall not let the leaving go on because a card left the graph.
- 3: WHEN Save runs in the Squash form, the system shall squash into the destination the form was opened for.

## Implementation Notes

- `_SquashForm` now has a `card` and, for a drop, a `source`, both a `_SquashEnd` (key, change id, commit, `oneOfSeveral`). `oneOfSeveral` is set only from jj's answer and dropped on the next new layout, so a missing card is named by its change id until jj confirms the commit at that operation.
- `_heldSquash` decides leaving against losing, `_placeSquash` / `_placeEnd` take jj's answer, `_nameIn` names an end, `_squashIsCurrent` is Save's check. `_squashOn` keeps the same `GraphSquash` object when the squash did not change, so an answer to its plan that is on the way still counts.
- An untouched form outlives the reload that its own Save asks for (`_savingSquash`); any other new operation closes it as before.
- `saveSquash` reads the text from the model after the check, so what was typed during the check is saved. Its `draft` parameter is gone.
- `GraphViewModel.behind()` is the new method. It shares the read and its error handling with `_checkHead` (`_readHead`).
- Outside the Code Map: the catalogue's `_DemoActions` named an operation that no demo layout shows, so Save in its Squash form would have run nothing. It now reports the recordings' operation.
- Known limit: Save on a divergent @ with unsaved file changes on disk. The check's snapshot rewrites the commit, the card gets a new key and the graph drops the selection. Nothing runs (3c); the text is kept under the new card, and Save there runs the squash.
- After the review, patched in the main session (a resumed subagent would have run in the background): Save asks jj for the combined text each time, also on an up-to-date graph, and compares it with the one the form offered before. Selecting another change while a Save runs no longer closes the form. In row 3f "at once" still holds for the user: no reload, one question to jj before the run.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 37 findings — high 0, medium 8, low 23, false 6, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind-hunter) Selecting another card while Save checks loses the text, and nothing is squashed — confirmed with a test: `Expected: (1, true), Actual: (0, false)`. The form now stays while its Save runs, and the squash runs.
  - `[medium]` `[patch]` (blind-hunter) On an up-to-date graph Save does not wait for a combined text that is still on its way — confirmed with a test. Save now asks jj itself before each run.
  - `[medium]` `[patch]` (blind-hunter) A hint for one text lets a Save run over yet another text — confirmed with a test. Save compares jj's text with the one the form offered before.
  - `[medium]` `[patch]` (blind-hunter) A plan answer dropped because another operation landed counts as "no change" — confirmed with a test. Save takes its own answer whatever landed meanwhile, and runs nothing when the squash itself became another one.
  - `[low]` `[reject]` (blind-hunter) An operation between the check and the run can still move the change — two worker calls in a row; the describe form has the same gap. An explicit `--from/--into` in place of `-r` would not be the command the form shows, and jj refuses it when the parent is divergent.
  - `[low]` `[reject]` (blind-hunter) Every refusal to name the newest operation counts as "up to date" — it takes a passing backend error exactly at a Save after a foreign move; the run behind it reports jj's own refusal (row 3d).
  - `[low]` `[reject]` (blind-hunter) After the run the form closes by its change id, which another form opened meanwhile on the same change shares — the check by card key before had the same gap; it takes a second squash of that change, opened and typed in during one run.
  - `[low]` `[reject]` (blind-hunter) Save can run nothing without a message — true when the card or a drop's source just left the graph. The text stays and counts, and a message would be a new text in the UI. The divergent @ with unsaved files is named as a known limit.
  - `[low]` `[reject]` (blind-hunter) The Squash button stays enabled while Save checks — a second press does nothing; the describe form does the same during its check.
  - `[false]` `[reject]` (blind-hunter) The destination is missing from the ends — intended: when the parent is gone, immutable or divergent, jj refuses the Save with its reason and the text stays, which is what two existing tests want.
  - `[low]` `[reject]` (blind-hunter) A new layout of the same operation forgets which of several commits jj named — until the cleanup answers again, a moment later; a Save in between is refused and keeps the text.
  - `[low]` `[reject]` (blind-hunter) After a reload the same squash is planned twice — one cheap read more per such Save; sharing the answer needs a state of its own.
  - `[low]` `[reject]` (blind-hunter) `answered()` waits a fixed 300 ms — on a slow machine some "it stays" checks would run before jj's answer. The stand-in tests give each of jj's answers without a clock, and the real ones go on to a Save or an abandon that waits for its effect.
  - `[low]` `[patch]` (blind-hunter) More test gaps — tests added for an untouched form whose combined text changed, and for the shown command of a source without a card. `behind()` shares its read with `_checkHead`, whose tests cover the refusals, and the question is one component for all three ways to leave.
  - `[low]` `[patch]` (blind-hunter) The design-system text is one long paragraph and leaves out the failed reload — the failed reload and a selection during Save are added. The paragraph's form is as before.
  - `[medium]` `[patch]` (edge-case-hunter) Save while the plan for the landed operation is unanswered — as the blind hunter's second entry.
  - `[medium]` `[patch]` (edge-case-hunter) Another layout lands while Save plans — as the blind hunter's fourth entry.
  - `[medium]` `[patch]` (edge-case-hunter) The hint shows one text, the reload brings a third — as the blind hunter's third entry.
  - `[low]` `[reject]` (edge-case-hunter) The form is replaced by another squash on the same card during the check — it takes a drop, its plan and its reload inside that check, and jj answers in order; Save's own plan then no longer matches a replaced squash and runs nothing.
  - `[low]` `[reject]` (edge-case-hunter) A drop between two commits of one divergent change, whose source is abandoned, gets the destination as its source — the squash then changes nothing and the text stays.
  - `[false]` `[reject]` (edge-case-hunter) Collapsing the stack of the form's card closes the form — the user's own act takes the selection away, as selecting another change does, and it was so before.
  - `[low]` `[reject]` (edge-case-hunter) A drop's form that opens after its source went out of view is checked by jj only with the next layout — until then a Save gets jj's refusal.
  - `[low]` `[reject]` (edge-case-hunter) After a Cancel during the check, the end of Save takes the focus back into the inspector — the describe form does the same; it takes a Cancel and a click into another field within the check.
  - `[low]` `[reject]` (edge-case-hunter) An operation between the check and the run — as the blind hunter's fifth entry.
  - `[low]` `[patch]` (verification-gap) No test saves with the hint on screen and an unseen operation — test added.
  - `[low]` `[patch]` (verification-gap) No test saves a drop whose source is out of view already with an unseen operation — test added, for both kinds of source.
  - `[low]` `[patch]` (verification-gap) No test moves the form to another card while its squash runs — test added.
  - `[low]` `[patch]` (verification-gap) No test hides a drop's source by the plan's own snapshot — test added.
  - `[medium]` `[patch]` (verification-gap) The hint is remembered without its text — as the blind hunter's third entry.
  - `[false]` `[reject]` (intent-alignment) The inspector still closes and the selection does not follow — the item's measure is the describe form and the composer, which keep their text in the same way; row 1a to 1c ask for that.
  - `[low]` `[reject]` (intent-alignment) The question itself is shown for one of the cases only — it goes by the count alone, which the other tests read.
  - `[low]` `[reject]` (intent-alignment) Some Save branches are shown against the stand-in only — what jj does with the squash is shown on the real worker; the rest is the form's own decision.
  - `[low]` `[reject]` (intent-alignment) A Save that runs nothing because the source left the graph says nothing — as the blind hunter's eighth entry.
  - `[low]` `[patch]` (intent-alignment) The design-system text says that any other selection closes the form while its card shows — true only when the form's change was selected; wording corrected.
  - `[false]` `[reject]` (intent-alignment) Behaviour beyond the items' text (one form only, an abandoned commit with several left, the guard against a second Save) — each is needed to keep or run the text safely, and is in the matrix or the design notes.
  - `[false]` `[reject]` (intent-alignment) Files outside the named places — the catalogue's stand-in had to follow the new check; the cleanup changed in its doc only.
  - `[false]` `[reject]` (intent-alignment) The diff does not show that the tests were red — this plan records it under Witnesses.

### 2026-12-13 — Follow-up review pass
- verdicts: 39 findings (38 of the four lenses, 1 of the check of the Witnesses entries) — high 0, medium 0, low 29, false 10, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) A Save can run another form's squash when a drop's form replaces it during the check — carried: it takes a drop, its plan and its reload inside that check.
  - `[low]` `[reject]` (blind-hunter) After the run the form closes by its change id, which another form may share — carried: it takes a second squash of that change, opened and typed in during one run.
  - `[low]` `[patch]` (blind-hunter) Save's check counts the changes out of view instead of comparing them — confirmed with a test: a reload that shows the drop's source again and loses the form's card let the squash run. The check now compares which changes are out of view.
  - `[low]` `[reject]` (blind-hunter) Save can stop without telling the user — carried: the text stays and counts; a message would be a new text in the UI.
  - `[low]` `[reject]` (blind-hunter) Nothing shows that Save is checking — carried: a second press does nothing, as in the describe form.
  - `[low]` `[reject]` (blind-hunter) While the working copy is stale, another selection closes the form the user does not see — Story 14.98 decided that (Esc and another selection close it), the doc of `squashShows` says so, and this run did not change it.
  - `[low]` `[reject]` (blind-hunter) The destination of a `-r` squash has no commit — wrong only when the parent is divergent and the change was moved onto the parent's sibling commit; every other such case jj refuses, and the text stays. The fix is a third followed end.
  - `[false]` `[reject]` (blind-hunter) The destination is missing from the checks of the ends — carried: jj refuses the Save with its reason and the text stays, which two tests want.
  - `[low]` `[reject]` (blind-hunter) A drop from @ can take the new @, or the literal `@`, as its source — it takes another program that moves @ within the plan's read, with the old @ out of the search at the same moment. The fix needs a case of its own for a rewritten divergent @.
  - `[false]` `[reject]` (blind-hunter) Opening another Squash form drops a kept one — the intent names it as one of the ways a text goes, and rules out several kept forms.
  - `[low]` `[reject]` (blind-hunter) The question does not say which change a kept text belongs to — true; the intent rules out a new text in the UI, and kept describe texts out of view have the same.
  - `[false]` `[reject]` (blind-hunter) Save can run another command than the one shown — row 3a asks for exactly that: the change goes into the destination the form was opened for.
  - `[low]` `[reject]` (blind-hunter) `answered()` waits a fixed 300 ms — carried: the stand-in tests give jj's answers without a clock.
  - `[low]` `[patch]` (blind-hunter) The design-system text is one long paragraph, and `Callout.prompt.md` does not say that Squash shows the hint on an untouched form — the second part is added there and in the readme's entry; the paragraph's form is as before.
  - `[low]` `[patch]` (edge-case-hunter) The reload loses the form's card while a missing source comes back — as the blind hunter's third entry.
  - `[low]` `[reject]` (edge-case-hunter) A drop from a divergent @ whose new card the search hides keeps `@` as its source — as the blind hunter's ninth entry.
  - `[low]` `[reject]` (edge-case-hunter) A form that opens with its source out of view is checked by jj only with the next layout — carried: until then jj refuses a Save.
  - `[low]` `[reject]` (edge-case-hunter) A layout that renames the squash while Save plans stops it without a hint — intended: the plan's answer is about another squash then. The text stays, and pressing Squash again runs it.
  - `[low]` `[reject]` (edge-case-hunter) When the new operation breaks the search, no layout lands and no Save runs — that is row 3e: the graph shows the search's error and the text stays.
  - `[low]` `[reject]` (edge-case-hunter) Another verb that starts during the check drops the Save without a message — it takes a second verb within the check; the text stays, and the describe form's Save has the same gap.
  - `[low]` `[reject]` (edge-case-hunter) Text typed while the squash runs goes with the form — it was so before this run, and it takes typing after pressing Squash within one jj call.
  - `[low]` `[reject]` (edge-case-hunter) The end of a Save takes the focus back into the inspector while the user types in another change's field — it was so before this run and is the same in the describe form.
  - `[low]` `[reject]` (edge-case-hunter) An operation between the check and the run can still move the change — carried: two worker calls in a row, as in the describe form.
  - `[low]` `[patch]` (verification-gap) No test moves a drop's form to another card of the change it goes into — test added on the real worker, seen red with the destination kept as it was opened. The code was right.
  - `[low]` `[patch]` (verification-gap) The test "a squash jj refuses after its snapshot wrote an operation …" no longer runs that order, as Save's check takes the snapshot now — the test has a new name and asserts that the graph showed the snapshot's operation when jj refused.
  - `[low]` `[patch]` (verification-gap) The count of changes out of view — as the blind hunter's third entry.
  - `[false]` `[reject]` (intent-alignment) With the own commit abandoned and one other left, the form moves there — as the drafts do, which acceptance criterion 1 and the Design Notes ask for; row 2e is about several others.
  - `[false]` `[reject]` (intent-alignment) Another selection while Save checks keeps the form — decided in the first pass: the user pressed Save, and closing would lose the text without a squash.
  - `[false]` `[reject]` (intent-alignment) A form whose card is back but not selected outlives other selections — the user leaves a form only from its own card.
  - `[false]` `[reject]` (intent-alignment) Collapsing the stack of the form's card closes the form — carried: the user's own act, as before.
  - `[low]` `[reject]` (intent-alignment) The window between check and run — carried, as above.
  - `[low]` `[reject]` (intent-alignment) Every refusal to name the newest operation counts as up to date — carried: the run behind it reports jj's refusal.
  - `[false]` `[reject]` (intent-alignment) Save on an up-to-date graph asks jj twice before it runs — row 3f asks for no reload, and row 3b needs the current combined text.
  - `[low]` `[reject]` (intent-alignment) A source already out of view and then abandoned is not caught by the check — jj refuses that squash, nothing is squashed, and the cleanup closes the form.
  - `[low]` `[reject]` (intent-alignment) Rows 2d, 2e, 2a (hidden), 3b, 3c and 3e are shown against the stand-in only — carried: the real worker shows what jj does with the squash; the rest is the form's own decision.
  - `[low]` `[reject]` (intent-alignment) No Squash-form test for a failed query, for the question open during 1b, 1c and 2a, and for an untouched form in 1b and 1c — a failed query never reaches the inspector, the question goes by the count alone, and the untouched form closes on the same line in all three cases.
  - `[false]` `[reject]` (intent-alignment) Files and behaviour outside the three items — carried: each is needed.
  - `[false]` `[reject]` (intent-alignment) The Witnesses list is not in the diff — carried: it is in this plan.
  - `[low]` `[patch]` (witness check) "while Save checks, a second one starts nothing, and it takes what was typed meanwhile" had a recorded failure for its first half only — run red for the second half too and recorded under Witnesses.

## Design Notes

- **Ends.** The form has one or two ends: its card's change and, for a drop, the source. Each needs what a draft has: card key, change id, last seen commit with its operation (`InspectorDraftCommit`). Let `_cardOf` take the key and the commit, so drafts and ends share it.
- **Leaving against losing.** The user left the form when the selection was the form's key, is another now, and the layout still shows that key. When the layout lacks it, the graph lost it: keep an edited form. When the selection was something else already, the form is out of view: keep. Decide this before the ends are moved to their new keys.
- **A new layout.** For each end with a visible card: take over its key and commit; root or immutable closes. An end without one, or with only a hidden card, stays and jj decides. Then rename the squash and command (`_squashOn`).
- **Naming an end without a card.** By its change id; once jj answered that several commits of the change are left, by its commit id. Never by a commit id jj did not confirm: rewriting a hidden commit would bring it back.
- **jj's answer (`placeDrafts`)**: own commit still left: that one. One commit left: that one, as for the drafts (the hint then shows if jj combines to another text). Several left: the successor; a null successor closes the form; no answer changes nothing. A commit that is not mutable closes it. An end whose commit was never known stays.
- **Ask jj again** for the combined text (`_proposeAgain`) when the form is on screen: after a new operation, when its card is selected again, and after an answer changed the squash.
- **One form.** A kept form goes when another Squash form opens. A second slot is not worth it: the user asked for that squash, and it takes a text out of view plus another squash that needs a description.
- **The selection does not follow the card.** The describe form and the composer live with that; a moving selection is a change of its own.
- **Save (3).** Newer operation: await `graph.reloaded()`. Run nothing when the layout's operation did not change (3e) or the form is closed or not shown for that key any more. Else ask the plan for the reloaded squash: a hint that did not show before stops the Save; a refused plan does not (jj gives its reason on the run). No second Save may start while one checks. `saveSquash` may answer null, as `save` does.

## Verification

**Commands:**
- `cargo make test-app test/features/graph test/features/home test/features/window test/app test/architecture test/l10n` -- expected: green
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `cd app && dart format --output=none --set-exit-if-changed lib test widgetbook` -- expected: no change

**Checks run** (final tree, 2026-12-13):
- `cargo make test-app test/features/graph test/features/home` — green, 2042 tests.
- `cargo make test-app test/features/window test/app test/architecture test/l10n test/widgetbook` — green, 978 tests (`test/widgetbook` added, as its stand-in changed).
- `cargo make --allow-private test-dart-analyze` — 0 findings.
- `cd app && dart format --output=none --set-exit-if-changed lib test widgetbook` — 438 files, 0 changed.
- Not run: the full gate and coverage (gate rule), and a look at the running app.

**Checks after the review's patches** (the committed tree, 2026-12-13):
- `cargo make test-app test/features/graph` — green, 1896 tests; `test/features/home` — green, 156 tests; `test/features/window test/app test/architecture test/l10n test/widgetbook` — green, 978 tests.
- `cargo make --allow-private test-dart-analyze` — 0 findings. `dart format --output=none --set-exit-if-changed lib test widgetbook` — 438 files, 0 changed.

**Checks after the follow-up review's patches** (final tree, 2026-12-13):
- `cargo make test-app test/features/graph` — green, 1897 tests; `test/features/home` — green, 157 tests; `test/features/window test/app test/architecture test/l10n test/widgetbook` — green, 978 tests.
- `cargo make --allow-private test-dart-analyze` — 0 findings. `dart format --output=none --set-exit-if-changed lib test widgetbook` — 438 files, 0 changed.
- Not run: the full gate and coverage (gate rule), and a look at the running app.

**Witnesses of the follow-up review** (each seen failing without its change):
- "a drop's form Save runs nothing when the reload shows its source again but no card of its change" (`graph_inspector_test.dart`), before the fix — `Expected: empty  Actual: [Instance of 'GraphSquash']`.
- "a drop's edited Squash form follows the commit of a divergent change it goes into when another program rewrites it; …" (`unsaved_drafts_leave_test.dart`, real worker), with the drop's destination kept as it was opened — "jj combines to another text now": `Expected: true  Actual: <false>`.
- "a squash jj refuses after its Save's check took in a saved file leaves the Squash form open with its text" (the same file, renamed), without Save's reload — "the graph showed the snapshot before the squash ran": the operation was still the old one.
- The Witnesses entries below were read against their tests. Run red again: both "Save of … Squash form squashes into its destination …" (3a), without Save's reload: the untouched one with `Actual: ('first', '')`, the edited one at "the squash ran" with `Expected: true  Actual: <false>`, as Save stops at the new parent's combined text since the first review; "while Save checks, a second one starts nothing, and it takes what was typed meanwhile", with the text read before the check, `Expected: 'mine, longer\n\nB\n'  Actual: 'mine\n\nB\n'`; "a drop's form Save while its source … names the source by its change, and by its commit …", without the new question to jj after its answer, `Expected: 'cnewer'  Actual: 'wwwwwwwwwwww'`. No entry names a test that cannot fail on its change.

**Witnesses of the review's patches** (`graph_inspector_test.dart`, group "its text counts as an unsaved description"; the patch taken back for one run):
- "another change selected while Save checks does not stop the squash", "another change selected while a Save checks that then stops: …" — `Expected: (1, true)  Actual: (0, false)`.
- "Save waits for the text jj combines to since the last operation: …", "runs at once for the text the hint showed already, and stops once more for yet another one", "runs nothing and shows the hint when a further operation lands while jj combines" — `Expected: empty  Actual: [Instance of 'GraphSquash']`.
- Tests for gaps, each red with the line it guards changed: the second half of "runs at once for the text the hint showed already, …" (without the comparison with the offered text: `Bad state: No element`, nothing ran); "while its source … the form names the source by its change, and Save runs after an operation the graph does not show", both sources (any missing source stops Save: the same); "it goes after its squash ran, also when the change got another card meanwhile" (closing by card key: `Expected: null  Actual: (details: B, summary: mine)`); "a drop whose source the plan's snapshot hid names it by its change, …" (source read from the new layout: `Bad state: No element`, jj is not asked about it).
- "keeps an untouched form with the hint when jj combines to another text by now" is a guard: it held before the patches too.

**Witnesses** (each seen failing without its change)

`unsaved_drafts_leave_test.dart`, real worker, all before the production change unless noted:
- "an edited Squash form whose change an operation takes out of the search shows again with its card; …" (1a) — `Expected: (1, true)  Actual: (0, false)`.
- "an edited Squash form shows under the commit it was opened for once its change becomes divergent, …" (1b) — `selectsSquashForm`: `Expected: true  Actual: <false>`.
- "an edited Squash form on a divergent change's commit follows it when another program rewrites it, …" (1c) — "the form moves": `Expected: true  Actual: <false>`.
- "an edited Squash form on a divergent working copy follows it when a snapshot rewrites its commit" (1c) — the same.
- "a drop's edited Squash form stays open while the search hides its source; Save squashes the same source into the same destination" (2a) — `expectSquashForm`: `Expected: not null  Actual: <null>`. Its first run failed for a wrong reason (the scenario opened no form), so this is from a run with `_heldSquash` closing on a missing card again; put back afterwards.
- "the question about the Squash form's text stays when an operation takes the change out of the search, …" (2b, 2c) — `Expected: (1, null)  Actual: (0, true)`.
- "a drop's edited Squash form stays while the search hides its source, and closes once the source is abandoned" (2c) — `Expected: not null  Actual: <null>`.
- "Save of an edited Squash form squashes into its destination when another program moved the change …" (3a) — `Expected: ('typed, not squashed\n\nsecond\n', 'a.txt')  Actual: ('first', '')`.
- "Save of an untouched Squash form …" (3a) — `Expected: ('first\n\nsecond\n', 'a.txt')  Actual: ('first', '')`.

`graph_inspector_test.dart`, group "its text counts as an unsaved description", before the production change:
- "it stays while the graph shows no card of the change, until jj says that the change is gone" (1a, 2c), "out of view it outlives other selections; …" (1f), "out of view it stays when …" (four cases of jj's answer) — `Expected: (1, true)  Actual: (0, false)`.
- "a drop's form": "it stays while its source has no card / has only its hidden commit, and goes once …" and "Save while its source … names the source by its change, and by its commit …" (2a, 2c), each for both sources — `Bad state: No element` when reading the field: the form was gone.
- "runs nothing and shows the hint when jj combines to another text by now; a second Save runs" (3b) — `Expected: 'op1'  Actual: 'op2'`: the squash had run.
- "runs an untouched form too: files saved meanwhile are in the snapshot" (3) — `Expected: <2>  Actual: <1>`.
- "runs nothing when the graph shows no card of the change any more" (two tests), "a drop's form Save runs nothing when its source … only since the reload" (two tests) (3c), "runs nothing when the graph cannot be read again, …" (3e) — `Expected: empty  Actual: [Instance of 'GraphSquash']`.
- "runs nothing when the graph shows only the hidden commit of the change any more" (3c) — with a check that looked at a drop's source only: `Expected: (…, op1)  Actual: (…, op2)`: the squash had run.
- "while Save checks, a second one starts nothing, and it takes what was typed meanwhile" — with the guard against a second Save taken back for one run: `Expected: <1>  Actual: <2>` (reads of jj's newest operation).
- "a form closed while Save checks runs nothing" — the tap on Cancel found 0 widgets: the squash had run and closed the form.

`graph_inspector_test.dart`, with the closing in `_placeSquash` taken back for one run:
- "out of view it goes when its commit is immutable now, or the root" (2d) and "… when its commit was abandoned and several others are left" (2e) — `Expected: (0, false)  Actual: (1, true)`.
- "a drop's form it goes when its source … and is immutable or abandoned with several others left" (both sources; 2d, 2e) — `Expected: no matching candidates  Actual: Found 1 widget`.

`catalogue_smoke_test.dart`:
- "graph/floating-shell/controls: Save in the squash form runs the squash and closes the form" — with the demo's old operation ids: `Expected: false  Actual: <true>` (the form stayed, nothing ran).

Guards, not witnesses (green before too, the behaviour stays as it was): the untouched form closes (1d), an own New closes the form (1e), another Squash form replaces a kept one, Save runs at once on an up-to-date graph (3f), jj refuses to name its operation (3d), a refused plan does not hold Save up, an answer on its way counts after the graph was laid out again.

## Auto Run Result

Status: built

**Items:**
1. Fixed (d755d95a). Real, reproduced on a real worker: the form closed when the search no longer showed its change, when the change became divergent and when its divergent commit was rewritten. The text is now kept and the form shows it again when the change's card is selected. The inspector still closes when the graph loses the card, as it does for the describe form and the composer.
2. Fixed (d755d95a). Real, reproduced: a snapshot of a divergent @ closed the form, and so did a missing card of a drop's source; the question about unsaved descriptions then let the leaving go on. The form now follows its changes by commit, a drop's form stays open, and the question waits. Only jj's answer that a change is gone or immutable closes the form.
3. Fixed (d755d95a). Real, reproduced: the moved change went into its new parent. Save now checks for an operation the graph does not show, reloads, and squashes into the change the form was opened for. When jj combines to a text the form has not offered yet, the hint shows and nothing runs.

**Files changed:**
- `app/lib/src/features/graph/graph_inspector.dart`: the form's ends, how they follow their commits, and Save's check.
- `app/lib/src/features/graph/graph_view_model.dart`: `behind()`, whether jj has a newer operation than the graph shows.
- `app/lib/src/features/graph/view_state_cleanup.dart`: doc only; it now asks about the form's changes too.
- `app/widgetbook/folders/graph.dart`: the catalogue's stand-in names the operation its layouts show.
- `app/test/features/graph/graph_inspector_test.dart`, `app/test/features/home/unsaved_drafts_leave_test.dart`, `app/test/widgetbook/catalogue_smoke_test.dart`: the tests.
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md`, `readme.md`: what closes the form, and Save's check; not published.

**Review:** one pass with four lenses, 37 findings. Patched entries: high 0, medium 2, low 7. The two medium ones: selecting another change while Save checked lost the text and ran nothing, and Save could run over a combined text the form had not offered. Nothing was deferred. Rejected, with the reasons in full in the triage log:
- An operation between the check and the run (two findings): two calls in a row, as in the describe form.
- Every refusal to name the newest operation counts as up to date: the run reports jj's refusal.
- The form closes by its change id after the run: it was so by card key, and takes a second squash of the change within one run.
- Save can run nothing without a message (two findings): the text stays and counts; a message is a new text in the UI.
- The button stays enabled while Save checks: a second press does nothing.
- The destination is not one of the ends: false, jj refuses the Save and the text stays.
- A new layout forgets which commit jj named: until jj answers again, a moment later.
- The squash is planned twice after a reload: one cheap read.
- `answered()` waits a fixed time: the stand-in tests cover the answers without a clock.
- The form is replaced during the check: jj answers in order, and Save's plan no longer matches.
- A drop between two commits of one change loses its source: the squash changes nothing, the text stays.
- Collapsing a stack closes the form: false, the user's own act, as before.
- A drop's form that opens after its source went is checked with the next layout: jj refuses a Save until then.
- Focus after a Cancel during the check: as in the describe form.
- The selection does not follow the card: false, the describe form is the measure.
- The question is shown for one case, some branches against the stand-in only: the count and the real worker cover the rest.
- Behaviour and files beyond the items' text, and red runs not visible in the diff: false, each is needed or recorded here.

**Follow-up review (2026-12-13):** 38 findings of the four lenses and one of the check of the Witnesses entries. Patched entries: high 0, medium 0, low 5; nothing deferred.
- `graph_inspector.dart`: Save's check compares which changes went out of view, not how many, so no squash runs when the reload shows a drop's source again and loses the form's card.
- `unsaved_drafts_leave_test.dart`: a new test for a drop whose destination commit is rewritten; the test of a refused squash after a snapshot names and asserts the order that runs now.
- `Callout.prompt.md`, `readme.md` (design system, not published): Squash can show the hint under an untouched text too.
- This plan: the missing failure of one Witnesses entry is recorded.

Rejected, beside the findings the first pass had rejected already (reasons in full in the triage log):
- Another selection closes the form while the working copy is stale: decided in Story 14.98.
- The `-r` destination has no commit: wrong only for a move onto the sibling commit of a divergent parent.
- A drop from @ can take the new @ as its source: needs @ to move and the old one to leave the search within one read.
- Another Squash form replaces a kept one, and Save can run another command than the one shown: false, the intent asks for both.
- The question does not name the change: the intent rules out a new text.
- A Save stops without a message when the squash is renamed meanwhile, when the search breaks, or when another verb starts: the text stays.
- Text typed while the squash runs, and the focus after it: as before this run and as in the describe form.
- The form moves to the only commit left, stays while its Save checks, and outlives selections made elsewhere: false, as intended.
- Two questions to jj before each Save: false, row 3b needs them.
- A source abandoned while out of view: jj refuses the squash, the cleanup closes the form.
- More cases of 1d, 2b and 2c for the Squash form: they run through the lines the tests cover.

**Follow-up review recommended:** no. This pass patched nothing of high severity.

**Verification:** see "Checks after the follow-up review's patches". The full gate and coverage did not run (gate rule of this run).

**Residual risks:**
- Not checked in the running app.
- Save on a divergent @ with unsaved file changes runs nothing the first time: its own snapshot gives the card another key and the inspector closes. The text is kept under the new card. This sequence has no test of its own.
- A kept text out of view goes without a question when the user opens another Squash form.
