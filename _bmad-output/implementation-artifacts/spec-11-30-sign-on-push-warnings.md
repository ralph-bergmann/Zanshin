---
title: 'Story 11.30 — Sign-on-push warns before commits stay unsigned: the push preview, setting a tag, and toasts with warnings'
type: 'feature'
created: '2026-11-26'
status: 'done'
baseline_revision: '7efd57bca5845e21acbc962554efbd3ca1e9a0c6'
review_loop_iteration: 1
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/epic-11-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      A toast that stays because it carries jj warnings is still replaced by the next toast, so a push warning followed by any other toast is gone before the user reads it.
    evidence: |-
      ShellToasts shows one toast at a time; a newer entry replaces the shown one (shell_toasts.dart _sync). The 2026-11-26 change to Story 11.30 item 3 says toasts that stay must stack instead; the stack ("N more", "Dismiss all", same-kind replacement) is Story 11.36 scope 3, which takes over 11.30 item 3.
    location: >-
      app/lib/src/features/shell/shell_toasts.dart (_ToastMotion._sync, ShellToasts.show)
    severity: medium
    resolved: >-
      2026-11-29 — fixed (spec-11-36-toasts-you-notice, commit 599fece4): a toast that stays joins a stack; a newer toast never replaces it, only a repeated failure of the same kind does.
  - summary: >-
      The real-app run on a throwaway repo with git.sign-on-push and the test backend, and the catalogue check of the new states against the DS in Paper and Night, were not done.
    evidence: |-
      The unattended run cannot drive a real repo push with signing in the running app; the catalogue states (Push sheet "Sign-on-push skips immutable", name sheet and move picker with the tag notice) were only rendered, not compared with the DS cards. Settled by a Marionette run in a console session.
    location: >-
      app/widgetbook/folders/sync.dart, app/widgetbook/folders/graph.dart; the running app
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** With `git.sign-on-push`, a push signs only mutable commits and skips immutable ones with jj's "Skipped signing N immutable commits" warning. A tag makes its commit and all its ancestors immutable. Ralph tagged a release before pushing and six commits went out unsigned: the Push sheet claimed "the push signs commits", setting the tag said nothing, and the push toast with jj's warning hid itself after 6.5 s (deferred-work I1).

**Approach:** (1) The push dry run computes, without signing, the commits sign-on-push would sign and the immutable ones it would skip, through the one function the real push uses, and sends both over FlatBuffers; the Push sheet's signing note says "Signs N commits" and warns about the skipped ones, listing them. (2) A new bridge read returns the unsigned commits a tag would make immutable; the name sheet ("Create tag here…") and the move picker (tag) show a notice before the tag is set. (3) A toast built with `toastWithWarnings` that carries at least one jj warning stays until × (or a newer toast).

## Boundaries & Constraints

**Always:**
- Push, tag and signing behavior stay the CLI's (`cli/src/commands/git/push.rs:912-1038` @ v0.47.0); Zanshin only warns earlier. jj-lib decides immutability (`ctx.immutable`, `::(immutable_heads() | root())`) and signing (`!is_signed() && should_sign` with `SignBehavior::Own`); Zanshin parses no revset text of its own and derives nothing from jj's warning text.
- One shared Rust function computes both sets; `sign_before_push` signs exactly its `to_sign` set and warns from its `skipped` set (the warning text and its `take(11)` summaries unchanged).
- The sign plan is present only on a dry run with `git.sign-on-push` on, an update to push, and no abort; absent otherwise (sign-on-push off, real push, nothing changed, dry-run abort).
- The tag read returns, for tag `name` on revision `rev`: the commits that become immutable when `name` points at `rev` (immutable set evaluated on an uncommitted transaction with the tag set, minus the immutable set at head), that are not ancestors of any remote bookmark, unsigned, and pass `should_sign` (`SignBehavior::Own`). Empty when `git.sign-on-push` is off. It writes no operation beyond the shared pre-read snapshot (`with_verb`, as `list_tags`).
- The tag notice is a notice, never a refusal: the confirm stays enabled and still sets the tag.
- Commits listed in the UI: change id first (unique prefix bold, at least 8 shown), then the 12-hex commit id dimmed — the push sheet's `_actionSpans` style (Story 11.22 item 6).
- New user strings go through `app/lib/l10n/app_en.arb` (plurals as ICU), then `flutter gen-l10n`.
- A warn toast without jj warnings, and a success toast, keep today's hold timing; error toasts keep staying.

