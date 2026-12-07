---
title: 'Story 14.28 closing run: the stale notice and the rail preview after a project switch'
type: bugfix
ticket: ''
created: '2026-12-04'
status: built
baseline_revision: '56974a39080064993566ee7d271920e3eb7962ca'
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
      After closing the project with the rail preview open, ShellController.previewId stays set, so the next opened project may show that preview without a hover.
    evidence: |-
      Seen in a probe during this run: after closeProject with the Bookmarks preview open, previewId was still 'bookmarks' (its calm hold stays too); _PreviewLayer is not built while the rail is empty, and with a new project's rail the same id resolves again. Not reproduced. A widget test that closes with the preview open, opens a project and expects no RailPreview would settle it.
    location: >-
      app/lib/src/features/shell/shell_controller.dart (previewId, _showPreview)
    severity: medium (unverified)
    resolved: >-
      2026-12-07 — fixed (Story 14.33).
---

<intent-contract>

## Intent

**Problem:** Story 14.28's review asked whether the floating shell's other slots kept for an exit, the stale or out-of-date notice (`_Chrome`, `shownStale`) and the rail preview (`_PreviewLayer`, `shownPreview`), rebuild against the old project's disposed models after a project switch or close, as the inspector did before commit 56974a39. It was not reproduced.

**Approach:** Settle item 1 with widget tests in `app/test/features/home/home_page_test.dart` that open a project, show the out-of-date notice, the stale notice or the rail preview, then switch projects from the capsule menu or close the project, and play the exits through. If a test fails, reuse `FloatingShell.inspectorOwner` to drop that slot at once under another owner (as `keepInspector` does); if all pass, reject the item with the reason and keep the tests as regression guards.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Never change Story 14.28's code beyond what item 1 needs; no work outside item 1.

</intent-contract>

## Implementation Notes

Oneshot: one item, a few widget tests and at most a few lines in `floating_shell.dart`.

Reading before the tests: `_PreviewLayer` shows the kept item only while `items.contains(shown)`; `ShellRailItem` has no `==`, and `_ProjectShell` builds new rail items on every build, so an item from the old project is never contained in the new list. `shownStale` is kept as a widget; the `StaleNotice` variant holds plain values, the out-of-date variant a `ListenableBuilder` on the old `scope.sync`.

Outcome: the defect does not exist; item 1 is rejected and nothing in `app/lib` changed. Eight widget tests in `app/test/features/home/home_page_test.dart` (`… with the <slot> shown throws nothing, also through its exit`) open `/r/jj`, then `/r/zanshin`, show the out-of-date notice (a `WatchErrorEvent`), the stale notice (a stale reload), the open rail preview (mouse hover on `rail-bookmarks`) or the closing rail preview (hover, then away for `delayCalloutOut`), then switch from the capsule menu or close the project and pump through `durExitLg`. All pass. A probe confirmed each test reaches the kept-slot path: after the switch or close the old notice is still on screen (now an assertion), the open preview switches to the new project's item (`previewId` stays `bookmarks`), and the closing preview is gone.

Why there is no defect:
- Stale notice: `_FadeMotion` wraps the kept notice in `IgnorePointer(ignoring: closing)` and an `AnimatedBuilder` with the notice as its cached `child`, so the exit never rebuilds it. `StaleNotice` holds only plain values. The out-of-date notice's `ListenableBuilder` is subscribed to the old `SyncModel`; a disposed notifier never notifies, `removeListener` on unmount is allowed after dispose, and its builder reads only `SyncModel.reloading`, a plain field.
- Rail preview: `_PreviewLayer` shows the kept item only while `items.contains(shown)`. `ShellRailItem` has no `==` and `_ProjectShell` builds new items on every build, so the old project's item drops at once on a switch (no exit plays); on close the rail is empty and `_PreviewLayer` is not built. While the preview is open across a switch, `controller.previewId` resolves to the new project's item, so it shows the new models.

Files touched: `app/test/features/home/home_page_test.dart` only (the eight regression tests, five imports).

Seen while testing, outside item 1 and not changed: after closing the project with the preview open, `ShellController.previewId` stays `bookmarks` (and its calm hold stays), so the next opened project may show the Bookmarks preview without a hover. Not reproduced; deferred in the frontmatter.

