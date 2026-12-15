---
title: 'Bookmark and tag names without quotes in the interface; a copied name works in a jj command'
type: bugfix # feature | bugfix | refactor | chore
ticket: '114' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-15'
status: built # draft | ready-for-dev | in-progress | in-review | built | done | blocked | dropped
baseline_revision: 'fbf56cad243e8491f12e9e27958866f1934e9938' # the commit the work starts from, set before any code change
route: 'full' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'low' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: 'thorough' # none | quick | thorough — set by step-04
review_source: 'pinned' # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      The push sheet's "Rename mine…" chip shows a command that jj refuses for a name that needs jj's quotes.
    evidence: |-
      _Blocked builds `jj bookmark rename` from the raw name, so `fix/#123` shows `jj bookmark rename 'fix/#123' …`.
      jj 0.48.0 parses both arguments as revset symbols (parse_bookmark_name, cli/src/revset_util.rs).
      GraphBookmarkRename, which the app runs, spells them right. Older than this change; noted on ticket 14.117.
    location: >-
      app/lib/src/features/sync/push_sheet.dart:891
    severity: medium
    resolved: >-
      2026-12-15 — covered: Story 14.117's note names this fix.
  - summary: >-
      Copy name puts jj's quotes around a name outside ASCII, which needs none.
    evidence: |-
      copiedRefName uses revsetSymbol, which takes only ASCII names as plain. jj reads both spellings the same.
      Ticket 14.117 changes that function; a note there asks for a test of the copied text.
    location: >-
      app/lib/src/features/graph/graph_actions.dart, copiedRefName
    severity: low
    resolved: >-
      2026-12-15 — covered: Story 14.117 changes the function, and its note asks for the test.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** Zanshin shows some bookmark and tag names with the quotes jj's command syntax needs (`"fix/#123"@origin`) and others without. A copied name does the opposite: it lacks the quotes a jj command needs, so pasting `fix/#123@origin` behind `jj log -r` is a syntax error.

**Approach:** One shared function gives the name as the interface shows it, bare, and every place takes it. Copy puts the name on the clipboard as one shell word in jj's command spelling. Commands, revsets and jj's own text keep their quotes.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- What the app sends to jj, and what a click, Track, Untrack or a go-to acts on, stays as it is. Every shown `cmd` keeps jj's spelling.
- The marks behind a name on the card (`*`, `??`) stay. Names in jj's messages stay links to their bookmark or tag.
- The view of an operation's changes keeps the quotes of `jj op show` (its tests stay green, unchanged).
- A place that is right on current code: record the proof in the plan (BUG-09).
- Strings go through the ARB file. Comments say why and name no story, epic or ticket.
- Edit files with Edit/Write only: no `sed`, `perl`, `python`, `cat` or heredocs through Bash, and no inline scripts. Run every command synchronously, never in the background. Never edit git config, never push, never ask. Make no git commit: the parent run commits.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Workspace names (they keep `jjRefSymbol`).
- Merging or changing the functions that spell a name for a command or a revset (`revsetSymbol`, `remoteBookmarkSymbol`, `jjRevsetSymbol`, `trunkChoice`): that is ticket 14.117. Settings' trunk choices are revsets and keep their quotes.
- Publish the design system to claude.ai: only the files in the repo change.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 / BUG-01 | Card | Local `fix/#123`, unsynced; `my bm` on `up stream` | `fix/` + `#123` + `*`; `my bm@up stream` | — |
| R19 / BUG-01 | Already bare | Both names on `origin` in the card's menu, list, search, peek, inspector chip, Immutable page, split note | Bare, before and after | — |
| R19 / BUG-01 | Untrack | `foo--bar@origin` | Toast and bell: `Stopped tracking foo--bar@origin` | — |
| R19 / BUG-01 | Fetch, Reload in the bell | `foo--bar` on `up--stream` | `bookmark: foo--bar@up--stream [updated] tracked`, the name a link to its commit | — |
| R19 / BUG-01 | "Opened … isn't tracked" toast | jj reports `"a b"@origin` | `a b@origin`, still a link; tooltip and command keep jj's spelling | — |
| R19 / BUG-01 | Push sheet | Refused `fix/#123` on `origin` | Chip `Track fix/#123@origin`, its sentence and the help text bare; the command `jj bookmark track '"fix/#123"@origin'` | — |
| R19 / BUG-01 | Settings › Remotes | Rename or remove the remote `up--stream` | `main@up--stream` | — |
| R19 / BUG-02 | VoiceOver, tooltip | Card with `fix/#123*` and a tag `v1#2` | `Bookmarks: fix/#123*`, `Tags: v1#2` | — |
| R19 / BUG-03 | Undo, Redo | Track or untrack of bookmark or tag `foo--bar` | `Untrack foo--bar@origin`, as the toast names it | — |
| R19 / BUG-05 | Copy, list and inspector chip | `fix/#123@origin` / local `fix/#123` | `'"fix/#123"@origin'` / `'"fix/#123"'` | — |
| R19 / BUG-06 | Copy | `main@origin`, `foo--bar@origin` | Unchanged | — |
| R19 / BUG-05 | Copied text through a shell, then to jj | `fix/#123@origin` on another commit than `@` | jj answers that commit | The bare name is refused |

