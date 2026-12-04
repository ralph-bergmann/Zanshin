---
id: 5
type: story
title: "Inspector — what is shown is what is sent [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
after: []
refined: true
hitl: false
risk: low
---

# Inspector — what is shown is what is sent [fix] [UI]

## Description

*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Nine findings in the inspector, the diff and the search (report §2.3), and one of the second pass (N3, report §9.2). Most come from state kept twice: text controllers and model drafts.

**Scope.**
1. I1 (decision 14.a): copying several diff lines keeps the line breaks; in side by side only the side the selection started on is copied. The two tests that pin the joined text change with it.
2. I2: the composer stays blocked until an entry newer than the finished action has loaded.
3. I3 (decision of 2026-12-04, Notes): one source for the composer and describe text. A form the user has not edited takes a newer description; an edited one keeps the user's text and shows a hint with "Load new"; Save checks the current description first.
4. I7: a whole-file pick is sent as an exact-file fileset (`root-file:`), not as a prefix.
5. I4, I6 (decision of 2026-12-04, Notes): the squash plan's own snapshot operation does not close the squash form; the squash stays bound to the change it was started on. I5: the Viewed toggle is off while another file's diff is shown. I8: `opened` is cleared with `gaps`. I9: `/` does not fire on `?`.
6. N3: in side by side, the line menu on the left half of a line opened from an unchanged gap carries that line's number. `_SideCell` finds its source among the rows shown, not only in `hunk.lines`.
7. T13 (a reviewer's report; reproduce first): a gap read that returns fewer lines than asked, or none, does not leave an opened gap without lines. The test's gap read can return fewer lines, as the real read does at the end of a file.
8. P1: the describe form's footer and its Save tooltip show the command with the short id, as the squash form in the same footer does (decision 16.35). Today they are built from the full key (`graph_inspector.dart:3197-3198`), and the test expects that (`graph_inspector_test.dart:1717`, `:1720`; T36).
9. Two reports of a reviewer on I2 and I3; they guide "reproduce first" (P5, P6). I2: commit then commit did not show in the code; after a split on `@` the button reads "Commit all" and is enabled until the new layout lands. I3: describing `@` through its title leaves the composer's fields on the old text, and a describe form that stays open over a reload keeps its old prefill, so Save writes it over the newer description.
10. T37 (decision 14.i): the conflict glyph of a file or folder row and the Conflict flag in the inspector's header use `colors.conflict`, as the design system's card does (`content.css:31`); today they use `colors.warn` (`inspector_file_row.dart:197`, `inspector_folder_row.dart:149`, `graph_inspector.dart:2767`). The tests that expect `warn` change (`graph_inspector_test.dart:4853`, `:4884`), and Story 10.51 item 4 gets a dated note.
11. The stand-ins of the inspector tests (T44, T45): after a commit or split the action stand-in reports the new working copy and the layout changes, both count operations with one counter, and the squash plan can be held and writes its snapshot operation.

**Non-goals.** Splitting `graph_inspector.dart` (14.13). The non-lazy diff body (in the ledger).

**Depends on.** Nothing.

**Witnesses.**
- A test per item; for I7 a change that deletes `foo` and adds `foo/a.txt`.
- I1: the two tests that expect the joined text (`inspector_diff_view_test.dart:2739-2757`, `:2885`; T1) expect the line breaks and one side.
- I7: the tests that expect `root:<path>` change in `graph_inspector_test.dart`, `graph_actions_test.dart`, `graph_drag_test.dart` and `graph_toasts_test.dart` (T32). The form comes from Story 10.48's witnesses; they get a dated note.
- I4: "a new operation closes the squash form" (`graph_inspector_test.dart:5014-5028`; T33) changes with the narrower rule.
- N3: side by side, a secondary tap on the left half of a line opened from a gap. Today's tests right-click lines of a hunk only (`graph_inspector_test.dart:6391-6448`).
- Marionette: copy from a unified and a side-by-side diff and compare the clipboard.

**Related:** 14.13.


## Requirements

Each finding is reproduced first (C1); its witness is a widget or view-model test seen failing before
the change (C2). A finding that does not reproduce gets no fix: the plan's `## Auto Run Result` names it
with the reason. Fixtures come from the fixture repository of 14.24, where key, change id and commit id
differ.

1. **Copied diff lines keep their line breaks** (R5, I1, decision 14.a)
   **Given** a selection over several lines of a unified diff
   **When** the user copies it
   **Then** the clipboard holds the lines joined by line breaks
   **And** the two tests that expect the joined text (T1) expect the line breaks

2. **Side by side copies one side** (R5, I1, decision 14.a)
   **Given** a selection in a side-by-side diff that started on one side
   **When** the user copies it
   **Then** the clipboard holds only the lines of that side, joined by line breaks

3. **The composer waits for the new entry** (R5, I2, P5)
   **Given** a commit or a split on `@` has finished
   **When** the entry of the new working copy has not loaded yet
   **Then** the composer's button is disabled
   **And** it enables only once an entry newer than the finished action has loaded

4. **An untouched form follows the description** (R5, I3, P6)
   **Given** the describe form or the composer is open and the user has not edited it
   **When** the change's description changes (a reload, a describe through the title, another tool's `jj describe`)
   **Then** the fields show the new description
   **And** Save sends what the fields show

5. **An edited form keeps the user's text and says so** (R5, I3, P6, decision of 2026-12-04)
   **Given** the user has edited the describe form or the composer
   **When** the change's description changes
   **Then** the fields keep the user's text
   **And** the form shows a `ZsCallout` "The description changed since you opened this." with a button "Load new"
   **And** "Load new" puts the new description into the fields

