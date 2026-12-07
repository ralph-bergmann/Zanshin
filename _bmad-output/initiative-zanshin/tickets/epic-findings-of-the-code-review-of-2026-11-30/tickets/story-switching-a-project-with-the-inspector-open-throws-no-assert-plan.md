---
title: 'Switching a project with the inspector open throws no assertion'
type: bugfix
ticket: '28'
created: '2026-12-04'
status: done
baseline_revision: 'd396eeb573c6610a9cff6fcc4258ef791856717f'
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
      Running-app check for Ralph (criteria 1 and 5): in the debug app with Marionette, open the inspector on a change,
      switch projects from the capsule menu once with a fetch running and once without, close the window; each time
      `get_runtime_errors` must be empty and no error box may show.
    evidence: |-
      This unattended run may start no backgrounded process (no `flutter run`), so the app runs were not done. The
      widget tests reproduced the defect without the fix and pass with it (see Witnesses).
    location: >-
      app/lib/src/features/shell/floating_shell.dart
    severity: medium
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): with and without a fetch running and after closing
      the window, get_runtime_errors was empty and no error box showed.
  - summary: >-
      Check whether the shell's other slots kept for an exit (the stale or out-of-date notice, the rail preview) rebuild
      against the old project's disposed models after a switch, as the inspector did.
    evidence: |-
      Reported by review, not reproduced. `shownStale` and `shownPreview` are kept for their exits like the inspector
      was; the out-of-date notice listens to `scope.sync` (project_graph_host.dart:129-131). A widget test that switches
      with the stale notice shown, and one with the rail preview open, would settle it.
    location: >-
      app/lib/src/features/shell/floating_shell.dart (_Chrome, shownStale; _PreviewLayer, shownPreview)
    severity: medium (unverified)
    resolved: >-
      2026-12-04 — rejected (plan-14-28-closing-run, tests in commit b2750f88): no defect; the notices keep a cached child that never rebuilds, and the rail preview drops the old item at once; eight switch and close tests pass on the unchanged code.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** A project switch (and a close) disposes the old `ProjectScope` at once, but the floating shell keeps the old `GraphInspector` mounted to play its exit. During that exit the inspector rebuilds against the disposed models: "A GraphContent was used after being disposed", then `'_dependents.isEmpty': is not true`, and the inspector area shows an error box. Reproduced in a widget test, with and without a fetch running.

**Approach:** The shell keeps the last inspector for its exit only while the object its models belong to stays: `FloatingShell` gets an `inspectorOwner` (the project window passes the open `ProjectScope`); when the owner changes while no inspector is offered, the kept inspector goes at once, without its exit, as the old graph does.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Not in scope: release builds; the network waits of closing and switching (14.3); what the inspector shows for the new project after the switch must not change.

</intent-contract>

## Implementation Notes

Oneshot: the fix is a few lines in `app/lib/src/features/shell/floating_shell.dart` (a new optional `inspectorOwner`, checked where `_Chrome` keeps the last inspector) and one argument in `app/lib/src/features/home/home_page.dart`, plus the witness in `app/test/features/home/home_page_test.dart` (switch from the capsule menu's Recent row with the inspector open, once with a fetch held open, then the window's tree torn down).

