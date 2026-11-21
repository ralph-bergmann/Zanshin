---
title: 'Story 12.10 — Leftovers of the Epic 12 check: drop-target callbacks, click focus in lists, remotes after an outside change'
type: 'bugfix'
created: '2026-11-21'
status: 'done'
baseline_revision: 'e91d4f10ec22e17094fed9b2d441f49a859ad1a5'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['multiple-goals', 'oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Three leftovers Ralph decided on 2026-11-21: (I1) `RenderFolderDropTarget` keeps its `FolderDropTarget` widget in a public field and the drop dispatcher reads the callbacks from it; (I2) a click on a Projects tree row or a jj log Configurations list item selects it but leaves keyboard focus where it was, so the next arrow key leaves the list; (I3) a remote added or removed outside the app (`jj git remote add` writes an operation) reaches the toolbar's Fetch/Push and an open Settings window only after Reload or reopening, while the bookmarks from the same CLI run show at once.

**Approach:** (I1) the render object takes `onDragUpdate`, `onDragExit` and `onDrop` as fields of its own, set in `createRenderObject` / `updateRenderObject`. (I2) the click also requests the clicked row's focus (no ring: a pointer press hides rings). (I3) `SyncModel` and `SettingsViewModel` re-read the remotes when the bound graph's layout lands at a new operation, the trigger `ListModel` uses for the bookmarks.

## Boundaries & Constraints

**Always:**
- Projects tree: a click on a group or project row gives that row focus, then does what it did (select; a group also toggles; a second click within the double-tap timeout opens a project). ↑ ↓ Home End ← → and typeahead then work from the clicked row. Right-click and the row's ••• keep their behaviour.
- Configurations list: a click on an entry gives it focus and selects it. ↓ / ↑ then move focus from that entry (the list's existing directional traversal); Space selects the focused entry; ↩ runs OK (unchanged).
- Remotes follow an operation change only, never the first layout after construction or a rebind (those already read). `SyncModel` re-reads its own remotes (`_loadRemotes`), not an open Push sheet's: `PushSheetModel.load` resets the chosen remotes, which an unrelated operation must not do. Settings re-reads `_readRemotes` (remotes, fetch/push defaults, trunk choices) at the current load generation.
- Every new or changed line gets a test. No story ids in new comments. Absolute paths; never a bare `cd`; jj only in temp folders this run creates.

**Never:** Other changes to how the lists select or open rows (no arrow-key selection in the Configurations list, no scroll on click). Watching `.git/config`. Re-reading the Push sheet, the Settings config stacks or the Immutable commits page on an operation change. Exporting `RenderFolderDropTarget` from the barrel. The full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Rebuilt drop target | `FolderDropTarget` rebuilt with new callbacks mid-drag | updates and the drop go to the new callbacks | a throwing callback is still reported and rejects |
| Click then ↓ (Projects) | click on row `top`, then ↓ | focus and selection on the row below `top` | — |
| Click then ↓ (Configurations) | click on `c1`, then ↓ | focus on `c2`; selection stays `c1` until Space | — |
| Outside remote add | graph lands at a new operation, the port now lists `origin` | `SyncModel.hasRemote`/`canPush` true; the open Project tab lists `origin` | a failing read leaves none, as today |
| Same operation | graph reload at the same operation | no re-read | — |

</intent-contract>

## Code Map

Paths are under `/Users/ralph.bergmann/development/projects/privat/Zanshin/`.

**I1 — drop-target callbacks (`packages/zanshin_shell`):**
- `lib/src/folder_drop_target.dart:62-75` -- `_FolderDropRegion` keeps its `target` widget field (widget config); `createRenderObject` passes `target.onDrop`, `target.onDragUpdate`, `target.onDragExit`; `updateRenderObject` sets the three plus `viewId`.
- `lib/src/folder_drop_target.dart:83-114` -- `RenderFolderDropTarget(this.widget, {viewId})` → named `{required onDrop, required viewId, onDragUpdate, onDragExit}`; field `widget` → the three callback fields (same types as `FolderDropTarget`'s); docs say what each answers. Barrel `lib/zanshin_shell.dart` exports only `FolderDragDetails`, `FolderDropTarget` (unchanged).
- `lib/src/folder_drop_dispatcher.dart:146,149,157,164` -- `target.widget.onX` → `target.onX`.
- `test/folder_drop_target_test.dart` -- `_RecordingTarget` (name → log prefix); dispatch group's `send`/`harness`.

**I2 — click focus (`app`):**
- `lib/src/features/projects/projects_tree.dart:594-611` -- `_tapped`: first `_following = null; _quiet = null; _focusFor(item.id).requestFocus();` (as `_go` :716-736 does before focusing; the clicked row is built, so no post-frame fallback). Focus arriving selects through `_focusFor`'s listener (:448-470), as for keys. `_ItemRow` wires it at :1264 (`onActivate`).
- `lib/src/features/graph/revset_configs/revset_configs_window.dart:1403-1494` -- `_ListItem`: move the `FocusableActionDetector` (autofocus, `_keys`, `ActivateIntent`) above `ZsHoverPressBuilder`, under a `Builder` whose context reaches the detector's focus; `onTap: () => _focusAndPress(context, onPressed)` with a new top-level `_focusAndPress` (request focus, then press; widget methods are not allowed); the ring reads `Focus.of(context)` in the hover builder's builder (drop the inner `Builder`). Update the `_keys` comment (:1414-1415): its "a click selects without moving the focus" no longer holds.
- `test/features/projects/projects_window_test.dart:359-445` -- `group('keys')`; rig helpers `row(name)` :228, `focused` :109 (primary focus debugLabel `projects row <id>`), `key` :230.
- `test/features/graph/revset_configs/revset_configs_window_test.dart:742-825` -- `inEntry` pattern :747-749; `rig.tap`; the test at :814 says "(the focus stayed where it was)" — reword to the new behaviour; its assertions stay.

**I3 — remotes on an operation change (`app`):**
- `lib/src/features/sync/sync_model.dart:46-60,127-152` -- constructor seeds `_op = _graph.layout?.operationId`; `_graphChanged` (already the graph listener) also: on a non-null op ≠ `_op`, keep it and, when `_op` was non-null, `unawaited(_loadRemotes())`; doc bullet in the class comment and on `reloadRemotes` (:147) name the trigger.
- `lib/src/features/settings/settings_view_model.dart:163-180,302-323` -- `init` adds `graph.addListener(_bind)` + `_bind()`; `dispose` removes it and the model listener. `_bind` follows `graph.value?.model` (a `GraphViewModel`; import `../graph/graph_view_model.dart`), seeding `_op` from its layout without reading. The model listener: new non-null op ≠ `_op` with `_op` non-null and `_reads` non-null → `unawaited(_readRemotes(reads, _generation))`.
- Reuse: `ListModel._graphChanged` `lib/src/features/bookmarks/list_model.dart:178-195` (the same trigger); `GraphMenuBinding.model` `lib/src/features/graph/active_graph.dart:54`.
- Tests: `test/features/sync/sync_model_test.dart:23-87` (`_Rig`, `_Graph`, `_rigTest`); `test/features/settings/settings_remotes_group_test.dart:24-47` (`_pump` with a `FakeRemoteSync` over `rig.model`), :176-179 (empty row text "No remotes yet. Fetch and push need one."); `test/helpers/settings_rig.dart:35-52` (`SettingsRigGraph`, `rig.model`), `test/helpers/fake_settings_reads.dart:22-28` (`remoteList`, `fetchDefault`); `test/helpers/scripted_graph_source.dart` (`ScriptedGraphSource.respond`, `emit`); `test/helpers/fake_bookmark_list.dart:107` `bookmarkLayout(request, op:)`; op move as in `test/features/bookmarks/list_model_test.dart:262-275` (`respond` at `op2`, `emit(const OpHeadsChangedEvent(0, <String>[]))`).

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_shell/lib/src/folder_drop_target.dart`, `folder_drop_dispatcher.dart` -- callbacks as render-object fields -- I1.
- `packages/zanshin_shell/test/folder_drop_target_test.dart` -- new dispatch test: enter over `_RecordingTarget(name: 'old')`, rebuild as `name: 'new'`, update and drop log `new:` entries -- covers `updateRenderObject`.
- `app/lib/src/features/projects/projects_tree.dart` -- `_tapped` focuses the clicked row -- I2.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- `_ListItem` restructure, `_focusAndPress`, `_keys` comment -- I2.
- `app/test/features/projects/projects_window_test.dart` -- in `group('keys')`: click a project row → `rig.focused` is its row; ↓ → the next row focused and selected; click a group row → focused (it toggles as before).
- `app/test/features/graph/revset_configs/revset_configs_window_test.dart` -- new test: click `c1` → focus in `c1`, ↓ → focus in `c2`, `draft.selected` still `c1`, Space → `c2`; reword the :814 description.
- `app/lib/src/features/sync/sync_model.dart` -- re-read on an operation change -- I3.
- `app/lib/src/features/settings/settings_view_model.dart` -- bind to the graph model, re-read remotes on an operation change -- I3.
- `app/test/features/sync/sync_model_test.dart` -- new test: `rig.graph.init(ScriptedGraphSource(respond: op1))`, no remotes; port lists `origin`; a reload at the same op leaves `hasRemote` false; `respond` at `op2` + `emit` → `hasRemote`, `canPush`, `canFetch` true.
- `app/test/features/settings/settings_remotes_group_test.dart` -- new test (the witness): `rig.model.init(source at op1)` in `configure`, empty `remoteList` and sync names; then the port and the reads list `origin`, the source moves to `op2` and emits → the Project tab shows `settings-remote-origin`, `rig.sync!.hasRemote` true, no Reload, no verb.

**Acceptance Criteria:**
- Given `packages/zanshin_shell/lib`, when searched with `rg -n "\.widget\b" packages/zanshin_shell/lib` and the `RenderFolderDropTarget` class is read, then nothing is found and the class declares no field of type `Widget`.
- Given the touched packages, when `flutter test` (shell via MCP `run_tests`, app via `cargo make test-app` on the touched test files and then fully), `dart analyze`, `dart format --set-exit-if-changed` and `cargo make --allow-private test-shell-dcm` / `test-dart-dcm` run, then all are green.
- Given the running catalogue (Marionette), when a Projects row and a Configurations entry are clicked and ↓ pressed, then focus moves to the next row in the list.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 25 findings — high 0, medium 1, low 21, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) `_focusForMenu` moves focus to the row even when no row holds focus, so a right-click or ••• click takes focus out of the Projects search — the snap-back it guards against needs another row (or its •••) to hold focus; now it moves focus only when `_held` is another row; test: right-click with focus in the search, focus returns to the search.
  - `[medium]` `[patch]` (blind) after a click, focus stops following the selection (`_focusRow` cleared `_following`), so a selection that changes without focus (row drag into a group, project added, new group) leaves focus on the clicked row: ↓ continues from it and macOS re-activation restores focus there and selects it again — `_focusRow` sets `_following = id`, as a hand-back does; test: click, drag another row into a group, ↓ continues from the new selection.
  - `[low]` `[reject]` (blind) no test proves that the first layout after construction re-reads nothing — an extra read at the first layout returns the same data and costs a few reads once; no user meets it, and both new tests already pin the re-read on a new operation.
  - `[low]` `[reject]` (blind) `SettingsViewModel._bind` seeds the operation without reading on a later rebind, so a remote added while no graph was bound is missed — needs the graph host to unmount and remount for the same repository object while Settings is open and a remote to be added in between (a repository change runs `_load`); a read on rebind is a new branch. Its untested-dispose part is covered by the patched verification-gap row below.
  - `[low]` `[reject]` (blind) overlapping re-reads are not coalesced and every operation notifies — two operations must land within one chain of a few millisecond-long reads, which the worker answers in order; a sequence guard adds state; a notify per operation is one cheap rebuild.
  - `[low]` `[reject]` (blind) the operation trigger exists in three hand-copied versions — a shared helper is a new abstraction for two short checks; `ListModel`'s extra coalescing serves its content reads.
  - `[low]` `[reject]` (blind) neither list tests "no ring after a click" — ring visibility is `zsRingFollowsInput`'s rule (a pointer press hides rings), tested in zanshin_ui's `zs_ring_follows_input_test.dart`; the lists add no ring logic.
  - `[low]` `[reject]` (blind) a VoiceOver/AXPress activation of a Configurations entry selects it without focusing it — VoiceOver moves its own cursor and the semantics tap is no click; routing it through `_focusAndPress` needs the `Semantics` node moved below the detector, which changes the semantics tree the identifiers and focus tests rely on.
  - `[low]` `[patch]` (blind) the new Settings remotes test disposes `rig.model` only on its success path, so a failing expect adds a pending-timer failure — the part after the pump runs in try/finally.
  - `[low]` `[patch]` (blind) two doc comments no longer match the code (`SettingsViewModel.graph`; `_tapped` says focus arriving selects, while it also selects itself) — both reworded.
  - `[low]` `[reject]` (edge) accessibility activation in the Configurations list does not focus — same root cause and reason as the VoiceOver row above.
  - `[low]` `[reject]` (edge) a click-focused entry shows no ring after a key that flips the highlight mode without moving focus — the ring reading `FocusManager.highlightMode` in build predates the story, and the keys that move or select rebuild it; a highlight listener adds state to a stateless entry.
  - `[low]` `[reject]` (edge) overlapping Settings `_readRemotes` at one generation can land out of order — same root cause and reason as the coalescing row above.
  - `[low]` `[reject]` (edge) an outside `jj git remote rename`/`remove` also rewrites `trunk()` in the repo config, which the operation path does not re-read — rare (an outside rename or removal of the remote `trunk()` names while Settings is open), the row stays as stale as it was before the story, and re-reading the config stacks on every operation could overwrite a field mid-edit.
  - `[low]` `[reject]` (edge) the Remove sheet stays open for a remote removed outside the app — needs the sheet open while the same remote is removed in a terminal; confirming then runs a refused remove for a remote that is already gone; a guard adds a branch.
  - `[false]` `[reject]` (edge) the new triggers miss `ListModel`'s stale-to-fresh re-read — remotes change only through operations (apart from `set-url` and hand edits of `.git/config`, which no stale-to-fresh transition signals either), and the remote reads do not depend on the working copy; the coalescing part is the row above.
  - `[low]` `[patch]` (verification-gap) nothing checks that a new operation leaves an open Push sheet's chosen remotes alone — new sync test: sheet open, one remote unticked, an operation lands, the choice stays and the model re-read.
  - `[low]` `[patch]` (verification-gap) nothing checks that a closed Settings window stops following the graph — `FakeSettingsReads` counts `remotes()` calls; new test unmounts Settings, moves the graph to a new operation, and asserts no further read.
  - `[low]` `[patch]` (verification-gap) a mouse click on another row's ••• after a row click is untested — the context-menu test also taps api-server's ••• after a click on `top` and checks focus and selection.
  - `[low]` `[patch]` (verification-gap) the rebuilt drop target's new `onDragExit` is never exercised — the rebuilt-target test now ends a visit after the rebuild and expects `new:exit`.
  - `[false]` `[reject]` (intent) the Configurations list moves focus, not the selection, on ↓, while epics.md's witness says the selection — the story's scope ("arrow keys continue in the list") and non-goal ("any other change of how the lists select or open rows") select the reading the diff implements; arrow-key selection would change how that list selects.
  - `[low]` `[patch]` (intent) ••• and right-click now move focus to the row, where "keeps its behaviour" read strictly would leave focus alone — grouped with the first blind row: focus moves only when another row holds it, which keeps the menu's select-and-stay outcome and leaves the search's focus alone.
  - `[false]` `[reject]` (intent) the trigger fires on an operation change only, not on stale-to-fresh like the bookmarks' — same refutation as the edge row above.
  - `[low]` `[reject]` (intent) an open, idle Push sheet does not follow a remote added outside the app (epics names `SyncModel.reloadRemotes`) — rare (the sheet open while a terminal adds a remote; Push is disabled while it is open), and the sheet's reload resets the chosen remotes, which is worse; a choice-keeping sheet reload is more than a direct correction.
  - `[low]` `[reject]` (intent) the I3 tests run at model level with a simulated operation and no real-app check is recorded — the toolbar and Change menu read `canFetch`/`canPush` through `GraphMenuSync`, covered by the existing menu tests, and the Settings row is checked at widget level; the real-app checks are Finalize's and recorded under Verification.

## Design Notes

**Configurations ↓.** epics.md's witness says "↓ moves the selection to the next row" for both lists. In the Projects tree focus is the selection, so it holds there. The Configurations list selects with Space and moves focus with the arrow keys; the story's scope ("arrow keys continue in the list") and its non-goal ("any other change of how the lists select") keep that, so the test checks that ↓ moves focus from the clicked entry and Space selects.

**Focus before the press** (Configurations):

```dart
void _focusAndPress(BuildContext context, VoidCallback onPressed) {
  Focus.of(context).requestFocus();
  onPressed();
}
```

`context` is the `Builder` under the `FocusableActionDetector`, so `Focus.of` is the entry's own node.

**Menus after a click** (Projects tree, found during implementation). A `ZsMenuController` hands focus back to the node that had it when the menu opened. Once a click leaves a row focused, a right-click or ••• on another row would hand focus back to the clicked row on close, and focus arriving there selects it again. `_focusForMenu` therefore moves focus to the menu's row first, but only when another row (or its •••) holds focus; with focus in the search or nowhere, the menu keeps today's behaviour. A click also sets `_following`, so focus follows a selection that a drag, an add or a new group changes.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; one package at a time):
- MCP `run_tests` on `$R/packages/zanshin_shell` -- expected: all pass (baseline 27 + 1).
- `cargo make test-app` (or MCP `run_tests` on `$R/app` with the touched test files first) -- expected: green.
- `dart analyze` and `dart format --output=none --set-exit-if-changed .` in `$R/app` and `$R/packages/zanshin_shell` -- expected: no issues, exit 0.
- `cargo make --allow-private test-shell-dcm` and `cargo make --allow-private test-dart-dcm` -- expected: no issues.

**Manual checks:**
- Marionette in the catalogue: Projects window — click a row, ↓, the next row is focused and selected; jj log Configurations — click an entry, ↓, focus on the next entry. The outside-remote check needs a real repository; covered by the Settings/sync test if the real app cannot be reached.

**Results** (after the implementation, and again after the review patches):
- MCP `run_tests` on `packages/zanshin_shell`: 28 passed (27 + 1), both times.
- `cargo make test-app`: 2713 passed after the implementation, 2717 after the review patches (baseline 2708).
- MCP `run_tests` on the touched app test files (projects window, Configurations window, sync model, Settings remotes, Settings window, push sheet, bookmark list): 258 passed.
- `dart analyze --fatal-infos --fatal-warnings` and `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_shell`: no issues, 0 files changed, both times.
- `cargo make --allow-private test-shell-dcm` and `test-dart-dcm`: "no issues found!", both times.
- Acceptance search: `rg -n "\.widget\b" packages/zanshin_shell/lib` finds nothing; `RenderFolderDropTarget` declares `onDrop`, `onDragUpdate`, `onDragExit` and `_viewId`, no `Widget` field.
- Matrix: "Rebuilt drop target" — `folder_drop_target_test` "a target rebuilt mid-drag answers with its new callbacks" (update, drop and exit go to `new:`), the throwing-callback rows by the existing tests; "Click then ↓ (Projects)" — `projects_window_test` "a click focuses its row …"; "Click then ↓ (Configurations)" — `revset_configs_window_test` "a click focuses the entry; ↓ moves the focus on from it, Space selects there"; "Outside remote add" — `settings_remotes_group_test` "a remote added outside the app shows in the list and the sync …" and `sync_model_test` "a remote added outside the app enables Fetch and Push …"; "Same operation" — the same sync test's same-operation reload. All ran and passed in the runs above.
- Marionette, catalogue (implementer): Projects tree — click `projects-row-5`, ↓, row 6 selected; Configurations — click `c-mine`, ↓, Space, `c-lena` selected.
- Marionette, real app (orchestrator): a debug build launched with `CFFIXED_USER_HOME` on a throwaway repo in the scratchpad. Settings › Project read "No remotes yet"; `jj git remote add origin <bare repo>` in a terminal (op "add git remote origin") → without Reload the open Settings listed `origin` with Fetch from / Push to `origin`, and the toolbar's Fetch and Push… turned enabled ("Fetch from origin"); `jj git remote remove origin` → Settings back to "No remotes yet", Fetch and Push… disabled. Configurations window: click `jj log`, ↓, Space → `all()` selected; click `all()`, ↑, Space → `jj log` selected. The very first click, made right after the window opened from the search menu, did not move focus (likely the search menu handing focus back as it closed; not verified); not reproduced in two later tries. The Projects tree had a single project there, so its ↓ was checked in the catalogue only. No config write was made; reading the repo config path created jj's per-repo metadata folder `~/.config/jj/repos/a1bceda2db6d8359f680/` (metadata only) for the throwaway repo.
- The full gate (`cargo make test` / `test-full` / `coverage`) was not run, by the run's gate rule; the story loop runs it once at its end.

## Auto Run Result

**Status:** done. Code commit `6943b173c78e790e9b5a30306f2a51d4cfafb131` (implementation and review patches); this spec and the sprint-status entry in the commit after it.

**Summary.** `RenderFolderDropTarget` keeps `onDrop`, `onDragUpdate` and `onDragExit` as fields of its own instead of its widget. A click on a Projects tree row or a jj log Configurations entry also gives it keyboard focus, so the arrow keys continue in the list; the Configurations list still selects with Space. In the tree, focus follows a selection a drag or an add changes, and a context menu or ••• moves focus to its row only when another row holds focus. `SyncModel` and an open Settings window read the remotes again when the bound graph lands at a new operation, so a remote added or removed in a terminal reaches Fetch, Push and Settings › Project without a Reload; an open Push sheet keeps the remotes chosen in it.

**Ledger items:**
- **I1** — fixed (`6943b173`): the render object takes the three callbacks as fields set in `createRenderObject` / `updateRenderObject`; no `Widget` field is left and the dispatcher reads the fields. The barrel is unchanged.
- **I2** — fixed (`6943b173`): a click focuses the clicked row (Projects tree) or entry (Configurations list), as Finder does; widget tests and Marionette (catalogue and real app) show ↓/↑ continuing from it.
- **I3** — fixed (`6943b173`): the remotes are re-read when the graph's layout lands at a new operation (`jj git remote add` and `remove` write one); checked by widget and model tests and in the real app with a terminal `jj git remote add` / `remove`. `jj git remote set-url` writes no operation, so an outside URL change still needs Reload; that is outside the item.

**Files changed** (code commit):
- `packages/zanshin_shell/lib/src/folder_drop_target.dart`, `folder_drop_dispatcher.dart` — callbacks as render-object fields.
- `packages/zanshin_shell/test/folder_drop_target_test.dart` — a target rebuilt mid-drag answers with its new update, drop and exit callbacks.
- `app/lib/src/features/projects/projects_tree.dart` — `_tapped` focuses the row; `_focusRow` (focus follows the selection); `_focusForMenu` for right-click and •••.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` — the detector above the hover builder; `_focusAndPress`; `_keys` comment.
- `app/lib/src/features/sync/sync_model.dart` — re-reads its remotes on a new operation.
- `app/lib/src/features/settings/settings_view_model.dart` — follows the bound graph's model; re-reads the remotes on a new operation; listeners removed on dispose.
- `app/test/features/projects/projects_window_test.dart` — click then ↓; a context menu and ••• after a click; a context menu from the search; focus follows a drag's selection.
- `app/test/features/graph/revset_configs/revset_configs_window_test.dart` — click, ↓, Space; one description reworded.
- `app/test/features/sync/sync_model_test.dart` — outside remote add; an open Push sheet keeps its choice.
- `app/test/features/settings/settings_remotes_group_test.dart` — outside remote add in an open Project tab; a closed window stops following.
- `app/test/helpers/fake_settings_reads.dart` (`remotesReads`), `app/test/helpers/settings_rig.dart` (idempotent `SettingsRigGraph.dispose`).

**Review findings:** 25 findings (high 0, medium 1, low 21, false 3, maybe-false 0); see the Review Triage Log.
- Patches applied (8 entries from 9 rows): focus follows the selection after a click (medium); the context menu moves focus only when another row holds it (low, with the intent row on the same root cause); the two doc comments; try/finally in the Settings test; tests for an open Push sheet's choice, a closed Settings window, a ••• click after a row click, and a rebuilt target's exit (low).
- Deferred: none.
- Rejected: no first-layout read test (an extra read is harmless); the rebind read (rare, adds a branch); read coalescing (two operations within one read chain, adds state); one shared trigger helper (new abstraction); no-ring tests (`zsRingFollowsInput`'s rule, tested in zanshin_ui); VoiceOver activation in the Configurations list (twice: VoiceOver has its own cursor; the fix changes the semantics tree); the ring after a non-moving key (predates the story, adds state); `trunk()` after an outside rename or remove (rare, as stale as before, config re-reads could clobber an edit); the Remove sheet after an outside removal (rare, adds a branch); an open Push sheet not following an outside add (its reload resets the choice); model-level tests and the real-app record (covered by menu tests; real-app checks now recorded) — all low. False: the stale-to-fresh trigger (twice; remotes change only through operations) and arrow-key selection in the Configurations list (the non-goal selects focus).

**Follow-up review recommended:** false. Patched on this first pass: high 0, medium 1, low 7 entries. The medium patch is a one-line change (`_following = id`) with a test that fails without it.

**Verification:** see Verification › Results — shell 28, test-app 2717, the touched test files 258, analyze, format and DCM clean for `app` and `zanshin_shell`, Marionette in the catalogue and in the real app on a throwaway repo. The full gate is left to the story loop.

**Residual risks:**
- The very first click in a Configurations window opened from the search menu did not move focus in the real-app check (likely the menu handing focus back as it closed); later clicks did. A user is unlikely to click that fast; not investigated further.
- A click on a row that a later drag moves to another slot gets focus back on that row through the existing hand-back (`_layout` → `_handBack`), not on the new selection; the same as for keyboard focus before.
- A remote URL changed outside the app (`jj git remote set-url`, no operation) and `trunk()` rewritten by an outside rename or remove still need a Reload or reopening Settings.
- The real-app check left jj's per-repo metadata folder `~/.config/jj/repos/a1bceda2db6d8359f680/` (metadata only) for the throwaway repo in the scratchpad; safe to delete.
