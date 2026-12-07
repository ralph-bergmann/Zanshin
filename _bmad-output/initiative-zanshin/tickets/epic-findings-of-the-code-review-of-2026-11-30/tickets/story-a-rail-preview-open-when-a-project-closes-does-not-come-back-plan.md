---
title: 'A rail preview open when a project closes does not come back in the next one'
type: bugfix
ticket: '33'
created: '2026-12-04'
status: done
baseline_revision: '48aac61d170271472421c08767e53e0a19712cc7'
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
      A pin or an open flyout when a project closes or switches may carry over to the next project the way the rail
      preview did: the flyout's calm hold stays, and the flyout may show on the next project's item without a click.
    evidence: |-
      Reported by review, not reproduced; the story puts pinned panels and the flyout across a switch out of scope.
      `ShellController._pinnedId` and `_flyoutHold` are cleared only by `activate`, `unpin`, `closeFlyout` and the
      layout's room check, none of which a project close runs. A widget test that closes the project with the
      collapsed flyout open (a narrow window), checks `calm.held` with no project, opens a project and expects no
      flyout would settle it.
    location: >-
      app/lib/src/features/shell/shell_controller.dart (_pinnedId, _flyoutOpen, _flyoutHold)
    severity: medium (unverified)
    resolved: >-
      2026-12-07 — handed on: Story 14.61, item 3. Reproduced in the running app: the open flyout stays after a switch
      through File › Open Recent. A pin stays too, as part of the window's layout.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** After a project closes with the Bookmarks rail preview open, `ShellController.previewId` stays `bookmarks` and its calm hold stays (the rail button is unmounted under the pointer, so no `railExit` runs). The next opened project may show that preview without a hover. On a switch, the preview open at the switch carries over to the new project's item.

**Approach:** Reproduce first with widget tests in `app/test/features/home/home_page_test.dart`: (a) hover `rail-bookmarks` until the preview opens, close the project, move the mouse away, open a project, expect no `RailPreview`; (b) hover until open, move the mouse away, switch projects at once, expect no `RailPreview` in the new project. For each run that reproduces: `FloatingShell` closes the rail preview (`controller.closePreview()`, which also releases the calm hold) when `inspectorOwner` (the open `ProjectScope`) changes identity, in `_FloatingShellState.didUpdateWidget`; the `inspectorOwner` doc says so. A run that does not reproduce is recorded in `## Auto Run Result` with what was tried, and gets no fix.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Hovering a rail item in the next project opens its preview as before (criterion 4): a test hovers `rail-bookmarks` after the reopen and sees the preview.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Not in scope: the rail preview's look; its hover rules within one project; pinned panels and the flyout across a switch.

</intent-contract>

## Implementation Notes

Oneshot: the fix is a few lines in `app/lib/src/features/shell/floating_shell.dart` (`didUpdateWidget` closes the preview when `inspectorOwner` changes; the doc of `inspectorOwner`), plus the witnesses in `app/test/features/home/home_page_test.dart`. The 14.28 closing-run test "a switch to another project with the rail preview shown …" asserts the open preview carries over to the new project's item; criterion 3 asks for the opposite, so that expectation changes with the fix.

