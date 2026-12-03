---
title: 'Story 14.1 closing run: the revset parse context takes "now" from debug.commit-timestamp'
type: bugfix
ticket: ''
created: '2026-12-03'
status: built
baseline_revision: '87ecda1b91acb5978f36310aff507b34d62dde97'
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
deferred: []
---

<intent-contract>

## Intent

**Problem:** One item Story 14.1 deferred. `RevsetConfig::parse_context` (`crates/zanshin-jj/src/revset.rs`) sets `current_time` to `jiff::Zoned::now()` and `default_ignored_remote` to `Some("git")`. The CLI's `revset_parse_context` (`frontend/src/workspace_env.rs:133,245-257` @ v0.47.1) takes "now" from `debug.commit-timestamp` (`JJ_TIMESTAMP`) when it is set, converted with `Timestamp::from_millisecond(ms).to_zoned(TimeZone::system())`, and ignores `git` only on a Git backend. A relative date revset such as `author_date(before:"1 day ago")` therefore resolves against the wrong "now" when the commit timestamp is pinned.

**Approach:** `revset_config` reads `debug.commit-timestamp` once, the way jj-lib's `UserSettings` does (a string or a TOML date-time, parsed with `jj_lib::time_util::parse_from_rfc3339`), and keeps it in `RevsetConfig`; `parse_context` builds `current_time` from it exactly as the CLI does, falling back to `Zoned::now()` when it is unset. The `default_ignored_remote` half is verified and rejected (see Implementation Notes).

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change Story 14.1's code beyond this item; thread the store through the 24 `revset_config` call sites for the `git`-remote half.

</intent-contract>

## Tasks & Acceptance

- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs` + `main.rs` -- add scenario `abandon_relative_date_pinned_timestamp`: setup pins `debug.commit-timestamp` (repo config) to `2001-01-01T00:00:00Z`, `jj new -m D`, re-pins it to `2001-02-03T04:05:06Z`, `jj new -m E`; the operation abandons `author_date(before:"1 day ago") ~ root()` (Zanshin: `resolve_revset` then `abandon`; CLI: `jj abandon '<same>'`). Run red first.
- [x] `crates/zanshin-jj/src/revset.rs` -- inline unit test: a config with `debug.commit-timestamp` gives a `parse_context` whose `current_time` is that instant; then the fix in `revset_config` / `parse_context`.

**Acceptance Criteria:**
- Given a repo whose config pins `debug.commit-timestamp`, when Zanshin and the CLI abandon `author_date(before:"1 day ago")`, then both abandon D only (E, authored on the pinned day, and the BASE commits, authored today, stay).
- Given no `debug.commit-timestamp`, when a revset is parsed, then "now" is the clock, as before.

## Implementation Notes

Oneshot: one field and its read in `revset.rs`, one oracle scenario, one unit test.

- Item verified real for `current_time`: `parse_context` used `jiff::Zoned::now()` unconditionally.
- The `default_ignored_remote` half is rejected as unobservable: it only sets the default remote filter of `remote_bookmarks()` / `remote_tags()` (jj-lib `revset.rs` `parse_remote_refs_arguments`). On a non-Git backend no remote ref can exist — remote refs come only from Git import, fetch and push, which all need the Git backend — so excluding `git` or not selects the same set. Matching it would bring the store to every parse entry point (some, such as `parse_diagnosed_at`, hold only a workspace root and name) for no visible change, and no test could witness it.
- Files touched: `crates/zanshin-jj/src/config.rs` (new `commit_timestamp`, a port of jj-lib's `to_timestamp`: string or TOML date-time, RFC 3339, an error naming the key otherwise), `crates/zanshin-jj/src/revset.rs` (`RevsetConfig.commit_timestamp`, read in `revset_config`; `parse_context` builds `current_time` from it with `to_zoned(TimeZone::system())`, as the CLI; two unit tests), `crates/zanshin-parity/tests/oracle/{scenarios,main}.rs` (scenario `abandon_relative_date_pinned_timestamp`, count 519 -> 520).
- Surprise: the first oracle draft abandoned `author_date(before:"1 day ago")` alone and both sides refused, because the root commit (1970) matches; the revset is now `… ~ root()`.
- A malformed `debug.commit-timestamp` now refuses a revset parse with a config error; the repo load's `UserSettings` already refuses it the same way, as the CLI's start-up does.

## Plan Change Log

## Review Triage Log

### 2026-12-03 — Review pass
- verdicts: 14 findings — high 0, medium 0, low 6, false 8, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The unit test cannot see the time zone: jiff's `Zoned ==` compares only the instant — added `assert_eq!(now.time_zone(), &TimeZone::system())`; seen red with the conversion switched to `TimeZone::UTC` for one run (`left: TimeZone(UTC)` / `right: TimeZone(TZif("Europe/Berlin"))`), then put back.
  - `[low]` `[reject]` (blind-hunter) AC 2 (no pin, the clock) has no dedicated test — the fallback is the baseline behaviour, unchanged, and every other revset test and oracle scenario runs through it; no defect.
  - `[false]` `[reject]` (blind-hunter) `9999-12-31T23:59:59Z` reaches the out-of-range `from_millisecond` error — `parse_from_rfc3339` already fails on it (`.to_zoned(TimeZone::fixed(offset))?`, `core/src/time_util.rs` @ v0.47.1), so jj-lib's `UserSettings` refuses it at start-up too; a timestamp that parses is a valid jiff instant, so `from_millisecond` cannot fail.
  - `[low]` `[reject]` (blind-hunter) No guard against drift of the hand-ported `to_timestamp` — a pin bump re-reads the ported jj code (project-context.md § zanshin-jj); a cross-check test adds setup for a five-line port.
  - `[low]` `[reject]` (blind-hunter) A TOML local date-time without offset is not tested — it fails in the same `parse_from_rfc3339` call the `"yesterday"` case already covers.
  - `[low]` `[patch]` (blind-hunter) The `jiff` WHY note in `crates/zanshin-jj/Cargo.toml` names only `Zoned::now()` — extended to the pinned `debug.commit-timestamp`.
  - `[false]` `[reject]` (edge-case-hunter) An out-of-range pin refuses every revset verb where the CLI panics — such a value never parses (see the third row); the CLI refuses it at start-up as a config error, as Zanshin does.
  - `[low]` `[patch]` (verification-gap) The pinned "now" test does not check the zone — same root cause and patch as the first row.
  - `[false]` `[reject]` (intent-alignment) The `git`-remote half is unaddressed and its cost overstated — the decisive reason is that it is unobservable: jj-lib reads `default_ignored_remote` only for the default remote filter of `remote_bookmarks()`/`remote_tags()`, and a non-Git repo holds no remote refs (they come only from Git import, fetch and push), so the CLI and Zanshin select the same set; no test could witness a change.
  - `[false]` `[reject]` (intent-alignment) The template call site is covered only by the unit test — both call sites use the one `RevsetConfig::parse_context` the unit test and the oracle scenario exercise.
  - `[false]` `[reject]` (intent-alignment) The config-error witness checks a path a user cannot reach — Zanshin reloads the config per call (`crate::config::load`), so a value set after the repo opened reaches `revset_config`; the CLI refuses the same value at start-up.
  - `[false]` `[reject]` (intent-alignment) The `JJ_TIMESTAMP` route has no new test — the env-to-config mapping is tested where it lives (`config.rs` test with `("JJ_TIMESTAMP", …)` -> `debug.commit-timestamp`), and the unit test covers the string form it produces.
  - `[false]` `[reject]` (intent-alignment) An out-of-range value is a config error where the CLI unwraps — unreachable, see the third row.
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result` and no commit hash yet — written at Finalize, as the workflow orders.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle abandon_relative_date_pinned_timestamp` -- expected: red before the fix, green after.
- `cargo test -p zanshin-jj --lib revset::tests` -- expected: green.
- `cargo test -p zanshin-jj --test it revset::` -- expected: green.
- `cargo clippy -p zanshin-jj -p zanshin-parity --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean.
- `cargo test -p zanshin-parity --test oracle` -- expected: green.

