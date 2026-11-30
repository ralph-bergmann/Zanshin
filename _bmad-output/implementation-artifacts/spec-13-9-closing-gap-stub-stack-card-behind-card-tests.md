---
title: 'Story 13.9 closing run — tests for the gap stub, the stack card paint and an unexplained behind-card hit'
type: 'chore'
created: '2026-11-30'
status: 'done'
baseline_revision: 'c83a646a334a3b05e1b23028904aad400499d872'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Three test gaps Story 13.9's run deferred, each verified against the current code: (1) no test asserts a gap stub's dashed lead or its "~ elided" label — `graph_gaps_test.dart:262` counts only `drawLine`, and `_LoggingCanvas` (:853-872) logs neither `drawPath` nor `drawParagraph`; (2) no test asserts `RenderGraphStackCard.paint` (back layers, hatch, badge pill, focus ring) — `graph_stacks_test.dart` checks `debugSlots` only; (3) no test gives `checkRouteLines` an unexplained behind-card hit, so `_RouteCheck.addSegment`'s `hits++` branch can be dropped with every test green.

**Approach:** Test-only. (1) Extend `_LoggingCanvas` to record each `drawPath`'s colour and blur and each `drawParagraph`'s box, and add a painting test on a stubbed layout covering plain, hover, lineage and dimmed and both label sides. (2) Add a stack-card paint test through a test-local leaf widget that builds `RenderGraphStackCard` with given `GraphStackData`. (3) Add a one-line `checkRouteLines` case with a card under the segment, explained and unexplained.

## Boundaries & Constraints

**Always:**
- Expected values come from the code's own sources: `GraphTheme.night` tones, `ZsMetrics.standard` tokens, `GraphGap.labelBox`/`y`, `RenderGraphStackCard.cardRect`/`debugSlots`.
- `_withMissing` keeps the base's `workingCopyIndex` (no caller passes one today, so no existing test changes meaning).
- Every `GraphCardController` the tests create is disposed (`addTearDown`); the focus highlight strategy is reset in a tear-down.
- New test code passes `cargo make --allow-private test-dart-analyze` with no finding in a touched file (size rules: top-level helpers ≤ 50 lines; `main` is exempt); `dart format` the touched files.

