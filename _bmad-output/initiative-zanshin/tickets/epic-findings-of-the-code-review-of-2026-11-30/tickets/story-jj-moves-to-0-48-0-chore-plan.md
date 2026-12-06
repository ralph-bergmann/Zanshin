---
title: 'jj moves to 0.48.0'
type: chore
ticket: '46'
created: '2026-12-05'
status: done
baseline_revision: 'aca9cf9b576e11753c16735717a1af6bbea6989c'
route: full
route_source: auto
risk: high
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
      New jj 0.48.0 setting `git.confirm-before-push` (always / never / on-multiple, default never) is not offered: the push flow has no confirm step and Zanshin does not read the setting.
    evidence: |-
      CHANGELOG 0.48.0 New features; cli/src/commands/git/push.rs:583-596 @ v0.48.0. Ticket scope item 4: listed for Ralph, not built.
    resolved: >-
      2026-12-06 — ticketed (Ralph): Story 15.1.
  - summary: >-
      Coloured graph lines (`graph line0`..`line11` labels) and the gap where graph lines cross are not offered.
    evidence: |-
      CHANGELOG 0.48.0; terminal rendering of `jj log`; the app draws its own graph. Ticket scope item 4.
    resolved: >-
      2026-12-06 — ticketed (Ralph): Stories 15.3 and 15.4, with a design round and a Settings page.
  - summary: >-
      `jj run --keep-changes` is not offered; Zanshin has no `run` verb.
    evidence: |-
      CHANGELOG 0.48.0 New features. Ticket scope item 4.
    resolved: >-
      2026-12-06 — decided (Ralph): not built for now.
  - summary: >-
      Template additions are not used anywhere yet: `with()`, branch-type-preserving `if()` / `try()`, `AnnotationLine.hunk_index()`, the detailed template's tag lines.
    evidence: |-
      CHANGELOG 0.48.0 New features; jj's template engine comes with the jj-cli bump, but no Zanshin surface reads these. Ticket scope item 4.
    resolved: >-
      2026-12-06 — decided (Ralph): not built for now.
  - summary: >-
      `workspace add`'s status line and hint when the default parents differ from the working copy's parents are not shown.
    evidence: |-
      cli/src/commands/workspace/add.rs:265-276 @ v0.48.0 writes them to `ui.status()` / `ui.hint_default()`: terminal chatter, no warning. The parents themselves are ported.
    resolved: >-
      2026-12-06 — decided (Ralph): not built for now.
  - summary: >-
      The clone's status line "Remote repository uses the {name} object format. Retrying with it." is not shown.
    evidence: |-
      cli/src/commands/git/clone.rs:290-294 @ v0.48.0 writes it to `ui.status()`; the retry itself is ported.
    resolved: >-
      2026-12-06 — decided (Ralph): not built for now.
  - summary: >-
      `jj gerrit upload` changes of 0.48.0 do not apply: Zanshin has no gerrit verb.
    evidence: |-
      CHANGELOG 0.48.0 Breaking changes and New features (gerrit upload set, signing).
    resolved: >-
      2026-12-06 — decided (Ralph): not built for now.
  - summary: >-
      `jj interdiff --from/--to` with revsets of several revisions (squashed first) is not offered: Zanshin's interdiff takes one revision per side.
    evidence: |-
      CHANGELOG 0.48.0 New features; cli/src/commands/interdiff.rs @ v0.48.0. A new capability, not a changed refusal on Zanshin's single-revision API.
    resolved: >-
      2026-12-06 — ticketed (Ralph): Story 15.2, backend now, a screen later.
---

<intent-contract>

## Intent

**Traces:** R17

**Problem:** Zanshin pins jj 0.47.1. jj 0.48.0 (released 2026-12-03) changes behaviour Zanshin replicates: `bookmark move` / `bookmark set` move backwards or sideways with a warning instead of refusing, `git push` checks commits in `immutable()` too, `workspace add` defaults its parents to `revsets.workspace-add`, `git clone` takes the remote's object format, and several fixed bugs touch Zanshin's verbs. Every later story should be built against 0.48.0.

**Approach:** Bump all jj crates to `=0.48.0` and absorb the jj-lib API changes inside `zanshin-jj` (plus `test-helpers`, `xtask`). Port each observable 0.48.0 change against the CLI at `v0.48.0`, test-first, with parity-oracle scenarios where the oracle can see it. Remove the app's `--allow-backwards` switch everywhere; the new warning reaches the app's toast through the existing warning path.

## Boundaries & Constraints

