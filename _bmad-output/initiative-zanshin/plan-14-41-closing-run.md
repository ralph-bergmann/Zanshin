---
title: 'Story 14.41 closing run: ensureVisible and showOnScreen reach a text slot''s sideways scroll'
type: bugfix
ticket: ''
created: '2026-12-05'
status: built
baseline_revision: '1b127a2e1c6d15d763b693fd6f44e4568fac7f8b'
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
deferred:
  - summary: >-
      VoiceOver cannot reach a control or text scrolled fully out of the diff body sideways (unified, sides apart), so it never sends showOnScreen for it.
    evidence: |-
      A test that sent SemanticsAction.showOnScreen to the unified gap row's Show past the body's edge (300 wide) found its semantics node STALE and invisible: the slot's ClipRect drops it, and so does the vertical scroll view's semantics clip, which is only as wide as the body since the sideways scroll views lie over the lines. Before Story 14.41, unified kept such nodes within the horizontal scroll view's cache extent. A node partly inside the slot exists, and its showOnScreen now reveals it (RenderObject.showOnScreen through the slot). Ralph must decide whether controls scrolled out sideways must stay in the semantics tree (as hidden nodes); that needs a semantics clip of its own on the vertical scroll and on the slot.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_TextSlot's ClipRect); app/lib/src/features/graph/inspector_diff_view.dart (_DiffVerticalScroll)
    severity: medium
    resolved: >-
      2026-12-05 — handed on: Story 14.42 (Decided, Ralph: a regression; nodes scrolled out sideways stay reachable).
  - summary: >-
      With the sides together, ensureVisible and showOnScreen on a short line's text scrolled past leave its start left of its slot.
    evidence: |-
      The horizontal scroll view around the lines reveals the text's place in the whole row, not in its slot, so the offset is off by the slot's left inset (236 instead of 0 in the test fixture, the same before this run). Pinned unchanged by the guard in "unified and with the sides apart, ensureVisible and showOnScreen scroll a text into its slot"; the item asked to keep that layout as before.
    location: >-
      app/lib/src/features/graph/inspector_diff_view.dart (_DiffScrollContent, the SingleChildScrollView with DiffPinned)
    severity: low
    resolved: >-
      2026-12-05 — handed on: Story 14.43 scope 3.
---

<intent-contract>

## Intent

**Problem:** Story 14.41's run deferred one item. Unified, and side by side with the sides apart, the sideways scroll views lie over the lines (`DiffSideScrolls`) instead of around them, so neither `Scrollable.ensureVisible` nor `RenderObject.showOnScreen` finds a horizontal scroll for a control or text in a line's text slot. On the baseline of Story 14.41 (commit fcfb0b50), `tester.ensureVisible` scrolled a unified gap row's Show pill into view (the Story 10.33 test in `app/test/features/undo_timeline/operation_changes_model_test.dart`); Story 14.41 is a refactoring and must not change that.

**Approach:** The text slot's render object (`_RenderDiffSideTextViewport` in `app/lib/src/features/graph/diff_side_text_viewport.dart`) is a viewport in Flutter's sense (bigger on the inside), so it implements `RenderAbstractViewport`. `ScrollPosition.ensureVisible` asks the nearest viewport of its target for the offset to reveal; `getOffsetToReveal` on the slot first scrolls the side's controller just far enough that the target lies inside the slot (the same rule as `_SlotReveal` in `inspector_diff_hunk.dart`), then answers with its parent viewport's answer for the same arguments. `showOnScreen` does the same reveal, then passes on to the parent. Only where the scroll views lie over the lines (the slot has `widths`) does the slot move its controller; with the sides together it only passes on, so that layout behaves as before. Then the Story 10.33 test goes back to `tester.ensureVisible(gapShow)`, as on the baseline.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes. Also never: work beyond this one item, change the sides-together behaviour, put a scroll view inside a slot (it would take every wheel and pan), or change Story 14.41's code beyond what the item needs.

</intent-contract>

## Implementation Notes

Oneshot. Item 1 is real: both witnesses ran red on the current code (see Witnesses).

