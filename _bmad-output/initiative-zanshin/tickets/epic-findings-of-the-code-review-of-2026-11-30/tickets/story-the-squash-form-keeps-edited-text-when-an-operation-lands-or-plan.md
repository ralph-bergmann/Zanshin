---
title: 'The Squash form keeps edited text when an operation lands or jj refuses the squash'
type: bugfix
ticket: '98'
created: '2026-12-13'
status: built
baseline_revision: 'c11aff63b37dd7eee46bcec8b27441820b9ada44'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-squash-form-keeps-edited-text-when-an-operation-lands-or.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: 'When an operation makes the graph drop the selection although the selected change still exists (a custom search no longer shows it, or its card gets another key because it becomes divergent or its divergent commit is rewritten), the inspector closes and the edited Squash text goes with it. The describe form and the composer keep their text in the same case.'
    evidence: '`GraphViewModel._land` clears the selection when the new layout lacks its key. Found by reading the code, not reproduced in the app.'
    location: 'app/lib/src/features/graph/graph_view_model.dart, _land; app/lib/src/features/graph/graph_inspector.dart, _heldSquash'
    severity: medium
    resolved: >-
      2026-12-13 — fixed (plan-14-98-closing-run, commit d755d95a): the edited form follows its change by commit; the
      text is kept while the graph shows no card of it, and shows again when its card is selected.
  - summary: >-
      Three consequences of the same cause (a card missing from the layout counts as a change that is gone):
      a snapshot of a divergent @ closes its edited Squash form, a drop's form closes when its source is not shown,
      and the question about unsaved descriptions is then answered without the user.
    evidence: |-
      A divergent card is keyed by its commit id, which a snapshot changes. `_heldSquash` needs the cards of the form's
      key and source. `UnsavedDraftsQuestion` lets the leaving go on once no unsaved text is left. The describe form's and
      the composer's drafts follow their commit through `_followCards`; the Squash form could do the same, but then the
      graph's selection has to follow too. Before this change every operation closed the form, so nothing got worse.
      Found by three review lenses reading the code, not reproduced.
    location: app/lib/src/features/graph/graph_inspector.dart, _heldSquash
    severity: medium
    resolved: >-
      2026-12-13 — fixed (plan-14-98-closing-run, commit d755d95a): only jj's answer that a change is gone or immutable
      closes the form, so a snapshot of a divergent @ and a hidden source keep it and the question waits.
  - summary: >-
      A Save in the Squash form between another program's operation and the app's reload still runs `jj squash -r`,
      so a change that was just moved is squashed into its new parent.
    evidence: |-
      The form's squash is rebuilt when the new layout lands, not when Save is pressed. The window is the time the
      repository watcher and the reload need. It existed before this change. The describe form reads the change again
      before its Save; the Squash form could do the same.
    location: app/lib/src/features/graph/graph_inspector.dart, saveSquash
    severity: low
    resolved: >-
      2026-12-13 — fixed (plan-14-98-closing-run, commit d755d95a): Save checks for an operation the graph does not
      show, reloads first, and squashes into the destination the form was opened for.
---

<intent-contract>

## Intent

**Traces:** R3, R5

