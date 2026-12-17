---
title: 'The Push window says "new on origin" and "delete on origin" instead of "add to" and "delete from" a commit [UI]'
type: feature
ticket: '123'
created: '2026-12-17'
status: done
baseline_revision: '1028234e87803385a6e742b8fc1cbf5e210ead52'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-push-window-says-new-on-origin-and-delete-on-origin-inst.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      With two remotes the Push window cuts the second commit id of a move at its first width, and nothing shows the
      whole line.
    evidence: |-
      A move line has 64 characters of 6.6 px, so it needs about 422 px; beside "origin" it has about 417 px at the
      window's first width of 560. The second commit id then ends in "…" after 8 to 10 digits, and beside
      "moved on origin" after 2. Both change ids stay whole, and a wider window shows everything. The text of a move and
      the room for it are as before this story. A tooltip with the whole line would do, or fewer digits of the commit ids.
    location: >-
      app/lib/src/features/sync/push_sheet.dart, _RemoteLine; design system push.css, .zs-push-move
    severity: low
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.124, item 2.
---

<intent-contract>

## Intent

**Traces:** R18 (Push sheet), REQ-01 to REQ-14 of the ticket

**Problem:** The line under a bookmark or a tag in the Push window is jj's own text. "add to A" and "delete from A" read as if the push changed the commit A, and they do not name the remote. Until all dry runs have answered, the line names no kind at all, although the bookmark list mostly tells it.

**Approach:** The app writes the line itself from the kind and the two sides that the bridge already sends: "new on origin, at A" and "delete on origin, was at A". Moves keep jj's words. The early rows show the same line from the first frame, as far as the bookmark list tells it; only an unknown direction stays an open place.

## Boundaries & Constraints

**Always:**

- The dry run's rows count. The app never overrules them with what it read from the lists.
- The colour of each kind stays, and so do the results beside the line ("pushed", "moved on origin", "rejected", "not pushed", "not sent", "refused", "skipped", "behind", "diverged") and their style.
- No row changes its height, and no id moves sideways, when the dry runs confirm an early line.
- A stands for the change id (bold prefix, `/n`) and the first 12 digits of the commit id, dimmed, as today; change ids only through `ZsChangeId`.
- Work under the rules of `_bmad-output/project-context.md`. The app's new words are ARB strings; jj's words of a move are literals with a trailing `// l10n-ignore: <reason>`. Comments say why; no story, epic or ticket references in them.
- Every server, app or watcher started for a check is stopped again. Never run the normal app bundle (it overwrites Ralph's window frames): use the catalogue or pictures from a temporary widget test.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A change of the push command, of the bridge (`PushRef.action` stays jj's text), of Rust, or of toasts and messages outside the Push window.
- "forward by n commits"; new data from jj for a tag's direction; a direction that the app guesses.
- The clickable prototype in `_bmad-output/implementation-artifacts/design/`.
- Publishing to claude.ai (design-artifacts A and B): Ralph's, after the loop. Design changes go to the repo's files only.
- Changes of `_bmad-output/project-context.md`, of `.claude/settings*.json` or of the ticket file.
- Editing files with sed, perl, python or heredocs through Bash, and inline scripts (`python -c`, `node -e`, …): use Read, Edit and Write. Background tasks for tests or checks: run them in the foreground with a raised timeout.
- Commits: the workflow's session commits.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

