---
title: 'Story 13.9 — Smaller functions in the graph, part 2 — canvas, cards, edges, gaps, minimap [UI]'
type: 'refactor'
created: '2026-11-30'
status: 'done'
baseline_revision: '1f173bb50be93d2065b92059a568ebaa9e39b2b9'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Question for Ralph: RepoGraphActions.run lost its compile-time check that every GraphAction has a case, because
      one exhaustive switch over the sealed type cannot get under cyclomatic 20 without an ignore.
    evidence: |-
      `run` was one exhaustive `switch (action)` over the sealed `GraphAction` (95 lines, cyclomatic 33). 13.9 split it
      into `run`, `_runTreeVerb` and `_runRefOrOperation`, chained with `_ =>` arms and ending in an unreachable
      `StateError`, so a new verb compiles and throws at runtime instead of failing the build. Same root as the 13.8
      toast-text question. Proposal: one exhaustive switch in `run` with
      `// ignore: extra_lints/avoid_high_cyclomatic_complexity` and the reason "exhaustive switch over a sealed type:
      one case per subtype keeps the compile-time check". Alternative: keep the split and add a run test per verb.
    location: >-
      app/lib/src/features/graph/graph_actions.dart (run, _runTreeVerb, _runRefOrOperation)
    severity: medium
    resolved: >-
      2026-11-30 — fixed (Ralph decided the proposal, commit 1aa50371): `run` switches over every GraphAction subtype
      and sends the tree and ref verbs on, with an ignore of the size rules and the reason.
  - summary: >-
      No committed test asserts a gap stub's dashed lead or its "~ elided" label; the gaps test counts only the `//`
      lines.
    evidence: |-
      `graph_gaps_test.dart:246` asserts only `drawLine` count `2 * markers`; `_LoggingCanvas` (:855-880) logs neither
      `drawPath` (the lead) nor `drawParagraph` (the label). 13.9 moved stub painting into `GraphGaps._paintStub`; only
      the uncommitted pixel oracle checked it. Pre-existing gap; this story froze the tests.
    location: >-
      app/test/features/graph/graph_gaps_test.dart:246
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-9-closing-gap-stub-stack-card-behind-card-tests, commit 20b1f26d): a stub test in
      graph_gaps_test.dart asserts the dashed lead's colours and the "~ elided" label's placement.
  - summary: >-
      No committed test asserts RenderGraphStackCard's paint calls (back layers, hatch, badge pill, focus ring).
    evidence: |-
      `graph_stacks_test.dart` asserts `debugSlots` and visibility only; the `paints`/`paintCalls` checks in
      `graph_card_test.dart:912-935` and `:982-995` cover `RenderGraphCard`. 13.9 split the stack card's `paint` into
      `_paintLayers`, `_paintSlot` and `_paintFocusRing`; only the uncommitted pixel oracle checked it. Pre-existing gap.
    location: >-
      app/lib/src/features/graph/graph_stack_card.dart (paint)
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-9-closing-gap-stub-stack-card-behind-card-tests, commit 20b1f26d):
      graph_stacks_test.dart asserts the stack card's paint order, hover colours and focus ring.
  - summary: >-
      No test feeds checkRouteLines an unexplained behind-card hit, so its `behindCard` counter is never seen above 0.
    evidence: |-
      `layout_invariant_test.dart:155`, `:167`, `:184` expect `behindCard == 0`; `:177-186` produces only explained
      hits. Dropping the `hits++` branch in `_RouteCheck.addSegment` keeps every test green. Pre-existing gap.
    location: >-
      app/test/features/graph/layout_invariant_test.dart:190
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-9-closing-gap-stub-stack-card-behind-card-tests, commit 20b1f26d):
      layout_invariant_test.dart feeds an unexplained and an explained behind-card hit.
---

<intent-contract>

## Intent

