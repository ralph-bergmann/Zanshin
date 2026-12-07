---
title: 'Fix-up: coverage ratchet after the 14.51 to 14.54 story loop'
type: chore
ticket: ''
created: '2026-12-07'
status: built
baseline_revision: '647c00c11cb46d870bc1348b2aace1ee6cb76667'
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
      No test shows that an ordinary verb refuses a working copy at an unreadable operation as a backend error, not as a stale working copy.
    evidence: |-
      The arm `Err(e) => Err(backend(&e))` of handle_stale_working_copy has no hit in the gate's lcov. If it counted the error as stale, snapshot.auto-update-stale = true would start a recovery for an operation that is only unreadable. The code is correct today and older than this loop (fadbbfc19). The fixture of a_working_copy_at_an_unreadable_operation_is_refused builds the state.
    location: >-
      crates/zanshin-jj/src/snapshot.rs:1057
    severity: low
    resolved: >-
      2026-12-07 — handed on (Ralph): Story 14.55.
  - summary: >-
      An immutable_heads() alias that resolves but fails while jj evaluates it, such as exactly(none(), 1), reaches the graph as a plain jj-lib error without the setting and its file.
    evidence: |-
      LogParse::evaluate sends the immutable set's error through blame_immutable_heads, which returns every error that is no ResolutionError unchanged, and resolve_immutable only resolves. Found by reading, not run. Story 14.52 wrote it so; this fix-up only adds tests.
    location: >-
      crates/zanshin-jj/src/graph.rs:307
    severity: low
    resolved: >-
      2026-12-07 — handed on (Ralph): Story 14.55.
  - summary: >-
      No test runs is_caret and the two arms of cut for a mark of one character and a mark that crosses lines.
    evidence: |-
      Lines 260, 261 and 277-283 have no hit in the gate's lcov, although the doc of cut promises what both marks give. The file is new in Story 14.52 and passes the floor for new files with 94.84%.
    location: >-
      crates/zanshin-jj/src/config_fault.rs:260
    severity: low
    resolved: >-
      2026-12-07 — handed on (Ralph): Story 14.55.
---

<intent-contract>

## Intent

**Problem:** The final `cargo make test` of the story loop 14.51 14.52 14.53 14.54 fails only at the per-file coverage ratchet, in three files: (1) `crates/zanshin-ffi/src/envelope.rs` 99.89% < 100.00% (lines 1536 and 1538, the `User` and `Workspace` scopes of `build_config_fault`), (2) `crates/zanshin-jj/src/graph.rs` 99.42% < 100.00% (line 308, `blame_immutable_heads` returning an error that is no `RevsetError::ResolutionError`), (3) `crates/zanshin-jj/src/stale.rs` 95.56% < 95.73% (line 182, `start_repo` with an operation that exists but cannot be read). Story 14.52 added these lines without a test.

**Approach:** Add tests only. Do not lower `coverage-baseline.txt`, add an `exclude_prefix` or change production code.

- (1) `envelope.rs`, inline test `a_config_fault_is_written_with_the_verbs_report`: check the fault without a template for every scope that the test does not cover yet: none, `User` and `Workspace`.
- (2) `crates/zanshin-jj/tests/it/broken_templates.rs`, `a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads`: a `prioritize` that resolves but fails while jj evaluates it (`exactly(none(), 1)`) stays a `RevsetError::JjLibError`, with a broken `immutable_heads()` and without one.
- (3) `crates/zanshin-jj/tests/it/workspace_update_stale.rs`: when the working copy's operation exists but its file is not readable as an operation, `workspace_update_stale` refuses with `PreconditionError::Backend`. It makes no recovery commit, which is only for a lost operation, and the head operation stays. 216 of 225 covered lines are 96.00%.

Then run the full `cargo make test` and commit the raised `coverage-baseline.txt` with the tests.

</intent-contract>

## Implementation Notes

Oneshot: about 50 lines of tests in three files, no production code change. The uncovered lines come from `target/coverage/coverage.lcov` of the loop's final gate run.

