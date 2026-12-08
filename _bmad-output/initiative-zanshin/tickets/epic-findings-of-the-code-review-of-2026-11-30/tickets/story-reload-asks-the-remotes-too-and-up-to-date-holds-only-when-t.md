---
id: 67
type: story
title: "Reload asks the remotes too, and \"Up to date\" holds only when they answered [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: true
risk: medium
---

# Reload asks the remotes too, and "Up to date" holds only when they answered [feature] [UI]

## Description


*(Added 2026-12-08, Ralph — found while using the app.)*

**Motivation.** Ralph opened a project, clicked Reload and read "Up to date". A Fetch right after it changed four bookmarks. Three things play together:
- **Reload reads only locally.** `SyncModel.reload` (`app/lib/src/features/sync/sync_model.dart`) reads the project, the graph and the list of remotes. It never asks a server, so "Up to date" says nothing about the remotes.
- **No check when a project opens.** The remote check (`SyncModel.poll`, `git ls-remote`) sets the number on the Fetch button. It runs on its timer and when the app becomes active. Its first timed run comes one full interval after the project opened. The project's operation log and settings show 32 seconds between the opening and the Fetch, with an interval of 5 minutes.
- **A failed check looks like "nothing new".** The check in the background fails silently, for example when nobody confirms the 1Password dialog. Read in the code, not tried with a locked 1Password.

**Scope.**
1. Reload also runs the remote check for the default fetch remotes. It downloads nothing and writes no operation.
2. Reload's message says what the check found, for example "4 bookmarks changed on origin", and the number on the Fetch button is right at the same time.
3. When a remote does not answer or refuses, Reload's message says so with git's reason. "Up to date" shows only when every asked remote answered and nothing changed.
4. The check in the background stays silent on a failure, as decided on 2026-10-21.
5. The check also runs once when a project opens, unless "Check for remote changes" is Off.
6. The login goes its normal way: git starts SSH or a credential helper with the user's own settings, and 1Password shows its dialog as for a Fetch. The app neither suppresses nor answers it.
7. The Reload button's tooltip says that the remotes are asked.

**For the refine.**
- Whether Reload asks the remotes when "Check for remote changes" is Off.
- What Reload shows while the login dialog waits: the local reads are done long before. Whether a second click cancels the check, and whether the check has a time limit.
- What happens when a check in the background already runs, perhaps with its dialog open: Reload should not cause a second dialog.
- The words of the messages, also for several remotes of which one fails, and for tags, which the number on the Fetch button does not count.
- Whether "Reload" in the View menu and in the "out of date" notice does the same.

**Witnesses.**
- A widget test: a remote has changes, a click on Reload shows them in the message and on the Fetch button. Seen failing before the change.
- A widget test: the check fails, and Reload's message says so and not "Up to date". Seen failing before the change.
- A test: opening a project runs the check once, and with "Off" not at all. Seen failing before the change.
- A test: a failed check in the background shows no message.
- A real-worker test against a local remote: Reload writes no operation.
- In the running app, with Ralph: Reload while 1Password is locked, once confirmed and once refused.

**Non-goals.** Reload that fetches. A login dialog of the app's own. The reason why Fetch and Push are disabled (Story 14.65).

**Related:** 14.65.


## Requirements

1. **Reload asks the remotes** (R18)
   **Given** an open project with default fetch remotes
   **When** the user runs Reload: the button, ⌘R, View › Reload, or Reload in the "may be out of date" notice
   **Then** the project and the graph are read again at once, and each default fetch remote is asked what changed there
   **And** this also happens while the automatic check is Off
   **And** nothing is downloaded, and the check writes no jj operation

2. **The message says what the remotes have** (R18)
   **Given** every asked remote answered
   **When** Reload ends
   **Then** its message names the changes per remote, such as "4 bookmarks changed on origin", "2 tags changed on origin"
   or "4 bookmarks and 2 tags changed on origin"
   **And** a local result stands before it, such as "The graph is at a new operation · 4 bookmarks changed on origin"
   **And** the number on the Fetch button is right at the same time; it counts bookmarks only, as today

3. **"Up to date" is true** (R18)
   **Given** Reload
   **When** it ends
   **Then** "Up to date" shows only when nothing changed locally, every asked remote answered, and none has a change
   **And** a project without a remote still gets "Up to date" when nothing changed locally

4. **A remote that does not answer or refuses** (R18)
   **Given** a remote whose check fails, for example because the login was refused
   **When** Reload ends
   **Then** a warning says "Could not check origin: ‹git's reason›", and the whole text of git is readable
   **And** what other remotes answered and the local result stand in the same message
   **And** the failed remote keeps its last number on the Fetch button

5. **The login goes its normal way** (R18)
   **Given** a remote that needs a login
   **When** Reload asks it
   **Then** git runs with the same environment and SSH settings as for a Fetch, so 1Password or another agent shows its own
   dialog
   **And** the app neither suppresses nor answers it, and sets no time limit

6. **A second click stops Reload and Fetch** (R18)
   **Given** Reload that waits for the remotes, or a running Fetch
   **When** the user clicks its button again, or presses it with the keyboard or VoiceOver
   **Then** the check or the Fetch stops, and the button is ready again
   **And** a message says "Stopped checking the remotes" or "Fetch stopped", without a warning or an error
   **And** while it runs, the button's tooltip and VoiceOver name say that a click stops it
   **And** ⌘R and View › Reload neither stop a running check nor start a second one

7. **One check at a time** (R18)
   **Given** a check in the background that already runs, perhaps with its login dialog open
   **When** the user runs Reload
   **Then** Reload waits for that check and reports its result or its failure, and no second login dialog appears
   **And** while a Fetch runs, Reload reads only locally and does not say "Up to date"; the Fetch reports the remotes

8. **The check when a project opens** (R18)
   **Given** a project with default fetch remotes
   **When** it opens, also at the start of the app
   **Then** the check in the background runs once, unless it is Off
   **And** a check in the background that fails shows no message, as decided on 2026-10-21

9. **The words around it** (R18)
   **Given** the app
   **When** the story lands
   **Then** the setting in Settings › Project is called "Check for remote changes automatically"
   **And** the Reload button's tooltip says "Reads the project and the graph again and asks the remotes what changed there.
   Downloads nothing."

10. **With Ralph, after the story loop** (R18)
    **Given** the running app and a locked 1Password
    **When** Ralph runs Reload, once confirming the dialog, once refusing it and once stopping Reload
    **Then** he sees the result of criteria 2, 4 and 6

## Boundaries

- Must not change: what Fetch downloads and its other messages, and that the check in the background is silent on a
  failure.
- Not in this story: stopping a running push (Story 14.68), a Reload that fetches, a login dialog of the app's own.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-08): make a ticket; Reload asks the remotes, names a failure, and the check also runs when a project opens.
- The step for Ralph (hitl) is the check with a locked 1Password in the running app.
- Decision: 2026-12-08 (Ralph) — Reload always asks the remotes, also while the automatic check is Off, and the setting's
  name says "automatically". Local changes nearly always arrive by themselves, so a user who clicks Reload mostly wants to
  know about the server.
- Decision: 2026-12-08 (Ralph) — a second click stops Reload and Fetch; the same for Push is Story 14.68.
- Decision: 2026-12-08 (Ralph) — the story loop builds this story; Ralph does criterion 10 after the loop, and the story
  run defers it. Criteria 1–10 approved, with their texts.
