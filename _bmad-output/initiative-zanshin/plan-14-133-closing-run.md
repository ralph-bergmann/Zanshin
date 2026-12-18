---
title: "Story 14.133 closing run: the backwards warning names a remote only where it is true, a dead text goes, two refusals use the glossary's words"
type: bugfix
ticket: ''
created: '2026-12-18'
status: built
baseline_revision: 'f3f78dfd3c0be2e113d77609aa929561173c3314'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/DragGhost.prompt.md
warnings: [multiple-goals] # three small items of one story, each too small for a run of its own
deferred:
  - summary: >-
      Three more refusals of zanshin-jj that the app shows word for word use words the glossary rules out: "sections",
      "selection", "select again" and "revision".
    evidence: |-
      All three are the reason of `MutateError::StaleSelection`, which the composer and the refusal toast show as it is.
      glossary.md, Diff and search: "part" (Not: section), "pick" (Not: select); Changes and commits: "change" (Not:
      revision). The closing run of Story 14.133 was limited to the two refusals its prompt named. Proposed texts:
      - select_tree.rs:408, now "{path} has no changes, so it has no sections":
        "{path} has no changes any more, so it has no parts to pick"
      - STALE_LEFT, now "The selection was made against another base tree: the revision's parents (or `from`) changed
        since": "The change's parents have changed since you picked"
      - STALE_RIGHT, now "The target's tree changed since the selection was made: re-read it and select again":
        "The change was edited after you picked"
      The test in crates/zanshin-jj/tests/it/diffedit.rs:260 checks the whole text of STALE_RIGHT and must follow.
    location: >-
      crates/zanshin-jj/src/select_tree.rs:213 and :408, crates/zanshin-jj/src/diffedit.rs:37
    severity: low
  - summary: >-
      The design rule "Warnings are one word" does not fit the warnings under the drag ghost, which are sentences.
    evidence: |-
      design_system/readme.md, CONTENT FUNDAMENTALS, Hints, says: "Warnings are one word in the warn colour
      (*backwards*)." The ghost of a bookmark shows one or two sentences in that colour (`dragBackwardsWarning`,
      `dragBackwardsWarningRemote`). New text for that sentence: "A warning in a row or on a pill is one word in the
      warn colour (*backwards*). Under the drag ghost's command it is a sentence (*The bookmark leaves commits
      behind.*)."
    location: >-
      _bmad-output/implementation-artifacts/design_system/readme.md:213
    severity: low
  - summary: >-
      The DragGhost card does not know the ghost's warning, and its VoiceOver line is wrong for a bookmark.
    evidence: |-
      No file of the component (`DragGhost.prompt.md`, `.d.ts`, `.jsx`) mentions a warning, while `ZsDragGhost` has one.
      The card says that the ghost is hidden from VoiceOver because the drop menu is announced, but a bookmark drag
      opens no menu: the warning is announced instead. New texts for `DragGhost.prompt.md`:
      - at the end of the line "Under it, the command a plain drop would run …": "A bookmark over a target that is no
        fast-forward gets a line in `--warn` under the command: *The bookmark leaves commits behind.* When a change left
        behind is also on a remote bookmark that it tracks, *A push takes them off the remote’s bookmark too.* follows."
      - in the line "Keyboard · VoiceOver · Reduce motion", for "hidden (the drop menu is announced)": "hidden (the drop
        menu is announced; a bookmark opens none, so its warning is announced each time it arrives on such a target)"
      `DragGhost.d.ts` and `DragGhost.jsx` need a `warning` prop for it.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/overlays/DragGhost.prompt.md:12 and :15
    severity: low
---

<intent-contract>

## Intent

**Problem:** Three items that Story 14.133 deferred.

1. While a bookmark is dragged to a place behind or beside its own, the ghost and VoiceOver say "The bookmark leaves commits behind. A push takes them off the remote’s bookmark too." They say it also for a bookmark that is on no remote, where the second sentence is untrue.
2. The composer keeps the text "nothing yet" (`inspectorComposerNothingYet`) and a branch for it, which nothing can show.
3. Two refusals of `zanshin-jj` say "hunk" and "selected". The composer and the refusal toast show them word for word. The glossary says "part" and "pick".

**Approach:**

