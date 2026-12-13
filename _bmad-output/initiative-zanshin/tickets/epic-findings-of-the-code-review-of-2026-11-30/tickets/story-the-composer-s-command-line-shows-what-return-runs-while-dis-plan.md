---
title: "The composer's command line shows what Return runs while Discard has the keyboard focus"
type: bugfix
ticket: '96'
created: '2026-12-13'
status: built
baseline_revision: 'c90c59efa4069cea57dd673704f50a0b9fa81c95'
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
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** ↩ runs the composer's gold button wherever the focus is, but while Discard has the keyboard focus the preview and the command line show `jj restore …`, which only Space runs. A keyboard user reads one command and gets another.

**Approach:** While a gold button shows, only the pointer on Discard switches the preview and the command line to the restore. While there is none (everything picked on another change than @), the keyboard focus on Discard still does, as today. The design system's composer text and kit say the same.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- The plan records what the command line showed with the keyboard focus on Discard before the change.
- The pointer on Discard shows the restore also while Discard has the keyboard focus; when the pointer leaves, the gold button's command is back.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Change what ↩ and Space do, the wording of the commands or the preview, or the preview that follows the highlighted row of the split button's menu.
- Publish the design system to claude.ai.

</intent-contract>

## Implementation Notes

Oneshot: the rule sits in one line of `_ComposerContent` and the controller's change check; the rest is tests, comments and the design system's text, well below 100 lines.

Reproduced first. With the keyboard focus on Discard and a file picked, the command line showed the restore: on another change `jj restore -c mmmmmmmm root-file:src/new.dart root-file:src/old.dart`, on @ `jj restore root-file:a.txt`, while ↩ runs Split.