A and B are a change id and a commit id each.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01 | New ref, one remote | Dry run: add, to B | "new on origin, at B", green; a tag too | No error expected |
| REQ-02 | Deleted ref, one remote | Dry run: delete, from A | "delete on origin, was at A", warn | No error expected |
| REQ-03 | Moved ref | Dry run: forward, backward, sideways | "move forward from A to B" and the other two, as jj writes them | No error expected |
| REQ-04 | Two remotes chosen | Moved on `origin`, new on `upstream` | "origin" + "move forward from A to B"; "upstream" + "new, at B"; deleted: "delete, was at A" | No error expected |
| REQ-05 | The push failed in part | One ref pushed, one rejected | The same lines beside "pushed" and "rejected" | No error expected |
| REQ-06 | VoiceOver | Any row above, early and final | The row's label holds the same words | No error expected |
| REQ-07 | Early row, new or deleted | No row of the remote (or a tracked one without a target); local ref deleted | The whole text of REQ-01 or REQ-02 (REQ-04 with several) in the first frame, in the kind's colour | No error expected |
| REQ-08 | Early row, tracked bookmark that differs | Only `behind` > 0 / only `ahead` > 0 / both > 0 | "move forward" / "move backward" / "move sideways", "from A to B", in the first frame | No error expected |
| REQ-09 | Early row, direction unknown | A moved tag; an untracked bookmark of the same name on another commit | "move", a place as wide as "forward", "from A to B" | No error expected |
| REQ-10 | That place | 299 ms and 300 ms after the opening | Empty, then the Skeleton; no other line has a place | No error expected |
| REQ-11 | Conflicted ref | The local or the remote side has several targets | No kind and no place for one; only the ids of a side that has one, as today | No error expected |
| REQ-12 | The dry run confirms | Early line with a known or an open kind | Same left edge of every id, same row height | No error expected |
| REQ-13 | The dry run differs | Early "move forward", dry run "move sideways" | The dry run's line | No error expected |
| REQ-09 | Untracked ref on the same commit | Both sides exist and are equal | Nothing moves, so no "move" and no place: "from A to A", as today | No error expected |

</intent-contract>

## Code Map

App (under `app/`):

- `lib/src/features/sync/push_early_rows.dart` -- `PushEarlyTarget`, `PushEarlyLine` (`from`, `to`), `_Ref`, `pushEarlyRows` (41 builds the line), `_differs`, `_refs`, `_target`. A conflicted side has `present: true` and a null `target`. `RemoteBookmark(:ahead, :behind)` has `RefDistance?` (`lower`, `upper`); jj counts exactly, so `lower == 0` means none. `ahead` = commits only the remote has, `behind` = commits only the local one has. `RemoteTag` has no counts, and neither has an untracked bookmark.
- `lib/src/features/sync/push_sheet.dart` -- `_EarlyRow` (775) and `_EarlyLine` (809) for the early rows, `_remoteLines` (987) and `_ResultRow` (1464) with `_RemoteLine` (1990) for the dry run's and the finished rows; `_actionSpans` (1780) is the only reader of `PushRef.action`; `_idSpans` (1806), `_actionTone` (1861). `_RowShell` merges a row into one semantics node. Class doc 24–36 and the docs of `_EarlyRow` and `_EarlyLine` become untrue.
- `lib/src/features/sync/push_sheet_model.dart` -- class doc 28–31 ("carry no choice, no kind of move and no refusal"); `splitOf` (511) reads `before` / `after`. No logic change expected.
- `lib/l10n/app_en.arb` -- push strings around 2990–3210; each key has an `@key` with a description; then `flutter gen-l10n` in `app/` (its output is committed).
- `packages/zanshin_core/lib/src/ffi/git_push_result.dart` (read only) -- `actionKind`, `before`, `after` and their change ids go together: add = only after, delete = only before, a move = both, no kind = neither.
- `test/features/sync/push_early_rows_test.dart` -- real worker; `_mixedRepo` / `_createGitRepo` (commits A, its child B, C beside B), bookmarks sorted `name-`.
- `test/features/sync/push_sheet_test.dart` -- group "before the first dry runs answer" (931) with `opening`, `textOf`, `from`, `places`; 1084, 1101, 1123, 1191, 1260, 1289 expect the old early lines; 1814–1910, 2632, 3660 the old final ones.
- `test/helpers/fake_remote_sync.dart` -- `pushRef` (516) gives an action without its sides and lets a test invent one; `push_answers.dart` (96) too. `test/conformance/remote_sync_conformance_test.dart` `_rows` (415) compares stand-in and worker.
- `test/helpers/fake_bookmark_list.dart` -- `remoteRow(… ahead:, behind:)`; a real tracked row that differs from a present local one always has both.
- `widgetbook/folders/sync.dart` -- `_ref` (285), `_bookmark` (275), `_untrackedPlan`, `_pushedSkipping`, `_namedPlan`, `_plan`, `_pushedWithRejection`: rows with an `action` and without sides.

