---
title: 'Seven small flaws of the running-app checks: diff end, bookmark chip, flyout, long menus, pill, top bar count, UI kit rows'
type: bugfix
ticket: '61'
created: '2026-12-07'
status: done
baseline_revision: '15befeb077b88c66b6d8f37e44a1d5ad2e408e12'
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
warnings: [oversized]
deferred:
  - summary: >-
      After a failing test, graph_view_controls_test.dart hangs in a later test instead of ending with the failure.
    evidence: |-
      Seen twice in this story's red runs; both were stopped by hand. Likely cause, not verified: the file's
      `_testWidgets` wrapper disposes its rigs and settles their settings writes only after the body succeeded, so the
      next test waits for the failed test's store. `addTearDown` for the cleanup would settle it. Older than this story.
    location: >-
      app/test/features/graph/graph_view_controls_test.dart:907
    severity: low
    resolved: >-
      2026-12-08 — fixed (plan-14-61-closing-run, commit 2aef2070): each rig registers its own teardowns, which also run
      after a failure, so a failing test ends with its failure.
---

<intent-contract>

## Intent

**Traces:** R5, R6, R19

**Problem:** The running-app checks turned up seven small flaws: a diff's bottom scroll bar covers its last row, the inspector's bookmark chip shows ✓ for a purely local bookmark, an open flyout survives a project switch, a resting pointer takes a menu's highlight from the keyboard, the "Working copy" pill covers the open flyout, the top bar's count has no thousands separators, and the UI kit's Bookmarks and Tags rows are wider than their panel.

**Approach:** Fix each flaw where it arises and reuse what exists: the scroll bar's own gutter token, the Bookmarks panel's state rule and marks, the shell's close-on-project-change path, its calm fade, and the number format of the search field. The repo's design system follows.

## Boundaries & Constraints

**Always:**
- The inspector's chip and the Bookmarks panel use one rule and one set of marks, words and colours.
- The graph feature imports nothing of the bookmarks feature (`app/test/architecture/layers_test.dart`).
- Code comments explain the why and hold no story, epic or ticket reference. New Dart files start with the SPDX line; strings go through the ARB file.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour
  gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then
  make the change. Where a test comes after its change, take the change back for one run of that test and put
  it back. The test runs at the level of the defect: a widget test taps or types into the control and reads
  the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with
  arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in
  for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests
  under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no
  behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change the states and marks of the Bookmarks panel, the graph card's `*`, or where the toast sits.
