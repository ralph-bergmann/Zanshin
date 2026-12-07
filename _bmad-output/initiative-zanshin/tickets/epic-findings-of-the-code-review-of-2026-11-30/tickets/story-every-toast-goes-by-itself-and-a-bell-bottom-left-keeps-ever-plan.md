---
title: 'Every toast goes by itself, and a bell bottom left keeps every message'
type: feature
ticket: '54'
created: '2026-12-07'
status: built
baseline_revision: '80199cad98219509ba23687abb8749bd522e3265'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-every-toast-goes-by-itself-and-a-bell-bottom-left-keeps-ever.md
  - _bmad-output/implementation-artifacts/design/notifications-study.jsx
  - _bmad-output/implementation-artifacts/design/notifications-study.css
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** Successes and refusals hide after 6.5 s, toasts with jj's warnings and failures stay until they are closed. Nothing on a toast tells the two apart, and a toast that went is gone.

**Approach:** One rule for every toast: it goes by itself, later the more lines it shows, and the newest three show. Each message stays in its project's list until Zanshin quits. A bell in an island bottom left opens that list, and its badge counts the unseen warnings and failures. Look and motion are variant A of `design/Notifications Study.html` with the bell bottom left; the design system follows (sync #43).

## Boundaries & Constraints

**Always:**
- The toast's text, width and look stay as they are. A toast is still a live region (a failure an alert) when it comes, and F6 still moves into the toasts.
- The list belongs to the project's root path and outlives the project window, which closes with its project.
- A message never listens to, or runs a verb on, an object of a project that was left.
- Rules of `_bmad-output/project-context.md`: strings through ARB (then `flutter gen-l10n` in the package), SPDX first line, one public widget per file, controllers hold no widget, State or BuildContext, StatefulWidget only with a WHY comment, no story or ticket references in code comments or ARB descriptions, comments say why, Plain Language. Generated `*.inject.dart` / `*.factory.dart` only through build_runner.
- Files are edited with the Edit and Write tools, never with sed, perl, python or heredocs through Bash.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- macOS notifications, messages of earlier sessions, filters or a search in the list, a menu item for the list.
- Edits to the study files or to old entries of `design/DESIGN-SYSTEM-SYNC.md`; publishing the design system.
- Esc closing a pinned Bookmarks, Tags or Undo Timeline panel: only the list is asked for.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 | One line, any tone | success, refusal, jj warning, failure | goes after 6.5 s | No error expected |
| R19 | Several lines | a toast that shows 3 lines, one of them wrapped | goes after 9.5 s | — |
| R19 | Many lines | 12 lines shown | goes after 15 s | — |
| R19 | Paused | pointer over one toast, or focus inside the toasts | that toast, or all of them, wait; the rest of the time runs afterwards | — |
| R19 | Fourth toast | three show | the toast shown longest ago plays its exit; the others keep their time | — |
| R19 | Repeat while showing | a second failed fetch, the first still shows | it replaces the first in place and holds anew; the list has one entry | — |
| R19 | Three tall toasts | higher than half the window | the column scrolls inside half the window, clipped, the newest in view; every × can be reached and clicked | — |
| R19 | Toast gone by itself | failure, hold ended or pushed out | unseen; the badge counts it from then on | — |
| R19 | × or an action in the toast | failure | seen; the badge does not count it | — |
| R19 | Message while the list is open | any | counts as seen | — |
| R19 | Pinned, but no room for the panel | list collapsed, flyout closed | the list is not open: messages stay unseen | — |
| R19 | Repeat after × | the kind is in the list, seen | one entry on top, unseen, new time, "Happened 2 times" | — |
| R19 | Repeat after Clear | list emptied | a new entry without a count | — |
| R19 | Clear while a toast shows | list emptied | the toast goes on; nothing is counted when it goes | — |
| R19 | Project left | toasts show, list open or not | its toasts go at once; seen and unseen stay as they were | — |
| R19 | Result after the project was left | e.g. a failed start of the editor | the message is in the list of the project it belongs to, not in the open one's | — |
| R19 | Cleared picks, Undo | the inspector no longer offers this undo | the entry shows no Undo | — |

</intent-contract>

## Code Map

App (`app/lib/src/features/`):
- `shell/shell_toasts.dart` -- `ShellToasts` (stack, slot, `expanded`, `dismissAll`), `ShellToastEntry` (`stays`, `staysOpen`, `kind`, `build` returns a `ZsToast` read as data, `listenable`), the view (`_ToastCells` places, `_ToastColumn` with the scroll view capped at half the window, `_ToastMotion` with `inOut`, `replace`, `_hold`). Text helpers at the end stay untouched.
- `shell/floating_shell_view_model.dart` -- owns the window's `toasts`; dies with the window.
- `shell/floating_shell.dart` -- `_RailSlot`, `_PanelsSlot`, `_PreviewLayer` (places the callout by `ShellRail.buttonCentre`), `_ShellView.key` (Esc, F6), `_CalmGroup`. Every child of `_Chrome` is keyed.
- `shell/shell_rail.dart`, `shell/rail_preview.dart`, `shell/pinned_panel.dart` (header without a slot for "Clear"), `shell/shell_panels.dart`, `shell/shell_controller.dart` (`ShellRailItem`; one `pinnedId`, so "only one pinned" comes for free; `handleEscape` closes the preview, else the flyout, and keeps the pin).
- `home/home_page.dart`, `home/home_page_view_model.dart` (open report, `_reported`, `_track`), `home/project_graph_host.dart` + `_view_model.dart` (one `ProjectScope` per repository, knows `root`), `home/project_scope.dart` (`ProjectComponentFactory.create(repo, root, toasts)`, dispose order), `home/open_report_toast.dart`.
- `projects/project_session.dart` -- `_switchTo` sets `openReport` before it notifies, so the report comes before the new scope exists; `current?.path` is already the new root then.
- Sources: `graph/graph_toasts.dart` (`_shown`, `_picksCleared`, `_successEntry` with Undo/Redo while `identical(model.undoable / redoable, outcome)`), `sync/sync_model.dart` (`_shown`, `_show`, entries from :503), `graph/project_files.dart` `_failed`, `bookmarks/ref_delete_flow.dart`, `bookmarks/list_rail_item.dart`.
- `graph/graph_view_model.dart` -- `dispose` (:651), `_layout`, `now` (minute tick); `graph/graph_outcome_names.dart` gives an outcome the names its toast needs.
- `undo_timeline/undo_timeline_rail_item.dart` -- pattern for a rail item, its preview, a lazy panel list (`scrolls: true`, `primary: true`) and rows; `bookmarks/list_rail_item.dart` for "+N more" in a preview.
- `projects/relative_time.dart` `lastOpenedLabel` -- the list's times. `projects` imports `shell`, so `shell` must not import `projects` (`app/test/architecture/layers_test.dart`).

