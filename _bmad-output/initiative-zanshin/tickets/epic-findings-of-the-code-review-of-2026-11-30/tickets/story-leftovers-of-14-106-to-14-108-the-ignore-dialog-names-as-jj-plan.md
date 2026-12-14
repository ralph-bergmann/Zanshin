---
title: 'Leftovers of 14.106 to 14.108: the ignore dialog, names as jj quotes them, menus without a mouse, Settings after a failure'
type: bugfix # feature | bugfix | refactor | chore
ticket: '111' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-14'
status: built # draft | ready-for-dev | in-progress | in-review | built | done | blocked | dropped
baseline_revision: 'd1cfb121a8d5e362b9d85cfa144840ca1441e1e5' # the commit the work starts from, set before any code change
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
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ignore-dialog.card.html
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      A .gitignore that becomes a link while the ignore dialog is open takes a rule without effect when no matched file is checked: the app reports success, although jj does not read the link.
    evidence: |-
      Repo::ignore writes the rule with write_rule, which follows the link. With an empty untrack list it then only takes a snapshot, so nothing refuses; the rule lands in the link's target. With a checked file jj refuses (PathsNotIgnored), and the rule is taken back. The behaviour is older than this change, and the ticket keeps the backend "as today". Found by reading the code, not reproduced by a test.
    location: >-
      crates/zanshin-jj/src/repo.rs:5236
    severity: medium
    resolved: >-
      2026-12-15 — fixed (plan-14-111-closing-run, commit abb7a4d2): with no matched file checked, a linked .gitignore is
      refused before anything is written. A checked file that stays untracked without the rule is left; see that plan.
  - summary: >-
      More places show a remote bookmark or tag without jj's quotes, so a card's menu shows foo--bar@origin and the Undo item of the same click "foo--bar"@origin.
    evidence: |-
      The name is built as '$name@$remote' in graph_card_menu.dart (792, 940), list_model.dart (553), graph_peek.dart (358), graph_search_index.dart (306) and the inspector's chip (graph_inspector.dart 5432 for Copy, 5518 for the label). jjRemoteRefSymbol gives jj's form. The ticket names only the operation changes and Undo/Redo.
    location: >-
      app/lib/src/features/graph/graph_card_menu.dart:792
    severity: low
---

<intent-contract>

## Intent

**Traces:** R3, R19

**Problem:** Nine small defects are left of the last three stories. The ignore dialog folds a list that nearly fits, offers a linked `.gitignore` that jj does not read, and has no choice for a double extension. Two places show names without jj's quotes, the inspector's file menu and ⌃↩ do not work without a mouse, Settings ends up behind Projects after a failure, and one test fails by chance.

**Approach:** Fix each at its cause with the helpers that exist, each with a test that was red first.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- jj's warning in the toast after Undo of an ignore ("… of those updates were skipped …") stays as it is.
- A menu that does not open from the keyboard today gets no key. ⌃↩ in a text field does what it does today.
- The choice "directly in ‹folder›" stays with the last extension only.
- The app goes on writing `info/exclude` and the global file through a link. A link that appears while the dialog is open is refused by the backend as today (`PathsNotIgnored`, test `a_gitignore_that_is_a_link_is_refused_and_restored` unchanged).
- Wire enums are append-only. Strings go through the ARB file. Comments say why and name no story or ticket.
- Edit files with Edit/Write only: no `sed`, `perl`, `python`, `cat` or heredocs through Bash, and no inline scripts. Run every command synchronously, never in the background. Never edit git config, never push, never ask. Make no git commit: the parent run commits.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Lower the coverage baseline or add an `exclude_prefix`.
- Publish the design system to claude.ai: only the files in the repo change.
- A new refusal in the backend for a linked `.gitignore`, a rewrite of the menus, or a new key binding in Dart.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19-1 | Height | 2 new + 2 committed files (156 high) | Groups start unfolded; one file more: folded | — |
| R19-2a | Linked `.gitignore` | Project's and subfolder's `.gitignore` are links, `info/exclude` is a link | First two are not offered, the third is, and gets the rule through the link | — |
| R19-2b | Project's is a link | Another place fits the choice | That place is preselected, in the dialog's order | — |
| R19-2c | No place left | `targets` is empty | Toast "No ignore file can take the rule", no dialog | Warn tone |
| R19-3 | Operation changes | `foo--bar` remote `origin`, local `foo--bar`, `main` | `"foo--bar"@origin:`, `"foo--bar":`, `main@origin:` | — |
| R19-4 | Undo/Redo menu | Track or untrack of `foo--bar`, `main` (bookmark, tag) | `"foo--bar"@origin`, `main@origin` | — |
| R19-5 | VoiceOver | "Show menu" on a file row, also one that is not current | That row's menu opens below it | No files service: no action |
| R19-6a | Context-menu key | AppKit's `contextMenuKeyDown:` while Flutter's view has the keyboard | Flutter gets key 0x6E down and up, without modifiers | A held key: once |
| R19-6b | In a text field | The same while a text view is first responder | Not handed to Flutter; the command goes on as today | — |
| R3-8 | Two failures | "Open config file" in the first, Cancel or OK in the last | Settings asked to the front after the last dialog is gone, config file opened once | A later, unrelated failure does not raise Settings |
| R19-9 | Two extensions | `model_1.g.dart`, `jquery.min.js`, `archive.tar.gz` | Choice directly after the last extension's, rule `*.g.dart` etc. | — |
| R19-9 | No second one | `main.dart`, `Makefile`, `.env`, `.env.local`, `notes.1.2.txt`, `a..gz` | No such choice | — |

