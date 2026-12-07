// SPDX-License-Identifier: MIT

use std::fs;
use std::path::Path;

use jj_lib::default_backend_factories::{default_backend_factories, default_working_copy_factories};
use jj_lib::op_store::{RefTarget, RemoteRef, RemoteRefState};
use jj_lib::ref_name::RemoteRefSymbol;
use jj_lib::repo::Repo as _;
use jj_lib::settings::UserSettings;
use jj_lib::workspace::Workspace;
use tempfile::TempDir;
use test_helpers::{
    add_commit_off_root, add_commit_with_files, describe_commit, extract_fixture, set_local_bookmark,
    set_remote_bookmark, FixtureHandle,
};
use zanshin_jj::{
    convert_colocated, Bookmark, BookmarkError, BookmarkKind, BookmarkListOptions, BookmarkSortKey, RefDistance, Repo,
    WarningKind,
};

/// Open the fixture as a raw jj-lib `Workspace` for oracle reads.
fn oracle_workspace(root: &Path) -> (Workspace, UserSettings) {
    let settings = test_helpers::test_settings();
    let workspace = test_helpers::load_workspace(
        &settings,
        root,
        &default_backend_factories(),
        &default_working_copy_factories(),
    )
    .expect("oracle workspace load");
    (workspace, settings)
}

// ── AC-8 #15: empty on tiny ────────────────────────────────────────────────────

#[test]
fn bookmarks_on_tiny_returns_empty() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let bms = repo.list_bookmarks(&crate::all_remotes()).unwrap();
    assert!(bms.is_empty(), "tiny fixture has no bookmarks; got {bms:?}");
}

// ── AC-3 #8, oracle equality: 29 local bookmarks match jj-lib view ───────────

#[test]
fn bookmarks_on_medium_equals_local_oracle() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("medium-1k-commits").unwrap();
    let mut repo = Repo::open(&fx.path).unwrap();
    let bms = repo.list_bookmarks(&crate::all_remotes()).unwrap();

    // All medium entries are Local (fixture has no remote bookmarks), hence vacuously synced.
    assert!(
        bms.iter()
            .all(|b| b.kind == BookmarkKind::Local && b.synced && !b.conflicted),
        "medium fixture has no remote bookmarks: {bms:?}"
    );

    // Build the oracle: walk view().local_bookmarks(), resolve CommitId → ChangeId.
    let (oracle_ws, _) = oracle_workspace(&fx.path);
    let readonly = pollster::block_on(oracle_ws.load_at_head()).unwrap();
    let view = readonly.view();
    let store = readonly.store();
    let mut oracle: Vec<(String, String)> = view
        .local_bookmarks()
        .filter_map(|(name, target)| {
            let cid = target.present_adds().next()?;
            let commit = store.get_commit(cid).ok()?;
            Some((name.as_str().to_owned(), commit.change_id().reverse_hex()))
        })
        .collect();
    oracle.sort_by(|a, b| a.0.cmp(&b.0));

    let got: Vec<(String, String)> = bms
        .iter()
        .map(|b| (b.name.clone(), b.target.clone().expect("present local target").0))
        .collect();

    assert_eq!(got.len(), 29, "medium fixture has exactly 29 local bookmarks");
    assert_eq!(got, oracle, "bookmarks must equal oracle by (name, change_id)");
}

// ── Shared setup for in-test remote bookmark construction ─────────────────────

/// Extracts the medium fixture, adds in one transaction:
/// - "feature" local bookmark + "feature/origin" tracked-remote (AC-3 #7)
/// - "ghost/origin" absent-tracked ref without a local bookmark (jj-lib never stores it)
/// - "untracked/origin" present-New ref (an untracked remote row, Story 9.29)
///
/// Returns `(FixtureHandle, expected_change_id, commit_hex)` where `expected_change_id` is
/// the reverse-hex change id that both the Local and Remote "feature" entries
/// should target, and `commit_hex` the commit they point at.
fn setup_with_remote_bookmarks() -> (FixtureHandle, String, String) {
    let fx = extract_fixture("medium-1k-commits").unwrap();
    let (oracle_ws, _) = oracle_workspace(&fx.path);
    let base = pollster::block_on(oracle_ws.load_at_head()).unwrap();

    // Grab a real CommitId from the fixture's existing local bookmarks.
    let commit_id = base
        .view()
        .local_bookmarks()
        .find_map(|(_, target)| target.present_adds().next().cloned())
        .expect("medium fixture has at least one local bookmark");

    // Resolve CommitId → ChangeId (reverse-hex) before the transaction.
    let change_id = base.store().get_commit(&commit_id).unwrap().change_id().reverse_hex();

    let mut tx = base.start_transaction();
    let mr = tx.repo_mut();

    // Local + tracked-remote pair (covers AC-3 #7).
    mr.set_local_bookmark_target("feature".as_ref(), RefTarget::normal(commit_id.clone()));
    mr.set_remote_bookmark(
        RemoteRefSymbol {
            name: "feature".as_ref(),
            remote: "origin".as_ref(),
        },
        RemoteRef {
            target: RefTarget::normal(commit_id.clone()),
            state: RemoteRefState::Tracked,
        },
    );

    // Absent-tracked with no local bookmark: `View::set_remote_bookmark` drops it.
    mr.set_remote_bookmark(
        RemoteRefSymbol {
            name: "ghost".as_ref(),
            remote: "origin".as_ref(),
        },
        RemoteRef {
            target: RefTarget::absent(),
            state: RemoteRefState::Tracked,
        },
    );

    // Present-untracked (New state): listed as an untracked remote row (Story 9.29).
    mr.set_remote_bookmark(
        RemoteRefSymbol {
            name: "untracked".as_ref(),
            remote: "origin".as_ref(),
        },
        RemoteRef {
            target: RefTarget::normal(commit_id.clone()),
            state: RemoteRefState::New,
        },
    );

    pollster::block_on(tx.commit("test: add local + remote-tracking bookmarks")).unwrap();

    (fx, change_id, jj_lib::object_id::ObjectId::hex(&commit_id))
}