- `diff_side_text_viewport.dart`: `_RenderDiffSideTextViewport implements RenderAbstractViewport` (Flutter's interface for render objects "bigger on the inside"). `getOffsetToReveal` reveals the target sideways (`_reveal`) and returns `RenderAbstractViewport.of(parent)`'s answer for the same arguments; `showOnScreen` reveals the descendant, then calls `super`. `_reveal` uses the rule of `_SlotReveal` (just far enough; a target wider than the slot shows from its left edge) and acts only with `widths` (unified, sides apart).
- Sides together: the slot passes on to the same viewport `RenderAbstractViewport.maybeOf` found before, with the same arguments, so nothing changes there. An observation, not in scope: with the sides together, `ensureVisible` on a short line's text did not bring it inside its slot (a probe of the new test with the sides together failed); the outer horizontal scroll view computes the offset from the text's place in the whole row, so it is off by the slot's left inset. The item asks to keep that layout as before.
- `_SlotReveal` stays: a focus change without traversal (as `requestFocus`) does not call `ensureVisible`. Its rule now repeats in `_reveal`; consolidating it would change Story 14.41's code beyond the item. Review: its comment said traversal finds no horizontal scroll, which is no longer true; rewritten, and both places point at each other.
- The Story 10.33 test is back to the baseline text (its blob equals the one at commit fcfb0b50).
- Review: VoiceOver's own path (`SemanticsAction.showOnScreen`) was tried on the gap row's Show past the body's edge. Its semantics node is dropped (STALE, invisible) by the slot's clip and by the vertical scroll view's semantics clip, so VoiceOver never reaches it. Deferred (frontmatter `deferred`); the render object's `showOnScreen`, which a node partly in view calls, is fixed and tested.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 22 findings — high 0, medium 1, low 15, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) only `_reveal`'s left branch is tested; the wider-than-slot branch, the right overflow and the clamp are not — added a case: at offset 0, revealing the long line keeps the offset at 0 (red with `min` dropped: `Expected: <0> Actual: <1334.0>`); the right overflow is the restored Story 10.33 test (Show past the right edge); the clamp is not worth a case.
  - `[low]` `[patch]` (blind) with the sides apart only the right side's text is revealed — the test now reveals the left side's 'short', then the right side's, and checks the other side's offset stays.
  - `[low]` `[patch]` (blind) the test checks less than the plan (no `side.offset == 0`) — added `expect(side.offset, 0)`.
  - `[low]` `[patch]` (blind) no guard for the sides together — added: with the sides together both reveals leave the offset at 236, the value the code before this run gives (checked on it); dropping the `_widths == null` check turns it red (`Expected: <236> Actual: <1521.0>`).
  - `[low]` `[defer]` (blind) the sides-together offset off by the slot's inset is observed but not recorded — pre-existing, not caused by this change; recorded in `deferred`.
  - `[low]` `[reject]` (blind) `getOffsetToReveal` scrolls as a side effect; keep-visible policies; `duration` and `curve` ignored sideways; `showInViewport` measures — `showInViewport` calls its own `RenderViewportBase`, never the slot; under a keep-visible policy the sideways jump happens only when the target is not inside the slot, which is the point; a sideways snap during an animated vertical reveal is cosmetic, and nothing here animates `ensureVisible`.
  - `[false]` `[reject]` (blind) `RenderAbstractViewport.of(parent)` throws without an outer viewport — `getOffsetToReveal` is called only by `ScrollPosition.ensureVisible` of a Scrollable found from the target's element, whose viewport is a render ancestor of the target and so of the slot (no Scrollable lies inside a slot).
  - `[low]` `[patch]` (blind) the reveal rule exists twice without a cross-reference — both comments now point at each other.
  - `[false]` `[reject]` (blind) the plan has no Witnesses or checks yet — plan-only; written at finalize below.
  - `[low]` `[reject]` (edge) `jumpTo` with `by == 0` stops a sideways fling — needs a reveal request during a sideways fling, which no everyday flow produces; a guard would need its own fling witness.
  - `[false]` `[reject]` (edge) a position without content dimensions throws on `maxScrollExtent` — the sideways scroll views get their dimensions in the same layout as the slots (`_RenderDiffSideScrolls.performLayout`), and `_reveal` reads the slot's `size`, so it runs only after that layout.
  - `[low]` `[reject]` (edge) `showOnScreen`'s duration ignored sideways — same as the sixth row.
  - `[low]` `[patch]` (edge) the test never checks `side.offset == 0` or a left-side reveal — same patches as rows 2 and 3.
  - `[low]` `[patch]` (verification-gap) sides together not tested — same patch as row 4.
  - `[low]` `[patch]` (verification-gap) the wider-than-slot branch is not reached — same patch as row 1.
  - `[low]` `[patch]` (verification-gap) `_SlotReveal`'s comment is stale — rewritten.
  - `[medium]` `[defer]` (intent) VoiceOver's `SemanticsAction.showOnScreen` is not exercised at its own surface — tried: the Show past the body's edge has no live semantics node (dropped by the slot's clip and the vertical scroll's semantics clip), so the action never reaches the slot; caused by Story 14.41's overlay, not this change, and the fix needs Ralph's decision; recorded in `deferred`.
  - `[false]` `[reject]` (intent) `ensureVisible` works by a side effect, and focus now reveals through two paths — both paths apply the same rule and the second finds the target inside (no move); the unbounded case (a panel's scroll around the diff) is the restored Story 10.33 test.
  - `[false]` `[reject]` (intent) the test reveals a text, not a control, apart — side by side no control lies in a text slot (the gap band's text sits outside the slots); unified a control is the Story 10.33 test.
  - `[low]` `[defer]` (intent) sides together reading (b) not met — same root as row 5.
  - `[low]` `[patch]` (intent) plan vs. test assertion — same patch as row 3.
  - `[false]` `[reject]` (intent) only one of the three named locations changed — the intent sets a behaviour bar; `_TextSlot` changed only in its comment and `diff_side_scrolls.dart` needs nothing.

## Tasks

1. Witnesses first, run red:
   - `app/test/features/undo_timeline/operation_changes_model_test.dart`, the Story 10.33 test: drop the lines that jump the sideways controller by hand, back to `tester.ensureVisible(gapShow)` alone.
   - `app/test/features/graph/inspector_diff_view_test.dart`: unified, and side by side with the sides apart, a short line's text with its side's scroll at its end: `Scrollable.ensureVisible` on the text, and separately `showOnScreen` on its render object, bring that side's offset back to 0 (the other side's offset stays put).
2. `app/lib/src/features/graph/diff_side_text_viewport.dart`: `_RenderDiffSideTextViewport implements RenderAbstractViewport` with `getOffsetToReveal` and `showOnScreen` as in the Approach. Keep `_SlotReveal` (a focus change without traversal still needs it).
3. Targeted checks (see Verification).

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart test/features/undo_timeline/operation_changes_model_test.dart` in `app` -- expected: all pass
- `flutter test` in `app` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched files -- expected: no change

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart test/features/undo_timeline/operation_changes_model_test.dart` in `app`: 208 passed (after the review patches).
- `flutter test` in `app` (whole suite): 3258 passed, 32 skipped, before and after the review patches.
- `cargo make --allow-private test-dart-analyze`: 0 findings (after fixing two `member_ordering` / local-type findings and one more after the patches).
- `dart format --set-exit-if-changed` on the four touched files: 0 changed.
- No Rust, FFI, schema or jj verb changed: no cargo checks, codegen or parity oracle needed. No other Dart package touched.

**Witnesses:**
- `app/test/features/undo_timeline/operation_changes_model_test.dart`, the Story 10.33 test (back to `tester.ensureVisible(gapShow)`): red before the change, `expect(find.text('1 line with only whitespace changes'), findsOneWidget)` — Found 0 widgets (the tap missed the Show).
- `app/test/features/graph/inspector_diff_view_test.dart`, "unified and with the sides apart, ensureVisible and showOnScreen scroll a text into its slot": red on the code before the change, `expect(inside(), isTrue, reason: '$what: the text lies inside its slot')` — "DiffLayoutSetting.unified, left, ensureVisible"; with only the `showOnScreen` override taken back — "DiffLayoutSetting.unified, showOnScreen: the text lies inside its slot". Its guards: with `min` dropped from `_reveal`, `Expected: <0> Actual: <1334.0>` (a wide text from its left edge); with the `_widths == null` check dropped, `Expected: <236> Actual: <1521.0>` (together, as before; the 236 passes on the code before the change).

## Auto Run Result

Status: built

Items:
1. Fixed (d2608d47e6414db2e6376c3a57f54fc2d03f736d), with one part deferred. A line's text slot (`_RenderDiffSideTextViewport`) is now a `RenderAbstractViewport`: `Scrollable.ensureVisible` and `showOnScreen` on a target in a slot scroll that side's controller just far enough, in unified and with the sides apart (a target wider than the slot shows from its left edge), then go on to the viewport around the slot. With the sides together the slot only passes on, so that layout behaves as before (pinned by a guard). The Story 10.33 test is back to `tester.ensureVisible(gapShow)` and is the witness. Deferred: VoiceOver itself cannot reach a control scrolled fully out of the body sideways, because its semantics node is dropped by the slot's clip and by the vertical scroll view's semantics clip (only as wide as the body since Story 14.41's overlay). Ralph must decide whether such controls must stay in the semantics tree as hidden nodes, which needs a semantics clip of their own on the vertical scroll and the slot. A node partly in view exists, and its `showOnScreen` now reveals it.

Files changed:
- `app/lib/src/features/graph/diff_side_text_viewport.dart` — the slot implements `RenderAbstractViewport` (`getOffsetToReveal`, `showOnScreen`, `_reveal`).
- `app/lib/src/features/graph/inspector_diff_hunk.dart` — `_SlotReveal`'s comment: traversal now reveals through the slot; only a focus request outside traversal needs it.
- `app/test/features/graph/inspector_diff_view_test.dart` — witness and guards: both reveals, both sides apart, a wide text, the sides together.
- `app/test/features/undo_timeline/operation_changes_model_test.dart` — the Story 10.33 test back to its baseline text.

Review: 22 findings (high 0, medium 1, low 15, false 6). Patched 10 rows (all low; 4 distinct patches: the test's added cases and assertions, the together guard, the wide-text case, the two comments). Deferred 3 rows (2 entries: VoiceOver's dropped nodes, medium; the sides-together inset, low, pre-existing). Rejected 9 rows with the reasons in the triage log. Follow-up review recommended: false (no high or medium patched).

Verification: see Checks run and Witnesses above.

Residual risks: `getOffsetToReveal` on the slot moves the side's scroll before it answers; a reveal request during a sideways fling stops the fling. The sides-together offset stays as before, off by the slot's inset (deferred).
