---
id: 28
type: story
title: "Switching a project with the inspector open throws no assertion [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: low
---

# Switching a project with the inspector open throws no assertion [fix] [UI]

## Description

*(Added 2026-12-02, Ralph — found in the running app after the story loop 14.3/14.18/14.20.)*

**Motivation.** In the debug app, switching projects with the inspector open threw `'_dependents.isEmpty': is not true` (`InheritedElement.debugDeactivated`) while the old inspector's `ZsPresence` (its `TweenAnimationBuilder`) was torn down. The inspector area showed Flutter's red error box, and closing the window drew it once more. A second try did not reproduce it.

**Scope.**
1. Reproduce first: open the inspector on a change, switch to another project from the project menu, with and without a fetch running. One that does not reproduce is recorded with what was tried, and gets no fix (epic C1).
2. If it reproduces: the switch tears the inspector down without the assertion, and no error box shows.

**Non-goals.** Release builds, where the assertion does not run.

**Depends on.** Nothing.

**Witnesses.**
- A widget test that switches the session's repository with the inspector open and expects no framework error.
- Marionette: the switch above, then `get_runtime_errors` is empty.

**Related:** 14.3 (A1, A6).


## Requirements

The finding is reproduced first (C1). Two outcomes are valid: a fix with a witness seen failing before
it (C2), or a record that it does not reproduce, with what was tried and no fix.

1. **The switch is tried as Ralph met it** (R3)
   **Given** the app with the inspector open on a change
   **When** the user switches to another project from the project menu, once with a fetch running and once without
   **Then** the plan's verification notes record, for each run, whether the assertion `'_dependents.isEmpty'` or an error box showed
   **And** the same switch runs in a widget test that switches the session's repository with the inspector open

2. **No reproduction ends the story** (R3)
   **Given** neither the widget test nor the running app shows the assertion
   **When** the story ends
   **Then** `## Auto Run Result` names what was tried and that it did not reproduce
   **And** no product code changes

3. **The switch throws no assertion** (R3; only if criterion 1 reproduces)
   **Given** the inspector open on a change
   **When** the session switches to another repository, with or without a fetch running
   **Then** the widget test sees no framework error
   **And** the inspector area shows no error box

4. **Closing the window after the switch throws nothing** (R3; only if criterion 1 reproduces)
   **Given** a switch with the inspector open has happened
   **When** the window closes
   **Then** no framework error is reported

5. **The running app agrees** (R3; only if criterion 1 reproduces)
   **Given** the debug app in Marionette with the inspector open
   **When** the switch of criterion 1 runs
   **Then** `get_runtime_errors` is empty

## Boundaries

- Must not change: what the inspector shows for the new project after the switch.
- Not in this story: release builds, where the assertion does not run; the network waits of closing and switching (14.3, A1).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-closing-a-project-cloning-and-the-menu-do-not-wait-on-the-ne.md (14.3, A1, A6)

## Notes

- Cause hypothesis (unconfirmed, Claude, refine of 14.28): while the old inspector's `ZsPresence` plays its exit, an element under it still depends on an inherited widget that the switch deactivates in the same frame, for example a scope keyed by the repository.
- Order: after 14.5, which changes the inspector (`next-stories.md`).
