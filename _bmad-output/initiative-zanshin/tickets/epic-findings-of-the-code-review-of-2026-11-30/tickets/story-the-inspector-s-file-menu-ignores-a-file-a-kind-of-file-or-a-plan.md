---
title: "The inspector's file menu ignores a file, a kind of file or a folder [feature] [UI]"
type: feature
ticket: 108
created: '2026-12-14'
status: built
baseline_revision: '38a6bd1b6deed04d86f99b4b47d199c3ee20d301'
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
  - _bmad-output/implementation-artifacts/design/Ignore Study.html
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      In the design system, the open list of a MenuButton or a SplitButton inside a dialog does not close on a click
      beside it in that dialog.
    evidence: |-
      Both listen for mousedown on the document in the bubble phase, and Dialog and ConfirmDialog stop the press before
      it gets there. Select.jsx had the same defect; this story moved its listener to the capture phase. Found by
      reading, not by a run. Design system only, the app's kit is not affected.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/actions/MenuButton.jsx:34, SplitButton.jsx:25
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-108-closing-run, commit b31dbd62): a click beside the open list closes it, the dialog
      stays open.
  - summary: >-
      The menu of a row in the inspector's file list does not open from the keyboard, so "Ignore…" needs a mouse.
    evidence: |-
      The inspector's chips open their menu with the context-menu key and with Shift+F10. The key handler of the file
      list has neither key. The gap is older than this story: "Reveal in Finder" and "Copy relative path" have it too.
      Found by reading, not by a run.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:5958 (the file list's onKey), 5474 (the shortcuts the chips have)
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-108-closing-run, commit b31dbd62): the context-menu key and Shift+F10 open the menu of
      the current row, for files and folders.
---

<intent-contract>

## Intent

**Traces:** REQ-01 to REQ-32 (local to Story 14.108; the story covers no requirement of the epic)

**Problem:** To ignore a file, Ralph edits an ignore file by hand, and in jj that is not enough: jj tracks new files by
itself, and a tracked file stays tracked when a rule matches it.

**Approach:** "Ignore…" in the menu of a file or folder in `@`'s file list opens a dialog (variant A of the Ignore Study)
that composes one rule, shows which tracked files it matches, and on "Ignore" writes the rule and runs
`jj file untrack` on the files the user checked.

Terms: the **rule** is the one line the dialog writes. A **matched file** is a tracked file in `@` that the rule matches,
also one that is unchanged. It is **committed** when a parent of `@` has it, else **new**.

## Boundaries & Constraints

**Always:**
- The rule's effect is what jj makes of it: which files match and whether a file is ignored comes from the reader of
  ignore files that jj's snapshot uses (`GitIgnoreFile`), not from a matcher of our own.
- `jj file untrack` behaves as today, also its refusals and warnings.
- The dialog offers all ways and decides nothing for the user. A refused call leaves the ignore file byte for byte as it was.
- Every user-facing text goes through ARB; jj's own words stay verbatim literals with `// l10n-ignore:`.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour
gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then
make the change. Where a test comes after its change, take the change back for one run of that test and put
it back. The test runs at the level of the defect: a widget test taps or types into the control and reads
the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with
arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in
for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests
under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no
behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- An editor for ignore files; removing rules; `!` rules other than typed as a pattern; jj's `snapshot.auto-track`;
  `info/exclude` per worktree.
