---
title: 'The Push window says only what happens to a deleted bookmark, and a long line shows its whole text [fix] [UI]'
type: bugfix
ticket: '124'
created: '2026-12-17'
status: done
baseline_revision: '3de304e9d71538f47a1fec118bd491d87e6ad5d0'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-the-first-tick-in-the-push-window-moves-no-row-and-a-cut-lin.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      With two remotes, the first tick by hand can still move the rows below a bookmark that tracks one remote and is new
      on the other, and it takes that bookmark out of the push.
    evidence: |-
      The bare push and --all send such a bookmark, but jj refuses it when it is named by hand. The first tick on any
      other row ends the mode, so the bookmark is unticked, and its refusal, the help and the Track chip appear.
      A throwaway widget test with a stand-in of jj's plans showed it on 2026-12-17: the row below moved by 183 px (test
      font), and the command no longer named the bookmark. It is as before this ticket, which leaves alone what a row
      shows that cannot be ticked. Proposal: show the reason while the mode still sends the bookmark.
    location: >-
      app/lib/src/features/sync/push_sheet.dart, _Row (`refused`); push_sheet_model.dart, _toCustom
    severity: medium
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.126, item 1.
  - summary: >-
      The tooltips of Tracked and All say "Every bookmark … that has something to send", but both modes leave out a
      bookmark deleted here.
    evidence: |-
      Its row says "delete on origin, was at …" and stays unticked. The removed note was the only text that said why.
      The tooltips are as before this ticket. Proposal: end both sentences with ", except the ones you deleted here".
    location: >-
      app/lib/l10n/app_en.arb, pushSheetTrackedTooltip and pushSheetAllTooltip; design system PushDialog.jsx, `bulks`
    severity: low
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.126, item 2.
  - summary: >-
      The design system's readme says the Track fix-it is gone, but the app still shows it in two rare cases.
    evidence: |-
      `_fixFor` gives Track to a bookmark that jj refuses by hand because it is new on one remote while it tracks
      another, and to one whose namesake on the remote is conflicted. Read in the code; older than this ticket.
      Either the files describe the two cases or the app drops the chip.
    location: >-
      design system readme.md, "Help for Git switchers"; app/lib/src/features/sync/push_sheet.dart, _fixFor
    severity: low
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.126, item 3.
---

<intent-contract>

## Intent

**Traces:** R18 (Push sheet), BUG-01 to BUG-12 of the ticket

**Problem:** A deleted bookmark that the chosen mode leaves out explains itself with jj's warning, jj's hint, a sentence of ours, a chip and a "skipped" pill; the first tick on any row takes them away, and every row below moves up by about 80 px. With two remotes the line of a move ends in "…" at the window's first width. In the design system's Push window a click on a row's checkbox does nothing.

**Approach:** The row of a deleted ref shows its name and its line, like every other row that can be ticked. A line breaks instead of being cut, before "to", and keeps a change id and its commit id together. The design system's checkbox ticks its row, and its files show the same rows.

## Boundaries & Constraints

**Always:**

