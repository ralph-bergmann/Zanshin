// SPDX-License-Identifier: MIT

//! `snapshot.rs` — the implicit working-copy snapshot and colocated Git import the jj CLI runs
//! in front of almost every command (Story 9.26, reversing project decision D2).
//!
//! Every CLI command that goes through `workspace_helper` / `workspace_helper_with_stats`
//! (`cli/src/cli_util.rs:473-518` @ v0.47.0) first takes the `git_import_export.lock`, loads the
//! head, and runs `snapshot_impl` (`:1438-1464`): in a colocated workspace `import git head`,
//! then `snapshot working copy`, then `import git refs` (or, when that imports nothing but the
//! export changes something, `export git refs`); in any other workspace the snapshot alone. [`crate::Repo`] runs the same sequence as the precondition of every verb whose CLI
//! counterpart does, so the op log a CLI user sees after a Zanshin session is the one the CLI
//! itself would have written — and a `git commit`, a `git checkout` or a plain file edit made
//! outside Zanshin is picked up by the very next verb, exactly as by the next `jj` command.
//!
//! Each step is a port of its CLI namesake, minus the terminal output; every fact the CLI would
//! have printed rides [`Precondition`] instead — its status lines as typed fields, its
//! `ui.warning_*` lines as the call's [`crate::Warning`]s (Story 9.32). The ports operate on a
//! `&mut Workspace`, a loaded `Arc<ReadonlyRepo>`, the effective config and the [`CommandEnv`]
//! built from it, so the verb precondition and the conversion verbs (`do_init`'s `maybe_snapshot`
//! point) share one implementation.
//!
//! Every config value is read where the CLI reads it (Story 9.34), so a fault in one leaves the op
//! log the CLI leaves:
//!
//! - the start-up environment ([`CommandEnv`]: the alias tables and the `immutable_heads()` parse)
//!   BEFORE the Git import/export lock — `workspace_helper_with_stats` builds it first
//!   (`cli_util.rs:478`);
//! - the snapshot knobs (`snapshot.auto-track`, the ignore files, `snapshot.max-new-file-size`)
//!   and, colocated, the Git import options as ONE [`SnapshotConfig`] — under the lock but BEFORE
//!   `import git head` or any other step (`load_snapshot_config`, `cli_util.rs:1765-1788` @
//!   v0.47.0, called at `:493`), so a fault there writes nothing;
//! - `snapshot.auto-update-stale` only on a stale working copy, under the lock ([`run`],
//!   `cli_util.rs:500` @ v0.47.0) — `true` recovers right there ([`crate::stale`], Story 9.23).
//!
//! `immutable_heads()` is parsed with the start-up environment but RESOLVED only where a step
//! needs it (`cli_util.rs:2221-2224` @ v0.47.0).

use std::path::Path;
use std::sync::Arc;

use jj_lib::commit::Commit;
use jj_lib::config::StackedConfig;
use jj_lib::git;
use jj_lib::gitignore::GitIgnoreFile;
use jj_lib::lock::FileLock;
use jj_lib::matchers::{Matcher, NothingMatcher};
use jj_lib::merged_tree::MergedTree;
use jj_lib::object_id::ObjectId as _;
use jj_lib::op_heads_store;
use jj_lib::op_store::OpStoreError;
use jj_lib::operation::Operation;
use jj_lib::ref_name::WorkspaceName;
use jj_lib::repo::{ReadonlyRepo, Repo as _, RepoLoaderError};
use jj_lib::revset::{ResolvedRevsetExpression, RevsetExpression, UserRevsetExpression};
use jj_lib::rewrite::RebaseOptions;
use jj_lib::working_copy::{self, LockedWorkingCopy, SnapshotOptions};
use jj_lib::workspace::{WorkingCopyFreshness, Workspace};

use crate::alias_trace::{AliasTrace, IMMUTABLE_HEADS};
use crate::git::GitExportFailure;
use crate::mutate::{self, flatten_chain, MutateError};
use crate::op_support::start_repo_transaction;
use crate::stale::StaleRecovery;
use crate::template::TemplateStartup;
use crate::warning::{self, WarningKind, Warnings};
use crate::wc_ops::{self, SnapshotStats};
use crate::GitImportResult;

// ── Public report and error types ─────────────────────────────────────────────────

/// What the implicit pre-verb snapshot did (Story 9.26) — the facts the CLI prints while
/// `workspace_helper` runs, as typed fields. Its WARNINGS (an immutable `@`, `.jjconflict`
/// files, refused files, …) ride the call's [`crate::Warning`] list instead (Story 9.32).
///
/// Every verb that runs the precondition leaves one behind; [`crate::Repo::take_precondition`]
/// hands it out, and [`crate::Repo::snapshot`] returns it directly. On a failed precondition it
/// is PARTIAL: every field up to the failing step is filled, the rest keep their defaults.
#[derive(Debug, Default)]
pub struct Precondition {
    /// Whether the head operation changed during the precondition — an operation was written,
    /// or the repo was reloaded at a newer working-copy operation. `jj util snapshot`'s own
    /// `was_snapshot_taken` (`cli/src/commands/util/snapshot.rs` @ v0.46.0).
    pub was_snapshot_taken: bool,
    /// What the snapshot could not record — the data behind the CLI's `print_snapshot_stats`
    /// warnings, which ride the call's warnings as `jj.snapshot_files_refused` /
    /// `jj.snapshot_paths_not_utf8`.
    pub snapshot_stats: SnapshotStats,
    /// Whether an `import git head` operation was written (colocated workspaces only).
    pub git_head_imported: bool,
    /// The CLI's "Reset the working copy parent to the new Git HEAD." — the head import moved
    /// `@` onto a new Git HEAD while a previous one existed.
    pub git_head_reset: bool,
    /// Descendants rebased by the head import (CLI: "Rebased {n} descendant commits.").
    /// Saturates at `u32::MAX`.
    pub git_head_rebased: u32,
    /// Descendants rebased onto the snapshotted `@` (CLI: "Rebased {n} descendant commits onto
    /// updated working copy."). Saturates at `u32::MAX`.
    pub snapshot_rebased: u32,
    /// The `import git refs` step's outcome, in [`crate::Repo::git_import`]'s shape. `Some`
    /// exactly when the step RAN (colocated workspaces) — even when it changed nothing, so refs
    /// that could not be imported still ride [`GitImportResult::failed_ref_names`]. `None`
    /// outside colocation. Without this workspace's `@` in the view its `mutation` has
    /// `working_copy_change_id: None`.
    pub git_refs: Option<GitImportResult>,
    /// Descendants rebased off commits the refs import rewrote (CLI: "Rebased {n} descendant
    /// commits off of commits rewritten from Git."). Saturates at `u32::MAX`.
    pub git_refs_rebased: u32,
    /// The ref exports that ran inside the precondition, merged. `None` when both lists are
    /// empty.
    pub finish: Option<FinishFacts>,
    /// What the stale-working-copy recovery did, when `snapshot.auto-update-stale = true`
    /// recovered a stale working copy before the verb ran (Story 9.23) — the facts the CLI
    /// prints ahead of the verb's own output. `None` whenever no recovery ran.
    pub stale_recovery: Option<StaleRecovery>,
}

/// The refs the colocated Git export could not write while the CLI finished a transaction
/// (`finish_transaction`, `cli/src/cli_util.rs:2347-2472` @ v0.46.0) — a warning there, never an
/// error (Story 9.26). The data behind the call's `jj.git_export_failed` warnings; the finish's
/// other warnings ride the call's [`crate::Warning`] list only (Story 9.32).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct FinishFacts {
    /// Bookmarks the colocated export could not write to Git.
    pub export_failed_bookmarks: Vec<GitExportFailure>,
    /// Tags the colocated export could not write to Git.
    pub export_failed_tags: Vec<GitExportFailure>,
}

impl FinishFacts {
    /// `Some(self)` unless every fact is at its default — the null-for-absence rule the wire
    /// form follows.
    pub(crate) fn into_option(self) -> Option<Self> {
        (self != Self::default()).then_some(self)
    }

    /// Folds `other` into `self`: the failure lists concatenate.
    pub(crate) fn merge(&mut self, other: Self) {
        self.export_failed_bookmarks.extend(other.export_failed_bookmarks);
        self.export_failed_tags.extend(other.export_failed_tags);
    }
}

