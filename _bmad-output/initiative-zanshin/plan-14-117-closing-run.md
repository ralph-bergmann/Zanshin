---
title: 'Story 14.117 closing run: a push names its chosen remotes as exact name patterns'
type: bugfix
ticket: ''
created: '2026-12-15'
status: built
baseline_revision: 'b5b08244e254c6581da751c81b47af532075d551'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      Settings › Project writes the raw remote name to git.push and git.fetch, which jj reads as name patterns.
    evidence: |-
      _setRemote passes the remote's name to setString. jj (get_default_push_remotes, cli/src/commands/git/push.rs) and
      the bridge (configured_remotes, crates/zanshin-jj/src/push.rs) parse both keys as name patterns. Reproduced at the
      config level with a throwaway test against a real worker: git.push = "c++" makes the read of the default push
      remotes fail with jj.invalid_input, and git.push = "fork|origin" makes fork and origin the defaults, so a push
      without --remote goes to those two instead of the chosen remote. The choice in the Settings window itself was read,
      not run. Older than this run. The fix must also read the pattern back as a name: _RemoteDefaultRow compares the stored
      text with the remote names and shows a value with a ":" as plain text. Needs no product decision.
    location: >-
      app/lib/src/features/settings/settings_project_tab.dart, _setRemote and the row above it
    severity: medium
    resolved: >-
      2026-12-15 — fixed (at Ralph's request, commit d2be0b9f): Settings writes the remote as an exact pattern and shows
      its name; an expression shows as plain text.
  - summary: >-
      Settings offers no trunk bookmark of a default fetch remote whose name jj quotes, such as c++.
    evidence: |-
      remoteBookmarks passes 'exact:$remote' without quoting the name. Reproduced with a throwaway test against a real
      worker: handle.bookmarks(remotes: ['exact:c++']) is refused with jj.invalid_input, "Expected string". By reading,
      _namesOrNone turns that refusal into an empty list, so the Trunk select lists none of the remote's bookmarks.
      exactNamePattern gives the right pattern. Older than this run; needs no product decision.
    location: >-
      app/lib/src/features/settings/settings_view_model.dart:868
    severity: low
    resolved: >-
      2026-12-15 — fixed (at Ralph's request, commit d2be0b9f): the read takes exactNamePattern.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.117 deferred. A push to a chosen remote gives jj the raw remote name after `--remote`, and jj reads it as a name pattern. A remote named `c++` is then refused, and a push to a remote whose name is an expression, such as `fork|origin`, goes to the remotes `fork` and `origin` instead.

**Approach:** The push names each chosen remote as an exact name pattern, as the fetch does (`exactNamePattern`). The command the app shows, the remotes the bridge receives and the `--remote` flag in the Push window's chip tooltip say the same.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: any other item than this one; a change of the fetch or of the bridge; publishing to claude.ai (Ralph's, after the loop).

</intent-contract>

## Implementation Notes

Oneshot: one getter in `PushRequest`, used in two places, one tooltip, and two tests.

- Item 1 verified by reading: `resolve_remotes` (`crates/zanshin-jj/src/push.rs`) parses `--remote` as jj does (`parse_union_name_patterns`), so the bridge takes patterns and the app must send them.
- Item 1 confirmed against a real worker before the change: a push to `c++` was refused with `jj.invalid_input`, and a push to `fork|origin` wrote to `fork` and `origin` and not to the chosen remote.
- The item's glob example does not hold: `git remote add` refuses `*`, `?`, `[`, `\` and `~` in a remote name, and jj refuses a bare `{fork}` with a syntax error. The operators `|` and `&`, which git allows, are what can reach other remotes.
- The `--remote` flag in the Push window's chip tooltip was a third place that wrote the raw name; it now shows the word the command holds.

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 17 findings — high 0, medium 2, low 9, false 6, maybe-false 0
- findings:
  - Blind hunter:
    - `[medium]` `[defer]` Settings writes the raw remote name to `git.push` and `git.fetch`, which jj reads as patterns — real, reproduced at the config level with a throwaway test. Older than this run, whose item is the push to a chosen remote.
    - `[low]` `[patch]` No push test has a remote whose name takes the `exact:` form — `{fork}` added to the real-worker test.
    - `[low]` `[patch]` The command assertion was never seen failing — the change of `command` alone was taken back for one run; the results are under Witnesses.
    - `[false]` `[reject]` The plan lists checks without outcomes — about the plan file; they are written at Finalize.
    - `[false]` `[reject]` The triage log is empty — about the plan file; this entry fills it.
    - `[false]` `[reject]` The plan does not say where Story 14.117's other deferred finding went — about the plan file; this run's intent names one item.
    - `[low]` `[reject]` The doc comment of `RepoHandle.gitPush` does not say that `remotes` are patterns — true, and older than this run. The intent limits the run to its item.
    - `[low]` `[reject]` The tooltip builds the flag's text itself — both places take the word from `exactNamePattern` and `shellQuote`, and the widget test compares both. A helper for two callers adds more than it saves.
    - `[false]` `[reject]` The real-worker test does not show which remotes the push reported — jj records a remote bookmark only for a remote the push went to, and the test reads those. It failed on `fork` and `origin` before the change.
    - `[low]` `[reject]` No test has a dry run or a bulk mode with such a name — true. Both take the remotes from the same argument of the same call, so a test adds nothing that could fail on its own.
  - Edge case hunter: no findings.
  - Verification gaps: no gaps. Other findings:
    - `[medium]` `[defer]` Settings writes the raw remote name to `git.push` and `git.fetch` — the blind hunter's first finding.
  - Intent alignment:
    - `[low]` `[patch]` The shown command has no recorded failing witness — the blind hunter's third finding.
    - `[low]` `[reject]` That the stock CLI accepts the shown text is inferred — true. The bridge parses the pattern with jj-lib's own parser, as the CLI does, and the witness rule accepts a real worker.
    - `[low]` `[reject]` No test joins the window to the worker — true. Both halves meet in `PushRequest`, and each is tested on its side of it.
    - `[low]` `[reject]` Several remotes at once are checked only as text — true. Each name becomes its own pattern, and Rust tests cover the union of several.
    - `[false]` `[reject]` No `## Auto Run Result` yet — about the plan file; written at Finalize.
    - `[false]` `[reject]` No outcomes of the checks yet — about the plan file; written at Finalize.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: pass
- `cargo make test-app test/features/bookmarks` -- expected: pass
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed Dart files -- expected: nothing changed

**Witnesses:**

Seen failing before the change:

- `a push to the remote c++ goes there and to no other remote` (`app/test/features/sync/remote_sync_test.dart`, real worker): `ZanshinFfiException(jj.invalid_input: Failed to parse name pattern: Invalid string expression`.
- `a push to the remote fork|origin goes there and to no other remote` (same file, real worker): `Expected: ['fork|origin']`, `Actual: ['fork', 'origin']`.
- `a push to the remote {fork} goes there and to no other remote` (same file, real worker): `ZanshinFfiException(jj.invalid_input: Failed to parse name pattern: Syntax error`.
- `the chip of a remote named c++ shows the flag that the command holds once it is chosen` (`app/test/features/sync/push_sheet_test.dart`), the tooltip: `Expected: '--remote \'"c++"\''`, `Actual: '--remote c++'`.

Those runs stopped before the assertions on the shown command. With the change of `PushRequest.command` alone taken back for one run, the same four tests failed on it:

- `c++`: `Actual: 'jj git push --remote c++ --bookmark main'`
- `fork|origin`: `Actual: 'jj git push --remote \'fork|origin\' --bookmark main'`
- `{fork}`: `Actual: 'jj git push --remote \'{fork}\' --bookmark main'`
- the chip test, the window's footer: `Actual: 'jj git push --remote c++ --remote origin'`

`FakeRemoteSync` needs no correction: it gets the `PushRequest` before its names become patterns, and logs its command.

**Results** (with the final code):

- `cargo make test-app test/features/sync`: 509 passed
- `cargo make test-app test/features/bookmarks`: 88 passed
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart`: 42 passed
- `cargo make test-app test/l10n test/architecture`: 11 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed` on the four changed Dart files: 0 changed
- Not run: the full gate, by the gate rule; Rust checks and the parity oracle, because no Rust file and no jj verb changed; the app itself, so the tooltip and the footer were checked by the widget test only.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`d4ac511a1ee631220f1b4b9874a8059fac9bb470`): a push names each chosen remote as an exact name pattern, in what jj gets and in the command the app shows.

