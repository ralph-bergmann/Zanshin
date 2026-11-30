---
title: 'Story 13.10 — Smaller functions in the other app features [UI]'
type: 'refactor'
created: '2026-11-30'
status: 'done'
baseline_revision: '519ec60d95f6d4a75029a6c2ac3837aee38c3c4e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Question for Ralph: AppMenuModel.actionName lost its compile-time check that every GraphAction has a case,
      because one exhaustive switch over the sealed type cannot get under cyclomatic 20 without an ignore.
    evidence: |-
      `actionName` was one exhaustive `switch (action)` over the sealed `GraphAction` (64 lines, cyclomatic 32). 13.10
      split it into `actionName` (the change verbs) and `_refOrOperationName` (bookmark, tag and operation actions,
      undo/redo), chained with a `_ =>` arm and ending in an unreachable `StateError`, so a new verb compiles and
      throws at runtime instead of failing the build. Same root as the open 13.8 toast-text and 13.9 `run` questions.
      Proposal: one exhaustive switch in `actionName` with
      `// ignore: extra_lints/avoid_high_cyclomatic_complexity` and the reason "exhaustive switch over a sealed type:
      one case per subtype keeps the compile-time check". Alternative: keep the split and add a menu-label test per
      verb.
    location: >-
      app/lib/src/app/menu/app_menu_model.dart (actionName, _refOrOperationName)
    severity: medium
    resolved: >-
      2026-11-30 — fixed (Ralph decided the proposal, commit 1aa50371): `actionName` switches over every GraphAction
      subtype and sends the ref and operation verbs on, with an ignore of the size rules and the reason.
  - summary: >-
      No test asserts immutableSummary, the hint on the Project tab's Immutable commits row.
    evidence: |-
      `grep -rn immutableSummary app/test` finds nothing, and none of its strings appear in a test; the Immutable
      commits tests in `settings_window_test.dart:850-1000` never read the row's hint. 13.10 moved the per-built-in
      names into `_builtinSummaryNames`, checked only by the uncommitted pixel oracle. Pre-existing gap; this story
      froze the tests.
    location: >-
      app/lib/src/features/settings/settings_project_tab.dart:33
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-10-closing-summary-unicode-bookmark-labels-tree-keys, commit c7ac7eca): an
      immutableSummary group in immutable_heads_test.dart covers all, partial, none and bookmark-first cases.
  - summary: >-
      No test feeds tomlStringValue a `\u` or `\U` escape.
    evidence: |-
      Only `immutable_heads_test.dart:65-89` calls `tomlStringValue` (covering `\n`, `\"`, literal strings, nulls);
      13.10 moved the unicode branch's index advance into `_writeUnicodeEscape`, so a wrong return value would leak
      or drop characters unseen. Pre-existing gap; this story froze the tests.
    location: >-
      app/lib/src/features/settings/immutable_heads.dart (_writeUnicodeEscape)
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-10-closing-summary-unicode-bookmark-labels-tree-keys, commit c7ac7eca): the
      tomlStringValue test checks "café", \U0001F600 and \U0010FFFF.
  - summary: >-
      tomlStringValue throws a RangeError on a `\u` escape with a sign (`\u-001`) or a `\U` code point above 0x10FFFF.
    evidence: |-
      `int.tryParse(..., radix: 16)` accepts a leading sign and values above 0x10FFFF, and `writeCharCode` then
      throws. The code is the same at `519ec60d` (moved verbatim into `_writeUnicodeEscape`); jj's own TOML parser
      would refuse such a config first, so it is reachable only through a hand-broken file.
    location: >-
      app/lib/src/features/settings/immutable_heads.dart (_writeUnicodeEscape)
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-10-closing-summary-unicode-bookmark-labels-tree-keys, commit c7ac7eca):
      _writeUnicodeEscape accepts only 4 or 8 hex digits up to U+10FFFF; any other escape is kept as written, with a
      test.
  - summary: >-
      No test asserts the Undo/Redo labels of GraphBookmarkCreate, GraphBookmarkDelete, GraphBookmarkMove and
      GraphBookmarkRename.
    evidence: |-
      `app_menu_model_test.dart:511-629` covers the other ref and operation verbs; no test text matches "Create
      Bookmark ", "Delete Bookmark ", "Move Bookmark " or "Rename Bookmark ". These four arms now sit in
      `_refOrOperationName` behind a `_ =>` arm. Pre-existing gap; these are the tests the actionName question's
      alternative needs.
    location: >-
      app/test/app/menu/app_menu_model_test.dart:511
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-10-closing-summary-unicode-bookmark-labels-tree-keys, commit c7ac7eca):
      app_menu_model_test.dart asserts actionName for the four bookmark verbs.
  - summary: >-
      No test holds Return on a Projects tree group or presses the right arrow on a project row.
    evidence: |-
      `projects_window_test.dart:170-322` sends single key events only; no test sends a `KeyRepeatEvent` to the tree
      or presses → on a project. 13.10 moved the repeat guard into `_enterKey` and the project-row `ignored` into
      `_rightKey`. Pre-existing gap; this story froze the tests.
    location: >-
      app/lib/src/features/projects/projects_tree.dart (_enterKey, _rightKey)
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-10-closing-summary-unicode-bookmark-labels-tree-keys, commit c7ac7eca):
      projects_window_test.dart holds ↩ on a group (toggles once) and presses → on a project (no change).
