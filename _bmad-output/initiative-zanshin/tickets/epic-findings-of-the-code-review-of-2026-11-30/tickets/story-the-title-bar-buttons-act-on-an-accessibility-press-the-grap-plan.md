---
title: "The title-bar buttons act on an accessibility press; the graph's error card, the notifications list and a leaving toast read well"
type: bugfix
ticket: '57'
created: '2026-12-07'
status: done
baseline_revision: '038ed2435c3fa8a1b8439db47d50f9dbc2a32315'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-title-bar-buttons-act-on-an-accessibility-press-the-grap.md
warnings: [oversized]
deferred:
  - summary: >-
      The notifications list still reads jj's whole diagram to VoiceOver, with its drawing characters.
    evidence: |-
      `_DiagramText` labels an unfolded row with the message's plain text, and a folded row is one text as before.
      The graph's error card says `JjMessage.spoken` instead. The story's criterion 4 carries only the sideways
      scroll over to the list, so the row's label was left as it was.
    location: >-
      app/lib/src/features/notifications/notifications_rail_item.dart, _DiagramText
    severity: medium
    resolved: >-
      2026-12-07 — fixed (plan-14-57-closing-run, commit 0e55860b): the list says jj's reason in words, folded and
      unfolded.
  - summary: >-
      Other views of jj's error text, such as the push sheet, may wrap a diagram, so its marker points at nothing.
    evidence: |-
      `push_sheet.dart` (`_errorText`) and `push_sheet_model.dart` join `error.context` and the hints into one
      wrapping text. The worker reports a broken `remotes.origin.fetch-bookmarks` with a diagram (`glob_paren_error`
      in crates/zanshin-jj/tests/it/main.rs). Not seen in the push sheet: open it with such a setting to settle it.
    location: >-
      app/lib/src/features/sync/push_sheet.dart
    severity: medium (unverified)
    resolved: >-
      2026-12-07 — fixed (plan-14-57-closing-run, commit 0e55860b): real with `git.private-commits`, `revsets.git-push`
      and `templates.git_push_bookmark`. The push sheet and the other views that wrapped jj's text scroll the diagram.
  - summary: >-
      The resting title-bar buttons still need a look in the running app, in Night and Paper.
    evidence: |-
      The story asks for this check. The unattended run may not record the screen. A temporary runner test drew the
      title bar into bitmaps: the pixels at opacity 0.001 equal those at 0, in the dark and the light appearance.
      A look at a project window and a dialog at rest settles it: only the rings may show.
    location: >-
      app/macos/Runner/MainWindowChrome.swift, restingButtonAlpha
    severity: medium (unverified)
    resolved: >-
      2026-12-08 — checked in the running app (Claude): only the three rings show at rest, in the project window and in
      Settings, in Night and in Paper.
---

<intent-contract>

## Intent

**Traces:** R6

**Problem:** Five flaws seen in the running app. The resting title-bar buttons ignore an accessibility press. The graph's error card reads jj's diagram to VoiceOver twice, and a wrapped diagram line leaves jj's `^---` marker pointing at nothing. The notifications list wraps "4m ago · Happened 3 times". A toast that leaves after "Retry" loses the button and its width while it still fades.

**Approach:** Keep the resting native buttons minimally opaque instead of fully transparent. Cut jj's text into its drawn diagram lines and the words around them, once, for the card and the list: the drawn lines scroll sideways and open on the marker, VoiceOver gets the words. Shorten the list's count. Let a leaving or replaced toast show the toast built last.

## Boundaries & Constraints

**Always:**
- R6 criteria 1–7 of the story file hold as written there.
- The words of jj's errors stay verbatim on screen.
- Follow `_bmad-output/project-context.md`: SPDX first line, ARB strings with `@key` descriptions and `flutter gen-l10n`, no story or ticket names in comments, controllers hold no `BuildContext`, one public widget per file, a file named after its first public class.
- Edit files with Edit/Write only, never through Bash (`sed`, `perl`, `python`, heredocs). Plain `cat`/`head`/`tail` is denied too: use Read.
- Run every command in the foreground. Never commit; the orchestrating run commits.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change when "Retry", "Undo" and "Redo" show in a standing toast or in the list, the words of jj's errors, or which faults the card names (Story 14.55).
- Change `_bmad-output/implementation-artifacts/design/` or publish to claude.ai: design-system changes go to `_bmad-output/implementation-artifacts/design_system/` only.
- Change how a toast itself wraps a diagram, or the tooltip.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R6 | jj chain with a pest diagram | `Failed to parse revset: Syntax error\nCaused by:  --> 1:6\n  \|\n1 \| gone(\n  \|      ^---\n  \|\n  = expected <expression>` | VoiceOver: "The graph could not be loaded. Failed to parse revset: Syntax error. Expected <expression>." | none |
| R6 | pest diagram alone | the same from ` --> 1:6` on | "The graph could not be loaded. Expected <expression>." | none |
| R6 | TOML diagram | `…as TOML document\nCaused by: TOML parse error at line 1, column 6\n  \|\n1 \| [user\n  \|      ^\nunclosed table, expected …` | "… as TOML document. Caused by: TOML parse error at line 1, column 6. Unclosed table, expected …." | none |
| R6 | numbered causes | `X: Invalid string pattern\nCaused by:\n1:  --> 1:1 …  = Invalid string pattern\n2: Invalid string pattern kind …` | each reason once, without `Caused by:`, `1:`, `2:` | none |
| R6 | several diagrams in one message | an error inside an alias | each diagram scrolls on its own and opens on its own marker | none |
| R6 | no diagram | one line, or lines without a marker | announced and shown as before, wrapping | none |
| R6 | marker wider than the box | `^-------…-^` | opens on the marker's start | none |
| R6 | `dismiss()` and a model change before the next frame | tap on "Retry" | the leaving toast keeps buttons, text and width | none |
| R6 | replaced by a toast of its kind, then its model changes | fading under the new one | keeps its look; the new toast follows its model | none |
| R6 | same entry shown again during its exit | model changed meanwhile | shows the model's current state and follows it | none |

