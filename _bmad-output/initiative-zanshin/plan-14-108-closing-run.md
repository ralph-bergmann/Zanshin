---
title: 'Story 14.108 closing run: lists that close, a file menu from the keyboard, foldable groups in the ignore dialog'
type: feature
ticket: ''
created: '2026-12-14'
status: built
baseline_revision: 'd59ccce09046937d9281f8363f252739b5c6c157'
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
  - .claude/skills/design-artifacts/SKILL.md
warnings: [multiple-goals, oversized]
deferred:
  - summary: >-
      VoiceOver's "Show menu" does not open the menu of a row in the inspector's file list.
    evidence: |-
      The rows have a GestureDetector with onSecondaryTapUp and no semantic action. The chips, the cards and the
      bookmark rows offer CustomSemanticsAction(cardShowMenu). The gap is older than this run, which added only the
      two keys that the item names. Found by reading, not with VoiceOver.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:6684
    severity: low
    resolved: >-
      2026-12-14 — covered: Story 14.111, item 5.
  - summary: >-
      No menu in the app opens with ⌃↩, the Mac's own key for a context menu since macOS 15.
    evidence: |-
      Cards, bookmark rows, chips and now the file list take the context-menu key and ⇧F10. Mac keyboards have no
      context-menu key. No handler for ⌃↩ exists in app/lib or packages. The gap is older than this run and concerns
      every menu. That macOS uses ⌃↩ is from memory, not checked on this Mac.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:5456, app/lib/src/features/bookmarks/bookmark_row_tile.dart:296,
      app/lib/src/features/graph/graph_view.dart:349
    severity: low
    resolved: >-
      2026-12-14 — covered: Story 14.111, item 6.
---

<intent-contract>

## Intent

**Problem:** Three items are left after Story 14.108.
1. In the design system, the open list of a `MenuButton` or a `SplitButton` inside a dialog does not close on a click beside it in that dialog: both listen for `mousedown` on the document in the bubble phase, and `Dialog` and `ConfirmDialog` stop the press before it gets there.
2. The menu of a row in the inspector's file list does not open from the keyboard, so "Ignore…", "Reveal in Finder" and "Copy relative path" need a mouse.
3. In the ignore dialog, a rule that matches many files (`*.g.dart`) loses the overview: the list is at most 150 high, the heading of the committed group is far below the visible part, and the clicked file stands somewhere in its group.

**Approach:** 1: listen in the capture phase, as `Select.jsx` does. 2: the context-menu key and ⇧F10 open the current row's menu. 3: foldable groups in the list of matched files, as Ralph decided on 2026-12-14.

## Boundaries & Constraints

**Always:**
- Decided by Ralph for item 3:
  - Each group of matched files can be folded and unfolded. Its heading keeps the checkbox for all its files and the count of checked files ("1 of 312"), also while folded. The fold control and the checkbox are separate controls.
  - If all groups fit into the list without scrolling, they start unfolded, else folded.
  - Unfolded, the file the menu was opened on stands first in its group. The other files keep their order.
  - When the rule changes and with it the list, the start state is computed again. While the same rule's files are only read again, the user's folding stays.
  - Every matched file is still listed with its checkbox. The warning for checked committed files and the note for unchecked files show also while the groups are folded.
  - The fold control works with the keyboard and VoiceOver as the existing disclosures of the app's kit do: reuse `ZsDisclosure`, no new control.