**Problem:** An edited combined description in the Squash form counts as an unsaved description, but an operation that lands (a fetch's, a jj command in a terminal, a snapshot) closes the form with its text, and so does a squash that jj refuses because the working copy is stale. When the question about unsaved descriptions shows at that moment, it is answered without the user.

**Approach:** The inspector's model keeps an edited form over operations and over a stale working copy, keeps its squash aimed at the same change and the same destination, and asks jj again for the combined description. When jj proposes another one, the form shows the describe form's hint with "Load new".

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–11 hold (R3, R5).
- An unedited Squash form closes on an operation as today. Cancel, Esc and selecting another change or none close the form. The question's wording stays. The describe form and the composer keep their behaviour.
- The leaving goes on when the last unsaved text went for another reason (the change was abandoned, a running Save ended).
- A Save never squashes into another destination or from another change than the form was opened for. The command the form shows is the one Save runs.
- Comments name no story or ticket, and explain why. User-facing text stays as it is; the hint uses `inspectorDescriptionChanged` and `inspectorLoadNewDescription`.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write and read with Read, never through sed, perl, python, cat or heredocs in Bash. No inline scripts. Checks run in the foreground. The implementer does not commit.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A change of `unsaved_drafts_question.dart`: the question stays because the text stays.
- A change of when the graph drops or moves its selection. A change whose card has gone from the graph (abandoned, hidden by the search, or keyed anew because it became divergent) has no inspector, so its form closes.
- A fresh read before the Squash form's Save, as the describe form has one: the ticket does not ask for it.
- Changes in `crates/` or `packages/`. Splitting `graph_inspector.dart` is Story 14.13's.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-2 | Operation elsewhere | edited form; another program runs `jj new` on another change | form open with its text, count 1, dot on, no hint | – |
| R5-3 | Content changes | edited form for @; a file of @ changes and a snapshot lands | as R5-2 | – |
| R5-4 | Proposal changed | edited form; the destination's description changes elsewhere | text kept, the hint shows | – |
| R5-4b | Proposal says what the user typed, or the old one again, or jj would ask nothing | edited form | no hint, text kept | – |
| R5-5 | Load new | the hint shows; press Load new | the fields hold jj's new text, no hint, count 0 | – |
| R5-6a | Save after an operation | parent unchanged | `jj squash -r <change>` with the form's text | – |
| R5-6b | Save after the change was rebased onto another change | edited form | squashed into the first destination; the form shows `jj squash --from <change> --into <destination>` | – |
| R5-6c | The form's change is divergent and was @ (verb id `@`); @ moves away | edited form | Save names the form's commit, not `@` | – |
| R5-7 | Not possible | the squashed change is abandoned or immutable (for a drop: the drop's source too) | form closed, count 0, no dot | – |
| R5-8 | Refused | jj refuses for any reason, also when its snapshot wrote an operation first | form open with its text, count 1 | the refusal is reported as today |
| R5-9 | Stale | edited form; Save refused as stale | the panel shows no form while stale, count 1, dot on; after the update the form with its text; Save then works | Esc while stale does not close the hidden form first |
| R5-10 | Destination gone or immutable | edited form | form and text stay; jj's refusal on Save | refused plan is logged only |
| R5-11 | Squash asked again for the same change and destination over an edited form | jj proposes another text | text kept, hint; if jj would ask nothing now, nothing runs and the form stays | a refused plan runs the squash as today, so jj's refusal shows |
| R5-12 | Unedited | open form, not edited; an operation lands | form closed | – |
| R3-10, R3-11 | The question shows | edited form; close; an operation lands | the question stays; nothing closes until the answer | – |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart`
  - `_SquashForm` record (:164), `_squashForm` (:412), `_setSquashForm` (:1807, the only writer; keeps `unsavedDrafts` right), `_squashEdited` (:302), `_says` (:306), `draftFrom` (:269).
  - `squash` (:1309, `-r` with `_runKey`, command with the short id), `combineDrop` (:1319, `from` one id, `into` the form's key, whole `paths`, `what`), `squashFormOf` / `squashCommandOf` / `updateSquash` / `closeSquash` / `saveSquash` (:1329–1368), `_planSquash` (:2102; its `squashPlan` snapshots, then `graph.reloaded()`).
  - `_selectionChanged` (:2148) closes the form on another key, another operation, and through `_mutableNode` (:645) while stale; it calls `_fetch` with a fresh `_serial` at the end. While stale it returns before.
  - `describedMeanwhile` / `loadNewDescription` (:880–892): the describe form's counterpart.
  - `_InspectorController.onKey` (:2415) closes the squash form on Esc; `_Panel.build` (:2491) shows it only while not stale.
  - `_DescribeBody` (:3866) shows `_DescriptionChangedHint` for the describe form only; `_DescribeFormState.didUpdateWidget` (:3695) loads the model's text into the fields when it differs.
  - Class docs of `GraphInspector` (Esc, Squash) and `InspectorViewModel` (:222–225).
- `app/lib/src/features/graph/graph_view_model.dart` — `_onlyDirectParent` (:917) answers the one shown parent's card over a direct edge; `_land` (:1262) clears a selection the layout lacks; `_fail` (:1374) keeps layout and selection while stale; `_refused` (:859) reloads only for a stale refusal.
- `app/lib/src/features/graph/graph_card.dart` `graphRunKey` (:320) — `@` for a divergent working-copy card, else the key.
- `crates/zanshin-jj/src/squash_split.rs` (read only) — `-r` is `--from X --into <its one parent>`; `-r` with `--from`/`--into` refuses; an edited text is written whether or not jj would combine.
- `app/test/features/graph/graph_inspector_test.dart` — `_Details` (:125; `combined`, `dirty`, `refusePlan`, `holdPlan`, `plannedSquashes`, `show` takes `c<key>` or a key, not `@`), group `Squash into parent` (:6926) with `openSquash`, `type`, `unsaved`, `shown`; `reload`, `_layout(op, mutableFlags:)`, `staleError`. Tests whose expectation changes: "it goes with the form: a new operation landed", "it goes when the working copy gets stale without an operation", "Squash asked again, the plan's snapshot writing an operation: the form shows the new prefill".
- `app/test/features/home/unsaved_drafts_leave_test.dart` — the mounted window over a real worker: `_Project` (`first` ← `second` = @ with `a.txt`), `squash`, `elsewhere`, `leave`, `sheetIn`, `press`, `edited`, `summary`.
- `app/test/features/projects/worker_project_repos_test.dart` (:285) — how a test makes a really stale working copy: `workspaceAdd`, then `restore(into:)` from the second workspace.
- Design system: `components/controls/ConfirmDialog.prompt.md` (:23), `readme.md` (changelog, after :132), `components/surfaces/Callout.prompt.md` (:13).

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/home/unsaved_drafts_leave_test.dart` -- test first, on the baseline, over the real worker: R5-2, R5-3, R5-6a (a squash of a change that is not @, read back from the op log and `show`), R5-6b (rebase elsewhere), R5-8 with a snapshot written by the refused squash, R5-9 with a really stale working copy and `updateStale`, R3-10/11; record under Implementation Notes which of the two cases reproduce and whether a refused squash writes a snapshot operation (requirement 1)
- [x] `app/test/features/graph/graph_inspector_test.dart` -- test first: the other rows, typed into the fields and read from them; correct the three tests named in the Code Map
- [x] `app/lib/src/features/graph/graph_view_model.dart` -- make the one-direct-parent lookup public -- the inspector needs the same rule
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- the model and the form as in the Design Notes; docs
- [x] `ConfirmDialog.prompt.md`, `readme.md`, `Callout.prompt.md` of the design system -- what closes the form now, the hint in the Squash form; one dated changelog line in the form of its neighbours

**Acceptance Criteria:**

- R5 (2, 3): WHEN an operation lands and the squashed change is still a mutable card, the system shall keep the edited Squash form open with its text.
- R5 (4, 5): IF jj proposes another combined description, THEN the system shall show "The description changed since you opened this." over the kept text, and Load new shall put jj's text into the fields and remove the hint.
- R5 (6): WHEN the user saves after an operation landed, the operation log shall show the squash of the same change into the same destination, with the form's text as its description.
- R5 (7): IF the squashed change is gone or immutable after an operation, THEN the system shall close the form and drop its count and the dot.
- R5 (8, 9): IF jj refuses the squash, THEN the system shall keep the text, and after a stale working copy is updated the inspector shall show the form with it.
- R3 (10, 11): WHILE the question shows and edited text is left, an operation that lands shall neither answer it nor close, switch or quit.

## Implementation Notes

- **Reproduction (requirement 1), over the real worker on the unchanged code:** both cases reproduce. An operation elsewhere closes the edited form and drops its text. A Save refused as stale does the same. A refused squash can write a snapshot operation: with a dirty working copy and the change made immutable by the repository config, jj snapshots, writes the operation, then answers `jj.immutable`. That operation closed the form too.
- **The form opened during an operation:** when an operation lands while jj plans, the form's squash and command are built from the new layout, not from the one the plan began with. Otherwise a divergent @ that moved away meanwhile would be squashed as `@`.
- **The parent cannot be read:** when `show` refuses after the plan asked for a text, the refusal is reported as the squash's and no form opens. Without the destination the form could not keep its promise.
- **Asked again while a landing is read:** the landing asks jj itself, later, so the user's older answer does not overwrite the proposal.
- **`_layout` in `graph_inspector_test.dart`** takes other flags, m's parent, @'s card and replaced keys; `_cells` and `_edges` became functions for that.

- **A Save that finds nothing to squash (from the review):** when a drop's file no longer differs, jj answers "Nothing changed." and writes neither an operation nor the description. The form now stays open with its text then.
- **A drop from `@` (from the review):** its source is the working copy of the layout the drop was made in, as long as that card still exists; else the plan's snapshot rewrote it, and it is the working copy now.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 43 findings — high 0, medium 9, low 28, false 6, maybe-false 0
- findings:
  - Blind Hunter:
    - `[low]` `[patch]` Esc while stale can still drop the hidden text, against the doc of `squashShows` — true: the next Esc ends the selection, and the ticket says Esc and selecting nothing close the form. The behaviour stays; the doc now says it.
    - `[low]` `[reject]` a drop's source that becomes immutable without an operation does not close the form — true, but the text is kept and jj refuses the Save; it needs a config change while a drop's form is open, and the fix adds a second rule.
    - `[low]` `[reject]` `-r` is kept by change id, so it can go into another commit of a divergent parent — true only when the change moves between two commits of one divergent parent while its form is open; the fix would have to follow commits.
    - `[low]` `[reject]` the late `graph.run(squash)` uses ids from before the waits — needs a divergent @, an edited form of another squash on the same card, and @ moving within the plan's milliseconds; the run right after the plan has had the same window before.
    - `[low]` `[reject]` a form opened after an operation landed during planning can start from an older text without a hint — needs a foreign operation within the plan's milliseconds; the next operation shows the hint, and a second plan for each opening costs more than it helps.
    - `[low]` `[reject]` after a refused re-plan the hint can offer an older text — true, but Load new is the user's choice, and jj reports the refusal on Save.
    - `[low]` `[defer]` Save can squash into a new parent before the app has read the operation — true, and so before this change; deferred.
    - `[low]` `[patch]` another squash on the same change replaces the typed text, and the docs leave it out — the behaviour existed before and has its own tests; added to the list in `ConfirmDialog.prompt.md`.
    - `[low]` `[patch]` the refused read of the parent has no test — widget test added.
    - `[low]` `[patch]` no real-worker test covers the hint, and the rebase test skips it — real-worker test for the hint and Load new added; the rebase test now expects no hint.
    - `[low]` `[patch]` a test comment fits only one of its two cases — reworded.
  - Edge Case Hunter:
    - `[low]` `[patch]` Esc while stale reaches the selection — same entry as the Blind Hunter's first.
    - `[medium]` `[patch]` a Save that changes nothing closes the form and loses the text — reproduced over the real worker; `saveSquash` closes the form only when jj wrote an operation.
    - `[medium]` `[defer]` a drop's source that the search no longer shows closes the form — true by the code; same cause as the dropped selection, every operation closed the form before.
    - `[medium]` `[defer]` a divergent change that is rewritten gets a new card key, so its form closes — true by the code; the graph dropped that selection before this change too.
    - `[low]` `[reject]` a config write makes the drop's source immutable — as the Blind Hunter's second.
    - `[low]` `[patch]` a drop from a divergent `@` takes the new @ when it moves while jj plans — reproduced in a widget test; the source is now taken from the layout the drop was made in.
    - `[low]` `[reject]` an operation between the plan's answer and the opening — as the Blind Hunter's fifth.
    - `[low]` `[reject]` a plan refused once and then a squash that runs loses the typed text — the plan says a refused plan runs the squash; both calls make the same checks one after the other, so a different answer needs a change in between.
    - `[low]` `[reject]` the form shown again after the stale time takes the focus and selects Summary — true; a describe form with a kept draft does the same when it shows again.
    - `[medium]` `[defer]` claim: the form closes although the change is still a mutable card, when its key changes — same entry as the divergent change above.
    - `[medium]` `[patch]` claim: a Save that writes nothing still closes the form — same entry as the second.
  - Verification Gap Reviewer:
    - `[low]` `[patch]` no test checks which squash jj is asked about again — assertion added to the "Save after an operation" test.
    - `[low]` `[patch]` the destination is never tested while the graph hides the parent — widget test added.
    - `[low]` `[patch]` a refusal while reading the parent has no test — same entry as the Blind Hunter's.
    - `[low]` `[patch]` another squash that needs no description is not tested over an edited form — widget test added.
    - `[low]` `[patch]` the typed text kept for another squash with the same combined text lost its test — widget test added.
    - `[medium]` `[defer]` the edited form loses its text when the card's key changes — same entry as the divergent change above.
  - Intent Alignment Auditor:
    - `[medium]` `[defer]` the text goes when the graph drops the selection, and an open question is then answered — true by the code; the selection was dropped so before this change. Added to the deferred items.
    - `[medium]` `[defer]` a drop's source must be a shown card — same entry.
    - `[low]` `[patch]` Esc while stale can drop the hidden text — as the Blind Hunter's first.
    - `[low]` `[defer]` requirement 6 holds from the moment the app has read the operation — as the Blind Hunter's seventh.
    - `[false]` `[reject]` an unedited form now survives staleness — it holds nothing the user typed, and the operation of the update closes it as any other does.
    - `[false]` `[reject]` Squash asked again keeps the typed text — intended, and nothing is lost: the hint offers jj's text.
    - `[false]` `[reject]` Squash asked again runs nothing when jj would ask nothing — intended: running it would drop the typed text; Save runs it.
    - `[low]` `[patch]` opening the form needs a second read whose refusal opens no form — tested now, see above.
    - `[low]` `[reject]` a content change in the destination is not tested — the rule does not look at which files an operation changed, so the tests of requirements 2 and 3 run the same code.
    - `[low]` `[patch]` requirements 4 and 5 are tested with a scripted proposal only — real-worker test added.
    - `[false]` `[reject]` requirement 7 reads the count, not the window's dot — the dot follows `unsavedDrafts` (the window tests show it), and the real-worker test abandons the change and sees the leaving go on.
    - `[false]` `[reject]` a squashed change that became immutable closes the form although jj would refuse — requirement 7 asks for exactly that.
    - `[false]` `[reject]` the stale copy is updated through the model, not the notice's button — the button calls the same method, and that path has its own tests.
    - `[medium]` `[defer]` the question is not tested for a dropped selection — same entry as the auditor's first.
    - `[low]` `[reject]` the ticket's Verify line was not run in the app — the real-worker test takes the same steps in the mounted window (`jj new` on another change from a second handle); named as a risk.

## Design Notes

- **Form state:** `_SquashForm` gains `proposed` (jj's latest combined description; `combined` stays the base the text is compared with), `source` (the squashed change's card key: the form's key, for a drop the card its `from` names, `@` resolved when the form opens) and `destination` (for `-r` the parent's change id, read with `show` of the key once the plan asked for a text; null for a drop, whose `into` is the form's key). Give the record a small private copy function if more than two places rebuild it.
- **Landing** (`_selectionChanged`): the form closes when the selection is not its key or its card is gone, the root or immutable; staleness no longer closes it. Only when the operation changed, it also closes when it is unedited, when its card is hidden, or when the drop's source is gone, hidden or immutable. Otherwise its squash and command are built again from the new layout, in the same call, so no Save can run an old one: run ids through `graphRunKey`, shown ids short; `-r` while the one direct parent's change id is still `destination`, else `--from <change> --into <destination>`. Keep paths and `what` of a drop.
- **Asking again:** where `_selectionChanged` starts `_fetch`, an open form also asks `squashPlan` for its squash. Take the answer only for the same `_serial` and the identical squash. Null means jj would ask nothing: `proposed` goes back to `combined`. A refusal is logged and changes nothing; jj's reason shows on Save. The plan may snapshot and so write one more operation, which settles at the next landing.
- **Why a lost or immutable destination does not close the form:** requirement 7 names the squashed change only, and requirement 8 keeps the text after any refusal.
- **Hint:** shown when `proposed` differs from `combined` and the text does not say `proposed` (`_says`). Load new sets `combined` and the text to `proposed`.
- **Asked again by the user:** the same squash means the same key and the same `destination`, for a drop the same source and paths. Then an edited text stays, its base too, with the new proposal; when jj would ask nothing now, the open form stays and nothing runs. Another squash keeps today's rule: the text stays only for the same combined description.
- **Esc while stale:** the form is hidden then, so Esc goes on to the next step instead of closing it unseen.

## Verification

**Commands:**

- `cargo make test-app test/features/graph test/features/home test/features/window test/app test/architecture test/l10n` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- expected: unchanged

**Manual checks (if no CLI):**

- The edited Squash form with the hint, rendered once with the app's fonts: the hint sits between the fields and the footer as in the describe form.

**Outcomes (2026-12-13):**

- `cargo make test-app test/features/graph test/features/home test/features/window test/app test/architecture test/l10n`: 2320 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings (the first run had 9, all in the new code; fixed).
- `dart format --set-exit-if-changed lib test widgetbook`: 438 files, 0 changed.
- Render check: one temporary golden of the inspector with the hint, with Inter and JetBrains Mono. The hint is between Details and the footer with the command, Cancel and Squash. The render hook is removed.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.
- After the review's patches: the same test command 2327 passed; the analyze step 0 findings; the format check 438 files, 0 changed.

**Witnesses:**

"Old rule" is the production code with the old closing rule (another key, another operation, or not mutable or stale). The tests marked * were also red on the fully unchanged code, before any production change. "Taken back" names the one part that was removed for the run.

`unsaved_drafts_leave_test.dart` (real worker):

- * "an edited Squash form stays open with its text when another program starts a new change elsewhere; …" — `Expected: not null  Actual: <null>` (the form is open).
- * "… when a snapshot takes in the change's own files" — `Expected: not null  Actual: <null>`.
- "an edited Squash form whose change another program moves onto another parent still squashes into the first one" — old rule: `Expected: not null  Actual: <null>`. On the unchanged code its only run stopped in a mistake of its setup, since fixed.
- * "a squash jj refuses after its snapshot wrote an operation leaves the Squash form open with its text" — `Expected: not null  Actual: <null>`, after `isSnapshot` was true.
- * "a squash refused as stale keeps the text: …" — `Expected: (true, 1)  Actual: (false, 0)`.
- * "an operation that lands under the question about the Squash form's text does not answer it" (close, switchProject, quit) — `Expected: (1, null)  Actual: (0, true)`.
- "the question about the Squash form's text goes and the leaving goes on once the change is abandoned" — keeps today's behaviour, so no red run of its own. It failed only as a follow-up of the test before it.

`graph_inspector_test.dart`, group "its text counts as an unsaved description":

- * "Squash asked again, the plan's snapshot writing an operation: the typed text stays under the hint" — `Expected: (mine, B)  Actual: (C, D)`.
- * "Squash asked again when jj would ask nothing runs nothing …" — `Expected: empty  Actual: [Instance of 'GraphSquash']`.
- "Squash asked again with a refused plan runs the squash, …" — the refused branch taken back: no squash ran, `actions.ran.single` threw.
- "Squash asked again after the change got another parent is another squash: …" — the destination taken back from the comparison: `Expected: (C, D)  Actual: (mine, B)`.
- * "an operation that lands leaves the typed text; once jj would combine to another text a hint says so, and Load new shows that text" — `Expected: an object with length of <2>`, one plan only.
- * "the hint goes and the typed text stays once jj proposes …" (what the user typed, the old text again, nothing) — `Expected: exactly one matching candidate`, no hint.
- * "Save after an operation runs what the form shows: …" — `Found 0 widgets with text "jj squash -r mmmmmmmm"`.
- * "Save of a divergent working copy names its commit once @ moved away" — `Found 0 widgets with text "jj squash -r vvvvvvvv/1"`.
- "the form opens for the change it was asked for when @ moves away while jj plans" — the new naming taken back: `Found 0 widgets with text "jj squash -r vvvvvvvv/1"`.
- * "the form keeps its text when the parent left the repository / became immutable, and after the refused Save" — no Save button, the form was closed.
- "a drop's form: after an operation Save runs the same drop from …" — old rule: no field to read, the form was closed.
- "a drop's form: it goes when its source left the repository / became immutable / is hidden" — the source taken back from the check: `Expected: no matching candidates  Actual: Found 1 widget with type "EditableText"`.
- * "a drop's form: the same drop again keeps the typed text" — `Expected: (mine, B)  Actual: (C, D)`.
- "a drop's form: the drop of another file starts anew" — the paths taken back from the comparison: `Expected: (C, D)  Actual: (mine, B)`.
- * "while the working copy is stale it counts without its form, …" — `Expected: (1, true)  Actual: (0, false)`; with only the stale check of Esc taken back: `Expected: (0, mmmmmmmmmmmm)  Actual: (1, mmmmmmmmmmmm)`, Esc closed the hidden form.
- "a new operation closes the squash form: …" and "the plan's own snapshot operation leaves the squash form open; a later operation closes it" (both existed before) — the rule for an unedited form taken back: `Expected: no matching candidates`, one found.

Added by the review:

- "a drop's Squash form keeps its text when its file no longer differs and the squash changes nothing" (real worker) — before the fix: `Expected: not null  Actual: <null>` after the Save.
- "a drop's form: a drop from @ stays the one of that change when @ moves away while jj plans" — before the fix: `Expected: 'd0d0d0…'  Actual: 'wwwwwwwwwwww'`.
- "an edited Squash form says so when another program describes the parent; Load new shows what jj combines now" (real worker) — asking jj again taken back: no hint, `Expected: true  Actual: <false>`.
- "Save after an operation runs what the form shows: …", its new check of what jj is asked — asked for `-r` always: `Expected: (null, mmmmmmmmmmmm, gggggggggggg)  Actual: (mmmmmmmmmmmm, null, null)`.
- "Save after an operation names the parent by its change when the graph does not show it" — the parent taken from its card: the test failed.
- "a refusal to show the change whose parent the form needs is reported; no form opens, nothing runs" — the report taken back: no outcome, the test failed.
- "a drop's form: the drop of another file that jj combines to the same text keeps the typed one …" — the rule taken back: `Expected: 'mine'  Actual: 'A'`.
- "a drop's form: another squash of the change that asks for no description runs" — the run taken back: no squash ran, the test failed.

## Auto Run Result

Status: built

**Summary:** An edited Squash form stays open with its text when an operation lands and after a squash that jj refuses, also while the working copy is stale. It keeps squashing the same change into the same destination. When jj now combines the descriptions to another text, the form shows "The description changed since you opened this." with Load new. The question about unsaved descriptions therefore waits for the user.

**Reproduced (requirement 1):** both cases, over a real worker on the unchanged code. A squash jj refuses can write a snapshot operation first.

**Files changed:**

- `app/lib/src/features/graph/graph_inspector.dart` — what closes the form, what Save runs after an operation, the hint and Load new, Esc while stale.
- `app/lib/src/features/graph/graph_view_model.dart` — `onlyDirectParent` is public.
- `app/test/features/graph/graph_inspector_test.dart`, `app/test/features/home/unsaved_drafts_leave_test.dart` — the tests under Witnesses.
- `_bmad-output/implementation-artifacts/design_system/`: `components/controls/ConfirmDialog.prompt.md`, `components/surfaces/Callout.prompt.md`, `readme.md` — the new rules and one changelog line. Not published.

**Review:** 43 findings from four lenses, 0 high.

- Patched: 1 entry at medium (a Save that squashes nothing kept no text) and 10 at low (the source of a drop from `@`, a doc comment, a design-system text, a test comment, six test gaps).
- Deferred: 2 entries, as three items. A card that leaves the graph although its change exists closes the form (medium). A Save before the app has read another program's operation uses the old layout (low).
- Rejected, with the reasons in the triage log: a drop's source made immutable by a config change; another commit of a divergent parent; three cases that need a foreign operation within the plan's milliseconds; an older text under the hint after a refused plan; a plan refused once before a squash that then runs; the focus when the form shows again; a separate test for the destination's files; the check in the running app; and six that were no defect.

**Follow-up review recommended:** no (patched: high 0, medium 1, low 10).

**Verification:** the targeted checks above pass: 2327 app tests, the analyze step with 0 findings, the format check. The full gate is the loop's.

**Residual risks:**

- The change was not tried in the running app. The real-worker tests take the ticket's steps in a mounted window.
- An operation under an edited form now costs one more `squashPlan`.
- The deferred case with a divergent @ still loses text (see `deferred`).