---

<intent-contract>

## Intent

**Problem:** `cargo make --allow-private test-dart-analyze` (2026-11-30, at `519ec60d`) reports 148 findings in `app`; 100 of them are size-rule findings (`avoid_long_functions` max 50 lines, `avoid_high_cognitive_complexity` max 15, `avoid_high_cyclomatic_complexity` max 20) on 65 functions in 36 files of `app/lib` outside `features/graph/` — settings 18, projects 12, sync 10, undo timeline 7, bookmarks 7, shell 6, home and window 3, the app menu 2. Among them `AppMenuModel.menus` (349 lines, cognitive 69, cyclomatic 68), the `build`s of `settings_general_tab.dart` (242 lines) and `settings_immutable_page.dart` (236 lines), and `floating_shell.dart`'s `build` (208 lines).

**Approach:** Shrink every one of the 65 functions under all three limits, as the epic's house rule says: in a widget extract private widgets, not methods; elsewhere (view models, controllers, models, registries, pure functions) extract private functions or methods named for what they do. Nothing a user sees, nothing a test asserts, and no public signature changes.

## Boundaries & Constraints

**Always:**
- No change of behaviour: same pixels, keys, semantics identifiers and labels, cursors, focus order, keyboard handling (order of key checks and every returned `KeyEventResult`), menu entries, their order, shortcuts and enabled state, toasts and their texts, animation durations and curves, async ordering (`await` points, `notifyListeners` calls, serial/stale checks, disposal checks) and the same public API (every public class, constructor, field, typedef, enum, static and top-level function keeps its signature — among them `AppMenuModel.menus`, `AppMenuModel.actionName`, `openReportToast`, `projectsTree`, `canonicalPath`, `bookmarkRowState`, `refTree`, `headLabels`, `tomlStringValue`, `immutableSummary`, `ShellLayout.resolve`).
- Test files stay unchanged and the `app` test count stays at the baseline 2963. Findings in `app/test`, `app/integration_test` and `app/widgetbook` belong to Story 13.11 — do not touch them.
- A closure or local function counts toward the function around it (lints README), so an extracted piece is a private widget class, a private top-level function or a private (static) method — never a nested closure. A `builder:` closure body that is too long becomes a private widget the closure returns.
- Extracted widgets are private `StatelessWidget`s (`prefer_single_widget_per_file`); never move a `State`'s controllers, focus nodes, tickers or listeners into a new `State`. A helper returning a widget is a widget (`avoid_returning_widgets`); a non-lifecycle instance method on a `State` trips `avoid_widget_methods` (use the controller/view model or a private static). A controller or view model never holds a widget, a `State` or a `BuildContext`.
- An exhaustive `switch` over a sealed type or enum that cannot get under cyclomatic 20 is split into family switches the 13.8/13.9 way (the first switch's `_ =>` arm hands over to the next; the last ends in the same value or an unreachable `StateError` only if the old switch could not reach it either), and the lost compile-time check is recorded as a deferred question for Ralph, joining the open 13.8/13.9 question (no ignore).
- Place new members where `member_ordering` wants them; function types follow project-context.md's typedef convention (a one-site callback keeps Flutter's generic typedef). New `///` doc comments on new private helpers; no story or epic references in written or rewritten lines. Swappable same-typed parameters on a new helper are named. `dart format` the touched files.
- The change adds no finding of any rule anywhere in `app` (the gate counts them all).

