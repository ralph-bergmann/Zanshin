---
id: 3
type: story
title: "Closing a project, cloning and the menu do not wait on the network or act on the wrong window [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: high
---

# Closing a project, cloning and the menu do not wait on the network or act on the wrong window [fix] [UI]

## Description

Closing or switching a project no longer waits for the old repository's fetch, poll or push (A1, the one
finding rated high), a clone no longer blocks the session (A2), and the menu, the push sheet, the log and the
"last opened" labels stop acting on the wrong window, the wrong handle or a stale clock (A3–A7, D22, D23;
report §2.1 and §10.4). Each finding is reproduced first, in a test where possible; one that does not
reproduce is recorded in the plan's `## Auto Run Result` with its reason and gets no fix (epic C1).

## Requirements

1. **Closing a project cancels its network calls** (R3; A1)
   **Given** an open project whose fetch, poll or push never ends
   **When** the user closes the project, or switches to another one
   **Then** the close or switch returns without waiting for the network call
   **And** that call is cancelled, and the old handle is closed once it has ended

2. **A clone does not hold the session** (R3; A2)
   **Given** a clone that is running from the Projects window
   **When** the user opens, closes or switches a project in the meantime
   **Then** that action runs at once, without waiting for the clone to end

3. **Closing Projects during a clone asks** (R3; A2, decision 14.d)
   **Given** a clone that is running from the Projects window
   **When** the user closes the Projects window
   **Then** a confirm dialog titled "Close while the clone runs?", with the text "‹url› into ‹folder›", offers
   "Stop Clone" (destructive), "Close When Done" and "Keep Open" (the default; Esc chooses it)
   **And** Stop Clone stops the clone as the clone form's Cancel does and closes the window; Close When Done keeps
   the window until the clone ends, then closes it; Keep Open only closes the dialog
   **And** when the clone fails after Close When Done, the window stays open and shows the clone's error
   **And** the DS card of the Projects window shows the dialog, and the ConfirmDialog card records its
   three-button variant (`design-artifacts`)

3a. **Closing Projects during a creation asks without Stop** (R3; A2, decision 14.d)
   **Given** a creation (init or convert) that is running from the Projects window
   **When** the user closes the Projects window
   **Then** the same dialog offers only "Close When Done" and "Keep Open" (the default)

4. **Uncaught asynchronous errors reach the log** (R3; A3)
   **Given** an asynchronous error that no code catches
   **When** it happens in a release build
   **Then** the app's log holds it, written through the logging façade

5. **Graph commands act only on a key project window** (R3; A4)
   **Given** the Projects window (or any other non-project window) is key
   **When** the user opens the menu bar or presses a Change, Go or graph View shortcut (for example ⌘⌫)
   **Then** those items are disabled and the graph is unchanged
   **And** with the project window key they are enabled as before

6. **A failed push leaves the pushing state** (R3; A5)
   **Given** the push sheet runs a push
   **When** the push fails with any error, also one that is not an FFI error
   **Then** the sheet leaves its pushing state and shows the failure

7. **The "Opened" toast goes with its repository** (R3; A6)
   **Given** the "Opened" toast of a project, with its Track action
   **When** the session's repository changes (close or switch)
   **Then** the toast is gone, so Track never runs on a closed handle

8. **The push sheet's Fetch goes through sync** (R3; A7)
   **Given** the push sheet offers its Fetch fix-it
   **When** the user runs it
   **Then** it runs as the project's fetch does, so the status dot and the badge show it running and end with it

9. **"1d ago" is never older than "yesterday"** (R3; D22)
   **Given** a time more than 24 hours ago
   **When** its relative label is shown (last opened, and wherever else the same label is used)
   **Then** the label counts calendar days: the day before today is "yesterday", two calendar days back is "2d ago"
   **And** for example Sunday 23:00, seen on Tuesday at 00:30, reads "2d ago"

10. **Labels in an idle Projects window stay current** (R3; D23)
    **Given** an active Projects window whose model does not change
    **When** a minute passes
    **Then** the "last opened" labels show the new time

## Boundaries

- Must not change: what a successful fetch, poll or push does; the clone form's own Cancel; the menu items'
  behavior while the project window is key.
- Must not change: the worker side of close (14.7).
- Non-goal: splitting `projects_tree.dart`, `projects_window.dart` or `push_sheet.dart` (14.13).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C3, decision 14.d
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.1 (A1–A7), §10.4 (D22, D23), §11.3 (T8), §12.2 (T29–T31), §12.3 (T39, T43)
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md (the prompt of item 3)
- design — _bmad-output/implementation-artifacts/design_system/components/window/window.card.html, Projects window (the DS card of item 3)
- related — 14.7 (the worker side of close), 14.18 (push sheet), 14.13

## Notes

- Decision: 2026-12-01 — the prompt of decision 14.d is a ConfirmDialog in the Projects window: "A clone is still
  running", "‹url› into ‹folder›", buttons "Stop Clone" (destructive), "Close When Done", "Keep Open" (default, Esc).
  A creation (init, convert) cannot be stopped, so its prompt has only "Close When Done" and "Keep Open" (Ralph).
- Decision: 2026-12-01 — after the Ticket check: the title is the question "Close while the clone runs?", as the
  ConfirmDialog rule asks; the three buttons stay and the ConfirmDialog card records that variant. A clone that
  fails after Close When Done leaves the window open with its error (Ralph).
- Witness hints (from the ticket's first version): `FakeRemoteSync.cancel` records its call and ends a held call
  as cancelled; today it is empty (T8). `FakeProjectRepo.close()` can be held, and `read` and `trackBookmarks`
  fail after it, as a closed handle does (T39). `home_page_test.dart:521-538` expects Track on the old repository
  after a switch (T30); it changes with item 7. The menu test's rig makes the main window key, and one test with
  Projects key expects the Change items off (T31). `relative_time_test.dart:21-22` changes with item 9 (T29). The
  Projects window takes its clock from outside, so a test can set it (T43). A5's witness throws an error that is
  not an FFI error from the stand-in's push.
- High risk, check beyond the criteria: in the running app (Marionette), close and switch a project while a fetch
  to an unreachable remote runs; press ⌘⌫ with Projects key and see the graph unchanged.
