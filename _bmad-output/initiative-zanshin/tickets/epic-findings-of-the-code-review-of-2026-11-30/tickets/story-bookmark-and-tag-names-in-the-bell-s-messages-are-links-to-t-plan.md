---
title: "Bookmark and tag names in the bell's messages are links to their commit"
type: feature
ticket: 107
created: '2026-12-14'
status: built
baseline_revision: '208fd2dc98bb40a6c89712b0ad873f645de00cbb'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-bookmark-and-tag-names-in-the-bell-s-messages-are-links-to-t.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      The bell and the toasts spell a ref on a remote in three ways, and two of them are not jj's: a Fetch's or
      Reload's line leaves `foo--bar@origin` bare, and "Started tracking a b@origin" does not quote at all.
    evidence: |-
      jj prints such a symbol through `is_safe_identifier` (core/src/ref_name.rs @ v0.48.0), which quotes `foo--bar`
      and `a b`. `jjRefSymbol` (graph_layout.dart) follows it. `_refLine` uses `remoteBookmarkSymbol`, which follows the
      revset grammar, and `_OutcomeText.name` joins the two parts. Both texts are older than this story, whose intent
      keeps every message's words. The links are not affected: they compare name and remote, not the text.
    location: >-
      app/lib/src/features/sync/sync_model.dart `_refLine`, app/lib/src/features/graph/graph_toasts.dart
      `_OutcomeText.name`
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-107-closing-run, commit 3f4baf34): both texts quote the name and the remote as jj
      does, through the one function `jjRemoteRefSymbol`.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** The bell's messages name bookmarks and tags (a *ref*: local `main`, or on a remote `main@origin`), but to see a ref's commit the user must look the name up in the Bookmarks or Tags panel.

**Approach:** In the bell's pinned list and its callout, the name itself is a link. A click does what a click on the ref's row in its panel does (`ListModel.pick`). A name without a commit to go to stays plain text.

## Boundaries & Constraints

**Always:**

- R19 — links: the messages of a Fetch, a Reload, a Push, an opened project's one untracked bookmark, and the app's own bookmark and tag actions. Only the name is the link: in `bookmark: main@origin [updated] tracked` only `main@origin`.
- R19 — the commit: looked up in the panel's rows when the user clicks, not when the message came. After a Reload it is the commit this repository knows for the ref.
- R19 — plain text: a ref without a row or without a target, a ref whose row is disabled in the panel (`pickBlocked`), a message whose project was closed (`ShellMessage.live` is false).
- R19 — look: as the parent's change id in the inspector: dotted underline at rest, solid accent underline while hovered or focused, the pointing hand. Colour, size and weight of the text stay those of the text around it.
- R19 — keyboard and VoiceOver: in the pinned list each shown link is a Tab stop that Space and ↩ activate. VoiceOver reads it as a button with the ref's name.
- Unchanged: the wording and the folding (the first name when folded, at most 20 names unfolded), line breaks and the ellipsis, the names' sideways scrolling, VoiceOver reading every line whole, the callout outside the Tab order.
- A bookmark and a tag can have the same name: the link goes to the kind the message is about.
- User-facing text, if any is new, goes through `app/lib/l10n/app_en.arb` and `flutter gen-l10n` in `app/`. Comments say why, in plain language, and name no story, epic or ticket.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash; no inline scripts. Files are read with Read, not `cat`/`sed`/`head`.
- Checks run in the foreground, in the same turn (raise the timeout). Only the catalogue app may run in the background, and it is stopped at the end. The implementer does not commit.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No links in the toasts. No links in jj's own warnings and errors, in a shown command (`jj undo` texts) or in a typed revset ("Moved main to ‹typed text›"). No links for change ids.
- No link for the untracked bookmark of a project that was only listed (`ProjectOpenReport.title` is set): it belongs to another repository.
- No Rust, FFI or schema change.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only; no publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 | Fetch | a Fetch changed a bookmark and a tag; click each name | the graph selects the ref's commit | – |
| R19 | Own actions and Push | "Moved main to …", "Pushed main to origin"; click the name | the graph selects the commit | – |
| R19 | Same name | a bookmark and a tag `v1` on two commits | each link goes to its own commit | – |
| R19 | Beyond the view | the commit is not in the shown graph | the graph shows `all()` and selects it | – |
| R19 | Moved later | the bookmark moved after the message came | the click selects the new commit | – |
| R19 | Reload | `main@origin [updated]` | the click selects the commit `main@origin` has here | – |
| R19 | No commit | a deleted ref; a ref a Reload saw as new | plain text, no button | becomes a link as soon as the ref has a row with a target |
| R19 | Row disabled | the graph's load failed; or the graph is stale and the commit is beyond the view | plain text | links return when the panel's row works again |
| R19 | Project closed | the message is no longer live | plain text | – |
| R19 | Open report | one untracked bookmark of the opened project; of a listed project | link; plain text | – |
| R19 | Look | at rest, hovered, focused | the underline changes; glyphs, size, weight, colour and layout do not | – |
| R19 | Keyboard | Tab through an unfolded message in the pinned list | one stop per shown name; Space and ↩ activate it; a folded Fetch or Reload row: one | – |
| R19 | Callout | click a name; Tab | the graph goes there and the callout closes, as the Bookmarks callout does; no Tab stop | – |
| R19 | Wrapped or cut name | a long name over two lines; a name behind the ellipsis or the right edge | only the glyphs shown react to the pointer; a name that is not shown at all is no link | – |
| R19 | VoiceOver | folded and unfolded | every line is read whole as today; each shown link is also a button named by the ref | – |