**Problem:** `cargo make --allow-private test-dart-analyze` (2026-11-30, at `1f173bb5`) reports 253 findings in `app`; 105 of them are size-rule findings (`avoid_long_functions` max 50 lines, `avoid_high_cognitive_complexity` max 15, `avoid_high_cyclomatic_complexity` max 20) on 53 functions in 27 `app/lib/src/features/graph/` files that Story 13.8 did not name. Among them `RenderGraphCard._layoutLines` (173 lines, cyclomatic 66), `checkRouteLines` (cognitive 81), `_Canvas.build` (189 lines) and `RecordedGraphLayout.fromSpec` (164 lines).

**Approach:** Shrink every one of the 53 functions under all three limits, as the epic's house rule says: in a widget extract private widgets, not methods; elsewhere (render objects, painters, view models, controllers, pure functions, constructors) extract private functions or methods named for what they do. Nothing a user sees, nothing a test asserts, and no layout or paint output changes.

## Boundaries & Constraints

**Always:**
- No change of behaviour: same pixels, layout output (recorded layouts and layout tests unchanged), paint order and `drawPath`/`drawRect` sequence, hit-testing, keys, semantics identifiers and labels, cursors, focus order, keyboard handling (order of key checks and every returned `KeyEventResult`), menu entries and their order, animation durations and curves, async ordering (`await` points, `notifyListeners` calls, serial/stale checks) and the same public API (every public class, constructor, field, typedef, enum and top-level function keeps its signature — among them `graphDropRows`, `graphCardLabel`, `graphRefNameError`, `minimapLabels`, `checkLayoutInvariants`, `checkRouteLines`, `RecordedGraphLayout`'s constructor and `RecordedGraphLayout.fromSpec`, `GraphEdgePainter`'s constructor).
- No change to scroll or paint performance: no new allocation per frame, per paint or per row in a hot loop (paint, `performLayout`, `layoutChildSequence`, `_layoutLines`, the edge painter's `visible`/`_addStroke`, the minimap's `paint`). Extracted helpers take the values they need as parameters or read fields; they do not build closures, records or lists per call where the old inline code did not. A helper that must return several values writes into fields or a reusable buffer the object already owns, or returns a record only where the old code was not per-element.
- Asserts move with their checks: a constructor's `assert`s may move into a private static `bool` function called as `assert(_x(...))`, each condition kept; never deleted.
- Test files stay unchanged and the `app` test count stays at the baseline 2960. Test-file findings under `app/test/features/graph/` belong to Story 13.11 — do not touch them.
- A closure or local function counts toward the function around it (lints README), so an extracted piece is a private widget class, a private top-level function or a private (static) method — never a nested closure. A `builder:` closure body that is too long becomes a private widget the closure returns.
- Extracted widgets are private `StatelessWidget`s (`prefer_single_widget_per_file`); never move a `State`'s controllers, focus nodes, tickers or listeners into a new `State`. A helper returning a widget is a widget (`avoid_returning_widgets`); a non-lifecycle instance method on a `State` trips `avoid_widget_methods` (use the controller or a private static). A controller or view model never holds a widget, a `State` or a `BuildContext`.
- Place new members where `member_ordering` wants them; function types follow project-context.md's typedef convention (a one-site callback keeps Flutter's generic typedef). New `///` doc comments on new private helpers; no story or epic references in written or rewritten lines. `dart format` the touched files.
- The change adds no finding of any rule anywhere in `app` (the gate counts them all).

**Never:** Add an `// ignore:`, `ignore_for_file`, `exclude` or `ignored-names` entry. Touch a file outside the 27 named below, a test, the catalogue, a file Story 13.8 named, or a function without a finding (beyond what an extraction from a reported function needs). Lower a finding by deleting a check, an assert or a branch. Change an l10n string or a `// l10n-ignore` marker's line content.

</intent-contract>

## Code Map

