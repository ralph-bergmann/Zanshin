---
id: 134
type: bug
title: "Unsaved text on the Config file page is lost when the Projects window closes last [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3, R20]
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/RevsetDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
after: []
refined: true
hitl: false
risk: medium
severity: P1
---

# Unsaved text on the Config file page is lost when the Projects window closes last [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — found while the new reviewers of the story loop were tried on old changes.)*

With no project open, the app ends when the Projects window closes. The Settings window does not keep it alive. Text that
the user typed on the Config file page and did not save is then lost without a question. The app must ask first, as it
does when the Settings window closes or the user quits with such text. The window "jj log Configurations" loses its
unsaved edits in the same way.

## Reproduction

Read in the code, not tried in the app.

1. Close the open project, so that only the Projects window shows.
2. Open Settings, go to General, choose Edit… in the scope line and type something on the Config file page.
3. Click the Projects window and close it with its red button or ⌘W.
   - **Observed:** The app ends. The typed text is gone.
   - **Expected:** The Settings window comes to the front and asks "Discard your edits to config.toml?".

## Cause Hypothesis

The Projects window's close handler asks only about a running clone or creation, and stays open for a failure or an offer
the user has not seen. It does not ask the close guards, which a quit and the closing of a project do ask.

## Acceptance Criteria

"The last window" means: the Projects window closes while no project window is open or on its way, so that the app ends.
This is decided after the question about a running clone or creation is answered.

- **BUG-01 — The question:** WHEN the last window closes and the Config file page holds unsaved text, the Settings window
  shall come to the front and ask its question.
- **BUG-02 — Cancel:** WHEN the user answers with Cancel, all open windows and the text in the window that asked shall
  stay.
- **BUG-03 — Discard:** WHEN the user answers with "Discard edits", the app shall end.
- **BUG-04 — Nothing unsaved:** IF no window holds unsaved text and nothing runs or waits, THEN the last window shall
  close without a question.
- **BUG-05 — A project is open:** WHILE a project window is open, closing the Projects window shall not ask about unsaved
  text.
- **BUG-06 — Running clone or creation:** WHILE a clone or a creation runs, its "Close while …" sheet shall come before
  any question about unsaved text.
- **BUG-07 — Rule:** The cards `Window.prompt.md`, `ConfigFilePage.prompt.md` and `RevsetDialog.prompt.md` shall state
  that closing Projects as the last window asks about unsaved text first.
- **BUG-08 — Regression tests:** New tests shall fail without the fix and pass with it, for BUG-01, BUG-02, BUG-03 and
  BUG-11.
- **BUG-09 — No-change proof:** IF the reproduction passes on today's code, THEN the implementer shall record the proof
  under `## Auto Run Result`.
- **BUG-10 — Waiting failure or offer:** IF a failure or an offer waits that the user has not seen, THEN the Projects
  window shall stay open without a question about unsaved text.
- **BUG-11 — jj log Configurations:** WHEN the last window closes and jj log Configurations holds unsaved edits, that
  window shall come to the front and ask its question.

## Invariants & Boundaries

- Must not change: the questions themselves, their texts and their buttons.
- Must not change: the questions of a quit, of closing a project and of switching it.
- Out of scope: a short text field in Settings that is not written yet. AD-11 says it needs no guard.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | Projects and Settings open, no project, unsaved text; the Projects window's close handler runs; Cancel | The question shows in Settings; after Cancel both windows are open, the text is there, the app has not ended | Widget test, seen failing first |
| BUG-01, 03 | The same; "Discard edits" | The app ends | Widget test, seen failing first |
| BUG-11 | As the first row, with unsaved edits in jj log Configurations instead of Settings | The question shows in that window; after Cancel everything stays | Widget test, seen failing first |
| BUG-04 | No unsaved text | No question, the app ends | Widget test |
| BUG-05 | A project window is open too, unsaved text | No question, Projects closes, the app goes on | Widget test |
| BUG-06 | A clone runs, unsaved text; "Stop and Close", then Cancel | First the clone's question, then the one in Settings; both windows stay | Widget test |
| BUG-05, 06 | A clone runs, unsaved text; "Wait and Close", the clone succeeds | Its project opens, Projects closes, no question in Settings | Widget test |
| BUG-10 | An unseen failure waits, unsaved text | No question in Settings, Projects stays, the text is there | Widget test |

Verify: in the running app, the steps of the reproduction end with the question.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3 and R20
- broken rule — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-11: everything that ends
  the app must ask the guards.
- design — ConfigFilePage.prompt.md, "Leaving with edits"; RevsetDialog.prompt.md; ConfirmDialog.prompt.md, the order of
  the questions on a quit; Window.prompt.md, "Projects window"

## Notes

- Decision: 2026-12-18 (Ralph) — a ticket of its own.
- Code: `_closeRequested` in `app/lib/src/features/projects/projects_window.dart` asks `askProjectsClose`, refuses while
  an unseen failure or offer waits, and then closes. The app ends in `unregister` in
  `app/lib/src/features/window/app_windows.dart`, through `exitProcess`.
- Reuse: `AppWindows.mayClose` asks the close guards. Settings (`_guard` in `settings_window.dart`) and jj log
  Configurations (`revset_configs_window.dart`) have registered theirs there. No new guard and no new dialog.
- Order: the clone's sheet, then failures and offers, then `mayClose(kind: LeaveKind.quit)` last. "Discard edits" drops
  the text at once, so nothing may refuse the closing after it. `mayClose` does not replace `askProjectsClose`: the sheet
  would get the verbs of a quit.
- Tests: a real `AppWindows` with `exitProcess` passed in, as in `app/test/app/quit_order_test.dart`. The fake `_Windows`
  in `projects_window_test.dart` only records closes, so it cannot see the app end.
  `app/test/helpers/broken_config_repair.dart` already shows Projects and Settings side by side.
- The run cannot try it in the running app (`run-rules.md`, "Background work"). The widget test is the reproduction.
