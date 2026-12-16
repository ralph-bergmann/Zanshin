# FFI ABI Reference

Low-level contract between the Dart layer (`packages/zanshin_core`) and the
compiled Rust cdylib (`zanshin_ffi`). Implementors of new FFI wrappers must
read this document together with `ADR-0001` (FlatBuffers envelope transport)
and `docs/rust-error-codes.md`.

---

## Token contract

Every **fallible composite** `extern "C"` function returns a `*mut ZanshinBuf`
**token** — never null.

| Step | Actor                                     | Action                                                    |
|------|-------------------------------------------|-----------------------------------------------------------|
| Rust | writes heap bytes into `ZanshinBuf`       | returns the pointer as a token                            |
| Dart | calls `FfiBuffer.fromToken(token)`        | reads `.bytes` (a `Uint8List` copy)                       |
| Dart | calls `buf.dispose()` / `NativeFinalizer` | Rust frees the allocation via `zanshin_buffer_free_token` |

The Dart copy is isolated from Rust memory; it is safe to send across isolate
ports and use after disposal. *(2026-10-01, Story 4.12: `zanshin_graph_topology` is the
one exception — its envelope is read through the `FfiBuffer` view and copied once into a
`TransferableTypedData`, so it crosses the isolate boundary with ONE copy instead of the
two every other envelope costs; see § GraphTopology payload below.)*

**Infallible functions return plain types — no envelope.** There are eleven:
`zanshin_ffi_version` (a `char *` the caller frees via `zanshin_string_free`),
`zanshin_network_token` (a `uint64_t`, Story 9.52), `zanshin_network_release` (a `bool`) and the
eight `void`-returning
ones — `zanshin_string_free`, `zanshin_buffer_free`, `zanshin_buffer_free_token`,
`zanshin_log`, `zanshin_logging_init`, `zanshin_events_register`,
`zanshin_events_unregister`, `zanshin_network_cancel` (Story 9.52).

The converse does **not** hold: returning an envelope does not make a function
fallible. `zanshin_diagnostics` returns a `ZanshinBuf *` token and is infallible
by contract (three compile-time constants plus one path resolution with a temp
fallback), so it carries no `# Errors` block and answers `ok == true` for every
input — the `internal.panic` backstop below is its only `ok == false` arm. It
is on the token path purely because its result is composite. "Infallible" in this
document means *has no `# Errors` block in `zanshin_ffi.h`* — twelve of the 126
exported symbols, these eleven plus `zanshin_diagnostics`.

`zanshin_buffer_free_token` frees **two** allocations: the payload the token
points at, and the token struct itself. It skips the payload when `ptr` is null
**or** `len == 0`, and always frees the token struct. So a caller that released
the payload through the synchronous `zanshin_buffer_free(ptr, len)` path can
still hand the token back for disposal by first zeroing `token.ptr` /
`token.len` — that is the only supported way to mix the two halves without a
double free, and it is what
`packages/zanshin_core/test/ffi/buffer_free_test.dart` does. Production Dart
never mixes them: `FfiBuffer` always uses the token path.

---

## Envelope format

Every token carries a FlatBuffers `Envelope` root (schema: `schemas/envelope.fbs`):

```
Envelope {
  ok:           bool           // true = success; false = error
  error:        FfiError?      // non-null only when ok == false
  data_type:    Payload        // union discriminant (NONE when ok == false)
  data:         Payload        // union value (absent when ok == false)
  precondition: Precondition?  // the pre-verb snapshot's report (Story 9.26), ok OR error
  warnings:     [Warning]?     // the call's CLI warnings (Story 9.32), ok OR error
}

FfiError { code: string; context: string?; hints: [string]?; left_behind: [string]?; revset: RevsetErrorDetail?; config_fault: ConfigFault?; }
Warning { code: string; message: string; }
```

**Success:** `ok = true`, `data` holds the concrete payload variant.  
**Error:** `ok = false`, `error.code` holds the dotted AR-P-4 code, `error.context`
holds human-readable detail, `error.hints` the CLI's hint lines, `error.left_behind` what a
failed init or conversion left on disk, `error.revset` a revset error's structured detail,
`error.config_fault` the setting or the file a config error, or a revset error of the graph, is about. See `docs/rust-error-codes.md` for the full registry.

### `FfiError.left_behind` — what a failed init or conversion left on disk (Stories 9.57, 9.58)

A failed `zanshin_repo_init` or `zanshin_repo_convert` deletes nothing: the disk is as `jj git
init` leaves it (the CLI's `do_init` propagates every error with `?`; the only cleanup is jj-lib's
own `.jj` removal when the workspace creation itself fails). Its error envelope names, in
`left_behind`, the paths the call created that still exist after the failure, outermost first,
canonical — known from the creating calls' own results, never from a check before them:

1. the destination, when this call created it. Like the CLI's `create_or_reuse_dir` a
   destination is created ONE level deep — a missing parent refuses "Failed to create workspace:
   …" and creates nothing — and an existing one is reused and never listed. Only
   `zanshin_repo_init` (and `zanshin_jj::convert_import`, which has no FFI symbol yet) creates a
   destination; a `..` spelling names the directory actually created;
2. `<root>/.jj`, when this call's jj-lib creation (`init_external_git` over an existing `.git/`,
   `init_colocated_git`, `init_internal_git`, `init_simple`) returned `Ok` — a `.jj` the
   workspace creation refused as existing is the user's and never listed;
3. `<root>/.git`, for a NEW colocated `zanshin_repo_init` (no `.git` before the call): jj-lib's
   `init_colocated_git` creates it and its own failure cleanup removes only `.jj`, so it is listed
   whether that creation returned `Ok` or not.

A later entry may lie inside an earlier one (the created destination and its `.jj/` / `.git/`). A
failure after the `trunk()` alias step also leaves `<config_dir>/jj/repos/<config-id>/`; it is not
listed. A `watcher.io_error` comes after a
successful creation and carries none: the repository on disk is complete and can be opened
again. The vector
is **absent** on every other error and on a refusal that wrote nothing — every reader treats that
as an empty list — so every other error, and `PANIC_FALLBACK_ENVELOPE`, keeps its bytes. It is
sourced from the call's report (the FFI `CallReport.left_behind`) and written by the error writer
only. This is not a warning: the CLI prints nothing about a half-initialised repo, so no warning
code exists for it. On the Dart side the thrown `ZanshinFfiException.leftBehind`
(`List<String>`, unmodifiable, `[]` when absent) carries it, so the UI can offer to remove it.

### `FfiError.hints` — the CLI's hint lines for a refusal (Story 9.56)

An error carries the jj CLI @ v0.46.0's `Hint:` lines for the same refusal in `hints`: verbatim
(a line may itself hold newlines, exactly as the CLI's `add_hint` text — e.g. `file untrack`'s
two-line hint is ONE entry), without the `Hint: ` heading, in the CLI's order. The vector is
**absent** when the refusal has no hint — every reader treats that as an empty list — so a
hint-less error, and `PANIC_FALLBACK_ENVELOPE`, keep their bytes. `context` never holds in-band
`Hint:` text. The same `FfiError` table is a drop-action row's `refusal` (`ActionOutcome`), so a
refused row carries the hints its verb's own call fails with. Warnings carry no hints (`Warning`
stays code + message); the CLI's `Config error` footer ("For help, see …") is printed by its
error printer, not a hint, and is not carried. Which codes carry hints, and which texts, is noted
per code in `docs/rust-error-codes.md`. On the Dart side the thrown `ZanshinFfiException.hints`
(`List<String>`, unmodifiable, `[]` when absent) and `ActionRefusal.hints` carry them; one helper
decodes both. A hint the UI shows as part of a successful verb's result travels in its payload
instead (e.g. `GitFetchResult.hints`, `GitPushResult.hints`).

### `FfiError.revset` — the structured revset error (Story 9.25)

