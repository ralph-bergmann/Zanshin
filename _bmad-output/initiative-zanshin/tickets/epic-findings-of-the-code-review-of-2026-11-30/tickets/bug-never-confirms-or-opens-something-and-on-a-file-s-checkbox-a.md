---
id: 136
type: bug
title: "⌃↩ never confirms or opens something, and the inspector's file list is one Tab stop [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5, R6]
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/ProjectRow.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/FileRow.prompt.md
after: []
refined: true
hitl: false
risk: medium
severity: P1
---

# ⌃↩ never confirms or opens something, and the inspector's file list is one Tab stop [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — found while the new reviewers of the story loop were tried on old changes.)*

On the Mac ⌃↩ opens the context menu (from macOS 15). In Zanshin it confirms a dialog that deletes, opens a project and
closes the gap legend. It must open the menu where there is one, and do nothing else. And Tab stops at each checkbox in
the inspector's file list. ↩ there acts on another row than the checkbox's own.

## Reproduction

Read in the code, not tried in the app.

1. Dialogs: open a dialog that deletes, such as Delete group in the Projects window. Press ⌃↩.
   - **Observed:** The dialog confirms and deletes. Somebody who opened the row's menu with ⌃↩ and presses ↩ to cancel
     with ⌃ still down deletes by mistake.
   - **Expected:** Nothing happens. Only ⌘↩ confirms.
2. Projects list: select a project and press ⌃↩.
   - **Observed:** The project opens and the window closes.
   - **Expected:** The row's menu opens, as with a right-click.
3. Gap legend: give the chip in the toolbar the focus, so that the legend opens by itself. Press ⌃↩.
   - **Observed:** The legend closes, as with ↩.
   - **Expected:** Nothing changes.
4. The file list: in a mutable change, select a folder in the inspector's file tree. Tab to the checkbox of a file in
   another folder and press ↩.
   - **Observed:** The selected folder expands or collapses. V, ⌘C, the arrows and the context-menu key act on the
     selected row too, not on the checkbox's.
   - **Expected:** Tab leaves the list. No checkbox is a Tab stop; Space on the current row picks it, as today.

## Cause Hypothesis

- Items 1 to 3: the key handlers look for ↩ and not for ⌃, or take ⌃ as they take ⌘. AppKit turns ⌃↩ into the
  context-menu key only when Flutter left it unhandled.
- Item 2 also: the rows of the Projects window do not know the context-menu key or ⇧F10 at all.
- Item 4: each checkbox is a Tab stop, although the card says that the list is one. It passes the keys on to the list, and
  the list uses its current row.

## Acceptance Criteria

**⌃↩**

- **BUG-01 — Dialogs:** WHILE ⌃ is held, ↩ shall not confirm a destructive dialog.
- **BUG-02 — ⌘↩:** WHEN the user presses ⌘↩ in a destructive dialog, the dialog shall confirm, as today.
- **BUG-03 — Projects list:** WHEN the user presses the context-menu key, ⇧F10 or, from macOS 15, ⌃↩ on a row of the
  Projects window or on its ••• button, the row's menu shall open below the row.
- **BUG-04 — Projects list, ↩:** WHILE ⌃ is held, ↩ shall neither open a project nor expand or collapse a group.
- **BUG-05 — Gap legend:** WHILE ⌃ is held, ↩ shall neither open nor close the gap legend.
- **BUG-07 — Parent's id:** WHEN the user presses the context-menu key, ⇧F10 or, from macOS 15, ⌃↩ on a parent's id in
  the inspector, its menu shall open.

**The file list**

- **BUG-06 — One Tab stop:** WHEN the user presses Tab in the inspector's file list, the focus shall leave the list
  without stopping at a checkbox.

**Rules and proof**

- **BUG-08 — Design code:** The design system's `ConfirmDialog` and the kit's `inspector.jsx` shall take ⌘↩ and not ⌃↩.
- **BUG-09 — Design rules:** The design rules' section "MENU BAR & SHORTCUTS" shall say that ⌃↩ opens the menu of what has
  the focus, else does nothing, and never acts as ↩ or ⌘↩.
