---
title: 'While a confirmation is open, no other window of the app comes to the front'
type: bugfix
ticket: 86
created: '2026-12-10'
status: built
baseline_revision: 'b260870b33085944ef66a3f1dda5df27bebe69ad'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-while-a-confirmation-is-open-no-other-window-of-the-app-come.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      With a confirmation open, ⌘`, the Window menu, the Dock menu or Mission Control may still show another Zanshin window in front or key for a moment, or AppKit may order it front after the key notification and undo the restack.
    evidence: |-
      Review of 2026-12-10 (blind, edge and intent lenses). The fix restores the stack after `NSWindow.didBecomeKeyNotification`; whether AppKit orders the window front before or after posting it, and whether a flicker shows, needs real ⌘` input with Zanshin active, which computer use could not drive in this run ("user interrupt", full-screen control unanswered).
    location: >-
      app/macos/Runner/WindowFrameStore.swift keyChanged, restack
    severity: medium (unverified)
  - summary: >-
      Real-screen check of the fix (requirements 1 to 6) is open: with a confirmation over Settings, a click on the project window, ⌘` and ⇧⌘`, the Window menu (entries shown disabled), Mission Control or the Dock menu, and keys typed afterwards; then the same after Cancel and after Esc.
    evidence: |-
      App check of 2026-12-10: every computer-use click and key was aborted ("user interrupt"), `app_menu` reads every item disabled while Zanshin is in the background, Mission Control cannot be driven, and Marionette's Esc reached another window. Before the fix nothing was reproduced either; Ralph's observation in the ticket stands. The Window-menu entries are disabled when menu tracking begins; if they still show enabled, move the update to modal open and close (Design Notes).
    location: >-
      app/macos/Runner/WindowFrameStore.swift updateWindowsMenu, keyChanged, admit
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** Since Story 14.77 a confirmation is an app-modal dialog window, but the runner's modal monitor (`WindowFrameStore.admit`) only drops mouse, scroll and gesture events. A click (Ralph saw it), ⌘`, the Window menu and probably Mission Control still bring another Zanshin window (the project window) in front of the window the confirmation belongs to (Settings), and may make it key so it takes keys.

