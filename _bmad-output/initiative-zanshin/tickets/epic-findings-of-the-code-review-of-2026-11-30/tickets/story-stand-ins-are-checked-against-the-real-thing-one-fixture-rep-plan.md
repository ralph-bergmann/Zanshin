---
title: 'Stand-ins are checked against the real thing; one fixture repository like a real one'
type: chore
ticket: '24'
created: '2026-12-03'
status: done
baseline_revision: '5ec71df70c7938c1224558e2f9af9711e07d3237'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-stand-ins-are-checked-against-the-real-thing-one-fixture-rep.md'
warnings: [oversized]
deferred:
  - 'R8, for the story loop to apply to the epic (a ticket file this run may not write): in C2, replace "Once 14.24 has landed, it also gets a case in the conformance test there." with "A stand-in that has a conformance test (`app/test/conformance/`) also gets the case for that correction in the same story, seen failing against the old stand-in first." project-context.md (Testing Rules) already says so.'
  - summary: >-
      `ralphUnclassified` (app/test/helpers/push_answers.dart), the Track fix-it tests' answer, is not checked against a real plan: its shape, an untracked `main@origin` whose target is a conflict, is read from the code (`refused_update` in crates/zanshin-jj/src/push.rs gives no class and no move when either target is not a single commit; jj-core's `classify_ref_push_action` refuses a tracked conflicted remote as `RemoteConflicted`). A conformance case would need a conflicted untracked remote bookmark built through two fetches.
    resolved: >-
      2026-12-03 — record: settled by the follow-up review pass (commit ddce8e2b); `push::a_conflicted_untracked_remote_ref_has_no_class` now tracks the ref and plans the push, and the stand-in answers `localConflicted` like the bridge.
  - summary: >-
      The catalogue's "Git switcher" Push sheet now shows `main` as jj plans it (an untracked ref classified `localAhead`, with the forward move) instead of a plain refusal; the catalogue smoke tests pass, but the visual check with Marionette against the DS card (project-context.md, UI tooling) was not run.
    resolved: >-
      2026-12-03 — checked (Ralph's request, after the story loop): with Marionette in the catalogue, `main` reads "move forward from qpvuntsm 4c1d0e2a9b77 to ksxypqwm 9e8f7a6b5c4d" (change id bold, commit id dimmed), is not ticked at first, and once ticked the command shows `jj bookmark track main@origin` above `jj git push --bookmark main`, as the DS card's untracked "ahead" rule says.
  - summary: >-
      `ralphUnclassified` (the Track fix-it answer) can get a real-worker check cheaply.
    evidence: |-
      Review pass 2026-12-03: a conflicted remote ref can be written through jj-lib directly (`set_remote_bookmark` with a conflicted `RefTarget`, as `test_helpers::set_remote_bookmark` / `ref_target` do), so a Rust or worker-level case for the untracked conflicted row (no class, no move) and the tracked `RemoteConflicted` refusal needs no two fetches.
    location: >-
      app/test/helpers/push_answers.dart
    severity: medium
    resolved: >-
      2026-12-03 — record: done by the follow-up review pass (commit ddce8e2b), which wrote the conflicted remote ref through jj-lib in `push::a_conflicted_untracked_remote_ref_has_no_class`.
  - summary: >-
      The recorded fixture layout cannot carry commit-id prefix lengths, so a UI test built from it still reads commit prefix 0 (T46).
    evidence: |-
      `RecordedGraphLayout` has no field for it (`commitIdPrefixLengthOf` keeps the base class's 0); `fixtureLayoutJson` therefore does not record it. Adding an optional field is a change to `app/lib/src/features/graph/recorded_graph_layout.dart`, outside this test story.
    location: >-
      app/test/helpers/recorded_fixture_layout.dart
    severity: low
    resolved: >-
      2026-12-03 — fixed (plan-14-24-closing-run, commit 971cc77f): `RecordedGraphLayout` takes optional commit-id prefix lengths; real-shapes.json re-recorded with them.
  - summary: >-
      `FakeProjectRepo.read` logs, counts and awaits `readBehind` before it refuses a read after close; a real closed handle refuses before doing anything.
    evidence: |-
      Pre-existing order (app/test/helpers/fake_projects.dart, `read`): tests that count reads or read the log see a refused read as an attempted one. Moving `_throwIfClosed` first may change tests that rely on the logged attempt.
    location: >-
      app/test/helpers/fake_projects.dart
    severity: low
    resolved: >-
      2026-12-03 — fixed (plan-14-24-closing-run, commit ac596049): `read` and `trackBookmarks` refuse after close before they wait, count or log; a close asked mid-read still refuses.
  - summary: >-
      A read or a verb that reaches a repository after its close now rejects with `StateError` in the stand-in, as the real handle always did; no test shows how the product's readers take it.
    evidence: |-
      Follow-up review pass 2026-12-03: `ProjectSession._read` (app/lib/src/features/projects/project_session.dart) and `UndoTimelineModel` catch only `ZanshinFfiException`, so an unawaited read that lands after `close()` would surface an uncaught `StateError`. Unverified: it needs a test (or trace) that shows a reader can still run after the session closed its repository; if one can, the product needs the fix, not the stand-in.
    location: >-
      app/lib/src/features/projects/project_session.dart
    severity: medium (unverified)
    resolved: >-
      2026-12-03 — rejected (plan-14-24-closing-run): a refresh after dispose gets the StateError, but the session's serial queue catches it and UndoTimelineModel catches every error, so nothing is observable; guard test committed in e3c761c8.
---

<intent-contract>

## Intent

**Problem:** Stand-ins (`FakeProjectsEnvironment`, `FakeProjectRepo`, `FakeRemoteSync` and the push answers tests feed it) carry rules of their own that nothing checks against the real worker, and every UI layout fixture has key = change id = commit id, so defects that depend on the difference stay hidden.

**Approach:** Add one deterministic recorded repository shaped like a real one (`test-fixtures/repos/real-shapes.tar`, built by `cargo xtask gen-fixture`), a Dart helper that opens it with a real worker, a layout recorded from it for UI tests, and conformance tests that run one set of expectations against each stand-in and the real thing. Correct each stand-in the conformance test finds wrong.

## Boundaries & Constraints

**Always:**
- Witness rule: every stand-in correction is seen failing first (its conformance case red against the old stand-in). R5's mutation of `configUnset` is run once by hand and reverted; the plan's notes say so.
- The new fixture is a plain `.tar`; two generator runs give byte-identical archives (operation and commit timestamps, randomness seed, working-copy file states, tar headers and entry order pinned).
- Real-worker Dart tests in `app/test` follow `worker_project_repos_test.dart`: `ZanshinWorker.start()` in `setUpAll`, temp folders, `skip: unpinnedJjConfigSkip` where they write config; they run through `cargo make test-app <paths>`.
- Matching the jj CLI's observable behaviour is decided: a fed push answer that differs from the real plan is corrected to the real plan.

**Never:**
- No change to the existing archives (`tiny-3-commits`, `medium-1k-commits`, `large-10k-commits`) or the tests that read them; `backend_graph_layout_test.dart`'s inline extraction stays.
- No stand-in replaced by the real worker in widget tests; widget tests stay fast.
- No new dependency, no FFI verb, no product (`app/lib`, `packages/*/lib`, `crates/*/src` outside `xtask`/`test-helpers`) change. If a stand-in correction turns a widget test red because the product mishandles what the real thing does, record it in `deferred:` with the evidence and keep the stand-in correct; do not fix product code here.
- No edit to the epic file (a ticket file; the workflow forbids writing ticket files): R8's C2 wording goes to `deferred:` for the story loop.
- Not here: a Dart mutation tool; push modes other than bare, tracked, all, deleted; the fixes of 14.4, 14.5, 14.17, 14.19 (they use this fixture later).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Generator twice | `gen-fixture` for `real-shapes` into two temp dirs | archives byte-identical | test fails naming the first differing entry |
| Unset missing key | `configUnset(repo, key the scope lacks)` | fake and real both throw `ZanshinFfiException` code `jj.config_not_found` | — |
| Call after close | `read()`, `trackBookmarks([...])`, `handle.status()` after `close()` | fake and real both reject with `StateError` | — |
| Cancelled dry run | a push dry run cancelled while it runs | its plan, no failure (the bridge's dry run has no cancel checkpoint) | — |
| Cancelled push | a push cancelled while git runs | `GitPushResult.failure.kind == cancelled`, message as the bridge sends (`Cancelled`) | — |
| Cancelled fetch | a fetch cancelled while git runs | refuses with `jj.cancelled` | — |

</intent-contract>

## Code Map

- `crates/xtask/src/tasks/gen_fixture.rs` -- generator; add `FixtureSize::RealShapes` (`--size real-shapes`, also in `--all`), a builder, a plain-tar writer with sorted entries and pinned headers. Reuse `make_settings` (add `debug.commit-timestamp`, `debug.operation-timestamp`), `write_commit`/`sig` patterns. Settings keys verified in jj-lib `settings.rs:174-177`.
- jj-lib 0.47.1 at `/Users/ralph.bergmann/development/sdks/cargo/registry/src/index.crates.io-1949cf8c6b5b557f/jj-lib-0.47.1/src/` (CARGO_HOME is `/Users/ralph.bergmann/development/sdks/cargo`): `local_working_copy.rs:2605-2662` -- `reset`/`recover` write file states with mtime 0, size 0; use `recover` after the checkout so `tree_state` holds no real mtimes.
- `crates/test-helpers/src/lib.rs` -- `extract_fixture` (l.42) reads `.tar.zst` only: read `<name>.tar` when it exists. Patterns to copy into the generator: `add_divergent_twin` (l.564, `set_change_id`), `describe_commit` (l.516, hides the old commit), `conflicted_merge` (l.633, `merge_commit_trees`), `set_remote_bookmark` (l.699), `set_tag` (l.686), `ref_target`.
- `crates/zanshin-jj/tests/it/main.rs` + new `tests/it/real_shapes.rs` -- R1 check through `Repo::open`, `eval_revset`, `list_bookmarks`, `list_tags` (`crates/zanshin-jj/src/repo.rs`); first line `test_helpers::pin_test_env()`.
- `test-fixtures/repos/README.md` -- add the new archive, its shapes, plain-tar reason, determinism.
- `app/test/features/graph/backend_graph_layout_test.dart:44-55` -- the existing `tar -xf` extraction pattern (read-only reference).
- `app/test/features/projects/worker_project_repos_test.dart:252-277` -- canonical real-worker setup; `app/test/helpers/pinned_jj_config.dart` -- `unpinnedJjConfigSkip`.
- `packages/zanshin_core/lib/src/worker/repo_handle.dart` -- `show(revset:)` (l.2285; a divergent change id symbol is refused, use `divergent()` or commit ids), `graphLayout` (l.271), `evolog`, `bookmarkTrack`, `gitPush` (l.941), `close` (l.131: `_closed` set synchronously; later verbs throw `StateError('RepoHandle is already closed')`).
- `app/lib/src/features/graph/backend_graph_layout.dart`, `recorded_graph_layout.dart` (constructor l.21-60, flags l.129-136), `graph_layout.dart` (abstract API l.22-175) -- dump a real layout through the `GraphLayout` API; rebuild it with the `RecordedGraphLayout` constructor.
- `app/test/features/graph/graph_card_test.dart:97-131` -- `pumpCard(tester, layout, controller)` + `RecordingController` (calls with keys); `textOf(card, GraphCardSlot.id)`.
- `app/test/helpers/fake_projects_environment.dart` -- `configUnset` l.164-178 (already throws `jj.config_not_found`), `onConfigSet` (the fake stores nothing; a test scripts what jj lists). Real: `DesktopProjectsEnvironment` in `app/lib/src/features/projects/projects_environment.dart:164`; pattern `app/test/features/settings/settings_real_worker_test.dart:29-37`.
- `app/test/helpers/fake_projects.dart` -- `FakeProjectRepo.handle` l.201, `read` l.220, `trackBookmarks` l.235, `_throwIfClosed` l.256 (throws `ffi.invalid_handle`; the real `_WorkerProjectRepo` in `app/lib/src/features/projects/worker_project_repos.dart:88` rejects with `StateError`).
- `app/test/helpers/fake_remote_sync.dart` -- `push` l.172-190 (cancel answers `'Push cancelled'`; a held dry run ends cancelled), `_operation` l.195-243. Real: `RepoRemoteSync` (`app/lib/src/features/sync/remote_sync.dart:252-267`), `NetworkOperation` (`packages/zanshin_core/lib/src/worker/network_operation.dart`), Rust `crates/zanshin-jj/src/push.rs` l.2280-2290 (dry run returns before the checkpoint), l.2413-2465 (`cancelled()`).
- `app/test/features/sync/push_sheet_test.dart:467-547` -- `ralph()` and the Track fix-it test (l.512) + sibling (l.549).
- `app/widgetbook/folders/sync.dart:137-171` -- `_gitSwitcherPlan`, used at l.326.
- `app/test/features/sync/remote_sync_test.dart:27-55` -- colocated repo + bare `origin.git` builder (copy for the push conformance repo).
- `packages/zanshin_core/test/worker/network_operation_test.dart:58-110, 392-411` -- `slowGit` (`git.executable-path` wrapper) to hold a real push/fetch for the cancel cases.
- `app/test/features/sync/push_sheet_model_test.dart:286-303` -- "cancels the dry runs still out…" holds dry runs with `dryRunGate`; adapt to the corrected dry-run cancel rule (release the gate after dispose, assert nothing is planned).

## Tasks & Acceptance

**Execution:**
- [x] `crates/xtask/src/tasks/gen_fixture.rs` -- write the determinism test first (inline `#[cfg(test)]`: build twice into two temp dirs, compare bytes; see it red), then add the `real-shapes` builder and the pinned tar writer. Shapes in Design Notes. `generate` takes the output dir so the test can build elsewhere.
- [x] `test-fixtures/repos/real-shapes.tar` -- generate with `cargo xtask gen-fixture --size real-shapes`; commit it.
- [x] `crates/test-helpers/src/lib.rs` -- `extract_fixture` reads `<name>.tar` when present, else `.tar.zst`.
- [x] `crates/zanshin-jj/tests/it/real_shapes.rs` (+ `mod` in `main.rs`) -- R1: opens the fixture and finds every listed shape (Design Notes). The hidden commit is found through the evolog of its rewritten change, not a hard-coded id.
- [x] `app/test/helpers/fixture_repos.dart` -- `openFixtureRepo(worker, name)`: system `tar -xf ../test-fixtures/repos/<name>.tar` into a temp folder, `worker.openRepo`, tear-downs registered; returns path and handle.
- [x] `app/test/fixtures/real_shapes_test.dart` -- R3: through the helper, `show(revset: 'divergent()')` gives two commits with one change id.
- [x] `app/test/helpers/recorded_fixture_layout.dart` + `test-fixtures/layouts/real-shapes.json` + `app/test/features/graph/real_shapes_layout_test.dart` -- R4: a real-worker test lays out the fixture (revset `all() | <hidden commit>`), dumps it through the `GraphLayout` API and compares with the committed JSON (rewrites it when `ZANSHIN_RECORD_LAYOUTS=1`); `recordedFixtureLayout('real-shapes')` rebuilds a `RecordedGraphLayout` from it; a widget test pumps `GraphCard` for the divergent node and for a plain node and reads the card: the tapped key is the commit id resp. the change id, the id slot shows the change id (with `/offset` on the divergent one), and key, change id and commit id differ as jj says.
- [x] `app/test/conformance/projects_environment_conformance_test.dart` -- R5: one expectation list (list of an unset name is empty; set at repo scope then list shows one repo entry; unset of that key succeeds and list is empty again; unset of a missing key throws `jj.config_not_found`) run against `FakeProjectsEnvironment` (its harness scripts `onConfigSet` as tests do) and `DesktopProjectsEnvironment(realWorker)` on a temp repo. Then by hand: make the fake's `configUnset` succeed on a missing key, see the case fail, revert.
- [x] `app/test/conformance/project_repo_conformance_test.dart` + `app/test/helpers/fake_projects.dart` -- R6: `read`, `trackBookmarks`, `handle.status()` after `close()` reject the same way for `FakeProjectRepo` and `WorkerProjectRepos(realWorker).open(path)`. Expected red against today's fake (`ffi.invalid_handle`); then the fake rejects with `StateError('RepoHandle is already closed')` once its close was asked for (its `handle` getter too). Run the app tests that use `FakeProjectRepos` (`test/features/projects`, `test/features/home`, `test/app`).
- [x] `app/test/helpers/push_answers.dart`, `app/test/features/sync/push_sheet_test.dart`, `app/widgetbook/folders/sync.dart` -- move `ralph()` to the shared helper; make `_gitSwitcherPlan` public (`gitSwitcherPlan`); give the Track fix-it test (and any test that needs the unclassified row) its own answer whose doc names the shape (a `main@origin` whose target is not a single commit, so no class).
- [x] `app/test/conformance/remote_sync_conformance_test.dart` -- R7: build a colocated repo + local bare `origin` matching Ralph's repository (`fresh` new, `main` ahead of an untracked `main@origin`; then tracked via `bookmarkTrack`); for bare, tracked, all, deleted, untracked and tracked, compare the real `RepoRemoteSync` dry-run plan with `ralph()` and `gitSwitcherPlan` through a projection (remote, kind, name, actionKind, action with hex ids replaced, path, refusal / explicitRefusal kind+message+hint, `untracked` class). Correct the fed answers (and tests that read them) to the real plans, including `main@origin`'s class. Cancel cases from the matrix against the fake and the real sync (real push/fetch held by a slow `git.executable-path` wrapper; the dry run cancelled right after it starts).
- [x] `app/test/helpers/fake_remote_sync.dart`, `app/test/features/sync/push_sheet_model_test.dart` -- cancel rule as the real: push failure message `Cancelled`; a cancelled dry run is not ended early and answers its plan. Adapt the dry-run cancel test (release the gate after dispose; nothing more is planned).
- [x] `_bmad-output/project-context.md` -- Testing Rules: a stand-in with a conformance case (`app/test/conformance/`) gets the case for a correction in the same story; Fixtures: the `real-shapes.tar` fixture, `openFixtureRepo`, the recorded layout.
- [x] plan `deferred:` -- the C2 wording for the epic (R8), for the story loop to apply.

**Acceptance Criteria:**
- Given `cargo xtask gen-fixture --size real-shapes`, when a test opens `test-fixtures/repos/real-shapes.tar`, then it finds a divergent change with a bookmark on its second commit, a hidden commit a revset shows, a tag and a bookmark of one name on different commits, a merge, a conflicted commit, an immutable commit with a mutable child, and `origin` with one tracked bookmark behind its local bookmark and one untracked bookmark.
- Given the generator builds the fixture twice, when the archives are compared, then they are byte for byte the same.
- Given `openFixtureRepo(worker, 'real-shapes')`, when a test reads the divergent change, then it gets two commits with one change id.
- Given the recorded layout, when a UI test pumps a card from it, then the card's key, change id and commit id differ wherever jj's do.
- Given the three conformance tests, when they run against the stand-in and the real worker, then both pass; and the notes record each case seen red against the old stand-in, plus the hand-run `configUnset` mutation.
- Given the done story, when `project-context.md` Testing Rules is read, then it says a stand-in a later story corrects gets its conformance case in that story; the C2 wording is in `deferred:`.

## Implementation Notes

**Run constraints (story loop, 2026-12-03):**
- Do NOT run `cargo make test`, `test-full` or `coverage`; verify with the targeted commands under Verification and record each command and outcome below under "Checks run".
- Witnesses: under "Witnesses" below, list each test seen failing without its change, with the failure line (assertion). Work test-first; where a test comes after its change, take the change back for one run and put it back.
- The disk has under 2 GB free: targeted builds only, no copies of `target/`, delete temp folders.
- Edit files with Edit/Write only, never with sed, perl, python or heredocs through Bash. Run every command synchronously (never in the background). Do not commit; the orchestrating run commits.
- Comments say why, never name stories or epics (project-context.md, Code Quality).

**Witnesses (each seen failing without its change):**
- Generator determinism (`real_shapes_builds_byte_identical_archives`): red with the builder written but neither `debug.*-timestamp` pinned nor the tar writer pinned (`append_dir_all`): "the archives differ at ./ (other side: ./)". Green after pinning both.
- R4 recorded layout: the card tests ran red with `recordedFixtureLayout` dropping the change and commit ids (the key stands in, as in the older recordings): "Expected: not 'b997837fb430…' Actual: 'b997837fb430…'" (divergent) and "Expected: not 'zwzzlqyv…' Actual: 'zwzzlqyv…'" (plain). Put back, green.
- R5 hand mutation: the fake's `configUnset` made to succeed on a missing key (`if (false && …)`), run once, reverted: "unsetting a key the scope lacks throws jj.config_not_found [E] Expected: throws <Instance of 'ZanshinFfiException'> with `code`: 'jj.config_not_found' Actual: <Instance of 'Future<void>'>". The other R5 cases passed against both before any change (the fake was already right).
- R6, against the old `FakeProjectRepo`: all three cases red, e.g. "read after close is refused [E] Expected: throws <Instance of 'StateError'> with `message`: 'RepoHandle is already closed' … threw ZanshinFfiException:<ZanshinFfiException(ffi.invalid_handle: the repository is closed)>"; the handle case "threw … ffi.invalid_handle: a fake repository has no worker handle". The real worker passed all three. Green after the fake throws `StateError('RepoHandle is already closed')` once its close was asked for (`read`, `trackBookmarks`, the `handle` getter).
- R7 plans, against the old `ralph()` and `_gitSwitcherPlan`: 12 of 16 cases red, e.g. "ralph(), main@origin untracked, bare [E]" (the real bare plan has `main` refused with the class `localAhead` and the move "move forward from <id> to <id>"; ralph had no main row), "ralph(), main@origin untracked, tracked [E] Expected: [] Actual: ['origin | bookmark | fresh | add | …']", "ralph(), main@origin tracked, deleted [E] Expected: [] Actual: [main forward]", "gitSwitcherPlan, main@origin tracked, bare [E]" (order main before fresh; jj lists fresh first). Green after both answers follow the real plans.
- R7 cancel rule, against the old `FakeRemoteSync`: "a dry run cancelled while it runs answers its plan [E] Expected: null Actual: <Instance of 'PushFailure'>"; "a push cancelled while git runs fails as cancelled [E] Expected: (PushFailureKind.cancelled, Cancelled) Actual: (PushFailureKind.cancelled, Push cancelled)". The real `RepoRemoteSync` passed all three cancel cases. The fetch case failed against the fake only through the test's own order (the cancel completed the result before anything listened); the test now listens first, which both sides pass.
- Tests that read the corrected stand-ins, seen red after the correction and adapted: the two Track fix-it tests in `push_sheet_test.dart` (the classified `main` row has no refused text: "Bad state: No element") now use `ralphUnclassified`; after Track they read the tracked conflicted remote's refusal instead of a forward move. `push_sheet_model_test.dart` "cancels the dry runs still out and plans nothing more" timed out against the corrected fake (a cancelled dry run no longer ends early); it now releases the gate after `dispose()` and checks that only the cancels were logged.
- R1 and R3 are new reads of the new fixture, not corrections; no old behaviour to see them fail against.
- Review fix, the bridge rule the corrected fake copies: `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan` (cancel before the call, `dry_run: true`: no failure, `main` planned on both remotes, nothing recorded, no git ran). Red once against a cancel checkpoint added before the dry run's return in `crates/zanshin-jj/src/push.rs`: "assertion failed: outcome.failure.is_none()". Checkpoint taken back (push.rs has no diff), green.
- Review fix, `push_sheet_model_test.dart`'s Track tests: `switcher` (an unclassified `main` that turned into a forward move after Track, a sequence jj never produces) is replaced by `ralphUnclassified`; after Track the test reads the conflicted remote's refusal and an unsent `main`. The failed-Track tests use `ralphUnclassified` over a sync that never sees a Track.
- Review fix, timestamps: `debug.*-timestamp` now pin base + 1 hour (after every `sig(n)`), so "Write notes" and `@` are no longer older than `c3` and their hidden predecessor. Fixture regenerated, layout re-recorded.
- Follow-up pass, `ralphUnclassified`'s answer after Track: `push::a_conflicted_untracked_remote_ref_has_no_class` now also tracks the conflicted ref and plans `--all`. Run once asserting the stand-in's old kind: "assertion `left == right` failed left: LocalConflicted right: RemoteConflicted" (tracking merges the conflicted target into the local bookmark, and jj checks the local target first). The stand-in and the two Track tests now follow the bridge: `localConflicted`, "Bookmark main is conflicted", the `jj bookmark list` hint.
- Follow-up pass, the recording's reader: the new round trip in `real_shapes_layout_test.dart` ("the layout read back from the recording records the same") ran red against the reader: "Expected: ... "value": 9999936000 ... Actual: ... "value": -733779968" (the bucket's millisecond timestamp went through an `Int32List`). Green after the reader keeps bucket values in a `List<int>`.
- Follow-up pass, witness check: every entry above names a test that fails on its change. Two changes had none: the reader of the recording (only ids were read back) and `ralphUnclassified`'s tracked answer (no check against the bridge); both have one now (the two entries above).

**Checks run:**
- `cargo test -p xtask` — 53 passed (includes the determinism test).
- `cargo xtask gen-fixture --size real-shapes` — 245760 bytes; rerun after the clippy refactor of the builder gave the same `shasum` (0f6e414a…).
- `cargo test -p zanshin-jj --test it real_shapes::` — 6 passed.
- `cargo test -p test-helpers` — 3 + 2 + 1 passed; `cargo test -p zanshin-jj --test it graph::` — 41 passed and `view::` — 18 passed (existing `.tar.zst` archives still read).
- `cargo clippy -p xtask -p test-helpers -p zanshin-jj --all-targets -- -D warnings` — clean; `cargo fmt --all --check` — clean.
- `cargo make test-app test/fixtures test/conformance test/features/graph/real_shapes_layout_test.dart test/features/graph/graph_card_test.dart test/features/sync test/features/projects test/features/home test/app test/widgetbook` — 1286 passed.
- `cargo make test-app test/features/settings test/features/window` (the other users of `FakeProjectRepos`) — 231 passed.
- `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed app` — clean.
- After the review fixes: `cargo test -p xtask real_shapes` — 1 passed; `cargo test -p zanshin-jj --test it real_shapes::` — 6 passed; `network_cancel::` — 14 passed; regenerated `real-shapes.tar` twice, same `shasum` (60f9f267…), 246784 bytes; clippy and fmt clean; `cargo make test-app test/features/graph/real_shapes_layout_test.dart test/fixtures test/conformance test/features/sync/push_sheet_test.dart` — 98 passed; `test/features/sync/push_sheet_model_test.dart` — 40 passed; dart analyze 0 findings.

- Follow-up pass: `cargo test -p zanshin-jj --test it push::` — 44 passed; `real_shapes::` — 6 passed; `cargo clippy -p zanshin-jj -p xtask --all-targets -- -D warnings` — clean; `cargo fmt --all --check` — clean (after `cargo fmt --all` wrapped one new line); `cargo make test-app test/features/graph/real_shapes_layout_test.dart test/features/sync test/conformance test/widgetbook` — 727 passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --output=none --set-exit-if-changed .` in `app` — 0 changed.
- Follow-up pass, the IDE's findings (`member_ordering`, `avoid_long_functions`, `avoid_high_cognitive_complexity`, `prefer_typedefs_for_callbacks`, `specify_nonobvious_*`): the gate's analyze step reports none, before and after this pass; `dart analyze --plugins` on the named files reports none either. The plugins do run on the command line: a probe file with a `void Function(int)` parameter and a public function after a private one got `PREFER_TYPEDEFS_FOR_CALLBACKS` and `MEMBER_ORDERING` (file deleted). The named files have no function-type parameter and `push_sheet_test.dart` has no `eKey`, so the IDE showed findings on code the story later changed. Nothing to fix.

**Determinism notes:** two runs on one machine give the same bytes. The internal git repository's `core.ignorecase` and `core.precomposeunicode` come from the file system the generator runs on, so a run on another file system can change those bytes (test-fixtures/repos/README.md says so). Pinning `debug.*-timestamp` in the shared `make_settings` changes nothing for the committed `.tar.zst` archives, which were not regenerated.

## Plan Change Log

## Review Triage Log

### 2026-12-03 — Review pass
- verdicts: 32 findings — high 0, medium 7, low 18, false 6, maybe-false 1
- findings:
  - `[low]` `[patch]` (blind) `archive_workspace_pinned` writes the committed tar in place — fixed: `<name>.tar.tmp`, `sync_all`, rename.
  - `[medium]` `[patch]` (blind) `debug.commit-timestamp` = base time made "Write notes" and `@` older than their parent and their hidden predecessor — fixed: both `debug.*-timestamp` pin base + 1 hour; fixture regenerated (60f9f267…), layout re-recorded.
  - `[low]` `[reject]` (blind) nothing checks the committed tar against the generator — a byte check would fail on another file system (`core.ignorecase`, `core.precomposeunicode`); the README says to regenerate with the generator, and `real_shapes::` checks the committed content.
  - `[false]` `[reject]` (blind) the real `ralph()` shape lost Push-sheet widget coverage — classified `localAhead` rows and their forward move are pumped in `push_sheet_test.dart` ("push without thinking about tracking", l.857-882); with a classified row jj's plan shows no Track fix-it, so "Track re-plans to a forward move" was never the real journey.
  - `[medium]` `[defer]` (blind) `ralphUnclassified` is hand-written; a check is cheaper than "two fetches" — deferred with the new evidence (a conflicted remote ref can be written through jj-lib in a Rust case).
  - `[maybe-false]` `[reject]` (blind) the new `PushMode.custom` arms are unchecked rules — the intent excludes push modes other than bare, tracked, all and deleted.
  - `[low]` `[reject]` (blind) the `_rows` projection drops status, rejection, change ids, `created`, `failure` — ids differ per run and status is constant on a dry run; widening the projection is more than a direct fix.
  - `[medium]` `[patch]` (blind) the real-worker dry-run cancel case can pass without exercising a cancel — fixed with `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan` (seen red against an added checkpoint); the Dart case's comment names it.
  - `[low]` `[reject]` (blind) the real-repo git calls read system config; the slow-git `sleep 30` outlives its test — `test-app` pins `GIT_CONFIG_GLOBAL=""`; the lingering `sleep` touches nothing and the run passed (1517 tests in 2 min).
  - `[low]` `[patch]` (blind) README § Format and project-context's first Fixtures bullet still say zstd only — fixed both.
  - `[low]` `[patch]` (blind) README's regeneration block lists `--size real-shapes` as extra and does not warn that `--all` rewrites the plain tar — fixed.
  - `[low]` `[patch]` (blind) `real_shapes.rs` doc claims every README shape; the v1 test name says "changes" — doc lists the checked shapes; test renamed `…_different_commits`.
  - `[low]` `[patch]` (blind) the project-context "Today: …" inventory goes stale and restates the bullet above — dropped.
  - `[low]` `[patch]` (edge) tar written in place — same fix as the first row.
  - `[medium]` `[patch]` (edge) real dry-run cancel case vacuous — same fix as above.
  - `[low]` `[defer]` (edge) the recording drops `commitIdPrefixLength` (T46: "the commit prefix is always 0") — `RecordedGraphLayout` has no field for it (`commitIdPrefixLengthOf` defaults to 0); adding one is a product change outside this story; deferred.
  - `[low]` `[reject]` (edge) `Uint8List` truncates a missing-parent count above 255 — unreachable for this fixture (its counts are 0).
  - `[low]` `[reject]` (edge) only repo scope exercised; the scripted `onConfigSet` ignores scope — user-scope writes fail under the pinned `JJ_CONFIG=""`, so the real side cannot run them.
  - `[low]` `[defer]` (edge) `FakeProjectRepo.read` logs and counts a read before refusing it after close — pre-existing order (tests read the log of attempted reads); deferred.
  - `[low]` `[patch]` (edge) project-context claims conformance covers the `ralph()` tests feed — fixed with the inventory sentence's removal.
  - `[medium]` `[patch]` (verification-gap) dry-run cancel rule unpinned on the real side — same fix as above (Rust test).
  - `[medium]` `[patch]` (verification-gap) `push_sheet_model_test`'s `switcher` feeds a shape jj never produces — fixed: Track tests use `ralphUnclassified`, post-Track assertions read the conflicted refusal; failed-Track tests use `neverTracked()`.
  - `[low]` `[patch]` (verification-gap other) tar written in place — same fix as the first row.
  - `[low]` `[reject]` (verification-gap other) the R6 handle case cannot tell the fake's getter throw from the real verb throw — the fake has no `RepoHandle` to return; both refuse with the same `StateError` at the call site the case exercises.
  - `[low]` `[defer]` (intent) C2 in the epic is not edited — the workflow forbids writing ticket files; the wording is in `deferred:` for the story loop.
  - `[medium]` `[defer]` (intent) the Track fix-it answer is not checked against a real plan — same root as the `ralphUnclassified` row; deferred there.
  - `[low]` `[reject]` (intent) "equal" is equality after a projection — same as the projection row.
  - `[false]` `[reject]` (intent) R5's set/list cases test the test's script — the fake stores nothing by design and tests script jj's answer; the case checks that script against jj, and the fake's own rule (unset of a missing key) has its witness.
  - `[false]` `[reject]` (intent) "behind" may mean local behind remote — the story says the remote bookmark "is behind"; the fixture's `main@origin` is one behind `main`.
  - `[false]` `[reject]` (intent) the existing equal-id UI fixtures are unchanged — the story keeps the widget tests on their stand-ins and asks only for a recorded layout a UI test uses.
  - `[false]` `[reject]` (intent) pinning the timestamps in the shared `make_settings` affects a later `--all` of tiny and medium — those archives were never reproducible (their working-copy commit and operations carry real times); none was regenerated.
  - `[false]` `[reject]` (intent) the catalogue's Git switcher sheet changed visibly — the change is the stand-in's data following jj's plan, which the story asks for; the visual check is already in `deferred:`.

### 2026-12-03 — Review pass (follow-up)
- verdicts: 32 findings — high 0, medium 6, low 13, false 8, maybe-false 5
- findings:
  - `[medium]` `[patch]` (blind) the Push-sheet Track tests run on `ralphUnclassified`, which nothing checks — grouped with the verification-gap row below; fixed there.
  - `[false]` `[reject]` (blind) no test covers Track turning `main` into a forward move — carried: with a classified row jj's plan shows no Track fix-it; classified forward moves are pumped in "push without thinking about tracking".
  - `[maybe-false]` `[reject]` (blind) the conformance check skips custom and named plans and drops fields from `_rows` — carried: the intent excludes push modes other than bare, tracked, all and deleted; the projection row was rejected.
  - `[medium]` `[patch]` (blind) the real-worker dry-run cancel case never holds a dry run — carried: pinned in Rust by `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan` on the first pass.
  - `[false]` `[reject]` (blind) the config conformance test checks the test's own `onConfigSet` script — carried: the fake stores nothing by design; its own rule has its witness.
  - `[maybe-false]` `[defer]` (blind) after close the fake now throws `StateError`, which `ProjectSession._read` and `UndoTimelineModel` do not catch — the real handle always threw it, so the stand-in is right; whether a reader can run after close is open; deferred as medium (unverified) with what would settle it.
  - `[low]` `[patch]` (blind) rewritten doc comments in `app/widgetbook/folders/sync.dart` still name Story 11.22 — dropped from the two rewritten lines.
  - `[low]` `[patch]` (blind) `PINNED_TIME`'s comment claims it comes after every `sig(n)` of every fixture — the comment now says real-shapes, and that the larger fixtures' archives predate the pin.
  - `[low]` `[reject]` (blind) nothing ties the committed `real-shapes.tar` to the generator — carried: a byte check fails on other file systems; `real_shapes::` checks the committed content.
  - `[low]` `[patch]` (blind) README says 0644 for files; executables get 0755 — README corrected.
  - `[maybe-false]` `[reject]` (blind) "14 commits (one hidden)" undercounts: `init`'s working-copy commit is hidden too — would need a count of the store's commits; if true it is a low doc slip.
  - `[low]` `[patch]` (blind) README does not say `f1` is immutable — README says jj's default `immutable_heads()` makes it so.
  - `[low]` `[patch]` (blind) `real_shapes.rs` doc: "API:the" and an over-long line — rewrapped with the space.
  - `[low]` `[reject]` (blind) fixture paths assume the working directory `app/` — `cargo make test-app` runs there, as `backend_graph_layout_test.dart` already assumes; a resolver is more than a direct fix.
  - `[low]` `[reject]` (blind) `extract_fixture` silently prefers `.tar` when both archives exist — no fixture has both; a both-exist check is a new guard.
  - `[low]` `[defer]` (edge) the recording drops `commitIdPrefixLength` — carried: already in `deferred:`.
  - `[maybe-false]` `[defer]` (edge) the `StateError` reaches readers that catch only `ZanshinFfiException` — same entry as the blind row above.
  - `[maybe-false]` `[reject]` (edge) custom mode and `gitSwitcherPlan`'s named branch are not compared — carried: the intent excludes custom mode.
  - `[false]` `[reject]` (edge) the slow-git wrapper runs git first, so the case passes "cancelled" for a push that reached origin — the wrapper follows `slowAfterGit` in `packages/zanshin_core/test/worker/network_operation_test.dart`; the case pins the bridge's answer to a cancel while git runs, which is the fake's rule; the run passed.
  - `[medium]` `[patch]` (verification-gap) `ralphUnclassified`'s answer after Track is unchecked and likely wrong — confirmed: `push::a_conflicted_untracked_remote_ref_has_no_class` now tracks the ref and was red against `RemoteConflicted` ("left: LocalConflicted right: RemoteConflicted"); the stand-in and both Track tests now read `localConflicted`, "Bookmark main is conflicted" and the `jj bookmark list` hint.
  - `[medium]` `[patch]` (verification-gap) `recordedFixtureLayout`'s reader is never checked against the recording — added the round trip; it was red ("value": 9999936000 read back as -733779968, an `Int32List` truncation); bucket values now read into a `List<int>`.
  - `[low]` `[reject]` (verification-gap other) the custom arms give a named untracked `main` skip and no failure, where the bridge aborts — the intent excludes custom mode; no test ticks `main` in custom mode.
  - `[low]` `[patch]` (verification-gap other) `real_shapes.rs` "API:the" — same fix as the blind row.
  - `[false]` `[reject]` (intent) the conformance tests do not run on the new fixture — the intent asks for conformance tests against each stand-in and the real thing, not on the fixture; R3 and R4 read the fixture.
  - `[false]` `[reject]` (intent) the existing equal-id UI fixtures are unchanged — carried.
  - `[medium]` `[patch]` (intent) the Track tests changed meaning onto an unchecked answer — same fix as the verification-gap row.
  - `[medium]` `[patch]` (intent) the dry-run cancel evidence sits in the Rust bridge, for a cancel before the start — carried.
  - `[false]` `[reject]` (intent) the config fake's case checks the test's script — carried.
  - `[low]` `[reject]` (intent) the fake throws from the `handle` getter, the real handle from the verb — carried.
  - `[false]` `[reject]` (intent) `make_settings` pins timestamps for every size — carried.
  - `[false]` `[reject]` (intent) the widgetbook catalogue is treated as a stand-in — the story names `_gitSwitcherPlan` in `widgetbook/folders/sync.dart` among the answers to check.
  - `[low]` `[reject]` (intent) agreement is checked after a projection — carried.

## Design Notes

**Fixture DAG** (each commit with pinned signature; several transactions so the op log is real; files so trees differ):
`c1` "Initial commit" (README.md) ← tag `v1`; `c2` "Add parser" on c1 ← `main@origin` tracked (trunk → immutable); `c3` "Fix parser" on c2 ← local `main` (mutable child of immutable c2); `f1` on c2 ← `feature@origin` untracked, no local `feature`; `s1`/`s2` on c3 writing one file differently; conflicted merge of s1+s2 (`merge_commit_trees`); a clean merge of s1 and a docs commit; divergent change on c3: first commit, then a twin with the same change id, bookmark `refactor` on the twin; bookmark `v1` on c3; a commit described, then re-described in a later operation (old commit hidden); `@` an empty change on top of the re-described commit, checked out, then `recover` so `tree_state` holds no real mtimes. Remote `origin` added to the git config with a non-routable URL (`https://example.invalid/real-shapes.git`); no test reaches it.

**Determinism:** set `debug.commit-timestamp`, `debug.operation-timestamp`, keep `debug.randomness-seed`; write the tar by walking the tree sorted, headers with mtime = the base timestamp, uid/gid 0, empty user/group names, mode 0o755 for dirs, 0o644 (0o755 when executable) for files. Extracted file mtimes then equal the header value. If some bytes still move (for example a gix file written from the user's global git config), the plan's notes name them and why.

**Conformance shape** (one list, two subjects):
```dart
for (final subject in <Subject>[fakeSubject, realSubject]) {
  group(subject.name, () { setUp(subject.setUp); for (final c in cases) test(c.name, () => c.run(subject.env)); });
}
```
The real subject is skipped only where `unpinnedJjConfigSkip` applies.

## Verification

**Commands:**
- `cargo test -p xtask` -- the determinism test passes.
- `cargo test -p zanshin-jj --test it real_shapes::` -- R1 passes.
- `cargo test -p zanshin-jj --test it push::` -- the conflicted untracked ref, before and after Track, as `ralphUnclassified` feeds it.
- `cargo test -p test-helpers` and `cargo test -p zanshin-jj --test it` for one module that extracts a `.tar.zst` (e.g. `graph::`) -- existing archives still read.
- `cargo clippy -p xtask -p test-helpers -p zanshin-jj --all-targets -- -D warnings`; `cargo fmt --all --check`.
- `cargo make test-app test/fixtures test/conformance test/features/graph/real_shapes_layout_test.dart test/features/graph/graph_card_test.dart test/features/sync test/features/projects test/features/home test/app test/widgetbook` -- all pass.
- `cargo make --allow-private test-dart-analyze` (the app's analyze step); `dart format --set-exit-if-changed app` (page width 120 from the root `analysis_options.yaml`).

## Auto Run Result

Status: built

**Summary:** A deterministic recorded repository shaped like a real one (`test-fixtures/repos/real-shapes.tar`, plain tar, built by `cargo xtask gen-fixture --size real-shapes` and by `--all`), a Dart helper that opens it with a real worker, a graph layout recorded from it for UI tests, and three conformance tests that run one set of expectations against a stand-in and the real worker. The conformance tests corrected `FakeProjectRepo` (calls after close reject with `StateError`), `FakeRemoteSync`'s cancel rule (push message `Cancelled`; a cancelled dry run answers its plan, pinned in Rust too), and the fed push answers `ralph()` and `gitSwitcherPlan` (now jj's real plans, `main@origin` classified `localAhead`); the Track fix-it tests got their own unclassified answer, `ralphUnclassified`. No product code changed. The story changes no product behaviour; its witnesses are listed under Implementation Notes.

**Files changed:**
- `crates/xtask/src/tasks/gen_fixture.rs` -- the `real-shapes` builder, pinned timestamps, a sorted tar writer with pinned headers (temp file + rename), the determinism test.
- `test-fixtures/repos/real-shapes.tar`, `test-fixtures/repos/README.md`, `.gitattributes` -- the fixture, its description, `*.tar` binary.
- `crates/test-helpers/src/lib.rs` -- `extract_fixture` reads `<name>.tar` before `.tar.zst`.
- `crates/zanshin-jj/tests/it/real_shapes.rs`, `main.rs` -- R1: every listed shape through the public API.
- `crates/zanshin-jj/tests/it/network_cancel.rs` -- a dry run cancelled before it starts answers its plan.
- `app/test/helpers/fixture_repos.dart`, `app/test/fixtures/real_shapes_test.dart` -- `openFixtureRepo`; R3.
- `app/test/helpers/recorded_fixture_layout.dart`, `test-fixtures/layouts/real-shapes.json`, `app/test/features/graph/real_shapes_layout_test.dart`, `app/test/features/graph/graph_card_test.dart` -- R4: recording, reader, card tests (`pumpCard` takes `node:`).
- `app/test/conformance/{projects_environment,project_repo,remote_sync}_conformance_test.dart` -- R5, R6, R7.
- `app/test/helpers/fake_projects.dart`, `fake_remote_sync.dart`, `push_answers.dart` -- the corrected stand-ins and the shared answers.
- `app/test/features/sync/push_sheet_test.dart`, `push_sheet_model_test.dart` -- tests moved to the corrected answers.
- `app/widgetbook/folders/sync.dart` -- `gitSwitcherPlan` public and following jj's plans.
- `_bmad-output/project-context.md` -- Testing Rules (conformance case with the correction), Fixtures (the plain tar).

**Review:** 32 findings (thorough, four lenses): 0 high, 7 medium, 18 low, 6 false, 1 maybe-false. Patches applied (entries): timestamps after the commits (medium), the dry-run cancel rule pinned in Rust (medium; three lens rows), `push_sheet_model_test`'s `switcher` replaced (medium), the tar written through a temp file, README and project-context wording, `real_shapes.rs` doc and test name. Deferred: `ralphUnclassified` real check (medium, with a cheaper route), commit-prefix lengths in the recording (low), `FakeProjectRepo.read`'s refusal order (low), the epic's C2 wording (R8), the catalogue's visual check. Rejected, each with its reason in the Review Triage Log: committed-bytes check (fails on other file systems), the custom-mode arms (intent excludes custom), the projection's dropped fields, git config isolation and the lingering `sleep`, `Uint8List` truncation (unreachable), user scope (unavailable under the pinned config), the handle getter vs verb throw; and six false findings.

**R8 not on disk in full:** `project-context.md` carries the rule; the epic's C2 is a ticket file this workflow may not write, so its new wording is in `deferred:` for the story loop.

**Follow-up review recommended:** true -- three medium entries were patched on this first pass. Unverified risk: the patched `push_sheet_model_test` Track tests and the re-recorded layout lean on `ralphUnclassified`'s tracked-conflicted refusal and the regenerated fixture, which no lens has read since the patch.

**Verification (orchestrating run, after the patches):**
- `cargo test -p xtask` -- 53 passed; `cargo test -p zanshin-jj --test it real_shapes::` -- 6 passed; `network_cancel::` -- 14 passed; `graph::` -- 41 passed; `cargo test -p test-helpers` -- all passed.
- `cargo clippy -p xtask -p test-helpers -p zanshin-jj --all-targets -- -D warnings` -- clean; `cargo fmt --all --check` -- clean.
- `cargo xtask gen-fixture --size real-shapes` -- same bytes as committed (shasum 60f9f267…).
- `cargo make test-app test/fixtures test/conformance test/features/graph/real_shapes_layout_test.dart test/features/graph/graph_card_test.dart test/features/sync test/features/projects test/features/home test/app test/widgetbook test/features/settings test/features/window` -- 1517 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed .` in `app` -- 0 changed.
- Not run (gate rule): `cargo make test`, `test-full`, `coverage`.

**Follow-up review pass (2026-12-03):** 32 findings (thorough, four lenses): 0 high, 6 medium, 13 low, 8 false, 5 maybe-false. Patched this pass: `ralphUnclassified`'s answer after Track (medium: it said `remoteConflicted`; the bridge says `localConflicted`, now pinned in `push::a_conflicted_untracked_remote_ref_has_no_class`); the recording's reader (medium: a bucket's millisecond timestamp was truncated to 32 bits; a new round-trip test caught it); low: Story references in two rewritten widgetbook comments, `PINNED_TIME`'s comment, README's file modes and `f1`'s immutability, `real_shapes.rs`'s doc line. Carried medium patches from the first pass (the dry-run cancel rule) were not patched again. Deferred: the `StateError` a reader may meet after close (medium, unverified). Rejected, each with its reason in the triage log: the README commit count (unverified, low), the `app/` working directory, the `.tar` preference, the custom-mode arms (excluded by the intent), the slow-git wrapper (false), the fixture-free conformance repositories (false), the widgetbook as a stand-in (false), and the carried rejections. Two earlier `deferred:` items are settled by this pass: the `ralphUnclassified` real check (both its plans are now checked against the bridge) and its cheap-route note. The IDE's analyzer findings are not reported by the gate's analyze step (see Checks run). Follow-up review recommended: false (a follow-up pass patched no high finding; patched counts: medium 2, low 5).

**Files changed (follow-up pass):**
- `crates/zanshin-jj/tests/it/push.rs` -- the conflicted untracked ref, tracked, is refused as a conflicted local bookmark.
- `app/test/helpers/push_answers.dart`, `app/test/features/sync/push_sheet_test.dart`, `push_sheet_model_test.dart` -- `ralphUnclassified` after Track follows the bridge.
- `app/test/helpers/recorded_fixture_layout.dart`, `app/test/features/graph/real_shapes_layout_test.dart` -- bucket values kept whole; the round-trip test.
- `app/widgetbook/folders/sync.dart`, `crates/xtask/src/tasks/gen_fixture.rs`, `crates/zanshin-jj/tests/it/real_shapes.rs`, `test-fixtures/repos/README.md` -- comment and doc corrections.

**Verification (follow-up pass):** see the last two entries of "Checks run" under Implementation Notes: `push::` 44 passed, `real_shapes::` 6 passed, clippy and fmt clean, `cargo make test-app test/features/graph/real_shapes_layout_test.dart test/features/sync test/conformance test/widgetbook` 727 passed, dart analyze 0 findings, dart format 0 changed. Not run (gate rule): `cargo make test`, `test-full`, `coverage`.

**Residual risks:** the internal git config's `core.ignorecase` / `core.precomposeunicode` follow the generating file system, so a regeneration elsewhere can move bytes; the catalogue's Git switcher sheet was not checked visually; `ralphUnclassified` stays hand-written in Dart, now checked against the bridge in Rust rather than through the real worker; whether a product reader meets the after-close `StateError` is unverified (deferred).