Findings list: `cargo make --allow-private test-dart-analyze` (prints `file:line:col - '<name>' has … - <rule>`, then `dart analyze: N findings.`; filter with `grep lib/src/features/graph/`). Baseline copy: `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/analyze-13-9-base.txt`. Rule definitions: `../lints/README.md` (`switch` adds 1 per `case`; `&&`, `||`, `??`, `?.`, `?:`, `if` elements add 1 each; nesting raises cognitive complexity). Paths are under `app/lib/src/features/graph/`; `L` = line at `1f173bb5`; numbers in parentheses = lines / cognitive / cyclomatic where over. Each file is its own library (no `part` sharing), so each can be done alone. 13.8's done spec (`spec-13-8-smaller-functions-in-the-graph-part-1.md`) shows the shapes that passed review.

**Group A — canvas and view widgets (12 functions).**
- `graph_canvas.dart` (2336 lines): `follow` L524 (79/37/41), `_syncPeek` L889 (–/24/33), `_measureDirection` L1365 (cognitive 16), `build` L1524 (189/59/49).
- `graph_view.dart`: `onKey` L276 (84/47/40, key handler: split per key group into `KeyEventResult?` private methods chained with `??` in the old order, one-line comment that the order is load-bearing — 13.7/13.8 pattern), `build` L458 (65), `build` L570 (76/27/24).
- `graph_peek.dart` `build` L180 (199/41/33); `at_pill.dart` `build` L63 (55); `graph_count.dart` `build` L22 (cognitive 17); `stale_notice.dart` `build` L40 (75); `graph_view_options_button.dart` `build` L227 (80).

**Group B — cards and viewport render objects (10).**
- `render_graph_card.dart`: `paint` L398 (137/67/40), `_layoutLines` L747 (173/82/66), `_layoutPill` L994 (55/20/22). Private methods on the render object; keep paint order and text-layout calls identical.
- `graph_card.dart` `graphCardLabel` L571 (–/20/27, public: semantics label; private part-builders, same string for every input).
- `graph_stack_card.dart`: `performLayout` L481 (132/54/36), `paint` L625 (68).
- `graph_stack_popover.dart`: `build` L197 (85), `build` L348 (52).
- `render_graph_viewport.dart`: `layoutChildSequence` L362 (71/25), `_syncTransition` L543 (83/43/33).

**Group C — edges, gaps, minimap (15).**
- `graph_edge_painter.dart`: constructor `GraphEdgePainter` L29 (56/16: split into private static/instance index builders — bounds, order/blocks, lineage), `paint` L248 (68/29/22), `_addStroke` L348 (cognitive 21), `visible` L725 (cognitive 21).
- `graph_gaps.dart`: `paint` L118 (87/47/22), `place` L416 (cognitive 16), `_stubs` L485 (67/30), `_spot` L586 (60/31), `_segment` L648 (86/40/24).
- `graph_gap_callout.dart` `build` L82 (103); `graph_gap_legend.dart` `build` L249 (75), `build` L345 (65).
- `graph_minimap.dart`: `minimapLabels` L274 (65/26, public), `build` L1091 (53), `paint` L1311 (96/32/29).

**Group D — view model, actions, drag, layouts, sheets (16).**
- `graph_view_model.dart` (ChangeNotifier): `_gapLanding` L590 (–/30/23), `_execute` L705 (51, async — keep every `await`, serial check and `notifyListeners` in order), `_succeeded` L822 (74/33/42), `_land` L1053 (84/34/41).
- `graph_actions.dart` `run` L1060 (95/–/33).
- `graph_drag.dart`: `_onKey` L426 (cognitive 16, key handler pattern above), `graphDropRows` L837 (75/21/28, public).
- `graph_drop_menu.dart` `build` L123 (110); `graph_name_sheet.dart` `build` L87 (65); `graph_ref_name.dart` `graphRefNameError` L17 (cognitive 55, public: same error for every input); `graph_content.dart` `_drain` L95 (cognitive 18); `view_state_cleanup.dart` `_run` L74 (55/18).
- `layout_invariant.dart`: `checkLayoutInvariants` L54 (74/36/25), `checkRouteLines` L184 (122/81/42) — public test oracles; same violations list for every input.
- `recorded_graph_layout.dart`: constructor L22 (92/19/25 — the length `assert`s go into private static `bool` checks; keep the field initialisers), `fromSpec` L123 (164/46/41 — private parse steps per section of the spec JSON, same output).

