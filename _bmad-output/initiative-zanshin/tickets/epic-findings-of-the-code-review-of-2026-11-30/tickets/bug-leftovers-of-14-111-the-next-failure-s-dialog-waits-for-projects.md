---
id: 113
type: bug
title: "Leftovers of 14.111: the next failure's dialog waits for the Projects window, a linked .gitignore, ⌃↩ [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3, R19]
context:
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
after: [111]
refined: true
hitl: true
risk: low
severity: P3
---

# Leftovers of 14.111: the next failure's dialog waits for the Projects window, a linked .gitignore, ⌃↩ [fix] [UI]

## Description

*(Added 2026-12-15, Ralph — found after the story loop of 14.110 and 14.111.)*

Three leftovers of Story 14.111. After "Open config file" in one failure's dialog, the next failure's dialog brings the Projects window in front of the Settings window the user just opened; item 8 of 14.111 tried to bring Settings back afterwards and has no effect in the running app. ⌃↩ opens no menu in the running app, although item 6 of 14.111 has green tests. And the closing run of 14.111 left one case where a rule lands in a `.gitignore` that jj does not read, while the app reports success.

A failure's dialog belongs to the Projects window and stays so. As a Mac dialog that belongs to a window does, it waits while the user works in another window of the app, and it shows when the user comes back to the Projects window.

A person does one part: the check in the running app after the build (items 1 and 3).

## Reproduction

