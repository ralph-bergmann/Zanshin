---
title: 'Story 11.34 closing run — the Push check dry-runs the to-track rows over the tracking'
type: 'bugfix'
created: '2026-11-29'
status: 'done'
baseline_revision: '9ad861f39ccbcee35c6dbdfef490db4f76613c02'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 11.34 deferred item 1 (verified real): the Push sheet's check dry-runs the request without the to-track rows (`_dryRun`, the `shortcut:` in `push_sheet_model.dart`), because a dry run cannot simulate `jj bookmark track`. A private, undescribed or conflicted commit on a local-ahead to-track row therefore fails only at the real push, after the tracking ran and stayed; `signPlan` and `emptyRemotes` come from the same trimmed dry run, so the sign-on-push preview leaves that row's commits out.

**Approach:** The bridge's push dry run takes the exact `NAME@REMOTE` symbols the sheet will track first (`track_bookmarks`, `track_tags`) and tracks them in the planning transaction before it plans — the plan of `jj bookmark track …` / `jj tag track …` followed by this push, nothing written. The sheet's check sends the full request plus its [tracks]; the trim, the "nothing left to check" case and the `emptyRemotes` workaround go.

## Boundaries & Constraints

**Always:** jj's own planning, checks, messages and op-log effects are unchanged (empty track lists = today's push exactly). The track lists are a dry-run preview only: refused (`jj.invalid_input`) without `--dry-run` and with `--all`/`--tracked`/`--deleted`. A symbol whose remote ref is absent or already tracked is left alone (as `jj bookmark track` skips it, without its warning). The real push stays two steps: each track its own operation, then the push (Story 11.34). The check tracks exactly the footer's track lines (same symbols as `PushTrack.symbol`).

