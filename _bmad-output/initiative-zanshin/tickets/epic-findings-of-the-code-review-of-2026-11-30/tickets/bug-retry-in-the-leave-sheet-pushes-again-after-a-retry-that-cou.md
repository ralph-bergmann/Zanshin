---
id: 121
type: bug
title: "Retry in the leave sheet pushes again after a Retry that could not; \"Copied\" goes with the command it was for; the Push window's rows stay in their place [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5, R18]
after: []
refined: true
hitl: false
risk: low
severity: P2
---

# Retry in the leave sheet pushes again after a Retry that could not; "Copied" goes with the command it was for; the Push window's rows stay in their place [fix] [UI]

## Description

*(Added 2026-12-16, Ralph — items 1 and 2 deferred by the closing runs of Stories 14.118 and 14.119, item 3 seen while
looking at the Push window's Skeletons.)*

Three small bugs. They share no code; one ticket because each is small.

1. **Leave sheet, Retry** (R18). After a Retry that could not push, every later Retry does nothing. Each Retry must try again.
2. **jj log Configurations, Copy** (R5). "Copied" can stand beside a command that was not copied. It must go when the command changes.
3. **Push window, rows** (R18). The notes about signing stand above the rows and move them when the dry run answers. The rows must stay where they are.

## Reproduction

1. A push from the Push window fails. The user leaves the project, and the leave sheet offers Retry. Retry is chosen while the dry runs fail, then again once they work. Actual: the second Retry does nothing. Expected: it pushes.
2. In jj log Configurations, click Copy and select another configuration within 1.2 s. Actual: the link says "Copied" beside the other command, while the clipboard holds the first one. Expected: the link says "Copy".
3. Set `revsets.git-sign-on-push` and open the Push window. Actual: when the dry run answers, the rows move up by about 18 px (Zanshin repository) or down by about 90 px (demo repository with commits that stay unsigned). A click at that moment can hit the wrong row. Expected: no row moves.

## Cause Hypothesis

1. The Retry clears the failed push's state before it knows whether the window can push. The next Retry finds no failure and returns at once. Reproduced on 2026-12-16 with a throwaway test.
2. "Copied" is a flag that only its timer takes back. Nothing compares it with the shown command. Read in the code.
3. Both notes follow the dry run's answer: the first changes its text, the second appears. They stand above the rows. Seen in the app on 2026-12-16.

## Acceptance Criteria

**Leave sheet, Retry**

- **BUG-01 — Every Retry:** WHEN the user chooses Retry, the Push window shall plan again, also after a Retry that could not push.
- **BUG-02 — One push:** WHEN that plan allows a push, the app shall send exactly one push.
- **BUG-03 — Still not possible:** IF that plan allows no push, THEN the leave sheet shall show the earlier failure and offer Retry.
- **BUG-04 — Reported once:** The app shall report the result of a partial push once, however often the user chooses Retry.

**jj log Configurations, Copy**

- **BUG-05 — "Copied":** WHILE the shown command is the copied one, the link shall say "Copied" for 1.2 s after the click.
- **BUG-06 — Another command:** WHEN the shown command changes, the link shall say "Copy" at once.

**Push window, rows**

- **BUG-07 — Below the rows:** The notes about signing shall stand below the rows and below "Push @ as a new bookmark".
- **BUG-08 — Rows stay:** WHEN a dry run's answer changes the notes about signing, every row shall keep its place.
- **BUG-09 — Design system:** The design system's files shall describe where the notes about signing stand.

**Tests**

- **BUG-10 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-11 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Invariants & Boundaries

- Must not change: the text of the notes about signing, and when each of them shows.
- Must not change: jj's error text stands above the rows, as does the note after a push.
- Must not change: "Copied" ends 1.2 s after the click.
- Out of scope: a row whose own lines change (a refusal, an untracked note) still moves the rows below it.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | A refused push, a Retry while the dry runs fail, then a Retry while they work | One push goes out | Model test, seen failing first |
| BUG-03 | A Retry while the dry runs fail | The leave sheet shows the earlier failure with Retry | Model test |
| BUG-04 | A partial push, then two Retries | Its result is reported once | Model test |
| BUG-05, 06 | Copy, then another configuration or an edited rule within 1.2 s | "Copied", then "Copy" | Widget test, seen failing first |
| BUG-07, 08 | Sign-on-push set, with and without commits that stay unsigned; a row ticked afterwards | The first row has the same top before and after each answer | Widget test, seen failing first |
| BUG-09 | The changed design files | As in the app | Render checks and bundle check in the repo |

Verify: in the Push window of a repository with sign-on-push, the rows stand still from the first frame on.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R5 and R18
- source — `deferred:` in _bmad-output/initiative-zanshin/plan-14-118-closing-run.md (item 1) and plan-14-119-closing-run.md (item 2)
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md

## Notes

- Decision: 2026-12-16 (Ralph) — one ticket for all three bugs.
- Decision: 2026-12-16 (Ralph) — the notes about signing go below the rows. With many rows they show only after scrolling; Ralph chose this over a short line in the footer.
- Item 1: `replanFailed` (`app/lib/src/features/sync/push_sheet_model.dart`) sets `_result` and `_pushError` to null before it knows whether Push can run. After a partial push it reports the result through `onPushed` before it clears it.
- Item 1, way around it today: push in the Push window itself.
- Item 2: `_copy` and `_copied` in `app/lib/src/features/graph/revset_configs/revset_configs_window.dart`; `_CountRow` shows the link. The two other places that show "Copied" for a moment end it already when what they show changes: `CopyId` and `_PathCopyController.reset`.
- Item 3: `_SigningNote` and the note `push-signing-skipped` stand above `_Rows` in `app/lib/src/features/sync/push_sheet.dart`. They follow `signPlan`, which is null until the dry run of the shown command has answered, so it also is for a moment after each choice.
- Item 3: the texts are older than Story 14.118, but the rows stand there before the dry run's answer only since that story.
