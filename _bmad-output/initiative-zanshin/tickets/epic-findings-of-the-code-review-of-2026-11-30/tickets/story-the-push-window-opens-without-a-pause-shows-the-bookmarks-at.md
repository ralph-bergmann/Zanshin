---
id: 118
type: story
title: "The Push window opens without a pause, shows the bookmarks at once and can push before the dry run answers [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: [101]
refined: true
hitl: true
risk: medium
---

# The Push window opens without a pause, shows the bookmarks at once and can push before the dry run answers [UI]

## Description

*(Added 2026-12-16, Ralph — from the result of Story 14.101 and the design round after it.)*

After a click on Push, the window stood still for 0.6 to 1.5 s in 25 of the 35 openings that Story 14.101 measured. Two
causes are proven: the window's first size change blocks the app for about 1 s, and the dry runs wait for the automatic
remote check. Meanwhile the window shows only "Checking…", and Push is off. On the console, `jj git push` needs no dry
run first.

After this story the window opens at the size it last had and never changes it by itself. It lists the bookmarks and tags
at once, and Push works before the dry run answers.

The last step needs Ralph (`hitl`): the measured openings in the isolated copy, after the story loop.

## Requirements

All of them belong to R18 (Push sheet).

**Size**

- **REQ-01 — Last size:** WHEN the Push window opens, the app shall give it the size it last had, also after a restart.
- **REQ-02 — First size:** IF no size is saved, THEN the app shall open the Push window at 560 × 640.
- **REQ-03 — No own size change:** WHILE the Push window is open, the app shall not change its size because of its content.
- **REQ-04 — Scrolling:** WHILE the content is higher than the window, the list shall scroll above a footer that stays in view.

**The remote check**

- **REQ-05 — Dry run beside the check:** WHILE a remote check runs, the worker shall start a dry run without waiting for the check.
- **REQ-06 — Push beside the check:** WHILE a remote check runs, the worker shall start a push without waiting for the check.
- **REQ-07 — Automatic check:** WHEN a push starts, the app shall cancel the automatic remote check that runs.
- **REQ-08 — Reload's check:** IF a Reload waits for the check, THEN the app shall let the check go on beside the push.
- **REQ-09 — Outdated answer:** IF a push to a remote starts before a check's answer for it, THEN the app shall drop that answer.

**The early rows**

- **REQ-10 — Early rows:** WHEN the remotes are read, the window shall list the bookmarks and tags that differ from a chosen remote.
- **REQ-11 — Their content:** An early row shall show the name, the TAG mark and, per chosen remote, the "from" and "to" ids.
- **REQ-12 — Nothing claimed:** An early row shall show no checkbox, no kind and no refusal.
- **REQ-13 — First 300 ms:** Until 300 ms after the opening, the places of the checkbox and the kind shall be empty.
- **REQ-14 — Skeleton:** WHILE no dry run has answered after these 300 ms, both places shall show the Skeleton.
- **REQ-15 — Order:** The window shall list bookmarks before tags, each in the order of `jj bookmark list`, before and after the dry run.
- **REQ-16 — The dry run counts:** WHEN the first dry runs answer, the window shall show exactly their rows instead of the early ones.
- **REQ-17 — Failed read:** IF jj refuses the read of the bookmarks or tags, THEN the window shall show no early rows.
- **REQ-18 — The @ row:** WHILE its dry run is out, the row "Push @ as a new bookmark" shall keep its place, with its checkbox off and disabled.
- **REQ-19 — VoiceOver:** VoiceOver shall read an early row by its name, not as a checkbox.

**Push before the dry run answers**

- **REQ-20 — Command at once:** WHEN the remotes and the push config are read, the footer shall show the command, `jj git push`.
- **REQ-21 — Push is on:** WHILE the shown command's dry run is out, Push and ↩ shall be on.
- **REQ-22 — The same command:** WHEN the user pushes, the app shall run exactly the command that the footer shows.
- **REQ-23 — Sent at once:** WHEN the user pushes, the app shall send the push without waiting for a dry run's answer.
- **REQ-24 — After a change:** WHEN the user changes the choice, Push shall stay on while the new command's dry run is out.
- **REQ-25 — Late answer:** IF a dry run answers while the push runs, THEN the window shall go on showing the push.
- **REQ-26 — Refused:** IF jj refuses an early push, THEN the window shall stay open and show jj's text above the dry run's rows.
- **REQ-27 — Nothing to send:** IF an early push finds nothing to send, THEN the window shall stay open and show its "Nothing to push" line.
- **REQ-28 — Held key:** IF ↩ arrives as a key repeat, THEN the window shall not push.

**Design system**

- **REQ-29 — Design system:** The design system's files shall show and describe what REQ-01 to REQ-28 say about the window's look.

## Invariants & Boundaries

