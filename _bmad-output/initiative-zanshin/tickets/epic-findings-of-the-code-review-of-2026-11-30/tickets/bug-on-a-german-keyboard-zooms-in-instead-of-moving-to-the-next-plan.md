---
title: 'On a German keyboard, ⌘´ zooms in instead of moving to the next window'
type: bugfix
ticket: '91'
created: '2026-12-11'
status: built
baseline_revision: 'd7187211c4cb51acb5d0df4f18ced4d39c5d62d5'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred:
  - summary: >-
      A real US ⌘= is assumed to reach Flutter with the character `=`; if it arrived without one, ⌘= would stop zooming in.
    evidence: |-
      Unverified. The engine fills KeyEvent.character from NSEvent.characters (FlutterEmbedderKeyResponder.mm, getEventString), which with ⌘ held should be "=". Settled by Ralph's check on the real screen: US input source, ⌘= zooms in one step.
    location: >-
      app/lib/src/features/window/window_zoom_box.dart:69
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** The app-wide Zoom In handler (`bindWindowZoom`) takes every ⌘ key down whose logical key is `equal`. The macOS engine gives the German ´ key (a dead key with and without Shift, at the US `=` position) the US logical key `equal`, so ⌘´ zooms in and AppKit never sees the key it uses for "Move focus to next window".

**Approach:** The handler also requires the event's character to be `=`. ⌘= on a US layout carries `=` and still zooms in; ⌘´ on a German layout carries no `=` (the dead key gives `´` or nothing), so the handler leaves it, and AppKit gets it the way it already gets ⇧⌘´.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the zoom steps, the View menu's zoom items (`app/lib/src/app/menu/app_menu_model.dart`, ⌘+ as a `CharacterActivator`), the runner's window order and key handling (Bugs 14.86, 14.88, 14.90), or what ⇧⌘´ does.

