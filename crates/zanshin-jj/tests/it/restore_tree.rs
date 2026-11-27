// SPDX-License-Identifier: MIT

//! `Repo::restore_tree` (`jj restore -i`) with a `select_tree` tree, one witness per row of the
//! I/O matrix, read back through jj-lib.
//!
//! On `rebase.rs`' base (`A → B → C`): `L` writes `f.txt` = the left text, `M` adds `g.txt`, `R`
//! (= `@`) writes the right text — three changed sections. Restoring section 2 lists the
//! complement (sections 1 and 3) against the source tree. The CLI comparison (`jj restore
//! --tool` making the same choice) lives in the parity oracle (`crates/zanshin-parity`).

use std::fs;

use zanshin_jj::{
    ChangeId, FileChoice, FileSelection, HunkKey, MutateError, RestoreTreeOptions, SelectTreeOptions, SelectTreeVerb,
    TreeSelection,
};

use crate::rebase::{add, assert_op, base, commit, head_op, hex, immutable, no_op, reconfigure, refused, Fx};
use crate::resolve::content;

const LEFT: &str = "a\nb\nc\nd\ne\n";
const RIGHT: &str = "A\nb\nC\nd\nE\n";
const ONE_AND_THREE: &str = "A\nb\nc\nd\nE\n";
const S1: HunkKey = HunkKey {
    old_start: 0,
    old_count: 1,
    new_start: 0,
    new_count: 1,
};
const S2: HunkKey = HunkKey {
    old_start: 2,
    old_count: 1,
    new_start: 2,
    new_count: 1,
};
const S3: HunkKey = HunkKey {
    old_start: 4,
    old_count: 1,
    new_start: 4,
    new_count: 1,
};

/// `L` (`f.txt` left) → `M` (`g.txt`) → `R` (`f.txt` right) = `@`; returns `(L, R)`.
fn history(fx: &mut Fx) -> (ChangeId, ChangeId) {
    let c = fx.c.clone();
    let l = add(fx, std::slice::from_ref(&c), &[("f.txt", LEFT)], "L\n");
    let m = add(fx, std::slice::from_ref(&l), &[("g.txt", "g\n")], "M\n");
    let r = add(fx, std::slice::from_ref(&m), &[("f.txt", RIGHT)], "R\n");
    (l, r)
}

fn hunks(keys: &[HunkKey]) -> Vec<FileSelection> {
    vec![FileSelection {
        path: "f.txt".to_owned(),
        choice: FileChoice::Hunks(keys.to_vec()),
    }]
}

/// `select_tree` of `files` in the destination for `restore`, against `from`'s own tree or the
/// destination's parent tree — and the destination's own tree ids, the verb's `right`.
fn select(
    fx: &mut Fx,
    destination: &ChangeId,
    from: Option<&ChangeId>,
    files: Vec<FileSelection>,
) -> (TreeSelection, Vec<String>) {
    let shown = |fx: &mut Fx, id: &ChangeId| {
        let entries = fx.repo.show(Some(&id.0), None).expect("show");
        (entries[0].parent_tree_ids.clone(), entries[0].tree_ids.clone())
    };
    let (parent_tree, right) = shown(fx, destination);
    let left = match from {
        Some(from) => shown(fx, from).1,
        None => parent_tree,
    };
    let tree = fx
        .repo
        .select_tree(&SelectTreeOptions {
            revision: Some(destination.clone()),
            from: from.cloned(),
            left: left.clone(),
            files,
            verb: Some(SelectTreeVerb::Restore),
        })
        .expect("select");
    (TreeSelection { tree, left }, right)
}

fn f_of(fx: &Fx, id: &ChangeId) -> String {
    content(&commit(&fx.root, id).tree(), "f.txt")
}

/// Restoring section 2 of `@` (the complement 1 and 3 listed): `@` gets that tree; the operation
/// is the CLI's `restore into commit`.
#[test]
fn restore_tree_on_at_takes_the_selected_tree() {
    let mut fx = base();
    let (_, r) = history(&mut fx);
    let r_hex = hex(&fx.root, &r);
    let (tree, right) = select(&mut fx, &r, None, hunks(&[S1, S3]));
    let result = fx
        .repo
        .restore_tree(&RestoreTreeOptions {
            tree,
            right,
            ..Default::default()
        })
        .expect("restore");
    assert_op(&fx, &result, &format!("restore into commit {r_hex}"));
    assert_eq!(f_of(&fx, &r), ONE_AND_THREE);
    assert_eq!(content(&commit(&fx.root, &r).tree(), "g.txt"), "g\n");
    assert_eq!(result.working_copy_change_id, Some(r));
}

/// `changes_in` below `@`: the destination gets the tree; its child is rebased, or keeps its
/// content with `restore_descendants`.
#[test]
fn restore_tree_changes_in_rebases_or_reparents_the_descendants() {
    for restore_descendants in [false, true] {
        let mut fx = base();
        let (_, r) = history(&mut fx);
        let child = add(&mut fx, std::slice::from_ref(&r), &[("h.txt", "h\n")], "E\n");
        let (tree, right) = select(&mut fx, &r, None, hunks(&[S1, S3]));
        fx.repo
            .restore_tree(&RestoreTreeOptions {
                changes_in: Some(r.clone()),
                tree,
                right,
                restore_descendants,
                ..Default::default()
            })
            .expect("restore");
        assert_eq!(f_of(&fx, &r), ONE_AND_THREE);
        let expected = if restore_descendants { RIGHT } else { ONE_AND_THREE };
        assert_eq!(f_of(&fx, &child), expected);
    }
}

