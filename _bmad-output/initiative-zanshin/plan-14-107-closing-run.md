---
title: 'Story 14.107 closing run: the bell and the toasts spell a ref on a remote as jj does'
type: bugfix
ticket: ''
created: '2026-12-14'
status: built
baseline_revision: '05d60fd737416cda2d7e8972aeb2d23e671900ee'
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
      The view of an operation's changes heads each ref with its raw name, where `jj op show` quotes it.
    evidence: |-
      The view shows `jj op show`'s text. jj prints `{symbol}:` for a remote bookmark or tag and `name.as_symbol()` for a
      local one (cli/src/commands/operation/diff.rs:456, 493, 541, 583 @ v0.48.0), so `foo--bar` on origin reads
      `"foo--bar"@origin:`. The app prints `foo--bar@origin:`. Older than this run, which was limited to the bell and the
      toasts. `jjRemoteRefSymbol` and `jjRefSymbol` give jj's spelling.
    location: >-
      app/lib/src/features/undo_timeline/operation_changes_model.dart:991, 1015
    severity: low
    resolved: >-
      2026-12-14 — covered: Story 14.111, item 3.
  - summary: >-
      The Undo and Redo menu items name a tracked or untracked ref without quotes, where the toast of the same action
      now quotes it as jj does.
    evidence: |-
      `_refOrOperationName` joins `$name@$remote` in four places. For `foo--bar` on origin the toast says
      `Started tracking "foo--bar"@origin` and the menu names `foo--bar@origin`. Both were unquoted before this run,
      which was limited to the bell and the toasts. `jjRemoteRefSymbol` gives the toast's spelling.
    location: >-
      app/lib/src/app/menu/app_menu_model.dart:194, 197, 203, 206
    severity: low
    resolved: >-
      2026-12-14 — covered: Story 14.111, item 4.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.107 deferred. The bell and the toasts spell a bookmark or tag on a remote in three ways, and two of them are not jj's. A Fetch's or Reload's line leaves `foo--bar@origin` bare, and "Started tracking a b@origin" does not quote at all.

**Approach:** Behave like the CLI (decided by Ralph, 2026-10-23): both messages print the symbol as jj does, name and remote each plain when `is_safe_identifier` holds and quoted otherwise. The rest of every message keeps its words.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: the commands the app shows or sends (`jj bookmark track …`, `jj new …`), which are revsets and not jj's output; the Push sheet; the names of local refs; publishing to claude.ai (Ralph's, after the loop).

</intent-contract>

## Implementation Notes

Oneshot: one small function and three call sites, plus tests.

- Item 1 verified real. `_refLine` (`app/lib/src/features/sync/sync_model.dart`) uses `remoteBookmarkSymbol`, which follows the revset grammar. `_OutcomeText.name` (`app/lib/src/features/graph/graph_toasts.dart`) joins the two parts.
- jj at v0.48.0: `RefStatus` prints `update.symbol.to_string()` (`cli/src/git_util.rs`), and `RemoteRefSymbol`'s Display is `name.as_symbol()@remote.as_symbol()` (`core/src/ref_name.rs`).
- `jjRefSymbol` (`app/lib/src/features/graph/graph_layout.dart`) already follows `as_symbol()`. `_names` in `app/lib/src/features/bookmarks/ref_links.dart` joins it for a name and a remote. That join becomes `jjRemoteRefSymbol` beside `jjRefSymbol`, and all three places use it.
- The third spelling, the toast of an opened project, shows jj's own symbol and stays as it is.
- The design system needs no change: its examples have only names that jj leaves plain.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 10, false 9, maybe-false 0
- findings:
  - Blind hunter:
    - `[low]` `[defer]` The view of an operation's changes heads refs with raw names where jj quotes them — true (`operation_changes_model.dart:991`, `1015`; `operation/diff.rs` @ v0.48.0) and older than this run. The intent allows only the bell and the toasts.
    - `[low]` `[defer]` The Undo menu spells the ref of an action differently from its toast — true for names jj quotes. The menu is neither bell nor toast, and the intent says "nothing else".
    - `[false]` `[reject]` `stillUntracked` works around the missing function — it compares both spellings of each part, and jj's is always among them, so its answer is right.
    - `[low]` `[patch]` Nothing says which of the two spellings to use — the doc comment of `jjRemoteRefSymbol` now says it is for jj's output and names the one for commands.
    - `[low]` `[patch]` `jjRemoteRefSymbol` has no unit test — jj's own two cases added in `graph_card_test.dart`.
    - `[low]` `[patch]` No test compares the spelling with real jj for a name the two rules treat differently — `foo--bar` on `up--stream` added to the real-worker test of jj's symbols in `worker_project_repos_test.dart`; jj prints `"foo--bar"@"up--stream"`.
    - `[low]` `[patch]` The sync test does not follow a link after the Reload — it follows the tag's quoted name now.
    - `[low]` `[patch]` The toast test has no name with a space or a character to escape — `a "b"` added.
  - Edge case hunter: no findings.
  - Verification gaps: no findings.
  - Intent alignment:
    - `[false]` `[reject]` "Undid jj bookmark track foo--bar@origin" keeps the revset spelling — it is a command as the user can type it, not a symbol jj prints, and jj reads it the same.
    - `[false]` `[reject]` The Push sheet still uses the revset spelling — it is neither bell nor toast.
    - `[false]` `[reject]` The words of the messages, local names and bare remote names are unchanged — the item keeps every message's words and is about a ref on a remote.
    - `[false]` `[reject]` Fetch and Reload answer from `FakeRemoteSync` — it returns name and remote apart and raw, as the worker does; the spelling under test is the app's.
    - `[false]` `[reject]` The toast test runs the action on the model and clicks no Track control — the defect is in the toast's text, and the test reads the message the toast shows.
    - `[low]` `[reject]` The bell has no case of a quoted track message — the list draws the toast's own message, so the toast test covers the spelling. The fixture's refs would have to change for it.
    - `[low]` `[patch]` "As the CLI prints it" is shown only by expected strings — the same gap as the blind hunter's, the same case against real jj.
    - `[low]` `[patch]` The item's `a b` is not used — the same gap as the blind hunter's, the same case.
    - `[false]` `[reject]` In the sync test's tag line only the remote tells old from new — it was enough to fail on the old code. The name is `v1--rc` now, so both parts do.
    - `[false]` `[reject]` `ref_links.dart` did not need the change — it keeps one copy of the join instead of two and behaves the same.
    - `[false]` `[reject]` The plan has no witnesses and no result yet — about the plan file; both are written at Finalize.

