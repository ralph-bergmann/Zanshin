---
title: 'Story 11.33 closing run — pin the Dart half of the follow and placeButtons channel calls'
type: 'chore'
created: '2026-11-28'
status: 'done'
baseline_revision: '93948e902a473a3a3acb739f83f277feb59e3573'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 11.33 deferred item 1: the Dart side of the runner's `follow` call — the method name `follow`, the key `window`, and `followRememberedDialog`'s `RememberedDialogWindowController` check — runs in no test. `app_windows_test.dart` swaps in a fake follower and the XCTest builds the call itself, so renaming the method or key on the Dart side passes every test while the dialog silently stops moving. `placeButtons` has the same shape: its payload is pinned (`placeButtonsArguments`), its method name is not.

**Approach:** Verified real. Move each channel send into a top-level function in `remembered_window_controller.dart` — `sendFollow(window:)` and `sendPlaceButtons(window:, buttonMidY:)` — that the controllers' `follow()` / `placeButtons()` call with their handle. Pin both with a mock handler on `windowFramesChannel` (method name and arguments), pin that the runner's `WindowFrameStore.swift` answers `case "follow":` and reads `args["window"]` for it, and pin that `followRememberedDialog` / `placeRememberedWindowButtons` send nothing for a controller that is not a remembered one.

## Boundaries & Constraints

**Always:** the method names, keys and channel stay exactly as the runner parses them (`follow` + `{window}`, `placeButtons` + `{window, buttonMidY}`); the existing `placeButtonsArguments` stays and `sendPlaceButtons` uses it; the tests sit beside the existing ones (`remembered_window_args_test.dart`, `app_windows_test.dart`).

**Never:** change the Swift runner, the XCTests, `AppWindows`' follow/placer logic or any other Story 11.33 behavior; add a test hook to the controllers; construct a native window controller in a test.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Follow send | `sendFollow(window: 7)` | one call on `zanshin/window_frames`: method `follow`, arguments `{'window': 7}` | — |
| placeButtons send | `sendPlaceButtons(window: 42, buttonMidY: 37.4)` | method `placeButtons`, arguments `{'window': 42, 'buttonMidY': 37.4}` | — |
| Not a remembered dialog | `followRememberedDialog(fake dialog)` | no channel call | — |
| Not a remembered window | `placeRememberedWindowButtons(fake window, 30)` | no channel call | — |

</intent-contract>

## Code Map

- `app/lib/src/features/window/remembered_dialog_window_controller.dart:61-62` -- `follow()` builds the `follow` call inline; becomes `sendFollow(window: windowHandle.address)`.
- `app/lib/src/features/window/remembered_window_controller.dart:63-66,121-129` -- `placeButtons()` (inline method name), `placeButtonsArguments`, `windowFramesChannel`; the new `sendFollow` / `sendPlaceButtons` go next to `placeButtonsArguments`.
- `app/lib/src/features/window/app_windows.dart:611-628` -- `placeRememberedWindowButtons` / `followRememberedDialog`, the type checks. Read-only.
- `app/macos/Runner/WindowFrameStore.swift:141-146,202` -- the runner's `case "follow":` and `handleFollow`'s `args["window"] as? Int`. Read-only.
- `app/test/features/window/remembered_window_args_test.dart` -- payload tests and the Swift cross-check test (`:70-96`); add the mock-channel sends and the `follow` case check here.
- `app/test/features/window/app_windows_test.dart` + `app/test/helpers/fake_windows.dart` -- `FakeWindowFactory` builds plain `WindowController` / `DialogWindowController`s; use them for the no-call cases.

## Tasks & Acceptance

**Execution:**
- `app/lib/src/features/window/remembered_window_controller.dart` -- add `sendFollow` and `sendPlaceButtons`; `placeButtons()` calls `sendPlaceButtons`.
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- `follow()` calls `sendFollow`.
- `app/test/features/window/remembered_window_args_test.dart` -- mock-channel tests for both sends; the Swift test also asserts `case "follow":` and that `handleFollow` reads `args["window"]`.
- `app/test/features/window/app_windows_test.dart` -- a test that `followRememberedDialog` and `placeRememberedWindowButtons` send nothing on the channel for fake controllers.

**Acceptance Criteria:**
- Given the method name `follow` or the key `window` renamed in `sendFollow`, when the window tests run, then a test fails.
- Given `case "follow":` renamed in `WindowFrameStore.swift`, when the window tests run, then a test fails.

## Review Triage Log

