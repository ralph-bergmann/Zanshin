---
id: 122
type: story
title: "The Push window takes the remote and the mode at once, and its ticks come with the first dry run [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: [118]
refined: true
hitl: false
risk: medium
---

# The Push window takes the remote and the mode at once, and its ticks come with the first dry run [UI]

## Description

*(Added 2026-12-16, Ralph — from a look at the Push window's Skeletons after Story 14.118.)*

Since Story 14.118 Push works before the dry runs answer, but the window does not say what it would push. The remotes, the
modes ("As jj git push", "Tracked", "All", "Deleted") and the checkboxes are locked until all five dry runs are in. The
rows can mislead until then: they list everything that differs from the remote, while `jj git push` may send only a part.

After this story the remotes and the modes can be chosen as soon as the remotes are read, because both only change the
command. The ticks show as soon as the dry run of the chosen mode has answered. The checkboxes can be clicked once all
dry runs are in, because only then the window knows which rows jj would refuse.

## Requirements

All of them belong to R18 (Push sheet).

**Remote and mode at once**

- **REQ-01 — Remotes:** WHEN the remotes are read, the window shall let the user choose the remotes, also while dry runs are out.
- **REQ-02 — Modes:** WHEN the remotes are read, the window shall let the user choose the mode, also while dry runs are out.
- **REQ-03 — Command:** WHEN the user chooses a remote or a mode, the footer shall show the new command at once.
- **REQ-04 — Push:** WHEN the user pushes before a dry run answers, the app shall send exactly the command that the footer shows.
- **REQ-05 — Rows of the new remotes:** WHEN the user changes the remotes before the first answer, the early rows shall show the chosen remotes.
- **REQ-06 — Earlier choice:** IF a dry run for remotes chosen before answers late, THEN the window shall drop its answer.

**Ticks with the first dry run**

- **REQ-07 — Ticks:** WHEN the chosen mode's dry run has answered, the checkbox of every row shall show whether the command sends the row.
- **REQ-08 — Before that:** WHILE that dry run is out, the places of the checkboxes shall stay empty or show the Skeleton.
- **REQ-09 — Rows without a tick:** WHEN that dry run does not name an early row, the row shall stay in the list, not ticked.
- **REQ-10 — Another mode:** WHEN the user chooses another mode, the ticks shall be those of that mode's dry run.
- **REQ-11 — Locked checkboxes:** WHILE a dry run of the opening or of a changed remote is out, the checkboxes shall be disabled.
- **REQ-12 — All answers in:** WHEN these dry runs have all answered, the window shall show their rows and refusals and enable the checkboxes.

**Design system**

- **REQ-13 — Design system:** The design system's files shall show and describe what REQ-01 to REQ-12 say about the window's look.

## Invariants & Boundaries

- The ticks are jj's answer (`revsets.git-push`, tracking, the commit checks). The app never works them out itself.
- Must not change: Push is on from the start, and a refusal that the shown command's dry run has reported turns it off.
- Must not change: a running push, a running fetch and a fix-it lock what they lock today.
- Must not change: what the window shows once all dry runs have answered.
- Must not change: no row moves sideways or changes its height when the ticks come.
- Out of scope: a click on a row before all dry runs are in; fewer or faster dry runs.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01 to 04 | Dry runs that do not answer; a click on another remote and on "All", then Push | The footer's command changes with each click, and exactly that command is sent | Widget test, seen failing first |
| REQ-05 | Two remotes that differ in other bookmarks, the second one chosen before an answer | The rows and their lines are those of the second remote | Widget test, seen failing first |
| REQ-06 | The old remote's dry runs answer after the change | Nothing of them shows | Model test |
| REQ-07 to 09 | Only the chosen mode's dry run answers; it names one of four rows | One tick, three empty checkboxes, no Skeleton in their places | Widget test, seen failing first |
| REQ-10 | "All" chosen while only the bare dry run is in, then All's dry run answers | Skeletons, then the ticks of All | Widget test, seen failing first |
| REQ-11, 12 | One dry run still out, then in | A click on a checkbox does nothing; then it ticks the row and refusals show | Widget test |
| REQ-04, 07 | A push right after a change of the mode | jj pushes what that mode names | Test against a real worker |
| REQ-13 | The changed cards and the UI kit in Night and Paper | As in the app, no console error | Render checks and bundle check in the repo |

Verify: in a repository with two remotes, click the second remote and "All" right after the opening: the footer follows each
click, and the ticks come without a second jump.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- related — 14.118 (the early rows, Push before the dry run answers)
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md

## Notes

- Decision: 2026-12-16 (Ralph) — the remote and the mode need not wait for the dry runs. This replaces "Out of scope: choosing a mode, a remote or a row before the first dry runs answer" of Story 14.118, and of its REQ-12 the part on the checkbox.
- Decision: 2026-12-16 (Ralph) — the checkboxes can be clicked once all dry runs are in, not row by row. Whether jj refuses a row that the chosen mode does not name is known only from the other dry runs.
- Why the dry runs stay (Ralph asked on 2026-12-16): the bookmark list tells what differs and how it moves. Only a dry run tells which of these refs the command sends, what jj refuses and why, what gets signed, and the name of the new bookmark for @. It does not hold Push any more.
- Not urgent: in the Zanshin repository the locked state lasts about 0.1 s (measured on 2026-12-16). It lasts longer only where jj itself is slow. A very large repository is not measured.
- Code: `toggleRemote`, `setMode` and `toggle` (`app/lib/src/features/sync/push_sheet_model.dart`) do nothing while `_busy`; `_planModes` waits for all modes, and `_applyPlans` applies them together. `_loading` also locks the window after each choice of a remote.
- The dry runs of one repository run one after the other. Those already sent for the old remote still end before the new ones.
- Risk medium, as Story 14.118: it changes what an early push sends.