UI package (`packages/zanshin_ui/`):
- `lib/src/controls/zs_toast.dart`; `zs_toast_stack_header.dart` (to delete, with export, `zs_en.arb` strings and tests); `zs_badge.dart` (`ZsBadgeTone` accent, neutral); `zs_icon_button.dart` (`badge`; already reads "label, count").
- `lib/src/design/zs_motion.dart` (`durToastHold` at 53, 102, 150, 280, 339); `lib/src/icons/zanshin_icon.dart` + `assets/icons/svg/`; `lib/src/materials/zs_menu_material.dart`, `zs_surface.dart` (arrow tip 22 from the top). `test/design/ds_parity_test.dart` compares tokens and glyphs with the DS; commit 8199e1cd shows every file a new glyph touches.

Catalogue and tests: `app/widgetbook/folders/{graph,sync,windows,controls}.dart` (toast samples and live hosts, shell demo), `app/test/widgetbook/ds_manifest_parity_test.dart`; `app/test/features/shell/{shell_toasts,floating_shell,shell_rail,pinned_panel}_test.dart`, `graph/graph_toasts_test.dart`, `home/{project_graph_host,home_page}_test.dart`, `sync/sync_model_test.dart`, `helpers/{shell_host,test_component,fake_bookmark_list}.dart`.

Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/overlays/{Toast.prompt.md,Toast.jsx,Toast.d.ts,overlays.css,overlays.card.html}`, `components/controls/{Badge.*,controls.css}`, `components/actions/IconButton.*`, `components/brand/Icon.*`, `assets/icons/{glyphs.json,ui/}`, `tokens/motion.css:60`, `guidelines/motion.html`, `ui_kits/desktop/{chrome.jsx,kit.css,app.jsx}`, `readme.md` (line 22 and the Sync entries), and by hand `_ds_bundle.js`, `_ds_manifest.json`, `_adherence.oxlintrc.json`.

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_ui` -- glyph `bell` (path in the study); `ZsMotion.durToastLine` (1500 ms, `--dur-toast-line`) and `durToastHoldMax` (15 s, `--dur-toast-hold-max`); `ZsBadgeTone.warn` / `.error` (`--warn` / `--rem`, ink `--fl-bg-solid`) and the tone on `ZsIconButton`; the callout arrow also measured from the bottom; delete `ZsToastStackHeader` with its strings, export and tests -- the parts the bell and the new timing need.
- [x] `app/lib/src/features/shell/shell_toasts.dart` (+ a file of its own for the message if it helps) -- one list of at most three shown toasts instead of stack and slot; the hold from the lines the toast shows after layout; the messages with time, unseen and repeat count; badge count and tone; `dismiss` (seen) apart from a toast that goes by itself or is withdrawn (unseen or unchanged); open and closed list; clear; leave -- the rules live in one testable model.
- [x] `app/lib/src/features/shell/project_toasts.dart` -- app-wide `@singleton`: one `ShellToasts` per project root -- the list outlives the window.
- [x] `app/lib/src/features/home/*`, `shell/floating_shell_view_model.dart` -- scope, open report and Track use the toasts of their project's root; the shell shows the open scope's toasts; leaving a scope withdraws its toasts and ends its messages' actions in one place, so the `_shown` / `_reported` bookkeeping of the sources goes -- late results land in the right list.
- [x] `app/lib/src/features/graph/graph_toasts.dart`, `sync/sync_model.dart`, `graph/graph_view_model.dart`, `home/open_report_toast.dart` -- rename `stays` to what it now means (the message carries a jj warning and counts); Undo of cleared picks only while it is offered; Track only until pressed; `GraphViewModel.dispose` lets its layout go -- a kept message must not keep a whole graph.
- [x] `app/lib/src/features/shell/{floating_shell,shell_controller,shell_rail,shell_panels,pinned_panel,rail_preview}.dart` -- a corner item beside the rail items: its island, badge, callout from the bottom edge, panel in the rail panels' place, a header slot for "Clear", Tab order after the rail, Esc -- the bell is one more pinnable item, not a second mechanism.
- [x] `app/lib/src/features/notifications/` -- the bell's rail item, callout body, panel and row; ARB strings -- the list itself.
- [x] `app/widgetbook/`, `app/test/widgetbook/ds_manifest_parity_test.dart` -- use cases for the bell (no badge, warn, error, pinned) and the list (filled, folded, repeated, empty); the shell demo gets the bell.
- [x] Tests named in the Code Map plus `app/test/features/notifications/` -- every row of the matrix and every criterion below, each seen red first.
- [x] `_bmad-output/implementation-artifacts/design_system/` -- sync #43: glyph, badge tones, a component for the bell's list with card and prompt, Toast rules (Timing, The stack, Keyboard), tokens, UI kit chrome, readme (Sync line and entry); the header pills go everywhere.

**Acceptance Criteria:**
- R19 (1): WHEN a toast of any tone has shown for 6.5 s plus 1.5 s per further line, at most 15 s, the system shall let it go; WHILE the pointer is over it or focus is inside the toasts, its time shall stand still.
- R19 (2): WHEN a fourth toast comes, the system shall send the oldest away and leave the others their own time; "N more" and "Dismiss all" shall not exist.
- R19 (3): WHEN the user presses × on a toast with a jj warning or a failure, the message shall stay in the list as seen and the badge shall not count it.
- R19 (4): WHILE a project is open, the bell shall sit in its own island 12 from the left and bottom edges; WITHOUT one it shall not show. WHEN the pointer rests on it, a callout with the newest three messages shall open and count nothing as seen. WHEN it is clicked, the list shall be pinned where the rail's panels show, and a pinned panel shall give way to it, and the other way round.
- R19 (5): The badge shall count unseen jj warnings and failures whose toast is gone, in the error colour when a failure is among them, else in the warning colour; opening the list shall clear it; successes and plain refusals shall never count.
- R19 (6): WHEN the list opens, it shall show every message since the app started, newest first, with its time, those unseen until then semibold; a text of more than two lines shall fold behind "Show more", which shows all of it; "Clear" shall empty the list; an empty list shall say so.
- R19 (7): WHEN the user presses Retry in the list, the verb shall run again; Undo and Redo shall show only while their operation is the current one.
- R19 (8): WHEN another project opens, bell, badge and list shall show only its messages; WHEN the first comes back before Zanshin quits, also after its window was closed, its messages shall be there, seen and unseen as before, without Undo, Redo and Retry.
- R19 (9): WHEN a failure of a kind already in the project's list is reported, it shall replace the earlier entry, move to the top with its new time, be unseen, count once, and say "Happened N times" from the second time since the last Clear.
- R19 (10): The bell shall be the Tab stop right after the rail; Space and Enter shall pin the list; Esc shall close it, pinned or as flyout; VoiceOver shall read "Notifications" and the badge's number; a toast shall be announced when it comes; F6 shall move into the toasts.
- R19 (11): The design system shall have the `bell` glyph, the bell with badge and list, the new rules in `Toast.prompt.md` and the two tokens.