- Reproduced (criterion 1, widget test): the first error is "A GraphContent was used after being disposed" (`_ParentLink`, graph_inspector.dart:3743), thrown while the kept inspector rebuilds after `ProjectGraphHostViewModel._drop` disposed the old scope; `'_dependents.isEmpty': is not true` follows in the `TweenAnimationBuilder` of `ZsPresence` and in `_FocusInheritedScope`, and again when the tree is torn down. The ticket's hypothesis (an inherited scope keyed by the repository) was not the cause.
- `_Chrome.build` grew past the 50-line lint limit, so the keep rule lives in `_ShellView.keepInspector` (a `void` method; returning the widget trips `avoid_returning_widgets`).
- A project close takes the same branch (the owner turns null), so the inspector also goes at once with its graph when the project closes; within one project the exit plays as before.
- Review patches: the dropped owner is cleared too (it kept the disposed scope reachable); the `inspectorOwner` doc says it is compared by identity; a shell test with a real owner, a close-project test, and the fetch gate completed in a tear-down.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 23 findings — high 0, medium 8, low 9, false 4, maybe-false 2
- findings:
  - `[medium]` `[defer]` (intent) the running-app runs of criteria 1 and 5 (Marionette, `get_runtime_errors`) are not done — this run may start no backgrounded process; deferred for Ralph.
  - `[low]` `[reject]` (intent) no Witnesses record in the plan — plan text only, no code defect; filled in under Verification.
  - `[medium]` `[patch]` (intent) criterion 4 is checked only by tearing the tree down, not through the app's close — grouped with the close-project gap; added "closing the project with the inspector open throws nothing; the inspector goes with the graph", which is the path the window's close button runs (`closeProject`).
  - `[medium]` `[patch]` (intent) project close untested — same patch as above.
  - `[medium]` `[patch]` (intent) no shell-level test of the owner branch — added "the exit plays while the inspector's owner stays; under a new owner it goes at once" in floating_shell_test.dart with `_Rig.inspectorOwner`.
  - `[low]` `[reject]` (intent) the old inspector now leaves without its exit on a switch — the old graph switches at once too, and its exit cannot play once its models are disposed; the intent bounds only what the new project's inspector shows.
  - `[false]` `[reject]` (intent) what the new project's inspector shows is not checked — a new scope's `GraphViewModel` starts with `_selected` null (graph_view_model.dart:190), so the new project offers no inspector in the switch frame; a later selection comes under the same owner and is shown as before.
  - `[low]` `[reject]` (intent) the error box is checked only in the widget test — the app check is the deferred Marionette run.
  - `[medium]` `[patch]` (verification-gap) exit within one project untested with a non-null owner — the new shell test checks the inspector is kept at 90 ms and gone after the fade under the same owner.
  - `[medium]` `[patch]` (verification-gap) closing the project with the inspector open untested — the close-project test above.
  - `[low]` `[reject]` (verification-gap) the plan lacks Witnesses and outcomes — plan text only; filled in.
  - `[maybe-false]` `[defer]` (blind) the shell's other kept slots (stale notice, preview, panels) may rebuild against the disposed scope after a switch — not reproduced here; if true medium; deferred with the tests that would settle it. Rail panels are rebuilt from the new scope's items (same ids), so they are not kept.
  - `[medium]` `[patch]` (blind) the close path has no witness — the close-project test above.
  - `[medium]` `[patch]` (blind) no shell-level test for `inspectorOwner` — the new shell test (same owner keeps the exit; another owner drops it at once). Its third case (a new owner offering an inspector) is `false`: see the new-project row above.
  - `[low]` `[patch]` (blind) `shownInspectorOwner` keeps the disposed scope alive after the drop — cleared in the same branch.
  - `[low]` `[patch]` (blind) the `inspectorOwner` doc leaves out identity and the "only while no inspector is offered" condition — doc rewritten.
  - `[low]` `[reject]` (blind) the plan's Verification lacks Witnesses — plan text only; filled in.
  - `[low]` `[patch]` (blind) the test's cleanup: the fetch gate is never completed — completed in a tear-down. Disposing the semantics handle in a tear-down was tried and fails: flutter_test checks the handles before tear-downs run, so `handle.dispose()` stays at the end.
  - `[false]` `[reject]` (blind) "also after the window closes" has no assertion after the teardown — flutter_test fails the test on any exception the teardown throws; the red run showed exactly that at the `pumpWidget(const SizedBox())` line.
  - `[low]` `[patch]` (edge) the owner is retained after the drop — same fix as the blind row.
  - `[maybe-false]` `[defer]` (edge) `shownStale` is not checked against the owner — grouped with the blind row on the other kept slots; deferred.
  - `[false]` `[reject]` (edge) a new owner offering an inspector in the same frame reuses the old element — a new scope starts with no selection (graph_view_model.dart:190), so no inspector is offered in the switch frame; before this change the same replacement happened anyway.
  - `[false]` `[reject]` (edge) no Witnesses and outcomes in the plan — plan text, not code; filled in under Verification.

## Verification

