---
title: "⌃↩ never confirms or opens something, and the inspector's file list is one Tab stop [fix] [UI]"
type: bugfix
ticket: 136
created: '2026-12-19'
status: built
baseline_revision: '8b0152205875bd87da71969663d08db7906feb1a'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/ProjectRow.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/FileRow.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      In the design system's own code ⌃↩ still acts as ↩ in most components, against the rule in "MENU BAR & SHORTCUTS".
    evidence: |-
      Each of these takes `e.key === "Enter"` without a look at `ctrlKey`: in the kit ⌃↩ opens a project and pushes.
      Places below `_bmad-output/implementation-artifacts/design_system/`: `components/content/ProjectRow.jsx` (42, and the
      name field 58), `components/push/PushDialog.jsx` (201), `components/graph/CopyId.jsx` (23),
      `components/content/FileRow.jsx` (31), `components/settings/RemotesGroup.jsx` (52), `components/forms/Select.jsx` (63),
      `components/surfaces/SplitDivider.jsx` (34), `components/surfaces/ResizeEdge.jsx` (34), and in `ui_kits/desktop/`
      `dialogs.jsx` (54), `graph.jsx` (125), `chrome.jsx` (192), `search.jsx` (212, 218). `Menu.jsx` is right: an open menu
      runs its row on ⌃↩.
      The fix: `!e.ctrlKey` at each place. A project row opens its menu on the context-menu key and ⇧F10, as its card says;
      the comments in `dialogs.jsx` (31, 106) and the key list at the top of `ProjectRow.jsx` name these keys. Then the
      blocks and hashes in `_ds_bundle.js`, render checks for `ProjectRow` and `PushDialog`, and the sentence "This
      system's code does not follow all of it yet" in the sync entry of 2026-12-19 goes.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/content/ProjectRow.jsx:42
    severity: medium
    resolved: >-
      2026-12-19 — fixed (plan-14-136-closing-run, commit 0ce1125b): every listed place lets ⌃↩ pass, and a listener in
      `Button.jsx` stops the browser's own click on it; a project's row opens its menu on the two menu keys.
  - summary: >-
      In the design system's `FileRow` each row and its checkbox are Tab stops, while the app's file list is one.
    evidence: |-
      `FileRow.jsx` gives each row `tabIndex={0}` and draws a `Checkbox` that takes the focus. The card says so since
      2026-12-19. The fix: the kit's file list is one Tab stop with a current row, the box takes no focus, and the sentence
      in parentheses in `FileRow.prompt.md` ("Check column") goes.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/content/FileRow.jsx:29
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-136-closing-run, commit 0ce1125b): the kit's file list is one Tab stop, the current
      row, and the box takes no focus.
  - summary: >-
      The graph's cards read the keyboard's right-click with their own code instead of the shared `zsMenuKeys`.
    evidence: |-
      `_onContextMenu` tests for the context-menu key or F10 with ⇧ and looks at no other modifier. So ⌘⇧F10, ⌥⇧F10 and
      ⌃⇧F10 open a card's menu, but no menu elsewhere, and a later change of `zsMenuKeys` would miss the graph. The fix:
      hand the event to `_onContextMenu`, use `zsMenuKeys`, and add the modifiers to the test at
      `app/test/features/graph/graph_view_test.dart:736`, as `list_rail_item_test.dart:824` has them.
    location: >-
      app/lib/src/features/graph/graph_view.dart:348
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-136-closing-run, commit 0ce1125b): the cards use `zsMenuKeys`; F10 opens the menu with
      ⇧ alone, the context-menu key without ⌘, ⌥ or ⌃.
  - summary: >-
      A held context-menu key or ⇧F10 opens the menu of a bookmark row, a chip or an absent parent's id again after Esc.
    evidence: |-
      Both places put `zsMenuKeys` into `shortcuts`, and a `SingleActivator` takes repeats by default. The test for a
      parent that is a link failed for this reason before its fix. The fix is the one of `_ParentLinkId`: no repeats, with
      a test. ⌃↩ is not affected, because `AppDelegate.swift` drops its repeats.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart (`_MenuTabStop`); app/lib/src/features/bookmarks/bookmark_row_tile.dart
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-136-closing-run, commit 0ce1125b): a held menu key no longer brings the menu back on a
      bookmark row, a chip or an absent parent's id.
  - summary: >-
      VoiceOver gets no "Show menu" action on a parent's id that is a link; an absent parent's id, the file rows and the
      cards have it.
    evidence: |-
      `_ParentLinkId` passes only its name and "button" to VoiceOver, `_MenuTabStop` beside it adds
      `CustomSemanticsAction(label: cardShowMenu)`. Both commands of the menu are within reach in another way: a press
      selects the parent, and its id in the peek copies. The fix: the same action on the link, with a test.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart (`_ParentLinkId`)
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-136-closing-run, commit 0ce1125b): the link has VoiceOver's "Show menu"; `ZsControlCore`
      hands custom actions on.
