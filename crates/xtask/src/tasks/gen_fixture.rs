// SPDX-License-Identifier: MIT

use std::path::{Path, PathBuf};
use std::sync::Arc;

use clap::{ArgGroup, Args};
use jj_lib::backend::{CommitId, CopyId, MillisSinceEpoch, Signature, Timestamp, TreeValue};
use jj_lib::commit::Commit;
use jj_lib::config::{ConfigLayer, ConfigSource, StackedConfig};
use jj_lib::merged_tree::MergedTree;
use jj_lib::merged_tree_builder::MergedTreeBuilder;
use jj_lib::op_store::{RefTarget, RemoteRef, RemoteRefState};
use jj_lib::ref_name::{RefNameBuf, RemoteNameBuf, RemoteRefSymbol};
use jj_lib::repo::{ReadonlyRepo, Repo as _};
use jj_lib::repo_path::RepoPathBuf;
use jj_lib::rewrite::merge_commit_trees;
use jj_lib::settings::UserSettings;
use jj_lib::store::Store;
use jj_lib::transaction::Transaction;
use jj_lib::workspace::Workspace;
use tempfile::TempDir;

type BoxError = Box<dyn std::error::Error + Send + Sync + 'static>;

const AUTHOR_NAME: &str = "Fixture";
const AUTHOR_EMAIL: &str = "fixture@zanshin.test";
// Fixed base timestamp: ~2001-09-09 01:46:40 UTC (Unix epoch + 1e12 ms)
const BASE_MILLIS: i64 = 1_000_000_000_000;
/// `BASE_MILLIS` plus one hour, for jj's `debug.*-timestamp` settings, which pin the operations'
/// and the rewritten commits' times so a rebuild gives the same ids. After every `sig(n)` the
/// real-shapes fixture uses, so none of its rewritten commits is older than its parent or its
/// predecessor. The larger fixtures date commits past it; their committed archives predate it.
const PINNED_TIME: &str = "2001-09-09T02:46:40Z";

/// Arguments for the `gen-fixture` subcommand.
#[derive(Args, Clone, Copy)]
#[command(group(ArgGroup::new("mode").required(true)))]
pub struct GenFixtureArgs {
    /// Size of fixture to generate
    #[arg(long, value_enum, group = "mode")]
    size: Option<FixtureSize>,
    /// Generate the default fixture set (tiny + medium). `large` is opt-in via `--size large`
    /// (heavy, regenerated deliberately for perf work — see test-fixtures/repos/README.md).
    #[arg(long, group = "mode")]
    all: bool,
}

#[derive(clap::ValueEnum, Clone, Copy)]
enum FixtureSize {
    Tiny,
    Medium,
    Large,
    /// A small repository with the shapes real ones have: divergence, hidden commits,
    /// conflicts, merges, immutable commits and a remote.
    RealShapes,
}

pub fn run(args: GenFixtureArgs) -> Result<(), BoxError> {
    let out_dir = output_dir();
    if args.all {
        generate(FixtureSize::Tiny, &out_dir)?;
        generate(FixtureSize::Medium, &out_dir)?;
        generate(FixtureSize::RealShapes, &out_dir)?;
    } else if let Some(size) = args.size {
        generate(size, &out_dir)?;
    } else {
        // The clap ArgGroup already guarantees exactly one of --size/--all is set; this arm
        // keeps that invariant local and fail-loud should the attribute ever be weakened.
        return Err("exactly one of --size or --all must be provided".into());
    }
    Ok(())
}

fn fixture_name(size: FixtureSize) -> &'static str {
    match size {
        FixtureSize::Tiny => "tiny-3-commits",
        FixtureSize::Medium => "medium-1k-commits",
        FixtureSize::Large => "large-10k-commits",
        FixtureSize::RealShapes => "real-shapes",
    }
}