6. **Save does not write over a newer description unasked** (R5, I3, P6, decision of 2026-12-04)
   **Given** an edited form whose description changed after the form last saw it, unnoticed so far
   **When** the user saves
   **Then** nothing is written and the form shows the hint of criterion 5
   **And** a second Save writes the user's text

7. **A whole-file pick names exactly that file** (R5, I7)
   **Given** a change that deletes the file `foo` and adds `foo/a.txt`
   **When** the user picks the whole file `foo` and runs any verb that sends whole files
   **Then** the command carries `root-file:foo`
   **And** `foo/a.txt` is untouched, shown against a real worker
   **And** the tests that expect `root:<path>` (T32) expect `root-file:<path>`

8. **The squash plan's own snapshot keeps the form open** (R5, I4, T33)
   **Given** a working copy with unsaved changes
   **When** the user squashes a change whose squash needs a combined description
   **Then** the squash form stays open after the plan read's snapshot operation
   **And** an operation that lands after the form opened still closes it

9. **A squash stays on the change it was started on** (R5, I6, decision of 2026-12-04)
   **Given** the user squashes change A and selects change B while the plan read runs
   **When** the plan needs no combined description
   **Then** the squash of A runs
   **And** B stays selected

10. **A squash form opens on its own change** (R5, I6, decision of 2026-12-04)
    **Given** the user squashes change A and selects change B while the plan read runs
    **When** the plan needs a combined description
    **Then** A is selected again and the squash form opens for A

11. **Viewed acts on the file shown** (R5, I5)
    **Given** the diff of file X is shown and the diff of file Y is loading
    **When** the user looks at the Viewed toggle
    **Then** it is disabled until Y's diff is shown

12. **Opened gaps go with their diff** (R5, I8)
    **Given** an opened whitespace gap in the diff of a file
    **When** the diff of that file changes
    **Then** no gap is shown opened

13. **`?` does not open the search** (R5, I9)
    **Given** a keyboard layout where `?` reports the slash key
    **When** the user types `?`
    **Then** the search does not open
    **And** `/` still opens it

14. **The left half of a line from a gap carries its number** (R5, N3)
    **Given** a side-by-side diff with a line opened from an unchanged gap
    **When** the user right-clicks the left half of that line
    **Then** the line menu carries that line's number

15. **A short gap read leaves no empty opened gap** (R5, T13; reproduce first)
    **Given** a gap read that returns fewer lines than asked, or none, as the real read does at the end of a file
    **When** the user opens the gap
    **Then** the gap shows the lines it got, or stays closed with its count unchanged

16. **The describe footer shows the short id** (R5, P1, decision 16.35)
    **Given** the describe form is open
    **When** the footer and the Save tooltip show the command
    **Then** they name the change by its short id, as the squash form does
    **And** the test that expects the full key (T36) expects the short id

17. **Conflicts use the conflict colour** (R5, T37, decision 14.i)
    **Given** a file row, a folder row or the inspector's header with a conflict
    **When** it is shown
    **Then** its glyph or Conflict flag uses `colors.conflict`
    **And** the tests that expect `warn` expect `conflict`

18. **The stand-ins act like the real worker** (R5, T44, T45)
    **Given** the inspector tests' action stand-in and squash plan stand-in
    **When** a commit or split runs, or a squash plan is read on a dirty working copy
    **Then** the action stand-in reports the new working copy and a changed layout
    **And** actions and plans count operations with one counter
    **And** the squash plan can be held and writes its snapshot operation

19. **Copy works in the running app** (R5, I1)
    **Given** the app in Marionette
    **When** lines are copied from a unified and from a side-by-side diff
    **Then** the clipboard matches criteria 1 and 2

## Boundaries

- Must not change: what a form saves when its description did not change underneath it.
- Must not change: what a squash does when the selection stays.
- Not in this story: splitting `graph_inspector.dart` (14.13); the non-lazy diff body.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only; publishing to claude.ai is Ralph's.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.3, §9.2 (N3), §11.4 (T1, T13), §12.2 to §12.6 (T32, T33, T36, T37, T44, T45, P1, P5, P6)
- design system — _bmad-output/implementation-artifacts/design_system/components/surfaces/Callout.jsx
- decision — the epic's Notes, 14.a and 14.i

## Notes

- Decision: 2026-12-04 — I3/P6 (Ralph): an untouched form follows a newer description; an edited form keeps the user's text and shows "The description changed since you opened this." with "Load new" in a `ZsCallout`; Save first reads the current description and, when it differs, shows the hint instead of writing; a second Save writes. The story adds the hint to the DS card in the repo; Ralph reviews it after the loop.
- Decision: 2026-12-04 — I6 (Ralph): a squash stays bound to the change it was started on. With no combined description it runs and the newer selection stays; with one, its change is selected again and the form opens. While it runs, the existing pending state (cards marked, actions off, reread after the operation) is enough; no new text.
- Decision: 2026-12-04 — Stories 10.48 and 10.51 exist only in tag `v6-final`; criteria 7 and 17 are their dated corrections, and no archived file is edited (Claude, refine of 14.5, as in 14.4).
- Line numbers in the Description are from 2026-11-30 and have moved: on 2026-12-04 the header's Conflict flag is at `graph_inspector.dart:2865`, the describe footer's command at `:3296`, and `_SideCell`'s lookup at `inspector_diff_hunk.dart:1265`.
