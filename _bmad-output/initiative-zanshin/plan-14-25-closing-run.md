---
title: 'Story 14.25 closing run: say when the graph menu items are grey'
type: chore
ticket: ''
created: '2026-12-13'
status: built
baseline_revision: '0681f4483e58ddf3786d4e3bd6f8c4e6ca5f9549'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred:
  - summary: >-
      The design system's menu section leaves out two items the app's menus have: Change › Absorb into Ancestors and View › Reload ⌘R.
    evidence: |-
      The Change and View lines under "MENU BAR & SHORTCUTS" list neither, while `_changeVerbs` and `_viewTools` in app_menu_model.dart build both. The readme itself names "View › Reload, ⌘R" in its icon section. Older than this run. Text only.
    location: >-
      _bmad-output/implementation-artifacts/design_system/readme.md, "MENU BAR & SHORTCUTS"
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): the menu section names Absorb into Ancestors and Reload ⌘R.
  - summary: >-
      The design system's menu section does not say that the Change and Go items and View's graph items are also grey while a sheet shows in the project window, an action runs, the working copy is stale or the graph did not load.
    evidence: |-
      `AppMenuModel._ready` in app_menu_model.dart returns null in these cases, which greys the same items whatever window is key. The menu section names only the key-window condition. Older than this run. Text only.
    location: >-
      _bmad-output/implementation-artifacts/design_system/readme.md, "MENU BAR & SHORTCUTS"
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): the menu section says when these items are grey, as the app's
      menu model has it.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.25 deferred. The design system's menu section ("MENU BAR & SHORTCUTS" in `_bmad-output/implementation-artifacts/design_system/readme.md`) says only for Undo and Redo that they are grey while another window or none is key. The app greys the Change and Go items and View's graph items under the same condition.

**Approach:** Add one sentence for all of these items to the section, and the dated line the readme's change log gets for every change. Text only: no code, component, card or token change, and nothing is published to claude.ai.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. A run that changes no behaviour (a refactoring, comments, documents) says so under the plan's verification notes, under "Witnesses", in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches (cargo test -p <crate>, clippy, fmt --check, cargo make test-app <path>, cargo make --allow-private test-<pkg>-analyze, dart format --set-exit-if-changed for touched packages). Coverage is not measured here. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: two lines in one document.

- Item 1 verified real. In `app/lib/src/app/menu/app_menu_model.dart`, `_MenuState.projectKey` gates every Change item (`change`, the squash sheet, `_syncGroup`), every Go item (`goTo`, Selection, Working Copy) and, through `preferences` in `_viewMenu`, View's Free, Compact, Detailed Cards, Group Stacks and Show Minimap. Edit Configurations…, Reload, the Zoom items and Enter Full Screen do not depend on it. Describe… has no action yet and is always grey, so "all items of Change" holds.
- The sentence sits in the section's introduction, because it covers three menus.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 12, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The change-log headline says when "the items that act on the graph are grey", but gives one condition of several — the headline now names the items and the one condition.
  - `[low]` `[patch]` (blind-hunter) Find and Reload act on the graph but stay active, against the headline — same cause, fixed by the same new headline.
  - `[low]` `[defer]` (blind-hunter) The Change line leaves out Absorb into Ancestors — real and older than this run; the intent allows nothing beyond its one item.
  - `[low]` `[defer]` (blind-hunter) The View line leaves out Reload ⌘R — same cause as the Absorb finding, one deferred entry.
  - `[low]` `[patch]` (blind-hunter) "While the project window is not key" only implies the case where no window is key — now "while a window other than the project window is key, or none is".
  - `[false]` `[reject]` (blind-hunter) Undo and Redo are missing from the sentence — it does not claim to be the full list, and the Edit line in the same section states their condition.
  - `[low]` `[reject]` (blind-hunter) The rule is not in the View, Change and Go lines — the intent asks for one sentence for all of them; repeating it in three lines adds text for little.
  - `[low]` `[reject]` (blind-hunter) The text does not say that grey Change items keep their target in the title and the toggles their checkmarks — true in the code, but the sentence claims nothing else, and it would be a second rule beyond the item.
  - `[low]` `[reject]` (blind-hunter) The sentence gives no reason for the rule — the reason is in `_MenuState.projectKey`'s doc comment; the menu section gives none for its other grey items either.
  - `[low]` `[patch]` (blind-hunter) The change-log entry is tagged "(wording)" though the design system had not stated the rule — now "(from the app, a condition the menu section left out)".
  - `[low]` `[defer]` (edge-case-hunter) The same items are grey while a sheet shows, an action runs, the working copy is stale or a load failed — real (`AppMenuModel._ready`) and older than this run; not the item's condition.
  - `[false]` `[reject]` (intent-alignment) The test of these items covers Projects as the key window, not "none is key" — every item reads the one `projectKey` value, and the Undo and Redo test covers it with no key window. No behaviour changed here.
  - `[low]` `[patch]` (intent-alignment) Two phrasings for one condition, "none" only implied — same cause and fix as the blind hunter's wording finding.
  - `[low]` `[reject]` (intent-alignment) The View, Change and Go lines themselves are unchanged — same as the placement finding above.
  - `[false]` `[reject]` (intent-alignment) Undo and Redo keep their own statement — they need it for the plain titles and the text-field exception.
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result`, witness line or check outcomes at review time — about the plan file, and written at Finalize as the workflow orders.
- The verification-gap lens reported no gaps.

## Verification

**Commands:**
- `cargo make test-app test/app/menu/app_menu_model_test.dart` -- expected: passes; its test 'with Projects key the Change, Go and graph View items are grey; with the project window key they act' lists the items the sentence names.

**Manual checks:**
- The items the sentence names are exactly the ones `projectKey` gates, and the diff touches only `readme.md`.

**Verification notes:**
- `cargo make test-app test/app/menu/app_menu_model_test.dart`: 38 tests passed, before and after the review patches.
- Manual check: the items match `app_menu_model.dart`; the diff holds two added lines and one removed line in `readme.md`. `git diff --check` is clean.
- Full gate not run, per the loop's gate rule. No Rust or Dart file changed, so no clippy, format or analyze run.

**Witnesses:** no behaviour change (a design-system text), so no new test.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`54d9e1c617a7d46b55945c78b285d4af1b178c94`): the menu section says in one sentence that all Change and Go items and View's Free, Compact, Detailed Cards, Group Stacks and Show Minimap are grey while a window other than the project window is key, or none is.

**Files changed:** `_bmad-output/implementation-artifacts/design_system/readme.md` -- the sentence under "MENU BAR & SHORTCUTS" and a dated change-log line.

**Review:** four lenses, 16 findings. Five were patched as wording fixes (three entries, all low) and three deferred (two entries, both low). Eight were rejected, each with its reason in the Review Triage Log: the sentence's place (twice), the missing pointer to Undo and Redo, their separate statement, titles and checkmarks, the reason for the rule, the test for no key window, and the plan's state at review time. Follow-up review recommended: false (patched: high 0, medium 0, low 3).

**Deferred (pre-existing, text only, no decision needed from Ralph):** the menu section leaves out Absorb into Ancestors and Reload; it does not name the other conditions that grey the same items.

**Verification:** the menu model tests passed (38); the named items were checked against the code. Full gate not run, per the loop's gate rule.

**Residual risk:** the published design system on claude.ai differs from the repo until Ralph publishes it.