/// Why the working copy is stale — the three refusals of the CLI's `handle_stale_working_copy`
/// (`cli/src/cli_util.rs:3011-3079` @ v0.46.0).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StaleCause {
    /// The working copy was not updated since an operation that rewrote `@` ("The working copy
    /// is stale (not updated since operation …)").
    Stale,
    /// The repo was loaded at an operation that is a SIBLING of the working copy's ("… seems to
    /// be a sibling of the working copy's operation …").
    SiblingOperation,
    /// The working copy's recorded operation does not exist ("Could not read working copy's
    /// operation.").
    OperationNotFound,
}

impl StaleCause {
    /// The stable token for this cause: `stale`, `sibling_operation` or `operation_not_found`.
    #[must_use]
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Stale => "stale",
            Self::SiblingOperation => "sibling_operation",
            Self::OperationNotFound => "operation_not_found",
        }
    }
}

impl std::fmt::Display for StaleCause {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Why the pre-verb snapshot failed (Story 9.26). No operation beyond the ones the partial
/// [`Precondition`] reports was written.
#[derive(Debug, thiserror::Error)]
pub enum PreconditionError {
    /// The working copy is stale — see [`StaleCause`] — and `snapshot.auto-update-stale` is
    /// `false`. Nothing is snapshotted or written. The remedy is
    /// [`crate::Repo::workspace_update_stale`], the CLI's `jj workspace update-stale`
    /// (`cli/src/cli_util.rs:615-766` @ v0.46.0); with `snapshot.auto-update-stale = true` the
    /// precondition runs that recovery itself instead of refusing (Story 9.23).
    #[error("stale working copy ({cause}): working copy at operation {working_copy_op_id}, repo at {repo_op_id}")]
    StaleWorkingCopy {
        /// Which of the CLI's three refusals applies.
        cause: StaleCause,
        /// Full hex id of the operation the working copy was last updated at.
        working_copy_op_id: String,
        /// Full hex id of the operation the repo was loaded at.
        repo_op_id: String,
    },
    /// The effective config could not be read, or a value a step reads has the wrong type (the
    /// key is named). Each is refused where the CLI reads it: the start-up environment (the
    /// fileset, revset and template alias tables, the `immutable_heads()` parse, the
    /// `revsets.short-prefixes` parse) before the Git import/export lock is taken; a broken summary
    /// template ([`crate::template::Templates::check_startup`]), then the snapshot knobs
    /// (`snapshot.auto-track`, `snapshot.max-new-file-size`) and a malformed Git import option
    /// under the lock, before the first step writes. A fault a later step reads (an immutable set
    /// that does not resolve or cannot be evaluated) leaves the operations committed before it, as
    /// in the CLI, and the partial [`Precondition`] says so.
    #[error("config error: {reason}")]
    Config {
        /// The CLI's text: it names the key, or the path in a read error's cause; a parse or
        /// wrong-typed value's file is in the hints.
        reason: String,
        /// The jj CLI's hint lines — a `remotes.<name>.*` pattern's parse hint, or "Check the
        /// config file: <path>" for a fault in a known file; empty otherwise.
        hints: Vec<String>,
        /// The setting or the file at fault, when one is known.
        fault: Option<Box<crate::ConfigFault>>,
    },
    /// The stale-working-copy recovery found the working copy's recorded tree differing from
    /// the stale `@`'s — another writer is at work (Story 9.23): the CLI's "Concurrent working
    /// copy operation. Try again." (`update_stale_working_copy`, `cli/src/cli_util.rs:3081-3107`
    /// @ v0.46.0). Nothing is checked out; a `reset git head` written before the check stays.
    #[error("concurrent working copy operation")]
    ConcurrentWorkingCopy,
    /// An underlying jj-lib failure — jj-lib's message, its source chain included.
    #[error("jj-lib error: {0}")]
    Backend(String),
}

impl PreconditionError {
    /// The jj CLI's error message for this refusal, verbatim without its `Error: ` /
    /// `Internal error: ` label (`cli/src/cli_util.rs:3041-3071` @ v0.46.0): a stale working
    /// copy's, naming operations by their 12-digit short ids; `None` otherwise.
    #[must_use]
    pub fn message(&self) -> Option<String> {
        let Self::StaleWorkingCopy {
            cause,
            working_copy_op_id,
            repo_op_id,
        } = self
        else {
            return None;
        };
        Some(match cause {
            StaleCause::Stale => format!(
                "The working copy is stale (not updated since operation {}).",
                short_op_id(working_copy_op_id)
            ),
            StaleCause::SiblingOperation => format!(
                "The repo was loaded at operation {}, which seems to be a sibling of the working copy's operation {}",
                short_op_id(repo_op_id),
                short_op_id(working_copy_op_id)
            ),
            StaleCause::OperationNotFound => "Could not read working copy's operation.".to_owned(),
        })
    }

