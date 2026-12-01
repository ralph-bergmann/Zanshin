---
title: 'Story 10.55 — Picks under -w: a mode switch clears the picks, the grip strip covers every changed-looking row, context numbers in their side''s hue'
type: feature
ticket: '10-55-picks-under-w-cleared-on-switch-grip-strip-context-numbers'
created: '2026-12-01'
status: built
baseline_revision: 'c0cac71a4656677d8fa97cdd9b0a746c2f4be879'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/_bmad-output/planning-artifacts/epics.md'
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/epic-10-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design/DESIGN-SYSTEM-SYNC.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design/whitespace-picks-study.jsx'
  - '{project-root}/_bmad-output/implementation-artifacts/design/whitespace-picks-data.js'
  - '{project-root}/.claude/skills/design-artifacts/SKILL.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Real app through Marionette on the TWMS-Controller change qrxplumm (parse_test.go), both modes, Paper and Night, compared with design/Whitespace Picks Study.html: needs a console session
    evidence: |-
      The story's real-app witness; an unattended run has no Marionette session.
    severity: medium
  - summary: >-
      Publish the DS to claude.ai (design-artifacts steps A and B) for sync #42: console session
    evidence: |-
      design_system/ holds the tokens, content.css, DiffHunk.prompt.md and "Synced through #42"; the publish needs a console session.
    severity: low
  - summary: >-
      The witness "picking the tied part under -w and splitting gives the same file as picking A and B in the exact view" is checked on the composer's split selection only, not against a real worker.
    evidence: |-
      graph_inspector_test.dart, group "Story 10.55: picks across a whitespace-mode switch", compares GraphSplit hunk keys and the command from fake details; no split runs. The tie is 10.41's and unchanged here (pre-existing behaviour).
    location: >-
      app/test/features/graph/graph_inspector_test.dart
    severity: medium
---

<intent-contract>

## Intent

**Problem:** Under `-w` (Story 10.41) jj shows exact context lines as removed (Ralph's `parse_test.go`: old 171–173 and 190), and those rows get no part, so the grip strip breaks. A pick made in one whitespace mode reads wrong in the other (the tied part's strip looks fully picked while its box says "–"). Context line numbers are `--text-faint`, where `jj diff --color-words` prints them dimmed in their side's hue. Spec: `epics.md` `### Story 10.55` (read it in full; its Witnesses are acceptance criteria).

**Approach:** The inspector clears the shown change's picks on any whitespace-mode change (menu, Settings, anything writing `general.diffWhitespace`) and, when it cleared something, a plain toast says so with Undo (mode back + picks back). In the `-w` rows, a changed row with no part takes the part of the nearest row above with one, else below. Context numbers use two new tokens per theme, `--rem-ln-ctx` / `--add-ln-ctx`, in the app and in the repo-kept DS.

## Boundaries & Constraints

**Always:** Picks stay exact sections (`HunkKey`), tied parts stay as 10.41 builds them (A+B one part under `-w`, two in the exact view). Strings go through `app/lib/l10n/app_en.arb` (run `flutter gen-l10n`, commit the output). The new tokens exist in BOTH `ZsColors` and `design_system/tokens/colors.css` (the parity test checks both directions, including `@media` copies). Work test-first: every behaviour test is seen red before its change; record the failure line.

