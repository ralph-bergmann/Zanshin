// SPDX-License-Identifier: MIT

//! FFI wrappers for repository lifecycle operations.
//!
//! Each function is wrapped in `envelope::catch` so no panic crosses the C ABI.
//! All composite return values are `FlatBuffers` `Envelope` tokens (`*mut ZanshinBuf`).
//!
//! # Error codes
//! See `docs/rust-error-codes.md` for the full registry.

use core::ffi::c_char;
use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::thread::{self, JoinHandle};

use flatbuffers::{FlatBufferBuilder, VerifierOptions};
use tracing::debug;
use zanshin_jj::{
    convert_colocated, detect_repo, find_repo_root, Backend, ChangeId, CloneOptions, CreationOutcome, DetectError,
    FetchRefs, FetchRemotes, GitFetchArgs, GitFetchOutcome, InitOptions, MutateError, ObjectHash, Repo, RepoError,
    RepoKind, RepoRoot,
};

use crate::envelope::{
    catch, expect_request_kind, finish_envelope, invalid_request, map_precondition_err, missing_field,
    ok_absorb_result, ok_empty, ok_mutation_result, ok_repo_handle, precondition_envelope, reject_null_request,
    session_from_handle, CallReport, FfiErrorObj, FFI_INVALID_ARGUMENT, FFI_INVALID_HANDLE, JJ_ALREADY_JJ_REPO,
    JJ_BOOKMARK_EXISTS, JJ_BOOKMARK_TRACKED_REMOTE_EXISTS, JJ_CANCELLED, JJ_CHANGE_NOT_FOUND,
    JJ_CONCURRENT_WORKING_COPY, JJ_CONFIG_ERROR, JJ_CONFLICT_NOT_RESOLVABLE, JJ_CONVERT_FAILED,
    JJ_DESTINATION_NOT_EMPTY, JJ_DETECT_FAILED, JJ_GIT_REPO_EXISTS, JJ_GIT_WORKTREE_FAILED, JJ_IMMUTABLE,
    JJ_INVALID_INPUT, JJ_JJ_LIB_ERROR, JJ_NETWORK_ERROR, JJ_NOTHING_TO_REDO, JJ_NOTHING_TO_UNDO, JJ_NOT_A_GIT_REPO,
    JJ_NO_CONFLICTS, JJ_NO_WORKING_COPY, JJ_OPERATION_NOT_FOUND, JJ_PATH_NOT_FOUND, JJ_PATH_NOT_IGNORED,
    JJ_PUSH_COMMIT_REJECTED, JJ_PUSH_REF_REFUSED, JJ_REDO_CROSS_WORKSPACE, JJ_REMOTE_EXISTS,
    JJ_REMOTE_NONSTANDARD_CONFIG, JJ_REMOTE_NOT_FOUND, JJ_REPO_NOT_FOUND, JJ_REVSET_PARSE_ERROR,
    JJ_REVSET_RESOLUTION_ERROR, JJ_STALE_SELECTION, JJ_UNDO_CROSS_WORKSPACE, JJ_WORKSPACE_EXISTS, WATCHER_IO_ERROR,
};
use crate::envelope_generated::zanshin::ffi as fbs;
use crate::events;
use crate::ffi_strings::{cstr_to_string, vec_into_token, ZanshinBuf};
use crate::handle::{handle_drop, handle_from_raw, handle_into_raw};
use crate::watcher::{PendingEvents, Watcher, WatcherError};

// ── Error mapping ─────────────────────────────────────────────────────────────

/// Maps a [`RepoError`] onto the AR-P-4 taxonomy, carrying its CLI hints (Story 9.56).
pub(crate) fn map_repo_err(e: RepoError) -> FfiErrorObj {
    let hints = e.hints();
    FfiErrorObj {
        hints,
        ..map_repo_err_code(e)
    }
}

fn map_repo_err_code(e: RepoError) -> FfiErrorObj {
    match e {
        RepoError::PathNotFound { path } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_PATH_NOT_FOUND.to_owned(),
            context: Some(path.display().to_string()),
        },
        RepoError::NotARepo { path } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_REPO_NOT_FOUND.to_owned(),
            context: Some(path.display().to_string()),
        },
        RepoError::InitFailed { reason } | RepoError::CloneFailed { reason, .. } | RepoError::Backend(reason) => {
            FfiErrorObj {
                report: None,
                hints: Vec::new(),
                code: JJ_JJ_LIB_ERROR.to_owned(),
                context: Some(reason),
            }
        }
        // Story 9.20 closing run: the clone's `git` subprocess failed — the same
        // `jj.network_error` `zanshin_git_fetch` reports for the same jj-lib failure.
        RepoError::NetworkError { reason } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_NETWORK_ERROR.to_owned(),
            context: Some(reason),
        },
        // Story 9.52: the clone's cancel token was cancelled.
        RepoError::Cancelled => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_CANCELLED.to_owned(),
            context: Some("Cancelled".to_owned()),
        },
        RepoError::ConvertFailed { reason } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_CONVERT_FAILED.to_owned(),
            context: Some(reason),
        },
        RepoError::DestinationNotEmpty { path } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_DESTINATION_NOT_EMPTY.to_owned(),
            context: Some(path.display().to_string()),
        },
        RepoError::GitRepoExists { path } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_GIT_REPO_EXISTS.to_owned(),
            context: Some(path.display().to_string()),
        },
        RepoError::InvalidInput { reason, .. } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_INVALID_INPUT.to_owned(),
            context: Some(reason),
        },
        RepoError::AlreadyJjRepo { path } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_ALREADY_JJ_REPO.to_owned(),
            context: Some(path.display().to_string()),
        },
        RepoError::NotAGitRepo { path } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_NOT_A_GIT_REPO.to_owned(),
            context: Some(path.display().to_string()),
        },
        // Story 9.27: the effective config stack the workspace is opened/created with could
        // not be read — the same `jj.config_error` every read verb already reports.
        RepoError::Config { reason, .. } => FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_CONFIG_ERROR.to_owned(),
            context: Some(reason),
        },
    }
}

/// Map a [`MutateError`] (from the Story 6.1/6.2/6.4a mutation functions) to an
/// [`FfiErrorObj`]. `ChangeNotFound` reuses [`JJ_CHANGE_NOT_FOUND`] (same
/// not-found semantics as the read-side `change.rs`); `Backend` reuses
/// [`JJ_JJ_LIB_ERROR`] (same unclassified-jj-lib-failure semantics as every
/// other wrapper); `InvalidInput`/`NothingToUndo`/`RemoteNotFound`/`NetworkError`
/// are new codes introduced by Story 6.5, and `Immutable` (`jj.immutable`) by Story 9.1
/// (`docs/rust-error-codes.md`). `RevsetParseError`/`RevsetResolutionError` (Story 9.3,
/// raised by `zanshin_absorb`'s revset `into`) reuse [`JJ_REVSET_PARSE_ERROR`] /
/// [`JJ_REVSET_RESOLUTION_ERROR`] — the same two-stage taxonomy `graph.rs` already
/// reports under those codes. `Config` reuses [`JJ_CONFIG_ERROR`] — it is the same
/// malformed-config/bad-alias fault `log_defaults.rs` and `graph.rs` already report under
/// that code (Story 4.9), reached from the mutation side because the immutability guard
/// reads the repo's effective config. Story 9.5 adds three arms — `RemoteExists`
/// (`jj.remote_exists`) and `RemoteNonstandardConfig` (`jj.remote_nonstandard_config`) are
/// new codes, while `NotAGitRepo` reuses [`JJ_NOT_A_GIT_REPO`] with its meaning widened from
/// "this path" to "this workspace's backend" and therefore carries no `context`.
/// Story 9.8 adds two more new codes — `BookmarkExists` (`jj.bookmark_exists`) and
/// `BookmarkTrackedRemoteExists` (`jj.bookmark_tracked_remote_exists`) — kept apart for the
/// `jj.remote_exists` reason: the CLI prints a different hint for each because the remedies
/// differ, and collapsing them would throw that away.
///
/// `pub(crate)` since Story 9.5: `git.rs`'s six wrappers return the same [`MutateError`]
/// taxonomy, and a second mapper would be a second, desyncable spelling of one mapping.
/// `bookmark_ops.rs`'s two (Story 9.8) reuse it for the same reason, as do `file_ops.rs`'s two
/// (Story 9.22), whose three new variants map to the new `jj.concurrent_working_copy` and
/// `jj.path_not_ignored` and to the registered `jj.no_working_copy`. Story 9.23's
/// `zanshin_workspace_add` adds three: `jj.workspace_exists`, `jj.destination_not_empty` and
/// `jj.git_worktree_failed`. Story 9.20's `zanshin_git_push` adds `jj.push_ref_refused` and
/// `jj.push_commit_rejected`. Story 9.50's hunk selection adds `jj.stale_selection`, Story 9.17's
/// `resolve` `jj.no_conflicts` and `jj.conflict_not_resolvable`. Story 9.21's
/// operation verbs add `jj.nothing_to_redo` and `jj.redo_cross_workspace`, and map
/// `OperationNotFound` to the registered `jj.operation_not_found`.
pub(crate) fn map_mutate_err(e: MutateError) -> FfiErrorObj {
    let hints = e.hints();
    // The remote refusals' second `context` line: jj's message, the CLI's `Error: ` line.
    let message = e.to_string();
    let (code, context) = match e {
        MutateError::Precondition(e) => return map_precondition_err(e),
        MutateError::ChangeNotFound { id } => (JJ_CHANGE_NOT_FOUND, Some(id)),
        MutateError::InvalidInput { reason, .. } => (JJ_INVALID_INPUT, Some(reason)),
        MutateError::Immutable { commit_id, .. } => (JJ_IMMUTABLE, Some(commit_id)),
        MutateError::Config { reason, .. } => (JJ_CONFIG_ERROR, Some(reason)),
        MutateError::NothingToUndo => (JJ_NOTHING_TO_UNDO, None),
        MutateError::UndoCrossWorkspace { operation, workspace } => {
            (JJ_UNDO_CROSS_WORKSPACE, Some(format!("{operation}\n{workspace}")))
        }
        MutateError::NothingToRedo => (JJ_NOTHING_TO_REDO, Some("Nothing to redo".to_owned())),
        MutateError::RedoCrossWorkspace { operation, workspace } => {
            (JJ_REDO_CROSS_WORKSPACE, Some(format!("{operation}\n{workspace}")))
        }
        MutateError::OperationNotFound { reason } => (JJ_OPERATION_NOT_FOUND, Some(reason)),
        MutateError::RemoteNotFound { name } => (JJ_REMOTE_NOT_FOUND, Some(format!("{name}\n{message}"))),
        MutateError::NetworkError { reason } => (JJ_NETWORK_ERROR, Some(reason)),
        MutateError::Cancelled => (JJ_CANCELLED, Some("Cancelled".to_owned())),
        MutateError::RemoteExists { name } => (JJ_REMOTE_EXISTS, Some(format!("{name}\n{message}"))),
        MutateError::RemoteNonstandardConfig { name } => {
            (JJ_REMOTE_NONSTANDARD_CONFIG, Some(format!("{name}\n{message}")))
        }
        // No `context`: this variant names no path and no remote — the fault is the whole
        // workspace's backend, which the code already says.
        MutateError::NotAGitRepo => (JJ_NOT_A_GIT_REPO, None),
        MutateError::RevsetParseError { reason, .. } => (JJ_REVSET_PARSE_ERROR, Some(reason)),
        MutateError::RevsetResolutionError { reason, .. } => (JJ_REVSET_RESOLUTION_ERROR, Some(reason)),
        MutateError::BookmarkExists { name, .. } => (JJ_BOOKMARK_EXISTS, Some(name)),
        MutateError::BookmarkTrackedRemoteExists { name } => (JJ_BOOKMARK_TRACKED_REMOTE_EXISTS, Some(name)),
        MutateError::NoWorkingCopy => (JJ_NO_WORKING_COPY, None),
        MutateError::ConcurrentWorkingCopy => (JJ_CONCURRENT_WORKING_COPY, None),
        MutateError::PathsNotIgnored { paths } => (JJ_PATH_NOT_IGNORED, Some(paths.join("\n"))),
        MutateError::WorkspaceExists { name } => (JJ_WORKSPACE_EXISTS, Some(name)),
        MutateError::DestinationNotEmpty => (JJ_DESTINATION_NOT_EMPTY, None),
        MutateError::GitWorktree(reason) => (JJ_GIT_WORKTREE_FAILED, Some(reason)),
        MutateError::PushRefRefused { message, .. } => (JJ_PUSH_REF_REFUSED, Some(message)),
        MutateError::PushCommitRejected { message, .. } => (JJ_PUSH_COMMIT_REJECTED, Some(message)),
        MutateError::StaleSelection { reason } => (JJ_STALE_SELECTION, Some(reason)),
        MutateError::NoConflicts { message } => (JJ_NO_CONFLICTS, Some(message)),
        MutateError::ConflictNotResolvable { message } => (JJ_CONFLICT_NOT_RESOLVABLE, Some(message)),
        MutateError::Backend(reason) => (JJ_JJ_LIB_ERROR, Some(reason)),
    };
    FfiErrorObj {
        report: None,
        hints,
        code: code.to_owned(),
        context,
    }
}

// ── Request-buffer readers (ADR-0001 composite-input pattern) ────────────────
//
// `data`/`len` describe a caller-owned buffer Dart builds and owns/frees itself
// (`fbs.<Table>ObjectBuilder(...).toBytes()`); Rust only borrows it for the duration of
// the call — the same AR-P-5 inbound rule as `cstr_to_string`'s `CString`s, generalized
// to raw bytes.
//
// `flatbuffers::root_with_opts::<T>` works for any generated table `T`, not only
// `envelope.fbs`'s declared `root_type` — `root_as_envelope` is itself a thin wrapper
// over exactly this generic call (verified in `envelope_generated.rs`), so these
// request-only tables need no `root_type` change.
//
// WHY each reader builds its OWN byte slice and calls `root_with_opts` in its own scope
// instead of sharing a generic `read_request<T>() -> T::Inner` helper: a generated table
// is a BORROWING type, and `std::slice::from_raw_parts` produces an unbounded lifetime.
// A shared helper would have to name that lifetime as a free parameter, letting a caller
// infer `'static` and hold, say, a `RestoreRequest<'static>` after the Dart-owned buffer
// is freed. Keeping the slice a local binding and returning only OWNED structs makes that
// unrepresentable: the borrow provably cannot outlive the call. Only the null check and
// the two error shapes are shared — they live in `envelope.rs`, since `file.rs`'s readers
// need exactly the same two.

/// Parse a `ChangeIdList` request buffer's `change_ids` into an owned `Vec<ChangeId>` —
/// `zanshin_abandon`'s and `zanshin_parallelize`'s reader (Story 9.16); `insert_after` /
/// `insert_before` are ignored (only `zanshin_new_change` reads them, through
/// [`read_new_change_args`]).
///
/// `expected` is the caller's own [`fbs::RequestKind`]: this ONE table is read by THREE wrappers,
/// as `zanshin_new_change`'s `parents`, as `zanshin_abandon`'s `change_ids` and as
/// `zanshin_parallelize`'s revisions, so the tag is what keeps a mis-routed buffer from
/// abandoning the commits the caller named as parents.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `ChangeIdList` buffer, or its `kind`
///   is not `expected`.
pub(crate) fn read_change_id_list(
    data: *const u8,
    len: usize,
    expected: fbs::RequestKind,
) -> Result<Vec<ChangeId>, FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only (see the module comment above).
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let list = flatbuffers::root_with_opts::<fbs::ChangeIdList>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(list.kind(), expected)?;
    Ok(list
        .change_ids()
        .into_iter()
        .flatten()
        .map(|s| ChangeId(s.to_owned()))
        .collect())
}