</intent-contract>

## Code Map

- `app/macos/Runner/MainWindowChrome.swift` -- `TrafficLightOverlayView.applyState` (line 791) sets `alphaValue` 0 at rest; the class doc (405-433) claims a fully transparent button stays clickable. The comments "native buttons transparent" (506, 719, 758) follow.
- `app/macos/RunnerTests/RunnerTests.swift` -- `plainWindow()`, `settle()`, `buttons()`; lines 259, 268, 307 assert `[0, 0, 0]` at rest.
- `app/lib/src/features/graph/graph_error_card.dart` -- label `'$title. $reason'` (64); `_Message` shows template, reason, hints; the card's `ZsScrollArea` is vertical.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- `_RowBody` (text, folded to 2 lines), `_RowFooter` (time, count, buttons), `_exceeds` (the TextPainter pattern to reuse).
- `app/lib/src/features/shell/shell_toasts.dart` -- `_ToastMotion` (`shown`, `replaced`, `closing`, `_sync`), `_ToastStack`, `_Shown`, `_Toast`, `_ToastContent`.
- `app/lib/src/features/sync/sync_model.dart` -- `_fetchFailedEntry` (564): `if (canFetch)`; read only.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- `controller` (vertical) is required; `handleKey` acts only with its own viewport focused; an area holding a focusable is no Tab stop.
- `packages/zanshin_ui/lib/src/design/zs_metrics.dart` -- `panelWMin` 240, `scrollGutter` 14.
- `app/lib/l10n/app_en.arb` -- `notificationsTimes` (287) stays for VoiceOver.
- Diagram shapes: pest 2.9.5 `src/error.rs:534-687` (also `| ...`, two source lines, wider gutters, `^`, `^^`, `^--^`, `^---`, tabs kept in the marker line); toml_edit 0.25.17 `src/error.rs:104-152` (`^^^^`, no `=` line, words below). Real texts: `crates/zanshin-jj/tests/it/bookmark_ops.rs:525`, `warnings.rs:256`.
- Tests to extend: `app/test/features/graph/graph_error_card_test.dart`, `graph_error_real_worker_test.dart`, `app/test/features/notifications/notifications_rail_item_test.dart`, `app/test/features/shell/shell_toasts_test.dart`, `app/test/features/sync/sync_model_test.dart`, `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart`.
- Catalogue: `app/widgetbook/folders/graph.dart` (`_LoadErrors`, 3575), `app/widgetbook/folders/notifications.dart`.
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/overlays/graph-error.card.html`, `Notifications.{jsx,d.ts,prompt.md}`, `notifications.card.html`, `_ds_bundle.js` (the Notifications block by hand, line 4155, and its source hash as earlier readme entries describe), `_ds_manifest.json` if a card's name or subtitle changes, `readme.md` (a dated entry on top of the 2026-12-07 ones, in their form). `.claude/skills/design-artifacts/SKILL.md` section E describes the bundle.

## Tasks & Acceptance

**Execution:**
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- test: at rest, `accessibilityPerformPress()` on close, minimise and zoom of a `.main` window, and on close and zoom of a `.secondary` one, each shown without focus, reaches the window (delegate `windowShouldClose` / `windowShouldZoom`, the miniaturize notification or an overridden `miniaturize`) -- see it red first
- [x] `app/macos/Runner/MainWindowChrome.swift` -- one named resting-alpha constant instead of 0, doc comment corrected -- AppKit refuses a press on a button at 0
- [x] `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` (+ test) -- `controller` becomes optional, so an area can scroll sideways only; keys a nested area leaves reach the area around it -- otherwise a diagram's Tab stop would end keyboard scrolling of the card
- [x] `app/lib/src/jj_message.dart` (+ unit test) -- cuts jj's text into drawn diagram parts (with the marker's range) and words, and gives the spoken sentence -- one rule for card and list
- [x] `app/lib/src/jj_diagram.dart` -- the widget for one drawn part: mono, no wrapping, sideways `ZsScrollArea`, first frame already on the marker
- [x] `app/lib/src/features/graph/graph_error_card.dart` (+ tests) -- shows the parts; the label is title + spoken reason; template and reason are silent, hints keep their text
- [x] `app/lib/src/features/notifications/notifications_rail_item.dart`, `app/lib/l10n/app_en.arb` (+ tests) -- an unfolded message shows its diagrams the same way; footer "4m ago · 3×", one line, ellipsis, VoiceOver "Happened 3 times"
- [x] `app/lib/src/features/shell/shell_toasts.dart` (+ tests) -- a leaving or replaced toast shows the `ZsToast` built last
- [x] `app/test/features/sync/sync_model_test.dart` -- with the real `SyncModel` in a `ShellToastView`: a tap on "Retry" keeps button and width until the toast is gone; a standing toast loses the button when a fetch starts elsewhere
- [x] `app/widgetbook/folders/graph.dart`, `notifications.dart` -- a diagram wider than the card; a repeated failure with "Show more" and an action
- [x] design-system files of the Code Map -- the diagram that scrolls sideways and the short count

**Acceptance Criteria:**
- R6: WHEN an accessibility press reaches close, minimise or zoom of a resting window that has the button, the system shall do what a click on it does, with or without focus.
- R6: WHILE the buttons rest, the system shall show only the rings, in Night and Paper.
- R6: WHEN the error card appears with a diagram, the system shall announce title and reason in words, once, without the diagram's drawing characters.
- R6: WHILE the error card shows, the sentence with the setting, the hints and the path shall each be readable as their own text.
- R6: WHEN a diagram line is wider than the card, the system shall keep it on one line, scroll the diagram sideways and open with the marker visible under the part it marks.
- R6: WHEN the notifications list shows such a message unfolded, the same shall hold there.
- R6: WHILE the panel is 240 wide, the system shall show "4m ago · 3×" whole, on one line beside "Show more" and "Retry", in the app's own fonts.
- R6: IF the footer's text does not fit, THEN the system shall end it with an ellipsis and not wrap it.
- R6: WHEN a toast leaves or is replaced, the system shall keep its last buttons, text and width until it is gone, while standing toasts and the list's rows follow their model.

## Implementation Notes

- **Resting alpha:** 0.001. AppKit acts on an accessibility press at this value, and it is below 1/510.
- **The list had the fault too:** before the change the marker of an unfolded diagram stood beside the part it marks (186.0 expected, 117.0 found), so the sideways scroller is used there as well.
- **Footer at 240:** "4m ago · 3×" did not fit by 14.6 px in the app's fonts. The footer now has no gaps, its buttons have 6 instead of 8 at the sides, and the last button reaches 6 into the row's right padding, so its label ends where the text does. Available now: 73 px; "4m ago · 3×" needs 65.6, "48m ago · 3×" 72.75. A longer text ends in an ellipsis.
- **`overlays.css`** is not in the Code Map, but it holds the footer's values, so it changed with the component.
- **`ZsScrollArea.controller` is nullable now.** Four existing test lookups in three files of `app` needed a `!`. `home_page_test.dart` waited for "Happened 2 times" and now waits for "· 2×".
- Two graph tests each had their own font loader; both use the new `test/helpers/app_fonts.dart`.
- In the design system's `Notifications`, an unfolded diagram scrolls sideways but opens at its start. Opening on the marker is written down as a rule and shown on the error card only.
- **Review patches:** the orchestrating run made them itself. Resuming the implementing subagent runs it in the background, which this run forbids.
- A diagram that scrolls is a Tab stop, so VoiceOver gets a name for it, "Diagram". Its lines stay silent.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 39 findings — high 0, medium 7, low 20, false 9, maybe-false 3
- findings (Blind Hunter):
  - `[medium]` `[patch]` A wide diagram is a Tab stop without an accessibility node — real: `ZsScrollArea` is a Tab stop while it overflows, and both callers excluded its semantics. `JjDiagram` now silences only its lines, and a diagram that scrolls is named "Diagram" (new string `jjDiagram`); one that fits stays silent.
  - `[low]` `[reject]` The offset is read once, so a narrower panel can hide the marker — real, but the criterion is about opening, the diagram still scrolls, and following the width until the user scrolls needs new state.
  - `[low]` `[reject]` "48m ago · 10×" is cut at the narrowest panel — real; criterion 5 says such a text ends in an ellipsis.
  - `[low]` `[reject]` The cut takes the count first, and there is no tooltip — real; criterion 5 asks for an ellipsis at the end of the text, VoiceOver still says all of it, and a wider panel shows it.
  - `[low]` `[patch]` The fixture for `gone(` ended in `<expression>`; jj answers `<argument>` — real, as the real-worker test shows. Both test files now use jj's text. The plan's matrix keeps the story's example sentence.
  - `[low]` `[reject]` VoiceOver gets neither the faulty source nor its position, nor the template — real, and decided by Ralph on 2026-12-07: the announcement holds the reason in words and the message box is silent.
  - `[medium]` `[defer]` The notifications list still reads the raw drawing to VoiceOver — real and older than this change; criterion 4 carries only criterion 3 over to the list.
  - `[maybe-false]` `[defer]` Other views of jj's error text, such as the push sheet, may wrap a diagram — older than this change. `push_sheet.dart` puts `error.context` into a wrapping note; a broken `remotes.origin.fetch-bookmarks` with the push sheet open would show whether a diagram gets there.
  - `[low]` `[reject]` The design system's `ScrollArea` has no sideways-only axis and passes no keys on — real, but `axis="both"` draws the same, the story asks for two descriptions only, and the fix changes another component and the bundle.
  - `[low]` `[patch]` The design system says a list diagram opens on its marker, its component opens at the start — real. `Notifications.prompt.md` and the readme entry now say which does what.
  - `[low]` `[reject]` `aria-label` on a plain `<span>` in `Notifications.jsx` — real by the ARIA rules, but the component is a drawing for the app's author; the app's own label is tested.
  - `[maybe-false]` `[defer]` The resting buttons were not seen in the running app — the bitmaps were equal, the app itself could not be captured here. A look at the app in Night and Paper settles it.
  - `[low]` `[reject]` The runner tests have no window with focus, no full screen and no hover-out — real gaps, but `applyState` is the only place that sets the resting opacity, animated or not, and focus does not enter into it. A test with key focus or full screen depends on the machine's session.
  - `[low]` `[reject]` Home, End and Page keys do nothing sideways — real; ← and → repeat while held, and Home and End must reach the card around the diagram.
  - `[low]` `[reject]` With CJK or emoji in the source the marker stands too far left — real; jj's own output has the same shift in a terminal, and correcting it means laying out every glyph in a cell.
  - `[false]` `[reject]` `_slice` fails on a `WidgetSpan` or a `semanticsLabel` — no toast message holds either; `semanticsLabel` occurs in no span of the app.
  - `[low]` `[patch]` `shownLast` stays after the exit — real, harmless; it is cleared with `shown`.
  - `[false]` `[reject]` The loop over the parts exists twice — six lines each, one over a plain text and one over styled spans; the rule itself is once, in `JjMessage`, and no diverging caller was named.
- findings (Edge Case Hunter):
  - `[medium]` `[patch]` Tab focuses a diagram without an accessibility node — the same entry as above.
  - `[low]` `[reject]` A narrower box after opening ignores the new offset — as above.
  - `[low]` `[reject]` CJK or emoji before the marked part — as above.
  - `[low]` `[patch]` The design system's `Notifications` opens a diagram at its start — as above, the same entry.
  - `[medium]` `[defer]` VoiceOver reads the drawing in the list — as above, the same entry.
- findings (Verification Gap):
  - `[medium]` `[patch]` No test presses the button a leaving toast keeps — the leaving test now taps it and expects no press.
  - `[low]` `[patch]` `expectMarkerUnder` accepts a cut marker that would fit — the helper now asks for the whole marker when it fits; new test with markers of 70 % and of the full width.
  - `[medium]` `[patch]` No test compares the fold with the drawn width — new test that widens the panel pixel by pixel over the two-line limit.
  - `[low]` `[patch]` A marker less than 16 narrower than the box is cut at its end — real: 709 found, at most 698 allowed. The room beside the marker now shrinks to what is free.
- findings (Intent Alignment, descriptive):
  - `[maybe-false]` `[defer]` The resting look: bitmap instead of the running app — the same entry as above.
  - `[false]` `[reject]` The press is tested on a stand-in window — it is the witness the story asks for, and it carries the app's own `MainWindowChrome`; the rest of the way is what File › Close Window already uses.
  - `[false]` `[reject]` The example sentence shows only for hand-written input — the criterion says "such as"; the real-worker test pins what jj gives.
  - `[false]` `[reject]` A quoted `` `|` `` is still spoken — it is a token jj expected, not drawing.
  - `[low]` `[reject]` The template's source is silent — as above, decided.
  - `[low]` `[reject]` The marker may lie below the fold of a low card — real for a small window with a long message; the card scrolls vertically as before, and Ralph's decision is about the sideways scroll.
  - `[medium]` `[defer]` VoiceOver in the list reads the whole text, drawing included — as above, the same entry.
  - `[false]` `[reject]` VoiceOver is tested on the semantics tree — that is what the story's witnesses ask for.
  - `[false]` `[reject]` Undo and Redo are tested through the shared host only — the change is in that host, the same for every toast.
  - `[false]` `[reject]` The footer — the lens found test and intent on the same surface.
  - `[low]` `[patch]` The design system's text goes further than its component — as above, the same entry.
  - `[false]` `[reject]` Changes the intent does not name (`ZsScrollArea`, the Tab stop, the footer's padding) — each is needed for criteria 3 and 5 and is tested; no bad outcome was named.

### 2026-12-07 — Review pass (follow-up)
- verdicts: 27 findings — high 0, medium 4, low 17, false 5, maybe-false 1
- findings (Blind Hunter):
  - `[low]` `[reject]` VoiceOver gets neither the template nor the faulty source — carried: decided by Ralph on 2026-12-07, the box is silent. The comment above the template is true: the label says the reason.
  - `[low]` `[reject]` The node "Diagram" has a name and no content — real; criterion 2 keeps the box silent, and the name is there only because a Tab stop needs one.
  - `[medium]` `[defer]` The notifications list reads the raw drawing to VoiceOver — carried, in `deferred` since the first pass.
  - `[low]` `[reject]` A narrower panel can hide the marker of an open diagram — carried: the criterion is about opening, and the diagram still scrolls.
  - `[low]` `[reject]` CJK or emoji before the faulty part shift the marker — carried: jj's own output has the same shift in a terminal.
  - `[low]` `[reject]` Home, End and Page keys do nothing sideways — carried: they must reach the card around the diagram.
  - `[low]` `[reject]` The design system's `ScrollArea` has no sideways-only axis — carried: it draws the same, and the fix changes another component and the bundle.
  - `[low]` `[patch]` `Notifications.prompt.md` reads as if the design system's component were a Tab stop named "Diagram" — real; only the app is. The sentence now says which does what. The same finding's `aria-label` on a `<span>` is carried as rejected.
  - `[low]` `[reject]` The cut takes the count first, without a tooltip — carried: criterion 5 asks for an ellipsis at the end.
  - `[low]` `[reject]` The footer's buttons touch, so a focus ring lies on the neighbour — real, but the ring reaches 4 and the neighbour's label starts after 6. It needs focus on one button and the pointer on the other, and a gap costs the room criterion 5 needs.
  - `[low]` `[reject]` `JjMessage` is cut twice per build — real and without effect: a few regular expressions over a few lines, only for an error card or an unfolded row. Passing it down adds parameters.
  - `[low]` `[reject]` "No pixel changes colour" holds for 8-bit channels only, and the tests have no hover-out and no full screen — the comment names the 8-bit channel; one step of 10 bits cannot be seen. The test gaps are carried: `applyState` is the only place that sets the opacity.
- findings (Edge Case Hunter):
  - `[low]` `[reject]` A narrower box after opening ignores the new offset — carried, as above.
  - `[low]` `[reject]` CJK or emoji before the marked part — carried, as above.
  - `[low]` `[reject]` `aria-label` on a plain `<span>` in `Notifications.jsx` — carried: the component is a drawing for the app's author.
  - `[medium]` `[defer]` VoiceOver reads the drawing in the list — carried, as above.
- findings (Verification Gap):
  - `[medium]` `[patch]` The alias fixtures use the CLI's numbered causes; the graph's error joins them with `: `, so a reason and the next diagram's position share a line — real: no test held such a line, the code was right. New: a `revsets.log` with a broken alias on the real worker, and the same form in `jj_message_test`; the card test's fixture has the graph's form now.
- findings (Intent Alignment, descriptive):
  - `[medium]` `[defer]` The list's VoiceOver text keeps the drawing — carried, as above.
  - `[low]` `[reject]` The press is tested on a stand-in window, without focus and without full screen — carried.
  - `[maybe-false]` `[defer]` "Only the rings" is tested as a number, not seen — carried, in `deferred` since the first pass; a look at the app settles it.
  - `[false]` `[reject]` The announcement is tested on the semantics tree — carried: the story's witnesses ask for that.
  - `[low]` `[reject]` The template's source is silent — carried, decided.
  - `[low]` `[reject]` The marker may lie below the fold of a low card, and a resize does not follow it — carried.
  - `[false]` `[reject]` The marker tests run in a font where every glyph has the same width — `JjDiagram` sets the mono family itself for both callers, and the list test reads that family; it fails without it.
  - `[false]` `[reject]` Undo and Redo are tested through the shared host only — carried.
  - `[false]` `[reject]` `ZsScrollArea` changes for every user — carried: needed and tested.
  - `[false]` `[reject]` The design system's `Notifications` opens a diagram at its start — its text says so; criterion 7 asks for a description.
- witness check of this pass (asked for by the dispatch; not counted above). Each listed test was read against its change, and where the entry's failure did not show that the test can fail on a line, the line was taken back for one run:
  - `[medium]` `[patch]` "a diagram wider than the card … opens on the marker, on the first frame" passed with the scroll done after the first frame — the test now reads the offset at the end of the diagram's first frame.
  - `[low]` `[patch]` "another diagram in the card's place opens on its own marker" passed without the diagram's key: the second message had other parts, and its marker lay where the first one's did. It now puts a diagram with its marker at the other end in the same place first. ("a marker that fits the card …" did fail without the key.)
  - `[low]` `[patch]` Five changes had no failure of their own under "Witnesses": the silent template, the footer's VoiceOver label, the room for the scroll bar, the mono font in the list, and the leaving toast's element — their tests do fail without them; the entries are added.

## Design Notes

- **Resting alpha.** Prefer a value below half a step of an 8-bit channel (under 1/510, such as 0.001), so no pixel can change colour; the story measured only 0, 0.01 and 1. If AppKit refuses it, take the smallest that works and say so. A resizable window's zoom button enters full screen on a click; `collectionBehavior = .fullScreenNone` in the test makes it zoom.
- **What scrolls.** A drawn part is a run of consecutive gutter lines (spaces, an optional line number, `|`) that holds a marker line. Only it stays unwrapped, because only its columns must line up. The ` --> 1:6` line and the `  = expected …` line stand outside the scroller and wrap like the other words: in one scroller, opening on a far marker would push jj's reason out of view.
- **Spoken reason.** A message without a diagram stays as it is. Else: drop the drawn lines, the ` --> L:C` position, the leading `=`, a cause's number and a `Caused by:` with nothing after it; each rest is one sentence, capitalised, ending in a full stop unless it ends in punctuation; a sentence an earlier one already ends with is left out. A quoted `` `|` `` in "expected …" is jj's word, not drawing, and stays.
- **First frame.** Measure with a `TextPainter` in a `LayoutBuilder` and create the `ScrollController` with that `initialScrollOffset`; key the widget by its text. Leave a little room around the marker. The scroll bar must not cover the marker line.
- **List.** A toast's message is an `InlineSpan`; its parts need slices that keep the styles (only `TextSpan`s occur). A diagram is mono there even when its span names no font. Row text stays one VoiceOver label, as today. Folded rows do not change.
- **Toast.** The `ZsToast` built last must outlive the move from `shown` to `replaced`, which is another element, so `_ToastMotion` keeps it. The host's `forHost` values are applied on top.
- **Footer.** At 240 the row has about 180 for time, two buttons and gaps. Measure with the real fonts; if "4m ago · 3×" does not fit, tighten the footer's gaps first.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` -- expected: all runner XCTests pass
- `cargo make test-app test/features test/l10n test/widgetbook test/architecture test/macos` -- expected: pass
- `flutter test` in `packages/zanshin_ui` -- expected: pass
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` over the touched Dart files of `app` and `packages/zanshin_ui` -- expected: no change

**Manual checks:**
- Catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`): the error cards and the notifications list in Night and Paper, against the DS cards.
- Running app: the resting title-bar buttons show rings only, in Night and Paper.

