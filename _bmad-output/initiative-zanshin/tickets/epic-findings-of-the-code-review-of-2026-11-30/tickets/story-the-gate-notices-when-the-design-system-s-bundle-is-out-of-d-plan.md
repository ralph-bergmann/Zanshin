---
title: 'The gate notices when the design system''s bundle is out of date, its render checks live in the repo, and the unused adherence list goes'
type: chore
ticket: '104'
created: '2026-12-13'
status: built
baseline_revision: '9dd071f3030747491d76d38d8a2c09580139274a'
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
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Traces:** R8

**Problem:** Nothing in the gate compares the design system's compiled bundle with its sources, and the checks that render the components are scratch files of Story 14.56. So a stale hash, a lost unique prefix or a lost `/n` goes unnoticed. The adherence list is a third part kept by hand that nothing reads.

**Approach:** A Dart test beside the DS parity test compares every source's hash with the bundle's header. The scratch checks become one script in the `design-artifacts` skill's folder, which runs in the Browser pane on the `design-system-preview` page as `bundle_check.js` does. `_adherence.oxlintrc.json` is deleted, and the readme says why.

## Boundaries & Constraints

**Always:** What the design system's components and the UI kit look like and do stays the same. `bundle_check.js`, `bundle_receive.ts` and the way the bundle is rewritten stay the same. A source edited to see a check fail is put back, and `git status` proves it. Design-system changes go to the repo files only.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Compiling the bundle in the gate; a JavaScript toolchain in the gate; the render checks in the gate; a separate Chrome, Deno or an installed package for the render checks; publishing to claude.ai. The kit's and the menu section's known faults are Story 14.105's: no fix here, and no check that fails because of one. No change to `.claude/launch.json` or any settings file.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R8 | Bundle in step | The repo as it is | The bundle test passes | No error expected |
| R8 | Changed source | One character of a `.jsx` differs | The test fails | Names the file, its two hashes and the skill's section on the bundle |
| R8 | New source | A `.jsx` or `.js` of a component or UI kit without a hash | The test fails | Names the file |
| R8 | Removed source | A hash whose file is gone | The test fails | Names the file |
| R8 | Several at once | One of each | The test fails once | Names all of them |
| R8 | Only a `.jsx` of the DS changed | The gate's plan | Has `test-ui` | No error expected |
| R8 | Render checks, all well | Preview page in the Browser pane | The last line reads `render checks: N passed, 0 failed` | No error expected |
| R8 | Render checks, a component lost its prefix or `/n` | `Menu`'s block without `prefix` / `offset` | The last line counts the failures | One line above it per failed check, with its name, what it got and what it wanted |
| R8 | A page that throws or logs an error | An exception or `console.error` in a checked page | Counts as a failed check | Named with the message |
| R8 | A run longer than one tool call | The tool gives up after 45 s | The call returns before that and says how to fetch the rest | Nothing is started twice |

</intent-contract>

## Code Map

