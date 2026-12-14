---
id: 110
type: story
title: "Zanshin checks the remotes by itself only while it is in front [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
context:
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-reload-asks-the-remotes-too-and-up-to-date-holds-only-when-t.md
after: []
refined: true
hitl: true
risk: medium
---

# Zanshin checks the remotes by itself only while it is in front [fix] [UI]

## Description

*(Added 2026-12-14, Ralph.)*

With a locked 1Password, the login dialog comes when Zanshin asks a remote, and Reload no longer waits a minute for a dialog that never comes.

**Seen** on 2026-12-08 and 2026-12-14: Reload shows no login dialog, waits up to a minute and then says "Could not check origin: … communication with agent failed".

**Cause, from 1Password's log and Zanshin's log of 2026-12-14.** The automatic check asks ssh every five minutes, also while another app is in front. 1Password then suppresses its dialog on purpose, only marks its icon in the menu bar, and gives up after 60 seconds. The check that runs when Zanshin turns active is skipped in that minute, because one runs already, and a Reload joins it.

"Active" below means: Zanshin is the app in front. "The automatic check" is the one that the timer, an opened project or the return to Zanshin starts.

## Requirements

- **R18 — Not in the background:** WHILE Zanshin is not active, the app shall start no automatic check of the remotes.
- **R18 — At once on return:** WHEN Zanshin turns active, the app shall run the automatic check at once, as today.
- **R18 — A project that opens in the background:** IF a project opens while Zanshin is not active, THEN the app shall run its first automatic check when Zanshin turns active.
- **R18 — The timer in front:** WHILE Zanshin stays active, the automatic check shall run at the interval of the setting, as today.
- **R18 — A check that runs goes on:** WHEN Zanshin turns inactive during a check, the app shall let that check finish.
- **R18 — The log names the start:** WHEN a check starts, the release app's log shall name what started it: the timer, the app turning active, a project that opens, or Reload.
- **R18 — The log names a Reload that joins:** WHEN a Reload joins a running check, the release app's log shall say so.
- **R18 — The log names the failure:** IF a check of a remote fails, THEN the release app's log shall name the error code.
- **R18 — Nothing private in the log:** The app shall write neither a URL nor git's text about a check into its log.

## Invariants & Boundaries

- Must not change: Story 14.67's criteria. Reload joins a running check, a second click stops Reload, a login has no time limit, and the automatic check shows no message when it fails.
- Must not change: the setting "Check for remote changes automatically", its values and its texts; Off still means no automatic check at all.
- Must not change: Fetch and Push, and what the app reads from disk while it is not active.

## Verification

| Case | Input / Condition | Expected output | Check method |
| --- | --- | --- | --- |
| Not in the background | The app turns inactive, the interval passes twice | No remote is asked | Widget test, seen failing before the change |
| At once on return | Then the app turns active | Each default fetch remote is asked once | Same test |
| Opens in the background | A project opens while the app is inactive; then it turns active | No call, then one check | Widget test, seen failing before the change |
| The timer in front | The app stays active, the interval passes | One check per interval | Existing test, or a new one |
| A check that runs goes on | The check hangs, the app turns inactive, the remote answers | No cancel; the number on Fetch shows the answer | Test of the sync model |
| The log | A check from each of the four starts, a Reload that joins, a check that fails with a URL in git's text | Records at a level the release app writes, with the start and the code, without the URL | Test that reads the log records, seen failing before the change |

Verify, with Ralph after the story loop: lock 1Password, work in another app for longer than the interval, then go back to Zanshin. The 1Password icon in the menu bar showed no waiting request from Zanshin, and the dialog comes at once.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- story — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-reload-asks-the-remotes-too-and-up-to-date-holds-only-when-t.md, criteria 5 to 8
- external — https://www.1password.dev/ssh/agent/authorization, "Background requests": prompts of an app that is not in the foreground are suppressed
- external — https://github.com/microsoft/vscode/blob/main/extensions/git/src/autofetch.ts: VS Code waits for its window to be in front before it fetches by itself

## Notes

- Decision: 2026-12-14 (Ralph) — the automatic check runs only while Zanshin is in front, as in VS Code. Accepted: while another app is in front, the number on the Fetch button does not change, also when Zanshin's window is visible.
- Dropped: 2026-12-14 — Reload stops the running check and asks anew (the first plan), and the waiting check asks again on return. Tried with ssh and a locked 1Password: the dialog of a stopped request stays open, a second request opens no new one, and it fails when the first one's 60 seconds are over.
- Seen in the same try: 1Password's dialog does not take the front from the app behind it. So the dialog itself does not make Zanshin turn active again and start another check.
- Found in the 1Password docs: no way for an app to ask whether 1Password is locked or to open a suppressed dialog.
- Where it is in the code: `SyncModel.poll`, `_open`, `_schedule` and `_ask` in `app/lib/src/features/sync/sync_model.dart`; the check when the app turns active is in `app/lib/src/features/home/project_scope.dart`. A failed check is logged with `fine` today, which the release app does not write.
- The step for Ralph (hitl) is the check with a locked 1Password in the running app. The story run defers it.
