---
title: 'Story 14.55 closing run: a revset that fails on evaluation, a broken revsets.log and a test that depends on speed'
type: bugfix
ticket: ''
created: '2026-12-07'
status: built
baseline_revision: '6d391fe865a75bf51984dd62a3c8be5e7d487ad7'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [multiple-goals, oversized]
deferred:
  - summary: >-
      Settings accepts a custom trunk() or immutable_heads() that fails only on evaluation, such as
      `exactly(none(), 1)`, and saves it.
    evidence: |-
      `SettingsViewModel.revsetError` validates with `revsetCounts(..., cap: 0)`, which parses and resolves but does not
      evaluate. For immutable_heads() the graph then shows its error card. `cap: 1` would evaluate. Older than this
      change. Found by reading the code, not run.
    location: >-
      app/lib/src/features/settings/settings_view_model.dart:291
    severity: medium
    resolved: >-
      2026-12-08 — handed on: Story 14.63 (Ralph).
  - summary: >-
      The graph's error card for a broken `revsets.log` names neither the setting nor its file and offers no
      "Open config file".
    evidence: |-
      The error carries no `configFault`, so the card shows only the general title, jj's text and "Retry". For
      `exactly(none(), 1)` nothing on the card mentions `revsets.log`. A broken `immutable_heads()` does name its
      setting and file. Since Story 14.55 already so for a failure on evaluation.
    location: >-
      crates/zanshin-jj/src/graph.rs:276
    severity: medium
    resolved: >-
      2026-12-08 — handed on: Story 14.63 (Ralph).
  - summary: >-
      A stored search that fails on the first load leaves the canvas blank, without a message, until the user opens the
      search field.
    evidence: |-
      With a search, `GraphViewModel._fail` sets only `revsetError`, which only the search field's popup shows. Without
      an earlier layout the canvas has nothing to draw. Older than this change. Found by reading the code, not run.
    location: >-
      app/lib/src/features/graph/graph_view_model.dart:1381
    severity: medium
    resolved: >-
      2026-12-08 — handed on: Story 14.63 (Ralph).
---

<intent-contract>

## Intent

**Problem:** Story 14.55 deferred three items. (1) One revset that fails on evaluation, such as `exactly(none(), 1)`, fails the whole `revset_counts` call, so every other revset counted in the same batch shows its error. (2) Without a search, a `revsets.log` that names a missing revision leaves the graph without a visible error until the user opens the search field. (3) The real-worker test "an untouched composer whose description changed unseen …" failed once on a busy machine.

**Approach:** (1) An evaluation failure becomes the error of its own entry. (2) Without a search, every revset error also shows on the graph's error card. (3) The test holds the watcher's events back until it has pressed the button, so its order no longer depends on the machine's speed.

## Boundaries & Constraints