1. The second sentence shows only when it is true: the bookmark is on a remote that it tracks, and at least one of the commits left behind is on that remote's bookmark. A push moves no other remote bookmark. Every other such drag shows the first sentence alone.
2. Remove the branch and the key. The row always shows the count of files.
3. Say "The picked part -a,b +c,d is no longer in <path>" and "<path> can only be picked whole".

Nothing else changes. The wording of the two sentences stays as Story 14.133 set it.

</intent-contract>

## Implementation Notes

Oneshot: about 60 lines of code in three small, independent changes, all of them read and located already, plus their tests.

All three items are real, read in the code at `f3f78dfd`:

- Item 1: `GraphDropRow.backwards` comes from `ActionOutcome.movesBackwards` alone, and both places that show the warning read only that flag.
- Item 2: `InspectorViewModel.composing` needs listed files on `@`, where no pick means every file, and a pick elsewhere. A reload drops the picks of files that are gone. While the composer fades out, `_ComposerState` keeps showing its last body.
- Item 3: `MutateError::StaleSelection` crosses the FFI with its bare reason as `context`.

Item 1, how the app learns it: `GraphDrops` gets a second question, which the drag asks only after the preview says that the move goes backwards. `RepoGraphDrops` answers it with two revsets, read through `findChanges` at the newest operation: `<target>..bookmarks(<name>)`, what the move leaves behind, and `<target>..tracked_remote_bookmarks(<name>)`, what a push takes off the remote. The answer is yes when both lists share a change ID. `tracked_remote_bookmarks()` leaves out `git`, jj's mirror of the local Git repository. No change of the FFI.

The lists are compared by change, not by commit. A change that was rewritten after the push has an older commit on the remote, and the push takes the change off there all the same. The first version counted `(<target>..bookmarks(<name>)) & ::tracked_remote_bookmarks(<name>)`, which compares commits and missed that case. The review found it.

"On a remote" alone would not be enough for a true sentence. With `main` two commits ahead of `main@origin`, a move back by one commit takes nothing off the remote.

Decisions while implementing:

- The second question runs in the same `try` as the preview. When it fails, the target counts as not yet asked, as after a failed preview, and the drop stays off. A ghost with a guessed warning would be the worse outcome.
- `GraphDropRow.warning` picks the sentence, and both the ghost and the announcement read it from there, so they cannot differ.
- `_fetch` in `graph_drag.dart` became too long for the linter. The two questions moved into `_ask`.
- The catalogue's drag ghosts show both warnings, one below the other, with the app's own texts. `_MoveDrops` there and the stand-ins in two tests got the new method, because only a drag asks.

Files touched:

- `crates/zanshin-jj/src/select_tree.rs`, `crates/zanshin-jj/tests/it/select_tree.rs`: item 3
- `app/lib/src/features/graph/graph_inspector.dart`: item 2
- `app/lib/src/features/graph/graph_actions.dart`, `graph_drag.dart`, `graph_view.dart`, `graph_canvas.dart`: item 1
- `app/lib/l10n/app_en.arb` and the two generated files: items 1 and 2
- `app/widgetbook/folders/materials.dart`, `graph.dart`: the ghosts of item 1
- `app/test/features/graph/graph_drag_test.dart`, `graph_actions_test.dart`, `graph_card_menu_test.dart`, `graph_move_sheet_test.dart`: item 1

Surprise: none of the composer's use cases stands open in the catalogue. It shows in `graph/inspector/wide` after a click on a file's checkbox.

## Plan Change Log

## Review Triage Log

### 2026-12-18 — Review pass