fn generate(size: FixtureSize, out_dir: &Path) -> Result<PathBuf, BoxError> {
    let name = fixture_name(size);
    println!("Generating {name}...");

    let temp = TempDir::new()?;
    let workspace_root = temp.path().to_path_buf();

    let settings = make_settings()?;
    // WHY: `gix::hash::Kind::Sha1` mirrors jj's own `git.object-hash` default, so regenerated
    // fixtures keep the same object hashes as the committed ones.
    let (mut workspace, repo) = pollster::block_on(Workspace::init_internal_git(
        &settings,
        &workspace_root,
        jj_lib::ref_name::WorkspaceName::DEFAULT,
        gix::hash::Kind::Sha1,
    ))?;

    match size {
        FixtureSize::Tiny => build_tiny(&repo)?,
        FixtureSize::Medium => build_medium(&repo)?,
        FixtureSize::Large => build_large(&repo)?,
        FixtureSize::RealShapes => build_real_shapes(&mut workspace, &repo)?,
    }

    std::fs::create_dir_all(out_dir)?;
    let archive_path = if matches!(size, FixtureSize::RealShapes) {
        // Plain tar: the system `tar` reads it without an external `zstd`.
        let archive_path = out_dir.join(format!("{name}.tar"));
        archive_workspace_pinned(&workspace_root, &archive_path)?;
        archive_path
    } else {
        let archive_path = out_dir.join(format!("{name}.tar.zst"));
        archive_workspace(&workspace_root, &archive_path)?;
        archive_path
    };

    let size_bytes = std::fs::metadata(&archive_path)?.len();
    println!("  → {} ({size_bytes} bytes)", archive_path.display());
    Ok(archive_path)
}

// CARGO_MANIFEST_DIR is crates/xtask/; two parents up is the workspace root.
fn output_dir() -> PathBuf {
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    manifest
        .parent()
        .expect("crates/xtask has a parent")
        .parent()
        .expect("crates has a parent (workspace root)")
        .join("test-fixtures")
        .join("repos")
}

fn make_settings() -> Result<UserSettings, BoxError> {
    let config_text = format!(
        r#"
        [user]
        name = "{AUTHOR_NAME}"
        email = "{AUTHOR_EMAIL}"
        [operation]
        username = "fixture"
        hostname = "zanshin.test"
        [debug]
        randomness-seed = 42
        commit-timestamp = "{PINNED_TIME}"
        operation-timestamp = "{PINNED_TIME}"
        "#
    );
    let mut config = StackedConfig::with_defaults();
    config.add_layer(ConfigLayer::parse(ConfigSource::User, &config_text)?);
    Ok(UserSettings::from_config_and_home_dir(config, None)?)
}

fn sig(commit_index: u32) -> Signature {
    Signature {
        name: AUTHOR_NAME.to_owned(),
        email: AUTHOR_EMAIL.to_owned(),
        timestamp: Timestamp {
            timestamp: MillisSinceEpoch(BASE_MILLIS + i64::from(commit_index) * 60_000),
            tz_offset: 0,
        },
    }
}

fn make_tree(store: &Arc<Store>, commit_index: u32) -> Result<MergedTree, BoxError> {
    let mut builder = MergedTreeBuilder::new(store.empty_merged_tree());
    let path = RepoPathBuf::from_internal_string(format!("commit-{commit_index}.txt"))?;
    let content = format!("commit {commit_index}\n");
    // WHY: &[u8] implements futures AsyncRead, which jj-lib 0.42's Store::write_file wants;
    // no Cursor / tokio wrapper needed (the tokio io-util dep was dropped with this change).
    let mut reader = content.as_bytes();
    let file_id = pollster::block_on(store.write_file(&path, &mut reader))?;
    builder.set_or_remove(
        path,
        Some(TreeValue::File {
            id: file_id,
            executable: false,
            copy_id: CopyId::placeholder(),
        }),
    );
    Ok(pollster::block_on(builder.write_tree())?)
}

fn write_commit(
    store: &Arc<Store>,
    tx: &mut Transaction,
    parents: Vec<CommitId>,
    commit_index: u32,
    description: impl Into<String>,
) -> Result<CommitId, BoxError> {
    let tree = make_tree(store, commit_index)?;
    let s = sig(commit_index);
    let commit = pollster::block_on(
        tx.repo_mut()
            .new_commit(parents, tree)
            .set_author(s.clone())
            .set_committer(s)
            .set_description(description)
            .write(),
    )?;
    Ok(commit.id().clone())
}