---

<intent-contract>

## Intent

**Traces:** R5, R6

**Problem:** On the Mac ⌃↩ opens the context menu (from macOS 15). In Zanshin it confirms a dialog that deletes, opens a
project and closes the gap legend. Tab also stops at each checkbox in the inspector's file list, where ↩ acts on another
row than the checkbox's own.

**Approach:** The key handlers leave ⌃↩ unhandled, so AppKit turns it into the context-menu key. The rows of the Projects
window and a parent's id get that key and ⇧F10. The checkboxes in the file list lose the keyboard focus. The design
system states and shows the same rules.

## Boundaries & Constraints

**Always:**
- ↩ without a modifier works as today in all these places, and so does ⌘↩ in a destructive dialog.
- A click and VoiceOver's press on a checkbox, and Space on the current row, pick or unpick it.
- ⌃↩ in a text field opens the field's menu.
- A handler that must not act on ⌃↩ returns "ignored". A handled ⌃↩ never reaches AppKit, so no menu would open.

**Never:**
- ⌃↩ in an open menu stays as it is: it runs the highlighted row. Diff lines get no key.
- The checkboxes in the diff, "select all" in the header and the file masks' checkbox stay Tab stops.
- No change to 14.137 (the warning in "Move to…" and in the bookmark dialog).
- Only `ConfirmDialog` and the kit's `inspector.jsx` change in the design's code, no other component.
- No new package, setting or dependency. No edit in the app's runner (`app/macos`).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, 02 | Destructive dialog | ⌃↩, then ⌃⌘↩, then ⌘↩ | Confirms only on the last; the first two neither confirm nor cancel | — |
| BUG-03 | Project row, group row, focused ••• | Context-menu key; ⇧F10 | The row's menu opens below the row, and the row is selected; Esc gives the focus back | A held key opens it once: after Esc a repeat opens nothing |
| BUG-03, 04 | The same three | ⌃↩ | Left unhandled; no menu, no project opens, no group toggles | — |
| BUG-05 | Chip focused, legend open | ⌃↩, then ↩ | Stays open and unhandled, then closes | Legend closed: ⌃↩ does not open it |
| BUG-06 | A file row or a folder row is current, the list has the focus | Tab; Shift-Tab | The focus is outside the list, on the next control; one Shift-Tab is back on the list | — |
| BUG-07 | A parent's id has the focus | Context-menu key; ⇧F10; ⌃↩ | The first two open its menu and close the peek; ⌃↩ is left unhandled and selects no parent | — |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- `_confirmKey` (l. 348-370) takes ⌘ or ⌃. It must go on
  only while ⌘ is held and ⌃ is not. `ZsDefaultButtonScope` around it already passes on ↩ with any of the two.
- `packages/zanshin_ui/lib/src/controls/zs_menu_anchor.dart`, exported in `packages/zanshin_ui/lib/zanshin_ui.dart` (l. 31)
  -- the place for the shared list of keys. `ZsMenuController.open()` without a position opens the menu below the anchor.
