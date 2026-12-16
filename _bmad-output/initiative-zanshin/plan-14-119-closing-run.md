---
title: 'Story 14.119 closing run: "Copied" shows only under the id that was copied'
type: bugfix
ticket: ''
created: '2026-12-16'
status: built
baseline_revision: '4a876ad25716836f6ff78e23a3635f21f3ad5d8e'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      In the Configurations window "Copied" stays on the Copy link after the command beside it has changed.
    evidence: |-
      Read in the code, not seen: _copy() sets _copied to true, and only its timer (1.2 seconds) sets it back.
      The link shows "Copied" whenever _copied is set, whatever command stands beside it. Copy the command, then
      select another configuration or edit a rule within that time: the link still says "Copied", while the
      clipboard holds the old command. Older than this run. Keeping the copied command instead of the flag and
      comparing it with the command shown would fix it. Needs no product decision.
    location: >-
      app/lib/src/features/graph/revset_configs/revset_configs_window.dart, _copy and _CountRow
    severity: low
    resolved: >-
      2026-12-16 — handed on (Ralph): Bug 14.121, item 2.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.119 deferred. In the inspector's header "Copied" shows for 1.3 seconds under the id that was clicked. When the user selects another change in that time, the bubble stays and stands under the new change's id, while the clipboard holds the old one.

**Approach:** "Copied" shows only while its `CopyId` shows the id that was copied. It is gone in the same frame in which another id takes the place, and it does not appear when the clipboard answers after that. The fix is in `CopyId`, so the header and the peeks both have it.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: any other item than this one; a key per id on the header's `CopyId`s (an id that changes would lose the focus); publishing to claude.ai (Ralph's, after the loop).

</intent-contract>

## Implementation Notes

Oneshot: one field, one condition and one small method in `copy_id.dart`, three widget tests, one sentence and one dated line in the design system's text.

- Item 1 verified by reading: both header ids have constant keys, so `_CopyIdState` and its bubble live on when the selection changes, and nothing compares the copied id with the shown one. The same holds for a clipboard answer that arrives after the change: `copy()` checks only `_disposed`.
- The controller keeps the copied id (`copiedId`), and the bubble is built only while the widget shows that id. The obvious fix, `copied.hide()` in `didUpdateWidget`, does not work: `OverlayPortalController.hide()` asserts that no build runs.
- A first version had only this condition. "Copied" then came back when the user returned to the copied change within the 1.3 seconds. The review showed that this can be wrong, as the header has two ids: copy the change id of A, select B, copy the commit id of B, return to A. The clipboard holds B's commit id, and "Copied" stood under A's change id. `didUpdateWidget` now ends the bubble for good when the full id changes. It also stops the timer, which opened the tooltips' warm window with no bubble on screen.
- The condition is still needed: a clipboard answer that arrives after the change sets `copiedId` to the old id.
- "Copied" is still announced in that case. The copy went through, and Story 14.119 does the same when a peek closed before the answer.
- The refused copy's popover is not touched: it shows the full id it is about.
- Files: `copy_id.dart`, `graph_inspector_test.dart`; design system text in `CopyId.prompt.md` and a dated line in `readme.md` (nothing to bundle).

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass
- verdicts: 29 findings — high 0, medium 0, low 26, false 3, maybe-false 0
- findings:
  - Blind hunter:
    - `[low]` `[patch]` The late-answer test is called "says nothing", but "Copied" is announced — true. The test has a new name and asserts the announcement.
    - `[low]` `[patch]` The late-answer test also passes when the tap or the selection does nothing — true. It now asserts that the header shows the other change and that the copy went through after the answer.
    - `[low]` `[patch]` The bubble that comes back has no test — it does not come back any more, and a test says so.
    - `[low]` `[patch]` "The clipboard holds that id" is wrong when the other id was copied in between — real, seen in a test. The bubble now ends for good. The same finding's second example, two bubbles after a click on both ids, is as before: each tells that its click worked.
    - `[low]` `[patch]` The timer of a hidden bubble opens the tooltips' warm window — real, seen in a test. The timer stops with the bubble.
    - `[low]` `[reject]` The diff header's path can show "Copied" under another file when the clipboard answers late — true by reading, and older than this run. The clipboard answers within milliseconds, so nobody selects another file before it, and a guard would add state.
    - `[low]` `[patch]` The dated line in `readme.md` states a rule that `CopyId.jsx` does not have — true. It now says "in the app" and why the kit needs no such rule: its inspector has a key per change (`ui_kits/desktop/app.jsx:586`).
    - `[low]` `[reject]` No test shows the fix in a peek — true. The rule is inside `CopyId`, which the header tests run through; a peek test would run the same lines.
    - `[low]` `[patch]` No test for an id that changes while the selection stays — test added; the dated line names the case.
    - `[false]` `[reject]` The plan has no witnesses and results — about the plan file; they are written at Finalize.
    - `[low]` `[patch]` The code does not say why it does not hide the overlay — the comment on `idChanged` says it now.
  - Edge case hunter:
    - `[low]` `[patch]` The warm window starts with no bubble closing — the blind hunter's fifth finding.
    - `[low]` `[patch]` "Copied" comes back under A's change id while the clipboard holds B's commit id — the blind hunter's fourth finding.
    - `[low]` `[patch]` The announcement is sent after the id changed, and the test's title hides it — the blind hunter's first finding. The announcement stays, see the Implementation Notes.
  - Verification gaps:
    - `[low]` `[patch]` No test reloads the graph while "Copied" shows; a fix that compares more than the full id would take it away under an id that did not change — test added, seen failing with such a fix.
    - `[low]` `[patch]` Other finding: the warm window — the blind hunter's fifth finding.
    - `[low]` `[patch]` Other finding: the test's title — the blind hunter's first finding.
    - `[false]` `[reject]` Other finding: the plan has no witnesses yet — about the plan file; written at Finalize.
    - `[low]` `[defer]` Other finding: in the Configurations window "Copied" stays on the Copy link after the command beside it changed — real by reading, older than this run, and the intent limits the run to its item.
  - Intent alignment:
    - `[low]` `[patch]` The bubble is hidden, not ended — the blind hunter's fourth finding.
    - `[low]` `[patch]` The warm window still starts — the blind hunter's fifth finding.
    - `[low]` `[patch]` The announcement is not tied to the id, and the test's title says otherwise — the blind hunter's first finding.
    - `[low]` `[reject]` The refused copy's popover does not follow the id — true and right: it shows the full id it is about.
    - `[low]` `[reject]` The tests select the other change through the model, not with a click on a card — true. The control of this defect is the id, which the tests tap and read; the tests around them select in the same way.
    - `[low]` `[reject]` The tests do not assert what the clipboard holds — true. `a click copies the full commit id and "Copied" shows briefly; the change id copies too` does, and the change does not touch what is copied.
    - `[low]` `[patch]` No test for an id that changes without a selection — the blind hunter's ninth finding.
    - `[low]` `[reject]` No new peek test — the blind hunter's eighth finding.
    - `[low]` `[patch]` The design system's two texts differ — the blind hunter's seventh finding.
    - `[false]` `[reject]` No results, witnesses and `## Auto Run Result` yet — about the plan file; written at Finalize.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- expected: pass
