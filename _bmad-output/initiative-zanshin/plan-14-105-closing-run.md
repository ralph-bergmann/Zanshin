---
title: 'Story 14.105 closing run: abandoning @ in the UI kit keeps all its parents'
type: bugfix
ticket: ''
created: '2026-12-14'
status: built
baseline_revision: '6760b7abd5a2e66f3a7b5e28016b3cf53ad9b40f'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/design-artifacts/SKILL.md
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** One item Story 14.105 deferred. In the design system's UI kit, abandoning @ puts the new @ on the first direct parent only. An abandoned merge loses its other parents, and an @ whose parents are behind a gap gets none.

**Approach:** Behave like the CLI (decided by Ralph, 2026-10-23): the new, empty @ goes on all parents of the abandoned one, the ones behind a gap included, as `squashInto` already does for a squashed @. Bring `_ds_bundle.js` in step, add a Sync entry to `readme.md`, and check both cases in `render_check.js`.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); any other change of the kit.

</intent-contract>

## Implementation Notes

Oneshot: one line in the kit, one block and one hash in the bundle, a few render checks and a Sync entry.

- Item 1 verified real. `abandon` in `ui_kits/desktop/app.jsx` builds the new @ with `c.parents.slice(0, 1)` and `blank` gives it `gapParents: []`.
- jj at v0.48.0: for an abandoned working-copy commit `update_wc_commits` (`lib/src/repo.rs`) writes a new commit on `new_commit_ids`, all parents the abandoned commit is mapped to.
- The fix is the line `squashInto` already has for a squashed @: `blank` on `c.parents`, with `c.gapParents`. `blank` keeps its signature.
- The new checks reach both cases through the card menu: Edit on the merge `kxwsnptm` (two direct parents) and on `srkvzmop` (two parents behind a gap), then Abandon. The inspector of the new @ names the parents.
- Files: `ui_kits/desktop/app.jsx`, `_ds_bundle.js` and `readme.md` of the design system; `render_check.js` and `SKILL.md` (the number of checks) of the skill `design-artifacts`.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 14, false 5, maybe-false 0
- findings:
  - Blind hunter:
    - `[false]` `[reject]` The new @ with several parents behind a gap is not shown as a merge — two edges behind a gap can come from one real parent (the app's "hidden merge", `graph_gaps.dart`), and the app's card counts real parents (`parentCountOf`). The sample's `srkvzmop` carries no merge flag for the same reason.
    - `[low]` `[patch]` The checks do not see whether a parent behind a gap stays behind it — the inspector lists both kinds alike. The check now compares the number of gaps in the top bar before and after.
    - `[low]` `[patch]` The merge flag of the new @ is not checked — the check compares the whole spoken label now, "merge" included.
    - `[low]` `[patch]` The children of the abandoned @ are not checked — the merge's child `srkvzmop` gets both parents for the one, which the number of gaps shows (one more).
    - `[low]` `[patch]` The check of the new, empty @ is weaker than the one for a squash — it compares the whole label now.
    - `[low]` `[reject]` The kit does not say which bookmarks went with the change — true, but the run's intent is the parents only, "nothing else". The bookmarks do go, as in jj.
    - `[low]` `[patch]` An @ with one direct parent has no check — `plkmnvxo` added.
    - `[low]` `[reject]` The line is the same as in `squashInto` — true; a helper for one line would also change Story 14.105's code, which the item does not need.
    - `[low]` `[reject]` `blank` leaves out the parents behind a gap unless the caller adds them — true; another signature touches callers this item does not need.
    - `[low]` `[patch]` The Sync entry leaves out that an @ with all parents behind a gap got none — added.
  - Edge case hunter:
    - `[low]` `[reject]` An abandoned @ whose parents lie below the sample (`endBelow`, only `wqnwkozp`) gives a new @ without the end stub — real and older. It takes turning two settings off, then Edit and Abandon on the sample's oldest change, and `lift` drops the stub for its children too, so the fix is more than this line.
  - Verification gaps:
    - `[low]` `[patch]` Parents behind a gap turned into direct ones would go unnoticed — the same gap as the blind hunter's second finding, the same check.
    - `[false]` `[reject]` The plan has no witnesses and no result yet — about the plan file; both are written at Finalize.
  - Intent alignment:
    - `[false]` `[reject]` The expected parents are not compared with jj in a run — the kit never calls jj, so there is nothing to run against it; the rule was read at v0.48.0 (`update_wc_commits`).
    - `[false]` `[reject]` Two of the three assertions per case pass on the old code, and the diff shows no red run — the red runs are recorded below; the first assertions only set the case up.
    - `[low]` `[patch]` The inspector's list does not tell direct parents from ones behind a gap — the same gap as above, the same check.
    - `[low]` `[reject]` An @ with a direct parent and one behind a gap is not checked — no sample change has both, and the two lists are taken over independently.
    - `[low]` `[reject]` The inspector's Abandon button is not checked — it calls the same function as the card menu.
    - `[false]` `[reject]` The gate does not run the render checks — `SKILL.md` says so; it is how they are meant to be used.

## Verification

**Commands:**
- `flutter test test/design` in `packages/zanshin_ui` -- expected: pass, `ds_bundle_test.dart` included
- `node --check .claude/skills/design-artifacts/render_check.js` -- expected: no output

**Manual checks:**
- `render_check.js` in the Browser pane: the new checks fail by name on the old kit; with the change the last line reads `render checks: N passed, 0 failed`
- `bundle_check.js` in the same page: the last line reads `differing 0, stale hashes 0`

**Witnesses** (checks of `render_check.js`, run in the Browser pane). Seen before the change (241 passed, 2 failed) and again with the final checks and the change taken back for one run (245 passed, 4 failed):

- `abandon @ kxwsnptm: on all its parents`: got ["jqntwrpx"], want ["jqntwrpx","vtxnbqrs"]
- `abandon @ srkvzmop: on all its parents`: got [], want ["kxwsnptm","potwkszn"]

Seen in the second run only, as the review added them:

- `abandon @ kxwsnptm: a new, empty one takes its place`: got "Working copy, no description, id, Ralph, now, empty", want "…, empty, merge"
- `abandon @ srkvzmop: a parent behind a gap stays behind it`: got -2, want 0

The other new checks pass with and without the change. They set the cases up, hold the case of one direct parent (`plkmnvxo`), and hold that the merge's child gets both parents.

**Results:**

- `render_check.js` with the change: `render checks: 249 passed, 0 failed` (237 before this run). `app.jsx` was put back after the last red run and has the same sha256 as in this green run.
- `bundle_check.js`: `blocks 77, differing 0, stale hashes 0`, the block of `app.jsx` identical
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed; `ds_bundle_test.dart` alone: 2 passed
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart`: 1 passed
- `node --check .claude/skills/design-artifacts/render_check.js`: no output
- Not run, by the gate rule: the full gate. No Rust and no Dart file changed, so there was nothing to analyze or format.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`61968201ba48ac08a0ff8578d96dd8d3d205888d`): abandoning @ in the UI kit puts the new @ on all parents of the abandoned one, the ones behind a gap included.

**Summary:** The fault was there as described. `abandon` now builds the new @ as `squashInto` does for a squashed @, which is what jj v0.48.0 does.

**Files changed** (below `_bmad-output/implementation-artifacts/design_system/` unless the path says otherwise):
- `ui_kits/desktop/app.jsx` -- `abandon` takes over both lists of parents.
- `_ds_bundle.js` -- the same change in the kit's block, and its source hash.
- `readme.md` -- a Sync entry.
- `.claude/skills/design-artifacts/render_check.js` -- 12 new checks: an abandoned @ with one direct parent, with two, and with two behind a gap.
- `.claude/skills/design-artifacts/SKILL.md` -- the number of checks, 249.

**Review:** four lenses, 19 findings. Eight were patched: seven in the checks, one in the Sync entry. Nothing was deferred. Eleven were rejected, each with its reason in the Review Triage Log: the merge flag for parents behind a gap, the unnamed bookmarks, the line shared with `squashInto`, `blank`'s signature, the end stub, the plan's state at review time, no run against jj, the assertions that pass either way, an @ with both kinds of parents, the inspector's button, and the render checks outside the gate. Follow-up review recommended: false (patched entries: high 0, medium 0, low 6).

**Residual risk:** The gate does not run the render checks; somebody has to run them after a change of the kit. Abandoning the sample's oldest change, once it is made mutable in the Settings, still gives an @ without the stub that points below the sample. Nothing is published to claude.ai; that is Ralph's.
