---
title: 'A change id looks the same everywhere: bold unique prefix, and /n when divergent or hidden'
type: bugfix
ticket: '53'
created: '2026-12-07'
status: built
baseline_revision: '9236f5d80649e40ac0c4879dced808712e9bf696'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-change-id-looks-the-same-everywhere-bold-unique-prefix-and.md
  - _bmad-output/implementation-artifacts/design/DESIGN-SYSTEM-SYNC.md
warnings: [oversized]
deferred:
  - summary: >-
      The design system's ghost, peek card, stack card and change card do not draw a change id with its real prefix
      length and /n, although ChangeId now takes both.
    evidence: |-
      DragGhost.jsx, PeekCard.jsx and StackCard.jsx cut the id themselves and always make two characters bold:
      `<b>{id.slice(0, 2)}</b>{id.slice(2, 8)}`. ChangeCard.jsx uses ChangeId but passes neither `prefix` nor `offset`.
      The app draws all four with its shared renderer, so its cards show what these components cannot. This existed
      before the story, which names only ChangeId and the "Ids." rule of the readme.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components: overlays/DragGhost.jsx:40,
      overlays/PeekCard.jsx:24, graph/StackCard.jsx:17, graph/ChangeCard.jsx:31
    severity: low
    resolved: >-
      2026-12-07 — fixed (plan-14-53-closing-run, commit b40338e9): the four components take the prefix length and the
      offset, and ChangeId draws every id.
---

<intent-contract>

## Intent

**Traces:** R1, C1, C2, C3

**Problem:** jj prints every short change id through one template (`format_short_change_id_with_change_offset`): unique prefix bold, the rest, `/n` bold when the commit is divergent or hidden. Zanshin has about a dozen renderers that differ: no `/n`, no bold, two bold characters where the prefix is unknown, two bold weights, or the commit id in the change id's place.