Bundle test:
- `packages/zanshin_ui/test/design/ds_parity_test.dart` -- the pattern to follow: a pure function returns the mismatches as strings, one test expects none on the real files, others feed it edited copies. Not to be extended: the new test gets its own file.
- `packages/zanshin_ui/test/design/css_token_reader.dart:27` -- `dsRoot`, the design system's path from the package.
- `_bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- line 1 is `/* @ds-bundle: {json} */`; `sourceHashes` maps a path below `design_system/` to the first 12 hex digits of the file's sha256. 77 entries today: every `.jsx` below `components/`, every `.jsx` and `.js` below `ui_kits/`.
- `packages/zanshin_ui/pubspec.yaml` -- `crypto` is in `pubspec.lock` (3.0.8) only as a transitive dependency.
- `crates/xtask/src/tasks/gate_plan.rs:157` -- the rule for the DS folder plans `UI` and `APP` already, only its label leaves the bundle out; the test `docs_need_nothing_except_the_ones_tests_read` (line 1161) holds the DS assertions.

Render checks:
- `/private/tmp/claude-502/s/104048767320/scratchpad/` -- `components.witness.js` (19 checks), `label.witness.js` (18), `kit.witness.js` (103), `drop.witness.js` (46), `film.witness.js` (12). Each is the body of an async function that returns `{ ok, bad }`. `ds_run.ts` ran them: read it for the page `/blank`, the window of 1600 × 1000, and its counting of console errors. Read-only, nothing of it is run.
- `.claude/skills/design-artifacts/bundle_check.js` -- the model: a header comment on how to run it, an expression for `javascript_tool`, a report of lines with the count last.
- `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/index.html` -- the kit page: React, ReactDOM and Babel from unpkg, the bundle, `data.js`, `immutable.js`, `layout.js`, then the `.jsx` sources. It shows components from the bundle and kit files from their sources.
- `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/app.jsx:432` (`beginDrag`) -- reads `elementFromPoint` on window `pointermove` / `pointerup`; `components/menus/DropMenu.jsx:20` sets the row on `pointerenter`, which React derives from `pointerover` / `pointerout` with `relatedTarget`.

Seen in the Browser pane on 2026-12-13: an `iframe` of 1600 × 1000 on `http://localhost:8767/` loads the kit and keeps its size and timers while the pane is hidden. `javascript_tool` gives up after 45 s, and the page goes on. `document.hasFocus()` is false there, so `focus()` may fire no focus event.