1. **The next failure's dialog.** In an isolated copy of the build with 14.111, Zanshin in front: two projects fail to open, one with a broken user config file. "Open config file" in the first failure's dialog. Actual: Settings opens in front, and at once the second failure's dialog opens with the Projects window right behind it, in front of Settings (order: dialog, Projects, Settings, project). After OK the order is Projects, Settings, project. Expected: the second failure's dialog does not open while Settings is in front; it opens when the user comes back to the Projects window.
2. **Linked `.gitignore`** (by a throwaway test of 14.111's closing run): `a.log` tracked, `/a.log` in `info/exclude`, the project's `.gitignore` a link, then `ignore("a.log", Project, "*.log", ["a.log"])`. Actual: `Ok`, and the link's target holds `*.log`. Expected: refused, the target unchanged.
3. **⌃↩.** Same copy, Zanshin in front, a graph card focused: a real ⌃↩ press opens no menu. ⇧F10 on the same card opens the card's menu. ⌃↩ in Finder on a selected file opens its context menu, so the shortcut is on.

## Cause Hypothesis

1. The Projects window shows the next waiting failure as soon as the previous dialog is gone, whichever window is in front. A confirmation's window locks the whole app and brings the window it belongs to in front, right behind it. So the dialog takes the user out of Settings. The attempt of 14.111 to bring Settings back afterwards works against the Mac's rule that the keyboard returns to the window a closed dialog belongs to.
2. The refusal for a linked `.gitignore` holds only with nothing checked; with checked files it is left to jj, which refuses only a file that comes back tracked.
3. Not known. Two guesses: the window's first responder is still Flutter's text input view, which the runner hands back to AppKit; or the engine takes the press as ⌃↩ before AppKit turns it into its command for the context menu.

## Acceptance Criteria

- **BUG-01 — The next failure waits (R3):** WHILE the Projects window is not the app's key window, the app shall not open a waiting failure's dialog.
- **BUG-02 — Shown on return (R3):** WHEN the Projects window becomes the key window and a failure waits, the app shall open that failure's dialog.
- **BUG-03 — No raise of Settings (R3):** WHEN a failure's dialog closes with OK, Cancel or Esc, the app shall not bring Settings to the front.
- **BUG-04 — Linked `.gitignore` (R19):** IF the chosen `.gitignore` is a symbolic link at confirmation, THEN the app shall refuse the rule, whatever files are checked.
- **BUG-05 — Nothing written:** IF the app refuses a rule for a linked `.gitignore`, THEN the link's target shall stay unchanged.
- **BUG-06 — ⌃↩ (R19):** WHEN the user presses the Mac's key for a context menu on a focused graph card, the app shall open the card's menu.
- **BUG-07 — ⌃↩ elsewhere:** BUG-06 shall hold for bookmark and tag rows, the inspector's chips and its file list, where ⇧F10 opens a menu today.
- **BUG-08 — Regression tests:** WHEN the test suite runs, each new regression test shall fail without its fix and pass with it.
- **BUG-09 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record the proof in the plan, which supersedes that item's criteria.

## Invariants & Boundaries

- Must not change: a failure's dialog belongs to the Projects window and locks the app while it is open.
- Must not change: "Open config file" opens Settings on the broken file, in front.
- Must not change: a first failure while the Projects window is in front opens its dialog at once, as today.
- Must not change: `info/exclude` and the global file are still written through a link.
- Must not change: ⌃↩ in a text field does what it does today.
- Out of scope: confirmation dialogs that lock only their own window (a change of the design system and of every dialog), and remote names without jj's quotes (Story 14.114).

## Verification

| Item | Input / Condition | Expected output | Check method |
| --- | --- | --- | --- |
| 1 | Two failures, "Open config file" in the first; the Projects window's view has no focus | No second dialog | Widget test that drives the view's focus as the engine reports it |
| 1 | The same; then the Projects window's view gains focus | The second dialog opens | Widget test |
| 1 | OK, Cancel or Esc in the second dialog | Settings is not asked to the front | Widget test |
| 1 | One failure while the Projects window has the focus | Its dialog opens at once | Existing tests stay green |
| 2 | Reproduction 2; also with a folder's `.gitignore` | Refused; the target unchanged | Rust test on a real repository |
| 2 | `info/exclude` or the global file a link, a file checked | The rule is written through the link | Existing Rust tests stay green |
| 3 | A real key press of ⌃↩ (a `keyDown` event for the window, not AppKit's command sent directly) while a Flutter view has the keyboard | Flutter gets the context-menu key once | Runner XCTest; if AppKit does not turn a sent event into its command in a test, the plan says so with what was tried |
| 3 | ⌃↩ after a text field had the focus | As today in a text field; the menu on a focused card | Runner XCTest |

Verify, in the running app after the story loop: reproductions 1 and 3 with Zanshin in front, and ⌃↩ on a file row of the inspector.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3 and R19
- story — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-leftovers-of-14-106-to-14-108-the-ignore-dialog-names-as-jj.md, items 2, 6 and 8
- plan — _bmad-output/initiative-zanshin/plan-14-111-closing-run.md, `deferred:`
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md

## Notes

- Decision (Ralph, 2026-12-15): one story for these leftovers, next in the list; ⌃↩ joins as item 3.
- Decision (Ralph, 2026-12-15): item 1 follows the Mac's rule for a dialog that belongs to a window: the next failure's dialog waits until the Projects window is the key window again (Claude's proposal A). Rejected: bringing Settings back after the last dialog (14.111's item 8), and leaving the order as it is.
- Item 1: 14.111's code that asks for Settings after the last dialog (the flag `_settingsCovered` and its branch in `_failureClosed`, `app/lib/src/features/projects/projects_window.dart`) and its three widget tests go. The queue lives in `_showNextFailure` there.
- Item 1: when saving the config file in Settings opens the repaired project, the project window comes to the front and the next failure keeps waiting until the user comes back to the Projects window.
- Item 2, proposal of 14.111's closing run: `write_rule` in `crates/zanshin-jj/src/ignore.rs` refuses a linked `.gitignore` whatever is checked, with its present text (".gitignore is a symbolic link, which jj does not read"). That drops its parameter `untracks` and changes the error that `a_gitignore_that_is_a_link_is_refused_and_restored` expects (today `PathsNotIgnored`); this story may change that test.
- Item 3, where it lives: the `contextMenuKeyDown(_:)` override on `FlutterViewController` in `app/macos/Runner/AppDelegate.swift`; its tests in `app/macos/RunnerTests/RunnerTests.swift` send the command directly.
- Not tried on 2026-12-15: ⌃↩ on a file row, and VoiceOver's "Show menu" on a file row (needs VoiceOver or the Accessibility Inspector).
