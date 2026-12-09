---
title: 'The notifications list names the bookmarks and tags that Fetch and Reload found changed'
type: feature
ticket: 70
created: '2026-12-09'
status: done
baseline_revision: '2028ca4823c3518a82e37a40f7c9131a159cb0fb'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-notifications-list-names-the-bookmarks-and-tags-that-fet.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      Question for Ralph: jj's name lines wrap in the notifications list at its usual widths, so their padding no longer lines up and 20 names take far more than the ~320 px the limit of 20 assumed. Keep wrapping, or keep each line whole and scroll the names sideways as a jj diagram does (and then re-check the limit)?
    evidence: |-
      A 39-character line such as `bookmark: main@origin [updated] tracked` is about 270 px in `ZsType.id` (11.5 px mono), against about 254 px of text width in a 320 px panel or the bell's callout; longer names (`feat/onboarding@origin`) wrap at every width. Seen in the catalogue (`notifications/list/with-names`) and in the DS card. The limit of 20 (decision of 2026-12-09) was reasoned as "about 320 px", one line per name.
    location: >-
      app/lib/src/features/notifications/notifications_rail_item.dart (_listSpan); design_system/components/overlays/overlays.css (.zs-notif-names)
    severity: low
  - summary: >-
      For Ralph to see: a warned Reload that names changed refs no longer has the replace kind, so a later warned Reload keeps its row (and its toast) instead of replacing it; only a warned Reload that names nothing is still replaced.
    evidence: |-
      Needed for criterion 7 (the names stay). Visible effect: after a Reload that found changes on origin while upstream refused, a next Reload where both remotes refuse shows two warning toasts, not one. sync_island_test "a remote that refuses: a warning with git's reason beside what the other answered; it keeps its number" was adjusted to expect that. ShellToastKind's doc already exempts results that carry jj's warnings (fetched, pushed); a Reload with names now joins them.
    location: >-
      app/lib/src/features/sync/sync_model.dart (_reloadedEntry, kind)
    severity: low
    resolved: >-
      2026-12-09 — decided (Ralph): keep it; the two toasts report different results, and both rows keep their text.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** After a Fetch or a Reload the message says only how many bookmarks changed; a Fetch that changed only tags says just "Fetched from origin". The toast must stay short, but the list behind the bell has room and nothing there names the refs.

**Approach:** A message may carry a text for the list alone: its message, jj's lines of the changed refs (`bookmark: main@origin [updated] tracked`) in mono, then its warnings or reasons. Fetch and Reload build it from the names they already hold, fixed when the message comes; the toast keeps its text and height.

## Boundaries & Constraints

**Always:**