**Verification notes:**
- `cargo test -p zanshin-parity --test oracle abandon_relative_date_pinned_timestamp`: red on the baseline code, green after the fix.
- `cargo test -p zanshin-jj` (lib 470 passed; `it` 1614 passed, 1 ignored; doctests 0): green.
- `cargo test -p zanshin-parity --test oracle`: 599 passed.
- `cargo clippy -p zanshin-jj -p zanshin-parity --all-targets -- -D warnings`: clean. `cargo fmt --all --check`: clean (after `cargo fmt --all` wrapped two long lines).
- After the review patches: `cargo test -p zanshin-jj --lib revset::tests` 25 passed; clippy and `cargo fmt --all --check` clean.
- `zanshin-ffi` not run: `RevsetConfig` is `pub(crate)`, no FFI or schema change, so no codegen; the change only acts when `debug.commit-timestamp` is set. Full gate not run, per the loop's gate rule.

**Witnesses:**
- `abandon_relative_date_pinned_timestamp` (parity oracle): without the fix `zanshin: abandon commit commit:E and 1 more` / `cli : abandon commit commit:D`.
- `revset::tests::a_pinned_commit_timestamp_is_the_parse_contexts_now`: without the fix `left: 2026-12-03T11:59:30.40991+01:00[Europe/Berlin]` / `right: 2001-02-02T22:05:06+01:00[Europe/Berlin]`.
- `revset::tests::a_commit_timestamp_that_is_no_date_time_is_a_config_error`: with the read taken back for one run, `expected a config error`.
- The time-zone assertion added at review, in `a_pinned_commit_timestamp_is_the_parse_contexts_now`: with the conversion switched to `TimeZone::UTC` for one run, `left: TimeZone(UTC)` / `right: TimeZone(TZif("Europe/Berlin"))`.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`9206d2891851279656fddcdd69f69d86a368848e`) for `current_time`: the revset parse context now takes "now" from `debug.commit-timestamp` (`JJ_TIMESTAMP`) when it is set, in the system time zone, as the CLI's `revset_parse_context`; the clock otherwise. Rejected for `default_ignored_remote`: unobservable — jj-lib reads it only as the default remote filter of `remote_bookmarks()`/`remote_tags()`, and a non-Git repo holds no remote refs, so ignoring `git` or not selects the same set; no test could witness a change.

**Files changed:**
- `crates/zanshin-jj/src/config.rs` -- `commit_timestamp`, a port of jj-lib's `to_timestamp` (string or TOML date-time, RFC 3339).
- `crates/zanshin-jj/src/revset.rs` -- `RevsetConfig.commit_timestamp`, read in `revset_config`, used by `parse_context`; two unit tests.
- `crates/zanshin-jj/Cargo.toml` -- the `jiff` WHY note names the pinned timestamp.
- `crates/zanshin-parity/tests/oracle/{scenarios,main}.rs` -- scenario `abandon_relative_date_pinned_timestamp` (count 520).

**Review:** four lenses, 14 findings: 3 `low` patched (one root cause, the unit test's missing time-zone check, plus the `jiff` note), 3 `low` rejected (no defect or not worth the test setup), 8 `false` rejected; nothing deferred. Reasons in the Review Triage Log. Follow-up review recommended: false (patched: 0 high, 0 medium, 3 low).

**Verification:** the oracle scenario and both unit tests seen red, then green; `cargo test -p zanshin-jj` green (470 + 1614); `cargo test -p zanshin-parity --test oracle` 599 passed; clippy and fmt clean. Full gate not run, per the loop's gate rule.

**Residual risk:** `zanshin-ffi` tests not run (no FFI change); the loop's final gate covers them.
