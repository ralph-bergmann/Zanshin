---
title: 'Small items of the card-menu files, and card-menu tests that can fail on a wrong action'
type: bugfix
ticket: '45'
created: '2026-12-06'
status: done
baseline_revision: '6433690e0c2fa4fe3cc46f3f826b25cc1bbec29d'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-small-items-of-the-card-menu-files-and-card-menu-tests-that-c.md
warnings: [oversized]
deferred:
  - summary: >-
      Check for Ralph after the loop: in the running app, Tab to an inspector bookmark chip, a tag chip and a parent
      not in the shown graph; each must show the focus ring outside it, at the chip's radius (the parent at 3), and
      open its menu from the context-menu key and from ⇧F10.
    evidence: |-
      This unattended run starts no app (no `flutter run`, no Marionette). The widget tests
      `a bookmark chip and a tag chip are Tab stops whose menu opens from the context-menu key, ⇧F10 and VoiceOver`
      and `a parent outside the layout is a Tab stop …` (`app/test/features/graph/graph_inspector_test.dart`) cover
      the focus, the keys and the "Show menu" action, not the ring's look.
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the rings are right; the bookmark chip's menu
      opened with ⇧F10, the absent parent's with the context-menu key.
  - summary: >-
      Check for Ralph after the loop: in the running app, the revset configs window's count with a large repository
      reads with thousands separators ("12,345 of 67,890 changes match"; a capped count as "12,345+").
    evidence: |-
      This unattended run starts no app. The widget tests
      `the count and the total read as the search field formats a count (capped: …)`
      (`app/test/features/graph/revset_configs/revset_configs_window_test.dart`) pin the English text.
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): "10,000+ of 12,502 changes match". The top bar's
      count has no separator; reported to Ralph.
  - summary: >-
      The push sheet's section label upper-cases a translated string in code, the pattern this story removed from the
      revset configs window's section labels.
    evidence: |-
      `(hasTags ? strings.pushSheetBookmarksAndTags : strings.pushSheetBookmarks).toUpperCase()`; found by the review
      of 2026-12-06; pre-existing and outside the three texts this story names.
    location: >-
      app/lib/src/features/sync/push_sheet.dart:525
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-45-closing-run, commit 7c8268c1): the ARB entries hold the capitals; no toUpperCase.
---

<intent-contract>

## Intent

**Traces:** R17

**Problem:** Small defects in the card-menu files (report §9.4): the tag popover's Track / Untrack rows show no jj command; the revset configs window prints its counts unformatted; the inspector's ref chips and its absent parent open their menu only by right-click (no keyboard, no VoiceOver); three texts are joined or case-folded in code. And the card-menu tests cannot fail on a wrong action (T10–T12, T46): the action stand-in accepts everything and never refuses, tests compare only the printed command, the bookmark/tag rows target `c<key>` instead of a change id, and no fixture has a card keyed by something other than its change id, a hidden card, or an indirect edge.

**Approach:** The story file (in `context:`) is the spec: its five criteria bind. Fix items 1–3 test-first in the widget, make item 4's three texts whole ARB entries, then correct the card-menu stand-ins and fixtures and add tests that compare action fields and show a refusal and a no-op as the user sees them.

## Boundaries & Constraints

