---
title: 'Return goes to the default button, Space activates the control'
type: bugfix
ticket: '27'
created: '2026-12-09'
status: built
baseline_revision: 'c2845b4ded130a85197daea058a71299cb4e368a'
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
      Sheets and windows with a gold primary but no ZsDefaultButtonScope (the revset Configurations window, the
      Projects window's clone form) still let a focused non-default button take Return.
    evidence: |-
      revset_configs_window.dart:404 runs ok() on Return outside text fields from its own _onKey, but Cancel and
      Apply are ZsButtons outside any scope, so Return on them presses them (pre-existing). Since this story, Return
      on a focused chip or switch there bubbles to _onKey and runs OK, which matches R1/R2. Wrapping the window's
      content in ZsDefaultButtonScope(onDefault: ok) (keeping its text-field exception) would make the buttons
      follow the rule too. Story 14.27's R3 names only ZsConfirmDialog and the push sheet.
    location: >-
      app/lib/src/features/graph/revset_configs/revset_configs_window.dart:404
    severity: medium
    resolved: >-
      2026-12-09 — fixed (plan-14-27-closing-run, commit bca8b0d7): the revset Configurations window and the clone
      form sit in a ZsDefaultButtonScope; Return from a focused Cancel runs OK / Clone.
---

<intent-contract>

## Intent

**Traces:** R18 (D18, report §10.4)

**Problem:** Every Zs control takes Return as its own activation, so Return on a focused row checkbox of the push sheet toggles the checkbox instead of pushing, and Return on a focused Cancel in a standard confirm dialog cancels instead of confirming. macOS gives Space to the focused control and Return to the default button of the sheet or dialog around it.

**Approach:** A new `ZsDefaultButtonScope` in `zanshin_ui` marks a sheet or dialog that has a default button and runs it on Return. Inside such a scope no `ZsControlCore` control (nor the radio) takes Return, so Return bubbles to the scope. Checkbox, chip, switch and radio take Space only, everywhere. `ZsConfirmDialog` and the push sheet wrap their content in the scope with their default.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Space on any focused Zs control still activates it (a button presses, a checkbox toggles, a radio selects).
- Text fields, menus, lists, the graph's rows and the projects tree keep their own Return.
- Doc comments and DS prompts state the keys as built; comments name no story or epic (project-context.md, Code Quality).
- The DS change goes to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Change what a default button does once it runs, Esc, Tab order, or ⌘↩ in a destructive dialog.
- Build the sheets of 14.71 and 14.26 (they use this rule later), or put other sheets (revset configs window, graph move sheet, name sheet) under the scope.
- Publish the DS to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18-1 | Toggle control, no sheet | focused checkbox / chip / switch / radio; Space, then Return | Space toggles (radio selects); Return leaves it unchanged | — |
| R18-2 | Toggle control in a sheet | push sheet, row checkbox focused by Tab; Return | Push runs; checkbox unchanged | — |
| R18-2 | Other button in a sheet | standard `ZsConfirmDialog`, focus tabbed to Cancel; Return | confirm runs, not cancel | — |
| R18-2 | Space on a non-default button | destructive dialog, focus on the red button; Space / Return | Space confirms; Return cancels | — |
| R18-3 | Defaults | destructive or no confirm button → Cancel; standard / warn → gold primary; push sheet → Push (Done once pushed) | Return runs that one | ⌘↩ still confirms a destructive dialog |
| R18-4 | Disabled or busy default | Push disabled while the check runs, row checkbox focused; dialog busy | Return runs nothing, no checkbox toggles | — |
| R18-5 | Button, no scope | focused `ZsButton` outside any scope; Return, Space | the button runs on each | — |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` -- `_CoreController._isActivationKey` / `_handleKey` (lines ~233, ~434) treat ↩ and Space alike; `_CoreInput.build` passes `activateOnKeys`. Add the Return rule here; the `_modified` guard (⌘⌃⌥) stays.
- `packages/zanshin_ui/lib/src/controls/zs_checkbox.dart` (~200), `zs_switch.dart` (~128), `zs_chip.dart` (~109; the inner ✕ at ~390 is a button and keeps Return) -- `ZsControlCore` users that become Space-only; their doc comments name the keys.
- `packages/zanshin_ui/lib/src/controls/zs_radio.dart` -- not on the core: `RawRadio` activates through the app's `ActivateIntent` shortcut (↩ and Space both map to it). The wrapper `Focus.onKeyEvent` (~189) and `_activationKeys` (~251) are where Return gets stopped outside a scope and let through inside one.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` (~137) -- stays a Return taker outside a scope; doc comment states the keys.
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- `_confirmKey` keeps ⌘↩; footer buttons with `_unlessBusy`; doc comment "Keys" paragraph rewrites.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` -- unchanged; Esc and focus stay its own.
- `packages/zanshin_ui/lib/zanshin_ui.dart` -- barrel; export the new scope.
- `app/lib/src/features/sync/push_sheet.dart` -- `_PushSheetState.build` (~87) binds ↩ / numpad ↩ to `_PushSheetController.enter` in `CallbackShortcuts`; `enter` already does Done or Push and skips the name field; `PushSheetModel.push` already returns when `!canPush`.
- Tests: `packages/zanshin_ui/test/controls/{zs_control_core,zs_checkbox,zs_chip,zs_switch,zs_radio,zs_button,zs_confirm_dialog}_test.dart` (helpers `useMacFocus`, `setUpIconRegistry` in `test/helpers/`); `app/test/features/sync/push_sheet_test.dart` (rig with `rig.sync.pushes`; tests at ~909, ~1966, ~2001). Existing tests that assert ↩ toggles (switch "Space and ↩ toggle", chip ~67, core ~189/~211/~277/~380, radio ~205) or "destructive: ↩ presses it" change with the rule.
- App tests that press Return near these controls and must stay green: `app/test/features/bookmarks/ref_delete_flow_test.dart` (destructive dialog with radios), `app/test/features/projects/projects_window_test.dart`, `app/test/features/graph/revset_configs/revset_configs_window_test.dart`, `app/test/features/settings/`.
- DS: `_bmad-output/implementation-artifacts/design_system/components/forms/{Checkbox,Switch}.prompt.md`, `components/controls/{Chip,Radio,ConfirmDialog}.prompt.md`, `components/actions/Button.prompt.md`, `components/surfaces/Dialog.prompt.md`.

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart` -- new `ZsDefaultButtonScope({required VoidCallback? onDefault, required Widget child})`: a private `InheritedWidget` marker plus a non-focusable `Focus` whose `onKeyEvent` runs `onDefault` on an unmodified ↩ / numpad ↩ key-down and returns handled for its down and repeat (null `onDefault` = a disabled default: handled, nothing runs); a static `encloses(BuildContext)`. Export it from `zanshin_ui.dart` -- one place for the default-button rule that 14.71 and 14.26 reuse.
- [x] `zs_control_core.dart` -- add `activateOnReturn` (default true); the core ignores ↩ (lets it bubble) when `activateOnReturn` is false or `ZsDefaultButtonScope.encloses(context)`; Space unchanged; update doc comments -- R18-1, R18-2, R18-5.
- [x] `zs_checkbox.dart`, `zs_switch.dart`, `zs_chip.dart` (the chip itself, every kind) -- pass `activateOnReturn: false`; doc comments say Space -- R18-1.
- [x] `zs_radio.dart` -- wrapper `Focus`: ↩ is ignored inside a scope (reaches the default) and taken without effect outside one, so the app's `ActivateIntent` never selects on ↩; the held-disabled case keeps taking Space -- R18-1, R18-2.
- [x] `zs_confirm_dialog.dart` -- wrap the content in `ZsDefaultButtonScope`: default = confirm for standard/warn with a confirm button, else cancel; nothing while busy; ⌘↩ unchanged; rewrite the "Keys" doc paragraph -- R18-2, R18-3, R18-4.
- [x] `app/lib/src/features/sync/push_sheet.dart` -- replace the ↩ bindings in `CallbackShortcuts` with a `ZsDefaultButtonScope(onDefault: _sheet.enter)` at the same place (above the `FocusScope`); Esc stays; update the class doc -- R18-2, R18-3, R18-4.
- [x] Tests (written first, seen red): per control in its test file -- Space toggles, ↩ does not (checkbox, chip, switch, radio); core/button -- in a scope ↩ on a focused button runs the scope's default and not the button, Space presses the button, a radio in a scope gives ↩ to the default; outside a scope ↩ and Space run a button; confirm dialog -- standard with focus tabbed to Cancel: ↩ confirms; destructive with focus tabbed to the red button: ↩ cancels, Space confirms; no confirm button: ↩ cancels; busy: ↩ nothing; ⌘↩ still confirms; push sheet -- Tab to a row checkbox, ↩ pushes and the checkbox stays; focus on Cancel, ↩ pushes; Push disabled while the check runs, row checkbox focused, ↩ pushes nothing and the checkbox stays. Update the existing tests the rule changes.
- [x] DS prompts (repo files only) -- Checkbox, Chip, Switch, Radio: Space toggles/selects, ↩ goes to the default button (Switch drops "↩ too, as macOS"); Button: Space presses, ↩ presses only where no sheet or dialog with a default button is around it; ConfirmDialog (and Dialog if it states keys): names its default buttons as in R18-3 and ⌘↩ -- R18-6.
- [x] Visual / running check -- catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette): open the push-sheet use case, Tab to a row checkbox, press ↩, see the checkbox unchanged; the running app's push sheet needs a project opened through the native folder picker, which an unattended run cannot drive. What cannot be done goes to `deferred:` with the reason.

