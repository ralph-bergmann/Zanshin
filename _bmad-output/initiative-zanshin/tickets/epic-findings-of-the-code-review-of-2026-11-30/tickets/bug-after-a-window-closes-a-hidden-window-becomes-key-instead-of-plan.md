---
title: 'After a window closes, a hidden window becomes key instead of the frontmost one'
type: bugfix
ticket: '90'
created: '2026-12-10'
status: built
baseline_revision: 'a9085782484e972940e1b5cdce155d8f6b53c7d1'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 1
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      Real-screen check of the fix: the ticket's reproduction (⌘` until Settings lies over alpha and Projects is hidden, close Settings, then the Window menu and ⌘W).
    evidence: |-
      Requirement 1's cause (AppKit prefers the window that was key before) is inferred from AppKit's selector names and Ralph's observation; this loop could not make a process the active app, and its inactive experiments always made the frontmost window key. The witnesses' red comes from a stand-in of that choice; requirements 3-5 are asserted through stand-ins (a makeKeyAndOrderFront count, a view-focus delegate); the engine's close path (delegate nil, then close) and AppKit's choice happening before the next main-queue turn are not shown. If the frontmost window already becomes key on the real screen without the fix, requirement 6 applies.
    location: >-
      app/macos/Runner/WindowFrameStore.swift keyFrontmost
    severity: medium (unverified)
  - summary: >-
      Minimising the key window after ⌘` cycling may make a hidden window key too; the fix only hooks a close.
    evidence: |-
      AppKit picks the next key window on a minimise as on a close. Settles on the real screen: minimise the key window after ⌘` cycling and look at which window the Window menu checks.
    location: >-
      app/macos/Runner/WindowFrameStore.swift observe
    severity: medium (unverified)
  - summary: >-
      A key window closed while Zanshin is inactive runs no correction; on reactivation AppKit could key the hidden window.
    evidence: |-
      The hook checks isKeyWindow at willClose. Settles on the real screen: after ⌘` cycling, close the front window while another app is active (Dock menu, click-through), then come back to Zanshin.
    location: >-
      app/macos/Runner/WindowFrameStore.swift observe
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** After ⌘` cycling, closing the front window (its close button or ⌘W) can leave a window that lies hidden behind another one as the key and main window (Ralph saw Projects key while only `alpha` was visible). Keys then go to a window the user cannot see, and the next ⌘W closes it.

**Approach:** When a window of the store that was key closes, the runner's `WindowFrameStore` checks on the next turn of the main run loop which window is frontmost and visible; when that window is one of its own and is not key, it makes it key and main (`makeKeyAndOrderFront`), as `restack` does for a confirmation. Nothing changes when the closed window was not key, or when AppKit already made the frontmost window key.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- The correction only runs after the key window closed, and only makes a window key that the store holds, is visible, can become key and is on the active Space (never a Space switch, never a minimised window).

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No change to what ⌘` and ⇧⌘` cycle through, to the confirmation guards of Bugs 14.86 and 14.88 (`admit`, `keyChanged`, `restack`), or to Story 14.77's order on losing focus (`activationChanged`). No Dart change.

</intent-contract>

## Implementation Notes

Oneshot: one observer branch and one small method in `app/macos/Runner/WindowFrameStore.swift` (about 20 lines) and two runner XCTests in `app/macos/RunnerTests/RunnerTests.swift` (about 60 lines).