// ── AC-3 #7: local + tracked-remote pair yields exactly two entries ───────────

#[test]
fn bookmarks_local_and_remote_tracking_yields_two_entries() {
    test_helpers::pin_test_env();
    let (fx, expected_change, _) = setup_with_remote_bookmarks();

    // Re-resolves to head (ADR-0002): the Repo opened after the transaction sees
    // the new operation.
    let mut repo = Repo::open(&fx.path).unwrap();
    let bms = repo.list_bookmarks(&crate::all_remotes()).unwrap();

    let feature_bms: Vec<_> = bms.iter().filter(|b| b.name == "feature").collect();
    assert_eq!(
        feature_bms.len(),
        2,
        "'feature' must have exactly 2 entries (Local + Remote); got {feature_bms:?}"
    );

    let local = feature_bms
        .iter()
        .find(|b| b.kind == BookmarkKind::Local)
        .expect("'feature' must have a Local entry");
    let remote = feature_bms
        .iter()
        .find(|b| matches!(&b.kind, BookmarkKind::Remote { .. }))
        .expect("'feature' must have a Remote entry");

    assert_eq!(
        local.target.as_ref().unwrap().0,
        expected_change,
        "Local target change_id must match"
    );
    assert_eq!(
        remote.target.as_ref().unwrap().0,
        expected_change,
        "Remote target change_id must match"
    );
    assert!(
        matches!(&remote.kind, BookmarkKind::Remote { remote_name, .. } if remote_name == "origin"),
        "remote_name must be 'origin', got {:?}",
        remote.kind
    );
}

// ── Story 9.29: the untracked remote is a row; an unstorable ghost is not ─────

#[test]
fn bookmarks_list_untracked_remotes_and_never_an_unstored_ghost() {
    test_helpers::pin_test_env();
    let (fx, expected_change, commit_hex) = setup_with_remote_bookmarks();

    let mut repo = Repo::open(&fx.path).unwrap();
    let bms = repo.list_bookmarks(&crate::all_remotes()).unwrap();

    assert!(
        !bms.iter().any(|b| b.name == "ghost"),
        "'ghost' (absent-tracked, no local) is never stored by jj-lib; full list: {bms:?}"
    );
    assert_eq!(
        rows(&fx.path, "untracked"),
        vec![Bookmark {
            name: "untracked".to_owned(),
            target: Some(zanshin_jj::ChangeId(expected_change)),
            target_commit_id: Some(zanshin_jj::CommitId(commit_hex)),
            target_prefix_len: 0,
            target_offset: None,
            conflicted: false,
            synced: false,
            kind: remote("origin", false, None, None),
        }],
        "an untracked remote is one Remote row and no Local row"
    );
}

// ── AC-4 / Story 9.19: the CLI's row order ─────────────────────────────────────

/// The CLI's order (`collect_items` + `--all-remotes`, Story 9.19), not 9.29's (name, remote)
/// sort: per name the local row, then its TRACKED remote rows, then the untracked remote rows —
/// so an untracked `foo@aaa` comes after a tracked `foo@origin` although `aaa` sorts first.
#[test]
fn bookmarks_follow_the_clis_row_order() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (p, c) = parent_and_child(&fx.path);
    set_local_bookmark(&fx.path, "foo", &[&p]);
    set_remote_bookmark(&fx.path, "foo", "origin", &c, true);
    set_remote_bookmark(&fx.path, "foo", "aaa", &c, false);
    set_local_bookmark(&fx.path, "bar", &[&p]);
    let mut repo = Repo::open(&fx.path).unwrap();
    assert_eq!(
        labels(&mut repo, &crate::all_remotes()),
        ["bar", "foo", "foo@origin", "foo@aaa"]
    );
}

// ── AC-7 / Backend error on corrupt repo ─────────────────────────────────────

#[test]
fn bookmarks_on_corrupt_repo_returns_backend_error() {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().unwrap();
    Repo::init(&zanshin_jj::InitOptions {
        path: std::path::PathBuf::from(tmp.path()),
        ..Default::default()
    })
    .result
    .unwrap();

    let mut repo = Repo::open(tmp.path()).unwrap();

    // Corrupt AFTER open: list_bookmarks(&crate::all_remotes()) re-resolves to head per call (ADR-0002),
    // so removing op_heads makes load_at_head() fail → BookmarkError::Backend.
    let op_heads = tmp.path().join(".jj").join("repo").join("op_heads");
    fs::remove_dir_all(&op_heads).unwrap();

    let result = repo.list_bookmarks(&crate::all_remotes());
    assert!(
        matches!(result, Err(BookmarkError::Precondition(zanshin_jj::PreconditionError::Backend(_)))),
        "the pre-verb snapshot fails first (Story 9.26, as the CLI would): corrupt repo must yield Backend error, got: {result:?}"
    );
}

// ── AC-5 #11: conflicted/divergent target → first added_ids() change id ───────

