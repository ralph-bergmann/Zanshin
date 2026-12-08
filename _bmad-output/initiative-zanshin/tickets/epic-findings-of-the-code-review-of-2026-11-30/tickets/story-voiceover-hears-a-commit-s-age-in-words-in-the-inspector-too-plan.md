---
title: "VoiceOver hears a commit's age in words in the inspector too, and the inspector's tests leave no temp folder behind"
type: bugfix
ticket: '66'
created: '2026-12-08'
status: built
baseline_revision: '529fdcdff250533b5b37b32fd20420323a77f380'
route: 'oneshot'
route_source: 'auto'
risk: 'low'
review: thorough
review_source: pinned
lenses_ran: ['blind-hunter', 'edge-case-hunter', 'verification-gap', 'intent-alignment']
review_loop_iteration: 0
followup_review_recommended: false
context: ['_bmad-output/project-context.md']
warnings: ['oversized']
deferred:
  - summary: >-
      VoiceOver gets the short age ("5m ago", "2h ago", "3d ago") of an operation in the Undo Timeline and of a
      notification, not words such as "5 minutes ago".
    evidence: |-
      `lastOpenedLabel` (app/lib/src/features/projects/relative_time.dart) gives the short text. The Undo Timeline puts
      it into the row's VoiceOver label (`undoTimelineRow`, "{description}, {when}"); the notifications show it as plain
      text and repeat it in the `semanticsLabel` of a message that came more than once. The project rows show it too
      (app/lib/src/features/projects/projects_tree.dart:1930); what VoiceOver gets there was not checked. Read in the
      code, not in the running app.
    location: >-
      app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart:467,
      app/lib/src/features/notifications/notifications_rail_item.dart:374
    severity: low
    resolved: >-
      2026-12-08 — fixed (plan-14-66-closing-run, commit d0a8776c): both give VoiceOver the age in words; the project
      rows give it no age at all.
---

<intent-contract>

## Intent

**Traces:** R5, R22

**Problem:** VoiceOver gets the short age ("5m") from the inspector's line under the description, where the graph card says "5 minutes ago". Each run of `graph_inspector_test.dart` leaves two `zanshin_inspector…` folders in the temp folder.

**Approach:** Every place that shows the short age and is read by VoiceOver gives it the graph card's words; the look stays. A test that queues a settings write waits for it before its folder is deleted.

## Boundaries & Constraints

**Always:**

