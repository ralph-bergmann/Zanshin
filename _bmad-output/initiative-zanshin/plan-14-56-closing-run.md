---
title: 'Story 14.56 closing run: the UI kit''s drop menu runs the row under the pointer, and the card label says what the app''s says'
type: bugfix
ticket: ''
created: '2026-12-13'
status: built
baseline_revision: '8788bad8d788b324da9501889b74146ae0e4cc9d'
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
      The UI kit's drop menu closes while the pointer slowly crosses the 8px between the card and the menu.
    evidence: |-
      Seen in headless Chrome with the browser's own mouse, before this run too: in steps of two pixels the menu is gone before the first row is reached.
      beginDrag's move finds no card under the pointer there and clears target and menu. The design prototype keeps both while the pointer is within 10px of the card and the menu (nearMenu in design/graph-view.jsx).
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx, beginDrag, move
    severity: medium
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): the drop menu stays open while the pointer crosses the gap.
  - summary: >-
      A squash in the UI kit loses the source's bookmarks, and its description when the target has none.
    evidence: |-
      squashInto merges the files and filters the source out. Squashing tnrkslqw deletes exp/riverpod-3; squashing a described change into an undescribed one leaves no description.
      jj moves the bookmarks of the abandoned source to its parent and keeps the only description. Older than this run: the card menu and the inspector use the same function.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx, squashInto
    severity: medium
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): a squash moves the bookmarks to the source's parent and keeps
      the only description.
  - summary: >-
      Insert after in the UI kit's card menu, and a split, leave the children behind a gap on the old parent.
    evidence: |-
      newChange and split change only c.parents, so after Insert after on kxwsnptm its child srkvzmop still hangs on kxwsnptm. The same two lines in applyDrop now use O.after, which changes gapParents too; these two can call it as well. Older than this run.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx, newChange and split
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): "Insert after" and a split take the children behind a gap along.
  - summary: >-
      The UI kit drops an empty @ that a bookmark points to.
    evidence: |-
      dropEmptyWc looks at files, description and children only. jj keeps a working-copy commit that a local bookmark or tag references (maybe_abandon_wc_commit in lib/src/repo.rs). Reach it by dragging a bookmark onto the empty @ and then choosing New change on top of another change. Older than this run.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx, dropEmptyWc
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): an empty @ with a bookmark stays.
  - summary: >-
      The UI kit never marks a merge as empty, where jj and the app do.
    evidence: |-
      graph.jsx passes empty only when the change is no merge, and the inspector shows its Empty flag under the same condition. The app's label says "empty" and "merge" independently. Older than this run.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/graph.jsx, ZKPlane; inspector.jsx, header flags
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): a merge without changes is marked empty on the card and in the
      inspector.
  - summary: >-
      Three sample changes of the UI kit show "20h" where the app would show "1d".
    evidence: |-
      The sample's clock is 14:00, so 20 hours ago is yesterday, and the app shows days for everything before today (graphRelativeDate). rsyntlvq, sxmtvqno and tqwmlnxz; the spoken label now says "20 hours ago" for them. Older than this run.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/data.js
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.105, commit 947525d3): the three sample changes show "1d".
---

<intent-contract>

## Intent

**Problem:** Two items Story 14.56 deferred.

1. The UI kit's drop menu always runs its first row, whatever row the pointer is on (`ui_kits/desktop/app.jsx`, `beginDrag` and `applyDrop`): `DropMenu`'s `onActive` sets the row only in React state, while the next `pointermove` and the `pointerup` use `beginDrag`'s own variable `d`, whose `sel` stays 0. With it fixed, two rows become reachable that nothing has exercised. "New merge change" must not drop an empty @ that the merge names as a parent, or the inspector and Push fail on the unknown parent. "Duplicate here" on the divergent change must give a copy without `/n`.
2. The design system's `ChangeCard` label says less than the app's card: no author, date or flags, and "no description" on the root card (`components/graph/ChangeCard.jsx`, `aria-label`). The app's `graphCardLabel` goes on after the id with author, spoken date, empty, conflict, merge, and hidden or divergent, and says `root()` for the root commit.

**Approach:** Keep the chosen row in the drag itself, and make every row that becomes reachable leave the sample repository as the jj command would. Build `ChangeCard`'s label in the order of `graphCardLabel`. Typings, guide, adherence list, the readme's Sync section and `_ds_bundle.js` follow.

## Boundaries & Constraints