**Never:** Add an `// ignore:`, `ignore_for_file`, `exclude` or `ignored-names` entry. Touch a file outside the 36 named below, a test, the catalogue, a file under `features/graph/`, or a function without a finding (beyond what an extraction from a reported function needs). Lower a finding by deleting a check, an assert or a branch. Change an l10n string or a `// l10n-ignore` marker's line content.

</intent-contract>

## Code Map

Findings list: `cargo make --allow-private test-dart-analyze` (prints `file:line:col - '<name>' has … - <rule>`, then `dart analyze: N findings.`). Baseline copy: `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/analyze-13-10-base.txt`. Rule definitions: `../lints/README.md` (`switch` adds 1 per `case`; `&&`, `||`, `??`, `?.`, `?:`, `if` elements add 1 each; nesting raises cognitive complexity). Paths are under `app/lib/src/`; `L` = line at `519ec60d`; parentheses = lines / cognitive / cyclomatic where over. Each file is its own library (no `part` sharing), so each can be done alone. 13.9's done spec (`spec-13-9-smaller-functions-in-the-graph-part-2.md`) shows the shapes that passed review.

**Group A — settings (18 functions, 11 files, 29 findings).** Under `features/settings/`:
- `immutable_heads.dart`: `headLabels` L161 (cog 22), `tomlStringValue` L192 (cog 17), `_unescape` L243 (cog 16).
- `settings_config_file_page.dart`: `build` L503 (51), `build` L603 (125), `build` L741 (55).
- `settings_general_tab.dart` `build` L81 (242); `settings_group.dart` `build` L26 (56); `settings_immutable_page.dart` `build` L46 (236/20/21); `settings_page.dart` `build` L44 (84).
- `settings_project_tab.dart`: `immutableSummary` L33 (cog 16), `build` L113 (131), `build` L264 (cog 16).
- `settings_remotes_group.dart`: `build` L208 (95), `build` L588 (181/17); `settings_row.dart` `build` L51 (89).
- `settings_view_model.dart` `runRemote` L333 (61/16, async: keep every `await`, check and `notifyListeners` in order); `settings_window.dart` `build` L120 (118/48/22).

**Group B — projects, home, window (15 functions, 9 files, 25 findings).**
- `features/projects/project_capsule.dart` `build` L242 (59); `project_registry.dart`: `canonicalPath` L13 (cog 16), `deleteGroup` L275 (cog 19); `projects_item.dart` `projectsTree` L115 (54/32/32).
- `features/projects/projects_tree.dart`: `_follow` L373 (–/25/22), `_keys` L677 (52/27, key handler: split per key group into `KeyEventResult?` private methods chained with `??` in the old order, one-line comment that the order is load-bearing — 13.7/13.9 pattern), `build` L1265 (100/18/22), `build` L1611 (117).
- `features/projects/projects_window.dart`: `_handle` L706 (55), `build` L1025 (57), `build` L1249 (89), `build` L1588 (72).
- `features/home/home_page.dart` `build` L76 (60); `features/home/open_report_toast.dart` `openReportToast` L17 (60/17); `features/window/app_windows.dart` `zoom` L129 (cog 16).

**Group C — sync, undo timeline (17 functions, 5 files, 27 findings).**
- `features/sync/push_sheet.dart`: `build` L69 (82), `build` L329 (82/27/25), `build` L425 (58), `build` L521 (90/31/34), `build` L944 (80), `build` L1119 (107/23).
- `features/sync/push_sheet_model.dart`: `request` L156 (–/23/21), `_replan` L553 (56/25); `sync_model.dart`: `pushNow` L327 (cog 16, async), `_pushedEntry` L567 (53/27).
- `features/undo_timeline/operation_changes_model.dart`: `focus` L301 (cog 16), `build` L768 (81/47), `build` L1074 (79/20).
- `features/undo_timeline/undo_timeline_rail_item.dart`: `build` L156 (cog 19), `build` L336 (56), `build` L416 (54), `build` L479 (77/20).