#[test]
fn bookmarks_conflicted_target_uses_first_added_change_id() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("medium-1k-commits").unwrap();
    let (oracle_ws, _) = oracle_workspace(&fx.path);
    let base = pollster::block_on(oracle_ws.load_at_head()).unwrap();

    // Collect three distinct commit ids from the fixture's local bookmarks to
    // build a divergent (multi-add) RefTarget. `added_ids()` preserves add order,
    // so the FIRST add must be the change id `list_bookmarks` reports (AC-5 #11).
    let mut commit_ids = Vec::new();
    for (_, target) in base.view().local_bookmarks() {
        if let Some(cid) = target.present_adds().next() {
            if !commit_ids.contains(cid) {
                commit_ids.push(cid.clone());
            }
            if commit_ids.len() >= 3 {
                break;
            }
        }
    }
    assert!(
        commit_ids.len() >= 3,
        "medium fixture must have >=3 distinct bookmark targets; got {}",
        commit_ids.len()
    );
    let first_add = commit_ids[0].clone();
    let second_add = commit_ids[1].clone();
    let removed = commit_ids[2].clone();

    // Expected: the divergent bookmark resolves to the FIRST added id's change id.
    let expected_change = base.store().get_commit(&first_add).unwrap().change_id().reverse_hex();

    let mut tx = base.start_transaction();
    let mr = tx.repo_mut();
    // Divergent local bookmark: two adds + one remove (a merge has adds = removes + 1).
    mr.set_local_bookmark_target(
        "divergent".as_ref(),
        RefTarget::from_legacy_form([removed], [first_add, second_add]),
    );
    pollster::block_on(tx.commit("test: add divergent local bookmark")).unwrap();

    let mut repo = Repo::open(&fx.path).unwrap();
    let bms = repo.list_bookmarks(&crate::all_remotes()).unwrap();

    let divergent: Vec<_> = bms.iter().filter(|b| b.name == "divergent").collect();
    assert_eq!(
        divergent.len(),
        1,
        "a divergent bookmark must yield exactly one entry; got {divergent:?}"
    );
    assert_eq!(divergent[0].kind, BookmarkKind::Local, "divergent entry must be Local");
    assert!(divergent[0].conflicted, "a multi-add target is conflicted");
    assert!(divergent[0].synced, "no tracked remote: vacuously synced");
    assert_eq!(
        divergent[0].target.as_ref().unwrap().0,
        expected_change,
        "divergent bookmark must resolve to the FIRST added_ids() change id"
    );
}

// ── AC-4 #10: non-ASCII name preserved verbatim + codepoint-order sort ─────────

#[test]
fn bookmarks_preserve_non_ascii_name_and_sort_by_codepoint() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("medium-1k-commits").unwrap();
    let (oracle_ws, _) = oracle_workspace(&fx.path);
    let base = pollster::block_on(oracle_ws.load_at_head()).unwrap();
    let commit_id = base
        .view()
        .local_bookmarks()
        .find_map(|(_, target)| target.present_adds().next().cloned())
        .expect("medium fixture has at least one local bookmark");

    let mut tx = base.start_transaction();
    let mr = tx.repo_mut();
    // Shared "zzz-" prefix → both sort after the fixture's lowercase ASCII names
    // and adjacent to each other. At the 5th char 'a' (U+0061) < 'é' (U+00E9), so
    // codepoint order is "zzz-ascii" < "zzz-éclair".
    mr.set_local_bookmark_target("zzz-ascii".as_ref(), RefTarget::normal(commit_id.clone()));
    mr.set_local_bookmark_target("zzz-éclair".as_ref(), RefTarget::normal(commit_id.clone()));
    pollster::block_on(tx.commit("test: non-ASCII bookmark name")).unwrap();

    let mut repo = Repo::open(&fx.path).unwrap();
    let bms = repo.list_bookmarks(&crate::all_remotes()).unwrap();

    // Verbatim UTF-8 preservation of the non-ASCII name.
    assert!(
        bms.iter().any(|b| b.name == "zzz-éclair"),
        "non-ASCII bookmark name must be preserved verbatim"
    );

    // Codepoint-order sort: "zzz-ascii" must precede "zzz-éclair".
    let i_ascii = bms
        .iter()
        .position(|b| b.name == "zzz-ascii")
        .expect("zzz-ascii present");
    let i_nonascii = bms
        .iter()
        .position(|b| b.name == "zzz-éclair")
        .expect("zzz-éclair present");
    assert!(
        i_ascii < i_nonascii,
        "codepoint order: 'zzz-ascii' (#{i_ascii}) must precede 'zzz-éclair' (#{i_nonascii})"
    );
}

// ── Story 9.29: the `--all-remotes` row set and its facts (I/O matrix) ─────────

/// A remote row's kind.
fn remote(remote_name: &str, tracked: bool, ahead: Option<RefDistance>, behind: Option<RefDistance>) -> BookmarkKind {
    BookmarkKind::Remote {
        remote_name: remote_name.to_owned(),
        tracked,
        ahead,
        behind,
    }
}

/// An exact distance of `n` commits.
fn exact(n: u64) -> RefDistance {
    RefDistance {
        lower: n,
        upper: Some(n),
    }
}

/// The reverse-hex change id of the commit `commit_hex`.
fn change_of(root: &Path, commit_hex: &str) -> zanshin_jj::ChangeId {
    let (ws, _) = oracle_workspace(root);
    let repo = pollster::block_on(ws.load_at_head()).unwrap();
    let id = jj_lib::backend::CommitId::try_from_hex(commit_hex).unwrap();
    zanshin_jj::ChangeId(repo.store().get_commit(&id).unwrap().change_id().reverse_hex())
}