- Change the Tab order (Story 14.60). Publish the design system to claude.ai (Ralph's).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
  `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This
  overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this
  run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or
  `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run
  `--test it <module>::` to select one former test file) for every touched crate and its dependents'
  affected tests, `cargo clippy -p <crate>
  --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema
  changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a
  jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each
  touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for
  `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test
  that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for
  `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on
  every finding.
  Coverage is not measured here: still add the tests a new or changed line needs. Record every
  check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5 | Diff end | a sideways-scrolling diff at its end; unified, side by side together and apart; body bounded and unbounded | the last row's rectangle ends at or above the top of the bar's gutter | No error expected |
| R5 | Chip, tracked remote | in sync / 2 ahead / 1 behind / both | ✓ / ↑2 / ↓1 / ↕, as in the panel; the semantics label is the panel's sentence | No error expected |
| R5 | Chip, no tracked remote | purely local bookmark | "local", never ✓ | No error expected |
| R5 | Chip, tracked but never pushed | the panel's "not pushed" state | ↑, spoken in words | No error expected |
| R5 | Chip, remote or conflicted ref | such a ref | "remote" / "conflicted" as before | No error expected |
| R5 | Chip, the bookmark list is not read yet or lacks the name | no row | the name without a state; the state follows when the list arrives | No wrong mark |
| R19 | Flyout, switch or close | flyout open, a panel pinned | flyout gone at once, `calm` no longer held, pin and width unchanged; the next project shows no flyout until a click | No exit of a disposed model |
| R6 | Menu, End with a resting mouse | pointer over a long list that scrolls | highlight on the last row; ↩ picks it | No error expected |
| R6 | Menu, the pointer moves after the key | within the row under it, or to another row | the highlight goes to the row under the pointer | No error expected |
| R19 | Pill while the flyout is open | flyout opens | faded, no click, not in the Tab order, not in semantics; back after it closes | Focus on the pill at opening: Esc still closes the flyout |
| R19 | Toast while the flyout is open | a toast in the slot | visible above the flyout, its button works | No error expected |
| R19 | Count | 12,502 of 20,000 | "12,502 changes", "12,502 of 20,000 …", the tooltip with both separators; 999 without | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_view.dart` -- `_DiffHunkColumn.build` (~2160–2203): the `Column` with `SizedBox(height: 4)` above and below the hunks; its comment claims the bar stays off the row. Both users, the inspector (`graph_inspector.dart` ~5956) and the Undo Timeline (`undo_timeline/operation_changes_model.dart` ~1294, ~1320), go through it.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- read only: the horizontal bar sits at bottom 0 and is `ZsMetrics.scrollGutter` high.
- `app/lib/src/features/graph/graph_inspector.dart` -- `GraphInspector` (95–104) → `_GraphInspectorState` (2026) → `_Panel` (2151) → `_PanelIsland` (2200) → `_PanelSplit` (2271) → `_PanelTop` (2333, builds `_Chips` at 2389) → `_Chips` (4563) → `_BookmarkState` (4612–4639, reads `ref.synced`).
- `app/lib/src/features/bookmarks/bookmark_row_tile.dart` -- reuse the public `bookmarkStateShort` (329) and `bookmarkStateLong` (344); `_RowState` (551–575) holds the colour switch.
- `app/lib/src/features/bookmarks/list_model.dart` -- read only: `bookmarkRowState` (704–790) is the rule; `ListModel.rows`.
- `app/lib/src/features/home/project_graph_host.dart` (114) -- builds `GraphInspector`; `scope.bookmarks` is the `ListModel`, read per operation whether or not the panel is open.
- `app/lib/src/features/shell/floating_shell.dart` -- `didUpdateWidget` (205–211) closes the preview on a changed `inspectorOwner`; `_BottomSlot` (769–803); `_CalmGroup`; doc of `inspectorOwner` (156–159).
- `app/lib/src/features/shell/shell_controller.dart` -- `closeFlyout()` (243) keeps the pin and releases the calm hold; `shownFlyout`.
- `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart` -- `ZsMenuPanelController` `_enter` (509), `_hover` (557), `_type` (574), `_moveKey` (617); the panel's `MouseRegion` (741); the rows' `MouseRegion` in `_RowSemantics` (~1288).
- `app/lib/src/features/graph/graph_count.dart` -- `_CountLabel`. Pattern to reuse: `NumberFormat.decimalPattern(strings.localeName)` in `graph_search_field.dart` (~2210).
- `app/lib/l10n/app_en.arb` -- `graphCountFiltered`, `graphCountTooltip`, `inspectorBookmarkLocal` (857); `flutter gen-l10n` in `app/` regenerates, the generated files are committed.
- `app/widgetbook/folders/graph.dart` (1116, 3121) -- builds `GraphInspector`; demo bookmark source in `widgetbook/folders/bookmarks.dart` (~102, ~346).
- Design system, under `_bmad-output/implementation-artifacts/design_system/` -- `ui_kits/desktop/kit.css` (93, `.zk-rt-leaf`), `components/graph/BookmarkChip.prompt.md` and `.d.ts`, `components/actions/AtPill.prompt.md` (8), `readme.md`.
- Tests -- `app/test/features/graph/{inspector_diff_view,graph_inspector,graph_view_controls,graph_real_repo}_test.dart`, `app/test/features/shell/floating_shell_test.dart` (preview test ~646, `_Rig` ~903), `app/test/features/home/{home_page,project_graph_host}_test.dart` (preview across a switch: `home_page_test.dart` ~471), `app/test/helpers/fake_bookmark_list.dart` (`FakeBookmarkListSource`, `BookmarkRig`, `localRow`, `remoteRow`), `packages/zanshin_ui/test/controls/{zs_select,zs_menu_anchor}_test.dart` (~194, ~209).

## Tasks & Acceptance