**Behaviour oracles.**
- Tests: `app/test/features/graph/` (graph canvas/view/viewport, render card, stack card/popover, edge painter, gaps, minimap, drag, view model, actions, recorded layouts, layout invariants, …) — run the whole app suite.
- Pixel oracle (scratchpad, not committed): `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s137/zz_identity_oracle_test.dart` renders every catalogue use case in paper, night and all-flags and compares with `s137/goldens/` (471 images; green at 13.8's end). To run: copy it to `app/test/widgetbook/`, run `cargo make --allow-private test-flutter test/widgetbook/zz_identity_oracle_test.dart` from the repo root, then delete the copy (never commit it; never pass `--update-goldens`).
- Catalogue (`app/widgetbook/folders/graph.dart`): folder Graph → Viewport (Recording, Scale), View model (Operation), Minimap (Recording, Long history), Floating shell (Controls), Peek (Open), @ pill, Drop menu (Open), Ref sheets (Name, replaced; Name, rule error), Stale notice (Variants), Card (States).

## Tasks & Acceptance

**Execution:**
- Group A files -- shrink the 12 functions (private widgets for builds; private methods on `_CanvasController` for `follow`, `_syncPeek`, `_measureDirection`; `??`-chained key groups for `_GraphViewController.onKey`) -- 23 findings.
- Group B files -- shrink the 10 functions (private render-object methods; private label-part functions; private widgets for the popover builds) -- 22 findings.
- Group C files -- shrink the 15 functions (private painter/index methods; private widgets for the callout and legend builds) -- 27 findings.
- Group D files -- shrink the 16 functions (private view-model methods; private functions for the pure checks and parsers; private widgets for the sheet/menu builds) -- 33 findings.
- `dart format` the touched files.

**Acceptance Criteria:**
- Given `app` after the change, when `cargo make --allow-private test-dart-analyze` runs, then no file under `app/lib/src/features/graph/` has a finding and the total is `dart analyze: 148 findings.` (253 − 105), with no finding of any rule that was not present at `1f173bb5`.
- Given the app, when `cargo make --allow-private test-flutter` runs, then all tests pass and the count is 2960.
- Given the pixel oracle, when it runs against the changed tree, then all 471 cases match the baseline images.
- Given the running catalogue, when Marionette opens the graph viewport, minimap, peek, @ pill, drop menu, ref sheets, stale notice and cards, then the graph scrolls, zooms, selects, drags and shows its stacks, gaps and minimap as before.
- Given the diff, when read, then it touches only the 27 named files (plus the spec, sprint status and deferred-work ledger), adds no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names`, and every public signature is unchanged.
- Given `dart format --set-exit-if-changed app/lib/src/features/graph`, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 29 findings — high 0, medium 3, low 18, false 8, maybe-false 0
- findings:
  - `[medium]` `[defer]` (blind) `RepoGraphActions.run` lost the exhaustive switch over the sealed `GraphAction`; a new verb compiles and throws `StateError` — real. An exhaustive dispatch over the subtypes cannot get under cyclomatic 20 (each `case` and pattern `||` adds 1), so the fix needs an ignore outside the accepted reasons, which the epic routes to Ralph with a proposal (13.8 precedent); frontmatter `deferred`, mirrored in `deferred-work.md`.
  - `[low]` `[patch]` (blind) `_syncPeekTimer` uses `key!` where flow analysis used to promote it — the helper now gets the promoted key, no `!`.
  - `[low]` `[patch]` (blind) a reflowed comment in `_CanvasViewport.build` keeps "(Stories 10.17, 10.19)" — reference deleted, comment kept.
  - `[false]` `[reject]` (blind) `_CardLine` reads `card._detailed` / `card._moreTagItem` and is a new object per `_layoutLines` — same library, so private access is legal and the render object owns it; the old code built four closures and a `plusTags` map per call, so the allocation does not grow.
  - `[low]` `[patch]` (blind) `graph_stack_card.dart` `performLayout` builds a `_StackLine` record and `_shownDates` returns a record per layout, which the old code did not — values now passed as parameters / results without a record.
  - `[low]` `[reject]` (blind) two merged length asserts in `RecordedGraphLayout` report only `_nodeLengthsMatch(this)` — every condition is kept; the recordings are fixed test data, so a failure is rare and the full checks are one jump away; per-array messages would re-add asserts or parameters.
  - `[low]` `[reject]` (blind) private generic `_PerNodeOf<T>` repeats the `(int node, String key)` shape of `RecordedContentOf` / `RecordedRefsOf` — the two public typedefs differ in return type; sharing a generic would change their public declarations; no caller diverges.
  - `[low]` `[reject]` (blind) `_PeekChangeId` and `_StackRowId` are near-identical widgets — the duplication predates the change (two inline span builders in two libraries); merging needs a shared non-private widget.
  - `[low]` `[reject]` (blind) `GraphGaps._leadPaint` / `_faded` repeat `GraphEdgePainter._strokePaint` and take a positional bool — that helper is private to another library; the old gaps code built the same `Paint`s inline; one bool cannot be swapped.
  - `[low]` `[patch]` (blind) swappable positional parameters on new helpers (`_freeLabels` / `_compactLabels` `nowMs, nowYear`, `_dayLabel` `day, nowMs`, `_paintGap` with 8) — made named and required.
  - `[false]` `[reject]` (blind) `_CanvasViewport._paintOf` is a static taking the widget — no named harm; it reads the same immutable fields `build` passes (13.8 precedent).
  - `[false]` `[reject]` (blind) `_CanvasViewportLayer` re-reads `GraphTheme.of` / `ZsColors.of` — no override sits between the two reads (oracle identical); no named harm (13.7/13.8 precedent).
  - `[low]` `[reject]` (blind) `graph_drag.dart` `_onKey` packs the key-up gate into one `??`/`&&` expression — same checks in the same order; an early `if` return adds cognitive complexity to a function that was at 16 and is now just under the limit; readability only.
  - `[low]` `[patch]` (blind) `_PeekFooter` doc says "The hint's row" but it also holds the action buttons — doc now says both.
  - `[low]` `[patch]` (blind) `_Arc._hi` has no doc; the `_lo` doc covers both — each field has its own doc, naming them scratch state of `visible`.
  - `[false]` `[reject]` (blind) the diff carries no record of verification — recorded under Auto Run Result at Finalize; spec edit.
  - `[medium]` `[defer]` (edge) same root as the first row — same route.
  - `[low]` `[patch]` (edge) same as the stack-card record row — same patch.
  - `[low]` `[defer]` (verification-gap) gap stub's lead and "~ elided" label have no paint assertion — pre-verified; pre-existing gap, test files frozen in this story; frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (verification-gap) `RenderGraphStackCard.paint` checked only by the uncommitted oracle — pre-verified; pre-existing gap; frontmatter `deferred`, mirrored.
  - `[low]` `[defer]` (verification-gap) `checkRouteLines`' `behindCard` counter never seen above 0 — pre-verified; pre-existing gap; frontmatter `deferred`, mirrored.
  - `[medium]` `[defer]` (verification-gap, other) same root as the first row — same route.
  - `[false]` `[reject]` (intent) run-level items (verification notes, ledger mirror) not visible in the diff — written at Finalize.
  - `[low]` `[reject]` (intent) `RecordedGraphLayout`'s constructor now uses private initializing formals (`required this._keys`) — callers pass the same names and types (2960 tests compile and pass); every field still gets its argument; restoring the initializer list puts the constructor back over the line limit.
  - `[low]` `[patch]` (intent) same as the `key!` row — same patch.
  - `[false]` `[reject]` (intent) widget extractions add element levels and re-read inherited data — not observable (471-case oracle identical, 2960 tests pass, keys unchanged).
  - `[false]` `[reject]` (intent) `_CardLine` per layout — same refutation as the blind row.
  - `[low]` `[patch]` (intent) same as the story-reference row — same patch.
  - `[false]` `[reject]` (intent) no test exercises the extracted units or performance — the story freezes test files and the test count; the oracle, the suite and Marionette ran.

## Design Notes

**Size of the work.** 53 functions in ~17,800 lines. The files are independent libraries, so the implementer splits the work by the four groups and hands each group to its own sub-implementer (each reads this spec), then runs the verification once on the whole tree. Two sub-implementers never edit the same file, and none runs `flutter test` in the shared tree while another edits (13.8 saw a spurious failure from overlapping runs) — they check with `dart analyze` on their files; the parent runs the suite once all are done.

**Render objects and painters.** Extract private methods that take the canvas, offset and loop indices as parameters; keep the outer loop in place when moving its body would allocate per iteration. Example shape:

```dart
@override
void paint(PaintingContext context, Offset offset) {
  final Canvas canvas = context.canvas;
  _paintChrome(canvas, offset);
  _paintLines(canvas, offset);
  if (_pill != null) _paintPill(canvas, offset);
}
```

**Key handlers.** As in Story 13.7's `zs_menu_panel.dart` `_handleKey`: each private method returns `KeyEventResult?` (null = not mine), chained with `??` in the original order, with a one-line comment that the order matters.

## Verification

**Commands** (from the repo root; the story loop's gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-dart-analyze` -- expected: `dart analyze: 148 findings.`, none under `app/lib/src/features/graph/`.
- `cargo make --allow-private test-flutter` -- expected: 2960 passed.
- Pixel oracle (Code Map) -- expected: 471 passed.
- `dart format --set-exit-if-changed app/lib/src/features/graph` -- expected: 0 changed.

**Manual checks:**
- Marionette in the running catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, connect, then `zanshinCatalogue.open` with the `path=` of the catalogue use cases in the Code Map, in paper and night): scroll, zoom, tap to select, drag a card, open a stack, see the gaps and the minimap, as before. Marionette cannot hover; record what was checked.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch round).

