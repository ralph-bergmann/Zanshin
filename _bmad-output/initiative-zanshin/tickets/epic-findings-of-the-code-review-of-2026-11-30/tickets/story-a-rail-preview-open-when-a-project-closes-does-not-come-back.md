---
id: 33
type: story
title: "A rail preview open when a project closes does not come back in the next one [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [28]
refined: true
hitl: false
risk: low
---

# A rail preview open when a project closes does not come back in the next one [fix] [UI]

## Description

*(Added 2026-12-04, Ralph — deferred by the closing run of Story 14.28, `plan-14-28-closing-run.md`; a reviewer's report, not reproduced.)*

**Motivation.** After a project is closed with the Bookmarks rail preview open, `ShellController.previewId` stays `bookmarks` and its calm hold stays. The next project opened may then show the Bookmarks preview without a hover.

**Scope.**
1. Reproduce first: open the Bookmarks rail preview, close the project, open a project. One that does not reproduce is recorded with what was tried, and gets no fix (epic C1).
2. If it reproduces: closing or switching a project closes the rail preview, and the next project shows none until the user hovers a rail item.

**Non-goals.** The rail preview's look and its hover rules within one project.

**Depends on.** 14.28.

**Witnesses.**
- A widget test that closes the project with the rail preview open, opens a project and expects no `RailPreview`.

**Related:** 14.28, R19 (rail panels).


## Requirements

The finding is reproduced first (C1). Two outcomes are valid: a fix with a witness seen failing before it (C2), or a record that it does not reproduce, with what was tried and no fix.

1. **The close and the switch are tried** (R19)
   **Given** the Bookmarks rail preview is open
   **When** the project closes and a project opens, and in a second run the session switches to another project
   **Then** a widget test records for each run whether the new project shows a rail preview without a hover

2. **No reproduction ends the story** (R19)
   **Given** neither run of criterion 1 shows a rail preview without a hover
   **When** the story ends
   **Then** `## Auto Run Result` names what was tried and that it did not reproduce
   **And** no product code changes

3. **The next project starts without a preview** (R19; only if criterion 1 reproduces)
   **Given** a rail preview was open when its project closed or switched
   **When** the next project shows
   **Then** the shell shows no rail preview
   **And** the closed preview holds calm no longer

4. **Hovering still opens a preview** (R19; only if criterion 1 reproduces)
   **Given** the next project of criterion 3
   **When** the user hovers a rail item
   **Then** that item's preview opens as before

## Boundaries

- Must not change: the rail preview's look; its hover rules within one project.
- Not in this story: pinned panels and the flyout across a switch.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-switching-a-project-with-the-inspector-open-throws-no-assert.md (14.28)
- related — _bmad-output/initiative-zanshin/plan-14-28-closing-run.md, `deferred:` (the reviewer's probe)

## Notes

- The window's shell controller outlives a project: closing a project shows Projects and keeps the project window for the next open, so the preview state carries over (Claude, refine of 14.33; unconfirmed).