Documents:
- `.claude/skills/design-artifacts/SKILL.md`, section E -- how the bundle is changed and checked.
- `_bmad-output/implementation-artifacts/design_system/readme.md:145` -- the last entry of the Sync section; a new one goes below it. Lines 60 and 67 and `design/DESIGN-SYSTEM-SYNC.md` name the adherence list in log entries of the past: they stay.

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_ui/test/design/ds_bundle_test.dart` -- new test: header hashes against the sources below `components/` (`.jsx`) and `ui_kits/` (`.jsx`, `.js`), with the matrix's failures on edited copies; the failure text names `.claude/skills/design-artifacts/SKILL.md`, section "E. Changing a component's code" -- requirements 1–3.
- [x] `packages/zanshin_ui/pubspec.yaml`, `pubspec.lock` -- `crypto` as a dev dependency through the Dart MCP server's `pub` tool -- sha256 for the test, no new package in the lock.
- [x] `crates/xtask/src/tasks/gate_plan.rs` -- a test that a change of one `.jsx` of the DS alone plans `test-ui`; the rule's label names the bundle test -- requirement 4.
- [x] `.claude/skills/design-artifacts/render_check.js` -- the five scratch files as one script, see Design Notes -- requirements 5–7.
- [x] `.claude/skills/design-artifacts/SKILL.md` -- section E: how to run the render checks, that they belong to every change of a component, and that a stale bundle fails the gate (`ds_bundle_test.dart`) -- requirement 8.
- [x] `_bmad-output/implementation-artifacts/design_system/_adherence.oxlintrc.json` -- delete -- requirement 9.
- [x] `_bmad-output/implementation-artifacts/design_system/readme.md` -- one entry of 2026-12-13 at the end of the Sync section: the list is gone, because it was made for Claude Design, nothing reads it (oxlint is not installed, the publish leaves it out) and it was out of date -- requirement 10.

**Acceptance Criteria:**
- R8: WHEN `render_check.js` runs as section E says, it shall end with one line that gives the number of passed and failed checks, with 0 failed.
- R8: The script shall hold every check of the five scratch files, except `drop.witness.js`'s switched-off step "slowly".
- R8: WHEN the search runs for `_adherence` or `oxlint` outside tickets, plans and log entries, it shall find nothing.
- R8: WHEN the run ends, `_ds_bundle.js`, `components/` and `ui_kits/` shall equal the baseline.

## Implementation Notes

- With the Browser pane in the background the page drew one frame a second: a scroll event came up to a second late and a smooth scroll went on into the next check. So `render_check.js` makes the kit's scrolls instant and waits for a frame and for the kit's calm state to end before it hovers or presses.
- The checked pages also get `focusin` / `focusout` where `focus()` and `blur()` send none, and an empty `localStorage`, so the panel widths of whoever used the kit in this browser do not matter.
- The bundle test looks for `.jsx` and `.js` below both folders, as the matrix says; `components/` has no `.js` today.
- After the review the bundle test also asks for a block per source, and for no block without a source. It reads only the `// <path>` line above each block and compiles nothing.
- Story 14.105 (the kit's eight small faults) got a note: the slow-pointer check of its requirement 4 is not in `render_check.js`.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- The workflow defers a fix that edits files agents read as instructions. The findings on section E of the `design-artifacts` skill were patched all the same: the ticket asks for that text (requirement 8), and this change wrote it. The main run applied the patches itself instead of sending them to the implementing subagent, because a resumed subagent runs in the background, which this run forbids.
- verdicts: 31 findings — high 0, medium 8, low 18, false 5, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` Section E gives no steps for a new or a removed source, and `DS_FIX` cannot help — confirmed at `bundle_check.js:57`, which replaces `"path":"undefined"`; section E now says what to add and what to remove by hand.
    - `[medium]` `[patch]` A source with a hash but no block passes the gate and `bundle_check.js` — the test now also compares the blocks' paths; seen red first.
    - `[low]` `[reject]` A damaged header throws before the hint shows — the test still fails and names the parse error; a better message needs three more guards.
    - `[low]` `[patch]` Four drop checks read only the row, the toast and Push — they are the ticket's checks, taken over as they were; section E no longer claims that the script checks "what each drop does".
    - `[low]` `[patch]` The script's header claims every row of the drop menu, but "Move into this change" and a bookmark's "Move … here" are not checked — the header names the two.
    - `[low]` `[reject]` A check that throws leaves its state to the next ones — true of the scratch checks too; the first `FAIL` line names the cause, and a reset after each check is new machinery.
    - `[low]` `[patch]` "duplicate: a copy without /n" would report a circular structure instead of got and want — it compares a boolean now.
    - `[low]` `[patch]` The skill overstates which components are covered — section E names them and asks for a check of its own where one is missing.
    - `[low]` `[patch]` Nothing notices when checks disappear — section E gives the number, 198 on 2026-12-13, and what a smaller one means.
    - `[low]` `[reject]` Pasting the script again after the run ended and before its report was read starts a new run — that is what pasting it again is for after a fix; the new run gives the same report.
    - `[low]` `[reject]` The stylesheet's cache workaround needs the exact line of `index.html` — the checks read ids, labels and state, which old CSS hardly changes; a guard is not worth it.
    - `[low]` `[patch]` A missing space in `const says =(` — added.
  - Edge Case Hunter
    - `[medium]` `[patch]` A new source: section E and `DS_FIX` leave the gate red — same entry as the Blind Hunter's first row.
    - `[medium]` `[patch]` A removed source: `bundle_check.js` stops on the 404 page — same entry; `bundle_check.js` must not change, so section E says to remove block and hash by hand.
    - `[medium]` `[patch]` A hash without a block — same entry as the Blind Hunter's second row.
    - `[low]` `[reject]` An empty or damaged header — same as the Blind Hunter's.
    - `[low]` `[reject]` A source with a byte order mark gets two different hashes — no source has one (searched), and the fix would change `bundle_check.js`.
    - `[low]` `[reject]` A step that throws skips its cleanup — same as the Blind Hunter's.
    - `[low]` `[reject]` An unread report is lost — same as the Blind Hunter's.
  - Verification Gap
    - `[medium]` `[patch]` The bundle test passes without a block — filed evidence; same entry as the Blind Hunter's second row.
    - `[medium]` `[patch]` Section E explains only a changed source — same entry as the Blind Hunter's first row.
  - Intent Alignment Auditor
    - `[false]` `[reject]` A hash updated without compiling the block stays green — the ticket rules out compiling in the gate, and section E says what the test does not compare.
    - `[low]` `[patch]` The matcher prints at most 25 files — confirmed in `package:matcher`; the reason now lists every file.
    - `[medium]` `[patch]` Section E covers one of the three failures — same entry as the Blind Hunter's first row.
    - `[false]` `[reject]` The gate-plan test reads the step, not the test in it — `test-ui` runs the package's whole `flutter test`, as the auditor says.
    - `[low]` `[patch]` The script's header does not say that components come from the bundle — it does now, and so does section E.
    - `[false]` `[reject]` The checks run in an adapted page — the ticket asks for page-made events, and the other changes only undo what a background pane does.
    - `[low]` `[reject]` Other data than the film's, and only the default theme — the data meets the same condition, and the checks read nothing that depends on the theme.
    - `[false]` `[reject]` The script needs several calls — the tool gives up after 45 s; the skill says so.
    - `[low]` `[patch]` No expected number is recorded — same entry as the Blind Hunter's.
    - `[false]` `[reject]` The diff has no record of a failing run — this plan has it, under Witnesses.

## Design Notes

`render_check.js`:
- One file, pasted into `javascript_tool` as `bundle_check.js` is. Keep it compact: an agent has to send its text. Share the helpers the five files repeat (`is`, `wait`, `marks`, `$`, `$$`).
- Each group runs in a fresh `iframe` of 1600 × 1000 on the preview page, so no group sees what another left behind and the pane's size does not matter. Groups: components with labels (React, the styles and the bundle only), the kit, the drop menu, the kit with data that brings no prefixes. The film's own data file is not needed for that last one: delete `prefix` from every change of `ZK_DATA` after `data.js`.
- The check functions should run in the frame's own realm (its `window`, `document`, `React`, event classes and `Math`), so the scratch checks can stay nearly as they are.
- The pages must load the files as they are on disk now: the preview server sends no cache headers.
- `drop.witness.js`'s `mouse` is replaced by events the page makes itself. The stand-in follows the browser's rule: the events go to the element under the point; entering another element sends out / over with `relatedTarget`, for pointer and mouse events alike; press and release carry the buttons a browser gives them.
- The run stays in the page. A call that cannot finish in about 40 s returns a line that says the checks still run and what to call for the rest; the report comes once, whole.

## Verification

**Commands:**
- `flutter test test/design` in `packages/zanshin_ui` -- expected: pass
- `cargo make --allow-private test-ui-analyze` and `dart format --set-exit-if-changed packages/zanshin_ui` -- expected: no finding, no change
- `cargo test -p xtask`, `cargo clippy -p xtask --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: pass
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- expected: pass
- `node --check .claude/skills/design-artifacts/render_check.js` -- expected: no output, if the file parses as a plain script
- `git status --short _bmad-output/implementation-artifacts/design_system` -- expected: only the deleted list and the readme

**Manual checks:**
- `render_check.js` in the Browser pane as section E says: `render checks: N passed, 0 failed`
- The same with `Menu`'s block in `_ds_bundle.js` losing `prefix`, then `offset`: the `Menu` and card menu checks fail by name; then the block is put back
- One character changed in a `.jsx` on disk: `ds_bundle_test.dart` fails and names the file and the section; then put back

**Checks run (2026-12-13):**
- `flutter test test/design` in `packages/zanshin_ui`: 83 passed. `test-ui-analyze`: 0 findings. `dart format`: no change.
- `cargo test -p xtask`: 54 passed. `cargo clippy -p xtask --all-targets -- -D warnings` and `cargo fmt --all --check`: clean.
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart`: passed.
- `node --check render_check.js`: no output.
- `render_check.js`, its text pasted into `javascript_tool`: `render checks: 198 passed, 0 failed`, after three more calls of `DS_RENDER()`. 198 is the sum of the scratch files' checks (19 + 18 + 103 + 46 + 12).
- `_adherence` and `oxlint` are found only in tickets, plans, the readme's Sync section and `DESIGN-SYSTEM-SYNC.md`.
- `_ds_bundle.js`, `components/`, `ui_kits/` and `pubspec.lock` equal the baseline. The lock needed no change: it has `crypto` 3.0.8 already.
- Not run: the full quality gate (the gate rule above). Not tried: pasting `render_check.js` again while it runs; a flag in the page keeps it from starting twice.

**Witnesses:**
- `ds_bundle_test.dart`, "every component and UI kit source has its hash in the header, and every hash its source": failed once, with `Menu.jsx` changed by one character, a new `ui_kits/desktop/witness.js` and `DropMenu.jsx` moved away. It named `components/menus/Menu.jsx: the header says 154f46788276, the source is 9fd8d53e672e`, `ui_kits/desktop/witness.js: no hash in the header`, `components/menus/DropMenu.jsx: a hash in the header, but no source`, and the skill's section E.
- `gate_plan.rs`, `a_changed_design_system_component_alone_plans_the_bundle_test`: failed with `UI` taken out of the rule (`Steps { steps: ["test-flutter", "test-dart-analyze", "test-dart-format"], … }`).
- `render_check.js`, `Menu`'s block without `prefix`: `components › Menu: prefix and /n` and `kit › other: card menu` failed. Without `offset`: `components › Menu: prefix and /n` and `kit › card menu` failed.
- `render_check.js`, the kit's drop menu no longer told which row the pointer is on, with a `console.error` and an exception in its place: `merge: the row under the pointer is on: got ["Move here"], want ["New merge change"]` and more, `error in the page: logged on the page`, `error in the page: Uncaught Error: thrown on the page`.
- `ds_bundle_test.dart`, "a changed, a new and a removed source are named together", with the review's new cases before the function knew blocks: `at location [1] is 'ui_kits/desktop/new.js: no hash in the header' instead of 'components/a/HashOnly.jsx: no block in the bundle'`.
- `ds_bundle_test.dart`, "every component and UI kit source has its hash and its block, and no other has one" (the first witness's test, renamed), after the review's patches with one character less in `Menu.jsx`: `components/menus/Menu.jsx: the header says 154f46788276, the source is 71a340f06f70`, under the sentence that names section E.

**After the review's patches:**
- `flutter test test/design`: 83 passed. `test-ui-analyze`: 0 findings. `dart format`: no change. `node --check render_check.js`: no output.
- `render_check.js` in the Browser pane: `render checks: 198 passed, 0 failed`. This run took the script's text from a temporary copy on the preview server instead of a paste; the copy is gone.
- `_ds_bundle.js`, `components/` and `ui_kits/` equal the baseline. Rust did not change after the checks above.

## Auto Run Result

Status: built

**Summary:** The gate fails when a source of the design system and the compiled bundle do not match, and the failure names each file and where the fix is described. The render checks of Story 14.56 and its closing run are one script in the `design-artifacts` skill's folder, run by hand in the Browser pane. The adherence list is gone, and the readme says why.

**Files changed:**
- `packages/zanshin_ui/test/design/ds_bundle_test.dart`: new test of the bundle's hashes and blocks against the sources.
- `packages/zanshin_ui/pubspec.yaml`: `crypto` as a dev dependency, for the sha256. It was in the lock already.
- `crates/xtask/src/tasks/gate_plan.rs`: a test that a changed `.jsx` alone plans `test-ui`; the rule's label names the bundle test.
- `.claude/skills/design-artifacts/render_check.js`: the render checks, 198 of them.
- `.claude/skills/design-artifacts/SKILL.md`: section E on the gate test, new and removed sources, and the render checks.
- `_bmad-output/implementation-artifacts/design_system/_adherence.oxlintrc.json`: deleted.
- `_bmad-output/implementation-artifacts/design_system/readme.md`: the Sync entry with the reason.
- The ticket file of Story 14.105: one note.

**Review:** four lenses, 31 findings. Patched: 2 medium entries (a source without a block passed; no steps for a new or removed source) and 8 low ones (all file names in the message, the wording on drops, rows, covered components and the bundle, the expected number, a comparison, a space). Deferred: none. Rejected, 14 findings, each with its reason in the triage log: the damaged header (twice), a throwing check that leaves its state (twice), the unread report (twice), the stylesheet's cache workaround, the byte order mark, the film's data and the theme, and five that are no fault.

**Follow-up review:** not recommended. Two medium entries were patched, which would ask for one, but no unverified risk is left to name: the block check was seen red, and the other is a text.

**Verification:** see Verification above; every targeted check passed. The full gate is the loop's.

**Residual risks:**
- The render checks need a network connection, because React and Babel come from unpkg, and an agent has to send about 35 KB of text to run them.
- From now on a design-system edit that skips the bundle makes the gate red. That is the ticket's purpose.
