---
title: 'Story 10.27 — Drag files and hunks onto a change'
type: 'feature'
created: '2026-11-26'
status: 'done'
baseline_revision: '05e0deaeda87f733cf403e1111119da0765e9b80'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/epic-10-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The diff drag's look (ghost, lifted rows and hunks, the source card's dashed "from" border) was not checked in the running app against the DS cards.
    evidence: |-
      Unattended run with targeted checks only; widget tests pin values, no Marionette look.
    location: >-
      app/lib/src/features/graph/graph_view.dart; inspector_file_row.dart; inspector_diff_hunk.dart; render_graph_card.dart
    severity: low
  - summary: >-
      No test shows a single-hunk drag's ghost with the hunk's symbol.
    evidence: |-
      Tests call diffDragOf(..., symbol:) directly and the ghost test uses a whole-file payload; a lost symbol in _PartBox or the ghost layer fails nothing.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_PartBox); graph_view.dart (_GraphDragGhostLayer)
    severity: low
    resolved: >-
      2026-11-26 — fixed (spec-10-27-closing-hunk-drag-ghost-symbol, commit e6bbbafb): graph_inspector_test drags a part box through a GraphView and finds the hunk's symbol in the ghost, and the label for a symbol-less hunk.
  - summary: >-
      The hunk drag source is the part's checkbox cell, a marked proposal, since Story 10.43 removed the hunk header and its grip.
    evidence: |-
      Story 10.27 names "a hunk header, whose grip shows on hover"; DS DiffHunk lost onGrab in 10.43; the spec's Design Notes adopt the part box.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_PartBox)
    severity: low
---

<intent-contract>

## Intent

**Problem:** The inspector cannot move work between changes: a file or a hunk part of a mutable change cannot be dragged onto another card to run `jj squash --from A --into T` or `jj split -r A -A/-B T`, though 10.10's drag engine, 9.31's `SelectionDropSource` / `DropVerb.split` rows, 9.50's `selectTree` and the handle's `squash(trees:)` / `split(insertAfter:, insertBefore:, tree:)` all exist.

**Approach:** Add a third payload, `GraphDiffDrag`, to 10.10's engine. Inspector file rows and hunk parts become drag sources. The payload carries the source change, the selection (whole paths, or a `HunkChoice` when any pick is partial), a label and the ±. The preview maps 9.31's selection rows to three drop rows, which run through 10.9 as `GraphSquash` / `GraphSplit` with the new fields. The ghost gets the DS `diff` chip, the dragged rows lift, and the source card shows its "from" state.

## Boundaries & Constraints