**Commands:**
- `cd app && flutter test test/features/home/home_page_test.dart` -- expected: all pass, the two new switch tests among them
- `cd app && flutter test test/features/shell/` -- expected: all pass (the inspector exit within a project unchanged)
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib app/test` -- expected: no change

**Verification notes.**

Criterion 1, the switch as Ralph met it:
- Widget test, no fetch: reproduced. "A GraphContent was used after being disposed", then `'_dependents.isEmpty': is not true` (twice in the switch, once when the tree is torn down); the inspector area built Flutter's error widget.
- Widget test, a fetch running (held open by `FakeRemoteSync.fetchGate`): reproduced the same way.
- Running debug app (Marionette): not run. This unattended run may start no backgrounded process; deferred for Ralph.

Witnesses (each seen failing without its change):
- `a switch from the capsule menu with the inspector open throws nothing, also after the window closes (no fetch)` and `(… a fetch running)` (app/test/features/home/home_page_test.dart): before the fix, 11 exceptions per run, among them "A GraphContent was used after being disposed." and `'_dependents.isEmpty': is not true.`; red again with only `inspectorOwner: scope` taken back (4 × `_dependents.isEmpty`, 2 × used after disposed).
- `closing the project with the inspector open throws nothing; the inspector goes with the graph` (home_page_test.dart), with the owner check in `keepInspector` taken back: `Expected: no matching candidates / Actual: … Found 1 widget with type "GraphInspector"`, and "A GraphContent was used after being disposed.".
- `the exit plays while the inspector's owner stays; under a new owner it goes at once` (app/test/features/shell/floating_shell_test.dart), with the owner check taken back: `Expected: no matching candidates / Actual: … Found 1 widget with key [<'inspector'>]`. Its same-owner half guards the unchanged exit and passes either way.

Checks run:
- `flutter test test/features/home/ test/features/shell/` (app) — 180 passed.
- `flutter test` on every app test file that builds `FloatingShell`, plus test/app/zanshin_app_test.dart — 887 passed (before the review patches, which touched only tests and two lines of the shell).
- `flutter test test/features/home/home_page_test.dart test/features/shell/floating_shell_test.dart` after the review patches — 70 passed; home_page_test.dart alone after the last edit — 39 passed.
- `cargo make --allow-private test-dart-analyze` — 0 findings (first runs found `avoid_long_functions`, `avoid_returning_widgets` and `specify_nonobvious_local_variable_types`; fixed).
- `dart format --set-exit-if-changed` on the four touched Dart files — no change.
- No Rust, FFI or schema change: no cargo, codegen or parity checks apply. The full gate is the loop's.

## Auto Run Result

Status: built

**Summary.** The finding reproduces in a widget test, with and without a fetch running. A project switch disposes the old `ProjectScope` at once, while the floating shell kept the old `GraphInspector` mounted to play its exit; the kept inspector rebuilt against disposed models, which threw "A GraphContent was used after being disposed" and then `'_dependents.isEmpty'`, and showed the error box, also once more when the window's tree was torn down. Fix: `FloatingShell.inspectorOwner` (the project window passes the open scope). The shell keeps the last inspector for its exit only while its owner stays; under another owner (a switch, or a close, where the owner turns null) it goes at once with its graph. Within one project the exit plays as before.

**Files changed.**
- `app/lib/src/features/shell/floating_shell.dart` — `inspectorOwner`, and `_ShellView.keepInspector`, which keeps the last inspector only under the same owner.
- `app/lib/src/features/home/home_page.dart` — passes the open `ProjectScope` as the inspector's owner.
- `app/test/features/home/home_page_test.dart` — the switch witnesses (no fetch, a fetch running, then the tree torn down) and the close-project witness.
- `app/test/features/shell/floating_shell_test.dart` — `_Rig.inspectorOwner` and the owner test.

**Review.** 23 findings: 0 high, 8 medium, 9 low, 4 false, 2 maybe-false. Patched: 2 medium entries (a close-project witness; a shell test with a real owner) and 3 low (the dropped owner is cleared, the `inspectorOwner` doc, the fetch gate completed in a tear-down). Deferred: the Marionette run (medium) and the other kept slots of the shell (maybe-false, medium if true). Rejected, with reasons in the triage log: the plan-text rows (Witnesses now filled in), the missing exit on a switch (the old graph switches at once too, and the exit cannot play over disposed models), the error box checked only in the widget test (the app check is deferred), the takeException assertion (flutter_test already fails on a teardown exception), and the new-owner-with-an-inspector case (a new scope starts with no selection).

**Follow-up review recommended:** false. Two medium entries were patched, but both are tests seen red and green in this run; no unverified risk from them can be named.

**Residual risks.** The running app was not checked (deferred). The stale notice and the rail preview are kept for their exits the same way and were not tested across a switch (deferred).