- `_menuKeys` -- the same two `SingleActivator`s in `app/lib/src/features/graph/graph_inspector.dart` (l. 5062; used at
  5086 and 5666) and `app/lib/src/features/bookmarks/bookmark_row_tile.dart` (l. 295; used at 314), and as the end of
  `_textMenuKeys` in `packages/zanshin_ui/lib/src/controls/zs_text_field.dart` (l. 272). `_onContextMenu` in
  `graph_view.dart` takes more and stays.
- `app/lib/src/features/projects/projects_tree.dart` -- `_enterKey` (l. 762), `_keys` (l. 693), `_RowCore` (l. 1508): its
  `Focus` surrounds the row and its •••, knows `item`, and lies inside the menu's anchor, so an open menu's keys do not
  come there. `_focusedRow` ignores a focused •••, so the menu keys must be read before it. `_menuFor(item.id)` is the
  menu, `_host.select` the selection. `_morePressed` and `_secondaryTap` stay. Class doc: "Keys" (l. 45) and the row menu.
- `app/lib/src/features/graph/graph_gap_legend.dart` -- `onKey` (l. 155). Pattern with its comment: `rowActivateKey` in
  `bookmark_row_tile.dart` (l. 372).
- `app/lib/src/features/graph/inspector_check_gutter.dart` -- the box of file and folder rows and of nothing else. No other
  part of these rows takes the focus.
- `app/lib/src/features/graph/graph_inspector.dart` -- `_ParentLinkMenu` (l. 4488) builds `_ParentLinkId` (l. 4552), whose
  `ZsControlCore` takes `shortcuts` and `actions` as `_MenuTabStop` (l. 5070) shows.
- Tests: `packages/zanshin_ui/test/controls/zs_confirm_dialog_test.dart`; `app/test/features/projects/projects_window_test.dart`
  (group "keys", `_Rig.focused`, `rig.row`, `projects-row-<i>-more`); `app/test/features/graph/graph_view_controls_test.dart`
  (group "the gap legend"); `app/test/features/graph/graph_inspector_test.dart` (parents' group l. 1443, menu group with
  `press` and `escape` l. 9640-9780, helpers `_tabTo` and `_menuFromKeyboardAndVoiceOver` at the end).
- Design system, below `_bmad-output/implementation-artifacts/design_system/`: `components/controls/ConfirmDialog.jsx`
  (l. 25-31), `ui_kits/desktop/inspector.jsx` (l. 41), their blocks in `_ds_bundle.js` (code near l. 6268 and 13530) and both
  `sourceHashes` in its first line (first 12 hex digits of `shasum -a 256`); `readme.md` "MENU BAR & SHORTCUTS"
  ("Checked against the system's.", l. 378) and the sync list (last entry l. 184); `components/content/ProjectRow.prompt.md`
  (l. 22-23); `components/content/FileRow.prompt.md` (l. 13 and 18). How to change the bundle: section E of
  `.claude/skills/design-artifacts/SKILL.md`.

## Tasks & Acceptance

**Execution:** (tests first; each new test is seen failing on the old code)
- [x] `packages/zanshin_ui/test/controls/zs_confirm_dialog_test.dart` -- BUG-01, BUG-02 as in the matrix.
- [x] `app/test/features/projects/projects_window_test.dart` -- BUG-03, BUG-04 for a project's row, a group's row and a
  focused •••, the held key included.
- [x] `app/test/features/graph/graph_view_controls_test.dart` -- BUG-05 as in the matrix.
- [x] `app/test/features/graph/graph_inspector_test.dart` -- BUG-06 in the flat list and in the tree, BUG-07; the test "the
  context-menu key opens the current row's menu while a row's checkbox has the keyboard" goes, because Tab can no longer
  bring up that state. A click and VoiceOver's press on a box: the existing tests stay green.
