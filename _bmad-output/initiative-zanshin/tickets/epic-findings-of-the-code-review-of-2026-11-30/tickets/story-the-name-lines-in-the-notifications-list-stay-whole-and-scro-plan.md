---
title: 'The name lines in the notifications list stay whole and scroll sideways'
type: bugfix
ticket: 72
created: '2026-12-13'
status: built
baseline_revision: '2ad6e34b8da8a091e13bbb7ec07b8a6be75ab949'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-name-lines-in-the-notifications-list-stay-whole-and-scro.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      Over a scroll bar's 14 px gutter the wheel and the trackpad do nothing, in every ZsScrollArea, also while the bar
      is hidden.
    evidence: |-
      The bar's Listener is opaque and lies above the content in a Stack, so the scrollable under it is never hit, and
      the bar itself handles only presses. A probe test on 2026-12-13 sent a wheel event of 40 to an area: over the
      content the offset became 40, over the gutter it stayed 0, for the vertical and for the horizontal bar. The
      trackpad was not probed; it depends on the same hit test. In the
      notifications list this is the empty strip below names that scroll: for one wide name nearly half of the block's
      height. It was there before this change and also holds for the lists, the diff and jj's diagrams.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart:645 (_Bar)
    severity: medium
    resolved: >-
      2026-12-13 — fixed (plan-14-72-closing-run, commit d4165ed1): over a scroll bar's gutter the wheel and the
      trackpad scroll as over the content beside it, in every ZsScrollArea.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** The bell's list names the refs a Fetch or a Reload changed in jj's lines, but about 36 mono characters fit at 320 px, so the lines wrap: jj's columns no longer line up, and 20 names take far more than 20 lines.

**Approach:** Each name line stays whole, with one space instead of jj's padding after the name, and the block of names scrolls sideways as one, as jj's diagrams do. A folded row shows the message and the first name line, cut at the right edge.

## Boundaries & Constraints

**Always:**

- The rule holds in the notifications panel and in the bell's callout (both use `_Row`).
- The scroll bar does not cover a name line.
- The words, their order and the kinds stay jj's: `bookmark: main@origin [updated] tracked`.
- User-facing text goes through `app/lib/l10n/app_en.arb`, then `flutter gen-l10n` in `app/`; the generated files are committed. Comments name no story, epic or ticket.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash; no inline scripts. Files are read with Read, not `cat`/`sed`/`head`.
- Checks run in the foreground, in the same turn (raise the timeout). Only the catalogue app may run in the background, and it is stopped at the end. The implementer does not commit.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No change to the message above the names or jj's warnings and reasons after them (they wrap as today), the toasts, or jj's diagrams (look, scrolling, VoiceOver name "Diagram").
- No glyphs in place of `bookmark: ` and `tag: `. No change to the limit of 20. No Rust, FFI or schema change.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only; no publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 | Whole lines | unfolded row in a 320 px panel, a name line wider than the row | each line one line high; the whole block scrolls sideways, all lines together | – |
| R19 | One space | Fetch and Reload, a long and a short name | one space between each name and its `[kind]` | – |
| R19 | Folded | several names, a long first one | the message and one line, cut at the right edge; nothing scrolls sideways; no Tab stop for it | – |
| R19 | One name, nothing to unfold | one wide name, no warning | the row is not folded: its block scrolls like an unfolded one | – |
| R19 | Tab stop | a block that fits; one that scrolls | only the second is a Tab stop, with a VoiceOver name | – |
| R19 | Swipe | trackpad or wheel sideways over the block | the block scrolls, the list stays | – |
| R19 | Up and down | trackpad or wheel up or down over the block | the list scrolls, the block stays | – |
| R19 | VoiceOver | folded, unfolded, scrolled out of view | each name line is read whole | – |
| R19 | Many names | 25 names | 20 lines, one each, then "… and 5 more" | – |
| R19 | Warning with a jj diagram after the names | unfolded | the diagram scrolls by itself as today, read once, in words | – |

</intent-contract>

## Code Map