- `cargo make test-app test/features/graph` -- expected: pass (the peeks use the same widget)
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed --line-length 120` on the changed Dart files -- expected: nothing changed
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` -- expected: pass (the design system's text changed)

**Witnesses:**

All in `app/test/features/graph/graph_inspector_test.dart`, group "copying an id". The first two run once for the change id (`inspector-id`) and once for the commit id (`inspector-commit-id`). These two were written and seen failing before the change; the review then gave them other names and more assertions. All three were seen failing in their final form with `copy_id.dart` taken back for one run. The failure is the same each time: `Expected: no matching candidates`, `Actual: … <Found 1 widget with widget matching predicate: [ZsTooltipBubble…`.

- `"Copied" under inspector-id goes for good when another change is selected`, and the same for `inspector-commit-id`: the bubble stood under the other change's id ("its id was not copied").
- `"Copied" does not show under inspector-id when the clipboard answers after another change was selected`, and the same for `inspector-commit-id`.
- `an operation that rewrites the shown change within the time leaves "Copied" under the change id, and takes it from the commit id`: the bubble stood under the new commit id. This test was written in the review, after the change; its red run is the one with the change taken back.

Two more assertions of the first test were seen failing against a half-done fix:

- Back to the copied change, with only the condition in place: the same failure, "the clipboard can hold another id by now".
- The tooltips' warm window, with the timer still running: `Expected: false`, `Actual: <true>`, "no bubble left when its time was over".

Guard against a wrong fix: the rewrite test keeps "Copied" under the change id, whose unique prefix grows in the same operation. With the bubble ended on every update of the widget it failed: `Expected: exactly one matching candidate`, `Actual: … <Found 0 widgets`.

The stand-ins needed no correction: the clipboard that answers late is the helper Story 14.119 uses for the peeks.

**Results** (with the final code):

- `cargo make test-app test/features/graph`: 1993 passed, `graph_inspector_test.dart` among them
- `cargo make test-app test/widgetbook`: 684 passed (the catalogue shows the header and the peeks)
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed --line-length 120` on the two changed Dart files: 0 changed
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui`: 2 passed
- Not run: the full gate, by the gate rule; Rust checks and the parity oracle, because no Rust file and no jj verb changed; the app itself, so the header was checked by widget tests only.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`c98567072c292e62637e2d510425f2bbe5301073`): "Copied" goes from an id in the inspector's header in the same frame in which another id takes the place.

**Summary:** The fault was there as described. `CopyId` now remembers which full id "Copied" is about and ends the bubble when the full id changes: after another change is selected, and when an operation gives the shown change a new commit id. The bubble does not come back when the user returns to the copied change, and it does not show when the clipboard answers after the change. It stays when the id stays, also when its unique prefix grows. The peeks use the same widget and have the same rule.

**Files changed:**
- `app/lib/src/features/graph/copy_id.dart` -- the copied id, and the end of the bubble when the id changes.
- `app/test/features/graph/graph_inspector_test.dart` -- another change selected, a late clipboard answer, a rewritten change.
- `_bmad-output/implementation-artifacts/design_system/components/graph/CopyId.prompt.md` and `readme.md` -- the rule and its dated line.

**Review:** four lenses, 29 findings, all low or false. Patched: 19 findings in seven entries: the bubble that came back under a wrong id, the warm window without a bubble, the misleading name of a test, a test that could pass without testing anything, the test for a rewritten change, the design system's dated line and one comment. Deferred: one, low. Rejected: nine, each with its reason in the Review Triage Log: the diff header's late answer, no test in a peek (2), the popover, the selection through the model, the clipboard's text not asserted again, and the plan file's state (3). Follow-up review recommended: false (patched entries: high 0, medium 0, low 7).

**Deferred findings:** one, and it needs no decision from Ralph. In the Configurations window "Copied" stays on the Copy link for up to 1.2 seconds after the command beside it changed (low, older than this run).

**Residual risk:** when the clipboard answers only after another change was selected, the tooltips' warm window still opens 1.3 seconds later, so the next tooltip shows without its delay once. The clipboard answers within milliseconds, so this got no extra code. The design system's change is in the repo only; publishing it is Ralph's.