- Reproduced (criterion 1), both runs, in widget tests: after closing the project with the Bookmarks preview open, moving the pointer over the graph and opening `/r/jj`, the new project showed `RailPreview` at once. The close unmounts the rail button under the pointer; a `MouseRegion` that is unmounted calls no `onExit`, so `railExit` never ran and `previewId` stayed `bookmarks`, with its calm hold. On a switch with the pointer just leaving the rail, the new project showed the old preview id's item until the close wait (`delayCalloutOut`) ended; with the pointer still on the rail item, the preview stayed open on the new project's item (the 14.28 closing-run test pinned that).
- Fix: `_FloatingShellState.didUpdateWidget` calls `controller.closePreview()` when `inspectorOwner` changes identity (a switch, or a close, where it turns null). `closePreview` cancels the waits and releases the calm hold. Its notify marks only the shell's own `ListenableBuilder` (a descendant), the controller's only listener, so it is safe during the parent's build.
- The 14.28 closing-run test "a switch to another project with the rail preview shown …" now expects the preview to go at once (criterion 3), also with the pointer resting on the rail item; the new project's preview opens on the next hover (criterion 4).
- Files: `app/lib/src/features/shell/floating_shell.dart`, `app/test/features/home/home_page_test.dart`.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 15 findings — high 0, medium 1, low 9, false 2, maybe-false 3
- findings:
  - `[low]` `[patch]` (blind) the `inspectorOwner` doc says the next owner shows no preview "until a rail item is hovered", but a pointer resting on the rail item across a switch fires no new `onEnter` — doc reworded to "until the pointer enters a rail item"; the behaviour itself is what criterion 3 asks (no preview when the next project shows).
  - `[low]` `[patch]` (blind) a pending open (`_opening`, pointer on a rail item for less than `delayCallout`) has no witness across an owner change — the new shell test switches the owner mid-wait and expects no preview after the wait.
  - `[low]` `[patch]` (blind) why `closePreview()` may notify inside `didUpdateWidget` is only in the plan — one line added to the code comment: the controller's listeners all sit below the shell.
  - `[low]` `[patch]` (blind) the close run checks `previewId` and calm only after the next open — added both checks right after `closeProject`, while no project is open.
  - `[low]` `[reject]` (blind) a controller change in the same update closes only the new controller's preview — `HomePage` passes the stable `vm.shell`, so no caller swaps controllers; the fix adds a branch for a case nobody meets.
  - `[maybe-false]` `[defer]` (blind) a pin or the flyout may carry over a close the same way — excluded by the story (pinned panels and the flyout across a switch); deferred, medium (unverified), with the test that would settle it.
  - `[maybe-false]` `[reject]` (edge) after a switch with the pointer resting on a rail item, the preview stays closed until the pointer leaves and re-enters (rail `MouseRegion`s persist) — if true only low: criterion 3 asks for no preview when the next project shows, and a switch is started from the capsule menu, the Projects window or the menu bar, all of which take the pointer off the rail first; grouped with the doc row above.
  - `[maybe-false]` `[defer]` (edge) an owner change with the collapsed flyout open leaves `_flyoutHold` and may bring the flyout back on the next project — same entry as the blind pin/flyout row; deferred.
  - `[low]` `[reject]` (edge) `_view.shownPreview` keeps the old owner's rail item until the next preview — pre-existing (14.28 closing run rejected the same row): `_PreviewLayer` drops it at once because the new items are other objects; it retains one widget, no live resource, and clearing it adds owner bookkeeping for no observable effect.
  - `[medium]` `[patch]` (verification-gap) no test that a rebuild under the same owner keeps an open preview (a bookmark or tag refresh rebuilds `FloatingShell`) — the new shell test "a rail preview stays while the owner stays; a new owner closes it, its calm hold and a pending open" rebuilds under the same owner and expects the preview and `previewId == 'bookmarks'`.
  - `[low]` `[reject]` (intent) the trigger is `inspectorOwner`, not a project event — the doc now states that an owner change closes the preview, and `home_page.dart` passes the `ProjectScope`, one per open project; no caller changes the owner otherwise.
  - `[low]` `[reject]` (intent) the reproduction is recorded only in prose; no Witnesses list — plan text, no code defect; filled in under Verification.
  - `[low]` `[reject]` (intent) the switch run reproduces a weaker case (a preview lingering through its close wait) — recorded as such in Implementation Notes and the Auto Run Result; criterion 3 covers "closed or switched", and the pointer-on-item switch (the 14.28 test) kept the preview with no new hover.
  - `[false]` `[reject]` (intent) the diff overturns 14.28's pinned carry-over — criterion 3 asks exactly that ("a rail preview was open when its project closed or switched … the shell shows no rail preview"); the 14.28 closing run pinned what the code did, not a requirement.
  - `[false]` `[reject]` (intent) criterion 4 is not checked with the pointer staying on the item — criterion 4 is "the user hovers a rail item", which the test does by entering `rail-bookmarks` from the graph; the resting-pointer case is the edge row above.

## Verification

**Commands:**
- `cd app && flutter test test/features/home/home_page_test.dart` -- expected: all pass, the new witnesses among them
- `cd app && flutter test test/features/shell/` -- expected: all pass (hover rules within one project unchanged)
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `cd app && dart format --set-exit-if-changed lib test` -- expected: no change

**Verification notes.**

Criterion 1, both runs (widget tests in `app/test/features/home/home_page_test.dart`):
- Close: the Bookmarks preview open, `closeProject`, the pointer moved over the graph, `/r/jj` opened: reproduced, the new project showed `RailPreview` at once.
- Switch: the Bookmarks preview open, the pointer moved over the graph, `/r/jj` opened before the close wait ended: reproduced, the new project showed the preview until `delayCalloutOut` ran out. With the pointer still on the rail item (the 14.28 closing-run test), the preview stayed open on the new project's item.
- Running debug app (Marionette): not run. This unattended run may start no backgrounded process.

