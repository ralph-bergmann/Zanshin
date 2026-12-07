---
title: 'Panel and inspector widths when both are open'
type: bugfix
ticket: '47'
created: '2026-12-06'
status: done
baseline_revision: 'c3083f9333a88c006dffb559fa63a0a4fc44dda2'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 1
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-panel-and-inspector-widths-when-both-are-open-fix-ui.md
warnings: [oversized]
deferred:
  - summary: >-
      Ralph: visual check of the shell with a pinned panel and the open inspector in the running app (resize the window, drag both edges, End / double-click on the edges, close the inspector) — no backgrounded process in this run.
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): resizing, both drags, both double clicks and
      closing the inspector work; End was pressed on the panel's edge only. Seen with it: both edges come before their
      island's controls in the Tab order, against ResizeEdge.prompt.md; reported to Ralph.
  - summary: >-
      Ralph: publish the changed ResizeEdge text (_bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md:13) to claude.ai.
    resolved: >-
      2026-12-07 — done: the design system was published on 2026-12-07.
  - summary: >-
      Ralph: the DS card's demo (resize.card.html:30-44) still computes each edge's limit from the other island's current width; update it to the new rule (the other island counted at its minimum, proportional resize) when the DS is next published.
    evidence: |-
      resize.card.html:40 limit={W - RAIL_R - EDGE - GRAPH_MIN - gr} and :44 limit={W - gl - EDGE * 2 - GRAPH_MIN}; review pass 1, blind lens.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/surfaces/resize.card.html:30-44
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-47-closing-run, commit ad3ec09f): the card's demo counts the other island at its minimum and lets it give way and grow back; the proportional resize stays in the card's note (fixed window width).
  - summary: >-
      Question for Ralph: opening the inspector beside a pinned panel in a narrow window now narrows the panel too (1122: panel 300 to 270, inspector 420), as a new window does; the alternative is that the panel stays and the inspector takes the rest (300/390, the old rule's numbers).
    evidence: |-
      Follows the proportional rule and criterion 9; the criteria do not name the inspector opening. Review pass 1, edge-case lens.
    severity: low
    resolved: >-
      2026-12-06 — decided (Ralph): it stays as built, panel 270 and inspector 420.
  - summary: >-
      A drag on a squeezed edge that ends where it started leaves the remembered width at the width on screen in memory, without a commit, so memory and the saved width differ until the next commit or relaunch.
    evidence: |-
      Pre-existing: ZsResizeEdge starts a drag from its value (the width on screen) and skips onChangeEnd when the drag ends at its start (zs_resize_edge.dart:377); the setter took the intermediate values. The new width model squeezes the panel more often. Review pass 2, edge-case lens.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_resize_edge.dart:359-380
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-47-closing-run, commit 50993ea2): ZsResizeEdge commits every drag that ran onChanged, also one that ends at its start, so the saved width matches memory.
  - summary: >-
      An unpinning panel beside the open inspector exits at its remembered width, not the squeezed width it showed (1122: 270 jumps to 300), and the inspector jumps to its width alone (420 to 460) in the same frame; D10 covers only the closing inspector.
    evidence: |-
      Pre-existing: the exiting panel is sized by layout.panelWidth (shell_panels.dart:118) and the unpinned branch returns the remembered width (shell_layout.dart:148), as before this story; the old rule squeezed the panel too (1080: 268). Follow-up review pass, blind lens.
    location: >-
      app/lib/src/features/shell/shell_layout.dart:148
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-47-closing-run, commit 50993ea2): an unpinned panel keeps the width it showed through its exit; the inspector's jump to its own width is rejected, matching the closing-inspector case where the panel takes its width at once.
---

<intent-contract>

## Intent

**Traces:** R19 (D10, D11, T26)

**Problem:** With a pinned panel beside the open inspector, a narrow window takes width from the inspector first and from the panel only after the inspector is at 380; an edge's drag limit counts the other side at its current width, so a squeezed inspector cannot be dragged wider even when the panel could give way (D11); and a closing inspector jumps to its remembered width during its exit (D10).

**Approach:** The widths on screen become state of their own, kept by `ShellController` and fed back into `ShellLayout.resolve`. A window resize moves both sides in proportion to their room (above the minimum when narrowing, below the remembered width when widening); a drag of one edge fixes that side and lets the other give way down to its minimum or grow back to its remembered width; each edge's limit counts the other side at its minimum. Only a fresh controller (a new window or a relaunch) starts from the remembered widths.

## Boundaries & Constraints

**Always:**
- Numbers use the shell's constants: rail column 88 (76 + 12), inspector gap 24, graph minimum 320, panel minimum 240, inspector minimum 380; the example is panel 300 and inspector 460 remembered, panel pinned, inspector open. A = W − 88 − 24 − 320 is the room panel + inspector share.
- Only a drag, double-click reset or key step on a side's own edge changes that side's remembered width; only that side is committed.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change the window widths where the panel collapses (below 1052) and returns (1112) with the example, the collapsed panel's flyout width, the graph minimum, the layout with the inspector closed (panel and minimap column only), or the layout without a pinned panel.
- Split the shell files (Story 14.13). No new `ShellLayout` constructor field (tests in `app/test/features/graph/` construct it). No change to `ZsResizeEdge`.
- No `flutter run`, Marionette or backgrounded process in this unattended run; the visual check of the touched windows goes to `deferred:` for Ralph. No publish to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19-1 | Window narrows | example at 1192 → 1122 → 1052 → 1051 → 1111 → 1112 | 300/460 → 270/420 → 240/380 → collapsed → collapsed → panel 300, inspector 380 | none |
| R19-2 | Window widens | from 1052 (240/380) → 1122 → 1192 → 1300 | 270/420 → 300/460 → 300/460, graph takes the rest | none |
| R19-3 (D11) | Inspector edge dragged wider | 1122, 270/420, drag left past the limit | grows frame by frame, stops at 450, panel 240, graph 320; remembered inspector 450, panel 300 | none |
| R19-4 | Inspector narrows again | after R19-3, drag to 400, then 380 | panel 290, then 300 (graph takes 10) | none |
| R19-5 (D11) | Panel edge dragged wider | 1122, 270/420, drag right past the limit; then back to 270 | stops at 310, inspector 380, graph 320; remembered panel 310, inspector 460; back at 270 the inspector is 420 | none |
| R19-6 | Drag with room | 1300, 300/460, inspector edge dragged left past the limit | inspector 568 with panel 300 (graph 320), then panel down to 240, inspector stops at 628 | none |
| R19-7 | Resize after a drag | after R19-3, window → 1182, then narrower (e.g. 1117) | 300/450; at 1117 270/415 | none |
| R19-8 (D10) | Inspector closes | 1122, 270/420, inspector closes | 420 in every frame of the exit; after it the panel is 300 | none |
| R19-9 | New window | fresh controller, remembered 300/460, window 1122 | 270/420 | none |
| R19-10 (D11) | Keys, VoiceOver, reset | 1122, inspector edge focused: End; then double-click the panel edge | End → inspector 450, panel 240, edge `max` 450 and VoiceOver's increased value "450 points"; panel reset → panel 300, inspector 390 | none |

</intent-contract>

## Code Map

