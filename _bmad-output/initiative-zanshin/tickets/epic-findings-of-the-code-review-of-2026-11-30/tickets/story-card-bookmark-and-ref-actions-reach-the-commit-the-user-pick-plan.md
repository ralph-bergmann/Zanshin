---
title: 'Card, bookmark and ref actions reach the commit the user picked'
type: bugfix
ticket: '17'
created: '2026-12-06'
status: done
baseline_revision: '539ec5c95e73a6bc6f59cdbe1cedd4050a33a1f3'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, witness-audit]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-card-bookmark-and-ref-actions-reach-the-commit-the-user-pick.md
warnings: [oversized]
deferred:
  - summary: >-
      Check for Ralph after the loop: in the running app, Move to… with `@-` for a bookmark, confirmed with ↩; the
      bookmark must land on `@-`'s commit, and the sheet and the toast must show `jj bookmark move ‹name› --to @-`.
    evidence: |-
      This unattended run starts no app (no `flutter run`, no Marionette). The real-worker test
      `bookmark move --to takes revset text: @-, a bookmark name, trunk()` (`app/test/features/graph/graph_actions_test.dart`)
      and the oracle scenarios `bookmark_move_to_revset`, `bookmark_move_to_bookmark`,
      `bookmark_move_to_two_commits_refused` cover the verb.
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the bookmark landed on @-'s commit and the sheet
      shows the command. The toast says "Moved moveme to @-" without the command, as the design system's toast wording
      asks.
  - summary: >-
      Check for Ralph after the loop: the look of the tag hint. The Widgetbook use case Bookmarks › Panel (row `main`
      with a tag `main` on another change) and the DS `ZKRefTree` leaf in `ui_kits/desktop/chrome.jsx` (tooltip on the
      `vruxwmqv` change id; `data.js` gained the twin tag) were not rendered in this run; the DS change is not
      published to claude.ai.
    evidence: |-
      No running app, no Widgetbook, no browser in this run. The widget test `list_rail_item_test.dart` checks the glyph,
      its tooltip, the VoiceOver sentence and the equal row height. The DS does not hint remote rows yet (the app does,
      for a remote tag on the same remote).
    severity: low
    resolved: >-
      2026-12-07 — checked in the running catalogue and the UI kit (Claude): the app's row is fine. In the UI kit the
      tree rows are wider than the panel and cut the glyph off (`.zk-rt-leaf` lacks `box-sizing: border-box`);
      reported to Ralph.
  - summary: >-
      The no-op toast of `op restore` shows "Restored to operation: ‹id›" then "Nothing changed."; the CLI's first line
      renders `templates.op_summary` (short id, end time, first description line). The action carries only the id, so
      the time and the description are left out.
    evidence: |-
      v0.48.0 `cli/src/commands/operation/restore.rs:60-66`; `GraphOpRestore(operation)` in
      `app/lib/src/features/graph/graph_actions.dart`. A shortcut comment would need the operation row on the action.
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-17-closing-run, commit df6104a5): the action carries the whole Operation; the toast shows the CLI's op_summary.
  - summary: >-
      The no-op toast of `abandon` shows "No revisions to abandon." without the CLI's line before it, "Skipping {n}
      revisions that are already hidden.": `MutationResult` carries no count of skipped hidden revisions.
    evidence: |-
      v0.48.0 `cli/src/commands/abandon.rs:101,109`; shortcut comment above `_noOpWords` in
      `app/lib/src/features/graph/graph_toasts.dart`.
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-17-closing-run, commit df6104a5): new result field skipped_hidden; the no-op toast shows the CLI's Skipping line; two oracle scenarios.
  - summary: >-
      The search palette's New change here on a bookmark still hangs its pending card on the bookmark's change id: a
      bookmark whose name a tag shares (jj builds on the tag's commit) or a bookmark on one commit of a divergent change
      puts the pending card and the selection on the wrong card, and the palette shows no tag hint.
    evidence: |-
      `app/lib/src/features/graph/graph_search_index.dart` `newAction` runs `jj new <name>` with `revsetTarget: key`
      (the bookmark's change); this story fixed the bookmarks panel only (criteria 10, 18). Found by the follow-up
      review of 2026-12-06; not changed by this story.
    location: >-
      app/lib/src/features/graph/graph_search_index.dart
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-17-closing-run, commit df6104a5): the palette's pending card goes on the commit jj new starts from; the row shows the tag glyph.
  - summary: >-
      `graphShownParentOf` falls back to the parent's change id when no direct edge matches: a hidden parent whose
      change has a shown successor (keyed by its change id) links that successor in the inspector meta line and is
      left out of the gap callout.
    evidence: |-
      `app/lib/src/features/graph/graph_layout.dart` `graphShownParentOf`, last line `layout.indexOfKey(parentChangeId)`;
      the baseline's `_metaParents` and `graphGapHiddenParents` used the same lookup. The parent's commit id is not
      on `Change`, so the exact fix needs parent commit ids (the shortcut comment in Design Notes names it).
    location: >-
      app/lib/src/features/graph/graph_layout.dart:417
    severity: low
    resolved: >-
      2026-12-06 — ticketed (Ralph): Story 14.48.
---

<intent-contract>

## Intent

**Traces:** R17

**Problem:** Card, bookmark and ref actions name their target by something that can mean another commit: Move to… sends typed revset text as a change id (N1), a verb on a divergent `@` card sends a commit id the pre-verb snapshot may have just hidden (N2), Squash into parent names the first shown ancestor as the parent (N4), a bookmark row gives no hint that jj reads its name as a tag (N5), parents and bookmark targets shown under a commit-id key are not found (§9.4, P11), toasts cut ids inconsistently (P3), Revert / New without a target send a divergent change id (P4), the inspector previews with another id than it runs (P9), the immutable menu note has no reason (T2), and every no-op toast reads "Nothing changed." (14.o).

**Approach:** The story file (in `context:`) is the spec: its 19 live criteria (3 is dropped) and its Notes (decisions of 2026-12-05) bind. Reproduce each finding first with a witness at the level of the defect, then fix it in the smallest place: `--to` becomes revset text through schema/FFI/`zanshin-jj`; `@` becomes a revision argument the backend resolves after the pre-verb snapshot; `Bookmark` and `Tag` get a target commit id; the app looks parents and targets up by commit id over the layout's direct edges; the no-op wordings live in one table.

## Boundaries & Constraints

**Always:**
- R17. Read jj at the pinned tag: `git -C ../jj show v0.48.0:<path>`. The story's no-op wording table was read at v0.47.1: re-check each text and cite the v0.48.0 path:line (investigation found every text unchanged; squash has no text of its own and uses `cli_util.rs` "Nothing changed.", v0.48.0 `cli/src/cli_util.rs:1283`).
- Match the CLI's observable behaviour: refusals and their texts (`Revset `{x}` resolved to more than one revision` + hint; `… didn't resolve to any revisions`, as `crates/zanshin-jj/src/push.rs::single_commit` already renders them), op-log effect, written state.
- Fixtures: `real-shapes` (`test-fixtures/repos/README.md`, `test-fixtures/layouts/real-shapes.json`) unless a criterion needs a shape it lacks (no remote tags exist there: criterion 9 uses a hand-built layout and the fake list source; `refactor` sits on the divergent commit the layout draws first: criteria 14 and 18 move it to the other commit first).
- A stand-in a witness leans on (`FakeBookmarkListSource`, `RecordingGraphActions`, the `_Actions` runners, `RecordedGraphLayout`) follows the real thing's rule: it fills the new commit-id fields as the worker does and accepts `@` / revset text as the worker does. Correct it in this run.
- jj's own words shown verbatim are literals with `// l10n-ignore: <reason>`; app text ("into its parent", the tag hint, "Immutable · ‹reason›") goes through `app/lib/l10n/app_en.arb` with `@` descriptions, then `flutter gen-l10n` in `app/`.
- New public items get `///` docs; comments say why and name no story or epic; cite `v0.48.0` in lines you write.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A finding that does not reproduce (N2, P3, P4, P9 are "reproduce first") gets no fix: record it in `## Auto Run Result` with the reason. A defect or result for later goes into frontmatter `deferred:` as a map with `summary` and `evidence`.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Do not change: jj's rule that a name shared by a tag and a bookmark means the tag; what a drag sends (the card's key) and what a drop does; Squash into parent over a direct edge; the anchor abandon and absorb take from the first shown parent (`_firstParent`); the toast of a verb that wrote an operation (except the 12-hex commit-id form of criterion 15); Undo/Redo toasts except the shortened ids.
- Not here: splitting `graph_card_menu.dart` (14.13); the small items of report §9.4 and the card-menu test stand-ins T10–T12, T46 (14.45); per-component ref-name rules; no-op wording of push, fetch and Settings writes; `--allow-backwards` (gone since 14.46).
- No `flutter run`, Marionette or any backgrounded process: the Marionette run of Move to… with `@-` and the catalogue look go to `deferred:` for Ralph.
- No publish to claude.ai: DS changes only in `_bmad-output/implementation-artifacts/design_system/`.
- No lowering of `coverage-baseline.txt`; no `#[allow]` without a WHY.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R17-1 | Move to… a revset | `b-mark` on B, Move to… `@-`, ↩ | `b-mark` on `@-`'s commit; sheet and toast show `jj bookmark move b-mark --to @-` | — |
| R17-2 | `--to` a bookmark / alias | `--to main`, `--to trunk()` | the commit jj resolves | — |
| R17-3 | `--to` two commits | `--to 'A|B'` | refused in both, CLI text + hint | `jj.revset_resolution_error` |
| R17-4 | Drag onto divergent card | drop `b-mark` on D (key = commit id) | `b-mark` on D's commit, not its twin | — |
| R17-5 | Divergent `@`, file changed, New on top | no reload between the edit and the verb | parent = snapshot commit; pre-snapshot commit hidden, no child | — |
| R17-6 | Squash X, parent hidden | X's only parent hidden, first shown ancestor A over an indirect edge | squashed into P; no flash; selection stays; toast "Squashed ‹X› into its parent" | — |
| R17-7 | Squash X, parent shown | direct edge to P | P flashes and is selected; "Squashed ‹X› into ‹P›" | — |
| R17-8 | Bookmark row with same-name tag | bookmark `v1` c3, tag `v1` c1; also `name@origin` remote pair | `tag` glyph in `--warn` at row end, same row height, tooltip + VoiceOver sentence with c1's id; `main` no glyph | — |
| R17-10 | New change here on `v1` | the row of R17-8 | command `jj new v1`; parent c1; pending card, anchor, selection on c1 | — |
| R17-12 | Parent shown under its commit id | C's parent is divergent D, shown | meta line links D's card with D's shown id; gap callout does not list D | — |
| R17-14 | Bookmark on second divergent commit | `refactor` moved to the commit drawn second | move picker row shows that card's id + subject; panel pick selects it; New here hangs on it | — |
| R17-15 | Toast of a commit-id key | hidden/divergent card verb, then Undo, Redo | 12 hex of the commit id; change ids still max(prefix, 8) | — |
| R17-16 | Revert / New on divergent `@` | revert X from its card; New with no target | `jj revert -r X -B @`, `jj new @` semantics; not refused | — |
| R17-17 | Inspector preview, divergent card, immutable parent | inspector shows it | Squash off with jj's preview reason for that commit | — |
| R17-19 | Immutable card menu | c2's menu | "Immutable · ‹reason›"; "Immutable" before load / when unknown | — |
| R17-20 | Verb writes nothing | each verb of the wording table | the CLI's words for that verb; rebase and op restore two lines; warnings kept | — |