    /// The jj CLI's hint lines for this refusal, verbatim and in the CLI's order (Story 9.56):
    /// a stale working copy's remedy (`cli/src/command_error.rs:292-323` @ v0.47.0) and a config
    /// fault's hints; none otherwise.
    #[must_use]
    pub fn hints(&self) -> Vec<String> {
        const SEE: &str = "See https://docs.jj-vcs.dev/latest/working-copy/#stale-working-copy for more information.";
        match self {
            Self::StaleWorkingCopy {
                cause,
                working_copy_op_id,
                ..
            } => vec![match cause {
                StaleCause::Stale => format!("Run `jj workspace update-stale` to update it.\n{SEE}"),
                StaleCause::SiblingOperation => {
                    let short = short_op_id(working_copy_op_id);
                    format!("Run `jj op integrate {short}` to add the working copy's operation to the operation log.")
                }
                StaleCause::OperationNotFound => format!("Run `jj workspace update-stale` to recover.\n{SEE}"),
            }],
            Self::Config { hints, .. } => hints.clone(),
            Self::ConcurrentWorkingCopy | Self::Backend(_) => Vec::new(),
        }
    }
}

/// The CLI's `short_operation_hash`: the first 12 hex digits.
fn short_op_id(hex: &str) -> &str {
    hex.get(..12).unwrap_or(hex)
}

impl From<MutateError> for PreconditionError {
    fn from(e: MutateError) -> Self {
        match e {
            MutateError::Config { reason, hints } => Self::Config {
                reason,
                hints,
                fault: None,
            },
            MutateError::ConcurrentWorkingCopy => Self::ConcurrentWorkingCopy,
            MutateError::Precondition(inner) => inner,
            MutateError::Backend(reason) => Self::Backend(reason),
            other => Self::Backend(other.to_string()),
        }
    }
}

impl From<crate::ConfigError> for PreconditionError {
    fn from(e: crate::ConfigError) -> Self {
        let crate::ConfigError::Load { reason, hints, fault } = e;
        Self::Config { reason, hints, fault }
    }
}

/// A jj-lib failure with its whole source chain, the way the CLI prints it.
pub(crate) fn backend(e: &(dyn std::error::Error + 'static)) -> PreconditionError {
    PreconditionError::Backend(flatten_chain(e))
}

/// Saturating `usize` → `u32`, like every other rebased count in this crate.
fn saturate(n: usize) -> u32 {
    u32::try_from(n).unwrap_or(u32::MAX)
}

// ── The Git import/export lock ────────────────────────────────────────────────────

/// Proof that `<repo_path>/git_import_export.lock` is held — the CLI's `GitImportExportLock`
/// (`cli/src/cli_util.rs:1011-1026` @ v0.46.0). Empty (`None`) outside a colocated workspace,
/// where the CLI takes no lock either. Dropping it releases the lock.
pub(crate) struct GitImportExportLock {
    _lock: Option<FileLock>,
}

/// Takes the Git import/export lock for a colocated workspace, BLOCKING until it is free
/// (`FileLock::lock`) — a concurrent CLI holding it is waited for, never reported as busy.
///
/// It is jj's own lock, taken exactly where the CLI takes it, so a Zanshin HEAD/ref
/// import-export and a CLI one never interleave.
///
/// # Errors
///
/// - [`MutateError::Backend`] — the lock file could not be created or locked.
pub(crate) fn lock_git_import_export(
    workspace: &Workspace,
    colocated: bool,
) -> Result<GitImportExportLock, MutateError> {
    let lock = if colocated {
        let lock_path = workspace.repo_path().join("git_import_export.lock");
        Some(FileLock::lock(lock_path).map_err(|e| {
            MutateError::Backend(format!(
                "Failed to take lock for Git import/export: {}",
                flatten_chain(&e)
            ))
        })?)
    } else {
        None
    };
    Ok(GitImportExportLock { _lock: lock })
}

/// Loads the head the way the CLI's `load_from_workspace` does — `resolve_operation`
/// (`cli/src/cli_util.rs:800-829` @ v0.46.0), then `load_at`: divergent operation heads are
/// reconciled as `reconcile divergent operations` IN THIS WORKSPACE (the operation names it).
/// jj-lib's own `RepoLoader::load_at_head` reconciles without a workspace name.
///
/// # Errors
///
/// - [`PreconditionError::Backend`] — the heads could not be read, merged or loaded.
pub(crate) fn load_head(workspace: &Workspace) -> Result<Arc<ReadonlyRepo>, PreconditionError> {
    reload_head(workspace).map_err(PreconditionError::Backend)
}

/// [`load_head`] for a caller with its own error type: every head load of a verb or read body
/// after the precondition, or of a no-snapshot read, is the CLI's (its every command loads the
/// head through `load_from_workspace`), so a divergent head is reconciled in this workspace,
/// not by jj-lib's nameless `load_at_head`.
///
/// # Errors
///
/// The failure's flattened source chain — the heads could not be read, merged or loaded.
pub(crate) fn reload_head(workspace: &Workspace) -> Result<Arc<ReadonlyRepo>, String> {
    let loader = workspace.repo_loader();
    let workspace_name = workspace.workspace_name();
    let op = pollster::block_on(op_heads_store::resolve_op_heads(
        loader.op_heads_store().as_ref(),
        loader.op_store(),
        async |op_heads| -> Result<Operation, RepoLoaderError> {
            let (merged, _num_rebased) = loader
                .merge_operations(
                    op_heads,
                    Some(workspace_name),
                    Some("reconcile divergent operations"),
                    [],
                )
                .await?;
            Ok(merged.operation().clone())
        },
    ))
    .map_err(|e| flatten_chain(&e))?;
    pollster::block_on(loader.load_at(&op)).map_err(|e| flatten_chain(&e))
}

// ── The start-up environment ─────────────────────────────────────────────────────

/// The part of the CLI's `WorkspaceCommandEnvironment::new` (`cli/src/cli_util.rs:961-991` @
/// v0.46.0) the precondition ports: the `[fileset-aliases]` table, the `[revset-aliases]` table
/// (with its builtin redefinitions), the `[template-aliases]` table, `ui.conflict-marker-style`,
/// then the `immutable_heads()` parse and the `revsets.short-prefixes` parse
/// (`reload_revset_expressions`, `:1083-1087`).
///
/// Built BEFORE the Git import/export lock, as `workspace_helper_with_stats` builds it (`:478`),
/// so a bad alias table, `immutable_heads()` alias or short-prefixes revset refuses without
/// waiting for a concurrent holder and writes nothing. The snapshot knobs are deliberately NOT
/// here: [`SnapshotConfig`] reads them where the CLI does, under the lock, before the first step.
pub(crate) struct CommandEnv {
    /// `::(immutable_heads() | root())` as the effective config defines it — parsed here,
    /// resolved only where a step needs it.
    pub(crate) immutable: Arc<UserRevsetExpression>,
    /// Finds the alias at fault when [`Self::immutable`] does not resolve or fails on evaluation.
    trace: AliasTrace,
    /// The template half — the `[template-aliases]` map and the short-prefixes expression the
    /// call's templates render with (Story 9.51).
    pub(crate) template_startup: TemplateStartup,
}

impl CommandEnv {
    /// Builds the start-up environment off `config` for `workspace`. Its warnings — the fileset,
    /// revset and template alias tables, the builtin redefinitions, the `immutable_heads()` and
    /// `revsets.short-prefixes` diagnostics — land in `sink` in the CLI's order, once per call
    /// (Story 9.32); the first fault in that order refuses.
    ///
    /// The `[fileset-aliases]` table is loaded with the revset config: the snapshot step's
    /// `snapshot.auto-track` parse loads it again, silently ([`Warnings::record_load`] is
    /// record-once).
    ///
    /// # Errors
    ///
    /// - [`PreconditionError::Config`] — an alias table is not a table, the effective config is
    ///   malformed, `ui.conflict-marker-style` is no style, the `immutable_heads()` alias does not
    ///   parse ("Invalid `revset-aliases.immutable_heads()`: …"), or `revsets.short-prefixes` is
    ///   not a string or does not parse ("Invalid `revsets.short-prefixes`: …").
    pub(crate) fn load(
        workspace: &Workspace,
        config: &StackedConfig,
        sink: &mut Warnings,
    ) -> Result<Self, PreconditionError> {
        let revset = crate::revset::revset_config(config, sink)?;
        let aliases = crate::template::load_aliases(config, sink)?;
        let conflict_marker_style = crate::config::conflict_marker_style(config)?;
        let immutable = crate::revset::immutable_expression(workspace, &revset, config, sink)?;
        let short_prefixes = crate::template::load_short_prefixes(
            (workspace.workspace_root(), workspace.workspace_name()),
            &revset,
            config,
            sink,
        )?;
        Ok(Self {
            immutable,
            trace: AliasTrace::new(workspace, revset, config),
            template_startup: TemplateStartup {
                aliases,
                short_prefixes,
                conflict_marker_style,
            },
        })
    }

    /// The CLI's start-up check of its summary templates
    /// ([`crate::template::Templates::check_startup`]) for a command in `workspace` that starts
    /// from `repo`. `config` is the one this environment was built from.
    ///
    /// # Errors
    ///
    /// - [`PreconditionError::Config`] — a template is broken.
    pub(crate) fn check_templates(
        &self,
        workspace: &Workspace,
        config: &StackedConfig,
        repo: &ReadonlyRepo,
        sink: &mut Warnings,
    ) -> Result<(), PreconditionError> {
        let templates = crate::template::Templates::new(config, &self.immutable, &self.template_startup, workspace);
        Ok(templates.check_startup(repo, sink)?)
    }

    /// [`crate::op_support::resolve_immutable`] for a step of the precondition, the error naming
    /// the setting.
    fn resolve_immutable(
        &self,
        repo: &dyn jj_lib::repo::Repo,
    ) -> Result<Arc<ResolvedRevsetExpression>, PreconditionError> {
        crate::op_support::resolve_immutable(repo, &self.immutable).map_err(|e| {
            let mut e = PreconditionError::from(e);
            if let PreconditionError::Config { fault, .. } = &mut e {
                *fault = self
                    .trace
                    .immutable_heads_failure(repo, None, IMMUTABLE_HEADS)
                    .and_then(|found| found.fault);
            }
            e
        })
    }
}

/// What a verb carries out of a successful precondition: the effective config it was read
/// from, the parsed immutable set and template start-up a verb reuses rather than re-loading, the
/// pre-verb snapshot's raw stats, and the call's warning collector (Story 9.32).
pub(crate) struct VerbContext {
    /// The effective config stack the precondition read.
    pub(crate) config: StackedConfig,
    /// `::(immutable_heads() | root())` as that config defines it.
    pub(crate) immutable: Arc<UserRevsetExpression>,
    /// The start-up environment's template half — what the call's [`crate::template::Templates`]
    /// render with.
    pub(crate) template_startup: TemplateStartup,
    /// Whether the working copy is shared with a Git work tree.
    pub(crate) colocated: bool,
    /// jj-lib's own stats of the pre-verb snapshot — `file track` merges them into its own.
    pub(crate) auto_stats: working_copy::SnapshotStats,
    /// The call's warnings so far — the precondition's, then the verb's own. [`crate::Repo`]
    /// hands the collector in and takes it back after the verb, on every path.
    pub(crate) warnings: Warnings,
}

impl VerbContext {
    /// Assembles the context from the start-up environment the precondition built.
    pub(crate) fn new(
        config: StackedConfig,
        env: CommandEnv,
        colocated: bool,
        auto_stats: working_copy::SnapshotStats,
        warnings: Warnings,
    ) -> Self {
        Self {
            config,
            immutable: env.immutable,
            template_startup: env.template_startup,
            colocated,
            auto_stats,
            warnings,
        }
    }

    /// The call's [`crate::template::Templates`] in `workspace` — what a plan fn's rewritability
    /// guard renders its summary hint with.
    pub(crate) fn templates(&self, workspace: &Workspace) -> crate::template::Templates<'_> {
        crate::template::Templates::new(&self.config, &self.immutable, &self.template_startup, workspace)
    }
}

// ── The precondition ─────────────────────────────────────────────────────────────

/// Takes the lock, loads the head, checks the summary templates, loads the [`SnapshotConfig`] and
/// runs [`snapshot_locked`] — the body of the CLI's `workspace_helper_with_stats` after its
/// start-up environment `env` is built (`cli_util.rs:473-518` @ v0.47.0: `env` at `:478` before
/// the lock, the snapshot config at `:493` under it, before any step).
///
/// On a stale working copy it reads `snapshot.auto-update-stale` — there and only there, under
/// the held lock (`cli_util.rs:497-512`), so a wrong type is a config fault only on a stale
/// working copy. `false` refuses; `true` runs the recovery ([`crate::stale::recover`]) under the
/// same lock, records it in [`Precondition::stale_recovery`] and returns the recovery's merged
/// stats, so the verb continues on the recovered state. [`Precondition::was_snapshot_taken`] is
/// then the CLI's `changed`: whether the head moved off the operation loaded here — also when the
/// recovery FAILS after writing operations (a `snapshot working copy`, a `reset git head`), read
/// from the operation heads against the operation loaded here as on any failed step (Story 9.53).
///
/// Fills `report` and `sink` as it goes, so a failure leaves the partial facts behind. Returns
/// jj-lib's raw snapshot stats, which `file track` merges into its own
/// (`print_track_snapshot_stats`). The lock is released on return.
///
/// # Errors
///
/// Anything [`CommandEnv::check_templates`] or [`SnapshotConfig::load`] returns — a broken
/// summary template, a wrong-typed snapshot knob or malformed Git
/// import option, refused before any step writes — anything [`snapshot_impl`] or
/// [`crate::stale::recover`] returns, [`PreconditionError::Config`] for a wrong-typed
/// `snapshot.auto-update-stale`, and [`PreconditionError::Backend`] for the lock or the head load.
pub(crate) fn run(
    workspace: &mut Workspace,
    config: &StackedConfig,
    env: &CommandEnv,
    colocated: bool,
    report: &mut Precondition,
    sink: &mut Warnings,
) -> Result<working_copy::SnapshotStats, PreconditionError> {
    let lock = lock_git_import_export(workspace, colocated)?;
    let repo = load_head(workspace)?;
    let loaded_op_id = repo.op_id().clone();
    env.check_templates(workspace, config, &repo, sink)?;
    let snapshot = SnapshotConfig::load(workspace, config, colocated, sink)?;
    let ctx = StepCtx {
        snapshot: &snapshot,
        env,
        colocated,
        lock: &lock,
    };
    match snapshot_locked(workspace, repo, &ctx, report, sink) {
        Ok((_, stats)) => Ok(stats),
        Err(stale @ PreconditionError::StaleWorkingCopy { .. }) => {
            if !crate::config::snapshot_auto_update_stale(config)? {
                return Err(stale);
            }
            let (recovery, stats) = crate::stale::recover(workspace, &ctx, report, sink)
                .inspect_err(|_| note_heads_moved(workspace, &loaded_op_id, report))?;
            report.was_snapshot_taken = recovery.op_id.0 != loaded_op_id.hex();
            report.stale_recovery = Some(recovery);
            Ok(stats)
        }
        Err(e) => Err(e),
    }
}

/// [`snapshot_impl`] on `repo` under the held `ctx.lock`, with [`Precondition::was_snapshot_taken`]
/// set from whether the head moved off `repo`'s operation — the body the verb precondition
/// ([`run`]) and the conversions' `maybe_snapshot` share.
///
/// When a step fails, the flag comes from a READ of the operation heads — `false` only while
/// they are exactly `repo`'s operation — and nothing more is written: divergent heads stay
/// divergent until a later head load reconciles them — the next precondition's [`load_head`] in
/// this workspace, as the CLI's next command does.
///
/// # Errors
///
/// Anything [`snapshot_impl`] returns.
pub(crate) fn snapshot_locked(
    workspace: &mut Workspace,
    repo: Arc<ReadonlyRepo>,
    ctx: &StepCtx<'_>,
    report: &mut Precondition,
    sink: &mut Warnings,
) -> Result<(Arc<ReadonlyRepo>, working_copy::SnapshotStats), PreconditionError> {
    let loaded_op_id = repo.op_id().clone();
    match snapshot_impl(workspace, repo, ctx, report, sink) {
        Ok((repo, stats)) => {
            report.was_snapshot_taken = repo.op_id() != &loaded_op_id;
            Ok((repo, stats))
        }
        Err(e) => {
            // A later step failed after an earlier one may have committed (e.g. `import git
            // head`, then a snapshot jj-lib refuses): the partial report says so.
            note_heads_moved(workspace, &loaded_op_id, report);
            Err(e)
        }
    }
}

/// After a failed step: sets [`Precondition::was_snapshot_taken`] from a READ of the operation
/// heads — `false` only while they are exactly `loaded_op_id`. The heads are only read — loading
/// them would merge divergent heads and write an unnamed reconcile, where the CLI returns the
/// error and writes nothing more (`cli_util.rs:498` @ v0.46.0). An unreadable store leaves the
/// flag as it was.
fn note_heads_moved(workspace: &Workspace, loaded_op_id: &jj_lib::op_store::OperationId, report: &mut Precondition) {
    let op_heads = workspace.repo_loader().op_heads_store().get_op_heads();
    if let Ok(heads) = pollster::block_on(op_heads) {
        report.was_snapshot_taken = heads.as_slice() != std::slice::from_ref(loaded_op_id);
    }
}

/// Port of `snapshot_impl` (`cli/src/cli_util.rs:1438-1464` @ v0.47.0): colocated → import the
/// Git HEAD, then snapshot, then import (or export) the Git refs; otherwise the snapshot alone.
///
/// `ctx.lock` must be the held [`GitImportExportLock`]; every step runs under it. `ctx.snapshot`
/// holds every knob the steps read, loaded before the first one. The steps' warnings land in
/// `sink` in the CLI's print order (Story 9.32).
///
/// # Errors
///
/// - [`PreconditionError::StaleWorkingCopy`] — see [`StaleCause`].
/// - [`PreconditionError::Config`] — the immutable set could not be resolved or evaluated; the operations
///   written before the failing step stay.
/// - [`PreconditionError::Backend`] — any underlying jj-lib failure.
pub(crate) fn snapshot_impl(
    workspace: &mut Workspace,
    repo: Arc<ReadonlyRepo>,
    ctx: &StepCtx<'_>,
    report: &mut Precondition,
    sink: &mut Warnings,
) -> Result<(Arc<ReadonlyRepo>, working_copy::SnapshotStats), PreconditionError> {
    let mut facts = FinishFacts::default();
    let result = snapshot_steps(workspace, repo, ctx, report, &mut facts, sink);
    report.finish = facts.into_option();
    result
}

/// The three steps, with the finish facts collected separately so [`snapshot_impl`] can record
/// them on the error path too.
fn snapshot_steps(
    workspace: &mut Workspace,
    repo: Arc<ReadonlyRepo>,
    ctx: &StepCtx<'_>,
    report: &mut Precondition,
    facts: &mut FinishFacts,
    sink: &mut Warnings,
) -> Result<(Arc<ReadonlyRepo>, working_copy::SnapshotStats), PreconditionError> {
    let repo = if ctx.colocated {
        import_git_head(workspace, repo, ctx, report, facts, sink)?
    } else {
        repo
    };
    let (repo, stats) = snapshot_working_copy(workspace, repo, ctx, report, facts, sink)?;
    let repo = match &ctx.snapshot.git_import {
        Some(options) => import_export_git_refs(workspace, repo, options, ctx, report, facts, sink)?,
        None => repo,
    };
    Ok((repo, stats))
}

/// The config the steps read — the CLI's `SnapshotConfig` (`jj-frontend` `runner.rs:178-205` @
/// v0.47.0), loaded by `load_snapshot_config` (`cli/src/cli_util.rs:1765-1788`) BEFORE
/// `snapshot_impl` (`:493`, `:662`, `:778`, `:1473`): a fault in any knob refuses before
/// `import git head` or any other step writes an operation.
pub(crate) struct SnapshotConfig {
    /// `snapshot.auto-track` as a matcher.
    auto_tracking: Box<dyn Matcher>,
    /// The ignore files beyond the working copy's own `.gitignore`s.
    base_ignores: Arc<GitIgnoreFile>,
    /// `snapshot.max-new-file-size`.
    max_new_file_size: u64,
    /// The Git import options — `Some` exactly in a colocated workspace, the refs step's trigger.
    git_import: Option<git::GitImportOptions>,
}

impl SnapshotConfig {
    /// Reads the knobs off `config` in the CLI's order: `snapshot.auto-track` (its aliases'
    /// warnings into `sink`), the ignore files, `snapshot.max-new-file-size`, then — colocated
    /// only — the Git import options.
    ///
    /// # Errors
    ///
    /// - [`PreconditionError::Config`] — a knob has the wrong type, `snapshot.auto-track` does
    ///   not parse, or (colocated) a Git import option is malformed.
    /// - [`PreconditionError::Backend`] — an ignore file could not be read.
    pub(crate) fn load(
        workspace: &Workspace,
        config: &StackedConfig,
        colocated: bool,
        sink: &mut Warnings,
    ) -> Result<Self, PreconditionError> {
        let auto_tracking = wc_ops::auto_tracking_matcher(config, sink)?;
        let base_ignores = wc_ops::base_ignores(workspace)?;
        let max_new_file_size = crate::config::snapshot_max_new_file_size(config)?;
        let git_import = colocated
            .then(|| crate::config::git_import_options(config))
            .transpose()?;
        Ok(Self {
            auto_tracking,
            base_ignores,
            max_new_file_size,
            git_import,
        })
    }