- [x] `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- only ⌘↩ without ⌃ confirms.
- [x] `packages/zanshin_ui/lib/src/controls/zs_menu_anchor.dart`, `zs_text_field.dart`, `lib/zanshin_ui.dart`,
  `app/lib/src/features/bookmarks/bookmark_row_tile.dart` -- one list of the two menu keys, used everywhere.
- [x] `app/lib/src/features/projects/projects_tree.dart` -- the menu keys on a row and on its •••; ↩ with ⌃ passes on; docs.
- [x] `app/lib/src/features/graph/graph_gap_legend.dart` -- the keys pass on while ⌃ is held.
- [x] `app/lib/src/features/graph/inspector_check_gutter.dart` -- the box takes no keyboard focus.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- a parent's id opens its menu from the menu keys; docs.
- [x] Design system: the files in the Code Map -- BUG-08, BUG-09, BUG-12, the file list's card, and one sync entry.

**Acceptance Criteria:**
- BUG-08: The design system's `ConfirmDialog` and the kit's `inspector.jsx` shall take ⌘↩ and not ⌃↩.
- BUG-09: The design rules' section "MENU BAR & SHORTCUTS" shall say that ⌃↩ opens the menu of what has the focus, else does
  nothing, and never acts as ↩ or ⌘↩.
- BUG-12: The card `ProjectRow.prompt.md` shall name the keys of BUG-03.
- BUG-10: New tests shall fail without the fix and pass with it, for BUG-01 and BUG-03 to BUG-07.
- BUG-11: IF a reproduction passes on today's code, THEN the proof shall stand under `## Auto Run Result`.

## Implementation Notes

Changed beyond the Code Map:

- `app/test/widgetbook/catalogue_smoke_test.dart`: its two Tab walks listed the four checkboxes of the file list. These
  stops are gone from the expected order.
- `app/lib/src/features/graph/inspector_file_row.dart`, `inspector_cut_tooltip.dart`: two comments spoke of the checkbox's
  focus. Comments only.
- `.claude/skills/design-artifacts/render_check.js`: two new checks, for the keys of `ConfirmDialog` and for ⌃↩ in the kit's
  describe form, because section E asks for a check of each changed behaviour.

Left as it is: `FileRow.jsx` in the design system still builds a checkbox that takes the focus, and each row is a Tab stop.
The plan allows no change to that component, so only the card `FileRow.prompt.md` states the rule. Since the review the card
also says how this component differs.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass

- verdicts: 41 findings — high 0, medium 9, low 26, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (intent-alignment) No test covers the whole way of a real ⌃↩, from AppKit to the open menu — true, and the ticket says so itself: the run cannot try it, "the tests are the reproduction". The graph, the file list and the bookmark rows have used the same way since 14.113. It stands under "For Ralph" below.
  - `[false]` `[reject]` (intent-alignment) No test goes through the Delete group dialog that the reproduction names — `projects_window.dart` shows that dialog with `ZsConfirmDialog`, and `_confirmKey` there is the only code that confirms on a modified ↩. The test covers that code.
  - `[low]` `[patch]` (intent-alignment) The kit's `inspector.jsx` has a second ↩ handler, on the title, that takes ⌃↩ — it opened the describe form. Fixed with `!e.ctrlKey`, in the bundle too, with a render check.
  - `[medium]` `[defer]` (intent-alignment) The general rule in `readme.md` stands against the handlers of other design components — BUG-08 names two files only, and the handlers are older than this change. The sync entry now says which code does not follow yet; the rest is deferred.
  - `[false]` `[reject]` (intent-alignment) The general claim for the app rests on inspection — no defect named: the reviewer's own search found no further place where ⌃↩ confirms or opens something.
  - `[false]` `[reject]` (intent-alignment) The checkbox in the hidden-files hint below the list still takes the focus — it lies outside the list's `Focus`, so no key there acts on another row. The ticket speaks of the boxes of file and folder rows, and the contract keeps this one as a Tab stop.
  - `[false]` `[reject]` (intent-alignment) Parts of the change go beyond the criteria (⌃Space, the selection, the held key, the shared list) — no bad outcome named. BUG-03 asks for the same menu as a right-click, which selects the row, and the ticket asks for the reuse.
  - `[low]` `[patch]` (blind-hunter) A held key opens the menu of a parent's id again after Esc — seen in a test. Its shortcuts take no repeats now. The absent parent, the chips and the bookmark rows did so before this change: deferred.
  - `[medium]` `[patch]` (blind-hunter) The Projects row menu can open for a row that is scrolled out of view — seen in a test. The row now scrolls into view first, as in the file list.
  - `[low]` `[patch]` (blind-hunter) The sync entry says "on ⌘↩ alone", but ⌥⌘↩ and ⇧⌘↩ confirm too — the sentence is corrected ("on ⌘↩, not on ⌃↩"). The other modifiers behave as before this change.
  - `[low]` `[reject]` (blind-hunter) ⌃⌘↩ in the graph search acts as ⌘↩ — older code, and the rule is about ⌃↩. Nobody presses this chord by habit, the result is a new change that Undo takes back, and the fix would be one more branch.
  - `[low]` `[patch]` (blind-hunter) The kit's `inspector.jsx` opens the describe form on ⌃↩ — as above.
  - `[medium]` `[defer]` (blind-hunter) The design system states a rule that its own components break — as above: said in the sync entry, the code deferred.
  - `[low]` `[patch]` (blind-hunter) The card `FileRow.prompt.md` contradicts `FileRow.jsx` — the card now says what the app does and what this system's component does. The component itself is deferred.
  - `[false]` `[reject]` (blind-hunter) The parent peek comes back after Esc closed the menu — that is the written rule: the peek opens when the link takes the focus, and it stays closed only "until the pointer and focus have left". The focus left for the menu and came back.
  - `[low]` `[patch]` (blind-hunter) The design system does not mention the new keys of a parent's id — added to `ChangeId.prompt.md`, `PeekCard.prompt.md` and the sync entry.
  - `[low]` `[defer]` (blind-hunter) VoiceOver gets no "Show menu" on a parent that is a link — true before this change too. Both commands are within reach: a press selects the parent, and the peek's id copies.
  - `[low]` `[patch]` (blind-hunter) The doc of `InspectorCheck` is wrong for the file list — corrected.
  - `[low]` `[patch]` (blind-hunter) No test shows that a box cannot take the focus at all, and none presses ⌃Space on the gap legend — both tests extended and seen failing with the protection taken out.
  - `[low]` `[patch]` (project-rules) Two rewritten doc paragraphs in `projects_tree.dart` still name stories and a decision — the three references are gone.
  - `[low]` `[patch]` (project-rules) The card `FileRow.prompt.md` states a rule that the design's component breaks, and nothing says so — said in the card and in the sync entry.
  - `[low]` `[patch]` (project-rules) ⌃Space on the gap legend changed without a test — the test now presses both keys.
  - `[medium]` `[patch]` (edge-case-hunter) The menu key on a Projects row that was scrolled away — as above, the row scrolls into view first.
  - `[low]` `[patch]` (edge-case-hunter) A held key opens the menu of a parent's id again after Esc — as above.
  - `[false]` `[reject]` (edge-case-hunter) In `ConfirmDialog.jsx` the browser may click the focused button on ⌃↩, because the key is no longer stopped — tried with real keys in Chromium: a focused button clicks on ↩ and not on ⌃↩, and in the dialog ⌃↩ ran neither button.
  - `[low]` `[patch]` (edge-case-hunter) The doc of `InspectorCheck` is wrong for the file list — corrected.
  - `[low]` `[defer]` (edge-case-hunter) `_onContextMenu` in `graph_view.dart` does not use `zsMenuKeys` — older code that the plan leaves; ⇧F10 with a further modifier opens a card's menu and no other. Deferred.
  - `[medium]` `[defer]` (edge-case-hunter) `PushDialog.jsx`, `ProjectRow.jsx` and the kit's `dialogs.jsx` still act on ⌃↩ — as above.
  - `[low]` `[patch]` (edge-case-hunter) `FileRow.jsx` contradicts its card — as above: the card says it, the component is deferred.
  - `[medium]` `[defer]` (design-and-wording) The design system's own code still treats ⌃↩ as ↩ — as above; the deferred item lists every place.
  - `[low]` `[patch]` (design-and-wording) `FileRow.prompt.md` states something that `FileRow.jsx` disproves — as above.
  - `[low]` `[patch]` (design-and-wording) Two comments still say that the hidden box keeps the focus — the one in `inspector_check.dart` is corrected. The one in `content.css` stays: there the box does keep it.
  - `[low]` `[patch]` (design-and-wording) "WINDOWS" names only two ways to open the Projects row menu — the two keys are added. The comments in `dialogs.jsx` and `ProjectRow.jsx` go with the deferred code.
  - `[low]` `[patch]` (design-and-wording) No design document names the new keys on a parent's id — as above.
  - `[medium]` `[patch]` (design-and-wording) In the Projects window the key can open the menu of a row out of view — as above.
  - `[low]` `[defer]` (verification-gap) The graph's card menu keeps its own, looser copy of the keyboard's right-click — as above.
  - `[medium]` `[defer]` (verification-gap) In the design's own code ⌃↩ still opens a project and pushes — as above.
  - `[medium]` `[patch]` (verification-gap) Projects tree, a row scrolled out of view — as above.
  - `[low]` `[patch]` (verification-gap) Parent's id, a held key — as above.
  - `[low]` `[patch]` (verification-gap) The `FileRow` card against its component — as above.
  - `[low]` `[patch]` (verification-gap) The doc comment of `InspectorCheck` — corrected.

