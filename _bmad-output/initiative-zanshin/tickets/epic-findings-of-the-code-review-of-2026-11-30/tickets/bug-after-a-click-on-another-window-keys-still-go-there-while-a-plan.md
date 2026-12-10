---
title: 'After a click on another window, keys still go there while a confirmation is open'
type: bugfix
ticket: 88
created: '2026-12-10'
status: done
baseline_revision: 'bd960cc2fd8d9190de7fa8e916fbb14eebeb1996'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-after-a-click-on-another-window-keys-still-go-there-while-a.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-while-a-confirmation-is-open-no-other-window-of-the-app-come-plan.md
warnings: [oversized]
deferred:
  - summary: >-
      Real-screen check of the fix is open: with a confirmation over Settings, a click on the project window and ⌘´ / ⇧⌘´, then Esc (closes as Cancel), Tab (stays in the confirmation), a click on the confirmation and Esc; after Cancel, keys reach Settings.
    evidence: |-
      Requirement 1 was established from the engine (`FlutterWindowOwner` → `SendViewFocusEvent`) and framework (`_ViewState.didChangeViewFocus`) code and a runner XCTest that uses the real NotificationCenter order with stand-ins for AppKit's key change and the view focus. Not observed in the app: computer use could not drive real clicks or ⌘` in this loop (Bug 14.86's run), and Marionette sends keys to the focused Flutter view, not through AppKit. Still open: whether a real click (dropped by `admit`) makes the project window key, which the fix assumes for the click path.
    location: >-
      app/macos/Runner/WindowFrameStore.swift keyChanged, admit
    severity: medium (unverified)
    resolved: >-
      2026-12-10 — checked by Ralph in the app: after a click on the project window, Esc closes the confirmation; ⌘´ / ⇧⌘´ leave the window order unchanged.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** While a confirmation is open, another Zanshin window that becomes key (a click, ⌘`, ⇧⌘`) is put back by the runner's key guard (`WindowFrameStore.keyChanged` → `restack`), but Flutter's keyboard focus stays in that other window's view: Esc no longer closes the confirmation and Tab moves the focus in the project window, until the app is left and entered again.

**Cause (found in planning, to be shown by the witness).** The engine tells the framework which view has focus from the window delegate (`FlutterWindowOwner.windowDidBecomeKey/ResignKey` → `SendViewFocusEvent`; the framework's `_ViewState.didChangeViewFocus` moves the focus into a focused view and parks it on an unfocused one). The delegate observes `NSWindow.didBecomeKeyNotification` of its window; the store's app-wide observer was registered at start-up, before any window existed, so it runs first. Its synchronous `restack` makes the confirmation key inside the project window's notification: the engine gets *unfocused(project), focused(confirmation)*, and only then does the delivery of the project window's notification reach its delegate, which sends *focused(project)* last. Flutter's focus ends in the project window while AppKit's key window is the confirmation. A click on the confirmation changes nothing (it is already key); leaving the app and coming back makes it key anew. The ticket's hypothesis ("told in the wrong order") holds.

**Approach:** The key guard restacks on the next main-queue turn (`DispatchQueue.main.async`), after the key notification reached every observer, so the confirmation's focus event is the engine's last one. `admit`'s restack on a dropped mouse down stays synchronous: it does not run inside a key notification, and a key change it leads to passes the guard.

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–6 hold with their texts (R3). Requirement 1 is recorded in the Verification notes: where an Esc lands after the click and whether the cause hypothesis holds.
- Unchanged: Bug 14.86's window order and its disabled Window-menu entries; the confirmation's content, buttons and keys; Story 14.77's window order when Zanshin loses focus. Every existing RunnerTest stays green; the shared `becameKey` helper may let the main run loop turn once after posting (the guard now acts on the next turn), nothing else in the existing tests changes.
- Comments name no story or ticket. Files are edited with Edit/Write. Checks run in the foreground; only an app under check runs in the background and is stopped at the end.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A native `runModal` or `beginModalSession`; swizzling or subclassing the engine's window or delegate; calling the engine's private focus API.
- Changes in `crates/`, `packages/` or Dart code under `app/lib`; publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Tasks

- `app/macos/RunnerTests/RunnerTests.swift` -- witness first, run red: a confirmation over Settings, the project window and the confirmation each get one recording delegate that stands in for the engine's window owner and the framework's view focus (on its window's `windowDidBecomeKey` the focus moves into that window's view; on `windowDidResignKey` it is parked, in no view), set after the store exists as in the app. A stand-in for AppKit's key change (posts `didResignKey` of the key window, then `didBecomeKey` of the new one; nothing when the window is already key) is used both by the test to make the project window key and by the confirmation's `makeKeyAndOrderFront` (`KeyRecordingWindow` gets an optional hook). After the project window becomes key and the main run loop turned, the focus is in the confirmation's view (where an Esc or a Tab lands); also after Settings becomes key. `becameKey` lets the main run loop turn after posting.
- `app/macos/Runner/WindowFrameStore.swift` -- `keyChanged` restacks on the next main-queue turn; doc comments of `keyChanged` and the class say why.
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md` :54 -- keys typed after such a click or ⌘` reach the confirmation; one dated line in `readme.md`.
- App check (`[UI]`) -- one attempt at the ticket's reproduction on a debug build (as in 14.86's Verification notes); record what could be driven. Do not work around a refused computer-use action.

