---
title: "The app's texts use the glossary's words [fix] [UI]"
type: bugfix
ticket: '133'
created: '2026-12-18'
status: built
baseline_revision: '58203e73b4450a9bd3f47e940661617a7697ddce'
route: full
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-app-s-texts-use-the-glossary-s-words-fix-ui.md
  - .claude/skills/design-artifacts/SKILL.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/Checkbox.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/Switch.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/TextField.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/ChangeCard.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/CopyId.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/GraphEdge.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/menus/Menu.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/DragGhost.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/PeekCard.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/GraphSearch.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/RevsetDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/SearchMenu.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/surfaces/Popover.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      For Ralph: no page of Settings can show "From repository config" (REQ-08), so its branch and its test stand for a
      state that no user reaches.
    evidence: |-
      `settingsSourceHint` has four callers. Both of the Project tab (`settings_project_tab.dart:324`, `:437`) pass
      `ConfigValueSource.repo` as their own layer, so the function returns null for a value of the repository. Both of
      the General tab (`settings_general_tab.dart:480`, `:584`) read `userConfig`, which is read without a project and
      has no layer of the repository; such a value shows there as "The open project sets its own value." The hint was
      out of reach before this story too. project-context.md § Scope forbids code for a state that does not exist, the
      ticket asks for the text. To decide: name the page that must show the hint, or take out the `repo` branch of
      `settingsFromScope`, the one in `settingsSourceHint` and the test in `settings_window_test.dart`.
    location: >-
      app/lib/src/features/settings/settings_general_tab.dart:27
    severity: low
  - summary: >-
      For Ralph: the warning of a bookmark that moves backwards or sideways names a remote also when the bookmark is on
      no remote.
    evidence: |-
      `dragBackwardsWarning` ("The bookmark leaves commits behind. A push takes them off the remote’s bookmark too.")
      shows whenever `outcome.movesBackwards` is true (`graph_drag.dart:937`, `graph_view.dart:787`, for VoiceOver
      `graph_canvas.dart:231`). Nothing asks whether the bookmark is on a remote, so the second sentence is untrue for
      one that is only local. The old text ("A push drops the later commits from the shared branch.") had the same
      fault. The fix must show the second sentence only for a bookmark that is on a remote.
    location: >-
      app/lib/src/features/graph/graph_view.dart:787
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-133-closing-run, commit d4013e03): the second sentence shows only when a change left
      behind is also on a remote bookmark that this one tracks.
  - summary: >-
      The composer keeps a text that nothing can show: "nothing yet" (`inspectorComposerNothingYet`).
    evidence: |-
      `_ComposerSelectedRow` shows it when no file goes into the commit. The composer shows only on @ with files, where
      a commit without a pick takes every file, or with at least one pick (`InspectorViewModel.composing`,
      `_ComposerResult`). The branch was dead before this story. The fix must remove the branch and the key.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:7302
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-133-closing-run, commit d4013e03): the branch and the key are gone.
  - summary: >-
      Two refusals of our own crate still say "hunk" and "selected", and the app shows them word for word.
    evidence: |-
      `stale_key` returns "The selected hunk -a,b +c,d is not a current section of <path>", `whole_only` "<path> can
      only be selected whole". The composer (`graph_inspector.dart`, `inspector-composer-error`) and the refusal toast
      (`_refusal` in `graph_toasts.dart`) show the context of an error as it is. The user meets the first one after an
      edit of a file with picked parts. glossary.md § Diff and search: "part" (Not: hunk), "pick" (Not: select). These
      are texts of ours, not jj's, and the ticket's tables do not list them. The fix must say it in the glossary's
      words, for example "The picked part -a,b +c,d is no longer in <path>" and "<path> can only be picked whole", and
      follow in `crates/zanshin-jj/tests/it/select_tree.rs` (313, 318, 553, 822).
    location: >-
      crates/zanshin-jj/src/select_tree.rs:559-579
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-133-closing-run, commit d4013e03): both refusals say "part" and "picked".
  - summary: >-
      For Ralph: the glossary names a ••• button on the card, which the card does not have.
    evidence: |-
      glossary.md § The graph, "card menu": "The menu of a change, opened with a right-click or the card's ••• button."
      Commit 264017e6 ("the card menu by right-click only") took the button away; `ChangeCard.prompt.md` says so ("No
      •••"). The menu opens with a right-click, the context-menu key or ⇧F10, and VoiceOver's "Show menu". New text of
      that cell: "The menu of a change, opened with a right-click, with the context-menu key or ⇧F10, or with
      VoiceOver's "Show menu"."
    location: >-
      _bmad-output/initiative-zanshin/glossary.md:71
    severity: low
  - summary: >-
      For Ralph: the design shows a longer hint on the peek than the app does.
    evidence: |-
      design_system/readme.md "CONTENT FUNDAMENTALS", **Hints**, and `PeekCard.prompt.md` ("The hint line teaches the
      gestures in the client's exact wording") show "Click: select · Double-click: jj edit · Drag: onto another change ·
      Right-click: actions". The app's hint ends after "jj edit" (`peekHintMutable`, `peekHintImmutable`,
      `peekHintWorkingCopy`; `_peekHint` in `graph_peek.dart` appends nothing), and no commit of the app ever had the
      longer form. To decide: cut the last two parts in `readme.md`, `PeekCard.prompt.md`, `PeekCard.d.ts`,
      `overlays.card.html`, `immutable.card.html` and `ui_kits/desktop/graph.jsx`, or show them in the app.
    location: >-
      _bmad-output/implementation-artifacts/design_system/readme.md:213
    severity: low
  - summary: >-
      For Ralph: the search menu describes `all()` with "commit" where the texts beside it now say "change".
    evidence: |-
      `graphSearchAllDetail` reads "Every visible commit, incl. immutable history". Its row's tooltip says "Shows these
      changes in the graph." (`tipLogVariant`), and a configuration without filters says "No filters — shows every
      change (all())." (`revsetConfigsNoFilters`). glossary.md: "change" (Not: commit) for what the graph shows. The
      ticket's tables do not list the text, and "visible commit" is also a term of jj. If it changes: "Every visible
      change, incl. immutable history", also in `SearchMenu.jsx`, `SearchMenu.prompt.md`, `RevsetDialog.jsx` and
      `ui_kits/desktop/data.js`.
    location: >-
      app/lib/l10n/app_en.arb:570
    severity: low
---

<intent-contract>

## Intent

**Traces:** R16, REQ-01, REQ-02, REQ-03, REQ-04, REQ-05, REQ-06, REQ-07, REQ-08, REQ-09

**Problem:** One thing has several names in the app: a part of a diff is a "part", a "hunk", a "piece" or "work". Some of these texts also say something untrue or leave out the reason.

**Approach:** Give every text of the ticket's three tables its new wording, in the ARB file, the tests, the catalogue and the design system. Five texts need a little code: the composer's row, the toast and the menu name of a tag, the number beside the inspector's heading, and the hint for a value from the repository.

## Boundaries & Constraints

**Always:**
- The ticket's tables hold the exact wording. "…" in a cell stands for words that stay; plurals, selects and placeholders stay too.
- jj's own words and every command stay as jj wrote them.
- Names in the code, keys of texts and identifiers stay. Three keys are new: `inspectorComposerEverything`, `toastTagMoved`, `menuTagMove`.
- Every changed text keeps the marks that `app/test/l10n/text_marks_test.dart` checks.
- Design changes go to the files under `_bmad-output/implementation-artifacts/design_system/` only.

**Never:**
- Change "6 files" in the composer, "pull" in `ignoreWarnOne` and `ignoreWarnMany`, or "work" in `tipSquash` and `tipCommitAll`.
- Change the Push window's notes on a remote that gets nothing (`pushSheetEmptyRemotes`, `pushSheetEmptyPush`): a bug of their own.
- Rewrite old words in comments, in the prose of the design rules and cards, in older Sync entries or RUNDE logs of `readme.md`, in names of use cases of the catalogue, or in the prototype (`_bmad-output/implementation-artifacts/design/`). Only texts of the app that they show or quote change.
- Change "Select all" of the text menu (`zs_en.arb`, `TextField.prompt.md`, `select.card.html`): there it selects text.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-03 | Composer on @ | Nothing picked | The row with all files reads "Everything" | — |
| REQ-03 | Composer on @ | One file picked, then every file | "Picked" both times | — |
| REQ-03 | Composer on another change | One file picked | "Picked" | — |
| REQ-04 | Tag created | `GraphTagSet(['v1.5.0'], revision: ovknlmro)` | Toast "Created tag v1.5.0 on ovknlmro", menu "Undo Create Tag v1.5.0" | — |
| REQ-05 | Tag moved | The same with `allowMove: true` | Toast "Moved tag v1.5.0 to ovknlmro", menu "Undo Move Tag v1.5.0" | — |
| REQ-06, 07 | Inspector heading | 1 file, 6 files | "Files" with "1", "6"; VoiceOver "1 file", "6 files" | — |
| REQ-08 | Hint of a setting | Value from the repository; from another layer | "From repository config"; "From user config" as before | — |
| REQ-02 | `pushSheetStoppedAt` | One, two earlier remotes | "The push stopped at upstream. The push to origin is done."; "The push stopped at mirror. The pushes to origin and github are done." | — |

</intent-contract>

## Code Map

App, all under `app/`:

- `lib/l10n/app_en.arb` -- every key of the tables (about 80). Change a `description` only where it quotes the old text or becomes untrue, such as `inspectorFileCount` ("beside the Changes heading"), `toastTagSet`, `menuTagSet`, `settingsFromScope`.
- `lib/l10n/app_localizations.dart`, `app_localizations_en.dart` -- generated: `flutter gen-l10n` in `app/`.
- `lib/src/features/graph/graph_inspector.dart` -- `_ChangesHeader` (6024) builds the heading and the number with the key `inspector-files-meta`; `_ComposerSelectedRow` (7252) shows `inspectorComposerSelected`; `InspectorViewModel.commitsAll` (667) is true exactly on @ with nothing picked; `_PartCount` (7678) keeps `inspectorFileCount`. `inspectorChanges` also names the list for VoiceOver (6241) and stands in `inspector_loading_files.dart:40`: one key, so all three read "Files".
- `lib/src/features/graph/graph_toasts.dart` 696 (`tagVerb`) and `lib/src/app/menu/app_menu_model.dart` 197 -- `GraphTagSet.allowMove` says which of the two it is (`graph_actions.dart:685`).
- `lib/src/features/settings/settings_general_tab.dart` 27 (`settingsSourceHint`) hands jj's layer name `repo` to `settingsFromScope`.
- `lib/src/features/sync/push_sheet.dart` 1568 (`_stoppedAtText`) -- no change: it passes remote, earlier remotes and their number.
- `widgetbook/folders/controls.dart` 1028 (Summary), 1162 (Change id), 1277, 1360, 1448, 1677 and 1685 (Graph view); `widgetbook/folders/materials.dart` 103, 143. Look for more.
- Tests that quote a changed text: `test/l10n/tooltip_sentences_test.dart`; `test/app/` (`quit_order`, `made_project_away`, `menu/app_menu_model`); `test/features/bookmarks/ref_delete_flow`; `test/features/graph/` (`graph_card`, `graph_card_menu`, `graph_drag`, `graph_gaps`, `graph_inspector`, `graph_peek`, `graph_search_field`, `graph_toasts`, `graph_view`, `graph_view_controls`, `ignore_dialog`, `revset_configs/revset_configs_window`); `test/features/home/home_page`; `test/features/notifications/notifications_rail_item`; `test/features/projects/` (`project_status_style`, `projects_window`); `test/features/settings/` (`settings_config_file_page`, `settings_remotes_group`, `settings_window`); `test/features/sync/` (`leave_sheet_model`, `push_sheet`, `push_sheet_real_worker`, `push_two_remotes`, `sync_island`, `sync_model`). Negative checks (`findsNothing`) pass silently with the old text: `projects_window_test.dart:1086`, `2871`, `ignore_dialog_test.dart:736`, `graph_peek_test.dart:291`, `graph_inspector_test.dart:1667`, `revset_configs_window_test.dart:997`. Look for more.
- `packages/zanshin_ui/test/` uses "Change id" and "Discard changes?" as sample labels of its own: no change.

Design system, all under `_bmad-output/implementation-artifacts/design_system/`. Places that show or quote a changed text:

- `components/actions/`: `MenuButton.prompt.md` 7, `SplitButton.prompt.md` 6, `actions.card.html` 23, `menubutton.card.html` 20, `splitbutton.card.html` 20
- `components/content/`: `DiffView.jsx` 72, 73 (the note of the options), 119, `DiffView.prompt.md` 15, 20, `ProjectRow.jsx` 14, `content.card.html` 64
- `components/controls/`: `ConfirmDialog.prompt.md` 16, 31, 32, 33, 43, 54, 73, 75, `Disclosure.prompt.md` 4, `Skeleton.prompt.md` 11, `controls.card.html` 67, `feedback.card.html` 73, `ignore-dialog.card.html` 104, `motion.card.html` 68, `select.card.html` 44, `state-matrix.card.html` 59
- `components/forms/`: `TextField.prompt.md` 4, `forms.card.html` 36, 41, and `Checkbox.prompt.md`, `Switch.prompt.md` where they quote a label
- `components/graph/`: `ChangeCard.jsx` 90 and its label for a bookmark, `ChangeCard.d.ts` 50, `ChangeCard.prompt.md` 14, `ChangeId.prompt.md` 17, `CopyId.prompt.md` 11, `immutable.card.html` 35, 37, and `GraphEdge.prompt.md` where it quotes one
- `components/menus/Menu.prompt.md` 7; `components/overlays/`: `PeekCard.prompt.md` 7, 12, `PeekCard.d.ts` 25, `overlays.card.html` 24, `DragGhost.d.ts` 17 and the cards and prompts of `DragGhost` and `Toast`
- `components/push/`: `PushDialog.jsx` 247, 283, 358, and the help and the notes on signing and on a stopped push, `PushDialog.prompt.md` 30, 41, 58, 64, `push.card.html` 112, `push-paper.card.html` 112
- `components/search/`: `GraphSearch.jsx` 8, 59, 75, `GraphSearch.prompt.md`, `RevsetDialog.jsx` 84, 85, 166, 197, `RevsetDialog.prompt.md` 13, 17, `SearchMenu.prompt.md`, `SearchPopover.prompt.md` 7, 17, 18, `revset-dialog.card.html` 1, `search-suggestions.card.html` 26, 59
- `components/settings/`: `ConfigFilePage.jsx` 72, `ImmutablePage.jsx` 77 and its count, `ImmutablePage.prompt.md` 15, 17, `remotes-config.card.html` 38, `settings.card.html` 54
- `components/surfaces/`: `resize.card.html` 50, `surfaces.card.html` 28, 46; `components/window/`: `Window.prompt.md` 9, `window.card.html` 48
- `ui_kits/desktop/`: `chrome.jsx` 48, 50, 92, `dialogs.jsx` 172, 218, 278, `graph.jsx` 55, `inspector.jsx` 45, 96, 104, 115 ("Everything" as in the app), 235, 251, 257, 280, 312, 317, 318 and 319 (heading and number), `search.jsx` 230, 258
- `_ds_bundle.js` (the blocks and source hashes of every changed script), `_ds_manifest.json` (names and subtitles of changed cards)
- `readme.md` (too long for one read; only these lines matter): "CONTENT FUNDAMENTALS" 196 (`Graph view`), 204, 206, 212; "WINDOWS" 354 ("Discard changes?"); "PUSH" 383 ("Tick a bookmark"); the Sync list ends at line 177
- `.claude/skills/design-artifacts/render_check.js` 276, 373, 917 and `build_ds.py` 139, 140 expect or show changed texts

## Tasks & Acceptance

**Execution:**
- [x] `app/test/` -- the witnesses for REQ-03 to REQ-08 and the quoted texts, changed first and seen failing -- "What a test must prove"
- [x] `app/lib/l10n/app_en.arb` and the generated files -- the wording of the tables, the three new keys -- REQ-01, 02
- [x] `graph_inspector.dart`, `graph_toasts.dart`, `app_menu_model.dart` -- the small pieces of code for REQ-03 to REQ-07
- [x] `app/widgetbook/` -- the texts of the app that it repeats -- REQ-09
- [x] Design system: cards, components, kit, prompts, bundle, manifest, `render_check.js`, `build_ds.py` -- REQ-09
- [x] `design_system/readme.md` -- the quoted texts in the rules, and one dated entry at the end of the Sync list -- REQ-09

**Acceptance Criteria:**
- REQ-01: The app shall show each text of the ticket's tables in its new wording.
- REQ-01: No text of the app shall say "hunk".
- REQ-01: WHILE a window or popover has its least width, no changed text shall be cut off that was whole before.
- REQ-02: The changed texts shall keep their plurals, selects and placeholders.
- REQ-09: WHEN a card, a component, the UI kit, the catalogue or a design rule shows or quotes a text of the app, it shall show the new wording, and the bundle shall match its sources.

## Implementation Notes

## Plan Change Log

## Review Triage Log

### 2026-12-18 — Review pass

- verdicts: 44 findings — high 0, medium 3, low 40, false 1, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The design system still labels checkboxes "Select hunk" and "Select swipe_controller.dart" — true in `forms.card.html`, `Checkbox.prompt.md`, `state-matrix.card.html` and `motion.card.html`; they now read "Pick line 14" and the file's name, as in the app.
  - `[low]` `[patch]` (blind-hunter) The kit's button reads "Commit" where the app says "Commit all" — the kit commits every file there since this change; the button now says "Commit all", and the kit's README names it.
  - `[low]` `[patch]` (blind-hunter) The kit's new commit of every file has no render check — true; `render_check.js` now checks the row and the button without and with a pick.
  - `[low]` `[patch]` (blind-hunter) `aria-label` on spans without a role — a screen reader may ignore it and read "6"; `role="img"` added, as `zk-rt-warn` has. The `Disclosure` samples stay: their `meta` is sample data.
  - `[low]` `[patch]` (blind-hunter) The loading skeleton keeps a 54 wide bar where one digit comes — true; width 14, and the comment says "Files".
  - `[low]` `[reject]` (blind-hunter) "Pick this line to create it there." names something that cannot be clicked — the ticket sets this wording, and the glossary defines "pick" as choosing with a checkbox, also for rows of the Push window; the checkbox stands at the start of the line. A click area over the whole line would be a new behaviour.
  - `[low]` `[patch]` (blind-hunter) No test keeps "hunk" out of the app's texts — true; a word rule in `text_marks_test.dart` now does.
  - `[low]` `[defer]` (blind-hunter) REQ-08 is proven for a text that no user can see — true for all four callers, and it was out of reach before this story; for Ralph.
  - `[low]` `[reject]` (blind-hunter) The plan names the section `## Auto Run Result`, which does not exist — no defect in the code; this step writes the section.
  - `[low]` `[patch]` (blind-hunter) Comments that quote replaced labels were changed only in part — the ticket keeps quoted texts of the app in scope; the rest now names the new labels.
  - `[low]` `[reject]` (blind-hunter) "default search" stays in cards and prompts beside "Default configuration" — true, but it stands in their prose and quotes no text of the app; the ticket leaves old words in the prose of the design rules out.
  - `[low]` `[defer]` (blind-hunter) `dragBackwardsWarning` is untrue for a bookmark on no remote — true, and the old text had the same fault; for Ralph.
  - `[low]` `[reject]` (blind-hunter) Four ARB descriptions still use the replaced words — true, but they are comments that quote no text; the ticket leaves old words in comments out.
  - `[low]` `[defer]` (blind-hunter) "nothing yet" is dead text in the app — true, and it was dead before this story.
  - `[low]` `[patch]` (blind-hunter) A test's title runs past 120 columns — true in `graph_card_test.dart`; moved into the next string piece.
  - `[low]` `[patch]` (edge-case-hunter) The kit's drag label counts hunks and calls them parts — true since the word changed; it now counts parts.
  - `[low]` `[reject]` (edge-case-hunter) A click on the line of `tipPushNotCreated` does nothing — the same finding as above: the ticket's wording, the glossary's "pick", and the checkbox at the start of the line.
  - `[low]` `[defer]` (edge-case-hunter) The backwards warning names a remote that a local bookmark does not have — as above; for Ralph.
  - `[low]` `[patch]` (edge-case-hunter) The bare number's `aria-label` sits on a span without a role — as above; `role="img"` added.
  - `[low]` `[reject]` (edge-case-hunter) "Moved" for a tag that someone deleted outside in the meantime — possible in the moment between the popover and the click only; the ticket names `allowMove` as what decides, and the fix would need a second read of the tags.
  - `[low]` `[reject]` (edge-case-hunter) "Nothing was pushed." although a remote may have taken refs before the connection broke — the old text claimed the same, the ticket sets the new one, and jj's own error stands in the line above; a hedge would need a new state for a rare break.
  - `[medium]` `[patch]` (edge-case-hunter) The toast of `toastNoIgnoreFile` is cut off beside the inspector — true: one line with an ellipsis and no tooltip; it now wraps like the refusal toasts.
  - `[low]` `[defer]` (edge-case-hunter) The app can still show "The selected hunk …" from our crate — true (`stale_key`), older than this story and in no table of the ticket.
  - `[low]` `[patch]` (edge-case-hunter) Cards, `Checkbox.prompt.md` and `FileRow.jsx` still say "Select …" — as above; `FileRow` now reads the path alone, as its prompt says.
  - `[medium]` `[patch]` (verification-gap) The "Nothing ignored" toast is cut off and its test cannot see it — a test in 320 px of room failed first; the toast now has `maxLines: toastMostLines`.
  - `[low]` `[patch]` (verification-gap) No test shows the leave sheet's title when several actions failed — case added in `projects_window_test.dart`.
  - `[low]` `[patch]` (verification-gap) The count line of the Immutable commits page is checked for existence only — its sentence is now read for 14 commits and for one.
  - `[low]` `[patch]` (verification-gap) Nothing keeps "hunk" out of the app's texts — the word rule named above.
  - `[medium]` `[patch]` (verification-gap) `noIgnoreFileToast()` needs `maxLines: toastMostLines` — the same toast as above.
  - `[low]` `[defer]` (intent-alignment) REQ-08 names a row of Settings, the change and its test stop at a function — as above; for Ralph.
  - `[low]` `[patch]` (intent-alignment) Some labels of the design system still say "hunk" — as above.
  - `[low]` `[patch]` (intent-alignment) Comments are partly updated — as above.
  - `[low]` `[patch]` (intent-alignment) The UI kit changed its behaviour, and no check covers it — the behaviour stays, because "Everything" would be untrue without it; the render check is added.
  - `[false]` `[reject]` (intent-alignment) No test goes from the popover or the move sheet to the new tag texts — together the tests do: `graph_card_menu_test.dart:1502` and `graph_move_sheet_test.dart:429` show that both send `GraphTagSet` with `allowMove`, and the toast and menu tests run that same action. VoiceOver's merged label holds "6 files". Fixed texts were read against the ticket's tables.
  - `[low]` `[reject]` (intent-alignment) Some evidence stands only as a statement in the plan — no defect in the code; the pictures lie outside the repository, and the use cases stand under `## Auto Run Result`.
  - `[low]` `[patch]` (project-rules) The rewritten description `@inspectorFileList` still names a story — true, project-context.md § Documentation; removed.
  - `[low]` `[patch]` (project-rules) The rewritten card `forms.card.html` still says "Select hunk" — as above.
  - `[low]` `[defer]` (project-rules) "From repository config" can never appear, and its test uses no widget — as above; for Ralph.
  - `[low]` `[defer]` (project-rules) The glossary names a ••• button that the card does not have — true (commit 264017e6); a correction of the glossary is for Ralph.
  - `[low]` `[patch]` (design-and-wording) The file row's checkbox still says "Select" — as above.
  - `[low]` `[patch]` (design-and-wording) Checkbox samples still say "Select hunk" — as above.
  - `[low]` `[patch]` (design-and-wording) The kit's composer button says "Commit" where the app says "Commit all" — as above.
  - `[low]` `[defer]` (design-and-wording) The peek's hint in the design is longer than the app's — true and older than this story; which side is right is for Ralph.
  - `[low]` `[defer]` (design-and-wording) `all()` is described with "commit" in one place and "change" in another — true; the ticket's tables do not list the text, so it is for Ralph.

## Design Notes

- `toastTagSet` and `menuTagSet` keep their keys and become the texts for a new tag: "Created tag {names} on {target}", "Create Tag {names}". `toastTagMoved` is "Moved tag {names} to {target}", `menuTagMove` is "Move Tag {names}". Both follow the texts for bookmarks beside them.
- REQ-08 stays in the ARB file, because "repository" is the app's word and `repo` jj's: `"From {scope, select, repo{repository} other{{scope}}} config"`. The Dart code goes on handing over jj's layer name.
- The number beside the heading: `Text('${files.length}', semanticsLabel: strings.inspectorFileCount(files.length), …)` with the mark `// l10n-ignore: a count`.
- `pushSheetStoppedAt`: "The push stopped at {remote}. The {count, plural, =1{push to {earlier} is} other{pushes to {earlier} are}} done."
- In the design system a heading "Changes" with "4 files" that stands for the inspector's list becomes "Files" with "4". "Changes" as a group of found changes stays.

## Verification

**Commands:**
- `cargo make test-app` -- expected: green. The whole package, because the texts show in every part of the app
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook` -- expected: nothing changed
- `flutter test test/design` in `packages/zanshin_ui` -- expected: green, the bundle's source hashes match
- `bundle_check.js` and `render_check.js` as `.claude/skills/design-artifacts/SKILL.md`, section E, says -- expected: `differing 0, stale hashes 0`; `render checks: N passed, 0 failed`, N at least 448

**Witnesses** (each seen failing without its change): one test each for REQ-03, REQ-04 and 05 (toast, and the Edit menu), REQ-06 and 07, REQ-08.

- REQ-03, `graph_inspector_test.dart`, "the row of what goes into the commit reads "Everything" on @ with no pick, "Picked" with one": `Expected: exactly one matching candidate`, `Actual: Found 0 widgets with text "Everything"`.
- REQ-04 and 05, `graph_toasts_test.dart`, "a new tag reads as created, one that moves as moved, each with its change and Undo": `Expected: 'Created tag v1.5.0 on vruxwmqvz'`, `Actual: 'Set tag v1.5.0 on vruxwmqvz'`; with the branch on `allowMove` off, `Expected: 'Moved tag v1.5.0 to vruxwmqvz'`, `Actual: 'Created tag v1.5.0 on vruxwmqvz'`.
- REQ-04 and 05, `app_menu_model_test.dart`, "the Edit menu names a new tag as created and a moved one as moved": `Bad state: No element`, because no row reads "Undo Create Tag v1.5.0"; the same for "Undo Move Tag v1.5.0" with the branch off.
- REQ-06 and 07, `graph_inspector_test.dart`, "the heading "Files" has the number 1 (6) alone beside it, which VoiceOver reads as "1 file" ("6 files")": `Expected: exactly one matching candidate`, `Actual: Found 0 widgets with text "Files"`; without `semanticsLabel`, VoiceOver's text was "Files", "1".
- REQ-08, `settings_window_test.dart`, "the source hint says "repository" for jj’s layer repo, and names the other layers as jj does": `Expected: 'From repository config'`, `Actual: 'From repo config'`. It tests `settingsSourceHint`: no page of Settings shows this hint for a repository value today.
- Review, `graph_toasts_test.dart`, "the reason why "Ignore…" has no file shows whole beside an open inspector": `Expected: false`, `Actual: <true>` for `paragraph.didExceedMaxLines` (`toast_lines.dart:17`), without `maxLines` on the toast.
- Review, `text_marks_test.dart`, "names the key, the text and the rule of: Pick 2 hunks": `Actual: []`, `Which: at location [0] is [] which shorter than expected`, with a rule that matches nothing.

**Outcome (2026-12-18):** `cargo make test-app` 5477 passed; analyzer 0 findings; format 0 changed; `flutter test test/design` 83 passed; `blocks 78, differing 0, stale hashes 0`; `render checks: 448 passed, 0 failed`.

**Manual checks (the run itself, not the implementer):**
- Catalogue pictures in light and dark of the use cases that show a changed text, the longer ones at the least width: new wording, nothing cut off, no broken layout

**Outcome of the run's own checks, before the review (2026-12-18):** `cargo make test-app` 5477 passed; analyzer 0 findings; format 0 changed; `flutter test test/design` 83 passed; `render checks: 448 passed, 0 failed`. Pictures of 51 use cases in light and dark, and some after a click: new wording in all that show a changed text, nothing cut off. At the least width (window 880) "Change or commit ID" fits the search field, and the drag ghost's warning wraps to two lines.

**Outcome of the run's own checks, after the review fixes (2026-12-18):** `cargo make test-app` 5482 passed; `test-dart-analyze` and `test-settings-analyze` 0 findings; format of `app` and `packages/zanshin_settings` 0 changed; `flutter test test/design` 83 passed; `blocks 78, differing 0, stale hashes 0`; `render checks: 450 passed, 0 failed`. `graph/inspector/wide` looked at again in light and dark. The catalogue shows neither the wrapped toast nor the loading inspector.

## Auto Run Result

Status: built

**Summary.** Every text of the ticket's tables has its new wording, in the app, the catalogue and the design system. Five texts needed code. The composer's row reads "Everything" on @ while nothing is picked, else "Picked". The toast and the Edit menu tell a created tag from a moved one. The inspector's list is headed "Files" with its number alone, which VoiceOver reads as "6 files". The hint for a value of the repository reads "From repository config".

**Files changed**

- `app/lib/l10n/app_en.arb` and the generated files: the wording and three new keys (`inspectorComposerEverything`, `toastTagMoved`, `menuTagMove`)
- `app/lib/src/features/graph/graph_inspector.dart`: the composer's row, and the number beside the heading
- `app/lib/src/features/graph/graph_toasts.dart`, `app/lib/src/app/menu/app_menu_model.dart`: created and moved tags; the "Nothing ignored" toast wraps
- `app/lib/src/features/graph/inspector_loading_files.dart`: the bar in the number's place is 14 wide
- Other files under `app/lib/`, and `packages/zanshin_settings/lib/src/model/general_settings.dart`: only comments that name a changed label
- `app/widgetbook/`: the texts of the app that the catalogue repeats
- `app/test/`: the quoted texts, the witnesses, and a rule that no text of the app says "hunk"
- `_bmad-output/implementation-artifacts/design_system/`: cards, components, prompts, UI kit, rules, bundle and manifest, with one entry in the Sync list. The kit's composer now commits every file on @ while nothing is picked, as the app does
- `.claude/skills/design-artifacts/render_check.js`, `build_ds.py`: the expected texts, and a check of the kit's composer

**Review.** 44 findings of six reviewers: 3 medium, 40 low, 1 false.

- Patched: 25 findings in 13 entries, 1 of them medium (the cut-off toast, found three times) and 12 low.
- Deferred: 10 findings in 7 entries, all low, in `deferred:`. Five are for Ralph.
- Rejected, 9 findings:
  - A click on the line of "Pick this line to create it there." does nothing (found twice): the ticket sets the wording, the glossary defines "pick" as choosing with a checkbox, and the checkbox stands at the start of the line.
  - The plan named a section that did not exist yet: no defect in the code.
  - "default search" stays in the prose of cards and prompts: the ticket leaves old words in the design's prose out.
  - Four ARB descriptions use old words: they quote no text, and the ticket leaves comments out.
  - "Moved" for a tag that was deleted outside between the popover and the click: rare, and the ticket names `allowMove` as what decides.
  - "Nothing was pushed." although the connection broke after the remote took something: rare, the old text claimed the same, and the ticket sets the new one.
  - False: no test goes from the popover to the new tag texts. The tests of the popover and the move sheet check the action, the tests of the toast and the menu run the same action.
  - Some evidence stands only as a statement in the plan: no defect in the code.

**Follow-up review:** not recommended. One medium entry and no high one was patched. Patched by verdict: high 0, medium 1, low 12.

**Verification:** see the outcomes under `## Verification`. The full gate did not run; the loop runs it after its last story.

**What to look at in the catalogue** (light and dark)

- `graph/inspector/wide`: "Files 4". Turn on the knob "checkboxes shown" and tick session.dart: the row "Picked", 1 file
- `graph/inspector/narrow`, `graph/inspector/file-menu-in-@`, `graph/inspector-diff/hunk-selection`
- `graph/floating-shell/controls`: a click on the View options button shows its heading; on the search button, the menu; with the knob window width at 880, the menu's entry Change shows "Change or commit ID"; on the card of @, the row "Everything" and "Commit all"; on the diff options button, the note under the options
- `graph/peek/open`, `graph/card/states`, `graph/card/card-menu`, `graph/card/tag-popover`, `graph/drop-menu/open`, `graph/ignore-dialog/committed-file-checked`, `graph/toast/tones`
- `materials/drag-ghost/kinds`, `materials/menu-material/with-and-without-arrow`
- `controls/textfield/state-matrix`, `controls/menubutton/state-matrix`, `controls/popover/state-matrix`
- `sync/push-sheet/two-pushes,-the-second-failed`, `sync/push-sheet/stopped`, `sync/push-sheet/untracked-on-the-remote`, `sync/push-sheet/two-remotes`
- `sync/leave-sheet/a-push-and-a-fetch`, `sync/leave-sheet/waiting`, `sync/opened-toast/after-a-conversion`
- `bookmarks/bookmarks/delete-sheet,-bookmark`
- `windows/configurations-window/configurations-window` and `windows/settings-window/settings-window`: a click on the button opens the window
- `projects/projects-window/empty`, `projects/projects-window/narrow`, `projects/projects-window/drop-hint`

**What shows only in the whole app**

- The toast "Nothing ignored — every .gitignore here is a link, and jj skips those.", which must wrap beside an open inspector
- The bar beside "Files" while a change loads
- The legend and the titles of the gaps, and the tooltips "Create or move a bookmark here" and "Create or move a tag here" on a card
- The toasts and the Edit menu after a tag is created or moved
- The note after a push to several remotes that stopped ("The push to origin is done."), and "fetching or pushing" of a project
- What VoiceOver reads

**Residual risks**

- "From repository config" cannot show on any page of Settings today (see `deferred:`). Only a test of the function covers it.
- The wrapped toast and the narrower loading bar were not seen on a screen. A widget test shows that the toast paints all its lines in 320 px.
- The kit's count of dragged parts has no check of its own.
- The cases for "2 actions failed" and for the count of immutable commits cover texts that were already right, so nobody saw them fail.