### 2026-11-28 — Review pass
- verdicts: 15 findings — high 0, medium 0, low 11, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` (edge) the Swift cross-check claims "with the keys they send" but never checks `handlePlaceButtons`' keys — patched: the test extracts `handlePlaceButtons` and asserts it reads `window` as `Int` and `buttonMidY` as `Double`.
  - `[low]` `[patch]` (blind) same as the edge row: `placeButtons`' keys unpinned on the Swift side — same patch.
  - `[low]` `[patch]` (blind) the Swift matches hard-code a newline, 12 spaces and a 4-space closing brace — patched: `\s*` regexes, and the handler body is cut from `func <name>(` to the next `func`.
  - `[low]` `[patch]` (blind) `firstMatch(swift)!` dies with a null-check error — patched: a missing function fails an `expect` with a reason.
  - `[low]` `[patch]` (blind) the mock handler is installed before the windows open, so the no-call test also asserts that opening sends nothing — patched: the recorder is installed after the two `openOrActivate` calls.
  - `[low]` `[reject]` (blind) one test covers both the follower and the placer — a failure prints the recorded `MethodCall`, whose method name says which one sent; splitting adds a duplicate test for no new signal.
  - `[low]` `[reject]` (blind) the recorder code is written twice (two test files) — two six-line uses; a shared helper file is more surface than it saves.
  - `[low]` `[reject]` (blind) `testWidgets` is used only to reach a binding — the repo's other channel-mock tests use `tester.binding.defaultBinaryMessenger` the same way; no reader is misled.
  - `[low]` `[reject]` (blind) `sendFollow` builds its one-key payload inline, unlike `placeButtonsArguments` — the mock-channel test pins the payload exactly; a one-key builder adds public surface for nothing.
  - `[low]` `[reject]` (blind) `follow()`'s doc repeats `sendFollow`'s — each describes the call from its own side (the window vs. the handle); cosmetic.
  - `[low]` `[reject]` (intent) `follow()` → `sendFollow` and the true branch of `followRememberedDialog`'s check run in no test — a `RememberedDialogWindowController` creates a native window, which `flutter test` cannot; covering it would need a production test seam, which the item does not ask for. Recorded as a residual risk.
  - `[false]` `[reject]` (intent) the strings are pinned one call level below the named location — the item's failure mode is a rename of the method or key; both strings now live only in `sendFollow` and a rename fails its test (mutation-checked, see Verification).
  - `[false]` `[reject]` (intent) the mechanism is a mock-channel test of a sending helper, not a pure payload builder (R1) — the item offers a channel-mock test as the alternative follow-up; either closes the rename gap.
  - `[false]` `[reject]` (intent) `placeButtons` is in scope though the item is about `follow` — the item's evidence names `placeButtons` as the same untested shape; the change there is a one-line delegation plus its test.
  - `[false]` `[reject]` (intent) the Swift side is pinned only by source text and only for `follow` keys — the `placeButtons` keys are now pinned too (patch above), and the XCTests (`RunnerTests.swift:314-322,492-514`) exercise the runner with the same literals whenever `app/macos/` changes.

## Design Notes

The positive branch of `followRememberedDialog` (a real `RememberedDialogWindowController`) stays untested: the controller's constructor casts the binding's `windowingOwner` to `WindowingOwnerMacOS` and creates a native window, which `flutter test` cannot. What a rename can break — method, key, channel, the runner's case — is pinned on both sides; only the one-line delegation `follow()` → `sendFollow` is unexercised.

## Verification

**Commands (gate rule for this run, Ralph 2026-10-20: targeted checks only — no `cargo make test`, `test-full` or `coverage`):**
- `flutter test test/features/window` (in `app`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings in changed code.
- `dart format --set-exit-if-changed` on the four touched files -- expected: 0 changed.

**Checks run (2026-11-28) and outcomes:**
- `flutter test test/features/window` (in `app`) -- 86 passed, before and after the review patches.
- Mutation check: `'follow'` → `'followX'` in `sendFollow`, `flutter test test/features/window/remembered_window_args_test.dart` -- "follow names the dialog's window handle" fails; reverted, the file is unchanged, 8 passed again.
- `cargo make --allow-private test-dart-analyze` -- "0 findings in code changed after b07be97b", before and after the review patches.
- `dart format --set-exit-if-changed` on the four touched files -- "0 changed", after the review patches.
- Not run, per the run's gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI, schema, jj verb, Swift or other Dart package changed, so no cargo test, clippy, codegen, parity oracle, XCTest or other package's checks apply.

## Auto Run Result

Status: done

**Items.**
1. The Dart half of the `follow` channel call had no test — **fixed** (`5ddb730c29dde54ce434765d76220d8d941c52c7`). Verified real: `follow()` and `followRememberedDialog` ran in no test, and `placeButtons`' method name was unpinned too. The sends moved into `sendFollow` / `sendPlaceButtons`, which the controllers call; mock-channel tests pin each method name and argument map (a renamed method fails, mutation-checked); a source check pins that `WindowFrameStore.swift` answers `follow` and `placeButtons` and reads the same keys; a test pins that the real follower and placer send nothing for controllers that are not remembered ones. The true branch of the `RememberedDialogWindowController` check and the one-line `follow()` → `sendFollow` delegation stay untested: the controller needs a native window, which `flutter test` cannot build.

**Files changed.**
- `app/lib/src/features/window/remembered_window_controller.dart` -- `sendFollow` and `sendPlaceButtons`; `placeButtons()` calls `sendPlaceButtons`.
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- `follow()` calls `sendFollow`.
- `app/test/features/window/remembered_window_args_test.dart` -- mock-channel tests of both sends; the Swift cross-check of both methods and their keys.
- `app/test/features/window/app_windows_test.dart` -- the follower and placer send nothing for controllers that are not remembered ones.

**Review.** 15 findings (high 0, medium 0, low 11, false 4). Patched 5 (low): `placeButtons` keys pinned on the Swift side (2 rows), layout-free Swift matches, a readable failure for a missing function, the recorder installed after the opens plus the test renamed. Deferred: none (nothing new mirrored into deferred-work.md). Rejected 10, each with its reason in the triage log (4 false; 6 low: split test, shared recorder, `testWidgets`, payload builder, doc duplication, the native-controller path).

**Follow-up review recommendation:** false. Patched by entry verdict: low 5; no high, no medium.

**Verification.** See Verification › Checks run.

**Residual risks.**
- `follow()` / `placeButtons()` → `sendFollow` / `sendPlaceButtons` and the true branch of the controller type checks run in no test (a native controller is needed).
- The Swift side is pinned in Dart by source text only; the behavior is covered by the XCTests, which the gate runs only when `app/macos/` changed.