- The ticket's criteria 1–9 hold with their texts, verbatim (story file in `context:`).
- A line is jj's (`print_imported_changes` / `RefStatus::output`, `git -C ../jj show v0.48.0:cli/src/git_util.rs`): `<kind>: <symbol padded to the widest symbol of its group> [<new|updated|deleted>] <tracked|untracked>`. The symbol is `remoteBookmarkSymbol(name, remote)` (`graph_actions.dart`; jj's `RemoteRefSymbol` quotes the same way). Reload's lines stop after the bracket.
- The order is the result's: a fetch's `changedBookmarks` then `changedTags` (jj-lib's order); Reload's remotes in `_RemoteCheck.remotes` order, each remote's `RemoteRefChange` list as it comes (bookmarks, then tags, by name). No sorting in Dart.
- The toast's build, text, `maxLines`, `lead` and tooltip stay exactly as today. Messages without names render as today.
- All user-facing text goes through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`; the generated files are committed). Comments name no story or ticket.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks and subagents run in the foreground, in the same turn (raise the timeout); only the catalogue app may run in the background, never waited on by a notification, and it is stopped at the end. The implementer does not commit: the workflow commits at its end, on `main`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No Rust, FFI or schema change. No names that open a commit in the graph, no message from the check in the background, no change to push messages, the Fetch button's number or tooltip.
- Publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 | Fetch, bookmarks and tags | `main@origin` updated tracked, `feat@origin` new untracked, tag `v1@origin` new untracked | toast "Fetched from origin · 2 bookmarks changed" as before; unfolded row: the message, then `bookmark: feat@origin [new] untracked`-style lines in the result's order, symbols padded per kind, in mono | – |
| R19 | Fetch, tags only | tag `v1@origin` new | toast "Fetched from origin"; row names `tag: v1@origin [new] untracked` | – |
| R19 | Fetch with a warning | names and jj's warning | unfolded: message, names, then the warning in `--warn` on its own line; folded: message and the first name | – |
| R19 | Reload, two remotes | origin 2 bookmarks moved, upstream 1 tag created | toast text as before; row: message, `bookmark: b0@origin [updated]` …, `tag: v0@upstream [new]` | a remote that could not be checked: its reason after the names |
| R19 | Many names | 25 changed refs | unfolded: 20 lines, then "… and 5 more" | – |
| R19 | Kept | a later Fetch or Reload; the project closed and the list shown again | the earlier row keeps its names | – |
| R19 | VoiceOver, folded | row with names | the row's text is read whole: message, every name line shown unfolded, warnings | – |
| R19 | Nothing changed / no names | "Nothing changed.", a Reload without remote changes | row exactly as today | – |

</intent-contract>

## Code Map

- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellToastEntry` (:272, `@immutable`, const ctor): add the optional list-only text (Design Notes). `toastWithWarnings` (:923) paints warnings in `--warn` only when it has a text; the row's warnings after the names need the same paint without a text -- extend it rather than copy it.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- `_Row` (:232) builds the toast via `entry.build` and reads `toast.message`; `_RowBody` (:299) folds to `_foldedLines` = 2 via `_exceeds`, picks mono when the tooltip repeats jj's text, uses `JjMessageText` for diagrams and `JjMessage.spoken` for VoiceOver; `_RowFooter` shows "Show more" when `open != null`. The bell's callout (`_NotificationsPreview`) uses the same `_Row`, so criterion 8's callout follows.
- `app/lib/src/features/sync/sync_model.dart` -- `_fetchedEntry` (:866), `_reloadedEntry` (:833), `_reportReload` (:710: `parts` end with `?failed`, the reasons), `_showReload` (:735), `_RemoteCheck.changes/remotes` (:52). Imports `graph_actions.dart` already (`remoteBookmarkSymbol`).
- Bridge types (read only): `GitRefUpdate {name, remote, kind: GitRefUpdateKind.created|updated|deleted, tracked}` (`packages/zanshin_core/lib/src/ffi/git.dart:156`), `RemoteRefChange {kind: RemoteRefKind.bookmark|tag, name, change: RemoteRefChangeKind.moved|created|deleted}` (`remote.dart:94`); Reload's remote is the map key. jj's words: created→`new`, moved/updated→`updated`, deleted→`deleted`.
- `app/lib/l10n/app_en.arb` -- `notifications*` keys at :279–303; add the "… and ‹n› more" text there.
- Tests: `app/test/features/sync/sync_island_test.dart` (`_Rig`: island + `ShellToastView`; `rig.click('sync-fetch')`, `rig.click('graph.reload')`, `closeProject()`, `_changes`, `_twoRemotes`); `app/test/helpers/fake_remote_sync.dart` (`fetchResult` builds only updated tracked bookmarks, no tags: extend it or build `GitFetchResult` in the test); `app/test/features/notifications/notifications_rail_item_test.dart` (`_Rig.report`, `hoverBell`, `toggleBell`, `_texts`, `spokenIn` from `helpers/jj_marker.dart`). `NotificationsRailItem(...).panel` can be pumped beside the toast view in the island rig (`ShellRailItem.panel`).
- Catalogue: `app/widgetbook/folders/notifications.dart` (`List` use cases).
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/overlays/Notifications.{prompt.md,jsx,d.ts}`, `notifications.card.html`, `overlays.css` (`.zs-notif-*` :73–99), `_ds_bundle.js` (Notifications block :4172–4252, rewritten by hand; the header's `sourceHashes` entry for `components/overlays/Notifications.jsx` is the first 12 hex of its sha256), `readme.md` (one dated line after the last entry). How: `.claude/skills/design-artifacts/SKILL.md`.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/sync/sync_island_test.dart` -- witnesses first, red: the rig optionally shows the notifications list (`NotificationsRailItem(...).panel`) beside the toasts; tests per the story's Verification list (Fetch bookmarks+tags with kinds/order and unchanged toast text; Reload on two remotes; tags only; 25 refs → 20 lines + "… and 5 more"; names before a warning and folded = message + first name; a later Fetch and a closed project keep the names; VoiceOver reads the names while folded).
- [x] `app/test/features/notifications/notifications_rail_item_test.dart` -- the callout shows a names row folded as the list does (criterion 8).
- [x] `app/lib/src/features/shell/shell_toasts.dart` -- the list-only text on `ShellToastEntry`; `toastWithWarnings` able to paint warnings in `--warn` without a text.
- [x] `app/lib/src/features/notifications/notifications_rail_item.dart` -- render it (Design Notes).
- [x] `app/lib/src/features/sync/sync_model.dart` -- jj's lines for Fetch and Reload, fixed when the entry is made; Reload passes its reasons apart from its parts, the toast text unchanged.
- [x] `app/lib/l10n/app_en.arb` + `flutter gen-l10n` -- "… and {count} more".
- [x] `app/widgetbook/folders/notifications.dart` -- a list use case with a Fetch row with names and a warning, and one with 25 names.
- [x] design system files -- `Notifications` takes the names (and what follows them), folds to message + first name, caps at 20; prompt rule, `.d.ts`, card row, CSS, bundle block + hash, readme line.

**Acceptance Criteria:**

- R19: WHEN a Fetch or Reload message with changed refs shows in the list and its row is unfolded, the system shall show the message, then one mono jj line per ref (at most 20, then "… and ‹n› more"), then the warnings or reasons.
- R19: WHILE such a row is folded, the system shall show the message and the first line only, with "Show more", and VoiceOver shall read every line.
- R19: WHEN the toast of such a Fetch or Reload shows, the system shall show the same text and height as before.
- R19: WHEN a later Fetch or Reload runs or the project is closed and its list shown again, the system shall keep the earlier row's lines.

## Implementation Notes

- Carrier: `ShellListText` record and `ShellListTextBuilder` typedef in `shell_toasts.dart`; `ShellToastEntry.listText`. `toastWithWarnings(..., warn: true)` paints the warnings in `--warn` without a text.
- Row: `_RowBody` now picks a `_RowText` record from `_toastText` (as before) or `_namesText`; `_listSpan` composes message, names (`ZsType.id`), "… and n more", `after`. Folded names rows carry the unfolded plain text as `semanticsLabel`; no tooltip on a names row.
- Fetch: names computed once in `_fetchedEntry` (`_refLines`, `_fetchedRef`), padding by `String.length` with a `shortcut:` comment. Reload: `_RemoteCheck.changedLines` (`_kindWord`, `_checkedRef`); `_reportReload` hands `failed` to `_showReload`/`_reloadedEntry` as `reasons`; the toast text is `[...parts, ?reasons]` as before, the row's `after` is the reasons in `ZsType.id`. "Up to date" still needs no failure (`failed == null` added to its condition, since the reasons left `parts`).
- Test stand-in: `fetchResult` in `fake_remote_sync.dart` takes `updates` and `tags` (`GitRefUpdate`s with any kind and tracked state).
- DS: `Notifications` takes `names` and `after`; new `.zs-notif-names`, `.zs-notif-after`, `.zs-notif-warn`; the card gained a Fetch row with names and a warning, viewport 1100×1098 → 1100×1350 (measured); bundle block by hand, hash `3a17920adefb`.

## Plan Change Log

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 25 findings — high 0, medium 4, low 12, false 9, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind) A warned Reload with names has `kind: syncReloadReadFailed`, so a later warned Reload replaces its row and the names vanish ("2×" on a row naming other refs) — real: `ShellToasts.show` removes an entry whose `_repeats` matches the kind (shell_toasts.dart:76); breaks criterion 7. Patch: the kind only when there are no names; witness test with two warned Reloads.
  - `[low]` `[defer]` (blind) jj's mono lines wrap in the 320 px panel and callout, so the padding loses its columns and 20 names take more than the ~320 px the limit assumed — real (a 39-character line is about 270 px against about 254 px of text width); whether to keep wrapping or scroll the names sideways like a diagram is a design decision the intent does not settle: deferred as a question for Ralph.
  - `[low]` `[patch]` (blind) The DS prompt, readme and `.d.ts` say "padded to the widest of its kind", but Reload pads per remote — doc wording corrected (Fetch across its remotes, as jj; Reload within each remote).
  - `[false]` `[reject]` (blind) The folded message of a names row is no longer held to two lines — criterion 5 says a folded row shows the message and the first name; showing the whole message is the intent.
  - `[false]` `[reject]` (blind) Reload's reasons are not in `--warn` while Fetch's warnings are — before this change the warned Reload row showed its reasons in the text colour (mono); the row keeps that look. No regression.
  - `[low]` `[reject]` (blind) No Reload sample in the DS card, prompt or catalogue — criterion 9 asks for rows as in criteria 1, 4 and 5 (Fetch line, cap, order); a Reload sample is extra work, not a defect anyone meets.
  - `[low]` `[patch]` (blind) The fold branch for one name plus `after` is untested — covered by the new two-warned-Reloads test (one name each plus a reason).
  - `[low]` `[patch]` (blind) `ShellToastEntry`'s class doc still says the row reads the same `ZsToast` — doc corrected.
  - `[low]` `[patch]` (blind) The DS drops `after` without names and `.d.ts` does not say so — `.d.ts` says `after` shows only with `names`.
  - `[low]` `[patch]` (blind) `_refLines` walks its lazy iterable twice — takes a `List`, callers convert once.
  - `[low]` `[patch]` (blind) The DS card's new row `id: 6` breaks newest-first numbering — ids renumbered.
  - `[low]` `[patch]` (blind) `said(context, parts)` shadows the outer `parts` in `_reloadedEntry` — parameter renamed.
  - `[medium]` `[patch]` (edge) = the first blind finding (warned Reload kind replaces the row) — same root cause, same patch.
  - `[low]` `[defer]` (edge) = the wrapping finding — same root cause, deferred with it.
  - `[false]` `[reject]` (edge) An empty `names` list in `ShellListText` leaves an empty mono line — no producer builds one: both `_fetchedEntry` and `_reloadedEntry` set `listText` only when `names` is not empty; the catalogue samples have names.
  - `[medium]` `[patch]` (edge, claim) AC 4 "keep the earlier row's lines" fails for a later warned Reload — same root cause as the first finding, same patch.
  - `[medium]` `[patch]` (verification-gap) No test pins that a Fetch or Reload row without names renders as today — patch: a `list: true` test with a reason-only Reload and a "Nothing changed." Fetch; rows equal the toasts' texts, no fold button.
  - `[false]` `[reject]` (intent) Order "each by name" rests on the upstream order; tests feed sorted input — the intent says "jj's order"; the diff passes jj-lib's and `remote_changes.rs`'s order through unchanged, which their own Rust tests own. No bad outcome here.
  - `[false]` `[reject]` (intent) "Closed and opened again" is exercised as close plus the list shown over the same `ShellToasts` — the names live in the entry, made once; the per-project list that a reopen shows again is the existing kept object (Notifications rule "One list per project"), unchanged here.
  - `[false]` `[reject]` (intent) Toast height checked by proxy (`maxLines`, text) — the toast's build, text, `maxLines`, `lead` and tooltip are unchanged code paths; no different height is reachable.
  - `[false]` `[reject]` (intent) The callout test uses a hand-built `listText`; VoiceOver tested in the panel only; >20 names read as 20 plus "… and n more" — the callout and the panel use the same `_Row`; VoiceOver reads what the unfolded row holds, which is the reading the criteria support.
  - `[low]` `[patch]` (intent) The folded Reload row with a reason is untested — covered by the new two-warned-Reloads test.
  - `[low]` `[reject]` (intent) The DS card does not show the 20-cap; the prompt example's "1 bookmark changed" beside a bookmark and a tag — the cap is in the component, `.d.ts` and prompt; showing it in the card needs 21 rows of filler. The example's count is bookmarks only, as in the app.
  - `[false]` `[reject]` (intent) The callout witness was red against a half-built change — it was red with the row's rendering of `listText` absent, which is the change that test is a witness for.
  - `[false]` `[reject]` (intent) `toastWithWarnings` gains `warn:`, `fetchResult` gains `updates`/`tags`, two catalogue cases — none contradicts the intent; the default keeps every other caller's behaviour.