**Always:**
- Work off only these three items. Change Story 14.55's code only as far as an item needs.
- jj's messages and hints stay word for word.
- No story or ticket ids in code comments that you write or rewrite. Edit files with Edit/Write only, never with sed, perl, python or heredocs. Do not commit. Run every step in the foreground.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change `find_changes`, the look of the error card, or which setting the card names.
- Make a failure of the commit backend the error of one entry: it stays an error of the call.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1 | One of several fails on evaluation | `revset_counts` of `all()` and `exactly(none(), 1)`, cap > 0 | `all()` has its count | The other entry: `jj.revset_resolution_error`, detail of kind `Other`, jj's text |
| 1 | Two drafts in one batch | Configurations window: a configuration with `exactly(none(), 1)` is selected, then one with a sound revset before the 150 ms pause ends | The sound one shows "N of M changes match" | Selecting the first again shows jj's message |
| 2 | Missing name, no search | `revsets.log = 'gone'` in the repository's config, `jj log` shown | Card "The graph could not be loaded" with jj's message and "Retry"; the menu's `jj log` row still reads "Fails: …" | `jj.revset_resolution_error` |
| 2 | Syntax error, no search | `revsets.log` does not parse | The same card | `jj.revset_parse_error` |
| 2 | The same errors of a search | The user's own revset fails | Only the search field shows it, no card | unchanged |
| 2 | The setting is repaired, or the user picks `all()` | Retry, reload or another view | The card goes, the graph loads | none |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/revset_search.rs` -- `Search::count` (:161) maps the errors of `evaluate()` and of the stream with `jj`, the local helper with no other caller. `crate::revset::evaluation_error` (`revset.rs:816`, `pub(crate)`) already splits `RevsetEvaluationError` into `ResolutionError` (kind `Other`) and `JjLibError` (backend). `revset_counts` (:198) keeps parse and resolution errors per entry. Docs: `RevsetCounts::counts` (:51).
- `crates/zanshin-jj/src/repo.rs:1415-1443` -- docs of `Repo::revset_counts`.
- `crates/zanshin-jj/tests/it/revset_search.rs:115` `a_failing_entry_fails_only_itself` -- add the evaluation case here.
- `crates/zanshin-ffi/src/revset_search.rs:208-234`, `schemas/envelope.fbs:3382`, `docs/ffi-abi.md:1805-1810`, `docs/rust-error-codes.md:57`, `packages/zanshin_core/lib/src/worker/repo_handle.dart:495`, `zanshin_worker.dart:2901` -- they say "does not parse or resolve". Generated files follow from `cargo make codegen`.
- `packages/zanshin_core/test/worker/revset_search_test.dart:63` -- the real-worker test of the entries.
- `app/lib/src/features/graph/graph_search_controller.dart` `_countBatch` -- right as it is: it spreads only an error of the call. **The search menu's saved-search rows ask for no counts.** Counts show on the filter rows of the suggestions and in the configurations window (`revset_configs_window.dart` `_Window`, `_CountStatus`). The window collects every draft shown within the controller's 150 ms `pause` in one batch, and caches the answer per operation.
- `app/lib/src/features/graph/graph_view_model.dart` -- `_fail` (:1367), its `unsearched` condition; docs of `revsetError` (:276). `_revset == null` means the effective `revsets.log`.
- `app/lib/src/features/graph/graph_search_field.dart:1415` -- the menu's shown row reads `model.revsetError` ("Fails: …"); `graph_search_field_test.dart:709` holds that for a failing `jj log`. It must stay.
- `app/test/features/graph/graph_error_card_test.dart:250` -- the card for `revsets.log` failing on evaluation; make it cover the three kinds.
- `app/test/features/graph/graph_error_real_worker_test.dart` -- the second loop (:177-296) has a real worker, session, search controller, graph and search field; `_settle`, `_repoTarget`. `worker.configSet(_repoTarget, name, value, workspaceRoot:)` sets a value.
- `app/test/features/graph/revset_configs/revset_configs_window_test.dart:45-205` -- how the window is pumped (`AppWindows` stand-in, `ActiveGraph`, `GraphPreferences`); a list item is `revset-configs-item-<id>`.
- `app/test/features/graph/graph_real_repo_test.dart:524-603` -- the test of item 3. `RepoGraphSource.events` (`graph_source.dart:310`) is what `GraphViewModel.init` listens to, once. `runComposer` (`graph_inspector.dart:1108`) reads the description fresh after the press and reloads the graph itself, so a reload after the press changes nothing.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/tests/it/revset_search.rs`, then `src/revset_search.rs` -- red test, then both `map_err` use `evaluation_error`; drop the orphaned `jj` -- item 1
- [x] `packages/zanshin_core/test/worker/revset_search_test.dart` -- one more entry that fails on evaluation, between the others -- real-worker witness
- [x] `app/test/features/graph/` -- a test with the real worker and the configurations window: matrix row "Two drafts in one batch"; tap the list items, read the window's text -- item 1 where the user sees it
- [x] the docs listed in the Code Map, `cargo make codegen` -- they say what is true now
- [x] `app/test/features/graph/graph_error_card_test.dart`, `graph_error_real_worker_test.dart`, then `graph_view_model.dart` -- red tests, then `_fail` as in Design Notes -- item 2
- [x] `app/test/features/graph/graph_real_repo_test.dart` -- first show the cause: with a wait of about 500 ms put after the second `describe` inside its `runAsync`, the test fails; note the assertion. Then hold the events back as in Design Notes; with the wait still there the test passes. Remove the wait -- item 3

