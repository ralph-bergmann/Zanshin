---
title: "Story 14.136 closing run: the design system's code follows the rule of ⌃↩, its file list is one Tab stop, and every row menu opens from the keyboard the same way"
type: bugfix
ticket: ''
created: '2026-12-19'
status: built
baseline_revision: '5246f057e1aba36c23e07bd8985c8a6d960cf2b8'
route: full
route_source: auto
risk: low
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
  - .claude/skills/design-artifacts/SKILL.md
  - _bmad-output/implementation-artifacts/design_system/components/content/ProjectRow.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/FileRow.prompt.md
warnings: [multiple-goals, oversized]
deferred:
  - summary: >-
      In the design system's Projects tree every row's ••• is a Tab stop, also while it is invisible. The card and the header comment of `ProjectRow` say that the tree is one Tab stop and that Tab reaches the ••• from its row.
    evidence: |-
      In the UI kit's Projects window (2026-12-19) Tab reaches 15 elements in `.zk-tree`: the selected row and 14 `.zs-proj-more` buttons, which have opacity 0 until the pointer or the focus is on their row. Not caused by this run: the button never had a `tabIndex`.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/content/ProjectRow.jsx (`moreButton`)
    severity: low
    resolved: >-
      2026-12-19 — handed on: note on ticket 14.140.
  - summary: >-
      Section E of the skill `design-artifacts` does not name the new render checks, and its count is old.
    evidence: |-
      `.claude/skills/design-artifacts/SKILL.md`, section E, the paragraph on `render_check.js`. After "in a `Dialog` on their own" add ", what ⌃↩ passes, the menu keys of `ProjectRow` and the keys of `FileRow`". After "the operations" add ", the keys of the inspector's file list, the row menu of the Projects window". "N was 448 on 2026-12-17" becomes "N was 537 on 2026-12-19". The file instructs agents, so this run does not edit it.
    location: >-
      .claude/skills/design-artifacts/SKILL.md:63
    severity: low
    resolved: >-
      2026-12-19 — fixed: section E names the new checks and the new count (Ralph, 2026-12-19).
  - summary: >-
      The design system's UI kit still draws a parent in the inspector the old way: an id that copies itself and a jump button, without a peek and without a menu.
    evidence: |-
      `inspector.jsx` renders a `CopyId` and a `.zk-ins-jump` button for each parent. Since sync #37 (2026-11-27) `ChangeId.prompt.md` and `PeekCard.prompt.md` describe one link with a peek and a menu, as the app has it. Not caused by this run. The fix: `ChangeId link` with `PeekCard` and the menu "Copy change ID" and "Select parent" in the kit, its keys (↩, the context-menu key, ⇧F10), and `.zk-ins-jump` in `kit.css` goes.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/inspector.jsx:295
    severity: low
    resolved: >-
      2026-12-19 — handed on: note on ticket 14.140.
---

<intent-contract>

## Intent

**Problem:** Five items that Story 14.136 deferred. In the design system's own code ⌃↩ still acts as ↩, a project row has no key for its menu, and each file row and its checkbox are Tab stops. In the app, the graph's cards read the keyboard's right-click with code of their own, a held key opens three menus again after Esc, and VoiceOver gets no "Show menu" on a parent's id that is a link.

**Approach:** The design system's code follows the rules that its cards already state. The app uses `zsMenuKeys` in the graph too, opens a menu only on the first press of a held key, and gives the parent link the action that its neighbours have.

## Boundaries & Constraints

**Always:**
- ↩ and Space without ⌃ work as today in every handler that changes.
- A click on a checkbox in a file row picks or unpicks it, and its label stays for VoiceOver.
- Each change of a `.jsx` file also changes its block and its hash in `_ds_bundle.js`.