Review patches (see the triage log): the tests now switch with `session.open('/r/jj')` (the capsule menu's own call, `openRecentProject`) so a fading preview's 120 ms exit still plays when the old scope goes; they assert the switch or close landed, what each slot shows right after it (a notice kept for its exit; an open preview on the new project's item; an old preview gone at once) and that the slot is gone after the exits; the "closing rail preview" case is now "fading rail preview" and asserts `previewId` is null before the switch; the test names say what is checked.

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 18 findings — high 0, medium 0, low 11, false 6, maybe-false 1
- findings:
  - `[low]` `[patch]` Blind: the rail-preview cases assert nothing after the switch or close — added: an open preview shows an item of the new rail list (`same`), an old preview is gone at once, and the end state after the exits.
  - `[low]` `[patch]` Blind: nothing checks the exit finishes — added `expect(slot, stillOpen ? findsOneWidget : findsNothing)` after the exits.
  - `[low]` `[patch]` Blind: the closing-preview case does not prove the preview is closing — added `expect(controller.previewId, isNull)` before the switch.
  - `[maybe-false]` `[defer]` Blind: `previewId` stays set after closing with the preview open, so the next project may show the preview unhovered — pre-existing, outside item 1; a test that closes with the preview open, reopens a project and expects no `RailPreview` would settle it. Deferred (medium, unverified).
  - `[low]` `[patch]` Blind: the close path never checks the close happened — added `expect(session.current, isNull)`, and `capsuleName('jj')` after a switch.
  - `[low]` `[reject]` Blind: cases picked by strings, `default:` hides typos — no defect: a typo in the four literals shows in the test name and the `slot` switch; an enum or record adds structure for four fixed cases.
  - `[low]` `[patch]` Blind: test names say "also through its exit" where no exit plays — renamed to "… throws nothing; a notice stays for its exit, a preview of the old project goes at once", and "closing rail preview" to "fading rail preview".
  - `[low]` `[reject]` Blind: `source` capture depends on build order — the out-of-date case fails its `expect` and the stale case its `settle` if the order changes, so a regression cannot pass silently; keying by path needs the repo's path from `ProjectRepo`, more code for a misleading failure reason only.
  - `[false]` `[reject]` Blind: no regression test for the out-of-date notice after `SyncModel.dispose()` — a disposed `ChangeNotifier` cannot notify (`notifyListeners` asserts not disposed), so the kept `ListenableBuilder` has no rebuild trigger to test.
  - `[false]` `[reject]` Intent: the rebuild path is argued, not exercised — no code path rebuilds the kept notice during its exit: `_FadeMotion` caches it as the `AnimatedBuilder` child, the widget instance is identical, and an inherited change rebuilds `GraphOutOfDateNotice`'s own element, not the `ListenableBuilder` builder that reads `scope.sync`.
  - `[low]` `[patch]` Intent: the preview tests do not prove they reach the kept-slot path — same root as the first row; the new assertions pin the identity drop (`findsNothing` at once for the fading preview after a switch).
  - `[false]` `[reject]` Intent: the notice tests pin a UX choice (the old notice fades over the new project) — this is the shell's existing exit behaviour, not new; the assertion proves the test reaches the kept slot, and the intent asked to reuse the owner only for a real defect.
  - `[low]` `[patch]` Edge: no assertion that the old notice or preview left the tree — same root as row 2.
  - `[low]` `[patch]` Edge: the kept-notice check runs without confirming the swap — same root as row 5.
  - `[false]` `[reject]` Edge: the hovering mouse reopens jj's preview at once, leaving the old preview's fate unverified — after the switch the preview shown is checked to be an item of the new rail list (`same`), which is the intended result for an open preview.
  - `[false]` `[reject]` Edge (claim): rail-preview rows play no exit after switch or close, so the title overstates — true of the code, and the plan says so; the renamed tests now assert "goes at once".
  - `[low]` `[patch]` Verification-gap other: the closing-preview switch variant's exit (120 ms) ends before the capsule-menu switch disposes the old scope — the switch is now `session.open('/r/jj')` right after the fade starts, so the exit is still playing when the scope goes.
  - `[false]` `[reject]` Verification-gap other: `shownStale` and `shownPreview` keep the old project's widgets after the exit — pre-existing and harmless: they are unmounted after the exit, retain one widget each until the next notice or preview, and a disposed notifier holds no live resources; clearing them adds owner bookkeeping for no observable effect.

## Verification

**Witnesses:** none. This run changes no behaviour: it adds regression tests only, and they passed on the unchanged code.

**Checks run:**
- `cd app && flutter test test/features/home/home_page_test.dart --plain-name "throws nothing, also through its exit"` -- 8 passed (an earlier run failed on test setup: the stale notice needed `settle` for the reload in the fake zone; fixed in the test).
- After the review patches: `cd app && flutter test test/features/home/home_page_test.dart --plain-name "a preview of the old project goes at once"` -- 8 passed (one compile error first: `ShellRailItem` not imported in the test; inlined instead).
- `cd app && flutter test test/features/home/home_page_test.dart` -- 47 passed.
- `cargo make --allow-private test-dart-analyze` -- first run 1 finding (`directives_ordering`, the new `gestures` import), fixed; then 0 findings.
- `cd app && dart format --set-exit-if-changed lib test` -- 0 changed.
- `floating_shell_test.dart` not run: `floating_shell.dart` did not change.

**Commands:**
- `cd app && flutter test test/features/home/home_page_test.dart` -- expected: all pass
- `cd app && flutter test test/features/shell/floating_shell_test.dart` -- expected: all pass (only when `floating_shell.dart` changes)
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cd app && dart format --set-exit-if-changed lib test` -- expected: no changes

## Auto Run Result

Status: built

Items:
1. Rejected: no defect. A project switch or close with the out-of-date notice, the stale notice, the open rail preview or a fading rail preview on screen throws nothing, through all exits. The kept notice is never rebuilt during its exit (`_FadeMotion` caches it as its `AnimatedBuilder` child), and the disposed `SyncModel` it listens to cannot notify. The old project's preview item drops at once, because `_PreviewLayer` keeps it only while `items.contains(shown)` and the rail items are new objects with identity equality. The `inspectorOwner` gate is not needed for these slots. Eight widget tests in `app/test/features/home/home_page_test.dart` stay as regression guards.

Summary: tests only; no production code changed, so there are no witnesses (no behaviour change).

Files changed:
- `app/test/features/home/home_page_test.dart`: eight widget tests (four slot states, switch or close) and their imports.
- `_bmad-output/initiative-zanshin/plan-14-28-closing-run.md`: this plan.

Review: 18 findings. 9 low patched (test assertions, the switch path, names), 1 maybe-false deferred (`previewId` survives a close with the preview open; medium, unverified), 2 low rejected (string-picked cases; build-order source capture), 6 false rejected; reasons in the triage log.

Follow-up review recommended: false (patched: high 0, medium 0, low 9).

Verification: `flutter test test/features/home/home_page_test.dart` 47 passed; `cargo make --allow-private test-dart-analyze` 0 findings; `dart format --set-exit-if-changed lib test` 0 changed. No full gate (gate rule of this run).

Residual risks: the deferred `previewId` observation above.
