---
title: 'One function spells a name for a jj command or revset, and one a name@remote'
type: bugfix # feature | bugfix | refactor | chore
ticket: '117' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-15'
status: done
baseline_revision: '49252ab025e40c95d91df6fe4a10aaf42618fc39' # the commit the work starts from, set before any code change
route: 'oneshot' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'low' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: 'thorough' # none | quick | thorough — set by step-04
review_source: 'pinned' # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      A push to a chosen remote gives jj the raw remote name, which jj reads as a name pattern.
    evidence: |-
      PushRequest.command writes `--remote <name>` from the raw name, and RepoRemoteSync.push passes the same raw names.
      jj 0.48.0 parses `--remote` as a name pattern (parse_union_name_patterns, cli/src/commands/git/push.rs:292).
      So jj should refuse a remote named `c++`, and a name with a glob character can match other remotes.
      fetchCommand and RepoRemoteSync.fetch use exactNamePattern and are right. Found by reading, not reproduced; older
      than this change.
    location: >-
      app/lib/src/features/sync/remote_sync.dart:158 and :266
    severity: medium
    resolved: >-
      2026-12-15 — fixed (plan-14-117-closing-run, commit d4ac511a): a push names each chosen remote as an exact name
      pattern, in what jj gets, in the shown command and in the remote chip's tooltip.
  - summary: >-
      The Track command of the toast "Opened ‹project›" still writes `"ümlaut"@origin` with jj's quotes.
    evidence: |-
      The toast takes the symbols as zanshin-jj reports them (crates/zanshin-jj/src/convert.rs, to_remote_symbol), in the
      stricter spelling jj prints in the hint of `jj git init`. The tooltip copies that hint word for word, and the
      Track button shows the same command. jj reads both spellings the same, so Track works.
      This story left it alone: a change would also respell `foo--bar`, and the ticket says that the spelling of an ASCII
      name must not change in any command. Open: does the button keep jj's hint, or the spelling of the other Track
      commands?
    location: >-
      app/lib/src/features/home/open_report_toast.dart:30
    severity: low
    resolved: >-
      2026-12-15 — fixed (decided by Ralph, commit d2be0b9f): the button is spelled as the other Track commands, also for
      `foo--bar`; the tooltip keeps jj's hint.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** The app spells a bookmark or tag for jj in two parallel ways. `graph_actions.dart` takes only ASCII names as plain, `graph_layout.dart` follows jj's grammar. So Settings writes `ümlaut@origin`, and the Track command shows `"ümlaut"@origin`. The push sheet's *Rename mine…* chip uses neither: it shows the raw name, which jj refuses for `fix/#123`.

**Approach:** Keep one function per job and delete the others: `jjRevsetSymbol` for a single name (jj's `format_symbol`), `remoteBookmarkSymbol` for name and remote (jj's `format_remote_symbol`), and zanshin_core's `revsetStringLiteral` for a quoted string (jj's `format_string`). The *Rename mine…* chip takes its command from `GraphBookmarkRename`, which the app runs.

## Boundaries & Constraints

**Always:**
- The spelling of a name that is ASCII only stays the same in every command and revset. Only a name with the control characters NUL or DEL changes, to jj's own spelling (decided in the ticket's notes).
- The shell's quotes around an argument stay, and so does `exact:` before a name with a glob character.
- How the interface shows a name stays the same (`shownRefName`).
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- The stricter spelling `jj op show` prints (`jjRefSymbol`, `jjRemoteRefSymbol`).
- The rule for which file paths are plain in a fileset. Only its quoting of a string is shared.

</intent-contract>

## Implementation Notes

- Oneshot: few lines change in `app/lib`, and each replaces a call by the shared function. The tests are additions to existing ones.

- `jjRevsetSymbol` (`graph_layout.dart`) stays as the one function for a single name, because Settings and the graph's search already used it. `remoteBookmarkSymbol` (`graph_actions.dart`) joins name and remote from it. `revsetStringLiteral` (zanshin_core) quotes strings, also the paths in filesets.
- Deleted: `_revsetSymbol`, `revsetSymbol`, `_revsetIdentifier`, `_stringLiteral`, `_escaped`, `_escape` (`graph_actions.dart`) and `trunkChoice` (`settings_view_model.dart`).
- jj 0.48.0 prints a bookmark's name in `jj bookmark list` with `format_symbol` (`cli/src/commit_templater.rs:1620`, `dsl/src/revset_parser.rs:727`). `jjRevsetSymbol` follows its grammar (`dsl/src/revset.pest:24-29`).
- `test-fixtures/commands/card-menu.txt` holds `'ü'` without jj's quotes, and two new renames: `'"fix/#123"'` and `'ü'`. The parity oracle runs each line with the stock jj.
- The stand-in `FakeSettingsReads` has `ümlaut` among the remote's bookmarks, so a test can pick it as the trunk.