**Never:**
- No change to `Menu.jsx`: an open menu runs its row on ⌃↩. No change to `ConfirmDialog.jsx` and `RevsetDialog.jsx`, which are right.
- No change to `zsMenuKeys` itself: the text fields, the file list and the Projects tree take its repeats on purpose.
- No edit in `app/macos`, no publishing of the design system, no edit of an epic or ticket file, no edit of Story 14.136's plan.
- In the design system's file list: no keys beyond ↑ ↓ ↩ Space. ← → V ⌘C stay with the app's list.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | Design system, each handler of item 1 | ⌃↩, then ↩ | Nothing and the key is not taken, then as today | — |
| 1b | Design system, project or group row, or its ••• | Context-menu key; ⇧F10 | `onMore` runs once with the row as `currentTarget`; in the kit the menu opens below the row, at its left edge, and Esc gives the focus back | A repeat runs nothing; ⌘⇧F10, ⌥⇧F10 and ⌃⇧F10 run nothing |
| 2a | The kit's file list, flat or tree | Tab through it | One Tab stop: the current row. No box is one | The shown file lies in a closed folder: the deepest shown folder above it is current |
| 2b | A file row or a folder row is current | ↓ or ↑; ↩; Space | The next row is current and has the focus, and a file shows its diff; ↩ opens or closes a folder; Space picks or unpicks the row's files | At the first or last row the focus stays; Space on a row without a box does nothing |
| 3 | A card has the keyboard focus | ⌘⇧F10; ⌥⇧F10; ⌃⇧F10 | No menu. The context-menu key and ⇧F10 open it as today | — |
| 4 | Bookmark row, chip, absent parent's id | Context-menu key or ⇧F10 held, Esc, a repeat | The menu stays closed | — |
| 5 | A parent's id that is a link | VoiceOver's "Show menu" | Its menu opens: Copy change ID, Select parent | — |

</intent-contract>

## Code Map

**Design system**, below `_bmad-output/implementation-artifacts/design_system/`:

- Handlers that need `!e.ctrlKey`, with the line of each: `components/content/ProjectRow.jsx` 42 and 58, `components/content/FileRow.jsx` 31, `components/push/PushDialog.jsx` 201, `components/graph/CopyId.jsx` 23, `components/settings/RemotesGroup.jsx` 52, `components/forms/Select.jsx` 63, `components/surfaces/SplitDivider.jsx` 34, `components/surfaces/ResizeEdge.jsx` 34, `ui_kits/desktop/dialogs.jsx` 54, `graph.jsx` 125, `chrome.jsx` 192, `search.jsx` 212 and 218. Where one condition covers ↩ and Space (or the arrows of `Select`), put `!e.ctrlKey` in front of the whole condition: the app's handlers pass ⌃Space on as well. In `ProjectRow.jsx` 58 only ↩ changes, Esc does not.
- `ProjectRow.jsx`, `zsTreeKeys` (l. 27-43): returns early when the target is not the row, so the menu keys must come before that line, to serve the ••• too. React's `currentTarget` is the row in both cases. `onMore` must be handed in at both call sites. Key list in the header comment: l. 20-26. Type of `onMore`: `ProjectRow.d.ts`.
- `ui_kits/desktop/dialogs.jsx`: `openMenu(e, node, below)` (l. 107-111) places the menu at `r.right - 220` below a •••. For a key the place is the row's left edge. `menu` state l. 39, `<Menu … onClose>` l. 194. Comments l. 31 and l. 106.
- `components/content/FileRow.jsx`: row `tabIndex={0}` (l. 29), keys (l. 31), `Checkbox` (l. 32), which spreads its rest props on the `<button>`. Pattern to follow: `ProjectRow`'s `tabIndex` ("default: 0 when selected, else −1") and `onSelect` ("keyboard focus moved here"). All rows of a list are siblings.
- `ui_kits/desktop/inspector.jsx`: state `focus` (l. 157-158), `view`, `closed`, `rows`, `toggleDir` (l. 170-172), `openMenu` (l. 181-192), the list (l. 332-346). A folder row has no `selected` today.
- `FileRow.prompt.md` l. 13 (the sentence in parentheses) and l. 18 (the keys of the app's list). `readme.md` l. 185: the sync entry of 2026-12-19.
- Bundle and checks: section E of `.claude/skills/design-artifacts/SKILL.md` (`bundle_check.js`, `bundle_receive.ts`, `render_check.js`). In `render_check.js`: helpers `key`, `is`, `step`, `draw`; the step "ConfirmDialog's keys" (l. 429) is the pattern for a component's keys, the step "inspector" (l. 604) for the kit. `key` dispatches events without `cancelable`.

**App:**

- `packages/zanshin_ui/lib/src/controls/zs_menu_anchor.dart` 18: `zsMenuKeys`. Read only.
- `app/lib/src/features/graph/graph_view.dart`: `onKey` (l. 303) calls `_onContextMenu(key)`, defined at l. 346-363. `onKey` has already returned for everything but a key-down.
- `app/lib/src/features/graph/graph_inspector.dart`: `_ParentLinkId` (l. 4554) has the shortcuts without repeats and the comment that says why; `_MenuTabStop` (l. 5080) has them with repeats. `_MenuTabStop` serves the chips and an absent parent's id.
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart`, `_CoreSemantics` (l. 651-682): hands on the properties of `semantics` one by one and leaves out `customSemanticsActions`. `onIncrease` is the pattern for a disabled control.
- `app/lib/src/features/bookmarks/bookmark_row_tile.dart`, `_RowTileController.key` (l. 304): a key handler, not `shortcuts`. Pattern: `projects_tree.dart` l. 699-707, which opens on a key-down only and still answers `handled` for a repeat.
- Tests: `app/test/features/graph/graph_view_test.dart` 736; `app/test/features/bookmarks/list_rail_item_test.dart` 787; `app/test/features/graph/graph_inspector_test.dart`: `_menuFromKeyboardAndVoiceOver` (l. 11363; used for an absent parent and the chips), `_showMenuByVoiceOver` (l. 11397), the held key on a parent link (l. 1840).

## Tasks & Acceptance

**Execution:** (tests and render checks first; each is seen failing on the old code)
- [x] `app/test/features/graph/graph_view_test.dart` -- item 3: the three combinations open no menu.
- [x] `app/test/features/bookmarks/list_rail_item_test.dart` -- item 4: a held key on a bookmark row, for both keys.
- [x] `app/test/features/graph/graph_inspector_test.dart` -- item 4 in `_menuFromKeyboardAndVoiceOver`, for both keys; item 5 as a test of its own on the parent link.
- [x] `.claude/skills/design-artifacts/render_check.js` -- rows 1a for `ProjectRow`, its name field and `PushDialog`, 1b for the component and the kit's Projects window, 2a and 2b for the kit's inspector; the header comment names them.
- [x] `app/lib/src/features/graph/graph_view.dart` -- item 3: hand the event to `_onContextMenu`, use `zsMenuKeys`.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- item 4: one private function for the shortcuts without repeats, used by `_ParentLinkId` and `_MenuTabStop`, with the one comment; item 5: the action on the link.
- [x] `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` -- item 5: hand on `customSemanticsActions`.
- [x] `app/lib/src/features/bookmarks/bookmark_row_tile.dart` -- item 4.
- [x] The design system's `.jsx` files of item 1 -- `!e.ctrlKey`; `ProjectRow.jsx`, `ProjectRow.d.ts` and `dialogs.jsx` also the menu keys, the place of the menu, the focus after Esc and the comments.
- [x] `components/content/FileRow.jsx`, `FileRow.d.ts`, `ui_kits/desktop/inspector.jsx` -- item 2.
- [x] `_ds_bundle.js` -- blocks and hashes of every changed `.jsx`.
- [x] `components/content/FileRow.prompt.md` -- the sentence in parentheses goes; the box takes no focus here either; the card says which keys `FileRow` itself has.
- [x] `readme.md` -- the sync entry of 2026-12-19: the sentence "This system's code does not follow all of it yet: …" goes, and the list of changed files grows.

**Acceptance Criteria:**
- Item 1: No handler in the design system's `.jsx` files shall act on ⌃↩, except an open `Menu`.
- Item 2: The kit's file list shall have exactly one element that Tab reaches.
- Items 3 to 5: New tests shall fail without the fix and pass with it.

## Implementation Notes

- Two files beyond the task list: a test of its own for `ZsControlCore` (`packages/zanshin_ui/test/controls/zs_control_core_test.dart`), and `components/content/content.card.html`, whose clickable list needs `onSelect` so that ↑ ↓ take the marked row along.
- The render checks cover every handler of item 1, not only the three that the task names.
- In the kit's file list only the current row is marked, as in the app. While a folder is current, the shown file's row is not marked.
- From the review: a browser itself clicks a focused native `<button>` on ⌃↩, in the keypress, after every keydown handler. So `!e.ctrlKey` alone left the Push button pushing. One listener in `Button.jsx` stops that for every `<button>` on the page. It leaves the keydown alone, so the key is still not taken, as row 1a asks.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 53 findings — high 0, medium 4, low 41, false 7, maybe-false 1
- findings:
  - `[low]` `[patch]` (blind-hunter) Two lists of `FileRow` on the cards have no Tab stop any more. — True for the tree in `content.card.html` and the list in `density.card.html`. The tree has a `selected` row now, the other list gives its first row `tabIndex={0}`, and `FileRow.d.ts` says that a list without a selected row must do that.
  - `[low]` `[patch]` (blind-hunter) `zsFileKeys` takes ⌘↩, ⌥↩, ⇧Space and repeats, the app's list does not. — True: a held Space flipped the box again and again, which the old box did not do. Keys with a modifier pass now, and a held ↩ or Space acts once.
  - `[false]` `[reject]` (blind-hunter) Space is swallowed on a row without a box. — Row 2b asks that it does nothing there. In a browser a key that is passed on scrolls the list by a page, so taking it is what "nothing" needs.
  - `[low]` `[patch]` (blind-hunter) The current row is not exposed to VoiceOver. — True. The row has `aria-current` now, which fits a list item and a tree item. The missing `aria-level` is older and belongs to no item.
  - `[low]` `[patch]` (blind-hunter) A picked row of the menu in the kit's Projects window loses the focus. — True: the menu that had the focus goes, and nothing takes it. The focus goes back before the row runs, as in the app.
  - `[low]` `[reject]` (blind-hunter) Near the window's bottom the menu covers its own row. — True, but the limit is older and holds for a click on ••• as well. To open the menu above the row the kit would have to measure it first.
  - `[low]` `[reject]` (blind-hunter) The app handles a held menu key in three ways. — True. Item 4 names the way of `_ParentLinkId`, and the result is the same everywhere: no second menu. One way for all needs a second set of shortcuts that take the repeats and do nothing, for a key that somebody holds through Esc.
  - `[low]` `[patch]` (blind-hunter) The graph's tests cover only F10 with a modifier, not the context-menu key with one. — True. A fourth test sends ⌘ with the context-menu key. A held key on a card is not this run's change: `onKey` returned for everything but a key-down before it too.
  - `[low]` `[reject]` (blind-hunter) `ProjectRow` takes ⇧ with the context-menu key, the app does not. — True, but nobody presses these two together in the kit, and it would be one more condition.
  - `[medium]` `[patch]` (blind-hunter) The render checks cannot see that a browser clicks a focused button itself. — True, and so it does: with a real ⌃↩ in Chromium the focused Push button still pushed. One listener in `Button.jsx` stops it for every `<button>`.
  - `[low]` `[patch]` (blind-hunter) The empty `catch` in `FileRow`'s focus handler hides an error of `onSelect`. — True. The `try` is gone: the row's focus ring in `base.css` needs `:focus-visible` too.
  - `[low]` `[patch]` (blind-hunter) The sync entry leaves out what changes for code that uses the components. — True. It names the Tab stop, Space, the key event of `onMore` and the listener now.
  - `[low]` `[defer]` (blind-hunter) The kit's inspector still draws a parent without a menu. — True since sync #37, not caused by this run. The sentence that item 1 removes was about ⌃↩, `ProjectRow`'s menu and `FileRow`.
  - `[low]` `[patch]` (blind-hunter) `FileRow.prompt.md` says that the marked row is the one whose diff shows. — True for a file, not for a current folder. The card, rule 3 of "CONTROL STATES", the state model's card and the comment in `content.css` say "the current row" now.
  - `[low]` `[reject]` (blind-hunter) "Show menu" is declared in two ways in `graph_inspector.dart`. — True, but `_MenuTabStop` is Story 14.136's code and works. The action would move to another node of its child's semantics, which no item asks for.
  - `[false]` `[reject]` (blind-hunter) The VoiceOver test does not check that the peek closes. — `ZsMenuAnchor.onOpen` closes the peek, whatever opens the menu. The keyboard test on the same link covers it.
  - `[low]` `[reject]` (blind-hunter) The check of the file list depends on the kit's sample data. — True, as most checks of the kit do. Where the data changes, they are meant to say so.
  - `[low]` `[reject]` (blind-hunter) The table of the two menu keys stands three times in the tests. — True: two lines each, in two files with different steps around them. A shared helper would be longer.
  - `[medium]` `[patch]` (edge-case-hunter) ⌃↩ with the focus on the Push button still pushes. — The tenth finding again.
  - `[low]` `[patch]` (edge-case-hunter) A row picked in the menu of the Projects window loses the focus. — The fifth finding again.
  - `[low]` `[reject]` (edge-case-hunter) The menu opens detached from a focused row that is scrolled out of view. — True in the kit alone. One must scroll with the pointer first and then press the menu key, and it needs a branch of its own.
  - `[maybe-false]` `[reject]` (edge-case-hunter) In Safari or Firefox ↑ ↓ after a mouse click may move the focus without `onSelect`. — To settle it, try the kit in both. It would be `low`: the kit and the canvases are looked at in Chromium, and `ProjectRow` has worked this way from the start.
  - `[low]` `[patch]` (edge-case-hunter) A held Space flips the box again and again. — The second finding again.
  - `[low]` `[patch]` (edge-case-hunter) ⌘↩ or ⌥Space act on a file row. — The second finding again.
  - `[low]` `[reject]` (edge-case-hunter) A row that is pressed and dragged has the focus without being current. — True, but it shows only when Space follows a drag. To make a row current on the press would show another diff at the start of each drag.
  - `[low]` `[patch]` (edge-case-hunter) Lists without a selected row have no Tab stop. — The first finding again.
  - `[low]` `[reject]` (edge-case-hunter) Repeats of a held menu key on a chip or a parent's id go on to AppKit. — The seventh finding again.
  - `[medium]` `[patch]` (edge-case-hunter) A focused verb button of `RemotesGroup` runs on ⌃↩. — The tenth finding again, and the reason why the listener is not only for `PushDialog`.
  - `[low]` `[patch]` (verification-gap) No check sees that a click on a file row makes it current while a folder is. — Added.
  - `[low]` `[patch]` (verification-gap) No check sees that a right-click on a row makes it current. — Added, for a folder and for a file.
  - `[low]` `[patch]` (verification-gap) "The deepest shown folder" is checked only with one folder above the file. — Added, with `platform` below `lib`.
  - `[low]` `[patch]` (verification-gap) A picked row of the Projects window's menu loses the focus. — The fifth finding again.
  - `[medium]` `[patch]` (intent-alignment) No check exercises what the browser does with ⌃↩ on a focused native button. — The tenth finding again.
  - `[false]` `[reject]` (intent-alignment) The render checks sit outside the gate. — That is their place (section E of `design-artifacts`). The gate compares the bundle's hashes and blocks with the sources.
  - `[false]` `[reject]` (intent-alignment) In the kit ⌃↩ opens a row's menu only through the browser's `contextmenu` event, at that event's place. — That is the rule: ⌃↩ is the Mac's key, and the kit only must not act on it. A browser puts the event on the focused element.
  - `[low]` `[patch]` (intent-alignment) The comment in `dialogs.jsx` on the menu's place does not name the keys, as item 1 asks. — True. It names them now.
  - `[low]` `[patch]` (intent-alignment) Lists without a selected row have no Tab stop. — The first finding again.
  - `[low]` `[patch]` (intent-alignment) The context-menu key with a modifier is not tested on a card. — The eighth finding again.
  - `[false]` `[reject]` (intent-alignment) Some changes go past the literal items, such as ⌃Space and the focus after Esc. — The app's controls pass ⌃Space on too, and the card of `ProjectRow` asks for the focus after Esc, which a menu opened by key needs.
  - `[false]` `[reject]` (intent-alignment) The block of `RemotesGroup` writes three characters as `\u` escapes now. — Babel wrote the block from its source, as section E says. The text is the same.
  - `[low]` `[defer]` (intent-alignment) `SKILL.md` does not name the new render checks. — It is in `deferred:`.
  - `[false]` `[reject]` (intent-alignment) Item 4 says that `bookmark_row_tile.dart` puts `zsMenuKeys` into `shortcuts`. — It has a key handler instead. The defect was there all the same, and the test failed without the fix.
  - `[low]` `[reject]` (intent-alignment) Item 4 has two mechanisms, and no test says whether a chip takes a held key. — The seventh finding again.
  - `[low]` `[patch]` (intent-alignment) ⌃↩ in the open search menu follows the item, not the last sentence of the rule. — True, and the app does the same: the sentence was wrong. It says now that only a command menu runs its row, and that a field-attached list leaves ⌃↩ to its field.
  - `[low]` `[patch]` (project-rules) The description of `cardShowMenu` leaves out a parent in the shown graph. — True. Corrected, and `flutter gen-l10n` has run.
  - `[low]` `[patch]` (project-rules) The cards of the parent link do not name "Show menu". — True. `ChangeId.prompt.md` and `PeekCard.prompt.md` name it now.
  - `[low]` `[patch]` (design-and-wording) The cards of the parent link do not name "Show menu". — As under project-rules.
  - `[low]` `[patch]` (design-and-wording) The description of `cardShowMenu` follows the old set of places. — As under project-rules.
  - `[low]` `[patch]` (design-and-wording) The sentence about ⌃↩ in an open menu is wrong for the search menu. — As under intent-alignment.
  - `[low]` `[patch]` (design-and-wording) The documents say that the fill marks the file whose diff shows. — The fourteenth finding again.
  - `[low]` `[patch]` (design-and-wording) The tree on the Content card has no Tab stop. — The first finding again.
  - `[low]` `[patch]` (design-and-wording) A picked row of the Projects window's menu loses the focus. — The fifth finding again.
  - `[low]` `[defer]` (design-and-wording) `SKILL.md` does not name the new render checks. — It is in `deferred:`.

## Design Notes

- **The keys sit in `FileRow`, not in the kit's list.** `ProjectRow` does the same, so both rows of the design system work alike. `onSelect` on a file row shows the file, on a folder row it only makes it current: a click on a folder opens or closes it, so the arrows must not call `onClick`.
- **The box must not take the focus from the mouse either.** Chromium focuses a pressed button even with `tabIndex={-1}`; a prevented `mousedown` stops that, and the click still comes.
- **`ZsControlCore` hands on the action.** An action around or inside the link would need its own semantics node or a change of the excluded child semantics. The core already hands on every other property that a control uses.

## Verification

**Commands:**
- `cargo make test-app test/features/graph`, `cargo make test-app test/features/bookmarks` -- expected: all pass
- `flutter test` in `packages/zanshin_ui` -- expected: all pass, `ds_bundle_test.dart` included
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: no change
- `bundle_check.js` on the page `design-system-preview` -- expected: `differing 0, stale hashes 0`
- `render_check.js` in headless Chromium (`design-artifacts`, section E) -- expected: `0 failed`

**Manual checks (if no CLI):**
- The kit in a browser: the Projects window's row menu from the keyboard, and the inspector's file list, flat and as a tree.
- The catalogue: nothing to look at. The changes in the app concern keys and VoiceOver, not the picture.

**Results (2026-12-19):**
- After the review fixes: `cargo make test-app test/features/graph test/features/bookmarks test/l10n`: 2195 passed. `flutter test` in `packages/zanshin_ui`: 690 passed.
- `test-dart-analyze`, `test-ui-analyze`: 0 findings each. `dart format --set-exit-if-changed` on the 9 changed Dart files: 0 changed.
- `bundle_check.js`: `blocks 78, differing 0, stale hashes 0`.
- `render_check.js` in headless Chromium: `537 passed, 0 failed` (453 before this run's checks, 527 before the review).
- Real keys in headless Chromium, with the focus where each component puts it. `PushDialog`: ⌃↩ runs nothing, ↩ pushes; with the listener of `Button.jsx` switched off ⌃↩ pushed. `ConfirmDialog`: ⌃↩ runs nothing, ↩ cancels; without the listener ⌃↩ cancelled. `Select`: ⌃↩ opens nothing, ↩ opens the list.
- After the review fixes in the Browser pane, with real keys: in the Projects window ⇧F10, ↓ ↓ ↩ on "Reveal in Finder", then ↓: the menu closes, the row has the focus, and ↓ goes to the next project. The Content card and the density card: one Tab stop for each list.
- Before the review, the kit in the Browser pane, with real keys and clicks. Projects: ⇧F10 opens the menu at the row's left edge, 4 px below it; Esc gives the focus back; ⌃↩ opens no project. File list, flat and tree: Tab enters on the current row and leaves to the divider; ↑ ↓ ↩ Space as in 2b; a click on another row's box picks its file and leaves the focus.
- Not run: the full gate, which the loop runs.

**Witnesses** (each seen failing without the change):
- `graph_view_test.dart`, "⌘⇧F10 / ⌥⇧F10 / ⌃⇧F10 on the focus card opens no menu and is left unhandled" (three tests): `Expected: null, Actual: 'r100'`.
- `list_rail_item_test.dart`, "keyboard: the context-menu key / ⇧F10 still held after Esc does not open the row menu again" (two tests): `Expected: no matching candidates, Actual: Found 1 widget with text "Copy name"`.
- `graph_inspector_test.dart`, "a parent outside the layout is a Tab stop whose menu opens from …" and "a bookmark chip and a tag chip are Tab stops whose menu opens from …": `Found 1 widget with text "Copy change ID"` and `"Copy name"`, "the context-menu key, still held, does not bring the menu back". For ⇧F10 seen with a mutant that lets only that key repeat.
- `graph_inspector_test.dart`, "VoiceOver's "Show menu" on the link opens its menu: Copy change ID and Select parent": `Expected: not null, Actual: <null>` (the node has no such action).
- `zs_control_core_test.dart`, "hands a control's custom action on to VoiceOver, but not while it is disabled": `Expected: [0], Actual: []`.
- `render_check.js` on the old design system: 46 of the new checks failed, for example `⌃↩ passes a project's row, ↩ acts: got [false,["did it"],…]` and `files, Flat list: the shown file is the one Tab stop: got` 8 Tab stops. Two checks came after that run, for a folder in the bookmarks panel and for the open search menu; the old code took ⌃↩ in both, seen in the Browser pane.
- From the review, `graph_view_test.dart`, "the context-menu key with ⌘ on the focus card opens no menu and is left unhandled": `Expected: null, Actual: 'r100'`, with a mutant that takes the context-menu key with any modifier, as the old code did.
- From the review, `render_check.js` before the fixes, 6 failed: `the browser clicks a focused button on ↩, not on ⌃↩: got [true,true]`, `FileRow: a held ↩ or Space does nothing more`, `FileRow: ↩, Space and ↓ pass with ⌘, ⌥ or ⇧`, `VoiceOver hears which row is current` (flat and tree), `projects: a picked row of the menu gives the focus back: got [false,false]`.
- From the review, `render_check.js` with one mutant of `inspector.jsx` for each gap: `a click on a file makes it current`, `a right-click on … makes it current` (folder and file) and `of two folders above the shown file the deeper one is the Tab stop` failed.

## Auto Run Result

Status: built

The design system's code follows the rule of ⌃↩, its file list is one Tab stop with a current row, and in the app every row menu opens from the keyboard in the same way.

**Items**
1. Fixed. Every place in the list lets ⌃↩ pass. A project's row and its ••• open the menu on the context-menu key and ⇧F10. The review found one more cause: a browser itself clicks a focused button on ⌃↩, so the Push button still pushed. A listener in `Button.jsx` stops that for every button.
2. Fixed. The kit's file list has one Tab stop, the current row, which can be a file or a folder. ↑ ↓ ↩ Space act on it, and the box takes no focus.
3. Fixed. The graph's cards use `zsMenuKeys`. No modifier beyond ⇧ with F10 opens a menu.
4. Fixed for the bookmark rows, the chips and an absent parent's id. `bookmark_row_tile.dart` has a key handler and not `shortcuts`, so its fix is a test for the key-down.
5. Fixed. The link has VoiceOver's "Show menu". `ZsControlCore` did not hand such an action on, so it does now, except while the control is disabled.

**Files changed**
- App: `graph_view.dart` (item 3), `graph_inspector.dart` (items 4 and 5), `bookmark_row_tile.dart` (item 4), `app_en.arb` and `app_localizations.dart` (the description of "Show menu").
- `packages/zanshin_ui`: `zs_control_core.dart` hands on `customSemanticsActions`.
- Tests: `graph_view_test.dart`, `graph_inspector_test.dart`, `list_rail_item_test.dart`, `zs_control_core_test.dart`.
- Design system, code: `Button`, `FileRow`, `ProjectRow`, `Select`, `CopyId`, `PushDialog`, `RemotesGroup`, `ResizeEdge`, `SplitDivider`, the kit's `chrome`, `dialogs`, `graph`, `inspector` and `search`, and `_ds_bundle.js`.
- Design system, texts and cards: `readme.md` (sync entry of 2026-12-19, "CONTROL STATES", "MENU BAR & SHORTCUTS"), the cards of `Button`, `FileRow`, `ProjectRow`, `ChangeId` and `PeekCard`, `content.card.html`, `density.card.html`, `state-model.card.html`, a comment in `content.css`.
- `.claude/skills/design-artifacts/render_check.js`: 84 new checks.

**Review:** 53 findings from six lenses; no `high`, 4 `medium`, 41 `low`, 7 `false`, 1 `maybe-false`. Each rejected finding has its reason in the Review Triage Log.
- Patched: 1 `medium` entry (the browser's own click on ⌃↩, reported four times) and 15 `low` entries.
- Deferred: the old paragraph on `render_check.js` in `SKILL.md`, and the kit's parent without a link, a peek and a menu. The invisible ••• buttons as Tab stops were deferred before the review. None of the three needs a decision.
- Rejected: 18 findings, 10 of them `low` and true but not worth their code.

**Follow-up review:** not recommended. One `medium` entry was patched, and real keys in Chromium confirm it.

**Verification:** see "Results" and "Witnesses" above. The full gate has not run; the loop runs it.

**To look at**
- The catalogue shows no change: the app's part concerns keys and VoiceOver. So no pictures were taken.
- Only in the whole app: VoiceOver's "Show menu" on a parent's id in the inspector. And in the inspector, hold ⇧F10 on a bookmark chip and press Esc: the menu must stay closed.

**Residual risks**
- Nobody has pressed a physical ⌃↩ in a browser on macOS 15 or later, where the system may turn it into the context menu. The keys that were tried came through Chromium's debugging protocol.
- A browser may show old `.jsx` files of the kit from its cache. Reload the page then.