**Always:**
- **Sources** (only while the inspector's change is mutable, i.e. `InspectorViewModel.selectable`, and `graph.actionsEnabled`): a file row (`_ChangesRow`), and a hunk part's checkbox cell (`_PartBox`, only where 10.26 shows part boxes: `hunkable(path)`). Each is wrapped in 10.10's `GraphDragSource`; a click still focuses the file or toggles the part (10.10's 5 px slop).
- **The selection a drag carries** (`InspectorViewModel.diffDragOf(path, {part, symbol})`): a file row whose file has a pick (`hasPick`), or a part all of whose sections are picked (`partPicked`), carries the whole current selection (`_picked` + `_partial`, in `entry.fileChanges` order). Otherwise a file row carries that file whole, and a part carries that part alone, normalized like 10.26's picks (all sections and no mode change = the file whole).
- **Payload `GraphDiffDrag`** (graph_drag.dart): `key` = the inspector's change key (so the canvas already refuses it as a target), `short` (`graphShortId`), `files` (`List<FileSelection>`: whole files with a rename's `fromPath` as its own whole entry, partial files as `FileSelection.hunks` / `.modeAndHunks` in section order), `left` (`ShowEntry.parentTreeIds`), `what` (`GraphDiffWhat`: file count without rename sources, hunk count, the single file's name, whether every file is whole), `status` (the single file's letter `A`/`M`/`D`/`R`/`C`, null for several files), `symbol` (the dragged part's `Hunk.symbol`, single hunk only), `added` / `removed`. Derived: `whole`, `paths` (every file entry's path), `hunks` (null when `whole`, else `HunkChoice(left, files)`), `source` = `SelectionDropSource(key, paths)`.
- **Label** (`graphDiffLabel(strings, what)`, ICU plurals in `app_en.arb`): every file whole: one file → its base name, else "N files"; any partial: one file → "a hunk of x" / "N hunks of x", else "N hunks from M files". Hunk count: a whole file counts its sections (at least 1), a partial file its picked keys (at least 1).
- **Rows** (`graphDropRows`, new `GraphDropKind`s in this order after `duplicate`): `moveInto` ← (`squash`, onto) "Move into this change", short `squash`, glyph `ZI.squashInto`; `newAfter` ← (`split`, `-A`) "Into a new change after", `split -A`, `ZI.insertAfter`; `newBefore` ← (`split`, `-B`) "Into a new change before", `split -B`, `ZI.insertBefore`. Only Available rows (Refused / NoOp hidden, the first refusal on the ghost), so an immutable target, the root and "after" with an immutable child come out as Rust answers.
- **Actions:** `moveInto` = `GraphSquash(from: [A], into: T, paths: whole ? paths : [], hunks: hunks, what: what)`; `newAfter` / `newBefore` = `GraphSplit(A, insertAfter / insertBefore: [T], paths / hunks, message: null, what: what)`. `GraphSquash` gains `hunks` (`-i` after `squash`, no paths) and `what`; `GraphSplit` gains `insertAfter`, `insertBefore` (`-A T` / `-B T` after `-r A`), `what`, and `message` becomes nullable (null: no `-m`, both parts keep the description, the handle's default). `RepoGraphActions`: a squash with `hunks` calls `selectTree(revision: A, left, files, verb: squash)` once, then `squash(from, into, trees: [SourceTree(source: A, tree: TreeSelection.of(…))])`; a split passes `insertAfter` / `insertBefore` through on both arms. No call carries an interactive flag.
- **Drop:** a release on a target with rows runs the highlighted row — the default `moveInto` before the menu opens (the story's witness; 10.10's 2026-11-03 rule for change drags does not apply); the menu arms after 260 ms as for change drags and ↑/↓ or the pointer move the highlight. The ghost shows the highlighted row's command once a target is highlighted, else the refusal or the hint "Drop on the change it belongs to". Esc cancels with no call (engine).
- **Combined description:** a `moveInto` row with `combinedDescriptionNeeded` and a whole payload (a partial pick never empties the source, so jj never combines) sets `GraphDropRow.combine`. Its drop calls `GraphDrag.combine` (set by `InspectorViewModel`) instead of running: the inspector selects T, asks `details.squashPlan(theSquash)`; null runs the squash at once, a text opens 10.25's squash form on T pre-filled, whose Save runs the same squash with `editedDescription`, Cancel runs nothing. `GraphDetails.squashPlan` takes a `GraphSquash` instead of a change id.
- **Toasts** (10.23): `GraphSquash` with `what` → "Moved <label> into <T>"; `GraphSplit` with `what` → "Moved <label> into a new change after <T>" / "… before <T>"; T as the toast's id span. A refused drop split is toasted (the composer's silence is only for a `GraphSplit` without `what`).
- **Look:** the ghost uses a new `ZsDragGhostKind.diff` (DS DragGhost.jsx:28-35, overlays.css:60-63, content.css:9-12): the 17 px status box when `status` is set, the label (mono when `status` is set) or the symbol, then `+added −removed` in `--fs-sm` mono `--add` / `--rem`. While a `GraphDiffDrag` is active: its file rows and every hunk holding a lifted section show opacity .38 with a 1.5 px dashed `accentLine` outline 1.5 px inside (content.css:39, :111); the source card is not dimmed to .35 but draws its border dashed in `accentLine` (graph.css:87 `.is-drag-from`). The resize edges are already inert through `ShellController.itemDragging`.

