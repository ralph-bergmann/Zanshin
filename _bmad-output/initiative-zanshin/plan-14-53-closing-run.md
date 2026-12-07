---
title: 'Story 14.53 closing run: the design system''s cards draw a change id with its prefix and /n'
type: bugfix
ticket: ''
created: '2026-12-07'
status: built
baseline_revision: '7cdc5b6d821ddf68534e7faf4e21f18469571b59'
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
deferred: []
---

<intent-contract>

## Intent

**Problem:** Item 1 of Story 14.53's deferrals: the design system's `DragGhost`, `PeekCard` and `StackCard` cut a change id themselves and always make two characters bold, and `ChangeCard` uses `ChangeId` but passes neither `prefix` nor `offset`. So these four cannot show what the app's cards show: the real unique prefix and jj's `/n` of a divergent or hidden change.

**Approach:** All four draw the id with `ChangeId` and take its prefix length and offset as props. `ChangeCard`, `PeekCard` and `DragGhost` name them `prefix` and `offset`, as `ChangeId` does. `StackCard` shows two ids, so it takes `fromPrefix`, `fromOffset`, `toPrefix` and `toOffset`. Without these props each card renders as before. The typings, guides, adherence list, `_ds_bundle.js` blocks (by hand) and the readme's Sync section follow.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Work off only item 1. Design-system changes go to the repo files only; publishing to claude.ai is Ralph's, after the loop (Ralph, 2026-12-02). Story 14.53's finished plan is not resumed or reviewed. `ChangeId` itself stays unchanged.

</intent-contract>

## Implementation Notes

Oneshot: about 40 changed lines, mechanical, in one design-system component family.