- Change Story 14.108's code only as far as an item needs.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Edit files with Edit/Write, never with sed, perl, python or heredocs through Bash, and use no inline scripts (`python -c`, `node -e`). Run every command in the foreground.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No search field in the list. No change to `ZsDisclosure` or another kit control. No publishing to claude.ai. No change to Story 14.108's plan or ticket files. No git commit by the implementer.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | DS list in a dialog | `MenuButton` / `SplitButton` open in a `ConfirmDialog`, press on the dialog's title | Only the list closes; the dialog stays, `onCancel` does not run | — |
| 2a | Keyboard menu, file | A file row is current, context-menu key or ⇧F10 | The row's menu opens below the row with the rows a right-click shows; Esc closes it and the list has the focus again | — |
| 2b | Keyboard menu, folder | Tree, a folder row is current | The folder's menu; the folder stays current | — |
| 2c | Row scrolled away | The current row is outside the visible part | The row scrolls into view, the menu opens at it | — |
| 2d | Other keys | F10 without ⇧, ⇧F10 with ⌘ / ⌥ / ⌃ | Nothing opens | — |
| 3a | All groups fit | 2 groups, 3 files | Both unfolded; no scrolling | — |
| 3b | They do not fit | 312 new and 40 committed files | Both folded; both headings with checkbox and count are visible | — |
| 3c | Clicked file | It sorts in the middle of its group | It is the first row under its heading; the others keep their order | — |
| 3d | Folded, committed file checked | The committed group's checkbox or a file is checked, then folded | Warning, warn tone and count stay | — |
| 3e | Folded, a file unchecked | — | "jj keeps tracking the files without a check, despite the rule." shows | — |
| 3f | Files read again | Same rule, `@` changed, the user had folded or unfolded a group | The folding stays, also when the new list would fit differently, and also for a group the user did not touch | — |
| 3g | Rule changes with the list | The user had unfolded a group | The start state is computed for the new list | A read that fails or a blank rule shows no list; the next list starts afresh |
| 3h | The place changes, the matched files do not | The user had unfolded a group | The folding stays | — |

</intent-contract>

## Code Map

