---
title: "Story 14.64 closing run: the Squash button's chevron gives one shared reason once"
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: 'e5353ea80f844b2461e99b2cb8b9680a53bc7c0a'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.64 deferred one item. (1) When jj refuses Squash and Absorb with the same text, the chevron of the inspector's Squash button says that text twice, in its tooltip and to VoiceOver.

**Approach:** (1) When both reasons are the same text, the chevron gives it once. Two different reasons stay as they are: Squash's, then Absorb's, each on its own line.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.64's code only as far as the item needs.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change the label's reason, the menu rows, or the reason shown while another action runs.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change is one expression in `_SquashButton` (`app/lib/src/features/graph/graph_inspector.dart`) and its tests.
- **The item is real:** `menuDisabledReason` joins both reasons without comparing them. The test "Squash and Absorb: both parts of the Squash button say its words" in `app/test/features/graph/graph_inspector_test.dart` even expects the doubled text.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 8 findings — high 0, medium 0, low 5, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The title of the test for a shared reason does not say that the reason comes once — the title now ends in "say its words once". A further case with a plain refusal would run the same expression and was not added.
  - `[low]` `[patch]` (blind-hunter) "both rows off" reads the widget's property, so no test reads two different reasons at the control — it now reads the chevron's VoiceOver hint.
  - `[low]` `[reject]` (blind-hunter) Two different reasons do not say which verb each belongs to — true and older than this change. The item covers only the repeated text, and a prefix needs new strings and a branch.
  - `[false]` `[reject]` (blind-hunter) The assertions of the shared-reason test were reordered without need — the hint comes first so that the test fails at the control without the fix (see Witnesses).
  - `[low]` `[reject]` (intent-alignment) No test hovers the chevron and reads its tooltip — `ZsControlCore` gives the same `disabledReason` to the hint and to its `ZsTooltip`, so the tooltip cannot differ from the hint that the test reads.
  - `[low]` `[patch]` (intent-alignment) The text of two different reasons is read from the property — the same entry as "both rows off" above.
  - `[false]` `[reject]` (intent-alignment) The same refusal of both verbs comes from a stand-in — the worker previews each verb on its own (`change_actions` in `crates/zanshin-jj/src/drop_actions.rs`), so nothing keeps the two texts apart. What jj refuses did not change.
  - `[false]` `[reject]` (intent-alignment) Texts that only overlap still repeat the shared part — the item names "the same text".

## Verification

**Commands:**
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: 0 changed

**Checks run (2026-12-08), repeated after the review's patches:**
- `cargo make test-app test/features/graph/graph_inspector_test.dart`: 298 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed
- Not run: the full gate and coverage (gate rule), the Rust checks and the parity oracle (no Rust and no jj verb changed), the running app

**Witnesses:**
- "Squash and Absorb: both parts of the Squash button say its words once": without the change it failed at `expect(tester.getSemantics(_part('inspector-squash-button-more')).hint, wideJjErrorSpoken, …)`; the hint held the sentence twice, on two lines. It ran under its old title, without "once". The first red run, before the change, failed the same way at `menuDisabledReason`.
- No witness: "both rows off: the chevron is off too, with both reasons" guards two different reasons, which did not change.

## Auto Run Result

Status: built

**Items**
1. Fixed (b23909c8). When jj refuses Squash and Absorb with the same text, the chevron gives it once, in its tooltip and to VoiceOver. Two different reasons still show one per line, Squash's first.

**Files changed**
- `app/lib/src/features/graph/graph_inspector.dart` -- `_SquashButton` joins a set of the two reasons
- `app/test/features/graph/graph_inspector_test.dart` -- the shared reason once, two different reasons both, each read from the chevron's VoiceOver hint

**Review:** 8 findings from four lenses; the edge-case and verification-gap lenses had none. Two entries patched, both `low` and in the tests only. Nothing deferred. Five findings rejected:
- Two different reasons do not name their verb: older than this change and outside the item.
- The reordered assertions: intended, so that the test fails at the control.
- No hover test of the tooltip: the tooltip and the hint get the same string.
- The refusals come from a stand-in: what jj refuses did not change.
- Overlapping texts: the item names only the same text.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 2).

**Verification:** the targeted checks above, all passed.

**Residual risks:** none known. The change was not looked at in the running app.
