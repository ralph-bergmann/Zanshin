// SPDX-License-Identifier: MIT

use std::collections::HashMap;
use std::fs;
use std::path::Path;

use jj_lib::default_backend_factories::{default_backend_factories, default_working_copy_factories};
use jj_lib::object_id::ObjectId as _;
use jj_lib::repo::Repo as _;
use test_helpers::extract_fixture;
use zanshin_jj::{ChangeId, MutateError, Repo};

/// `tiny-3-commits`' shape: root has two UNRELATED children — `@` (empty, no
/// description) and a `Commit 1 -> Commit 2 -> Commit 3` linear chain, where `Commit 3`
/// is the chain's head. Discovered dynamically (by description, walking every head's
/// ancestry to root) rather than hardcoded, so a future fixture regen doesn't silently
/// break these tests.
struct Layout {
    wc_change_id: String,
    wc_commit_hex: String,
    commit1_change_id: String,
    commit1_commit_hex: String,
    commit2_change_id: String,
    commit3_change_id: String,
    commit3_commit_hex: String,
    root_change_id: String,
}

fn oracle_layout(workspace_root: &Path) -> Layout {
    let settings = test_helpers::test_settings();
    let workspace = test_helpers::load_workspace(
        &settings,
        workspace_root,
        &default_backend_factories(),
        &default_working_copy_factories(),
    )
    .expect("oracle workspace load");
    let repo = pollster::block_on(workspace.load_at_head()).expect("oracle load_at_head");
    let store = repo.store();
    let view = repo.view();

    let wc_id = view
        .get_wc_commit_id(workspace.workspace_name())
        .expect("fixture has a working-copy commit")
        .clone();
    let wc_commit = store.get_commit(&wc_id).unwrap();

    // Map "Commit N" description -> (change id, commit hex) by walking every head's
    // ancestry back to root.
    let mut by_desc: HashMap<String, (String, String)> = HashMap::new();
    for head in view.heads() {
        let mut cur = store.get_commit(head).unwrap();
        loop {
            by_desc.insert(
                cur.description().to_owned(),
                (cur.change_id().reverse_hex(), cur.id().hex()),
            );
            let Some(parent_id) = cur.parent_ids().first() else {
                break;
            };
            if parent_id == store.root_commit_id() {
                break;
            }
            cur = store.get_commit(parent_id).unwrap();
        }
    }
    let (commit1_change_id, commit1_commit_hex) = by_desc.get("Commit 1").expect("fixture has Commit 1").clone();
    let (commit2_change_id, _) = by_desc.get("Commit 2").expect("fixture has Commit 2").clone();
    let (commit3_change_id, commit3_commit_hex) = by_desc.get("Commit 3").expect("fixture has Commit 3").clone();

    Layout {
        wc_change_id: wc_commit.change_id().reverse_hex(),
        wc_commit_hex: wc_commit.id().hex(),
        commit1_change_id,
        commit1_commit_hex,
        commit2_change_id,
        commit3_change_id,
        commit3_commit_hex,
        root_change_id: pollster::block_on(store.root_commit()).change_id().reverse_hex(),
    }
}

/// The op-log head's id, read through jj-lib: `Repo::op_log` snapshots first, as `jj op log` does.
fn op_head(workspace_root: &Path) -> String {
    let workspace = test_helpers::load_workspace(
        &test_helpers::test_settings(),
        workspace_root,
        &default_backend_factories(),
        &default_working_copy_factories(),
    )
    .expect("workspace load");
    let repo = pollster::block_on(workspace.load_at_head()).expect("load_at_head");
    repo.operation().id().hex()
}

fn checkout_state_path(workspace_root: &Path) -> std::path::PathBuf {
    workspace_root.join(".jj").join("working_copy").join("checkout")
}

// ── describe ──────────────────────────────────────────────────────────────────────