**REQ-03, the search through `app/lib`:** `_revsetSymbol`, `revsetSymbol`, `trunkChoice`, `_stringLiteral` and `_revsetIdentifier` have no hit. A name and a remote are joined with `@` in five places:
- `remoteBookmarkSymbol`: the one for commands and revsets
- `jjRemoteRefSymbol`: the stricter spelling of `jj op show`, out of scope
- `shownRefRemote`: what the interface shows
- `graph_inspector.dart`: the internal menu key
- `worker_project_repos.dart`: compares with jj's output

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 24 findings — high 0, medium 1, low 18, false 5, maybe-false 0
- findings (in order: blind hunter 11, edge-case hunter 1, verification gap 2, intent alignment 10):
  - `[low]` `[patch]` The worker test does not show the spelling for Rename — true, the worker takes a rename's two names as they are. A comment says so, the test renames `ümlaut` itself, and the parity oracle runs the command.
  - `[low]` `[patch]` No test runs the new Rename spelling through the stock jj — `card-menu.txt` has `'"fix/#123"'` and `'ü'` now.
  - `[medium]` `[defer]` `jj git push --remote` takes the raw remote name — true by reading (`parse_union_name_patterns`, `cli/src/commands/git/push.rs:292`) and older than this change.
  - `[false]` `[reject]` `stillUntracked` joins name and remote by hand — it compares with text jj printed and writes no command or revset, so it is not REQ-03's job.
  - `[low]` `[reject]` "Remote or local" is chosen in three places — true and older. All three take the shared functions, so the spelling cannot drift. A fourth function is not what REQ-03 asks for.
  - `[low]` `[reject]` The push sheet builds its Track commands from the symbol — the text is right, because it uses `remoteBookmarkSymbol`, and the same symbol is what runs.
  - `[low]` `[reject]` The two functions are in two files — true. The move changes many imports and no result.
  - `[low]` `[patch]` No real-worker test for a trunk outside ASCII — `ümlaut` added to the existing test.
  - `[low]` `[patch]` `jj new` of the list and of the search is not tested with such a name — added to both, and the real worker reads `ümlaut` and `ümlaut@origin` as revsets.
  - `[low]` `[patch]` The comment on a path's string literal names no source — it names both grammars now. The escapes were read in `core/src/symbol_util.rs` at the tag.
  - `[low]` `[patch]` Two comments beside rewritten lines still cite v0.46.0 — checked at v0.48.0 and updated. The comment in zanshin_core is untouched code and stays.
  - `[low]` `[reject]` (edge case) A character that Dart's Unicode tables know and jj's do not would go without quotes — only a character of the newest Unicode version can do that. Settings has used this rule before. A guard adds code for a name nobody has.
  - `[low]` `[patch]` (verification gap) The search's New is tested only with plain names — as above, `fix/#123` and `ümlaut` added.
  - `[low]` `[defer]` (verification gap) The "Opened" toast's Track command keeps `"ümlaut"@origin` — true and older. See `deferred`.
  - `[low]` `[defer]` (intent) The same toast — as above.
  - `[false]` `[reject]` (intent) `jjRefSymbol` and `jjRemoteRefSymbol` stay — the ticket puts the stricter spelling out of scope.
  - `[low]` `[reject]` (intent) REQ-01 is checked against fixed strings, not jj's output — the ticket asks for a unit test, and the rule was read in jj's source at the tag.
  - `[false]` `[reject]` (intent) Track and Delete run on the worker, not the CLI — the ticket asks for a real worker.
  - `[low]` `[patch]` (intent) Rename passes raw names, and the test did not rename `ümlaut` — as the first row.
  - `[false]` `[reject]` (intent) Settings is compared with Track's `symbol`, not with a rendered command — the command is `symbol` in the shell's quotes, and its full text has a test of its own.
  - `[low]` `[patch]` (intent) The real-worker trunk test has only `c++20` — as above.
  - `[low]` `[reject]` (intent) The plan holds no result of the REQ-03 search — a finding about the plan only; the result is recorded above.
  - `[false]` `[reject]` (intent) "Seen failing first" cannot be read from the diff — the failures are under Witnesses.
  - `[low]` `[patch]` (intent) `jj new`, push and fetch have no test outside ASCII — `jj new` has one now. Push and fetch use the pattern function that the tests for Delete and Forget cover.

## Verification

**Commands:**
- `cargo make test-app <path>` for `test/features/graph`, `test/features/bookmarks`, `test/features/sync`, `test/features/settings`, `test/features/home`, `test/features/projects/worker_project_repos_test.dart`, `test/app/menu`, `test/l10n`, `test/widgetbook`, `test/architecture`, `test/conformance` -- expected: pass
- `cargo test -p zanshin-parity --test oracle card_menu` -- expected: pass; it reads `test-fixtures/commands/card-menu.txt`, which the spelling of `ü` changes
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change
- A search through `app/lib` for `_revsetSymbol`, `revsetSymbol`, `trunkChoice(` and `_stringLiteral` -- expected: none

### Verification notes

**Witnesses** (each seen red without its change, green with it):

