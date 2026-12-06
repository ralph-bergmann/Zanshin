---
title: 'Fix-up: coverage ratchet after the 14.46 story loop'
type: chore
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: '866efd383c8737065149e7baa333ce9f605a5d45'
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
      The doc of git_object_hash_config_reaches_the_new_repository still says a SHA-1 source cannot be fetched into a SHA-256 repository.
    evidence: |-
      Since jj 0.48 (539ec5c9) the clone retries with the remote's object format, so such a clone now succeeds with SHA-1 (a_sha256_config_clone_of_a_sha1_remote_uses_sha1). The comment went stale with the 0.48 port, not with this fix-up.
    location: >-
      crates/zanshin-jj/tests/it/clone_init.rs:837
    severity: low
---

<intent-contract>

## Intent

**Problem:** The final `cargo make test` of the story loop 14.46 14.17 14.45 14.6 14.19 fails one step, (1) the per-file coverage ratchet: `crates/zanshin-jj/src/creation.rs` 98.82% < 99.12% (587/594 lines), `revset_search.rs` 92.72% < 93.29% (140/151), `snapshot.rs` 98.76% < 98.87% (716/725). The jj 0.48.0 port (539ec5c9) added the clone's object-format retry and the HEAD reset after an unchanged refs import, and rustfmt split two `?` lines, leaving new uncovered lines.

**Approach:** Add tests only, never lower the baseline. Each file needs: creation.rs at least 589 covered lines, revset_search.rs at least 141, snapshot.rs at least 717.

- creation.rs: an integration test in `crates/zanshin-jj/tests/it/clone_init.rs` where `git.object-hash = "sha256"` (through `with_user_config`) clones a SHA-1 source: the first attempt fails on the object format and the retry with SHA-1 succeeds (line 472). A second one where a `remotes.origin.fetch-bookmarks` preset does not parse refuses the clone with a `RepoError::Config` naming `remotes.origin.fetch-bookmarks` and removes the destination (line 591), the twin of `a_bad_fetch_tags_preset_refuses_with_the_cli_text_and_hint`.
- revset_search.rs: an inline `#[cfg(test)] mod tests` unit test of the private `call_level`: a `RevsetError::Config` stays `RevsetSearchError::Config`, `JjLibError` and `Precondition` become `Backend` (lines 122-126).
- snapshot.rs: an inline unit test where `lock_git_import_export(workspace, true)` meets a directory at `.jj/repo/git_import_export.lock`: it returns `MutateError::Backend` starting with `Failed to take lock for Git import/export:` (lines 333-337).

Then run `cargo make test` and commit the raised `coverage-baseline.txt` with the tests.

</intent-contract>

## Implementation Notes

Oneshot: three test additions in three files, about 90 lines, no production code change. Uncovered lines read from `target/coverage/coverage.lcov` of the loop's final gate run.

