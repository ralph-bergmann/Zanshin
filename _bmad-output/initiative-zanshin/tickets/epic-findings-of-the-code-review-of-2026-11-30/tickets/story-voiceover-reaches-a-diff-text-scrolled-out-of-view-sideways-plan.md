---
title: 'VoiceOver reaches a diff text scrolled out of view sideways'
type: bugfix
ticket: '42'
created: '2026-12-05'
status: built
baseline_revision: '7c93979971e154e380f9ca0714cac5c87f4ebace'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: []
deferred:
  - summary: >-
      Check for Ralph after the loop: in the running app, VoiceOver (or the Accessibility Inspector) reaches a unified gap row's Show and a line's text scrolled fully out of a narrow diff body sideways, and moving to it brings it into view.
    evidence: |-
      The ticket's running-app witness. This unattended run starts no app; the widget test covers the Flutter semantics tree and SemanticsAction.showOnScreen. The edge-case reviewer read the macOS embedder: it maps the scroll-to-visible request to showOnScreen and does not skip hidden nodes, but nothing here ran it.
    location: >-
      app/lib/src/features/graph/diff_side_text_viewport.dart (describeSemanticsClip)
    severity: low
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Unified, and side by side with the sides apart, a line's text and the controls in it (a unified gap row's Show) that are scrolled fully out of the body sideways have no node in the semantics tree, so VoiceOver cannot reach them and never sends `showOnScreen`. Before Story 14.41 unified kept them, because the horizontal `SingleChildScrollView` around the lines describes its whole extent as its semantics clip. Now two clips drop them: the text slot's `ClipRect` (`_TextSlot` in `app/lib/src/features/graph/inspector_diff_hunk.dart`) narrows the semantics clip to the slot, and the vertical scroll view's semantics clip (`_DiffVerticalScroll` in `inspector_diff_view.dart`) is only as wide as the body.