- `graph_actions_test.dart`
  - "a name is spelled as jj's format_symbol prints it: outside ASCII without jj's quotes": expected `ümlaut@origin`, actual `"ümlaut"@origin`. The ASCII names before `ümlaut` in the same loop passed on the old code.
  - "a command holds a name outside ASCII in the shell's quotes alone": expected `jj bookmark track 'ümlaut@origin'`, actual `jj bookmark track '"ümlaut"@origin'`
  - "a control character is escaped as jj's format_string does, in a name and in a path": expected `"a\0\x01\x7f"`, actual `"a\x00\x01` with a raw DEL; the path, with only its function taken back: expected `root-file:"a\x7f"`, actual `root-file:"a` with a raw DEL
- `push_sheet_test.dart` "Rename mine… shows the command its popover shows, with jj's quotes only where a name needs them": expected `jj bookmark rename '"fix/#123"' '"fix/#123-2"'`, actual `jj bookmark rename 'fix/#123' 'fix/#123-2'`
- `worker_project_repos_test.dart` "a name outside ASCII goes to jj without jj's quotes: Track, Rename and Delete act on that bookmark" (real worker): expected `ümlaut@origin`, actual `"ümlaut"@origin`
- `settings_window_test.dart` "a Trunk pick of ümlaut writes ümlaut@origin, as the Track command spells it": expected `ümlaut@origin`, actual `"ümlaut"@origin` (the Track side)
- Copy name: `list_rail_item_test.dart` "Copy name copies the full name as one shell word that jj reads: …": expected `'ümlaut@origin'`, actual `'"ümlaut"@origin'`; `graph_inspector_test.dart` "a chip copies its name as one shell word that jj reads": expected `'ümlaut'`, actual `'"ümlaut"'`
- Added in the review, seen red with the ASCII rule put back in `jjRevsetSymbol`:
  - `graph_search_index_test.dart` "New runs jj new on the ref; …" and `list_model_test.dart` "New and Delete… on a local row, …": expected `jj new 'ümlaut'`, actual `jj new '"ümlaut"'`
  - `graph_card_menu_test.dart` "test-fixtures/commands/card-menu.txt holds the commands …": at [14] `jj bookmark rename b-mark '"ü"'` instead of `jj bookmark rename b-mark 'ü'`
  - `settings_real_worker_test.dart` "chips and a trunk that are no identifiers write aliases jj parses" (real worker): expected `ümlaut@origin`, actual `"ümlaut"@origin`

**Checks on the final code:**

- `cargo make test-app` in three runs: `test/features/graph` and `bookmarks` (2061 passed); `sync`, `settings`, `home`, `projects/worker_project_repos_test.dart`, `test/app/menu`, `test/l10n`, `test/architecture`, `test/conformance` (1056 passed); `test/widgetbook` and `test/features/notifications` (759 passed). 0 failed.
- `cargo test -p zanshin-parity --test oracle card_menu`: 1 passed. The stock jj 0.48.0 took every line of `card-menu.txt`, with create, rename and tag set of `'ü'` and the rename to `'"fix/#123"'`.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed app/lib app/test`: 0 changed.
- No Rust code changed, so clippy, `cargo fmt` and codegen had nothing to check.
- Not run, by the gate rule: the full quality gate and the coverage.

## Auto Run Result

Status: built

**Summary:** The app spells a bookmark or tag for a jj command or revset with one function, joins name and remote with one, and quotes a string with one. A name such as `ümlaut` stands in the commands without jj's quotes, as `jj bookmark list` prints it. The push sheet's *Rename mine…* chip shows a command that jj accepts for `fix/#123`.

**Files changed:**
- `app/lib/src/features/graph/graph_actions.dart` -- the second spelling of a name and of a string is gone; all commands use the shared functions
- `app/lib/src/features/graph/graph_layout.dart` -- the comments of `jjRevsetSymbol` and `shownRefName`
- `app/lib/src/features/graph/graph_search_index.dart`, `app/lib/src/features/bookmarks/list_model.dart` -- `jjRevsetSymbol` for New
- `app/lib/src/features/settings/settings_view_model.dart` -- `remoteBookmarkSymbol` instead of `trunkChoice`
- `app/lib/src/features/sync/push_sheet.dart` -- the chip's command comes from `GraphBookmarkRename`
- `test-fixtures/commands/card-menu.txt` -- the commands the stock jj runs
- `app/test/helpers/fake_settings_reads.dart` and ten test files in `app/test/features`

**Review:** four lenses, 24 findings. Patched 5 problems, all low. Deferred 2 problems, see `deferred`. Every rejected finding stands with its reason in the Review Triage Log.

**Follow-up review:** no. Patched: 0 high, 0 medium, 5 low.

**Verification:** 3876 app tests and the oracle's test of the menu commands passed; analyze 0 findings; format unchanged. The full gate runs at the end of the story loop.

**Residual risks:**
- The running app was not opened. Only the text of commands changed, and widget tests read it.
- The "Opened" toast's Track command keeps jj's stricter spelling (`deferred`).
