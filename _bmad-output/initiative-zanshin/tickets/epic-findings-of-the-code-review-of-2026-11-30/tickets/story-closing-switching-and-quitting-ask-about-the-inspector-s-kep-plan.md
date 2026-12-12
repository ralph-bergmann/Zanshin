---
title: "Closing, switching and quitting ask about the inspector's kept drafts"
type: feature
ticket: '84'
created: '2026-12-12'
status: done
baseline_revision: '26f67c2d338afacd17110150f881d7c1be2a8c5e'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-closing-switching-and-quitting-ask-about-the-inspector-s-kep.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      A kept draft of a divergent change can lose its card: when the divergent commit is rewritten, or its change stops
      being divergent, the inspector no longer shows the typed text, although leaving the project still asks about it.
    evidence: |-
      A draft is found by its card's key, which is the change id, or the commit id for a divergent commit. A rewrite
      gives the commit a new id, and the end of the divergence turns the key into the change id, so the kept draft has
      no card until the old key returns (for example by an undo). It was so before this change; the plan's Never list
      excludes moving a draft from one card's key to another's. Found by reading the code, not reproduced.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart _drafts, _composerDrafts
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 1
  - summary: >-
      Starting a clone while a description is unsaved asks "Discard your unsaved description?" although nothing is left
      yet, and asks it again when the clone ends and the app switches to the new project.
    evidence: |-
      ProjectSession._clone asks mayLeave before the clone starts and again before the switch, because the open project
      may change meanwhile. That was so for every question before this change. Settings' question does not come back,
      because its Discard drops the edits; this question's Discard keeps the drafts by decision. Found by reading the
      code, not reproduced. Proposal: ask about the drafts only at the switch.
    location: >-
      app/lib/src/features/projects/project_session.dart:450 and :476
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.94
  - summary: >-
      A kept description of a change that became immutable (after a push, say) is not shown in the inspector any more,
      although the dot stays and leaving asks about it.
    evidence: |-
      The describe form and the composer show only for a mutable change, and the draft goes only when its change leaves
      the repository. The dot had this case before this change. Found by reading the code, not reproduced.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:2222
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 1
  - summary: >-
      The combined description typed in the Squash form is in no draft: neither the dot nor the question on leaving
      knows it, so it is lost without a word when the project is closed, switched or quit.
    evidence: |-
      _DescribeController.changed keeps a squash form's text to itself. The story names the describe form and the
      composer only, and the dot of the story before it counts the same two.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:3533
    severity: medium
    resolved: >-
      2026-12-12 — handed on: Story 14.93
  - summary: >-
      The question was seen in the running app on a quit only; closing the project window with the red button or ⌘W,
      the look of the question, the plural texts and the leave sheet after it were not seen there.
    evidence: |-
      Marionette does not reach the native menu or the title bar, and no picture of the question's window could be
      taken. Widget tests cover the behaviour. Settle: type a description in the inspector, press ⌘W, look at the
      question, Cancel, see the text still in the form.
    severity: medium (unverified)
  - summary: >-
      Creating or converting a repository asks about unsaved descriptions only before the work starts: a description
      typed in the open project while the work runs is dropped without a question at the switch.
    evidence: |-
      ProjectSession._create asks mayLeave once, waits for the creation, then switches. That was so for every question
      before this change; _clone asks a second time for this reason. Found by reading the code, not reproduced.
      Proposal: decide it together with the clone's double question: ask about the drafts only at the switch.
    location: >-
      app/lib/src/features/projects/project_session.dart:422 and :432
    severity: medium
    resolved: >-
      2026-12-12 — handed on: Story 14.94
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** The project window shows the macOS edited dot while the inspector keeps a typed description that was not saved, but closing the project, opening another one and quitting drop these drafts without a word. A draft of a change that was abandoned keeps the dot until the project closes.

