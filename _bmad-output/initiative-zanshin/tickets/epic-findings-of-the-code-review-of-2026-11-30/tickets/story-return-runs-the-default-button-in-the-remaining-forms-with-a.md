---
id: 76
type: story
title: "Return runs the default button in the remaining forms with a gold primary [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: [27]
refined: true
hitl: false
risk: low
---

# Return runs the default button in the remaining forms with a gold primary [fix] [UI]

## Description

*(Added 2026-12-09, Ralph — from the story loop of 14.27, 14.71 and 14.26.)*

Story 14.27 put the macOS rule into four places (`ZsConfirmDialog`, the Push sheet, the revset Configurations
window, the clone form): Return runs the default button wherever focus sits; Space presses the focused button. Five
more places have a gold primary but no default-button scope, so a focused button that is not the default still takes
Return: the Settings remotes form, the inspector's Save and Squash, the config-file page, the graph's error card and
the ref popover. Separately, a Return that commits an input-method composition runs the default button today, in every
default-button scope.

## Requirements

1. **Each place is reproduced first** (R18; epic C1)
   **Given** each of the five places
   **When** the story starts
   **Then** the plan records whether a focused non-default button takes Return there today

2. **Return runs the one clear default** (R18)
   **Given** a place with one clear default button
   **When** focus sits on any control of that place and the user presses Return
   **Then** the default button runs, as Story 14.27 says

3. **A disabled or busy default does nothing** (R18)
   **Given** a place whose default button is disabled or busy
   **When** the user presses Return there
   **Then** nothing runs

4. **No clear default keeps its keys** (R18)
   **Given** a place without one clear default button (for example two equal actions, or two primaries that can show
   together)
   **When** the story is done
   **Then** that place keeps its keys, and the plan records why

5. **Text fields keep their Return** (R18)
   **Given** a text field whose own Return Story 14.27 keeps (a multi-line editor, a field that runs its form)
   **When** the user presses Return in it
   **Then** the field acts as before

6. **Return during a composition belongs to the input method** (R18)
   **Given** any default-button scope, the four of Story 14.27 included, and a text field there that holds a composing
   range
   **When** the user presses Return
   **Then** the input method commits the composition and the default button does not run
   **And** the next Return runs the default button

## Boundaries

- Must not change: menus, lists, the graph's rows; the five places' wording; Space on a focused button.
- Non-goal: a default button for a place that has none today.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18, C1–C2
- related — 14.27

## Notes

- Decided (Ralph, 2026-12-09): one story checks all five places and applies 14.27's rule where there is a clear default button.
- Places from the closing run of Story 14.27: settings_remotes_group.dart:814, graph_inspector.dart (Save, Squash), settings_config_file_page.dart:1011, graph_error_card.dart:323, graph_ref_popover.dart:370.
- Checked (Ralph, 2026-12-09, screen recording): a Return that commits an input-method composition runs the default button. In the Clone form, with Japanese – Romaji, the destination ended in the composition `にほn`; one Return took the composition and started the clone into `…/ime-にほn`. Decided by the same check: the fix belongs in this story, for every ZsDefaultButtonScope, the Clone form of 14.27 included — while a text field composes, Return belongs to the input method; only the next Return runs the button. Witness: a widget test that sends Return while the field holds a composing range and sees the button not run.
- What is there: the error card can show "Edit search" and "Open config file", both gold, under separate conditions (graph_error_card.dart); whether both can show at once decides criterion 4 for it. The config-file page's editor is multi-line, so its Return makes a new line (criterion 5).
- Witnesses: per place that changes, a widget test that tabs to a non-default button, presses Return, and sees the default run; for criterion 6, a widget test that sends Return while a field holds a composing range and sees the button not run (each seen failing before the change).
- Check in the running app (Marionette): in the ref popover and the Settings remotes form, Tab to Cancel and press Return: the gold primary runs.