fn build_tiny(repo: &Arc<ReadonlyRepo>) -> Result<(), BoxError> {
    let store = repo.store().clone();
    let root_id = store.root_commit_id().clone();
    let mut tx = repo.start_transaction();
    let mut parent = root_id;

    for i in 0u32..3 {
        parent = write_commit(&store, &mut tx, vec![parent], i + 1, format!("Commit {}", i + 1))?;
    }

    pollster::block_on(tx.commit("gen-fixture: tiny-3-commits"))?;
    Ok(())
}

fn build_medium(repo: &Arc<ReadonlyRepo>) -> Result<(), BoxError> {
    let store = repo.store().clone();
    let root_id = store.root_commit_id().clone();
    let mut tx = repo.start_transaction();
    let mut idx: u32 = 0; // global commit counter (for tree file names + timestamps)
    let mut bookmarks: Vec<(String, CommitId)> = Vec::new();

    // ── Phase 1: 200 linear commits ──────────────────────────────────────────
    let mut head = root_id;
    for i in 0u32..200 {
        idx += 1;
        head = write_commit(&store, &mut tx, vec![head], idx, format!("Linear-{idx}"))?;
        if (i + 1) % 33 == 0 {
            bookmarks.push((format!("bookmark-{}", bookmarks.len() + 1), head.clone()));
        }
    }
    let branch_base = head.clone();

    // ── Branch A: 66 commits (parent = branch_base) ──────────────────────────
    let mut a = branch_base.clone();
    for i in 0u32..66 {
        idx += 1;
        a = write_commit(&store, &mut tx, vec![a], idx, format!("BranchA-{i}"))?;
    }
    let tip_a = a;
    bookmarks.push(("branch-a".to_owned(), tip_a.clone()));

    // ── Branch B: 66 commits ─────────────────────────────────────────────────
    let mut b = branch_base.clone();
    for i in 0u32..66 {
        idx += 1;
        b = write_commit(&store, &mut tx, vec![b], idx, format!("BranchB-{i}"))?;
    }
    let tip_b = b;
    bookmarks.push(("branch-b".to_owned(), tip_b.clone()));

    // ── Branch C: 66 commits ─────────────────────────────────────────────────
    let mut c = branch_base.clone();
    for i in 0u32..66 {
        idx += 1;
        c = write_commit(&store, &mut tx, vec![c], idx, format!("BranchC-{i}"))?;
    }
    let tip_c = c;
    bookmarks.push(("branch-c".to_owned(), tip_c.clone()));

    // ── Merge commit (parents: A, B, C) ──────────────────────────────────────
    idx += 1;
    head = write_commit(
        &store,
        &mut tx,
        vec![tip_a, tip_b, tip_c],
        idx,
        "Merge branches A, B, and C",
    )?;
    bookmarks.push(("merge".to_owned(), head.clone()));

    // ── Phase 2: 601 linear commits ──────────────────────────────────────────
    for _ in 0u32..601 {
        idx += 1;
        head = write_commit(&store, &mut tx, vec![head], idx, format!("Linear-{idx}"))?;
        if idx.is_multiple_of(33) {
            bookmarks.push((format!("bookmark-{}", bookmarks.len() + 1), head.clone()));
        }
    }
    bookmarks.push(("tip".to_owned(), head.clone()));

    // ── Apply bookmarks ───────────────────────────────────────────────────────
    {
        let mut_repo = tx.repo_mut();
        for (name, commit_id) in bookmarks {
            let ref_name: RefNameBuf = name.into();
            mut_repo.set_local_bookmark_target(&ref_name, RefTarget::normal(commit_id));
        }
    }

    pollster::block_on(tx.commit("gen-fixture: medium-1k-commits"))?;
    Ok(())
}