**Execution:** (each with its failing test first)
- [x] `app/lib/src/features/graph/inspector_diff_view.dart` -- make the space below the hunks the scroll gutter's height, for every diff; keep 4 above; correct the comment -- the bar lies inside that space.
- [x] `app/lib/src/features/bookmarks/bookmark_row_tile.dart` -- move the state's colour switch into one shared function -- the panel and the chip cannot drift apart.
- [x] `app/lib/src/features/bookmarks/bookmark_chip_state.dart` (new) -- `BookmarkChipState(model, name)` shows the panel's short mark, colour and spoken sentence for the local row of that name; "local" without a tracked remote; nothing without a row.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- take an optional builder for a local bookmark's state and hand it down to `_Chips`; `_BookmarkState` keeps "remote" and "conflicted" only.
- [x] `app/lib/src/features/home/project_graph_host.dart` -- hand in `BookmarkChipState` with `scope.bookmarks`.
- [x] `app/lib/src/features/shell/floating_shell.dart` -- on a changed owner also close the flyout and drop the kept one, without an exit; fade the pill while the flyout is open, as calm does, and take it out of focus and semantics for that time only; leave the toast branch alone; update the docs.
- [x] `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart` -- after a key move, ignore pointer enters and hovers at the position where the pointer rests; the first event at another position gives the highlight back to the row under it.
- [x] `app/lib/src/features/graph/graph_count.dart`, `app/lib/l10n/app_en.arb` and generated files -- format the count, "x of y" and the tooltip with separators; correct the description of `inspectorBookmarkLocal`.
- [x] `app/widgetbook/folders/graph.dart` -- give the inspector's demo a bookmark state, so the catalogue shows it.
- [x] tests listed in the Code Map -- cover every row of the matrix; change existing expectations only where this plan changes the behaviour.
- [x] design system files listed in the Code Map -- `box-sizing:border-box` on `.zk-rt-leaf`; the chip's states and their rule; the pill goes while the flyout is open; a dated line in the readme's Sync section.

**Acceptance Criteria:**
- R5: WHEN a diff that scrolls sideways is at its end, in the inspector or the Undo Timeline, the bottom scroll bar shall cover no part of the last row.
- R5: WHEN the inspector shows a local bookmark, its chip shall show the state, mark and spoken words the Bookmarks panel uses for it, and ✓ only in sync with a tracked remote.
- R5: WHILE a bookmark has no tracked remote, its chip shall read "local".
- R19: WHEN the window switches or closes its project, an open flyout shall close and its calm hold shall end; the pin and the panel's width shall stay.
- R6: WHEN a key scrolls a menu under a resting pointer, the highlight shall stay on the key's row until the pointer moves.
- R19: WHILE the flyout is open, the "Working copy" pill shall be faded out and take no click, no Tab and no VoiceOver focus, and a toast in its slot shall stay readable and usable above the flyout.
- R19: WHEN the top bar counts 1,000 changes or more, the count, "x of y" and the tooltip shall have thousands separators.
- R19: WHEN the UI kit's Bookmarks or Tags panel shows its rows, each row shall end inside the panel with its sync state and tag glyph visible.
- R19: The repo's design system shall say which states the chip shows and that the pill goes while the flyout is open.

## Implementation Notes