**Approach:** A close guard of the project window asks a question of its own ("Discard your unsaved description?") before the leave sheet; Discard only lets the leaving go on, the drafts go with the project. After each new operation the project checks whether the changes of kept drafts are still in the repository and drops the drafts of those that are gone.

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–13 hold with their texts (R3). Typographic apostrophes (’) in the strings, as in the app's other strings.
- The question uses `ZsConfirmDialog` as Settings' `_DiscardSheet` does: destructive tone (the default), focus on Cancel, ↩ and Esc cancel, ⌘↩ confirms; its answer is given once the sheet has closed (`onClosed`), so the next question starts after it.
- Discard changes no draft: after Discard, a Cancel in a later question of the same leaving leaves every draft in the inspector.
- Nothing is dropped unless the check answered, for the operation still shown, that no commit of the draft's change is visible in the repository. A failed, truncated or outdated answer drops nothing.
- All user-facing text goes through the ARB files; comments name no story or ticket.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash; files are read with Read. No inline scripts. Checks run in the foreground. The implementer does not commit.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A change to the leave sheet (`leave_sheet*.dart`), to the discard questions of Settings and the Configurations window, or to the inspector's own Cancel and Discard.
- A Save button in the question; keeping drafts across app starts; bringing a dropped draft back when the user undoes the abandon; moving a draft from one card's key to another's.
- Changes in `crates/` or `packages/`.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-2 | Leave with a draft | typed text in the describe form or the composer; close, switch or quit | the project window is raised, the question shows, the leaving waits | – |
| R3-3 | One, several | one edited draft; two (two changes, or form and composer of one change) | the singular texts; the plural texts with the count | – |
| R3-5 | Cancel, Esc, ↩ | the question | `mayClose` answers false; the text is still in the field | – |
| R3-6 | Discard, ⌘↩ | the question | the next guard asks, else `mayClose` answers true | – |
| R3-7 | Draft and push or fetch | close, switch, quit; also a quit whose leave sheet would show on the Projects window in front | the drafts question first, then the leave sheet | – |
| R3-8 | Cancel later | Discard, then Cancel in the leave sheet | the project is open, the draft in its field, the dot still set; the next leaving asks again | – |
| R3-9 | Nothing unsaved | no draft, or each equals the description it started from | no question, no window raised | – |
| R3-join | Second leaving while it asks | ⌘Q while the close question shows | it joins the shown question: both get its answer | – |
| R3-gone | The project goes while it asks | the scope is disposed | the pending leaving goes on (true) | – |
| R3-10 | Change gone | change abandoned in the app or by another program, the new layout lands | its drafts go from form and composer, the dot goes when no other is left | – |
| R3-11 | Change hidden by the search | the graph's revset leaves the change out, a new operation lands | the draft stays | – |
| R3-12 | Check fails | `findChanges` throws, answers truncated, or the handle is closed | the draft stays; a later operation checks again | logged as a warning |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorViewModel`: `_drafts` / `_composerDrafts` (`{draft, base}` records by card key), `updateDraft` (:836), `updateComposerDraft` (:1004), `_draftsChanged` (:1548, the `edited` rule), `unsavedDrafts` (:410), `_hinted`, `_composerHinted`, `_composerHeld`, `_open`, `_keptDraft`. A card's key is its change id, or its commit id for a divergent or hidden commit; `GraphLayout.changeIdOf(node)` gives the change id.
- `app/lib/src/features/graph/view_state_cleanup.dart` -- `ViewStateCleanup`: the existence query `(change_id(a) | commit_id(b)) & ::visible_heads()` through `find` at the layout's operation, run once after the first layout; its failure, truncation and dispose handling. Reuse the query for the drafts.
- `app/test/features/graph/graph_actions_test.dart` (:1820–2002) -- its tests on a real worker (`setUpCleanup`, `until`, `settle`), four constructor calls.
- `app/lib/src/features/home/project_scope.dart` -- `ProjectScope` (per repository; `_windows`, `_draftsChanged`, `dispose` order) and `ProjectModule.viewStateCleanup`. A changed constructor or provider needs `dart run build_runner build -d` in `app/` (`lib/main.inject.dart`, `test/helpers/test_component.inject.dart`).
- `app/lib/src/features/home/project_graph_host.dart` -- `_Graph`: where the project window's sheets mount (`LeaveSheetHost` › `RefDeleteHost` › …).
- `app/lib/src/features/window/app_windows.dart` -- `addCloseGuard` (:347), `mayClose` (:364; close and switch: close guards, then leave guards; quit: sorted by window, stable), `raise` (:306), the class doc on guards.
- `app/lib/src/features/settings/settings_window.dart` (:506–582) -- the model to follow: guard, joined question, `_answered`, `_askClosed`, `_DiscardSheet`.
- `app/lib/src/features/sync/leave_sheet_host.dart` -- the overlay pattern (`OverlayPortal` in the root overlay, `Positioned.fill`, `ZsOverlayTapRegion`). `LeaveSheetModel._windowFor` (read only): on a quit with a push and a clone and the Projects window key, the leave sheet shows on the Projects window.
- `app/lib/src/app/app_window_coordinator.dart` (:257), `app/lib/src/app/app_exit_handler.dart` (:49), `app/lib/src/features/projects/projects_module.dart` (:30) -- the three callers of `mayClose`; no other path leaves a project.
- `app/lib/l10n/app_en.arb` (near `inspectorDiscard`, :819) -- then `flutter gen-l10n` in `app/`; commit the generated files.
- Tests: `app/test/app/quit_order_test.dart` (`_windows(front)`, `_heldFetch`), `app/test/features/home/project_graph_host_test.dart` (`testComponent`, `ScriptedGraphSource`, `FakeRemoteSync`, :424 and :454), `app/test/features/window/app_windows_test.dart` (:590–790 guard order), `app/test/features/graph/graph_real_repo_test.dart` (:587, the inspector over a real worker), `app/test/features/graph/graph_inspector_test.dart` (:2600, `unsaved drafts`).
- Architecture guard: `app/test/architecture/layers_test.dart` (no feature imports the frame, no cycle between features; `graph` already imports `window`).

## Tasks & Acceptance

**Execution:**

- [x] Reproduce (requirement 1) -- on the baseline, write the first witness (type into the describe form with the mounted project window, ask `mayClose` for close) and the abandon witness, and run them red; record under Implementation Notes that nothing asks and what the edited state (the dot) shows in both cases.
- [x] `app/lib/src/features/window/app_windows.dart` + `app_windows_test.dart` -- `addCloseGuard` takes a flag that its guard asks before every leave guard on a quit too: its place is the more forward one of its own window's and the first leave guard's. Other guards keep today's order. Docs of the class, `addCloseGuard` and `mayClose` say so.
- [x] `app/lib/src/features/graph/graph_inspector.dart` + `graph_inspector_test.dart` -- the number of unsaved drafts beside `unsavedDrafts` (one `edited` rule for both); each kept draft remembers its change id (from the layout when first kept, else its key); the change ids of the drafts whose card the layout does not show; dropping the drafts of given change ids with all that belongs to the key (form open state, hints, held text), updating `unsavedDrafts` and notifying.
- [x] `app/lib/src/features/graph/unsaved_drafts_question.dart`, `unsaved_drafts_question_host.dart` (new; names may change) + test -- the question's model (Design Notes) and the widget that shows it.
- [x] `app/lib/l10n/app_en.arb` + generated files -- title and body and button, each an ICU plural on the count.
- [x] `app/lib/src/features/home/project_scope.dart`, `project_graph_host.dart` (+ regenerated inject files) -- the question per project scope, disposed with it; its host in `_Graph`.
- [x] `app/lib/src/features/graph/view_state_cleanup.dart` + `graph_actions_test.dart` / `graph_real_repo_test.dart` -- besides the one pass over the stored view state, after each new operation's layout the drafts out of view are checked with the same existence query and the gone ones dropped; tests on a real worker.
- [x] `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md`, `readme.md` -- the question with its texts, buttons, place before the leave sheet and what Discard does; one dated changelog line in the readme, in the form of its neighbours.

**Acceptance Criteria:**

- R3 (2, 3): WHEN the user closes the project, opens another project or quits with at least one unsaved draft, the system shall raise the project window and show the drafts question with the ticket's texts for that number of drafts, and shall not close, switch or quit before the answer.
- R3 (4): WHILE the question shows, the system shall answer ↩ and Esc as Cancel and ⌘↩ as Discard, and shall show it in a dialog window of its own where the window root provides one.
- R3 (5, 8): WHEN the user cancels the question, or a later question of the same leaving, the system shall keep the project open with every draft in its field.
- R3 (6, 7): WHEN the user picks Discard, the system shall ask the leave sheet if a push or fetch runs, and else close, switch or quit.
- R3 (9): IF no draft differs from the description it started from, THEN the system shall show no drafts question.
- R3 (10): WHEN a layout of a new operation lands in which a draft's change is no longer visible in the repository, the system shall drop that draft and clear the project window's edited state if no other unsaved draft is left.
- R3 (11, 12): IF the change is in the repository but not in the graph's view, or the check gives no usable answer, THEN the system shall keep the draft.
- R3 (13): `ConfirmDialog.prompt.md` shall name the question with its texts and buttons.

## Implementation Notes

- **Reproduced on the baseline** (real worker, mounted project window): with a typed description kept, close, switch and quit ask nothing and `mayClose` answers true. The edited state (the dot) is on while the text is kept. After the change is abandoned, in the app or by another program, the draft stays and so does the edited state.
- **Guard order:** `addCloseGuard` has the flag `beforeLeaveGuards`. On a quit such a guard asks at the more forward of two places: its own window's and the first leave guard's.
- **The question** comes from `ProjectModule`, as the neighbouring models do, because the `prefer_injected_widget` lint refuses `@inject` there. It owns the `OverlayPortalController`; the host is a stateless widget directly around `GraphView`, keyed by the project scope.
- **Dropped drafts:** `ViewStateCleanup` keeps listening after its one pass over the stored view state. It asks only for drafts whose card the layout does not show.
- **After the review** (applied in the main session, because the implementing subagent could only be continued in the background): the question goes by itself once no unsaved draft is left, and its guard answers true after its project closed.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 43 findings — high 0, medium 11, low 28, false 2, maybe-false 2
- findings:
  - Blind Hunter
    - `[low]` `[defer]` A clone asks twice — `ProjectSession._clone` has always asked every guard at its start and at the switch; nothing is lost. Deferred.
    - `[low]` `[reject]` A second leaving while the leave sheet waits opens the drafts question on top — true, but Settings' question behaves the same there, nothing is lost, and a fix needs the guards to know of each other.
    - `[low]` `[reject]` A joined Discard is not defined — both leavings go on; a second one at the leave sheet is refused and the sheet raised, as before this change.
    - `[medium]` `[patch]` The open question does not follow the drafts — it now goes, and the leaving goes on, once no unsaved draft is left.
    - `[low]` `[defer]` "Cancel keeps it here" can point to text without a card — a search can be cleared; the divergent and the immutable case are deferred.
    - `[low]` `[reject]` A draft equal to a description set elsewhere still asks — requirement 9 compares with the description the draft started from; another program writing the very same text is unlikely.
    - `[low]` `[reject]` One very divergent change can truncate every check — it needs a change with more than four visible commits; requirement 12 then keeps the drafts.
    - `[low]` `[reject]` A failed check is not repeated on Reload — the next operation checks again, as the matrix says; the draft stays meanwhile.
    - `[low]` `[patch]` Leaving between the new layout and the answer asks about a gone change — the question now goes when the answer drops the draft.
    - `[low]` `[reject]` Dropped text leaves no log line — the change it belongs to was abandoned; keeping the text is a non-goal.
    - `[low]` `[patch]` The log text names only the view state — now "the query for gone changes failed".
    - `[low]` `[patch]` The class doc does not say that a draft under a commit id stays — it does now.
    - `[low]` `[patch]` The "search hides" test can pass before the check answered — the new test with a gone and a hidden draft waits for the answer.
    - `[low]` `[reject]` No test shows the question for two changes — the count over changes and the plural text are each tested.
    - `[medium]` `[patch]` The real close and switch paths are not exercised — a test now opens another project through the session; the callers for close and quit have their own tests.
    - `[low]` `[patch]` The design notes leave out half of the behaviour — `ConfirmDialog.prompt.md` now says when the question goes by itself.
    - `[low]` `[patch]` `_CloseGuardEntry` also carries leave guards — renamed to `_GuardEntry`.
    - `[low]` `[patch]` The project key is set twice — the inner one is gone.
  - Edge Case Hunter
    - `[medium]` `[patch]` The guard runs after `dispose` and the quit hangs — it answers true then.
    - `[low]` `[reject]` A quit while the leave sheet shows — the same claim as the Blind Hunter's second.
    - `[low]` `[defer]` A clone asks at its start — deferred with the Blind Hunter's first.
    - `[medium]` `[patch]` Leaving while a Save runs asks about a text being saved — the question goes when the Save ends.
    - `[medium]` `[patch]` The last draft goes while the question shows — fixed with the same patch.
    - `[false]` `[reject]` A second answer can flip the first, or comes after `dispose` — a closing `ZsSheet` takes no pointer, no focus and no Esc, and it goes with the project's widgets.
    - `[low]` `[reject]` A description changed elsewhere to the draft's text — the same claim as the Blind Hunter's.
    - `[low]` `[defer]` The draft of a change that became immutable cannot be seen — deferred.
    - `[medium]` `[defer]` The Squash form's text is not counted — true before this change; the story names the describe form and the composer. Deferred.
    - `[maybe-false]` `[reject]` A draft first kept while the layout lacks its key is never checked — the fields belong to a card of the shown layout; a trace that types without one would settle it. It would be low.
  - Verification Gap
    - `[medium]` `[patch]` Nothing proves that the stored view state is cleaned only once — test added.
    - `[medium]` `[patch]` No test has a gone and a hidden draft in one check — test added.
    - `[low]` `[defer]` A clone asks twice — deferred with the others.
    - `[maybe-false]` `[reject]` A draft on a divergent commit stays when the revset names that commit — a run with such a revset would settle it. It would be low.
  - Intent Alignment
    - `[medium]` `[patch]` The tests ask `mayClose`, not the user's acts — the switch runs through the session now.
    - `[medium]` `[defer]` The app check was a quit, not a close — deferred for Ralph's look.
    - `[low]` `[reject]` The native dot is not exercised — this change does not touch it; the runner's own test covers it.
    - `[low]` `[reject]` Keys and the own window are never tested together — `ZsSheet` handles the keys in both places, and `zanshin_ui` tests it.
    - `[low]` `[reject]` Push, switch and quit with an operation are not each tested — push and fetch go through one guard, and the order of the guards has its test.
    - `[low]` `[defer]` A clone asks at its start — deferred with the others.
    - `[low]` `[reject]` A reload without a new operation does not check — see "A failed check is not repeated on Reload".
    - `[low]` `[defer]` A draft of a divergent change can lose its card — already in `deferred:`.
    - `[medium]` `[patch]` The count is fixed while the question shows — the question goes with the last draft; until then it keeps its count.
    - `[low]` `[reject]` A second leaving while the leave sheet waits — see above.
    - `[false]` `[reject]` Edits discarded in Settings are gone after Cancel here — the story's notes name this as Settings' own rule.

### 2026-12-12 — Review pass (follow-up)
- verdicts: 37 findings — high 0, medium 10, low 23, false 4, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` The question can answer itself during a widget build — reproduced: an emptied text whose change another program describes is dropped while the form builds; "setState() or markNeedsBuild() called during build", the question stays and the leaving hangs. The answer now comes in a microtask after the build; test added.
    - `[low]` `[reject]` The self-closing question does not tell saved from dropped text — the text is gone either way (requirement 10), and the same leaving one moment later would ask nothing (requirement 9). Holding the leaving would need a second kind of question.
    - `[low]` `[patch]` A line break typed after the details asks although Save writes nothing — the dot and the question now use Save's own rule for "unchanged"; test added.
    - `[low]` `[reject]` Undo of a new change and then Redo loses its typed text — the change left the repository, so requirement 10 drops the draft; bringing a dropped draft back is a non-goal of the ticket.
    - `[medium]` `[patch]` The count in the open question goes stale — carried: the question goes with the last draft; until then it keeps its count.
    - `[low]` `[patch]` "A running Save ended" has no test — test added.
    - `[low]` `[reject]` The question does not say which change holds the text — the ticket fixes the texts (requirement 3).
    - `[low]` `[patch]` The design notes promise more than the code does — `ConfirmDialog.prompt.md` now names the describe form and the composer, and says that the Squash form's text does not count.
    - `[low]` `[patch]` The readme's File menu entry says nothing of the question — it does now.
    - `[medium]` `[defer]` Creating or converting a repository asks only before the work starts — true for every question before this change. Deferred.
    - `[low]` `[patch]` The "search hides" test can pass before the check answered — carried: the test with a gone and a hidden draft waits for the answer.
  - Edge Case Hunter
    - `[medium]` `[patch]` The inspector's build drops an emptied draft under the question — the Blind Hunter's first; same patch.
    - `[false]` `[reject]` A second answer flips the first, or comes after `dispose` — carried: a closing `ZsSheet` takes no pointer, no focus and no Esc.
    - `[low]` `[defer]` The draft loses its card when the card's key changes — carried, in `deferred:`.
    - `[low]` `[reject]` A change abandoned while the search names it keeps its draft — jj refuses the search, so no layout of the new operation lands and the graph still shows the card; the check runs as soon as one lands. Requirement 10 starts at the reload.
    - `[low]` `[reject]` Text of a change that left the repository only for a while is lost — the Blind Hunter's fourth.
    - `[medium]` `[defer]` The Squash form's text is not counted — carried, in `deferred:`.
    - `[low]` `[reject]` A quit that joined a close is refused at the leave sheet after Discard — carried: the second one is refused and the sheet raised, as before this change.
    - `[false]` `[reject]` Opening a project during a clone shows the leave sheet before the drafts question — the ticket's notes name this order ("there the drafts question comes after that sheet").
  - Verification Gap
    - `[medium]` `[patch]` No test shows that Cancel holds when the last draft goes while the question leaves — test added.
    - `[medium]` `[patch]` The question can answer itself during a build — the Blind Hunter's first; same patch.
    - `[low]` `[patch]` The stand-in guard in `quit_order_test.dart` is added without `beforeLeaveGuards` — it has the flag now, as the real one.
  - Intent Alignment
    - `[low]` `[reject]` The question can resolve itself, which the ticket does not say — the Blind Hunter's second; `ConfirmDialog.prompt.md` states it.
    - `[medium]` `[patch]` The count is fixed while the question shows — carried.
    - `[low]` `[patch]` A truncated check is not logged, though R3-12 asks for it — it logs a warning now.
    - `[false]` `[reject]` Settings' question can come between the drafts question and the leave sheet — the ticket orders only the drafts question and the leave sheet.
    - `[false]` `[reject]` Small additions outside the stated scope — the flag on `addCloseGuard` and the readme's line are tasks of the plan; the log text names what both passes do.
    - `[medium]` `[patch]` The close test asks `mayClose` — carried: the switch runs through the session, the callers have their own tests.
    - `[medium]` `[patch]` The quit test asks `mayClose` — carried, as above.
    - `[low]` `[reject]` The raised window is a fake controller's — `raise` is older than this change and has its own tests.
    - `[low]` `[reject]` The keys are not tested in the own window — carried: `ZsSheet` handles them in both places, and `zanshin_ui` tests it.
    - `[low]` `[reject]` Push, switch and quit with an operation are not each tested — carried: one guard, and the order has its test.
    - `[low]` `[patch]` No test asserts the logged warning — the three tests of an unusable answer do now.
    - `[low]` `[reject]` The joined leaving is tested with Cancel only — both wait for the same future; the answer does not change that.
    - `[low]` `[reject]` "No draft" is not tested for each way of leaving — the guard does not know the way of leaving.
  - Witnesses read against their tests
    - `[low]` `[patch]` "a change's dropped drafts go with their form's open state and their hints" passes without the removal of the hints and of the composer's held text — a new test covers these three; each was seen failing.
    - `[low]` `[patch]` "a draft known only by a commit id stays" (the class doc of `ViewStateCleanup`) has no entry and no test — test added.