**Never:** Change Rust, jj's `-w` alignment, or the rows `jj diff -w` produces; tie parts through orphan rows; add a half-picked strip look; change line fills or word marks; `-w` for Split; publish the DS to claude.ai (design-artifacts steps A/B: deferred to a console session); hand-edit `design/` (the prototype stays as is); run `cargo make test` / `test-full` / `coverage`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Switch with picks | something picked (whole or partial), mode exact → `-w` | every pick of the change cleared; toast "Picks cleared — ignoring whitespace splits this change into different parts." with Undo | none |
| Switch back | picks under `-w`, → exact | cleared; toast "Picks cleared — showing all whitespace splits this change into different parts." | none |
| `-w` ↔ `-b` | picks, ignoreAll → ignoreChangesInAmount | cleared; the "ignoring" text | none |
| Nothing picked | no pick, any switch | no toast; an older picks toast goes | none |
| Undo | toast's Undo | mode back to the previous one, the cleared picks back (minus files no longer listed), toast gone; no new toast | write failure swallowed as `setWhitespace` does |
| Selection moves | another change selected while the toast shows | toast goes; Undo can't restore into another change | none |
| Orphan row | `-w` changed row in no exact section | part of nearest row above with a part (line row's part, gap row's `part ?? owner`), else nearest below; strip and box cover it | no row with a part: stays without part |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_view.dart` -- `diffBlockRows` (687) builds `-w` rows; `DiffBlock.partOf` (590) returns null for changed lines in no exact section; `_isChange` (882). Add the orphan pass after the walk; update the doc of `diffBlockRows` / `DiffLineRow.part`. `exactRows` unchanged.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_Rows` draws one `_Grip` per row from the row parts (unified and side by side; side by side maps parts by number in `_partsByNumber`, so a part on the row reaches both); `_lookOf` (449) context numbers → new tokens. `_Grip`'s `stateOf(part) ?? true` stays (no half state can arise any more).
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorViewModel`: `_picked` / `_partial` (243), `_settingsChanged` (1169, the one place every mode change arrives), `setWhitespace` (495), `_graphChanged` key change (1560), `_remapPartials`, `_picksChanged`, `dispose`.
- `app/lib/src/features/graph/graph_toasts.dart` -- `GraphToasts`: add optional `InspectorViewModel? inspector`, listen to its picks-cleared listenable, show / replace / dismiss the toast (pattern: `_staleFailureEntry`, `_show`, `dispose`).
- `app/lib/src/features/home/project_scope.dart` (307) -- `graphToasts` provider gets the inspector; regenerate `app/lib/main.inject.dart` and `app/test/helpers/test_component.inject.dart` with `dart run build_runner build --delete-conflicting-outputs` in `app/`.
- `app/widgetbook/folders/graph.dart` (1126) -- constructs `GraphToasts`; keeps compiling with the optional parameter.
- `packages/zanshin_ui/lib/src/design/zs_colors.dart` -- add `remLnCtx`, `addLnCtx` (constructor, `night`, `paper`, field docs, copyWith, lerp, `toCss` as `--rem-ln-ctx` / `--add-ln-ctx`, `==`/hash props); contrast overrides `night`/`paper` copies (≈623/643) only if those set `--rem`/`--add` (they do not).
- `_bmad-output/implementation-artifacts/design_system/` -- `tokens/colors.css` (night line ~71, paper ~107, plus any `@media` twin), `components/content/content.css` (57–70: context `.ln.l` / `.ln.r`), `components/content/DiffHunk.prompt.md`, `components/content/content.card.html` (DiffHunk card: a context row shows the hue), `readme.md` Sync section ("Synced through #42" + a dated line). `_ds_bundle.js` only if a `.jsx` changes.
- Tests: `app/test/features/graph/inspector_diff_view_test.dart` (group "Story 10.33 / 10.41: whitespace ignored", helpers `ignoring`, `sectioned`, `exactFile`, `shape`, `_line` specs), `app/test/features/graph/graph_inspector_test.dart` (`pump` 458, options menu helpers 2489, settings updates 2535), `packages/zanshin_ui/test/design/ds_parity_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- RED first: the story's example built from `whitespace-picks-data.js` (exact sections A old 144–170/new 144–146, B old 174–189/new 150–151, C after; the `-w` read with new 147–149↔old 156–158, new 151–152↔old 163–164, old 171–173 and 190 removed): `diffBlockRows` gives old 171–173 and 190 A+B's part, C its own; a widget test that every row from new 144 to old 190 carries a grip (`inspector-grip-pick`) of one part with no gap, both layouts; context numbers use `remLnCtx`/`addLnCtx` (unified + side by side, Paper + Night), removed/added/changed rows keep theirs -- witnesses.
- [x] `app/lib/src/features/graph/inspector_diff_view.dart` -- orphan pass in `diffBlockRows` -- grip strip without gap.
- [x] `packages/zanshin_ui/lib/src/design/zs_colors.dart` + DS `tokens/colors.css` -- the two tokens: night `rgba(248,113,113,.45)` / `rgba(74,222,128,.45)`, paper `rgba(194,58,58,.60)` / `rgba(26,127,69,.60)` -- jj's dimmed side hue.
- [x] `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_lookOf` context: left `remLnCtx`, right `addLnCtx`.
- [x] `app/test/features/graph/graph_inspector_test.dart` -- RED first: pick under `-w` by tapping the part checkbox, switch from the options menu → nothing picked (box reads unchecked); exact → `-w` likewise; switch via `settings.update` (Settings) likewise; with a `ShellToasts` + `GraphToasts(…, inspector:)` + `ShellToastView` in the pump: toast text per direction only when something was picked; tapping Undo restores mode and picks; selecting another change removes the toast. Plus the tied-part check: picking the tied part under `-w` leaves the same picks and the same composer split selection as picking A and B in the exact view.
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- clear on mode change, the cleared record (from, to, key, picks), `picksCleared` listenable, `undoClearedPicks()`, reset on key change, dispose.
- [x] `app/lib/src/features/graph/graph_toasts.dart`, `project_scope.dart`, generated inject files, `app/lib/l10n/app_en.arb` (+ generated) -- the toast (success tone, standard hold; Undo label `toastUndo`, a new tooltip string), provider wiring.
- [x] DS repo files (content.css, DiffHunk.prompt.md, card, readme Sync) -- the number colour, the two pick rules (orphans take the part above; a mode switch clears picks).