**Always:** Only these two items. Verify each against the current code first; fix it if it is real, reject it with the reason if it is false or not worth the complexity, defer it only when the fix needs a product decision from Ralph. Design-system changes go to the repo files only; publishing to claude.ai is Ralph's. Matching the jj CLI's observable behavior is never a decision for Ralph. Change Story 14.56's code only as far as an item needs. `## Auto Run Result` lists every item by its number with its outcome: fixed (commit hash), rejected (reason) or deferred (what Ralph must decide).

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** The Flutter app, which is correct in both places; a test harness for the design system in the repo (a separate entry of Story 14.56).

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: well under 100 hand-written lines in one component and one kit file, plus their documents; the bundle blocks are compiled output.

- Both items verified real on the baseline: item 1 with the browser's own mouse in headless Chrome, item 2 by reading `ChangeCard.jsx` beside `graphCardLabel` (`app/lib/src/features/graph/graph_card.dart`).
- **The row** now goes into the drag's own variable through a ref (`dropSel`). A release back on the target card runs the row that was highlighted last, as `DropMenu.prompt.md` and the app say.
- **"New merge change":** with only the row fixed, the inspector crashed on the unknown parent as item 1 predicted. The merge is now in the list `dropEmptyWc` checks. An open inspector goes to the merge, as `newChange` does: it could show the empty @ that a merge of two others drops, and then the kit kept the inspector's room for nothing.
- **"Duplicate here"** copied every field of the source and cleared some of them. So a copy of *Release v1.0.0* had its tags, which made the copy immutable and listed each tag twice; a copy of a merge kept the merge flag with one parent; every copy kept the source's date. `jj duplicate` writes a new commit (`lib/src/rewrite.rs`, `duplicate_commits`, read at v0.48.0: new change id, given parents, the committer's time is now). The copy now starts from `blank` and takes author, description, conflict and files.
- **`hidden`** is a new prop of `ChangeCard`: `offset` alone cannot say whether the commit is hidden or divergent, and the item asks for both words. Without the prop, `hidden` went through to the `div` as the HTML attribute and hid the card.
- **The day** after the date ("3 hours ago, Today") stays the app's: the component gets only the short date as text and no clock. The guide says so.
- **The other rows** ("Move only this change", "Insert after", "Insert before", "Squash into this change", the two "Into a new change …") were just as unreachable as the two the item names. The review found two faults in them, both fixed: the merge flag was stored and went wrong when the parents changed, so `commitRepo` now works it out; and the children behind a gap stayed on the old parent (`O.after`).
- Found on the way, older than this run and not part of the items: see `deferred`. The kit's menu closing in the 8px before it is the one a user of the kit will notice.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 33 findings — high 0, medium 13, low 19, false 1, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` "Insert after" and "Into a new change after" leave children behind a gap on the old parent — seen red in the kit; both rows now use `O.after`, which changes `gapParents` too.
    - `[medium]` `[patch]` Only the duplicate loses a stale merge flag, the move rows keep it — seen red; `commitRepo` sets the flag from the number of parents.
    - `[medium]` `[defer]` "Squash into this change" loses bookmarks and a description — real, but in `squashInto`, which the card menu and the inspector reached before this run.
    - `[low]` `[patch]` The reason for leaving out the day is wrong — guide and Sync entry now say that the card gets only the short date.
    - `[low]` `[defer]` The sample's "20h" dates make a spoken text the app never says — the dates are older than this run; the label says what the card shows.
    - `[low]` `[reject]` A "Last, First" author is cut differently from the app — the card's visible name is cut the same way, no sample author has that form, and the fix would add a name parser.
    - `[low]` `[patch]` "Working copy of undefined" without `ownWorkspace` — seen red; the label now says "Working copy".
    - `[low]` `[patch]` The notes on `offset` do not mention `hidden` — typing and guide do now.
    - `[low]` `[patch]` `hidden` is also an HTML attribute — the guide says it hides nothing; the name is the app's own (`GraphCardData.hidden`).
    - `[low]` `[defer]` A new empty merge is not spoken as "empty" — the kit's condition is older than this run and also decides what the card and the inspector show.
    - `[low]` `[reject]` ↑ and ↓ do not move the row in the kit — older than this run, the guide describes the app, and it needs a new key handler.
    - `[medium]` `[defer]` A slow pointer closes the menu on the way — real, seen before this run's change too, and another defect than the item's.
  - Edge Case Hunter
    - `[medium]` `[defer]` The menu closes in the 8px gap — same entry as the Blind Hunter's.
    - `[low]` `[patch]` A merge while the describe form is open shows the merge in describe mode — seen red; the row closes the form.
    - `[low]` `[defer]` An empty @ with a bookmark is dropped — in `dropEmptyWc`, reached by `newChange` and `edit` before this run.
    - `[low]` `[patch]` "Working copy of undefined" — same entry as the Blind Hunter's.
    - `[low]` `[reject]` "Last, First" author — same as the Blind Hunter's.
    - `[medium]` `[patch]` The move rows never update the merge flag — same entry as the Blind Hunter's.
    - `[medium]` `[patch]` Both `after` rows skip `gapParents` — same entry as the Blind Hunter's.
    - `[medium]` `[defer]` Squash drops bookmarks and description — same entry as the Blind Hunter's.
  - Verification Gap
    - `[medium]` `[patch]` No check of the merge flag after a move row — filed evidence; two checks added, both red first.
    - `[medium]` `[patch]` No check of what a copy keeps — filed evidence; checks for author, conflict, files and description added.
    - `[low]` `[patch]` No check that a closed inspector stays closed after a merge — filed evidence; check added.
    - `[medium]` `[defer]` No test in the repo runs the label or the drop menu — filed evidence; Story 14.56's plan holds this entry already, so there is no new one.
    - `[low]` `[reject]` The plan points to `deferred` while the list is empty — about the plan only; the list is filled now.
    - `[low]` `[reject]` The slow check runs only with a switch — about the plan only; the outcomes now say it.
  - Intent Alignment Auditor
    - `[medium]` `[defer]` Slow pointer travel is not covered — same entry as the Blind Hunter's.
    - `[low]` `[reject]` The label has no day — the item does not name it, and the card would need a clock or a new prop; documented.
    - `[low]` `[reject]` "Last, First" author — same as the Blind Hunter's.
    - `[low]` `[defer]` "20h" could be "1 day ago" in the app — same entry as the Blind Hunter's.
    - `[low]` `[reject]` The plan cites the wrong jj function for a duplicate with a destination — about the plan only; corrected.
    - `[false]` `[reject]` No `## Auto Run Result` yet — it is written at the end, as the workflow orders.
    - `[medium]` `[defer]` No test stays in the repo — same as the Verification Gap's.