- Publishing the design system to claude.ai (Ralph's, after the loop). Story or epic ids in code comments.
- Editing files with sed, perl, python or heredocs; inline scripts. Editing generated files by hand.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
`cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This
overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this
run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or
`--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run
`--test it <module>::` to select one former test file) for every touched crate and its dependents'
affected tests, `cargo clippy -p <crate>
--all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema
changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a
jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each
touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for
`packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test
that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for
`app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on
every finding.
Coverage is not measured here: still add the tests a new or changed line needs. Record every
check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01, 02 | Menu row | File row and folder row in `@`; the same in another change; a diff line's menu | Row "Ignore…" for the first two only | — |
| REQ-03, 05 | Choices for a file | `build/out.log` | This file `/build/out.log`; name `out.log`; extension `*.log`; extension here `/build/*.log`; folder `/build/`; pattern | — |
| REQ-05 | Nothing that does not fit | `Makefile` in the root | This file, name, pattern. No extension for `Makefile`, `.env` or `a.`; no folder in the root; no place "in ‹folder›/" in the root | A name with a line feed or a trailing carriage return offers only what can be written as one line |
| REQ-04 | Choices for a folder | `a/b` | Folder `/a/b/`, pattern | — |
| REQ-06 | Place "in ‹folder›/" | `build/out.log` | `/out.log`, `out.log`, `*.log`, `/*.log` in `build/.gitignore`; not offered while "the folder" is chosen | Picking "the folder" there moves the place to the project |
| REQ-06–08 | Paths | Colocated, not colocated, `core.excludesFile` set and not | `.git/info/exclude`, `.jj/repo/store/git/info/exclude`, the configured file, else `$XDG_CONFIG_HOME/git/ignore`, else `~/.config/git/ignore` | No global path or no Git backend: that place is not offered |
| REQ-12 | Escaping | `a[1].txt`, `*.txt`, `#x`, `!x`, a trailing space, `a\b` | jj ignores only that file | — |
| REQ-13 | Matched files | `*.log`; a new, a changed and an unchanged committed file | All three, grouped | A read that fails shows jj's text; "Ignore" is off |
| REQ-16 | At the start | Opened on a new file, a committed file, a folder | New files and what was clicked (a folder: every file in it) checked, other committed files not | — |
| REQ-20–22 | Confirm | One of two committed files checked; none checked | `@` deletes only that one, both stay on disk; only the rule is written | — |
| REQ-23–26 | Writing | Line exists; no file or folder; CRLF; no last line break; symbolic link | Not written twice; created; its line endings; rest byte for byte; target written, link kept | — |
| REQ-27, 28 | Refused | A later `!` rule; a read-only file; a symlinked `.gitignore` (jj does not read one) | File as before (a created file and folder gone again); dialog stays open with jj's message and hints | If someone changed the file since, leave it and say so |
| REQ-28 | Blank or multi-line rule | Empty or only spaces | "Ignore" is off | The backend refuses it as `jj.invalid_input` |
| REQ-29–31 | Toasts | Two files untracked, then Undo | "Ignored ‹rule› · stopped tracking 2 files" with Undo; then "Tracked again. The rule ‹rule› stays." | No file untracked: no Undo |

</intent-contract>

## Code Map

Backend (`crates/zanshin-jj`, `crates/zanshin-ffi`, `schemas`):
- `crates/zanshin-jj/src/wc_ops.rs` -- `excludes_file_path` (261, private) and `base_ignores` (293) know the two paths but return only the chain; `parse_paths` (390), `file_untrack` (562, always writes an operation, refuses an empty list, paths are prefixes), `PathsNotIgnored` (527).
- `crates/zanshin-jj/src/repo.rs` -- `with_verb` (627), `with_checked_verb` (641, refuses before the snapshot), `file_untrack` (5150); `log_defaults` and `commit_contents` (1408) are the reads without a snapshot. `snapshot::reload_head` loads the head.
- `crates/zanshin-jj/src/status.rs` -- `@` and its parents' tree; here each parent counts on its own. `file.rs:380` iterates a tree's entries.
- `GitIgnoreFile` (`jj_lib::gitignore`): `empty().chain(prefix, path, line)`, `matches_file`, `matches_dir`. It checks no parent folder: a file is matched when the file or one of its folders is.
- `crates/zanshin-jj/src/mutate.rs` -- `no_op_result`, `MutateError::invalid`, `Backend`.
- `crates/zanshin-ffi/src/file_ops.rs` (365 extern, 47 request, 76 reader, 240 builder) is the verb to copy; `file.rs:389` and `commit_contents.rs:178` the reads. `schemas/envelope.fbs`: append only to `RequestKind` and `Payload`.
- `crates/zanshin-ffi/tests/it/ffi_abi_doc_sync.rs` -- `EXPECTED_EXPORTS`, rows in `docs/ffi-abi.md` (counts in prose too), `docs/rust-error-codes.md`. `snapshot_ffi.rs` and zanshin-jj's `api_stability.rs` keep hand-written lists.
- Tests to copy: `crates/zanshin-jj/tests/it/file_track_untrack.rs` (`pin_env`, `git_fx`, `colocated_fx`, `untrack_fx`; `own_process!` when the environment changes).

Bridge (`packages/zanshin_core/lib/src`): `ffi/file_ops.dart`, `worker/worker_command.dart` (`FileUntrackCommand` 1989), `worker/zanshin_worker.dart` (3358, `_repoFile` ~4224, 4973), `worker/repo_handle.dart` (2995), exports in `lib/zanshin_core.dart:50` (`UntrackResult` is not exported). Tests in `test/ffi/file_ops_test.dart`, `test/worker/file_ops_test.dart`.

App (`app/lib/src/features`):
- `graph/graph_inspector.dart` -- `inspectorPathMenu` (3185), its caller `_ChangesList` (6546); `InspectorViewModel` has no repository handle.
- `bookmarks/ref_delete_sheet.dart` -- a `ZsConfirmDialog` with a radio group whose labels are spans (raw `RadioGroup` + `ZsRadio`). `graph/unsaved_drafts_question_host.dart` -- the simplest sheet host; hosts mount in `home/project_graph_host.dart` `_Graph`.
- `home/project_scope.dart` -- providers; a new one needs `main.inject.dart` and `app/test/helpers/test_component.inject.dart` generated again. Closures over the handle (`tagUnsigned`, 183) are how a view reads it.
- `graph/graph_actions.dart` -- sealed `GraphAction`, `RepoGraphActions.run` (1089), `_split` (1025) shows how a nested result carries its warnings. Exhaustive switches also in `graph_toasts.dart:454` and `app/menu/app_menu_model.dart` `actionName` (its helper `_refOrOperationName` throws at run time).
- `graph/graph_toasts.dart` -- `_refusalEntry` (250) suppresses toasts of refusals shown elsewhere; `_successEntry` (306) says "Nothing changed." when no operation was written; `opVerb` (698) words an undo.
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- width fixed at 420 (58), a null `onConfirm` does not look disabled (300); `app_windows.dart:597` caps the window at 420 x 740. `zs_select.dart` draws its list in the nearest overlay. `zs_checkbox.dart` has `tristate`.
- Tests: `app/test/features/graph/graph_inspector_test.dart` (group at 9231, `pump` 545, `_Actions` 10633), `graph_toasts_test.dart`, `graph_real_repo_test.dart:530` (a real worker with the inspector), `packages/zanshin_ui/test/controls/zs_select_test.dart`.

Design system (`DS` = `_bmad-output/implementation-artifacts/design_system`): `DS/components/forms/Select.jsx:47-61` listens in the bubble phase, `ConfirmDialog.jsx:37` and `Dialog.jsx:40` stop the press; `ImmutablePage.jsx:65` shows the capture phase. `DS/_ds_bundle.js` is renewed with `bundle_check.js` (SKILL.md section E). A card needs its line in `DS/_ds_manifest.json`. `DS/components/menus/ref-sheets.card.html` is the card to copy, `DS/ui_kits/desktop/inspector.jsx:204` and `DS/components/content/FileRow.prompt.md:18` list the file menu's rows.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/src/wc_ops.rs` -- give the two paths (excludes file, `info/exclude`) one function that `base_ignores` and the new module use -- the place shown is the file jj reads.
- [x] `crates/zanshin-jj/src/ignore.rs`, `lib.rs`, `repo.rs` -- new module with `Repo::ignore_options(path, folder)` (places with the path to show; the rule of every fitting choice at every place), `Repo::ignore_matches(path, place, rule)` (path, committed), both without a snapshot, and `Repo::ignore(path, place, rule, untrack)` (append, then `file_untrack` or, with nothing to untrack, only the snapshot and a no-op result; any error takes the rule out again) -- Design Notes.
- [x] `crates/zanshin-jj/tests/it/ignore.rs`, `main.rs`, `api_stability.rs` -- the matrix's rows REQ-03 to 08, 12, 13, 19 to 28 on real repositories, colocated and not.
- [x] `schemas/envelope.fbs`, `crates/zanshin-ffi/src/ignore.rs`, generated files, its tests, `docs/ffi-abi.md`, `docs/rust-error-codes.md` -- `zanshin_ignore_options`, `zanshin_ignore_matches`, `zanshin_ignore` -- `cargo make codegen` writes the generated files.
- [x] `packages/zanshin_core` -- adapters, commands, worker handlers, `RepoHandle` methods, exports, tests through the real cdylib.
- [x] `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart`, `app/lib/src/features/window/app_windows.dart` and tests -- an optional `width` (default 420), the window's cap at 480, and a confirm button that is off without `onConfirm`; `zs_select_test.dart` shows REQ-10 inside a `ZsConfirmDialog`.
- [x] `app/lib/src/features/graph/` -- `GraphIgnore` action and its switches and toasts; the ignore flow (reads, checks, busy, error), its dialog and host; the menu row; wiring in `home/`; ARB entries; `app_menu_model.dart`.
- [x] `app/test/features/graph/`, `app/test/app/` -- widget tests of the matrix; REQ-03 to 05 and the verify case of the story run the dialog against a real worker; others may use a stand-in that returns what the worker returned.
- [x] `app/widgetbook/folders/graph.dart` -- use cases of the dialog: new files, a committed file checked, a refusal.
- [x] `DS` -- `Select.jsx` (press in the capture phase), bundle, `Select.prompt.md`, the dialog in `ConfirmDialog.prompt.md` and a card with its manifest entry, the menu row in the kit and `FileRow.prompt.md`, a check for the select in a dialog in `render_check.js`, a dated Sync line in `readme.md`.

**Acceptance Criteria:**
- REQ-01: The menu of a file or a folder in `@`'s file list shall have "Ignore…", which opens the dialog.
- REQ-02: WHILE the inspector shows another change than `@`, the menu shall not have that row.
- REQ-07: The dialog shall show the paths jj reads, from the project's folder or with `~`, cut in the middle where one is too long.
- REQ-09: Below the place the dialog shall say "Committed with the project.", "Holds in this repository only." or "Holds in all repositories on this Mac."
- REQ-10: WHEN the user clicks beside the open list of places, the list shall close and the dialog shall stay open.
- REQ-11: The dialog shall show the exact line it will write.
- REQ-14, REQ-15: Each matched file shall have a checkbox that says whether to stop tracking it; each group shall have one that turns all its files on or off.
- REQ-17: WHILE a committed file is checked, the dialog shall warn that others lose it when they pull, and that moving to an older change and back deletes it on this disk too.
- REQ-18: WHILE a matched file is unchecked, the dialog shall say that jj keeps tracking it despite the rule.
- REQ-19, REQ-20, REQ-21: WHEN the user confirms, the app shall append the rule to the chosen file, then run `jj file untrack` on the checked files, which stay on disk.
- REQ-28: IF writing or untracking fails, THEN the dialog shall stay open with the reason, jj's word for word, and no toast repeats it.
- REQ-30, REQ-31: WHEN files were untracked, the toast shall offer Undo, which runs `jj undo`; the rule shall stay and the next toast shall say so.
- REQ-32: The design system shall describe the dialog, and `Select.jsx` shall close its list on a click inside a dialog.

## Implementation Notes

- **The toast after Undo is longer than the plan's text.** `jj undo` warns after an untrack, because the file it would write is already on disk. The toast appends jj's warnings as it does for every verb: "Tracked again. The rule *.log stays. · 1 of those updates were skipped because there were conflicting changes in the working copy." Left as it is; hiding it for this verb alone would be Ralph's decision.
- **`GraphIgnore.command`** is `jj util snapshot` when nothing is untracked, because jj then only records the changed ignore file.
- **"stopped tracking N files"** has no number while jj warns that some of the paths were gone already: only the warning says which.
- **The place select fills its column in the app.** The study asks for `width: 100%`, but there it reaches only the select's wrapper, so the study draws it narrow. The design system's card shows it as the app does.
- **Two findings of the look in the catalogue, fixed:** choices with a name in mono were 18 high instead of 15, and their labels drew at weight 500 instead of 400.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass
- verdicts: 60 findings — high 0, medium 9, low 39, false 12, maybe-false 0
- findings:
  - Blind hunter
    - `[low]` `[patch]` A refused ignore leaves the rule in `@` until the next snapshot — every verb may write that snapshot first, and the next one records the restored file. Not changed; a test now shows that the next snapshot clears it, and `docs/rust-error-codes.md` says it.
    - `[low]` `[patch]` A pasted NUL throws out of `_follow`, and no later rule is read — a rule with a NUL now counts as no rule: "Ignore" is off and nothing is read.
    - `[medium]` `[patch]` A stale working copy shows its cause and two operation ids in the dialog — `ignoreRefusalText` takes jj's sentence through `GraphStale.fromError`.
    - `[medium]` `[patch]` The matched files are never read again, so a file committed meanwhile is untracked without the warning — the flow reads them again when the graph's layout changes.
    - `[low]` `[reject]` A failed read cannot be retried for the same rule — another choice and back reads it again; a retry needs a control of its own.
    - `[low]` `[reject]` `open()` can show an unusable dialog after the handle was closed — only while the project is being left, when its window goes too.
    - `[low]` `[reject]` No feedback between the click and the dialog — two local reads; no slow case was shown.
    - `[low]` `[reject]` Every keystroke can walk the tree — one read runs at a time and the last text wins; a debounce would need a measured need.
    - `[false]` `[reject]` An existing line that a later rule overrides is not written again — REQ-23 asks for exactly that; jj's refusal says why.
    - `[low]` `[patch]` An empty `core.excludesFile` or `/dev/null` is offered as the global file — a path that exists and is no regular file is left out.
    - `[low]` `[reject]` A typed `#` or `!` pattern gets misleading texts — only by hand, and it needs extra cases and texts.
    - `[low]` `[reject]` `take_back` gives a wrong hint when the file is gone — needs a deletion by another program during the call.
    - `[low]` `[reject]` The rollback can cut off a concurrent append — a window of microseconds; a lock that editors do not take would not help.
    - `[low]` `[patch]` `blocked` and `busy` have no test — both have one; the other listed states are ends of the project window.
    - `[low]` `[reject]` The label derives the extension again — the label tests now fail when the two differ.
    - `[low]` `[reject]` The undo name counts the requested files — it differs from the toast only when a file left `@` meanwhile.
    - `[false]` `[reject]` `coverage-baseline.txt` has no entry for the new files — the loop's final gate writes it; this run may not measure coverage.
  - Edge-case hunter
    - `[medium]` `[patch]` Stale context shown raw — same fix as above.
    - `[low]` `[reject]` `jj.concurrent_working_copy` and `jj.no_working_copy` show their code — the app's toasts do the same; a text for them is wider than this dialog.
    - `[low]` `[reject]` A refused path with a line feed is counted as two — rare, and only the count is wrong.
    - `[medium]` `[patch]` In a sparse checkout without the `.gitignore` a new one-line file replaces the one jj reads from `@` — refused before anything is written, "… is outside this workspace's sparse patterns".
    - `[false]` `[reject]` A later `!` line negates the existing line — as above, REQ-23.
    - `[low]` `[reject]` A linked `.gitignore` with nothing checked reports success although jj does not read it — REQ-26 asks for writing through a link; under residual risks.
    - `[low]` `[patch]` A global path that is no file — same fix as above.
    - `[low]` `[reject]` `file_untrack` fails after its commit — needs a failing disk between two writes.
    - `[low]` `[reject]` Append and restore both fail — the same.
    - `[low]` `[patch]` A read that throws something else — same fix as above for the NUL, the one case that was shown.
    - `[low]` `[reject]` A transient read error stays — as above.
    - `[low]` `[patch]` The form changes while the rule is written, and the refusal shows under another rule — the form is locked while the dialog is busy.
    - `[medium]` `[patch]` `@` changes while the dialog is open — same fix as above.
    - `[low]` `[reject]` A pattern that can never ignore anything — as above.
    - `[false]` `[reject]` "Ignore…" on a removed file creates its folder again — REQ-24 asks for creating it, and only when the user picks that place.
    - `[medium]` `[patch]` Claim REQ-28, "jj's word for word" — the stale case is fixed; the two codes without a text are rejected above.
    - `[low]` `[reject]` Claim REQ-07, a linked `.gitignore` is offered though jj never reads it — as above.
    - `[low]` `[reject]` Claim "any error takes the rule out again" — the plan's own matrix names the exception; the double failure is rejected above.
  - Verification gap
    - `[medium]` `[patch]` The project window's wiring is not tested — `project_graph_host_test.dart` checks the host, the flow's graph and toasts, and the inspector's callback.
    - `[low]` `[patch]` Committed files in a clicked folder — test added.
    - `[low]` `[patch]` The blocked state — test added.
    - `[low]` `[patch]` The labels of the choices — tests added for the project, the folder, the root and a clicked folder.
    - `[low]` `[patch]` Escaping in the two extension rules — test added.
    - `[low]` `[patch]` jj's warnings through `GraphIgnore` — test on a real worker added.
    - `[low]` `[patch]` No row for a folder in another change — test added.
    - `[medium]` `[patch]` Stale context shown raw — same fix as above.
    - `[low]` `[patch]` The rule stays in `@` after a refusal — same test as above.
  - Intent alignment
    - `[false]` `[reject]` The places depend on the choice — REQ-05 and the study ask for it.
    - `[low]` `[reject]` A linked `.gitignore` — as above.
    - `[low]` `[patch]` The refused rule in `@` — same test as above.
    - `[false]` `[reject]` The refusal text is put together from the paths — the wire carries only those; the words are the CLI's.
    - `[false]` `[reject]` No count in two toasts — nothing was untracked, or jj's warning says which files were gone.
    - `[false]` `[reject]` A failed first read is a toast — there is no dialog yet.
    - `[medium]` `[patch]` No test of the production wiring — same test as above.
    - `[low]` `[reject]` The dialog's native window is not in its test — the kit's own tests cover that window; its cap has a test.
    - `[false]` `[reject]` The `Select.jsx` check runs outside the gate — the ticket asks only for the gate's design-system checks.
    - `[false]` `[reject]` The `ZsSelect` tests pin existing behaviour — true and wanted: REQ-10 held already.
    - `[false]` `[reject]` jj's effect of a rule — the row reports a match.
    - `[low]` `[patch]` 01/02: no folder row in another change — same test as above.
    - `[low]` `[patch]` 17: the warning box after unchecking — assertion added.
    - `[low]` `[patch]` 27/28: a read-only file in the dialog — test on a real worker added.
    - `[low]` `[patch]` 29–31: Undo of two files on a real worker — the Verify test has two now.
    - `[false]` `[reject]` A diff cannot show the witnesses — they are listed under Verification.

### 2026-12-14 — Review pass (follow-up)
- verdicts: 48 findings — high 0, medium 4, low 31, false 13, maybe-false 0 (44 from the lenses, 4 from comparing the Witnesses with their tests)
- findings:
  - Blind hunter
    - `[low]` `[reject]` "Only this file" is not true for the global file, where the rule holds in every repository — the study's label; the line below the place says "Holds in all repositories on this Mac." A fix needs new texts.
    - `[low]` `[reject]` "Holds in all repositories…" is false for a `core.excludesFile` set in one repository — rare, and the wire does not carry where the setting comes from.
    - `[low]` `[reject]` A request without a place counts as the project — the only caller is the typed Dart API, which always sends one.
    - `[low]` `[reject]` The toast after Redo shows the raw command — as for every verb; a text of its own adds a branch.
    - `[low]` `[reject]` `_keysOf` looks for change ids in the paths — one read whose result is not used, the same for the other verbs with paths.
    - `[low]` `[reject]` A read that was running may change the shown files during the write — display only, the list of files to untrack is taken at the confirm.
    - `[low]` `[reject]` `*.log` also ignores a folder `x.log/` — that is Git's rule, and the dialog lists every file it matches.
    - `[low]` `[patch]` With an empty pattern the dialog says "No file in @ matches. The rule holds for new files." — there is no rule; the dialog now shows nothing there.
    - `[low]` `[patch]` The FFI documents do not name the refusal outside the sparse patterns — added to `zanshin_ignore`'s doc, `docs/ffi-abi.md` and `RepoHandle.ignore`.
    - `[low]` `[patch]` The same documents promise that the rule is always taken out again — they now name both exceptions, and that `@` can hold the rule until the next snapshot.
    - `[low]` `[reject]` A place outside the sparse patterns is offered although it is refused — rare, and the refusal says why.
    - `[low]` `[reject]` VoiceOver does not read the count in a group's checkbox — the design system's card fixes that name, and each row says its own state.
    - `[low]` `[defer]` The file list's menu cannot be opened from the keyboard — older than this story.
    - `[false]` `[reject]` Choosing "Pattern" does not focus the field — the study leaves the focus on the radio button; moving it would break the arrow keys of the group.
  - Edge-case hunter
    - `[low]` `[reject]` carried: a linked `.gitignore` with nothing checked reports success although jj does not read it — REQ-26; under residual risks.
    - `[false]` `[reject]` carried: an existing line that a later `!` line overrides is not written again — REQ-23.
    - `[low]` `[reject]` carried: a typed `#` pattern can never ignore anything — only by hand.
    - `[low]` `[reject]` carried: `file_untrack` fails after its commit — needs a failing disk between two writes.
  - Verification gap
    - `[medium]` `[patch]` No test shows that the rule goes to the place chosen in the dialog — test on a real worker added: "the rule goes to the chosen file…".
    - `[medium]` `[patch]` No test shows that the chosen place stays when another choice is picked, and the stand-in lacks pairs that Rust offers — test added, the stand-in completed.
    - `[low]` `[patch]` `a_folder_created_for_a_file_that_cannot_be_created_goes_again` cannot fail: it never created a folder — rewritten with an access rule that allows folders and refuses files.
    - `[low]` `[patch]` No test of the three calls after another handle toggled the colocation — test added.
    - `[low]` `[patch]` No test of leaving the project while the dialog opens or the rule is written — two tests added.
    - `[low]` `[patch]` The title of a `ZsConfirmDialog` test names Space, which the test never presses — title corrected.
    - `[low]` `[reject]` carried: `open()` can show an unusable dialog after the handle was closed — only while the project is being left.
  - Intent alignment
    - `[low]` `[reject]` carried: the dialog's native window is not in its test — the kit's tests cover that window.
    - `[false]` `[reject]` carried: the `ZsSelect` tests pin existing behaviour, and the `Select.jsx` check runs outside the gate.
    - `[low]` `[patch]` REQ-02: the menu of a diff line has no test — added to "only a file of @ has the row…".
    - `[low]` `[patch]` REQ-16 is read from the model, not from the checkboxes — both tests read the dialog now.
    - `[medium]` `[patch]` The stand-in offers less than Rust — same fix as the verification gap's second finding. The scripted matches stay: each test needs its own list.
    - `[medium]` `[patch]` Only the project's `.gitignore` is ever confirmed through the dialog — same fix as the verification gap's first finding.
    - `[low]` `[reject]` Two refusals, a linked `.gitignore` and a file that changed since, never reach the dialog in a test — they take the same way as the tested `!` rule, and have tests in `zanshin-jj`.
    - `[low]` `[reject]` The toast after Undo is longer than REQ-31's text — Implementation Notes; Ralph's decision.
    - `[false]` `[reject]` carried: a failed first read is a toast — there is no dialog yet.
    - `[false]` `[reject]` Two places are named by a phrase, not a path — REQ-06 gives these words, and the path stands below.
    - `[false]` `[reject]` Refusals written in Rust are English — backend texts are shown as they are for every verb; ARB holds the app's own texts.
    - `[false]` `[reject]` The matched files are those of the new rule alone — the plan's term says so.
    - `[low]` `[reject]` carried: "as before" holds for the file, for `@` only after the next snapshot — shown by a test and documented.
    - `[false]` `[reject]` The toast says "Ignored" when the line was there already — REQ-23 and REQ-29.
    - `[false]` `[reject]` Addition: the refusal outside the sparse patterns — needed so that REQ-25 holds there.
    - `[false]` `[reject]` Addition: the names in the Edit menu — the switch over the actions is exhaustive.
    - `[false]` `[reject]` Addition: the dialog is blocked while the working copy is stale — jj refuses the verb then.
    - `[false]` `[reject]` Addition: the files are read again when `@` changes — REQ-13 and REQ-17 describe the present `@`.
    - `[false]` `[reject]` Addition: no count beside jj's warning — the count would be wrong.
  - Witnesses compared with their tests
    - `[low]` `[patch]` No entry: a refusal that arrives after the project was left is listed — entry added, the test existed.
    - `[low]` `[patch]` No entry: a failed first read is a toast — entry added, the test existed.
    - `[low]` `[patch]` No entry: the dialog says that no file matches — entry added, the test existed.
    - `[low]` `[patch]` No test: the ignore flow ends with its project — assertion added to "each repository gets its own objects…".

## Auto Run Result

Status: built

**Summary:** "Ignore…" in the menu of a file or folder in `@` opens a dialog that composes one rule, shows the tracked files it matches, and on confirm writes the rule and runs `jj file untrack` on the checked files. The toast offers Undo, which takes back the untracking and leaves the rule. All execution tasks are done.

**Files changed:**
- `crates/zanshin-jj/src/ignore.rs`, `repo.rs`, `wc_ops.rs`, `lib.rs` -- places, rules, matched files, writing and taking back a rule; the paths come from one function that the snapshot uses too
- `crates/zanshin-ffi`, `schemas/envelope.fbs`, `docs/ffi-abi.md`, `docs/rust-error-codes.md` -- `zanshin_ignore_options`, `zanshin_ignore_matches`, `zanshin_ignore`
- `packages/zanshin_core` -- the Dart API of the three calls
- `packages/zanshin_ui` -- `ZsConfirmDialog` has a `width`, and its confirm button is off without `onConfirm`
- `app/lib/src/features/graph/ignore_flow.dart`, `ignore_dialog.dart`, `ignore_host.dart` -- the flow, the dialog, its place above the graph
- `app/lib` otherwise -- the menu row, `GraphIgnore`, its toasts and menu name, the wiring, the texts, the window's cap of 480
- `app/widgetbook/folders/graph.dart` and the design system -- use cases; the dialog's text and card, the kit's menu row, `Select.jsx` closing its list inside a dialog
- Tests beside each of them

**Review:** four lenses, 60 findings (9 medium, 39 low, 12 false). Patched: 11 entries, 4 medium and 7 low. Rejected findings stand in the triage log with their reasons. Deferred: 1, found while planning.
- Medium: the stale text, reading the files again when `@` changes, the refusal outside the sparse patterns, the test of the window's wiring
- Low: a NUL in the pattern, the locked form, the global path that is no file, the dialog's missing tests, the extension's escaping test, the warning's adapter test, `@` after a refusal (test and document)

A deviation from the workflow: the patches were applied in the main run, without asking the implementing subagent first, which the workflow's review step wants.

The first pass recommended a follow-up, because no reviewer had seen the second read of the files and the refusal outside the sparse patterns.

**Follow-up review (2026-12-14):** the same four lenses and a comparison of the Witnesses with their tests, 48 findings (4 medium, 31 low, 13 false). Neither of the two risky places had a defect. Patched: 11 entries, 2 medium and 9 low. Deferred: 1, the file list's menu without a keyboard way. Rejected: 30 rows, each with its reason in the triage log.
- Medium, tests only: the rule goes to the chosen place; the chosen place stays with another choice, with a stand-in that offers what Rust offers.
- Low, what users see: an empty pattern no longer says "No file in @ matches. The rule holds for new files."
- Low, documents: what `zanshin_ignore` refuses, and when a rule stays.
- Low, tests: the folder that goes again, the calls after a colocation toggle, leaving the project, a diff line's menu, REQ-16 read from the dialog, one test title, and four behaviours without an entry under Witnesses.

Files changed by this pass: `ignore_dialog.dart` and `ignore_flow.dart` (the empty pattern); doc comments in `crates/zanshin-ffi/src/ignore.rs` (with the generated header and `bindings.dart`) and `repo_handle.dart`; `docs/ffi-abi.md`; five test files. As in the first pass, the patches were applied in the main run: the implementing subagent no longer exists.

**Follow-up review recommended: false** (follow-up pass; patched: 0 high, 2 medium, 9 low).

**Verification:** targeted checks only, all green; commands and counts under Verification.

**Residual risks:**
- The full gate and the coverage floor of 80% for the two new Rust files are not measured yet; the loop's final gate does it.
- The dialog was looked at in the catalogue, not in a real project window.
- A `.gitignore` that is a symbolic link: with no file checked, the dialog reports success although jj does not read such a file. REQ-26 asks for writing through links, so this is Ralph's decision.
- After Undo the toast also carries jj's warning "… of those updates were skipped …" (Implementation Notes). Hiding it would be Ralph's decision.
- If `@` changes in the moment between the last read and the click on "Ignore", a file committed meanwhile is untracked without the warning. Undo takes it back.

## Design Notes

- **Rust composes the rules**, so the test that jj reads an escaped name runs on the code the app uses. The dialog gets all rules at once and shows the chosen one without a wait; only the typed pattern is the user's own text, written as typed (never trimmed: a trailing `\ ` means something).
- **"In ‹folder›/" is the folder that holds the clicked row**, for a folder row too: a folder's own `.gitignore` cannot ignore that folder, and the study leaves that pair out.
- **Order:** the rule is written before `file_untrack`, as a CLI user does it. Its pre-verb snapshot records the changed `.gitignore`, so the untrack is the last operation and Undo takes back only that. After a refusal the next snapshot records the restored file.
- **Appending** opens the file for append, so the rest is never rewritten and a link is followed. A last line without a break gets one first. Line endings follow the file's last line break, else LF. The duplicate check compares whole lines without their break. Taking the rule out cuts the file back to its old length, or removes the file and the folders this call created, but only while the content is exactly what the call left.
- **Untrack paths** are the files themselves, never a folder: `file untrack` takes prefixes and would also take unchecked files.
- **jj's refusal text:** the wire carries only the paths of `jj.path_not_ignored`. The dialog words them as `untrack.rs` does (`'a' is not ignored.`, `'a' and 2 other files are not ignored.`) and adds the hints; the wire stays as it is.
- **The flow reads before it opens** the dialog; a failed first read shows a toast. While a pattern is typed, one read runs at a time and the last text wins. "Ignore" is off until the shown list belongs to the shown rule. Checks the user made stay when the rule changes. The file list builds its rows lazily, because `*` matches a whole repository.
- **Texts and layout** follow the study: title "Ignore ‹name›", "Ignore" or, with a committed file checked, the warn tone and "Ignore and stop tracking", 480 wide.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it ignore::` and `file_track_untrack::`, `cargo test -p zanshin-jj --lib`, `cargo test -p zanshin-ffi` -- expected: green
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make test-core test/ffi/` and `test/worker/`, `cargo make test-app test/features/graph/`, `test/app/`, `test/l10n/`, `test/widgetbook/`, `test/architecture/`, `test/features/home/`, `test/features/window/` -- expected: green
- `flutter test` in `packages/zanshin_ui` -- expected: green, `ds_bundle_test.dart` among them
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze`; `dart format --set-exit-if-changed` in each touched package -- expected: clean

**Manual checks:**
- The catalogue's use cases of the dialog through Marionette, Paper and Night, beside the study and the design system's card.
- `bundle_check.js` ends with `differing 0, stale hashes 0`, `render_check.js` with `0 failed`.
- The story's Verify line: `build/out.log`, new in `@`, ignored by its extension in the project's `.gitignore`.

**Checks run (2026-12-14):**
- `cargo test -p zanshin-jj --lib`: 482 passed. `--test it -- ignore file_track_untrack`: 76 passed.
- `cargo test -p zanshin-ffi`: 251 unit tests and 428 integration tests passed.
- `cargo clippy … -D warnings` and `cargo fmt --all --check`: clean. `cargo make codegen`: run.
- `cargo make test-core`: `test/ffi/` 592, `test/worker/` 467 passed.
- `cargo make test-app`: `test/features/graph/` 1923, `test/app/` 206, `test/l10n/` 7, `test/architecture/` 4, `test/features/home/` 178, `test/features/window/` 110, `test/widgetbook/` 677 passed. `graph/`, `widgetbook/`, `l10n/` and `architecture/` ran again after the last change to the dialog, the others before it.
- `flutter test` in `packages/zanshin_ui`: 660 passed, `ds_bundle_test.dart` among them.
- `test-dart-analyze`, `test-core-analyze`, `test-ui-analyze`: 0 findings. `dart format --set-exit-if-changed` in the three packages: no change.
- `bundle_check.js`: `blocks 77, differing 0, stale hashes 0`. `render_check.js`: `251 passed, 0 failed`.
- Catalogue through Marionette, in a copy of the app with its own bundle id: "Committed file checked" in Night and Paper, "Refused" in Paper, "New files" with the pattern and the open list of places in Night, the file menu in `@` in Paper. They match the study and the card, apart from the select's width (Implementation Notes).
- The Verify line runs as a widget test on a real worker: "a new file is ignored by its extension in the project; Undo tracks it again, the rule stays".
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. The floor of 80% for the new files `crates/zanshin-jj/src/ignore.rs` and `crates/zanshin-ffi/src/ignore.rs` is therefore not measured yet.

**Witnesses** (the behaviour taken back for one run and put back, unless noted):

`crates/zanshin-jj`, `ignore::`
- `a_name_with_a_line_break_gets_only_the_rules_that_fit_on_one_line`: left `[*.log, /d/*.log]`, right also `/d/`
- `a_file_in_a_folder_gets_every_choice_at_every_place`: `(Folder, "/build/")` missing
- `a_choice_that_does_not_fit_is_left_out`: `.env` also got `*.env` and `/*.env`
- `a_gitignore_that_is_a_link_is_refused_and_restored`: left `Some("x\n*.log\n")`, right `Some("x\n")`
- `a_refused_untrack_leaves_the_ignore_file_as_it_was`: left `"a\r\nb\n*.log\n"`, right `"a\r\nb"`
- `a_refused_untrack_removes_the_file_and_the_folders_it_created`: `assertion failed: !fx.root.join("gone").exists()`
- `jj_ignores_only_the_file_whose_name_has_pattern_characters`: panicked at its assertion, `ignore.rs:196`
- `a_file_of_any_parent_is_committed`: `("two.log", false)` instead of `true`
- `matched_are_new_changed_and_unchanged_files_and_a_parent_makes_one_committed`: left `[]`, right `[("logs/same.log", true)]`
- `the_line_joins_the_file_and_the_rest_stays_byte_for_byte`: left `"a\r\nb\r\n*.log\n"`, right ends in `"*.log\r\n"`

`packages/zanshin_ui` and the window
- "a wider dialog, whose confirm button is off without onConfirm…": `Expected: null, Actual: <Closure: () => void>`; before, it did not compile without `width`
- "a confirmation window: content-sized at most 480 wide…": seen failing while the cap was 420
- "in a confirmation a click beside the open list closes only the list": passes without a change, the kit already did this

`app/test/features/graph/ignore_dialog_test.dart`
- "a new file is ignored by its extension…": the toast after Undo never started with "Tracked"
- "without a checked file only the rule is written…": `Expected: 'Ignored /c.log', Actual: 'Nothing changed.'`
- "a later rule un-ignores the file…": `Expected: null, Actual: <Instance of 'ShellToastEntry'>`; with the refusal not cleared by the next choice, `Expected: no matching candidates, Actual: Found 1 widget`
- "only @ has the row…": `Expected: no matching candidates, Actual: Found 1 widget with text "Ignore…"`
- "the place says what it means…": the global file's path was not cut
- "a choice with a name in mono is as high as one without, all at weight 400": `Set:[15.0, 18.0]`; then `FontVariation('wght', 500.0)`
- "the folder is not offered in its own ignore file…": `Actual: (IgnorePlace.folder, *.log)`
- "a pattern is taken as typed; a blank one…": `Expected: false, Actual: <true>`
- "one read runs at a time…": a second read was asked while the first ran
- "a read that fails…": `Expected: false, Actual: <true>`
- "a committed file that was clicked is checked…": `Expected: ['build/out.log'], Actual: []`
- "only the rows in view are built, and a long path is cut…": failed without the cut. The lazy building was not taken back on its own.

`app/test/features/graph/graph_toasts_test.dart`
- "an ignore names its rule…": `Actual: 'Undid jj file untrack root-file:a.log root-file:b.log'`; with the number kept beside the warning, `Actual: 'Ignored *.log · stopped tracking 2 files · No matching entries for paths: b.log'`
- "an ignore that only wrote its rule…": `Actual: 'Nothing changed.'`
- "a refused ignore is no toast…": `Expected: null, Actual: <Instance of 'ShellToastEntry'>`

`render_check.js`
- "Select in a dialog: a press beside it closes only the list": `got [1,1,0], want [0,1,0]` before `Select.jsx` was changed

The FFI functions, the Dart API, `GraphIgnore` and its menu name are new: their tests could not compile without the change.

**Checks run after the review's patches (2026-12-14):**
- `cargo test -p zanshin-jj --lib`: 482 passed; `--test it -- ignore file_track_untrack`: 79 passed. `cargo test -p zanshin-ffi`: 251 and 428 passed. Clippy and `cargo fmt --all --check`: clean.
- `cargo make test-core test/worker/ignore_test.dart`: 6 passed. In that package only a doc comment changed.
- `cargo make test-app`: `test/features/graph/` 1929, `home/`, `window/`, `test/app/`, `architecture/` and `l10n/` together 505, `test/widgetbook/` 677 passed.
- `test-dart-analyze`, `test-core-analyze`: 0 findings. `dart format`: clean.
- `packages/zanshin_ui` and the design system did not change after their checks above. The dialog's look did not change either, so the catalogue was not looked at again.

**Witnesses of the review's patches:**
- `a_global_path_that_is_no_file_is_not_offered`: left `[Project, InfoExclude, Global]`, right `[Project, InfoExclude]`
- `an_ignore_file_outside_the_sparse_patterns_is_not_replaced`: `the file is not checked out: UntrackResult { … }` (the rule was written)
- `an_extension_with_pattern_characters_is_escaped_too`: left also has `("d/x.bac", false)`
- "@ changes while the dialog is open…": `Found 0 widgets` for the warning; with "Ignore" off during the read, `Expected: (true, 2), Actual: (false, 2)`
- "a pattern is taken as typed; a blank one…", with a NUL: `Expected: (false, 3), Actual: (true, 4)`
- "jj's refusal of several files…", with a stale working copy: `Actual: 'stale\n…'`
- "while the rule is written the form is locked…": without the lock the pattern's field was gone; with `blocked` shown while busy, `Expected: no matching candidates, Actual: Found 1 widget`
- "a stale working copy switches Ignore off…": no `ignore-error` box without `blocked`
- "opened on a folder, committed files below it…": `Expected: ['build/a'], Actual: []`
- The labels: `Actual: ['The folder a/', 'Pattern']`; the root's and the folder's texts missing
- "a group turns all its files on or off…": the warning box stayed after unchecking
- "only @ has the row…": `Found 1 widget with text "Ignore…"`
- "an ignore carries jj's warning…": `Expected: contains 'jj.paths_unmatched', Actual: []`
- "each repository gets its own objects…": `one.inspector.ignore` was null; then `one.ignore.toasts` was null. Without the host, "Reload pressed three times…": `Bad state: No element`
- Not taken back on their own: the read-only file in the dialog, Undo with two files, and `@` after a refusal. They show behaviour whose parts have their witnesses above.

**Checks run in the follow-up pass (2026-12-14):**
- `cargo test -p zanshin-jj --lib`: 482 passed; `--test it -- ignore file_track_untrack git_colocation api_stability`: 154 passed. `cargo test -p zanshin-ffi`: 251 and 428 passed. Clippy for both crates and `cargo fmt --all --check`: clean.
- `cargo make codegen`: run; only doc comments changed in the header and in `bindings.dart`.
- `cargo make test-core`: `test/ffi/` 592, `test/worker/ignore_test.dart` 6 passed.
- `cargo make test-app`: `test/features/graph/` 1933, `test/features/home/` 178, `test/app/` 206, `test/features/window/` 110, `test/l10n/` 7, `test/architecture/` 4, `test/widgetbook/` 677 passed.
- `flutter test` in `packages/zanshin_ui`: 660 passed.
- `test-dart-analyze`, `test-core-analyze`, `test-ui-analyze`: 0 findings. `dart format --set-exit-if-changed` in the three packages: no change.
- The dialog with an empty pattern was looked at in a picture drawn by a widget test: the row "Stop tracking" keeps its label and is empty beside it. The catalogue was not opened, and the app was not run.
- Not run: the parity oracle (no verb changed), the design system's checks (nothing there changed); by the gate rule `cargo make test`, `test-full` and `coverage`.

**Witnesses of the follow-up pass** (the behaviour taken back for one run and put back):
- "a pattern is taken as typed; a blank one…", seen failing before the change: `Expected: no matching candidates, Actual: Found 1 widget with text containing The rule holds for new files.`
- "the rule goes to the chosen file…", with `confirm` sending the project: `Expected: true, Actual: <false>` while waiting for the verb's success
- "the chosen place stays when the next choice fits it", without the check in `choose`: `Found 0 widgets with text "Holds in all repositories on this Mac."`
- "opened on a folder, committed files below it…", compared without the slash: `at location ['Stop tracking build2/b'] is <true> instead of <false>`
- "a committed file that was clicked is checked…", without the clicked path: `at location ['Stop tracking all: Committed'] is <false> instead of <null>`
- "only a file of @ has the row…" ("only @ has the row…" above is its old title), with the row in the line's menu: `Found 1 widget with text "Ignore…"`
- "the project is left while the dialog opens…": without `_disposed` in `open`, `A IgnoreFlow was used after being disposed.`; without `live:`, `Actual: (Null, ShellToastEntry)`; without the clause for the closed handle, `Bad state: RepoHandle is already closed`
- "the project is left while the rule is written…", without `_disposed` in `confirm`: `A IgnoreDialogModel was used after being disposed.`
- "each repository gets its own objects…", without `ignore.dispose()`: `Expected: throws <Instance of 'FlutterError'>, Actual: … returned <null>`
- "a first read that fails is a toast…", without the toast: `Expected: 'No such file', Actual: <null>`
- "no file matches…", without the text: `Found 0 widgets with text "No file in @ matches. The rule holds for new files."`
- "a verb, a refused commit and an update-stale that end after the project was left join its list", without `model.layout != null` for an ignore: failed
- `a_folder_created_for_a_file_that_cannot_be_created_goes_again`, without `remove_folders()`: `assertion failed: !no_files.join("new").exists()`
- `the_ignore_calls_on_a_sibling_follow_a_toggle`, without `follow_git_target()` in one call at a time: `ignore_options`, `ignore_matches` and `ignore` each end in `… does not appear to be a git repository`
- The other entries above were compared with their tests by reading; each test can fail on the change it is listed for. "in a confirmation a click beside the open list…" says itself that it shows behaviour that existed before.
