---
title: 'Story 14.60 closing run: ⇧Tab into a long list reaches its last row'
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: '497683b6ad0c2ebdda685d0283f8bb4f6d524e10'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '_bmad-output/project-context.md'
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Item 1 of Story 14.60's deferrals: ⇧Tab from a panel's resize edge into a long list that is not scrolled to its end lands on the last row that is built, not on the last row of the list. The lists build their rows lazily, so a row far below the visible part has no focus node. Two ⇧Tab from the rail, with the panel just pinned, are enough to get there.

**Approach:** When ⇧Tab enters such a list, the list goes to its end first, and then the focus moves to the last stop there. The step is in `RevealedControlsTraversal` (`app/lib/src/features/shell/island_traversal_policy.dart`), so it holds for every lazy list of the panels and of the flyout.

## Boundaries & Constraints

**Always:**

- Not every row is a stop (a short notification, a changed ref in the operation view). When the end of the list has no stop, the list goes back up until one comes, at most to where it was. So ⇧Tab never lands on an earlier stop than before this change.
- The last row is the last one the list has when ⇧Tab is pressed. The timeline reads its next page near the end; ⇧Tab does not follow the pages that come then.
- ⇧Tab within a list, Tab, the arrow keys and the scroll views that build everything stay as they are.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Work off only item 1. Story 14.60's finished plan is not resumed or reviewed.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: one production file and two test files, about 100 lines.