    /// `SnapshotConfig::snapshot_options` (`runner.rs:196-204`).
    fn options(&self) -> SnapshotOptions<'_> {
        SnapshotOptions {
            base_ignores: Arc::clone(&self.base_ignores),
            progress: None,
            start_tracking_matcher: self.auto_tracking.as_ref(),
            force_tracking_matcher: &NothingMatcher,
            max_new_file_size: self.max_new_file_size,
        }
    }
}

/// What every step needs besides the workspace and the repo.
pub(crate) struct StepCtx<'a> {
    /// The snapshot knobs and Git import options, loaded before the first step.
    pub(crate) snapshot: &'a SnapshotConfig,
    /// The start-up environment, built before the lock.
    pub(crate) env: &'a CommandEnv,
    /// Whether the working copy is shared with a Git work tree.
    pub(crate) colocated: bool,
    /// The held Git import/export lock every step runs under.
    pub(crate) lock: &'a GitImportExportLock,
}

impl StepCtx<'_> {
    fn finish_ctx(&self) -> mutate::FinishCtx<'_> {
        mutate::FinishCtx {
            immutable: &self.env.immutable,
            trace: Some(&self.env.trace),
            colocated: self.colocated,
            _lock: self.lock,
        }
    }
}

/// Port of `import_git_head` (`cli/src/cli_util.rs:1380-1445` @ v0.46.0).
///
/// When this workspace's Git HEAD (the worktree at its root — jj tracks HEAD per workspace
/// since 0.45) moved to a commit, `@` is checked out onto it (the old `@` abandoned if
/// discardable) and the working-copy STATE is reset to the new `@` WITHOUT touching a file —
/// the files are presumably what the `git` command that moved HEAD left behind. When HEAD was
/// deleted, only the descendants are rebased and the transaction finishes normally. Nothing is
/// written when the import changed nothing.
fn import_git_head(
    workspace: &mut Workspace,
    repo: Arc<ReadonlyRepo>,
    ctx: &StepCtx<'_>,
    report: &mut Precondition,
    facts: &mut FinishFacts,
    sink: &mut Warnings,
) -> Result<Arc<ReadonlyRepo>, PreconditionError> {
    let workspace_name = workspace.workspace_name().to_owned();
    let workspace_root = workspace.workspace_root().to_owned();
    let mut tx = start_repo_transaction(&repo, &workspace_name);
    pollster::block_on(git::import_head(tx.repo_mut(), &workspace_name, &workspace_root)).map_err(|e| backend(&e))?;
    if !tx.repo().has_changes() {
        return Ok(repo);
    }

    let old_git_head_present = repo.view().git_head(&workspace_name).is_present();
    let new_git_head = tx.repo().view().git_head(&workspace_name).clone();
    if let Some(new_git_head_id) = new_git_head.as_normal() {
        let new_git_head_commit = tx.repo().store().get_commit(new_git_head_id).map_err(|e| backend(&e))?;
        let wc_commit = pollster::block_on(tx.repo_mut().check_out(workspace_name, &new_git_head_commit))
            .map_err(|e| backend(&e))?;
        let mut locked_ws = pollster::block_on(workspace.start_working_copy_mutation()).map_err(|e| backend(&e))?;
        pollster::block_on(locked_ws.locked_wc().reset(&wc_commit)).map_err(|e| backend(&e))?;
        let num_rebased = pollster::block_on(tx.repo_mut().rebase_descendants()).map_err(|e| backend(&e))?;
        let new_repo = pollster::block_on(tx.commit("import git head")).map_err(|e| backend(&e))?;
        pollster::block_on(locked_ws.finish(new_repo.op_id().clone())).map_err(|e| backend(&e))?;
        report.git_head_imported = true;
        report.git_head_rebased = saturate(num_rebased);
        report.git_head_reset = old_git_head_present;
        Ok(new_repo)
    } else {
        let num_rebased = pollster::block_on(tx.repo_mut().rebase_descendants()).map_err(|e| backend(&e))?;
        let finish = mutate::finish_transaction(workspace, tx, "import git head", &ctx.finish_ctx(), sink)?;
        report.git_head_imported = true;
        report.git_head_rebased = saturate(num_rebased);
        facts.merge(finish.facts);
        Ok(finish.repo)
    }
}