/// The listed rows named `name`.
fn rows(root: &Path, name: &str) -> Vec<Bookmark> {
    let mut repo = Repo::open(root).unwrap();
    repo.list_bookmarks(&crate::all_remotes())
        .unwrap()
        .into_iter()
        .filter(|b| b.name == name)
        .map(without_look)
        .collect()
}

/// `row` without its change id's prefix length and offset: which commits a repo holds decides them,
/// not the row rules these tests compare (`change_id_look.rs` pins both).
fn without_look(row: Bookmark) -> Bookmark {
    Bookmark {
        target_prefix_len: 0,
        target_offset: None,
        ..row
    }
}

/// A row's target: the change id and the commit id of one commit.
type Target = Option<(zanshin_jj::ChangeId, zanshin_jj::CommitId)>;

/// The target naming the commit `commit_hex`.
fn target(root: &Path, commit_hex: &str) -> (zanshin_jj::ChangeId, zanshin_jj::CommitId) {
    (change_of(root, commit_hex), zanshin_jj::CommitId(commit_hex.to_owned()))
}

/// A local row.
fn local_row(name: &str, target: impl Into<Target>, synced: bool) -> Bookmark {
    let (target, target_commit_id) = target.into().unzip();
    Bookmark {
        name: name.to_owned(),
        target,
        target_commit_id,
        target_prefix_len: 0,
        target_offset: None,
        conflicted: false,
        synced,
        kind: BookmarkKind::Local,
    }
}

/// A remote row on `origin`.
fn origin_row(
    name: &str,
    target: impl Into<Target>,
    synced: bool,
    ahead: Option<RefDistance>,
    behind: Option<RefDistance>,
) -> Bookmark {
    let (target, target_commit_id) = target.into().unzip();
    Bookmark {
        name: name.to_owned(),
        target,
        target_commit_id,
        target_prefix_len: 0,
        target_offset: None,
        conflicted: false,
        synced,
        kind: remote("origin", true, ahead, behind),
    }
}

/// A parent commit off root and a child of it, as hex ids.
fn parent_and_child(root: &Path) -> (String, String) {
    let parent = add_commit_off_root(root, "parent");
    let child = add_commit_with_files(root, &[&parent], &[("child.txt", "child")], "child");
    (parent, child)
}

#[test]
fn synced_pair_is_synced_on_both_rows_with_zero_distances() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "c");
    set_local_bookmark(&fx.path, "f", &[&commit]);
    set_remote_bookmark(&fx.path, "f", "origin", &commit, true);
    let c = target(&fx.path, &commit);

    assert_eq!(
        rows(&fx.path, "f"),
        vec![
            local_row("f", c.clone(), true),
            origin_row("f", c, true, Some(exact(0)), Some(exact(0))),
        ]
    );
}

#[test]
fn remote_ahead_counts_on_the_remote_rows_ahead() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (parent, child) = parent_and_child(&fx.path);
    set_local_bookmark(&fx.path, "f", &[&parent]);
    set_remote_bookmark(&fx.path, "f", "origin", &child, true);

    assert_eq!(
        rows(&fx.path, "f"),
        vec![
            local_row("f", target(&fx.path, &parent), false),
            origin_row("f", target(&fx.path, &child), false, Some(exact(1)), Some(exact(0))),
        ]
    );
}

#[test]
fn local_ahead_counts_on_the_remote_rows_behind() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (parent, child) = parent_and_child(&fx.path);
    set_local_bookmark(&fx.path, "f", &[&child]);
    set_remote_bookmark(&fx.path, "f", "origin", &parent, true);

    assert_eq!(
        rows(&fx.path, "f"),
        vec![
            local_row("f", target(&fx.path, &child), false),
            origin_row("f", target(&fx.path, &parent), false, Some(exact(0)), Some(exact(1))),
        ]
    );
}

/// The session's case (I1): a local rewrite keeps the change id, so comparing targets says
/// "in sync" while the CLI says ahead by 1, behind by 1.
#[test]
fn a_local_rewrite_is_ahead_one_and_behind_one_under_the_same_change_id() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "before");
    set_local_bookmark(&fx.path, "f", &[&commit]);
    set_remote_bookmark(&fx.path, "f", "origin", &commit, true);
    let rewritten = describe_commit(&fx.path, &commit, "after");

    assert_eq!(
        rows(&fx.path, "f"),
        vec![
            local_row("f", target(&fx.path, &rewritten), false),
            origin_row("f", target(&fx.path, &commit), false, Some(exact(1)), Some(exact(1))),
        ]
    );
}

/// jj-lib's `testing` feature (zanshin-jj's dev build) caps `count_estimate` at 10 and
/// leaves the upper bound open — the CLI's "ahead by at least 10 commits".
#[test]
fn a_count_jj_lib_cannot_bound_carries_no_upper() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let base = add_commit_off_root(&fx.path, "base");
    let mut tip = base.clone();
    for i in 0..12 {
        tip = add_commit_with_files(&fx.path, &[&tip], &[("n.txt", &i.to_string())], "ahead");
    }
    set_local_bookmark(&fx.path, "f", &[&base]);
    set_remote_bookmark(&fx.path, "f", "origin", &tip, true);

    let listed = rows(&fx.path, "f");
    assert_eq!(
        listed[1].kind,
        remote(
            "origin",
            true,
            Some(RefDistance { lower: 10, upper: None }),
            Some(exact(0))
        )
    );
}