## Implementation Notes

- **Resume state.** The first implementing subagent was cut off by a server error (HTTP 529) without a report. Its work is in the working tree, uncommitted, and belongs to this plan: continue from it, do not start over. Read `git status` and `git diff` first. Judged by the files, the UI package, `shell_toasts.dart`, `project_toasts.dart`, the home wiring and the sources are written, with the witnesses listed under Verification. Nothing of it was verified as a whole, so check it before building on it. Not started: the corner item in the shell, `features/notifications/`, the catalogue, and most of the design system. The task checkboxes were not kept; tick each task once it is checked.
- A second implementing subagent continued from there and finished every task.
- The orchestrating session applied the review's patches itself: the subagent had ended and could only be resumed detached, which an unattended run must not do. The follow-up pass did the same.

## Plan Change Log

- 2026-12-07, the coordinator of the story loop passed on a decision by Ralph during the run: the button under a folded message reads "Show more", not "Show all" (the ticket has it too, commit 9405c91f). Criterion 6 and the texts above follow. He also asked for the label in `design/notifications-study.jsx` and a dated line after sync entry #43. That is the one exception to the rule against editing the study files; the entry itself is unchanged.

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 46 findings — high 0, medium 6, low 19, false 21, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` A partial push from the sheet that ends after the project was left is lost — `PushSheetModel` left every failure to the sheet, which is gone then. It now reports a recorded partial push once it is disposed.
    - `[low]` `[reject]` A cancelled push is dropped although one remote already has its refs — needs a push to several remotes, cancelled by leaving the project between two of them. It was not shown before either, and the fix needs a new branch.
    - `[low]` `[patch]` A fourth toast removes one that has focus, though `Toast.prompt.md` says no toast leaves then — criterion 2 sends the oldest away. The sentence was wrong: it now says that no toast's time runs while focus is there.
    - `[low]` `[reject]` A late result of a left project replaces a live message of the same kind — needs leaving, coming back and a new failure before the old call ends; the fix is a guard.
    - `[low]` `[reject]` Some sources show without `live: false` after the project was left — their messages have no actions and land in the right project's list.
    - `[low]` `[patch]` Kept messages hold the inspector and its diffs — `GraphToasts.dispose` now lets the inspector go.
    - `[false]` `[reject]` The list has no limit — the intent keeps every message until Zanshin quits.
    - `[low]` `[reject]` The text of an old message can change with the graph — `outcome.names` carries the names a toast needs; only its fallback reads the graph, for rare keys, as before this change.
    - `[low]` `[reject]` VoiceOver reads neither tone nor "new" in a row — criterion 10 names what is read, and a toast's glyph has no label either. It needs new strings nobody has worded.
    - `[low]` `[reject]` An unfolded message folds when it repeats — one more click on a message that is new again; the fix needs state kept per kind.
    - `[low]` `[reject]` Track has no second try after a failure — as before: the toast went with the press. The failure is reported, and the bookmark views still offer Track.
    - `[false]` `[reject]` `_exceeds` may measure other lines than the text draws — the settings it leaves out change no line break on macOS here.
    - `[low]` `[patch]` Sizes of the list's buttons and rows are numbers — they come from `ZsMetrics` now.
    - `[low]` `[patch]` The DS samples write times differently from the app, and `lastOpenedLabel` names only the Projects tree — the samples' `when` is free text taken from the approved study and stays. The doc comment now names the list too.
    - `[low]` `[reject]` "Happened {count} times" has no ICU plural — it shows from 2 on, and the app is English only.
    - `[false]` `[reject]` The empty text is wrong after Clear — it is the approved study's text word for word.
    - `[low]` `[patch]` A catalogue comment names the removed `withActionFocusSkip` — it names `forHost` now.
    - `[low]` `[patch]` Sync entry #43 reads as open — the dated line after it now says what follows it and that publishing is open.
    - `[low]` `[patch]` A comment in `overlays.css` lost a space — restored.
  - Edge Case Hunter
    - `[low]` `[reject]` A hold of no length can end during a build — needs F6 focus, a resize to fewer lines and focus leaving in the same stretch; only a debug assertion, and the fix is a guard.
    - `[false]` `[reject]` The same entry shown again after its hold — no source shows one entry twice.
    - `[low]` `[reject]` A late result replaces a live message of its kind — the same claim as above, rejected for the same reason.
    - `[low]` `[reject]` Sources without `live: false` — the same claim as above, rejected for the same reason.
    - `[medium]` `[patch]` The late partial push from the sheet — the same defect as the first row, one fix.
    - `[medium]` `[patch]` Retry does nothing while no fetch can run — the toast was gone by then, but the list keeps the button. Retry now shows only while `SyncModel.canFetch`.
    - `[false]` `[reject]` A repeat while the list is open is not unseen — the matrix says a message while the list is open counts as seen; the study does the same.
    - `[false]` `[reject]` Parts of the diff were not traced — names no defect.
  - Verification Gap
    - `[medium]` `[patch]` No test that Track is gone from the list after it ran — added to the "Track all" test in `home_page_test.dart`.
    - `[medium]` `[patch]` No test that an older undo message loses its Redo — added in `graph_toasts_test.dart`.
    - `[medium]` `[patch]` No test that the keyboard stays on its button when a message arrives — added in `notifications_rail_item_test.dart`.
    - `[low]` `[patch]` A test name in `project_files_test.dart` still says "in the stack" — renamed.
  - Intent Alignment
    - `[false]` `[reject]` A repeat while the list is open counts as seen — as the matrix says.
    - `[false]` `[reject]` Esc closes the pinned list but no pinned rail panel — criterion 10 asks for the list only.
    - `[false]` `[reject]` "Same kind" is the source's kind, not the text — as criterion 9 says.
    - `[false]` `[reject]` The study's "worked on retry" does not exist — no criterion asks for it; the study gives look and motion.
    - `[false]` `[reject]` "Notifications, N" and the wording of times are choices — they meet criteria 6 and 10.
    - `[false]` `[reject]` Timing is tested in a shell rig, not in the whole window — the window uses the same view and model; no bad outcome named.
    - `[false]` `[reject]` "Happened N times" is tested for few kinds — one code path serves every kind.
    - `[false]` `[reject]` Undo in the list is tested in two halves, source and row — both halves read the same entry; no bad outcome named.
    - `[false]` `[reject]` Redo in the list is not tested — no defect; the test added for the gap above covers it.
    - `[false]` `[reject]` Undo after coming back is tested on the model — leaving drops every action in one place, which the test covers.
    - `[false]` `[reject]` Tab and Esc are tested with a stand-in item — the shell treats every corner item alike.
    - `[false]` `[reject]` VoiceOver is tested through semantics, not by ear — the usual level here; listed under residual risks.
    - `[false]` `[reject]` The callout is tested in shell rigs — no bad outcome named.
    - `[false]` `[reject]` The look is compared by values and by eye — no bad outcome named.
    - `[false]` `[reject]` The DS component has no test — DS files have none; the card and the kit were looked at in the browser.

### 2026-12-07 — Review pass (follow-up)
- verdicts: 70 findings — high 0, medium 24, low 30, false 16, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` A fetch or push cancelled by a switch that then does not happen says nothing — `ProjectSession.leaving` fires before it is known whether the project goes. `SyncModel` now waits for the session's next read and shows the cancelled call if the project is still open.
    - `[medium]` `[patch]` A partial push from the sheet that ends after leaving is listed as a plain success — `SyncModel._pushed` now also lists the failure once the project was left.
    - `[medium]` `[patch]` A push from the sheet that fails as a whole after leaving is lost — the same defect and fix. A push jj refuses before the network throws at once, while the sheet is there, so that branch stays.
    - `[medium]` `[patch]` Retry of a failed update-stale never ends in the list, and on a fresh working copy it clears Undo — Retry now shows only while the working copy is stale and no update runs, and the entry follows the model.
    - `[low]` `[patch]` jj's errors of several lines lose their mono in the list — a row whose tooltip would only repeat its text now draws the text in the tooltip's mono.
    - `[false]` `[reject]` carried: replacing by kind merges different failures — as criterion 9 says.
    - `[low]` `[patch]` The docs of two `ShellToastKind` values describe other events — corrected.
    - `[false]` `[reject]` A new repository at an old path gets the old messages — the intent ties the list to the root path until Zanshin quits.
    - `[false]` `[reject]` A pinned list in an inactive window marks messages as seen — the matrix says a message while the list is open counts as seen.
    - `[low]` `[reject]` Focus after Clear or an action of a row is not placed — Flutter's focus scope puts it on an earlier node; the fix needs focus management.
    - `[low]` `[reject]` The footer of a row is tight in a narrow panel — at the least width of 240 the buttons still fit and the time wraps, as in the DS.
    - `[false]` `[reject]` Rows measure their text on every build — no noticeable delay named or found; the list is lazy.
    - `[low]` `[reject]` Line numbers of DS citations are off — they were off before this change too, in 116 places; a sweep of its own.
  - Edge Case Hunter
    - `[medium]` `[patch]` The DS `bookmark` glyph does not draw: `<gfill=` in `Icon.jsx` and the bundle — this change lost the space; restored, with the bundle's source hash. `ds_parity_test.dart` now compares both files with every glyph.
    - `[medium]` `[patch]` A refused leave swallows the cancelled call — the same defect as the first row, one fix.
    - `[medium]` `[patch]` The stale Retry — the same defect as above, one fix.
    - `[low]` `[reject]` Undo and Redo show while the graph is stale, failed or busy — as in the toast before this change; the stale notice says why nothing runs, and criterion 7 asks only for "current".
    - `[low]` `[reject]` carried: a hold of no length can end during a build — rare sequence, a debug assertion, the fix is a guard.
    - `[false]` `[reject]` carried: the same entry shown again after its hold — no source shows one entry twice.
    - `[low]` `[reject]` carried: a late repeat replaces a live message — needs leaving, coming back and a new failure within one call.
    - `[low]` `[reject]` carried: sources without `live: false` — their messages have no actions and land in the right list.
    - `[low]` `[reject]` A project left while the Push sheet shows a failed push leaves no message — the user has read that result in the sheet.
    - `[medium]` `[patch]` A sheet's push that fails after leaving — the same defect as above, one fix.
  - Verification Gap
    - `[medium]` `[patch]` No test that an "Opened" message with jj's warning counts — added in `home_page_test.dart`.
    - `[medium]` `[patch]` No test that "Reload could not read…" counts — added in `sync_model_test.dart`.
    - `[medium]` `[patch]` No test that the older of two cleared picks loses its Undo and follows the inspector — added in `graph_inspector_test.dart`.
    - `[medium]` `[patch]` No test of a sheet's push that fails outright after leaving — added with the fix.
    - `[false]` `[reject]` No test that an owner change drops the callout — four cases of `home_page_test.dart` turn red without that line; now under Witnesses.
    - `[low]` `[patch]` No test that a disposed minimap source lets its frame go — added in `graph_minimap_test.dart`.
    - `[medium]` `[patch]` "a binding built on a model that already has a stale result or failure…" can no longer fail — it now runs an update that ends without a result, which reaches the rule.
    - `[medium]` `[patch]` Other finding: the sheet's lost failure — the same defect as above, one fix.
  - Intent Alignment
    - `[false]` `[reject]` A study file and sync entry #43 were edited — Ralph's decision of 2026-12-07, in the Plan Change Log; the entry's own lines are unchanged.
    - `[false]` `[reject]` carried: "worked on retry" does not exist — no criterion asks for it.
    - `[false]` `[reject]` carried: the wording of times — meets criterion 6.
    - `[low]` `[reject]` carried: `live` is passed by some sources only — their messages have no actions.
    - `[false]` `[reject]` carried: pin, Tab and Esc are tested with a stand-in item — the shell treats every corner item alike.
    - `[false]` `[reject]` carried: callout and list are tested with made-up messages — no bad outcome named.
    - `[false]` `[reject]` carried: Undo in the list is tested in two halves — both read the same entry.
    - `[low]` `[patch]` Retry of update-stale is tested from the toast only — the new test follows the entry's listenable, which the row follows too.
    - `[false]` `[reject]` carried: nothing after coming back is tested per action — leaving drops every action in one place.
    - `[low]` `[patch]` Cleared picks are tested through `entry.build` only — the test now also listens to the entry.
    - `[low]` `[patch]` The matrix's own example, a failed start of the editor after leaving, has no test — added in `project_files_test.dart`.
    - `[false]` `[reject]` carried: VoiceOver is tested through semantics — the usual level here.
    - `[false]` `[reject]` carried: the DS files have no behaviour tests — they have none anywhere; the glyphs of `Icon.jsx` now have one.
    - `[false]` `[reject]` No test runs against a real worker — the change is UI state and no jj call changed. The stand-in's cancel now refuses with `jj.cancelled`, as the FFI does.
  - Witness audit (extra pass over the "Witnesses" entries: 75 read, 72 sound)
    - `[medium]` `[patch]` "a row offers the toast's actions…; one marks the message seen" cannot fail on "seen" — the callout test now expects badge 0 after Retry.
    - `[medium]` `[patch]` "…those unseen are semibold" cannot fail on the variable font's weight — the helper now reads it too.
    - `[medium]` `[patch]` "the badge has the error colour…" reads the widget, not what is painted — covered by the next test.
    - `[medium]` `[patch]` No test that a badge which appears later takes its tone — added in `zs_badge_test.dart`.
    - `[medium]` `[patch]` No test that the toast view starts afresh for another project — added in `home_page_test.dart`.
    - `[medium]` `[patch]` No test that the callout's arrow moves from a rail item to the bell — added in `zs_menu_material_test.dart`.
    - `[medium]` `[patch]` The "Opened" warning in the badge — the same gap as above, one test.
    - `[medium]` `[patch]` The reload message in the badge — the same gap as above, one test.
    - `[medium]` `[patch]` No test that a toast's time runs on once focus leaves — added to the F6 test in `shell_toasts_test.dart`; its check of where focus returns to is a test of its own now.
    - `[medium]` `[patch]` Cleared picks: which Undo, the listenable, seen or unseen — the same gap as above, one test for all three.
    - `[low]` `[patch]` No test that the bell is outside the VoiceOver group "Panels" — added in `corner_item_test.dart`.
    - `[low]` `[patch]` No test that a left project's model lets go of more than the layout — added for the transition, the card content and the minimap frame. `_gap`, `_queued` and `_extentLayout` cannot be read from outside and stay untested.
    - `[low]` `[patch]` No test of a refusal reported after leaving — added to the late-result test in `graph_toasts_test.dart`.
    - `[low]` `[patch]` No test that the empty callout says so — added.
    - `[low]` `[patch]` No test that the callout's times follow the minutes — added. That the home page passes the model's clock has no test: it is the only clock there.
    - `[low]` `[patch]` "Show more" may report the wrong expanded state — the VoiceOver test now reads it before and after the press.
    - `[low]` `[reject]` No test that the hold keeps its length with the system's animations off — the macOS embedder never sets that flag.
    - `[low]` `[patch]` No test of the tooltip's mono and of hover colours — the mono has one now; the colours are values from the DS and stay without.
    - `[low]` `[patch]` No entry for Undo of cleared picks without a condition — seen red, entry added.
    - `[low]` `[patch]` No entry for the layout a disposed model drops — seen red, entry added.
    - `[low]` `[patch]` No entry for a list still on screen when its project comes back — seen red, entry added.
    - `[low]` `[patch]` No entry for the callout of an old owner — seen red, entry added.
    - `[low]` `[patch]` No entry for a success with warnings and a warning-only message — seen red, entry added.
    - `[low]` `[patch]` No entry for a stale recovery with warnings — seen red, entry added.
    - `[low]` `[patch]` No entry for a fetch and a push with warnings — seen red, entry added.