**Never:** Change `app/lib/` (the items are test gaps). Change an existing test's assertions. Add an `// ignore`, `ignore_for_file` or `exclude`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Stub, plain | 3 Missing edges on node 0 (`@`), `GraphEdgeHighlight(lineage: false)` | 3 lead paths in `theme.edge`, none blurred; 2 paragraphs: the right label's left = its `labelBox.left`, the left label's right = its `labelBox.right`, both centred on the stub's `y` | — |
| Stub, hover | same, `hovered:` one stub | that stub's lead in `theme.edgeHover`, the others `theme.edge` | — |
| Stub, lineage | default highlight (`lineage: true`) | per stub a blurred `theme.lineageGlow` path, then a `theme.lineage` path | — |
| Stub, dimmed | `focus` 0 on node 0, `dim: 1` | leads at `theme.edge.a * .28` | — |
| Stack card, immutable | `GraphStackData(immutable: true)` | rrect/line order: layer-14 border, fill, hatch, layer-7 border, fill, hatch, card fill, hatch, card border, badge pill fill (`badgeFill`), pill stroke (border) | — |
| Stack card, mutable | `immutable: false` | same order with no hatch lines | — |
| Stack card, focus | `focused` = its key | ring `cardRRect.inflate(focusOffsetCard + focusW / 2)` in `focusRing` under traditional highlighting; absent under touch | — |
| Behind card | one vertical segment over a third node's card | unexplained: `behindCard 1`, `passes false` (gate); explained: `behindCardExplained 1`, `behindCard 0` | — |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_gaps.dart:148-239` -- `_paintGap` derives lineage/hover/dimmed per stub; `_paintStub` draws the dashed lead (`drawPath`, glow + line under lineage, else one stroke in `edge`/`edgeHover`), faded by `_faded`, then the label through `TextPainter.paint` (→ `drawParagraph`) at `box.left` (right side) or `box.right - width` (left side), vertically centred on `gap.y`. Read-only.
- `app/test/features/graph/graph_gaps_test.dart:187-243` -- `stubs` group: `handLayout([('a',1,0),('b',0,0)])` + `_withMissing(base, [3, 0])` gives three stubs (centre label null, +0.28 W right, −0.28 W left).
- `app/test/features/graph/graph_gaps_test.dart:245-314` -- `painting` group; the `states` test shows the highlight/hovered/focus setup. Add the stub test here.
- `app/test/features/graph/graph_gaps_test.dart:835-872` -- `_withMissing` (add `workingCopyIndex`) and `_LoggingCanvas` (record paths and paragraphs; keep `'line'` log and line colours as they are).
- `app/lib/src/features/graph/graph_stack_card.dart:503-536, 757-805, 852-857` -- `paint`, `_paintLayers` (`(14,-6)`, `(7,-3)`: border rrect `_layer(dy, spread)`, fill `_layer(dy, spread - 1)`, hatch on the fill when immutable), `_paintSlot` (badge pill radius 9, fill `_badgeFill`, stroke `pill.deflate(.5)` in border), `_paintFocusRing`, `_layer`. Hatch = `paintGraphHatch` (`hatch_swatch.dart:11`, `drawLine`s in `theme.hatch`). Read-only.
- `app/test/features/graph/graph_stacks_test.dart:47-338` -- `the stack card (item 1)` group; add the paint test here and a test-local `LeafRenderObjectWidget` at the bottom (the file has no widget yet).
- `app/test/features/graph/graph_card_test.dart:159-181` -- `paintCalls`/`rrects`/`lineColors` pattern (`paints..everything`) to mirror locally.
- `app/lib/src/features/graph/layout_invariant.dart:337-360, 397-430` -- `_RouteCheck.addSegment`, `_behind`, `_behindColumn`: a segment counts when it meets the interior (0.5 px inset) of a card that is not its edge's endpoint. Read-only.
- `app/test/features/graph/layout_invariant_test.dart:190-227` -- `twoLines` and its tests; add the behind-card case after them.

## Tasks & Acceptance

**Execution:**
- `app/test/features/graph/graph_gaps_test.dart` -- `_withMissing` copies `workingCopyIndex`; `_LoggingCanvas` records paths (colour, blurred) and paragraphs (offset & size); new `painting` test for the four stub states and both label sides -- item 1.
- `app/test/features/graph/graph_stacks_test.dart` -- local paint-call helper, test-local leaf widget, new test for immutable, mutable and focus-ring paint -- item 2.
- `app/test/features/graph/layout_invariant_test.dart` -- new test: one segment over a card, unexplained and explained -- item 3.

