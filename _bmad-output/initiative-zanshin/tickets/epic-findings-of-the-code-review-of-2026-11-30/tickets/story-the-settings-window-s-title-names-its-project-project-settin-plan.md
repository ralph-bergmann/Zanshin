---
title: "The Settings window's title names its project: ‹project› Settings"
type: bugfix
ticket: '87'
created: '2026-12-10'
status: built
baseline_revision: '361947f14ed9ab130abed3ecba753f830181e707'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      The native Settings window title in the Window menu and Mission Control is not checked by any test; the running-app check is Ralph's.
    evidence: |-
      The witnesses read the Flutter DialogWindowController.title; whether the engine's setTitle reaches NSWindow.title is settled only by opening project alpha and its Settings and seeing "alpha" and "alpha Settings" in the Window menu.
    location: >-
      app/lib/src/features/projects/project_window_title.dart
    severity: medium (unverified)
  - summary: >-
      The built design-system bundle still carries the old Settings window title logic and comments.
    evidence: |-
      _ds_bundle.js lines 5054, 11689 and 11724 still say the window title is the tab's or page's name; the bundle already lagged ui_kits/desktop/dialogs.jsx before this change and is rebuilt when the design system is published (Ralph's, after the loop).
    location: >-
      _bmad-output/implementation-artifacts/design_system/_ds_bundle.js
    severity: low
    resolved: >-
      2026-12-10 — fixed (plan-14-87-closing-run, commit 94499657): the 8 drifted blocks of _ds_bundle.js, the
      Settings title among them, recompiled from their sources; all 77 blocks now match.
---

<intent-contract>

## Intent

**Traces:** R20

**Problem:** The Settings window's native title (Window menu, Mission Control, ⌘`) is the project's name on the Project tab — the same as the project window — and the page's name (`General`, `Config file`, `Immutable commits`) elsewhere, so the Window menu cannot tell the Settings window apart.

**Approach:** The window title says whose settings it shows: `‹project› Settings` when a project's settings show (its tab, its Immutable commits page, its config file page — also the config file of a project shown from Projects), else `Settings` (General tab, user config file page). Both strings come from `app_en.arb` (`{project}` placeholder). The content (`_windowTitle` in `settings_window.dart`, through `ProjectWindowTitle`) and the coordinator's opening title (`_openSettings` in `app_window_coordinator.dart`) use the same rule: project = the shown project file's name, else the open project's name while the Project tab shows, else none.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the project window's title, the in-window headings and page titles (the hidden scaffold title follows the window title, as now), what the tabs and pages show, or the titles of Push, Configurations or Projects.

</intent-contract>

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/settings/settings_window_test.dart` (+ `app/test/helpers/settings_rig.dart`: optional window controller the rig wraps the content in with `WindowScope`) -- widget tests that tap the tabs, `settings-immutable-commits`, `settings-config-edit`, `settings-page-back` and read the `DialogWindowController`'s title; switch to `/r/other` -- witnesses, written first
- [x] `app/test/app/app_window_coordinator_test.dart` -- the opening titles become `zanshin Settings` / `broken Settings` / `Settings` -- witnesses for the coordinator
- [x] `app/lib/l10n/app_en.arb` + `flutter gen-l10n` -- `settingsWindowTitle` (`Settings`) and `settingsWindowTitleProject` (`{project} Settings`); drop "window title" from the three old descriptions
- [x] `app/lib/src/features/settings/settings_window.dart` -- `_windowTitle` from the shown project (`scopeProject`); class doc
- [x] `app/lib/src/app/app_window_coordinator.dart` -- `_openSettings` opening title by the same rule
- [x] DS repo files (`design_system/readme.md` Settings bullet, `components/settings/SettingsPage.prompt.md`, `ConfigFilePage.prompt.md`, `immutable-page.card.html`, `remotes-config.card.html`) -- the window-title wording and the cards' hidden `title`

**Acceptance Criteria:**
- WHEN the Settings window shows a project's tab, its Immutable commits page or its config file page, the window's title shall read `‹project› Settings`.
- WHEN the Settings window shows the General tab or the user config file page, the window's title shall read `Settings`.
- WHEN the user switches tabs or the open project changes, the window's title shall name the project now shown.
- The titles shall come from the localized strings, the project's name as a placeholder.

## Implementation Notes

Oneshot: about 100 changed lines across a small, mechanical set of files (two strings, one title rule in two places, tests, DS wording).

- `_windowTitle` became the public `settingsWindowTitle(s, project)` in `settings_window.dart`; the coordinator's `_openSettings` calls it too (one rule, two callers whose project comes from different places: the view model in the window, the session in the coordinator). The project is the shown project file's name, else the open project's while the Project tab shows — the same value as the scope line's (`scopeProject`).
- A config file of a project that need not be open (opened from Projects, shown under General) reads `‹that project› Settings`, matching its scope line ("For broken only"): it is a project's config file, not the user's (criterion 1).
- `SettingsRig` gained `windowController`: the content then sits in a `WindowScope`, as the coordinator's window host puts it, so a test reads the real `DialogWindowController.title`.
- Catalogue: the Settings window opens with `settingsWindowTitle` instead of "General".
- DS repo files: readme Settings bullet and its Pages sentence, `Window.prompt.md`, `SettingsPage.prompt.md`, `ConfigFilePage.prompt.md`, the hidden `title` of the Settings window in `window.card.html`, `immutable-page.card.html`, `remotes-config.card.html` and `ui_kits/desktop/dialogs.jsx`. `_ds_bundle.js` (the built bundle, already older than `dialogs.jsx`) is left for the publish step.
- Not checked visually: the title is the native window title (Window menu, Mission Control); the Flutter layer that Marionette screenshots shows nothing new. The app check stays Ralph's (deferred).
- Review patch: the helper is named `settingsWindowTitleFor` (it shared its name with the l10n getter `settingsWindowTitle`).

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 13 findings — high 0, medium 0, low 7, false 5, maybe-false 1
- findings:
  - `[low]` `[patch]` (blind) DS docs read "Settings" for a project's config file opened from Projects, the app reads "‹project› Settings" — `ConfigFilePage.prompt.md` now says the title names whose file it is, a project's opened from Projects included.
  - `[low]` `[patch]` (blind) Old wording left in `SettingsPage.jsx` comment and the `Window.prompt.md` example (`title="General"`) — both now say/read the new title.
  - `[low]` `[defer]` (blind) `_ds_bundle.js` keeps the old title logic — pre-existing: the built bundle already lagged `dialogs.jsx` before this change and is rebuilt at publishing, which is Ralph's after the loop; recorded in `deferred`.
  - `[low]` `[reject]` (blind) Which project the title names is computed in two places (coordinator, content) — both read the same state and the same session (`vm.projectName` is `session.current?.name`; `projectOpen=false` forces General), and the content corrects the native title after its first frame; folding them needs a new helper signature, more than a direct correction, for a case not met in use.
  - `[low]` `[patch]` (blind) No witness that the title returns to "Settings" after Back from a project file, or after the project closes — added both to the second widget test; it passes.
  - `[low]` `[patch]` (blind) Top-level `settingsWindowTitle` shares its name with the l10n getter — renamed to `settingsWindowTitleFor`.
  - `[low]` `[patch]` (blind) `@settingsTabGeneral` / `@settingsConfigTitle` descriptions leave out the Back label and the Discard sheet fallback — both descriptions now name them.
  - `[false]` `[reject]` (blind) Plan lacks Witnesses and the coordinator expectations were never seen failing — the plan's Verification notes are written at Finalize (below); every rewritten coordinator expectation ran red before the code change (7 failures, the actual values "Immutable commits", "Config file", "General", "zanshin").
  - `[false]` `[reject]` (blind) Catalogue scaffold demo (`windows.dart:380`) and coordinator fixtures (`:765`, `:779`) still use "General" — the demo is a `ZsWindowScaffold` use case, not the Settings window, and the fixtures' titles are arbitrary start values no test asserts.
  - `[false]` `[reject]` (edge-case) No findings (empty list).
  - `[false]` `[reject]` (verification-gap) No gaps found.
  - `[maybe-false]` `[defer]` (intent-alignment) No test reaches the native `NSWindow.title` / Window menu; the engine's `setTitle` is trusted — settled only by the running-app check the ticket names; recorded in `deferred` (medium, unverified).
  - `[false]` `[reject]` (intent-alignment) A rename of the shown project (criterion 3) has no witness — a project's name is final (`project_session.dart:667`, derived from its path); a name change is a project switch, which is witnessed. The R-C reading (a project's file opened from Projects reads `‹project› Settings`) is criterion 1's "the project's config file", the same name the scope line shows.

## Verification

**Commands:**
- `cargo make test-app test/features/settings/settings_window_test.dart test/app/app_window_coordinator_test.dart test/features/projects/project_window_title_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed app/lib app/test` (line length per repo config) -- expected: no change

**Manual checks (if no CLI):**
- The running app: open project `alpha` and its Settings; the Window menu lists `alpha` and `alpha Settings` (Ralph's app check; this run is unattended).

**Verification notes (this run):**
- Witnesses (each written first and seen failing before the code change):
  - `settings_window_test.dart` › "General and the user's config file read Settings; the project's tab and pages read ‹project› Settings" — `expect(window.title, 'Settings', reason: 'the General tab')`: Expected `Settings`, Actual `General`.
  - `settings_window_test.dart` › "the title follows the project shown: another project, or a config file opened from Projects" — `expect(window.title, 'zanshin Settings')`: Expected `zanshin Settings`, Actual `zanshin`.
  - `app_window_coordinator_test.dart` › "openSettings twice: …" — Expected `zanshin Settings`, Actual `Immutable commits`; "the user's Config file page titles the window Settings" — Actual `Config file`; "a target names the user's or the project's Config file page" — Expected `zanshin Settings`, Actual `Config file`; "a project's config file opens by itself, with another / no project open" — Expected `broken Settings`, Actual `Config file`; "no project open: ⌘, …" — Expected `Settings`, Actual `General`; "a target switches: …" — Expected `zanshin Settings`, Actual `zanshin` (7 failures).
  - The review's added lines (Back to General, project closed → `Settings`) pass against the change; they guard the reset and were not run against the old code (the old code had no `‹project› Settings` to reset from).
- Checks run:
  - `cargo make test-app test/features/settings/settings_window_test.dart test/app/app_window_coordinator_test.dart test/features/projects/project_window_title_test.dart test/l10n` — all 113 passed (after the review patches).
  - `cargo make test-app test/l10n test/features/settings test/app test/features/projects test/architecture` — all 744 passed (before the review patches, which touch only names, descriptions and two test lines).
  - `cargo make test-app test/widgetbook` — all 649 passed.
  - `cargo make --allow-private test-dart-analyze` — 0 findings (after the patches).
  - `dart format --set-exit-if-changed` on the touched Dart folders — 0 changed.
  - `flutter gen-l10n` in `app/` — regenerated `app_localizations*.dart`, committed.
  - No Rust touched: no cargo test, clippy or fmt run. Full gate not run (gate rule).

## Auto Run Result

Status: built

**Summary:** The Settings window's native title (Window menu, Mission Control) now says whose settings it shows: `‹project› Settings` on a project's tab, its Immutable commits page and its config file page (also a project's file opened from Projects), `Settings` on General and the user config file page. One helper, `settingsWindowTitleFor`, builds it from two new localized strings; the window content and the coordinator's opening title both use it. In-window headings, tab labels and page titles are unchanged.

**Files changed:**
- `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart`) — `settingsWindowTitle`, `settingsWindowTitleProject` (`{project}` placeholder); three descriptions no longer claim the window title.
- `app/lib/src/features/settings/settings_window.dart` — `settingsWindowTitleFor` replaces `_windowTitle`, fed with the scope line's project.
- `app/lib/src/app/app_window_coordinator.dart` — the opening title by the same rule.
- `app/widgetbook/folders/windows.dart` — the catalogue's Settings window opens titled `Settings`.
- `app/test/helpers/settings_rig.dart` — optional `windowController`, wrapped in a `WindowScope`.
- `app/test/features/settings/settings_window_test.dart` — two witness widget tests reading the window controller's title.
- `app/test/app/app_window_coordinator_test.dart` — opening titles updated (witnesses).
- DS repo files (`readme.md`, `Window.prompt.md`, `window.card.html`, `SettingsPage.prompt.md`, `SettingsPage.jsx`, `ConfigFilePage.prompt.md`, `immutable-page.card.html`, `remotes-config.card.html`, `ui_kits/desktop/dialogs.jsx`) — the new title rule; publishing stays Ralph's.

**Review:** 13 findings. Patches applied: 5 (all low: DS wording ×2, two extra test assertions, helper rename, two ARB descriptions). Deferred: 2 (the native Window menu check, unverified; the stale `_ds_bundle.js`). Rejected: 1 low (the project choice computed in two places — same state and session on both sides, corrected after the first frame) and 5 false (plan witnesses, stand-in start titles, two empty lens reports, project rename).

**Follow-up review recommendation:** false — patched 0 high, 0 medium, 5 low.

**Verification:** see "Verification notes (this run)" above.

**Residual risks:** the native title in the Window menu is shown only through the Flutter `DialogWindowController`; Ralph's app check (open `alpha` and its Settings; the Window menu lists `alpha` and `alpha Settings`) settles it.