**Acceptance Criteria:**
- Given the story's example at `-w`, when the inspector shows it (either layout), then old 171–173 and 190 carry A+B's strip and checkbox coverage with no gap from new 144 to old 190, and C keeps its own part.
- Given a pick in one whitespace mode, when the mode changes from the diff options menu or from Settings, then nothing is picked and a toast with the direction's text and Undo shows; Undo brings back the mode and the picks; with nothing picked no toast shows.
- Given a context row, in both modes, both layouts, Paper and Night, then its left number is `--rem` at 60 % (Paper) / 45 % (Night) and its right number `--add` likewise; added, removed and changed rows keep their number colours.
- Given the DS token files, when the parity test runs, then app and DS agree on `--rem-ln-ctx` / `--add-ln-ctx`.

## Implementation Notes

- Orphan pass: `_orphansJoined` in `inspector_diff_view.dart`, run at the end of `diffBlockRows`. It also gives the text_field case's `added null 35` (exact context old 25) the part above; the existing shape test was updated to `p0`.
- Undo restores the saved picks in place of the current ones (`_picked.clear()..addAll(...)`), not merged with picks made after the switch: Undo means "back as it was". The restore runs inside `undoClearedPicks`, which sets `_restoring` around `setWhitespace(from)`; `SettingsStore.update` notifies its listeners synchronously, so the switch back arrives while it is set.
- The toast is a plain `ShellToastEntry` (success tone, `ZsToast` without a tone, no glyph), identifiers `inspector-picks-toast` / `inspector-picks-toast-undo`; Undo's tooltip is the new `tipUndoPicksCleared`. Hold: the shell's `--dur-toast-hold`.
- The widgetbook keeps `GraphToasts(graph, toasts)` (no inspector there), unchanged.