#[test]
fn an_untracked_remote_without_a_local_is_one_remote_row_without_distances() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "r");
    set_remote_bookmark(&fx.path, "r", "origin", &commit, false);

    assert_eq!(
        rows(&fx.path, "r"),
        vec![Bookmark {
            name: "r".to_owned(),
            target: Some(change_of(&fx.path, &commit)),
            target_commit_id: Some(zanshin_jj::CommitId(commit.clone())),
            target_prefix_len: 0,
            target_offset: None,
            conflicted: false,
            synced: false,
            kind: remote("origin", false, None, None),
        }]
    );
}

/// An untracked remote next to a present local: the local row is vacuously synced (only
/// TRACKED remotes count), the remote row is not.
#[test]
fn an_untracked_remote_next_to_a_local_leaves_the_local_synced() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (parent, child) = parent_and_child(&fx.path);
    set_local_bookmark(&fx.path, "u", &[&parent]);
    set_remote_bookmark(&fx.path, "u", "origin", &child, false);

    assert_eq!(
        rows(&fx.path, "u"),
        vec![
            local_row("u", target(&fx.path, &parent), true),
            Bookmark {
                name: "u".to_owned(),
                target: Some(change_of(&fx.path, &child)),
                target_commit_id: Some(zanshin_jj::CommitId(child.clone())),
                target_prefix_len: 0,
                target_offset: None,
                conflicted: false,
                synced: false,
                kind: remote("origin", false, None, None),
            },
        ]
    );
}

/// One tracked remote agrees, another does not: the local row is unsynced, each remote row
/// reports its own `synced`.
#[test]
fn a_local_with_one_synced_and_one_unsynced_tracked_remote_is_unsynced() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (parent, child) = parent_and_child(&fx.path);
    set_local_bookmark(&fx.path, "m", &[&parent]);
    set_remote_bookmark(&fx.path, "m", "origin", &parent, true);
    set_remote_bookmark(&fx.path, "m", "upstream", &child, true);
    let p = target(&fx.path, &parent);

    assert_eq!(
        rows(&fx.path, "m"),
        vec![
            local_row("m", p.clone(), false),
            origin_row("m", p, true, Some(exact(0)), Some(exact(0))),
            Bookmark {
                name: "m".to_owned(),
                target: Some(change_of(&fx.path, &child)),
                target_commit_id: Some(zanshin_jj::CommitId(child.clone())),
                target_prefix_len: 0,
                target_offset: None,
                conflicted: false,
                synced: false,
                kind: remote("upstream", true, Some(exact(1)), Some(exact(0))),
            },
        ]
    );
}

#[test]
fn a_deleted_local_with_a_tracked_remote_is_the_cli_deleted_row() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "d");
    set_local_bookmark(&fx.path, "d", &[&commit]);
    set_remote_bookmark(&fx.path, "d", "origin", &commit, true);
    set_local_bookmark(&fx.path, "d", &[]);

    assert_eq!(
        rows(&fx.path, "d"),
        vec![
            local_row("d", None, false),
            origin_row("d", target(&fx.path, &commit), false, None, None),
        ]
    );
}

/// A tracked remote ref with an ABSENT target, kept by jj-lib only while the local exists —
/// the CLI's `@origin (not created yet)`. Built in a raw transaction: `set_remote_bookmark`
/// always writes a present target.
#[test]
fn a_tracked_remote_not_created_yet_has_no_target_and_no_distances() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let commit = add_commit_off_root(&fx.path, "n");
    set_local_bookmark(&fx.path, "n", &[&commit]);
    let (ws, _) = oracle_workspace(&fx.path);
    let base = pollster::block_on(ws.load_at_head()).unwrap();
    let mut tx = base.start_transaction();
    tx.repo_mut().set_remote_bookmark(
        RemoteRefSymbol {
            name: "n".as_ref(),
            remote: "origin".as_ref(),
        },
        RemoteRef {
            target: RefTarget::absent(),
            state: RemoteRefState::Tracked,
        },
    );
    pollster::block_on(tx.commit("test: tracked remote not created yet")).unwrap();

    assert_eq!(
        rows(&fx.path, "n"),
        vec![
            local_row("n", target(&fx.path, &commit), false),
            origin_row("n", None, false, None, None),
        ]
    );
}

#[test]
fn a_conflicted_local_reports_its_first_add_and_conflicted() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let a = add_commit_off_root(&fx.path, "a");
    let b = add_commit_off_root(&fx.path, "b");
    set_local_bookmark(&fx.path, "c", &[&a, &b]);

    assert_eq!(
        rows(&fx.path, "c"),
        vec![Bookmark {
            name: "c".to_owned(),
            target: Some(change_of(&fx.path, &a)),
            target_commit_id: Some(zanshin_jj::CommitId(a.clone())),
            target_prefix_len: 0,
            target_offset: None,
            conflicted: true,
            synced: true,
            kind: BookmarkKind::Local,
        }]
    );
}

