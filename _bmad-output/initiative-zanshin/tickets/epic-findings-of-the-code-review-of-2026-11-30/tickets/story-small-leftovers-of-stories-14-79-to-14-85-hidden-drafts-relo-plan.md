---
title: "Small leftovers of Stories 14.79 to 14.85: hidden drafts, Reload's stop, clone warnings, a stale note, key docs"
type: bugfix
ticket: '97'
created: '2026-12-13'
status: done
baseline_revision: '4b1c7978664f57a98d4ef97aeb8310ab26203a69'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '_bmad-output/project-context.md'
  - '_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-small-leftovers-of-stories-14-79-to-14-85-hidden-drafts-relo.md'
warnings: [oversized]
deferred:
  - summary: 'A conversion whose project only joins the list loses the offer to track its remote bookmarks: only the toast of an opened project has it.'
    evidence: 'ProjectSession._finish answers ProjectAdded without ProjectCreation.trackableRemoteBookmarks; the Track action is in app/lib/src/features/home/home_page_view_model.dart. The ticket asks for the warnings only.'
    severity: low
    resolved: '2026-12-13 — handed on: Story 14.99, item 2'
  - summary: 'jj''s warnings about a project that only joins the list go unseen when the Projects window closes right after: "Wait and Close", or "Wait and Open", whose chosen project then opens.'
    evidence: 'The notice is state of the Projects window; a successful open there clears it and closes the window (ProjectsWindowController._opened).'
    severity: low
    resolved: '2026-12-13 — handed on: Story 14.99, item 3'
---

<intent-contract>

## Intent

**Traces:** R3, R5, R15

**Problem:** Five small faults stayed from earlier stories: the inspector keeps typed descriptions it cannot show but counts them (A), Reload offers no stop while a push waits behind the remote check (B), jj's warnings get lost when a new project only joins the list (C), a creation's failure note stays while its Retry runs (D), and four texts leave out the default-button rule of ↩ and ⌘↩ (E).

**Approach:** A: a kept description follows its commit to the card that shows it now, and does not count while its change is immutable. B: count the pushes that wait behind the running check. C: `ProjectAdded` carries the warnings and the window's notice shows them. D: Retry clears the note of its own failure. E: fix the four texts.

## Boundaries & Constraints

**Always:**

- The plan records under "Reproduction" whether each of items A to D reproduces, with the red test; one that does not gets its reason and no fix.
- A description of an abandoned change is dropped; one of a change that is only out of view stays. A failed, truncated or outdated answer of jj changes nothing.
- No text is ever overwritten: a target with a kept description of its own leaves both kept and counting.
- Describe-form drafts and composer drafts are separate texts and move separately.
- Comments say why and carry no story or ticket ids; plain language; repo rules in `_bmad-output/project-context.md`.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Show a kept description read-only on an immutable change, or keep descriptions across app starts.
- Change which notes other actions take away, or the wording of jj's warnings.
- Change how the Push window's dry runs are counted, the selection after a rewrite, Rust code or the FFI.
- Edit files through Bash (`sed`, `perl`, `python`, heredocs) or run inline scripts; use Edit and Write. Never commit; never edit git config.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-1 | Immutable and shown | Typed text; the change becomes immutable | No dot, leaving asks nothing | — |
| R5-2 | Immutable and out of view | As R5-1, and the graph's revset no longer shows the change | No dot, leaving asks nothing | A failed or truncated query leaves the dot as it was |
| R5-3 | Mutable again | After R5-1 or R5-2 | The form shows the text, the dot is back | — |
| R5-4 | Divergence ends | Text on one of two divergent commits; one commit is abandoned (the other or the typed one) | The text shows under the change's id | — |
| R5-5 | Change becomes divergent | Text under the change id | The text shows under its commit's id | — |
| R5-6 | Divergent commit rewritten | Text on one divergent commit, which gets a new id; other commits of the change exist | The text shows under the new commit, not under another one | A failed or truncated query changes nothing; the next layout asks again |
| R5-7 | No clear successor | The commit is gone, jj names no successor, several commits are left | The text moves to a mutable commit of the change that the graph shows | With none shown the text stays kept and counts |
| R5-8 | Target has a text | As R5-4 to R5-7, the target holds its own text | Both stay kept, the question counts two | — |
| R3-1 | Push behind a check | A push without the window, or the Push window's own, sent while a check runs; then Reload | Reload offers "Stop checking the remotes"; a press stops the check, the push runs | — |
| R3-2 | Push not behind the check | The check that runs was sent after the push, or the push has ended | No stop during Reload's own reads | — |
| R3-3 | Only listed, with warnings | A clone, creation or conversion ends and only joins the list | The notice has the success title and jj's warnings word for word; the project is listed | — |
| R3-4 | Only listed, without warnings | As R3-3, no warnings | As today: a note about another project stays | — |
| R3-5 | Retry of a failed creation or conversion | Failure note, then Retry in the leave sheet | The note is gone while it runs; a note about another project stays | A second failure shows its own note |

</intent-contract>

## Code Map

**A — `app/lib/src/features/graph/graph_inspector.dart`, `InspectorViewModel`**