## Design Notes

- **Question model**, one per project scope: registers the close guard for `mainWindowKey` with the new flag; a guard call with no unsaved draft answers true at once; with a question showing it raises the window again and returns the same future; else it keeps the count, raises the window and shows. The count stays as asked while the sheet shows and leaves. `dispose` removes the guard and completes a pending answer with true (as Settings and the leave sheet do).
- **Why before the leave sheet also on a quit with the Projects window in front:** Ralph's decision of 2026-12-12 puts the question before the leave sheet, because the leave sheet goes away by itself when the push ends. A quit otherwise asks front window first; only this guard moves ahead, and only ahead of leave guards. The one exception the ticket names (the open sheet of the Projects window during a clone) happens before `mayClose` and needs nothing.
- **Host:** no state of its own is needed if the question's model owns the `OverlayPortalController`; keep it one small widget.
- **Which drafts go:** a draft belongs to its change. A change is gone when none of its commits is visible; a divergent change with one commit abandoned is still there, so its drafts stay (typed text is never dropped while the change exists). A draft whose key the layout shows needs no query. An answer counts only if the layout still shows the operation that was asked about.
- **Limit of today's drafts, not changed here:** a draft is found by its card's key. When a divergent commit is rewritten or its change stops being divergent, the key changes and the kept draft has no card until the key returns. Record it in `deferred:` at the end.