</intent-contract>

## Code Map

Paths are relative to the project root. `graph/` = `app/lib/src/features/graph/`.

- `graph/ignore_dialog.dart` -- `_Files._maxHeight = 150` (~467) and its doc comment (~462); `_What._label` (~229) builds each choice's label (`strings.ignoreKind`, `ignoreKindBelow`, `ignoreKindHere`).
- `graph/ignore_flow.dart` -- `IgnoreFlow.open` (59); `IgnoreDialogModel` constructor: `_placeFor(options, _choice) ?? IgnorePlace.project` names a place that may no longer be offered. `_placeFor` already takes the next place that fits. The dialog's order of choices is `IgnoreChoice.values` of the Dart enum.
- `graph/graph_toasts.dart` -- `refusalToast` (250): the pattern for a warn toast (`ShellToastEntry` + `ZsToast`, `identifier: 'graph-toast'`).
- `graph/graph_layout.dart:261-267` -- `jjRefSymbol`, `jjRemoteRefSymbol`: reuse.
- `app/lib/l10n/app_en.arb` -- the `ignore…` strings from 1903 on; `cardShowMenu` (409), whose description lists its uses. After a change: `flutter gen-l10n` in `app/`.
- `app/test/features/graph/ignore_dialog_test.dart` -- table test "the groups start unfolded up to the height of the list, and folded from the next size on" (~659; `(2,2,compact)` is false today); "a first read that fails is a toast, and no dialog opens" (~991) is the pattern for the toast; choices are tapped with `_id('ignore-what-<name>')`.
- `crates/zanshin-jj/src/ignore.rs` -- `IgnoreChoice` (42, append only), `targets()` (137, also used by `target()` → `ignore_matches` and `write_rule`), `extension()` (192), `compose()` (199), the choice loop in `ignore_options` (251).
- `crates/zanshin-jj/tests/it/ignore.rs` -- `targets(&mut repo, path)` helper; `a_choice_that_does_not_fit_is_left_out` (already has `a.tar.gz`); `an_extension_with_pattern_characters_is_escaped_too`; `a_link_is_kept_and_its_target_written`; line 686 the refusal that stays.
- `crates/zanshin-jj/tests/it/api_stability.rs:1261-1279`, `crates/zanshin-ffi/tests/it/ignore_ffi.rs:109-129`, `packages/zanshin_core/test/worker/ignore_test.dart:46-58` -- name every choice.
- `schemas/envelope.fbs:3149` (enum) and ~3165 (docs), `crates/zanshin-ffi/src/ignore.rs` (`wire_choice`), `packages/zanshin_core/lib/src/ffi/ignore.dart` (Dart enum and its mapping), `crates/zanshin-jj/src/repo.rs` ~5160 (docs of `ignore_options`), `docs/ffi-abi.md:2064`.
- `app/lib/src/features/undo_timeline/operation_changes_model.dart` -- headings `'${ref.name}:'` (991), `'${ref.name}@${ref.remote}:'` (1015), and `'Changed working copy ${wc.workspace}@:'` (879): jj 0.48 writes all three with `as_symbol()` (`cli/src/commands/operation/diff.rs:416,456,493`). Test: `app/test/features/undo_timeline/operation_changes_model_test.dart:1232`.
- `app/lib/src/app/menu/app_menu_model.dart` -- `_refOrOperationName` (184–214), four `'$name@$remote'`. Test: `app/test/app/menu/app_menu_model_test.dart`.
- `graph/graph_inspector.dart` -- `_MenuTabStop` (5463) shows how "Show menu" is offered; `_ChangesController._menuKey` (6038) scrolls the row into view and opens its menu below it through `openMenu` (5950); `_ChangesRows` (6656) builds each row in a `GestureDetector`. Tests: `app/test/features/graph/graph_inspector_test.dart` 9525–9690 (the keyboard's menu of the file list), helper `_menuFromKeyboardAndVoiceOver` (11062) reads and runs the semantics action.
- `app/macos/Runner/WindowingBootstrap.swift`, `AppDelegate.swift` -- windows come from the Flutter engine; every content view controller is a `FlutterViewController`. `app/macos/RunnerTests/RunnerTests.swift` holds all XCTests.
- `app/lib/src/features/projects/projects_window.dart` -- `_note` (782), `_showNextFailure` (813), `_failureClosed` (888), `_openBrokenFile` (902). `AppWindowActions.openSettings()` without a target brings Settings forward on its last page. Tests: `app/test/features/projects/projects_window_test.dart` 1190, 1245, 1289, 1338, 1938 (stay green); `rig.session.reportFailedOpen`, `rig.pressFailure`, `rig.actions` (`app/test/helpers/fake_window_actions.dart`).
- `app/test/features/projects/projects_window_test.dart:3632` -- "New group… chosen by keyboard during a search…" types `top`; the temp folder `projects_window_test` + `op…` matches too, because the search reads the path.
- `app/widgetbook/folders/graph.dart` ~506-513, 3405-3425 -- the catalogue's ignore options.
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/controls/ConfirmDialog.prompt.md` lines 72 (choices) and 75 (150 high), `ignore-dialog.card.html` lines 22, 57-58, 66-72, `readme.md:153` (the sync log's latest entry on this dialog). Checks: `packages/zanshin_ui/test/design/`, `app/test/widgetbook/ds_manifest_parity_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/src/ignore.rs`, `tests/it/ignore.rs`, `tests/it/api_stability.rs` -- item 2: `ignore_options` leaves out a project or folder `.gitignore` that is a symbolic link (not in `targets()`, see Design Notes); item 9: the appended choice `DoubleExtension`, offered directly after `Extension` -- jj skips a linked `.gitignore`; generated files need their own rule.
- [x] `schemas/envelope.fbs`, `crates/zanshin-ffi/src/ignore.rs`, its test, `docs/ffi-abi.md`, the generated files (`cargo make codegen`) -- carry the choice and say that a linked `.gitignore` is not offered.
- [x] `packages/zanshin_core/lib/src/ffi/ignore.dart`, `test/worker/ignore_test.dart` -- `doubleExtension` between `extension` and `extensionHere`.
- [x] `graph/ignore_flow.dart`, `graph/ignore_dialog.dart`, `app/lib/l10n/` , `ignore_dialog_test.dart`, `app/widgetbook/folders/graph.dart` -- items 1, 2, 9: height 160, first offered place as fallback, the toast, the label.
- [x] `operation_changes_model.dart` and test -- item 3, with the workspace name quoted as jj does.
- [x] `app_menu_model.dart` and test -- item 4.
- [x] `graph/graph_inspector.dart`, `app_en.arb` (description of `cardShowMenu`) and test -- item 5, for the list's file and folder rows.
- [x] `app/macos/Runner/AppDelegate.swift`, `RunnerTests.swift` -- item 6.
- [x] `projects_window_test.dart` -- item 7: search `code/top`; run the test once with a temp folder whose name holds "top".
- [x] `projects_window.dart` and test -- item 8.
- [x] Design system files -- 160 instead of 150, the new choice, "a linked `.gitignore` is not offered" and the toast, one line in `readme.md`'s sync log; the mock's fit rule follows.

**Acceptance Criteria:**
- R19: WHEN the dialog's two groups need 156, the system shall show them unfolded without scrolling.
- R19: IF no ignore file can take the rule, THEN the system shall show the toast and open no dialog.
- R19: WHEN the user runs VoiceOver's "Show menu" on an inspector file row, the system shall open that row's menu.
- R19: WHEN AppKit reports the context-menu key while Flutter's view has the keyboard, the system shall hand Flutter the context-menu key, which opens the menu on graph cards, bookmark and tag rows, the inspector's chips and its file list.
- R19: WHEN the user picks "All *.g.dart files anywhere" and confirms, the system shall write `*.g.dart`; in a folder's own `.gitignore` the choice shall read "All *.g.dart files in ‹folder› and below".
- R3: WHEN the last failure's dialog closes after "Open config file" in an earlier one, the system shall bring Settings to the front, whichever button closed it.
- The Projects window's tests shall pass whatever their temp folder is called.

## Implementation Notes

**Decisions**

- Item 8: Settings comes back to the front only when OK, Cancel or Esc closed the last dialog. A last dialog that goes because its project opened asks for nothing: Settings would cover the project that just opened.
- Item 6: when the focused widget has no menu, the handed-on key goes the way of any key Flutter does not use, as on a keyboard with a real context-menu key. Not tried in the running app.
- Design system: the ignore dialog's card grew from 1320 to 1400, because its 2 + 2 files unfold now. The viewport changed in the card and in `_ds_manifest.json`. The manifest's subtitle for this card was already older than the card's; it is unchanged. `FileRow.prompt.md` also names VoiceOver's "Show menu".
- The catalogue shows the new choice in the existing use case "New files" (`out.min.log`).

**Checks** (the full gate did not run, per the gate rule)

- `cargo test -p zanshin-jj --lib ignore` 7 passed; `--test it ignore::` 33 passed; `--test it api_stability::` 49 passed; `cargo test -p zanshin-ffi --test it ignore_ffi::` 5 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` and `cargo fmt --all --check` clean.
- `cargo make codegen` twice: the second run changed nothing. `flutter gen-l10n` again: no change.
- `cargo make test-core test/worker/ignore_test.dart` 6 passed; `test-core-analyze` 0 findings.
- `cargo make test-app`: the six touched test files 940 passed; `test/l10n test/widgetbook test/architecture test/change_id_guard_test.dart` 697 passed; `test/features/graph` 1955 passed.
- `test-dart-analyze` 0 findings; `dart format --set-exit-if-changed` on the touched Dart files clean.
- `cargo make --allow-private test-runner` 59 passed.
- `flutter test test/design` in `packages/zanshin_ui` 83 passed.
- The parity oracle did not run in full: no jj verb changed.
- Looked at: the catalogue's ignore dialog with the new choice and with 2 + 2 files (rendered by the smoke test), and the design system's card in Chrome.
- Open, for after the loop: ⌃↩ on a card and a file row, VoiceOver, and the window order in the running app.

**Witnesses** (test: the failure seen without the change)

- `a_file_with_two_extensions_gets_a_choice_for_both_after_the_last_ones`: `left` had no `(DoubleExtension, "*.g.dart")`.
- `jj_ignores_only_the_files_with_both_extensions`: panicked at `.expect("offered")`.
- `an_extension_with_pattern_characters_is_escaped_too`: `left: 2, right: 3`.
- `a_gitignore_that_is_a_link_is_not_offered`: `left: [Project, Folder, InfoExclude, Global] right: [Project, InfoExclude, Global]`.
- `the options cross with every place and choice` (zanshin_core): `Member not found: 'doubleExtension'`.
- `the groups start unfolded up to the height of the list, and folded from the next size on`: `Expected: Set:[true] Actual: Set:[false]`.
- `a generated file is ignored by its two extensions; a hand-written one stays`: `did not find a value matching 'All *.g.dart files anywhere'`.
- `a name no rule fits starts with a pattern for the first ignore file that is offered`: `Found 0 widgets with text "Holds in this repository only."`.
- `no ignore file can take the rule: a warn toast says so, and no dialog opens`: `Found 1 widget with type "ZsConfirmDialog"`.
- `a name jj would not read back as one symbol is quoted in the headings, as jj prints it`: `Found 0 widgets with text "Changed working copy "my ws"@:"`.
- `Undo and Redo quote a remote bookmark or tag as jj prints it`: `Expected: 'Track "foo--bar"@origin' Actual: 'Track foo--bar@origin'`.
- `VoiceOver's Show menu opens the menu of its own row below it, also while another row is current`: `Expected: not null Actual: <null> VoiceOver offers no "Show menu"`.
- `without the files service VoiceOver offers no menu on a file row` (with the condition taken back): `Expected: null Actual: <0>`.
- `testTheContextMenuKeyReachesFlutterAsThatKeyWithoutModifiersAndOnceWhileHeld`: `("[]") is not equal to ("["down 6e 0", "up 6e 0"]")`; with the repeat check taken back, both keys came twice.
- `testTheContextMenuKeyInATextFieldGoesOnToAppKit` (with the text-view check taken back): `("["down 6e 0", "up 6e 0"]") is not equal to ("[]")`.
- `New group… chosen by keyboard during a search keeps focus in the new field`, temp folder `projects_window_testop…`: red with `top` (`Actual: 'projects row group:g1'`), green with `code/top`.
- `Cancel in the last dialog brings Settings back to the front, once; a later failure does not`, and the same for `OK`: `Expected: [null] Actual: []`.
- `Open config file in an earlier dialog: the last one brings Settings to the front after the open is reported`: `Expected: [SettingsTarget.userConfigFile, null] Actual: [SettingsTarget.userConfigFile]`.
- `a last dialog that goes because its project opened leaves Settings where it is` (with each of the two guards taken back): `Expected: empty Actual: [null]`.

Not seen failing for the behaviour itself:

- `a .gitignore that is a link is not offered, and the next place takes the rule, through a link too` (app, real worker) failed first because of its own wrong path. The Rust test above is the witness.
- `ignore_ffi`: without the new arm in `wire_choice` the crate does not compile.

**After the review (parent run)**

- The patches of the review pass were applied in the main session: continuing the implementation subagent would have run it in the background, which this run forbids.
- `a_gitignore_that_is_a_link_is_not_offered` also links the global file now. Without `IgnorePlace::Global` in the exemption: `left: [Project, InfoExclude] right: [Project, InfoExclude, Global]`. New: `a_linked_global_file_is_kept_and_its_target_written`; it guards behaviour that was already right, so it was not seen failing.
- All commands of "Verification" ran again before the review, with the same results: app tests 1602 passed, runner XCTests passed.
- After the patches: `ignore::` 34, ignore lib tests 7, `ignore_ffi::` 5 passed; clippy and `cargo fmt` clean; `cargo make codegen` changes nothing; `cargo make test-app` for the ignore dialog, the Projects window and `test/l10n` 363 passed; `ds_manifest_parity_test` passed; `test/design` 83 passed; `test-dart-analyze` 0 findings; `dart format` clean. No Swift file changed after the runner's tests.

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 36 findings — high 0, medium 3, low 19, false 13, maybe-false 1
- findings:
  - Blind Hunter
    - `[medium]` `[defer]` a late link is not refused when no file is checked, and the new comment says it is — real: with an empty `untrack`, `Repo::ignore` only snapshots. Older than this change, and the ticket keeps the backend "as today". The comment now says which refusal it means.
    - `[false]` `[reject]` a linked `.gitignore` leaves the dialog without a word — the ticket asks for exactly that: not offered, the next place preselected; the note under "Add to" says where the rule holds.
    - `[low]` `[patch]` the toast's ARB description says "missing or a link" — a missing file is offered. Description and test comment corrected, strings regenerated.
    - `[false]` `[reject]` the toast names no cause — the ticket fixes its words.
    - `[false]` `[reject]` `John.Smith.txt` gets the choice — Ralph's rule: the first of the two starts with a letter, nothing else.
    - `[false]` `[reject]` the label splits the name again and could throw on `dot - 1` — the choice exists only when Rust found both dots, so `dot` is above 0; the one-extension label works the same way.
    - `[low]` `[patch]` "two headings with two files each fit" holds in Compact only — the doc comment, `ConfirmDialog.prompt.md` and `readme.md` now say so. The ticket fixes 160.
    - `[low]` `[reject]` Settings opens again when the user closed it before the last OK — real, but rare, and the ticket wants Settings in front then; a check needs a new window query.
    - `[false]` `[reject]` Forget, Rename and Move show local names raw — the ticket wants the menu to say what the toast says, and the toast shows them raw.
    - `[low]` `[defer]` remote names are raw in the card menu, peek, search, the bookmark list and the inspector's chip — real and older than this change.
    - `[maybe-false]` `[reject]` ⌃↩ without a menu under the focus may beep — the engine does hand an unused key to the window; a press in the running app would settle it. At worst it is the sound the Mac makes for any unused key.
    - `[false]` `[reject]` the override in an extension is undefined once the engine has the method — a category method replaces the class's own one; only two categories would compete.
    - `[low]` `[patch]` "both say in build/ and below" leaves out the choice for the name — the text now says every choice with "anywhere".
    - `[low]` `[patch]` `FileRow.prompt.md` does not name ⌃↩, and neither file names macOS 15 — added. The manifest's one-value change was left out of the review diff because its single line is too long to read; it was checked apart.
  - Edge Case Hunter
    - `[low]` `[reject]` after a save in Settings opened the repaired project, OK in a remaining dialog raises Settings over it — the ticket's sentence asks for Settings in front then; it needs a trip to Settings and back with a dialog up.
    - `[low]` `[reject]` Settings opens again after the user closed it — as above.
    - `[low]` `[reject]` an offer that waits behind the last failure gets covered by Settings — offers come before failures, so it needs a second drop of folders at the right moment; tracking offers too adds state.
    - `[low]` `[patch]` 2 + 2 files do not fit in Balanced and Comfy — same fix as the Compact finding.
    - `[low]` `[reject]` a `.gitignore` that is a folder is still offered — real and older than this change; the confirm fails with a readable error. The ticket is about links.
    - `[low]` `[defer]` raw remote names in more places — same entry as above.
  - Verification Gap
    - `[medium]` `[patch]` no test has a global file that is a link — the Rust test now links it (seen failing without the exemption), and a new test writes a rule through it.
    - `[medium]` `[defer]` a late link is not refused when no file is checked — same entry as above.
    - `[low]` `[patch]` the search test for `zzz` can also match the temp folder's name — it searches for `code/zzz` now.
  - Intent Alignment
    - `[false]` `[reject]` Settings stays where it is when the last dialog goes because its project opened — the ticket speaks of a button that closed the dialog.
    - `[false]` `[reject]` ⌃↩ does nothing on macOS 12 to 14 — the Mac has no context-menu key there.
    - `[low]` `[patch]` 2 + 2 files start folded in Comfy — same fix as the Compact finding.
    - `[false]` `[reject]` the workspace heading and the folder rows go beyond the ticket's words — jj quotes the workspace too, and folder rows have the same menu; no harm named.
    - `[low]` `[reject]` the toast is tested with a faked empty answer — the Rust test shows that links leave the list; the empty list is the same filter's result.
    - `[low]` `[reject]` the heading test has no tags and compares with literals — tags use the same two widgets, and the literals are the ticket's.
    - `[false]` `[reject]` the menu test runs Undo only — Redo is the same case of the same switch.
    - `[low]` `[reject]` no test goes from AppKit through the engine to Flutter — the ticket splits the check this way; the engine's key map and its modifier sync were read, and the press itself is on the list for the running app.
    - `[false]` `[reject]` an `NSTextView` stands in for Flutter's text input — Flutter's is a subclass of it, which is what the code asks for.
    - `[false]` `[reject]` the Settings test counts calls on a fake — the ticket's check asks for that; the order is checked in the running app.
    - `[low]` `[reject]` no name with a non-ASCII letter is tested — `char::is_alphabetic` decides it; not worth a case.
    - `[false]` `[reject]` `_ds_manifest.json` is missing in the diff — left out on purpose, see above.
    - `[low]` `[patch]` only the readme names ⌃↩ — same fix as for `FileRow.prompt.md`.

## Design Notes

- **Linked `.gitignore`:** filter in `ignore_options` only. `target()` must still find the place, so a link that appears while the dialog is open ends in today's refusal. Use `is_symlink()`: a dangling link is one too.
- **Two extensions:** take the last extension off and ask `extension()` again for what is left; the first character after that dot must be a letter (`char::is_alphabetic`). `.env.local` leaves `.env`, `a..gz` leaves `a.`: both have none.
- **Item 6:** an `extension FlutterViewController` overrides `contextMenuKeyDown(_:)` (`@available(macOS 15.0, *)`; before macOS 15 the key does not exist). A probe on macOS 27.2 showed that AppKit sends the command to the key window's first responder, from where it reaches the view controller, also from a text view inside it. So: first responder is an `NSTextView` (Flutter's text input is one) → `super`; a repeat → nothing; else hand the controller `keyDown` and `keyUp` with key code 0x6E and empty modifier flags. Empty flags matter: the engine then releases ⌃ for the framework, and `SingleActivator(contextMenu)` accepts only without modifiers. Key code 0x6E is `contextMenu` in the engine's key map. The test sends the command through the window's first responder to a `FlutterViewController` subclass that records its keys, with its view loaded but its window never shown, so no second engine runs.
- **Item 5:** the keyboard's and VoiceOver's way to the menu share one method taken out of `_menuKey`. The action sits on the node that carries the row's label.
- **Item 8:** keep opening Settings at once, then remember that a later dialog covered it while failures wait. When the queue empties through another button, ask for Settings once more as the last step, and forget it. A failure noted into an empty queue starts without that memory.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it ignore::`, `… api_stability::`, `cargo test -p zanshin-jj --lib ignore`, `cargo test -p zanshin-ffi --test it ignore_ffi::` -- pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- clean
- `cargo make codegen` twice -- the second run changes nothing
- `cargo make test-core test/worker/ignore_test.dart`, `cargo make --allow-private test-core-analyze` -- pass
- `cargo make test-app <path>` for each touched test file, `test/l10n` and `test/widgetbook` -- pass
- `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed` for the touched Dart files -- clean
- `cargo make --allow-private test-runner` -- the runner's XCTests pass
- `flutter test test/design` in `packages/zanshin_ui` -- the design system's checks pass

**Manual checks (if no CLI):**
- Look at the ignore dialog in the catalogue (or a rendered test image) with the new choice and with 2 + 2 files. ⌃↩ on a card and a file row, VoiceOver and the window order are checked in the running app after the loop.

## Auto Run Result

Status: built

**What changed:** all nine items of the ticket.

- `crates/zanshin-jj/src/ignore.rs`, `repo.rs` (docs): a linked `.gitignore` is not offered; the choice `DoubleExtension`.
- `schemas/envelope.fbs`, `crates/zanshin-ffi/`, `packages/zanshin_core/lib/src/ffi/`, `docs/ffi-abi.md`: the choice crosses to Dart.
- `app/lib/src/features/graph/ignore_flow.dart`, `ignore_dialog.dart`, `graph_toasts.dart`, `app/lib/l10n/`: the list is at most 160 high, the first place left is preselected, the toast, the new label.
- `app/lib/src/features/undo_timeline/operation_changes_model.dart`, `app/lib/src/app/menu/app_menu_model.dart`: names in jj's quotes, the workspace's too.
- `app/lib/src/features/graph/graph_inspector.dart`: VoiceOver's "Show menu" on file and folder rows.
- `app/macos/Runner/AppDelegate.swift`: AppKit's command for the context-menu key reaches Flutter as that key.
- `app/lib/src/features/projects/projects_window.dart`: Settings comes back to the front after the last failure's dialog.
- `app/widgetbook/folders/graph.dart` and the design system's files in the repo.
- Tests beside each, and two searches in the Projects window's tests that no temp folder's name can match.

**Review:** 36 findings from four lenses. Patched: 1 medium (a test for a linked global ignore file) and 5 low (wording in four texts, one search test). Deferred: 2 (see `deferred:`). Rejected: every other one, with its reason in "Review Triage Log".

**Follow-up review:** not recommended. One medium patch, in tests only; no high one.

**Verification:** every command of "Verification" passed; the numbers are under "Checks" and "After the review". The full gate did not run, as the gate rule says.

**Residual risks**

- ⌃↩ in the running app is not tried: the tests cover AppKit's command up to the key and the menus from the key on, but not the press itself. With no menu under the focus the Mac may beep.
- Also open for the running app: VoiceOver on a file row, and the order of the windows after item 8.