- (1) and (2) were seen failing against deliberately wrong code, which was then restored. With `User` and `Workspace` swapped in `build_config_fault`, the envelope test fails with `left: (None, Workspace)`, `right: (None, User)`. With a config error returned at `graph.rs:308`, the search test fails with `Config(Load { .. })`.
- (3) The first version of the test still passed with the new arm of `start_repo` broken, because the same arm in `recover` refuses with the same error. The test now sets a broken summary template, which is checked only after `start_repo` succeeds, and first shows that a readable operation gives the config error. With only the arm of `start_repo` broken, this version fails: it gets the config error instead of the backend error. The arm in `recover` was never broken: the permission check denied that edit, and the final version does not need it. All production code was restored.
- The full gate runs detached and is awaited in short foreground calls, because it takes longer than one Bash call may.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 12 findings — high 0, medium 0, low 12, false 0, maybe-false 0; verification-gap reported none, intent-alignment found no change outside the intent
- findings:
  - `[low]` `[defer]` blind-hunter: ordinary verbs have no test for an unreadable operation (snapshot.rs:1057) — the arm has no hit in the lcov; it is older than this loop and correct; recorded in `deferred`.
  - `[low]` `[reject]` blind-hunter: the same arm in `recover` (stale.rs:211) stays uncovered — `start_repo` and `handle_stale_working_copy` both refuse first, so it needs an operation that becomes unreadable between two loads; the line is older than this loop and the intent does not ask for it.
  - `[low]` `[patch]` blind-hunter: the final stale test was never seen failing — run with only the arm of `start_repo` broken: it fails with the config error; the code was restored.
  - `[low]` `[patch]` blind-hunter: the control assertion of the stale test accepts any config error — it now requires the fault's setting `templates.op_summary`.
  - `[low]` `[defer]` blind-hunter: an `immutable_heads()` that fails only while jj evaluates it is not named as a config fault (graph.rs:307) — true by reading; Story 14.52 wrote it and few users would write such an alias; recorded in `deferred`.
  - `[low]` `[patch]` blind-hunter: the envelope loop does not check `text_faulty` and `text_after` — all four template fields are now compared with `None`.
  - `[low]` `[reject]` blind-hunter: the envelope loop's assertions do not name the scope — the scope assertion prints both values; message arguments on lines of their own run only on failure and can count as uncovered in a file whose baseline is 100%.
  - `[low]` `[reject]` blind-hunter: the `Workspace` row tests a value that production code does not set — true, and it needs no comment: the test is about the wire mapping, and the match must handle every `ConfigScope`.
  - `[low]` `[defer]` blind-hunter: `is_caret` and two arms of `cut` never run (config_fault.rs) — confirmed in the lcov; the file passes the floor and no failure of this run needs it; recorded in `deferred`.
  - `[low]` `[reject]` blind-hunter: the plan does not explain two baseline entries — names no code defect; explained in the Auto Run Result.
  - `[low]` `[reject]` blind-hunter: the plan's second verification command has no filter — names no code defect; the test names stand in the Intent.
  - `[low]` `[patch]` edge-case-hunter: `text_faulty` and `text_after` are never checked for absence — the same root cause as the blind hunter's finding, the same fix.

## Verification

**Commands:**
- `cargo test -p zanshin-ffi --lib a_config_fault_is_written` -- expected: passes.
- `cargo test -p zanshin-jj --test it`, filtered to the two changed tests -- expected: both pass.
- `cargo make test` -- expected: green, no coverage regression; `coverage-baseline.txt` raised, not lowered.

## Auto Run Result

Status: built

Failures:
1. coverage, `crates/zanshin-ffi/src/envelope.rs`: fixed (c464b6908e0e45e7dab3ffe057ac042d37010e9e). Back at 100.00%: the inline test of the config fault checks the `User` and `Workspace` scopes too.
2. coverage, `crates/zanshin-jj/src/graph.rs`: fixed (c464b6908e0e45e7dab3ffe057ac042d37010e9e). Back at 100.00%: a `prioritize` that fails only when jj evaluates it keeps its own error, with a broken `immutable_heads()` and without one.
3. coverage, `crates/zanshin-jj/src/stale.rs`: fixed (c464b6908e0e45e7dab3ffe057ac042d37010e9e). 96.00%, baseline raised from 95.73: `workspace_update_stale` refuses a working copy at an operation it cannot read.

Summary: tests only. No production code changed, no baseline lowered, no `exclude_prefix` added.

Files changed:
- `crates/zanshin-ffi/src/envelope.rs`: the inline test `a_config_fault_is_written_with_the_verbs_report` loops over the scopes and checks all four template fields.
- `crates/zanshin-jj/tests/it/broken_templates.rs`: one more case in `a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads`.
- `crates/zanshin-jj/tests/it/workspace_update_stale.rs`: the new test `a_working_copy_at_an_unreadable_operation_is_refused`.
- `coverage-baseline.txt`: `stale.rs` raised. The new entry `config_fault.rs` (94.84) and the raised `revset_search.rs` (95.86 to 97.27) come from the loop's stories; the red gate had not written them.

Review: 12 findings, all low.
- Patched: 4 findings in 3 entries. The envelope test checks all four template fields, the stale test names the setting in its first assertion, and the stale test was seen failing.
- Deferred: 3, see `deferred` in the frontmatter.
- Rejected: 5. The second arm in `recover` cannot be reached without a race. Assertion messages could lower the coverage of a file at 100%. The `Workspace` row needs no comment. Two findings were about this plan only. The reasons are in the Review Triage Log.

Follow-up review recommended: false (patched: 0 high, 0 medium, 3 low).

Verification:
- Each of the three tests was seen failing against deliberately wrong code, which was then restored (see Implementation Notes).
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` was clean before the review patches; `cargo fmt --check` is clean.
- `cargo make test` was green before and after the review patches: exit 0, 1426 s and 1407 s. The second run reported "coverage-check: OK — coverage held at 99.61% (40601/40759 lines)".

Residual risks: none known beyond the deferred test gaps.
