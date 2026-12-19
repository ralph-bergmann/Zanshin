---
title: "Story 14.135 closing run: About Zanshin is grey while a dialog is open, and an open About panel takes no keys"
type: bugfix
ticket: ''
created: '2026-12-19'
status: built
baseline_revision: 'bcf09c7c1c60d62c83248d8bd281f32c6f05ecaa'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: []
deferred:
  - summary: >-
      For Ralph: AD-11 says that `AppWindows` holds every window of the app, but it does not hold the About panel and the
      folder panel.
    evidence: |-
      Both are panels of macOS that Zanshin does not open through `AppWindows`. A rule for every window of the app, such
      as the one for an open dialog, does not reach them there. Older than this run. The decision stays the same, only
      its words are too wide.
      Document: _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-11, the first point.
      New text of the point: "`AppWindows` must hold every window that Zanshin opens itself under a key and never open a
      key twice. Only the splash window has no key. There is one project window, whichever project it shows.
      `AppWindows` does not hold the panels of macOS, the About panel and the folder panel. A rule for every window of
      the app must also cover them, in the macOS Runner."
    location: >-
      _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md:273
    severity: low
    resolved: >-
      2026-12-19 — fixed: AD-11 has the new text (Ralph, 2026-12-19).
---

<intent-contract>

## Intent

**Problem:** One item that Story 14.135 deferred. About Zanshin stays on while a dialog is open. Its panel becomes key, so ↩ and Esc no longer reach the dialog, and the panel can be closed only after the answer. A panel that was open before the dialog can take the keyboard the same way. The card `ConfirmDialog.prompt.md` says: "No other window of the app comes to the front or becomes key".

**Approach:** About Zanshin is grey while a dialog is open, as AppKit does in a modal session (Ralph, 2026-12-19). The menu model says so through `zanshin/menu_state`, and the runner greys the item, as for Minimize and Zoom. An About panel that is already open stays open and takes no input, and when it becomes key, the dialog gets the keyboard back, as from every other window. The design rules and the class comment of `AppMenuModel` no longer name About Zanshin as an exception.

</intent-contract>

## Implementation Notes

Oneshot: one entry in the menu model's state, one condition less in the runner, and their tests, comments and design rules.

- The item is real, read in the code. `AppMenuModel._appMenu` builds About as a `PlatformProvidedMenuItem`, which has no enabled state. `WindowFrameStore.keyChanged` returns early for a window without a placement, and the About panel has none.
- `MenuStateChannel.apply` sets `isEnabled` by selector in every top menu, so it needs no change: the model only sends `orderFrontStandardAboutPanel:` beside the three window items. The engine copies a system item anew for each menu bar and turns `autoenablesItems` off, so the value holds until the next build, and each build is followed by an `apply`.
- `windowItemsEnabled` follows the key window only. About follows `_dialogOpen`, as the app's own items do, so the entry goes into `nativeState`.
- `keyChanged` leaves out windows that the store does not hold. Without that condition the About panel is treated like the project window. The folder panel is the only other panel of the app. It is a sheet of the Projects window, and no dialog has one, so no dialog loses a panel of its own.
- `pinOthers` already takes the title-bar buttons and the moving away from every window of the app, and `admit` drops the clicks on it, so an open About panel needs nothing more there.
- Seen in the runner test with the system's own About panel: before the change it lay in front of the dialog and kept the keyboard. It also lay in front after Zanshin lost the focus, because `activationChanged` puts the windows back in order without the panels, which `NSApp.orderedWindows` leaves out. While a dialog is open, it now puts an open panel behind the window that the dialog belongs to. `restack` and `activationChanged` both need that window, so the list of them is the property `dialogChain` now.
- The engine's popup windows are panels too (`FlutterPopupWindow`). They are child windows of the window they belong to, so the new code leaves them alone. The app's dialogs are no panels: `createDialogWindow` makes an `NSWindow`.
- The test of a window that the store does not hold said that such a window is left alone. It is now the test of the About panel and uses the system's panel, not a stand-in.

Files: `app/lib/src/app/menu/app_menu_model.dart`, `app/macos/Runner/WindowFrameStore.swift`, their tests `app/test/app/menu/app_menu_model_test.dart` and `app/macos/RunnerTests/RunnerTests.swift`, the design system's `readme.md` ("MENU BAR & SHORTCUTS") and `ConfirmDialog.prompt.md`.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass

The lenses read the diff before the fixes. In that diff `activationChanged` took its order from `NSWindow.windowNumbers(options: .allSpaces)` instead of `NSApp.orderedWindows`. "The list" in the rows below is that one.