// Same shape as `build_medium`, scaled 10×: 2000 linear → 3×660 branches → merge → 6019
// linear = 10 000 commits. Bookmarks every 200 commits plus the named branch/merge/tip refs.
fn build_large(repo: &Arc<ReadonlyRepo>) -> Result<(), BoxError> {
    let store = repo.store().clone();
    let root_id = store.root_commit_id().clone();
    let mut tx = repo.start_transaction();
    let mut idx: u32 = 0; // global commit counter (for tree file names + timestamps)
    let mut bookmarks: Vec<(String, CommitId)> = Vec::new();

    // ── Phase 1: 2000 linear commits ─────────────────────────────────────────
    let mut head = root_id;
    for _ in 0u32..2000 {
        idx += 1;
        head = write_commit(&store, &mut tx, vec![head], idx, format!("Linear-{idx}"))?;
        if idx.is_multiple_of(200) {
            bookmarks.push((format!("bookmark-{}", bookmarks.len() + 1), head.clone()));
        }
    }
    let branch_base = head.clone();

    // ── Branches A / B / C: 660 commits each (parent = branch_base) ───────────
    let mut tips: Vec<CommitId> = Vec::with_capacity(3);
    for (label, name) in [
        ("BranchA", "branch-a"),
        ("BranchB", "branch-b"),
        ("BranchC", "branch-c"),
    ] {
        let mut h = branch_base.clone();
        for i in 0u32..660 {
            idx += 1;
            h = write_commit(&store, &mut tx, vec![h], idx, format!("{label}-{i}"))?;
        }
        bookmarks.push((name.to_owned(), h.clone()));
        tips.push(h);
    }

    // ── Merge commit (parents: A, B, C) ──────────────────────────────────────
    idx += 1;
    head = write_commit(&store, &mut tx, tips, idx, "Merge branches A, B, and C")?;
    bookmarks.push(("merge".to_owned(), head.clone()));

    // ── Phase 2: 6019 linear commits ─────────────────────────────────────────
    for _ in 0u32..6019 {
        idx += 1;
        head = write_commit(&store, &mut tx, vec![head], idx, format!("Linear-{idx}"))?;
        if idx.is_multiple_of(200) {
            bookmarks.push((format!("bookmark-{}", bookmarks.len() + 1), head.clone()));
        }
    }
    bookmarks.push(("tip".to_owned(), head.clone()));

    // ── Apply bookmarks ───────────────────────────────────────────────────────
    {
        let mut_repo = tx.repo_mut();
        for (name, commit_id) in bookmarks {
            let ref_name: RefNameBuf = name.into();
            mut_repo.set_local_bookmark_target(&ref_name, RefTarget::normal(commit_id));
        }
    }

    pollster::block_on(tx.commit("gen-fixture: large-10k-commits"))?;
    Ok(())
}

/// Writes a tree holding exactly `files` (repo-relative path, content), from an empty base.
fn file_tree(store: &Arc<Store>, files: &[(&str, &str)]) -> Result<MergedTree, BoxError> {
    let mut builder = MergedTreeBuilder::new(store.empty_merged_tree());
    for (path, content) in files {
        let path = RepoPathBuf::from_internal_string(*path)?;
        let mut reader = content.as_bytes();
        let id = pollster::block_on(store.write_file(&path, &mut reader))?;
        builder.set_or_remove(
            path,
            Some(TreeValue::File {
                id,
                executable: false,
                copy_id: CopyId::placeholder(),
            }),
        );
    }
    Ok(pollster::block_on(builder.write_tree())?)
}

fn commit_with_tree(
    tx: &mut Transaction,
    parents: Vec<CommitId>,
    tree: MergedTree,
    commit_index: u32,
    description: &str,
) -> Result<Commit, BoxError> {
    let s = sig(commit_index);
    Ok(pollster::block_on(
        tx.repo_mut()
            .new_commit(parents, tree)
            .set_author(s.clone())
            .set_committer(s)
            .set_description(description)
            .write(),
    )?)
}

fn commit_with_files(
    tx: &mut Transaction,
    parents: &[&Commit],
    files: &[(&str, &str)],
    commit_index: u32,
    description: &str,
) -> Result<Commit, BoxError> {
    let tree = file_tree(tx.repo().store(), files)?;
    let parents = parents.iter().map(|c| c.id().clone()).collect();
    commit_with_tree(tx, parents, tree, commit_index, description)
}