**Group D — bookmarks, shell, app menu (15 functions, 11 files, 19 findings).**
- `features/bookmarks/bookmark_row_tile.dart` `build` L92 (118/43/29); `list_model.dart`: `refTree` L586 (cog 16), `bookmarkRowState` L634 (51/24); `list_rail_item.dart`: `build` L155 (98/21), `build` L381 (64); `ref_delete_sheet.dart`: `build` L44 (60/21), `build` L129 (81).
- `features/shell/floating_shell.dart` `build` L359 (208/21/26); `pinned_panel.dart` `build` L50 (53); `rail_preview.dart` `build` L33 (51); `shell_layout.dart` `resolve` L49 (63/24); `shell_panels.dart` `build` L54 (88); `shell_toasts.dart` `show` L52 (cog 16).
- `app/menu/app_menu_model.dart`: `actionName` L85 (64/–/32 — one exhaustive switch over the sealed `GraphAction`, 29 subtypes; split into family switches as Boundaries say, same strings for every action, and record the deferred question), `menus` L271 (349/69/68 — computes shared locals (target, undo/redo, go parent/child, text field), then builds eight `PlatformMenu`s; move the shared values into a private immutable value object built once per call, then one private method per top menu; same items, order, labels, shortcuts and enabled state).

**Behaviour oracles.**
- Tests: the whole app suite (`app/test/features/{settings,projects,sync,undo_timeline,bookmarks,shell,home,window}/`, `app/test/app/menu/`, catalogue smoke tests).
- Pixel oracle (scratchpad, not committed): `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s137/zz_identity_oracle_test.dart` renders every catalogue use case in paper, night and all-flags and compares with `s137/goldens/` (471 cases, green at `519ec60d`). To run: copy it to `app/test/widgetbook/`, run `cargo make --allow-private test-flutter test/widgetbook/zz_identity_oracle_test.dart` from the repo root, then delete the copy (never commit it; never pass `--update-goldens`).
- Catalogue folders (`app/widgetbook/folders/`): `windows.dart` (Settings tabs), `projects.dart`, `sync.dart` (push sheet), `undo_timeline.dart`, `bookmarks.dart`, `shell.dart` (floating shell).

## Tasks & Acceptance

**Execution:**
- Group A files -- shrink the 18 functions (private widgets for the builds; private functions for the TOML/label helpers; private steps for `runRemote`) -- 29 findings.
- Group B files -- shrink the 15 functions (private widgets; private methods for `_follow`, `deleteGroup`, `zoom`, `_handle`; `??`-chained key groups for `_keys`; private part functions for `projectsTree`, `canonicalPath`, `openReportToast`) -- 25 findings.
- Group C files -- shrink the 17 functions (private widgets for the sheet, changes and rail builds; private model methods for `request`, `_replan`, `pushNow`, `_pushedEntry`, `focus`) -- 27 findings.
- Group D files -- shrink the 15 functions (private widgets; private functions for `refTree`, `bookmarkRowState`, `ShellLayout.resolve`, `show`; family switches for `actionName`; value object plus per-menu methods for `menus`) -- 19 findings.
- `_bmad-output/implementation-artifacts/deferred-work.md` -- add the `actionName` exhaustiveness question under `## Surfaced in Story 13.10 (bmad-build-auto, 2026-11-30)`, mirroring the spec's `deferred:` entry -- the run's ledger rule.
- `dart format` the touched files.