Witnesses (each seen failing without the change in `floating_shell.dart`, written test-first; run again red with the fix stashed after the review patches):
- `closing the project with the rail preview open: the next project shows no preview and holds no calm until a rail item is hovered` (home_page_test.dart): before the review patch, `Expected: no matching candidates / Actual: … Found 1 widget with type "RailPreview"` with reason "the next project shows no preview without a hover"; after it, `expect(controller().previewId, isNull, reason: 'closed with its project, not on the next open')` fails first.
- `a switch to another project with the rail preview open: …` (home_page_test.dart): `Found 1 widget with type "RailPreview"`, "the next project shows no preview without a hover".
- `a rail preview stays while the owner stays; a new owner closes it, its calm hold and a pending open` (floating_shell_test.dart): `expect(preview, findsNothing, reason: 'another owner: the preview closes')` fails. Its same-owner half guards the unchanged behaviour and passes either way; its pending-open half sits after the failing line, so it was not seen red on its own.
- The changed 14.28 closing-run test `a switch to another project with the rail preview shown …` also fails without the fix (`findsNothing` at line 453): it now expects the preview to go at once under the pointer.

Checks run:
- `flutter test test/features/home/home_page_test.dart` (app) — 49 passed before the review patches.
- `flutter test test/features/shell/` (app) — 132 passed before the review patches.
- `flutter test` on the other app tests that build the shell or the home page (catalogue smoke and windows, push sheet, undo timeline rail item, zanshin_app, project capsule, graph search field, view controls, minimap, list rail item) — 759 passed.
- After the review patches: `flutter test test/features/home/home_page_test.dart test/features/shell/` — 182 passed.
- `cargo make --allow-private test-dart-analyze` — 0 findings (before and after the patches).
- `cd app && dart format --set-exit-if-changed lib test` — 0 changed.
- No Rust, FFI or schema change: no cargo, codegen or parity checks apply. The full gate is the loop's.

## Auto Run Result

Status: built

**Summary.** The finding reproduces in widget tests. Closing a project with the Bookmarks preview open unmounts the rail button under the pointer; an unmounted `MouseRegion` sends no exit, so `previewId` stayed `bookmarks` with its calm hold, and the next opened project showed the preview without a hover. A switch carried the open preview over to the new project's item (until the close wait ended, or for as long as the pointer stayed on the item). Fix: `FloatingShell` closes the rail preview (`controller.closePreview()`: its waits, its calm hold) when `inspectorOwner`, the open `ProjectScope`, changes identity, which is every close and switch. Within one project nothing changes: a rebuild under the same owner keeps the preview, and the next hover opens it as before.

**Files changed.**
- `app/lib/src/features/shell/floating_shell.dart` — `didUpdateWidget` closes the preview on an owner change; the `inspectorOwner` doc says so.
- `app/test/features/home/home_page_test.dart` — the close and switch witnesses (no preview and no calm hold in the next project, a hover opens it again); the 14.28 closing-run switch case now expects the preview to go at once.
- `app/test/features/shell/floating_shell_test.dart` — the shell-level test: same owner keeps the preview, a new owner closes it, its calm hold and a pending open.

**Review.** 15 findings: 0 high, 1 medium, 9 low, 2 false, 3 maybe-false. Patched: 1 medium (a same-owner rebuild keeps the preview, in the new shell test) and 4 low (the doc wording, the pending-open case, the notify-safety comment, the close run's checks before the next open). Deferred: a pin or the flyout across a close (maybe-false, medium if true; out of this story's scope). Rejected, with reasons in the triage log: a controller swap in the same update (no caller does it), the resting pointer after a switch (criterion 3 asks for no preview; a switch takes the pointer off the rail), `shownPreview` retention (pre-existing, rejected in 14.28's closing run), the owner-as-trigger and weaker-switch-case notes, the plan-text row, and two false rows (14.28's carry-over and criterion 4, both as criterion 3 and 4 ask).

**Follow-up review recommended:** false. One medium entry was patched (a test, seen passing on the same-owner half and red on the new-owner half); no unverified risk from it can be named.

**Verification.** `flutter test` of home_page_test.dart and test/features/shell/ — 182 passed; the other shell-building app tests — 759 passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test` — 0 changed. No full gate (gate rule of this run).

**Residual risks.** The running app was not checked with Marionette (no backgrounded process in this run). A pointer resting on a rail item across a switch needs to leave and re-enter to open the preview. A pin or the flyout across a close is deferred.