#[test]
fn describe_happy_path_rewrites_description_and_records_op_log() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo
        .describe(ChangeId(layout.commit1_change_id.clone()), "New description")
        .unwrap();

    assert!(result.committed, "the verb wrote an operation");
    assert!(result.new_change_ids.is_empty());
    assert!(result.abandoned_change_ids.is_empty());
    // Commit 1 is unrelated to `@` (a separate branch off root) — describing it must
    // not move the working copy.
    assert_eq!(
        result.working_copy_change_id.as_ref().expect("@").0,
        layout.wc_change_id
    );

    let change = repo.get_change(&ChangeId(layout.commit1_change_id)).unwrap();
    assert_eq!(change.description, "New description");

    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(
        ops[0].description,
        format!("describe commit {}", layout.commit1_commit_hex)
    );
    assert_eq!(
        result.new_op_id, ops[0].id,
        "MutationResult.new_op_id must match the op-log head"
    );
}

#[test]
fn describe_empty_string_makes_change_anonymous() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    repo.describe(ChangeId(layout.commit1_change_id.clone()), "").unwrap();

    let change = repo.get_change(&ChangeId(layout.commit1_change_id)).unwrap();
    assert_eq!(change.description, "");
    assert!(change.is_anonymous, "empty description + no bookmark must be anonymous");
}

/// Story 9.40: the stored description again rewrites nothing — `describe.rs:194-201` filters the
/// unchanged commit out and `tx.finish` says "Nothing changed." — so no operation is written and
/// the result is the pre-call head.
#[test]
fn describe_with_the_unchanged_text_writes_no_operation() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let result = repo
        .describe(ChangeId(layout.commit1_change_id.clone()), "Commit 1")
        .unwrap();

    assert_eq!(result.new_op_id, before, "the result is the pre-call head");
    assert!(!result.committed, "the verb wrote no operation");
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "no operation is written");
    assert_eq!(
        result.working_copy_change_id.as_ref().expect("@").0,
        layout.wc_change_id
    );
    assert!(result.finish.is_none());
    let change = repo.get_change(&ChangeId(layout.commit1_change_id)).unwrap();
    assert_eq!(change.description, "Commit 1");
    assert_eq!(
        change.commit_id.0, layout.commit1_commit_hex,
        "the commit is not rewritten"
    );
}

/// The same unchanged text with an unresolvable `immutable_heads()`: `jj describe` resolves the
/// immutable set in its rewritability check BEFORE it compares descriptions
/// (`check_rewritable_expr`, `describe.rs:102-104` @ v0.46.0), so it refuses there — the
/// no-change finish never gets to skip the resolution. Nothing is written.
#[test]
fn describe_with_the_unchanged_text_and_an_unresolvable_alias_refuses_like_the_cli() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    fs::write(
        fx.path.join(".jj").join("repo").join("config.toml"),
        crate::revert::UNRESOLVABLE_ALIAS,
    )
    .unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let err = repo
        .describe(ChangeId(layout.commit1_change_id), "Commit 1")
        .expect_err("the rewritability check resolves the immutable set");

    assert!(matches!(err, MutateError::Config { .. }), "{err:?}");
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "nothing is written");
}

/// A mutation that does not move `@` still finishes like the CLI's `finish_transaction`
/// (Story 9.26): `update_working_copy` checks `@` out UNCONDITIONALLY, which touches no file
/// (the tree did not change) but records the new operation in the working copy's checkout
/// state — so the next CLI command finds the working copy fresh at the head.
#[test]
fn describe_non_wc_change_records_the_new_operation_in_the_working_copy_state() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let checkout_path = checkout_state_path(&fx.path);

    let mut repo = Repo::open(&fx.path).unwrap();
    let result = repo
        .describe(ChangeId(layout.commit1_change_id), "unrelated change")
        .unwrap();

    let after = fs::read(&checkout_path).unwrap();
    let op_id: Vec<u8> = (0..result.new_op_id.0.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&result.new_op_id.0[i..i + 2], 16).unwrap())
        .collect();
    assert!(
        after.windows(op_id.len()).any(|w| w == op_id.as_slice()),
        "the checkout state must name the describe's operation"
    );
}