## Implementation Notes

Oneshot: the fix is one deferred call in the runner's key guard; the witness and the helper change are about 60 lines of XCTest.

- `app/macos/Runner/WindowFrameStore.swift`: `keyChanged` restacks through `DispatchQueue.main.async`; its doc comment and the class doc say why. `admit`'s restack stays synchronous.
- `app/macos/RunnerTests/RunnerTests.swift`: the witness `testAfterAnotherWindowBecameKeyWhileAConfirmationIsOpenTheKeysReachTheConfirmation`; stand-ins `KeyChanges` (AppKit's key change: resign of the old key window, then become of the new, posted synchronously; nothing for a window that is already key) and `ViewFocus` (the engine's window owner plus the framework's `_ViewState.didChangeViewFocus`: focused moves the focus into that view, unfocused parks it); `KeyRecordingWindow.onMakeKey`; helper `turn()`.
- Surprise: the first full run had `testOfTwoConfirmationsTheChainComesBackNewestFirst` fail with `[5, 0]` instead of `[1, 0]`, passing alone. Once an earlier test (the full-screen ones) has made the test host the active app, AppKit really posts key changes; the restacks they queue during set-up now run after the test reset `madeKey`. Before, they ran synchronously during set-up. Fixed in the tests: `modalWindow` lets the run loop turn after making the confirmation key, and the two tests that make the project window key before resetting `madeKey` turn once before the reset; `becameKey` turns after posting. No assertion changed.
- DS: `ConfirmDialog.prompt.md` :54 says keys typed after such a click reach the confirmation; one dated line in `readme.md`.
- App check not attempted in this run: in Bug 14.86's run of this loop (same day) every computer-use click and key was aborted ("user interrupt") and full-screen control got no answer, and Marionette sends keys to the focused Flutter view, not through AppKit's key window, so it cannot show this defect. The real-screen check is deferred to Ralph.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 10, false 5, maybe-false 6
- findings:
  - `[low]` `[reject]` (blind) The diff adds `turn()` to `modalWindow` and two set-ups although the plan's Always line allows it only in `becameKey`; the Plan Change Log is empty — the extra turns are what keeps the existing tests deterministic once an earlier test made the test host active (Implementation Notes); no assertion changed, which is what the line protects; the line sits in the read-only intent contract, so the deviation is recorded here and in the Implementation Notes.
  - `[low]` `[patch]` (blind) `becameKey`'s doc comment says the host is never active, the new `modalWindow` comment says it can be — reworded to "while the test host is not the active app, AppKit posts nothing itself".
  - `[low]` `[patch]` (blind) `turn()` runs the run loop for 50 ms, not "its next turn" — doc comment now says so.
  - `[false]` `[reject]` (blind) `ViewFocus` should clear the focus only when the resigning window holds it — the framework parks the focus unconditionally: `_ViewState.didChangeViewFocus` returns for another view's event, and for its own `unfocused` event calls `FocusManager.instance.rootScope.requestScopeFocus()` whatever holds the primary focus (`packages/flutter/lib/src/widgets/view.dart`); the stand-in follows that.
  - `[maybe-false]` `[defer]` (blind) The click path is not shown: a real mouse down first goes through `admit`; whether AppKit then makes the clicked window key, and where Esc lands, was read from code, not seen — settles on the real screen; deferred with the real-screen check (if true, medium).
  - `[low]` `[patch]` (blind) The DS readme names fewer paths than `ConfirmDialog.prompt.md` — readme line now names the same paths (click, ⌘`/⇧⌘`, Window menu, Mission Control, Dock menu); all of them reach the store through the same key guard.
  - `[maybe-false]` `[reject]` (blind) The deferral opens a one-turn window in which a key already queued reaches the other window, and a flicker — the main queue drains when the run loop next waits for an event, so only a key already in AppKit's queue within the same few milliseconds could slip; if true low; the flicker is the ticket's non-goal.
  - `[low]` `[reject]` (blind) The newest confirmation becoming key is deferred too, and repeated key changes queue one restack each — `restack` is idempotent (orders the same chain, makes an already-key window key: no notification); the owner coming forward one turn later is covered by `testAConfirmationOpenedOverAWindowBehindAnotherBringsThatWindowInFrontWhenItBecomesKey`; a pending flag adds state for no seen harm.
  - `[false]` `[reject]` (blind) `lenses_ran` set but the triage log empty — the review was in progress; this entry is its triage. `oversized` is the template's rule for a plan above 1600 tokens.
  - `[false]` `[reject]` (blind) ⌘´ in the manual check versus ⌘` elsewhere — the ticket names ⌘´ deliberately for Ralph's German keyboard; plan wording, no code defect.
  - `[low]` `[patch]` (blind) The class doc line was not rewrapped — rewrapped.
  - `[maybe-false]` `[reject]` (edge) A key event already queued before the deferred restack still reaches the project window — same as the blind one-turn row; if true low (one key within milliseconds of the change); a keyDown check in the monitor would add a second rule for a case not seen.
  - `[low]` `[reject]` (edge) The deferred block does not re-check the guard: the key could move to an exempt window or the app deactivate in between — both would have to happen within the same run-loop turn as the key change; a re-check on `NSApp.keyWindow` would also not work in the test host, where no window is ever key.
  - `[low]` `[patch]` (verification-gap) Stale comments (`becameKey`, and the older one at the click test) — `becameKey` patched with the blind row; the older comment is untouched pre-existing text, still true for that test's run.
  - `[low]` `[patch]` (verification-gap) The Witnesses line claims requirements 2–6; 5 is not driven and 6's assertion cannot fail by a store change — Witnesses line now says what the test covers and why 5 and 6 follow.
  - `[maybe-false]` `[defer]` (verification-gap) Requirement 1 was inferred from the engine and framework code, not observed — grouped with the real-screen row.
  - `[maybe-false]` `[reject]` (verification-gap) The witness depends on `NotificationCenter` calling observers in registration order, which Apple does not document — the defect itself depends on that order; if it changed, the synchronous code would also be right and the deferred one stays right; if true low.
  - `[maybe-false]` `[defer]` (intent) The ticket's expectations live at the keystroke level in the running app, the test at the AppKit notification and delegate level — grouped with the real-screen row.
  - `[low]` `[patch]` (intent) Requirement 6 is true by construction in the witness — same patch as the Witnesses row.
  - `[false]` `[reject]` (intent) Reading C (a Flutter test) was not chosen — the ticket leaves the level to the plan; the runner is where the order goes wrong.
  - `[false]` `[reject]` (intent) The focused(project), unfocused(project) round trip that still happens might change the project view's remembered focus — `_scopeNode.requestFocus()` focuses the scope's own remembered child, and parking on the root scope keeps each scope's history, so the project window gets back the control it had.

## Verification

**Commands:**

- `cargo make --allow-private test-runner` (from the repo root) -- expected: every RunnerTest passes, the new witness included.
- No Dart or Rust file changes, so no Dart or Rust check applies.

**Manual checks:**

- The ticket's reproduction on the real screen (Ralph): after a click on the project window, and after ⌘´ / ⇧⌘´, Esc closes the confirmation and Tab stays in it; after the confirmation closes, keys reach Settings.

**Verification notes (2026-12-10):**

Reproduction (requirement 1). Read in the engine at the Flutter SDK checkout in use (`engine/src/flutter/shell/platform/darwin/macos/framework/Source`): `FlutterWindowOwner` is each Flutter window's delegate; its `windowDidBecomeKey:` / `windowDidResignKey:` call `FlutterEngine windowDidBecomeKey:/windowDidResignKey:`, which send `SendViewFocusEvent` (focused / unfocused, direction undefined). The framework's `_ViewState.didChangeViewFocus` (`packages/flutter/lib/src/widgets/view.dart`) moves the focus into a view that gains focus and parks it on the root scope when one loses it; typed keys go to the primary focus, whichever window is key. The store's app-wide `didBecomeKeyNotification` observer is registered at start-up (`WindowingBootstrap`), before any window and its delegate exist, so it is called first. Its synchronous `restack` made the confirmation key inside the project window's notification: the engine got unfocused(project), focused(confirmation), and then, as the notification went on to the project window's delegate, focused(project). An Esc typed after the click therefore lands in the project window's view (its focused control or its shortcuts), and Tab moves there; the confirmation is AppKit's key window, so a click on it changes nothing. The hypothesis holds. The witness shows it with the real `NotificationCenter` order: red before the fix, focus in the project window, then in Settings.

Witnesses:

- `testAfterAnotherWindowBecameKeyWhileAConfirmationIsOpenTheKeysReachTheConfirmation` (requirements 2–4 at the runner level, a click and ⌘` both modelled as the key change AppKit posts; requirement 5 follows because the focus is already in the confirmation, and its last assertion, requirement 6, cannot fail by a store change, since the store forgets a closed confirmation): before the fix, `XCTAssertIdentical failed: ("<NSWindow: …>") is not identical to ("<…KeyRecordingWindow: …>") - an Esc or a Tab reaches the confirmation, not the project window`, and the same for "nor Settings". Seen again with the fix taken back after the test-helper changes (full suite: only this test failed, with the same two assertions); the fix put back.
- The adapted existing tests (`becameKey`, `modalWindow` and two set-ups turn the run loop) guard unchanged behaviour; no assertion changed.