const README: (&str, &str) = ("README.md", "# Real shapes\n");
const PARSER_V1: (&str, &str) = ("src/parser.rs", "fn parse() {}\n");
const PARSER_V2: (&str, &str) = ("src/parser.rs", "fn parse() -> bool { true }\n");

/// Builds the shapes a real repository has and a test fixture rarely does (listed in
/// test-fixtures/repos/README.md), over several operations so the op log is a real one.
fn build_real_shapes(workspace: &mut Workspace, repo: &Arc<ReadonlyRepo>) -> Result<(), BoxError> {
    let (repo, c3) = build_trunk_and_origin(repo)?;
    let repo = build_merges(&repo, &c3)?;
    let repo = build_divergent(&repo, &c3)?;
    build_notes_and_check_out(workspace, &repo, &c3)
}

/// Trunk on `origin`: `main@origin` is tracked and behind the local `main`; `feature@origin` is
/// not tracked and has no local bookmark. The tag `v1` and the bookmark `v1` differ. Returns the
/// head repo and `c3`, the local `main`.
fn build_trunk_and_origin(repo: &Arc<ReadonlyRepo>) -> Result<(Arc<ReadonlyRepo>, Commit), BoxError> {
    let origin: RemoteNameBuf = "origin".into();
    let mut tx = repo.start_transaction();
    let root = pollster::block_on(tx.repo().store().root_commit());
    let c1 = commit_with_files(&mut tx, &[&root], &[README], 1, "Initial commit")?;
    let c2 = commit_with_files(&mut tx, &[&c1], &[README, PARSER_V1], 2, "Add parser")?;
    let c3 = commit_with_files(&mut tx, &[&c2], &[README, PARSER_V2], 3, "Fix parser")?;
    let f1 = commit_with_files(
        &mut tx,
        &[&c2],
        &[README, PARSER_V1, ("src/feature.rs", "fn feature() {}\n")],
        4,
        "Start feature",
    )?;
    jj_lib::git::add_remote(tx.repo_mut(), &origin, "https://example.invalid/real-shapes.git", None)?;
    for (name, target, state) in [
        ("main", &c2, RemoteRefState::Tracked),
        ("feature", &f1, RemoteRefState::New),
    ] {
        let name: RefNameBuf = name.into();
        tx.repo_mut().set_remote_bookmark(
            RemoteRefSymbol {
                name: &name,
                remote: &origin,
            },
            RemoteRef {
                target: RefTarget::normal(target.id().clone()),
                state,
            },
        );
    }
    let mut_repo = tx.repo_mut();
    mut_repo.set_local_bookmark_target(&RefNameBuf::from("main"), RefTarget::normal(c3.id().clone()));
    mut_repo.set_local_bookmark_target(&RefNameBuf::from("v1"), RefTarget::normal(c3.id().clone()));
    mut_repo.set_local_tag_target(&RefNameBuf::from("v1"), RefTarget::normal(c1.id().clone()));
    let repo = pollster::block_on(tx.commit("gen-fixture: trunk and origin"))?;
    Ok((repo, c3))
}

/// Two sides on `c3` writing one file differently and their conflicted merge; a clean merge.
fn build_merges(repo: &Arc<ReadonlyRepo>, c3: &Commit) -> Result<Arc<ReadonlyRepo>, BoxError> {
    let mut tx = repo.start_transaction();
    let s1 = commit_with_files(
        &mut tx,
        &[c3],
        &[README, ("src/parser.rs", "fn parse() -> bool { false }\n")],
        5,
        "Parse strictly",
    )?;
    let s2 = commit_with_files(
        &mut tx,
        &[c3],
        &[README, ("src/parser.rs", "fn parse() -> u8 { 2 }\n")],
        6,
        "Parse to a number",
    )?;
    let conflicted = pollster::block_on(merge_commit_trees(tx.repo(), &[s1.clone(), s2.clone()]))?;
    commit_with_tree(
        &mut tx,
        vec![s1.id().clone(), s2.id().clone()],
        conflicted,
        7,
        "Merge both parsers",
    )?;
    let docs = commit_with_files(
        &mut tx,
        &[c3],
        &[README, PARSER_V2, ("docs/guide.md", "# Guide\n")],
        8,
        "Write the guide",
    )?;
    let clean = pollster::block_on(merge_commit_trees(tx.repo(), &[s1.clone(), docs.clone()]))?;
    commit_with_tree(
        &mut tx,
        vec![s1.id().clone(), docs.id().clone()],
        clean,
        9,
        "Merge the guide",
    )?;
    Ok(pollster::block_on(tx.commit("gen-fixture: merges"))?)
}