- verdicts: 38 findings — high 0, medium 1, low 30, false 7, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) `pushLeavesBehind` ignores the count's own error — `RevsetCount.error` was not read and `n` is 0 then, so a failed question answered "no". `findChanges` throws instead; the real-repository test asks for a target that does not resolve.
  - `[medium]` `[patch]` (blind-hunter) The revset misses changes rewritten since the last push — reproduced: after `b` was reworded, a move back to `a` answered false although origin has `b`. The two lists are now compared by change ID. The finding's own revset alone would warn too much: with only unpushed changes left behind on top of a rewritten one, it says yes.
  - `[low]` `[patch]` (blind-hunter) The real-repository test lacks a rewritten commit, an expression error and two remotes — the first two were added. Two remotes are left out, see the row on push remotes below.
  - `[low]` `[patch]` (blind-hunter) A failed second question blocks a valid drop, and no test covers it — the behaviour stays, as the plan decided; a test with a `pushLeavesBehind` that throws was added.
  - `[low]` `[reject]` (blind-hunter) The second question delays the target, and the window is untested — it adds a few milliseconds in the test's log, and only to a backwards bookmark move. `_fetch` awaits both questions as one, so its guards and their tests cover the window. Publishing the row first would add a second state to the preview.
  - `[low]` `[reject]` (blind-hunter) The two questions can answer for different operations — only when a `jj` command runs within these milliseconds. The op-heads event then changes `operationId()`, which empties the cache and asks again. A fix needs the operation in the answer of `dropActions`.
  - `[low]` `[defer]` (blind-hunter) More refusals with the same code still use the old words — true of `select_tree.rs:408`, `STALE_LEFT` and `STALE_RIGHT`. Older than this change, and the prompt limits this run to the two named ones.
  - `[false]` `[reject]` (blind-hunter) "is no longer in" is untrue for a path that never had parts — the app sends only keys of parts that it showed in that file, so the part was there before. Only the test makes up a key for `mode.sh`. The prompt gives this sentence.
  - `[low]` `[patch]` (blind-hunter) A rewritten comment line keeps a story reference — removed at `graphDropRows`, and at `GraphDrag`, whose comment changed as well.
  - `[low]` `[patch]` (blind-hunter) The exact-name pattern is built by hand although a helper exists — `exactNamePattern` is used now. It writes a name without glob characters as a revset symbol, so it fits here.
  - `[low]` `[patch]` (blind-hunter) The description of `@dragBackwardsWarning` is out of date — it now says when the short text applies.
  - `[low]` `[defer]` (blind-hunter) The design system does not know the ghost's warning — true, and older than this change: no file of `DragGhost` mentions a warning.
  - `[low]` `[patch]` (blind-hunter) The catalogue copies both warnings as literals — the ghosts read both texts from the app now.
  - `[low]` `[reject]` (edge-case-hunter) `pushLeavesBehind` throws after `dropActions` answered: the preview is empty and an allowed move is cancelled — real, but rare: the graph itself loads with the same `log` settings. The proposed `false` would show the short warning where a push may take changes off the remote, which is the worse fault.
  - `[low]` `[patch]` (edge-case-hunter) `RevsetCount.error` is set and reads as "not on a remote" — as the first row.
  - `[low]` `[reject]` (edge-case-hunter) A release while `pushLeavesBehind` is pending does nothing — the same holds while `dropActions` is pending; see the row on the delay.
  - `[low]` `[reject]` (edge-case-hunter) No check between the two questions whether the target changed — costs a few needless milliseconds of reading, and the fix is one more guard.
  - `[low]` `[reject]` (edge-case-hunter) Claim "shows only when it is true": a bookmark may be tracked only on a remote that a default push does not reach — the sentence says "a push", and a push to that remote does take the changes off. The intent counts every remote that the bookmark tracks. A fix would have to work out the push remotes of each bookmark.
  - `[low]` `[reject]` (edge-case-hunter) Claim "Nothing else changes": the move now depends on the second question — true for a question that fails or is slow; see the two rows above.
  - `[low]` `[patch]` (verification-gap) No test covers a failed push question — added in the `GraphDrag` group: no highlighted target, no warning, and the release runs nothing.
  - `[low]` `[patch]` (verification-gap) `RepoGraphDrops.pushLeavesBehind` reads a failed count as "no" — as the first row.
  - `[low]` `[defer]` (verification-gap) Other refusals in `crates/zanshin-jj` still use words the glossary rules out — as the row on the refusals above.
  - `[false]` `[reject]` (intent-alignment) An untracked remote bookmark, or one whose remote never had the commits, gets only the first sentence — no fault: the second sentence would be untrue there, and that is what the item complains about.
  - `[false]` `[reject]` (intent-alignment) The surface grew by a method, a second read and four stand-ins — true, but it harms nobody: the app knew nothing about the remote at that place, so it has to ask.
  - `[low]` `[patch]` (intent-alignment) The drop depends on the read for the warning, and its failures have no test — both failures are tested now, and neither answers "no".
  - `[low]` `[reject]` (intent-alignment) The operation may differ from the one the graph shows — as the row on different operations.
  - `[low]` `[reject]` (intent-alignment) No test drags a bookmark in a real repository and reads the warning — the two halves meet at one method that returns a `bool`, and each half is tested up to it.
  - `[false]` `[reject]` (intent-alignment) Item 2 has no test, and the row would say "0 files" — the report itself shows that no state reaches the row without a file.
  - `[false]` `[reject]` (intent-alignment) The tests of item 3 check the crate, not the app — the app shows the reason as it gets it, and that code did not change.
  - `[low]` `[defer]` (intent-alignment) Three more texts of the same error stay as they were — as the row on the refusals above.
  - `[false]` `[reject]` (intent-alignment) "Is no longer in" implies that the part was there — it was; see the row above.
  - `[false]` `[reject]` (intent-alignment) `## Auto Run Result` is missing — it is written after the review.
  - `[low]` `[patch]` (project-rules) A failed second question has no test, and one kind of failure is read as "no"; the comment of `GraphDrag` still names one query — all three done: both tests, `findChanges`, and the comment.
  - `[low]` `[patch]` (project-rules) A rewritten comment keeps its story number — done as proposed: "in the order of [GraphDropKind]".
  - `[low]` `[defer]` (design-and-wording) A third refusal in the same function says "sections" — as the row on the refusals above.
  - `[low]` `[defer]` (design-and-wording) The two refusals for a changed tree say "selection", "select again" and "revision" — as the row on the refusals above.
  - `[low]` `[defer]` (design-and-wording) The rule "Warnings are one word" does not fit the warnings under the drag ghost — older than this change; a correction of a standing document that no item names.
  - `[low]` `[defer]` (design-and-wording) The DragGhost card does not know the warning, and its VoiceOver line is wrong for a bookmark — older than this change; `ZsDragGhost` itself was not changed.

