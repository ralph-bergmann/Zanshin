---
title: 'Story 14.5 closing run: blank diff lines copy, one layout request per operation, the composer reads fresh'
type: bugfix
ticket: ''
created: '2026-12-04'
status: built
baseline_revision: 'a2a96b11a0ff3774a67ce244022ef7bfe1dbb2b6'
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
warnings: [oversized]
deferred:
  - summary: >-
      An untouched composer (no kept draft) skips the fresh read, so its Commit or Split sends the loaded description as -m and can write it over a newer description another tool wrote that the graph has not loaded yet.
    evidence: |-
      runComposer reads fresh only when _composerDrafts[key] holds a draft; without one, _composerParagraphs takes composerFields, which is draftFrom(description) of the last loaded entry. jj commit without -m starts from the current description. Pre-existing; this closing run's item 3 is scoped to an edited draft. Raised by the blind-hunter, edge-case-hunter and intent-alignment lenses.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart runComposer
    severity: medium
    resolved: >-
      2026-12-07 — fixed (Story 14.32, commit 8202ae99).
---

<intent-contract>

## Intent

**Problem:** Three items Story 14.5 deferred, all verified real at `a2a96b11`.
1. A diff line with empty text renders an empty `Text`; Flutter's `RenderParagraph` registers no `Selectable` for it, so `_DiffSelectionDelegate.getSelectedContent` (`app/lib/src/features/graph/diff_selection_scope.dart`) never sees it, and copying first / (blank) / third gives `first\nthird`.
2. "a describe through the handle fires exactly one more layout request" (`app/test/features/graph/graph_actions_test.dart`) is flaky under load. A probe (25 rounds while `cargo test -p zanshin-jj -p zanshin-ffi` ran) showed two causes: (a) in about a third of the rounds one describe delivered **two** `OpHeadsChangedEvent`s, 0-60 ms apart, and so two layout requests. jj's `update_op_heads` writes the new head file, then removes the old one; under load the removal lands in a second 50 ms debounce batch of the watcher (`crates/zanshin-ffi/src/watcher.rs` `handle`), which reports it as one more op-heads change. (b) The event arrived up to 360 ms after the describe, close to the test's fixed 600 ms `settle()`.
3. `InspectorViewModel.runComposer` (`app/lib/src/features/graph/graph_inspector.dart`) runs `jj commit` / `jj split` with the edited composer draft at once. It never reads the description fresh, so it can write over a newer description that another tool wrote and the graph has not loaded yet. The describe form's `save` reads fresh first.

