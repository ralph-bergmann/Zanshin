---
title: 'Story 10.53 — Discard in the inspector: throw away picked files or hunks'
type: 'feature'
created: '2026-11-27'
status: 'done'
baseline_revision: 'ff440acf6933dc0aa1c3f59f7a76ef7db65e0a97'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      A partial Discard is written by diffedit, so its op-log entry reads diffedit's description instead of jj restore's "restore into commit …", and its selection resolves config for diffedit.
    evidence: |-
      The command line, toast and Undo menu present it as `jj restore -i`, but RepoGraphActions._restoreTree runs `handle.diffedit` with `SelectTreeVerb.diffedit`; the bridge has no restore tree arm and SelectTreeVerb has no restore. The tree itself equals the CLI's (Design Notes). The CLI-parity rule covers the op-log effect.
    location: >-
      app/lib/src/features/graph/graph_actions.dart (RepoGraphActions._restoreTree)
    severity: medium
    resolved: >-
      2026-11-27 — fixed (spec-10-53-closing-restore-tree-arm, commit 664312ce): a restore tree arm through the bridge (Repo::restore_tree, RestoreRequest.tree/right, SelectTreeVerb.restore); a partial Discard's op-log entry now reads "restore into commit …", pinned by the parity oracle.
  - summary: >-
      The design system was not updated with the composer's Discard button and its hot preview, which the epic says follows in this story.
    evidence: |-
      epics.md Story 10.53 scope 1: "The DS follows in this story (design-artifacts skill)". No design_system/ path changed; the DS sync runs through the design-artifacts skill, which an unattended run does not drive.
    location: >-
      _bmad-output/implementation-artifacts/design_system/
    severity: medium
  - summary: >-
      The real-app witness (discard a hunk on @ and on a change below @, descendants keep their changes) and a Paper/Night look at the Discard button and hot preview were not run.
    evidence: |-
      Unattended run, no Marionette session. Real-repo tests through RepoGraphActions cover the jj effects (graph_actions_test.dart, Story 10.53 cases) and widget tests the composer, but the running inspector was not driven.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart (_ComposerBody)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** The inspector can commit, split and squash the picked files or hunks of a change, but it cannot throw them away. jj's verb for that is `jj restore` (set paths back to the parent's content); the button must say "Discard", never "Revert" (`jj revert` is another verb).

**Approach:** A danger "Discard" button in the composer footer, left of Cancel and the run button, shown while something is picked on a mutable change. Whole-file picks run `RepoHandle.restore(changesIn:, paths:)`; any partial pick runs `selectTree` with the complement of the pick (everything NOT picked) and `diffedit` with that tree. While the pointer or keyboard focus is on Discard, the preview reads "Keeps … / Discarded …" and the command line shows the `jj restore`. No confirm dialog; the operation toast says what was discarded and offers Undo.

## Boundaries & Constraints

