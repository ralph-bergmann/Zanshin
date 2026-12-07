// SPDX-License-Identifier: MIT

//! Every reply that carries a change id also carries what `jj log` prints it with: the length of its
//! shortest unique prefix, and the offset (`/n`) of a hidden or divergent commit. The expected values
//! come from the topology, through the CLI's rule (`format_short_change_id_with_change_offset`,
//! `cli/src/config/templates.toml` @ v0.48.0); `crates/zanshin-parity/tests/oracle/change_id_look.rs`
//! compares the topology and the replies with the CLI's own output.

use std::collections::HashMap;
use std::ops::ControlFlow;
use std::path::Path;

use test_helpers::extract_fixture;
use zanshin_jj::{Change, ChangeId, FoundChange, OperationId, Repo, DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET};

/// Prefix length and shown offset.
type Look = (u32, Option<u32>);

/// The `real-shapes` repo with its hidden commit's hex id.
fn open() -> (test_helpers::FixtureHandle, Repo, String) {
    test_helpers::pin_test_env();
    let fixture = extract_fixture("real-shapes").unwrap();
    let mut repo = Repo::open(&fixture.path).unwrap();
    let described = changes(&mut repo, r#"description(exact:"Write notes")"#).remove(0);
    let evolution = repo.evolog(Some(&described.commit_id.0), None).unwrap();
    let hidden = evolution[0].predecessor_commit_ids[0].0.clone();
    (fixture, repo, hidden)
}

fn changes(repo: &mut Repo, revset: &str) -> Vec<Change> {
    let mut out = Vec::new();
    let flow = repo.eval_revset(revset, |change| {
        out.push(change);
        ControlFlow::Continue(())
    });
    assert!(flow.unwrap().is_continue());
    out
}

/// Each commit's look as `jj log -r 'all() | <hidden>'` prints it, by commit id.
fn looks(repo: &mut Repo, hidden: &str) -> (OperationId, HashMap<String, Look>) {
    let topology = repo
        .graph_topology(
            &format!("all() | {hidden}"),
            DEFAULT_GRAPH_PRIORITIZE,
            DEFAULT_LOG_REVSET,
            &[],
            false,
        )
        .unwrap();
    let looks = topology
        .nodes
        .iter()
        .map(|node| {
            let offset = node
                .meta
                .change_offset
                .filter(|_| node.meta.hidden || node.meta.divergent);
            (node.commit_id.0.clone(), (node.meta.change_id_prefix_len, offset))
        })
        .collect();
    (topology.operation_id, looks)
}

/// The commit ids of the fixture's divergent change, `/0` first.
fn divergent(repo: &mut Repo) -> [String; 2] {
    let mut found = changes(repo, "divergent()");
    found.sort_by_key(|change| change.change_offset);
    [found.remove(0).commit_id.0, found.remove(0).commit_id.0]
}

fn find(repo: &mut Repo, (at, since): (&OperationId, &OperationId), revset: &str) -> Vec<FoundChange> {
    repo.find_changes(at, revset, 10, DEFAULT_LOG_REVSET, Some(since))
        .unwrap()
        .entries
}

fn head(root: &Path) -> OperationId {
    Repo::open(root).unwrap().op_log(Some(1)).unwrap().remove(0).id
}

#[test]
fn a_change_and_its_parents_carry_the_look_jj_log_prints() {
    let (_fixture, mut repo, hidden) = open();
    let (_, looks) = looks(&mut repo, &hidden);
    assert_eq!(looks[&hidden], (1, Some(1)), "the fixture's hidden commit");

    let shown = changes(&mut repo, &format!("all() | {hidden}"));
    assert_eq!(shown.len(), looks.len());
    for change in &shown {
        assert_eq!(
            (change.change_prefix_len, change.change_offset),
            looks[&change.commit_id.0],
            "{change:?}"
        );
        let parents: Vec<Look> = change.parent_commit_ids.iter().map(|parent| looks[&parent.0]).collect();
        let sent: Vec<Look> = change
            .parent_prefix_lens
            .iter()
            .copied()
            .zip(change.parent_offsets.iter().copied())
            .collect();
        assert_eq!(sent, parents, "{change:?}");
    }
    let mut offsets: Vec<Look> = shown
        .iter()
        .filter(|change| change.divergent)
        .map(|change| (change.change_prefix_len, change.change_offset))
        .collect();
    offsets.sort_unstable();
    assert_eq!(offsets, [(2, Some(0)), (2, Some(1))]);
}

#[test]
fn show_evolog_and_get_change_carry_it_too() {
    let (_fixture, mut repo, hidden) = open();
    let (_, looks) = looks(&mut repo, &hidden);
    let look = |change: &Change| (change.change_prefix_len, change.change_offset);

    let shown = repo.show(Some("divergent()"), None).unwrap();
    assert_eq!(shown.len(), 2);
    for entry in &shown {
        assert_eq!(look(&entry.change), looks[&entry.change.commit_id.0]);
    }
    let evolution = repo.evolog(Some(r#"description(exact:"Write notes")"#), None).unwrap();
    assert_eq!(look(&evolution[0].change).1, None, "the visible version");
    assert_eq!(evolution[1].change.commit_id.0, hidden);
    assert_eq!(look(&evolution[1].change), (1, Some(1)));
    let got = repo.get_change(&ChangeId("xs".to_owned())).unwrap();
    assert_eq!(look(&got), looks[&got.commit_id.0]);
    assert!(got.change_offset.is_some());
}

#[test]
fn bookmark_and_tag_rows_carry_their_targets_look() {
    let (fixture, mut repo, hidden) = open();
    let [newest, _] = divergent(&mut repo);
    test_helpers::set_tag(&fixture.path, "divergent-tag", &[&newest]);
    let mut repo = Repo::open(&fixture.path).unwrap();
    let (_, looks) = looks(&mut repo, &hidden);

    let bookmarks = repo.list_bookmarks(&crate::all_remotes()).unwrap();
    assert!(bookmarks.len() > 2);
    for row in &bookmarks {
        let target = row.target_commit_id.as_ref().map(|id| looks[&id.0]);
        assert_eq!(
            (row.target_prefix_len, row.target_offset),
            target.unwrap_or_default(),
            "{row:?}"
        );
    }
    let refactor = bookmarks.iter().find(|row| row.name == "refactor").unwrap();
    assert!(refactor.target_offset.is_some());
    let tags = repo.list_tags().unwrap();
    for row in &tags {
        let target = row.target_commit_id.as_ref().map(|id| looks[&id.0]);
        assert_eq!(
            (row.target_prefix_len, row.target_offset),
            target.unwrap_or_default(),
            "{row:?}"
        );
    }
    let tag = tags.iter().find(|row| row.name == "divergent-tag").unwrap();
    assert_eq!((tag.target_prefix_len, tag.target_offset), (2, Some(0)));
    let plain = tags.iter().find(|row| row.name == "v1").unwrap();
    assert_eq!(plain.target_offset, None);
}

#[test]
fn search_hits_carry_the_look() {
    let (_fixture, mut repo, hidden) = open();
    let (at, looks) = looks(&mut repo, &hidden);
    let found = repo
        .find_changes(&at, &format!("all() | {hidden}"), 100, DEFAULT_LOG_REVSET, None)
        .unwrap()
        .entries;
    assert_eq!(found.len(), looks.len());
    for entry in &found {
        assert_eq!(
            (entry.change_prefix_len, entry.change_offset),
            looks[&entry.commit_id.0]
        );
        assert_eq!(entry.since_commit_id, entry.commit_id);
    }
}

/// Rewriting `x/1` makes it the newest commit of the change, `x/0`, and the other one `x/1`.
#[test]
fn since_answers_a_rewritten_divergent_commit_with_its_new_offset() {
    let (fixture, mut repo, _) = open();
    let [newest, older] = divergent(&mut repo);
    let since = head(&fixture.path);
    let rewritten = test_helpers::describe_commit(&fixture.path, &older, "again");
    let at = head(&fixture.path);
    let mut repo = Repo::open(&fixture.path).unwrap();

    let found = find(&mut repo, (&at, &since), &format!("{older} | {newest}"));
    let of = |id: &str| found.iter().find(|entry| entry.since_commit_id.0 == id).unwrap();
    assert_eq!(
        (of(&older).commit_id.0.as_str(), of(&older).change_offset),
        (rewritten.as_str(), Some(0))
    );
    assert_eq!(
        (of(&newest).commit_id.0.as_str(), of(&newest).change_offset),
        (newest.as_str(), Some(1))
    );
    assert_eq!(of(&older).change_prefix_len, 2);
}

/// Both commits of the change rewritten, in two operations: the change id alone does not say which
/// became which, and the last operation knows only its own rewrite.
#[test]
fn since_follows_rewrites_of_every_operation_in_between() {
    let (fixture, mut repo, _) = open();
    let [newest, older] = divergent(&mut repo);
    let since = head(&fixture.path);
    let first = test_helpers::describe_commit(&fixture.path, &newest, "first");
    let twice = test_helpers::describe_commit(&fixture.path, &first, "first, again");
    let second = test_helpers::describe_commit(&fixture.path, &older, "second");
    let at = head(&fixture.path);
    let mut repo = Repo::open(&fixture.path).unwrap();

    let found = find(&mut repo, (&at, &since), &format!("{older} | {newest}"));
    let of = |id: &str| {
        let entry = found.iter().find(|entry| entry.since_commit_id.0 == id).unwrap();
        (entry.commit_id.0.clone(), entry.change_offset)
    };
    assert_eq!(of(&older), (second, Some(0)));
    assert_eq!(of(&newest), (twice, Some(1)));
}

/// jj records a squashed commit as a predecessor of the commit it went into. That one is of another
/// change, so the squashed commit answers as itself, hidden.
#[test]
fn since_answers_a_commit_squashed_into_another_change_as_itself() {
    let (fixture, mut repo, _) = open();
    let [_, older] = divergent(&mut repo);
    let into = changes(&mut repo, r#"description(exact:"Write notes")"#).remove(0);
    let since = head(&fixture.path);
    repo.squash(&zanshin_jj::SquashOptions {
        from: vec![ChangeId(older.clone())],
        into: Some(into.id.clone()),
        use_destination_message: true,
        ..Default::default()
    })
    .unwrap();
    let at = head(&fixture.path);
    let mut repo = Repo::open(&fixture.path).unwrap();

    let found = find(&mut repo, (&at, &since), &format!("{older} | {}", into.commit_id.0));
    let of = |id: &str| found.iter().find(|entry| entry.since_commit_id.0 == id).unwrap();
    assert_eq!(of(&older).commit_id.0, older);
    assert!(of(&older).change_offset.is_some(), "hidden: {found:?}");
    assert_ne!(
        of(&into.commit_id.0).commit_id,
        into.commit_id,
        "rewritten by the squash"
    );
}

/// `short_prefixes` decides how long a unique prefix is. Only the expression reads the earlier
/// operation: the prefix is the one the graph shows at `operation_id`.
#[test]
fn since_answers_the_prefix_of_the_later_operation() {
    let (fixture, mut repo, _) = open();
    let [newest, older] = divergent(&mut repo);
    let other = changes(&mut repo, r#"description(exact:"Write notes")"#).remove(0);
    test_helpers::set_local_bookmark(&fixture.path, "short", &[&newest]);
    let since = head(&fixture.path);
    test_helpers::set_local_bookmark(&fixture.path, "short", &[&other.commit_id.0]);
    let at = head(&fixture.path);
    let mut repo = Repo::open(&fixture.path).unwrap();
    let mut prefix = |at: &OperationId, since: Option<&OperationId>| {
        repo.find_changes(at, &older, 1, "short", since).unwrap().entries[0].change_prefix_len
    };
    assert_eq!((prefix(&since, None), prefix(&at, None)), (1, 2));
    assert_eq!(prefix(&at, Some(&since)), 2);
}

/// An abandoned commit has no successor: it answers as itself, hidden. The expression reads the
/// earlier operation, where `@` and a since-moved bookmark are what they were.
#[test]
fn since_answers_an_abandoned_commit_as_itself_and_reads_the_earlier_view() {
    let (fixture, mut repo, _) = open();
    let [newest, older] = divergent(&mut repo);
    test_helpers::set_local_bookmark(&fixture.path, "moving", &[&older]);
    let since = head(&fixture.path);
    test_helpers::set_local_bookmark(&fixture.path, "moving", &[&newest]);
    test_helpers::abandon_commit(&fixture.path, &older);
    let at = head(&fixture.path);
    let mut repo = Repo::open(&fixture.path).unwrap();

    let found = find(&mut repo, (&at, &since), "moving");
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].commit_id.0, older);
    assert!(found[0].change_offset.is_some(), "hidden: {found:?}");

    let unknown = OperationId("f".repeat(128));
    let err = repo
        .find_changes(&at, "moving", 1, "", Some(&unknown))
        .unwrap_err()
        .value;
    assert!(
        matches!(&err, zanshin_jj::RevsetSearchError::OperationNotFound(id) if *id == unknown.0),
        "{err:?}"
    );
}
