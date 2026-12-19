---
id: 137
type: bug
title: "Moving a bookmark backwards says so before it happens, everywhere and to VoiceOver [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R17, R19]
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/menus/ref-sheets.card.html
  - _bmad-output/implementation-artifacts/design_system/components/overlays/DragGhost.prompt.md
after: []
refined: true
hitl: false
risk: medium
severity: P2
---

# Moving a bookmark backwards says so before it happens, everywhere and to VoiceOver [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — found while the new reviewers of the story loop were tried on old changes.)*

Since jj 0.48 a bookmark moves backwards or sideways without a flag, and the commits it leaves are no longer on it. So
Zanshin must say it before. Dragging a bookmark does. "Move to…" in a bookmark's menu says it only afterwards, in the
toast. The move picker ("Move existing here…") says it with one word, and explains it only in a tooltip that neither the
keyboard nor VoiceOver reaches.

## Reproduction

Read in the code, not tried in the app.

1. "Move to…": open the menu of a bookmark, choose Move to…, type `@--` or another revision behind the bookmark.
   - **Observed:** The popover says nothing. After Move, the toast says that the bookmark moved backwards.
   - **Expected:** The popover says it before Move.
2. Move picker: choose "Move existing here…" on a change behind a bookmark. Go to that bookmark with ↓, with VoiceOver on.
   - **Observed:** The row shows "backwards". VoiceOver does not name the row or the direction.
   - **Expected:** VoiceOver names the row, its direction and what that means.

## Cause Hypothesis

- Item 1: the popover for a typed text hands the text to jj without asking where it leads.
- Item 2: the explanation is the tooltip of a pill, and a pill is no control. The field does not name the row that the
  keyboard is on.

## Acceptance Criteria

"The warning" is the drag's sentence: "The bookmark leaves commits behind." When a change left behind is also on a remote
bookmark that this one tracks, "A push takes them off the remote’s bookmark too." follows.

"The answer" is what jj says about where the typed revision lies.

**"Move to…"**

- **BUG-01 — Warning:** WHEN the typed revision lies behind or beside the bookmark, the popover shall show the warning
  below the field.
- **BUG-02 — Gone again:** WHEN the text changes, the popover shall remove the warning until the answer for the new text
  is there.
- **BUG-03 — Forward:** IF the move is forward, changes nothing, or the check gives no answer, THEN the popover shall show
  no warning.
- **BUG-04 — Early confirm:** IF the user confirms before the answer is there, THEN the popover shall hold the move until
  the answer.
- **BUG-05 — After the warning:** WHEN the user confirms while the warning shows, the bookmark shall move.
- **BUG-06 — VoiceOver:** WHEN the warning appears, the popover shall announce it to VoiceOver.
- **BUG-13 — Held move, warning:** IF the answer to a held move is a warning, THEN the popover shall show it and not move.
- **BUG-14 — Held move, no warning:** IF a held move gets no warning or no answer, THEN the popover shall run it.

**The move picker**

- **BUG-07 — Warning:** WHILE the row under the keyboard moves backwards or sideways, the picker shall show the warning
  below the list.
- **BUG-08 — VoiceOver, row:** WHEN the keyboard moves to a row, the picker shall announce the bookmark's name, with
  *backwards* or *sideways* where the row shows it.
- **BUG-09 — VoiceOver, warning:** WHEN the warning appears, the picker shall announce it to VoiceOver.

**Rules and proof**

- **BUG-10 — Card:** The card `ref-sheets.card.html` shall show both warnings.
- **BUG-15 — Rule:** "Hints" in the design rules shall say that the ref popovers show the warning as a sentence, and that
  a confirm before the answer waits for it.
- **BUG-11 — Regression tests:** New tests shall fail without the fix and pass with it, for BUG-01, BUG-04 to BUG-09,
  BUG-13 and BUG-14.
- **BUG-12 — No-change proof:** IF a reproduction passes on today's code, THEN the implementer shall record the proof
  under `## Auto Run Result`.

## Invariants & Boundaries

- Must not change: jj decides what a typed text means and whether the move runs. The app never refuses a move that jj
  accepts.