/// Owned Rust form of a `NewChange`-tagged `ChangeIdList` (Story 9.48): the positional
/// `parents` (`change_ids`), `insert_after` and `insert_before`, or the positional `revsets`
/// (Story 10.44 closing run). An absent list is empty — the flag was not given.
struct NewChangeArgs {
    parents: Vec<ChangeId>,
    insert_after: Vec<ChangeId>,
    insert_before: Vec<ChangeId>,
    revsets: Vec<String>,
}

/// Parse a `NewChange`-tagged `ChangeIdList` request buffer into its four owned lists.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `ChangeIdList` buffer, its `kind`
///   is not `NewChange`, or `revsets` comes with any of the three id lists.
fn read_new_change_args(data: *const u8, len: usize) -> Result<NewChangeArgs, FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only (see the module comment above).
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let list = flatbuffers::root_with_opts::<fbs::ChangeIdList>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(list.kind(), fbs::RequestKind::NewChange)?;
    let ids = |v: Option<flatbuffers::Vector<'_, flatbuffers::ForwardsUOffset<&str>>>| -> Vec<ChangeId> {
        v.into_iter().flatten().map(|s| ChangeId(s.to_owned())).collect()
    };
    let args = NewChangeArgs {
        parents: ids(list.change_ids()),
        insert_after: ids(list.insert_after()),
        insert_before: ids(list.insert_before()),
        revsets: list.revsets().into_iter().flatten().map(str::to_owned).collect(),
    };
    let ids_given = !args.parents.is_empty() || !args.insert_after.is_empty() || !args.insert_before.is_empty();
    if !args.revsets.is_empty() && ids_given {
        return Err(FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: FFI_INVALID_ARGUMENT.to_owned(),
            context: Some("revsets cannot be combined with change_ids, insert_after or insert_before".to_owned()),
        });
    }
    Ok(args)
}

/// Owned Rust form of a `RestoreRequest` buffer (Story 9.3).
///
/// Every string is `Option`: ABSENT is the wire form of "the user did not supply it",
/// which is what lets `zanshin_jj::Repo::restore` apply the CLI's own `@` / parent-tree
/// defaults instead of a value this layer invented.
struct RestoreRequestOwned {
    from: Option<ChangeId>,
    into: Option<ChangeId>,
    changes_in: Option<ChangeId>,
    paths: Vec<String>,
    exact_paths: bool,
    restore_descendants: bool,
    /// The tree arm (`jj restore -i`): present selects `Repo::restore_tree`.
    tree: Option<zanshin_jj::TreeSelection>,
    /// The tree arm's `right`; absent is empty, which `zanshin_jj` refuses.
    right: Vec<String>,
}

/// Owned Rust form of an `AbsorbRequest` buffer (Story 9.3). `into` is a revset
/// EXPRESSION, not a change id — see the schema's own comment.
struct AbsorbRequestOwned {
    from: Option<ChangeId>,
    into: Option<String>,
    paths: Vec<String>,
}

/// Parse a `RestoreRequest` request buffer into an owned [`RestoreRequestOwned`].
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `RestoreRequest` buffer, or its `kind`
///   is not `Restore`.
/// - `jj.invalid_input` — `tree` together with a non-empty `paths`.
fn read_restore_request(data: *const u8, len: usize) -> Result<RestoreRequestOwned, FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only (see the module comment above).
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::RestoreRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::Restore)?;
    let paths: Vec<String> = req.paths().into_iter().flatten().map(ToOwned::to_owned).collect();
    let tree = req.tree().map(crate::select_tree::tree_selection);
    if tree.is_some() && !paths.is_empty() {
        return Err(FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_INVALID_INPUT.to_owned(),
            context: Some(
                "paths cannot be combined with a selected tree: the tree already holds the selection".to_owned(),
            ),
        });
    }
    Ok(RestoreRequestOwned {
        from: req.from().map(|s| ChangeId(s.to_owned())),
        // WHY the fully-qualified inherent call: the generated accessor is named after
        // the schema field `into`, which collides with the blanket `Into::into`; a bare
        // `req.into()` is ambiguous.
        into: fbs::RestoreRequest::into(&req).map(|s| ChangeId(s.to_owned())),
        changes_in: req.changes_in().map(|s| ChangeId(s.to_owned())),
        paths,
        exact_paths: req.exact_paths(),
        restore_descendants: req.restore_descendants(),
        tree,
        right: crate::select_tree::strings(req.right()),
    })
}

/// Parse an `AbsorbRequest` request buffer into an owned [`AbsorbRequestOwned`].
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `AbsorbRequest` buffer, or its `kind`
///   is not `Absorb`.
fn read_absorb_request(data: *const u8, len: usize) -> Result<AbsorbRequestOwned, FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only (see the module comment above).
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::AbsorbRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::Absorb)?;
    Ok(AbsorbRequestOwned {
        from: req.from().map(|s| ChangeId(s.to_owned())),
        // WHY the fully-qualified inherent call: see `read_restore_request`.
        into: fbs::AbsorbRequest::into(&req).map(ToOwned::to_owned),
        paths: req.paths().into_iter().flatten().map(ToOwned::to_owned).collect(),
    })
}

/// The CLI's two colocation flags as the verbs' tri-state: both set is the CLI's clap conflict.
fn colocation(colocate: bool, no_colocate: bool) -> Result<Option<bool>, FfiErrorObj> {
    match (colocate, no_colocate) {
        (true, true) => Err(FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: JJ_INVALID_INPUT.to_owned(),
            context: Some("colocate and no_colocate cannot be used together".to_owned()),
        }),
        (true, false) => Ok(Some(true)),
        (false, true) => Ok(Some(false)),
        (false, false) => Ok(None),
    }
}

/// The `--object-hash` flag: `Unspecified` = not given.
fn object_hash(value: fbs::ObjectHash) -> Result<Option<ObjectHash>, FfiErrorObj> {
    match value {
        fbs::ObjectHash::Unspecified => Ok(None),
        fbs::ObjectHash::Sha1 => Ok(Some(ObjectHash::Sha1)),
        fbs::ObjectHash::Sha256 => Ok(Some(ObjectHash::Sha256)),
        other => Err(FfiErrorObj {
            report: None,
            hints: Vec::new(),
            code: FFI_INVALID_ARGUMENT.to_owned(),
            context: Some(format!("unknown object_hash {other:?}")),
        }),
    }
}

/// Parse a `RepoInitRequest` buffer into owned [`InitOptions`] (Story 9.20).
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `RepoInitRequest`, its `kind` is not
///   `RepoInit`, or `backend` / `object_hash` is out of range.
/// - `jj.invalid_input` — `path` is absent, or both colocation flags are set.
fn read_init_request(data: *const u8, len: usize) -> Result<InitOptions, FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only (see the module comment above).
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::RepoInitRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::RepoInit)?;
    let path = req.path().ok_or_else(|| missing_field("path"))?;
    let backend = match req.backend() {
        fbs::InitBackend::Native => None,
        fbs::InitBackend::Git => Some(Backend::Git),
        other => {
            return Err(FfiErrorObj {
                report: None,
                hints: Vec::new(),
                code: FFI_INVALID_ARGUMENT.to_owned(),
                context: Some(format!("unknown backend {other:?}")),
            })
        }
    };
    Ok(InitOptions {
        path: path.into(),
        backend,
        colocate: colocation(req.colocate(), req.no_colocate())?,
        object_hash: object_hash(req.object_hash())?,
    })
}

/// Parse a `RepoCloneRequest` buffer into owned [`CloneOptions`] (Story 9.20) and its
/// `cancel_token` (Story 9.52, `0` = none). ABSENT `branches` / `tags` are the flags not given; a
/// present-empty one is a value.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `RepoCloneRequest`, its `kind` is not
///   `RepoClone`, or `object_hash` is out of range.
/// - `jj.invalid_input` — `source` or `destination` is absent, or both colocation flags are set.
fn read_clone_request(data: *const u8, len: usize) -> Result<(CloneOptions, u64), FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only (see the module comment above).
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::RepoCloneRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::RepoClone)?;
    let options = CloneOptions {
        source: req.source().ok_or_else(|| missing_field("source"))?.to_owned(),
        destination: req.destination().ok_or_else(|| missing_field("destination"))?.into(),
        remote_name: req.remote_name().map(ToOwned::to_owned),
        colocate: colocation(req.colocate(), req.no_colocate())?,
        depth: std::num::NonZeroU32::new(req.depth()),
        branches: crate::push::strings(req.branches()),
        tags: crate::push::strings(req.tags()),
        object_hash: object_hash(req.object_hash())?,
    };
    Ok((options, req.cancel_token()))
}

fn map_detect_err(e: &DetectError) -> FfiErrorObj {
    FfiErrorObj {
        report: None,
        hints: Vec::new(),
        code: JJ_DETECT_FAILED.to_owned(),
        context: Some(e.to_string()),
    }
}

fn repo_kind_to_fbs(k: RepoKind) -> fbs::RepoKind {
    match k {
        RepoKind::Jj => fbs::RepoKind::Jj,
        RepoKind::Git => fbs::RepoKind::Git,
        RepoKind::Neither => fbs::RepoKind::Neither,
        RepoKind::PathNotFound => fbs::RepoKind::PathNotFound,
    }
}

fn ok_repo_detect(kind: RepoKind, suggestion: Option<RepoRoot>) -> Vec<u8> {
    let mut b = FlatBufferBuilder::with_capacity(128);
    let (suggested_root_off, suggested_kind) = if let Some(root) = suggestion {
        let s = b.create_string(&root.root.to_string_lossy());
        (Some(s), repo_kind_to_fbs(root.kind))
    } else {
        (None, fbs::RepoKind::Jj)
    };
    let detect = fbs::RepoDetect::create(
        &mut b,
        &fbs::RepoDetectArgs {
            kind: repo_kind_to_fbs(kind),
            suggested_root: suggested_root_off,
            suggested_kind,
        },
    );
    finish_envelope(
        b,
        fbs::Payload::RepoDetect,
        Some(detect.as_union_value()),
        &crate::envelope::CallReport::default(),
    )
}

// ── RepoSession: warm loader + watcher owner (ADR-0002:34) ───────────────────

/// Handle to an open jj repository plus its filesystem-watcher subsystem.
///
/// ADR-0002:34 defines the repo handle as a warm `Workspace` loader **and**
/// the owner of the repo's op-heads watcher; this struct makes that literal.
/// All four handle-producing wrappers (open/init/clone/convert) construct one
/// via [`arm_session_with`]; the read wrappers borrow `.repo` — `status.rs`,
/// `change.rs`, `op_log.rs`, `bookmarks.rs`, `remotes.rs`, plus `file.rs`'s four
/// (Story 9.4), `commit_views.rs`'s three (Story 9.6) and `workspace.rs`'s two
/// (Story 9.7); the mutation wrappers borrow it mutably — `git.rs`'s six (Story 9.5) and
/// `bookmark_ops.rs`'s two (Story 9.8); `zanshin_repo_close`
/// tears it down via [`RepoSession::close`]. Wire handles stay `u64` — no ABI
/// change from this refactor.
pub(crate) struct RepoSession {
    pub(crate) repo: Repo,
    // `Option` so `close()` can `take()` each for teardown (AC 8). Both are
    // always `Some` for a session returned by `arm_session_with`.
    watcher: Option<Watcher>,
    dispatch: Option<JoinHandle<()>>,
    // The same process-unique, never-reused id returned to Dart as
    // `RepoHandle.session_id` (arm_session_with's NEXT_SESSION_ID counter).
    // Story 6.5's `zanshin_git_fetch` copies this out to correlate its
    // `Progress` events — the same mechanism `WatcherEvent` already uses.
    pub(crate) session_id: u64,
}

// WHY: a handle moves between OS threads — the worker's network scheduler hands it to a helper
// isolate for one call — so a session holding a field that is not `Send` must not compile.
const _: () = {
    const fn assert_send<T: Send>() {}
    assert_send::<RepoSession>();
};

impl RepoSession {
    /// Tear down the watcher and its dispatch thread, in that order:
    /// `Watcher::stop()` joins the debouncer thread first (`stop()` over bare
    /// drop precisely so this is synchronous), which closes the
    /// `PendingEvents` and lets the dispatch thread's `recv()` loop end once
    /// it took what was pending; joining it then blocks until that happens.
    /// After this returns, no Rust thread for this repo can invoke the event sink.
    fn close(&mut self) {
        if let Some(watcher) = self.watcher.take() {
            watcher.stop();
        }
        if let Some(dispatch) = self.dispatch.take() {
            let _ = dispatch.join();
        }
    }
}

fn map_watcher_err(e: &WatcherError) -> FfiErrorObj {
    FfiErrorObj {
        report: None,
        hints: Vec::new(),
        code: WATCHER_IO_ERROR.to_owned(),
        context: Some(e.to_string()),
    }
}

/// Spawn the per-session dispatch thread (AC 7).
///
/// Blocking `recv()` loop: it takes whatever the watcher has pending (one
/// [`WatcherEvent`] per kind), serialises each to a `FlatBuffers` `Envelope`
/// tagged with the session's process-unique `session_id` (the ABA-safe
/// correlation id — never the raw handle) and forwards it to the
/// process-global event sink. A kind that fires while the sink is busy waits
/// in its slot, so no kind is lost. Exits once the `Watcher` was
/// stopped/dropped and nothing is pending.
/// Panic-proof: no `unwrap`/`expect` in the loop body, so nothing can unwind
/// toward the `extern "C"` boundary.
fn spawn_dispatch_thread(session_id: u64, pending: Arc<PendingEvents>) -> std::io::Result<JoinHandle<()>> {
    // WHY thread::Builder instead of thread::spawn: bare `spawn` PANICS on OS
    // spawn failure — a panic source on an FFI-reachable path (forbidden); the
    // Builder returns the error so arm_session_with can map it to watcher.io_error
    // and reclaim the session instead of leaking it into catch_unwind.
    thread::Builder::new()
        .name("zanshin-event-dispatch".to_owned())
        .spawn(move || {
            while let Some(batch) = pending.recv() {
                for event in &batch {
                    events::dispatch(events::watcher_event_to_envelope(session_id, event));
                }
            }
        })
}

/// A process-unique event-correlation id (starts at 1; 0 is never issued).
///
/// WHY not the raw pointer: a close→reopen can reuse the freed session's allocation ADDRESS, so a
/// stale queued event could be misattributed to the NEW session (rawToId ABA, 3-6 review; fixed
/// 2026-07-04). A monotonic counter can never collide with a later session. A clone allocates its
/// id BEFORE it runs (Story 9.20), so its progress events carry the id its handle will get.
/// Network cancel tokens come from the same counter (Story 9.52), so a clone can use its token
/// as its session id.
fn next_session_id() -> u64 {
    static NEXT_SESSION_ID: AtomicU64 = AtomicU64::new(1);
    NEXT_SESSION_ID.fetch_add(1, Ordering::Relaxed)
}

/// Allocate a cancel token for one network call — `zanshin_git_fetch`, `zanshin_git_push`,
/// `zanshin_repo_clone` (Story 9.52) or `zanshin_git_remote_changes` (Story 9.24).
///
/// The token is a fresh id from the session-id space (never `0`, never reused, never a live
/// session's id), registered until the call it is passed to ends; `zanshin_network_cancel`
/// cancels it. A clone uses its token as the new session's id, so the caller can route the
/// clone's progress before the clone returns. The caller that allocated the token releases it
/// with `zanshin_network_release` once the call has ended, whatever the outcome: a call that
/// refused before it reached the verb, or a token never passed to a call, stays registered
/// until then.
///
/// Infallible: returns `0` (no token) only if the allocation panicked.
#[no_mangle]
pub extern "C" fn zanshin_network_token() -> u64 {
    std::panic::catch_unwind(|| {
        let token = next_session_id();
        zanshin_jj::cancel::register(token);
        token
    })
    .unwrap_or(0)
}

