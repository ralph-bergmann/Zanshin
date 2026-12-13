---
id: 102
type: story
title: "A new message in the Projects window does not replace warnings the user has not read [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [99]
refined: true
hitl: false
risk: low
---

# A new message in the Projects window does not replace warnings the user has not read [fix] [UI]

## Description

*(Added 2026-12-13, Ralph — deferred by Story 14.99.)*

The Projects window shows one message at a time, under its header. When the next message comes, jj's warnings about a
project that only joined the list are gone before the user could read them. From now on such a message stays until the
user closes it, and other messages show beside it.

A **warnings message** here is the message with jj's warnings about a project that only joined the list, for example
"Cloned beta". Every other message is a **failure message**, for example "Could not open alpha".

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record for each of cases A and B whether it reproduces; one that
   does not gets its reason and no fix.
   - A: After "Wait and Open", the open of the chosen project fails, and its message replaces the warnings message about
     the clone listed meanwhile.
   - B: Two creations are listed while a close sheet waits, and the user cancels the sheet. Only the second message is
     left.
2. **R3 — Warnings stay:** WHEN another message comes, the Projects window shall keep every warnings message it shows.
3. **R3 — A failure stays too:** WHEN a warnings message comes, the window shall keep the failure message it shows.
4. **R3 — One failure:** WHEN a failure message comes, it shall replace an earlier failure message, as today.
5. **R3 — Order:** The window shall show the newest message at the top.
6. **R3 — Closing one:** WHEN the user clicks a message's ✕, the window shall remove that message only.
7. **R3 — Room for the list:** WHILE the messages together are higher than half of the window's content, the window shall
   limit them to that height and let them scroll.
8. **R3 — Open config file:** WHILE a warnings message shows too, the failure message's "Open config file" and the repair
   after a save shall work as today.
9. **R3 — VoiceOver:** WHEN a message comes, VoiceOver shall announce that message, not the ones already shown.
10. **R3 — Design system:** `Window.prompt.md` shall say how the window shows several messages and when each goes.

## Invariants & Boundaries

- Must not change: how one message looks; the wording of jj's warnings; what else takes a failure message away today (a
  new clone, a creation's retry, a repaired config file, removing the project from the list); the toast of Story 14.99
  when the window closes over a message.
- Non-goal: keeping messages after the Projects window closes.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1A, 2, 5 | "Wait and Open"; the clone ends with a warning; the open fails | Both messages show, the failure on top | Widget test, seen failing before the change |
| 1B, 2, 5 | Two creations end with warnings while a close sheet waits; Cancel | Both messages show, the second on top | Widget test, seen failing before the change |
| 3, 8 | A failure with a broken config file, then a listed clone with a warning; the file is repaired | Both show; the repair works; the warnings message stays | Widget test, seen failing before the change |
| 4 | Two failures after another | Only the second shows | Widget test |
| 6 | Two messages; ✕ of one | The other one stays | Widget test |
| 7 | Messages higher than half of the window | The list keeps half of the height; the messages scroll to the last line | Widget test |
| 9 | A second message comes | Only the new one is a new live region | Widget test |

Verify: With two messages after another in the Projects window, the first one with warnings of jj's, the user can read
both and close each by itself.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md, "The message in the Projects window"
- related — 14.99, 14.97, 14.82

## Notes

- Decision: 2026-12-13 — make a ticket from this deferral (Ralph).
- Decision: 2026-12-13 — a message with jj's warnings stays until ✕ or the window closes; failure messages replace each
  other as today; newest at the top; together at most half of the window's height, then they scroll (Ralph).
- Evidence: Story 14.99's plan, deferred. `ProjectsWindowController` in app/lib/src/features/projects/projects_window.dart
  has one notice slot (`_setNotice`, `_noteFailed`); a pending repair goes with the message it belongs to. Read in the
  code, not reproduced.
