---
title: 'Story 11.33 — Dialog windows open on the project window''s display; they keep only their size'
type: 'feature'
created: '2026-11-28'
status: 'done'
baseline_revision: '5731c3a9bc2b9b805edcfda4a773f5c169fca53d'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/epic-11-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The Dart half of the `follow` channel call (method name `follow`, key `window`, the `RememberedDialogWindowController` check) has no test, so a rename on either side passes every test and the dialog silently stops moving.
    evidence: |-
      `follow()` and `followRememberedDialog` never run in a test: app_windows_test.dart swaps in a fake follower and the XCTest builds the call itself. `placeButtons` has the same untested shape (verification-gap layer, pre-verified).
    location: >-
      app/lib/src/features/window/remembered_dialog_window_controller.dart; app/lib/src/features/window/app_windows.dart (followRememberedDialog)
    severity: medium
    resolved: >-
      2026-11-28 — fixed (spec-11-33-closing-follow-channel-test, commit 5ddb730c): the channel sends moved into `sendFollow` / `sendPlaceButtons`, whose method names and argument maps mock-channel tests pin, with a source check on the Swift side.
  - summary: >-
      The two-display witness was not run: the real app with the project window on another display, and an open Settings called again from display A.
    evidence: |-
      Unattended run on one display; the XCTests stand in for another display with a dialog on no screen, so the branch where both windows sit on different real screens never ran.
    location: >-
      epics.md Story 11.33 Witnesses
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Dialog windows (Projects, Settings, jj log Configurations, Push) reopen at their saved origin (`WindowFrameStore.restore`), so after Ralph moves the project window to another display they open on the old one and he has to look for them; an open dialog called again stays on the other display.

**Approach:** A window with the `secondary` chrome never gets its saved origin back: it always opens centred over the visible project window, clamped into that display's visible frame (today's first placement), keeping only its saved size in frame mode `full`. Calling an open dialog again through `AppWindows.openOrActivate` first asks the runner to move it (new `follow` call on `zanshin/window_frames`) when it sits on another display than the project window, then activates it.

## Boundaries & Constraints

**Always:**
- The project window (`main` chrome) restores size and position exactly as today (decision 16.42 j).
- The store keeps saving every window's frame on move and resize; for a dialog it reads back only the size (frame `full`) or nothing (frame `position`).
- Frame `full` dialog: saved size, at least the content minimum (as today), centred. Its saved size comes back even when the display it was saved on is gone (the size does not depend on the display).
- Frame `position` dialog: content decides the size; centred like a first placement (re-centred on each resize before it first shows; a size the user gives it while open is kept, Story 11.19).
- `follow {window}`: the window is found among the store's open windows by address, never by dereferencing the handle (as `placeButtons`); moves only when a visible project window exists and the dialog's screen differs from it (a dialog on no screen counts as another display); otherwise nothing. Malformed args → `bad-args`.
- Dart activates the dialog only after `follow` returned, and only if it is still open; a failing `follow` is logged and the dialog is still activated.

**Never:** Remembering a dialog's place per display; touching the splash window; moving an open dialog by any path other than calling it again (not on project-window moves, not in the close guards' `activate`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Dialog `full`, saved frame elsewhere | project window visible on display B, saved dialog frame on A | opens on B, centred over the project window, saved size | — |
| Dialog `full`, saved display gone | saved frame on a disconnected display | saved size, centred | — |
| Dialog `position`, saved frame | Settings saved elsewhere | content size, centred over the project window | — |
| No visible project window | Projects at launch | centred on its own screen's visible frame (today) | — |
| Project window | saved frame | saved size and origin (today) | — |
| Open dialog called again, other display | Settings on A, project on B | moves to B centred, then comes to front | follow fails → logged, still activated |
| Open dialog called again, same display | Settings and project on B | stays where it is, comes to front | — |
| `follow` for a window the store does not hold | closed meanwhile | nothing, answers nil | — |

</intent-contract>

## Code Map

