---
title: "Story 14.50: abandon's and op restore's toasts say what the CLI says in the remaining cases"
type: bugfix
ticket: '50'
created: '2026-12-06'
status: done
baseline_revision: 'eb06db14165430349d53cfd29f078aad58bd10a4'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 1
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred:
  - summary: >-
      The toast of an abandon that skipped hidden revisions also names the skipped ones as abandoned.
    evidence: |-
      `changeVerb` lists every id of the action: "Skipping 1 revisions that are already hidden." is followed by
      "Abandoned <hidden> and <visible>". The CLI lists only the visible commits (abandon.rs:147-159 @ v0.48.0), and
      `MutationResult.abandonedChangeIds` holds only those. Criterion 1 of this story keeps the abandon text "as today".
      No gesture in the app makes such an abandon today: every production `GraphAbandon` has one id.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (changeVerb, GraphAbandon)
    severity: medium
    resolved: >-
      2026-12-06 — fixed (plan-14-50-closing-run, commit 4fb6e303): an abandon that skipped hidden revisions names only the changes jj abandoned, as the CLI does.
  - summary: >-
      The no-op toasts of abandon, rebase and op restore, and refusals with several lines, show only their first line.
    evidence: |-
      `ZsToast` draws one line at 36 px unless `maxLines` is set. The second line ("No revisions to abandon.",
      "Nothing changed.", a refusal's hints) is cut. A probe widget test found no painted boxes for a second line. This
      story must not change those toasts; `ZsToast.maxLines` can fix them.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_noOpText, _refusal)
    severity: medium
    resolved: >-
      2026-12-06 — fixed (plan-14-50-closing-run, commit 4fb6e303): the no-op toasts and refusals of several lines show every line, up to 12; their text is unchanged.
  - summary: >-
      A rebase that moved some commits and skipped others does not say the CLI's "Skipped rebase of {n} commits that
      were already in place."
    evidence: |-
      The CLI prints the line whenever `num_skipped_rebases > 0` (rebase.rs:630-635 @ v0.48.0); the toast has it only
      when nothing was written.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_text, GraphRebase)
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-50-closing-run, commit 4fb6e303): a rebase that skipped commits starts with the CLI's "Skipped rebase of {n} commits that were already in place.", also when it moved others.
  - summary: >-
      The CLI parses `templates.op_summary` and `templates.commit_summary` at the start of every workspace command,
      refuses a broken one and prints the parse diagnostics; Zanshin checks `op_summary` only for op restore and drops
      its diagnostics.
    evidence: |-
      `WorkspaceCommandHelper::new`, cli_util.rs:2129-2147 @ v0.48.0. The plan's contract drops the diagnostics, and
      docs/rust-error-codes.md lists the gap for display templates.
    location: >-
      crates/zanshin-jj/src/repo.rs (start_call, precondition)
    severity: low
    resolved: >-
      2026-12-06 — handed on (Ralph): Story 14.52.
  - summary: >-
      Pin-bump step 9 in project-context.md does not name `_skippingHidden`, where abandon's Skipping line now lives,
      nor that the line also shows on success.
    evidence: |-
      The step lists `_noOpWords`, `_nothingChanged` and `_noOpText` as the places with jj's words. The file is an
      agent-context file, so this run does not edit it.
    location: >-
      _bmad-output/project-context.md:256
    severity: low
---

<intent-contract>

## Intent

**Traces:** R17

**Problem:** Two toasts still differ from the jj CLI at v0.48.0. (1) An abandon of hidden and visible targets succeeds without the CLI's "Skipping {n} revisions that are already hidden." line, which `jj abandon` prints before the abandon (`cli/src/commands/abandon.rs:99-105`); only the no-op toast has it. (2) The `op restore` toast renders the summary with a Dart copy of jj's default `op_summary` (`_opSummaryAfterId` in `graph_toasts.dart`, a `shortcut:` comment), so a user's `templates.op_summary` or `format_timestamp` alias is ignored; `jj op restore` renders the configured template (`cli/src/commands/operation/restore.rs:60-66`).