/// A conflicted remote target diverges from a present local: distances over the present adds.
#[test]
fn a_conflicted_tracked_remote_is_conflicted_and_unsynced() {
    test_helpers::pin_test_env();
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (parent, child) = parent_and_child(&fx.path);
    let other = add_commit_off_root(&fx.path, "other");
    set_local_bookmark(&fx.path, "x", &[&parent]);
    set_remote_bookmark(&fx.path, "x", "origin", &child, true);
    // Turn the remote target into a conflict [child, other].
    let (ws, _) = oracle_workspace(&fx.path);
    let base = pollster::block_on(ws.load_at_head()).unwrap();
    let ids = [&child, &other].map(|hex| jj_lib::backend::CommitId::try_from_hex(hex).unwrap());
    let mut tx = base.start_transaction();
    tx.repo_mut().set_remote_bookmark(
        RemoteRefSymbol {
            name: "x".as_ref(),
            remote: "origin".as_ref(),
        },
        RemoteRef {
            target: RefTarget::from_legacy_form([jj_lib::backend::CommitId::try_from_hex(&parent).unwrap()], ids),
            state: RemoteRefState::Tracked,
        },
    );
    pollster::block_on(tx.commit("test: conflicted remote")).unwrap();

    let listed = rows(&fx.path, "x");
    assert!(!listed[0].synced && !listed[0].conflicted, "{listed:?}");
    assert_eq!(listed[1].target, Some(change_of(&fx.path, &child)));
    assert_eq!(listed[1].target_commit_id, Some(zanshin_jj::CommitId(child.clone())));
    assert!(listed[1].conflicted && !listed[1].synced, "{listed:?}");
    assert_eq!(listed[1].kind, remote("origin", true, Some(exact(2)), Some(exact(0))));
}

/// In a colocated repo `@git` is a remote like any other: tracked, synced, zero distances.
#[test]
fn a_colocated_bookmark_has_a_synced_git_row() {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().unwrap();
    git(&["init", "--initial-branch=main"], tmp.path());
    git(&["config", "user.email", "test@zanshin.test"], tmp.path());
    git(&["config", "user.name", "Fixture"], tmp.path());
    fs::write(tmp.path().join("README.md"), "hello").unwrap();
    git(&["add", "."], tmp.path());
    git(&["commit", "-m", "initial"], tmp.path());
    let mut repo = convert_colocated(tmp.path()).result.expect("convert");
    repo.bookmark_create(&["feature".to_owned()], None).unwrap();

    let listed: Vec<Bookmark> = repo
        .list_bookmarks(&crate::all_remotes())
        .unwrap()
        .into_iter()
        .filter(|b| b.name == "feature")
        .map(without_look)
        .collect();
    let target = listed[0].target.clone().zip(listed[0].target_commit_id.clone());
    assert!(target.is_some(), "{listed:?}");
    let (change, commit) = target.clone().unzip();
    assert_eq!(
        listed,
        vec![
            local_row("feature", target, true),
            Bookmark {
                name: "feature".to_owned(),
                target: change,
                target_commit_id: commit,
                target_prefix_len: 0,
                target_offset: None,
                conflicted: false,
                synced: true,
                kind: remote("git", true, Some(exact(0)), Some(exact(0))),
            },
        ]
    );
}

/// Runs `git` in `dir`, panicking on failure.
fn git(args: &[&str], dir: &Path) {
    let out = std::process::Command::new("git")
        .args(args)
        .current_dir(dir)
        .output()
        .expect("git spawns");
    assert!(
        out.status.success(),
        "git {args:?} failed: {}",
        String::from_utf8_lossy(&out.stderr)
    );
}

// ── Story 9.19: the CLI's list arguments and row order ─────────────────────────

/// A row as the CLI names it: `name` or `name@remote`.
fn label(bookmark: &Bookmark) -> String {
    match &bookmark.kind {
        BookmarkKind::Local => bookmark.name.clone(),
        BookmarkKind::Remote { remote_name, .. } => format!("{}@{remote_name}", bookmark.name),
    }
}

/// The labels `options` lists, in order.
fn labels(repo: &mut Repo, options: &BookmarkListOptions) -> Vec<String> {
    repo.list_bookmarks(options)
        .expect("list bookmarks")
        .iter()
        .map(label)
        .collect()
}

/// The filter fixture on `tiny-3-commits`: parent `P`, its child `C`, and
/// - `conf` conflicted (`P`, `C`);
/// - `feat` at `P`, tracked and synced on `origin` and `git`, untracked on `upstream` (at `C`);
/// - `fix` at `C`, tracked on `origin` at `P` (unsynced);
/// - `gone` deleted locally, still tracked on `origin` (at `P`);
/// - `only-remote@origin` untracked at `C`, no local.
///
/// Returns the fixture and `(P, C)` as hex.
fn filter_fixture() -> (FixtureHandle, String, String) {
    let fx = extract_fixture("tiny-3-commits").unwrap();
    let (p, c) = parent_and_child(&fx.path);
    set_local_bookmark(&fx.path, "conf", &[&p, &c]);
    set_local_bookmark(&fx.path, "feat", &[&p]);
    set_remote_bookmark(&fx.path, "feat", "origin", &p, true);
    set_remote_bookmark(&fx.path, "feat", "git", &p, true);
    set_remote_bookmark(&fx.path, "feat", "upstream", &c, false);
    set_local_bookmark(&fx.path, "fix", &[&c]);
    set_remote_bookmark(&fx.path, "fix", "origin", &p, true);
    set_local_bookmark(&fx.path, "gone", &[&p]);
    set_remote_bookmark(&fx.path, "gone", "origin", &p, true);
    set_local_bookmark(&fx.path, "gone", &[]);
    set_remote_bookmark(&fx.path, "only-remote", "origin", &c, false);
    (fx, p, c)
}

fn strings(list: &[&str]) -> Vec<String> {
    list.iter().map(|s| (*s).to_owned()).collect()
}

