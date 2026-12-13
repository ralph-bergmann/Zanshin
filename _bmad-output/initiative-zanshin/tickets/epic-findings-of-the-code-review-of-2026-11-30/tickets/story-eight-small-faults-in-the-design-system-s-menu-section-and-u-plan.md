---
title: 'The design system''s menu section says what the app''s menus do, and six small faults of the UI kit are gone'
type: bugfix
ticket: '105'
created: '2026-12-13'
status: built
baseline_revision: 'fcdebb40c6b28e654b62258235b020dd7af835dc'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      In the design system's UI kit, abandoning @ puts the new @ on the first direct parent only: an abandoned merge loses its
      other parents, and an @ whose parents are behind a gap gets none.
    evidence: |-
      `abandon` builds the new @ with `c.parents.slice(0, 1)` and leaves out `gapParents`. jj makes the new commit on all
      parents of the abandoned one. `squashInto` does it right since Story 14.105. The fault is older than that story; read in
      the code, not run.
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx, `abandon`
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-105-closing-run, commit 61968201): the new @ stands on all parents of the abandoned
      change, also those behind a gap.
---

<intent-contract>

## Intent

**Traces:** R16

**Problem:** The design system's menu section leaves out two items and most of the cases in which the graph's items are grey. The UI kit differs from jj and from the app in seven places: the drop menu closes on the way to it, a squash loses bookmarks and a description, "Insert after" and a split leave children behind a gap on the old parent, an empty @ with a bookmark goes, a merge without changes is not marked empty, and three dates say "20h".

**Approach:** Correct the text of the menu section against `app/lib/src/app/menu/app_menu_model.dart`. Correct the kit's `app.jsx`, `graph.jsx`, `inspector.jsx` and `data.js`, each change after a check in `.claude/skills/design-artifacts/render_check.js` that failed without it. Bring `_ds_bundle.js` in step, and add an entry to the readme's Sync section.

## Boundaries & Constraints

**Always:** The app does not change. A drop menu closes when the pointer leaves card, gap and menu. An empty @ without description, bookmark and children still goes. Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only. jj's behaviour is read at v0.48.0.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Other behaviour of jj the kit does not imitate; publishing to claude.ai (Ralph's).

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: about 20 lines in the kit and up to 80 in one script of checks, plus a few lines of text; the bundle blocks are compiled output.

**The menu section against the app's menu model** (requirements 1 to 3):

| Item | The app | The section before |
|---|---|---|
| Change › Absorb into Ancestors | between Squash into Parent and Revert | missing |
| View › Reload ⌘R | after Show Minimap; grey without a project and while a sheet shows in the project window, whatever window is key | missing |
| Change and Go items; View's Free, Compact, Detailed Cards, Group Stacks, Show Minimap | grey while another window or none is key, a sheet shows in the project window, an action runs, the working copy is stale or the graph did not load (`_MenuState.projectKey`, `AppMenuModel._ready`) | only the key window |
| Change › Describe… | always grey, it has no action yet | an item like the others |
| Change › Edit and Revert | grey while the target is @ | not said |
| Change's target | the selected change, else @ | not said |
| Change › Fetch and Push… | also grey without a remote and while a fetch or push runs (`SyncModel.canFetch`, `canPush`) | not said |
| Go › Selection | grey without a selected change | the same |
| Go › Parent, Child | the selected change's first parent and first child; grey without one | not said |
| Go › Working Copy (@) | grey while the graph does not show @ | not said |
| View › Edit Configurations… | never grey | the same |

Added after the review, for the rest of the section:

| Item | The app | The section before |
|---|---|---|
| Change's items without a selection | grey while the graph does not show @ (`actionTarget` is null) | not said |
| Go › Parent, Child | also grey while that change is folded into a stack (`_goTargets`) | not said |
| Edit › Undo, Redo | grey in the same cases as the Change items (`canUndoRedo`) | only the key window |
| Edit › Find | grey without a ready graph; while Projects is key its own search, grey while a sheet shows there (`_find`) | not said |
| File › Open Recent | grey without a recent project and while a sheet shows in the project window (`_openRecent`) | not said |
| File › Project Settings… | grey without a project | not said |
| Help › Zanshin Help | always grey, it has no action yet | an item like the others |

**What jj and the app do** where the kit differs:

- Gap: the app keeps the target while the pointer is in the menu's rectangle grown by the gap (`_resolveDropTarget` in `graph_canvas.dart`), and a release there runs the highlighted row (`GraphDrag.drop`). The kit gets both.
- Squash: a source that is emptied is abandoned. Its bookmarks go to its parent; the target takes the description that only one of the two has; an abandoned @ is made anew, without description, on the same parents (`squash_commits`, `update_local_bookmarks`, `update_wc_commits`). Dragging all files of a change into another empties it too.
- Empty @: jj keeps a working-copy commit that a local bookmark points to (`maybe_abandon_wc_commit`).

**Decisions:**

- A squashed merge gives its bookmarks to its first parent. jj points the bookmark at every parent and shows it as conflicted; the kit has no conflicted bookmark (marked `shortcut:` in `app.jsx`).
- A pushed bookmark that moves is one change less ahead of its remote. One that was in sync is then "behind", one that was one ahead is "in sync"; both are "diverged" where the squash rewrites the parent they move to.
- The squash of @ and the move of every file of a change go through the same function, since jj does the same in both cases. The toast still says "Moved 2 files into …" for the files, as in the app.
- The kit's gap stays 8 px; the app's is 12 px. The kit takes over the app's rule, not its size.

**Surprise:** the first version of the split check clicked a checkbox under a class the inspector does not have, so it failed with an exception on the old kit. With the selector corrected it failed on the old split code as it should; only then that code was changed.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass
- verdicts: 34 findings — high 0, medium 0, low 30, false 4, maybe-false 0
- findings:
  - Blind hunter:
    - `[low]` `[patch]` An "ahead" bookmark keeps its state and count after a squash — real: `plkmnvxo`'s bookmark still said one ahead on the parent. `squashInto` now counts one back; three checks.
    - `[low]` `[reject]` Pushed bookmarks on other rewritten changes stay "synced" — real, but the kit never does this, in no operation; the ticket excludes jj behaviour the kit does not imitate.
    - `[low]` `[patch]` Of two descriptions the source's is lost without a word — the kit did this before, and the ticket asks only for the case of one description. Now a `shortcut:` comment and a line in the kit's README; the Sync entry names the places instead of claiming all of them.
    - `[low]` `[patch]` Squashing @ while its describe form is open opens the form on the new @ — confirmed by a check that failed. The form now closes when the squashed change is the selected one.
    - `[low]` `[patch]` Moving every file answers "Squashed X into Y" — the app says "Moved … into …" for dragged files in every case (`squashSplitNewVerb` in `graph_toasts.dart`). The toast now does too; toast and selection are checked.
    - `[low]` `[defer]` Abandoning @ keeps only the first direct parent — real and older than this change.
    - `[false]` `[reject]` The gap is 8 px in the kit and 12 px in the app although the comment says "as in the app" — the comment names the rule (the menu's box grown by the gap), which is the same; the size was 8 before and no requirement changes it. Recorded under Decisions.
    - `[low]` `[patch]` `DropMenu.prompt.md` does not mention the gap — one clause added.
    - `[low]` `[patch]` The kit README's simplifications miss the new limits — both added.
    - `[low]` `[patch]` The menu section leaves out when Undo, Redo and Find are grey — added.
    - `[low]` `[patch]` Go › Parent and Child are also grey for a folded stack — added.
    - `[low]` `[patch]` "off to the side, from the gap" assumes a menu below its card — the menu always opens below there (the card is scrolled to y 420 of 1000); the check before it now asserts that placement for the same card.
    - `[low]` `[reject]` `dropEmptyWc` ignores tags and other workspaces — the kit has no workspaces, and its only tags are on an immutable change, so the case cannot be reached; a guard for it would be dead code.
    - `[low]` `[patch]` No check for a squashed merge or for a release beside the menu — the merge has one now. The release beside the menu runs the same two lines as the release in the gap, which is checked.
  - Edge case hunter:
    - `[low]` `[patch]` Squash of @ with its describe form open — the same defect as above, the same fix.
    - `[low]` `[patch]` "ahead" bookmark after a squash — the same defect as above, the same fix. "behind" stays as it is: no sample change has it, and only an earlier squash can make it.
    - `[low]` `[reject]` The target's own synced bookmark does not say "diverged" — the same as the second finding above, excluded by the ticket.
    - `[low]` `[reject]` A source without parents that has a bookmark throws — needs three unusual steps: make the sample's oldest change mutable in the Settings, move a bookmark onto it, squash it. The fix would be a guard for a case nobody meets in the kit.
    - `[low]` `[patch]` The readme claims "every case" but misses two — both cases added, the claim reworded.
  - Verification gaps:
    - `[low]` `[patch]` No check sees a direct child move along — check added for Insert after on `xyzrmwpo`.
    - `[low]` `[patch]` No check sees the source's files arrive — "4 files" is checked after a squash and after moving every file.
    - `[low]` `[patch]` A source whose parent is behind a gap is not checked — check added for `srkvzmop`.
    - `[low]` `[patch]` No check sees where the inspector goes — checked for a squashed @ and for every file moved.
    - `[low]` `[patch]` The way to a menu above its card is not checked — the slow walk now runs for both placements.
    - `[low]` `[patch]` "ahead" bookmark after a squash — the same defect as above, the same fix.
  - Intent alignment:
    - `[low]` `[patch]` Under the wide reading the section still misses grey cases in File, Edit and Help — the ticket's Verify line says "matches the app's menus"; all of them added.
    - `[false]` `[reject]` A release in the gap runs the highlighted row, which the ticket does not state — it is the app's rule (`GraphDrag.drop`), and the ticket says the app is right.
    - `[false]` `[reject]` A squashed @ gets a new id — this is what jj does; requirement 5 asks for jj's behaviour when a squash empties the source.
    - `[low]` `[patch]` The toast after moving every file — the same defect as above, the same fix.
    - `[low]` `[reject]` The Push window's reading of "behind" and "diverged" is not checked — that mapping is older and unchanged.
    - `[low]` `[patch]` A squashed merge's bookmarks and a parent behind a gap are neither mentioned nor checked — both checked; the first is in the README.
    - `[low]` `[reject]` On a card wider than about 304 px the menu closes when the pointer leaves near a corner — the app has the same rule and the same limit; the way from there does not lead straight to the menu.
    - `[low]` `[reject]` The inspector's Squash button, Edit and the merge have no check of their own for requirements 5 and 8 — they call the same functions as the checked paths.
    - `[false]` `[reject]` The render checks are not part of the gate — the skill says so, and the ticket puts them there.

## Verification

**Commands:**
- `flutter test test/design` in `packages/zanshin_ui` -- expected: pass, `ds_bundle_test.dart` included
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- expected: pass
- `cargo make test-app test/app/menu/app_menu_model_test.dart` -- expected: pass; it holds the rules the menu section states
- `node --check .claude/skills/design-artifacts/render_check.js` -- expected: no output

**Manual checks:**
- `render_check.js` in the Browser pane with the new checks and the old kit: the new checks fail by name; with the new kit the last line reads `render checks: N passed, 0 failed`
- `bundle_check.js` in the same page: the last line reads `differing 0, stale hashes 0`
- The kit's empty merge on the card and in the inspector as a screenshot

**Witnesses** (checks of `render_check.js`, run in the Browser pane; 18 failed on the unchanged kit, 206 passed):

- `card label: merge`: got "…, Bob, 30 minutes ago, merge", want "…, 30 minutes ago, empty, merge"
- `card: a merge without files says empty`: got undefined, want "empty"
- `inspector: a merge without files is empty`: got ["Merge"], want ["Empty","Merge"]
- `date: rsyntlvq`, `date: sxmtvqno`, `date: tqwmlnxz`: got "20h", want "1d"
- `slowly to the menu: it is open at its first row`: got null, want "Move here"
- `let go before the menu: the highlighted row runs, as on the card`: got "", want "Moved tnrkslqw/1 onto srkvzmop"
- `squash: the parent gets the bookmark`: got [], want ["exp/riverpod-3 — local only"]
- `squash elsewhere: a pushed bookmark is now behind`: got ["v1 — local only"], want also "fix/ZAN-398_ios-keyboard-safe-area — behind origin"
- `squash into the parent: a pushed bookmark has diverged`: got ["v1 — local only"], want also "fix/ZAN-398_ios-keyboard-safe-area — diverged from origin"
- `squash: the only description stays`: got ["Describe this change…",false], want ["feat(onboarding): swipe gestures + haptic feedback",true]
- `squash of @: a new, empty one takes its place`: got [false,true,"Working copy, wip, …, empty"], want [true,false,"Working copy, no description, …, empty"]
- `squash of @: the parent gets the bookmark`: got false, want true
- `every file moved: the empty source goes, its parent gets the bookmark`: got [true,"no card of its own"], want [false,["exp/riverpod-3 — local only"]]
- `insert after, across a gap: the child goes on top of it`: got ["kxwsnptm","potwkszn"], want ["yorszqnk","potwkszn"]
- `a split, across a gap: the child goes on top of the rest`: got ["kxwsnptm","potwkszn"], want ["xwqoxwqn","potwkszn"] (run with the rest of the kit changed and the split still old: 224 passed, 1 failed)
- `an empty @ with a bookmark stays when @ moves on`: got [true,"no card of its own"], want [true,["exp/riverpod-3 — local only"]]

The other new checks also passed on the old kit. They hold what must not change: the menu closes when the pointer leaves to the side, from the card and from the gap; of two descriptions the target's stays; a squashed @ keeps its parent.

Five more from the review, run before their fix (232 passed, 5 failed):

- `squash elsewhere: a bookmark one ahead is now in sync`: got "… — ahead of origin", want "… — in sync with origin"
- `squash into the parent: a bookmark one ahead has diverged`: got "… — ahead of origin", want "… — diverged from origin"
- `squash of a merge: the first parent gets the bookmark, one less ahead`: got "↑2", want "↑1"
- `squash of @: the inspector follows, its describe form closes`: got [true,true,true], want [true,false,true]
- `every file moved: the toast names the move`: got "Squashed tnrkslqw/1 into mrplxqwv", want "Moved 2 files into mrplxqwv"

The review's other checks close gaps in code that was already right, so they passed at once: the menu above its card, a direct child after Insert after, the files after a squash, a parent behind a gap.

**Results** (after the review's fixes):

- `render_check.js`: `render checks: 237 passed, 0 failed`
- `bundle_check.js`: `blocks 77, differing 0, stale hashes 0`
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart test/app/menu/app_menu_model_test.dart`: 39 passed
- `node --check .claude/skills/design-artifacts/render_check.js`: no output
- Screenshot of the empty merge `kxwsnptm`, Night and Paper: "empty" on the card, "Empty" and "Merge" in the inspector
- Not run, by the gate rule: the full gate. No Rust and no Dart file changed.

## Auto Run Result

Status: built

**Summary:** The design system's menu section names Absorb into Ancestors and Reload ⌘R and says when the items are grey, as the app's menu model has it. The UI kit's drop menu stays open on the way to it. A squash moves the bookmarks to the parent and keeps the only description. Insert after and a split take children behind a gap along. An empty @ with a bookmark stays, a merge without changes is marked empty, and three sample changes say "1d". All eight faults of the ticket were there; none failed to reproduce.

**Files** (below `_bmad-output/implementation-artifacts/design_system/` unless the path says otherwise):

- `readme.md`: the menu section and a Sync entry
- `ui_kits/desktop/app.jsx`: the gap, squash, Insert after, split, empty @
- `ui_kits/desktop/graph.jsx`, `inspector.jsx`: the empty merge
- `ui_kits/desktop/data.js`: the three dates
- `ui_kits/desktop/README.md`: two simplifications of the squash
- `components/menus/DropMenu.prompt.md`: the gap
- `_ds_bundle.js`: four blocks and hashes
- `.claude/skills/design-artifacts/render_check.js`: 39 new checks, 198 to 237
- `.claude/skills/design-artifacts/SKILL.md`: the new number and the longer run time

**Review:** 34 findings from four reviewers: 22 patched (all low), 1 deferred (abandoning @ in the kit), 11 rejected. The triage log has the reason for each rejected one.

**Follow-up review:** not recommended; no patched finding was above low.

**Verification:** 237 render checks passed, the bundle is in step, `flutter test test/design` (83) and the two app tests (39) passed. Details and witnesses are under Verification.

**Residual risks:**

- The render checks are not part of the gate; somebody has to run them after a change of the kit.
- Squashing a change without parents that has a bookmark throws in the kit. It takes three unusual steps to get there.
- Nothing is published to claude.ai; that is Ralph's.
