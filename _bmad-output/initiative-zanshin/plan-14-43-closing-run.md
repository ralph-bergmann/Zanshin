---
title: 'Story 14.43 closing run: together off past the old side''s overflow'
type: bugfix
ticket: ''
created: '2026-12-05'
status: built
baseline_revision: '2ed05fc9fde25faee33b73952803dcff57105923'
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

**Problem:** Story 14.43's edge-case review reported, without observing it, that turning "Scroll sides together" off while scrolled past the left side's own overflow starts the new left scroll view beyond its maximum extent until the scroll physics bring it back (`_DiffBodyController.restartHorizontal` in `app/lib/src/features/graph/inspector_diff_view.dart` starts both new controllers at the shared offset).

**Approach:** Settle the item with a widget test: together, scroll to the end of a diff whose widest text is on the right, turn together off, read the left offset on the switch's first frame. Fix `restartHorizontal` only if the test fails; otherwise reject the item with the reason and keep the test as a guard.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Change Story 14.43's code only as far as the item needs.

</intent-contract>

## Implementation Notes

Oneshot: one deferred item, settled by one widget test; any fix is a few lines in `restartHorizontal`.

- The first version of the new test (old side narrower, default test platform) passed on the unchanged code. A debug run printed the old side's position right after the switching `pumpWidget`: pixels 421.0, maxScrollExtent 421.0, shared end 1190.0, activity `IdleScrollActivity` (no ballistic spring back).
- Why: `SingleChildScrollView`'s render viewport clamps the offset into `[min, max]` with `correctBy` in every `performLayout`, before `applyContentDimensions` (Flutter `packages/flutter/lib/src/widgets/single_child_scroll_view.dart`, `_RenderSingleChildViewport.performLayout`). This happens in the render object, so it holds on every platform and with every scroll physics. The text slots read the offset only when they paint, hit-test or describe semantics (`DiffSideTextViewport._shown`), all after that layout. So the new scroll view's first layout already holds the narrower side at its own end, and the scroll physics never see an out-of-range position.
- Item 1 is rejected; `restartHorizontal`'s code stays unchanged. Its doc comment now says that turning together off keeps each side inside its own extent. The test stays as the evidence and as a guard.
- After review, the test covers both sides (widest text on the new side, then on the old side) and runs under the macOS variant. It also reads each text's right edge against its clip, checks that no scroll activity runs, and checks the offsets again after `pumpAndSettle`.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 12 findings — high 0, medium 0, low 7, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) The doc comment on `restartHorizontal` says turning together off "keeps both where they were", but the narrower side lands at its own end. — Comment now adds "each inside its own extent: a scroll view's first layout clamps its offset".
  - `[false]` `[reject]` (intent-alignment) The test switches together off by rebuilding the widget, not by tapping the menu row. — The menu row only calls `onScrollTogetherChanged`, which reaches the same `didUpdateWidget` → `restartHorizontal`; the tap is covered by the options-menu test. The clamp under review sits after that path, and no behaviour changed.
  - `[false]` `[reject]` (intent-alignment) The window before the first layout is not tested. — Nothing paints, hit-tests or notifies a listener in that window: the viewport clamps in its own `performLayout`, and the text slots read the offset only when they paint (`DiffSideTextViewport._shown`). The test now reads the painted text positions as well.
  - `[false]` `[reject]` (intent-alignment) The unbounded host (`bounded: false`) is not exercised. — The clamp is in the `SingleChildScrollView` inside `DiffSideScrolls`, which both hosts use alike.
  - `[false]` `[reject]` (intent-alignment) The plan had no `## Auto Run Result` yet. — Written at Finalize, as the workflow orders.
  - `[low]` `[patch]` (edge-case) The test ran only on the default platform (clamping physics), not on macOS (bouncing physics). — Added `variant: TargetPlatformVariant.only(TargetPlatform.macOS)`; it passes.
  - `[low]` `[patch]` (edge-case) The mirror case, widest text on the old side, was not tested. — The test loops over both sides; the right side also starts at its own end.
  - `[low]` `[patch]` (blind) Mirror case untested. — Same fix as the edge-case mirror finding.
  - `[false]` `[reject]` (blind) The layout switch (unified to side by side apart) runs the same restart and is not guarded. — Every new `SingleChildScrollView` clamps on its first layout, whatever triggered the restart; the restart code is shared. The layout switch is already covered within range by "a switch between unified and side by side … keeps the sideways offset".
  - `[low]` `[patch]` (blind) The test ran only on the default platform, not on macOS. — Same fix as the edge-case macOS finding.
  - `[low]` `[patch]` (blind) The test checked controller state, not where the texts show. — The test now asserts that each text's right edge meets its clip's right edge on the switch frame.
  - `[low]` `[patch]` (blind) `outOfRange` was redundant, and the spring-back claim itself was not checked. — Replaced with `isScrollingNotifier.value` false on the switch frame and a check of both offsets after `pumpAndSettle`.

## Verification

**Commands:**
- `cd app && flutter test test/features/graph/inspector_diff_view_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` (app) -- expected: no findings
- `cd app && dart format --set-exit-if-changed lib/src/features/graph/inspector_diff_view.dart test/features/graph/inspector_diff_view_test.dart` -- expected: unchanged

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (app) -- 170 passed, the new test included (before and after the review patches)
- `flutter test … --plain-name "together off at the end starts"` -- passed under the macOS variant, both sides
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --set-exit-if-changed` on both touched files -- 0 changed

**Witnesses:** No change of behaviour in this run: the item was false, and the one new test guards the existing behaviour (it passed on the unchanged code).

## Auto Run Result

Status: built

**Items:**
1. Rejected. The overshoot does not happen. `SingleChildScrollView`'s render viewport clamps a new scroll view's offset into its extent in its first `performLayout`, before content dimensions reach the scroll position and before anything paints. So the narrower side starts at its own end, idle, with no spring back, on macOS too and on either side. The new widget test settles it: `together off at the end starts the narrower side at its own end, not past it, and the wider one at the end`.

**Summary:** No production behaviour changed. Added one guard test and corrected `restartHorizontal`'s doc comment.

**Files changed:**
- `app/test/features/graph/inspector_diff_view_test.dart` -- new widget test in "Scroll sides together off"
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `restartHorizontal` doc comment: each side keeps its offset inside its own extent

**Review findings:** 7 low patched (all test coverage and one comment), 0 deferred, 5 rejected as false (reasons in the triage log). Patched by verdict: high 0, medium 0, low 7.

**Follow-up review recommended:** false. No high or medium finding was patched.

**Verification:** see Checks run above; the full gate is left to the story loop.

**Residual risks:** none known. Scroll physics never see the restart, so a future Flutter change to the viewport's clamp would show up in this test.