- `_bmad-output/implementation-artifacts/design_system/components/actions/MenuButton.jsx:31-36`, `SplitButton.jsx:22-27` -- the listeners. Pattern and comment: `components/forms/Select.jsx:58-61`.
- `_bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- compiled blocks and `sourceHashes` of both. SKILL.md section E says how to update and check it (`bundle_check.js`, `DS_FIX`, `bundle_receive.ts`); `packages/zanshin_ui/test/design/ds_bundle_test.dart` compares the hashes.
- `.claude/skills/design-artifacts/render_check.js:114-123` -- the check "Select in a dialog", to repeat for the two buttons; the header comment (line 2) and SKILL.md (section E: what it checks, and N = 251) name what it covers.
- `app/lib/src/features/graph/graph_inspector.dart`
  - `_MenuTabStop` (5458) -- the chips' two shortcuts. Take both activators into one private `_menuKeys` list, used here and in the file list (as `bookmark_row_tile.dart:295` has for its rows; that file is in another feature, leave it).
  - `_ChangesController.openMenu` (5945) -- focuses the list, makes the row current, reads the disk state, opens the menu at a position in the list's coordinates. Reuse it.
  - `_ChangesController.onKey` (5958) -- key groups tried in order, null = not mine. Add a group for the menu keys. Open on the key down only; a repeat is handled and does nothing. Without `model.files` the key is ignored.
  - `rowKey(keyOf(row))` -- the row's GlobalKey; all rows are always built (a `Column` in a `SingleChildScrollView`). `list` is the key of the menu's anchor. Anchor the menu at the row's bottom left, after bringing the row into view (`Scrollable.ensureVisible` with both `keepVisible…` policies jumps at once).
  - `_Changes`' doc comment (5797) lists the list's keys.
- `app/lib/src/features/graph/ignore_flow.dart` -- `IgnoreDialogModel`: `_follow` (314) stores the files of a read, with `_shown` the (place, rule) they belong to; `_reread` runs for the same rule; `fresh` / `committed` keep `_files`' order.
- `app/lib/src/features/graph/ignore_dialog.dart` -- `_Files` (441, `_maxHeight` 150, rows `24 + rowStep`, lazy `ListView`), `_GroupRow` (503), `_FileRow`, `_CheckRow`.
- `packages/zanshin_ui/lib/src/controls/zs_disclosure.dart` -- header at least 30 high, `label`, `meta`, `open`, `onToggle`, `identifier`; Space toggles, → opens, ← closes, ↩ runs the dialog's default button.
- `app/test/features/graph/ignore_dialog_test.dart` -- helpers `_checks`, `_box`, `_id`, `overGraph`, `_Matches`, `_Repo` (real worker). "only the rows in view are built…" must unfold the group first.
- `app/test/features/graph/graph_inspector_test.dart` -- group with `files()`, `rightClick`, `choose`, `settle` (9240-9300); the keyboard helper for chips at 10884.
- `app/widgetbook/folders/graph.dart:494-514` use cases, `:3370-3462` `_Ignore` / `_IgnoreModel`; `app/test/widgetbook/catalogue_smoke_test.dart:541-557`.
- Design system texts: `components/controls/ConfirmDialog.prompt.md` ("Stop tracking"), `components/controls/ignore-dialog.card.html`, `components/content/FileRow.prompt.md` (Keyboard), `components/actions/MenuButton.prompt.md`, `SplitButton.prompt.md`, `readme.md` (Sync section, last dated line).

## Tasks & Acceptance

**Execution:**
- [x] `.claude/skills/design-artifacts/render_check.js` -- add the checks for `MenuButton` and `SplitButton` in a `ConfirmDialog`; run them against the old bundle and see them fail -- witness of item 1
- [x] `MenuButton.jsx`, `SplitButton.jsx`, `_ds_bundle.js` -- capture phase; blocks and hashes in step -- item 1
- [x] `app/test/features/graph/graph_inspector_test.dart`, `ignore_dialog_test.dart` -- rows 2a-2d, and one test on the real worker that opens the ignore dialog from the keyboard alone -- witnesses of item 2
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- the menu keys of the file list -- item 2
- [x] `app/test/features/graph/ignore_dialog_test.dart` -- rows 3a-3h, the keys and the semantics of the fold control -- witnesses of item 3
- [x] `app/lib/src/features/graph/ignore_flow.dart`, `ignore_dialog.dart` -- the clicked file first, the folding, the headings -- item 3
- [x] `app/widgetbook/folders/graph.dart`, `app/test/widgetbook/catalogue_smoke_test.dart` -- use case "Several hundred files" with its smoke line -- item 3
- [x] Design system texts and `ignore-dialog.card.html` -- describe all three; the card shows the groups with `Disclosure` and gets an example with several hundred files -- items 1-3
- [x] This plan -- tick the tasks, fill `## Implementation Notes`, and under `## Verification` the witnesses with the failure seen and every check with its outcome

**Acceptance Criteria:**
- 2: WHEN the context-menu key or ⇧F10 is pressed in the inspector's file list on `@`, the menu shall hold "Ignore…", and choosing it with the keyboard shall open the ignore dialog for the current row.
- 3: The heading of each group shall be a checkbox "Stop tracking all: New in @" and, beside it, a button "New in @" with the value "1 of 312", expanded or collapsed for VoiceOver.
- 3: WHEN the fold control is clicked or gets Space, → or ←, the group shall fold or unfold and no check shall change; WHEN the checkbox is clicked, no group shall fold or unfold.
- 3: WHILE a group with 20000 files is unfolded, the list shall build only the rows in view.
- 1-3: The design system's texts and the card shall say what the components and the app do.

## Implementation Notes