// ── new_change ───────────────────────────────────────────────────────────────────

#[test]
fn new_change_single_parent_creates_empty_child_and_switches_wc() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let checkout_path = checkout_state_path(&fx.path);
    let checkout_before = fs::read(&checkout_path).unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo
        .new_change(&[ChangeId(layout.commit3_change_id.clone())], &[], &[])
        .unwrap();

    assert_eq!(result.new_change_ids.len(), 1);
    assert_eq!(result.working_copy_change_id.as_ref(), Some(&result.new_change_ids[0]));
    assert!(result.abandoned_change_ids.is_empty());

    let new_change = repo.get_change(&result.new_change_ids[0]).unwrap();
    assert_eq!(new_change.description, "");
    assert_eq!(new_change.parents, vec![ChangeId(layout.commit3_change_id)]);

    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(ops[0].description, "new empty commit");
    assert_eq!(
        result.new_op_id, ops[0].id,
        "MutationResult.new_op_id must match the op-log head"
    );

    // Positive counterpart to `describe_non_wc_change_does_not_touch_on_disk_working_copy`:
    // moving `@` MUST update the on-disk working-copy state (workspace.check_out actually ran).
    let checkout_after = fs::read(&checkout_path).unwrap();
    assert_ne!(
        checkout_before, checkout_after,
        "a mutation that moves `@` must call workspace.check_out"
    );
}

#[test]
fn new_change_multiple_parents_creates_merge_commit() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo
        .new_change(
            &[
                ChangeId(layout.wc_change_id.clone()),
                ChangeId(layout.commit3_change_id.clone()),
            ],
            &[],
            &[],
        )
        .unwrap();

    assert_eq!(result.new_change_ids.len(), 1);
    let new_change = repo.get_change(&result.new_change_ids[0]).unwrap();
    assert_eq!(new_change.parents.len(), 2);
    assert!(new_change.parents.contains(&ChangeId(layout.wc_change_id)));
    assert!(new_change.parents.contains(&ChangeId(layout.commit3_change_id)));
}

#[test]
fn new_change_empty_parents_returns_invalid_input() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.new_change(&[], &[], &[]);

    assert!(matches!(result, Err(MutateError::InvalidInput { .. })));
}

// ── new_change_on ────────────────────────────────────────────────────────────────

/// The hex ids of `@`'s parents at the head — after `new_change_on`, the new change's parents.
fn wc_parent_hexes(workspace_root: &Path) -> Vec<String> {
    let settings = test_helpers::test_settings();
    let workspace = test_helpers::load_workspace(
        &settings,
        workspace_root,
        &default_backend_factories(),
        &default_working_copy_factories(),
    )
    .expect("oracle workspace load");
    let repo = pollster::block_on(workspace.load_at_head()).expect("oracle load_at_head");
    let wc = repo
        .view()
        .get_wc_commit_id(workspace.workspace_name())
        .expect("@")
        .clone();
    let commit = repo.store().get_commit(&wc).unwrap();
    commit
        .parent_ids()
        .iter()
        .map(jj_lib::object_id::ObjectId::hex)
        .collect()
}

fn revsets(names: &[&str]) -> Vec<String> {
    names.iter().map(|name| (*name).to_owned()).collect()
}

#[test]
fn new_change_on_a_local_bookmark_creates_a_child_of_its_commit() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    test_helpers::set_local_bookmark(&fx.path, "main", &[&layout.commit3_commit_hex]);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.new_change_on(&revsets(&["main"])).unwrap();

    assert!(result.committed);
    assert_eq!(result.new_change_ids.len(), 1);
    assert_eq!(result.working_copy_change_id.as_ref(), Some(&result.new_change_ids[0]));
    assert_eq!(wc_parent_hexes(&fx.path), vec![layout.commit3_commit_hex]);
    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(ops[0].description, "new empty commit");
    assert_eq!(result.new_op_id, ops[0].id);
}

