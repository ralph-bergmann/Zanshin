---
id: 73
type: story
title: "Leaving no longer pretends to stop the Push window's dry runs [refactor]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [71]
refined: true
hitl: false
risk: low
---

# Leaving no longer pretends to stop the Push window's dry runs [refactor]

## Description

*(Added 2026-12-09, Ralph — from the story loop of 14.27, 14.71 and 14.26.)*

Leaving a project sends a cancel to the Push window's dry runs, and the docs of the sync model and the Push window
say leaving stops them. It does not: a cancelled dry run still answers its plan, because the push reads the cancel
only after the dry run has returned (found by the closing run of Story 14.71; a Rust test pins it). The cancel and
the claim go; what the user sees does not change.

## Requirements

1. **Leaving sends no cancel to a dry run** (R3, C5)
   **Given** an open Push window whose dry runs still wait for the remote
   **When** the project is about to be left
   **Then** no cancel goes to any of the Push window's dry runs
   **And** the read-only checks stop as today

2. **The Push window stays as it was** (R3, C5)
   **Given** the leave was refused and the Push window stays open
   **When** its dry runs answer
   **Then** Push is enabled as before, with no check error and no plan error

3. **A push from the Push window runs on** (R3)
   **Given** a push from the Push window that still runs
   **When** the project is about to be left
   **Then** no cancel goes to it, and it ends with its result

4. **The docs say what leaving does** (R3)
   **Given** the docs of the sync model and the Push window
   **When** this story is done
   **Then** they say that leaving does nothing to a dry run and its plan arrives as usual
   **And** no doc names a call that cancels the dry runs on leaving

## Boundaries

- Must not change: what leaving does to the read-only checks, a fetch or a push; the leave sheet of Story 14.71.
- Non-goal: making a dry run cancellable.
- Tests change only where the removed cancel is named (epic C5): the test "stops the open sheet's dry runs; its push
  runs on" in the sync model tests gets a name that says the dry runs run on, and checks that no cancel goes out.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C5
- related — 14.71

## Notes

- Decided (Ralph, 2026-12-09): remove both, rather than keep them for a later real cancel or only reword the docs.
- What is there: `cancelDryRuns` in the Push window's model and its call in `_cancelChecks` of the sync model (app/lib/src/features/sync/); the Rust test `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan` pins that a cancelled dry run answers.
- Witnesses: none beyond the changed test; the story changes no behaviour the user sees (epic C5).