**Approach:** (1) The abandon success toast puts the Skipping line first when `MutationResult.skippedHidden > 0` (Dart only; the count already crosses the FFI). (2) `zanshin-jj`'s `op_restore` renders `templates.op_summary` on the target operation through jj-cli's `OperationTemplateLanguage`, as the CLI does, and returns it with a flag "jj's default template" in a new `MutationResult.op_summary`; schema, FFI and the Dart bridge carry it; the toast shows it, the leading short id in mono only with jj's default template.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- CLI reference is the pinned tag: `git -C ../jj show v0.48.0:<path>`. Rendering happens in `zanshin-jj` with jj-cli's engine, never re-ported in Dart (story notes).
- The CLI's template language for the summary: `OperationTemplateLanguage::new(repo.loader(), Some(<base repo's op id>), <workspace root>, no extensions)`, the call's `[template-aliases]` map, plain text (`cli_util.rs:2657-2680` @ v0.48.0). The base repo is the head `op_restore` loaded, before its transaction.
- A `templates.op_summary` that does not parse refuses the restore before anything is written (`MutateError::Config`, the CLI's "Failed to parse template: …" text, as `Templates::parse_commit` builds it). Diagnostics are dropped, as `Templates::commit_summary` drops them.
- "jj's default template" means: no config layer other than `ConfigSource::Default` defines `templates.op_summary` (same pattern as `config::trunk_alias_redefined`). Then the toast shows the rendering's first 12 characters (the short id) in mono and the rest plain; otherwise the whole rendering is plain text (Decision 2026-12-06, Ralph).
- Every `MutationResult` literal gets the new field; regenerate with `cargo make codegen` and commit the generated files.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No change to the no-op toasts of abandon and op restore except what the shared rendering brings, nor to other verbs' toasts (rebase's partial-success Skipped line stays out: deferred). No colours or labels from the template output.
- No change to which ids the abandon toast names ("as today"), no `op revert` summary.
- No Dart copy of jj's default template in `lib/`; the test stand-in may render it (it stands in for the real worker).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R17-1 | mixed abandon | one hidden commit id + one visible change, real worker | toast line 1 "Skipping 1 revisions that are already hidden.", line 2 starts "Abandoned " | No error expected |
| R17-2 | visible-only abandon | visible changes | no Skipping line (existing tests) | No error expected |
| R17-3 | custom op_summary | repo config `templates.op_summary` + `template-aliases.'format_timestamp(timestamp)'` overridden, real worker | "Restored to operation: " + that template's rendering, all plain text; parity oracle: equals the CLI's line | No error expected |
| R17-4 | default op_summary | no `templates.op_summary` set | text as today ("‹12 hex› (‹local time›) ‹first line›", root: "000000000000 root()"); id in mono | No error expected |
| R17-5 | broken op_summary | `templates.op_summary` does not parse | restore refused with "Failed to parse template: …", nothing written | `MutateError::Config` → `jj.config_error` |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/template.rs` -- `Templates` (has `config`, `aliases`, `workspace_root`); `parse_commit`'s error closure (`:251-260`) builds the CLI's parse-error text — extract it to a fn and reuse; `commit_summary` (`:432`) is the model for the new `op_summary` method.
- `crates/zanshin-jj/src/config.rs` -- `templates_commit_summary` (`:2065`) model for `templates_op_summary`; `trunk_alias_redefined` (`:1284`) model for the default check (`layer.look_up_item("templates.op_summary")`).
- `crates/zanshin-jj/src/op_log.rs:771` -- `op_restore`: render the summary on `target_op` over `readonly` via `ctx.templates(workspace)` before `start_repo_transaction`/finish; set it on the result.
- `crates/zanshin-jj/src/mutate.rs:61-144,1087` -- `MutationResult` (+ new `pub op_summary: Option<OpSummary>`), `mutation_result`; new pub struct `OpSummary { text: String, default_template: bool }` (derive like `MutationResult`); export in `lib.rs:128`.
- Literal sites to extend (`op_summary: None`): `mutate.rs:1670,1719,1941`, `rebase.rs:763`, `zanshin-ffi/src/{envelope.rs:1758,1797,2082, repo.rs:2016, git.rs:746, snapshot.rs:222}`, `zanshin-jj/tests/it/api_stability.rs:183,1271,1442,1545,1622`.
- `schemas/envelope.fbs:2289-2316` -- `MutationResult` table: add `op_summary: string;` (absent when None) and `op_summary_default: bool;` with docs; then `cargo make codegen`.
- `crates/zanshin-ffi/src/envelope.rs:876` -- `build_mutation_result`; its test `ok_mutation_result_produces_mutation_result_envelope` asserts the round trip.
- `packages/zanshin_core/lib/src/ffi/mutation_result.dart:183-280` -- `MutationResult` (+ `String? opSummary`, `bool opSummaryDefault = false`), `decodeMutationResultInternal`.
- `app/lib/src/features/graph/graph_toasts.dart` -- `_noOpText` (`:382`), `changeVerb` GraphAbandon case (`:475`), `opVerb` GraphOpRestore case (`:636`), `_opSummaryAfterId` (`:646-661`, removed with its `shortcut:` comment).
- `app/test/features/graph/graph_toasts_test.dart:880-922` -- `_Actions` stand-in: for a `GraphOpRestore` it must answer what the real worker answers with jj's default template (`opSummary` = 12-hex id + `_opSummaryAfterId`'s logic moved here, `opSummaryDefault: true`). Existing op-restore expectations (`:705-724, :852-870`) then keep passing.
- `app/test/features/graph/graph_real_repo_test.dart` -- real-worker pattern (ZanshinWorker.start, initRepo backend 0, WorkerProjectRepos, GraphViewModel + RepoGraphActions + GraphToasts, `toasts.current!.build(...).message.toPlainText()`); repo config via `worker.configSet(const ConfigScopeTarget(ConfigScope.repo), name, value, workspaceRoot: path)` (`app/test/features/sync/remote_sync_test.dart:155`).
- `crates/zanshin-parity/tests/oracle/scenarios.rs:1747-1820` (op restore scenarios), `:97-117` (`abandon_skipped_outcome` / `cli_skipped_hidden` show the `cli_value` pattern); `main.rs:129` expectations list.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart:152-204` -- **the toast control draws ONE line**: `SizedBox(height: controlLg)` around `Text.rich(maxLines: 1, ellipsis)`. A `\n` in `message` hides everything after it. `withActionFocusSkip` (`:119`) copies every field. Test: `packages/zanshin_ui/test/controls/zs_toast_test.dart`.
- `_bmad-output/implementation-artifacts/design_system/components/overlays/{overlays.css:4,Toast.jsx,Toast.d.ts,Toast.prompt.md}` and the `components/overlays/Toast.jsx` block of `_ds_bundle.js` (`:4256-4308`, hand-compiled JSX) -- the toast's design; `readme.md`'s Sync section.
- `app/widgetbook/folders/graph.dart:2053-2165` -- the "Toast / Tones" samples.
- `crates/zanshin-jj/src/repo.rs:469-521` -- `precondition`: `start_call` (config, start-up environment), then `snapshot::run` WRITES the snapshot operation, then the verb body. The CLI parses `op_summary` in `WorkspaceCommandHelper::new` (`cli_util.rs:2130-2147` @ v0.48.0), before its snapshot. `Repo::op_restore` at `:1917`.

## Tasks & Acceptance

**Execution:**
- [x] Start from the saved first attempt: `git apply /private/tmp/claude-502/s/074665033546/scratchpad/story-14-50-attempt-1.patch` (see the KEEP list in the Plan Change Log). It holds the first version of the engine, wire, bridge, toast text, tests and `docs/ffi-abi.md` paragraph. The tasks below are what it lacks or gets wrong.
- [x] `packages/zanshin_ui/lib/src/controls/zs_toast.dart` (+ test) -- new `final int maxLines` (default 1), copied by `withActionFocusSkip`. With 1 nothing changes: same widgets, 36 px. Above 1 the toast is at least `controlLg` high and grows with its text: the message's `Text.rich` gets `maxLines: maxLines`, a line height of 1.35 and 8 px of space above and below; the buttons stay centred. Update the class doc. Test, red first: a two-line message with `maxLines: 2` paints both lines (read the `RenderParagraph`: `didExceedMaxLines` is false and `getBoxesForSelection` over the second line is not empty and lies inside the toast's rect), the toast is higher than 36; the same message without `maxLines` stays 36 high.
- [x] `app/lib/src/features/graph/graph_toasts.dart` -- `_successEntry` passes `maxLines` only for a `GraphAbandon` or `GraphOpRestore` that wrote an operation (`outcome.undoable`): the number of lines of its text before the warnings, at most 4. Every other toast, the no-op toasts included, keeps the one-line control. Drop line breaks at the END of a custom summary before showing it (`builtin_op_log_oneline` ends with one).
- [x] `app/test/features/graph/graph_real_repo_test.dart` -- show the toasts on screen in `_ToastRepo.show` (`ShellToastView(toasts: …)`, as `app/widgetbook/folders/graph.dart:1097` and `shell_toasts_test.dart` do) and assert R17-1 on the painted `ZsToast`: both lines visible, as in the control's test. Red first with `maxLines` left at 1. Add: (a) only `template-aliases.'format_timestamp(timestamp)'` overridden, `templates.op_summary` not set: "Restored to operation: ‹id› (stamp) ‹first line›", id leaf in mono; (b) a custom summary of two lines is painted as two lines; (c) a custom summary that starts with the short id has no mono leaf. Every test that relies on jj's default or sets a config gets `skip: unpinnedJjConfigSkip != null`, the default-template one too.
- [x] `app/test/features/graph/graph_toasts_test.dart` -- no copy of jj's template in the stand-in: `_Actions` answers an op restore with a literal `opSummary` in the default template's form. Keep one default case and the no-op case; drop the empty-description, CRLF and `root()` variants that would only test the stand-in.
- [x] `crates/zanshin-jj/src/{template,repo}.rs` -- R17-5 with a dirty working copy. Split the parse out of `Templates::op_summary` so that it can run on `workspace.repo_loader()` without a head (current op id `None`). `precondition` runs it for `cli_command::OPERATION_RESTORE` between `start_call` and `snapshot::run`; other commands are unchanged. `Repo::op_restore` returns the fault as `MutateError::Config` (the matrix), not wrapped in `MutateError::Precondition`.
- [x] `crates/zanshin-jj/tests/it/op_restore_revert.rs` -- red first: the broken-template test with an unsnapshotted file change in the working copy; the op heads stay the same. Also assert: `op restore @` (nothing written) still returns the summary with `default_template: true`; the restore to the root operation returns `000000000000 root()`; only `format_timestamp` overridden gives `default_template: true` and the overridden time.
- [x] `crates/zanshin-parity/tests/oracle/{scenarios,main}.rs` -- `op_restore_custom_summary` sets both keys in the USER config (`user_config: Some(..)`, listed under `own_process:`; example `describe_when_commands_trailers`), not with `config set --repo`. Give `op_restore_root` the summary as `cli_value` too (deterministic). Add `op_restore_broken_summary` (`Refused`): a `templates.op_summary` that does not parse, with an unsnapshotted file change; the op chain equals the CLI's.
- [x] Docs -- `docs/ffi-abi.md`: the `zanshin_op_restore` bullet (`:2576`) names `op_summary`; "Not ported" (`:2601`) keeps only "Reverted operation: …". `crates/zanshin-ffi/src/op_log.rs:616-642` (rustdoc of `zanshin_op_restore`: the summary, the bad template under `jj.config_error`), then `cargo make codegen`. `docs/rust-error-codes.md`: the `templates.op_summary` cause in the `jj.config_error` row; line 220 (template diagnostics) names `op_summary` as rendered without diagnostics. `RepoHandle.opRestore`'s doc names `opSummary`. `graph_actions.dart:796`: the comment says the toast shows the summary from the result.
- [x] Design system (repo files only) -- `overlays.css`: `.zs-toast.is-multiline` (height auto, `min-height:var(--control-lg)`, 8px block padding, line height 1.35, `white-space:pre-line`); `Toast.jsx` + `Toast.d.ts`: a `multiline` prop that sets the class; the matching block in `_ds_bundle.js` by hand; `Toast.prompt.md`: one bullet (36px pill on one line; a report of several lines, such as abandon's Skipping line and the abandon text, grows with them, at most 4); a dated line in the readme's Sync section. Catalogue: one two-line sample in "Toast / Tones".

**Acceptance Criteria:**
- R17-1: WHEN an abandon skips hidden targets and abandons visible ones, the success toast's first line shall be "Skipping {n} revisions that are already hidden." and the abandon text shall follow on the next line. Both lines are painted inside the toast; the span's plain text alone does not show that.
- R17-3: WHEN the user restores an operation under a non-default `templates.op_summary`, the toast shall read "Restored to operation: " followed by that template's rendering of the target operation as `jj op restore` prints it, as plain text, including a `format_timestamp` override.
- R17-4: WHEN `templates.op_summary` is jj's default, the toast text shall equal today's and the op id shall stay mono.

## Implementation Notes

- `Templates::parse_op_summary(loader, current op)` parses `templates.op_summary` with the call's `[template-aliases]`; `Templates::op_summary` renders with it over the head `op_restore` loaded. The parse-error text is `template::parse_error`, shared with `parse_commit`. The summary is set on both paths (committed and "Nothing changed.").
- `Repo::precondition` runs `parse_op_summary` for `OPERATION_RESTORE` between `start_call` and the snapshot, so a broken template writes nothing, with a dirty working copy too. `Repo::op_restore` turns every `PreconditionError::Config` into `MutateError::Config`, not only the template's; the FFI code and context are the same either way.
- `config::op_summary_redefined` is the default check (any non-`ConfigSource::Default` layer with `templates.op_summary`).
- The `rebase.rs` and abandon `MutationResult` sites build with `..mutation_result(..)`, so they needed no new field.
- `graph_toasts.dart`: `_skippingHidden` (abandon's line, `l10n-ignore`) and `_lines` are shared by `_noOpText` and `_text`; `opVerb` uses one slot when the summary is plain text, two when the id stays mono, so `toastSpan` never sees an unfilled slot.
- `_maxLines` gives the toast the lines of its text before the warnings, at most 4, for a written abandon or op restore; every other toast keeps 1.
- The real-worker tests share a small `_ToastRepo` harness (a class rather than callback parameters, because `prefer_typedefs_for_callbacks` flags function-type parameters). It shows the toasts through `ShellToastView`; `expectLinesPainted` reads the `RenderParagraph`.
- `zs_toast.dart` keeps `Text.rich(softWrap: false, overflow: ellipsis)`. Flutter still wraps such a text at the available width, so a first line wider than the toast can take the place of a later line within `maxLines`.
- `.zs-toast.is-multiline` replaces a blank line in `overlays.css`, so the `overlays.css:NN` citations elsewhere stay right. The Toast hash in `_ds_bundle.js`'s header was already out of date; it is now the first 12 hex digits of `Toast.jsx`'s SHA-256, as the other entries are.
- The `# Errors` bullet of `zanshin_op_restore` says "the `op_summary` template": the doc-sync test reads a dotted name in such a bullet as an error code.

