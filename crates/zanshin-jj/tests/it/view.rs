// SPDX-License-Identifier: MIT

//! Fixture tests for the direct `View` reads of Story 9.2 — `Repo::list_tags` (reworked into the
//! `jj tag list --all-remotes` rows by Story 9.59), `Repo::list_heads` and
//! `Repo::list_working_copies`.
//!
//! The fixtures carry no remote refs (regenerating them is forbidden), so the tracked/untracked
//! remote-tag rows are constructed in-test via `test_helpers::set_remote_tag`.

use std::collections::HashSet;
use std::fs;
use std::path::Path;

use jj_lib::default_backend_factories::{default_backend_factories, default_working_copy_factories};
use jj_lib::object_id::ObjectId;
use jj_lib::repo::Repo as _;
use jj_lib::workspace::Workspace;
use tempfile::TempDir;
use test_helpers::{add_commit_off_root, add_workspace, extract_fixture, set_remote_tag, set_tag};
use zanshin_jj::{ChangeId, Repo, Tag, TagKind, ViewError};

/// Opens the fixture as a raw jj-lib `Workspace` for oracle reads.
fn oracle_workspace(root: &Path) -> Workspace {
    test_helpers::load_workspace(
        &test_helpers::test_settings(),
        root,
        &default_backend_factories(),
        &default_working_copy_factories(),
    )
    .expect("oracle workspace load")
}

/// The change id (reverse-hex) of the commit whose hex commit id is `commit_hex` — an
/// independent jj-lib oracle for the tag rows' `target`.
fn change_id_of(workspace_root: &Path, commit_hex: &str) -> String {
    let workspace = oracle_workspace(workspace_root);
    let repo = pollster::block_on(workspace.load_at_head()).unwrap();
    let commit_id = jj_lib::backend::CommitId::try_from_hex(commit_hex).expect("valid commit hex");
    repo.store().get_commit(&commit_id).unwrap().change_id().reverse_hex()
}

/// The head commit ids jj-lib's `View::heads()` holds — an unordered oracle for `list_heads`.
fn head_hexes(workspace_root: &Path) -> HashSet<String> {
    let workspace = oracle_workspace(workspace_root);
    let repo = pollster::block_on(workspace.load_at_head()).unwrap();
    repo.view().heads().iter().map(ObjectId::hex).collect()
}

/// The `(workspace name, wc commit hex)` pairs jj-lib's `View::wc_commit_ids()` holds.
fn wc_pairs(workspace_root: &Path) -> Vec<(String, String)> {
    let workspace = oracle_workspace(workspace_root);
    let repo = pollster::block_on(workspace.load_at_head()).unwrap();
    repo.view()
        .wc_commit_ids()
        .iter()
        .map(|(name, id)| (name.as_str().to_owned(), id.hex()))
        .collect()
}

/// Removes `op_heads` so the next head resolution fails — the `ViewError::Backend` driver.
fn corrupt_op_heads(workspace_root: &Path) {
    fs::remove_dir_all(workspace_root.join(".jj").join("repo").join("op_heads")).unwrap();
}

// ── Tags: absence is an empty list, never an error ───────────────────────────

#[test]
fn tags_on_untouched_tiny_returns_empty() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();
    assert!(tags.is_empty(), "tiny fixture ships no tags; got {tags:?}");
}

// ── Tags: a local tag resolves to its target's CHANGE id ─────────────────────

#[test]
fn tags_local_resolves_to_the_targets_change_id() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.2: tagged");
    set_tag(&fx.path, "v1", &[&commit]);
    let expected = change_id_of(&fx.path, &commit);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    assert_eq!(
        tags,
        [Tag {
            name: "v1".to_owned(),
            target: Some(ChangeId(expected)),
            target_commit_id: Some(zanshin_jj::CommitId(commit.clone())),
            target_prefix_len: tags[0].target_prefix_len,
            target_offset: None,
            conflicted: false,
            synced: true,
            kind: TagKind::Local,
        }],
        "target must be the commit's change id"
    );
}