## Verification

**Commands:**

- `cargo make test-app test/features/graph test/features/home test/features/window test/features/sync test/features/settings test/features/projects test/app test/l10n test/architecture test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- expected: unchanged

**Manual checks:**

- Running app (debug build, scratch home and jj config, Marionette): open a scratch repository, select a change, type a description, close the project: the question shows with the singular texts; Cancel: the text is still in the form; close again and Discard: the Projects window shows. Type again and abandon the change: the form is gone and closing asks nothing.

### Verification notes

Checks run, 2026-12-12:

- `cargo make test-app` with the ten paths above: all passed (+3846), last run after the final source edits.
- `cargo make --allow-private test-dart-analyze`: 0 findings (earlier runs showed 14, then 1; all fixed).
- `dart format --set-exit-if-changed lib test widgetbook` in `app/`: 437 files, 0 changed.
- `flutter gen-l10n`, `dart run build_runner build`, `flutter build macos --debug`: ok.
- Not run, by the gate rule: `cargo make test`, `cargo make test-full`, `cargo make coverage`.

App check (debug build, scratch home and jj config, Marionette), with a **quit** in place of closing the project. The quit came from `NSRunningApplication.terminate()`, because Marionette's ⌘W does not reach the native menu:

- Typed a description, quit: the app stayed, a window of 420 × 152 points opened at the dialog level in front of the project window, and the singular title was in it.
- Cancel: the question's window went, the text was still in the form. The second quit asked again; Discard description: the app quit.
- Second start, typed again, `jj abandon` in a shell: the card and the form went, and the quit opened no question.
- Not seen in the running app: closing and switching the project (so the Projects window after Discard), the plural texts, the leave sheet after the question, the dot in the close button, and the look of the question: Marionette does not capture a window of its content's size and `screencapture` could not create the image.

**Witnesses** (test: the failure seen without the change)

`app/test/features/window/app_windows_test.dart`

- "a quit asks a guard that comes before the leave guards no later than the first of them": Expected `['drafts', 'leave', 'settings']`, Actual `['leave', 'settings', 'drafts']`.

`app/test/features/home/unsaved_drafts_leave_test.dart`

- "a typed description asks before a close / switchProject / quit: …", "a description typed in the form and one in the composer of one change are two", the three "in the question …" key tests, "a running fetch is asked about after Discard; …": Found 0 widgets with the title's text.
- "a project that closes under the question lets the waiting leaving go on": Found 0 widgets with the title's text; without the completion in `dispose`: Expected true, Actual null.
- "a second leaving joins the question showing, …": Expected true (the project window activated), Actual false; the same without `raise`.
- "the question shows in a dialog window of its own …": `isOpen('confirm-1')` Expected true, Actual false.
- "a quit during a clone with the Projects window in front asks about the typed description first": Expected false, Actual true ("the leave sheet goes away by itself, so it comes second").
- "a text typed back to the description it started from asks nothing": with all kept drafts counted, not only the edited ones, found 1 `ZsConfirmDialog`, expected none.
- "a change abandoned in the app / by another program takes its typed texts and the dot with it, …": "the dot goes" Expected true, Actual false.
- "an abandoned change leaves the other change's typed text and the dot": "its text goes" Expected true, Actual false.
- "a typed text whose change the search hides stays while operations land": with the answer of the existence query ignored, the edited state Expected true, Actual false.

`app/test/features/graph/graph_actions_test.dart`

- "an abandoned change's draft stays while the check gives no usable answer, and goes with the next operation: drafts-refused / drafts-closed / drafts-truncated": with a failed or truncated answer read as gone, Expected 1, Actual 0.
- "an answer that comes after the next operation landed drops no draft": without the operation check, Expected the draft, Actual null.
- "a draft on one commit of a divergent change stays when that commit is abandoned and goes with the last commit": with the card's key in place of the change id, `until` Expected true, Actual false.

Added after the review:

- `unsaved_drafts_leave_test.dart`, "a quit goes on when its project closes while an earlier window still asks": Expected true, Actual null.
- "the question goes and the leaving goes on once the last unsaved text went under it": "nothing is left to ask about" Expected true, Actual false.
- "opening another project asks first: …": without the guard, "nothing is switched before the answer" Expected null, Actual an instance of `ProjectOpened`.
- "one check drops the text of an abandoned change and keeps that of a change the search hides": with every queried draft dropped, Expected 'stays', Actual null.
- `graph_actions_test.dart`, "a change abandoned after the first layout keeps its marks and toggles": with the view state cleaned at every operation, the abandoned change's mark is missing from the set.

Checks after the review patches: `cargo make test-app` with the ten paths, in two runs: 2003 and 1848 passed; `cargo make --allow-private test-dart-analyze`: 0 findings; `dart format --set-exit-if-changed lib test widgetbook`: 437 files, 0 changed.

`app/test/features/graph/graph_inspector_test.dart`

- "a change's dropped drafts go with their form's open state and their hints, the other change's stay": without the removal from `_open`, "the form is closed" expected none, found 1 `EditableText`.

Added in the follow-up review:

- `unsaved_drafts_leave_test.dart`, "the question goes and the leaving goes on once an emptied text gives way to a newer description": before the fix "setState() or markNeedsBuild() called during build", and "nothing is left to ask about" Expected true, Actual false.
- "the question goes and the leaving goes on once a running Save wrote the text": without the question's own answer, "nothing is left to ask about" Expected true, Actual false.
- "Cancel holds when the last unsaved text goes while the question leaves": without `!_closing`, Expected false, Actual true.
- `graph_inspector_test.dart`, "a line break typed after the details is no unsaved draft: …": before the fix Expected (0, false), Actual (1, true).
- "a change's dropped draft takes the hints of its Save and run and the composer's held text with it": without the removal of the hints, Expected (false, false), Actual (true, true); without the removal of the held text, Expected 'theirs, again', Actual 'about wwwwwwwwwwww'.
- `graph_actions_test.dart`, "an abandoned change's draft stays while the check gives no usable answer, …: drafts-truncated": before the fix no warning of the query was logged. The refused and the closed check logged one already.
- "a draft known only by its commit's id stays when that commit is hidden, and is not asked about": with every draft out of view queried, Expected empty, Actual one query.

No behaviour changed with the flag of the stand-in guard in `quit_order_test.dart` and the two design texts.

Checks of the follow-up review: `cargo make test-app` with the ten paths: all passed (+3857); after the last edit (a test's name and the format) `test/features/graph/graph_inspector_test.dart` again: 312 passed. `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed lib test widgetbook`: 437 files, 0 changed. The app check was not repeated. Not run, by the gate rule: `cargo make test`, `cargo make test-full`, `cargo make coverage`.

## Auto Run Result

Status: built

Closing the project, opening another one and quitting now ask about descriptions typed in the inspector and not saved, in a question of its own before the leave sheet. Discard only lets the leaving go on. The draft of a change that left the repository is dropped with the next operation, and the dot goes with the last unsaved draft.

**Files changed**

- `app/lib/src/features/graph/unsaved_drafts_question.dart` — the question's model and close guard (new)
- `app/lib/src/features/graph/unsaved_drafts_question_host.dart` — shows the question (new)
- `app/lib/src/features/graph/graph_inspector.dart` — counts the unsaved drafts, knows their change ids, drops them by change
- `app/lib/src/features/graph/view_state_cleanup.dart` — checks after each operation whether the changes of hidden drafts still exist
- `app/lib/src/features/window/app_windows.dart` — a close guard can ask before every leave guard on a quit
- `app/lib/src/features/home/project_scope.dart`, `project_graph_host.dart` — the question per project, mounted in the graph slot
- `app/lib/l10n/app_en.arb` and the generated localization and inject files
- `ConfirmDialog.prompt.md`, `readme.md` of the design system — the question
- Tests: `unsaved_drafts_leave_test.dart` (new), `app_windows_test.dart`, `graph_actions_test.dart`, `graph_inspector_test.dart`, `quit_order_test.dart`

**First review:** 43 findings from four lenses. Patched: 5 medium entries (the question follows the drafts; the guard of a closed project; three missing tests) and 5 low ones (log text, class doc, a type name, a doubled key, the design notes). Deferred: the double question of a clone, drafts without a card, the Squash form's text, the rest of the app check.

**Follow-up review:** 37 findings from the four lenses and the reading of the witnesses, 11 of them carried from the first review.

- Patched, medium: 2 entries. The question could answer itself during a widget build, then stayed on screen and the leaving hung (a debug build; reproduced). That Cancel holds while the question leaves had no test.
- Patched, low: 8 entries. A line break after the details counted as unsaved; a truncated check logged nothing; three missing tests; a stand-in guard; two design texts.
- Deferred: creating or converting a repository asks only before the work starts.
- Rejected: every rejected finding of both passes and its reason is in the triage log.

**Another follow-up review:** not recommended. This pass patched no high entry.

**Verification:** 3857 app tests passed, 0 analyze findings, format unchanged; see the verification notes. The full gate was not run, by the gate rule.

**Residual risks:** closing with ⌘W or the red button and the look of the question were not seen in the running app (see `deferred:`).