- verdicts: 27 findings — high 0, medium 2, low 17, false 8, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The card says that VoiceOver reaches no content of another window, but the texts of an open About panel stay readable. — True, read in the code: `ZanshinWindowRoot` hides the content of the app's Flutter windows, and the panel is none. The card names the exception now.
  - `[medium]` `[patch]` (blind-hunter) The list has no promised order for windows on another Space. — `NSWindow.h`: "Windows on the active space are returned in z-order." Nothing is said about the others, and the windows are put in this order each time Zanshin gains or loses the focus, also without a dialog. A wrong order was not seen. The line is back as it was before this run, and only an open panel is moved, only while a dialog is open.
  - `[low]` `[patch]` (blind-hunter) The list holds child windows too, and ordering them on their own moves them away from their window. — The list is gone. The new code leaves out panels that are a child window.
  - `[low]` `[patch]` (blind-hunter) The list leaves out a sheet, so a dialog could end up between Projects and its folder panel. — Not tried. The list is gone, and the new code leaves a sheet alone.
  - `[false]` `[reject]` (blind-hunter) The folder panel as a modal panel without a window would lose the keyboard to the dialog. — `DirectoryPanel` runs it that way only when the asking view has no window. The button that asks is in a window, and an open dialog takes the clicks on it away.
  - `[low]` `[patch]` (blind-hunter) The comment of `keyChanged` names an About panel that comes after the dialog, which the grey item now rules out. — It can still come from a menu that was open when the dialog opened. The comment says so now.
  - `[low]` `[patch]` (blind-hunter) The About panel stays open for the next tests when the new test stops early. — A `defer` closes it.
  - `[low]` `[reject]` (blind-hunter) The runner's tests read the window order in three ways. — `order(of:)` is as before this run. The new test needs its own way, because `orderedWindows` leaves out panels, and says so. The third way is in two older tests.
  - `[low]` `[patch]` (blind-hunter) `activationChanged` changes the order without a dialog too, for example with Push and an About panel, and no test covers it. — The second finding again. Without a dialog it does what it did before this run.
  - `[false]` `[reject]` (blind-hunter) Bring All to Front stays on, against the rule of the greyed items. — "MENU BAR & SHORTCUTS" names it as an exception, and the item of this run is About Zanshin only.
  - `[false]` `[reject]` (blind-hunter) The dated entries in `readme.md` have none for this change. — The entry of 2026-12-19 says "except the few named in 'MENU BAR & SHORTCUTS'". That stays true.
  - `[false]` `[reject]` (blind-hunter) The plan of Story 14.135 still lists the item as deferred. — That plan is finished and this run must not touch it. This names no defect in the code.
  - `[low]` `[patch]` (blind-hunter) The name of the Dart test says "any window", but it covers two. — It names the project window and Projects now.
  - `[medium]` `[patch]` (edge-case-hunter) The list has no promised order for windows on another Space. — The second finding again.
  - `[low]` `[patch]` (edge-case-hunter) The list holds child windows. — The third finding again.
  - `[false]` `[reject]` (edge-case-hunter) The folder panel without a window would lose the keyboard. — The fifth finding again.
  - `[low]` `[patch]` (edge-case-hunter) The test helper `order(of:)` lists only windows on the screen, so tests could fail while another app is in full screen. — The helper is as before this run. The new test asks for the windows of all Spaces.
  - `[low]` `[reject]` (intent-alignment) No test sends what the menu model says through a menu bar that the engine built. — Both halves are tested with the same selector, and Minimize and Zoom are tested no further. It needs the whole app, so it is on the list for Ralph.
  - `[false]` `[reject]` (intent-alignment) The About test checks that the dialog asks to be key, not that typed keys reach it. — `testAfterAnotherWindowBecameKeyWhileAConfirmationIsOpenTheKeysReachTheConfirmation` checks that for the same path, `keyChanged` and `restack`.
  - `[false]` `[reject]` (intent-alignment) The plan has no result yet. — It was not finished when the lens read it. This names no defect in the code.
  - `[false]` `[reject]` (intent-alignment) `keyChanged` now acts for every window that the store does not hold, not only for About. — The folder panel is the only other one that can become key. It is a sheet of Projects, and the rule is for every window of the app.
  - `[low]` `[patch]` (intent-alignment) `activationChanged` is older code and acts without a dialog too. — The second finding again.
  - `[low]` `[patch]` (project-rules) The new test says "confirmation", which the glossary rules out. — Its name, its variable and its messages say "dialog". The older tests keep their names.
  - `[low]` `[defer]` (project-rules) AD-11 says that `AppWindows` holds every window of the app, and the About panel and the folder panel are not in it. — True, and older than this run. It is in `deferred:` with the new text, for Ralph.
  - `[low]` `[patch]` (design-and-wording) The card says "About panel". A panel is something else in the glossary, and `readme.md` says "About window". — The card says "About window".
  - `[low]` `[patch]` (design-and-wording) The card says that VoiceOver reaches no content of another window. — The first finding again.
  - `[low]` `[patch]` (design-and-wording) The new test says "confirmation". — The finding of project-rules again.

The lens `verification-gap` reported no finding.

## Verification

