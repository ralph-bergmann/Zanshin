---
title: "The inspector composer's Commit and Split button follows the default-button rule"
type: bugfix
ticket: '85'
created: '2026-12-12'
status: done
baseline_revision: 'fdbed1274cd27f14944e6b5d242fa8bd4da8a1b1'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred:
  - summary: >-
      Decision for Ralph: while Discard has the keyboard focus, the composer's preview and command line show
      `jj restore …`, but ↩ runs Commit or Split. Proposal: only the pointer makes the preview show the restore;
      with the keyboard focus on Discard it keeps showing what ↩ runs.
    evidence: |-
      `_ComposerController.discardHot` is true for hover and for focus, and `_ComposerContent` then shows `discardCommand`.
      Before this story ↩ on Discard ran that command; now Space does. The story keeps the composer's wording, so the
      preview stayed as it is. A keyboard user reads `jj restore` and gets a split or a commit, which Undo takes back.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart, `_ComposerController.discardHot`, `_ComposerContent.build`
    severity: medium
    resolved: >-
      2026-12-12 — handed on: Story 14.96
  - summary: >-
      App check for Ralph: in the running app pick a file, put the cursor in Details, press Tab until Discard has the
      focus, press ↩. Split (on @ with a part picked too) must run and nothing may be discarded.
    evidence: |-
      In the catalogue Tab sent through Marionette did not leave the Details field, so the focus was put on Discard
      through the VM service; ↩ then ran Split. From the inspector itself Tab moved on as it should, and the widget tests
      tab from Details to Cancel, Discard and the menu arrow. Not known: whether a real Tab leaves Details in the app. A
      key press in the running app settles it.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart, `_ComposerFields`
    severity: medium (unverified)
  - summary: >-
      The doc comments and DS prompts of the other controls still say "inside a sheet or dialog with a default button",
      although forms have one too.
    evidence: |-
      `rg "sheet or (a )?dialog"` finds 11 places in `packages/zanshin_ui/lib`, 1 in `app/lib` and 9 in
      `design_system`, `ZsDefaultButtonScope`'s class doc and `ZsButton` among them. The forms of Story 14.76 use the
      scope since 2026-12-10, so the wording was out of date before this story, which corrected the split button only.
    severity: low
    resolved: >-
      2026-12-12 — fixed (plan-14-85-closing-run, commit 5b45aaee): the comments and prompts say "sheet, dialog or form"
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** Every form with a gold primary follows the macOS rule (↩ runs the default button wherever the focus sits, Space presses the focused button), except the inspector's composer: there a focused Cancel, Discard or menu arrow takes ↩ itself, so ↩ on Discard discards.

