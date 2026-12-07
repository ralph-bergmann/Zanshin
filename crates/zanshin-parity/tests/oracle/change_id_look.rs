// SPDX-License-Identifier: MIT

//! What a change id is shown with, against the pinned CLI: the length of its shortest unique prefix
//! and the `/n` of a hidden or divergent commit, for a change and its parents, search hits, and
//! bookmark and tag rows. Both sides read the SAME repo; the CLI's text is read only for that
//! comparison.

use std::collections::BTreeMap;
use std::ops::ControlFlow;
use std::path::{Path, PathBuf};

use zanshin_jj::{BookmarkKind, BookmarkListOptions, Repo, TagKind, DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET};

use crate::driver::jj;

/// The template of the commit `c` as "`<prefix length> <short change id with /n>`", through the alias
/// `jj log` uses.
fn look_template(c: &str) -> String {
    format!(r#"{c}.change_id().shortest().prefix().len() ++ " " ++ format_short_change_id_with_change_offset({c})"#)
}

/// What [`look_template`] prints, from a reply's fields.
fn look(id: &str, prefix: u32, offset: Option<u32>) -> String {
    let shown = usize::try_from(prefix).expect("a short id").max(8);
    let offset = offset.map(|n| format!("/{n}")).unwrap_or_default();
    format!("{prefix} {}{offset}", &id[..shown])
}

struct Shapes {
    _fixture: test_helpers::FixtureHandle,
    root: PathBuf,
    hidden: String,
}

/// `real-shapes` with a child on the divergent `/1`, and a local tag, remote bookmarks and remote
/// tags on that commit and on the hidden one: no parent and no remote ref of the fixture has a `/n`.
fn shapes() -> Shapes {
    test_helpers::pin_test_env();
    let fixture = test_helpers::extract_fixture("real-shapes").expect("fixture");
    let root = fixture.path.clone();
    let ids = |revset: &str, template: &str| -> Vec<String> {
        let run = jj(&root, &["log", "--no-graph", "-r", revset, "-T", template]).ok();
        run.stdout.split_whitespace().map(str::to_owned).collect()
    };
    let older = ids("divergent()", r#"if(change_offset == 1, commit_id ++ "\n")"#).remove(0);
    let evolog = jj(
        &root,
        &[
            "evolog",
            "--no-graph",
            "-r",
            r#"description(exact:"Write notes")"#,
            "-T",
            r#"commit.commit_id() ++ "\n""#,
        ],
    )
    .ok();
    let hidden = evolog.stdout.lines().nth(1).expect("a predecessor").to_owned();
    let _child = test_helpers::add_commit_with_files(&root, &[&older], &[("child.txt", "child\n")], "child");
    test_helpers::set_tag(&root, "on-divergent", &[&older]);
    for (name, target) in [("on-divergent", &older), ("on-hidden", &hidden)] {
        test_helpers::set_remote_bookmark(&root, name, "origin", target, true);
        test_helpers::set_remote_bookmark(&root, name, "other", target, false);
        test_helpers::set_remote_tag(&root, name, "origin", target, true);
        test_helpers::set_remote_tag(&root, name, "other", target, false);
    }
    Shapes {
        _fixture: fixture,
        root,
        hidden,
    }
}

/// The CLI's lines for `args` and a `template` of `key|value`, by key.
fn cli(root: &Path, args: &[&str], template: &str) -> BTreeMap<String, String> {
    let mut command = args.to_vec();
    command.extend(["--ignore-working-copy", "-T", template]);
    jj(root, &command)
        .ok()
        .stdout
        .lines()
        .map(|line| line.split_once('|').expect("key|value"))
        .map(|(key, value)| (key.to_owned(), value.to_owned()))
        .collect()
}

/// The CLI's bookmark or tag rows as `name@remote` → the look of the first target. `@git` rows are
/// left out: Zanshin does not list them.
fn cli_refs(root: &Path, noun: &str) -> BTreeMap<String, String> {
    let look = look_template("c");
    let template = format!(
        r#"name ++ "@" ++ if(remote, remote) ++ "|" ++ if(present, added_targets.map(|c| {look}).join(",")) ++ "\n""#
    );
    cli(root, &[noun, "list", "--all-remotes"], &template)
        .into_iter()
        .filter(|(key, _)| !key.ends_with("@git"))
        .map(|(key, looks)| (key, looks.split(',').next().unwrap_or_default().to_owned()))
        .collect()
}

/// Every reply's looks for `revset` equal the CLI's with the effective `revsets.short-prefixes`, which
/// `short_prefixes` repeats for the calls that take it.
fn assert_looks_match(root: &Path, revset: &str, short_prefixes: &str) -> BTreeMap<String, String> {
    let log = ["log", "--no-graph", "-r", revset];
    let own = look_template("self");
    let commits = cli(root, &log, &format!(r#"commit_id ++ "|" ++ {own} ++ "\n""#));
    let parent = look_template("c");
    let parents = cli(
        root,
        &log,
        &format!(r#"commit_id ++ "|" ++ parents.map(|c| {parent}).join(",") ++ "\n""#),
    );
    assert!(parents.values().any(|looks| looks.contains('/')), "{parents:?}");

    let mut repo = Repo::open(root).expect("open");
    let mut sent = (BTreeMap::new(), BTreeMap::new());
    let flow = repo
        .eval_revset(revset, |change| {
            let of_parents: Vec<String> = change
                .parents
                .iter()
                .zip(change.parent_prefix_lens.iter().zip(&change.parent_offsets))
                .map(|(id, (prefix, offset))| look(&id.0, *prefix, *offset))
                .collect();
            let own = look(&change.id.0, change.change_prefix_len, change.change_offset);
            sent.0.insert(change.commit_id.0.clone(), own);
            sent.1.insert(change.commit_id.0, of_parents.join(","));
            ControlFlow::Continue(())
        })
        .expect("eval_revset");
    assert!(flow.is_continue());
    assert_eq!(sent, (commits.clone(), parents));

    let topology = repo
        .graph_topology(revset, DEFAULT_GRAPH_PRIORITIZE, short_prefixes, &[], false)
        .expect("topology");
    let rows: BTreeMap<String, String> = topology
        .nodes
        .iter()
        .map(|node| {
            let meta = &node.meta;
            let offset = meta.change_offset.filter(|_| meta.hidden || meta.divergent);
            let shown = look(&meta.change_id, meta.change_id_prefix_len, offset);
            (node.commit_id.0.clone(), shown)
        })
        .collect();
    assert_eq!(rows, commits, "the graph's rows");
    let found: BTreeMap<String, String> = repo
        .find_changes(&topology.operation_id, revset, 100, short_prefixes, None)
        .expect("find_changes")
        .entries
        .into_iter()
        .map(|hit| {
            let shown = look(&hit.change_id.0, hit.change_prefix_len, hit.change_offset);
            (hit.commit_id.0, shown)
        })
        .collect();
    assert_eq!(found, commits, "search hits");
    assert_refs_match(root, &mut repo);
    commits
}

fn assert_refs_match(root: &Path, repo: &mut Repo) {
    let all_remotes = BookmarkListOptions {
        all_remotes: true,
        ..Default::default()
    };
    let bookmarks: BTreeMap<String, String> = repo
        .list_bookmarks(&all_remotes)
        .expect("list_bookmarks")
        .into_iter()
        .map(|row| {
            let remote = match row.kind {
                BookmarkKind::Local => String::new(),
                BookmarkKind::Remote { remote_name, .. } => remote_name,
            };
            let target = row
                .target
                .map(|id| look(&id.0, row.target_prefix_len, row.target_offset));
            (format!("{}@{remote}", row.name), target.unwrap_or_default())
        })
        .filter(|(key, _)| !key.ends_with("@git"))
        .collect();
    let expected = cli_refs(root, "bookmark");
    assert!(expected["on-hidden@origin"].contains('/') && expected["on-divergent@other"].ends_with("/1"));
    assert_eq!(bookmarks, expected);

    let tags: BTreeMap<String, String> = repo
        .list_tags()
        .expect("list_tags")
        .into_iter()
        .map(|row| {
            let remote = match row.kind {
                TagKind::Local => String::new(),
                TagKind::Remote { remote_name, .. } => remote_name,
            };
            let target = row
                .target
                .map(|id| look(&id.0, row.target_prefix_len, row.target_offset));
            (format!("{}@{remote}", row.name), target.unwrap_or_default())
        })
        .collect();
    let expected = cli_refs(root, "tag");
    assert!(expected["on-hidden@other"].contains('/') && expected["on-divergent@"].ends_with("/1"));
    assert_eq!(tags, expected);
}

fn set_short_prefixes(root: &Path, revset: &str) {
    jj(root, &["config", "set", "--repo", "revsets.short-prefixes", revset]).ok();
}

#[test]
fn change_ids_look_like_the_clis() {
    let shapes = shapes();
    let revset = format!("all() | {}", shapes.hidden);
    let commits = assert_looks_match(&shapes.root, &revset, DEFAULT_LOG_REVSET);
    assert!(commits[&shapes.hidden].contains('/'), "{commits:?}");
}

/// The unique prefixes are shorter within the set: every reply reads the effective config.
#[test]
fn prefixes_within_a_custom_short_prefixes_look_like_the_clis() {
    let shapes = shapes();
    let default = assert_looks_match(&shapes.root, "all()", DEFAULT_LOG_REVSET);
    set_short_prefixes(&shapes.root, "divergent()");
    let custom = assert_looks_match(&shapes.root, "all()", "divergent()");
    assert_ne!(custom, default, "the set changes a prefix length");
}

/// A set that does not resolve leaves the whole repository's prefixes, and no read fails.
#[test]
fn prefixes_with_an_unresolvable_short_prefixes_look_like_the_clis() {
    let shapes = shapes();
    set_short_prefixes(&shapes.root, "missing");
    let commits = assert_looks_match(&shapes.root, "all()", "missing");
    assert!(!commits.is_empty());
}
