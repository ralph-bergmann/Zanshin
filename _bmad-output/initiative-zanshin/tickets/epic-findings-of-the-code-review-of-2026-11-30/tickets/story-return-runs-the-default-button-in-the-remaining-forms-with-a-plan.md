---
title: 'Return runs the default button in the remaining forms with a gold primary'
type: bugfix
ticket: '76'
created: '2026-12-10'
status: built
baseline_revision: '2750c4e68347d5d10c6be92084100edaabcf5659'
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
deferred:
  - summary: >-
      Running check not done: in the ref popover and the Settings remotes form, Tab to Cancel and press Return, the
      gold primary runs (Marionette).
    evidence: |-
      The catalogue opens the Settings window as a second view, which Marionette reports with an empty physical size
      (no screenshot) and whose gestures go to the first view, so it could not be driven unattended. The widget tests
      in settings_remotes_group_test.dart cover the behaviour. The ref popover has no Cancel (see Auto Run Result).
      Ralph checks the remotes form in the app.
    location: >-
      app/lib/src/features/settings/settings_remotes_group.dart
    severity: low
  - summary: >-
      The composition fix is shown only in widget tests; Return with a real input method in the running app is
      unchecked.
    evidence: |-
      The tests set the composing range through testTextInput and send a framework key event. Whether the macOS
      embedder still holds the composing range in the framework when the Return key event arrives decides whether
      the fix works in the app. Settle it as Ralph's recording did: Clone form, Japanese - Romaji, a destination
      ending in a composition, one Return commits it and clones nothing, the next Return clones.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** Story 14.27's rule (↩ runs the default button wherever the focus sits; Space presses the focused button; a disabled or busy default does nothing) reached four places. Four more places with one gold primary have no `ZsDefaultButtonScope`, so a focused non-default `ZsButton` takes ↩ there (a `ZsButton` outside a scope takes ↩): the Settings remotes form (Cancel), the inspector's describe/squash form (Cancel, Load new), the config-file page (Revert, Reload, Show) and the graph error card (Retry, `all()`). Separately, inside every scope a ↩ that should commit an input-method composition runs the default (Ralph's screen recording: the Clone form cloned into `…/ime-にほn`).

**Approach:** `ZsDefaultButtonScope` lets ↩ pass on (returns ignored) while the focused text field holds a composing range or is multi-line, so the input method commits / the editor makes a new line, and the next ↩ runs the default. The four places wrap their content in the scope with their gold primary as default (null while it is off or busy). The ref popover gets no scope (see Design Notes).

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Space on a focused button still presses it; Esc and ⌘↩ / ⌘S keep their bindings (the scope ignores modified ↩).
- A single-line field that runs its form (remotes fields, describe Summary) still runs the form on ↩; a multi-line editor (config file, describe Details) still makes a new line.
- Doc comments name no story or epic (project-context.md, Code Quality). DS changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Change menus, lists, the graph's rows, the places' wording, or Space on a focused button.
- Give a default to a place without a gold primary (the error card with only Retry; the inspector's action row; the composer's Commit/Split is not named by the story).
- Publish the DS to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18-1 | Remotes form | Add form ready, focus tabbed to Cancel; ↩ | Add runs, form not cancelled | form not ready / running: ↩ does nothing, Cancel included |
| R18-1 | Describe form | Summary edited, focus tabbed to Cancel; ↩ | Save (Squash in squash mode) runs | Save blocked: ↩ does nothing, Cancel included; ⌘↩ still saves |
| R18-1 | Config file page | draft dirty, focus tabbed to Revert; ↩ | Save runs, draft not reverted | clean draft: ↩ does nothing |
| R18-1 | Error card | config fault with a file, focus on Retry; ↩ / search failure, focus on `all()`; ↩ | Open config file / Edit search runs | no gold primary (Retry only): Retry keeps ↩ |
| R18-5 | Multi-line field | focus in config editor or describe Details; ↩ | key not handled by the scope (new line), default not run | — |
| R18-5 | Field that runs its form | focus in a remotes field / describe Summary; ↩ | the form runs, as before | — |
| R18-6 | Composition | any scope (Clone form included), focused field with a non-collapsed composing range; ↩, then ↩ again after the composition ends | first ↩ not handled, default not run; second ↩ runs the default | — |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart` -- `_handleKey` (~49): add the pass-on check before running the default; update the class doc (the text-field sentence). The revset window already finds the focused field with `FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>()` (`revset_configs_window.dart:148`); `EditableTextState.widget.maxLines` and `.textEditingValue` give multi-line and composing.
- `app/lib/src/features/settings/settings_remotes_group.dart` -- `_FormBody.build` (~728): `run` and `form.ready(remote)`; `_FormButtons` (~785) gives Run `busy: form.running`, `onPressed: ready ? run : null`. Fields keep `onSubmitted`.
- `app/lib/src/features/graph/graph_inspector.dart` -- `_DescribeBody.build` (~3535): `CallbackShortcuts` (⌘↩ → `save`) around the form `Container`; Save's enablement in `_DescribeActions` (~3707) is `blocked == null && model.graph.hasActions`. Details is `ZsTextField(multiline: true)`.
- `app/lib/src/features/settings/settings_config_file_page.dart` -- `_SettingsConfigFilePageState.build` (~199): `CallbackShortcuts` (⌘S) around `SettingsPage`; Save's enablement in `_Footer` (~1008) is `page.dirty`. The editor is a `TextField(maxLines: null)`.
- `app/lib/src/features/graph/graph_error_card.dart` -- `_GraphErrorCardState.build` (~89); `onEditSearch` (search constructor) and `onOpenConfigFile` (default constructor) are the gold buttons and never both set.
- `app/lib/src/features/graph/graph_ref_popover.dart` -- unchanged (Design Notes).
- `app/lib/src/features/projects/projects_window.dart` -- Clone form already in a scope (~1542); only gets a composition test.
- Tests: `packages/zanshin_ui/test/controls/zs_control_core_test.dart` (scope tests at ~194–290; helpers `useMacFocus`, `setUpIconRegistry`), `app/test/features/settings/settings_remotes_group_test.dart`, `app/test/features/settings/settings_config_file_page_test.dart`, `app/test/features/graph/graph_inspector_test.dart` (describe form tests), `app/test/features/graph/graph_error_card_test.dart`, `app/test/features/projects/projects_window_test.dart` (Clone ↩ tests from Story 14.27's closing run). Focus a field with `showKeyboard`, reach a button with `tabTo` / `pressTab` (`app/test/helpers/tab_walk.dart`); a tap never focuses a `ZsButton`. Composing text goes in through `tester.testTextInput.updateEditingValue(TextEditingValue(…, composing: TextRange(…)))`; `tester.sendKeyEvent` returns whether the key was handled.
- DS: `_bmad-output/implementation-artifacts/design_system/components/settings/RemotesGroup.prompt.md` (line 14, "↩ runs it"), `components/settings/ConfigFilePage.prompt.md` (keys), `components/surfaces/Dialog.prompt.md` (line 8, composing and multi-line exception).

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart` -- an unmodified ↩ returns ignored (no default) while the primary focus sits in an `EditableText` whose `maxLines != 1` or whose value has a valid, non-collapsed composing range; doc says so -- R18-5, R18-6.
- [x] `settings_remotes_group.dart` -- `_FormBody` content in `ZsDefaultButtonScope(onDefault: form.ready(remote) && !form.running ? run : null)`; `_Field` / `_AddFields` docs keep "↩ runs the form" -- R18-1, R18-3.
- [x] `graph_inspector.dart` -- `_DescribeBody`: scope inside the `CallbackShortcuts`, default `blocked == null && model.graph.hasActions ? save : null`; class doc names the default -- R18-1, R18-3.
- [x] `settings_config_file_page.dart` -- scope inside the ⌘S `CallbackShortcuts` around `SettingsPage`, default `_page.dirty ? () => unawaited(_page.save()) : null`; library doc's Save bullet names ↩ -- R18-1, R18-3, R18-5.
- [x] `graph_error_card.dart` -- wrap the card in a scope only when `onEditSearch ?? onOpenConfigFile` is non-null, with that as default; class doc says so -- R18-1, R18-4.
- [x] Tests (each written first and seen red): per changed place, Tab to a non-default button, ↩, the default runs and the focused button does not; per place, the default off/busy: ↩ runs nothing (Cancel/Revert included); the error card with Retry only: ↩ on Retry still retries (guard); config editor and describe Details: ↩ in the field is not handled and Save does not run; Summary / remotes field: ↩ still runs the form (guard); scope tests in `zs_control_core_test.dart`: composing field → ↩ not handled, default not run, then the composition ends → ↩ runs it; multi-line field → ↩ not handled; Clone form in `projects_window_test.dart`: destination holds a composing range, ↩ starts no clone, after it ends ↩ clones -- R18-1..R18-6.
- [x] DS prompts (repo files only) -- RemotesGroup: ↩ runs the verb wherever the focus is in the form (Cancel included), nothing while it is off; ConfigFilePage: ↩ outside the editor runs Save; Dialog: ↩ goes to a composing input method or a multi-line field first.
- [ ] Running check -- the Settings remotes form via Marionette (the running app's Settings window or the catalogue): Tab to Cancel, ↩, the gold verb runs. What cannot be done unattended goes to `deferred:` with the reason. (Deferred: see `deferred:`.)

**Acceptance Criteria:**
- R18: WHEN the targeted checks run, the `zanshin_ui` tests, the touched `app` test files, both analyze steps and `dart format --set-exit-if-changed` shall pass.
- R18: WHEN the story is done, `## Auto Run Result` shall record per place whether a focused non-default button took ↩ before the change, and why the ref popover keeps its keys.

## Implementation Notes

- Done as planned in the four places and the scope; the ref popover is unchanged. Tests reach a button by Tab after focusing a field with `showKeyboard`.
- Review patches: `_DescribeBody` computes `saveIfOn` once for the scope and Save (`_DescribeActions.onSave` is nullable now); `Button.prompt.md` names forms beside sheets and dialogs.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 20 findings — high 0, medium 0, low 14, false 4, maybe-false 2
- findings:
  - `[low]` `[reject]` blind: ↩ on a focused Reload (and Show) on the config page saves the draft instead -- criterion 2 asks that ↩ from any control of the place runs the default; Save writing the draft over a disk change is what the Save button does too; recorded under residual risks.
  - `[low]` `[reject]` blind: the config scope covers the back link, so ↩ there saves or does nothing -- same rule as above; the ConfigFilePage prompt says "↩ wherever the focus is outside the editor".
  - `[low]` `[reject]` blind: a read-only multi-line `EditableText` (SelectableText) in a scope would lose the default -- no scope holds one (the inspector's `SelectionArea` builds no `EditableText`); a guard would be untested speculative code.
  - `[low]` `[patch]` blind: `Button.prompt.md` says ↩ goes to a default only in a sheet or dialog -- reworded to "sheet, dialog or form".
  - `[maybe-false]` `[defer]` blind: the composition fix is not checked with a real input method -- settle by typing with Japanese – Romaji in the Clone form of the running app and pressing ↩; deferred (medium, unverified).
  - `[low]` `[reject]` blind: untested squash mode, Rename / Set URL, Load new, Reload, Show, numpad ↩ -- each goes through the same scope and default closure as a tested case; more tests add no new path.
  - `[low]` `[patch]` blind: the describe form's default repeats Save's enablement rule -- `_DescribeBody` computes `saveIfOn` once; the scope and Save's `onPressed` both use it (304 passed).
  - `[low]` `[reject]` blind: the error card's conditional wrap remounts the card when the gold button appears or goes -- needs a new error of another kind on the same card State; rare, and the fix adds a key.
  - `[false]` `[reject]` blind: the review is not recorded -- written in this entry at this step.
  - `[low]` `[reject]` blind: the witness list mixed in guards -- plan-file finding, no code defect; moved under "Guards" anyway.
  - `[low]` `[reject]` edge: Reload with a dirty draft saves over the disk change -- same as the first row.
  - `[low]` `[reject]` edge: the error card's remount loses focus -- same as the remount row.
  - `[maybe-false]` `[defer]` intent 1: the composition is shown only in simulated widget tests -- grouped with the input-method row.
  - `[low]` `[reject]` intent 2: the running checks were not done -- already in `deferred:` with the reason; the ref popover has no Cancel to tab to.
  - `[low]` `[reject]` intent 3: no test pins the ref popover's keys -- nothing changes there; closed by reading with the reason in `## Auto Run Result`.
  - `[false]` `[reject]` intent 4: the multi-line pass-on changes the shared scope -- criterion 5 requires it, and no existing scope holds a multi-line field.
  - `[low]` `[reject]` intent 5a: config page Reload / back link behaviour untested beyond the clean back link -- same scope path as the tested Revert case.
  - `[low]` `[reject]` intent 5b: Load new gives ↩ to Save, untested -- same path as the tested Cancel case.
  - `[false]` `[reject]` intent 6: ↩ during an in-flight config save -- `save()` returns while `_saving`, so nothing runs.
  - `[false]` `[reject]` intent 7: criterion 1 recorded late -- the Design Notes recorded it at planning; `## Auto Run Result` holds all five places.
- verification-gap: no findings.

## Design Notes

Criterion 1, reproduced by reading (the witnesses confirm it red): in the remotes form, describe form, config page and error card a focused non-default `ZsButton` takes ↩, because outside a scope `ZsButton` activates on ↩ (Story 14.27, R18-5). The ref popover (name and move sheets) has no non-default button: it has no Cancel ("No Cancel button", `graph_ref_popover.dart:45`), its list rows take no focus (`zs_field_list_row.dart:23`), so its Tab stops are the field and the gold confirm, and ↩ on either confirms. Nothing reproduces there; it gets no scope and its keys stay.

Error card, criterion 4: `GraphErrorCard()` sets Retry and Open config file, `GraphErrorCard.search()` sets `all()` and Edit search, so the two gold buttons never show together: one clear default each. Wrapping conditionally (not a scope with a null default) keeps Retry's own ↩ when there is no gold button.

Pass-on check in the scope, one helper beside `_handleKey`:

```dart
final EditableTextState? field =
    FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
final TextEditingValue? value = field?.textEditingValue;
if (field != null && (field.widget.maxLines != 1 || (value!.isComposingRangeValid && !value.composing.isCollapsed))) {
  return KeyEventResult.ignored; // the input method or the editor takes ↩
}
```

No existing scope holds a multi-line field (push sheet, revset window and clone fields are `maxLines: 1`), so only the composing half changes them.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test` -- expected: all pass
- `cargo make test-app test/features/settings test/features/graph/graph_inspector_test.dart test/features/graph/graph_error_card_test.dart test/features/graph/graph_ref_popover_test.dart test/features/graph/graph_name_sheet_test.dart test/features/graph/graph_move_sheet_test.dart test/features/projects test/features/sync/push_sheet_test.dart test/features/graph/revset_configs` -- expected: all pass
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cargo make --allow-private test-ui-format` and `dart format --set-exit-if-changed` on the touched `app` files -- expected: no changes

**Manual checks (if no CLI):**
- Marionette: Settings remotes form, Tab to Cancel, ↩ runs the gold verb.

### Verification notes

**Checks run (2026-12-10):**
- `cd packages/zanshin_ui && flutter test` -- 636 passed.
- `cargo make test-app` with the plan's paths (settings, inspector, error card, ref popover, name and move sheets, projects, push sheet, revset configs) -- 1054 passed.
- `cargo make --allow-private test-ui-analyze` -- 0 findings. `cargo make --allow-private test-dart-analyze` -- 0 findings (after sorting one import).
- `cargo make --allow-private test-ui-format` -- 0 changed. `dart format --output=none --set-exit-if-changed` on `app/lib/src/features` and the touched `app` tests -- 0 changed.
- Running check: deferred (frontmatter `deferred:`).

**Witnesses** (each seen red; "before" = without the change, "taken back" = that part of the change removed for one run):
- `zs_control_core_test.dart` "in a default-button scope ↩ goes to a composing input method first, then runs the default" -- before: `expect(await tester.sendKeyEvent(enter), isFalse)` Expected false, Actual true.
- `zs_control_core_test.dart` "in a default-button scope ↩ in a multi-line field makes a new line and runs no default" -- before: Expected false, Actual true.
- `settings_remotes_group_test.dart` "↩ on a focused Cancel runs the gold verb, not Cancel" -- before: `verbs` Expected ['add fork https://x/y.git null'], Actual [].
- `settings_remotes_group_test.dart` "↩ on a focused Cancel does nothing while the verb is off or runs" -- before: `settings-remote-form` found 0 (Cancel ran).
- `graph_inspector_test.dart` "↩ on a focused Cancel saves the describe form, not cancels it" -- before: `actions.ran.single` Bad state: No element.
- `graph_inspector_test.dart` "↩ on a focused Cancel while Save is blocked does nothing; the form stays" -- before: `inspector-summary` found 0 (Cancel ran).
- `graph_inspector_test.dart` "↩ in Details is left to the field (a new line) and saves nothing" -- multi-line check taken back: Expected false, Actual true.
- `settings_config_file_page_test.dart` "↩ on a focused Revert saves the draft, not reverts it" -- before: `configFileWrites` Expected [...], Actual [].
- `settings_config_file_page_test.dart` "a clean draft: ↩ on the focused back link does nothing" -- before: `settings-config-editor` found 0 (back ran).
- `settings_config_file_page_test.dart` "↩ in the editor is left to it (a new line) and saves nothing" -- multi-line check taken back: Expected false, Actual true.
- `graph_error_card_test.dart` "↩ on a focused Retry opens the config file, the gold button" -- before: `windows.settings` Expected [userConfigFile], Actual [].
- `graph_error_card_test.dart` "↩ on a focused all() leads to the search, the gold button" -- before: `windows.configurations` Expected 1, Actual 0.
- `graph_error_card_test.dart` "without a gold button ↩ on a focused Retry loads again" -- conditional wrap taken back (scope with a null default): `_card` Expected no matching candidates, found 1.
- `projects_window_test.dart` "↩ while the destination holds a composition commits it and clones nothing; the next ↩ clones" -- composing check taken back: Expected false, Actual true ("the input method commits").

**Guards** (not witnesses: green before and after):
- `graph_inspector_test.dart` "⌘↩ in Details saves the describe form" (added by the orchestrator; ⌘↩ passes the scope to the form's shortcut).
- Existing: "↩ runs the form; ↩ while the verb is off issues nothing" (remotes fields) and "summary only saves "S\n"; ↩ in Summary saves" (describe Summary).

**Orchestrator checks:**
- Before review: `zanshin_ui` `flutter test` 636 passed; `cargo make test-app` with the plan's paths 1054 passed; `test-ui-analyze` and `test-dart-analyze` 0 findings; `test-ui-format` and `dart format --set-exit-if-changed` on the touched app files 0 changed; `cargo make test-app test/features/graph/graph_inspector_test.dart` with the ⌘↩ guard 304 passed.
- After the review patches: `zanshin_ui` `flutter test` 636 passed; `cargo make test-app` with the plan's paths 1055 passed; both analyze steps 0 findings; both format checks 0 changed.

## Auto Run Result

Status: built

**Summary.** ↩ now runs the gold default button wherever the focus is in four more places: the Settings remotes form (Add / Rename / Set URL), the inspector's describe and squash form (Save / Squash), the config-file page (Save) and the graph error card (Open config file / Edit search). Nothing runs while the default is off or busy. `ZsDefaultButtonScope` now leaves ↩ to the focused text field while it holds an input method's composition (the next ↩ runs the default) and in a multi-line field (a new line). This covers every scope, the Clone form included.

**Files changed:**
- `packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart` -- ↩ passes on for a composing or multi-line field.
- `app/lib/src/features/settings/settings_remotes_group.dart` -- scope around the form, default the verb.
- `app/lib/src/features/graph/graph_inspector.dart` -- scope around the describe form; one `saveIfOn` for the scope and Save.
- `app/lib/src/features/settings/settings_config_file_page.dart` -- scope around the page, default Save while dirty.
- `app/lib/src/features/graph/graph_error_card.dart` -- scope only when a gold button shows.
- Tests: `zs_control_core_test.dart`, `settings_remotes_group_test.dart`, `graph_inspector_test.dart`, `settings_config_file_page_test.dart`, `graph_error_card_test.dart`, `projects_window_test.dart`.
- DS (repo files only): `RemotesGroup`, `ConfigFilePage`, `Dialog` and `Button` prompts.

**Review findings:** 20 findings (high 0, medium 0, low 14, false 4, maybe-false 2). Patched 2 (low): one enablement bool for the describe form's default and Save; the Button prompt names forms. Deferred 1: the composition fix checked only in widget tests, not with a real input method in the app (medium, unverified). Rejected: ↩ on Reload, Show, Load new and the back link runs the default (criterion 2 asks for it from any control of the place); read-only multi-line fields (no scope holds one; `SelectionArea` builds no `EditableText`); untested squash mode, Rename / Set URL, Load new, Reload, Show and numpad ↩ (same scope path as the tested cases); the error card's subtree remount when the gold button appears (rare, fix needs a key); the shared multi-line change (criterion 5 needs it); the ref popover without a test (nothing changes there); the plan-file findings (no code defect). False: empty triage log (written here), config page busy (`save()` returns while `_saving`), criterion 1 timing (recorded).

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 2.

**Verification:** see the verification notes. Full gate not run (gate rule for this run).

**Residual risks:**
- The composition fix assumes the macOS embedder hands ↩ to the framework while the composing range is still set, as Ralph's recording suggests. Not checked with a real input method (deferred).
- On the config page, ↩ on a focused Reload saves the draft over the file's change on disk, and ↩ on the back link saves (dirty) or does nothing (clean). This is the macOS default-button rule; Space still presses the focused control.
- The running check with Marionette was not done (deferred).
- The inspector's composer (Commit / Split) has a gold primary without a scope; the story does not name it.

Did a focused non-default button take ↩ before the change (each confirmed by a witness above)?
- Settings remotes form: yes. Cancel took ↩ and closed the form. Now ↩ runs Add / Rename / Set URL, and does nothing while the verb is off or runs.
- Inspector describe / squash form: yes. Cancel took ↩ and closed the form. Now ↩ runs Save (Squash in squash mode), and does nothing while Save is blocked. ⌘↩ is unchanged.
- Config file page: yes. Revert, and the back link with a clean draft, took ↩. Now ↩ outside the editor runs Save, and does nothing while the draft is clean.
- Graph error card: yes. Retry took ↩ on a config fault with a file, and `all()` on a failing search. Now ↩ runs Open config file / Edit search. A card with Retry only gets no scope, so Retry keeps ↩.
- Ref popover (name and move sheets): no. It has no non-default button: no Cancel, list rows take no focus, and its Tab stops are the field and the gold confirm, which both confirm on ↩. So it keeps its keys and gets no scope.
- In every scope, ↩ now passes on while the focused field holds an input method's composition (the Clone form included), and in a multi-line field.
