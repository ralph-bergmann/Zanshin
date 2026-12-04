---
id: 34
type: story
title: "Copying a changed line of a unified diff gives a line of the file [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
after: [5]
refined: true
hitl: false
risk: low
---

# Copying a changed line of a unified diff gives a line of the file [fix] [UI]

## Description

*(Added 2026-12-04, Ralph — found in the Marionette check of Story 14.5.)*

**Motivation.** Story 14.5 made copied diff lines keep their line breaks (decision 14.a). In the running app, copying a changed line from the unified diff, where the word diff shows the old and the new text in one row, puts both texts run together on the clipboard: `line three` changed to `line THREE` copies as `line threeTHREE`. That line is in neither version of the file.

**Scope.**
1. Reproduce first in a widget test: select a changed row of a unified word diff and copy it. One that does not reproduce is recorded with what was tried, and gets no fix (epic C1).
2. If it reproduces: a shared row copies as its old line and its new line, each on its own line (decision of 2026-12-04, Notes) — the text that Settings › General › Diffs › Inline changes "Never" copies from its two rows.
3. In side by side, the selection highlight shows only on the side that is copied (decision of 2026-12-04).

**Non-goals.** The unified layout: a changed line stays one shared row as jj draws it; "Never" already shows two rows. Horizontal scrolling per side (its own ticket, 14.35).

**Depends on.** 14.5.

**Witnesses.**
- A widget test that copies a shared row of a unified diff and expects the old and the new line.
- A widget test that selects in side by side from the left side and reads that the right side shows no selection.
- For Ralph after the loop: the same copy in the running app, then the clipboard.

**Related:** 14.5 (I1, decision 14.a).


## Requirements

The finding is reproduced first (C1). Two outcomes are valid: a fix with a witness seen failing before it (C2), or a record that it does not reproduce, with what was tried and no fix.

1. **The copy is tried** (R5)
   **Given** a unified diff whose changed line shows as one shared row, with Inline changes at jj's default
   **When** a selection covering that row is copied
   **Then** a widget test records the clipboard's text

2. **No reproduction ends the story** (R5)
   **Given** the clipboard of criterion 1 holds the old and the new line apart
   **When** the story ends
   **Then** `## Auto Run Result` names what was tried and that it did not reproduce
   **And** no product code changes

3. **A shared row copies as an old and a new line** (R5; only if criterion 1 reproduces)
   **Given** a selection covering a shared row in which `line three` became `line THREE`
   **When** the user copies it
   **Then** the clipboard holds `line three` and `line THREE`, each on its own line, old first

4. **The copy matches the two-row layout** (R5; only if criterion 1 reproduces)
   **Given** the same change once with Inline changes at jj's default and once at "Never"
   **When** a selection covering the change is copied in each
   **Then** both clipboards hold the same text

5. **Side by side highlights only the copied side** (R5)
   **Given** a selection in a side-by-side diff that started on one side
   **When** the selection spans rows that have text on both sides
   **Then** only the side the selection started on shows the selection highlight

## Boundaries

- Must not change: how unchanged, added and removed rows copy; side-by-side copy (Story 14.5, criterion 2); the unified layout.
- Not in this story: a selection that covers part of a shared row; horizontal scrolling per side (14.35).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-inspector-what-is-shown-is-what-is-sent-fix-ui.md (14.5, I1, decision 14.a)
- design — _bmad-output/implementation-artifacts/design_system/components/content/DiffView.jsx (jj's color-words rows: "~" a changed line holding both sides' words)

## Notes

- Decision: 2026-12-04 (Ralph, refine of 14.34) — a shared row of the unified diff copies as its old line and its new line, each on its own line. Two rows in the layout already exist as Inline changes "Never" (jj's `diff.color-words.max-inline-alternation = 0`); the default stays jj's.
- Decision: 2026-12-04 (Ralph, refine of 14.34) — the side-by-side selection highlight shows only on the copied side (seen in the Marionette check of Story 14.5: it also showed on the right column).
- Decision: 2026-12-04 (Ralph, refine of 14.34) — horizontal scrolling per side in side by side is its own ticket (14.35), a toggle as IntelliJ's "Synchronize Scrolling": together by default.