- **Item 1:** `MenuButton.jsx` and `SplitButton.jsx` listen for `mousedown` in the capture phase. Their blocks and source hashes in `_ds_bundle.js` are in step. `render_check.js` has the same checks for both buttons as for `Select`, each in a `ConfirmDialog` and in a `Dialog`, so N is 261.
- **Item 2:** the new key group `_menuKey` in `_ChangesController` opens the menu at the row's bottom left. It opens only while the menu is closed. The keys of the open menu also arrive at the list, and without this condition the menu would open a second time. It also opens while a row's checkbox has the focus; Esc then gives the focus back to the checkbox.
- **Item 3:** `IgnoreDialogModel` keeps the user's folding per group and the size of the rule's first list. The dialog compares that size with the 150 the list may have.
- The group's heading row no longer toggles the checks on a click beside the checkbox, because its title now folds the group. `_CheckRow` had only the file rows left as a user and is now part of `_FileRow`.
- With two new and two committed files the list needs 156 and does not fit, so the groups start folded. The card's and the catalogue's example with a committed file show this.
- **Added to the plan's layout:** the disclosure ends 6 before the list's right edge. In the catalogue the scroll bar touched the count; with the disclosure's own padding of 8 the count now stays out of `--scroll-gutter` (14).
- `SKILL.md` section E names the new checks and N = 261.
- The workflow's main run applied the review's patches itself. The implementation subagent can only be continued in the background, and this run must not wait for background work.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass
- verdicts: 37 findings — high 0, medium 1, low 30, false 6, maybe-false 0
- findings, blind-hunter:
  - `[low]` `[defer]` VoiceOver cannot open the file list's menu — true, the rows have no semantic action; older than this run, the item names the two keys only.
  - `[low]` `[reject]` Two new and two committed files start folded, they fitted before — true (156 of 150). It follows from Ralph's rule and the height of the kit's disclosure. A higher list or an exception for small lists is a new rule.
  - `[low]` `[reject]` Unfolding a group at the list's bottom edge shows nothing new — true, the files come below the visible part. The kit's other disclosures do not scroll either. It needs new scrolling code, and the files are one scroll away.
  - `[low]` `[reject]` The headings scroll away in a long unfolded group — true. The decision answers this with folding; pinned headings are a feature nobody asked for.
  - `[false]` `[reject]` "Clicked first" does not work for a folder — the decision speaks of the file the menu was opened on. A folder is no row in the list.
  - `[low]` `[patch]` No test checks the fit limit or a density with higher rows — new test with six sizes around the limit, two of them at `comfy`.
  - `[low]` `[patch]` The card and the catalogue list the wrong files for `/build/` — both now list the files in `build/jobs/` too.
  - `[low]` `[patch]` The card resets the folding on every choice — it now resets only when the files differ.
  - `[low]` `[patch]` The card and the catalogue show the example in different orders — the card now has jj's order after the clicked file.
  - `[low]` `[reject]` No catalogue use case shows an unfolded "Committed" group — true; one click in either use case shows it.
  - `[low]` `[patch]` "In a dialog or a sheet" is checked only for `ConfirmDialog` — `render_check.js` runs the three controls in a `Dialog` too.
  - `[false]` `[reject]` A second press on the opener could close the list and open it again — the listener skips presses inside the control, as before; only the phase changed.
  - `[false]` `[reject]` The desktop UI kit does not have the new keys — the kit's file list has none of the list keys `FileRow.prompt.md` describes; the text says what the app does.
  - `[low]` `[patch]` The comment of the test helper `folding()` gives a wrong reason — corrected.
  - `[low]` `[patch]` The test helper `_many(0, …)` still returns a new file — it returns none now, and the filter at its caller is gone.
  - `[low]` `[reject]` Two branches of `_menuKey` have no test — true; read, both are right. Without project files the key is ignored as ⌘C is, and the pending row comes from the same `currentOf` that all keys of the list use.
  - `[low]` `[reject]` The menu keys are defined in three places and differ in the graph — true and older; the other two are in other features and outside the items.
  - `[low]` `[defer]` ⌃↩, the Mac's key for a context menu, is missing — no menu of the app has it.