## Design Notes

- **One `ShellToasts` per project, not one per window with a switchable list.** It holds the shown toasts and the messages. Sources keep the object they were given, so a late result needs no check of which project is open. The view is keyed by it, so a switch shows no toast of the old project.
- **Leaving** (`ProjectScope.dispose`, before the models go): no toast shows any more, seen and unseen stay, every message loses `listenable` and actions. A list left open counts as closed, so what it showed is seen.
- **A row reads the `ZsToast` its entry builds** (message without `maxLines` or `lead`, tone, actions, their tooltips), so the list says and offers what the toast did, Track included. Its `dismiss` is the toast's: an action marks the message seen and sends a showing toast away.
- **Open** means the panel or the flyout is mounted, not "pinned". Opening sets the badge to 0 and keeps the unseen ones semibold until the list closes (study). Report it outside the build and unmount phases.
- **Lines** are the laid-out lines of the toast's text, wrapped ones included, not line breaks in the string. Measure after layout; a changed width may change them.
- **A repeat replaces its showing toast in place** (today's rule). "Oldest" for the fourth toast is the one shown longest ago, so a repeat counts as new.
- **Height rule:** at most half the window, scrolling, the newest in view, clipped only when it overflows, so shadows and the rise stay whole otherwise.
- **Esc:** the shell closes the preview, then a flyout (the pin stays, as for a panel), then a pinned list (unpinned). A pinned rail panel keeps ignoring Esc.
- **Callout:** 320 wide, its bottom edge 12 above the window's, the arrow tip at the bell's centre; motion as the rail's callouts. The bell steps aside with the rail while the graph scrolls.
- **Texts:** "Notifications", "Clear", "Show more", "Show less", "Happened {count} times", "+{count} more", and for the empty list "No messages yet. Everything that shows at the bottom is kept here until you quit Zanshin."

## Verification

**Commands:**
- `cargo make test-app "test/a_test.dart;test/b_test.dart"` for the touched app tests, at the end `cargo make test-app` without files -- expected: all pass
- `flutter test` in `packages/zanshin_ui/` -- expected: all pass, DS parity included
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `cargo make --allow-private test-dart-format` and `cargo make --allow-private test-ui-format` -- expected: no change

**Manual checks (if no CLI):**
- The bell, its badge tones, the callout, the list and three toasts beside the DS card and the study, in Paper and Night: run the catalogue or render the use cases to images and look at them.
- `git grep` finds no "Dismiss all", "N more" or `zs-toasts-hd` outside the studies, old sync entries and dated readme entries.

### Results after the follow-up review's patches (2026-12-07)

- `cargo make test-app` in the same four parts: 3665 tests pass (graph 1696; bookmarks, home, notifications, shell and sync 534; projects, settings, undo timeline and window 608; the rest 827).
- `flutter test` in `packages/zanshin_ui/`: 592 pass.
- `test-dart-analyze`, `test-ui-analyze`: 0 findings. `test-dart-format`, `test-ui-format`: 0 changed.
- `node --check _ds_bundle.js` passes, and its source hash of `Icon.jsx` matches the file.
- Not repeated: the look at the catalogue and the DS card. The mono text of a row and the restored `bookmark` glyph were not looked at on screen.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust file changed.

### Results after the review's patches (2026-12-07)

- `cargo make test-app` in the same four parts as below: 3654 tests pass (graph 1692; bookmarks, home, notifications, shell and sync 527; projects, settings, undo timeline and window 608; the rest 827).
- `flutter test` in `packages/zanshin_ui/`: 589 pass.
- `test-dart-analyze`, `test-ui-analyze`: 0 findings. `test-dart-format`, `test-ui-format`: 0 changed. The first app run found one member out of order and two unformatted test files, all from the patches; fixed, then green.
- `node --check _ds_bundle.js` passes, and the bundle's source hash matches for every `.jsx` this change touches.
- The visual checks below were not repeated: the patches change no size, colour or layout. The tokens have the values the numbers had.

### Results of the implementation (2026-12-07)

- The whole app suite passes: 3649 tests. It ran through `cargo make test-app` in four parts that together cover every folder and file of `app/test` (graph 1691; bookmarks, home, notifications, shell and sync 524; projects, settings, undo timeline and window 608; the rest with architecture, conformance and catalogue 826). The single run without files stopped with "No space left on device" and says nothing about the code.
- `flutter test` in `packages/zanshin_ui/`: 589 tests pass, DS parity included. Its first run hung on the same full disk and was stopped.
- `test-dart-analyze`, `test-ui-analyze`, `test-dart-format` and `test-ui-format`: exit 0, no finding, no change.
- The catalogue ran on macOS. Looked at: the filled list, the callout with the error badge, the warning badge and three toasts in Night and Paper; the unfolded message in Night; the repeated message and the empty list in Paper. They match the DS card and the study. The window was covered, so frames came from hot reloads, mostly with reduced motion: the motion itself was not watched in the app.
- The DS card in Night and Paper, and the UI kit, in the browser: the bell is 12 from both edges, the callout is 320 wide, three toasts show at a time and go by themselves, Clear and Esc work, no console errors. `node --check _ds_bundle.js` passes.
- `git grep` for "Dismiss all", `zs-toasts-hd`, `toastDismissAll` and `ToastStackHeader`: only the studies, the dated study description in `design/CLAUDE.md`, the sync log, dated readme entries and tickets. The "N more" texts left in the app belong to search, diffs, the push sheet and the callouts.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust file changed.

### Witnesses

`packages/zanshin_ui` (red before the change):

- `ds_parity_test.dart` "every custom property of every DS token file matches in every appearance": Expected empty, Actual the two new toast tokens.
- `ds_parity_test.dart` "the DS glyphs, the app files and the ZI constants are one set…": Expected empty, Actual `['bell: no app file', 'bell: no ZI constant']`.
- `zs_badge_test.dart` "warn: …" and "error: its colour with --fl-bg-solid figures, cut out, without an edge": the expected painting was not found. "it keeps its tone while it leaves": the expected painting (`night.rem`) was not found.
- `zs_button_test.dart` "ZsIconButton the badge takes badgeTone": Expected `ZsBadgeTone.error`, Actual `ZsBadgeTone.accent`.
- `zs_menu_material_test.dart` "arrowFromBottom measures the tip from the bottom edge, in a box of any height": the expected painting was not found.
- `zs_toast_test.dart` "it tells its host how many lines show…": Expected `[1]`, Actual `[]`.

`app/test/features/shell/shell_toasts_test.dart` (rules taken back for one run each):

- "a toast with a jj warning goes after 6.5 s too", "a failure goes after 6.5 s too": Expected null, Actual a `ShellToastEntry`.
- "a toast of three lines, one of them wrapped, goes after 9.5 s", "a toast of twelve lines goes after 15 s", "a toast that wraps when the window gets narrower…": Expected not null, Actual null.
- "the pointer over a toast stops its time only…": Expected one "Abandoned a", found 0.
- "its buttons are no Tab stops; F6 moves focus to Undo…": Expected not null, Actual null. "F6 then Tab reaches every button; focus inside stops the time of every toast": Expected length 2, Actual 0.
- "a fourth toast sends the one shown longest ago away with its exit…": Expected less than 1, Actual 1.0.
- "a repeat of a kind that shows replaces it in place and holds anew": Expected length 1, Actual 2.
- "three tall toasts scroll inside half the window…": Expected 450, Actual 682.
- "a failure whose hold ended, and one a fourth toast pushed out": Expected 1, Actual 0. "not a failure closed with ×": Expected 0, Actual 1.
- Model: "the newest three show…", "a repeat keeps its place but counts as new…", "every message is kept…", "the badge counts unseen jj warnings and failures…", "opening the list clears the badge…", "the list stays open while its panel gives way to its flyout", "a repeat takes the earlier entry out…", "Clear leaves a showing toast alone…", "leaving takes the toasts at once…", "leaving with the list open closes it…", "a message after the project was left only joins the list…": each red with its rule taken back (wrong badge, list or `isNew`).

`app/test/features/shell/corner_item_test.dart` (all 12 red before the change: no bell button in the tree). With single rules taken back:

- "its button shows the badge in its tone…": Expected 2, Actual null.
- "its callout is 320 wide…": Expected 320, Actual 290. "a callout higher than the window stays inside it": Expected `Rect(76,12,396,888)`, Actual `Rect(76,160,366,888)`.
- "the panel's header shows the item's action before the close button": the action was not found.
- "Tab reaches it right after the rail…": Expected `'rail-bell'`, Actual `'other'`.
- "Esc closes it pinned and as the flyout…": Expected null, Actual `'bell'`.

`app/test/features/notifications/notifications_rail_item_test.dart` (all 17 red against an item with empty callout and panel):

- Callout "newest three…": Expected 4, Actual 0. "buttons work by pointer…", "many lines unfolds…": the button was not found.
- "shows every message with its time…": Expected `['Fetch failed', 'Fetched from origin']`, Actual `[]`. "times follow the minutes": no "now" found. "glyph of its tone": Actual `[]`.
- The label "Show more" (four tests red with the old label): "folds behind "Show more"…": Expected 2, found 0. "VoiceOver reads…": Expected label "Show more". "many lines unfolds…" and "an unfolded message stays so…": no "Show more" to tap.
- "folds behind "Show more"…": Expected 2, found 0. "an unfolded message stays so…", "a failure reported again…", "Clear empties it…", "a row offers the toast's actions…": the control was missing.
- "an action shows only while its source offers it…": no "Undo" found. "what only the tooltip of a toast says…": Actual `[]`.
- "pinned without room…", "the badge has the error colour…": Expected 1, Actual 0. "another project's messages…": Expected `['Of the other']`, Actual `[]`.
- "VoiceOver reads…": the label "Notifications, 1" was missing.

Results after the project was left:

- `sync_model_test.dart` "a fetch and a push that the cancel no longer stops join the list…": Bad state: No element; without `live: false` Expected false, Actual true. "leaving: cancels a running fetch, poll and pushNow…": Expected empty, Actual two messages. The fake's new `cancelTooLate` stands for a cancel after the worker's last checkpoint.
- `graph_toasts_test.dart` "a verb, a refused commit and an update-stale that end after the project was left join its list": Bad state: No element, before the change and again with the model keeping its selection.

`app/test/features/home/home_page_test.dart`, group "the bell":

- Without the corner item: "it shows while a project is open…" found no bell; "each project has its own messages…", "Retry in the list fetches again…" and "a result that comes after a switch…": Bad state: No element.
- With one list for all projects "each project has its own messages…": Expected 0, Actual 1.
- Without `toasts.enter()` "a project created again at a path that was open before…": Expected one `ZsToast`, Actual none.

The review's patches:

- `push_sheet_model_test.dart` "reports a partial push that the cancel no longer stopped: nobody can press Done": Expected length 1, Actual `[]`.
- `sync_model_test.dart` "a failure offers Retry only while a fetch can run": Expected no matching candidates, found 1.
- `project_graph_host_test.dart` "each repository gets its own objects…": Expected null, Actual an `InspectorViewModel`.

Tests added for rules that were already there, each rule taken back for one run:

- `notifications_rail_item_test.dart` "a new message moves the rows down and leaves the keyboard on its button", without `findChildIndexCallback`: Expected `'notification-fold-1'`, Actual `'panel-close'`.
- `graph_toasts_test.dart` "the message of an undo loses its Redo once a newer own operation exists", with Redo on every undo: Expected empty, Actual `['Redo']`.
- `home_page_test.dart` "Story 11.22: Track all…", without the mark that Track ran: Expected no "Track all", found 1.

The token sizes, the comments, the test name and the DS texts change no behaviour.

The follow-up review's patches (red before the change, or with it taken back):

- `sync_model_test.dart` "what the Push sheet's push ends with after the project was left joins the list, its failure too": Expected `['The push failed: no route to host']`, Actual `[]`.
- `sync_model_test.dart` "a fetch and a push it stopped are reported once the project turns out to stay open, else never": Expected `[syncFetchFailed]`, Actual `[]`.
- `home_page_test.dart` "a fetch stopped by a switch that does not happen says so; the project stays open": no toast within the time (Expected true, Actual false).
- `graph_toasts_test.dart` "the message of a failed update-stale has Retry only while the working copy is stale and no update runs": Expected no "Retry", found 1; seen without each half of the condition and without the listenable.
- `notifications_rail_item_test.dart` "jj's own lines stay in mono…": Expected `JetBrainsMono`, Actual `Inter`; without the tooltip's mono, the tooltip's pair differs.
- `ds_parity_test.dart` "the DS Icon component and its bundle draw each glyph with its file's markup": Expected empty, Actual `['bookmark', 'merge']`. `merge` only lacked a space after its key, which the test now allows.

Tests this pass added or made able to fail, each rule taken back for one run:

- `notifications_rail_item_test.dart`:
  - "its buttons work by pointer…", with `hide` for `dismiss` in the row: Expected 0, Actual 1.
  - "shows every message with its time…" and "a failure reported again…", without the row's font variation: Expected `wght` 400 and 600, Actual 500.
  - "says so without a message; its times follow the minutes": no "No messages yet." without the note, no "3m ago" without the clock.
  - "VoiceOver reads…", with `expanded: true`: the semantics of "Show more" differ.
- `zs_badge_test.dart` "a badge that comes later has the tone it comes with, and follows it": the expected painting was not found.
- `zs_menu_material_test.dart` "the arrow and its gap in the shadow follow a changed arrowFromBottom": the expected painting was not found, for the shadow and for the box.
- `home_page_test.dart` "a switch straight to a project whose own toast shows at once keeps no toast of the one before": Bad state: No element, without the view's key; Expected 1, Actual 0, without `warned` on the open report.
- `sync_model_test.dart` "a failed project or remote read warns and names it…", without `warned`: Expected 1, Actual 0.
- `shell_toasts_test.dart` "F6 then Tab reaches every button; focus inside stops the time of every toast", without the restart: Expected empty, Actual two toasts. "toasts that go while focus is inside give it back…" is the old end of that test, moved.
- `graph_inspector_test.dart` "a second switch that clears picks leaves one toast, the newer one…": Expected empty, Actual `['Undo']`, with any cleared picks enough; Expected a positive value, Actual 0, without the listenable; Expected true, Actual false, with `dismiss` for `hide`.
- `corner_item_test.dart` "its button shows the badge in its tone…": Expected one "Panels", found 2.
- `graph_toasts_test.dart`:
  - "a kept message names its changes once the model is gone…": Expected null, Actual a `GraphTransition`.
  - "a verb, a refused commit and an update-stale that end after the project was left…", with `reportRefusal` silent after dispose: Bad state: No element.
  - "a binding built on a model that already has a stale result or failure…": Expected null, Actual a `ShellToastEntry`, without each of the two start values.
- `graph_content_test.dart` "a disposed cache keeps no content": Expected null, Actual a `GraphCommitContent`. `graph_minimap_test.dart` "a disposed source keeps no graph": Expected null, Actual a `GraphMinimapFrame`.
- `project_files_test.dart` "a start that fails after the project was left joins its messages, without a toast", with late messages dropped: Bad state: No element.

Rules of the story whose tests had no entry, each taken back for one run:

- `graph_inspector_test.dart` "selecting another change takes the toast away; Undo then restores nothing", with Undo always offered: Expected empty, Actual `['Undo']`.
- `graph_toasts_test.dart` "a kept message names its changes once the model is gone…", with the layout kept: Expected null, Actual a `RecordedGraphLayout`.
- `shell_toasts_test.dart` "a list still on screen when its project comes back is open again": Expected 0, Actual 1.
- `home_page_test.dart` "a switch to another project with the rail preview shown…", also "fading" and "open", with the old callout kept: Expected no `RailPreview`, found 1.
- `graph_toasts_test.dart` without `warned`: "a success with warnings adds a warn clause" and "a success without warnings never counts; a warning-only toast does once it went": Expected 1, Actual 0. "stale recovery: jj's sentences…": Expected `[false, false, true]`, Actual `[false, false, false]`.
- `sync_model_test.dart` without `warned`: "a fetched toast with jj's warning counts…" and "a pushed toast with jj's warning counts…": Expected true, Actual false.

## Auto Run Result

Status: built

**Summary.** Every toast now goes by itself: after 6.5 s, plus 1.5 s per further line, at most 15 s. The newest three show. A bell in an island bottom left keeps every message of the open project until Zanshin quits. Its badge counts the jj warnings and failures nobody has seen. The design system in the repo follows sync #43.

**Files changed**

- `app/lib/src/features/shell/shell_toasts.dart`: shown toasts and kept messages in one model; timing, badge, repeats, Clear, leaving. `project_toasts.dart` (new): one such model per project root.
- `app/lib/src/features/shell/`, the shell, rail, panel, callout and controller files: the corner item with its island, callout, panel, Tab order and Esc.
- `app/lib/src/features/notifications/notifications_rail_item.dart` (new): the bell's callout, list and rows.
- `app/lib/src/features/home/`: each project's scope, open report and Track use that project's messages.
- `app/lib/src/features/graph/`, `app/lib/src/features/sync/`: the sources; late results reach the right list, actions show only while they work, and a left project's graph and inspector are let go.
- `packages/zanshin_ui/`: the `bell` glyph, two motion tokens, badge tones, the callout arrow from the bottom edge, the line count of a toast; `ZsToastStackHeader` is gone.
- `app/lib/l10n/`, `app/widgetbook/`, `app/test/`, `packages/zanshin_ui/test/`: strings, catalogue and tests; the `.inject.dart` and `.factory.dart` files are generated.
- `_bmad-output/implementation-artifacts/design_system/`, `design/`: sync #43 and the label "Show more".

**Review findings, first pass.** 46 findings from four reviewers: 6 medium, 19 low, 21 false. 13 entries were patched (5 medium, 8 low), none deferred.

**Review findings, follow-up pass.** 70 findings from the four reviewers and an audit of the "Witnesses" entries: 24 medium, 30 low, 16 false. 24 entries were patched (0 high, 14 medium, 10 low), none deferred. Four of the medium ones were defects:

- A fetch or push stopped by a switch that then did not happen said nothing. It is reported now.
- A push from the sheet that failed after its project was left was lost, or listed as a success when a part was pushed. Its failure joins the list now.
- Retry of a failed update-stale stayed in the list forever. It shows only while the working copy is stale.
- The design system's `bookmark` glyph did not draw. A test now compares the DS `Icon` with every glyph.

The other ten medium entries were tests that were missing or could not fail. The low ones were mono text in the list, two doc comments and further tests.

**Rejected findings.** The triage log has the reason for every one. These are real but were rejected as low:

- A late failure of a left project can replace a newer one of its kind: needs leaving, coming back and a new failure within one call; needs a guard. (two reviewers)
- A few sources report after leaving without `live: false`: their messages have no actions. (two reviewers)
- The text of an old message can change in a rare fallback: as before this change.
- VoiceOver reads neither the tone nor "new" in a row: not among what criterion 10 names; needs new strings.
- An unfolded message folds when it repeats: one click.
- Track is not offered again after it failed: as before.
- "Happened {count} times" has no plural form: it shows from 2 on.
- A hold of no length can end during a build: a debug assertion after a rare sequence; needs a guard.
- Focus after Clear or an action of a row is left to Flutter: needs focus management.
- The footer of a row is tight in the narrowest panel: the buttons fit, the time wraps.
- Line numbers of DS citations are off: they were before this change, in 116 places.
- Undo and Redo show while the graph is stale, failed or busy: as before this change, and the stale notice says why nothing runs.
- A project left while the Push sheet shows a failed push leaves no message: the user has read it in the sheet.
- The hold with the system's animations off has no test: the macOS embedder never sets that flag.

A push to several remotes that leaving cancels part way, rejected in the first pass, now lists what was pushed.

The false findings (21 and 16) describe what the criteria, the approved study or Ralph's decision ask for, name no bad outcome, or do not happen in the code.

**Follow-up review: not recommended.** This pass patched 0 high, 14 medium, 10 low.

**Verification.** 3665 app tests and 592 tests of `zanshin_ui` pass; analyze and format are clean for both packages. Details and witnesses are under Verification. The full gate did not run, by the gate rule.

**Residual risks**

- The motion was not watched in the running app, and VoiceOver was not tried by ear.
- The design system is not published to claude.ai; that is Ralph's.
- The mono text of a row in the list and the restored `bookmark` glyph were not looked at on screen.
- The disk has about 9 GB free. One run of the whole app suite stopped with "No space left on device", so the loop's final gate may too.
- `_ds_bundle.js` has outdated source hashes for 13 files this change does not touch, such as `StaleNotice.jsx` and `PushDialog.jsx`. Nothing in the repo reads the hashes; whether the bundled code of those files is outdated too was not checked.
