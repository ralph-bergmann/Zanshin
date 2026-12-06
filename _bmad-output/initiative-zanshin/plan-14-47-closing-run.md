---
title: 'Story 14.47 closing run: the DS demo, a drag back to its start, the unpinning panel exit'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: '4e285d7348aa9f99b97459904b19058988d6348a'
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

**Problem:** Story 14.47 deferred three items. (1) The DS card `resize.card.html` demo still limits each edge by the other island's current width, and nothing gives way. (2) A drag on a squeezed edge (1122: panel 270, remembered 300) that ends where it started leaves the remembered width at 270 in memory, because `ZsResizeEdge` reported the intermediate widths through `onChanged` (the controller's setter stores them) but skips `onChangeEnd` when the drag ends at its start; the saved width stays 300 until the next commit or relaunch. (3) An unpinning panel beside the open inspector exits at its remembered width (270 jumps to 300), because the unpinned branch of `ShellLayout._widths` returns the remembered width and `ShellController.layoutFor` hands no `shown` widths on once the panel is unpinned beside the open inspector.

**Approach:**
1. The demo keeps the remembered widths and the side last dragged; the dragged side keeps its width up to the room less the other's minimum, the other takes what is left up to its remembered width; each edge's limit counts the other island at its minimum (panel 380, inspector 520 at the card's 1192). The card's window has a fixed width, so the proportional resize stays in its note.
2. `ZsResizeEdge` runs `onChangeEnd` after every drag that ran `onChanged`, also when it ends at its start, so a host that stores the live widths always gets the commit; a drag held at a limit (no `onChanged`) still commits nothing. The dispose path follows the same rule.
3. Mirror D10: an unpinned panel keeps the width it showed (`shown?.panel`), and the controller hands `shown` on while no panel is pinned. The inspector still takes its width alone in the same frame, as the panel takes its width at once when the inspector closes (D10's accepted behaviour, R19-8 "after it the panel is 300").

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Change Story 14.47's code only as far as an item needs. Design-system changes go to the repo files only; no publishing to claude.ai (Ralph's, after the loop). No change to `ResizeEdge.jsx` or the `_ds_bundle.js`.

</intent-contract>

## Implementation Notes

Oneshot: three small items, about 90 changed lines over six files.

- Item 1 verified real: the card limited the panel edge by `W - RAIL_R - EDGE - GRAPH_MIN - gr` (the inspector's current width) and the inspector edge by `W - gl - EDGE * 2 - GRAPH_MIN`, and nothing gave way. The demo now keeps the remembered widths and the side whose edge moved last (`kept`), computes the shown widths by the 14.47 rule (`_sharedWidths` with a fixed side), limits the panel edge at `ROOM - INS_MIN` (380) and the inspector edge at `ROOM - PAN_MIN` (520), as `ShellLayout` does at 1192, and the header shows "· remembered N" while an island is squeezed. The card's window has a fixed width, so proportional resize stays in its note. The Browser pane rendered the card only as a static snapshot (no unpkg scripts), so the JSX was checked by reading only.
- Item 2 verified real: `_EdgeDrag.dragEnd` skipped `onChangeEnd` when `value == _dragValue`, while each move had already run `ShellController.panelWidth =`. Fixed in the control, not the host: a host-side restore of the remembered width at drag end would jump the panel when the last move and the release land in one frame (the `resized` mark would then keep the restored 300). New `_dragMoved` flag: a drag that ran `onChanged` always commits; a drag held at a limit still commits nothing. The dispose path (an edge removed mid-drag) uses the same rule. After review, `_dragMoved` is the whole rule (the old `value != _dragValue` clause is gone) and `_report` returns whether it reported.
- Item 3 verified real: unpinned, `_widths` returned the remembered panel width, and `layoutFor` passed no `shown` once the panel was unpinned beside the open inspector. The unpinned branch now returns `shown?.panel ?? rp`, and `layoutFor` hands `shown` on while no panel is pinned. A new pin beside the open inspector still starts from the remembered widths (the new test checks 270/420 again). The inspector's jump to its width alone (420 to 460) is left as is: it mirrors D10, where the panel takes 300 at once while the closing inspector exits (R19-8, `pinned_panel_test.dart` "a closing inspector keeps its width…" asserts the panel at 300).
- With only the `shell_layout.dart` change, the unpin widget test passed because nothing rebuilt the shell during the exit; the test now pumps the shell in every frame of the exit, which went red at frame 1 without the `shell_controller.dart` change.

Files: `_bmad-output/implementation-artifacts/design_system/components/surfaces/resize.card.html` (item 1); `packages/zanshin_ui/lib/src/controls/zs_resize_edge.dart` and `packages/zanshin_ui/test/controls/zs_resize_edge_test.dart` (item 2, the edge's own test at :84-98 changes from "a drag back to its start commits nothing" to "commits its width"); `app/test/features/shell/pinned_panel_test.dart` (item 2 and 3 witnesses at the shell level); `app/lib/src/features/shell/shell_layout.dart` (:148-151 unpinned branch, class doc "Closing inspector", `panelWidth` doc), `app/lib/src/features/shell/shell_controller.dart` (:162 the `shown` condition and the class doc), `app/test/features/shell/shell_layout_test.dart` (unit case beside the D10 one at :179) (item 3).

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 18 findings — high 0, medium 0, low 16, false 2, maybe-false 0 (the verification-gap lens reported no gap and one other finding; the intent-alignment lens's divergences are counted as findings)
- findings:
  - `[low]` `[patch]` (blind) `_dragChanged` still committed when only the host changed the width under a drag that ran no `onChanged` (`value != _dragValue`), which stores an effective width as the user's and contradicts the new doc. — Pre-existing clause kept by this change; `_dragChanged` removed, `_dragMoved` alone decides. New edge test "a drag held at a limit commits nothing, even when the host changed the width under it" (red: `Expected: empty Actual: [260.0]`, zs_resize_edge_test.dart:94).
  - `[low]` `[reject]` (blind) A net-zero drag on a squeezed edge now saves the squeezed width (270) and loses the remembered 300 for good; a restore at drag end would keep 300. — Real, but a drag that returns to the exact whole point it started at is rare, the in-memory width already became 270 before this change, and the restore needs a snapshot in `ShellController` plus a guard against the same-frame release jump (see Implementation Notes). The saved width now matches what the session shows.
  - `[low]` `[patch]` (blind) `shell_controller.dart:32` doc line was 143 characters. — Rewrapped to 120.
  - `[low]` `[patch]` (blind) The unpin change also changes the exit of a panel squeezed with the inspector closed and of an unpinned flyout; neither had a test. — New widget test "a panel squeezed by a narrow window and an unpinned flyout keep their widths in their exits" (700 without inspector: 280; 1000 flyout with remembered 900: 580); red with the layout line taken back (`panel, frame 0`, pinned_panel_test.dart:382).
  - `[low]` `[patch]` (blind) `_dragMoved` repeated `_report`'s condition, so the two could drift. — `_report` now returns whether it reported, and the drag sets `_dragMoved` from it.
  - `[low]` `[patch]` (blind) While unpinned, `ShellLayout.panelWidth` keeps the stale exit width; the doc makes it look meaningful. — The `panelWidth` doc now says only the exiting panel reads it while no panel is pinned.
  - `[low]` `[patch]` (blind) The re-pin check's reason text said "remembered widths" beside 270. — Reason now says it starts from the remembered 300 / 460 and shares the room, not from the exit width.
  - `[low]` `[patch]` (blind) The card's notes do not explain "· remembered N" or which island keeps its width. — One sentence added to the "The window" note.
  - `[low]` `[patch]` (edge-case) The host passes a new value mid-drag with no move and the release commits it. — Same root cause as the first blind row; same patch.
  - `[low]` `[reject]` (edge-case) The window narrows while an unpinned panel exits; the exit keeps a width that no longer fits, and the stale width carries on while unpinned. — The exit lasts `--dur-exit-lg` (180 ms) and the exiting panel floats over the graph; a resize inside that window is rare and a clamp would add a branch for no lasting effect. Nothing else reads the stale width.
  - `[low]` `[patch]` (edge-case) The doc says a commit follows only a drag that ran `onChanged`, but `value != _dragValue` breaks that. — Same root cause and patch as the first blind row.
  - `[low]` `[patch]` (verification-gap, other) `shell_controller.dart:32` over `page_width` 120. — Same as the blind row; rewrapped.
  - `[low]` `[reject]` (intent-alignment) Item 1 has no witness test. — The DS card is a static design demo that no suite runs (React from unpkg, no harness in the repo); recorded under Witnesses as checked by reading.
  - `[low]` `[reject]` (intent-alignment) Item 2 changes the shared control's `onChangeEnd` contract for every host and implements "commit what memory holds" rather than "restore the remembered width". — The contract change is the fix: every host of `ZsResizeEdge` stores the `onChanged` widths live (panel edge, inspector edge, Widgetbook), so each needs the commit. The restore reading is rejected above. The shell witness reads `rig.commits`, the `onPanelWidthCommitted` callback that `FloatingShellViewModel` writes to settings.
  - `[low]` `[reject]` (intent-alignment) Item 3's inspector jump (420 to 460) is neither fixed nor deferred. — It mirrors D10 as Story 14.47 built it: when the inspector closes, the panel that stays takes its own width at once (R19-8). Holding the inspector during the panel's exit would add a tween or a held width for 180 ms; reported as rejected for that half under Auto Run Result.
  - `[false]` `[reject]` (intent-alignment) The flyout exit change is untested. — Covered now by the new exit test (row 4).
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result` and no Witnesses list yet. — Written at Finalize.
  - `[low]` `[patch]` (intent-alignment) `shell_controller.dart:32` looks much longer than its neighbours. — Same as the blind row; rewrapped.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test test/controls/zs_resize_edge_test.dart` -- expected: all pass
- `cd app && flutter test test/features/shell/` -- expected: all pass
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed` on `packages/zanshin_ui` and `app` -- expected: 0 changed

**Checks run (2026-12-06):**
- `flutter test` (packages/zanshin_ui, whole suite) -- 576 passed, after the review patches.
- `flutter test test/features/shell/ test/widgetbook/catalogue_smoke_test.dart test/features/undo_timeline/undo_timeline_rail_item_test.dart` (app; every app test that uses `ZsResizeEdge` or the shell) -- 681 passed, after the review patches.
- `cargo make --allow-private test-ui-analyze` -- 0 findings (one `member_ordering` finding on the first try, fixed; the getter is gone after review).
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` (packages/zanshin_ui) and `lib test widgetbook` (app) -- 0 changed.
- The DS card: read only; the Browser pane renders it as a static snapshot without its unpkg scripts.
- No Rust, FFI, schema or jj verb change: no cargo test, clippy, codegen or parity oracle. No full gate (gate rule of this run).

**Witnesses:**
- `pinned_panel_test.dart` "a drag on the squeezed panel edge that ends where it started commits the width it remembers" (item 2) -- before the fix: `Expected: [270.0] Actual: []` (pinned_panel_test.dart:283).
- `zs_resize_edge_test.dart` "a drag back to its start commits its width; …" (item 2) -- before the fix: `Expected: [300.0] Actual: []` (zs_resize_edge_test.dart:112).
- `zs_resize_edge_test.dart` "an edge removed mid-drag back at its start commits its width" (item 2, dispose path) -- before the fix: `Expected: [300.0] Actual: []` (zs_resize_edge_test.dart:94).
- `zs_resize_edge_test.dart` "a drag held at a limit commits nothing, even when the host changed the width under it" (review patch) -- with the old `value != _dragValue` clause: `Expected: empty Actual: [260.0]` (zs_resize_edge_test.dart:94).
- `pinned_panel_test.dart` "an unpinning panel beside the inspector keeps its width in every frame of its exit" (item 3) -- before the fix: `Expected: <270> Actual: <300.0>` (pinned_panel_test.dart:354); with only the layout change and not the controller's: the same failure at `frame 1`.
- `shell_layout_test.dart` "an unpinned panel keeps the width it showed, …" (item 3) -- before the fix: `Expected: <270> Actual: <300.0>`.
- `pinned_panel_test.dart` "a panel squeezed by a narrow window and an unpinned flyout keep their widths in their exits" (review patch, same layout line) -- with the layout line taken back: red at `panel, frame 0` (pinned_panel_test.dart:382); the flyout half runs through the same line and was not run red on its own.
- Item 1 (the DS card) has no test: a static design demo that no suite runs.

## Auto Run Result

Status: built

**Items:**
1. Fixed (4ef6ee98cbcda9e784529217215324d33452c002). The card's demo keeps the remembered widths and the island whose edge moved last; that island keeps its width, the other gives way down to its minimum and grows back. Each edge's limit counts the other island at its minimum (panel 380, inspector 520 at the card's 1192). The card's window has a fixed width, so proportional resize stays in its note. Repo file only; publishing is Ralph's.
2. Fixed (7005152cebc91b2dd1dc5478da662c618f916929). `ZsResizeEdge` commits every drag that ran `onChanged`, also one that ends at its start, so the saved width matches the one in memory (270 in the 1122 case). A drag that reported nothing commits nothing, even when the host changed the width under it. Choice made: the drag's end commits what memory holds, instead of restoring the remembered 300 (see Review Triage Log); Ralph can ask for the restore if a wiggle on a squeezed edge should not change the remembered width.
3. Fixed for the panel (7005152cebc91b2dd1dc5478da662c618f916929): an unpinned panel, a panel squeezed with the inspector closed and an unpinned flyout keep the width they showed through their exit. Rejected for the inspector's jump to its width alone (420 to 460): it mirrors D10 as Story 14.47 built it, where the island that stays takes its own width at once, and holding it would add a held width or tween for a 180 ms exit.

**Summary:** The DS card shows the shared width rule. A drag on a squeezed edge that returns to its start now saves what it left in memory. An exiting panel keeps its width.

**Files changed:**
- `_bmad-output/implementation-artifacts/design_system/components/surfaces/resize.card.html` -- the demo's width rule, limits, "· remembered N" readout, one note sentence
- `packages/zanshin_ui/lib/src/controls/zs_resize_edge.dart` -- `_dragMoved` decides the commit; `_report` returns whether it reported; class doc
- `packages/zanshin_ui/test/controls/zs_resize_edge_test.dart` -- out-and-back commits; dispose path; host change under a held drag
- `app/lib/src/features/shell/shell_layout.dart` -- unpinned branch keeps `shown?.panel`; class and `panelWidth` docs
- `app/lib/src/features/shell/shell_controller.dart` -- hands `shown` on while no panel is pinned; class doc
- `app/test/features/shell/pinned_panel_test.dart` -- squeezed out-and-back drag; three exit tests
- `app/test/features/shell/shell_layout_test.dart` -- unpinned panel unit case

**Review findings:** 18 (high 0, medium 0, low 16, false 2). Patched 11 low rows (6 root causes): the old `value != _dragValue` commit clause, the long doc line, untested squeezed and flyout exits, `_dragMoved` duplicating `_report`'s check, the `panelWidth` doc, the re-pin reason text, the card's notes. Deferred none. Rejected: restoring the remembered width after an out-and-back drag (rare, needs host snapshot and a same-frame guard); a clamp for a window resized during the 180 ms exit; a witness for the static DS card; the shared-control contract change (every host stores live widths); the inspector half of item 3 (mirrors D10); two false rows (flyout test now exists; result written at Finalize).

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 0, low 6 entries.

**Verification:** see Checks run above; the full gate is left to the story loop.

**Residual risks:** a visual check in the running app is still Ralph's (unpin beside the inspector, a wiggle on a squeezed edge). The DS card was not rendered with its scripts.