- `app/lib/src/jj_diagram.dart` -- `JjDiagram` (measures with a `TextPainter`, opens at the marker, `ExcludeSemantics` while it fits, bottom gutter `ZsMetrics.scrollGutter` while it scrolls) and the private `_Sideways` (a `ZsScrollArea` over a horizontal `SingleChildScrollView`). This is what to reuse.
- `app/lib/src/jj_message_text.dart` -- `JjMessageText`: a jj text whose diagrams scroll; a plain `Text.rich` without one. Use it for what follows the names.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- read only: a Tab stop only while it scrolls; `label` names its region; a sideways wheel goes to the inner scrollable, an up/down one to the list.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- `_RowBody` (:301), `_RowText` (:358), `_toastText`, `_namesText` (:387), `_rowStyle`, `_listSpan` (:489).
- `app/lib/src/features/sync/sync_model.dart` -- `_refLines` (:1431, pads), used by `_RemoteCheck.changedLines` (:99) and `_fetchedEntry` (:1083); `dart:math`'s `max` is imported only for the padding.
- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellListText` (:273); unchanged.
- `app/lib/l10n/app_en.arb` -- `notificationsMoreNames` (:292); the new VoiceOver name goes beside it.
- Tests that read a row's text through the key `notification-text` as one `Text`: `app/test/features/notifications/notifications_rail_item_test.dart` (`_texts`, :879), `app/test/features/sync/sync_island_test.dart` (`rows`, `rowLines`, `styleOf`, :79–98), `app/test/features/sync/remote_sync_test.dart` (:353, a row without names). Padded lines stand in `sync_island_test.dart` :1220–1222, :1251–1252 and the catalogue's `_Sample.fetchedNames`. Helpers: `spokenIn` (`test/helpers/jj_marker.dart`), `tabWalk` / `focusedIdentifier` (`test/helpers/tab_walk.dart`), trackpad: `TestPointer(n, PointerDeviceKind.trackpad)` with `panZoomStart/Update/End` (`floating_shell_test.dart` :117), `loadAppFonts`.
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/overlays/Notifications.{jsx,prompt.md,d.ts}`, `overlays.css` :85–89, `_ds_bundle.js` (Notifications block :4177–4273 by hand; header `sourceHashes` entry = first 12 hex of `shasum -a 256` of the `.jsx`), `notifications.card.html`, `readme.md` (dated line after the last one, :136). How: `.claude/skills/design-artifacts/SKILL.md` § E, never § A/B.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/notifications/notifications_rail_item_test.dart`, `app/test/features/sync/sync_island_test.dart` -- witnesses first, red: the matrix rows. Adapt the two text readers so they join the row's drawn texts with `\n` (a row with names is no longer one `Text`).
- [x] `app/lib/src/jj_lines.dart` (new) -- `JjLines`: the body of `JjDiagram` moved here with an optional marker and a VoiceOver `label`; `_Sideways` moves with it.
- [x] `app/lib/src/jj_diagram.dart` -- builds a `JjLines` with its marker and `jjDiagram` as the label; nothing else changes.
- [x] `app/lib/src/features/notifications/notifications_rail_item.dart` -- a row with names as Design Notes say.
- [x] `app/lib/src/features/sync/sync_model.dart` -- one space after the symbol; drop the width, its `shortcut:` comment and the `max` import.
- [x] `app/lib/l10n/app_en.arb` + `flutter gen-l10n` -- `notificationsNames`: "Changed bookmarks and tags".
- [x] `app/widgetbook/folders/notifications.dart` -- the samples without padding, with one line wider than the list.
- [x] design system files -- prompt rule, `.d.ts`, `.jsx`, CSS, bundle block + hash, readme line; the card's viewport if its height changes.

**Acceptance Criteria:**

- R19: WHEN a name line is wider than the unfolded row, the system shall draw it on one line and scroll the whole block of names sideways, with the scroll bar below the last line.
- R19: WHILE a row is folded, the system shall show the message and the first name line only, cut at the right edge and without scrolling.
- R19: The system shall put one space after each name, with jj's words, order and kinds.
- R19: IF the block does not scroll, THEN the system shall not make it a Tab stop; a block that is one shall have the name "Changed bookmarks and tags".
- R19: WHEN the user scrolls over the block, the system shall move only the block for a sideways scroll and only the list for an up or down scroll.
- R19: VoiceOver shall read each shown name line whole, also where it is scrolled out of view.
- R19: WHEN an unfolded row has more than 20 names, the system shall show 20 lines, then "… and ‹n› more".
- R19: `Notifications.prompt.md`, `overlays.css` and `_ds_bundle.js` shall state and draw the same rule.

## Implementation Notes

- Folded, only `after` goes through `JjMessage(...).spoken`. Before, a diagram in it turned the names into sentences too ("Bookmark: feat… ."); now each name is read as its line, as unfolded.
- The two text readers share a new test helper, `app/test/helpers/notification_rows.dart`.
- The design system's component measures whether the names scroll, to keep `--scroll-gutter` free below them. It has no Tab stop name, as for a diagram; the prompt says so.
- The card is 1319 high instead of 1350. `_ds_manifest.json` still says 1098 for it: it was out of date before and is not in this plan's files.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass

- verdicts: 32 findings — high 0, medium 3, low 19, false 10, maybe-false 0
- findings:
  - Intent alignment
    - `[false]` `[reject]` One space after a name is tested in the sync tests, not in the new widget tests — the spaces are made in `_refLines`; `sync_island_test.dart` reads the drawn rows of a real Fetch and Reload result, which is where the story wants it.
    - `[low]` `[reject]` No single test joins a Fetch, long names, 320 px and the real font — the sync tests and the layout tests meet at the list text's strings, and the catalogue was checked by eye in the real font; a joined test would repeat both.
    - `[low]` `[reject]` The callout has one scroll test, the panel all the others — both build the same `_Row` and `_NamesText`; the callout's own wiring is what its test covers.
    - `[low]` `[reject]` Diagonal swipes are not tested — Flutter's own gesture and wheel handling decides them; the change adds no handling.
    - `[false]` `[reject]` VoiceOver gets one label for all names, not one node per line — the label holds every line whole, which is what the story asks; the row was one text before too.
    - `[false]` `[reject]` "The bar covers no name line" is checked by geometry only — the bar is exactly `scrollGutter` high at the bottom of the box (`zs_scroll_area.dart`:470), and the test measures that room.
    - `[medium]` `[patch]` No test checks that the message and the warnings of a row with names still wrap — new test "the message above the names and the warning after them wrap".
    - `[false]` `[reject]` The design system rule has no automated check — `bundle_check.js` compares the bundle with its sources; it ended with `differing 0, stale hashes 0`, and the hash was checked again.
    - `[false]` `[reject]` "Seen failing before the change" cannot be read from a diff — the failures are listed under Witnesses.
  - Edge case hunter
    - `[low]` `[reject]` The names jump back to their start when the row leaves the lazy list and returns — real, but it needs a sideways scroll, a long scroll away and back; the fix keeps an offset per message. A jj diagram in a row does the same.
    - `[low]` `[reject]` The design system component measures `wide` only when it renders — real while a panel is dragged without a render; only the gutter in a demo is then wrong, `cut` beside it works the same way, and the fix adds an observer.
    - `[medium]` `[defer]` A sideways scroll over the bar's gutter does nothing — shown by a probe test; it is `ZsScrollArea`'s own, for every bar and from before this change. In `deferred`.
  - Verification gap
    - `[medium]` `[patch]` The message and the warning may stop wrapping and no test fails — same test as above; with `softWrap: false` on the message it fails.
    - `[low]` `[patch]` "… and 5 more" may move into the sideways block and the tests still pass — the test of 25 names now expects it as its own text below the block; it fails when the count is joined to the names.
    - `[low]` `[patch]` No test checks the font and weight of the folded first name — the folded test now expects mono and regular beside the semibold message; it fails when the name has the message's style.
  - Blind hunter
    - `[low]` `[patch]` The comment "It shows everything, so it keeps no tooltip" is wrong for a folded row — now "Unfolded it shows everything". A tooltip is not needed: "Show more" shows the rest.
    - `[low]` `[reject]` Nothing shows at rest that the block goes on to the right — true for every overlay scroll bar of the app, as on macOS; a fade or a flashing bar would be new design.
    - `[false]` `[reject]` Keyboard scrolling of the names is untested — the keys are `ZsScrollArea`'s, and its tests cover → in an area that only scrolls sideways and ↓ passed on to the list around.
    - `[low]` `[reject]` No test changes the panel's width while a row is unfolded — the `LayoutBuilder` measures again at each width; the code is the diagram's, moved.
    - `[low]` `[reject]` The sideways position is lost in the lazy list — as the edge case hunter's first finding.
    - `[low]` `[reject]` VoiceOver says only the block's name on the Tab stop, and the name comes after the lines — the names stand in the node before it, as with a jj diagram; the story asks for a name.
    - `[low]` `[patch]` `_mostNames` stands in `_RowBody`, which no longer uses it — moved to `_NamesText`.
    - `[false]` `[reject]` `_refLines` keeps a list where an iterable would do — no wrong result; its signature is from before.
    - `[false]` `[reject]` The cast `after! as TextSpan` may throw — every `after` is built as a `TextSpan` (`sync_model.dart`:1050, :1100 through `toastWithWarnings` without a text of its own).
    - `[false]` `[reject]` The test helper `styleOf` misses plain texts — it returns null then, so an expectation fails at once; no test asks it for such a text.
    - `[low]` `[patch]` `drawnText` hides where the parts stand — the test of 25 names now checks that the count is below the block; the warning's place was checked already.
    - `[false]` `[reject]` The test finder `_blocks` relies on a detail — a block that scrolls only sideways is exactly a `ZsScrollArea` without a vertical controller; if that changes, the tests fail.
    - `[low]` `[patch]` The design system component keeps room for a bar it does not draw — the prompt now says so.
    - `[low]` `[reject]` `wide` goes stale when the width changes, and has no rounding tolerance — as the edge case hunter's second finding; content that fits has the same `scrollWidth` as `clientWidth`.
    - `[low]` `[reject]` The card and the catalogue start folded — one click on "Show more" shows the block, and the widget tests cover the single wide name.
    - `[low]` `[patch]` `notificationsNames`' description speaks of an unfolded row only — now "row", since one name with nothing after it never folds.
    - `[low]` `[patch]` The comment on the bar in `JjLines` is hard to understand — written again.

## Design Notes

- **Reuse.** `JjLines({required InlineSpan text, required TextStyle style, required String label, TextRange? marker})` is `JjDiagram.build`'s `LayoutBuilder` and `_Sideways`. Without a marker it opens at the start and keeps the whole gutter free below its last line while it scrolls. The caller gives `style`; `JjDiagram` keeps making it mono.
- **Row with names**, unfolded (or with nothing to unfold), a `Column` that stretches: the message (`Text.rich`), the names in a `JjLines` (`names.join('\n')` in `ZsType.id`), "… and n more", then `after` in a `JjMessageText`, so a diagram in a warning still scrolls alone. The names' text is the label of a `Semantics` around the `JjLines`, as `JjMessageText` does for a diagram: it stays whole wherever the block is scrolled.
- **Folded:** the message, then `names.first` as a `Text` with `softWrap: false` (clipped, no ellipsis: the story says "cut"). One label for the row's text, as today: the message, the names an unfolded row shows, "… and n more" and `after` (`JjMessage(...).spoken` when there is a diagram).
- `_RowText` then serves only messages without names: drop what only names used (`whole` beside `shown`, `spoken`). Keep the key `notification-text` on the row's text in both cases.
- **"Folded"** is a row with "Show more". A row with one name and nothing after it has no such button, so its block scrolls.
- Example, unfolded at 320 px:
  ```
  Fetched from origin · 2 bookmarks changed
  bookmark: feat/onboarding@origin [new]⟩   ← one block, scrolls sideways
  bookmark: main@origin [updated] tracke⟩
  Failed to import some Git refs
  ```

## Verification

**Commands:**

- `cargo make test-app test/features/sync test/features/notifications test/features/shell test/features/graph/graph_error_card_test.dart test/features/undo_timeline test/jj_message_tooltip_test.dart test/widgetbook test/l10n test/architecture` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed .` in `app` -- expected: 0 changed.
- `node --check` on `_ds_bundle.js` -- expected: no syntax error.

