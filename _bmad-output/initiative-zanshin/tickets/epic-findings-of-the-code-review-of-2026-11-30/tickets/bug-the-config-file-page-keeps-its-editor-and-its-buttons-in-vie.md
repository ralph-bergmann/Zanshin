---
id: 125
type: bug
title: "The Config file page keeps its editor and its buttons in view when jj refuses a Save in a low window [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R20]
after: []
refined: true
hitl: false
risk: low
severity: P2
---

# The Config file page keeps its editor and its buttons in view when jj refuses a Save in a low window [fix] [UI]

## Description

*(Added 2026-12-17, Ralph — deferred by the run of Story 14.120.)*

When jj refuses the text of a config file, jj's message takes the editor's room in a low Settings window. The user reads what is wrong but cannot see the text to correct it. The editor must keep a least height, and the page must scroll once it does not fit. Revert and Save must stay in view.

## Reproduction

1. Open Settings › Config file in a window of 620 × 500 and save a text jj cannot read. Actual: the editor is 0 px high. Expected: the text can be seen and corrected.
2. Do the same at 620 × 420, the smallest size. Actual: Save and Revert also lie over the window's footer. Expected: both stand above the footer and can be clicked.
3. Open the page at 620 × 420 without a refusal. Actual: the editor is 32 px high, about one line. Expected: at least six lines.

## Cause Hypothesis

The page is a column in which only the editor gives way, down to nothing. The page does not scroll as a whole; only its editor does. Measured on 2026-12-16 with a throwaway widget test.

## Acceptance Criteria

**Layout**

- **BUG-01 — Editor:** The editor shall be at least six lines high in the chosen code size, with or without a refusal.
- **BUG-02 — Page scrolls:** WHILE the page does not fit, its heading, the editor and jj's message shall scroll together.
- **BUG-03 — Buttons:** Revert and Save shall stay in view above the window's footer, at every scroll position.
- **BUG-04 — No overlap:** At every size the window allows, the page shall fit its room without an overflow, whatever the length of jj's message.
- **BUG-05 — Enough room:** WHILE the page fits, the editor shall fill the free height, as it does today.

**Scrolling**

- **BUG-06 — Refused Save:** WHEN jj refuses a Save, the page shall scroll until jj's message shows from its first line.
- **BUG-07 — Show:** WHEN the user clicks Show, the page and the editor shall scroll until the marked spot is in view.
- **BUG-08 — Typing:** WHEN the user types in the editor, the caret shall be in view.
- **BUG-09 — End of the text:** WHEN the editor cannot scroll further, scrolling over it shall move the page, with the trackpad and with the mouse wheel.

**Design system and tests**

- **BUG-10 — Design system:** The design system's files shall show and describe the page as the app has it.
- **BUG-11 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-12 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Invariants & Boundaries

- Must not change: the window's first size 620 × 740 and its least size 620 × 420.
- Must not change: the texts, the keys (⌘S, ↩, ⌘[, Tab), when Revert and Save are off, and how long jj's message stays.
- Must not change: the page at 620 × 740 without a refusal, and the page when the file cannot be read.
- Must not change: the other Settings pages.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 04 | 620 × 420 and 620 × 500; no refusal, a refusal of two lines and one of 30 lines; the changed-on-disk notice | Six lines or more, no overflow | Widget test, seen failing first |
| BUG-02, 03 | The same sizes, page at its start and at its end | Every part can be scrolled into view; Revert and Save can be clicked at both ends | Widget test, seen failing first |
| BUG-05 | 620 × 740 without a refusal | Every part has the same place and size as before | Widget test |
| BUG-06 | A refused Save with the spot on line 1 and on the last line of a long file | The message's first line is in view | Widget test, seen failing first |
| BUG-07, 08 | Show, then typing, with the page at its end | The marked spot, then the caret, is in view | Widget test, seen failing first |
| BUG-09 | A long file, scrolled to its end over the editor, then further | The page scrolls | Widget test for trackpad and wheel |
| BUG-10 | The changed design files | As in the app | Render checks and bundle check in the repo |

Verify: in the smallest Settings window, a refused text can be read, found with Show, corrected and saved without making the window larger.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R20
- source — `deferred:` in the plan of Story 14.120
- design — _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md

## Notes

- Decision: 2026-12-17 (Ralph) — the page scrolls and the buttons stay at the bottom. The editor is at least six lines high. Chosen over a page that scrolls with its buttons and over a higher least size of the window.
- Decision: 2026-12-17 (Ralph) — BUG-06, after a refused Save the message has priority over the marked spot; Show leads to the spot.
- Decision: 2026-12-17 (Ralph) — BUG-09, the page scrolls on at the end of the text. Without it, in the smallest window the pointer is nearly always over the editor, and the page could not be scrolled there.
- Measured on 2026-12-16, window 620 wide. Editor without a refusal: 32 px high at 420, 112 at 500, 352 at 740. With a refusal of two lines: 0 at 420 and at 500; at 420 Save lies at 393 to 423, over the footer.
- Code: `SettingsConfigFilePage.build` and `_ConfigFilePageController.show` (`app/lib/src/features/settings/settings_config_file_page.dart`); `_SettingsBody` (`app/lib/src/features/settings/settings_window.dart`) gives this page a fixed height and scrolls the others.
- The changed-on-disk notice stands in the editor's frame above the text. It does not count as one of the six lines.