## Design Notes

- **One list of keys.** The two menu keys already stand twice in the app and a third time in the text fields; the Projects
  rows would be the next copy. They become one public constant beside `ZsMenuAnchor`, `zsMenuKeys`. ⌃↩ is not in it:
  outside text fields AppKit sends it as the context-menu key.
- **`ExcludeFocus` around the box, not only "no Tab stop".** A box with the focus would hand ↩, V, ⌘C and the arrows to the
  list, which acts on its current row. So the box must not take the focus at all. Click, press and label stay.
- **The menu opens from the row's key handler, not from a shortcut on the row's control.** The handler surrounds the row and
  its •••, so one place serves both, and the menu always hangs below the row, as BUG-03 says. The ••• itself still opens
  it below the button.
- **Space with ⌃ on the gap legend passes on too,** as in the bookmark rows, which this handler then equals.

## Verification

**Commands:**
- `flutter test` in `packages/zanshin_ui` -- expected: all pass, `ds_bundle_test.dart` included.
- `cargo make test-app test/features/projects`, `test/features/graph`, `test/features/bookmarks`,
  `test/macos/runner_chrome_assets_test.dart`, `test/widgetbook` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no issue.
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: no change.
- `bundle_check.js` and the render checks of section E -- expected: `differing 0, stale hashes 0`, `0 failed`.

**Manual checks (if no CLI):**
- The catalogue's Projects tree in light and dark: the context-menu key on a project's row and on its ••• opens the row's
  menu below the row. The confirm dialog, the inspector's file list and the gap legend look as before.

**Outcome (implementation, 2026-12-19):**
- `flutter test` in `packages/zanshin_ui`: 689 passed. `ds_bundle_test.dart` alone: passed.
- `cargo make test-app` with the five paths above: 3472 passed, 2 failed. Both were the Tab walks in
  `catalogue_smoke_test.dart`, which still expected the checkboxes. After the correction `test/widgetbook` and
  `test/macos/runner_chrome_assets_test.dart` passed (704). Only comments changed in the code after the first run.
- In addition `test/features/shell`, `home`, `settings`, `sync`, `window`, `test/architecture`, `test/conformance`: 1640
  passed.
- Both analyzers: 0 findings. `dart format`: 16 files, 0 changed.
- `bundle_check.js`: 78 blocks, differing 0, stale hashes 0. Render checks: 452 passed, 0 failed.
- Not done: a real ⌃↩ on the Mac. The tests show that the key is left unhandled, not that AppKit then sends the
  context-menu key.