- findings, edge-case-hunter:
  - `[medium]` `[patch]` The menu key does nothing while a row's checkbox has the focus — confirmed by a red test. The condition is now that the menu is closed.
  - `[low]` `[reject]` Without room below, the menu covers the current row — true; a right-click's menu is moved up in the same way. Opening above the row needs a change of the kit.
  - `[low]` `[reject]` A group that first comes with a re-read starts unfolded although it does not fit — true, but rare: `@` must get its first file of that group while the dialog is open. The rule is that a re-read starts nothing again.
  - `[low]` `[reject]` A change of the density while the dialog is open can fold an untouched group — true, but only at the limit and only with Settings opened beside the dialog.
  - `[low]` `[patch]` The card omits the files in `build/jobs/` for `/build/` — as above.
  - `[low]` `[patch]` The card drops the folding where the app keeps it — as above.
- findings, verification-gap:
  - `[low]` `[patch]` Nothing tests the limit that decides how the groups start — the new test above.
  - `[low]` `[patch]` The test with a clicked committed file compares maps and does not see the order — it compares lists now.
- findings, intent-alignment:
  - `[low]` `[patch]` A failed or empty read of the same rule drops the folding — Ralph's rule keeps it. The model now starts afresh only for another rule or the first files.
  - `[false]` `[reject]` Another place with the same files keeps the folding — this is what "when the rule changes and with it the list" says.
  - `[low]` `[reject]` The start limit moved, so small lists start folded — as the blind hunter's second finding.
  - `[false]` `[reject]` A click on the group's title folds and no longer checks — this is what "separate controls" asks for.
  - `[low]` `[patch]` The card resets the folding for the same files — as above.
  - `[low]` `[patch]` `Dialog` is not exercised, though the item names it — as above.
  - `[low]` `[reject]` ⇧F10 is tested only up to the open menu — both keys open the same menu in the same test; from there the way does not differ.
  - `[low]` `[reject]` ↩ on the fold control is not tested — ↩ belongs to the dialog and the kit's control, which this run does not change.
  - `[low]` `[patch]` The larger text steps are in the fit calculation but not tested — the new test above.
  - `[low]` `[reject]` Activation through VoiceOver's action is not tested — it is the kit's own action on an unchanged control.
  - `[false]` `[reject]` `FileRow.prompt.md` describes keys the desktop kit does not have — as above.

## Design Notes

- The heading is the group's `ZsCheckbox`, 8 apart from a `ZsDisclosure` with the title as `label`, the count as `meta` and an empty body. The files are rows of the list, not the disclosure's body: the body would build all of them at once. So the chevron turns and the rows come at once.
- A scroll view of slivers (per group a heading, and a fixed-extent list while it is unfolded) replaces the index arithmetic. The heading is as high as the disclosure (30); the list is as high as its content, at most 150.
- The folding lives in `IgnoreDialogModel`, per group, as the user set it. The start state is decided by the first list read for the rule, so the model keeps that list's size and the dialog, which knows the heights, says whether it fits. A re-read does not touch either. A list with other files for another (place, rule) clears the user's folding and is the new first list. `IgnoreMatch` has no `==`; compare paths and `committed`.
- The clicked file goes first once, where the read is stored.

## Verification