Witnesses:
- `inspector_diff_view_test.dart` "Story 10.55: parse_test at -w — old 171–173 and 190 … take A+B's part" — before the change: `did not find a value matching 'removed 171 null p0'`.
- "Story 10.55: a changed row in no section before every part takes the part below" — before: `Actual: ['removed 1 null', 'context 2 1', 'changed 3 3 p0']`.
- "Story 10.55: DiffLayoutSetting.unified / sideBySide parse_test at -w with A+B picked — every row from new 144 to old 190 carries the part's picked strip" — before (both layouts): `Expected: empty  Actual: ['o171', 'o172', 'o173', 'o190']  rows without the picked strip`.
- "Story 10.55 on night/paper: a context row's numbers are --rem-ln-ctx left, --add-ln-ctx right …" — before the `_lookOf` change: `Expected: (Color(alpha: 0.45 …), …) Actual: (Color(alpha: 1.0, red: 0.5059 …), …)` (the old `--text-faint`) at `ZsTheme.night DiffLayoutSetting.unified DiffWhitespaceSetting.showAll`. The tokens were added first so the test compiled.
- `graph_inspector_test.dart` group "Story 10.55: picks across a whitespace-mode switch", written after the view-model change and run once with the `_picksForMode` call taken back: "a pick under -w is cleared by switching to show all from the options menu …" `Expected: <0> Actual: <1>`; "a switch from Settings clears the picks too …" `Expected: <0> Actual: <1>`; "the toast says what the switch did …" `Found 0 widgets with text "Picks cleared — showing all whitespace splits this change into different parts."`; "selecting another change takes the toast away …" `Found 0 widgets with text "Picks cleared — ignoring whitespace …"`. With only the restore branch taken back: "the toast says … Undo brings back the mode and the picks" `Expected: (true, true) Actual: (false, false)`.
- "the tied part picked under -w gives the same split as B and C picked in the exact view (unchanged behaviour)" guards unchanged behaviour: it passed with the change taken back and passes with it.
- Review fix: "Undo brings back a file picked whole; a picked file the change no longer lists stays unpicked" (`graph_inspector_test.dart`). With the restore of `_picked` taken back: `Expected: true Actual: <false>  picked whole, back whole`; with only the `.where(listed.contains)` filter taken back: `Expected: false Actual: <true>  no longer listed`.
- Review fix: "each repository gets its own objects …" (`project_graph_host_test.dart`) now checks the real scope's `graphToasts.inspector` is its `inspector` (`ProjectScope.graphToasts`, a new `@visibleForTesting` getter: the fake repository has no worker handle, so no pick can be made through the real scope). With the provider reverted to `GraphToasts(model, toasts)`: `Expected: same instance as <Instance of 'InspectorViewModel'>  Actual: <null>`.
- Review fix: the first switch of "a pick under -w is cleared …" now taps the `inspector-diff-options` button, taps the row `diff-options-whitespace-showAll` and closes the menu with Esc (the menu still showed after the row's tap), then reads the part checkboxes.
- Review fix: `tipUndoPicksCleared` reads "Switches the whitespace mode back and restores the cleared picks."; `flutter gen-l10n` run.
- Updated, not new: "unified on night/paper: two number columns …" now expects `colors.remLnCtx` for a context number (was `colors.textFaint`); "text_field at -w: …" now expects `added null 35 p0`.

Checks:
- `cd app && flutter test test/features/graph/inspector_diff_view_test.dart test/features/graph/graph_inspector_test.dart test/features/graph/graph_toasts_test.dart test/l10n` (plus `test/architecture`, `test/features/home`) — pass (433).
- `cd app && flutter test` — pass (2977, 7 skipped).
- `cd packages/zanshin_ui && flutter test` — pass (527; parity test included).
- `cargo make --allow-private test-dart-analyze` — 0 findings; `cargo make --allow-private test-ui-analyze` — 0 findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui` — 0 changed.
- After the review fixes: `cd app && flutter test test/features/graph/graph_inspector_test.dart test/features/home/project_graph_host_test.dart test/l10n` — pass (248). Wider checks left to the orchestrating run.
- After the review fixes (orchestrating run): `test-dart-analyze` first found `member_ordering` on the new getter (moved below `binding`), then 0 findings; `test-ui-analyze` 0 findings; `cd app && flutter test` — pass (2978, 7 skipped); `project_graph_host_test.dart` — pass; `dart format --set-exit-if-changed app packages/zanshin_ui` — no changes.
- `flutter gen-l10n` and `dart run build_runner build --delete-conflicting-outputs` run in `app/`; their output (`app/lib/l10n/app_localizations*.dart`, `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart`) is in the change.

## Plan Change Log

## Review Triage Log

### 2026-12-01 — Review pass
- verdicts: 30 findings — high 0, medium 6, low 18, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) The new number tokens are ~2.3–2.6:1, below `--text-faint` — the intent fixes the values (60 % Paper, 45 % Night) after Ralph viewed them; named under residual risks.
  - `[medium]` `[reject]` (blind) No increased-contrast variant: under Increase contrast the context numbers are dimmer than before — the intent sets 60 % / 45 % with no appearance exception; a contrast variant is a design decision for Ralph, named under residual risks.
  - `[low]` `[reject]` (blind) Switching away and back without Undo loses the picks — the intent: every switch clears; the toast with Undo is the way back.
  - `[medium]` `[reject]` (blind) On @ a cleared pick turns the composer into "Commit all" — the effect of 10.51's rule plus the intent's clear; the toast says so; named under residual risks.
  - `[low]` `[reject]` (blind) Undo replaces picks made after the switch — deliberate ("back as it was", Implementation Notes); rare, and merging would carry picks across modes.
  - `[false]` `[reject]` (blind) Undo depends on synchronous notification — `SettingsStore.update` sets the notifier synchronously (`packages/zanshin_settings/lib/src/settings_store.dart:124`), so the switch back arrives while `_restoring` is set.
  - `[false]` `[reject]` (blind) The orphan pass carries a part across `DiffUnchangedRow` — `diffBlockRows` never emits `DiffUnchangedRow` (unchanged rows are added later by `diffUnchangedRows`); within a block "nearest above" is the intent's rule.
  - `[low]` `[reject]` (blind) Orphan rows look picked but the split keeps them as context — the intent asks them to carry the part; those lines are unchanged in the exact diff, so the resulting file is the same.
  - `[low]` `[patch]` (blind) Matrix edge cases untested (whole-file Undo, file no longer listed; orphan with no part, added orphan side by side) — the Undo cases were added with V1's patch; the other two are low and the code path is the same.
  - `[low]` `[reject]` (blind) `graph_toasts_test.dart` gained no tests — the toast is covered through the inspector harness (text, Undo, removal); `dispose` adds one `removeListener`.
  - `[low]` `[reject]` (blind) `toastUndo` reused for a second action — English-only app; both buttons read "Undo"; the description covers both.
  - `[low]` `[patch]` (blind) `tipUndoPicksCleared` says "lines" though whole files come back — reworded to "…restores the cleared picks." and `flutter gen-l10n` run.
  - `[low]` `[reject]` (blind) The DS card shows neither orphan rows nor the toast — the intent's card item is the number colour; the two pick rules are in `DiffHunk.prompt.md` as the intent lists.
  - `[low]` `[reject]` (blind) Side-by-side CSS picks sides by `:last-child` — matches today's DS markup; a class-based selector needs a `.jsx` change for no visible gain.
  - `[low]` `[reject]` (blind) Line references in `zs_colors.dart` docs shifted — mostly stale before; fixing them sweeps untouched comments.
  - `[false]` `[reject]` (blind) The plan file is unfinished — it was in progress by design at review time; no code defect named.
  - `[low]` `[reject]` (edge) Undo in one window drops another window's saved picks — both windows already showed the clear with a toast; only the second window's Undo is lost, in a rare two-window case; a fix needs new switch-back semantics.
  - `[false]` `[reject]` (edge) `setWhitespace` may throw synchronously and leave `_restoring` set — `update` only runs `copyWith` and sets a `ValueNotifier`, whose listeners' exceptions `ChangeNotifier` catches; the write's errors are asynchronous.
  - `[false]` `[reject]` (edge) An orphan after a `DiffUnchangedRow` joins a distant part — same refutation as the blind row: no `DiffUnchangedRow` in `diffBlockRows`' output.
  - `[medium]` `[patch]` (verification-gap) Undo restoring whole-file picks and dropping unlisted files is untested — test "Undo brings back a file picked whole; a picked file the change no longer lists stays unpicked" added, seen red for each branch.
  - `[medium]` `[patch]` (verification-gap) The production provider's inspector wiring is untested — `@visibleForTesting ProjectScope.graphToasts` added; `project_graph_host_test.dart` asserts its `inspector` is the scope's, seen red with the provider reverted. The getter then moved below `binding` for `member_ordering` (analyze 0 findings).
  - `[medium]` `[defer]` (intent) The real-app Marionette check and the DS publish are not exercised — already in `deferred:` (console session).
  - `[low]` `[patch]` (intent) The menu switch calls `onSelected!()` instead of tapping — the first switch now taps `inspector-diff-options` and the row, closes the menu, reads the checkboxes.
  - `[low]` `[reject]` (intent) The Settings switch writes the store, not the Settings control — the clear lives in the store listener; the Settings window writes the same store from another window.
  - `[low]` `[reject]` (intent) The switch tests use a synthetic example — the clear and the toast do not depend on the rows; the story's example drives the orphan, strip and number tests.
  - `[low]` `[reject]` (intent) The strip test injects picks; checkbox coverage of orphan rows is not asserted — the strip colour per row is the visible coverage; one checkbox per part is asserted.
  - `[medium]` `[defer]` (intent) The tied-split witness is not checked against a real worker — pre-existing 10.41 behaviour; deferred with a real-repo follow-up.
  - `[low]` `[reject]` (intent) The toast hold (6 s, pause under the pointer) is untested — the shell's standard hold (`--dur-toast-hold`, 6.5 s; the token wins over prose) is the shell's own tested behaviour.
  - `[false]` `[reject]` (intent) The inspector group was not written test-first — the run rule allows taking the change back for one run; each failure is recorded under Witnesses.
  - `[low]` `[reject]` (intent) The DS card (reading R5b) — same as the blind card row.

## Design Notes

- Clearing happens in `_settingsChanged` only, so every source of the switch is covered. Undo sets a pending-restore record before `setWhitespace(from)`; when the change back arrives with that record and the same key, `_settingsChanged` restores (`_picked.addAll(...)..retainAll(_listed)`, partials copied, `_remapPartials()`) instead of clearing, and shows no toast.
- The listenable carries a small immutable class (identity, not a record — two equal records would not notify). Keep the saved picks private in the view model.
- The toast is a plain (success-tone, no glyph) `ShellToastEntry`; the shell's hold is the DS `--dur-toast-hold` (6.5 s), paused under the pointer — the token wins over the story's "6 s".
- Orphan pass sketch: walk rows keeping the last part seen (`DiffLineRow.part`, `DiffGapRow.part ?? owner`); a `DiffLineRow` whose line `_isChange` and part is null takes it; leading orphans take the first part below.

## Verification

**Commands:**
- `cd app && flutter test test/features/graph/inspector_diff_view_test.dart test/features/graph/graph_inspector_test.dart test/features/graph/graph_toasts_test.dart test/l10n` -- expected: pass
- `cd app && flutter test` -- expected: pass (DI regen, widgetbook, architecture tests)
- `cd packages/zanshin_ui && flutter test` -- expected: pass (parity test)
- `cargo make --allow-private test-dart-analyze` (app) and `cargo make --allow-private test-ui-analyze` -- expected: no findings
- `dart format --set-exit-if-changed app packages/zanshin_ui` -- expected: no changes

**Recording:** under `## Implementation Notes`, a `Witnesses:` list (each behaviour test's name and the assertion line seen failing before its change; a test written after its change is run once with the change taken back) and a `Checks:` list (every command above with its outcome). The tied-part check guards unchanged behaviour: say so there. Commit nothing; the orchestrating run commits.

**Manual checks (if no CLI):**
- Real app through Marionette on the TWMS-Controller change: deferred to a console session (unattended run), recorded in `deferred:`.

## Auto Run Result

Status: built

**Summary.** Under `-w`, a changed row on lines no exact section holds now takes the part of the nearest row above (else below), so the grip strip and the checkbox run without a gap (Ralph's old 171–173 and 190 join A+B; C keeps its own part). Any whitespace-mode switch (diff options menu, Settings, any writer of `general.diffWhitespace`) clears the shown change's picks; when something was picked, a plain toast says so for its direction, with Undo that switches back and restores the picks (minus files no longer listed). Context line numbers use the new tokens `--rem-ln-ctx` / `--add-ln-ctx` (`--rem` / `--add` at 45 % night, 60 % paper) in both modes and layouts. The repo-kept DS has the tokens, the CSS, the two pick rules and "Synced through #42".

**Files changed.**
- `app/lib/src/features/graph/inspector_diff_view.dart` — `_orphansJoined`, run at the end of `diffBlockRows`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` — context number colours in `_lookOf`.
- `app/lib/src/features/graph/graph_inspector.dart` — `InspectorPicksCleared`, `picksCleared`, `undoClearedPicks`, `_picksForMode` in `_settingsChanged`, reset on selection change.
- `app/lib/src/features/graph/graph_toasts.dart` — optional `inspector:`; the picks-cleared toast with Undo.
- `app/lib/src/features/home/project_scope.dart` — the provider passes the inspector; `@visibleForTesting graphToasts` getter.
- `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` — regenerated DI.
- `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart`) — the two toast texts and the Undo tooltip.
- `packages/zanshin_ui/lib/src/design/zs_colors.dart` — `remLnCtx`, `addLnCtx`.
- `design_system/` (`tokens/colors.css`, `components/content/content.css`, `DiffHunk.prompt.md`, `content.card.html`, `readme.md`) — sync #42 in the repo.
- Tests: `inspector_diff_view_test.dart`, `graph_inspector_test.dart`, `project_graph_host_test.dart`.

**Review findings.** 30 findings: 5 patched (medium: Undo whole-file/unlisted test, provider wiring test; low: the edge-case Undo rows with them, tooltip wording, the menu switch driven by taps), 3 deferred (real-app Marionette check, DS publish, tied-split witness against a real worker), 22 rejected (6 false, 16 per intent or low) with reasons in the Review Triage Log.

**Follow-up review recommendation:** true — two medium entries were patched (0 high, 2 medium, 3 low patched). Unverified risk: the patches added production surface (`ProjectScope.graphToasts`) and new tests that no review lens has read.

**Verification.** `cd app && flutter test` pass (2978, 7 skipped); `packages/zanshin_ui` `flutter test` pass (527, parity test included); `test-dart-analyze` and `test-ui-analyze` 0 findings; `dart format --set-exit-if-changed` no changes. Witnesses and their red runs are under Implementation Notes. No `cargo make test` / `test-full` / `coverage` (story-loop gate rule); no Rust changed.

**Residual risks.**
- The new number tokens are about 2.3–2.6:1 against the code background (below `--text-faint`), and they have no increased-contrast variant: under Increase contrast the context numbers are dimmer than before. Both follow the values Ralph approved; a contrast variant would be his design call.
- On @, a whitespace switch that clears a pick turns the composer into "Commit all" (10.51's rule); the toast is the only signal.
- The real-app check (Marionette, Paper and Night) and the DS publish wait for a console session.
