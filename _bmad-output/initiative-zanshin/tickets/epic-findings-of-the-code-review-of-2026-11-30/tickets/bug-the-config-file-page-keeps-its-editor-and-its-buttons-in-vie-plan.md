---
title: 'The Config file page keeps its editor and its buttons in view when jj refuses a Save in a low window'
type: bugfix # feature | bugfix | refactor | chore
ticket: '125' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-17'
status: built # draft | ready-for-dev | in-progress | in-review | built | done | blocked | dropped
baseline_revision: 'b57ac38fa9600141b037b62dde34cac9d547f1d7' # the commit the work starts from, set before any code change
route: full # oneshot | full — set by step-02
route_source: auto # pinned | auto — set with route by step-02
risk: low # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: thorough # none | quick | thorough — set by step-04
review_source: pinned # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred: [] # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
---

<intent-contract>

## Intent

**Traces:** R20

**Problem:** On Settings › Config file only the editor gives way when the window is low. Once jj refuses a Save, jj's message takes all of the editor's room (0 px at 620 × 500), and at 620 × 420 Save and Revert lie over the window's footer. The user reads what is wrong but cannot see the text to correct it.

**Approach:** The editor keeps six lines. The heading, the editor and jj's message scroll together once they do not fit; Revert and Save stay below them. A refused Save scrolls to jj's message, Show scrolls to the marked spot, typing keeps the caret in view, and at the end of the editor's text the scroll goes on to the page.

## Boundaries & Constraints

**Always:**