## Design Notes

- **Carrier.** `ShellToastEntry` gets one optional field, a builder of the list's text, for example `final ShellListText Function(BuildContext context)? listText;` with `typedef ShellListText = ({InlineSpan message, List<String> names, InlineSpan? after});`. Null means the row reads `toast.message` as today. The names are computed when the entry is made (from `result` / the check's maps), so later fetches and a closed project cannot change them; only l10n and colours are read at build.
- **Row.** With `listText`: unfolded text = `message`, `\n`, the first 20 names joined `\n` in mono (`ZsType.id`'s family, as `toastWithWarnings` paints jj's multi-line text), then `\n… and ‹n› more` in the row's style when more, then `\n` + `after`. Folded = `message` + `\n` + first name, no line cap. "Show more" exists when there is more than one name or an `after`. The folded `Text.rich` gets the unfolded plain text (or `JjMessage(...).spoken` when it has a diagram) as `semanticsLabel`. No tooltip on such a row: it shows everything. Keep `JjMessageText` for an unfolded text with a diagram, fed the composed span.
- **Fetch.** `message` = today's `text` (without warnings); `after` = the warnings painted as the toast paints them, in `--warn`, joined " · ", null without warnings. Lines: per kind, pad each symbol to the widest of that kind (`String.length`; shortcut comment: jj pads by display width, fine for ASCII names), then ` [kind] tracked|untracked`.
- **Reload.** `_reportReload` hands the reasons (`failed`) to `_showReload`/`_reloadedEntry` apart from `parts`; the toast text stays `[...parts, ?reasons].join(' · ')`; the row's `message` is `parts.join(' · ')`, `after` the reasons. Lines per remote in `check.remotes` order, padded per kind within each remote. `listText` only when there are names.
- Example, Fetch with a warning, unfolded:
  ```
  Fetched from origin · 2 bookmarks changed
  bookmark: feat@origin [new] untracked
  bookmark: main@origin [updated] tracked
  tag: v1@origin [new] untracked
  Failed to import some Git refs
  ```