</intent-contract>

## Code Map

Line numbers are from the investigation at the baseline; re-find symbols before editing.

**N1 — `bookmark move --to` as revset**
- `schemas/envelope.fbs:1212-1224` `BookmarkMoveRequest.to` -- doc says reverse-hex change id, absent = `@`; becomes revset text, absent = `@`.
- `crates/zanshin-ffi/src/bookmark_ops.rs:108-120` (`read_bookmark_move_request`), `:421-427` (`zanshin_bookmark_move`).
- `crates/zanshin-jj/src/bookmark_ops.rs:437-446` `BookmarkMoveOptions.to: Option<ChangeId>`; `r#move` `:623-648`, `:632` resolves with `op_support::resolve_or_wc`. Model to copy: `advance_target` `:676-688` (`revset_config` → `parse_diagnosed` → `Templates::new` → `crate::push::single_commit`, `push.rs:1268-1308`, whose refusal texts already match the CLI's `resolve_single_rev`). `repo.rs:3297-3306` `Repo::bookmark_move`. CLI: `cli/src/commands/bookmark/move.rs:62-65,80` @ v0.48.0.
- Rust callers to update: `crates/zanshin-jj/tests/it/{bookmark_move,api_stability,id_prefix_context}.rs`, `repo.rs:5929` unit test, `crates/zanshin-ffi/tests/it/bookmark_ops_ffi.rs` (builder `:676-700`), oracle `scenarios.rs` `move_outcome` `:3331-3340` + inline `:3413,:3451,:3622`. `drop_actions.rs:575` uses `plan_bookmark_move` directly (change ids from the layout) -- leave it.
- Dart: `packages/zanshin_core/lib/src/ffi/bookmark_ops.dart:78-94`, `worker/worker_command.dart:1680-1700` (doc), `worker/zanshin_worker.dart:3057-3071,4717-4727`, `worker/repo_handle.dart:2693-2698`; tests `packages/zanshin_core/test/worker/bookmark_ops_test.dart`, `test/ffi/bookmark_ops_test.dart:204-263`.
- App: `app/lib/src/features/graph/graph_card_menu.dart:737-749` Move to… (`GraphNameRequest` → `GraphBookmarkMove([name], to: text)`; confirm `:1116`); `graph_actions.dart:520-544` `GraphBookmarkMove` (`pendingKeys = {?to}`, command `:534-540`), run `:1159-1163`; flash `graph_view_model.dart:137`; toast target `graph_toasts.dart:506-508`; drag `graph_drag.dart:939-942` (`run: to: targetKey`, `shown: to: targetShort`) and its pre-check `graph_card_menu.dart:182-206`; `graph_move_sheet.dart:30`. `test-fixtures/commands/card-menu.txt:14` (`--to @`, run through the pinned jj by oracle `card_menu_commands.rs`).
- Oracle: `crates/zanshin-parity/tests/oracle/scenarios.rs` `bookmark_move_scenarios()` `:3358+`; registration `main.rs:310-326`; count `main.rs:633-637` (539 now).

**N2 / P4 — `@` as a revision argument**
- `crates/zanshin-jj/src/op_support.rs:661-689` `resolve_commit` (no workspace today; hidden commit-id resolution must stay), `:770-786` `resolve_ordered`, `:860-884` `resolve_or_wc`; `mutate.rs:756-761` wrapper; ~20 call sites (`mutate.rs`, `squash_split.rs`, `arrange.rs`, `select_tree.rs`, `commit_views.rs`, `drop_actions.rs`, `revert.rs` via `resolve_commit_location`). `Templates` carries `workspace_name` (`template.rs:138`); `crate::Repo` verbs get the workspace through `repo.workspace_mut()`.
- `app/lib/src/features/graph/graph_actions.dart:961-964` `_revertBeforeAt` (`status().workingCopyChangeId` → divergent change id), `:1052-1056` `_newOnAt`; `WorkingCopyStatus` has no commit id (`packages/zanshin_core/lib/src/ffi/working_copy_status.dart:40-47`).
- Card verbs on the working-copy card: `graph_card_menu.dart:219-260` (`graphCardMenuEntries`), `:453-476` (`_CardMenu.verb`: runs `action(key)`, shows `action(short)`), rows `:480,:488,:496,:504,:567,:574,:583,:597,:422-436`; inspector verbs `graph_inspector.dart:1158-1163` (squash), `:4790` (abandon), `:4823,:4836` (new), `:841` (describe), `:4934` (absorb). `GraphCardData.isWorkingCopy` `graph_card.dart:370`; `_workingCopyKey` `graph_view_model.dart:75-78`.

**N4 — squash destination**
- `app/lib/src/features/graph/graph_view_model.dart:852-857` (`destination = into ?? (from.isNotEmpty ? at : _firstParent(revision ?? at))`), `_firstParent` `:863-872` (first edge of any kind), flash `_flashOf` `:131-143`, `_followRemoved` `:940-943`, anchor `:750`. Keep `_firstParent` for abandon `:843-844` and absorb `:845-846`. Direct-edge loop to copy: `graph_card_menu.dart:397-418`. Edge API: `graph_layout.dart:86-114,210-217` (`parentCountOf`, `parentEdges`, `kindOf`, `parentOf`, `missingCountOf`). Toast `graph_toasts.dart:470-479` (null destination renders `@` via `target(null)` `:403-404`). Tests `app/test/features/graph/graph_view_model_test.dart:905,933,946,964,977,988`.

**N5 / P11 / §9.4 — refs, parents, targets by commit id**
- Schema `Bookmark` `:1973-1983`, `Tag` `:2004-2012`: add `target_commit_id` (hex, absent when `target` is absent). Rust: `crates/zanshin-jj/src/bookmarks.rs:85-99` struct, `change_of` `:644-653` (commit in hand), `push_rows` `:582-587`, `remote_row` `:605-631`; `view.rs:41-56,127-161` (tags). FFI `crates/zanshin-ffi/src/bookmarks.rs:129-163`, `tags.rs:139-160`. Dart `packages/zanshin_core/lib/src/ffi/bookmark.dart:20-37,217-223`, `tag.dart:97-112,191`. Docs `docs/ffi-abi.md` (~1804, ~1837; kept in sync by `crates/zanshin-ffi/tests/it/ffi_abi_doc_sync.rs`). Constructor sites: `app/lib/src/features/bookmarks/list_model.dart`, `app/lib/src/features/sync/push_sheet.dart`, `app/test/helpers/{fake_bookmark_list,fake_graph_search_source}.dart`, `app/widgetbook/folders/{bookmarks,graph}.dart`, `app/widgetbook/graph/fake_graph_search_source.dart`, tests in `app/test/features/{home,projects,bookmarks}/`.
- `app/lib/src/features/bookmarks/list_model.dart`: `_build` `:288-296` (`firstNode[changeId]`), `_row` `:303`, `_targets` `:258-286` (`change_id(…)` lookup, rejected for P11), `pick` `:149-159`, `_newAction` `:57-69` (`revsetTarget: row.key ?? target`), `newCommand` `:55`. Tags: tag `ListModel` over `RepoTagListSource` (`:384,:393`), both models in `ProjectScope` (`app/lib/src/features/home/project_scope.dart:84-85,122-125,346-365`). Layout lookup by commit id: `GraphTopologyView.indexOfCommitId` (`packages/zanshin_core/lib/src/ffi/graph_topology_view.dart:430`) — expose through `GraphLayout` if it is not there yet.
- Row widget `app/lib/src/features/bookmarks/bookmark_row_tile.dart`: `_RowContent` `:146-177` (trailing widget), `_RowBody` `:188` (Semantics label, `ZsTooltip`), `_RowState` `:510-520`, `_RowBox` `:379-439` (`minHeight: 40`). Reuse the warn-tag glyph of `ZsChip.warning` (`packages/zanshin_ui/lib/src/controls/zs_chip.dart:83-85,127,228-232`: `ZsTooltip` + `ZanshinIcon(ZI.tag, size: ZsIconSize.sm, color: colors.warn)`) and the wording pattern of `settingsImmutableChipTag` (`app_en.arb:2544`).
- Move picker row `app/lib/src/features/graph/graph_move_sheet.dart:616-623` (`indexOfKey(changeId)` misses a divergent target).
- Inspector meta `graph_inspector.dart:3840-3858` `_metaParents` (`indexOfKey(parentChangeId)`, else `_AbsentParent` `:3862,:3890`, ARB `inspectorParentAbsent` `app_en.arb:636`); gap callout `app/lib/src/features/graph/graph_gap_callout.dart:41-55` `graphGapHiddenParents` (same flaw), called from `graph_canvas.dart:1237`.
- DS: `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/chrome.jsx:164-197` `ZKRefTree` leaf (state mark `zs-bm-state`, no glyph today), `ui_kits/desktop/kit.css:74-97`, chip pattern `components/controls/{Chip.jsx:5-12,controls.css:88}`, `--warn` `tokens/colors.css:74,112`, changelog `readme.md` `## Sync` dated bullets (latest `:92`), `_ds_bundle.js` edited by hand as the 14.j chip entry (`readme.md:88`) did.

**P3 / P9 / T2 / 14.o — toasts, inspector previews, menu note**
- `graphShortIdOf` `app/lib/src/features/graph/graph_card.dart:318-326` (commit-id key → 12 hex; change id → max(prefix, 8)); wrapper `graph_inspector.dart:2047-2053`. Verb toasts `graph_toasts.dart:396` `_OutcomeText.id` → `_changeId` `:587-605`, `_prefix` `:581-585` (8 chars of a 40-hex key). Undo/Redo `opVerb` `:555-560`, `_fullChangeId` `:571`, `_shortIds` `:576-579` (only 32-letter ids). Tests `app/test/features/graph/graph_toasts_test.dart:22-25` (10-letter fixture ids), `:100-136`, `:350-369`, `:604-610`, `:693-733`; fake runner `_Actions` `:738-794` (`noOp`).
- No-op toast `graph_toasts.dart:269-272` (`outcome.undoable || undo/redo ? _text : 'Nothing changed.'`, comment cites `cli_util.rs:2852`); silent verbs `:207-212`; op restore text `:561-563`. Signal: `MutationResult.committed == false` (no `nothing_changed` on it). Rebase count: `crates/zanshin-jj/src/rebase.rs:629-660` `apply_move` drops `MoveCommitsStats.num_skipped_rebases` (`:645`); no-op returns `:734-744`; `MutationResult` schema `:2281-2302`, Rust `mutate.rs:61+`, Dart `packages/zanshin_core/lib/src/ffi/mutation_result.dart:205,258`. CLI: `cli/src/commands/rebase.rs:619-655` (`print_move_commits_stats`) @ v0.48.0; `operation/restore.rs:60-66` + `templates.op_summary`.
- P9: `graph_inspector.dart:1897-1910` `_fetch` (`changeActions(changeId)` while verbs run with the layout key), `:1991-1993`; Rust `change_actions` `crates/zanshin-jj/src/drop_actions.rs:670+` refuses a divergent change id on every row.
- T2: `graph_card_menu.dart:549-559` (`ZsMenuNote(strings.cardMenuImmutable, leading: HatchSwatch())`), entries built in `_CardMenuHostState.build` `:1527-1552`; `ImmutableReasons.reasonOf(operationId, commitId)` (`app/lib/src/features/graph/immutable_reasons.dart:64-145`, cached; `ImmutableReasonScope.maybeOf`), `ImmutableReasonBuilder` (`immutable_reason_builder.dart:12-38`), inspector flag `graph_inspector.dart:3041-3051` (`inspectorFlagImmutableReason`, "Immutable · {reason}", `app_en.arb:606`). Tests `app/test/features/graph/graph_card_menu_test.dart:148-180`.

**Test harnesses**
- Real worker widget tests: `app/test/features/graph/graph_real_repo_test.dart` (`ZanshinWorker.start()` → `WorkerProjectRepos(worker).open(path)` → `model.init(RepoGraphSource(repo), actions: RepoGraphActions(repo))` → `pumpWidget(shellHost(GraphView(model: model)))`, `_settle` `:309`). Fixture: `openFixtureRepo(worker, 'real-shapes')` (`app/test/helpers/fixture_repos.dart:13-27`, returns a raw `RepoHandle`). Real-repo verb mapping: `app/test/features/graph/graph_actions_test.dart:345+`. A divergent `@`: `edit` one divergent commit of `real-shapes` by its commit hex (`b997837f…` / `6f0da207…`).
- Bookmark panel tests (stand-ins only): `app/test/features/bookmarks/list_model_test.dart:106,138`, `list_rail_item_test.dart:249`; `app/test/helpers/fake_bookmark_list.dart:22,127,164`.

## Tasks & Acceptance

**Execution:**
- [x] Reproduce N2, P3, P4, P9 first (witness tests red against the baseline). Any that does not reproduce: no fix, reason in `## Auto Run Result`.
- [x] `crates/zanshin-parity/tests/oracle/{scenarios,main}.rs` + `crates/zanshin-jj/src/bookmark_ops.rs`, `repo.rs`, `crates/zanshin-ffi/src/bookmark_ops.rs`, `schemas/envelope.fbs`, Dart bridge, callers -- `--to` is revset text resolved like `resolve_single_rev`; scenarios `--to @-`, `--to <bookmark>`, `--to 'A|B'` (Refused), each with its expected outcome; update `parity!` and the count -- N1, criteria 1, 2.
- [x] `crates/zanshin-jj/src/op_support.rs` (+ call sites) -- `@` as a revision argument wherever the verbs take an id (see Design Notes); a `zanshin-jj` real-repo test and an oracle scenario `revert -r X -B @` with a divergent `@` -- N2, P4, criteria 5, 16.
- [x] `app/lib/src/features/graph/{graph_card_menu,graph_actions,graph_inspector,graph_view_model,graph_drag,graph_move_sheet}.dart` -- Move to… sends typed text and keeps pending/flash/toast sane for non-key text; the working-copy card keyed by a commit id runs its verbs with `@`; `GraphRevert` / `GraphNew()` send `@`; drag still sends the card key -- criteria 1, 4, 5, 16.
- [x] `graph_view_model.dart`, `graph_toasts.dart`, `app_en.arb` -- squash destination only from a direct first-parent edge of a node with one parent; else no flash, no selection move, toast "Squashed ‹X› into its parent" -- criteria 6, 7.
- [x] Schema/Rust/FFI/Dart `Bookmark` + `Tag` `target_commit_id`; `cargo make codegen`; `docs/ffi-abi.md` -- P11, criteria 8, 10, 14, 18.
- [x] `app/lib/src/features/bookmarks/{list_model,bookmark_row_tile}.dart`, `project_scope.dart` wiring, `app_en.arb` -- pick and New here by the target commit; same-name tag (local, and remote `name@remote`) hint glyph + tooltip + Semantics; New here hangs on the tag's commit when a tag shares the name -- criteria 8, 9, 10, 18.
- [x] `graph_move_sheet.dart`, `graph_inspector.dart` (`_metaParents`), `graph_gap_callout.dart` -- find bookmark targets by commit id and parents over direct edges -- criteria 12, 13, 14.
- [x] `graph_toasts.dart` (+ tests with 32-letter change ids and 40-hex commit ids) -- commit-id keys shortened as `graphShortIdOf`, in verb toasts and Undo/Redo -- criterion 15.
- [x] `graph_inspector.dart` -- previews (`changeActions`) asked with the id the verbs run with -- criterion 17.
- [x] `graph_card_menu.dart`, `app_en.arb` -- "Immutable · ‹reason›" from `ImmutableReasons`, "Immutable" before load or when unknown; update `graph_card_menu_test.dart:155,174` -- criterion 19.
- [x] `graph_toasts.dart` (wording table + comment citing v0.48.0 `cli/src/cli_util.rs:1283`), `crates/zanshin-jj/src/rebase.rs` + `MutationResult` field for skipped rebases (schema, FFI, Dart), op restore line -- criterion 20; `graph_toasts_test.dart` no-op test expects "No bookmarks to update." for `bookmark move`.
- [x] `_bmad-output/project-context.md` § Pin bump -- a step to check the no-op wordings against the CLI at the new tag, naming where the table lives -- criterion 21.
- [x] `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/{chrome.jsx,kit.css}`, `_ds_bundle.js`, `readme.md` -- `ZKRefTree` shows a bookmark row with the hint glyph and tooltip; dated readme entry, "not yet published" -- criterion 11.
- [x] Widgetbook use cases that construct `Bookmark`/`Tag` or the touched widgets follow the new fields; a bookmark-panel use case shows a row with the hint.
- [x] `docs/rust-error-codes.md` only if a code is added (none expected); plan `deferred:` -- the Marionette run of Move to… with `@-` and the catalogue look, for Ralph.

**Acceptance Criteria:**
- R17: WHEN the user types `@-` into Move to… for `b-mark` and confirms with ↩, the system shall move `b-mark` to `@-`'s commit through a real worker, and the sheet and the toast shall show `jj bookmark move b-mark --to @-`.
- R17: WHEN `--to` is `main` or `trunk()`, the system shall move the bookmark to the commit jj resolves the text to.
- R17: WHEN the parity oracle runs `--to @-`, `--to <bookmark name>` and `--to <revset of two commits>`, Zanshin and the CLI shall end in the same state, and both shall refuse the two-commit revset.
- R17: WHEN the user drops `b-mark` on a divergent card D with the move row, the system shall move it to D's commit.
- R17: IF `@` is divergent and a tracked file changed on disk since the graph loaded, WHEN the user runs New change on top from `@`'s card, THEN the new change's parent shall be the snapshot commit and the pre-snapshot commit shall stay hidden without a child.
- R17: WHEN X's only parent is hidden from the view, Squash into parent shall squash X into that parent, flash no card, keep the selection, and toast "Squashed ‹X› into its parent"; WHEN the parent is shown over a direct edge, it shall flash and select it and toast "Squashed ‹X› into ‹P›".
- R17: WHEN a bookmark row's name (or `name@remote`) is also a tag's, the row shall show the `--warn` `tag` glyph at its end at unchanged height with the tooltip "A tag is named ‹name› too. jj reads the name as the tag, so New change here starts on the tag's commit, ‹change id›.", and VoiceOver shall read that sentence with the row; a row without such a tag shall show no glyph.
- R17: WHEN the user runs New change here on such a row, the command shall be `jj new ‹name›`, the parent shall be the tag's commit, and the pending card, anchor and selection shall be on that commit's card.
- R17: WHEN the DS ref-tree kit is opened, it shall show a bookmark row with that glyph and tooltip.
- R17: WHEN a parent of C is a divergent commit shown in the graph, the inspector's meta line shall link its card with its shown id, and the gap callout shall not list it as hidden.
- R17: WHEN a bookmark points at one commit of a divergent change, the move picker row shall show that card's id and subject, and picking the panel row shall select and reveal that card, and New change here shall hang its pending card on it with that commit as parent.
- R17: WHEN a verb toast or an Undo/Redo toast names a commit-id key, it shall show its first 12 hex digits; a change id shall still show max(prefix, 8) characters.
- R17: IF `@` is divergent, WHEN the user reverts X from its card or runs New change without a target, THEN the system shall act as `jj revert -r X -B @` and `jj new` do, without refusal.
- R17: WHEN the inspector shows a divergent card whose parent is immutable, Squash shall be off with jj's preview reason for that commit.
- R17: WHEN the user opens an immutable card's menu, the note shall read "Immutable · ‹reason›" with the inspector flag's reason, and "Immutable" before it loads or when none is known.
- R17: WHEN a verb of the wording table writes no operation, its toast shall read the CLI's words for that verb (rebase: "Skipped rebase of {n} commits that were already in place." then "Nothing changed.", n counted as the CLI counts it; op restore: "Restored to operation: …" then "Nothing changed."), and its warnings shall stay.
- R17: WHEN a maintainer reads project-context.md § Pin bump, one step shall say to check the no-op wordings at the new tag and where the table lives.

## Implementation Notes

- `--to` (N1): `BookmarkMoveOptions.to` is `Option<String>` revset text, resolved as `advance_target` resolves its target (`parse_diagnosed` → `crate::push::single_commit`), so the refusals are the CLI's `resolve_single_rev` texts. The drag still sends the card key; a commit-id symbol of a hidden commit still resolves (`bookmark_move::move_to_a_hidden_commit_id_points_the_bookmark_at_it`, green with the change; no behaviour change, so no witness).
- `@` (N2, P4): `op_support::resolve_commit` takes the workspace name (from `Templates::workspace_name`) and reads the literal `@` (`op_support::WORKING_COPY`) as the workspace's working-copy commit in the transaction's repo, after the pre-verb snapshot. Every other id resolves as before. The app sends `@` (`graphWorkingCopySymbol`) through `graphRunKey` for the working-copy card when its key is not its change id (a divergent `@`), from the card menu and every inspector verb; `GraphRevert` sends `-B @` and `GraphNew()` sends `['@']` without reading `status()`. `GraphViewModel._cardKey` maps `@` back to the working-copy card for pending keys, flash, anchors and the follow-ups.
- N4: the squash destination is `_onlyDirectParent` (one parent, first edge direct); otherwise null: no flash, no selection move, toast `toastSquashedIntoParent`. Abandon and absorb keep `_firstParent`.
- P11 / §9.4: `Bookmark` and `Tag` carry `target_commit_id` (first add of the `RefTarget`, absent with `target`), schema → Rust → FFI → Dart, `docs/ffi-abi.md`. `GraphLayout.indexOfCommitId` (linear default; the backend layout asks its topology) finds a ref's own card; `graphShownParentOf` finds a parent over the node's direct edges by change id, used by the inspector meta line and the gap callout. The move picker row and the list model use the commit id first, then the change-id rule.
- N5: `ListModel.bookmark` takes the tag `ListModel` (`ProjectScope` wires it; disposed before the tag list). A bookmark row gets a `RefTagTwin` when a tag has its name (a local tag for a local row, a remote tag on the same remote for a remote row); the row shows the `--warn` `tag` glyph after its state with the tooltip `bookmarksTagTwin`, and the row's VoiceOver label reads the sentence. New change here on such a row runs `jj new ‹name›` and hangs its pending card on the tag's commit.
- P3: a commit-id key (hex only) shows 12 hex digits in verb toasts, and `_shortIds` cuts a 40-hex commit id in Undo/Redo text to 12, as `graphShortIdOf` does.
- P9: the inspector asks `changeActions` with `graphRunKey(layout, key)`, the id its verbs run with.
- T2: `_MenuAnchor` always builds through a `FutureBuilder` on `ImmutableReasons.reasonOf` (null future when the card is mutable or there is no scope), so the open menu keeps its place in the tree; the note reads `cardMenuImmutableReason` once the reason is known.
- 14.o: `_noOpWords` (by action type) and `_nothingChanged` in `graph_toasts.dart`, cited at v0.48.0; rebase's first line from the new `MutationResult.skipped_rebases` (filled by `rebase.rs` `apply_move` from jj-lib's `num_skipped_rebases`, printed only when not 0, as `print_move_commits_stats`); op restore's first line is its "Restored to operation" text. The pin-bump steps (project-context.md, step 9) name the table.
- Stand-ins corrected: `FakeBookmarkListSource` rows fill `targetCommitId`; `BookmarkRig` builds the tag model the app wires; the toast test runner `_Actions` fills `skippedRebases` for a rebase only; the inspector test `_Details.changeActions` refuses a divergent change id as the worker does.
- Rust test housekeeping the gate needed: `api_stability.rs` split one line into `take_warnings_resolves` (the test was 101 lines, over clippy's 100, at the baseline already); `bookmarks.rs` helpers take `impl Into<Target>` (clippy `unnecessary_wraps`).

## Auto Run Result

Status: built

**Summary:**
- Move to… sends typed revset text; `jj bookmark move --to` resolves it as the CLI does (`@-`, a bookmark, `trunk()`; two commits refused).
- A divergent `@` card runs its verbs with `@`, which the backend reads after the pre-verb snapshot; Revert and New without a target send `@`.
- Squash into parent names a parent only over a direct edge; otherwise "Squashed ‹X› into its parent", no flash, selection kept.
- Bookmarks and tags carry their target commit id; the move picker, the panel pick, New change here, the inspector's parents and the gap callout find the commit's own card.
- A bookmark row whose name a tag shares shows the warn tag glyph with a tooltip and a VoiceOver sentence.
- Toasts show 12 hex digits of a commit-id key, also in Undo/Redo; a verb that writes nothing shows the CLI's words for it.
- The inspector previews with the id its verbs run with; the immutable card menu names the reason.
- Reproduce-first findings: N2, P3, P4 and P9 all reproduced (witnesses below), so all were fixed. None is recorded as not reproducing.
- Follow-up review: the inspector composer's Split on a divergent `@` runs and shows `@` too; Move existing here… onto a divergent `@` toasts its 12-hex id, not `@`; the Witnesses list was audited and corrected, and the uncovered changes got witnesses.

**Files changed:** see the commit's `--stat`. In short:
- `schemas/envelope.fbs`, generated FFI/Dart code, `docs/ffi-abi.md`: `--to` is revset text; `Bookmark`/`Tag.target_commit_id`; `MutationResult.skipped_rebases`; `@` accepted as a change-id argument.
- `crates/zanshin-jj` (`bookmark_ops`, `op_support`, `bookmarks`, `view`, `mutate`, `rebase`, `template`, `repo`) and `crates/zanshin-ffi`: the backend side of the same.
- `crates/zanshin-parity/tests/oracle`: scenarios for `--to` and revert before a divergent `@`.
- `packages/zanshin_core`: bridge fields and docs.
- `app/lib/src/features/graph/*`: run key `@` for a divergent `@` (card menu, inspector, toolbar, app menu, sheets), squash destination, toasts (no-op words, 12-hex ids, `@` mapped back), immutable reason in the menu, parents and targets by commit id.
- `app/lib/src/features/bookmarks/*`, `home/project_scope.dart`, `app/lib/l10n/*`: the tag hint and its wiring.
- `app/test/**`, `packages/zanshin_core/test/**`, `crates/*/tests/**`: the witnesses.
- DS `ui_kits/desktop/{chrome.jsx,kit.css,data.js}`, `_ds_bundle.js`, `readme.md`: the ref-tree hint (not published).
- `_bmad-output/project-context.md`: pin-bump step 9 names the no-op wording table.

**Review findings:** 42 findings (high 0, medium 14, low 21, false 7). Patched: 9 medium entries and 9 low entries (see the Review Triage Log). Deferred in this pass: none (the four `deferred:` items come from the build). Rejected:
- false: criterion 5's mechanism (decision N2 rejects only successor mapping); criteria 6/7 and 8–10 without a worker (the app's send is unchanged); criterion 21 at v0.48.0 (Notes decision); changes outside the criteria (they follow from the mechanism); a drag onto a divergent `@` (Boundaries keep the drag); the remote-row tooltip wording (criterion 9 asks for it).
- low, not worth the cost: criterion 13 on the function, not the widget; criterion 17's corrected stand-in; criterion 18's hand layout; hand layouts in app tests; the ref menus' discarded reason query; `@` moved by another process before reload (decision N2 sends `@`); `--to` shadowed by a ref named like a full id.

