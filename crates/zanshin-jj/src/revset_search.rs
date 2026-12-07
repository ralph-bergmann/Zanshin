// SPDX-License-Identifier: MIT

//! The op-pinned revset searches behind the graph search (Story 9.25): [`revset_counts`] counts a
//! batch of revsets, [`find_changes`] lists the changes one revset finds — both at the operation
//! the shown topology was read at, beyond the shown view.
//!
//! Both are pinned reads like [`crate::commit_content`]: the repo is loaded with
//! `load_operation` + `load_at` (never `load_at_head`), so they take no pre-verb snapshot, write
//! no operation, touch no op head and leave [`Repo::take_precondition`] untouched. Expressions
//! parse exactly as every Zanshin revset (the effective `[revset-aliases]`, `user.email` for
//! `mine()`, the workspace root for `files()`, `@` as the handle's workspace), and symbols resolve
//! with the id-prefix context as the CLI's `default_symbol_resolver`
//! (`cli/src/revset_util.rs:197-203` @ v0.46.0). Counting iterates the evaluated stream; it never
//! trusts `count_estimate`.
//!
//! Warnings ride both arms: the answer's `warnings` field on success, a [`Warned`] error on a
//! call-level fault — everything collected before it, in order, as the CLI prints them before
//! it fails.

use std::collections::{HashMap, HashSet, VecDeque};
use std::slice;

use futures::{StreamExt as _, TryStreamExt as _};
use jj_lib::backend::{ChangeId as JjChangeId, CommitId as JjCommitId};
use jj_lib::id_prefix::IdPrefixContext;
use jj_lib::object_id::ObjectId as _;
use jj_lib::operation::Operation;

use crate::commit_content::load_pinned;
use crate::commit_meta::{change_id_look, prefix_len};
use crate::config::ConfigError;
use crate::graph::{prefix_context, short_prefix_index};
use crate::revset::{
    evaluation_error, parse_diagnosed, resolve_for_evaluation, revset_config, RevsetConfig, IN_REVSET_EXPRESSION,
    IN_SHORT_PREFIXES,
};
use crate::warning::{Warned, Warning, Warnings};
use crate::{ChangeId, CommitContentError, CommitId, OperationId, Repo, RevsetError};

/// One expression's count in [`RevsetCounts`].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RevsetCount {
    /// How many commits the revset denotes, at most the call's `cap`.
    pub n: u64,
    /// The revset denotes more than `cap` commits.
    pub capped: bool,
}

/// The answer of [`crate::Repo::revset_counts`].
#[derive(Debug)]
pub struct RevsetCounts {
    /// One entry per requested expression, in request order: its count, or its own parse or
    /// resolution error. An expression that resolves but fails on evaluation (`exactly(none(), 1)`)
    /// is a resolution error too.
    pub counts: Vec<Result<RevsetCount, RevsetError>>,
    /// The call's warnings — the alias load's and each expression's parse diagnostics (under "In
    /// revset expression"), in expression order. A call-level fault carries those collected
    /// before it in its [`Warned`] instead.
    pub warnings: Vec<Warning>,
}

/// One change [`crate::Repo::find_changes`] found.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FoundChange {
    /// The commit's full hex id.
    pub commit_id: CommitId,
    /// The commit's change id (reverse hex).
    pub change_id: ChangeId,
    /// The shortest unique commit id prefix length within the call's `short_prefixes`.
    pub commit_prefix_len: u32,
    /// The shortest unique change id prefix length within the call's `short_prefixes`.
    pub change_prefix_len: u32,
    /// The offset `jj log` prints after the change id (`/n`); `None` unless the commit is hidden or
    /// divergent.
    pub change_offset: Option<u32>,
    /// The commit the expression found. It differs from [`Self::commit_id`] only for a call with
    /// `since`, when the commit was rewritten after that operation.
    pub since_commit_id: CommitId,
}

/// The answer of [`crate::Repo::find_changes`].
#[derive(Debug)]
pub struct FoundChanges {
    /// At most `limit` entries, in the revset's iteration order (`jj log --no-graph`'s).
    pub entries: Vec<FoundChange>,
    /// The revset denotes more than `limit` commits.
    pub truncated: bool,
    /// The call's warnings — the alias load's, the parse diagnostics of `short_prefixes` and the
    /// expression, and `jj.short_prefixes_failed` when the prefix index fails to load (the lengths
    /// then fall back to the full index, as in the topology). A call-level fault carries those
    /// collected before it in its [`Warned`] instead.
    pub warnings: Vec<Warning>,
}

