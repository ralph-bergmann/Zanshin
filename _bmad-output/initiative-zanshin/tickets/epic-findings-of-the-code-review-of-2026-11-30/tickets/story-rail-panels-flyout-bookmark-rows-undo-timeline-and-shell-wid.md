---
id: 19
type: story
title: "Rail panels — flyout, bookmark rows, undo timeline and shell widths [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [6]
refined: true
hitl: false
risk: low
---

# Rail panels — flyout, bookmark rows, undo timeline and shell widths [fix] [UI]

## Description

*(Added 2026-11-30, Claude — code review, third pass.)*

**Motivation.** Nine findings in the floating shell, the bookmark and tag lists and the undo timeline (D7–D15, report §10.3). D7 makes the row menu's verbs fail in a narrow window, where the pinned panel shows as a flyout.

**Scope.**
1. D7: a tap in a menu or popover opened from the flyout does not close the flyout. Reproduce first in a window narrower than the collapse width; check the Masks… popover and the options menu of the operation view in the same run.
2. D8: a local bookmark's row state compares with the first tracked remote that is not in sync; zero or unknown distances on both sides are not "diverged".
3. D9: the newest operation row keeps its element when an operation lands, so focus on Undo, Redo or Restore survives. Check whether a landing operation can move another row's Restore under a resting pointer; if it can, propose a guard before building one.
4. Moved to Story 14.47 (Ralph, 2026-12-05): D10 and D11, the widths of panel and inspector.
5. D12: Back from "Show changes" returns to the row it was opened from, at the same scroll offset. D14: an older operation row shows that it has focus.
6. D13: the bookmark and tag row menu opens from the keyboard, and the row's verbs are custom semantics actions, as Restore already is in the undo timeline.
7. D15: a confirmed delete or rename that the runner refuses says so.
8. The stand-ins of the panel tests (T40–T42): one test mounts a real panel body in the flyout, below the collapse width; the timeline stand-in can accept a verb and land an operation; the runner stand-in of the bookmark tests can be busy and can be held.
9. Three reports of a reviewer; reproduce first. P2: a read error that is not "stale" clears the stale state of the undo timeline and of the list model; today `_stale` stays set and the timeline keeps its stale notice over the error (`undo_timeline_model.dart:158-165`). P8: an older operation row offers "Show changes" to VoiceOver, with item 6. P10: the undo guard and the Undo name when the target lies beyond the loaded page of 50 operations.

**Non-goals.** Splitting `operation_changes_model.dart` (14.13). The calm hold for the rail panels' menus (report §10.7; the closed ledger item on the shell's calm hold for Zs menus, popovers, selects and sheets covers other slots, see tag `v6-final`).

**Depends on.** Nothing.

**Witnesses.**
- D7: at 1000 px, pin Bookmarks, secondary-tap a local row, tap Rename…, pump 300 ms, expect the name sheet.
- D8: `bookmarkRowState` with a synced `origin` and an `upstream` that is behind.
- D9: focus Undo, send ↩, let the source return a new head, expect focus on the same button.
- D8: `list_model_test.dart:443-448` expects `diverged` for a tracked remote tag without distances (T27); it changes.
- D12: `operation_changes_model_test.dart:518` expects focus on the list after Esc (T28); it changes, and the log of the test is long enough to scroll.

**Related:** 14.6, 14.13, 14.17.


## Requirements

Each finding is reproduced first (C1); its witness is a widget or model test seen failing before the change
(C2). A finding that does not reproduce gets no fix: the plan's `## Auto Run Result` names it with the reason.
Fixtures come from the fixture repository of 14.24, where key, change id and commit id differ. The widths below
use the default remembered widths, panel 300 and inspector 460.

1. **A row menu in the flyout keeps the flyout open** (R19, D7)
   **Given** a 1000 px wide window with the inspector open and Bookmarks pinned, so the panel shows as the flyout
   **When** the user secondary-taps a local bookmark row and taps Rename…
   **Then** 300 ms later the flyout is still open
   **And** the rename sheet shows beside the row

2. **The rename sheet in the flyout renames** (R19, D7)
   **Given** that rename sheet for `main`
   **When** the user taps into its field, types `trunk` and taps Rename
   **Then** `jj bookmark rename main trunk` runs
   **And** no tap inside the sheet closed the flyout

3. **The operation view's popovers keep the flyout open** (R19, D7)
   **Given** a 1000 px wide window with the inspector open, the Undo Timeline pinned and shown as the flyout, and an
   operation's Show changes open in it
   **When** the user opens the file masks popover ("Hide files by name") and taps into its field, or opens the diff
   options menu and picks an entry
   **Then** the flyout stays open
   **And** the typed mask or the picked option takes effect