- `crates/zanshin-jj/tests/it/clone_init.rs`: `a_bad_fetch_bookmarks_preset_refuses_the_clone` and `a_sha256_config_clone_of_a_sha1_remote_uses_sha1` (both through `with_user_config`). The SHA-1 source of `source_repo` has `second` on `main`, so `trunk()` is `second`; the new clone's Git repository is SHA-1 although the config asks for SHA-256, which proves the retry ran.
- `crates/zanshin-jj/src/revset_search.rs`: a new inline `mod tests` with `call_level_keeps_config_faults_and_makes_the_rest_backend_errors`.
- `crates/zanshin-jj/src/snapshot.rs`: `an_unlockable_git_import_export_lock_is_a_backend_error` (a directory where the lock file goes makes `File::create` fail).
- The new tests pass (`cargo test -p zanshin-jj --lib` / `--test it`, filtered); `cargo clippy -p zanshin-jj --all-targets -D warnings` and `cargo fmt --check` are clean.
- The full gate runs detached and is polled in short foreground calls: the Bash tool moves a foreground command to the background after 180 s.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 8 findings — high 0, medium 0, low 7, false 1, maybe-false 0; edge-case-hunter and verification-gap reported none
- findings:
  - `[low]` `[defer]` blind-hunter: the doc of `git_object_hash_config_reaches_the_new_repository` (clone_init.rs:837) says a SHA-1 source cannot be fetched into a SHA-256 repository — true since the 0.48 retry, but the comment went stale in 539ec5c9, not in this diff; recorded in `deferred`.
  - `[low]` `[patch]` blind-hunter: `a_bad_fetch_bookmarks_preset_refuses_the_clone` checks less than its fetch-tags twin — added the `err.hints()` assertion with the CLI's prefix hint.
  - `[low]` `[reject]` blind-hunter: the plan does not say why `creation.rs` is missing from the baseline diff — names no code defect; 589/594 = 99.16% is within the ratchet's epsilon of 99.12, so the line stays; recorded in the Auto Run Result.
  - `[low]` `[reject]` blind-hunter: plan bookkeeping incomplete at review time — names no code defect; the triage log and result are written at finalize.
  - `[low]` `[reject]` blind-hunter: the SHA-256-config clone test alone does not prove the retry ran — `git_object_hash_config_reaches_the_new_repository` pins that the config reaches the clone, and the gate's lcov shows creation.rs:472 (the SHA-256 → SHA-1 switch) covered; more assertions add nothing a user meets.
  - `[low]` `[patch]` blind-hunter: the `call_level` test's doc says "the faults" (plural) but builds only `Precondition` — reworded the doc to name the precondition fault.
  - `[low]` `[reject]` blind-hunter: the snapshot test's `result.err()` line runs only on failure and counts as uncovered — the same pattern as the file's existing test (snapshot.rs:1238), the file sits 0.46 points above its old baseline, and moving the argument does not surely remove the region.
  - `[false]` `[reject]` intent-alignment: the tests cover older gaps instead of the lines that regressed (revset_search.rs:271/274, snapshot.rs:881/943) — those are the `?` error arms of an id-index lookup after the same index resolved the set (`prefix_len` of `shortest_*_prefix_len`) and of `try_reset_git_head`'s non-`UpdateHeadRef` failures; no test can make them fail without corrupting the store mid-call. The regression came from rustfmt splitting these unreachable arms onto their own lines; the intent's own rule ("fixed by adding tests") is met. Coverage of the one reachable new path (the clone retry, creation.rs:472) was added.

## Verification

**Commands:**
- `cargo nextest run -p zanshin-jj` (or `cargo test -p zanshin-jj`) filtered to the new tests -- expected: the new tests pass.
- `cargo make test` -- expected: green, every coverage regression gone; `coverage-baseline.txt` raised and committed.

## Auto Run Result

Status: built

Failures:
1. coverage, the per-file Rust coverage ratchet: fixed (ad79f34576929e6a93259dab8ddd737e62e65721).
   - `crates/zanshin-jj/src/creation.rs`: 589/594 = 99.16%, at least the baseline 99.12; the baseline line stays, because the rise is within the ratchet's epsilon. One line of margin: 588 covered lines would fail again.
   - `crates/zanshin-jj/src/revset_search.rs`: 95.86%, baseline raised from 93.29.
   - `crates/zanshin-jj/src/snapshot.rs`: 99.33%, baseline raised from 98.87.

Summary: tests only, no production code changed, no baseline lowered and no `exclude_prefix` added.

Files changed:
- `crates/zanshin-jj/tests/it/clone_init.rs`: two tests. A clone with `git.object-hash = "sha256"` of a SHA-1 remote retries with SHA-1. A bad `remotes.origin.fetch-bookmarks` preset refuses the clone with the CLI's hint and cleans up.
- `crates/zanshin-jj/src/revset_search.rs`: an inline test of `call_level`'s config, jj-lib and precondition arms.
- `crates/zanshin-jj/src/snapshot.rs`: an inline test where an unlockable Git import/export lock is a backend error.
- `coverage-baseline.txt`: raised for revset_search.rs and snapshot.rs.

Review: 8 findings. 2 patched (low): the fetch-bookmarks test now checks the hint, and the `call_level` doc was reworded. 1 deferred (low): a stale doc comment from the 0.48 port, `clone_init.rs:837`. 5 rejected: 4 low and 1 false, with reasons in the Review Triage Log. The rejected false finding: the lines that actually regressed (revset_search.rs:271/274, snapshot.rs:881/943) are error arms that no test can reach. rustfmt split them onto their own lines during the 0.48 port.

Follow-up review recommended: false (patched: 0 high, 0 medium, 2 low).

Verification:
- The new tests pass when run on their own.
- `cargo clippy -p zanshin-jj --all-targets -D warnings` and `cargo fmt --check` are clean.
- `cargo make test` ran green twice, every step, before and after the review patches: exit 0, about 1440 s each. The second run reported "coverage-check: OK — coverage held at 99.63%".

Residual risks: creation.rs passes its ratchet by one line.