**Always:**
- Read jj at the tag: `git -C ../jj show v0.48.0:<path>`, `git -C ../jj diff v0.47.1 v0.48.0 -- <path>`. Replicate the CLI's observable behaviour (refusals, warnings and their order, written state, op-log); not its terminal chatter (`ui.status`).
- jj's texts verbatim: warning `Moving bookmarks backwards or sideways: <names joined by ", ">` (move: names in matched view order; set: argument order), pushed BEFORE `Target revision is empty.`.
- A new warning or error code goes into `docs/rust-error-codes.md` in the same change.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Note for the witness rule on the bump itself: a scenario that turns red only because the pin moved (the CLI side changed) is seen red by running it after the pin bump and before the port.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No new settings or UI for 0.48.0 features (`git.confirm-before-push`, colored graph lines, `jj run --keep-changes`, template additions): they go to `deferred:`.
- Story 14.17's other items stay out.
- No ledger entry to hide a divergence that a port can close; no lowering of `coverage-baseline.txt`.
- Don't sweep untouched `@ v0.47.1` comment citations; cite `v0.48.0` in lines you write or rewrite.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R17-a | Backwards bookmark move | `b-mark` at B, `bookmark move b-mark --to A` (A ancestor of B) | moved; one warning `Moving bookmarks backwards or sideways: b-mark` | no refusal |
| R17-b | Backwards set onto empty commit | `bookmark set b-mark -r <empty ancestor>` | moved; backwards warning, then `Target revision is empty.` | — |
| R17-c | Advance backwards | `bookmark advance` with a backwards candidate | still refused (advance.rs unchanged at v0.48.0) | `jj.invalid_input` as today |
| R17-d | Push immutable undescribed | `immutable_heads()` covers a commit with empty description not on the remote; `git push -b <it>` | refused as the CLI refuses it | same refusal/hint as the mutable case |
| R17-e | Push immutable already on remote | the commit is in the remote's old heads | not checked; pushes | — |
| R17-f | Push to several remotes, one empty | two remotes, only one has updates | pushes; op description names only `git remote <the one>` | no failure (jj-lib fix) |
| R17-g | Workspace add without `-r` | `@` on a mutable chain over an immutable trunk | new `@` on `heads(::@ & immutable())` | — |
| R17-h | Workspace add, `revsets.workspace-add = "@-"` | user config set | new `@` on `@-` | — |
| R17-i | Workspace add, bad / empty `revsets.workspace-add` or no working copy | current workspace has no `@`, or revset errors/resolves empty | refused | hint ``Use `--revision` to specify parent revisions.`` |
| R17-j | Clone a SHA-256 remote, no `object_hash` | `git init --object-format=sha256` remote | clone succeeds with SHA-256 store | retry after removing `.jj` (and `.git` if colocated) only |
| R17-k | Clone with mismatching `object_hash` | `object_hash = sha1`, remote SHA-256 | refused | hints: object-format hint, then ``Remove `--object-hash` to clone with the remote's object format.`` |
| R17-l | Clone destination | `https://h/u/repo.git/`, `/.git/`, `abc/.git/.git` | `repo`, none, `.git` (CLI's table) | — |

</intent-contract>

## Code Map

Paths from the repo root. Investigation of 2026-12-05 (trial `cargo check` with the pin moved: ~54 errors in `zanshin-jj` lib, more in `test-helpers`/`xtask`).

- `Cargo.toml` -- `[workspace.dependencies]`: bump `jj-lib`, `jj-cli` and the split crates to `=0.48.0`; ADD `jj-config`, `jj-local-working-copy`, `jj-simple-stores`, `jj-working-copy` (13 jj crates now); `jiff = "=1.0.3"` (jj 0.48's lock resolves jiff 1.0.3 for jj-lib); fix the "0.47" wording in the WHY comments. gix stays `=0.90.0`.
- `crates/zanshin-parity/Cargo.toml:24-39` -- list the four new crates with `workspace = true` (pin test `oracle/main.rs:656` checks every `jj-*` crate in `Cargo.lock`).
- jj-lib API breaks (mechanical): `rewrite_commit`/`new_commit`/`reparent()`/`store().get_commit*` builders now return futures (`.block_on()` / pollster, as the crate already does elsewhere); `revset evaluate()` is async; `StoreFactories` moved (`jj_lib::store_factories`); `working_copy::create_and_check_out_recovery_commit` moved; `MergedTree::trees` private; `to_file_merge` gone/renamed; `jiff::Zoned` → jiff 1.x API; `ConfigResolutionContext` gained `commit_backend_name` (set it from `jj_lib::store_factories::read_commit_backend_type(repo_path).ok()` at `crates/zanshin-jj/src/config.rs:1076-1083`, as the CLI does: this ports `--when.commit-backends`); `GitImportError::GitRepoAtWorkdir` new (map to `Backend` at `git.rs:214-220`). Files with errors: commit.rs, commit_meta.rs, commit_views.rs, config.rs, diffedit.rs, file.rs, git.rs, graph.rs, metaedit.rs, mutate.rs, op_support.rs, push.rs, resolve.rs, restore_tree.rs, revset.rs, revset_search.rs, select_tree.rs, simplify_parents.rs, snapshot.rs, squash_split.rs, stale.rs, wc_ops.rs, workspace_add.rs, workspace_ops.rs; `crates/test-helpers/src/lib.rs:245-557`; `crates/xtask/src/tasks/gen_fixture.rs:432,556`. Also re-diff the ported move planner (`rebase.rs` vs `lib/src/rewrite.rs`), `revset.rs::render_span`, `cli_command.rs` (pin-bump steps 6-7).
- `crates/zanshin-jj/src/version.rs:10` -- `JJ_LIB_VERSION = "0.48.0"`.
- `crates/zanshin-jj/src/bookmark_ops.rs` -- move: `BackwardsRefusal` built ~621-651, refused through `point_bookmarks` ~529-575 (`None` branch = move); set: refusal ~990-1004. Advance keeps its refusal (`Some(refusal)`, `advance.rs:175`). Warnings go to the sink before the empty-target push (~568, ~1001), so order is safe.
- `crates/zanshin-jj/src/warning.rs:78` -- add a `WarningKind` next to `BookmarkTargetEmpty`; `crates/zanshin-ffi/src/envelope.rs:294,1902` -- its code (`jj.bookmark_moved_backwards`); `packages/zanshin_core/lib/src/ffi/zanshin_warning.dart:97,370` -- the Dart constant + known-codes list.
- `allow_backwards` parameter: `bookmark_ops.rs:446` (`MoveOptions`), `repo.rs:3279-3415`, `crates/zanshin-ffi/src/bookmark_ops.rs:119-577`, `schemas/envelope.fbs:1222,1257`, Dart `ffi/bookmark_ops.dart:83-144`, `worker/repo_handle.dart:2676-2774`, `worker/worker_command.dart:1687-1787`, `worker/zanshin_worker.dart:3062-3163,4741,4765`.
- `drop_actions.rs:147-149,587-588` (`allow_backwards_needed`), `schemas/envelope.fbs:2441`, Dart `ffi/drop_actions.dart:248-398` -- the row flag that drives the app's "backwards or sideways" pill and drag ghost warning.
- `crates/zanshin-jj/src/push.rs` -- `CommitsValidator` 683-786 (`immutable_heads` field 687, resolution 704-708, `.union` 740, `known_heads` 698-703), `Planner.immutable_heads` 925/1661-1671, `PushPlan::description` 855-865, nothing-changed early return 2270-2290, `sign_on_push_revset` 2292, `push_remotes` 2413-2453, `push_error` 2126; `remotes.rs:494-495` (fetch errors).
- `crates/zanshin-jj/src/workspace_add.rs:154-167` -- parents default (0.47.1 logic); `resolve_some_revsets` at 311; `config.rs:1962` (`revsets_bookmark_advance_to`, model for a `revsets.workspace-add` reader; the default arrives through `CLI_DEFAULTS` = `jj_cli::config::default_config_layers()`); `bookmark_ops.rs:659` `with_advance_hint` (model for appending a hint).
- `crates/zanshin-jj/src/creation.rs` -- `CloneOptions.object_hash: Option<_>` 93, `effective_object_hash` 115/439, `clone_into_workspace` 453, `clean_up` 486, `fetch_error` 363-378 (maps `Subprocess(_)` to a network error and loses `is_object_format_mismatch()`; check it at ~695 before mapping); `convert.rs:640-647,670-678` (`git init` external/colocate: 0.48 runs `gix::open(path)` and `.head()` first, refusing "Failed to open git repository" before `.jj` is created — reftable).
- `crates/zanshin-jj/src/snapshot.rs:884` (`has_jjconflict_entries` → `!tree.has_conflict() && tree.has_dir(".jjconflict-side-0")`), `:913-917` (0.48 `import_export_git_refs` also calls `try_reset_git_head` before `export_refs` when the import changed nothing); `config.rs:1178,1189` deprecated-config wording (`remove {old} (ignored because {new} is set)`, `replace {old} with {new} = [..]`).
- `crates/zanshin-jj/src/commit_views.rs` -- interdiff; 0.48 lets `--from`/`--to` resolve to several revisions (squashed).
- `app/lib/src/features/graph/graph_move_sheet.dart` -- `_allowBackwards` 25, `graphMoveAction` 30-37, `_KindNote` 254-290, `_AllowSwitch` 295-338 (`move-sheet-allow`), controller `allow`/`toggleAllow`/`blocked()` 375-513, `_needed` 612, `_MoveRow` pill + tooltip 744-748.
- `app/lib/src/features/graph/graph_actions.dart:519-547,1163-1174` (`GraphBookmarkMove.allowBackwards`), `graph_drag.dart:940-953` (`_dropRow`), `graph_card_menu.dart:165-200,359-374`.
- `app/lib/l10n/app_en.arb` -- `moveSheetAllowBackwards` 1991, `moveSheetBlocked` 1993, `moveSheetDirectionTooltip` 1978, `dragBackwardsWarning` 1268 (description); regenerate with `flutter gen-l10n` in `app/`.
- `app/widgetbook/folders/materials.dart:131-143`, `graph.dart:2402,2441`; `test-fixtures/commands/drop-menu.txt:9`, `card-menu.txt:17` (read by `graph_drag_test.dart:150`, `graph_card_menu_test.dart:465`, oracle `drop_menu_commands.rs`, `card_menu_commands.rs`).
- Warning display: `GraphOutcome.warnings` → `graph_toasts.dart:200` → `shell_toasts.dart:830 toastWithWarnings` (jj's text verbatim, warn colour). No app code change needed; test model: `app/test/features/graph/graph_toasts_test.dart:239`.
- `app/lib/src/features/projects/projects_item.dart:196-207` `cloneDestinationFor` (0.47 logic); test `app/test/features/projects/projects_tree_test.dart:151-152`.
- `app/lib/src/links.dart:8` -- `jjDocumentationUrl` → `v0.48.0`, and its tests (`app/test/app/menu/app_menu_model_test.dart:404`, `revset_configs_window_test.dart:588`).
- Parity oracle (`crates/zanshin-parity/tests/oracle/`): scenarios are `Scenario` structs (`scenarios.rs:82`, `simple` 109), registered in `parity!` (`main.rs:42`, count asserted at `main.rs:627`). Warnings compared as counts. Push scenarios via `push(...)` in `git_scenarios.rs:468` with `REMOTE`/`PUSHED`. 0.47.1-encoded scenarios: `bookmark_move_backwards_refused` 3351, `_allowed` 3364, `bookmark_set_backwards_refused` 3794, `_allowed` 3799, `bookmark_move_names_and_from` 3598, setup of `bookmark_move_conflicted_to_descendant` 3619-3632 (uses `--allow-backwards`: still accepted by the CLI as a hidden no-op), `bookmark_advance_backwards_refused` 3695 (stays), push `push_immutable_heads_none` 976, `push_sign_on_push_revset` 940, `workspace_add_*` 1857-3254, `STALE_FROM_WS2` 368 (its comment assumes ws2's `@` lacks `c.txt`), ledger `ledger.rs:70` (six `*_unresolvable_immutable` entries, `cli: "7"` warnings).
- Docs: `CLAUDE.md:35-36`, `_bmad-output/project-context.md` (§ Pin bump "all nine jj crates" → thirteen and the list; `jj-lib =0.47.1`; reference-tag lines 1013-1023), `docs/rust-error-codes.md` (move/set backwards refusal text → the warning code), `docs/ffi-abi.md:1819,2140`.

## Tasks & Acceptance

**Execution:**
- [x] `Cargo.toml`, `crates/zanshin-parity/Cargo.toml`, `Cargo.lock` -- pin bump (13 crates, jiff 1.0.3) -- step (1) of the pin bump.
- [x] `crates/zanshin-jj/src/*`, `crates/test-helpers/src/lib.rs`, `crates/xtask/src/tasks/gen_fixture.rs`, `crates/zanshin-jj/src/version.rs` -- absorb the API changes, no behaviour change; then `cargo test -p zanshin-jj`, `-p zanshin-ffi`, and the full oracle once to triage (record which scenarios go red only because of the CLI move — these are witnesses).
- [x] `crates/zanshin-jj/src/bookmark_ops.rs`, `warning.rs`, `repo.rs`, `crates/zanshin-ffi/src/{bookmark_ops,envelope}.rs`, `schemas/envelope.fbs`, Dart bridge files -- move/set warn instead of refusing; remove the `allow_backwards` parameter from the typed API, FFI request tables and Dart (the CLI flag is a hidden no-op slated for deletion; a caller that cannot change anything has nothing to pass); new warning code in Rust, FFI and `zanshin_warning.dart`; advance unchanged.
- [x] `crates/zanshin-jj/src/drop_actions.rs` + schema + Dart `ActionOutcome` -- rename `allow_backwards_needed` to `moves_backwards` (doc: the move is not a fast-forward, so jj warns); rows are `Available`.
- [x] `crates/zanshin-jj/src/push.rs`, `remotes.rs` -- validator without `immutable_heads`, `known_heads` + root; `retain` remotes with updates for the description and the push loop (keep the classification output of empty remotes); dry run with nothing to push reports a dry run, not "Nothing changed."; a real run with nothing to push still reads `revsets.git-sign-on-push` before finishing (as 0.48 does); object-format-mismatch hint on fetch/push errors (text from `git -C ../jj show v0.48.0:cli/src/command_error.rs`).
- [x] `crates/zanshin-jj/src/workspace_add.rs`, `config.rs` -- `revsets.workspace-add` default with the `--revision` hint; no root fallback.
- [x] `crates/zanshin-jj/src/creation.rs`, `convert.rs` -- clone object-format retry and the explicit-`object_hash` hints; `git init` external/colocated pre-check with `gix::open` + `head()`.
- [x] `crates/zanshin-jj/src/snapshot.rs`, `config.rs`, `commit_views.rs` -- `try_reset_git_head` on a no-change import, `.jjconflict` check, deprecated-config wording, `commit_backend_name`; interdiff: when the typed API resolves `from`/`to` from revset text and refuses several revisions, port the squash-of-several; when it takes single ids only, record it in `deferred:`.
- [x] `crates/zanshin-parity/tests/oracle/*` -- rename `bookmark_move_backwards_refused`/`bookmark_set_backwards_refused` to `*_warns` (Done, one warning); keep `*_allowed` with the CLI's `--allow-backwards` argv against Zanshin without the flag (shows the no-op); new scenarios `push_immutable_undescribed_refused` (immutable via `revset-aliases."immutable_heads()"` user config, refused on both sides), `push_immutable_on_remote_pushes`, `workspace_add_default_immutable_ancestor` (`@` above a mutable commit over an immutable trunk, no `-r`), `workspace_add_revset_config` (`revsets.workspace-add = "@-"`), a clone of a SHA-256 remote if the oracle's clone harness can build one; update `parity!` and the count; triage every other red scenario (port, or re-baseline with reason); update `drop_menu_commands.rs` doc.
- [x] `crates/zanshin-jj/tests/it/*`, `crates/zanshin-ffi/tests/it/*` -- adjust the backwards tests; real-repo tests for multi-remote push with one empty remote, push dry run with nothing to push, clone of a SHA-256 remote (+ mismatch hints), `git init` of a reftable repo (`git init --ref-format=reftable`; if the local git cannot make one, `deferred:` with the reason).
- [x] `app/lib/src/features/graph/{graph_move_sheet,graph_actions,graph_drag,graph_card_menu}.dart`, `app/lib/l10n/app_en.arb` (+ regenerated localizations), widgetbook folders, `test-fixtures/commands/{drop-menu,card-menu}.txt` -- no switch, no `--allow-backwards`, Move enabled for a backwards row; keep the "backwards or sideways" pill as information with a tooltip saying jj moves it and warns (new ARB text, `@` description); keep the drag ghost warning (still true); drop `moveSheetAllowBackwards` and `moveSheetBlocked`.
- [x] `app/lib/src/features/projects/projects_item.dart` -- `cloneDestinationFor` as 0.48's `clone_destination_for_source`, with its test table.
- [x] `app/lib/src/links.dart` + tests, `CLAUDE.md`, `_bmad-output/project-context.md`, `docs/rust-error-codes.md`, `docs/ffi-abi.md` -- tag `v0.48.0`, thirteen crates, the new warning code, the removed refusal.
- [x] `cargo make codegen` after the schema/FFI change; commit what it generates.
- [x] Plan `deferred:` -- `git.confirm-before-push`, colored graph lines, `jj run --keep-changes`, template additions (`with()`, typed `if`/`try`, `AnnotationLine.hunk_index()`), `workspace add`'s status message when the default differs from the wc parents, `jj gerrit upload` changes if Zanshin has no gerrit verb, interdiff if not ported.

**Acceptance Criteria:**
- R17: WHEN the workspace builds, every jj crate in `Cargo.lock` shall be `0.48.0` and pinned exactly, and the oracle's pin test shall pass.
- R17: WHEN a bookmark is moved or set backwards or sideways (via the FFI, the move sheet, a drag or the card menu), the system shall move it and return the warning `Moving bookmarks backwards or sideways: <names>`, which the app shows in the action's toast.
- R17: WHEN the move sheet or Move to… shows a backwards row, the system shall show no `--allow-backwards` switch and keep Move enabled.
- R17: WHEN the app shows or runs a bookmark command, the command shall not contain `--allow-backwards`.
- R17: WHEN `bookmark advance` meets a backwards candidate, the system shall still refuse it.
- R17: WHEN the parity oracle runs at 0.48.0, every scenario shall pass, including a backwards move (warning, no refusal), a push of an immutable commit with an empty description (refused as the CLI refuses it), and `workspace add` without `-r`.
- R17: WHEN `git clone` targets a SHA-256 remote without an object hash, the system shall clone it with SHA-256.

## Implementation Notes

- Implemented by the step-03 subagent; the orchestrator finished verification, fixed two app tests (below) and added the toast test.
- `allow_backwards` is gone from `zanshin-jj`, the FFI tables, `zanshin_core` and the app; `drop_actions`' row flag is `moves_backwards`. The new warning code is `jj.bookmark_moved_backwards` (Rust `WarningKind::BookmarkMovedBackwards`, Dart `ZanshinWarningCode.bookmarkMovedBackwards`). `bookmark advance` keeps its refusal (text without a hint, as at v0.48.0).
- Push: the commit checks run on `known heads + root .. new heads`; a remote with nothing to push is not contacted and not named in the description; "Nothing changed." moved after the sign step, so a real run reads `revsets.git-sign-on-push` first; a dry run with nothing to push reports `dry_run`, not `nothing_changed` (the app does not read `nothing_changed` of a push).
- Fetch and push errors of a remote with the other object format carry the CLI's hint; the clone retries once with the other format unless `object_hash` was given (then both hints).
- `git init` over an existing Git repository refuses a reftable or broken `HEAD` before `.jj/` exists (`convert.rs::check_git_head`).
- Snapshot: an unchanged refs import resets Git HEAD before exporting; the `.jjconflict` warning checks for a `.jjconflict-side-0` directory. Config: new deprecated-config wording; `commit_backend_name` feeds `--when.commit-backends`. Interdiff: unmatched paths are checked against the two compared trees (`interdiff.rs:124-130` @ v0.48.0).
- Oracle: `push_all_one_remote_left_empty` is Done now (jj 0.48 fixed the empty-remote push on both sides); the two `git_colocation_*_child` setups add the workspace with `-r @-` so they keep covering the write path under the new `workspace add` default. Scenario count 539.
- App: the move sheet's pill tooltip is "jj moves it there and shows a warning." (a sentence, as the tooltip rule asks; `tooltip_sentences_test` caught the first wording without a period). `remote_sync_test` expected `nothingChanged` on a dry run with nothing to push; it now expects `dryRun` (jj 0.48).
- Not swept: untouched comments that cite `@ v0.47.1` / `v0.46.0` (e.g. `docs/ffi-abi.md:1814`).
- Fixed bugs of the 0.48.0 changelog with no port: the colocated `--ignore-working-copy` / `--at-op` export fix (Zanshin has neither flag; its pre-verb snapshot always runs on the current operation), and the directory/file conflict fixes (inside jj-core's tree merge, which Zanshin gets with the bump). The `jj fix -r` refusal does not apply: Zanshin's `fix` takes sources only.
- Review patches (orchestrator): workspace-add docs in `schemas/envelope.fbs`, `crates/zanshin-ffi/src/workspace.rs` and `RepoHandle.workspaceAdd` name `revsets.workspace-add` and its hint; `nothing_changed` docs say a dry run sets only `dry_run`; `bookmark_ops::set` doc drops "fail-fast"; `import_export_git_refs` doc cites v0.48.0 and the HEAD reset; `docs/rust-error-codes.md` citations; `cloneDestinationFor` proposes no name for `.` / `..` (witness: `projects_tree_test` cloneDestinationFor, `Expected: <null>, Actual: '.'` before the guard). `cargo make codegen` rerun.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 12, false 7, maybe-false 0
- findings:
  - `[low]` `[patch]` Blind: workspace-add docs (schema, generated code, `RepoHandle.workspaceAdd`, FFI doc) still said "the parents of the current `@`" — updated to `revsets.workspace-add` and its `--revision` hint; codegen rerun.
  - `[low]` `[patch]` Blind: `nothing_changed` docs did not say a dry run never sets it — schema, `git_push_result.dart`, `docs/ffi-abi.md` updated.
  - `[low]` `[patch]` Blind: `bookmark_ops::set` doc still said "fail-fast" — dropped.
  - `[low]` `[patch]` Blind: `import_export_git_refs` doc cited v0.47.0 and "only when the export changed the view" — rewritten for v0.48.0 (HEAD reset or export); the code mirrors `cli_util.rs:1736-1765` @ v0.48.0 line for line, so no extra op-log test.
  - `[false]` `[reject]` Blind: move sheet "lost its warning about the consequence" — the removed line was "turn on the switch to allow it", not a consequence warning; the backwards pill and tooltip stay, and jj's warning shows in the toast after the move.
  - `[low]` `[reject]` Blind: clone retry keyed on the hint text — a wording change turns `clone_sha256_remote` and `a_clone_of_a_sha256_remote_without_object_hash_uses_sha256` red; a typed marker would change the public `RepoError`.
  - `[low]` `[reject]` Blind: SHA-256 / reftable tests need a recent git — the gate runs on one machine with a git that has both (the tests passed); guards add branches for an environment that does not exist here.
  - `[low]` `[reject]` Blind: no oracle scenario for the `workspace add` refusals, the reftable refusal or the warning order — covered by `zanshin-jj` tests with texts from the CLI source; the oracle counts warnings and cannot read their order.
  - `[false]` `[reject]` Blind: unreachable error branch for `RepoPath::from_internal_string(".jjconflict-side-0")` — project-context forbids `expect` on FFI-reachable paths; mapping the error is the rule-conformant form.
  - `[low]` `[patch]` Blind: citation mismatch (`set.rs:89-96` vs `85-95`) and the `bookmark_target_empty` row's "after the backwards check" — both fixed in `docs/rust-error-codes.md`. The same finding's "two lines over 120" in `scenarios.rs` is false: the file has 25 such lines and rustfmt does not wrap comments.
  - `[low]` `[patch]` Edge: `cloneDestinationFor('.')` / `'..'` proposed `.` / `..` — returns null now (test seen red first).
  - `[low]` `[reject]` Edge: the `--revision` hint is not added to a backend error of the default revset — the CLI hints every error, but a backend failure while evaluating a revset is rare and the fix needs a hints channel on `Backend`.
  - `[low]` `[reject]` Verification-gap (other finding): same claim as the previous row — same reason.
  - `[low]` `[reject]` Intent: the toast witness injects the warning rather than driving a backwards move through the picker — each link is tested at its own level (picker: no switch, Move on; real worker: the warning arrives; toast: the warning shows); one chained widget test would need the whole graph harness.
  - `[false]` `[reject]` Intent: "Move to…" has no backwards witness — Move to… is the typed-revision name sheet, which never had a switch; "Move existing here…" opens the picker, which is tested.
  - `[false]` `[reject]` Intent: removing `allow_backwards` instead of a no-op field — the CLI ignores the flag; the oracle's `*_allowed` scenarios show Zanshin without it equals the CLI with it (Design Notes).
  - `[false]` `[reject]` Intent: colocated `--at-op` and directory/file conflict fixes unrecorded — no code defect: Zanshin has no `--at-op` / `--ignore-working-copy`, and the conflict fixes live in jj-core; now recorded in Implementation Notes.
  - `[false]` `[reject]` Intent: `--when.commit-backends` built though it is a new feature — jj-lib's `ConfigResolutionContext` requires the field, and filling it is how the CLI resolves config; it adds no setting or UI.
  - `[false]` `[reject]` Intent: `cargo make test` not run — this run's gate rule forbids it; the story loop runs it after the last story.

## Design Notes

- Removing `allow_backwards` rather than keeping a no-op parameter: the CLI hides the flag and deletes it in a later release; a typed parameter that changes nothing is dead surface. The oracle's `*_allowed` scenarios still pass the flag to the CLI, which shows that Zanshin without it behaves like the CLI with it.
- The pill stays because the row still predicts jj's warning; the field rename (`moves_backwards`) says what it now means.
- Order matters: do the pin bump and API absorption first, run the oracle, and keep its red list — each red scenario caused by the CLI's move is a witness seen failing before its port.

## Verification

**Commands:**
- `cargo check --workspace --all-targets` -- expected: no errors
- `cargo test -p zanshin-jj`, `cargo test -p zanshin-ffi`, `cargo test -p test-helpers`, `cargo test -p xtask`, `cargo test -p zanshin-mcp` -- expected: green
- `cargo test -p zanshin-parity --test oracle` -- expected: green, pin test included
- `cargo clippy --workspace --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: generated files committed, no further diff
- `flutter test` in `app/`, `dart test` in `packages/zanshin_core` (after building the cdylib as its tests need), `cargo make --allow-private test-dart-analyze` (app) and `cargo make --allow-private test-core-analyze` (zanshin_core), `dart format --set-exit-if-changed` on touched Dart packages -- expected: green

**Verification notes (2026-12-06):**
- `cargo test -p zanshin-jj` -- 472 unit + 1637 integration passed (1 ignored: the pre-existing large-fixture benchmark).
- `cargo test -p zanshin-ffi -p test-helpers -p xtask -p zanshin-mcp` -- all green (zanshin-ffi 421 passed).
- `cargo test -p zanshin-parity --test oracle` -- 618 passed, pin test included.
- `cargo clippy --workspace --all-targets -- -D warnings`, `cargo fmt --all --check` -- clean.
- `cargo make codegen` -- rerun, no further diff.
- `cargo make --allow-private test-core` (zanshin_core, real cdylib) -- 1248 passed.
- `cargo make test-app` -- first run 2 failures (`tooltip_sentences_test`, `remote_sync_test`, fixed as noted above); rerun of `test/l10n`, `remote_sync_test`, `graph_move_sheet_test`, `graph_toasts_test` -- 64 passed. The rest of the app suite passed in the first run (3297 passed).
- `test-dart-analyze`, `test-core-analyze` -- 0 findings; `dart format --set-exit-if-changed` -- 0 changed in `app` and `zanshin_core`.

**Witnesses** (each seen failing without its change):
- Oracle `bookmark_move_backwards_warns`, `bookmark_move_backwards_allowed`, `bookmark_set_backwards_warns`, `bookmark_set_backwards_allowed` -- with the 0.47 refusal put back in `bookmark_ops.rs` for one run: `UNEXPECTED outcome` (ledger.rs:50) on all four; green again after restoring.
- Oracle `push_all_one_remote_left_empty` -- after the pin bump: both sides Done where the scenario expected Refused.
- `zanshin-jj` `bookmark_move::move_backwards_and_sideways_moves_with_one_warning_in_view_order`, `set_backwards_onto_an_empty_ancestor_warns_backwards_then_empty` -- "Refusing to move bookmark backwards or sideways: b-mark" before the port.
- `zanshin-jj` `push::an_immutable_commit_without_description_is_rejected`, `an_immutable_commit_already_on_the_remote_is_not_checked`, `a_remote_without_updates_is_left_out_of_the_push`, `a_dry_run_with_nothing_to_push_is_a_dry_run`, `nothing_to_push_still_reads_the_sign_on_push_revset`, `a_push_to_a_remote_of_another_object_format_carries_the_hint`, `remotes` `a_fetch_from_a_remote_of_another_object_format_carries_the_hint` -- red before their ports (implementer's runs; e.g. the dry-run assert on `nothing_changed`).
- `zanshin-jj` `clone_init::a_clone_of_a_sha256_remote_without_object_hash_uses_sha256` -- `NetworkError` before the retry; `a_clone_with_a_mismatching_object_hash_refuses_with_the_hints` -- missing hints.
- `zanshin-jj` `convert::a_reftable_repository_is_refused_before_jj_is_created`; `workspace_add::add_default_creates_a_sibling_workspace_on_the_closest_immutable_ancestor`, `add_without_revisions_uses_revsets_workspace_add`, `a_workspace_without_at_refuses_the_default_parents`, `a_bad_or_empty_revsets_workspace_add_refuses_with_the_hint` -- parent mismatch / no refusal before the port.
- `zanshin-jj` `snapshot_colocated::an_unchanged_refs_import_resets_git_head_to_the_at_parent`, `a_jjconflict_file_without_the_side_directory_does_not_warn`; `when_commands::a_commit_backends_scope_reaches_the_verbs_of_its_backend`; `interdiff_checks_the_paths_against_the_compared_trees` -- red before their ports.
- App `graph_move_sheet_test` "a backwards row keeps Move on with no switch…" -- with the old blocking for one run: `Expected: not null, Actual: <null>`.
- App `projects_tree_test` "cloneDestinationFor follows the CLI…" -- `Expected 'repo', Actual 'repo.git'`.
- App `app_menu_model_test` jj docs link -- with links.dart at v0.47.1: `Expected …v0.48.0/, Actual …v0.47.1/`.
- App `graph_toasts_test` "a backwards bookmark move shows jj's warning in its toast, with Undo" -- passes against the unchanged toast path; it pins that the warning jj now sends (witnessed above at the jj level) reaches the toast, no app behaviour changed for it.
- App `projects_tree_test` cloneDestinationFor (review patch, `.` / `..`) -- `Expected: <null>, Actual: '.'` before the guard.

**After the review patches:** `projects_tree_test` 14 passed; `cargo make codegen` rerun (docs only); `cargo fmt --all --check` clean; `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` clean; `test-core-analyze` and `test-dart-analyze` 0 findings; `dart format` 0 changed. The other patches are doc comments.

## Auto Run Result

Status: built

**Summary.** jj is pinned at 0.48.0 (13 jj crates, jiff 1.0.3) and the jj-lib API changes are absorbed in `zanshin-jj`, `test-helpers` and `xtask`. Ported from the CLI at v0.48.0: `bookmark move` / `set` move backwards or sideways with the warning `jj.bookmark_moved_backwards` ("Moving bookmarks backwards or sideways: …", before "Target revision is empty."), `advance` still refuses; `allow_backwards` removed from zanshin-jj, the FFI, zanshin_core and the app (no switch in the move picker, no flag in drag, card menu or commands; the backwards pill stays with the tooltip "jj moves it there and shows a warning."); push checks immutable commits (known heads + root), leaves remotes without updates out, reports a dry run with nothing to push as a dry run, reads `revsets.git-sign-on-push` before "Nothing changed.", and carries the object-format hint; `workspace add` defaults to `revsets.workspace-add` with the `--revision` hint and no root fallback; clone retries with the remote's object format (hints when `object_hash` was given); `git init` over a reftable / broken-HEAD repository refuses before `.jj/`; an unchanged refs import resets Git HEAD; the `.jjconflict` warning, deprecated-config wording, `--when.commit-backends`, interdiff path check; `cloneDestinationFor` as the CLI's. Oracle: 6 new scenarios (539), backwards scenarios now `*_warns`, `push_all_one_remote_left_empty` Done.

**Files changed (main):**
- `Cargo.toml`, `Cargo.lock`, `crates/zanshin-parity/Cargo.toml` -- the pin bump.
- `crates/zanshin-jj/src/{bookmark_ops,push,remotes,workspace_add,creation,convert,snapshot,config,commit_views,drop_actions,warning,repo,version}.rs` and ~20 more -- the ports and the API absorption.
- `crates/zanshin-ffi/src/{bookmark_ops,envelope,workspace,drop_actions}.rs`, `schemas/envelope.fbs`, generated header/bindings/accessors -- the wire without `allow_backwards`, the new warning code.
- `packages/zanshin_core/lib/src/{ffi,worker}/*` -- the bridge.
- `app/lib/src/features/graph/{graph_move_sheet,graph_actions,graph_drag,graph_card_menu}.dart`, `app/lib/l10n/*`, `app/widgetbook/folders/*`, `app/lib/src/features/projects/projects_item.dart`, `app/lib/src/links.dart` -- the app.
- `crates/zanshin-parity/tests/oracle/*`, `crates/zanshin-jj/tests/it/*`, `crates/zanshin-ffi/tests/it/*`, `packages/zanshin_core/test/*`, `app/test/*`, `test-fixtures/commands/*` -- tests and fixtures.
- `CLAUDE.md`, `_bmad-output/project-context.md`, `docs/rust-error-codes.md`, `docs/ffi-abi.md` -- v0.48.0, 13 crates, the warning code.

**Review:** 19 findings — 6 low patched (docs, citations, `cloneDestinationFor` `.`/`..`), 6 low rejected and 7 false, each with its reason in the Review Triage Log. Nothing deferred from the review; `deferred:` holds the 0.48.0 features not built (ticket scope item 4) and the terminal-only messages.

**Follow-up review recommended:** false (patched: high 0, medium 0, low 6).

**Verification:** see Verification notes above — zanshin-jj, zanshin-ffi, test-helpers, xtask, zanshin-mcp, the full oracle (618), zanshin_core (1248) and the app suite green; clippy, fmt, codegen, analyze and dart format clean. `cargo make test` not run (gate rule of this run).

**Residual risks:**
- The full gate and the coverage ratchet have not run; the story loop runs them at its end.
- The jj-level witnesses other than the oracle's backwards scenarios were seen red by the implementing subagent; their failure lines are summarised, not quoted.
- Comments that cite `@ v0.47.1` / `v0.46.0` on lines this story did not touch were not swept.