**Acceptance Criteria:**
- Given `app` after the change, when `cargo make --allow-private test-dart-analyze` runs, then no file under `app/lib` has a finding and the total is `dart analyze: 48 findings.` (148 − 100), with no finding of any rule that was not present at `519ec60d`.
- Given the app, when `cargo make --allow-private test-flutter` runs, then all tests pass and the count is 2963.
- Given the pixel oracle, when it runs against the changed tree, then all 471 cases match the baseline images.
- Given the running catalogue, when Marionette opens every Settings tab, the Projects window, the push sheet, the undo timeline, the bookmarks panel and the floating shell, then they look and behave as before.
- Given the diff, when read, then it touches only the 36 named files (plus the spec, sprint status and deferred-work ledger), adds no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names`, and every public signature is unchanged.
- Given `dart format --set-exit-if-changed app/lib`, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 26 findings — high 0, medium 3, low 18, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) the spec says 36 files and Group B "9 files", but the lists name 35 and the diff touches those 35 — real miscount; the fix edits this build's spec. Recorded under Auto Run Result.
  - `[false]` `[reject]` (blind) the spec has no closing record (status, verification results, sprint status) — written at Finalize; spec edit.
  - `[low]` `[reject]` (blind) `_showBody`, `_diffSections`, `_rowSubs`, `_remoteLines`, `_undoRedo` return `List<Widget>` — they return children spread into a `ListView` or a row slot; a widget in their place adds an element level and changes the list's layout; `avoid_returning_widgets` passes, and the house rule targets helpers returning one widget.
  - `[false]` `[reject]` (blind) new private widgets take the whole parent widget (`_RowTile(config: widget)`, `_SettingsContent(window: widget)`, …) — no named harm: they read the same immutable fields `build` read (13.8/13.9 precedent); 471-case oracle identical.
  - `[low]` `[patch]` (blind) new row-widget fields shadowed by loop variables and `onChanged` parameters (`ms`, `density`, `zoom`, `source`, `layout`, `whitespace`, `list`) and `real(int node)` shadowing `_goTargets`' `node` — fields renamed `chosen`; local parameter renamed `target`.
  - `[low]` `[reject]` (blind) seven near-identical single-use row widgets in `settings_general_tab.dart` — a generic row widget adds an abstraction and parameters; each row widget keeps the old inline row's code.
  - `[false]` `[reject]` (blind) `_remoteRowState` casts `bookmark.kind as RemoteBookmark` again — the cast is guarded by the caller's `case RemoteBookmark()` and cannot fail; the same cast stood in the old `bookmarkRowState`.
  - `[low]` `[patch]` (blind) `_membersByParent`'s doc says "registry order" though it sorts by `order`; the `(int, int, Object)` record crosses into `_ProjectsTreeBuilder` — doc corrected; the record type is the old local one, and naming it is not a direct correction (rejected part).
  - `[low]` `[patch]` (blind) missing `///` docs on new fields (`_MenuState.redoable`/`child`, `_Gutter`, `_EditorField`, `_EditorLayout`, `_BarState`, `_FocusedRowFace`, `_RemoteSelect`) — one-line docs added.
  - `[false]` `[reject]` (blind) floating-shell slots read `controller.calm.value` separately, so one frame could use two values — a `ValueListenable`'s value is read synchronously within one build and cannot change between the reads; oracle identical.
  - `[low]` `[patch]` (blind) `_pushNowElsewhere` also covers the refusal toast — renamed `_pushNowDeclined`, doc leads with "True when [pushNow] must not push:".
  - `[low]` `[reject]` (blind) `_replan` declares `modes` / `changed` with empty values and reassigns them — two `final` conditionals would read `_chosen` / `_remotesArg` again after an `await`, which can change the outcome; the current shape evaluates the condition once, as the old code did.
  - `[low]` `[patch]` (blind) `_pinnedWidths` copies its parameters into `w`, `rp`, `ri` — copies dropped, parameters used directly.
  - `[low]` `[patch]` (blind) `strings` passed unevenly; the bookmarks `_RenameOverlay` does not say why — `strings` documented on `_RenameOverlay` and `_PanelList` (read once in the panel's build, as the old code did).
  - `[low]` `[patch]` (blind) `_afterHint`'s reason comment sits between its doc and the declaration — folded into the doc.
  - `[low]` `[patch]` (blind) `_enterKey(key, event, current)` takes a key that is always `event.logicalKey` — now takes the event only.
  - `[medium]` `[defer]` (edge) a new `GraphAction` subtype compiles and `actionName` throws `StateError` — real; an exhaustive dispatch over 29 subtypes cannot get under cyclomatic 20 without an ignore outside the accepted reasons, so it is a question for Ralph (13.8/13.9 precedent); frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (edge) `tomlStringValue` throws `RangeError` on a signed `\u` escape or a `\U` above 0x10FFFF — real but pre-existing (same code at `519ec60d`, moved verbatim); frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (verification-gap) `immutableSummary` has no test — pre-verified; pre-existing gap, tests frozen; frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (verification-gap) no test feeds `tomlStringValue` a `\u` / `\U` escape — pre-verified; pre-existing gap; frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (verification-gap) no test asserts the four bookmark Create/Delete/Move/Rename labels — pre-verified; pre-existing gap; frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (verification-gap) no test holds ↩ on a tree group or presses → on a project row — pre-verified; pre-existing gap; frontmatter `deferred`, mirrored.
  - `[false]` `[reject]` (intent) checks are not recorded in the diff — recorded under Auto Run Result at Finalize.
  - `[medium]` `[defer]` (intent) the `actionName` split weakens the compile-time guarantee — same root as the edge row; same route.
  - `[medium]` `[defer]` (intent) the split was applied before Ralph answered — same root; the spec's rule follows the 13.8/13.9 precedent; same route.
  - `[low]` `[reject]` (intent) the ledger mirror's "same commit as the spec" cannot be checked in an uncommitted tree — both land in the finalize commit.

## Design Notes

**Size of the work.** 65 functions in 36 files (~25,000 lines). The files are independent libraries, so the implementer hands each group to its own sub-implementer (each reads this spec), then runs the verification once on the whole tree. Two sub-implementers never edit the same file, and none runs `flutter test` in the shared tree while another edits — they check with `cargo make --allow-private test-dart-analyze` filtered to their files; the parent runs the suite once all are done.

**`menus`.** One shape that passes the limits and keeps the menu table readable:

```dart
List<PlatformMenuItem> menus(AppLocalizations s) {
  final _MenuState m = _menuState();
  return <PlatformMenuItem>[
    _appMenu(s, onSettings: ...),
    _fileMenu(s, m),
    _editMenu(s, m),
    // … one private method per top menu, in the old order
  ];
}
```

**Key handlers.** As in Story 13.7's `zs_menu_panel.dart` `_handleKey`: each private method returns `KeyEventResult?` (null = not mine), chained with `??` in the original order, with a one-line comment that the order matters.

## Verification

**Commands** (from the repo root; the story loop's gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-dart-analyze` -- expected: `dart analyze: 48 findings.`, none under `app/lib/`.
- `cargo make --allow-private test-flutter` -- expected: 2963 passed.
- Pixel oracle (Code Map) -- expected: 471 passed.
- `dart format --set-exit-if-changed app/lib` -- expected: 0 changed.

**Manual checks:**
- Marionette in the running catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, connect, then `zanshinCatalogue.open` with the `path=` of the catalogue use cases in the folders above, in paper and night): every Settings tab, the Projects window (tree, keyboard selection), the push sheet, the undo timeline (operation changes), the bookmarks panel and the floating shell look and behave as before. Marionette cannot hover; record what was checked.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch round).

