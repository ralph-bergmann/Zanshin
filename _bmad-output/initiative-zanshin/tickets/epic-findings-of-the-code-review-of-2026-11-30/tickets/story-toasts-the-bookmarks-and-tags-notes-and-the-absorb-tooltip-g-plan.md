---
title: "Toasts, the Bookmarks and Tags notes and the Absorb tooltip give jj's reason in words, not its diagram"
type: bugfix
ticket: 64
created: '2026-12-08'
status: done
baseline_revision: '042b9c9d1ca16d2e9732f4879187a5321e2b9d6d'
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
warnings: [oversized]
deferred:
  - summary: >-
      The chevron of the inspector's Squash button says the same reason twice when jj refuses Squash and Absorb with the same text.
    evidence: |-
      `_SquashButton` sets `menuDisabledReason` to '$squashDisabled\n$absorbDisabled' whenever both are refused. The
      tooltip and VoiceOver then repeat an identical sentence. The joining is older than this story.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:4946
    severity: low
    resolved: >-
      2026-12-08 — fixed (plan-14-64-closing-run, commit b23909c8): the chevron gives a shared reason once; two
      different reasons still show one per line.
  - summary: >-
      A mono tooltip wraps a diagram whose source line is wider than the bubble, so jj's marker no longer stands under the faulty part.
    evidence: |-
      `ZsTooltipBubble` is at most 300 px wide, about 40 mono characters, and wraps longer lines (`Tooltip.prompt.md`,
      `mono`). It affects every tooltip with a wide diagram: the fetch and push failure toasts as before, and now the
      note of the Bookmarks and Tags panels. Found by reading the code, not seen on screen.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_tooltip_bubble.dart:34
    severity: low
    resolved: >-
      2026-12-08 — handed on: Story 14.69, a new ticket (Ralph).
---

<intent-contract>

## Intent

**Traces:** R6, R19

**Problem:** Some jj errors hold a diagram (a source line with `^---` under the faulty part). VoiceOver reads its drawing characters from every toast and from the Squash button and its menu rows, and the one-line failure note of the Bookmarks and Tags panels cuts the text before jj's reason.

**Approach:** Give these places the words `JjMessage` already derives for the notifications list. The panels' note shows only jj's reason, on up to three lines, with the whole message in its tooltip.

## Boundaries & Constraints

**Always:**
- The words come from `JjMessage` (`app/lib/src/jj_message.dart`), the one parser of jj's diagrams. `zanshin_ui` must not know `JjMessage`.
- Text without a diagram stays as it is, to the eye and to VoiceOver.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change the words of jj's errors, or how a diagram is drawn where it has room (Story 14.57). Change a toast's look. Name controls without a VoiceOver name (Story 14.58).
- Publish the design system to claude.ai; only the repo files change.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

Example message M: `Failed to parse revset: Syntax error`, `Caused by:  --> 1:6`, the diagram, `  = Function … is unknown`.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R6 | Toast | a shown toast whose message holds M | one semantics label, equal to `JjMessage(plain text).spoken`, as its row in the notifications list has; same look; a tooltip with a diagram is mono | a message without a diagram: the plain text, as today |
| R19 | Note, diagram | a Bookmarks or Tags read fails with M, panel `panelWMin` (240) wide | shows ``Function … is unknown.``, at most 3 lines; tooltip: the whole note text with M in mono; VoiceOver: the whole note's `spoken` words | no words below the diagram: the `spoken` words |
| R19 | Note, no diagram, fits on a line | `disk full` | as today, no tooltip | - |
| R19 | Note, no diagram, longer | a long path | wraps to up to 3 lines; if still cut, the tooltip has the whole text | - |
| R6 | Squash, Absorb | refusal with M | the button's and the rows' tooltip is M's `spoken` words, to the eye and to VoiceOver | without context: the code, as today |
| R6 | Move sheet's reason, drag ghost's hint | refusal with M | the same words | as above |
| R6 | "Opened" toast | a warning with a diagram | its tooltip is mono | without a diagram: sans, as today |

</intent-contract>

## Code Map

