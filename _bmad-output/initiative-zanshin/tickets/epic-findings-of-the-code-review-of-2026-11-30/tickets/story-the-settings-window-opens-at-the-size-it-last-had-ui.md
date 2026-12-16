---
id: 120
type: story
title: "The Settings window opens at the size it last had [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
after: [118]
refined: true
hitl: false
risk: low
---

# The Settings window opens at the size it last had [UI]

## Description

*(Added 2026-12-16, Ralph — from the refinement of Story 14.118.)*

Projects, jj log Configurations and the Push window open at their last size. Settings does not: its height follows the
shown tab, so a size the user chose is gone at the next opening.

After this story Settings opens at 620 × 740 the first time and at its last size from then on. It no longer changes its
size by itself. What does not fit scrolls.

## Requirements

- **REQ-01 — Last size:** WHEN the Settings window opens, the app shall give it the size it last had, also after a restart.
- **REQ-02 — First size:** IF no size is saved, THEN the app shall open the Settings window at 620 × 740.
- **REQ-03 — No own size change:** WHILE the Settings window is open, the app shall not change its size because of its content.
- **REQ-04 — Every page:** WHEN the user changes the tab or opens a page of a tab, the window shall keep its size.
- **REQ-05 — Scrolling:** WHILE a page is higher than the window, it shall scroll between the tabs and the footer, which both stay in view.
- **REQ-06 — Config file page:** WHILE the Config file page shows, its editor shall take the height that the window leaves.
- **REQ-07 — Design system:** The design system's files shall describe the size of the Settings window as REQ-01 to REQ-06 do.

## Invariants & Boundaries

- Must not change: the window's minimum (620 × 420 × zoom), its level, and that it opens centred the first time.
- Must not change: the size and the place of a confirmation window, whose height goes on following its text.
- Must not change: the rows, the groups and the order of the tabs.
- Nothing stays of the code that only served the height that follows the tab (Notes).
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01, 02 | The window's creation plan; a saved size in the runner | 620 × 740 as the first size; the saved size is read back | Dart test of the plan, seen failing first; runner test |
| REQ-03, 04 | General, Project, the immutable commits page and the Config file page in turn | No size call | Widget test, seen failing first |
| REQ-05 | Each page in a window 620 × 420 | The last row can be scrolled into view; tabs and footer stay | Widget test |
| REQ-06 | The Config file page at 420 and at 900 high | The editor is higher by the same 480 | Widget test |
| REQ-07 | The changed design files | As in the app | Render checks and bundle check in the repo |

Verify: Resize Settings, close it, quit Zanshin, start it again and open Settings: it has the chosen size. Switching between
General and Project changes nothing about it.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- design — _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md, the window list (Settings) and "Growing with the content"
- design — _bmad-output/implementation-artifacts/design_system/readme.md, the window list (Settings)
- related — 14.118, which did the same for the Push window

## Notes

- Decision: 2026-12-16 (Ralph) — windows remember their size, so Settings does as well.
- Decision: 2026-12-16 (Ralph) — the first size is 620 × 740, the size the window has today: every page but the Config file page is higher than 740 by itself (measured in a widget test on 2026-12-16: General 1733, the immutable commits page 1184, Project 897).
- Model to follow: `pushWindowSpec` in `app/lib/src/features/window/app_windows.dart` (a first size plus `WindowFrameMode.full`). `settingsWindowSpec` has `WindowFrameMode.position` and only a maximum today.
- Only Settings still uses the code behind the height that follows the content: `SettingsHeightFollower`, `HeightFollowingWindow` with its log record of a blocked size call, `NaturalHeight`, `settingsWindowMaxHeight`, `DialogMove` with `setMoveHandler`, and their tests. All of it goes. `WindowFrameMode.position` stays: the confirmation window uses it.
- The runner has saved the Settings window's frame all along. On a Mac with such a frame the first opening takes the last height, not 740.
- Covers no requirement of this epic: added here by Ralph.