</intent-contract>

## Code Map

- `app/lib/src/features/notifications/notifications_rail_item.dart` -- `NotificationsRailItem`, `_Row` (shared by the callout and the list), `_RowBody`, `_MessageText`, `_NamesText`, `_toastText`/`_exceeds` (measures the fold). `_NotificationsPreview` wraps the callout in `ExcludeFocus`. `_More` shows how to reach `ShellScope.maybeOf(context)`.
- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellListText` (`names: List<String>`), `toastMono` (:906), `toastSpan`, `toastList`, `toastWithWarnings`, `ShellMessage.live`. Shell must not import bookmarks or graph (bookmarks imports shell).
- `app/lib/src/jj_lines.dart` (`JjLines`, sideways block; `ExcludeSemantics` around its text), `app/lib/src/jj_message_text.dart` (`JjMessageText._slice` rebuilds plain `TextSpan`s: a span subclass is lost there).
- `app/lib/src/features/bookmarks/list_model.dart` -- `ListModel.bookmark/.tag`, `rows`, `pick(row)`, `pickBlocked(row)`, `BookmarkRow.pickable/.remote/.bookmark.name`, `enum RefKind` (:435). The panel's rule: `_pickable`, `_pick` in `bookmark_row_tile.dart` :419–425 (a preview row closes its preview, then picks). `ListModel` does not notify when only `graph.error` or `graph.stale` changes: listen to `graph` too.
- Where names enter messages: `sync_model.dart` `_refLines` :1430, `_fetchedRef`, `_checkedRef`, `_RemoteCheck.changedLines` :98, `_reloadedEntry` :1028, `_fetchedEntry` :1079, `_pushedNamesAndRemotes` :1473 (`PushRef.kind` is a `PushRefKind`), `_pushedText` :1492; `graph_toasts.dart` `_OutcomeText.names` :526, `bookmarkVerb` :628, `tagVerb` :667; `home/open_report_toast.dart` `_untrackedMessage` :63 (a jj symbol `NAME@REMOTE`, each part quoted by jj where needed: `jjRefSymbol` in `graph_layout.dart` :261 spells it the same way).
- `app/lib/src/features/home/home_page.dart` :142 -- makes the item; `scope.bookmarks` and `scope.tags` are the `ListModel`s.
- Look: `_ParentLinkId` in `app/lib/src/features/graph/graph_inspector.dart` :4868–4888 (`ZsControlCore` with `SystemMouseCursors.click`, `lit = hovered || focusVisible`, underline colours). `ZsControlCore` takes a `statesController` (`WidgetState.hovered`, `.focused`).
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- read only: its viewport is a Tab stop only while it scrolls and holds nothing focusable.
- Other makers of the item or of `names`: `app/widgetbook/folders/notifications.dart` (:104 samples, :213), `app/widgetbook/folders/graph.dart` :1108.
- Tests: `app/test/features/notifications/notifications_rail_item_test.dart` (`_Rig`), `app/test/features/sync/sync_island_test.dart` (`_Rig` with the list beside the island, group "the notifications list names the refs" :1202), `app/test/features/sync/remote_sync_test.dart` :343, `app/test/features/home/home_page_test.dart`; helpers `notification_rows.dart` (`notificationTexts`, `drawnText`), `fake_bookmark_list.dart` (`BookmarkRig` with `tagModel`; `bookmarkLayout` shows k0–k2, `hid` only in `all()`), `tab_walk.dart`, `jj_marker.dart` (`spokenIn`), `app_fonts.dart`. `app/test/architecture/layers_test.dart` forbids import cycles between features; notifications → bookmarks adds none.
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/overlays/Notifications.{jsx,d.ts,prompt.md}`, `overlays.css`, `notifications.card.html`, `_ds_bundle.js` (block by hand; header `sourceHashes` = first 12 hex of `shasum -a 256` of the `.jsx`), `readme.md` (a dated line after the last one). The link's CSS to copy: `.zs-cid.is-link` in `components/graph/graph.css` :42. How: `.claude/skills/design-artifacts/SKILL.md` § E, never § A/B.