**Never:** change what a real push sends, signs or records; touch the multi-remote "new on another remote" deferral (Story 11.34 item 2) beyond what falls out of a truthful check; change the sheet's UI or strings.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Local ahead, track preview | `--bookmark side --dry-run`, `track_bookmarks: [side@origin]`, `side` ahead of untracked `side@origin` | row `side` path Push, before = remote, after = local; no failure; nothing written; `side@origin` still untracked afterwards | — |
| Equal, track preview | as above, `side == side@origin` | `side` in `already_matches`, `nothing_changed` | — |
| Bad commit on a to-track row | local-ahead `side` on an undescribed commit, track preview | `failure.kind = CommitRejected` (jj's "Won't push commit …") | sheet: check error, Push disabled, no track runs |
| Sign plan | sign-on-push on, local-ahead track preview | `sign_plan.to_sign` holds the local commit | — |
| Tag | `-t v2 --dry-run`, `track_tags: [v2@origin]`, untracked equal `v2@origin` | `v2` already matches | — |
| Misuse | track symbols without `--dry-run`, with `--all`, or a pattern instead of a symbol | `jj.invalid_input` before the snapshot (symbol parse: jj's track parse error) | error envelope |
| Sheet, only to-track rows | ticked `side` (equal) and tag `v2` (local ahead) | one check dry run carrying both symbols; Push enabled after it passes; push runs track, track tags, push | — |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/push.rs` -- `GitPushArgs :80` (add the two fields, documented as not CLI flags); `check_flags :945` (the misuse refusals); `plan_push :1560` (non-bulk branch, before `create_bookmarks`: track the symbols in `tx`); explicit refs read `inputs.mutated` (`plan_default_remote :1704`, `has_tracked_remote`), validator and sign plan read the base (`CommitsValidator::new :666`, `sign_plan :1888`) — remote targets are unchanged by tracking, so their results are the post-track ones; `git_push :2147` dry run drops `tx`.
- `crates/zanshin-jj/src/bookmark_ops.rs:1091` -- `parse_names_or_symbols` (reuse; refuse any pattern). Tracking calls: `tx.repo_mut().track_remote_bookmark(symbol)` / `track_remote_tag` (as `bookmark_ops.rs:1284`, `tag_ops.rs:383`); check `view.get_remote_bookmark` / `get_remote_tag` present and untracked first.
- `crates/zanshin-jj/tests/it/push.rs` -- `world()` (`side@origin` untracked after the clone), `an_untracked_remote_ref_is_classified_by_ancestry :479`, `SIGN_ON_PUSH :987`, `tags_are_planned_and_pushed :897`; `Repo::tag_untrack` (`repo.rs:3643`) makes an untracked remote tag. `api_stability.rs:2835` exhaustive `GitPushArgs` literal.
- `schemas/envelope.fbs:768` -- append `track_bookmarks: [string]; track_tags: [string];` after `cancel_token` in `GitPushRequest`, doc them; then `cargo make codegen`.
- `crates/zanshin-ffi/src/push.rs:53` -- `read_push_request` maps them; `read_push_request_maps_every_field :648` extends.
- `packages/zanshin_core/lib/src/ffi/push.dart:34` (`zanshinGitPush` params + NUL guard + builder), `worker/commands.dart:764` (`GitPushCommand`), `worker/isolate.dart:1399` (`gitPush`) and `:5910` (`_pushOnHelper`), `worker/handle.dart:909` (`RepoHandle.gitPush`); test `packages/zanshin_core/test/worker/push_test.dart` (real cdylib, no git subprocess: a refusal).
- `app/lib/src/features/sync/remote_sync.dart:79-179` (`PushRequest`: fields, `_copy` keeps them only for a dry run, `==`/`hashCode`/`toString` include them) and `:209` (`RepoRemoteSync.push` passes them).
- `app/lib/src/features/sync/push_sheet_model.dart` -- `_dryRun :211-241` (becomes the full dry run with the tracks' symbols, never null), `checking`/`checkError`/`_currentCheck`/`canPush`/`_recheck` drop the null case, `emptyRemotes :263-280` drops the `tracked` workaround, class doc and `push()` doc unchanged in meaning.
- `app/test/features/sync/push_sheet_model_test.dart:505-700` -- the untracked group: rewrite "only to-track rows: no dry run" and "a to-track row beside another" to the new check; the fake's custom plan in `twoRemotes` must answer an equal tracked row as already matching (left out) for the `emptyRemotes` tests; add a rejection test. `app/test/helpers/fake_remote_sync.dart:149` logs `request.toString()`. Check `app/test/features/sync/push_sheet_test.dart` for widget tests that assume no check for to-track rows.

## Tasks & Acceptance

**Execution:**
- `crates/zanshin-jj/src/push.rs` -- add `track_bookmarks` / `track_tags` to `GitPushArgs`; `check_flags` refuses them without `dry_run` or with a bulk flag; `plan_push` tracks the parsed symbols in `tx` before `create_bookmarks` (skip absent or tracked remote refs).
- `crates/zanshin-jj/tests/it/push.rs` -- one test over the matrix's Rust rows (local ahead, equal, undescribed commit, sign plan, nothing written and still untracked, tag, misuse); `api_stability.rs` -- the two fields.
- `schemas/envelope.fbs` + `cargo make codegen` -- the wire fields; commit the generated Rust and Dart.
- `crates/zanshin-ffi/src/push.rs` -- map the fields; extend the mapping test.
- `packages/zanshin_core` adapter, command, isolate, handle -- carry `trackBookmarks` / `trackTags` (default empty) end to end; `push_test.dart` -- a non-dry-run call with a track symbol is `jj.invalid_input`.
- `app/lib/src/features/sync/remote_sync.dart` -- `PushRequest.trackBookmarks` / `trackTags`; `RepoRemoteSync.push` passes them.
- `app/lib/src/features/sync/push_sheet_model.dart` -- `_dryRun` = the request as a dry run with every track's symbol (bookmark rows to `trackBookmarks`, tag rows to `trackTags`); remove the `shortcut:` comment, the null paths and the `emptyRemotes` workaround.
- `app/test/features/sync/push_sheet_model_test.dart` (+ any affected `push_sheet_test.dart` case) -- the new check: it carries the tracks; a rejected commit on a to-track row disables Push and `push()` runs no track; the sign plan of that check is the sheet's `signPlan`.

**Acceptance Criteria:**
- Given a ticked local-ahead to-track row whose commit jj's checks reject, when the sheet's check returns, then Push is disabled with jj's text and pressing it tracks nothing.
- Given sign-on-push and a ticked local-ahead to-track row, when the check passes, then `signPlan` lists that row's commits.
- Given an empty track list, when any push or dry run runs, then the bridge behaves exactly as before (parity oracle green).

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 16, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) The preview is faithful only for refs named with `-b`/`-t`: `-r` and default-revset targets classify on the pre-track base view, while the docs promise "track then this push" for any ref — the sheet sends tracks only for `-b`/`-t` rows, so only the API contract was wrong; patched: every doc (field, `Repo::git_push`, fbs, `handle.dart`, `ffi/push.dart`) now limits the preview to the refs named with `--bookmark`/`--tag`.
  - `[false]` `[reject]` (blind) Nothing in `plan_push` stops the tracking from being committed on a real push — every caller reaches `plan_push` through `Repo::git_push`, whose `with_checked_verb` runs `check_flags` first and refuses track symbols without `--dry-run`; a caller that skips it does not exist.
  - `[low]` `[patch]` (blind) A bare name (`side`) is refused as a "pattern" — patched: the refusal says a `<name>@<remote>` symbol is required; the bare name is a refusal case in the test.
  - `[low]` `[patch]` (blind) The "absent or already tracked is left alone" branch is untested — patched: a test that such symbols plan exactly like no symbols.
  - `[low]` `[reject]` (blind) The tag preview test is thinner than the bookmark one — the tag path differs only in the `track_remote_tag` line, which the equal-tag test runs; the planning after it is the bookmark code the full test covers.
  - `[low]` `[reject]` (blind) No positive Dart end-to-end dry run with track symbols — a worker test cannot build an untracked remote ref without git; the wire is pinned by the FFI mapping test, the core refusal test and the new `RepoRemoteSync` forwarding test, the planning by the Rust tests.
  - `[low]` `[reject]` (blind) The two-remotes fake encodes "an equal tracked row already matches" with no two-remote Rust test — jj classifies each remote's ref on its own (`classify_ref_push_action` per remote); the one-remote equal case is pinned in Rust.
  - `[low]` `[patch]` (blind) The refusal lists disagree across the docs — patched with the first row: one list everywhere.
  - `[low]` `[reject]` (blind) Symbols are parsed twice per dry run — cosmetic; the early parse is what refuses before the snapshot, and passing the parse through would change two signatures for no behavior.
  - `[low]` `[reject]` (blind) `PushRequest(dryRun: false, trackBookmarks: …)` is accepted — only `_dryRun` sets tracks and it builds a dry run; a misuse fails loudly at the bridge with `jj.invalid_input`.
  - `[low]` `[reject]` (blind) `PushRequest.toString` renders `track tags v2@origin`, not `jj tag track` — it is the test log's vocabulary, matching `FakeRemoteSync`'s existing `track tags …` entries; the footer uses `PushTrack.command`.
  - `[false]` `[reject]` (blind) A thrown refusal of the check leaves Push off with no test — disabling Push on a failed check is the intended behavior, and the thrown-exception path is the existing test "a failing dry run of the composed command keeps Push disabled with its text".
  - `[false]` `[reject]` (blind) The generated FlatBuffers files are missing from the patch — left out of the review diff on purpose; `cargo make codegen` regenerated them, a rerun gives no diff, and both crates and the Dart suites compile and pass against them.
  - `[low]` `[patch]` (edge) Implicit `-r`/default refs classify on `inputs.base`, so a preview with them differs from track-then-push — same root cause as the first blind row; patched there (contract narrowed in the docs).
  - `[low]` `[patch]` (edge, claim) The claim "the plan of `jj bookmark track` followed by this push" holds only for named refs — same root cause; patched there.
  - `[low]` `[patch]` (verification-gap) `RepoRemoteSync.push`'s forwarding of the track lists is unpinned — patched: a `remote_sync_test.dart` case through the real worker expects each list's `--dry-run` refusal.
  - `[low]` `[patch]` (verification-gap) `PushRequest` equality over the track lists is unpinned — patched: an equality and hash test.
  - `[false]` `[reject]` (intent) Reading R2 (change `push()` so tracking never stays) is not implemented — the check now includes the tracks and gates Push, so a commit jj refuses disables Push before any track runs; tracking that stays after a later failure (network, lease) is the CLI's two-operation behavior Story 11.34 fixed.
  - `[low]` `[patch]` (intent) The preview's equivalence with a real track then a plain dry run is untested — patched: the local-ahead case compares the preview's row with the row after a real `bookmark_track`.
  - `[low]` `[reject]` (intent) Private and conflicted commits are not tested — the preview runs jj's own `CommitsValidator`, whose reasons Story 9.20's tests cover; the undescribed case proves the preview reaches it.
  - `[false]` `[reject]` (intent) The behavior change for Story 11.34's multi-remote deferral is unrecorded / Auto Run Result missing — the spec's Design Notes record it and the Auto Run Result names it; both are written at finalize, after this review.

## Design Notes

- **Why a bridge parameter, not a GitPushArgs-only CLI mirror:** Story 11.34 kept the bridge to CLI flags and paid with the trimmed check. The ledger's follow-up names this dry run over a transaction with the track applied; the fields are documented as a preview the Push sheet sends, not CLI flags, and are refused outside a `--bookmark`/`--tag` dry run, so no real push and no CLI-mirroring caller can reach them.
- **Why the base-repo reads stay right:** tracking changes only the remote ref's state (and merges a remote target into a local one, which for equal or local-ahead leaves the local target). The validator's known heads and the sign plan's old heads are remote targets, the same before and after; explicit refs and `has_tracked_remote` read the transaction, so the classification is the post-track one — a to-track row new on another chosen remote now fails the check honestly.

## Verification

**Gate rule for this run (story loop):** do NOT run `cargo make test`, `cargo make test-full` or `cargo make coverage` — only the targeted commands below; the loop runs the full gate once at its end. Edit files with Edit/Write, never with sed/perl/python/heredocs through Bash. Run nothing in the background. Do not commit — the orchestrating run commits.

**Commands:**
- `cargo test -p zanshin-jj --test it push::` and `--test it api_stability::` -- expected: pass
- `cargo test -p zanshin-ffi push` -- expected: pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: generated files committed, a second run no diff
- `cargo test -p zanshin-parity --test oracle` -- expected: pass
- `(cd packages/zanshin_core && flutter test test/worker/push_test.dart test/ffi/push_test.dart)`; `cargo make --allow-private test-core-analyze` -- expected: pass
- `(cd app && flutter test test/features/sync test/architecture test/widgetbook)`; `cargo make --allow-private test-dart-analyze`; `dart format --set-exit-if-changed` on touched Dart files -- expected: pass

**Verification notes (this run; gate rule: no full gate):**
- `cargo test -p zanshin-jj --test it push::` — 38 passed before the review patches, 39 after.
- `cargo test -p zanshin-jj --test it api_stability::` — 46 passed (both times).
- `cargo test -p zanshin-ffi push` — 5 + 17 passed (both times).
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` — clean; `cargo fmt --all --check` — clean (both times).
- `cargo make codegen` — regenerated `envelope_generated.rs` and `envelope_zanshin.ffi_generated.dart`, committed; a rerun after the review patches gave the committed state.
- `cargo test -p zanshin-parity --test oracle` — 573 passed (before the review patches; those changed only docs and a refusal text reached only with track symbols).
- `packages/zanshin_core`: `flutter test test/worker/push_test.dart test/ffi/push_test.dart` — 16 passed; `cargo make --allow-private test-core-analyze` — 0 findings in changed code; `dart format --set-exit-if-changed` on the touched files — no change.
- `app`: `flutter test test/features/sync test/architecture test/widgetbook test/l10n` — 656 passed (1 skipped, pre-existing) before the patches; `flutter test test/features/sync test/architecture test/l10n` — 138 passed after; `cargo make --allow-private test-dart-analyze` — 0 findings in changed code; `dart format --set-exit-if-changed` on the touched files — no change.
- Not run: the full gate and the coverage ratchet (loop rule), the real-app check.

## Auto Run Result

Status: done

**Items.**
1. Push tracks the to-track rows before a commit check the real push may refuse, and the sign-on-push preview leaves their commits out — **fixed** (2dea1257af7cb9c15020986011e2ebb3ba90c997). Verified real: `_dryRun` left the to-track names out. The bridge's push dry run now takes the symbols the sheet tracks first and tracks them in its planning transaction (the ledger's "dry run over a transaction with the track applied"); the sheet's check sends the whole command with them and the shortcut is gone.

**Summary.** `GitPushArgs` gains `track_bookmarks` / `track_tags` (not CLI flags; refused without `--dry-run`, with a bulk flag, with a pattern, bare name or malformed symbol). In the non-bulk planning branch they are tracked in the transaction before the refs are classified, so the refs named with `--bookmark` / `--tag` are classified, commit-checked and sign-planned as after `jj bookmark track` / `jj tag track`; nothing is written. The fields cross the wire (`GitPushRequest`), `zanshin_core` and `PushRequest`. The Push sheet's check is always the full dry run with every track's symbol: a commit jj rejects on a to-track row disables Push before any tracking runs, `signPlan` includes that row's commits, and `emptyRemotes` reads the check directly. Side effect (Design Notes): a to-track row that would be new on another chosen remote now fails the check before tracking, which covers the harm of Story 11.34's multi-remote deferral without changing that ledger entry.

**Files changed.**
- `crates/zanshin-jj/src/push.rs` — the fields, their refusals, `track_symbols`, `track_preview`.
- `crates/zanshin-jj/src/repo.rs` — `Repo::git_push` errors doc.
- `crates/zanshin-jj/tests/it/push.rs`, `api_stability.rs` — the preview tests (local ahead, equal, rejected commit, sign plan, nothing written, tag, skip paths, equivalence with a real track, refusals); the API surface.
- `schemas/envelope.fbs`, `crates/zanshin-ffi/src/envelope_generated.rs`, `packages/zanshin_core/lib/src/ffi/envelope_zanshin.ffi_generated.dart` — the wire fields.
- `crates/zanshin-ffi/src/push.rs` — the mapping and its test.
- `packages/zanshin_core/lib/src/ffi/push.dart`, `worker/commands.dart`, `worker/isolate.dart`, `worker/handle.dart`, `test/ffi/push_test.dart`, `test/worker/push_test.dart` — the parameters end to end, NUL guards, the refusal test.
- `app/lib/src/features/sync/remote_sync.dart` — `PushRequest.trackBookmarks` / `trackTags`, `dryRunTracking`, equality, forwarding.
- `app/lib/src/features/sync/push_sheet_model.dart` — the full check, the shortcut removed.
- `app/test/features/sync/push_sheet_model_test.dart`, `push_sheet_test.dart`, `remote_sync_test.dart` — the new check, rejection and sign-plan tests, forwarding and equality tests.

**Review.** 21 findings (high 0, medium 0, low 16, false 5). Patched 9 low rows in 7 entries: the docs limit the preview to `--bookmark`/`--tag` refs and list one set of refusals (grouping the blind, edge and claim rows on implicit refs, and the refusal-list row), the bare-name refusal text, the skip-path test, the real-track equivalence test, the `RepoRemoteSync` forwarding test, the `PushRequest` equality test. Deferred nothing, so nothing is mirrored into `deferred-work.md`. Rejected 12: the 5 `false` rows and 7 low rows (thinner tag test, no positive Dart end-to-end dry run, the two-remote fake, the double parse, the accepted real-push constructor, the test-log `toString` vocabulary, untested private/conflicted reasons) with the reasons in the triage log.

**Follow-up review recommended: false** (first pass; patched high 0, medium 0, low 9).

**Residual risks.** No real-app run of the sheet against a repository (Story 11.34's real-op deferral stands). A bridge caller using the preview with `-r` or the bare push gets the pre-track classification for those refs, now documented. Coverage was not measured in this run; the new Rust branches are exercised by the new tests.
