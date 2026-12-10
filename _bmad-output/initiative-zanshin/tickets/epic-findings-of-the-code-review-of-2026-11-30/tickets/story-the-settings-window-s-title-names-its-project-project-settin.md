---
id: 87
type: story
title: "The Settings window's title names its project: ‹project› Settings [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R20]
after: []
refined: true
hitl: false
risk: low
---

# The Settings window's title names its project: ‹project› Settings [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — seen in his app check after Story 14.78.)*

On the Project tab the Settings window takes the project's name as its title, the same as the project window. The
Window menu then lists two windows named `alpha`, and nothing tells which is Settings. On its other tabs and pages the
title is the page's name (`General`, `Config file`, `Immutable commits`), which says nothing about the window in the
Window menu either. A Mac user tells windows apart by their titles (Window menu, Mission Control, ⌘`). From now on the
title says whose settings the window shows.

## Requirements

1. **A project's settings name the project** (R20)
   **Given** the Settings window on a project's tab, or on one of its pages (Immutable commits, the project's config
   file)
   **When** it is shown
   **Then** the window's title reads `‹project› Settings`, for example `alpha Settings`

2. **The app's settings read Settings** (R20)
   **Given** the Settings window on the General tab, or on the user config file page
   **When** it is shown
   **Then** the window's title reads `Settings`

3. **The title follows the project** (R20)
   **Given** the Settings window on a project's tab
   **When** the user switches to another project's tab, or the shown project's name changes
   **Then** the window's title names the project now shown

4. **The words come from the app's strings** (R20)
   **Given** the titles of criteria 1 and 2
   **When** they are built
   **Then** they come from the localized strings, the project's name as a placeholder

## Boundaries

- Must not change: the project window's title; the in-window headings and page titles; what the tabs and pages show.
- Non-goal: titles of other windows (Push, Configurations, Projects).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R20, decision of 2026-12-10 (the Mac way)
- related — 14.78, 11.7

## Notes

- Decided (Ralph, 2026-12-10): `‹project› Settings`, as Ralph suggested; windows behave and are named as a Mac user expects.
- Decision: 2026-12-10 — always `… Settings`: the General tab and the user config file page read `Settings`; a project's tab and its pages read `‹project› Settings`. Ralph picked this over the Xcode way (the shown pane's name as the title, only the project tab changed), so the Window menu always says which window it is (Ralph).
- What is there: `_windowTitle` in app/lib/src/features/settings/settings_window.dart picks the title per tab and page; `ProjectWindowTitle` (app/lib/src/features/projects/project_window_title.dart) sets the native title, used by the Window menu and Mission Control.
- Witnesses: widget tests that the Settings window reports `alpha Settings` on project `alpha`'s tab and its pages, and `Settings` on the General tab and the user config file page, and that a switch to project `beta` reports `beta Settings` (each seen failing before the change).
- Check in the running app: open project `alpha` and its Settings; the Window menu lists `alpha` and `alpha Settings`.