/// Cancel the network call running — or about to run — under `token` (Story 9.52).
///
/// The token's flag is set; the call refuses at its next checkpoint (`jj.cancelled` for a fetch,
/// clone or remote-change poll, `GitPushResult.failure.kind = Cancelled` for a push). While the call runs, the
/// call's `git` processes among this process's descendants — and their descendants, git's
/// helpers — get SIGTERM, and SIGKILL if still alive 2 s after the cancel. A process is the
/// call's when its environment carries `ZANSHIN_CANCEL_TOKEN=<token>`, or — when its environment
/// is hidden (Apple's platform binaries, e.g. `/usr/bin/git`) — when its arguments hold
/// `--git-dir <dir>` for the call's repository and exactly one live call watches that dir. A git
/// without a token on that dir (a concurrent `workspace add` worktree) is not told apart.
/// Idempotent; a finished, unknown or `0` token is a no-op. Callable from any thread.
///
/// Infallible and `catch_unwind`-wrapped, like `zanshin_log`.
#[no_mangle]
pub extern "C" fn zanshin_network_cancel(token: u64) {
    let _ = std::panic::catch_unwind(|| zanshin_jj::cancel::cancel(token));
}

/// Release a token from `zanshin_network_token` once the call it was passed to has ended.
///
/// Removes the token when it is still registered and no running call holds it — the call refused
/// before it reached the verb (a request the reader rejects), or the caller never made the call.
/// A call that reached its verb removed the token itself when it ended. Returns whether it
/// removed one; an attached (still running), unknown, already released or `0` token is left
/// alone (`false`). A cancel of a released token is a no-op. Callable from any thread.
///
/// Infallible and `catch_unwind`-wrapped, like `zanshin_network_cancel`; `false` if it panicked.
#[no_mangle]
pub extern "C" fn zanshin_network_release(token: u64) -> bool {
    std::panic::catch_unwind(|| zanshin_jj::cancel::release(token)).unwrap_or(false)
}

/// Construct a [`RepoSession`] for `repo`, arm its filesystem watcher, and spawn the per-session
/// dispatch thread — all before returning (AR-G-5: "watcher must start before the wrapper
/// returns").
///
/// Returns `(handle, session_id)` on success: the session's opaque `u64` handle plus
/// `session_id`, the process-unique id async events carry as their correlation id
/// ([`next_session_id`]). On watcher-arming failure the already-opened `repo` (and the
/// just-allocated session box) are dropped — no leak — and the caller returns a
/// `watcher.io_error` envelope with NO handle (OQ-1 strict-fail: a repo we can't watch does not
/// open).
///
/// The dispatch-thread spawner is injected.
///
/// The seam exists solely so the spawn-failure arm is unit-testable (OS
/// thread exhaustion cannot be forced in a test); production always goes
/// through [`spawn_dispatch_thread`].
fn arm_session_with(
    repo: Repo,
    session_id: u64,
    spawn: impl FnOnce(u64, Arc<PendingEvents>) -> std::io::Result<JoinHandle<()>>,
) -> Result<(u64, u64), FfiErrorObj> {
    let repo_path = repo.workspace_root().to_path_buf();
    let raw = handle_into_raw(RepoSession {
        repo,
        watcher: None,
        dispatch: None,
        session_id,
    });
    let (watcher, pending) = match Watcher::new(&repo_path) {
        Ok(pair) => pair,
        Err(e) => {
            // SAFETY: raw is the exact pointer handle_into_raw produced above
            // and has not been shared with any other code; reclaiming it here
            // is the sole owner's drop, so the just-opened repo is not leaked.
            unsafe { handle_drop::<RepoSession>(raw) };
            return Err(map_watcher_err(&e));
        }
    };
    let dispatch = match spawn(session_id, pending) {
        Ok(handle) => handle,
        Err(e) => {
            // Synchronous close (joins the debouncer thread) before reclaiming
            // the session — mirrors RepoSession::close's teardown ordering.
            watcher.stop();
            // SAFETY: as above — sole-owner reclaim; the just-opened repo is
            // not leaked (the epic's leak would otherwise hide in catch_unwind).
            unsafe { handle_drop::<RepoSession>(raw) };
            return Err(map_watcher_err(&WatcherError::Io(e)));
        }
    };
    // SAFETY: `raw` was produced by handle_into_raw above and its POINTEE is
    // exclusively owned by this function until the handle is returned: the
    // dispatch thread captured only the process-unique `session_id` — never
    // the address — and no other code has seen the handle yet, so these
    // writes cannot race a read.
    unsafe {
        (*raw).watcher = Some(watcher);
        (*raw).dispatch = Some(dispatch);
    }
    Ok((raw as u64, session_id))
}

/// The tail of every creation wrapper — init, clone, convert (Story 9.33) — and of open (Story
/// 9.37): arms the repo's session and stamps the call's report (its warnings, the conversion's
/// snapshot report, and what a failed init or conversion left on disk, Stories 9.57/9.58) onto
/// whichever envelope answers — the `RepoHandle` ok envelope, the refusal, or the
/// `watcher.io_error` of an arming that failed after the call succeeded.
fn creation_envelope(outcome: CreationOutcome) -> Result<Vec<u8>, FfiErrorObj> {
    creation_envelope_for(outcome, next_session_id())
}

/// [`creation_envelope`] with the session id already allocated — the clone's, whose progress
/// events carry it before the handle exists (Story 9.20).
fn creation_envelope_for(outcome: CreationOutcome, session_id: u64) -> Result<Vec<u8>, FfiErrorObj> {
    let report = CallReport {
        precondition: outcome.precondition,
        warnings: outcome.warnings,
        left_behind: outcome
            .left_behind
            .iter()
            .map(|path| path.to_string_lossy().into_owned())
            .collect(),
        revset: None,
    };
    let armed = outcome
        .result
        .map_err(map_repo_err)
        .and_then(|repo| arm_session_with(repo, session_id, spawn_dispatch_thread));
    match armed {
        Ok((handle, session_id)) => Ok(ok_repo_handle(
            handle,
            session_id,
            &outcome.trackable_remote_bookmarks,
            &report,
        )),
        Err(e) => Err(e.with_report(report)),
    }
}

// ── extern "C" functions ──────────────────────────────────────────────────────

/// Open an existing jj repository at `path`.
///
/// Returns a success `Envelope` whose payload is `RepoHandle { handle }` on success,
/// or an error `Envelope` on failure. The handle is an opaque integer the Dart caller
/// must pass back to `zanshin_repo_close` when done.
///
/// Opening plays a CLI command's start-up (Story 9.37): right after the workspace loader, the jj
/// CLI's secure-config fix-up runs for the repo, then the workspace layer (jj-lib's
/// `SecureConfig::maybe_load_config`) — a legacy `.jj/repo/config.toml` /
/// `.jj/workspace-config.toml` is migrated into `<config_dir>/jj/{repos,workspaces}/<id>/`, a
/// moved repo's metadata re-pointed, a copied repo's config forked, a missing secure directory
/// regenerated. Each notice is an `Envelope.warnings` entry (`jj.config_migrated`,
/// `jj.config_copied`, `jj.config_regenerated`) on WHICHEVER envelope answers — the `RepoHandle`
/// ok envelope, a refusal, or the `watcher.io_error` of an arming that failed after the open.
/// Opening runs no snapshot: no envelope carries `Envelope.precondition`.
///
/// # Errors
/// - `jj.path_not_found` — `path` does not exist on disk.
/// - `jj.repo_not_found` — `path` exists but is not a jj repo.
/// - `jj.config_error` — the workspace's effective jj config stack (the CLI's: system, user,
///   repo, workspace files and the `JJ_*` environment) cannot be read: a file that is
///   unreadable or not valid TOML, a malformed `config-id`, a wrong-typed value — or the
///   secure-config fix-up failed. `context` is the CLI's text (the key, or a read error's
///   path); a parse or wrong-typed value's file is in the "Check the config file" hint. Nothing
///   is opened.
/// - `ffi.null_pointer` — `path` is a null pointer.
/// - `ffi.utf8_error` — `path` contains invalid UTF-8.
/// - `watcher.io_error` — the filesystem watcher could not be armed. Arming is strict-fail:
///   no handle is returned rather than one for an unwatched repo. `open` leaves no residue.
///   Detail in `context`.
///
/// # Safety
/// `path` must be a valid, NUL-terminated C string or null (null is detected and
/// returned as `ffi.null_pointer`). The returned `*mut ZanshinBuf` is heap-allocated
/// and must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_repo_open(path: *const c_char) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_repo_open");
    // SAFETY: caller guarantees path is null or a valid NUL-terminated C string.
    let buf = catch(|| {
        let p = unsafe { cstr_to_string(path) }?;
        creation_envelope(Repo::open_with_report(Path::new(&p)))
    });
    vec_into_token(buf)
}

/// Create a new jj repository — the CLI's `jj git init` (Story 9.20), or a workspace on jj's
/// native backend.
///
/// The arguments cross as a `RepoInitRequest` `FlatBuffers` request buffer, one field per CLI
/// parameter: `path` (REQUIRED; created when missing, one level, for the Git backend), `backend`
/// (`Native` — Zanshin-only, the path must exist and no Git flag applies — or `Git`), `colocate` /
/// `no_colocate` (the CLI's two flags; neither = `git.colocate`), `object_hash` (`Unspecified` =
/// `git.object-hash`). Over an existing `.git/` a colocated init runs the CLI's External flow (the
/// steps `zanshin_repo_convert` runs; neither rolls back); `--no-colocate` there is refused.
///
/// Returns a `RepoHandle` envelope on success.
///
/// If the init fails, the disk is as `jj git init` leaves it (nothing is deleted beyond jj-lib's
/// own `.jj` removal when its creation itself fails), and the error envelope's
/// `FfiError.left_behind` names, outermost first, what this call created and left (Story 9.58):
/// the canonical destination when the call created it, then `<root>/.jj` when the call's jj-lib
/// creation succeeded, then — for a NEW colocated init — the `<root>/.git` jj-lib created (its
/// own cleanup removes only `.jj`) — each only while it still exists. A refusal that wrote
/// nothing (an existing workspace, `no_colocate` over `.git/`, a missing parent) carries none.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `RepoInitRequest`, its `kind` is not
///   `RepoInit`, or `backend` / `object_hash` is out of range.
/// - `jj.invalid_input` — `path` is absent, both colocation flags are set, or the native backend
///   is given a Git flag.
/// - `jj.jj_lib_error` — the destination cannot be created ("Failed to create workspace: …"),
///   the jj-lib creation failed, or the External flow's `trunk()` alias step cannot determine the
///   repo's secure config (the CLI's "Failed to determine the secure config for a repo" and its
///   causes); detail in `context`. After the destination step it may carry
///   `FfiError.left_behind` (see above).
/// - `jj.git_repo_exists` — `no_colocate` over a directory holding `.git/`; the path in `context`.
/// - `jj.already_jj_repo` — the destination is already a jj workspace.
/// - `jj.convert_failed` — a step of the External flow failed; once its `.jj` was created, that
///   `.jj` is in `FfiError.left_behind` (see above).
/// - `jj.config_error` — the jj config stack cannot be read (the user-level stack first, as the
///   CLI's start-up, then the stack resolved for the new workspace's paths), `git.colocate` /
///   `git.object-hash` is malformed, or the created workspace's own stack cannot when it is
///   re-opened. `context` is the CLI's text (the key, or a read error's path); a parse or
///   wrong-typed value's file is in the "Check the config file" hint. The External flow's
///   `trunk()` alias step maps a load fault here too (the CLI's mapping; not reachable, the file
///   is fresh). After the destination step it may carry
///   `FfiError.left_behind` (see above).
/// - `watcher.io_error` — the filesystem watcher could not be armed. Arming is strict-fail:
///   no handle is returned rather than one for an unwatched repo. It comes AFTER a successful
///   init: the repository on disk is complete, the envelope carries no `left_behind`, and the UI
///   can open it again (`zanshin_repo_open`); a retried init sees an existing repo. Detail in
///   `context`.
///
/// # Warnings
/// `Envelope.warnings` on the ok envelope and on every error envelope: first the start-up
/// check's `jj.config_deprecated` (one per deprecated key the CLI migrates, Story 9.9); then a
/// colocated init's start-up environment (the alias tables and `immutable_heads()` the CLI's
/// `for_workable_repo` loads), and the External flow's (as `zanshin_repo_convert`'s), whose
/// snapshot report is `Envelope.precondition`. The internal and native arms finish no
/// transaction: nothing beyond the start-up check's.
///
/// # Safety
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and owned/freed by
/// Dart (`fbs.RepoInitRequestObjectBuilder(...).toBytes()`); Rust only borrows it for the call.
/// The returned token must be freed via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_repo_init(data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_repo_init");
    let buf = catch(|| {
        let options = read_init_request(data, len)?;
        creation_envelope(Repo::init(&options))
    });
    vec_into_token(buf)
}

/// Clone a Git repository into a new jj workspace — the CLI's `jj git clone` (Story 9.20).
///
/// The arguments cross as a `RepoCloneRequest` `FlatBuffers` request buffer, one field per CLI
/// parameter: `source` and `destination` (both REQUIRED; the destination must be missing or an
/// empty directory and is created with its parents), `remote_name` (absent = `origin`),
/// `colocate` / `no_colocate`, `depth` (0 = the whole history), `branches` / `tags` (ABSENT = the
/// flag not given) and `object_hash`. The clone writes the CLI's three operations (`add git
/// remote`, `fetch from git remote into empty repo`, `check out git remote's branch`), each only
/// when it changed something, and the repo presets (`trunk()`, the fetch presets for `-b` / `-t`).
/// Tests use a `file://` local source — no network access is needed or allowed.
///
/// Progress is dispatched over the process-global event sink as `Progress` events with
/// `operation = "clone"`, tagged with the session id the new handle gets (allocated before the
/// clone runs), exactly like `zanshin_git_fetch`'s. With a live `cancel_token` (Story 9.52, a
/// token from `zanshin_network_token`) that id IS the token, so the caller can route the progress
/// before the clone returns; `zanshin_network_cancel` cancels the clone.
///
/// A failure inside the clone's clean-up scope (creating the workspace, adding the remote, the
/// fetch) removes `.jj` (and `.git` when colocated), then the destination iff the call created it;
/// a later failure (the presets, the checkout, the re-open) keeps the workspace — the CLI's scope.
///
/// Returns a `RepoHandle` envelope on success.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `RepoCloneRequest`, its `kind` is not
///   `RepoClone`, or `object_hash` is out of range.
/// - `jj.invalid_input` — `source` or `destination` is absent, both colocation flags are set, a
///   `branches` / `tags` pattern does not parse, or `remote_name` is refused at `add git remote`
///   (reserved `git`, a slash, a name Git rejects; jj-lib's reason in `context`).
/// - `jj.destination_not_empty` — the destination is a file or a non-empty directory; refused
///   before anything is created. The destination in `context`.
/// - `jj.network_error` — the fetch's or the default-branch query's `git` subprocess failed (an
///   unreachable source, an authentication failure, `git` not runnable); the git failure (jj-lib's
///   message with its cause) in `context`.
/// - `jj.cancelled` — `cancel_token` was cancelled (`zanshin_network_cancel`, Story 9.52) before
///   or after the fetch's git work, or git failed after the cancel killed it; inside the clean-up
///   scope, so what the clone created is removed. `context` is "Cancelled". Never without a token.
/// - `jj.jj_lib_error` — the destination cannot be created, or the creation, registering the
///   remote (e.g. an unparseable source URL), another fetch failure (e.g. rejected ref updates),
///   the import or the checkout failed; detail in `context`.
/// - `jj.config_error` — the effective jj config cannot be read, or a key the clone reads is
///   malformed (`git.colocate`, `git.object-hash`, the import options, `remotes.<name>.*`,
///   `git.track-default-bookmark-on-clone`), or the presets cannot be written. `context` names the
///   offending KEY or FILE PATH. Also when `revset-aliases."immutable_heads()"` does not resolve:
///   the first finish with changes (`add git remote <name>`) refuses as the CLI's `tx.finish`,
///   inside the clean-up scope, so what the clone created is removed; a refusal at a finish
///   outside that scope (the checkout's `check out git remote's branch`) keeps the workspace, as
///   the CLI's (Story 9.57 closing run). `context` names the unresolved symbol.
/// - `watcher.io_error` — the filesystem watcher could not be armed. Arming is strict-fail:
///   no handle is returned rather than one for an unwatched repo. It comes AFTER a successful
///   clone: the repository on disk is complete, the envelope carries no `left_behind`, and the UI
///   can open it again (`zanshin_repo_open`); a retried clone sees a non-empty destination.
///   Detail in `context`.
///
/// # Warnings
/// `Envelope.warnings` carries the clone's warnings on the ok envelope AND on every error
/// envelope, in the CLI's order: the start-up check's `jj.config_deprecated` (Story 9.9), the
/// start-up environment's (twice: before and after the remote is added), each finish's
/// (`jj.identity_missing` once per operation written, `jj.git_export_failed` colocated,
/// `jj.working_copy_immutable`, `jj.checkout_files_skipped`, `jj.unresolved_conflicts`),
/// `jj.clone_branches_unmatched` and `jj.git_import_failed` before the fetch's finish; on a
/// failure inside the clean-up scope, `jj.clone_cleanup_failed` last when the clean-up failed.
/// No `Envelope.precondition`.
///
/// # Safety
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and owned/freed by
/// Dart (`fbs.RepoCloneRequestObjectBuilder(...).toBytes()`); Rust only borrows it for the call.
/// The returned token must be freed via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_repo_clone(data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_repo_clone");
    let buf = catch(|| {
        let (options, cancel_token) = read_clone_request(data, len)?;
        let cancel = zanshin_jj::cancel::attach(cancel_token);
        // Story 9.52: a live token is the new session's id, so the caller can route the clone's
        // progress before it returns; an unknown or finished one could collide, so it is not.
        let session_id = if cancel.is_some() {
            cancel_token
        } else {
            next_session_id()
        };
        let progress = move |e: zanshin_jj::ProgressEvent| {
            events::dispatch(events::progress_to_envelope(
                session_id,
                &e.operation,
                e.progress,
                &e.message,
            ));
        };
        creation_envelope_for(Repo::clone(&options, &progress, cancel.as_ref()), session_id)
    });
    vec_into_token(buf)
}