- `app/macos/Runner/WindowFrameStore.swift:189-238` -- `restore`: today `load(key)` → `full` sets saved size+origin, `position` saved top edge, else first placement (`centre` for secondary, `placeForFirstLaunch` for main). Change: saved frame only for `kind == .main`; a secondary window sets the saved size (mode `full`) and always takes the `placement.centring = true; centre(...)` path. `:205-219` size-at-least-minimum logic to reuse for the dialog size.
- `WindowFrameStore.swift:343-362` -- `centre(window, placement)`: centres over `projectWindow` when visible, clamps into the visible frame; reuse for `follow`.
- `WindowFrameStore.swift:386-405` -- `load(key)`: decode + display check; split so a dialog's size can be read without the display check.
- `WindowFrameStore.swift:70-77` -- `Frame` is `private`; make it internal (nested) so the XCTest can write a saved frame with `JSONEncoder` (UserDefaults suite `\(bundleId).window_frames`).
- `WindowFrameStore.swift:123-132,163-178` -- `handle` dispatch and `handlePlaceButtons` (find the open window by address in `chrome`); add `follow` the same way, using `placements` + the window.
- `WindowFrameStore.swift:27-68` -- class doc: update the restore rules (dialog: size only, never origin; `follow`).
- `app/macos/RunnerTests/RunnerTests.swift:274-329` -- `call(messenger, …)`, `handle(of:)`, `plainWindow()`, `FakeMessenger`: pattern for the new store tests.
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- add `follow()` → `windowFramesChannel.invokeMethod('follow', {'window': windowHandle.address})`.
- `app/lib/src/features/window/app_windows.dart:71-97,296-317` -- `AppWindows` ctor seams (`placeButtons` pattern: typedef + real default + test seam); `openOrActivate`'s open branch calls `_activate(open)`; add a `followDialog` seam (default `followRememberedDialog`) awaited before activating a `DialogWindowController`, then activate only if `controllerOf(key)` is still that controller. Spec docs `:453-498` ("the full frame remembered", "only its position remembered") need correcting.
- `app/lib/src/features/window/remembered_window_controller.dart:78-86` -- `WindowFrameMode` docs: dialogs read back only the size.
- `app/test/features/window/app_windows_test.dart:144-151,281-304` -- seam default `same(...)` checks and the "second open activates" test (`DialogWindowController.isActivated`).
- `app/test/macos/runner_chrome_assets_test.dart:89-93` -- reads the Swift source text (`args["buttonMidY"]` must stay exactly 2 matches).

## Tasks & Acceptance

**Execution:**
- `app/macos/Runner/WindowFrameStore.swift` -- dialog restore: size only, always centred; `follow` method; `Frame` internal; doc update.
- `app/macos/RunnerTests/RunnerTests.swift` -- XCTests: (a) project window restores saved origin; (b) `full` dialog with a saved frame elsewhere opens centred over the visible project window at its saved size; (c) `position` dialog opens centred at its content size and re-centres on a resize before it shows; (d) `follow` moves an off-screen dialog to centre over the project window, leaves a same-display dialog in place, skips an unknown handle, rejects bad args.
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- `follow()`.
- `app/lib/src/features/window/app_windows.dart` -- `DialogFollower` typedef, `followRememberedDialog`, ctor seam, follow-then-activate in `openOrActivate`; doc fixes.
- `app/lib/src/features/window/remembered_window_controller.dart` -- `WindowFrameMode` doc.
- `app/test/features/window/app_windows_test.dart` -- default seam is `followRememberedDialog`; calling an open dialog again follows before it activates; the project window is not followed; a dialog closed during the follow is not activated; a failing follow still activates.