/// The call-level faults of [`crate::Repo::revset_counts`] and [`crate::Repo::find_changes`].
#[derive(Debug, thiserror::Error)]
pub enum RevsetSearchError {
    /// The operation id is not a full hex id — the texts of
    /// [`crate::CommitContentError::InvalidInput`].
    #[error("{0}")]
    InvalidInput(String),
    /// The operation is not in the operation store — the CLI's `No operation ID matching "<id>"`.
    /// Carries the caller's id.
    #[error(r#"No operation ID matching "{0}""#)]
    OperationNotFound(String),
    /// The repo's effective jj config is malformed or unreadable, or its
    /// `revsets.short-prefixes` is not a string or does not parse.
    #[error(transparent)]
    Config(#[from] ConfigError),
    /// An underlying jj-lib failure — loading, evaluating, iterating or a prefix lookup.
    #[error("jj-lib error: {0}")]
    Backend(String),
    /// [`crate::Repo::find_changes`]'s `expression` or `short_prefixes` does not parse, or the
    /// expression does not resolve: [`RevsetError::ParseError`] / [`RevsetError::ResolutionError`].
    #[error(transparent)]
    Revset(RevsetError),
}

impl From<CommitContentError> for RevsetSearchError {
    fn from(e: CommitContentError) -> Self {
        match e {
            CommitContentError::InvalidInput(text) => Self::InvalidInput(text),
            CommitContentError::OperationNotFound(id) => Self::OperationNotFound(id),
            other => Self::Backend(other.to_string()),
        }
    }
}

/// Classifies a [`RevsetError`] of the call: an expression's parse or resolution error stays a
/// revset error, the rest are call-level faults.
fn call_level(e: RevsetError) -> RevsetSearchError {
    match e {
        e @ (RevsetError::ParseError { .. } | RevsetError::ResolutionError { .. }) => RevsetSearchError::Revset(e),
        RevsetError::Config(e) => RevsetSearchError::Config(e),
        RevsetError::JjLibError(reason) => RevsetSearchError::Backend(reason),
        // Unreachable here: no snapshot runs, no graph is walked.
        e @ (RevsetError::Precondition(_) | RevsetError::DanglingEdge { .. }) => {
            RevsetSearchError::Backend(e.to_string())
        }
    }
}

/// `cap + 1` as an iterator bound: one entry past the cap tells whether it was exceeded.
fn past(cap: u64) -> usize {
    usize::try_from(cap.saturating_add(1)).unwrap_or(usize::MAX)
}

/// What one call parses its expressions with.
struct Search<'a> {
    repo: &'a Repo,
    parse_config: RevsetConfig,
    prefixes: IdPrefixContext,
}

impl Search<'_> {
    /// Counts `expr` at the pinned `repo_dyn`: parse, resolve and — unless `cap` is `0` — evaluate
    /// and iterate at most `cap + 1` entries.
    fn count(
        &self,
        repo_dyn: &dyn jj_lib::repo::Repo,
        expr: &str,
        cap: u64,
        sink: &mut Warnings,
    ) -> Result<RevsetCount, RevsetError> {
        let parsed = parse_diagnosed(
            self.repo.workspace(),
            &self.parse_config,
            (expr, IN_REVSET_EXPRESSION),
            sink,
        )?;
        let resolved = resolve_for_evaluation(repo_dyn, &parsed, Some(&self.prefixes))?;
        if cap == 0 {
            return Ok(RevsetCount { n: 0, capped: false });
        }
        let set = resolved.evaluate().map_err(evaluation_error)?;
        let len = pollster::block_on(
            set.stream()
                .take(past(cap))
                .try_fold(0u64, |n, _| async move { Ok(n + 1) }),
        )
        .map_err(evaluation_error)?;
        Ok(RevsetCount {
            n: len.min(cap),
            capped: len > cap,
        })
    }
}