/// Close an open repository and release its resources.
///
/// `handle` is the opaque integer returned by `zanshin_repo_open`, `zanshin_repo_init`,
/// or `zanshin_repo_clone`. After this call the handle is invalid; the Dart caller
/// must null its local copy.
///
/// Returns a no-payload success `Envelope` on success.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null).
///
/// # Safety
/// `handle` must be a value previously returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, or `zanshin_repo_clone` call that has not yet been closed.
/// Passing a freed non-zero handle is undefined behaviour; the Dart contract is to
/// null the local handle after `close`. There is no handle table in Rust (one isolate at a
/// time per handle: the worker, or a helper isolate its network scheduler hands the handle
/// to exclusively), but the Dart worker's `handleId` table removes the mapping on close, so
/// a stale handle never reaches Rust. The repo handle is a warm
/// loader, not a state cache — reads re-resolve to head (ADR-0002).
/// *(2026-09-30, Story 4.10: `zanshin_commit_contents` is a pinned read — it answers at
/// the caller-supplied operation and returns commit-intrinsic values only; see the ADR-0002
/// Addendum 2026-09-30. 2026-10-25, Story 9.25: so are `zanshin_revset_counts` and
/// `zanshin_find_changes`, which answer at the operation the shown topology was read at.)*
/// The returned token must be freed via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_repo_close(handle: u64) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_repo_close", handle);
    let buf = catch(|| {
        if handle == 0 {
            return Err(FfiErrorObj {
                report: None,
                hints: Vec::new(),
                code: FFI_INVALID_HANDLE.to_owned(),
                context: None,
            });
        }
        // SAFETY: handle is a non-zero value that originated from arm_session_with's
        // handle_into_raw in zanshin_repo_open/init/clone/convert (a Box<RepoSession>
        // leaked to Dart). One isolate at a time uses a handle: the worker, or the helper
        // isolate its network scheduler hands the handle to exclusively for one call (the
        // close queues behind that call), so nothing else touches it concurrently; the
        // session is `Send` (checked at compile time next to the struct). The Dart worker
        // removes the handleId mapping on close, and the explicit close + Dart Finalizer
        // backstop fire at most once, so a freed handle is not re-passed. `close()` stops
        // the watcher (joins the debouncer thread) and joins the dispatch thread before the
        // reclaimed `Box<RepoSession>` — and the repo it owns — is dropped.
        if let Some(session) = unsafe { handle_from_raw::<RepoSession>(handle as *mut RepoSession) } {
            session.close();
        }
        unsafe { handle_drop::<RepoSession>(handle as *mut RepoSession) };
        Ok(ok_empty())
    });
    vec_into_token(buf)
}

/// Classify the repository kind at `path`.
///
/// This call is never an error for "no repo found" — `Neither` and `PathNotFound`
/// are **normal results** carried in the success payload. Only a genuine I/O failure
/// (e.g. `EACCES`, `ENOTDIR`) while stat-ing the path returns an error envelope.
///
/// When the result is `Neither` or `PathNotFound` and a parent jj or Git repo exists,
/// `RepoDetect.suggested_root` and `RepoDetect.suggested_kind` are set so the UI can
/// offer the user a consent-gated "this folder is inside a {jj|Git} repo at <root>"
/// suggestion. The backend never auto-opens — the user decides. The enclosing-repo
/// walk stops at the `$HOME` ceiling, so a repo at or above `$HOME` is intentionally
/// not surfaced as a suggestion.
///
/// # Errors
/// - `jj.detect_failed` — an I/O error (e.g. `EACCES`, `ENOTDIR`) prevented classification.
/// - `ffi.null_pointer` — `path` is a null pointer.
/// - `ffi.utf8_error` — `path` contains invalid UTF-8.
///
/// # Safety
/// `path` must be a valid, NUL-terminated C string or null. The returned `*mut ZanshinBuf`
/// is heap-allocated and must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_repo_detect(path: *const c_char) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_repo_detect");
    // SAFETY: caller guarantees path is null or a valid NUL-terminated C string.
    let buf = catch(|| {
        let p = unsafe { cstr_to_string(path) }?;
        let kind = detect_repo(Path::new(&p)).map_err(|e| map_detect_err(&e))?;
        let suggestion = match kind {
            RepoKind::Neither | RepoKind::PathNotFound => {
                find_repo_root(Path::new(&p)).map_err(|e| map_detect_err(&e))?
            }
            RepoKind::Jj | RepoKind::Git => None,
        };
        Ok(ok_repo_detect(kind, suggestion))
    });
    vec_into_token(buf)
}

/// Convert a plain Git repository at `path` to a colocated jj workspace.
///
/// On success the repository is open and ready; the returned `RepoHandle` is
/// identical in semantics to the one returned by `zanshin_repo_open` / `_init` /
/// `_clone` and must be released via `zanshin_repo_close`.
///
/// No working-copy file is written or deleted: the conversion runs the same sequence as
/// `jj git init` over an existing `.git/` — `import git refs` (skipped when it changed
/// nothing), a `.jj/.gitignore` that hides the whole `.jj/` directory from the colocated Git
/// repo, then the CLI's own per-command snapshot under jj's Git import/export lock (Story
/// 9.26): `import git head` re-parents `@` onto the Git HEAD by resetting the working-copy
/// STATE only, and `snapshot working copy` records a dirty work tree into `@`. Finally, when
/// `refs/remotes/upstream/HEAD` or `refs/remotes/origin/HEAD` names a bookmark, it writes
/// `revset-aliases.'trunk()'` into the repo-level config file, which lives OUTSIDE `.jj/`
/// under `<config_dir>/jj/repos/`.
///
/// `.git/` is written only by the CLI's own colocated steps: jj exports back the refs it has
/// just imported and, when the snapshot recorded changes, resets the Git index to `@`'s
/// parent (HEAD itself stays where it was), so no user-visible ref and no HEAD is moved.
///
/// The conversion never touches the working copy or `.git/` beyond those steps. If it fails,
/// the disk is as `jj git init` leaves it (Story 9.57): nothing is deleted beyond jj-lib's own
/// `.jj` removal when the workspace creation itself fails, and the error envelope's
/// `FfiError.left_behind` names the canonical `<root>/.jj` when the call created it and it still
/// exists (a failed re-open included), so the UI can offer to delete it. Every other error writes
/// no `left_behind`. A failure after the `trunk()` alias step also leaves the secure-config
/// directory `<config_dir>/jj/repos/<config-id>/` it created, as the CLI does; it is not listed
/// in `left_behind`.
///
/// # Errors
/// - `jj.already_jj_repo` — the path already has a `.jj/` directory.
/// - `jj.not_a_git_repo` — the path has no `.git/` or does not exist.
/// - `jj.convert_failed` — a jj-lib, config-write or `detect_repo` I/O error during
///   conversion; detail in `context`, what it wrote in `FfiError.left_behind`.
/// - `jj.jj_lib_error` — the `trunk()` alias step cannot determine the repo's secure config (the
///   CLI's "Failed to determine the secure config for a repo" and its causes, in `context`); the
///   `.jj` it wrote is in `FfiError.left_behind`.
/// - `jj.config_error` — the jj config stack the workspace is created with cannot be read
///   (the user-level stack first, as the CLI's start-up, then the stack resolved for the new
///   workspace's paths; such a fault refuses before anything is written), a later config fault
///   (the start-up environment, e.g. a bad `immutable_heads()`; the refs step's import options;
///   the snapshot knobs — these leave `.jj/` as the CLI does and name it in
///   `FfiError.left_behind`), or the converted workspace's own stack cannot when it is opened.
///   `context` is the CLI's text (the key, or a read error's path); a parse or wrong-typed
///   value's file is in the "Check the config file" hint.
/// - `ffi.null_pointer` — `path` is a null pointer.
/// - `ffi.utf8_error` — `path` contains invalid UTF-8.
/// - `watcher.io_error` — the filesystem watcher could not be armed. Arming is strict-fail:
///   no handle is returned rather than one for an unwatched repo. It comes AFTER a successful
///   conversion: the repository on disk is complete, the envelope carries no `left_behind`, and
///   the UI can open it again (`zanshin_repo_open`); a retried conversion sees an existing jj
///   repo. Detail in `context`.
///
/// # Warnings
/// Both envelopes — ok AND error — carry the conversion's report (Story 9.33):
/// `Envelope.precondition` is the report of the CLI's implicit snapshot the conversion runs,
/// present iff that snapshot started (PARTIAL when it failed; the state it describes stays on
/// disk). `Envelope.warnings` holds, in the CLI's order: the start-up check's
/// `jj.config_deprecated` (Story 9.9); `jj.git_import_failed` / `jj.git_export_failed` from the
/// refs step; the config-load warnings (`jj.config_alias_invalid`, `jj.config_alias_redefined`,
/// `jj.revset_diagnostic`); the snapshot's own (as every verb's precondition reports them — an
/// unreadable ref a second time); then, when the snapshot succeeded, `jj.snapshot_files_refused` /
/// `jj.snapshot_paths_not_utf8`. The refs step and the snapshot's head import commit without a
/// finish, as in the CLI, so an empty identity (`jj.identity_missing`) is warned only when the
/// snapshot's own refs import finishes a change.
///
/// # Safety
/// `path` must be a valid, NUL-terminated C string or null. The returned `*mut ZanshinBuf`
/// is heap-allocated and must be freed exactly once via `zanshin_buffer_free_token`.
/// The handle inside the success payload is closed via `zanshin_repo_close` (no
/// `_convert`-specific destructor).
#[no_mangle]
pub unsafe extern "C" fn zanshin_repo_convert(path: *const c_char) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_repo_convert");
    // SAFETY: caller guarantees path is null or a valid NUL-terminated C string.
    let buf = catch(|| {
        let p = unsafe { cstr_to_string(path) }?;
        creation_envelope(convert_colocated(Path::new(&p)))
    });
    vec_into_token(buf)
}

// ── Mutation wrappers (Story 6.5) ────────────────────────────────────────────

