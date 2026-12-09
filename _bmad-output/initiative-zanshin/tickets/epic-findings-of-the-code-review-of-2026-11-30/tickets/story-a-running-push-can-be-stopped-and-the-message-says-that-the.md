---
id: 68
type: story
title: "A running push can be stopped, and the message says that the server may already have taken it [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: [67]
refined: true
hitl: false
risk: medium
---

# A running push can be stopped, and the message says that the server may already have taken it [feature] [UI]

## Description


*(Added 2026-12-08, Ralph — from the refine of Story 14.67.)*

**Motivation.** A second click stops a running Reload or Fetch (Story 14.67). A running push cannot be stopped: the Push window's Cancel and Esc do nothing while it runs (`PushSheetModel.cancel`, `app/lib/src/features/sync/push_sheet_model.dart`). So a push that waits for a login dialog or a slow server keeps the window until git gives up. The technique exists: closing the project already cancels a running push. A push differs from a Fetch in one point: the server may have taken some refs before the stop, while jj records nothing.

**Scope.**
1. The user can stop a running push in the Push window.
2. The message after the stop says that the server may already have taken some refs, and how to find out.
3. After the stop the Push window is usable again, with a preview that fits what jj knows.
4. A push that runs without the window (deleting a bookmark or a tag on the remote) can be stopped too, or the refine decides that it cannot.

**For the refine.** Which control stops the push: Cancel and Esc, or a button of its own. The words of the message, and whether it offers a Fetch. What a stop means when one of several remotes is already done.

**Witnesses.**
- A widget test: the user stops a running push, the push is cancelled, and the window is usable again. Seen failing before the change.
- A widget test: the message says that the server may have taken some refs. Seen failing before the change.
- A real-worker test against a local remote that holds the push: after the stop jj has recorded no operation for it.

**Non-goals.** Taking back refs the server already has. Stopping Reload and Fetch (Story 14.67).

**Related:** 14.18, 14.67.


## Requirements

1. **Cancel stops a running push** (R18)
   **Given** the Push window while its push runs
   **When** the user clicks the Cancel button, presses it with the keyboard or VoiceOver, or presses Esc
   **Then** the push stops
   **And** while the push runs, that button reads "Stop", and its VoiceOver name says that it stops the push
   **And** ⌘W and the red window button stay inactive until the push has stopped

2. **The window is usable again** (R18)
   **Given** a push the user stopped
   **When** the stop is done
   **Then** the Push window goes back to its ready state and works out its preview again from what jj knows
   **And** the user can change the choices and push again without closing the window

3. **The stop message** (R18)
   **Given** a push the user stopped while git ran
   **When** the window is ready again
   **Then** a note above the buttons says "Push stopped. ‹remotes› may already have taken some refs; jj recorded none of
   them. A Fetch shows what ‹remotes› has."
   **And** ‹remotes› names every remote the push reached, such as "origin and upstream", and no remote it never reached

4. **A stop before git ran** (R18)
   **Given** a push that waits behind another network call of the project, for example a check at a login dialog
   **When** the user stops it
   **Then** the push never starts, and the note says "Push stopped. Nothing was sent."

5. **Fetch from the note** (R18)
   **Given** the note of criterion 3
   **When** the user clicks its "Fetch" button
   **Then** the app fetches from the remotes the note names, as the Fetch button of the island does
   **And** the Push window works out its preview again after that Fetch

6. **jj records nothing for a stopped push** (R18)
   **Given** a stopped push
   **When** the stop is done
   **Then** jj has no operation for the push, also when an earlier remote of several took all its refs
   **And** an operation "sign commits before push" written before the stop stays, as today

7. **A push without the window can be stopped** (R18)
   **Given** a push that runs without the Push window: deleting a bookmark or a tag on the remote "now"
   **When** the user clicks the Push button of the island while it runs, or presses it with the keyboard or VoiceOver
   **Then** the push stops
   **And** while it runs, the Push button shows that it is busy, and its tooltip and VoiceOver name say "Click to stop."
   **And** a toast gives the message of criterion 3 or 4, without a warning or an error

## Boundaries

- Must not change: what a push that is not stopped does and says, Cancel and Esc while no push runs, the stop of Fetch
  and Reload (Story 14.67).
- Not in this story: taking back refs the server already has.

## Verification

- A widget test: the user stops a running push with Cancel and with Esc; the push is cancelled, the window is ready
  again with a new preview, and Push can run again. Seen failing before the change.
- A widget test: the note of criterion 3 names the reached remotes and not the others. Seen failing before the change.
- A widget test: a push stopped while it waits behind another network call says "Nothing was sent."
- A widget test: the note's Fetch button fetches from the named remotes and the preview is worked out again.
- A widget test: the island's Push button stops a remote delete, and the toast says so. Seen failing before the change.
- A real-worker test against a local remote that holds git (the `slow-git` helper of the conformance tests): after the
  stop jj has recorded no operation for the push, also with two remotes of which the first is done.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-reload-asks-the-remotes-too-and-up-to-date-holds-only-when-t.md (Story 14.67, the stop of Fetch and Reload)

## Notes

- Decided (Ralph, 2026-12-08): make a ticket of its own for Push; Reload and Fetch are in Story 14.67.
- While a check of the remotes waits at a login dialog, a push or a dry run of the Push window waits behind it, and every later read and change of that project waits behind that one, until the dialog is answered or the check is stopped — deferred by Story 14.67: the worker queues network calls per handle (_NetworkScheduler, packages/zanshin_core/lib/src/worker/zanshin_worker.dart); a Push window opened during a check in the background says only that it loads. Read in the code, not tried.
- Decision: 2026-12-09 (Ralph) — Cancel and Esc stop a running push; the button reads "Stop" while it runs.
- Decision: 2026-12-09 (Ralph) — after the stop the window goes back to ready with a note, and the note offers a Fetch.
- Decision: 2026-12-09 (Ralph) — the words of the stop message as in criteria 3 and 4.
- Decision: 2026-12-09 (Ralph) — a push without the window (remote delete) is stopped by a click on the island's Push
  button, like Fetch in Story 14.67.
- Decision: 2026-12-09 (Ralph) — criteria 1–7 approved, with their texts.
- The internal stop exists: `PushSheetModel.cancelRunning` (it also stops the dry runs) and `NetworkOperation.cancel`;
  `SyncModel.stopFetch` is the pattern for the island. A stop during the last remote's git push may come too late; then
  the push finishes and is recorded as usual (test `a_push_cancelled_during_the_last_git_push_finishes_normally`).