- Verified against the current code: the item is real. In the shell with the timeline just pinned and 50 operations read, ⇧Tab from `panel-edge` landed on row 28.
- `RevealedControlsTraversal.previous` looks at the node Flutter would focus next. When it lies in a lazy list that the focus enters and that is not scrolled to its end, the focus stays where it is, the list jumps to its end, and the step back is made again after the frame. The focus waits outside because a focused row can leave the tree while the list moves.
- The end of a lazy list is an estimate, so the jump is repeated until the last row is built.
- A list without a stop near its end (Notifications, the operation view) is searched page by page upwards, one frame a page, at most to where it was.
- Not covered, as before: when no built row has a stop, neither Tab nor ⇧Tab enters the list, even if a row further down has one.
- `tabTo` in `app/test/helpers/tab_walk.dart` also walks back, and `pressTab` presses the key without a frame after it.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 35 findings — high 0, medium 4, low 23, false 8, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[patch]` A list with no stop among its built rows is still passed over, against the new doc comment — true, and the same before this change and for Tab. The comment now says so. The behaviour stays: finding a list that the focus does not enter needs a second search, in both directions.
    - `[low]` `[reject]` Inside a list with few stops, ⇧Tab from a stop to one more than a page above leaves the list, so from row 40 it no longer reaches row 0 — true; ⇧Tab now starts at the last stop instead of the last built one, and the gap inside the list is older. Only Notifications can have such gaps. A fix must move the list away from under the focused row, more code than the case is worth.
    - `[medium]` `[patch]` A second ⇧Tab while the list is searched passes over the list — true, shown by a test. `_waiting` holds the control where the focus waits, and a second press there does nothing.
    - `[low]` `[reject]` A search that another focus change ends does not restore the offset — true; it needs a key or click within a few frames, and the list only stays scrolled.
    - `[false]` `[reject]` The jump to the end has no limit in a scroll view with more content after the list — the panels and the flyout have only `ListView`s, where the end of the scroll view is the end of the list.
    - `[low]` `[reject]` The search shows one page per frame — true; about 5 frames for 81 messages. Looking without drawing needs a layout of its own.
    - `[low]` `[reject]` A row that comes at the top during the search moves the last row to `last + 1` — true; it needs an event within one or two frames, and the focus then lands one row early.
    - `[low]` `[patch]` The doc of `tabWalk` says two frames are enough — it now names the exception.
    - `[low]` `[patch]` `source.limits.take(3)` would not see page after page being read — each case now compares all limits.
    - `[low]` `[patch]` The branch for a list that gets shorter has no test — new case "which gets shorter on the way to its end".
    - `[low]` `[reject]` The mixin's name covers only a row's buttons — its rows are controls that are not there yet too, and the doc says both.
    - `[low]` `[patch]` The new timeline test repeats the shell setup of the test above it — both use `pinTimeline`, which cleans up after a failure too.
  - Edge Case Hunter
    - `[low]` `[patch]` No built row has a stop: the list is skipped — as the first Blind Hunter row.
    - `[low]` `[reject]` ⇧Tab inside the list, the next stop beyond the built rows — as the second Blind Hunter row.
    - `[medium]` `[patch]` The last row is built but below the visible part: the focus lands off screen on a notification's button — true, shown by a test, and the same on the baseline. The list now goes to its end whenever it is not there, not only when its last row is not built.
    - `[medium]` `[patch]` A second ⇧Tab during the search — as the third Blind Hunter row.
    - `[low]` `[reject]` A row inserted at the top during the search — as the Blind Hunter row.
    - `[low]` `[reject]` The list goes during the search: the key press is lost — true; the panel's content must change within a few frames, and the next press works.
    - `[low]` `[patch]` Claim "when ⇧Tab enters such a list" does not hold without a built stop — as the first row.
    - `[false]` `[reject]` Claim "every lazy list of the flyout": the rail's group has no such step — needs a top bar without a Tab stop; the app always has the project capsule there.
  - Verification Gap
    - `[low]` `[patch]` ⇧Tab from the top bar into a long flyout list is not tested — new test in `list_rail_item_test.dart`.
    - `[low]` `[patch]` A list that gets shorter is not tested — the new timeline case.
    - `[low]` `[patch]` The focus moving elsewhere during the search is not tested — new test in `notifications_rail_item_test.dart`.
    - `[medium]` `[patch]` Other: a second ⇧Tab during the search — as the third Blind Hunter row.
  - Intent Alignment
    - `[false]` `[reject]` The last row at the key press is not the last one after the next page came — no defect: reading the whole operation log for one key press is not wanted; the contract says which row is meant.
    - `[low]` `[patch]` The step needs a stop among the built rows — as the first Blind Hunter row.
    - `[false]` `[reject]` Entry from the rail is unchanged — as the Edge Case Hunter row.
    - `[false]` `[reject]` The list jumps, the focus waits for some frames and the timeline reads a page — no defect: scrolling to the end does the same.
    - `[low]` `[patch]` Only the timeline and Notifications have a new test — the flyout test uses the Bookmarks list.
    - `[low]` `[patch]` No long-list test for the flyout — as the Verification Gap row.
    - `[low]` `[reject]` Every test starts at the top, none at another offset — true; the offset is only the limit of the search, which the case "at the top" reaches.
    - `[low]` `[reject]` A list without a built stop has no test — its behaviour did not change.
    - `[false]` `[reject]` The timeline tests call `model.loadMore()` directly — no defect: the list's own trigger calls the same method, and the limits show that it ran.
    - `[false]` `[reject]` The case "at the top" also passes on the old code — it guards the search upwards, and failed with that step taken back.
    - `[false]` `[reject]` The plan has no witnesses, outcomes or result yet — written at Finalize, as the workflow orders.

## Verification

**Commands:**
- `cargo make test-app test/features/shell test/features/bookmarks test/features/undo_timeline test/features/notifications test/features/graph/graph_inspector_test.dart test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: 0 changed

