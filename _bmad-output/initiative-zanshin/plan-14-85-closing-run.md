---
title: "Story 14.85 closing run: the controls' docs name the form beside the sheet and the dialog"
type: chore
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: '9167f5ad47c0eb4cb82400c5dbea7512ee60e8a1'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: []
deferred:
  - summary: >-
      The docs of the select and the link say ↩ opens or follows them, without the exception that ↩ runs the default button inside a sheet, dialog or form that has one.
    evidence: |-
      Both controls sit on ZsControlCore, which leaves ↩ to a ZsDefaultButtonScope around it. `Select.prompt.md` and the doc of `ZsLink` state the exception; their counterparts, the doc of `ZsSelect` and `Link.prompt.md`, do not. Older than this run: the item covers the places that name the sheet and the dialog, and these two name neither.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_select.dart:39; _bmad-output/implementation-artifacts/design_system/components/controls/Link.prompt.md:11
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 5
  - summary: >-
      Two comments say ⌘↩ passes on to the sheet around a control "(the destructive confirm)", although two forms in the inspector take ⌘↩ too.
    evidence: |-
      The describe and squash form and the composer in `graph_inspector.dart` bind ⌘↩ in a CallbackShortcuts around their ZsDefaultButtonScope (Save, Squash, Commit, Split). Older than this run: the item is about ↩, not ⌘↩.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart:11; packages/zanshin_ui/lib/src/controls/zs_control_core.dart:247
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 5
---

<intent-contract>

## Intent

**Problem:** Story 14.85 deferred one item. (1) The doc comments and design-system prompts of the controls say that ↩ goes to the default button "inside a sheet or dialog". Forms outside a sheet or dialog have a default button too (since Story 14.76), so a reader would expect ↩ to press the focused button there. Only `Button.prompt.md`, `SplitButton.prompt.md` and `zs_split_button.dart` name all three.

**Approach:** (1) Write "sheet, dialog or form" in every place that describes this rule, the wording Story 14.85 used. No behaviour changes.

## Boundaries & Constraints