- `app/lib/src/jj_message.dart` -- `JjMessage.parts` / `spoken` / `hasDiagram`, private `_sentences`. Add `reason`.
- `app/lib/src/features/notifications/notifications_rail_item.dart:312` `_RowBody` -- the words a toast must match. Read only.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- `Semantics(label: message.toPlainText())`; `ZsToastForHost.forHost` copies every field. Toast text is under `ExcludeSemantics`.
- `app/lib/src/features/shell/shell_toasts.dart` ~839 `_ToastContent.build` -- `shown.forHost(...)`, the one place every shown toast passes.
- `app/lib/src/features/home/open_report_toast.dart` -- the only toast whose tooltip can hold a diagram and is not mono (`jj.config_alias_invalid`, see `crates/zanshin-jj/tests/it/creation_warnings.rs`).
- `app/lib/src/features/bookmarks/list_rail_item.dart:374` `_Note` -- one line, ellipsis; used in the hover preview and the panel. `_notes` builds the texts.
- `app/lib/src/features/graph/inspector_cut_tooltip.dart` -- tooltip only while a label is cut, or `always`; lacks `mono`.
- `app/lib/src/features/graph/graph_inspector.dart` ~4892-4971 `_SquashButton` (`_absorbDisabled`, `squashDisabled`), `graph_card_menu.dart:361` `_moveCheckOf`, `graph_drag.dart:871` `graphDropRows` -- each writes `refusal.context ?? refusal.code`.
- Tests: `packages/zanshin_ui/test/controls/zs_toast_test.dart`; in `app/test/`: `jj_message_test.dart`, `features/shell/shell_toasts_test.dart` (group 'keys and VoiceOver'), `features/bookmarks/list_rail_item_test.dart` (`withPanel`, 340 wide; 'a failed read keeps the rows…'), `features/graph/graph_inspector_test.dart` (~992-1117), `graph_move_sheet_test.dart` (81, 315), `graph_drag_test.dart` (~87-115), `features/home/home_page_test.dart` (~693-801). Helpers: `helpers/jj_marker.dart` (`wideJjError`, `wideJjErrorSpoken`, `spokenIn`). Real worker: `startTestWorker`; `features/graph/graph_error_real_worker_test.dart` breaks an alias with `configSet`.
- `app/widgetbook/folders/bookmarks.dart` -- `_Demo`, `_DemoSource` (the `stale` demo fails the second read).
- Design system, words only: `components/overlays/Toast.prompt.md` (last bullet), `readme.md` (dated list, newest last, before *Products / surfaces*).