**Checks run** (the outcome after the review patches):
- `cargo make test-app` with the paths above -- 1274 passed, 0 failed (before the review patches: 1269 passed)
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --output=none --set-exit-if-changed app` -- 0 changed
- The running app was not walked. Nothing new is drawn; the tests press the keys in the real `FloatingShell`.
- No Rust file changed, so no cargo check applies. The full gate was not run (gate rule).

**Witnesses** (with the whole step into the list taken back, unless another step is named):
- `undo_timeline_rail_item_test.dart`, "⇧Tab from the edge into a list still at its top, …: the last row it had and has, in view":
  - "its rows of one height": Expected `undo-timeline-show-99`, Actual `undo-timeline-show-28`. The first version of this test ran red before the change, with 50 rows: Expected `…-49`, Actual `…-28`.
  - "its rows higher below, …": the same failure. With only the repeated jump to the end taken back: Actual `undo-timeline-show-55` or `-64` (this case and the one before).
  - "which gets a page more …": Actual `undo-timeline-show-28`. With only the limit to the row `last` taken back: Actual `undo-timeline-show-149`.
  - "which gets shorter …": Expected `undo-timeline-show-59`, Actual `undo-timeline-show-28`. With `_built` comparing with the old row count only: "pumpAndSettle timed out".
- `notifications_rail_item_test.dart`, "⇧Tab from the edge into a long list whose last button is … reaches that button, in view":
  - "in the middle, …": Expected `notification-fold-40`, Actual `notification-fold-0`, run red before the change.
  - "at the top": passes on the old code, where this button is the only one. With only the search upwards taken back: Expected `notification-fold-0`, Actual `panel-close`.
  - "built, but below the visible part": Expected bottom 887.0, Actual 1232.0.
- `notifications_rail_item_test.dart`, "⇧Tab pressed again while the list looks for its last button does not pass over the list", with only `_waiting` taken back: Expected `notification-fold-0`, Actual `panel-close`.
- `notifications_rail_item_test.dart`, "a control that takes the focus while the list looks for its last button keeps it", with only the check of `from.hasPrimaryFocus` taken back: Expected not `panel-edge`, Actual `panel-edge`.
- `list_rail_item_test.dart`, "⇧Tab from the top bar into a flyout with a long list still at its top reaches its last row": Expected `bookmark-row-delete-64`, Actual `bookmark-row-delete-31`.

## Auto Run Result

Status: built

**Items:**
1. Fixed (75d2b98a045196e525f3b1f7a4681d230031fb7e). The item was real: with the timeline just pinned, ⇧Tab from the edge landed on row 28 of 50.

**Summary:** ⇧Tab from a panel's resize edge into a list that is not at its end now moves the list to its end and focuses the last button there. The same holds for the flyout, entered from the top bar. Where the end of the list has no button, the list goes back up to the last one. A row that was built but below the visible part is now scrolled into view.

**Files changed:**
- `app/lib/src/features/shell/island_traversal_policy.dart` -- the step into a lazy list in `RevealedControlsTraversal`
- `app/test/features/undo_timeline/undo_timeline_rail_item_test.dart` -- four cases; `pinTimeline` shares the shell setup with the Tab walk
- `app/test/features/notifications/notifications_rail_item_test.dart` -- five cases for a list where few rows have a button
- `app/test/features/bookmarks/list_rail_item_test.dart` -- the long list in the flyout
- `app/test/helpers/tab_walk.dart` -- `pressTab`, and `tabTo` backwards

**Review findings:** 35 findings from four lenses: 4 medium, 23 low, 8 false. Nothing deferred.
- Patched, medium (2 entries): a second ⇧Tab during the search passed over the list; the focus landed below the visible part.
- Patched, low (6 entries): the doc comment on lists without a built button; the doc of `tabWalk`; the exact limits read; the shared setup; the test for a shorter list and for a focus taken elsewhere; the test for the flyout.
- Rejected, low: the gap inside a list with few buttons, the offset after an interrupted search, one page per frame, a row that comes at the top during the search, a list that goes during the search, the mixin's name, no test from another offset, no test for a list without a built button. The reasons are in the triage log.
- Rejected, false: the 8 rows marked so in the triage log, each with what disproves it.

**Follow-up review recommended:** false. Two medium entries were patched, each with a test seen failing; no unverified risk is left to name.

**Verification:** see "Checks run" and "Witnesses". The full gate is left to the story loop.

**Residual risks:**
- In a long Notifications list where few messages have a button, Tab and ⇧Tab still miss a button that is more than about a page away from the focused one, or from the visible part when no built message has a button. On the way back, ⇧Tab can therefore leave the list before it reaches the newest messages' buttons; Tab from the panel's header reaches those.
- The running app was not walked.