**Commands** (each `test-app` path is relative to `app`):
- `cargo make test-app test/features/graph/ignore_dialog_test.dart` -- expected: pass
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- expected: pass
- `cargo make test-app test/widgetbook/catalogue_smoke_test.dart` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: nothing changed
- in `packages/zanshin_ui`: `flutter test test/design` -- expected: pass (the bundle and the design system's files)

**Manual checks:**
- `bundle_check.js` on the design-system preview: last line `differing 0, stale hashes 0`.
- `render_check.js` there: `0 failed`, N higher than 251 by the new checks.
- `ignore-dialog.card.html` in the Browser pane: the groups fold, nothing overflows, no console error.

**Witnesses** (test, then the failure seen without the change):

Item 1, `render_check.js` on the old bundle (253 passed, 2 failed):
- "MenuButton in a dialog: a press beside it closes only the list": `got [1,1,0], want [0,1,0]`.
- "SplitButton in a dialog: a press beside it closes only the list": the same.

Item 2, `graph_inspector_test.dart`, before the change:
- "the context-menu key and ⇧F10 open the current row's menu below it, with a right-click's rows" (2a, 2d): `Expected: exactly one matching candidate, Actual: Found 0 widgets`. Without the key-down and focus conditions: `Expected: no matching candidates, Actual: Found 1 widget`.
- "the context-menu key on a folder opens the folder's menu, and the folder stays current" (2b): the finder for the menu found 0 widgets.
- "the context-menu key brings a row that was scrolled away back and opens its menu there" (2c): `Expected: (true, true) Actual: (false, true)`.

Item 2, `ignore_dialog_test.dart` on a real worker, with `_menuKey` taken out of `onKey` for one run:
- "the keyboard alone opens the dialog for the current row": `Found 0 widgets with text "Ignore…"`.

Item 3, `ignore_dialog_test.dart`. Before the change, the first two tests found no group "New in @", and seven others found no fold control to tap (19 passed, 9 failed). That does not prove each rule, so single rules were taken back for one run each:
- The clicked file first, taken back. "groups that fit start unfolded and nothing scrolls; the clicked file is the first of its group": `'Stop tracking b.log' instead of 'Stop tracking build/out.log'`. "groups that do not fit start folded, both headings in view; unfolded, the clicked file comes first": `'Stop tracking a/0.log' instead of 'Stop tracking build/out.log'`.
- Start state computed again on every list with other files. "the same rule read again keeps the folding, of a group the user did not touch too": `at location ['Committed'] is <true> instead of <false>`.
- Start state computed again for every other place. "another rule with other files starts afresh; another place with the same files keeps the folding": `at location ['New in @'] is <false> instead of <true>`.
- No new start after an empty list. "the same rule read again after no file matched, or after a read that failed, starts afresh": `missing map key 'Committed'`. The review changed this rule and renamed the test, see below.
- Start state computed only once. The test above, "another rule with other files starts afresh; …" (`missing map key 'Committed'`) and "after a blank rule or a read that failed the next list starts afresh, with the same files too" (`Expected: false Actual: <true>`).
- Heading without its key. "a fold control keeps the keyboard when the group before it goes": `at location ['Committed'] is <false> instead of <true>`.
- Room for the scroll bar, before the change. "groups that do not fit start folded, …": `Expected: a value greater than or equal to <14.0> Actual: <8.0>`.
- "the warning, its tone, the count and the note show while the groups are folded", "the fold control folds by click, Space, → and ← …", "VoiceOver reads the heading as a checkbox and a button, …" and "only the rows in view are built, …" were seen failing only on the missing fold control.

Catalogue, `catalogue_smoke_test.dart`, before the use case existed:
- `graph/ignore-dialog/several-hundred-files shows "312 of 312"`: `Found 0 widgets with text containing 312 of 312`.

Review patches, each seen failing before its change or with the rule taken back:
- "the context-menu key opens the current row's menu while a row's checkbox has the keyboard", before the change: `Expected: exactly one matching candidate, Actual: Found 0 widgets`.
- "the first files of a rule start its groups; a read that failed or found none keeps the folding", before the change: `at location ['New in @'] is <false> instead of <true>`.
- "the groups start unfolded up to the height of the list, and folded from the next size on", with a heading counted as a normal row: `Expected: Set:[false] Actual: Set:[true]` for 2 new and 2 committed files. With the density left out: the same for 5 new files at `comfy`.
- "a committed file that was clicked is checked from the start, another is not", with the clicked file not moved: the list has `a.log` before `build/out.log`.
- The lists in a `Dialog`, with the listeners of all three controls in the bubble phase: the list stays open after the press beside it, in both frames. With the capture phase it closes, and the dialog stays.

**Checks run** (after the review's patches):
- `cargo make test-app test/features/graph/ignore_dialog_test.dart`: 41 passed.
- `cargo make test-app test/features/graph/graph_inspector_test.dart`: 412 passed.
- `cargo make test-app test/widgetbook/catalogue_smoke_test.dart`: 645 passed.
- `cargo make test-app test/l10n`: 7 passed (before the review's patches, which change no text).
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on the changed Dart files: nothing changed.
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed.
- `bundle_check.js`: `blocks 77, differing 0, stale hashes 0` (before the review's patches, which leave the components and the bundle as they were).
- `render_check.js`: `render checks: 261 passed, 0 failed`.
- `ignore-dialog.card.html` in the Browser pane at 1100x1320, also after the patches: the groups fold and unfold, another rule with the same files keeps the folding, "The folder build/" lists 312 files, no element is wider than its box, the page is 1320 high.
- Catalogue, before the review's patches, in a copy with its own bundle id and home folder, through Marionette: "Several hundred files" folded and unfolded in night, unfolded in paper, and "New files" in night. They match the card, and the scroll bar leaves the count free.

**Not checked:**
- The menu from the keyboard in the running app. Marionette sends neither F10 nor the context-menu key; the widget tests and the real-worker test cover it.
- VoiceOver itself. The semantics test reads what it gets.
- The full quality gate, which this run must not start.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`b31dbd629ece72f61959a61edc971dd0fc7b9177`): in the design system, a click beside the open list of a `MenuButton` or a `SplitButton` in a dialog closes the list, and the dialog stays.
2. Fixed (`b31dbd629ece72f61959a61edc971dd0fc7b9177`): the context-menu key and ⇧F10 open the menu of the current row in the inspector's file list, for a file and for a folder.
3. Fixed (`b31dbd629ece72f61959a61edc971dd0fc7b9177`): the two groups of matched files in the ignore dialog fold and unfold, as Ralph decided.

**Summary:** All three items were real. Item 1 moves two listeners to the capture phase, as `Select` has it. Item 2 adds one group of keys to the file list and reuses the chips' key list. Item 3 puts the kit's `ZsDisclosure` beside each group's checkbox; the model keeps the folding and puts the clicked file first.

**Files changed:**
- `app/lib/src/features/graph/graph_inspector.dart` -- the menu keys of the file list.
- `app/lib/src/features/graph/ignore_flow.dart` -- the folding, its start state and the clicked file first.
- `app/lib/src/features/graph/ignore_dialog.dart` -- the headings with their fold control, and the list that builds only the rows in view.
- `app/test/features/graph/graph_inspector_test.dart`, `app/test/features/graph/ignore_dialog_test.dart` -- the witnesses.
- `app/widgetbook/folders/graph.dart`, `app/test/widgetbook/catalogue_smoke_test.dart` -- the use case "Several hundred files" and its smoke line.
- `_bmad-output/implementation-artifacts/design_system/` -- `MenuButton.jsx`, `SplitButton.jsx`, `_ds_bundle.js`, four `.prompt.md` files, `ignore-dialog.card.html`, `readme.md`.
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md` -- the checks for lists in a `ConfirmDialog` and in a `Dialog`.

**Review:** four lenses, 37 findings. Sixteen were patched in ten entries (high 0, medium 1, low 9): the menu key while a row's checkbox has the focus (medium), the folding after a failed or empty read of the same rule, the tests of the fit limit and of the order in the committed group, the files for `/build/`, the folding and the order in the card, the render checks in a `Dialog`, and two test helpers. Two were deferred, both low. Nineteen were rejected, each with its reason in the Review Triage Log. Follow-up review recommended: false, because one medium entry was patched and no high one.

**Deferred findings:** VoiceOver's "Show menu" on the rows of the file list, and ⌃↩ for every menu of the app. Both are older than this run, and neither needs a decision from Ralph.

**Verification:** the checks under "Checks run", all green. The full gate did not run; the story loop runs it at its end.

**Residual risks:**
- Two new and two committed files need 156 and the list has 150, so this small case starts folded. This follows from the decided rule and the height of the kit's disclosure.
- The menu keys and VoiceOver were tested in widget tests only, not in the running app.
- The changed design system is not published to claude.ai; that is Ralph's.