**Checks run (2026-12-07):**
- `cargo make --allow-private test-runner`: 23 of 23 passed.
- `cargo make test-app test/jj_message_test.dart test/features test/l10n test/widgetbook test/architecture test/macos`: 8 failures, all in `home_page_test.dart`. One test waited for the old count text; the other seven failed after it in the same file. With that text corrected, the file passed, and so did the whole `app` suite (`cargo make test-app`, 3701 tests).
- `flutter test` in `packages/zanshin_ui`: 593 passed.
- `cargo make --allow-private test-dart-analyze`: 13 findings at first, 0 after the fixes. `test-ui-analyze`: 0 findings.
- `dart format --set-exit-if-changed` over the touched files of `app` and `packages/zanshin_ui`: no change.
- Catalogue through Marionette, `graph/load-error/variants` and `notifications/list/repeated` (folded in Paper, unfolded in both), Night and Paper, against the DS cards from the `design-system-preview` server: the marker stands under its part, the scroll bar leaves it free, the footer is one line.
- Resting title-bar buttons: **not seen in the running app.** `screencapture` has no permission to record the screen here. Instead a temporary runner test drew the title bar of a project window into a bitmap, in the dark and the light appearance: the pixels at alpha 0.001 equal those at 0 and show rings only; at 1 they differ. The test is removed again; the permanent press tests assert an alpha below 1/510.
- After the review patches, all again: the runner's XCTests 23 of 23; `cargo make test-app` in three runs, `test/features/graph` 1716, the other feature folders with `test/jj_message_test.dart`, `test/l10n`, `test/architecture` and `test/macos` 1173, `test/widgetbook` 569, all passed; `packages/zanshin_ui` 593 passed; `test-dart-analyze` 1 finding, 0 after its fix; `test-ui-analyze` 0; `dart format` no change. The catalogue was not looked at again: the patches change no pixel, except where a marker is nearly as wide as its box.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust file changed.