</intent-contract>

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/window/window_zoom_box_test.dart` -- in the `bindWindowZoom` group add a widget test: ⌘ plus a key down with logical key `equal` and character `´` leaves the zoom; ⌘ plus `equal` with character `=` still zooms in -- the witness; run it red first.
- [x] `app/lib/src/features/window/window_zoom_box.dart` -- in `zoomIn` of `bindWindowZoom` also return `false` when `event.character != '='`; say why in the doc comment (the engine gives the German ´ dead key the US `equal` logical key).

**Acceptance Criteria:**
- R3: WHEN the user presses ⌘´ on a German input source, the zoom shall keep its value and the handler shall leave the key unhandled, so macOS moves to the next window.
- R3: WHEN the user presses ⌘= on a US input source, the zoom shall rise one step.
- R3: WHEN the user picks View › Zoom In, Zoom Out or Actual Size, or presses their shortcuts, the zoom shall change as before.

## Implementation Notes

Oneshot: one condition in one handler plus one widget test, well under 100 lines.

Reproduction (requirement 1), from the engine source at the installed Flutter SDK (`engine/src/flutter/shell/platform/darwin/macos/framework/Source/`):
- Logical key: `FlutterKeyboardManager.mm` builds the layout map per key code; a key with no EASCII clue (both clues dead keys or non-Latin) gets the US layout's key. The German ´ key is key code 0x18 (`kVK_ANSI_Equal`), a dead key with and without Shift (´ and `), so its logical key is `equal` (US `=`; the engine test's `kUsLayout` has 0x3d/0x2b at 0x18).
- Character: `FlutterEmbedderKeyResponder.mm` fills `character` from `NSEvent.characters` (`getEventString`), which for a dead key is `´` or empty, never `=`. The handler before this change took the event because it checked only the logical key and ⌘ (`window_zoom_box.dart`, `zoomIn`), and returned `true`, so the engine never passed the key on to AppKit.
- Not reproduced on the real keyboard in this unattended run (no input source switch); Ralph's check on the real screen covers it.

Requirement 3 (AppKit's window cycling) rests on Ralph's check on the real screen: a key the Flutter handlers leave unhandled goes on to AppKit the same way ⇧⌘´ does today, which already works. The witness shows the Flutter side: `sendKeyDownEvent` reports ⌘´ unhandled.

Done: `zoomIn` in `app/lib/src/features/window/window_zoom_box.dart` also requires `event.character == '='`; its doc comment says why (and loses its story reference, as the comment rule asks for a rewritten comment). New widget test in `app/test/features/window/window_zoom_box_test.dart`. No other test sends the `equal` key (`rg LogicalKeyboardKey.equal app/test app/integration_test`). Risk: on a real US ⌘= the engine's character is `NSEvent.characters`, which is `=` with ⌘ held; if it ever were empty, ⌘= would stop zooming, which Ralph's check on the real screen covers.

### Verification notes

Witnesses:
- `bindWindowZoom ⌘ with the equal key zooms in only when it types =; the German ´ key is left unhandled` (app/test/features/window/window_zoom_box_test.dart) — red before the change: `Expected: false  Actual: <true>  ⌘´ goes on to AppKit` (line 214 at the time).

Checks run:
- `cargo make test-app test/features/window/window_zoom_box_test.dart` — red before the change (1 failed), then 7/7 passed.
- `cargo make --allow-private test-dart-analyze` — `dart analyze: 0 findings.`
- `dart format --set-exit-if-changed` on both files — first run reformatted the test (exit 1), then 0 changed (exit 0).
- After the review patches: the same three checks — 7/7 passed, 0 findings, 0 changed.
- No visual check in the running app: the change touches key handling only, nothing drawn; ⌘´ and ⌘= need the real keyboard and input sources, which is Ralph's check on the real screen.

## Plan Change Log

## Review Triage Log

### 2026-12-11 — Review pass
- verdicts: 15 findings — high 0, medium 1, low 6, false 5, maybe-false 3
- findings:
  - `[medium]` `[patch]` (verification-gap) The empty-character form of ⌘´ is not tested; a loosened guard that lets a missing character through would pass the suite — added `expect(await press(''), isFalse, …)` to the witness test, zoom still 100.
  - `[low]` `[patch]` (verification-gap) The new doc sentence is hard to parse — rewritten into two plain sentences.
  - `[maybe-false]` `[reject]` (edge-case) On "Dvorak – QWERTY ⌘" ⌘= may stop zooming because the logical key and the character come from different layouts — not checked on such a layout; if true only low: a rare layout neither of Ralph's input sources uses, and View › Zoom In (⌘+) still works there.
  - `[low]` `[patch]` (blind) Doc comment hard to parse — same root as the verification-gap row; same rewrite.
  - `[medium]` `[patch]` (blind) Empty or null character case has no test — same root as the first row; same added press.
  - `[maybe-false]` `[reject]` (blind) ⌘-switching layouts lose ⌘= — same as the edge-case row; same reason.
  - `[low]` `[patch]` (blind) The older ⌘= test gets `=` only through flutter_test's default character — it now passes `character: '='` explicitly.
  - `[low]` `[reject]` (blind) The test setup is copied again — a helper is a refactor of test code beyond this fix; the group already repeats it, no defect.
  - `[false]` `[reject]` (blind) The two tests simulate different platforms — the handler reads only the logical key, the character and `HardwareKeyboard`'s modifier state, which every simulated platform sets alike; the older test's outcome does not depend on the platform.
  - `[low]` `[patch]` (blind) The comment above the new test repeats the doc comment — deleted.
  - `[false]` `[reject]` (intent-alignment) Requirement 1 is met by reading the engine, not by a real key — the ticket asks the plan to record the event and that the handler takes it; both are recorded (engine citations) and the witness test, red before the change, shows the handler taking such an event; the real-keyboard check is Ralph's.
  - `[false]` `[reject]` (intent-alignment) Other Flutter keyboard consumers are not in the test — `rg LogicalKeyboardKey.equal app/lib packages` finds only this handler, and the menu's `CharacterActivator('+', meta: true)` does not match ´.
  - `[low]` `[reject]` (intent-alignment) Requirement 3 (AppKit's window cycling) is not exercised — no Flutter test can observe it; the ticket's notes allow resting it on the check on the real screen, which the plan says.
  - `[false]` `[reject]` (intent-alignment) Requirement 5 (menu shortcuts) is untested — the diff does not touch the menu or its activators; `app/test/app/menu/app_menu_model_test.dart` keeps covering them.
  - `[maybe-false]` `[defer]` (intent-alignment) A real US ⌘= is assumed to carry the character `=` — if it did not, ⌘= would stop zooming (medium, unverified); settled by Ralph's check on the real screen with the US input source.

## Auto Run Result

Status: built

Summary: the app-wide Zoom In handler (`bindWindowZoom`) now takes ⌘ plus the `equal` key only when the key types `=`. The macOS engine gives the German ´ dead key the logical key `equal`, so before the fix ⌘´ zoomed in and AppKit never saw it; now the handler leaves it unhandled, and AppKit gets it as it gets ⇧⌘´.

Files changed:
- `app/lib/src/features/window/window_zoom_box.dart` — the `event.character != '='` guard and its reason in the doc comment.
- `app/test/features/window/window_zoom_box_test.dart` — the witness test (⌘´ with `´` and with no character left unhandled, zoom unchanged; ⌘= with `=` handled, zoom up one step); the older ⌘= test passes `character: '='` explicitly.

Review: 15 findings. Patched 4 entries (1 medium, 3 low; 6 rows). Deferred 1 (US ⌘= character assumption, medium unverified). Rejected 8, each with its reason in the Review Triage Log.

Follow-up review recommended: false (one medium patched, no high).

Verification: see Verification notes above — the witness test red before the change and green after; app tests 7/7; analyze 0 findings; format clean. Full gate not run (gate rule of this run).

Residual risks: Requirements 2–4 on real hardware (⌘´ cycles windows with the German input source; ⌘= zooms with the US one) rest on Ralph's check on the real screen.

## Verification

**Commands:**
- `cargo make test-app test/features/window/window_zoom_box_test.dart` -- expected: all pass; the new test fails before the change.
- `cargo make --allow-private test-dart-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed app/lib/src/features/window/window_zoom_box.dart app/test/features/window/window_zoom_box_test.dart` -- expected: no change.

**Manual checks (if no CLI):**
- Ralph, on the real screen: German input source, built-in keyboard, ⌘´ moves to the next of Zanshin's windows and the zoom stays; US input source, ⌘= zooms in one step.
