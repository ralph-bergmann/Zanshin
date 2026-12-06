// SPDX-License-Identifier: MIT

//! `restore_tree.rs` — `jj restore -i`, the tree arm of `jj restore`, ported from `cmd_restore`
//! (`cli/src/commands/restore.rs` @ v0.47.0) with the GUI as its builtin diff editor.
//!
//! The CLI runs its diff selector over `Diff(to_tree, from_tree)`; Zanshin replaces the editor
//! (ADR-0003), so the verb takes the tree [`crate::Repo::select_tree`] returned, a
//! [`TreeSelection`] made against the restore's source tree. The listed files take the
//! destination's side there, so the GUI lists the complement of what it restores: that writes the
//! tree the CLI's `restore -i` writes for the same choice.
//!
//! Staleness as `diffedit`: `restore` replaces the destination's whole tree, so the verb also
//! takes the destination's tree ids the selection saw ([`RestoreTreeOptions::right`]) and refuses
//! as stale when the destination's tree is no longer that.
//!
//! No `paths`: the tree already holds the selection (Story 9.50's rule), so neither the matcher
//! nor the unmatched-paths warning.

use jj_lib::object_id::ObjectId as _;
use jj_lib::repo::Repo as _;
use jj_lib::workspace::Workspace;

use crate::diffedit::STALE_RIGHT;
use crate::mutate::{
    be, check_restore_args, finish_verb, mutation_result, no_op_result, restore_endpoints, MutateError, MutationResult,
    RestoreEndpoints,
};
use crate::op_support::{start_repo_transaction, SelectedTree};
use crate::select_tree::{check_left, check_tree_selection, parse_tree_ids};
use crate::snapshot::VerbContext;
use crate::{ChangeId, TreeSelection};

/// [`crate::Repo::restore_tree`]'s arguments — the CLI's `jj restore -i` flags this verb ports.
/// `changes_in` conflicts with `from` and `into`, as in the CLI.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct RestoreTreeOptions {
    /// `--from`: the source revision, whose OWN tree the selection was made against. `None` with
    /// `into` given is `@`.
    pub from: Option<ChangeId>,
    /// `--into`: the destination. `None` with `from` given is `@`.
    pub into: Option<ChangeId>,
    /// `--changes-in`: the destination when neither `from` nor `into` is given, restored from its
    /// parent tree. `None` is `@`.
    pub changes_in: Option<ChangeId>,
    /// The selected tree and the `left` it was selected against: the destination's parent tree
    /// ([`crate::ShowEntry::parent_tree_ids`]) in the `changes_in` form, the source's own tree in
    /// the `from`/`into` form — pass [`crate::SelectTreeOptions::from`] = `from`, or `@`'s change
    /// id when only `into` is given, since the source is then `@`.
    pub tree: TreeSelection,
    /// The destination's tree the selection was made in — [`crate::ShowEntry::tree_ids`] of the
    /// destination (hex, in order). Required: `restore` replaces the whole tree.
    pub right: Vec<String>,
    /// `--restore-descendants`: descendants keep their content, not their diff.
    pub restore_descendants: bool,
}

/// What `jj restore -i` refuses before the snapshot: `changes_in` together with `from` or `into`
/// (clap's `conflicts_with_all`), a tree of the wrong shape, or a missing or malformed `right`.
///
/// # Errors
///
/// [`MutateError::InvalidInput`].
pub(crate) fn check_restore_tree_args(options: &RestoreTreeOptions) -> Result<(), MutateError> {
    check_restore_args(
        options.from.as_ref(),
        options.into.as_ref(),
        options.changes_in.as_ref(),
    )?;
    check_tree_selection(&options.tree)?;
    parse_tree_ids(&options.right, "right")?;
    Ok(())
}

