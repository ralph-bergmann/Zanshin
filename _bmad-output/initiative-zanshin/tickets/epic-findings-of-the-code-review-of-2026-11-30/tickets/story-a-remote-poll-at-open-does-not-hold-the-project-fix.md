---
id: 29
type: story
title: "A remote poll at open does not hold the project [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: high
---

# A remote poll at open does not hold the project [fix]

## Description

A remote poll no longer holds a project: its cards load while the poll runs, and closing or switching
returns at once and cancels the poll, also when the poll started with the app's activation. This closes a gap
in Story 14.3's A1, found in the running app on 2026-12-02: with a remote that never answers, the first open
after the app started left the cards as skeletons and a switch waited 75 s, until the poll failed with
`jj.network_error`. The finding is reproduced first, in a test where possible; if it does not reproduce, that
is recorded in the plan's `## Auto Run Result` with its reason and gets no fix (epic C1).

## Requirements

1. **Cards load while a poll runs** (R3)
   **Given** an open project whose remote poll never ends
   **When** the graph reads the project (its cards, the inspector, a refresh)
   **Then** the reads return while the poll still runs
   **And** a fetch or a push still waits for the poll, as today

2. **A switch or a close while a refresh waits behind a network call** (R3; A1)
   **Given** a fetch, push or remote poll that never ends, with a session refresh pending behind it (the
   refresh an app activation or an operation queues)
   **When** the user switches to another project, or closes the project
   **Then** the switch or close cancels the old project's network calls before it waits on the session's queue,
   and returns without waiting for them
   **And** each cancelled call ends as `jj.cancelled`, and the old handle is closed once it has ended

3. **A poll asked for while its sync goes away does not start** (R3; A1)
   **Given** a poll that is still looking up the remote to ask
   **When** the project's sync is disposed in that time
   **Then** no remote call starts, or the one that starts is cancelled

4. **The running app** (R3)
   **Given** a repository whose origin is `ssh://git@10.255.255.1/x.git`, opened right after the app starts,
   and a second project in the list
   **When** the app becomes active
   **Then** the cards show their descriptions while the poll still runs
   **And** a switch to another project returns at once, and the log shows the poll ending as `jj.cancelled`

## Boundaries

- Must not change: what a successful poll, fetch or push does; when and how often the poll runs.
- Must not change: a fetch or a push still holds its handle while it runs (only reads stop waiting behind a
  poll).
- Must not change: the worker side of close beyond what criterion 2 needs (14.7).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C3
- related — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-closing-a-project-cloning-and-the-menu-do-not-wait-on-the-ne.md, criterion 1 (A1)
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.1 (A1)

## Notes

- Decision: 2026-12-02 — the cards load while a poll runs: reads do not wait behind a remote poll. The poll
  only reads the remote, so the run finds a safe way for it (a lane or a handle of its own, for example) and
  shows it against a real worker; a fetch and a push keep holding their handle (Ralph).
- Cause found by tracing (2026-12-02): the activation starts the poll (`project_scope.dart:97`,
  `AppLifecycleListener.onResume`) and a session refresh (`home_page_view_model.dart:41-46` →
  `ProjectSession.refresh`, on `_serial`). The worker's `_NetworkScheduler` marks the handle busy for the poll
  and queues every handle-scoped command behind it (`zanshin_worker.dart:5453-5459`), so the refresh's read
  waits. A switch waits on `_serial`, and the sync, whose dispose cancels the poll, is disposed only after the
  switch has finished (`project_graph_host_view_model.dart:61-88`): a circular wait. A poll that starts later
  comes without a refresh, so a switch then cancels it at once.
- The gap of criterion 3: `SyncModel.poll` awaits `fetchRemotes` (`sync_model.dart:278`) without checking
  `_disposed` afterwards.
- Decision: 2026-12-02 — after the Ticket check: criterion 2 covers a fetch, push or poll with a refresh
  pending behind it, not only the poll; the switch or close cancels the old project's network calls before it
  waits on the session's queue. The fetch case is inferred from the code: reproduce it first (Ralph).
- Witness hints: a held poll or fetch in `FakeRemoteSync` plus a refresh read held behind it in the session
  test reproduces criterion 2; criterion 1 needs a real worker, with a poll the test can hold (a remote that
  never answers, or a hook in the worker's test build).
- High risk, check beyond the criteria: in the running app with Marionette, rerun Story 14.3's check (close and
  switch during a fetch to an unreachable remote; ⌘⌫ with Projects key changes nothing) as a regression check.