**Checks run in the follow-up pass (2026-12-07; it changed tests and one sentence of the design system, no app code):**
- `cargo make test-app test/jj_message_test.dart test/features test/l10n test/architecture test/macos`: 2890 passed; `cargo make test-app test/widgetbook`: 569 passed.
- `flutter test` in `packages/zanshin_ui`: 593 passed.
- `cargo make --allow-private test-runner`: passed.
- `cargo make --allow-private test-dart-analyze` and `test-ui-analyze`: 0 findings each.
- `dart format --set-exit-if-changed` over the three changed test files: no change.
- Not run: the full gate and coverage, by the gate rule; the catalogue and the running app, because no pixel changed.

**Witnesses** (each seen failing without its change):
- `RunnerTests.testAnAccessibilityPressOnTheProjectWindowsRestingButtonsReachesTheWindow`: `("[]") is not equal to ("["close", "miniaturize", "zoom"]")`.
- `RunnerTests.testAnAccessibilityPressOnADialogsRestingButtonsReachesTheWindow`: `("[]") is not equal to ("["close", "zoom"]")`.
- `zs_scroll_area_test`, "an area that only scrolls sideways is the Tab stop inside a vertical one …": expected `(40, 200)`, actual `(40.0, 800.0)`. The optional controller was already in place, the key change was not.
- `jj_message_test` (change taken back for one run, every message one part): "the spoken text …" expected `Failed to parse revset: Syntax error. Expected <expression>.`, actual `Failed to parse revset: Syntax error\n…`; "only the gutter lines around a marker are drawn …" differs at location [0]; "each diagram has its own marker …" actual `[]`. "a message without a diagram …" passes with and without the change: it guards what stays.
- `graph_error_real_worker_test` (same run): the `revsets.log` that does not parse expected `The graph could not be loaded. Expected <argument>.`, actual `The graph could not be loaded.  --> 1:6\n…`; the broken TOML file expected a label ending in `… as TOML document. Caused …`, actual `… as TOML document\n…`.
- `graph_error_card_test`: "VoiceOver hears the reason of a diagram once …" had the label `The graph could not be loaded. Failed to parse revset: Syntax error\n…`; "a diagram wider than the card …" expected 612.5, actual 302.0; "each diagram of a message opens on its own marker" expected 2 matching candidates, found 0; "a marker wider than the card opens at its start" and "another diagram in the card's place …" `Bad state: No element`.
- `notifications_rail_item_test`: "unfolded, its marker stands under the part it marks …" expected 186.0, actual 117.0; "after another text and in colour …" expected 368.0, actual 386.5; "in the real fonts, at the narrowest panel …" expected less than 24.0, actual 48.0, and before the gaps were tightened the text was cut off; "a failure reported again is one entry on top …" found no `now · 2×`.
- `shell_toasts_test`, "a toast whose model changes": leaving, expected `(Moved at first, true, 319.0)`, actual `(Moved before the frame, false, 331.0)`; replaced, expected `(Old standing, false, 206.0)`, actual `(Old at first, true, 294.0)`; shown again during its exit, expected `Moved at first`, actual `Moved meanwhile`.
- `sync_model_test`, the tap on "Retry": expected `(1, 450.5)`, actual `(0, 350.0)` after 0 ms.

