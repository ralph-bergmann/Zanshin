---
title: 'Story 14.51 closing run: toasts show the whole of a jj warning and of a failed update-stale, and the docs drop the root-merge refusal'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: 'bca7c195e137adebd39525db5cc5573f286fecdc'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [multiple-goals, oversized]
deferred:
  - summary: >-
      The toasts of a failed fetch, push and Track cut an error without a line break that is wider than the toast, and
      nothing shows the rest.
    evidence: |-
      `_fetchFailedEntry` sets a tooltip only for hints or a line break in jj's text, `_pushFailedEntry` and the Track
      error of `home_page_view_model.dart` only for a line break. A long error of one line ends in an ellipsis and has no
      tooltip. Older than this change, and none of this run's items names these toasts. The graph's refusals and the
      failed update-stale show such an error on up to 12 lines. No decision is needed from Ralph.
    location: >-
      app/lib/src/features/sync/sync_model.dart (_fetchFailedEntry, _pushFailedEntry);
      app/lib/src/features/home/home_page_view_model.dart (_track)
    severity: medium
    resolved: >-
      2026-12-07 — covered (Story 14.54): the toast still cuts the line, but the list behind the bell shows the whole text.
---

<intent-contract>

## Intent

**Problem:** Story 14.51 deferred four items.
1. A jj warning without a line break that is wider than the graph's toast is cut, and nothing shows the rest (`graph_toasts.dart`: `_warningsEntry`, `_staleResultEntry`, `_successLines` give 12 lines only to a text with a line break).
2. The toast of a failed update-stale shows one line of jj's error and none of its hints (`_staleFailureEntry`).
3. The toasts of fetch, push and opening a project show only the first line of a jj warning of several lines (`sync_model.dart` `_fetchedEntry`, `_pushedEntry`; `open_report_toast.dart`).
4. Several docs still say that the Git backend refuses a merge with the root commit among its parents. Since jj 0.47 the backend leaves the root out of the merge's parents. Check whether code for that refusal is left in duplicate and revert.

**Approach:**
1. A toast with jj's warnings shows up to 12 lines, also when no warning has a line break. The boundary of Story 14.51 stays: a success text without a line break keeps its one line. So a success toast whose own text does not fit on one line keeps one line as today, and its one-line warning stays cut there.
2. The failed update-stale shows jj's error and its hints as a refusal does: hints one per line, an error of several lines in mono, up to 12 lines. Its lead-in, Retry and tone stay.
3. Fetch, push and the open toast follow the same line rule as the graph's success toasts, with warnings of several lines in mono. The open toast keeps its tooltip.
4. The docs say what jj 0.48 does. The FFI docs are regenerated into the header and the Dart bindings.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

The one line of a success text without a line break, the toast's width, the limit of 12 lines and when a toast hides (Story 14.54) do not change. Story 14.51's code changes only as far as an item needs. The failure toasts of fetch and push keep their tooltip. Design-system changes go to the repo files only; nothing is published (Ralph, 2026-12-02). No Rust behaviour changes.

</intent-contract>

## Implementation Notes

Oneshot: about 60 lines of Dart in five files, the rest tests, docs and generated text.

Planning notes:
- All four items are real in the current code.
- The boundary and item 1 meet in a success toast: `maxLines: 12` for every toast with a warning would also wrap a success text wider than the toast, and show the lines of an Undo's command. So `ZsToast` gets an optional `lead`, the start of its message that must fit on one line: `maxLines` counts only when the lead fits, measured at the width the text gets. `graph_inspector.dart` measures text the same way.
- The line rule moves into `shell_toasts.dart`, because four callers outside the graph's file need it. `monoLines` goes: every caller now wants it.
- Item 4: no code for the refusal is left in `duplicate.rs` or `revert.rs`. `rebase.rs` maps `BackendError::Unsupported` to `jj.invalid_input`, as the CLI does (`command_error.rs:474` @ v0.48.0); that mapping is not about root merges and stays, its example goes.

