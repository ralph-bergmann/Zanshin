---
title: 'Text typed in the Squash form counts as an unsaved description'
type: feature
ticket: '93'
created: '2026-12-12'
status: done
baseline_revision: 'e6a6d0e78495ed13310f38c09bfee08244962cf6'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-text-typed-in-the-squash-form-counts-as-an-unsaved-descripti.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      An operation that lands (a fetch's, a jj command in a terminal, a snapshot) closes an edited Squash form with its
      text; when the question about unsaved descriptions shows at that moment, it goes too and the app closes, switches
      or quits without the user's answer.
    evidence: |-
      InspectorViewModel._graphChanged closes the form on every new operation, so the last unsaved text is gone and
      UnsavedDraftsQuestion._draftsChanged lets the leaving go on. Both rules are older than this change, and the ticket
      names keeping the text after a new operation as a non-goal. The describe form's and the composer's texts survive
      such an operation. Found by reading the code, not reproduced. A question for Ralph; proposal: keep an edited
      Squash form open over an operation that changed neither the change, its parent nor their descriptions.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart _graphChanged; unsaved_drafts_question.dart _draftsChanged
    severity: medium
    resolved: >-
      2026-12-13 — handed on: Story 14.98
  - summary: >-
      A squash jj refuses because the working copy is stale, or whose snapshot wrote an operation before the refusal,
      closes the Squash form and drops its text, although a refused squash keeps the text otherwise.
    evidence: |-
      A stale refusal makes GraphViewModel reload; the stale graph, like a new operation, closes the form. It was so
      before this change, and the ticket forbids changing when the form closes. Found by reading the code, not
      reproduced; that a refused squash can write a snapshot operation was not checked against jj. Decide it together
      with the item above.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart _graphChanged
    severity: medium
    resolved: >-
      2026-12-13 — handed on: Story 14.98
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** Closing, switching and quitting ask before they drop an unsaved text of the describe form or the composer, but the combined description typed in the Squash form is lost without a word: the form keeps its text to itself, so neither the edited dot nor the question knows it.

**Approach:** The inspector's model keeps the Squash form's text while the form is open and counts it, when it differs from the prefill, as one more unsaved description. The dot and the question follow from that count. When the form closes, the text goes and no longer counts.

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–9 hold (R3).
- "Differs from its prefill" is the rule the describe form and the composer use (`_says`): a text that Squash would send as the combined description jj proposed, or that still holds the prefill, is no edit.
- What the model counts is the text the form shows.
- Comments name no story or ticket. User-facing text stays as it is.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write and read with Read, never through sed, perl, python, cat or heredocs in Bash. No inline scripts. Checks run in the foreground. The implementer does not commit.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A change of when the Squash form opens and closes on the screen; a change of the question's wording, its model (`unsaved_drafts_question.dart`) or the window's dot.
- Keeping the Squash form's text when the form closes because another change is selected or a new operation lands.
- A change of the describe form's and the composer's drafts, of their rule or of `dropDrafts` / `draftsOutOfView`; kept drafts the inspector cannot show are Story 14.97's, the double question of a clone is Story 14.94's.
- Changes in `crates/` or `packages/`.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-2 | Edited | a text typed into Summary or Details of the open Squash form | the edited state (the dot) is on, the count is 1 | – |
| R3-6 | Unedited | the form just opened; the prefill typed back | no dot, count 0, leaving asks nothing on its account | – |
| R3-3, R3-5 | Leave, Cancel | an edited Squash form; close the project; Cancel | "Discard your unsaved description?"; then the form is open with the typed text and the dot is on | – |
| R3-4 | With another draft | a describe draft of another change and an edited Squash form; leave | "Discard 2 unsaved descriptions?" | – |
| R3-7 | Closes | Squash ran; Cancel; Esc; another change selected; a new operation lands | the count and the dot go with the form | – |
| R3-7b | Change turns immutable without an operation | a config write makes the form's change immutable: the form leaves the screen | the text does not count, and the form does not come back | – |
| R3-8 | Refused | jj refuses the squash | the form stays with its text, count 1, dot on | the refusal is reported as today |
| R3-9a | Squash asked again for the same change, no new operation | Change › Squash into Parent while the edited form is open | the form keeps the typed text, which counts | – |
| R3-9b | Squash asked again, the plan's snapshot writes an operation | as above with a changed working copy | the form shows the new prefill, count 0 | – |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart`
  - `InspectorViewModel` — `_squashForm` record (:362) `{key, initial, squash, command}`; `squashFormOf` (:1251, read by `_InspectorController.onKey`, `_Panel.build`, `_DescribeController.save` and the tests as "is it open", and as the form's `initial`); `closeSquash` (:1257); `saveSquash` (:1266); `_planSquash` (:1893, sets the form after two awaits); `_graphChanged` (:1923, closes it at :1954 on another key, another operation or a stale working copy, but returns early at :1933 when key, operation and staleness are the same, as after a config write); `unsavedDraftCount` (:424), `unsavedDrafts` (:421), `_draftsChanged` (:1605), `_says` (:258), `draftFrom` (:238), `_mutableNode` (:586), class doc (:162).
  - `_DescribeFormState.didUpdateWidget` (:3467) — a squash form never takes a new `initial`. Its `State` is keyed `squash <key>`, so it outlives a form that closes and reopens within one frame.
  - `_DescribeController.changed` (:3534) — drops a squash form's text.
- `app/lib/src/features/graph/unsaved_drafts_question.dart`, `app/lib/src/features/home/project_scope.dart` — read `unsavedDraftCount` and `unsavedDrafts`; nothing to change.
- `app/lib/src/features/graph/graph_view_model.dart` `configChanged` — reloads the layout at the same operation.
- `app/test/features/graph/graph_inspector_test.dart` — group `unsaved drafts` (:2609) and group `Squash into parent` (:6813): `details.combined` is the plan's answer, `details.dirty` makes the plan write an operation, `actions.refuse` refuses, `_chooseFromSquashMenu`, `source.respond`, `_layout(flags)`; the test at :6852 has a reason text that says the form keeps no draft.
- `app/test/features/home/unsaved_drafts_leave_test.dart` — the mounted project window over a real worker: `_Project` (`first` ← `second` = @, both described, so squashing `second` opens the form), `describe`, `leave`, `sheetIn`, `press`, `edited`, `summary`.
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md` (:23), `_bmad-output/implementation-artifacts/design_system/readme.md` (changelog, newest last in the block of :124–125).

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/home/unsaved_drafts_leave_test.dart` -- test first, on the baseline: type into the Squash form opened from the inspector, leave with close: nothing asks (requirement 1; record it under Implementation Notes); then the same test with Cancel (R3-3, R3-5) and one with a describe draft of the other change (R3-4) -- the real worker plans the squash
- [x] `app/test/features/graph/graph_inspector_test.dart` -- test first: the other matrix rows, typed into the form's fields -- the fakes reach the refusal, the immutable change and the plan's snapshot
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- the model keeps and counts the text; docs of the class, `unsavedDrafts` and `unsavedDraftCount` name the Squash form -- Design Notes
- [x] `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md`, `readme.md` -- the Squash form is the third place that counts, until it closes; one dated changelog line in the form of its neighbours -- requirement 9

**Acceptance Criteria:**

- R3 (2, 6): WHILE the Squash form's text differs from its prefill, the system shall show the project window as edited, and WHILE it equals the prefill it shall not do so on the form's account.
- R3 (3, 4, 5): WHEN the user leaves the project with such a text, the system shall ask the question with the count that includes it, and Cancel shall leave the form open with the text.
- R3 (7): WHEN the Squash form closes, the system shall stop counting its text.
- R3 (8): IF jj refuses the squash, THEN the system shall keep the form, its text and its count.
- R3 (9): `ConfirmDialog.prompt.md` shall name the Squash form as the third place that counts.

## Implementation Notes

- **Reproduced on the baseline (requirement 1):** over the real worker, a text typed into the Squash form and then a
  close, a switch or a quit: no question shows and the leaving goes on at once (found 0 questions, answer `true`;
  expected 1 question, no answer yet).
- **Resize:** the panel passes the form's text down through two `LayoutBuilder`s. A resize builds the top part again with
  the text of the panel's last build, so `_PanelTop` reads the form's text from the model. Without that, a form that
  follows its `initial` puts the prefill back over the typed text.
- **Asked again:** `_planSquash` takes over the open form's text only when jj proposes the same combined description
  again. Another one (a drop of files onto the same change) belongs to another squash, so the form shows its prefill;
  the old text would describe the wrong squash. The first version kept every edited text; changed after the review.
- **After the review** the patches were applied in the main session, because the implementing subagent can only be
  continued in the background.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 30 findings — high 0, medium 6, low 21, false 3, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[defer]` An operation that lands while the question shows closes the Squash form, so the question goes and the leaving goes on — true. That the form and its text go with a new operation is the ticket's requirement 7 and non-goal, and the question goes with the last unsaved text since the story before. Nothing is left to save then, but the user sees neither. Deferred as a question for Ralph.
    - `[low]` `[patch]` The design text is wrong for the Squash form (Cancel in the leave sheet, why the question goes by itself, what closes the form) — `ConfirmDialog.prompt.md` corrected in the three places.
    - `[low]` `[patch]` An edited text is reused for a different squash onto the same change — a drop selects its target first, which closes a form on another change, so only a second squash within the plan's milliseconds meets it. The text now stays only for the same combined description.
    - `[low]` `[patch]` No test for an edited form that receives a different squash — test added.
    - `[low]` `[reject]` Squash asked again keeps or drops the text depending on a snapshot — a new operation closes the form (requirement 7); keeping its text then is the ticket's non-goal.
    - `[low]` `[reject]` A second squash without a combined description runs at once over an edited form — the same plan needs an operation that changed a description, which closes the form anyway; another squash meets the form only within the plan's milliseconds. The code did so before.
    - `[medium]` `[patch]` Closing on a stale working copy is untested and not in the comment — test added, the comment names it.
    - `[low]` `[reject]` `squashing` is passed down as text that can be out of date — the fallback is used only when the model's form is closed, when no text is left to overwrite; changing the parameter touches four widgets.
  - Edge Case Hunter
    - `[low]` `[patch]` Another drop runs with the old text — the Blind Hunter's third; same patch.
    - `[medium]` `[defer]` The question answers itself when an operation lands — the Blind Hunter's first; deferred with it.
    - `[low]` `[patch]` The design text promises that the text survives a Cancel in the leave sheet — corrected.
    - `[low]` `[patch]` The design text's list of what closes the form is not complete — corrected.
    - `[low]` `[reject]` A focused field has no caret after the form loaded a new prefill — needs Squash asked again over an open form with a file changed on disk; the describe form loads a newer description the same way.
  - Verification Gap
    - `[medium]` `[patch]` No test types into a drop's form and saves it — the drop test types now and reads the command, the squash and the text.
    - `[low]` `[patch]` No test for an edited form that takes another drop's squash — the Blind Hunter's fourth; the new test also reads the command and the squash that Squash runs.
    - `[medium]` `[patch]` No test for the stale working copy — the Blind Hunter's seventh; same patch.
    - `[medium]` `[defer]` A squash refused because the working copy is stale closes the form with its text — true, and so before this change. Requirement 8 wants the text kept, the boundary "when the Squash form opens and closes" wants no change. Deferred with the first one.
  - Intent Alignment
    - `[false]` `[reject]` A line break after Details sets no dot — Squash would send the same description; the describe form and the composer use the same rule, and the ticket wants the text to count like them.
    - `[low]` `[patch]` The prefill typed back is read at the model only, not at the window — window test added.
    - `[low]` `[patch]` The closed form is read at the model only — the same test closes the form and reads the window's edited state.
    - `[low]` `[reject]` The tests ask `mayClose`, not ⌘W or a switch — the callers have their own tests, one of them a real switch through the session.
    - `[low]` `[reject]` No test with a composer draft or a describe draft of the same change — the count is a sum over both kinds of drafts, each tested.
    - `[low]` `[reject]` The dot after a refusal is the model's flag, and the refusal is a stand-in's — one listener copies the flag to the window, and the window test reads it.
    - `[false]` `[reject]` The plan's record of the reproduction is not in the diff — the plan was left out of the reviewed diff on purpose; it is committed with the change.
    - `[low]` `[reject]` The ticket's ⌘W check was not run in the app — an unattended run cannot reach the native menu; it is under residual risks.
    - `[low]` `[defer]` A refusal that also writes an operation is not settled — deferred with the stale refusal.
    - `[low]` `[reject]` The form does not come back when its change turns mutable again — on the screen it went before too, and it came back without the typed text.
    - `[low]` `[reject]` Squash asked again after a new operation shows the new prefill — see the Blind Hunter's fifth.
    - `[low]` `[reject]` A drop over an unedited form shows the new description — wanted: the form shows what its Squash would write.
    - `[false]` `[reject]` Squash asked again compares the typed text with the newest description — the text stays only when both descriptions are the same.

## Design Notes

- **State:** `_squashForm` holds the combined description (the base) and the text in the fields in place of `initial`; `squashFormOf` answers the text in the fields, so the form's `initial` is always the model's text. One private setter assigns `_squashForm` and calls `_draftsChanged`, so no path can forget it: open, edit, close, `_graphChanged`.
- **Count:** `unsavedDraftCount` adds one when the form is open and `!_says(text, combined)`. The form's text is no `_KeptDraft`: it dies with the form, so `dropDrafts` and `draftsOutOfView` do not need it.
- **The form follows the model:** in `didUpdateWidget` a squash form loads `initial` when it differs from its fields. It differs only after a squash asked again (R3-9b), because every edit goes to the model at once. For R3-9a `_planSquash` takes over the text of a form that is still open for the same key and the same combined description.
- **Immutable without an operation:** `_graphChanged` decides about closing before its early return, and also closes when the selection's node is gone, the root or immutable. On the screen the form goes in this case today already.

## Verification

**Commands:**

- `cargo make test-app test/features/graph test/features/home test/features/window test/app test/architecture test/l10n` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- expected: unchanged

### Verification notes

Checks, all run in the foreground on the finished change:

- `cargo make test-app test/features/graph test/features/home test/features/window test/app test/architecture test/l10n`:
  2243 tests, all passed (after the review patches; 2240 before them).
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed lib test widgetbook` in `app/`: 438 files, 0 changed.
- Not run: the full gate (the story loop runs it), and the ticket's check in the running app (⌘W over an edited Squash
  form).

Witnesses in `unsaved_drafts_leave_test.dart` (real worker):

- "a combined description typed in the Squash form asks before a close / switchProject / quit: …", on the baseline:
  expected `(1, null)`, actual `(0, true)`.
- "another change's typed description and an edited Squash form are two", on the baseline: found 0 widgets with text
  "Discard 2 unsaved descriptions?".
- "a Squash form opened and not edited shows no dot and asks nothing", with every open form counted: expected `false`,
  actual `true`.

Witnesses in `graph_inspector_test.dart`, group "its text counts as an unsaved description" (count, dot):

- "from the first edit of Summary or Details until the prefill is typed back", on the baseline: expected `(1, true)`,
  actual `(0, false)`; with every open form counted: expected `(0, false)`, actual `(1, true)`.
- "it goes with the form: Squash ran / Cancel / Esc / another change is selected / a new operation landed", on the
  baseline: expected `(1, true)`, actual `(0, false)`; with a close that does not report: expected `(0, false)`, actual
  `(0, true)`.
- "it goes when the change turns immutable without an operation, and the form does not come back", without the check for
  a mutable change: expected `(0, false)`, actual `(1, true)`.
- "a squash jj refuses leaves the form with its text, which still counts", on the baseline: expected `(1, true)`, actual
  `(0, false)`.
- "Squash asked again without a new operation keeps the typed text, which still counts", on the baseline: expected
  `(1, true)`, actual `(0, false)`; without taking over the text: expected `'mine'`, actual `'A'`.
- "Squash asked again, the plan's snapshot writing an operation: the form shows the new prefill", on the baseline:
  expected `(C, D)`, actual `(mine, B)`.
- "a drop that asks for another combined description replaces an unedited one", on the baseline: expected `(C, D)`, actual
  `(A, B)`.
- "the typed text stays in the fields while the inspector is resized", with the panel's text as `initial`: expected
  `'mine'`, actual `'A'`.

Added after the review, each seen failing with its part of the change taken back:

- `unsaved_drafts_leave_test.dart`, "the dot goes when the Squash form's prefill is typed back, and when the edited form
  closes", with a close that does not report: expected `false`, actual `true`.
- `graph_inspector_test.dart`, "a combine drop opens the squash form on T; Save runs the drop with the edited text" (it
  types now), with an edit that stores `jj squash -r` in place of the form's squash: expected `['wwwwwwwwwwww']`, actual
  `[]`.
- "a drop that asks for another combined description replaces an edited one", with every edited text kept: expected
  `(C, D)`, actual `(for the squash into the parent, B)`.
- "it goes when the working copy gets stale without an operation", with only the immutable change checked: expected
  `(0, false)`, actual `(1, true)`.

The comments and the two design texts change no behaviour. The look of the form, the dot and the question did not change,
so no screenshot was compared.

## Auto Run Result

Status: built

A combined description typed in the Squash form now counts as an unsaved description: the project window shows the edited
dot, and closing, switching and quitting ask first. Cancel leaves the form open with the text. Once the form closes, its
text no longer counts.

**Files changed**

- `app/lib/src/features/graph/graph_inspector.dart` — the model holds the form's text beside jj's combined description and counts it while the two differ
- `app/test/features/home/unsaved_drafts_leave_test.dart` — the question, the count and the dot over a real worker
- `app/test/features/graph/graph_inspector_test.dart` — closing, refusal, immutable change, stale working copy, Squash asked again, drops, resize
- `ConfirmDialog.prompt.md`, `readme.md` of the design system — the Squash form is the third place that counts

**Review:** 30 findings from four lenses.

- Patched, medium: 2 entries, both missing tests (a drop's form that is typed into and saved; the stale working copy).
- Patched, low: 3 entries. A text typed for one squash could be used for another one; the design text was wrong in three places; the dot was not read at the window when the prefill is typed back and when the form closes.
- Deferred: 2 entries, both about the form that closes by itself (see `deferred:`).
- Rejected: every rejected finding and its reason is in the triage log.

**Another follow-up review:** not recommended. Two medium entries were patched, but both only add tests that were seen
failing, so no unverified risk can be named. No high entry.

**Verification:** 2243 app tests passed, 0 analyze findings, format unchanged; see the verification notes. The full gate
was not run, by the gate rule.

**Residual risks:** the ticket's check in the running app (edit the Squash form, ⌘W, Cancel) was not done: an unattended
run cannot press a native menu shortcut. Widget tests over a real worker cover the same path from the close guard on.