**Summary:** The fault was there, and worse than described: a push to a remote named `fork|origin` went to `fork` and `origin` instead, and jj refused one to `c++`. Only the glob example does not hold, because git refuses `*`, `?` and `[` in a remote name and jj refuses `{fork}` as a pattern. `PushRequest.remotePatterns` now feeds the bridge and the command, as `bookmarkPatterns` and `tagPatterns` do. The `--remote` flag in the tooltip of the Push window's remote chip had the raw name too and shows the same word now. Plain names such as `origin` look as before.

**Files changed:**
- `app/lib/src/features/sync/remote_sync.dart` -- the patterns, in the push and in its command.
- `app/lib/src/features/sync/push_sheet.dart` -- the chip's tooltip.
- `app/test/features/sync/remote_sync_test.dart` -- three pushes against a real worker.
- `app/test/features/sync/push_sheet_test.dart` -- the tooltip and the footer's command.

**Review:** four lenses, 17 findings. Patched: three findings in two entries, both low (the `{fork}` case, the witness for the command). Deferred: two findings in one entry, medium. Rejected: twelve, each with its reason in the Review Triage Log: five about the plan file's state or scope, the doc comment of `gitPush`, the tooltip's own flag text, the reported remotes, the dry run and bulk modes, the stock CLI, the window joined to the worker, and several remotes at once. Follow-up review recommended: false (patched entries: high 0, medium 0, low 2).

**Deferred findings:** two, and neither needs a decision from Ralph. Settings writes a remote's raw name to `git.push` and `git.fetch` (medium), and asks for a remote's bookmarks with an unquoted `exact:` pattern (low; found during this run, not by a reviewer).

**Residual risk:** until the first deferred finding is fixed, choosing a remote such as `fork|origin` as "Push to" in Settings still sends a push without `--remote` to other remotes.