## Verification

**Commands** (`W` = the scratchpad, scripts not kept in the repo: it has no JS test harness; `DS` = `_bmad-output/implementation-artifacts/design_system`):
- `deno run -A W/ds_run.ts DS drop.witness.js /ui_kits/desktop/index.html` -- expected: `all passed`; red on the baseline's files
- `deno run -A W/ds_run.ts DS label.witness.js /blank` -- expected: `all passed`; red on the baseline's files
- Story 14.56's `components.witness.js`, `kit.witness.js` and `adherence.mjs` -- expected: `all passed`, with the new label
- `bundle_check.js` in the same Chrome -- expected: `differing 0, stale hashes 0`
- `node --check DS/_ds_bundle.js` and `jq empty DS/_adherence.oxlintrc.json` -- expected: no output
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` and `flutter test test/design` in `packages/zanshin_ui` -- expected: pass

**Manual checks:**
- The kit with the drop menu open on a lower row, looked at as a screenshot in Night and Paper

**Witnesses** (headless Chrome on the kit page and on the bundle; each seen failing first):
- `drop.witness.js`, 35 checks, driven by the browser's own mouse events. On the baseline 25 red. The row: `merge: the row under the pointer is on: got ["Move here"], want ["New merge change"]`, and the same for "Duplicate here", "Insert after", "Insert before", "Squash into this change", "Into a new change after" and "… before"; `Insert after: the toast: got "Moved tnrkslqw/1 onto srkvzmop", want "Inserted tnrkslqw/1 after srkvzmop"`; `only: its child keeps the old parent: got ["plkmnvxo"], want ["xyzrmwpo"]`; `back on the card: the highlighted row runs: got false, want true`.
- The same file with only the row fixed: `merge: the empty @ it names stays: got false, want true`, then `TypeError: Cannot destructure property 'id' of 'undefined'` in `ZKInspector`. With that fixed too: `merge of two others: the inspector goes to the new change: got [], want ["srkvzmop","mrplxqwv"]`; `duplicate: a commit of now: got false, want true`; `duplicate of a tagged change: the copy is mutable: got true, want false`; `… each tag stays at one change: got ["v1.0.0","v1"], want []`; `duplicate of a merge: one parent, so no merge flag: got true, want false`.
- `duplicate: a copy without /n` was red on the baseline (no copy at all) and green once the row ran: the old code cleared the offset already.
- `label.witness.js`, 17 checks, 14 red on the baseline: `author and date: got "Immutable, feat: swipe gestures, kxwsnptm", want "Immutable, feat: swipe gestures, kxwsnptm, Ralph, 40 minutes ago"`; `flags: got "no description, kxwsnptm/1", want "no description, kxwsnptm/1, 40 minutes ago, empty, conflict, merge, divergent"`; `root: got "no description, zzzzzzzz", want "root(), zzzzzzzz"`; `a hidden commit's card still shows: got [true,true], want [false,true]`.
- Added in the review, red before its patches: `a merge moved: one parent, so no merge flag: got [true,true], want [false,false]`; `before a merge: …: got [[false,false],[true,true]], want [[true,true],[false,false]]`; `after, across a gap: the child goes on top of it: got ["kxwsnptm","potwkszn"], want ["tnrkslqw/1","potwkszn"]`; `a file after, across a gap: got [2,true,"potwkszn"], want [2,false,"potwkszn"]`; `merge while describing: the merge opens without the form: got [2,true], want [2,false]`; in `label.witness.js` `the working copy of a workspace without a name: got "Working copy of undefined, …"`.
- Added in the review and green at once, since they guard what already held: a closed inspector stays closed after a merge; what a copy keeps (author, conflict, files, description).
- `adherence.mjs`: `<ChangeCard> refuses hidden`.
- `bundle_check.js`: 2 blocks `DIFFERS`, 2 `STALE HASH` before the bundle was compiled again.

