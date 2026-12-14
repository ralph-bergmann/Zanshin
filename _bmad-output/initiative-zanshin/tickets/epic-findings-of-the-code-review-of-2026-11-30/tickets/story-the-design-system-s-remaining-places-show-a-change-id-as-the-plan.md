---
title: 'The design system''s remaining places show a change id as the app does, and its bundle matches its sources'
type: bugfix
ticket: '56'
created: '2026-12-13'
status: done
baseline_revision: 'eda8f2a1b46b38e86be1fe57ef338673adae53f1'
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
      The UI kit's drop menu always runs its first row, whatever row the pointer is on.
    evidence: |-
      Seen in headless Chrome, on the baseline too: an empty @ dropped on srkvzmop with "New merge change" chosen gives the toast "Moved ovknlmro onto srkvzmop".
      DropMenu's onActive sets the row only in React state (setDropSel); beginDrag's own variable d keeps sel 0, and the next pointermove and the pointerup use d.
      With it fixed, two rows become reachable that nothing has exercised yet. "New merge change" must not drop an empty @ that the merge names as a parent
      (call dropEmptyWc with the merge in the list, as newChange does), or the inspector and Push fail on the unknown parent. "Duplicate here" on the divergent change must give a copy without /n (the code is there, untested).
    location: >-
      _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx, beginDrag and applyDrop
    severity: medium
    resolved: >-
      2026-12-13 — fixed (plan-14-56-closing-run, commit 71337fdf): the drop menu runs the row the pointer is on; a new
      merge keeps an empty @ it has as a parent, and a duplicate of the divergent change has no /n.
  - summary: >-
      No test of the gate fails when a source hash in the design system's bundle is stale.
    evidence: |-
      ds_parity_test.dart opens _ds_bundle.js only for icon markup; bundle_check.js checks hashes and code, but only when someone runs it in a browser page.
      That is how 13 hashes went stale before. A Dart test beside ds_parity_test.dart can compare the first 12 hex digits of each file's sha256 with the header; a stale hash also shows a block that was not compiled again.
      It would make every design-system edit that skips the bundle fail the gate, so it changes how such edits are made.
    location: >-
      packages/zanshin_ui/test/design/ds_parity_test.dart
    severity: medium
    resolved: >-
      2026-12-14 — fixed (Story 14.104, commit 5be655bc): ds_bundle_test.dart compares the bundle's hashes and blocks with
      the sources.
  - summary: >-
      No test of the gate compares the design system's adherence list with the typings.
    evidence: |-
      Nothing in the repo reads _adherence.oxlintrc.json, so a prop added to a .d.ts and not to the list is refused by the lint without anyone noticing, as the four props of this story were.
    location: >-
      _bmad-output/implementation-artifacts/design_system/_adherence.oxlintrc.json
    severity: low
    resolved: >-
      2026-12-14 — no test needed any more (Story 14.104, commit 5be655bc): nothing used the adherence list, so it was
      deleted.
  - summary: >-
      The checks that render the design system's components and UI kit are not kept in the repo.
    evidence: |-
      This run's runner and witnesses (headless Chrome on the bundle and the kit page) are scratch files, as the repo has no JavaScript test harness.
      bundle_check.js proves only that the bundle equals its sources, so a later edit that drops a prefix or /n again passes everything.
      They could live beside bundle_check.js in .claude/skills/design-artifacts/.
    location: >-
      .claude/skills/design-artifacts/
    severity: medium
    resolved: >-
      2026-12-14 — fixed (Story 14.104, commit 5be655bc): the checks are render_check.js in that folder, run by hand.
  - summary: >-
      The design system's ChangeCard label says less than the app's card: no author, date or flags, and "no description" on the root card.
    evidence: |-
      graphCardLabel goes on after the id with author, spoken date, empty, conflict, merge, and hidden or divergent, and says root() for the root commit.
      ChangeCard's label stops after the id. The story asked only for the id; the rest was missing before.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/graph/ChangeCard.jsx, aria-label
    severity: low
    resolved: >-
      2026-12-13 — fixed (plan-14-56-closing-run, commit 71337fdf): the label goes on with author, date in words, empty,
      conflict, merge, and divergent or hidden; the root card says root().