- Must not change: the window's first size 620 × 740 and its least size 620 × 420.
- Must not change: the texts, the keys (⌘S, ↩, ⌘[, Tab), when Revert and Save are off, and how long jj's message stays.
- Must not change: the page at 620 × 740 without a refusal, and the page when the file cannot be read.
- Must not change: the other Settings pages.
- After a refused Save jj's message has priority over the marked spot; Show leads to the spot (Ralph, 2026-12-17).
- The changed-on-disk notice stands in the editor's frame above the text and does not count as one of the six lines.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No change to `design/` (the click dummy), and no publishing to claude.ai: design changes go to the files under `_bmad-output/implementation-artifacts/design_system/` only.
- No new public widget, no new option on `ZsScrollArea` and no change to `SettingsPage`: one page needs this.
- Edit files with Edit/Write only; no `sed`, `perl`, `python`, heredocs or inline scripts through Bash. No `git commit`, no background commands.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, BUG-04 | Low window | 620 × 420 and 620 × 500; no refusal, a refusal of 2 lines, one of 30 lines, the changed-on-disk notice; code size 11 and 20 | the editor is at least six lines high, no overflow | No error expected |
| BUG-02, BUG-03 | Page at its start and at its end | the same sizes and states | every part can be scrolled into view; Revert and Save lie above the footer and a click works at both ends | No error expected |
| BUG-05 | Page fits | 620 × 740, no refusal | every part has the place and size of the code before this change | No error expected |
| BUG-05 | Page fits | 740, then 900 high | the editor is higher by 160 | No error expected |
| BUG-06 | Refused Save by click (the click takes the focus from the editor) and by ⌘S | spot on line 1 and on the last line of a long file; message shorter and higher than the page's room; page at its start and at its end | the message shows from its heading; what does not fit stays below | "Not saved" without a spot, and a failure that is no parse error: the same |
| BUG-07 | Show | page at its end, spot on line 1 and on the last line | the marked spot is in view in the editor and in the page | No error expected |
| BUG-08 | Typing | page at its end, caret out of view | the caret is in view | No error expected |
| BUG-09 | Scroll over the editor at the end of its text, and at its start | wheel; trackpad in a new gesture, in the gesture that reaches the end, and after a flick | the page moves on, and back | No error expected |
| BUG-09 | The page cannot move further or fits | trackpad past the end of the text | the editor bounces as before, the page stays | No error expected |
| — | Tab order with the page at its start | 620 × 420, refusal | editor → Show → Revert → Save; Show comes into view; ⌘[ works with the focus on Revert | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/settings/settings_config_file_page.dart` -- `SettingsConfigFilePage.build` puts `Expanded(_Well)`, `_SaveError`, `_Footer` into `SettingsPage(children:, spacing: 14)`; `_ConfigFilePageController` (scroll controllers `vertical`, `horizontal`; `save()`, `show()`); `_Well` (bar 30, notice, `Expanded(_Editor)`); `_EditorLayout` holds the inner `ZsScrollArea` over `SingleChildScrollView(page.vertical)`; text padding 8 above and below; `forceStrutHeight`, so each line is `strut` high.
- `app/lib/src/features/settings/settings_window.dart` -- `_SettingsBody` (:326-371) gives the Config file page `Padding(24, 12, 24, 18)` and the others a `ZsScrollArea`; doc comments :32-35, :324, :359 describe it.
- `app/lib/src/features/settings/settings_page.dart` -- `SettingsPage`: ⌘[, a `FocusTraversalGroup` and a `Column`. Read only.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- the scroll area; nesting works already (keys, wheel below a bar). Read only.
- `app/test/features/settings/settings_config_file_page_test.dart` -- the page's tests; `SettingsRig` pumps at 620 × 1800, so set `tester.view.physicalSize` after `openConfig()`. The test "a refused Save and Show bring a marked spot out of view onto the screen" must stay green.
- `app/test/features/settings/settings_window_test.dart` -- `group("the window's size")` :1405-1634: `scrollToEnd` and "gives its editor all the height: 480 more" assume one `ZsScrollArea` and a page that always fits.
- `app/test/helpers/app_fonts.dart` -- the app's fonts, for pictures.
- `design_system/components/settings/` (`ConfigFilePage.jsx`, `.prompt.md`, `.d.ts`, `settings.css` :93-124, `remotes-config.card.html`), `ui_kits/desktop/kit.css` :258-259, `_ds_bundle.js`, `_ds_manifest.json` (card subtitle and viewport), `readme.md` (Sync section, newest entry last, :171; Settings window :340).
- `.claude/skills/design-artifacts/` -- `SKILL.md` section E (how to rewrite a bundle block, its hash, both checks, headless run), `render_check.js` step `settings` (:420).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/settings/settings_config_file_page_test.dart` -- first measure the rects of ‹, title, intro, well, editor, Revert and Save at 620 × 740 on the unchanged code and pin them (BUG-05). Then write the tests of the matrix and run them red -- macOS variant (`TargetPlatformVariant.only`) wherever focus, trackpad or bounce matter: on macOS a mouse click outside the editor takes its focus, on the default test platform it does not.
- [x] `app/lib/src/features/settings/settings_config_file_page.dart` -- layout, six lines, scroll to the message, hand-over to the page (Design Notes); update the class comment -- the fix.
- [x] `app/lib/src/features/settings/settings_window.dart` -- the Config file page gets the body without padding and sets its own, so its scroll bar stands at the window's edge as on the other pages; correct the comments.
- [x] `app/test/features/settings/settings_window_test.dart` -- adapt `scrollToEnd` (the editor, then the page) and the "480 more" test (740 → 900: 160 more).
- [x] `design_system/` files of the Code Map -- the page as the app has it: own padding, scroller with heading, well and message, buttons below; the editor's least height six lines of the code style; a refusal scrolls to the message, Show to the spot; prompt text, card, readme entry, bundle block and hash -- BUG-10.
- [x] `.claude/skills/design-artifacts/render_check.js`, `SKILL.md` -- checks in the `settings` step for the kit's page at 620 × 420 with a refusal (six lines, buttons above the footer, message in view after Save, spot in view after Show); the new number of checks -- BUG-10.

**Acceptance Criteria:**
- BUG-01: The editor shall be at least six lines high in the chosen code size, with or without a refusal.
- BUG-02: WHILE the page does not fit, its heading, the editor and jj's message shall scroll together.
- BUG-03: Revert and Save shall stay in view above the window's footer, at every scroll position.
- BUG-04: At every size the window allows, the page shall fit its room without an overflow, whatever the length of jj's message.
- BUG-05: WHILE the page fits, the editor shall fill the free height, as it does today.
- BUG-06: WHEN jj refuses a Save, the page shall scroll until jj's message shows from its first line.
- BUG-07: WHEN the user clicks Show, the page and the editor shall scroll until the marked spot is in view.
- BUG-08: WHEN the user types in the editor, the caret shall be in view.
- BUG-09: WHEN the editor cannot scroll further, scrolling over it shall move the page, with the trackpad and with the mouse wheel.
- BUG-10: The design system's files shall show and describe the page as the app has it.
- BUG-11: WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- BUG-12: IF a reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Implementation Notes

- **App.** The layout is the private `_PageLayout` in `settings_config_file_page.dart`. The controller has the page's `scroll`, the message's `errorKey`, `_showError()` and `editorOverscrolled()`. `_EditorPhysics` is the private `ScrollPhysics` of the hand-over. `_Editor` asks for six lines (`_leastLines`).
- **A flick.** `_EditorPhysics.createBallisticSimulation` opens the text's ends while the page can take the flick over. Otherwise the bounce at the end of the text slows the flick down before the page gets its speed: the page rolled 52.6 px where a flick beside the well rolls it 223.4 px.
- **Design system.** `ConfigFilePage` in the kit scrolls and pads itself as in the app (`.zs-cfg-scroll`). Its Show only set the caret; now it scrolls to the spot, in the editor and in the page. One key handler on the page's root has ⌘S and ⌘[ for the buttons too, because they left `SettingsPage` (review). The error keeps the text jj refused, so the next edit takes the marks and Show away, as in the app (review). The card *Settings — Remotes and config file* got a fourth window, 620 × 420. `Window.prompt.md` has one changed sentence, which the Code Map does not list. Nothing was published.
- **Bundle.** The `ConfigFilePage` block in `_ds_bundle.js` and its hash were written by hand, without `DS_FIX`.

## Plan Change Log

- 2026-12-17, layout: jj's message stands beside `SettingsPage`, in a column with it inside the scroll view, and not among its `children`; a private render object (`_HeadingHeight`) goes around `SettingsPage`. The Design Notes' layout was too low in a wide, low window: the intro is 500 wide at the most, but its `ConstrainedBox` passes on the width it is asked with, so at 900 × 420 the page's height missed the intro's last line. The editor got 105 px instead of 124, and 195 instead of 214 at code size 20. `SettingsPage` itself is unchanged, as the plan demands. The message got a `FocusTraversalGroup` together with `SettingsPage`, so that Show comes before Revert.

## Review Triage Log

### 2026-12-17 — Review pass
- verdicts: 37 findings — high 0, medium 1, low 27, false 9, maybe-false 0
- findings (blind hunter 18, edge case hunter 4, verification gap 2, intent alignment 13):
  - `[low]` `[reject]` A flick can roll the editor past the end of its text — real: `createBallisticSimulation` opens the ends once, and a page that loses its room during the roll lets the text run on until the friction ends. It needs ⌘S refused without a spot, or a resize, within the roll of a flick; it springs back by itself, and the fix needs state about the running roll.
  - `[low]` `[reject]` The keyboard cannot scroll the page through a long message without a spot — real, for a message higher than the page's room and without Show. Such messages are rare, the ticket leaves the keys as they are, and a fix adds a key route.
  - `[low]` `[patch]` No hand-over test uses a short file — new test "over a short file, which the editor need not scroll, wheel, trackpad and flick move the page".
  - `[low]` `[reject]` Large code sizes are barely covered — the scroll to the message, Show and the hand-over do not read the code size; the six lines are tested at 11 and 20. Six lines higher than the page's room scroll like the rest.
  - `[low]` `[reject]` The vertical-axis guard in `editorOverscrolled` has no test — on the Mac the sideways scroll bounces and reports no overscroll, so no test there can fail without the guard. It is one condition and does no harm.
  - `[low]` `[patch]` `_HeadingHeight` copies 500 + 2 × 4 and measures too much — the six-lines tests now want the exact height, so a changed intro width shows in both directions. The rest is rejected: in the app's font the changed-on-disk notice has one line either way (measured: 124 px at 900 × 420), and only a long read error in a wide, low window would scroll although it fits.
  - `[low]` `[reject]` The page's padding lives in two files — true; the page lays its own buttons out below its scroll view, so it needs its own insets, and the test at 620 × 740 pins them.
  - `[low]` `[patch]` The gutter keeps a literal 8 beside `_verticalPadding` — it uses the constant.
  - `[low]` `[patch]` The stylesheet line references are off — corrected in `settings_config_file_page.dart` and `settings_page.dart`; the class comment names the selectors.
  - `[low]` `[patch]` Rewritten comments keep their story numbers — removed from the two comments this change rewrote.
  - `[low]` `[patch]` Design system: a second refusal with the same error object does nothing — `save()` sets a new object with the refused text.
  - `[low]` `[patch]` Design system: Show leads to the wrong place after an edit — the error keeps the refused text; marks and Show are there only while the draft is that text, and the heading keeps its line. Two new checks, seen failing.
  - `[low]` `[patch]` Design system: the footer has ⌘[ but not ⌘S, and no check — one handler on the page's root has both; one new check for each key.
  - `[false]` `[reject]` The reviewed diff leaves out `_ds_manifest.json` — left out of the reviewers' file on purpose, because it is one line of 127 000 characters. I read its change as a word diff: the card's viewport and subtitle. It is in the commit.
  - `[low]` `[reject]` The trackpad hand-over has not been tried on real hardware — true and not possible in an unattended run; it is a step of the app check below.
  - `[low]` `[reject]` Nothing shows that the page goes on below in a low window — as on every other Settings page; not asked for.
  - `[low]` `[reject]` The free-height test exists twice, and the refusal is not tested at `settingsWindowSpec`'s least size — `app_window_coordinator_test.dart` pins that size at 620 × 420, the size of the new tests; the second free-height test is an older one, adapted.
  - `[low]` `[patch]` Leftovers in the design system's comments and types — the long comment line is broken, `.d.ts` names the buttons. `min-height:0` on `.zs-cfg-ed` stays: without it the gutter's numbers would be the editor's least height.
  - `[low]` `[reject]` (edge cases) The page reaches its end while an editor flick still rolls — the first finding again.
  - `[low]` `[reject]` The changed-on-disk notice can appear above the visible part — real: the notice stands in the well, which scrolls (BUG-02). It needs a low window scrolled down and a change on disk in that moment; a scroll to the notice would pull the text away from someone who types. Named as a residual risk.
  - `[low]` `[reject]` "✓ Saved" can be out of view after a Save at code size 20 and more — real in the lowest windows only; Revert and Save go grey as well, which stays in view.
  - `[low]` `[patch]` `onSave` returns the same error object — as above.
  - `[medium]` `[patch]` (verification gap) Nothing checks that the editor gives the message its room where the page fits — new test "at 620 × 740 a refusal of 2 lines fits: the editor gives it the room, and the page stays".
  - `[low]` `[patch]` Design system: no render check presses ⌘[ on Revert and Save — new check "⌘[ on Save asks before the edits go".
  - `[false]` `[reject]` (intent alignment) Six lines laid out, not six lines in view as the page opens — BUG-02 and the decision of 2026-12-17 settle it: the page scrolls, it opens at its top as every Settings page does, and heading and six lines do not fit at 420. With the app's font about four lines are in view there at once.
  - `[false]` `[reject]` The text is not beside a long message after a refusal — the decision on BUG-06 says so: the message first, Show leads to the text.
  - `[low]` `[patch]` No test goes the ticket's whole way: read, Show, correct, save — new test "in the least window a refused text is read, found with Show, corrected and saved".
  - `[low]` `[patch]` BUG-09 without a short file — the new short-file test.
  - `[low]` `[patch]` Typing is tested after ⌘S, not after Show — the whole-way test types after Show, with the caret out of view.
  - `[low]` `[patch]` BUG-04: no long line and no refusal at 740 — the six-lines tests have a message whose one line wraps; the 740 test is new. Zoom scales the window's least size with it, so it adds no case.
  - `[false]` `[reject]` Buttons are clicked only at both scroll ends — they stand outside the scroll view, so no position between can differ.
  - `[false]` `[reject]` Some tests run on the test default platform — layout does not read the platform; the tests of focus, trackpad and bounce run as on the Mac.
  - `[false]` `[reject]` The project's file is not tested in a low window — it is the same widget with another sentence in the intro.
  - `[low]` `[reject]` Render checks do not cover typing and the scroll at the end of the text — in the kit the browser does both by itself.
  - `[false]` `[reject]` `settings_window_test.dart` no longer wants 480 px more from 420 to 900 — BUG-05 is about a page that fits, and at 420 it does not.
  - `[false]` `[reject]` The diff shows no proof for BUG-11 and BUG-12 — it is below, under "Witnesses" and "Passed on the old code".
  - `[false]` `[reject]` The diff file lacks the manifest — as above.
- The patches were made in the main session: `SendMessage` only queues a message, so the implementer could not go on in the same turn, which this run demands.

## Design Notes

- **Layout.** `Column[Expanded(ZsScrollArea(CustomScrollView[SliverPadding(24, 12, 24, 0, SliverFillRemaining(hasScrollBody: false, SettingsPage(...)))])), Padding(24, 14, 24, 18, _Footer)]`. `SliverFillRemaining` gives its child the larger of the free height and its intrinsic height, so `Expanded(_Well)` still fills. The editor's `LayoutBuilder` has no intrinsic height: wrap it as `Expanded(SizedBox(height: least, child: _Editor))` in `_Well`; a tight `SizedBox` answers for its child and still follows `Expanded`. `least` = 6 lines as the strut lays them out (text scale included) + 16.
- **Tab and ⌘[.** The buttons leave `SettingsPage`. Put page and buttons into one `FocusTraversalGroup`, with `SettingsPage`'s own inside, or Show, which can lie lower than Revert, would come after Save. Add ⌘[ to the page's `CallbackShortcuts`, so it also works with the focus on a button.
- **Scroll to the message.** On a click on Save the editor lost the focus; `show()` gives it back, and `EditableText` then scrolls to the caret after the next frame (animated, 100 ms). So scroll to the message after `WidgetsBinding.instance.endOfFrame`, with `jumpTo`, which also ends that animation: the top of the message at the top of the page's room, or the page's end if that comes first. Do not await it inside `save()`'s `try`: `_saving` must fall as before. `show()` runs first, so the spot shows too where there is room. A `GlobalKey` in the controller is this repo's pattern (`graph_inspector.dart`).
- **Show and typing** need nothing of their own: `bringIntoView` and the caret reveal go up through every scroll view around.
- **Hand-over.** The wheel already goes on to the page. For the trackpad: private `ScrollPhysics` on the editor's vertical scroll view that stop at its ends, as `ClampingScrollPhysics.applyBoundaryConditions` does, only while the page can move in that direction, and else keep the platform's bounce; a `NotificationListener<OverscrollNotification>` (vertical axis only) passes the rest to the page with `ScrollPosition.pointerScroll`, and a flick's velocity with `goBallistic`.

## Verification

**Commands:**
- `cargo make test-app test/features/settings` -- expected: all pass
- `cargo make test-app test/architecture` and `cargo make test-app test/l10n` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app` -- expected: 0 changed
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` -- expected: pass
- the bundle check and the render checks in headless Chromium (`SKILL.md` section E) -- expected: `differing 0, stale hashes 0`; `0 failed`

**Manual checks (if no CLI):**
- Pictures from a temporary widget test with the app's fonts (removed again): 620 × 420 without a refusal, after a refused Save, after Show; 620 × 740 -- expected: text readable, Revert and Save above the footer, nothing cut inside a row

### Notes of the run (2026-12-17)

**Checks on the final files** (after the review's patches)

| Check | Outcome |
|---|---|
| `cargo make test-app test/features/settings` | 241 passed |
| `cargo make test-app test/app` (uses the Settings window) | 211 passed |
| `cargo make test-app test/features/graph/graph_error_real_worker_test.dart` (uses the Config file page) | 18 passed |
| `cargo make test-app test/architecture` | 4 passed |
| `cargo make test-app test/l10n` | 7 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings; earlier runs had 5 and 1, all in the lines of this change, all fixed |
| `dart format --output=none --set-exit-if-changed app` | 0 changed |
| `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` | 2 passed |
| `bundle_check.js` without its `DS_FIX` part, in the Browser pane | `blocks 78, differing 0, stale hashes 0` |
| `render_check.html` in headless Chromium | `374 passed, 0 failed` (358 before, 16 new) |
| Pictures with the app's fonts, from temporary tests (removed), and the card in headless Chromium | looked at 620 × 420 without a refusal, after a refused Save, after Show and back at the start, 620 × 740 with a refusal and the notice, and the card's four windows: text readable, Revert and Save above the footer. The scrolled page cuts lines only at its edges, as every scroll view does |

Not run: the full gate and coverage (gate rule), and the app itself with a real trackpad.

**Witnesses**

All in `settings_config_file_page_test.dart`, group "the Config file page and the height of its window". "Old code" is the app before this change. Many of these tests fail there with a `RenderFlex` overflow first; the line given is the test's own.

| Test | Failure seen |
|---|---|
| at 620 × 420 the editor has six lines of code size 11 / 20, whatever stands beside it (the review made "at least" into "exactly" afterwards) | old code: `Expected: ≥ 124.0, Actual: 32.0` / `≥ 214.0, 32.0` |
| at 620 × 500 … 11 / 20 … | old code: `≥ 124.0, 112.0` / `≥ 214.0, 112.0` |
| at 900 × 420 … 11 / 20 … | old code: `≥ 124.0, 48.0` / `≥ 214.0, 48.0`; without `_HeadingHeight`: `≥ 124.0, 105.0` / `≥ 214.0, 195.0` |
| at 620 × 420 with a refusal of 2 lines every part scrolls into view, above Revert and Save, which stay and work | old code: overflow by 80 px, `Expected: < 373.0, Actual: 423.0` |
| at 620 × 420 with a refusal of 30 lines … | old code: overflow by 584 px, `< 373.0, 927.0` |
| at 620 × 500 with a refusal of 30 lines … | old code: overflow by 504 px, `< 453.0, 927.0` |
| a click on Save / ⌘S, refused with a spot on line 1 / a spot on the last line / no spot / another failure, shows jj's message from its heading (8 tests) | old code: overflow, `< 106.0, 251.0`; with the new layout but without `_showError`: `≤ 313.0, 441.0` (with a spot), `≤ 313.0, 388.0` (without) |
| Show brings the marked spot into view, from the page's end and from a long message | old code: overflow by 80 px, `Expected: true, Actual: false` |
| typing brings the caret back into view | old code: overflow by 584 px, `Expected: true, Actual: false` |
| at the end of the editor's text the wheel moves the page on, and at its start back | old code: overflow by 80 px, `< 50.0, 110.0`; it passes with the new layout alone, the wheel goes on by itself |
| … the trackpad in a new gesture / the trackpad in the gesture that reaches it / a flick that rolls past it / a flick there … (4 tests) | old code: `< 50.0, 110.0`; with the new layout but without the hand-over: the same |
| a flick at the end of the text rolls the page as far as a flick beside the well | old code: overflow by 584 px; without `createBallisticSimulation`: `Expected: 223.4 ± 22.3, Actual: 52.6` |
| Tab goes editor → Show → Revert → Save with the page at its start; ⌘[ works on Revert | old code: the page has nothing to scroll (overflow by 584 px); without the inner `FocusTraversalGroup`: `Expected: ['settings-config-show'], Actual: ['settings-config-revert']`; without ⌘[ on the page: `Found 0 widgets with text "Discard your edits to config.toml?"` |
| in the least window a refused text is read, found with Show, corrected and saved (review) | old code: overflow by 80 px, `Expected: true, Actual: false` |
| over a short file, which the editor need not scroll, wheel, trackpad and flick move the page (review) | old code: overflow by 80 px, `< 50.0, 110.0`; a short file needs only the new layout, not the hand-over |
| at 620 × 740 a refusal of 2 lines fits: the editor gives it the room, and the page stays (review) | passes on the old code; with jj's message in a sliver of its own below the filled column: `Expected: 110, Actual: -32.0` |

Design system, seen failing on the component before the review's patch, for both spots: "an edit takes the mark and Show, the message stays" (`got [[1,1,1],"Not saved: line 59, column 6"], want [[0,0,0],"Not saved: line 61, column 5"]`) and "⌘S on Save has jj refuse again". "⌘[ on Save asks before the edits go" passed there.

The render checks of the kit's page were seen failing too, with the scroll to the message and the page's part of Show taken out and the editor at five lines: 5 failed ("jj's message shows whole" and "the editor keeps six lines" for both spots, "Show leads to it" for the last line). The checks that Revert and Save stay in view were not seen failing.

**Passed on the old code (BUG-12)**

The tests of `test/features/settings` ran once more on the old code of the two app files: 212 passed, 26 failed. After the review's patches `settings_config_file_page_test.dart` ran there again: 46 passed, 28 failed, the two more being the review's. The 28 are the tests of the table above, except the one that says so. These new or changed tests passed there. They guard what must not change, or describe a case that was right before:

- at 620 × 740 without a refusal every part has its place; 160 more height go to the editor (the places were measured there)
- at 620 × 740 a refusal of 2 lines fits: the editor gives it the room, and the page stays
- at 620 × 420 and at 620 × 500 with no refusal every part scrolls into view … (everything lay in view; the editor had 32 and 112 px)
- at 620 × 500 with a refusal of 2 lines every part scrolls into view … (the editor was 0 px high, so no part of it was out of view; the six-lines test catches this case)
- where the page cannot move further / fits, the trackpad past the end of the text bounces the editor
- a failed read shows its text and no editor (now with the places at 620 × 740)
- the adapted tests of `settings_window_test.dart`: `scrollToEnd` scrolls the editor, then the page, and the test of the free height goes from 740 to 900 (160 more), because at 420 the page no longer fits

## Auto Run Result

Status: built

In a low Settings window the Config file page keeps six lines of its editor. The heading, the editor and jj's message scroll together, and Revert and Save stay above the window's footer. A refused Save scrolls to jj's message, Show to the marked spot, typing to the caret. At the end of the editor's text the scroll goes on to the page, with the trackpad, a flick and the wheel. Where everything fits, the page looks as before.

**Files changed:**
- `app/lib/src/features/settings/settings_config_file_page.dart` -- the page's layout, the six lines, the scroll to the message, the hand-over of the editor's scroll to the page
- `app/lib/src/features/settings/settings_window.dart` -- the page brings its own scroll area and padding; comments
- `app/lib/src/features/settings/settings_page.dart` -- one line number in a comment
- `app/test/features/settings/settings_config_file_page_test.dart` -- 35 new tests; the failed read's places at 620 × 740
- `app/test/features/settings/settings_window_test.dart` -- `scrollToEnd` and the test of the free height, for a page that scrolls
- `_bmad-output/implementation-artifacts/design_system/` -- `ConfigFilePage` (`.jsx`, `.d.ts`, `.prompt.md`), `settings.css`, `kit.css`, `Window.prompt.md`, the card with a fourth window, the readme, the bundle and the manifest
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md` -- 16 new checks of the kit's page; the new number, 374

**Review:** 37 findings from four reviewers.
- Patched: 16 findings (10 entries, one medium, nine low) -- five test gaps (a refusal at 620 × 740, a short file, the ticket's whole way, the exact six lines, a long line), the gutter's padding, comment references, and the design system's component: marks and Show after an edit, ⌘S and ⌘[ on its buttons, comments and types.
- Deferred: none.
- Rejected: 21; the triage log gives each reason. Nine are false, twelve are low.

**Follow-up review:** not recommended. Patched entries: high 0, medium 1, low 9.

**Verification:** 241 Settings tests, the neighbouring app tests (240 in all), the analyze step, the format check, the bundle test, the bundle check and the 374 render checks pass on the final files; see "Checks on the final files". The full gate and coverage did not run (gate rule).

**Residual risks:**
- The app itself did not run. The trackpad's hand-over is proven only with simulated gestures. App check for Ralph: make the Settings window as low as it goes, open Config file, and scroll over the editor past the end of its text, once slowly and once with a flick; lay two fingers down while the page rolls.
- In a low window that is scrolled down, the notice that the file changed on disk can appear above the visible part. Save then still writes the draft, as it did before.
- A flick that still rolls when the page loses its room, for example because ⌘S is refused in that moment, can show empty space below the text for a moment.
- The change to `design_system/` is in the repo only; publishing it is Ralph's.
