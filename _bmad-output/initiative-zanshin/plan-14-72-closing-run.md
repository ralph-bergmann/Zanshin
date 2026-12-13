---
title: 'Story 14.72 closing run: the wheel and the trackpad scroll over a scroll bar too'
type: bugfix
ticket: ''
created: '2026-12-13'
status: built
baseline_revision: '8cfdaacf969ae393f3b1c0dcb739d931a6fd2696'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** One item Story 14.72 deferred. Over a scroll bar's 14 px gutter the wheel and the trackpad do nothing, in every `ZsScrollArea`, also while the bar is hidden. The bar (`packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart`, `_Bar`) is opaque and lies over the content in a `Stack`, so the scrollable below it is never hit, and the bar handles presses only. In the notifications list this is the empty strip below names that scroll sideways.

**Approach:** Where a bar takes the pointer, the area also passes the wheel and the trackpad's two-finger pan, and nothing else, to whatever the content has at that point. They then do exactly what they do beside the bar (axis, momentum, nested areas). Presses, drags, hover and the cursor stay the bar's. The design system's ScrollArea text gets the rule.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A press in the gutter never reaches the content below it.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No change to Story 14.72's plan or ticket, to the notifications list, or to the bar's look.
- Nothing is published to claude.ai.

</intent-contract>

## Implementation Notes

Oneshot: one control, its test file and two design-system texts.

**The item is real.** `_Bar` puts a `Listener` with `HitTestBehavior.opaque` over the content, and `Stack` stops at the first child that is hit. Flutter's `Scrollable` takes the wheel and the pan through its own listeners, so it must be in the hit path.

**Why not simpler:**
- A translucent bar would let clicks, hover and the cursor through to the rows below.
- A bar that moves its own controller on a wheel event would have to rebuild the trackpad's pan, its momentum, the choice of axis and the hand-over to the area around it.

**What was built:** the area's `Stack` became a subclass with its own hit test, as `DiffSideScrolls` in the app has one. When a bar is hit, the content is hit-tested too, and each of its targets joins the pointer's path behind a wrapper that hands on `PointerSignalEvent`s and the pan-zoom events only. The wrapper is no `MouseTrackerAnnotation`, so the rows below get no hover and no cursor.

**The design system's web component** has the same gap, because its bars lie over the viewport too. A first version handed its wheel on with `scrollBy`; the review showed that this moves a locked axis and scrolls the page along, so that change was taken back. The item is about `ZsScrollArea`; `ScrollArea.prompt.md` says that the rule is Flutter's and that the web bars still take the wheel.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 27 findings — high 0, medium 6, low 20, false 1, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[patch]` Web component: the wheel over a bar also scrolls the page around it -- real: the bar is a sibling of the viewport that contains the overscroll. The web change was taken back.
    - `[low]` `[patch]` Web component with `axis="y"`: the wheel over the bar moves the content sideways -- real: `scrollBy` ignores `overflow-x: hidden`. Taken back.
    - `[low]` `[patch]` Web component: raw deltas, ⌃ + wheel and nested scrollers differ from the content -- taken back.
    - `[low]` `[reject]` A wheel turn while the thumb is dragged jumps back on the next pointer move -- real, but nobody turns the wheel while holding the thumb in everyday use, the content then follows the thumb again, and the arrow keys do the same during a drag. The fix needs more state in the drag.
    - `[medium]` `[patch]` No test scrolls over the strip in the notifications list -- added to the wheel and trackpad test of the names.
    - `[medium]` `[patch]` The side-by-side diff, with its own hit test, is not tested -- test added: wheel, Shift + wheel and trackpad over each half's bar.
    - `[low]` `[patch]` Momentum, hand-over to the outer area and the cursor are not tested -- a flick and its stop are tested now. The hand-over and the cursor are not: both follow from Flutter's dispatch over the same path, which the nested test and the hover test use.
    - `[low]` `[patch]` The nested test compares two measurements only -- it now also checks which axis moved over the content, and that the outer area stayed.
    - `[low]` `[patch]` More events pass than the comments say -- the comments now name the trackpad's gestures and the stop of a rolling scroll.
    - `[low]` `[reject]` The plan has no Witnesses list and no outcomes -- about the plan only; written at Finalize.
    - `[low]` `[reject]` The plan understates the change by the web component -- about the plan only; it is true again without that change.
    - `[false]` `[reject]` The comment on `_HitWhen` is out of date -- it says that a bar whose axis does not scroll leaves the content's clicks and wheel alone, and that still holds.
    - `[low]` `[patch]` The added header sentence in `ScrollArea.jsx` breaks the comment's wrapping -- taken back with the web change.
  - Edge Case Hunter
    - `[low]` `[patch]` Web component: sideways wheel with a locked axis -- as above.
    - `[low]` `[patch]` Web component: the ancestor scrolls too -- as above.
    - `[low]` `[patch]` Web component: a pinch scrolls -- as above.
    - `[low]` `[reject]` Wheel during a thumb drag -- as above.
  - Verification Gap
    - `[medium]` `[patch]` The signal that stops a rolling scroll could be dropped unnoticed -- test added; it fails when only `PointerScrollEvent` passes.
    - `[medium]` `[patch]` The strip below the names has no test that scrolls over it -- as above.
    - `[medium]` `[patch]` No diff test scrolls over the bottom bar -- as above.
    - `[low]` `[patch]` Web component: the locked axis moves -- as above.
    - `[low]` `[patch]` Web component: the browser's own scroll goes on -- as above.
    - `[low]` `[reject]` The plan lists expected outcomes only -- written at Finalize.
  - Intent Alignment
    - `[medium]` `[patch]` The tests run on the shared control, not at the named places -- tests added for the notifications list and the diff. jj's diagrams use the same widget as the names (`JjLines`).
    - `[low]` `[patch]` The web component contradicts its own new text -- taken back; the text says that the rule is Flutter's.
    - `[low]` `[patch]` Momentum, hidden bar, cursor, Shift + wheel are claimed but not exercised -- momentum and Shift + wheel are tested now. The hidden bar is: each first scroll starts with the bar at rest.
    - `[low]` `[reject]` Witnesses, outcomes and the result are missing in the plan -- written at Finalize.

## Verification

**Commands:**
- `flutter test test/controls/zs_scroll_area_test.dart` in `packages/zanshin_ui`, then the whole package -- expected: all pass
- `cargo make test-app <path>` for the tests of the app's scroll areas (notifications, diff, inspector, error card, projects tree, settings, panels, search field) -- expected: all pass
- `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: no change