**Outcome (run itself, 2026-12-19, before the review):**
- `flutter test` in `packages/zanshin_ui`: 689 passed. `cargo make test-app` with the five paths above: 3474 passed. Both
  analyzers: 0 findings. `dart format`: 16 files, 0 changed.
- Design system in a browser: with the focus on the red button of `ConfirmDialog`, ⌃↩ neither confirms nor cancels.
- Catalogue, in light and dark, pictures of `projects/projects-window/tree`, `controls/confirmdialog/state-matrix`,
  `graph/inspector/wide`, `graph/inspector/tree` and `graph/floating-shell/controls`: as before.
- Catalogue, keys in `projects/projects-window/tree`, in light and dark: the context-menu key on a project's row opens the
  row's menu 4 below the row, flush left. In light also on its focused •••, with the same place; Esc closes it. ⌃↩ opens no
  project and no menu. The context-menu key went in through the VM service, because Marionette does not know it.
- Not in the catalogue: the menu of a parent that is a link (BUG-07), because the parent shown there is not in the graph.

**Outcome (after the review fixes, 2026-12-19):**
- `flutter test` in `packages/zanshin_ui`: 689 passed. `cargo make test-app` with the five paths above: 3475 passed, 0
  failed. Both analyzers: 0 findings. `dart format`: 17 files, 0 changed.
- `bundle_check.js`: 78 blocks, differing 0, stale hashes 0. Render checks: 453 passed, 0 failed.
- The kit in a browser: on the inspector's title ⌃↩ opens no form, and ↩ opens it.
- Catalogue, dark, `projects/projects-window/tree` after a hot reload: the context-menu key on the last row opens its menu
  below it. The scrolled-away row is covered by the test only, because the catalogue's tree does not scroll.

**Witnesses (the new tests on the old code):**
- BUG-01, 02: `zs_confirm_dialog_test.dart` -- ⌃↩ confirmed (`['confirm']` instead of nothing).
- BUG-03: `projects_window_test.dart` -- no menu opened on a project's row, a group's row and a focused •••.
- BUG-04: `projects_window_test.dart` -- ⌃↩ opened the project and toggled the group.
- BUG-05: `graph_view_controls_test.dart` -- ⌃↩ closed the legend.
- BUG-06: `graph_inspector_test.dart` -- after Tab the focus was still in the list, for a flat file row, a file row and a
  folder row in the tree.
- BUG-07: `graph_inspector_test.dart` -- neither the context-menu key nor ⇧F10 opened the menu of a parent's id.
- BUG-08: the two new render checks fail on the design files of the baseline (450 passed, 2 failed).

**Witnesses of the review fixes (seen failing before the fix):**
- `projects_window_test.dart`, "the context-menu key brings a row that was scrolled away back and opens its menu there":
  no `projects-menu` found, one expected.
- `graph_inspector_test.dart`, "… on the link opens its menu below it and closes the peek, a held key once …", for both
  keys: "Copy change ID" found after the repeat, none expected.
- Two tests got more to prove, and each was seen failing with the protection taken out: "the … file list is one Tab stop
  …" lists the focus nodes of the boxes, none expected; "⌃↩ and ⌃Space are left unhandled …" finds the legend closed.
- Not seen failing: the render check "⌃↩ on the title opens no form". The check in the browser above shows that the same key
  press without ⌃ opens the form.

## Auto Run Result

Status: built

⌃↩ no longer confirms a dialog that deletes, opens a project, toggles a group or closes the gap legend. The handlers leave it
alone, and AppKit turns it into the context-menu key. A row of the Projects window, its ••• and a parent's id in the inspector
open their menu on that key and on ⇧F10. The checkboxes in the inspector's file list take no focus: the list is one Tab stop.

