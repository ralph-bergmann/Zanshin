---
id: 54
type: story
title: "Every toast goes by itself, and a bell bottom left keeps every message [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [51, 53]
refined: true
hitl: false
risk: medium
---

# Every toast goes by itself, and a bell bottom left keeps every message [feature] [UI]

## Description

*(Added 2026-12-06, Ralph. Design: `design/Notifications Study.html`, variant A with the bell bottom left; sync #43 in `design/DESIGN-SYSTEM-SYNC.md`.)*

**Motivation.** Successes and refusals hide after 6.5 s, while toasts with jj's warnings and failures stay until they are closed. Nothing on a toast tells the two apart, and a toast that went is gone.

**Scope.**
1. Every toast goes by itself: after `--dur-toast-hold` (6.5 s) plus 1.5 s for each further line, at most 15 s. Hover or focus pauses the time. The newest three show, each with its own time. × sends a toast away sooner and counts as seen. "N more" and "Dismiss all" go.
2. A bell in an island of its own, bottom left, apart from the rail: the rail is for the repository, the bell for what the app reported. Hover opens a callout with the newest three messages; a click pins the list in the place of the rail's panels.
3. A badge counts the unseen jj warnings and failures whose toast is gone, in the warning colour, or in the error colour when a failure is among them. Opening the list clears it.
4. The list holds every message, newest first, until Zanshin quits. Unseen ones are semibold; more than two lines fold behind "Show more". Retry works from the list, and Undo while its operation is the current one. "Clear" empties the list.
5. The design system follows: the `bell` glyph, the bell with its badge and list, `Toast.prompt.md`, the tokens for the hold (sync #43).

**For the refine.** What happens to the list when another project opens: its Undo and Retry belong to the project that reported them. Keyboard and VoiceOver: how the bell is reached, and that a failure is still announced. Whether a repeated failure (a second failed fetch) adds an entry or replaces its earlier one.

**Witnesses.**
- Widget tests: a toast with a jj warning and one with a failure go by themselves; a long one holds longer; hover pauses it. Seen failing before the change.
- Widget tests: the badge counts a failure only once its toast is gone; a pinned list clears it; Undo shows only for the current operation; Retry in the list runs the verb again.

**Non-goals.** macOS notifications. Messages of earlier sessions.

**Related:** 14.51 (what a toast says), 14.53 (ids in messages).


## Requirements

The look and the motion are those of variant A with the bell bottom left in `design/Notifications Study.html`.

1. **Every toast goes by itself** (R19)
   **Given** a toast of any tone, with or without jj's warnings
   **When** it has shown for 6.5 s plus 1.5 s for each further line, at most 15 s
   **Then** it goes
   **And** the time stands still while the pointer is over it or focus is inside the toasts

2. **The newest three show** (R19)
   **Given** three toasts show
   **When** a fourth comes
   **Then** the oldest goes, and each other toast keeps its own time
   **And** "N more" and "Dismiss all" no longer exist

3. **× counts as seen** (R19)
   **Given** a toast with a jj warning or a failure
   **When** the user presses ×
   **Then** the toast goes, its message stays in the list as seen, and the badge does not count it

4. **The bell** (R19)
   **Given** an open project
   **When** the window shows
   **Then** the bell sits in an island of its own bottom left, 12 from the window's edges, apart from the rail
   **And** hover opens a callout with the newest three messages, which does not count as seen
   **And** a click pins the list in the place of the rail's panels; only one of them is pinned at a time

5. **The badge** (R19)
   **Given** unseen jj warnings or failures whose toast is gone
   **When** the bell shows
   **Then** its badge counts them, in the warning colour, or in the error colour when a failure is among them
   **And** opening the list clears it
   **And** successes and plain refusals never count

6. **The list** (R19)
   **Given** messages since the app started
   **When** the list opens
   **Then** it shows every one, newest first, with its time; the ones unseen until then are semibold
   **And** more than two lines fold behind "Show more", which shows the whole text, also beyond a toast's 12 lines; "Show less" folds it again
   **And** "Clear" empties the list
   **And** an empty list says so

7. **Actions in the list** (R19)
   **Given** a message whose toast had Undo, Redo or Retry
   **When** the list shows it
   **Then** Retry runs the verb again, and Undo and Redo show only while their operation is the current one

8. **Each project has its own list** (R19)
   **Given** messages of one project
   **When** the user opens another project in the window
   **Then** the bell, its badge and its list show only the messages of the project that is open now
   **And** when the user comes back to the first project before Zanshin quits, its messages are there again, seen and
   unseen as before, without Undo, Redo and Retry

9. **A repeated failure** (R19)
   **Given** a failure of a kind that is already in the project's list, such as a second failed fetch
   **When** it is reported
   **Then** it replaces the earlier entry, moves to the top with its new time, and is unseen again
   **And** the entry says how often it happened since the list was last cleared, from the second time on:
   "Happened 3 times"
   **And** the badge counts the entry once

10. **Keyboard and VoiceOver** (R19)
    **Given** a user without a pointer
    **When** they move through the window
    **Then** the bell is a Tab stop after the rail, and Space or Enter pins the list; Esc closes it as it closes a panel
    **And** VoiceOver reads the bell's name and the number of unseen warnings and failures
    **And** a toast is still announced when it comes, failures included, and F6 still moves into the toasts

11. **The design system follows** (R19)
    **Given** sync #43
    **When** the story lands
    **Then** the design system has the `bell` glyph, the bell with its badge and list, the new rules in
    `Toast.prompt.md`, and tokens for the added time per line and the longest hold

## Boundaries

- Must not change: what a toast says (Stories 14.51, 14.53), its width and its look.
- Not in this story: macOS notifications, messages of earlier sessions, filters or a search in the list.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-06): variant A of the Notifications Study with the bell bottom left, because repository things and notifications are better kept apart; make a ticket.
- Decision: 2026-12-06 (Ralph) — each project has its own list; a repeated failure replaces its earlier entry and counts how often it happened. Messages of a project that was closed and opened again have no Undo, Redo or Retry. Criteria 1–11 approved.
- Decision: 2026-12-07 (Ralph) — the button under a folded message reads "Show more" / "Show less", as under the inspector's description, not "Show all" as in the study and sync #43: in a list, "all" reads as all messages.
- Three toasts of many lines can be higher than half the window; the stack then paints them unclipped over the row below, and the × of the topmost takes no click. If the three toasts of this story can still be that high, it needs a rule for it. — deferred by Story 14.51: `_ToastColumn` (shell_toasts.dart) limits the stack to half the height, but a stack that is not expanded has `Clip.none`; read in the code, not reproduced.