**Approach:** The composer's content goes into a `ZsDefaultButtonScope` whose default is the run button's action (Commit, Commit all or Split). While everything is picked on another change the composer offers no run button; it then gets no scope and its buttons keep their ↩.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- ⌘↩ runs the composer as today; Esc is unchanged.
- The composer's buttons keep their elements (focus, hover) when picking everything, or one file less, adds or takes the scope.
- Comments and doc comments name no story or epic. DS changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Commands: no inline scripts, files are changed with Edit / Write only, read with Read.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Change the composer's wording or layout, or the file list's and the diff's checkboxes, which lie outside the composer.
- Change `ZsDefaultButtonScope`'s behaviour, or give it an on/off switch.
- Publish the DS to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18-2 | Cancel focused | another change, one file picked, focus tabbed to Cancel; ↩ | Split runs; the picks are not cleared by Cancel | — |
| R18-2 | Menu arrow focused | @ with one of two files picked, focus on the arrow; ↩ | Split (the verb the button names) runs, the menu does not open | — |
| R18-3 | Discard focused | a pick, focus tabbed to Discard; ↩ / Space | ↩: the run button's verb runs, no restore / Space: the restore runs | — |
| R18-4 | Run button off or busy | another verb in flight, focus on Cancel; ↩ / the composer of @ settling after its split, focus in Summary; ↩ | nothing runs, Cancel included | no error shown |
| R18-5 | Text fields | focus in Summary / Details; ↩ | the composer runs once / the key is left to the field, nothing runs | — |
| R18-6 | Open menu | arrow's menu open, Commit highlighted by key; ↩ | the highlighted Commit runs, not the button's Split | — |
| R18-7 | Composition | Summary holds a non-collapsed composing range; ↩, then ↩ after it ends | first ↩ is not handled, nothing runs; the second runs the composer | — |
| R18-8 | No run button | another change with everything picked; focus on Cancel / Discard; ↩ | Cancel clears the picks / Discard restores, as today | — |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart`
  - `_ComposerBody.build` (~6636): `start` (= `composer.run`, which returns while `composer.ready` is false), `CallbackShortcuts` for ⌘↩, then `Semantics` > `CustomPaint` > `Container(key: 'inspector-composer')` > `_ComposerContent`. The scope goes around `_ComposerContent`.
  - `_ComposerContent` (~6673), `_ComposerCommandRow` (~7031): `model.splitsEverything` drops the fields and the run button; "One row widget in both cases, so Discard keeps its element when the split-all case flips".
  - `_ComposerState` (~6371) owns `_ComposerController`; while closing it shows the body it built last.
  - `_DescribeBody` (~3592): the pattern for the doc comment and the scope's place inside `CallbackShortcuts`.
- `packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart` -- read only. Passes modified ↩ on, and ↩ for a composing or multi-line field. `ZsControlCore` leaves ↩ to a scope around it.
- `packages/zanshin_ui/lib/src/controls/zs_split_button.dart` (~13) -- class doc says "Inside a sheet or dialog with a default button".
- `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart` -- read only. The open menu's own `Focus` handles ↩ before the scope sees it.
- `app/test/features/graph/graph_inspector_test.dart` -- group `'the composer (Story 10.25)'` (~4298) with helpers `box`, `field`, `tap`, `type`, `runIt`, `shown`; `tabTo` and `focusedIdentifier` from `helpers/tab_walk.dart`. Identifiers: `inspector-composer-{summary,details,discard,cancel,run,run-more}`. Busy: `actions.hold = Completer<void>(); unawaited(graph.run(const GraphEdit(_mutable)));` (~2216). Settling: `source.hold = true` (~4448). Composition: `testTextInput.updateEditingValue` with `composing:`, see `app/test/features/projects/projects_window_test.dart`. The test `'Story 10.53: keyboard focus on Discard of another change shows -c and the rename source; ↩ runs it'` (~4689) pins the old ↩: it presses Space now.
- DS: `_bmad-output/implementation-artifacts/design_system/components/actions/SplitButton.prompt.md` line 15; `ui_kits/desktop/README.md` line 36.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_inspector_test.dart` -- one test per matrix row, written first. Run them before the change and note for Cancel, Discard and the arrow what ↩ ran (criterion 1). Rows 5, 6 and 8 are guards (green before and after); row 7 is green before, so see it red once with the scope's composing check taken back, then restore that file. Change the existing Discard test to Space -- R18-1 to R18-8.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- wrap `_ComposerContent` in `ZsDefaultButtonScope(onDefault: start, …)` unless `model.splitsEverything`; keep the content's element across that flip with a `GlobalKey` that `_ComposerState` owns and hands down; doc comments of `_Composer` / `_ComposerBody` say what ↩ does and why there is no scope without a run button -- R18-2, R18-3, R18-4, R18-8.
- [x] `app/test/features/graph/graph_inspector_test.dart` -- a test that the focus stays on Discard when everything gets picked and when one file is unpicked again; see it red with the `GlobalKey` taken out -- the scope must not cost the focus.
- [x] `packages/zanshin_ui/lib/src/controls/zs_split_button.dart`, DS `SplitButton.prompt.md` and `ui_kits/desktop/README.md` -- "sheet, dialog or form"; the README line on the composer names ↩ and Space -- the documents say what the code does.
- [x] Running check (done by the orchestrator, not the implementer) -- catalogue through Marionette: pick a file, focus on Discard, ↩: Commit or Split runs. Done in "Inspector / Wide", with the focus set through the VM service instead of Tab (see Checks run).

**Acceptance Criteria:**
- R18: WHEN the targeted checks run, the composer's tests, the other tests of `graph_inspector_test.dart`, both analyze steps and the format checks shall pass.
- R18: WHEN the story is done, the plan shall record what ↩ ran on Cancel, Discard and the menu arrow before the change, and why the composer without a run button keeps its keys.