**Places checked for jj's error text (R6):**
- Changed here: every toast (through the host), the "Opened" toast's tooltip, the Bookmarks and Tags note, the Squash button with its Squash and Absorb rows, the move sheet's reason, the drag ghost's hint.
- In words already: the graph's error card, the notifications list, the Push window (notes, rows, name field, footer), the Undo Timeline and an operation's changes, the inspector's files note and description error, the diff note, Settings' rows, text fields and remotes, the jj log Configurations window, the Projects window's notice.
- No diagram can arrive: the search field's error and menu row (the parse error's one-line message), the search's refusal row (ambiguous prefixes), Settings' Config file page (TOML message without a drawing), the Push rows' refusals and rejections (jj's fixed sentences), the stale and out-of-date notices, a blocked action's reason, the name sheet's errors and the remaining tooltips and announcements (the app's own strings or paths).

## Tasks & Acceptance

**Execution:**
- [x] `app/lib/src/jj_message.dart` -- add `reason`: the words below the last diagram; without words there `spoken`; without a diagram the text -- the note's visible text.
- [x] `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- an optional semantics label, set through `forHost`; without it the plain text -- the kit stays free of jj.
- [x] `app/lib/src/features/shell/shell_toasts.dart` -- pass `JjMessage(shown.message.toPlainText()).spoken`.
- [x] `app/lib/src/features/home/open_report_toast.dart` -- `tooltipMono` while the tooltip holds a diagram.
- [x] `app/lib/src/features/graph/inspector_cut_tooltip.dart`, `app/lib/src/features/bookmarks/list_rail_item.dart` -- `mono` for the cut tooltip; `_Note` as in the matrix.
- [x] `app/lib/src/features/graph/` -- one shared getter or function for an `ActionRefusal`'s words, used in the four places.
- [x] The tests named in the Code Map -- one witness per matrix row, red first; one real-worker test: a broken `mutable()` gives an `absorb` refusal whose words hold no drawing characters.
- [x] `app/widgetbook/folders/bookmarks.dart` -- a demo of the failed read with a diagram, 240 wide -- the visual check.
- [x] Design system `Toast.prompt.md`, `readme.md` -- say what VoiceOver gets and how the note looks.

**Acceptance Criteria:**
- R6: WHEN VoiceOver announces or reads a toast whose message holds a jj diagram, the system shall give it the words of the message's row in the notifications list, once, without the diagram's characters.
- R6: The system shall keep the toast's look and show the whole message with its diagram in mono in the toast's tooltip.
- R19: WHEN a Bookmarks or Tags read fails with a jj diagram, the system shall show jj's reason in words on up to three lines, with the start of the reason visible at the panel's narrowest width.
- R19: The system shall show that note's whole message in its tooltip, the diagram in mono, and give VoiceOver the words without the diagram's characters.
- R19: WHILE a note without a diagram fits on one line, the system shall show it as before.
- R6: WHEN jj refuses Absorb or Squash with a diagram, the system shall say jj's reason in words in the tooltip of the Squash button and of its menu's rows, to the eye and to VoiceOver.
- R6: The system shall give VoiceOver words, not the diagram, at every other label and tooltip that takes jj's error text.

## Implementation Notes

- `ActionRefusal.words` (an extension in `graph_actions.dart`) is the one getter for a refusal's text.
- `InspectorCutTooltip` gained `mono` and now also serves the panels' note.
- The review's patches were applied in the main session: the platform resumes a finished subagent only in the background, which this workflow forbids.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 32 findings — high 0, medium 0, low 22, false 10, maybe-false 0
- findings:
  - Blind Hunter
    - `[false]` `[reject]` `reason` repeats jj's generic sentence — for the name-pattern error it gives "Invalid string pattern. Invalid string pattern kind `bogus:`.", two different sentences, each once. The repeat that `spoken` drops stands above the diagram, which the note does not show.
    - `[low]` `[reject]` Graph refusal and stale-failure toasts have no tooltip — they had none before; they show the diagram themselves on up to 12 lines, and the bell's list keeps the whole message. The criterion says the tooltip "still" shows it.
    - `[low]` `[reject]` The host overrides a toast's own `semanticsLabel` — no toast sets one, so nothing is lost today.
    - `[low]` `[defer]` The Squash chevron says the same reason twice when jj refuses both verbs alike — `menuDisabledReason` joins both texts; older than this change.
    - `[low]` `[defer]` A mono tooltip wraps a source line wider than 300 px, so the marker leaves its column — the limit of `ZsTooltipBubble`, stated in `Tooltip.prompt.md`; older than this change.
    - `[low]` `[reject]` Keyboard users who see the screen cannot reach the note's tooltip — true; the cut text was out of reach before too, the decision puts the whole message in the tooltip, and a new focus stop is more than a correction.
    - `[low]` `[reject]` The "Opened" tooltip is sans for a conflict list, and mono for the app's own help line beside a diagram — the first is as before; the second is cosmetic.
    - `[low]` `[reject]` The hover preview has no test of its own — it builds the same `_Note` without a branch.
    - `[low]` `[patch]` No real-worker evidence for the note — added a test to `graph_error_real_worker_test`: a broken `revsets.short-prefixes` makes the bookmark and the tag read fail with a diagram, and `reason` is the line below it.
    - `[low]` `[patch]` The design system's *Failures* and the tooltip's `mono` rule do not know the note — one sentence each in `readme.md` and `Tooltip.prompt.md`.
    - `[low]` `[patch]` A test title still says "one-line note" — renamed.
    - `[false]` `[reject]` The note tests depend on their place in the file — that is how `loadAppFonts` is used in `notifications_rail_item_test` and `graph_toasts_test`; the helper's comment says so, and the suite runs in order.
    - `[low]` `[reject]` `InspectorCutTooltip` is no longer only the inspector's — a rename across its users, with no effect on behaviour; its comment names the second use.
    - `[low]` `[patch]` `openReportToast`'s doc comment is badly wrapped — rewritten.
  - Edge Case Hunter
    - `[low]` `[defer]` A wide source line wraps in the mono tooltip — the same entry as above.
    - `[false]` `[reject]` A refusal of drawn lines alone gives empty words — jj's parse errors always write a reason (`= …`) below the drawing; no such context was shown.
    - `[low]` `[reject]` The host overrides an entry's own label — as above.
    - `[low]` `[reject]` Graph and sync toasts cut after 12 lines have no tooltip — as above.
  - Verification Gap
    - `[low]` `[patch]` A test title still says "one-line note" — the same entry as above.
  - Intent Alignment
    - `[false]` `[reject]` Without words below the diagram the note starts with the text above it — the matrix sets this; jj always writes words there, and the other choice is an empty note.
    - `[low]` `[reject]` Toasts without a tooltip stay without one — as above.
    - `[false]` `[reject]` Eye and VoiceOver get different texts from the note — intended, see Design Notes; both meet the criterion.
    - `[false]` `[reject]` The move popover and the drag ghost are no label or tooltip — VoiceOver reads the popover's reason; the ghost gets its words from the same getter.
    - `[false]` `[reject]` The list of checked places is not in the diff — it is in this plan's Code Map.
    - `[low]` `[reject]` No test sends one message through the toast and its list row — both take `JjMessage.spoken`, and each has its own test with the same message.
    - `[low]` `[reject]` The mono tooltip is tested on the "Opened" toast only, not hovered — the other mono tooltips did not change; `zs_tooltip_test` shows how `mono` draws.
    - `[false]` `[reject]` No picture comparison of the toast's look — only the semantics label changed.
    - `[low]` `[reject]` The note's tooltip is read, not hovered — as for the toast's.
    - `[false]` `[reject]` The one-line note's look is checked by its line count, label and missing tooltip — its style and padding did not change.
    - `[low]` `[reject]` The Squash tooltips are read, not hovered — the semantics hint is read from the tree; the bubble draws the same string.
    - `[low]` `[reject]` The real-worker test ends at the refusal's words, for Absorb, with `gone(` — the widget tests start from such a refusal; `gone(& x` is drawn the same way.
    - `[false]` `[reject]` VoiceOver's speech itself is not tested — the ticket asks for the label.

## Design Notes

**What the note shows.** The decision of 2026-12-08 says "only jj's reason in words", and the criterion excludes "the text above" the diagram. So the visible text is what jj writes below its last diagram (the root cause), without "The bookmarks could not be read:". VoiceOver cannot hover for the rest, so it gets the whole message in words.

**Refusals repeat `context ?? code` four times.** Consolidate: the change is the same in each, and a fifth caller would otherwise bring the diagram back.

**Three lines for every note.** The criterion keeps only notes that fit on one line as they are; a longer failure text without a diagram is otherwise cut the same way.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test` -- expected: all pass
- `cargo make test-app <each touched test path>`, and `test/widgetbook`, `test/architecture`, `test/l10n` where they exist -- expected: all pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_ui` -- expected: no change

**Manual checks (if no CLI):**
- Catalogue (`flutter run -d macos -t widgetbook/main.dart` in `app`), the failed-read demo: the note shows the reason on at most three lines at 240, light and dark.

**Checks run (2026-12-08):**
- `flutter test` in `packages/zanshin_ui`: 613 passed.
- `cargo make test-app` on `test/widgetbook`, `test/architecture`, `test/l10n`, `test/features/{notifications,sync,shell,home,bookmarks,graph}` and `test/jj_message_test.dart`: 2935 passed. `test/widgetbook` and `test/features/bookmarks` again after the last edit of the demo's text: 668 passed.
- `cargo make --allow-private test-dart-analyze` and `test-ui-analyze`: 0 findings each.
- `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_ui`: 0 changed.
- Catalogue, `bookmarks/bookmarks/failed-read,-jj-diagram`, 240 wide, `night` and `paper`, by screenshot: the note shows only the reason, whole, on one line. Wrapping to three lines and the mono tooltip are checked by widget tests only; Marionette cannot hover.
- After the review's patches: `cargo make test-app` on `test/jj_message_test.dart`, `test/features/{shell,bookmarks,graph,home,notifications}`, `test/widgetbook`, `test/architecture`, `test/l10n`: 2740 passed. `flutter test` in `packages/zanshin_ui`: 613 passed. Analyze: `ui` 0 findings; `app` 1 finding in the new real-worker test (a type annotation), fixed, then 0 findings and that file's 18 tests passed again. Format: 0 changed.
- Not run: the full gate and coverage (gate rule). No Rust, FFI or schema file changed, so no cargo tests, codegen or parity oracle.

**Witnesses** (the test: the failure seen without the change):
- `jj_message_test`, "the reason: the words below the last diagram, without any the spoken words": expected 'Expected <argument>.', actual 'The tags could not be read: Failed to parse revset: Syntax error. Expected <argument>.'
- `zs_toast_test`, "the host's semantics label takes the plain text's place for VoiceOver alone": expected 'Expected an argument.', actual 'gone(\n     ^---'.
- `shell_toasts_test`, "a toast with jj's diagram shows it and says its words, once; one without says its text": the label was the raw text with 'Caused by:  --> 1:217…'.
- `home_page_test`, "the open toast's tooltip is in mono while a warning holds jj's diagram": expected true, actual false.
- `list_rail_item_test`, group "a failed read's note in the narrowest panel":
  - Bookmarks and Tags, "only the reason below jj's diagram…": found 0 widgets with the text "Function `nope` is unknown."
  - "a reason too long for three lines shows its start on three": found 0 widgets with the text "Expected `token0`…"
  - "a text without a diagram on two lines shows whole": expected (2, false), actual (1, true).
  - "… cut after three lines is whole in the tooltip": expected (3, true), actual (1, true).
  - "… that fits on one line stays as it is" is green with and without the change: it guards what must not change and is no witness.
- `graph_inspector_test`, group "refused with jj's diagram, to the eye and to VoiceOver" (both parts of the button, the Squash row, the Absorb row): expected the spoken words, actual 'Failed to parse revset: Syntax error\nCaused by:  --> 1:217…'.
- `graph_move_sheet_test`, "a refusal with jj's diagram shows its words": the reason was the raw text with the diagram.
- `graph_drag_test`, "a target whose rows are all refused with jj's diagram is not highlighted; the ghost says why": found 0 widgets with the words.
- `graph_error_real_worker_test` (real worker), "a broken mutable(): jj's refusal of absorb holds a diagram, the words the app shows do not": expected 'In alias `mutable()`: Expected <argument>.', actual ' --> 1:1\n  |\n1 | mutable()…'.
- `graph_error_real_worker_test` (real worker), "a broken revsets.short-prefixes: the bookmark and the tag read fail with a diagram…" was added in the review, after the change, and not run without it: it shows that jj's real text has the layout the note's tests use and is no witness.

## Auto Run Result

Status: built

**Summary.** Where jj's error holds a diagram, VoiceOver now gets jj's words: from every toast, from the note of the Bookmarks and Tags panels, and from the Squash button and its menu's rows. The note shows only jj's reason, on up to three lines, and its tooltip has the whole message in mono. The move popover's reason and the drag ghost's hint had the same fault and are in words too. The Code Map lists the places that were checked.

**Files changed**
- `app/lib/src/jj_message.dart`: `reason`, the words below the last diagram.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart`: an optional `semanticsLabel`, also through `forHost`.
- `app/lib/src/features/shell/shell_toasts.dart`: gives every shown toast its words.
- `app/lib/src/features/home/open_report_toast.dart`: the tooltip is mono while it holds a diagram.
- `app/lib/src/features/bookmarks/list_rail_item.dart`, `app/lib/src/features/graph/inspector_cut_tooltip.dart`: the note and its tooltip.
- `app/lib/src/features/graph/graph_actions.dart`, `graph_inspector.dart`, `graph_card_menu.dart`, `graph_drag.dart`: `ActionRefusal.words` and its four uses.
- `app/widgetbook/folders/bookmarks.dart`: the demo "Failed read, jj diagram".
- Tests: `jj_message_test`, `zs_toast_test`, `shell_toasts_test`, `home_page_test`, `list_rail_item_test`, `graph_inspector_test`, `graph_move_sheet_test`, `graph_drag_test`, `graph_error_real_worker_test`.
- Design system (repo files only): `readme.md`, `Toast.prompt.md`, `Tooltip.prompt.md`.

**Review.** 32 findings: 22 low, 10 false.
- Patched, 4 entries, all low: a real-worker test for the failed bookmark and tag read, the design system's rules, a test title, a doc comment.
- Deferred, 2 entries, both low and older than this story: the doubled reason at the Squash chevron, and wide diagrams that wrap in a mono tooltip.
- Rejected: every other finding, each with its reason in the Review Triage Log.

**Follow-up review:** not recommended. No high and no medium entry was patched (patched: high 0, medium 0, low 4).

**Verification.** All targeted checks pass; see *Checks run* and *Witnesses*. The full gate and coverage were not run (gate rule).

**Residual risks**
- VoiceOver itself was not run; the tests read the semantics labels.
- The note's tooltip was not seen on screen, because Marionette cannot hover. A source line wider than about 40 characters wraps there (deferred).
- With a diagram the visible note no longer says "The bookmarks could not be read:"; the tooltip and VoiceOver do.