/// `jj restore -i` — see [`crate::Repo::restore_tree`]. The arguments were checked by
/// [`check_restore_tree_args`].
///
/// # Errors
///
/// See [`crate::Repo::restore_tree`].
pub(crate) fn restore_tree(
    workspace: &mut Workspace,
    ctx: &mut VerbContext,
    options: &RestoreTreeOptions,
) -> Result<MutationResult, MutateError> {
    let readonly = crate::snapshot::reload_head(workspace).map_err(be)?;
    let workspace_name = workspace.workspace_name().to_owned();
    let mut tx = start_repo_transaction(&readonly, &workspace_name);

    let templates = ctx.templates(workspace);
    let RestoreEndpoints {
        to_commit, from_tree, ..
    } = restore_endpoints(
        &tx,
        &workspace_name,
        &templates,
        options.from.as_ref(),
        options.into.as_ref(),
        options.changes_in.as_ref(),
    )?;
    // Where the CLI runs `diff_selector.select` (`restore.rs:161`).
    check_left(&from_tree, &options.tree.left)?;
    if *to_commit.tree_ids() != parse_tree_ids(&options.right, "right")? {
        return Err(MutateError::StaleSelection {
            reason: STALE_RIGHT.to_owned(),
        });
    }
    let selected = SelectedTree::from_tree_id(tx.repo().store(), &options.tree.tree)?;
    if selected.tree().tree_ids() == to_commit.tree_ids() {
        // "Nothing changed."
        drop(tx);
        return no_op_result(&workspace_name, &readonly);
    }
    pollster::block_on(async {
        tx.repo_mut()
            .rewrite_commit(&to_commit)
            .await
            .set_tree(selected.tree().clone())
            .write()
            .await
    })
    .map_err(be)?;
    // The descendant pass MUST precede the commit: `Transaction::write` panics while
    // `has_rewrites()` is still true.
    if options.restore_descendants {
        pollster::block_on(tx.repo_mut().reparent_descendants()).map_err(be)?;
    } else {
        pollster::block_on(tx.repo_mut().rebase_descendants()).map_err(be)?;
    }
    let finish = finish_verb(
        workspace,
        tx,
        &format!("restore into commit {}", to_commit.id().hex()),
        ctx,
    )?;
    Ok(mutation_result(&finish, Vec::new(), Vec::new()))
}

#[cfg(test)]
mod tests {
    use super::{check_restore_tree_args, RestoreTreeOptions};
    use crate::{ChangeId, MutateError, SelectedTreeId, TreeSelection};

    fn is_invalid(options: &RestoreTreeOptions) -> bool {
        matches!(check_restore_tree_args(options), Err(MutateError::InvalidInput { .. }))
    }

    #[test]
    fn changes_in_conflicts_with_from_and_into_and_the_tree_and_right_must_parse() {
        let id = || Some(ChangeId("k".to_owned()));
        let ok = RestoreTreeOptions {
            tree: TreeSelection {
                tree: SelectedTreeId {
                    tree_ids: vec!["00".to_owned()],
                    labels: Vec::new(),
                },
                left: vec!["00".to_owned()],
            },
            right: vec!["00".to_owned()],
            ..Default::default()
        };
        check_restore_tree_args(&ok).expect("a tree alone");
        check_restore_tree_args(&RestoreTreeOptions {
            changes_in: id(),
            ..ok.clone()
        })
        .expect("changes_in");
        check_restore_tree_args(&RestoreTreeOptions {
            from: id(),
            into: id(),
            ..ok.clone()
        })
        .expect("from and into");
        assert!(is_invalid(&RestoreTreeOptions {
            changes_in: id(),
            from: id(),
            ..ok.clone()
        }));
        assert!(is_invalid(&RestoreTreeOptions {
            changes_in: id(),
            into: id(),
            ..ok.clone()
        }));
        assert!(is_invalid(&RestoreTreeOptions::default()), "an empty tree");
        assert!(
            is_invalid(&RestoreTreeOptions {
                right: Vec::new(),
                ..ok.clone()
            }),
            "no right"
        );
        assert!(
            is_invalid(&RestoreTreeOptions {
                right: vec!["zz".to_owned()],
                ..ok.clone()
            }),
            "a malformed right"
        );
    }
}