---

<intent-contract>

## Intent

**Traces:** R16

**Problem:** The design system's `Menu`, `PushDialog` and UI kit show a change id without its real unique prefix and without jj's `/n`, or cut it themselves, and `ChangeCard`'s spoken label leaves the id out. So the reference shows less than the app. The adherence list refuses four props the typings declare, and the bundle must match its sources.

**Approach:** Every one of these places draws the id with `ChangeId`; text that cannot hold a component (the spoken label, tooltips) takes the same characters from the new `ChangeId.text`. The kit's sample data gets each change's shortest unique prefix, recomputed after each operation, and one divergent change. Typings, guides, cards, the adherence list, the readme's Sync section and `_ds_bundle.js` follow.

## Boundaries & Constraints

**Always:** A jj command shown as text (`jj describe -r …`) keeps its plain id; it is no change id display. Only the files in the repo change (`_bmad-output/implementation-artifacts/design_system/`); publishing to claude.ai is Ralph's. Without the new props `Menu` and `PushDialog` render as before. The plan lists each bundled block whose code was outdated, not only its hash.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** The Flutter app, which is correct in all these places; a build tool for the bundle.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: mechanical, well under 100 hand-written lines of code in one family of files; the bundle blocks are compiled output.

- **R16, bundled code and hashes, counted again before the change:** `bundle_check.js` over all 77 source files (68 components, 9 kit files) at `eda8f2a1`: differing 0, stale hashes 0, every source has a block and a hash. So no block's code and no hash is outdated today; the ticket's 13 stale hashes of 2026-12-07 are gone. Commit `23393b93` (2026-12-10) recompiled the blocks whose **code** was outdated: `components/content/DiffView.jsx`, `components/settings/SettingsPage.jsx`, and the kit's `app.jsx`, `chrome.jsx`, `dialogs.jsx`, `graph.jsx`, `inspector.jsx` and `layout.js`. Story 14.89 (`1b730603`) then set every stale hash. What is left for this run: keep both true for the files it changes.
- `PushDialog` names commits in five places, and one ref can move from `tnrkslqw/1` to `tnrkslqw`, so a lookup by id cannot carry `/n`. Each place takes a string as before, or `{ id, prefix, offset }`.
- The app keeps the name a commit had before the verb when the verb hides it (`graph_toasts_test.dart`: "keeps its name too, not the /n of a hidden commit"); the kit's toasts do the same.
- **The kit's Push dialog stood behind the graph:** since the dialog became the content of a window, the kit has shown it in the page flow, so the graph and the minimap covered every id in it. The ticket asks for no cut-off id in the kit, so Push now opens in a `Window` in the kit's window layer, beside Settings and Projects: its own key window, ⌘W closes it alone, the graph stays usable. (The first version used the old sheet, `scrim`; the review pointed out that the design system retired it.)
- Other sample data can stand in for `data.js` (the preview film's `data-tidewatch.js`) and brings no prefixes, so the kit works them out when it starts, too.
- The divergent change of the sample is `tnrkslqw/1` (bookmark `exp/riverpod-3`). Its other commit is not in the sample, because the kit finds a change by its id.
- The bundled blocks this run compiled again: `ChangeId`, `ChangeCard`, `Menu`, `PushDialog`, and the kit's `app`, `chrome`, `data`, `graph`, `inspector`, `search`.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 33 findings — high 0, medium 6, low 18, false 9, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[patch]` The sample's `/n` never moves after an edit — the kit gives no change a new commit on a rewrite, so it has nothing to count again; listed under the kit's "Deliberate simplifications".
    - `[low]` `[reject]` The kit's commands name the divergent change by its plain id, which jj refuses — true, but the ticket says a command keeps its plain id; the kit's `README.md` now says so.
    - `[low]` `[patch]` The Sync entry says the kit never cuts an id by hand — commands still do; the entry and `ChangeId.prompt.md` name that exception.
    - `[low]` `[patch]` An id copied with `/1` finds nothing in the kit's search — `suggest` matched the plain id only; it now matches the characters `ChangeId` shows.
    - `[low]` `[defer]` `ChangeCard`'s label has no author, date or flags — missing before this change and not asked for; the guide's "the id last" was wrong for the app and is corrected.
    - `[low]` `[defer]` The root card is spoken as "no description" — it was before; same entry as the one above.
    - `[false]` `[reject]` The card menu's spoken name has no id — the app's card menu has none either (`graph_card_menu.dart`: `strings.cardActions`), and the ticket asks for the card's label only.
    - `[false]` `[reject]` The inspector can crash on an unknown parent — every parent in the sample is a change of it, and the one operation that would leave such a parent ("New merge change" with an empty @) cannot run: the drop menu always runs its first row, seen on the baseline too. Recorded with that deferred bug.
    - `[low]` `[patch]` Two missing spaces in `inspector.jsx` — added.
    - `[low]` `[patch]` A rewritten comment keeps a story number — removed.
    - `[medium]` `[defer]` No check stays in the repo — true, and so before; three deferred entries (hashes, adherence list, rendering checks).
    - `[low]` `[reject]` The sample cards disagree on which change is divergent — each card is a sample of its own, nobody reads them as one repository, and one shared sample would mean changing cards this story does not touch.
    - `[medium]` `[patch]` The kit's Push shows the retired modal sheet — `PushDialog.prompt.md` says "A window, not a sheet"; it now opens in a `Window` in the kit's window layer.
    - `[low]` `[patch]` The stack list's eight characters, the inspector's weight and escaped quotes in the bundle are not documented — the stack list is now in the Sync entry; the weight is `ChangeId`'s own, and the escapes are what the compiler writes.
  - Edge Case Hunter
    - `[false]` `[reject]` A merge with an empty @ crashes the inspector — not reachable, see the Blind Hunter's row on the unknown parent.
    - `[false]` `[reject]` Push then fails on that merge's first parent — same.
    - `[low]` `[patch]` The divergent change keeps `/1` after describe, squash, split or rebase — documented, see the Blind Hunter's first row.
  - Verification Gap
    - `[medium]` `[defer]` No gate test fails on a stale source hash — filed evidence; missing before this change.
    - `[low]` `[defer]` No gate test compares the adherence list with the typings — filed evidence; missing before this change.
    - `[medium]` `[defer]` The rendering witnesses are scratch files — filed evidence; the repo has no JavaScript harness.
    - `[low]` `[patch]` The kit witness cannot see a lost prefix in peek, search, card menu, drag ghost and toast — it now repeats the five with `uwqmpnrk`, whose prefix is 1.
    - `[low]` `[defer]` Nothing checks that a duplicate of the divergent change loses its `/n` — "Duplicate here" cannot run in the kit; recorded with the drop menu.
    - `[medium]` `[patch]` The preview film's data brings no prefix, so the inspector's ids lost their bold part — `app.jsx` works the prefixes out when the kit starts.
    - `[low]` `[reject]` The plan's first command names `/styles.css` as the page — about the plan only; corrected to `/blank`.
    - `[low]` `[patch]` The two missing spaces in `inspector.jsx` — added.
  - Intent Alignment Auditor
    - `[false]` `[reject]` Specimen cards and guidelines use the default prefix — they show a component on its own with no repository behind it, so there is no real prefix they could miss; the ticket's check names components and kit rows.
    - `[false]` `[reject]` Most rows of the push cards are plain strings — same, and they show that the plain id still works.
    - `[low]` `[defer]` The label does not go on as the app's does — same entry as the Blind Hunter's.
    - `[false]` `[reject]` The adherence list has no rule for `Menu` or `PushDialog` — without a rule the lint refuses no prop of theirs.
    - `[low]` `[patch]` Nothing mentions the fixed offset — documented, see above.
    - `[medium]` `[defer]` None of the tests is in the diff — same entry as the Verification Gap's.
    - `[false]` `[reject]` The Night push card was only checked by script — it was looked at in this pass, and so was the *Graph* card.
    - `[false]` `[reject]` Three things go past the literal text (`ChangeId.text`, the push sheet, the copied `/n`) — each serves a requirement (the label and tooltips, no cut-off id, the id with its offset); the sheet is now a window.

## Verification

**Commands** (`W` = the scratchpad, scripts not kept in the repo: it has no JS test harness; `DS` = `_bmad-output/implementation-artifacts/design_system`):
- `deno run -A W/ds_run.ts DS components.witness.js /blank` -- expected: `all passed`; red on the baseline's files
- `deno run -A W/ds_run.ts DS kit.witness.js /ui_kits/desktop/index.html` -- expected: `all passed`; red on the baseline's files
- `node W/adherence.mjs DS` -- expected: `all passed`; red on the baseline's list
- `bundle_check.js` on the preview page -- expected: `differing 0, stale hashes 0`
- `node --check DS/_ds_bundle.js` and `jq empty DS/_adherence.oxlintrc.json` -- expected: no output
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` and `flutter test test/design` in `packages/zanshin_ui` -- expected: pass

**Manual checks:**
- The UI kit and the cards *Card menu*, *Push dialog* (Night and Paper) and *Graph* in a browser, in Night and Paper: no cut-off id, no console error

**Witnesses** (headless Chrome on the real bundle and the kit page; each seen failing on the files of `eda8f2a1`):
- `components.witness.js`, 19 checks, 16 of them red. `Menu: prefix and /n: got ["*tn*rkslqw"], want ["*t*nrkslqw*/1*"]` (the stars mark bold); `Menu: prefix is no attribute: got true, want false`; `Push: from and to`, `the refused commit`, `the change and its refusal`, `without refusedAt …`, `the change's refusedAt`, `per remote`: `id.slice is not a function`, so nothing drawn; `Card label: the id with /n: got "fix: a", want "fix: a, xsytzwlp/1"` and seven more labels. Green on both: `Menu` and `PushDialog` without the new props, and the push command.
- `kit.witness.js`, 100 checks; on the baseline 50 red, 39 green, the rest not reached. `data: one divergent change: got [], want ["tnrkslqw/1"]`; `data: every change has its shortest unique prefix`: all 33 ids lacked one; `peek`, `card menu`, `drag ghost`, `search`, `push`, `toast`: `got "*tn*rkslqw", want "*tn*rkslqw*/1*"`; `stack list kzrmqvnt: got "*kz*rmqv", want "*kz*rmqvnt"`; `Bookmarks …`, `Tags …` and `inspector`: no `ChangeId` found; `a prefix grows with a new id: got "*vr*uxwmqv", want "*vruxwmqv*"`; `push: no id is covered`: all 15 ids were covered by the graph. Seen red before the review's patches: `push: a window of its own, the key one: got [false,true,null], want [true,false,"inactive"]`; `push: ⌘W closes it alone: got [true,true,"inactive"]`; `a copied id finds its change`: no row for `tnrkslqw/1`.
- `film.witness.js` (the kit with the preview film's data), 12 checks, 7 of them red without the line in `app.jsx`: `inspector qpvuntsm: got "", want "q"`, `card vruxwmqv: got "vr", want "v"`.
- `adherence.mjs`: `<ChangeCard> refuses onTag`, `<PeekCard> refuses descLines`, `distance`, `actions`.
- `bundle_check.js`: 10 blocks `DIFFERS` and 10 `STALE HASH` after the sources changed, before the bundle was compiled again. On the baseline it was green, see the implementation notes.

**Outcomes:**
- `components.witness.js` all passed (19); `kit.witness.js` all passed (100) in Night and in Paper, with a push run to its end; `film.witness.js` all passed (12); `adherence.mjs` all passed; no console error.
- `bundle_check.js`: `blocks 77, differing 0, stale hashes 0`, again after the review's patches; `node --check` and `jq empty` without output.
- `look.js` (every id against the ancestors that clip it) on the kit with the bookmark list, the inspector and the card menu open, on the kit's Push, and on the four cards: no cut-off id, no console error. Looked at as screenshots: the kit, its Push, *Card menu* and *Push dialog* in Night and Paper, *Graph* (both themes on one page).
- `ds_manifest_parity_test.dart` (1) and `zanshin_ui` `test/design` (81): all passed, again after the patches; `runner_chrome_assets_test.dart` (8): passed before them.
- The full gate was not run (gate rule).

## Auto Run Result

Status: built

**Summary:** Every place of the design system's `Menu`, `PushDialog` and UI kit that shows a change id draws it with `ChangeId`, its unique prefix bold and `/n` where it has one. `ChangeCard`'s spoken label says the id. The kit's sample data has each change's shortest unique prefix, counted again after every operation, and one divergent change (`tnrkslqw/1`). The adherence list accepts the four props, and all 77 bundle blocks and hashes match their sources.

**Files changed** (under `_bmad-output/implementation-artifacts/design_system/`):
- `components/graph/ChangeId.*`: new `ChangeId.text`, the same characters as plain text for labels and tooltips.
- `components/graph/ChangeCard.*`: the label says the id.
- `components/menus/Menu.*`, `card-menu.card.html`: `prefix` and `offset`; the @ menu shows a divergent change.
- `components/push/PushDialog.*`, `push.card.html`, `push-paper.card.html`: an id, or `{ id, prefix, offset }`, in all five places; one row moves from `/1` to `/0`.
- `ui_kits/desktop/` `data.js`, `app.jsx`, `chrome.jsx`, `graph.jsx`, `inspector.jsx`, `search.jsx`, `kit.css`, `README.md`: ids through `ChangeId`, prefixes and the divergent change in the data, Push in a window of its own.
- `_adherence.oxlintrc.json`: `onTag`, `descLines`, `distance`, `actions`.
- `readme.md`: the Sync entry. `_ds_bundle.js`: ten blocks compiled again, with their hashes.

**Does not reproduce:** the ticket's 13 outdated hashes. At `eda8f2a1` all 77 hashes and blocks matched already. The blocks whose code had been outdated are listed under Implementation Notes; commit `23393b93` had compiled them again.

**Review:** 33 findings from four reviewers, grouped by cause. Patched: 2 medium (Push as a window, prefixes for other sample data) and 7 low (the fixed `/1` documented, the guide's and Sync entry's wording, the search for a copied id, two spaces, a story number, the stack list in the Sync entry, the witness with another prefix). Deferred: 5 entries in the frontmatter. Rejected: 12 findings, each with its reason in the triage log.

**Follow-up review:** not recommended. Two medium entries were patched, which would ask for one, but no unverified risk is left to name: the Push window's opening, key state, ⌘W, Cancel and finished push, and the film's data, each have a check that was seen red or run to its end.

**Verification:** see Verification above; every targeted check passed. The full gate is the loop's.

**Residual risks:**
- The checks that render the components are scratch files, so nothing in the repo notices if a place loses its prefix or `/n` again (deferred).
- The kit's drop menu runs only its first row, before this change too, so "Duplicate here" on the divergent change is written but untested (deferred).
- The design system on claude.ai is unchanged until Ralph publishes it.
