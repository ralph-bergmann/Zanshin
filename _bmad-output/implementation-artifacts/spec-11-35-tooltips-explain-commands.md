---
title: 'Story 11.35 — Tooltips that name a command say first what it does'
type: 'feature'
created: '2026-11-29'
status: 'done'
baseline_revision: 'edb3dc119c1cc47c071ccea54b4f220dca0ab403'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/controls/Tooltip.prompt.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Many tooltips on controls that run a jj command show only the command (a toast's Undo shows `jj undo`) or the control's label again plus the command (a Bookmarks row's Track shows "Track" over `jj bookmark track …`). Only someone who already knows jj learns anything; Git switchers are a target group.

**Approach:** Apply the DS tooltip rule (sync #35, `Tooltip.prompt.md`, readme › Content fundamentals) to every such tooltip: `message` is one plain sentence about what happens to the user's work (naming the Git term where a Git user would look for it), `cmd` is the command; a disabled control keeps its reason as the sentence with the command under it. A debug assertion in `ZsTooltip` refuses a `message` that starts with `jj `.

## Boundaries & Constraints

**Always:** New sentences go into `app/lib/l10n/app_en.arb` with an `@` description, then `flutter gen-l10n`. Commands stay exactly what the control runs (only where they are shown moves: `message` → `cmd`). A disabled control's tooltip is `reason` with the command in `cmd` (today some drop `cmd` while enabled — after this they always carry it). Keep the existing `// l10n-ignore:` markers on jj commands.

**Never:** No change to the Push sheet's four bulk chips (Story 11.34 item 3). No rewrite of menus (rows already show the label with the command as a hint) — except removing a menu row tooltip that is only its own command, because the guard would refuse it. No tooltip added where none exists. No command changes. No new runtime check in release builds.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Enabled control | e.g. toast Undo | Tooltip: "Takes back the last operation." over `jj undo`; the label "Undo" not in it | — |
| Disabled control | inspector Squash while busy | Tooltip: the reason over `jj squash -r <id>` | — |
| Guard | `ZsTooltip(message: 'jj undo', …)` built in debug | AssertionError naming `cmd` | — |
| Menu row | inspector Squash menu's "Squash into parent", enabled | No tooltip (the row shows `cmd` as hint); disabled: the reason | — |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart:84-92,136-139` -- `message` / `cmd` docs; the guard goes into `_ZsTooltipState.build` (a `const` constructor cannot call `startsWith` in an assert).
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart:87-102,224-226` -- `ZsToastAction` has only `tooltip` (documented as "the jj command"); add `cmd`, pass it to `_ActionButton`'s `ZsTooltip`.
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart`, `zs_toast_test.dart:34,102` -- guard test; toast actions to the new shape.
- Toast actions (only the command today): `app/lib/src/features/sync/sync_model.dart:356-358` (Retry fetch), `:558-560` (Undo); `app/lib/src/features/graph/graph_toasts.dart:104-106` (Retry `jj workspace update-stale`), `:195-197` (Undo), `:205-207` (Redo); `app/lib/src/features/home/open_report_toast.dart:64-66` (Track / Track all, `jj bookmark track …`).
- `app/lib/src/features/sync/sync_island.dart:100-108` -- Fetch's first line `syncFetchTooltip` ("Fetch from {remotes}") repeats the label; rewrite the ARB text. Push (`syncPushTooltip`, opens the sheet) already says what happens — keep.
- `app/lib/src/features/graph/new_change_button.dart:37-38` + ARB `newChangeTooltip` ("jj new — start …", trips the guard) -- sentence + `cmd: 'jj new'`.
- `app/lib/src/features/graph/graph_inspector.dart` -- describe form Save / Squash confirm `:2832-2834` (`squash` decides the verb); `_Actions.button` `:3873-3896` (New change / New change on top, Edit, Abandon; add a sentence parameter); Squash split button `:3952-3958`; Squash menu row helper `:3910-3918` (`tooltip: disabled ?? command` → `tooltip: disabled`); composer Discard `:5523-5527`; composer run split button `:5568-5576` and plain button wrapper `:5691-5696` (sentence by `all` / `verb`: commit all, commit, split; `labelCommand` empty → no tooltip, as today).
- `app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart:474-533,542-571` -- `_Action` gains a sentence (Undo, Redo, Restore to here, Show changes).
- `app/lib/src/features/settings/settings_remotes_group.dart:338-339` -- Add remote: message is the command alone.
- `app/lib/src/features/bookmarks/bookmark_row_tile.dart:486-552` -- `_RowButtons` message `reason ?? _actionLabel` → `reason ?? <sentence>`; the action kinds and their `GraphAction`s from `list_model.dart:498-526` (track = `GraphBookmarkTrack` / `GraphTagTrack` / `GraphBookmarkUntrack` / `GraphTagUntrack`).
- `app/lib/src/features/graph/graph_search_field.dart` -- `_RefButtons` `:1682-1706` (Track, New change here; track is `GraphBookmarkTrack`/`GraphTagTrack`, `graph_search_index.dart:358`); variant rows `:1228-1230` (message `jj log …` alone); filter footer `:1741` (message `filter.command` alone); the stale well `:959-962` (`stale.message ?? stale.command`).
- `app/lib/src/features/graph/stale_notice.dart:90-93` -- Update working copy: message `updateCommand` alone.
- `app/lib/src/features/sync/push_sheet.dart` -- fix-its `_Fix`/`_fixFor` `:644-688` (message is `fix.label`); remote chips `:265-269` ("Pushed with --remote" names only the flag); Allow chips `:876-883` (message repeats the long label). Bulk chips `:436-485` untouched.
- `app/lib/src/features/projects/projects_window.dart:1300-1302` -- Clone: message repeats the label.
- New `app/lib/src/features/graph/ref_action_tooltips.dart` -- the ref verbs' sentences (track / untrack / new here / delete) shared by `bookmark_row_tile.dart` (bookmarks → graph is the allowed direction) and `graph_search_field.dart`.
- `app/widgetbook/folders/controls.dart:1146,1312,1415-1436,1484-1500`, `app/widgetbook/folders/graph.dart:2056,2095` -- catalogue examples to the rule.
- Tests reading old texts: `app/test/features/graph/graph_toasts_test.dart:169,332,652`, `app/test/features/shell/shell_toasts_test.dart:31`, plus whatever else `flutter test` reports.
- Read-only: `ZsMenuItem.tooltip` → `zs_menu_panel.dart:1002-1005` (a row's tooltip becomes a `ZsTooltip` message); `ZsSplitButton` `zs_split_button.dart:141-143` already passes `tooltip` + `cmd`.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` -- `assert(!widget.message.startsWith('jj '), …)` in build; docs of `message` (the sentence or a disabled reason) and `cmd`.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- `ZsToastAction.cmd` (optional), `tooltip` = what the action does; `_ActionButton` passes `cmd`.
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart`, `zs_toast_test.dart` -- guard test (`message: 'jj undo'` → AssertionError); a toast action's tooltip shows its sentence and its command.
- `app/lib/l10n/app_en.arb` -- the sentences below (with descriptions); rewrite `syncFetchTooltip`, `newChangeTooltip`; `flutter gen-l10n`.
- Every app file in the Code Map -- message = reason ?? sentence, cmd = command.
- `app/lib/src/features/graph/ref_action_tooltips.dart` -- `refActionTooltip(strings, action)` for the four track/untrack actions, plus the new-here and delete sentences.
- `app/widgetbook/folders/*.dart` -- examples to the rule.
- App tests -- update the tests that read old tooltips; witnesses: a toast's Undo (`graph_toasts_test.dart`), the inspector's Squash (`graph_inspector_test.dart`), a Bookmarks row's Track (`list_rail_item_test.dart`), Add remote (`settings_remotes_group_test.dart`) -- each holds its sentence and its command and not the label.

**Sentences** (Plain Language, one short sentence; final wording may tighten, meaning must hold):
Undo "Takes back the last operation." · Redo "Brings back what the last undo took back." · Retry fetch "Tries again to download new commits and bookmarks from the remotes." · Update working copy (notice and Retry toast) "Brings the files on disk up to date with the repository’s @." · Track (open toast) "Keeps your local bookmark(s) updated from the remote on future fetches (Git: upstream tracking)." · Fetch "Downloads new commits and bookmarks from {remotes}; your own changes stay as they are." · New change (top bar) "Starts an empty change on top of @." · New change / New change on top (inspector), New change here "Starts an empty change on top of this one." / "…on top of the commit this points at." · Edit "Makes this change your working copy, so your edits go into it (Git: checkout)." · Abandon "Removes this change; its descendants move onto its parent." · Squash "Moves this change’s work into its parent (Git: squash, fixup)." · Save (describe) "Sets this change’s description (Git: commit --amend)." · Squash confirm "Moves this change’s work into its parent, with the description written here." · Discard "Sets the picked work back to the parent’s content (Git: restore)." · Commit "Puts the picked work into a change with this description; the rest stays in a new @ (Git: commit)." · Commit all "Puts all your work into @ with this description and starts a new, empty @ (Git: commit)." · Split "Splits the picked work off into a change of its own, with this description." · Restore to here "Sets the whole repository back to how it was after this operation; you can undo that too." · Show changes "Lists what this operation changed." · Add remote "Adds a repository under a name, to fetch from and push to." · Track bookmark / tag, Untrack bookmark / tag "Keeps your local bookmark in step with this remote one: a fetch moves it (Git: upstream tracking)." / tag variant / "Stops keeping your local bookmark in step with this remote one; both stay where they are." / tag variant · Delete bookmark / tag "Deletes the bookmark; its commit stays (Git: delete a branch)." / "Deletes the tag; its commit stays." · Push fix-its: Track "Keeps your bookmark in step with {symbol}, so the push can move it (Git: upstream tracking)." · Fetch "Downloads the remote’s current state, so jj sees what changed there." · Push with --deleted "Deletes on the remote the bookmarks you deleted here." · Remote chip "Pushes to {remote}, a default remote." / "Pushes to {remote} too." · Allow chips "Pushes commits without a description anyway." / "Pushes private commits anyway." / "Pushes commits with conflicts anyway." · Clone "Copies the remote repository into the folder and opens it as a project (Git: clone)." · jj log variant rows "Shows these commits in the graph." · Filter footer "Shows only the commits this filter matches." · Stale search well: `stale.message ?? staleTitle` over `stale.command`.

**Acceptance Criteria:**
- Given any `ZsTooltip` in the app whose control runs a jj command, when it shows, then its first line is a plain sentence (or a disabled reason), its command line the command, and the first line is neither the control's label nor a command or flag.
- Given a debug build, when a `ZsTooltip` is built with a `message` starting with `jj `, then an assertion fails.
- Given the toast's Undo, the inspector's Squash, a Bookmarks row's Track and Add remote, when their tooltips are read in widget tests, then each holds its sentence and its command and none holds the label.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 33 findings — high 0, medium 0, low 25, false 4, maybe-false 4
- findings:
  - `[low]` `[patch]` (blind) The `jj ` guard also fires on `mono` tooltips, whose message is jj's own verbatim text — guard now skips `mono`; test added.
  - `[false]` `[reject]` (blind) The guard is narrower than AC1 (flags, repeated labels pass) — the story defines the guard exactly as "does not start with `jj `"; AC1 is met by the rewritten sites, not by the guard.
  - `[low]` `[patch]` (blind) Many new sentences have no test (Commit, Commit all, Save, squash confirm, Undo timeline, Clone, Push fix-its and chips, view rows, filter footer, stale well, Untrack, Delete) — grouped with the verification-gap rows below; tests added there.
  - `[low]` `[reject]` (blind) "Not the label" assertions are case-sensitive (`Squash` vs "squash" in the Git hint) — the lowercase word sits in the Git term the story asks for; the tests guard against the label repeated as the first line, which is what the rule forbids.
  - `[low]` `[patch]` (blind) The top bar's New change shows a hard-coded `jj new` while the UI shows commands in full with the change id — now `GraphNew(parents: [short id of @]).command`, `jj new` only without @. The missing disabled reason is pre-existing (no reason exists today).
  - `[low]` `[reject]` (blind) Remote and Allow chip sentences ignore the toggle state; the default chip has no `cmd`; "no flag" fact dropped — the sentence says what an on chip does, as the bulk chips' tooltips do; a default remote has no flag to show.
  - `[low]` `[reject]` (blind) The stale search well shows `stale.command` as `cmd` though the field does not run it — the command under a disabled reason is the fix that reason points to, as the stale notice beside it shows; before, the same command was the message.
  - `[low]` `[reject]` (blind) Track has three wordings (open toast, rows, Push fix-it) — each says the consequence in its own context (future fetches, a fetch moves it, the push can move it); one verb, no competing term.
  - `[low]` `[patch]` (blind) Track sentences assume a local bookmark exists; on a remote-only ref `track` creates it — reworded to "Makes a local bookmark (tag) of this name follow this remote one: a fetch moves it".
  - `[low]` `[patch]` (blind) Sentences lean on `@`; `tipCommitAll` uses @ for two commits — `tipCommitAll` reworded ("Records all your work under this description and starts a new, empty @ on top"); the other uses of @ follow the DS card ("Starts an empty change on top of @.").
  - `[false]` `[reject]` (blind) `refActionTooltip`'s `throw` is reachable in release; the helper lacks new-here/delete — both callers pass only `trackAction`, which is one of the four track/untrack actions (`list_model.dart:500`, `graph_search_index.dart:358`); placing new-here/delete keys at the callers changes nothing observable.
  - `[low]` `[reject]` (blind) `ZsToastAction.cmd` is optional — every call site passes one; a required field adds API churn for no user-facing gain.
  - `[low]` `[reject]` (blind) New ARB keys use a `tip*` prefix unlike `<feature>Tooltip` — cosmetic naming; the keys group the sentences of this rule.
  - `[low]` `[reject]` (blind) "(Git: commit --amend)" for describe is imprecise — it is where a Git user goes to fix a message; with nothing staged it is exactly a message change.
  - `[low]` `[patch]` (blind) Widgetbook knob default "Choose what to push to origin" lacks the final period — period added. The `KnobsBuilder` local was needed for the analyzer in a touched line (rejected as scope creep).
  - `[low]` `[patch]` (edge) `GraphStale.command` is `''` without a hint, so the stale well's bubble draws an empty command line — `cmd` is null when empty.
  - `[low]` `[reject]` (edge) The guard fires on a file path tooltip such as `jj notes.md` — debug-only, needs a root file named "jj …"; the story defines the guard as "does not start with `jj `", and a narrower pattern would still match such a name.
  - `[false]` `[reject]` (edge) With no actions runner the Squash rows are off without a reason and the Squash label shows its sentence — pre-existing (no reason exists without a runner; before, the tooltip was the command); only tests and the catalogue have no runner.
  - `[low]` `[patch]` (verification-gap) Sync toasts' Retry and Undo `tooltip`/`cmd` never asserted — assertions added in `sync_model_test.dart`.
  - `[low]` `[patch]` (verification-gap) Describe Save, squash confirm, Commit and Commit all tooltips unasserted — expectations added in `graph_inspector_test.dart`.
  - `[low]` `[patch]` (verification-gap) Bookmarks Delete/Untrack/tag Track sentences unasserted — expectations added in `list_rail_item_test.dart`.
  - `[low]` `[patch]` (verification-gap) Push sheet fix-it, remote chip and Allow chip sentences unasserted — expectations added in `push_sheet_test.dart`.
  - `[low]` `[patch]` (verification-gap) Stale well without a message, view rows and filter footer unasserted — tests added in `graph_search_field_test.dart`.
  - `[low]` `[patch]` (verification-gap) Undo timeline Undo/Redo/Restore and Clone sentences unasserted (filed `defer`) — cheap, patched: expectations added.
  - `[low]` `[patch]` (verification-gap, other) Empty `stale.command` draws an empty command line — same entry as the edge row above.
  - `[low]` `[reject]` (verification-gap, other) The guard fires on file-path tooltips starting `jj ` — same as the edge row above.
  - `[low]` `[reject]` (intent) The witnesses read widget fields, not the hovered bubble; the real-app check is not run — `ZsTooltip` renders `message` over `cmd` (covered by `zs_tooltip_test`); the real-app check stays a recorded residual risk.
  - `[low]` `[reject]` (intent) Case-sensitive "not the label" checks — same as the blind row above.
  - `[low]` `[reject]` (intent) The menu non-goal is applied two ways (Squash menu row loses its tooltip, search view rows gain a sentence) — the view rows are field-list rows, not `ZsMenuItem`s, and their tooltip was the command alone; the Squash row already shows the command as its hint.
  - `[false]` `[reject]` (intent) The guard misses flags, labels and missing `cmd` — the story's guard is exactly the `jj ` prefix.
  - `[maybe-false]` `[reject]` (intent) The story's `graph_inspector.dart:4404/4508` may not map one-to-one to the composer's Discard and run — every command tooltip in `graph_inspector.dart` was checked by a scan of `message:`/`tooltip:` with a command; if a site were missed it would be low (one tooltip).
  - `[maybe-false]` `[reject]` (intent) The default remote chip is the one rewritten tooltip without a command line — there is no flag for a default remote; would be low if true.
  - `[maybe-false]` `[reject]` (intent) Widgetbook `_tooltipInteractive` refactor is outside the story — the knob default and label had to follow the rule; the local came from the analyzer; low if true.
  - `[maybe-false]` `[reject]` (intent) Enabled controls now always carry `cmd`, beyond "as today" — that is the DS rule ("then the command"); low if true.

## Design Notes

- **Guard in `build`, not the constructor:** `ZsTooltip`'s constructor is `const`; an assert there may only use constant operations, and `String.startsWith` is not one.
- **Menu rows:** the inspector's Squash menu row had `tooltip: disabled ?? command`, a tooltip of only its own command beside the same command as the row's hint. The guard forces a choice; dropping the enabled tooltip keeps menus as the story's non-goal describes them (label with the command as hint).
- **Toasts:** `ZsToastAction` carried its command as its tooltip; it gains `cmd` so its tooltip can be the sentence, the same two parts as every other tooltip.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test` -- green.
- `cd app && flutter gen-l10n && flutter test` -- green.
- `cargo make --allow-private test-ui-analyze`, `test-dart-analyze` -- 0 findings in changed code.
- `dart format --set-exit-if-changed lib test` in `packages/zanshin_ui` and `app` (plus `app/widgetbook`) -- no changes.

**Manual checks (if no CLI):**
- Real app (Marionette): the toast's Undo, Squash and the sync island's Fetch each say in words what happens (not run in this loop; recorded as not run).

## Auto Run Result

Status: done

**Summary.** Every app tooltip on a control that runs a jj command now shows a plain sentence about what happens to the user's work (or the disabled reason) as its first line, with the command on the command line; none repeats the label or shows a command or flag alone. `ZsTooltip` asserts in debug that a non-`mono` `message` does not start with `jj `. `ZsToastAction` gains `cmd`, so toast actions (Undo, Redo, Retry, Track) show the sentence over the command. The inspector's Squash menu row lost its enabled tooltip (its command is the row's hint). The top bar's New change shows the real command with @'s id.

**Files changed.**
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` -- the guard; `message`/`cmd` docs.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- `ZsToastAction.cmd`, passed to the action's tooltip.
- `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart`) -- 36 `tip*` sentences; `syncFetchTooltip`, `newChangeTooltip` rewritten; `pushSheetRemoteDefault`/`pushSheetRemoteFlag` replaced.
- `app/lib/src/features/graph/ref_action_tooltips.dart` (new) -- Track/Untrack sentences shared by the Bookmarks rows and the graph search.
- `app/lib/src/features/sync/sync_model.dart`, `graph/graph_toasts.dart`, `home/open_report_toast.dart` -- toast actions.
- `app/lib/src/features/graph/new_change_button.dart`, `graph_inspector.dart`, `graph_search_field.dart`, `stale_notice.dart` -- New change, inspector actions/forms/composer, search ref buttons/view rows/filter footer/stale well, Update working copy.
- `app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart`, `settings/settings_remotes_group.dart`, `bookmarks/bookmark_row_tile.dart`, `sync/push_sheet.dart`, `projects/projects_window.dart` -- Undo timeline buttons, Add remote, row buttons, Push fix-its/remote chips/Allow chips, Clone.
- `app/widgetbook/folders/controls.dart`, `graph.dart` -- catalogue examples follow the rule.
- Tests: `zs_tooltip_test`, `zs_toast_test`; app `graph_toasts`, `sync_model`, `graph_inspector`, `list_rail_item`, `settings_remotes_group`, `push_sheet`, `graph_search_field`, `stale_notice`, `graph_view_controls`, `home_page`, `shell_toasts`, `undo_timeline_rail_item`, `projects_window`.

**Review findings.** 33 findings (high 0, medium 0, low 25, false 4, maybe-false 4). Patched (all low): guard skips `mono`; New change shows the real command; empty stale command gives no command line; Track sentences cover a remote-only ref; Commit all no longer uses @ twice; catalogue knob period; tests for every new sentence group (sync toasts, inspector forms and composer, Bookmarks Delete/Untrack/tag Track, Push chips and fix-its, stale well without message, view row, filter footer, Undo timeline, Clone). Deferred: none. Rejected, with reasons in the triage log: guard scope (story-defined), file paths starting `jj ` (debug-only, story-defined guard), case-sensitive label checks, chip sentences vs toggle state, stale well command, three Track wordings, `refActionTooltip` throw (unreachable), optional `cmd`, `tip*` naming, describe's Git hint, widgetbook local, no-runner Squash state (pre-existing), field-level witnesses, menu treatment, inventory mapping, default chip without `cmd`, `cmd` on enabled controls.

**Follow-up review recommendation:** false. Patched entries: high 0, medium 0, low 15.

**Verification performed (gate rule: targeted checks only, no `cargo make test` / `test-full` / `coverage`).**
- `cd packages/zanshin_ui && flutter test` -- 519 passed (after the review patches).
- `cd app && flutter gen-l10n && flutter test` -- 2913 passed, 7 skipped (the existing skips), after the review patches.
- `cargo make --allow-private test-ui-analyze`, `test-dart-analyze` -- 0 findings in changed code each.
- `dart format --set-exit-if-changed` on `packages/zanshin_ui` (`lib`, `test`) and `app` (`lib`, `test`, `widgetbook`) -- no changes.
- No Rust, FFI or schema change: no cargo test, clippy, fmt, codegen or parity run needed.
- Not run: the Marionette real-app check (toast Undo, Squash, Fetch) and the catalogue look against the DS cards.

**Residual risks.**
- The guard fires in debug on a non-mono tooltip whose text starts with `jj ` from user data, e.g. a root file named `jj notes.md` whose row tooltip shows.
- Tooltips outside the scanned sites (built without `ZsTooltip(message:` / `tooltip:` / `cmd:` text near each other) could still break the rule; the scan was textual.
- The sentences were not seen in the running app.