/// A `TagKind::Remote` of `remote` and `tracked`.
fn remote(remote_name: &str, tracked: bool) -> TagKind {
    TagKind::Remote {
        remote_name: remote_name.to_owned(),
        tracked,
    }
}

// ── Tags: a tracked remote tag is an ADDITIONAL row, synced ones included ────

/// `--all-remotes` lists a tracked remote tag pointing at the SAME commit as the local one too:
/// the list is `jj tag list --all-remotes` (Story 9.59), whose `include_synced_remotes` keeps it.
#[test]
fn tags_tracked_remote_adds_a_row_even_when_synced_with_the_local_one() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.2: tagged");
    set_tag(&fx.path, "v1", &[&commit]);
    set_remote_tag(&fx.path, "v1", "origin", &commit, true);
    let expected = change_id_of(&fx.path, &commit);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    assert_eq!(tags.len(), 2, "local + tracked-remote = two rows; got {tags:?}");
    // The local row first, its tracked remote rows under it.
    assert_eq!(tags[0].kind, TagKind::Local, "Local must precede Remote for one name");
    assert_eq!(tags[1].kind, remote("origin", true));
    assert!(
        tags.iter()
            .all(|t| t.name == "v1" && t.target.as_ref().map(|c| c.0.as_str()) == Some(expected.as_str()) && t.synced),
        "both rows name the same tag and target, both synced; got {tags:?}"
    );
}

/// A remote row must report the REMOTE ref's own target. Every other remote-tag test points the
/// local and the remote tag at the same commit, so a row that wrongly reused the local target
/// would pass all of them; here the two targets differ, which is the ordinary state after a local
/// retag or a fetch that moved `v1@origin`.
#[test]
fn tags_remote_row_reports_the_remote_refs_own_target() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let local_commit = add_commit_off_root(&fx.path, "9.2: local target");
    let remote_commit = add_commit_off_root(&fx.path, "9.2: remote target");
    set_tag(&fx.path, "v1", &[&local_commit]);
    set_remote_tag(&fx.path, "v1", "origin", &remote_commit, true);
    let local_change = change_id_of(&fx.path, &local_commit);
    let remote_change = change_id_of(&fx.path, &remote_commit);
    assert_ne!(local_change, remote_change, "the two targets must genuinely differ");

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    assert_eq!(tags.len(), 2, "local + tracked-remote = two rows; got {tags:?}");
    assert_eq!(tags[0].kind, TagKind::Local);
    assert_eq!(
        tags[0].target,
        Some(ChangeId(local_change)),
        "the Local row keeps the local target"
    );
    assert!(
        !tags[0].synced,
        "a tracked remote elsewhere makes the local row unsynced"
    );
    assert_eq!(tags[1].kind, remote("origin", true));
    assert_eq!(
        tags[1].target,
        Some(ChangeId(remote_change)),
        "the Remote row must report the REMOTE ref's target, not the local one"
    );
    assert!(!tags[1].synced);
}

/// A tracked remote tag with NO local counterpart lists an absent local row (the CLI's
/// "deleted" tag) and then one row per remote, in remote-name order.
#[test]
fn tags_remote_only_rows_sort_by_remote_name() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.2: tagged");
    // Written out of remote order; no local tag of this name exists.
    set_remote_tag(&fx.path, "v1", "upstream", &commit, true);
    set_remote_tag(&fx.path, "v1", "origin", &commit, true);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    let seen: Vec<(&str, &TagKind, bool)> = tags
        .iter()
        .map(|t| (t.name.as_str(), &t.kind, t.target.is_some()))
        .collect();
    assert_eq!(
        seen,
        vec![
            ("v1", &TagKind::Local, false),
            ("v1", &remote("origin", true), true),
            ("v1", &remote("upstream", true), true),
        ],
        "a remote-only tag is listed under an absent local row, remotes in name order"
    );
}

// ── Tags: an untracked remote tag is its own row ─────────────────────────────