**Never:** a `jj sign` verb or "Sign first" button; changing what the push signs or skips; `revsets.git-sign-on-push` (next pin bump); writing an op `args` attribute; warnings for tags set outside Zanshin; the toast stack, "N more", "Dismiss all" or tone tints (Story 11.36 scope 1 and 3); a menu-bar tag item (none exists: the menu bar only names an undoable `GraphTagSet` in Undo/Redo, `app/lib/src/app/menu/app_menu_model.dart:155`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Dry run, mutable commits | sign-on-push on, `main` advanced by one unsigned commit | `sign_plan.to_sign` = that commit, `skipped` empty; a real push afterwards signs exactly it (`updated_signatures` 1) | — |
| Dry run, tagged head | as above, tag on the new head | `to_sign` empty, `skipped` holds the new commit(s) | — |
| Sign-on-push off | default config | `sign_plan` absent (Rust `None`, Dart `null`) | — |
| Push sheet, plan with skipped | check dry run's `signPlan` has 2 to sign, 3 skipped | note `push-signing` reads "Signs 2 commits…"; warn note `push-signing-skipped` reads "3 commits stay unsigned because they are immutable…" and lists 3 rows | — |
| Push sheet, nothing to sign | `signPlan` with both lists empty | note says the push signs nothing; no skipped note | — |
| Push sheet, dry run still out | `signOnPush` on, no check result | today's general sentence | — |
| Tag read | head with two unsigned mutable ancestors since trunk; plus one on a remote, one signed, one by another author | the two only | — |
| Tag read, sign-on-push off | default config | empty list | — |
| Name sheet "Create tag here…" | read returns 2 commits for typed name | warn line `name-sheet-unsigned`: "Tagging makes 2 commits immutable…"; Create still sets the tag | read failure: log, no notice |
| Move picker (tag) | picked tag, read returns 1 | warn line `move-sheet-unsigned`; Move still runs | read failure: log, no notice |
| Toast with jj warning | push/fetch/graph/open-report toast, `warnings` non-empty | stays past the hold until × or a newer toast | — |
| Toast without warnings | same toasts, no warnings | hides after the hold, as today | — |

</intent-contract>

## Code Map

Rust (`zanshin-jj`):
- `crates/zanshin-jj/src/push.rs:1731-1813` -- `sign_before_push`: builds `to_push` (union of `ready_to_push` `:1709`), `needs_signing`, `skipped` (immutable, `take(11)` summaries for the warning `:1756-1761`), `to_sign` (mutable, dedup), then rewrites. Split the set computation into a shared fn over `(base, immutable, prefixes, plans)`.
- `crates/zanshin-jj/src/push.rs:2022-2036` -- `git_push`: dry-run early return at `:2022`; real push builds `Templates` at `:2029` only for summaries (`templates.immutable()` is `ctx.immutable`). Add the dry-run sign plan here.
- `crates/zanshin-jj/src/push.rs:293-368` -- `PushSigning`, `GitPushOutcome`; add `sign_plan: Option<PushSignPlan>` and the entry type. `change_of` `:1880-1893` (change id + shortest prefix via `IdPrefixIndex`; `render` `:1953` populates with fallback `IdPrefixIndex::empty()`).
- `crates/zanshin-jj/src/push.rs:836` -- `collect_ids(repo, expr, prefixes)`, reusable.
- `crates/zanshin-jj/src/config.rs:1889` -- `git_sign_on_push(&StackedConfig)`.
- `crates/zanshin-jj/src/repo.rs:842-846` -- `list_tags` via `with_verb(cli_command::TAG_LIST, …)`: the read template. `tag_set` `:3512`.
- `crates/zanshin-jj/src/tag_ops.rs:81-97` -- `set` resolves the revision with `crate::op_support::resolve_or_wc(readonly, &workspace_name, &ctx.template_startup.id_prefix_context(), revision)`; errors via `mutate::res`. Head: `crate::snapshot::reload_head` (snapshot.rs:363); evaluation tx: `crate::op_support::start_repo_transaction` (op_support.rs:995; direct `start_transaction` is forbidden by a guard test); jj-lib `MutableRepo::set_local_tag_target(&RefName, RefTarget)`.
- jj-lib 0.47 `RevsetExpression::remote_bookmarks(RemoteRefSymbolExpression { name: StringExpression::all(), remote: StringExpression::all() }, None).ancestors()` (revset.rs:373, :151).
- `crates/zanshin-jj/src/lib.rs:137` -- re-exports (`PushSigning`); add the new public types.
- Tests: `crates/zanshin-jj/tests/it/push.rs:886-930` (`SIGN_ON_PUSH`, `is_signed`, `sign_on_push_signs_the_commits_to_push`), `:1323` (tagged head → skipped, `test_helpers::set_tag`); `crates/zanshin-jj/tests/it/tag_ops.rs`; `tests/it/api_stability.rs` (`GitPushOutcome` literal `:2933`, method pins near `:599`).

FFI + schema:
- `schemas/envelope.fbs:2537-2571` -- `PushSigning`, `GitPushResult`: append `sign_plan: PushSignPlan` at the END of `GitPushResult`; new tables `UnsignedCommit { commit_id, change_id, change_prefix_len }`, `PushSignPlan { to_sign: [UnsignedCommit], skipped: [UnsignedCommit] }`. Request: copy `TagSetRequest` (:1260) as `TagUnsignedRequest { kind, name, revision }`; append `TagUnsigned` at the END of `enum RequestKind` (:163, last `TagUntrack` :242). Payload `UnsignedCommits { commits: [UnsignedCommit] }` appended at the END of `union Payload` (:3416, last `Tags` :3481).
- `crates/zanshin-ffi/src/push.rs:264` -- encodes `PushSigning`; encode the sign plan next to it; test at `:434-461`.
- `crates/zanshin-ffi/src/tags.rs` -- reader pattern `read_tag_set_request` `:44`, `zanshin_tag_set` `:214` with `precondition_envelope`, list encoder `tags_to_envelope`, `map_view_err`. New export `zanshin_tag_unsigned`.
- `crates/zanshin-ffi/tests/it/tags_ffi.rs` -- FFI test pattern (main.rs registers modules).
- `docs/ffi-abi.md` -- symbol table (pattern :645), section (pattern :1698), `GitPushResult` row `:2244`.
- `Makefile.toml:573` `cargo make codegen` regenerates `crates/zanshin-ffi/src/envelope_generated.rs`, `packages/zanshin_core/lib/src/ffi/envelope_zanshin.ffi_generated.dart`, `crates/zanshin-ffi/include/zanshin_ffi.h`, `packages/zanshin_core/lib/src/ffi/bindings.dart` -- commit all four.

Dart bridge (`packages/zanshin_core`):
- `lib/src/ffi/push.dart:341-449` -- `PushSigning`, `GitPushResult` (`signing` `:392`, decode `:435-449`): add `signPlan` + `PushSignPlan`, `UnsignedCommit`.
- `lib/src/ffi/tags.dart:29, :154-159` -- `zanshinTags` + decoder: template for `zanshinTagUnsigned`.
- `lib/src/worker/commands.dart:1746` (`TagsCommand`), `lib/src/worker/isolate.dart:3376` + dispatch `:5434`, `lib/src/worker/handle.dart:353` (`tags()`), `:2787` (`tagSet`): add `tagUnsigned(name, {revision})`.
- `lib/zanshin_core.dart:104, :112-117` -- export `PushSignPlan`, `UnsignedCommit`.
- Tests: `test/ffi/push_test.dart:99,149`, `test/ffi/tags_test.dart`, `test/worker/tags_test.dart`.

App:
- `app/lib/src/features/sync/push_sheet.dart:242-246` -- the `push-signing` `_Note`; `_actionSpans` `:956` (id styling), `_Note` `:1220`.
- `app/lib/src/features/sync/push_sheet_model.dart:196-200` -- the check dry run (`_checkResult` valid when `_checked == request.asDryRun`): expose `signPlan`.
- `app/lib/src/features/graph/graph_card_menu.dart:99-123` (`GraphNameRequest`), `:427-432` (`_createTagRequest`), `:827-874` (`_NameSheetHost`, `ask.key` = full change key, `read`), `:1263-1279`, `:1312-1328` (hosts receive `read`).
- `app/lib/src/features/graph/graph_name_sheet.dart:116-125` -- note slot after `name-sheet-replaced`.
- `app/lib/src/features/graph/graph_move_sheet.dart:225-236` -- tag branch: `move-sheet-published` / `move-sheet-note`; controller `_MoveSheetController`.
- `app/lib/src/features/graph/graph_view.dart:103/109, :520-522` -- `bookmarks`/`tags` read callbacks flow to the card-menu hosts: add a `tagUnsigned` callback the same way.
- `app/lib/src/features/home/project_graph_host.dart:144-148`, `app/lib/src/features/home/project_scope.dart:149-152` -- supply the callback from `_repo.handle`.
- `app/lib/src/features/shell/shell_toasts.dart:67-79` (`ShellToastEntry`: tone, build, listenable), `:258-264` (`_runHold` stops for error), `:469` (`toastWithWarnings`).
- `toastWithWarnings` entry sites: `app/lib/src/features/graph/graph_toasts.dart:64/90, :166/170, :176/189`; `app/lib/src/features/sync/sync_model.dart:213/228, :406/418`; `app/lib/src/features/home/home_page_view_model.dart:80` (open report, `open_report_toast.dart:28`).
- `app/lib/l10n/app_en.arb:2541` (`pushSheetSigning`), `:2637` (`pushHelpSigning`), plural example `:708`.
- Tests: `app/test/features/sync/push_sheet_test.dart:445-451`, `app/test/helpers/fake_remote_sync.dart` (`config`, `pushAnswer`), `app/test/features/graph/graph_card_menu_test.dart:1132`, `app/test/features/graph/graph_move_sheet_test.dart:310`, `app/test/features/shell/shell_toasts_test.dart:19,85,87,129`, `app/test/features/graph/graph_toasts_test.dart:125,490`.
- Catalogue: `app/widgetbook/folders/sync.dart:63-74` (`_Sheet`), `:182-195` (`_result`), `:198-233` (`_DemoSync`, `pushConfig`), `:500-526`; `app/widgetbook/folders/graph.dart:308-321, :2056, :2099` (ref sheets).

## Tasks & Acceptance

**Execution:**
- `crates/zanshin-jj/src/push.rs` -- extract the shared sign-set fn; `sign_before_push` uses it; public `PushSignPlan { to_sign, skipped }` of `UnsignedCommit { commit_id, change_id, change_prefix_len }`; `GitPushOutcome.sign_plan` filled on the qualifying dry run; inline unit tests where private logic warrants.
- `crates/zanshin-jj/src/tag_ops.rs` + `src/repo.rs` + `src/lib.rs` -- `Repo::tag_unsigned(name, revision) -> Result<Vec<UnsignedCommit>, MutateError>` via `with_verb(cli_command::TAG_SET, …)` (or the nearest read command constant), computing the set above on a dropped transaction; doc comment with errors.
- `crates/zanshin-jj/tests/it/push.rs`, `tests/it/tag_ops.rs`, `tests/it/api_stability.rs` -- the witnesses in the AC.
- `schemas/envelope.fbs` -- tables, request, enum and union members appended; `cargo make codegen`; commit generated files.
- `crates/zanshin-ffi/src/push.rs`, `src/tags.rs` (+ `lib.rs` export list if needed) -- encode the sign plan; `zanshin_tag_unsigned` export; FFI tests in `tests/it/tags_ffi.rs` and push.rs unit test.
- `docs/ffi-abi.md` -- rows/section for the new field and export.
- `packages/zanshin_core/...` -- decode `signPlan`; `zanshinTagUnsigned`, worker command, isolate dispatch, `RepoHandle.tagUnsigned`; exports; ffi + worker tests.
- `app/lib/src/features/sync/push_sheet_model.dart`, `push_sheet.dart` -- `signPlan` from the check dry run; the note text by plan; skipped warn note with the commit rows.
- `app/lib/src/features/graph/*` -- `GraphNameRequest.tag` flag (true in `_createTagRequest`); a small shared notice controller (per-name cache, ~250 ms debounce, stale results dropped) used by `GraphNameSheet` (typed name, valid only) and `GraphMoveSheet` (picked tag); warn-coloured lines `name-sheet-unsigned` / `move-sheet-unsigned`; `tagUnsigned` callback through `GraphView` → hosts.
- `app/lib/src/features/home/project_scope.dart`, `project_graph_host.dart` -- supply `tagUnsigned` from `_repo.handle`.
- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellToastEntry.stays` (default false); `_runHold` holds while it is true; docs updated. Set `stays: <warnings>.isNotEmpty` at every `toastWithWarnings` entry site.
- `app/lib/l10n/app_en.arb` -- new strings; `flutter gen-l10n`.
- `app/widgetbook/folders/sync.dart`, `graph.dart` -- states "Push sheet › Sign-on-push skips immutable" and the tag notice in the name sheet and move picker.
- App tests -- per AC.

**Acceptance Criteria:**
- Given sign-on-push with the `test` backend and one unsigned commit to push, when a dry run runs, then `sign_plan.to_sign` holds it and `skipped` is empty, and a real push afterwards reports `updated_signatures` equal to `to_sign.len()` with that commit's change now signed on the remote ref.
- Given a tag on the head to push, when a dry run runs, then every commit to push is in `skipped` and `to_sign` is empty; given sign-on-push off, `sign_plan` is `None`.
- Given the tag read on a head with two unsigned mutable ancestors, then both are returned, and an ancestor on a remote bookmark, a signed one and one by another author are not; with sign-on-push off it returns empty.
- Given the FFI, when a dry-run push result and a tag-unsigned read cross the boundary, then Dart decodes the same commits (ids, change ids, prefix lengths) and `signPlan` is `null` when absent.
- Given the Push sheet with sign-on-push and a check result, then `push-signing` says "Signs N commits" (or that nothing is signed) and, with skipped commits, `push-signing-skipped` warns with each commit's change id then commit id.
- Given "Create tag here…" or the tag move picker with a read returning commits, then the notice shows its count before confirming, and the confirm still runs `jj tag set`.
- Given a push toast with a jj warning, when 20 s pass, then it still shows and × removes it; given one without warnings, it leaves after the hold.
- Given the catalogue, the new states render (DS check in Paper and Night is a manual step).

**Amendment 1 (review pass 1, see Spec Change Log) -- additional tasks and criteria:**
- Start from the saved first implementation: `git apply --binary /private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/2445119b-3ebc-4f3a-9a5a-0b9da4e3045b/scratchpad/story-11-30-pass1-full.patch` from the repo root (it holds every code, test, schema, generated, doc and catalogue change of pass 1, and the new file `app/lib/src/features/graph/graph_unsigned_notice.dart`). If the file is missing, re-derive the code from this spec. Then make the changes below.
- `crates/zanshin-jj/src/tag_ops.rs` -- "on a remote bookmark" means jj's own reading: the remote-bookmark expression must leave out jj's `git` pseudo-remote (`StringExpression::exact(jj_lib::git::REMOTE_NAME_FOR_LOCAL_GIT_REPO).negated()` as `remote`, the way jj-lib's revset parser ignores it by default). In a colocated repo every local bookmark has a `name@git` ref; counting it hid every commit on a local bookmark from the notice.
- `crates/zanshin-jj/src/repo.rs` -- `Repo::tag_unsigned` refuses an empty name before the snapshot (`with_checked_verb` with the name check, as `tag_set`), and reads `git.sign-on-push` from the effective config BEFORE the snapshot: off, it returns an empty list without snapshotting or resolving `revision` (document this in the `# Errors` text of `repo.rs`, `crates/zanshin-ffi/src/tags.rs` and `docs/ffi-abi.md`).
- `crates/zanshin-jj/tests/it/tag_ops.rs` -- tests: a commit on a local bookmark of a colocated repo is still reported (only its `@git` ref exists); moving an existing tag from an older commit to a newer one reports only the commits between them; with sign-on-push off no snapshot operation is written for a dirty working copy.
- `crates/zanshin-jj/tests/it/push.rs` -- a dry run with `git.sign-on-push = "maybe"` returns `Ok` with `sign_plan` `None`.
- `crates/zanshin-ffi/src/push.rs` -- give `every_push_enum_maps_to_its_wire_value` its doc line back (the new test above it took it).
- `packages/zanshin_core/test/worker/tags_test.dart` -- fix the test name typo (`…_lists_the_unsigned_commits_a_tag_would_make_immutable_…`).
- Notice timing (name sheet and tag move picker): the notice must show before the tag is set, also when the user confirms faster than the read. On a confirm while the current name's count is unknown and a read is available, the sheet cancels the wait, reads at once and waits for it (the confirm button and ↩ do nothing more meanwhile); with commits to warn about it shows the notice and stays open; the next confirm sets the tag. With none, a failed read, or a notice already shown for that name, the confirm sets the tag at once. Widget tests for both sheets: an immediate ↩ after typing shows the notice without running `jj tag set`, a second ↩ runs it; with an empty answer one ↩ runs it.
- Notice text: keep the counts, end with the story's advice -- name sheet "… Push first, then tag.", move picker "… Push first, then move the tag." (ARB plurals).
- The notice lines (`name-sheet-unsigned`, `move-sheet-unsigned`) are announced: `Semantics(liveRegion: true)` like the push sheet's `_Note`.
- `pushSheetSigning` (the sentence before the dry run answers) must not claim every commit is signed: "git.sign-on-push is on: the push signs the mutable commits it sends and rebases their descendants, so the pushed ids can differ from this preview; immutable commits go out unsigned."
- App tests the review asked for: a card-menu or tag-popover test passing `tagUnsigned` that opens "Move existing here…" on a tag and expects `move-sheet-unsigned` and a read of `(name, <card key>)`; `app/test/features/home/project_graph_host_test.dart` asserts `view.tagUnsigned` is set next to the Story 10.45 assertions; a fetch with a jj warning makes a toast that stays (`fetchResult` in `app/test/helpers/fake_remote_sync.dart` gains `warnings`), one without does not; the stale-recovery test in `graph_toasts_test.dart` pumps 20 s after the recovered toast and expects it still shown; a push sheet plan with 12 skipped commits shows 10 rows and "and 2 more".

## Spec Change Log

### 2026-11-27 -- review pass 1 loopback
- **Triggering findings:** (1) the tag notice can come too late: it appears 250 ms plus the read after typing pauses, so a fast ↩ sets the tag with no notice (intent: "shows a notice before the tag is set"); (2) the tag read counted jj's `git` pseudo-remote as a remote, so in a colocated repo no commit on a local bookmark was ever reported (high); (3) the tag read snapshotted the working copy on every typing pause for every user, sign-on-push on or off, and refused an empty name only after the snapshot.
- **Amended:** Tasks & Acceptance gained "Amendment 1" (start from the saved pass-1 patch; the `git` remote exclusion; config check and name check before the snapshot; confirm-time read with a notice that holds the first confirm; the story's advice in the notice text; announced notices; a corrected pre-dry-run sentence; the tests the review asked for). Code Map unchanged.
- **Known-bad state avoided:** a release tag set by a quick ↩ with no warning, in exactly the colocated repo of the incident; a snapshot per pause for users without sign-on-push.
- **KEEP:** everything else in the pass-1 patch: `sign_sets` shared by `sign_plan` and `sign_before_push`; `PushSignPlan` / `UnsignedCommit` over FlatBuffers and their Dart decode; the transaction-based tag read; `GraphUnsignedNotice` with its per-name cache and 250 ms wait while typing; the `_idSpans` extraction and `_SkippedCommits` (10 rows, "and N more"); `ShellToastEntry.stays` at every `toastWithWarnings` site; the dry run's `unwrap_or(false)` for a malformed `git.sign-on-push`; the catalogue states; all pass-1 tests.

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 28 findings — high 1, medium 4, low 20, false 2, maybe-false 1
- note: the loopback re-applies the saved pass-1 patch; the patch rows below are folded into Amendment 1 because a bad_spec loopback makes lower entries moot.
- findings:
  - `[medium]` `[bad_spec]` (blind) The tag read snapshots on every typing pause even with sign-on-push off — `with_verb` runs the precondition snapshot before `tag_ops::unsigned` checks the config; the spec mandated `with_verb`. Amendment 1: config read before the snapshot.
  - `[low]` `[bad_spec]` (blind) The empty-name refusal comes after the snapshot — `tag_set` refuses before it through `with_checked_verb`. Amendment 1: same check before the snapshot (same root cause as the row above: the spec's read wrapper).
  - `[low]` `[patch]` (blind) With sign-on-push off a bad revision returns `[]`, not the documented error — true (`tag_ops.rs` returns before `resolve_or_wc`); folded into Amendment 1 as a doc correction.
  - `[low]` `[reject]` (blind) The default `@` path with sign-on-push on is untested — the app always passes the card's key; a test adds code for a path no caller uses.
  - `[low]` `[patch]` (blind) Moving an existing tag has no test, though the move picker relies on it — folded into Amendment 1 (a move test in `tag_ops.rs`).
  - `[low]` `[patch]` (blind) The new FFI test took `every_push_enum_maps_to_its_wire_value`'s doc line — confirmed in `crates/zanshin-ffi/src/push.rs`; folded into Amendment 1.
  - `[low]` `[reject]` (blind) `GraphUnsignedNotice` lacks a unit test; v9→v99→v9 during an in-flight read reads v9 twice — the duplicate read is harmless (same answer, cached); the widget tests cover the wait and the failure; a unit test adds no protection against a named harm.
  - `[medium]` `[patch]` (blind) The notice lines are not announced to VoiceOver — they appear asynchronously as plain `Text`, while the epic requires VoiceOver semantics on its surfaces; folded into Amendment 1 (`liveRegion`).
  - `[low]` `[reject]` (blind) Create tag here… warns for a name that already exists elsewhere, then `jj tag set` refuses — the refusal toast tells the truth right after; skipping the read for an existing name adds a branch for a rare case.
  - `[low]` `[reject]` (blind) The tag read's jj warnings are dropped — a snapshot warning of a read is rare and harmless here; surfacing it adds code without a named harm.
  - `[false]` `[reject]` (blind) The catalogue's demo `commitId:` line lacks `// l10n-ignore` and the l10n lint may flag it — `test/l10n` passed on the patched tree; the literal is a hex string the lint does not count. (The duplicate demo commit ids for rows i and i+6 are cosmetic demo data: low, not worth a change.)
  - `[low]` `[patch]` (blind) Typo in a Dart worker test name — folded into Amendment 1.
  - `[high]` `[bad_spec]` (edge) The remote-bookmark exclusion matches jj's `git` pseudo-remote, so in a colocated repo a commit on a local bookmark never gets the notice — `RemoteRefSymbolExpression { remote: StringExpression::all() }` includes `git`, unlike jj's own `remote_bookmarks()`; the spec named `StringExpression::all()`. Amendment 1: exclude `git` (`REMOTE_NAME_FOR_LOCAL_GIT_REPO`), with a colocated test.
  - `[low]` `[reject]` (edge) A commit on one remote's bookmark is pushed to another remote unsigned with no notice — the story defines the set as "not on any remote yet"; a multi-remote mismatch is rare and the push preview (item 1) still lists it as skipped.
  - `[low]` `[reject]` (edge) A failing `sign_plan` refuses the whole dry run — the immutable expression already parsed at verb start-up; an evaluation failure here would also fail the real push's `sign_before_push`; unlikely in practice.
  - `[low]` `[reject]` (edge) The name sheet warns for an existing tag name that `tag set` then refuses — same as the blind row above.
  - `[low]` `[reject]` (edge) `ProjectScope.tagUnsigned` drops the read's warnings — same as the blind row above.
  - `[low]` `[patch]` (verification-gap) The tag move picker's notice is not tested through the card menu / tag popover wiring — folded into Amendment 1.
  - `[low]` `[patch]` (verification-gap) `ProjectScope` → `GraphView.tagUnsigned` wiring is unpinned — folded into Amendment 1 (`project_graph_host_test.dart`).
  - `[low]` `[patch]` (verification-gap) The fetch toast with jj warnings staying is untested — folded into Amendment 1.
  - `[low]` `[patch]` (verification-gap) The stale-recovery toast with warnings staying is untested — folded into Amendment 1.
  - `[low]` `[patch]` (verification-gap) The skipped list's 10-row cap and "and N more" are untested — folded into Amendment 1.
  - `[low]` `[patch]` (verification-gap) The dry run's tolerance of a malformed `git.sign-on-push` is untested — folded into Amendment 1.
  - `[medium]` `[defer]` (intent) A newer toast still replaces a toast that stays, against the 2026-11-26 amendment of item 3 — the replacement is pre-existing behavior this story does not cause; the stack ("N more", "Dismiss all", same-kind replacement) is Story 11.36 scope 3, which "takes over Story 11.30 item 3". Deferred to 11.36 and mirrored into deferred-work.md.
  - `[medium]` `[bad_spec]` (intent) The tag notice can arrive after a fast confirm, so the tag is set with no notice — `GraphUnsignedNotice` reads 250 ms after typing pauses and the confirm does not wait; the spec did not say how "before the tag is set" holds. Amendment 1: confirm-time read; the first confirm shows the notice.
  - `[false]` `[reject]` (intent) The menu bar's `GraphTagSet` surface is not covered — no menu-bar route sets a tag (`app_menu_model.dart:155` only names an undoable `GraphTagSet` for Undo/Redo); recorded in the spec's Never list. Settled: nothing to cover.
  - `[low]` `[patch]` (intent) With nothing changed or an aborted dry run, the old "the push signs commits" sentence still shows — true while no plan exists; folded into Amendment 1 by correcting that sentence so it never claims every commit is signed.
  - `[maybe-false]` `[defer]` (intent) The real-app run on a throwaway repo and the catalogue check against the DS in Paper and Night are not evidenced — medium if they hide a defect (unverified); settled by a Marionette run in a console session.

### 2026-11-27 — Review pass
- verdicts: 25 findings — high 0, medium 4, low 18, false 3, maybe-false 0
- note: patches applied by re-engaging the step-03 subagent; the name sheet's held-confirm check was then reshaped by the parent run to satisfy `prefer_moving_to_variable` (a `_typed` getter, same behavior).
- findings:
  - `[medium]` `[patch]` (blind) A held confirm runs `jj tag set` for the name or row captured at the first confirm after the user changed it — fixed: the held proceed checks that the field's trimmed text (name sheet) or the picked row (move picker) still equals the held name, else drops; widget test "while a confirm waits for its read, ↩ does nothing; a name changed meanwhile drops it" (`graph_card_menu_test.dart`). The suggested `name == _asked` was not used: `_asked` stays stale when the name goes back to an already-read one or becomes invalid.
  - `[low]` `[reject]` (blind) The FFI returns the full commit list while the UI reads only its length — the story asks for "a bridge read returns the commits"; the cost is the same walk the push itself makes, once per name.
  - `[low]` `[reject]` (blind) With sign-on-push on every debounced name runs the pre-verb snapshot and may write a snapshot operation — the same snapshot `tag set` runs a moment later; one read per distinct name, after a 250 ms pause; accepted design (pass 1 moved the off case before the snapshot).
  - `[low]` `[reject]` (blind) carried — the read's warnings and precondition report are dropped (pass 1: rare and harmless here).
  - `[low]` `[reject]` (blind) A held confirm gives no busy feedback — the hold lasts one read; a busy state adds UI state for a short wait.
  - `[low]` `[reject]` (blind) The skipped note names only "a tag or trunk()" as sources of immutability — the story's own proposed text says "(a tag or trunk points at them or a descendant)"; the warning is right for the default `immutable_heads()`.
  - `[low]` `[reject]` (blind) carried — the tag notice's "on any remote" set differs from the push's per-remote set (pass 1: the story defines it so; the push preview still lists such commits).
  - `[low]` `[reject]` (blind) carried — missing unit tests for `GraphUnsignedNotice`, `revision = None` and a name-dependent `immutable_heads()` (pass 1: no named harm; no caller passes `None`).
  - `[false]` `[reject]` (blind) carried — the catalogue demo's `commitId:` lacks `// l10n-ignore` (pass 1: `test/l10n` passes; duplicate demo ids are cosmetic).
  - `[low]` `[reject]` (blind) `git.sign-on-push` is checked twice (in `Repo::tag_unsigned` and again in `tag_ops::unsigned`) — the inner check costs a lookup in the already-loaded `ctx.config` and keeps `tag_ops::unsigned` correct on its own; no named harm.
  - `[low]` `[reject]` (blind) `countFor` has side effects in `build` — a rebuild with the same name changes nothing (`name != _asked` guard); a new name starts its wait, as intended.
  - `[low]` `[reject]` (blind) The live region announces on every keystroke — it changes only when a name's count is known and non-zero, so a typist hears it at most once per such name.
  - `[medium]` `[patch]` (edge) Grouped with the first row: the held proceed runs for a name no longer shown — same fix.
  - `[low]` `[patch]` (edge) A confirm for an already-read name proceeds while another confirm is held — fixed: `GraphUnsignedNotice.confirm` returns `false` while `_confirming`, before the known-count shortcut; covered by the same widget test.
  - `[low]` `[reject]` (edge) A synchronously throwing read caches its failed future, so that name is never re-read — `_readOnce` is async, so the `finally` runs before `??=` stores it; the effect is that name shows no notice and a confirm proceeds, as for any failed read; a closed handle is the only trigger.
  - `[low]` `[reject]` (edge) carried — `ProjectScope.tagUnsigned` drops the read's warnings.
  - `[low]` `[patch]` (edge, claim) Grouped with the `_confirming` row — same fix.
  - `[low]` `[patch]` (verification-gap) The tag read's `jj.config_error` for a non-boolean `git.sign-on-push` is untested — added `unsigned_with_a_malformed_sign_on_push_is_a_config_error` (`tag_ops.rs`).
  - `[low]` `[reject]` (verification-gap) The push sheet's stale-request guard on `signPlan` is untested — the window lasts until the recheck lands, and the guard is the same expression as the tested `checkError` next to it.
  - `[medium]` `[patch]` (verification-gap, other) Grouped with the first row — same fix.
  - `[medium]` `[defer]` (intent) carried — a newer toast still replaces a toast that stays (deferred to Story 11.36, already in `deferred`).
  - `[false]` `[reject]` (intent) carried — the menu bar's `GraphTagSet` surface (no menu-bar route sets a tag).
  - `[low]` `[reject]` (intent) The read writes a snapshot operation per new name with sign-on-push on, while its doc says "writes nothing else" — the doc says it runs the pre-verb snapshot first and writes nothing else, which is accurate; same design row as above.
  - `[false]` `[reject]` (intent) The dry run passes `ctx.immutable` while the real push passes `templates.immutable()`, unchecked — `Templates::new(&ctx.config, &ctx.immutable, …)` stores that very reference, so both are the same expression; and with one commit the witness checks the whole set by id.
  - `[low]` `[reject]` (intent) The copy paraphrases the story's proposed texts — "proposed text"; the meaning and the advice ("Push first, then tag.") are kept.

## Design Notes

- **Item 3 and Story 11.36.** The epic's 2026-11-26 note says a staying toast should no longer be replaced but stack, and that Story 11.36 builds the stack (11.36 scope 2 "takes over Story 11.30 item 3", scope 3 is the stack with "N more" and "Dismiss all"). This story builds only the staying part: a newer toast still replaces the shown one. The stack stays 11.36's; the replacement is recorded as deferred to 11.36 (review pass 1).
- **Why the tag read uses a transaction.** jj-lib's immutable set depends on the user's `immutable_heads()`; a config like `tags(glob:"v*")` makes only some tag names immutable. Setting the tag in an uncommitted transaction and diffing the two immutable sets lets jj-lib decide for the actual name, and moving an existing tag needs no special case.
- **Shared set fn (sketch):**
  ```rust
  struct SignSets { to_sign: Vec<Commit>, skipped: Vec<Commit> }
  fn sign_sets(base: &ReadonlyRepo, immutable: &Arc<UserRevsetExpression>,
               prefixes: &IdPrefixContext, plans: &[RemotePlan]) -> Result<SignSets, MutateError>
  ```
- **Payload size.** Both lists are complete (no `take(11)`), as the real push already loads every commit to push; the sheet shows at most 10 rows plus "and N more".

## Verification

**Commands (gate rule for this run: targeted checks only, no `cargo make test` / `test-full` / `coverage`):**
- `cargo test -p zanshin-jj --test it push::` and `--test it tag_ops::` and `--test it api_stability::` -- pass.
- `cargo test -p zanshin-jj --lib` -- pass.
- `cargo test -p zanshin-ffi --lib` and `--test it tags_ffi::` -- pass.
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`; `cargo fmt --all --check` -- clean.
- `cargo make codegen` then `git status` -- generated files committed; `cargo make verify-codegen` clean.
- `cargo test -p zanshin-parity --test oracle` -- pass (the push verb's code path changed).
- `packages/zanshin_core`: `dart test test/ffi/push_test.dart test/ffi/tags_test.dart test/worker/tags_test.dart`; `cargo make --allow-private test-core-analyze`; `dart format --set-exit-if-changed`.
- `app/`: `flutter test test/features/sync test/features/graph test/features/shell test/features/home test/l10n test/architecture`; `cargo make --allow-private test-dart-analyze`; `dart format --set-exit-if-changed lib test widgetbook`.

**Manual checks:**
- Real app on a throwaway repo with `git.sign-on-push` and the `test` backend: tag a commit, see the notice, open Push, see the skipped commits, push, the toast stays. Catalogue states against the DS in Paper and Night.

**Verification notes (2026-11-27, gate rule: targeted checks only):**
- `cargo fmt --all --check` -- clean.
- `cargo test -p zanshin-jj --test it -- push:: tag_ops:: api_stability::` -- 102 passed (after the pass-2 patches).
- `cargo test -p zanshin-jj --lib` -- 463 passed.
- `cargo test -p zanshin-ffi --lib` -- 247 passed; `cargo test -p zanshin-ffi --test it tags_ffi::` -- 5 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` -- clean.
- `cargo make codegen` -- regenerated files committed with the code; `cargo make verify-codegen` after the commit -- no drift, tree clean.
- `cargo test -p zanshin-parity --test oracle` -- 570 passed on pass 1; the push verb's source (`crates/zanshin-jj/src/push.rs`) is byte-identical in the final tree (same diff hash), so not re-run.
- `packages/zanshin_core`: `dart test test/ffi/push_test.dart test/ffi/tags_test.dart test/worker/tags_test.dart` with the pinned env -- 27 passed; `dart format --set-exit-if-changed .` -- 0 changed; `cargo make --allow-private test-core-analyze` -- 0 findings in changed code.
- `app/`: `cargo make test-app test/features/sync test/features/graph test/features/shell test/features/home test/l10n test/architecture` -- 1504 passed; after the parent's `_typed` reshape, `graph_card_menu_test.dart` + `graph_move_sheet_test.dart` -- 66 passed; `dart format --set-exit-if-changed lib test widgetbook` -- 0 changed; `cargo make --allow-private test-dart-analyze` -- 0 findings in changed code.
- Not run (gate rule): `cargo make test` / `test-full` / `coverage`.
- Not done: the real-app run and the DS comparison in Paper and Night (deferred). Pass 1's implementer rendered the three catalogue states through Marionette (no DS comparison).

## Auto Run Result

Status: done
Blocking condition: none
Code commit: `184562a4238b8cd29213b13d469fda03e3ce7f5b`

**Summary.** With `git.sign-on-push` on, the push dry run now carries a `PushSignPlan` (the mutable commits the push signs and the immutable ones it skips), computed by `sign_sets`, the one function the real push signs from; the Push sheet says "Signs N commits" (or "Signs nothing") and lists the skipped commits, change id first and commit id dimmed, at most 10 plus "and N more". A new bridge read, `zanshin_tag_unsigned` / `RepoHandle.tagUnsigned`, returns the unsigned commits a tag would make immutable: jj-lib's immutable set on an uncommitted transaction with the tag set, minus the head's, minus ancestors of remote bookmarks (jj's `git` pseudo-remote excluded), filtered by sign-on-push's own test; with sign-on-push off it returns empty before any snapshot. "Create tag here…" and the tag move picker show an announced notice ("… Push first, then tag."); a confirm before the read lands reads at once and holds once, so the notice always shows before the tag is set, and a changed name drops the held confirm. Toasts built with `toastWithWarnings` that carry jj warnings stay until × (`ShellToastEntry.stays`); a newer toast still replaces them until Story 11.36's stack.

**Files changed** (52 in the code commit).
- `crates/zanshin-jj/src/push.rs` -- `sign_sets`, `needs_signing`, `commits_of`, `unsigned_commits`, `sign_plan`; `PushSignPlan`, `UnsignedCommit`, `GitPushOutcome.sign_plan`; the dry run fills it.
- `crates/zanshin-jj/src/tag_ops.rs`, `repo.rs`, `lib.rs` -- `Repo::tag_unsigned` (name and config checks before the snapshot) and `tag_ops::unsigned`.
- `schemas/envelope.fbs` + generated `envelope_generated.rs`, `envelope_zanshin.ffi_generated.dart`, `zanshin_ffi.h`, `bindings.dart` -- `UnsignedCommit`, `PushSignPlan`, `UnsignedCommits`, `TagUnsignedRequest`, appended members.
- `crates/zanshin-ffi/src/push.rs`, `tags.rs` -- sign-plan encoding; `zanshin_tag_unsigned`.
- `docs/ffi-abi.md` -- the new export and field.
- `packages/zanshin_core/lib/...` -- `GitPushResult.signPlan`, `PushSignPlan`, `UnsignedCommit`, `zanshinTagUnsigned`, `TagUnsignedCommand`, `RepoHandle.tagUnsigned`, exports.
- `app/lib/src/features/sync/push_sheet.dart`, `push_sheet_model.dart` -- the plan-driven signing note and the skipped list.
- `app/lib/src/features/graph/graph_unsigned_notice.dart` (new), `graph_name_sheet.dart`, `graph_move_sheet.dart`, `graph_card_menu.dart`, `graph_view.dart` -- the tag notice, its confirm hold and the `tagUnsigned` wiring.
- `app/lib/src/features/home/project_scope.dart`, `project_graph_host.dart` -- supply `tagUnsigned`.
- `app/lib/src/features/shell/shell_toasts.dart`, `graph_toasts.dart`, `sync_model.dart`, `home_page_view_model.dart` -- `stays` at every `toastWithWarnings` site.
- `app/lib/l10n/app_en.arb` + generated localizations -- new and reworded strings.
- `app/widgetbook/folders/sync.dart`, `graph.dart` -- three catalogue states.
- Tests: `crates/zanshin-jj/tests/it/{push,tag_ops,api_stability}.rs`, `crates/zanshin-ffi/tests/it/tags_ffi.rs`, `packages/zanshin_core/test/{ffi/push_test,ffi/tags_test,worker/tags_test}.dart`, app tests in `test/features/{sync,graph,shell,home}` and `test/helpers/fake_remote_sync.dart`.

**Inbound items.**
- I1 -- partly done (`184562a4238b8cd29213b13d469fda03e3ce7f5b`): all three parts of Ralph's 2026-11-22 decision are built: the push preview names what is signed and lists what stays unsigned, setting or moving a tag warns before it is set, and a toast with jj warnings no longer hides after the hold. Left: a newer toast still replaces a toast that stays, so a push warning followed by another toast can still be missed; the stack belongs to Story 11.36 scope 3 (deferred, in `deferred-work.md` under "Surfaced in Story 11.30").

**Review.** Two passes. Pass 1: 28 findings (high 1, medium 4, low 20, false 2, maybe-false 1) → bad_spec loopback (Amendment 1): the `git` pseudo-remote hid every commit on a local bookmark in a colocated repo (high), the notice could come after a fast confirm, and the read snapshotted for every user; patch-level rows folded into the amendment (announced notice, story's advice in the text, corrected pre-dry-run sentence, a move-tag test, colocated test, malformed-config dry-run test, wiring and toast tests, the 10-row cap test, doc fixes). Pass 2: 25 findings (medium 4, low 18, false 3): patched 1 medium entry (a held confirm could set a name the sheet no longer showed) and 2 low (↩ during a hold for an already-read name; the read's config-error test). Deferred: 2 (the toast stack → Story 11.36; the real-app and DS check, medium unverified). Rejected, with reasons in the triage log: the full commit list over the FFI, the per-name snapshot with sign-on-push on, dropped read warnings, no busy state during a hold, the skipped note's wording, the per-remote mismatch, extra unit tests for paths no caller uses, the doubled config check, side effects in `countFor`, live-region chatter, the cached synchronous-throw read, the stale-plan guard test, the copy paraphrase; false: the demo l10n marker, the menu-bar surface (none sets a tag), and `ctx.immutable` vs `templates.immutable()` (the same reference).

**Follow-up review recommended: false.** This run's last pass patched one medium entry and no high; pass 1's high was fixed through the spec loopback and re-reviewed in pass 2.

**Verification.** See the verification notes above: targeted Rust, FFI, parity, Dart core and app checks all pass; analyze and format clean; codegen committed and verified; the full gate is left to the story loop.

**Residual risks.** The coverage ratchet has not seen the new Rust code (`tag_ops.rs`, `push.rs` additions); the real-app run and the DS comparison are owed; with sign-on-push on, each distinct tag name typed in the name sheet runs the pre-verb snapshot (as `tag set` would).