**Follow-up review (2026-12-06):** done; 52 findings (high 0, medium 10, low 36, false 6), triaged in the Review Triage Log.
- Patched entries at entry verdict: medium 6 (the Move toast showing `@`; the composer's Split running the card key on a divergent `@`; tests for the name sheet and move picker `@`; tests for the inspector's Describe/Squash/Absorb/preview and the view model's `@` follow-ups; a witness for the `--to` refusal text; a witness for `Bookmark.target_commit_id`), low 9 (exact skipped-rebase count, doc rewrap, `docs/ffi-abi.md` notes, the merge branch of the squash destination, the `tagRow` field, the two Witnesses entries that could not fail on this diff, wrong line citations, the no-op rows for revert and duplicate).
- Deferred: the search palette's New change here (pre-existing), `graphShownParentOf`'s change-id fallback (pre-existing).
- Rejected: see the triage log; each row names its reason.
- Follow-up recommended: `false` (no high patched; a follow-up pass converges).

**Verification (after the patch round):**
- `cargo fmt --all --check`: clean. `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`: clean.
- `cargo make codegen`: exit 0.
- `cargo test -p zanshin-ffi`: 421 passed. `cargo test -p zanshin-jj --test it -- working_copy_argument:: bookmark_move:: rebase:: api_stability::`: 95 passed.
- `cargo test -p zanshin-parity --test oracle`: 622 passed.
- `cargo make --allow-private test-core`: 1250 passed; `test-core-analyze`: 0 findings.
- `cargo make --allow-private test-app`: 3324 passed; `test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on `app/{lib,test,widgetbook}` and `packages/zanshin_core/{lib,test}`: 0 changed.
- The full gate was not run (gate rule); the story loop runs it.
- Follow-up review: the checks under Verification Notes, "Follow-up review (2026-12-06) -- checks run".

**Residual risks:**
- Not checked in the running app or Widgetbook (deferred).
- The DS ref-tree hint was edited by hand and not rendered.
- The exact red output of the round-1 Rust and oracle witnesses was not kept.
- Criterion 1 says the toast shows `jj bookmark move b-mark --to @-`; the verb toast reads "Moved b-mark to @-" (verb toasts are sentences; the command is in the sheet and the Undo toast). Ralph's deferred check of Move to… should judge that.
- The follow-up pass ran no `zanshin-jj` or `zanshin-ffi` suite in full (only the mutated modules); their source is unchanged apart from a doc comment.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 42 findings — high 0, medium 14, low 21, false 7, maybe-false 0
- findings:
  - `[medium]` `[patch]` (intent-alignment) Criterion 1: the Move to… sheet test types `@-` and never confirms; the real-worker test starts at `GraphViewModel.run`, below the sheet; the typed-text toast has no test — grouped with the verification-gap sheet finding; patch: a sheet test confirmed with ↩ plus a toast test with typed text (see the patch round below).
  - `[low]` `[patch]` (intent-alignment) Criterion 4: no test that a drop onto a divergent card D moves the bookmark to D's commit, not its twin; the `to` path changed to revset text, so the commit-id symbol of a visible divergent commit needs its own check — patch: a `zanshin-jj` test on `real-shapes` with `to` = the second divergent commit's id.
  - `[false]` `[reject]` (intent-alignment) Criterion 5: the mechanism extends `zanshin-jj`'s resolver to read `@`, against "zanshin-jj stays as the CLI is"; the test calls `graphCardMenuEntries(...).onSelected` — the decision rejects the other option (mapping the replaced commit id to its successor) and keeps hidden-id resolution, which stays; reading `@` where a revision is taken is the CLI's own rule; `onSelected` is what the menu row's tap calls.
  - `[false]` `[reject]` (intent-alignment) Criteria 6/7: model and toast tests on hand layouts, no worker for jj's squash destination — the app still sends `jj squash -r X` without `--into`; only the app's flash/selection/toast destination changed, which the model test reads.
  - `[false]` `[reject]` (intent-alignment) Criteria 8–10: hand rows, no worker shows the new change's parent c1 — the app sends `jj new v1` as before (decision 14.j keeps jj's rule); the changed part is the hint and the pending card, both tested.
  - `[low]` `[patch]` (intent-alignment) The DS kit says a remote row never reads as a tag, against criterion 9 and the app — grouped with the blind-hunter DS finding; patch: comment and readme corrected.
  - `[low]` `[reject]` (intent-alignment) Criterion 13 is tested on `graphGapHiddenParents`, not the callout widget — the callout calls that function (`graph_canvas.dart`); a widget test would read the same list; not worth the cost.
  - `[low]` `[patch]` (intent-alignment) Criterion 15 (T35): the existing Undo/Redo toast tests still use the ten-letter `ovknlmrozz` — grouped with the verification-gap T35 finding; patch: switched to 32-letter ids.
  - `[low]` `[reject]` (intent-alignment) Criterion 17: the divergent refusal comes from the fake `_Details` — the stand-in was corrected to refuse a divergent change id as `drop_actions::change_actions` does; the defect is which id the inspector asks with.
  - `[low]` `[reject]` (intent-alignment) Criterion 18: hand layout, no worker for the parent — New change here sends the bookmark name as before; jj resolves it; the pick and the pending card are the changed parts and are tested.
  - `[low]` `[patch]` (intent-alignment) Criterion 20: not every verb of the table is exercised — grouped with the verification-gap bookmark-delete finding; patch: the bookmark-delete line added; the other uncovered rows fall back to "Nothing changed." or are unreachable (table column "When the app gets there").
  - `[false]` `[reject]` (intent-alignment) Criterion 21 cites v0.48.0 instead of v0.47.1, and the story was not given a wording list — the Notes decision of 2026-12-05 says to check and cite v0.48.0; the story's Notes already hold the table.
  - `[low]` `[reject]` (intent-alignment) App-side witnesses use hand layouts, not `real-shapes` — the plan's Boundaries name the shapes `real-shapes` lacks; the jj-side witnesses run on `real-shapes`; rebuilding the app tests on the fixture is churn with no defect named.
  - `[false]` `[reject]` (intent-alignment) Changes outside any criterion (`_cardKey`, the tag list wired into `ProjectScope`, the `api_stability` split) — each follows from a chosen mechanism or a clippy limit the gate needs; none is a deviation.
  - `[medium]` `[patch]` (verification-gap) The toolbar New button, the app menu's Change verbs, Create bookmark/tag here… and Move existing here… still send the divergent `@`'s pre-snapshot commit id (`new_change_button.dart:36,50`, `app_menu_model.dart:317-342`, `graph_card_menu.dart:1137,1144`) — patch: build their action ids through `graphRunKey`, with a real-repo toolbar witness and an app-menu test.
  - `[medium]` `[patch]` (verification-gap) The inspector's `_runKey` is never exercised on a divergent working-copy card — patch: inspector widget test (New on top, Abandon run with `@`).
  - `[medium]` `[patch]` (verification-gap) `GraphViewModel._cardKey` is untested (pending keys, anchor, flash, selection for `@`) — patch: fakeAsync view-model test.
  - `[medium]` `[patch]` (verification-gap) Move to… not tested from the sheet with ↩ to a worker; the typed-text toast branch untested — grouped with criterion 1 above.
  - `[medium]` `[patch]` (verification-gap) The bridge decode of `MutationResult.skippedRebases` is untested — patch: real-cdylib worker test.
  - `[medium]` `[patch]` (verification-gap) The bridge decode of `Tag.targetCommitId` is untested — patch: real-cdylib worker test.
  - `[medium]` `[patch]` (verification-gap) Nothing checks that `ProjectScope` passes the tag list into the bookmark list — patch: expectation in the scope-wiring test.
  - `[low]` `[patch]` (verification-gap) The no-op wording of `GraphBookmarkDelete` is untested — grouped with criterion 20 above.
  - `[low]` `[patch]` (verification-gap, other) T35: the Undo/Redo tests keep the ten-letter ids — grouped with criterion 15 above.
  - `[false]` `[reject]` (verification-gap, other) A drag onto a divergent `@` card sends the card's commit-id key — the story's Boundaries keep what a drag sends; the lens itself files it as a noted consequence.
  - `[low]` `[patch]` (blind-hunter) The DS kit's comment and readme say jj never reads `name@origin` as a tag — v0.48.0 `resolve_remote_symbol` reads the remote tag first; patch: corrected (grouped with the intent-alignment DS row).
  - `[medium]` `[patch]` (blind-hunter) A conflicted tag still gets the "starts on the tag's commit" hint and the pending card — v0.48.0 `TagResolver` → `to_resolved_ref` refuses a conflicted tag (`ConflictedRef`); patch: no twin for a conflicted tag.
  - `[low]` `[patch]` (blind-hunter) For a divergent `@`, the inspector shows `jj abandon <hex>` / `jj squash -r <hex>` but runs `@` (`graph_inspector.dart:1162,4795-4796,4912`) — patch: show the command of the action that runs.
  - `[low]` `[patch]` (blind-hunter) The card menu's `FutureBuilder` keeps the previous future's data while the new one waits, so the note can show another card's or a previous operation's reason — confirmed in Flutter's `FutureBuilder.didUpdateWidget`/`_subscribe` (`inState(waiting)` keeps `data`); patch: read `data` only when `done`.
  - `[low]` `[reject]` (blind-hunter) The ref menus also run the immutable-reason query and drop it — one cached revset count per popover on an immutable card; avoiding it means restructuring `_MenuAnchor`; no user-visible harm.
  - `[low]` `[patch]` (blind-hunter) The FFI contract does not document `@` as an accepted change-id argument — patch: one sentence in `docs/ffi-abi.md` and the public rustdoc.
  - `[medium]` `[patch]` (blind-hunter) A verb run as `@` from a divergent `@` card toasts "Abandoned @" — `_OutcomeText.id` shortens `@` as an id; the story's Boundaries keep the toast of a verb that wrote; patch: map `@` to the working-copy key first.
  - `[low]` `[patch]` (blind-hunter) `Repo::bookmark_move`'s rustdoc lacks the new `templates.commit_summary` config source — patch: added.
  - `[low]` `[patch]` (blind-hunter) The rewritten doc comment in `crates/zanshin-ffi/src/bookmark_ops.rs` keeps "Story 9.26" and runs ~140 characters (also the schema doc line) — patch: reference dropped, wrapped.
  - `[low]` `[patch]` (blind-hunter) Missing tests: `_tagsChanged`, `resolve_commit("@")` without a working-copy commit, verbs other than new/revert with `@` — patch: the `_tagsChanged` test and the no-working-copy test; the other verbs go through the one `resolve_commit` the new/revert witnesses already cover.
  - `[false]` `[reject]` (blind-hunter) The remote-row tooltip reads "A tag is named v1@origin too" — criterion 9 asks for criterion 8's tooltip "with `name@origin` as the name"; the text is the one the story asks for.
  - `[medium]` `[patch]` (edge-case-hunter) Conflicted same-name tag — grouped with the blind-hunter conflicted-tag row.
  - `[low]` `[patch]` (edge-case-hunter) `_MenuAnchor` FutureBuilder shows the previous card's reason while loading — grouped with the blind-hunter FutureBuilder row.
  - `[low]` `[reject]` (edge-case-hunter) Another process moves `@` before the reload, so a verb sent as `@` hits a commit the user never saw — decision N2 of 2026-12-05 chose to send `@`, as the CLI resolves it at run time; the intent excludes the alternative.
  - `[medium]` `[patch]` (edge-case-hunter) Toast shows `@` for a divergent `@` card — grouped with the blind-hunter toast row.
  - `[low]` `[reject]` (edge-case-hunter) `--to` card key shadowed by a ref with the same name — needs a tag or bookmark named exactly like a full hex id or change id; the CLI reads the same text the same way; a guard would add `commit_id(...)` wrapping for a case nobody meets.
  - `[medium]` `[patch]` (edge-case-hunter, claim) Criterion 15 claim: the divergent `@` card's toast shows `@`, not 12 hex — grouped with the blind-hunter toast row.
  - `[medium]` `[patch]` (edge-case-hunter, claim) Criterion 8/10 claim: a conflicted tag makes the hint and New's outcome contradict jj — grouped with the blind-hunter conflicted-tag row.
- patch round (implementation subagent, then re-verified here): every patch row above is applied.
  - Divergent `@`: the toolbar New button, `AppMenuModel.change()`, Create bookmark/tag here… and Move existing here… run with `graphRunKey` and show `@`; the inspector's New, Abandon and Squash show the command that runs; `GraphOutcome.workingCopyKey` lets the toast map `@` back to the 12-hex id.
  - Tests: Move to… from the sheet with ↩ to a real worker (`graph_real_repo_test.dart`), the typed-text toast, the inspector `@` verbs, `_cardKey` in the view model, the conflicted tag (`_tagTwin` gives no twin), the stale immutable reason (`FutureBuilder` reads `data` only when done), the `skippedRebases` and `Tag.targetCommitId` bridge decodes (real cdylib), the `ProjectScope` tag wiring, the tag-only reload, Undo/Redo with 32-letter ids, the bookmark-delete no-op line; `zanshin-jj` `working_copy_argument` gains the no-working-copy refusal and the move to the second divergent commit's id (both green at once: they confirm round-1 behaviour, not witnesses).
  - Docs: DS remote-row reason corrected (`chrome.jsx`, `_ds_bundle.js`, `readme.md`); `@` documented in `docs/ffi-abi.md` and the `ChangeId` rustdoc; `Repo::bookmark_move` names `templates.commit_summary`; "Story 9.26" dropped and lines wrapped (`bookmark_ops.rs`, `envelope.fbs`; codegen rerun).
  - Witnesses of this round: Verification Notes, "Review patch round -- witnesses".

### 2026-12-06 — Review pass (follow-up; lenses plus a witness audit of the Witnesses entries)
- verdicts: 52 findings — high 0, medium 10, low 36, false 6, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind-hunter) Move existing here… on a divergent `@` card sends `to: '@'` and the toast reads "Moved main to @": the typed-text branch of `bookmarkVerb` runs before `id()` maps `@` — patch: the branch skips `@` (`graph_toasts.dart`); toast test `:278`.
  - `[low]` `[reject]` (blind-hunter) `GraphOutcome.workingCopyKey` names the pre-snapshot commit, and is read after the run so a reload in between could name the new `@` — the toast names the card the user picked, which is the intended mapping; a reload landing inside the await is rare and the fix means capturing state before the run.
  - `[low]` `[reject]` (blind-hunter) The list model falls back to `firstNode[change id]` when the target commit is not shown, which for a divergent change is the twin — jj keeps a bookmarked commit visible, so this needs a view revset that hides it while showing its twin; the fallback is what keeps a row on its card while the layout lags a rewrite (Design Notes chose it).
  - `[low]` `[defer]` (blind-hunter) The search palette's New change here still hangs on the bookmark's change and shows no tag hint — pre-existing code this story did not touch; added to `deferred:`.
  - `[false]` `[reject]` (blind-hunter) A drag from or onto a divergent `@` still sends its commit-id key, with no `deferred:` entry — carried: the earlier row "A drag onto a divergent `@` card sends the card's commit-id key" (the story's Boundaries keep what a drag sends).
  - `[low]` `[reject]` (blind-hunter) Typed `--to` text enters `pendingKeys` and the flash set, against the Design Notes wording — no card has a key like `@-`, so nothing shows pending or flashes; the effect is the one the note asks for.
  - `[low]` `[reject]` (blind-hunter) Whether `to` is typed is read from the post-run layout, so a drop onto a hidden card that becomes visible toasts the raw 40-hex id — needs a drop onto a hidden card; shortening every hex-only text would also cut a typed bookmark named like `cafe`.
  - `[low]` `[reject]` (blind-hunter) `_tagTwin` scans every tag for every bookmark row — string compares per rebuild; no measured cost, an index adds state for a speed nobody reported.
  - `[low]` `[reject]` (blind-hunter) `working_copy_argument::at_without_a_working_copy_commit_is_refused` asserts only "working-copy commit" in the text — the test is listed as not a witness (it confirmed round-1 behaviour); tightening it changes no behaviour.
  - `[low]` `[patch]` (blind-hunter) `rebase_test.dart` asserts `skippedRebases > 0` where the CLI counts 2 — patch: expects 2.
  - `[low]` `[patch]` (blind-hunter) The `zanshin_bookmark_move` doc keeps a 125-character line (and in the generated `zanshin_ffi.h`, `bindings.dart`) — patch: rewrapped, `cargo make codegen` rerun.
  - `[low]` `[reject]` (blind-hunter) The plan's verification counts differ between rounds — plan-only; each count belongs to the round it is listed under, no code defect.
  - `[low]` `[patch]` (blind-hunter) `docs/ffi-abi.md` Dart notes name only `Bookmark.target` / `Tag.target` — patch: `targetCommitId` added to both notes.
  - `[low]` `[reject]` (edge-case-hunter) A conflicted same-name tag shows no hint while New change here fails with jj's `ConflictedRef` — jj's refusal reaches the user as an error; a hint for that case is a new string and row state for a rare repo shape.
  - `[low]` `[reject]` (edge-case-hunter) List-model fallback to another commit of the change — grouped with the blind-hunter fallback row.
  - `[false]` `[reject]` (edge-case-hunter) The move picker falls back to `indexOfKey(change id)` and shows another commit of the same change — a divergent change's cards are keyed by commit id, so that lookup finds none; a non-divergent change has one visible commit.
  - `[medium]` `[patch]` (edge-case-hunter) Toast shows `@` for a Move to `@` — grouped with the blind-hunter toast row.
  - `[low]` `[defer]` (edge-case-hunter) `graphShownParentOf` falls back to the parent's change id, so a hidden parent whose change has a shown successor links the successor — the fallback is the baseline lookup; added to `deferred:`.
  - `[low]` `[reject]` (edge-case-hunter) `@` moves in another process between building the menu and confirming — carried: decision N2 of 2026-12-05 sends `@`.
  - `[medium]` `[patch]` (edge-case-hunter, claim) The inspector composer's Split on a divergent `@` runs with the card's commit-id key (`_composer`), so it splits the commit the snapshot replaced — confirmed; patch: `_composer` runs and shows `graphRunKey` (`graph_inspector.dart`); composer test `:3811`.
  - `[low]` `[reject]` (edge-case-hunter, claim) Criterion 15: a Move toast to a hidden card's key may show 40 hex — grouped with the blind-hunter post-run-layout row.
  - `[medium]` `[patch]` (verification-gap) Create bookmark/tag here… and the move picker on a divergent `@` send `@`, untested — patch: `graph_card_menu_test.dart:981` and `graph_move_sheet_test.dart:224`, each seen red.
  - `[medium]` `[patch]` (verification-gap) The inspector's Describe, Squash, Absorb on a divergent `@` and the view model's squash destination / absorb follow-up for `@` are untested — patch: `graph_inspector_test.dart:1090-1099`, `graph_view_model_test.dart:1299,1307`, each seen red.
  - `[low]` `[reject]` (intent-alignment) Criterion 1's `main` / `trunk()` run through `model.run`, not the sheet — the sheet sends any text the same way and its path is witnessed with `@-`; jj's resolution of the names is on the real worker.
  - `[low]` `[reject]` (intent-alignment) Criterion 1's toast reads "Moved b-mark to @-", not the command — verb toasts render a sentence for every verb; the command shows in the sheet and in the Undo toast; the typed text is shown as typed.
  - `[low]` `[patch]` (intent-alignment) Criterion 4 has no drag/drop test — carried: the earlier row's patch (`working_copy_argument::a_bookmark_moved_to_a_divergent_commit_id_…`) stands; no new action.
  - `[false]` `[reject]` (intent-alignment) Criterion 6 not shown against jj — carried false.
  - `[low]` `[reject]` (intent-alignment) Criteria 8/9 on fake sources, not `real-shapes` — carried: hand layouts row.
  - `[low]` `[reject]` (intent-alignment) Criterion 10: anchor and selection on c1 not asserted — they follow `revsetTarget`, the same value the asserted pending key comes from; a second assertion reads the same field.
  - `[low]` `[reject]` (intent-alignment) Criterion 11: the DS kit never warns on remote rows — the kit's data has no remote tags; `deferred:` item 2 says so for Ralph's look.
  - `[low]` `[reject]` (intent-alignment) Criterion 13 on the function — carried reject.
  - `[low]` `[reject]` (intent-alignment) Criterion 14 on a hand layout — carried reject.
  - `[low]` `[reject]` (intent-alignment) Criterion 16 runs `GraphRevert` through `model.run`, not the card — the card row builds the same action; the changed part is the action's `-B @`, run against a real worker and the oracle.
  - `[low]` `[reject]` (intent-alignment) Criterion 17 by a stand-in — carried reject.
  - `[low]` `[reject]` (intent-alignment) Criterion 18: reveal and parent not on a real worker — carried reject.
  - `[false]` `[reject]` (intent-alignment) Criterion 20 leaves out abandon's "Skipping …" line — the plan's `deferred:` item 4 records it.
  - `[false]` `[reject]` (intent-alignment) `RecordingGraphActions` was not shown to accept `@` — it records and refuses by command text with no id check, so it accepts `@` and revset text as the worker does.
  - `[false]` `[reject]` (intent-alignment) Changes beyond the criteria (DI order, dispose order, `@` commands) — carried false.
  - `[low]` `[patch]` (witness-audit) The Undo/Redo 32-letter witness (`graph_toasts_test.dart:420,430`) passes at the baseline: `_shortIds` already cut 32-letter ids; the red came from removing pre-existing code — patch: the entry is restated as the T35 fixture correction; the 40-hex cut is witnessed by `:192`.
  - `[low]` `[patch]` (witness-audit) The real-repo Move to… witness cannot fail on this diff: the run path and the `@-` toast were the same at the baseline — patch: the entry is restated as a confirmation; the behaviour is witnessed by the oracle `bookmark_move_to_revset`.
  - `[low]` `[patch]` (witness-audit) The oracle `bookmark_move_to_two_commits_refused` passes at the baseline (it compares only `refused`) — grouped with the refusal-text row below.
  - `[low]` `[patch]` (witness-audit) Several cited lines are off (`graph_toasts_test` `:185/:190/:648/:668`, `graph_actions_test` `:1681/:1693`; `list_model_test :216` is the tag-hint test) — patch: corrected in the Verification Notes.
  - `[medium]` `[patch]` (witness-audit) The `--to` refusal's new code and CLI text (`RevsetResolutionError`, was `ChangeNotFound`) has no witness — patch: `bookmark_move::move_refuses_a_bad_from_or_to` run against the old resolver: red at `bookmark_move.rs:417` (`ChangeNotFound { id: "pqrs…" }`).
  - `[medium]` `[patch]` (witness-audit) `Bookmark.target_commit_id` has no witness at any layer — patch: seen red with each fill dropped: `real_shapes::a_bookmark_and_a_tag_name_the_commit_they_point_at` (`:86`, `None`), `bookmarks::an_untracked_remote_…` (`:578`, remote row), FFI `bookmarks_to_envelope_roundtrips_both_kinds` (`:286`), Dart `move_to_is_revset_text_…` (`null`).
  - `[medium]` `[patch]` (witness-audit) The name sheet and the move picker `@` run key — grouped with the verification-gap sheets row.
  - `[medium]` `[patch]` (witness-audit) The inspector's other `_runKey` sites and the preview `graphRunKey` wrapper — grouped with the verification-gap inspector row; the preview wrapper red at `graph_inspector_test.dart:1090`.
  - `[medium]` `[patch]` (witness-audit) `_cardKey` sites other than New/Abandon — grouped with the verification-gap inspector row (squash destination `:1299`, absorb follow-up `:1307`).
  - `[low]` `[patch]` (witness-audit) `_onlyDirectParent`'s merge branch is untested — patch: `graph_view_model_test.dart` "squash -r of a merge" red at `:978` (`p` selected).
  - `[low]` `[patch]` (witness-audit) The `_noOpWords` rows for revert and duplicate have no test and no note — patch: a "Not seen red" line (the app always sends explicit ids, so jj never reports nothing to revert or duplicate).
  - `[low]` `[patch]` (witness-audit) `tagRow` copying `targetCommitId` is untested — patch: `list_model_test.dart` tag-row test reads it; red without the line.
  - `[low]` `[reject]` (witness-audit) `BackendGraphLayout.indexOfCommitId` override is never reached by a test — it returns what the linear default returns, faster; dropping it changes no result.
  - `[low]` `[reject]` (witness-audit) `skipped_rebases` on a rebase that wrote is not pinned — nothing reads it on that path.
- patch round (applied here, the step-03 subagent of the earlier run is gone): every patch row above. Code: `graph_toasts.dart` (`@` in the Move toast), `graph_inspector.dart` (`_composer` runs `graphRunKey`), `crates/zanshin-ffi/src/bookmark_ops.rs` doc rewrap (+ codegen), `docs/ffi-abi.md`. Tests: listed under Verification Notes, "Follow-up review -- witnesses".

## Design Notes

- **`--to` is revset text** (Ralph's decision on N1 follows the CLI): resolve with `single_commit` exactly as `advance_target` does; `None` stays `@` (the CLI default). The drag keeps sending the card's key, which is a valid revset symbol (a change id, or a commit id — the commit-id symbol also names a hidden commit in jj 0.48; prove it with a test for a drag onto a hidden card, or record the result). In the app, pending keys, flash and selection use `to` only when it is a layout key; typed text that is not one gets no pending card and the toast names it as typed.
- **`@` as a revision argument** (Ralph's decision on N2: "the UI sends `@` for the working-copy card … each verb the card runs takes `@` as an absent id or a revset"): the smallest uniform form is that the id resolver in `zanshin-jj` accepts the literal `@` as the calling workspace's working-copy commit, read from the transaction's repo, i.e. after the pre-verb snapshot — the CLI's `@` in every revision argument. Every other id resolves exactly as today (a hidden commit id still resolves; decision 2026-12-05). Thread the workspace name to `op_support::resolve_commit` (from `Templates.workspace_name` or the verb's workspace) rather than adding per-verb `revsets` fields. Then the app sends `'@'` as the run id for the working-copy card when its key is a commit id (divergent `@`), for every card and inspector verb; `GraphRevert` sends `-B @` and `GraphNew()` sends `['@']` without reading `status()`. The view model maps `@` to the working-copy key for pending keys, flash and anchors. A plain (non-divergent) `@` card keeps its change id, so toasts of verbs that wrote stay unchanged.
- **Commit id on `Bookmark`/`Tag`** (decision 2026-12-05): filled from the same `RefTarget` as `target` (first add), absent when `target` is absent. The list model finds a row's card with the layout's commit-id lookup, falling back to today's change-id rule when the commit is not shown.
- **Parents by direct edges**: for the meta line and the gap callout, a `show` parent change id that equals `changeIdOf` of one of the node's direct-edge parents is that parent's key. `shortcut: two parents from one divergent change, one hidden — upgrade with parent commit ids on Change.`
- **No-op table**: one `const` map per action type in `graph_toasts.dart`, literals with `// l10n-ignore: jj's own words`; the pin-bump step names that file. Op restore: the CLI renders `templates.op_summary` (id short, end time, first description line); the toast renders it from the operation row the action carries — the same three parts.
- **Immutable reason in the menu**: read `ImmutableReasons.reasonOf` for the card when the menu opens; when the future completes while the menu is open, the note updates; until then "Immutable".

## Verification

**Commands:**
- `cargo test -p zanshin-jj` (or `--test it bookmark_move::` etc. while iterating), `cargo test -p zanshin-ffi`, `cargo test -p test-helpers` if touched -- expected: green
- `cargo test -p zanshin-parity --test oracle` -- expected: green, new scenarios included, count updated
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: generated files committed, no further diff
- `cargo make --allow-private test-core` (zanshin_core with the real cdylib) -- expected: green
- `flutter test` in `app/` for the touched test files, then the whole app suite once -- expected: green
- `flutter gen-l10n` in `app/` after ARB edits -- expected: regenerated files committed
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-core-analyze`, and `test-ui-analyze` if `packages/zanshin_ui` changed; `dart format --set-exit-if-changed` on touched packages -- expected: 0 findings, 0 changed

**Manual checks:**
- DS: `ZKRefTree` in `chrome.jsx` renders a bookmark row with the `--warn` tag glyph and the tooltip (read the JSX/CSS; no publish).

### Verification Notes

**Checks run (2026-12-06):**
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity -p zanshin-mcp --all-targets -- -D warnings` -- clean; again for `zanshin-jj` after the last test -- clean.
- `cargo fmt --all --check` -- clean.
- `cargo make codegen` -- exit 0, no further diff in the generated files.
- `cargo test -p zanshin-parity --test oracle` -- 249 passed (543 scenario ids).
- `cargo test -p zanshin-ffi` -- 421 + 0 passed.
- `cargo test -p zanshin-jj` (whole `it` target earlier in the run) -- green except `clone_cancel` / `network_cancel` under machine load; rerun alone (`--test it -- clone_cancel network_cancel`): 15 passed. `--test it bookmark_move::` after the hidden-commit test: 25 passed.
- `cargo test -p zanshin-mcp` -- green (no tests of its own).
- `cargo make --allow-private test-core` -- 1249 passed (after fixing the new test's commit-id pattern: the simple backend's ids are longer than 40 hex digits).
- `cargo make --allow-private test-core-analyze` -- 0 findings; `test-core-format` -- 0 changed.
- `flutter gen-l10n` in `app/` after the ARB edits; `dart run build_runner build --force-jit` for the inject graph (`main.inject.dart`, `test_component.inject.dart`).
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after fixing 17: member order, repeated expressions, a typedef, widget-returning method, complexity, directive order, comment references).
- `dart format --set-exit-if-changed` on `app/{lib,test,widgetbook}` and `packages/zanshin_core/{lib,test}` -- 0 changed.
- `cargo make test-app` (whole app suite, pinned env) -- 3314 passed. The first run failed one test, `hard_coded_strings_test.dart` (the toast's `'\n'` between the CLI's two lines), fixed with an `l10n-ignore`.