## Verification

**Commands:**

- `cargo test -p zanshin-jj --test it select_tree::` -- expected: green, with the new words
- `cargo test -p zanshin-jj` and the tests of `zanshin-ffi` that reach `select_tree` -- expected: green
- `cargo clippy -p zanshin-jj --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- In `app`: `flutter gen-l10n`, `dart format --set-exit-if-changed`, `cargo make --allow-private test-dart-analyze` -- expected: clean
- `cargo make test-app <path>` for `test/features/graph/graph_drag_test.dart`, `graph_actions_test.dart`, `graph_card_menu_test.dart`, `graph_move_sheet_test.dart`, `graph_inspector_test.dart`, `test/l10n` and `test/widgetbook` -- expected: green

**Manual checks:**

- The catalogue's use case with the drag ghosts (`materials/drag-ghost/kinds`), in light and in dark: a bookmark's ghost with the short warning and with the long one.
- The composer in the catalogue (`graph/inspector/wide`, knob "checkboxes shown" on, then a click on a file's checkbox): the picked row with its count of files.

**Results (2026-12-18), after the review fixes unless noted:**

- `cargo test -p zanshin-jj`: 482 and 1724 passed, 1 ignored, before the review, which changed no Rust code; `--test it select_tree::` again after it: 28 passed
- `cargo test -p zanshin-ffi --test it`, `select_tree`: 7 passed; `squash_split`: 10 passed, before the review
- `cargo clippy -p zanshin-jj --all-targets -- -D warnings`, `cargo fmt --all --check`: clean
- `flutter gen-l10n`, `dart format`, `test-dart-analyze`: clean
- `test-app`: graph_drag 70, graph_actions 99, graph_card_menu 69, graph_move_sheet 18, graph_inspector 427, `test/l10n` 23, `test/widgetbook` 693, all passed
- Catalogue, in light and in dark: both ghosts look right, the short warning takes one line, the long one two. The composer's picked row says "1 file +7 -5".

**Witnesses:**

- `select_tree::an_unknown_key_is_stale`, `keys_on_a_whole_only_or_unchanged_path_are_stale`, `a_binary_files_mode_is_taken_alone_and_its_content_only_whole`, `a_non_file_conflict_has_no_sections_and_no_mode_toggle`, run before the change: "stale selection: The selected hunk -1,1 +1,1 is not a current section of f.txt", "stale selection: bin.dat can only be selected whole"
- `a backwards bookmark drag warns in the ghost …`, with a warning that always names the remote: expected 'The bookmark leaves commits behind.', actual 'The bookmark leaves commits behind. A push takes them off the remote’s bookmark too.' (`graph_drag_test.dart:1876`). With only the announcement taken back, it fails at line 1880 on the announced text.
- `a push leaves commits behind only where a tracked remote bookmark has them (real repo)`, with `remote_bookmarks()` in place of `tracked_remote_bookmarks()`: expected false, actual true, "jj refuses to push to an untracked one" (`graph_actions_test.dart:1722`). With the first version, which compared commits: expected true, actual false, "origin has b as it was before" (line 1730). The expectation that a failed question throws was not seen failing.
- `GraphDrag a backwards bookmark does not drop while it is unknown what a push takes along`, with a failure that counts as "no": expected null, actual 't' for the highlighted target (`graph_drag_test.dart:673`)
- Item 2 has none: no state reaches the removed branch, so no test can fail without the change.

## Auto Run Result

Status: built

**The three items:**

1. **Fixed.** The ghost and VoiceOver say "A push takes them off the remote’s bookmark too." only when a change that the bookmark leaves behind is also on a remote bookmark that it tracks. Every other backwards or sideways move gets "The bookmark leaves commits behind." alone. That covers a bookmark that is only local, and also one that is on a remote but leaves only unpushed changes behind.
2. **Fixed.** The branch and the key `inspectorComposerNothingYet` are gone.
3. **Fixed.** The refusals say "The picked part -a,b +c,d is no longer in <path>" and "<path> can only be picked whole".

**Files changed:**

- `crates/zanshin-jj/src/select_tree.rs`, `crates/zanshin-jj/tests/it/select_tree.rs`: the two refusals and their four checks, a fifth one checks the whole sentence
- `app/lib/src/features/graph/graph_actions.dart`: `GraphDrops.pushLeavesBehind` and its answer from the repository
- `app/lib/src/features/graph/graph_drag.dart`: the drag asks it for a backwards bookmark move; `GraphDropRow.warning` picks the sentence
- `app/lib/src/features/graph/graph_view.dart`, `graph_canvas.dart`: ghost and announcement read the sentence from the row
- `app/lib/src/features/graph/graph_inspector.dart`: the dead branch
- `app/lib/l10n/app_en.arb` and the two generated files: one key removed, one added
- `app/widgetbook/folders/materials.dart`, `graph.dart`: a ghost for each warning, and the new method in a stand-in
- `app/test/features/graph/graph_drag_test.dart`, `graph_actions_test.dart`: the tests of item 1; `graph_card_menu_test.dart`, `graph_move_sheet_test.dart`: the new method in their stand-ins

**Review:** six reviewers, 38 findings, 1 medium, 30 low, 7 false. The triage log has every finding with its reason.

- Patched: 1 medium, 6 low. The medium one: the first version missed changes that were rewritten after the push. The low ones: a failed question counted as "no"; a failure had no test; two story references in comments; a pattern built by hand; an outdated description in the ARB file; the catalogue's copied texts.
- Deferred: 3, all older than this change. Three more refusals with words the glossary rules out, the design rule "Warnings are one word", and the DragGhost card without the warning. Each item has its new text.
- Rejected, low: the second question delays a backwards target by a few milliseconds and can fail the drop (4 findings); it may see a newer operation than the first one (2); no check between the two questions (1); a remote that a default push does not reach (1); no test from the real repository to the ghost (1).
- Rejected, false: "no longer in" for a part that was never there (2); no second sentence for an untracked or never pushed bookmark (1); the added method (1); no test for item 2 (1); the tests of item 3 check the crate (1); this section was missing (1).

**Follow-up review:** not recommended. One medium entry was patched, no high one.

**Looked at in the catalogue, in light and in dark:**

- `materials/drag-ghost/kinds`: the fifth and the sixth ghost, with the short and the long warning. Nothing to click.
- `graph/inspector/wide`: turn on the knob "checkboxes shown", click a file's checkbox. The row "Picked" shows the count of files.

**Only in the whole app:** drag a bookmark to an older change, once with a bookmark that is only local and once with a pushed one. The ghost must show the short and the long warning, and VoiceOver must say the same.

**Residual risks:**

- A backwards bookmark move now needs a second answer from jj before its target lights up. When that answer fails, the bookmark cannot be dropped there.
- A bookmark tracked on several remotes gets the long warning as soon as one of them has a change that is left behind, also when a default push goes to another one.
- The full gate did not run; the loop runs it.