**Approach:** The text slot's render object (`_RenderDiffSideTextViewport` in `app/lib/src/features/graph/diff_side_text_viewport.dart`) is the viewport of its text, so it describes its own semantics clip, as Flutter's scroll viewports do: the slot together with its whole text where it shows, only where the scroll views lie over the lines (`widths` set). In Flutter's semantics geometry a described semantics clip replaces the clips above it on the path, and the paint clips still mark what lies outside them as hidden; so the text and its controls stay in the tree as hidden nodes, exactly as wide as a horizontal `SingleChildScrollView` keeps them (its whole extent). `showOnScreen` from such a node already reaches the slot's override (Story 14.41's closing run) and scrolls its side. With the sides together the slot describes nothing, so that layout stays as before.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes. Also never: change what the user sees, selects or copies; change the vertical scroll's own semantics; change the sides-together layout; move the side-by-side gap band into a slot (Story 14.43).

</intent-contract>

## Implementation Notes

Oneshot: one override of about ten lines in `diff_side_text_viewport.dart` plus one witness test.

- `diff_side_text_viewport.dart`: `describeSemanticsClip` returns the slot's bounds expanded to its text's rect where it shows, only with `widths`. In Flutter's semantics geometry (`_SemanticsGeometry.computeChildGeometry`) a described semantics clip replaces the clip gathered above it on the path, while paint clips keep gathering; so the slot's `ClipRect` and the vertical scroll's body-wide clip no longer drop the text, and the paint clips mark it hidden. `_DiffVerticalScroll` needs no change.
- Surprise, part of the fix: `_TextSlot`'s `Focus` (the reveal hook Story 14.41 added) had `includeSemantics` on. Its `Semantics(focusable: false)` formed a node at the slot that took in the line's text, so the text's node sat at the slot's place, never hidden and never moving, and its `showOnScreen` started above the slot (no sideways reveal). The hook is not focusable, so its semantics carry nothing: now `includeSemantics: false`, and the text forms its own node inside the slot again. Controls in a slot (the gap row's Show) form their own nodes and were not affected by it.
- Scope 3 (tree size): a `SingleChildScrollView` describes its whole extent as its semantics clip, so the horizontal one around the lines kept every line's whole text (unified before Story 14.41, and the sides together today). The slot's clip keeps the same: its whole text. Because the clip replaces what lies above, a line's text below an outer lazy list's cache extent (the Undo Timeline's `ListView`, unbounded body) now stays as a hidden node, as it did with the horizontal scroll view around the lines; the number columns outside the slots stay dropped there.
- Sides together (review patch; deviates from the Approach's "only where `widths` is set"): the `Focus` change reaches that layout too, and a cell's text scrolled fully out of its cell was then dropped (it had sat in the slot's `Focus` node before). So the clip now applies wherever the slot has a controller, sides together included: the text stays in the tree, hidden, as before. Together, its `showOnScreen` goes on to the horizontal scroll view around the lines, unchanged (its reveal is off by the slot's inset, Story 14.43 scope 3), so the test checks only the tree there.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 18 findings — high 0, medium 5, low 11, false 2, maybe-false 0
- findings:
  - `[medium]` `[patch]` (intent) the sides-together semantics tree changes through `includeSemantics: false` and no test covers it — confirmed red: with the clip only under `widths`, a together cell's text scrolled out of its cell was dropped (`together: both cells' texts in the semantics tree, hidden`, Found 0). Patch: the clip applies wherever the slot has a controller; the test gained a together block.
  - `[false]` `[reject]` (intent) the gap row's Show is not tested with the sides apart — side by side the gap band is not in a text slot and stays in view (moving it is Story 14.43); there is no Show to scroll out.
  - `[low]` `[reject]` (intent) scope 3 (tree size) is not tested — the clip is the slot plus its own text, what a horizontal `SingleChildScrollView` keeps (its clip is its whole extent, read in the SDK); a node count would pin no behaviour seen to break.
  - `[low]` `[defer]` (intent) the running-app witness (VoiceOver, Accessibility Inspector) is not done — this unattended run starts no app; deferred to Ralph.
  - `[low]` `[defer]` (intent) the test reads Flutter's semantics tree, not the platform's — same entry as the row above; the edge-case reviewer read the macOS embedder: the scroll-to-visible request maps to `showOnScreen` and hidden nodes are not skipped.
  - `[false]` `[reject]` (edge) `widths` set but no controller keeps a hidden node `showOnScreen` cannot reveal — the clip now requires a controller, and a slot without one never moves its text out of view.
  - `[medium]` `[patch]` (edge) the sides-together change contradicts the plan's claim and has no test — same entry as the first row.
  - `[medium]` `[patch]` (blind) the sides-together change has no witness — same entry as the first row.
  - `[low]` `[reject]` (blind) a text partly in its slot (the long line) is not asserted as not hidden — Flutter's geometry cuts a partly shown node to the paint clip and hides only a node wholly outside; this change sets only the clip, and an assertion would test Flutter.
  - `[low]` `[patch]` (blind) the test does not check that the other side stays put after `showOnScreen` with the sides apart — added `expect(other?.offset, ...)`.
  - `[low]` `[reject]` (blind) no unit test of `describeSemanticsClip` in `diff_side_text_viewport_test.dart` — the witness runs at the level of the defect (the semantics tree of the diff view), which the rule asks for; the no-controller branch is the sides-apart-free path every other diff test runs.
  - `[low]` `[reject]` (blind) the Undo Timeline keeps line texts below its list's cache extent and no test shows it — that is what the horizontal scroll view around unified lines kept before Story 14.41 and around together lines today (Implementation Notes); a test would pin Flutter's clip rule.
  - `[low]` `[patch]` (blind) the class doc says "hidden where it does not show", but a partly shown text is not hidden — reworded: "a text or control wholly out of view is hidden".
  - `[low]` `[patch]` (blind) the `includeSemantics: false` comment does not say why it is safe — reworded: the hook never takes the focus, so its node carries nothing.
  - `[low]` `[patch]` (blind) the clip comment hides that the vertical clip is replaced too; the override's `child` parameter is shadowed by `this.child` — the comment now says the clip takes the place of every semantics clip above it; the parameter keeps the overridden method's name (the analyzer's parameter-name rule).
  - `[low]` `[defer]` (blind) the VoiceOver premise is unverified — same entry as the running-app row.
  - `[medium]` `[patch]` (verification-gap) sides together: no test covers a cell's text scrolled out of its cell — same entry as the first row.
  - `[medium]` `[patch]` (verification-gap, other) it is already a regression with the sides together — same entry as the first row; confirmed red before the patch.

## Tasks

1. Witness first, run red: `app/test/features/graph/inspector_diff_view_test.dart`, a semantics widget test in the group of Story 14.41's reveal test, at a 300 px body: unified, the whitespace gap row's Show past the body's edge; unified and with the sides apart (each side), the line `short` with its side scrolled to the end. Each lies fully outside its slot, its own semantics node (by its label) is attached and hidden, `SemanticsAction.showOnScreen` on it scrolls it inside its slot, and it is no longer hidden.
2. `app/lib/src/features/graph/diff_side_text_viewport.dart`: `describeSemanticsClip` on `_RenderDiffSideTextViewport`: with a controller (review: was `widths`) and a child, the slot's bounds expanded to the child's rect where it shows; otherwise null. Class doc and the viewport comment say why.
3. Targeted checks (see Verification).

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` in `app` -- expected: all pass, the witness red before the change.
- `flutter test` in `app` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed` on the touched files -- expected: no change.

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart test/features/undo_timeline/operation_changes_model_test.dart` in `app`: 209 passed.
- `flutter test` in `app` (whole suite): 3259 passed, 32 skipped; again after the review patches: 3259 passed, 32 skipped.
- After the review patches: the analyze step 0 findings, the format check 0 changed.
- `cargo make --allow-private test-dart-analyze`: 0 findings (after one `prefer_typedefs_for_callbacks` finding in the test, fixed with flutter_test's `SemanticsNodePredicate`).
- `dart format --set-exit-if-changed` on the three touched files: 0 changed.
- No Rust, FFI, schema, jj verb or other Dart package changed: no cargo checks, codegen or parity oracle.

**Witnesses:**
- `app/test/features/graph/inspector_diff_view_test.dart`, "a text or control scrolled out of view sideways stays in the semantics tree, hidden, in every layout; unified and with the sides apart its showOnScreen scrolls it into view" (named "unified and with the sides apart, … and its showOnScreen scrolls it into view" before the review):
  - Review patch, with the clip still only under `widths`: `expect(find.semantics.byPredicate(...), findsNWidgets(2), reason: 'together: both cells' texts in the semantics tree, hidden')` — Found 0.
  - On the baseline code (first version of the test, which read the node through `tester.getSemantics`): `expect(node.attached, isTrue, reason: 'unified, the gap row's Show: in the semantics tree')` — Expected: true, Actual: false (the Show's node is dropped).
  - Final test, with `describeSemanticsClip` taken out (the `Focus` change kept): `expect(hidden, findsOne, reason: 'unified, the gap row's Show: in the semantics tree, hidden')` — Found 0.
  - Final test, with `includeSemantics: false` taken out (the clip kept): the Show passes, then `expect(hidden, findsOne, reason: 'DiffLayoutSetting.unified, left, a line's text: in the semantics tree, hidden')` — Found 0 (the text sat in the slot's `Focus` node, never hidden).

**Manual checks (if no CLI):**
- In the running app (deferred to Ralph if no app can be started): VoiceOver or the Accessibility Inspector reaches a unified gap row's Show past the body's edge and brings it into view.

## Auto Run Result

Status: built

**Summary:** A line's text and the controls in it that are scrolled fully out of the diff body sideways stay in the semantics tree as hidden nodes, in unified, with the sides apart and with the sides together; in unified and with the sides apart, `SemanticsAction.showOnScreen` on such a node (VoiceOver moving to it) scrolls its side so that it shows, through the slot's existing reveal. The text slot's render object now describes its own semantics clip (the slot plus its whole text, what a horizontal `SingleChildScrollView` keeps), which takes the place of the slot's `ClipRect` and the body-wide vertical clip in Flutter's semantics geometry. The slot's non-focusable `Focus` hook no longer forms a semantics node; that node held the line's text at the slot, never hidden and never moving.

**Files changed:**
- `app/lib/src/features/graph/diff_side_text_viewport.dart` -- `describeSemanticsClip` on `_RenderDiffSideTextViewport`; class doc.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_TextSlot`'s `Focus` with `includeSemantics: false`.
- `app/test/features/graph/inspector_diff_view_test.dart` -- the semantics witness (unified gap row's Show; a line's text unified, apart on each side, and together).

**Review:** 18 findings (high 0, medium 5, low 11, false 2). Patched: one medium entry (the sides-together regression the `Focus` change caused, 5 rows: the clip now applies wherever the slot has a controller, with a together case seen red first) and 4 low patches (the other side's offset asserted, the class doc, two comments). Deferred: one low entry (3 rows), the running-app VoiceOver check. Rejected with reasons in the triage log: the gap row's Show with the sides apart (false, no Show in a slot there), a node count for scope 3, the partly shown line's node, a unit test of the override, an Undo Timeline semantics test, the `child` parameter name, and the no-controller case (false).

**Follow-up review recommended:** false (patched: medium 1 entry, low 4 entries; no high).

**Verification:** see Checks run and Witnesses. Whole `app` suite green (3259 passed, 32 skipped), analyze 0 findings, format clean. Full gate not run (gate rule).

**Residual risks:**
- VoiceOver itself was not run (deferred to Ralph).
- With the sides together, `showOnScreen` on a cell's text is not checked; it goes to the horizontal scroll view around the lines, whose reveal is off by the slot's inset (Story 14.43 scope 3).
- Under an outer lazy list (the Undo Timeline's `ListView`), line texts below its cache extent now stay as hidden nodes, as with the horizontal scroll view around unified lines before Story 14.41.