/// A divergent change on `c3`: a second visible commit with the first one's change id, in a later
/// operation, holding the bookmark `refactor`.
fn build_divergent(repo: &Arc<ReadonlyRepo>, c3: &Commit) -> Result<Arc<ReadonlyRepo>, BoxError> {
    let mut tx = repo.start_transaction();
    let refactor_files = |body: &'static str| [README, PARSER_V2, ("src/refactor.rs", body)];
    let first = commit_with_files(
        &mut tx,
        &[c3],
        &refactor_files("fn refactor() {}\n"),
        10,
        "Refactor the parser",
    )?;
    let repo = pollster::block_on(tx.commit("gen-fixture: refactor"))?;
    let mut tx = repo.start_transaction();
    let twin_tree = file_tree(tx.repo().store(), &refactor_files("fn refactor() -> bool { true }\n"))?;
    let s = sig(11);
    let twin = pollster::block_on(
        tx.repo_mut()
            .new_commit(vec![c3.id().clone()], twin_tree)
            .set_change_id(first.change_id().clone())
            .set_author(s.clone())
            .set_committer(s)
            .set_description("Refactor the parser again")
            .write(),
    )?;
    tx.repo_mut()
        .set_local_bookmark_target(&RefNameBuf::from("refactor"), RefTarget::normal(twin.id().clone()));
    Ok(pollster::block_on(tx.commit("gen-fixture: divergent refactor"))?)
}

/// A commit on `c3` re-described in a later operation, so its first version is hidden; `@`, an
/// empty change on it, written to disk.
fn build_notes_and_check_out(workspace: &mut Workspace, repo: &Arc<ReadonlyRepo>, c3: &Commit) -> Result<(), BoxError> {
    let mut tx = repo.start_transaction();
    let notes = commit_with_files(
        &mut tx,
        &[c3],
        &[README, PARSER_V2, ("NOTES.md", "notes\n")],
        12,
        "Draft notes",
    )?;
    let repo = pollster::block_on(tx.commit("gen-fixture: notes"))?;
    let mut tx = repo.start_transaction();
    let described = pollster::block_on(async {
        tx.repo_mut()
            .rewrite_commit(&notes)
            .await
            .set_description("Write notes")
            .write()
            .await
    })?;
    pollster::block_on(tx.repo_mut().rebase_descendants())?;
    let repo = pollster::block_on(tx.commit("gen-fixture: describe notes"))?;

    let mut tx = repo.start_transaction();
    let wc = pollster::block_on(
        tx.repo_mut()
            .check_out(workspace.workspace_name().to_owned(), &described),
    )?;
    // Checking out abandons the empty working-copy commit `init` made.
    pollster::block_on(tx.repo_mut().rebase_descendants())?;
    let repo = pollster::block_on(tx.commit("gen-fixture: check out"))?;
    let op_id = repo.op_id().clone();
    pollster::block_on(workspace.check_out(op_id.clone(), None, &wc))?;
    // The checkout recorded each file's real mtime; `recover` records mtime 0 and size 0
    // instead, so the working-copy state is the same on every run.
    let mut locked = pollster::block_on(workspace.start_working_copy_mutation())?;
    pollster::block_on(locked.locked_wc().recover(&wc))?;
    pollster::block_on(locked.finish(op_id))?;
    Ok(())
}

/// Writes `workspace_root` as a plain tar whose bytes depend on the files' contents only:
/// entries sorted, every header's time, owner and mode pinned.
fn archive_workspace_pinned(workspace_root: &Path, archive_path: &Path) -> Result<(), BoxError> {
    // As `archive_workspace`: a sibling temp file renamed into place, so an interrupted run never
    // leaves a truncated archive behind.
    let mut tmp_path = archive_path.as_os_str().to_owned();
    tmp_path.push(".tmp");
    let tmp_path = PathBuf::from(tmp_path);
    let mut builder = tar::Builder::new(std::fs::File::create(&tmp_path)?);
    append_sorted(&mut builder, workspace_root, Path::new(""))?;
    builder.into_inner()?.sync_all()?;
    std::fs::rename(&tmp_path, archive_path)?;
    Ok(())
}