#[test]
fn new_change_on_a_remote_bookmark_creates_a_child_of_its_remote_target() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    test_helpers::set_remote_bookmark(&fx.path, "main", "origin", &layout.commit1_commit_hex, false);
    let mut repo = Repo::open(&fx.path).unwrap();

    repo.new_change_on(&revsets(&["main@origin"])).unwrap();

    assert_eq!(wc_parent_hexes(&fx.path), vec![layout.commit1_commit_hex]);
}

/// A change id refuses a divergent change; a bookmark names one of its commits and resolves.
#[test]
fn new_change_on_a_bookmark_of_a_divergent_change_uses_the_bookmarks_commit() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let twin = test_helpers::add_divergent_twin(&fx.path, &layout.commit1_commit_hex, "divergent twin");
    test_helpers::set_local_bookmark(&fx.path, "main", &[&twin]);
    let mut repo = Repo::open(&fx.path).unwrap();

    repo.new_change_on(&revsets(&["main"])).unwrap();

    assert_eq!(wc_parent_hexes(&fx.path), vec![twin]);
}

#[test]
fn new_change_on_a_conflicted_bookmark_refuses_and_writes_nothing() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    test_helpers::set_local_bookmark(
        &fx.path,
        "main",
        &[&layout.commit1_commit_hex, &layout.commit3_commit_hex],
    );
    let mut repo = Repo::open(&fx.path).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let err = repo
        .new_change_on(&revsets(&["main"]))
        .expect_err("a conflicted ref refuses");

    assert!(
        matches!(&err, MutateError::RevsetResolutionError { reason, .. } if reason == "Name `main` is conflicted"),
        "{err:?}"
    );
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "nothing is written");
}

#[test]
fn new_change_on_an_unknown_name_refuses() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();

    let err = repo
        .new_change_on(&revsets(&["nope"]))
        .expect_err("an unknown name refuses");

    assert!(
        matches!(&err, MutateError::RevsetResolutionError { reason, .. } if reason == "Revision `nope` doesn't exist"),
        "{err:?}"
    );
    let err = repo
        .new_change_on(&revsets(&["main |"]))
        .expect_err("a parse error refuses");
    assert!(matches!(err, MutateError::RevsetParseError { .. }), "{err:?}");
}

#[test]
fn new_change_on_an_empty_union_or_list_refuses() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let err = repo
        .new_change_on(&revsets(&["none()"]))
        .expect_err("an empty union refuses");
    assert!(
        matches!(&err, MutateError::InvalidInput { reason, .. } if reason == "No revisions found to use as parent"),
        "{err:?}"
    );
    let err = repo.new_change_on(&[]).expect_err("an empty list refuses");
    assert!(matches!(err, MutateError::InvalidInput { .. }), "{err:?}");
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "nothing is written");
}

#[test]
fn new_change_on_drops_duplicates_and_merges_distinct_revsets() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    test_helpers::set_local_bookmark(&fx.path, "a", &[&layout.commit3_commit_hex]);
    test_helpers::set_local_bookmark(&fx.path, "b", &[&layout.wc_commit_hex]);
    let mut repo = Repo::open(&fx.path).unwrap();

    // The merge first: moving `@` off the fixture's empty `@` would abandon it otherwise.
    repo.new_change_on(&revsets(&["a", "b"])).unwrap();
    assert_eq!(
        wc_parent_hexes(&fx.path),
        vec![layout.commit3_commit_hex.clone(), layout.wc_commit_hex]
    );

    repo.new_change_on(&revsets(&["a", "a"])).unwrap();
    assert_eq!(wc_parent_hexes(&fx.path), vec![layout.commit3_commit_hex]);
}

// ── edit ─────────────────────────────────────────────────────────────────────────