- **BUG-12 — Card:** The card `ProjectRow.prompt.md` shall name the keys of BUG-03.
- **BUG-10 — Regression tests:** New tests shall fail without the fix and pass with it, for BUG-01 and BUG-03 to BUG-07.
- **BUG-11 — No-change proof:** IF a reproduction passes on today's code, THEN the implementer shall record the proof
  under `## Auto Run Result`.

## Invariants & Boundaries

- Must not change: ↩ without a modifier in all these places.
- Must not change: a click and VoiceOver's press on a checkbox, and Space on the current row, pick or unpick it.
- Must not change: ⌃↩ in a text field opens the field's menu (Story 14.116).
- Non-goal: ⌃↩ in an open menu runs the highlighted row, as ↩ does. The user chose that row.
- Non-goal: diff lines have a right-click menu but take no focus, so no key.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | A destructive dialog; ⌃↩, then ⌃⌘↩, then ⌘↩ | Confirms only on the last | Widget test, seen failing first |
| BUG-03, 04 | A project's row, a group's row and a focused •••; the context-menu key, ⇧F10, ⌃↩ | The first two open the row's menu; ⌃↩ is left to AppKit, and no project opens | Widget test, seen failing first |
| BUG-05 | The chip has the focus and the legend is open; ⌃↩, then ↩ | Stays open on ⌃↩, closes on ↩ | Widget test, seen failing first |
| BUG-06 | A file row is current and has the focus; Tab | The focus is outside the list, on the next control | Widget test, seen failing first |
| BUG-07 | A parent's id has the focus; the context-menu key, ⇧F10, ⌃↩ | The first two open its menu; ⌃↩ is left to AppKit | Widget test, seen failing first |

Verify: in the running app, ⌃↩ on a project opens its menu, and ⌃↩ in the dialog for deleting a group deletes nothing.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R5 and R6
- related — 14.113 and 14.116 (⌃↩ in the graph, the file list, the bookmark rows and text fields)
- broken rules — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md: "⌘↩
  confirms"; _bmad-output/implementation-artifacts/design_system/components/content/FileRow.prompt.md, "Keyboard": "the
  list is one Tab stop". No document holds the general rule for ⌃↩; BUG-09 adds it.

## Notes

- Decision: 2026-12-18 (Ralph) — one ticket for all items.
- Decision: 2026-12-19 (Ralph: as Apple's documentation says) — Tab moves between groups such as a list, the arrow keys
  move inside one (Human Interface Guidelines, "Focus and selection"). So no checkbox in the file list is a Tab stop.
- Item 1, code: `_confirmKey` in `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` takes ⌘ or ⌃. The design's
  own code does too (`ConfirmDialog.jsx` and `ui_kits/desktop/inspector.jsx`, `e.metaKey || e.ctrlKey`), so the block of
  `ConfirmDialog` in `_ds_bundle.js` changes as well.
- Item 2, code: `_enterKey`, `_keys` and `_focusedRow` in `app/lib/src/features/projects/projects_tree.dart`. The rows have
  a menu for a right-click (`_ItemRow`). `_focusedRow` ignores a focused •••.
- Item 3, code: `onKey` in `app/lib/src/features/graph/graph_gap_legend.dart`. Focus alone opens the legend.
- Item 4, code: `app/lib/src/features/graph/inspector_check_gutter.dart` holds the checkboxes of file and folder rows and
  of nothing else. The test "the context-menu key opens the current row's menu while a row's checkbox has the keyboard" in
  `graph_inspector_test.dart` goes or changes, because that state can no longer come up with Tab.
- BUG-07, code: `_ParentLinkId` in `graph_inspector.dart`. The absent parent's id beside it has the keys (`_MenuTabStop`).
- Reuse: the keyboard's right-click is written four times already: `_menuKeys` in `graph_inspector.dart` and in
  `bookmark_row_tile.dart`, `_onContextMenu` in `graph_view.dart` and `_textMenuKeys` in `zs_text_field.dart`.
  `rowActivateKey` in `bookmark_row_tile.dart` is the pattern for "not while ⌃ is held".
- The run cannot try it in the running app (`run-rules.md`, "Background work"). The tests are the reproduction.
