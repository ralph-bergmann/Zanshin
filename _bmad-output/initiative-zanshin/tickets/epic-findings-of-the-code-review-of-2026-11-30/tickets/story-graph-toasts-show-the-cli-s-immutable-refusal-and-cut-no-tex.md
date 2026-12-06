---
id: 51
type: story
title: "Graph toasts show the CLI's immutable refusal and cut no text [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R17]
after: []
refined: true
hitl: false
risk: medium
---

# Graph toasts show the CLI's immutable refusal and cut no text [fix] [UI]

## Description

*(Added 2026-12-06, Ralph — deferred by Story 14.50's closing run.)*

**Motivation.** Three gaps in the graph's toasts:
- The refusal of an immutable commit starts with the bare, full commit id. The CLI says "Commit {12 digits} is immutable", or "The root commit {12 digits} is immutable" (`cli/src/cli_util.rs:2739-2741` @ v0.48.0). `map_mutate_err` (`crates/zanshin-ffi/src/repo.rs`) sends only the commit id as `context`, and `_refusal` (`graph_toasts.dart`) shows it as it is. The app's test stand-ins and the catalogue sample say "Commit 1234 is immutable", which the worker never sends.
- A warning of several lines shows only its first line when the toast's own text has one line (`_successEntry`, `_warningsEntry`).
- A refusal without a line break that is wider than the toast is cut, and nothing shows the rest (`_maxLines`, `_refusalEntry`).

**Scope.**
1. The refusal of an immutable commit starts with the CLI's sentence, for the root commit too. The stand-ins and the catalogue sample send what the worker sends.
2. A warning of several lines shows every line.
3. The whole text of a wide refusal can be read.

**Witnesses.**
- A real-worker test: an edit of an immutable commit and one of the root commit; the toast's first line is the CLI's. Seen failing before the change.
- Widget tests that read the painted lines of a warning of several lines and of a wide refusal. Seen failing before the change.

**Non-goals.** When a toast hides by itself: Ralph wants one rule for all toasts, after a design round (Notes).

**Related:** 14.50.


## Requirements

All three gaps are reproduced first (C1). The CLI reference is `cli/src/cli_util.rs:2739-2766` @ v0.48.0.

1. **An immutable commit's refusal starts with the CLI's sentence** (R17, C3)
   **Given** an immutable commit that is not the root commit
   **When** the user runs a verb that would rewrite it
   **Then** the toast's first line is "Commit {first 12 digits of the commit id} is immutable"
   **And** the CLI's hints follow, one per line, as today

2. **The root commit's refusal is the CLI's** (R17, C3)
   **Given** the root commit
   **When** the user runs a verb that would rewrite it
   **Then** the toast reads "The root commit {first 12 digits} is immutable", without hints

3. **The stand-ins say what the worker says** (C2)
   **Given** the app's test stand-ins and the catalogue's toast sample for `jj.immutable`
   **When** they are compared with the worker's reply
   **Then** they carry the same fields in the same form

4. **A warning of several lines shows every line** (R17)
   **Given** a success or a warnings toast whose own text has one line, and a jj warning of several lines
   **When** the toast shows
   **Then** every line of the warning is painted

5. **A wide refusal wraps** (R17)
   **Given** a refusal without a line break that is wider than the toast
   **When** the toast shows
   **Then** it wraps and its whole text is painted, up to the toast's limit of 12 lines

## Boundaries

- Must not change: when a toast hides (Story 14.54), the toast's width, the limit of 12 lines, and the one line of a
  success text without a line break.
- Not in this story: a text longer than 12 lines. Story 14.54's list shows it in full.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-06): make a ticket. The CLI's wording is decided (Ralph, 2026-10-23).
- Ralph, 2026-12-06, on whether a refusal of several lines stays until it is closed: not decided. He doubts that a user understands when a toast goes by itself and when it must be closed, and wants something uniform; he is also considering a list of all notifications behind a bell on the left. Not part of this story.
- Decided since (Ralph, 2026-12-06): every toast goes by itself and a bell bottom left keeps every message; that is Story 14.54.
- Decision: 2026-12-06 (Ralph) — a wide refusal wraps, within the 12 lines. Criteria 1–5 approved.