**Approach:** One renderer in `packages/zanshin_ui` draws, reads out and copies every change id from id + unique prefix length + offset. The worker sends the prefix length and the offset wherever it sends a change id the app shows. A test fails when other code cuts a change id for display. The design system follows (sync #44).

## Boundaries & Constraints

**Always:**
- The offset the app shows is jj's `commit.change_offset()`, present only when the commit is hidden or divergent (`cli/src/config/templates.toml:484-500` @ v0.48.0). `/n` is bold like the prefix. Unknown prefix: nothing is bold, `/n` included.
- One bold weight: 700, as the DS's `.zs-cid b`, with `fontVariations` set too (the fonts are variable).
- Lengths stay: max(prefix, 5) on cards, max(prefix, 8) elsewhere.
- VoiceOver labels read the same id as painted, `/n` included.
- Verbs run with the commit id (the layout key) of a divergent or hidden commit, never with `/n`: `/n` moves when the change is edited.
- The places that differ are reproduced first (C1): each place gets its failing widget test before its change.
- CLI parity is decided (C3): where the CLI's behaviour answers a question, follow it.
- Rules of `_bmad-output/project-context.md`: pass-through parameters, error registry, committed generated code through `cargo make codegen` only, strings through ARB, no story or ticket references in code comments, comments say why, controllers hold no widget or context.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change jj's own messages, the shown lengths, or how commit ids and operation ids look.
- Edit `_bmad-output/project-context.md` (the story loop applies its rule after the gate), publish the DS to claude.ai, edit `design/` study files or old sync entries.
- Put the check into the analyzer plugin: it lives in another repository.
- Rebuild toast timing or add the bell (ticket 14.54).
- Edit files with sed, perl, python or heredocs: Edit/Write only. No background commands. Never edit git config.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R1.1 | Divergent or hidden commit shown anywhere | id, prefix 2, offset 1 | `xs` bold, `ytzwlp`, `/1` bold, weight 700; label reads `xsytzwlp/1` | none |
| R1.2 | Change with one visible commit | offset null | bold prefix and rest, no `/n` | none |
| R1.3 | Inspector's parent link or a toast names a divergent commit | layout key is a commit id | change id with `/n`, not 12 hex digits | none |
| R1.4 | Worker reply with a shown change id | repo with a divergent change and a hidden commit | prefix length and offset as `jj log` prints them | existing error codes |
| R1.5 | Unknown prefix | prefix 0 | no character bold | none |
| R1.6 | Toast after a verb moved the offset | rebase of `x/1` | toast says `x/0` | the read after the verb fails: the toast still shows, with what the layout knows |
| R1.6b | Toast of an abandon | abandon `x/1` or `y` | named as before the verb (`x/1`, `y`): the CLI prints the list from the base repo (`abandon.rs:142-155` @ v0.48.0) | none |
| R1.7 | Shown command for a divergent or hidden commit | card menu, drag, inspector, push | `<change id>/<n>` shown; the verb gets the commit id | none |
| R1.8 | Copy change id | card menu, inspector header, parent's peek and menu | full id + `/n` when divergent or hidden, else the full id | clipboard failure popover shows the same text |
| R1.9 | Code outside the renderer cuts a change id | any `lib/` file of the app or `zanshin_ui` | a test fails with `file:line` | marker comment with a reason for commit ids, operation ids and other text |

</intent-contract>

## Code Map

Short forms: JJ = `crates/zanshin-jj/src`, FFI = `crates/zanshin-ffi/src`, CORE = `packages/zanshin_core/lib/src/ffi`, G = `app/lib/src/features/graph`, F = `app/lib/src/features`, UI = `packages/zanshin_ui/lib/src`, DS = `_bmad-output/implementation-artifacts/design_system`.

**Worker**
- `JJ/commit_meta.rs:196-237` `view_half` -- one `resolve_change_id` gives hidden, divergent, offset. Its `change_offset` is RAW (`Some(0)` for ordinary commits). Extract a `pub(crate)` fn (repo, commit id, change id) -> `Option<u32>` that applies the hidden-or-divergent rule; reuse it for every reply below. `prefix_len()` at :318. Leave the topology's raw offset as is (`G/backend_graph_layout.dart:218` applies the rule).
- `JJ/change.rs:242` `change_from_commit` -- callers change.rs:205, revset.rs:358, commit_views.rs:510 and :583 all have an `IdPrefixContext`. Already resolves the change id (:282). Parents are loaded here.
- `JJ/bookmarks.rs:581-643` (`Lister::change_of`), `JJ/view.rs:112-163` (`list_tags`, no prefix context yet; its caller `repo.rs:883` has `ctx`), `JJ/revset_search.rs:58`, `:229-286`, `JJ/push.rs:268`, `:353`, `:1951`, `:2134-2177`, `JJ/tag_ops.rs:147`.
- `jj_lib::evolution::accumulate_predecessors(new_ops, old_ops)` (`lib/src/evolution.rs` @ v0.48.0) -- new commit id → its predecessors as of `old_ops`, snapshot and foreign operations in between included.
- `JJ/commit_content.rs:142` `load_pinned`. Do NOT put the offset on `CommitContent`: the app caches it by commit id, and the offset depends on the operation.
- `schemas/envelope.fbs`: Change 1743, Bookmark 2004, Tag 2038, PushRef 2600, UnsignedCommit 2683, FoundChange 3373, FindChangesRequest 1633. flatc's Dart has no optional scalars.
- Encoders: `FFI/{change,bookmarks,tags,push,revset_search}.rs` (`FFI/change.rs:80` already has a fn named `change_offset`, a FlatBuffers offset). Decoders: `CORE/{change,bookmark,tag,git_push_result,revset_search}.dart`; handle and worker: `packages/zanshin_core/lib/src/worker/{repo_handle,worker_command,zanshin_worker}.dart` (`findChanges`).
- Rust literals that break on new fields sit in `tests/it/api_stability.rs`, `tests/it/{bookmarks,tag_ops,view,push}.rs` and the FFI files' inline tests. `docs/ffi-abi.md` lists fields by hand: 1813, 1854, 1902, 1934, 2336 and the Change table.
- Behaviour tests to extend: `crates/zanshin-jj/tests/it/{change,commit_views,revset_search,tag_ops,push,bookmarks,real_shapes}.rs`; `graph.rs:736` (`cli_row`) and `:1167` show the divergent-and-hidden pattern. Helpers in `crates/test-helpers/src/lib.rs`: `add_divergent_twin` :572, `describe_commit` :521, `abandon_commit` :596, `set_local_bookmark` :681, `set_tag` :694. Fixture `real-shapes`: divergent `xsytzwlp…` (prefix 2, offsets 0 and 1, bookmark `refactor`), hidden `mtvmklpo…` (prefix 1, offset 1).

**App: places that show a change id**
- Cards: `G/graph_card.dart:484` `idParts`, `G/render_graph_card.dart:894` `_idItem` (a painter: needs spans), `G/graph_stack_card.dart:611`, `:623`, `G/graph_stack_popover.dart:439`, `G/graph_peek.dart:418` -- `/n` shown, not bold.
- `G/graph_gap_callout.dart:244` `_NodeRow`; `:290` `_HiddenRow`, fed by `graphGapHiddenParents` (:42, ids only, called at `G/graph_canvas.dart:1237`).
- `G/graph_menu_id.dart` (caller `G/graph_card_menu.dart:1075`), `G/graph_inspector.dart:2750` `_CopyIdText` / `:2998` `_HeaderIds` (the same widget draws the commit id, which must not change), `:3847` `_parentInLayout` / `:4159` `_ParentLinkId`, `:3880` / `:3898` `_AbsentParent`, labels at `:2738`, `:3919`, `:4127`, `:6205`.
- `G/graph_search_field.dart:2240` `_ChangeId` (callers :1727, :1805; fallback prefix 2 at :1805, :2129). It gets the layout KEY: a divergent row shows commit hex with the change prefix's length bold. `G/graph_search_index.dart:183` `GraphSearchChange` needs change id and offset; hits beyond the layout are keyed by change id (`G/graph_search_controller.dart:467`), so two divergent hits collapse in `_mergeFound` (index :82). Key them as `keyOf` does (commit id when the offset is present).
- Same-name tag sentence `bookmarksTagTwin`: `G/graph_search_index.dart:259-283` + field :1791; `F/bookmarks/list_model.dart:391` `RefTagTwin.shortId` + `F/bookmarks/bookmark_row_tile.dart:193`, `:233`, `:407`. Shown in a tooltip: `UI/controls/zs_tooltip.dart` and `zs_tooltip_bubble.dart` take a plain `String message`.
- `F/bookmarks/bookmark_row_tile.dart:715` `_sub`; prefix from a separate `findChanges` read (`list_model.dart:285-300`, fallback 2 at :362) that the new fields make unnecessary; `tagRow` (:471) copies Tag to Bookmark field by field; `F/bookmarks/list_rail_item.dart:210-222`.
- `G/graph_move_sheet.dart:620-651` (`moveSheetNowOn`), `G/graph_ref_popover.dart:296` (`nameSheetOn`; id from `graph_name_sheet.dart:123`, `graph_move_sheet.dart:172`, `list_rail_item.dart:222`; the same string feeds shown commands).
- `UI/controls/zs_drag_ghost.dart:388` `_ChangeId` (`GraphChangeDrag` in `G/graph_drag.dart` has no offset; caller `G/graph_view.dart:753`; weight without `fontVariations`).
- `G/graph_toasts.dart` `_OutcomeText.id` :493, `_shortIds` :707, `_prefix` :715, `_changeId` :727; `G/graph_view_model.dart:748-815` (`_execute`, `_done`), `:913` (`_succeeded`).
- `F/sync/push_sheet.dart:1487`, `:1513` `_idSpans`, `:1534`. `F/home/project_scope.dart:332` fills `PushChangeTarget.rev` from `targetName` (a CUT key); it is both shown (push_sheet.dart:493, 1102, 1161) and RUN (push_sheet_model.dart:170, 171, 648): split shown and run.
- `F/undo_timeline/operation_changes_model.dart:76`, `:249` `summaryOf`, `:1084`, `:1124` -- plain strings from a `show` at HEAD; `jj op show` renders them against the shown operation's repo.
- `F/settings/settings_view_model.dart:857` + `immutable_heads.dart:135`, `:170` -- shows only the prefix as text.
- `G/graph_view_model.dart:1519` `targetName` (native menu bar and in-app menu names; cuts the key).
- Shown commands: `graphShortIdOf` (`G/graph_card.dart:321`) and `graphShortId` (`G/graph_inspector.dart:2065`) are display only; no caller runs or looks up with them. Fixing them fixes card menu, inspector, new-change button and drag commands. `graphRunKey` runs a divergent `@` as `@` and shows `@`: keep.
- Copy: `G/graph_card_menu.dart:621`; `G/graph_inspector.dart:3014` → `:2834`; parent `:4042`, `:4119`; absent parent `:3916`.
- `toastSlot` / `toastSpan` (`F/shell/shell_toasts.dart`) put a styled span into an ARB sentence.

**Tests and stand-ins**
- `recordedFixtureLayout('real-shapes')` (`app/test/helpers/recorded_fixture_layout.dart`), `handLayout` (`app/test/features/graph/graph_harness.dart:76`, takes `flags`, `offsets`, `prefixLengths`), `openFixtureRepo` (`app/test/helpers/fixture_repos.dart`), a real divergent `@` in `graph_actions_test.dart:1661-1760`. Hand layouts that set divergent/hidden flags without offsets break the real rule: give them offsets.
- Central fakes: `app/test/helpers/{fake_bookmark_list,fake_graph_search_source,scripted_graph_source,fake_undo_timeline,fake_remote_sync}.dart`, `app/widgetbook/graph/fake_*.dart`, `app/widgetbook/folders/*.dart`; conformance tests in `app/test/conformance/`.
- `MutationResult` is copied field by field at `graph_actions.dart:1035` and `graph_view_model.dart:67`.
- Pattern for the check: `app/test/process_spawn_guard_test.dart` (regex scan of `app/lib` and every `packages/*/lib`, blanks comments and strings, reports `file:line`, tests its own matcher, asserts files were scanned).

**DS**
- `DS/components/graph/{ChangeId.jsx,ChangeId.d.ts,ChangeId.prompt.md,graph.css,graph.card.html}`, `DS/_ds_bundle.js:2408-2424` (block by hand, source hash in the first line), `DS/_adherence.oxlintrc.json:114-115`, `:480`, `DS/readme.md:139` "Ids." and the dated Sync lines above "Products / surfaces", `DS/components/graph/ChangeCard.jsx:31`.

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_ui/lib/src/controls/zs_change_id.dart` (+ export, + test) -- the shared renderer: a value of id, prefix length and offset together with its short text, its text for copying (full id + `/n`), its span, and a widget -- one place cuts, styles and reads out a change id
- [x] `crates/zanshin-jj/src/{commit_meta,change,bookmarks,view,revset_search,push,tag_ops}.rs` + `tests/it` -- prefix length and shown offset on `Change` (its parents too), `Bookmark`, `Tag`, `FoundChange`, `PushRef` (before and after), `UnsignedCommit`; tests compare with `jj log`'s rule on a repo with a divergent change and a hidden commit
- [x] `crates/zanshin-jj/src/revset_search.rs` -- `find_changes` takes an optional `since` operation (see Design Notes) -- a toast can name a rewritten commit exactly
- [x] `schemas/envelope.fbs`, `crates/zanshin-ffi/src/*`, generated code, `packages/zanshin_core/lib/src/**`, `docs/ffi-abi.md` + tests on both sides -- carry the new fields and the `since` parameter; a real-worker test in `packages/zanshin_core/test` opens `real-shapes` and reads every reply of R1.4
- [x] `app/lib/src/features/graph/**`, `bookmarks/**`, `sync/**`, `undo_timeline/**`, `settings/**`, `home/project_scope.dart`, `packages/zanshin_ui/lib/src/controls/zs_drag_ghost.dart`, `zs_tooltip*.dart` -- every place of the Code Map uses the renderer; remove the local cutters, the fallback of 2 and the bookmark list's extra prefix read
- [x] `app/lib/src/features/graph/{graph_actions,graph_view_model,graph_toasts}.dart` -- toasts name commits as they are after the verb
- [x] `app/lib/src/features/{home,sync}/**` -- the Push window shows the short id with `/n` and runs with the full key
- [x] `app/test/change_id_guard_test.dart` -- the check of R1.9; first run it against the code before the change and record which of today's cutters it names
- [x] `app/test/**`, `app/widgetbook/**` -- one widget test per place (painted text, weights, label) on a divergent commit; stand-ins and hand layouts corrected; a catalogue use case shows the renderer's states
- [x] `_bmad-output/implementation-artifacts/design_system/**` -- `ChangeId` `offset` (`.jsx`, `.d.ts`, `.prompt.md`, `graph.css`, card, `_ds_bundle.js` block, adherence list), the "Ids." rule, a dated Sync line for #44

**Acceptance Criteria:**
- R1-1: WHEN any place shows the change id of a divergent or hidden commit, the system shall show the unique prefix bold, the rest, and `/n` bold, with the same weight everywhere, and VoiceOver shall read the same id.
- R1-2: WHEN any place shows the change id of a change with one visible commit, the system shall show no `/n`.
- R1-3: WHEN the inspector's parent link or a toast names a divergent or hidden commit, the system shall show its change id with `/n`.
- R1-4: WHEN the worker replies with search hits, push rows, bookmark and tag rows, a change and its parents, or what the operation view shows, the reply shall carry the prefix length and the offset that `jj log` prints.
- R1-5: IF the unique prefix length is unknown, THEN the system shall make no character bold.
- R1-6: WHEN a toast names a commit whose offset the verb moved, the system shall show the new offset.
- R1-7: WHEN a shown command names a divergent or hidden commit, the command shall read `<change id>/<n>` and the verb shall run with the commit id.
- R1-8: WHEN the user copies the change id of a divergent or hidden commit, the clipboard shall hold the full change id with `/n`; for any other change it shall hold the full change id.
- R1-9: IF Dart code outside the renderer cuts a change id for display, THEN a test shall fail and name the file and line.
- R1-10: The design system's `ChangeId` shall take the offset, and the readme's "Ids." rule shall say where `/n` shows.

## Implementation Notes

- **`since` does not use `accumulate_predecessors`.** Over several operations it starts only from the commits the last operation wrote, so it misses a commit that an earlier one rewrote (a snapshot of `@` before a verb that leaves `@` alone). `revset_search.rs` walks the operations with `jj_lib::op_walk::walk_ancestors_range` and follows their recorded rewrites forward instead.
- **The wire field of a bookmark's and a tag's offset is `target_change_offset`.** `target_offset` would collide with the setter `addTargetOffset` that flatc's Dart writes for the string `target`. The Rust structs and the Dart models call it `target_offset` and `targetOffset`.
- **`RecordedGraphLayout` asserts jj's rule**: exactly the hidden and the divergent nodes have an offset. This finds every hand layout that breaks it.
- **The toast's name read sits on `GraphSource`** (`findChanges`), the rules in `graph_outcome_names.dart`. A squashed or absorbed source that jj abandoned is named as before the verb, like the targets of an abandon. The menu's Undo and Redo use the same names.
- **No layout lands while a toast's names are read.** The watcher reports the verb's operation during that read. Its layout would land before the outcome, which holds the selection and the hints for it. `GraphViewModel` holds the layout, as it does during a drag, and requests it with the outcome.
- **The operation view reads the names once**, together with its `show`.
- **Settings' heads line shows max(prefix, 8) characters** with the prefix bold. Before, it showed the prefix alone. Two divergent heads stay two labels.
- **The menu's Undo names a `/n` that moved.** `new` on one parent, `edit` and `describe` read the names after the verb too, but only when a name had a `/n` before it. Without one they read nothing.
- **A go-to of a hidden commit leads to its change.** `graphGoToKey` takes the commit's card, else the card of its change. Beyond the view, `all()` lacks the hidden commit, so the go-to lands on the change there.
- **Recent entries beyond the view are looked up** with one `findChanges` when the list opens. While only the commit id is known, the row does not show. It stays away when jj no longer knows the commit.
- **The bookmark list keeps a `findChanges` read, but only for targets with a `/n`.** A `/n` also stands on a hidden commit, so it does not say "divergent". More than one visible commit does.
- **Known limit:** the DS `ChangeCard` does not pass an offset on to `ChangeId` (deferred).

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 38 findings — high 0, medium 13, low 15, false 9, maybe-false 1
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` Go-to of a remote bookmark on a hidden commit lands nowhere — `graphGoToKey` now falls back to the card of the change, in the view and in `all()`
    - `[medium]` `[patch]` A hidden remote target outside the layout reads as "divergent" — the list now counts the visible commits of a target with a `/n`
    - `[low]` `[reject]` A ref row shows the hidden commit's `/n`, while a pick goes to the visible card — the id is the one jj prints for the ref's target, and that card is the only one to go to, as before the story
    - `[medium]` `[patch]` Recent stores a commit id that goes stale — the lookup finds the commit by its old id and leads to the change's card
    - `[medium]` `[patch]` A commit id stands in the change id's place in Recent — the row waits for the lookup. The `targetName` fallback is not reached, because the outcome holds the names from before the verb
    - `[false]` `[reject]` An unexpected error in the name read discards the success — only `ZanshinFfiException` and `RepoHandleClosedError` can come out of that read, and both are caught
    - `[false]` `[reject]` The toast waits for the name read, whose cost is unmeasured — measured on `large-10k-commits`, all 10 002 commits shown, unoptimized build: 62 ms, beside 265 ms for the topology that every verb reads anyway
    - `[low]` `[reject]` Settings loses its heads line when `logDefaults` or the short-prefixes revset is broken — unlikely in everyday use, and the fix adds guards for that state
    - `[maybe-false]` `[reject]` Extra lookups per `Change` and parent slow long lists down — they are index lookups; a timing of `eval_revset` on a large repo would settle it, and it would be low
    - `[low]` `[reject]` The name read picks one commit when a change id in an undone command matches several — happens only when the change became divergent since, and a change id in a command is shown without `/n`
    - `[low]` `[reject]` Two ways put an id into a sentence (`within`, `toastSpan`) — no wrong output shown; merging them rebuilds the toasts' slots
    - `[false]` `[reject]` VoiceOver reads the full commit id, but the short change id — the story forbids changing how commit ids look and read
    - `[low]` `[reject]` Tag tests compare `target_prefix_len` with itself — `change_id_look::bookmark_and_tag_rows_carry_their_targets_look` asserts the value itself
    - `[low]` `[patch]` Story numbers in rewritten comments, overlong doc lines, `boldMarks` in two packages — comments corrected in `push_sheet.dart`, `list_model.dart`, `zs_drag_ghost.dart` and `envelope.fbs`. The helper stays twice: two packages' test folders cannot share it
  - Edge Case Hunter
    - `[medium]` `[patch]` Go-to of a ref on a hidden commit lands nowhere — as Blind Hunter's first
    - `[medium]` `[patch]` A search hit that is a hidden commit goes nowhere — the same fix: `_change` uses `graphGoToKey`
    - `[medium]` `[patch]` A hidden remote target reads as "divergent" — as Blind Hunter's second
    - `[medium]` `[patch]` The toast of an absorb that emptied its source shows the `/0` of a hidden commit — `abandoned_change_ids` is always empty for an absorb, so a source that was not rewritten counts as abandoned and keeps its name
    - `[low]` `[reject]` Settings loses its heads line when a config read fails — as Blind Hunter's
    - `[low]` `[patch]` `workingCopyKey` is read after the verb, from a layout that may have landed meanwhile — it now comes from the layout the verb ran on
    - `[low]` `[reject]` U+E000 in a subject is taken for a slot in Move to… — a private-use character no one types in a subject; the fix adds escaping
  - Verification Gap
    - `[medium]` `[patch]` No test shows Recent with a divergent commit outside the view — widget test added with the fix
    - `[medium]` `[patch]` No test moves the offset of a divergent `@` run as `@` — toast test added
    - `[medium]` `[patch]` No test lets a layout in flight answer during the name read — view model test added
    - `[low]` `[patch]` "Nothing to push" is tested only with `@` — widget test with a divergent target added
    - `[low]` `[patch]` The argument of the change row's dry run is untested for a divergent change — asserted in the same test
    - `[low]` `[patch]` No test says which operation the prefix lengths of `find_changes` with `since` come from — `since_answers_the_prefix_of_the_later_operation` added
    - `[medium]` `[patch]` Other: a Recent row shows a commit id today — as Blind Hunter's Recent findings
  - Intent Alignment
    - `[medium]` `[patch]` The menu's "Undo Describe x/1" keeps the old `/n` after the describe moved it — the names are read after these verbs when a name has a `/n`
    - `[false]` `[reject]` Abandoned commits keep their names from before — decided in R1.6b, as `jj abandon` prints them
    - `[false]` `[reject]` The commands in Undo and Redo toasts are plain text — a command is plain text in every place (Design Notes)
    - `[false]` `[reject]` "As `jj log` prints" is compared through the topology, not the CLI — `graph.rs` compares that topology with the CLI's output
    - `[false]` `[reject]` The bold id in a tag hint is tested on the tooltip, not in place — the rows' tests assert the id handed to the tooltip, the tooltip's test how it paints
    - `[false]` `[reject]` The inspector header's label is the short id now — required: VoiceOver reads the id as painted
    - `[false]` `[reject]` The heads line in Settings is 8 characters long now — the story's length outside cards
    - `[low]` `[reject]` The check misses a cut that starts at a variable — documented in the test; a wider rule would flag every text cut
    - `[low]` `[defer]` DS ghost, peek card and stack card cut ids themselves, `ChangeCard` passes no offset — existed before the story; see `deferred`
    - `[low]` `[patch]` The DS `ChangeId` comment still says that search rows bold the typed prefix — corrected in the component and the bundle

### 2026-12-07 — Review pass (follow-up)
- verdicts: 52 findings — high 0, medium 11, low 30, false 11, maybe-false 0
- findings:
  - Blind Hunter
    - `[false]` `[reject]` The inspector header sets the commit id's prefix at 600 beside the change id's 700 — the story forbids changing how commit ids look
    - `[false]` `[reject]` The header reads its two ids out differently — carried: the story forbids changing how commit ids read
    - `[false]` `[reject]` The bookmark list's bold parts are `textMuted`, not `--text` — the story fixes the weight, not the colour; that line was `textMuted` before, and cards have their own colour too
    - `[false]` `[reject]` A verb waits for the name read without a time limit — carried: measured, 62 ms with 10 002 commits
    - `[false]` `[reject]` An unexpected error in the name read discards the success — carried: only the two caught types can come out of it
    - `[low]` `[reject]` A change id that became divergent gets one of several names — carried: only when it became divergent since
    - `[low]` `[reject]` `graphKeysLookup` may cut its answer at four commits per key — needs more than four visible commits of each change on average
    - `[low]` `[reject]` Abandoning both commits of a divergent change plus a hidden one jj skips loses the prefix and `/n` in the toast — rare, and the fix adds a branch
    - `[low]` `[reject]` A bad `revsets.short-prefixes` is swallowed in more reads — the graph already warns about it, and the lengths are the CLI's fallback, which the parity test now compares
    - `[false]` `[reject]` The prefix index can fail a whole read — only a failing index or store does that; a set that does not resolve falls back
    - `[low]` `[reject]` `since` does not follow operations without recorded predecessors — needs an old jj's operation between the layout and the verb
    - `[low]` `[patch]` The DS contradicts itself about search rows — `ChangeId.d.ts`, `ChangeId.prompt.md` and the ui kit's `search.jsx` (with its part of the bundle) now set the unique prefix bold, whatever was typed
    - `[low]` `[defer]` DS `ChangeCard`, menu and Push dialog pass no offset — carried: see `deferred`
    - `[low]` `[reject]` U+E000 in a subject is taken for a slot — carried: no one types it
    - `[medium]` `[patch]` A Recent row that jj finds late moves the rows below it under the keyboard row, so ↩ goes to another change — the keyboard row now stays on its entry
  - Edge Case Hunter
    - `[medium]` `[patch]` Go-to of a hidden commit whose change sits in a folded stack of `all()` lands nowhere — the request kept only the commit id's stack open; it now keeps the change id's open too
    - `[low]` `[reject]` After a Redo the toast and the menu show the `/n` of a commit hidden again — decided in the Design Notes: resolved at the new operation, as `jj log` prints it there
    - `[medium]` `[patch]` The Recent lookup answers after the keyboard row moved — as Blind Hunter's last
    - `[low]` `[reject]` Go-to where `all()` has neither key selects nothing — as before the story; the fix adds another request
    - `[low]` `[reject]` Settings loses its heads line when a config read fails — carried: unlikely, and the fix adds guards
    - `[low]` `[reject]` The check misses a cut through a variable (`chars.take(8)`) — carried: documented in the test
    - `[false]` `[reject]` An undo timeline row shows the raw command — `jj op log` prints the recorded arguments as they are
  - Verification Gap
    - `[low]` `[patch]` The commit id's prefix in the inspector header is untested — tests with a prefix of 3 and of 10 added
    - `[low]` `[patch]` The new change in the toast of a split is untested — toast test added
    - `[medium]` `[patch]` No test asks `since` about a commit squashed into another change — `since_answers_a_commit_squashed_into_another_change_as_itself` added
    - `[low]` `[patch]` No test shows Recent with a full change id beyond the view — widget test added
    - `[medium]` `[patch]` No test drags a divergent or hidden card — widget test added: the command shows `/n`, the verb gets the commit id
  - Intent Alignment
    - `[medium]` `[patch]` "As `jj log` prints" is compared with Zanshin's own topology, not with the CLI — true, and the first pass was wrong to reject it: the goldens of `graph.rs` have no `/n` and do not react to a prefix of at most 8. The parity oracle now compares changes, parents, topology rows, search hits, bookmarks and tags with the pinned CLI (`zanshin-parity`, `change_id_look.rs`), with the default, a custom and an unresolvable `revsets.short-prefixes`. No difference found
    - `[low]` `[patch]` The inspector's commands are untested for a divergent change — widget test added
    - `[medium]` `[patch]` The drag source is untested — as Verification Gap's last
    - `[low]` `[patch]` `ChangeId.d.ts` says that a search row bolds what was typed — as Blind Hunter's
    - `[false]` `[reject]` The card menu's verbs are tested through `onSelected`, not a click — that callback is what a click calls, and the menu's own tests click
    - `[low]` `[reject]` The check works on text patterns — carried: documented in the test
    - `[false]` `[reject]` A verb on the working copy shows `@`, not its change id — the command that runs says `@`
    - `[false]` `[reject]` Commands carry no bold — carried: plain text in every place (Design Notes)
    - `[false]` `[reject]` A commit id jj does not find stays 12 digits — decided in the Design Notes
  - Witness audit (this run's request: 78 entries read against their tests; 72 can fail on the change they are listed for)
    - `[medium]` `[patch]` `a_change_and_its_parents_…` cannot fail on a parent's `/n`: no parent in it has one — parity test and a core test with a divergent parent added
    - `[medium]` `[patch]` `bookmark_and_tag_rows_…` cannot fail on the look of a remote row — parity test and a core test with a rewritten remote bookmark added
    - `[medium]` `[patch]` `a_row_and_the_sign_plan_…` cannot fail on the `/n` of the commit a push moves off — `push::a_row_carries_the_offset_of_the_hidden_commit_it_moves_off` added
    - `[low]` `[patch]` No entry for the prefix lengths within a custom or unresolvable `revsets.short-prefixes` — the two parity tests
    - `[low]` `[patch]` No entry for the short-prefixes of the name read — the stand-in records them, the toast test asserts them
    - `[low]` `[patch]` No entry for an absorb source that jj rewrote — toast test added
    - `[low]` `[patch]` No entry for the new change of a split — as Verification Gap's second
    - `[low]` `[patch]` No entry for the menu's Redo, and Undo after a Redo, of a commit the graph does not show — menu test added
    - `[medium]` `[patch]` No entry for the drag source — as Verification Gap's last
    - `[low]` `[patch]` No entry for the commands of the name popover and Move to… on a divergent card — widget tests added
    - `[low]` `[patch]` No entry for the `/n` of a divergent head in Settings — the real-worker test now makes one
    - `[low]` `[patch]` No entry for a full change id in Recent — as Verification Gap's fourth
    - `[low]` `[patch]` No entry for "no `/n` in the bookmark list, no lookup" — model test added
    - `[low]` `[patch]` No entry for a change id in an undone command, and for a project that closes during the operation view's name read — both tested now
    - `[low]` `[reject]` Four small branches have no entry: the limit of the key lookup, the order of its keys, two commits of one change in one outcome, a bookmark's target that left the graph — each needs a state that everyday use hardly reaches
    - `[low]` `[patch]` Six tests of the story are missing from "Witnesses" — each seen failing in this run and listed

## Auto Run Result

Status: built

**Summary:** Every place in the app that shows a change id now uses one renderer, `ZsChangeId`: the unique prefix bold, the rest, and `/n` bold when the commit is divergent or hidden. VoiceOver, copy and shown commands use the same value. The worker sends the prefix length and the offset with every change id the app shows. A toast names a commit as it is after the verb. A test fails when other code cuts a change id.

**Files changed:**
- `packages/zanshin_ui/lib/src/controls/zs_change_id.dart`: the renderer; `zs_drag_ghost.dart` and `zs_tooltip*.dart` use it
- `crates/zanshin-jj/src`: prefix length and offset on `Change` and its parents, `Bookmark`, `Tag`, `FoundChange`, `PushRef` and `UnsignedCommit`; `find_changes` takes `since`
- `schemas/envelope.fbs`, `crates/zanshin-ffi/src`, `packages/zanshin_core/lib/src`, `docs/ffi-abi.md`: the new fields and `since` on the wire
- `app/lib/src/features/graph/graph_change_id.dart`: change ids from the layout and from replies, and the key of a go-to
- `app/lib/src/features/graph/graph_outcome_names.dart`: the names a toast and the menu's Undo use
- `app/lib/src/features/{graph,bookmarks,sync,undo_timeline,settings,home}`, `app/lib/src/app/menu`: each place uses the renderer; `graph_menu_id.dart` is gone
- `app/test/change_id_guard_test.dart`: the check; further tests, stand-ins and catalogue pages in `app/test` and `app/widgetbook`
- `_bmad-output/implementation-artifacts/design_system`: `ChangeId` takes `offset`, the "Ids." rule, a Sync line for #44
- Follow-up review: `graph_view_model.dart` and `graph_search_field.dart` (two fixes), `crates/zanshin-parity/tests/oracle/change_id_look.rs` (new: the looks against the pinned CLI), tests in `zanshin-jj`, `zanshin_core` and `app`, and the DS texts and ui kit about search rows

**Review findings, follow-up pass:** 52 from four lenses and an audit of the "Witnesses" list.
- Patched: 22 entries, none high, 8 medium and 14 low. Two are defects in the app, both medium: a go-to of a hidden commit landed nowhere when its change sat in a folded stack of `all()`, and a Recent row that arrived late moved the keyboard row to another entry. One corrects the design system's text about search rows. The other 19 add tests or "Witnesses" entries; three of them replace entries whose test could not fail on the change it was listed for (a parent's `/n`, the looks of remote bookmark and tag rows, the `/n` of the commit a push moves off).
- Deferred: none new; one finding is already in `deferred`.
- Rejected: 23. Each row of the triage log with `[reject]` gives its reason.

**Review findings, first pass:** 38 from four lenses.
- Patched: 13 entries, 7 of them medium and 6 low. Medium: go-to of a hidden commit, "divergent" on a hidden remote target, commit ids in Recent, the toast of an absorb that emptied its source, the old `/n` in the menu's Undo, and two missing tests (a divergent `@` run as `@`, a layout in flight during the name read). Low: the `@` key of an outcome, three missing tests, comments, the DS comment.
- Deferred: 1, the design-system components that draw a change id without its real prefix and `/n`.
- Rejected: 18. Each row of the triage log with `[reject]` gives its reason.

**Follow-up review recommendation:** false. The follow-up pass patched no high entry (8 medium, 14 low). The first pass had recommended it because no reviewer had read the lookups and go-to rules that its patches added; they have been read now, and both app defects of this pass were in them.

**Verification:** the targeted checks under "Verification notes" passed. The full gate did not run, by the loop's gate rule.

**Residual risks:**
- The coverage ratchet has not measured the new Rust lines.
- The go-to rules and the Recent lookup are tested against stand-ins only, the folded stack by the keys of the request.
- The looks were checked only in images of the catalogue in Night. The Paper theme, the running catalogue and the DS card in a browser were not checked.

## Design Notes

- **Wire:** an offset is `int` with default `-1` = none, in scalars and in the parents' parallel vectors. 0 is a valid offset, and flatc's Dart has no optional scalars. In Dart it is `int?`; an absent prefix length is 0 = unknown. New Dart constructor fields are optional, so hand-built values keep compiling; `tagRow` and other field-by-field copies must pass them on.
- **`findChanges(since:)`:** without it the read is as today. With it the expression is evaluated at `since`, and each found commit is answered as `operationId` has it: itself when it is still visible there, else the visible commit with the same change id that `accumulate_predecessors(operationId, since)` derives from it, else itself (now hidden). The reply says which commit at `since` each entry stands for. One read then gives the toast change id, prefix and offset, and it needs no new FFI function. Guessing in Dart fails when both divergent commits were rewritten.
- **Toast names:** the view model takes the layout's operation before the verb runs, reads the names after it and before the outcome is published, and puts them on `GraphOutcome`. A failed or closed read never turns the success into a refusal. Verbs whose toast names no change (`new` on one parent, `edit`, `describe`) read nothing. Abandon keeps the names from before the verb. Undo and Redo show the command that ran; a commit id in it reads as change id + `/n`, resolved at the new operation, or stays 12 digits when unknown.
- **Operation view:** names come from `findChanges` pinned at the shown operation, as `jj op show` renders them; when that read is refused, from `Change`'s own fields.
- **Commands stay plain text:** an id inside a shown command or the native menu bar cannot or does not carry weight; it uses the renderer's text. Sentences Flutter draws (tooltips, popover heads, labels of the Push window) use its span.
- **The check** must catch the cutters of today whatever the receiver is called (`id`, `target`, `key`, `full`, `short`, `change`, `parents[i]`, `match[0]!`). Prefer a broad rule with a marker comment and a reason for commit ids, operation ids and plain text over a narrow one that misses cases; leave out forms that cannot show an id (trimming the last character).

## Verification

**Commands:**
- `cargo make codegen` -- expected: only the flatc outputs change (and doc comments in the header and bindings)
- `cargo test -p zanshin-jj`, `cargo test -p zanshin-ffi`, `cargo test -p zanshin-mcp` -- expected: pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `flutter test` in `app/`, `packages/zanshin_ui/`; `flutter test` or `dart test` in `packages/zanshin_core/` -- expected: pass
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` per touched package -- expected: no change

**Manual checks (if no CLI):**
- Run the catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`), open the touched use cases with `zanshinCatalogue.open` through Marionette, and compare with the DS card: prefix and `/n` equally bold, one word, no gap.

### Verification notes

**Witnesses** (test: the failure seen without the change)

Worker, `crates/zanshin-jj/tests/it`:
- `change_id_look::a_change_and_its_parents_carry_the_look_jj_log_prints`: parents, left `[(0, None)]`, right `[(1, None)]`
- `change_id_look::show_evolog_and_get_change_carry_it_too`: left `(2, None)`, right `(2, Some(0))`
- `change_id_look::bookmark_and_tag_rows_carry_their_targets_look`: left `(0, None)`, right `(1, None)`
- `change_id_look::search_hits_carry_the_look`: left `(0, None)`, right `(2, None)`
- `change_id_look::since_answers_a_rewritten_divergent_commit_with_its_new_offset`: left `("6f0da207…", Some(2))`, right `("d08c542f…", Some(0))`
- `change_id_look::since_follows_rewrites_of_every_operation_in_between`: left `("6f0da207…", Some(4))`, right `("53b78708…", Some(0))`
- `change_id_look::since_answers_an_abandoned_commit_as_itself_and_reads_the_earlier_view`: left `"b997837f…"`, right `"6f0da207…"`
- `push::a_row_and_the_sign_plan_carry_the_offset_of_a_divergent_commit`: `(1, None)` at the offset precondition

FFI, `crates/zanshin-ffi` (offset encoder stubbed to -1; `since` ignored for the last one):
- `change::tests::change_to_envelope_conflicted_roundtrips_all_fields`: left `(3, -1)`, right `(3, 0)`
- `bookmarks::tests::bookmarks_to_envelope_roundtrips_both_kinds`: left `(3, -1)`, right `(3, 1)`
- `tags::tests::tags_to_envelope_roundtrips_both_kinds`: left `(2, -1)`, right `(2, 0)`
- `push::tests::a_push_outcome_round_trips_through_the_wire`: left `-1`, right `2`
- `revset_search::tests::found_changes_roundtrip_every_field_in_order`: left `(-1, -1)`, right `(0, -1)`
- `revset_search_ffi::find_since_names_the_rewritten_commit_and_refuses_an_unknown_operation`: left `"b997837f…"`, right `"970de507…"`

Core, `packages/zanshin_core/test/worker/change_id_look_test.dart` (real worker, decoders not yet reading the fields):
- `a change and its parents`: the offsets and parents' prefixes missing
- `bookmark and tag rows`: expected the target's look, actual `(0, null)`
- `search hits, and since follows a rewritten commit`: `(1, null)` instead of `(1, 1)` for the hidden commit
- `push rows and the commits a push would sign`: expected `(2, 0)`, actual `(2, null)`

Renderer, `packages/zanshin_ui/test/controls`:
- `zs_change_id_test.dart`, `the unique prefix and /n are bold, the rest is not`, `max(prefix, length) characters show …`, `the widget paints one line …`: expected `*xs*ytzwlp*/1*`, actual `xsytzwlp/1` (asterisks mark weight 700 on both `fontWeight` and the `wght` axis)
- `zs_drag_ghost_test.dart`, `a change: @ badge, the id with its bold prefix and /n, the subject`: no `*ovk*nlmro*/1*`, actual `ovknlmro`
- `zs_tooltip_test.dart`, `a change id in the sentence shows its bold prefix and /n`: expected `It starts on *xs*ytzwlp*/1*.`, actual `It starts on xsytzwlp/1.`

App, `app/test/features/graph/graph_change_id_test.dart`:
- `the card`: expected `*xs*ytzwlp*/1*`, actual `*xs*ytzwlp/1`
- `the stack card and its list`: expected `*xs*ytz*/1*‥*xs*ytz*/0*`, actual `*xs*ytz/1‥*xs*ytz/0`
- `the peek`: no `*xs*ytzwlp*/1*`, actual `*xs*ytzwlp/1`
- `the gap callout: the child's row and the hidden parents'`: no value matching `*xs*ytzwlp*/1*`
- `in the graph the card menu's head`, `in the graph the drag ghost`: no `*xs*ytzwlp*/1*`
- `a shown command names the commit as jj log does; the verb runs with the commit id`: expected `jj abandon xsytzwlp/1`, actual `jj abandon 6f0da20758eb`
- `Copy › Change id puts the whole id with /n on the clipboard`: expected `xsytzwlpqyyrxxymnunsotsyzwqylrpm/1`, actual without `/1`

App, `app/test/features/graph/graph_inspector_test.dart`:
- `the header reads the short change id …`: expected `*mmm*mmmmm`, actual `mmmmmmmm` (weight 600)
- `a divergent or hidden commit's change id shows, reads out and copies its /n`: expected `*v*vvvvvvv*/1*`, actual `vvvvvvvv`
- `a parent outside the layout …`: expected `*z*zzzzzzz*/3*`, actual `zzzzzzzz`
- `a hidden card (keyed by its commit id) above an indirect edge …`: expected `*x*xxxxxxx`, actual `xxxxxxxx`
- `a hidden parent whose change has another, shown commit …`: expected `*p*ppppppp*/1*`, actual `pppppppp`
- `a merge of two commits of one divergent change …`: expected `*v*vvvvvvv*/0*`, actual `vvvvvvvv`
- `a divergent parent links its card with the change id and /n its card shows, and copies it whole`: expected `*v*vvvvvvv*/1*`, actual `vvvvvvvv/1`

App, name popover, Move to… and bookmark list:
- `graph_change_id_test.dart`, `in the graph the name popover's head`: expected a start of `on *xs*ytzwlp*/1*`, actual `on xsytzwlp/1 about 6f0da207…`
- `graph_move_sheet_test.dart`, `a bookmark on the second commit of a divergent change shows that card's id and subject`: expected `now on *yy*yyyyyy*/1* second`, actual `now on yyyyyyyy/1 second`
- `list_rail_item_test.dart`, `a row, its tag hint and its rename head show the bold prefix and /n of a divergent commit`: expected `*xs*ytzwlp*/1* · about cxsytzwlpqyyr`, actual `xsytzwlp · about cxsytzwlpqyyr`
- `list_model_test.dart`, `a tag row maps jj tag list --all-remotes …`: expected `(2, 1)`, actual `(0, null)`

App, search:
- `graph_search_field_test.dart`, `a row shows its change id with the bold prefix and /n, and finds a divergent change by it`: `Bad state: No element`; the same failure once more with `graphKeyOf` always answering the change id, because the two divergent hits collapse

App, toasts, `graph_toasts_test.dart`, before the change:
- `abandon: …`: expected `Abandoned *ovk*nlmro`, actual `Abandoned ovknlmro`
- `a prefix longer than 8 shows in full; …`: expected `Abandoned *vruxwmqvz* and zzzzzzzz`, actual `Abandoned vruxwmqvz and zzzzzzzz`
- `the divergent and the hidden card … read as their change id with /n …`: expected `Squashed *nn*nnnnnn*/1* into *kx*qpsytn`, actual `Squashed d0d0d0d0d0d0 into kxqpsytn`
- `a read jj refuses leaves the success, …`: expected `Moved *nn*nnnnnn*/1* onto *kx*qpsytn`, actual `Moved d0d0d0d0d0d0 onto kxqpsytn`
- `an abandoned commit keeps its name from before, …`: expected `Abandoned *nn*nnnnnn*/1* and *ovk*nlmro`, actual `Abandoned d0d0d0d0d0d0 and ovknlmro`
- `of the targets the ones jj abandoned, …`: expected an end of `Abandoned *nn*nnnnnn*/1*`, actual `Abandoned nnnnnnnn`
- `a squashed source that jj abandoned keeps its name too, …`: expected `Squashed *ovk*nlmro into *kx*qpsytn`, actual `Squashed ovknlmro into kxqpsytn`

App, toasts, with the read after the verb taken out:
- `graph_toasts_test.dart`, `the offset the verb moved, …`: expected `Moved *nnn*nnnnn*/0* onto *kx*qpsytn`, actual `Moved *nn*nnnnnn*/1* onto *kx*qpsytn`
- `graph_toasts_test.dart`, `the change a revert made, …`: expected `*tt*tttttt`, actual `tttttttt`
- `graph_toasts_test.dart`, `Undo and Redo show a commit id in the command as its change id with /n`: expected `Undid jj abandon nnnnnnnn/3`, actual `…/1`
- `graph_actions_test.dart` (real worker, R1.6), `the toast of a rebase names the divergent commit with the /n it has after the rebase`: expected `Moved *xs*ytzwlp*/0* onto *y*oumxusx`, actual `Moved *xs*ytzwlp*/2* onto *y*oumxusx`

App, the graph while a toast's names are read (found when the checks ran again: `graph_real_repo_test.dart`, `an untouched composer whose description changed unseen …`, failed in 2 of 4 runs at `!inspector.composerSettling`, and passed 8 of 8 after the fix):
- `graph_view_model_test.dart`, `the watcher's layout waits while the toast's names are read, so the outcome's hints ride with it`: expected the layout from before the verb, actual the new operation's

App, menu and Push window:
- `app_menu_model_test.dart`, `a divergent selection: the Change items and Undo name its change id with /n, the verb gets its commit id`: `Bad state: No element` (no such menu item)
- `push_sheet_test.dart`, `a forward move names both change ids, …`: expected `move forward from *qp*vuntsm aaaaaaaaaaaa to *ks*xypqwm bbbbbbbbbbbb`, actual without bold
- `push_sheet_test.dart`, `a divergent commit shows its /n in the move, the skipped commits and the change row, which runs with its commit id`: no match for `move forward from *xs*ytzwlp*/1* …` and the two other texts
- `push_sheet_test.dart`, `Story 11.30: the dry run's sign plan …`: expected `*qq*qqqqqq cccccccccccc`, actual `qqqqqqqq cccccccccccc`
- `project_graph_host_test.dart`, `a divergent selection's change row shows its change id with /n and runs with its commit id`: expected `rev: 6f0da20758eb351b…`, actual `(rev: 6f0da207, shown: 6f0da207)`

App, operation view and Settings:
- `operation_changes_model_test.dart`, `a row and a ref line show the bold prefix and the /n of the shown operation, read out the same; a refused read leaves the commit's own`: expected `['+ *xs*ytzwlp aaaaaaaa New', '− *xs*ytzwlp*/1* bbbbbbbb Old']`, actual `['+ xsytzwlp aaaaaaaa New', '− xsytzwlp bbbbbbbb Old']`
- `settings_window_test.dart`, `the hints name this repository's matches; the heads stand under the count and follow a write`: expected `['main · v1.0.0 · *kx*yzlmno*/1*']`, actual `['main · v1.0.0 · kxyzlmno/1']`
- `graph_actions_test.dart` (real worker, read at the head operation for this run), `the operation view names each commit as it was at the shown operation, not as a later one left it`: offsets expected `null` and `1`, actual `1` and `2`
- `repo_settings_reads_test.dart` (real worker, offset left out for this run), `revsetMembers maps each commit's refs, change id with prefix and /n, and root flag`: expected `kmxuslul/1`, actual `kmxuslul`
- `repo_settings_reads_test.dart` (real worker, `revsets.short-prefixes = "@"`, the read given `revsets.log` instead for this run), `the prefix follows the effective revsets.short-prefixes, here and in the operation view`: Settings failed at its `ZsChangeId(at, prefix: 1)`; with Settings put back, the operation view failed with expected `1`, actual `2`

Review patches (each change taken back for one run):
- `graph_search_field_test.dart`, `a remote bookmark and a hit on a commit rewritten since show its /n and go to the card of its change, in the view`: expected `GraphDefaultSearch`, actual `GraphAllView`; `…, beyond the view`: expected `'qqonrsvtpmwl'` selected, actual `null`
- `graph_search_field_test.dart`, `a Recent go-to of a divergent commit beyond the view shows its change id with /n, never its commit id`: expected one row before the lookup answers, actual 4
- `list_model_test.dart`, `a remote bookmark on a commit rewritten since keeps its distance, not "divergent", and its pick lands on the card of the change`: expected `diverged`, actual `divergent`
- `graph_toasts_test.dart`, `an absorb's emptied source too, …`: expected `Absorbed *ovk*nlmro into 1 change`, actual `Absorbed *ovk*nlmro*/0* into 1 change`
- `graph_toasts_test.dart`, ``the divergent @ a verb ran on as `@` ``: expected `Moved *nnn*nnnnn*/0* onto …`, actual `Moved *nn*nnnnnn*/1* onto …`
- `graph_toasts_test.dart`, `verbs whose toast names no change read only a /n that may move, …`: expected `nnnnnnnn/0`, actual `nnnnnnnn/1`
- `app_menu_model_test.dart`, `a divergent selection: … after a describe Undo names the /n that moved`: `Bad state: No element` (no item "Undo Describe kmnvxoqp/0")
- `graph_view_model_test.dart`, `a layout asked for before the verb waits too …`: expected the layout from before the verb, actual the new one
- `graph_view_model_test.dart`, ``the outcome of a verb on `@` names the @ it ran on, …``: expected `a`, actual `n`
- `push_sheet_test.dart`, `nothing to push names a divergent change with its /n, and the check of its row runs with the commit id`: expected `… push *xs*ytzwlp*/1* as a new one.`, actual without bold; with the check given the shown id: expected `{6f0da207…}`, actual `{xsytzwlp/1}`
- `change_id_look::since_answers_the_prefix_of_the_later_operation`: left `1`, right `2`

Follow-up review, the two fixes (test first):
- `graph_view_model_test.dart`, `goToHidden keeps the stack open that holds the target under its other key`: expected `{cid, h}`, actual `{cid}`
- `graph_search_field_test.dart`, `a Recent row that arrives late leaves the keyboard row on its entry`: expected `k2` selected, actual `k1`

Follow-up review, tests for behaviour of the story that no test could fail on (each production line taken back for one run):
- A parent's `/n` (`a_change_and_its_parents_…` stays green without it): `zanshin-parity`, `change_id_look::` all three tests, the parents' `/1` missing beside the CLI's; core `a divergent parent`: expected `(2, 1)`, actual `(2, null)`
- The `/n` of a remote bookmark (`bookmark_and_tag_rows_…` stays green without it): parity, left `"on-divergent@origin": "2 xsytzwlp"`, right `"2 xsytzwlp/1"`; core `a remote bookmark whose commit was rewritten since, and the push that moves it`: expected `(2a2bc917…, 1)`, actual `(2a2bc917…, null)`
- The `/n` of a remote tag: parity, left `"on-hidden@other": "1 mtvmklpo"`, right `"1 mtvmklpo/1"`
- The `/n` of the commit a push moves off: `push::a_row_carries_the_offset_of_the_hidden_commit_it_moves_off`: left `(None, None)`, right `(Some(1), None)`; the core test above: expected `(2a2bc917…, 1, 1)`, actual `(2a2bc917…, 1, null)`
- The prefix index: parity `prefixes_within_a_custom_short_prefixes_look_like_the_clis` (the set ignored): left `2 xsytzwlp/1`, right `1 xsytzwlp/1`; `prefixes_with_an_unresolvable_short_prefixes_look_like_the_clis` (no fallback): a panic on `NoSuchRevision { name: "missing" }`
- `change_id_look::since_answers_a_commit_squashed_into_another_change_as_itself` (a commit of another change accepted): left `"7387630a…"`, right `"6f0da207…"`
- `graph_inspector_test.dart`, `the header sets the unique prefix of 3 of the commit id off, …`: expected `cmm` in weight 600, actual `cmmmmmmm` without one; `… of 10 …`: expected `cmmmmmmmmm` in weight 600, actual without one
- `graph_inspector_test.dart`, `the commands of a divergent change name it with /n, and run on its commit`: expected `jj edit vvvvvvvv/1`, actual `jj edit d0d0d0d0…`
- `graph_toasts_test.dart`, `the change a split made, which no layout has yet`: expected `*tt*tttttt`, actual `tttttttt`
- `graph_toasts_test.dart`, `an absorb's source that jj rewrote, with the /n it has now`: expected `*nnn*nnnnn*/0*`, actual `*nn*nnnnnn*/1*`
- `graph_toasts_test.dart`, `a change id in an undone command names its change: no /n, …`: expected `Undid jj abandon vruxwmqvz`, actual `…/0`
- `graph_toasts_test.dart`, `the offset the verb moved, …`, its short-prefixes: expected `S`, actual the empty string
- `graph_search_field_test.dart`, `a Recent go-to of a change beyond the view shows its unique prefix once jj found it`: expected `*qqo*nrsvt`, actual `qqonrsvt`
- `graph_drag_test.dart`, `a dragged card keyed by its commit id (vvvvvvvv/1) …` and `(hhhhhhhh/2) …`: no row `jj rebase -r vvvvvvvv/1 -o b`, no row `jj rebase -r hhhhhhhh/2 -o b`
- `graph_card_menu_test.dart`, `a divergent card: Create bookmark here… shows its change id with /n and runs on its commit`: expected `… -r vvvvvvvv/1`, actual `… -r vvvvvvvv`
- `graph_move_sheet_test.dart`, `on a divergent card the command names its change id with /n, …`: expected `… --to wwwwwwww/1`, actual `… --to wwwwwwww`
- `app_menu_model_test.dart`, `Redo, and Undo after a Redo, name a commit the graph does not show by its change id and /n`: `Bad state: No element` (no item "Redo Abandon kmnvxoqp/1"), once without the outcome in Redo and once without it in the undone action
- `repo_settings_reads_test.dart`, `revsetMembers maps …`, now with a divergent change: expected `{szkvnvuq/0, szkvnvuq/1}`, actual `{szkvnvuq}`
- `list_model_test.dart`, `without a /n in the list nothing is asked about divergence`: expected no lookup, actual one
- `operation_changes_model_test.dart`, `at the summaries and the files: …`, now with the name read closed too: an uncaught `RepoHandleClosedError`

Follow-up review, tests of the story that this list lacked (production line taken back for one run):
- `zs_change_id_test.dart`, `an unknown prefix makes nothing bold, /n included`: expected `xsytzwlp/1`, actual `xsytzwlp*/1*`
- `zs_change_id_test.dart`, `a sentence that names the id shows it with its bold parts; …` (first instead of last match): expected `… named xsytzwlp/1 too, on *xs*ytzwlp*/1*.`, actual the first one bold
- `immutable_heads_test.dart`, `heads: … two divergent commits stay two`: expected the labels `kxyzlmno/0` and `kxyzlmno/1`, actual without `/n`
- `graph_toasts_test.dart`, ``a verb run as `@` from a divergent @ …``: expected `Created main on ovknlmro/1`, actual `Created main on ovknlmro`
- `graph_card_menu_test.dart`, `a card keyed by its commit id shows its change id with /n in each command`: expected `jj new vvvvvvvv/1`, actual `jj new d0d0d0d0…`
- `graph_drag_test.dart`, `a card dropped on a card keyed by its commit id …`: no row `jj rebase -s b -o vvvvvvvv/1`

The check, `app/test/change_id_guard_test.dart`, `only ZsChangeId cuts a change id`, first run on the code before the app changes: 45 cuts named. Today's change id cutters among them: `bookmark_row_tile.dart:726`, `list_model.dart:396`, `list_rail_item.dart:222`, `graph_card.dart:326` and `:489`, `graph_gap_callout.dart:259` and `:303`, `graph_inspector.dart:2779`, `:3880` and `:4201`, `graph_menu_id.dart:28`, `graph_move_sheet.dart:624`, `graph_peek.dart:435`, `graph_search_field.dart:2259`, `graph_stack_popover.dart:455`, `graph_toasts.dart:710` and `:734`, `graph_view_model.dart:1527`, `settings_view_model.dart:857`, `push_sheet.dart:1515` and `:1519`, `operation_changes_model.dart:76`, `zs_drag_ghost.dart:401`. The rest cut commit ids, operation ids, paths and other text.

**Checks**
- `cargo test -p zanshin-jj`: 478 unit and 1669 integration tests passed, 1 ignored
- `cargo test -p zanshin-ffi`: 250 unit and 422 integration tests passed
- `cargo test -p zanshin-mcp`: passes (it has no tests)
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-mcp --all-targets -- -D warnings`: clean
- `cargo fmt --all --check`: named one line in `crates/zanshin-ffi/src/bookmarks.rs`; clean after `cargo fmt --all`
- `cargo make codegen`: flatc outputs, and the doc comment of `zanshin_find_changes` in the header and the bindings; a last run changed nothing more
- `cargo make test-app` (all of `app/`): 3555 passed. The run before it had 2 failures: `zanshin_marionette_test.dart` expects a control in each `controls/` use case, and a change id is text. The test now leaves `controls/change-id/` out, as it does `controls/presence/`.
- `flutter test` in `packages/zanshin_ui`: 587 passed
- `cargo make --allow-private test-core`: 1258 passed
- `test-dart-analyze`, `test-core-analyze`, `test-ui-analyze`: 0 findings each; the Dart MCP server's `analyze_files` over the three packages: no errors
- `dart format --set-exit-if-changed` in `app`, `zanshin_core` and `zanshin_ui`: 0 changed
- `node --check` of `_ds_bundle.js`: ok; the bundle's `ChangeId` rendered `<b>xs</b>ytzwlp<b>/1</b>`, and nothing bold with prefix 0
- Looks: catalogue pages rendered to images by a throwaway widget test, in Night (change id matrix, operation view, Push window, card states): prefix and `/n` equally bold, one word, no gap. Not done: the running catalogue through Marionette and the DS card in a browser (both need a background process, which this run forbids), and Paper.
- After the review patches:
  - `cargo make test-app` in three parts that together cover `app/test`: 797, 1088 and 1678 passed, none skipped
  - `cargo test -p zanshin-jj --test it`, `change_id_look::` 8 and `revset_search::` 16 passed; `cargo test -p zanshin-ffi`, `revset_search` 4 and 4, `push` 5 and 18 passed. No production Rust line changed after the full runs above.
  - clippy for the three crates and `cargo fmt --all --check`: clean; `cargo make codegen`: only the reworded comment of `PushRef`
  - `flutter test` in `packages/zanshin_ui`: 587 passed; `cargo make --allow-private test-core`: 1258 passed
  - the three analyze steps: 0 findings (one in `graph_search_field.dart`, `prefer_typedefs_for_callbacks`, fixed); `dart format` in the three packages: clean after it reformatted 3 test files; `node --check` of the bundle: ok
- After the follow-up review (production code changed only in `graph_search_field.dart` and `graph_view_model.dart`):
  - `flutter test` in `app/`: 3536 passed, 44 skipped, because a plain run leaves the jj config unpinned; the 9 test files that need it, through `cargo make test-app`: 177 passed, none skipped
  - `cargo test -p zanshin-parity --test oracle`: 643 passed
  - `cargo test -p zanshin-jj --test it`, `change_id_look::` 9 and `push::` 53 passed
  - `dart test test/worker/change_id_look_test.dart` in `packages/zanshin_core` (the one touched file): 7 passed; `zs_change_id_test.dart` in `packages/zanshin_ui`: 7 passed
  - `cargo clippy -p zanshin-jj -p zanshin-parity --all-targets -- -D warnings`: one finding in the new parity file (`similar_names`), fixed, then clean; `cargo fmt --all --check`: clean after `cargo fmt --all` reformatted one new test
  - `test-dart-analyze`, `test-core-analyze`: 0 findings each; `dart format --set-exit-if-changed` in `app`, `zanshin_core` and `zanshin_ui`: 0 changed
  - `node --check` of `_ds_bundle.js`: ok
- Not run: the parity oracle, because no jj verb changed, and the full gate with its coverage ratchet