**Approach:** In the runner only: while a confirmation window is open, (1) whenever another Zanshin window becomes key, or a mouse down on another window is dropped, the store puts the stack back — the window the confirmation belongs to in front of the app's other windows, the confirmation key and in front of it; (2) when menu tracking begins, the Window menu's entries for the app's other windows are disabled (enabled again once no confirmation is open). Reproduce first in the running app and record what each path does.

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–6 hold with their texts (R3). Requirement 1 is recorded in the plan's Verification notes before the fix: for the click, ⌘` (and ⇧⌘`), the Window menu and Mission Control, whether the project window comes in front of Settings and whether keys typed afterwards reach it; a path the run cannot drive (Mission Control, a refused real click) is recorded as not reproduced with the reason, and Ralph's observation from the ticket stands for it.
- Unchanged: the confirmation's content, buttons and keys; Story 14.77's window order when Zanshin loses focus (`activationChanged`, `testLosingFocusKeepsTheWindowsOrderAmongThemselves` stays green); other apps' windows (the store never orders a Zanshin window above another app's window while Zanshin is inactive, and the key guard acts only on windows the store holds a placement for).
- Every existing RunnerTest stays green. Comments name no story or ticket. Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash. Checks and subagents run in the foreground; only the app under check runs in the background and is stopped at the end. The implementer does not commit.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A native `runModal` or `beginModalSession` (Story 14.77's non-goal); swizzling or dynamic subclassing of the engine's window class; hiding other windows or removing them from the Window menu instead of disabling their entries.
- Changes in `crates/`, `packages/`, or Dart code under `app/lib` (the defect and the fix are in the runner); publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | Click | project window, Settings in front of it, a confirmation over Settings; click the project window | the click is dropped; Settings stays in front of the project window, the confirmation key and in front | if the window server ordered the project window first, the store orders Settings and the confirmation back above it at once |
| R3 | ⌘` / ⇧⌘` | same state; the project window becomes key | Settings in front of the project window again, the confirmation key; keys typed next reach the confirmation | – |
| R3 | Window menu | same state; open the Window menu | the project window's and Settings' entries are disabled | – |
| R3 | Mission Control / Dock menu | same state; pick the project window | the confirmation and Settings come back to the front, the confirmation key | – |
| R3 | Two confirmations | a confirmation over a confirmation over Settings | the chain comes back front to back: newest, older, Settings; only the newest is key | – |
| R3 | Foreign window | a non-store window (About panel) becomes key | left alone | – |
| R3 | After close | the confirmation closed by a button or Esc | another window becomes key and comes to the front as usual; Window menu entries enabled | – |

</intent-contract>

## Code Map

- `app/macos/Runner/WindowFrameStore.swift` -- all of the fix.
  - `modals` / `modalOrder` (:142) — newest modal = `modalOrder.last`; `placements[id].over` (:113) is the window a confirmation belongs to (Dart sends the owner window's handle as `over`, `sheet_windows.dart`); nil when the owner closed or was unknown.
  - `init` (:154) installs the app-activation observers; add the new observers there (key changes: `NSWindow.didBecomeKeyNotification`, object nil; menu tracking: `NSMenu.didBeginTrackingNotification`, object nil) and remove them in `deinit` like `activationObservers`.
  - `admit` (:546) — the dropped mouse-down branch calls `modal.makeKeyAndOrderFront(nil)`; replace with the shared restack.
  - `forget` (:495) — runs on will-close; the guard is inert once `modalOrder` is empty.
- `app/macos/Runner/WindowingBootstrap.swift` -- `MenuStateChannel` (:81) sets `NSApp.windowsMenu` to the engine-built Window submenu, whose `autoenablesItems` is `NO`; AppKit adds one entry per listed window to it (action `makeKeyAndOrderFront:`, target the window). Read only; do not change.
- `app/macos/RunnerTests/RunnerTests.swift` -- helpers: `visibleProjectWindow`, `plainWindow`, `restore(messenger, window, key:, chrome:, frame:, level:, over:)`, `modalWindow(_:key:over:)` (:742), `mouseDown(on:)` (:753), `KeyRecordingWindow.madeKey` (:1044), `handle(of:)`, `frames` (UserDefaults cleanup). The test host is never the active app: `isKeyWindow` stays false and AppKit posts no key change, so a test posts `NSWindow.didBecomeKeyNotification` itself and asserts `NSApp.orderedWindows` and `madeKey` (as the 14.77 tests do).
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md` (:54) and `readme.md` (:118 area) -- the confirmation-window sentence.
- Continuity (Story 14.77 plan, `story-a-confirmation-that-another-window-can-cover-becomes-a-dialo-plan.md`): its deferred entry "another Zanshin window may still become key through ⌘`, the Window menu or Mission Control" is this story; the app check set-up (debug build, isolated home, Marionette, `CGWindowListCopyWindowInfo` for levels and order, computer-use `app_screenshot`) and its limits (real clicks and drags were refused or interrupted) are in its Verification notes.

## Tasks & Acceptance

**Execution:**

- [x] reproduce (requirement 1) -- debug build of the app (`cargo make build`, then `flutter run -d macos` from `app/` in the background, isolated home as in 14.77's check), a project with a remote (e.g. `scripts/test-repos/slow-push.sh`), Settings open, Settings › Remotes › remove a remote so the confirmation shows; then try the click, ⌘`, ⇧⌘` and the Window menu (computer use `app_click`, `app_key`, `app_menu`) and Mission Control if reachable; after each, read the window order and the key window (CGWindowList order; type a key and see where it lands) and record per path what happened, or that it could not be driven and why. Do not work around a refused computer-use action.
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- witness tests first, each run red: (a) a mouse down on the project window, ordered in front of Settings, while a confirmation over Settings is open is dropped and leaves the order confirmation, Settings, project window; (b) the project window ordered front and reported key (posted `didBecomeKeyNotification`) while the confirmation is open: same order, `madeKey` of the confirmation 1; (c) two confirmations: the chain comes back newest, older, Settings; (d) a window the store does not hold becoming key is left alone; (e) the Window menu: with `NSApp.windowsMenu` set to a test menu (restored after) holding entries for the project and Settings windows, a posted `NSMenu.didBeginTrackingNotification` disables both while the confirmation is open and enables them after it closed; (f) after the confirmation closed, (a) and (b) change nothing.
- [x] `app/macos/Runner/WindowFrameStore.swift` -- the restack, the key guard, the Window-menu update (Design Notes); update the class doc's `modal` bullet.
- [x] design system -- `ConfirmDialog.prompt.md` :54: while it is open no other window of the app comes to the front or becomes key (click, ⌘`, the Window menu, Mission Control), and the Window menu's entries for them are disabled; one dated line in `readme.md`.
- [ ] app check (`[UI]`) (partly done: real input could not be driven, see Verification notes) -- repeat the reproduction on the fixed build and record each path's result; then close the confirmation (Cancel, and once Esc) and check that ⌘`, a click and the Window menu work as usual.

**Acceptance Criteria:**

- R3: WHILE a confirmation window is open, WHEN another window of the app becomes key or takes a dropped mouse down, the system shall bring the window the confirmation belongs to in front of the app's other windows and make the confirmation key and frontmost.
- R3: WHILE a confirmation window is open, the Window menu shall show the entries of the app's other windows disabled.
- R3: WHEN no confirmation window is open, the system shall leave key changes, window order and the Window menu's entries as AppKit makes them.

## Implementation Notes

- After review (2026-12-10): the key guard also restacks when the newest confirmation itself becomes key, so a confirmation opened over a window that lies behind another Zanshin window (on quit, the leave sheet over the project window while Settings is still in front) brings that window in front behind it. A window the confirmation owns and a window the store does not hold are still left alone. `restack` does nothing while the newest confirmation is not visible yet: the store holds it from its restore on, but it stays hidden until its first frame, and showing it early would show an empty window.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 21 findings — high 0, medium 3, low 9, false 2, maybe-false 7
- findings:
  - `[low]` `[patch]` (blind) The DS text says the owner comes back "in front of the others", but `orderFront` orders within a level, so a floating Push or Configurations window stays above a normal-level owner — both DS lines now say "in front of the app's other windows of its level (Push and jj log Configurations still float above it)".
  - `[low]` `[patch]` (blind) `restack` shows a confirmation that is registered but still hidden before its first frame — `restack` now does nothing while the newest modal is not visible; witness `testAConfirmationNotShownYetIsNotShownByAKeyChange`, red without the guard ("no empty confirmation window shows", `madeKey` 2 ≠ 0).
  - `[medium]` `[patch]` (blind) Key changes Dart starts (a quit's next guard `activate`/`raise`) while an answered confirmation is still registered are reversed — the old confirmation's destroy runs on `Timer.run` after the frame, its `onClosed` completes the guard first, so the next window's raise is undone and the leave sheet then opens over a project window that lies behind Settings. Fixed: the newest confirmation becoming key also restacks, bringing its owner in front behind it; witness `testAConfirmationOpenedOverAWindowBehindAnotherBringsThatWindowInFrontWhenItBecomesKey`, red without it (order confirmation, Settings, project window).
  - `[low]` `[patch]` (blind) DS line "a click on the scrim or on another window does nothing" reads against the new sentence — now "does not cancel".
  - `[low]` `[patch]` (blind) The Dock menu is in the code's comments but not in the DS text — added next to Mission Control in both DS lines.
  - `[low]` `[reject]` (blind) `restack`'s invisible-`over` stop, loop guard and floating owner are untested — one-condition branches; `over` is only ever an already-open placement, so a loop cannot form; tests add little.
  - `[false]` `[reject]` (blind) The Window-menu test does not check the confirmation's own entry stays enabled — a confirmation window has the `alert` chrome, which sets `isExcludedFromWindowsMenu` (`testTheAlertChromeHidesTheTitleBarButtons`), so it never has an entry.
  - `[low]` `[reject]` (blind) `updateWindowsMenu` disables entries of windows the store does not hold while `keyChanged` ignores them — requirement 4 asks that every other window's entry is disabled, as a native app-modal dialog does; a non-store window with a Window-menu entry does not exist in the app (panels are excluded).
  - `[maybe-false]` `[defer]` (blind) ⌘` and the Window menu briefly order the other window front and make it key before `restack` puts it back (flicker); the `init` comment's claim that ⌘` reaches no event the monitor sees is unshown — grouped with the edge-case row on AppKit ordering after didBecomeKey; settle on the real screen. The plain-language nit on the `keyChanged` doc comment was patched (new wording).
  - `[low]` `[patch]` (edge) A held window becoming key before the modal is shown makes `restack` show it blank — same as the blind row above; fixed with it.
  - `[maybe-false]` `[defer]` (edge) AppKit may order the new key window front after posting didBecomeKey (⌘`, Window menu), undoing the restack — if true medium; settle by ⌘` with a confirmation open in the running app (computer use could not drive it in this run).
  - `[maybe-false]` `[reject]` (edge) A child panel or sheet of a held window, not in placements, can become key — the app opens no native child panel or sheet on its Flutter windows while input is dropped; if true, low.
  - `[medium]` `[patch]` (edge) A new confirmation opening while its owner lies behind other windows leaves the owner covered — same root as the blind quit row; fixed with it.
  - `[medium]` `[patch]` (edge) `raise(window)` for a new leave question while another confirmation is still registered is undone — same root as the blind quit row; fixed with it.
  - `[low]` `[reject]` (edge) A confirmation that opens or closes while a menu is already open leaves the entries stale for that menu session — needs a confirmation appearing during menu tracking; the next tracking corrects it; a further call site adds code for a rare case.
  - `[low]` `[patch]` (edge) Claim: the owner is still covered by floating windows — true by design (Push and Configurations float while active); the DS text now says so (same patch as the first blind row).
  - `[maybe-false]` `[reject]` (edge) Claim: app windows outside the store can still become key — same as the child-panel row; if true, low.
  - `[maybe-false]` `[defer]` (intent) The diff restores after the fact (reading B), not prevention: the other window may come front and be key for a moment — grouped with the AppKit-ordering row; settle on the real screen.
  - `[false]` `[reject]` (intent) Window-menu scope C1 vs C2 (Settings' entry disabled too) — a native app-modal dialog leaves only its own window enabled; requirement 4 says "the app's other windows", and Settings becoming key would be undone anyway.
  - `[maybe-false]` `[defer]` (intent) Requirement 1 recorded as not reproduced: no click, ⌘`, Window-menu pick or Mission Control could be driven, and keys typed afterwards were not tried — the real-screen check is Ralph's; deferred with what to check.
  - `[maybe-false]` `[defer]` (intent) Requirement 6 in the app: Esc did not reach the confirmation through Marionette, and ⌘`, a click and the Window menu after the close were not tried — grouped with the real-screen row.

## Design Notes

**Restack** (one private method, used by `admit` and the key guard): walk from the newest modal through `placements[id]?.over` while the next window is a modal of the store, then its owner (the first non-modal `over`, if any and visible); order that chain front from the back (`orderFront(nil)` for the owner and the older modals), and finally `newest.makeKeyAndOrderFront(nil)`. Levels already keep a modal above Push and Configurations; `orderFront` only fixes the order within a level.

```swift
// sketch
var chain = [newest]; while let next = placements[ObjectIdentifier(chain.last!)]?.over, next.isVisible { chain.append(next); if modals[ObjectIdentifier(next)] == nil { break } }
chain.dropFirst().reversed().forEach { $0.orderFront(nil) }; newest.makeKeyAndOrderFront(nil)
```

**Key guard:** on `NSWindow.didBecomeKeyNotification` (object nil) while `modalOrder` is not empty: when the window that became key is not the newest modal, is not owned by it (walk `parent`, as `admit` does) and is a window the store holds a placement for, restack. The newest modal becoming key again re-enters the observer and stops there.

**Window menu:** on `NSMenu.didBeginTrackingNotification` (object nil), for each item of `NSApp.windowsMenu` whose `target` is an `NSWindow` (AppKit's window entries): `isEnabled = modal == nil || target is the newest modal or owned by it`. The engine's Window submenu does not auto-enable, so the value stays as set until AppKit or the engine rebuilds it; tracking-time setting covers both. If the app check shows the entries still enabled (the notification comes too late for the submenu), move the update to modal open/close plus `MenuStateChannel`'s menu swap and record it in the Plan Change Log.

**Why after the fact:** AppKit offers no public way to stop ⌘`, the Window menu, the Dock menu or Mission Control from making a window key without `runModal` or subclassing the engine's window; the key notification is the one point all of them pass. The click may be ordered by the window server before the app sees it (Ralph saw the project window come front although `admit` drops the event), so `admit` restacks too.

## Verification

**Commands:**

- `cargo make --allow-private test-runner` (from the repo root) -- expected: every RunnerTest passes, the new ones included.
- No Dart or Rust file changes, so no Dart or Rust check applies; if one does change, run that package's targeted checks from the gate rule.

**Manual checks:**

- The reproduction and the app check above, with the window order from CGWindowList and the key window, before and after the fix; and after the confirmation closes, ⌘`, a click and the Window menu behave as without one.

**Verification notes (2026-12-10):**

Reproduction, before the fix (requirement 1). Set-up: `cargo make build`, then `flutter run --print-dtd -d macos` from `app/` in the background with `CFFIXED_USER_HOME` set to an isolated home whose `settings.json` lists one project, `work` from `scripts/test-repos/slow-push.sh` (remote `origin`). Marionette opened Project Settings from the project capsule, then *More for origin* › *Remove…*: "Remove origin?" opened in its own window. The window order came from a small `CGWindowListCopyWindowInfo` probe (window id, layer, bounds, front first).

- State with the confirmation open: confirmation (420 × 217) in front of Settings (620 × 740) in front of the project window, all at layer 0, because Zanshin was not the active app at that moment.
- Click on the project window: **not reproduced.** The computer-use `app_click` was aborted with "user interrupt", twice. No mouse event reached the app.
- ⌘` and ⇧⌘`: **not reproduced.** The `app_key` ⌘` was aborted with "user interrupt". A real ⌘` needs Zanshin active, which needs full-screen control; the approval got no answer within its time limit (the user was likely away), so it was not asked again.
- Window menu: **not reproduced.** `app_menu` listed the two entries (both titled "work": the project window and Settings) but refused to press one: "is disabled". While Zanshin is in the background the tool reads every app menu item as disabled (*Settings…* too), so this says nothing about the defect.
- Mission Control: **not reproduced**; no tool here can drive it.
- Ralph's observation from the ticket stands for all four paths (click, ⌘`, Window menu; Mission Control is the plan's hypothesis). Keys typed afterwards could not be tried for the same reasons.
- Nothing was confirmed: the remote `origin` is still there (`jj git remote list`).

Witnesses, each seen failing before the change (`cargo make --allow-private test-runner`, test-first; failures read from the xcresult):

- `testAMouseDownOnAnotherWindowWhileAConfirmationIsOpenPutsTheWindowItBelongsToBackInFront` (a, f): "Settings back in front" failed, the order was confirmation, project window, Settings.
- `testAnotherWindowBecomingKeyWhileAConfirmationIsOpenPutsTheWindowsBack` (b, f): "Settings back in front" failed (same order), and `madeKey` was 0 instead of 1, then 0 instead of 2 twice ("the window the confirmation belongs to takes no keys either").
- `testOfTwoConfirmationsTheChainComesBackNewestFirst` (c): the order was newer, older, project window, Settings instead of newer, older, Settings, project window; `madeKey` was `[0, 0]` instead of `[1, 0]`.
- `testWhileAConfirmationIsOpenTheWindowMenuShowsTheOtherWindowsEntriesDisabled` (e, f): "the project window's and Settings' entries are disabled", `[true, true]` instead of `[]`. Its first version set `NSApp.windowsMenu` to a menu outside the menu bar, which AppKit ignores, so it failed with the fix too; it now installs a menu bar shaped like the engine's (the existing `menuBar()`), restored afterwards. Seen failing again with `updateWindowsMenu` taken back to a no-op: `[true, true]` instead of `[]`.
- `testAWindowTheStoreDoesNotHoldBecomingKeyIsLeftAlone` (d) guards unchanged behaviour: green before the fix. Seen failing with the key guard's placement condition taken back: "nothing reordered" (the foreign window went behind Settings) and "nothing made key" (1 instead of 0).
- Both take-backs were put back before the final runs.
- After review, with both review changes taken back for one run (then put back):
  - `testAConfirmationOpenedOverAWindowBehindAnotherBringsThatWindowInFrontWhenItBecomesKey` (new): the order was confirmation, Settings, project window instead of confirmation, project window, Settings.
  - `testAConfirmationNotShownYetIsNotShownByAKeyChange` (new): "no empty confirmation window shows" failed, and `madeKey` was 2 instead of 0.
  - `testAnotherWindowBecomingKeyWhileAConfirmationIsOpenPutsTheWindowsBack`, its assertion changed to the new rule ("the confirmation becoming key brings the window it belongs to in front behind it"): the order was project window, confirmation, Settings instead of confirmation, Settings, project window.
  - With the changes back: `cargo make --allow-private test-runner`, 41 XCTests passed.

Checks run:

- `cargo make --allow-private test-runner`: red run before the fix, 4 of the 5 new tests failed as above, every existing test passed. After the fix: 39 XCTests passed, twice.
- Single-test `xcodebuild test -only-testing:…` runs (the body of `test-runner`) for the Window-menu test and for the take-back run.
- No Dart or Rust file changed, so no Dart or Rust check applies. Not run, by the gate rule: `cargo make test` / `test-full` / `coverage`.

App check, after the fix (same set-up, the fixed debug build):

- The confirmation opened at layer 8 (`.modalPanel`, Zanshin active this time) in front of Settings and the project window, both at layer 0.
- Click, ⌘` and the Window menu: **not driven.** `app_click` and `app_key` ⌘` were aborted with "user interrupt" again; `app_menu` again called the "work" entry disabled. The tool's answer does not tell whether this comes from the fix or from the tool, so it is no evidence either way.
- Closing: Cancel (Marionette tap) closed the confirmation window; Settings stayed in front of the project window, and the remote was kept. Esc sent through Marionette did not reach the confirmation window: Marionette sends keys to the focused view, which was another window's, so it was closed with Cancel again. After the close, ⌘`, a click and the Window menu could not be tried for the reasons above.
- Left for Ralph's look at the real screen: with a confirmation over Settings, a click on the project window, ⌘` / ⇧⌘`, the Window menu (entries disabled), and Mission Control or the Dock menu; then the same after Cancel and after Esc. One thing to watch: the Window-menu entries are disabled when menu tracking begins. If they still look enabled in the real menu bar, the notification comes too late for the submenu (Design Notes: move the update to modal open and close).

Orchestrator verification after the review patches: `cargo make --allow-private test-runner` exit 0, 41 XCTests passed, none failed. Matrix audit: Click → test (a); ⌘` and Mission Control / Dock menu → test (b) (the same key path); Window menu → (e); two confirmations → (c); foreign window → (d); after close → (a), (b), (e); all ran and passed.

## Auto Run Result

Status: built

**Summary.** The runner now keeps the stack while a confirmation window is open. A dropped mouse down on another window, or another store window becoming key (⌘`, the Window menu, the Dock menu, Mission Control), puts it back: the window the confirmation belongs to in front of the app's other windows of its level, the confirmation key and in front of it, an older confirmation it was opened over in between. The newest confirmation becoming key does the same, so a confirmation opened over a window lying behind another brings that window forward. Nothing happens while the newest confirmation is still hidden before its first frame. When menu tracking begins, the Window menu's entries for the app's other windows are disabled while a confirmation is open and enabled again once none is. Windows the store does not hold (the About panel) are left alone. No `runModal`, no Dart or Rust change.

**Files changed.**
- `app/macos/Runner/WindowFrameStore.swift`: `restack`, `keyChanged` (key guard), `updateWindowsMenu`, `belongs(_:to:)`; `admit` restacks on a dropped mouse down; app-wide observers for key changes and menu tracking; class doc.
- `app/macos/RunnerTests/RunnerTests.swift`: seven new XCTests (click, key change, chain, foreign window, Window menu, owner behind another window, hidden confirmation) with helpers.
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md`, `readme.md`: the behaviour, dated line (repo only).

**Review findings.** 21 findings from four lenses (high 0, medium 3, low 9, false 2, maybe-false 7). Patched entries: medium 1 (a confirmation opened over a window lying behind another, including Dart's raise on quit while the answered confirmation is still registered), low 2 (no early empty window; DS wording: level, Dock menu, "does not cancel"). Deferred, medium (unverified): AppKit ordering after the key notification and a possible flicker; the real-screen check of every path. Rejected, with reasons in the Review Triage Log: untested `restack` branches, Window-menu test assertions (confirmations have no entry), menu vs key-guard rules, child panels and non-store windows, a menu open while a confirmation opens, and Window-menu scope C2.

**Follow-up review recommended: false.** Patched counts: high 0, medium 1, low 2.

**Verification.** `cargo make --allow-private test-runner`: 41 XCTests passed; witnesses listed under Verification notes, each seen failing with its change taken back. No Dart or Rust file changed. The full gate was not run (gate rule of this run).

**Residual risks.**
- App check task open: no real click, ⌘`, Window-menu pick or Mission Control could be driven before or after the fix (computer use aborted with "user interrupt", full-screen control unanswered); Esc did not reach the confirmation through Marionette. Ralph's check on the real screen is needed (`deferred:`).
- Whether the Window-menu entries show disabled in the real menu bar depends on the tracking notification arriving before the submenu draws.
- The fix acts after AppKit makes a window key, so a brief flicker may show (`deferred:`).