/// [`crate::Repo::revset_counts`]: loads the pinned operation, then the effective config and its
/// `revsets.short-prefixes`, then counts each expression in order.
///
/// # Errors
///
/// See [`crate::Repo::revset_counts`].
pub(crate) fn revset_counts(
    repo: &Repo,
    operation_id: &OperationId,
    expressions: &[String],
    cap: u64,
) -> Result<RevsetCounts, Warned<RevsetSearchError>> {
    let readonly = load_pinned(repo.workspace(), operation_id).map_err(unwarned)?;
    let mut sink = Warnings::default();
    let result = (|| -> Result<Vec<_>, RevsetSearchError> {
        let config = crate::config::load_for(repo, crate::cli_command::LOG)?;
        let parse_config = revset_config(&config, &mut sink)?;
        let workspace = repo.workspace();
        let short = crate::template::load_short_prefixes(
            (workspace.workspace_root(), workspace.workspace_name()),
            &parse_config,
            &config,
            &mut sink,
        )?;
        let search = Search {
            repo,
            parse_config,
            prefixes: prefix_context(short.as_ref()),
        };
        expressions
            .iter()
            .map(|expr| match search.count(readonly.as_ref(), expr, cap, &mut sink) {
                Err(e @ (RevsetError::ParseError { .. } | RevsetError::ResolutionError { .. })) => Ok(Err(e)),
                Err(e) => Err(call_level(e)),
                Ok(count) => Ok(Ok(count)),
            })
            .collect()
    })();
    finish(result, sink, |counts, warnings| RevsetCounts { counts, warnings })
}

/// Each commit rewritten between two operations → the commits it was rewritten into.
type Successors = HashMap<JjCommitId, Vec<JjCommitId>>;

/// The rewrites the operations after `since` up to `operation` recorded.
///
/// Not `jj_lib::evolution::accumulate_predecessors`: over several operations it starts only from
/// the commits the LAST one wrote, so it misses a commit an earlier one rewrote (a snapshot of `@`
/// before a verb that leaves `@` alone).
fn successors(operation: &Operation, since: &Operation) -> Result<Successors, RevsetSearchError> {
    let operations: Vec<Operation> = pollster::block_on(
        jj_lib::op_walk::walk_ancestors_range(slice::from_ref(operation), slice::from_ref(since)).try_collect(),
    )
    .map_err(|e| RevsetSearchError::Backend(e.to_string()))?;
    let mut successors = Successors::new();
    for operation in &operations {
        for (new, old_ids) in operation.store_operation().commit_predecessors.iter().flatten() {
            for old in old_ids {
                successors.entry(old.clone()).or_default().push(new.clone());
            }
        }
    }
    Ok(successors)
}

/// The commit that stands at `repo_dyn` for `commit_id`: itself while visible, else the visible
/// commit of its change it was rewritten into, else itself.
fn standing_for(
    repo_dyn: &dyn jj_lib::repo::Repo,
    successors: &Successors,
    (commit_id, change_id): (&JjCommitId, &JjChangeId),
) -> Result<JjCommitId, RevsetSearchError> {
    if successors.is_empty() {
        return Ok(commit_id.clone());
    }
    let targets = pollster::block_on(repo_dyn.resolve_change_id(change_id))
        .map_err(|e| RevsetSearchError::Backend(e.to_string()))?;
    let visible = |id: &JjCommitId| targets.as_ref().is_some_and(|targets| targets.has_visible(id));
    let mut seen = HashSet::from([commit_id]);
    let mut queue = VecDeque::from([commit_id]);
    while let Some(id) = queue.pop_front() {
        if visible(id) {
            return Ok(id.clone());
        }
        queue.extend(
            successors
                .get(id)
                .into_iter()
                .flatten()
                .filter(|next| seen.insert(*next)),
        );
    }
    Ok(commit_id.clone())
}