### Verification notes (2026-12-13)

**Witnesses** (each seen failing without the change):
- `zs_scroll_area_test.dart`, "over a bar's gutter, also while the bar is hidden, …":
  - "the wheel scrolls the area along the gutter" and "the trackpad scrolls the area along the gutter": `Expected: <60>  Actual: <0.0>`
  - "the wheel scrolls either axis, as over the content": `Expected: (60.0, 0.0, 0.0)  Actual: (0.0, 0.0, 0.0)`, the bottom gutter
  - "the trackpad scrolls either axis, as over the content": `Expected: (30.0, 0.0, 0.0)  Actual: (0.0, 0.0, 0.0)`, the bottom gutter
  - "a flick on the trackpad rolls on, until fingers rest on it": `Expected: a value greater than <0.0>  Actual: <0.0>`; with only `PointerScrollEvent` passed on: `Expected: <106.3…>  Actual: <145.5…>`
- `zs_scroll_area_test.dart`, "the bar split the wheel over a half's gutter scrolls that half": `Expected: (0, 60)  Actual: (0.0, 0.0)`
- `notifications_rail_item_test.dart`, "two fingers on the trackpad: sideways over the names moves only them, …": `Expected: a value greater than <60.0>  Actual: <60.0>`, sideways over the strip; "the wheel: …": the same with 80.0
- `inspector_diff_view_test.dart`, "a wheel, Shift + wheel or trackpad pan over one half's scroll bar moves only that side": `Expected: (true, false)  Actual: (false, false)`

"a press and the hover stay the bar's" guards what must not change: it passes without the change, and fails with `Expected: (0, 0)  Actual: (1, 1)` when the content below a bar gets every event.

**Checks:**
- `flutter test` in `packages/zanshin_ui`: 656 passed.
- `cargo make test-app` with all of `test/features`, `test/widgetbook` and `test/jj_message_tooltip_test.dart`, before the review's patches: 4414 passed. The one failure was a file name that does not exist in the command (`test/jj_lines_test.dart`). The patches changed no production code but comments.
- `cargo make test-app` with notifications, diff, error card, inspector, settings, shell, projects and the manifest test, after the patches: 1541 passed.
- `cargo make --allow-private test-ui-analyze` and `test-dart-analyze`: 0 findings each.
- `dart format --set-exit-if-changed` on `packages/zanshin_ui` and the two app test folders: no change. `git diff --check`: no finding.
- No crate is touched, so no Rust check applies. The full gate did not run, by this run's gate rule.
- No look changes, so no screenshots were compared. The real app with a real trackpad was not tried.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`d4165ed11955353d5d769e44b0e038d935cc99bb`): the gap was real, for the trackpad too. Over a bar's gutter the wheel and the trackpad now do what they do over the content beside it, in every `ZsScrollArea` and also while the bar is hidden. Presses and hover stay the bar's.

**Files changed:**
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- the area's own hit test, which hands the wheel and the trackpad's gestures to what lies below a bar.
- `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart` -- seven new tests.
- `app/test/features/notifications/notifications_rail_item_test.dart` -- the strip below the names.
- `app/test/features/graph/inspector_diff_view_test.dart` -- each half's bar in the side-by-side diff.
- `design_system/components/controls/ScrollArea.prompt.md`, `design_system/readme.md` -- the rule and its log line. Not published.

**Review:** four lenses, 27 findings. Patched: 20 findings in 6 entries (3 medium, 3 low). Deferred: none. Rejected: 7, each with its reason in the Review Triage Log.

**Follow-up review:** not recommended. Patched entries: high 0, medium 3, low 3. The three medium ones are missing tests; all were added and seen failing without the change, so no unverified risk is left for a second review.

**Verification:** see "Verification notes".

**Residual risks:**
- A wheel turn while the thumb is being dragged moves the content until the next pointer move, which puts it back under the thumb.
- The design system's web component still does nothing with the wheel over its bars; its text says so.
