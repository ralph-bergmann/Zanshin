---
title: "After a window closes, Flutter's focus request still makes a hidden window key"
type: bugfix
ticket: '92'
created: '2026-12-12'
status: done
baseline_revision: '51f244c78d501d673297973315ed7c04644af458'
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
warnings: [oversized]
deferred:
  - summary: >-
      Tell the Flutter issue (flutter/flutter#198395) its real cause: WindowManager builds its Window widgets without keys.
    evidence: |-
      The issue, stuff/close-focus-repro/README.md and flutter-issue-draft.md say that FocusAttachment.detach picks the hidden window from the focus history. Run on the real engine (2026-12-12, a scripted copy of the repro app), the same steps fail with unkeyed Window widgets and pass with `key: ObjectKey(entry.controller)`. Posting it upstream is Ralph's.
    location: >-
      packages/flutter/lib/src/widgets/_window.dart _WindowManagerState.build (Flutter); stuff/close-focus-repro/README.md "Why"
    severity: low
    resolved: >-
      2026-12-12 — fixed (plan-14-92-closing-run, commit eb2ddf7c): the README names the real cause, and a draft of the
      follow-up comment stands below the filed issue text. Posting it is Ralph's.
  - summary: >-
      AppWindows.attached and its Completer serve only a test and can go.
    evidence: |-
      Its only reader is app/test/features/window/app_windows_test.dart. It was so before this change.
    location: >-
      app/lib/src/features/window/app_windows.dart:145
    severity: low
    resolved: >-
      2026-12-13 — handed on: Story 14.99, item 4
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** When one of Zanshin's windows closes, Flutter asks the engine to focus another window, and the engine makes that window key although it lies hidden behind the frontmost one. The Window menu then checks the hidden window, ⌘W closes it, and typed keys go to it.

**Approach:** Fix the cause on the Dart side. Flutter's `WindowManager` builds one `Window` widget per open window without a key. When a window closes, the next window in the list takes over the closed window's widget state, so its content moves, its `autofocus` runs again and it asks for the keyboard focus. Zanshin renders its windows through a widget of its own that keys each `Window` by its controller. The runner workaround of Bug 14.90 (`keyFrontmost`) goes, because AppKit already picks the frontmost window.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A code comment on the new widget names https://github.com/flutter/flutter/issues/198395, so that the widget can go when Flutter's `WindowManager` keys its windows.
- What ⌘´ and ⇧⌘´ cycle through, the confirmation guards (`admit`, `keyChanged`, `restack`, `pinOthers`) and the window order when Zanshin loses focus (`activationChanged`) stay as they are.
- New and rewritten comments name no story, epic or ticket.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No change to Flutter or to `stuff/close-focus-repro`. No handling of a window the user minimised, nor of the About panel.
- The implementing subagent commits nothing, runs every command in the foreground, and edits files with Edit and Write only (no sed, no inline scripts).
- No filter that drops Flutter's focus requests: a request for another reason than a close still makes its window key.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | Front window closes, hidden window next in the list | Project window, Settings, Projects opened in this order, each with an autofocus text field; order front to back: Settings, project, Projects; Settings (key) closes | No focus request for Projects; the project window stays key; typed text lands in its field | No error expected |
| R3 | Frontmost remaining window is the next in the list | Same windows, order Settings, Projects, project; the Projects field had the focus and does not autofocus; Settings closes | Projects is key, and typed text lands in its field | No error expected |
| R3 | Focus request without a close | The content of a window that is not key requests the focus | That window becomes key, as today | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/window/app_window_manager.dart` -- NEW. `AppWindowManager`, the keyed stand-in for Flutter's `WindowManager`.
- `app/lib/src/features/window/app_windows.dart` -- `attach` (line 186, first call wins), `capture` (195, its only job is `attach(WindowRegistry.of(context))`), `_create` (497 wraps the builder in `capture`), doc comments naming `WindowManager` (61, 140, 173, 180-185, 218). `attached` stays.
- `app/lib/src/app/boot/zanshin_window_host.dart` -- `openSplash` (67, `windows.capture`), `_present` (137-142, `WindowManager(initialWindows:)` inside `runWidget`).
- `app/lib/src/features/window/zanshin_window_root.dart` line 19 -- doc comment names `WindowManager`.
- `app/widgetbook/main.dart` 62-64 -- the catalogue's `WindowManager`; it opens real windows through the same `AppWindows`.
- Flutter `packages/flutter/lib/src/widgets/_window.dart` 2295-2337 (`WindowManager`) -- the widget to mirror: `ListenableBuilder` over the registry, `ViewCollection(views: [Window(controller:, child: entry.builder(context))])`. Its registry scope is private, so `WindowRegistry.of` finds nothing under the new widget; nothing outside `_window.dart` and `capture` looks it up. Read-only.
- Tests that use Flutter's `WindowManager` and rely on `capture`: `app/test/app/menu/app_menu_model_test.dart` 1386, `app/test/features/window/sheet_windows_test.dart` 260. `app/test/app/boot/zanshin_window_host_test.dart` 78 reads `WindowRegistry.of`. `app/test/features/window/app_windows_test.dart` 1112-1134 names `capture` in its title and comment. All other tests call `attach` themselves.
- `app/test/helpers/fake_windows.dart` `FakeWindowFactory` -- reuse it. A controller of `flutter_test` calls `onWindowDestroyed` inside `destroy()`. Window contents need a fixed size (for example 1000 × 700), else semantics fails on a non-finite rect.
- `tester.platformDispatcher.notifyViewFocusChanged(ViewFocusEvent)` delivers an engine focus event; `.testFocusEvents` lists Flutter's focus requests. `tester.testTextInput.enterText` types into the field that has the text connection.
- `app/macos/Runner/WindowFrameStore.swift` -- class doc 112-114, `willClose` observer 454-461, `keyFrontmost()` 465-481.
- `app/macos/RunnerTests/RunnerTests.swift` -- 1499-1678 (`keyedWindow`, `screenOrder(of:)`, five `testClosing…` tests), `KeyRecordingWindow.isKey` / `isKeyWindow` (1842-1845), `KeyChanges.previous` / `isKey` / `close` and its doc (1854-1888). `testAfterAnotherWindowBecameKeyWhileAConfirmationIsOpenTheKeysReachTheConfirmation` and the rest of `KeyChanges` and `ViewFocus` stay. `git show 8530f199 -- app/macos` is the commit that added them; 3811670d changed the panel test and the `KeyChanges` doc later.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/app/boot/zanshin_window_host_test.dart` -- add the three matrix rows as widget tests over the real `ZanshinWindowHost` and `AppWindows` with `FakeWindowFactory`, and a stand-in for the engine's key window (Design Notes) -- run the first two red against today's `WindowManager`, and note the assertion lines.
- [x] `app/lib/src/features/window/app_window_manager.dart` -- add `AppWindowManager` -- each `Window` keeps its own state when another one closes.
- [x] `app/lib/src/features/window/app_windows.dart` -- remove `capture`, pass the builder through in `_create`, correct the comments -- the new widget attaches the registry itself.
- [x] `app/lib/src/app/boot/zanshin_window_host.dart`, `app/widgetbook/main.dart`, `app/lib/src/features/window/zanshin_window_root.dart` -- use and name `AppWindowManager`.
- [x] `app/test/app/menu/app_menu_model_test.dart`, `app/test/features/window/sheet_windows_test.dart`, `app/test/app/boot/zanshin_window_host_test.dart`, `app/test/features/window/app_windows_test.dart` -- move to `AppWindowManager`; read the open windows from `find.byType(Window)` or the attached registry instead of `WindowRegistry.of`.
- [x] `app/macos/Runner/WindowFrameStore.swift`, `app/macos/RunnerTests/RunnerTests.swift` -- remove `keyFrontmost()`, its hook, its class-doc bullet, its five tests and the helpers only they use -- no test shows a real case that only it handles; its tests simulate an AppKit choice that does not happen.

**Acceptance Criteria:**
- R3: WHEN one of Zanshin's windows closes, the frontmost remaining visible window shall be key and main, and shall stay so after Flutter has rebuilt.
- R3: WHEN the user types after the close, the frontmost window shall receive the keys.
- R3: WHEN Flutter asks to focus a window for another reason than a close, that window shall become key.
- R3: The runner shall contain no `keyFrontmost` code or tests.

## Implementation Notes

Planning evidence (2026-12-12):
- A scripted copy of `stuff/close-focus-repro` ran on the real engine (Flutter 5a1b24f9ad): open A, B, C; bring A, then B to the front; close B. Unkeyed `Window` widgets, as in Flutter's `WindowManager`: `A (made key by AppKit, while closing a window)`, Dart receives `view 1 focused`, B is destroyed, then `C (made key by Flutter's view focus request); frontmost window: A`. The same script with `key: ObjectKey(entry.controller)`: A becomes key while B closes, no focus request follows, A stays key and its focus node holds the primary focus. So the bug still exists in the pinned Flutter, and the key removes its cause.
- A throwaway widget test over Flutter's `WindowManager` showed the same: closing Settings (with Projects after it in the list, `autofocus`) makes Flutter request the focus for Projects. Closing the last window in the list, or content without `autofocus`, makes no request. The ticket's reading (the focus history picks the window) is therefore not the cause.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 27 findings — high 0, medium 1, low 17, false 9, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[reject]` No test shows that AppKit itself picks the frontmost window -- true, but the removed runner tests simulated AppKit too, and the inactive test host gets no real key changes. The evidence is the ticket's diagnostic log and two runs on the real engine; the stand-in's doc names the run it follows.
    - `[low]` `[patch]` No test closes a window that is not key -- real: without the window key this case also makes the hidden window key. Added `closing a window that is not key leaves the keys with the key window`; `_KeyWindows.close` now handles it.
    - `[low]` `[patch]` No test takes away the first window, as dismissing the splash does -- same cause as the verification-gap finding; fixed there.
    - `[false]` `[reject]` `FocusAttachment.detach` can still pick a hidden window when Zanshin is inactive or a native panel is key -- in both cases the view gets `unfocused` first and parks the focus on the root scope (`view.dart`, `didChangeViewFocus`), so the closing window holds no primary focus.
    - `[low]` `[reject]` `AppWindowManager` has no test file of its own -- the host tests render it through the production path and fail without the key; a second file would repeat them.
    - `[low]` `[reject]` `attach` ignores a second registry silently -- `runWidget` mounts the widget once per process, so no path reaches it; "the first call wins" was there before. A guard would be new code for an unreachable state.
    - `[low]` `[patch]` The doc does not say what going back to Flutter's widget needs -- added to the class doc.
    - `[low]` `[patch]` The doc does not say that `WindowRegistry.of` finds nothing under the widget -- added to the class doc.
    - `[low]` `[defer]` `AppWindows.attached` serves only a test -- true, and it did before this change.
    - `[low]` `[reject]` `_KeyWindows.settle()` can loop forever -- only while two windows take the focus from each other; the test then ends in its timeout. A round limit is extra code for a state no test reaches.
    - `[false]` `[reject]` A request for a closed window stops the helper with a null check -- it fails loudly at the line that names the request, which is what a test helper must do.
    - `[low]` `[patch]` The test of the kept field looks like a second witness -- a comment now says what it guards.
    - `[false]` `[reject]` The test of a request without a close does not check the window order -- the order belongs to the stand-in, whose `_makeKey` never changes it; the assertion could not fail.
    - `[low]` `[reject]` `glass_profile_test.dart` was not run -- it is a manual profiling entry point that now mounts the same widget the host tests cover; noted under residual risks.
    - `[low]` `[patch]` `KeyChanges.key` is readable from outside without a reader -- made `private`.
  - Edge Case Hunter
    - `[low]` `[reject]` The key window closes while only a minimised window remains: Flutter asks to focus that window -- the ticket excludes a window the user minimised, and it was so before.
    - `[low]` `[reject]` A second mount with the same `AppWindows` -- as the `attach` finding above.
    - `[false]` `[reject]` With the About panel made key by the close, Flutter keys the last focused window -- AppKit makes the project window key over the About panel (the ticket's note of 2026-12-12), so a Flutter window reports `focused`.
  - Verification Gap
    - `[medium]` `[patch]` No test sees a closed window leave the tree of `AppWindowManager`, least of all the first one -- the first host test now closes the first window and reads the remaining `Window` widgets and contents.
  - Intent Alignment
    - `[false]` `[reject]` 3.1 The cause differs from the one the ticket states -- the ticket marks its reading as not stepped through; the real-engine runs with and without the key disprove it.
    - `[low]` `[reject]` 3.2 Key and main are checked in a Dart model, not natively -- the ticket allows a widget test of the focus path; the menu check mark and ⌘W are Ralph's check.
    - `[false]` `[reject]` 3.3 The red run is not visible in the diff -- it is recorded under Witnesses.
    - `[false]` `[reject]` 3.4 Typing is tested through the text input connection -- the ticket asks for a widget test of the focus, and this reads the field.
    - `[false]` `[reject]` 3.5 A window opened or brought forward occurs only as setup -- the setup runs both in every focus test, and the tests check the window order after it; the third test checks a request without a close directly, which is what requirement 6 asks for.
    - `[low]` `[reject]` 3.6 The runner has no test of the key window after a close any more -- the runner has no code for it any more. Closing a window that is not key now has a Dart test.
    - `[low]` `[patch]` 3.7 The tests close only Settings -- the first host test now closes Projects too.
    - `[false]` `[reject]` 3.8 `WindowRegistry.of` finds nothing below the widget -- no caller exists, as the finding says itself; the class doc names it now.

## Design Notes

**The side of the fix:** Dart only. The request is wrong at its source: with keyed windows Flutter sends none after a close. The runner cannot tell a wrong request from a right one, and AppKit's own choice on close is right.

`AppWindowManager` mirrors Flutter's widget, so callers change by one line:

```dart
class AppWindowManager extends StatefulWidget {
  const AppWindowManager({required this.windows, required this.initialWindows, super.key});
  // State: creates the WindowRegistry, registers initialWindows, calls windows.attach(registry) in initState.
  // build: ListenableBuilder over the registry → ViewCollection(views: [
  //   Window(key: ObjectKey(entry.controller), controller: entry.controller, child: entry.builder(context)), …])
}
```

**Stand-in for the engine in the tests**, after the log of the real run: making a window key sends `unfocused` for the old key window, then `focused` for the new one. A close sends no `unfocused` for the closed window; it sends `focused` for the frontmost remaining window before the window's `onWindowDestroyed`. A focus request from Flutter makes its window key at once, without changing the order front to back. The test reads the stand-in's key window and the text fields' contents.

## Verification

**Commands:**
- `cargo make test-app test/app/boot/zanshin_window_host_test.dart` -- expected: the new tests failed before the change and pass after it
- `cargo make test-app` -- expected: the whole app suite passes
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- expected: no change
- `cargo make --allow-private test-runner` -- expected: every runner XCTest passes

**Manual checks (if no CLI):**
- Real engine and runner: a throwaway entry point under `app/` (deleted afterwards) runs `ZanshinWindowHost` and `AppWindows` with the real window factory, opens the project window, Settings and Projects, brings the project window and then Settings to the front, and closes Settings. The project window is key, Projects is not.
- Ralph, after the loop: the ticket's reproduction. The Window menu checks `alpha`, and ⌘W closes `alpha`.

### Verification notes (2026-12-12)

**Witnesses** (`app/test/app/boot/zanshin_window_host_test.dart`):
- `closing the front window leaves the frontmost remaining window key, not the hidden next one` -- red with Flutter's `WindowManager`: `Expected: not contains 'projects'  Actual: ['projects']`. With the key window asserted first, red again without the key in `AppWindowManager`: `Expected: 'main'  Actual: 'projects'`. Green with the key.
- `closing a window that is not key leaves the keys with the key window` (added in the review) -- red without the key in `AppWindowManager`: `Expected: 'main'  Actual: 'projects'`. Green with it.
- `Projects first: its request, its content through runWidget, then the project window beside it` (the closing part added in the review) -- unchanged behaviour. It fails when `AppWindowManager` renders its initial windows besides the registry's.
- `the window the close makes key keeps the field that had the focus` -- NOT a witness of this change. It also passes with Flutter's `WindowManager`, with and without a navigator in the window: moving the content keeps its focus. It guards the new widget: with `UniqueKey()` in place of the controller's key it fails with `Expected: 'projects'  Actual: 'main'`.
- `a window whose content asks for the focus without a close becomes key` -- unchanged behaviour ("as today"), green before and after.

An autofocus text field alone does not show the defect: `EditableText` runs its `autofocus` once, also when its content moves. `Focus(autofocus: true)` runs it again, and every `Navigator` has one. The test windows therefore have a navigator, as the app's window roots do; the Projects window of the second test has none, because it must not autofocus.

**Checks** (the last run, after the review's patches; the real-engine run was before them, and they change no code it ran):
- `cargo make test-app test/app/boot/zanshin_window_host_test.dart` -- 6 passed.
- `cargo make test-app` -- 4414 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --output=none --set-exit-if-changed lib test widgetbook integration_test` in `app/` -- no change.
- `cargo make --allow-private test-runner` -- 57 of 57 passed.
- Real engine and runner, throwaway entry point (deleted), own home folder, without `keyFrontmost`. With the key: Dart hears `main focused`; `settings closed: key [main], front to back [main, projects], focus field main`, the same a second later. Control run without the key: `main focused`, `main unfocused`, `projects focused`; `settings closed: key [projects], front to back [main, projects]`.

**Beyond the Code Map:** `app/integration_test/glass_profile_test.dart` moved to `AppWindowManager` too. It relied on `capture` to attach the registry; without one, closing its window throws. It was analysed, not run.

## Auto Run Result

Status: built

**Summary:** When a window closes, the frontmost remaining window is key and stays key, and typed keys reach it. The fix acts on the Dart side only: Flutter's `WindowManager` builds its `Window` widgets without keys, so the next window in the list took over the closed one's state and asked for the focus again. Zanshin's own `AppWindowManager` keys each window by its controller, and Flutter sends no request after a close. `keyFrontmost()` of Bug 14.90 is gone with its tests: no test showed a real case that only it handles.

**Files changed:**
- `app/lib/src/features/window/app_window_manager.dart` -- new: renders the windows, each with its own key; names the Flutter issue.
- `app/lib/src/features/window/app_windows.dart` -- `capture` removed; comments follow.
- `app/lib/src/app/boot/zanshin_window_host.dart`, `app/widgetbook/main.dart`, `app/integration_test/glass_profile_test.dart` -- use the new widget.
- `app/lib/src/features/window/zanshin_window_root.dart` -- comment only.
- `app/macos/Runner/WindowFrameStore.swift`, `app/macos/RunnerTests/RunnerTests.swift` -- `keyFrontmost()`, its five tests and their helpers removed.
- `app/test/app/boot/zanshin_window_host_test.dart` -- four new tests and one extended test.
- `app/test/app/menu/app_menu_model_test.dart`, `app/test/features/window/sheet_windows_test.dart`, `app/test/features/window/app_windows_test.dart` -- moved to the new widget.

**Review:** 27 findings. Patched: 8 findings (1 medium, 7 low). Deferred: 1 (`AppWindows.attached`). Rejected: 18, each with its reason in the Review Triage Log.

**Follow-up review:** not recommended. Patched entries: high 0, medium 1.

**Verification:** see "Verification notes". The full gate and the coverage were not run, by this run's gate rule.

**Findings that do not reproduce:** the ticket's reading that Flutter picks the hidden window from its focus history. The same steps on the real engine pass once the windows have keys.

**Residual risks:**
- Ralph's check on the real screen is open: the Window menu checks `alpha`, and ⌘W closes `alpha`. The real-engine run read the key window and the Dart focus; it did not use the menu or the keyboard.
- The catalogue and the glass profile were analysed, not started.
- When only minimised windows remain after a close, Flutter can still ask to focus one of them (excluded by the ticket).