#[test]
fn edit_switches_wc_without_creating_a_new_commit() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.edit(ChangeId(layout.commit3_change_id.clone())).unwrap();

    assert_eq!(
        result.working_copy_change_id.as_ref().expect("@").0,
        layout.commit3_change_id
    );
    assert!(result.new_change_ids.is_empty());
    assert!(result.abandoned_change_ids.is_empty());

    // No new commit: Commit 3's commit id (not just its change id) is unchanged.
    let change = repo.get_change(&ChangeId(layout.commit3_change_id)).unwrap();
    assert_eq!(change.commit_id.0, layout.commit3_commit_hex);

    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(ops[0].description, format!("edit commit {}", layout.commit3_commit_hex));
    assert_eq!(
        result.new_op_id, ops[0].id,
        "MutationResult.new_op_id must match the op-log head"
    );
}

/// Story 9.38: editing the commit that already is the (non-discardable) `@` takes the CLI's
/// "Already editing that commit." early return, so no operation is written.
#[test]
fn edit_of_the_current_non_discardable_wc_writes_no_operation() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();
    repo.edit(ChangeId(layout.commit3_change_id.clone())).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let result = repo.edit(ChangeId(layout.commit3_change_id.clone())).unwrap();

    assert_eq!(result.new_op_id, before, "the result is the pre-call head");
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "no operation is written");
    assert!(result.finish.is_none());
    assert_eq!(
        result.working_copy_change_id.as_ref().expect("@").0,
        layout.commit3_change_id
    );
}

/// Story 9.38: the fixture's `@` is discardable (empty, undescribed). jj-lib's `MutableRepo::edit`
/// would abandon and re-add it; the CLI returns "Already editing that commit." before opening a
/// transaction (`edit.rs:65-66` @ v0.46.0), so nothing is written and `@` keeps its commit id.
#[test]
fn edit_of_the_current_discardable_wc_writes_no_operation() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let result = repo.edit(ChangeId(layout.wc_change_id.clone())).unwrap();

    assert_eq!(result.new_op_id, before, "the result is the pre-call head");
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "no operation is written");
    assert!(result.finish.is_none());
    assert_eq!(
        result.working_copy_change_id.as_ref().expect("@").0,
        layout.wc_change_id
    );
    let change = repo.get_change(&ChangeId(layout.wc_change_id)).unwrap();
    assert_eq!(change.commit_id.0, layout.wc_commit_hex, "`@` stays the same commit");
}

/// The rewritability check runs before the early return (`edit.rs:62-64` @ v0.46.0): an immutable
/// current `@` refuses, as `jj edit @` does, and nothing is written.
#[test]
fn edit_of_an_immutable_current_wc_refuses() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    fs::write(
        fx.path.join(".jj").join("repo").join("config.toml"),
        "[revset-aliases]\n'immutable_heads()' = '@'\n",
    )
    .unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let before = repo.op_log(Some(1)).unwrap().swap_remove(0).id;

    let err = repo
        .edit(ChangeId(layout.wc_change_id))
        .expect_err("an immutable `@` is not rewritable");

    assert!(matches!(err, MutateError::Immutable { .. }), "{err:?}");
    assert_eq!(repo.op_log(Some(1)).unwrap()[0].id, before, "nothing is written");
}

// ── abandon ──────────────────────────────────────────────────────────────────────

#[test]
fn abandon_non_wc_change_rebases_descendants_and_reports_the_abandoned_change() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.abandon(&[ChangeId(layout.commit1_change_id.clone())]).unwrap();

    assert!(result.new_change_ids.is_empty());
    assert_eq!(
        result.abandoned_change_ids,
        vec![ChangeId(layout.commit1_change_id.clone())]
    );
    // Commit 1 is unrelated to `@` — abandoning it must not move the working copy.
    assert_eq!(
        result.working_copy_change_id.as_ref().expect("@").0,
        layout.wc_change_id
    );

    let not_found = repo.get_change(&ChangeId(layout.commit1_change_id));
    assert!(not_found.is_err(), "abandoned change must no longer resolve");

    // Commit 2 (Commit 1's child) is rebased onto root; Commit 3 still has Commit 2 as
    // its parent (rebase preserves change ids, only commit ids change).
    let commit3 = repo.get_change(&ChangeId(layout.commit3_change_id)).unwrap();
    assert_eq!(commit3.parents, vec![ChangeId(layout.commit2_change_id)]);

    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(
        ops[0].description,
        format!("abandon commit {}", layout.commit1_commit_hex)
    );
    assert_eq!(
        result.new_op_id, ops[0].id,
        "MutationResult.new_op_id must match the op-log head"
    );
}