- Must not change: the pill with the word *backwards* or *sideways* in the picker's rows.
- Must not change: the popovers for creating and renaming. The picker for tags changes only in that it announces its row.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | A revision behind the bookmark, then one ahead | The warning, then none, also while the second answer is out | Widget test, seen failing first |
| BUG-01 | A revision beside the bookmark | The warning | Widget test, seen failing first |
| BUG-01 | A revision behind it, a change left behind is on the tracked remote bookmark | Both sentences | Widget test |
| BUG-03 | The bookmark's own change; a text jj cannot read; the check fails | No warning | Widget test |
| BUG-04, 05, 13 | Confirm before the answer; then again | No move and the warning; then the move | Widget test, seen failing first |
| BUG-14 | Confirm before the answer: forward; check fails | One confirm, the move runs | Widget test |
| BUG-01, 03 | `@-`, another bookmark's name, a short change ID as the graph shows it, typed against a real worker | The same direction as in jj's own warning | Conformance test |
| BUG-06, 09 | The warning appears | The announcement is sent | Widget test, seen failing first |
| BUG-07, 08 | ↓ to a row that moves backwards, then to one that moves forward | The warning below the list and the announcement with "backwards", then no warning and only the name | Widget test, seen failing first |

Verify: the catalogue gets a use case "Move to…, backwards". Both popovers show the warning as in the design card, in
light and in dark.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R17 and R19
- related — 14.133 (the drag's sentence), 14.46 (jj 0.48 moves without a flag)
- design — _bmad-output/implementation-artifacts/design_system/components/menus/ref-sheets.card.html; DragGhost.prompt.md,
  the line under the command; _bmad-output/implementation-artifacts/design_system/readme.md, "CONTENT FUNDAMENTALS",
  "Hints"

## Notes

- Decision: 2026-12-18 (Ralph) — one ticket for the two items.
- Decision: 2026-12-19 (Ralph, mock-up) — the warning is the drag's sentence, in `--warn`, below the field in "Move to…" and
  below the list in the picker, where the warning for a published tag stands today. It does not name the direction.
- Decision: 2026-12-19 (Ralph) — a confirm before the answer waits for it and shows the warning first, as for a tag. It is
  no exception to "Local edits never ask" (`ConfirmDialog.prompt.md`): no dialog opens.
- Decision: 2026-12-19 (Ralph, after the build) — the closing run changed "Create tag here…" and the picker for tags beyond
  the third boundary, and that stays: the confirm button is busy while a confirm waits for jj, and both ask jj again when
  the repository changes.
- Item 1, code: `localRow` in `app/lib/src/features/graph/graph_card_menu.dart` makes a `GraphNameRequest` whose action is
  `GraphBookmarkMove`. `graph_name_sheet.dart` checks no direction.
- Item 2, code: `_MoveRow`, `_WarnPill` and `_MoveField` in `app/lib/src/features/graph/graph_move_sheet.dart`.
- No change in Rust, the schema or the FFI. Typed text: `opLog(limit: 1)` (snapshot, newest operation), then
  `findChanges(operation, text, limit: 2, shortPrefixes: logDefaults().shortPrefixes)`. Exactly one entry: its commit ID
  goes to `dropActions`. jj resolves and plans, no step of a verb runs in Dart (AD-2, AD-8). With empty short prefixes a
  short ID copied from the graph can be ambiguous: the popover would be silent while Move resolves the ID. Known limit:
  `findChanges` reads the config scope of `jj log`, not of `jj bookmark move`.
- The second sentence: `RepoGraphDrops.pushLeavesBehind` in `graph_drag.dart` knows when it is true. The picker can call it
  with its target key, "Move to…" only with the resolved commit ID. Each call costs a snapshot and two searches, so the
  picker asks only for the row under the keyboard. The stand-ins in `graph_card_menu_test.dart` and
  `graph_move_sheet_test.dart` fail on this call and need the real rule.
- Reuse: `graphBookmarkMoveCheck` in `graph_card_menu.dart` answers the direction through `RepoHandle.dropActions`.
  `GraphDropRow.warning` in `graph_drag.dart` has the two sentences. `GraphUnsignedNotice` is the pattern for a line that a
  first confirm waits for.
- VoiceOver: announce as the drag does (`_announceBackwards` in `graph_canvas.dart`, `SemanticsService.sendAnnouncement`).
  Flutter's macOS bridge passes on neither hints nor live regions (`accessibility_bridge.cc`, read at 5a1b24f9ad9), so a
  widget test on them would pass while VoiceOver stays silent. One check by ear is left for Ralph.
- The same rule elsewhere: `GraphBookmarkMove` is made only by the drag, the picker and "Move to…". The search, "New
  change here" and the menu bar move no bookmark. The Push window names the direction in its rows.
