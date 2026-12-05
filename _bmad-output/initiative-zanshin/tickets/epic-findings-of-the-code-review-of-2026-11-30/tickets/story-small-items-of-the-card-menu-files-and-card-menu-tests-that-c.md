---
id: 45
type: story
title: "Small items of the card-menu files, and card-menu tests that can fail on a wrong action [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R17]
after: [17]
refined: true
hitl: false
risk: low
---

# Small items of the card-menu files, and card-menu tests that can fail on a wrong action [fix] [UI]

## Description

*(Added 2026-12-05, Ralph — split from Story 14.17 in its refine: items 6 and 8 of 14.17 have nothing to do with which commit an action reaches.)*

**Motivation.** Small findings in the files of 14.17 (report §9.4), and stand-ins of the card-menu tests that cannot fail on a wrong action (report §11.3, T10–T12; §12.3, T46).

**Scope.**
1. Small items of the same files (report §9.4): the tag popover's Track and Untrack rows show their jj command; `_CountStatus` formats its counts as the search field does; the inspector's chips and its absent parent open their menu from the keyboard; the three strings joined or case-folded in code become ARB entries.
2. The stand-ins of the card-menu tests (T10–T12): the action stand-in can refuse and return a no-op, and a test compares the action's fields where two actions print the same command; the bookmark and tag rows of the fixtures point at change ids; one fixture has a card whose key is not its change id, and a hidden card. The fixtures of the action, drag, toast and inspector tests get the same card and one edge that is not direct (T46); `handLayout(indirect:)` exists and no test in these files uses it.

**Non-goals.** Everything 14.17 keeps. Splitting `graph_card_menu.dart` (14.13).

**Related:** 14.17, 14.13.


## Requirements

Each finding is reproduced first (C1); its witness is a test seen failing before the change, at the level
of the defect (C2). A finding that does not reproduce gets no fix: the plan's `## Auto Run Result` names it
with the reason. Fixtures come from the fixture repository of 14.24 (`real-shapes`) unless a criterion names
another.

1. **The tag popover's Track and Untrack show their command** (R17, report §9.4)
   **Given** the tag popover with an untracked `v1@origin` and a tracked `v2@origin`
   **When** the user opens their submenus
   **Then** Track shows `jj tag track v1@origin` and Untrack shows `jj tag untrack v2@origin`, as the bookmark popover's rows show theirs

2. **The revset windows' count is formatted as the search field formats it** (R17, report §9.4)
   **Given** a revset that matches 12345 of 67890 changes, in English
   **When** the revset configs window shows its count
   **Then** it reads "12,345" and "67,890", as the search field shows a count

3. **The inspector's chips and absent parent open their menu from the keyboard** (R17, report §9.4)
   **Given** the inspector with a bookmark chip and a parent that is not in the shown graph
   **When** the user moves to either with Tab and presses the context-menu key or ⇧F10
   **Then** its menu opens, with "Copy name" for the chip and "Copy change id" for the parent
   **And** VoiceOver offers the menu as an action of each, as it does for a card

4. **Three texts are whole ARB entries** (R17, report §9.4)
   **Given** the file-mask hint, the search field's fallback line and the revset configs window's section label
   **When** each is shown in English
   **Then** it reads as today
   **And** each comes from one ARB entry with placeholders, and no code joins, upper-cases or lower-cases a translated text for it

5. **The card-menu tests can fail on a wrong action** (R17, T10–T12, T46)
   **Given** the card-menu tests and their stand-ins
   **When** the menu sends an action that prints the same command as the right one (`GraphNew` with `parents` instead of `revsets`), or jj refuses the action
   **Then** a test fails on the wrong action, and a test shows the refusal as the user sees it
   **And** the action stand-in can refuse and can return a result that wrote no operation
   **And** the bookmark and tag rows of the fixtures point at change ids
   **And** one card-menu fixture has a card whose key is not its change id, and a hidden card
   **And** the fixtures of the action, drag, toast and inspector tests have such a card and one edge that is not direct

## Boundaries

- Must not change: what any action sends or what jj does; this story changes texts, keyboard access and tests only.
- Not in this story: splitting `graph_card_menu.dart` (14.13).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §9.4, §11.3 (T10–T12), §12.3 (T46)
- split from — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-card-bookmark-and-ref-actions-reach-the-commit-the-user-pick.md (items 6 and 8)
- fixture — `test-fixtures/repos/README.md` (`real-shapes`), `test-fixtures/layouts/real-shapes.json`

## Notes

- Decision: 2026-12-05 (Ralph) — split from 14.17 in its refine; runs after 14.17, whose changes the stand-ins must follow.
- Already holds: the fixture repository with a card whose key is not its change id, a hidden commit and a divergent change exists (14.24; `recordedFixtureLayout('real-shapes')`, used at `app/test/features/graph/graph_drag_test.dart:1299`, `:1359`). Its recording has no edge that is not direct, so criterion 5 still needs one (`handLayout(indirect:)` or a view that hides a parent).
