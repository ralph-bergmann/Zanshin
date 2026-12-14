---
title: 'Story 14.111 closing run: a linked .gitignore is refused too when no matched file is checked'
type: bugfix
ticket: ''
created: '2026-12-15'
status: built
baseline_revision: 'ca0546453c8e5c601311b80f3b9b98fcbd7b157e'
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
      A .gitignore that becomes a link while the ignore dialog is open still takes a rule without effect when the
      checked files stay untracked without that rule.
    evidence: |-
      With checked files the refusal is jj's: untrack_in_tx refuses only when its second snapshot adds a path back. When
      another ignore file already ignores the checked file, nothing comes back, so the untrack succeeds, the rule stays in
      the link's target and the app reports success. Reproduced with a throwaway test: a.log tracked, /a.log in
      info/exclude, .gitignore a link, then ignore("a.log", Project, "*.log", ["a.log"]) returned Ok and the target held
      "*.log". By reading, the same holds for a path that is no longer in @, one that snapshot.auto-track does not cover
      and one over snapshot.max-new-file-size. Older than this run, whose item is the case without a checked file.
      Proposal: write_rule refuses a linked .gitignore whatever is checked, with the text it has now. That drops the
      parameter `untracks` and changes the error that a_gitignore_that_is_a_link_is_refused_and_restored expects, which
      this run had to leave unchanged. Needs no product decision.
    location: >-
      crates/zanshin-jj/src/ignore.rs, write_rule
    severity: medium
---

<intent-contract>

## Intent

**Problem:** One item Story 14.111 deferred. A `.gitignore` that becomes a symbolic link while the ignore dialog is open takes a rule without effect when no matched file is checked: the rule lands in the link's target, the app reports success, and jj does not read the link.

**Approach:** `Repo::ignore` refuses the rule before it writes anything when nothing is to be untracked and the project's or the folder's `.gitignore` is a link, also one that points to nothing. The refusal is `jj.invalid_input` and says why. With a checked file jj's own refusal (`PathsNotIgnored`) stays. `info/exclude` and the global file are still written through a link.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: the test `a_gitignore_that_is_a_link_is_refused_and_restored` stays unchanged and green.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: a change of the dialog, of the places it offers, or of the refusal with a checked file; publishing to claude.ai (Ralph's, after the loop).

</intent-contract>

## Implementation Notes

Oneshot: one condition in `write_rule`, one test, and the texts that describe the refusal.