**Summary.** The 27 named files in `app/lib/src/features/graph/` went from 105 size-rule findings on 53 functions to none; the app's total went from 253 to 148 findings, with no new finding of any rule (the 148 are a subset of the baseline list, line numbers aside). Long builds became private `StatelessWidget`s; no new `State`. Render objects, painters, the view model, controllers and pure functions got private methods and functions: `RenderGraphCard.paint` stage methods in the old order and a private `_CardLine` helper for `_layoutLines`, the stack card's detailed/compact layout parts, the viewport's sequence and transition steps, the edge painter's index builders (`_indexBounds`, `_indexOrder`, `_markLineage`) and scratch fields on `_Arc` so `visible` allocates nothing per segment, per-step gap painting, the minimap's label and paint helpers, the view model's landing and success steps (every `await` and `notifyListeners` in the old order), key handlers chained with `??` in the old order (`_GraphViewController.onKey`, the drag `_onKey`), and private parse steps for `RecordedGraphLayout.fromSpec`. `RecordedGraphLayout`'s length asserts moved into `_nodeLengthsMatch` / `_edgeLengthsMatch`, every condition kept. No `// ignore`, `ignore_for_file`, `exclude` or `ignored-names` was added; public signatures, keys, semantics identifiers and test files are unchanged.