**Acceptance Criteria:**
- Given the current tree, when `cargo make --allow-private test-flutter test/features/graph/` runs, then every test passes and the count is the baseline plus 3.
- Given the new tests, when `addSegment`'s `hits++`, `_paintStub`'s lead or label, or `_paintLayers`/`_paintSlot`/`_paintFocusRing` is removed, then a new test fails.
- Given `cargo make --allow-private test-dart-analyze` and `dart format --set-exit-if-changed app`, then no finding lands in a touched file and nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 23 findings — high 0, medium 0, low 20, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) the explained behind-card case does not assert `passes` and the name reads as if it passes — added `explained.passes == false` (an explained hit fails the gate too, `layout_invariant.dart:102`) and reworded the name.
  - `[low]` `[reject]` (blind) the 0.5 px inset and the endpoint exclusion of `_behindColumn` have no case — beyond item 3 (one unexplained hit); two more fixtures for no named defect.
  - `[low]` `[patch]` (blind) the stub test paints at `Offset.zero`, so a lost `origin` addition goes unseen — paints at a non-zero origin, expected boxes shifted.
  - `[low]` `[reject]` (blind) the label's colour (`gapText`/`gapTextHover`, faded) is not checked — `Paragraph` exposes no text style; checking it needs a golden or a hook in `lib/`. The item asked for the label offsets.
  - `[low]` `[patch]` (blind) hover through `focus`, through `hoveredNode` and the `g != hovered` dim exemption are untested — added focus-hover and hovered-under-dim checks (`hoveredNode` shares the `focus == null` arm with the plain case).
  - `[false]` `[reject]` (blind) `maxIntrinsicWidth` may differ from `painter.width` — `TextPainter`'s width is the paragraph's `maxIntrinsicWidth` at infinite max width (confirmed by the edge layer in the Flutter source); the test passes at 1e-6.
  - `[low]` `[patch]` (blind) the stack card's hover tones are untested — `expected` takes fill and border; a hovered check expects `cardFillHover`/`cardBorderHover`.
  - `[low]` `[reject]` (blind) `_stackPaint` records no paint style, stroke width or clip, and collapses back-to-back hatch runs — fill and stroke differ by geometry and order in the expected list; adding style/clip tracking grows every expected entry for no named defect.
  - `[low]` `[reject]` (blind) the test does not show `markNeedsPaint` is scheduled on focus or highlight-mode change — repaint scheduling is outside item 2 (the paint calls).
  - `[low]` `[reject]` (blind) the `!_inactive` rule of the focus ring is untested — item 2 names only the traditional-highlighting rule; covering it adds a parameter to the test leaf.
  - `[low]` `[patch]` (blind) `immutable` holds the mutable card after the second pump; `9` and the layer table copy private constants — renamed the variable after its role and named the source constants in a comment (they are private, so they stay literals).
  - `[low]` `[reject]` (edge) a hatch painted twice in a row collapses into one entry — same as the style/clip row above.
  - `[low]` `[reject]` (edge) draw calls other than `drawRRect`/`drawLine` are ignored — the card also paints paragraphs and pictures; an allowlist for every other draw method adds machinery for no named defect.
  - `[low]` `[patch]` (edge) hover and inactive-ring states of the stack card — hover patched with the blind row; inactive rejected as above.
  - `[low]` `[patch]` (edge) the stub focus/hoveredNode hover branches and the dim exemption — same root cause and fix as the blind row.
  - `[low]` `[reject]` (edge) the label colour is not recorded — same as the blind row.
  - `[low]` `[patch]` (edge) the explained case's `passes` and the `gate: false` path — `passes` patched with the blind row; `gate: false` is already pinned by the synthetic free layout test (`checkRoutes(gate: false)` passes with explained hits, `layout_invariant_test.dart:160-170`).
  - `[false]` `[reject]` (intent) the spec's commits, `## Auto Run Result` and verification notes are missing from the diff — written at Finalize, below.
  - `[low]` `[patch]` (intent) the lead's dashing is never checked, so a solid lead passes — `_LoggingCanvas.paths` records each path's contour count; every lead must have the `_stubGlyph - 4` span's dash count. Stroke width stays unchecked.
  - `[false]` `[reject]` (intent) `_withMissing` copying `workingCopyIndex` changes other tests' input — no other caller passes a `workingCopy` (all `handLayout` bases without one), so their layouts are identical.
  - `[low]` `[reject]` (intent) `_StackLeaf` bypasses `GraphStackCard`'s wiring of theme, badge fill and metrics — item 2 asks for the render object's paint calls; the widget's wiring is three constructor arguments read from `ZsColors`/`GraphTheme`/`ZsMetrics.of`, and the stack tests above pump the real widget.
  - `[low]` `[patch]` (intent) the pill radius literal `9` copies a private constant — same root cause and fix as the blind constants row.
  - `[low]` `[patch]` (intent) the explained variant does not check `passes` — same root cause and fix as the first blind row.

