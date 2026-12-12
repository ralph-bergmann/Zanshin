---
id: 85
type: story
title: "The inspector composer's Commit and Split button follows the default-button rule [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: [76]
refined: true
hitl: false
risk: low
---

# The inspector composer's Commit and Split button follows the default-button rule [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — noticed by the run of Story 14.76.)*

Stories 14.27 and 14.76 put the macOS rule into every form with a gold primary: Return runs the default button wherever
focus sits, Space presses the focused button. The inspector's composer has a gold Commit or Split button but not the
rule. It gets it now.

## Requirements

1. **It is reproduced first** (R18; epic C1)
   **Given** the composer with its run button enabled
   **When** focus sits on Cancel, on Discard and on the run button's menu arrow, and the user presses Return
   **Then** the plan records what runs for each

2. **Return runs Commit or Split** (R18)
   **Given** the composer with its run button enabled
   **When** focus sits on any of the composer's buttons and the user presses Return
   **Then** the run button runs, with the verb it names

3. **Return on Discard does not discard** (R18)
   **Given** focus on the composer's Discard
   **When** the user presses Return
   **Then** Commit or Split runs and nothing is discarded
   **And** Space on Discard discards, as today

4. **A disabled or busy run button does nothing** (R18)
   **Given** a run button that is disabled or busy
   **When** the user presses Return on one of the composer's buttons
   **Then** nothing runs

5. **Text fields keep their Return** (R18; must stay as today)
   **Given** focus in Summary or Details
   **When** the user presses Return
   **Then** Summary runs the composer and Details makes a new line

6. **An open menu keeps its Return** (R18)
   **Given** the run button's open menu
   **When** the user presses Return
   **Then** the highlighted row runs, as today

7. **Return during a composition belongs to the input method** (R18)
   **Given** Summary holding text that an input method is still composing
   **When** the user presses Return
   **Then** the input method takes it and nothing runs

8. **Without a run button the composer keeps its keys** (R18)
   **Given** the composer while everything is picked on another change, where it offers no run button
   **When** the user presses Return on one of its buttons
   **Then** that button acts as today, and the plan records why

## Boundaries

- Must not change: the composer's wording and layout; the file list's and the diff's checkboxes, which lie outside the
  composer.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18, C1–C2
- related — 14.76, 14.27

## Notes

- Found by the run of Story 14.76 (its report: not covered, the story does not name it).
- What is there: `_ComposerBody`, `_ComposerCommandRow` and `_ComposerRunButton` in app/lib/src/features/graph/graph_inspector.dart; the describe form beside it already uses `ZsDefaultButtonScope`; with `splitAll` the composer shows no run button.
- Witnesses: a widget test that tabs to the composer's Cancel and one that tabs to its Discard, presses Return, and sees Commit or Split run and nothing else (each seen failing before the change).
- Check in the running app (Marionette): pick a file, Tab to Discard, press Return: Commit runs.