- The command, what is pushed, and which rows each mode ticks stay. The words of the lines and the 12 digits of a commit id stay.
- A row that cannot be ticked (refused, behind, diverged) shows what it shows today, and so do the "Allow" chips and the pills "not sent", "pushed", "moved on origin", "rejected", "not pushed".
- What nothing uses after the change goes: code, strings, design-system classes and sentences.
- Work under the rules of `_bmad-output/project-context.md`. Comments say why; no story, epic or ticket references in them. Change ids only through `ZsChangeId`.
- Every server, app or watcher started for a check is stopped again. Never run the normal app bundle (it overwrites Ralph's window frames): use the catalogue or pictures from a temporary widget test.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- jj's text of a refused push (it stands above the rows and goes at the user's next choice); a tooltip with the whole line; shorter commit ids; a change of the bridge or of Rust.
- The clickable prototype in `_bmad-output/implementation-artifacts/design/`.
- Publishing to claude.ai (design-artifacts A and B): Ralph's, after the loop. Design changes go to the repo's files only.
- The Config file page in a low window: that is Bug 14.125.
- Changes of `_bmad-output/project-context.md`, of `.claude/settings*.json` or of the ticket file.
- Editing files with sed, perl, python or heredocs through Bash, and inline scripts (`python -c`, `node -e`, …): use Read, Edit and Write. Background tasks for tests or checks: run them in the foreground with a raised timeout.
- Commits: the workflow's session commits.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

A and B are a change id and a commit id each. The window is 560 px wide and the app's fonts are loaded unless a row says otherwise.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, 02 | Deleted ref, one remote | A deleted bookmark and a deleted tag; each of the four modes | Name and "delete on origin, was at A"; no other text, chip or pill | No error expected |
| BUG-01, 02 | Deleted ref, two remotes | Deleted on both; deleted on one, unknown to the other | "delete, was at A" beside each remote that has it; the other remote as in any other row | No error expected |
| BUG-03 | First tick by hand | A deleted bookmark above four others; tick one of the others, then the deleted one | Every row keeps its top; the command names the ticked refs | No error expected |
| BUG-04 | VoiceOver | The deleted row, unticked and ticked | Name, line and tick are read | No error expected |
| BUG-05, 06, 07 | Long move, two remotes | Early rows, the dry run's rows, the result "moved on origin" | Both commit ids with 12 digits; "to" starts the second row, under "move" | No error expected |
| BUG-05, 07 | Early move with an open direction, two remotes | A moved tag, with and without the Skeleton | The same break before "to" | No error expected |
| BUG-05, 07 | Long remote names | Two remotes named as `ralph-bergmann`, or longer and without a hyphen; the result "moved on <remote>" | The whole line, name and result; each change id in one row with its commit id | No error expected |
| BUG-08 | Short enough | The same bookmark with one remote; two remotes in a wide window | One row | No error expected |
| BUG-09 | Click in the design system | A click on a row's checkbox, ticked and unticked | The tick and the command change once | No error expected |

</intent-contract>

## Code Map

App (under `app/`):

- `lib/src/features/sync/push_sheet.dart` -- `_Row` (813, comment 833 about the mode's skip), `_rowSubs` (890; skip lines 903–909), `_remoteLines` (927; pill 950), `_Refused` (957; `skip`), `_fixFor` (1021; deleted arm 1041), `_refusalHelp` (1694; exhaustive over `PushRefusalKind`), `_lineSpans` (1725), `_sentenceSpans`, `_moveSpans` (1762), `_directionWidth`, `_idText`, `_idSpans` (also used by `_SkippedCommits` and the refusals), `_RemoteLine` (1986: `maxLines: 1` with an ellipsis). `_EarlyRow` (775), `_remoteLines` and `_ResultRow` (1409) all draw with `_RemoteLine`.
- Beside the checkbox a row has 469 px at the window's smallest width, which is also its first one. A character of the line is 6.6 px, a whole move 64 characters, "origin" with its gap 50 px.
- `lib/src/features/sync/push_sheet_model.dart` -- class doc 34–36, `skippedOn` (458). `explicitRefusalOf`, `toggle`, `_toCustom`, `setMode` stay.
- Bridge fact, read in `crates/zanshin-jj/src/push.rs` (`classify`, `explicit_refusal`, `classify_skipping`): of the refusals a mode skips with, `NewRemote` is not shown, `Deleted` has no `explicitRefusal`, and every other one has it too and shows as "refused". So `skippedOn` serves deleted refs only.
- `lib/l10n/app_en.arb` -- `pushSheetSkipped` (3060), `pushSheetSkipTick` (3234), `pushHelpDeleted` (3269), `pushFixDeleted` (3293), `tipPushFixDeleted` (3376), each with its `@` entry; then `flutter gen-l10n` in `app/` (its output is committed).
- `test/features/sync/push_sheet_test.dart` -- `open()` (133), group "before the first dry runs answer" (949), refusal cases (2711; `'deleted'` 2757), "a conflicted remote fetches; a deleted bookmark offers --deleted" (2810), `…-skipped` ids (2113, 2952), group "a line says what the push does to the ref on its remote" (3968). `test/features/sync/push_sheet_model_test.dart` -- `skippedOn` at 36, 88, 89, 1686, 1717.
- `test/helpers/fake_remote_sync.dart` `pushRef(…)` (518), `push_answers.dart`, `fake_bookmark_list.dart`, `app_fonts.dart` `loadAppFonts` (the test font is 11 px per character, so every move line breaks there).
- `widgetbook/folders/sync.dart` -- the doc at 34 speaks of a skipped ref.

Design system (under `_bmad-output/implementation-artifacts/design_system/`):

- `components/push/PushDialog.jsx` -- `move` (191–200), `lines` (202), the row's `<Checkbox>` (260) inside a row `<div>` with its own `onClick` (259). `components/forms/Checkbox.jsx` stops the event and calls `onChange` itself; its `{...rest}` comes after its `onClick`, so the passed `onClick` replaces it.
- `components/push/push.css` -- `.zs-push-dest` (43), `.zs-push-remote` (44), `.zs-push-sub.is-skip` (52–54, unused), `.zs-push-move` (57, ellipsis), `.zs-push-kind`.
- `components/push/PushDialog.prompt.md` 37, 40, 44; `PushDialog.d.ts`; `readme.md` (dated entries end at 169, older entries are history; rules from 366); both Push cards ("Two remotes" cells; their viewport heights stand in `_ds_manifest.json` too); `_ds_bundle.js` (block and `sourceHashes`).
- `.claude/skills/design-artifacts/render_check.js` -- steps "Push" (108), "Push, what it does to each ref" (125), "Push, before the dry runs answer" (145, with `keeps` for a window that keeps its choices); `SKILL.md` section E names the number of checks (333).

## Tasks & Acceptance

**Execution** (test first, each behaviour; run it red, keep the assertion line for "Witnesses"):

- [x] `app/test/features/sync/push_sheet_test.dart` -- widget tests for the matrix rows of a deleted ref (BUG-01 to 04); `push_sheet_model_test.dart` and the tests that expect the old texts follow -- only where the ticket changed the expectation.
- [x] `app/lib/src/features/sync/push_sheet.dart`, `push_sheet_model.dart`, `app/lib/l10n/app_en.arb` (+ generated files) -- remove the mode's skip from the rows, see Design Notes.
- [x] `app/test/features/sync/push_sheet_test.dart` -- widget tests with `loadAppFonts` for the matrix rows of a long line (BUG-05 to 08).
- [x] `app/lib/src/features/sync/push_sheet.dart` -- the break, see Design Notes.
- [x] `app/widgetbook/folders/sync.dart` -- the doc, and a deleted bookmark in the demo plan if none shows.
- [x] `.claude/skills/design-artifacts/render_check.js` -- BUG-09 by a real click on the checkbox, and the break; red first.
- [x] The design system files above -- see Design Notes; then bundle block, `sourceHashes`, manifest and render checks as in `SKILL.md` C and E, with the new number of checks.

**Acceptance Criteria:**

- BUG-01, BUG-02: WHILE a deleted bookmark or tag can be ticked, its row shall show its name and its line for each chosen remote, and no warning, explanation, chip or "skipped" pill.
- BUG-03: WHEN the user ticks or unticks a row, every row shall keep its place, with a deleted bookmark above it too.
- BUG-04: VoiceOver shall read that row's name, its line and whether it is ticked.
- BUG-05, BUG-06, BUG-07: WHEN a line does not fit in one row, the line shall show its whole text on further rows; a move shall break before "to", and a change id shall stand in the same row as its commit id.
- BUG-08: WHILE a line fits in one row, the line shall stay in one row.
- BUG-09: WHEN the user clicks a row's checkbox in the design system's Push window, that row's tick and the command shall change.
- BUG-10: The design system's files shall show and describe the rows as the app has them.
- BUG-11: WHEN the test suite runs, the new tests shall fail without the fix and pass with it.
- BUG-12: IF a reproduction passes on the current code, THEN its proof shall stand in `## Auto Run Result`.

## Implementation Notes

- **BUG-12, for `## Auto Run Result`:** in the modes *As jj git push* and *Deleted* the reproduction of the first item passes on the old code. jj's bare push never names a deleted ref, so the dry run has no refusal for it, and the row had only its name and line already. The fault shows in *Tracked* and *All*, where jj skips the ref with a warning. Proof: the new real-worker test plans a deleted `topic` in each mode (bare: no ref; tracked and all: skip, `deleted`; deleted: push, no refusal). Against the old code it passed for bare and failed for tracked. The widget tests for *As jj git push* and *Deleted* passed there too.
- **Deleted ref.** `skippedOn`, the skip lines, the pill "skipped", `_Refused.skip`, the `deleted` fix-it and five strings are gone. `_refusalHelp` returns null for `PushRefusalKind.deleted`.
- **The break.** A move has no-break spaces everywhere but before "to"; a sentence only between a change id and its commit id. `_RemoteLine` measures the remote, the pill and the line's widest part, and the private `_Beside` places them: the pill goes below and the remote above the line only where they leave that part too little room.
- **Remote above its line.** The line then has the whole row, so a move of two ids fits in one row there.
- **Stand-ins corrected to jj's rule in `push_sheet_test.dart`:** `opening()` names `zeta` only for origin, because upstream already has it. In the test of "not sent", `docs` and `v1` are new on the other remote instead of moved forward. The catalogue's demo plan skips a deleted bookmark only in *Tracked* and *All*, and the bare push does not name it.
- **Existing expectations that changed, and why:** the texts of "skipped" and of *Push with --deleted* are gone (BUG-02), and the comparisons of a line's text read a no-break space as a space (BUG-07).
- **Design system.** The checkbox's passed `onClick` is gone, and `.zs-push-part` holds together what must stay in one row. The pill now may wrap, so that a very long remote name does not leave the row. *Bulk* in both cards shows a deleted bookmark that *Tracked* leaves out. The cards are 3872 px high, so their viewport is 1800x3900 (was 1800x3850). `render_check.js` has two new steps with 24 checks: 357 instead of 333. `PushDialog.d.ts` needed no change.
- **After the review: the "/" of a divergent change.** No-break spaces were not enough. The text engine also breaks between the "/" and the number of `/n`, and drew "… to llllllll/" and "0 bbbbbbbbbbbb". A joiner without width, U+FEFF, now follows the "/" in the window's lines, and only there: `ZsChangeId` also writes commands and copies. U+2060 does the same, but JetBrains Mono lacks it, so another font would come in.
- **After the review, the session applied the patches itself:** a message to the implementing subagent would have resumed it in the background, which this run does not allow.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

- verdicts: 27 findings — high 0, medium 6, low 17, false 3, maybe-false 1
- findings:
  - Blind hunter:
    - `[low]` `[defer]` The tooltips of Tracked and All do not say that they leave out deleted refs — true, and the texts are as before this change. New words are Ralph's to choose.
    - `[low]` `[reject]` An open direction is measured as "forward", one letter shorter than the other two, so a row can grow when the dry runs answer — true for a remote with a name of five letters at 560 px, or in a band of 7 px elsewhere, and only for a moved tag or an untracked bookmark that does not go forward. Breaking early for the longer word would break lines that fit (BUG-08).
    - `[low]` `[patch]` The doc of `_EarlyRow` says that no row changes its height — it now names that exception.
    - `[low]` `[reject]` `_Beside` measures every line, also where it cannot matter — measured with 300 moved bookmarks in a debug test: about 16 ms more of 120 ms with two remotes, about 9 ms with one. Not worth a branch.
    - `[low]` `[patch]` In the design system one remote name wider than the row still leaves it, inside "new on …" — `.zs-push-move` now has `overflow-wrap: anywhere`, with a render check seen failing first.
    - `[low]` `[reject]` In the design system "not sent" stands beside a whole move and goes at the first tick, so a row can change there — true only above 560 px, and the pill beside a line is older than this change. The app has no such pill.
    - `[low]` `[reject]` `Checkbox.jsx` still lets a passed `onClick` replace its own — no caller passes one any more, and another order would only drop the caller's handler silently instead.
    - `[low]` `[patch]` The real-worker test plans only a bookmark, and no push by name — it now also has a tag, ticks both by hand and plans `--bookmark topic --tag v0` with jj.
    - `[low]` `[patch]` "Moves no row" is tested with one remote only — with two remotes now too.
    - `[medium]` `[patch]` The break is tested at two widths and only with "forward" and ids without `/n` — the gap hid the defect below. New test at five widths, sideways, with `/n`.
    - `[low]` `[reject]` A sentence can leave "at" alone at the end of a row — only with a remote name of about 40 characters. The text is whole and the ids are together, as the ticket asks.
    - `[low]` `[reject]` No card and no catalogue state shows the layout for a long remote name — it is described in `PushDialog.prompt.md` and covered by tests and render checks; a rare case needs no cell of its own.
  - Edge case hunter:
    - `[low]` `[reject]` An open direction resolves to a longer word — the same as above.
    - `[low]` `[patch]` One remote name wider than the row, in the design system — the same as above.
    - `[medium]` `[defer]` A bookmark that tracks origin and is new on upstream shows its refusal at the first tick, the rows below move, and it leaves the command — reproduced. Older than this change, and the ticket says that what such a row shows must not change.
    - `[medium]` `[patch]` A line can break between the "/" and the number of a divergent id — confirmed: "… to llllllll/" and "0 bbbbbbbbbbbb" at 560 px. A joiner now follows the "/".
  - Verification gap:
    - `[medium]` `[patch]` No test breaks a move whose ids carry `/n` — the new test does, and failed before the joiner.
    - `[medium]` `[patch]` The defect behind it — the same as above.
    - `[low]` `[patch]` The comment above the refusal cases says one row per kind, but the deleted one is gone — corrected.
  - Intent alignment:
    - `[medium]` `[defer]` BUG-03 read for every row is not met by a ref that cannot be named by hand — the deferred entry above.
    - `[false]` `[reject]` The first reproduction does not match the mode the window opens in, so two of the four variants cannot fail without the fix — no fault of the code; BUG-12 asks for exactly this proof, see `## Auto Run Result`.
    - `[maybe-false]` `[reject]` VoiceOver is tested with the no-break spaces replaced — only listening on a Mac would tell whether they sound different. If so, it would be a pause, so low.
    - `[low]` `[patch]` The whole text is tested at two widths — five now.
    - `[false]` `[reject]` BUG-09 is checked on the component, not on the card, where some cells keep no choice — a real click in the card's "Hand-picked" cell was tried and ticks. The other cells are still pictures by design and ignore a click beside the checkbox too.
    - `[low]` `[defer]` The design files call the Track fix-it gone, and the app still has it — true and older. The "not sent" half of the finding is rejected above.
    - `[low]` `[reject]` A dry run's line longer than its early line can add a row — the same as the open direction above.
    - `[false]` `[reject]` Changes beyond the criteria: a deleted bookmark in the catalogue and the no-break space in the signing note — the plan asks for the first, and the second draws the same text.

## Design Notes

**Deleted ref.** `skippedOn`, the skip lines in `_rowSubs`, the "skipped" pill, `_Refused.skip` and the `deleted` fix-it go, with their five strings. `PushRefusalKind.deleted` still exists in the bridge's enum, so the exhaustive switches keep an arm for it: no help and no fix-it. If jj ever refused a deleted ref named by hand, its own words would still show.

**The break.** No measuring of the line: no-break spaces hold together what must stay in one row, and the text wraps by itself at the only spaces left.

```
move·forward·from·A·A'  to·B·B'        ·  = U+00A0, also between a change id and its commit id everywhere in the line
new on origin, at A·A'                 a sentence breaks at any space but the one in A·A'
```

The place of an open direction is glued the same way. `maxLines` and the ellipsis go. JetBrains Mono has the character at the same width; one named constant with a comment says why it is there. VoiceOver reads it as a space. Tests that compare a line's text compare it with that character or with it replaced, in one helper.

**Beside the line.** The remote and the pill stay on the first row of the line (`CrossAxisAlignment.start`; all three have the same line height), the second row starts under "move". Only a long remote name can take the room that the line's widest unbreakable part needs. Then, as with CSS `flex-wrap`: the pill takes a row of its own below, at the right; if the remote alone takes too much, it takes one above. A `LayoutBuilder` in `_RemoteLine` decides it from the widths of the remote, the pill and that widest part. No other layout change, and nothing changes while everything fits.

**Design system.** The checkbox row: the passed `onClick` goes; `Checkbox` stops the event itself, so the row's `onClick` does not tick a second time. Check a mouse click and Space. CSS: `.zs-push-dest` wraps, `.zs-push-move` is `flex: 1` with `min-width: min-content` and normal white space, and the JSX puts the parts that stay together into no-wrap spans, so that `textContent` stays as it is. The classes and the sentences about *skipped* and *Push with --deleted* go. A deleted bookmark stands in the cards with its line only.

Repeated code: none is added; `_RemoteLine` stays the one widget of a line.

## Verification

**Commands:**

- `cargo make test-app test/features/sync` -- expected: all pass; likewise `test/conformance/remote_sync_conformance_test.dart`, `test/widgetbook`, `test/app`, `test/l10n`, `test/change_id_guard_test.dart`
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: nothing changed
- `flutter test` in `packages/zanshin_ui` -- expected: all pass (the bundle's hashes)
- `bundle_check.js` and `render_check.js` as in `.claude/skills/design-artifacts/SKILL.md` E -- expected: `differing 0, stale hashes 0`; `0 failed`

**Manual checks:**

- Pictures of the Push window at 560 px from a temporary widget test, Night and Paper: one and two remotes, a deleted bookmark, a long move, the result "moved on origin", a long remote name. No line ends in "…", and the rows match the design system's cards. Delete the test and the pictures afterwards.

**Checks run after the review's patches (2026-12-17), on the finished tree:**

| Check | Outcome |
|---|---|
| `cargo make test-app` with `test/features/sync`, `test/conformance/remote_sync_conformance_test.dart`, `test/widgetbook`, `test/app`, `test/l10n`, `test/change_id_guard_test.dart` | 1613 passed |
| `cargo make test-app` with `test/architecture`, `test/process_spawn_guard_test.dart`, `test/test_worker_guard_test.dart` | 16 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 453 files, 0 changed |
| `flutter test` in `packages/zanshin_ui` | 685 passed |
| `bundle_check.js` in the Browser pane | `blocks 78, differing 0, stale hashes 0` |
| `render_check.js` in headless Chromium | `render checks: 358 passed, 0 failed` |
| Pictures of the app's Push window at 560 px, Night: two remotes, then a long remote name; two divergent changes, a deleted bookmark, *All* and the results | 4 taken, 3 looked at: every line whole, each id with its commit id. The test and the pictures are deleted |

**Checks run before the review (2026-12-17), on that tree unless noted:**

| Check | Outcome |
|---|---|
| `cargo make test-app test/features/sync`, before any change | 631 passed |
| `cargo make test-app` with `test/features/sync`, `test/widgetbook`, `test/conformance/remote_sync_conformance_test.dart`, `test/app`, `test/l10n`, `test/change_id_guard_test.dart` | 1612 passed |
| `cargo make test-app` with `test/architecture`, `test/process_spawn_guard_test.dart`, `test/test_worker_guard_test.dart` | 16 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 453 files, 0 changed |
| `flutter test` in `packages/zanshin_ui` | 685 passed |
| `bundle_check.js` | `blocks 78, differing 0, stale hashes 0` |
| `render_check.js` in headless Chromium | `render checks: 357 passed, 0 failed` |
| Design card in the Browser pane, a deleted bookmark's checkbox | a mouse click unticks it and takes it out of the command, Space ticks it and puts it back |
| Both Push cards in headless Chromium | looked at: Night whole, Paper from "Tracking, no Track step" to "Done" |
| Pictures of the app's Push window at 560 px: Night and Paper; one remote, two remotes, a long remote name; early, *Tracked*, "moved on …" | 18 taken, 6 looked at: no line ends in "…", the rows match the cards. The test and the pictures are deleted |

No full gate, by the gate rule. The preview server is stopped.

**Witnesses** (test → failure seen without the change):

- `push_sheet_test.dart`, group "a bookmark or a tag deleted here":
  - "tracked:" and "all: its row has its name and what the push does on each remote that has it, nothing else": expected `['away', 'delete on origin, was at kkkkkkkk aaaaaaaaaaaa']`, actual also `'Refusing to push deleted bookmark away — tick it to push it anyway…'`, `'You deleted away here. …'`, `'Push with --deleted'`, `'skipped'`
  - "tracked:" and "all: ticking or unticking another row, then this one, moves no row; …": expected the tops `[159.0, 303.0, 354.0, 405.0, 456.0, 507.0, 651.0]`, actual `[159.0, 210.0, 261.0, 312.0, 363.0, 414.0, 465.0]`
  - "VoiceOver reads its name and its line, and whether it is ticked": the label also held the warning, the help, the chip and "skipped"
- `push_sheet_real_worker_test.dart`, "a bookmark deleted here: in every mode, …": in *Tracked*, at location [1] is `'Refusing to push deleted bookmark topic — tick it to push it anyway…'`
- `push_sheet_test.dart`, group "a line that does not fit in one row":
  - "a move breaks before "to", …": actual `['move forward from kkkkkkkk aaaaaaaaaaaa to llllllll bbbbbbbbbb']` instead of `['move forward from kkkkkkkk aaaaaaaaaaaa', 'to llllllll bbbbbbbbbbbb']`
  - "with a remote named "ralph-bergmann" …": cut after `to llllllll bb`; "ralphbergmannsecondmirror": cut after `to`; the third name: cut after `from kkkkkkk` (with a longer name at that time)
  - "a remote name wider than the row breaks too, …": RenderFlex overflowed by 254, 307 and 895 pixels
  - "a sentence breaks between its words, and a change id stays with its commit id": `['delete on ralphbergmann…ofmine, was at kkkkkkkk']` instead of two rows
- The same group, tests that pass on the old code, each seen failing with a deliberate fault:
  - "with one remote it fits and stays in one row", "with two remotes in a wide window it fits and stays in one row" (BUG-08), with a line break always put before "to": two rows
  - "with a remote named "ralphbergmannmirrorofallmyproject" …", with the open direction's width not counted: `['move …', 'from kkkkkkkk aaaaaaaaaaaa', 'to llllllll bbbbbbbbbbbb']`
- `render_check.js` against the old design files: 21 of the 24 new checks failed.
  - "Push: a click on a checkbox ticks its row once": got `["false","jj git push",0]`, want `["true","jj git push --bookmark main --bookmark old",1]`
  - "Push: the dry run's line breaks before its to": got `["move forward from xyzrmwpo 3b4c5d6e7f80 to plkmnvxo 3c4d5e6f7081"]` outside its row, want two rows inside it; likewise the early line, the open direction, its Skeleton and the line after the push
  - "Push: with the remote ralph-bergmann no text is cut" and the two longer names, "Push: a remote name wider than the row breaks too", "Push: a sentence breaks between its words, not between the two ids": the same, one row that leaves its place
  - The other three passed before too: the deleted row's text, and the two lines that fit in one row (BUG-08)
- Added by the review:
  - `push_sheet_test.dart`, "the longest move, sideways between two divergent changes, breaks nowhere but before "to", …", without the joiner: expected `['move sideways from kkkkkkkk/1 aaaaaaaaaaaa', 'to llllllll/0 bbbbbbbbbbbb']`, actual `['move sideways from kkkkkkkk/1 aaaaaaaaaaaa to llllllll/', '0 bbbbbbbbbbbb']`
  - `push_sheet_real_worker_test.dart`, the test above, now "a bookmark and a tag deleted here: …", against the old app code: in *Tracked*, `'Refusing to push deleted bookmark topic — tick it to push it anyway…'`
  - `push_sheet_test.dart`, "… moves no row; …", against the old app code: fails in *Tracked* and *All* at the first tick with one remote, so its new part with two remotes did not run there
  - `render_check.js`, "Push: so does one inside a sentence", against the CSS without `overflow-wrap`: the whole text, but outside its row (`false`, want `true`); the 357 others passed

## Auto Run Result

Status: built

**Summary.** The row of a deleted bookmark or tag in the Push window has only its name and its line, so the first tick moves no row. A line that does not fit breaks instead of ending in "…": a move before its "to", and a change id stays with its commit id, also for a divergent change. In the design system's Push window a click on a row's checkbox ticks the row, and the files show and describe the rows as the app has them.

**Files changed**

- `app/lib/src/features/sync/push_sheet.dart` -- the mode's skip is gone from the rows; the line breaks, and `_Beside` places a long remote name and the pill.
- `app/lib/src/features/sync/push_sheet_model.dart` -- `skippedOn` is gone, the class doc follows.
- `app/lib/l10n/app_en.arb` and the generated files -- five strings less.
- `app/widgetbook/folders/sync.dart` -- the demo plan has a deleted bookmark.
- `app/test/features/sync/push_sheet_test.dart`, `push_sheet_model_test.dart`, `push_sheet_real_worker_test.dart` -- the new tests, and the old ones that expected the removed texts.
- Design system: `PushDialog.jsx`, `PushDialog.prompt.md`, `push.css`, both Push cards, `readme.md`, `_ds_bundle.js`, `_ds_manifest.json`. Not published to claude.ai.
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md` -- 25 more checks, 358 now.

**BUG-12, a reproduction that passes on the old code.** The first one, in the modes *As jj git push* and *Deleted*. The window opens in the first of them. There jj's dry run names no deleted ref, and `--deleted` sends it without a refusal, so the row had only its name and its line already. The fault showed in *Tracked* and *All*, where jj skips the ref with a warning. Proof: `push_sheet_real_worker_test.dart`, "a bookmark and a tag deleted here: …", holds jj's plan of every mode; on the old code it passed for the bare push and failed for `--tracked`. The other two reproductions failed on the old code.

**Review findings.** 27 from four reviewers; the reason for each stands in `## Review Triage Log`.

- Patched, six entries: one medium (a line broke inside a divergent id), five low (a doc comment, the CSS for one very wide remote name, the real-worker test with a tag and with ticks by hand, the row test with two remotes, a test comment).
- Deferred, three entries: one medium, two low; see `deferred:`.
- Rejected, as low or not a fault: the open direction one letter short; the cost of measuring; the design system's "not sent" beside a move; the order of `Checkbox`'s attributes; "at" at the end of a row; no card cell for a long remote name; the reproduction's mode; the normalised VoiceOver text; the check on the component instead of the card; the changes beyond the criteria.

**Follow-up review:** not recommended. One medium entry and no high one was patched.

**Verification.** Targeted checks only, by the gate rule; all pass, see "Checks run after the review's patches". Every changed behaviour has a test seen failing, see "Witnesses".

**Residual risks**

- Nobody listened to VoiceOver. The tests compare the spoken label with the no-break spaces read as spaces.
- The app itself was not run; the window was looked at in pictures from a widget test.
- A row can still grow by one line when the dry run answers: a moved tag or an untracked bookmark that goes backward or sideways, where the line had room for "forward" only.