- If the pill has focus when the flyout opens, the shell takes it: left to Flutter it could go to the inspector, which keeps Esc for itself.
- The catalogue's fake search source also serves the demo's bookmark list, so the search demos list a `dev@origin` row.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 35 findings — high 0, medium 2, low 28, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) a key move leaves `_subTimer` running, so a pointer's pending aim or hover delay acts after the key — true, within the delay of a few hundred milliseconds; older than this change, but against the same rule. A key move now cancels the timer and closes an open submenu.
  - `[medium]` `[patch]` (blind) a wheel or trackpad scroll after a key move leaves the highlight on a row out of view — true and new with `_restingAt`. A scroll by hand now ends the resting state.
  - `[low]` `[reject]` (blind) a menu opened by key over a resting pointer loses its first highlight — true, but as before this change, and criterion 4 is about a key that scrolls an open list. A select opens with the chosen row over its trigger, a menu beside its button, so the pointer rarely rests on another row; the fix needs an opening state.
  - `[low]` `[reject]` (blind) a 6 point gap after the name while the state is unknown — true; it shows until the list is read, and the chip then grows anyway. The fix moves the spacing into two widgets.
  - `[low]` `[reject]` (blind) the chip keeps the last state after a failed or refused read — true, and what the criterion asks: the panel shows the same rows then. The graph's notice tells the user.
  - `[low]` `[patch]` (blind) "divergent" is not documented; `*`, "divergent" and the conflict fallback have no chip test — documented, and added to the chip test.
  - `[low]` `[patch]` (blind) the prompt lists states the design system's component cannot draw, and old spoken words — the prompt now names the states only the app draws and the app's words.
  - `[low]` `[patch]` (blind) `AtPill.prompt.md` reads as if the pill left the Tab order during calm scrolling — reworded: only the flyout does that.
  - `[low]` `[reject]` (blind) `shownPanel` keeps an unpinned panel of the old project for its exit — true, but only for a switch within the exit's fraction of a second after an unpin; older than this change, and the story leaves the pin alone.
  - `[low]` `[reject]` (blind) focus inside the flyout is not moved when a switch removes it — the flyout is already closed, so Esc has nothing to close there; every focused control of the old project loses focus the same way.
  - `[low]` `[reject]` (blind) the pill does not get its focus back after the flyout closed — true; the criterion asks only that the pill returns. Restoring needs more focus state for a pill focused just when the flyout opens.
  - `[low]` `[reject]` (blind) `bookmarkState` is optional, so a caller can forget it — the app has one caller, and `project_graph_host_test.dart` fails without it there; the profile scene needs no state.
  - `[false]` `[reject]` (blind) the builder is handed through five private widgets — no harm named; the inspector hands its other values down the same way.
  - `[low]` `[patch]` (blind) the catalogue's fake adds `origin` rows its doc does not mention — the doc says it now. The added row in the search demos is wanted: jj lists it too.
  - `[low]` `[patch]` (blind) `tabReachesPill` can loop forever — capped, with a message.
  - `[low]` `[reject]` (blind) the number format is written in four places — one library call each, as in the existing code; a shared helper is a refactoring of its own.
  - `[low]` `[patch]` (blind) no reason is left for the 4 points above the first row — the comment says it again.
  - `[low]` `[patch]` (blind) the readme's entry leaves out the rows' height, the separators and the diff's end — added.
  - `[medium]` `[patch]` (edge) wheel or trackpad scroll after a key move — same entry as the blind row.
  - `[low]` `[reject]` (edge) a pointer moved with the button held, then a key: `_pointer` is the older position — needs a key press in the middle of a press–drag–release.
  - `[low]` `[reject]` (edge) the chip keeps the old operation's mark while the read is pending or failed — as the blind row on the failed read.
  - `[low]` `[reject]` (edge) 6 points of extra space without a state — as the blind row.
  - `[low]` `[reject]` (edge) `shownPanel` across an owner change — as the blind row.
  - `[low]` `[patch]` (edge) a purely local bookmark on a divergent change reads "divergent", not "local" — true, by the panel's rule, which the criterion and Ralph's decision name as the chip's rule; documented and tested.
  - `[low]` `[patch]` (verification gap) no test for `_enterPanel`, a pointer resting beside the rows since the menu opened — test added.
  - `[low]` `[patch]` (verification gap) no test for a bookmark conflicted in the list only — added to the chip test.
  - `[low]` `[patch]` (verification gap) no test for the panel's conflict glyph and colour — test added.
  - `[low]` `[patch]` (verification gap) no test that the focused pill keeps its focus during calm scrolling — test added.
  - `[low]` `[patch]` (intent) "local" and "the panel's state" conflict for a divergent change — as the edge row.
  - `[false]` `[reject]` (intent) a phase without a state the intent does not describe — the state is not known then; any mark would be a guess, which the criterion forbids for ✓.
  - `[false]` `[reject]` (intent) the chip shows "local", VoiceOver says "local only" — the panel's words, as asked.
  - `[false]` `[reject]` (intent) diffs that do not scroll sideways get the space too — planned: no diff changes its height when a line gets too long.
  - `[low]` `[patch]` (intent) the design system's component does not draw every listed state — as the blind row.
  - `[low]` `[patch]` (intent) `AtPill.prompt.md` is ambiguous — as the blind row.
  - `[false]` `[reject]` (intent) tests mount the shared diff view, not the Undo Timeline, and stand-ins for pill and toast — both views use `InspectorDiffView` without a layer of their own around the last row, and the shell's slot, not its content, does the fade and the exclusion.

## Design Notes

**Chip.** A row of the Bookmarks panel and a `ref` in the graph differ in what they know: only the list has the tracked remote's counts. So the state comes from the bookmarks model, not from `ref.synced`. The builder keeps the layer rule; `project_graph_host.dart` already knows both features:

```dart
GraphInspector(
  model: scope.inspector,
  bookmarkState: (name) => BookmarkChipState(model: scope.bookmarks, name: name),
)
```

`BookmarkChipState` listens to the model and takes `rows.where((r) => r.remote == null && r.bookmark.name == name).firstOrNull`.

**Menu.** Two fields: the latest pointer position seen, and the position at the last key move. The three key-move places set the second from the first. Enter events from a scroll carry the resting position, so they are ignored. The pointer may enter the panel beside a row (padding, separator), so the panel's own enter records the position too. After a scroll the pointer's first move may stay inside the row under it, where no enter comes: the row then needs a hover handler for that one case. The select's press–drag–release gets enter events without hovers, and the highlight a menu opens with must behave as before. A key move cancels a pending submenu timer and closes an open submenu, and a scroll by hand ends the resting state (both from the review).

**Flyout on a project change.** No exit animation, like the preview: its content belongs to models that are disposed with the project.

**Pill.** Only the flyout excludes focus and semantics. A calm phase comes and goes with every scroll and must not drop the focus.

## Verification

**Commands:**
- `cargo make test-app <path>` for `test/features/graph`, `test/features/shell`, `test/features/bookmarks`, `test/features/home`, `test/features/undo_timeline`, `test/features/sync`, `test/widgetbook`, `test/architecture`, `test/l10n` -- expected: pass
- `flutter test` in `packages/zanshin_ui` -- expected: pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed .` in `app` and `packages/zanshin_ui` -- expected: no change

**Manual checks (if no CLI):**
- Open `ui_kits/desktop/index.html` with the Bookmarks panel, then the Tags panel: every row ends inside the panel, the sync state and the tag glyph are visible.

### Verification notes

**Witnesses** (each test and the failure seen without its change)

- Diff end, `inspector_diff_view_test.dart`, six tests (unified, side by side together and apart; bounded and unbounded): bounded `Expected: ≤ 285.0 Actual: 295.0`, unbounded `Expected: ≤ 752.0 Actual: 762.0`.
- Chip, `project_graph_host_test.dart`, "the inspector's bookmark chips show the Bookmarks panel's states once the list is read…": `Expected: (, null, ) Actual: (local, Color…, local)`, "the list is not read yet". In a second run, with the old `ref.synced` rule put back and that first assertion left out, the comparison of all states failed: `up`, `down`, `both` and `fresh` read `local` instead of `↑2`, `↓1`, `↕` and `↑`; `solo` and `unlisted` read `✓` instead of `local` and nothing.
- Chip against a real worker, `graph_real_repo_test.dart`, "a bookmark jj calls synced because no remote tracks it reads "local" on its chip, never ✓": `Found 0 widgets with text "local"`, with the old `ref.synced` rule put back for one run.
- Flyout, `floating_shell_test.dart`, "a new owner takes an open flyout / a flyout that plays its exit away at once…": both `Expected: no matching candidates Actual: Found 1 widget with type "PinnedPanel"`.
- Flyout, `home_page_test.dart`, "a switch to another project with the flyout open…": `Expected: no matching candidates Actual: Found 1 widget`.
- Menu, `zs_menu_anchor_test.dart`, End, ↑ and typeahead with a resting pointer: `Expected: true Actual: <false> the pointer rests`.
- Menu, `zs_menu_anchor_test.dart`, "a key moves the highlight off the row under the pointer without a scroll; a move in that row takes it back": `Expected: true Actual: <false>`.
- Menu, `zs_select_test.dart`, "End with the mouse resting on the list…": `missing flags: isSelected` on "remote-39".
- Pill, `floating_shell_test.dart`, "the @ pill goes while the flyout is open…": fade `Expected: <0> Actual: <1.0>`; without the semantics exclusion `Found 1 SemanticsNode with label "Working copy"`; without the focus exclusion Tab reached it, `Expected: <false> Actual: <true>`. Its click assertion was not seen red on its own.
- Pill, `floating_shell_test.dart`, "a flyout that opens while the @ pill has focus closes on Esc…": `Expected: (false, 0) Actual: (true, 1)`, with the focus exclusion but without moving the focus. Seen before that code moved into `_ShellView`; green after the move.
- Count, `graph_view_controls_test.dart`: `'1,502 of 20,000'` against `'1502 of 20000'`, `'1,502 changes'` against `'1502 changes'` (total known and unknown), `'999 of 1,000'` against `'999 of 1000'`. The first case now uses 12,502 and was seen only green with that number.

After the review:

- Menu, `zs_menu_anchor_test.dart`, "after End under a resting pointer a wheel / trackpad scroll gives the highlight to the row it brings under the pointer": both `Expected: true Actual: <false>`. Their second half, a move inside the row after a scroll too short to change the row, failed the same way with `_restingAt = null` in place of `Offset.infinite`.
- Menu, `zs_menu_anchor_test.dart`, "End keeps the highlight on the last row where the mouse rested on a header before the menu opened": `Expected: true Actual: <false>`, with the recording taken out of `_enterPanel` for one run.
- Menu, `zs_menu_anchor_test.dart`, "… closes the open submenu and ends the wait of a pointer that aims at it": ↑ `Expected: true Actual: <false>`; Home, End and typeahead `Expected: no matching candidates Actual: Found 1 widget with text "Change id"`. ↓ is a guard: it moves to the row the pointer crossed.
- Menu, `zs_menu_anchor_test.dart`, "… ends the wait for the submenu of the row under the pointer", ↑ ↓ Home End and typeahead: `Found 1 widget with text "Change id"`.
- Chip, `project_graph_host_test.dart`, the three states added to "the inspector's bookmark chips show…", each with its part of `BookmarkChipState` changed for one run: without the fallback `torn` (conflicted in the list only) had no word instead of `conflicted`; with "differs" treated as local `other` read `local` instead of `*`; with "divergent" treated as local `twin` read `local` instead of `divergent`.
- Panel, `list_rail_item_test.dart`, "a conflicted row shows the conflict glyph in the conflict colour": the glyph had `--text-dim` instead of `--conflict`, with the `conflicted` arm taken out of `bookmarkStateColor` for one run.
- Pill, `floating_shell_test.dart`, "during calm scrolling the faded @ pill keeps its focus and stays in the semantics": with calm in the focus exclusion `Expected: true Actual: <false>`; with calm in the semantics exclusion `Found 0 SemanticsNodes with label "Working copy, below"`. It uses the app's `AtPill`: the stand-in's button lies inside an island, which drops its semantics at opacity 0 by itself.
- Pill, `floating_shell_test.dart`, `tabReachesPill` now stops after 50 Tabs with a message; the cap itself was not seen to fail.

Guards, not witnesses (green without the change too): closing the project with the flyout open (`home_page_test.dart`); a toast above the open flyout and its button (`floating_shell_test.dart`). The count case 999 of 999 did not finish in the red run, which hung after the first failure and was stopped.

No test covers the UI kit and the design system text; the UI kit was measured by hand, see below.

**Checks**

- `cargo make test-app` on `test/features/{graph,shell,bookmarks,home,undo_timeline,sync,notifications}`, `test/widgetbook`, `test/architecture`, `test/l10n`: 2971 passed.
- `flutter test` in `packages/zanshin_ui`: 598 passed.
- `cargo make --allow-private test-dart-analyze` and `test-ui-analyze`: 0 findings each.
- `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_ui`: no change.
- The full gate and coverage were not run (gate rule).
- After the review's patches, all of the plan's commands again: `cargo make test-app` on `test/features/{graph,shell,bookmarks,home,undo_timeline,sync}`, `test/widgetbook`, `test/architecture`, `test/l10n` 2949 passed; `flutter test` in `packages/zanshin_ui` 611 passed; both analyze steps 0 findings; `dart format` in both packages no change.

**UI kit by hand** (`ui_kits/desktop/index.html`, 1440 × 900): the Bookmarks and Tags rows end at 369 in a panel that ends at 376 (Bookmarks rows before: 399 to 413); sync states and the tag glyph end at 361 or earlier. The rows are now 40 high (before: 48).

**Catalogue by eye** (Marionette, Floating shell / Controls and Inspector / Wide):

- Chips read "local" on bookmarks without a tracked remote and a green ↑2 on an out-of-sync one; the card keeps its `*`.
- The diff scrolled to its end shows its last row above the horizontal bar.
- The pill goes when the flyout opens and comes back when it closes. For this the width knob started at 1000 for one run; it is back at 1440.
- Not seen in the running catalogue, covered by tests only: ✓, ↓, ↕ and the never-pushed ↑ on a chip, the menu under a resting pointer (Marionette cannot hover), the flyout across projects, the toast above the flyout, a count of 1,000 or more.
- The chips were not compared with the design system's rendered card.

## Auto Run Result

Status: built

**Summary.** The seven flaws are fixed and the design system follows. A diff keeps the scroll bar's gutter free below its last row. The inspector's chip of a local bookmark shows the Bookmarks panel's state, mark, colour and spoken words, and "local" without a tracked remote. An open flyout closes at once when the project switches or closes; the pin and the width stay. In a menu, a resting pointer no longer takes the highlight from a key; a pointer move or a scroll by hand gives it back. The "Working copy" pill fades out while the flyout is open and takes no click, no Tab and no VoiceOver focus. The top bar's count, "x of y" and tooltip have thousands separators. The UI kit's Bookmarks and Tags rows end inside their panel.

**Files changed.**
- `app/lib/src/features/graph/inspector_diff_view.dart` — the space below the last row.
- `app/lib/src/features/bookmarks/bookmark_chip_state.dart` (new), `bookmark_row_tile.dart` — the chip's state; the state's colour in one shared function.
- `app/lib/src/features/graph/graph_inspector.dart`, `app/lib/src/features/home/project_graph_host.dart` — the builder for a local bookmark's state, and its wiring.
- `app/lib/src/features/shell/floating_shell.dart` — the flyout closes with its project; the pill goes while the flyout is open.
- `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart` — the resting pointer, the scroll by hand, the pending submenu timer.
- `app/lib/src/features/graph/graph_count.dart`, `app/lib/l10n/*` — thousands separators.
- `app/widgetbook/folders/graph.dart`, `app/widgetbook/graph/fake_graph_search_source.dart` — chip states in the catalogue.
- Design system: `ui_kits/desktop/kit.css`, `BookmarkChip.prompt.md` / `.d.ts`, `AtPill.prompt.md`, `readme.md`. Not published.
- Tests: `inspector_diff_view`, `project_graph_host`, `graph_real_repo`, `graph_inspector`, `graph_view_controls`, `list_rail_item`, `floating_shell`, `home_page`, `zs_menu_anchor`, `zs_select`.

**Review.** 35 findings from four lenses: 2 medium, 28 low, 5 false. Patched entries: 1 medium (a wheel or trackpad scroll after a key move left the highlight out of view) and 11 low (the pending submenu timer, four missing tests, the capped Tab loop, two comments, three design system texts). Deferred: none from the review. Rejected, each with its reason in the triage log: a menu opened by key over a resting pointer, the 6 point gap of a chip without a state, the chip's last state after a failed read, an unpinned panel's exit across a switch, focus inside a removed flyout, focus back on the pill, the optional builder, the builder's way through private widgets, the repeated number format, a key during a held drag, and four remarks of the intent audit that the criteria settle.

**Follow-up review:** not recommended. Patched: 0 high, 1 medium, 11 low.

**Verification.** The plan's targeted checks pass: 2949 app tests, 611 tests of `packages/zanshin_ui`, both analyze steps without a finding, format without a change. The UI kit was looked at and measured in the browser. The full gate and coverage were not run (gate rule). Witnesses and checks are listed under "Verification notes".

**Deferred outside the review.** `graph_view_controls_test.dart` hangs after a failing test; see `deferred:`.

**Residual risks.** The menu's highlight was tried in widget tests only, not with a real mouse and trackpad. A purely local bookmark on a divergent change reads "divergent", as in the Bookmarks panel, not "local".

**Changed after the story (Ralph, 2026-12-08).** Ralph tried the menu's highlight with a real trackpad. A scroll by hand after a key move gave the highlight to the row under the pointer, a rule the review had added, and it felt wrong. A native menu (the font menu in TextEdit) ignores the wheel and the trackpad after a key move until the pointer moves. The menu now does the same, and a key move stops a list that still rolls after a fling. Witnesses in `zs_menu_anchor_test.dart`, each seen failing before the change:
- "after End a wheel / trackpad scroll does nothing until the resting pointer moves, as in a native menu": both `Expected: 'Item 24' Actual: 'Item 14'`.
- "a key move stops a list that still rolls after a trackpad fling, so its row stays in view": `Expected: 'Item 13' Actual: 'Item 32'`, also with only the `jumpTo` in `_revealRow` taken out.