**Witnesses** (each seen red without its change; the change then put back or made):
- Oracle `bookmark_move_to_revset`, `bookmark_move_to_bookmark`, `revert_before_divergent_at` -- red against the baseline (Zanshin's outcome differed from the CLI's; the exact assertion text was not kept).
- `zanshin-jj` `working_copy_argument::new_on_at_hangs_on_the_snapshot_commit_and_leaves_the_replaced_one_hidden`, `::revert_before_at_lands_before_the_snapshot_commit` -- red against the baseline (`@` was not a revision argument; the exact assertion text was not kept).
- `zanshin-jj` `rebase::a_rebase_already_in_place_counts_the_commits_it_skipped` -- `left: 0, right: 2`.
- `list_model_test.dart` the divergent-target test -- `:182` `cdv1` instead of `cdv2`; the tag-hint test ("a bookmark whose name a tag shares …") -- `:216` `{'k2'}` instead of `{'k0'}`.
- `list_rail_item_test.dart` tag glyph test -- `Bad state: No element` (no glyph).
- `graph_move_sheet_test.dart` divergent target row -- 0 widgets with "now on bbbbbbbbbbbb second".
- `graph_inspector_test.dart` "a parent shown under its commit id (a divergent one) links its card with its shown id" -- 0 matching (plain text, no link).
- `graph_gaps_test.dart` hidden parents test -- `['dv', 'hidden…']` listed the shown divergent parent.
- `graph_actions_test.dart` "a divergent @ (real-shapes, real repo)" -- N2 `:1702` the new change's parent was not the snapshot commit (`b997837f…`); P4 `:1732` `GraphActionRefused` for the divergent change id (lines corrected in the follow-up review; the pass first cited the helper lines `:1681`, `:1693`).
- `graph_inspector_test.dart` "a divergent card: Squash refused with the preview of the card's own commit" (P9) -- `:924` `(true, 'Moves this change’s work into its parent …')` instead of `(false, 'Commit gggggggg is immutable')`.
- `graph_card_menu_test.dart` (T2) -- `:156` shape `note: Immutable` instead of `note: Immutable · trunk()`; widget test `:649` 0 widgets with "Immutable · trunk()".
- `graph_toasts_test.dart` -- squash into a hidden parent `:176` "Squashed vruxwmqvz into kxqpsytn"; commit-id key (P3) `:187` "Abandoned 01234567" and, with the verb fix kept, `:192` "Undid jj abandon 0123456789abcdef0123456789abcdef01234567"; no-op words `:673` "Nothing changed. · …" instead of "No bookmarks to update. · …"; rebase / op restore `:695` "Nothing changed." instead of the two lines (lines as of the follow-up review; first cited as `:185`, `:190`, `:648`, `:668`).
- `graph_view_model_test.dart` "squash -r whose parent is hidden …" (N4) -- `:958` selected `c` instead of `b`.
- Not seen red at the app level: `graph_actions_test.dart` "bookmark move --to takes revset text: @-, a bookmark name, trunk()" and `packages/zanshin_core` `move_to_is_revset_text_and_rows_carry_the_target_commit_id` were written after the Rust change; the oracle and `zanshin-jj` witnesses above cover the behaviour. `bookmark_move::move_to_a_hidden_commit_id_points_the_bookmark_at_it` confirms unchanged behaviour (no witness needed).

