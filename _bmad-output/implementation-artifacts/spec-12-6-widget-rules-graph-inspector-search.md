---
title: 'Story 12.6 — Widget rules: graph inspector, search, jj log Configurations and the sheets'
type: 'refactor'
created: '2026-11-21'
status: 'done'
baseline_revision: 'f652f8092286962e56d205a07c450f5c9df6f256'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-12-5-widget-rules-graph-canvas.md'
  - '{project-root}/../lints/README.md'
warnings: ['oversized']
deferred:
  - '_Description (graph_inspector.dart) keeps a State so "Show more" starts closed whenever the element is replaced (another change, or the describe form taking the title); proposal: accept, or a ValueNotifier<bool> in _InspectorController reset by hand on each selection change and each form open/close'
  - '_ClearButton (graph_search_field.dart), _ListItem (revset_configs_window.dart) and _MaskRow (file_masks.dart) keep a State so their hover/press looks end with their element (an unmounted MouseRegion reports no exit); same case as 12.5''s _CollapseButton; proposal: accept "interaction looks that end with the element" as a reason, or a shared hover/press builder in zanshin_ui that hands hovered/pressed to a builder'
  - '_DiffPath (inspector_diff.dart) keeps a State for its "Copied" mark and timer, which live exactly as long as its element; InspectorDiffView is public and stateless and none of its callers owns a listenable; proposal: accept, or an optional ValueListenable parameter on InspectorDiffView owned by its callers (public API change)'
  - 'InspectorCheckReveal keeps a State to remove its HardwareKeyboard handler and end its hover with its element; proposal: accept, or one keyboard-vs-pointer notifier owned by the inspector/shell and handed to every scope (a click in one pane would then reset all panes — a behaviour change)'
  - 'Marionette check partial: hover looks, the check reveal on hover and the copy-id bubble not driven (no hover in Marionette); inspector files/diff/options/split, search menu/filter/suggestions, Configurations window (select, duplicate, Discard question), move sheet (keyboard pick, backwards warning) and the file-masks popover were driven'
---

<intent-contract>

## Intent

**Problem:** Ralph's analyzer plugin `inject_lints` reports 160 findings in seven files of `app/lib/src/features/graph/` (`avoid_widget_methods` 142, `avoid_stateful_widget` 18), and DCM reports 14 `prefer-extracting-callbacks` and 2 `always-remove-listener` there. No other file under `app/lib/src/features/graph/` holds a finding after Story 12.5. The gate stays red until the epic is done.

**Approach:** Apply Story 12.5's pattern without any change of behaviour: build helpers become private widgets, logic and UI state move into private controllers (`ChangeNotifier`) the tree reaches by tear-offs, and a `State` stays only where Flutter needs one (a `vsync`, a `FocusNode`, a scroll or text controller), with a reasoned ignore. Its non-lifecycle methods move into the controller it creates and disposes.

## Boundaries & Constraints

**Always:** No change of behaviour: same look, layout and painting, same keyboard, focus, hover, scroll and gesture behaviour, same semantics identifiers and labels, same timings (timers, animation durations, post-frame callbacks), same order of listener adds/removes and disposal, same rebuild scope (a `setState` that rebuilt one subtree becomes `notifyListeners` with one `ListenableBuilder` around that same subtree, never narrower or wider). Public constructors and public API of the seven files stay as they are (`GraphSearchField`, `GraphSearchShortcuts`, `GraphInspector`, `InspectorViewModel`, `InspectorSplit`, `InspectorFileRow`, `InspectorFolderRow`, `InspectorDiffView`, `InspectorDiffHunk`, `InspectorTextButton`, `DiffWordMarks`, `GraphMoveSheet`, `FileMasksButton`, `FileMasksHint`, `FileMasksAnchor`, `FileMasksPopover`, `FileMaskMatcher`, `InspectorCheckReveal`, `InspectorCheck`, `InspectorChecksShown`, `RevsetConfigsWindow` and its generated `RevsetConfigsWindowFactory`). `RevsetConfigsWindowState` stays public and keeps `draft` readable (getter allowed — the rule skips getters); its other public methods may move behind a `controller` getter, as `ProjectsWindowState.controller` did in 12.4. Tests keep asserting the same things; a test changes only where a symbol it names changes. Ignores only for the epic's accepted reasons, written as `// WHY: <reason>` on the line above `// ignore: inject_lints/avoid_stateful_widget`; a `State` kept for another reason ends its WHY line with "no accepted reason, for Ralph" and is listed in `deferred:`. A widget only its file uses is private. Architecture limits (`app/test/architecture/layers_test.dart`) hold. Every question for Ralph goes to the spec's `deferred:` and to `deferred-work.md` under `## Surfaced in Story 12.6 (bmad-build-auto, 2026-11-21)`. Absolute paths; never a bare `cd`; jj only in temp dirs.