- `_KeptDraft` (:137), `_drafts` and `_composerDrafts` by card key (:290, :303); beside them `_open`, `_hinted` (describe form) and `_composerHinted` (composer). `_composerHeld` exists only without a draft.
- `unsavedDraftCount` (:432), `draftsOutOfView` (:436), `dropDrafts` (:875), `_keep` (:1614), `_draftsChanged` (:1633, sets the dot and the question through `unsavedDrafts`), `_graphChanged` (:1959: returns early when key and operation are unchanged; leaving a key closes its form unless `dirty`).
- A card's key is the change id, or the commit id for a divergent or hidden commit (`backend_graph_layout.dart:123`). `GraphLayout`: `keyOf`, `indexOfKey`, `indexOfCommitId`, `commitIdOf`, `changeIdOf`, `isImmutable`, `isHidden`, `operationId` (nullable). A collapsed stack's members are not in `indexOfKey`.
- `GraphViewModel` clears the selection when its key left the layout. The form (`_DescribeForm`) reads `draftOf` only when it is built or when the key has no draft; an open, untouched form at the target must show a text that moves in.

**A — `app/lib/src/features/graph/view_state_cleanup.dart`**

- `_graphChanged` runs once per operation; `_cleanDrafts` asks `(change_id(a) | …) & ::visible_heads()` for drafts out of view and drops the gone changes. `ViewStateFind` (:16) is `RepoHandle.findChanges` without `since`; `project_scope.dart:324-337` passes the closure, the tests in `graph_actions_test.dart` (:1876 to :2156) pass theirs.
- `findChanges(op, expression, since: earlierOp)` evaluates the expression at `earlierOp` and answers each commit as `op` has it: itself while visible, else the visible commit of the same change it was rewritten into, else itself, hidden (`crates/zanshin-jj/src/revset_search.rs:254`). `FoundChange`: `commitId`, `changeId`, `sinceCommitId`. It has no "immutable" flag; jj's `immutable()` is `::(immutable_heads() | root())`, and `immutable()` itself is an alias a user can override.

**B — `app/lib/src/features/sync/sync_model.dart`**

- `waitsForRemotes` (:305), `_readsWaitForCheck` (:326), `_sheetDryRunSent` and `_addSheetDryRuns` (:1189), `pushNow` (:492, sends at :506). `_RemoteCheck.running` is the poll of one remote; a check with several remotes sends them one after another. The worker runs calls in arrival order, and a read sent after a waiting call waits too.
- `app/lib/src/features/sync/push_sheet_model.dart`: `_push(request)` (:750) sends the window's push; `_onDryRun` (:65) reports dry runs. A push stopped while it waits keeps its turn, so it counts until its answer comes.
- Stand-in: `app/test/helpers/fake_remote_sync.dart` (`changesGate`, `pushGate`); its rule is checked in `app/test/conformance/remote_sync_conformance_test.dart:198` for a dry run only.

**C, D — `app/lib/src/features/projects/`**

- `project_session.dart`: `_finish` (:477) is the one end of `convert`, `initRepo` and `clone`; the list-only branch (:492) drops `creation.warnings`; `ProjectAdded` (:708).
- `projects_window.dart`: `_handle` (:891, case `ProjectAdded`), `_opened` (:979, builds the success notice with warnings), `_setNotice` (:734, drops a pending repair of another project), `_createAgain` (:1083, Retry), `_startClone` (:1262, clears "Clone failed" and keeps the pending repair), `_noteFailed` (:936, `project` = `projectKey(path)`).

**Tests to extend:** `app/test/features/home/unsaved_drafts_leave_test.dart` (project window over a real worker; `_Project.describe/compose/leave/edited/summary`, `outside` is a second program), `graph_actions_test.dart` (`divergentAt`, `draftsCheck`), `sync_island_test.dart` (:692 to :771), `projects_window_test.dart` (:3731, :4249, `_Rig`), `project_session_test.dart` (:1012).