**Files changed** (under `app/lib/src/features/graph/`).
- Group A: `graph_canvas.dart` (`_CanvasController` follow/peek steps, `_Canvas` split into `_CanvasViewportLayer`, `_CanvasViewport`, `_GapTargets`, `_PeekTipStack`), `graph_view.dart` (key groups, private widgets), `graph_peek.dart`, `at_pill.dart`, `graph_count.dart`, `stale_notice.dart`, `graph_view_options_button.dart` (private widgets).
- Group B: `render_graph_card.dart`, `graph_card.dart` (`graphCardLabel` part-builders), `graph_stack_card.dart`, `graph_stack_popover.dart`, `render_graph_viewport.dart`.
- Group C: `graph_edge_painter.dart`, `graph_gaps.dart`, `graph_gap_callout.dart`, `graph_gap_legend.dart`, `graph_minimap.dart`.
- Group D: `graph_view_model.dart`, `graph_actions.dart` (`run` split into three chained switches), `graph_drag.dart`, `graph_drop_menu.dart`, `graph_name_sheet.dart`, `graph_ref_name.dart`, `graph_content.dart`, `view_state_cleanup.dart`, `layout_invariant.dart`, `recorded_graph_layout.dart`.
- `_bmad-output/implementation-artifacts/{deferred-work.md,sprint-status.yaml}`: the four deferred items, and 13.9 set to done.