Implementation:
- `toastLines(text, warnings)` in `shell_toasts.dart` gives `maxLines` and `lead`; the graph's success and stale-recovery toasts, fetch, push and the open toast use it. The warnings toast of a silent verb has no text, so it takes the 12 lines directly.
- A success text with a warning of several lines may still wrap, as Story 14.51 left it.
- The shared rule also shows a one-line warning wider than the toast whole in the fetch, push and open toasts. Item 3 names only warnings of several lines; a second rule for these toasts would add code.
- Two stale test comments with item 4's claim went too (`tests/it/duplicate.rs`, the oracle's `scenarios.rs`).
- The catalogue's failure sample shows jj's error of two lines and its hint.
- The shapes (short and wide warning, conflict list, wide success text, open toast with an untracked bookmark) were looked at as an image of a temporary widget test in the real fonts.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 27 findings — high 0, medium 7, low 17, false 3, maybe-false 0 (the intent-alignment lens's divergences are counted as findings)
- findings:
  - `[medium]` `[patch]` (blind-hunter) a one-line warning behind a success text that is too wide shows nowhere. — Real: these toasts have no tooltip, so item 1's "nothing shows the rest" still held there. Patched inside `ZsToast`: when the lead does not fit, the toast's tooltip says the whole message; the one line stays, as the boundary asks.
  - `[low]` `[reject]` (blind-hunter) tall staying toasts can exceed half the window and paint unclipped over the stack's header. — Takes three staying toasts of many lines each; graph toasts could already do it. Story 14.54's ticket holds this in its notes and replaces the stack. The fix adds a layout rule to the host.
  - `[low]` `[reject]` (blind-hunter) " · " joins the next clause to the last line of a warning of several lines. — The clause has its own colour and font; a second separator rule is more than the items need.
  - `[low]` `[reject]` (blind-hunter) a 12-line warning pushes "isn't tracked" out of the open toast. — Takes a conflict list of about 12 paths at a conversion; the tooltip and the Track button's tooltip still say it.
  - `[low]` `[patch]` (blind-hunter) warnings beyond 12 lines are cut, and `Toast.prompt.md` says "whole". — The limit of 12 is the intent's boundary, and Story 14.54's list shows the rest. Patched the sentence: "up to the 12 lines".
  - `[low]` `[reject]` (blind-hunter) the open toast's tooltip is not in mono. — Older than this change; that tooltip also holds the app's own sentences, and the toast itself now lines the columns up.
  - `[medium]` `[defer]` (blind-hunter) the failure toasts of fetch, push and Track cut a wide error of one line. — Read in the code; older than this change and named by no item. In `deferred:`.
  - `[medium]` `[patch]` (blind-hunter) the wide one-line warning is untested for fetch, push and open. — Patched with the verification-gap rows below; fetch has its own test too.
  - `[low]` `[reject]` (blind-hunter) `_fitsOneLine` leaves out bold text and the locale. — Only a success text within a few pixels of the toast's width could be judged wrongly, and the result is a second line, not a lost text.
  - `[low]` `[reject]` (blind-hunter) nothing asserts that `lead` starts `message`; `toastLines` returns a lead without warnings. — `toastLines` is the only source of leads, and `maxLines: 1` makes it unused, as the field's docs say.
  - `[low]` `[patch]` (blind-hunter) the design system's component cannot measure the lead. — Patched the sentence: such a toast takes no `multiline`.
  - `[low]` `[patch]` (blind-hunter) the catalogue's warned sample still shows one line. — Patched: it has jj's whole identity warning and the 12 lines.
  - `[false]` `[reject]` (blind-hunter) the FFI docs of rebase lose a refusal that still exists. — In jj 0.48 no backend refuses a commit as unsupported: `Unsupported` comes only from the copy-tracking methods (git_backend.rs:1188-1200, simple_backend.rs:251-263).
  - `[low]` `[patch]` (blind-hunter) `ffi-abi.md`'s revert section says "at v0.46.0" and now differs from it. — Patched: the write step says what changed with jj 0.47.
  - `[low]` `[reject]` (edge-case-hunter) two or three tall toasts exceed half the window. — Same as the second blind-hunter row.
  - `[low]` `[reject]` (edge-case-hunter) warnings beyond 12 lines have no tooltip. — Same as the fifth blind-hunter row: the limit must not change, and Story 14.54's list shows the rest.
  - `[medium]` `[patch]` (verification-gap) no push test holds the one line of a success text that is too wide. — Patched: `sync_model_test` "a pushed toast shows a wide warning of one line whole; names wider than the toast keep it on one line".
  - `[medium]` `[patch]` (verification-gap) no test shows the open toast paint a long one-line warning; its stand-in is shorter than the worker's text. — Patched: the test of a creation's warnings uses the worker's text (warning.rs:504-507) and checks the painted lines.
  - `[medium]` `[patch]` (verification-gap) a failed update-stale with a wide error of one line and no hints is untested. — Patched: a test of its own in `graph_toasts_test`.
  - `[low]` `[reject]` (verification-gap, other) the stack's height. — Same as the second blind-hunter row.
  - `[medium]` `[patch]` (intent-alignment 1) item 1's symptom remains behind a success text that is too wide. — Same patch as the first blind-hunter row.
  - `[low]` `[patch]` (intent-alignment 2) the docs of `rebase_is_no_op` still hold item 4's claim. — Patched: the sentence is gone.
  - `[false]` `[reject]` (intent-alignment 3) the rebase docs speak of a refusal "as unsupported" that no Git write gives. — They describe the mapping the code has, which is the CLI's (command_error.rs:474 @ v0.48.0); item 4 is about root merges.
  - `[low]` `[reject]` (intent-alignment 4) the toasts of a silent verb, a stale recovery, fetch, push and open are tested on stand-ins. — The defect is in the toast, which the tests read as painted; the stand-ins carry the worker's texts. A wide warning and a failed update-stale also run on the real worker.
  - `[low]` `[reject]` (intent-alignment 5a) a failed update-stale also gets `_refusal`'s sentence for `jj.change_not_found`. — It replaces a bare id with a sentence; sharing the function is the smaller change.
  - `[low]` `[reject]` (intent-alignment 5b) `ZsToast` gains a public parameter. — Item 1 and its boundary meet inside the toast's layout, which only the toast knows.
  - `[false]` `[reject]` (intent-alignment 5c) `_successEntry` inlines two local variables that no item needs. — The analyzer's limit of 50 lines for a function needs it once the line rule is in.

## Verification

**Commands:**
- `cargo make test-app "test/features/graph/graph_toasts_test.dart;test/features/graph/graph_real_repo_test.dart;test/features/sync;test/features/home;test/features/shell;test/widgetbook"` -- expected: all pass
- `cd packages/zanshin_ui && flutter test` -- expected: all pass
- `cargo make codegen` -- expected: only the changed docs differ
- `cargo test -p zanshin-ffi --test it ffi_abi_doc_sync::`, `cargo test -p zanshin-jj --test it duplicate::`, `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make --allow-private test-dart-analyze`, `test-ui-analyze`, `test-core-analyze` -- expected: no findings
- `dart format --output=none --set-exit-if-changed` in each touched Dart package -- expected: exit 0

**Checks run (final tree unless noted):**
- `cargo make test-app "test/features/graph/graph_toasts_test.dart;test/features/graph/graph_real_repo_test.dart;test/features/sync;test/features/home;test/features/shell;test/widgetbook"` -- 1009 passed. With `graph_card_menu_test.dart` and `test/l10n` too, before the last split of a widget in `zs_toast.dart`: 1083 passed.
- `flutter test` in `packages/zanshin_ui` -- 579 passed; `zs_toast_test.dart` again after its hover check was added: 15 passed.
- `cargo make --allow-private test-dart-analyze`, `test-ui-analyze`, `test-core-analyze` -- 0 findings each (five findings along the way, fixed).
- `dart format` in `app`, `packages/zanshin_ui`, `packages/zanshin_core` -- 0 changed.
- `cargo make codegen` -- only the changed docs differ in `zanshin_ffi.h` and `bindings.dart`.
- `cargo fmt --all --check` -- clean. `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` -- clean.
- `cargo test -p zanshin-jj --test it -- duplicate:: revert::` -- 37 passed, the written root merges among them. `cargo test -p zanshin-ffi --test it ffi_abi_doc_sync::` -- 17 passed. `cargo test -p zanshin-parity --test oracle` -- 631 passed.
- The full gate, coverage and the rest of the app's suite were not run (gate rule). `packages/zanshin_core`'s tests were not run: only doc comments changed there.

**Witnesses** (each seen failing without the change; "painted" is `didExceedMaxLines` in `expectToastLinesPainted`: `Expected: false  Actual: <true>`):
- Item 1, `graph_real_repo_test` "a tag on @ paints the whole of jj's one-line warning that @ became immutable" -- painted.
- Item 1, `graph_toasts_test` "a success toast shows the whole of a warning without a line break that is wider than the toast", "the toast of a silent verb shows the whole of a warning wider than the toast", "a stale recovery shows the whole of a warning wider than the toast" -- painted, each.
- Item 1, the boundary: `graph_toasts_test` "a success text wider than the toast stays on one line, with a warning of one line too" (`Expected: true  Actual: <false>`) and "an Undo of a command with a message of several lines shows one, with a warning of one line too" (`Expected: <36>  Actual: <52.0>`), with the check of the lead taken back for the run.
- Item 1, `zs_toast_test` "a toast with a lead wraps while the lead fits on one line; when it does not, the toast keeps one line and its tooltip says the whole message" -- `Expected: true  Actual: <false>` without the check of the lead; `Bad state: No element` without the tooltip.
- Item 2, `graph_real_repo_test` "a failed update-stale paints every line of jj's error and its hint" -- `Expected: a string starting with 'Check the config file: '  Actual: 'Caused by: must start with a number'`.
- Item 2, `graph_toasts_test` "a failed update-stale shows jj's error, several lines of it in mono, and its hints, one per line" -- the message without the hint; "a failed update-stale shows the whole of jj's error without a line break that is wider than the toast" -- painted.
- Item 3, `sync_model_test` "a fetched toast paints every line of jj's conflict list, the list in mono", "a fetched toast shows a warning of one line that is wider than the toast whole", "a pushed toast paints every line of a jj warning of several lines, in mono", "a pushed toast shows a wide warning of one line whole; names wider than the toast keep it on one line" -- painted, each.
- Item 3, `home_page_test` "the open toast paints every line of a jj warning of several lines, also before an untracked bookmark's clause" and "a creation's warnings show as the toast "Opened ‹name›" with a warn clause, reported once" -- painted, each.
- Item 4 changes no behaviour: docs and comments only.

## Auto Run Result

Status: built

**Items:**
1. Fixed (86a37847dbfa77fb154ad29f10673ada1258c790). A graph toast with jj's warnings shows them on up to 12 lines, also when a warning has no line break. A success text that alone is wider than the toast, or an Undo of a command with several lines, keeps the toast on one line, as the boundary asks; a one-line warning behind it shows in the toast's tooltip.
2. Fixed (86a37847dbfa77fb154ad29f10673ada1258c790). The toast of a failed update-stale shows jj's whole error and its hints on up to 12 lines, an error of several lines in mono. Retry stays.
3. Fixed (86a37847dbfa77fb154ad29f10673ada1258c790). The toasts of fetch, push and opening a project follow the graph's rule and show every line of a warning, up to 12, in mono when it has several. A wide warning of one line shows whole there too.
4. Fixed (86a37847dbfa77fb154ad29f10673ada1258c790). The docs no longer claim the refusal, the docs of `rebase_is_no_op` and two test comments included. No code for it is left in `duplicate.rs` or `revert.rs`. `rebase.rs` keeps its mapping of `BackendError::Unsupported`, which is the CLI's and not about root merges.

**Files changed:**
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- `ZsToast.lead`, the start of the message that keeps to one line.
- `app/lib/src/features/shell/shell_toasts.dart` -- `toastLines` and `toastMostLines`, the shared line rule; warnings of several lines always in mono.
- `app/lib/src/features/graph/graph_toasts.dart`, `app/lib/src/features/sync/sync_model.dart`, `app/lib/src/features/home/open_report_toast.dart` -- use it; the failed update-stale says jj's error and hints.
- `app/test/features/{graph/graph_toasts_test,graph/graph_real_repo_test,sync/sync_model_test,home/home_page_test}.dart`, `packages/zanshin_ui/test/controls/zs_toast_test.dart` -- the witnesses above.
- `app/widgetbook/folders/graph.dart` -- the samples of a warned toast and a failed update-stale.
- `crates/zanshin-jj/src/{repo,rebase,duplicate,revert}.rs`, `crates/zanshin-ffi/src/{repo,rebase,revert,metaedit_duplicate_fix}.rs`, `zanshin_ffi.h`, `bindings.dart`, `repo_handle.dart`, `docs/rust-error-codes.md`, `docs/ffi-abi.md`, two test comments -- item 4.
- Design system, repo files only: `Toast.prompt.md`, `Toast.d.ts`, `feedback.card.html`, `readme.md`. Not published.

**Review:** 27 findings. Patched: the tooltip behind a success text that is too wide (medium), missing tests for push, fetch and open (medium) and for a wide error of a failed update-stale (medium), and five low ones (the `rebase_is_no_op` docs, the revert section of `ffi-abi.md`, two design-system sentences, the catalogue sample). Deferred: 1 (the failure toasts of fetch, push and Track). Rejected: the rest, 3 of them false, each with its reason in the Review Triage Log.

**Follow-up review recommended:** false (patched: high 0, medium 3, low 5). Two of the three medium patches are tests of code that was already right, and the third, the tooltip, has a test that hovers the toast; no unverified risk can be named.

**Residual risks:**
- Warnings of more than 12 lines are still cut: the limit must not change. Story 14.54's list will show the rest.
- Three staying toasts of many lines can be higher than half the window, now also with fetch, push and open toasts. Story 14.54's ticket has this in its notes.
- The toasts were looked at as a rendered image, not in the running app; the design system's card was not rendered.