**Acceptance Criteria:**
- WHEN one expression of a `revset_counts` call fails on evaluation, every other expression shall keep its own answer.
- WHEN the commit backend fails while counting, the call shall fail with `jj.jj_lib_error`, as before.
- WHILE no search is shown, WHEN `revsets.log` does not parse, resolve or evaluate, the graph shall show the error card with jj's message.
- WHEN a search of the user fails in one of these ways, the graph shall show no card.
- WHEN the machine is slow between the agent's `describe` and the press, the test of item 3 shall still press before the graph has loaded the new description.

## Implementation Notes

- **Item 1:** both `map_err` in `Search::count` use `evaluation_error`; the helper `jj` is gone. `a_commit_the_backend_cannot_read_fails_the_call` is new and holds the other half: a backend failure stays an error of the call. The window test is in the new file `app/test/features/graph/revset_configs/revset_configs_real_worker_test.dart`.
- **Item 2:** `_fail` is as in the Design Notes. The card's part, setting `_error` and logging the warning, is the new `_failWith`, which the `default` case uses too.
- **Item 2, a `revsets.log` that does not parse:** while `revsets.short-prefixes` is unset, jj takes it from `revsets.log`. The broken text then fails earlier as `jj.config_error`, which already had a card. `jj.revset_parse_error` needs a sound `revsets.short-prefixes`, so the real-worker test sets one.
- **Item 2, the two texts:** for a parse error the card shows jj's whole text with the marked position, the menu's row its one-line message.
- **Item 2, the test file:** the setup of the second loop in `graph_error_real_worker_test.dart` is now the class `_SearchRig`, because the new tests need the same one.
- **Item 3 needed one change more than the Design Notes say.** With the events held back, the test still failed in 12 of 14 runs, later on, at `_settle(() => !inspector.composerSettling)`. In the two failing traces read, the graph was already at the commit's operation when the verb's outcome arrived. The likely cause is the test's own setup: `graph.init` ran in `runAsync`, so a layout landed in real time, ahead of the pressed verb, which goes on only with a pump. `graph.init` now runs outside `runAsync`. From reading the code, the app runs both in one zone and holds the layout until the verb is done, so the app's code did not change. This was not checked in the running app.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 28 findings — high 0, medium 6, low 18, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) `docs/rust-error-codes.md` says `zanshin_find_changes` keeps `jj.revset_resolution_error` for an `immutable_heads()` that cannot be evaluated — true, it gives `jj.jj_lib_error`; the sentence now says so.
  - `[medium]` `[defer]` (blind-hunter) Settings accepts a revset that fails on evaluation — `SettingsViewModel.revsetError` asks with `cap: 0`, which does not evaluate. It did so before this change.
  - `[medium]` `[defer]` (blind-hunter) The card for `revsets.log` names neither the setting nor its file — true; since Story 14.55 already so for a failure on evaluation.
  - `[low]` `[reject]` (blind-hunter) A go-to from the search field does nothing while `revsets.log` is broken — real, and Story 14.52's rule for every failed load (doc of `GraphSearchController.goTo`). `all()` in the menu leads out; an exception adds a branch to every go-to.
  - `[low]` `[patch]` (blind-hunter) The comments say that without a search `revsets.log` is at fault; it can be `revsets.log-graph-prioritize` — both comments now say "one of jj's settings, such as `revsets.log`".
  - `[low]` `[patch]` (blind-hunter) No view-model test checks that both errors are set — the test of the resolution error now checks both without a search, and only `revsetError` with one.
  - `[low]` `[reject]` (blind-hunter) No test for a `revsets.log` that does not parse while `revsets.short-prefixes` is unset — that is `jj.config_error` naming `revsets.short-prefixes`, as jj does; this change does not touch it, and `templates.rs` in zanshin-jj covers the fallback.
  - `[low]` `[reject]` (blind-hunter) A backend failure while resolving stays the error of one entry — true and older than this change; it needs a damaged store, and the fix adds a branch.
  - `[false]` `[reject]` (blind-hunter) Two doc comments are out of date — `RevsetSearchError::Backend` is also the error of `find_changes`, where evaluating still ends there; "null when jj resolves it" is what `cap: 0` does.
  - `[low]` `[patch]` (blind-hunter) No test that `cap == 0` does not find a failure on evaluation — one more entry in `a_cap_stops_the_count_and_a_zero_cap_only_parses_and_resolves`.
  - `[false]` `[reject]` (blind-hunter) "(Story 9.25)" stays in the doc of `ZanshinWorker.revsetCounts` — the rule is for rewritten lines; that line was not rewritten.
  - `[low]` `[reject]` (blind-hunter) `_SearchRig` cleans up only when the test passes — true, as the test's code did before it moved; it matters only after a failure.
  - `[low]` `[reject]` (blind-hunter) The window test repeats part of `_SearchRig`'s setup — two files with different widgets; a shared helper would need options for both.
  - `[low]` `[reject]` (edge-case-hunter) Undo, Redo and Restore are off after a verb deletes or renames the bookmark that `revsets.log` names — real and new for a missing name. Story 14.52 rejected the same claim: no verb acts on a graph that may be old, the case is rare, an exception adds a branch. Picking `all()` turns them on again. Named under residual risks.
  - `[medium]` `[defer]` (edge-case-hunter) A stored search that fails on the first load leaves the canvas blank — only the search field's popup reads `revsetError`. Older than this change; item 2 is about no search.
  - `[low]` `[reject]` (edge-case-hunter) A broken `revsets.log-graph-prioritize` is blamed on a sound search — older than this change and rare; the fix needs a new field in the error.
  - `[low]` `[reject]` (edge-case-hunter) An index that cannot be merged for `at_operation()` is the error of one entry — jj-lib reports it as `RevsetEvaluationError::Other`; it needs a damaged index, and the graph's load treats it the same way.
  - `[medium]` `[defer]` (edge-case-hunter) Settings accepts a text that fails only on evaluation — the same entry as above.
  - `[low]` `[patch]` (verification-gap) "a Reload that fails with a revset error keeps degraded" now has `error` set too, so it no longer tests a failure that is only a revset error — the test runs with a search and checks `error`.
  - `[low]` `[reject]` (verification-gap) A missing name in `revsets.log` now disables every verb — the same as the Undo row above.
  - `[false]` `[reject]` (intent-alignment) Item 1's app test uses the configurations window, not the search menu — the menu's saved searches show no counts; the window is where the defect shows.
  - `[medium]` `[defer]` (intent-alignment) `cap == 0` still accepts `exactly(none(), 1)` in Settings — the same entry as above.
  - `[false]` `[reject]` (intent-alignment) Item 2 covers parse errors too, and a failure on evaluation now also shows in the menu — intended: the same gap for the same setting; no bad outcome named.
  - `[low]` `[patch]` (intent-alignment) The comments name only `revsets.log` — the same entry as above.
  - `[low]` `[reject]` (intent-alignment) The tests check the card, not the blocked input — the block depends only on `error`, and `graph_view_model_test` "failed: …" and the tests of the card cover it.
  - `[medium]` `[defer]` (intent-alignment) A default search that fails shows only in the search field — the same entry as the stored search above.
  - `[low]` `[reject]` (intent-alignment) The card test sets the failing search through the model, not the control — the real-worker tests pick it in the menu for two of the three kinds; `_fail` treats the kinds alike.
  - `[low]` `[reject]` (intent-alignment) Nothing links item 3's forced order to the one recorded failure — true; that run's assertion is lost, so nothing can settle it. Named under residual risks.

