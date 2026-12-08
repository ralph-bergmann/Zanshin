---
id: 63
type: story
title: "A broken revset shows where it stands: Settings refuses it, the card for revsets.log names the file, a stored search leaves no blank graph [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R1, R4, R20]
after: []
refined: true
hitl: false
risk: medium
---

# A broken revset shows where it stands: Settings refuses it, the card for revsets.log names the file, a stored search leaves no blank graph [fix] [UI]

## Description


*(Added 2026-12-08, Ralph — deferred by the closing run of Story 14.55.)*

**Motivation.** Three gaps around a revset that jj cannot use:
- **Settings.** It accepts and saves a custom `trunk()` or `immutable_heads()` that fails only on evaluation, such as `exactly(none(), 1)`. For `immutable_heads()` the graph then shows its error card. `SettingsViewModel.revsetError` (`app/lib/src/features/settings/settings_view_model.dart`) checks with `revsetCounts(..., cap: 0)`, which parses and resolves but does not evaluate. Found by reading the code, not run.
- **`revsets.log`.** The graph's error card for a broken `revsets.log` names neither the setting nor its file and has no "Open config file". The error carries no `ConfigFault` (`crates/zanshin-jj/src/graph.rs`). For `exactly(none(), 1)` nothing on the card mentions `revsets.log`. A broken `immutable_heads()` does name its setting and file.
- **Stored search.** A stored search that fails on the first load leaves the graph blank, without a message, until the user opens the search field. With a search, `GraphViewModel._fail` (`app/lib/src/features/graph/graph_view_model.dart`) sets only `revsetError` for a parse or resolution error, and only the search field's popup shows that. Found by reading the code, not run.

**Scope.**
1. Reproduce the first and the third gap first. One that does not reproduce is recorded with its reason and not fixed.
2. Settings refuses a custom `trunk()` or `immutable_heads()` that fails on evaluation, with jj's reason at the field, and does not save it.
3. The card for a broken `revsets.log` names the setting and its file and has "Open config file": for a text that does not parse, a missing name and a failure on evaluation.
4. A stored search that fails on the first load shows its error without a click.

**For the refine.**
- Item 4: where the error shows, and how the user gets from there to a working graph. An error in the user's own search belongs to the search field (Story 14.55).
- Item 3: what the card says when `revsets.log` calls an alias that is the broken part. Story 14.55 has a rule for aliases below `immutable_heads()`.

**Witnesses.**
- Item 2: a widget test that types the revset into the field and reads the field, and a real-worker test that the check fails on evaluation.
- Item 3: real-worker tests, one per kind of failure: the reply names `revsets.log` and its file.
- Item 4: a widget test that loads the graph for the first time with a failing stored search.
- Each is seen failing before the change.

**Non-goals.** Which actions are off while the graph's error card stands: all, Undo included, as Story 14.52 decided. Picking `all()` in the search menu leads out. The look of the card.

**Related:** 14.20, 14.52, 14.55.


## Requirements

The faults of criteria 1 and 4 are reproduced first (C1). One that does not reproduce is recorded with its reason and not
fixed.

1. **Settings refuses a revset that fails on evaluation** (R20)
   **Given** a custom `trunk()` or `immutable_heads()` in Settings that parses and resolves but fails while jj evaluates
   it, such as `exactly(none(), 1)`
   **When** the user confirms the field
   **Then** the field shows jj's reason, as it does for a text that does not parse
   **And** nothing is saved

2. **The card for `revsets.log` names the setting and the file** (R1)
   **Given** a `revsets.log` set in a config file that does not parse, names something that does not exist, or fails on
   evaluation
   **When** the graph's load fails because of it
   **Then** the card names `revsets.log` and its file, and has "Open config file", as the card of a broken
   `immutable_heads()` does
   **And** for a file Zanshin does not edit it shows the path without that button

3. **An alias below `revsets.log`** (R1)
   **Given** a `revsets.log` that reaches the fault through one or more aliases
   **When** the graph's load fails because of it
   **Then** the rule of Story 14.55 holds: the card names the alias whose own text holds the fault, or the nearest one
   above it that the user set, and its file
   **And** a failure on evaluation names `revsets.log` itself

4. **A stored search that fails on the first load shows a card** (R4)
   **Given** a stored search or jj log configuration that does not parse, does not resolve or fails on evaluation
   **When** the graph loads with it and shows no graph yet
   **Then** the error card shows without a click, with the title "This search fails", the search's text and jj's reason
   **And** its buttons are "all()" and, as the primary one, "Edit search"; it has no "Retry"

5. **The way out of that card** (R4)
   **Given** that card
   **When** the user presses "all()"
   **Then** the graph shows `all()`, and the stored search is not deleted
   **And** "Edit search" opens the search field with the search's text, or the jj log Configurations window at the
   configuration when the stored search is one

6. **A search over a graph keeps its error in the field** (R4)
   **Given** a graph that already shows changes
   **When** a search the user enters fails
   **Then** the last graph stays, and the error shows in the search field, as today

## Boundaries

- Must not change: jj's messages, which errors jj reports, the look of the card, and which actions are off while it
  stands (Story 14.52).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-08): make one ticket for these three.
- Decision: 2026-12-08 (Ralph) — a stored search that fails on the first load shows the graph's error card, with "all()"
  and "Edit search". No "Retry": the search is still the same. This narrows the rule of Story 14.55 that the error of the
  user's own search stays in the search field: it holds once a graph shows. Criteria 1–6 approved.