**Always:**
- Work off only this item. Design-system changes go to the repo files only; publishing is Ralph's.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change places that are right about a sheet alone: `Dialog.prompt.md`, and the comments on ⌘↩, which belongs to the sheet around a control.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change is wording only: about 25 places in comments and documents.
- **The item is real.** `ZsDefaultButtonScope` sits around forms that are neither a sheet nor a dialog: Clone in the Projects window, the remotes form and the config-file page in Settings, the inspector's describe and squash form, the composer, and the graph error card. In each of them ↩ runs the gold button, also with the focus on another control.
- **Changed:** the 13 places in `packages/zanshin_ui/lib` (the item's 11, plus two that say "the sheet's or dialog's"), the one in `app/lib` and the 9 in the design-system prompts. Two comments inside `zs_control_core.dart` and `zs_radio.dart` described the same rule with "a sheet" alone; they changed too.
- **Readme:** one line in the design system's change log, because the prompts are not published yet.
- **Story numbers:** two of the rewritten doc comments (`ZsControlCore`, `ZsMenuButton`) named a story; the number is gone, as project-context.md asks for a rewritten comment.
- **Left alone:** `Dialog.prompt.md` (about the sheet itself) and the comments on ⌘↩. The review showed that the second reason under **Never** is wrong: two forms take ⌘↩ as well. Those comments are about another key than the item, so they are deferred.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 11, false 8, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind-hunter) `Link.prompt.md` says ↩ follows the link, without the default button — real and older than this run; the prompt never named the sheet or the dialog, so it is not part of the item.
  - `[low]` `[defer]` (blind-hunter) The doc of `ZsSelect` says ↩ opens the list, without the exception — same entry as the link.
  - `[low]` `[defer]` (blind-hunter) The comments on ⌘↩ name only the sheet, while two inspector forms take it — confirmed in `graph_inspector.dart`; another key than the item.
  - `[low]` `[reject]` (blind-hunter) "Sheet, dialog or form" does not name the error card, the config-file page and the Configurations window — Story 14.76 counts the card and the page among the forms with a gold button, and the Configurations window is a dialog; a fourth word in some 25 places would cost more than it tells.
  - `[low]` `[reject]` (blind-hunter) The docs of the toggles do not say that the form may have no default button — "the default button of the … around" already needs one to exist, and the core's doc says what happens without; a condition in eight more places is not worth it.
  - `[false]` `[reject]` (blind-hunter) `Checkbox.prompt.md` line 13 says only "the default button" — true as it stands, and the line above it names the container.
  - `[low]` `[reject]` (blind-hunter) The header comments of the JSX sources give ↩ without the exception — they describe the JSX component, which has no default-button scope; the prompt beside each carries the app's rule.
  - `[low]` `[reject]` (blind-hunter) The design system does not say in one place which exceptions hold in a form — the new line is stated where a form has a multi-line field (`ConfigFilePage.prompt.md`, the kit's README for the composer); only the input method's ↩ is named for sheets alone, and a new general rule is more than this item asks for.
  - `[low]` `[patch]` (blind-hunter) The `[iconOnly]` paragraph of `ZsMenuButton` was not wrapped again after the story number went, and "Claude's proposal" stays in `ZsControlCore` — the paragraph is wrapped; the note on the proposal stays, other docs (`ZsSelect`) mark such choices the same way.
  - `[low]` `[defer]` (edge-case-hunter) The doc of `ZsSelect` leaves the exception out — same entry as the blind hunter's second.
  - `[low]` `[defer]` (edge-case-hunter) `Link.prompt.md` leaves the exception out — same entry as the blind hunter's first.
  - `[low]` `[reject]` (edge-case-hunter) The wording does not cover the graph error card — same as the blind hunter's fourth; the card's own doc states the rule.
  - `[false]` `[reject]` (intent-alignment) Four changed places are not on the item's list — they state the same rule with the same gap; leaving them would have left the item half done.
  - `[false]` `[reject]` (intent-alignment) Two story numbers went although the item does not ask for it — project-context.md asks for it in a comment that is rewritten.
  - `[false]` `[reject]` (intent-alignment) The readme line is not named in the item — the design system's change log has a line for every change that is not published yet.
  - `[false]` `[reject]` (intent-alignment) The new wording does not name the error card — descriptive; no other outcome than the blind hunter's fourth.
  - `[false]` `[reject]` (intent-alignment) `Dialog.prompt.md` still names only the sheet — it describes the sheet itself, and is right about it.
  - `[false]` `[reject]` (intent-alignment) The doc of `ZsSelect` is unchanged — descriptive; deferred through the blind hunter's second.
  - `[false]` `[reject]` (intent-alignment) The plan has no outcomes, witnesses or run result yet — names no defect in the code; recorded below.

The verification-gap lens reported no finding.

## Verification

**Commands:**
- `rg -n -U -i "\bsheets?('s)?[\s/*]+or[\s/*]+(a\s+)?dialog" packages app/lib app/test _bmad-output/implementation-artifacts/design_system` (from the repo root) -- expected: no hit
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed` on the touched Dart files -- expected: nothing to change
- `flutter test` in `packages/zanshin_ui`, and `cargo make test-app test/features/graph/inspector_flat_button_test.dart` -- expected: all pass

**Checks run (2026-12-12), on the final tree:**
- the `rg` search: no hit
- `cargo make --allow-private test-ui-analyze`: 0 findings; `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed` on the 12 touched Dart files: 0 changed
- `flutter test` in `packages/zanshin_ui`: 647 passed
- `cargo make test-app test/features/graph/inspector_flat_button_test.dart`: 2 passed
- Not run: the full gate and coverage (gate rule); the bundle check, because no `.jsx` changed

**Witnesses:** none. This run changes no behaviour, only comments and documents.

## Auto Run Result

Status: built

**Items**
1. Fixed (5b45aaee). The doc comments and design-system prompts now say that ↩ goes to the default button of a sheet, dialog or form: all 21 places the item lists, and four more in the same files that stated the same rule with other words. No behaviour changed.

**Files changed**
- `packages/zanshin_ui/lib/src/controls/` -- comments in `zs_default_button_scope.dart`, `zs_control_core.dart`, `zs_button.dart`, `zs_menu_button.dart`, `zs_icon_button.dart`, `zs_link.dart`, `zs_chip.dart`, `zs_checkbox.dart`, `zs_radio.dart`, `zs_switch.dart`, `zs_disclosure.dart`
- `app/lib/src/features/graph/inspector_flat_button.dart` -- the class doc
- `_bmad-output/implementation-artifacts/design_system/components/` -- the prompts of `IconButton`, `MenuButton`, `Chip`, `Disclosure`, `Radio`, `Checkbox`, `Select` and `Switch`
- `_bmad-output/implementation-artifacts/design_system/readme.md` -- one line in the change log; not published

**Review:** 19 findings from four lenses. One entry patched (`low`): a paragraph in `zs_menu_button.dart` is wrapped again. Two entries deferred (five findings, both `low`, see `deferred`): the docs of the select and the link leave the default button out, and two comments on ⌘↩ name only the sheet. Neither needs a decision from Ralph; both are outside the item. Thirteen findings rejected:
- The wording does not name the error card and similar places (three findings): they count as forms or dialogs.
- The toggles' docs do not say that a form may have no default button: the core's doc does.
- `Checkbox.prompt.md` has a shorter second line: it is true, and the line above names the container.
- The JSX comments leave the exception out: they describe the JSX component.
- No single place states the exceptions for forms: more than the item asks for.
- Four extra places, two story numbers and the readme line are not on the item's list (three findings): same rule, a project rule, and the change log's habit.
- `Dialog.prompt.md` names only the sheet: it is about the sheet.
- The doc of `ZsSelect` is unchanged: deferred under another finding.
- The plan had no results yet: recorded now.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 1).

**Verification:** the checks above, all passed.

**Residual risks:** none known. The design-system artifact on claude.ai keeps the old wording until Ralph publishes.