**Always:**
- The verb is `jj restore`, labelled "Discard". The command line is real: `jj restore root:<path>…` on @, `jj restore -c <short id> root:<path>…` below @ (paths as `root:` filesets, shell-quoted, like `GraphCommit`); with any partial pick `jj restore -i` / `jj restore -c <short id> -i`, no paths (the CLI's `-i` picks what to restore).
- A rename picked whole takes its source too (paths arm: both paths; tree arm: neither listed, so both keep the parent side). A copy picked whole takes only its target.
- Tree arm: `HunkChoice(left: ShowEntry.parentTreeIds, files: complement)` where every unpicked file is `FileSelection.whole` (a rename with its source), a partial pick contributes the sections it did not pick and the mode change when it did not pick it, and a file picked whole is left out. `diffedit` gets `right: ShowEntry.treeIds` and `revision` = the change (null on @), so a target edited since the selection is refused `jj.stale_selection`.
- Descendants rebase (`restoreDescendants` false — the CLI's default).
- Done: picks clear, the composer draft (Summary/Details) and the title draft stay. A refusal is toasted (jj's message), picks stay.
- Strings in `app/lib/l10n/app_en.arb` (`flutter gen-l10n`, output committed); jj's own words literal with `// l10n-ignore:`.

**Never:** Discard in the card menu or menu bar; `jj revert`; immutable changes (no composer there); a confirm dialog; Dart comparing lines; a new FFI/bridge call (none is needed — see Design Notes).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Two of three files on @ | a, b picked whole; c not | `jj restore root:a root:b`; @ keeps only c | — |
| One hunk of three, change below @ | section 2 of x.txt picked on `m` (parent of @) | `jj restore -c <m> -i`; x keeps sections 1 and 3; @'s own changes kept, @ rebased | — |
| Rename picked whole | new.txt (from old.txt) picked | `jj restore root:new.txt root:old.txt`; old.txt back, new.txt gone | — |
| Mixed pick | a whole + one section of x | tree arm, `-i`; a back to parent, x loses that section | — |
| Nothing picked | @ with no pick (Commit all) / other change with no pick | no Discard button | — |
| Every file picked on another change | `splitsEverything` | hint row shows Discard beside Cancel; hot swaps the hint for the restore command | — |
| Target edited after the pick | disk edit before Discard (tree arm) | nothing changes | toast with jj's `jj.stale_selection` message, picks stay |
| Blocked (stale WC, busy, no actions) | `blocked` reason set | Discard disabled with the reason | — |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_actions.dart` -- `GraphAction` sealed hierarchy; add `GraphRestore` beside `GraphCommit` (:353) / `GraphSplit` (:386); `HunkChoice` (:339); `RepoGraphActions._tree` (:922) builds the selected tree; `run` switch (:1001) is exhaustive. `_filesetString` / `_jj` build commands.
- `packages/zanshin_core/lib/src/worker/handle.dart` -- read-only: `restore` (:975, `changesIn`, path prefixes, `restoreDescendants`), `selectTree` (:1645, "a changed file not listed, and every unselected section, keeps its left side"), `diffedit` (:1835, `right` staleness), `SelectTreeVerb.diffedit` (select_tree.dart:105).
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorViewModel`: picks `_picked` / `_partial`, `hasPick` (:955), `pickedCount`, `composing` (:391), `_atWorkingCopy`, `_composer` (:1146, the commit/split paths and `HunkChoice` incl. rename source :1167), `_selection` (:1194), `_dragFile` (:1268, hunk count per file), `runComposer` (:1322), `clearPicks` (:1083). Composer UI: `_ComposerController` (:4251), `_ComposerBody` (:4369; preview rows, `count()`, `cancel`, `runButton`, command line `fitted`, the `splitsEverything` hint row).
- `app/lib/src/features/graph/graph_toasts.dart` -- `_text` switch (:262) is exhaustive; add the discard toast; `target()` renders `@` for null.
- `app/lib/src/features/graph/graph_view_model.dart` -- `_plan` anchor (:769) and `_succeeded` flash (:847): treat `GraphRestore` like `GraphCommit`/`GraphSplit` (anchor and flash the change).
- `app/lib/src/app/menu/app_menu_model.dart` -- `actionName` switch (:104) is exhaustive; Undo/Redo name.
- `app/lib/src/features/graph/graph_drag.dart` -- `graphDiffLabel` (:654) for the toast's "2 files" / "1 hunk of a.txt".
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` -- `ZsButtonVariant.danger`; `statesController` reports hovered/focused (zs_control_core.dart; hover only while interactive).
- Design: `_bmad-output/implementation-artifacts/design/feedback-study.jsx:254-317` (Discard composer, hot preview texts, `.fs-gone` / `.fs-cmd-rem` in `--rem`).
- Tests: `app/test/features/graph/graph_actions_test.dart` (real-repo group :350, `threeHunkRepo`, `addedLines`, `filesOf`; command group :1507), `app/test/features/graph/graph_inspector_test.dart` (composer group :2464, hunk group :3170 with `filesOf(HunkChoice)`, fake `_Actions` :447, `_Details.entryOf` :238), `app/test/features/graph/graph_toasts_test.dart` (:366 commit/split toast + Undo).

## Tasks & Acceptance

**Execution:**
- `app/lib/src/features/graph/graph_actions.dart` -- add `GraphRestore(id, {changesIn, paths, keep, right, what})`: `command` = `jj restore [-c <changesIn>] [-i] [root:<path>…]` (`-i` and no paths with `keep`), `pendingKeys` {id}; in `RepoGraphActions.run`: paths arm `handle.restore(changesIn:, paths:)`, tree arm `handle.diffedit(tree: _tree(handle, changesIn, keep, SelectTreeVerb.diffedit), right:, revision: changesIn)` -- the one verb the composer's Discard runs.
- `app/lib/src/features/graph/graph_inspector.dart` -- model: `discardAction` / `discardCommand` (short id, as the composer's) building paths or the complement `HunkChoice` and a `GraphDiffWhat` of the pick; `runDiscard()` (done → clear picks only); UI: danger Discard button (identifier `inspector-composer-discard`, tooltip = command, `disabledReason: blocked`) left of Cancel in the footer and beside Cancel in the `splitsEverything` row; `_ComposerController` owns the button's `WidgetStatesController` and exposes `discardHot` (hovered or focused; reset when Discard runs); while hot the preview rows read Keeps / Discarded (rem) and the command line shows the restore command in `--rem` -- the designed affordance.
- `app/lib/src/features/graph/graph_toasts.dart`, `graph_view_model.dart`, `app/lib/src/app/menu/app_menu_model.dart` -- toast "Discarded {what} from {change}" (Undo via the existing undoable path), anchor + flash on the change, Undo menu name "Discard in {target}".
- `app/lib/l10n/app_en.arb` (+ `flutter gen-l10n`) -- `inspectorDiscard`, `inspectorComposerKeepsAt` ("Keeps"), `inspectorComposerThisKeeps` ("This change keeps"), `inspectorComposerDiscarded`, `inspectorComposerDiscardStays` ("description and descendants stay"), `inspectorComposerDiscardBack` ("set back to the parent’s content"), `toastDiscarded`, `menuDiscardTarget`.
- `app/test/features/graph/graph_actions_test.dart` -- commands + pending keys; real repo: two of three files on @ leave the third; one hunk of three discarded (complement choice) keeps the other two; a rename discarded whole brings back its source; a hunk discarded on the change below @ keeps @'s own file and rebases @.
- `app/test/features/graph/graph_inspector_test.dart` -- Discard absent without a pick, present with one; hover shows Keeps/Discarded and the restore command (@ and another change, files and `-i`); a click runs `GraphRestore` with the right paths (rename source) / complement (`filesOf`), clears picks, keeps the composer draft.
- `app/test/features/graph/graph_toasts_test.dart` -- discard toast text on @ and below @, Undo button, Undo runs `jj undo` of it.

**Acceptance Criteria:**
- Given a mutable change with at least one pick, when the inspector shows the composer, then a Discard button sits left of Cancel/run; with no pick there is none.
- Given the pointer or keyboard focus on Discard, when the composer paints, then the preview reads "Keeps"/"This change keeps" and "Discarded" and the command line reads the exact `jj restore …` the click runs; leaving it restores the normal preview and command.
- Given a Discard run succeeds, when the toast shows, then it reads "Discarded ‹what› from ‹@ or id›" with Undo, and Undo runs `jj undo`, bringing the content back.

## Spec Change Log

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 29 findings — high 0, medium 6, low 17, false 6, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind) A partial pick on a renamed file brings its source back — `hunkable` excludes renamed and copied files, `togglePart`/`toggleMode` return early for them and `_remapPartials` drops them, so no partial pick on a rename can exist.
  - `[false]` `[reject]` (blind) A missing `_summary` discards the whole file — `_summary` is cleared only together with `_entry = null` (`_discard` then returns null), and a refused summary read drops every partial through `_remapPartials` (`hunkable` needs the summary).
  - `[low]` `[reject]` (blind) `GraphRestore` can be built with an empty `right` or with `paths` beside `keep` — only tests build those; the inspector always passes `entry.treeIds` and never both; the fix adds asserts or constructors.
  - `[low]` `[patch]` (blind) After a refused discard the hot preview is gone while the pointer or focus is still on Discard — the states are now reset only on `GraphActionDone`; the refusal test asserts the preview stays hot.
  - `[low]` `[reject]` (blind) Keyboard focus goes nowhere after a successful discard — the same as a Commit/Split run today (its focused button leaves with the picks); a focus target is new behaviour beyond a direct fix.
  - `[low]` `[reject]` (blind) The restore line is not fitted and the cut test was widened 1000→1200 — the restore command has no message to cut, its tooltip carries it whole; `fitted` measures the real width, the wider rig only keeps the cut test's message case in reach.
  - `[medium]` `[defer]` (blind) The op-log deviation (diffedit's description, diffedit's config) is not in `deferred:` — recorded in `deferred:` and deferred-work.md; the fix is a new restore tree arm in the bridge.
  - `[low]` `[reject]` (blind) Missing tests: mixed pick on a real repo, on-disk check on @, real Undo, stale-WC widget row, copy whole — the mixed and copy cases are widget-tested at the selection level, Undo is the generic `jj undo` path, the blocked row is covered by the busy case through the same `blocked` reason.
  - `[low]` `[reject]` (blind) With no actions Discard is disabled without a reason — `hasActions` is false only when no action port is wired (tests, demos); the run button behaves the same.
  - `[low]` `[reject]` (blind) `runDiscard` can clear picks toggled during the run — `runComposer` behaves the same; the window is a single in-flight call; the fix adds pick-set bookkeeping.
  - `[low]` `[reject]` (blind) Story ids in comments — the file's surrounding comments carry story ids throughout; the change matches the local style (CLAUDE.md "match existing style").
  - `[false]` `[reject]` (edge) Partial pick on a renamed file leaves the source unlisted — see the first row: renamed files take no partial pick.
  - `[low]` `[reject]` (edge) `keep == null` with empty paths reaches `restore(paths: [])` (all paths) — no caller can build it: no partial pick and `pickedCount > 0` means at least one whole pick and so one path; the fix is a guard.
  - `[low]` `[reject]` (edge) ⌘↩ while Discard is focused runs Commit/Split while the line shows the restore — ⌘↩ is the composer's documented run shortcut and `ZsControlCore` passes modified keys to the surface on purpose.
  - `[low]` `[patch]` (edge) A refused discard drops the hot state — same root cause and fix as the blind row above.
  - `[low]` `[reject]` (edge) Picks cleared by Esc while the pointer rests on Discard leave hover stuck — needs Esc with the pointer on the button; a stale focus is caught by `discardFocus.hasFocus`; the fix adds tracking.
  - `[low]` `[reject]` (edge) The paths arm has no staleness check, so a later disk edit of a picked file is discarded too — that is `jj restore <paths>`'s own behaviour on the files the user asked to discard; only the tree arm replaces the whole tree and needs `right`.
  - `[low]` `[reject]` (edge) Disabled with no reason when `hasActions` is false — same as the blind row.
  - `[false]` `[reject]` (edge) The preview's short id differs from the run's full key — the short id resolves to the same change; the composer's commit/split previews use the same convention.
  - `[medium]` `[patch]` (verification-gap) `GraphRestore`'s anchor and flash in `GraphViewModel` are pinned by no test — added a `graph_view_model_test.dart` case: anchor and flash on the change, selection unchanged.
  - `[medium]` `[patch]` (verification-gap) The paths arm with `changesIn` set never runs on a real repo — added a real-repo test: whole files discarded on the change below @ leave @'s own change, @ rebased.
  - `[false]` `[reject]` (verification-gap other) A partly picked renamed file loses its rename — see the first row.
  - `[low]` `[reject]` (intent) "Rust or bridge tests" run as app real-repo tests — they drive the real cdylib through `RepoGraphActions` into the handle; no bridge code changed, so no bridge-level test applies.
  - `[medium]` `[defer]` (intent) The op-log deviation is stated but not deferred — same entry as the blind row.
  - `[false]` `[reject]` (intent) A partial pick shows `-i` and no paths instead of `<paths>` — the approved Feedback Study (`feedback-study.jsx:267`) shows exactly `jj restore [-c id] -i` for a part, and that is the CLI's interactive form.
  - `[low]` `[reject]` (intent) No test shows Undo bringing the content back — Undo is the generic `jj undo` path every verb's toast uses; the toast test shows Undo runs `jj undo` of the restore.
  - `[low]` `[reject]` (intent) Hiding Discard on immutable changes has no new test — it rides the existing `_mutableNode` gate of `composing`, which the composer's immutable tests pin.
  - `[medium]` `[defer]` (intent) The design system was not updated — deferred: the DS sync runs through the design-artifacts skill in a console session.
  - `[medium]` `[defer]` (intent) The real-app witness was not run — deferred (unverified): no Marionette session in an unattended run.

### 2026-11-27 — Review pass (follow-up)
- verdicts: 23 findings — high 0, medium 0, low 17, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) ⌘↩ runs Commit/Split while Discard is focused and the line shows the restore — carried: ⌘↩ is the composer's documented run shortcut, `ZsControlCore` passes modified keys to the surface on purpose.
  - `[low]` `[reject]` (blind) The Story 10.35 cut test was widened 1000→1200 — carried: `fitted` measures the real width; the wider rig only keeps the message-cut case in reach.
  - `[low]` `[reject]` (blind) The restore line is not fitted, so a long path list loses its last paths — carried: the restore command has no message to cut, its tooltip carries it whole.
  - `[low]` `[reject]` (blind) `_renameSource` is a third copy of the rename-source check (`_composer`'s `source` closure, `_dragFile`) — the copies agree today; replacing the older two is a refactor of adjacent code (CLAUDE.md "surgical changes"), not a direct fix.
  - `[low]` `[reject]` (blind) `GraphRestore` allows `paths` beside `keep` and `keep` without `right` — carried: only tests build those; the inspector always passes `entry.treeIds` and never both.
  - `[low]` `[reject]` (blind) The paths arm has no staleness check while the tree arm does — carried: that is `jj restore <paths>`'s own behaviour on the files the user asked to discard.
  - `[low]` `[reject]` (blind) Discard is the first Tab stop after Details, ahead of the run button, with no confirm — real on @ (the old Details → Tab → run path now lands on Discard), but focusing Discard turns the preview to "Discarded" and the `jj restore` line, and the toast offers Undo; a focus order unlike the visual order is an accessibility regression of its own and more than a direct fix.
  - `[low]` `[reject]` (blind) A disabled Discard shows no reason when the graph has no actions — carried: `hasActions` is false only with no action port (tests, demos); the run button behaves the same.
  - `[low]` `[patch]` (blind) The hot preview drops the bookmark chips although `jj restore` keeps the bookmarks on the change — the chips now show on the Keeps row while Discard is hot (`chips` in `_ComposerBody`), pinned by a new test in the "where the bookmarks land" group.
  - `[false]` `[reject]` (blind) `_ComposerController.discard` has no error path for a throwing `graph.run` — `GraphViewModel._execute` catches `ZanshinFfiException` and every other error and returns a refusal (graph_view_model.dart:695-728), so `runDiscard` never throws from the run.
  - `[false]` `[reject]` (edge) A partial pick on a renamed file resurrects its source — carried: renamed files take no partial pick (`hunkable`, `togglePart`/`toggleMode`, `_remapPartials`).
  - `[low]` `[reject]` (edge) Picks cleared by Esc while the pointer rests on Discard leave hover stuck — carried: needs Esc with the pointer on the button; the fix adds tracking.
  - `[low]` `[reject]` (edge) `keep` with an empty `right` reaches `diffedit` and is refused `jj.invalid_input` — carried: same as the blind `GraphRestore` row.
  - `[low]` `[patch]` (verification-gap) The bookmark chips' behaviour while Discard is hot is pinned by no test (every Discard test runs without bookmarks) — new widget test: with `feature` on @ and legacy false, the pointer on Discard puts the chip on the Keeps row and leaving puts it back on the selected part.
  - `[low]` `[patch]` (verification-gap) `runDiscard`'s "selection still on the same change" guard is untested — new widget test: a held Discard on @ finishes after the selection moved to another change and a file was picked there; that pick stays.
  - `[low]` `[reject]` (intent) No test feeds an inspector-built `GraphRestore` into a real repo; the layers are tested apart — the inspector tests pin the action exactly (`paths`, `filesOf(keep)`, `command`) and the real-repo tests run those shapes; an end-to-end rig is more than a direct fix.
  - `[low]` `[reject]` (intent) The mixed pick is tested only as an action shape — carried: the mixed and copy cases are widget-tested at the selection level.
  - `[low]` `[reject]` (intent) `jj.stale_selection` is tested on a real repo only on @, not below @ — the below-@ arm passes `revision` through the same `diffedit` call, whose staleness is the handle's own tested behaviour; a second real-repo case adds no new path.
  - `[low]` `[reject]` (intent) The Blocked row is exercised only for "busy" — carried: the stale and no-actions rows go through the same `blocked` reason.
  - `[false]` `[reject]` (intent) "The title draft stays" is not tested — `runDiscard` touches only `_picked` / `_partial`; the title draft is held outside the composer and never reached from that path, so there is no changed line to pin.
  - `[false]` `[reject]` (intent) "Discard in ‹target›" as the Undo/Redo name puts Discard in the menu bar — the intent forbids a Discard command there; the Undo label names the operation it undoes, as every verb's does, and the spec's task list asks for `menuDiscardTarget`.
  - `[false]` `[reject]` (intent) The partial pick of a rename or copy is unspecified — carried: renamed and copied files take no partial pick.
  - `[false]` `[reject]` (intent) The toast is tested only at the formatter level — the auditor confirms the text and Undo match the intent; Undo is the generic `jj undo` path every toast uses.

## Design Notes

**`selectTree` with the complement is exactly the discard tree (confirmed).** The builtin-diff-editor semantics: a listed section takes the right side, an unlisted section and an unlisted file keep the left (parent) side. Listing every file and section the user did NOT pick therefore yields `right − picked`, which is what `jj restore -i -c X` produces when the same sections are chosen in its editor (the CLI diffs `to_tree` against the parent tree and the chosen hunks take the parent side). No bridge change is needed. Known deviation: the operation is written by `diffedit`, so its op-log description is diffedit's, not `restore into commit …`; `SelectTreeVerb` has no `restore`, so the selection resolves config for `diffedit`. Both are recorded as a deferral, not built (a restore tree arm would be a new FFI verb).

Whole-file only → `restore` (one CLI-identical call, op description `restore into commit …`); any partial → the tree arm for the whole pick, so a mixed pick is one operation.

## Verification

**Commands:** (story-loop gate rule: targeted checks only)
- `cd app && flutter gen-l10n` -- generated files updated
- `cd app && flutter test test/features/graph/graph_actions_test.dart test/features/graph/graph_inspector_test.dart test/features/graph/graph_toasts_test.dart test/app/menu` -- all pass
- `cargo make --allow-private test-dart-analyze` -- no findings in changed code
- `cd app && dart format --set-exit-if-changed lib test` -- clean

**Manual checks (if no CLI):**
- Real app (deferred to the console session): discard a hunk on @ and on a change below @; descendants keep their own changes.

**Verification notes (checks run, 2026-11-27):**
- `cd app && flutter gen-l10n` -- ran, `app_localizations*.dart` regenerated and committed.
- `cargo make test-app test/features/graph/graph_actions_test.dart test/features/graph/graph_inspector_test.dart test/features/graph/graph_toasts_test.dart test/features/graph/graph_view_model_test.dart test/app/menu test/l10n` (the pinned-env `flutter test`) -- 422 tests passed, after the review patches.
- `cargo make --allow-private test-dart-analyze` -- 0 findings in code changed after `b07be97b`.
- `cd app && dart format --set-exit-if-changed lib test` -- 331 files, 0 changed.
- Not run, per the story-loop gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI or schema changed, so no cargo test, clippy, codegen or parity oracle applies.

**Verification notes (follow-up review, checks run, 2026-11-27):**
- `cargo make test-app test/features/graph/graph_inspector_test.dart --plain-name "Story 10.53"` -- 6 tests passed, the two new ones included.
- `cargo make test-app test/features/graph/graph_actions_test.dart test/features/graph/graph_inspector_test.dart test/features/graph/graph_toasts_test.dart test/features/graph/graph_view_model_test.dart test/app/menu test/l10n` -- 424 tests passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings in code changed after `b07be97b`.
- `cd app && dart format --set-exit-if-changed lib test` -- 331 files, 0 changed.
- Not run, per the story-loop gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI, schema or strings changed.

## Auto Run Result

Status: done

**Summary.** The inspector's composer has a danger "Discard" button (left of Cancel and the run button, beside Cancel in the "every file picked" hint row) for the picks on a mutable change. Whole-file picks run `jj restore [-c <id>] root:<path>…` through `RepoHandle.restore` (a rename takes its source); any partial pick runs `selectTree` with the complement of the pick and `diffedit` against the change's tree ids, shown as `jj restore [-c <id>] -i`. While the pointer or keyboard focus is on Discard the preview reads Keeps / This change keeps and Discarded (in `--rem`) and the command line shows the restore. No confirm dialog: the toast reads "Discarded ‹what› from @ / ‹id›" with Undo; picks clear, drafts stay; a refusal is toasted and the picks stay. `selectTree` with the complement was confirmed to give exactly the discard tree; no bridge change.

**Files changed.**
- `app/lib/src/features/graph/graph_actions.dart` -- `GraphRestore` action and its two run arms.
- `app/lib/src/features/graph/graph_inspector.dart` -- `discardAction` / `discardCommand` / `runDiscard`, the complement selection, the Discard button and its hot preview.
- `app/lib/src/features/graph/graph_toasts.dart` -- the discard toast.
- `app/lib/src/features/graph/graph_view_model.dart` -- anchor and flash on the change.
- `app/lib/src/app/menu/app_menu_model.dart` -- Undo/Redo name "Discard in ‹target›".
- `app/lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- eight strings.
- `app/test/features/graph/graph_actions_test.dart` -- commands; real-repo discards (two of three files on @, one hunk via the complement, stale refusal, hunk below @, whole file below @, rename with source).
- `app/test/features/graph/graph_inspector_test.dart` -- button presence, hot preview (hover and focus), runs with paths / complement, picks and drafts after, busy, hint row, refusal keeps the hot preview.
- `app/test/features/graph/graph_toasts_test.dart`, `graph_view_model_test.dart`, `app/test/app/menu/app_menu_model_test.dart` -- toast + Undo, anchor/flash, menu name.

**Review findings.** 29 findings: 3 patched (2 medium, 1 low entry — the hot state survives a refusal; tests for the view-model anchor/flash and for a whole-file discard below @ on a real repo), 4 deferred (op-log wording of the tree arm, DS sync, real-app witness — the op-log row appeared twice), 22 rejected (6 false, 16 low) with reasons in the triage log.

**Follow-up review recommendation:** true. Two medium entries were patched (patched counts: high 0, medium 2, low 1). The named unverified risk: the hot-state reset now waits for the run's answer, and the button's hover is notified after the frame when it changes during a build — both are seen only in widget tests (with a forced traditional highlight), never in the running inspector.

**Residual risks.** Hover can stay set if Esc clears the picks while the pointer rests on Discard (until the pointer moves). The partial arm's op-log entry is diffedit's. The design study's disabled Summary field while hot was not built (not in scope).

### Follow-up review (2026-11-27)

**Change.** While Discard is hot the change's local bookmark chips now show on the Keeps row (`jj restore` leaves them on the change) instead of disappearing. Two widget tests added: the chip moves to the Keeps row on hover and back on leave; a Discard that finishes after the selection moved keeps the picks on the newly selected change.

**Files changed.**
- `app/lib/src/features/graph/graph_inspector.dart` -- `chips` in `_ComposerBody`: the Keeps row while Discard is hot.
- `app/test/features/graph/graph_inspector_test.dart` -- the two tests above.

**Review findings.** 23 findings: 3 patched (all low: bookmark chips while hot, its test, the `runDiscard` selection-guard test), 0 deferred, 20 rejected (6 false, 14 low) with reasons in the follow-up triage log; 12 of them were carried from the first pass. No new `deferred:` item, so `deferred-work.md` is unchanged.

**Follow-up review recommendation:** false. A follow-up pass recommends another only when it patched a `high`; this pass patched high 0, medium 0, low 3.

**Verification.** See the follow-up verification notes: the touched app tests (424 passed), the analyze step (0 findings in changed code) and `dart format` (clean). The full gate was not run, per the story-loop gate rule.

**Residual risks.** Discard is the first Tab stop after Details on @ (rejected: visual order, hot preview and Undo). The earlier deferrals stand (op-log wording of the tree arm, DS sync, real-app witness).
