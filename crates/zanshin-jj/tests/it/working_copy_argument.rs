// SPDX-License-Identifier: MIT

//! The revision argument `@` names the working-copy commit the pre-verb snapshot has just
//! recorded, as in the CLI — for a divergent `@` too, whose change id jj refuses and whose
//! commit id the snapshot replaces.

use std::fs;
use std::ops::ControlFlow;

use test_helpers::extract_fixture;
use zanshin_jj::{BookmarkMoveOptions, Change, ChangeId, Repo, RevertOptions};

fn changes(repo: &mut Repo, revset: &str) -> Vec<Change> {
    let mut out = Vec::new();
    let flow = repo.eval_revset(revset, |change| {
        out.push(change);
        ControlFlow::Continue(())
    });
    assert!(flow.unwrap().is_continue());
    out
}

/// `real-shapes` with `@` on the second commit of its divergent change, and `src/parser.rs`
/// changed on disk since; returns that commit's id from before the snapshot.
fn divergent_at_with_a_changed_file() -> (test_helpers::FixtureHandle, Repo, String) {
    test_helpers::pin_test_env();
    let fixture = extract_fixture("real-shapes").unwrap();
    let mut repo = Repo::open(&fixture.path).unwrap();
    let second = changes(&mut repo, "refactor").remove(0);
    assert!(second.divergent);
    repo.edit(ChangeId(second.commit_id.0.clone())).unwrap();
    fs::write(fixture.path.join("src/parser.rs"), "changed on disk\n").unwrap();
    (fixture, repo, second.commit_id.0)
}

#[test]
fn new_on_at_hangs_on_the_snapshot_commit_and_leaves_the_replaced_one_hidden() {
    let (_fixture, mut repo, before) = divergent_at_with_a_changed_file();

    let result = repo.new_change(&[ChangeId("@".to_owned())], &[], &[]).unwrap();

    let born = changes(&mut repo, &result.new_change_ids[0].0).remove(0);
    assert_eq!(born.parents.len(), 1);
    let parent = changes(&mut repo, &format!("{}-", born.commit_id.0)).remove(0);
    assert_ne!(
        parent.commit_id.0, before,
        "the parent is the commit the snapshot recorded"
    );
    assert_eq!(parent.description, "Refactor the parser again");
    assert!(
        changes(&mut repo, "all()").iter().all(|c| c.commit_id.0 != before),
        "the replaced commit stays hidden"
    );
    assert!(changes(&mut repo, &format!("children({before})")).is_empty());
}

#[test]
fn revert_before_at_lands_before_the_snapshot_commit() {
    let (_fixture, mut repo, before) = divergent_at_with_a_changed_file();
    let c3 = changes(&mut repo, r#"description(exact:"Fix parser")"#).remove(0);

    repo.revert(&RevertOptions {
        revisions: vec![c3.id.clone()],
        insert_before: vec![ChangeId("@".to_owned())],
        ..RevertOptions::default()
    })
    .unwrap();

    let at = changes(&mut repo, "@").remove(0);
    assert_ne!(at.commit_id.0, before);
    let reverted = changes(&mut repo, "@-").remove(0);
    assert!(
        reverted.description.starts_with("Revert \"Fix parser\""),
        "{reverted:?}"
    );
    assert!(changes(&mut repo, &format!("children({before})")).is_empty());
}

/// A workspace without a working-copy commit has nothing `@` can name: refused, as the CLI's
/// `@` is.
#[test]
fn at_without_a_working_copy_commit_is_refused() {
    test_helpers::pin_test_env();
    let fixture = extract_fixture("real-shapes").unwrap();
    let mut repo = Repo::open(&fixture.path).unwrap();
    repo.workspace_forget(&[]).expect("forget the own workspace");

    let err = repo
        .new_change(&[ChangeId("@".to_owned())], &[], &[])
        .expect_err("no @");
    assert!(err.to_string().contains("working-copy commit"), "{err:?}");
}

/// A drop on the divergent card the layout draws second sends that card's commit id: the bookmark
/// lands on that commit, not on its twin.
#[test]
fn a_bookmark_moved_to_a_divergent_commit_id_lands_on_that_commit_not_its_twin() {
    test_helpers::pin_test_env();
    let fixture = extract_fixture("real-shapes").unwrap();
    let mut repo = Repo::open(&fixture.path).unwrap();
    let on = changes(&mut repo, "refactor").remove(0);
    assert!(on.divergent);
    let twin = changes(&mut repo, &format!("change_id({}) ~ refactor", on.id.0)).remove(0);

    repo.bookmark_move(&BookmarkMoveOptions {
        names: vec!["refactor".to_owned()],
        to: Some(twin.commit_id.0.clone()),
        ..BookmarkMoveOptions::default()
    })
    .unwrap();

    assert_eq!(changes(&mut repo, "refactor").remove(0).commit_id, twin.commit_id);
}