## Verification

**Commands** (each `test-app` path is relative to `app`):
- `cargo make test-app test/features/graph/graph_toasts_test.dart` -- expected: pass
- `cargo make test-app test/features/graph/graph_card_test.dart` -- expected: pass
- `cargo make test-app test/features/sync/sync_island_test.dart` -- expected: pass
- `cargo make test-app test/features/notifications` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed files -- expected: nothing changed

**Witnesses** (each seen before the change, and again with the final tests and the two call sites taken back for one run):

- `track / untrack quote the name and the remote that jj quotes, each on its own` (`graph_toasts_test.dart`): Expected `'Started tracking "foo--bar"@origin'`, Actual `'Started tracking foo--bar@origin'`
- `a Fetch and a Reload quote the name and the remote that jj quotes, and the quoted name is still a link` (`sync_island_test.dart`): Expected `'bookmark: "foo--bar"@"up--stream" [updated] tracked'`, Actual `'bookmark: foo--bar@up--stream [updated] tracked'`

Each test stops at its first failed assertion, so untrack, the tags and the Reload were not seen failing on their own. They go through the same two lines of code.

Two further cases are no witnesses and were not seen failing. They hold jj's rule: `foo--bar` on `up--stream` in the real-worker test "a conversion's untracked bookmarks, opened later …" (`worker_project_repos_test.dart`), where jj itself prints `"foo--bar"@"up--stream"`, and jj's own cases for `jjRemoteRefSymbol` (`graph_card_test.dart`).

**Results** (with the final code, unless the line says otherwise):

- `cargo make test-app` on `test/features/graph/graph_toasts_test.dart`: 78 passed; `graph_card_test.dart`: 63 passed
- `cargo make test-app` on `test/features/sync/sync_island_test.dart`: 120 passed
- `cargo make test-app` on `test/features/projects/worker_project_repos_test.dart`: 36 passed
- `cargo make test-app test/features/notifications`: 78 passed
- `cargo make test-app test/features/home`: 178 passed, before the review's patches, which changed one doc comment and tests
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed app/lib/src/features app/test/features`: 0 changed
- Not run, by the gate rule: the full gate. No Rust file changed and no jj verb, so no cargo test, clippy, codegen or parity oracle.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`3f4baf349125741ee39394a1b5d7ce8010e9362e`): the lines of a Fetch and a Reload and the messages of track and untrack spell a bookmark or tag on a remote as jj does: `"foo--bar"@origin`, `"a b"@origin`.

**Summary:** The fault was there as described. Both places now use one function, `jjRemoteRefSymbol`, which follows the Display of jj's `RemoteRefSymbol` at v0.48.0. The links in the bell match a symbol from jj with the same function.

**Files changed** (below `app/`):
- `lib/src/features/graph/graph_layout.dart` -- `jjRemoteRefSymbol`.
- `lib/src/features/graph/graph_toasts.dart` -- track and untrack use it.
- `lib/src/features/sync/sync_model.dart` -- the lines of a Fetch and a Reload use it.
- `lib/src/features/bookmarks/ref_links.dart` -- uses it in place of its own join; no change of behaviour.
- `test/features/graph/graph_toasts_test.dart`, `test/features/sync/sync_island_test.dart` -- the two witnesses.
- `test/features/graph/graph_card_test.dart`, `test/features/projects/worker_project_repos_test.dart` -- jj's rule, in jj's own cases and against real jj.

**Review:** four lenses, 19 findings. Seven were patched in five entries, all low: the doc comment, the unit test, the case against real jj, the link after a Reload, and the name with a space and quotes. Two were deferred, both low: the view of an operation's changes and the Undo menu. Ten were rejected, each with its reason in the Review Triage Log: `stillUntracked`, the command in an undo's message, the Push sheet, the unchanged words and local names, the fake sync, the toast test's level, the missing bell case, the tag's name in the sync test, the change of `ref_links.dart`, and the plan's state at review time. Follow-up review recommended: false (patched entries: high 0, medium 0, low 5).

**Deferred findings:** neither needs a decision from Ralph; both lie outside the item.

**Residual risk:** None known for the two messages. Elsewhere the app still shows such names without quotes, as the deferred entries say.
