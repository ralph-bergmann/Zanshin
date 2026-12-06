---
title: 'Panel and inspector widths when both are open'
type: bugfix
ticket: '47'
created: '2026-12-06'
status: built
baseline_revision: 'c3083f9333a88c006dffb559fa63a0a4fc44dda2'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 1
followup_review_recommended: true
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-panel-and-inspector-widths-when-both-are-open-fix-ui.md
warnings: [oversized]
deferred:
  - "Ralph: visual check of the shell with a pinned panel and the open inspector in the running app (resize the window, drag both edges, End / double-click on the edges, close the inspector) — no backgrounded process in this run."
  - "Ralph: publish the changed ResizeEdge text (_bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md:13) to claude.ai."
  - summary: >-
      Ralph: the DS card's demo (resize.card.html:30-44) still computes each edge's limit from the other island's current width; update it to the new rule (the other island counted at its minimum, proportional resize) when the DS is next published.
    evidence: |-
      resize.card.html:40 limit={W - RAIL_R - EDGE - GRAPH_MIN - gr} and :44 limit={W - gl - EDGE * 2 - GRAPH_MIN}; review pass 1, blind lens.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/surfaces/resize.card.html:30-44
    severity: low
  - summary: >-
      Question for Ralph: opening the inspector beside a pinned panel in a narrow window now narrows the panel too (1122: panel 300 to 270, inspector 420), as a new window does; the alternative is that the panel stays and the inspector takes the rest (300/390, the old rule's numbers).
    evidence: |-
      Follows the proportional rule and criterion 9; the criteria do not name the inspector opening. Review pass 1, edge-case lens.
    severity: low
  - summary: >-
      A drag on a squeezed edge that ends where it started leaves the remembered width at the width on screen in memory, without a commit, so memory and the saved width differ until the next commit or relaunch.
    evidence: |-
      Pre-existing: ZsResizeEdge starts a drag from its value (the width on screen) and skips onChangeEnd when the drag ends at its start (zs_resize_edge.dart:377); the setter took the intermediate values. The new width model squeezes the panel more often. Review pass 2, edge-case lens.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_resize_edge.dart:359-380
    severity: low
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

## Plan Change Log

### 2026-12-06 — Review pass 1 (bad_plan loopback, iteration 1)
- Trigger: three lenses found that a reopened inspector beside a pinned panel starts from its frozen exit width while the panel grew back, so each close-and-reopen at one window width moves width to the panel (1122: 270/420 → 282/408 → 288/402 …). The Design Notes prescribed "reopen and re-pin start from the stored shown widths".
- Amended (outside the intent contract): Design Notes `shown` (passed only after a both-shown layout or while the inspector is closed), the setters mark and notify on every call, a new "Whole points" paragraph, "Reopen and re-pin"; Tasks: the new tests (reopen twice, inspector-edge double-click, reduce-motion panel reset, 1121 rounding), the DS text at ResizeEdge.prompt.md:12 and resize.card.html:49.
- Known-bad states avoided: width drift on inspector toggles; an edge report equal to the remembered width leaving the squeezed width on screen; fractional remembered widths persisted by key steps; DS text that says a drag stops at 320 of graph.
- KEEP: pass 1's diff is at `/private/tmp/claude-502/s/074665033546/scratchpad/14-47-pass1.diff` — reuse it as the starting point (its `_widths`/`_sharedWidths` split for `avoid_long_functions`, the `ShellSide` enum, the D10 and D11 code, the class doc, the widget tests and helpers `_inspectorEdge`, `_inspectorWidth`, `_graphWidth`, `_expectWidths`, the unit cases). Change only what the amendment names. Re-run each witness red against the baseline (`git stash` or the baseline files) and record the failures again.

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

## Design Notes

**Inputs of `resolve`.** Two new optional named parameters:
- `({double panel, double inspector})? shown` -- the effective widths of the previous layout, or null. The controller stores `(layout.panelWidth, layout.inspectorWidth)` after every `layoutFor`, and a flag whether that layout showed a pinned, uncollapsed panel beside the open inspector. It passes `shown` to the next `resolve` only when that flag is set (a resize or a drag continues from the widths on screen) or when the inspector is now closed (D10 needs the exit width); otherwise null. So a fresh controller, an inspector that opens beside a pinned panel, and a panel pinned beside the open inspector all start from the remembered widths: closing and reopening the inspector at one window width gives the same widths each time (review pass 1: starting from the frozen exit width drifted 270/420 → 282/408 → 288/402 …).
- `ShellSide? resized` -- a new two-value enum `ShellSide { panel, inspector }` in `shell_layout.dart`: the side whose setter ran since the previous layout. The setters set it and notify on every call, also when the value equals the remembered width (a reduce-motion reset, or a drag move that lands on the remembered width, reports that width once while the width on screen differs); `layoutFor` passes it and clears it.

**Whole points.** When the proportional split fills the room only in part (0 < t < 1), round the panel's width to whole points and give the inspector the rest of the room, so both sum to the room; at 1121 with 300/460 the excess is 71 and the result is 270/419 (269.57 rounded). The criteria's numbers are whole already and do not change. Without this, key steps (`ZsResizeEdge.by` does not round) persist fractional remembered widths.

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

**Final checks (orchestrator, after the review fixes):** `flutter test test/features/shell/` plus the five graph, undo-timeline and bookmarks files of `## Verification` -- 324 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed lib test` -- exit 0. The full gate did not run (gate rule of this run). Matrix audit: every row R19-1 … R19-10 has a passing widget test in `pinned_panel_test.dart`.

## Auto Run Result

Status: built

**Summary.** The pinned panel and the inspector now share the window by Ralph's 2026-12-06 width model. A window resize moves both in proportion to their room (above the minimum when narrowing, below the remembered width when widening, the split rounded to whole points). A drag, key step or reset on one edge keeps that side and lets the other give way down to its minimum or grow back to its remembered width. Each edge's limit counts the other side at its minimum (D11). A closing inspector keeps its width through its exit (D10). `ShellController` keeps the widths on screen and the side whose setter ran, and hands them to `ShellLayout.resolve`; a new window, a reopened inspector and a new pin start from the remembered widths. The collapse at 1052 and the return at 1112 are unchanged.

**Files changed.**
- `app/lib/src/features/shell/shell_layout.dart` -- the width model: `shown`/`resized` inputs, `ShellSide` enum, `_widths` and `_sharedWidths`, D10, D11, the class doc.
- `app/lib/src/features/shell/shell_controller.dart` -- keeps the widths on screen and the resized side; setters mark and notify on every call; Widths doc.
- `app/test/features/shell/pinned_panel_test.dart` -- widget witnesses for R19-1 … R19-10, reopen, reduce-motion resets; the 1250 and collapse tests updated (T26).
- `app/test/features/shell/shell_layout_test.dart` -- collapse rows, drag limits, `shown`/`resized`/D10 and rounding cases.
- `_bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md`, `resize.card.html` -- the DS text states the new rule (repo only; publishing is Ralph's).

**Review.** Pass 1 (17 findings) looped back once as bad_plan: a reopened inspector drifted width to the panel on each toggle; the setters dropped an unchanged value (a reduce-motion reset of a squeezed side did nothing); fractional widths; DS text and test gaps. Pass 2 (24 findings): 3 patched (the `_bothShown` hand-off witness at 1117, the inspector setter's reduce-motion witness, doc wording), 1 deferred (a pre-existing drag-returns-to-start divergence), 20 rejected with reasons in the Review Triage Log (6 false, 14 low).

**Follow-up review recommendation:** true. Pass 2 patched two medium entries, both test gaps on the controller's hand-off (`_bothShown`, the unchanged-value setter). The named unverified risk: the controller's width state is witnessed only through widget tests, and other rebuild paths (a preview, an item drag or a minimap change between a drag and a resize) were not each checked.

**Verification.** See Final checks above and the Witnesses of pass 2; every behaviour change was seen failing without its change.

**Residual risks.** Not checked visually in the running app (deferred to Ralph). In a zoomed window with a fractional room the inspector can land up to 0.5 pt outside [380, remembered]. Opening the inspector beside a pinned panel in a narrow window now narrows the panel too (a question for Ralph in `deferred:`). The DS card's demo JSX still uses the old limits (deferred).