- The short age on screen must not change. The run deletes no temp folder that an earlier run left.
- A place where VoiceOver already gets the words, or no age at all, stays as it is and is named in this plan.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- The raw jj diagrams for VoiceOver (14.64), controls without a VoiceOver name (14.58), the five failing tests in `home_page_test.dart` (the loop's fix-up run).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: about 100 added lines in nine files, all of them small edits.

**Places with the short age** (every caller of `graphRelativeDate`):

| Place | VoiceOver today | Change |
|---|---|---|
| Inspector's line under the description (`graph_inspector.dart` `_Meta`) | the short age | the words |
| Peek of a parent in the inspector (`graph_peek.dart` `_PeekMeta`, shown by `_ParentPeekCard`) | the short age | the words |
| Search suggestions (`graph_search_field.dart` `_ChangeRowContent`) | the short age | the words |
| Peek of a graph card (`graph_canvas.dart`) | nothing: `ExcludeSemantics`, the design system says it is not announced | none |
| Stack card (`graph_stack_card.dart`) | no age: "N changes, subject, range" | none |
| Stack card's popover and its member peek (`graph_stack_popover.dart`) | nothing: `ExcludeSemantics` | none |
| Graph card (`render_graph_card.dart`) | the words already | none |

**Cause of the folders** (reproduced: one run of the file takes the count from 32 to 34):

- The first use of a project without a state id gives it one, and that settings write runs in a microtask (`ProjectStates.of`). The two tests "the layout persists in the settings file …" and "Story 10.33: the whitespace mode persists …" start a second store before the first one wrote its id. The second store then queues an id write of its own, and the test ends.
- The `tearDown` deletes the folder, and `writeJsonFile` creates it again. The two folders hold exactly these two tests' settings (`sideBySide`, `ignoreAll`).
- The ticket's guess (a late write creates the folder again) is right. `settleSettingsWrites` is not at fault: these two are plain tests that never call it.

**Other tests with the same cause.** A probe in `writeJsonFile` (removed again) logged each write whose folder was gone or went away, over one run of the whole app suite. Besides the two tests it named one write each in `graph_stacks_test.dart` ("each list keeps the newest 500") and `operation_changes_model_test.dart`. Neither left a folder in that run: it depends on the timing.

**What was done**

- `_spokenRelativeDate` is now `graphSpokenRelativeDate`, public and next to `graphRelativeDate`. The inspector's line, the peek and the search row give it as `semanticsLabel`.
- The two inspector tests wait for the first store's writes before the restart, so the second store reads the state id and writes nothing.
- "each list keeps the newest 500" waits for its write. In `operation_changes_model_test.dart` the shared `withView` waits for the writes (the five tests that did so themselves no longer need to), and so does the plain test "a jj config write keeps Show …". The probe named the file, not the test: the write did not repeat when single tests ran alone.
- After the review, the "a failed write keeps …" tests in `graph_stacks_test.dart` and `graph_view_controls_test.dart` wait for their writes too. No late write was seen there; they waited a fixed time.
- The test "a merge: the flag, both parents in the meta …" reads what the line shows, so it now leaves the spoken words out of `toPlainText`.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 22 findings — high 0, medium 0, low 12, false 10, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[defer]` VoiceOver still gets "5m ago" from `lastOpenedLabel` in the Undo Timeline and the notifications — real and older than this change; the ticket lists the places with a commit's age only.
    - `[false]` `[reject]` the new places leave out the card's day ("1 hour ago, Today") — the ticket names the function and the words: "5 minutes ago".
    - `[low]` `[reject]` `graphRelativeDate` and the spoken form repeat the same thresholds — older than this change, and `graph_card_test.dart` checks both forms; merging them is a refactoring nobody asked for.
    - `[low]` `[reject]` `_ChangeRowContent` builds the byline twice — the two lists stand next to each other and the test reads both; a helper is not shorter.
    - `[false]` `[reject]` the spoken byline keeps " · " where the card has ", " — the ticket is about the age; VoiceOver got the same separator before, and the inspector's line keeps it too.
    - `[false]` `[reject]` the restart tests never wait for the second store — it finds the state id and queues nothing; the probe logged no late write in two whole runs.
    - `[low]` `[reject]` no assertion guards the folders — the ticket names the folder count as the witness; a regression leaves temp files only.
    - `[low]` `[reject]` the restart tests wait twice (`update`, then `settled`) — both are needed as they stand: the first lets the state id's write be queued, the second waits for it, and the comment says it is written last.
    - `[low]` `[patch]` "The group's tearDown" in `withView`, where there is no group — now "The file's tearDown".
    - `[low]` `[reject]` a new test in `operation_changes_model_test.dart` can forget the wait — every present test that writes waits; a wait in the shared `tearDown` would hang on a write from a widget test's fake zone.
    - `[low]` `[reject]` the ARB descriptions say "A card's commit time" — so do those of the short form, which these places used all along; the words are right everywhere.
    - `[low]` `[reject]` the widgets' doc comments do not mention the spoken form — the code shows it, and a test fails when the label goes.
  - Edge Case Hunter
    - `[low]` `[defer]` "every place" does not cover `lastOpenedLabel` — the same entry as the first finding.
    - `[low]` `[patch]` "a failed write keeps the toggles in memory …" waits 50 ms, not for the queue — it now waits for the queue, and so does its twin in `graph_view_controls_test.dart`.
  - Verification Gap Reviewer (no gap)
    - `[low]` `[patch]` `_spokenIn` repeats the shared `spokenIn` of `app/test/helpers/jj_marker.dart` — removed; the two tests use the shared one and were seen failing with it again.
  - Intent Alignment Auditor (descriptive; nothing contradicts the intent)
    - `[false]` `[reject]` the tests read Flutter's semantics tree, not the running app — the ticket asks for widget tests that read the semantics label.
    - `[false]` `[reject]` the new tests cover hours and days, not minutes — `graph_card_test.dart` covers minutes for the same function.
    - `[false]` `[reject]` from a week on, the shown and the spoken text are the same date — as on the graph card.
    - `[false]` `[reject]` "same words" is the age without the card's day — as above.
    - `[false]` `[reject]` a late write still creates a deleted folder again in production code — there the folder must be created; the cause is a test that ends before its writes.
    - `[false]` `[reject]` the diff does not show how the other tests were found — the plan does.
    - `[false]` `[reject]` an existing assertion changed (`includeSemanticsLabels: false`) — it still checks the shown text.

## Verification

**Commands:**
- `cargo make test-app test/features/graph test/features/undo_timeline` -- expected: all pass
- `cargo make test-app` with `TMPDIR` set to an empty folder -- expected: the folder is empty afterwards; only the five known `home_page_test.dart` failures
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed` on the changed files -- expected: no change

**Manual checks:**
- Number of `zanshin_inspector…` folders in the temp folder before and after a run of `graph_inspector_test.dart`, without and with the change.

**Witnesses:**
- `graph_inspector_test.dart`, "VoiceOver gets the meta line's age in the graph card's words; the line shows the short age": failed with `Expected: contains '1 hour ago'`, `Actual: 'Ada Lovelace  ·  1h  ·  parents …'`.
- `graph_inspector_test.dart`, "VoiceOver gets the age in the graph card's words from the peek, which shows the short age": failed with `Expected: contains '1 hour ago'`, `Actual: '… Ada\n1h\n…'`.
- `graph_search_field_test.dart`, "VoiceOver gets a change row's age in the graph card's words": failed with `Expected: (a string ending with 'Lena · 2 days ago' and not contains '2d')`, `Actual: 'k1\nFix cache\nLena · 2d'`.
- The folders, `graph_inspector_test.dart` in the system's temp folder: 32 before and 34 after one run without the change; 34 before and after each of three runs with it.

**Checks run:**
- Whole app suite (`cargo make test-app`) with an empty `TMPDIR`: without the change two folders left, both `zanshin_inspector…`, in each of two runs; with it none in each of three runs, the last one after the review patches. The five known failures in `home_page_test.dart` in every run, no others.
- The probe in `writeJsonFile` during the first two runs with the change: no write outlived its test. What it still logged are tests that block the write on purpose (`blocker`, `project_registry_test`). The probe is removed.
- `cargo make test-app test/features/graph test/features/undo_timeline test/l10n test/architecture` after the review patches: 1875 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --output=none --set-exit-if-changed app/lib app/test`: 0 changed.
- No run of the app: the look does not change, and the widget tests read the text on screen and the semantics tree.

## Auto Run Result

Status: built

**Summary.** VoiceOver gets a commit's age in the graph card's words ("5 minutes ago") from the inspector's line under the description, from the peek of a parent in the inspector and from the search suggestions. The screen still shows the short age. The graph card's own peek, the stack card and its popover give VoiceOver no age and stay as they are. The left-over temp folders are reproduced, explained and gone.

**Files changed**
- `app/lib/src/features/graph/graph_card.dart` — the spoken age is public: `graphSpokenRelativeDate`.
- `app/lib/src/features/graph/graph_inspector.dart`, `graph_peek.dart`, `graph_search_field.dart` — the spoken age as `semanticsLabel`.
- `app/test/features/graph/graph_inspector_test.dart` — two VoiceOver tests; the two restart tests wait for the first store's writes.
- `app/test/features/graph/graph_search_field_test.dart` — one VoiceOver test.
- `app/test/features/graph/graph_stacks_test.dart`, `graph_view_controls_test.dart`, `app/test/features/undo_timeline/operation_changes_model_test.dart` — tests wait for their settings writes before the folder goes.

**Review.** 22 findings: 3 patched (all low), 2 deferred as one entry, 17 rejected; each reason is in the triage log.

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 3.

**Verification.** See the checks and witnesses above. The full gate did not run (gate rule of this run).

**Residual risks**
- Heard speech was not checked, only the semantics tree in widget tests.
- The temp folder also holds older left-overs of other tests (`settings_window_test…`, `projects_window_test…`, `app_window_coordinator_test…`, `zanshin_graph_search_…`, `zanshin_broken_config_…`, `test_component…`). They did not reproduce in five runs of the whole suite, so nothing was changed for them; stopped test runs are a possible reason, not checked.