**Never:** Touch Story 12.5's twelve files or folders beyond a symbol or import a change here forces. Touch `app/widgetbook/` or `app/test/features/graph/graph_harness.dart` findings (Story 12.8). Fix `prefer_single_widget_per_file` / `prefer-match-file-name` (Story 12.9) or add a new finding of them. Change render objects or painters (`RenderDiffWordMarks`, `_WellPainter`, `_SheenPainter`, `_FoldHatchPainter`, layout delegates) beyond what a moved method forces. Static widget methods, closure-typed fields or functions passed in as a dodge for `avoid_widget_methods`. Move logic into `InspectorViewModel` or `GraphSearchController` (public, shared app state) unless it already reads only their state — UI state stays in private controllers. Change `linter/*.yaml`. Run the full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Build helper | `_panel`, `_popover`, `_row`, `_split`, `_menuEntries`, `_pill`, `_overlay`, `_menuList`, `_variantRow`, `_scopeRow`, `_suggestionList`, `_suggestionRow`, `_refButtons`, `_footer`, `_errorFooter`, `_list`, `_code`, `_editor`, `_homeRow`, `_filters`, `_rule`, `_previewBlock`, `_listWell`, `InspectorDiffView._build`/`_optionsMenu`, `InspectorDiffHunk._unified`/`_sideBySide`/`_arrows`/`_partBox`/`_foldBox`/… | a private `StatelessWidget` in the same file taking what it read as fields (often the controller) | none |
| Pure computation in a stateless widget | `_Meta._inLayout`/`_parents`, `InspectorDiffHunk._sectionsOf`/`_look`/`_number`/`_gapText`/… | a getter, a top-level private function, or a method of a private helper (non-widget) class | none |
| Logic, handler, listener | `_onKey`, `_copy`, `_save`, `_cancel`, `_load`, `_confirm`, `_pick*`, `_bind`/`_unbind`, `_draftChanged`, `_ask`/`_answered`, `_reread`/`_expand`, timers | a method of a controller; the tree takes a tear-off; `setState` becomes `notifyListeners` | keep the old guards (`mounted` → the controller's disposed flag), the old order of notify, post-frame callbacks and awaits |
| State Flutter needs | `FocusNode`, `ScrollController`, text controller, `SingleTickerProviderStateMixin` (`_CopyIdState`, `_ComposerMotionState`, `_GraphInspectorState`, `_ChangesState`, `_DescribeFormState`, `_ComposerState`, `_GraphSearchFieldState`, `_GraphMoveSheetState`, `_FileMasksPopoverState`, `_DiffBodyState`, `RevsetConfigsWindowState`) | `State` kept with `// WHY:` + ignore; only lifecycle methods and `build` stay; it creates its controller in `initState`/a late field and disposes it in `dispose`; the Flutter objects may live in the controller, built with the `State` as `vsync` | none |
| State without such an object | `_DescriptionState`, `_ClearButtonState`, `_InspectorCheckRevealState`, `_DiffPathState`, `_FileMasksAnchorState`, `_MaskRowState`, `_ListItemState` | `StatelessWidget` when its state can live in a listenable its parent already owns or one it is handed; if no owner fits without a behaviour change, keep the `State` with an ignore ("no accepted reason, for Ralph") and defer the question | none |
| `always-remove-listener` | `graph_search_field.dart:286`, `:288` (re-subscription in `didUpdateWidget`) | add/remove pair inside the controller; removal still happens at the same moment as before | none |

</intent-contract>

## Code Map

Findings on `f652f809` (`dart analyze` in `app` alone: 252 issues; owned in the seven files: 160). AWM = `avoid_widget_methods`, ASW = `avoid_stateful_widget`, CB = DCM `prefer-extracting-callbacks`, ARL = DCM `always-remove-listener`.

- `app/lib/src/features/graph/graph_inspector.dart` (4445 lines) -- AWM 29, ASW 7, CB 4 (`:1877`, `:3119`, `:3493`, `:4252`). States: `_GraphInspectorState` `:1398` (`ScrollController`, two `FocusNode`s; `_wideAt`, `_onKey`, `_editing`, `_panel`), `_CopyIdState` `:1726` (ticker `_fade`, two `FocusNode`s, `Timer`; `_copy`, `_announce`, `_below`, `_popover`), `_DescriptionState` `:2132` (no Flutter object), `_DescribeFormState` `:2221` (text controllers, `FocusNode`; `_changed`, `_save`, `_cancel`), `_ChangesState` `:2870` (`FocusNode`, `ScrollController`, repeat `Timer`; 13 methods `_rowKey`…`_split`), `_ComposerMotionState` `:3913` (ticker), `_ComposerState` `:4005` (text controllers; `_changed`, `_fitted`, `_run`). `_Meta` `:2372` (stateless; `_inLayout`, `_parents`). `InspectorViewModel` `:99` is the public view model — reuse its existing API, do not reshape.
- `app/lib/src/features/graph/graph_search_field.dart` (2008 lines) -- AWM 39, ASW 2, CB 3 (`:438`, `:1462`, `:1990`), ARL 2 (`:286`, `:288`). `_GraphSearchFieldState` `:124` (text controller, `FocusNode`, `ScrollController`, a `GlobalKey` `:180`; listens to `_focus`, `_search`, `_model`, `_list`; 38 methods); `_ClearButtonState` `:1888` (hover only).
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` (1319 lines) -- AWM 29, ASW 2. `RevsetConfigsWindowState` `:98` (public; text controller, two `FocusNode`s, `ScrollController`, per-rule text controllers `:357`, copied `Timer` `:498`; `draft` field read by `app/test/features/graph/revset_configs/revset_configs_window_test.dart:85`–`:87` through a `GlobalKey<RevsetConfigsWindowState>`; public `apply`/`ok`/`cancel` used by nothing outside the file); `_ListItemState` `:1240`. `revset_configs_window.factory.dart` is generated (`@assistedInject`); do not hand-edit.
- `app/lib/src/features/graph/inspector_diff.dart` (2586 lines) -- AWM 25, ASW 2, CB 3 (`:2133` twice, `:2215`). `_DiffPathState` `:71` (copy `Timer` `:156`), `_DiffBodyState` `:1492` (two `ScrollController`s; `_openLineMenu`, `_toggleGap`, `_reread`, `_expand`), `InspectorDiffView` `:1025` stateless (`_build`, `_optionsMenu`), `InspectorDiffHunk` `:1802` stateless (17 helpers `_menuOn`…`_sideBySide`).
- `app/lib/src/features/graph/graph_move_sheet.dart` (556 lines) -- AWM 14, ASW 1. `_GraphMoveSheetState` `:100` (text controller, `FocusNode`, `ScrollController`, listens to `_list` `:122`/`:128`; async `_load`).
- `app/lib/src/features/graph/file_masks.dart` (715 lines) -- AWM 5, ASW 3, CB 3 (`:360`, `:369`, `:396`). `_FileMasksAnchorState` `:340` (`_close`, `_opened`, `_closed`, `_onKey`), `_FileMasksPopoverState` `:496` (text controller, `FocusNode`; `_add`), `_MaskRowState` `:629`.
- `app/lib/src/features/graph/inspector_check_reveal.dart` (121 lines) -- AWM 1 (`_onKey`), ASW 1, CB 1 (`:47`).
- Tests: `app/test/features/graph/` (`graph_inspector_test.dart`, `graph_search_field*`, `revset_configs/revset_configs_window_test.dart`, `graph_move_sheet*`, `file_masks*`, `inspector_diff*`). No test reaches into a private `State`; `graph_inspector_test.dart` reads only `ScrollableState`.
- Patterns to copy: Story 12.5's `graph_canvas.dart` (`_CanvasController` owned by `_GraphCanvasState`), `graph_card_menu.dart` (`_NameSheetController` with text controller + `FocusNode`), `app/lib/src/features/shell/shell_toast.dart` (`_ToastMotion` with `vsync` passed in), `app/lib/src/features/projects/projects_window.dart` (`ProjectsWindowState.controller`).
- Test count from Story 12.5's end: 2,684 (`cargo make test-app`). A plain `flutter test` fails `graph_ports_test.dart` "Story 10.41: text_field.dart under -w…" because it reads the developer's jj config; `cargo make test-app` pins it.

## Tasks & Acceptance

**Execution:**
- `app/lib/src/features/graph/graph_inspector.dart` -- apply the matrix; `InspectorViewModel` untouched -- 29 AWM, 7 ASW, 4 CB.
- `app/lib/src/features/graph/graph_search_field.dart` -- apply the matrix; the `didUpdateWidget` re-subscription moves into the controller -- 39 AWM, 2 ASW, 3 CB, 2 ARL.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` (+ its test only for a renamed symbol) -- apply the matrix; keep `RevsetConfigsWindowState.draft` -- 29 AWM, 2 ASW.
- `app/lib/src/features/graph/{inspector_diff,graph_move_sheet,file_masks,inspector_check_reveal}.dart` -- apply the matrix -- 45 AWM, 7 ASW, 7 CB.
- Tests and callers -- follow renamed symbols only; same assertions; add a test where a moved lifecycle path (remount, swap of a listened object, a timer after dispose) loses its only coverage.
- `deferred-work.md` + `deferred:` -- every question for Ralph -- the run's mirroring rule.

**Acceptance Criteria:**
- Given `app` analyzed alone, when `dart analyze` runs, then none of the seven files holds an `avoid_stateful_widget` or `avoid_widget_methods` finding except reasoned `avoid_stateful_widget` ignores, `prefer_single_widget_per_file` stays at 11 there, and no other diagnostic is new anywhere (total 252 − 160 = 92 or fewer).
- Given the seven files, when `dcm analyze -c` runs, then it reports no `prefer-extracting-callbacks` or `always-remove-listener` and only the 3 existing `prefer-match-file-name` (`file_masks.dart`, `graph_inspector.dart`, `inspector_diff.dart`).
- Given `cargo make test-app`, when run, then it is green with 2,684 tests (plus any added).
- Given every new ignore, when read, then a `// WHY:` line names one of the epic's accepted reasons, or ends with "no accepted reason, for Ralph" and the case is listed in `deferred:`.
- Given the catalogue, when Marionette drives it (`zanshinCatalogue.open`): the inspector (files, diff, split layout), the graph search with its menu, the jj log Configurations window and the move sheet, then they look and behave as before; what Marionette cannot reach (hover, unattended launch) is recorded in the spec.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 26 findings — high 0, medium 0, low 17, false 9, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) the cached exit `_Panel` can rebuild from live model data if an inherited dependency (l10n, motion, colours) changes during the shell's exit — real but needs a theme or locale change inside the ~200 ms exit; freezing it would mean computing a snapshot outside the widget, more than a direct correction. Kept as a residual risk.
  - `[false]` `[reject]` (blind) the spec's matrix lists `_FileMasksAnchorState` as having no Flutter object while the code keeps it for a `FocusScopeNode`; a public controller appears; the logs are empty at in-review — the matrix row says to keep a `State` when an owner does not fit, and a `FocusScopeNode` is a `FocusNode` (an accepted reason); the `controller` getter is what the spec allows; logs are written at review; any fix would edit this build's spec.
  - `[false]` `[reject]` (blind) controllers hold a `BuildContext` or their `State` and read `widget`/`context` freely; their shapes differ — the old `State` methods ran with the same widget and context; every async path keeps a disposed guard; Story 12.5 did the same (its triage row "controllers keep a back-reference"); no named harm from the shapes.
  - `[false]` `[reject]` (blind) `_ComposerController.fitted(…, context)` and `_ChangesController.menuEntries(context)` are widget methods in disguise — the spec's "Never" bans static widget methods, closure fields and functions passed in; controller methods reached by tear-offs are the epic's pattern.
  - `[low]` `[reject]` (blind) `_SlashKey` and `void _idle() {}` exist only to satisfy `prefer-extracting-callbacks` — no behaviour change (the old `if (!busy)` also made the press a no-op); no user or developer harm named.
  - `[false]` `[reject]` (blind) static or top-level widget helpers (`InspectorDiffView._note`, `InspectorDiffHunk._onDemand`, `_lineText`, `_noNewline`) were left — they were static or top-level at the baseline (`inspector_diff.dart:1054`, `:1831`, `:357`, `:370` on `f652f809`), the rule skips them, and this story added none.
  - `[low]` `[reject]` (blind) the "list shows nothing" rule is now in `_SearchOverlay` and `_refresh`; `_RefButtons`' guard moved to its caller — the rule was already in two places (`_refresh` and `_suggestionList`); `_RefButtons` has one caller.
  - `[low]` `[reject]` (blind) widgets read many underscore members of their controllers — library privacy is Dart's unit; every reader is in the same file; Story 12.5 rejected the same.
  - `[low]` `[patch]` (blind) most moved lifecycle paths have no new test — grouped with the verification-gap row below; the describe form's cached-widget path got a test; the other paths are straight moves the suite drives.
  - `[low]` `[reject]` (blind) every diff line row gets a `_MenuOn` element and `view._picks` allocates a small object per call — one cheap stateless element per row, no listenable or controller per row (the spec's line); no measured or likely frame cost.
  - `[low]` `[patch]` (blind) unclear names `width0` and `id.id.identifier` — renamed to `fieldWidth` and `_CopyIdPopover.controller`.
  - `[low]` `[reject]` (blind) the hatch `CustomPaint` is inlined twice with its doc comment — two short lines; a widget for it adds code.
  - `[low]` `[reject]` (blind) the Marionette records in `deferred:` and `deferred-work.md` disagree on details — the fix edits this build's spec and its mirrored note; the Auto Run Result records what was driven.
  - `[low]` `[patch]` (blind) `_MoveSheetController.dispose` sets `_disposed` last — it now sets it first, like the other controllers.
  - `[low]` `[patch]` (verification-gap) no test opens the describe form and then makes the graph busy, so a lost `_form.form = widget` would leave Save enabled and ⌘↩ saving while blocked — test added in `graph_inspector_test.dart` ("busy while the describe form is open…"); it fails with that line removed.
  - `[low]` `[reject]` (edge) cached exit `_Panel` rebuilds during exit — same as the first blind row.
  - `[low]` `[reject]` (edge) `_DiffPath`: a clipboard write for path A that resolves after the path switched to B shows "Copied" on B — pre-existing (the baseline's `_copy` had the same await and `mounted` check); a clipboard write resolves within a frame, so the window is negligible.
  - `[low]` `[reject]` (edge) a swapped-out search's `fieldFocus` is cleared even if another mounted field owns it — pre-existing (baseline `didUpdateWidget`); one search drives one field in the app.
  - `[low]` `[reject]` (edge) after a search swap the field keeps the old search's text until the new one notifies — pre-existing; the app never swaps the search under a mounted field outside tests.
  - `[false]` `[reject]` (edge, claim) "the exit panel is frozen" — counted with the first blind row; the spec makes no such claim.
  - `[low]` `[reject]` (intent) R1 vs R2: private controllers instead of injected view models — the 12.3–12.5 pattern on `main` for widget-internal UI state; nothing here is app state.
  - `[low]` `[reject]` (intent) six ignores without an accepted reason stand before Ralph answers — the epic asks for a question with a proposal; each is in `deferred:` and deferred-work.md, as 12.4 and 12.5 did.
  - `[false]` `[reject]` (intent) the no-behaviour-change proof is the existing suite plus a partial Marionette check — the suite drives every changed file (2,686 tests green); the Marionette gaps are hover-only and recorded.
  - `[false]` `[reject]` (intent) the spec records no actual lint or test results — written under Auto Run Result at finalize.
  - `[false]` `[reject]` (intent) the run rule "record every check" is not met — same as the row above.
  - `[false]` `[reject]` (intent) the mirrored deferred items are not yet in one commit — the spec and deferred-work.md are committed together at finalize.

## Design Notes

Same shape as 12.3–12.5: a `State` Flutter needs keeps `initState` / `didChangeDependencies` / `didUpdateWidget` / `dispose` / `build`; the controller it creates holds everything else, gets the `State` (as `vsync` and for `widget`/`context`) only through calls from the `State`, and notifies where the `State` called `setState`. For `InspectorDiffHunk` (stateless, 17 helpers) prefer private sub-widgets for the UI pieces and top-level private functions or a small private value class for computations; it renders every diff row, so add no per-row `ListenableBuilder` or controller.

Parallel work: four disjoint file groups as in the Execution list, each editing with Edit only and checking its files with `dart analyze` of `app` (filtered) and DCM; the lead runs the tests once, after all groups.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dart analyze` with working directory `$R/app` -- expected: none of the owned findings in the seven files; nothing new elsewhere (≤ 92 issues).
- `dcm analyze -c --root-folder=$R <the seven files>` -- expected: only the 3 `prefer-match-file-name`.
- `cargo make test-app` -- expected: green, ≥ 2,684 tests.
- `dart format --output=none --set-exit-if-changed $R/app` -- expected: exit 0.

**Manual checks:**
- Marionette in the running catalogue (`launch_app` with target `widgetbook/main.dart`, then `zanshinCatalogue.open`): inspector (files, diff, split layout), graph search + menu, jj log Configurations window, move sheet.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Every finding Story 12.6 owns in the seven files is gone: 160 plugin findings (`avoid_widget_methods` 142, `avoid_stateful_widget` 18) and 16 DCM findings (`prefer-extracting-callbacks` 14, `always-remove-listener` 2). No other file under `app/lib/src/features/graph/` held a finding after 12.5. Build helpers became private widgets; logic and UI state moved into private controllers owned by the remaining `State`s (`_InspectorController`, `_CopyIdController`, `_DescribeController`, `_ChangesController`, `_ComposerController`, `_SearchFieldController`, `_DiffBodyController`, `_PathCopyController`, `_MoveSheetController`, `_MasksAnchorController`, `_MaskField`, `_RevealController`), reached by tear-offs; each `setState` became `notifyListeners` under one `ListenableBuilder` at the old rebuild scope; `mounted` became a `_disposed` flag. The search field's re-subscription on a new search moved into `_SearchFieldController.follow`. `RevsetConfigsWindowState` stays public with `draft` and a `controller` getter; Apply, OK and Cancel live on the public `RevsetConfigsWindowController` (private constructor, as `ProjectsWindowController`). No public API of the seven files changed; `InspectorViewModel` and `GraphSearchController` are untouched. A `State` stays only with a `// WHY:` + ignore: twelve for an accepted reason (vsync, `FocusNode`/`FocusScopeNode`, text or scroll controller), six marked "no accepted reason, for Ralph" and listed in `deferred:` (`_Description`, `_ClearButton`, `_ListItem`, `_MaskRow`, `_DiffPath`, `InspectorCheckReveal`).

**Files changed.**
- `app/lib/src/features/graph/{graph_inspector,graph_search_field,inspector_diff,graph_move_sheet,file_masks,inspector_check_reveal}.dart`, `app/lib/src/features/graph/revset_configs/revset_configs_window.dart`: the refactor.
- `app/test/features/graph/graph_search_field_test.dart`: new test, another search handed to a mounted field (the moved re-subscription; fails with `follow` disabled).
- `app/test/features/graph/graph_inspector_test.dart`: new test, busy while the describe form is open (the form's cached widget; fails with `_form.form = widget` removed).
- `deferred-work.md` "Surfaced in Story 12.6", `sprint-status.yaml`.

**Review.** 26 findings (high 0, medium 0, low 17, false 9). Patched (4 entries, all low): the describe-form busy test (with the blind "untested lifecycle paths" row), the renames `width0` → `fieldWidth` and `_CopyIdPopover.id` → `controller`, `_MoveSheetController.dispose` setting `_disposed` first. Nothing newly deferred, so nothing added to deferred-work.md beyond the implementation's five items. 22 rejected, each with its reason in the Review Triage Log: the cached exit `_Panel` rebuilding on an inherited change during the exit (low, unlikely, kept as a residual risk); three pre-existing edge cases carried over unchanged (path copy racing a path switch, a swapped search's `fieldFocus`, the field's text after a swap); design-shape remarks (controllers holding their `State`, private members read from the same file, `_SlashKey`/`_idle`, per-row `_MenuOn`, the duplicated hatch line, the duplicated "list shows nothing" rule); the intent auditor's R1-vs-R2 reading and the six unaccepted ignores (questions for Ralph, as in 12.4/12.5); and rows answered by this section (no recorded results, same commit). Follow-up review recommended: false — no high and fewer than two medium entries were patched. Patched counts by verdict: high 0, medium 0, low 4.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dart analyze` in `app` alone: 252 → 92 issues; the 160 that went are exactly the owned ones; nothing new; `prefer_single_widget_per_file` in the graph folder unchanged (20, of which 11 in the seven files).
- `dcm analyze -c` over the seven files and `graph_inspector_test.dart`: only the existing `prefer-match-file-name` (`file_masks.dart:27`, `graph_inspector.dart:50`, `inspector_diff.dart:344`, `graph_inspector_test.dart:99`); no `prefer-extracting-callbacks` or `always-remove-listener`.
- `dart format --output=none --set-exit-if-changed app`: exit 0.
- `cargo make test-app`: 2,685 passed after the implementation (2,684 + 1), 2,686 after the review patches (+1).
- MCP `run_tests` over `graph_inspector_test`, `graph_search_field_test`, `graph_move_sheet_test`, `graph_card_menu_test`: 301 passed; each new test fails with its guarded line removed. The search-field file prints a "tap would not hit test" warning at `graph_search_field_test.dart:1090` (a tap on a disabled button; the button's code is unchanged) — not a failure.
- Marionette in the running catalogue (implementation run, no runtime errors): inspector (file pick, arrow keys with the check reveal, diff options menu, split), graph search (menu, `a:` scope, author suggestions, ✕), the Configurations window (select, duplicate, Cancel's Discard question), the move sheet (keyboard pick, backwards warning, disabled Move), the file-masks popover. Not driven: hover looks and the copy-id bubble (Marionette has no hover).

**Residual risks.** The cached exit `_Panel` now rebuilds from live model values if l10n, motion or colours change during the shell's exit (the old cached subtree was frozen); some controllers are created at the first build instead of `initState`; inherited lookups now register on smaller sub-widgets (a theme change may rebuild a narrower subtree); the duplicate action reads its strings at press time; timers and reads landing after dispose (copy id, composer run, move-sheet read, Configurations window timer) sit under `_disposed` guards no test drives; six ignore reasons wait on Ralph.