#[test]
fn tags_list_an_untracked_remote_as_an_untracked_row() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.2: tagged");
    set_remote_tag(&fx.path, "loose", "origin", &commit, false);
    let expected = change_id_of(&fx.path, &commit);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    assert_eq!(
        tags,
        [Tag {
            name: "loose".to_owned(),
            target: Some(ChangeId(expected)),
            target_commit_id: Some(zanshin_jj::CommitId(commit.clone())),
            target_prefix_len: tags[0].target_prefix_len,
            target_offset: None,
            conflicted: false,
            synced: false,
            kind: remote("origin", false),
        }],
        "`--all-remotes` lists an untracked remote tag, and no local row for it"
    );
}

// ── Tags: the Git-tracking `git` remote is left out ──────────────────────────

/// On a Git-backed repo the `git` rows are dropped after collecting (Story 9.59), the other remote
/// rows of the same name stay.
#[test]
fn tags_drop_the_git_remote_rows() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.59: tagged");
    set_tag(&fx.path, "v1", &[&commit]);
    set_remote_tag(&fx.path, "v1", "git", &commit, true);
    set_remote_tag(&fx.path, "v1", "origin", &commit, true);
    set_remote_tag(&fx.path, "v2", "git", &commit, false);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    let seen: Vec<(&str, &TagKind)> = tags.iter().map(|t| (t.name.as_str(), &t.kind)).collect();
    assert_eq!(seen, vec![("v1", &TagKind::Local), ("v1", &remote("origin", true))]);
}

/// The `git` rows are dropped AFTER collecting: a tracked `v1@git` pointing elsewhere still makes
/// the local row unsynced, though the row itself is not listed.
#[test]
fn tags_local_synced_still_reads_a_dropped_git_ref() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let local = add_commit_off_root(&fx.path, "9.59: local");
    let elsewhere = add_commit_off_root(&fx.path, "9.59: elsewhere");
    set_tag(&fx.path, "v1", &[&local]);
    set_remote_tag(&fx.path, "v1", "git", &elsewhere, true);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    assert_eq!(tags.len(), 1, "no `@git` row; got {tags:?}");
    assert_eq!(tags[0].kind, TagKind::Local);
    assert!(!tags[0].synced, "the dropped git ref points elsewhere");
}

// ── Tags: `ui.tag-list-sort-keys` orders the items ───────────────────────────

/// The sort keys come from `ui.tag-list-sort-keys`; they sort ITEMS, so a tracked remote row stays
/// under its local row. A malformed value refuses `ViewError::Config`.
#[test]
fn tags_sort_by_the_config_keys() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.59: tagged");
    set_tag(&fx.path, "v1", &[&commit]);
    set_tag(&fx.path, "v2", &[&commit]);
    set_remote_tag(&fx.path, "v1", "origin", &commit, true);
    let set_keys = |value: &str| {
        zanshin_jj::config_set(
            Some(&fx.path),
            &zanshin_jj::ConfigTarget::Scope(zanshin_jj::ConfigScope::Repo),
            "ui.tag-list-sort-keys",
            value,
        )
        .result
        .expect("config set");
    };
    let mut repo = Repo::open(&fx.path).unwrap();
    let labels = |repo: &mut Repo| -> Vec<String> {
        repo.list_tags()
            .unwrap()
            .into_iter()
            .map(|t| match t.kind {
                TagKind::Local => t.name,
                TagKind::Remote { remote_name, .. } => format!("{}@{remote_name}", t.name),
            })
            .collect()
    };
    assert_eq!(labels(&mut repo), ["v1", "v1@origin", "v2"]);

    set_keys("[\"name-\"]");
    assert_eq!(labels(&mut repo), ["v2", "v1", "v1@origin"]);

    set_keys("\"name\"");
    let err = repo.list_tags().expect_err("not an array");
    assert!(
        matches!(&err, ViewError::Config(zanshin_jj::ConfigError::Load { reason, .. })
            if reason.contains("ui.tag-list-sort-keys")),
        "{err:?}"
    );
}

// ── Tags: a conflicted target uses the FIRST added id (listing scope only) ────