- `app/lib/src/features/shell/shell_layout.dart` -- the width model. `ShellLayout.resolve` (pure) and `_pinnedWidths` (collapse rule, inspector-closed branch at :145-151 returns `rememberedInspector`: the D10 jump; shrink-inspector-first branch at :152-162). `panelMax`/`inspectorMax` at :98-99 count the other side at its current width (D11). The class doc comment (:10-30) describes the old rule and must be rewritten.
- `app/lib/src/features/shell/shell_controller.dart` -- holds the remembered widths (`panelWidth`/`inspectorWidth` setters, called by the edges' `onChanged`, by tests, and via `commit…Width`), `_collapsed`, and `layoutFor` (:132-154), which calls `resolve` once per build of `_Layers`. `_wouldCollapse` (:305-320) is a probe: it only reads `.collapsed`, pass no new state there.
- `app/lib/src/features/shell/floating_shell.dart` -- `_InspectorSlot` (:579-619) sizes the inspector with `layout.inspectorWidth`, also during its exit (`ZsPresence`); `_InspectorEdge` (:622-663) passes `value: layout.inspectorWidth`, `max: layout.inspectorMax`. No change expected here.
- `app/lib/src/features/shell/shell_panels.dart` -- the panel edge (:137-160), `value: layout.panelWidth`, `max: layout.panelMax`. No change expected.
- `packages/zanshin_ui/lib/src/controls/zs_resize_edge.dart` -- read-only. A drag starts from `value` (the width on screen), clamps to `[min, max]`, reports via `onChanged`; End jumps to `max`; a double-click animates to `defaultValue`, not clamped to `max`; VoiceOver exposes `increasedValue = clamp(value + 10)`.
- `app/test/features/shell/shell_layout_test.dart` -- unit tests of `resolve`; :9-33 (collapse rule numbers) and :101-110 (drag limits) expect today's rule (T26) and change.
- `app/test/features/shell/pinned_panel_test.dart` -- widget tests with `_Rig`/`_pump(tester, window:, inspector: true)`, `_panel(tester)`, `_edge` (panel edge), the inspector as `find.byKey(Key('inspector'))`, `useShellWindow(tester, Size)`. :117-129 and :159-191 expect today's rule and change. New witnesses go here.
- `app/test/features/shell/floating_shell_test.dart` -- inspector tests without a pinned panel (:678-801); they must keep passing unchanged.
- `_bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md` -- :13 "the inspector before a pinned panel" describes the old rule.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/shell/pinned_panel_test.dart` -- add widget witnesses for R19-1 … R19-10 (drag with `tester.startGesture` + `moveBy` and read widths every pump; resize with `useShellWindow`; close the inspector by pumping `rig.shell(inspector: false)` and reading the inspector's width each frame; End via focus + `sendKeyEvent`; semantics via `ensureSemantics`); update :117-129 (1250 window: panel stops at 1250 − 88 − 404 − 320 = 438, inspector 380, graph 320) and :159-191 (1122 in place of 1112: 270/420; the return at 1112 stays 300/380). Also (review pass 1): close and reopen the inspector at 1122 twice and read 270/420 each time; a double-click on the inspector edge at 1122 after the panel drag of R19-5 (panel 310, inspector 380) gives inspector 450 and panel 240 with the inspector's remembered width 460; under reduce motion (`ZsAppearance(reduceMotion: true)`) a double-click on the panel edge after the inspector drag of R19-3 (panel 240, remembered 300) shows the panel at 300 and the inspector at 390. Run them red against the old code first -- the witness rule.
- [x] `app/test/features/shell/shell_layout_test.dart` -- update the collapse-rule rows to the proportional numbers (1192 300/460, 1122 270/420, 1052 240/380, 1051 collapsed) and the drag limits (pinned 1192: `panelMax` 380, `inspectorMax` 520; `_layout(2000).panelMax` 2000 − 88 − 404 − 320); add unit cases for the drag rule and the D10 branch through the new `resolve` parameters; a case at 1121 (no `shown`) where both widths are whole numbers that sum to the room, 689; every test name states only what it asserts -- T26.
- [x] `app/lib/src/features/shell/shell_layout.dart` -- add the shown-widths input and the resized-side input to `resolve`, the proportional and drag rules (the proportional split rounded to whole points, see Design Notes), the D11 limits, the D10 inspector width; rewrite the class doc comment for the new rule (no story references) -- the width model.
- [x] `app/lib/src/features/shell/shell_controller.dart` -- keep the widths on screen from each `layoutFor` and pass them back only as Design Notes says (after a layout where both showed, or while the inspector is closed); mark the side whose setter ran, also when the value equals the remembered width, and notify then too; clear the mark after the next `layoutFor`; update the "Widths" paragraph of the class doc -- the state the model needs.
- [x] `_bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md` -- replace "the inspector before a pinned panel" in :13 with the new rule (proportional on window resize, a drag takes from the graph then the other side down to its minimum, the other side grows back, the limit counts the other side at its minimum; with the inspector closed the panel detaches once it is at its own minimum), and correct :12 "an island grows until `--graph-min-w` of graph remains" so it says the graph keeps 320 while the island grows on into the other island's room down to that island's minimum -- criterion 10.
- [x] Follow-up review amendment (see Plan Change Log, follow-up pass) -- re-apply the kept diff, then: `shell_layout.dart` drops the rounding in `_sharedWidths` (exact proportional move of both sides, see Design Notes "Whole points") and the class doc's rounding sentence says the widths are exact and the remembered widths whole; `shell_controller.dart` rounds in both setters and the two commits report the stored value, and its "Widths" paragraph is rewritten in Plain Language, leading with the point (each layout hands its widths and the side whose setter ran to the next layout, so a resize or a drag starts from what shows; then the three cases that start from the remembered widths; then that the setters store whole points); `pinned_panel_test.dart` gets a widget test that narrows 1192 → 1122 and widens 1052 → 1122 in 1 pt steps (`useShellWindow` + `tester.pump()` per step) and expects 270/420 (within 1e-6) at the end of each, and a widget test at 1121 that focuses the panel edge, presses → and expects the remembered and committed panel width 280; `shell_layout_test.dart` replaces the 1121 rounding case with a unit case that chains `shown` through 1 pt steps from 1192 to 1122 and expects 270/420 (within 1e-6), and a case at 1121 where both widths sum to the room, 689. Run each new or changed test red with its change taken back, and list it under a "Witnesses, follow-up pass" heading.
- [x] `_bmad-output/implementation-artifacts/design_system/components/surfaces/resize.card.html` -- the prose at :49 ("a drag stops there; a narrower window shrinks the islands to their minimum first") states the new rule in the same words as ResizeEdge.prompt.md; leave the card's demo JSX (:30-44) unchanged and name it in `deferred:` for Ralph -- the DS text says one rule.

**Acceptance Criteria:**
- R19-AC1: WHEN `ShellLayout.resolve` runs for a pinned, uncollapsed panel beside the open inspector without the shown widths, the system shall start from the remembered widths (criterion 9).
- R19-AC2: WHILE the inspector is closed, the layout with a pinned panel and the layout without one shall equal today's except the closing inspector's width.
- R19-AC3: WHEN the run ends, `deferred:` shall hold Ralph's visual check of the shell with a pinned panel and the inspector (resize the window, drag both edges, close the inspector) and the publish of the ResizeEdge text to claude.ai.

## Implementation Notes

- `ShellLayout.resolve` takes `shown` and `resized` as designed; the new `enum ShellSide` sits after `ShellLayout` in `shell_layout.dart`. `_pinnedWidths` became `_widths` (it now also handles the unpinned case and clamps the remembered widths), and the both-shown rule lives in `_sharedWidths`: `resolve` had been exactly at `avoid_long_functions`' 50 lines, and the new inputs and limits pushed it to 61.
- `_sharedWidths` clamps the start widths to [minimum, remembered], so a stale `shown` (after a re-pin, a reopen, or a setter run while the inspector was closed) never starts above the remembered width.
- The controller stores `(layout.panelWidth, layout.inspectorWidth)` after every `layoutFor` and clears `_resized` there; `_wouldCollapse` passes neither.
- `floating_shell.dart`, `shell_panels.dart` and `ZsResizeEdge` are unchanged.
- Review pass 1 (bad_plan, iteration 1): pass 1's code was reverted; its diff is kept at `/private/tmp/claude-502/s/074665033546/scratchpad/14-47-pass1.diff` for re-derivation (see Plan Change Log).
- Pass 2 re-applied pass 1's diff and changed only what the amendment names: the controller keeps a `_bothShown` flag (pinned, not collapsed, inspector open) beside `_shown` and passes `shown` only when it is set or the inspector is closed; the two width setters drop their equality check, so every call marks the side and notifies; `_sharedWidths` returns the remembered widths when the widening split reaches them (t = 1) and otherwise rounds the panel to whole points and gives the inspector `room − panel`; the `ShellLayout` and `ShellController` docs say so; the DS prose at ResizeEdge.prompt.md:12-13 and resize.card.html:49 states the new rule (the card's demo JSX stays, deferred).
- Follow-up pass re-applied pass 2 (`git checkout 4ba28afa` of the six code and DS files; the working tree held the baseline code) and changed only what the amendment names: `_sharedWidths` returns `panel + panelRoom · t` and `inspector + inspectorRoom · t` with no rounding; the `t == 1` shortcut went too, as `t` is already capped at 1 and the exact form lands on the remembered widths; the class doc says the widths are exact and the remembered widths whole. Both controller setters store `value.roundToDouble()`, both commits report the stored value, and the "Widths" paragraph is rewritten. One test beyond the Tasks item: `at 1121 ← on the inspector edge remembers and commits 429`, the inspector's twin of the panel key-step test, so the inspector setter and commit have a witness too (it sets `onInspectorWidthCommitted` on the rig's controller; the rig is unchanged).

## Plan Change Log

### 2026-12-06 — Review pass 1 (bad_plan loopback, iteration 1)
- Trigger: three lenses found that a reopened inspector beside a pinned panel starts from its frozen exit width while the panel grew back, so each close-and-reopen at one window width moves width to the panel (1122: 270/420 → 282/408 → 288/402 …). The Design Notes prescribed "reopen and re-pin start from the stored shown widths".
- Amended (outside the intent contract): Design Notes `shown` (passed only after a both-shown layout or while the inspector is closed), the setters mark and notify on every call, a new "Whole points" paragraph, "Reopen and re-pin"; Tasks: the new tests (reopen twice, inspector-edge double-click, reduce-motion panel reset, 1121 rounding), the DS text at ResizeEdge.prompt.md:12 and resize.card.html:49.
- Known-bad states avoided: width drift on inspector toggles; an edge report equal to the remembered width leaving the squeezed width on screen; fractional remembered widths persisted by key steps; DS text that says a drag stops at 320 of graph.
- KEEP: pass 1's diff is at `/private/tmp/claude-502/s/074665033546/scratchpad/14-47-pass1.diff` — reuse it as the starting point (its `_widths`/`_sharedWidths` split for `avoid_long_functions`, the `ShellSide` enum, the D10 and D11 code, the class doc, the widget tests and helpers `_inspectorEdge`, `_inspectorWidth`, `_graphWidth`, `_expectWidths`, the unit cases). Change only what the amendment names. Re-run each witness red against the baseline (`git stash` or the baseline files) and record the failures again.

### 2026-12-06 — Follow-up review pass (bad_plan loopback, iteration 1)
- Trigger: the blind and verification-gap lenses found that rounding the proportional split to whole points in every layout, with the rounded widths fed back as `shown`, makes the widths depend on the resize's step size: in a live window resize (about 1 pt per frame) the panel's share of a step stays under 0.5 and rounds to 0, so 1192 → 1122 in 1 pt steps ends at 275/415, not R19-1's 270/420 (widening 1052 → 1122 ends at 265/425). Every resize test jumped once to its target. The Design Notes "Whole points" paragraph prescribed the rounding in the model.
- Amended (outside the intent contract): Design Notes "Whole points" (no rounding in the model; the setters store whole points; the commits report the stored value); a new Tasks item with the 1 pt step widget and unit tests, the 1121 key-step test and the controller doc rewrite.
- Known-bad states avoided: step-size-dependent widths in a live resize; fractional remembered widths from key steps or reset ticks (the reason the rounding was added in pass 1's loopback); a doc paragraph that breaks Plain Language.
- KEEP: the code of pass 2 as committed in `4ba28afa`; its diff since the baseline is kept at `/private/tmp/claude-502/s/074665033546/scratchpad/14-47-pass2.diff`. Re-apply it as the starting point and change only what this amendment names: `_sharedWidths`' last lines (drop `roundToDouble` and the `t == 1` shortcut only if the exact form makes it unneeded; keep the clamps of the start widths), the class doc sentence on rounding, the two setters, the two commits, the controller's "Widths" paragraph, the 1121 unit case, and the new tests. Keep every other test, helper, witness entry and the DS text unchanged. Run each new or changed witness red against its change taken back.

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 17 findings — high 0, medium 7, low 7, false 3, maybe-false 0 (rows that share a root cause are grouped as noted)
- findings:
  - `[low]` `[bad_plan]` (blind) The proportional split gives fractional widths; key steps then persist fractional remembered widths (1121: 269.57/419.43) — real: `ZsResizeEdge.by` does not round; amended: "Whole points" in Design Notes and a 1121 unit case.
  - `[low]` `[reject]` (blind) The panel jumps 270 → 300 in the first frame of the inspector's exit — the intent asks only that the panel is 300 after the exit; the graph's right inset already changes at once when the inspector closes, and holding the panel would add a branch for a 30 px step.
  - `[medium]` `[bad_plan]` (blind) A reopened inspector starts from a stale width; widths depend on history — verified by hand: close at 1122 then reopen gives 282/408, not 270/420; amended: `shown` passed only after a both-shown layout or while the inspector is closed; new widget test reopens twice.
  - `[low]` `[reject]` (blind) No `shell_controller_test` for `_shown`/`_resized` — the widget tests of R19-3, R19-7 and the new reopen test fail when either is removed (verification-gap lens traced this); a unit test adds nothing the widget level misses.
  - `[low]` `[bad_plan]` (blind) DS text contradicts itself: ResizeEdge.prompt.md:12 "grows until 320 of graph remains" and resize.card.html:49 "a drag stops there" describe the old limit; the inspector-closed detach case is not covered — amended: both prose lines in the Tasks; the card's demo JSX goes to `deferred:`.
  - `[medium]` `[bad_plan]` (blind) Criterion 10's double-click on the inspector edge has no test — real gap against the intent's "an edge (460 or 300)"; amended: a widget test in Tasks.
  - `[low]` `[bad_plan]` (blind) The unit test named "without the shown widths … starts from the remembered ones" asserts only the `shown` half — amended: Task says every test name states only what it asserts.
  - `[false]` `[reject]` (blind) Dragging a squeezed side wider lowers its remembered width (420 + 10 stores 430 < 460) — intended: criterion 3 sets the remembered inspector to 450 after the drag, and Scope 1 says a drag of its own edge sets the remembered width.
  - `[medium]` `[bad_plan]` (edge-case) A setter call with a value equal to the remembered width does not mark the side or notify; a reduce-motion reset of a squeezed panel (shown 240, remembered 300) reports 300 once and the panel stays 240 — verified: `startReset` with `Duration.zero` calls `_report(300)` once (`zs_resize_edge.dart:318`), the setter skips it; amended: setters mark and notify on every call; a reduce-motion widget test.
  - `[low]` `[reject]` (edge-case) Opening the inspector beside a pinned panel narrows the panel too (1122: 300 → 270) — follows the intent's proportional sharing and criterion 9 (the same widths as a new window); recorded in `deferred:` as a question for Ralph.
  - `[medium]` `[bad_plan]` (edge-case) The controller doc promises "the side whose setter ran", but equal values are dropped — same root cause as the setter finding; grouped.
  - `[medium]` `[bad_plan]` (verification-gap, other) Reopening the inspector drifts width toward the panel on each toggle — same root cause as the stale-reopen finding; grouped.
  - `[medium]` `[bad_plan]` (intent-alignment, gap 1) An edge report equal to the remembered width leaves the squeezed width on screen — same root cause as the setter finding; grouped.
  - `[medium]` `[bad_plan]` (intent-alignment, gap 2) Inspector-edge double-click untested — same as the blind finding; grouped.
  - `[low]` `[bad_plan]` (intent-alignment, gap 3) Opening the inspector narrows both, and a reopened inspector starts from its last exit width — the second half is the stale-reopen root cause (grouped, amended); the first half is the rejected low above.
  - `[false]` `[reject]` (intent-alignment, gap 4) The test reads no semantics maximum attribute — `ZsResizeEdge` exposes a slider with value and increased/decreased values only (`zs_resize_edge.dart:485-493`); at the limit VoiceOver's increase reads "450 points", which is how the maximum is heard; the widget's `max` is checked too.
  - `[false]` `[reject]` (intent-alignment, gap 5) "Seen failing before the change" cannot be shown from the diff — the plan's Witnesses list records each failure seen against the baseline.

### 2026-12-06 — Review pass (iteration 1, after re-derivation)
- verdicts: 24 findings — high 0, medium 3, low 15, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (intent) Criterion 9's relaunch is tested with a bare `ShellController()`, not through `FloatingShellViewModel` — the view model seeds the same constructor (`floating_shell_view_model.dart:26-28`), so it takes the same `_shown == null` path the test runs.
  - `[low]` `[reject]` (intent) The rig does not wire `onInspectorWidthCommitted`, so the inspector's saved width is not read — the remembered width is read; `commitInspectorWidth` is unchanged code that sets and reports the same value.
  - `[low]` `[reject]` (intent) Reopening the inspector and pinning a panel start from the remembered widths, while the Notes say only a new window or relaunch does — the closed inspector has no width on screen to start from; starting from its frozen exit width drifted on every toggle (pass 1); the choice and the inspector-open question are in `deferred:`.
  - `[false]` `[reject]` (intent) VoiceOver's maximum is checked through `increasedValue` and `max` — carried: the edge exposes no maximum attribute; at the limit the increase reads "450 points".
  - `[low]` `[reject]` (intent) During the exit the panel is already 300 — carried: the intent asks only for 300 after the exit.
  - `[false]` `[reject]` (intent) "Seen failing" cannot be confirmed from a diff — carried: the plan's Witnesses record each failure.
  - `[false]` `[reject]` (intent) `design_system/readme.md:328` (D6) still names the old rule — it is a dated decision-log entry, which records history and is not rewritten.
  - `[low]` `[defer]` (edge-case) A drag on a squeezed edge that returns to its start leaves the remembered width at the on-screen width in memory without a commit — pre-existing: the edge has always started from `value` (the width on screen) and skips `onChangeEnd` when the value is unchanged (`zs_resize_edge.dart:377`); the old rule squeezed the panel too (1080: 268).
  - `[low]` `[reject]` (edge-case) In a zoomed window with a fractional room the rounded split can leave the inspector up to 0.5 pt under 380 — with whole-point windows `room − round(panel)` stays within [380, remembered] (both bounds are whole); a zoomed window is rare and the error is under half a point.
  - `[low]` `[reject]` (edge-case) An inspector-edge change in the same layout as the panel's return from a collapse overrides the return rule — needs a drag and a window resize past 1112 in one frame; the result still keeps 320 of graph and both minimums.
  - `[false]` `[reject]` (edge-case) "Only a fresh controller starts from the remembered widths" — that sentence is the plan's; the code's docs (`shell_controller.dart` Widths paragraph, `ShellLayout` class doc) list the three cases correctly.
  - `[low]` `[reject]` (blind) The DS card's demo JSX contradicts its new text — the demo is design work and already in `deferred:` for Ralph.
  - `[low]` `[reject]` (blind) The panel jumps during the inspector's exit, and the exit leaves under 320 px between the islands — carried; the graph's right inset already drops to the closed value at once (pre-existing), and before the change the exiting inspector was 460, wider still.
  - `[low]` `[reject]` (blind) Rounding can break the clamps with a fractional room or remembered width — same as the edge-case rounding row.
  - `[false]` `[reject]` (blind) `_sharedWidths` throws when room < both minimums and has no assert — the only caller runs it after the collapse check, which guarantees room ≥ 240 + 380 (or ≥ remembered panel + 380 after a collapse).
  - `[medium]` `[patch]` (blind) The controller's new state has no direct test; `notified == 2` cannot tell old and new setters apart — grouped with the verification-gap rows below; fixed by their widget witnesses.
  - `[low]` `[reject]` (blind) A setter call before the first layout makes that layout fixed-side; two setters in one frame keep only the last mark — production seeds through the constructor; the fixed-side result also starts from the remembered widths; the two edges cannot both change in one frame.
  - `[low]` `[reject]` (blind) No tests for pinning beside the open inspector, switching the pinned item, unpinning, a resize during the exit — pinning takes the same null-`shown` path the reopen test runs; the others keep their pre-change code paths.
  - `[low]` `[reject]` (blind) VoiceOver's increase/decrease actions are not triggered; a narrowing reset is untested — the actions call the same `by` path as the key steps, which the End test runs.
  - `[false]` `[reject]` (blind) A nudge or reset on a squeezed edge overwrites the remembered width — carried: criterion 3 sets the remembered width from the drag, and criterion 10's reset squeezes the other side by design.
  - `[low]` `[patch]` (blind) Doc nits: the `resolve` parameter doc wraps mid-sentence; the DS text says each limit counts the other island at its minimum without "while both show" — fix: reflow the doc; add "while both show" in ResizeEdge.prompt.md and resize.card.html.
  - `[medium]` `[patch]` (verification-gap) The `_bothShown` hand-off is never exercised: the resize-after-drag test picks widths where starting from the remembered widths gives the same numbers — fix: assert 1117 → 240/445 right after the release, witnessed with `_bothShown ||` taken back.
  - `[medium]` `[patch]` (verification-gap) The inspector setter's unchanged-value path has no witness — fix: a reduce-motion inspector-edge double-click after the panel drag (450/240), witnessed with the inspector setter's guard put back.
  - `[low]` `[reject]` (verification-gap, other) Home on a squeezed panel (240 on screen) reports nothing and leaves 300 remembered; → stores 250 — follows from the edge measuring from the width on screen, as criterion 3 asks; changing it means changing `ZsResizeEdge`, which the plan keeps out.

### 2026-12-06 — Review pass (follow-up pass)
- verdicts: 23 findings — high 0, medium 3, low 16, false 4, maybe-false 0
- Witness check (the dispatch's focus): each "Witnesses" entry was read against its test in `pinned_panel_test.dart` and `shell_layout_test.dart`; every listed test asserts a value the named change produces and the recorded failure matches what that change taken back gives (e.g. R19-2's 1300 row fails without the `t == 1` branch, R19-5's return to 270 fails without `shown`). No entry names a test that cannot fail on its change. The change of behaviour without a witness is the one below: the proportional rule chained through `shown` is witnessed only with single jumps, never with the small steps of a live resize.
- findings:
  - `[medium]` `[bad_plan]` (blind) Rounding the split on every layout makes a live resize (1 pt steps) end at different widths than a jump: 1192 → 1122 gives about 275/415, not 270/420 — verified at `shell_layout.dart:222`: the panel's share of a 1 pt step is 60/140 ≈ 0.43, rounds to 0, and the rounded width is fed back as `shown` (`shell_controller.dart:160`); amended: Design Notes "Whole points" (no rounding in the model, setters store whole points), a 1 pt step widget test and unit case.
  - `[low]` `[reject]` (blind) The panel jumps 270 → 300 when the inspector closes and 300 → 270 when it opens — carried: the pass 1 and pass 2 rows on the panel during the exit, and the `deferred:` question on the inspector opening.
  - `[low]` `[defer]` (blind) An unpinning panel exits at its remembered width, not its squeezed width, and the inspector jumps to its width alone in the same frame — pre-existing: the unpinned branch returned the remembered width before this story (`shell_layout.dart:148`), and the old rule squeezed the panel too; added to `deferred:`.
  - `[low]` `[reject]` (blind) Closing and reopening the inspector after a panel drag starts from the remembered widths (310/460 → 273/417) — carried: pass 2's row "reopening the inspector … start from the remembered widths"; the reopen path is witnessed by the close-and-reopen test.
  - `[false]` `[reject]` (blind) A widening drag of a squeezed side first lowers its remembered width (430 < 460) — carried: pass 1's false row; criterion 3 sets the remembered width from the drag.
  - `[low]` `[reject]` (blind) The controller's new state (`_shown`, `_bothShown`, `_resized`, unchanged-value setters) has no unit test — carried: pass 1's row; the widget witnesses fail when each part is taken back.
  - `[low]` `[reject]` (blind) The whole-points guarantee is partial: the fixed-side branches and `room − split` can be fractional in a zoomed window — carried: pass 2's zoomed-window row; moot after the amendment, which rounds the remembered widths instead.
  - `[low]` `[reject]` (blind) `_bothShown` repeats `ShellLayout.resolve`'s `both` condition — the two read the same three inputs in the same frame; a shared getter adds public surface to `ShellLayout` for no failure seen.
  - `[false]` `[reject]` (blind) The DS keyboard line does not say End squeezes the other island — the keyboard line's "maximum" is the edge's `limit`, which ResizeEdge.prompt.md:13 defines as counting the other island at its minimum while both show; the text does not contradict itself.
  - `[low]` `[patch]` (blind) The controller's "Widths" doc paragraph breaks Plain Language (a nested parenthetical in mid-sentence) — folded into the amendment's Tasks item: the paragraph is rewritten, leading with the point, while it gains the setters' rounding.
  - `[low]` `[reject]` (edge-case) The panel snaps on inspector close and open, with no tween — carried: same as the blind row above.
  - `[low]` `[bad_plan]` (edge-case) A fractional remembered width (an interrupted reset tick) lets the panel exceed it by up to 0.5 and persist fractions — same root cause as the rounding row (rounding placed in the model, not on the remembered widths); grouped; the amendment rounds in the setters.
  - `[false]` `[reject]` (edge-case) "Only a fresh controller starts from the remembered widths" does not match the code — carried: pass 2's false row; the code's docs list the three cases.
  - `[medium]` `[bad_plan]` (verification-gap) No test resizes the window in small steps; the proportional split depends on step size — pre-verified gap; same root cause as the blind rounding row; grouped; amended: the 1 pt step widget test.
  - `[medium]` `[bad_plan]` (verification-gap, other) Rounding in every layout and feeding it back makes the rule step-size dependent — same root cause; grouped.
  - `[low]` `[reject]` (intent) Reopening the inspector and pinning a panel restart from the remembered widths — carried: pass 2's row.
  - `[low]` `[reject]` (intent) During the exit the panel is already 300; the closed inspector keeps its exit width in every closed layout — carried for the first half; the second half is not observable (the insets use 0 while the inspector is closed, and a reopen resolves without `shown`).
  - `[low]` `[bad_plan]` (intent) Rounding to whole points is not in the intent — the rounding is the root cause of the step-size row; grouped; the amendment moves it to the remembered widths.
  - `[low]` `[reject]` (intent) The tests resize with `useShellWindow`, focus the edge with `requestFocus`, read VoiceOver's value without running a VO action, and close the inspector by swapping its child — these are the rig's ways to reach the same layout and edge code a user reaches; the focus, VO action and close paths are unchanged by this story.
  - `[low]` `[reject]` (intent) Relaunch is tested with a bare `ShellController` — carried: pass 2's row.
  - `[low]` `[reject]` (intent) The rig does not wire `onInspectorWidthCommitted` — carried: pass 2's row.
  - `[low]` `[reject]` (intent) R19-7's widget test reaches 1182 through an extra 1117 step — the test still checks 300/450 at 1182 and 270/415 at the next 1117, as the row asks; the extra step adds the `shown` hand-off check.
  - `[false]` `[reject]` (intent) The Witnesses and `deferred:` cannot be confirmed from the diff — carried: pass 1's false row.

### 2026-12-06 — Review pass (follow-up pass, after re-derivation)
- verdicts: 25 findings — high 0, medium 0, low 21, false 4, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind) An unpinned panel exits at its remembered width (1122: 270 → 300) and the inspector jumps 420 → 460 in the same frame — carried: the `deferred:` entry of the previous pass; between 1112 and 1192 the jump comes with the proportional split (the old rule kept the panel at 300 there), but the intent's Never keeps the layout without a pinned panel unchanged, so the fix is out of scope.
  - `[low]` `[reject]` (blind) VoiceOver reads fractional widths (1121: "269.6 points", increase "279.6 points") while a key step stores 280 — real: `_points` rounds to 0.1 and the setter to whole points; it shows only while both share the room in part, for VoiceOver users, and the fix (rounding in the edge, or in the model) is excluded by the intent (no change to `ZsResizeEdge`) or breaks the step-size fix.
  - `[low]` `[patch]` (blind) The proportional split is not clamped: chained small steps miss the minimums by ulps — verified with a probe test: 0.5 pt steps from 1192 to 1052 end at (240.00000000000003, 380.00000000000006), so the panel edge at 1052 is not at its minimum (its cursor shows both directions); fix sent to the implementer: exact minimums when the room is the two minimums, exact remembered widths when the room holds both.
  - `[low]` `[reject]` (blind) Exact widths put the island edges and the graph insets at subpixel positions, which can blur on a 1x display — a consequence of the amended design (exact widths keep a live resize step-size independent); Macs since 2016 run at 2x, and snapping only what is drawn needs a second width per side.
  - `[low]` `[patch]` (blind) The layout doc says a resize in small steps ends where one jump ends, but back and forth after a drag drifts — real for off-line widths (narrowing and widening share by different rooms); fix sent: "a resize in one direction".
  - `[low]` `[reject]` (blind) The controller's state machine has no unit tests — carried: pass 1's row.
  - `[low]` `[patch]` (blind) Persisted widths are not rounded: the constructor takes them as they are, while the layout doc says the controller rounds the remembered widths — real for a fraction saved before this change; fix sent: the doc says the setters round them.
  - `[low]` `[reject]` (blind) The setters mark and notify on every call; a width set before the first layout makes that layout fixed-side — carried: pass 2's row; a drag held at its limit rebuilds the layers once per pointer move, as any drag move does.
  - `[low]` `[patch]` (blind) The controller doc lists three cases that start from the remembered widths and misses the return from a collapse — real: `_bothShown` is false while collapsed, so `shown` is null and the panel is fixed; fix sent: add the fourth case.
  - `[false]` `[reject]` (blind) The new width model has no provenance in the class doc — the class doc cites `DS components/surfaces/ResizeEdge.prompt.md`, which states the new rule.
  - `[low]` `[patch]` (blind) The new DS prose sentence on the proportional resize is too long to read — real against the Plain Language rule (60+ words); fix sent: split it into short sentences in ResizeEdge.prompt.md:13 and resize.card.html:49.
  - `[false]` `[reject]` (blind) The claude.ai design-system artifact is not updated — the publish is in `deferred:` for Ralph, and the intent's Never forbids a publish in this run.
  - `[low]` `[reject]` (edge-case) Home or a drag clamped at the minimum on a squeezed island reports nothing — carried: pass 2's row.
  - `[low]` `[patch]` (edge-case) `t` can fall below −1 and take a side a few ulps below its minimum — same root cause as the unclamped split; grouped; same fix.
  - `[low]` `[reject]` (edge-case) VoiceOver's increase from a fractional width announces 279.6 while 280 is stored — grouped with the VoiceOver row above; same reason.
  - `[low]` `[reject]` (edge-case) `unpin()` then `activate()` before the next layout starts the re-pinned panel from the widths on screen — `_shown` then holds what showed one frame before, clamped to [minimum, remembered]; the panel continues from what the user saw, which is no visible fault.
  - `[false]` `[reject]` (edge-case) "Only a fresh controller starts from the remembered widths" — carried: pass 2's false row.
  - `[low]` `[defer]` (verification-gap, other) An unpinned panel jumps to its remembered width during its exit — carried: same as the blind row above.
  - `[low]` `[patch]` (verification-gap, other) The constructor does not round, against the docs' "whole points" — grouped with the blind persisted-widths row; same fix.
  - `[low]` `[reject]` (intent) Reading R-B: a reopened inspector and a newly pinned panel start from the remembered widths — carried: pass 2's row.
  - `[low]` `[reject]` (intent) R19-8's panel moves to 300 at once and is checked only after the exit — carried: the pass 1 and pass 2 rows.
  - `[low]` `[reject]` (intent) The rounding setters reach drags without a pinned panel — drags already report whole points (`zs_resize_edge.dart:354`); only reset ticks and key steps from a fractional width change, by under 1 pt, and only the end value of a reset is committed.
  - `[low]` `[reject]` (intent) The tests close the inspector by a prop change, pin through `activate`, run R19-5's return as a second gesture, and run R19-7's direct path only at the unit level — carried: the rig rows of the previous passes.
  - `[low]` `[reject]` (intent) The controller hand-off is tested only through widget tests — carried: pass 1's row.
  - `[false]` `[reject]` (intent) The witness rule is recorded only in the plan — carried: pass 1's false row.

## Design Notes

**Inputs of `resolve`.** Two new optional named parameters:
- `({double panel, double inspector})? shown` -- the effective widths of the previous layout, or null. The controller stores `(layout.panelWidth, layout.inspectorWidth)` after every `layoutFor`, and a flag whether that layout showed a pinned, uncollapsed panel beside the open inspector. It passes `shown` to the next `resolve` only when that flag is set (a resize or a drag continues from the widths on screen) or when the inspector is now closed (D10 needs the exit width); otherwise null. So a fresh controller, an inspector that opens beside a pinned panel, and a panel pinned beside the open inspector all start from the remembered widths: closing and reopening the inspector at one window width gives the same widths each time (review pass 1: starting from the frozen exit width drifted 270/420 → 282/408 → 288/402 …).
- `ShellSide? resized` -- a new two-value enum `ShellSide { panel, inspector }` in `shell_layout.dart`: the side whose setter ran since the previous layout. The setters set it and notify on every call, also when the value equals the remembered width (a reduce-motion reset, or a drag move that lands on the remembered width, reports that width once while the width on screen differs); `layoutFor` passes it and clears it.

**Whole points (amended in the follow-up review pass).** The model does not round. `_sharedWidths` moves both sides by the exact proportion (panel + panelRoom · t, inspector + inspectorRoom · t, as pass 1 had it), so the result does not depend on the step size: narrowing keeps the ratio of the rooms above the minimums, widening keeps the ratio of the rooms below the remembered widths, and a resize in 1 pt steps ends where one jump ends (1192 → 1122: 270/420 both ways). Rounding the split in every layout and feeding it back as `shown` broke that: a 1 pt step gives the panel a share under 0.5, which rounds to 0, so the inspector took every step (1192 → 1122 in 1 pt steps ended at 275/415). The remembered widths are whole points instead: the controller's `panelWidth` and `inspectorWidth` setters store `value.roundToDouble()`, and `commitPanelWidth` / `commitInspectorWidth` report the stored value. So a key step from a fractional width on screen (1121: 269.57 + 10) remembers and commits 280, and a reset tick never stores a fraction. A width on screen can be fractional while both share the room in part (at 1121 without `shown`: 269.57/419.43); the edge's drag already rounds its values.

**The both-shown branch** (pinned, not collapsed, inspector open), A = W − 88 − 24 − 320:
- Fixed side X: `resized`, or the panel when `wasCollapsed` (the return from a collapse stays as today: panel at its remembered width, inspector at what is left). x = clamp(rX, minX, A − minY); y = clamp(A − x, minY, rY).
- Otherwise start (p0, i0) = shown ?? (rp, ri). If p0 + i0 > A: cut the excess in proportion to (p0 − 240) and (i0 − 380). If p0 + i0 < A: grow in proportion to (rp − p0) and (ri − i0), at most to the remembered widths. Both results are fixpoints, so a second `layoutFor` in a frame changes nothing.
- Example: 1192 → 1122, A = 690, excess 70, rooms 60 and 80: panel 300 − 30 = 270, inspector 460 − 40 = 420.

**Inspector closed, panel pinned (D10):** inspector = `shown?.inspector ?? rememberedInspector`; each closed layout hands the same value on, so the exit keeps 420. The panel's width stays as today.

**Limits (D11):** `panelMax = max(240, W − 88 − minRight − 320)` with minRight = 380 + 24 while the inspector is open, else the right side as today; `inspectorMax = max(380, W − leftMin − 24 − 320)` with leftMin = 88 + 240 while the panel shows, else 76. Unpinned and inspector-closed limits are unchanged in value.

**Reopen and re-pin** start from the remembered widths (see `shown` above), as a new window does; the return from a collapse keeps its own rule (panel fixed).

## Verification

**Commands:**
- `cd app && flutter test test/features/shell/` -- expected: all pass; the new witnesses failed against the baseline first.
- `cd app && flutter test test/features/graph/graph_view_test.dart test/features/graph/graph_drag_test.dart test/features/graph/file_mask_matcher_test.dart test/features/undo_timeline/undo_timeline_rail_item_test.dart test/features/bookmarks/list_rail_item_test.dart` -- expected: pass (they build `ShellLayout` or a `ShellController`).
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `cd app && dart format --set-exit-if-changed lib test` -- expected: exit 0.

**Manual checks (if no CLI):**
- Visual check in the running app or catalogue: deferred to Ralph (no backgrounded process in this run).

**Checks run (2026-12-06, pass 1; its code was reverted for the review loopback, see Plan Change Log):**
- `cd app && flutter test test/features/shell/ test/features/graph/graph_view_test.dart test/features/graph/graph_drag_test.dart test/features/graph/file_mask_matcher_test.dart test/features/undo_timeline/undo_timeline_rail_item_test.dart test/features/bookmarks/list_rail_item_test.dart` -- 319 passed.
- `cd app && flutter test` on the other tests that build a `ShellController` or `FloatingShell` (`test/widgetbook/`, `home_page_test`, `push_sheet_test`, `operation_changes_model_test`, `graph_search_field_test`, `graph_minimap_test`, `graph_view_controls_test`, `project_capsule_test`) -- 821 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (the first run flagged `avoid_long_functions` on `resolve`, 61 lines; fixed by moving the width decision into `_widths`).
- `cd app && dart format --set-exit-if-changed lib test` -- exit 0.

**Witnesses, pass 1** (all new or changed tests in `pinned_panel_test.dart` were run against the baseline code first; all failed):
- `the collapse rule in the window: 1192 · 1122 · 1052, …` (R19-1) -- baseline: `Expected: <270.0> Actual: <300.0>` at 1122.
- `a widening window gives the width back in the same proportion, …` (R19-2) -- baseline: `Expected: <270.0> Actual: <300.0>`.
- `dragging the inspector edge wider takes the room from the panel, …` (R19-3, R19-4, D11) -- baseline: `Expected: <430.0> Actual: <390.0>`; with only the D11 limits taken back: `Expected: <430.0> Actual: <420.0>`; with the `resized` mark taken back: the same.
- `dragging the panel edge wider takes the room from the inspector, …` (R19-5, D11) -- baseline: `Expected: <290> Actual: <300.0>`; with the `shown` state taken back: `Expected: <270> Actual: <240.0>`.
- `with room a drag takes from the graph first, then from the other side` (R19-6) -- baseline and D11 taken back: `Expected: <628> Actual: <568.0>`.
- `a window resize after a drag starts from the widths on screen` (R19-7) -- baseline: `Expected: <450> Actual: <390.0>`; with the `shown` state taken back: `Expected: <450> Actual: <417.6923076923077>`.
- `a closing inspector keeps its width in every frame of its exit` (R19-8, D10) -- with only the D10 line taken back (`inspector: rememberedInspector`): `Expected: <420> Actual: <460.0>`.
- `a new window starts from the remembered widths and shares the room in proportion` (R19-9) -- baseline: `Expected: <270> Actual: <300.0>`.
- `End on the inspector edge and VoiceOver reach the limit beside the panel at 240; …` (R19-10, D11) -- baseline: `Expected: <450> Actual: <390.0>`; D11 taken back: `Expected: <450> Actual: <420.0>`.
- `with the inspector open the drag stops where 320 px of graph remain beside the inspector at 380` (changed, D11) -- baseline and D11 taken back: `Expected: <438> Actual: <358.0>`.
- `shell_layout_test.dart` (its `_layout` helper passes the new parameters, so the file does not compile against the baseline; each part was taken back in the new code instead): `the drag limits … count the other side at its minimum` failed with D11 taken back (`Expected: <380> Actual: <300.0>`); `a closed inspector keeps the width it showed …` failed with the D10 line taken back (`Expected: <420> Actual: <460.0>`); `widening after a collapse …` failed with the return-from-collapse rule taken back (`Expected: <300> Actual: <265.71…>`). The proportional rows of `the collapse rule: …` and the two `shown`/`resized` cases were not run red at the unit level; the widget witnesses above cover the same behaviour.

**Checks run (2026-12-06, pass 2, the code as it stands):**
- `cd app && flutter test test/features/shell/` -- 148 passed (`pinned_panel_test`, `shell_layout_test`, `shell_controller_test`, `floating_shell_view_model_test` among them).
- `cd app && flutter test` on every test file that names `ShellController`, `FloatingShell` or `ShellLayout` (23 files: `test/features/shell/`, `graph_view_test`, `graph_drag_test`, `file_mask_matcher_test`, `graph_minimap_test`, `graph_search_field_test`, `graph_view_controls_test`, `undo_timeline_rail_item_test`, `operation_changes_model_test`, `list_rail_item_test`, `home_page_test`, `project_capsule_test`, `push_sheet_test`, `zanshin_app_test`, `test/widgetbook/`) -- 1139 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `cd app && dart format --set-exit-if-changed lib test` -- exit 0 (0 changed).

**Witnesses, pass 2** (the lib files were set back to the baseline `c3083f93` for one run of `pinned_panel_test.dart`, then each amendment was taken back alone for one run; everything restored afterwards):
- Baseline: 13 tests failed -- the ten pass 1 witnesses with the same first failures as recorded above (R19-8 now fails at its first check, `Expected: <420> Actual: <390.0>`), and the three new ones below.
- `closing and reopening the inspector twice at 1122 gives 270 / 420 each time` -- baseline: `Expected: <270> Actual: <300.0>`; with `shown` passed after every layout (the `_bothShown || !inspectorOpen` condition taken back): `Expected: <270> Actual: <282.0>` (round 1); no other test failed in that run.
- `after a panel drag a double-click on the inspector edge widens it to 450 with the panel at 240 and remembers 460` -- baseline: `Expected: <310> Actual: <300.0>`; with the `resized` mark taken back (`resized: null`): `Expected: <310> Actual: <270.0>`.
- `under reduce motion a double-click on the squeezed panel edge shows the panel at 300 and the inspector at 390` -- baseline: `Expected: <240> Actual: <300.0>`; with the panel setter's equality check put back: `Expected: <300> Actual: <240.0>`; no other test failed in that run.
- `without the shown widths at 1121 the panel is rounded to whole points and both fill the room, 689` (unit) -- with the rounding taken back: `Expected: (270, 419) Actual: (269.57142857142856, 419.42857142857144)`.
- Review fixes: `a window resize after a drag starts from the widths on screen` now checks 1117 right after the drag (240 / 445, from the widths on screen) -- with the `_bothShown ||` hand-off taken back (`shown: !inspectorOpen ? _shown : null`): `Expected: <240.0> Actual: <270.0>`; no other test failed in that run.
- Review fixes: the inspector double-click test runs with and without reduce motion; `… remembers 460 (reduce motion: true)` -- with `if (value == _inspectorWidth) return;` put back in the inspector setter only: `Expected: <450> Actual: <380.0>`; no other test failed in that run.
- After the review fixes: `flutter test test/features/shell/pinned_panel_test.dart test/features/shell/shell_layout_test.dart` -- 39 passed; `dart format --set-exit-if-changed lib test` -- exit 0.

**Checks run (2026-12-06, follow-up pass, the code as it stands):**
- `cd app && flutter test test/features/shell/` -- 152 passed (before the inspector key-step test was added; 153 after, inside the next run).
- `cd app && flutter test` on every `*_test.dart` that names `ShellController`, `FloatingShell` or `ShellLayout` (23 files, `test/features/shell/` included) -- 1144 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `cd app && dart format --set-exit-if-changed lib test` -- 0 changed.

**Witnesses, follow-up pass** (each run with only the named change taken back, then put back):
- `a resize in 1 pt steps from 1192 to 1122, each layout starting from the last, ends at 270 / 420` (unit, `shell_layout_test.dart`) -- against pass 2's rounding in `_sharedWidths`: `Expected: a numeric value within <0.000001> of <270> Actual: <275.0>`.
- `a window resized in 1 pt steps ends at 270 / 420 at 1122, narrowing from 1192 and widening from 1052` (widget) -- against pass 2's rounding: `Expected: a numeric value within <0.000001> of <270> Actual: <275.0>` at the end of the narrowing; the widening half was not run red on its own (the test stops at the first failure).
- `at 1121 → on the panel edge remembers and commits 280` -- with the model's rounding dropped and the setters not yet rounding: `Expected: <280> Actual: <279.57142857142856>`; with only the panel setter's rounding taken back: the same; with only `commitPanelWidth` reporting its argument again: `Expected: [280.0] Actual: [279.57142857142856]`. No other test failed in these runs.
- `at 1121 ← on the inspector edge remembers and commits 429` -- with only the inspector setter's rounding taken back: `Expected: <429> Actual: <429.42857142857144>`; with only `commitInspectorWidth` reporting its argument again: `Expected: [429.0] Actual: [429.42857142857144]`.
- `a resize in small steps gives exactly 240 / 380 at 1052 and exactly 300 / 460 back at 1192, for each step size` (unit; review of the follow-up pass: `_sharedWidths` returns the two minimums when the room is at most their sum) -- without that return: `Expected: (240, 380) Actual: (240.00000000000003, 380.00000000000006)`, narrowing, step 0.5. A second return (the remembered widths when the room holds both) was tried and removed by the orchestrator: with it taken back the test still passed for steps 1, 0.5, 0.3, 3, 7, 13, so it changed no behaviour any test could see; the widening half of the test stays as a guard.
- `without the shown widths at 1121 both widths fill the room, 689` (unit) -- not a witness: it passes with and without the rounding and guards the room sum of the exact split.

**Final checks (orchestrator, after the review fixes):** `flutter test test/features/shell/` plus the five graph, undo-timeline and bookmarks files of `## Verification` -- 324 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed lib test` -- exit 0. The full gate did not run (gate rule of this run). Matrix audit: every row R19-1 … R19-10 has a passing widget test in `pinned_panel_test.dart`.

**Final checks (orchestrator, follow-up pass, after its review patches):** `cd app && flutter test test/features/shell/` plus the five graph, undo-timeline and bookmarks files of `## Verification` -- 329 passed; `cargo make --allow-private test-dart-analyze` -- first run 1 finding (`omit_obvious_local_variable_types` in the new unit test, fixed), then 0 findings; `cd app && dart format --set-exit-if-changed lib test` -- 0 changed; `flutter test test/features/shell/shell_layout_test.dart` after the fix -- 17 passed. The full gate did not run (gate rule of this run). Matrix audit: every row R19-1 … R19-10 still has a passing widget test.

## Auto Run Result

Status: built

**Summary.** The pinned panel and the inspector now share the window by Ralph's 2026-12-06 width model. A window resize moves both in proportion to their room (above the minimum when narrowing, below the remembered width when widening; the split is exact, and the remembered widths are stored as whole points). A drag, key step or reset on one edge keeps that side and lets the other give way down to its minimum or grow back to its remembered width. Each edge's limit counts the other side at its minimum (D11). A closing inspector keeps its width through its exit (D10). `ShellController` keeps the widths on screen and the side whose setter ran, and hands them to `ShellLayout.resolve`; a new window, a reopened inspector and a new pin start from the remembered widths. The collapse at 1052 and the return at 1112 are unchanged.

**Files changed.**
- `app/lib/src/features/shell/shell_layout.dart` -- the width model: `shown`/`resized` inputs, `ShellSide` enum, `_widths` and `_sharedWidths`, D10, D11, the class doc.
- `app/lib/src/features/shell/shell_controller.dart` -- keeps the widths on screen and the resized side; setters mark and notify on every call; Widths doc.
- `app/test/features/shell/pinned_panel_test.dart` -- widget witnesses for R19-1 … R19-10, reopen, reduce-motion resets; the 1250 and collapse tests updated (T26).
- `app/test/features/shell/shell_layout_test.dart` -- collapse rows, drag limits, `shown`/`resized`/D10 and rounding cases.
- `_bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md`, `resize.card.html` -- the DS text states the new rule (repo only; publishing is Ralph's).

**Review.** Pass 1 (17 findings) looped back once as bad_plan: a reopened inspector drifted width to the panel on each toggle; the setters dropped an unchanged value (a reduce-motion reset of a squeezed side did nothing); fractional widths; DS text and test gaps. Pass 2 (24 findings): 3 patched (the `_bothShown` hand-off witness at 1117, the inspector setter's reduce-motion witness, doc wording), 1 deferred (a pre-existing drag-returns-to-start divergence), 20 rejected with reasons in the Review Triage Log (6 false, 14 low).

**Follow-up pass.** The witness check found every listed witness able to fail on its change; the behaviour without a witness was the proportional rule under the small steps of a live resize. Review (23 findings) looped back once as bad_plan: rounding the split in every layout and feeding it back made a 1 pt step resize end at 275/415 instead of 270/420. The model now keeps exact widths and the setters store whole points (commits report the stored value), with 1 pt step unit and widget witnesses and key-step witnesses on both edges. The re-derived code's review (25 findings): 5 low entries patched (exact minimums at the end of a narrowing, witnessed by a small-steps unit test; the layout doc's "in one direction" and "setters round"; the fourth start-from-remembered case in the controller doc; shorter DS sentences), 2 deferred rows carried (an unpinned panel's exit width, out of scope by the intent's Never), 18 rejected with reasons in the Review Triage Log (4 false, 14 low). Patched by verdict: high 0, medium 0, low 5.

**Follow-up review recommendation:** false. This follow-up pass patched no high entry.

**Verification.** See the Final checks of the follow-up pass and its Witnesses; every behaviour change was seen failing without its change.

**Residual risks.** Not checked visually in the running app (deferred to Ralph). Widths on screen can be fractional while the two sides share the room in part (1121: 269.57 / 419.43), so VoiceOver can read "269.6 points" and announce an increase to 279.6 that stores 280; the remembered and saved widths are whole, but a fraction saved before this change stays until the next edit. Moving the window back and forth after a drag can shift the split slightly (narrowing and widening share by different rooms). An unpinned panel beside the open inspector exits at its remembered width (deferred). Opening the inspector beside a pinned panel in a narrow window now narrows the panel too (a question for Ralph in `deferred:`). The DS card's demo JSX still uses the old limits (deferred).