- `_ComposerController.discardHot` takes `splitAll`: the hover counts always, the focus only without a run button. The controller now notifies when the hover or the focus changes, not only when "hot" changes: with the focus already on Discard, a pointer that comes or goes would otherwise not rebuild the composer.
- Without a run button there is no result preview, only the command line's place, where the hint gives way to the restore. So the preview rows "Keeps" and "Discarded" show for the pointer only, and their ARB descriptions say so.
- Discard's tooltip still names its `jj restore` on keyboard focus. That is the button's own description, not the composer's preview, and Space runs it.
- The kit's Discard no longer reacts to focus. With everything picked the kit always shows the hint, so the focus without a gold button has no effect there; its comment names the app's rule.
- The old test on the focused Discard asserted the restore on focus; it is now one test for what shows and one for what Space runs.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 24 findings — high 0, medium 0, low 21, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) the design system says the focus without a gold button switches the preview, but there is no preview then — true: `_ComposerResult` is built only under `!splitAll`. Kit README and the readme's entries now say that the restore takes the hint's place.
  - `[low]` `[patch]` (blind-hunter) `discardHot`'s doc makes the same claim — same entry; the doc says "the preview, where there is one".
  - `[low]` `[patch]` (blind-hunter) `discard`'s doc says a refusal keeps the button's preview, which does not show with the keyboard focus alone — true; it now says "whether it is hot". The second half, jj's error under a split command, does not happen: a refused Discard is toasted and leaves `composerError` null.
  - `[low]` `[reject]` (blind-hunter) only the tooltip tells a keyboard user what Space does, and no test covers it on focus — that is Ralph's decision of 2026-12-12. The tooltip's command is asserted in the pointer test of Discard, and that a `ZsTooltip` shows on focus belongs to its own package.
  - `[low]` `[patch]` (blind-hunter) everything picked on @ with the focus on Discard is untested — true, and the boundary between the two rules; added to the @ test: the line shows `jj commit`.
  - `[low]` `[patch]` (blind-hunter) the @ test compares only the command's start — it now compares the line before and after the focus. The pointer on @ has a test of its own, so it is not repeated there.
  - `[low]` `[reject]` (blind-hunter) the bookmark chips are not tested with the focus — they read the same `hot` value as the row labels, which the new tests assert.
  - `[low]` `[reject]` (blind-hunter) a pick of single parts is not tested with the focus — the rule does not look at the pick's kind; the `-i` commands have their own tests.
  - `[low]` `[patch]` (blind-hunter) the kit's comment is wrong for its "every change is picked" row, which keeps the hint — the comment now says so.
  - `[low]` `[patch]` (blind-hunter) the new readme entry stood before one of 2026-12-12 — moved to the end.
  - `[low]` `[patch]` (blind-hunter) the entry of 2026-11-28 was rewritten — the old words are back, with a short pointer to the new rule.
  - `[low]` `[patch]` (blind-hunter) "show what ↩ runs" is wrong in Details and with the button off — the kit README says "what the gold button runs".
  - `[low]` `[patch]` (blind-hunter) the composer is told of focus changes that show nothing new, and the code does not say why — the reason stands at `_told` now. The extra rebuild on a Tab is not worth a guard.
  - `[low]` `[reject]` (edge-case-hunter) in the kit Enter on a focused Discard clicks it while the split shows — true in the browser: the kit has no default button. It is a mock-up that only drops the picks; giving it the key rule adds code for no user. Its comment and README say "in the app".
  - `[low]` `[patch]` (edge-case-hunter) the design system names a preview without a gold button — same entry as the first row.
  - `[low]` `[patch]` (verification-gap) the design system names a preview without a gold button — same entry as the first row.
  - `[low]` `[patch]` (verification-gap) the readme's date order — same entry as above.
  - `[low]` `[patch]` (intent-alignment) R18-5 names the preview, and the texts disagree about it — same entry as the first row. "As today" settles the requirement: there is no preview in that state.
  - `[low]` `[patch]` (intent-alignment) the kit describes the rule without a gold button but does not do it — same entry as the kit's comment, which says that the kit keeps the hint.
  - `[false]` `[reject]` (intent-alignment) a gold button that shows but is off runs nothing on ↩ — the requirement says "a gold button shows", and the composer shows that button's command in this state with any other focus too.
  - `[false]` `[reject]` (intent-alignment) Discard's tooltip names the restore on focus — the requirements name the preview and the command line; the tooltip describes the button itself, and Space runs that.
  - `[low]` `[patch]` (intent-alignment) no display test for Commit with the focus on Discard — same entry as everything picked on @.
  - `[false]` `[reject]` (intent-alignment) the test without a gold button reaches its state in another order than the story — it also leaves Discard with Tab and comes back with ⇧Tab while everything is picked, which is the story's order.
  - `[low]` `[reject]` (intent-alignment) Tab and hover were not checked in the running app — true; Marionette can do neither here. The widget tests send real Tab and mouse events, and the story records the Tab to Discard in the app before this change.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- expected: all pass