## Design Notes

**Item 2 sets both errors.** The menu's `jj log` row and the footer read `revsetError`, the card reads `error`. Without a search, `_fail` sets both, so the card shows and the menu keeps what it shows today:

```dart
case 'jj.revset_parse_error' || 'jj.revset_resolution_error':
  _revsetError = error;
  // Without a search the revset is jj's `revsets.log`: … nobody opens the search field for it.
  if (_revset == null) { _error = error; }
```

The kind no longer matters, so the special case for `RevsetErrorKind.other` goes. The user can leave the card by repairing the setting or by picking another view in the search menu.

**Item 3.** A `RepoGraphSource` subclass in the test file whose `events` delay each event until a completer completes (`super.events.asyncMap(…)`). The graph gets it from the start, because an event of an earlier operation could reload it too. The test completes it right after the press. The events are late, not lost, as on a slow machine.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --lib revset_search`, `cargo test -p zanshin-jj --test it revset_search::`, `cargo test -p zanshin-ffi --test it revset_search_ffi::`, `cargo test -p zanshin-ffi --lib revset_search` -- expected: all pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make test-core test/worker/revset_search_test.dart`, `cargo make test-app test/features/graph`, `cargo make test-app test/features/settings` -- expected: all pass
- `cargo make --allow-private test-core-analyze`, `cargo make --allow-private test-dart-analyze`, `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_core` -- expected: clean