**Manual checks:**

- Catalogue (`flutter run -d macos -t widgetbook/main.dart` in `app`, Marionette, `zanshinCatalogue.open`): `notifications/list/with-names` folded and unfolded, `notifications/list/many-names`, night and paper; stop the app afterwards.
- The DS card (`design-system-preview` server) beside it: same rule, and `bundle_check.js` ends with `differing 0, stale hashes 0`.

**Results (2026-12-13):**

- `cargo make test-app` with the paths above: 1511 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed .` in `app`: 0 changed.
- `node --check _ds_bundle.js`: no error. `bundle_check.js`: 77 blocks, differing 0, stale hashes 0.
- Catalogue, `with-names` and `many-names`, night and paper: unfolded, one line per name with the bar below the last one; 20 lines, then "… and 5 more". Folded (`with-names`, night): one line, cut at the right edge. The DS card shows the same rule, folded and unfolded. App and server stopped.
- Not run: the full gate and coverage (gate rule). No Rust, FFI or schema change.

**Witnesses** (seen failing before the change):

`notifications_rail_item_test.dart`, group "a row with names":

- "unfolded, each name stands whole on one line; …": `Expected: <3> Actual: <8>` lines.
- "folded, it is the message and the first name on one cut line, …": `Expected: <1> Actual: <4>` lines.
- "one wide name with nothing after it: …": `Expected: <1> Actual: <4>` lines.
- "only names that scroll are a Tab stop, …": `Expected: ['Fetched', 'tag: v1@o [new]', 'now']`, actual one text for message and name.
- "two fingers on the trackpad: …" and "the wheel: …": `Bad state: No element`, no block that scrolls sideways.
- "VoiceOver reads every name whole: …": unfolded, no node "Changed bookmarks and tags".
- "25 names: 20 lines, one each, then "… and 5 more"": `Expected: <20> Actual: <60>` lines.
- "a diagram of jj's in the warning after the names …": the folded label was `Fetched. Bookmark: feat/… . Bookmark: main@…`.

Same file, group "the callout":

- "a row with names is the list's: …": `getCenter()` found no block that scrolls sideways.

`sync_island_test.dart`, group "the notifications list names the refs":

- "a Fetch: jj's line per changed bookmark and tag, …": `at location [1] is 'bookmark: feat@origin      [new] untracked'`.
- "a Reload: jj's line per ref its check found, …": `at location [1] is 'bookmark: b0@origin   [updated]'`.

**After the review (2026-12-13):** the patches change no behaviour, only tests, comments, descriptions and the place of a constant. The same commands again: `cargo make test-app` 1512 passed, `test-dart-analyze` 0 findings, `dart format` 0 changed, `node --check` clean. Each new check was seen failing once with the code broken on purpose, then put back:

- "folded, …", the name in the message's style: `Expected: 'packages/zanshin_ui/JetBrainsMono' Actual: 'packages/zanshin_ui/Inter'`.
- "the message above the names and the warning after them wrap", `softWrap: false` on the unfolded message: `Expected: a value greater than <1> Actual: <1>`.
- "25 names: …", the count joined to the names: failed (no text "… and 5 more" of its own).

## Auto Run Result

Status: built

**Summary:** In the bell's list and its callout each name line stays whole, with one space after the name. The names of an unfolded row scroll sideways as one block, with the scroll bar below the last line. A folded row shows the message and the first name, cut at the right edge. Only a block that scrolls is a Tab stop, named "Changed bookmarks and tags"; VoiceOver reads every line whole.

**Files changed:**

- `app/lib/src/jj_lines.dart` (new) -- `JjLines`: jj's lines that never wrap and scroll sideways, moved out of `JjDiagram`.
- `app/lib/src/jj_diagram.dart` -- builds a `JjLines` with its marker.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- a row with names in parts: message, names, count, warnings.
- `app/lib/src/features/sync/sync_model.dart` -- one space instead of jj's padding.
- `app/lib/l10n/app_en.arb` and the two generated files -- the block's name for VoiceOver.
- `app/widgetbook/folders/notifications.dart` -- sample without padding.
- `app/test/features/notifications/notifications_rail_item_test.dart`, `app/test/features/sync/sync_island_test.dart`, `app/test/helpers/notification_rows.dart` (new) -- tests.
- `_bmad-output/implementation-artifacts/design_system/`: `Notifications.{jsx,d.ts,prompt.md}`, `notifications.card.html`, `overlays.css`, `_ds_bundle.js`, `readme.md` -- the same rule; not published.

**Review:** 32 findings from four lenses. Patched: 8 entries (1 medium, 7 low) from 10 findings. Deferred: 1 (medium). Rejected: 21, 10 as false and 11 as low; each reason stands in the Review Triage Log. The patches were applied in the main run, not by the implementation subagent, because its reply could not be awaited here.

**Follow-up review:** not recommended. One medium entry was patched, none high, and the patches change no behaviour.

**Verification:** targeted checks only, all green (see Verification). Not run: the full gate and coverage; the story loop runs the gate at its end.

**Residual risks:**

- Over the 14 px strip of the scroll bar below the names a sideways scroll does nothing. This is `ZsScrollArea`'s behaviour everywhere; see `deferred`.
- A real trackpad and VoiceOver itself were not tried, only simulated gestures and the semantics tree.