/// [`crate::Repo::find_changes`]: loads the pinned operation (and `since`'s), then parses
/// `short_prefixes` and the expression, resolves it within the prefix context and reads at most
/// `limit + 1` entries.
///
/// # Errors
///
/// See [`crate::Repo::find_changes`].
pub(crate) fn find_changes(
    repo: &Repo,
    (operation_id, since): (&OperationId, Option<&OperationId>),
    expression: &str,
    limit: u64,
    short_prefixes: &str,
) -> Result<FoundChanges, Warned<RevsetSearchError>> {
    let readonly = load_pinned(repo.workspace(), operation_id).map_err(unwarned)?;
    let repo_dyn: &dyn jj_lib::repo::Repo = readonly.as_ref();
    let earlier = since
        .map(|since| load_pinned(repo.workspace(), since))
        .transpose()
        .map_err(unwarned)?;
    let searched = earlier.as_ref().unwrap_or(&readonly);
    let mut sink = Warnings::default();
    let result = (|| -> Result<_, RevsetSearchError> {
        let config = crate::config::load_for(repo, crate::cli_command::LOG)?;
        let parse_config = revset_config(&config, &mut sink)?;
        let workspace = repo.workspace();
        // The CLI parses `revsets.short-prefixes` in its start-up environment, before the command's
        // own revset; an empty text disables disambiguation.
        let short = (!short_prefixes.is_empty())
            .then(|| parse_diagnosed(workspace, &parse_config, (short_prefixes, IN_SHORT_PREFIXES), &mut sink))
            .transpose()
            .map_err(|e| call_level(e.without_span()))?;
        let parsed = parse_diagnosed(workspace, &parse_config, (expression, IN_REVSET_EXPRESSION), &mut sink)
            .map_err(call_level)?;
        let search_prefixes = prefix_context(short.as_ref());
        let set = resolve_for_evaluation(searched.as_ref(), &parsed, Some(&search_prefixes))
            .map_err(call_level)?
            .evaluate()
            .map_err(|e| RevsetSearchError::Backend(e.to_string()))?;
        let ids: Vec<(JjCommitId, JjChangeId)> =
            pollster::block_on(set.commit_change_ids().take(past(limit)).try_collect())
                .map_err(|e| RevsetSearchError::Backend(e.to_string()))?;
        let truncated = u64::try_from(ids.len()).unwrap_or(u64::MAX) > limit;
        let successors = earlier.as_ref().map_or_else(
            || Ok(Successors::new()),
            |earlier| successors(readonly.operation(), earlier.operation()),
        )?;
        // A context keeps the index of the first repo it loads, so the lengths at `operation_id` need
        // one of their own. A load failure warns and degrades, as the topology.
        let prefixes = prefix_context(short.as_ref());
        let index = short_prefix_index(&prefixes, repo_dyn, &mut sink);
        let entries = ids
            .iter()
            .take(usize::try_from(limit).unwrap_or(usize::MAX))
            .map(|(found_id, change_id)| {
                let commit_id = &standing_for(repo_dyn, &successors, (found_id, change_id))?;
                let (change_prefix_len, change_offset) =
                    change_id_look(repo_dyn, &index, (commit_id, change_id)).map_err(RevsetSearchError::Backend)?;
                Ok(FoundChange {
                    commit_id: CommitId(commit_id.hex()),
                    change_id: ChangeId(change_id.reverse_hex()),
                    commit_prefix_len: prefix_len(pollster::block_on(
                        index.shortest_commit_prefix_len(repo_dyn, commit_id),
                    ))
                    .map_err(call_level)?,
                    change_prefix_len,
                    change_offset,
                    since_commit_id: CommitId(found_id.hex()),
                })
            })
            .collect::<Result<Vec<_>, RevsetSearchError>>()?;
        Ok((entries, truncated))
    })();
    finish(result, sink, |(entries, truncated), warnings| FoundChanges {
        entries,
        truncated,
        warnings,
    })
}

/// A fault before any warning was collected (the pinned load).
fn unwarned(e: CommitContentError) -> Warned<RevsetSearchError> {
    Warned {
        value: e.into(),
        warnings: Vec::new(),
    }
}

/// Hands the collected warnings to the answer, or to the call-level fault.
fn finish<T, R>(
    result: Result<T, RevsetSearchError>,
    mut sink: Warnings,
    build: impl FnOnce(T, Vec<Warning>) -> R,
) -> Result<R, Warned<RevsetSearchError>> {
    match result {
        Ok(value) => Ok(build(value, sink.take())),
        Err(value) => Err(Warned {
            value,
            warnings: sink.take(),
        }),
    }
}

#[cfg(test)]
mod tests {
    use super::{call_level, RevsetSearchError};
    use crate::config::ConfigError;
    use crate::{PreconditionError, RevsetError};

    /// A config fault stays one; an opaque jj-lib failure and a precondition fault, which no
    /// search can raise, become backend errors with their text.
    #[test]
    fn call_level_keeps_config_faults_and_makes_the_rest_backend_errors() {
        let config = ConfigError::Load {
            reason: "bad".to_owned(),
            hints: vec!["h".to_owned()],
            fault: None,
        };
        assert!(matches!(
            call_level(RevsetError::Config(config)),
            RevsetSearchError::Config(ConfigError::Load { reason, hints, .. }) if reason == "bad" && hints == ["h"]
        ));
        assert!(matches!(
            call_level(RevsetError::JjLibError("boom".to_owned())),
            RevsetSearchError::Backend(reason) if reason == "boom"
        ));
        let precondition = RevsetError::Precondition(PreconditionError::Config {
            reason: "c".to_owned(),
            hints: Vec::new(),
            fault: None,
        });
        let text = precondition.to_string();
        assert!(matches!(call_level(precondition), RevsetSearchError::Backend(reason) if reason == text));
    }
}