**Review patch round (2026-12-06) -- checks run:**
- `cargo make codegen` -- exit 0 (the `BookmarkMoveRequest` doc in `envelope.fbs` rewrapped).
- `cargo fmt --all --check` -- clean. `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` -- clean.
- `cargo test -p zanshin-ffi --test it ffi_abi_doc_sync::` -- 17 passed. `cargo test -p zanshin-jj --test it working_copy_argument::` -- 4 passed.
- `packages/zanshin_core`: `dart test test/worker/rebase_test.dart test/worker/tags_test.dart` (the `test-core` environment) -- 22 passed; `test-core-analyze` -- 0 findings; `test-core-format` -- 0 changed.
- `cargo make test-app` per file -- `app_menu_model_test` 33, `graph_actions_test` 74, `graph_inspector_test` 279, `graph_card_menu_test` 60, `graph_real_repo_test` 4, `graph_toasts_test` 42, `graph_view_model_test` 105, `graph_move_sheet_test` 15, `graph_view_controls_test` 40, `home_page_test` 49, `list_model_test` 24, `project_graph_host_test` 9: all passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after fixing 9: a `_NameSheetHost.build` complexity of 16, two `if` elements, directive order, a null check, a local type, a cascade, a tear-off, an obvious type). `dart format --set-exit-if-changed` on `app/{lib,test}` -- 0 changed.

