// SPDX-License-Identifier: MIT

//! Shapes of the `real-shapes` fixture, read through the crate's own public API: the divergent
//! change and its bookmark, the hidden commit, the tag and the bookmark named `v1`, the two
//! merges, the immutable commit with a mutable child, and `origin`'s bookmarks.

use std::ops::ControlFlow;

use test_helpers::extract_fixture;
use zanshin_jj::{BookmarkKind, Change, ConflictState, Repo, TagKind};

fn changes(repo: &mut Repo, revset: &str) -> Vec<Change> {
    let mut out = Vec::new();
    let flow = repo.eval_revset(revset, |change| {
        out.push(change);
        ControlFlow::Continue(())
    });
    assert!(flow.unwrap().is_continue());
    out
}

fn open() -> (test_helpers::FixtureHandle, Repo) {
    test_helpers::pin_test_env();
    let fixture = extract_fixture("real-shapes").unwrap();
    let repo = Repo::open(&fixture.path).unwrap();
    (fixture, repo)
}

#[test]
fn the_divergent_change_has_two_commits_and_a_bookmark_on_its_second() {
    let (_fixture, mut repo) = open();
    let divergent = changes(&mut repo, "divergent()");
    assert_eq!(divergent.len(), 2);
    assert_eq!(divergent[0].id, divergent[1].id);
    assert_ne!(divergent[0].commit_id, divergent[1].commit_id);

    let bookmarked = changes(&mut repo, "refactor");
    assert_eq!(bookmarked.len(), 1);
    assert_eq!(bookmarked[0].description, "Refactor the parser again");
    assert!(bookmarked[0].divergent);
}

#[test]
fn the_rewritten_commit_is_hidden_and_a_revset_naming_it_shows_it() {
    let (_fixture, mut repo) = open();
    let described = changes(&mut repo, r#"description(exact:"Write notes")"#);
    assert_eq!(described.len(), 1);
    let evolution = repo.evolog(Some(&described[0].commit_id.0), None).unwrap();
    let hidden = &evolution[0].predecessor_commit_ids[0].0;

    assert!(changes(&mut repo, "all()").iter().all(|c| &c.commit_id.0 != hidden));
    let shown = changes(&mut repo, &format!("all() | {hidden}"));
    let found = shown.iter().find(|c| &c.commit_id.0 == hidden).unwrap();
    assert_eq!(found.description, "Draft notes");
}

#[test]
fn the_tag_and_the_bookmark_named_v1_point_at_different_commits() {
    let (_fixture, mut repo) = open();
    let tag = repo
        .list_tags()
        .unwrap()
        .into_iter()
        .find(|t| t.name == "v1" && t.kind == TagKind::Local);
    let bookmark = repo
        .list_bookmarks(&zanshin_jj::BookmarkListOptions::default())
        .unwrap()
        .into_iter()
        .find(|b| b.name == "v1" && b.kind == BookmarkKind::Local);
    let (tag, bookmark) = (tag.unwrap().target.unwrap(), bookmark.unwrap().target.unwrap());
    assert_ne!(tag, bookmark);
}

/// The change id of a divergent change names two commits; the commit id names the one the
/// bookmark or the tag points at.
#[test]
fn a_bookmark_and_a_tag_name_the_commit_they_point_at() {
    let (_fixture, mut repo) = open();
    let refactor = repo
        .list_bookmarks(&zanshin_jj::BookmarkListOptions::default())
        .unwrap()
        .into_iter()
        .find(|b| b.name == "refactor")
        .unwrap();
    let bookmarked = changes(&mut repo, "refactor").remove(0);
    assert_eq!(refactor.target_commit_id, Some(bookmarked.commit_id));
    let tag = repo.list_tags().unwrap().into_iter().find(|t| t.name == "v1").unwrap();
    let c1 = changes(&mut repo, r#"description(exact:"Initial commit")"#).remove(0);
    assert_eq!(tag.target_commit_id, Some(c1.commit_id));
}

#[test]
fn it_holds_a_clean_merge_and_a_conflicted_merge() {
    let (_fixture, mut repo) = open();
    let merges = changes(&mut repo, "merges()");
    assert_eq!(merges.len(), 2);
    let conflicted = changes(&mut repo, "conflicts()");
    assert_eq!(conflicted.len(), 1);
    assert!(matches!(conflicted[0].conflict, ConflictState::Conflicted { .. }));
    assert!(merges.iter().any(|m| m.commit_id == conflicted[0].commit_id));
}

#[test]
fn an_immutable_commit_has_a_mutable_child() {
    let (_fixture, mut repo) = open();
    assert_eq!(changes(&mut repo, "main & mutable()").len(), 1);
    assert_eq!(changes(&mut repo, "main- & immutable()").len(), 1);
}

#[test]
fn origin_has_a_tracked_bookmark_behind_its_local_one_and_an_untracked_one() {
    let (_fixture, mut repo) = open();
    let rows = repo
        .list_bookmarks(&zanshin_jj::BookmarkListOptions {
            all_remotes: true,
            ..Default::default()
        })
        .unwrap();
    let remote = |name: &str| {
        rows.iter()
            .find_map(|b| match &b.kind {
                BookmarkKind::Remote {
                    remote_name,
                    tracked,
                    behind,
                    ..
                } if b.name == name && remote_name == "origin" => Some((*tracked, *behind)),
                _ => None,
            })
            .unwrap()
    };

    let (tracked, behind) = remote("main");
    assert!(tracked);
    assert_eq!(behind.unwrap().lower, 1);
    assert_eq!(remote("feature"), (false, None));
    assert!(!rows
        .iter()
        .any(|b| b.name == "feature" && b.kind == BookmarkKind::Local));
}
