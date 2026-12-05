---
title: 'Story 14.38 closing run: the band start edge and a stale scroll bar'
type: bugfix
ticket: ''
created: '2026-12-05'
status: built
baseline_revision: 'c040c6a8e7869cd668b3ceb0b16af893da214b58'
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

**Problem:** Story 14.38's run deferred two items. (1) Side by side with the part gutter and the sides apart, `_DiffSelectionDelegate._onSide` stores a start edge in the left cell's last 16 px as a right-side point (it splits at the content's middle) while `startsLeft` takes the cell's side; the stored start could be replayed with the right side's offset while the left side auto-scrolls. (2) A `ZsScrollArea` bar repaints only on a rebuild or a scroll, so content that becomes scrollable (or changes length) without either leaves the bar stale.

**Approach:** Verify each item at the control level. Item 1: hold a drag from the left padding (gutter on, sides apart) down and right so the left side and the rows auto-scroll, and read the copy. Item 2: grow the content of an area with always-shown bars without a scroll or a rebuild of the area, and read the composited pixels where the thumb lies. Fix what is real with the smallest change; reject the rest with the reason.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes. Also never: work outside these two items, or change Story 14.38's code beyond what an item needs.

</intent-contract>

## Implementation Notes

Oneshot: two items, each a one-line fix or a rejection, verified by widget tests.

Item 1 (investigation): the held drag runs as the item asks (`app/test/features/graph/inspector_diff_view_test.dart`, "with the part gutter, a drag held down and right from the left cell's right padding keeps its start character while the left side and the rows scroll"). A temporary trace showed the stored start replayed at a fixed screen x with `right: true` while the left offset went from 8 to 102, so the stored side is wrong in state. But no selectable that holds the start ever receives that replay: the diff's rows are built eagerly (a `SingleChildScrollView` over `Column`s, `inspector_diff_view.dart`), so no selectable is added during the drag and `didChangeSelectables` never re-sends the start; `ensureChildUpdated` sends it only to a selectable that has not had it yet, and the start row's texts had it at the press. The start index stayed at 14 and the copy started at the press. The test passes on the current code and stays as a guard.

Item 2: real. `_ScrollAreaView.metricsChanged` now notifies, so the area rebuilds its bars when the content's dimensions change; the bar's painter reads the position at paint time (Story 14.38), so the rebuild shows the new thumb.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 17 findings — high 0, medium 0, low 9, false 8, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) `metricsChanged` notifies on every scroll frame and from nested scrollables, rebuilding the area body — during a scroll `_scrolled` already rebuilds it in the same frame and `markNeedsBuild` is idempotent, so the cost is one extra frame after a scroll ends; a guard over the last extents adds state for no visible gain.
  - `[low]` `[patch]` (blind) the doc comment on `metricsChanged` names only a size change and the wrong cause — rewritten: it runs on any metrics change, and the bars rebuild because a scroll controller does not notify a size change.
  - `[low]` `[reject]` (blind) no test for the content shrinking back or a length change while it scrolls, nor for the horizontal bars — all go through the same one-line notify the witness covers; more variants add no witness of a separate change.
  - `[false]` `[reject]` (blind) the test name promises no scroll and no rebuild of the area but checks neither — the setup makes both true by construction: the height changes through a `ValueListenableBuilder` inside the scroll view, and nothing moves the controller.
  - `[low]` `[patch]` (blind) the two pumps have no comment — added a comment: the metrics notification comes in a microtask after the layout frame.
  - `[false]` `[reject]` (blind) hard-coded sample pixel could make the check pass vacuously after a token change — the second check (`greaterThan(0)` after the growth) would then fail, so a moved thumb fails the test loudly.
  - `[false]` `[reject]` (blind) the plan has no Witnesses list or recorded checks — a plan-only finding with no code defect; written at finalize below.
  - `[false]` `[reject]` (blind) item 1's latent state is not deferred — the bad outcome does not happen in the current code (rows are eager, no replay reaches the start's texts); deferral is for fixes needing Ralph's decision, and item 1 is rejected with that reason in the result.
  - `[low]` `[reject]` (edge) per-frame rebuild from any descendant notification — same as the first row.
  - `[low]` `[reject]` (edge) `firstWhere` without `orElse` throws an opaque `StateError` if the line fits — the test still fails, and Story 14.38's sibling test uses the same pattern.
  - `[false]` `[reject]` (verification-gap) item 1's wrong stored side remains — confirmed harmless today, see Implementation Notes; the fix has no observable witness, so the rule forbids it as an untested change.
  - `[false]` `[reject]` (verification-gap) the plan lacks Witnesses and the Auto Run Result — plan-only; written at finalize.
  - `[low]` `[reject]` (verification-gap) `notifyListeners` in `metricsChanged` has no `_disposed` check — a disposed area's listener is unmounted and its scrollable's notification context is gone, so no path reaches it; a guard would defend an undemonstrated state.
  - `[low]` `[reject]` (intent) the notify is wider than the item's single bar (every metrics notification) — same as the first row.
  - `[low]` `[reject]` (intent) the item 2 test covers neither a length change nor the horizontal bars — same as the third row.
  - `[false]` `[reject]` (intent) no commit hash, Witnesses or Auto Run Result yet — the run had not finalized; written below.
  - `[low]` `[reject]` (intent) item 1's guard test exercises the copy, not the replay-to-a-new-selectable path — no selectable is added during a drag in the eager layout, so the copy is the only surface where the defect could show; the test reads it.