#[test]
fn abandon_wc_itself_creates_new_empty_wc() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.abandon(&[ChangeId(layout.wc_change_id.clone())]).unwrap();

    assert_eq!(result.new_change_ids.len(), 1);
    assert_ne!(
        result.new_change_ids[0].0, layout.wc_change_id,
        "abandoning @ must mint a fresh change"
    );
    assert_eq!(result.working_copy_change_id.as_ref(), Some(&result.new_change_ids[0]));
    assert_eq!(result.abandoned_change_ids, vec![ChangeId(layout.wc_change_id)]);

    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(ops[0].description, format!("abandon commit {}", layout.wc_commit_hex));
    assert_eq!(
        result.new_op_id, ops[0].id,
        "MutationResult.new_op_id must match the op-log head"
    );
}

/// With MORE THAN ONE target, `abandon` switches to the CLI's plural description —
/// `abandon commit <first> and <n-1> more` (`cli/src/commands/abandon.rs:182-190` @ v0.47.1) —
/// where the targets are the evaluated revset's: descendants before ancestors, each once, whatever order and
/// repetition the arguments have.
#[test]
fn abandon_several_changes_lists_them_in_revset_order_once() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    // Ancestor first and named twice, so neither argument order nor its length can pass.
    let result = repo
        .abandon(&[
            ChangeId(layout.commit1_change_id.clone()),
            ChangeId(layout.commit3_change_id.clone()),
            ChangeId(layout.commit1_change_id.clone()),
        ])
        .unwrap();

    assert_eq!(
        result.abandoned_change_ids,
        vec![
            ChangeId(layout.commit3_change_id.clone()),
            ChangeId(layout.commit1_change_id.clone())
        ]
    );
    let ops = repo.op_log(Some(1)).unwrap();
    assert_eq!(
        ops[0].description,
        format!("abandon commit {} and 1 more", layout.commit3_commit_hex)
    );
    assert!(repo.get_change(&ChangeId(layout.commit1_change_id)).is_err());
    assert!(repo.get_change(&ChangeId(layout.commit3_change_id)).is_err());
}

#[test]
fn abandon_deletes_bookmarks_pointing_only_at_the_abandoned_commit() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    test_helpers::set_local_bookmark(&fx.path, "doomed", &[&layout.commit1_commit_hex]);
    let mut repo = Repo::open(&fx.path).unwrap();
    assert!(
        repo.list_bookmarks(&crate::all_remotes())
            .unwrap()
            .iter()
            .any(|b| b.name == "doomed"),
        "fixture setup: bookmark must exist before abandon"
    );

    repo.abandon(&[ChangeId(layout.commit1_change_id)]).unwrap();

    assert!(
        !repo
            .list_bookmarks(&crate::all_remotes())
            .unwrap()
            .iter()
            .any(|b| b.name == "doomed"),
        "abandon's delete_abandoned_bookmarks:true must remove a bookmark that pointed only at the abandoned commit"
    );
}

#[test]
fn abandon_empty_slice_returns_invalid_input() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.abandon(&[]);

    assert!(matches!(
        result,
        Err(MutateError::InvalidInput { reason, .. }) if reason == "abandon requires at least one change id"
    ));
}

/// A verb call that refuses.
type Refused = fn(&mut Repo) -> MutateError;

