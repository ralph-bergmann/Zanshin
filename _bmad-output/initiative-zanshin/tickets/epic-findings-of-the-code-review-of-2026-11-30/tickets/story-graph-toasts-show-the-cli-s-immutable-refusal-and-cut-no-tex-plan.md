---
title: "Graph toasts show the CLI's immutable refusal and cut no text"
type: bugfix
ticket: '51'
created: '2026-12-06'
status: built
baseline_revision: '7146cc192dfc1f28a02087907a4bab186aa44092'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred:
  - summary: >-
      A jj warning without a line break that is wider than the graph's toast is cut, and nothing shows the rest.
    evidence: |-
      `_warningsEntry`, `_staleResultEntry` and `_successLines` give 12 lines only to a text with a line break.
      The warnings toast of a silent verb (edit, describe, new) holds nothing but jj's warnings, so a long one ends in an ellipsis.
      As before this story; Story 14.54's list would show the whole text.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart, _warningsEntry, _staleResultEntry, _successLines
    severity: medium
    resolved: >-
      2026-12-06 — fixed (plan-14-51-closing-run, commit 86a37847): a toast with jj's warnings shows up to 12 lines; behind
      a success text that is too wide, the tooltip says the whole message.
  - summary: >-
      The toast of a failed update-stale shows one line of jj's error and none of its hints.
    evidence: |-
      `_staleFailureEntry` puts `failure.context ?? failure.code` into a toast with the default `maxLines: 1`.
      An error of several lines, or one wider than the toast, is cut.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart, _staleFailureEntry
    severity: medium
    resolved: >-
      2026-12-06 — fixed (plan-14-51-closing-run, commit 86a37847): the toast shows jj's error and its hints on up to 12
      lines.
  - summary: >-
      The toasts of fetch, push and opening a project show only the first line of a jj warning of several lines.
    evidence: |-
      `_fetchedEntry`, `_pushedEntry` and `open_report_toast.dart` call `toastWithWarnings` and set no `maxLines`.
      A fetch that leaves conflicts in the working copy warns with a list of paths; only its heading shows.
    location: >-
      app/lib/src/features/sync/sync_model.dart, app/lib/src/features/home/open_report_toast.dart
    severity: medium
    resolved: >-
      2026-12-06 — fixed (plan-14-51-closing-run, commit 86a37847): fetch, push and the open toast follow the graph's line
      rule.
  - summary: >-
      Three staying toasts of many lines can be higher than half the window; the stack then paints them over its
      "Dismiss all" row, and the × of the topmost takes no click.
    evidence: |-
      `_ToastColumn` limits the stack to half the window's height, but a stack that is not expanded has `Clip.none`.
      Read in the code, not reproduced. Warnings of several lines, which now show whole, make it easier to reach.
      Story 14.54 replaces the stack and the "Dismiss all" row; if its three toasts can still be that high, it needs a rule for it.
    location: >-
      app/lib/src/features/shell/shell_toasts.dart, _ToastColumn
    severity: medium
    resolved: >-
      2026-12-06 — handed on: noted on Story 14.54, which replaces the stack and its "Dismiss all" row.
  - summary: >-
      Several docs still say that the Git backend refuses a merge with the root commit among its parents.
    evidence: |-
      Since jj 0.47 the Git backend leaves the root out of a merge's parents instead of failing (jj's CHANGELOG; `mutate.rs`, the docs of `new_change`'s plan).
      The old claim is in `crates/zanshin-ffi/src/{repo,rebase,revert,metaedit_duplicate_fix}.rs`, `crates/zanshin-jj/src/{repo,rebase,duplicate,revert}.rs`, `docs/rust-error-codes.md` (`jj.invalid_input`), `docs/ffi-abi.md` (revert) and `repo_handle.dart` (`newChange`).
      Check whether code for that refusal is left in duplicate and revert.
    location: >-
      crates/zanshin-ffi/src/repo.rs, docs of zanshin_new_change
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-51-closing-run, commit 86a37847): the docs no longer claim the refusal; no code for it was
      left.
---

<intent-contract>

## Intent