/// Port of `snapshot_working_copy` (`cli/src/cli_util.rs:2187-2316` @ v0.47.0) — also the stale
/// recovery's first step, on a repo loaded at the working copy's own operation (Story 9.23).
///
/// The snapshot knobs come from `ctx.snapshot`, loaded before the first step. Locks the working
/// copy, settles its freshness ([`handle_stale_working_copy`]),
/// snapshots, and — only when the tree changed — writes `snapshot working copy`
/// (`is_snapshot = true`): `@` rewritten with the new tree, or, when `@` is immutable, a NEW
/// commit on top of it. In a colocated workspace the change is exported to Git inside the same
/// transaction. The working copy is ALWAYS finished at the resulting operation, which writes
/// nothing when neither the tree state nor the operation id changed
/// (`local_working_copy.rs:2922-2948` @ 0.44.0).
pub(crate) fn snapshot_working_copy(
    workspace: &mut Workspace,
    repo: Arc<ReadonlyRepo>,
    ctx: &StepCtx<'_>,
    report: &mut Precondition,
    facts: &mut FinishFacts,
    sink: &mut Warnings,
) -> Result<(Arc<ReadonlyRepo>, working_copy::SnapshotStats), PreconditionError> {
    let workspace_name = workspace.workspace_name().to_owned();
    let workspace_root = workspace.workspace_root().to_owned();
    let options = ctx.snapshot.options();
    let mut locked_ws = pollster::block_on(workspace.start_working_copy_mutation()).map_err(|e| backend(&e))?;
    let Some((mut repo, wc_commit)) =
        handle_stale_working_copy(locked_ws.locked_wc(), Arc::clone(&repo), &workspace_name)?
    else {
        // The workspace is gone from the view: the CLI skips the snapshot and drops the lock
        // without finishing.
        return Ok((repo, working_copy::SnapshotStats::default()));
    };
    let (new_tree, stats) = pollster::block_on(locked_ws.locked_wc().snapshot(&options)).map_err(|e| backend(&e))?;
    report.snapshot_stats = wc_ops::project_stats(&stats);

    if new_tree.tree_ids_and_labels() != wc_commit.tree().tree_ids_and_labels() {
        let ws = (workspace_name.as_ref(), workspace_root.as_path());
        let (new_repo, num_rebased) = commit_snapshot(&repo, ws, &wc_commit, &new_tree, ctx, facts, sink)?;
        repo = new_repo;
        report.snapshot_rebased = saturate(num_rebased);
    }

    if ctx.colocated && has_jjconflict_entries(&new_tree)? {
        sink.push(WarningKind::JjconflictFilesPresent, warning::JJCONFLICT_FILES);
    }

    pollster::block_on(locked_ws.finish(repo.op_id().clone())).map_err(|e| backend(&e))?;
    Ok((repo, stats))
}

