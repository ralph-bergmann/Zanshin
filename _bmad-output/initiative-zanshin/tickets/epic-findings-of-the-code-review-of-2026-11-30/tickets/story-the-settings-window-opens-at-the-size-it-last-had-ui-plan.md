---
title: 'The Settings window opens at the size it last had [UI]'
type: feature
ticket: '120'
created: '2026-12-16'
status: done
baseline_revision: '3f9681d804dd36f3ca6d22b3d563a8e996bf3a9e'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      A tab or page of the Settings window opens at the scroll position of the one before it, so Immutable commits can
      open with its title and the ‹ back link out of view.
    evidence: |-
      All tabs and pages but the Config file page share one ScrollController and one SingleChildScrollView; only the
      page inside is keyed. Scroll the Project tab down to the "Immutable commits" row in a low window and click it: the
      page opens at the same offset. The code before this change did the same. A window that reopens at a low size shows
      it more often. The tests scroll each page to its end first, so they do not see it. Likely fix: start at the top
      when the shown page changes, with a widget test that finds ‹ in view.
    location: >-
      app/lib/src/features/settings/settings_window.dart, _SettingsBody
    severity: medium
    resolved: >-
      2026-12-16 — fixed (plan-14-120-closing-run, commit 3397c4aa): the body goes to its top when another tab, page or
      project's settings show.
  - summary: >-
      In a low Settings window the Config file page has no room for its editor once jj refuses a Save, and at 620 × 420
      the Save and Revert buttons lie under the footer.
    evidence: |-
      Measured in a widget test on 2026-12-16 (removed again), window 620 wide. Without an error the editor is 32 high
      at 420, 112 at 500 and 352 at 740. With a refusal of two lines it is 0 high at 420 and at 500. At 420 the column
      overflows (FlutterError) and Save lies at 393 to 423, over the footer. With six lines the same happens at 500. The
      page is a Column with the well in an Expanded and does not scroll. Layout and minimum size are older than this
      change, but before it a window was this low only until it closed; now it reopens so, and REQ-05 does not hold in
      this state. The fix needs a design decision: a least height for the editor and a page that scrolls around it, or
      a refusal that scrolls by itself.
    location: >-
      app/lib/src/features/settings/settings_config_file_page.dart, SettingsConfigFilePage.build
    severity: medium
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.125.
---

<intent-contract>

## Intent