**Never:** change or bookmark drag changes beyond the shared code, edge targets, a `split -o` row, moving hunks between files, line-level picks, a Rust/FFI/schema change, `-i` in any call, a selection keyed by view-local ids.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| File row, no pick | drag `a.txt` (3 hunks, +5 −2) | payload whole `[a.txt]`, label `a.txt`, status `M`, `+5 −2`; preview `SelectionDropSource(A, [a.txt])` | — |
| File row inside selection | picks: `a.txt` whole, `b.txt` {k1}; drag `a.txt` | carries both; label "N hunks from 2 files"; `hunks` set | — |
| Part, not picked | drag part {k2} of `a.txt` | partial `[hunks(a.txt,[k2])]`, label "a hunk of a.txt", symbol of its hunk | — |
| Part of a one-part file | only section k1 | the file whole, label `a.txt` | — |
| Target rows | fake: squash Available, split -A Refused, split -B Available | menu/ghost: "Move into this change", "Into a new change before" only | first refusal shown only when no row |
| Plain drop | release on T before the menu | runs `GraphSquash(from:[A], into:T, paths:[a.txt])` = `jj squash --from A --into T root:a.txt` | — |
| Partial drop | release on T | `jj squash --from A --into T -i`; `selectTree(verb: squash)` then `squash(trees:)` | refusal → warn toast |
| Split after | row newAfter | `jj split -r A -A T root:a.txt` (no `-m`) | — |
| Combined | whole payload, row `combine` | form opens on T; Save runs squash with `editedDescription`; Cancel runs nothing | refused plan → runs as is |
| Escape | during drag | no call, lifted state and "from" state clear | — |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_drag.dart` -- engine. `GraphDragPayload` sealed :447 (add `GraphDiffDrag`), `GraphDropKind` :523, `GraphDropRow` :570 (add `combine`; `group`/`glyph`/`short`/`label` switches), `graphDropRows` :659 (payload × verb × location switch :667, action switch :697), `_armMenu` :242 (arm for diff drags too), `drop` :307, `_runRow` :319 (combine branch), new `combine` field beside `run` :44, `GraphDragSource` :798.
- `app/lib/src/features/graph/graph_actions.dart` -- `GraphSquash` :211, `HunkChoice` :282, `GraphSplit` :328, `RepoGraphActions._tree` :845, `_split` :861, `run` squash :933 / split :948. `SourceTree`, `TreeSelection.of`, `SelectTreeVerb.squash` from `zanshin_core`.
- `app/lib/src/features/graph/graph_source.dart` -- `GraphDetails.squashPlan` :196, `RepoGraphDetails` :267 (`handle.squashPlan(revision:, from:, into:, paths:)`).
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorViewModel` (:150): picks :257-258, `selectable` :361, `hasPick` :933, `partPicked` :965, `hunkable` :940, `_selection` :1172 (reuse for partial `FileSelection`), `_composer` :1124 (rename-source pattern :1145), `squash` :1214 / `_squashForm` :264 / `squashFormOf` :1236 / `saveSquash` :1247 (generalize to carry the drop's squash and its shown command), constructor :170 / `dispose` :1409 (set/unset `graph.drag.combine`). Widgets: squash form command :1593-1600; `_ChangesBody` row tap :3590; `_ChangesRow` :3704 (wrap in `GraphDragSource`, pass `lifted`); diff view wiring :3433 and :3673 (`pickHunks`, part callbacks — add the part source builder and the lifted test).
- `app/lib/src/features/graph/inspector_file_row.dart` -- `InspectorFileRow` :26, container :139 (add `lifted`).
- `app/lib/src/features/graph/inspector_diff_view.dart` / `inspector_diff_hunk.dart` -- thread two optional params beside `partPicked` / `onPartToggled` (`InspectorDiffView` :41 → `_DiffViewFrame` :1121 → `_DiffBody` :1321 → `InspectorDiffHunk` :1636-1648): a part-source builder `Widget Function(List<HunkKey> sections, String? symbol, Widget box)?` used in `_PartBox` :265, and `bool Function(List<HunkKey> sections)? lifted` checked with the hunk's sections in `InspectorDiffHunk` (whole hunk lifted). The operation view passes neither (unchanged).
- `app/lib/src/features/graph/graph_canvas.dart` -- `_dragChanged` :688 (set the new `cards.dragFrom`), dimming :1480-1483 (only for `GraphChangeDrag`; keep the source pinned), `_resolveDropTarget` :759 (already excludes `payload.key`).
- `app/lib/src/features/graph/graph_card.dart` (`GraphCardController` :81, add `dragFrom` notifier + dispose) and `render_graph_card.dart` (`_sync` :330, listeners :422-440, border paint :859-878: dashed when `dragFrom`, colour `t.cardSelectedBorder` = `accentLine`).
- `app/lib/src/features/graph/graph_view.dart` -- `_GraphDragGhostLayer` :572 (diff arm, `dragHintDiff`).
- `app/lib/src/features/graph/graph_toasts.dart` -- error branch composed check :138, `_text` squash :279, split :321.
- `packages/zanshin_ui/lib/src/controls/zs_drag_ghost.dart` -- add `ZsDragGhostKind.diff`, `status`, `added`, `removed`; test `packages/zanshin_ui/test/controls/zs_drag_ghost_test.dart`.
- `app/lib/l10n/app_en.arb` -- `drop*` :1107-1128, `drag*` :1126-1132, `toast*`; run `flutter gen-l10n`.
- Tests: `app/test/features/graph/graph_drag_test.dart` (fixtures `_available`, `_refused`, `_Drops`, `_Ran`; `in the graph` group :706 with `_centre`, `_dropTarget`, `opacityOf`), `graph_inspector_test.dart` (`_Details` :104, `squashPlan` :361), `graph_card_menu_test.dart` (`_Details` :234, `squashPlan` :271), `graph_actions_test.dart` (squashPlan case :1008; real-repo group), the toasts test.
- `app/widgetbook/folders/materials.dart` :88-117 -- the ghost catalogue: add a diff ghost.
- Read-only: `packages/zanshin_core/lib/src/ffi/drop_actions.dart` (`SelectionDropSource` :39, `DropVerb.split`), `ffi/select_tree.dart` (`FileSelection` :62, `SourceTree` :153), `worker/handle.dart` (`squash` :1058, `squashPlan` :1129, `split` :1185, `selectTree` :1645); `crates/zanshin-jj/src/drop_actions.rs:548-565` (selection rows: squash only at one `onto`, split at `-A` / `-B`).

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/controls/zs_drag_ghost.dart` (+ test) -- the `diff` kind -- the DS chip.
- `app/lib/src/features/graph/graph_actions.dart` -- `GraphDiffWhat`; `GraphSquash.hunks`/`what`, `GraphSplit.insertAfter`/`insertBefore`/`what`, nullable `message`; commands; `RepoGraphActions` squash tree arm and split locations -- the verbs the rows run.
- `app/lib/src/features/graph/graph_source.dart` -- `squashPlan(GraphSquash)` -- the drop's plan uses `--from/--into/paths`.
- `app/lib/src/features/graph/graph_drag.dart` -- `GraphDiffDrag`, `graphDiffLabel`, three kinds, `combine`, menu arming -- the payload and rows.
- `app/lib/src/features/graph/graph_card.dart`, `render_graph_card.dart`, `graph_canvas.dart` -- the "from" state, no .35 for a diff drag -- item 4.
- `app/lib/src/features/graph/graph_view.dart` -- the diff ghost -- item 3.
- `app/lib/src/features/graph/graph_toasts.dart` -- the three toasts and the refusal toast -- item 7.
- `app/lib/src/features/graph/inspector_file_row.dart`, `inspector_diff_view.dart`, `inspector_diff_hunk.dart`, `graph_inspector.dart` -- sources, `diffDragOf`, lifted rows and hunks, the combine flow and the generalized squash form -- items 1, 2, 4, 7.
- `app/lib/l10n/app_en.arb` (+ `flutter gen-l10n`) -- rows, hint, labels, toasts.
- `app/widgetbook/folders/materials.dart` -- a diff ghost use case.
- Tests: `graph_drag_test.dart` (rows from fake outcomes incl. "after" Refused; labels per case; diff drop runs `moveInto` on a plain release; source card has the "from" state and opacity 1, cleared after; Esc → no call; ghost words), `graph_inspector_test.dart` (`diffDragOf` cases of the matrix; a file-row and a part-box mouse drag start a `GraphDiffDrag`; a tap still focuses / toggles; lifted rows during the drag; the combine flow: form on T, Save runs with `editedDescription`), `graph_actions_test.dart` (commands: paths arm, `-i` arm, `-A`/`-B`; real cdylib: whole-file move into T, a partial move with one `selectTree` + `squash(trees:)` leaving the other hunk in A, a split `-B T` with a tree), the toast texts.

**Acceptance Criteria:**
- Given an inspector of a mutable change, when a file row is dragged 6 px, then a `GraphDiffDrag` starts and both resize edges are inert until it ends.
- Given an immutable or root card, or the source card, when the diff drag hovers it, then it is not highlighted and no row runs on release.
- Given whole files, when a row runs, then the handle gets paths and no `selectTree`; given a partial pick, then exactly one `selectTree` and the verb's tree arm run, and no call carries an interactive flag.
- Given a done drop, when its toast shows, then it reads "Moved <label> into <T>" (or the after/before form) with Undo.

## Spec Change Log

## Review Triage Log

### 2026-11-26 — Review pass
- verdicts: 33 findings — high 0, medium 2, low 17, false 13, maybe-false 1
- findings:
  - `[medium]` `[patch]` (verification-gap) `RepoGraphDetails.squashPlan`'s `from`/`into`/`paths` forwarding never ran on a real repo — real-repo case added: a whole-move plan combines both descriptions.
  - `[medium]` `[patch]` (verification-gap) `_split`'s paths arm with `-A` and no `-m` never ran on a real repo — real-repo case added: the file lands in a new child of T, the rest stays, both keep the description.
  - `[low]` `[defer]` (verification-gap) no test shows a single-hunk ghost with its symbol — display only; needs a GraphView-plus-inspector fixture (deferred).
  - `[false]` `[reject]` (edge) `from.single` throws for a hunk squash without exactly one source — only `_diffAction` sets `hunks`, always with one `from`; unreachable.
  - `[low]` `[patch]` (edge) a combine row with `combine == null` ends the drag and runs nothing — the combine branch now needs a non-null `combine`, else the row runs; unit test added.
  - `[low]` `[reject]` (edge) `holding` is false while the combine plan runs — a reload in that window only re-reads the graph; holding it needs new state for a rare case.
  - `[low]` `[reject]` (edge) a selection change while the combine plan is in flight drops the drop — the same as 10.25's Squash-into-parent flow; the user moved away on purpose.
  - `[false]` `[reject]` (edge) `paintGraphDash` loops forever at stroke width 0 — both callers pass 1 or 1.5.
  - `[false]` `[reject]` (edge) stale picks of unlisted paths skew the counts — `_remapPartials` and 10.25's `retainAll` keep picks to listed paths on every reload.
  - `[low]` `[patch]` (edge) another change's same-named rows render lifted after a selection change mid-drag — `fileLifted`/`hunkLifted` now also require `_lifted.key == _key`.
  - `[false]` `[reject]` (edge) a `GraphSplit` with `what` and no location toasts an empty target — every `what` split comes from `_diffAction`, which always sets one location.
  - `[false]` `[reject]` (blind) a late Save falls back to `GraphSquash(revision: key)` on a drop's target — the form, and so Save, is only built while `_squashForm` is open for that key; `saveSquash` reads it at the call.
  - `[low]` `[reject]` (blind) a combine drop vanishes when the selection moves during the plan — dup of the edge row above.
  - `[low]` `[patch]` (blind) a combine row with no inspector wired runs nothing; `holding` drops early — the first half is the edge patch above; the second is the rejected edge row.
  - `[false]` `[reject]` (blind) `squashPlan` ignores `hunks` — it is only asked for whole drops (`combine` needs `whole`) and `squash -r`.
  - `[false]` `[reject]` (blind) `GraphSquash` with `hunks` accepts states that crash — dup of the unreachable `from.single` row.
  - `[false]` `[reject]` (blind) `GraphDiffDrag` lacks `==`/`hashCode` — the preview cache and `_dragChanged` use identity on purpose (one payload per drag); no value comparison exists.
  - `[false]` `[reject]` (blind) the "from" colour does not match `--accent-line` — `GraphTheme.cardSelectedBorder` is `colors.accentLine` (graph_theme.dart:65).
  - `[low]` `[reject]` (blind) `what` doubles as the composer-vs-drop flag in the refusal toast — no caller builds a `what` split outside drops; a separate flag adds surface for no current harm.
  - `[false]` `[reject]` (blind) `withEditedDescription` may drop future fields — it copies every current field; speculative.
  - `[maybe-false]` `[reject]` (blind) an empty `Hunk.symbol` gives an empty ghost label — the backend's symbol is `Option<String>` (hunks.rs:274), so absence is null; even if `''` occurred it would be low.
  - `[low]` `[reject]` (blind) no keyboard or menu path to move files — out of scope by intent: 10.10's non-goal "a non-drag path for keyboard and VoiceOver (deferred, decision (g))", which this story builds on.
  - `[low]` `[reject]` (blind) untested paths (split -A paths arm, saveSquash fallback, combine null, dispose, null payloadOf, multi-source hunk squash, dash paint) — split -A and combine null are patched above; the rest are unreachable or visual (deferred look check).
  - `[low]` `[patch]` (blind) the `=1` plural of "N hunks from M files" can never show — now a plain message.
  - `[low]` `[reject]` (blind) "(Story 10.27)" in comments breaks the global no-ticket-ids rule — the codebase's established convention (every Epic 10 file cites its story); changing it is out of this story.
  - `[false]` `[reject]` (intent) `-i` shows in the previewed commands — the witness's "never `-i`" is about the call (A1); 10.26 shows `-i` in previews by design, and no call carries an interactive flag.
  - `[low]` `[defer]` (intent) the hunk source is the part's checkbox cell, not a header grip — 10.43 removed the header and grip; a marked proposal (Design Notes), deferred for Ralph's confirmation.
  - `[low]` `[defer]` (intent) the dashed "from" border is not painted in a test — visual; folded into the deferred look check.
  - `[low]` `[patch]` (intent) resize edges inert during a diff drag untested — test added: `ShellController.itemDragging` holds while a `GraphDiffDrag` is active and clears after.
  - `[false]` `[reject]` (intent) immutable cards and the root are hoverable with a refusal — that is 10.10's engine: refused rows hide and the card never highlights, which the witness asks.
  - `[low]` `[reject]` (intent) no end-to-end test from an inspector gesture to a canvas drop — the witnesses name fake ports; each link is tested (gesture → payload, payload → rows → run, run → toast).
  - `[false]` `[reject]` (intent) a click on a file row focusing it is not re-tested — the existing inspector row-tap tests run through the new `GraphDragSource` wrapper and pass.
  - `[low]` `[reject]` (intent) verification outcomes and the manual-check deferral not in the spec — the fix edits this spec (rule); both are recorded at finalize.

## Design Notes

- **Hunk source (Claude's proposal, marked).** 10.43 removed the hunk header and its grip (DS `DiffHunk` lost `onGrab`), so a part's checkbox cell — already hover-revealed like the old grip — is the hunk's drag handle; DS `DiffHunk` keeps `lifted`, and `DragGhost` keeps the file-or-hunk kind.
- **Plain drop runs the default.** The story's witness ("a plain drop runs Move into this change") stands; the 2026-11-03 "release before the menu cancels" rule names change drags only.
- **Preview by paths.** 9.31 previews a selection by paths only; for a partial pick its files' paths stand in. The rows' availability depends on the locations, not on which hunks, and the combine flag is ignored for partial picks (see Always), so the stand-in decides nothing wrong.
- Short ids go into the shown action (`command`), node keys into the run action, as 10.10's rows do.

## Verification

**Commands:**
- `cd app && flutter gen-l10n` -- expected: generated l10n updated.
- `cd app && flutter test test/features/graph test/l10n test/widgetbook` (through `cargo make test-app` for the real-worker env) -- expected: green.
- `cd packages/zanshin_ui && flutter test` -- expected: green.
- `cargo make --allow-private test-dart-analyze` (app) and `cargo make --allow-private test-ui-analyze`, and `dart format --set-exit-if-changed .` in `app` and `packages/zanshin_ui` -- expected: no findings, 0 changed.
- Not run (gate rule): `cargo make test` / `test-full` / `coverage`. No Rust/FFI/schema/jj-verb change: no cargo checks, codegen or parity oracle.

**Manual checks (if no CLI):**
- Marionette look of the diff ghost, lifted rows and the "from" card against the DS cards -- unattended run; deferred if skipped.

**Verification notes (2026-11-26, this run):**
- `app`: `flutter gen-l10n` ran (after the ARB edits and the review patch). `cargo make test-app "test/features/graph;test/l10n;test/widgetbook"`: 1751 passed before the review patches, 1755 passed after them, 0 failed. The implementer also ran `test/app`, `test/features/bookmarks`, `test/architecture` and `test/features/shell` (332 passed).
- `packages/zanshin_ui`: `flutter test` 508 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings in code changed after `ZANSHIN_LINT_SINCE` (after the patches too); `cargo make --allow-private test-ui-analyze`: 0 findings. `dart format --set-exit-if-changed .`: 0 changed in `app` and `packages/zanshin_ui`.
- Real cdylib (in those runs): a whole file moved into T by path; one hunk of three moved into the parent through one `selectTree` + `squash(trees:)`, the others stay; a hunk split `-B T` with its tree; a file split `-A T` by path with no `-m`, both parts keeping the description; `squashPlan` of a `--from/--into/paths` squash combines both descriptions.
- Not run: cargo checks, `cargo make codegen`, the parity oracle (no Rust/FFI/schema/jj-verb change); the full gate and coverage (gate rule); the Marionette look (unattended; deferred).

## Auto Run Result

Status: done. Code, spec, ledger and sprint-status in one commit (hash in the run report).

**Summary.** Files and hunk parts of the inspector's mutable change drag onto other cards through 10.10's engine. A new payload, `GraphDiffDrag`, carries the source change, the selection (`FileSelection`s: whole files, a rename's source as its own entry, partial files by section key), the parent tree, a label (`GraphDiffWhat`) and the ±. A file row carries its file whole, a part's checkbox cell carries that part (all sections and no mode change = the file whole); either carries the whole selection once it is part of it. The preview (`SelectionDropSource`) maps 9.31's selection rows to "Move into this change" (`jj squash --from A --into T`), "Into a new change after" (`jj split -r A -A T`) and "… before" (`-B T`), only the Available ones. Whole files pass paths; a partial pick passes one `selectTree` tree (`squash(trees:)` / `split(tree:)`), shown with `-i`, never sent as a flag. A plain release on a target runs the highlighted row (Move into before the menu opens); the menu arms after 260 ms. A whole Move into that jj would ask a combined description for opens 10.25's squash form on T first (`GraphDrag.combine` → `InspectorViewModel.combineDrop`; `GraphDetails.squashPlan` now takes a `GraphSquash`). The ghost is the DS `diff` chip (status box, label or the hunk's symbol, `+N −N`), with "Drop on the change it belongs to" until a target. Dragged rows and hunks fade to .38 with a dashed `accentLine` outline; the source card keeps full opacity and draws a dashed `accentLine` border. Toasts: "Moved <label> into <T>" and the after/before forms; a refused dropped split is toasted. Resize edges stay inert through the existing shell item drag.

**Files.**
- `packages/zanshin_ui/lib/src/controls/zs_drag_ghost.dart` (+ test) — `ZsDragGhostKind.diff`.
- `app/lib/src/features/graph/graph_actions.dart` — `GraphDiffWhat`; `GraphSquash.hunks`/`what`/`withEditedDescription`; `GraphSplit` `-A`/`-B`, nullable `-m`, `what`; the squash tree arm and split locations in `RepoGraphActions`.
- `app/lib/src/features/graph/graph_source.dart` — `squashPlan(GraphSquash)`.
- `app/lib/src/features/graph/graph_drag.dart` — `GraphDiffDrag`, `graphDiffLabel`, three drop kinds, `combine`, `payloadOf` on `GraphDragSource`, the dashed painter.
- `app/lib/src/features/graph/graph_canvas.dart`, `graph_card.dart`, `render_graph_card.dart` — the "from" state, no .35 dimming for a diff drag.
- `app/lib/src/features/graph/graph_view.dart` — the diff ghost.
- `app/lib/src/features/graph/graph_toasts.dart` — the three toasts, the dropped-split refusal toast.
- `app/lib/src/features/graph/graph_inspector.dart`, `inspector_file_row.dart`, `inspector_diff_view.dart`, `inspector_diff_hunk.dart` — sources, `diffDragOf`, lifted rows and hunks, the combine flow on the generalized squash form.
- `app/lib/l10n/app_en.arb` (+ generated) — rows, hint, labels, toasts.
- `app/widgetbook/folders/materials.dart`, `graph.dart`; `app/integration_test/glass_profile_test.dart` — the diff ghost use case; the `squashPlan` fakes.
- Tests: `graph_drag_test.dart`, `graph_inspector_test.dart`, `graph_actions_test.dart`, `graph_toasts_test.dart`, `graph_card_menu_test.dart`.

**Review.** 33 findings (high 0, medium 2, low 17, false 13, maybe-false 1). Patched: real-repo tests for the drop's `squashPlan` forwarding and for the paths-arm split `-A` with no `-m` (medium); a combine row without `combine` now runs; lifted only for the shown change; the plain "N hunks from M files" message; a resize-edge (shell item drag) test for a diff drag (low). Deferred (3): the Marionette look check; a ghost-with-symbol test; Ralph's confirmation of the part-box hunk handle. Rejected: every other row, with its reason in the triage log.

**Follow-up review recommendation:** false — the two patched medium entries were test gaps, now closed by passing real-repo tests; no unverified risk remains beyond the deferred visual check. Patched by verdict: medium 2, low 4.

**Residual risks.** No look check in the running app. The hunk drag handle is a marked proposal (the header and grip are gone since 10.43). The preview of a partial pick asks by its files' paths (availability does not depend on the hunks; the combine flag is ignored for partial picks). `test-fixtures/commands/drop-menu.txt` does not list the new commands: the parity oracle would open an editor for `-i` or a split without `-m`.