## Verification

**Commands:**
- `flutter test test/controls/zs_scroll_area_test.dart` in `packages/zanshin_ui` -- expected: all pass
- `flutter test test/features/graph/inspector_diff_view_test.dart` in `app` -- expected: all pass
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched files -- expected: no change

**Checks run:**
- `flutter test` in `packages/zanshin_ui` (whole suite, after the fix): 537 passed. After the review patches, `test/controls/zs_scroll_area_test.dart`: 23 passed.
- `flutter test` in `app` (whole suite; the only package depending on `zanshin_ui`): 3241 passed, 32 skipped. After the last test edit, `test/features/graph/inspector_diff_view_test.dart`: 157 passed.
- `cargo make --allow-private test-ui-analyze`: 0 findings (after fixing two lint findings in the new test).
- `cargo make --allow-private test-dart-analyze`: 0 findings (after fixing one lint finding in the new test).
- `dart format --set-exit-if-changed` on the four touched files: 0 changed.
- No Rust, FFI, schema or jj verb changed: no cargo checks, codegen or parity oracle needed.

**Witnesses:**
- `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart` — "the bar shown at rest, it appears once the content grows past the area, with no scroll and no rebuild of the area": red before the change, `expect(await thumbAlpha(), greaterThan(0), reason: 'the bar once the content scrolls')` — Expected: a value greater than <0>, Actual: <0>.
- Item 1 changes no behaviour: its test ("with the part gutter, a drag held down and right from the left cell's right padding keeps its start character while the left side and the rows scroll") passes on the unchanged code and stays as a guard.

## Auto Run Result

Status: built

Items:
1. Rejected. The stored start edge is wrong in state (a temporary trace showed it replayed with `right: true` at a fixed screen x while the left offset went from 8 to 102), but no selectable that holds the start ever receives the replay. The diff's rows are built eagerly (a `SingleChildScrollView` over `Column`s), so no selectable is added during a drag; `ensureChildUpdated` sends the stored start only to a selectable that has not had it yet, and the start row's texts get it at the press. The held drag the item names (left padding, gutter on, sides apart, the left side and the rows auto-scrolling) keeps the start: the copy starts at the pressed character. A fix would change no behaviour a test can see, so the witness rule leaves it out. The scenario test stays as a guard (c914c85d545aeeddddad4256e9e77e517b296631). It would matter only if the rows became lazily built and a start row were rebuilt during a drag.
2. Fixed (2708ed0d64969623440f5d642d01080192d7501f). `_ScrollAreaView.metricsChanged` now notifies, so a change of the scroll metrics rebuilds the bars; the bar's painter reads the position at paint time (Story 14.38), so content that becomes scrollable or changes length on its own shows the right thumb at once.

Files changed:
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` — `metricsChanged` notifies the area's listeners.
- `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart` — witness: the composited pixels show the thumb once the content grows past the area.
- `app/test/features/graph/inspector_diff_view_test.dart` — guard for item 1's held drag.

Review: 17 findings; 2 patched (both low: a doc comment and a test comment), 15 rejected with the reasons in the triage log, none deferred. Follow-up review recommended: false (no high or medium patched).

Verification: see Checks run and Witnesses above.

Residual risks: the area body now rebuilds once more after a scroll ends (one extra frame); every scroll-area test in `zanshin_ui` and `app` passes with it.
