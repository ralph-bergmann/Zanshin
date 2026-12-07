---
id: 61
type: story
title: "Seven small flaws of the running-app checks: diff end, bookmark chip, flyout, long menus, pill, top bar count, UI kit rows [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5, R6, R19]
after: []
refined: true
hitl: false
risk: low
---

# Seven small flaws of the running-app checks: diff end, bookmark chip, flyout, long menus, pill, top bar count, UI kit rows [fix] [UI]

## Description


*(Added 2026-12-07, Ralph — found in the running-app checks of Epic 14, Claude with Marionette.)*

**Motivation.** The checks confirmed the stories and turned up seven small flaws next to them. All were seen on 2026-12-07.

**Scope.**
1. **A diff's last row is readable at the end of the scroll.** The bottom scroll bar covers it, in the inspector and in the Undo Timeline. The diff leaves 4 points below the last row (`app/lib/src/features/graph/inspector_diff_view.dart`, the `Column` with the hunks); its comment says the bar stays off the row. Both layouts, sides together and apart.
2. **The inspector's bookmark chip shows ✓ only for a bookmark that is in sync with a tracked remote.** Today a purely local bookmark shows ✓ too: `_BookmarkState` (`graph_inspector.dart`) reads `ref.synced`, which is also true without a tracked remote. The Bookmarks panel has the right rule (`app/lib/src/features/bookmarks/list_model.dart`).
3. **An open flyout closes when the window switches or closes its project.** Today it stays open in the next project after File › Open Recent, which confirms the finding Story 14.33 deferred. `FloatingShell` closes the rail preview when the project changes, not the flyout. The pin and the panel's width stay: they are the window's layout. The flyout's calm hold ends with it.
4. **A resting pointer does not take the highlight from the keyboard in a menu.** In a long list (catalogue: Controls › Select › Long list) with the pointer over it, End scrolls to the end, and the highlight then lands on the row under the pointer (`remote-36` instead of `remote-59`). `_enter` in `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart` also runs when the list scrolls under a pointer that did not move. The pointer takes the highlight again once it moves.
5. **The "Working copy" pill does not cover the open flyout.** In a window of 1000 points it lies over the flyout's rows (`_BottomSlot` in `floating_shell.dart`).
6. **The top bar's count has thousands separators** ("12,502 changes"), in the count, "x of y" and the tooltip, as in the search field, Settings and the Configurations window (`app/lib/src/features/graph/graph_count.dart`).
7. **Design system only: the rows of the UI kit's Bookmarks and Tags panel fit the panel.** They are 36 px too wide and cut off the sync state and the tag glyph. `.zk-rt-leaf` (`ui_kits/desktop/kit.css`) is a `div` with `width:100%` and padding and lacks `box-sizing:border-box`; tried in the browser, that fixes it.

**For the refine.**
- Item 2: what the chip shows for a bookmark that is ahead of or behind its remote. By the code it reads "local" today (not looked at in the app).
- Item 5: the flyout lies above the pill, or the pill moves beside it. The toast uses the same slot and must stay readable.

**Witnesses.**
- Items 1 to 6: a widget test each, seen failing before the change. Item 1 compares the last row's rectangle with the bar's at the end of the scroll. Item 4 leaves a mouse pointer resting on the list and presses End, then moves the pointer.
- Item 7: a look at `ui_kits/desktop/index.html` with the Bookmarks panel open.

**Non-goals.** The Tab order (Story 14.60). Publishing the design system to claude.ai, which is Ralph's.

**Related:** 14.6, 14.19, 14.33, 14.43, 14.45, 14.56.


## Requirements

1. **A diff's last row is readable** (R5)
   **Given** a diff that scrolls sideways, in the inspector or in the Undo Timeline, with the sides together or apart
   **When** it is scrolled to its end
   **Then** the bottom scroll bar covers no part of the last row

2. **The bookmark chip shows the bookmark's real state** (R5)
   **Given** a local bookmark in the inspector
   **When** its chip shows
   **Then** it shows the state the Bookmarks panel shows for that bookmark, by the same rule and with the same marks: in
   sync, ahead, behind, both, not pushed
   **And** ✓ shows only for a bookmark that is in sync with a tracked remote
   **And** a bookmark without a tracked remote reads "local"
   **And** "remote" and "conflicted" stay as they are
   **And** VoiceOver says the state in words

3. **The flyout closes with its project** (R19)
   **Given** an open flyout
   **When** the window switches to another project or closes its project
   **Then** the flyout closes, and its hold on calm scrolling ends
   **And** the pin and the panel's width stay

4. **A resting pointer leaves the highlight to the keyboard** (R6)
   **Given** a menu with a long list and a pointer that rests on it
   **When** a key scrolls the list, such as End
   **Then** the highlight stays on the row the key chose
   **And** the pointer takes the highlight again once it moves

5. **The "Working copy" pill makes room for the flyout** (R19)
   **Given** the pill shows
   **When** the flyout opens
   **Then** the pill fades out as it does during calm scrolling, and takes no click, no Tab and no VoiceOver focus
   **And** it returns when the flyout closes
   **And** a toast in the same slot still shows above the flyout and can be read and used

6. **The top bar's count has thousands separators** (R19)
   **Given** a graph with 1,000 changes or more
   **When** the top bar shows its count
   **Then** the count, "x of y" and the tooltip read like "12,502 changes"

7. **The UI kit's rows fit their panel** (R19)
   **Given** the design system's UI kit with the Bookmarks or the Tags panel open
   **When** the panel shows its rows
   **Then** each row ends inside the panel, with its sync state and its tag glyph visible

8. **The design system follows** (R19)
   **Given** criteria 2 and 5
   **When** the story lands
   **Then** the repo's design system says which states the chip shows and that the pill goes while the flyout is open

## Boundaries

- Must not change: the states and marks of the Bookmarks panel, the graph card's `*`, where the toast sits.
- Not in this story: the Tab order (Story 14.60); publishing the design system to claude.ai.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-07): make one ticket for these seven; the Tab order has its own.
- Decision: 2026-12-07 (Ralph) — the inspector's bookmark chip shows the same states as the Bookmarks panel; the
  "Working copy" pill fades out while the flyout is open. Criteria 1–8 approved.