/// The transaction half of [`snapshot_working_copy`]: record `new_tree` as `@`'s content in
/// the workspace `(name, root)` — the root is the git worktree a colocated export writes to.
/// Returns the new repo and how many descendants were rebased onto the new `@`.
fn commit_snapshot(
    repo: &Arc<ReadonlyRepo>,
    (workspace_name, workspace_root): (&WorkspaceName, &Path),
    wc_commit: &Commit,
    new_tree: &MergedTree,
    ctx: &StepCtx<'_>,
    facts: &mut FinishFacts,
    sink: &mut Warnings,
) -> Result<(Arc<ReadonlyRepo>, usize), PreconditionError> {
    let mut tx = start_repo_transaction(repo, workspace_name);
    tx.set_is_snapshot(true);
    let wc_immutable = {
        let immutable = ctx.env.resolve_immutable(tx.repo())?;
        let set = immutable
            .intersection(&RevsetExpression::commit(wc_commit.id().clone()))
            .evaluate(tx.repo())
            .map_err(|e| ctx.env.trace.step_error(tx.repo(), flatten_chain(&e)))?;
        !pollster::block_on(set.is_empty()).map_err(|e| backend(&e))?
    };
    let mut_repo = tx.repo_mut();
    let new_wc_commit = if wc_immutable {
        let new_wc_commit = pollster::block_on(
            mut_repo
                .new_commit(vec![wc_commit.id().clone()], new_tree.clone())
                .write(),
        )
        .map_err(|e| backend(&e))?;
        sink.push(WarningKind::WorkingCopyImmutable, warning::WC_IS_IMMUTABLE);
        new_wc_commit
    } else {
        pollster::block_on(async {
            mut_repo
                .rewrite_commit(wc_commit)
                .await
                .set_tree(new_tree.clone())
                .write()
                .await
        })
        .map_err(|e| backend(&e))?
    };
    mut_repo
        .set_wc_commit(workspace_name.to_owned(), new_wc_commit.id().clone())
        .map_err(|e| backend(&e))?;
    let num_rebased = pollster::block_on(mut_repo.rebase_descendants()).map_err(|e| backend(&e))?;

    if ctx.colocated {
        // `cli_util.rs:2266-2279` @ v0.47.0: jj-lib's `reset_head` resets HEAD and the index for a
        // new `@` on top of an immutable one, and only updates intent-to-add entries for a
        // rewritten tree, keeping the staged changes.
        mutate::try_reset_git_head(
            mut_repo,
            workspace_name,
            workspace_root,
            (Some(wc_commit), &new_wc_commit),
            sink,
        )?;
        mutate::export_refs_into(mut_repo, facts, sink)?;
    }
    let repo = pollster::block_on(tx.commit("snapshot working copy")).map_err(|e| backend(&e))?;
    Ok((repo, num_rebased))
}

/// Whether `tree` has no conflict and has a `.jjconflict-side-0` directory, which every conflict
/// the Git backend writes has — the CLI's colocated warning condition (`cli_util.rs:1941-1948`
/// @ v0.48.0).
fn has_jjconflict_entries(tree: &MergedTree) -> Result<bool, PreconditionError> {
    if tree.has_conflict() {
        return Ok(false);
    }
    let side = jj_lib::repo_path::RepoPath::from_internal_string(".jjconflict-side-0").map_err(|e| backend(&e))?;
    pollster::block_on(tree.has_dir(side)).map_err(|e| backend(&e))
}

/// Port of `import_export_git_refs` (`cli/src/cli_util.rs:1720-1770` @ v0.48.0): import the Git
/// refs with `options` (`git.*` plus `remotes.<name>.auto-track-bookmarks`, loaded with the
/// other knobs before the first step). When that changed anything, rebase the MUTABLE
/// descendants (immutable set resolved against the BASE repo, `rebase_mutable_descendants`) and
/// finish the transaction as `import git refs`. When it changed nothing, reset Git HEAD to `@`'s
/// parent and export jj's refs to Git (jj #10478) — the failed refs warn `jj.git_export_failed`
/// and land in [`Precondition::finish`] — and commit `export git refs` only when the HEAD reset
/// or the export changed the view.
///
/// The report's [`Precondition::git_refs`] is set whenever the step runs; its `mutation` names
/// the `import git refs` or `export git refs` operation, or the step's starting head when neither
/// was written. Without this workspace's `@` in the view (forgotten elsewhere, or a view restored
/// to the root operation) its `working_copy_change_id` is `None`.
fn import_export_git_refs(
    workspace: &mut Workspace,
    repo: Arc<ReadonlyRepo>,
    options: &git::GitImportOptions,
    ctx: &StepCtx<'_>,
    report: &mut Precondition,
    facts: &mut FinishFacts,
    sink: &mut Warnings,
) -> Result<Arc<ReadonlyRepo>, PreconditionError> {
    let workspace_name = workspace.workspace_name().to_owned();
    let mut tx = start_repo_transaction(&repo, &workspace_name);
    let stats = pollster::block_on(git::import_refs(tx.repo_mut(), options)).map_err(|e| backend(&e))?;
    // `print_git_import_stats_summary`, right after the import (`cli_util.rs:1583`).
    sink.extend(warning::git_import_failed(&stats));
    if !tx.repo().has_changes() {
        // `cli_util.rs:1736-1755` @ v0.48.0: Git HEAD follows `@` here too, so an `@` that moved
        // without it is exported.
        let wc_commit = tx
            .repo()
            .view()
            .get_wc_commit_id(&workspace_name)
            .map(|id| tx.repo().store().get_commit(id))
            .transpose()
            .map_err(|e| backend(&e))?;
        if let Some(wc_commit) = &wc_commit {
            mutate::try_reset_git_head(
                tx.repo_mut(),
                &workspace_name,
                workspace.workspace_root(),
                (Some(wc_commit), wc_commit),
                sink,
            )?;
        }
        mutate::export_refs_into(tx.repo_mut(), facts, sink)?;
        let exported = tx.repo().has_changes();
        let repo = if exported {
            pollster::block_on(tx.commit("export git refs")).map_err(|e| backend(&e))?
        } else {
            repo
        };
        let mut mutation = mutate::no_op_result(&workspace_name, &repo)?;
        mutation.committed = exported;
        report.git_refs = Some(crate::git::project_import(&stats, &repo, false, mutation));
        return Ok(repo);
    }

    let immutable = ctx.env.resolve_immutable(tx.base_repo().as_ref())?;
    let mut num_rebased = 0_usize;
    pollster::block_on(
        tx.repo_mut()
            .rebase_descendants_with_options(&immutable, &RebaseOptions::default(), |_, _| num_rebased += 1),
    )
    .map_err(
        // Resolved over the base, evaluated over the import: the set can fail in either.
        |e| match ctx.env.trace.step_error(tx.repo(), flatten_chain(&e)) {
            PreconditionError::Backend(reason) => ctx.env.trace.step_error(repo.as_ref(), reason),
            found => found,
        },
    )?;
    report.git_refs_rebased = saturate(num_rebased);
    let finish = mutate::finish_transaction(workspace, tx, "import git refs", &ctx.finish_ctx(), sink)?;
    let mutation = mutate::mutation_result(&finish, Vec::new(), Vec::new());
    report.git_refs = Some(crate::git::project_import(&stats, &finish.repo, true, mutation));
    facts.merge(finish.facts);
    Ok(finish.repo)
}