</intent-contract>

## Code Map

Paths are relative to the project root. `graph/` = `app/lib/src/features/graph/`, `features/` = `app/lib/src/features/`.

- `graph/graph_layout.dart` -- 253 `jjRevsetSymbol`, 261 `jjRefSymbol`, 267 `jjRemoteRefSymbol` (jj's spellings, stay). Put the shared functions here: every user already imports this file. 287-298 `GraphRef.display` (name, remote, sigil; used only by `render_graph_card.dart` 342, 473, 1229 for tooltip and VoiceOver).
- `graph/graph_card.dart` -- 551 `graphLegendParts`: splits the shown name; 552-554 quotes it today. `remote` is styled apart.
- `graph/graph_card_menu.dart` -- 792, 940: `display` by hand.
- `graph/graph_peek.dart` -- 358 by hand.
- `graph/graph_search_index.dart` -- 305 `GraphSearchRef.display` by hand (also the key of Recent: the text must not change).
- `graph/graph_toasts.dart` -- 551 `name(...)` with `jjRemoteRefSymbol`.
- `graph/graph_inspector.dart` -- 5412 `_Chip`: 5425 the internal menu key (stays), 5432 Copy, 5442 `semanticLabel` (the menu's VoiceOver name lacks the remote); 5518 the chip's text.
- `graph/graph_actions.dart` -- 751 `remoteBookmarkSymbol`, 755 `revsetSymbol`, 860 `shellQuote`: what Copy is made of. Put the copy function here.
- `features/bookmarks/list_model.dart` -- 552 `BookmarkRow.display` by hand.
- `features/bookmarks/bookmark_row_tile.dart` -- 529-533 the dim `@remote` behind the leaf's label; 596 Copy takes `row.display`.
- `features/bookmarks/ref_links.dart` -- 40 matches jj's spelling: stays.
- `app/lib/src/app/menu/app_menu_model.dart` -- 194-204, four `jjRemoteRefSymbol`.
- `features/sync/sync_model.dart` -- 1454-1462 `_refLine`.
- `features/sync/push_sheet.dart` -- 641 `pushSheetSplitNote` (joins in the ARB text, `app/lib/l10n/app_en.arb:3162`); 831-836 the Track chip's label and tip; 1513-1519 help texts. 886, 837-838 and `push_sheet_model.dart` 1061 are commands: stay.
- `features/home/open_report_toast.dart` -- 79-83: the one untracked bookmark, known only as jj's `NAME@REMOTE` text. 103-106 is jj's hint: stays.
- `features/settings/immutable_heads.dart` -- 156, 242, 258 `_remoteName` by hand.
- `features/settings/settings_window.dart` 603, `settings_remotes_group.dart` 900-901 -- `main@<remote>` by hand with `jjRefSymbol`.
- `features/projects/worker_project_repos.dart` -- 174 reads jj's output: stays. `features/settings/settings_view_model.dart` 911 `trunkChoice`: a revset, stays.
- Tests that pin the quotes today: `app/test/features/graph/graph_card_test.dart` 295-311, `graph_toasts_test.dart` 475, `app/test/app/menu/app_menu_model_test.dart` 681, `app/test/features/sync/sync_island_test.dart` 1296, `app/test/features/notifications/notifications_rail_item_test.dart` 1155.
- Copy tests: `app/test/features/bookmarks/list_rail_item_test.dart` 1178, `app/test/features/graph/graph_inspector_test.dart` 10008-10063 (`recordClipboard`, `rightClick`, `choose`).
- Other tests: `push_sheet_test.dart` 1010 (`Track main@origin`), `settings_remotes_group_test.dart` 516, `immutable_heads_test.dart` 300-344, `graph_peek_test.dart` 108-122, `graph_search_index_test.dart` 96-115, `graph_card_test.dart` 1185-1260 and 1621 (VoiceOver, tooltips).
- Real worker with Git refs made by hand: `app/test/features/projects/worker_project_repos_test.dart` 441-490 (`gitWithCommit`, `update-ref refs/remotes/…`, `repos.convert`).
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `readme.md` (copy rules from 175 on, sync log ends at 156), `components/overlays/Notifications.prompt.md` 23.

## Tasks & Acceptance

**Execution:**
- [x] `graph/graph_layout.dart`, `graph/graph_card.dart`, `graph_card_test.dart` -- add `shownRefName(String name, String? remote)`, `shownRefRemote(String? remote)` (`@remote` or empty, for the places that style it apart) and `shownRefSymbol(String symbol)` (jj's `NAME@REMOTE` text without its quotes); `GraphRef.display` and `graphLegendParts` use the first two -- card, tooltips, VoiceOver. The card needs a widget test for what it shows, besides the unit tests.
- [x] `graph_card_menu.dart`, `graph_peek.dart`, `graph_search_index.dart`, `graph_inspector.dart` (chip text, the chip menu's `semanticLabel`), `list_model.dart`, `bookmark_row_tile.dart`, `immutable_heads.dart` (drop `_remoteName`) -- take the shared function. Their shown text does not change (except the chip menu's VoiceOver name, which gains the remote): add `fix/#123` and `foo--bar` on `origin` to an existing test per place and record that it is green before the change too.
- [x] `app_menu_model.dart`, `graph_toasts.dart`, `sync_model.dart`, `open_report_toast.dart` and their tests -- bare names.
- [x] `push_sheet.dart`, `app/lib/l10n/app_en.arb` (split note: one placeholder for the joined name; then `flutter gen-l10n` in `app/`), `push_sheet_test.dart` -- bare in label, tip, help and note; the command as today.
- [x] `settings_window.dart`, `settings_remotes_group.dart` and tests -- `main@<remote>` through the shared function.
- [x] `graph/graph_actions.dart` (`copiedRefName(String name, String? remote)` from `shellQuote`, `remoteBookmarkSymbol` and `revsetSymbol`), `bookmark_row_tile.dart`, `graph_inspector.dart`, their widget tests -- Copy.
- [x] A real-worker test (beside `graph_actions_test.dart`'s or `worker_project_repos_test.dart`'s) -- the copied text of `fix/#123@origin`, unwrapped by `/bin/sh`, is a revset that answers that bookmark's commit, which is not `@`'s; the bare name is refused.
- [x] Design system `readme.md` (one rule beside the copy rules, one dated line in the sync log) and `Notifications.prompt.md` -- names are bare; quotes only in commands, revsets and jj's own text; Copy name gives a shell word.

**Acceptance Criteria:**
- R19 / BUG-01, BUG-02: The app shall show and speak each bookmark and tag name without added quotes in every place of the Code Map.
- R19 / BUG-04: The app shall keep jj's spelling in commands, revsets, jj's messages and the view of an operation's changes.
- R19 / BUG-07: A search through `app/lib` for name and remote joined by hand shall find only the shared functions, the spellings for jj (`jjRemoteRefSymbol`, `remoteBookmarkSymbol`, `trunkChoice`), the inspector's internal menu key and the reader of jj's output; the result is recorded in this plan.
- R19 / BUG-08: WHEN the test suite runs, each new regression test shall fail without its fix and pass with it.

## Implementation Notes

- `graph_layout.dart` has `shownRefName`, `shownRefRemote` and `shownRefSymbol`; `graph_actions.dart` has `copiedRefName`. Every place of the Code Map takes them. The functions that spell a name for jj are unchanged.
- The split note's text takes the joined name as `{symbol}`; the placeholder `tracked` is gone. The descriptions of the two *Copy name* strings say what is copied now.
- The design system was changed in the repo only, not published.

**BUG-07, the search through `app/lib`** (`@$…` and `@${…}` in Dart without the generated localizations, `}@{` in the ARB file, and `@` joined with `+`). A name and a remote are joined in six places:
- `graph_layout.dart`: `shownRefRemote` (the shared function) and `jjRemoteRefSymbol` (jj's spelling)
- `graph_actions.dart`: `remoteBookmarkSymbol` (jj's spelling)
- `settings_view_model.dart`: `trunkChoice` (a revset)
- `graph_inspector.dart`: the internal menu key
- `worker_project_repos.dart`: the reader of jj's output

The ARB file has none. `jjRemoteRefSymbol` is used only by `ref_links.dart` (matches jj's text) and `operation_changes_model.dart` (`jj op show`).

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 31 findings — high 0, medium 2, low 19, false 10, maybe-false 0
- findings (the lenses in launch order: blind hunter 14, edge-case hunter 3, verification gap 2, intent alignment 12):
  - `[low]` `[patch]` A copied local `fix/{a,b}` is a glob behind `jj bookmark delete` — real: delete takes name patterns, and no one spelling fits a pattern and a revset. Such names are very rare; the doc comment of `copiedRefName` now says so.
  - `[low]` `[reject]` A copied quoted name pasted back into Zanshin's filter or name sheet does not match — real, but Ralph decided that the clipboard holds the command's spelling; unwrapping pasted text would be a new feature for rare names.
  - `[low]` `[patch]` The copied name of a bookmark that shares its name with a tag means the tag — jj's own rule (decision 14.j); the doc comment now says so.
  - `[low]` `[defer]` `ümlaut` is copied with jj's quotes — the intent leaves the spelling functions to 14.117; noted on that ticket.
  - `[low]` `[reject]` Local `a@b` and `a` on remote `b` look the same on the card — real, and what BUG-01 asks for; list and menus already showed it so. Telling them apart needs a new mark.
  - `[medium]` `[defer]` The push sheet's *Rename mine…* chip shows `jj bookmark rename 'fix/#123' …`, which jj refuses — true (`parse_bookmark_name` parses a revset symbol) and older than this change; noted on 14.117.
  - `[low]` `[patch]` `Notifications.d.ts` still says "as jj prints them" — now "but without quotes around a name".
  - `[false]` `[reject]` The "Names" rule in the design system claims too much — it speaks of bookmark and tag names only; the operation's changes are jj's text and the trunk choices are revsets, both named as exceptions.
  - `[low]` `[patch]` The inspector test "a bookmark chip copies its name as shown" names the removed rule — renamed.
  - `[low]` `[reject]` No test copies a tag that jj quotes — both Copy sites take the same code for bookmarks and tags, and an existing test copies a tag from the inspector.
  - `[low]` `[patch]` The real-worker test covers one shape — it now also gives the local `fix/#123` and `it's#1` to jj.
  - `[low]` `[patch]` The bookmark tooltip was not seen red on its own — seen now, see Witnesses.
  - `[low]` `[patch]` The reason "a remote row has no rename" is wrong for the local row — reworded.
  - `[false]` `[reject]` `shownRefSymbol` does not unescape control characters — its only caller passes names imported from Git, which allows none; the doc comment says so.
  - `[low]` `[patch]` (edge case) The glob in a copied name — as the first row.
  - `[low]` `[reject]` (edge case) `a@b` looks like a remote bookmark — as above.
  - `[low]` `[reject]` (edge case) A newline in a local name reaches the card — only a name made on purpose with jj holds one, and list and menus already show it raw; escaping adds code for it.
  - `[low]` `[patch]` (verification gap) The old inspector test's title — as above, renamed.
  - `[medium]` `[defer]` (verification gap) The *Rename mine…* command — as above.
  - `[low]` `[patch]` (intent) Copy of a name that a tag shares — as above.
  - `[false]` `[reject]` (intent) The trunk choices keep quotes — they are revsets (BUG-04) and the value Settings writes.
  - `[false]` `[reject]` (intent) The search finds `trunkChoice` too — a revset, so no shown name; recorded under BUG-07.
  - `[false]` `[reject]` (intent) The chip menu's VoiceOver name gains the remote — intended: BUG-02 asks for the shown name.
  - `[false]` `[reject]` (intent) The card menu is tested as entries — the ticket allows a model test per place.
  - `[false]` `[reject]` (intent) Search is tested in the index — the same.
  - `[false]` `[reject]` (intent) The Immutable page is tested in its functions — the same.
  - `[low]` `[reject]` (intent) No bell test for a quoted untrack — the bell shows the toast's own message, which is tested.
  - `[false]` `[reject]` (intent) Undo and Redo are tested as strings — the ticket allows a model test.
  - `[false]` `[reject]` (intent) No test runs menu, toast and Undo in one flow — all three take `shownRefName` and are tested with the same text.
  - `[low]` `[reject]` (intent) No test copies a tag that jj quotes — as above.
  - `[low]` `[patch]` (intent) The copied local name is never given to jj — as above, now it is.

## Design Notes

- **`open_report_toast.dart`:** "‹name› isn't tracked" is Zanshin's own sentence, so its name is bare too. The app knows the ref only as jj's text, so `shownRefSymbol` takes jj's quotes away: a quoted part becomes its content, with `\"` and `\\` unescaped. The names come from a Git repository, and Git allows no control character in a ref, so no other escape can occur.
- **Settings › Remotes** is not in BUG-01's list, but these texts join name and remote by hand, which the ticket's last check does not allow.
- **Copy of a name outside ASCII** (`ümlaut`) carries jj's quotes, which jj reads the same: `revsetSymbol` is ASCII only today, and ticket 14.117 changes that in the function Copy uses.
- **A tag and a bookmark with one name:** the copied name means the tag, as jj reads it (epic decision 14.j). Copy does not warn.

## Verification

**Commands:**
- `cargo make test-app <path>` for each touched test file, then `test/features/graph`, `test/features/bookmarks`, `test/features/sync`, `test/features/settings`, `test/features/notifications`, `test/features/undo_timeline`, `test/features/home`, `test/app/menu`, `test/l10n`, `test/widgetbook`, `test/architecture` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change
- `flutter test test/design` in `packages/zanshin_ui` -- expected: the design system's checks pass

**Manual checks (if no CLI):**
- Look at a rendered card with `fix/#123*` and `fix/#123@origin` (a throwaway test image is enough): no quotes, the prefix dim, the mark behind the name.

### Verification notes

**Witnesses** (each seen red without its change, green with it):

- `graph_card_test.dart`
  - "graphLegendParts: a ticket leads, else the last segment; remote and sigils": expected `main: my bm … remote: @up stream`, actual `main: "my bm" … remote: @"up stream"`
  - "GraphRef.display: the bare name, then jj's marks": expected `my bm@up stream`, actual `"my bm"@"up stream"`
  - "shownRefSymbol takes jj's quotes away, whatever the name holds" (run with a stub that returns its argument): expected `a b@origin`, actual `"a b"@origin`
  - "legend jj quotes: …": expected `['fix/', '#123', '*']`, actual `['"fix/', '#123"', '*']`
  - "legend jj quotes + remote: …": expected `['a b', '@c d']`, actual `['"a b"', '@"c d"']`
  - "one semantics node: …" (VoiceOver): expected `Bookmarks: fix/#123*`, `Tags: v1#2`; actual `Bookmarks: "fix/#123"*`, `Tags: "v1#2"`
  - "the hover area names …" (tooltips): expected `Tags: v1, v1#2`, actual `Tags: v1, "v1#2"`; with the quotes taken back for the unsynced bookmark only: expected `Bookmarks: main, fix/#123*`, actual `Bookmarks: main, "fix/#123"*`
- `graph_toasts_test.dart` "track / untrack show the name and the remote that jj quotes without quotes": expected `Started tracking foo--bar@origin`, actual `Started tracking "foo--bar"@origin`
- `app_menu_model_test.dart` "Undo and Redo name a remote bookmark or tag that jj quotes without quotes": expected `Track foo--bar@origin`, actual `Track "foo--bar"@origin`
- `sync_island_test.dart` "a Fetch and a Reload show the name and the remote that jj quotes without quotes, and the name is still a link": expected `bookmark: foo--bar@up--stream [updated] tracked`, actual `bookmark: "foo--bar"@"up--stream" [updated] tracked`
- `notifications_rail_item_test.dart` 'the untracked bookmark "a b" of a project that opened: 1': expected `['a b@origin']`, actual `['"a b"@origin']`
- `home_page_test.dart` "the open toast shows an untracked name without jj's quotes; its tooltip and command keep them": expected `Opened git · a b@origin isn't tracked`, actual `Opened git · "a b"@origin isn't tracked`
- `push_sheet_test.dart` "remoteUntracked / newRemote of a bookmark jj quotes: its name shows without quotes, the command keeps them"
  - help text: expected it to contain `once you track fix/#123@origin — then` / `Tracking fix/#123@origin sets that up`; the actual texts had `"fix/#123"@origin`
  - tip, taken back on its own: expected `Keeps your bookmark in step with fix/#123@origin, so`, actual `… with "fix/#123"@origin, so`
  - chip label, taken back on its own: `Bad state: No element` for the text `Track fix/#123@origin`
- `settings_remotes_group_test.dart` "Rename and Remove name the bookmarks of a remote that jj quotes without quotes"
  - Rename: 0 widgets with `Its remote bookmarks follow: main@up--stream becomes main@my--fork.`
  - Remove, taken back on its own: 0 widgets containing `(main@up--stream and the rest)`
- `list_rail_item_test.dart` "Copy name copies the full name as one shell word that jj reads: …": expected `'"fix/#123"@origin'`, actual `fix/#123@origin`
- `graph_inspector_test.dart`
  - "a chip copies its name as one shell word that jj reads": expected `'"fix/#123"'`, actual `fix/#123`
  - "VoiceOver names a remote bookmark's chip menu with its remote": 0 widgets with the label `main@origin` around *Copy name*
- `worker_project_repos_test.dart` "a copied name that jj quotes, read by a shell, names that bookmark's commit to jj; the bare name is refused" (real worker, run with a `copiedRefName` that returned the bare name): `ZanshinFfiException(jj.revset_parse_error: --> 1:5`

**BUG-09, places that were right already.** These tests have `fix/#123` and `foo--bar` on `origin` (the split note: `fix/#123`), and were green before the places changed:

- Card menu: "a remote bookmark's and a remote tag's row shows the name without quotes; its command keeps jj's"
- List, its tooltip and VoiceOver: "a name jj quotes shows without quotes: the leaf, its tooltip and its VoiceOver label"
- Search: the index test for remote refs in `graph_search_index_test.dart`
- Peek: the tags row test in `graph_peek_test.dart`
- Inspector chip: "a chip shows a name that jj quotes without quotes"
- Immutable page: the tests for the heads and for `untracked_remote_bookmarks()` in `immutable_heads_test.dart`
- Split note: "a row tracked on one remote and new on the other says why it cannot be ticked, the name without quotes"

**Checks on the final code:**

- `cargo make test-app` with `test/features/graph`, `bookmarks`, `sync`, `settings`, `notifications`, `undo_timeline`, `home`, `test/app/menu`, `test/l10n`, `test/widgetbook`, `test/architecture` and `test/features/projects/worker_project_repos_test.dart`: 3894 passed, 0 failed. The `undo_timeline` tests are unchanged.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed lib test` in `app`: 0 changed.
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed.
- Two card images from a throwaway test, since deleted: no quotes on `fix/#123*`, `fix/#123@origin` and the tag `v1#2`; the prefix is dim, the mark is behind the name. At that card width the prefix is cut to `f…` and the remote to `@o…`.
- Not run, by the gate rule: the full quality gate and the coverage.
- After the review's patches, the same tests in two runs: 1965 and 1929 passed, 0 failed; analyze, format and the design system's checks as above.

## Auto Run Result

Status: built

**Summary:** Zanshin shows and speaks every bookmark and tag name without jj's quotes. *Copy name* in the list and on the inspector's chip gives one shell word that jj reads as a revset. Commands, revsets, jj's messages and the view of an operation's changes keep their quotes.

**Files changed:**
- `app/lib/src/features/graph/graph_layout.dart` -- the shared functions `shownRefName`, `shownRefRemote` and `shownRefSymbol`; `GraphRef.display` uses the first
- `app/lib/src/features/graph/graph_actions.dart` -- `copiedRefName`
- `graph_card.dart`, `graph_card_menu.dart`, `graph_inspector.dart`, `graph_peek.dart`, `graph_search_index.dart`, `graph_toasts.dart` (same folder) -- take the shared functions; the inspector's chip copies the command's spelling, and VoiceOver names its menu with the remote
- `app/lib/src/features/bookmarks/list_model.dart`, `bookmark_row_tile.dart` -- the shared functions; Copy
- `app/lib/src/app/menu/app_menu_model.dart` -- Undo and Redo
- `app/lib/src/features/sync/sync_model.dart`, `push_sheet.dart`, `app/lib/l10n/app_en.arb` with its generated files -- the bell's lines, the push sheet's texts
- `app/lib/src/features/home/open_report_toast.dart` -- "isn't tracked"
- `app/lib/src/features/settings/immutable_heads.dart`, `settings_remotes_group.dart`, `settings_window.dart` -- the shared function
- The tests beside them, and `app/test/features/projects/worker_project_repos_test.dart` with a real worker
- Design system: `readme.md`, `Notifications.prompt.md`, `Notifications.d.ts`, in the repo only
- Ticket 14.117: a note about the two deferred items

**Review:** four lenses, 31 findings. Patched 7 problems, all low. Deferred 2, see `deferred`. Every rejected finding stands with its reason in the Review Triage Log. The patches were made in the parent run, because the implementing subagent could not be continued in the same turn.

**Follow-up review:** no. Patched: 0 high, 0 medium, 7 low.

**Verification:** 3894 app tests and 83 design system tests passed; analyze 0 findings; format unchanged. The full gate runs at the end of the story loop.

**Residual risks:**
- The running app was not clicked through; a rendered card was looked at.
- A copied name with jj's quotes, pasted into Zanshin's own filter or name sheet, is taken with its quotes.