**Traces:** REQ-01, REQ-02, REQ-03, REQ-04, REQ-05, REQ-06, REQ-07 (the ticket's own; it covers no requirement of the epic)

**Problem:** The Settings window changes its height with every tab and page, and it forgets the size the user gave it: each opening starts again at 620 × the height of the tab. A Mac user expects a resizable window to keep its size.

**Approach:** Settings becomes a window like Push: a first size, the saved size read back by the runner, its content filling and scrolling inside it. The code that let its height follow the tab goes, in Dart and in the runner, and the design system describes the new rule.

## Boundaries & Constraints

**Always:**
- The minimum stays 620 × 420 × zoom, the level stays normal, it opens centred over the project window, and it does not keep the app alive.
- The size and place of a confirmation window stay: its height goes on following its text. The rows, groups and order of the tabs stay.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Nothing stays of the code that only served the height that follows the tab: `SettingsHeightFollower`, `HeightFollowingWindow` with its log record of a blocked size call, `NaturalHeight`, `settingsWindowMaxHeight`, `DialogMove` with `setMoveHandler`, and their tests. `WindowFrameMode.position` is not part of that: a confirmation uses it.
- No publishing of the design system to claude.ai (Ralph's, after the loop); no change in `_bmad-output/implementation-artifacts/design/` (the prototype).
- The app never runs under its normal bundle id in this run: it would overwrite Ralph's saved window frames.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01 | Opens again, also after a restart | the window was left at 800 × 650 | 800 × 650, centred over the project window | No error expected |
| REQ-01 | The saved size is below the minimum, or larger than the display | zoom grew; smaller display | at least 620 × 420 × zoom; at most the visible area | No error expected |
| REQ-02 | No saved size | first opening | 620 × 740 (wider when 620 × zoom is) | No error expected |
| REQ-03, REQ-04 | General → Project → Immutable commits → Config file → back | window at any size | no size call on the window | No error expected |
| REQ-05 | A page higher than the window | 620 × 420 | the last row can be scrolled into view; tabs and footer stay in the window | No error expected |
| REQ-05 | A page lower than the window | 620 × 1000 | the footer stays at the window's bottom edge | No error expected |
| REQ-06 | Config file page | window 420, then 900 high | the editor is higher by 480 | No error expected |

</intent-contract>

## Code Map

Dart, `app/lib/src/`:
- `features/window/app_windows.dart` -- `settingsWindowSpec` (620-629) → like `pushWindowSpec` (643-651): `size: Size(620, 740)`, `constraints: BoxConstraints(minWidth: 620, minHeight: 420)`, default `frame: full`. `settingsWindowMinimum` (631-632) goes. `create` (232-238) makes the first size at least the zoomed minimum and `_applyZoom` (499) scales the minimum of every window that has a size: nothing to add for the zoom. Goes: `_moveHandlers` (135), `setMoveHandler` (343-352), the two handler calls and `moved` in `openOrActivate` (271-283; keep the warning and the "still open" check), `DialogMove` (804-814), `MoveHandler` (816-817). The `bool` of `followDialog` / `followRememberedDialog` / `DialogFollower` (111-114, 774-785) only served `DialogMove` → `Future<void>`.
- `features/window/remembered_window_controller.dart` -- `sendFollow` (142-146) → `Future<void>` like `sendEdited`; the doc of `WindowFrameMode.position` (85-87) names Settings. `remembered_dialog_window_controller.dart` -- `follow()` (61-71).
- `features/settings/settings_height_follower.dart`, `height_following_window.dart` -- delete.
- `features/settings/settings_window.dart` -- `NaturalHeight` (171-190), `following` (291, 354, 369, 375, 390: the column fills, the page is `Expanded`), the mixins (412), `_bindWindow` (429, 554-561), `unbindFollowedWindow` (478, 494), imports and the `implementation_imports` ignore, docs (33-48, 408-414). `_disposed` stays (used by `_guard`, `_confirmDiscard`).
- `features/window/zanshin_window_root.dart` 35 -- the doc names Settings; `sizeToContent` stays for confirmations. `app/app_module.dart` 35 and 73 -- `sizeToContent: true` of the Settings root goes; then `dart run build_runner build` in `app`.

Runner, `app/macos/`:
- `Runner/WindowFrameStore.swift` -- `restore` with `full` already reads the saved size back (also one saved while the window was position-only), applies the minimum and the visible area. Only confirmations (and a catalogue window) stay `position`; they are not resizable and the app never calls them again. So this only served Settings and goes: `Placement.userSized` with its code in `observe` (143-145, 408-414, 421, 432-435), the answer of `handleFollow` (288-305 → `result(nil)`), the `limited:` parameter of `centre` (`full` limits already) and the `placement.frame = frame` inside its size branch (549-553). `fitted`, the top-edge and the bottom-edge rule stay. Class docs: 61-68, 85-98.
- `RunnerTests/RunnerTests.swift` -- `forEachDialog` (720): Settings → `"full"`. `forEachContentSizedDialog` (788) and `forEachFollowedDialog` (983) name Settings. Only about Settings: 806, 869, 1024, 1046. `follow` (502) answers `Bool?`; 934 reads it. 627 is the saved size read back, at the Push level.

Tests, `app/test/`: `features/settings/settings_height_follower_test.dart` (delete), `settings_window_test.dart` 211-449, `helpers/fake_windows.dart` (`limitWindowHeight`, `FakeProjectDisplay`), `helpers/settings_rig.dart`, `app/app_window_coordinator_test.dart` 291-307, `app/zanshin_app_test.dart` 225 and 275 (Push at 169 is the pattern), `features/window/app_windows_test.dart` 205, 390-476, 560, 1180-1280, `features/window/remembered_window_args_test.dart` 55-85 and 108-120, `widgetbook/catalogue_windows_test.dart`. Pattern for "its content never sizes the window": `features/sync/push_window_test.dart` 93-126 and 262-287.

Catalogue: `app/widgetbook/folders/windows.dart` 261-262, 512-515 (docs say Settings' height follows the tab); its content-sized scaffold stays as the demo of `position`.

Design system, `_bmad-output/implementation-artifacts/design_system/`: `components/window/Window.prompt.md` 18 and 22, `Window.d.ts` 3, `readme.md` 333 (the Push line 330 is the model for the wording) and the dated list of its Sync section, `ui_kits/desktop/dialogs.jsx` 252-253 (the Push window in `app.jsx` is the model: `height={640}` with `maxHeight: "calc(100vh - 64px)"`), its block and `sourceHashes` entry in `_ds_bundle.js`. `.claude/skills/design-artifacts/render_check.js` has no check of the Settings window; `SKILL.md` E names the number of checks.

## Tasks & Acceptance

**Execution** (tests first, each seen red before its change):
- [x] `app/test/app/app_window_coordinator_test.dart`, `app/test/app/zanshin_app_test.dart`, `app/test/features/window/app_windows_test.dart` -- the Settings plan: first size 620 × 740, minimum 620 × 420, frame `full`, level normal; at a zoom the minimum scales; the Settings root is not sized to its content -- REQ-01, REQ-02
- [x] `app/test/features/settings/settings_window_test.dart` -- replace 211-449 by tests in a window of the real spec whose content has the window's size: no size call over every tab and page (tapped); at 620 × 420 each page scrolls to its last row with tabs and footer in the window; in a high window the footer is at the bottom; the editor gains 480 between 420 and 900; the zoom keeps reaching the open window's minimum -- REQ-03 to REQ-06
- [x] `app/lib/src/features/window/app_windows.dart`, `remembered_window_controller.dart`, `remembered_dialog_window_controller.dart` -- the spec as above; `DialogMove`, the move handlers and the `bool` of following go
- [x] `app/lib/src/features/settings/settings_window.dart`, `app/lib/src/app/app_module.dart`, `app/lib/src/features/window/zanshin_window_root.dart` -- the content fills the window; delete `settings_height_follower.dart` and `height_following_window.dart` and their test; regenerate the DI files
- [x] `app/test/helpers/fake_windows.dart`, `app/test/features/window/*` -- drop the stand-ins and tests of the removed code; keep "called again moves, then comes to the front, also after a failed move"
- [x] `app/macos/RunnerTests/RunnerTests.swift`, `app/macos/Runner/WindowFrameStore.swift` -- a Settings window (normal level, minimum 620 × 420) that was resized opens at that size in a new store, also when it was saved position-only; then remove what only served Settings. The confirmation keeps every test it has
- [x] `app/widgetbook/folders/windows.dart`, `app/test/widgetbook/catalogue_windows_test.dart` -- docs and what the test says about the Settings window
- [x] `design_system/` files above, `_ds_bundle.js`, `render_check.js`, `SKILL.md` -- REQ-07; a render check that the kit's Settings window has one height on both tabs, the Immutable commits page and the Config file page, with tabs and footer in view

**Acceptance Criteria:**
- REQ-01: WHEN the Settings window opens, the app shall give it the size it last had, also after a restart.
- REQ-02: IF no size is saved, THEN the Settings window shall open at 620 × 740.
- REQ-03: WHILE the Settings window is open, the app shall not change its size because of its content.
- REQ-04: WHEN the user changes the tab or opens a page of a tab, the window shall keep its size.
- REQ-05: WHILE a page is higher than the window, it shall scroll between the tabs and the footer, which both stay in view.
- REQ-06: WHILE the Config file page shows, its editor shall take the height that the window leaves.
- REQ-07: The design system's files shall describe the size of the Settings window as REQ-01 to REQ-06 do.
- WHEN an open dialog window is called again while the project window is on another display, it shall move there and fit its visible area, as before.

## Implementation Notes

- `centre` in the runner now limits only `full` dialogs. The test that `follow` limits a dialog too high for the display therefore runs for Push, Settings, Projects and Configurations, and no longer for the confirmation, which the app never calls again. The confirmation keeps its other tests.
- The test of `follow` between two real displays (1046) stays in a shorter form: it now shows that a limited Settings window keeps the lower height when it is called back.
- `app/test/widgetbook/catalogue_windows_test.dart` says nothing about the Settings window, so it is unchanged.
- Seen on the pictures, not changed: the body keeps its scroll position when the tab or page changes, so *Immutable commits* opens scrolled down, with its title and ‹ above the visible part, after the user scrolled to its row. The code before this change did the same (one `ScrollController` for all pages), but a low window shows it more often.

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass

- verdicts: 30 findings — high 0, medium 6, low 19, false 5, maybe-false 0
- findings, Blind Hunter:
  - `[medium]` `[defer]` a page can open scrolled down, with its title and ‹ out of view — one `ScrollController` and one unkeyed scroll view for all pages keep the offset. The code at the baseline does the same; recorded in `deferred`.
  - `[low]` `[reject]` the first size ignores the zoom in height (930 × 740 at 150 %) — REQ-02 fixes 620 × 740 and only the minimum scales, as for Push, Projects and Configurations. Scaling the first size would be a new rule for every window.
  - `[low]` `[reject]` zooming in and out again leaves the window wider — true for every window with a size: a zoom change only grows a window below its new minimum (`AppWindows.zoom`). REQ-03 is about the content. Shrinking back needs the size before the zoom as new state.
  - `[low]` `[reject]` a small display overwrites the chosen size — `full` windows save the size they last had, and REQ-01 asks for that. `Window.prompt.md`, "Size", says that the lower height stays. A second saved size would be new state for every window.
  - `[medium]` `[defer]` the Config file page after a refused Save is not covered at the minimum height — measured: the editor is 0 high and Save lies over the footer at 620 × 420. Same layout and minimum at the baseline; recorded in `deferred`.
  - `[low]` `[patch]` the test for a window replaced during the follow is gone — restored without the move handler in `app_windows_test.dart`, seen red with a weaker guard.
  - `[low]` `[reject]` the REQ-03/04 test collects sizes in a set and misses a call with the same size — true, but such a call changes nothing the user sees, and no size call is left in the Settings feature. The listener also fires for title changes, so counting needs a recording controller.
  - `[low]` `[patch]` the render check cannot see a footer in mid-window — it now compares the footer's bottom edge with the window's.
  - `[low]` `[patch]` the design system's changelog leaves out that the window keeps the lower height when called back to a higher display — sentence added to the entry in `readme.md`.
  - `[low]` `[reject]` the prototype in `design/` still says the height follows the tab — out of scope: the run's design-system rule allows changes under `design_system/` only. Named under residual risks.
  - `[low]` `[reject]` the ticket's own check in the running app was not done — true; no defect in the code. Named as an open check in the run's result.
  - `[false]` `[reject]` the last step of the new runner test repeats an existing test — it repeats the path of `testADialogThatWasPositionOnly…`, but no harm is named. The step pins the case the ticket's Notes name for Settings: a frame saved while the content decided the height.
- findings, Edge Case Hunter:
  - `[medium]` `[defer]` a new page opens at the old offset — same entry as the first finding.
  - `[medium]` `[defer]` the editor gets no height while a refusal shows at 620 × 420 — same entry as the Blind Hunter's.
  - `[low]` `[reject]` a zoom step can grow a low Settings window past the display's bottom edge — true since the window is no longer position-only, and true for Push, Projects and Configurations. It takes a window lower than 420 × zoom near the bottom edge; the fix is a guard in the runner for all `full` windows.
  - `[low]` `[reject]` a zoom change while the window is being created leaves the old minimum until the next change — `AppWindows.create` reads the zoom before the runner answers. It takes a zoom change within that call, for every window; the fix is one more branch.
- findings, Verification Gap Reviewer:
  - `[low]` `[patch]` nothing tests a dialog closed and opened again during the follow — same entry as the restored test.
  - `[medium]` `[defer]` all scrolling pages share one scroll position — same entry as the first finding.
  - `[low]` `[reject]` "a failing follow is logged …" never checks the log — true at the baseline too. The warning is only a log line, and checking it needs a log listener in the test.
- findings, Intent Alignment Auditor (it describes and does not ask for work):
  - `[low]` `[reject]` REQ-01 is tested in two halves, never in the running app — the ticket's table asks for these two tests; open check named in the run's result.
  - `[low]` `[reject]` a size the app imposed on a lower display becomes the last size — same reason as the Blind Hunter's.
  - `[low]` `[reject]` "no size call" is tested as "no other size" — same reason as the Blind Hunter's.
  - `[false]` `[reject]` REQ-05 is shown in a widget test, and the row checked on Immutable commits is not the last one — the ticket asks for a widget test, and the test scrolls the page to its end, so what lies below that row is in view too.
  - `[medium]` `[defer]` Immutable commits can open scrolled down — same entry as the first finding.
  - `[false]` `[reject]` REQ-06 is measured on the user's Config file page only — both pages take the same branch of `_SettingsBody`, and "every page scrolls to its lowest row" visits the project's page as well.
  - `[low]` `[reject]` the prototype still states the old rule — same reason as the Blind Hunter's.
  - `[false]` `[reject]` the runner no longer limits a confirmation that is called again — `SheetWindows.open` creates each confirmation under a free key, so `follow` never reaches one.
  - `[low]` `[reject]` the window root's factory still takes `sizeToContent`, which only Settings passed — confirmations need the field, and the DI generator hands every field the graph cannot provide to the factory. Leaving it out needs a second constructor.
  - `[low]` `[patch]` a test builds a content-sized root under the key `settings`, which the app no longer has — the test now uses `confirm-1`.
  - `[false]` `[reject]` the skill's render check and the catalogue's comments changed although the ticket does not name them — the ticket asks for render checks, and the comments described the removed behaviour.

## Design Notes

- How this run works: files change through Edit and Write only, never through Bash (`sed`, heredocs, inline `python`/`node`/`perl`); every command runs in the foreground with a timeout long enough; nothing is committed during implementation; every server started is stopped again.
- The runner part of REQ-01 exists: the store has always saved the Settings frame. So on a Mac with such a frame the first opening takes the last height, not 740 (the ticket's Notes say so).
- A called-again Settings window that was limited to a lower display keeps the lower height when it is called back, as Push, Projects and Configurations do. `Window.prompt.md` 18 says the opposite for a window that follows its content; only a confirmation is left there, and it is never called again.
- REQ-05 and REQ-06 partly held before (a limited window scrolled). Where a test of them is green without the change, say so under "Witnesses"; the footer at the bottom of a high window is the part that changes.
- The cards `window.card.html`, `immutable-page.card.html` and `remotes-config.card.html` show specimens at their own height and their captions stay true: they stay as they are.
- The prototype in `design/` still says the height follows the tab. It is not part of the design system, and Story 14.118 left it alone too: it stays, and the run's result names it.

## Verification

**Commands:**
- `cargo make test-app test/features/settings test/features/window test/app test/widgetbook test/features/sync/push_window_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: nothing changed
- `cargo make --allow-private test-runner` -- expected: all XCTests pass
- `flutter test test/design` in `packages/zanshin_ui` -- expected: all pass (the bundle's hashes)
- `bundle_check.js` on `http://localhost:8767/` -- expected: `differing 0, stale hashes 0`
- `render_check.js` on the same page -- expected: `0 failed`, more checks than 307

**Manual checks (if no CLI):**
- Pictures of General, Project, Immutable commits and Config file at 620 × 420 and 620 × 740, from a temporary test or an isolated copy of the app with its own bundle id -- expected: tabs and footer in the window, no cut text, the footer at the bottom edge

### Verification notes

**Checks** (2026-12-16):
- `cargo make test-app test/features/settings test/features/window test/app test/widgetbook test/features/sync/push_window_test.dart`: 1212 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 453 files, 0 changed
- `dart run build_runner build` in `app`: no tracked file changed
- `cargo make --allow-private test-runner`: 59 passed, the test between two displays among them
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed
- `bundle_check.js`: `blocks 78, differing 0, stale hashes 0`
- `render_check.js`: `313 passed, 0 failed`
- Pictures of General, Project, Immutable commits and Config file at 620 × 420 and 620 × 740, from a temporary widget test with the app's fonts (removed again): tabs and footer in the window, the footer at the bottom edge, no text cut inside a row. The app itself did not run.

Run again after the review's patches (2026-12-16):
- `cargo make test-app test/features/settings test/features/window test/app test/features/sync/push_window_test.dart`: 529 passed; `cargo make test-app test/widgetbook`: 684 passed (1213 together, one more than before)
- `test-dart-analyze`: 0 findings; `dart format` in `app`: 453 files, 0 changed
- `test-runner`: 59 passed, none skipped
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed
- `bundle_check.js`: `blocks 78, differing 0, stale hashes 0`; `render_check.js`: `313 passed, 0 failed`

**Matrix audit:** REQ-01 → `RunnerTests` `testTheSettingsWindowOpensAtTheSizeItLastHadAlsoAfterARestart` and `testAFullDialogSavedLargerThanTheScreenOpensInsideItsVisibleFrame`, `app_windows_test` "at a zoom …" · REQ-02 → the same runner test and the plan tests · REQ-03, REQ-04 → "no tab and no page changes it" (three sizes) · REQ-05 → "at 620 × 420 every page scrolls …" and "in a window higher than its page …" · REQ-06 → "the Config file page gives its editor all the height …". All ran and passed.

**Witnesses** (each seen red without the change):
- `app_windows_test`, "a dialog closed and opened again during the follow: the new window stays in front" (restored in the review; the behaviour did not change): with `controllerOf(key) == null` as the guard, expected `true`, actual `false` ("the closed one is not activated")
- `app_window_coordinator_test`, "openSettings twice: one window of its first size, …": expected `Size(620.0, 740.0)`, actual `null`
- `zanshin_app_test`, "the graph builds Settings under its root …": `sizeToContent` expected `null`, actual `true`
- `app_windows_test`, "each dialog controller receives exactly the constraints it passed …": at location [2] `0.0<=w<=620.0, 0.0<=h<=740.0` instead
- `app_windows_test`, "planNativeWindow names each request's controller …": has `size` with value `null`
- `app_windows_test`, "at a zoom a window is created with its constraints × the zoom …": expected `930.0<=w<=Infinity, 630.0<=h<=Infinity`, actual `0.0<=w<=930.0, 0.0<=h<=1110.0`
- `app_windows_test`, "a zoom change grows a window below its new minimum …": expected `Size(682.0, 740.0)`, actual `Size(620.0, 600.0)`
- `settings_window_test`, "no tab and no page changes it", three sizes: expected 620 × 740, actual 620 × 600; expected only 620 × 420, also got 620 × 740; expected 900 × 1000, actual 620 × 740
- `settings_window_test`, "at 620 × 420 every page scrolls to its lowest row …": expected `Size(620.0, 420.0)`, actual `Size(620.0, 740.0)`. With only the window's plan taken back it is green: the scrolling itself worked before.
- `settings_window_test`, "in a window higher than its page the footer is at the window's bottom edge": expected 985, actual 725
- `settings_window_test`, "the Config file page gives its editor all the height …": expected 480, actual 0
- `settings_window_test`, "a pick in the Zoom row scales the open window's minimum": with the old window plan put back, expected `Size(775.0, 525.0)`, actual `Size(0.0, 0.0)`. The user's result is not new: the removed code scaled this minimum on its own way.
- `RunnerTests`, `testTheSettingsWindowOpensAtTheSizeItLastHadAlsoAfterARestart`: with the frame mode Dart sent before (`position`), `(620.0, 740.0)` is not equal to `(800.0, 650.0)`. With `full` it was green before the runner's clean-up: the store could already do this.
- `render_check.js`, "settings: … at 620 × 740, with the tabs and the footer": the user's Config file 680 high, Project 727 high, instead of 740
- The clean-up in the runner, the `bool` of following and the move handlers change no behaviour of the app; the tests of a dialog called again were green before and after.

## Auto Run Result

Status: built

**Summary:** The Settings window is now a window like Push. It opens at 620 × 740 the first time and at its last size from then on, also after a restart. Its content never sizes it: pages scroll between the tabs and the footer, and the Config file editor takes the height that is left. The code that let the height follow the tab is gone, in Dart and in the runner. The design system's files describe the new rule.

**Files changed:**
- `app/lib/src/features/window/app_windows.dart`: the Settings window's first size, minimum and remembered frame; `DialogMove` and the move handlers are gone
- `app/lib/src/features/window/remembered_window_controller.dart`, `remembered_dialog_window_controller.dart`: following a display no longer answers whether the window moved
- `app/lib/src/features/window/zanshin_window_root.dart`, `app/lib/src/app/app_module.dart`: the Settings root is not sized to its content any more
- `app/lib/src/features/settings/settings_window.dart`: the content fills the window
- `app/lib/src/features/settings/height_following_window.dart`, `settings_height_follower.dart` and its test: deleted
- `app/macos/Runner/WindowFrameStore.swift`: what only served Settings is gone (`userSized`, `limited:`, the answer of `follow`)
- `app/macos/RunnerTests/RunnerTests.swift`: the Settings window opens at its saved size in a new store; tests of the removed rules are gone
- `app/test/features/settings/settings_window_test.dart`: the window's size over every tab and page, scrolling, footer, editor height
- `app/test/app/app_window_coordinator_test.dart`, `app/test/app/zanshin_app_test.dart`, `app/test/features/window/app_windows_test.dart`, `remembered_window_args_test.dart`, `zanshin_window_root_test.dart`, `app/test/helpers/fake_windows.dart`: the new plan; stand-ins of the removed code are gone
- `app/widgetbook/folders/windows.dart`: comments
- `_bmad-output/implementation-artifacts/design_system/`: `Window.prompt.md`, `Window.d.ts`, `readme.md`, the kit's `dialogs.jsx` and its block in `_ds_bundle.js`
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md`: six checks of the kit's Settings window

**Review:** 30 findings from four lenses (reasons in the Review Triage Log).
- Patched, 4 entries, all low: the test of a dialog closed and opened again while it moves to another display; the render check of the footer's place; a sentence in the design system's changelog; the window key in a test of the window root. They were applied in this session: the implementing subagent could only have been resumed in the background, which this run does not allow.
- Deferred, 2 entries, both medium and both older than this change: a page opens at the scroll position of the one before it; the Config file page has no room for a refused Save in a low window.
- Rejected, low: the first size does not scale with the zoom (REQ-02 fixes it) · a zoom in and out leaves the window wider (rule of every window) · a size limited by a lower display is saved (rule of every window; named by two lenses) · the size test does not count calls with the same size (named by two lenses) · the prototype still has the old rule (out of scope; named by two lenses) · the check in the running app is open (named by two lenses) · a zoom step can grow a low window past the display's bottom edge (rare, as in the other windows) · a zoom change during the window's creation (rare, as in the other windows) · an older test does not check its log line · the window root's factory still takes `sizeToContent` (confirmations need the field).
- Rejected, false: the new runner test repeats another one · REQ-05 is not shown at the last row · REQ-06 holds for one Config file page only · the runner no longer limits a confirmation · the skill and the catalogue changed beyond the ticket.

**Follow-up review:** not recommended. This pass patched 4 entries: high 0, medium 0, low 4.

**Verification:** every command of the Verification section passed after the patches; results, matrix audit and witnesses are under "Verification notes". The full gate did not run (gate rule of this run).

**Residual risks:**
- Open check for Ralph in the running app: resize Settings, close it, quit Zanshin, start it again, open Settings. It must have the chosen size, and switching between General and Project must not change it. The tests show the Dart plan and the runner's store separately.
- On a Mac with a saved Settings frame the first opening takes the last height, not 740.
- At 620 × 420 the Config file editor is only 32 high, and 0 once jj refuses a Save (second deferred entry). REQ-05 does not hold in that state.
- The prototype (`_bmad-output/implementation-artifacts/design/windows.jsx` 96 to 123, `settings.css` 28, `DESIGN-SYSTEM-SYNC.md` 92 and 180) still says the height follows the tab.