Design system (under `_bmad-output/implementation-artifacts/design_system/`):

- `components/push/PushDialog.jsx` (`ZS_KIND` 12, header comment 76–99, `kindOf` 172, `move` 183, `earlyMove` / `earlyKind` / `earlyRow` 184–196, rows 246–255), `PushDialog.d.ts` (13–31, 58, 86–95), `PushDialog.prompt.md` (16–20, 36, 39, 46, 51), `push.css` (2–4, 8–9, 28, 37–44, 56–67), `push.card.html` / `push-paper.card.html` (equal below their heads), `ui_kits/desktop/app.jsx` (421–428), `readme.md` (dated entries end at 169; rule at 363), `_ds_bundle.js`, `_ds_manifest.json`.
- `.claude/skills/design-artifacts/` -- `SKILL.md` C and E; `render_check.js`: steps "Push" (109–124), "Push, before the dry runs answer" (125–172), the kit's "push" (316–341) and "a push to its end" (423–433, which finds rows by "→" and "deleted").

## Tasks & Acceptance

**Execution** (test first, each behaviour; run it red, keep the assertion line for "Witnesses"):

- [x] `app/test/conformance/remote_sync_conformance_test.dart` and `app/test/helpers/fake_remote_sync.dart`, `push_answers.dart` -- let `_rows` compare which sides and change ids a row has, see it fail on the stand-in, then let `pushRef` derive jj's `action` from the kind and the sides as the bridge does (add: after; delete: before; a move: both; no kind: none). Tests give a kind, and sides where they matter, but no invented action words.
- [x] `app/test/features/sync/push_early_rows_test.dart` -- REQ-08 against the real worker: bookmarks tracked while equal and then moved backward and sideways, a moved tag; the early kind equals the dry run's `actionKind`, and is null for a tag's move, an untracked ref and a conflict.
- [x] `app/lib/src/features/sync/push_early_rows.dart` -- the kind of each line, see Design Notes.
- [x] `app/test/features/sync/push_sheet_test.dart` -- widget tests for every other row of the matrix; adapt existing tests only where a requirement changed the expectation, and say so in Implementation Notes.
- [x] `app/lib/l10n/app_en.arb` (+ generated files), `app/lib/src/features/sync/push_sheet.dart`, `push_sheet_model.dart` (doc) -- one line widget for early, planned and finished rows, see Design Notes.
- [x] `app/widgetbook/folders/sync.dart` -- demo rows with their sides, tracked demo bookmarks with their counts, and one early row with an open direction.
- [x] Design system files above -- see Design Notes; then bundle, manifest and render checks as in `SKILL.md` C and E, with the new number of checks in `SKILL.md` if it changed.

**Acceptance Criteria:**

- REQ-01, REQ-02, REQ-03, REQ-04: WHEN the dry runs have answered, each line shall read as in the matrix, for bookmarks and tags.
- REQ-05, REQ-06: WHEN the push has ended, the lines shall keep their words, and a row's semantics label shall hold them.
- REQ-07, REQ-08, REQ-12: WHILE no dry run has answered, a new, a deleted and a tracked moved bookmark shall show the whole line that the dry run later confirms, and no id shall move when it does.
- REQ-09, REQ-10, REQ-11, REQ-13: the early row shall claim no more than the lists tell, and the dry run's line shall replace it.
- REQ-14: The Push cards and the kit shall render the same lines in Night and Paper without a console error, `bundle_check.js` shall report `differing 0, stale hashes 0`, and `render_check.js` shall report `0 failed`.

## Implementation Notes