## Verification

**Commands:**

- `cargo make test-app test/features/sync test/features/notifications test/features/shell test/features/home test/widgetbook test/l10n test/architecture` -- expected: all pass (note any failure that also fails on the baseline).
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed .` in `app` -- expected: 0 changed.

**Manual checks:**

- Catalogue (`flutter run -d macos -t widgetbook/main.dart` in `app`, Marionette): the new notification use cases, night and paper, folded and unfolded; stop the app afterwards.
- The DS card and component read against the app's row (source comparison; the cards need a web server).

**Verification notes (2026-12-09):**

Witnesses (each seen red before the change):

- `sync_island_test` "a Fetch: jj's line per changed bookmark and tag, …" -- red: `notification-fold-0` not found (no "Show more", the row had only the message).
- `sync_island_test` "a Reload: jj's line per ref its check found, …" -- red: `Actual: '2 bookmarks changed on origin · 1 tag changed on upstream · Could not check fork: …'` (no lines).
- `sync_island_test` "a Fetch that changed only tags names them" -- red: `Actual: ['Fetched from origin']`.
- `sync_island_test` "25 changed refs: 20 lines, then "… and 5 more"" -- red: `notification-fold-0` not found.
- `sync_island_test` "jj's warning follows the names; folded, …, and VoiceOver reads all" -- red: `Actual: ['Fetched from origin · 2 bookmarks changed · Failed to import some Git refs']`.
- `sync_island_test` "a later Fetch and Reload and a closed project keep the names of an earlier row" -- red: `Actual: ['1 bookmark changed on origin', 'Fetched from origin · 1 bookmark changed', …]`.
- `sync_island_test` "a later warned Reload keeps the row of an earlier one: …" (review fix: a warned Reload with names had `ShellToastKind.syncReloadReadFailed`, so the next one replaced its row) -- red: `Actual: ['1 bookmark changed on origin\nbookmark: second@origin [updated]']` (the first row gone). Fix: the kind only when the Reload names no ref. The older test "a remote that refuses: …" now expects that first warned Reload (it names refs) to keep its toast beside the later one without names.
- `sync_island_test` "a Fetch and a Reload without names show their toast's text, with nothing to unfold" -- pins today's rendering, no behaviour change (green from the start).
- `notifications_rail_item_test` "a row with names is the list's: …" (the callout) -- red after the carrier existed, before the row rendered it: `Actual: ['Fetched from origin · 2 bookmarks changed']`.

Checks run:

- `cargo make test-app test/features/sync test/features/notifications test/features/shell test/features/home test/widgetbook test/l10n test/architecture` -- 1249 passed (one intermediate red: the l10n guard flagged two `'\n'` literals; marked `// l10n-ignore: line break`, rerun green).
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after splitting `_RowBody.build` and `changedLines` for the complexity rules).
- `dart format --set-exit-if-changed .` in `app` -- 0 changed.
- `node --check _ds_bundle.js` -- syntax OK.
- Catalogue (Marionette): `notifications/list/with-names` night, folded and unfolded; `notifications/list/many-names` paper, unfolded. Names in mono, warning in `--warn` after them. App stopped afterwards.
- DS card in the Browser pane (`design-system-preview`): night and paper, folded and unfolded row with names; page height measured for the viewport. Server stopped afterwards.
- After the review's patches (orchestrator, same commands): `cargo make test-app test/features/sync test/features/notifications test/features/shell test/features/home test/widgetbook test/l10n test/architecture` -- 1251 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed .` in `app` -- 0 changed. `Notifications.jsx` and the bundle were not touched by the patches.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust, FFI or schema change, so no cargo checks apply.