4. **A tap outside still closes the flyout** (R19, D7)
   **Given** the flyout open with no menu or popover open from it
   **When** the user taps the graph
   **Then** the flyout closes, as today

5. **A local bookmark compares with the remote that is out of sync** (R19, D8)
   **Given** a local bookmark `main` tracked on `origin` and on `upstream`, equal to `origin`, and 2 commits ahead of
   `upstream`
   **When** the Bookmarks panel shows `main`
   **Then** its row shows `↑2`
   **And** VoiceOver reads "ahead of upstream by 2", not "diverged from origin"

6. **Unknown distances are not "diverged"** (R19, D8, T27)
   **Given** a tracked remote tag `v1@origin` that points elsewhere than the local `v1`, with no distances (jj gives
   none for tags), and a local bookmark whose out-of-sync tracked remote has no distances
   **When** the panels show them
   **Then** neither row shows `↕` or "diverged from …"
   **And** each shows jj log's `*` mark for "not in sync", and VoiceOver reads the long state "differs from ‹remote›"
   **And** `list_model_test.dart:443-448`, which expects `diverged` for the tag (T27), changes

7. **Focus stays on Undo when the undo lands** (R19, D9)
   **Given** the Undo Timeline pinned in a 1440 px window and the keyboard focus on the newest row's Undo
   **When** the user presses ↩, the runner is busy while the undo runs, and the new head lands
   **Then** the keyboard focus is on Undo of the newest row
   **And** the focus stays on Undo while it is disabled during the run, as Story 14.6 keeps a disabled control's focus
   **And** the same holds for Redo

8. **Focus stays on Restore when the restore lands** (R19, D9)
   **Given** the keyboard focus on Restore to here of an older row, operation X
   **When** the user presses ↩, and the restore's operation lands at the top of the list
   **Then** the keyboard focus is on Restore to here of X's row, now one row lower

9. to 11. *(Moved 2026-12-05, Ralph: D10 and D11, the widths of panel and inspector, are Story 14.47.)*

12. **Back from Show changes returns to the row** (R19, D12, T28)
    **Given** the Undo Timeline scrolled down, and Show changes opened from an older row
    **When** the user presses Esc or taps Back
    **Then** the list shows at the scroll offset it had
    **And** the keyboard focus is on the Show changes button that opened the view
    **And** the test that expects focus on the list after Esc (T28, `operation_changes_model_test.dart:544-551`)
    changes, with a log long enough to scroll

13. **An older operation row shows its focus** (R19, D14)
    **Given** the Undo Timeline with an older row
    **When** Tab lands on that row
    **Then** the row shows the hover fill and the 2 px focus ring inside its edge (DS components/base.css:24), as a
    focused bookmark row does
    **And** the ring is not drawn while the window is inactive

14. **The bookmark row menu opens from the keyboard** (R19, D13)
    **Given** the keyboard focus on a bookmark or tag row
    **When** the user presses the context-menu key or ⇧F10
    **Then** the row's menu opens at the row, with the same entries as a secondary tap
    **And** Esc closes it and the focus is back on the row

15. **VoiceOver reaches a bookmark row's verbs** (R19, D13)
    **Given** a bookmark or tag row, not hovered and not focused
    **When** VoiceOver lists the row's actions
    **Then** they are the row's verbs (New change here, Delete…, Track or Untrack, Rename… on a local bookmark) and Copy
    name, each running what its menu entry runs
    **And** a verb that cannot run now is left out, as Restore to here is in the Undo Timeline

16. **VoiceOver reaches Show changes on an older row** (R19, P8)
    **Given** an older operation row, not hovered and not focused
    **When** VoiceOver lists the row's actions
    **Then** "Show changes" is among them and opens that operation's changes

17. **A delete or rename that cannot run says so** (R19, D15)
    **Given** the delete sheet of a tracked bookmark, or the rename sheet, open
    **When** another action starts running, or the working copy turns stale, and the user then confirms
    **Then** a warn toast says that nothing ran and why ("Another action is running" or "Working copy is stale"), as
    the toast for an undo that did nothing does
    **And** the same holds for a tag

18. **A later read error replaces the stale notice** (R19, P2)
    **Given** the Undo Timeline and the Bookmarks panel showing "Working copy is stale" after a stale read
    **When** the next read fails for another reason
    **Then** each shows that read's error, and "Working copy is stale" is gone

