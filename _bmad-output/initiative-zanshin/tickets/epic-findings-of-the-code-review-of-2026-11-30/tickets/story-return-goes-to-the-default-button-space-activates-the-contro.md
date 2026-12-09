---
id: 27
type: story
title: "Return goes to the default button, Space activates the control [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: medium
---

# Return goes to the default button, Space activates the control [fix] [UI]

## Description

*(Added 2026-12-02, Ralph — deferred by Story 14.18.)*

Keys follow the macOS rule: a focused checkbox, chip, switch, radio button or button reacts to Space, and Return
runs the default button of the sheet or dialog around it. Today every Zs control treats Return as activation, so
Return on a focused row checkbox of the push sheet toggles the checkbox instead of pushing (D18, report §10.4). The
sheets of Stories 14.71 and 14.26 build on this rule.

## Requirements

1. **Space activates, Return does not** (R18; D18)
   **Given** a focused Zs checkbox, chip, switch or radio button, in a sheet or outside one
   **When** the user presses Space
   **Then** the control toggles (a radio button selects)
   **And** Return leaves the control unchanged

2. **Return runs the default button** (R18; decided 2026-12-09)
   **Given** a sheet or dialog with a default button, and focus on any of its controls, a button that is not the
   default included
   **When** the user presses Return
   **Then** the default button runs
   **And** Space on a focused button presses that button

3. **Which button is the default** (R18; decided 2026-12-09)
   **Given** a `ZsConfirmDialog` or the push sheet
   **When** it is shown
   **Then** the default button is: the gold primary in a standard or warn dialog; Cancel in a destructive dialog
   and in a dialog without a confirm button; Push in the push sheet
   **And** ⌘↩ still confirms a destructive dialog

4. **A disabled or busy default does nothing** (R18)
   **Given** a default button that is disabled (Push while the plan's check runs) or a dialog that is busy
   **When** the user presses Return
   **Then** nothing runs, and no focused control toggles

5. **Buttons outside a sheet keep Return** (R18)
   **Given** a focused Zs button with no sheet or dialog around it that has a default button
   **When** the user presses Return or Space
   **Then** the button runs

6. **The design system says so** (R18)
   **Given** the DS prompts of Checkbox, Chip, Switch, Radio, Button and ConfirmDialog
   **When** this story is done
   **Then** they state these keys (Switch's "↩ too, as macOS" goes; ConfirmDialog names its default buttons)
   (`design-artifacts`, repo files only)

## Boundaries

- Must not change: what a default button does once it runs; Esc; Tab order; ⌘↩ in a destructive dialog.
- Non-goal: text fields, menus, lists, the graph's rows and the projects tree, which keep their own Return.
- Non-goal: the sheets of 14.71 and 14.26; they use this rule.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18, C1–C2
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.4 (D18)
- design — _bmad-output/implementation-artifacts/design_system/components/forms/Checkbox.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/forms/Switch.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/controls/Chip.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/controls/Radio.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/surfaces/Dialog.prompt.md
- related — 14.18 (criterion 4), 14.71, 14.26

## Notes

- Decision: 2026-12-02 — Zs checkboxes, chips, switches and radio buttons activate on Space only: the macOS rule (Ralph).
- Decision: 2026-12-09 — Return runs the sheet's default button even when focus sits on another button; Space presses the focused button (Ralph, the macOS rule).
- Decision: 2026-12-09 — in a destructive confirm dialog the default button is Cancel; ⌘↩ confirms (Ralph).
- The sheets of Stories 14.71 and 14.26 (Cancel, Stop and Close, Wait and Close as the default; on a failure Keep Open as the default, Retry, Close Anyway) build on this story's default-button rule, so it comes before them (Ralph, 2026-12-09).
- Witnesses: a widget test per control (Space toggles it, Return does not); the push sheet: focus a row checkbox with Tab, press Return, expect a push (14.18's criterion 4 with keyboard focus); a standard `ZsConfirmDialog` with focus tabbed to Cancel: Return confirms; a destructive one with focus tabbed to the red button: Return cancels, Space confirms.
- Check in the running app (Marionette): in the push sheet, Tab to a row checkbox and press Return.