**Files changed**
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart`: ⌘↩ confirms only while ⌃ is not held.
- `packages/zanshin_ui/lib/src/controls/zs_menu_anchor.dart`, `zs_text_field.dart`, `lib/zanshin_ui.dart`,
  `app/lib/src/features/bookmarks/bookmark_row_tile.dart`: one shared list of the two menu keys, `zsMenuKeys`.
- `app/lib/src/features/projects/projects_tree.dart`: the menu keys on a row and its •••, which scroll the row into view and
  open its menu below it; ↩ with ⌃ passes on.
- `app/lib/src/features/graph/graph_gap_legend.dart`: the legend's keys pass on while ⌃ is held.
- `app/lib/src/features/graph/graph_inspector.dart`: a parent's id opens its menu from the keyboard, a held key once.
- `app/lib/src/features/graph/inspector_check_gutter.dart`: the box takes no focus. `inspector_check.dart`,
  `inspector_file_row.dart`, `inspector_cut_tooltip.dart`: comments only.
- Tests: `zs_confirm_dialog_test.dart`, `projects_window_test.dart`, `graph_view_controls_test.dart`,
  `graph_inspector_test.dart`, `catalogue_smoke_test.dart`.
- Design system: `ConfirmDialog.jsx`, the kit's `inspector.jsx`, `_ds_bundle.js`, `readme.md`, the cards of `ProjectRow`,
  `FileRow`, `ChangeId` and `PeekCard`. `.claude/skills/design-artifacts/render_check.js`: three new checks.

**Review**
- Six reviewers, 41 findings. Patched entries: 1 medium (the menu of a row out of view) and 9 low: the held key on a parent's
  id, the second ↩ handler in the kit's `inspector.jsx`, one sentence of the sync entry, the card of `FileRow`, the cards for a
  parent's id, "WINDOWS" on the row menu, the doc of `InspectorCheck`, three story references, two tests.
- Deferred: 5 entries (1 medium, 4 low), in the frontmatter.
- Rejected, with the reasons in the triage log: no test of a real ⌃↩ (the ticket rules it out); no test through the Delete
  group dialog (the same code); the general claim for the app rests on inspection (no defect named); the checkbox in the
  hidden-files hint (outside the list); parts beyond the criteria (no bad outcome); ⌃⌘↩ in the graph search (older code, not
  ⌃↩); the peek that comes back after the menu (the written rule); a browser click on ⌃↩ in the design's dialog (tried, does
  not happen).
- Follow-up review: not recommended. No high and one medium finding were patched.

**Checks:** all passed, see `## Verification`.

**Use cases in the catalogue**
- `projects/projects-window/tree`: click a project, then press ⇧F10 or the context-menu key; the menu opens below the row. Tab
  goes to the •••, and the same keys open the same menu. On macOS 15 or later ⌃↩ does it too.
- `controls/confirmdialog/state-matrix`, `graph/inspector/wide`, `graph/inspector/tree`, `graph/floating-shell/controls`: look
  as before. In the inspector, Tab from the file list goes to the next control, past the checkboxes.

**For Ralph: only the whole app shows this**
- ⌃↩ on a project in the Projects window opens its menu, and no project opens.
- ⌃↩ in the dialog for deleting a group deletes nothing; ⌘↩ deletes.
- ⌃↩ on a parent's id in the inspector opens its menu. The parent must be in the graph: the catalogue has no such parent.

**Residual risk:** no test shows that AppKit sends the context-menu key after a ⌃↩ that the app left alone. The graph, the file
list and the bookmark rows have relied on it since 14.113.

**BUG-11, reproductions that pass on the code of the baseline.** Two of the new tests passed before the fix:

- `projects_window_test.dart`, "a focused •••: ⌃↩ is left unhandled, for AppKit to turn into its context-menu key".
- `graph_inspector_test.dart`, "⌃↩ on the link is left unhandled and selects no parent".

Both controls are a `ZsControlCore`, which already passes on ↩ and Space with ⌘, ⌃ or ⌥. What was missing there is the menu
on the context-menu key (BUG-03, BUG-07), and those tests failed before the fix. The two tests stay to guard the behaviour.