**Summary.** The 65 functions in `app/lib` outside `features/graph/` went from 100 size-rule findings to none; the app's total went from 148 to 48 findings, with no new finding of any rule (the 48 are a subset of the baseline list, line numbers aside). Long builds became private `StatelessWidget`s; no new `State`. Models, view models, registries and pure functions got private methods and functions, with every `await`, serial/disposed check and `notifyListeners` in the old order. `AppMenuModel.menus` builds a private immutable `_MenuState` once per call and calls one private method per top menu in the old order; `AppMenuModel.actionName` is split into family switches (`_refOrOperationName` behind a `_ =>` arm, ending in an unreachable `StateError`), and the lost compile-time check is a deferred question for Ralph. The projects tree's `_keys` is `_moveKey ?? _rightKey ?? _leftKey ?? _enterKey ?? _typeahead` in the old order. No `// ignore`, `ignore_for_file`, `exclude` or `ignored-names` was added; public signatures, keys (one moved from an inner `Padding` to its new wrapper widget, `operation-changes-description`), semantics identifiers and test files are unchanged.

**Files changed** (35 Dart files; the spec's "36" is a miscount — its own lists name 35).
- Settings: `immutable_heads.dart` (TOML/label helpers), `settings_config_file_page.dart`, `settings_general_tab.dart`, `settings_group.dart`, `settings_immutable_page.dart`, `settings_page.dart`, `settings_project_tab.dart`, `settings_remotes_group.dart`, `settings_row.dart`, `settings_window.dart` (private widgets), `settings_view_model.dart` (`runRemote` steps; `_duplicateUrlWarning` as a private static so a `// l10n-ignore` line keeps its content).
- Projects, home, window: `project_capsule.dart`, `project_registry.dart`, `projects_item.dart` (`_membersByParent`, `_ProjectsTreeBuilder`), `projects_tree.dart` (key groups, `_follow` steps, private widgets), `projects_window.dart`, `home_page.dart`, `open_report_toast.dart`, `app_windows.dart`.
- Sync, undo timeline: `push_sheet.dart`, `push_sheet_model.dart` (`_planModes`, `_planChange`, `_applyPlans`), `sync_model.dart` (`_pushNowDeclined`, `_pushedEntry` parts), `operation_changes_model.dart`, `undo_timeline_rail_item.dart`.
- Bookmarks, shell, menu: `bookmark_row_tile.dart`, `list_model.dart`, `list_rail_item.dart`, `ref_delete_sheet.dart`, `floating_shell.dart` (slot widgets), `pinned_panel.dart`, `rail_preview.dart`, `shell_layout.dart` (`_pinnedWidths`), `shell_panels.dart`, `shell_toasts.dart`, `app_menu_model.dart`.
- `_bmad-output/implementation-artifacts/{deferred-work.md,sprint-status.yaml}`: six deferred items mirrored, 13.10 set to done.

**Review breakdown.** 26 findings: 3 medium, 18 low, 5 false.
- Patched (low, 9 entries): shadowed field and local-parameter names (renamed `chosen` / `target`), `_membersByParent`'s doc, missing field docs, `_pushNowElsewhere` renamed `_pushNowDeclined`, `_pinnedWidths`' parameter copies dropped, `strings` documented on the bookmarks overlay and list, `_afterHint`'s reason folded into its doc, `_enterKey` takes the event only. Also, before review, story references left in four moved comments were deleted (comments kept).
- Deferred (frontmatter `deferred`, mirrored in `deferred-work.md`): the `actionName` exhaustiveness question (medium, 3 rows, same root as 13.8/13.9); the pre-existing `\u`-escape `RangeError`; four pre-existing test gaps the frozen tests leave open (`immutableSummary`, `\u` escapes, four bookmark labels, held ↩ / → on a project).
- Rejected (reasons in the triage log): low — the spec's file miscount (spec edit), `List<Widget>` helpers spread into a list, a generic settings row widget, `_replan`'s record shape (the alternative re-reads state after an `await`), the record type in `_membersByParent` (part of a patched row), the commit-scope check; false — the missing closing record and recorded checks (2 rows), whole-parent widget parameters, the moved `RemoteBookmark` cast, separate `calm` reads.
- Patched counts by verdict: high 0, medium 0, low 9 entries. Follow-up review recommendation: false (no high and no medium entry patched).

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-dart-analyze`: `dart analyze: 148 findings.` at baseline; `48 findings.` after the change and after the patch round, none under `app/lib/`, no finding outside the baseline list.
- `cargo make --allow-private test-flutter`: 2963 passed at baseline, after the change and after the patch round.
- Pixel oracle (Code Map): 471 of 471 catalogue renders match at baseline, after the change and after the patch round; the copy was removed each time.
- `dart format --set-exit-if-changed app/lib`: 0 changed.
- The diff adds no `// ignore` or `ignore_for_file` in code; no file under `app/test`, `app/widgetbook` or `app/integration_test` changed.
- Marionette in the running catalogue (by the implementer, before the patch round): Settings — General tab, project tab, Immutable commits page and back, Add remote form and Cancel (the Settings window opens as its own view that Marionette's screenshots miss, so it was checked through the element tree: positions, identifiers, labels); Projects window tree (night) — screenshot, row tap, ↓ ← → keys; push sheet "two remotes" (night) — "Allow empty descriptions" updates rows and the command line; undo timeline "show changes" (paper) — switching files changes the focused diff; bookmarks panel (night) — collapsing a folder; floating shell "pinned panel" (paper). Not checked: hover (Marionette cannot hover).

**Residual risks.**
- Until Ralph answers the deferred question, a new `GraphAction` compiles and `actionName` throws `StateError` at runtime while building the Undo/Redo label.
- Several extractions add one widget element (keyed slots above each `Positioned` in `floating_shell.dart`, `_TabContent` in `settings_window.dart`, inner `Column`s in the remote form); oracle and tests show no change, but element-level state sits one level deeper.
- The Settings window was checked by Marionette only through its element tree, and the patch round was not re-checked by hand; the suite and the oracle cover it.
