---
id: 127
type: bug
title: "In a low window the Config file page's editor springs back smoothly from the end of its text [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R20]
after: []
refined: true
hitl: false
risk: low
severity: P3
---

# In a low window the Config file page's editor springs back smoothly from the end of its text [fix] [UI]

## Description

*(Added 2026-12-17, Ralph — found in the app check of Story 14.125.)*

On the Mac a list that is scrolled past its end springs back smoothly. In a low Settings window the editor of the Config file page jumps most of the way back within one frame. Nothing is lost, but the window looks unsteady. The editor must spring back as it does in a higher window.

## Reproduction

1. Open Settings at 620 × 420, page "Config file", with a text longer than the editor. The editor is 124 px high, and the page scrolls by 57 px.
2. Scroll the text and the page to their ends.
3. Flick down with the trackpad over the editor.

Actual, overscroll per frame after the lift: 89, 23, 11, 16, 18, 18, 17 px, then slowly to 0. A weaker flick: 27, then 1. The start of the text does the same with the page at its start.

Expected, as at 821 × 841, where the page does not scroll: 110, 129, 132, 127, 118 px, then smoothly to 0.

Measured on 2026-12-17 with simulated trackpad gestures in a debug build.

## Cause Hypothesis

The editor's `TextField` rebuilds during the bounce, and each rebuild falls together with one jump. The rebuild asks for a new layout, and Flutter then puts a scroll position past the end back to the end. What starts the rebuild is not known. In the higher window it does not happen.

## Acceptance Criteria

- **BUG-01 — One peak:** WHEN a trackpad gesture leaves the text past its end, the overscroll shall rise to at most one peak and then fall to 0.
- **BUG-02 — No jump:** While the overscroll falls, it shall lose at most a quarter of its peak from one frame to the next at 60 Hz.
- **BUG-03 — Start of the text:** BUG-01 and BUG-02 shall hold at the start of the text too.
- **BUG-04 — Every height:** BUG-01 to BUG-03 shall hold at every window height, with and without jj's refusal below the editor.
- **BUG-05 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-06 — No-change proof:** IF the reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Invariants & Boundaries

- Must not change: at the end of the text the page scrolls on, and a flick rolls on into the page (Story 14.125).
- Must not change: while the page can scroll on, the editor does not bounce.
- Must not change: the editor's text, caret, selection and undo history during a scroll.
- Out of scope: the bounce of the page itself and of other lists.
- Out of scope: a change to Flutter. If only Flutter can fix the cause, the app avoids the case, and the result says so.

## Verification

All cases on the macOS variant, with the overscroll read in every frame after the lift.

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | 620 × 420, text and page at their ends; a strong and a weak flick down | One peak, no jump | Widget test, seen failing first |
| BUG-03 | 620 × 420, text and page at their starts; a flick up | One peak, no jump | Widget test, seen failing first |
| BUG-01, 02 | 620 × 420; pull past the end and lift without a flick | No jump | Widget test |
| BUG-04 | 620 × 740, where the page fits; 620 × 420 with a refusal shown | One peak, no jump | Widget test |
| Boundary | The hand-over tests of Story 14.125 | Pass unchanged | Existing widget tests |

Verify: a flick past the end of the text in the lowest window looks like the same flick in a high one.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R20
- source — the app check of Story 14.125 on 2026-12-17

## Notes

- Find out what makes the `TextField` rebuild before choosing a fix. The pointer's place makes no difference.
- Cause in detail: the rebuild sets `RenderEditable.textScaler` to a value that counts as a new one, which asks for a layout. `SingleChildScrollView`'s render object then calls `offset.correctBy` in `performLayout`, and the roll starts anew from the end.
- The page itself with the same flick: 103, 122, 125, 120, 112 px.
- The quarter in BUG-02: the smooth case loses 9 of 132 px in its first falling frames, the jump 66 of 89 px.
- Not checked: whether the jump is older than Story 14.125, and how it feels with fingers on a trackpad.
- The test "where the page cannot move further, the trackpad past the end of the text bounces the editor" looks at the overscroll while the fingers are down and at the end, not at the way back.
- Code: `_EditorLayout`, `_EditorPhysics` and `editorOverscrolled` (`app/lib/src/features/settings/settings_config_file_page.dart`).