- `cargo make test-app test/l10n` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --output=none --set-exit-if-changed` on the touched Dart files -- expected: no changes
- The design system's `bundle_check.js` on the preview server -- expected: `differing 0, stale hashes 0`

**Manual checks (if no CLI):**
- Catalogue through Marionette, use case `graph/inspector/wide`: pick a file, focus on Discard: the command line shows the split or commit.

**Witnesses** (all in `graph_inspector_test.dart`, group `the composer (Story 10.25)`; red with the keyboard focus counting as before, all else in place):
- `keyboard focus on Discard keeps the Split ↩ runs shown; only the pointer on it shows the restore`: `Expected: 'jj split -r mmmmmmmm -m '…' root-file:src/new.dart root-file:src/old.dart'`, `Actual: 'jj restore -c mmmmmmmm root-file:src/new.dart root-file:src/old.dart'`.
- `keyboard focus on Discard of @ keeps the Split shown, and the Commit once everything is picked`: `Expected: 'jj split -r wwwwwwww -m '' root-file:a.txt'`, `Actual: 'jj restore root-file:a.txt'`.
- `without a run button the keyboard focus on Discard shows its restore; Tab away shows the hint`: its last step (a file goes again, the run button is back) gave `Expected: a string starting with 'jj split -r mmmmmmmm '`, `Actual: 'jj restore -c mmmmmmmm root-file:src/a.dart'`. The steps before it are guards: the restore on focus without a run button is as before.

`Space on the focused Discard of another change runs -c with the rename source` is a guard, the second half of the old test.

**Checks run:**
- `cargo make test-app` on `graph_inspector_test.dart`, `graph_real_repo_test.dart`, `unsaved_drafts_leave_test.dart`, `test/l10n` and `test/architecture`: 411 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --output=none --set-exit-if-changed` on the touched Dart files: no changes.
- `flutter gen-l10n` in `app/` after the ARB edit; its output is in the diff.
- `bundle_check.js` on the design system's preview: `ui_kits/desktop/inspector.jsx` identical, `differing 0, stale hashes 0`.
- Catalogue (`flutter run -d macos -t widgetbook/main.dart`, `graph/inspector/wide`): one file picked and the focus on Discard (ring and tooltip show): the rows read Rest / Selected and the line `jj split -r srkvzmop …`. Everything picked and ⇧Tab from Cancel to Discard: the hint gives way to `jj restore -c srkvzmop …` in red. For the first state the focus was set through the VM service, because a Tab sent by Marionette does not leave a text field. The hover was not checked there (Marionette cannot hover); the widget tests cover it.
- After the review patches: the three witnesses red again with the rule taken back, then the same `test-app` run: 411 passed. `test-dart-analyze`: 0 findings. `dart format`: no changes. `bundle_check.js`: `differing 0, stale hashes 0`. `flutter test test/design` in `packages/zanshin_ui`, which reads the design system: 81 passed.
- Not run: the full gate (gate rule).

## Auto Run Result

Status: built

**Summary.** While the composer shows a gold button, the keyboard focus on Discard no longer switches the preview and the command line: they keep showing the Commit or Split that ↩ runs. The pointer on Discard still shows the restore, also while Discard has the focus, and leaving it brings the gold button's command back. With everything picked on another change than @ there is no gold button, and the focus on Discard shows `jj restore …` as before.

**What it showed before:** `jj restore …`, with "This change keeps" or "Keeps" and "Discarded", while ↩ ran Split.

**Files changed:**
- `app/lib/src/features/graph/graph_inspector.dart`: the rule (`discardHot`), the controller tells the composer of hover and focus changes separately, doc comments.
- `app/test/features/graph/graph_inspector_test.dart`: three new tests; the old focus test keeps its Space half.
- `app/lib/l10n/app_en.arb`, `app/lib/l10n/app_localizations.dart`: descriptions of five strings; no wording in the app changed.
- `_bmad-output/implementation-artifacts/design_system/`: `readme.md`, `ui_kits/desktop/README.md`, `ui_kits/desktop/inspector.jsx`, `_ds_bundle.js`. Not published to claude.ai.

**Review.** 24 findings from four lenses.
- Patched, 8 entries (all low): the preview that does not exist without a gold button, in the design system and in a doc comment; the doc on a refused Discard; the @ test's comparison and its Commit case; the kit's comment; the readme's date order; the readme's entry of 2026-11-28; the kit README's "what ↩ runs"; the reason at `_told`.
- Deferred: none.
- Rejected, 8 findings: the tooltip as the only cue for Space (Ralph's decision); the chips and a pick of single parts with the focus (the same value, already asserted); Enter in the kit (a mock-up without a default button); a gold button that is off (the requirement says "shows"); the tooltip on focus (not the preview); the order in one test (it covers the story's order too); Tab and hover in the running app (widget tests cover them).

**Follow-up review recommended:** no. Patched entries: high 0, medium 0, low 8.

**Verification.** See Checks run above: the targeted tests, the analyze step, the format check and the bundle check pass; both focus states were seen in the catalogue.

**Residual risks:**
- The full gate has not run; the story loop runs it at its end.
- The pointer on Discard was shown in widget tests only, not in the running app.