19. **Undo is named right when its target lies beyond the loaded page** (R19, P10)
    **Given** an op log whose head is an undo, and the operation `jj undo` takes back lies beyond the 50 loaded rows
    **When** the newest row shows Undo
    **Then** Undo's tooltip names the operation `jj undo` takes back
    **And** Undo is disabled only where `jj undo` refuses

20. **The panel tests use what the app uses** (R19, T40–T42)
    **Given** the panel tests
    **When** they run
    **Then** one flyout test mounts the real Bookmarks panel body at 1000 px, below the collapse width (T40)
    **And** the timeline stand-in accepts a verb, is busy while it runs, and lands an operation with an op-heads event,
    as the graph's runner does (T41)
    **And** the bookmark tests' runner can be held busy and released (T42)

21. **A Restore click right after the rows moved does nothing** (R19, D9's guard)
    **Given** the pointer resting on an older row's Restore to here
    **When** an operation lands, every row moves down by one, and the user clicks within 500 ms of that move
    **Then** no restore runs
    **And** a click after 500 ms, or after the pointer moved, runs Restore to here of the row under the pointer

## Boundaries

- Must not change: a tap outside the flyout and the rail closes the flyout.
- Not in this story: D10 and D11, the widths of panel and inspector (Story 14.47).
- Must not change: a bookmark row's state with one tracked remote, and the CLI flow of delete and rename (`only here`,
  `on push`, `now`), which the reviewer found right at v0.47.1.
- Must not change: the disabled buttons' reasons and tooltips (decisions 16.39, 16.44).
- Not in this story: splitting `operation_changes_model.dart` (14.13); the calm hold for the rail panels' menus
  (report §10.7); the hover that changes a timeline row's height (report §10.7).
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only;
  publishing to claude.ai is Ralph's.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.3 (D7–D9, D12–D15), §12.2 (T27, T28),
  §12.3 (T40–T42), §12.6 (P2, P8, P10)
- design system — _bmad-output/implementation-artifacts/design_system/components/base.css:24 (the focus ring of rows)
- prior art — the graph card's menu from the keyboard and its VoiceOver actions: `app/lib/src/features/graph/graph_view.dart:337-341`,
  `app/lib/src/features/graph/render_graph_card.dart:463-473`

## Notes

- Checked 2026-12-05 against `1d9050c5`: every finding still reads in the code as the report says; no story since
  14.1 touched these lines. Line drift: the Esc test of T28 is now `operation_changes_model_test.dart:544-551`, not `:518`.
- Source conflict: D9 has a second cause the ticket does not name. While the undo runs, the real runner is busy, so
  Undo, Redo and Restore get the reason "Another action is running", and a Zs control with a reason is wrapped in
  `ExcludeFocus` (`packages/zanshin_ui/lib/src/controls/zs_control_core.dart:457-461`): the focus is gone before the
  operation lands, whatever the rows' keys are. The stand-in hides it: `FakeTimelineActions` is never busy (T41).
- Decision: 2026-12-05 (Ralph) — D9's focus: a disabled Zs control keeps a focus it already has, for every control,
  in `zanshin_ui`. That rule is Story 14.6's (it touches `ZsControlCore`), and this story runs after 14.6; criteria 7
  and 8 rest on it.
- Decision: 2026-12-05 (Ralph) — D9's guard: a click on Restore to here within 500 ms after the rows moved under a
  resting pointer does nothing (criterion 21). It also covers the top of the list.
- Decision: 2026-12-05 (Ralph) — D8: a row whose target differs from a tracked remote's, with distances zero or
  unknown on both sides, shows jj log's `*` mark and the long state "differs from ‹remote›" (criterion 6).
- Decision: 2026-12-05 (Ralph) — D12: the focus goes back to the Show changes button that opened the view (criterion 12).
- Decision: 2026-12-05 (Ralph) — D15: a warn toast with the reason, like the toast that says an undo did nothing
  (`graph_toasts.dart:327-346`); the sheet has already closed (criterion 17).
- Decision: 2026-12-05 (Ralph) — D10 and D11 (widths of panel and inspector) moved to Story 14.47, with their open
  question and the Story 11.3 correction.
- Source conflict: the witness of D7 says "at 1000 px, pin Bookmarks". At 1000 px the pinned panel collapses only
  while the inspector is open: beside the 134 px minimap it needs 806 px, with neither 660 px
  (`shell_layout.dart:129-132`). Criteria 1 and 3 open the inspector.
- The stand-ins of this story (`FakeTimelineActions`, `RecordingGraphActions`, the demo panels of `shell_host.dart`)
  have no conformance test in `app/test/conformance/`, so C2's conformance case does not apply.