**Review patch round -- witnesses** (each seen red without its change; the change then put back):
- `graph_actions_test.dart` "the toolbar New button hangs the change on the snapshot commit" -- `:1720` the parent was `b997837fb430…`, the commit from before the snapshot (`NewChangeButton` with `parent = layout.keyOf(at)`).
- `app_menu_model_test.dart` "a divergent @ (its card keyed by its commit id): Change › New Change runs `jj new @`" -- `:460` `parents` `['0123456789abcdef0123456789abcdef01234567']` instead of `['@']` (`change()` without `graphRunKey`).
- `graph_inspector_test.dart` "a divergent @ (its card keyed by its commit id): New change and Abandon run and show `@`" -- `:1080` `'jj new wwwwwwwwwwww'` instead of `'jj new @'` (`_runKey` returning the key).
- `graph_view_model_test.dart` "a divergent @ (its card keyed by its commit id): `@` names that card for pending, selection and abandon" -- `:1268` `pendingKeys` `{'@'}` instead of `{'ab12ab12ab12'}` (`_cardKey` passing `@` through).
- `graph_toasts_test.dart` "a verb run as `@` from a divergent @ …" -- `:276` "Abandoned @" instead of "Abandoned 0123456789ab" (`_OutcomeText.id` without the `workingCopyKey` mapping).
- Not a witness (corrected in the follow-up review): `graph_toasts_test.dart` Undo/Redo with 32-letter ids (`:420`, `:430`, `:474`, `:506`) passes at the baseline, which already cut 32-letter ids with `_shortIds`; the red came from removing that older call. It is the T35 fixture correction. The new 40-hex cut in `_shortIds` is witnessed by `:192` above.
- `graph_toasts_test.dart` typed Move to… text -- `:255` "Moved main to trunk() " instead of "Moved main to trunk() | @-" (typed text sent through the id branch).
- `graph_toasts_test.dart` no-op words -- `:677` "Nothing changed." instead of "No bookmarks to delete." (the `GraphBookmarkDelete` entry removed).
- Not a witness (corrected in the follow-up review): `graph_real_repo_test.dart` "Move to… a typed `@-` confirmed with ↩ moves the bookmark there and toasts what ran" (real worker; types into the sheet, confirms with `TextInputAction.done`; checks the sheet's command, the repo, the outcome's command and the toast "Moved b-mark to @-"). The app's run path, the sheet command and the `@-` toast were the same at the baseline, and its red (`:258`) came from a made-up mutation. It confirms the path end to end; the behaviour it covers, the Rust resolver, is witnessed by the oracle `bookmark_move_to_revset`.
- `list_model_test.dart` "a conflicted tag gives no hint …" -- `:226` a `RefTagTwin` instead of null (`_tagTwin` without `tag.conflicted`).
- `list_model_test.dart` "the hint follows the tag list when only it reloads …" -- `:237` null instead of `'k0'` (`_tagsChanged` doing nothing).
- `graph_card_menu_test.dart` "after a new operation the open menu shows the bare word until that operation's reason is read" -- `:677` 0 widgets with "Immutable" (the entries read `reason.data` without `connectionState == done`).
- `project_graph_host_test.dart` "the bookmark list checks the scope's tag list …" -- `:441` null instead of `'k0'` (`bookmarkList` without `tags:`).
- `packages/zanshin_core` `rebase_test.dart` `a_rebase_onto_the_parent_it_has_counts_the_skipped_commits` -- `:110` `0` (the `skippedRebases` decode line dropped). `tags_test.dart` `tagSet_on_at_…` -- `:59` null instead of the full commit id (the `targetCommitId` decode line dropped).
- Not seen red: `zanshin-jj` `working_copy_argument::at_without_a_working_copy_commit_is_refused` and `::a_bookmark_moved_to_a_divergent_commit_id_lands_on_that_commit_not_its_twin` passed at once; they confirm behaviour the round-1 change already had. Docs and comments (DS `chrome.jsx` / `_ds_bundle.js` / `readme.md`, `docs/ffi-abi.md`, the rustdoc, `envelope.fbs`, `bookmark_ops.rs`) change no behaviour.