## Plan Change Log

### 2026-12-06 — Loopback 1 (bad_plan)

- **Triggering findings:** (1) `ZsToast` draws one line at a fixed 36 px, so the mixed abandon showed only the Skipping line and hid the "Abandoned …" text that shows today. The tests passed because they read `toPlainText()`. (2) A broken `templates.op_summary` was refused only after the pre-verb snapshot had written its operation. Smaller ones: user scope, `format_timestamp` alone, the no-op and the root summary untested; stale docs.
- **Amended:** Code Map (the toast control, the design files, `precondition`), Tasks (`ZsToast.maxLines`, painted-line witnesses, the template check before the snapshot, user config in the oracle, real-engine tests in place of the stand-in's copy, docs, design system), Acceptance Criteria (painted lines), Verification (`zanshin_ui`).
- **Known-bad state to avoid:** a `\n` in a `ZsToast` message without `maxLines`; a test of a multi-line toast that reads only the span's plain text; parsing `op_summary` only in the verb body.
- **KEEP** (worked, in the saved patch): `OpSummary { text, default_template }` on `MutationResult`; `config::templates_op_summary` / `op_summary_redefined`; `Templates::op_summary` through `OperationTemplateLanguage` and the shared `parse_error`; the two wire fields and their round-trip test; `opSummary` / `opSummaryDefault` in `mutation_result.dart`; `_skippingHidden` / `_lines` and the `opVerb` split in `graph_toasts.dart`; the `_ToastRepo` helper; which ids the abandon toast names stays "as today".

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 30 findings — high 0, medium 10, low 19, false 1, maybe-false 0
- findings:
  - `[medium]` `[defer]` blind-hunter: the mixed abandon's second line also names the skipped hidden commit as abandoned — real: `changeVerb` lists `action.ids`, the CLI and `result.abandonedChangeIds` only the visible ones. The approved criterion keeps the abandon text "as today", so it is Ralph's wording to change.
  - `[low]` `[defer]` blind-hunter: the mixed-abandon test checks the second line only by its prefix — real; which ids belong there is the deferred question above.
  - `[medium]` `[bad_plan]` blind-hunter: a broken `op_summary` is refused after the pre-verb snapshot — real: `precondition` runs `snapshot::run` before the verb body. Amended: the check runs before the snapshot.
  - `[medium]` `[bad_plan]` blind-hunter: the broken-template test uses only a clean working copy — real. Amended: dirty-copy test and an oracle refusal.
  - `[low]` `[defer]` blind-hunter: template diagnostics of `op_summary` are dropped, the CLI prints them at start-up — real (`cli_util.rs:2146`); the intent contract drops them, and `docs/rust-error-codes.md:220` lists the gap for display templates.
  - `[low]` `[bad_plan]` blind-hunter: `docs/ffi-abi.md` contradicts itself ("Not ported: … Restored to operation") — real. Amended: docs task.
  - `[low]` `[bad_plan]` blind-hunter: rustdoc, error-code table and `RepoHandle.opRestore` do not name the summary or the new refusal — real. Amended: docs task.
  - `[low]` `[bad_plan]` blind-hunter: the default-template widget test lacks the pinned-config skip — real. Amended.
  - `[low]` `[bad_plan]` blind-hunter: no test overrides `format_timestamp` alone — real. Amended: Rust and real-worker tests.
  - `[low]` `[bad_plan]` blind-hunter: the no-op and root summaries of the real engine are not asserted — real. Amended.
  - `[low]` `[bad_plan]` blind-hunter: the toast's plain-text branch has no test where a custom summary starts with the id — real. Amended: real-worker case (c).
  - `[low]` `[bad_plan]` blind-hunter: `GraphOpRestore.op`'s comment, pin-bump step 9 and the unrecorded rebase deferral are out of date — real. Amended: the comment; the other two are in `deferred:` (step 9 is an agent-context file).
  - `[medium]` `[defer]` edge-case-hunter: the abandon line names the skipped commit — same as the first row.
  - `[medium]` `[bad_plan]` edge-case-hunter: broken `op_summary` with a dirty copy commits the snapshot first — real, as above.
  - `[low]` `[bad_plan]` edge-case-hunter: a custom `op_summary` with a line break is cut after its first line — real (`maxLines: 1`). Amended: `ZsToast.maxLines`.
  - `[low]` `[bad_plan]` edge-case-hunter: the default-template test runs under the developer's own config — real, as above.
  - `[medium]` `[bad_plan]` edge-case-hunter: the abandon text on the second line is invisible — confirmed with a probe widget test: toast 36 px high, `didExceedMaxLines` true, no boxes for the second line. Amended: `ZsToast.maxLines` and painted-line witnesses.
  - `[medium]` `[bad_plan]` edge-case-hunter: the claim "writes no operation" holds only with a clean copy — real, as above.
  - `[low]` `[bad_plan]` verification-gap: no test of a real no-op `op restore` reads its summary — pre-verified. Amended.
  - `[low]` `[bad_plan]` verification-gap: `format_timestamp` alone is untested — pre-verified. Amended.
  - `[low]` `[bad_plan]` verification-gap: the empty-description, CRLF and `root()` toast tests test their own stand-in — pre-verified. Amended: literal stand-in, real-engine root test.
  - `[medium]` `[defer]` verification-gap: the abandon line names the skipped commit — same as the first row.
  - `[low]` `[defer]` verification-gap: `op_summary`'s diagnostics are dropped — same as blind-hunter's.
  - `[low]` `[bad_plan]` verification-gap: the default-template test lacks the pinned-config skip — real, as above.
  - `[medium]` `[defer]` intent-alignment: the second line follows reading A1 (all ids), not A2 (the visible ones) — same as the first row.
  - `[low]` `[reject]` intent-alignment: no production gesture makes a mixed abandon — true: every `GraphAbandon(…)` in `app/lib` passes one id. The story asks for the toast and a real-worker test, not a gesture; noted in the result.
  - `[low]` `[bad_plan]` intent-alignment: the custom-template tests use repo scope, the witness says user config — real. Amended: the oracle scenario uses the user config.
  - `[low]` `[bad_plan]` intent-alignment: `format_timestamp` alone is untested — as above. Amended.
  - `[false]` `[reject]` intent-alignment: the no-op restore toast follows a custom template too — not a deviation: the CLI prints the same rendered line before "Nothing changed.", and with jj's default the text is unchanged.
  - `[medium]` `[bad_plan]` intent-alignment: the broken-template refusal comes after the target resolves and only for op restore, diagnostics dropped — the order is real and amended. The check for every other command, and the diagnostics, are in `deferred:`.

### 2026-12-06 — Review pass (after loopback 1)
- verdicts: 32 findings — high 0, medium 8, low 20, false 4, maybe-false 0
- findings:
  - `[medium]` `[defer]` blind-hunter: the mixed abandon also names the skipped commit as abandoned — carried: the criterion keeps the text "as today"; in `deferred:`.
  - `[low]` `[defer]` blind-hunter: the mixed-abandon test checks the second line only by its prefix — carried: which ids belong there is the deferred question.
  - `[medium]` `[defer]` blind-hunter: the no-op toasts still hide their second line — real and older than this change; the story's boundary excludes them. Already in `deferred:`.
  - `[low]` `[reject]` blind-hunter: in a multi-line toast a line wider than the toast wraps and pushes a later line out — real (`RenderParagraph._adjustMaxWidth`). It needs a custom multi-line template with a line wider than the window allows, the cut shows an ellipsis, and the fix is a layout per line. Named as a residual risk.
  - `[low]` `[reject]` blind-hunter: a custom summary of five or more lines pushes jj's warnings past the fourth line — real, but only with such a template and a warning; a long one-line toast cuts its warnings the same way today. Named as a residual risk.
  - `[medium]` `[defer]` blind-hunter: the refusal of a broken `op_summary` shows only its headline — real: every refusal with several lines is cut by the one-line toast; in `deferred:` with the no-op toasts. The text is the CLI's, which does not name the key either.
  - `[low]` `[patch]` blind-hunter: the design system's `multiline` has no line limit and pads the buttons too — real. Fixed: the 8px sit on the text and the text stops at 4 lines, as in the widget; measured in the browser (36 / 52 / 86 px, six lines 86 px).
  - `[low]` `[defer]` blind-hunter: `op_summary`'s diagnostics are dropped — carried; in `deferred:`.
  - `[false]` `[reject]` blind-hunter: the docs suggest only "Reverted operation: …" is not ported — that sentence closes the section on `zanshin_op_restore`, `_op_revert` and `_op_integrate`; it makes no claim about undo and redo.
  - `[low]` `[reject]` blind-hunter: `op_restore` returns a config fault as `MutateError::Config`, other verbs as `Precondition` — real; the contract's matrix names `MutateError::Config`, the rustdoc says so, and the FFI code and context are the same.
  - `[low]` `[patch]` blind-hunter: no bridge test reads the new fields — real. Fixed: `op_verbs_test` asserts both on the root restore.
  - `[low]` `[reject]` blind-hunter: the oracle has no multi-line, unchanged or non-string case — real; the text comes from jj-cli's own engine, and the no-op and non-string cases have Rust tests.
  - `[low]` `[reject]` blind-hunter: `_ToastRepo` cleans up only when the test passes — real, but only after a test has already failed.
  - `[medium]` `[defer]` edge-case-hunter: the mixed abandon names the skipped commit — carried.
  - `[low]` `[reject]` edge-case-hunter: a line wider than the toast wraps — as above.
  - `[low]` `[reject]` edge-case-hunter: five or more lines plus warnings — as above.
  - `[medium]` `[defer]` edge-case-hunter: the no-op toasts' second line is cut — as above, in `deferred:`.
  - `[low]` `[patch]` edge-case-hunter: a one-line toast that replaces a two-line one sits too high, then jumps — reproduced: 8 px. Fixed: the slot's `Stack` aligns at the bottom; new test in `shell_toasts_test`.
  - `[low]` `[reject]` edge-case-hunter: `raw_escape_sequence()` in a custom template reaches the toast — real; the user writes the escape codes into the template on purpose, and the fix is a filter of its own.
  - `[low]` `[patch]` edge-case-hunter: the design system promises at most 4 lines and does not limit them — same entry as blind-hunter's; fixed.
  - `[medium]` `[defer]` verification-gap: the mixed abandon names the skipped commit — carried.
  - `[low]` `[reject]` verification-gap: a line wider than the toast wraps — as above.
  - `[low]` `[reject]` verification-gap: five or more lines plus warnings — as above.
  - `[medium]` `[defer]` verification-gap: the no-op toasts' second line is cut — as above, in `deferred:`.
  - `[medium]` `[defer]` intent-alignment: the second line names the skipped revision — carried.
  - `[low]` `[reject]` intent-alignment: no single test goes from the user config to the toast — real: `cargo make test-app` sets `JJ_CONFIG=""`, so the app tests have no user config. The oracle covers the user scope, the real-worker tests the repo scope through to the toast. Named in the result.
  - `[false]` `[reject]` intent-alignment: the no-op restore toast follows a custom template — carried: the CLI prints the same line.
  - `[low]` `[reject]` intent-alignment: no gesture makes a mixed abandon — carried; named in the result.
  - `[low]` `[reject]` intent-alignment: the toast stops at four lines and drops line breaks at the end — real and chosen here, so that a long template cannot fill the window. Named in the result.
  - `[false]` `[reject]` intent-alignment: criterion 2 has no new test — the exact-text abandon tests in `graph_toasts_test` fail if a line appears.
  - `[false]` `[reject]` intent-alignment: criterion 4's edge cases moved from the toast to Rust — the text is rendered there now; the root case has a Rust, an oracle and a bridge test.
  - `[low]` `[reject]` intent-alignment: surfaces the intent does not name (`maxLines`, the design system, the error variant) — they serve the painted second line and the matrix.

## Design Notes

Two wire fields rather than a nested table keep the Dart change to two fields. The flag is computed in Rust because only `zanshin-jj` sees the config layers. With jj's default template the rendering starts with `self.id().short()` (12 hex = `GraphOpRestore.operation`), so Dart splits off exactly that prefix:

```dart
final String? summary = result?.opSummary;
parts = summary == null ? [toastMono(colors, operation)]
    : result!.opSummaryDefault && summary.startsWith(operation)
    ? [toastMono(colors, operation), TextSpan(text: summary.substring(operation.length))]
    : [TextSpan(text: summary)];
```

The Skipping line string is shared by `_noOpText` and the abandon success case (one top-level helper next to `_noOpText`, keeping the `l10n-ignore` marker), so the pin-bump step (project-context.md step 9) still finds abandon's line in `graph_toasts.dart`.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle op_restore` -- expected: all pass (red first for `op_restore_custom_summary`)
- `cargo test -p zanshin-jj --lib template` and the new `--test it` module -- expected: pass
- `cargo test -p zanshin-ffi --lib envelope` -- expected: pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: generated files committed, no further diff
- `cargo make test-app test/features/graph/graph_real_repo_test.dart test/features/graph/graph_toasts_test.dart` (or `flutter test` in `app/` with the test-flutter task's env) -- expected: pass; then the other `app/test/features/graph` and `test/features/undo_timeline` suites
- `cd packages/zanshin_core && dart test test/worker/mutate_test.dart` with the test-core env -- expected: pass
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-core-analyze`, `dart format --set-exit-if-changed` on touched Dart files -- expected: clean
- `flutter test` in `packages/zanshin_ui` (the toast control and the design-token tests), `cargo make --allow-private test-ui-analyze`, the app's `test/features/shell`, `test/features/sync`, `test/features/home` toast users -- expected: pass
- The whole oracle, `cargo test -p zanshin-parity --test oracle`, because a verb changed -- expected: pass

Run every check in the foreground and wait for it. Write the checks and witnesses of this second version in place of the first version's lists below; keep a witness of the first version only if it still exists and you saw it red again or its change is untouched.

**Checks run (2026-12-06, second version):**
- `cargo test -p zanshin-jj -p zanshin-ffi` -- all passed (zanshin-ffi: 249 lib, 421 `it`; zanshin-jj: 474 lib, 1651 `it`, 1 ignored as before). The first run failed in `ffi_abi_doc_sync::every_index_row_names_exactly_the_error_codes_its_rustdoc_bullets_do` (the bullet above); fixed and rerun.
- `cargo test -p zanshin-parity --test oracle` (whole) -- 626 passed. The first run failed in `every_scenario_has_a_test`: the scenario count, now 547 with the two new ones; fixed and rerun.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` -- clean; `cargo fmt --all --check` -- clean.
- `cargo make codegen` -- a second run gives no further diff.
- `cargo make test-app "test/features/graph;test/features/undo_timeline;test/features/shell;test/features/sync;test/features/home;test/l10n;test/architecture;test/widgetbook"` -- 2618 passed.
- `flutter test` in `packages/zanshin_ui` -- 577 passed; `dart test test/worker/mutate_test.dart` in `packages/zanshin_core` with the test-core env -- 35 passed.
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` -- 0 findings each (five findings of the first run fixed); `dart format --set-exit-if-changed` on the touched Dart files -- clean.
- Visual check: catalogue on macOS, `graph/toast/tones` in night and paper, the two-line sample in the list and through Replay in the stack, compared with the design system's `Toast multiline` in the browser (52 px with two lines, 86 px with four): same shape, both lines inside the pill, the buttons centred. Three and four lines were looked at only in the design system, not in the app.
- Rerun by the orchestrating session before the review: oracle 626 passed; `op_restore_revert::` 16, `--lib template` 13, `--lib envelope` 66 passed; clippy, rustfmt and codegen drift clean; app graph toast, shell, sync and home tests 446 passed.
- After the review patches: `cargo make test-app "test/features/shell;test/features/graph/graph_toasts_test.dart;test/features/graph/graph_real_repo_test.dart"` -- 213 passed; `op_verbs_test` and `mutate_test` in `zanshin_core` -- 48 passed; `flutter test` in `packages/zanshin_ui` -- 577 passed; app, ui and core analyze steps -- 0 findings; `dart format` -- clean. The design system's toast measured in the browser (one line 36 px, two 52, four and six 86).
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

**Witnesses:**
- `shell_toasts_test`: "a one-line toast that replaces a two-line one sits at its final place from the start" -- red before the fix: `Expected: <880.0>  Actual: <872.0>`.
- `op_verbs_test`: "opRestore of the root operation leaves no working copy and warns" -- red with `opSummary` not decoded: `Expected: (000000000000 root(), true)  Actual: (null, true)`.
- `zs_toast_test`: "maxLines 2 paints both lines of the message inside a higher toast, its buttons centred; without it the toast stays 36 high" -- red with the parameter without effect: `didExceedMaxLines` `Expected: false  Actual: <true>`.
- `graph_real_repo_test`: "an abandon of a hidden commit and a visible change says the CLI's Skipping line, then what it abandoned" (R17-1) -- red with `maxLines` left at 1: `didExceedMaxLines` `Expected: false  Actual: <true>`. The text itself was red in the first version with `graph_toasts.dart` reverted: `Expected: an object with length of <2>  Actual: ['Abandoned 308ca4d6681b and xlywzrkx']`.
- `graph_real_repo_test`: "an op restore under a two-line op_summary that starts with the id and ends with a line break paints two lines, none of it in mono" -- red three ways: the line break at the end kept (`trailing characters: \n`), `maxLines` left at 1 (`didExceedMaxLines` `Actual: <true>`), the default-template flag ignored (`Expected: empty  Actual: ['7d1e3acad12a']`).
- `graph_real_repo_test`, red with the result's summary ignored in `opVerb`: "an op restore under a repo templates.op_summary and format_timestamp …" (R17-3; `Expected: '… custom stamp describe commit'  Actual: 'Restored to operation: 36179ff5f6dc'`), "… jj's default op_summary and a repo format_timestamp …" (the actual text lacks ` (stamp) d…`) and "… under jj's default op_summary …" (R17-4; the actual text lacks ` (2026-12-…`).
- `graph_toasts_test`: "the toast of a written op restore has a line per line of a custom op_summary, at most four; without an operation it keeps one" -- red without the limit (`Expected: <4>  Actual: <5>`) and without the `undoable` condition (`Expected: <1>  Actual: <3>`).
- `op_restore_revert::op_restore_with_a_broken_op_summary_refuses_before_the_snapshot` (R17-5, dirty working copy) -- red before the check moved: `assertion left == right failed: nothing written`.
- Oracle `op_restore_broken_summary` -- red before the check moved: `UNEXPECTED ops written  zanshin: 1  cli: 0`.
- Red with the rendering taken out of `op_log.rs`: oracle `op_restore_custom_summary` (`zanshin: <none>  cli: custom stamp describe commit`) and `op_restore_root` (`zanshin: <none>  cli: commit:root root()`); in `op_restore_revert` the earlier-operation, root, no-op, configured and `format_timestamp` tests (`expect` on the missing summary).
- First version, change untouched: `envelope::tests::ok_mutation_result_produces_mutation_result_envelope` -- red with the builder dropping the string (`left: None, right: Some("custom stamp describe")`); `op_restore_renders_the_configured_op_summary` -- red with `default_template` forced `true`.
- The `_Actions` stand-in in `graph_toasts_test.dart` answers an op restore with a literal summary in the default template's form; the variants that only tested the stand-in are gone.

## Auto Run Result

Status: built

**Summary.** An abandon that skipped hidden revisions now shows "Skipping {n} revisions that are already hidden." and its "Abandoned …" text on the next line, both visible. `op restore`'s toast shows the user's `templates.op_summary`, `format_timestamp` overrides included; with jj's default the text is as before and the op id stays in mono. A template that does not parse refuses the restore before anything is written, as the CLI does. Code commit: `f13c9e83`.

**Files changed.**
- `crates/zanshin-jj/src/{template,config,op_log,repo,mutate,lib}.rs` -- render the summary, detect jj's default template, check the template before the snapshot.
- `schemas/envelope.fbs`, `crates/zanshin-ffi/`, `packages/zanshin_core/lib/` -- `op_summary` and `op_summary_default` through the FFI to `MutationResult`, with the generated files.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- `maxLines`; one line stays 36 px.
- `app/lib/src/features/graph/{graph_toasts,graph_actions}.dart` -- the Skipping line, the rendered summary; the Dart copy of jj's template is gone.
- `app/lib/src/features/shell/shell_toasts.dart` -- toasts of different heights keep the slot's bottom edge.
- `design_system/` (Toast, `overlays.css`, bundle, readme), `app/widgetbook/folders/graph.dart` -- the toast with several lines. Not published to claude.ai.
- `docs/ffi-abi.md`, `docs/rust-error-codes.md`, tests in the touched crates and packages.

**Review.** Two passes with four lenses, 62 findings. The first pass (30) sent the plan back once: the toast control drew only one line, and a broken template was refused too late. The second pass (32): 3 entries patched (high 0, medium 0, low 3: the slot's alignment, the design system's line limit and padding, a bridge test), 5 items in `deferred:`, the rest rejected with the reason in its row of the Review Triage Log. The patches were applied by the orchestrating session, because a resumed subagent would have run in the background.

**Follow-up review recommended:** false (no high or medium entry patched).

**Verification.** See the checks and witnesses above; all targeted checks pass. The full gate and the coverage ratchet were not run (gate rule).

**Residual risks.**
- The second line of a mixed abandon also names the skipped revision ("as today", criterion 1); the CLI names only the abandoned ones. In `deferred:`, for Ralph. No gesture in the app makes a mixed abandon today: the test runs the action directly.
- The story asks for a real-worker test with the template in the user config. The app tests have no user config (`JJ_CONFIG=""`), so the real-worker tests use the repo config and the parity oracle the user config.
- A toast shows at most four lines. With a custom template of several lines, a line wider than the toast wraps and can push a later one out; from five lines on, jj's warnings are cut too.
- One core test run lacked the pinned `XDG_CONFIG_HOME` and left `~/.config/jj/repos/1a211ce6f2cf38c7d05c` behind (the config of a deleted test repository). It is harmless and can be deleted.