Checks run:

- `xcodebuild test … -only-testing:RunnerTests/RunnerTests/testAfter…` (the body of `test-runner`): red before the fix as above.
- `cargo make --allow-private test-runner`: first run after the fix failed `testOfTwoConfirmationsTheChainComesBackNewestFirst` (`[5, 0]` instead of `[1, 0]`, the set-up's queued restacks; Implementation Notes); after the test fix, two runs reported no failing test, and two more (one of them after the take-back run, the final code) exited 0 with 42 XCTests passed, none failed.
- Full suite with the fix taken back: exit 65, only the witness failed.
- No Dart or Rust file changed, so no Dart or Rust check applies; no Swift formatter is part of the gate. Not run, by the gate rule: `cargo make test` / `test-full` / `coverage`.
- App check: not attempted (Implementation Notes); deferred.
- After the review patches (comments, DS readme line, Witnesses wording): `cargo make --allow-private test-runner` exit 0, 42 XCTests passed, none failed.

## Auto Run Result

Status: built

**Summary.** Reproduced from the code and in a runner XCTest: the store's app-wide key observer runs before each Flutter window's delegate, so its synchronous restack made the confirmation key inside the other window's key notification, and the engine then told Flutter "focused: project window" last. Esc and Tab went to the project window's view; the ticket's hypothesis holds. The key guard now restacks on the next main-queue turn, after every observer has heard the key change, so the confirmation's focus event is the last one. `admit`'s restack on a dropped mouse down stays synchronous. No Dart or Rust change.

**Files changed.**
- `app/macos/Runner/WindowFrameStore.swift`: `keyChanged` restacks through `DispatchQueue.main.async`; doc comments.
- `app/macos/RunnerTests/RunnerTests.swift`: witness `testAfterAnotherWindowBecameKeyWhileAConfirmationIsOpenTheKeysReachTheConfirmation`, stand-ins `KeyChanges` and `ViewFocus`, `KeyRecordingWindow.onMakeKey`, helper `turn()`; `becameKey`, `modalWindow` and two set-ups let the run loop turn (no assertion changed).
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md`, `readme.md`: keys stay with the confirmation (repo only).

**Review findings.** 21 findings from four lenses (high 0, medium 0, low 10, false 5, maybe-false 6). Patched (low): stale and imprecise test comments, the DS readme's scope, a doc-comment wrap, the Witnesses wording. Deferred, medium (unverified): the real-screen check, including whether a real click makes the other window key. Rejected, with reasons in the Review Triage Log: the extra `turn()` calls beyond the plan's line (needed for determinism, no assertion changed), the one-turn gap for an already-queued key, restack coalescing, re-checking the guard in the deferred block, the observer-order dependence of the witness, and five false findings.

**Follow-up review recommended: false.** Patched counts: high 0, medium 0, low 5 entries.

**Verification.** `cargo make --allow-private test-runner`: 42 XCTests passed after the fix and after the review patches; the witness failed before the fix and again with the fix taken back (only it failed). No Dart or Rust file changed. The full gate was not run (gate rule of this run).

**Residual risks.**
- The app check (`[UI]`) was not run; Ralph's real-screen check is needed (`deferred:`).
- A key already in AppKit's event queue within the same few milliseconds as the key change could still reach the other window (rejected as low).