**Acceptance Criteria:**
- Given a dialog with a saved frame on another place, when it opens while the project window is visible, then it opens centred over the project window (clamped into its display's visible frame), at its saved size for frame `full` and at its content size for frame `position`.
- Given the project window with a saved frame, when it opens, then it takes the saved size and origin.
- Given Settings open on display A and the project window on display B, when the user opens Settings again, then it moves to B centred over the project window before it comes to the front; given both on B, then it stays where it is.

## Spec Change Log

## Review Triage Log

### 2026-11-28 — Review pass
- verdicts: 22 findings — high 0, medium 7, low 7, false 7, maybe-false 1
- findings:
  - `[medium]` `[defer]` (verification-gap) The Dart half of the `follow` call (name, key, controller check) is untested — pre-verified; deferred: needs the payload pulled into a pure helper; `placeButtons` has the same shape.
  - `[medium]` `[patch]` (edge) A `full` dialog's saved size from a larger, gone display is never clamped and hangs off the visible frame — patched: `centre` shrinks a `full` dialog to the target visible frame, never below the content minimum; XCTest `testAFullDialogSavedLargerThanTheScreenOpensInsideItsVisibleFrame`.
  - `[medium]` `[patch]` (edge) `follow` moving a big dialog onto a smaller display overhangs it — same root cause and fix as the row above.
  - `[false]` `[reject]` (edge) A visible project window on no screen jerks the dialog to an edge — the window server keeps part of a shown window on a screen, so a visible project window always has one.
  - `[low]` `[reject]` (edge) A minimised project window makes `follow` a no-op — the story centres over the visible project window; calling a dialog while the project window is minimised is rare, and following a hidden window adds a branch.
  - `[low]` `[patch]` (edge) A follower that throws synchronously escapes `openOrActivate` — patched: `try { await followDialog(open); } catch …`.
  - `[medium]` `[patch]` (edge, claim) The spec says "clamped into the display" but the size was never clamped — same root cause as the clamp rows; patched there.
  - `[low]` `[patch]` (blind) Story/item/decision references kept in rewritten comments and added in new ones, against project-context.md § Code Quality — patched: removed from every comment the change added or rewrote and from the test group name.
  - `[medium]` `[patch]` (blind) Restored `full` size not clamped to a smaller display — same root cause as the edge clamp rows; patched there.
  - `[low]` `[patch]` (blind) The `.position` case under `kind == .main` is dead — patched: deleted; the project window restores its saved size and origin. The rename of `position` is rejected: it changes the channel's vocabulary for no user effect.
  - `[false]` `[reject]` (blind) Frames that are never read are still saved — the story's item 4 requires the store to keep saving.
  - `[low]` `[patch]` (blind) Synchronous throw from the follower — same root cause as the edge row; patched there.
  - `[maybe-false]` `[reject]` (blind) Two Dart tests assert less than their names (log not checked; closed Projects not checked directly) — activation in the test owner is exclusive, so a wrong activation would turn `settings.isActivated` false; settle by reading the test owner's `activate`; if true only low.
  - `[medium]` `[defer]` (blind) The Dart-to-Swift `follow` contract is untested — same root cause as the verification-gap row; deferred there.
  - `[low]` `[patch]` (blind) XCTests miss `handleFollow`'s `project.isVisible` guard (and a real second display) — patched: the follow test orders the project window out and asserts the dialog stays; the real two-display case is deferred with the witness.
  - `[false]` `[reject]` (blind) `follow` runs only through `openOrActivate` although the Swift doc reads as a general guarantee — the doc sentence is about how a dialog opens, which holds; story item 3 limits following to calling it again.
  - `[medium]` `[defer]` (intent) The two-real-screens branch and the real-app witness never ran — unattended run on one display; deferred as medium (unverified).
  - `[false]` `[reject]` (intent) `position` dialogs take reading (i) of "a size the user gave it is kept" — the same bullet says the content decides the size; in-session `userSized` is kept.
  - `[false]` `[reject]` (intent) A `full` size from a disconnected display comes back — the spec states it; the size does not depend on the display.
  - `[false]` `[reject]` (intent) The first-key re-centre now applies to sized dialogs with a saved size — the same first placement the story names for every dialog.
  - `[low]` `[reject]` (intent) The spec's Verification section lists no outcomes — the fix edits this build's spec; outcomes are in the Auto Run Result.
  - `[false]` `[reject]` (intent) Push has no own test — it opens through the same `openOrActivate` and `secondary` restore paths the tests cover.

## Design Notes

- **Why a channel call, not a native key observer:** a dialog becomes key also when the user clicks it on display A; only "opened again" should move it, and only Dart knows that.
- **Follow only in `openOrActivate`:** the close guards' `activate(key)` (Settings, Configurations "Discard changes?") bring the window forward without moving it; the story's rule is about the user calling the window again.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` -- runner XCTests green.
- `cd app && flutter test test/features/window test/macos test/app` -- green.
- `cargo make --allow-private test-dart-analyze` -- 0 findings in changed code.
- `cd app && dart format --set-exit-if-changed lib test` -- no changes.

**Manual checks (if no CLI):**
- Real app on two displays: project window on display B → Settings, Projects, jj log Configurations open there; Settings open on A and opened again → moves to B.

## Auto Run Result

Status: done

**Summary.** A dialog window (`secondary` chrome: Projects, Settings, jj log Configurations, Push) never gets its saved origin back. It opens centred over the visible project window, else on its own screen, clamped into that display's visible frame. Frame `full` brings back the saved size, at least the content minimum and at most the visible frame, even when the display it was saved on is gone. Frame `position` brings back nothing; the content decides the size. The project window still restores its saved size and origin. Calling an open dialog again (`AppWindows.openOrActivate`) first sends the new `follow` call on `zanshin/window_frames`. The runner moves the dialog over the project window when it sits on another display (or on none), and Dart then brings it to the front if it is still open. A failed follow is logged and the dialog still comes to the front. The store keeps saving every frame.

**Files changed.**
- `app/macos/Runner/WindowFrameStore.swift` -- dialog restore (size only, always centred), size clamp in `centre` for `full`, `follow`, `decode`/`atLeastMinimum`, internal `Frame`, docs.
- `app/macos/RunnerTests/RunnerTests.swift` -- six XCTests: the project window's origin, a `full` dialog's saved size centred, an oversized saved size inside the visible frame, a `position` dialog centred and re-centred before it shows, a dialog without a visible project window, and `follow` (moves, stays on the same display, hidden project window, unknown handle, bad args).
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- `follow()`.
- `app/lib/src/features/window/app_windows.dart` -- `DialogFollower`, `followRememberedDialog`, the `followDialog` seam, follow-then-activate in `openOrActivate`, dialog spec docs.
- `app/lib/src/features/window/remembered_window_controller.dart` -- `WindowFrameMode` docs.
- `app/test/features/window/app_windows_test.dart` -- default seam; follow before activate, project window not followed, closed during follow not activated, failing follow still activates.

**Review findings.** 22 findings (high 0, medium 7, low 7, false 7, maybe-false 1).
- **Patched:** the size clamp (one medium entry: edge ×3 and blind ×1), the synchronous throw (low), story references in comments (low), the dead `.position` branch under `main` (low), and the `isVisible` guard test (low).
- **Deferred:** the untested Dart half of the `follow` call (medium), and the two-display witness (medium, unverified). Both are mirrored into `deferred-work.md`.
- **Rejected,** with reasons in the triage log: a minimised project window (low, rare), the test-strength note (maybe-false, low if true), the Verification outcomes in the spec (the fix edits this spec), and the `position` rename. False: a visible project window on no screen, saving unread frames (story item 4), `follow` limited to calling again, the intent readings (i), R1-B and the first-key re-centre, and Push coverage.

**Follow-up review recommendation:** false. This pass patched medium 1, low 4, high 0: fewer than two medium entries and no high.

**Verification performed.** The gate rule applied: targeted checks only.
- `cargo make --allow-private test-runner`: all 15 XCTests passed, after the review patches.
- `cd app && flutter test test/features/window test/macos test/app`: 260 passed, after the patches.
- `cargo make --allow-private test-dart-analyze`: 0 findings in code changed after `b07be97b`.
- `cd app && dart format --set-exit-if-changed lib test`: no changes.
- Deviation: the implementation subagent also ran the full `cargo make test` once before the review, against the gate rule. It was green. It ran nothing after the patches.
- No Rust, FFI or schema change, so no cargo test, clippy, fmt, codegen or parity run was needed.
- Not run: the real-app check on two displays.

**Residual risks.**
- The move across two real displays never ran. The XCTests use a dialog on no screen instead.
- A rename of `follow` or its `window` key on one side alone passes every test (deferred).
- A dialog called again while the project window is minimised stays on its display.