**Review breakdown.** 29 findings: 3 medium, 18 low, 8 false.
- Patched (low, 6 entries): the new `key!` in `_syncPeekTimer` (the helper now takes the promoted key), a story reference left in a rewritten comment, the two records the stack card's layout built per run (values now passed as named parameters; the chosen dates text goes into a scratch field), swappable positional parameters on `_freeLabels` / `_compactLabels` / `_dayLabel` / `_paintGap` (now named), the `_PeekFooter` doc, and separate scratch-state docs on `_Arc._lo` / `_hi`.
- Deferred (frontmatter `deferred`, mirrored in `deferred-work.md`): the lost compile-time exhaustiveness of `RepoGraphActions.run` (medium, question for Ralph, same root as 13.8's toast question; 3 rows), and three pre-existing test gaps the frozen tests leave open: gap-stub paint, stack-card paint calls, `checkRouteLines`' unexplained-hit counter (low).
- Rejected (reasons in the triage log): low — merged assert diagnostics, `_PerNodeOf<T>`, duplicated change-id widgets and stroke-paint helpers (pre-existing duplication), the drag `_onKey` expression, `RecordedGraphLayout`'s private initializing formals (same caller names and types; restoring the initializer list puts the constructor back over the line limit); false — `_CardLine` access and allocation (2 rows), `_paintOf`, repeated inherited reads, element levels, unrecorded verification (2 rows), untested extracted units.
- Patched counts by verdict: high 0, medium 0, low 6 entries. Follow-up review recommendation: false (no high and no medium entry patched).

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-dart-analyze`: `dart analyze: 148 findings.` (253 at baseline), none under `app/lib/src/features/graph/`, no finding outside the baseline list — before and after the patch round.
- `cargo make --allow-private test-flutter`: 2960 passed (baseline 2960), before and after the patch round.
- Pixel oracle (Code Map): 471 of 471 catalogue renders match, after the change and after the patch round; the copy was removed again.
- `dart format --set-exit-if-changed app/lib/src/features/graph`: 0 changed.
- The diff adds no `// ignore` or `ignore_for_file`; no file under `app/test` changed.
- Marionette in the running catalogue (by the implementer, before the patch round, paper and night): Graph → Viewport, Recording and View model — scroll, select (focus ring drawn), expanding a stack (members glide out), the @ pill, a gap marker and the day bands; Minimap → Long history — labels and marks; Peek → Open — renders with `peek-description` and `peek-distance`. Not checked by hand: dragging a card (the swipe panned the view), zoom, the drop menu, ref sheets, stale notice and card states (covered by the oracle and the suite); hover (Marionette cannot hover).

**Residual risks.**
- Until Ralph answers the deferred question, a new `GraphAction` compiles and `run` throws `StateError` at runtime.
- `RecordedGraphLayout`'s constructor relies on private named parameters (`required this._keys`), a newer Dart feature the package's dev SDK accepts.
- Drag and zoom were not exercised by hand; they rest on the widget tests. The Marionette pass ran before the patch round, which the suite and the oracle cover.