/// Port of `handle_stale_working_copy` (`cli/src/cli_util.rs:3011-3079` @ v0.46.0).
///
/// Returns `None` when the workspace has no `@` in the view (it was deleted), otherwise the repo
/// to snapshot against — reloaded at the working copy's operation when that one is NEWER
/// (`Updated`) — and its `@`.
fn handle_stale_working_copy(
    locked_wc: &mut dyn LockedWorkingCopy,
    repo: Arc<ReadonlyRepo>,
    workspace_name: &WorkspaceName,
) -> Result<Option<(Arc<ReadonlyRepo>, Commit)>, PreconditionError> {
    let get_wc_commit = |repo: &ReadonlyRepo| -> Result<Option<Commit>, PreconditionError> {
        repo.view()
            .get_wc_commit_id(workspace_name)
            .map(|id| repo.store().get_commit(id))
            .transpose()
            .map_err(|e| backend(&e))
    };
    let Some(wc_commit) = get_wc_commit(&repo)? else {
        return Ok(None);
    };
    let old_op_id = locked_wc.old_operation_id().clone();
    let stale = |cause: StaleCause| PreconditionError::StaleWorkingCopy {
        cause,
        working_copy_op_id: old_op_id.hex(),
        repo_op_id: repo.op_id().hex(),
    };
    match pollster::block_on(WorkingCopyFreshness::check_stale(locked_wc, &wc_commit, &repo)) {
        Ok(WorkingCopyFreshness::Fresh) => Ok(Some((repo, wc_commit))),
        Ok(WorkingCopyFreshness::Updated(wc_operation)) => {
            let repo = pollster::block_on(repo.reload_at(&wc_operation)).map_err(|e| backend(&e))?;
            Ok(get_wc_commit(&repo)?.map(|wc_commit| (repo, wc_commit)))
        }
        Ok(WorkingCopyFreshness::WorkingCopyStale) => Err(stale(StaleCause::Stale)),
        Ok(WorkingCopyFreshness::SiblingOperation) => Err(stale(StaleCause::SiblingOperation)),
        Err(OpStoreError::ObjectNotFound { .. }) => Err(stale(StaleCause::OperationNotFound)),
        Err(e) => Err(backend(&e)),
    }
}

#[cfg(test)]
mod tests {
    use super::{FinishFacts, PreconditionError, StaleCause};
    use crate::git::GitExportFailure;
    use crate::mutate::MutateError;

    /// Story 9.56: only a stale working copy carries a hint — one per cause, the sibling one
    /// naming the working copy's operation by its 12-digit short id.
    #[test]
    fn only_a_stale_working_copy_carries_a_hint() {
        let stale = |cause| PreconditionError::StaleWorkingCopy {
            cause,
            working_copy_op_id: format!("abcdef012345{}", "0".repeat(116)),
            repo_op_id: "1".repeat(128),
        };
        assert!(stale(StaleCause::Stale).hints()[0].starts_with("Run `jj workspace update-stale` to update it.\nSee "));
        assert_eq!(
            stale(StaleCause::SiblingOperation).hints(),
            ["Run `jj op integrate abcdef012345` to add the working copy's operation to the operation log."]
        );
        assert!(stale(StaleCause::OperationNotFound).hints()[0]
            .starts_with("Run `jj workspace update-stale` to recover.\nSee "));
        let config = PreconditionError::Config {
            reason: String::new(),
            hints: vec!["h".to_owned()],
            fault: None,
        };
        assert_eq!(config.hints(), ["h"], "a config fault carries its own hints");
        for e in [
            PreconditionError::Config {
                reason: String::new(),
                hints: Vec::new(),
                fault: None,
            },
            PreconditionError::ConcurrentWorkingCopy,
            PreconditionError::Backend(String::new()),
        ] {
            assert!(e.hints().is_empty(), "{e:?}");
        }
    }

    /// Fix run 10.2–10.5: a stale working copy carries the CLI's message per cause, naming the
    /// operations by their 12-digit short ids; no other refusal carries one.
    #[test]
    fn only_a_stale_working_copy_carries_the_cli_message() {
        let stale = |cause| PreconditionError::StaleWorkingCopy {
            cause,
            working_copy_op_id: format!("abcdef012345{}", "0".repeat(116)),
            repo_op_id: format!("0123456789ab{}", "1".repeat(116)),
        };
        assert_eq!(
            stale(StaleCause::Stale).message().as_deref(),
            Some("The working copy is stale (not updated since operation abcdef012345).")
        );
        assert_eq!(
            stale(StaleCause::SiblingOperation).message().as_deref(),
            Some("The repo was loaded at operation 0123456789ab, which seems to be a sibling of the working copy's operation abcdef012345")
        );
        assert_eq!(
            stale(StaleCause::OperationNotFound).message().as_deref(),
            Some("Could not read working copy's operation.")
        );
        for e in [
            PreconditionError::Config {
                reason: String::new(),
                hints: Vec::new(),
                fault: None,
            },
            PreconditionError::ConcurrentWorkingCopy,
            PreconditionError::Backend(String::new()),
        ] {
            assert_eq!(e.message(), None, "{e:?}");
        }
        assert_eq!(super::short_op_id("abc"), "abc");
    }

    fn failure(name: &str) -> GitExportFailure {
        GitExportFailure {
            name: name.to_owned(),
            remote: "git".to_owned(),
            reason: "r".to_owned(),
        }
    }

    #[test]
    fn default_finish_facts_are_absent_and_anything_else_is_present() {
        assert_eq!(FinishFacts::default().into_option(), None);
        let facts = FinishFacts {
            export_failed_tags: vec![failure("t")],
            ..FinishFacts::default()
        };
        assert_eq!(facts.clone().into_option(), Some(facts));
    }

    #[test]
    fn merged_finish_facts_concatenate_the_failures() {
        let mut facts = FinishFacts {
            export_failed_bookmarks: vec![failure("a")],
            ..FinishFacts::default()
        };
        facts.merge(FinishFacts {
            export_failed_bookmarks: vec![failure("b")],
            export_failed_tags: vec![failure("t")],
        });
        assert_eq!(
            facts,
            FinishFacts {
                export_failed_bookmarks: vec![failure("a"), failure("b")],
                export_failed_tags: vec![failure("t")],
            }
        );
    }

    #[test]
    fn stale_causes_render_as_their_stable_tokens() {
        assert_eq!(StaleCause::Stale.to_string(), "stale");
        assert_eq!(StaleCause::SiblingOperation.to_string(), "sibling_operation");
        assert_eq!(StaleCause::OperationNotFound.as_str(), "operation_not_found");
    }

    /// A mutation-side failure inside the precondition keeps its class: config stays config,
    /// a nested precondition error is unwrapped, everything else is a backend failure.
    #[test]
    fn mutate_errors_map_onto_the_precondition_taxonomy() {
        assert!(matches!(
            PreconditionError::from(MutateError::Config { reason: "k".to_owned(), hints: vec!["h".to_owned()] }),
            PreconditionError::Config { reason, hints, .. } if reason == "k" && hints == ["h"]
        ));
        assert!(matches!(
            PreconditionError::from(MutateError::Backend("b".to_owned())),
            PreconditionError::Backend(reason) if reason == "b"
        ));
        assert!(matches!(
            PreconditionError::from(MutateError::Precondition(PreconditionError::Backend("n".to_owned()))),
            PreconditionError::Backend(reason) if reason == "n"
        ));
        assert!(matches!(
            PreconditionError::from(MutateError::ConcurrentWorkingCopy),
            PreconditionError::ConcurrentWorkingCopy
        ));
        assert!(matches!(
            PreconditionError::from(MutateError::NotAGitRepo),
            PreconditionError::Backend(reason) if reason == "not a git repository"
        ));
        assert!(matches!(
            PreconditionError::from(crate::ConfigError::Load { reason: "c".to_owned(), hints: vec!["h".to_owned()], fault: None }),
            PreconditionError::Config { reason, hints, .. } if reason == "c" && hints == ["h"]
        ));
    }

    /// A colocated repo whose Git import/export lock file cannot be created refuses with the
    /// lock's backend error.
    #[test]
    fn an_unlockable_git_import_export_lock_is_a_backend_error() {
        test_helpers::pin_test_env();
        let tmp = tempfile::TempDir::new().expect("tempdir");
        let repo = crate::Repo::init(&crate::InitOptions {
            path: std::path::PathBuf::from(tmp.path()),
            ..Default::default()
        })
        .result
        .expect("init");
        std::fs::create_dir(repo.workspace().repo_path().join("git_import_export.lock")).expect("lock dir");
        let result = super::lock_git_import_export(repo.workspace(), true);
        assert!(
            matches!(&result, Err(MutateError::Backend(reason))
                if reason.starts_with("Failed to take lock for Git import/export:")),
            "{:?}",
            result.err()
        );
    }