**Always:**
- R17. Reproduce each finding first; a finding that does not reproduce gets no fix and goes into `## Auto Run Result` with the reason. A defect or result for later goes into frontmatter `deferred:` as a map with `summary` and `evidence`.
- Fixtures come from `real-shapes` (`test-fixtures/repos/README.md`, `recordedFixtureLayout('real-shapes')`) unless a criterion needs a shape it lacks; its recording has no indirect edge, so the indirect edge comes from `handLayout(indirect:)` (in `app/test/features/graph/graph_harness.dart`) or a view revset that hides a parent.
- A stand-in a test leans on follows the rule of what it stands in for: the worker refuses with a `ZanshinFfiException` and can answer `committed: false`; `Bookmark.target` is a change id and `targetCommitId` its commit id; a divergent or hidden card is keyed by its commit id.
- App text goes through `app/lib/l10n/app_en.arb` with `@` descriptions, then `flutter gen-l10n` in `app/`; jj's own words shown verbatim stay literals with `// l10n-ignore: <reason>`.
- New public items get `///` docs; comments say why and name no story, epic or finding id.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- For item 5 (tests only, no product change): each new or strengthened test is shown able to fail by a deliberate one-line mutation of the product code (for example the menu's New change on top sending `GraphNew(revsets: [id])`), run red, then reverted; record the mutation and the red line under Witnesses.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Must not change what any action sends or what jj does: this story changes texts, keyboard access and tests only. No Rust, schema or FFI change.
- Not here: splitting `graph_card_menu.dart` (14.13); anything 14.17 kept; per-component ref-name rules (report §9.4 row 5, not in this story's scope).
- No `flutter run`, Marionette or any backgrounded process: the look of the chips' focus ring and the formatted counts in the running app go to `deferred:` for Ralph.
- No publish to claude.ai; no lowering of `coverage-baseline.txt`.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R17-1 | Tag popover Track / Untrack | card with tags `v1`, `v2`, `v1@origin` (untracked), `v2@origin` (tracked); open each remote row's submenu | Track row shows `jj tag track v1@origin`; Untrack row shows `jj tag untrack v2@origin` | — |
| R17-2 | Revset count, English | count 12345, total 67890 | "12,345 of 67,890 changes match"; capped count keeps its `+` after the formatted number | error text unchanged |
| R17-3 | Chip from the keyboard | Tab to a bookmark chip, press the context-menu key, then ⇧F10 | menu opens with "Copy name"; VoiceOver lists "Show menu" as a custom action | — |
| R17-3b | Absent parent from the keyboard | Tab to a parent not in the shown graph, context-menu key / ⇧F10 | menu opens with "Copy change id"; VoiceOver action "Show menu" | — |
| R17-4 | Three texts | file-mask hint, search fallback line, revset section labels | English reads as today ("4 files hidden · none picked", "No change matches “q” — found elsewhere:", "BUILT-IN" / "CUSTOM") | — |
| R17-5 | Wrong action | menu sends `GraphNew(revsets: [id])` instead of `parents: [id]` | a card-menu test fails | — |
| R17-5b | Refusal / no-op | stand-in refuses Abandon; stand-in answers `committed: false` | the user sees jj's refusal text in the warn toast; the no-op toast reads the CLI's words | `ZanshinFfiException` |

</intent-contract>

## Code Map

Line numbers are from the investigation at `6433690e`; re-find symbols before editing.

**Item 1 — tag Track / Untrack command**
- `app/lib/src/features/graph/graph_card_menu.dart` `_TagMenu.item` (~:840-865): `cmd: cmd` only; the bookmark twin `_BookmarkMenu.item` (~:661-685) uses `cmd: action?.command`. Fix: `cmd: cmd ?? action?.command` (the Delete row already passes `cmd:`). Rows: `_TagMenu.remoteItem` (~:935-958).
- Tests: `app/test/features/graph/graph_card_menu_test.dart` `'Track or Untrack the remote tag as the read says'` (~:438) and the widget test `'Story 10.45: the tag popover lists the tags …'` (~:1297). The `_layout` fixture's tags on `_b` are only `v1`, `v2` (~:1601-1604): add `GraphRef('v1', remote: 'origin')`, `GraphRef('v2', remote: 'origin')` so the popover shows remote rows; the read rows give v1@origin untracked, v2@origin tracked.

**Item 2 — count formatting**
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` `_CountStatus` (~:1594-1627): `'$n+'` / `'$n'` and `revsetConfigsMatchesOf('$total')`. The search field formats with `NumberFormat.decimalPattern(s.localeName)` (`graph_search_field.dart:2175` `_number`; also `settings_project_tab.dart:28`). Use the same one-line call; keep the `+` of a capped count.
- Tests: `app/test/features/graph/revset_configs/revset_configs_window_test.dart` (~:862-892: `respond: (_) => handLayout(… totalCount …)`, `find.textContaining('5 of 7 changes match')`).

**Item 3 — keyboard and VoiceOver menu for chips and absent parent**
- `app/lib/src/features/graph/graph_inspector.dart` `_Chip` (~:4690-4725, `ZsMenuAnchor` + `GestureDetector(onSecondaryTapUp)`, entry "Copy name") built by `_Chips` (~:4611); `_AbsentParent` (~:3870-3905, entry `inspectorParentCopy` "Copy change id", plain `Text`, no focus).
- The keyboard right-click of a card: `app/lib/src/features/graph/graph_view.dart` `_onContextMenu` (~:337-353: `LogicalKeyboardKey.contextMenu` or `f10` with Shift). VoiceOver action of a card: `render_graph_card.dart:463-464` `CustomSemanticsAction(label: _strings.cardShowMenu)` ("Show menu", `app_en.arb:364`).
- A Tab stop with ring and semantics in the house style: `ZsControlCore` (`packages/zanshin_ui/lib/src/controls/zs_control_core.dart`: `focusNode`, `shortcuts`, `actions`, `activateOnKeys`, `activateOnTap`, `ring`, `semantics`), as `_ParentLinkId` (~:4140-4185) uses it. `SemanticsProperties.customSemanticsActions` carries "Show menu".
- Tests: `app/test/features/graph/graph_inspector_test.dart` `'a bookmark chip copies its name as shown'` (~:7569), the tag chip test after it; parents absent from the shown graph are built in tests around `_AbsentParent` (search `inspectorParentAbsent` / `is not in the shown graph`).

**Item 4 — three texts as whole ARB entries**
- `app/lib/src/features/graph/file_masks_hint.dart:~75`: `fileMasksMatching(count)` / `fileMasksHidden(count)` + `pickPart` (`fileMasksAllPicked` etc. start with " · "). One entry with `count` plural and a `picked` select (and the showing state) replaces the join; drop the entries that become unused.
- `app/lib/src/features/graph/graph_search_field.dart:~1586`: `graphSearchFallback(graphSearchScope(scope.name).toLowerCase(), q)`; the fallback entry takes the `scope` select itself, lower-case singular inside the one entry.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart:~1693` `_Section`: `label.toUpperCase()`; `revsetConfigsBuiltIn` / `revsetConfigsCustom` are used only there (`:757`, `:774`): their ARB values carry the shown caps ("BUILT-IN", "CUSTOM"), with descriptions saying they are shown as written in the caps label.
- Existing English pins: `graph_inspector_test.dart:7689-7819` (hint texts). The fallback line and the section labels have no test yet: add one each pinning today's English.

**Item 5 — card-menu stand-ins and fixtures**
- `app/test/features/graph/graph_card_menu_test.dart`: `_Actions` (~:1717-1744, accepts all, never refuses); `'every enabled row runs its action with the full key'` (~:90) compares only `.command` (`GraphNew` with `parents` and with `revsets` print the same, `graph_actions.dart:80-117`); `_rows` (~:1671) and tag rows (~:379-385, :443, :1300, :1349) target `'c$_b'`, but `localRow`/`remoteRow` (`app/test/helpers/fake_bookmark_list.dart:84-113`) take a change id and derive `targetCommitId` `c<target>`, matching `_layout`'s `commitIds: 'c$key'`. With the targets fixed, the move picker hides a ref already on the card (`graph_move_sheet.dart:~359` `row.target != own`), so the Move existing here… tests (~:1297, :1344, :1374) need a ref on another card (for example one on `_side`) to move onto `_b`.
- `_layout` (~:1572-1615) takes `changeIds` (used by the divergent `@` test ~:955): add one card keyed by its commit id (divergent, `RecordedGraphLayout.flagDivergent`) and one hidden card (`flagHidden`, keyed by its commit id), each with `changeIds` set; keep the existing keys and their tests stable.
- Refusal as the user sees it: a refused action shows a warn toast through `GraphToasts(model, toasts)` + `ShellToastView` (`app/lib/src/features/graph/graph_toasts.dart` `_refusalEntry` ~:217; harness pattern `app/test/features/graph/graph_toasts_test.dart:34-80`). A no-op shows `_noOpWords` for its action type (same file).
- T46 fixtures: `graph_toasts_test.dart` `_layout` (~:934, already has `indirect:` from the previous story); `graph_inspector_test.dart` `_layout` (~:8465-8510); `graph_drag_test.dart` (`_opLayout` ~:1862, other `handLayout` builders, `real-shapes` at ~:1299, :1359); `graph_actions_test.dart` runs a real worker (`group('a divergent @ (real-shapes, real repo)'` ~:1661). Each of the four gets a card keyed by its commit id, a hidden card and one indirect edge in the fixture its tests share (for the real-worker file: `real-shapes` with a view revset that hides a parent), and at least one test that acts on that card or across that edge and asserts the action's fields or what the user sees.
- `RecordingGraphActions` (`fake_bookmark_list.dart:179-218`) already refuses by command; it is the model for `_Actions`' refusal.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_card_menu_test.dart`, `app/lib/src/features/graph/graph_card_menu.dart` -- widget test (tags fixture with `v1@origin` untracked, `v2@origin` tracked) red first, then `_TagMenu.item` shows `action?.command` -- criterion 1.
- [x] `app/test/features/graph/revset_configs/revset_configs_window_test.dart`, `revset_configs_window.dart` -- test 12345 of 67890 red first, then format count and total as the search field does -- criterion 2.
- [x] `app/test/features/graph/graph_inspector_test.dart`, `graph_inspector.dart`, `app_en.arb` if a label is needed -- tests red first: Tab to a bookmark chip and to an absent parent, context-menu key and ⇧F10 open the menu ("Copy name" / "Copy change id"), the semantics node offers "Show menu"; then make both Tab stops that open their menu from those keys and from the semantics action; right-click keeps working -- criterion 3.
- [x] `app/lib/l10n/app_en.arb` (+ `flutter gen-l10n`), `file_masks_hint.dart`, `graph_search_field.dart`, `revset_configs_window.dart` -- one ARB entry per text with placeholders; no `toUpperCase`/`toLowerCase`/join of translated text; pin tests for the fallback line and the section labels -- criterion 4.
- [x] `app/test/features/graph/graph_card_menu_test.dart` -- `_Actions` can refuse (by command or action, as `RecordingGraphActions`) and answer `committed: false`; the row test compares action fields (`GraphNew.parents`/`revsets`/`insertAfter`/`insertBefore`, ids of the others); a widget test shows a refusal's warn toast and one a no-op toast; rows target change ids; `_layout` gains a divergent card and a hidden card keyed by commit id with a test acting on each; the Move existing here… tests move a ref from another card -- criterion 5.
- [x] `app/test/features/graph/{graph_toasts_test,graph_inspector_test,graph_drag_test,graph_actions_test}.dart` -- the shared fixture of each has a commit-id-keyed card, a hidden card and an indirect edge, with at least one test per file using them -- criterion 5 (T46).
- [x] Plan `deferred:` -- the running-app look of the chips' and absent parent's focus ring and of the formatted counts, for Ralph.

**Acceptance Criteria:**
- R17: WHEN the user opens the submenu of an untracked `v1@origin` and of a tracked `v2@origin` in the tag popover, the system shall show `jj tag track v1@origin` on Track and `jj tag untrack v2@origin` on Untrack.
- R17: WHEN the revset configs window shows a count of 12345 of 67890 in English, it shall read "12,345" and "67,890".
- R17: WHEN the user tabs to an inspector bookmark or tag chip, or to a parent not in the shown graph, and presses the context-menu key or ⇧F10, the system shall open its menu with "Copy name" for the chip and "Copy change id" for the parent.
- R17: WHEN VoiceOver focuses such a chip or parent, it shall offer "Show menu" as an action that opens the same menu.
- R17: WHEN the file-mask hint, the search fallback line and the revset configs section labels show in English, they shall read as before, each from one ARB entry, with no code joining or case-folding translated text.
- R17: IF the card menu sends `GraphNew(revsets: [id])` where it sends `GraphNew(parents: [id])`, THEN a card-menu test shall fail.
- R17: WHEN the action stand-in refuses a menu action, a test shall show jj's refusal text in the warn toast; WHEN it answers a result that wrote no operation, a test shall show the no-op toast.
- R17: The card-menu fixture's bookmark and tag rows shall target change ids, and it shall hold a card whose key is not its change id and a hidden card; the fixtures of the action, drag, toast and inspector tests shall hold such a card and one indirect edge.

## Implementation Notes

- Item 1: `_TagMenu.item` shows `cmd ?? action?.command`, as the bookmark menu does.
- Item 2: `_CountStatus` formats count and total with `NumberFormat.decimalPattern(s.localeName)`; a capped count keeps its `+` after the number.
- Item 3: `_MenuTabStop` in `graph_inspector.dart` wraps `_Chip` and `_AbsentParent`: a `ZsControlCore` Tab stop (no tap or Enter activation, ring outside at the chip radius or 3) whose shortcuts map the context-menu key and ⇧F10 to `menu.open`, plus a `CustomSemanticsAction` "Show menu" (`cardShowMenu`). The child's own semantics stay (`excludeChildSemantics: false`), so VoiceOver still reads the name; right-click and the bookmark chip's drag are unchanged.
- Item 4: `fileMasksHint` (nested `select` + `plural` + `select` for the pick state) replaces `fileMasksHidden`, `fileMasksMatching` and the three `fileMasks*Picked` entries; `graphSearchFallback` takes the scope as a `select` with the lower-case singular inside the entry; `revsetConfigsBuiltIn` / `revsetConfigsCustom` carry the caps and `_Section` no longer upper-cases. English output is unchanged.
- Item 5, card menu: `_Actions` refuses by command (`refuse`), answers `committed: false` by command (`noOp`, with `skippedHidden` for an abandon), and counts operations only for committed results. The row test is a loop over B, a divergent card and a hidden card, comparing fields with `isA<…>().having`. `_layout` gains `_div` (divergent) and `_hid` (hidden), both keyed by commit id with their own change ids; bookmark and tag rows target change ids; `@` holds `at-mark` and `_side` the tag `v3`, so the Move existing here… tests move a ref from another card. `pump(toasts:)` mounts `GraphToasts` + `ShellToastView` for the refusal and no-op test.
- T46: toasts `_layout` gains a divergent and a hidden card (commit-id keys) with an indirect edge; inspector `_layout` gains them with an indirect edge from the hidden card to its parent; drag `_opLayout` appends a divergent card under an indirect edge and its hidden parent below the given keys (existing keys keep their order); the real-worker `divergentAt()` fixture opens real-shapes with the view revset `@ | <hidden Draft notes> | trunk()`, so @ (divergent, commit-id key) reaches trunk() over an indirect edge and the hidden commit has a card.
- Analyzer housekeeping in the touched fixtures: `_layout` of the card-menu and inspector tests moved their edge lists (and flag names) into top-level constants to stay under the 50-line function limit.

## Auto Run Result

Status: built

**Summary:**
- The tag popover's Track / Untrack rows show their jj command.
- The revset configs window's count and total read with the locale's digit grouping.
- Inspector bookmark and tag chips and a parent outside the shown graph are Tab stops; the context-menu key, ⇧F10 and VoiceOver's "Show menu" open their menu.
- The file-mask hint, the search fallback line and the revset section labels each come from one ARB entry; no code joins or case-folds translated text.
- The card-menu tests compare action fields, show a refusal toast and a no-op toast, and use change-id targets, a divergent card and a hidden card; the toast, inspector, drag and real-worker action fixtures each hold a commit-id-keyed card, a hidden card and an indirect edge, with tests acting on them.
- Reproduce-first: items 1–3 reproduced (witnesses below). Item 4 is a refactor with unchanged English. Item 5 is tests only. None is recorded as not reproducing.

**Files changed:** `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart`), `app/lib/src/features/graph/{graph_card_menu,graph_inspector,file_masks_hint,graph_search_field}.dart`, `app/lib/src/features/graph/revset_configs/revset_configs_window.dart`, and the tests `app/test/features/graph/{graph_card_menu,graph_inspector,graph_toasts,graph_drag,graph_actions,graph_search_field}_test.dart`, `app/test/features/graph/revset_configs/revset_configs_window_test.dart`.

**Review findings:** 21 findings (high 0, medium 3, low 10, false 8). Patched: 2 medium entries (the vacuous refusal check, found by two lenses; the drag test that pinned a rebase jj refuses) and 2 low (the `@cardShowMenu` description; a widget-level tap for New change on top). Deferred: `push_sheet.dart:525` upper-cases a translated string (pre-existing). Rejected, each with its reason in the Review Triage Log: the `other{any}` fallback text (pre-existing, unreached), `graphSearchMore`'s placeholder (not a join), the `showing=true` test (it exists), the repeated formatter (plan decision), the capped `+` (pre-existing), the linked parent's keys (reachable through ↩ and the peek), focus return after Esc (the anchor's contract), the narrowed `divergentAt()` view (deterministic fixture), one-scope fallback pin, `_opLayout([])` (no caller), the section labels' placeholders, criterion 4's witness (no behaviour change by design), hand-built fixtures, the scripted refusal's id, and tests beyond the criteria.

**Follow-up review recommended:** `false`. Patched at entry verdict: medium 2, low 2, high 0. Two medium entries were patched, but both are test-only corrections whose witnesses were seen red, and the whole app suite ran green after them; no unverified risk can be named.

**Verification (after the patch round):**
- `cargo make --allow-private test-app` -- 3353 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `cd app && dart format --set-exit-if-changed lib test widgetbook` -- 0 changed.
- The seven test files of the plan's command -- 620 passed, 2 skipped, before the patch round; the patched card-menu and drag files -- 128 passed.
- No Rust, schema or FFI change; the full gate was not run (gate rule of this run).

**Risks:** the nested ICU message relies on `flutter gen-l10n`'s nested select/plural (generated code checked by the hint pins); the new Tab stops add two kinds of focus stops in the inspector's Tab order; the 11.30 tag test alone does not catch the move-picker mutation (the 10.45 and 10.46 tests do).

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 21 findings — high 0, medium 3, low 10, false 8, maybe-false 0
- findings:
  - `[low]` `[reject]` blind: `graphSearchFallback`'s `other{any}` would read "No any matches" — the old code gave the same text (`"Any".toLowerCase()`), so the change did not cause it, and the fallback note only shows when the user picked a scope; not worth a branch.
  - `[low]` `[reject]` blind: `graphSearchMore` still inserts `graphSearchScope(...)` into a sentence — a placeholder filled with a translated word is neither a join nor a case-fold, and the story names three places; outside them.
  - `[false]` `[reject]` blind: the `showing=true` branch of `fileMasksHint` has no test — `graph_inspector_test.dart` pins "1 file matches your masks · none picked" (the matching branch with a pick state).
  - `[false]` `[reject]` blind: `_CountStatus` writes its own formatter — the plan's Design Notes chose to repeat the one-line call; no caller diverges, no harm named.
  - `[low]` `[reject]` blind: the capped `+` and `revsetConfigsMatchesOf`'s fragment stay outside one ARB sentence — pre-existing; criterion 2 asks for the digit grouping only; the fix adds new ARB entries.
  - `[low]` `[defer]` blind: `push_sheet.dart:525` still upper-cases a translated string — pre-existing, outside the three texts the story names; deferred.
  - `[low]` `[reject]` blind: the linked parent (`_ParentLinkId`) has no context-menu key — pre-existing; its Tab stop selects on ↩ and its peek offers Copy change id and Select parent from the keyboard, so both actions are reachable.
  - `[medium]` `[patch]` blind: the refusal test's `model.layout?.operationId == 'op0'` can never fail (the scripted source always answers op0) — now asserts `await actions.headOpId()` after the refusal and the no-op; seen red with the stand-in counting a refused run.
  - `[false]` `[reject]` blind: the keyboard-menu helper does not check that focus returns after Esc — `ZsMenuAnchor` returns focus to the opener on Esc by its documented contract (KVS-7), which `zanshin_ui` tests; this change does not touch it.
  - `[low]` `[reject]` blind: `divergentAt()` now narrows the view of three existing tests, and the evolog lookup depends on order — the three tests still pass and still exercise @'s snapshot; the fixture is a fixed tar archive, so the order is deterministic.
  - `[low]` `[reject]` blind: the fallback pin covers one scope — the select keys match `GraphSearchScope`'s names one to one (checked by the verification lens); a loop adds little.
  - `[low]` `[patch]` blind: chips and the absent parent borrow `cardShowMenu`, whose description names only a card — the `@cardShowMenu` description now names all three uses; `flutter gen-l10n` run.
  - `[medium]` `[patch]` edge: the refusal check is vacuous — same root cause and fix as the blind row above.
  - `[medium]` `[patch]` edge: the drag test dragged `_div`/`_hid` onto `a`, their descendant, a rebase jj refuses — inverted: drags `b` onto each commit-keyed card (its ancestor), asserts `jj rebase -s b -o d0d0d0d0d0d0` / `e0e0e0e0e0e0` and the `GraphRebase` fields; seen red with the drop running on short ids.
  - `[false]` `[reject]` edge: `_opLayout` with an empty key list builds edge (-1, 0) — no caller passes an empty list (every call names `a`).
  - `[false]` `[reject]` intent: the section labels are two entries without placeholders — there are two labels and no value to insert; each is one whole entry and no code upper-cases it, which is the criterion's observable.
  - `[false]` `[reject]` intent: criterion 4 has no test that can fail — by design: English is the only locale and the text is unchanged; Verification Notes say so in one line, as the witness rule asks.
  - `[low]` `[patch]` intent: the parents-versus-revsets test runs on the entry data, not a tapped control — added the widget test "a tap on New change on top runs `jj new` with the card as its parent, not as a revset"; seen red with the menu sending `revsets`.
  - `[low]` `[reject]` intent: the commit-keyed and hidden cards are hand-built, with 12- and 32-letter change ids across files — criterion 5 names the existing fixtures of those tests, which are hand layouts; the real-worker file uses `real-shapes`; the id lengths change nothing the tests assert.
  - `[false]` `[reject]` intent: the scripted refusal names another id and refuses a mutable card — `ckmnvxoqpzzz` is `_b`'s commit-id prefix (`c<key>`), and jj refuses a card the view still shows as mutable once trunk moved before a reload.
  - `[false]` `[reject]` intent: tests beyond the literal criteria — descriptive; they exercise the new fixture cards as criterion 5 asks, no defect named.

## Design Notes

- **Item 1** is a one-token fix: `_TagMenu.item`'s `cmd` falls back to `action?.command`, as the bookmark menu does; no new parameter.
- **Item 2**: repeat the one-line `NumberFormat.decimalPattern(s.localeName).format(n)` (two copies exist already; a third one line does not earn a shared helper).
- **Item 3**: wrap the chip and the absent parent in a focusable control (prefer `ZsControlCore` with `shortcuts` for `SingleActivator(LogicalKeyboardKey.contextMenu)` and `SingleActivator(LogicalKeyboardKey.f10, shift: true)` mapped to an intent whose action calls `menu.open()`, `activateOnTap: false`, `activateOnKeys: false`, `ring: ZsRingPlacement.outside`, and `SemanticsProperties(customSemanticsActions: {CustomSemanticsAction(label: strings.cardShowMenu): menu.open})`). A bookmark chip stays a drag source; the chip's semantic label stays its name.
- **Item 4**: ICU nested `plural`/`select` in one message is supported by `flutter gen-l10n`; keep the English output byte-identical (the `·` and spacing).
- **Item 5**: extend the file's own `_Actions` rather than swapping in `RecordingGraphActions` (other tests read `_Actions.ran` and `headOpId` `op${n}`). Prefer `isA<GraphNew>().having(…)` matchers over command strings where two actions can print the same.

## Verification

**Commands:**
- `cd app && flutter test test/features/graph/graph_card_menu_test.dart test/features/graph/revset_configs/revset_configs_window_test.dart test/features/graph/graph_inspector_test.dart test/features/graph/graph_toasts_test.dart test/features/graph/graph_drag_test.dart test/features/graph/graph_actions_test.dart test/features/graph/graph_search_field_test.dart` -- expected: all pass.
- `cargo make --allow-private test-app` -- expected: the app suite passes.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `cd app && dart format --set-exit-if-changed lib test widgetbook` -- expected: 0 changed.

**Manual checks (if no CLI):**
- None in this run (no running app); the focus ring and counts go to `deferred:`.

### Verification Notes

**Checks run (2026-12-06):**
- `flutter gen-l10n` in `app/` after the ARB edits.
- `cd app && flutter test` on the seven files of the plan's command -- 620 passed, 2 skipped (unpinned jj config), 0 failed.
- `cargo make --allow-private test-app` (whole app suite, pinned env) -- 3352 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after fixing 11 in the touched tests: member order, two `_layout` functions over 50 lines, obvious local types, an `if` element, two constant types).
- `cd app && dart format --set-exit-if-changed lib test widgetbook` -- 0 changed.
- No Rust, schema or FFI change, so no cargo test, clippy or codegen. No full gate (gate rule of this run).
- Review fixes (stand-in assertion on `headOpId`, a widget test tapping New change on top, the drag test inverted to drop `b` on the commit-keyed card, the `@cardShowMenu` description naming all three uses + `flutter gen-l10n`): `flutter test` on `graph_card_menu_test.dart` and `graph_drag_test.dart` -- 128 passed; `dart format --set-exit-if-changed lib test` -- 0 changed.

**Witnesses** (each seen red without its change; the change then put back or made):
- Item 1, `graph_card_menu_test.dart` "the tag popover's Track and Untrack show their jj command, as the bookmark popover's rows do" -- red before the fix: 0 widgets with text `jj tag track v1@origin`.
- Item 2, `revset_configs_window_test.dart` "the count and the total read as the search field formats a count (capped: false / true)" -- red before the fix: 0 widgets containing "12,345 of 67,890 changes" / "12,345+ of 67,890".
- Item 3, `graph_inspector_test.dart` "a bookmark chip and a tag chip are Tab stops …" and "a parent outside the layout is a Tab stop …" -- red with `graph_inspector.dart` taken back: "a Tab stop holds it"; with the semantics label mutated: `VoiceOver offers no "Show menu"`.
- Item 4: refactor, no behaviour change. The new pins ("the list sections read BUILT-IN and CUSTOM"; `graph_search_field_test.dart` "no match in the picked scope: …" reading `No bookmark matches “lena” — found elsewhere:`) pass before and after; the existing file-mask hint pins pass unchanged.
- Item 5 mutations (one line of product code each, run red, then reverted; `git diff` shows the mutated files unchanged):
  - `graph_card_menu.dart` New change on top sends `GraphNew(revsets: [id])` -- the three "every enabled row runs its action with the full key, field by field" tests fail ("has `parents` with value [] … shorter than expected"); the old command-only check stayed green under it.
  - `graph_card_menu.dart` `verb` shows `action(id).command` (full key) -- "a card keyed by its commit id shows its 12 hex digits in each command" fails: expected `jj new d0d0d0d0d0d0`, got the full key.
  - `graph_toasts.dart` `_refusal` keeps `error.hints.take(0)` -- "jj's refusal of Abandon shows in the warn toast; …" fails at the hint line (:786).
  - Test stand-in `_Actions` counts a refused run as an operation (`_ops++` before the throw) -- the same test fails at `expect(await actions.headOpId(), 'op0', reason: 'a refusal writes nothing')`: `op1`. (This replaced an assertion on `model.layout?.operationId`, which the scripted source always answers at `op0`; the test also checks `headOpId` after the no-op.)
  - `graph_card_menu.dart` New change on top sends `GraphNew(revsets: [id])` -- the widget test "a tap on New change on top runs `jj new` with the card as its parent, not as a revset" (opens B's menu, taps the row) fails: "has `parents` with value [] … shorter than expected".
  - `graph_toasts.dart` `_successEntry` treats every result as committed (`true || …`) -- the same test fails at the no-op line (:798, "Skipping 1 revisions …" not found).
  - `graph_move_sheet.dart` `candidates()` drops `&& row.target != own` -- the 10.45 tag test (:1439) and the 10.46 bookmark test (:1523) fail; the 11.30 tag test stays green.
- T46 mutations (same procedure):
  - `graph_view_model.dart` `_onlyDirectParent` drops the direct-edge check -- `graph_toasts_test.dart` "the divergent and the hidden card (keyed by commit id) read as 12 hex; …" fails: `Squashed e0e0e0e0e0e0 into d0d0d0d0d0d0` (:191).
  - `graph_inspector.dart` `_metaParents` drops the direct-edge filter -- "a hidden card (keyed by its commit id) above an indirect edge: …" fails at `expect(parent, findsNothing)` (:1657).
  - `graph_drag.dart` `_changeAction` runs `of(sShort, tShort)` -- `graph_drag_test.dart` "a card dropped on a card keyed by its commit id (d0d0d0d0d0d0 / e0e0e0e0e0e0) runs on its full key; …" fail: `onto` was the 12-hex id, not the full key (other drag tests fail too). (The test first dragged the commit-keyed card onto its own descendant `a`, a rebase jj refuses; after review it drags `b` onto the commit-keyed card, its ancestor.)
  - `graph_card_menu.dart` `verb` runs `action(layout.changeIdOf(node))` -- `graph_actions_test.dart` "New change on top from the hidden card's menu hangs the change on that commit" (real worker) fails: `@-` is `5ff67072f700…` (the visible "Write notes"), not the hidden `5dfa08998d6f…`.