/// The CLI refuses a missing `required = true` argument of `bookmark create|delete` and
/// `file track|untrack` in clap, before its command body snapshots; `abandon`'s empty list is
/// Zanshin's own refusal (`jj abandon` alone abandons `@`), made at the same point. A dirty
/// working copy stays unsnapshotted and no operation is written.
#[test]
fn an_empty_argument_writes_no_operation_on_a_dirty_working_copy() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    fs::write(fx.path.join("unsnapshotted.txt"), "edited before a refusal\n").unwrap();
    let before = op_head(&fx.path);

    let calls: [(&str, Refused); 5] = [
        ("abandon", |repo| repo.abandon(&[]).unwrap_err()),
        ("bookmark_create", |repo| repo.bookmark_create(&[], None).unwrap_err()),
        ("bookmark_delete", |repo| repo.bookmark_delete(&[]).unwrap_err()),
        ("file_track", |repo| repo.file_track(&[], false).unwrap_err()),
        ("file_untrack", |repo| repo.file_untrack(&[]).unwrap_err()),
    ];

    for (verb, call) in calls {
        let refusal = call(&mut repo);
        assert!(
            matches!(refusal, MutateError::InvalidInput { .. }),
            "{verb}: {refusal:?}"
        );
        assert_eq!(op_head(&fx.path), before, "{verb} wrote an operation");
    }
    assert!(
        repo.snapshot().unwrap().was_snapshot_taken,
        "the edit is still unsnapshotted"
    );
}

// ── shared ChangeNotFound behavior across all four mutations ────────────────────────

#[test]
fn every_mutation_returns_change_not_found_for_a_bogus_id() {
    test_helpers::pin_test_env();
    for bogus in [
        ChangeId(String::new()),
        ChangeId("qpvuntsmwlqtpvuntsmwlqtpvuntsm".to_owned()),
    ] {
        let fx = extract_fixture("tiny-3-commits").unwrap();
        let mut repo = Repo::open(&fx.path).unwrap();

        assert!(matches!(
            repo.describe(bogus.clone(), "x"),
            Err(MutateError::ChangeNotFound { .. })
        ));
        assert!(matches!(
            repo.new_change(std::slice::from_ref(&bogus), &[], &[]),
            Err(MutateError::ChangeNotFound { .. })
        ));
        assert!(matches!(
            repo.edit(bogus.clone()),
            Err(MutateError::ChangeNotFound { .. })
        ));
        assert!(matches!(
            repo.abandon(std::slice::from_ref(&bogus)),
            Err(MutateError::ChangeNotFound { .. })
        ));
    }
}

// ── crash-safety guards (Review: Edge Case Hunter) ──────────────────────────────────

#[test]
fn describe_root_commit_returns_invalid_input_not_a_panic() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.describe(ChangeId(layout.root_change_id), "x");

    assert!(matches!(result, Err(MutateError::InvalidInput { .. })));
}

#[test]
fn abandon_root_commit_returns_invalid_input_not_a_panic() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let mut repo = Repo::open(&fx.path).unwrap();

    let result = repo.abandon(&[ChangeId(layout.root_change_id)]);

    assert!(matches!(result, Err(MutateError::InvalidInput { .. })));
}

/// The CLI's `DivergentChangeId` refusal (`lib/src/revset.rs:2938-2946` @ v0.46.0), never a guess.
#[test]
fn every_mutation_refuses_a_divergent_change_id() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let layout = oracle_layout(&fx.path);
    let _twin_commit_hex = test_helpers::add_divergent_twin(&fx.path, &layout.commit1_commit_hex, "twin");
    let divergent = ChangeId(layout.commit1_change_id);
    let mut repo = Repo::open(&fx.path).unwrap();
    let refused = |result: Result<zanshin_jj::MutationResult, MutateError>| {
        matches!(result, Err(MutateError::RevsetResolutionError { reason, hints })
            if reason.ends_with("is divergent") && hints.len() == 3)
    };

    assert!(refused(repo.describe(divergent.clone(), "x")));
    assert!(refused(repo.new_change(std::slice::from_ref(&divergent), &[], &[])));
    assert!(refused(repo.edit(divergent.clone())));
    assert!(refused(repo.abandon(std::slice::from_ref(&divergent))));
}