## Tasks & Acceptance

**Execution:**

- [x] tests first, red: the matrix rows at widget level, in `notifications_rail_item_test.dart` (links over a `BookmarkRig` with bookmarks and tags) and `sync_island_test.dart` (a real Fetch, Reload and Push result), the own actions through `GraphToasts`' real entries, the open report through `openReportToast`, and one test in `home_page_test.dart` that the page's bell links at all.
- [x] `app/lib/src/features/shell/` (new file) and `shell_toasts.dart` -- a small immutable ref (`kind`, `name`, `remote`; or jj's symbol for the open report) and a `TextSpan` subclass that carries it; `toastMono` takes an optional ref; `ShellListText.names` holds spans instead of strings. `RefKind` moves below shell so both can use it; `list_model.dart` exports it, so its users keep their import.
- [x] `sync_model.dart`, `graph_toasts.dart`, `open_report_toast.dart` -- give each name its ref.
- [x] `app/lib/src/features/bookmarks/` (new file) -- finds the panel's row of a ref and returns its pick, or null where the panel's row would do nothing; it looks again at the click. It tells when an answer may have changed (both lists and the graph).
- [x] `notifications_rail_item.dart` (a new file for the linked text), `jj_lines.dart`, `jj_message_text.dart` -- draw the links as Design Notes say.
- [x] `home_page.dart` -- passes the two lists.
- [x] `app/widgetbook/folders/notifications.dart` -- links in the "With names", "Filled" and callout samples.
- [x] design system -- the prompt describes R19 1–14 (the "Names", "Keyboard · VoiceOver" and "After the project was closed" sentences, and that a block of names with links is no Tab stop itself); the component accepts a link inside `text` and `names` with its CSS; the card shows one; bundle block, hash and readme line.

**Acceptance Criteria:**

- R19: WHEN the user clicks a ref's name in the pinned list or the callout, the system shall do what a click on its row in the Bookmarks or Tags panel does.
- R19: WHILE the ref has no commit in the repository, its row is disabled, or the project is closed, the system shall show the name as plain text without a button.
- R19: The system shall keep each message's words, line breaks, folding and toast as they were.
- R19: WHILE a link is hovered or has the keyboard focus, the system shall draw its underline solid in the accent colour; otherwise dotted and faint.
- R19: WHEN the user presses Tab in an unfolded message of the pinned list, the system shall stop once at each shown name, and Space and ↩ shall activate it.
- R19: VoiceOver shall find each shown link as a button with the ref's name, and shall still read every line whole.
- R19: `Notifications.prompt.md` shall describe these rules.

## Implementation Notes

- New files: `shell/shell_ref.dart` (`ShellRef`, `RefKind`, `ShellRefSpan`), `bookmarks/ref_links.dart` (`RefLinks.pickOf` finds the panel's row and returns its pick; `changes` tells when an answer may differ), `notifications/linked_text.dart` (`LinkedText`: one `Text` with the underline in the ref's span and a `ZsControlCore` over the letters that show).
- Outside the code map: `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` passes `semantics.sortKey` on (one line). Without it VoiceOver reads a link before the text it lies in.
- In the sideways block the focus ring lies inside and covered the first and the last letter of the name. The control there is wider by the ring's width on each side; the pointer still counts on the letters only. `overlays.css` does the same with a padding.
- The catalogue's callout sample had its Push as the fourth message, behind "+1 more". It is now the second, so the callout shows a link.
- The dotted underline of the inspector's parent id could not be seen in the running app: dots of the font's own thickness are too fine on macOS. The bell's links took over that look, so at rest they read as plain text. The underline is now one helper for both places, `app/lib/src/link_underline.dart`, and is twice as thick at rest. This also changes `_ParentLinkId` in `graph_inspector.dart`: its colours and its lit state are as before, but its dotted line now shows. The browser already drew the line in the design-system card, so the design system needs no change.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass

- verdicts: 30 findings — high 0, medium 5, low 15, false 10, maybe-false 0
- findings, Blind Hunter:
  - `[low]` `[reject]` Every graph notification looks each name up in all rows — real, but only while the list is open and for at most 20 names per unfolded message. The graph notifies on a selection or a load, not per frame. An index or a cache is more than a direct correction.
  - `[low]` `[reject]` `_FoldedNames` and `_NameLines` rebuild on every notification, against a design note — real, no visible effect; a filter would add state.
  - `[low]` `[reject]` `_bell` makes a new `RefLinks` on every shell rebuild — real, costs one new listener and one lookup per name; nothing visible.
  - `[low]` `[reject]` The keyboard focus is lost when a focused link turns into plain text — real. The intent asks for plain text without a button in that state, so nothing is left to hold the focus. Giving it back later would need new state.
  - `[low]` `[reject]` The ring and the VoiceOver frame of a name over two lines also enclose text beside it — real, cosmetic. The plan makes such a name one control; a ring per line would be a new ring shape.
  - `[false]` `[reject]` VoiceOver cannot tell a bookmark from a tag of the same name — the intent asks for exactly "a button with the ref's name", and the whole line with its kind is read before it.
  - `[false]` `[reject]` Link identifiers can repeat around a diagram — names stand only before jj's warnings, so only the first part of a message has links.
  - `[false]` `[reject]` `JjMessageText.words` is ignored without a diagram — its only caller passes it only with a diagram, and the comment says it draws the words around one.
  - `[false]` `[reject]` Nothing proves that a fetched name matches a list row for names jj quotes — both sides carry the raw name. Quoting happens only in Dart (`remoteBookmarkSymbol`, `jjRefSymbol`), for the drawn text and for the open report's symbol, which a test covers with `a b`.
  - `[low]` `[reject]` The cap of 20 names has no test with links — the links are read from the spans of the lines that show, and the existing test with 25 names covers those lines.
  - `[false]` `[reject]` jj's word in a line depends on the name of an enum value — renaming one fails the tests that compare the whole line (`bookmark: main@origin [updated] tracked`).
  - `[low]` `[patch]` The design system's sample link does not react to Space and ↩ — `Notifications.prompt.md` and `.d.ts` now say that the caller handles them.
  - `[low]` `[patch]` The sample's `tabIndex={0}` contradicts the callout's rule — the prompt and `.d.ts` now limit it to the list.
  - `[low]` `[patch]` The thicker dotted line is missing from the design-system record — the prompt now names it, with its reason, for the links and the parent's change id.
  - `[false]` `[reject]` `LinkedText` relies on `TextSpan`s without a check — the messages of Sync, the graph and the open report hold only `TextSpan`s without a recognizer or a label of their own; the comment on `text` states the condition.
  - `[false]` `[reject]` `_letters` can drift from the drawn text — it takes the same style, scaler, width, line limit and ellipsis. The tests compare the click areas with the boxes of the drawn paragraph. No ancestor sets the other text settings.
  - `[low]` `[patch]` The prompt does not say that a Push names a bookmark and a tag of one name once — added.
- findings, Edge Case Hunter:
  - `[low]` `[reject]` A focused link that "Show less" hides is drawn lit after "Show more" — needs a name behind the second line of a message without names, keyboard focus on it and a click on "Show less". The fix is another guard on the link states.
  - `[medium]` `[patch]` Once a link is in the names, the box is no Tab stop and the keyboard could no longer scroll to what follows the name — ← and → on a focused link now scroll the box (`jj_lines.dart`), as they did on the box itself.
  - `[low]` `[reject]` The link of an opened project's untracked bookmark also carries the row's tooltip text — real. Its label stays the ref's name; the tooltip is an extra description. Keeping it out needs a new option on `ZsControlCore`.
- findings, Verification Gap Reviewer:
  - `[medium]` `[patch]` The own actions' links were checked by their label only — the table test now clicks each name and compares the commit.
  - `[medium]` `[patch]` In the callout no name of a Fetch was clicked — new tests, folded and unfolded.
  - `[medium]` `[patch]` No test had an unfolded row whose first link appears after the message — new test in `sync_island_test.dart`.
  - `[medium]` `[patch]` The link beside a diagram was not checked in the semantics tree — the test now reads it.
- findings, Intent Alignment Auditor:
  - `[false]` `[reject]` A typed target ("Moved main to topic") is no link — the intent contract excludes a typed revset.
  - `[false]` `[reject]` A Reload's `[deleted]` ref that this repository still has is a link — requirement 7 asks for the commit this repository knows; requirement 8 asks for plain text only without one.
  - `[low]` `[patch]` A Push of a bookmark and a tag of one name links only the first — the plan's decision; same entry as the prompt's missing sentence above.
  - `[low]` `[patch]` The inspector's parent id changed its look too — wanted: it had the same invisible line. Same entry as the design-system record above.
  - `[false]` `[reject]` The callout closes after a click, and a cut name is a link only where it shows — both follow the plan's matrix.
  - `[low]` `[reject]` Some expectations are tested on stand-ins, not through a real worker — no change in what jj reads or writes; `remote_sync_test.dart` covers a real fetch up to the message, and the names match as shown above.

### 2026-12-14 — Review pass (follow-up)

- verdicts: 29 findings — high 0, medium 1, low 19, false 9, maybe-false 0
- findings, Blind Hunter:
  - `[false]` `[reject]` Right after a Fetch a link can lead to the old commit until the list is read again — the panel's row does the same at that moment, and the intent asks for the panel's row as it is at the click.
  - `[false]` `[reject]` After a failed list read the old links stay — `ListModel` keeps its rows then, and the panel's rows stay clickable too. The link is disabled where the row is.
  - `[false]` `[reject]` No test for these two states — they are not special cases of the link; it reads the same rows and the same `pickBlocked` as the panel.
  - `[low]` `[defer]` `_refLine` leaves `foo--bar` bare where jj quotes it — real (`is_safe_identifier`, core/src/ref_name.rs @ v0.48.0), but older than this story, whose intent keeps the wording. In `deferred`.
  - `[low]` `[defer]` `_OutcomeText.name` does not quote `a b@origin` — the same entry.
  - `[low]` `[patch]` The design system's sample link does not react to Space and ↩ — carried: the prompt and `.d.ts` say that the caller handles them.
  - `[low]` `[reject]` The card shows no link in `text` and none in the callout — real; the plan asks for one link in the card, and it uses the same class.
  - `[low]` `[patch]` `ChangeId.prompt.md` describes the parent link without the thicker dotted line — one sentence added there, and the line in `readme.md` names it.
  - `[low]` `[reject]` `_sideways` repeats the step of 40 and takes ← and → with ⌘ or ⌥ too — `ZsScrollArea` takes them with every modifier as well, so the box reacts as before. Sharing the step needs new public surface in `zanshin_ui`.
  - `[low]` `[reject]` A message without names also listens to the graph and the lists — real, one listener and no rebuild.
  - `[low]` `[reject]` `_FoldedNames` and `_NameLines` rebuild on every notification — carried: no visible effect.
  - `[low]` `[reject]` The catalogue's sample with 25 names has no links — real; "With names" shows them, and the links come from the lines that show.
  - `[low]` `[reject]` The rig of `sync_island_test.dart` makes its lists in the teardown of a test without a list — real, no effect: the lists are disposed at once and the source is a fake.
- findings, Edge Case Hunter:
  - `[low]` `[reject]` A focused link that "Show less" hides is drawn lit after "Show more" — carried.
  - `[low]` `[reject]` The link of an opened project's untracked bookmark also carries the row's tooltip text — carried.
  - `[low]` `[reject]` The keyboard focus is lost when a focused link turns into plain text — carried.
  - `[low]` `[reject]` The scrolling box loses the focus when the first link appears in it — real: it stops being a Tab stop at that moment. It needs the focus on the box while a Fetch lands. Moving the focus to the link would be new state.
  - `[low]` `[reject]` "otherwise dotted and faint" does not hold after "Show less" and "Show more" — carried: the first finding of this lens again.
- findings, Verification Gap Reviewer:
  - `[medium]` `[patch]` No test that VoiceOver finds the link of a folded row when it appears after the message — new test, seen failing without the listener in `_FoldedNames`.
  - `[low]` `[patch]` No test that the lit underline has the font's own thickness again — one assertion added, seen failing with the thickness always 2.
- findings, Intent Alignment Auditor:
  - `[low]` `[patch]` The inspector's parent id changed its look too — carried.
  - `[false]` `[reject]` The box of names is no Tab stop while it holds links, and ← and → on a link are new — the intent asks for one stop per shown name; scrolling by keyboard works as before through the link.
  - `[low]` `[patch]` A Push of a bookmark and a tag of one name links only the first — carried.
  - `[false]` `[reject]` VoiceOver does not find the links in the callout — `RailPreview` keeps every callout from VoiceOver, which reads the list instead.
  - `[low]` `[reject]` No test clicks a link over rows from a real worker — carried.
  - `[false]` `[reject]` The open report's symbol is only compared with Dart's own spelling — Rust sends `to_remote_symbol(remote).to_string()` (`convert.rs`), and `jjRefSymbol` has the rule of jj's `is_safe_identifier`, read at v0.48.0.
  - `[false]` `[reject]` "Project closed" is tested through `toasts.leave()` — the closing project makes that same call, and `ShellMessage.live` reads nothing else.
  - `[false]` `[reject]` The look is compared at rest and hovered, not with the plain name — `linkUnderline` sets only the four fields of the underline, so nothing else can change.
  - `[false]` `[reject]` VoiceOver is tested in the pinned list only — the callout is silent for it, as above.

Witnesses, read against their tests: none was found that cannot fail. Five parts of the change had no entry of their own (a listed project's bookmark, the cut at the right edge, the line limit of the click areas, jj's quoting in the open report's symbol, the folded row's listener); each was taken out for one run, and each run failed. The entries are under "Witnesses".

## Design Notes

- **The ref travels in the span.** The toast draws such a span as any other `TextSpan`, so toasts stay as they are. Only the bell's list looks for it.
- **Links lie over the text, they do not replace it.** A `WidgetSpan` would change wrapping, the ellipsis, `toPlainText` and `_exceeds`. So the text stays one `Text.rich`, with the underline added to the ref's span. Over each shown name lies a `ZsControlCore` without a fill, placed from a `TextPainter` laid out with the same style, width, scaler and line limit (`JjLines` measures this way already). A name over two lines is one control whose hit area is its glyph boxes.
- **Nothing changes without a link:** a row whose names do not resolve builds what it builds today.
- **Semantics:** the row's text keeps its one whole label; the links are button nodes beside it. `JjLines` must not silence them.
- **Local or remote:** match a row by name and remote, never by a joined string: a local bookmark can be called `a@b`. Only the open report has nothing but jj's symbol.
- **Push** names a ref once, also when a bookmark and a tag share the name; the link is the first one's kind.
- **Focus ring:** as the inspector's parent link (outside, radius 3). Where the sideways block would cut it, use the inside placement, as the design system does in a clipping well.
- **Message rows rebuild cheaply:** only the linked text listens to the graph and the lists, not the whole row.

## Verification

**Commands:**

- `cargo make test-app test/features/sync test/features/notifications test/features/shell test/features/home test/features/bookmarks test/features/graph/graph_toasts_test.dart test/jj_message_tooltip_test.dart test/widgetbook test/l10n test/architecture` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed .` in `app` -- expected: 0 changed.
- `packages/zanshin_ui`: `flutter test test/design/ds_bundle_test.dart` -- expected: pass.
- `node --check` on `_ds_bundle.js` -- expected: no syntax error.

**Manual checks:**

- Catalogue (`flutter run -d macos -t widgetbook/main.dart` in `app`, Marionette, `zanshinCatalogue.open`): `notifications/list/with-names` folded and unfolded, `notifications/list/filled`, the callout; at rest, hovered, focused; night and paper. Stop the app afterwards.
- The DS card (`design-system-preview` server) beside it: same look; `bundle_check.js` ends with `differing 0, stale hashes 0`.

### Verification notes (2026-12-14)

Checks, all in their last state after the final edit unless noted:

- `cargo make test-app` with the whole list above: 1783 passed. Again with the visible underline and `test/features/graph/graph_inspector_test.dart` added: 2191 passed. After the review patches, also with the other users of `JjLines` (`test/features/graph`, `undo_timeline`, `projects`, `settings`): 4452 passed. After the last edit, one line in a test: `test/features/notifications` 77 passed, and the analyzer and the format check again clean.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `test-ui-analyze`: 0 findings.
- `dart format --set-exit-if-changed .`: 0 changed in `app` and in `packages/zanshin_ui`.
- `packages/zanshin_ui`: `flutter test`: 658 passed; `ds_bundle_test.dart` again at the end: 2 passed.
- `node --check` on `_ds_bundle.js`: no error. `bundle_check.js`: `blocks 77, differing 0, stale hashes 0`.
- `render_check.js`: 249 passed, 0 failed. A first run, while the app's tests ran beside it, gave 239 passed and 8 failed, all in "drop menu"; none failed on the quiet machine.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

Looked at: in the catalogue `with-names` folded (paper), unfolded (night, paper) and focused (night, paper), `filled` at rest and focused (night), the callout (night, paper); in the design-system card night and paper, folded, unfolded, hovered, focused. After the underline became thicker: `with-names` unfolded (night), `filled` (night, paper) and the inspector's parent id (`graph/floating-shell/controls`, night); the dotted line shows in all of them. Not looked at in the app: a hovered link. The hover is covered by widget tests. VoiceOver itself was not run; the tests read the semantics tree. App and server are stopped.

**Witnesses** (test: failure without the change)

`sync_island_test.dart`:

- "a Fetch: each name that has a commit here is a link to it; a deleted ref is plain text": Expected `['main@origin']`, Actual `[]`
- "a Reload: a name leads to the commit its ref has here; a ref new on the remote is plain text until it is fetched": Expected `['main@origin']`, Actual `[]`
- "a Push: each pushed name is a link to the local ref, of the kind named first; the skipped ones are not": Expected `['main', 'v1']`, Actual `[]`

`notifications_rail_item_test.dart`, group "the names of bookmarks and tags are links":

- the 11 own actions ("Created main and topic on @", "Deleted main", "Moved main to k1", "Renamed main to topic", "Started/Stopped tracking main@origin", "Forgot main", "Set tag v1 on @", "Deleted tag v1", "Started/Stopped tracking tag v1@origin"): the names expected, Actual `[]`
- "a click on a moved bookmark's name selects its commit; its toast has no link": Expected `'k1'`, Actual null
- "a typed revset and the command of an undo are no links…": Expected `['main']`, Actual `[]`
- "a bookmark and a tag of one name…": Bad state: No element
- "a commit beyond the view: the graph shows all() and selects it": Expected `'all()'`, Actual `'L'`
- "a bookmark that moved after its message…": Expected `'k2'`, Actual null
- "a name without a commit is plain text, and a link as soon as its row has one": Expected `['gone']`, Actual `[]`
- "plain text while the panel's row is disabled…": Expected `['main', 'hidden']`, Actual `[]`; without the `pickBlocked` check: Expected `['main']`, Actual `['main', 'hidden']`
- "plain text once the project was left": Expected `['main']`, Actual `[]`; without the `live` check: Expected empty, Actual `['main']`
- the untracked bookmark of an opened project (`main`, `a b`): Expected `['main@origin']` and `['"a b"@origin']`, Actual `[]`
- "hovered or focused, the underline turns from dotted and faint to solid and accent…": Expected (dotted, faint), Actual null; without the thickness: Expected `2`, Actual null
- "a link under the pointer rests when the window is no longer in front…": Expected solid, Actual null; without the state reset: Expected null, Actual solid accent
- "Tab stops at each name shown…": `notification-0-link-0` missing
- "names that scroll sideways: the box is no Tab stop of its own…": `notification-0` instead of `notification-0-link-0`; without the ring's room: Expected `(2, 2)`, Actual `(0.0, 0.0)`
- "in the callout a click goes there and closes it; no name is a Tab stop": Expected `['main']`, Actual `[]`; without `onFollow`: Expected null, Actual `'notifications'`
- "a name over two lines takes the pointer on its letters only": no link found; with the whole box as hit area: Expected not `'k1'`
- "a name behind the ellipsis…": Expected `['main']`, Actual `[]`
- "folded, a name behind the right edge is no link and one cut by it ends there": no link found
- "VoiceOver reads every line whole…" (names scroll, names fit): link buttons missing; without `sortKey` in `ZsControlCore`: wrong order
- "the name stays a link before a diagram of jj's": Expected `['main']`, Actual `[]`

Others:

- `home_page_test.dart`, "the bell a bookmark's and a tag's name in the list are links into the project's lists": Found 0 widgets
- `catalogue_smoke_test.dart`, "notifications/list/with-names: the name of the first changed bookmark is a link": Found 0 widgets
- `graph_inspector_test.dart`, the parent id's "a dotted underline and no jump…": thickness Expected `2`, Actual null

Added by the review. The first is a change of behaviour; the others cover what was there, and were seen failing with the part named taken out:

- "names that scroll sideways…", ← and → on a focused link: Expected `646.5`, Actual `0.0`
- "Started tracking main@origin" and the three other Track and Untrack messages: "each name leads to its own commit", without the remote: Expected `'k2'`, Actual `'k1'`; for the tag: Expected `'k1'`, Actual `'k2'`
- "Set tag v1 on @", "Deleted tag v1", with the kind bookmark: Expected `'k2'`, Actual `'k0'`
- "in the callout a click on a name a Fetch changed closes it too, folded / unfolded", without `onFollow`: Expected null, Actual `'notifications'`
- "the name stays a link before a diagram of jj's, also for VoiceOver", with the words silenced: no node `notification-0-link-0`
- `sync_island_test.dart`, "a Fetch of one new ref: its name becomes a link once the lists have read it", without the listener in `_NameLines`: Expected `['feat@origin']`, Actual `[]`

### Verification notes of the follow-up pass (2026-12-14)

The pass changes no behaviour: one new test, one new assertion and two sentences in the design system.

- `cargo make test-app` with the list above and `test/features/graph/graph_inspector_test.dart`: 2195 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed .` in `app`: 0 changed.
- `packages/zanshin_ui`: `flutter test test/design/ds_bundle_test.dart`: 2 passed. `node --check` on `_ds_bundle.js`: no error. No `.jsx` or CSS changed, so the card and the catalogue were not looked at again.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

**Witnesses** added by this pass, each seen failing with the part named taken out, which was then put back:

- `notifications_rail_item_test.dart`, "VoiceOver finds the link of a folded row also when the name gets its commit after the message" (new), without the listener in `_FoldedNames`: at location [1] `'now'` instead of `'feat@origin'`
- "hovered or focused, the underline turns from dotted and faint to solid and accent…", with the thickness always 2: Expected null, Actual `2.0`
- "the untracked bookmark "main" of a project that was only listed", with the ref of an opened project: Expected `[]`, Actual `['main@origin']`
- "folded, a name behind the right edge is no link…", without the cut at the text's width: Expected length `0`, Actual `['main@origin']`
- "a name behind the ellipsis…" and "a name over two lines…", without the line limit in `_letters`: Expected `'k1'`, Actual null
- "the untracked bookmark "a b" of a project that opened", without jj's quoting in `RefLinks`: Expected `['"a b"@origin']`, Actual `[]`

## Auto Run Result

Status: built

**Summary:** The names of bookmarks and tags in the bell's messages are links, in the pinned list and in the callout. A click does what a click on the ref's row in its panel does. A name without a commit, with a disabled row or of a closed project is plain text.

**Files changed**

- `app/lib/src/features/shell/shell_ref.dart` (new): the ref a name stands for, and the text span that carries it.
- `app/lib/src/features/bookmarks/ref_links.dart` (new): finds the panel's row of a ref and returns its click.
- `app/lib/src/features/notifications/linked_text.dart` (new): draws a text with its links.
- `app/lib/src/link_underline.dart` (new): the one underline of the bell's links and the inspector's parent id.
- `notifications_rail_item.dart`, `shell_toasts.dart`, `sync_model.dart`, `graph_toasts.dart`, `open_report_toast.dart`, `home_page.dart`, `list_model.dart`: give each name its ref and pass it to the list.
- `jj_lines.dart`, `jj_message_text.dart`: take text with controls in it; ← and → on a control scroll the lines.
- `graph_inspector.dart`: the parent id uses the shared underline, so its dotted line now shows.
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart`: passes the VoiceOver order on.
- `app/widgetbook/folders/notifications.dart`, the tests, and the design system (`Notifications.*`, `overlays.css`, the card, the bundle, `readme.md`).

**Review:** 30 findings. Patched: 5 medium (four test gaps, sideways scrolling by keyboard) and 3 low entries (how a caller makes the link, the thicker line, a Push's shared name; 6 findings). Deferred: none. Rejected: 19, each with its reason in the triage log. The patches were made in this session, not by the implementing subagent: it could only have been resumed in the background, which this run forbids.

**Follow-up review pass (2026-12-14):** 29 findings. Patched: 1 medium entry (a missing VoiceOver test for a folded row) and 2 low ones (a missing assertion on the lit underline, the thicker line in `ChangeId.prompt.md`). Three more carry the first pass's patch verdict and needed nothing new. Deferred: 1 low entry from 2 findings, names spelled other than jj spells them, older than this story. Rejected: 21, each with its reason in the triage log. The ← / → handler in `jj_lines.dart`, written after the first pass's lenses had read the diff, was read now: it acts only for a focused control inside the lines, and takes the same keys as the box itself. The patches were made in this session: the implementing subagent of the first run is gone.

**Further follow-up review:** not recommended; no `high` entry was patched.

**Verification:** see the verification notes. The full gate and the coverage were not run, by the gate rule.

**Residual risks**

- VoiceOver itself was not run; the tests read the semantics tree.
- A hovered link was not looked at in the app; widget tests cover it.
- The design-system changes are in the repo only and not published.
