---
id: 82
type: story
title: "A failure note in the Projects window looks like an error [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: low
---

# A failure note in the Projects window looks like an error [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — seen in his use of the app. Re-scoped 2026-12-12, Ralph.)*

The Projects window reports a failed clone, open, init or convert in a note above the clone form, in plain grey text
like any other line of the window. Ralph cloned into a folder that already holds a repository and missed the note. The
note gets the design system's error look, so a failure is seen where it already stands.

## Requirements

1. **A failed clone shows as an error** (R3)
   **Given** the clone form with a destination folder that is not empty
   **When** jj refuses the clone
   **Then** the note "Clone failed" with jj's text shows the alert icon before its title
   **And** the icon and the title are in the error colour, on a faint red background

2. **Every failure in this window looks the same** (R3)
   **Given** a note about a failed clone, open, init or convert, or about a folder that does not exist
   **When** it is shown
   **Then** it has the look of requirement 1

3. **A success with warnings stays neutral** (R3)
   **Given** a project that opened, or was created, converted or cloned, with warnings
   **When** its note is shown
   **Then** it looks as today: no icon, no error colour, no red background

4. **The form keeps its input** (R3; must stay as today)
   **Given** a refused clone
   **When** the note shows
   **Then** the clone form stays open with the URL and the destination the user typed

5. **The design system names the look** (R3)
   **Given** the repo-kept design system
   **When** this story is done
   **Then** it describes the failure note of the Projects window with its icon and colours (`design-artifacts`, repo
   files only)

## Boundaries

- Must not change: the note's place, text, ✕ and "Open config file"; what VoiceOver reads.
- Non-goal: an error at the destination field; cloning into a folder that is not empty (jj refuses it too).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/tokens/colors.css (`--rem`, `--rem-bg`)
- related — 14.26, 14.74

## Notes

- Decision: 2026-12-12 — the note was there all along; Ralph had not noticed it. So this is no missing message but one that is too easy to miss: the note keeps its place and gets the error look, for every failure in this window (Ralph).
- What is there: `_NoticeBlock` and `_NoticeText` in app/lib/src/features/projects/projects_window.dart; the app marks errors elsewhere with the alert icon in `--rem` (a text field's error, the error toast in Notifications).
- Witnesses: a widget test that clones into a folder that is not empty and sees the alert icon and the error colour in the note (seen failing before the change); one that opens a project with warnings and sees the neutral note.
- Check in the running app (Marionette screenshot, light and dark): clone into a folder that holds a repository; the note is red and the text stays readable.