- **App.** `PushLine` (`kind`, `from`, `to`) serves the early, the planned and the finished rows; `pushLineOf(PushRef)` builds it from a dry run's ref. `_RemoteLine` draws all three, `_EarlyLine` and `_actionSpans` are gone, and the app no longer draws `PushRef.action`. Four new strings: `pushSheetNew`, `pushSheetNewThere`, `pushSheetDelete`, `pushSheetDeleteThere`.
- **Stand-ins.** `pushRef` takes no `action` any more: it derives jj's text and the sides from the kind, as the bridge does. `remoteRow` got `conflicted`, `remoteTag` got `commit`.
- **Existing expectations that changed in `push_sheet_test.dart`, and why:**
  - The early rows' texts hold the kind (REQ-07, REQ-08). The fixture's `zeta` got the counts that a real tracked row has.
  - "an early row claims nothing" is now "claims no more than the lists tell"; its label holds its lines (REQ-06).
  - The Skeleton counts are lower, because only the checkbox and an open direction have a place (REQ-10).
  - The final lines of new and deleted refs read "new on origin, at …" and "new on upstream, at …" instead of "add to …" (REQ-01, REQ-04).
  - "an action line's tone follows its kind, not its words" is gone, as the app no longer draws jj's words for it. The group "a line says what the push does to the ref on its remote" checks words and colour together.
- **Catalogue.** New demo tag `nightly`: an open direction early, forward in the plan, new on upstream.
- **Design system.** A line stands under the name in every row. `density.css` lost its rule for the one-line row, and `.is-multi` is gone. Both cards are 3827px high now, so their viewport is 1800x3850 (was 1800x3550). `render_check.js` has a new step "Push, what it does to each ref" with 6 checks: 333 instead of 327.
- **Seen, not changed:** with two remotes at the window's first width (560) the second commit id of a move ends in "…" after 8 to 10 digits, and beside "moved on origin" after 2. The text of a move is jj's as before; a wider window shows it whole.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

The lenses read the diff without this plan and without the generated `_ds_bundle.js` and `_ds_manifest.json`, which `bundle_check.js` compares. The patches were applied in the main session, because a resumed subagent runs in the background, which this run forbids.