**Acceptance Criteria:**
- R18-6: WHEN the story is done, the DS prompts of Checkbox, Chip, Switch, Radio, Button and ConfirmDialog shall state these keys.
- R18: WHEN the targeted checks run, the `zanshin_ui` and `app` tests, both analyze steps and `dart format --set-exit-if-changed` shall pass.

## Implementation Notes

- `ZsDefaultButtonScope.encloses` is a public static on a widget: it carries `// ignore: extra_lints/prefer_widget_private_members` with a WHY line, following the pattern the app uses for its lookups (`ShellScope`, `ProjectCapsule`).
- The confirm dialog's scope sits inside its ⌘↩ `Focus`, so ⌘↩ passes the scope (it ignores modified ↩) and reaches `_confirmKey` unchanged.
- The push sheet keeps Esc in `CallbackShortcuts`; the scope sits between it and the `FocusScope`. The rename popover in the root overlay stays outside the scope: it is built from the `OverlayPortal`'s context, which lies above the scope.
- The DS `Dialog.prompt.md` states keys, so it got the ↩ / Space line too. `PushDialog.prompt.md` already said "Space toggles the focused row; ↩ pushes", so it was left as it is.
- After review (2026-12-09):
  - The `ZsDefaultButtonScope` doc now says that only a control whose own key handler takes ↩ keeps it (a field's completion list, a menu, a list). A plain text field's submit gives way to the default.
  - Every doc that names "Space / ↩" now carries the exception "inside a sheet or dialog with a default button ↩ runs that default". This covers the `ZsControlCore` docs, `ZsIconButton`, `ZsDisclosure`, `ZsLink`, `ZsSplitButton`, `ZsMenuButton`, `InspectorFlatButton`, and the DS prompts IconButton, Disclosure, SplitButton, MenuButton and Select. `Dialog.prompt.md` limits the ↩ sentence to sheets that declare a default button (`ConfirmDialog`, the Push sheet). The doc lines in `zs_button.dart`, `zs_switch.dart`, `zs_disclosure.dart` and `zs_confirm_dialog.dart` were re-wrapped to 120 columns.
  - DS `ConfirmDialog.jsx`: plain ↩ runs the default from anywhere (Cancel when the dialog is destructive or has no confirm button, otherwise confirm), ⌘↩ / ⌃↩ confirm a destructive dialog, and ↩ does nothing while busy. `_ds_bundle.js` was left as it is: no script builds it (`.claude/skills/design-artifacts/SKILL.md` says its blocks are rewritten by hand when the DS is published).
  - `ZsConfirmDialog.build` computes one `cancelIsDefault` for both `initialFocus` and the scope's `onDefault`.
  - `InspectorFlatButton` passes `activateOnReturn: checked == null`. As a checkbox (the diff's Viewed toggle) it takes Space only, like `ZsCheckbox`.
  - The test asked for in the push sheet's done phase (↩ runs Done with the focus on another control) cannot be built as asked: after a partial push, Done is the sheet's only Tab stop (a Tab walk from Done stayed on `push-done` six times). Instead `push_sheet_test` "a recorded partial push says Undo works" now ends with ↩ and expects the sheet closed, which pins the done branch of `enter` behind the scope (added by the orchestrator; 101 passed).

## Plan Change Log

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 23 findings — high 0, medium 5, low 15, false 3, maybe-false 0
- findings:
  - `[medium]` `[defer]` blind: the revset Configurations window has its own ↩ → OK (`revset_configs_window.dart:404`) but no scope, so a focused Cancel / Apply still takes ↩; chips and the switch there now hand ↩ to OK — the button half is pre-existing (no change made a button there take ↩), the chip/switch half is the intended R1/R2 outcome; recorded in `deferred:`.
  - `[low]` `[reject]` blind: the radio takes ↩ outside a scope while core toggles let it bubble — the only `ZsRadio` user in the app (`ref_delete_sheet.dart`) sits in a confirm dialog's scope; letting it bubble outside one would need a second mechanism against the app's `ActivateIntent`.
  - `[low]` `[patch]` blind: the scope's doc claimed text fields keep ↩, but a plain field's submit never sees a handled ↩ — doc reworded (only a control whose own key handler takes ↩ keeps it).
  - `[low]` `[reject]` blind: the default button shows no pressed fill on ↩ inside a scope — cosmetic; driving the default's pressed state from the scope adds a channel between scope and button.
  - `[low]` `[patch]` blind: other toggle-like controls still take ↩ (segmented, the Viewed toggle, toggled icon buttons) — the Viewed toggle is the DS checkbox, so `InspectorFlatButton` passes `activateOnReturn: checked == null` with a witness test; segmented and icon buttons are not the four controls the intent names.
  - `[low]` `[patch]` blind: Dart docs and DS prompts of other core controls still say "Space / ↩" without the scope exception — the exception added to the core, icon button, disclosure, link, split button, menu button, flat button docs and the IconButton, Disclosure, SplitButton, MenuButton, Select prompts.
  - `[low]` `[patch]` blind: `Dialog.prompt.md` claimed ↩ runs the default in every sheet — limited to sheets that declare a default button.
  - `[low]` `[patch]` blind: `ZsConfirmDialog` stale comment above `defaultAction` and the Cancel-is-default condition computed twice — one `cancelIsDefault` bool, comments fixed. (The sub-claim that a label with null `onConfirm` makes ↩ do nothing is false as a defect: a click on that button does nothing too.)
  - `[low]` `[patch]` blind: untested claims (↩ repeat, done-phase ↩, ⇧↩) — added the held-↩ test (down, repeat, up → default once) and a done-phase ↩ test; ⇧↩ as plain ↩ matches macOS and was left.
  - `[low]` `[patch]` blind: rewritten doc lines in `zs_button.dart` and `zs_switch.dart` ran past 120 columns — re-wrapped.
  - `[low]` `[reject]` blind: the ⌘/⌃/⌥ check is duplicated between the scope and the core — sharing it needs a new public helper; no caller diverges today.
  - `[low]` `[reject]` edge: the radio takes modified ↩ (⌘↩) outside a scope — no radio sits outside a scope in the app, and the fix adds a guard.
  - `[low]` `[patch]` edge: ↩ in a text field inside the scope never reaches text input — same root cause and fix as the text-field doc row above.
  - `[false]` `[reject]` edge: focus could fall back to the sheet's FocusScope above the confirm dialog's scope — in `ZsConfirmDialog` the initial focus is always a live button, no button leaves, and a click never takes focus (the core never focuses on a pointer press); the old code did nothing there either.
  - `[false]` `[reject]` edge: an add chip ignores ↩ outside a scope where `ZsButton` takes it — intended: the decision of 2026-12-02 makes every chip Space-only.
  - `[low]` `[patch]` edge: the Viewed toggle still toggles on ↩ — same root cause and fix as the toggle-like row above.
  - `[medium]` `[patch]` verification-gap: no test sends ↩ in a warn dialog — added "warn: ↩ confirms, and still confirms with the focus tabbed to Cancel".
  - `[medium]` `[patch]` verification-gap: ↩ in the push sheet's done phase untested — Done is the only Tab stop there; "a recorded partial push says Undo works" now ends with ↩ and expects the sheet closed.
  - `[medium]` `[defer]` verification-gap: the Configurations window keeps its own ↩ handling and is not under the scope — grouped with the first row; in `deferred:`.
  - `[medium]` `[defer]` intent-alignment: sheets with a gold primary but no scope (Configurations window, the Projects window's clone form) keep the old button ↩ — grouped with the first row; in `deferred:`.
  - `[low]` `[patch]` intent-alignment: the ConfirmDialog prompt now disagrees with the DS prototype — `ConfirmDialog.jsx` updated (plain ↩ runs the default, ⌘/⌃↩ confirms a destructive one); `_ds_bundle.js` is rewritten by hand at publish time (Ralph's).
  - `[low]` `[reject]` intent-alignment: no test for switch/chip inside a scope, Space on a push-sheet button, or the push sheet while pushing — they run through the same core branch the scope tests and the checkbox push-sheet tests cover; more tests add no new path.
  - `[false]` `[reject]` intent-alignment: no sign the running check was done — the plan's verification notes record the catalogue check with Marionette on `sync/push-sheet/preselection`.

## Design Notes

Return bubbling, not a callback lookup: the scope's `Focus` sits above the sheet's controls, and every handler on the way (core, radio wrapper) returns `ignored` for ↩ inside a scope. The app's `ActivateIntent` shortcut sits higher still, so outside a scope the radio wrapper must take ↩ itself.

```dart
// zs_control_core.dart, in _handleKey
if (_isReturn(key) && !takesReturn) return KeyEventResult.ignored; // the scope's default gets it
```

`takesReturn` = `control.activateOnReturn && !ZsDefaultButtonScope.encloses(context)`, read in `_CoreInput.build`. Other core users (icon button, select, segmented, disclosure, link, split button) keep ↩ outside a scope and give it to the default inside one: the macOS rule for every control in a dialog. The push sheet keeps `enter`'s name-field exception; a later sheet with text fields decides its own.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test` -- expected: all pass
- `cargo make test-app` (no path: the whole `app` suite, since every app window uses the Zs controls) -- expected: all pass
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cargo make --allow-private test-ui-format` and `dart format --set-exit-if-changed` on the touched `app` files (the repo's formatter config) -- expected: no changes

**Manual checks (if no CLI):**
- Catalogue push-sheet use case via Marionette: Tab to a row checkbox, ↩ leaves it unchanged.

### Verification notes (2026-12-09)

**Checks run:**
- `flutter test` in `packages/zanshin_ui` -- 631 passed (re-run after the lint fixes: 631 passed).
- `cargo make test-app` (whole suite) -- 4073 passed.
- `cargo make test-app test/features/sync/push_sheet_test.dart` -- 101 passed.
- `cargo make --allow-private test-ui-analyze` -- 0 findings. The first run had 3 findings (`prefer_widget_private_members` and `member_ordering` on `encloses`, `prefer_extracting_callbacks` in a test); all fixed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `cargo make --allow-private test-ui-format` -- 0 changed; `dart format --set-exit-if-changed` on `push_sheet.dart` and `push_sheet_test.dart` -- 0 changed.
- Catalogue (`flutter run -d macos -t widgetbook/main.dart`, Marionette, `zanshinCatalogue.open path=sync/push-sheet/preselection`): focus started on Push. ⇧Tab moved it back to a row checkbox (its tooltip showed), and ↩ started the push ("Pushing to origin…", Push busy). Every row checkbox kept its tick.

**Witnesses** (each seen failing before its change):
- `zs_control_core_test` "in a default-button scope ↩ on a focused button runs the scope's default; Space presses the button" -- `Expected: ['default'] Actual: ['button']`.
- `zs_control_core_test` "a disabled default takes ↩ and runs nothing; ⌘↩ passes on" -- `Expected: (0, 0) Actual: (1, 0)`.
- `zs_checkbox_test` "focused: Space toggles, ↩ leaves it to the default button" -- `Expected: empty Actual: [true, true]`.
- `zs_switch_test` "Space toggles, ↩ does not; …" (was "Space and ↩ toggle") -- `Expected: [true] Actual: [true, true]`.
- `zs_chip_test` "focused, every kind takes Space and leaves ↩ to the default button" -- `at location [0] is 'toggle true' instead of '↩ Aa'`.
- `zs_radio_test` "focused: Space chooses, ↩ does not" -- `Expected: 'new' Actual: 'squash'`.
- `zs_confirm_dialog_test` "standard, focus tabbed to Cancel: ↩ still confirms, Space cancels" -- `Expected: ['confirm'] Actual: ['cancel']`.
- `zs_confirm_dialog_test` "destructive, focus tabbed to the red button: ↩ cancels, Space confirms" -- `Expected: ['cancel'] Actual: ['confirm']`.
- `zs_confirm_dialog_test` "without a confirm button … ↩ cancels from either button …" -- `at location [1] is 'secondary' instead of 'cancel'`.
- `push_sheet_test` "↩ on a row checkbox reached with Tab pushes and leaves the checkbox as it is" -- `Actual: []` (no push). Seen red with the checkbox's `activateOnReturn: false` taken back. The red run expected the wrong command (`--bookmark main`); the fix only corrected the expected command to the bare `jj git push`, and the failure seen was "nothing pushed".
- `push_sheet_test` "↩ with the focus on Cancel pushes" -- `Actual: []`. Seen red with the new core and the old `CallbackShortcuts` (Cancel took ↩ and cancelled).
- `push_sheet_test` "↩ on a row checkbox while the check runs pushes nothing and leaves the checkbox as it is" -- `Expected: true Actual: <false>` (↩ unticked `main`). Seen red with the checkbox's `activateOnReturn: false` taken back.

These tests change no behaviour and guard rules that stay. They passed before and after the change:
- `zs_control_core_test` "a radio in a default-button scope gives ↩ to the default and chooses nothing". The app's `ActivateIntent` shortcut sits above the scope, so ↩ from a radio already reached the scope. The test guards the radio wrapper's in-scope branch.
- `zs_button_test` "focused outside a default-button scope: ↩ and Space press it" (R18-5).
- Renamed and unchanged: `zs_confirm_dialog_test` "destructive: … ↩ cancels, ⌘↩ confirms"; the existing busy test (↩, ⌘↩ and Esc do nothing) covers R18-4 for the dialog.

**After review (2026-12-09), checks run:**
- `flutter test test/controls/zs_confirm_dialog_test.dart test/controls/zs_control_core_test.dart test/controls/zs_button_test.dart test/controls/zs_switch_test.dart` in `packages/zanshin_ui` -- all passed.
- `cargo make test-app test/features/sync/push_sheet_test.dart test/features/graph/inspector_flat_button_test.dart test/features/graph/inspector_diff_view_test.dart test/features/graph/graph_inspector_test.dart` -- 584 passed.
- `cargo make --allow-private test-ui-analyze` and `test-dart-analyze` -- 0 findings. `dart format --set-exit-if-changed` on the touched files -- 0 changed.

**Witness (after review):**
- `inspector_flat_button_test` "as a checkbox: Space runs it, ↩ leaves it to the default button" -- `Expected: empty Actual: [true, true]`, run before `activateOnReturn: checked == null` was added.

These new tests guard behaviour from the first change. They pass, and they were not run against the old code:
- `zs_confirm_dialog_test` "warn: ↩ confirms, and still confirms with the focus tabbed to Cancel".
- `zs_control_core_test` "a held ↩ on a focused button in a default-button scope runs the default once and never the button" (key down, repeat, up).
- `inspector_flat_button_test` "as a button: ↩ and Space run it".
- `push_sheet_test` "a recorded partial push says Undo works", extended: ↩ after the push runs Done and closes the sheet.

**Orchestrator re-verification after the review fixes:**
- `flutter test` in `packages/zanshin_ui` -- 633 passed.
- `cargo make --allow-private test-ui-analyze` and `test-dart-analyze` -- 0 findings; `test-ui-format` and `dart format --set-exit-if-changed` on the touched app files -- 0 changed.
- `cargo make test-app test/features/sync test/features/bookmarks test/features/projects test/features/graph/revset_configs test/features/graph/inspector_flat_button_test.dart test/features/graph/inspector_diff_view_test.dart test/features/settings` -- 1152 passed.
- `cargo make test-app test/features/sync/push_sheet_test.dart` after the done-phase ↩ line -- 101 passed.

## Auto Run Result

Status: built

**Summary.** ↩ now runs the default button of a sheet or dialog, and Space acts on the focused control (the macOS rule). A new `ZsDefaultButtonScope` in `zanshin_ui` marks a sheet with a default button and runs it on ↩; inside it no Zs control takes ↩. Checkbox, chip, switch, radio and the inspector's Viewed toggle take Space only, everywhere. `ZsConfirmDialog` (default: the gold primary for standard/warn, Cancel for destructive or without a confirm button; nothing while busy; ⌘↩ unchanged) and the push sheet (default: Push, Done after the push; nothing while Push is off) wrap their content in the scope. Buttons outside a scope keep ↩.

**Files changed:**
- `packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart` -- new scope widget, exported from `zanshin_ui.dart`.
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` -- `activateOnReturn`; ↩ passes on inside a scope.
- `zs_checkbox.dart`, `zs_switch.dart`, `zs_chip.dart` -- Space only. `zs_radio.dart` -- ↩ to the scope inside one, taken without effect outside.
- `zs_confirm_dialog.dart` -- the scope with its default; one `cancelIsDefault` bool for focus and default.
- `zs_button.dart`, `zs_icon_button.dart`, `zs_disclosure.dart`, `zs_link.dart`, `zs_split_button.dart`, `zs_menu_button.dart` -- doc comments state the keys.
- `app/lib/src/features/sync/push_sheet.dart` -- the scope replaces the ↩ bindings. `app/lib/src/features/graph/inspector_flat_button.dart` -- Space only as a checkbox.
- Tests: `zs_{control_core,checkbox,chip,switch,radio,button,confirm_dialog}_test.dart`, `push_sheet_test.dart`, new `inspector_flat_button_test.dart`.
- DS (repo files only): prompts of Checkbox, Switch, Chip, Radio, Button, ConfirmDialog, Dialog, IconButton, Disclosure, SplitButton, MenuButton, Select; `ConfirmDialog.jsx`.

**Review findings:** 23 findings (medium 5, low 15, false 3). Patches applied: 12 rows (medium 2: the warn-dialog ↩ test and the done-phase ↩ test; low 10: scope doc on text fields, key docs and DS prompts of the other controls, Dialog prompt scope, confirm dialog comment and single bool, held-↩ test, doc wrap, Viewed toggle Space-only with witness, ConfirmDialog.jsx). Deferred: 1 entry (3 medium rows): sheets with a gold primary but no scope, the revset Configurations window first. Rejected: radio takes ↩ outside a scope (only radio user is inside a scope); no pressed fill on the default for ↩ (cosmetic, needs a new channel); duplicated modifier check (needs a public helper); radio takes ⌘↩ outside a scope (no such radio in the app); untested combos of switch/chip in a scope and the push sheet while pushing (same core path is tested); false: focus fallback above the confirm dialog's scope, add chip ignoring ↩ (intended), running check not shown (recorded in the verification notes).

**Follow-up review recommended:** false. Two medium entries were patched (high 0, medium 2, low 10), but both were tests added for behaviour already built, and they ran green; no unverified risk can be named.

**Verification:** see the verification notes above. Witnesses seen red for every behaviour change (13). Full gate not run (gate rule for this run); `zanshin_ui` suite 633 passed, whole `app` suite 4073 passed before the review fixes and the affected app folders 1152 passed after them, both analyze steps 0 findings, format clean. Catalogue check with Marionette on `sync/push-sheet/preselection`: Tab to a row checkbox, ↩ pushed and left every checkbox ticked.

**Residual risks:**
- Inside a scope every core control (select, segmented, disclosure, icon button, link) now gives ↩ to the default; the push sheet's remote and mode controls follow that too.
- The default button no longer shows its pressed fill on ↩.
- `_ds_bundle.js` still holds the old ConfirmDialog key handler until the DS is published (Ralph's).
- The whole `app` suite was not re-run after the review fixes; the review fixes touched only docs, `ZsConfirmDialog`'s internal bool, `InspectorFlatButton` and tests.