## Implementation Notes

What ↩ ran before the change (seen in the red run):

- Cancel focused: Cancel itself; the picks were cleared and no Split ran. It did so while another verb was running, too.
- Discard focused: Discard itself; `jj restore` ran.
- Menu arrow focused: the arrow itself; the menu opened.
- Load new focused (the button of the hint "The description changed since you opened this."): Load new itself; the newer description replaced the typed text. The red run showed only that no Commit ran; the rest is read from the code. Now ↩ runs Commit or Split with the typed text, as in the describe form, and Space loads the newer description.

The composer without a run button (everything picked on another change) keeps its keys, because there is no default to run: a scope there would swallow ↩ on Cancel and Discard, or run a Split that no button shows. ↩ therefore presses the focused button, as outside every scope.

The kit (`inspector.jsx`) does not have the rule, so the README line says "In the app".

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass

The patches were applied by the orchestrator, not by the implementer: continuing that subagent would have run in the background, which this run forbids.

- verdicts: 21 findings — high 0, medium 6, low 9, false 4, maybe-false 2
- findings:
  - `[medium]` `[patch]` (blind-hunter) ↩ on "Load new" in the composer changed and nothing records or tests it — true: the hint sits inside the scope. The behaviour is what R18-2 asks ("any of the composer's buttons") and what the describe form does. Added a widget test (seen red without the scope), the `_ComposerBody` doc names the button, and the notes above say what ↩ ran before.
  - `[low]` `[patch]` (blind-hunter) `_Composer`'s doc says ⌘↩ runs the gold button everywhere — wrong in the open menu: `ZsMenuPanelController._activateKey` takes ↩ with any modifier and runs the highlighted row. The sentence now says so.
  - `[low]` `[patch]` (blind-hunter) no ↩ test runs Commit or Commit all — true; all verbs share one closure. The new Load new test runs Commit all on @. No separate test for @ with everything picked: the same closure runs.
  - `[medium]` `[defer]` (blind-hunter) with the keyboard focus on Discard the preview shows `jj restore` while ↩ runs Commit or Split — true, and new with this story. The story itself excludes the composer's wording, so it goes to Ralph as a decision with a proposal.
  - `[low]` `[patch]` (blind-hunter) the dated entry in the design-system readme is missing — the design-artifacts skill asks for one. Added.
  - `[low]` `[defer]` (blind-hunter) other controls' docs still say "sheet or dialog" — true, since the forms of Story 14.76 and not through this change; about 20 places.
  - `[low]` `[reject]` (blind-hunter) that the `GlobalKey` keeps the hover is not tested — the test asserts that Discard's element is the same before and after, and the hover lives in that element's state and in the composer's controller. A second test would show the same thing.
  - `[maybe-false]` `[defer]` (blind-hunter) the running check did not Tab to Discard, and Tab may not leave Details in the app — open: Tab leaves Details in the widget tests, but did not in the catalogue through Marionette. One Tab in the running app settles it. (The wording of the plan's tick is no code defect.)
  - `[false]` `[reject]` (blind-hunter) the ↩-in-Details test would pass if Details became a single-line field — it would not: the scope passes ↩ on only while `maxLines != 1` or a composition is held, so for a single-line field it takes the key and `sendKeyEvent` returns true.
  - `[false]` `[reject]` (blind-hunter) the README describes a state the kit does not have, the kit draws a disabled primary Split — with everything picked on a non-@ change `inspector.jsx` returns the hint row (line 92) and draws no Split; line 125 belongs to the other branch.
  - `[false]` `[reject]` (blind-hunter) nothing explains why Summary has `onSubmitted` besides the scope — the class doc of `ZsDefaultButtonScope` does: the platform's submit never sees a ↩ the scope took. The describe form has both as well, and "↩ in Summary runs the composer once" guards a double run.
  - `[medium]` `[patch]` (edge-case-hunter) ↩ on Load new commits the typed text over the newer description, untested — same entry as the first row.
  - `[low]` `[patch]` (edge-case-hunter) ⌘↩ in the open menu runs the highlighted row, against the doc — same entry as the second row.
  - `[low]` `[patch]` (edge-case-hunter) the kit README says "wherever the focus is", but ↩ outside the composer does not reach the button and the open menu runs its row — the sentence now says "in the composer" and names the menu.
  - `[medium]` `[patch]` (verification-gap) no test presses ↩ on the composer's Load new — filed evidence trusted; the test was added as proposed, with Space on the same button after it.
  - `[low]` `[patch]` (verification-gap) `_Composer`'s doc on ⌘↩ — same entry as the second row.
  - `[medium]` `[patch]` (intent-alignment) Load new is covered by the code but named nowhere — same entry as the first row.
  - `[low]` `[patch]` (intent-alignment) no test shows ↩ on a button running Commit — the Load new test does now.
  - `[maybe-false]` `[defer]` (intent-alignment) the running check was done in the catalogue, with the focus set by hand and Split — same entry as the Tab row.
  - `[medium]` `[defer]` (intent-alignment) preview and ↩ disagree while Discard has the focus — same entry as the decision for Ralph.
  - `[false]` `[reject]` (intent-alignment) some witnesses are guards, and the composition test was red only without the scope's own check — no bad outcome: those rows ask for "as today", so a test that is green before and after is what they need, and the composition check lives in the scope.

## Design Notes

`onDefault: start`, not `ready ? start : null`: `start` already does nothing while the run button is off, the scope takes ↩ either way, and ⌘↩ uses the same closure.

Without a run button there is no default to run. A scope there would either swallow ↩ on Cancel and Discard or run a Split nobody sees, so the two buttons act as they do outside every scope.

The scope comes and goes with a pick, so a plain conditional wrap would rebuild the content and drop the focus or the hover on Discard. A `GlobalKey` on the content moves the element instead:

```dart
final Widget content = _ComposerContent(key: contentKey, …);
child: model.splitsEverything ? content : ZsDefaultButtonScope(onDefault: start, child: content),
```

While Discard has the keyboard focus the preview and the command line keep showing its `jj restore`, which Space runs; ↩ runs the gold button. The story keeps the wording, so this stays.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/graph_inspector_test.dart test/features/graph/graph_real_repo_test.dart test/features/home/unsaved_drafts_leave_test.dart` -- expected: all pass
- `cd packages/zanshin_ui && flutter test test/controls` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no findings
- `dart format --output=none --set-exit-if-changed` on the touched Dart files -- expected: no changes

**Manual checks (if no CLI):**
- Marionette, as in the running-check task.

**Witnesses** (all in `graph_inspector_test.dart`, group `↩ runs the default button`, except the Load new test, which is in `the describe form and the composer follow the description`):

Red before the change:
- `↩ on a focused Cancel runs Split, not Cancel`: `Expected: [GraphSplit with paths ['src/a.dart']]`, `Actual: []`.
- `↩ on the focused menu arrow runs the Split the button names; the menu stays closed`: `Expected: no matching candidates`, `Actual: Found 1 widget with text "jj commit"`.
- `↩ on a focused Discard runs Split and restores nothing`: `Expected: [GraphSplit …]`, `Actual: [Instance of 'GraphRestore']`.
- `↩ on a focused Cancel while another verb runs does nothing; the picks stay`: `Expected: <1>`, `Actual: <0>` (the picks).
- `Discard keeps its element and the focus when everything gets picked and when one file goes again`: its last step (↩ runs Split again) gave `Actual: [Instance of 'GraphRestore']`.

Red with the scope taken out again (added in the review):
- `↩ on the composer's focused Load new runs Commit with the typed text; Space loads the new one`: `Bad state: No element` at `actions.ran.single` (no Commit ran).

Red with the `GlobalKey` taken off the content:
- `Discard keeps its element and the focus …`: `Expected: same instance as StatelessElement … (DEFUNCT)`. The focus itself stays on Discard without the key, because its focus node belongs to the composer's controller; the element check is what fails.
- `with every file of another change picked there is no run button: ↩ on Cancel clears the picks`: `Expected: 'inspector-composer-cancel'`, `Actual: 'inspector-composer-discard'` (Cancel lost the focus).

Red with the scope's composing check taken out (file restored, no diff):
- `↩ while Summary holds a composition is left to it; the next ↩ runs the composer`: `Expected: false`, `Actual: <true>`.

Guards, green before and after: ↩ in Summary while the composer settles, ↩ in Summary, ↩ in Details, ↩ in the open menu, ↩ on Cancel and on Discard with everything picked. The existing Discard test presses Space now.

**Checks run:**
- `cargo make test-app` on the three files above: 369 passed.
- `cargo make test-app test/l10n test/architecture`: all passed.
- `flutter test test/controls` in `packages/zanshin_ui`: 422 passed.
- `test-dart-analyze`, `test-ui-analyze`: 0 findings each.
- `dart format --output=none --set-exit-if-changed` on the three touched Dart files: no changes.
- Running check in the catalogue (`flutter run -d macos -t widgetbook/main.dart`, use case `graph/inspector/wide`, freshly opened), one file picked, Summary "Return check", focus on Discard: ↩ through Marionette ran Split. The picks and the draft went and `composerSettling` became true, which only the composer's run sets. Control: Space on Discard cleared the picks and kept the draft, as Discard does.
  - Tab from Details did not move the focus in the catalogue when Marionette sent it, so the focus was put on Discard through the VM service. Tab to Discard is covered by the widget tests only. The cause was not looked into.
  - The first ↩ of the session did nothing: the picks and the draft stayed. The state was not read at that moment. Shortly after, the focus was on the root scope and the catalogue window was inactive, and Flutter parks the focus there when an app goes inactive; that is the likely cause, not a proven one.
  - A ↩ after a finished Split did nothing: the demo never reloads the graph, so the composer keeps settling and its run button stays off (R18-4).
- After the review patches: `cargo make test-app` on the three files plus `test/l10n` and `test/architecture`: 381 passed. `flutter test test/controls test/design` in `packages/zanshin_ui`: 503 passed. `test-dart-analyze`, `test-ui-analyze`: 0 findings each. `dart format`: no changes.
- Not run: the full gate (gate rule).

## Auto Run Result

Status: built

**Summary.** The inspector's composer follows the macOS rule: ↩ runs the gold Commit, Commit all or Split wherever the focus is in the composer, Space presses the focused button. While the run button is off or busy ↩ does nothing. Details, the open menu and an input method's composition keep their ↩.

**What ↩ ran before:** Cancel cleared the picks (also while another verb ran), Discard ran `jj restore`, the menu arrow opened the menu, Load new replaced the typed text.

**Why the composer without a run button keeps its keys:** with everything picked on another change there is no default to run. A scope would swallow ↩ on Cancel and Discard, or run a Split no button shows.

**Files changed:**
- `app/lib/src/features/graph/graph_inspector.dart`: the composer's content sits in a `ZsDefaultButtonScope` while there is a run button; a `GlobalKey` keeps the content's elements when the scope comes or goes; doc comments.
- `app/test/features/graph/graph_inspector_test.dart`: 13 new tests; the existing keyboard test of Discard presses Space now.
- `packages/zanshin_ui/lib/src/controls/zs_split_button.dart`: doc comment, "sheet, dialog or form".
- `_bmad-output/implementation-artifacts/design_system/`: `SplitButton.prompt.md`, `ui_kits/desktop/README.md`, and a dated line in `readme.md`. Not published to claude.ai.

**Review.** 21 findings from four lenses, in 13 entries.
- Patched, 5 entries (1 medium, 4 low): the Load new test and notes; the sentence on ⌘↩ in the open menu; a ↩ test that runs Commit; the readme's dated line; the kit README's wording.
- Deferred, 3 entries: the preview while Discard has the focus (decision for Ralph), Tab from Details to Discard in the running app, the "sheet or dialog" wording elsewhere.
- Rejected, 5 findings: the hover is not tested on its own (the same element is asserted); the Details test would miss a single-line field (it would fail); the kit draws Split with everything picked (it does not); `onSubmitted` is unexplained (the scope's doc explains it); some witnesses are guards (their rows ask for "as today").

**Follow-up review recommended:** no. Patched entries: high 0, medium 1, low 4.

**Verification.** See Checks run above. The targeted tests, both analyze steps and the format check pass. In the catalogue ↩ with the focus on Discard ran Split.

**Residual risks:**
- The full gate has not run; the story loop runs it at its end.
- Tab to Discard is shown in widget tests only, not in the running app (deferred).
- With the keyboard focus on Discard the command line shows `jj restore`, but ↩ runs the gold button (deferred).
- The composition case is shown with a simulated composing range, not with a real input method.