**Checks run (2026-12-07):**
- `cargo test -p zanshin-jj --lib revset_search`: 1 passed; `--lib revset::`: 26 passed; `--test it revset_search::`: 17 passed
- `cargo test -p zanshin-ffi --test it revset_search_ffi::`: 4 passed; `--lib revset_search`: 4 passed
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check`: clean
- `cargo make codegen`: run; a further run changes nothing. It also re-wraps the prototype of `zanshin_revset_counts` in `zanshin_ffi.h`; the signature is the same
- `cargo make test-core test/worker/revset_search_test.dart`: 7 passed
- `cargo make test-app test/features/graph`: 1709 passed; `test/features/settings`: 149 passed; `test/test_worker_guard_test.dart test/architecture`: 11 passed
- `graph_error_real_worker_test.dart` again after its last formatting: 8 passed
- `test-core-analyze`, `test-dart-analyze`: 0 findings; `dart format` in `app` and `packages/zanshin_core`: 0 changed
- Item 3's test alone: 15 of 15 runs passed with the 500 ms wait still in it. Without the wait, and with twice as many busy processes as CPUs, 7 of 7 finished runs passed; the 8th was cut off by the tool's time limit of 600 s
- Not run: the full gate and coverage (gate rule), the parity oracle (no jj verb changed), a look at the running app

**Witnesses:**
- `a_failing_entry_fails_only_itself` (zanshin-jj): `called Result::unwrap() on an Err value: Warned { value: Backend("The revset has fewer than the expected 1 revisions (got 0)"), warnings: [] }`
- `revset_counts_answer_per_entry_and_leave_last_precondition_unchanged` (zanshin_core, real worker): `ZanshinFfiException(jj.jj_lib_error: The revset has fewer than the expected 1 revisions (got 0))`
- "a configuration that fails on evaluation leaves the count of one selected right after it alone" (app, real worker): `expect(count('1 of 2 changes match'), findsOneWidget)` found 0 widgets
- `graph_error_card_test.dart`, the cases "does not parse" and "names a missing revision": 0 widgets with "The graph could not be loaded" in `graph-error`. The case "fails on evaluation" passed before the change too
- `graph_error_real_worker_test.dart`, "a revsets.log that … is the card's without a search, and the menu's; …": "names a missing revision" and "does not parse" found 0 widgets with "The graph could not be loaded"; "fails on evaluation" found 0 widgets with "Fails: The revset has fewer than the expected 1 revisions (got 0)" in `graph-search-menu-log`, seen with the old condition put back for one run
- "an untouched composer whose description changed unseen …" (item 3): with a 500 ms wait after the second `describe`, the old test failed at `expect((workingCopy, description), (at, 'theirs\n'), reason: 'the first Commit writes nothing')`; the working copy was another change
- No witness: `a_commit_the_backend_cannot_read_fails_the_call` guards behaviour that did not change, and was not seen failing
- No witness: the assertions added after the review in `graph_view_model_test.dart` and in `a_cap_stops_the_count_and_a_zero_cap_only_parses_and_resolves`. The review changed no behaviour; the tests above are the witnesses

**After the review's patches**, every command under "Commands" was run again: zanshin-jj 1 and 17 passed, zanshin-ffi 4 and 4 passed, clippy and rustfmt clean, `test-core` 7 passed, `test-app` 1709 (graph) and 149 (settings) passed, both analyze steps 0 findings, `dart format` 0 changed.

## Auto Run Result

Status: built

**Cleared by the story loop's orchestrator (2026-12-07):** the file's folder is now in this clone's `.git/info/exclude`; the file itself is untouched. What follows is the run's own text.

**Blocking condition:** `finalization left repository dirty`. The work is finished, reviewed and committed. One untracked file that this run did not write is left in the working tree:
`packages/zanshin_shell_macos/macos/zanshin_shell_macos/.swiftpm/xcode/xcuserdata/ralph.bergmann.xcuserdatad/xcschemes/xcschememanagement.plist`.
It holds Xcode's scheme order for one user. It appeared at 20:05:21 during the run, in the same second as the same kind of file in `app/macos`; `UserInterfaceState.xcuserstate` of `Runner.xcworkspace` followed at 20:08:58. So it probably comes from the workspace being open in Xcode. The ignore rules in `app/` do not reach `packages/`. The run neither deleted nor committed it and added no ignore rule, because the file is not its own and the task allows nothing beyond the three items. Once the file is removed or ignored, the status is `built`.

**Items**
1. Fixed (ac94e96d). A revset that fails on evaluation is the error of its own entry. The defect is real, but it showed in the configurations window: the search menu's saved searches show no counts.
2. Fixed (ac94e96d). Without a search, a `revsets.log` that names a missing revision or does not parse shows the graph's error card. The menu's row still reads "Fails: …".
3. Fixed (ac94e96d), in the test only. The watcher's events wait until the test has pressed, and `graph.init` runs outside `runAsync`.

**Files changed**
- `crates/zanshin-jj/src/revset_search.rs` -- both evaluation steps of a count use `evaluation_error`
- `app/lib/src/features/graph/graph_view_model.dart` -- `_fail` sets both errors without a search
- `crates/zanshin-jj/src/repo.rs`, `crates/zanshin-ffi/src/revset_search.rs`, `schemas/envelope.fbs`, `docs/ffi-abi.md`, `docs/rust-error-codes.md`, `repo_handle.dart`, `zanshin_worker.dart` -- documentation; `zanshin_ffi.h`, `envelope_generated.rs`, `bindings.dart`, `envelope_zanshin.ffi_generated.dart` -- generated from it
- Tests: `crates/zanshin-jj/tests/it/revset_search.rs`, `packages/zanshin_core/test/worker/revset_search_test.dart`, and in `app/test/features/graph/`: `graph_error_card_test.dart`, `graph_error_real_worker_test.dart`, `graph_real_repo_test.dart`, `graph_view_model_test.dart`, `revset_configs/revset_configs_real_worker_test.dart` (new)

**Review:** 28 findings from four lenses. Five entries patched, all `low`: one sentence in `rust-error-codes.md`, two comments, and tests for both errors, for `cap == 0` and for the Reload case. The run applied them itself, because the implementing subagent could only be continued in the background. Three entries deferred, all `medium` and older than this change (frontmatter). The rejected findings and their reasons are in the Review Triage Log.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 5).

**Verification:** the targeted checks above, all passed. Not run: the full gate and coverage (gate rule), the parity oracle (no jj verb changed), the running app.

**Residual risks**
- While the card for a broken `revsets.log` stands, every action is off, Undo included, as for any failed load since Story 14.52. New for a missing name: a user who deletes the bookmark that `revsets.log` names must pick `all()` before Undo works.
- Item 3's recorded failure kept no assertion. The fixed order is shown to fail the old test, not to be what failed that day. Why `graph.init` inside `runAsync` broke the order rests on two traces and on reading the code.