/// The CLI's default and `--all-remotes` row sets, in its order: each local row, its tracked
/// remote rows, then the name's untracked remote rows — `feat@upstream` after `feat@origin`.
#[test]
fn list_default_and_all_remotes_follow_the_clis_rows_and_order() {
    test_helpers::pin_test_env();
    let (fx, _, _) = filter_fixture();
    let mut repo = Repo::open(&fx.path).unwrap();
    assert_eq!(
        labels(&mut repo, &BookmarkListOptions::default()),
        ["conf", "feat", "fix", "fix@origin", "gone", "gone@origin"]
    );
    assert_eq!(
        labels(&mut repo, &crate::all_remotes()),
        [
            "conf",
            "feat",
            "feat@git",
            "feat@origin",
            "feat@upstream",
            "fix",
            "fix@origin",
            "gone",
            "gone@origin",
            "only-remote@origin"
        ]
    );
}

/// `--tracked` (without `--remote` the `git` remote is left out on a Git-backed repo),
/// `--conflicted`, `--remote`, name patterns, revisions and both OR-ed.
#[test]
fn list_filters_match_the_clis_predicates() {
    test_helpers::pin_test_env();
    let (fx, _, c) = filter_fixture();
    let mut repo = Repo::open(&fx.path).unwrap();
    let with = |f: fn(&mut BookmarkListOptions)| {
        let mut options = BookmarkListOptions::default();
        f(&mut options);
        options
    };
    assert_eq!(
        labels(&mut repo, &with(|o| o.tracked = true)),
        ["feat", "feat@origin", "fix", "fix@origin", "gone", "gone@origin"]
    );
    assert_eq!(labels(&mut repo, &with(|o| o.conflicted = true)), ["conf"]);
    assert_eq!(
        labels(&mut repo, &with(|o| o.remotes = vec!["upstream".to_owned()])),
        ["feat@upstream"]
    );
    assert_eq!(
        labels(
            &mut repo,
            &BookmarkListOptions {
                remotes: strings(&["git"]),
                tracked: true,
                ..Default::default()
            }
        ),
        ["feat", "feat@git"],
        "an explicit --remote git lists it"
    );
    assert_eq!(
        labels(&mut repo, &with(|o| o.names = vec!["glob:f*".to_owned()])),
        ["feat", "fix", "fix@origin"]
    );
    let by_revision = BookmarkListOptions {
        revisions: vec![c.clone()],
        ..Default::default()
    };
    assert_eq!(labels(&mut repo, &by_revision), ["conf", "fix", "fix@origin"]);
    let either = BookmarkListOptions {
        names: strings(&["exact:feat"]),
        ..by_revision
    };
    assert_eq!(labels(&mut repo, &either), ["conf", "feat", "fix", "fix@origin"]);
    assert!(repo.take_warnings().is_empty());
}

/// An exact name with neither a local nor a remote bookmark warns; one that exists only on a
/// remote does not.
#[test]
fn list_warns_exact_names_that_match_nothing() {
    test_helpers::pin_test_env();
    let (fx, _, _) = filter_fixture();
    let mut repo = Repo::open(&fx.path).unwrap();
    let options = BookmarkListOptions {
        names: strings(&["nope", "only-remote", "feat"]),
        ..Default::default()
    };
    assert_eq!(labels(&mut repo, &options), ["feat"]);
    let warnings: Vec<(WarningKind, String)> = repo.take_warnings().into_iter().map(|w| (w.kind, w.message)).collect();
    assert_eq!(
        warnings,
        [(
            WarningKind::BookmarkNamesUnmatched,
            "No matching bookmarks for names: nope".to_owned()
        )]
    );
}

/// `--sort` from the argument, else from `ui.bookmark-list-sort-keys`; it sorts ITEMS, so a
/// tracked remote row stays under its local row.
#[test]
fn list_sorts_by_the_argument_or_the_config() {
    test_helpers::pin_test_env();
    let (fx, _, _) = filter_fixture();
    let mut repo = Repo::open(&fx.path).unwrap();
    let reversed = ["gone", "gone@origin", "fix", "fix@origin", "feat", "conf"];
    let by_argument = BookmarkListOptions {
        sort: vec![BookmarkSortKey::NameDesc],
        ..Default::default()
    };
    assert_eq!(labels(&mut repo, &by_argument), reversed);

    zanshin_jj::config_set(
        Some(&fx.path),
        &zanshin_jj::ConfigTarget::Scope(zanshin_jj::ConfigScope::Repo),
        "ui.bookmark-list-sort-keys",
        "[\"name-\"]",
    )
    .result
    .expect("config set");
    assert_eq!(labels(&mut repo, &BookmarkListOptions::default()), reversed);
    // The argument wins over the config.
    let by_name = BookmarkListOptions {
        sort: vec![BookmarkSortKey::Name],
        ..Default::default()
    };
    assert_eq!(
        labels(&mut repo, &by_name),
        ["conf", "feat", "fix", "fix@origin", "gone", "gone@origin"]
    );

    zanshin_jj::config_set(
        Some(&fx.path),
        &zanshin_jj::ConfigTarget::Scope(zanshin_jj::ConfigScope::Repo),
        "ui.bookmark-list-sort-keys",
        "\"name\"",
    )
    .result
    .expect("config set");
    let err = repo
        .list_bookmarks(&BookmarkListOptions::default())
        .expect_err("not an array");
    assert!(
        matches!(&err, BookmarkError::Config(zanshin_jj::ConfigError::Load { reason, .. })
            if reason.contains("Expected an array of sort keys as strings")),
        "{err:?}"
    );
}