**Traces:** R17

**Problem:** The toast of jj's refusal of an immutable commit starts with the bare, full commit id, where the CLI says "Commit {12 digits} is immutable" or "The root commit {12 digits} is immutable". A jj warning of several lines shows only its first line, and a refusal wider than the toast is cut.

**Approach:** The worker sends the CLI's sentence as the `context` of `jj.immutable`, for every rewriting verb, the root commit included, so every surface that shows a refusal gets it. The graph's toasts give a warning of several lines, and every refusal, the toast's limit of 12 lines. The app's stand-ins and the catalogue sample carry what the worker sends.

## Boundaries & Constraints

**Always:**
- The CLI is the reference: `cli/src/cli_util.rs:2739-2766` @ v0.48.0 (`git -C ../jj show v0.48.0:<path>`).
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Do not change when a toast hides (Story 14.54), the toast's width, the limit of 12 lines, or the one line of a success text without a line break.
- Not here: a text longer than 12 lines (Story 14.54's list), how change ids look (Story 14.53), the toasts of fetch, push and opening a project.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only; nothing is published.
- No story or epic references in new comments. Do not edit files through Bash (sed, perl, python, heredocs).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R17 | Immutable commit | edit of a tagged change | first line "Commit {first 12 digits} is immutable", then the CLI's hints, one per line, as today | nothing written |
| R17 | Root commit | edit, describe or abandon of the root | "The root commit 000000000000 is immutable", no hints | nothing written; no jj-lib panic |
| R17 | Abandon of the root and another immutable commit | both named | jj's first offender in revset order, as the CLI | nothing written |
| R17 | Warning of several lines | success, stale-recovery or warnings-only toast whose own text has one line | every line painted, up to 12 | none |
| R17 | One-line warning, or none | success whose text has no line break | one line, as today | none |
| R17 | Wide refusal | refusal without a line break, wider than the toast | wraps; whole text painted, up to 12 lines | none |
| R17 | Short refusal | one line that fits | looks as today: 36 px high | none |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/mutate.rs:198` -- `MutateError::Immutable`'s Display, "commit is immutable: {commit_id}". Becomes the CLI's sentence. The root commit's id is all zeros in every jj backend; the variant's fields stay as they are.
- `crates/zanshin-jj/src/mutate.rs` `plan_describe` (1131), `plan_abandon` (1563) -- their own root guards answer `InvalidInput` ("cannot describe/abandon the root commit"), which the CLI never says. `guard_rewritable` runs right after them, before anything is written, and its set is always `::(immutable_heads() | root())` (`revset.rs:1229`), so the root is refused there without the guards.
- `crates/zanshin-jj/src/op_support.rs` `check_rewritable` (~128) -- the port of the CLI's check; hints are already right. Its docs, the `MutateError::Immutable` docs, `edit`'s docs and `repo.rs:1540` ff. describe the old root rule.
- `crates/zanshin-ffi/src/repo.rs:171` `map_mutate_err` -- sends `commit_id` as `context`; `message` (the Display text) is already there for the remote refusals. The only producer of `jj.immutable`; drop and card previews (`ActionOutcome.refusal`) use it too.
- No Dart code reads the commit id out of `jj.immutable`'s `context` (checked `app/lib`, `packages/*/lib`). These show `context` as it is and get the sentence for free: `graph_toasts.dart` `_refusal`, `graph_drag.dart:884`, `graph_card_menu.dart:365`, `graph_inspector.dart:4935`, `:4972`.
- Docs that say "hex commit id in `context`" for `jj.immutable`: `crates/zanshin-ffi/src/{repo,squash_split,metaedit_duplicate_fix,rebase,resolve,diffedit,movement}.rs` (then `cargo make codegen` for `zanshin_ffi.h` and `bindings.dart`), `docs/rust-error-codes.md:66-67`, `repo_handle.dart:632-634`.
- Rust tests that pin the old text or the old root rule: `zanshin-ffi` `repo.rs:2232`, `envelope.rs:2271`, `tests/it/repo_write_ffi.rs:407,620`; `zanshin-jj` `tests/it/mutate.rs:782,794`, `drop_actions.rs:999`, `op_support.rs:212`, `warnings.rs:612`; Dart `packages/zanshin_core/test/worker/error_reports_test.dart:61`.
- `crates/zanshin-parity/tests/oracle/hints.rs` -- `cli_error(args, root)` gives the CLI's `Error:` text and hints; `assert_immutable_hint` is the pattern to follow.
- `app/lib/src/features/graph/graph_toasts.dart` -- `_refusalEntry`, `_warningsEntry`, `_successEntry`, `_staleResultEntry`, `_maxLines`. `ZsToast.maxLines` above 1 lets the toast grow and wraps (`TextOverflow.ellipsis` lays out at the toast's width); one line at `maxLines` 12 is still 36 px high. `ZsToast` needs no change.
- `_successEntry` keeps an Undo or Redo of a command with a message of several lines on one line (tested in `graph_toasts_test.dart:861`); keep that.
- `app/test/features/graph/graph_real_repo_test.dart` -- `_ToastRepo` (real worker, native backend), `chain()`, `expectLinesPainted()`; line 347 is the immutable refusal's test.
- Stand-ins for `jj.immutable` in `app/test/features/graph/`: `graph_toasts_test.dart` (548, 587, 607, 668), `graph_inspector_test.dart` (915, 938, 2859, 4673, 4695, 6223), `graph_view_model_test.dart:1218`, `graph_move_sheet_test.dart` (76, 83, 275), `graph_drag_test.dart` (102, 112, 178, 209, 1493), `graph_card_menu_test.dart:763`. Catalogue: `_immutable` in `app/widgetbook/folders/graph.dart:2213`, samples in `_toastSample` (2127) and the count at 2073, 2111.
- A jj warning of several lines as the worker sends it: `crates/zanshin-jj/src/repo.rs:590` ("Failed to resolve `revset-aliases.trunk()`: …\nThe `trunk()` alias is temporarily set to `root()`.").

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_real_repo_test.dart` -- witnesses on the real worker: edit of an immutable change, and edit, describe and abandon of the root; read the painted toast. Run red first.
- [x] `crates/zanshin-parity/tests/oracle/hints.rs` -- Zanshin's text and hints equal the CLI's for describe of an immutable commit and for describe, abandon and edit of the root. Run red first.
- [x] `crates/zanshin-jj/src/mutate.rs` -- the Display is the CLI's sentence; both root guards go; docs follow here, in `op_support.rs` and `repo.rs`. Update the pinned tests listed above; the two "not a panic" tests stay, with `Immutable`.
- [x] `crates/zanshin-ffi/src/repo.rs` -- `context` is the sentence; update the docs of every `extern "C"` function that names the hex id, run `cargo make codegen`, update the FFI tests, `docs/rust-error-codes.md` and the Dart docs.
- [x] `app/test/features/graph/graph_toasts_test.dart` -- widget tests that read the painted lines: a warning of several lines on a success, on a warnings-only and on a stale-recovery toast; a wide refusal without a line break; a short refusal stays 36 px high; a wide success text stays on one line. Run the first four red.
- [x] `app/lib/src/features/graph/graph_toasts.dart` -- count the warnings' lines; a refusal always gets the 12 lines.
- [x] `app/test/helpers/` -- one helper that builds the worker's `jj.immutable` answer (sentence and hints; as `ZanshinFfiException` and `ActionRefusal`), used by every stand-in above. A stand-in that tests the fallback to the bare code uses a code the worker sends without `context`. A real-worker test compares the helper with the worker's reply (code, context, hints), for an immutable commit and for the root.
- [x] `app/widgetbook/folders/graph.dart` -- the immutable sample in the worker's form; add a sample of a wide refusal and one of a warning of several lines, so both can be looked at.
- [x] `_bmad-output/implementation-artifacts/design_system/` -- `components/overlays/Toast.prompt.md`, `Toast.d.ts` and a change-log line in `readme.md` (after line 97): a refusal wraps and a warning of several lines shows every line, up to 12; a success text without a line break stays on one line.

**Acceptance Criteria:**
- R17: WHEN the user runs a verb that would rewrite an immutable commit that is not the root, the toast's first line shall be "Commit {first 12 digits of the commit id} is immutable", and the CLI's hints shall follow, one per line.
- R17: WHEN the user runs a verb that would rewrite the root commit, the toast shall read "The root commit {first 12 digits} is immutable", without hints.
- C2: The app's stand-ins and the catalogue's sample for `jj.immutable` shall carry the same fields in the same form as the worker's reply.
- R17: WHEN a success or warnings toast whose own text has one line carries a jj warning of several lines, the toast shall paint every line of the warning.
- R17: WHEN a refusal without a line break is wider than the toast, the toast shall wrap it and paint its whole text, up to 12 lines.

## Implementation Notes

- `MutateError::Immutable` displays the CLI's sentence, and the FFI sends it as `context`. The root guards of describe and abandon are gone; `check_rewritable` refuses the root before jj-lib could panic on it.
- `docs/rust-error-codes.md` also named `new_change` among the verbs that refuse the root with `jj.invalid_input`. That was already out of date (since jj-lib 0.47 a merge with the root is no refusal), so the whole clause went. The `jj.invalid_input` doc of `zanshin_new_change` in `crates/zanshin-ffi/src/repo.rs` still describes that old refusal; it is not part of this story and is unchanged.
- One more pinned test than the Code Map lists: `zanshin-ffi` `tests/it/snapshot_ffi.rs` used describe of the root as its refusal and now expects `jj.immutable`.
- `graph_drag_test.dart` had a stand-in with the code `jj.root`, which the worker never sends; it now uses the root's refusal from the helper.
- The catalogue's toast samples are at most 560 px wide. A toast has no width of its own, so on the wide catalogue page the wide refusal fitted on one line.
- After the review: the graph's toasts set a jj warning of several lines in mono (`toastWithWarnings(monoLines: true)`), so a conflict list's columns and a caret diagram line up; fetch, push and opening a project do not pass it. The move sheet's stand-ins use `jj.config_error`, because the worker never refuses a bookmark move with `jj.immutable`.
- The helper is `app/test/helpers/immutable_refusal.dart`; `app/test/conformance/immutable_refusal_conformance_test.dart` compares it with the real worker.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 30 findings — high 0, medium 5, low 19, false 6, maybe-false 0
- findings:
  - Blind hunter:
    - `[medium]` `[defer]` A jj warning without a line break that is wider than the toast is still cut — real in `_warningsEntry`, `_successLines` and `_staleResultEntry`, and as before this change; criterion 4 covers only warnings of several lines.
    - `[medium]` `[defer]` `_staleFailureEntry` still shows one line of jj's error — real and as before; the ticket names the success, warnings and refusal toasts only.
    - `[low]` `[patch]` The design-system rule "A refusal always takes `multiline`" is wider than the code (`nothingRanToast`, `_guarded`) — the rule now says "jj's refusal"; those two show the app's own short sentences.
    - `[low]` `[reject]` Undo or Redo of a command with a message of several lines shows more than one line when a warning of several lines comes with it — true, but it shows more than before and loses the warning only after some ten lines of message; a fix needs a branch that cuts the command's text.
    - `[low]` `[reject]` A second warning follows a warning of several lines after " · " on its last line — cosmetic and rare (two warnings on one call, the first of several lines); a fix needs a second separator rule.
    - `[low]` `[patch]` The `zanshin_core` decoder tests carry `jj.immutable` with 'abc', '0000' or no context — they carry the worker's sentence now; the two without `context` use `jj.no_working_copy`.
    - `[low]` `[patch]` A comment in `repo_write_ffi.rs` still describes the removed root guard — corrected to `jj.immutable`.
    - `[low]` `[defer]` Several docs still say that the Git backend refuses a merge with the root — real (jj's changelog: since 0.47 the backend leaves the root out); older than this change.
    - `[low]` `[patch]` The immutable check is cited at v0.46.0 and at v0.48.0 — all of its citations are at v0.48.0 now.
    - `[low]` `[patch]` Six `extern "C"` docs do not say what `context` holds for `jj.immutable` — added, codegen run.
    - `[false]` `[reject]` `immutable_sentence` and `check_rewritable` decide "root" by two rules that can differ — they cannot: both backends build the root id from zeros only (`git_backend.rs:209`, `simple_backend.rs:124` @ v0.48.0), and no other commit has that id. The empty id exists only in a unit test that does not read the sentence. Both branches are tested in `zanshin-ffi` and in the oracle.
    - `[false]` `[reject]` The tests no longer protect the root from jj-lib's panic, for example with `immutable_heads() = none()` — every caller takes the set from `immutable_expression`, which adds `root()` in code; `graph.rs:1082` pins that with `none()`. The oracle checks the text, the missing hints and the unchanged operation for the root.
    - `[low]` `[patch]` The short-refusal test uses an invented text — it uses the root's refusal from the helper.
    - `[low]` `[reject]` The catalogue's immutable sample is a hand-written copy that no test compares — true; its text equals the worker's today. Sharing it would move test data into the catalogue or the catalogue into the tests.
    - `[low]` `[patch]` The catalogue's live host is too low for the taller samples — 360 instead of 260, checked on a rendered page.
    - `[low]` `[patch]` `feedback.card.html` shows a refusal without `multiline` — added and named in the change log.
  - Edge case hunter:
    - `[medium]` `[defer]` Three staying toasts of many lines can be higher than half the window; the collapsed stack then paints them unclipped over "Dismiss all", and their × does not take a click — real by reading `_ToastColumn`. The limit is older and an op restore with warnings could reach it, but warnings of several lines now make it easier to reach. Story 14.54, which runs after this one, replaces the stack.
    - `[medium]` `[patch]` A caret diagram in a warning is painted in the proportional font, so the caret points at the wrong column — the same holds for the conflict list, which users meet often. The graph's toasts now set warnings of several lines in mono; three widget tests, seen failing.
    - `[low]` `[reject]` Undo or Redo of a command with many lines pushes a warning of several lines out — see the blind hunter's row on Undo.
    - `[medium]` `[defer]` The failed update-stale is cut to one line — see the blind hunter's row on `_staleFailureEntry`.
    - `[low]` `[patch]` The app's own warn sentences go against the new design-system rule — see the blind hunter's row on the rule.
    - `[low]` `[patch]` The docs claim that every rewriting verb refuses the root with the sentence, but `squash -r root()` says something else, as the CLI does — the claim is limited in `mutate.rs` and `docs/rust-error-codes.md`.
  - Verification gap: no findings.
  - Intent alignment:
    - `[false]` `[reject]` The real-worker tests run the verb on the view model, not through a menu or key — no wrong outcome: the menus, keys and drags call the same `GraphViewModel.run`, and their own tests cover that step.
    - `[false]` `[reject]` For a commit that is not the root, only edit's first line is read from the toast — the conformance test compares abandon's whole reply and the oracle describe's; all verbs share one check and one mapper.
    - `[low]` `[reject]` The catalogue's sample is text, not fields — see the blind hunter's row on the sample.
    - `[low]` `[patch]` `graph_move_sheet_test.dart` refuses a bookmark move with `jj.immutable`, which the worker never does — the stand-ins use `jj.config_error` with the text of `resolve_immutable`.
    - `[low]` `[patch]` The `zanshin_core` fixtures keep the old form — see the blind hunter's row on them.
    - `[low]` `[patch]` The design-system text is wider than the code — the refusal rule is corrected (see above); the one-line toasts of fetch, push and opening a project are deferred.
    - `[false]` `[reject]` The change reaches the drag ghost, the inspector and the move sheet — intended: they show the same `context`, and their stand-ins already expected the sentence.
    - `[false]` `[reject]` The code for describe and abandon of the root changed for every FFI caller — criterion 2 asks for it, and it is what the CLI does.

## Design Notes

The sentence is built in Rust, not in `_refusal`: the drag ghost, the inspector and the move sheet show the same `context`, and their stand-ins already assume the sentence. A fix in the toast alone would leave the bare id there. The full commit id leaves the wire; nothing reads it, and breaking changes are allowed while the project is WIP.

The root guards of describe and abandon go because criterion 2 covers every rewriting verb, and matching the CLI is decided (C3).

## Verification

**Commands:**
- `cargo test -p zanshin-jj`, `cargo test -p zanshin-ffi`, `cargo test -p zanshin-mcp` -- expected: all pass
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` and `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: only doc comments change in `zanshin_ffi.h` and `bindings.dart`
- the `packages/zanshin_core` suite with the pinned environment of the gate's core task (`Makefile.toml`) -- expected: all pass
- `cargo make test-app "test/features/graph;test/features/shell;test/widgetbook;test/l10n"` -- expected: all pass
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-core-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` over the touched Dart packages' sources -- expected: exit 0

**Manual checks:**
- The catalogue's toast samples in the running catalogue: the immutable refusal, the wide refusal and the warning of several lines show their whole text inside the pill.

**Results (2026-12-06):**
- `cargo test -p zanshin-jj -p zanshin-ffi -p zanshin-mcp`: passed (zanshin-ffi 249 + 421, zanshin-jj 474 + 1651 with 1 ignored; zanshin-mcp has no tests, it only compiled).
- `cargo test -p zanshin-parity --test oracle`: 631 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`, `cargo fmt --all --check`: clean.
- `cargo make codegen`: only doc comments changed in `zanshin_ffi.h` and `bindings.dart`.
- `cargo make --allow-private test-core`: 1252 passed.
- `cargo make test-app "test/features/graph;test/features/shell;test/features/sync;test/features/home;test/widgetbook;test/l10n;test/conformance/immutable_refusal_conformance_test.dart"`: 2544 passed, none skipped.
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze`: no findings.
- `dart format --output=none --set-exit-if-changed` on `app/{lib,test,widgetbook}` and `packages/zanshin_core/{lib,test}`: exit 0.
- Catalogue, Graph / Toast / Tones, macOS, dark: the immutable refusal (7 lines), the wide refusal (wrapped to 2) and the warning of two lines (wrapped to 3) show their whole text inside the pill. Checked on a screenshot of the running catalogue before the review, and after the patches on the page rendered by a throwaway widget test with the real fonts (dark), with the live host after ten replays.
- All commands above ran again after the review's patches; these are the results of that run.
- Not run: the full gate and coverage (gate rule).

**Witnesses** (each seen failing without the change):
- `hints.rs` `describe_of_an_immutable_commit_refuses_with_the_cli_error_and_hints`: left "Error: commit is immutable: 9d2864a6…" (all digits), right "Error: Commit 9d2864a6295d is immutable".
- `hints.rs` `describe_of_the_root_refuses_with_the_cli_error`: left "Error: invalid input: cannot describe the root commit", right "Error: The root commit 000000000000 is immutable".
- `hints.rs` `abandon_of_the_root_refuses_with_the_cli_error`: left "Error: invalid input: cannot abandon the root commit".
- `hints.rs` `edit_of_the_root_refuses_with_the_cli_error`: left "Error: commit is immutable: 0000…".
- `hints.rs` `abandon_of_the_root_and_an_immutable_commit_names_the_cli_first_offender`: left "invalid input: cannot abandon the root commit", right "Error: Commit e10d43b5f6d9 is immutable" and the hints.
- `graph_real_repo_test.dart`, edit of an immutable change: the first line was the bare commit id instead of "Commit db7db4da161a is immutable".
- `graph_real_repo_test.dart`, edit, describe and abandon of the root: the toast read the zeros, "cannot describe the root commit" and "cannot abandon the root commit".
- `immutable_refusal_conformance_test.dart`: both tests failed. The root's got `jj.invalid_input: cannot describe the root commit`; the failure text of the immutable commit's test was not noted.
- `graph_toasts_test.dart`, "a success toast paints every line of a warning of several lines", "the toast of a silent verb paints …", "a stale recovery paints …" and "a refusal without a line break that is wider than the toast wraps and shows whole": each `didExceedMaxLines` expected false, actual true.
- `graph_toasts_test.dart`, "a success text wider than the toast stays on one line, with a warning of one line too" guards what stays: with 12 lines for every success it failed (`didExceedMaxLines` expected true, actual false).
- `graph_toasts_test.dart`, group "in the real fonts the columns of a warning's conflict list line up": "on a success, where a warning of one line keeps its font", "on a silent verb" and "on a stale recovery". Each failed on the x of the second column: expected 96.25 (±0.01), actual 88.75.
- "a short refusal keeps the height of one line" also guards what stays. It passed before and after the change and was not seen failing.

## Auto Run Result

Status: built

**Summary.** jj's refusal of an immutable commit reads as in the CLI, "Commit {12 digits} is immutable" or "The root commit {12 digits} is immutable", in every place that shows it. Describe and abandon of the root now refuse with `jj.immutable` too, as the CLI does. The graph's toasts show every line of a jj warning of several lines, in mono so its columns line up, and wrap a refusal that is wider than the toast, up to 12 lines.

**Files changed**
- `crates/zanshin-jj/src/{mutate,op_support,repo}.rs` -- the sentence, the removed root guards, docs.
- `crates/zanshin-ffi/src/repo.rs` -- `context` of `jj.immutable` is the sentence; docs there, in `envelope`, `diffedit`, `file_ops`, `metaedit_duplicate_fix`, `movement`, `rebase`, `resolve`, `revert` and `squash_split`, and in the generated `zanshin_ffi.h` and `bindings.dart`.
- `app/lib/src/features/graph/graph_toasts.dart` -- how many lines each toast shows.
- `app/lib/src/features/shell/shell_toasts.dart` -- `toastWithWarnings(monoLines:)`.
- `app/widgetbook/folders/graph.dart` -- the immutable sample in the worker's form, two new samples, a higher live host.
- `app/test/helpers/{immutable_refusal,toast_lines}.dart`, `app/test/conformance/immutable_refusal_conformance_test.dart` -- the shared stand-in, its comparison with the real worker, and the check of the painted lines.
- Tests in `app/test/features/graph`, `packages/zanshin_core/test`, `zanshin-jj`, `zanshin-ffi` and `crates/zanshin-parity/tests/oracle/hints.rs`.
- `docs/rust-error-codes.md`, `docs/ffi-abi.md`, the docs in `repo_handle.dart` and `zanshin_worker.dart`.
- Design system (repo files only, not published): `Toast.prompt.md`, `Toast.d.ts`, `feedback.card.html`, `readme.md`.

**Review.** 30 findings from four lenses: 5 medium, 19 low, 6 false.
- Patched: 11 entries, 1 medium (warnings of several lines in mono) and 10 low (stand-ins, docs, the catalogue's live host, the design-system rule and card).
- Deferred: 5 items, see `deferred` in the frontmatter. Four come from the review; the toasts of fetch, push and opening a project were also noted while planning.
- Rejected, low:
  - Undo or Redo of a command with many lines, together with a warning of several lines (two lenses): it shows more than before, and a fix needs an extra branch.
  - Two warnings joined by " · " after a warning of several lines: cosmetic and rare.
  - The catalogue's sample is a copy that no test compares (two lenses): its text is right today.
- Rejected, false:
  - Two rules for "root" that could differ: every backend's root id is zeros only.
  - Too little protection from jj-lib's panic on the root: the set always has `root()`, which tests pin.
  - Verbs run on the view model in the real-worker tests: menus and drags use the same call.
  - Only edit's first line read for a commit that is not the root: the conformance test and the oracle cover abandon and describe.
  - The change reaches surfaces beyond the toast, and changes the code for describe and abandon of the root: both are intended.

**Follow-up review:** not recommended. Patched: 0 high, 1 medium, 10 low.

**Verification.** Every command under "Verification" passed after the patches; the numbers are under "Results". The full gate and coverage were not run (gate rule).

**Residual risks**
- Staying toasts of many lines can overlap the stack's "Dismiss all" row (deferred, not reproduced).
- The ending of the move sheet's `jj.config_error` stand-in follows jj-lib's wording and was not compared with a real reply.
