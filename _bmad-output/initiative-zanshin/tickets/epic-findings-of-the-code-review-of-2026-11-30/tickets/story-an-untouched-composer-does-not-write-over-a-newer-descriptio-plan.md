---
title: 'Story 14.32: an untouched composer does not write over a newer description'
type: bugfix
ticket: '32'
created: '2026-12-04'
status: built
baseline_revision: '27ff8fa45d9a1d474c78ba1fd14f291521381b59'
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
deferred: []
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** `InspectorViewModel.runComposer` (`app/lib/src/features/graph/graph_inspector.dart`) reads the description fresh only when the composer has a kept draft. An untouched composer (no draft) sends the description of the last loaded entry as `-m`, so its Commit or Split can write that text over a newer description that another tool (an agent's `jj describe`) wrote and the graph has not loaded yet. The closing run of Story 14.5 deferred this (`plan-14-5-closing-run.md`, frontmatter `deferred`).

**Approach:** Reproduce first with a widget test against a real worker. If it reproduces, the untouched composer follows the edited composer's rule (decision of 2026-12-04, Ralph, refine of 14.32): Commit or Split first reads the description; a newer one writes nothing, shows the existing hint "The description changed since you opened this." with "Load new", and keeps the text shown; a second press writes the text shown. If it does not reproduce, record what was tried in `## Auto Run Result` and change no product code.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: R5. Reuse the existing composer hint (`_DescriptionChangedHint`, button key `inspector-composer-load-new`) and its l10n string; no new strings, no new widgets. Commits use `git commit --no-gpg-sign` and end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the edited composer's rule or the describe form's Save (Story 14.5); change an untouched composer that follows a newer description once the graph has loaded it (Story 14.5, criterion 4); touch Rust, the FFI or `packages/zanshin_core`; start `flutter run` or any backgrounded process (a Marionette check goes to `deferred:`); split `graph_inspector.dart` (Story 14.13).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-a | Race, Commit (real worker) | untouched composer on `@` showing `loaded`; `repo.handle.describe(@, 'theirs')`; Commit before the graph reloads | jj writes nothing (`@` keeps `theirs`, no new commit); hint with Load new shows; summary field still `loaded` | none |
| R5-b | Second press (real worker) | R5-a's hint shows; Commit again | the new commit's description is `loaded`; hint gone | none |
| R5-c | Race, Split | as R5-a with Split (the composer's alternative on `@`, or a partial pick) | nothing runs, hint shows, text kept; second press runs Split with `-m` the shown text | none |
| R5-d | Load new | R5-a's hint shows; tap Load new | fields show `theirs`; hint gone | none |
| R5-e | Unchanged description | untouched composer, nothing changed elsewhere; Commit | runs on the first press after one fresh read; no hint | none |
| R5-f | Fresh read refused | untouched composer; `details.show` throws `ZanshinFfiException` | nothing runs; refusal reported as the composer's action and in `composerError` (as the edited path) | as the edited path |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart` -- the whole change.
  - `runComposer` (about line 1078): today `final String? base = _composerDrafts[key]?.base; if (base != null && !composerDescribedMeanwhile(key)) { … _composerReadFresh … }`. Make the read run for an untouched composer too, with base `description ?? ''` (what `composerFields` prefilled from). Capture the shown fields (`composerFields`) before the `await`, because the graph may reload during the read. Update its doc comment.
  - `_composerReadFresh` (about line 1477): on `fresh != base` it adds `_composerHinted`, calls `graph.reload()`, notifies. For an untouched composer it must also hold the text shown (see Design Notes).
  - `composerFields` getter (line 436): clears `_composerHinted` when there is no kept draft. It must not clear it while held text exists, and must return the held text before `draftFrom(description)`.
  - `loadNewComposerDescription` (line 769), the done branch of `runComposer` (line 1096): clear the held text with the draft and the hint. `updateComposerDraft` (line 953): an edit replaces the held text (remove it).
  - `_ComposerState.didUpdateWidget` (line 6203) reloads the controller from `composerFields` when `composerDraftOf(key) == null`; with held text `composerFields` returns it, so the fields keep it. Check this; do not change the widget unless the test shows it is needed.
  - `save` (line 809) is the describe form's: do not touch.
- `app/test/features/graph/graph_real_repo_test.dart` -- real worker widget tests (`ZanshinWorker.start`, `initRepo(path, backend: 0)`, `WorkerProjectRepos(worker).open`, `_settle` alternating `tester.runAsync` and pumps, cleanup). Add the R5-a/R5-b witness here: `GraphViewModel` + `RepoGraphSource(repo)` + `RepoGraphActions(repo)`, `InspectorViewModel(graph:, details: RepoGraphDetails(repo, FakeProjectsEnvironment(), root: path), viewed: ProjectViewedStore(settings, path), settings:)` with a `SettingsStore.load` on a temp `settings.json` (see `test/helpers/settings_rig.dart:114`, `test/helpers/settle_settings.dart`), pumped as `shellHost(SizedBox(width: 460, height: 840, child: GraphInspector(model: inspector)))` (pattern: `graph_inspector_test.dart` `pump`, line 496). Write a file into the repo so `@` has files and the composer shows; describe `@` as `loaded` through the handle before the graph loads; select `@`'s change id. Real-worker calls run inside `tester.runAsync`; outside it the watcher's event is not processed, so the press lands before the reload. Read the result through `repo.handle` (status / show / log), not through the view model.
- `app/test/features/graph/graph_inspector_test.dart` -- group "the describe form and the composer follow the description" (line 1952). Its composer tests (2120-2277) show the fake setup: `details.files[_at]`, `details.fileDiffs[_at]`, `details.descriptions[_at]`, `pump(tester, select: _at)`, `editComposer`, `runComposer` (taps `_part('inspector-composer-run')`), `details.ops++` for an operation the graph has not seen, `details.refuse`, `details.shows`, `actions.ran`. Add R5-c (Split; see how tests at about line 3577 make Split the composer's verb), R5-d, R5-e and R5-f there for an untouched composer. Existing untouched-composer tests now also make a fresh read: if one fails, check the fake `_Details.show` / `_Actions.run` against the real `RepoGraphDetails.show` and jj's commit/split before you change the test.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_real_repo_test.dart` -- add the R5-a/R5-b witness; run it red on the unchanged code (reproduction, criterion 1). If it does not reproduce, stop: record what was tried in `## Implementation Notes`, change no product code, commit the test only if it passes and adds a guard.
- [x] `app/test/features/graph/graph_inspector_test.dart` -- add R5-c, R5-d, R5-e, R5-f; run red where they test new behaviour.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- the fresh read for an untouched composer and the held text (Design Notes); all tests green.
- [x] One commit for the change and its tests.

**Acceptance Criteria:**
- WHEN an untouched composer's Commit or Split is pressed while the repository holds a newer description the graph has not loaded, the composer shall read the description first, jj shall write nothing, and the composer shall show "The description changed since you opened this." with "Load new" while its fields keep the text they showed.
- WHEN that hint shows and the user presses Commit or Split again, the new commit shall carry the text the fields show.
- WHEN that hint shows and the user presses "Load new", the fields shall show the newer description and the hint shall go.
- WHEN an untouched composer's description did not change and the user presses Commit or Split, the commit shall run on the first press and no hint shall show.

## Implementation Notes

- The defect reproduced against a real worker: on the unchanged code the first Commit of an untouched composer wrote `loaded` over `theirs` and started a new working copy.
- `runComposer` now makes the fresh read whenever no hint shows. With no kept draft the base is `description ?? ''` and the fields shown (`composerFields`) are taken before the `await` and passed to `_composerReadFresh` as `hold`. A newer description stores them in the new map `_composerHeld`, as the Design Notes say. `composerFields` returns `draft ?? held ?? draftFrom(description)` and clears the hint only when there is neither. Load new, a done run and an edit (`updateComposerDraft`) remove the held text.
- `_ComposerState.didUpdateWidget` needed no change: with held text `composerFields` returns it, so the fields keep it.
- The real-worker witness waits for `composerSettling` to end before it checks that the hint is gone after the second Commit. Until the new layout lands, the composer still shows the change as it was before the run.
- No existing test had to change. The fakes `_Details.show` (a bare change id is accepted, as jj accepts it) and `_Actions.run` already match the real reads and verbs for these cases.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 20 findings — high 0, medium 1, low 13, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) A kept draft typed back to its prefill holds nothing, so after the reload it is dropped and the fields show the newer description — that is the edited-composer path of Story 14.5 (non-goal), pinned on purpose by "a composer draft typed back to its prefill after the run hint goes, and the hint with it".
  - `[low]` `[patch]` (blind-hunter) The `_ComposerState.didUpdateWidget` comment says an untouched composer shows the description as it is now — reworded to cover held text (`b55d69dd`).
  - `[low]` `[reject]` (blind-hunter) Held text outlives the composer session (selection change, Discard, cleared picks) — it lives exactly as long as a kept composer draft and its hint, the Story 14.5 rule; the hint shows with it, so the next run writes knowingly. Changing that adds clears in several places for a rare path.
  - `[low]` `[reject]` (blind-hunter) A describe-form Save does not drop the composer's held text and hint — the same holds for an edited composer's draft (pre-existing); the hint keeps showing, so the user sees the conflict before a run.
  - `[low]` `[patch]` (blind-hunter) The fake-based Split and Load new tests did not assert the inspector had loaded `theirs` before "the text shown stays" — `expect(inspector.description, 'theirs\n')` added to both (`b55d69dd`); green without extra pumps.
  - `[low]` `[reject]` (blind-hunter) No test edits held text (the `_composerHeld.remove` in `updateComposerDraft`) — the draft wins over held text in `composerFields`, so the line only shows in a contrived sequence (edit after the hint, empty the fields, another describe); a test for it adds setup for a path users will hardly meet.
  - `[low]` `[reject]` (blind-hunter) No test for a held composer across a selection change or cleared picks — tied to the rejected session-lifetime row.
  - `[low]` `[reject]` (blind-hunter) Every untouched run now waits on the fresh read with no busy state, so a second press inside the read can start a second run — the window is one local worker call of a few milliseconds, the same shape the closing run of 14.5 rejected for the edited path; once `graph.run` starts, its busy guard and `composerSettling` hold off further presses.
  - `[low]` `[reject]` (edge-case-hunter) A second press while the first read is in flight runs a stale action — same as the busy-state row above.
  - `[low]` `[reject]` (edge-case-hunter) An edit typed during the fresh read is followed by held pre-edit text that can resurface if that draft is later dropped — needs typing inside a few-millisecond read and a later stale drop of an empty draft; the guard adds a condition for that.
  - `[false]` `[reject]` (edge-case-hunter) Load new before the reload lands shows the old text and the next press hints again — the read itself calls `graph.reload()`; once the layout lands the untouched fields follow the newer description (Story 14.5 criterion 4), and a press before that correctly finds the description still differs from what is shown.
  - `[medium]` `[patch]` (verification-gap) No test parks the fresh read while the graph loads the newer description, so taking the base or the held text after the `await` would pass every test — test added: "an untouched composer whose fresh read waits while the graph loads the newer description holds the text it showed before the read"; seen red with the held text taken after the read (`b55d69dd`).
  - `[low]` `[patch]` (verification-gap) The `didUpdateWidget` comment no longer covers held text — same patch as the blind-hunter comment row.
  - `[low]` `[reject]` (intent-alignment) Split's criteria 3 and 4 are checked against the fakes, not what jj writes — the fresh read sits in `runComposer` before the verb's action and does not depend on the verb; the real-worker test shows what jj writes for Commit, and the fake `_Actions.run` writes a split's `-m` as jj does (corrected in the 14.5 closing run).
  - `[false]` `[reject]` (intent-alignment) Criterion 5 (Load new) is tested only against fakes — it is a UI behaviour with no jj write; a widget test that taps Load new and reads the field is the level the witness rule asks for.
  - `[low]` `[reject]` (intent-alignment) Criterion 6 for Split has no test — the read does not depend on the verb; R5-e covers the path for Commit.
  - `[false]` `[reject]` (intent-alignment) The red run is recorded only in an untracked plan — the plan is committed at Finalize.
  - `[false]` `[reject]` (intent-alignment) A refused fresh read now blocks an untouched composer, which no criterion names — the Notes' decision says the untouched composer behaves like an edited one, and the edited one blocks on a refused read.
  - `[low]` `[reject]` (intent-alignment) The real-worker test depends on the watcher's real-time delay — if the timing slips it fails (no hint), never passes falsely; outside `tester.runAsync` the watcher's event is not processed.
  - `[false]` `[reject]` (intent-alignment) The Story 14.5 criterion 4 boundary has no new test — existing tests "an untouched composer shows a newer description; an edited one keeps its text under the hint" and "a composer draft typed back to its prefill is dropped when the description changes" cover it and pass.

## Design Notes

Held text, not a kept draft: the untouched composer's shown text cannot be stored as a draft in `_composerDrafts`. `_keptDraft` drops a draft that equals the prefill of its base once the description changes (Story 14.5, criterion 4), and an empty prefill counts as untouched too. A draft with base = the fresh text would also be dropped before the reload lands when the old description was empty. Instead keep a separate per-key map, for example `final _composerHeld = <String, InspectorDraft>{};`: the text an untouched composer showed when its run found a newer description. `composerFields` returns `draft ?? held ?? draftFrom(description)`, and clears `_composerHinted` only when there is neither. The second press skips the read because the key is hinted, as in the edited path, and writes the held text. Load new, a done run and an edit clear the held text. The read itself stays one helper (`_composerReadFresh`) for both paths; pass it the text to hold when the composer is untouched.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/graph_real_repo_test.dart` -- the witness red before the change, green after.
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- new tests red before the change where they test new behaviour, all green after.
- `cargo make test-app test/features/graph/` -- green.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed` on the touched files (run from `app/`) -- unchanged.

**Witnesses:** each test failed on the unchanged code:
- `graph_real_repo_test.dart` "an untouched composer whose description changed unseen commits nothing and shows the hint; a second Commit writes the text it shows" (R5-a, R5-b): failed at `expect((workingCopy, description), (at, 'theirs\n'))`, actual `(<new @>, loaded\n)`. The first Commit wrote over `theirs`.
- `graph_inspector_test.dart` "an untouched composer split over a description changed unnoticed writes nothing and shows the hint; a second run splits with the text shown" (R5-c): failed at `expect(actions.ran, isEmpty)`, actual `[GraphSplit]`.
- `graph_inspector_test.dart` "after an untouched composer run showed the hint, Load new puts in the description the run found" (R5-d): failed at `expect(hint, findsOneWidget)`, 0 found.
- `graph_inspector_test.dart` "an untouched composer whose fresh read waits while the graph loads the newer description holds the text it showed before the read" (review fix): failed with the held text taken after the read (`_composerHeld[key] = composerFields` inside `_composerReadFresh`) at `expect(shown(tester, composerSummary), 'about $_at')`, actual `theirs`. The code was then put back.
- `graph_inspector_test.dart` "an untouched composer whose description did not change commits at the first run, after one fresh read" (R5-e): failed at `expect(details.shows.where(... == _at), hasLength(1))`, length 0.
- `graph_inspector_test.dart` "an untouched composer whose fresh read is refused writes nothing and reports the refusal as the commit" (R5-f): failed at `expect(actions.ran, isEmpty)`, actual `[GraphCommit]`.

**Checks run:**
- `cargo make test-app test/features/graph/graph_real_repo_test.dart`: red before the change (above), all 3 tests pass after it.
- `cargo make test-app test/features/graph/graph_inspector_test.dart`: the 4 new tests are red before the change (above). After it, all pass (276 with the real-repo file, after `dart format`).
- `cargo make test-app test/features/graph/`: all 1468 pass.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on the 3 touched files: 0 changed (after one formatting pass on the two test files).
- No Rust, FFI or `zanshin_core` change, so no cargo checks were needed. The full gate was not run, per the gate rule.
- Orchestrator's re-run after the review patches (`b55d69dd`): `cargo make test-app test/features/graph/` 1469 passed; `cargo make --allow-private test-dart-analyze` 0 findings; `dart format --set-exit-if-changed` on the 3 touched files 0 changed.

## Auto Run Result

Status: built

**Reproduction.** The finding reproduced against a real worker: an untouched composer on `@` showing `loaded`, a `describe` of `@` to `theirs` through the handle that the graph had not loaded, then Commit. On the old code the commit wrote `loaded` over `theirs` and started a new working copy.

**Fix.** An untouched composer now follows the edited composer's rule (decision of 2026-12-04). Commit or Split first reads the description. A newer one writes nothing, shows "The description changed since you opened this." with "Load new", and keeps the text shown (held in `_composerHeld`, taken before the read). A second press writes the text shown. Load new shows the newer description. An unchanged description writes on the first press, after one read. A refused read writes nothing and shows the refusal, as on the edited path.

**Commits:** `8202ae99c74ebfe9a49703d7b10e4280764bb81e` (fix and tests), `b55d69dd8d920697b43429d9d2b6b5647c6aa6b9` (review patches).

**Files changed:**
- `app/lib/src/features/graph/graph_inspector.dart`: `_composerHeld`; the fresh read in `runComposer` for an untouched composer; `composerFields`, Load new, a done run and an edit handle the held text; doc comments.
- `app/test/features/graph/graph_real_repo_test.dart`: the real-worker witness (Commit, then a second Commit).
- `app/test/features/graph/graph_inspector_test.dart`: Split, Load new, unchanged description, refused read, and the read parked while the graph reloads.

**Review:** four lenses, 20 findings: high 0, medium 1, low 13, false 6.
- Patched: the parked-read test (medium); the description checks in two tests and the `didUpdateWidget` comment (low).
- Deferred: none.
- Rejected, with reasons in the Review Triage Log: the typed-back draft (14.5's edited path), held text across a selection change or a describe-form Save (mirrors kept drafts), no test for editing held text, the press during the few-millisecond read, an edit during the read, Load new before the reload lands, Split tested through the stand-in only, no Split test for criterion 6, the real-worker test's timing, and the `false` rows.
- Follow-up review recommended: false (patched: high 0, medium 1, low 2 entries).

**Verification:** every witness was seen red without its change (Witnesses above). After the patches: `test/features/graph/` 1469 passed; app analyze 0 findings; `dart format` unchanged. The full gate was not run, per the loop's gate rule.

**Residual risks:**
- The real-worker witness relies on the watcher's event arriving only in real time; if that changes it fails rather than passing falsely.
- An untouched composer's Commit and Split now make one more worker read (it snapshots the working copy) before they run.
- No running-app check (Marionette); the hint and its string are the existing ones.