- Must not change: a refusal that the shown command's dry run has reported turns Push off, with its reason.
- Must not change: a running fetch or fix-it holds Push, and an empty choice turns it off.
- Must not change: what the window shows once the dry run has answered, apart from the order of the rows.
- Must not change: the window's minimum (560 × 360 × zoom), its level, and that it opens centred over the project window.
- Must not change: a fetch, `jj fix` and closing the project still wait for a running check.
- Must not change: when the automatic check runs, and what Reload's message says about a remote nobody pushed to.
- Must not change: the Settings window, whose height goes on following its tab.
- Out of scope: faster signing; choosing a mode, a remote or a row before the first dry runs answer.
- Out of scope: why Flutter hangs when a window grows.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01, 02 | The window's creation plan; a saved size in the runner | 560 × 640 as the first size; the saved size is read back | Dart test of the plan, runner test |
| REQ-03, 04 | A short list, a dry run that brings 30 rows | No size call; the list scrolls, the footer is in view | Widget test, seen failing first |
| REQ-05, 06 | A check held open, then a dry run and a push | Both answer before the check ends | Test against a real worker, seen failing first |
| REQ-07, 08 | A push during an automatic check, and during a Reload's | The first is cancelled, the second goes on | Model test, seen failing first |
| REQ-09 | An answer for the pushed remote and one for another | The badge changes only for the other one | Model test |
| REQ-10 to 12, 16 | A dry run that does not answer, then one with other rows | Names and ids first; then exactly the dry run's rows | Widget test, seen failing first |
| REQ-10 | A repository with moved, new, deleted and unchanged bookmarks and tags | The early rows are the ones the dry runs of all four modes name | Test against a real worker |
| REQ-13, 14 | 299 ms and 300 ms after the opening | Empty places, then the Skeleton; no row changes its height | Widget test |
| REQ-15 | Rows that the dry runs of the four modes name in another order | The same order before and after | Widget test, seen failing first |
| REQ-17 | A refused read of the bookmarks | No early rows; the dry run's rows come | Model test |
| REQ-18, 19 | The semantics of the window while the dry runs are out | The @ row off and disabled; an early row without a checkbox | Widget test |
| REQ-20 to 24 | A dry run that does not answer; ↩, and Push after a change | The command shows, and exactly that command is sent | Widget test, seen failing first |
| REQ-25 | Dry runs that answer while the push runs | The progress stays, and Stop still stops the push | Model test, seen failing first |
| REQ-26 | An early push of a bookmark jj refuses | jj's text, then the dry run's rows | Test against a real worker |
| REQ-27 | An early push with nothing to send | The window stays with "Nothing to push…"; no toast | Widget test, seen failing first |
| REQ-28 | ↩ held down while the window opens | No push | Widget test |
| REQ-29 | The changed cards and the UI kit in Night and Paper | As in the app, no console error | Render checks and bundle check in the repo |

Verify (Ralph, after the loop): with the copy and the triggers of Story 14.101 (30 s of rest, after the start, after a
switch from another app), five openings each. No opening has 500 ms or more between the window's first frame and its rows.
The log has no record of a blocked size call or of a wait behind a remote check.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- measurement — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-live-measurement-during-a-real-push-names-what-holds-up-th-plan.md, The causes; Proposal
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/controls/Skeleton.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/readme.md, the window list (Push)
- related — 14.67 and 14.77 (the window's height), 14.110 (when the automatic check runs)

## Notes

- Decision: 2026-12-16 (Ralph) — variant C: the real names, with a Skeleton only where the dry run is needed. No "Checking…" line in the list (it stands in the footer already) and no whole rows as a Skeleton.
- Decision: 2026-12-16 (Ralph) — pushing must be possible before the dry run has answered, because `jj git push` on the console needs none either. Who does that has not seen that a bookmark moves backwards or sideways or is deleted, nor how many commits the push signs. Hence risk medium.
- Decision: 2026-12-16 (Ralph) — the window opens at a default size the first time, later at the size it last had. When the content does not fit, the user scrolls or makes the window larger, and the new size counts from then on. This replaces the height that follows the list (Story 11.31) and "changes its size at most once".
- Decision: 2026-12-16 (Ralph) — a push cancels the automatic check; one that a Reload waits for goes on beside the push.
- Decision: 2026-12-16 (Ralph) — an early push with nothing to send leaves the window open with its "Nothing to push" line.
- Decision: 2026-12-16 (Ralph) — bookmarks first, then tags; the @ row is there from the start, with its checkbox off.
- Decision: 2026-12-16 (Ralph) — the story runs in the story loop without the measured openings; the run defers them to him.
- The rule to write down in the design system and in the code: the early rows are a preview, the dry run's rows count. They are the first thing in the Push window that the app works out itself.
- REQ-01 needs no new mechanism: Projects and jj log Configurations already open at their last size (`WindowFrameMode.full`), and the runner sets it before the window shows. The runner has saved the Push window's frame all along, so on Ralph's Mac the first opening takes the last height that followed the list, not 560 × 640.
- REQ-06: a check opens a repository of its own and touches no open session, so a push beside it is safe. A dry run and a push on the same repository still run one after the other, because they share a session. REQ-23 means that the app does not wait for the answer; a dry run already sent (about 25 ms each in Story 14.101) still ends first.
- REQ-05 and REQ-06 leave parts of the sync model without a use: what tells a Reload that its reads wait for the check because a push or a dry run waits behind it. Remove what is unused then.
- REQ-25: today a re-plan that ends makes the window ready again without asking whether a push runs. That could not happen while Push waited for the dry run.
- REQ-13 and REQ-14: 300 ms is an exception to the 150 ms in `Skeleton.prompt.md`; it goes into that file.
- Not measured: the time to read the bookmarks and tags. Similar reads took about 20 ms each in Story 14.101.
- For `project-context.md`, applied by the story loop after the gate. In the paragraph on `Isolate.run`, the sentence "A poll holds only the handle's network calls and its close: it opens a repository of its own at the workspace root (no session is shared between threads), so reads and mutations go on while it runs." becomes: "A poll holds only the handle's fetch, `fix` and close: it opens a repository of its own at the workspace root (no session is shared between threads), so reads, mutations and pushes (dry runs included) go on while it runs."