**Outcomes** (after the review's patches):
- `drop.witness.js` all passed (46) in Night and in Paper; `label.witness.js` (18), `components.witness.js` (19) and `kit.witness.js` (103, with three more label checks) all passed; `adherence.mjs` all passed; no console error in any of them. `drop.witness.js` goes from the card to the row in one mouse step; its step with a slow pointer fails (see `deferred`) and is switched off.
- `bundle_check.js`: `blocks 77, differing 0, stale hashes 0`; `node --check` and `jq empty` without output.
- `ds_manifest_parity_test.dart` (1) and `zanshin_ui` `test/design` (81): all passed.
- Screenshots of the open menu in Night and Paper: the row under the pointer is highlighted, the command line above shows its `jj new srkvzmop ovknlmro`.
- No Rust or Dart file changed, so no clippy, format or analyze run. The full gate was not run (gate rule).

## Auto Run Result

Status: built

**Items:**
1. Fixed (`71337fdfb67af85408ade1bcfed0f24d91072ec0`): the UI kit's drop menu runs the row the pointer is on. "New merge change" keeps an empty @ that the merge has as a parent, so the inspector and Push work; "Duplicate here" on the divergent change gives a copy without `/n`.
2. Fixed (`71337fdfb67af85408ade1bcfed0f24d91072ec0`): `ChangeCard`'s label goes on after the id with author, the date in words, empty, conflict, merge, and divergent or hidden, and says `root()` on the root card. The day the app adds after the date ("Today") is left out, because the card gets only the short date.

**Files changed** (under `_bmad-output/implementation-artifacts/design_system/`):
- `ui_kits/desktop/app.jsx`: the chosen row lives in the drag; the merge, duplicate and insert-after rows; the merge flag comes from the number of parents.
- `components/graph/ChangeCard.jsx`, `.d.ts`, `.prompt.md`: the label and the new prop `hidden`.
- `_adherence.oxlintrc.json`: accepts `hidden`.
- `readme.md`: the Sync entry. `_ds_bundle.js`: two blocks compiled again, with their hashes.

**Review:** four lenses, 33 findings. Patched: 3 medium entries (children behind a gap, the merge flag, checks for what a copy keeps) and 5 low ones (the reason for the missing day, "Working copy of undefined", the notes on `hidden`, the describe form after a merge, a check for the closed inspector). Deferred: 6 entries in the frontmatter, all older than this run; a seventh, that no test stays in the repo, is in Story 14.56's plan already. Rejected, 9 findings: the "Last, First" author (three times: no sample has it, and it needs a name parser), ↑ and ↓ in the kit's menu (a new key handler, older than this run), the day in the label (needs a clock or a new prop), and four about this plan file only.

**Follow-up review:** not recommended. Three medium entries were patched, which would ask for one, but no unverified risk is left to name: both code patches have checks that were seen red, and the third is the checks themselves.

**Verification:** see Verification above; every targeted check passed. The full gate is the loop's.

**Residual risks:**
- A slow pointer still closes the kit's drop menu in the 8px before it (deferred, medium).
- The checks that drive the kit are scratch files, so nothing in the repo notices if the row or the label breaks again (Story 14.56's entry).
- The design system on claude.ai is unchanged until Ralph publishes it.
