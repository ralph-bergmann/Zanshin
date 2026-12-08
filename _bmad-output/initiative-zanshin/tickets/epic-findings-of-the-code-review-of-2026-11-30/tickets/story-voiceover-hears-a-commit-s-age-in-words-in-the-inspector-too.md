---
id: 66
type: story
title: "VoiceOver hears a commit's age in words in the inspector too, and the inspector's tests leave no temp folder behind [fix] [test]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5, R22]
after: []
refined: true
hitl: false
risk: low
---

# VoiceOver hears a commit's age in words in the inspector too, and the inspector's tests leave no temp folder behind [fix] [test]

## Description


*(Added 2026-12-08, Ralph — found in the running app and in the clean-up after the loop 14.59–14.60.)*

**Motivation.** Two small, separate findings:
- **The age.** The inspector's line under the description gives VoiceOver "Test User · 5m · parent". The graph card says "5 minutes ago" (`_spokenRelativeDate` in `app/lib/src/features/graph/graph_card.dart`). The inspector (`app/lib/src/features/graph/graph_inspector.dart`) uses the short text of `graphRelativeDate` for the eye and for VoiceOver. Read from the running app's semantics tree, not heard.
- **The temp folders.** Test runs leave `zanshin_inspector…` folders in the system's temp folder. `app/test/features/graph/graph_inspector_test.dart` creates them, its `tearDown` deletes them, and `settleSettingsWrites` is meant to finish the writes before that. A late write of the settings may create the folder again; this is a guess, not checked.

**Scope.**
1. The inspector's line gives VoiceOver the age in the same words as the graph card. Its look stays.
2. Check the other places that show the short age: the peek, the stack card and its popover, and the search suggestions. Where VoiceOver gets the short text, it gets the words too.
3. Reproduce the left-over folders first and find their cause. If they do not reproduce, record that with the reason and change nothing.
4. A run of the inspector's tests leaves no `zanshin_inspector…` folder behind. Other tests with the same cause are fixed too.

**Witnesses.**
- A widget test per changed place that reads the semantics label: the words are there, the short age is not. Seen failing before the change.
- For the folders: the number of `zanshin_inspector…` folders before and after a run of the test file, without and with the change.

**Non-goals.** The short age on screen. The raw jj diagrams for VoiceOver (Story 14.64). Controls without a VoiceOver name (Story 14.58).

**Related:** 14.58, 14.59, 14.64.


## Requirements

1. **The inspector** (R5)
   **Given** a change in the inspector
   **When** VoiceOver reads the line under the description
   **Then** it gets the age in the same words as from the graph card, such as "5 minutes ago"
   **And** the line looks as it does today

2. **The other places with the short age** (R5)
   **Given** the peek, the stack card, its popover and the search suggestions
   **When** VoiceOver reads one that shows the short age
   **Then** it gets the age in the same words as from the graph card
   **And** a place where VoiceOver already gets the words, or no age at all, stays as it is and is named in the plan

3. **The temp folders** (R22)
   **Given** the inspector's tests, whose left-over `zanshin_inspector…` folders are reproduced and explained first
   **When** the test file runs
   **Then** it leaves no `zanshin_inspector…` folder behind
   **And** the cause is fixed, not only the clean-up repeated
   **And** other tests with the same cause leave none either
   **And** when the folders do not reproduce, the plan records that with the reason and the tests stay as they are

## Boundaries

- Must not change: the short age on screen.
- The run deletes no temp folder that an earlier run left; macOS removes them.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-08): make one small ticket for these two.
- Decision: 2026-12-08 (Ralph) — criteria 1–3 approved.
