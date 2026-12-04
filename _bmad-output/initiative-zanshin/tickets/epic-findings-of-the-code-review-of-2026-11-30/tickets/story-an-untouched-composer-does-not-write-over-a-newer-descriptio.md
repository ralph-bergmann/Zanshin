---
id: 32
type: story
title: "An untouched composer does not write over a newer description [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
after: [5]
refined: true
hitl: false
risk: low
---

# An untouched composer does not write over a newer description [fix] [UI]

## Description

*(Added 2026-12-04, Ralph — deferred by the closing run of Story 14.5, `plan-14-5-closing-run.md`.)*

**Motivation.** Story 14.5 and its closing run gave the describe form and the composer one rule (decision of 2026-12-04, Story 14.5's Notes): before writing an edited draft, they read the current description; when it changed, they show "The description changed since you opened this." with "Load new" and write nothing; a second press writes. A composer the user has not edited skips that read. Its Commit or Split sends the description of the last loaded entry as `-m`, so it can write that text over a newer description that another tool (an agent's `jj describe`) wrote and the graph has not loaded yet. `jj commit` without `-m` starts from the current description.

**Scope.**
1. Reproduce first: an untouched composer on `@`, a describe through the handle that the graph has not loaded yet, then Commit. One that does not reproduce is recorded with what was tried, and gets no fix (epic C1).
2. If it reproduces: an untouched composer follows the edited composer's rule (decision of 2026-12-04, Notes). Its Commit or Split first reads the current description; a newer one writes nothing, shows "The description changed since you opened this." with "Load new", and keeps the text shown; a second press writes the text shown.

**Non-goals.** The edited composer and the describe form (Story 14.5).

**Depends on.** 14.5.

**Witnesses.**
- A widget test against a real worker: an untouched composer presses Commit after a describe the graph has not loaded; nothing is written and the hint shows.

**Related:** 14.5.


## Requirements

The finding is reproduced first (C1). Two outcomes are valid: a fix with a witness seen failing before it (C2), or a record that it does not reproduce, with what was tried and no fix.

1. **The race is tried** (R5)
   **Given** an untouched composer on `@` against a real worker
   **When** another tool writes a newer description that the graph has not loaded, and the user presses Commit
   **Then** a widget test records whether the commit took the loaded description over the newer one

2. **No reproduction ends the story** (R5)
   **Given** the commit in criterion 1 does not write the loaded description over the newer one
   **When** the story ends
   **Then** `## Auto Run Result` names what was tried and that it did not reproduce
   **And** no product code changes

3. **An untouched composer writes nothing over a newer description** (R5; only if criterion 1 reproduces)
   **Given** an untouched composer whose change got a newer description the graph has not loaded
   **When** the user presses Commit, or Split
   **Then** the composer reads the current description first
   **And** jj writes nothing
   **And** the composer shows "The description changed since you opened this." with "Load new"
   **And** the composer's fields keep the text they showed

4. **A second press writes what is shown** (R5; only if criterion 1 reproduces)
   **Given** the hint of criterion 3 shows
   **When** the user presses Commit, or Split, again
   **Then** the new commit carries the text the fields show

5. **"Load new" loads the newer description** (R5; only if criterion 1 reproduces)
   **Given** the hint of criterion 3 shows
   **When** the user presses "Load new"
   **Then** the fields show the newer description
   **And** the hint goes

6. **An unchanged description writes at once** (R5)
   **Given** an untouched composer whose change's description did not change
   **When** the user presses Commit, or Split
   **Then** the commit runs on the first press
   **And** no hint shows

## Boundaries

- Must not change: an untouched composer that follows a newer description once the graph has loaded it (Story 14.5, criterion 4); the edited composer and the describe form.
- Not in this story: the describe form's Save.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-inspector-what-is-shown-is-what-is-sent-fix-ui.md (14.5, I3, decision of 2026-12-04)

## Notes

- Decision: 2026-12-04 (Ralph, refine of 14.32) — an untouched composer that finds a newer description on Commit or Split behaves like an edited one: it writes nothing, shows the hint with "Load new", and keeps the text shown; the next press writes. Claude had proposed writing the newer description at once, as `jj commit` without `-m` does.