A `jj.revset_parse_error` / `jj.revset_resolution_error` from `zanshin_graph_topology`,
`zanshin_find_changes` and each failed entry of `zanshin_revset_counts` carries a
`RevsetErrorDetail` beside its verbatim `context` (jj-lib's `Display` text) and its CLI `hints`
(`revset_parse_error_hint` / `revset_resolution_error_hints` @ v0.46.0, ported):

- `kind` — `RevsetErrorKind`, one to one with jj-lib's `RevsetParseErrorKind` then its
  `RevsetResolutionError` variants (append-only). It is the TOP-LEVEL error's kind: inside an
  alias it is `InAliasExpansion` (the hint comes from the bottom error, as the CLI's).
- `span` — parse errors only: `offset` and `length` in BYTES of the call's PRIMARY UTF-8
  expression (the topology's `revset`, a search's `expression`); `length` is `0` for a position
  and ABSENT when it is unknown — the span crosses lines, or pest's lone `^` underline, which it
  draws for an empty span and a one-char span alike. It points into the caller's text even inside
  an alias expansion. jj-lib 0.46 keeps the span private, so Rust reads it back out of jj-lib's
  pest render (` --> L:C` + the underline) — a documented shortcut until jj-lib exposes it.
  ABSENT for a resolution error, and for an error in any other text of the call (`prioritize`,
  `short_prefixes`, an anchor), whose span would index into that other text.
- `symbol` — the function, revision, alias, operator or prefix the error names (`fooo` for
  `fooo()`, `k` for an ambiguous `change_id(k)`); ABSENT = none.
- `candidates` — jj-lib's similar names (or the suggested operator); ABSENT = none.
- `message` — one sentence for a proportional-font UI (Story 10.30): a parse error reads
  `<Syntax error|Error> at <column>: <jj's message>` (no ` at N` without a span), followed by
  `: <cause>` per level of its source chain — the CLI's "Caused by:" lines: an alias or parameter
  expansion's inner error, a fileset's or a pattern's — without their columns; a resolution error
  is jj-lib's one-line text.

The table is **absent** on every other error, and on these codes from every other symbol (their
verbs keep only `context` + `hints`), so every other error and `PANIC_FALLBACK_ENVELOPE` keep their
bytes. It is sourced from the FFI `CallReport.revset`, which `precondition_envelope` keeps when it
attaches the verb's report. On the Dart side the thrown `ZanshinFfiException.revsetError`
(`RevsetErrorDetail?`, `null` when absent) carries it; a counts entry's own exception does too.

### `FfiError.config_fault` — the setting or the file a config error is about

jj's text for a broken template names neither the setting nor its file. A `jj.config_error` from a
call's start (the pre-verb step every workspace call shares), and any from `zanshin_graph_topology`,
`zanshin_log_defaults`, `zanshin_bookmarks`, `zanshin_tags`, `zanshin_revset_counts` or
`zanshin_find_changes`, therefore carries a `ConfigFault` beside its verbatim `context` and `hints`,
when it is about one setting or one file. So does the config stack that `zanshin_repo_open`,
`zanshin_repo_init`, `zanshin_repo_clone` or `zanshin_repo_convert` cannot read: the app can then lead
to the file although no project is open. An error that another verb raises after its start, or a
creation in one of its operations, has only `context` and `hints`.

A `jj.revset_parse_error` or `jj.revset_resolution_error` of `zanshin_graph_topology` carries a
`ConfigFault` too, beside `revset`, when the failing text is the config's own. Code, `context` and
`hints` stay jj's.

- A `revset` with the text of the effective `revsets.log` names `revsets.log` or an alias below it. Rust
  compares the texts, so a search that the user typed with the same text gets the fault too. When an id
  in it fails because the short-prefixes set does not load, the fault is in that set's setting.
- A `prioritize` with the text of the effective `revsets.log-graph-prioritize` always names that setting,
  never an alias below it. It goes with every request, so a caller can tell its error from the search's.
  One that cannot be evaluated is `jj.jj_lib_error`, without a fault.

The other texts that go with every `revset` fail as `jj.config_error`, so a caller never takes their
error for the search's: an anchor that calls a user's alias which does not parse (`trunk()`), and an id
in an anchor, in `prioritize` or in `immutable_heads()` when the short-prefixes set does not load.

The fields of the table:

- `setting` — the dotted name as the file writes it: `templates.op_summary`, `revsets.log`,
  `revset-aliases.<declaration>` or `template-aliases.<declaration>`. For a fault inside an alias it is the deepest text that the user
  set: a user's template that calls a built-in alias wrongly is named, not the alias. The same holds
  for a name that does not resolve in an alias below `immutable_heads()` or `revsets.log`. A revset that
  jj cannot evaluate has no faulty word, so there it is the outermost text that the user set. ABSENT
  when the file itself is at fault: it is no valid TOML, so it sets nothing.
- `path` — the file that sets it, or the broken file; ABSENT for a value that comes from no file.
- `scope` — `User` or `Repo` when `path` is the file `zanshin_config_file_read` opens for that scope,
  so the app can edit it. `Unspecified` for every other file (`conf.d`, the system's, the
  workspace's, a second `JJ_CONFIG` file).
- `text_before`, `text_faulty`, `text_after` — a template's text cut around the part jj refuses. A
  position without a width is widened to one visible character.
- `reason` — jj's reason for a template in one sentence, without its text or a position.

The last four are ABSENT for a file, and for a setting that is no template, or no string. The table is
**absent** on every other error, for a fault in no single setting or file (a file that cannot be read)
and for a value of jj's own defaults, so those errors and `PANIC_FALLBACK_ENVELOPE` keep their bytes. On the Dart side the thrown
`ZanshinFfiException.configFault` (`ConfigFault?`, `null` when absent) carries it, the template's
fields as `ConfigFault.template`.

### `warnings` — the CLI's `Warning:` blocks as coded facts (Story 9.32)

Every envelope-returning symbol may carry `Envelope.warnings`: the jj CLI @ v0.46.0's
`ui.warning_*` output for the same call, one `Warning` per CLI block, in the CLI's print
order (config-load warnings, the pre-verb snapshot and imports, the verb body,
`finish_transaction`). `code` is one of the registered `jj.*` warning codes
(`docs/rust-error-codes.md` § Warning Codes); `message` is the CLI's text, verbatim,
without the `Warning: ` heading and without hints. A warning never changes the
outcome: it rides the ok envelope AND the error envelope (a precondition that warned
before the verb refused keeps its warnings next to the error). The vector is
**absent** when there is nothing to warn about — every reader treats that as an empty
list — and never appears on `PANIC_FALLBACK_ENVELOPE`, whose bytes are unchanged.
Success without a caveat is `ok` with no warnings; there is no success code and no
severity. Config-load warnings are recorded once per call. On the Dart side every
`ZanshinWorker` / `RepoHandle` command result exposes them as `warnings`
(`List<ZanshinWarning>`), decoded by one shared helper — except `closeRepo` / `close`
(lifecycle) and `events` (a stream, not a command); a list result is a `WarnedList<E>`;
payloads nested in another payload carry none. The creations (Story 9.33) —
`zanshin_repo_init` / `_clone` / `_convert` — carry the creating call's warnings on the
`RepoHandle` ok envelope AND on every error envelope (including `watcher.io_error` after a
successful creation); in Dart `initRepo`, `cloneRepo` and `convert` return a
`CreatedRepoHandle` (a `RepoHandle` subtype, so existing callers compile unchanged)
exposing them as `warnings`; a refused creation throws `ZanshinFfiException` exposing them
as its `warnings` (e.g. `jj.clone_cleanup_failed`, which only an error envelope carries).
On every error envelope — handle-scoped, handle-less or creation — Dart reads the warnings
the same way: the thrown `ZanshinFfiException.warnings` (Story 9.35).
Every verb that runs the pre-verb snapshot — and `zanshin_workspace_root` with a `name` — may warn
`jj.trunk_alias_unresolved` right after the start-up environment's warnings (Story 9.56): a `trunk()` alias that parses but does not resolve
at the head makes the call run with `trunk()` = `root()`, as the CLI's `load_from_workspace` —
its immutable set, templates and every revset it parses, a graph walk's `builtin_log()` included.
Right after the start-up fix-up's notices, such a verb — and `zanshin_workspace_root` (both forms)
and every `zanshin_config_*` symbol, the two `config_file_*` editor halves only when their start-up
stack resolves (a stack that does not is theirs to repair, never a refusal) — warns
`jj.config_deprecated` once per
deprecated key the CLI's start-up migrates (Story 9.9; today only `fix.tools.<name>.line-range-arg`
→ `line-range-args`): "Deprecated <source> config: <description>"; the call runs with the migrated
key, the file is not rewritten. The creation paths (`zanshin_repo_init`, `zanshin_repo_clone`,
`zanshin_repo_convert`) warn it first, at their start-up check, on the ok and the error envelope.
`zanshin_commit_contents` (Story 4.10) never carries the vector, on the ok or the error
envelope: the op-pinned read loads no config and runs no snapshot, so it has nothing to warn
about (Dart still returns a `WarnedList`, always empty). The op-pinned searches
`zanshin_revset_counts` / `zanshin_find_changes` (Story 9.25) load the config, so their ok
envelope carries the alias load's warnings and the parse diagnostics (`jj.revset_diagnostic`,
in expression order); their call-level error envelopes carry the warnings collected before the
fault, in order — the CLI prints them before it fails *(2026-10-25, Story 9.25 closing run; they
carried none before)*.

**The start-up secure-config fix-up (Story 9.37).** At the start of every command the jj CLI
runs jj-lib's `SecureConfig::maybe_load_config` for the repo, then the workspace config
layer: a legacy `.jj/repo/config.toml` / `.jj/workspace-config.toml` is migrated into
`<config_dir>/jj/{repos,workspaces}/<id>/` (the legacy path becomes a symlink), a moved
repo's `metadata.binpb` is re-pointed, a copied repo's config is forked under a new id, a
missing secure directory is regenerated. Zanshin runs the very same function wherever it
plays a command's start-up — `zanshin_repo_open`, every symbol that runs the pre-verb
snapshot (see *`precondition`* below), `zanshin_workspace_root`, and the `zanshin_config_*` wrappers given a
`workspace_root` (not the `gc` pair) — and its notices (`jj.config_migrated`,
`jj.config_copied`, `jj.config_regenerated`) are the call's FIRST warnings, on the ok AND
the error envelope. `zanshin_repo_open` answers like a creation: the `RepoHandle` ok
envelope, the refusal and a late `watcher.io_error` all carry them; in Dart `openRepo`
returns an `OpenedRepoHandle` (a `RepoHandle` subtype) exposing them as `warnings`. The
notices are one-shot — the next call finds nothing left to fix.

### `precondition` — the pre-verb snapshot, whenever it ran (Story 9.26)

Like every jj CLI command, every handle-scoped symbol except `zanshin_repo_close`,
`zanshin_log_defaults`, `zanshin_workspace_root` (the CLI's command start-up only; with a `name`
also `workspace_helper_no_snapshot`'s), `zanshin_commit_contents` (the
continuation of the topology call's `jj log`, Story 4.10), the op-pinned searches
`zanshin_revset_counts` / `zanshin_find_changes` (Story 9.25), the dialog reads
`zanshin_ignore_options` / `zanshin_ignore_matches`, `zanshin_op_abandon` (the CLI's
`load_workspace`, Story 9.21), `zanshin_op_integrate` (the CLI's `workspace_helper_no_snapshot`,
Story 9.12) and
`zanshin_workspace_update_stale` (the recovery itself, see below) first runs the CLI's
`snapshot_impl`: under jj's own `git_import_export.lock` (colocated workspaces
only) it imports a moved Git HEAD (`import git head`), snapshots the working copy
into `@` (`snapshot working copy`), and imports the Git refs (`import git refs`) —
each an operation only when it changed something. So a READ can write
operations, exactly as `jj log` does. `zanshin_snapshot` runs it alone (the CLI's
`jj util snapshot`).

Whenever the verb's pre-verb snapshot ran, the envelope — ok **and** error —
carries the report in `Envelope.precondition`: the facts the CLI prints before a command runs
(`was_snapshot_taken`, the snapshot's untracked paths, the head/refs import
outcome and rebased counts, and the ref export failures as `finish`). The pure
notes — `@` was immutable, `.jjconflict` files present, a failed Git HEAD reset —
are not fields: they are `Envelope.warnings` (Story 9.32). On an error it is PARTIAL — every field
up to the failing step. The field is **absent** on every other symbol (open,
init, clone, detect, close, `zanshin_log_defaults`,
`zanshin_workspace_root`, `zanshin_commit_contents`, `zanshin_revset_counts`, `zanshin_find_changes` (Story 9.25), `zanshin_ignore_options`, `zanshin_ignore_matches`, `zanshin_git_remote_changes` (Story 9.24), `zanshin_op_abandon` (Story 9.21), `zanshin_op_integrate` (Story 9.12), the infrastructure symbols, async events, and every
`zanshin_config_*` symbol but one) and whenever
the call was refused before the verb ran (`ffi.null_pointer`, `ffi.invalid_handle`,
a request buffer that fails validation, and a `jj.invalid_input` that the CLI's clap refuses —
conflicting flags of `zanshin_rebase`, `zanshin_squash`, `zanshin_squash_plan`, `zanshin_split`,
`zanshin_new_change`, `zanshin_restore`, `zanshin_git_push`, `zanshin_op_diff`,
`zanshin_move_working_copy`, `zanshin_movement_targets` — which, as in the CLI, comes before
the snapshot). `zanshin_repo_convert` (Story 9.33) carries
the conversion's snapshot report — `jj git init`'s `maybe_snapshot` — iff that snapshot
started, on the ok and the error envelope (the state it describes stays on disk: a
conversion is never rolled back, Story 9.57); Dart exposes it as `CreatedRepoHandle.precondition`, never as
`lastPrecondition`, because a creation is not a verb on the handle — and a refused
conversion's as the thrown `ZanshinFfiException.precondition`. Every error envelope's
report reaches Dart that way (Story 9.35): the exception's `precondition` (`null` when
the envelope has none) — when a failed handle-scoped call's error envelope carries one,
the same report `RepoHandle.lastPrecondition` holds (one without a report leaves
`lastPrecondition` at the previous report while the exception's is `null`).
A failed pre-verb snapshot is `jj.stale_working_copy`, `jj.config_error` or
`jj.jj_lib_error`; every such symbol's row names all three. Before it, every such verb
builds the CLI's start-up environment in the CLI's order (fileset, revset and template
aliases, `immutable_heads()`, `revsets.short-prefixes`; Story 9.51's closing run): a
broken one is `jj.config_error` with nothing written, whether or not the verb renders a
template.

With `snapshot.auto-update-stale = true` (Story 9.23) a stale working copy is not refused:
the pre-verb snapshot runs the stale-working-copy recovery under its lock, reports it in
`Precondition.stale_recovery` (the facts the CLI prints ahead of the verb's output) and the
verb runs on the recovered state; a concurrent writer caught by that recovery is
`jj.concurrent_working_copy`. `zanshin_workspace_update_stale` runs the same recovery
explicitly and no pre-verb snapshot: its envelope's `precondition` is the recovery's
TRAILING snapshot report (the conversion precedent), on the ok and the error envelope.

`zanshin_config_set` (Story 9.28) is handle-less but runs the snapshot for
`user.name` / `user.email` with a workspace root — the CLI's `check_wc_author`,
whose failure it skips silently. Its envelope, ok or error, carries
`precondition` exactly when that snapshot ran — in Dart `ConfigSetResult.precondition`
on success, the thrown `ZanshinFfiException.precondition` on error (Story 9.35).

Every mutation whose CLI verb ends in `tx.finish` (all but `zanshin_file_track` /
`_untrack` and `zanshin_workspace_rename`, which the CLI commits through the locked working
copy) likewise runs the
CLI's `finish_transaction`: in a
colocated workspace it resets Git HEAD to `@`'s parent and exports the refs, and
if `@` became immutable it creates a new `@` on top. The refs the export could not
write ride `MutationResult.finish` (absent when none failed); `@` becoming immutable,
a failed HEAD reset, the export failures themselves and an empty identity are
`Envelope.warnings` (Story 9.32). A transaction that changed nothing skips all of it, as the
CLI's `tx.finish` ("Nothing changed."; Story 9.40): no operation is written (a `describe` with
the unchanged text, a fetch that brought nothing, an `undo` restoring an equal view, …),
`MutationResult.new_op_id` is the pre-call head op id, `finish` is absent and no finish warning
is raised.

`MutationResult.committed` says whether the call's own transaction wrote an operation: `true` on
the `tx.finish` path and for the raw commits (`zanshin_file_track` / `_untrack`,
`zanshin_workspace_rename`), `false` on the "Nothing changed." path. A snapshot or Git import
operation the same call wrote before the verb does not count. The flag describes the operation of
the result it sits in, so a nested precondition `git_refs` result reports its own import or export
operation. A caller must read this flag, not
compare `new_op_id` against a head it read in an earlier call: a foreign operation may land
between the two, and a no-op verb then returns that foreign head.

`MutationResult.skipped_rebases` is jj-lib's `num_skipped_rebases` of `zanshin_rebase`: the commits
left in place because their parents did not change, behind the CLI's "Skipped rebase of {n} commits
that were already in place." (`cli/src/commands/rebase.rs:630-635` @ v0.48.0), on both paths. It is
0 for every other verb.

`MutationResult.skipped_hidden` is the number of `zanshin_abandon` targets left alone because they
are already hidden, behind the CLI's "Skipping {n} revisions that are already hidden."
(`cli/src/commands/abandon.rs:99-105` @ v0.48.0). It is 0 for every other verb. When every target
is hidden, abandon writes nothing ("No revisions to abandon.", `abandon.rs:108-111`): `committed`
is `false` and `new_op_id` is the head from before the call.

`MutationResult.op_summary` is the summary of the operation `zanshin_op_restore` restored to, on
both paths: `templates.op_summary` rendered on it as plain text with jj-cli's operation template
language and the call's `[template-aliases]`, as the CLI prints it after "Restored to operation: "
(`cli/src/commands/operation/restore.rs:60-66` @ v0.48.0). It is absent for every other verb. A
`templates.op_summary` that does not parse refuses the restore at its start, as it refuses every
workspace call (`jj.config_error`). `MutationResult.op_summary_default` is `true`
when no config layer but jj's own defaults sets `templates.op_summary`; the text then starts with
the 12-character short op id. It is `false` when `op_summary` is absent.

`Payload` has **53** members (Story 9.21 appends `OpShow`, `OpDiffResult` and `OpAbandonResult`; Story 9.12 `OpIntegrateResult`). Two of them — `WatcherEvent` and `Progress` — are
returned by no exported symbol: they arrive asynchronously through the
`zanshin_events_register` callback (see *Async events* below). Union member order
is the wire discriminant, so the union is **append-only**.

### `internal.panic` — the universal backstop

Every fallible wrapper's body runs inside `envelope::catch`, a `catch_unwind`
that turns any Rust panic into an ordinary error envelope carrying
**`internal.panic`** with the panic message in `context`. Because it is universal
it is documented **only here**: it appears in no symbol's `# Errors` block and
therefore in no row of the symbol index below. Assume it for every symbol that
returns an envelope, including the otherwise-infallible `zanshin_diagnostics` —
that is the one way such a symbol can answer `ok == false`.

Once logging is initialised (`zanshin_logging_init`), a process-wide panic
hook also writes every panic — caught or not, on any thread — to the log at
`error`, with its location (`file:line`) and message, then runs the hook
installed before it. The message can hold what the panicking code put in it,
such as a path.

The backstop relies on the crate being built with `panic = "unwind"` (the
workspace default); under `panic = "abort"` `catch_unwind` cannot intercept at
all (`crates/zanshin-ffi/src/envelope.rs:499-502`).

**Coverage is not universal across the `void`-returning symbols.** Four of the
seven are wrapped and swallow a panic, having no channel to report on:
`zanshin_log` and `zanshin_logging_init` (`crates/zanshin-ffi/src/logging.rs`)
and `zanshin_events_register` / `_unregister`
(`crates/zanshin-ffi/src/events.rs`) — for `zanshin_log` deliberately, since
logging must never break its caller. The three deallocators —
`zanshin_string_free`, `zanshin_buffer_free`, `zanshin_buffer_free_token`
(`crates/zanshin-ffi/src/ffi_strings.rs`) — carry **no** `catch_unwind`, so a
panic in them would unwind across the C ABI. Their bodies are pointer-validity
checks plus a `drop`, which is why nothing was added; do not read the backstop as
a blanket guarantee that no panic ever crosses the boundary.

---

## Request-buffer contract

Eighty-four of the 126 exported symbols take their arguments as a **FlatBuffers
request buffer** — the ADR-0001 composite-input pattern — rather than as C
strings. Seventy-two use the handle-scoped three-parameter shape:

```c
ZanshinBuf* zanshin_<verb>(uint64_t handle, const uint8_t* data, uintptr_t len);
```

The nine `zanshin_config_*` symbols (Story 9.28) use the **handle-less
two-parameter shape**, every input — the workspace root included — inside the
request table (`workspace_root` absent = no workspace, the CLI run without `-R`):

```c
ZanshinBuf* zanshin_config_<verb>(const uint8_t* data, uintptr_t len);
```

They are handle-less on purpose: a stack only the workspace LOAD refuses (a
wrong-typed `git.*` key) makes `zanshin_repo_open` fail, and the config verbs are
how the user repairs it — exactly as the CLI's config commands never load the
workspace. With a `workspace_root`, every one of them but the `gc` pair still starts
like a CLI command (Story 9.37): the secure-config fix-up runs for the repo, then the
workspace layer — inside the start-up stack load, or first for the two `edit` halves,
which only TRY the stack's resolve afterwards (for its `jj.config_deprecated`) and never
refuse on it — so a legacy repo config is migrated (a copied repo's config
forked, a missing secure directory regenerated) even by a call that then refuses, and
its `jj.config_migrated` / `jj.config_copied` / `jj.config_regenerated` notices are the
envelope's first warnings, ok or error.

`zanshin_environment_adopt` (Story 9.36) uses the same two-parameter shape: the app
calls it once at start-up, before any worker or repo exists, so there is no handle to
pass — and, being handle-less and cheap (Rust only stores the map), it is called on the
app's main isolate, not through the worker.

This section is the whole convention. The per-symbol rustdoc in
`crates/zanshin-ffi/include/zanshin_ffi.h` does not repeat it.

### Building the buffer (Dart side)

Dart builds the table with the flatc-generated object builder and hands the bytes
to `withRequestBytes` (`packages/zanshin_core/lib/src/ffi/request_bytes.dart:46-54`),
which `malloc`-copies them, calls the wrapper, and frees the pointer in a
`finally`. `callWithRequest` (`:110-113`) composes that with `readToken` for the
common call-and-decode shape:

```dart
// packages/zanshin_core/lib/src/ffi/commit_views.dart:59
final Uint8List request = fbs.ShowRequestObjectBuilder(revset: revset, ...).toBytes();
return callWithRequest(request, (ptr, len) => zanshin_show(rawHandle, ptr, len));
```

**Ownership is the AR-P-5 *inbound* rule: Dart allocates AND frees; Rust only
borrows for the duration of the call.** That is the exact **reverse** of the
outbound token rule above, where Rust allocates and Dart releases the allocation
through `zanshin_buffer_free_token`. The two directions never mix: a request
buffer is never freed Rust-side, and a returned token is never freed by `malloc`.

An empty buffer is deliberately **not** collapsed to `nullptr`
(`request_bytes.dart:40-45`). Every caller passes a finished FlatBuffers buffer,
which always carries at least a root offset and a vtable — but if a zero-length
buffer ever did arrive, passing `nullptr` instead would change the observable
answer to `ffi.null_pointer`, which is a different refusal.

### Reading the buffer (Rust side) — the refusal ladder

All thirty wrappers share one reader shape (worked example:
`crates/zanshin-ffi/src/commit_views.rs:82-98`, whose module banner at `:51-56`
carries the SAFETY argument for the unbounded lifetime
`std::slice::from_raw_parts` produces — each reader builds its own slice in its
own scope and returns an OWNED struct, so the slice provably cannot outlive the
call). Five distinct refusals sit at five distinct layers:

| Order | Check | Code | `context` |
|-------|-------|------|-----------|
| 1 | `reject_null_request(data)` — `envelope.rs:183-191` | `ffi.null_pointer` | **absent** |
| 2 | `flatbuffers::root_with_opts::<fbs::X>(…)` verification — `envelope.rs:194-199` | `ffi.invalid_argument` | the flatbuffers verifier message |
| 3 | `expect_request_kind(req.kind(), …)` — the buffer was built for THIS wrapper | `ffi.invalid_argument` | `request kind mismatch: expected <K>, got <K>` |
| 4 | a required field is ABSENT from an otherwise valid table | `jj.invalid_input` | the field name |
| 5 | `session_from_handle(handle)` — the handle is `0` or the borrow yields `None` | `ffi.invalid_handle` | **absent** |

The two-parameter `zanshin_config_*` shape has rows 1–4 and **no row 5**: after the
required fields (row 4 there also refuses `ConfigScope::Unspecified` where a scope
is required, and `zanshin_config_list`'s scope-plus-`include_defaults` conflict)
come the verb's own codes. `zanshin_environment_adopt` has rows 1–4 and nothing after
them: row 4 refuses an absent or EMPTY `variables` vector (an empty environment is never
a login shell's — `variables is required`) and an entry whose `name` is absent or empty
(`variables[<i>].name is required`); an absent `value` is the empty value. A login shell
that could not be read never reaches Rust: the Dart reader reports it itself.

Row 4 is the *reader's* own required-field guard, which among the handle-taking
readers only seven have (`file annotate`'s `path`, `file search`'s `pattern`, `git remote add`'s `name`
and `url`, `git remote set-url`'s `name`, `interdiff`'s `from.id` / `to.id` — the
`id` inside a present `RevisionRef` union arm — since Story 4.10 `commit contents`'s
`operation_id`, and since Story 4.12 `graph topology`'s `revset`, `prioritize` and
`short_prefixes`), plus the `zanshin_config_*` readers
above (`name`, `value`, `path`, `text`, a required scope) and the
`zanshin_environment_adopt` reader (`variables`, each entry's `name`). `interdiff`'s "at least one of from or to" refusal is
*not* row 4: an absent side is a legal value there, and the pair is judged by the
jj layer after row 5. Refusals raised further in — an empty `names` vector, an
unparseable pattern, a malformed commit-id prefix — likewise come from the jj
layer and land AFTER row 5. The per-symbol `# Errors` bullets in
`zanshin_ffi.h` are an inventory, not an evaluation order; this table is the
order.

`InterdiffRequest`'s two `RevisionRef` unions add one refusal *shape* to row 2:
a union occupies two vtable slots (discriminant + value) and
`Verifier::visit_union` requires them present or absent **together**, so a
half-written union is an inconsistent-union failure at row 2 rather than
anything the reader ever sees. An out-of-**range** discriminant byte does verify
— a union tag is range-checked no more than a plain enum is — and is refused by
the reader, as `ffi.invalid_argument` naming the tag.

A **zero-length or garbage buffer** fails verification, so it lands on
`ffi.invalid_argument` — never on `ffi.null_pointer`. Only a genuinely null
`data` pointer produces `ffi.null_pointer`.

**The whole request buffer is judged before the handle is borrowed.** Every one
of the twenty handle-scoped wrappers calls its reader BEFORE `session_from_handle`, so rows 1
through 4 all precede row 5. That order is deliberate: a buffer built for the
wrong verb has to be refused on its own merits, not only when the caller happens
to hold a live handle. The only callers that see a different answer than they
would have before the tag landed are those that get BOTH wrong at once — a
malformed, mis-tagged or incomplete buffer together with a dead handle.

**The ladder starts only once `len` is honest.** `len` must describe exactly the
bytes readable at `data`; the reader builds its slice with
`std::slice::from_raw_parts(data, len)` before any verification runs, so a `len`
larger than the allocation is an out-of-bounds read — undefined behaviour, not a
refusal, and no ladder row covers it. That obligation is the caller's, and it is
repeated in every one of the thirty symbols' `# Safety` blocks.

Layer 4 is a different question from layer 2: the buffer verified, but the *table*
does not carry a field the verb requires. ABSENCE is meaningful throughout —
across these tables an absent field is the wire form of "the user did not supply
it", which is what applies the CLI's own default (`@` for a revision, `mutable()`
for `absorb`'s `into`, the current workspace for `workspace root`). An explicitly
present **empty string is a VALUE, not an absence**, and takes the value path.

### Interior NUL

A FlatBuffers string is length-prefixed, so a NUL survives the wire and would
land inside a jj change id, path, pattern, bookmark name or remote URL. It is
rejected **Dart-side, at two layers**:

- `rejectInteriorNul` / `rejectInteriorNuls`
  (`request_bytes.dart:56-73`, `:81-85`) throw an `ArgumentError` — the
  direct-caller backstop.
- The **primary** guard sits one layer up, on the calling side in `ZanshinWorker`
  and `RepoHandle`, because a throw inside the worker isolate comes back as
  `internal.dispatch_error` rather than as the documented `ArgumentError`.

The check is deliberately spelled at both layers for that reason.

**Rust does not re-check.** There is no `reject_interior_nul` beside
`reject_null_request`: both enforcement layers are Dart-side, so a caller that
bypasses the generated adapters can put a NUL into a request string and it will
reach jj-lib. The guard is the adapter, not the wrapper. (The `RequestKind` tag
below is guarded on BOTH sides for the opposite reason: mis-routing a buffer is a
wire-level hazard, not a value-level one.)

### The request tables

`schemas/envelope.fbs` declares **73** request tables. They are **not** members of
the `Payload` union (that union is response-only). Field order IS the wire
contract: field ids are assigned by declaration order and baked into both
committed codegen sides. `kind` is **always field 0**; any other change to a
request table's field order is an in-place WIP edit that MUST regenerate BOTH
committed codegen sides in the same commit.

Six tables are shared: `BookmarkTrackRequest` by `zanshin_bookmark_track` and
`zanshin_bookmark_untrack`, `TagTrackRequest` by `zanshin_tag_track` and `zanshin_tag_untrack`
(Story 9.59), `WorkspaceNamesRequest` by `zanshin_workspace_forget` and
`zanshin_workspace_remove`, `ChangeIdList` by three symbols (`zanshin_new_change`'s
`parents`, `zanshin_abandon`'s `change_ids` and `zanshin_parallelize`'s revisions, Story
9.16; its `insert_after` / `insert_before` lists — `jj new -A` / `-B`, Story 9.48 — and its
`revsets` list — `jj new <REVSETS>` as revset text, Story 10.44 closing run — are read only by
`zanshin_new_change`, the other two ignore them) and `SquashRequest` by two
(`zanshin_squash` and `zanshin_squash_plan`, Story 9.15 — the plan previews the
squash its caller is about to run, with the same arguments) and `MovementRequest` by two
(`zanshin_move_working_copy` and `zanshin_movement_targets`, Story 9.10 — the targets call lists
the candidates of the move its caller is about to run). Every other table has
exactly one caller, and no table is orphaned. 73 tables + 7 shared reuses = the 80
request-buffer symbols (Story 9.59 adds `TagSetRequest`, `TagDeleteRequest` and `TagTrackRequest`;
Story 9.25 adds `RevsetCountsRequest` and `FindChangesRequest`; Story
9.20 adds `GitPushRequest`, `RepoCloneRequest` and
`RepoInitRequest` — `zanshin_repo_init` / `zanshin_repo_clone` took two C strings / a string and
an `int32_t` backend before; Story 9.30 adds `GitFetchRequest` — `zanshin_git_fetch` took a
remote name and a cancel token before; Story 9.31 adds `DropActionsRequest`; Story 9.16 adds `RebaseRequest` and
`ArrangeRequest`; Story 9.9 adds `MetaeditRequest`, `DuplicateRequest` and `FixRequest`; Story
9.50 adds `SelectTreeRequest`; Story 9.21 adds `OpShowRequest` and `OpDiffRequest`; Story 9.12
adds `OpRestoreRequest` and `OpRevertRequest`; Story 9.10 adds `MovementRequest`).

Wherever a verb takes a change id as a revision argument (resolved by `zanshin-jj`'s
`op_support::resolve_commit`), the literal `@` is accepted too: the calling workspace's
working-copy commit, read after the pre-verb snapshot, as in the CLI's revision arguments
(v0.48.0). A divergent `@`'s card sends it, since its commit id may name the commit the snapshot
just replaced.

`ChangeIdRef` and `CommitIdRef` are **not** in that count. They are the two
members of the `RevisionRef` union carried by `InterdiffRequest`'s `from`/`to`,
so they are nested values, never a buffer root: nothing verifies them
standalone, and they carry no `kind` tag of their own — the tag belongs to the
request table that owns them. `EnvironmentVariable` (Story 9.36) is the same kind of
nested helper: the entries of `EnvironmentAdoptRequest`'s `variables` vector, `name` and
`value` as `[ubyte]` because an environment is not guaranteed UTF-8. `DropLocation` (Story 9.31) is one
too: the entries of `DropActionsRequest`'s `locations` vector, and so is `ArrangeAction`
(Story 9.16): the entries of `ArrangeRequest`'s `actions` vector, each a `kind`
(`ArrangeActionKind`: `Unspecified`, `SwapDown`, `SwapUp`, `Abandon`, `Keep` — append-only) and a
required `change_id` (absent: `jj.invalid_input` "change_id is required"; an absent `kind` —
`Unspecified` — or an unknown one: `ffi.invalid_argument`, never a silent `SwapDown`). Story 9.50
adds four: `FileSelection` and its `HunkKey`s (the entries of `SelectTreeRequest`'s `files`),
`TreeSelection` (the tree arm of `CommitRequest`, `SplitRequest` and — per source, inside a
`SourceTree` — `SquashRequest`) and `SourceTree` (the entries of `SquashRequest`'s `trees`).

#### The `RequestKind` tag

Nothing in the FlatBuffers layer tells one request table from another: a buffer
built for one verb verifies as another verb's table, because none carries a
`file_identifier` and several put one string in the same slot. Field 0 of every
request table is therefore `kind: RequestKind`, and every reader refuses a buffer
whose tag is not its own — row 3 of the ladder above, before any other field is
read and before the handle is borrowed.

The tag is per-**wrapper**, not per-table. For 49 tables the variant name plus
`Request` is the table name; `ChangeIdList` carries **three** kinds, `NewChange`,
`Abandon` and `Parallelize` (Story 9.16), because a per-table tag would have left the sharpest collision
unrefused — a buffer meant as `parents` abandoning those commits instead. Only
`NewChange` reads the table's `insert_after` / `insert_before` (Story 9.48) and `revsets`
(Story 10.44 closing run); non-empty `revsets` together with any of the three id lists is refused
`ffi.invalid_argument` while the buffer is read.
`SquashRequest` is the one deliberate exception: both of its wrappers accept the
single kind `Squash`, because a mis-routed buffer can only run or preview the SAME
squash — never a different verb. Its `edited_description` (Story 9.54) is read by both:
`zanshin_squash` writes it, `zanshin_squash_plan` only refuses it together with `message`
and otherwise ignores it.

`Unspecified = 0` is FlatBuffers' default for an absent field, so a buffer built
by a producer that never sets `kind` is **byte-identical to a pre-tag buffer**,
decodes as `Unspecified`, and is always refused. "Legacy buffer" and "forgotten
tag" are the same, always-refused state; nothing untagged is ever accepted as any
verb. The tag is caller-supplied data and is never trusted: a byte outside the
enum verifies (FlatBuffers range-checks no enum scalar) and is refused by the
same rung, printing as `got <UNKNOWN n>`.

Member order in `RequestKind` IS the wire value — it is append-only, like the
tables it tags.

The tag guards the **wire**, not the caller: a caller bypassing the generated
adapters can still set it by hand. What it removes is the silent
mis-**execution** — a mis-routed buffer is now a refusal.

This closes the former "request tables verify interchangeably" caveat, one of the
cross-cutting must-haves on the former central ledger, `deferred-work.md`
(in the git tag `v6-final`).

---

## RepoKind enum

Used by `zanshin_repo_detect` and its `RepoDetect` payload.

| Variant        | Value | Meaning                                                |
|----------------|-------|--------------------------------------------------------|
| `Jj`           | 0     | Path is a jj workspace (`.jj/` present).               |
| `Git`          | 1     | Path is a plain Git repo (`.git/` present, no `.jj/`). |
| `Neither`      | 2     | Path exists but contains neither.                      |
| `PathNotFound` | 3     | Path does not exist on disk.                           |

Order must stay identical to `zanshin_jj::RepoKind` and `fbs::RepoKind`
(generated from `schemas/envelope.fbs`).

---

## Symbol index

The cdylib exports **126** `extern "C"` functions. Every one has a row here; the
list is derived from `crates/zanshin-ffi/include/zanshin_ffi.h` and kept in sync
by `crates/zanshin-ffi/tests/it/ffi_abi_doc_sync.rs`, which fails if a header symbol
appears in neither a heading nor a first table cell of this file.

**The header rustdoc is authoritative for each code's CONDITION** — when a code
fires, what lands in `context`, which argument it blames. This index only *names*
the codes a symbol can return; read `zanshin_ffi.h`'s `# Errors` block for that
symbol to learn why. `internal.panic` is documented once under *Envelope format*
and is deliberately absent from every row.

Rows are grouped by noun: repository lifecycle, repo-state reads, commit views,
file reads, refs and workspaces, change mutations, bookmarks, working-copy tracking
and snapshot, git sync, config (Story 9.28), the start-up environment (Story 9.36), and
infrastructure. `—` means "not applicable": no request table, no success payload,
or no `# Errors` block.

| Symbol | Args | Request table | Success payload | Error codes | Story |
|--------|------|---------------|-----------------|-------------|-------|
| `zanshin_repo_open` | `(const char *path)` | — | `RepoHandle` | `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `ffi.null_pointer`, `ffi.utf8_error`, `watcher.io_error` | 3.4a (+9.37) |
| `zanshin_repo_init` | `(const uint8_t *data, uintptr_t len)` | `RepoInitRequest` | `RepoHandle` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.jj_lib_error`, `jj.git_repo_exists`, `jj.already_jj_repo`, `jj.convert_failed`, `jj.config_error`, `watcher.io_error` | 3.4a (+9.33, 9.20) |
| `zanshin_repo_clone` | `(const uint8_t *data, uintptr_t len)` | `RepoCloneRequest` (+ `cancel_token`, see § Cancel) | `RepoHandle` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.destination_not_empty`, `jj.network_error`, `jj.cancelled`, `jj.jj_lib_error`, `jj.config_error`, `watcher.io_error` | 3.4a (+9.33, 9.20, 9.20 closing run, 9.52, 9.57 closing run; `Progress`: 9.20) |
| `zanshin_repo_convert` | `(const char *path)` | — | `RepoHandle` | `jj.already_jj_repo`, `jj.not_a_git_repo`, `jj.convert_failed`, `jj.jj_lib_error`, `jj.config_error`, `ffi.null_pointer`, `ffi.utf8_error`, `watcher.io_error` | 3.4c (+9.33, leftovers 9.60/11.28) |
| `zanshin_repo_detect` | `(const char *path)` | — | `RepoDetect` | `jj.detect_failed`, `ffi.null_pointer`, `ffi.utf8_error` | 3.4c |
| `zanshin_repo_close` | `(uint64_t handle)` | — | — (no-payload success) | `ffi.invalid_handle` | 3.4a |
| `zanshin_status` | `(uint64_t handle)` | — | `Status` (both change ids ABSENT and `files` empty when this workspace has no `@` — the CLI's "No working copy.", no error) | `ffi.invalid_handle`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 3.4b (+9.12 closing run) |
| `zanshin_change` | `(uint64_t handle, const char *change_id)` | — | `Change` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 3.4b |
| `zanshin_op_log` | `(uint64_t handle, int64_t limit)` | — | `OpLog` | `ffi.invalid_handle`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 3.4b |
| `zanshin_op_show` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `OpShowRequest` | `OpShow` (see § Operation verbs) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.operation_not_found`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.21 |
| `zanshin_op_diff` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `OpDiffRequest` | `OpDiffResult` (see § Operation verbs) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.operation_not_found`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.21 |
| `zanshin_log_defaults` | `(uint64_t handle)` | — | `LogDefaults` | `ffi.invalid_handle`, `jj.config_error` | 4.9 |
| `zanshin_graph_topology` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `GraphTopologyRequest` | `GraphTopology` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.stale_working_copy`, `jj.config_error`, `jj.jj_lib_error`, `graph.dangling_edge` | 4.12 |
| `zanshin_commit_contents` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `CommitContentsRequest` | `CommitContents` (no `precondition`, no `warnings`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.operation_not_found`, `jj.change_not_found`, `jj.jj_lib_error` | 4.10 |
| `zanshin_revset_counts` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `RevsetCountsRequest` | `RevsetCounts` (no `precondition`; a count's own `FfiError`, see § Graph search) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.operation_not_found`, `jj.config_error`, `jj.jj_lib_error` | 9.25 |
| `zanshin_find_changes` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FindChangesRequest` | `FoundChanges` (no `precondition`, see § Graph search) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.operation_not_found`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.jj_lib_error` | 9.25 |
| `zanshin_show` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ShowRequest` | `ShowView` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.6 |
| `zanshin_evolog` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `EvologRequest` | `EvologView` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.6 |
| `zanshin_interdiff` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `InterdiffRequest` | `InterdiffView` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.6 |
| `zanshin_file_list` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileListRequest` | `FileList` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.4 |
| `zanshin_file_show` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileShowRequest` | `FileContents` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.path_not_found`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.4 |
| `zanshin_file_annotate` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileAnnotateRequest` | `FileAnnotation` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.invalid_input`, `jj.path_not_found`, `jj.not_a_file`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.4 |
| `zanshin_file_search` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileSearchRequest` (`binary`: `Detect` default / `AsText` = `--binary-as-text` / `Skip` = `--skip-binary`) | `FileSearch` (a `SearchMatch` with `binary` = "Binary file matches", path only) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.4 |
| `zanshin_bookmarks` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkListRequest` | `Bookmarks` (rows + tracking facts, see § `Bookmarks` payload) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 3.4b, 9.29, 9.19 |
| `zanshin_remotes` | `(uint64_t handle)` | — | `Remotes` | `ffi.invalid_handle`, `jj.config_error`, `jj.stale_working_copy`, `jj.not_a_git_repo`, `jj.jj_lib_error` | 3.4b |
| `zanshin_tags` | `(uint64_t handle)` | — | `Tags` (rows + tracking facts, see § `Tags` payload) | `ffi.invalid_handle`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.59 |
| `zanshin_git_push_remotes` | `(uint64_t handle)` | — | `GitPushRemotes` (the default push remotes; empty when none matches) | `ffi.invalid_handle`, `jj.config_error`, `jj.invalid_input`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.54 |
| `zanshin_git_fetch_remotes` | `(uint64_t handle)` | — | `GitFetchRemotes` (the default fetch remotes — the Fetch button's enable rule; empty when none matches) | `ffi.invalid_handle`, `jj.config_error`, `jj.invalid_input`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.30 |
| `zanshin_workspace_list` | `(uint64_t handle)` | — | `WorkspaceList` | `ffi.invalid_handle`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.7 |
| `zanshin_workspace_root` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `WorkspaceRootRequest` | `WorkspaceRoot` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.config_error`, `jj.workspace_not_found`, `jj.workspace_no_recorded_path`, `jj.jj_lib_error` | 9.7 |
| `zanshin_workspace_add` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `WorkspaceAddRequest` | `WorkspaceAddResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.workspace_exists`, `jj.destination_not_empty`, `jj.git_worktree_failed`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.no_working_copy`, `jj.concurrent_working_copy`, `jj.jj_lib_error` | 9.23 |
| `zanshin_workspace_update_stale` | `(uint64_t handle)` | — | `StaleRecovery` (+ `precondition` = the trailing snapshot) | `ffi.invalid_handle`, `jj.concurrent_working_copy`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.23 |
| `zanshin_workspace_forget` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `WorkspaceNamesRequest` (`kind` `WorkspaceForget`) | `WorkspaceRemoveResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.13 |
| `zanshin_workspace_rename` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `WorkspaceRenameRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.no_working_copy`, `jj.workspace_exists`, `jj.concurrent_working_copy`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.13 |
| `zanshin_workspace_remove` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `WorkspaceNamesRequest` (`kind` `WorkspaceRemove`) | `WorkspaceRemoveResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.13 |
| `zanshin_describe` | `(uint64_t handle, const char *change_id, const char *description)` | — | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 6.5 |
| `zanshin_new_change` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ChangeIdList` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 6.5, 9.48, 10.44 |
| `zanshin_edit` | `(uint64_t handle, const char *change_id)` | — | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 6.5 |
| `zanshin_abandon` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ChangeIdList` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 6.5 |
| `zanshin_restore` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `RestoreRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.stale_selection`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.3, 10.53 |
| `zanshin_absorb` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `AbsorbRequest` | `AbsorbResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.3 |
| `zanshin_squash` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `SquashRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.stale_selection`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.15 (+9.54, 9.50) |
| `zanshin_squash_plan` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `SquashRequest` | `SquashPlan` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.stale_selection`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.15 (+9.54, 9.50) |
| `zanshin_split` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `SplitRequest` | `SplitResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.stale_selection`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.15 (+9.54, 9.50) |
| `zanshin_rebase` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `RebaseRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.16 |
| `zanshin_parallelize` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ChangeIdList` (`kind = Parallelize`) | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.16 |
| `zanshin_arrange` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ArrangeRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.immutable`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.16 |
| `zanshin_simplify_parents` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `SimplifyParentsRequest` | `SimplifyParentsResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.change_not_found`, `jj.immutable`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.14 |
| `zanshin_metaedit` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `MetaeditRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.9 |
| `zanshin_duplicate` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `DuplicateRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.9 |
| `zanshin_fix` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FixRequest` (+ `cancel_token`, see § Cancel) | `FixResult` (see § `zanshin_metaedit`, `zanshin_duplicate`, `zanshin_fix`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.cancelled`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.9 (`cancel_token`, `timeout`: loop 9.9–9.12 second follow-on) |
| `zanshin_move_working_copy` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `MovementRequest` | `MutationResult` (see § `zanshin_move_working_copy`, `zanshin_movement_targets`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.stale_selection`, `jj.no_working_copy`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.10 |
| `zanshin_movement_targets` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `MovementRequest` | `MovementTargets` (see § `zanshin_move_working_copy`, `zanshin_movement_targets`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.no_working_copy`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.10 |
| `zanshin_drop_actions` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `DropActionsRequest` | `DropActions` (see § `DropActions` / `ChangeActions` payloads) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.31 |
| `zanshin_change_actions` | `(uint64_t handle, const char *change_id)` | — | `ChangeActions` (see § `DropActions` / `ChangeActions` payloads) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.31 |
| `zanshin_commit` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `CommitRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.no_working_copy`, `jj.invalid_input`, `jj.stale_selection`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.49 (+9.50) |
| `zanshin_select_tree` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `SelectTreeRequest` | `SelectedTree` (see § `zanshin_select_tree` — the GUI diff-editor contract) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.stale_selection`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.50 (`mode`: loop 9.9–9.12 second follow-on; `from`: 9.17) |
| `zanshin_diff` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `DiffRequest` | `Diff` (see § `Diff` payload) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 5.8 |
| `zanshin_diff_lines` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `DiffLinesRequest` | `DiffLines` (see § `DiffLines` payload) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 10.43 |
| `zanshin_resolve_list` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ResolveListRequest` | `ResolveList` (see § `zanshin_resolve_list`, `zanshin_resolve`, `zanshin_diffedit`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.no_conflicts`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.17 |
| `zanshin_resolve` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `ResolveRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.no_conflicts`, `jj.immutable`, `jj.stale_selection`, `jj.conflict_not_resolvable`, `jj.config_error`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.17 |
| `zanshin_diffedit` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `DiffeditRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.stale_selection`, `jj.config_error`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.17 |
| `zanshin_revert` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `RevertRequest` | `MutationResult` (see § `zanshin_revert`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.18 |
| `zanshin_undo` | `(uint64_t handle, bool allow_cross_workspace)` | — | `MutationResult` | `ffi.invalid_handle`, `jj.undo_cross_workspace`, `jj.nothing_to_undo`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 6.5 (+9.39) |
| `zanshin_redo` | `(uint64_t handle, bool allow_cross_workspace)` | — | `MutationResult` | `ffi.invalid_handle`, `jj.nothing_to_redo`, `jj.redo_cross_workspace`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.21 |
| `zanshin_op_abandon` | `(uint64_t handle, const char *operation)` | — | `OpAbandonResult` (see § Operation verbs) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.invalid_input`, `jj.operation_not_found`, `jj.config_error`, `jj.jj_lib_error` | 9.21 |
| `zanshin_op_restore` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `OpRestoreRequest` | `MutationResult` (see § Operation edits) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.operation_not_found`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.12 |
| `zanshin_op_revert` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `OpRevertRequest` | `MutationResult` (see § Operation edits) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.operation_not_found`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.12 |
| `zanshin_op_integrate` | `(uint64_t handle, const char *operation)` | — | `OpIntegrateResult` (see § Operation edits) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.operation_not_found`, `jj.invalid_input`, `jj.config_error`, `jj.jj_lib_error` | 9.12 |
| `zanshin_bookmark_create` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkCreateRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.bookmark_exists`, `jj.bookmark_tracked_remote_exists`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.8 |
| `zanshin_bookmark_delete` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkDeleteRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.8 |
| `zanshin_bookmark_move` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkMoveRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.19 |
| `zanshin_bookmark_advance` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkAdvanceRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.19 |
| `zanshin_bookmark_rename` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkRenameRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.bookmark_exists`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.19 |
| `zanshin_bookmark_set` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkSetRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.11 |
| `zanshin_bookmark_forget` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkForgetRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.11 |
| `zanshin_bookmark_track` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkTrackRequest` (`kind` `BookmarkTrack`) | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.11 |
| `zanshin_bookmark_untrack` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `BookmarkTrackRequest` (`kind` `BookmarkUntrack`) | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.11 |
| `zanshin_tag_set` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `TagSetRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.59 |
| `zanshin_tag_delete` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `TagDeleteRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.59 |
| `zanshin_tag_track` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `TagTrackRequest` (`kind` `TagTrack`) | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.59 |
| `zanshin_tag_untrack` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `TagTrackRequest` (`kind` `TagUntrack`) | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.59 |
| `zanshin_tag_unsigned` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `TagUnsignedRequest` | `UnsignedCommits` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 11.30 |
| `zanshin_file_track` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileTrackRequest` | `TrackResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.no_working_copy`, `jj.concurrent_working_copy`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.22 |
| `zanshin_file_untrack` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileUntrackRequest` | `UntrackResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.no_working_copy`, `jj.concurrent_working_copy`, `jj.path_not_ignored`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.22 |
| `zanshin_ignore_options` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `IgnoreOptionsRequest` | `IgnoreOptions` (no `precondition`, no `warnings`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.jj_lib_error` | 14.108 |
| `zanshin_ignore_matches` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `IgnoreMatchesRequest` | `IgnoreMatches` (no `precondition`, no `warnings`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.no_working_copy`, `jj.jj_lib_error` | 14.108 |
| `zanshin_ignore` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `IgnoreRequest` | `UntrackResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.config_error`, `jj.no_working_copy`, `jj.concurrent_working_copy`, `jj.path_not_ignored`, `jj.stale_working_copy`, `jj.jj_lib_error` | 14.108 |
| `zanshin_file_chmod` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileChmodRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.13 |
| `zanshin_file_edit` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileEditRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.44 |
| `zanshin_file_delete` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `FileDeleteRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.change_not_found`, `jj.revset_resolution_error`, `jj.immutable`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.44 |
| `zanshin_snapshot` | `(uint64_t handle)` | — | — (no-payload success; the report is `Envelope.precondition`) | `ffi.invalid_handle`, `jj.stale_working_copy`, `jj.config_error`, `jj.jj_lib_error` | 9.26 |
| `zanshin_git_fetch` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `GitFetchRequest` (+ `cancel_token`, see § Cancel) | `GitFetchResult` (see § `GitFetchResult` payload) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.not_a_git_repo`, `jj.config_error`, `jj.remote_not_found`, `jj.network_error`, `jj.cancelled`, `jj.stale_working_copy`, `jj.jj_lib_error` | 6.5 (domain side + `Progress`: 6.4a; `cancel_token`: 9.52; request + `GitFetchResult`: 9.30) |
| `zanshin_git_remote_changes` | `(const char *workspace_root, const char *remote_name, uint64_t cancel_token)` | — | `RemoteChanges` (the refs that moved, are new or were deleted upstream; empty = nothing new) | `ffi.null_pointer`, `ffi.utf8_error`, `jj.path_not_found`, `jj.repo_not_found`, `jj.remote_not_found`, `jj.not_a_git_repo`, `jj.config_error`, `jj.invalid_input`, `jj.network_error`, `jj.cancelled`, `jj.jj_lib_error` | 9.24, 9.30 |
| `zanshin_git_push` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `GitPushRequest` (+ `cancel_token`, see § Cancel) | `GitPushResult` (see § `GitPushResult` payload; a cancel is `failure.kind = Cancelled`) | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.bookmark_exists`, `jj.bookmark_tracked_remote_exists`, `jj.push_ref_refused`, `jj.push_commit_rejected`, `jj.revset_parse_error`, `jj.revset_resolution_error`, `jj.config_error`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.20 (+`Progress`) |
| `zanshin_git_import` | `(uint64_t handle)` | — | `GitImportResult` | `ffi.invalid_handle`, `jj.not_a_git_repo`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.5 |
| `zanshin_git_export` | `(uint64_t handle)` | — | `GitExportResult` | `ffi.invalid_handle`, `jj.not_a_git_repo`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.5 |
| `zanshin_git_colocation_status` | `(uint64_t handle)` | — | `GitColocationStatus` | `ffi.invalid_handle`, `jj.not_a_git_repo`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.45 |
| `zanshin_git_colocation_enable` | `(uint64_t handle)` | — | `GitColocationResult` | `ffi.invalid_handle`, `jj.not_a_git_repo`, `jj.no_working_copy`, `jj.invalid_input`, `jj.git_worktree_failed`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.45 |
| `zanshin_git_colocation_disable` | `(uint64_t handle)` | — | `GitColocationResult` | `ffi.invalid_handle`, `jj.not_a_git_repo`, `jj.invalid_input`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.45 |
| `zanshin_git_remote_add` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `GitRemoteAddRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.remote_exists`, `jj.not_a_git_repo`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.5 |
| `zanshin_git_remote_remove` | `(uint64_t handle, const char *name)` | — | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.config_error`, `jj.remote_not_found`, `jj.remote_nonstandard_config`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.5 |
| `zanshin_git_remote_rename` | `(uint64_t handle, const char *old_name, const char *new_name)` | — | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.utf8_error`, `jj.config_error`, `jj.invalid_input`, `jj.remote_not_found`, `jj.remote_exists`, `jj.remote_nonstandard_config`, `jj.not_a_git_repo`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.5 |
| `zanshin_git_remote_set_url` | `(uint64_t handle, const uint8_t *data, uintptr_t len)` | `GitRemoteSetUrlRequest` | `MutationResult` | `ffi.invalid_handle`, `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.remote_not_found`, `jj.not_a_git_repo`, `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error` | 9.5 |
| `zanshin_config_list` | `(const uint8_t *data, uintptr_t len)` | `ConfigListRequest` | `ConfigListResult` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `jj.config_parse_error` | 9.28 (+9.37) |
| `zanshin_config_get` | `(const uint8_t *data, uintptr_t len)` | `ConfigGetRequest` | `ConfigGetResult` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `jj.config_parse_error`, `jj.config_not_found` | 9.28 (+9.37) |
| `zanshin_config_path` | `(const uint8_t *data, uintptr_t len)` | `ConfigPathRequest` | `ConfigPathResult` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `jj.config_path_not_found` | 9.28 (+9.37) |
| `zanshin_config_set` | `(const uint8_t *data, uintptr_t len)` | `ConfigSetRequest` | `ConfigSetResult` (+ `precondition` iff the identity check snapshotted) | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `jj.config_parse_error`, `jj.config_path_not_found`, `jj.config_unrecognized_file`, `jj.config_would_overwrite` | 9.28 (+9.37) |
| `zanshin_config_unset` | `(const uint8_t *data, uintptr_t len)` | `ConfigUnsetRequest` | `ConfigUnsetResult` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `jj.config_parse_error`, `jj.config_path_not_found`, `jj.config_unrecognized_file`, `jj.config_would_delete_table`, `jj.config_not_found` | 9.28 (+9.37) |
| `zanshin_config_file_read` | `(const uint8_t *data, uintptr_t len)` | `ConfigFileReadRequest` | `ConfigFileText` | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_error`, `jj.config_path_not_found`, `jj.config_unrecognized_file` | 9.28 (+9.37) |
| `zanshin_config_file_write` | `(const uint8_t *data, uintptr_t len)` | `ConfigFileWriteRequest` | — (no-payload success) | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input`, `jj.path_not_found`, `jj.repo_not_found`, `jj.config_unrecognized_file`, `jj.config_parse_error`, `jj.config_error` | 9.28 (+9.37) |
| `zanshin_config_gc_list` | `(const uint8_t *data, uintptr_t len)` | `ConfigGcListRequest` | `ConfigGcList` (repo configs then workspace configs, each row's `kind` `Repo` / `Workspace`) | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.config_error`, `jj.config_path_not_found` | 9.28 |
| `zanshin_config_gc_delete` | `(const uint8_t *data, uintptr_t len)` | `ConfigGcDeleteRequest` | `ConfigGcResult` (deletes missing repo AND workspace config directories) | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.config_error`, `jj.config_path_not_found` | 9.28 |
| `zanshin_environment_adopt` | `(const uint8_t *data, uintptr_t len)` | `EnvironmentAdoptRequest` | — (no-payload success, no warnings) | `ffi.null_pointer`, `ffi.invalid_argument`, `jj.invalid_input` | 9.36 |
| `zanshin_network_token` | `(void)` → `uint64_t` | — | — | — | 9.52 |
| `zanshin_network_cancel` | `(uint64_t token)` → `void` | — | — | — | 9.52 |
| `zanshin_network_release` | `(uint64_t token)` → `bool` | — | — | — | 14.7 |
| `zanshin_ffi_version` | `(void)` → `char *` | — | — | — | 3.2 |
| `zanshin_diagnostics` | `(void)` | — | `Diagnostics` | — (infallible; see *Token contract*) | 3.8 (+11.6) |
| `zanshin_log` | `(int32_t level, const char *target, const char *message)` → `void` | — | — | — | 3.3 |
| `zanshin_logging_init` | `(void)` → `void` | — | — | — | 3.3 |
| `zanshin_events_register` | `(void (*callback)(ZanshinBuf *event))` → `void` | — | — | — | 3.6 |
| `zanshin_events_unregister` | `(void)` → `void` | — | — | — | 3.6 |
| `zanshin_string_free` | `(char *ptr)` → `void` | — | — | — | 3.2 |
| `zanshin_buffer_free` | `(uint8_t *ptr, uintptr_t len)` → `void` | — | — | — | 3.2 |
| `zanshin_buffer_free_token` | `(ZanshinBuf *token)` → `void` | — | — | — | 3.2 |

Every symbol not marked `→ char *` or `→ void` returns `ZanshinBuf *` — the
never-null token described under *Token contract*.

**The empty-identity note (Stories 9.27 → 9.32).** A call whose `finish_transaction`
committed an operation while `user.name` and/or `user.email` was empty in the effective
config stack carries a `jj.identity_missing` entry in `Envelope.warnings` — the jj CLI's
post-transaction "Name and email not configured." block (or its name-only / email-only
variant), verbatim. Story 9.27's `MutationResult.identity_missing` table
(`IdentityMissing { name, email }`) is gone: the warning is the fact's only carrier. It
is never a refusal: the commit was created with the empty identity, exactly as the CLI
creates it; nothing is emitted when both are configured or when the call committed nothing
(and not for `zanshin_file_track` / `_untrack`, whose CLI verbs skip the finish). The
pre-verb snapshot's own import finishes warn too, as the CLI's do. Since Story 9.33 the
creations carry it where the CLI's flow finishes a transaction: `zanshin_repo_clone` ONCE
after its single `clone` operation (the CLI, which finishes up to three transactions, warns
up to three times — a recorded Story 9.20 deferral), the conversion snapshot's own finishes;
never `zanshin_repo_init` (an empty-directory `jj git init` finishes nothing) and never the
conversion's raw commits.

---

## Per-symbol contracts

Five symbols carry more contract than their rustdoc can hold, and keep a prose
section: `zanshin_repo_detect` and `zanshin_repo_convert` here,
`zanshin_graph_topology`, `zanshin_log_defaults` and `zanshin_commit_contents` further down. For every other
symbol the rustdoc block above its declaration in `zanshin_ffi.h` is the contract.

### `zanshin_repo_detect`

```c
ZanshinBuf* zanshin_repo_detect(const char* path);
```

Classifies the repository kind at `path`.

**`Neither` and `PathNotFound` are success results**, not errors. Only a
genuine filesystem I/O failure (e.g. `EACCES`, `ENOTDIR`) yields an error
envelope.

When the result is `Neither` or `PathNotFound` and an enclosing jj or Git
repo is found by the consent-gated ancestor walk (FR-JJ-14), the payload
populates `suggested_root` and `suggested_kind`. The UI decides whether to
offer opening it — the backend never auto-opens.

The ancestor walk stops at the `$HOME` ceiling: a repo at or above `$HOME`
(e.g. a dotfiles repo at `~`) is intentionally **not** surfaced as a
suggestion, so `suggested_root` may be null even though an ancestor technically
contains a repo.

**Success payload:** `Envelope<RepoDetect>`

```
RepoDetect {
  kind:           RepoKind   // classification of path
  suggested_root: string?    // enclosing repo path, or null if no suggestion
  suggested_kind: RepoKind   // kind of the enclosing repo (only valid when
                             // suggested_root is non-null — D4 presence flag)
}
```

**Error codes:**

| Code               | Condition                                      |
|--------------------|------------------------------------------------|
| `jj.detect_failed` | Filesystem I/O error prevented classification. |
| `ffi.null_pointer` | `path` is null.                                |
| `ffi.utf8_error`   | `path` contains invalid UTF-8.                 |

---

### `zanshin_repo_convert`

```c
ZanshinBuf* zanshin_repo_convert(const char* path);
```

Converts the Git repository at `path` to a colocated jj workspace in-place
by calling `convert_colocated` (`zanshin_jj`). It runs the same sequence as
`jj git init` over an existing `.git/` (`do_init`'s External arm): `import git
refs` (skipped when it changed nothing), a `.jj/.gitignore` containing `/*`, then
the CLI's per-command snapshot under jj's Git import/export lock (Story 9.26) —
`import git head` re-parents `@` onto the Git HEAD by resetting the working-copy
STATE only, and `snapshot working copy` records a dirty work tree into `@` — and
finally, when `refs/remotes/upstream/HEAD` or `refs/remotes/origin/HEAD` names a
bookmark, `revset-aliases.'trunk()'` in the repo-level config file, which lives
**outside** `.jj/`, under `<config_dir>/jj/repos/<config-id>/config.toml`. No
work-tree file is written or deleted. `.git/` is written only by the CLI's own
colocated steps — jj exports back the refs it has just imported and, when the
snapshot recorded changes, adds intent-to-add entries for the new files to
`.git/index` (`@` is mutable after the conversion, so the snapshot takes the
CLI's `export_working_copy_changes_to_git` branch; the HEAD/index reset happens
only for an immutable `@`) — so no
user-visible ref and no HEAD is moved.

**What a failure leaves (Story 9.57).** The conversion never touches the working copy or
`.git/` beyond those steps, and it has no rollback of its own: on failure the disk is as `jj git
init` leaves it — only jj-lib removes the `.jj/` it started when the workspace creation itself
fails. The error envelope's `FfiError.left_behind` names the canonical `<root>/.jj` when the call
created it and it still exists (a failed re-open included), so the UI can offer to delete it. A
failure after the `trunk()` alias step also leaves the secure-config directory
`<config_dir>/jj/repos/<config-id>/` it created, as the CLI does; it is not listed in
`left_behind`. A config fault of the user-level stack or of the stack resolved for the new
workspace refuses before anything is written; the later config faults (the start-up environment,
e.g. a bad `immutable_heads()`; the refs step's import options; the snapshot knobs) fail after the
workspace was created, so they leave `.jj/` as the CLI does and name it in `left_behind`.

On success the function returns a live `RepoHandle` for the converted
workspace. The Dart worker stores the raw handle in its Model-A handle table
(`handleId → raw *mut RepoSession`) and returns an opaque `handleId` to the caller.

**The conversion's report (Story 9.33).** Both envelopes — ok and error — carry what
`jj git init` would have printed. `Envelope.precondition` is the report of the snapshot
the conversion runs, present iff it started (PARTIAL when it failed). `Envelope.warnings`
holds, in the CLI's order: the refs step's `jj.git_import_failed` (`git/init.rs:304`,
also when the step writes no operation) and colocated `jj.git_export_failed`
(`:311-312`); the config-load warnings (`jj.config_alias_invalid`,
`jj.config_alias_redefined`, `jj.revset_diagnostic`); the snapshot's own warnings (its
colocated refs import reports an unreadable ref a SECOND time, as the CLI does); then,
on the snapshot's success, `jj.snapshot_files_refused` / `jj.snapshot_paths_not_utf8`.
The refs step and the head import commit without a finish, so an empty identity is
warned only by a finish the snapshot itself runs. A failure keeps everything reported
before it, and the state it describes stays on disk.

**Success payload:** `Envelope<RepoHandle>`

```
RepoHandle {
  handle:     uint64   // raw *mut RepoSession reinterpreted as u64; opaque to Dart
  session_id: uint64   // process-unique event-correlation id (never reused);
                       // async events carry it — see "Correlation and demux"
  trackable_remote_bookmarks: [string]  // Story 11.22, see below
}
```

`trackable_remote_bookmarks` (Story 11.22): after a SUCCESSFUL `zanshin_repo_convert` or
`zanshin_repo_init` over an existing `.git`, the remote
bookmarks left untracked beside a local bookmark of the same name — the CLI's post-`jj git init`
hint list (`print_trackable_remote_bookmarks`, `init.rs:391-421` @ v0.47.0), `<name>@<remote>` in
the view's order. ABSENT (read as `[]`) when there are none, and from open, clone and a native or
new-`.git` init. Dart: `CreatedRepoHandle.trackableRemoteBookmarks`.

**Error codes:**

| Code                 | Condition                                              |
|----------------------|--------------------------------------------------------|
| `jj.already_jj_repo` | `.jj/` already exists at `path`.                       |
| `jj.not_a_git_repo`  | No `.git/` at `path` (or path does not exist).         |
| `jj.convert_failed`  | jj-lib, config-write or `detect_repo` I/O error during conversion; detail in `context`, the `.jj/` it left in `left_behind` (Story 9.57). |
| `jj.config_error`    | A user-level or new-workspace config fault refuses before anything is written; a later one (start-up environment, refs-step import options, snapshot knobs) leaves `.jj/` and names it in `left_behind`. |
| `ffi.null_pointer`   | `path` is null.                                        |
| `ffi.utf8_error`     | `path` contains invalid UTF-8.                         |
| `watcher.io_error`   | The filesystem watcher could not be armed, so no handle is returned (strict-fail, OQ-1 — see *Async events* below). It comes after a successful conversion: the repository on disk is complete, the envelope carries no `left_behind`, and the UI can open it again; detail in `context`. |

---

## Dart worker integration

Both functions are **handle-free** (path-in only). The Dart worker dispatches
them directly without a handle-table lookup:

```dart
case DetectRepoCommand(:final String path):
  final bytes = repo_ffi.zanshinRepoDetect(path);
  responseSP.send((commandId, BufferResult(bytes)));

case ConvertRepoCommand(:final String path):
  final bytes = repo_ffi.zanshinRepoConvert(path);
  _replyRepoOp(bytes, ...);  // stores handle on success, replies HandleResult(id, bytes)
```

Public `ZanshinWorker` API:

- `Future<RepoDetectResult> detect(String path)` — decodes via `decodeRepoDetectEnvelopeInternal`
- `Future<CreatedRepoHandle> convert(String path)` — stores handle, returns a
  `CreatedRepoHandle` whose `warnings` / `precondition` are decoded from the ok envelope
  `HandleResult` forwards (`decodeCreationReportInternal`, Story 9.33)

---

## Async events (Story 3.6)

FR-FFI-4's async Rust→Dart signal: Story 3.5's watcher events and FR-FFI-8's
future progress notifications both ride ONE process-global `NativeCallable`
sink, registered once by the Dart worker isolate at startup. There is no
per-handle callback registry.

### `RepoSession` — the handle is now a warm loader + watcher owner

Every handle-producing wrapper (`zanshin_repo_open`/`_init`/`_clone`/`_convert`)
constructs a `RepoSession { repo, watcher, dispatch }` and arms its filesystem
watcher **before returning** (AR-G-5). The `u64` handle Dart holds is a
`*mut RepoSession` (no wire/ABI change — handles were always opaque `u64`).
Each session owns one background dispatch thread that takes the watcher's
`PendingEvents` — at most one event per kind (op-heads, heartbeat, error),
each with its latest batch — and forwards each one, serialised, to the
process-global sink.
`zanshin_repo_close` stops the watcher (joins the debouncer thread) and joins
the dispatch thread **before** the session — and the repo it holds — is
dropped, so no callback can fire for a handle after `close` returns.

**Arming failure is strict-fail (OQ-1):** if the watcher cannot be armed
(e.g. a required `.jj` sub-path is missing or unwatchable), the wrapper
returns `watcher.io_error` and **no handle** — the repo is not left open in
an unwatched state. For `init`/`clone`/`convert` the arming comes after a
successful creation: the repository on disk is **complete** (only the arming
failed; it can be opened again with `zanshin_repo_open`, and a retried creation
sees an existing repo), the envelope carries no `left_behind` (Story 9.58), and
it still carries the creation's warnings / snapshot report (Story 9.33); `open`
leaves no residue. Post-arm watch degradation (e.g. an FS error after a
successful open) never re-uses this code string; it rides the event stream
instead (see `WatchError` below) — `watcher.io_error` is emitted in exactly
one place: the arming-failure envelope at open/init/clone/convert.

### Registration

```c
typedef void (*EventCallback)(ZanshinBuf* event);

void zanshin_events_register(EventCallback callback);   // NULL is a defensive no-op
void zanshin_events_unregister(void);
```

Both are **infallible, `void`-returning, and `catch_unwind`-wrapped** — like
`zanshin_log`/`zanshin_logging_init`, they are handle-free and callable from
**any isolate/thread** (exempt from the single-consumer rule, AD-2).

- `register` **overwrites** any previously registered callback — there is no
  stacking. A worker restart simply re-registers.
- `unregister` is **unconditional and idempotent** — there is no
  compare-and-clear against a specific callback pointer, because production
  runs exactly one worker per process. This lets the **main** isolate call
  `unregister` on unexpected worker death without knowing the dead worker's
  callback pointer (`ZanshinWorker._onWorkerDeath`).
- **Ordering on graceful shutdown is load-bearing:** every open repo is closed
  (joining its dispatch thread) **before** `zanshin_events_unregister()`,
  which runs **before** the Dart `NativeCallable.close()`. Invoking a
  `NativeCallable`'s pointer after `close()` is undefined behaviour
  (api.dart.dev); this ordering makes that clause unreachable in practice.
- **`unregister` is a barrier:** the dispatch path holds the registration lock
  **across** the callback invocation, so once `unregister` returns no dispatch
  thread can still be inside a callback it loaded earlier — closing the
  callable or killing its isolate afterwards cannot race a delivery.
- **Shutdown-ack timeout backstop:** if the worker never acks the
  `ShutdownCommand` (hung or died mid-shutdown), the main isolate kills the
  worker and calls `zanshin_events_unregister()` itself — the killed
  isolate's callable must not stay reachable while un-closed sessions'
  dispatch threads are still alive.
- **Unexpected worker death:** the main isolate unregisters the sink
  (unconditional-clear, see above) and kills the worker. The dead worker's
  open sessions — their watchers and dispatch threads — **leak by design**
  (same posture as the handle leak on worker death); after the unregister they
  dispatch into an empty sink and drop. An event whose callback invocation is
  concurrent with the death instant is an **accepted residual race**; tokens
  already queued in the dead isolate leak with it.

### Token ownership across the async hop

`NativeCallable.listener` calls are non-blocking: Rust's `callback(token)`
returns immediately, and the Dart handler runs later, on the isolate that
created the callable. Rust therefore must **not** free the buffer after
invoking the callback — the token transfers to Dart exactly like a
synchronous return value:

```dart
// packages/zanshin_core/lib/src/ffi/zanshin_raw_event.dart
void _handleNativeEvent(
  void Function(ZanshinRawEvent event) onEvent,
  ffi.Pointer<ZanshinBuf> token,
) {
  try {
    final Uint8List bytes = readToken(token);   // copies out, then frees the token
    onEvent(decodeEventEnvelope(bytes));
  } catch (e, st) {
    _log.warning('dropping malformed event: $e', e, st);  // never unwind into Rust
  }
}
```

`readToken` is the shared outbound helper in
`packages/zanshin_core/lib/src/ffi/request_bytes.dart:99-106` — the same one every
`extern "C"` adapter uses. This handler is its one caller whose token is not an
`extern "C"` return value; the guarantee is the same (Rust only ever posts a real
token), and the handler's own `try`/`catch` is what keeps a violation from
unwinding into the callback.

**Undelivered tokens at callable-close leak by design.** If the callable is
closed while events are still in flight, those tokens are never freed: the
envelopes a dispatch thread already posted to the listener's port and Dart has
not read yet. The watcher's one pending event per kind does not bound them (the
listener queues without waiting for Dart), but the leak is shutdown-only; the graceful-shutdown ordering above (repos closed → threads
joined → *then* the callable closes) makes the window empty in practice. No
machinery is built to reclaim it.

### Payload schemas

Both tables are appended to the existing `Payload` union (`schemas/envelope.fbs`)
— no second root type, no JSON, no `schema_version` (ADR-0001). Event
envelopes are always `ok == true`.

```
enum WatcherEventKind : byte { OpHeadsChanged, WorkingCopyHeartbeat, WatchError }

WatcherEvent {
  session_id:  uint64          // correlation id — process-unique, never reused
  kind:        WatcherEventKind
  paths:       [string]?       // absent for WatchError (null-for-absence)
  message:     string?         // set only for WatchError
}

Progress {
  session_id:  uint64          // same correlation id (a clone's: its cancel token, Story 9.52)
  operation:   string          // "fetch" (6-4a), "clone" or "push" (Story 9.20)
  progress:    float           // ∈ [0, 1]
  message:     string
}
```

Story 9.20 adds two producers. `zanshin_git_push` tags its events with the session's id like
`zanshin_git_fetch`; a push's progress arrives mostly as git sideband text, which Zanshin does not
forward, so a push may report none. `zanshin_repo_clone` has no session yet while it runs: it
allocates the session id BEFORE the clone and tags its events with it, so they carry the id the
returned `RepoHandle.session_id` names.

**Live delivery (Story 9.52).** `events::dispatch` runs on the calling thread, which for the four
network calls is no longer the worker's: the worker hands each fetch, push, clone and remote-change
poll (Story 9.24; its Dart progress operation `remote_changes` never emits, git sends no progress
for `ls-remote`) to a short-lived helper isolate (`Isolate.run`) and keeps serving, so the worker-owned
`NativeCallable.listener` receives the events while the call runs and forwards them to main
before the call's reply (one message queue per isolate). A clone is passed a non-zero
`cancel_token` (see *Cancel* below), which IS its session id: the worker maps that id to the handle
id it reserves for the clone BEFORE the helper starts, and announces the pair to main on the event
port, so the clone's progress is routed live under the handle id the clone will get (the mapping
is dropped again if the clone fails). In Dart each call's events are also its
`NetworkOperation.progress`.

`WatchError` is a **degraded-watch signal, not a failed call** — it never
carries the `watcher.io_error` code string (single-emission-point rule).

### Correlation and demux

Events carry the session's **`session_id`** — a process-unique `u64` allocated
from a monotonic counter when the session is armed (starts at 1; 0 is never
issued) and returned to the worker alongside the raw handle in the `RepoHandle`
payload (`RepoHandle { handle, session_id }`). The lookup lives in the
`registerEventSink` closure the worker installs
(`packages/zanshin_core/lib/src/worker/zanshin_worker.dart`): it reads
`sessionToId[raw.sessionId]` to recover the small dense `handleId` before
constructing the public `RepoEvent` sent to main; an unknown session id (a benign
close race) is logged and dropped, never thrown. Raw pointers still never reach
the main isolate (Model A holds); the raw handle is the worker-side token for
calls back INTO the cdylib — `zanshin_repo_close`, every read wrapper, and — since
Story 6.5 and Epic 9 — every mutation wrapper too.

**Resolved (2026-07-04) — raw-pointer ABA** (formerly a known accepted gap,
3-6 review): events used to carry the raw `*mut RepoSession`-derived `u64`; a
close → reopen could reuse the freed allocation's address, so a stale event
queued during the close window could be misattributed to the NEW repo's
`handleId` (first observed in the wild as a load-induced flake of the 3.6
two-repos isolation test, 2026-07-03). Session ids are never reused, so a
stale event can now only be dropped — never misattributed. Pulled forward
from Story 6-4a during the 3-10 code review (Ralph, 2026-07-04); Story 6-4a's
`Progress` producer inherits the same correlation id.

### Dart worker integration

- `lib/src/ffi/zanshin_raw_event.dart` — owns the `NativeCallable.listener`, the
  try/catch-wrapped native handler, and `registerEventSink` / `closeEventSink` /
  `unregisterEventSink`. It is **not** the only file that imports `dart:ffi`;
  every adapter under `lib/src/ffi/` does. The invariant is the layer boundary:
  **`dart:ffi` never reaches `lib/src/worker/`** — the worker deals in raw `int`
  handles and `Uint8List` envelopes only, which is what keeps `Pointer` out of
  the isolate seam.
- `lib/src/worker/repo_event.dart` — pure Dart `RepoEvent` sealed family
  (`OpHeadsChangedEvent` / `WorkingCopyHeartbeatEvent` / `WatchErrorEvent` /
  `ProgressEvent`), exported from `zanshin_core.dart`.
- `ZanshinWorker.events` — a broadcast `Stream<RepoEvent>` fed by the
  previously-unused (Story 3.9) event `SendPort`.
- `ZanshinWorker.close()` is now `Future<void>`: it sends a `ShutdownCommand`
  the worker uses to run the shutdown ordering above, then awaits an ack
  (bounded timeout) before killing the isolate as a backstop. Since Story 9.52
  the worker first cancels every running network call and runs the ordering
  only once no helper isolate still uses a session (see *Cancel* below).

---

## Cancel (Story 9.52)

The four network calls — `zanshin_git_fetch`, `zanshin_git_push`, `zanshin_repo_clone` and the
remote-change poll `zanshin_git_remote_changes` (Story 9.24) — take a **cancel token**:
`zanshin_git_remote_changes`' third argument, the `cancel_token` field of `GitFetchRequest` /
`GitPushRequest` / `RepoCloneRequest`. `0` (the absent-field default) is no token: the call is not
cancellable and never answers `jj.cancelled`.

`zanshin_fix` takes one too (`FixRequest.cancel_token`, loop 9.9–9.12 second follow-on): its tools
may run long, and the cancel is the CLI's Ctrl-C. It shares the token lifetime below, but not the
kill scope: fix never puts the token into an environment. Each tool runs as the leader of a process
group of its own, and a cancel kills the RUNNING tool's group — SIGTERM, then SIGKILL if the tool
has not exited 2 s later (its pipes are then waited for at most another 2 s, so a descendant that
left the group cannot hang the call). Its checkpoints: right after the pre-verb snapshot, before
each tool run, and after the tools before the finish. A cancelled fix answers `jj.cancelled` and
writes NO operation (the snapshot's stays, blobs already written are unreferenced) — the CLI's
Ctrl-C exits before `tx.finish`; the tools' warnings so far ride the refusal, but — as on any
refusal — no `FixResult` is returned, so the tools' stderr collected so far is not. The same
group kill ends a run that overruns its `fix.tools.<name>.timeout` (see § `zanshin_metaedit`,
`zanshin_duplicate`, `zanshin_fix`).

**Token lifetime.** `zanshin_network_token()` returns a fresh id from the session-id counter
(never `0`, never reused, never a live session's id) and registers it; the call it is passed to
attaches it and ends it when it returns. `zanshin_network_cancel(token)` sets the token's flag; it
is idempotent, callable from any thread, and a no-op for `0`, an unknown or a finished token. A
token cancelled before its call starts (a call queued behind another call on its handle) makes the
call start cancelled. A clone uses a live (registered, not finished) token as the new session's
id, so its `Progress` events are routable before it returns (*Payload schemas* above).
The caller that allocated a token releases it once the call has ended, whatever the outcome:
`zanshin_network_release(token)` removes a token that is still registered and that no running call
holds — a call whose request reader refused before it reached the verb, or a call never made — and
returns whether it removed one. It leaves an attached, unknown, already released or `0` token alone
(`false`), so a late release cannot pull the token from a running call; a cancel of a released
token is a no-op.

**Checkpoints.** A cancelled token refuses at its verb's next checkpoint:

- fetch: before git's fetch, and after it but before the import — a cancelled fetch imports
  nothing and writes no operation;
- clone: before and after the fetch's git work (the fetch and the default-branch query), inside
  the clone's clean-up scope, so what the clone created is removed (a pre-existing empty
  destination stays) — `jj.clone_cleanup_failed` warns as for any failure there;
- push: before each remote's git push. There is no checkpoint after the last remote: once every
  remote's git push has run, the push finishes normally;
- remote-change poll: before its `git ls-remote`, and after it before the diff — it writes nothing
  either way.

A `git` failure while the token is cancelled is the cancel too (a killed git is indistinguishable
from any other failure in jj-lib); every other error passes through unchanged — a refusal raised
before the call reaches a checkpoint (no git backend, a malformed config key, a refused push
argument) answers exactly as it does without a cancel.

**Kill scope.** While a cancelled token's call runs, Zanshin polls every ~50 ms for the call's git
processes among the DESCENDANTS of its own process and signals them: SIGTERM first (git removes its
lock and temp files, as on the CLI's Ctrl-C), SIGKILL for any still alive 2 s after the cancel. Each
one is stopped (SIGSTOP) before its children are listed and continued (SIGCONT) after the signal,
so a child it forks during the scan cannot escape as the orphan of a killed parent. The polling keeps
running until the call ends, so a git spawned after the cancel is caught too.
Which descendants are the call's: every git of a call that carries a token runs with
`ZANSHIN_CANCEL_TOKEN=<token>` in its environment (added to jj-lib's `GitSubprocessOptions`, which
git's helpers inherit), and a process whose environment carries that exact pair is the call's,
with its descendants. macOS hides the environment of Apple's platform binaries from other processes
(`sysctl(KERN_PROCARGS2)` stops after the arguments) — `/usr/bin/git`, the Command Line Tools' git
and its helpers, `/bin/sh`, `ssh` — so for a process whose environment is hidden its arguments
decide instead: jj-lib runs every git as `git … --git-dir <dir> …`, and the call names its
repository's git dir — used only when exactly one live call watches that dir (two calls on two
handles of one repository give that dir no fallback; the environment match still applies). No
other process is signalled. Residual: a git without a token on that dir — a concurrent `workspace
add`'s worktree git — is not told apart from the call's. Elsewhere than macOS a cancel sets the flag
and the checkpoints refuse, nothing more.

**Outcomes.** A cancelled fetch, clone or remote-change poll answers `jj.cancelled` (context `Cancelled`); a
cancelled push answers its ok `GitPushResult` with `failure.kind = Cancelled` (message
`Cancelled`), `recorded = false`, and the per-remote rows saying which remotes' git push completed
(`PushRemote.finished`, `PushRef.status`) — the push failure model of Story 9.20 keeps a push's
outcome data. A remote whose git push the cancel killed is not `finished`, though the remote may
already have accepted some of its refs, as after any failed git push. A cancel that arrives after
the last checkpoint and after the git work changes nothing.

**Dart.** The worker owns the tokens: each fetch, push and clone runs on a short-lived helper
isolate (`Isolate.run`) with a token the worker allocates (`zanshin_network_token`, on the worker)
and releases after the call by any path (`zanshin_network_release`), and every call on the same handle — `closeRepo` included — waits for it in arrival order, so the
helper is the only isolate touching the raw session (AD-2; Rust adds no handle locking). Calls on
other handles, handle-free commands and events do not wait. `ZanshinWorker.gitFetch` / `gitPush` /
`cloneRepo` and `RepoHandle.gitFetch` / `gitPush` return a `NetworkOperation<T>`: `result` (the
verb's payload and refusals as before), `progress` (this call's `ProgressEvent`s, closing with
`result`) and `cancel()` (a `NetworkCancelCommand`; a no-op after `result` completed or after the
worker closed). A helper isolate that throws answers `internal.dispatch_error`. `RepoHandle.fix` /
`ZanshinWorker.fix` run the same way and return a `NetworkOperation<FixResult>` whose `progress`
stays empty.

---

## GraphTopology payload and `zanshin_graph_topology` (Story 4.12)

The whole revset's index-only topology (Story 4.10's `zanshin_jj::Repo::graph_topology`)
crosses FFI as a `GraphTopology` member of the `Payload` union — in **slot 11**, the slot
the removed `GraphSlice` held (union member order is the wire discriminant; nothing was
renumbered). The payload is **scalar vectors indexed by node plus CSR offset vectors** for
the edges and the anchors — no table per node — so Dart reads it through typed-data views
with O(1) access per node. The symbol calls `Repo::graph_topology`, encodes the ids
(`crates/zanshin-ffi/src/graph.rs::TopologyIds::encode`) and serialises the result
(`graph_topology_to_envelope`). The card content of a node is `zanshin_commit_contents`
(below) at the returned `operation_id`.

*(2026-10-01, Story 4.12: this replaces the `GraphSlice` payload and `zanshin_graph_slice`
of Stories 4.2 / 4.6 / 4.8 — lanes, per-row metadata, synthetic "(elided revisions)" rows —
together with the `zanshin-graph` lane crate. The layout is computed in Dart (Story 4.11);
`zanshin_jj::Repo::walk_graph` stays as the `jj log`-faithful read. The old section is in
git history.)*

### `zanshin_graph_topology`

```c
ZanshinBuf* zanshin_graph_topology(uint64_t handle, const uint8_t* data, uintptr_t len);
```

**Request:** `GraphTopologyRequest { kind: GraphTopology, revset, prioritize,
short_prefixes, anchors, with_timestamps }` (the *Request-buffer contract* above; the
request is read BEFORE the handle is borrowed). Every argument is a caller pass-through
(FR-JJ-17); Rust bakes in no default:

- `revset` — the nodes, in `jj log` order (children before parents, `prioritize` first).
  **Required** (row 4 of the refusal ladder: `revset is required`). The CLI's
  `revsets.log` default is the Dart constant `defaultLogRevset` (and the effective value is
  `zanshin_log_defaults`' `log`), a pre-fill the UI passes explicitly.
- `prioritize` — `jj log`'s `revsets.log-graph-prioritize`. **Required.** CLI default
  `present(@)` (Dart `defaultGraphPrioritize`); `none()` = none; a blank expression is a
  `jj.revset_parse_error`.
- `short_prefixes` — the shortest-prefix disambiguation set. **Required.** CLI default
  `revsets.log` (Dart `defaultShortPrefixes`). An **EMPTY string DISABLES**
  disambiguation (full-index prefix lengths) — the CLI's toggle, deliberately unlike
  `prioritize`. A PARSE failure is a hard `jj.revset_parse_error`; everything that can
  only fail while LOADING the disambiguation index — symbol resolution included — is a
  `jj.short_prefixes_failed` warning and degrades to full-index prefixes, as the CLI does
  (`cli/tests/test_log_command.rs::test_log_bad_short_prefixes` @ v0.46.0).
  *(2026-10-25, Story 9.25 closing run: the set also disambiguates the SYMBOLS of `revset`,
  `prioritize` and every anchor — one id-prefix context per call, as the CLI's
  `default_symbol_resolver` — so a short id prefix unique within it resolves; a set that fails
  to load then refuses an id-prefix-shaped symbol with `jj.revset_resolution_error`, or with
  `jj.config_error` when an `immutable_heads()` that does not resolve or cannot be evaluated is
  the cause.)*
- `anchors` — an ordered list of revsets, each intersected with `revset` and evaluated
  once; the layout's priority rule reads the node indices each selects. An ABSENT vector is
  the empty list. The editable pre-fill is the Dart constant `defaultGraphAnchors`
  (`['trunk()', 'present(@)']`); nothing applies it on its own.
- `with_timestamps` — load each non-root commit for its committer timestamp (the one
  per-node object load; per call, never cached). Absent = `false`.

All three expressions and every anchor resolve aliases from the repo's EFFECTIVE jj config
(Story 4.9), re-read per call. Interior NULs are guarded Dart-side (*Interior NUL* above).

**Precondition and warnings.** The call runs the pre-verb snapshot exactly once (Story
9.26) and re-derives from the head operation; Rust retains nothing (ADR-0002). Its
envelope carries `precondition` and `warnings` on the ok arm and on every error arm after
the snapshot ran (the shared `precondition_envelope`), and `RepoHandle.lastPrecondition`
is updated by every ok call. The op-heads watcher's `OpHeadsChangedEvent` is the UI's
re-request trigger.

**Success payload:** `Envelope<GraphTopology>` (n nodes, E edges, A anchors):

```
enum GraphEdgeKind : byte { Direct, Indirect, Missing }   // == zanshin_jj::GraphEdgeKind order
enum TopologyRefKind : ubyte { Bookmark, Tag }

TopologyRef {
  node:       uint             // the node index
  kind:       TopologyRefKind
  name:       string
  remote:     string           // ABSENT (Dart null) for the local entry
  synced:     bool
  conflicted: bool
  tracked:    bool             // CLI `tracked` keyword: remote entry's ref is tracked; false for local (Story 11.21)
}

TopologyWorkingCopy {
  node:      uint
  workspace: string
}

GraphTopology {
  operation_id:         string                 // full hex; the content call's pin
  all_count:            ulong                  // |all()|, VISIBLE commits only
  commit_ids:           [ubyte]                // n × commit_id_stride raw id bytes
  change_ids:           [ubyte]                // n × change_id_stride raw id bytes
  commit_id_stride:     ubyte                  // bytes per id; 0 iff n = 0
  change_id_stride:     ubyte                  // bytes per id; 0 iff n = 0
  flags:                [ubyte]                // n; bit 0 working_copy, 1 immutable, 2 hidden,
                                               //    3 divergent, 4 root, 5 has_change_offset
  change_offset:        [uint]                 // n; meaningful iff flags bit 5, else 0
  change_id_prefix_len: [ubyte]                // n; hex digits
  commit_id_prefix_len: [ubyte]                // n; hex digits
  parent_count:         [uint]                 // n; Missing parents included, 0 for the root
  edge_start:           [uint]                 // n + 1; edge_start[0] == 0, edge_start[n] == E
  edge_target:          [int]                  // E; node index, -1 iff Missing
  edge_kind:            [GraphEdgeKind]        // E; jj stream order, repeated targets kept
  timestamps:           [long]                 // n iff requested (epoch ms), ABSENT otherwise
  refs:                 [TopologyRef]          // sorted by node; per node bookmarks, then tags
  working_copies:       [TopologyWorkingCopy]  // sorted by node
  anchor_start:         [uint]                 // A + 1
  anchor_node:          [uint]                 // anchor_start[A] entries, ascending per anchor
  extra_operation_ids:  [string]               // appended 2026-10-26; at_operation() ops, full hex
}
```

- **Every vector but `timestamps` is always written**, empty when n = 0 (`edge_start` is
  then `[0]` and `anchor_start` has A + 1 zeros). A reader treats an absent one, or one of
  the wrong length, as a malformed buffer.
- **Ids are raw bytes at one fixed stride per column** (OQ 2 option (b), decided by
  measurement — spec-4-12 § Measurements): node i's id is `[i × stride, (i + 1) × stride)`
  of its column. A reader formats a commit id as lowercase hex and a change id as jj
  reverse-hex (nibble v → `'z' − v`, high nibble first: 0 → `z`, 15 → `k`; jj-lib
  `hex_util.rs`). Rust refuses an id it cannot encode (odd length, a digit outside its
  alphabet, a stride mismatch) as `jj.jj_lib_error` — `zanshin-jj` never produces one.
- **Flags** are one byte per node (bits 6–7 zero). `has_change_offset` is the presence bit
  of `change_offset` — flatc 25.12.19 has no optional scalar for Dart.
- **Edges (CSR).** Node i's edges are `[edge_start[i], edge_start[i + 1])`, in jj's stream
  order with repeated targets kept: a merge can carry a Direct AND an Indirect edge to one
  node. `edge_target` is **kind-gated**: defined iff `edge_kind != Missing`; a Missing
  edge's slot holds **−1** (not 0), so a reader that skips the kind check fails loudly
  instead of linking node 0. A Missing edge carries no target id (OQ 3). No synthetic
  "(elided revisions)" node exists.
- **Null for absence.** `timestamps` is absent iff the call did not request them; when
  present, the root's slot is 0 and reads as `null` in Dart (the root carries none).
  `change_offset` reads `null` without its presence bit, a Missing edge's target `null`,
  a local ref's `remote` `null`.
- **Refs / working copies** are sparse tables sorted by node: per node its bookmarks, then
  its tags, each in `zanshin-jj`'s order (the CLI's `collect_distinct_refs` filter: a
  tracked-and-synced remote entry is not emitted); working copies per node in `zanshin-jj`'s
  order, empty in a single-workspace repo (the CLI's guard).
- **Anchors (CSR).** Anchor a's nodes are `anchor_node[anchor_start[a] .. anchor_start[a + 1]]`,
  ascending (= `jj log` order); an anchor selecting nothing in `revset` is an empty range.
- **`all_count`** is `|all()|` by iterating — the VISIBLE commits only, so a revset naming
  hidden commits can yield more nodes than `all_count`.
- **`extra_operation_ids`** are the operations the revset's `at_operation()`s brought in, in
  jj-lib's order (empty without them; always written — Dart's `GraphTopologyView` treats an
  absent one as malformed). Their commits may be outside `operation_id`'s index: pass them
  as `CommitContentsRequest.extra_operation_ids` so the content call checks and loads against
  the same merged index (`GraphTopologyView.extraOperationIds`).
- **Indices** fit `u32` / `i32`: a FlatBuffer is smaller than 2 GiB, so the saturating
  casts Rust carries are unreachable.

**Copies across the isolate boundary.** The topology crosses with **one** copy: the worker
reads the native buffer through `FfiBuffer.bytes` (a view over Rust's allocation), copies it
ONCE into a `TransferableTypedData`, frees the native buffer and sends a `TransferResult`;
the main isolate's `materialize()` hands the bytes over without a further copy, and
`GraphTopologyView` reads them in place. **Every other envelope crosses with two**:
`readToken`'s copy out of native memory (`Uint8List.fromList`) plus the `SendPort` copy of
the `BufferResult`. *(2026-10-01, Story 4.11: `RepoHandle.graphLayout` is a second one-copy
consumer: its `GraphLayoutResult` carries the topology envelope (one copy) and the layout's grid
buffer (one copy), each as a `TransferableTypedData`; the worker lays the topology out over the
native bytes before it frees them. See `docs/graph-layout.md` §13.)*

**Error codes:**

| Code                         | Condition                                                                 |
|------------------------------|---------------------------------------------------------------------------|
| `ffi.invalid_handle`         | Rust: `handle == 0`. Worker: unknown/closed `handleId` (Model A lookup; a `BufferResult`). |
| `ffi.null_pointer`           | `data` is null.                                                           |
| `ffi.invalid_argument`       | `data` does not verify as a `GraphTopologyRequest`, or its `kind` is not `GraphTopology`. |
| `jj.invalid_input`           | `revset`, `prioritize` or `short_prefixes` is absent (`<field> is required`). |
| `jj.revset_parse_error`      | An expression or an anchor is syntactically invalid / an unknown function (incl. a blank `prioritize`; an EMPTY `short_prefixes` is NOT an error). Reason in `context`. |
| `jj.revset_resolution_error` | `revset`, `prioritize` or an anchor names a symbol that cannot be resolved. NOT raised for `short_prefixes` itself (it warns and degrades) — but a set that fails to load refuses an id-prefix-shaped symbol of the other texts (2026-10-25). |
| `jj.stale_working_copy`      | The pre-verb snapshot found the working copy stale (Story 9.26); nothing is written. |
| `jj.config_error`            | The repo's effective jj config is unreadable, not valid TOML, has a malformed `config-id`, or a wrong-typed value; `context` is the CLI's text (the key, or a read error's path), a parse or wrong-typed value's file in the "Check the config file" hint. A single bad `[revset-aliases]` entry only warns. |
| `jj.jj_lib_error`            | A jj-lib load, evaluation, index or (with `with_timestamps`) commit-load failure, a failed snapshot backend, or an id the encoder refuses; detail in `context`. |
| `graph.dangling_edge`        | A Direct/Indirect edge names a target outside the node set — unreachable with jj-lib's stream contract; the target id in `context`. |

An error envelope never carries a partial payload.

**Dart worker integration:**

- `GraphTopologyCommand(handleId, revset, prioritize, shortPrefixes, anchors,
  withTimestamps)` — the worker looks up the raw handle (unknown id → `ffi.invalid_handle`
  envelope as a `BufferResult`), calls `zanshinGraphTopology(raw, …)`
  (`lib/src/ffi/graph_topology_view.dart`, which returns the `FfiBuffer` WITHOUT `readToken`'s copy) and
  replies with the one-copy `TransferResult` above.
- `ZanshinWorker.graphTopology(handleId, {revset, prioritize, shortPrefixes, anchors,
  withTimestamps})` → `GraphTopologyView`; the interior-NUL guards run on the calling side
  (`ArgumentError`) before `send`, and the precondition is recorded.
- `RepoHandle.graphTopology({required revset, prioritize = defaultGraphPrioritize,
  shortPrefixes = defaultShortPrefixes, required anchors, required withTimestamps})` —
  closed-handle guard (`StateError`), delegates. `anchors` and `withTimestamps` are
  required: nothing pre-fills the anchors on its own, and the timestamp cost is the layout
  mode's call.
- *(2026-10-01, Story 4.11)* `GraphLayoutCommand(handleId, revset, prioritize, shortPrefixes,
  anchors, mode, order, utcOffsetMin, budget)` (*amended 2026-11-10, Story 4.17:* neither `order`
  nor `budget` any more: `mode`, `utcOffsetMin` and the stack request) — the same topology call
  (timestamps iff `mode` is `free`; *amended 2026-10-27, Story 4.14:* timestamps for every request,
  since both vertical models are laid out and every node carries a day key), then the Dart layout engine over
  the native bytes before they are freed; replies with
  a `GraphLayoutResult`: the topology envelope (one copy) plus the layout grid (one copy), or a
  `LayoutContractException` instead of the grid (unknown id → `ffi.invalid_handle` envelope as a
  `BufferResult`). `ZanshinWorker.graphLayout` / `RepoHandle.graphLayout` return
  `({GraphTopologyView topology, GraphGridView grid})`; the precondition is recorded as for
  `graphTopology`. Contract: `docs/graph-layout.md` §13.
  *(2026-10-01, Story 4.13: `GraphLayoutCommand` gains four fields — `stacks`, `expandedKeys`,
  `collapsedKeys`, `keepOpenKeys` — required on the command and on `ZanshinWorker.graphLayout`,
  pre-filled `false` / empty on `RepoHandle.graphLayout`. They never cross FFI: the worker
  resolves the keys against the topology and, with `stacks`, groups linear runs (§4.8); the grid
  is then format version 2. With `stacks` false the keys are ignored and the grid is version 1,
  unchanged.)*
- **Decode contract (`GraphTopologyView.fromEnvelope`).** `!ok` →
  `ZanshinFfiException(code, context)` carrying the envelope's `precondition` and
  `warnings`; `ok` with a non-`GraphTopology` payload, a missing `operation_id` / `refs` /
  `working_copies`, a missing or wrong-length structurally required vector, or nodes with a
  zero stride → `ZanshinFfiException('ffi.unknown', …)` — never a `?? ''` / `?? []`
  coercion. Each vector is located by hand and checked in O(1) (presence, length, bounds);
  the values are read on access through typed-data views over the envelope bytes (a vector
  not aligned for its element size is copied — that one vector only). An unknown
  `edge_kind` byte throws `ffi.unknown` on access. Id → index lookups
  (`indexOfCommitId`, `indicesOfChangeId` — several indices for a divergent change) are
  built on first use. A view over native memory is valid only while its `FfiBuffer`
  lives; the views the worker returns own their bytes.
- The view types are not exported from `package:zanshin_core/zanshin_core.dart` yet
  (Story 10.12 exports them); tests import them via `src/`.

## `LogDefaults` payload and `zanshin_log_defaults` (Story 4.9)

The repo's EFFECTIVE `jj log` defaults cross FFI as a `LogDefaults` member of the
`Payload` union (`schemas/envelope.fbs`, appended after `GraphSlice` — *(2026-10-01,
Story 4.12: `GraphTopology` took that slot)* — union
member order is the wire discriminant, so it is append-only). The exported
symbol calls `zanshin_jj::Repo::log_defaults()` and serialises the result with
`zanshin_ffi::log_defaults::log_defaults_to_envelope` (infallible, always
`ok == true`). The Dart worker command `LogDefaultsCommand` carries only the
`handleId`; the worker isolate calls the adapter and replies with the raw bytes
as a `BufferResult`, and the decode happens main-isolate-side in
`ZanshinWorker.logDefaults` via `decodeLogDefaultsEnvelopeInternal`
(`packages/zanshin_core/lib/src/ffi/log_defaults.dart`).

### `zanshin_log_defaults`

```c
ZanshinBuf* zanshin_log_defaults(uint64_t handle);
```

Handle-only — no C-string argument, so there is no `ffi.null_pointer` /
`ffi.utf8_error` path (the same asymmetry as `zanshin_remotes`).

**What "effective" means.** `zanshin-jj` rebuilds, per call, the layered config
the jj CLI would have at the pinned **v0.46.0** for that workspace and reads the
four values out of it:

| Layer (ascending precedence) | Source |
|------------------------------|--------|
| `ConfigSource::Default`      | jj-lib's own defaults + Zanshin's builtin layer (`[revsets] log` / `log-graph-prioritize`, `ui.log-synthetic-elided-nodes`, `ui.conflict-marker-style` (Story 9.4 — the style `zanshin_file_show` materializes a conflicted file with), and the CLI's 7-entry `[revset-aliases]` table, verbatim from `cli/src/config/{revsets,misc}.toml` @ v0.47.0 — unchanged since v0.46.0) |
| `ConfigSource::System`       | `/etc/jj/config.toml`, `/etc/jj/conf.d/` — ONLY when `JJ_CONFIG` is unset (`cli/src/config.rs:338-349` @ v0.46.0). Non-existent entries are skipped silently. |
| `ConfigSource::EnvBase`      | `operation.hostname` / `operation.username` from `whoami` (the CLI's own crate; `$USER` as the username fallback), `NO_COLOR` (non-empty) → `ui.color = "never"`, `VISUAL` else `EDITOR` → `ui.editor` — values config files override |
| `ConfigSource::User`         | `JJ_CONFIG` (a `PATH`-style list of files and/or directories, which REPLACES discovery — including when it is the empty string, which disables user config entirely), else `$HOME/.jjconfig.toml`, `<config_dir>/jj/config.toml`, `<config_dir>/jj/conf.d/`. Non-existent entries are skipped silently. `<config_dir>` = `$XDG_CONFIG_HOME` when absolute, else `$HOME/.config`. |
| `ConfigSource::Repo`         | `.jj/repo/config-id` (20 ASCII hex chars) → `<config_dir>/jj/repos/<id>/config.toml`; absent id file → legacy `.jj/repo/config.toml` |
| `ConfigSource::Workspace`    | `.jj/workspace-config-id` → `<config_dir>/jj/workspaces/<id>/config.toml`; absent id file → legacy `.jj/workspace-config.toml` |
| `ConfigSource::EnvOverrides` | `JJ_USER` → `user.name`, `JJ_EMAIL` → `user.email`, `JJ_TIMESTAMP`, `JJ_RANDOMNESS_SEED`, `JJ_OP_TIMESTAMP`, `JJ_OP_HOSTNAME`, `JJ_OP_USERNAME`, `JJ_EDITOR`, `JJ_PAGER` — values that override every file (`cli/src/config.rs:882-912` @ v0.46.0) |

then flattens `--when` / `[[--scope]]` blocks through
`jj_lib::config::resolve`. **Read-only by construction:** the CLI reaches the
repo/workspace layer through `jj_lib::secure_config::SecureConfig`, whose
`maybe_load_config` writes (creates directories, writes `metadata.binpb`,
generates a `config-id`, copies configs on repo-copy detection, symlinks the
legacy file away); this symbol resolves the `config-id` → path indirection by hand
instead, so it creates, migrates or symlinks nothing. That write is the CLI's
start-up fix-up, which Zanshin runs where a command starts — at `zanshin_repo_open`
and at every snapshotting call (Story 9.37, see *`warnings`* above) — but NOT here:
`zanshin_log_defaults` runs no fix-up, so it reads the state as of the handle's last
open or snapshotting call (a repo copied or a secure directory deleted since is fixed
up only by the next such call). Not layered: the
`--config`/`--config-file` command-line layer (Zanshin has no command line).
`config_resolver::resolve` runs with the CLI command each call plays (Story 9.41,
`crates/zanshin-jj/src/cli_command.rs`), so `--when.commands` scopes match as in the
CLI — `zanshin_log_defaults` resolves for `log`; a call no CLI command corresponds to
(open, `select_tree` without a `verb`, the drop/change actions' own snapshot) resolves
with none, so such a scope never matches it. `select_tree` with a `verb` resolves for
that verb's command, and each drop/change-action row plans with its own verb's config
(a row whose config faults is that row's refusal). `hostname` is `whoami::hostname()`, so `--when.hostnames` scopes
match as in the CLI (Story 9.27).

**The same stack opens the workspace (Story 9.27).** `zanshin_repo_open` / `_init` /
`_clone` / `_convert` build the `UserSettings` jj-lib signs commits and operations
with — and its working-copy knobs (`fsmonitor.*`, `snapshot.*`) — from this stack
(creation paths: the user-level stack is checked first, as the CLI's start-up, then
resolved for the NEW workspace's paths, as the CLI's `settings_for_new_workspace` —
normally no repo or workspace file exists there yet, but `--when.repositories` /
`--when.workspaces` scopes already apply), and every
snapshotting call (see *`precondition`* above) re-derives them first when a stack file
or the environment changed. There is
no hardcoded identity and no `.gitconfig` fallback: an empty identity is jj-lib's
default and is reported per committing call as the `jj.identity_missing` warning
(Story 9.32).

**Re-read per call (ADR-0002 extended to config).** Nothing is cached: config
files change externally and the op-heads watcher does not cover them, so a file
edited between two calls on the same handle is visible in the second.

**Success payload:** `Envelope<LogDefaults>`.

```
LogDefaults {
  log:                  string   // revsets.log
  log_graph_prioritize: string   // revsets.log-graph-prioritize
  short_prefixes:       string   // revsets.short-prefixes (see below)
  synthetic_elided:     bool     // ui.log-synthetic-elided-nodes
}
```

- **`short_prefixes` fallback rule.** `revsets.short-prefixes` falls back to the
  EFFECTIVE `revsets.log` when the key is ABSENT from every layer — never when it
  is present but empty. An explicit `""` means "prefix disambiguation disabled"
  and is returned verbatim (`cli/src/cli_util.rs:987-1009`, the citation the
  implementing code carries at `crates/zanshin-jj/src/config.rs:407`).
- **These are offers, not policy (FR-JJ-17).** `zanshin_graph_topology`'s
  `revset` / `prioritize` / `short_prefixes` remain caller pass-throughs;
  nothing Rust-side substitutes a config value for a caller argument. The UI
  pre-fills from this read and the user edits. The Dart compile-time constants
  (`defaultLogRevset`, `defaultGraphPrioritize`, `defaultShortPrefixes`) stay as
  the BUILTIN pre-fills for a pre-handle UI; `RepoHandle.graphTopology`'s
  `prioritize` / `shortPrefixes` default to those builtin constants, not to this
  read (Dart defaults must be compile-time constants).
  `synthetic_elided` is the effective config value only: the topology call takes no
  such parameter (it emits no synthetic nodes), and the Dart `defaultSyntheticElided`
  constant was removed with the slice in Story 4.12.

**Error codes:**

| Code                  | Condition                                                                     |
|-----------------------|-------------------------------------------------------------------------------|
| `ffi.invalid_handle`  | Rust: `handle == 0`. Worker: unknown/closed `handleId`. `context` is absent.   |
| `jj.config_error`     | A config file is unreadable or not valid TOML, a `config-id` is not exactly 20 ASCII hex characters, or one of the four values has the wrong type; `context` is the CLI's text (the key, or a read error's path), a parse or wrong-typed value's file in the "Check the config file" hint. Never a silent fall-back to the builtin defaults. |

The two `[revset-aliases]` failure levels differ, exactly as in the CLI:

- **Table level → error.** A layer whose `revset-aliases` key is not a table
  fails the call with `jj.config_error` (`cli/src/config.rs:1175-1182` @ v0.46.0, `ConfigGetError::Type`).
- **Entry level → warn and continue.** A single entry with a non-string value or
  a declaration jj-lib's parser rejects is skipped with a `jj.config_alias_invalid`
  warning (Story 9.32), and the call succeeds with every other alias loaded
  (`cli/src/config.rs:1184-1207` @ v0.46.0).
  A malformed alias DEFINITION is not caught at load time at all — it surfaces
  as `jj.revset_parse_error` when the alias is used.

**Dart worker integration:**

- `LogDefaultsCommand(handleId)` — worker looks up the raw handle (unknown id →
  `ffi.invalid_handle` envelope built Dart-side), calls
  `zanshinLogDefaults(raw)` (`lib/src/ffi/log_defaults.dart`), and replies
  `BufferResult` with the `Envelope<LogDefaults>` bytes.
- `ZanshinWorker.logDefaults(handleId)` → `LogDefaults` via
  `decodeLogDefaultsEnvelopeInternal`.
- `RepoHandle.logDefaults()` — closed-handle guard (`StateError`), delegates.
- Decode contract: `!ok` → `ZanshinFfiException(code, context)` carrying the
  envelope's `precondition` (always `null` here: this symbol runs no pre-verb
  snapshot) and `warnings` (Story 9.35); `ok` with a
  non-`LogDefaults` union variant → `ZanshinFfiException('ffi.unknown')`. Absent
  strings coalesce to `''`, so an explicitly empty `short_prefixes` and an
  absent one are indistinguishable Dart-side — Rust always writes all three.

## `CommitContents` payload and `zanshin_commit_contents` (Story 4.10)

The object half of a `jj log` row — author, committer timestamp, the FULL
description, conflict, empty — crosses FFI as a `CommitContents` member of the
`Payload` union (appended after `ConfigGcResult`; union member order is the wire
discriminant). The symbol calls `zanshin_jj::Repo::commit_contents` and serialises
the result (`crates/zanshin-ffi/src/commit_contents.rs::commit_contents_to_envelope`). The
view half (change id, prefix lengths, refs, flags, `parent_count`) and the edges
come from `zanshin_jj::Repo::graph_topology`, on the wire since Story 4.12 as
`zanshin_graph_topology` (above); the view composes the two calls.

### `zanshin_commit_contents`

```c
ZanshinBuf* zanshin_commit_contents(uint64_t handle, const uint8_t* data, uintptr_t len);
```

**A pinned read, framed as the continuation of the topology call's `jj log`.** The
CLI's `jj log` loads each row's commit object while it renders; Zanshin moves that
load out of the topology call and into this one, answering at the operation the
topology call returned (`GraphTopology.operation_id`) with `load_operation` +
`load_at` — never `load_at_head`, which prunes ancestor op heads and reconciles
divergent ones. So this symbol:

- runs NO pre-verb snapshot, import, config load or secure-config fix-up — its
  envelope carries NO `precondition` and NO `warnings`, on the ok arm and on every
  error arm alike, and `RepoHandle.lastPrecondition` is left untouched;
- writes no operation and no op head (like any load, `load_at` may write the
  operation's index files when they are missing);
- returns commit-intrinsic values only, so a head that moved since the topology
  call changes nothing — the caller re-requests the topology on the watcher's
  `OpHeadsChanged` (ADR-0002 Addendum 2026-09-30).

**Request:** `CommitContentsRequest { kind: CommitContents, operation_id, commit_ids,
extra_operation_ids }`. All are FULL hex ids — prefixes are not resolved (the caller got
the full ids from the topology call); uppercase hex is accepted. `operation_id` is
required (row 4 of the refusal ladder, `operation_id is required`); an absent or empty
`commit_ids` is an empty request. `extra_operation_ids` (appended 2026-10-26) is the
topology's `GraphTopology.extra_operation_ids` — the operations its revset's
`at_operation()`s brought in; with any, the ids are checked and loaded against the pinned
index merged with theirs (jj-lib's `MutableRepo::merge_index` on a dropped transaction —
nothing is written), so an `at_operation()` row outside the pinned index loads; absent or
empty is the pinned index alone. Interior NULs are guarded Dart-side (*Interior NUL* above); one
that reaches Rust is simply not hex.

**Check order** (after the ladder's rows 1–5):

| Order | Check | Code | `context` |
|-------|-------|------|-----------|
| a | `operation_id` is empty or not hex | `jj.invalid_input` | `Operation ID "<x>" is not a valid hexadecimal prefix` (the CLI's text) |
| a | `operation_id` is hex but not the op store's full length | `jj.invalid_input` | `Operation ID "<x>" is not a full operation ID` |
| b | the operation is not in the operation store | `jj.operation_not_found` | `No operation ID matching "<id>"` (the CLI's text) |
| b | the operation or its repo cannot be loaded | `jj.jj_lib_error` | jj-lib's reason |
| b | each of `extra_operation_ids`, in order: rows a and b with the same codes and texts | as a / b | as a / b |
| c | EVERY commit id: empty, not hex, or not the store's full length | `jj.invalid_input` | `Commit ID "<x>" is not a valid hexadecimal prefix` / `… is not a full commit ID` |
| c | then EVERY commit id: not in the pinned operation's index (merged with the extras') | `jj.change_not_found` | the caller's hex |
| d | a load: the commit, or — for `empty` — its parent | `jj.jj_lib_error` | jj-lib's reason |

Every id is validated before the first load, so a malformed id is refused wherever
it sits, and the index check is the only thing that separates an unknown id
(`jj.change_not_found`) from an indexed but unloadable one (`jj.jj_lib_error`) —
`get_commit_async` answers `ObjectNotFound` for both.

**Success payload:** `Envelope<CommitContents>`, one entry per requested id in
REQUEST order (not `jj log` order):

```
CommitContent {
  commit_id:                   string  // full hex, lowercase — the entry describes itself
  author_name:                 string  // may be ""
  author_email:                string  // may be ""
  committer_timestamp_millis:  long    // committer timestamp, millis since the Unix epoch
  committer_tz_offset_minutes: int     // minutes east of UTC
  description:                 string  // the FULL description; "" when empty
  conflict:                    bool
  empty:                       bool    // meaningful only when empty_unknown is false
  empty_unknown:               bool    // appended 2026-10-26; Dart: empty == null
}
```

`empty_unknown` is true where jj-lib cannot tell the emptiness — a merge whose common
ancestors are outside the index it is read against, where `jj log` prints an inline
template error; `empty` is then false. Dart's `CommitContent.empty` is `bool?`, `null`
exactly there. `zanshin_commit_contents` answers only ids that are in the index it reads
(an `at_operation()` row requested without its `extra_operation_ids` is refused
`jj.change_not_found`, not answered unknown), so with jj 0.46 it reports a known emptiness
for every row; the bit mirrors the object half it shares with `walk_graph`'s rows, where
such a merge is unknown.

Every string is always written. The root commit's entry carries jj-lib's fabricated
values, as `jj log` shows them: empty author name and email, an empty description, and a
committer timestamp of `0` (the epoch) with offset `0` — unlike the topology, which gives
the root no timestamp at all. `empty` is the one field that may load more than the
commit: `Commit::is_empty` asks jj's changed-path index first and otherwise loads the
parents and, for a merge, merges their trees.

**Dart worker integration:**

- `CommitContentsCommand(handleId, operationId, commitIds, extraOperationIds)` — worker
  looks up the raw handle (unknown id → `ffi.invalid_handle` envelope built Dart-side),
  calls `zanshinCommitContents(raw, operationId:, commitIds:, extraOperationIds:)`
  (`lib/src/ffi/commit_content.dart`), and replies `BufferResult`.
- `ZanshinWorker.commitContents(handleId, operationId:, commitIds:, extraOperationIds:)` →
  `WarnedList<CommitContent>` (its `warnings` always empty) via
  `decodeCommitContentsEnvelopeInternal`; interior-NUL guards run on the calling side
  (`ArgumentError`) before `send`.
- `RepoHandle.commitContents(operationId:, commitIds:, extraOperationIds:)` —
  closed-handle guard (`StateError`), delegates; `extraOperationIds` defaults to none.
- Decode contract: `!ok` → `ZanshinFfiException(code, context)`; `ok` with a
  non-`CommitContents` union variant, an absent `contents` vector (Rust always writes it,
  an empty one included), or an entry missing a required string →
  `ZanshinFfiException('ffi.unknown', …)` — no `?? ''` / `?? const []` coercion.
- `defaultGraphAnchors` (`['trunk()', 'present(@)']`, `lib/src/ffi/graph_topology_view.dart`) is the
  editable pre-fill for the topology call's required `anchors`
  (`RepoHandle.graphTopology`, Story 4.12); nothing applies it on its own.

## Graph search — `zanshin_revset_counts`, `zanshin_find_changes` (Story 9.25)

```c
ZanshinBuf* zanshin_revset_counts(uint64_t handle, const uint8_t* data, uintptr_t len);
ZanshinBuf* zanshin_find_changes(uint64_t handle, const uint8_t* data, uintptr_t len);
```

The graph search's two reads — "N changes" per revset and go-to beyond the shown view — are
**pinned reads** like `zanshin_commit_contents`: both answer at the caller's FULL hex
`operation_id` (the shown topology's `GraphTopology.operation_id`) via `load_operation` +
`load_at`, run NO pre-verb snapshot, write no operation and no op head, carry NO `precondition`
and leave `RepoHandle.lastPrecondition` untouched. Unlike `zanshin_commit_contents` they load the
effective config: every expression parses as every Zanshin revset (the effective
`[revset-aliases]`, `user.email` for `mine()`, the workspace root as cwd for `files()`, `@` as the
handle's workspace), and symbols resolve with the id-prefix context, as the CLI's
`default_symbol_resolver`. The ok envelope carries the alias load's warnings and the parse
diagnostics (`jj.revset_diagnostic`, in expression order); `zanshin_find_changes` also warns
`jj.short_prefixes_failed` when its prefix index fails to load and the lengths fall back to the
full index, as `zanshin_graph_topology` does. *(2026-10-25, Story 9.25 closing run: a call-level
error envelope carries the warnings collected before the fault, in order — Dart's
`ZanshinFfiException.warnings` — e.g. a bad alias entry's `jj.config_alias_invalid` before a
`revsets.short-prefixes` that does not parse, or `short_prefixes`' diagnostics before a bad
`expression`. The id-prefix context is no longer search-only: every Zanshin read and verb that
resolves a user or config revset uses the effective one, the topology its `short_prefixes` —
except the immutable set, the `trunk()` check and `op diff`'s `--show-changes-in`, which resolve
without one, as the CLI.)*

**`zanshin_revset_counts`** — `RevsetCountsRequest { kind: RevsetCounts, operation_id,
expressions, cap }`. The id-prefix context is the effective `revsets.short-prefixes` (a value that
is not a string or does not parse: `jj.config_error` for the whole call). Counting iterates the
evaluated stream (never `count_estimate`): `cap > 0` reads at most `cap + 1` commits per
expression (`n = min(len, cap)`, `capped = len > cap`); `cap == 0` parses and resolves only
(`n = 0`). The answer is `RevsetCounts { counts: [RevsetCount { n, capped, error }] }`, one entry
per expression in request order; an expression that does not parse, resolve or evaluate gets its own
`error` (`jj.revset_parse_error` / `jj.revset_resolution_error` with `context`, `hints` and
`revset`, § `FfiError.revset`) and fails nothing else. One that resolves but fails on evaluation
(`exactly(none(), 1)`) is a `jj.revset_resolution_error` of kind `Other`; `cap == 0` does not
evaluate, so it does not find that fault. Only call-level faults fail the envelope: the request, the
operation (`jj.invalid_input`, `jj.operation_not_found`), the config (`jj.config_error`) or the
commit backend (`jj.jj_lib_error`).

**`zanshin_find_changes`** — `FindChangesRequest { kind: FindChanges, operation_id, expression,
limit, short_prefixes, since }`, all strings but `since` required. `short_prefixes` is a pass-through: its index
disambiguates the expression's symbols AND gives the prefix lengths; empty disables
disambiguation (the full index), as in `zanshin_graph_topology`. It reads at most `limit + 1`
commits in the revset's iteration order (`jj log --no-graph`'s) and answers `FoundChanges {
entries: [FoundChange { commit_id, change_id, commit_prefix_len, change_prefix_len, change_offset,
since_commit_id }], truncated }`. An ambiguous prefix refuses `jj.revset_resolution_error`
(``Change ID prefix `k` is ambiguous``); an unmatched one finds nothing. A bad `short_prefixes` or
`expression` refuses `jj.revset_parse_error`.

`since` is the FULL hex id of an earlier operation; ABSENT is the read above, where
`since_commit_id` equals `commit_id`. With it, `expression` is evaluated at `since`, and each commit
found is answered as `operation_id` has it: itself while it is visible there, else the visible commit
of the same change it was rewritten into (the rewrites of every operation in between count), else
itself, now hidden. `since_commit_id` names the commit found at `since`. A verb's caller reads with
it what became of the commits it named. `since` refuses as `operation_id` does (`jj.invalid_input`,
`jj.operation_not_found`).

**Dart worker integration:** `RevsetCountsCommand` / `FindChangesCommand` →
`zanshinRevsetCounts` / `zanshinFindChanges` (`lib/src/ffi/revset_search.dart`) →
`RepoHandle.revsetCounts(operationId, expressions, cap:)` (a `WarnedList<RevsetCount>`, each
`RevsetCount { n, capped, error }` with `error` a `ZanshinFfiException?`) and
`RepoHandle.findChanges(operationId, expression, limit:, shortPrefixes:, since:)` (`FoundChanges {
entries, truncated, warnings }`). Interior-NUL guards run on the calling side (`ArgumentError`).

## Prefix length and offset of a change id

A payload whose change id the app shows also carries what `jj log` prints it with
(`format_short_change_id_with_change_offset`, `cli/src/config/templates.toml` @ v0.48.0): the length
of its shortest unique prefix (`uint`, 0 = unknown or no id) and its offset, the `/n` of a divergent
or hidden commit (`int`, -1 = none; 0 is the change's newest commit, and flatc's Dart has no optional
scalars). In Dart an offset is `int?`.

| Table | Prefix length | Offset |
|-------|---------------|--------|
| `Change` | `change_prefix_len` | `change_offset` |
| `Change`, per parent in the order of `parents` | `parent_prefix_lens` | `parent_offsets` |
| `Bookmark`, `Tag` | `target_prefix_len` | `target_change_offset` |
| `FoundChange`, `UnsignedCommit` | `change_prefix_len` | `change_offset` |
| `PushRef` | `before_change_prefix_len`, `after_change_prefix_len` | `before_change_offset`, `after_change_offset` |

`GraphTopology.change_offset` differs: it is jj-lib's raw offset and is also set for an ordinary
commit, so its reader applies the divergent-or-hidden rule with the node's flags.

## `Bookmarks` payload and `zanshin_bookmarks` (Stories 9.29 and 9.19)

`zanshin_bookmarks` takes a `BookmarkListRequest` (Story 9.19 — handle-only before) and returns the
rows `jj bookmark list` prints for those arguments at the pinned v0.46.0 (`cli/src/commands/bookmark/
list.rs`, `cli/src/commit_ref_list.rs::{collect_items, sort}`), in the CLI's order. An all-default
request is the CLI without arguments: present local rows plus the tracked remote rows that differ from
them. `all_remotes = true` is `--all-remotes`' row set:

- a `Local` row when the local target is present OR the name has at least one tracked remote ref —
  with an absent local target it is the CLI's `(deleted)` row and `target` is ABSENT;
- a `Remote` row for every tracked remote ref, synced or not, present or not — a tracked ref with an
  absent target is the CLI's `@origin (not created yet)` row, `target` ABSENT;
- a `Remote` row for every untracked remote ref (`tracked == false`).

The other arguments are the CLI's: `names` (string patterns, a bare one a glob) OR-ed with
`revisions` (revsets on LOCAL targets), `remotes` (remote-name patterns: that remote's tracked and
untracked rows, synced ones included), `tracked` (tracked rows only; without `remotes` the remote
`git` is left out on a Git-backed repo), `conflicted` (conflicted local targets only). `all_remotes`
with `remotes`, `tracked` or `conflicted` is clap's conflict, refused with `jj.invalid_input` before
the pre-verb snapshot. Order: per name, the `Local` row followed by its tracked `Remote` rows, then
the name's untracked `Remote` rows; then the items (a `Local` row with its tracked rows, or one
untracked row) are re-sorted by `sort` — empty applies `ui.bookmark-list-sort-keys` (default
`["name"]`; malformed → `jj.config_error`), `BookmarkSortKey.Unspecified` is `ffi.invalid_argument`.
An exact name with neither a local nor a remote bookmark warns `jj.bookmark_names_unmatched`. Each
`Bookmark` table carries:

| Field | Rows | Meaning |
|-------|------|---------|
| `target` | all | Change id (reverse-hex) of the target's first present add; ABSENT (null-for-absence) when the target is absent. |
| `target_commit_id` | all | Full commit hex of the same first present add; ABSENT exactly when `target` is. For a divergent change it names the one commit the ref points at, where `target` names them all. |
| `target_prefix_len` / `target_change_offset` | all | Prefix length and offset of `target` (§ Prefix length and offset of a change id); 0 and -1 without one. |
| `conflicted` | all | The target is an unresolved conflict (`!RefTarget::is_resolved`). |
| `synced` | all | `Local`: every TRACKED remote ref points where the local does (true with none). `Remote`: tracked AND pointing where the local does; untracked → false. |
| `remote_name` | `Remote` | The remote, never fabricated (absent on a `Remote` row is corruption → `ffi.unknown` in Dart). |
| `tracked` | `Remote` | `RemoteRef::is_tracked`; false on `Local` rows. |
| `ahead` / `behind` | `Remote` | `RefDistance { lower, upper, has_upper }`, present only on a tracked row whose own target AND the local target are present (the template's `ref.present()` + `tracking_present()`). Direction is the REMOTE row's: `ahead` = commits the remote has that the local lacks (`walk_revs(remote, local)`), `behind` = the reverse. A synced row is `(0, 0)` without evaluating a revset; otherwise `Revset::count_estimate`, carried as-is — `has_upper == false` is the CLI's "at least `lower` commits" (presence pair: flatc 25.12.19 rejects optional scalars for Dart). |

The read is local (last-fetched remote targets, no network) and runs in the same `load_at_head` scope
as the listing; a failing distance revset is `jj.jj_lib_error`. Dart: `Bookmark.target` and
`Bookmark.targetCommitId` are `String?`, `conflicted`/`synced` sit on `Bookmark`, `tracked`/`ahead`/`behind` on `RemoteBookmark`,
and `RefDistance.upper` is null when `has_upper` is false
(`packages/zanshin_core/lib/src/ffi/bookmark.dart`).

## Bookmark set, forget, track and untrack (Story 9.11)

The four wrappers port `jj bookmark set` / `forget` / `track` / `untrack` at v0.46.0 and return the
shipped `MutationResult` (no new payload); a call that changes nothing writes no operation and
`new_op_id` is the pre-call head. Their arguments use the CLI's two name currencies:

- `BookmarkSetRequest.names` are DECODED names, as `zanshin_bookmark_create`'s; `revision` absent is
  `-r`'s default `@`; a backwards or sideways move moves and warns. A new name is auto-tracked as
  `create` does it; an absent one that still tracks a remote is resurrected.
- `BookmarkForgetRequest.names` are string PATTERNS (a bare one a glob), as `zanshin_bookmark_delete`'s,
  matched against names with a local OR a remote row; `include_remotes` is `--include-remotes`.
- `BookmarkTrackRequest.names` are the CLI's `BOOKMARK[@REMOTE]` texts: a `name@remote` symbol
  (revset-quoted where needed, e.g. `"a b"@origin`) names one remote bookmark exactly, anything else
  is a pattern; `remotes` are remote-name patterns (`--remote`, absent = every remote but `git` on a
  Git-backed repo). One table serves both wrappers; `kind` tells them apart and a buffer of the other
  kind is `ffi.invalid_argument`.

Only clap's checks (empty `names`, `set`'s empty name) refuse before the pre-verb snapshot; a pattern
that does not parse, patterns mixed with symbols, and `remotes` with symbols refuse after it, all
`jj.invalid_input`. Their warnings: `jj.bookmark_moved_backwards`, `jj.bookmark_target_empty` and
`jj.bookmark_auto_track_existing` (set), `jj.bookmark_names_unmatched` (forget, track and untrack patterns),
`jj.remote_bookmarks_unmatched` (symbols), `jj.bookmark_remotes_unmatched` (`remotes`),
`jj.bookmark_already_tracked` (track), `jj.bookmark_git_tracking_untrack` and
`jj.bookmark_not_tracked` (untrack).

## `Tags` payload and `zanshin_tags`; tag set, delete, track and untrack (Story 9.59)

`zanshin_tags(handle)` returns the rows `jj tag list --all-remotes` prints at v0.47.0
(`cli/src/commands/tag/list.rs`, the shared `commit_ref_list.rs::{collect_items, sort}`), minus every
row of the Git-tracking remote `git` on a Git-backed repo. The list takes no arguments: no name or
revision filter, no `-T`, no `--sort`. Its rows are the `--all-remotes` set of the `Bookmarks`
payload above — a `Local` row when the local target is present or the name has a tracked remote ref
(`target` ABSENT for the CLI's deleted row), a `Remote` row for every tracked and every untracked
remote ref — in the same order, sorted by `ui.tag-list-sort-keys` (default `["name"]`; malformed →
`jj.config_error`). The `git` rows are dropped after collecting, so a local row's `synced` still sees
the `git` ref. Each `Tag` table carries `name`, `target`, `target_commit_id`,
`target_prefix_len`, `target_change_offset`, `kind`, `conflicted` and `synced` as a `Bookmark` row does, and on a `Remote` row `remote_name` and `tracked`; there are no ahead/behind
distances. Dart: `Tag.target` and `Tag.targetCommitId` are `String?`, `tracked` sits on `RemoteTag`
(`packages/zanshin_core/lib/src/ffi/tag.dart`).

The four verbs port `jj tag set` / `delete` / `track` / `untrack` at v0.47.0 and return the shipped
`MutationResult`; a call that changes nothing writes no operation and `new_op_id` is the pre-call head.

- `TagSetRequest.names` are DECODED names; `revision` absent is `-r`'s default `@`; `allow_move` is
  `--allow-move` — without it a name that is a local tag already refuses `jj.invalid_input` ("Refusing
  to move tag: {name}", hint "Use --allow-move to update existing tags."), fail-fast, nothing written.
  Tags are never auto-tracked.
- `TagDeleteRequest.names` are string PATTERNS (a bare one a glob); a tracked `name@remote` stays, so
  the next push sends the deletion.
- `TagTrackRequest.names` are the CLI's `TAG[@REMOTE]` texts and `remotes` remote-name patterns, as
  `BookmarkTrackRequest`'s; one table serves both wrappers and `kind` (`TagTrack` / `TagUntrack`) tells
  them apart.

Only clap's checks (empty `names`, `set`'s empty name) refuse before the pre-verb snapshot. Warnings:
`jj.tag_target_empty` (set), `jj.tag_names_unmatched` (delete, track and untrack patterns),
`jj.remote_tags_unmatched` (symbols), `jj.tag_remotes_unmatched` (`remotes`), `jj.tag_already_tracked`
(track), `jj.tag_git_tracking_untrack` and `jj.tag_not_tracked` (untrack). Untracking `name@git` warns
and writes nothing — that is the CLI's refusal.

## `zanshin_tag_unsigned` (Story 11.30)

A read for the UI's notice before a tag is set: `TagUnsignedRequest { kind, name, revision }` (`name`
DECODED, `revision` absent = `tag set`'s `-r` default `@`) returns `UnsignedCommits { commits:
[UnsignedCommit] }`: the commits that become immutable when `name` points at `revision`, on no remote
bookmark (jj's `git` pseudo-remote counts as none, as in jj's revsets), that
`revsets.git-sign-on-push` names, so a later push would skip signing them. jj-lib decides: its
immutable set on an uncommitted transaction with the tag set, minus the immutable set at head.
`UnsignedCommit` is `commit_id` (full hex), `change_id` (reverse hex), `change_prefix_len`
(shortest unique prefix) and `change_offset`.

The name check and the effective `revsets.git-sign-on-push` come BEFORE the snapshot: an empty or
absent `name` is `jj.invalid_input`, a revset that is not a string is `jj.config_error`, one that does
not parse `jj.revset_parse_error`, and with the default `none()` the call returns EMPTY without
snapshotting or resolving `revision` (so an unknown `revision` is no error then). With any other
revset it runs the pre-verb snapshot and writes nothing else. A deprecated `git.sign-on-push` arrives
migrated, as the CLI migrates it (`true` → `~signed() & mine()`, `false` → `none()`).

## File chmod; workspace forget, rename and remove (Story 9.13)

The four wrappers port `jj file chmod` and `jj workspace forget` / `rename` / `remove` at v0.46.0
(`remove` is new in jj 0.46). Only clap's checks refuse before the pre-verb snapshot: `chmod`'s
empty `paths`, `rename`'s empty `new_name`, `remove`'s empty `names` (all `jj.invalid_input`).

- `FileChmodRequest`: `executable` is `x` (true) / `n` (false), `revision` absent is `-r`'s default
  `@`, `paths` as `FileTrackRequest`'s. Returns `MutationResult`; a non-file entry refuses with the
  CLI's text; an unmatched path warns `jj.paths_unmatched`.
- `WorkspaceNamesRequest` serves `forget` (`kind` `WorkspaceForget`; empty `names` = the current
  workspace) and `remove` (`kind` `WorkspaceRemove`); a buffer of the other kind is
  `ffi.invalid_argument`. Both return `WorkspaceRemoveResult` — the CLI's status lines as facts:
  `git_worktrees_removed` ("Removed Git worktree for …") and `directories_removed` ("Removed
  workspace directory …", remove only), canonical paths in name order. An unknown name warns
  `jj.workspace_names_unmatched`; with none left nothing is written (`new_op_id` is the pre-call
  head). A failed worktree unlink warns `jj.git_worktree_unlink_failed`, a directory that cannot be
  deleted `jj.workspace_directory_remove_failed`; neither fails the call. `forget` keeps the
  recorded paths in the workspace store (jj #9991); `remove` forgets them and snapshots each target
  workspace first (its own operation when its files changed).
- `WorkspaceRenameRequest`: `new_name`; returns `MutationResult` (`Renamed workspace '<old>' to
  '<new>'`, no finish: no export, no identity warning). The handle then runs as the renamed
  workspace.

---

## zanshin_file_edit, zanshin_file_delete (Story 9.44)

The two wrappers port `jj file edit` and `jj file delete` at v0.46.0 (both new in jj 0.46). Each
rewrites one revision's tree without checking it out; both return `MutationResult`, and a tree
that comes out unchanged writes no operation (`new_op_id` is the pre-call head) — after the
rewritability check, so an immutable revision refuses `jj.immutable` even then. Descendants are
rebased, or reparented with their content kept when `restore_descendants` is set.

- `FileEditRequest`: `revision` absent is `-r`'s default `@`; `path` one path, parsed as the CLI
  parses it from the workspace root (`""` the root); `content` the new bytes — the GUI's buffer in place of the CLI's
  editor (ADR-0003). An ABSENT `path` or `content` is `jj.invalid_input` before the pre-verb
  snapshot; an EMPTY `content` is an empty file. The verb runs the CLI's mechanism: a temporary
  sparse working copy holding only `path`, checked out from the revision (a conflict materialized
  in `ui.conflict-marker-style`, the text `zanshin_file_show` returns), `content` written,
  snapshotted. So an absent path is created non-executable, a file keeps its executable bit, and
  conflict markers parse back: an edited side stays conflicted, a marker-free buffer resolves the
  file. A directory, a symlink or submodule, and a conflict with a non-file side refuse with the
  CLI's text. The operation is `edit file <path> in commit <hex>`.
  **Deliberate divergence:** a path below an existing non-directory refuses with Zanshin's own
  text, "Failed to edit file: '<ancestor>' is not a directory" — there the CLI's editor either
  cannot save (no change) or, creating the directory, makes jj-lib replace that file with a
  directory. Missing parent directories are created, as a directory-creating editor would; an
  existing entry is never replaced.
- `FileDeleteRequest`: `revision` and `restore_descendants` as above, `paths` as
  `FileTrackRequest`'s (EMPTY or ABSENT is `jj.invalid_input` before the snapshot, clap's
  `required`). Every matching entry is removed, conflicts included; an unmatched path warns
  `jj.paths_unmatched`. The operation is `delete paths in commit <hex>`.

---

## `zanshin_ignore_options`, `zanshin_ignore_matches`, `zanshin_ignore` (Story 14.108)

The three calls behind the "Ignore…" dialog. The two reads take no snapshot and write nothing.

- `zanshin_ignore_options` takes a path and whether it is a folder. `IgnoreOptions.targets` are the
  ignore files a rule can go to, as `IgnorePlace`: the project's `.gitignore`, the `.gitignore` of the
  folder that holds the path, `info/exclude`, and the global excludes file. The last two are the
  files jj's snapshot reads, whether they exist or not; a place the project does not have is left out.
  A `.gitignore` that is a symbolic link is left out too, because jj does not read it, so `targets`
  can be empty. `info/exclude` and the global file are written through a link.
  `IgnoreOptions.rules` holds the line for each `IgnoreChoice` that fits a place, with the pattern
  characters of the name escaped. A missing pair means the choice cannot be written there.
  `DoubleExtension` is the file's last two extensions (`*.g.dart`); it exists only when the first of
  the two starts with a letter.
- `zanshin_ignore_matches` answers the files tracked in `@` that one rule alone matches, read by
  jj's `GitIgnoreFile`. `IgnoreMatch.committed` says that a parent of `@` has the file.
- `zanshin_ignore` appends the rule to the ignore file, then runs `zanshin_file_untrack`'s verb on
  `untrack`. A line the file already has is not written twice. The untrack is the last operation, so
  `jj undo` takes back only that and the rule stays. With an empty `untrack` the call only writes the
  rule and takes the snapshot; `MutationResult.committed` is then false. On an error the ignore file
  is byte for byte as before and what the call created is gone. If the rule may still stand there
  (another program changed the file in the meantime, or it could not be restored), the last of the
  error's `hints` says so. After a refused untrack `@` can hold the rule until the next snapshot. A
  `.gitignore` outside the workspace's sparse patterns is `jj.invalid_input`. A `.gitignore` that
  is a symbolic link is `jj.invalid_input` too, with or without paths in `untrack`, before the
  snapshot: another ignore file may keep the paths untracked, and the rule would land where jj
  never reads it.

---

## zanshin_git_colocation_status, _enable, _disable (Story 9.45)

The three wrappers port `jj git colocation status | enable | disable` at v0.46.0, for the default
workspace and, since jj 0.46, for child workspaces. All three take only the handle and run the
pre-verb snapshot first.

- `zanshin_git_colocation_status` answers `GitColocationStatus`: the CLI's two stdout lines as
  `colocated`, `workspace_name` and `git_head` (the view's Git HEAD of this workspace in the
  `OpRefTarget` shape; absent in a non-colocated workspace), plus `git_repo_path` (in a child
  workspace the MAIN repository's Git dir, not the child's `.git` gitlink),
  `external_git_repo` (not colocated, not a child workspace, no `.jj/repo/store/git` — `jj git
  init --git-repo=…`) and `hints`, the CLI's one hint line without `Hint: `. It writes no
  operation.
- `zanshin_git_colocation_enable` answers `GitColocationResult`. Already colocated:
  `converted = false`, no operation. Default workspace: `.jj/repo/store/git` moves to
  `<root>/.git`, `store/git_target` becomes `../../../.git`, `core.bare = false`; a `<root>/.git`
  that exists refuses `jj.invalid_input` ("A .git directory already exists in the workspace root.
  Cannot colocate."), an external Git repository too ("Cannot colocate a workspace backed by an
  external Git repository at <path>"). Child workspace: a Git worktree is created
  (`jj.git_worktree_failed` when that fails, e.g. an existing `.git`). Then the handle's workspace
  is reloaded from disk, `.jj/.gitignore` is written (`jj.invalid_input` "Failed to write
  .jj/.gitignore file: …" when it cannot be), and Git HEAD is reset to `@`'s parent as
  `set git head to working copy parent` — the colocated finish exports the refs; no operation when
  nothing changed (an empty repo).
- `zanshin_git_colocation_disable` answers `GitColocationResult`. Not colocated:
  `converted = false`, no operation. Default workspace: `<root>/.git` moves to
  `.jj/repo/store/git`, `core.bare = true`, `store/git_target` becomes `git`. Child workspace: its
  Git worktree is unlinked (`git_worktree_removed`; a failure only warns
  `jj.git_worktree_unlink_failed`). Then `.jj/.gitignore` is removed, the handle's workspace is
  reloaded, and the view's Git HEAD is cleared as `remove git head reference` (no operation when
  it was absent).

A failure after the move leaves the disk as the CLI leaves it — no rollback — and the handle is
still reloaded onto the moved repository. The CLI's status
lines are typed facts, never text.

---

## Edited editor text and `GitPushRemotes` (Story 9.54)

**Edited editor text.** `SquashRequest.edited_description` and `SplitRequest`'s
`edited_selected_description` / `edited_remaining_description` (appended at the end of both
tables) carry the user's edit of the text `zanshin_squash_plan` returns, or of split's two editor
texts. Each is the CLI's `--editor` whose editor saves exactly that text: the description step
runs as with the editor (`templates.commit_trailers` added, `templates.draft_commit_description`
rendered — their refusals and warnings included), then the edited text is written through
`cleanup_description_lines` (`JJ:` lines and blank edges dropped), with NO trailers added — `-m`
would add them again. Refusals, `jj.invalid_input`: `message` together with an edited text
("--message cannot be used with an edited description"; `zanshin_squash_plan` too, which otherwise
ignores the field) and, for split, one edited text without the other ("an edited split needs both
descriptions: the selected and the remaining"). A squash that moves nothing writes no description
(the CLI opens no editor). Dart: `RepoHandle.squash(editedDescription:)` and
`RepoHandle.split(editedSelectedDescription:, editedRemainingDescription:)`, interior-NUL guarded
on the calling side.

**`GitPushRemotes`.** `zanshin_git_push_remotes(handle)` answers `GitPushRemotes { names }`: the
remotes `jj git push` without `--remote` would push to, in remote-name order — `git.push` (a
name, a list or a pattern), else the single remote, else `origin`, each only when it exists
(`push.rs:294-323`, `get_default_push_remotes` `:1107-1130` @ v0.46.0, shared with
`zanshin_git_push`). Empty when none matches (the push itself refuses then); a non-Git backend
refuses `jj.not_a_git_repo`, as the push does (leftover run C after the story loop 9.25–9.46;
it used to answer an empty list). An exact name no remote carries — a `git.push` name, or the implicit `origin` — warns
`jj.push_remotes_unmatched`, as the push does. Dart:
`RepoHandle.gitPushRemotes()` → `WarnedList<String>`; an absent `names` vector is
`ffi.unknown`. The app's project dot counts a tracked remote row with no target as "ahead" only
for these remotes (`trackingStatusOf`'s `pushRemotes`); the distances count for every tracked
remote.

---

## `Remotes` payload and `zanshin_remotes` (Stories 3.4b, 9.46)

`zanshin_remotes(handle)` answers `Remotes { remotes: [Remote] }`, sorted by name, each
`Remote { name, url, push_url }` with both URLs verbatim (credentials kept, SSH not rewritten) —
`jj git remote list` (`cli/src/commands/git/remote/list.rs:31-69` @ v0.46.0). `push_url` is
present only when the push URL DIFFERS from `url`, the CLI's `(push: …)` suffix. `url` is ABSENT
for a remote with only a push URL, the CLI's `<name> <no URL> (push: <url>)` row; `push_url` is
then present. A `[remote "<name>"]` section with no URL at all is skipped, as in the CLI. A remote
gix cannot load (an invalid `fetch` refspec, for one) refuses the call `jj.jj_lib_error` with
jj-lib's chain in `context` (`Unexpected Git error when managing remotes: …`), as the CLI's
`try_find_active_remote(..)?` does; the CLI has printed the remotes sorted before the broken one
by then, and an error envelope carries no payload, so nothing is listed. A non-Git backend refuses
`jj.not_a_git_repo` (no `context`), as the CLI's `get_git_repo(..)?` does. Dart: `RepoHandle.remotes()`
→ `WarnedList<Remote>`, `Remote.url` and `Remote.pushUrl` both `String?`.

---

## `RemoteChanges` payload and `zanshin_git_remote_changes` (Story 9.24)

`zanshin_git_remote_changes(workspace_root, remote_name, cancel_token)` answers
`RemoteChanges { changes: [RemoteRefChange] }` without fetching. It takes no handle: it opens a
repository of its own at `workspace_root` (`jj.path_not_found` / `jj.repo_not_found` when that
fails, git never runs) and drops it when it returns, so it touches no open session and the worker
lets reads and mutations of that workspace's handle run while it polls. It runs `git ls-remote --heads
--tags -- <remote>` the way jj-lib runs every git (`git.executable-path`, `-c
core.fsmonitor=false -c submodule.recurse=false --git-dir <store>`, `LC_MESSAGES=C`, the adopted
environment plus the cancel token; `git_subprocess.rs:102-160` @ v0.46.0) and diffs the
advertisement against the head view's `<name>@<remote>` targets. `remote_name` must name a
configured remote exactly (else `jj.remote_not_found`, git never runs). Each `RemoteRefChange` is
`{ kind: RemoteRefKind (Bookmark | Tag), name, change: RemoteRefChangeKind (Moved | New | Deleted),
old_commit_ids: [string], new_commit_id: string }`: `New` has no old ids, `Deleted` an ABSENT
`new_commit_id`, `Moved` the view target's added ids (several for a conflicted target) and the
advertised commit. Branches are `refs/heads/*` except `HEAD`; tags are `refs/tags/*`, an annotated
tag at the commit its `^{}` line peels to. Order: bookmarks before tags, each by name; an empty
list means a fetch would bring nothing new. No pre-verb snapshot, no transaction, no operation of
its own (loading the head may reconcile divergent operation heads, as every jj command does); the
envelope carries the start-up fix-up's warnings (the open's first) and NO `precondition`. git's failure is
`jj.network_error` with jj-lib's own text (`External git program failed:` + stderr, or the spawn
error); output that is not a ref advertisement is `jj.jj_lib_error`. Only the refs a bare
`zanshin_git_fetch` of the remote would fetch take part (Story 9.30): the remote's
`remotes.<name>.fetch-bookmarks`, else its Git fetch refspecs (the ones jj ignores dropped
silently), and `remotes.<name>.fetch-tags`, else every tag — both the advertised names and the
view's are filtered, so a malformed setting is `jj.config_error` and an unreadable Git remote
configuration `jj.invalid_input`. A tag of a non-commit object reads "new" on every poll. Dart: `RepoHandle.remoteChanges(remoteName)`
→ `NetworkOperation<WarnedList<RemoteRefChange>>`, on the worker's helper isolate like a fetch
(progress operation `remote_changes`, no events). The worker reads the handle's workspace root
first (`zanshin_workspace_root`; its refusal is the poll's answer) and holds only the handle's
fetch, fix, next poll and close while the poll runs. Its reads, its mutations and its pushes (a dry
run too) go on beside the poll, which takes no lock a push needs. The poll itself waits for a running
fetch, push or fix. A call that arrives after one that waits queues behind it, so arrival order holds.

## `GitFetchResult` payload and `zanshin_git_fetch` (Story 9.30)

`zanshin_git_fetch` is the CLI's `jj git fetch` at v0.46.0 (`cmd_git_fetch`) with its parameters
passed through as `GitFetchRequest`, whose two enums make the CLI's clap conflicts
unrepresentable:

| Field | Meaning |
|-------|---------|
| `remotes_mode` | `Default` (no `--remote`: `git.fetch` — a list or a string of name patterns —, else the only remote, else `origin`), `Named` (`--remote`: the union of the `remotes` patterns; a bare word is a glob), `All` (`--all-remotes`). |
| `refs_mode` | `Default` (per remote: `remotes.<name>.fetch-bookmarks`, else the Git config's fetch refspecs; `remotes.<name>.fetch-tags`, else every tag), `Patterns` (`-b` / `-t`: the `branches` / `tags` unions; an absent or empty list fetches none of that kind), `Tracked` (`--tracked`: the bookmarks and tags tracked from each remote, by exact name). |
| `cancel_token` | See § Cancel. |

An exact remote name no remote carries warns `jj.fetch_remotes_unmatched` ("No matching remotes
for names: a, b"); no match at all refuses `jj.invalid_input` "No git remotes to fetch from"
BEFORE any transaction — also for a `Named` miss, which was `jj.remote_not_found` before Story 9.30
(CLI parity). Then ONE transaction: each remote is fetched (its ignored Git refspecs warn
`jj.fetch_refspec_ignored`), the refs are imported once (`jj.git_import_failed`), with `Patterns`
the branch names no matched remote has warn `jj.fetch_branches_unmatched`, and the operation is
`fetch from git remote(s) <names as symbols joined by ",">` — only when something changed; a fetch
that changed nothing writes no operation (Story 9.40, see § `MutationResult`). The answer is
`GitFetchResult`:

| Field | Meaning |
|-------|---------|
| `mutation` | The shared `MutationResult`; `abandoned_change_ids` are the commits the import abandoned (`git.abandon-unreachable-commits`). |
| `remotes` | The remotes fetched from, in remote-name order. |
| `hints` | The CLI's hints, verbatim: "Fetching from the only existing remote: R" (when that remote is not `origin`). |
| `failed_ref_names` | The Git refs the import could not read, lossy UTF-8 — what `jj.git_import_failed` lists. |
| `changed_bookmarks` / `changed_tags` | The remote bookmarks / tags the import changed (`GitRefUpdate`: name, remote, `New` / `Updated` / `Deleted`, tracked afterwards), in jj-lib's symbol order — as `GitImportResult` reports them and the CLI's `print_imported_changes` prints them. |
| `num_rewritten` | How many commits the import rewrote ("Updated {n} rewritten commits."), saturating at `u32::MAX`. |

`git.fetch` is read only in `Default` mode and BEFORE the remotes are listed, as the CLI reads it:
a malformed one refuses `jj.config_error` even on a non-Git backend, and never refuses `Named` /
`All`. An unparsable `Named` pattern is likewise refused (`jj.invalid_input`) before the backend
check. A remote name jj cannot use (a Git remote named `git`) refuses `jj.invalid_input` with
jj-lib's text as `context` and the CLI's ``Run `jj git remote rename` to give a different name.``
in `FfiError.hints` (Story 9.56); a ref expression that cannot become refspecs (a positive
intersection) refuses `jj.invalid_input` with the CLI's ``Specify patterns in `(positive | ...) &
~(negative | ...)` form.`` hint — the remote-change poll refuses it alike; a ref update Git rejects
is `jj.invalid_input` "Failed to update refs: …".
Neither writes an operation, though on a multi-remote fetch the earlier remotes' Git
remote-tracking refs are already updated in the backing Git repo.

`zanshin_git_fetch_remotes(handle)` answers `GitFetchRemotes { names }` with the `Default`
resolution alone — the Fetch button's enable rule: empty when none matches (warning
`jj.fetch_remotes_unmatched`, as the fetch warns it); a non-Git backend refuses
`jj.not_a_git_repo`, as the fetch does; the hint is not reported; no operation of its own. Dart: `RepoHandle.gitFetch({remotes, refs})` →
`NetworkOperation<GitFetchResult>` (sealed `FetchRemotes` / `FetchRefs`), and
`RepoHandle.gitFetchRemotes()` → `WarnedList<String>`.

## `DropActions` / `ChangeActions` payloads (Story 9.31)

The capability query the graph's drag-and-drop and card menu ask BEFORE anything runs.
`zanshin_drop_actions` takes a `DropActionsRequest` — the source (`source_kind` `Change` with
`change_id`, `Selection` with `change_id` + `paths`, or `Bookmark` with `bookmark`; a field the kind
needs that is absent is `jj.invalid_input` "<field> is required") and the `locations`, each a
`DropLocation` with the CLI's `onto` / `insert_after` / `insert_before` (absent or empty = the flag
not given). A location that gives `onto` with an insert list, or none of the three, refuses the
WHOLE call `jj.invalid_input` with `compute_commit_location`'s text, before anything resolves.
`zanshin_change_actions(handle, change_id)` takes the change id as a C string.

Every row is answered by the verb's own plan — the fn the verb runs before its first write — on
its own transaction from one head, dropped afterwards: neither call writes an operation of its
own, only the pre-verb snapshot's, and the envelope's warnings are the precondition's only.
The pre-verb snapshot resolves its config for no CLI command; each row plans with the config its
verb's CLI command resolves (2026-10-26), so a `--when.commands` scope for that verb reaches its
row. A row whose verb's config or start-up environment fails (an `immutable_heads()` in such a
scope that does not parse, say) is `Refused` with the verb's start-up error (`jj.config_error`),
not a failure of the call.

| Table | Fields |
|-------|--------|
| `DropActions` | `actions: [DropAction]` — every location's rows, in location order. |
| `DropAction` | `verb: DropVerb`, `location: uint` (index into the request's `locations`), `outcome: ActionOutcome`. |
| `ChangeActions` | Eight `ActionOutcome`s, always present: `new_onto` (`new X`), `new_insert_after` (`new -A X`), `new_insert_before` (`new -B X`), `edit`, `describe`, `squash_into_parent` (`squash -r X`), `abandon`, `absorb` (`absorb --from X` with the CLI's defaults — into the `mutable()` alias, all paths; `NoOp` when no hunk is absorbable; Story 10.36). Fields are append-only. |
| `ActionOutcome` | `status: ActionStatus` (`Available`, `NoOp`, `Refused`), `refusal: FfiError` (present exactly for `Refused`), `combined_description_needed` (a squash row: two or more non-empty descriptions would be combined — `zanshin_squash_plan` returns the text), `moves_backwards` (a bookmark row: the move is not a fast-forward, so jj warns). |

The rows per location (`DropVerb`, append-only): a `Change` at `onto` — `RebaseSource`
(`rebase -s S -o T…`), `RebaseRevisions` (`rebase -r S -o T…`), `Squash` (`squash --from S --into
T`, only for exactly one target), `NewMerge` (`new T… S`), `Duplicate` (`duplicate S -o T…`),
`RebaseBranch` (`rebase -b S -o T…`), `Revert` (`revert -r S -o T…`), then — only for exactly one
target — `Restore` (`restore --from S --into T` with no paths: T's whole tree becomes S's), `Absorb` (`absorb --from S --into T`) and
`Interdiff` (`interdiff --from S --to T`); a `Change` at `-A`/`-B` — `RebaseRevisions`, `Revert`.
A `Selection` at `onto` with one target — `Squash` with the paths; at `-A`/`-B` — `Split`
(`split -r S <paths> -A/-B …`). A `Bookmark` at `onto` with one target — `BookmarkMove`
(`bookmark move N --to T`). The rows added after the first design (`RebaseBranch` … `Interdiff`,
Story 9.31 follow-on) follow its rows, so no earlier row moves. `NoOp` means the verb would write
no operation: a rebase with no revisions to move or whose planned move changes nothing, a squash
with nothing to squash, a bookmark already at the target or of a name no local bookmark has, a
revert with no revisions (unreachable here: a row always names one change), a restore whose tree is already the destination's, an absorb with no
hunk to absorb; only those six report it. `Interdiff` is a read — never `NoOp`, `Available` for
any two changes that resolve; its refusal (`jj.change_not_found`, or `jj.revset_resolution_error`
for an ambiguous prefix, a divergent change or an unresolvable `revsets.short-prefixes` set) has the same code and
`context` as `zanshin_interdiff`'s. The absorb row's `T` is resolved like every location id (`zanshin_absorb`
takes a revset, which refuses an unknown symbol `jj.revset_resolution_error` instead).

A row's `refusal` is the `FfiError` the verb's own wrapper returns, mapped through the same
`map_mutate_err` — same code, same `context`, same `hints` (`jj.invalid_input`,
`jj.change_not_found` for an id that does not resolve, `jj.revset_resolution_error` with the CLI's
hints for an ambiguous prefix or a divergent change, `jj.immutable`, `jj.config_error`). Since
Story 9.56 every verb that writes resolves the immutable set in its finish, as the CLI's
`tx.finish` does, so an unresolvable `immutable_heads()` alias refuses the unguarded rows too —
the merge `new`, `duplicate`, `revert`, the card's `new` and a fast-forward or backwards
`bookmark move` read Refused `jj.config_error`; a move that changes nothing stays `NoOp`. A
jj-lib failure in any row fails the whole call `jj.jj_lib_error`. Dart:
`RepoHandle.dropActions(source, locations)` → `DropActions` (sealed `DropSource`:
`ChangeDropSource` / `SelectionDropSource` / `BookmarkDropSource`; a refusal is an
`ActionRefusal(code, context, hints)`), `RepoHandle.changeActions(changeId)` → `ChangeActions`.

## `zanshin_rebase`, `zanshin_parallelize`, `zanshin_arrange` (Story 9.16)

The CLI's `jj rebase`, `jj parallelize` and `jj arrange` at v0.46.0, all three answering the
shared `MutationResult` (the drop menu takes anchor, flash and origin from its own request). A call
that writes nothing — "No revisions to rebase.", "No revisions to arrange.", or a move that changes
nothing — carries the PRE-CALL head in `new_op_id`. `abandoned_change_ids` names jj-lib's own
abandonments (a rebase's divergent twins already in the destination and, with `skip_emptied`, its
newly emptied commits; arrange's `Abandon`s); `new_change_ids` is the replacement `@` when `@` was
among them.

| Table | Fields |
|-------|--------|
| `RebaseRequest` | `kind = Rebase`; `branch` / `source` / `revisions` (`-b` / `-s` / `-r`, at most one given; none = `-b @`), `onto` / `insert_after` / `insert_before` (`-o` / `-A` / `-B`, at least one, `onto` excludes the others — both clap rules refuse `jj.invalid_input` before anything resolves), `skip_emptied`, `keep_divergent`, `simplify_parents`. ABSENT or EMPTY lists are the flag not given. |
| `ChangeIdList` (`kind = Parallelize`) | `change_ids`: the revisions to parallelize; `insert_after` / `insert_before` / `revsets` ignored. |
| `ArrangeRequest` | `kind = Arrange`; `revisions` (ABSENT or EMPTY = `revsets.arrange`, jj's default `reachable(@, mutable())`, its parse diagnostics warned "In revset expression"), `actions: [ArrangeAction]` — the TUI's keys replayed in order. |
| `ArrangeAction` | `kind: ArrangeActionKind` (`Unspecified` = absent, refused `ffi.invalid_argument`; `SwapDown`: swap with the one parent in the set; `SwapUp`: with the one child in the set — either ignored otherwise, as the TUI ignores it; `Abandon`; `Keep`), `change_id` (required). |

The operation descriptions are the CLI's: `rebase commit <hex>`, `rebase commit <hex> and <n>
more`, `rebase <n> commits` (`-r`), `rebase commit <hex> and descendants`, `rebase <n> commits and
their descendants` (`-s` / `-b`), `parallelize <n> commits`, `arrange revisions`. Refusals reuse
registered codes only: `jj.invalid_input` ("Cannot rebase <12 hex> onto itself" / "… onto
descendant <12 hex>", `compute_commit_location`'s location texts, "Cannot arrange revset with gaps
in." with the hint "Revision <12 hex> would need to be in the set.", "<change id> is not among the
revisions to arrange"), `jj.change_not_found`, `jj.immutable` (parallelize checks only the targets
that move), `jj.config_error`, and for arrange's config revset `jj.revset_parse_error` /
`jj.revset_resolution_error`. `-s`/`-b` with `-A`/`-B` whose target lies inside the moved set is
NOT refused up front: the move is jj-lib's `compute_move_commits`, as in the CLI (deferred-work I1,
settled). Dart: `RepoHandle.rebase(...)`, `RepoHandle.parallelize(changeIds)`,
`RepoHandle.arrange(revisions:, actions:)` with the sealed `ArrangeAction`
(`SwapDownAction` / `SwapUpAction` / `AbandonAction` / `KeepAction`).

## `zanshin_simplify_parents` (Story 9.14)

The CLI's `jj simplify-parents` at v0.46.0: every target with more than one parent loses each
parent that is also an ancestor of another of its parents; contents stay, descendants are rebased.
A call that changes nothing ("Nothing changed.") writes NO operation and carries the PRE-CALL head
in `mutation.new_op_id`; otherwise the operation is `simplify <n> commits`, `n` the size of the
target set.

| Table | Fields |
|-------|--------|
| `SimplifyParentsRequest` | `kind = SimplifyParents`; `source` (`-s`, with descendants), `revisions` (`-r`). Both ABSENT or EMPTY = `revsets.simplify-parents`, jj's default `reachable(@, mutable())`, its parse diagnostics warned "In revset expression"; one alone leaves the other `none()`. |
| `SimplifyParentsResult` | `mutation: MutationResult` (`new_change_ids` / `abandoned_change_ids` always empty), `num_target_commits`, `num_simplified_commits`, `num_removed_edges`, `num_rebased_descendants` (every rewritten commit that lost no edge, targets included) — the CLI's status lines "Removed <edges> edges from <simplified> out of <targets> commits." / "Rebased <n> descendant commits." as counts, saturating at 4294967295; a no-op reports only `num_target_commits`. |

Refusals reuse registered codes only: `jj.change_not_found`, `jj.immutable` (every target is
checked, the root commit among them), `jj.revset_parse_error` / `jj.revset_resolution_error` (the
config revset), `jj.config_error` (the setting is not a string, or `immutable_heads()` does not
resolve), `jj.not_a_git_repo` (the colocated finish found no Git backend). Dart:
`RepoHandle.simplifyParents(source:, revisions:)` → `SimplifyParentsResult`.

## `zanshin_metaedit`, `zanshin_duplicate`, `zanshin_fix` (Story 9.9)

The CLI's `jj metaedit`, `jj duplicate` and `jj fix` at v0.46.0. Metaedit and duplicate answer the
shared `MutationResult`; fix answers a `FixResult`. A metaedit that rewrites nothing and a fix that
fixes nothing write NO operation and carry the PRE-CALL head in `new_op_id`. Metaedit's
`new_change_ids` are the change ids `update_change_id` minted; duplicate's are the duplicates', in
jj-lib's duplication order.

| Table | Fields |
|-------|--------|
| `MetaeditRequest` | `kind = Metaedit`; `revisions` (ABSENT or EMPTY = `@`), `update_change_id`, `message` (the `-m` paragraphs; ABSENT = no `-m`; present but EMPTY joins to `""` = `-m ""`, clearing every target's description), `update_author_timestamp`, `update_author`, `author` (`Name <email>`; ABSENT = not given), `author_timestamp` (RFC 2822 / RFC 3339; ABSENT = not given), `force_rewrite`. clap's refusals — a malformed `author` / `author_timestamp`, `author` with `update_author`, `author_timestamp` with `update_author_timestamp` — are `jj.invalid_input` before the snapshot (no `precondition`). |
| `DuplicateRequest` | `kind = Duplicate`; `revisions` (ABSENT or EMPTY = `@`), `onto` / `insert_after` / `insert_before` (`-o` / `-A` / `-B`; none = onto each original's parents; `onto` excludes the others — clap's refusal, before the snapshot). |
| `FixRequest` | `kind = Fix`; `source` (`-s`; ABSENT or EMPTY = `revsets.fix`, jj's default `reachable(@, mutable())`), `paths` (repo-relative PREFIXES; ABSENT or EMPTY = every path), `include_unchanged_files`, `all_lines`, `cancel_token` (`0` = not cancellable; see § Cancel). |
| `FixResult` | `mutation: MutationResult`, `num_fixed_commits`, `num_checked_commits` (jj-lib's counts — fixed, and every source and descendant visited — saturating at 4294967295), `tool_stderr: [FixToolStderr]` — one `{path, stderr}` per tool run that wrote to stderr (lossy UTF-8), sorted by path then text. |

The operation descriptions are the CLI's: `edit commit metadata for commit <hex>` / `… <hex> and
<n> more`, `duplicate <n> commit(s)`, `fixed <n> commits`. Warnings: `jj.duplicate_as_own_descendant`
/ `jj.duplicate_as_own_ancestor` (a duplicate among its original's descendants / ancestors),
`jj.fix_tool_start_failed` / `jj.fix_tool_failed` / `jj.fix_tool_timed_out` (a tool skipped for a
file — sorted by message, the CLI's interleaving is rayon's), `jj.fileset_diagnostic` (a
`fix.tools` pattern's diagnostic), `jj.paths_unmatched` (a fix path in no source's or descendant's tree), `jj.config_deprecated` (see
*`warnings`*). Refusals reuse registered codes only: `jj.invalid_input` (clap's, "Cannot duplicate
the root commit", the location texts, a `fix.tools` pattern that does not parse — "Failed to parse
fileset: <kind>" with the CLI's `Caused by:` lines and hint), `jj.change_not_found`,
`jj.revset_resolution_error` (the `@` default without a working-copy commit; fix's `revsets.fix`
with `jj.revset_parse_error`), `jj.immutable`, `jj.config_error` (no `fix.tools`, none enabled,
`run-tool-if-zero-line-ranges` without `line-range-args`, a `templates.duplicate_description` that
does not parse). The duplicate verb runs `drop_actions`' `duplicate` plan before it writes, so the
drop menu's row and the verb agree. Dart: `RepoHandle.metaedit(...)`, `RepoHandle.duplicate(...)`,
`RepoHandle.fix(...)` → a `NetworkOperation<FixResult>` (§ Cancel) with `FixToolStderr` entries.

`fix.tools.<name>.timeout` (Zanshin-only; the stock CLI ignores the key, so a shared config still
parses there) bounds ONE run of the tool — one file: a non-negative integer of seconds, or a string
`<n>ms` / `<n>s` / `<n>m` (non-negative integer `n`), the integer-or-unit-string shape of jj's
`snapshot.max-new-file-size`; absent = no timeout (the CLI's behavior), `0` in any unit = none too,
so a higher config layer can switch a lower layer's off. A run that overruns it has its process
group killed (SIGTERM, SIGKILL 2 s later), is a failed run — its output discarded, the file keeps
the previous tool's content, the next tool runs — and warns `jj.fix_tool_timed_out` "Fix tool `{name}`
timed out after {timeout} for `{path}`" ({timeout} normalized: `30s`, `500ms`, `2m`), never also
`jj.fix_tool_failed`; what it wrote to stderr until then is a `FixToolStderr` entry. A malformed
value refuses the call as `jj.config_error` naming `fix.tools.<name>`.

## `GitPushResult` payload and `zanshin_git_push` (Story 9.20)

`zanshin_git_push` is the CLI's `jj git push` at v0.46.0 with every parameter passed through
(`GitPushRequest`: `remotes` — ABSENT = `--remote` not given —, `bookmarks`, `tags`, `all`,
`tracked`, `deleted`, the three `allow_*`, `revisions`, `changes`, `named`, `dry_run`, `options`).
It runs the pre-verb snapshot, then ONE transaction whose planning phase — remotes, the
`--change` / `--named` bookmarks, the targets of the mode, the classification per remote, the
commit checks, the operation description — is shared by the dry run and the real run. A refusal
before the network is an error envelope (`jj.invalid_input`, `jj.push_ref_refused`,
`jj.push_commit_rejected`, …); once the push loop has started, the outcome is DATA on an ok
envelope:

| Field | Meaning |
|-------|---------|
| `remotes` | `PushRemote` per matched remote, sorted: `name`, `refs`, `already_matches` (explicit refs already where the push would put them — the CLI's "Bookmark N@R already matches N"), `finished` (the push to it ran), `error` (the CLI's `GitPushError` text that stopped the push there). |
| `PushRef` | `kind` (`Bookmark`/`Tag`), `name`, `before` / `after` (full hex, ABSENT when absent there, or for a ref refused as conflicted or untracked), `action` (jj's words: "move forward/backward/sideways from <old> to <new>", "add to <new>", "delete from <old>"), `path` (`Push`, `Skip` — the mode refused it and warned —, `Abort` — an explicit ref refused, dry run only), `refusal` / `explicit_refusal` (`PushRefusal { message, hint, kind }` verbatim; the second is what `-b`/`-t` would get — ABSENT = tickable), `rejection` (`PushCommitRejection { commit_id, reasons, message, hints, reason_kinds, working_copy }`), `status` (`NotReached`, `Pushed`, `LeaseRejected`, `RemoteRejected`) and `status_reason`. Story 11.22 appends `before_change_id` / `after_change_id` (reverse hex, ABSENT with `before` / `after`) and `before_change_prefix_len` / `after_change_prefix_len` (shortest unique prefix, 0 without an id); `before_change_offset` / `after_change_offset` are their offsets (-1 = none). |
| `PushRefusalKind` (Story 11.22) | `PushRefusal.kind`, which case of the CLI's `classify_*_update` refused the ref: `LocalConflicted` (0), `RemoteConflicted` (1), `RemoteUntracked` (2), `NewRemote` (3), `Deleted` (4). Append-only; a consumer explains a refusal by its kind, never by its text. |
| `PushRejectReason` (Story 11.22) | `PushCommitRejection.reason_kinds`, parallel to `reasons`: `NoDescription` (0), `NoAuthor` (1), `Conflicts` (2), `Private` (3). Append-only. `working_copy` = the rejected commit is the workspace's `@`. |
| `created_bookmarks` | The bookmarks `--change` created (`name`, `change_id`). |
| `hints` | Hints a UI shows verbatim: "Pushing to the only existing remote: R", the push-stats hints. |
| `signing` | `PushSigning { updated_signatures, rebased_descendants }` when the push signed the commits `revsets.git-sign-on-push` names; ABSENT otherwise. |
| `sign_plan` (Story 11.30) | `PushSignPlan { to_sign, skipped }` of `UnsignedCommit`s: the commits to push that `revsets.git-sign-on-push` names, the mutable ones the push would sign and the immutable ones it skips, computed by the function the real push signs from; both lists complete. Present only on a dry run with an update to push, no abort and a revset that reads, parses and evaluates (empty lists for the default `none()`); ABSENT otherwise. |
| `nothing_changed` / `dry_run` / `recorded` | The CLI's "Nothing changed." of a real push (a dry run with nothing to push sets only `dry_run`); a plan; the operation was written (only when every ref succeeded or one was exported — "Undo works"). |
| `description` / `new_op_id` | The operation's description (a dry run's: the one the real push writes; ABSENT when nothing changed) and the head after the call. |
| `failure` | `PushFailure { kind, message, hint }`: `RefRefused` / `CommitRejected` (a dry run's explicit refusal), `SomeRefsFailed` ("Failed to push some bookmarks", possibly recorded), `PushError` (stopped at a remote; nothing recorded), `Cancelled` (Story 9.52: the push's cancel token was cancelled — it stopped before the next remote, nothing recorded; see § Cancel). ABSENT on full success. |

Warnings: `jj.push_remotes_unmatched`, `jj.push_bookmarks_unmatched`, `jj.push_tags_unmatched`,
`jj.push_revset_empty`, `jj.push_revisions_empty`, `jj.push_ref_skipped`, `jj.push_commit_skipped`,
`jj.push_signing_skipped_immutable`, `jj.push_refs_moved_on_remote`, `jj.push_remote_rejected`,
plus the finish's. Dart: `RepoHandle.gitPush(...)` →
`NetworkOperation<GitPushResult>` (Story 9.52; `GitPushResult` in
`packages/zanshin_core/lib/src/ffi/git_push_result.dart`).

`zanshin_repo_init` (`RepoInitRequest`: `path`, `backend`, `colocate` / `no_colocate`,
`object_hash`) and `zanshin_repo_clone` (`RepoCloneRequest`: `source`, `destination`,
`remote_name`, `colocate` / `no_colocate`, `depth` — 0 = absent —, `branches` / `tags` — ABSENT =
the flag not given —, `object_hash`, and since Story 9.52 `cancel_token`) take request buffers
since Story 9.20 and follow `jj git init` / `jj git clone` step for step: the destination rules, colocation by `git.colocate`, the clone's
three operations and repo presets, its clean-up scope. Both colocation flags set is
`jj.invalid_input`.

---

## `zanshin_move_working_copy`, `zanshin_movement_targets` (Story 9.10)

The CLI's `jj next` / `jj prev` at v0.46.0 (`cli/src/movement_util.rs`). The move answers the shared
`MutationResult`; a move that changes nothing (`prev 0 --edit`) writes NO operation and carries the
PRE-CALL head in `new_op_id`. Where the CLI prompts for one of several targets, the GUI calls
`zanshin_movement_targets` with the same request and passes the chosen candidate's `commit_id` as
`target` — commit ids, not change ids, because divergent commits share a change id.

| Table | Fields |
|-------|--------|
| `MovementRequest` | `kind = Movement`; `direction` (`Next` — the default — or `Prev`), `offset: MovementOffset` (a struct holding `value: ulong`; ABSENT = the CLI's default `1` — a struct because `flatc --dart` has no optional scalars), `edit`, `no_edit`, `conflict`, `target` (a hex commit id; ABSENT = no choice; `zanshin_movement_targets` ignores it). clap's refusals — `edit` with `no_edit`, a present `offset` with `conflict` — are `jj.invalid_input` before the snapshot (no `precondition`). |
| `MovementTargets` | `edit` (the move edits its target: `edit`, or `ui.movement.edit` without `no_edit`), `targets: [MovementTarget]` — `{commit_id, change_id}` per candidate in the CLI's prompt order (the target revset's), never empty; more than one is where the CLI prompts. |

The operation descriptions are the CLI's: `next: <@> -> <target>` / `next: <@> -> editing <target>`
(`prev: …` likewise; 12-hex commit ids). Refusals reuse registered codes only: `jj.invalid_input`
(clap's; "The working copy must not have any children" with its `--edit` hint; jj-lib's "Lower bound
of generation (<n>) is too large" for an offset beyond `u32::MAX` — and for `next` offset `0`
without editing, which wraps as in the release CLI; the eight not-found texts, each with one
`Working copy: <summary>` / `Working copy parent: <summary>` hint per start commit; "ambiguous next
commit, choose one to target" — the prompt's header — when there are several candidates and no
`target`), `jj.stale_selection` (`target` is not a current candidate: re-read the targets),
`jj.no_working_copy`, `jj.immutable` (editing an immutable target, the root included),
`jj.config_error` (`ui.movement.edit` not a boolean — read before the flags, so `edit` does not
avoid it — an unresolvable `immutable_heads()`).
Dart: `RepoHandle.moveWorkingCopy(direction:, offset:, edit:, noEdit:, conflict:, target:)` and
`RepoHandle.movementTargets(...)` → `MovementTargets` with `MovementTarget` entries.

## `zanshin_select_tree` — the GUI diff-editor contract (Story 9.50)

The CLI's interactive verbs (`split`, `squash`, `commit` with `-i`/`--tool`) run a diff editor over
the revision's parent tree (`left`) and its own tree (`right`). Zanshin's GUI is that editor: it
shows the diff, the user picks whole files or sections, and `zanshin_select_tree` writes the tree
the CLI's builtin editor writes for the same choice (`cli/src/merge_tools/builtin.rs:405-545` @
v0.46.0). The verbs then take that tree in their **tree arm**.

1. **`left`** comes from `zanshin_show`: `ShowEntry.parent_tree_ids` — the tree `file_changes`
   diff against and split/squash/commit diff against, as hex tree ids in order (several for a
   conflicted merge of parents).
2. **`SelectTreeRequest`** (`kind = SelectTree`): `revision` (absent = `@`), `left`, `verb`
   (appended 2026-10-26: `SelectTreeVerb` `Commit` / `Split` / `Squash` / `Diffedit`, and
   `Restore` appended 2026-11-27 for `jj restore -i` — the call
   resolves its config for that verb's CLI command, so a `--when.commands` scope for it applies;
   `Unspecified`, the default, resolves for no command; a value outside the enum is
   `ffi.invalid_argument`), `files` — per
   path (jj's internal `/` form) `whole` (the revision's value, whatever the change) or `hunks`, a
   list of `HunkKey { old_start, old_count, new_start, new_count }`: the builtin editor's sections
   (`ContentDiff::by_line`), 0-based line index and line count on each side, lines cut like
   `split_inclusive('\n')`, plus `mode` (loop 9.9–9.12 second follow-on), the builtin editor's
   mode toggle: the file takes the revision's executable bit (`mode` with no `hunks` is the mode
   change alone); without it the file keeps its left bit. Each side is read as the builtin editor
   reads it: a resolved regular file, or a FILE CONFLICT — its text materialized with
   `ui.conflict-marker-style` and its tree's labels, its mode executable only when its merged bit
   is. A file has sections when both sides are such files and both texts are UTF-8 without NUL
   bytes (a conflict's markers included); it has a mode toggle when both sides are such files
   with different modes (binary content included — its content then stays whole). The result is
   written as the builtin's `write_file`: a new file keeping the left copy id over a resolved left
   file, `conflicts::update_from_content` over a conflicted one (a conflict with new file ids, or
   a resolved file). Added/deleted files, symlinks, submodules, non-file conflicts and binary
   content are whole only. A changed file not listed, and every unselected section, keeps its left
   side. `whole` with `hunks` or with `mode`, a path listed twice, the root, an invalid path or a
   malformed `left`: `jj.invalid_input`, before the snapshot (no `precondition`, nothing written),
   as the CLI parses its arguments before it snapshots.
3. **`SelectedTree { tree_ids, labels }`** is the answer: the tree's ids and conflict labels
   (empty = unlabeled, else one per id), so a conflicted result round-trips unchanged. Writing it
   is not a repo mutation: NO operation beyond the pre-verb snapshot's.
4. **Tree arms** take `TreeSelection { tree_ids, labels, left }`: `CommitRequest.tree` (the
   committed `@`'s tree; the new `@` keeps the rest), `SplitRequest.tree` (the SELECTED commit's
   tree — the CLI's no-paths default) and `SquashRequest.trees`, one `SourceTree { source, tree }`
   per source as the CLI runs its editor per source (a source without one moves everything; an
   entry naming no source, or two naming one, `jj.invalid_input`). A tree together with `paths`,
   or a tree of the wrong shape, refuses `jj.invalid_input` before the snapshot. An unknown tree
   id is `jj.jj_lib_error`.
5. **Staleness — `jj.stale_selection`:** the revision's (each source's) parent tree is no longer
   `left` — a rebase, a rewritten parent — a key is not one of the file's current sections, or
   `mode` names a file without a mode change ("{path} has no mode change"). It is checked by
   `zanshin_select_tree` and again by each tree arm where the CLI runs its editor; nothing is
   written. A change to the revision's OWN content after the selection is not stale:
   every verb snapshots first, the tree is absolute, and the rest stays in the revision. The
   remedy is the UI's: re-read the diff, re-map the selection, select again.

Not ported: the CLI's "Empty diff - won't run diff editor." warning, which reports the terminal
editor not being launched. Dart: `RepoHandle.selectTree(...)` → `SelectedTree`, and the `tree` /
`trees` parameters of `RepoHandle.commit` / `split` / `squash` / `squashPlan`.

`SelectTreeRequest.from` (Story 9.17) makes `from`'s OWN tree the diff's left side — `diffedit
--from`; `left` is then that tree, `ShowEntry.tree_ids` (the revision's own tree, hex in order).

**`RestoreRequest`'s tree arm** (`jj restore -i`, appended 2026-11-27): `tree: TreeSelection` and
`right: [string]` are appended to the table. An old buffer without `tree` is the paths arm,
unchanged. With `tree`, the destination (resolved as for the paths arm: `from` / `into`, else
`changes_in`, else `@`) takes that tree: what `zanshin_select_tree` returned with verb `Restore`
for the destination as `revision`, against the restore's source tree as `left` — the destination's
`ShowEntry.parent_tree_ids`, or `from`'s `ShowEntry.tree_ids` with `SelectTreeRequest.from` =
`from` in the `from` / `into` form. The listed files keep the destination's side, so the GUI lists
the complement of what it restores; that writes the tree the CLI's `restore -i` writes for the same
choice. `right` is the destination's `ShowEntry.tree_ids` the selection saw (required). Order: the
destination must be rewritable (`jj.immutable`), THEN a source tree that is no longer `tree.left`,
THEN a destination tree that is no longer `right`, is `jj.stale_selection` (restore replaces the
whole tree). A tree equal to the destination's writes NO operation; otherwise descendants are
rebased (reparented with `restore_descendants`) and the operation is `restore into commit <hex>`.
`tree` with a non-empty `paths`, `changes_in` with `from` / `into`, a malformed tree, or an absent
or malformed `right`: `jj.invalid_input` before the snapshot. Dart: `RepoHandle.restore(tree:,
right:)` and `SelectTreeVerb.restore`.

## `zanshin_resolve_list`, `zanshin_resolve`, `zanshin_diffedit` (Story 9.17)

The CLI's `jj resolve` and `jj diffedit` at v0.46.0, their merge / diff editors replaced by the
GUI's. Both mutating verbs answer the shared `MutationResult`.

| Table | Fields |
|-------|--------|
| `ResolveListRequest` | `kind = ResolveList`; `revision` (ABSENT = `@`), `paths` (repo-relative PREFIXES; ABSENT or EMPTY = every conflict). |
| `ResolveList` | `files: [ConflictedFile]`, the matched conflicts in tree order: `path`, `description` (the CLI's `--list` text of the simplified conflict), `num_sides`, `unresolvable` (ABSENT = `zanshin_resolve` can take it; else its `jj.conflict_not_resolvable` text), and for a file conflict `labels` (simplified, one per term; empty = unlabeled) and `hunks: [ConflictHunk { terms: [ConflictTerm { content }] }]` — `jj_lib::files::merge_hunks` over the simplified sides: a conflicting hunk's terms in `Merge` order (side 1, base 1, side 2, …), a resolved hunk one term, and `term_ids: [ConflictTermId { id }]` — the simplified file ids, one per term in `Merge` order (as `labels` and a conflicting hunk's terms), hex; an ABSENT `id` = no file on that term (an absent or deleted side). A non-file conflict has no labels, no hunks and no term ids. |
| `ResolveRequest` | `kind = Resolve`; `revision` (ABSENT = `@`), `paths` (as above; not with `Files`), `tool` (`Files` / `Ours` / `Theirs`), `files: [ResolvedFile { path, content, term_ids }]` (`Files` only: the GUI merge editor's output, at least one, each path once, each a conflict at the revision — the files are the paths; `term_ids` the file's `ConflictedFile.term_ids` sent back unchanged, required). |
| `DiffeditRequest` | `kind = Diffedit`; `revision` (`-r`, against its parents; not with `from`/`to`), `from` / `to` (`to`, ABSENT `@`, against `from`'s own tree, ABSENT `@`), `tree: TreeSelection` (what `zanshin_select_tree` returned for that diff — with `SelectTreeRequest.from` = `from` in the `from`/`to` form — and its `left`), `restore_descendants`, `right` (the target's `ShowEntry.tree_ids` the selection saw, hex in order; required). |

- **`resolve`** follows the CLI's order: paths → revision → matching conflicts → unmatched-paths
  warning (`jj.paths_unmatched`) → `jj.no_conflicts` ("No conflicts found at this revision" /
  "No conflicts found at the given path(s)") → `jj.immutable` → per conflict the merge-tool check
  (`jj.conflict_not_resolvable`: not only normal files, more than two sides, a conflict in the
  executable bit — the CLI's texts) → write. `Ours` / `Theirs` take side 1 / side 2 (`--tool
  :ours` / `:theirs`); `Files` writes each content as the builtin merge editor writes a file
  (resolved, never re-parsed for markers). A listed file that is not a conflict refuses
  `jj.stale_selection` (the CLI's "Couldn't find any conflicts at …" / "Couldn't find the path
  …"), and so does — checked before `jj.conflict_not_resolvable` — a conflict whose term ids are
  no longer the file's `term_ids`, or that is no longer a file conflict (staleness run: the
  pre-verb snapshot or another client changed it since `zanshin_resolve_list`; the UI re-reads
  and resolves again). `Ours` / `Theirs` take no token: they act on the current conflict, as the
  CLI. A non-file conflict (empty `term_ids`, `unresolvable` set) cannot go through `Files`: an
  empty token is `jj.invalid_input`, any other `jj.stale_selection`. The operation is `Resolve
  conflicts in commit <hex>`, descendants rebased. A rewritten
  revision that is not `@` and still has conflicts warns `jj.resolve_conflicts_remain`; for `@`
  the finish's `jj.unresolved_conflicts` lists them. `Files` with `paths` or without files, an
  invalid, root or duplicate file path, a file without `term_ids`, or files with `Ours` /
  `Theirs`: `jj.invalid_input` before the snapshot.
- **`diffedit`**: the target must be rewritable (`jj.immutable`), THEN a base tree that is no
  longer `tree.left` is `jj.stale_selection`, THEN a target tree that is no longer `right` is
  `jj.stale_selection` too (staleness run: diffedit replaces the whole tree, so an edit the
  target received after the selection — an editor's autosave folded in by the snapshot — would
  be lost; refused, it stays in the target). A tree equal to the target's writes NO operation
  ("Nothing changed.", the pre-call head in `new_op_id`); otherwise the target gets it, its
  descendants are rebased (reparented with `restore_descendants`) and the operation is `edit
  commit <hex>`. `revision` with `from`/`to`, a malformed tree, or an absent or malformed `right`:
  `jj.invalid_input` before the snapshot.

Not ported: external merge/diff tools, `ui.merge-editor` / `ui.diff-editor`, `--tool <name>`
other than `:ours` / `:theirs`, the external tools' partial-resolution error and "unchanged or
empty" check, the editors' instruction texts, and diffedit's `paths` (the tree already holds the
selection). Dart: `RepoHandle.resolveList(...)` → `ResolveList`, `RepoHandle.resolve(...)` and
`RepoHandle.diffedit(...)` → `MutationResult`, `RepoHandle.selectTree(from:)`,
`ShowEntry.treeIds`.

## `zanshin_revert` (Story 9.18)

The CLI's `jj revert` at v0.46.0 (`cmd_revert`), answering the shared `MutationResult`.

| Table | Fields |
|-------|--------|
| `RevertRequest` | `kind = Revert`; `revisions` (`-r`, required), `onto` / `insert_after` / `insert_before` (`-o` / `-A` / `-B`, one required; `onto` excludes the other two). ABSENT or EMPTY is the flag not given. |

- **Order**: clap's refusals first, before the snapshot (`jj.invalid_input`, no `precondition`):
  no revision ("revert requires at least one revision"), `onto` with an insert, no location. Then
  the revisions in reverse topological order, the location (`"reverted commits"`; `jj.immutable`
  for a child `-A`/`-B` would rewrite), the `templates.revert_description` parse
  (`jj.config_error`), the write (since jj 0.47 the Git backend leaves the root out of a merge's
  parents instead of refusing it).
- **Write**: per reverted revision, newest first, a new change whose tree is the 3-way merge of
  the destination, the reverted tree and its parents' tree, labelled `<…> (revert destination)` /
  `<…> (reverted revision)` / `<…> (parents of reverted revision)` as the CLI labels it; the first
  onto the location's parents, each later one onto the previous. `-A`/`-B` rebase the location's
  children onto the last one. `new_change_ids` are the reverse changes, in creation order. The
  operation is `revert commit <hex>` / `revert commit <hex> and <n> more`.

Not ported: the status lines ("Reverted N commits as follows:", "Rebased N descendant
commits."). Dart: `RepoHandle.revert(...)` → `MutationResult`.

---

## Operation verbs — `zanshin_redo`, `zanshin_op_show`, `zanshin_op_diff`, `zanshin_op_abandon` (Story 9.21)

The CLI's `jj redo`, `jj op show`, `jj op diff` and `jj op abandon` @ v0.46.0, their terminal
output replaced by typed data; `Operation` (every op-log entry, and the operations these payloads
carry) gains `workspace_name` (ABSENT when the operation records none — the root, an operation
another tool wrote) and `tags` (`OperationTag { key, value }`, jj's operation attributes, sorted
by key).

- **`zanshin_redo(handle, allow_cross_workspace)`** → `MutationResult`: `zanshin_undo`'s
  counterpart. The head must be an undo operation (or a redo of one, whose original target is
  used): else `jj.nothing_to_redo`. An undo performed in another workspace refuses
  `jj.redo_cross_workspace` (`context` `"<12-hex>\n<workspace>"`, the CLI's hint) unless allowed.
  The undo's parent is restored (through a redo to its original), recorded as
  `redo: restore to operation <hex>`; an equal view writes nothing (Story 9.40).
- **Operation expressions** (`@`, `@-`, `@+`, id prefixes) resolve as the CLI resolves them: no
  match is `jj.operation_not_found` (jj-lib's `No operation ID matching "<id>"`); an invalid or
  ambiguous prefix, or an expression resolving to no or several operations, is `jj.invalid_input`
  with jj-lib's text (several: the hint "Try specifying one of the operations by ID: …").
- **`zanshin_op_show`** (`OpShowRequest { operation, show_changes_in }`, absent = `@` /
  `revsets.op-diff-changes-in`) → `OpShow { operation, diff }`, `diff` ABSENT for an operation
  with more than one parent. **`zanshin_op_diff`** (`OpDiffRequest { operation, from, to,
  show_changes_in }`, absent = not given; `operation` with `from`/`to` is `jj.invalid_input`
  before the snapshot) → `OpDiffResult { from, to, diff }`. Both run the pre-verb snapshot and
  write nothing else (a merge op's parents are merged into an unpublished operation, as the CLI
  merges them).
- **`OpDiff`** — the CLI's sections in its order: `commits` (`OpCommitsDiff`: `changes`, one
  `OpChangedCommit { commit_id, abandoned, added_commit_ids, removed_commit_ids }` per changed
  commit in revset order — the flat `--no-graph` list —, and the elided counts
  `elided_newly_visible` / `elided_newly_hidden` as `RefDistance`), `working_copies`
  (`OpWorkingCopyChange { workspace, from, to }`), `local_bookmarks` / `local_tags`
  (`OpRefChange { name, from, to }`), `remote_bookmarks` / `remote_tags`
  (`OpRemoteRefChange { name, remote, from, from_tracked, to, to_tracked }`, a Git repo's `git`
  remote left out). An `OpRefTarget { adds, removes, conflicted }` is absent (`adds` empty), one
  commit, or a conflict's present adds and removes. A `show_changes_in` that does not resolve
  against one of the two operations warns `jj.op_diff_changes_unresolved` and leaves `commits`
  ABSENT; a text that does not parse is `jj.revset_parse_error` ("Invalid `--show-changes-in`
  expression: …") or, from the config, `jj.config_error` ("Invalid `revsets.op-diff-changes-in`:
  …"). Patches are not ported: compose them from the ids with `zanshin_interdiff` / `zanshin_show`.
- **`zanshin_op_abandon(handle, operation)`** → `OpAbandonResult { abandoned_count,
  reparented_count, nothing_changed, head_op_ids }`: a range `a..b` (empty `a` = the root, empty
  `b` = the current heads) or one operation (= `<its parent>..<it>`); the range's descendants are
  reparented, the op heads replaced, this workspace's working copy remapped — or, recorded at an
  operation that is not a head, left with the warning `jj.op_abandon_working_copy_not_updated`.
  Like the CLI it runs no pre-verb snapshot (only the start-up secure-config fix-up), so its
  envelope never carries a `precondition`. Refusals, nothing written: "Cannot abandon the current
  operation <12-hex>" (with the hint "Run `jj undo` …" when there is one head), "Cannot abandon
  the root operation", "Cannot abandon a merge operation" — all `jj.invalid_input`.

Dart: `RepoHandle.redo({allowCrossWorkspace})`, `opShow({operation, showChangesIn})`,
`opDiff({operation, from, to, showChangesIn})`, `opAbandon(operation)`; `Operation.workspaceName`
/ `.tags` on `opLog`.

---

## Operation edits — `zanshin_op_restore`, `zanshin_op_revert`, `zanshin_op_integrate` (Story 9.12)

The CLI's `jj op restore`, `jj op revert` and `jj op integrate` @ v0.46.0. Operation expressions
resolve at the head as in § Operation verbs (`jj.operation_not_found` / `jj.invalid_input`).

- **`--what`** crosses as `[RestoreWhat]` (`Repo` = heads, local bookmarks/tags and the
  working-copy commits; `RemoteTracking` = the remote-tracking bookmarks); ABSENT or EMPTY is the
  flag absent — both. `Unspecified` (or an unknown value) is `ffi.invalid_argument`. `git_refs` /
  `git_heads` always stay current. `zanshin_undo` / `zanshin_redo` restore with both.
- **`zanshin_op_restore`** (`OpRestoreRequest { operation, what }`, `operation` REQUIRED — absent
  is `jj.invalid_input` "operation is required", row 4 of the refusal ladder) → `MutationResult`,
  recorded as `restore to operation <hex>`. Its `op_summary` is the text of the CLI's "Restored to
  operation: …" line.
  **`zanshin_op_revert`** (`OpRevertRequest { operation, what }`, absent `operation` = `@`) →
  `MutationResult`, recorded as `revert operation <hex>`: the operation's parent state is merged
  in three-way against its own, so later work stays and descendants of rewritten commits are
  rebased; "Cannot revert root operation" / "Cannot revert a merge operation" are
  `jj.invalid_input`, before any transaction. Both run the pre-verb snapshot; an unchanged view
  writes nothing and `new_op_id` is the pre-call head (Story 9.40). A restored view without this
  workspace's working-copy commit (the root operation's) leaves `MutationResult.working_copy_change_id`
  ABSENT and warns `jj.workspace_no_longer_exists` — the working copy is left untouched, as in the
  CLI (every finish raises it: an undo to the root view, a revert of the `add workspace`
  operation). The CLI's hint "Restore to an operation that contains the workspace (e.g. `jj undo`
  or `jj redo`)." is dropped, as on every warning: `zanshin_undo` / `zanshin_redo` /
  `zanshin_op_restore` are the recovery.
- **`zanshin_op_integrate(handle, operation)`** → `OpIntegrateResult { head_op_id, reconciled }`:
  the op heads gain the operation (an unpublished one too) in place of its parents; a descendant
  of the head becomes the head, a divergent one is merged into `reconcile divergent operations`
  in this workspace (`reconciled`, the CLI's "The specified operation has been integrated with
  other existing operations." — only a merge the integrate itself wrote; a reconcile the head load
  wrote first does not count), one already in the log changes nothing. Like the CLI's
  `workspace_helper_no_snapshot` it runs the start-up (config, alias tables, `immutable_heads()`,
  `trunk()` fallback — their warnings and `jj.config_error` refusals) but no pre-verb snapshot and
  no Git import, so its envelope never carries a `precondition`.

Not ported: the status line "Reverted operation: …" (the written operation's description names the
target). Dart: `RepoHandle.opRestore(operation, {what})`,
`opRevert({operation, what})`, `opIntegrate(operation)`; `RestoreWhat`, `OpIntegrateResult`.

---

## `Diff` payload (Story 5.5; kinds, counts, fingerprints and pins: Story 5.6; segments: Story 5.2; color-words: Story 5.10)

The diff between two revisions as `jj diff`'s default color-words lines (Story 5.10) —
`zanshin_jj::Repo::diff`'s `RevisionDiff` (Story 5.6), field for field and in its order (its files
are `compute_hunks`' for the same trees, plus copy records). Built by
`zanshin_ffi::diff::diff_to_envelope(&RevisionDiff, &CallReport)` (an infallible builder: the
call's `CallReport` rides as `warnings` / `precondition` as on every envelope). Returned by
`zanshin_diff` (Story 5.8, below).

```
Diff     { files: [FileDiff], operation_id, commit_ids: [string], from_commit_id, // pins: Story 5.6
           description: FileDiff }                                         // 10.29 appended
FileDiff { path, binary, mode_change, sections: [HunkKey], hunks: [Hunk],
           kind: ChangeKind, from_path, removed, added, fingerprint,         // 5.6 appended
           whitespace_lines: [HunkLine],                                   // 10.41 appended
           left_line_count: uint }                                         // 10.43 appended
Hunk     { before_start, before_end, after_start, after_end, symbol,
           sections: [HunkKey], removed, added, lines: [HunkLine] }
HunkLine { kind: HunkLineKind (Context | Removed | Added | Changed | ConflictHeader), text,
           segments: [Segment],                                            // 5.2 appended
           left_line, right_line }                                         // 5.10 appended
Segment  { kind: SegmentKind (Equal | Added | Removed), text }             // Story 5.2
```

- **Keys.** `FileDiff.sections` and `Hunk.sections` are the `HunkKey` table `SelectTreeRequest`
  takes, copied verbatim from `compute_hunks` — a key read here is a key `zanshin_select_tree`
  accepts for the same trees. A file's `sections` empty: it can only be selected whole, or by its
  mode when `mode_change`. A hunk's `sections` at `-w` / `-b` can be a whole section the hunk
  shows only part of, or empty.
- **Hunks** are the color-words lines between two skipped ranges (the CLI's `...` lines). Ranges
  are 0-based half-open lines: from the line counter at the hunk's first line to past its largest
  line number on that side.
- **`symbol`** = the source-symbol line of the skipped range before the hunk, as the CLI prints it
  after `    ...    ` (the raw line without its line break); ABSENT (Dart `null`) for a first hunk
  without a skipped range and for a plain `...`. `text` = the line's segments joined: it keeps its
  `\n`, so a last line without one shows the EOF state.
- **Lines (5.10).** `kind`: `Context` (both numbers; at `-w` / `-b` also a context line whose
  sides differ in whitespace, with the CLI's marks), `Removed` / `Added` (left- / right-only
  content), `Changed` (an inlined line holding content of both sides) or `ConflictHeader`
  (`diff.color-words.conflict = "pair"`'s `<<<<<<< …`, `+++++++` / `-------` and `>>>>>>> …`
  lines; no numbers). Under a `-------` conflict term the roles swap: left-only lines are `Added`,
  left tokens `Added`. `left_line` / `right_line` are the 1-based numbers the CLI prints, 0 =
  none; one old line spread over several inlined lines repeats its number. A changed block is
  inlined when no group of its changed lines alternates between left and right words more than
  `diff.color-words.max-inline-alternation` times (`-1` = always, `0` = never); otherwise it is its
  left lines, then its right lines, with block-wide word marks. `HunkLineKind`'s member order is
  the wire value — append only.
- **Whitespace lines (10.41).** `whitespace_lines`, always written: at `-w` / `-b` every line pair
  the ignoring line diff matches whose bytes differ — the lines that changed only in whitespace,
  inside or outside the hunks' context — in file order. Each is a `Context` line with both numbers
  and the segments of jj-lib's word diff of that one pair, always inlined (the CLI diffs a context
  run as one block, so its marks can differ under the alternation limit), so a view can show a
  whitespace-only line the CLI skips without comparing texts itself. The list also holds every
  identical line between two such pairs of one matched run, with ONE `Equal` segment, so a revealed
  run has no number gap; a listed line with no `Added` / `Removed` segment is such an identical
  line. Empty at exact, in summary mode, for binary content and under
  `diff.color-words.conflict = "pair"` on a conflicted side. The description block carries them
  too.
- **Left line count (10.43).** `left_line_count` = the number of lines of the left side, cut like
  `split_inclusive('\n')` (a last line without `\n` counts); 0 when either side is binary, the
  left side is absent or empty, or a conflicted side diffs as `diff.color-words.conflict =
  "pair"`; kept in summary mode. With the hunks' left numbers it tells a view
  which unchanged runs a diff hides, so it can offer them through `zanshin_diff_lines`.
- **Vectors** are always written (empty, not absent); files, hunks, lines and sections keep
  their input order. `binary` and mode-only files carry no hunks; in summary mode no file does.
  `binary` = either side's content is binary (a NUL byte in its first 8000 bytes), checked before
  the contents are compared, as the CLI does: a mode-only change or rename of a binary file is
  binary (the CLI prints `(binary)`). A Git submodule side reads as the CLI's text
  `Git submodule checked out at <commit id>`.
- **Kinds (5.6).** `kind` is the `ChangeKind` `FileChange` uses: a copy record's source first
  (`Renamed` / `Copied`, `path` = the target, `from_path` = the source), then presence.
  `from_path` is ABSENT for every other kind (Dart `null`). A copied or renamed file has empty
  `sections` (the builtin diff editor has no copy records, so it is selected whole).
- **Counts and fingerprint (5.6).** A hunk's `removed` / `added` count the distinct left / right
  numbers on its changed lines (5.10); a file's are saturating sums of its hunks' counts (0 for
  binary and mode-only, kept in summary mode). `fingerprint` = 128 lowercase hex chars
  (blake2b-512, jj-lib's `blake2b_hash`) over the changed lines of jj-lib's line diff (per changed
  block its left lines prefixed `-`, then its right lines `+`, no line numbers or context), then a
  binary change's two contents and a mode change's marker —
  stable across processes, but dependent on the call's whitespace mode and the effective
  `ui.conflict-marker-style`. It covers content only (no path, no kind): every content-less
  change (a pure rename, an empty file added) shares one value, so 10.24's Viewed key combines it
  with the path.
- **Pins (5.6),** full hex: `operation_id` = the operation read at (after the pre-verb snapshot);
  `commit_id` = the revision (`-r`) or `to`; `from_commit_id` = `from`, ABSENT for the revision
  form (Dart `null`).
- **Segments (5.2, 5.10)** — `zanshin_jj::HunkLine::segments`, always written on every line (the
  description block's too): the CLI's colour labels as data. A token on both sides is `Equal`, a
  left-side token `Removed`, a right-side token `Added` (swapped under a `-------` conflict term).
  Their texts concatenate exactly to the line's `text` (`\n` included), none is empty, and
  adjacent segments differ in kind. Words are jj-lib's (`ContentDiff::by_word`): runs of
  `A-Z a-z 0-9 _` and non-ASCII bytes; every other byte (`.`, `(`, a space, a line break) is a
  token of its own. A changed segment can be only a line break. In summary mode no file carries
  hunks, so only the description block's lines (an inter-diff's) carry changed segments.
  `SegmentKind`'s member order is the wire value — append only.

Dart: `decodeDiffEnvelopeInternal` (`packages/zanshin_core/lib/src/ffi/diff.dart`) → `Diff`
(with `operationId` / `commitId` / `fromCommitId`), `FileDiff` (`kind` as `working_copy_status.dart`'s
`FileChangeKind`, `fromPath`, `removed`, `added`, `fingerprint`), `Hunk` (ranges as
`({int start, int end})` records), `HunkLine` (`segments`, Story 5.2, an absent vector decoding
as `[]`; `left` / `right`, Story 5.10, `null` for 0), `HunkLineKind`, `Segment`, `SegmentKind`;
keys are `selected_tree.dart`'s `HunkKey`. `FileDiff.leftLineCount` (Story 10.43, default 0).
Exported from `zanshin_core.dart` since Story 5.8 (`Diff`, `DiffWhitespace`, `FileDiff`, `Hunk`,
`HunkLine`, `HunkLineKind`; `Segment` and `SegmentKind` since Story 5.2).

### `zanshin_diff` (Story 5.8)

`jj diff` as data: `zanshin_jj::Repo::diff` behind the handle-scoped request-buffer shape,
answering the `Diff` payload above with the precondition report (the call runs the pre-verb
snapshot and writes no other operation). No caching.

```
DiffRequest { kind = Diff, revision, from, to, paths: [string], context: DiffContext { value: uint },
              whitespace: DiffWhitespace (Exact | IgnoreAllSpace | IgnoreSpaceChange), summary,
              interdiff }
```

- `revision` = `-r` (absent `@`), a set diffed as one: its roots' merged parents against its
  merged heads (`Diff.commit_ids`); a set with gaps is `jj.invalid_input` ("Cannot diff revsets
  with gaps in."), an empty one diffs empty trees. `from` / `to` = `--from` / `--to` — either
  present selects that form, an absent side `@`; each must be a single revision (zero or several
  commits are `jj.revset_resolution_error`, several with the CLI's summary hint). `revision` with
  either is `jj.invalid_input` before the snapshot (no `precondition`), the CLI's clap conflict.
  Revset text can be a change id, a commit id incl. a hidden one, any revset; a bad expression is
  `jj.revset_parse_error`.
- `paths`: repo-relative prefixes (no fileset DSL); each one matching nothing is a
  `jj.paths_unmatched` warning on the envelope. `context` absent = the effective
  `diff.color-words.context`; a struct because `flatc --dart` has no optional scalars. A malformed
  `diff.color-words.*` key (`context`, `max-inline-alternation`, `conflict`) is
  `jj.config_error`, also with an explicit `context`. `whitespace` =
  `-w` / `-b`, a value outside the enum `ffi.invalid_argument`. `summary` drops only the hunks.
- `interdiff` (Story 10.29) reads `from` / `to` as `jj interdiff` does: `from` rebased onto `to`'s
  parents in memory against `to`'s tree, no copy records (`jj op show --patch`'s per-commit diff
  of a rewritten commit). With `revision` alone (Story 10.29 closing run) it is `show_inter_diff`
  with no predecessors, `jj op show --patch`'s created commit: `revision` (exactly one commit)
  against its parent tree, no copy records (a rename is a removal plus an addition),
  `from_commit_id` absent. With `revision` and `from` / `to` it is `jj.invalid_input` "revision
  cannot be used with from or to"; with none of the three `jj.invalid_input` "at least one of
  `from` or `to` is required" — both before the snapshot.
- `Diff.description` (appended, Story 10.29 closing run): both inter-diff forms' description block,
  the CLI's `JJ-COMMIT-DESCRIPTION` pseudo-file — `from`'s description (`""` for a created commit)
  against the commit's, as a `FileDiff` with that path, kind `Modified`, no sections and no
  symbols, hunks under the call's `context` / `whitespace`. `paths` never filters it, `summary`
  keeps its hunks. Absent when the descriptions are equal and for `jj diff`'s forms.

Dart: `zanshinDiff` (`lib/src/ffi/diff.dart`, interior-NUL guard as `zanshinSelectTree`),
`DiffCommand`, `ZanshinWorker.diff`, `RepoHandle.diff({revision, from, to, paths, context,
whitespace, summary, interdiff})` → `Future<Diff>` (`Diff.description`).

## `DiffLines` payload (Story 10.43)

One file's unchanged lines in a left range, read on demand — `zanshin_jj::Repo::diff_lines`'s
`Vec<HunkLine>`. Built by `zanshin_ffi::diff::diff_lines_to_envelope(&[HunkLine], &CallReport)`
(infallible; the `CallReport` rides as on every envelope). Returned by `zanshin_diff_lines`
(below).

```
DiffLines { lines: [HunkLine] }
```

- `lines`: always written (empty, not absent), in file order, each a `Context` line with both
  numbers and its segments as the `Diff` payload carries them (at `-w` / `-b` a whitespace-only
  pair keeps the CLI's marks). Empty when the diff lists no such file, the file is binary or no
  unchanged line lies in the range.

Dart: `decodeDiffLinesEnvelopeInternal` (`lib/src/ffi/diff.dart`) → `List<HunkLine>`.

### `zanshin_diff_lines` (Story 10.43)

The lines a diff with less context hides: `zanshin_jj::Repo::diff_lines` behind the
handle-scoped request-buffer shape, answering the `DiffLines` payload above with the
precondition report (the call runs the pre-verb snapshot and writes no other operation). No
caching.

```
DiffLinesRequest { kind = DiffLines, revision, from, to, interdiff, path,
                   whitespace: DiffWhitespace, start: uint, end: uint }
```

- `revision` / `from` / `to` / `interdiff` read exactly as `DiffRequest`'s, refusals included
  (`revision` with `from` / `to`, and an interdiff with no side, are `jj.invalid_input` before the
  snapshot).
- The read is `Repo::diff` for `path` (a prefix filter, so the file is then picked by its exact
  path) with unlimited `--context`, so the file is one hunk; it keeps that hunk's `Context` lines
  whose left number − 1 lies in `start..end` (0-based, half-open). `path` is the file's
  repo-relative path in jj's internal form, a rename's TARGET (`FileDiff.path`); its left side is
  read at the source, as the diff reads it. An absent `path` is `jj.invalid_input` ("path is
  required", before the snapshot). A range past the file's end is clipped. `whitespace`
  = `-w` / `-b`, a value outside the enum `ffi.invalid_argument`.
- Errors otherwise as `zanshin_diff`'s: `jj.revset_parse_error`, `jj.revset_resolution_error`,
  `jj.config_error`, `jj.stale_working_copy`, `jj.jj_lib_error`.

Dart: `zanshinDiffLines` (`lib/src/ffi/diff.dart`, interior-NUL guard as `zanshinDiff`),
`DiffLinesCommand`, `RepoHandle.diffLines({revision, from, to, interdiff, path, whitespace,
start, end})` → `Future<List<HunkLine>>`.

`ShowEntry` also carries `parent_tree_labels` / `tree_labels` since Story 5.8 (always written; empty
= unlabeled, else one per id) — Dart `ShowEntry.parentTreeLabels` / `treeLabels`.