**Follow-up review (2026-12-06) -- checks run:**
- `cargo make test-app` on `graph_toasts_test`, `graph_inspector_test`, `graph_view_model_test`, `graph_card_menu_test`, `graph_move_sheet_test`, `list_model_test` -- 529 passed.
- `packages/zanshin_core` (the `test-core` environment): `dart test test/worker/rebase_test.dart test/worker/bookmark_ops_test.dart` -- 38 passed.
- `cargo test -p zanshin-jj --test it bookmarks::` and `bookmark_move::move_refuses_a_bad_from_or_to`, `real_shapes::a_bookmark_and_a_tag_name_the_commit_they_point_at` -- run under mutation only (below); the source is unchanged.
- `cargo test -p zanshin-ffi --lib bookmarks` (under mutation, below); `cargo test -p zanshin-ffi --test it ffi_abi_doc_sync::` -- 17 passed.
- `cargo make codegen` -- exit 0 (doc rewrap in `zanshin_ffi.h`, `bindings.dart`). `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` -- clean. `cargo fmt --all --check` -- clean.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after one `cascade_invocations` fix in the new card-menu test); `test-core-analyze` -- 0 findings. `dart format --set-exit-if-changed` on `app/{lib,test}` and `packages/zanshin_core/{lib,test}` -- 0 changed.
- The full gate was not run (gate rule).

