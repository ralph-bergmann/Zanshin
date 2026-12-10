---
title: 'Story 14.77 closing run: both deferred confirmation-window findings checked and rejected'
type: chore
ticket: ''
created: '2026-12-10'
status: built
baseline_revision: '77abf6c501387702f1fed52df509f8ebf7dcccd6'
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
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.77 deferred two unverified findings about the confirmation windows. Item 1: a confirmation body that reads an inherited widget its owner window provides (between the owner's root and the `ZsSheet`) would lose it in the confirmation window. Item 2: a confirmation window that goes away without `NSWindow.willCloseNotification` would stay the newest modal window in `WindowFrameStore`, and the modal monitor would then drop every click in the app.

**Approach:** Verify each item against the current code and the Flutter engine the app runs on. Fix an item only if it holds; otherwise reject it with the evidence. Change Story 14.77's code only as far as an item needs.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change Story 14.77's code beyond what an item needs; add guards for a path the code and the engine show does not exist.

</intent-contract>

## Implementation Notes

Oneshot: the investigation at planning showed that neither item holds, so both are rejected and the run changes no code. What remains is this plan and its verdicts.

**Item 1 — inherited widgets of the owner window.** The confirmation window's panel is built under `SheetWindows.root`, which `ZanshinWindowRoot._sheetWindows` sets to a full `ZanshinWindowRoot` over the same view-model factory, tracker, icon registry and windows (`app/lib/src/features/window/zanshin_window_root.dart`). That root provides the `MaterialApp` (localizations, theme, `DefaultTextStyle`, `MediaQuery` with the zoom), `ZsRoot` (`ZsColors`, `ZsMetrics`, `ZsMotion`, `ZsAppearance`, `ZsElevation`), `CodeStyleScope`, `IconRegistryScope` and the `ZsSheetWindowScope`. `ZsConfirmDialog` (`packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart`) builds the `ZsSheet` child itself — its title, `DefaultTextStyle.merge`, the command well, the footer and `ZsDefaultButtonScope` all sit inside that child — so the only caller-supplied part is `body`. `ZsConfirmDialog` is the only code under `app/lib` and `packages/*/lib` that builds a `ZsSheet` (`rg "ZsSheet\("`), so the eight `ZsConfirmDialog` sites (`rg "ZsConfirmDialog\("`, the widgetbook's two left out as not app runtime) are every confirmation. What their bodies read:

- `app/lib/src/features/sync/leave_sheet.dart` (ask/wait and failure): `context.l10n`, `ZsColors`, `ZsProgressBar` (tokens). Already rendered through `SheetWindows` with the real root in `app/test/features/window/sheet_windows_test.dart`.
- `app/lib/src/features/bookmarks/ref_delete_sheet.dart`: `context.l10n`, `ZsColors`, `ZsMetrics`, `ZsAppearance.inactive` (the confirmation window's own, which is right), `ZsHoverPressBuilder`, and `ZsRadio` under a `RadioGroup` the body itself builds.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` and `app/lib/src/features/settings/settings_window.dart` (Configurations discard, Settings discard): a plain `Text` of a string resolved in the owner's build.
- `settings_window.dart` (Remove remote): `Text.rich` with a mono style the owner's build resolved from its `ZsColors.text`; each window root builds its own `ZanshinAppViewModel` over the one settings store, so both resolve the same theme; `text` depends only on paper or night, and the inactive cascade changes only the accent tokens (`ZsColors._withInactive`), so `text` is the same value in both windows.
- `app/lib/src/features/projects/projects_window.dart` (offer, question): `Text.rich` of spans built in the owner with `ZsType.id`, no colour.

What the content-sized confirmation root lacks: a `Navigator` (no `home`; `Overlay.wrap` in its place) and the owner window's own `Shortcuts`, `Actions` and focus scopes. No body uses `Navigator`, `ModalRoute` or `PopScope`, and none reads the owner's shortcuts; the owner's keys not reaching the confirmation is what a modal window is for.

No body reads an inherited widget that only its owner window provides, so item 1 does not hold: rejected. No window test per confirmation: each would need its own host window rig (Settings, Projects, Configurations, the Bookmarks flow) only to guard a body change nobody plans, and Story 14.77's review already rejected per-confirmation window tests on the same grounds.

**Item 2 — a confirmation window that goes without will-close.** The confirmation window is a parentless dialog window (`DialogWindowControllerMacOS`, `app/lib/src/features/window/app_windows.dart`), so AppKit never takes it away with its owner. It goes only through the engine, at the Flutter checkout the app builds with (`~/development/sdks/flutter`, no local changes under `engine/src/flutter/shell/platform/darwin/macos`):

- `destroy()` from Dart (`AppWindows.close`, run by `_SheetWindow.close` when the sheet closes, goes or its owner's tree goes) → `InternalFlutter_Window_Destroy` → `-[FlutterWindowController destroyWindow:]`, which calls `[owner.window close]` (`FlutterWindowController.mm` `destroyWindow:`). `NSWindow.close` posts `willCloseNotification` to the default centre whether or not the window has a delegate (the engine sets `delegate = nil` just before).
- Its owner closing: the owner is not its AppKit parent; the owner's widget tree disposes the `ZsSheet`, whose controller closes the window after the frame — the same `destroy()` path.
- Engine shutdown: `closeAllWindows` calls `[owner.window close]` on every window.
- Quit: the process ends, and the local event monitor with it.
- A close request (⌘W): the close handler `SheetWindows.open` sets asks the sheet; once it answers, the window goes through `destroy()` — the same path.

`WindowFrameStore`'s will-close observer runs `forget`, which drops the modal entry and removes the monitor once none is left; the XCTests `testWhileAConfirmationIsOpenTheModalMonitorIsInstalledForTheMouseScrollingAndGestures` and `testAMouseDownOnAnotherWindowWhileAConfirmationIsOpenIsDroppedAndBringsTheConfirmationBack` (`app/macos/RunnerTests/RunnerTests.swift`) close the window with `close()` and read the monitor gone and the next click passing. A script run against AppKit (verification notes) showed `close` posts will-close with the delegate cleared, as `destroyWindow:` leaves it, also for a window never shown — the `_SheetWindow.created` case, where the sheet closed before its window existed and `restore` has already added the modal entry.

A window that becomes invisible without closing: nothing in the app or the engine orders a confirmation window out or hides it on its own; Dart never minimises it (`setMinimized` runs only on the project window and `AppWindows.raise`'s `WindowController`), and the Window menu's Minimize (`performMiniaturize:`) does nothing to a window without the miniaturizable mask, which the engine's dialog window lacks (checked in the same script). An app hide hides every window, so no click reaches any. Item 2 does not hold: rejected. A visibility check in `admit` would guard a path that does not exist.

## Verification

**Commands:** none — the run changes no code, so no test, analyze or format step applies.

**Verification notes (checks run):**
- Read the eight `ZsConfirmDialog` call sites and their body widgets, `ZsConfirmDialog`, `ZsSheet`, `SheetWindows` and `ZanshinWindowRoot` at the baseline revision (item 1).
- Read `FlutterWindowController.mm` (`createDialogWindow:`, `destroyWindow:`, `closeAllWindows`) and `_window_macos.dart` (`destroy`) in the Flutter checkout; `git status` on its macOS embedder folder showed no local changes (item 2).
- Read `WindowFrameStore` (`restore`, `observe`, `forget`, `admit`) and the two runner XCTests that close a confirmation window and read the monitor (item 2).
- `swift willclose_check.swift`, a scratch script (not in the repo) on an `NSWindow` with the engine dialog's mask (`.titled, .closable`, not released when closed), delegate cleared before `close` as `destroyWindow:` does — output: `never shown: willClose posted = true`, `shown: willClose posted = true`, `performMiniaturize on a dialog without the miniaturizable mask: isMiniaturized = false` (item 2, added at review).
- `rg` for `setMinimized`, `orderOut` and `setIsVisible` in `app/lib`, `packages` and `app/macos/Runner`: no call reaches a confirmation window (item 2, added at review).

**Witnesses:** none — this run changes no behaviour (both items rejected, no code changed).

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 11 findings — high 0, medium 0, low 2, false 8, maybe-false 1
- findings:
  - `[false]` `[reject]` (edge 1) the plan says the owner and the confirmation share one view model, but each root builds its own `ZanshinAppViewModel` — a claim in the plan, no defect in code (the reviewer confirms the verdict holds); the sentence was corrected anyway: both view models read one settings store, and `text` depends only on paper or night.
  - `[false]` `[reject]` (intent-alignment) item 1 is settled by reading rather than by the tests its evidence names, and item 2 by the engine source rather than a CGWindowList run — the run's instruction is "verify it against the current code first … reject it with the reason if it is false or not worth the added complexity"; both items were checked at the code and engine and do not hold, item 2's AppKit link now also by a runtime script. The plan's "six" sites beside the leave sheet against the item's "seven" is a count of `ZsConfirmDialog` sites (eight, two in the leave sheet), now stated. The missing `## Auto Run Result` was this step's work still to do.
  - `[false]` `[reject]` (blind 1) the plan leaves out the window destroyed before it is shown — the script showed `close` posts will-close for a never-shown window with the delegate cleared; the plan now says so.
  - `[maybe-false]` `[reject]` (blind 2) the cited XCTests do not run `destroyWindow:`'s dispose, `delegate = nil`, `close` — settled: the script ran `delegate = nil` then `close` and saw will-close; `dispose` touches only the Flutter view, not the notification. If it were true it would still not matter while `close` posts (it does).
  - `[false]` `[reject]` (blind 3) a minimised, hidden or ordered-out window goes without will-close — nothing in the app or the engine orders a confirmation window out; Dart minimises only the project window; `performMiniaturize:` leaves a dialog without the miniaturizable mask as it is (script); an app hide hides every window. Added to the plan.
  - `[low]` `[reject]` (blind 4) a failed `restore` leaves a hidden native window behind — not the modal list (`handleRestore` answers `bad-args` before any modal entry, as the reviewer notes), only on malformed arguments (a programming error), and Story 14.77's review already rejected the same `catchError` case; outside both items.
  - `[false]` `[reject]` (blind 5) the plan does not name what the confirmation root lacks (`Navigator`, the owner's `Shortcuts`/`Actions`) — no body uses `Navigator`, `ModalRoute`, `PopScope` or the owner's shortcuts; added to the plan.
  - `[false]` `[reject]` (blind 6) the plan does not say why the eight sites are complete — `ZsConfirmDialog` is the only `ZsSheet` builder in lib code; the search and the widgetbook's exclusion are now stated.
  - `[false]` `[reject]` (blind 7) the Story 14.77 ticket still lists both items as deferred — closing the deferrals is the story loop's step, not this run's (as in the 14.73 closing run).
  - `[false]` `[reject]` (blind 8) `lenses_ran` and `review` are set while no triage log exists — this step writes them before the lenses run and the log after; the log is this entry.
  - `[low]` `[reject]` (blind 9) "false", "rejected" and "settled" name one outcome, and the title is unclear — wording of the plan, no code; reworded to "does not hold: rejected" and a plain title.
- verification-gap: no gaps; it spot-checked the two XCTests the item 2 rejection cites.
- edge-case-hunter: beyond its one finding, it confirmed the engine claims, the restore-before-destroy order, `ZsSheet` dispose closing the window, the eight sites and the XCTests.

## Auto Run Result

Status: built

**Items:**
1. Rejected. No confirmation body reads an inherited widget that only its owner window provides. The confirmation window's root is a full `ZanshinWindowRoot` (localizations, theme, `ZsRoot` tokens, code style, icons), `ZsConfirmDialog` builds everything around the body itself, and the eight bodies read only strings, `ZsColors`/`ZsMetrics`/`ZsAppearance`/`ZsMotion` and widgets they build themselves (the ref-delete `RadioGroup`); none uses the `Navigator` or the owner's shortcuts the confirmation root lacks. Six more host-window rigs to guard a body change nobody plans are not worth it.
2. Rejected. Every way a confirmation window goes posts `willCloseNotification`: Dart's `destroy()` (also when the owner's tree disposes the sheet, and after a close request) reaches the engine's `destroyWindow:`, which calls `[window close]`; engine shutdown calls `close` on every window; quit ends the process and its monitor. A script showed `close` posts will-close with the delegate cleared, also for a never-shown window. No path hides or minimises a confirmation window without closing it. `forget` then drops the modal entry and the monitor (existing XCTests). A visibility check in `admit` would guard a path that does not exist.

**Files changed:**
- `_bmad-output/initiative-zanshin/plan-14-77-closing-run.md` -- this plan; no code changed.

**Review:** 11 findings, none patched in code (the run has none). Plan wording corrected for six (the view-model claim, the never-shown window, minimised/hidden windows, what the root lacks, why the eight sites are complete, the outcome wording). Rejected all, with reasons in the Review Triage Log: the readings were checked and settled by the code, the engine and a runtime script; the failed-restore leftover is outside both items and a programming-error path; ticket bookkeeping is the story loop's step.

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 0.

**Verification:** source reads (eight bodies, the window root, the engine's `FlutterWindowController.mm`, `WindowFrameStore`, two XCTests), one AppKit script (will-close posted for shown and never-shown windows with the delegate cleared; no miniaturize without the mask) and a search for hide/minimise calls. No test, analyze or format step applies: no code changed. Full gate not run (gate rule).

**Residual risks:** none from this run. A future confirmation body that reads a widget only its owner provides would fail only in the window; no test guards that.