## Auto Run Result

Status: built

**Summary.** The notifications list names each bookmark and tag a Fetch or a Reload changed, one jj line per ref in mono (`bookmark: main@origin [updated] tracked`; Reload's lines stop after the bracket), in the result's order, padded as jj pads. Folded, a row shows the message and the first name, and VoiceOver reads every line; unfolded, at most 20 names, then "… and n more", then jj's warnings (in `--warn`) or the reasons a remote could not be checked. The names are fixed when the message comes. Toasts keep their text and height; messages without names render as before. A warned Reload that names refs no longer has the replace kind, so a later warned Reload keeps its row.

**Files changed.**
- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellListText`, `ShellListTextBuilder`, `ShellToastEntry.listText`; `toastWithWarnings(warn:)`; kind docs.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- a row renders the list's text with names (fold, cap, VoiceOver).
- `app/lib/src/features/sync/sync_model.dart` -- jj's lines for Fetch and Reload; Reload's reasons apart from its parts; no replace kind for a Reload with names.
- `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart`) -- `notificationsMoreNames`.
- `app/widgetbook/folders/notifications.dart`, `app/test/widgetbook/catalogue_smoke_test.dart` -- use cases "With names", "Many names".
- `app/test/features/sync/sync_island_test.dart`, `app/test/features/notifications/notifications_rail_item_test.dart`, `app/test/helpers/fake_remote_sync.dart` -- witnesses and the rig's list; `fetchResult` takes `updates`/`tags`.
- Design system (repo only): `Notifications.{jsx,d.ts,prompt.md}`, `notifications.card.html`, `overlays.css`, `_ds_bundle.js` (block + hash `3a17920adefb`), `readme.md`.

**Review.** 25 findings (medium 4, low 12, false 9). Patched: the warned-Reload replace kind (medium, three lens rows plus its witness), the missing pin for rows without names (medium), the one-name-plus-reason fold (covered by the new witness), the `ShellToastEntry` class doc, `_refLines` taking a `List`, the shadowed parameter, the DS padding wording, the `.d.ts` note on `after`, the card's id order. Deferred: name lines wrap at the list's widths (question for Ralph), and the visible effect of the kind change (two warning toasts where one replaced the other). Rejected: folded message not capped (criterion 5 wants it whole), Reload reasons not in `--warn` (as before), no Reload sample in the DS (not asked), empty `names` (no producer), order/reopen/height/callout/witness/outside-surface remarks of the intent audit (no bad outcome), the card not showing the 20-cap (in component, types and prompt).

**Follow-up review recommended:** false -- patched by verdict: high 0, medium 2 entries (the replace kind; the pin test). Two medium entries were patched, but the pin test only pins existing behaviour and the kind change has its own witness and was re-verified in the full app selection, so no unverified risk can be named.

**Verification.** See the verification notes above: 1251 app tests passed, analyzer 0 findings, format clean, catalogue and DS card checked by screenshot.

**Residual risks.** Name lines wrap in the 320 px panel and callout, so jj's padding is lost there and 20 names are tall (deferred to Ralph). Padding counts characters, not display width (`shortcut:` comment). Names use `ZsType.id` and stay regular weight on a new (semibold) row. The full gate runs at the end of the story loop.