/// Rewrite `change_id`'s description to `description` in the repo referenced by `handle`.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success. The unchanged
/// text writes no operation and `new_op_id` is the head the verb started from (Story 9.40).
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `change_id` or `description` is a null pointer.
/// - `ffi.utf8_error` — `change_id` or `description` is not valid UTF-8.
/// - `jj.change_not_found` — `change_id` is malformed, absent, or only-hidden.
/// - `jj.revset_resolution_error` — `change_id` is an ambiguous change-id prefix or a divergent change (the CLI's
///   hints in `hints`), or `revsets.short-prefixes` fails to resolve.
/// - `jj.invalid_input` — `change_id` resolves to the root commit.
/// - `jj.immutable` — `change_id` resolves to a non-root commit inside the repo's
///   effective immutable set; the offending hex commit id in `context`.
/// - `jj.config_error` — the repo's jj config, or its
///   `revset-aliases."immutable_heads()"`, could not be read/parsed/resolved, so the
///   immutable set is unknown; detail in `context`.
///   Or (Story 9.51) a non-empty `templates.commit_trailers` (parsed whatever the description)
///   does not parse or renders no valid trailer block, or `[template-aliases]` /
///   `revsets.short-prefixes` is broken (that start-up refusal applies to every verb that
///   builds the start-up environment, not only the template verbs — 9.51's closing run) — the CLI's text ("Failed to parse template: …" with its cause lines, "Trailers should be valid utf-8", jj-lib's trailer-parse text) in `context`, nothing written.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `change_id` and `description` must each be a NUL-terminated UTF-8 C string owned
/// by the caller (Dart allocates via `toNativeUtf8()` and frees with `calloc.free()`
/// after this call returns — AR-P-5 inbound rule). Rust only borrows them for the
/// duration of the call; they are never freed on the Rust side.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_describe(
    handle: u64,
    change_id: *const c_char,
    description: *const c_char,
) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_describe", handle);
    let buf = catch(|| {
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        // SAFETY: both are caller-owned NUL-terminated C strings (Dart allocates + frees).
        let id = unsafe { cstr_to_string(change_id) }?;
        let desc = unsafe { cstr_to_string(description) }?;
        let result = session.repo.describe(ChangeId(id), &desc);
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Create a new, empty change in the repo referenced by `handle` and switch the working copy
/// to it — the CLI's `jj new <parents>`, `jj new -A <insert_after>` and
/// `jj new -B <insert_before>` (Story 9.48).
///
/// The request is a `ChangeIdList` `FlatBuffers` buffer (ADR-0001 composite-input pattern),
/// tagged `NewChange`: `change_ids` are the positional `parents`, `insert_after` /
/// `insert_before` the `-A` / `-B` targets. An absent or empty list means the flag was not
/// given. Each list resolves in order with duplicates dropped (`[c, c]` is one parent).
///
/// - `parents` only: the new change sits on them (a merge commit for two or more); nothing is
///   rebased. With exactly one parent, the bookmarks `experimental-advance-branches` selects move
///   from that parent's parents to the parent, as the CLI's `jj new` does.
/// - `insert_after` / `insert_before`: the new change goes between the `-A` targets and their
///   children (`-A`), the `-B` targets' parents and the targets (`-B`), or the two lists
///   (both); those children are rebased onto it, keeping their other parents. No bookmark
///   advances.
/// - `revsets` (Story 10.44 closing run): the CLI's `jj new <REVSETS>` — each entry is revset
///   text (a bookmark, a tag, `name@remote`) parsed and resolved in order like the CLI's
///   positional revisions; their commits are the parents, as for `parents` above. A bookmark on
///   one commit of a divergent change resolves to that commit; a conflicted ref refuses. It must
///   come alone, without any of the three id lists.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success:
/// `new_change_ids` = `[the new change]`, which is also the new `@`.
///
/// # Errors
/// Every `jj.*` refusal below writes nothing.
///
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `ChangeIdList` buffer, or its `kind`
///   is not `NewChange`. The two wrappers that read this ONE table carry different kinds, so an
///   `Abandon`-tagged buffer is refused here rather than treated as `parents`. Or `revsets`
///   comes with any of the three id lists (refused while the buffer is read).
/// - `jj.invalid_input` — `parents` combined with `insert_after` / `insert_before`, or all four
///   lists empty (both before the snapshot: nothing written, no `precondition`); `revsets` that
///   name no commit ("No revisions found to use as parent"); (Git backend) two or more parents — positional, or computed by `-A`/`-B` —
///   including the root commit, refused before anything is written, after the description
///   template is parsed (as the CLI's backend write refuses it), with the Git backend's own text
///   ("The Git backend does not support creating merge commits with the root commit as one of the
///   parents.") — Story 9.31; the drop/card rows still preview it; (`-A`/`-B`) the location would create a loop (`Refusing to create
///   a loop: commit <12 hex> would be both an ancestor and a descendant of the new commit`) —
///   Story 9.48; or (one parent) an `experimental-advance-branches` pattern does not parse
///   (Story 9.49 closing run).
/// - `jj.change_not_found` — an id in any list is malformed, absent, or only-hidden.
/// - `jj.revset_parse_error` — an entry of `revsets` does not parse (jj's hints in `hints`).
/// - `jj.revset_resolution_error` — an id is an ambiguous change-id prefix or a divergent change (the CLI's hints
///   in `hints`), or `revsets.short-prefixes` fails to resolve; or a symbol in `revsets` does not
///   resolve — an unknown name, a conflicted ref, a divergent change id.
/// - `jj.immutable` — (`-A`/`-B`) a commit to rebase is inside the repo's effective immutable
///   set; the first offender's hex commit id in `context` (Story 9.48).
/// - `jj.config_error` — the repo's effective jj config stack changed under the open handle and no
///   longer reads (Story 9.27 — the pre-verb settings refresh); nothing is written. Or the
///   pre-verb snapshot (Story 9.26) found a value it reads wrongly typed (the key in
///   `context`): operations it committed before the fault stay, as in the CLI (colocated:
///   `import git head`), and the partial `precondition` says which. Or (one parent) an
///   `experimental-advance-branches` key is not a list of strings (Story 9.49 closing run), or
///   (`-A`/`-B`) the `revset-aliases."immutable_heads()"` alias does not resolve (Story 9.48);
///   nothing is written. Or (Story 9.51) a non-empty `templates.new_description` — or, for a
///   non-empty description, `templates.commit_trailers` — does not parse or render; the CLI's text ("Failed to parse template: …" with its cause lines, "Trailers should be valid utf-8", jj-lib's trailer-parse text) in `context`, nothing written.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and
/// owned/freed by Dart (`fbs.ChangeIdListObjectBuilder(...).toBytes()`); Rust only
/// borrows it for the duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_new_change(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_new_change", handle);
    let buf = catch(|| {
        let args = read_new_change_args(data, len)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = if args.revsets.is_empty() {
            session
                .repo
                .new_change(&args.parents, &args.insert_after, &args.insert_before)
        } else {
            session.repo.new_change_on(&args.revsets)
        };
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Switch the working copy to `change_id` without creating a new commit, in the repo
/// referenced by `handle`.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success. Editing
/// the commit that already is `@` writes no operation and `new_op_id` is the pre-call head (the
/// CLI's "Already editing that commit."); an immutable `@` still refuses.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `change_id` is a null pointer.
/// - `ffi.utf8_error` — `change_id` is not valid UTF-8.
/// - `jj.change_not_found` — `change_id` is malformed, absent, or only-hidden.
/// - `jj.revset_resolution_error` — `change_id` is an ambiguous change-id prefix or a divergent change (the CLI's
///   hints in `hints`), or `revsets.short-prefixes` fails to resolve.
/// - `jj.immutable` — `change_id` resolves to a commit inside the repo's effective
///   immutable set; the offending hex commit id in `context`. Unlike `zanshin_describe`
///   and `zanshin_abandon`, this wrapper has no separate root-commit guard, so editing the
///   ROOT commit reports this code too (which is what the jj CLI reports for it).
/// - `jj.config_error` — the repo's jj config, or its
///   `revset-aliases."immutable_heads()"`, could not be read/parsed/resolved, so the
///   immutable set is unknown; detail in `context`.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `change_id` must be a NUL-terminated UTF-8 C string owned by the caller (Dart
/// allocates via `toNativeUtf8()` and frees with `calloc.free()` after this call
/// returns — AR-P-5 inbound rule). Rust only borrows it for the duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_edit(handle: u64, change_id: *const c_char) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_edit", handle);
    let buf = catch(|| {
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        // SAFETY: change_id is a caller-owned NUL-terminated C string (Dart allocates + frees).
        let id = unsafe { cstr_to_string(change_id) }?;
        let result = session.repo.edit(ChangeId(id));
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Abandon `change_ids` in the repo referenced by `handle`, rebasing descendants onto
/// their parents and deleting any bookmarks that pointed only at the abandoned commits.
///
/// `change_ids` crosses as a `ChangeIdList` `FlatBuffers` request buffer (ADR-0001
/// composite-input pattern), not `args_json` and not a raw C-string array.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success.
/// If `@` itself is among `change_ids`, jj-lib creates a fresh empty commit at the
/// (merged) parent(s) and repoints the working copy at it automatically — its change
/// id is reported in `MutationResult.new_change_ids`. A target that is already hidden is
/// skipped and counted in `MutationResult.skipped_hidden`; when every target is hidden, no
/// operation is written (`committed` is `false`).
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `ChangeIdList` buffer, or its `kind`
///   is not `Abandon`. The two wrappers that read this ONE table carry different kinds, so a
///   `NewChange`-tagged buffer is refused here rather than abandoning the commits the caller
///   named as parents.
/// - `jj.invalid_input` — the parsed `change_ids` list is empty, or resolves the root commit.
/// - `jj.change_not_found` — a target id is malformed, absent, or only-hidden.
/// - `jj.revset_resolution_error` — a target id is an ambiguous change-id prefix or a divergent change (the CLI's
///   hints in `hints`), or `revsets.short-prefixes` fails to resolve.
/// - `jj.immutable` — a target resolves to a non-root commit inside the repo's effective
///   immutable set; the hex commit id of the FIRST such target in `context`.
/// - `jj.config_error` — the repo's jj config, or its
///   `revset-aliases."immutable_heads()"`, could not be read/parsed/resolved, so the
///   immutable set is unknown; detail in `context`.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and
/// owned/freed by Dart (`fbs.ChangeIdListObjectBuilder(...).toBytes()`); Rust only
/// borrows it for the duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_abandon(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_abandon", handle);
    let buf = catch(|| {
        let change_ids = read_change_id_list(data, len, fbs::RequestKind::Abandon)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = session.repo.abandon(&change_ids);
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Undo the last operation of the repo referenced by `handle` — the CLI's `jj undo` @ v0.46.0
/// with its undo stack (Story 9.39): calling this twice in a row goes further back instead of
/// redoing the first `undo`. `allow_cross_workspace` is the CLI's `--allow-cross-workspace`
/// (`false` is the CLI's default): without it, an operation performed in another workspace is
/// not undone.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success; undoing a
/// push or a workspace removal warns (`jj.undo_push_operation`, `jj.undo_workspace_removal`). An
/// equal restored view writes no operation and `new_op_id` is the head the verb started from
/// (Story 9.40).
/// A restored view without this workspace's working-copy commit (undo to the root view) leaves
/// `working_copy_change_id` ABSENT and warns `jj.workspace_no_longer_exists`.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `jj.undo_cross_workspace` — the operation to undo was performed in another workspace and
///   `allow_cross_workspace` is false; `"<operation>\n<workspace>"` in `context`, nothing is
///   written.
/// - `jj.nothing_to_undo` — the operation to undo IS the op-store root (no parent to
///   restore to).
/// - `jj.invalid_input` — the operation to undo has more than one parent (a
///   divergent-write merge op).
/// - `jj.config_error` — the repo's effective jj config stack changed under the open handle and no
///   longer reads (Story 9.27 — the pre-verb settings refresh); nothing is written. Or the
///   pre-verb snapshot (Story 9.26) found a value it reads wrongly typed (the key in
///   `context`): operations it committed before the fault stay, as in the CLI (colocated:
///   `import git head`), and the partial `precondition` says which.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_undo(handle: u64, allow_cross_workspace: bool) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_undo", handle, allow_cross_workspace);
    let buf = catch(|| {
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = session.repo.undo(allow_cross_workspace);
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Redo the most recently undone operation of the repo referenced by `handle` — the CLI's
/// `jj redo` @ v0.46.0 (Story 9.21), `zanshin_undo`'s counterpart: calling `zanshin_undo` /
/// `zanshin_redo` repeatedly acts like a text editor's undo / redo, and a stack the CLI started is
/// continued. `allow_cross_workspace` is the CLI's `--allow-cross-workspace` (`false` is its
/// default): without it, an undo performed in another workspace is not redone.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success, the
/// operation described `redo: restore to operation <hex>`. A restored view equal to the current
/// one writes no operation and `new_op_id` is the head the verb started from (Story 9.40).
/// A restored view without this workspace's working-copy commit leaves `working_copy_change_id`
/// ABSENT and warns `jj.workspace_no_longer_exists`.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `jj.nothing_to_redo` — the head is no undo operation (nor a redo of one); "Nothing to redo"
///   in `context`, nothing is written.
/// - `jj.redo_cross_workspace` — the undo operation was performed in another workspace and
///   `allow_cross_workspace` is false; `"<operation>\n<workspace>"` in `context`, the CLI's hint
///   in `hints`, nothing is written.
/// - `jj.config_error` — the effective config no longer reads (Story 9.27), the pre-verb snapshot
///   found a value wrongly typed, or the finish's immutable set does not resolve.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26).
/// - `jj.jj_lib_error` — a redo/undo description names no valid operation id, the undo operation
///   has more than one parent, or another jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_redo(handle: u64, allow_cross_workspace: bool) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_redo", handle, allow_cross_workspace);
    let buf = catch(|| {
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = session.repo.redo(allow_cross_workspace);
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Parse a `GitFetchRequest` buffer into owned [`GitFetchArgs`] and its `cancel_token` (Story
/// 9.52, `0` = none). `Named` reads `remotes` and `Patterns` reads `branches` / `tags` (an absent
/// list is empty); the other modes ignore them.
///
/// # Errors
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `GitFetchRequest`, its `kind` is not
///   `GitFetch`, or a mode is a value this build does not know.
fn read_fetch_request(data: *const u8, len: usize) -> Result<(GitFetchArgs, u64), FfiErrorObj> {
    reject_null_request(data)?;
    // SAFETY: caller-owned, borrowed for this call only — only OWNED values leave this function.
    let bytes = unsafe { std::slice::from_raw_parts(data, len) };
    let req = flatbuffers::root_with_opts::<fbs::GitFetchRequest>(&VerifierOptions::default(), bytes)
        .map_err(|e| invalid_request(&e))?;
    expect_request_kind(req.kind(), fbs::RequestKind::GitFetch)?;
    let list = |v| crate::push::strings(v).unwrap_or_default();
    let unknown = |field: &str| FfiErrorObj {
        report: None,
        hints: Vec::new(),
        code: FFI_INVALID_ARGUMENT.to_owned(),
        context: Some(format!("GitFetchRequest.{field} is not a known value")),
    };
    let remotes = match req.remotes_mode() {
        fbs::FetchRemotesMode::Default => FetchRemotes::Default,
        fbs::FetchRemotesMode::Named => FetchRemotes::Named(list(req.remotes())),
        fbs::FetchRemotesMode::All => FetchRemotes::All,
        _ => return Err(unknown("remotes_mode")),
    };
    let refs = match req.refs_mode() {
        fbs::FetchRefsMode::Default => FetchRefs::Default,
        fbs::FetchRefsMode::Patterns => FetchRefs::Patterns {
            branches: list(req.branches()),
            tags: list(req.tags()),
        },
        fbs::FetchRefsMode::Tracked => FetchRefs::Tracked,
        _ => return Err(unknown("refs_mode")),
    };
    Ok((GitFetchArgs { remotes, refs }, req.cancel_token()))
}

/// Build a success `Envelope` with a `GitFetchResult` payload (Story 9.30).
fn ok_git_fetch_result(outcome: &GitFetchOutcome, report: &CallReport) -> Vec<u8> {
    let mut b = FlatBufferBuilder::with_capacity(512);
    let mutation = crate::envelope::build_mutation_result(&mut b, &outcome.mutation);
    let mut strings = |items: &[String]| {
        let offsets: Vec<_> = items.iter().map(|item| b.create_string(item)).collect();
        b.create_vector(&offsets)
    };
    let remotes = strings(&outcome.remotes);
    let hints = strings(&outcome.hints);
    let failed_ref_names = strings(&outcome.failed_ref_names);
    let changed_bookmarks = crate::git::build_ref_updates(&mut b, &outcome.changed_bookmarks);
    let changed_tags = crate::git::build_ref_updates(&mut b, &outcome.changed_tags);
    let result = fbs::GitFetchResult::create(
        &mut b,
        &fbs::GitFetchResultArgs {
            mutation: Some(mutation),
            remotes: Some(remotes),
            hints: Some(hints),
            failed_ref_names: Some(failed_ref_names),
            changed_bookmarks: Some(changed_bookmarks),
            changed_tags: Some(changed_tags),
            num_rewritten: outcome.num_rewritten,
        },
    );
    finish_envelope(b, fbs::Payload::GitFetchResult, Some(result.as_union_value()), report)
}

/// Fetch from git remotes and import the fetched refs, in the repo referenced by `handle` — the
/// CLI's `jj git fetch` (Story 9.30), every parameter passed through.
///
/// The arguments cross as a `GitFetchRequest` `FlatBuffers` request buffer: `remotes_mode`
/// (`Default` = `git.fetch`, else the only remote, else `origin`; `Named` = the `remotes`
/// patterns; `All` = every remote), `refs_mode` (`Default` = each remote's
/// `remotes.<name>.fetch-bookmarks`/`fetch-tags`, else its Git refspecs and every tag;
/// `Patterns` = the `branches` / `tags` patterns, an empty list fetching none of that kind;
/// `Tracked` = the tracked bookmarks and tags) and `cancel_token`. The working copy is
/// snapshotted first (Story 9.26); then ONE transaction fetches remote by remote, imports once,
/// and writes `fetch from git remote(s) <names joined by ", ">` — only when something changed;
/// otherwise no operation is written and `new_op_id` is the pre-call head (Story 9.40).
/// Never moves `@` unless the import abandoned it.
///
/// Progress is dispatched over the SAME process-global event sink `WatcherEvent`
/// already uses (Story 3.6), tagged with the session's `session_id` and `operation = "fetch"` —
/// there is no separate per-op registry; the caller correlates by `session_id`, exactly like a
/// `WatcherEvent`.
///
/// `cancel_token` (Story 9.52) is `0` (not cancellable) or a token from
/// `zanshin_network_token`; `zanshin_network_cancel` cancels the fetch, and the token ends with
/// this call.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `GitFetchResult` payload on success: the
/// `MutationResult` (its `abandoned_change_ids` are the commits the import abandoned because
/// they became unreachable in git — what `git.abandon-unreachable-commits` governs; its
/// `new_change_ids` always empty), the remotes fetched from, the CLI's hints ("Fetching from the
/// only existing remote: <name>"), the refs the import could not read, the remote bookmarks and
/// tags the import changed (`GitRefUpdate`s, as `zanshin_git_import` reports them) and how many
/// commits it rewrote. Warnings:
/// `jj.fetch_remotes_unmatched`, `jj.fetch_refspec_ignored`, `jj.git_import_failed`,
/// `jj.fetch_branches_unmatched`, then the finish's.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `GitFetchRequest` buffer, its `kind` is
///   not `GitFetch`, or a mode is unknown.
/// - `jj.invalid_input` — no remote matched ("No git remotes to fetch from", after the
///   `jj.fetch_remotes_unmatched` warning; nothing is written), a name pattern does not parse
///   (a `Named` remote pattern is parsed before the backend is checked, so it precedes
///   `jj.not_a_git_repo`), a pattern cannot become a refspec (an `Expression` one with the CLI's
///   pattern hint in `hints`), a matched remote's name is one jj cannot use (e.g. a Git remote
///   named `git`; the CLI's ``Run `jj git remote rename` to give a different name.`` in `hints`),
///   or Git rejected a ref update ("Failed to update refs: …"); the CLI's text in `context`. No
///   operation is written.
/// - `jj.not_a_git_repo` — the OPEN WORKSPACE has no git backend at all, so `git fetch`
///   cannot run. Carries NO `context` — there is no path to name. Identical to what the
///   six `zanshin_git_remote_*`/`_import`/`_export` wrappers report for that condition.
/// - `jj.config_error` — the repo's effective config could not be read; the git.fetch setting is
///   neither a string nor a list (read only in `Default` remotes mode, before the backend is
///   checked — so it precedes `jj.not_a_git_repo`); a `remotes.<name>` entry or its
///   `fetch-bookmarks`/`fetch-tags` is malformed (the CLI's ``Invalid `remotes.<name>.<field>`:
///   …``); or
///   `git.abandon-unreachable-commits`/`git.record-synthetic-predecessors` has a non-boolean
///   value — all read per call rather than hardcoded.
/// - `jj.remote_not_found` — a matched remote vanished before its fetch (jj-lib's
///   `NoSuchRemote`); a name that matches nothing is `jj.invalid_input` above.
/// - `jj.network_error` — the underlying `git` subprocess failed; detail in `context`.
/// - `jj.cancelled` — `cancel_token` was cancelled (`zanshin_network_cancel`, Story 9.52) before
///   a remote's git work, after the last one but before the import, or git failed after the
///   cancel killed it; no operation is committed. `context` is "Cancelled". Never without a token.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — any other underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and owned/freed by
/// Dart (`fbs.GitFetchRequestObjectBuilder(...).toBytes()`); Rust only borrows it for the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_git_fetch(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_git_fetch", handle);
    let buf = catch(|| {
        let (args, cancel_token) = read_fetch_request(data, len)?;
        let cancel = zanshin_jj::cancel::attach(cancel_token);
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        // Copy the Copy `u64` out BEFORE building the closure — avoids a borrow
        // conflict with the subsequent `session.repo.git_fetch(&mut self, ...)`.
        let session_id = session.session_id;
        let progress = move |e: zanshin_jj::ProgressEvent| {
            events::dispatch(events::progress_to_envelope(
                session_id,
                &e.operation,
                e.progress,
                &e.message,
            ));
        };
        let result = session.repo.git_fetch(&args, &progress, cancel.as_ref());
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_git_fetch_result)
    });
    vec_into_token(buf)
}

// ── Content ops (Story 9.3) ──────────────────────────────────────────────────

/// Give the paths selected by the request the content they have in another commit, in the
/// repo referenced by `handle` — the CLI's `jj restore`; with `tree`, its interactive form
/// `jj restore -i` with the GUI as the builtin diff editor.
///
/// The tree arm: a present `tree` (what `zanshin_select_tree` returned with verb `Restore`,
/// against the restore's source tree) and `right` (the destination's `ShowEntry.tree_ids` the
/// selection saw, required) give the destination that tree; a source tree that is no longer
/// `tree.left`, or then a destination tree that is no longer `right`, is stale. The defaults,
/// the no-op, the descendant pass and the operation (`restore into commit <hex>`) are the paths
/// arm's. `tree` cannot be combined with a non-empty `paths`.
///
/// The arguments cross as a `RestoreRequest` `FlatBuffers` request buffer (ADR-0001
/// composite-input pattern). An ABSENT string is the wire form of "the user did not supply
/// it", which is what applies the CLI's own defaults: if exactly one of `from`/`into` is
/// supplied the other is `@`; if neither is, the destination (`changes_in`, else `@`) is
/// restored from its PARENT tree. `changes_in` may not be combined with `from`/`into`.
/// An empty `paths` means all paths; entries are repo-relative PREFIXES.
///
/// The working copy is snapshotted first, as by the CLI (Story 9.26), so on-disk edits are
/// part of `@`. If the resulting tree already equals the destination's, NO operation is
/// written and `MutationResult.new_op_id` carries the PRE-CALL op-log head.
///
/// Returns a `FlatBuffers` `Envelope` carrying a `MutationResult` payload on success.
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as a `RestoreRequest` buffer, or its `kind`
///   is not `Restore`, i.e. the buffer was built for a different wrapper.
/// - `jj.invalid_input` — `changes_in` was combined with `from`/`into`, `tree` with a non-empty
///   `paths`, or (tree arm) a `tree` of the wrong shape or an absent / malformed `right` (clap's
///   refusal: before the snapshot, nothing written, no `precondition`); or a `paths` entry is not
///   a valid repo path; detail in `context`.
/// - `jj.stale_selection` — (tree arm) the source tree is not the selection's `left`, or the
///   destination's tree is not `right`; detail in `context`.
/// - `jj.revset_resolution_error` — an absent one's `@` default in a workspace with no
///   working-copy commit; the CLI's text in `context`.
/// - `jj.change_not_found` — `from`, `into` or `changes_in` is malformed, carried by no
///   VISIBLE commit (unknown or only-hidden). An ABSENT one is not an error —
///   it is exactly the "the user did not supply it" wire form described above, and it is what
///   applies the CLI's `--from`/`--into`/`--changes-in` defaults.
/// - `jj.revset_resolution_error` — one of them is an ambiguous change-id prefix or a divergent change (the
///   CLI's hints in `hints`), or `revsets.short-prefixes` fails to resolve.
/// - `jj.immutable` — the destination resolves to a commit inside the repo's effective
///   immutable set; the offending hex commit id in `context`. This wrapper has no separate
///   root-commit guard, so restoring INTO the root commit reports this code too (which is
///   what the jj CLI reports for it).
/// - `jj.config_error` — the repo's jj config, or its
///   `revset-aliases."immutable_heads()"`, could not be read/parsed/resolved, so the
///   immutable set is unknown; detail in `context`.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and
/// owned/freed by Dart (`fbs.RestoreRequestObjectBuilder(...).toBytes()`); Rust only
/// borrows it for the duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_restore(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_restore", handle);
    let buf = catch(|| {
        let req = read_restore_request(data, len)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = match req.tree {
            Some(tree) => session.repo.restore_tree(&zanshin_jj::RestoreTreeOptions {
                from: req.from,
                into: req.into,
                changes_in: req.changes_in,
                tree,
                right: req.right,
                restore_descendants: req.restore_descendants,
            }),
            None => session.repo.restore(
                req.from,
                req.into,
                req.changes_in,
                &req.paths,
                req.exact_paths,
                req.restore_descendants,
            ),
        };
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_mutation_result)
    });
    vec_into_token(buf)
}

/// Move each hunk of the source commit into the closest destination commit where the
/// corresponding lines were last modified, in the repo referenced by `handle` — the CLI's
/// `jj absorb`, non-interactive only.
///
/// The arguments cross as an `AbsorbRequest` `FlatBuffers` request buffer. An absent `from`
/// means `@`; an absent `into` applies the CLI's own `--into` default, the `mutable()`
/// ALIAS, resolved through the repo's effective config — so a user's `[revset-aliases]`
/// decides what it denotes. Unlike every other mutation argument, `into` is a revset
/// EXPRESSION rather than a change id (FR-JJ-17).
///
/// Returns a `FlatBuffers` `Envelope` carrying an `AbsorbResult` payload on success. Paths
/// jj-lib refuses to split are reported in `AbsorbResult.skipped_paths` (the CLI prints one
/// warning per entry) rather than failing the call. If nothing was absorbable, NO operation
/// is written, `rewritten_change_ids` is empty, and the nested `MutationResult.new_op_id`
/// carries the PRE-CALL op-log head. The working copy is snapshotted first, as by the CLI
/// (Story 9.26).
///
/// # Errors
/// - `ffi.invalid_handle` — `handle` is `0` (null) or the borrow yields `None`.
/// - `ffi.null_pointer` — `data` is a null pointer.
/// - `ffi.invalid_argument` — `data` does not verify as an `AbsorbRequest` buffer, or its `kind`
///   is not `Absorb`, i.e. the buffer was built for a different wrapper.
/// - `jj.revset_parse_error` — `into` is syntactically invalid or names an unknown
///   function; jj-lib's reason in `context`.
/// - `jj.revset_resolution_error` — `into` is well-formed but a symbol in it cannot be
///   resolved, or an absent `from`'s `@` default in a workspace with no working-copy commit;
///   jj-lib's reason in `context`.
/// - `jj.invalid_input` — a `paths` entry is not a valid repo path; detail in `context`.
/// - `jj.change_not_found` — `from` is malformed, carried by no VISIBLE commit (unknown or
///   only-hidden). An ABSENT `from` is not an error — it is what applies the
///   CLI's `--from` default `@`. An ambiguous change-id prefix, a divergent change (the CLI's hints in `hints`)
///   or a `revsets.short-prefixes` that fails to resolve is `jj.revset_resolution_error`.
/// - `jj.immutable` — a commit the hunks would be absorbed into is inside the repo's
///   effective immutable set; the hex commit id of the FIRST such target in `context`.
///   Unreachable with the `mutable()` default, which excludes that set by construction.
/// - `jj.config_error` — the repo's jj config, or its
///   `revset-aliases."immutable_heads()"`, could not be read/parsed/resolved; detail in
///   `context`.
/// - `jj.stale_working_copy` — the pre-verb snapshot found the working copy stale (Story 9.26);
///   the cause and both operation ids in `context`, nothing is written.
/// - `jj.jj_lib_error` — an underlying jj-lib failure; detail in `context`.
///
/// # Safety
/// `handle` must be a value returned by a successful `zanshin_repo_open`,
/// `zanshin_repo_init`, `zanshin_repo_clone`, or `zanshin_repo_convert` that has not
/// been closed. `0` is detected and returned as `ffi.invalid_handle`. A stale
/// non-zero handle is undefined behaviour; the Dart worker's Model-A handle table
/// (Story 3.9) makes a stale handle unreachable.
/// `data` must be null or point to `len` bytes of a caller-owned buffer built and
/// owned/freed by Dart (`fbs.AbsorbRequestObjectBuilder(...).toBytes()`); Rust only
/// borrows it for the duration of the call.
/// The returned token must be freed exactly once via `zanshin_buffer_free_token`.
#[no_mangle]
pub unsafe extern "C" fn zanshin_absorb(handle: u64, data: *const u8, len: usize) -> *mut ZanshinBuf {
    debug!(fn_name = "zanshin_absorb", handle);
    let buf = catch(|| {
        let req = read_absorb_request(data, len)?;
        // SAFETY: see `session_from_handle`.
        let session = unsafe { session_from_handle(handle) }?;
        let result = session.repo.absorb(req.from, req.into.as_deref(), &req.paths);
        precondition_envelope(&mut session.repo, result, map_mutate_err, ok_absorb_result)
    });
    vec_into_token(buf)
}

// ── Unit tests ────────────────────────────────────────────────────────────────

#[cfg(test)]
mod tests {
    use super::*;
    use crate::envelope_generated::zanshin::ffi as fbs;
    use crate::{
        FFI_INVALID_ARGUMENT, FFI_INVALID_HANDLE, JJ_ALREADY_JJ_REPO, JJ_CHANGE_NOT_FOUND, JJ_CONVERT_FAILED,
        JJ_INVALID_INPUT, JJ_JJ_LIB_ERROR, JJ_NETWORK_ERROR, JJ_NOTHING_TO_UNDO, JJ_NOT_A_GIT_REPO, JJ_PATH_NOT_FOUND,
        JJ_REMOTE_NOT_FOUND, JJ_REPO_NOT_FOUND,
    };
    use flatbuffers::VerifierOptions;

    fn verified_envelope(bytes: &[u8]) -> fbs::Envelope<'_> {
        let opts = VerifierOptions::default();
        flatbuffers::root_with_opts::<fbs::Envelope>(&opts, bytes).expect("FlatBuffers Verifier must pass")
    }

    // ── git fetch (Story 9.30) ─────────────────────────────────────────────────

    /// A `GitFetchRequest` with every field as given; `None` leaves a list absent.
    fn fetch_request(
        kind: fbs::RequestKind,
        remotes_mode: fbs::FetchRemotesMode,
        remotes: Option<&[&str]>,
        refs_mode: fbs::FetchRefsMode,
        branches: Option<&[&str]>,
        tags: Option<&[&str]>,
        cancel_token: u64,
    ) -> Vec<u8> {
        let mut b = FlatBufferBuilder::new();
        let mut strings = |items: &[&str]| {
            let offsets: Vec<_> = items.iter().map(|item| b.create_string(item)).collect();
            b.create_vector(&offsets)
        };
        let remotes = remotes.map(&mut strings);
        let branches = branches.map(&mut strings);
        let tags = tags.map(&mut strings);
        let req = fbs::GitFetchRequest::create(
            &mut b,
            &fbs::GitFetchRequestArgs {
                kind,
                remotes_mode,
                remotes,
                refs_mode,
                branches,
                tags,
                cancel_token,
            },
        );
        b.finish(req, None);
        b.finished_data().to_vec()
    }

    fn read(bytes: &[u8]) -> Result<(GitFetchArgs, u64), FfiErrorObj> {
        read_fetch_request(bytes.as_ptr(), bytes.len())
    }

    /// Every mode and list reaches the args; a mode's lists are read only by that mode.
    #[test]
    fn every_fetch_request_field_reaches_the_args() {
        use fbs::{FetchRefsMode as Refs, FetchRemotesMode as Remotes, RequestKind as K};
        let request = fetch_request(
            K::GitFetch,
            Remotes::Named,
            Some(&["origin", "up*"]),
            Refs::Patterns,
            Some(&["feat*"]),
            Some(&["v1"]),
            7,
        );
        let (args, token) = read(&request).expect("reads");
        assert_eq!(token, 7);
        assert_eq!(
            args,
            GitFetchArgs {
                remotes: FetchRemotes::Named(vec!["origin".to_owned(), "up*".to_owned()]),
                refs: FetchRefs::Patterns {
                    branches: vec!["feat*".to_owned()],
                    tags: vec!["v1".to_owned()],
                },
            }
        );

        let absent = fetch_request(K::GitFetch, Remotes::Named, None, Refs::Patterns, None, None, 0);
        assert_eq!(
            read(&absent).expect("reads").0,
            GitFetchArgs {
                remotes: FetchRemotes::Named(Vec::new()),
                refs: FetchRefs::Patterns {
                    branches: Vec::new(),
                    tags: Vec::new(),
                },
            },
            "an absent list is an empty one"
        );

        let ignored = fetch_request(
            K::GitFetch,
            Remotes::All,
            Some(&["x"]),
            Refs::Tracked,
            Some(&["y"]),
            Some(&["z"]),
            0,
        );
        assert_eq!(
            read(&ignored).expect("reads").0,
            GitFetchArgs {
                remotes: FetchRemotes::All,
                refs: FetchRefs::Tracked,
            }
        );
        let defaults = fetch_request(K::GitFetch, Remotes::Default, None, Refs::Default, None, None, 0);
        assert_eq!(read(&defaults).expect("reads").0, GitFetchArgs::default());
    }

    /// A wrong kind, an unknown mode and a garbage buffer are `ffi.invalid_argument`; a null
    /// pointer is `ffi.null_pointer`.
    #[test]
    fn a_bad_fetch_request_is_refused() {
        use fbs::{FetchRefsMode as Refs, FetchRemotesMode as Remotes, RequestKind as K};
        let code = |r: Result<(GitFetchArgs, u64), FfiErrorObj>| r.expect_err("refused").code;
        let wrong_kind = fetch_request(K::GitPush, Remotes::Default, None, Refs::Default, None, None, 0);
        assert_eq!(code(read(&wrong_kind)), FFI_INVALID_ARGUMENT);
        let bad_remotes = fetch_request(K::GitFetch, Remotes(9), None, Refs::Default, None, None, 0);
        let err = read(&bad_remotes).expect_err("unknown mode");
        assert_eq!(err.code, FFI_INVALID_ARGUMENT);
        assert_eq!(
            err.context.as_deref(),
            Some("GitFetchRequest.remotes_mode is not a known value")
        );
        let bad_refs = fetch_request(K::GitFetch, Remotes::Default, None, Refs(9), None, None, 0);
        assert_eq!(
            read(&bad_refs).expect_err("unknown mode").context.as_deref(),
            Some("GitFetchRequest.refs_mode is not a known value")
        );
        assert_eq!(code(read(&[1, 2, 3])), FFI_INVALID_ARGUMENT);
        assert_eq!(code(read_fetch_request(std::ptr::null(), 0)), crate::FFI_NULL_POINTER);
    }

    /// Every field of a fetch outcome reaches the wire, read back through the typed accessors.
    #[test]
    fn a_fetch_outcome_round_trips_through_the_wire() {
        let outcome = GitFetchOutcome {
            mutation: zanshin_jj::MutationResult {
                new_op_id: zanshin_jj::OperationId("op".to_owned()),
                committed: true,
                new_change_ids: Vec::new(),
                abandoned_change_ids: vec![ChangeId("zz".to_owned())],
                working_copy_change_id: Some(ChangeId("wc".to_owned())),
                finish: None,
                skipped_rebases: 0,
                skipped_hidden: 0,
                op_summary: None,
            },
            remotes: vec!["origin".to_owned(), "up".to_owned()],
            hints: vec!["Fetching from the only existing remote: up".to_owned()],
            failed_ref_names: vec!["refs/remotes/git/x".to_owned()],
            changed_bookmarks: vec![zanshin_jj::GitRefUpdate {
                name: "main".to_owned(),
                remote: "origin".to_owned(),
                kind: zanshin_jj::GitRefUpdateKind::Updated,
                tracked: true,
            }],
            changed_tags: vec![zanshin_jj::GitRefUpdate {
                name: "v1".to_owned(),
                remote: "up".to_owned(),
                kind: zanshin_jj::GitRefUpdateKind::New,
                tracked: false,
            }],
            num_rewritten: 3,
        };
        let bytes = ok_git_fetch_result(&outcome, &CallReport::default());
        let envelope = verified_envelope(&bytes);
        assert!(envelope.ok());
        assert_eq!(envelope.data_type(), fbs::Payload::GitFetchResult);
        let result = envelope.data_as_git_fetch_result().expect("GitFetchResult");
        let list = |v: Option<flatbuffers::Vector<'_, flatbuffers::ForwardsUOffset<&str>>>| {
            v.expect("present").iter().map(ToOwned::to_owned).collect::<Vec<_>>()
        };
        let mutation = result.mutation().expect("mutation");
        assert_eq!(mutation.new_op_id(), Some("op"));
        assert_eq!(list(mutation.abandoned_change_ids()), ["zz"]);
        assert_eq!(mutation.working_copy_change_id(), Some("wc"));
        assert_eq!(list(result.remotes()), ["origin", "up"]);
        assert_eq!(list(result.hints()), ["Fetching from the only existing remote: up"]);
        assert_eq!(list(result.failed_ref_names()), ["refs/remotes/git/x"]);
        let updates = |v: Option<flatbuffers::Vector<'_, flatbuffers::ForwardsUOffset<fbs::GitRefUpdate<'_>>>>| {
            v.expect("present")
                .iter()
                .map(|u| {
                    (
                        u.name().map(ToOwned::to_owned),
                        u.remote().map(ToOwned::to_owned),
                        u.kind(),
                        u.tracked(),
                    )
                })
                .collect::<Vec<_>>()
        };
        let some = |s: &str| Some(s.to_owned());
        assert_eq!(
            updates(result.changed_bookmarks()),
            [(some("main"), some("origin"), fbs::GitRefUpdateKind::Updated, true)]
        );
        assert_eq!(
            updates(result.changed_tags()),
            [(some("v1"), some("up"), fbs::GitRefUpdateKind::New, false)]
        );
        assert_eq!(result.num_rewritten(), 3);
    }

    #[test]
    fn map_repo_err_path_not_found() {
        let e = map_repo_err(RepoError::PathNotFound {
            path: "/no/such".into(),
        });
        assert_eq!(e.code, JJ_PATH_NOT_FOUND);
        assert!(e.context.unwrap().contains("/no/such"));
    }

    #[test]
    fn map_repo_err_not_a_repo() {
        let e = map_repo_err(RepoError::NotARepo { path: "/tmp/x".into() });
        assert_eq!(e.code, JJ_REPO_NOT_FOUND);
    }

    #[test]
    fn map_repo_err_init_failed_maps_to_jj_lib_error() {
        let e = map_repo_err(RepoError::InitFailed {
            reason: "already exists".into(),
        });
        assert_eq!(e.code, JJ_JJ_LIB_ERROR);
        assert_eq!(e.context.unwrap(), "already exists");
    }

    #[test]
    fn map_repo_err_clone_failed_maps_to_jj_lib_error() {
        let e = map_repo_err(RepoError::CloneFailed {
            reason: "bad url".into(),
            hints: Vec::new(),
        });
        assert_eq!(e.code, JJ_JJ_LIB_ERROR);
    }

    #[test]
    fn map_repo_err_network_error_maps_to_jj_network_error() {
        let e = map_repo_err(RepoError::NetworkError {
            reason: "Could not find repository at '/nowhere'".into(),
        });
        assert_eq!(e.code, JJ_NETWORK_ERROR);
        assert_eq!(e.context.unwrap(), "Could not find repository at '/nowhere'");
    }

    #[test]
    fn map_repo_err_backend_maps_to_jj_lib_error() {
        let e = map_repo_err(RepoError::Backend("underlying".into()));
        assert_eq!(e.code, JJ_JJ_LIB_ERROR);
    }

    #[test]
    fn map_repo_err_convert_failed_maps_to_jj_convert_failed() {
        let e = map_repo_err(RepoError::ConvertFailed {
            reason: "init failed".into(),
        });
        assert_eq!(e.code, JJ_CONVERT_FAILED);
        assert_eq!(e.context.unwrap(), "init failed");
    }

    #[test]
    fn map_repo_err_already_jj_repo_maps_to_jj_already_jj_repo() {
        let e = map_repo_err(RepoError::AlreadyJjRepo {
            path: "/some/path".into(),
        });
        assert_eq!(e.code, JJ_ALREADY_JJ_REPO);
        assert!(e.context.unwrap().contains("/some/path"));
    }

    #[test]
    fn map_repo_err_not_a_git_repo_maps_to_jj_not_a_git_repo() {
        let e = map_repo_err(RepoError::NotAGitRepo {
            path: "/no/git/here".into(),
        });
        assert_eq!(e.code, JJ_NOT_A_GIT_REPO);
        assert!(e.context.unwrap().contains("/no/git/here"));
    }

    #[test]
    fn map_repo_err_config_maps_to_jj_config_error() {
        let e = map_repo_err(RepoError::Config {
            reason: "/cfg/config.toml: invalid TOML".to_owned(),
            hints: Vec::new(),
        });
        assert_eq!(e.code, JJ_CONFIG_ERROR);
        assert_eq!(e.context.unwrap(), "/cfg/config.toml: invalid TOML");
        assert!(e.hints.is_empty(), "an error built without hints maps to none");
        // Story 9.60: a `remotes.<name>.*` pattern's parse hint rides along.
        let e = map_repo_err(RepoError::Config {
            reason: "Invalid `remotes.origin.fetch-tags`: k".to_owned(),
            hints: vec!["h".to_owned()],
        });
        assert_eq!(
            (e.code.as_str(), e.context.as_deref(), e.hints.as_slice()),
            (
                JJ_CONFIG_ERROR,
                Some("Invalid `remotes.origin.fetch-tags`: k"),
                ["h".to_owned()].as_slice()
            )
        );
    }

    #[test]
    fn map_mutate_err_change_not_found_maps_to_jj_change_not_found() {
        let e = map_mutate_err(MutateError::ChangeNotFound { id: "bogus".to_owned() });
        assert_eq!(e.code, JJ_CHANGE_NOT_FOUND);
        assert_eq!(e.context.unwrap(), "bogus");
    }

    #[test]
    fn map_mutate_err_invalid_input_maps_to_jj_invalid_input() {
        let e = map_mutate_err(MutateError::invalid("empty list".to_owned()));
        assert_eq!(e.code, JJ_INVALID_INPUT);
        assert_eq!(e.context.unwrap(), "empty list");
    }

    /// Story 9.20: the push refusals and the creations' invalid input keep the CLI's message.
    #[test]
    fn story_9_20_errors_map_to_their_codes() {
        let e = map_mutate_err(MutateError::PushRefRefused {
            message: "refused".to_owned(),
            hints: Vec::new(),
        });
        assert_eq!(
            (e.code.as_str(), e.context.as_deref()),
            (crate::JJ_PUSH_REF_REFUSED, Some("refused"))
        );
        let e = map_mutate_err(MutateError::PushCommitRejected {
            message: "rejected".to_owned(),
            hints: Vec::new(),
        });
        assert_eq!(
            (e.code.as_str(), e.context.as_deref()),
            (crate::JJ_PUSH_COMMIT_REJECTED, Some("rejected"))
        );
        let e = map_repo_err(RepoError::InvalidInput {
            reason: "bad pattern".to_owned(),
            hints: vec!["h".to_owned()],
        });
        assert_eq!(
            (e.code.as_str(), e.context.as_deref(), e.hints.as_slice()),
            (JJ_INVALID_INPUT, Some("bad pattern"), ["h".to_owned()].as_slice())
        );
        assert!(matches!(object_hash(fbs::ObjectHash::Sha1), Ok(Some(ObjectHash::Sha1))));
        assert!(matches!(
            object_hash(fbs::ObjectHash::Sha256),
            Ok(Some(ObjectHash::Sha256))
        ));
    }

    #[test]
    fn map_mutate_err_immutable_maps_to_jj_immutable() {
        let e = map_mutate_err(MutateError::Immutable {
            commit_id: "deadbeef".to_owned(),
            hints: vec!["Could not modify commit: x".to_owned()],
        });
        assert_eq!(e.code, JJ_IMMUTABLE);
        assert_eq!(e.context.unwrap(), "deadbeef");
        assert_eq!(
            e.hints,
            ["Could not modify commit: x"],
            "Story 9.56: the hints ride along"
        );
    }

    /// Story 9.56: every mapper carries the error's `hints()` — the data-derived ones too, and a
    /// wrapped precondition's — and a hint-less error none.
    #[test]
    fn the_mappers_carry_the_errors_hints() {
        let tracked = map_mutate_err(MutateError::BookmarkTrackedRemoteExists { name: "foo".to_owned() });
        assert_eq!(
            tracked.hints,
            ["Use `jj bookmark set` to recreate the local bookmark. Run `jj bookmark untrack foo` to disassociate them."]
        );
        let stale = map_mutate_err(MutateError::Precondition(
            zanshin_jj::PreconditionError::StaleWorkingCopy {
                cause: zanshin_jj::StaleCause::OperationNotFound,
                working_copy_op_id: "0".repeat(128),
                repo_op_id: "1".repeat(128),
            },
        ));
        assert_eq!(stale.code, crate::JJ_STALE_WORKING_COPY);
        assert_eq!(stale.hints.len(), 1);
        assert!(map_mutate_err(MutateError::NotAGitRepo).hints.is_empty());
        let exists = map_repo_err(RepoError::GitRepoExists { path: "/x".into() });
        assert_eq!(exists.code, JJ_GIT_REPO_EXISTS);
        assert_eq!(
            exists.hints,
            ["To create a repo backed by the existing Git repo, run `jj git init --colocate` instead."]
        );
        let clone = map_repo_err(RepoError::CloneFailed {
            reason: "r".into(),
            hints: vec!["h".to_owned()],
        });
        assert_eq!(
            (clone.code.as_str(), clone.hints),
            (JJ_JJ_LIB_ERROR, vec!["h".to_owned()])
        );
        let file = crate::config::map_config_cmd_err(zanshin_jj::ConfigCmdError::UnrecognizedFile { path: "x".into() });
        assert_eq!(file.hints.len(), 1);
    }

    #[test]
    fn map_mutate_err_config_maps_to_jj_config_error() {
        let e = map_mutate_err(MutateError::Config {
            reason: "config.toml: invalid TOML".to_owned(),
            hints: Vec::new(),
        });
        assert_eq!(
            e.code, JJ_CONFIG_ERROR,
            "a bad immutable_heads() alias is the SAME fault the read side reports"
        );
        assert_eq!(e.context.unwrap(), "config.toml: invalid TOML");
        assert!(e.hints.is_empty(), "an error built without hints maps to none");
        // Story 9.60: a `remotes.<name>.*` pattern's parse hint rides along, and so does a wrapped
        // precondition's.
        let carried = vec!["h".to_owned()];
        for e in [
            MutateError::Config {
                reason: "r".to_owned(),
                hints: carried.clone(),
            },
            MutateError::Precondition(zanshin_jj::PreconditionError::Config {
                reason: "r".to_owned(),
                hints: carried.clone(),
            }),
        ] {
            let e = map_mutate_err(e);
            assert_eq!(
                (e.code.as_str(), e.context.as_deref(), &e.hints),
                (JJ_CONFIG_ERROR, Some("r"), &carried)
            );
        }
    }

    #[test]
    fn map_mutate_err_nothing_to_undo_maps_to_jj_nothing_to_undo() {
        let e = map_mutate_err(MutateError::NothingToUndo);
        assert_eq!(e.code, JJ_NOTHING_TO_UNDO);
        assert!(e.context.is_none());
    }

    #[test]
    fn map_mutate_err_undo_cross_workspace_names_the_operation_then_the_workspace() {
        let e = map_mutate_err(MutateError::UndoCrossWorkspace {
            operation: "0123456789ab".to_owned(),
            workspace: "second".to_owned(),
        });
        assert_eq!(e.code, crate::JJ_UNDO_CROSS_WORKSPACE);
        assert_eq!(e.context.as_deref(), Some("0123456789ab\nsecond"));
    }

    #[test]
    fn map_mutate_err_remote_not_found_maps_to_jj_remote_not_found() {
        let e = map_mutate_err(MutateError::RemoteNotFound {
            name: "origin".to_owned(),
        });
        assert_eq!(e.code, JJ_REMOTE_NOT_FOUND);
        assert_eq!(e.context.unwrap(), "origin\nNo git remote named 'origin'");
    }

    #[test]
    fn map_mutate_err_network_error_maps_to_jj_network_error() {
        let e = map_mutate_err(MutateError::NetworkError {
            reason: "connection refused".to_owned(),
        });
        assert_eq!(e.code, JJ_NETWORK_ERROR);
        assert_eq!(e.context.unwrap(), "connection refused");
    }

    #[test]
    fn map_mutate_err_revset_parse_error_maps_to_jj_revset_parse_error() {
        let e = map_mutate_err(MutateError::RevsetParseError {
            reason: "unknown function".to_owned(),
            hints: vec![],
        });
        assert_eq!(e.code, JJ_REVSET_PARSE_ERROR);
        assert_eq!(e.context.unwrap(), "unknown function");
        assert!(e.hints.is_empty());
    }

    #[test]
    fn map_mutate_err_revset_resolution_error_maps_to_jj_revset_resolution_error() {
        let e = map_mutate_err(MutateError::RevsetResolutionError {
            reason: "no such bookmark".to_owned(),
            hints: vec!["h".to_owned()],
        });
        assert_eq!(e.code, JJ_REVSET_RESOLUTION_ERROR);
        assert_eq!(e.context.unwrap(), "no such bookmark");
        assert_eq!(e.hints, ["h"], "Story 9.19: the revset variants carry hints now");
    }

    #[test]
    fn map_mutate_err_no_working_copy_maps_to_jj_no_working_copy() {
        let e = map_mutate_err(MutateError::NoWorkingCopy);
        assert_eq!(e.code, JJ_NO_WORKING_COPY);
        assert!(e.context.is_none());
    }

    #[test]
    fn map_mutate_err_concurrent_working_copy_maps_to_jj_concurrent_working_copy() {
        let e = map_mutate_err(MutateError::ConcurrentWorkingCopy);
        assert_eq!(e.code, JJ_CONCURRENT_WORKING_COPY);
        assert!(e.context.is_none());
    }

    #[test]
    fn map_mutate_err_paths_not_ignored_joins_every_offender_by_newline() {
        let e = map_mutate_err(MutateError::PathsNotIgnored {
            paths: vec!["d.txt".to_owned(), "target/file2".to_owned()],
        });
        assert_eq!(e.code, JJ_PATH_NOT_IGNORED);
        assert_eq!(e.context.unwrap(), "d.txt\ntarget/file2");
    }

    #[test]
    fn map_mutate_err_stale_selection_maps_to_jj_stale_selection() {
        let e = map_mutate_err(MutateError::StaleSelection {
            reason: "moved".to_owned(),
        });
        assert_eq!(e.code, JJ_STALE_SELECTION);
        assert_eq!(e.context.as_deref(), Some("moved"));
        assert!(e.hints.is_empty());
    }

    /// Story 9.17: `resolve`'s two refusals carry the CLI's text.
    #[test]
    fn map_mutate_err_maps_the_resolve_refusals() {
        let e = map_mutate_err(MutateError::NoConflicts {
            message: "No conflicts found at this revision".to_owned(),
        });
        assert_eq!(e.code, JJ_NO_CONFLICTS);
        assert_eq!(e.context.as_deref(), Some("No conflicts found at this revision"));
        let e = map_mutate_err(MutateError::ConflictNotResolvable {
            message: "too complicated".to_owned(),
        });
        assert_eq!(e.code, JJ_CONFLICT_NOT_RESOLVABLE);
        assert_eq!(e.context.as_deref(), Some("too complicated"));
        assert!(e.hints.is_empty());
    }

    /// Story 9.21: the two redo refusals and an operation expression with no match.
    #[test]
    fn map_mutate_err_maps_the_operation_verb_refusals() {
        let e = map_mutate_err(MutateError::NothingToRedo);
        assert_eq!(e.code, JJ_NOTHING_TO_REDO);
        assert_eq!(e.context.as_deref(), Some("Nothing to redo"));
        let e = map_mutate_err(MutateError::RedoCrossWorkspace {
            operation: "abcdefabcdef".to_owned(),
            workspace: "second".to_owned(),
        });
        assert_eq!(e.code, JJ_REDO_CROSS_WORKSPACE);
        assert_eq!(e.context.as_deref(), Some("abcdefabcdef\nsecond"));
        assert_eq!(e.hints.len(), 1);
        let e = map_mutate_err(MutateError::OperationNotFound {
            reason: r#"No operation ID matching "ab""#.to_owned(),
        });
        assert_eq!(e.code, JJ_OPERATION_NOT_FOUND);
        assert_eq!(e.context.as_deref(), Some(r#"No operation ID matching "ab""#));
    }

    #[test]
    fn map_mutate_err_backend_maps_to_jj_lib_error() {
        let e = map_mutate_err(MutateError::Backend("underlying".to_owned()));
        assert_eq!(e.code, JJ_JJ_LIB_ERROR);
        assert_eq!(e.context.unwrap(), "underlying");
    }

    #[test]
    fn map_watcher_err_io_maps_to_watcher_io_error() {
        let e = map_watcher_err(&WatcherError::Io(std::io::Error::new(
            std::io::ErrorKind::NotFound,
            "missing",
        )));
        assert_eq!(e.code, crate::WATCHER_IO_ERROR);
        assert!(e.context.unwrap().contains("missing"));
    }

    #[test]
    fn map_watcher_err_notify_maps_to_watcher_io_error() {
        let e = map_watcher_err(&WatcherError::Notify(notify_debouncer_full::notify::Error::generic(
            "boom",
        )));
        assert_eq!(e.code, crate::WATCHER_IO_ERROR);
        assert!(e.context.unwrap().contains("boom"));
    }

    // Pin JJ_CONFIG / GIT_CONFIG_GLOBAL so this module's real Repo::open call is
    // hermetic.
    static ENV_GUARD: std::sync::LazyLock<()> = std::sync::LazyLock::new(|| {
        // SAFETY: set once via LazyLock::force before any repo is opened; the
        // single-init-before-use ordering is what makes this sound under
        // cargo test's multi-threaded runner.
        unsafe {
            std::env::set_var("JJ_CONFIG", "");
            std::env::set_var("GIT_CONFIG_GLOBAL", "");
            std::env::set_var("JJ_USER", "Zanshin");
            std::env::set_var("JJ_EMAIL", "zanshin@localhost");
            std::env::set_var("JJ_OP_HOSTNAME", "localhost");
            std::env::set_var("JJ_OP_USERNAME", "zanshin");
        }
    });

    #[test]
    fn arm_session_returns_watcher_io_error_when_checkout_missing_after_open() {
        std::sync::LazyLock::force(&ENV_GUARD);
        // AC 14's arming-failure test: deleting `.jj/working_copy/checkout`
        // BEFORE zanshin_repo_open fails inside jj-lib's Workspace::load itself
        // (jj.jj_lib_error, verified empirically) — Repo::open never even
        // reaches arm_session_with. Per AC 14's explicit fallback ("if Repo::open
        // itself refuses that state, fall back to unit-testing the arm-helper's
        // error path directly"), sabotage AFTER a successful open instead: the
        // repo is already loaded, but arm_session_with's Watcher::new(&repo_path)
        // call still needs the checkout file to exist to arm the heartbeat watch.
        let fixture = test_helpers::extract_fixture("tiny-3-commits").expect("fixture must extract");
        let repo = Repo::open(&fixture.path).expect("Repo::open must succeed while checkout exists");
        std::fs::remove_file(fixture.path.join(".jj/working_copy/checkout"))
            .expect("checkout file must exist to sabotage");

        let err = arm_session_with(repo, next_session_id(), spawn_dispatch_thread)
            .expect_err("arm_session_with must fail when the checkout file is missing");
        assert_eq!(err.code, crate::WATCHER_IO_ERROR);
    }

    #[test]
    fn arm_session_with_failing_spawner_returns_watcher_io_error() {
        std::sync::LazyLock::force(&ENV_GUARD);
        // Covers the dispatch-thread spawn-failure arm (review patch,
        // 2026-07-03): OS thread exhaustion cannot be forced in a test, so the
        // failure is injected through arm_session_with's spawner seam. The
        // session box + repo are reclaimed (sole-owner drop) and the error
        // maps to watcher.io_error like every other arming failure.
        let fixture = test_helpers::extract_fixture("tiny-3-commits").expect("fixture must extract");
        let repo = Repo::open(&fixture.path).expect("Repo::open must succeed");

        let err = arm_session_with(repo, next_session_id(), |_, _| {
            Err(std::io::Error::other("injected: thread spawn failed"))
        })
        .expect_err("arm_session_with must fail when the spawner fails");
        assert_eq!(err.code, crate::WATCHER_IO_ERROR);
    }

    fn warning(kind: zanshin_jj::WarningKind, message: &str) -> zanshin_jj::Warning {
        zanshin_jj::Warning {
            kind,
            message: message.to_owned(),
        }
    }

    /// Story 9.33: a refused creation keeps its report — the error carries the warnings and
    /// the (partial) snapshot report the creation left behind.
    #[test]
    fn a_refused_creation_carries_its_report_on_the_error() {
        let outcome = CreationOutcome {
            result: Err(RepoError::CloneFailed {
                reason: "fetch failed".to_owned(),
                hints: Vec::new(),
            }),
            precondition: Some(zanshin_jj::Precondition::default()),
            warnings: vec![warning(
                zanshin_jj::WarningKind::CloneCleanupFailed,
                "Failed to clean up /t: denied",
            )],
            left_behind: vec![std::path::PathBuf::from("/t"), std::path::PathBuf::from("/t/.jj")],
            trackable_remote_bookmarks: Vec::new(),
        };
        let e = creation_envelope(outcome).expect_err("a refusal answers with an error");
        assert_eq!(e.code, JJ_JJ_LIB_ERROR);
        let report = e.report.expect("the refusal carries the report");
        assert!(report.precondition.is_some());
        assert_eq!(report.warnings[0].kind, zanshin_jj::WarningKind::CloneCleanupFailed);
        // Story 9.57: what the failed creation left, in order, for the error writer.
        assert_eq!(report.left_behind, ["/t", "/t/.jj"]);
    }

    /// Story 9.33: an arming that fails AFTER a successful creation still reports what the
    /// creation warned — on the `watcher.io_error` envelope.
    #[test]
    fn an_arming_failure_after_a_creation_carries_its_report() {
        std::sync::LazyLock::force(&ENV_GUARD);
        let fixture = test_helpers::extract_fixture("tiny-3-commits").expect("fixture must extract");
        let repo = Repo::open(&fixture.path).expect("Repo::open must succeed while checkout exists");
        std::fs::remove_file(fixture.path.join(".jj/working_copy/checkout")).expect("sabotage the checkout");
        let outcome = CreationOutcome {
            result: Ok(repo),
            precondition: None,
            warnings: vec![warning(zanshin_jj::WarningKind::IdentityMissing, "identity")],
            left_behind: Vec::new(),
            trackable_remote_bookmarks: vec!["main@origin".to_owned()],
        };
        let e = creation_envelope(outcome).expect_err("an unarmable repo does not open");
        assert_eq!(e.code, crate::WATCHER_IO_ERROR);
        let report = e.report.expect("the arming failure carries the report");
        assert!(report.precondition.is_none());
        assert_eq!(report.warnings[0].message, "identity");
    }

    #[test]
    fn repo_open_null_pointer_returns_ffi_null_pointer() {
        let token = unsafe { zanshin_repo_open(std::ptr::null()) };
        assert!(!token.is_null());
        // SAFETY: token is a valid ZanshinBuf we just received.
        let bytes = unsafe {
            let t = &*token;
            std::slice::from_raw_parts(t.ptr, t.len)
        };
        let env = verified_envelope(bytes);
        assert!(!env.ok());
        assert_eq!(env.error().and_then(|e| e.code()), Some(crate::FFI_NULL_POINTER));
        unsafe { crate::ffi_strings::zanshin_buffer_free_token(token) };
    }

    /// An out-of-range `backend` / `object_hash` and both colocation flags are refused before
    /// anything is created (Story 9.20).
    #[test]
    fn repo_init_with_invalid_request_fields_is_refused() {
        let tmp = tempfile::TempDir::new().unwrap();
        let path = tmp.path().to_str().unwrap();
        let request = |backend: fbs::InitBackend, hash: fbs::ObjectHash, colocate: bool, no_colocate: bool| {
            let mut b = FlatBufferBuilder::new();
            let path = b.create_string(path);
            let req = fbs::RepoInitRequest::create(
                &mut b,
                &fbs::RepoInitRequestArgs {
                    kind: fbs::RequestKind::RepoInit,
                    path: Some(path),
                    backend,
                    colocate,
                    no_colocate,
                    object_hash: hash,
                },
            );
            b.finish(req, None);
            b.finished_data().to_vec()
        };
        for (bytes, code) in [
            (
                request(fbs::InitBackend(99), fbs::ObjectHash::Unspecified, false, false),
                FFI_INVALID_ARGUMENT,
            ),
            (
                request(fbs::InitBackend::Git, fbs::ObjectHash(99), false, false),
                FFI_INVALID_ARGUMENT,
            ),
            (
                request(fbs::InitBackend::Git, fbs::ObjectHash::Unspecified, true, true),
                JJ_INVALID_INPUT,
            ),
        ] {
            let token = unsafe { zanshin_repo_init(bytes.as_ptr(), bytes.len()) };
            assert!(!token.is_null());
            let out = unsafe {
                let t = &*token;
                std::slice::from_raw_parts(t.ptr, t.len)
            };
            let env = verified_envelope(out);
            assert!(!env.ok());
            assert_eq!(env.error().and_then(|e| e.code()), Some(code));
            unsafe { crate::ffi_strings::zanshin_buffer_free_token(token) };
        }
        assert!(!tmp.path().join(".jj").exists());
    }

    /// Every `RepoInitRequest` / `RepoCloneRequest` field reaches its own option: the init
    /// object hash and colocation, the clone's remote name, colocation, depth, `-b` / `-t`
    /// (kept apart) and object hash.
    #[test]
    fn creation_readers_map_every_field() {
        let mut b = FlatBufferBuilder::new();
        let path = b.create_string("/x/init");
        let req = fbs::RepoInitRequest::create(
            &mut b,
            &fbs::RepoInitRequestArgs {
                kind: fbs::RequestKind::RepoInit,
                path: Some(path),
                backend: fbs::InitBackend::Git,
                colocate: true,
                no_colocate: false,
                object_hash: fbs::ObjectHash::Sha256,
            },
        );
        b.finish(req, None);
        let bytes = b.finished_data();
        let init = read_init_request(bytes.as_ptr(), bytes.len()).expect("valid init request");
        assert_eq!(init.path, std::path::PathBuf::from("/x/init"));
        assert!(matches!(init.backend, Some(Backend::Git)));
        assert_eq!(init.colocate, Some(true));
        assert_eq!(init.object_hash, Some(ObjectHash::Sha256));

        let mut b = FlatBufferBuilder::new();
        let source = b.create_string("file:///src");
        let destination = b.create_string("/x/dest");
        let remote_name = b.create_string("up");
        let branch = b.create_string("main");
        let branches = b.create_vector(&[branch]);
        let tag = b.create_string("v1");
        let tags = b.create_vector(&[tag]);
        let req = fbs::RepoCloneRequest::create(
            &mut b,
            &fbs::RepoCloneRequestArgs {
                kind: fbs::RequestKind::RepoClone,
                source: Some(source),
                destination: Some(destination),
                remote_name: Some(remote_name),
                colocate: false,
                no_colocate: true,
                depth: 7,
                branches: Some(branches),
                tags: Some(tags),
                object_hash: fbs::ObjectHash::Sha1,
                cancel_token: 9,
            },
        );
        b.finish(req, None);
        let bytes = b.finished_data();
        let (clone, cancel_token) = read_clone_request(bytes.as_ptr(), bytes.len()).expect("valid clone request");
        assert_eq!(cancel_token, 9);
        assert_eq!(clone.source, "file:///src");
        assert_eq!(clone.destination, std::path::PathBuf::from("/x/dest"));
        assert_eq!(clone.remote_name.as_deref(), Some("up"));
        assert_eq!(clone.colocate, Some(false));
        assert_eq!(clone.depth.map(std::num::NonZeroU32::get), Some(7));
        assert_eq!(clone.branches, Some(vec!["main".to_owned()]));
        assert_eq!(clone.tags, Some(vec!["v1".to_owned()]));
        assert_eq!(clone.object_hash, Some(ObjectHash::Sha1));
    }

    #[test]
    fn repo_close_zero_handle_returns_ffi_invalid_handle() {
        let token = unsafe { zanshin_repo_close(0) };
        assert!(!token.is_null());
        let bytes = unsafe {
            let t = &*token;
            std::slice::from_raw_parts(t.ptr, t.len)
        };
        let env = verified_envelope(bytes);
        assert!(!env.ok());
        assert_eq!(env.error().and_then(|e| e.code()), Some(FFI_INVALID_HANDLE));
        unsafe { crate::ffi_strings::zanshin_buffer_free_token(token) };
    }

    #[test]
    fn catch_panic_in_repo_wrapper_returns_internal_panic() {
        // Proves the panic backstop fires without a real repo call.
        let buf = catch(|| -> Result<Vec<u8>, FfiErrorObj> { panic!("repo test panic") });
        let env = verified_envelope(&buf);
        assert!(!env.ok());
        assert_eq!(env.error().and_then(|e| e.code()), Some(crate::INTERNAL_PANIC));
    }
}