/// Appends the entries below `root.join(relative)`, each directory before its contents.
fn append_sorted(builder: &mut tar::Builder<std::fs::File>, root: &Path, relative: &Path) -> Result<(), BoxError> {
    let mut children: Vec<_> = std::fs::read_dir(root.join(relative))?
        .map(|entry| entry.map(|e| e.file_name()))
        .collect::<Result<_, _>>()?;
    children.sort();
    for name in children {
        let path = relative.join(name);
        let metadata = std::fs::symlink_metadata(root.join(&path))?;
        let mut header = tar::Header::new_gnu();
        header.set_mtime(u64::try_from(BASE_MILLIS / 1000)?);
        header.set_uid(0);
        header.set_gid(0);
        if metadata.is_dir() {
            header.set_entry_type(tar::EntryType::Directory);
            header.set_mode(0o755);
            header.set_size(0);
            builder.append_data(&mut header, &path, std::io::empty())?;
            append_sorted(builder, root, &path)?;
        } else if metadata.is_file() {
            let executable = std::os::unix::fs::PermissionsExt::mode(&metadata.permissions()) & 0o111;
            header.set_entry_type(tar::EntryType::Regular);
            header.set_mode(if executable == 0 { 0o644 } else { 0o755 });
            header.set_size(metadata.len());
            builder.append_data(&mut header, &path, std::fs::File::open(root.join(&path))?)?;
        } else {
            return Err(format!("{} is neither a file nor a directory", path.display()).into());
        }
    }
    Ok(())
}

fn archive_workspace(workspace_root: &Path, archive_path: &Path) -> Result<(), BoxError> {
    // Write to a sibling temp file and atomically rename into place, so an interrupted or
    // concurrent run can never leave a truncated `.tar.zst` behind (the output path is fixed
    // per fixture).
    let mut tmp_path = archive_path.as_os_str().to_owned();
    tmp_path.push(".tmp");
    let tmp_path = PathBuf::from(tmp_path);

    let out_file = std::fs::File::create(&tmp_path)?;
    let encoder = zstd::Encoder::new(out_file, 19)?;
    let mut builder = tar::Builder::new(encoder);
    builder.append_dir_all(".", workspace_root)?;
    let encoder = builder.into_inner()?;
    encoder.finish()?.sync_all()?;
    std::fs::rename(&tmp_path, archive_path)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use std::io::Read as _;

    use super::*;

    #[test]
    fn real_shapes_builds_byte_identical_archives() {
        let (first, second) = (TempDir::new().unwrap(), TempDir::new().unwrap());
        let read = |dir: &TempDir| std::fs::read(generate(FixtureSize::RealShapes, dir.path()).unwrap()).unwrap();
        let (a, b) = (read(&first), read(&second));
        assert!(a == b, "the archives differ at {}", first_difference(&a, &b));
    }

    /// The first entry whose header or content differs between two tar archives.
    fn first_difference(a: &[u8], b: &[u8]) -> String {
        let (mut left, mut right) = (tar::Archive::new(a), tar::Archive::new(b));
        let mut left = left.entries().unwrap();
        let mut right = right.entries().unwrap();
        loop {
            let (Some(l), Some(r)) = (left.next(), right.next()) else {
                return "the end: one archive holds more entries or padding".to_owned();
            };
            let (mut l, mut r) = (l.unwrap(), r.unwrap());
            let path = l.path().unwrap().display().to_string();
            let (mut lc, mut rc) = (Vec::new(), Vec::new());
            l.read_to_end(&mut lc).unwrap();
            r.read_to_end(&mut rc).unwrap();
            if l.header().as_bytes() != r.header().as_bytes() || lc != rc {
                return format!("{path} (other side: {})", r.path().unwrap().display());
            }
        }
    }
}