/// A commit-dependent key reads each item's target commit: `author-date-` orders by the target's
/// author timestamp, newest first, keeping name order among equal ones (a stable sort).
#[test]
fn list_sorts_by_a_commit_dependent_key() {
    test_helpers::pin_test_env();
    let (fx, p, c) = filter_fixture();
    let mut repo = Repo::open(&fx.path).unwrap();
    let (ws, _) = oracle_workspace(&fx.path);
    let head = pollster::block_on(ws.load_at_head()).unwrap();
    let author_ms = |hex: &str| {
        let id = jj_lib::backend::CommitId::try_from_hex(hex).unwrap();
        head.store().get_commit(&id).unwrap().author().timestamp.timestamp.0
    };
    // Items in name order with their primary target: conf (P, first add), feat (P), fix (C), gone (absent).
    let mut items: Vec<(Vec<&str>, Option<i64>)> = vec![
        (vec!["conf"], Some(author_ms(&p))),
        (vec!["feat"], Some(author_ms(&p))),
        (vec!["fix", "fix@origin"], Some(author_ms(&c))),
        (vec!["gone", "gone@origin"], None),
    ];
    items.sort_by_key(|(_, ms)| std::cmp::Reverse(*ms));
    let expected: Vec<&str> = items.into_iter().flat_map(|(rows, _)| rows).collect();
    let options = BookmarkListOptions {
        sort: vec![BookmarkSortKey::AuthorDateDesc],
        ..Default::default()
    };
    assert_eq!(labels(&mut repo, &options), expected);
}

/// The refusals: clap's `--all-remotes` conflict BEFORE the snapshot (no operation, even with a
/// dirty working copy), a bad pattern, and the revset taxonomy for `revisions`.
#[test]
fn list_refusals() {
    test_helpers::pin_test_env();
    let (fx, _, _) = filter_fixture();
    let mut repo = Repo::open(&fx.path).unwrap();
    // A successful call first leaves a precondition report pending, so the refusal's
    // "no precondition ran" below observes the pre-snapshot reset, not a fresh handle.
    repo.list_bookmarks(&BookmarkListOptions::default())
        .expect("default list");
    assert!(
        repo.take_precondition().is_some(),
        "the default list ran a precondition"
    );
    repo.list_bookmarks(&BookmarkListOptions::default())
        .expect("default list");
    fs::write(fx.path.join("dirty.txt"), "dirty").unwrap();
    let head = |root: &Path| {
        let (ws, _) = oracle_workspace(root);
        pollster::block_on(ws.load_at_head()).unwrap().op_id().clone()
    };
    let before = head(&fx.path);
    let conflict = BookmarkListOptions {
        all_remotes: true,
        tracked: true,
        ..Default::default()
    };
    let err = repo.list_bookmarks(&conflict).expect_err("clap conflict");
    assert!(
        matches!(&err, BookmarkError::InvalidInput { reason, hints }
            if reason == "the argument '--all-remotes' cannot be used with '--tracked'" && hints.is_empty()),
        "{err:?}"
    );
    assert_eq!(head(&fx.path), before, "refused before the snapshot");
    assert!(repo.take_precondition().is_none(), "no precondition ran");

    let bad_pattern = BookmarkListOptions {
        names: strings(&["bogus:x"]),
        ..Default::default()
    };
    let err = repo.list_bookmarks(&bad_pattern).expect_err("pattern");
    // The CLI's `jj bookmark list bogus:x` @ v0.47.0: its error text and its hint, verbatim.
    assert!(
        matches!(&err, BookmarkError::InvalidInput { reason, hints }
            if reason == "Failed to parse name pattern: Invalid string pattern\nCaused by:\n1:  --> 1:1\n  |\n1 | \
                          bogus:x\n  | ^-----^\n  |\n  = Invalid string pattern\n2: Invalid string pattern kind \
                          `bogus:`"
                && hints.len() == 1
                && hints[0].starts_with("Try prefixing with one of `exact:`")),
        "{err:?}"
    );
    let bad_remote = BookmarkListOptions {
        remotes: strings(&["glob:\"[\""]),
        ..Default::default()
    };
    let err = repo.list_bookmarks(&bad_remote).expect_err("remote pattern");
    assert!(
        matches!(&err, BookmarkError::InvalidInput { reason, hints }
            if reason.starts_with("Failed to parse name pattern: Invalid string pattern\n") && hints.is_empty()),
        "{err:?}"
    );
    let parse = BookmarkListOptions {
        revisions: strings(&["("]),
        ..Default::default()
    };
    let err = repo.list_bookmarks(&parse).expect_err("parse");
    assert!(matches!(&err, BookmarkError::RevsetParseError { .. }), "{err:?}");
    // The CLI's revset hints ride along (Story 9.25 closing run).
    let hinted = BookmarkListOptions {
        revisions: strings(&["descripton(x)"]),
        ..Default::default()
    };
    let err = repo.list_bookmarks(&hinted).expect_err("an unknown function");
    assert!(
        matches!(&err, BookmarkError::RevsetParseError { hints, .. }
            if hints.iter().any(|h| h.starts_with("Did you mean") && h.contains("description"))),
        "{err:?}"
    );
    let resolve = BookmarkListOptions {
        revisions: strings(&["no-such-bookmark"]),
        ..Default::default()
    };
    let err = repo.list_bookmarks(&resolve).expect_err("resolve");
    assert!(matches!(&err, BookmarkError::RevsetResolutionError { .. }), "{err:?}");
}