**Reproduction (requirement 1), done in planning.** Which window becomes key: Projects, the hidden one (Ralph's observation; the Window menu checks it, so it is AppKit's key and main window, not only Flutter's view focus). What makes it key: nothing in Zanshin or the engine picks one. The red button calls the engine's `windowShouldClose` (answers NO), Dart closes the window, and the engine's `destroyWindow` disposes the view controller, sets `delegate = nil` and calls `-[NSWindow close]` (engine `FlutterWindowController.mm`, the SDK in use); the store only forgets the window and `WindowingBootstrap` only detaches its delegate. AppKit chooses the next key window inside `close`. AppKit has `-[NSApplication _bestKeyWindowCandidateOnScreen:preferRecentKeyWindow:]`, `_findKeyWindowConsideringSpacesWithOriginatingDisplayHint:…preferRecentKeyWindow:` and `_previousKeyWindow` (listed from the runtime), so its choice can prefer the window that was key last over the frontmost one. Experiments in this loop, with three plain windows, with windows built like the engine's (dialog `fullScreenAuxiliary`, the project window's chrome, a delegate that answers NO and closes later) and with AppKit's own `_cycleWindowsReversed:`, always made the frontmost window key. But this loop cannot make a process the active app (`activate` refused, launching an app bundle denied), and AppKit's choice in an active app is the path that differs. The exact ⌘` sequence that leaves the hidden window as the most recent key window could not be replayed here. Proof instead of a fix (requirement 6) does not apply: the cause is AppKit's choice, which no build can leave out, so the store corrects it.

**Implementation.** Files touched:
- `app/macos/Runner/WindowFrameStore.swift`: the `willClose` observer queues `keyFrontmost()` when the closing window is key; `keyFrontmost()` is new; one class-doc bullet.
- `app/macos/RunnerTests/RunnerTests.swift`: the witnesses `testClosingTheKeyWindowMakesTheFrontmostRemainingWindowKey` and `testClosingAWindowThatIsNotKeyMakesNoWindowKey`, and the helper `keyedWindow`. Stand-ins: `KeyRecordingWindow.isKey` (AppKit's key state, which the test host never sets) and `KeyChanges.previous`, `isKey` and `close` (AppKit's choice on close as Ralph saw it).

Re-derived after review pass 1 (Plan Change Log): `keyFrontmost()` now compares within the level of the window AppKit made key. New witnesses `testClosingTheKeyWindowLeavesAFloatingWindowInFrontUnkeyed` and `testClosingTheKeyWindowLeavesAWindowTheStoreDoesNotHoldUnkeyed`. `keyedWindow` takes an optional `chrome` (nil: a window the store does not hold). The `KeyChanges` doc comment states the one-step history.

Review patches after the re-derivation: `keyFrontmost()` reads the window server's order (`NSWindow.windowNumbers(options:)`), not `NSApp.orderedWindows`, which leaves panels out. The foreign-window witness became `testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront`, with a real `NSPanel` and the helper `screenOrder(of:)`. New witness: `testClosingTheKeyWindowMakesTheFrontmostNormalWindowKeyUnderAFloatingWindow`. `keyedWindow` takes a required `chrome` again, and the `KeyChanges.close` doc was reworded.

Surprise: the test host never became the active app in this loop. `NSApp.activate(ignoringOtherApps:)`, `NSRunningApplication.activate` and a full-screen entry all left `isActive` false, so AppKit's own choice on close could not be shown in an XCTest either. A temporary exploratory test was used and removed again.

App check not attempted: this loop has no real clicks or ⌘` (see the reproduction note). The real-screen check is Ralph's (Verification).

## Plan Change Log

### 2026-12-10 — after review pass 1 (bad_plan)
- Trigger: Blind Hunter, Edge Case Hunter and the verification-gap lens found the same problem. `keyFrontmost()` took the first of `NSApp.orderedWindows`, which AppKit sorts by level first. While Zanshin is active, closing Settings or a confirmation with Push (`.floating`) open would therefore make Push key.
- Amended: Design Notes, `keyFrontmost()`. It now compares only windows at the level of the window AppKit made key, and does nothing when AppKit made none key. Witnesses: a floating Push witness and a witness with a foreign window in front were added. The `KeyChanges` doc comment states its one-step history.
- Known-bad state avoided: a floating Push or Configurations window takes the keys after a close, and a closing confirmation hands its keys to Push instead of the window it belonged to.
- KEEP: the `willClose` hook with `[weak self, weak window]` and the `isKeyWindow` check; the next-turn `DispatchQueue.main.async`; the class-doc bullet; `keyedWindow`; both pass-1 witnesses with their assertions; the stand-ins `KeyRecordingWindow.isKey`/`isKeyWindow` override and `KeyChanges.previous`/`isKey`/`close`. Pass-1 diff saved at `/private/tmp/claude-502/s/723464806817/scratchpad/diff-14-90-pass1.patch` (scratch only).

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 23 findings — high 0, medium 5, low 10, false 1, maybe-false 7
- findings:
  - `[medium]` `[bad_plan]` (blind) A floating window takes the key from the normal windows: `orderedWindows` sorts by level, so Push becomes key after Settings or a confirmation closes. Plan amended: compare within the key window's level.
  - `[medium]` `[bad_plan]` (blind) The level problem cannot show in the tests, because the inactive host leaves Push at `.normal`. Plan amended: the new witness sets `push.level = .floating` directly.
  - `[low]` `[bad_plan]` (blind) No witness for the guard that skips a window that is already key. Plan amended: the floating witness has the frontmost window at the key's level already key and asserts no `makeKeyAndOrderFront`.
  - `[low]` `[bad_plan]` (blind) The plan's Always constraints have no tests (a window the store does not hold). Plan amended: the foreign-window witness.
  - `[maybe-false]` `[defer]` (blind) Minimising the key window lets AppKit pick the hidden window too. If true, medium. Settles on the real screen: minimise the key window after ⌘` cycling and see which window becomes key.
  - `[false]` `[reject]` (blind) `keyFrontmost()` could work against the confirmation guards when a key store window closes while a confirmation is open. Refutation: while a confirmation is open, `restack` keeps the newest confirmation key, so another closing store window is not key and the hook does not fire. A closing confirmation is covered by the level rule.
  - `[low]` `[bad_plan]` (blind) The stand-in remembers only one step of key history. Plan amended: its doc comment says so.
  - `[low]` `[reject]` (blind) Nit: the unlabelled `keyChanges` parameter after the defaulted `level`. Cosmetic, and it matches the leading unlabelled `messenger` of the existing helpers.
  - `[medium]` `[bad_plan]` (edge) A floating Push becomes key: same root cause as the first row.
  - `[maybe-false]` `[defer]` (edge) A key window that closes while Zanshin is inactive runs no correction, and AppKit could key the hidden window on reactivation. If true, medium. Settles on the real screen: close the front window from the Dock menu or by a click-through after ⌘` cycling, then come back to Zanshin.
  - `[low]` `[reject]` (edge) "Only key and main change" is wrong when a visible window that cannot become key lies in front. The windows that cannot become key (Flutter popups and tooltips) are child windows; the engine destroys them with the closing window, and a child window of another window moves with it.
  - `[maybe-false]` `[defer]` (edge) AppKit may choose its key window later than the next main-queue turn in an active app. If true, medium. Settles on the real screen (the ticket's reproduction).
  - `[low]` `[bad_plan]` (verification-gap) The rule that a window the store does not hold is left alone has no test. Plan amended: the foreign-window witness.
  - `[low]` `[reject]` (verification-gap) No test shows that a minimised or hidden window is never made key. The harm needs `orderedWindows` to list ordered-out windows, which the lens did not confirm. The filter is AppKit's own `isVisible`, and a witness for it in the inactive host could not be shown red reliably.
  - `[low]` `[reject]` (verification-gap) The new step never runs in the confirmation tests, because their windows never report key. The confirmation path is guarded by the level rule, and the floating witness shows that rule.
  - `[medium]` `[bad_plan]` (verification-gap) Design question: should a floating Push take the keys? Same root cause as the first row; answered by the level rule (the Mac way: a floating window does not take the keys of the normal windows).
  - `[maybe-false]` `[defer]` (intent) The witness's red comes from the stand-in, and requirement 1 is answered by inference from AppKit's selectors, not reproduced. Settles on the real screen (the ticket's reproduction).
  - `[maybe-false]` `[defer]` (intent) Requirements 3–5 are asserted through stand-ins (a `madeKey` count, the `ViewFocus` delegate), not through the Window menu, ⌘W or typed keys. Settles on the real screen.
  - `[maybe-false]` `[defer]` (intent) The test closes with `window.close()`, not through the engine's `destroyWindow` (delegate set to nil first), so whether `isKeyWindow` is still true at `willClose` there is not shown. Settles on the real screen.
  - `[low]` `[reject]` (intent) Only one ⌘` ordering is built, and ⇧⌘` is not covered. The store reads the order after the close, whatever direction made it.
  - `[maybe-false]` `[defer]` (intent) Requirement 6 was set aside, though the only experiments that could run pointed toward it. They ran in an inactive process, where AppKit's choice differs. Settles on the real screen.
  - `[low]` `[reject]` (intent) A closing confirmation is not covered by a test. Same as the verification-gap row above.
  - `[medium]` `[bad_plan]` (intent) A floating window in front would be made key. Same root cause as the first row.

### 2026-12-10 — Review pass (after the re-derivation)
- verdicts: 22 findings — high 0, medium 2, low 12, false 2, maybe-false 6
- findings:
  - `[medium]` `[patch]` (blind) `NSApp.orderedWindows` leaves panels out ("panels are not included"), so a store window behind the real About panel would be raised over it, and the witness modelled the About panel with a plain `NSWindow`. Patched: `keyFrontmost()` reads the window server's order (`NSWindow.windowNumbers(options:)`), panels included. The witness is now `testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront`, with a real `NSPanel` and AppKit picking the hidden window. With `orderedWindows` back for one run, it failed (Verification notes).
  - `[low]` `[patch]` (blind) No test shows the fix acting while a floating window is present. The old floating witness passes with `keyFrontmost()` deleted. Patched: new witness `testClosingTheKeyWindowMakesTheFrontmostNormalWindowKeyUnderAFloatingWindow`: AppKit picks the hidden Projects, Push floats in front, and the project window becomes key. It failed with the level filter taken back.
  - `[low]` `[reject]` (blind) The bug stays when a window the store does not hold lies in front at that level. This needs a foreign panel in front at the moment of the close, which is rare. Correcting it would order a store window over the panel or need another branch, and leaving AppKit's choice alone is the safe default.
  - `[low]` `[reject]` (blind) The fix runs only when a store window closes. The ticket is about Zanshin's own windows. The foreign windows (the About panel, open and save panels, alerts) are rare and outside it.
  - `[false]` `[reject]` (blind) The next-turn step could undo a deliberate key choice made in the same turn. Every deliberate key choice in the app goes through `makeKeyAndOrderFront` (the engine's `activate`, the store's `restack`). That orders the window to the front of its level, so `front === key` and nothing changes.
  - `[maybe-false]` `[reject]` (blind) A wrong level picked by AppKit (Push after a confirmation closes) is not corrected. A window that AppKit picks at a higher level is the frontmost visible window, which is requirement 2 read literally. If this is wrong, it is low.
  - `[low]` `[patch]` (blind) Comments state the unconfirmed cause as fact and name a person. Patched: the `KeyChanges.close` doc now says "what the app showed after ⌘` cycling", without the name. The store's doc already says AppKit "can pick".
  - `[low]` `[patch]` (blind) The `keyedWindow(…, key: "", chrome: nil, …)` dummy key. Patched: `chrome` is required again, and the foreign window is a real `NSPanel`.
  - `[medium]` `[patch]` (edge) The About panel is missing from `orderedWindows`. Same entry as the first row.
  - `[low]` `[reject]` (edge) When AppKit makes a panel key, `keyFrontmost` does nothing. Leaving a key panel alone is right. With the window server's order, the panel is found too.
  - `[false]` `[reject]` (edge) A deliberate key choice is overridden. Same refutation as above.
  - `[maybe-false]` `[reject]` (edge) A full-screen key window closes while the Space switch is still animating, so `isOnActiveSpace` excludes every candidate. Then no correction runs and AppKit's choice stays, which is no worse than before. If this is wrong, it is low.
  - `[low]` `[patch]` (edge) The `KeyChanges` doc claim about a second close is wrong (the closed window is still referenced). Patched: the doc now says it does not model a second close.
  - `[low]` `[reject]` (edge) The plan's Approach says "frontmost" while the code compares within a level. The Design Notes and the Plan Change Log state the level rule.
  - `[maybe-false]` `[defer]` carried (intent) Requirement 1 is answered by inference, and the witness's red comes from the stand-in.
  - `[maybe-false]` `[defer]` carried (intent) Requirement 6 was set aside on the inactive-host experiments.
  - `[maybe-false]` `[defer]` carried (intent) Requirements 3–5 are asserted through stand-ins, not through the Window menu, ⌘W or typed keys.
  - `[maybe-false]` `[defer]` carried (intent) The engine's close path (delegate set to nil, then `close`) is not exercised. Whether `isKeyWindow` is still true at `willClose` there settles on the real screen.
  - `[low]` `[reject]` (intent) The per-level reading narrows "frontmost". It was decided by the epic's Mac-way decision of 2026-12-10 (pass-1 rows).
  - `[low]` `[reject]` (intent) Requirement 5 is narrower with a foreign window in front. Same as the blind row above. The inactive close and minimising stay deferred (pass 1).
  - `[low]` `[reject]` (intent) The hidden window is key for one run-loop turn before the correction. No key typed after the close can arrive within that turn except one already queued, and that was already rejected as low in Bug 14.88.
  - `[low]` `[reject]` carried (intent) No test runs the hook with a confirmation open. Covered by the level rule.

## Design Notes

- Where: the existing per-window `willCloseNotification` observer in `WindowFrameStore.observe`. If `window.isKeyWindow` there, queue `keyFrontmost()` on the main queue. AppKit picks its key window inside `close`, after `willClose`, so the check runs on the next turn. Making the window key there also comes after every delegate has heard of the close (the order lesson of Bug 14.88).
- `keyFrontmost()` (amended after review pass 1): take the window AppKit made key (the first of `NSApp.orderedWindows` that `isKeyWindow`; none → do nothing). Then take the frontmost window at that window's level: the first of `NSApp.orderedWindows` with `isVisible && canBecomeKey && isOnActiveSpace && level == key.level`. When the store holds it (`placements`) and it is not the key window, call `makeKeyAndOrderFront(nil)`. It is already in front at its level, so only key and main change. Comparing within one level matters while Zanshin is active: Push and Configurations (`.floating`) and a confirmation (`.modalPanel`) sort ahead of every normal window. A plain "first of `orderedWindows`" would make Push key when the user closes Settings or a confirmation, which repeats the bug with another window and breaks Bugs 14.86/14.88. A frontmost window the store does not hold (the About panel) is left alone.
- Witnesses (amended after review pass 1). Keep the bug witness and the not-key witness. Add two more. First, a floating Push window: set `push.level = .floating` directly, because the test host is never active. Push lies in front, the project window is key behind it, and Settings is key over the project window. Settings closes, the stand-in makes the project window key, and Push must not be made key (`madeKey == 0`). Second, a window the store does not hold (`plainWindow`-like, not restored) lies in front of the remaining store windows; after the close it is not made key. The stand-in `KeyChanges` remembers one step of key history only; its doc comment says so.
- Witness stand-in: AppKit's choice on close, modelled on Ralph's observation. The window that was key before the closed one becomes key, though another window lies in front of it. The existing `KeyChanges` stand-in posts the key change; a test window reports `isKeyWindow` from it, because the test host never becomes the active app and AppKit makes no key window there.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` -- expected: every runner XCTest passes; the witness failed before the store change.

**Manual checks (if no CLI):**
- Real screen (Ralph): the ticket's reproduction. After closing Settings, the Window menu checks `alpha` and ⌘W closes `alpha`. On the German keyboard, ⌘` is ⌘´.

**Verification notes.**

Witnesses:
- `testClosingTheKeyWindowMakesTheFrontmostRemainingWindowKey` (requirements 2–5): before the store change, `XCTAssertIdentical failed: (<KeyRecordingWindow …>) is not identical to (<KeyRecordingWindow …>) - the frontmost remaining window is key`. The same run also failed `XCTAssertEqual failed: ("0") is not equal to ("1") - made key and main, so the Window menu checks it` and `… - typed keys and ⌘W reach the project window, not the hidden Projects`.
- `testClosingAWindowThatIsNotKeyMakesNoWindowKey` (the store leaves the key alone when a window that is not key closes): it passed before the change, because the store did nothing on close. With the `isKeyWindow` guard taken back for one run, it failed `XCTAssertIdentical failed: … - the key window stays key` and `XCTAssertEqual failed: ("1") is not equal to ("0") - Push in front is not made key`. The guard was then put back.

- `testClosingTheKeyWindowLeavesAFloatingWindowInFrontUnkeyed` (the level rule; Bugs 14.86/14.88 boundary): passed with no store change. Against the pass-1 rule (frontmost of all levels) it failed `XCTAssertIdentical failed: … - the frontmost normal window stays key` and `XCTAssertEqual failed: ("1") is not equal to ("0") - Push, floating in front, is not made key`.
- `testClosingTheKeyWindowLeavesAWindowTheStoreDoesNotHoldUnkeyed` (re-derivation, later replaced by the panel witness): with the `placements` guard taken back for one run, it failed `XCTAssertIdentical failed: … - the key stays where AppKit put it` and `XCTAssertEqual failed: ("1") is not equal to ("0") - a window the store does not hold is not made key`. Put back.
- `testClosingTheKeyWindowMakesTheFrontmostNormalWindowKeyUnderAFloatingWindow` (review patch; the level rule acting): with the level filter taken back for one run, it failed `XCTAssertIdentical failed: … - the frontmost normal window is key` and `XCTAssertEqual failed: ("1") is not equal to ("0") - Push, floating in front, is not made key`. In the same run the older floating witness failed again. Put back.
- `testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront` (review patch; panels counted): with `NSApp.orderedWindows` back for one run, it failed `XCTAssertEqual failed: ("1") is not equal to ("0") - nothing is made key while a window the store does not hold is in front` and `XCTAssertEqual failed: ([<KeyRecordingWindow…>, <NSPanel…>]) is not equal to ([<NSPanel…>, <KeyRecordingWindow…>]) - the panel stays in front`. Put back.
- In the re-derivation, the bug witness again failed before any store change (same three assertions as above), and the not-key witness again failed with the `isKeyWindow` guard taken back (same two assertions).

Checks run:
- Pass 1: the two witnesses alone (`xcodebuild test … -only-testing:` with the `test-runner` environment) failed and passed as listed above. `cargo make --allow-private test-runner` exited 0, with 44 XCTests passed.
- Re-derivation: the four witnesses alone. With no store change, only the bug witness failed. With the pass-1 rule, only the floating witness failed. With the final code, all four passed. With the two guards taken back, the two guard witnesses failed.
- `cargo make --allow-private test-runner` (re-derived code): exit 0, 46 XCTests passed, none failed.
- After the review patches: the five witnesses alone all passed with the final code. The two take-back runs are listed above. `cargo make --allow-private test-runner`: exit 0, 47 XCTests passed, none failed.
- No Rust, Dart or FFI file changed, so no other targeted check applies. There is no Swift lint task. The full gate was not run (gate rule of this run).

## Auto Run Result

Status: built

**Summary.** After the key window closes, the runner's `WindowFrameStore` checks on the next turn of the run loop which window AppKit made key. When a window that the store holds lies in front of it at the same level, that window becomes key and main (`makeKeyAndOrderFront`). This covers Ralph's case: Settings closes and AppKit keys the hidden Projects, so `alpha` becomes key, the Window menu checks it, and ⌘W and typed keys reach it. A floating Push or Configurations window does not take the keys of the normal windows. A panel the store does not hold, such as the About panel, is left alone, and so is a close of a window that was not key. No Dart or Rust change.

**Requirement 1 (reproduction).** Projects becomes key (Ralph's observation). Nothing in Zanshin or the engine picks the window; AppKit does, inside `-[NSWindow close]`. Its preference for the window that was key before is inferred from AppKit's selectors (`_previousKeyWindow`, `preferRecentKeyWindow:`). It could not be replayed here: no process could become the active app, and the inactive experiments always made the frontmost window key. Requirement 6 was not applied, because the cause is in AppKit, which no build leaves out. The real-screen check is deferred to Ralph.

**Files changed.**
- `app/macos/Runner/WindowFrameStore.swift`: the `willClose` observer queues `keyFrontmost()` when the closing window is key; `keyFrontmost()` is new; one class-doc bullet.
- `app/macos/RunnerTests/RunnerTests.swift`: five witnesses, the helpers `keyedWindow` and `screenOrder(of:)`, and the stand-ins `KeyRecordingWindow.isKey` and `KeyChanges.previous`/`isKey`/`close`.

**Review.** Pass 1 had 23 findings and routed to bad_plan: the frontmost of all levels would have made a floating Push key. The plan was amended and the code re-derived. Pass 2 had 22 findings:
- Patched: 1 medium entry (`orderedWindows` leaves panels out, so the window server's order is used and the witness uses a real `NSPanel`) and 4 low ones (a witness for the level rule acting, the stand-in doc wording, the dummy helper key, the second-close doc claim).
- Deferred: 3 items (frontmatter `deferred`): the real-screen check, the minimise path, and a close while inactive.
- Rejected, with reasons in the Review Triage Log: a foreign panel in front leaves AppKit's choice; only store windows are covered; deliberate key choices are not undone (false); a higher level picked by AppKit; the full-screen Space timing; per-level "frontmost" (Mac-way decision); the one-turn window; no test with a confirmation open; the Approach wording.

**Follow-up review recommendation:** false. Patched on pass 2: medium 1, low 4, high 0.

**Verification.** Witnesses seen failing as listed under Verification notes. `cargo make --allow-private test-runner` exited 0 with 47 XCTests passed. The full gate was not run (gate rule).

**Residual risks.** The fix rests on a stand-in of AppKit's choice; whether it removes the symptom shows only on the real screen. If AppKit picks its key window later than the next main-queue turn in an active app, the correction would run too early. Minimising the key window and closing while inactive are not covered.
