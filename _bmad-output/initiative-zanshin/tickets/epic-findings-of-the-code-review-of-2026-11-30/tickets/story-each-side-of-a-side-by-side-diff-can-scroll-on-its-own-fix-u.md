---
id: 35
type: story
title: "Each side of a side-by-side diff can scroll on its own [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
after: []
refined: true
hitl: true
risk: low
---

# Each side of a side-by-side diff can scroll on its own [fix] [UI]

## Description

*(Added 2026-12-04, Ralph — asked for in the refine of Story 14.34.)*

**Motivation.** The side-by-side diff has one horizontal scroll for both sides. With a long line on the new side, the old side scrolls out of view with it. Scrolling together keeps the columns aligned; scrolling apart keeps the old text at the left while the new side moves. Both have their uses, so Ralph chose a toggle.

**Scope.**
1. A toggle, as IntelliJ's "Synchronize Scrolling": on, both sides scroll horizontally together (today's behaviour, the default); off, each side scrolls on its own.
2. Where the toggle lives and whether it is remembered are decided in refine, with a look at the design system's diff options first.

**Prior art (research of 2026-12-04, in the refine of 14.34).** Gerrit, Qt Creator and Altova DiffDog scroll both sides together; Gerrit chose it to keep lines aligned when a long line exists on only one side. IntelliJ scrolls together by default and lets the user turn it off. Sublime Merge scrolls per hunk. GitLab wraps long lines instead.

**Non-goals.** Line wrapping. Vertical scrolling, which stays shared.

**Witnesses.**
- A widget test that turns the toggle off, scrolls one side and reads that the other side did not move; and with the toggle on, that both moved.

**Related:** 14.34.


## Requirements

1. **Together is the default** (R5)
   **Given** a side-by-side diff with a line on the new side wider than its column, and a fresh app setting
   **When** the user scrolls the new side horizontally
   **Then** the old side moves by the same amount, as today

2. **Apart, each side scrolls on its own** (R5)
   **Given** the same diff with "Scroll sides together" off
   **When** the user scrolls one side horizontally
   **Then** that side moves and the other side stays where it was
   **And** each side scrolls as far as its own widest line, and its line numbers stay pinned

3. **The toggle sits in the diff options menu** (R5)
   **Given** the diff options menu (`inspector-diff-options`) is open
   **When** the layout is side by side
   **Then** the menu shows a heading "Side by side" with a checkable item "Scroll sides together", checked while on
   **And** in the unified layout the menu shows neither

4. **Turning together back on lines the sides up** (R5)
   **Given** the sides scrolled apart, the new side further right than the old
   **When** the user turns "Scroll sides together" on
   **Then** the old side moves to where the new side is, and from then on both move together

5. **The setting is remembered** (R5)
   **Given** "Scroll sides together" turned off in the menu
   **When** the app restarts, or another change or project shows a side-by-side diff
   **Then** the sides still scroll apart
   **And** Settings › General › Diffs shows a switch "Scroll sides together" under Layout that reads and writes the same setting

## Boundaries

- Must not change: vertical scrolling (it stays shared); the unified layout; how a selection starts, ends and copies (Stories 14.34, 14.36, 14.37) in either mode.
- Not in this story: line wrapping; a button for the toggle in the diff header (option B of the design study).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- design — _bmad-output/implementation-artifacts/design/Scroll Sync Study.html (option A, chosen 2026-12-05)
- code — app/lib/src/features/graph/inspector_diff_view.dart (`diffOptionsEntries`, the body's shared `horizontal` ScrollController); packages/zanshin_settings/lib/src/model/general_settings.dart (`diffLayout` and the other remembered diff settings)

## Notes

- hitl: the toggle's place in the UI is a design step with Ralph before the build. Settled 2026-12-05 (Scroll Sync Study, option A).
- Decision: 2026-12-05 (Ralph, refine of 14.35) — the toggle is a remembered app setting, like Layout: a field of `GeneralSettings`, also shown in Settings › General › Diffs. Default: together.
- Decision: 2026-12-05 (Ralph, refine of 14.35) — the toggle sits in the diff options menu under a heading "Side by side", shown only in that layout (Scroll Sync Study, option A); no header button.
- Decision: 2026-12-05 (Ralph, refine of 14.35, Claude's proposal) — turning together back on moves the old side to the new side's position.