## Verification

**Commands** (story-loop gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-flutter test/features/graph/` -- expected: all pass, baseline + 3.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding in a touched file.
- `dart format --set-exit-if-changed app` -- expected: no change.

## Auto Run Result

Status: done (2026-11-30, one review pass, six patch entries).

**Items.**
1. Fixed (20b1f26db7042cb2a7072d07cda432c1951c2f00). Verified real: `_LoggingCanvas.drawPath` passed straight through and `drawParagraph` was not overridden, so no test saw the stub's lead or label. The canvas now records each path's colour, blur and dash count and each paragraph's box; a new `painting` test checks the dashed lead plain, hovered, in the lineage, dimmed and hovered through the focus set (the hovered stub exempt from dimming), and the "~ elided" label right or left of the glyph, centred on the stub, at a non-zero origin.
2. Fixed (20b1f26db7042cb2a7072d07cda432c1951c2f00). Verified real: `graph_stacks_test.dart` checked `debugSlots` only. A test-local leaf builds `RenderGraphStackCard` from given `GraphStackData`; the new test checks the exact rrect/hatch order (two back layers, the hatch on each fill and on the card when immutable, the card border, the badge pill fill and stroke), the hover tones, and the focus ring under traditional highlighting but not under touch.
3. Fixed (20b1f26db7042cb2a7072d07cda432c1951c2f00). Verified real: no test reached `_RouteCheck.addSegment`'s `hits++`. A one-segment `checkRouteLines` case over a third card gives `(behindCard, behindCardExplained, passes) == (1, 0, false)` unexplained and `(0, 1, false)` explained, with `gate: true`.

**Summary.** Test-only change in three app test files; `app/lib/` is untouched. `_withMissing` now keeps the base layout's `workingCopyIndex` (no other caller passes one, so no existing test changes meaning).

**Files changed.**
- `app/test/features/graph/graph_gaps_test.dart` — `_LoggingCanvas` records paths and paragraphs; `_withMissing` keeps `workingCopyIndex`; the stub painting test.
- `app/test/features/graph/graph_stacks_test.dart` — `_stackPaint` helper, `_StackLeaf` test widget, the stack card paint test.
- `app/test/features/graph/layout_invariant_test.dart` — the behind-card case after the `twoLines` tests.

**Review breakdown.** 23 findings: 20 low, 3 false. Patched: 6 entries, all low (the explained case asserts `passes` and its name says so; a non-zero paint origin; focus-hover and hovered-under-dim stub checks; the stack hover tones; one `render` variable plus comments naming the private constants; the lead's dash count). Deferred: none, so `deferred-work.md` gets no new entry. Rejected with reasons in the triage log: 9 low (inset and endpoint cases, label colour ×2, paint style and clip tracking ×2, `markNeedsPaint`, the inactive ring, an allowlist of draw calls, `_StackLeaf` wiring) and 3 false. Patched counts by verdict: high 0, medium 0, low 6. Follow-up review recommendation: false.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-flutter test/features/graph/`: 1355 passed after the patches (baseline 1352 + 3, measured with the three files stashed).
- `dart format --set-exit-if-changed app`: 0 changed.
- `cargo make --allow-private test-dart-analyze`: 148 findings, the same total as at the baseline; the new code adds none. The only findings in a touched file are the three size-rule warnings on the untouched `_violations` helper in `graph_gaps_test.dart` (`avoid_long_functions`, `avoid_high_cognitive_complexity`, `avoid_high_cyclomatic_complexity`), which Story 13.11 owns (size rules in the app's tests).
- Mutation check not run: the claim that removing `hits++`, the stub lead or label, or a stack-card paint helper fails a new test rests on the exact expected lists and counts.

**Residual risks.** The stub label's colour, the stack card's paint styles and stroke widths, and its inactive focus-ring rule stay unasserted (rejected in the triage log as beyond the items).
