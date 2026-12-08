---
title: 'Fix-up: tests that expect a one-letter change id prefix, after the 14.59 to 14.60 story loop'
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: '99607fed925d1fa94b2f4275a25ce7705c335394'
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
      The test "a divergent parent" expects a prefix of exactly two letters beside a new change with a random id, so it can fail by chance in about 1 run of 256.
    evidence: |-
      Line 126 adds a change with a random id to the real-shapes fixture, and line 129 expects the prefix length 2 for the divergent parent, whose id starts with xs. A new id that also starts with xs makes that prefix at least three letters long. Found by reading, not reproduced. The test is older than this run and was not red. Reading the expected length from the topology after newChange (readLooks, then looks) would fix it.
    location: >-
      packages/zanshin_core/test/worker/change_id_look_test.dart:129
    severity: low
    resolved: >-
      2026-12-08 — handed on: a note on Story 14.22 (Ralph).
---

<intent-contract>

## Intent

**Problem:** The final `cargo make test` of the story loop 14.59 14.55 14.57 14.61 14.60 fails at `test-flutter` in `app`, by chance and in tests older than the loop: (1) `app/test/features/settings/repo_settings_reads_test.dart`, "revsetMembers maps each commit's refs, change id with prefix and /n, and root flag", expects `prefix: 1` in three places; (2) `app/test/features/graph/graph_actions_test.dart`, "the operation view names each commit as it was at the shown operation, not as a later one left it", expects `changePrefixLen` 1. Test 2 was green in that gate run but fails the same way in other runs. Both repositories hold only the root and one change with a random id. The root's change id is all `z`, so an id that starts with `z` (1 in 16) has a longer shortest unique prefix.

**Approach:** Change tests only. Both tests must expect the prefix that the random id has beside the root: the number of its leading `z`, plus one. One helper in `app/test/helpers/test_worker.dart` computes it. Do not change production code, lower `coverage-baseline.txt` or add an `exclude_prefix`. Finish with a green `cargo make test`.

</intent-contract>

## Implementation Notes

Oneshot: about 10 lines in three test files.

- Cause verified before the change, for both tests, with a temporary test over 1000 fresh repositories (since removed). `RepoSettingsReads.revsetMembers` (visible and hidden commit) and `RepoOperationChangesSource.names` gave the same length every time: 947 ids without a leading `z` had 1, 50 ids with one had 2, and 3 ids with two had 3.
- The other fixed prefix lengths in tests on a real worker read a fixture with fixed ids or limit `short-prefixes` to one commit, with one exception that the review found (see `deferred`).
- Files touched: `app/test/helpers/test_worker.dart` (new helper `prefixBesideRoot`), `app/test/features/settings/repo_settings_reads_test.dart`, `app/test/features/graph/graph_actions_test.dart`.
- With a temporary loop, each fixed test ran 100 times and passed every time. In both, 5 of the 100 ids started with `z` and had a two-letter prefix, the case that failed before. The loop was then removed.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 6 findings — high 0, medium 0, low 5, false 1, maybe-false 0; edge-case-hunter reported none, intent-alignment found no conflict with the intent
- findings:
  - `[low]` `[defer]` blind-hunter: "a divergent parent" (change_id_look_test.dart:129) expects a fixed prefix length beside a random id — true by reading, about 1 run in 256; older than this run and not among its failures; recorded in `deferred`.
  - `[low]` `[reject]` blind-hunter: no test covers an id with a leading `z` on every run — true, but it needs a new test of a one-line test helper; the 1000 probed repositories confirmed the formula for zero, one and two leading `z`.
  - `[false]` `[reject]` blind-hunter: `prefixBesideRoot` returns 0 for an id that is all `z` — only the root has that id, no caller passes it, and 0 never equals a real prefix length, so such a test would fail at once.
  - `[low]` `[patch]` blind-hunter: the helper's comment does not say that a bookmark or tag named like a prefix makes the prefix longer — added to the comment.
  - `[low]` `[patch]` blind-hunter: a failure in graph_actions_test.dart:326 does not show the random id — the assertion now has `reason: empty.id`.
  - `[low]` `[defer]` verification-gap (other findings): the same chance failure in "a divergent parent" — the same root cause as the blind hunter's first finding, one entry in `deferred`.

## Verification

**Commands:**
- `cargo make test-app test/features/settings/repo_settings_reads_test.dart` and the same for `test/features/graph/graph_actions_test.dart` -- expected: pass, also when the id of `@` starts with `z`.
- `cargo make test` -- expected: green.

## Auto Run Result

Status: built

Failures:
1. test-flutter, `app/test/features/settings/repo_settings_reads_test.dart`, "revsetMembers maps each commit's refs, change id with prefix and /n, and root flag": fixed (52e8ca3373e12978846cec3299b50c5feb9edfab). The test expects the prefix length that the random id has beside the root, not always 1.
2. test-flutter, `app/test/features/graph/graph_actions_test.dart`, "the operation view names each commit as it was at the shown operation, not as a later one left it": fixed (52e8ca3373e12978846cec3299b50c5feb9edfab). The cause was verified first and is the same, and so is the fix.

Summary: tests only. No production code changed. `coverage-baseline.txt` did not change.

Files changed:
- `app/test/helpers/test_worker.dart`: the new helper `prefixBesideRoot`, the number of leading `z` plus one.
- `app/test/features/settings/repo_settings_reads_test.dart`: uses the helper in the three failing places.
- `app/test/features/graph/graph_actions_test.dart`: uses the helper, and a failure shows the id.

Review: 6 findings, 5 low and 1 false.
- Patched: 2. The helper's comment names bookmarks and tags, and the assertion in `graph_actions_test.dart` shows the id.
- Deferred: 2 findings in 1 entry, see `deferred` in the frontmatter.
- Rejected: 2. A permanent test of the one-line helper is not worth it, because its formula was confirmed on 1000 repositories. The result 0 for the root's own id cannot hide a mistake, because it equals no real prefix length.

Follow-up review recommended: false (patched: 0 high, 0 medium, 2 low).

Verification:
- Cause: see the 1000 repositories in Implementation Notes.
- Fix: each test passed 100 times in a temporary loop, 5 of them with an id that starts with `z`. This was before the review patches, which changed a comment and a failure message.
- `cargo make test` before the review patches: exit 0, 1533 s, every step, because `Cargo.lock` had changed since the last green run. It reported "coverage-check: OK — coverage held at 99.64% (40743/40889 lines)".
- `cargo make test` after the review patches: exit 0, 220 s, the three steps the gate chose for the changed files (`test-flutter`, `test-dart-analyze`, `test-dart-format`). All 3775 tests of `app` passed.

Residual risks: the deferred test can still make the gate fail by chance, in about 1 run of 256.