**Follow-up review -- witnesses** (each seen red without its change; the change then put back):
- `graph_toasts_test.dart` "a verb run as `@` from a divergent @ …" -- `:278` "Moved main to @" instead of "Moved main to 0123456789ab" (the Move toast's typed-text branch taking `@`).
- `graph_inspector_test.dart` "a divergent @ … the split runs and shows `@`" (composer) -- `:3809` `'jj split -r wwwwwwwwwwww -m \'\' root-file:a.txt'` without `graphRunKey` in `_composer`.
- `graph_inspector_test.dart` "a divergent @ … New change and Abandon run and show `@`", extended -- `:1090` previews `['wwwwwwwwwwww', 'wwwwwwwwwwww']` (no `graphRunKey` around `_previews`); `:1094` `GraphSquash` revision `wwwwwwwwwwww` (`squash` without `_runKey`); `:1096` `GraphAbsorb` id `wwwwwwwwwwww`; `:1099` `GraphDescribe` id `wwwwwwwwwwww` (`save` without `_runKey`).
- `graph_view_model_test.dart` "a divergent @ … `@` names that card …", extended -- `:1299` flash `[]` instead of `['b']` (`_onlyDirectParent` without `_cardKey`); `:1307` selection `ab12ab12ab12` instead of null (absorb follow-up without `_cardKey`).
- `graph_view_model_test.dart` "squash -r of a merge …" -- `:978` selected `p` instead of `m` (`_onlyDirectParent` without the `parentCountOf > 1` check).
- `graph_card_menu_test.dart` "a divergent @ …: Create bookmark here… runs and shows `-r @`" -- `:981` `GraphBookmarkCreate` revision `wwwwwwwwwwww` (`_NameSheetHost` confirming with `ask.key`).
- `graph_move_sheet_test.dart` "on a divergent @ … Move runs `--to @`" -- `:224` `to` `0123456789…` (confirm without `graphRunKey`).
- `list_model_test.dart` "a tag row maps jj tag list --all-remotes …" -- `:518` `(v1, k1, null, true)` (`tagRow` without `targetCommitId`).
- `zanshin-jj` `bookmark_move::move_refuses_a_bad_from_or_to` -- `bookmark_move.rs:417` `ChangeNotFound { id: "pqrstuvwxyzklmnopqrstuvwxyzklmno" }` with `r#move` resolving `to` as the baseline did (`resolve_or_wc` on a `ChangeId`).
- `zanshin-jj` `real_shapes::a_bookmark_and_a_tag_name_the_commit_they_point_at` -- `:86` `left: None` (local row's `target_commit_id` not filled); `bookmarks::an_untracked_remote_without_a_local_is_one_remote_row_without_distances` -- `:578` remote row `target_commit_id: None` (remote row not filled).
- `zanshin-ffi` `bookmarks::tests::bookmarks_to_envelope_roundtrips_both_kinds` -- `bookmarks.rs:286` "local target commit" `None` (encode dropped).
- `packages/zanshin_core` `move_to_is_revset_text_and_rows_carry_the_target_commit_id` -- `null` against `^[0-9a-f]{40,}$` (`_mapBookmark` without `targetCommitId`).
- `packages/zanshin_core` `rebase_test.dart` `a_rebase_onto_the_parent_it_has_counts_the_skipped_commits` now expects exactly 2 (green; the decode was seen red in the patch round).
- Not seen red: the `_noOpWords` rows for `GraphRevert` ("No revisions to revert.") and `GraphDuplicate` ("No revisions to duplicate."): the app always sends explicit ids, so jj never reports nothing to revert or duplicate; the rows keep the table complete for the pin-bump check. The doc rewrap and `docs/ffi-abi.md` notes change no behaviour.