- Item 1 verified by reading: `Repo::ignore` (`crates/zanshin-jj/src/repo.rs`) calls `write_rule`, which opens the file and so follows a link. With an empty `untrack` it then runs only the snapshot.
- `ignore_options` (`crates/zanshin-jj/src/ignore.rs`) already knows which links jj skips. `write_rule` shares that condition.
- The check is in `write_rule`, before the file is read, so a refused call writes nothing, takes no snapshot, and also refuses when the link's target already has the line.
- The existing test fixes `PathsNotIgnored` for a call with a checked file, so `write_rule` must know whether files are untracked.
- Item 1 confirmed by two tests that failed without the change, one in `zanshin-jj` and one through the dialog over a real worker.
- The doc comments of `Repo::ignore`, `zanshin_ignore` and `RepoHandle.ignore`, `docs/ffi-abi.md` and `docs/rust-error-codes.md` name the new refusal; the header and the Dart bindings are regenerated from them.

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 21 findings — high 0, medium 5, low 13, false 3, maybe-false 0
- findings:
  - Blind hunter:
    - `[medium]` `[defer]` The fault remains for calls with checked files that another ignore file already ignores — real, reproduced with a throwaway test. Older than this run; the item is the case without a checked file, and the test that must stay unchanged fixes the error of the other case.
    - `[low]` `[patch]` Three texts promise that jj refuses every link with a checked file — they now name the exception.
    - `[medium]` `[defer]` No test has a link and a checked file that another rule ignores — the same fault as the first entry; the test belongs to its fix.
    - `[low]` `[reject]` A folder that becomes a link gets past the check — true by reading: only the file itself is tested. A tracked folder replaced by a link within the seconds of the dialog is rare, the item is about a linked `.gitignore`, and the fix needs a walk over the parent folders.
    - `[low]` `[patch]` The comment in `ignore_options` is wrong for checked files and unclear about `targets` — rewritten.
    - `[low]` `[patch]` The refusal is not tested above `zanshin-jj` — a test of the dialog over a real worker added, seen failing with the change taken back.
    - `[false]` `[reject]` The added `*.tmp` lines do not show that jj reads the rule — the same two tests show it already: `a.log` is no longer tracked through the same link. The new lines show that the write is not refused.
    - `[low]` `[patch]` `docs/rust-error-codes.md` does not name the refusal — added to the `jj.invalid_input` row.
    - `[low]` `[patch]` `docs/ffi-abi.md` speaks only of a file that became a link — it now describes the file's state.
    - `[false]` `[reject]` The plan lists expectations and no results — about the plan file; the results are written at Finalize.
  - Edge case hunter:
    - `[medium]` `[defer]` A link with checked files that stay untracked without the rule reports success — the first entry's fault.
    - `[low]` `[reject]` A linked parent folder — the blind hunter's fourth finding, rejected for the same reason.
    - `[low]` `[patch]` The claim that `PathsNotIgnored` stays for every checked file is too wide — the texts name the exception now.
  - Verification gaps: no gaps. Other findings:
    - `[medium]` `[defer]` The refusal does not hold for every call with a checked file — the first entry's fault.
    - `[low]` `[patch]` Four texts state the refusal without that exception — corrected with the blind hunter's second and fifth findings.
  - Intent alignment:
    - `[medium]` `[defer]` The requirement has no condition, the code refuses a link only with nothing to untrack — the first entry's fault. The item's own words limit this run to the case without a checked file.
    - `[low]` `[patch]` Three texts and one comment state the refusal without the exception — as above.
    - `[low]` `[patch]` The app, where the fault shows, is not exercised — the dialog test does it.
    - `[low]` `[patch]` No test lets the link appear after the options were read — the dialog test creates it while the dialog is open.
    - `[low]` `[reject]` The Rust witness stopped at its first combination — true, and noted under Witnesses. All six combinations meet the same condition.
    - `[false]` `[reject]` The plan has no outcomes and no result yet — about the plan file; both are written at Finalize.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it ignore::` -- expected: pass
- `cargo test -p zanshin-jj --lib ignore::` -- expected: pass
- `cargo test -p zanshin-ffi --test it ignore_ffi::` -- expected: pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` -- expected: no finding
- `cargo fmt --all --check` -- expected: nothing to change
- `cargo make codegen` -- expected: only the doc comment of `zanshin_ignore` changes
- `cargo make test-core test/worker/ignore_test.dart` -- expected: pass
- `cargo make test-app test/features/graph/ignore_dialog_test.dart` -- expected: pass
- `cargo make --allow-private test-core-analyze` and `test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: nothing changed

**Witnesses:**

- `a_gitignore_that_is_a_link_is_refused_with_nothing_to_untrack_too` (`crates/zanshin-jj/tests/it/ignore.rs`), seen before the change: panicked at `.expect_err("jj does not read the link")` with `jj does not read the link: UntrackResult { … committed: false … }`, so the call reported success. The run stopped at the first of six combinations (the project's file, a target without the line); the others were not seen failing on their own.
- `a .gitignore that becomes a link while the dialog is open takes no rule without a checked file` (`app/test/features/graph/ignore_dialog_test.dart`, real worker), seen with the change taken back for one run: `Expected: null`, `Actual: 'Ignored /c.log'` for the toast.

The added `*.tmp` rule in `a_link_is_kept_and_its_target_written` and `a_linked_global_file_is_kept_and_its_target_written` is no witness. It guards that `info/exclude` and the global file are still written through a link with nothing to untrack.

**Results** (with the final code):

- `cargo test -p zanshin-jj --test it ignore::`: 35 passed, `a_gitignore_that_is_a_link_is_refused_and_restored` unchanged among them
- `cargo test -p zanshin-jj --lib ignore::`: 2 passed
- `cargo test -p zanshin-ffi --test it ignore_ffi::`: 5 passed; `cargo test -p zanshin-ffi --lib ignore::`: 1 passed
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`: no finding
- `cargo fmt --all --check`: nothing to change
- `cargo make codegen`: only the doc comment of `zanshin_ignore` changed, in the header and the Dart bindings
- `cargo make test-core test/worker/ignore_test.dart`: 6 passed
- `cargo make test-app test/features/graph/ignore_dialog_test.dart`: 46 passed
- `cargo make --allow-private test-core-analyze` and `test-dart-analyze`: 0 findings each
- `dart format --set-exit-if-changed` on the three changed Dart files: 0 changed
- Not run: the full gate, by the gate rule; the parity oracle, because no jj verb changed (`file untrack` is untouched and the CLI has no ignore command).

## Auto Run Result

Status: built

**Items:**
1. Fixed (`abb7a4d297e1d88d0209fed0912dbbb0f2d5981a`): with no matched file checked, a `.gitignore` that is a link is refused before anything is written. The dialog stays open and says ".gitignore is a symbolic link, which jj does not read".

**Summary:** The fault was there as described, and a test of the dialog over a real worker showed its toast, "Ignored /c.log". `write_rule` now refuses the project's or the folder's `.gitignore` when it is a link and nothing is to be untracked, also when the link points to nothing or its target has the line already. `info/exclude` and the global file are still written through a link. With a checked file nothing changed.

**Files changed:**
- `crates/zanshin-jj/src/ignore.rs` -- the refusal, and one function for "jj skips this link" that `ignore_options` uses too.
- `crates/zanshin-jj/src/repo.rs` -- `Repo::ignore` says whether files are untracked; its doc comment names the refusal.
- `crates/zanshin-jj/tests/it/ignore.rs` -- the first witness, and a rule with nothing to untrack through the two links that stay allowed.
- `app/test/features/graph/ignore_dialog_test.dart` -- the second witness.
- `crates/zanshin-ffi/src/ignore.rs`, `crates/zanshin-ffi/include/zanshin_ffi.h`, `packages/zanshin_core/lib/src/ffi/bindings.dart`, `packages/zanshin_core/lib/src/worker/repo_handle.dart`, `docs/ffi-abi.md`, `docs/rust-error-codes.md` -- the refusal in the texts.

**Review:** four lenses, 21 findings. Patched: ten findings in three entries, all low (the texts that promised too much, the dialog test, the error catalogue). Deferred: five findings in one entry, medium. Rejected: six, each with its reason in the Review Triage Log: the linked parent folder (twice), the `*.tmp` lines, the first combination of the Rust witness, and the plan's state at review time (twice). Follow-up review recommended: false (patched entries: high 0, medium 0, low 3).

**Deferred findings:** one, and it needs no decision from Ralph: a link with checked files that stay untracked without the rule, for example because `info/exclude` ignores them already. The call still reports success there. The fix changes the error that `a_gitignore_that_is_a_link_is_refused_and_restored` expects, and this run had to leave that test as it is.

**Residual risk:** the deferred case. A folder that itself becomes a link while the dialog is open is not refused either.