- Verified against the current code: the item is real in all four files. The app draws the same four through `ZsChangeId` (`packages/zanshin_ui/lib/src/controls/zs_change_id.dart`): the ghost and the peek with at least 8 characters, a stack's two ids with at least 5, a card with at least 8 or 5.
- `prefix` is also an HTML attribute (a string) in React's typings, so `ChangeCardProps` leaves it out of `React.HTMLAttributes`. Before, `ChangeCard` passed a given `prefix` on to its `div`.
- `StackCard` keeps its outer `.zs-cid` around the two `ChangeId`s and the `‥`, so the range stays one item of the meta line.
- The header hashes of `ChangeCard.jsx` and `PeekCard.jsx` in `_ds_bundle.js` were already out of date, although their blocks matched. All four are now the first 12 hex digits of the file's SHA-256, as the other entries are.
- Left alone, outside the item: the UI kit's own rows that cut an id (`ui_kits/desktop/graph.jsx:70`, `chrome.jsx:128`, `:199`), whose sample data has no prefix or offset; and props that were already missing from the adherence list (`ChangeCard` `onTag`, `PeekCard` `descLines`, `distance`, `actions`).

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 16, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` (edge-case) With `prefix={0}` the peek's id sits below commit, author and date: `ChangeId`'s empty `<b>` sets the baseline. — Measured: 3.7 px too low. `graph.css` now has `.zs-cid b:empty{display:none}`; measured again: level.
  - `[low]` `[reject]` (edge-case) Two divergent cards have the same `data-change`. — Not new, and `{...rest}` comes after `data-change`, so a caller with divergent commits can pass its own. The kit's sample data has none.
  - `[low]` `[reject]` (edge-case) `ChangeCard`'s `aria-label` leaves out the id and `/n`. — The label never held the id; the app's `graphCardLabel` does. A fix in the preview component would cut the id in a second place, and nobody uses the previews with VoiceOver day to day.
  - `[low]` `[reject]` (blind) `ChangeCard`'s `aria-label` never speaks `/n`. — As above.
  - `[low]` `[reject]` (blind) `Menu`'s head draws its id without `prefix` and `offset`. — True, and older than this change. The intent names four components and "nothing else". Listed under residual risks.
  - `[low]` `[reject]` (blind) `PushDialog`'s ids have the same gap. — As for `Menu`.
  - `[false]` `[reject]` (blind) The leftovers are not in `deferred:`. — This run may defer only what needs a decision from Ralph; none does. They are listed under residual risks, now with `Menu`, `PushDialog` and the kit's inspector.
  - `[low]` `[reject]` (blind) The adherence list still misses `onTag`, `descLines`, `distance` and `actions`. — Older than this change and not part of the item ("nothing else"). Listed under residual risks.
  - `[low]` `[patch]` (blind) No preview card shows the new props. — Cards *Graph* (`ChangeCard`, `StackCard`) and *Overlays* (`PeekCard`, `DragGhost`) pass them now.
  - `[low]` `[reject]` (blind) The witness script is not kept in the repo. — The repo has no JS test harness, and one for this script alone is not worth it. The Story 14.20 closing run did the same.
  - `[low]` `[reject]` (blind) A stack card's meta line overflows with a long range and a long date. — It does so without the new props: 238 px in 214 px at width 240. The fix would be the app's date shortening, which the preview component never had.
  - `[low]` `[reject]` (blind) `data-change` does not tell divergent cards apart. — As for the edge-case finding.
  - `[low]` `[patch]` (blind) The typings do not say that `prefix` is 2 by default and 0 when unknown. — Added in all four `.d.ts` files; `DragGhost`'s two props have their own comments.
  - `[low]` `[patch]` (blind) Nothing shows that the ghost's `command` carries the same `/n`. — Card *Overlays* shows `ovknlmro/1` in the chip and in the command. The readme's "Ids." rule already says it.
  - `[low]` `[patch]` (intent-alignment) No committed caller passes the new props. — Same fix as for the preview cards.
  - `[false]` `[reject]` (intent-alignment) The witness runs the bundle, not the `.jsx` files. — The previews load the bundle, so it is what renders. Two lenses compared the four blocks with their sources and found them equal; the hashes match.
  - `[low]` `[reject]` (intent-alignment) The test is not a lasting one. — As for the blind finding.
  - `[false]` `[reject]` (intent-alignment) The witness ignores `<span>`s, so "renders as before" is not shown for the stack card's layout. — Measured in the page: the old and the new markup of the range are both 79.18 × 15.52 px.
  - `[false]` `[reject]` (intent-alignment) `ds_manifest_parity_test.dart` says nothing about the item. — It is a regression check on files this change touches, not a witness.
  - `[low]` `[patch]` (intent-alignment) An unknown prefix is not covered for `StackCard`. — Case added to the witness; red on the old bundle, green on the new one. Two bold characters without a `prefix` stay `ChangeId`'s own default.
  - `[false]` `[reject]` (intent-alignment) The plan has no `## Auto Run Result`. — Written at Finalize, as the workflow orders.

## Verification

**Commands:**
- `node <scratchpad>/cid_witness.mjs _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- expected: `all passed` (red before the change)
- `node --check _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- expected: no output
- `cd app && flutter test test/widgetbook/ds_manifest_parity_test.dart` -- expected: passes

**Checks run:**
- `node <scratchpad>/cid_witness.mjs …/_ds_bundle.js` -- before the change: 16 of 20 failed (the other four are the "as before" cases); after: `all passed (20)`. With the case added in review: 17 of 21 failed on the old bundle, `all passed (21)` on the new one
- `node --check _ds_bundle.js` -- ok; no `</script` or `<!--` in it; `jq empty _adherence.oxlintrc.json` -- ok
- `flutter test test/widgetbook/ds_manifest_parity_test.dart` (app) -- passed, again after the review patches
- `flutter test test/design/ds_parity_test.dart` (packages/zanshin_ui) -- 18 passed
- `design-system-preview`, card *Graph*: the four cards rendered with React 18 and the real CSS, with and without the new props. The ids and `/n` show as in the app, the stack's range keeps its font and line height, no `prefix` or `offset` attribute reaches the DOM, no bundle or console error. After the review patches, cards *Graph* and *Overlays* show the new props. The server was stopped afterwards.
- No Rust or Dart file changed, so no cargo, analyze or format step applies. The full gate was not run (gate rule).

