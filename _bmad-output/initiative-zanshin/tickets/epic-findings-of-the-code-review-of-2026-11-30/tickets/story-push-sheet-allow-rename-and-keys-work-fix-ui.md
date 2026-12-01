---
id: 18
type: story
title: "Push sheet — Allow, rename and keys work [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: low
---

# Push sheet — Allow, rename and keys work [fix] [UI]

## Description

A change without a description can be pushed from the push sheet again, "Rename mine…" can be confirmed with the
name it proposes, the keys reach the sheet, and an Allow can be taken back (D16–D21, report §10.4; decision 14.n).
Each finding is reproduced first, in a test where possible; one that does not reproduce is recorded in the
plan's `## Auto Run Result` with its reason and gets no fix (epic C1). The push stand-ins learn the bridge's
shape, so the witnesses run against what the bridge sends (C2).

## Requirements

1. **Allow enables the checkbox it frees** (R18; D16)
   **Given** a push plan whose change is refused for having no description
   **When** the user taps Allow and then the change checkbox
   **Then** the change is on, and the command carries `--allow-empty-description`
   **And** a checkbox (ref row or change row) shows its refusal reason only while it is disabled

2. **An Allow can be taken back** (R18; decision 14.n, design round of 2026-12-01)
   **Given** an Allow the user has tapped
   **When** the user taps the same chip again (it stays in its on state after the first tap)
   **Then** in every row the refusal comes back, a checkbox that only the Allow made available turns off and is
   disabled again, and the flag leaves the command
   **And** the DS card of the push sheet shows the chip's on state and its second tap (`design-artifacts`)

3. **Rename confirms the proposed name** (R18; D17)
   **Given** the user opens "Rename mine…" on a ref row
   **When** the user presses ↩ without typing
   **Then** the rename runs with the proposed name, for example `jj bookmark rename fix fix-2`

4. **↩ and Esc reach the sheet** (R18; D18)
   **Given** the push sheet, with focus on any of its controls (a row checkbox ticked with the pointer, say)
   **When** the plan's check has finished and the user presses ↩
   **Then** the push runs
   **And** Esc closes the sheet whichever control has focus, also on an empty plan
   **And** when Push turns enabled while no control of the sheet has focus, Push takes focus

5. **Nothing looks active that does nothing** (R18; D19)
   **Given** a fix-it is running, or the plan is not ready
   **When** the sheet is shown
   **Then** the remote chips, the mode chips, Allow and the change checkbox are disabled, by the same rule as the
   ref rows (ready: plan phase ready and no fix-it running)

6. **A rename confirmed during a re-plan is kept** (R18; D20)
   **Given** the sheet is re-planning
   **When** the user confirms a rename
   **Then** the rename runs (or is shown as failed); it is never dropped without a word

7. **The rename popover belongs to its row** (R18; D21)
   **Given** the rename popover of one row is fading out
   **When** the user opens it for another row
   **Then** it shows that row's proposed name

8. **An action line's tone follows its kind** (R18; report §10.7)
   **Given** an action line in the push sheet whose text is reworded
   **When** it is shown
   **Then** its tone stays that of its kind (the tone comes from a typed kind, not from the start of its text)
   **And** every action line of today keeps its tone

## Boundaries

- Must not change: what a push, a fetch fix-it or a rename sends to jj once the user has chosen it, apart from
  the fixes above.
- Non-goal: splitting `push_sheet.dart` (14.13).
- Non-goal: a Fetch chip in the done state for a ref that fails on the lease (a design question, report §10.7).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18, C1–C2, decision 14.n
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.4 (D16–D21), §10.7 (push sheet), §11.3 (T8, T9)
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/push/push.card.html (the DS card of item 2)
- related — 14.3 (A5, A7), 14.13

## Notes

- Decision: 2026-12-01 — the tone of an action line from a typed kind (report §10.7), optional in the first
  version, is in scope (criterion 8) (Ralph).
- Witness hints (from the ticket's first version): D16 and item 2 tap the Allow chip in a widget test; the story
  that built the sheet proved D16 against the model only, and no widget test taps an Allow chip. D17's test sends
  ↩ without typing; today's test types another name first (`push_sheet_test.dart:996-1010`). D18: tick a row with
  the pointer, let the check finish, send ↩, expect a push; an empty plan, Esc closes the sheet.
- Stand-ins (T8, T9): `FakeRemoteSync` can hold a dry run, so a test can act while the sheet re-plans (D20); the
  conflicted, untracked and remote-untracked rows of the fixtures carry the fields the bridge sends with them
  (`explicitRefusal`, the class).
- Check in the running app (Marionette): push a change without a description from the sheet.