#[test]
fn tags_conflicted_target_uses_first_added_change_id() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let first = add_commit_off_root(&fx.path, "9.2: conflict a");
    let second = add_commit_off_root(&fx.path, "9.2: conflict b");
    set_tag(&fx.path, "contested", &[&first, &second]);
    let expected = change_id_of(&fx.path, &first);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    assert_eq!(tags.len(), 1, "a conflicted tag is still ONE row; got {tags:?}");
    assert_eq!(
        tags[0].target,
        Some(ChangeId(expected)),
        "a conflicted tag must resolve to the FIRST added id's change id"
    );
    assert!(tags[0].conflicted);
}

// ── Tags: sorted by name, each local row before its remote rows ──────────────

#[test]
fn tags_are_sorted_by_name_then_kind() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.2: tagged");
    // Written out of order; the listing must still come back sorted.
    set_tag(&fx.path, "v2", &[&commit]);
    set_tag(&fx.path, "v1", &[&commit]);
    set_remote_tag(&fx.path, "v1", "origin", &commit, true);

    let mut repo = Repo::open(&fx.path).unwrap();
    let tags = repo.list_tags().unwrap();

    let seen: Vec<(&str, &TagKind)> = tags.iter().map(|t| (t.name.as_str(), &t.kind)).collect();
    assert_eq!(
        seen,
        vec![
            ("v1", &TagKind::Local),
            ("v1", &remote("origin", true)),
            ("v2", &TagKind::Local),
        ],
        "tags must be sorted by name then kind"
    );
}

// ── Tags: backend failure ────────────────────────────────────────────────────

#[test]
fn tags_on_corrupt_repo_returns_backend_error() {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().unwrap();
    Repo::init(&zanshin_jj::InitOptions {
        path: std::path::PathBuf::from(tmp.path()),
        ..Default::default()
    })
    .result
    .unwrap();
    let mut repo = Repo::open(tmp.path()).unwrap();

    // Corrupt AFTER open: every listing re-resolves to head per call (ADR-0002).
    corrupt_op_heads(tmp.path());

    let result = repo.list_tags();
    assert!(
        matches!(result, Err(ViewError::Precondition(zanshin_jj::PreconditionError::Backend(_)))),
        "the pre-verb snapshot fails first (Story 9.26, as the CLI would): corrupt op_heads must yield ViewError::Backend, got: {result:?}"
    );
}

/// The OTHER half of `list_tags`' documented `ViewError::Backend`: a failing STORE read, not a
/// failing head resolution. Resolving a tag's target to a change id needs the commit object, so
/// removing exactly that loose object exercises the `change_of` arm. jj-lib 0.44.0 internals — a
/// pin bump may move where the failure surfaces; re-verify this test then.
#[test]
fn tags_store_read_failure_returns_backend_error() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "9.2: tagged");
    set_tag(&fx.path, "v1", &[&commit]);

    // The handle must never have loaded the commit before it is removed — the store caches
    // every commit it reads.
    fs::remove_file(
        fx.path
            .join(".jj")
            .join("repo")
            .join("store")
            .join("git")
            .join("objects")
            .join(&commit[..2])
            .join(&commit[2..]),
    )
    .unwrap();

    let mut repo = Repo::open(&fx.path).unwrap();
    let result = repo.list_tags();
    assert!(
        matches!(result, Err(ViewError::Backend(_))),
        "an unreadable tag target must yield ViewError::Backend, got: {result:?}"
    );
}

// ── Heads: the same set jj-lib holds, sorted by hex (our determinism guarantee) ─

#[test]
fn heads_equal_the_view_oracle_and_are_sorted_by_hex() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    // A second head off root, so the set is genuinely > 1 and the sort has work to do.
    _ = add_commit_off_root(&fx.path, "9.2: second head");

    let mut repo = Repo::open(&fx.path).unwrap();
    let heads = repo.list_heads().unwrap();

    let got: HashSet<String> = heads.iter().map(|id| id.0.clone()).collect();
    assert_eq!(got, head_hexes(&fx.path), "heads must equal View::heads()");
    assert!(heads.len() >= 2, "the fixture plus the new head give >=2 heads");

    // The expected ORDER comes from the independent oracle, not from the result itself:
    // comparing the result against a sorted copy of ITSELF would still pass whenever the
    // HashSet happened to iterate in order, so dropping the sort would only fail some runs.
    let mut expected: Vec<String> = head_hexes(&fx.path).into_iter().collect();
    expected.sort();
    assert_eq!(
        heads.iter().map(|id| id.0.clone()).collect::<Vec<_>>(),
        expected,
        "heads must be sorted by hex — View::heads() is an unordered HashSet"
    );
}