- verdicts: 33 findings — high 0, medium 0, low 25, false 8, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[patch]` The ids move by one character when an open direction turns out backward or sideways, while the docs say without a condition that no id moves — real for a moved tag: the place is as wide as "forward" (REQ-09 of the matrix), the two other words have 8 letters. No width fits both. `PushDialog.prompt.md` and the doc of `_directionWidth` now name the exception.
    - `[low]` `[reject]` An early line can announce a move that the push never makes (an untracked bookmark that is behind or diverged) — real until the dry runs answer, and wanted: REQ-09 asks for "move" wherever the list gives no direction. That such a text goes with the answer is tested now, see the tenth finding.
    - `[low]` `[patch]` An untracked ref on the same commit reads "from A to A" early, and the docs contradict it — the text is the one the matrix asks for; `PushDialog.prompt.md` had no word on it. It now says so, for the early line and for the empty one after the dry run.
    - `[low]` `[reject]` A ref that is conflicted on both sides, or conflicted here and new there, has an early row without text — real, and what REQ-11 and the matrix ask for: no kind, and only the ids of a side that has one. The dry run brings jj's words for the conflict.
    - `[low]` `[defer]` With two remotes the second commit id of a move is cut at the window's first width, and nothing shows the whole line — real, and the same before this story, which left a move's text alone.
    - `[low]` `[patch]` `_kind` reads a lower bound of 0 as "none" without saying why — correct, as jj's index counts exactly; the doc of `_kind` now gives that reason.
    - `[false]` `[reject]` `PushLine` allows "move add" and "move delete" — `render_row` in `crates/zanshin-jj/src/push.rs` derives the kind from the sides and gives each side its change id, or fails as a whole; `_kind` derives it from the same sides. No such row exists.
    - `[false]` `[reject]` `_sentenceSpans` crashes if a translation drops `{commit}` — the app has English texts only, and the widget tests read all four of them.
    - `[low]` `[patch]` Finished rows with several remotes have no test for the new words — true. "a partial push with nothing exported …" now reads the lines of both remotes.
    - `[low]` `[patch]` The test of the early rows says "no row" moves, and its stand-in leaves out refs that a real dry run lists without a kind — true. The stand-in names them now as the worker does, the test sees their early text go, and its name says what it compares.
    - `[low]` `[patch]` The design docs name other pills than the app has — the component has no "skipped", and the app has no "up to date". `PushDialog.prompt.md` now says what the app shows for both.
    - `[low]` `[reject]` The kit shows commit ids of 8 digits, the app 12 — true, and a comment in the kit says so. The sample's ids serve the whole kit, which shows 8 everywhere else; both Push cards show the line at its real length.
    - `[low]` `[reject]` VoiceOver gets no hint that a direction is still open — REQ-06 asks for the same words as on the screen, and "move from A to B" is true.
    - `[low]` `[patch]` The test holds a raw, invisible placeholder character — replaced with `PlaceholderSpan.placeholderCodeUnit`.
  - Edge Case Hunter
    - `[low]` `[patch]` The ids move by one character for backward and sideways — the first finding of the Blind Hunter.
    - `[low]` `[reject]` After the dry runs an untracked ref on the same commit keeps a blank line without a pill — real, and the same before this story. Such a ref is rare, and a pill for it needs a new text.
    - `[low]` `[reject]` A remote with a long name pushes the ids out of the line — needs a name of more than about 35 characters, or 16 beside "moved on …", at the first width. REQ-01 wants the name in the sentence, and the window can be made wider.
    - `[low]` `[defer]` With several remotes every move line of the design system ends in "…" at 560 px — the fifth finding of the Blind Hunter; the app does the same.
    - `[low]` `[reject]` A refusal, a rejection or a skip note stands above the line and pushes it down — real, and so since the early rows exist: Story 14.122 says that such a row gets taller. No id moves sideways, and a dry run that refuses a ref does not confirm its line.
    - `[low]` `[reject]` The early line claims a move of an untracked bookmark that the dry run takes back — the second finding of the Blind Hunter, REQ-09.
    - `[false]` `[reject]` `PushDialog` shows a Skeleton for ever when a dry-run target has no kind — `PushDialog.d.ts` requires `kind`, and the cards and the kit give it.
  - Verification Gap Reviewer
    - `[low]` `[patch]` No test pins "new on origin" for a tracked bookmark that the remote does not have yet — true. The real worker's repository has such a bookmark now (`pending`), and its early kind is compared with the dry run's.
    - `[low]` `[patch]` After a push to several remotes no test checks that each result line names its remote — the ninth finding of the Blind Hunter.
  - Intent Alignment Auditor (descriptive; each divergence counts as one finding)
    - `[false]` `[reject]` REQ-09 read literally: an untracked bookmark on the same commit has no "move" and no place — the list does tell that nothing moves; the matrix has its own row for it.
    - `[low]` `[patch]` REQ-12: the ids of a moved tag shift for backward and sideways — the first finding of the Blind Hunter.
    - `[false]` `[reject]` REQ-04: with several remotes the remote stands twice beside "moved on origin" — the ticket keeps the results as they are and counts the line alone.
    - `[false]` `[reject]` "Push @ as a new bookmark" has no such line before the push — it never had a line per remote, and the ticket speaks of the line under a bookmark or a tag. After the push its bookmark has one, with the new words.
    - `[low]` `[reject]` No test compares the window's words of a move with jj's text — the conformance test compares the same words, derived from the kind, with the worker's. Other words of jj at a new pin would turn the Rust tests red, and the fix would be one literal.
    - `[low]` `[patch]` REQ-05 is tested with one remote only — the ninth finding of the Blind Hunter.
    - `[false]` `[reject]` REQ-08 compares the kind with the real worker, not the window's text — the widget tests read the text of each kind, so the two together cover it.
    - `[low]` `[patch]` No test sees that the early text of a conflicted ref goes when the dry runs answer — the tenth finding of the Blind Hunter.
    - `[low]` `[patch]` REQ-13: a dry run that names no kind is not tested as a change from an early line — the tenth finding of the Blind Hunter.
    - `[false]` `[reject]` REQ-14: the render checks load neither the cards nor Paper — the verification notes hold both: the cards and the kit in headless Chromium, Night and Paper, without a console error.

## Design Notes

**The line's data.** `PushEarlyLine` gets `PushActionKind? kind` and serves the dry run's rows too, so it loses the "Early" in its name (`PushLine`, with `PushLineTarget`). A small function turns a `PushRef` into one (reuse `_target`). For the lists:

- a conflicted side → null;
- the remote lacks the ref (no row, or a tracked row without a target) → add;
- the ref is deleted here → delete;
- `ahead` and `behind` are there → forward (`ahead.lower == 0`), backward (`behind.lower == 0`), else sideways; only `behind` or only `ahead` can be 0, as the commits differ;
- else null.

**The line's widget.** `_EarlyLine` and `_RemoteLine` become one, because REQ-12 holds only if both draw the same text. It takes the remote's name always, plus whether several remotes are shown, as the text of one remote names it too. It drops `_actionSpans` and builds:

- add / delete → the ARB sentence with "{change} {12 hex}" as its `{commit}`, that part then drawn with `_idSpans` (as `ZsChangeId.within` does it; search from the end, because a remote's name may hold the same text). Four keys: new and delete, with and without the remote;
- a move → jj's words;
- no kind, two different commits → "move", the open place, "from A to B". The ids stand where "move forward" puts them;
- no kind otherwise → "from A" and "to B" as far as they exist.

Tone by kind (`_actionTone`) for early lines too, so that the dry run changes no colour; without a kind an early line stays quiet. Only the checkbox's place and the direction's place show a Skeleton.

**Design system.** The component follows the app: one line per remote under the name, also with a single remote (the sentence is too long for a column beside the name), in the kind's colour; the kind's pill goes. Pills stay for "up to date", "not sent", "refused", "behind", "diverged" and the results; as in the app, a conflicted ref and one that is behind or diverged has no text beside its pill. The inline Allow chip stays at the end of the name's line. `PushChange`'s object form gets an optional `commit`, drawn dimmed after the change id, and the cards and the kit give it. In the preview a line shows its kind where jj's lists know it: new, deleted, and a tracked bookmark's direction; a conflicted ref shows none; else "move" and the place (empty, then Skeleton). Both cards need one early row with an open direction and one deleted ref; correct their viewport height if the rows make them taller. `.d.ts`, `.prompt.md` (its *Ids* example too), the header comments, the readme's rule at 363 and one dated readme entry follow. Classes that `render_check.js` and the kit use (`zs-push-move`, `zs-push-dests`) stay where they still fit.

**Verify by eye:** pictures of the window (Night and Paper; one and two remotes) before the dry runs answer, after 300 ms, all answered, and done in part; compare them with the cards.

## Verification

**Commands:**

- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: all pass
- `cargo make test-app test/widgetbook`, `test/app`, `test/l10n`, `test/change_id_guard_test.dart`, `test/features/window` and `test/features/graph/graph_toasts_test.dart` -- expected: all pass (they use the stand-in, the strings or the catalogue)
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: exit 0
- `flutter test` in `packages/zanshin_ui` -- expected: all pass (it reads the design system's files)
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass; it still compares jj's own text, and no Rust changed

**Manual checks (if no CLI):**

- `bundle_check.js` and `render_check.js` as in `SKILL.md` E -- `differing 0, stale hashes 0`; `0 failed`; no console error in the cards and the kit, Night and Paper
- The pictures of "Verify by eye" -- the same words in the app and on the cards; nothing moves between the states except an open direction that gets its word

**Checks run (2026-12-17), on the finished tree unless noted:**

| Check | Outcome |
|---|---|
| `cargo make test-app` with `test/features/sync`, `test/conformance/remote_sync_conformance_test.dart`, `test/widgetbook`, `test/app`, `test/l10n`, `test/change_id_guard_test.dart`, `test/features/window`, `test/features/graph/graph_toasts_test.dart` | 1784 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 0 changed |
| `flutter test` in `packages/zanshin_ui` | 685 passed |
| `cargo test -p zanshin-parity --test oracle` | 643 passed |
| `bundle_check.js` | `blocks 78, differing 0, stale hashes 0` |
| `render_check.js` in headless Chromium, with the console log | `render checks: 333 passed, 0 failed`; only the two notices of React and Babel in the console |
| Both Push cards in headless Chromium, Night and Paper | no console error; looked at |
| The kit's Push window in Night and Paper | the early and the final lines are the same, no console error |
| Pictures of the app's window from a temporary widget test over the catalogue (removed): Night and Paper; one and two remotes early, after 300 ms and answered; done in part with one remote | looked at 10 of 16 (6 Night, 4 Paper): same words and colours as the cards, the ids stay where they are |

All rows but the last two were run a second time before the review, with the same outcome; both cards were looked at again, Night and Paper. After the review patches (tests, two doc comments, `PushDialog.prompt.md`) these were run again: the app tests of the first row (1784 passed), the analyze step (0 findings), the format check (0 changed) and `packages/zanshin_ui` (685 passed). Not run again, as nothing they read had changed: the parity oracle, `bundle_check.js` and `render_check.js`.

Not run: the full gate (the gate rule of this run), and the app itself. The early picture with two remotes already has its ticks, because the catalogue's demo answers the first dry run at once. The state without ticks and with two remotes is covered by the widget tests and by the cards.

**Witnesses** (test → failure seen without the change):

- `remote_sync_conformance_test.dart`, the extended `_rows`, against the old stand-in: 5 of 52 failed. `Expected 'origin | bookmark | fresh | add | add to <id> | [after, after change] | skip | newRemote: …'`, `Actual '… | add to <id> | [] | skip | …'`
- `push_early_rows_test.dart`, with a kind that is always null: 4 of 5 failed. `Expected: PushActionKind:<PushActionKind.sideways> Actual: <null> (origin, (kind: PushRefKind.bookmark, name: aside))`; `at location [0] is 'bookmark same | upstream ->A ?' instead of 'bookmark same | upstream ->A add'`
- `push_sheet_test.dart`, against the old widget: 12 of 162 failed.
  - "the window lists what differs by name, …": expected `zeta\norigin\nmove forward from zoldzold …`, got `zeta\norigin\nfrom zoldzold …`
  - "for 300 ms the checkboxes' places are empty, …": `Bad state: Too many elements` (a second Skeleton in the row)
  - "the first frame has what the lists tell …" (origin): expected `new on origin, at ksxypqwm bbbbbbbbbbbb` in green, got `to ksxypqwm bbbbbbbbbbbb` in the quiet colour
  - the same (origin and upstream): expected `new, at ksxypqwm …`, got `to ksxypqwm …`
  - "a direction that no list tells …": `'selection.isValid': is not true` (no line held "forward")
  - "a dry run that finds another move than the lists replaces the line": expected `move forward from qpvuntsm …`, got `from qpvuntsm …`
  - "the mode's dry run ticks what it sends …" and "another mode shows the Skeletons at once …": expected 6 Skeletons, found 12
  - "a change of the remotes lists the refs of the chosen ones in the next frame": expected `docs\nnew on upstream, at dnewdnew …`, got `docs\nto dnewdnew …`
  - "the line of a new bookmark names the change id before the dimmed commit id": found 0 widgets with `new on origin, at ksxypqwm 2d0dbb65bad8`
  - "new and deleted on the remote, …": expected `new on origin, at llllllll bbbbbbbbbbbb`, got `add to llllllll bbbbbbbbbbbb`
  - "once the push failed in part, …": `at location [0] is 'add to llllllll bbbbbbbbbbbb' instead of 'new on origin, at llllllll bbbbbbbbbbbb'`
- `push_sheet_test.dart`, with a part of the new code changed for one run:
  - a place 6 characters wide instead of 7: "the first frame …" and "a direction …" fail (`Expected: 178.198… Actual: 171.599…`)
  - a Skeleton from the first frame: "a direction …" fails (`Expected: no matching candidates, Found 2 widgets with type "ZsSkeleton"`)
- `render_check.js`, the new and the changed checks, against the old bundle: 322 passed, 11 failed, for example `Push: an early line, its open direction a place: got [["→plkmnvxo",""], …]`. The 11th, `push: no id is covered`, came from the new CSS under the old component.
- The tests that the review added, each with its line of the code broken for one run:
  - `push_early_rows_test.dart`, `_kind` without `!remote.present`: 4 of 5 fail. `Expected: PushActionKind:<PushActionKind.add> Actual: <null> (origin, (kind: PushRefKind.bookmark, name: pending))`
  - `push_sheet_test.dart`, "a partial push with nothing exported …", `_ResultRow` without `several`: `at location [1] is 'move forward from kkkkkkkk …'` where `'origin'` should stand
  - `push_sheet_test.dart`, "the first frame has what the lists tell …", `pushLineOf` with an invented side for a ref without one: `Expected: [] Actual: ['from qpvuntsm aaaaaaaaaaaa'] … bookmark-clash: origin keeps what it has, so the early line goes`

## Auto Run Result

Status: built

**What changed:** The line under a bookmark or a tag in the Push window reads "new on origin, at A" for a new ref and "delete on origin, was at A" for a deleted one; moves keep jj's words. With several remotes each line starts with its remote, then "new, at A" or "delete, was at A". The words are the same before the dry runs answer, after them and after the push, and VoiceOver reads them too. From the first frame the early rows show the whole line as far as jj's lists tell it. The direction of a moved tag or of an untracked bookmark stays an open place until the dry runs answer. The command, the bridge, the kinds' colours and the results did not change.

**Files:**

- `app/lib/src/features/sync/push_early_rows.dart` -- `PushLine` with its kind, `pushLineOf`, the kind from the lists
- `app/lib/src/features/sync/push_sheet.dart` -- one line widget for the early, the planned and the finished rows
- `app/lib/src/features/sync/push_sheet_model.dart` -- class doc only
- `app/lib/l10n/app_en.arb` and the generated files -- four new texts
- `app/test/features/sync/push_early_rows_test.dart`, `push_sheet_test.dart`, `push_sheet_model_test.dart`, `sync_island_test.dart`, `app/test/conformance/remote_sync_conformance_test.dart` -- new and adapted tests
- `app/test/helpers/fake_remote_sync.dart`, `push_answers.dart`, `fake_bookmark_list.dart`, `fake_graph_search_source.dart` -- stand-ins that follow the bridge
- `app/widgetbook/folders/sync.dart` -- demo rows with their sides, and the tag `nightly` with an open direction
- Design system: `PushDialog.jsx` / `.d.ts` / `.prompt.md`, `push.css`, `density.css`, both Push cards, `readme.md`, the kit's `app.jsx`, `_ds_bundle.js`, `_ds_manifest.json`
- `.claude/skills/design-artifacts/render_check.js` (6 more checks) and `SKILL.md` (their number)

**Review:** 33 findings of four lenses: 25 low, 8 false. Every finding and its reason stands in the Review Triage Log.

- Patched, eight entries, all low: tests for a tracked bookmark that the remote does not have yet, for the result lines of two remotes, and for an early text that goes when the dry run names no kind; a visible form of a hidden character in a test; the reason for reading a count of 0 as none; three statements in `PushDialog.prompt.md` (the one character that "backward" and "sideways" move the ids, an untracked ref on the same commit, the pills of the app).
- Deferred, low: with two remotes the second commit id of a move is cut at the window's first width.
- Rejected, low: what the ticket asks for (an early "move" that the dry run takes back, an empty line for a ref conflicted on both sides, VoiceOver without extra words, a note that makes a row taller), and what is rare or only sample data (a blank line for an untracked ref on the same commit, remotes with very long names, the kit's 8 digits, the missing comparison of the window's words with jj's text).
- Rejected as false: rows that the bridge cannot send, a translation that does not exist, a design-system row without its required kind, and five remarks of the intent audit that the ticket or the notes answer.

**Follow-up review recommended:** false. Patched entries by verdict: high 0, medium 0, low 8.

**Verification:** see the verification notes above. The app tests named there (1784), the analyze step, the format check, `packages/zanshin_ui` (685), the parity oracle (643), the bundle check (0 and 0) and the render checks (333 passed, 0 failed) are green. The full gate and the coverage were not run (gate rule of the loop); no Rust changed.

**Residual risks:**

- Nobody has looked at the window in the real app. Pictures of the catalogue, the cards and position checks stand in for it.
- A moved tag whose direction turns out backward or sideways shifts its ids by one character when the dry runs answer.