/// `from L --into R`: the source is `L`'s own tree, so unlisted paths take `L`'s values.
#[test]
fn restore_tree_from_into_restores_from_froms_own_tree() {
    let mut fx = base();
    let (l, r) = history(&mut fx);
    let (tree, right) = select(&mut fx, &r, Some(&l), hunks(&[S1, S3]));
    fx.repo
        .restore_tree(&RestoreTreeOptions {
            from: Some(l),
            into: Some(r.clone()),
            tree,
            right,
            ..Default::default()
        })
        .expect("restore");
    let tree = commit(&fx.root, &r).tree();
    assert_eq!(content(&tree, "f.txt"), ONE_AND_THREE);
    assert_eq!(content(&tree, "g.txt"), "<absent>");
}

/// A tree equal to the destination's writes no operation.
#[test]
fn an_unchanged_tree_writes_no_operation() {
    let mut fx = base();
    let (_, r) = history(&mut fx);
    let (tree, right) = select(&mut fx, &r, None, hunks(&[S1, S2, S3]));
    no_op(&mut fx, |repo| {
        repo.restore_tree(&RestoreTreeOptions {
            tree,
            right,
            ..Default::default()
        })
    });
}

/// `@` edited on disk after `select_tree`: the snapshot folds the edit in, so the destination's
/// tree is no longer `right` — refused stale, no operation beyond the snapshot's, the edit kept.
#[test]
fn a_destination_edited_after_the_selection_is_stale_and_keeps_the_edit() {
    let mut fx = base();
    let (_, r) = history(&mut fx);
    let (tree, right) = select(&mut fx, &r, None, hunks(&[S1, S3]));
    fs::write(fx.root.join("g.txt"), "edited\n").expect("edit @ on disk");
    let err = fx
        .repo
        .restore_tree(&RestoreTreeOptions {
            tree,
            right,
            ..Default::default()
        })
        .expect_err("stale");
    assert!(matches!(err, MutateError::StaleSelection { .. }), "{err:?}");
    assert_eq!(
        head_op(&fx.root).1,
        "snapshot working copy",
        "only the snapshot's operation"
    );
    assert_eq!(f_of(&fx, &r), RIGHT);
    assert_eq!(content(&commit(&fx.root, &r).tree(), "g.txt"), "edited\n");
}

/// A `left` that is not the source tree is stale; an immutable destination refuses before any
/// tree check.
#[test]
fn a_wrong_left_and_an_immutable_destination_refuse() {
    let mut fx = base();
    let (l, r) = history(&mut fx);
    let (parent_selection, right) = select(&mut fx, &r, None, hunks(&[S1]));
    let err = refused(&mut fx, |repo| {
        repo.restore_tree(&RestoreTreeOptions {
            from: Some(l.clone()),
            into: Some(r.clone()),
            tree: parent_selection.clone(),
            right: right.clone(),
            ..Default::default()
        })
    });
    assert!(matches!(err, MutateError::StaleSelection { .. }), "{err:?}");

    add(&mut fx, std::slice::from_ref(&r), &[], "E\n");
    let config = immutable(&r);
    reconfigure(&mut fx, &config);
    let err = refused(&mut fx, |repo| {
        repo.restore_tree(&RestoreTreeOptions {
            changes_in: Some(r.clone()),
            tree: TreeSelection {
                left: vec!["00".to_owned()],
                ..parent_selection
            },
            right,
            ..Default::default()
        })
    });
    assert!(matches!(err, MutateError::Immutable { .. }), "{err:?}");
}

/// `changes_in` with `from`/`into`, or an empty or malformed `right`, refuses before the snapshot.
#[test]
fn bad_arguments_refuse_before_the_snapshot() {
    let mut fx = base();
    let (l, r) = history(&mut fx);
    let (tree, right) = select(&mut fx, &r, None, hunks(&[S1]));
    fs::write(fx.root.join("dirty.txt"), "dirty\n").expect("dirty @");
    let cases = [
        RestoreTreeOptions {
            changes_in: Some(r.clone()),
            from: Some(l.clone()),
            tree: tree.clone(),
            right: right.clone(),
            ..Default::default()
        },
        RestoreTreeOptions {
            changes_in: Some(r.clone()),
            into: Some(l),
            tree: tree.clone(),
            right,
            ..Default::default()
        },
        RestoreTreeOptions {
            tree: tree.clone(),
            ..Default::default()
        },
        RestoreTreeOptions {
            tree: tree.clone(),
            right: vec!["zz".to_owned()],
            ..Default::default()
        },
        RestoreTreeOptions {
            tree,
            right: vec!["00".to_owned(), "00".to_owned()],
            ..Default::default()
        },
    ];
    for options in cases {
        let err = refused(&mut fx, |repo| repo.restore_tree(&options));
        assert!(matches!(err, MutateError::InvalidInput { .. }), "{err:?}");
        assert!(fx.repo.take_precondition().is_none(), "no snapshot ran");
    }
}