#[test]
fn heads_on_corrupt_repo_returns_backend_error() {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().unwrap();
    Repo::init(&zanshin_jj::InitOptions {
        path: std::path::PathBuf::from(tmp.path()),
        ..Default::default()
    })
    .result
    .unwrap();
    let mut repo = Repo::open(tmp.path()).unwrap();

    corrupt_op_heads(tmp.path());

    let result = repo.list_heads();
    assert!(
        matches!(result, Err(ViewError::Precondition(zanshin_jj::PreconditionError::Backend(_)))),
        "the pre-verb snapshot fails first (Story 9.26, as the CLI would): corrupt op_heads must yield ViewError::Backend, got: {result:?}"
    );
}

// ── Working copies: one row per workspace, in BTreeMap order ─────────────────

#[test]
fn working_copies_on_a_single_workspace_repo_reports_one_row() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let wcs = repo.list_working_copies().unwrap();

    let oracle = wc_pairs(&fx.path);
    assert_eq!(wcs.len(), 1, "the fixture has one workspace; got {wcs:?}");
    assert_eq!(
        wcs.iter()
            .map(|w| (w.workspace_name.clone(), w.commit_id.0.clone()))
            .collect::<Vec<_>>(),
        oracle,
        "the row must be View::wc_commit_ids()'s single entry"
    );
}

/// The view half of `jj workspace list`: name → commit id for EVERY workspace, in jj-lib's own
/// `BTreeMap` (lexicographic-by-name) order. No workspace *path* is reported — that lives in the
/// `WorkspaceStore` and is Story 9.7's scope.
#[test]
fn working_copies_multi_workspace_are_in_btreemap_order() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    // `_second` keeps the second workspace's directory alive for the duration of the test.
    let (_second, second_wc) = add_workspace(&fx.path, "second");

    let mut repo = Repo::open(&fx.path).unwrap();
    let wcs = repo.list_working_copies().unwrap();

    assert_eq!(wcs.len(), 2, "default + second = two workspaces; got {wcs:?}");
    let names: Vec<&str> = wcs.iter().map(|w| w.workspace_name.as_str()).collect();
    let mut sorted = names.clone();
    sorted.sort_unstable();
    assert_eq!(names, sorted, "rows keep jj-lib's lexicographic BTreeMap order");

    let second_row = wcs
        .iter()
        .find(|w| w.workspace_name == "second")
        .expect("the added workspace must be listed");
    assert_eq!(
        second_row.commit_id.0, second_wc,
        "the second workspace's row must carry ITS working-copy commit id"
    );
    assert_eq!(
        wcs.iter()
            .map(|w| (w.workspace_name.clone(), w.commit_id.0.clone()))
            .collect::<Vec<_>>(),
        wc_pairs(&fx.path),
        "the listing must equal View::wc_commit_ids() entry for entry"
    );
}

#[test]
fn working_copies_on_corrupt_repo_returns_backend_error() {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().unwrap();
    Repo::init(&zanshin_jj::InitOptions {
        path: std::path::PathBuf::from(tmp.path()),
        ..Default::default()
    })
    .result
    .unwrap();
    let mut repo = Repo::open(tmp.path()).unwrap();

    corrupt_op_heads(tmp.path());

    let result = repo.list_working_copies();
    assert!(
        matches!(result, Err(ViewError::Precondition(zanshin_jj::PreconditionError::Backend(_)))),
        "the pre-verb snapshot fails first (Story 9.26, as the CLI would): corrupt op_heads must yield ViewError::Backend, got: {result:?}"
    );
}