From the review (the fixture's `<expression>` in the notes above is `<argument>` since then):
- `graph_error_card_test`, "a diagram that scrolls is a Tab stop with a name for VoiceOver …": expected label `Diagram`, focusable and focused; actual the card's own scroll area, `label was` another one. The test focused the diagram directly then; it presses Tab now.
- `notifications_rail_item_test`, "unfolded, its marker stands under the part it marks …": expected label `Diagram`, actual `label was Failed to parse revset: Syntax error …`.
- `graph_error_card_test`, "a marker that fits the card shows whole …": expected at most `698.01`, actual `709.0`.
- Guards of lines that were right already, each seen failing with its line taken back: `notifications_rail_item_test`, "Show more is there exactly when …" (without `- reach`): expected `true`, actual `false` at 0 wider; `shell_toasts_test`, the leaving toast's tap (without `ignoring: closing`): expected `0`, actual `1`.
- Clearing `shownLast` after the exit changes no behaviour.

From the follow-up pass, which changes no behaviour (each line was right; the test was seen failing with the line taken back):
- `graph_error_card_test`, "a diagram wider than the card … on the first frame …" (scrolled after the first frame instead): expected `988.5`, actual `0.0`, "on the first frame".
- `graph_error_card_test`, "another diagram in the card's place …" (without the diagram's key): expected at least `302.0`, actual `-578.5`; (without the room for the scroll bar): expected at most `373.0`, actual `387.0`.
- `graph_error_card_test`, "VoiceOver hears the reason of a diagram once …" (template not silent): `at location [3] is 'description.frst_line()'`.
- `graph_error_real_worker_test`, a `revsets.log` that "uses an alias that does not parse", and `jj_message_test`, "the spoken text …" (a line loses either its `= ` or its position, not both): expected ``In alias `bad`: Expected …``, actual ``In alias `bad`:  --> 1:4. Expected …``.
- `notifications_rail_item_test`, "in the real fonts, at the narrowest panel …" (without `semanticsLabel`): `label was 4m ago · 3×`; "after another text and in colour …" (without the mono font): differs at location [2].
- `shell_toasts_test`, "leaving it keeps its look …" (another widget for a leaving toast): the element is `DEFUNCT`, "it goes on, so VoiceOver hears no new toast".

## Auto Run Result

Status: built

**Summary.** The resting title-bar buttons act on an accessibility press. The graph's error card says jj's reason once, in words. jj's diagrams no longer wrap: in the card and in the notifications list they scroll sideways and open on the marker. The list's footer stays on one line with a short count ("4m ago · 3×"). A leaving or replaced toast keeps its last buttons, text and width.

**Files changed.**
- `app/macos/Runner/MainWindowChrome.swift`: resting opacity 0.001 instead of 0, doc comment corrected; `app/macos/RunnerTests/RunnerTests.swift`: the press tests.
- `app/lib/src/jj_message.dart` (new): cuts jj's text into drawn lines and words, and gives the spoken sentence.
- `app/lib/src/jj_diagram.dart` (new): one diagram that scrolls sideways and opens on its marker.
- `app/lib/src/features/graph/graph_error_card.dart`, `app/lib/src/features/notifications/notifications_rail_item.dart`: use both; the list's footer.
- `app/lib/src/features/shell/shell_toasts.dart`: keeps the toast built last.
- `app/lib/l10n/`: `notificationsTimesShort`, `jjDiagram`.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart`: sideways-only areas; keys a nested area leaves go to the area around it.
- Tests beside each of them, three shared test helpers or files (`app_fonts.dart`, `jj_marker.dart`, `jj_message_test.dart`), the catalogue's graph and notifications folders, and the design system's error card, `Notifications`, bundle, manifest and readme.

**How two criteria were read.**
- Criterion 3: only the lines whose columns must line up scroll. The ` --> 1:6` line and the `= expected …` line wrap like the other words, so jj's reason stays in view when a diagram opens far to the right.
- Criterion 2: a broken template's source in the box is silent too, because the box has no text of its own. A quoted `` `|` `` that jj expected is spoken.

**Review, first pass.** 39 findings from four lenses. Patched entries: 3 medium (a name for the diagram's Tab stop; a test that a leaving toast's button does nothing; a test of the fold at the drawn width) and 5 low (the fixture's text, the design system's sentence, `shownLast`, the stricter marker check, the room beside a wide marker). Deferred: 3, in the frontmatter. The triage log above gives every rejected finding with its reason.

**Follow-up review pass (2026-12-07).** 27 findings from the same four lenses, and the check of the "Witnesses" entries that the dispatch asked for. No fault in the app's code; only tests and one sentence of the design system changed.
- Patched: 2 medium (no test held the form in which the graph gets an alias error; a test named "on the first frame" could not fail on it) and 3 low (a test that passed without the diagram's key; five changes without a witness entry of their own; the design system's sentence about the Tab stop).
- Deferred: nothing new; the three entries of the first pass stand.
- Rejected: 21 findings, most of them carried from the first pass. New ones: the node "Diagram" has no content (criterion 2 keeps the box silent); a focus ring lies on the neighbouring button (it does not reach its label); `JjMessage` is cut twice per build (no effect); the 8-bit limit of the opacity (named in the comment); the test font (the mono family is tested in the list). The triage log gives each reason.

**Follow-up review recommended: false.** This pass patched no high entry.

**Verification.** See "Checks run" and "Witnesses". Every targeted check passed. The full gate and the coverage were not run, by the gate rule.

**Residual risks.**
- The story asks for a look at the resting buttons in the running app, in Night and Paper. That was not possible here, because the run may not record the screen. Bitmaps of the title bar at 0.001 and at 0 were equal in both appearances.
- VoiceOver itself was not run. In the list, an unfolded message with a diagram is a group with a label and, when the diagram scrolls, a named area inside, where it was one text; how VoiceOver reads the group was not heard.
- With CJK characters or emoji before the faulty part, the marker stands too far left, as in a terminal.
- The design-system changes are not published.