**E:** `packages/zanshin_ui/lib/src/controls/zs_select.dart:39`, `zs_default_button_scope.dart:11`, `zs_control_core.dart:247`; `_bmad-output/implementation-artifacts/design_system/components/controls/Link.prompt.md:11`. Wording to follow: `Select.prompt.md:17`, `zs_link.dart:21`.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/home/unsaved_drafts_leave_test.dart` -- write the real-worker tests for R5-1 to R5-8 and run them red -- witnesses for A
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- keep with each draft its last known visible commit, the operation that showed it and whether the change is immutable; on every new layout update them and move drafts to the card that shows their commit; leave drafts of immutable changes out of `unsavedDraftCount` -- A
- [x] `app/lib/src/features/graph/view_state_cleanup.dart`, `app/lib/src/features/home/project_scope.dart` -- for drafts out of view ask on every new layout which commits are left, which are mutable, and which commit followed; hand the answer to the inspector; add `since` to `ViewStateFind` -- A
- [x] `app/test/features/graph/graph_actions_test.dart` -- follow the new `ViewStateFind`; cover failed, truncated and outdated answers of the new questions -- A
- [x] `app/test/features/sync/sync_island_test.dart`, `app/test/conformance/remote_sync_conformance_test.dart` -- R3-1 for `pushNow` and the window's push, R3-2; the conformance case for a real push behind a check -- witnesses for B
- [x] `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart` -- remember which check call each push waits behind until its answer comes, and let `_readsWaitForCheck` ask for the running one -- B
- [x] `app/test/features/projects/project_session_test.dart`, `projects_window_test.dart` -- R3-3 for all three kinds, R3-4, R3-5 for creation and conversion -- witnesses for C and D
- [x] `app/lib/src/features/projects/project_session.dart`, `projects_window.dart` -- `ProjectAdded` carries the warnings; one place builds the success notice for opened and listed projects; `_createAgain` clears its own failure's note as `_startClone` does -- C, D
- [x] the four files of E -- name the rule -- E
- [x] doc comments of the changed classes (`InspectorViewModel`, `ViewStateCleanup`, `ProjectSession`, `ProjectsWindow`) and `design_system/components/controls/ConfirmDialog.prompt.md:23` (immutable changes do not count), `components/window/Window.prompt.md:26` (warnings of a listed project, Retry), `design_system/readme.md` (one dated line after :131 in the form of its neighbours) -- keep the texts true

**Acceptance Criteria:**

- R5: WHILE a change is immutable, its kept description shall set no edited dot and shall not count in the question about unsaved descriptions.
- R5: WHEN that change becomes mutable again, its describe form or composer shall show the kept description, and the dot shall be back.
- R5: WHEN divergence ends or a divergent commit gets a new id, selecting the change's or the commit's card shall show the kept description.
- R5: IF no successor is known, THEN a mutable commit of the same change that the graph shows shall show the description.
- R5: IF the target has a kept description, THEN the question shall count both.
- R3: WHILE a push waits behind the remote check, Reload shall offer "Stop checking the remotes".
- R3: WHEN a clone, creation or conversion only joins the list, the Projects window shall show jj's warnings about it.
- R3: WHEN the leave sheet's Retry starts failed work again, the note of that failure shall be gone; IF it fails again, THEN the new note shall show.
- R15: The doc of `ZsSelect` and `Link.prompt.md` shall say that ↩ runs the default button inside a sheet, dialog or form that has one.
- R15: The comments on ⌘↩ in `zs_default_button_scope.dart` and `zs_control_core.dart` shall name the inspector's forms beside the sheet.

## Implementation Notes

- The Code Map is wrong in one point: the members of a collapsed stack are in `indexOfKey` (only their row and column are -1). A draft of a folded card is therefore handled as one the graph shows, which is what the plan wants for it.
- One operation can land two layouts, for example when a reload lands twice. The drafts check runs once per layout object, so it can ask jj twice for one operation. Three older tests in `graph_actions_test.dart` counted the queries per operation; they now look at which question was asked.
- The rewrite question is asked per commit, with the operation that last showed it. When jj cannot answer it (that operation is gone, for example), the draft stays kept and counts, and the next layout asks again.
- The describe form and the composer now load the model's text whenever it differs from their fields. Every edit reaches the model at once, so only a text that moved in from another card, or an untouched form, can differ.
- The test for a retried creation behind another folder's offer no longer expects the first failure's note during the Retry. The new Retry test checks that note before and after.
- The stand-in for the remotes already let a read wait behind a push that waits behind a check; the new conformance case confirms this for the stand-in and the real worker.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass

- verdicts: 42 findings — high 0, medium 8, low 25, false 9, maybe-false 0
- findings, blind-hunter:
  - `[low]` `[reject]` `save` and `runComposer` use the old card key after their awaits when a draft moves meanwhile — real, but only when another program ends or rewrites the same divergence in the short time of a Save. The saved text then still counts until it is removed. The fix adds guards after every await.
  - `[medium]` `[patch]` A second text blocked by an occupied card stays hidden when that card becomes free without an operation — `loadNewDescription`, `loadNewComposerDescription` and the unchanged path of `save` land no layout. Fixed: they place the drafts again.
  - `[low]` `[patch]` A change with more than four visible commits never gets its draft placed — `limit: 4 * ids.length` makes every answer truncated. Fixed: higher limit, named.
  - `[low]` `[reject]` A draft whose `since` operation is gone is never placed — needs a divergent change with two commits left and an operation log that was cut while the project is open. The text stays kept and counts, as the matrix says for a failed answer. The fix adds an error branch.
  - `[low]` `[reject]` The drafts check repeats its queries for every layout — only while a draft is out of view, and the rule "the next layout asks again" needs it. A cache adds state.
  - `[medium]` `[patch]` The "description changed" hint of a moved draft is untested — same gap as the first verification-gap finding. Fixed: tests for form and composer.
  - `[low]` `[patch]` Composer drafts are barely covered for the new rules — the acceptance criterion names the composer. Fixed: composer text in the immutable test and a rewritten-commit test.
  - `[low]` `[patch]` The design texts leave out that a text follows its commit — `ConfirmDialog.prompt.md`, `readme.md`. Fixed: added.
  - `[false]` `[reject]` Reload offers no stop when something other than a push waits behind the check — the poll holds only this handle's network calls (`RepoHandle.remoteChanges`); bookmark and graph verbs go on. Of those the app sends pushes, dry runs and fetches, and `stopFetch` already stops the check too.
  - `[low]` `[reject]` A success note with warnings replaces another project's failure note — the window has one note, R10 asks for the warnings, and an opened project does the same. The failed project can be opened again to get its note back. Showing both needs a second note.
  - `[low]` `[reject]` Retry hides the note but leaves its repair pending, and a later success does not drop it — true, but a creation's repair has `opens: false`: saving the file only drops it, nothing visible happens. The plan chose this, as for a clone.
  - `[low]` `[reject]` Assertions in `graph_actions_test.dart` became weaker — the number of layouts per operation is not fixed, so an exact count would be flaky. A check that repeats itself is excluded by `identical(layout, _checked)`.
  - `[low]` `[reject]` A fixed 300 ms wait shows that nothing changed — the file does it in an older test too; a slow answer makes the guard weaker, never red. A hook into the project window's query adds test-only surface.
  - `[low]` `[reject]` `placeDrafts` notifies every time — one more rebuild per layout while a draft is out of view; not noticeable.
- findings, edge-case-hunter:
  - `[medium]` `[patch]` An unedited entry at the target blocks the move — a text typed back to the description stays in `_drafts`, so the real text is hidden but counts. Fixed: an unedited entry gives way in `_followCard` and `_freeCommit`.
  - `[low]` `[reject]` `_drafts.remove(key)` after the await misses a moved draft — same defect and reason as the first blind-hunter row.
  - `[low]` `[reject]` `_drafts.remove(key)` after the await takes a draft that just arrived — needs a Save or composer run without a text of its own on one commit, while another program abandons the other commit in those milliseconds. The fix adds guards.
  - `[low]` `[reject]` A draft typed on a hidden commit is not placed once an undo makes it the only visible one — it was so before this change, and the plan lets such a draft follow nothing. Rare: the hidden commit must be on screen, described, and then brought back by another route.
  - `[medium]` `[patch]` "Load new" or an unchanged Save leaves the waiting draft invisible — same defect as the second blind-hunter row, same fix.
  - `[low]` `[patch]` More than four visible commits per change are always truncated — same defect as the third blind-hunter row, same fix.
  - `[low]` `[reject]` A `since` operation that is gone fails on every layout — same defect and reason as the fourth blind-hunter row.
  - `[low]` `[defer]` jj's warnings are lost when the Projects window is gone before the creation ends — already in `deferred`, second item.
- findings, verification-gap:
  - `[medium]` `[patch]` A moved description is never checked for the "description changed" hint — filed evidence. Fixed as above.
  - `[medium]` `[patch]` No test for a text without a commit when every commit left is immutable — filed evidence. Fixed: test added.
  - `[medium]` `[patch]` No test moves a text past a commit that has its own — filed evidence. Fixed: test added.
  - `[low]` `[patch]` Nothing checks that a listed creation clears its own earlier failure when the user did not use Retry — filed evidence. Fixed: test for creation and conversion.
  - `[low]` `[patch]` A truncated answer of a change with five commits stops `placeDrafts` — same defect as the third blind-hunter row, same fix.
- findings, intent-alignment:
  - `[false]` `[reject]` The text shows after selecting the card, not in an inspector that stays open — the graph clears the selection when its key leaves the layout, which the plan must not change, and the acceptance criterion says "selecting the card".
  - `[medium]` `[patch]` Of two texts for one card the second is kept but hidden — R8 asks for both to stay kept and count; that it did not come out once the card was free is the second blind-hunter row. Fixed with it.
  - `[false]` `[reject]` A second program makes every change in the tests for A — the inspector reacts to the landed layout only, whoever wrote the operation.
  - `[false]` `[reject]` The tests read `windows.isEdited`, not a drawn dot — that flag is what the app hands to macOS, which draws the dot.
  - `[low]` `[patch]` Immutable, then mutable again is tested for the describe form only — same gap as the blind-hunter's composer row, same fix.
  - `[false]` `[reject]` Failed, truncated and outdated answers are tested on the view model — no control takes part in them; the model decides.
  - `[false]` `[reject]` No single test has both Reload's button and a real worker — the widget test and the conformance case share the stand-in's rule, which is how the repo checks stand-ins.
  - `[low]` `[patch]` The ticket's "clone with warnings that ends behind an offer" is not run — true; the test used another refusal. Fixed: the offer case has a warning.
  - `[low]` `[reject]` An unrelated note is replaced by the warnings — same as the blind-hunter's note row.
  - `[low]` `[defer]` Trackable remote bookmarks are left out — already in `deferred`, first item; R10 asks for the warnings.
  - `[false]` `[reject]` Retry takes any note about the same folder — the window has one note and the retried creation is about that folder; R11's note is covered.
  - `[low]` `[patch]` The ⌘↩ comments leave out the Squash form — R14 says "the inspector's forms". Fixed: named.
  - `[low]` `[patch]` Two tests were never seen red — the run's witness rule asks for it. Fixed: seen red with the guarded code taken back, see "Witnesses".
  - `[false]` `[reject]` Older tests changed — they counted queries per operation, which the plan changed, or expected the note that R11 removes.
  - `[false]` `[reject]` Reproduction, deferrals, design files and the gate rule are met — a confirmation, no defect.

### 2026-12-13 — Review pass (follow-up)

- verdicts: 45 findings — high 0, medium 5, low 18, false 22, maybe-false 0 (44 from the lenses, 1 from reading "Witnesses" against the tests)
- findings, blind-hunter:
  - `[low]` `[reject]` `save` and `runComposer` use the old card key after their awaits when a draft moves meanwhile, the hint of a newer description too — carried: needs another program that ends or rewrites the same divergence in the short time of a Save; the fix adds guards after every await.
  - `[false]` `[reject]` After a Save that writes, the waiting second text comes only with the next layout and the queries — the Save's own operation brings that layout, and the text then shows (new test). After a failed query it waits for the next layout, as the matrix says.
  - `[medium]` `[patch]` No test has two texts and a Save that writes — same gap as the third verification-gap finding. Fixed: one test for a Save, one for a commit from the composer.
  - `[low]` `[reject]` Of two texts for one card, the other one shows after the change becomes divergent again — real: the waiting text comes first in the map. Both stay kept and count. It needs two texts on one card and a second divergence; the fix adds an order.
  - `[false]` `[reject]` The describe text and the composer text of one commit can go to different commits — the intent asks for this: they are separate texts and move separately.
  - `[low]` `[reject]` A text that went to another commit of the change says nothing about it — real when both commits have the same description. The intent asks for the move, not for a message; the fix adds a hint.
  - `[false]` `[reject]` The text of an immutable change goes without a question on leaving — the acceptance criterion asks for this.
  - `[false]` `[reject]` A failed query for the mutable commits also stops drafts that could be placed without it — the matrix asks for this: a failed or truncated query changes nothing, and the next layout asks again.
  - `[low]` `[reject]` The drafts check runs for every layout, and an outdated one finishes its queries — carried: only while a draft is out of view, and "the next layout asks again" needs it; a cache adds state.
  - `[false]` `[reject]` Reload offers no stop when a Track or a fetch waits behind the check — carried: only network calls and the close wait for the poll (`RepoHandle.remoteChanges`). Track is no network call, and `stopFetch` stops the check too.
  - `[low]` `[reject]` Retry hides the note but leaves its repair pending — carried: a creation's repair has `opens: false`, so a save only drops it. The pending repair is wanted: it ends the second failure's note (new test).
  - `[low]` `[reject]` A listed project's warnings take the place of another project's failure note, and drop its repair — carried: the window has one note, the ticket asks for the warnings, and an opened project does the same.
  - `[low]` `[defer]` jj's warnings are lost when the Projects window is gone before the creation ends — carried: already in `deferred`, second item.
  - `[low]` `[reject]` A fixed 300 ms wait, and weaker assertions on the number of queries — carried: a slow answer makes the guard weaker, never red, and the number of layouts per operation is not fixed.
- findings, edge-case-hunter:
  - `[low]` `[reject]` A draft moves while `save` waits — carried, as the first blind-hunter row.
  - `[low]` `[reject]` A draft moves while `runComposer` waits — carried, as the first blind-hunter row.
  - `[low]` `[reject]` A key typed after the draft moved and before the next frame makes a draft that no card shows — needs a keystroke within one frame of another program's change; the fix adds a guard to `_keep`.
  - `[low]` `[reject]` When a card's emptied draft gives way to a newer description, a text that waits for the card comes only with the next layout — needs two texts on one card, the shown one emptied, and a newer description. The text stays kept and counts. The fix schedules work from a build.
  - `[false]` `[reject]` A draft out of view stays marked immutable while the query for the mutable commits fails — the matrix says that a failed or truncated query leaves the dot as it was.
  - `[low]` `[reject]` A draft whose `since` operation is gone is never placed — carried: it stays kept and counts; the fix adds an error branch.
- findings, verification-gap:
  - `[medium]` `[patch]` No test has a kept description whose change turns immutable without an operation (a config write in Settings) — filed evidence. Fixed: test added.
  - `[medium]` `[patch]` No test has a draft and a hidden commit's card in the graph — filed evidence. Fixed: a text follows its commit although the graph still shows the hidden one, and a text typed on a hidden card stays there.
  - `[medium]` `[patch]` No test has two texts for one card and a Save that writes the first — filed evidence. Fixed: the two tests of the blind-hunter's row.
  - `[low]` `[patch]` No test has a pending repair while a creation's Retry runs — filed evidence. Fixed: test for creation and conversion.
- findings, intent-alignment:
  - `[false]` `[reject]` A text without a card does not count once all commits left are immutable — the acceptance criterion says so; R5-7 speaks of a mutable commit that is not shown.
  - `[false]` `[reject]` The text goes past a mutable commit that has a text of its own — no text is overwritten and both count, as the intent asks.
  - `[false]` `[reject]` A draft typed back to its description gives way to another text — it holds no edit and never counted, so nothing typed is lost.
  - `[false]` `[reject]` The second text of a card comes in once the first is gone — more than the intent says, but a text that counts must be reachable. The first pass decided this.
  - `[false]` `[reject]` "Outdated" means another layout, not only another operation — the matrix needs this: the next layout asks again.
  - `[false]` `[reject]` A draft without a known commit follows nothing — the plan's Design Notes say so.
  - `[false]` `[reject]` The stop shows only while a Reload runs — R3-1 says "then Reload"; without one there is nothing to stop.
  - `[low]` `[reject]` The warnings take the place of any other note — carried, as the blind-hunter's row.
  - `[low]` `[reject]` With that note goes its pending repair — carried, the same row: a repair goes with its message.
  - `[false]` `[reject]` Retry takes any note about the same folder — carried: the window has one note, and the retried creation is about that folder.
  - `[false]` `[reject]` Three more design texts changed — the plan lists them, and they describe the new behaviour.
  - `[false]` `[reject]` The composer text is not tested for an immutable change out of view — `_placeLost` is one function for both kinds. Its composer pass has a test (the text of an abandoned commit), its immutability has one for the form.
  - `[false]` `[reject]` A failed or truncated query is tested on the view model — carried: no control takes part in it; the model decides.
  - `[false]` `[reject]` Failed, truncated and outdated answers are tested for the form's text only — carried, the same row; the answer is dropped before the kinds differ.
  - `[false]` `[reject]` The question is read for R5-4 only, and no test has an occupied target for R5-5 and R5-6 — all go through the one check in `_followCard`, which the R5-4 test covers. The question shows `unsavedDraftCount`.
  - `[medium]` `[patch]` The second text after a Save that really runs `jj describe` has no test — same gap as the third verification-gap finding. Fixed with it.
  - `[false]` `[reject]` The tests for Reload start the push through the model — the control of this item is Reload, which the tests press and read.
  - `[false]` `[reject]` The warnings in the tests come from the stand-in — the app passes the creation's list on as it is; what jj warns about did not change.
  - `[low]` `[reject]` The lost repair of another project has no test — carried: part of the row about the replaced note.
  - `[false]` `[reject]` Retry with another kind of note about the same folder has no test — carried: the condition reads the folder only, and the tests cover it.
- findings, "Witnesses" read against the tests: every listed test can fail on the change it is listed for, or is marked as a guard there.
  - `[low]` `[reject]` `_followCard` also moves or clears the hint of a refused Save (`_hinted`, `_composerHinted`) and the composer's held text, with no witness — the tests see the hint that comes from the changed description, which shows after the move in any case. A difference needs a Save that found a newer text and a move before the next layout.

## Design Notes

**A, where a draft goes.** Two steps, one rule: the second step only updates what the draft knows, then the first runs again.

1. In the inspector, at once, for every new layout (a new object, not only a new operation), after the selection was handled:
   - the draft's key is on a card that is not hidden → take over that card's commit, operation and immutability;
   - else its commit is on such a card → move the draft to that card's key, unless that key already has a draft in the same map; take over the immutability either way.
   Moving a describe draft takes `_open` and `_hinted` along; a composer draft takes `_composerHinted`. Then update the dot and notify.
2. In `ViewStateCleanup`, for the drafts still out of view:
   - ask for the visible commits of their changes (today's question) and drop the gone changes;
   - ask the same with `~ ::(immutable_heads() | root())` for the mutable ones;
   - only when a draft's commit is not visible and its change has several visible commits, ask `commit_id(c)` with `since` the operation that showed it.
   The commit the draft then belongs to is: its own while visible; the only one left; the successor jj names; else the first mutable one the graph shows that has no draft in the same map; else it stays as it is. An answer counts only while the graph still shows the layout it was asked for.

A draft first kept on a hidden commit or under an unknown key has no known commit and never moves; today's test "a draft known only by its commit's id" holds. After `jj undo` of the rewrite jj names no successor, so the last rule applies.

**B.** Keep the `running` poll a push was sent behind and compare it with the poll that runs now. A count alone would offer the stop for a push that is already ahead of the check's next remote.

**C.** The notice of a listed project is the one `_opened` builds ("Cloned …", "Created a repository in …", "Converted …"); only its warnings decide whether it shows. With the same notice object shape nothing else changes: `project` stays null.

**D.** `_createAgain` clears the note when it is about `projectKey(path)`, without dropping the pending repair, as `_startClone` does and for its reason.

Size: the ticket has five small items; they stay in one plan because they are one ticket.

## Verification

**Commands:**

- `cargo make test-app test/features/graph` and `test/features/home`, `test/features/sync`, `test/features/projects`, `test/conformance`, `test/app`, `test/features/settings`, `test/widgetbook`, `test/architecture`, `test/change_id_guard_test.dart`, `test/test_worker_guard_test.dart` -- expected: all pass
- `flutter test` in `packages/zanshin_ui` -- expected: all pass
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the changed files of `app` and `packages/zanshin_ui` -- expected: no change

**Manual checks (if no CLI):**

- Read the four texts of E and the changed design-system texts: they name the rule and match the app.

### Reproduction

All four reproduce. Each red test is listed with its failure under "Witnesses".

- A reproduces for every row from R5-1 to R5-8: 10 red tests in `unsaved_drafts_leave_test.dart`, over a real worker.
- B reproduces for a push without the window and for the Push window's own push: 2 red tests in `sync_island_test.dart`. R3-2 already held.
- C reproduces for a clone, a creation and a conversion: 3 red tests in `project_session_test.dart`, 3 in `projects_window_test.dart`. R3-4 already held.
- D reproduces for a creation and a conversion: 2 red tests in `projects_window_test.dart`.

### Witnesses

A, `app/test/features/home/unsaved_drafts_leave_test.dart` (real worker, a second program changes the repository). The first 10 tests were red before the change, each with `Expected: true, Actual: <false>` at the named wait:

- "a typed text of a change that another program makes immutable in view | out of view shows no dot and is not asked about; once the change is mutable again its form shows the text and the dot is back": the dot does not go.
- "a text typed on one commit of a divergent change shows under the change once the other | typed commit is abandoned": the form does not show the text.
- "the form's text and the composer's show under their commit once their change becomes divergent": the form does not show the text.
- "a text typed on a divergent change's newer | older commit follows that commit when another program rewrites it": the draft does not move.
- "a text typed on an abandoned commit of a divergent change that keeps two goes to the one the user may describe, into its open form | once the graph shows it": the text does not arrive. The second one was corrected once (it read the operation after the abandon) and run red again.
- "texts typed on both commits of a divergent change stay two once one commit is abandoned": the form does not show the text.
- "the composer's text of an abandoned commit goes into the open composer of the commit that gets it": written after the change. With the old condition in `_ComposerState.didUpdateWidget` back for one run: `Expected: 'typed, not committed', Actual: 'after bc20…'`. The next test failed in that run too, because the failed one left its project open.

A, `app/test/features/graph/graph_actions_test.dart` (failed, truncated and outdated answers):

- "a draft on a rewritten divergent commit goes to no other commit while jj gives no usable answer, and to the rewritten one with the next layout: outdated": without the check that the graph still shows the layout asked about, `Expected: (details: , summary: typed), Actual: <null>`.
- The cases "refused", "closed" and "truncated" of that test, and of "a draft out of view counts on while jj gives no usable answer whether its change is immutable, and stops with the next layout", were written with the change and seen red afterwards, in two runs that each took back one thing they guard:
  - One check per operation instead of one per layout: all of them, "outdated" included, fail at the wait for the next layout (`Expected: true, Actual: <false>`).
  - A failed query counts as "nothing found" and a truncated one as a full answer: the immutable test fails with `Expected: <1>, Actual: <0>` at `unsavedDraftCount`, the rewritten test with `Expected: (details: , summary: typed), Actual: <null>` at `draftOf(older)`.

A, added after the review, `app/test/features/home/unsaved_drafts_leave_test.dart`. Red before the fix:

- "a commit's text typed back to its description gives way to the other commit's once divergence ends": `Expected: true, Actual: <false>` at the wait for the text 'on the older' under the change.
- "a text typed on an abandoned commit goes to the first commit left, whose text was typed back to its description": `Expected: true, Actual: <false>`, 'the form of …' (the text went past that commit).
- "of two texts for one card the second shows once "Load new" drops the first", and the same for two composer texts: `Expected: 'on the older', Actual: 'theirs'`.
- "of two texts for one card the second shows once the first is saved unchanged": no Summary field is left, the form closed without the second text.
- "a text typed on an abandoned commit of a change that keeps five shows on one of them": `Expected: true, Actual: <false>` at the wait for the draft to move (the answer was truncated).

Tests of code that was already right, each seen red with that code taken back for one run:

- "a text typed on a divergent change's newer | older commit follows that commit when another program rewrites it" (now also expects "The description changed since you opened this.") and "a composer's text on a divergent change's commit follows it when another program rewrites it, and says the description changed": with the new description as the moved draft's base, `Expected: true, Actual: <false>` at the wait for the hint.
- "a text typed on an abandoned commit counts again once one of the immutable commits left is mutable": with `immutable: commitId != null && !mutable.contains(commitId)`, `Expected: true, Actual: <false>`, 'the dot goes'.
- "a text typed on an abandoned commit goes past the first commit left, which has a text of its own": without the occupied-card check in `_freeCommit`, `Expected: true, Actual: <false>` at the wait for the draft to move.
- "a typed text of a change that another program makes immutable in view …" (now with a composer text too): with the composer drafts left out of `_followCards`, `Expected: true, Actual: <false>`, 'the dot goes'.

B, `app/test/features/sync/sync_island_test.dart`:

- "Reload can be stopped too while a push without the window | the Push window's push waits behind the check in the background; the push then runs": `Expected: ('Stop checking the remotes', 'Asking the remotes …'), Actual: ('Reload', 'Reads the project and the graph again …')`.
- Green without the change, as guards against a stop that is offered too often: "Reload offers no stop while it waits for a push that runs before the check" and its sibling for a push between the check's two remotes. The conformance case "a read waits once a push waits behind a check, also once that push is cancelled" was green from the start too.

C:

- `project_session_test.dart`, "a conversion | an init | a clone that is only listed comes with jj's warnings, and reports no open": `warnings` is `[]`.
- `projects_window_test.dart`, "a clone | creation | conversion that is only listed shows jj's warnings about it": `Found 0 widgets with text "Cloned repo"`, `"Created a repository in plain"`, `"Converted plain"`.
- Green without the change, as a guard: "… without a warning leaves a note about another project".
- `projects_window_test.dart`, "a clone that succeeds behind the offer is only listed, with jj's warnings under the offer, which stays and can be confirmed" (the older test, now with a warning): without the notice for warnings in `_handle`, `Found 0 widgets with text "Cloned repo"`.
- `projects_window_test.dart`, "a creation | conversion by the same folder's new offer that is only listed takes the failure's note away": without the branch in `_handle` that clears it, `Found 1 widget with text "Permission denied"`, none expected.

D, `projects_window_test.dart`:

- "the Retry of a failed creation | conversion takes that failure's note away while it runs; a second failure shows its own": `Found 1 widget with text "Permission denied"`, none expected.
- Green without the change, as a guard: "the Retry of a failed creation | conversion leaves a note about another project".

E changes comments and design-system texts only, no behaviour.

Added by the follow-up review, which changed no behaviour: tests only. The code was already right; each test was seen red with the guarded code taken back for one run.

- `graph_inspector_test.dart`, "a draft whose change turns immutable without an operation is not unsaved until the change is mutable again": with drafts placed once per operation instead of per layout, `Expected: (0, false), Actual: (1, true)`.
- `unsaved_drafts_leave_test.dart`, "a text typed on a divergent change's newer commit follows that commit when another program rewrites it, also while the graph still shows the hidden one": with a hidden commit's card accepted in `_cardOf`, `Expected: true, Actual: <false>` at the wait for the draft to move.
- `graph_actions_test.dart`, "a draft typed on a hidden commit's card stays there and goes to no visible commit of its change": with the hidden commit recorded in `_keep`, `Expected: (details: , summary: typed), Actual: <null>`.
- `unsaved_drafts_leave_test.dart`, "of two texts for one card the second shows once a Save wrote the first" and "of two composer texts for one card the second stays once a commit wrote the first": with the drafts dropped by change instead of by card after a Save and a composer run, `Expected: true, Actual: <false>` at the wait for the second text.
- `projects_window_test.dart`, "the Retry of a failed creation | conversion before the file is repaired fails on it again; saving it ends that message too": with `_setNotice(null)` in `_createAgain`, which drops the repair, the notice is still there after the save: `Expected: no matching candidates, Actual: Found 1 widget`.

### Checks run

- `cargo make test-app` with every path listed under "Commands": all 3986 passed.
- Afterwards one test was added to `unsaved_drafts_leave_test.dart`. `cargo make test-app test/features/home test/features/graph test/features/sync`: all 2388 passed.
- `flutter test` in `packages/zanshin_ui`: all 649 passed.
- `cargo make --allow-private test-dart-analyze`: the first run had 17 findings in the new code; they are fixed and the last run has none. `cargo make --allow-private test-ui-analyze`: no finding.
- `dart format --set-exit-if-changed` on the 16 changed Dart files: no change.
- The texts of E and the changed design-system texts were read against the code. The app itself was not started.
- After the fixes from the review, only the tests of the edited files ran: `cargo make test-app` with `unsaved_drafts_leave_test.dart`, `graph_actions_test.dart`, `graph_inspector_test.dart` and `projects_window_test.dart`: all 726 passed; `unsaved_drafts_leave_test.dart` again after a last lint fix: all 57 passed. `flutter test test/controls` in `packages/zanshin_ui`: all 424 passed. Both analyze steps: no finding. `dart format --set-exit-if-changed` on the 16 changed Dart files: no change.
- After the review fixes, the plan's commands again, in four runs of `cargo make test-app`: `test/features/graph` 1830 passed; `test/features/home test/features/sync` 567 passed; `test/features/projects test/conformance test/app test/features/settings test/architecture` and the two guard tests 945 passed; `test/widgetbook` 655 passed. `flutter test` in `packages/zanshin_ui`: 649 passed. Both analyze steps: 0 findings. `dart format`: 16 files, 0 changed.
- After the follow-up review (tests only), the plan's commands again, in three runs of `cargo make test-app`: `test/features/graph` 1832 passed; `test/features/home test/features/sync` 570 passed; `test/features/projects test/conformance test/app test/features/settings test/widgetbook test/architecture` and the two guard tests 1602 passed. `flutter test` in `packages/zanshin_ui`: 649 passed. `test-dart-analyze` and `test-ui-analyze`: 0 findings. `dart format --set-exit-if-changed` on the 17 changed Dart files: 0 changed.
- Not run, by the gate rule: `cargo make test`, `cargo make test-full`, `cargo make coverage`. No Rust code changed.

## Auto Run Result

Status: built

**Summary.** All five items are done; A to D reproduced.

- A: a kept description or composer text follows its commit to the card that shows it, also when the change becomes or stops being divergent or the commit is rewritten or abandoned. It sets no dot and is not asked about while its change is immutable. Two texts for one card both stay kept and count.
- B: Reload offers "Stop checking the remotes" while a push waits behind the check.
- C: the Projects window shows jj's warnings about a project that only joins the list.
- D: Retry of a failed creation or conversion takes the failure's note away; a new failure shows its own. A clone's Retry did so already.
- E: the four texts name the default button's rule. No behaviour changed.

**Files changed**

- `app/lib/src/features/graph/graph_inspector.dart`: drafts know their commit and whether it is immutable, and move between cards.
- `app/lib/src/features/graph/view_state_cleanup.dart`, `app/lib/src/features/home/project_scope.dart`: ask jj which commits are left, which are mutable and which one followed.
- `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart`: remember which check call a push waits behind.
- `app/lib/src/features/projects/project_session.dart`, `projects_window.dart`: `ProjectAdded.warnings`, one success notice, Retry clears the note.
- `packages/zanshin_ui/lib/src/controls/zs_select.dart`, `zs_default_button_scope.dart`, `zs_control_core.dart`: comments only.
- `design_system/`: `ConfirmDialog.prompt.md`, `Link.prompt.md`, `Window.prompt.md`, `readme.md`. Not published.
- Tests: `unsaved_drafts_leave_test.dart`, `graph_actions_test.dart`, `graph_inspector_test.dart`, `sync_island_test.dart`, `projects_window_test.dart`, `project_session_test.dart`, `remote_sync_conformance_test.dart`.

**Follow-up review.** 45 findings: 44 of the four lenses and 1 from reading "Witnesses" against the tests. 6 patched, in 4 entries (high 0, medium 3, low 1); 1 deferred (already in `deferred`); 38 rejected, each with its reason in the "Review Triage Log". The patches are 7 tests; the app's code did not change. New among the rejected ones that are real but small:

- Of two texts for one card, the other one shows after the change becomes divergent again. Both stay kept.
- A text that went to another commit of the change does not say so.
- A key typed in the one frame after another program moved the text can leave a text that counts but shows nowhere.
- When an emptied text gives way to a newer description, a second text for that card comes in only with the next layout.
- The moves of a refused Save's hint and of the composer's held text have no witness.

**First review.** 42 findings of four lenses: 18 patched, 2 deferred (both already in `deferred`), 22 rejected. Each rejected finding has its reason in the "Review Triage Log". The rejected ones that are real but small:

- A Save or composer run during which another program ends the same divergence leaves the saved text counted, or in a rarer case drops a text that arrives at that moment.
- A divergent commit's text is not placed when jj no longer has the operation that showed the commit; it stays kept and counts.
- A text typed on a hidden commit does not follow it when it becomes visible again (as before).
- The drafts check asks again for every layout while a text is out of view, and rebuilds the inspector once.
- The warnings take the place of another project's failure note.
- Retry leaves the failed creation's pending repair, without a visible effect.
- Two test guards are weaker than they could be: query counts per operation, one fixed 300 ms wait.

**Follow-up review recommended: no.** The follow-up pass patched nothing of verdict `high` (medium 3, low 1), and all four lenses read the code that the first review had changed.

**Verification.** See "Checks run": every command of the plan passed after the last change. The full gate and the coverage were not run, by the gate rule.

**Residual risks**

- The app was not started. The ticket's check in the app (push a change with a typed description to an immutable bookmark; the dot goes, closing asks nothing) is open.
- When every mutable commit left has a text of its own, a further text waits without a card. Freeing a card then brings it in only with the next layout.