    /// A snapshot step that fails while the operation heads are divergent writes no reconcile
    /// operation of its own — the CLI returns the step's error and leaves the heads for its next
    /// command (`cli_util.rs:494-514` @ v0.47.0) — and the partial report still says the head moved.
    /// The next precondition's head load then reconciles them, naming this workspace.
    #[test]
    fn a_failed_step_leaves_divergent_heads_unreconciled() {
        use jj_lib::repo::Repo as _;

        test_helpers::pin_test_env();
        let tmp = tempfile::TempDir::new().expect("tempdir");
        let mut repo = crate::Repo::init(&crate::InitOptions {
            path: std::path::PathBuf::from(tmp.path()),
            ..Default::default()
        })
        .result
        .expect("init");
        // An `immutable_heads()` that parses but does not resolve fails the snapshot step once
        // there is something to commit.
        std::fs::write(
            tmp.path().join(".jj").join("repo").join("config.toml"),
            "[revset-aliases]\n'immutable_heads()' = 'missing'\n",
        )
        .expect("repo config");
        std::fs::write(tmp.path().join("dirty.txt"), "d").expect("dirty");
        let config = crate::config::load(&repo).expect("config");
        let mut sink = super::Warnings::default();
        let env = super::CommandEnv::load(repo.workspace(), &config, &mut sink).expect("env");
        let snapshot = super::SnapshotConfig::load(repo.workspace(), &config, false, &mut sink).expect("knobs");
        let base = super::load_head(repo.workspace()).expect("head");
        let workspace_name = repo.workspace().workspace_name().to_owned();
        let mut siblings = Vec::new();
        for name in ["left", "right"] {
            let mut tx = super::start_repo_transaction(&base, &workspace_name);
            let tree = pollster::block_on(base.store().root_commit()).tree();
            pollster::block_on(
                tx.repo_mut()
                    .new_commit(vec![base.store().root_commit_id().clone()], tree)
                    .set_description(name)
                    .write(),
            )
            .expect("sibling commit");
            let committed = pollster::block_on(tx.commit(format!("test: {name}"))).expect("commit");
            siblings.push(committed.op_id().clone());
        }

        let lock = super::lock_git_import_export(repo.workspace(), false).expect("lock");
        let ctx = super::StepCtx {
            snapshot: &snapshot,
            env: &env,
            colocated: false,
            lock: &lock,
        };
        let mut report = super::Precondition::default();
        let result = super::snapshot_locked(repo.workspace_mut(), base, &ctx, &mut report, &mut sink);
        drop(lock);

        assert!(
            matches!(&result, Err(PreconditionError::Config { reason, .. }) if reason.contains("missing")),
            "{:?}",
            result.err()
        );
        assert!(report.was_snapshot_taken, "the head moved off the loaded operation");
        let loader = repo.workspace().repo_loader();
        let mut heads = pollster::block_on(loader.op_heads_store().get_op_heads()).expect("op heads");
        heads.sort();
        siblings.sort();
        assert_eq!(heads, siblings, "exactly the two siblings: nothing written");

        let next = super::load_head(repo.workspace()).expect("next head load");
        let meta = next.operation().metadata();
        assert_eq!(meta.description, "reconcile divergent operations");
        assert_eq!(meta.workspace_name.as_deref(), Some(workspace_name.as_ref()));
    }

    /// Publishes two sibling operations off the head, so the operation heads diverge.
    fn diverge(repo: &crate::Repo) {
        use jj_lib::repo::Repo as _;

        let base = super::load_head(repo.workspace()).expect("head");
        let workspace_name = repo.workspace().workspace_name().to_owned();
        for side in ["left", "right"] {
            let mut tx = super::start_repo_transaction(&base, &workspace_name);
            let tree = pollster::block_on(base.store().root_commit()).tree();
            pollster::block_on(
                tx.repo_mut()
                    .new_commit(vec![base.store().root_commit_id().clone()], tree)
                    .set_description(side)
                    .write(),
            )
            .expect("sibling commit");
            pollster::block_on(tx.commit(format!("test: {side}"))).expect("commit");
        }
    }

    /// Every head load of a verb or read body is the CLI's `load_from_workspace`: two sibling
    /// operations are merged into ONE `reconcile divergent operations` operation that names this
    /// workspace — jj-lib's own `load_at_head` would merge them without a name.
    #[test]
    fn every_head_load_reconciles_divergent_heads_in_this_workspace() {
        type Load = fn(&mut crate::Repo);
        test_helpers::pin_test_env();
        let tmp = tempfile::TempDir::new().expect("tempdir");
        let mut repo = crate::Repo::init(&crate::InitOptions {
            path: std::path::PathBuf::from(tmp.path()),
            ..Default::default()
        })
        .result
        .expect("init");
        let workspace_name = repo.workspace().workspace_name().to_owned();
        let loads: [(&str, Load); 4] = [
            ("reload_head", |repo| {
                super::reload_head(repo.workspace()).expect("reload");
            }),
            ("load_dry_run_head", |repo| {
                crate::rebase::load_dry_run_head(repo.workspace()).expect("preview head");
            }),
            ("status", |repo| {
                crate::status::working_copy_status(repo.workspace()).expect("status");
            }),
            ("edit", |repo| {
                let config = crate::config::load(repo).expect("config");
                let mut sink = super::Warnings::default();
                let env = super::CommandEnv::load(repo.workspace(), &config, &mut sink).expect("env");
                let stats = jj_lib::working_copy::SnapshotStats::default();
                let mut ctx = super::VerbContext::new(config, env, false, stats, sink);
                let unknown = crate::ChangeId("k".repeat(32));
                let result = crate::mutate::edit(repo.workspace_mut(), &mut ctx, &unknown);
                assert!(result.is_err(), "no such change: {result:?}");
            }),
        ];
        for (name, load) in loads {
            diverge(&repo);
            load(&mut repo);
            let loader = repo.workspace().repo_loader();
            let heads = pollster::block_on(loader.op_heads_store().get_op_heads()).expect("op heads");
            let [head] = <[_; 1]>::try_from(heads).expect("one op head");
            let op = pollster::block_on(loader.load_operation(&head)).expect("the head operation");
            assert_eq!(op.metadata().description, "reconcile divergent operations", "{name}");
            assert_eq!(
                op.metadata().workspace_name.as_deref(),
                Some(workspace_name.as_ref()),
                "{name}"
            );
        }
    }

    /// No production code loads the head through jj-lib's nameless `RepoLoader::load_at_head`:
    /// every `.rs` file under `src/`, up to its first line that is exactly `#[cfg(test)]` and
    /// outside comments, is free of the call — [`super::reload_head`] is the head load.
    #[test]
    fn no_production_code_calls_load_at_head() {
        // The scan reports a production `.load_at_head()` call in a nested `.rs` file, and nothing else.
        let scratch = tempfile::TempDir::new().expect("tempdir");
        let sub = scratch.path().join("sub");
        std::fs::create_dir(&sub).expect("subdir");
        std::fs::write(scratch.path().join("notes.txt"), "repo.load_at_head()\n").expect("notes");
        let offending = sub.join("offending.rs");
        std::fs::write(
            &offending,
            "fn production() {\n    repo.load_at_head();\n}\nmod inner {\n    #[cfg(test)]\n    fn helper() {}\n\
             \x20   fn later() { repo.load_at_head(); }\n}\n// repo.load_at_head() in a comment\n\
             #[cfg(test)]\nfn test() { repo.load_at_head(); }\n",
        )
        .expect("offending source");
        // An indented `#[cfg(test)]` item does not end the production part; the module-level one does.
        assert_eq!(
            load_at_head_offenders(scratch.path()),
            [
                format!("{}:2", offending.display()),
                format!("{}:7", offending.display())
            ]
        );

        let offenders = load_at_head_offenders(&std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("src"));
        assert!(offenders.is_empty(), "{offenders:#?}");
    }

    /// `file:line` of every `.load_at_head()` call in the production part of a `.rs` file
    /// under `root` — see [`no_production_code_calls_load_at_head`].
    fn load_at_head_offenders(root: &std::path::Path) -> Vec<String> {
        let mut dirs = vec![root.to_path_buf()];
        let mut offenders = Vec::new();
        while let Some(dir) = dirs.pop() {
            for entry in std::fs::read_dir(&dir).expect("readable dir") {
                let path = entry.expect("entry").path();
                if path.is_dir() {
                    dirs.push(path);
                    continue;
                }
                if path.extension().is_none_or(|e| e != "rs") {
                    continue;
                }
                let text = std::fs::read_to_string(&path).expect("readable .rs file");
                let production = text.lines().take_while(|line| *line != "#[cfg(test)]");
                for (i, line) in production.enumerate() {
                    if !line.trim_start().starts_with("//") && line.contains(".load_at_head()") {
                        offenders.push(format!("{}:{}", path.display(), i + 1));
                    }
                }
            }
        }
        offenders
    }
}