**Approach:**
1. An empty code line renders a zero-width-space stand-in, so it registers a selectable. The delegate copies a fragment that is exactly the stand-in as an empty line.
2. The watcher ignores op-heads events whose kind is a removal: a removed head never brings a new operation, because jj writes the new head first. The test waits for the first new request and only then gives stray requests the settle window.
3. `runComposer` follows `save`'s rule (Ralph, 2026-12-04). With a kept composer draft and no hint showing, it first reads the description through `details.show`. If that differs from the draft's base, it writes nothing, marks the key as hinted, reloads the graph and shows the composer hint. A second press writes the user's text.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: one commit per item (`git commit --no-gpg-sign`, message ending `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`), so each item has its own hash. Item 3's hint uses the existing `_DescriptionChangedHint` (`inspector-composer-load-new`) and the existing l10n string; no new strings.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: weaken the flaky test's "exactly one more" assertion; change the composer when it has no kept draft (an untouched composer); change the FFI schema or the Dart event types; touch other Story 14.5 code.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| I1 | Blank line copied | new file `first`, ``, `third`; drag from first to third, Cmd+C, both layouts | clipboard `first\n\nthird` | none |
| I2 | Removal batch | watcher batch whose op-heads events are all `Remove(_)` | no `OpHeadsChanged` pending | none |
| I3 | Creation batch | op-heads `Create(_)` or `Any` event | `OpHeadsChanged` as before | none |
| I4 | Composer over an unseen description | edited composer draft, description changed in the repo but not loaded; Commit | nothing runs, hint shows, text stays; second Commit runs `-m` the user's text | none |
| I5 | Composer, description unchanged | edited draft, nothing changed elsewhere; Commit | runs at once after one fresh `show` | none |
| I6 | Composer fresh read refused | `details.show` throws `ZanshinFfiException` | nothing runs; the refusal is reported through `graph.reportRefusal` with the composer's action; the draft stays | as `save` |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_LineText.build` (about line 1460): the plain `Text(text, ...)` branch is the one an empty line takes. Empty lines have no word marks (`diffWordMarks` cuts at the shown length 0), so the `Text.rich` branches never see empty text.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_DiffSelectionDelegate.getSelectedContent` (line 206) joins each fragment's `plainText` with `\n`. Map a fragment that equals the stand-in exactly to `''`. Keep a real U+200B inside a longer line. Share the stand-in as one constant that both files use.
- `app/test/features/graph/inspector_diff_view_test.dart` -- group "Story 10.52: the selection follows the pointer…" (line 3080) has `drag`, `copy` and `_ZoomedDiff`. Add the I1 test there (macOS variant, both `DiffLayoutSetting` values). An empty line is `_line('+     ${'2'.padLeft(4)}|')`. Check how `_line` parses that before you rely on it.
- `crates/zanshin-ffi/src/watcher.rs` -- `handle` (line 208) loops `for event in events { for path in &event.paths ... }`. Skip `WatchKind::OpHeads` paths when `event.kind` is `EventKind::Remove(_)`. Leave heartbeat paths unchanged, because jj rewrites `checkout` by rename. A rescan event is `EventKind::Other` and stays. notify 8.2 on macOS runs FSEvents in precise mode (`translate_flags(flag, true)`), so a removal arrives as `Remove(File)`. Inline tests use the `batch` helper with `EventKind::Any`; add a helper or a parameter for a kind. Document the rule on `handle`.
- `app/test/features/graph/graph_actions_test.dart` -- test at line 153: replace the `await settle();` after `describeAt` with `await until(() => requests.length > before);` and then `await settle();`, keeping `expect(requests, hasLength(before + 1))`.
- `app/test/features/graph/tmp_flake_probe_test.dart` -- untracked probe the planner wrote (25 rounds, prints layout-request and event times). Use it to confirm item 2 under load (see Verification), then **delete it; never commit it**.
- `app/lib/src/features/graph/graph_inspector.dart` -- `save` (line 797) is the model for the fresh read: `details.show(key)`, `_disposed` check, `RepoHandleClosedError` -> null, refusal -> `_log.warning` + `graph.reportRefusal(action, error)` + `GraphActionRefused`. `_hinted` (line 275) is the describe form's set; add a separate composer set and clear it where `_hinted` is cleared for the composer's key: `loadNewComposerDescription`, a done `runComposer`, and where `composerFields` drops a stale draft (mirror `draftOf`'s comment). `composerDescribedMeanwhile` (line 748) becomes `set.contains(key) || _changedUnder(_composerDrafts, key)`. `runComposer` (line 1064) must decide on the fresh read before `_composerError = null` and `graph.run`. The base is `_composerDrafts[key]!.base`. Update the doc comments of `runComposer` and `composerDescribedMeanwhile`.
- `app/test/features/graph/graph_inspector_test.dart` -- group "the describe form and the composer follow the description" (line 1952). The composer tests at 2120-2176 show the setup (`details.files[_at]`, `details.fileDiffs[_at]`, `pump(tester, select: _at)`, `_part('inspector-composer-run')`). The Save tests at 1995-2118 show the fresh-read pattern (`details.descriptions[...] = 'theirs\n'; details.ops++;`, `details.shows`, `details.refuse`). Add I4, I5 and I6 there. Check that the fake `details.show` follows the real `RepoGraphDetails.show` (returns the current description; `refuse` throws).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart`, then `inspector_diff_hunk.dart` + `diff_selection_scope.dart` -- I1 test red (`first\nthird`), then the stand-in and its mapping; commit item 1.
- [x] `crates/zanshin-ffi/src/watcher.rs` -- inline test I2/I3 red, then the removal filter; `app/test/features/graph/graph_actions_test.dart` -- the wait change; probe under load; delete the probe; commit item 2.
- [x] `app/test/features/graph/graph_inspector_test.dart`, then `graph_inspector.dart` -- I4-I6 tests red where they test new behaviour, then the composer's fresh read and hint set; commit item 3.

**Acceptance Criteria:**
- WHEN a drag selects diff lines that include an empty line and the user copies, the clipboard shall hold an empty line in its place, in both layouts.
- WHEN one jj operation completes under load, the graph shall make exactly one more layout request.
- WHEN the composer's Commit or Split is pressed with an edited draft while the repository's description differs from the draft's base, the composer shall write nothing and show "The description changed since you opened this." with Load new, keeping the user's text; a second press shall write the user's text.

## Implementation Notes

Commits: item 1 `f0569bd1`, item 2 `7c704cc5`, item 3 `e2c36950`.

- Item 1: the stand-in is the public const `emptyLineStandIn` in `diff_selection_scope.dart`; `_LineText` shows it for an empty plain line, and `getSelectedContent` maps a fragment equal to it to `''` (shortcut comment there).
- Item 2: `handle` skips op-heads paths of events whose `kind.is_remove()`; the heartbeat keeps its removals. The inline helper `batch` now calls a new `batch_of(kind, paths)`.
- Item 3: the composer's fresh read lives in a private helper `_composerReadFresh` (the analyzer's `avoid_long_functions` / `avoid_high_cognitive_complexity` refused it inline in `runComposer`). `save` was not touched, so the two fresh reads stay separate code; sharing one helper would mean changing `save`, which this run must not touch. The hint set is `_composerHinted`, cleared in `loadNewComposerDescription`, a done `runComposer`, and in `composerFields` when the kept draft is gone.
- Stand-in correction (item 3): the fake `_Actions.run` in `graph_inspector_test.dart` wrote the description only for a describe. It now also gives a commit's `-m` (and a split's `-m` without `-A` / `-B`) to the change it names, as jj does (`cli/src/commands/split.rs` at v0.47.1: the first commit keeps the change id unless the move flags are used). Four tests set `details.descriptions[_at] = 'Fix\n'` before the composer run to stand in for that write; with the fresh read the composer correctly refused to run over that unseen description, so three of them failed. The pre-set lines are gone; the stand-in writes the description now.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 30 findings — high 0, medium 4, low 18, false 7, maybe-false 1
- findings:
  - `[low]` `[reject]` (blind-hunter) `runComposer` builds its action before the fresh read's `await`, so typing, a selection change or a second press during the read acts on the old action — the read is one local worker call of a few milliseconds, and `save` has the same shape; guarding it adds branches for a case users will hardly meet.
  - `[medium]` `[defer]` (blind-hunter) An untouched composer (no kept draft) skips the fresh read and sends the loaded, possibly stale description as `-m` — real and pre-existing; the intent scopes item 3 to "an edited draft", so it is deferred (frontmatter `deferred`).
  - `[low]` `[patch]` (blind-hunter) A refused fresh read does not set `_composerError`, so the composer shows no inline refusal and the `runComposer` doc is untrue — `_composerError = error` set when `_key == key`; the I6 test checks it.
  - `[low]` `[reject]` (blind-hunter) `_composerReadFresh` duplicates `save`'s fresh read — sharing it means changing `save`, Story 14.5's code beyond what the item needs; the two copies are short and side by side.
  - `[low]` `[patch]` (blind-hunter) `emptyLineStandIn` holds a literal invisible U+200B — written as the escape `'​'`.
  - `[false]` `[reject]` (blind-hunter) `composerFields` clears `_composerHinted` as a getter side effect, so the hint depends on read order — `_ComposerState.didUpdateWidget` reads `composerFields` before the body's build reads `composerDescribedMeanwhile`, as `draftOf` does for the form; "a composer draft typed back to its prefill after the run hint goes, and the hint with it" shows the hint gone.
  - `[low]` `[reject]` (blind-hunter) The run shows the hint when another tool wrote exactly the draft's text — needs another tool to write the user's exact text; fixing it adds a condition to the compare.
  - `[low]` `[patch]` (blind-hunter) `OpHeadsChanged` / `OpHeadsChangedEvent.paths` docs still say any changed file — reworded in `watcher.rs` and `repo_event.dart`: written heads only, a removal alone reports nothing.
  - `[low]` `[patch]` (blind-hunter) The watcher test lacks a batch with a creation and a removal together — step added: one batch with `Create(new)` and `Remove(old)` gives `paths == [new]`.
  - `[low]` `[reject]` (blind-hunter) No composer test runs Split through the fresh read — the read sits in `runComposer` before the verb's action runs and does not depend on the verb; Commit covers that path.
  - `[low]` `[reject]` (blind-hunter) No test changes the selection during the read — tied to the rejected first row.
  - `[medium]` `[defer]` (blind-hunter) No test covers the untouched composer — same root cause as the deferred untouched-composer row.
  - `[low]` `[reject]` (edge-case-hunter) Typing during the fresh read commits the older text and the done case drops the newer draft — same as the first blind-hunter row.
  - `[low]` `[reject]` (edge-case-hunter) A selection change during the read runs the old key's action and clears the new selection's error — same as the first blind-hunter row; the run is what the user pressed for that change.
  - `[low]` `[patch]` (edge-case-hunter) A refused read never sets `_composerError` — patched with the blind-hunter row.
  - `[false]` `[reject]` (edge-case-hunter) A composer draft kept for a key that is not selected gets base `''` and a spurious hint — the composer's fields write through `_ComposerController.changed(model, data.key)`, the shown selection's key, so `updateComposerDraft` always runs with `key == _key` and records the loaded description.
  - `[medium]` `[defer]` (edge-case-hunter) No kept draft: the composer sends a possibly stale description — same root cause as the deferred row.
  - `[false]` `[reject]` (edge-case-hunter) A selection of only an empty line copies `''` where nothing was copied before — the selected text is an empty line, and copying it as empty is the correct content.
  - `[low]` `[patch]` (verification-gap) No composer test shows a run writes at the first press when the hint already shows from a loaded newer description — test added mirroring the describe form's; seen red with the guard narrowed to `_composerHinted`.
  - `[low]` `[reject]` (verification-gap) The run compares the fresh read with the base, not with the shown fields, so a draft equal to another tool's new text gets the hint — same as the blind-hunter row on equal text.
  - `[medium]` `[defer]` (intent-alignment) An untouched composer still writes a stale description without a fresh read — same root cause as the deferred row.
  - `[low]` `[reject]` (intent-alignment) Split has no test — same as the blind-hunter Split row.
  - `[low]` `[reject]` (intent-alignment) Item 2's product witness is a unit test, below the real-watcher level — the real-level test is `graph_actions_test.dart`'s, which asserts exactly one request; its failure needs machine load, which the planner's probe produced (two events in about 8 of 25 rounds) and the post-fix run under the same load did not (0 of 25, the test 70/70).
  - `[maybe-false]` `[reject]` (intent-alignment) The settle before `before` is still a fixed wait, so a late pre-describe event could give `before + 2` — both probe runs (50 rounds, half under load) always had `before = 1`; if real it would be low.
  - `[false]` `[reject]` (intent-alignment) The fake `details.show` is not checked against the real one — the fake takes a commit id or a bare change id and returns the current description, as `RepoGraphDetails.show` does for a revision, and throws `refuse`; it is the same fake the `save` tests use.
  - `[false]` `[reject]` (intent-alignment) The ZWSP changes what every empty line renders, height and semantics included — an empty `Text` already lays out one line of the style's height, the ZWSP has zero width, and VoiceOver reads nothing for it.
  - `[low]` `[reject]` (intent-alignment) A blank context line side by side is not tested — the same `_LineText` and mapping serve it; filler cells render no `_LineText`.
  - `[low]` `[reject]` (intent-alignment) A real line of exactly one U+200B copies as empty — the shortcut comment names it; such a line is rare enough not to warrant marking stand-ins.
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result` with per-item outcomes — written at Finalize, as the workflow orders.
  - `[false]` `[reject]` (intent-alignment) `composerFields` has a side effect — same as the blind-hunter getter row.

## Design Notes

Item 2 alternatives that were rejected: dropping removal paths after an existence check (`path.exists()`) breaks the inline tests' fake `/r/...` paths, and it races with a fast next operation. A Dart-side guard cannot tell a second event from a new operation without an extra op-head read. The kind filter does not lose a real operation, because `update_op_heads` adds the new head before it removes the old ones. When FSEvents coalesces a stale `ITEM_CREATED` flag onto a removal, notify also emits a `Create` event, which still fires. That case only keeps the extra request; it never loses one. If the probe under load still shows doubles after the filter, record the result and say so in the Auto Run Result. Do not weaken the test.

Item 1 stand-in: `'\u{200B}'` (zero-width space) has zero width and does not change the line height. An exact-match mapping keeps a real line whose text is longer than one ZWSP intact. Shortcut comment: a source line that is exactly one U+200B copies as empty.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart` -- I1 red before the fix, then green.
- `cargo test -p zanshin-ffi --lib watcher::` -- the new test red before the filter, then green; `cargo test -p zanshin-ffi --test it events_ffi::` -- green.
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings`; `cargo fmt --all --check` -- clean.
- Item 2 under load: in one Bash call start `cargo test -p zanshin-jj -p zanshin-ffi` in the shell background (`&`), wait about 15 s, then `cargo make test-app test/features/graph/tmp_flake_probe_test.dart`. Before the filter (the planner's run) about 8 of 25 rounds showed two `OpHeadsChangedEvent`s. After the filter, expect one per round. Then run `cargo make test-app test/features/graph/graph_actions_test.dart` the same way, under load.
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- I4-I6 red before the change where they test new behaviour, then green.
- `cargo make test-app test/features/graph/` -- green.
- `cargo make --allow-private test-dart-analyze` and `dart format --set-exit-if-changed` on the touched app files -- clean.

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (I1 alone) -- red before the fix, green after; whole file green (131 tests).
- `cargo make test-app test/l10n` -- green (the stand-in const passes the hard-coded-strings guard).
- `cargo test -p zanshin-ffi --lib watcher::` -- the new test red before the filter, then 8/8 green.
- `cargo test -p zanshin-ffi --test it events_ffi::` -- 4/4 green.
- `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` -- clean. `cargo fmt --all --check` -- clean.
- Probe under load (`cargo test -p zanshin-jj -p zanshin-ffi` running in the background, started 15 s before): `tmp_flake_probe_test.dart`, 25 rounds -- every round exactly one `OpHeadsChangedEvent` and one new layout request (times 728-954 ms after the round's start, events 100-330 ms after the describe). The planner's run before the filter showed two events in about 8 of 25 rounds. The load run was still running when the probe finished (its integration suite took 378 s).
- `cargo make test-app test/features/graph/graph_actions_test.dart` under the same load -- 70/70 green. The probe was then deleted; it was never committed.
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- I4-I6 red before the change, green after (268 tests).
- `cargo make test-app test/features/graph/` -- 1462 green, after the last commit.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after deleting the probe, whose own 3 findings were the only ones left at item 1). `dart format --set-exit-if-changed` on every touched Dart file -- unchanged.
- Not run, as the gate rule says: `cargo make test`, `test-full`, `coverage`. No FFI or schema change, so no `cargo make codegen`; no jj verb change, so no parity oracle.
- Orchestrator's re-run after the review patches (`8930b0e7`): `cargo test -p zanshin-ffi --lib watcher::` 8 passed; `--test it events_ffi::` 4 passed; `cargo clippy -p zanshin-ffi --all-targets -- -D warnings` clean; `cargo fmt --all --check` clean; `cargo make test-app test/features/graph/` 1463 passed; `cargo make --allow-private test-dart-analyze` and `test-core-analyze` 0 findings each; `dart format --set-exit-if-changed` on `app/lib/src/features/graph`, `app/test/features/graph` and `repo_event.dart` unchanged.

**Witnesses:**
- `inspector_diff_view_test.dart` "a drag over an empty line copies it as an empty line (both layouts)" -- without the fix: `Expected: 'first\n\nthird'`, `Actual: first\nthird` (unified layout, the first one).
- `watcher.rs` inline `a_removed_op_head_is_no_op_heads_change_but_a_created_one_is` -- without the filter: panicked at "a removed head alone is no new operation".
- `graph_actions_test.dart` "a describe through the handle fires exactly one more layout request" -- a test change only (it waits for the first new request before the settle window); the behaviour it guards is the watcher filter above. Green under load after the filter; the planner's probe showed the doubles before it.
- `graph_inspector_test.dart` "a composer run over a description changed unnoticed writes nothing and shows the hint; a second run writes" (I4) -- before the change: `Expected: empty`, `Actual: [Instance of 'GraphCommit']`.
- "a composer run whose description did not change writes at once, after a fresh read" (I5) -- before the change: `Expected: contains 'wwwwwwwwwwww'`, `Actual: ['cwwwwwwwwwwww', 'cnnnnnnnnnnnn']`.
- "a composer run whose fresh read is refused writes nothing and reports the refusal as the commit" (I6) -- before the change: `Expected: empty`, `Actual: [Instance of 'GraphCommit']`.
- "a composer draft typed back to its prefill after the run hint goes, and the hint with it" -- with the `composerFields` clear taken back: `Expected: false`, `Actual: <true>` (no edit is left for the hint).
- "after a composer run showed the hint, Load new puts in the description the run found" -- with both the `loadNewComposerDescription` and the `composerFields` clear taken back: the hint still found. Each clear alone keeps it green, because the rebuild after Load new reads `composerFields` too; the clear in `loadNewComposerDescription` (and the one in a done `runComposer`, where the draft goes as well) has no witness of its own for that reason.
- Review patches (`8930b0e7`): "a composer run whose fresh read is refused…" now also expects `inspector.composerError` to be the refusal -- without the `_composerError = error` line: `Expected: ZanshinFfiException(jj.internal: the read failed)`, `Actual: <null>`. "an edited composer whose hint already shows writes at the first run" -- with the guard narrowed to `!_composerHinted.contains(key)`: `Bad state: No element` at `actions.ran.single` (nothing ran). The watcher test's new step (one batch with `Create(new)` and `Remove(old)`) checks the filter keeps the written head; the stand-in escape and the doc rewording change no behaviour. Checks: `graph_inspector_test.dart` 269 green, `inspector_diff_view_test.dart` 124 green, `test/l10n` green without the `l10n-ignore` comment (dropped), `cargo test -p zanshin-ffi --lib watcher::` 8/8, clippy and fmt clean, `test-dart-analyze` and `test-core-analyze` 0 findings, `dart format` unchanged.
- Stand-in correction: the three tests "Story 11.23: a title draft typed and deleted, then a commit with a message: the title prefills it", "Story 11.23: a typed title draft goes when the composer commits with a message" and "a composer run drops the describe hint with the draft: the form opens again without it" failed with the new fresh read and the old pre-set description (for example `Expected: null`, `Actual: (details: , summary: abc)`); green after the stand-in writes the commit's description.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`f0569bd13cba6dfd9b69ba38bcdcc6ba752d9340`, stand-in written as an escape in `8930b0e7cfb20cbe0e6c7b0d8aa2a69c14e68da9`): verified real. An empty diff line now renders a zero-width-space stand-in, so it registers a selectable, and the copy turns that fragment back into an empty line: first / (blank) / third copies as `first\n\nthird` in both layouts.
2. Fixed (`7c704cc523968bc3461ed57e15b8fdd455108eeb`; docs and a test step in `8930b0e7cfb20cbe0e6c7b0d8aa2a69c14e68da9`): reproduced under load. With `cargo test -p zanshin-jj -p zanshin-ffi` running, about 8 of 25 describes delivered two `OpHeadsChangedEvent`s and so two layout requests. jj writes the new op head and then removes the old one, and under load the removal landed in a second 50 ms debounce batch. The watcher now ignores op-heads removals, and the test waits for the first new request before its settle window. The "exactly one more" assertion is unchanged. After the fix, under the same load: 25 of 25 rounds had one event, and `graph_actions_test.dart` passed 70/70.
3. Fixed (`e2c369508b40ae838391c79d2de282c50a5ee0fc`, refusal shown in `composerError` in `8930b0e7`): verified real. With a kept draft and no hint showing, the composer's Commit and Split first read the description. When it differs from the draft's base, nothing is written, the hint with Load new shows and the graph reloads. A second press writes the user's text, and a press while the hint already shows writes at once. A refused read writes nothing and shows the refusal. The test fake `_Actions.run` now writes a commit's or split's `-m` to the change it names, as jj does.

**Commits:** `f0569bd13cba6dfd9b69ba38bcdcc6ba752d9340` (item 1), `7c704cc523968bc3461ed57e15b8fdd455108eeb` (item 2), `e2c369508b40ae838391c79d2de282c50a5ee0fc` (item 3), `8930b0e7cfb20cbe0e6c7b0d8aa2a69c14e68da9` (review patches).

**Files changed:**
- `app/lib/src/features/graph/diff_selection_scope.dart`: `emptyLineStandIn`, and its mapping back to an empty line in `getSelectedContent`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: `_LineText` shows the stand-in for an empty line.
- `crates/zanshin-ffi/src/watcher.rs`: `handle` skips op-heads removals; the event docs; an inline test.
- `packages/zanshin_core/lib/src/worker/repo_event.dart`: the `OpHeadsChangedEvent` docs.
- `app/lib/src/features/graph/graph_inspector.dart`: `_composerHinted`, `_composerReadFresh`, and the fresh read in `runComposer`.
- `app/test/features/graph/{inspector_diff_view_test,graph_actions_test,graph_inspector_test}.dart`: the witnesses, the deterministic wait, and the corrected fake.

**Review:** four lenses, 30 findings: high 0, medium 4, low 18, false 7, maybe-false 1.
- Patched (all `low`): the refused read now sets `composerError`; the stand-in escape; the op-heads docs; a watcher test step with a write and a removal in one batch; a test that the composer writes at the first press while the hint shows.
- Deferred (`medium`): an untouched composer (no kept draft) skips the fresh read and can write the loaded description over a newer one. This is pre-existing and outside item 3's "edited draft". It is in frontmatter `deferred`.
- Rejected, with reasons in the Review Triage Log: the action going stale during the fresh read (a window of a few milliseconds); the duplication with `save` (sharing it would mean changing `save`); the hint when another tool wrote exactly the draft's text; no Split test (the read does not depend on the verb); no test of a blank side-by-side context line; the U+200B shortcut; the level of item 2's witness; the fixed settle before the describe; and the `false` rows.
- Follow-up review recommended: false (patched: high 0, medium 0, low 5 entries).

**Verification:** every witness was seen red without its change (listed under Witnesses). After the patches: watcher tests 8 passed; `events_ffi::` 4 passed; clippy and fmt clean; `test/features/graph/` 1463 passed; app and core analyze 0 findings; `dart format` unchanged. The full gate was not run, per the loop's gate rule.

**Residual risks:**
- If FSEvents merges a stale "created" flag into the old head's removal, a doubled layout request can still happen. That only costs an extra reload; it never loses one.
- The load reproduction of item 2 is not part of the committed suite; it needs a loaded machine.
- The deferred untouched-composer case remains.
- Two of the composer's hint clears (in Load new, and after a run that succeeds) have no failing test of their own, because the rebuild that follows also clears the hint.