**Witnesses:** the design system has no JS test harness, so the witness is a Node script kept in the scratchpad (`cid_witness.mjs`), as in the Story 14.20 closing run. It runs the whole `_ds_bundle.js` in a VM with a stub `React.createElement` and compares the rendered id with what `ZsChangeId` draws. Seen failing before the change:
- `DragGhost`, `PeekCard`, `ChangeCard: the real prefix and /n`: want `<b>xsyt</b>zwlp<b>/1</b>`, got `<b>xs</b>ytzwlp`
- `DragGhost`, `PeekCard`, `ChangeCard: /0 shows`: want `<b>x</b>sytzwlp<b>/0</b>`, got `<b>xs</b>ytzwlp`
- `DragGhost`, `PeekCard`, `ChangeCard: a prefix longer than 8`: want `<b>xsytzwlpkm</b>`, got `<b>xs</b>ytzwlp`
- `DragGhost`, `PeekCard`, `ChangeCard: unknown prefix, nothing bold`: want `<b></b>xsytzwlp/2`, got `<b>xs</b>ytzwlp`
- `ChangeCard compact: 5 characters`, `ChangeCard @: 5 characters`: want `<b>xsy</b>tz<b>/1</b>`, got `<b>xs</b>ytz`
- `StackCard: each id its own prefix and /n`: want `<b>xsyt</b>z<b>/1</b>‥<b>k</b>zrmq<b>/0</b>`, got `<b>xs</b>ytz‥<b>kz</b>rmq`
- `StackCard: a prefix longer than 5`: want `<b>xs</b>ytz‥<b>kzrmqln</b>`, got `<b>xs</b>ytz‥<b>kz</b>rmq`
- `StackCard: unknown prefix, nothing bold`: want `<b></b>xsytz/1‥<b></b>kzrmq`, got `<b>xs</b>ytz‥<b>kz</b>rmq`
- The baseline with an unknown prefix, measured in the page (`PeekCard prefix={0}`, text bottom of the id against the commit id): without the CSS rule 1257.29 against 1253.55, with it 1253.55 for both

## Auto Run Result

Status: built

**Items:**
1. Fixed (b40338e9017f8b9b9402bf87e8fa205471dc2c3b). The item was real in all four components. `ChangeCard`, `PeekCard` and `DragGhost` take `prefix` and `offset`; `StackCard` takes `fromPrefix`, `fromOffset`, `toPrefix` and `toOffset`. `ChangeId` draws every id.

**Summary:** The design system's four cards can show a change id as the app does: the real unique prefix bold, then a bold `/n` for a divergent or hidden change. Without the new props they render as before. The id also keeps its baseline when the prefix is unknown.

**Files changed** (under `_bmad-output/implementation-artifacts/design_system/`):
- `components/graph/{ChangeCard,StackCard}` and `components/overlays/{DragGhost,PeekCard}`, each `.jsx`, `.d.ts`, `.prompt.md` -- the new props, drawn by `ChangeId`
- `components/graph/graph.css` -- an empty prefix takes no part in the id's layout
- `components/graph/graph.card.html`, `components/overlays/overlays.card.html` -- examples with a prefix and `/n`
- `_ds_bundle.js` -- the four blocks by hand, their source hashes
- `_adherence.oxlintrc.json` -- the new props
- `readme.md` -- a dated Sync line

**Review findings:** 21 findings from four lenses. Four entries patched, all low: the baseline, the preview cards (with the ghost's command), the typings' default, the witness case for `StackCard`. None deferred. 10 low and 5 false findings rejected, with the reasons in the triage log. Patched by verdict: high 0, medium 0, low 4.

**Follow-up review recommended:** false. No high or medium finding was patched.

**Verification:** see "Checks run" and "Witnesses" above. The full gate is left to the story loop.

**Residual risks:**
- Not published to claude.ai; that is Ralph's, after the loop.
- Other places in the design system still show a change id without its real prefix and `/n`, outside this item: `Menu.jsx:102` (the card menu's head), `PushDialog.jsx` (`:124`, `:155`, `:223`, `:225`), and the UI kit's `graph.jsx:70`, `chrome.jsx:128`, `:199` and `inspector.jsx:281`, `:313`. The app draws these places correctly.
- `ChangeCard`'s `aria-label` leaves out the id, which the app's card speaks.
- The adherence list misses four older props: `ChangeCard` `onTag`, `PeekCard` `descLines`, `distance` and `actions`.