**Commands:**
- `cargo make test-app test/app/menu/app_menu_model_test.dart` -- expected: all pass
- `cargo make test-app test/app test/features/window test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-runner` -- expected: all XCTests of the runner pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Manual checks (if no CLI):**
- The menu bar and the About panel are native, so the catalogue does not show them, and a run must not start the app. Ralph looks at them in the app.

**Outcomes** (2026-12-19, on the final code):

- `cargo make test-app test/app/menu/app_menu_model_test.dart` -- 45 passed
- `cargo make test-app test/app test/features/window test/macos test/l10n test/architecture test/widgetbook` -- 1078 passed
- `cargo make --allow-private test-runner` -- 61 of 61 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --set-exit-if-changed` on both Dart files -- no change
- The look at the UI was not done: nothing of this is in the catalogue
- No Rust, FFI or schema file changed. The full gate was not run (gate rule)

**Witnesses:**

- `app/test/app/menu/app_menu_model_test.dart`, "a dialog over the project window or Projects greys About Zanshin until it is gone": `Expected: true Actual: <null>` without the entry in `nativeState`, and `Expected: false Actual: <true>`, "a dialog over main", with About always on. The test had the name "a dialog over any window …" then
- The same file, "nativeState titles and greys the window items after the key window's full screen": `missing map key 'orderFrontStandardAboutPanel:'`, before the change
- `app/macos/RunnerTests/RunnerTests.swift`, `testAnAboutPanelOpenBeforeADialogStaysOpenAndTakesNoInputUntilTheAnswer`, before the change of `keyChanged`: `("0") is not equal to ("1")`, the dialog did not ask to be key again, and the order was About panel, dialog, Settings, project window
- The same test with the new order of the panels in `activationChanged` taken out for one run: the order was About panel, dialog, Settings, project window, "nor does it cover the dialog once Zanshin is not active"
- The line about About Zanshin in `testApply…` passed before too, because the runner greys by selector already. It guards the selector

## Auto Run Result

Status: built

**Summary:** The one item is fixed. About Zanshin is grey while a dialog is open, and an About panel that was open before takes neither the keyboard nor a click from the dialog.

1. About Zanshin stays on while a dialog is open, and its panel takes the keyboard: **fixed**. The menu model sends the item's state through `zanshin/menu_state`, and the runner greys it, as it does for Minimize and Zoom. "MENU BAR & SHORTCUTS" and the class comment of `AppMenuModel` no longer name it as an exception.

**An About panel that is already open when a dialog opens** stays open until the answer:

- The dialog lies in front of it, also when Zanshin loses the focus.
- It cannot be closed or moved, and clicks on it are dropped. This was so before this run.
- When it becomes key, for example through Mission Control, the dialog is key again at once, so ↩ and Esc reach the dialog.
- VoiceOver can still read its texts. This is read in the code, not tried.
- After the answer it works as before.

**Files changed:**

- `app/lib/src/app/menu/app_menu_model.dart` -- About Zanshin in the state for the runner, and the class comment
- `app/macos/Runner/WindowFrameStore.swift` -- a window that the store does not hold also gives the keyboard back to the dialog, and an open panel stays behind it when Zanshin gains or loses the focus
- `app/test/app/menu/app_menu_model_test.dart` -- a test of the grey item
- `app/macos/RunnerTests/RunnerTests.swift` -- a test with the system's About panel in place of the one that said it is left alone, and About in the menu bar test
- `_bmad-output/implementation-artifacts/design_system/readme.md` -- "MENU BAR & SHORTCUTS": About Zanshin is greyed
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md` -- the same, and the About window that was already open

**Review:** 27 findings of six lenses. Patched: 8 entries, 1 medium (the order of the windows on another Space) and 7 low (the sentence on VoiceOver; the comment of `keyChanged`; the test that left its panel open; the name of the Dart test; the test helper; "confirmation" in the new test; "About panel" in the card). Deferred: 1 entry, low, AD-11. Rejected: 10 findings, with their reasons in the triage log (the folder panel without a window, twice; three ways to read the window order in the tests; Bring All to Front; no dated entry in `readme.md`; the plan of Story 14.135; no test through the engine's menu bar; the check of the keyboard in the About test; the unfinished plan; `keyChanged` for every window).

**Follow-up review:** not recommended. One patched entry was medium, none high.

**Verification:** the checks and their outcomes are above. The full gate was not run (gate rule of the loop).

**To look at**, all of it only in the whole app:

- Open a dialog, for example the one that asks before a bookmark is deleted: Zanshin › About Zanshin is grey. After the answer it is on again.
- Open About Zanshin first, then that dialog. The dialog lies in front. Choose the About window in Mission Control: the dialog comes back in front, and Esc cancels it. Switch to another app and back while the dialog is open: the About window does not cover it.

**Residual risks:**

- The fix for the window order on another Space was written after the review. My own reading and the runner's tests cover it, no second reviewer.
- An About panel on another Space than the dialog was not tried.
