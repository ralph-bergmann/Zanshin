// SPDX-License-Identifier: MIT

//! Story 9.59 — `Repo::tag_set`, `tag_delete`, `tag_track`, `tag_untrack` and the reworked
//! `Repo::list_tags` against jj-lib state: every row of the spec's I/O matrix — targets, tracking
//! states and list rows, warnings in the CLI's order, and every refusal and no-op leaving the head
//! operation where it was (`new_op_id` = the pre-call head).
//!
//! The fixture is `bookmark_move.rs`'s: a non-colocated Git-backed repo `root → A → B → C`, `D` a
//! second child of `B`, `@` = `C`. Remote tags are set in-test (`set_remote_tag`, which also
//! creates the remote's view) or pushed to a local bare remote, never by regenerating a fixture.

use std::fs;
use std::path::Path;
use std::process::Command;

use jj_lib::object_id::ObjectId;
use jj_lib::op_store::RefTarget;
use jj_lib::ref_name::{RefName, RemoteName};
use jj_lib::repo::Repo as _;
use tempfile::TempDir;
use zanshin_jj::{ChangeId, GitPushArgs, MutateError, ProgressEvent, Tag, TagKind, WarningKind};

use crate::bookmark_move::{
    assert_no_op, assert_refused, base, head_op, hex, invalid_reason, names, set_repo_config, wc, Fx,
};

fn load(root: &Path) -> std::sync::Arc<jj_lib::repo::ReadonlyRepo> {
    let workspace = test_helpers::load_workspace(
        &test_helpers::test_settings(),
        root,
        &jj_lib::default_backend_factories::default_backend_factories(),
        &jj_lib::default_backend_factories::default_working_copy_factories(),
    )
    .expect("load workspace");
    pollster::block_on(workspace.load_at_head()).expect("load head")
}

/// The local tag `name`'s target.
fn local_tag(root: &Path, name: &str) -> RefTarget {
    load(root).view().get_local_tag(RefName::new(name)).clone()
}

/// The remote tag `name@remote`: `(present target hex, tracked)`.
fn remote_tag(root: &Path, name: &str, remote: &str) -> (Option<String>, bool) {
    let repo = load(root);
    let remote_ref = repo
        .view()
        .get_remote_tag(RefName::new(name).to_remote_symbol(RemoteName::new(remote)))
        .clone();
    (
        remote_ref.target.as_normal().map(ObjectId::hex),
        remote_ref.is_tracked(),
    )
}

/// The local tag `name`'s normal target hex.
fn tag_hex(fx: &Fx, name: &str) -> Option<String> {
    local_tag(&fx.root, name).as_normal().map(ObjectId::hex)
}

/// Points the local tag `name` at `target` and reopens.
fn set_tag(fx: &mut Fx, name: &str, target: &ChangeId) {
    test_helpers::set_tag(&fx.root, name, &[&hex(&fx.root, target)]);
    fx.reopen();
}

/// Points `name@remote` at `target` and reopens.
fn set_remote(fx: &mut Fx, name: &str, remote: &str, target: &ChangeId, tracked: bool) {
    test_helpers::set_remote_tag(&fx.root, name, remote, &hex(&fx.root, target), tracked);
    fx.reopen();
}

/// A refusal after the pre-verb snapshot: nothing but a possible snapshot was written.
fn assert_refused_after_snapshot(fx: &mut Fx, err: &MutateError, expected: &str, before: &(String, String)) {
    assert_eq!(invalid_reason(err).0, expected);
    assert!(fx.repo.take_precondition().is_some(), "the snapshot ran first");
    assert_refused(fx, before);
}

/// A clap refusal: before the snapshot, so a dirty working copy stays as it is.
fn assert_clap_refusal(fx: &mut Fx, err: &MutateError, expected: &str, before: &(String, String)) {
    assert_eq!(invalid_reason(err).0, expected);
    assert_refused(fx, before);
    assert!(fx.repo.take_precondition().is_none(), "no snapshot ran");
}

/// `TagKind::Remote` of `remote` and `tracked`.
fn remote_kind(remote: &str, tracked: bool) -> TagKind {
    TagKind::Remote {
        remote_name: remote.to_owned(),
        tracked,
    }
}

// ── set ────────────────────────────────────────────────────────────────────────

#[test]
fn set_creates_a_tag_on_at_with_the_cli_description() {
    let mut fx = base();
    let c = fx.c.clone();
    let result = fx.repo.tag_set(&names(&["v1"]), None, false).expect("set");
    let c_hex = hex(&fx.root, &c);
    assert_eq!(tag_hex(&fx, "v1"), Some(c_hex.clone()));
    let (id, description) = head_op(&fx.root);
    assert_eq!(result.new_op_id.0, id);
    assert_eq!(description, format!("set tag v1 to commit {c_hex}"));
    // `tags()` is in the builtin immutable heads, so the tagged `@` gets a new `@` on top.
    assert_eq!(fx.kinds(), [became_immutable()]);
    let tags = fx.repo.list_tags().expect("tags");
    assert_eq!(
        tags,
        [Tag {
            name: "v1".to_owned(),
            target: Some(c),
            target_commit_id: Some(zanshin_jj::CommitId(c_hex)),
            target_prefix_len: tags[0].target_prefix_len,
            target_offset: None,
            conflicted: false,
            synced: true,
            kind: TagKind::Local,
        }]
    );
}

/// `-r` names the target; names in ARGUMENT order in the description, quoted where the revset
/// syntax needs it.
#[test]
fn set_on_a_revision_names_every_tag_in_argument_order() {
    let mut fx = base();
    let b = fx.b.clone();
    fx.repo.tag_set(&names(&["z", "a b"]), Some(&b), false).expect("set");
    let b_hex = hex(&fx.root, &b);
    assert_eq!(tag_hex(&fx, "z"), Some(b_hex.clone()));
    assert_eq!(tag_hex(&fx, "a b"), Some(b_hex.clone()));
    assert_eq!(head_op(&fx.root).1, format!("set tag z, \"a b\" to commit {b_hex}"));
}

#[test]
fn set_of_an_existing_tag_is_refused_fail_fast_unless_allowed() {
    let mut fx = base();
    let (a, b) = (fx.a.clone(), fx.b.clone());
    set_tag(&mut fx, "v1", &a);
    let before = head_op(&fx.root);
    let err = fx
        .repo
        .tag_set(&names(&["v2", "v1"]), Some(&b), false)
        .expect_err("existing tag");
    assert_eq!(
        invalid_reason(&err),
        (
            "Refusing to move tag: v1",
            vec!["Use --allow-move to update existing tags.".to_owned()]
        )
    );
    assert_refused(&fx, &before);
    assert!(local_tag(&fx.root, "v2").is_absent(), "fail-fast: v2 is not created");

    fx.repo.tag_set(&names(&["v1"]), Some(&b), true).expect("allowed");
    assert_eq!(tag_hex(&fx, "v1"), Some(hex(&fx.root, &b)));
    assert_eq!(
        head_op(&fx.root).1,
        format!("set tag v1 to commit {}", hex(&fx.root, &b))
    );
}

#[test]
fn set_to_the_same_target_writes_no_operation() {
    let mut fx = base();
    let b = fx.b.clone();
    set_tag(&mut fx, "v1", &b);
    let before = head_op(&fx.root);
    let result = fx.repo.tag_set(&names(&["v1"]), Some(&b), true).expect("no-op");
    assert_no_op(&fx, &before, &result);
}

#[test]
fn set_to_an_empty_target_warns_and_sets() {
    let mut fx = base();
    let c = fx.c.clone();
    fx.repo.new_change(&[c], &[], &[]).expect("new");
    let at = wc(&fx.root);
    let _ = fx.repo.take_warnings();
    fx.repo.tag_set(&names(&["e"]), None, false).expect("set");
    assert_eq!(tag_hex(&fx, "e"), Some(hex(&fx.root, &at)));
    assert_eq!(
        fx.kinds(),
        [
            (WarningKind::TagTargetEmpty, "Target revision is empty.".to_owned()),
            became_immutable()
        ]
    );
}

/// The finish's warning when the tagged `@` turned immutable.
fn became_immutable() -> (WarningKind, String) {
    (
        WarningKind::WorkingCopyImmutable,
        "The working-copy commit became immutable; a new commit has been created on top of it.".to_owned(),
    )
}

#[test]
fn set_clap_refusals_come_before_the_snapshot() {
    let mut fx = base();
    let before = head_op(&fx.root);
    fs::write(fx.root.join("dirty.txt"), "dirty\n").expect("write");
    let err = fx.repo.tag_set(&[], None, false).expect_err("no names");
    assert_clap_refusal(&mut fx, &err, "tag set requires at least one name", &before);
    let err = fx
        .repo
        .tag_set(&names(&["ok", ""]), None, false)
        .expect_err("empty name");
    assert_clap_refusal(&mut fx, &err, "tag name must not be empty", &before);
}

/// An unknown `revision` refuses `ChangeNotFound` and writes nothing.
#[test]
fn set_on_an_unknown_revision_is_change_not_found() {
    let mut fx = base();
    let before = head_op(&fx.root);
    let unknown = ChangeId("xyxyxyxy".to_owned());
    let err = fx
        .repo
        .tag_set(&names(&["v1"]), Some(&unknown), false)
        .expect_err("unknown revision");
    assert!(
        matches!(&err, MutateError::ChangeNotFound { id } if *id == unknown.0),
        "{err:?}"
    );
    assert_refused(&fx, &before);
    assert!(local_tag(&fx.root, "v1").is_absent());
}

// ── unsigned (Story 11.30) ─────────────────────────────────────────────────────

/// Whether the one visible commit of `id` is signed.
fn is_signed(fx: &Fx, id: &ChangeId) -> bool {
    let repo = load(&fx.root);
    let commit_id = jj_lib::backend::CommitId::try_from_hex(hex(&fx.root, id)).expect("hex");
    repo.store().get_commit(&commit_id).expect("commit").is_signed()
}

/// The tag read returns only the commits the tag makes immutable that `revsets.git-sign-on-push`
/// names — here `~signed() & mine()`: a commit on a remote bookmark, a signed one and one by
/// another author stay out; it writes no operation.
#[test]
fn unsigned_lists_the_commits_the_revset_names_that_a_tag_makes_immutable() {
    let mut fx = base();
    let (on_remote, other_author, signed) = (fx.a.clone(), fx.b.clone(), fx.c.clone());
    // `behavior = "own"` signs the descendants the author change below rebases (C and D).
    for (name, value) in [
        ("revsets.git-sign-on-push", "~signed() & mine()"),
        ("signing.backend", "test"),
        ("signing.behavior", "own"),
    ] {
        set_repo_config(&fx.root, name, value);
    }
    fx.reopen();
    fx.set_remote("feature", "origin", &on_remote, true);
    fx.repo
        .metaedit(&zanshin_jj::MetaeditOptions {
            revisions: vec![other_author.clone()],
            author: Some("Other <other@example.com>".to_owned()),
            ..Default::default()
        })
        .expect("another author");
    assert!(is_signed(&fx, &signed) && !is_signed(&fx, &other_author));
    // Written outside the repo's config, so unsigned.
    let first = fx.commit_on(&signed, "e.txt");
    let second = fx.commit_on(&first, "f.txt");
    let before = head_op(&fx.root);
    let mut unsigned: Vec<String> = fx
        .repo
        .tag_unsigned("v1", Some(&second))
        .expect("read")
        .into_iter()
        .map(|commit| {
            assert_eq!(hex(&fx.root, &ChangeId(commit.change_id.clone())), commit.commit_id);
            assert!(commit.change_prefix_len > 0);
            commit.change_id
        })
        .collect();
    unsigned.sort();
    let mut expected = vec![first.0, second.0];
    expected.sort();
    assert_eq!(unsigned, expected);
    assert_eq!(head_op(&fx.root), before, "the read writes no operation");
    assert!(local_tag(&fx.root, "v1").is_absent(), "the tag is not set");
}

/// With the default `revsets.git-sign-on-push` (`none()`) the tag read is empty; an empty name
/// refuses.
#[test]
fn unsigned_is_empty_without_sign_on_push() {
    let mut fx = base();
    let c = fx.c.clone();
    assert_eq!(fx.repo.tag_unsigned("v1", Some(&c)).expect("read"), []);
    let err = fx.repo.tag_unsigned("", Some(&c)).expect_err("empty name");
    assert_eq!(invalid_reason(&err).0, "tag name must not be empty");
}

/// A `revsets.git-sign-on-push` that is not a string is a config error, one that does not parse a
/// revset parse error; a deprecated `git.sign-on-push` that is not a boolean fails its migration,
/// so the repo does not even open (the CLI's "Migration failed" for every command).
#[test]
fn unsigned_with_a_malformed_sign_on_push_is_a_config_error() {
    for (value, config_error) in [("1", true), ("(", false)] {
        let mut fx = base();
        set_repo_config(&fx.root, "revsets.git-sign-on-push", value);
        fx.reopen();
        let c = fx.c.clone();
        let err = fx.repo.tag_unsigned("v1", Some(&c)).expect_err("malformed");
        if config_error {
            assert!(matches!(err, MutateError::Config { .. }), "{value}: {err:?}");
        } else {
            assert!(matches!(err, MutateError::RevsetParseError { .. }), "{value}: {err:?}");
        }
    }
    let fx = base();
    set_repo_config(&fx.root, "git.sign-on-push", "\"maybe\"");
    let Err(err) = zanshin_jj::Repo::open(&fx.root) else {
        panic!("a failed migration refuses the open");
    };
    assert!(err.to_string().contains("Migration failed"), "{err}");
}

/// The default `none()`: the read neither snapshots a dirty working copy nor resolves `revision`.
#[test]
fn unsigned_without_sign_on_push_writes_no_snapshot() {
    let mut fx = base();
    fs::write(fx.root.join("dirty.txt"), "dirty\n").expect("write");
    let before = head_op(&fx.root);
    let nowhere = ChangeId("zzzzzzzzzzzz".to_owned());
    assert_eq!(fx.repo.tag_unsigned("v1", Some(&nowhere)).expect("read"), []);
    assert_eq!(head_op(&fx.root), before, "no snapshot operation");
    assert!(fx.repo.take_precondition().is_none(), "no snapshot ran");
}

/// Moving an existing tag to a newer commit reports only the commits between the two.
#[test]
fn unsigned_for_a_moved_tag_lists_only_the_commits_it_adds() {
    let mut fx = base();
    enable_sign_on_push(&fx.root);
    fx.reopen();
    let c = fx.c.clone();
    let first = fx.commit_on(&c, "e.txt");
    let second = fx.commit_on(&first, "f.txt");
    let third = fx.commit_on(&second, "g.txt");
    set_tag(&mut fx, "v1", &first);
    let mut unsigned: Vec<String> = fx
        .repo
        .tag_unsigned("v1", Some(&third))
        .expect("read")
        .into_iter()
        .map(|commit| commit.change_id)
        .collect();
    unsigned.sort();
    let mut expected = vec![second.0, third.0];
    expected.sort();
    assert_eq!(unsigned, expected);
}

/// In a colocated repo every local bookmark has a `name@git` ref; jj does not count that as a
/// remote, so a commit only on a local bookmark is still reported.
#[test]
fn unsigned_counts_no_git_ref_as_a_remote_in_a_colocated_repo() {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().expect("tempdir");
    let root = zanshin_jj::Repo::init(&zanshin_jj::InitOptions {
        path: tmp.path().join("colocated"),
        backend: Some(zanshin_jj::Backend::Git),
        colocate: Some(true),
        ..Default::default()
    })
    .result
    .expect("init")
    .workspace_root()
    .to_owned();
    let mut repo = zanshin_jj::Repo::open(&root).expect("open");
    fs::write(root.join("a.txt"), "a\n").expect("write");
    let at = wc(&root);
    repo.describe(at.clone(), "A\n").expect("describe");
    repo.bookmark_set(&names(&["main"]), Some(&at)).expect("bookmark");
    let git_ref = load(&root)
        .view()
        .get_remote_bookmark(RefName::new("main").to_remote_symbol(RemoteName::new("git")))
        .target
        .is_present();
    assert!(git_ref, "the colocated export wrote main@git");
    enable_sign_on_push(&root);
    let mut repo = zanshin_jj::Repo::open(&root).expect("reopen");
    let unsigned: Vec<String> = repo
        .tag_unsigned("v1", Some(&at))
        .expect("read")
        .into_iter()
        .map(|commit| commit.change_id)
        .collect();
    assert_eq!(unsigned, [at.0]);
}

/// Sets `revsets.git-sign-on-push` to `~signed() & mine()` with the `test` backend in the repo
/// config.
fn enable_sign_on_push(root: &Path) {
    set_repo_config(root, "revsets.git-sign-on-push", "~signed() & mine()");
    set_repo_config(root, "signing.backend", "test");
}

impl Fx {
    /// A new own commit on `parent` adding `path`, written outside the repo's config; reopens.
    fn commit_on(&mut self, parent: &ChangeId, path: &str) -> ChangeId {
        let commit =
            test_helpers::add_commit_with_files(&self.root, &[&hex(&self.root, parent)], &[(path, path)], path);
        self.reopen();
        let repo = load(&self.root);
        let id = jj_lib::backend::CommitId::try_from_hex(&commit).expect("hex");
        ChangeId(repo.store().get_commit(&id).expect("commit").change_id().reverse_hex())
    }
}

// ── delete ─────────────────────────────────────────────────────────────────────

#[test]
fn delete_by_glob_deletes_the_matches_in_view_order() {
    let mut fx = base();
    let b = fx.b.clone();
    for name in ["v1.1", "v2", "v1.0"] {
        set_tag(&mut fx, name, &b);
    }
    fx.repo.tag_delete(&names(&["v1.*"])).expect("delete");
    assert!(local_tag(&fx.root, "v1.0").is_absent());
    assert!(local_tag(&fx.root, "v1.1").is_absent());
    assert!(local_tag(&fx.root, "v2").is_present());
    assert_eq!(head_op(&fx.root).1, "delete tag v1.0, v1.1");
    assert!(fx.kinds().is_empty());
}

#[test]
fn delete_of_an_unmatched_name_warns_and_writes_no_operation() {
    let mut fx = base();
    let before = head_op(&fx.root);
    let result = fx.repo.tag_delete(&names(&["nope"])).expect("no-op");
    assert_no_op(&fx, &before, &result);
    assert_eq!(
        fx.kinds(),
        [(
            WarningKind::TagNamesUnmatched,
            "No matching tags for names: nope".to_owned()
        )]
    );
}

#[test]
fn delete_refusals() {
    let mut fx = base();
    let before = head_op(&fx.root);
    fs::write(fx.root.join("dirty.txt"), "dirty\n").expect("write");
    let err = fx.repo.tag_delete(&[]).expect_err("no names");
    assert_clap_refusal(&mut fx, &err, "tag delete requires at least one name", &before);
    let err = fx
        .repo
        .tag_delete(&names(&["bogus:x"]))
        .expect_err("no such pattern kind");
    let (reason, hints) = invalid_reason(&err);
    assert_eq!(
        reason,
        "Failed to parse name pattern: Invalid string pattern\nCaused by:\n1:  --> 1:1\n  |\n1 | bogus:x\n  | \
         ^-----^\n  |\n  = Invalid string pattern\n2: Invalid string pattern kind `bogus:`",
        "the CLI's `jj tag delete bogus:x` error text"
    );
    assert_eq!(
        hints,
        [
            "Try prefixing with one of `exact:`, `glob:`, `regex:`, `substring:`, or one of these with `-i` suffix \
          added (e.g. `glob-i:`) for case-insensitive matching"
        ]
    );
    assert!(
        fx.repo.take_precondition().is_some(),
        "the pattern is parsed after the snapshot"
    );
}

/// Runs `git` in `dir`; panics on a non-zero exit. Fixture setup only.
fn git(args: &[&str], dir: &Path) {
    let out = Command::new("git")
        .args(args)
        .current_dir(dir)
        .output()
        .expect("git spawns");
    assert!(
        out.status.success(),
        "git {args:?}: {}",
        String::from_utf8_lossy(&out.stderr)
    );
}

/// A tag pushed with `jj git push -t` is tracked on the remote; deleting it locally keeps the
/// tracked `v1@origin` row — the "deleted" state the next push sends. The local row stays as the
/// CLI's `(deleted)` row, without a target.
#[test]
fn delete_of_a_pushed_tag_keeps_the_tracked_remote_row() {
    let mut fx = base();
    let c = fx.c.clone();
    let remote_dir = TempDir::new().expect("tempdir");
    let bare = remote_dir.path().join("origin.git");
    git(&["init", "--bare", &bare.to_string_lossy()], remote_dir.path());
    fx.repo
        .git_remote_add("origin", &bare.to_string_lossy(), None)
        .expect("remote add");
    fx.repo.tag_set(&names(&["v1"]), Some(&c), false).expect("set");
    fx.repo
        .git_push(
            &GitPushArgs {
                tags: names(&["v1"]),
                ..Default::default()
            },
            &|_: ProgressEvent| {},
            None,
        )
        .expect("push -t");
    assert_eq!(remote_tag(&fx.root, "v1", "origin"), (Some(hex(&fx.root, &c)), true));

    fx.repo.tag_delete(&names(&["v1"])).expect("delete");
    assert!(local_tag(&fx.root, "v1").is_absent());
    assert_eq!(head_op(&fx.root).1, "delete tag v1");
    let tags = fx.repo.list_tags().expect("tags");
    assert_eq!(
        tags,
        [
            Tag {
                name: "v1".to_owned(),
                target: None,
                target_commit_id: None,
                target_prefix_len: 0,
                target_offset: None,
                conflicted: false,
                synced: false,
                kind: TagKind::Local,
            },
            Tag {
                name: "v1".to_owned(),
                target_commit_id: Some(zanshin_jj::CommitId(hex(&fx.root, &c))),
                target: Some(c),
                target_prefix_len: tags[1].target_prefix_len,
                target_offset: None,
                conflicted: false,
                synced: false,
                kind: remote_kind("origin", true),
            },
        ]
    );
}

// ── track / untrack ────────────────────────────────────────────────────────────

#[test]
fn track_and_untrack_a_symbol_flip_the_tracking() {
    let mut fx = base();
    let b = fx.b.clone();
    set_remote(&mut fx, "v1", "origin", &b, false);
    fx.repo.tag_track(&names(&["v1@origin"]), &[]).expect("track");
    assert_eq!(remote_tag(&fx.root, "v1", "origin"), (Some(hex(&fx.root, &b)), true));
    assert_eq!(
        tag_hex(&fx, "v1"),
        Some(hex(&fx.root, &b)),
        "tracking merges into the local tag"
    );
    assert_eq!(head_op(&fx.root).1, "track remote tag v1@origin");

    fx.repo.tag_untrack(&names(&["v1@origin"]), &[]).expect("untrack");
    assert_eq!(remote_tag(&fx.root, "v1", "origin"), (Some(hex(&fx.root, &b)), false));
    assert_eq!(head_op(&fx.root).1, "untrack remote tag v1@origin");
    assert!(fx.kinds().is_empty());
}

/// A pattern matches every remote but `git`; unmatched exact names and remotes warn.
#[test]
fn track_by_pattern_skips_git_and_warns_the_unmatched() {
    let mut fx = base();
    let b = fx.b.clone();
    set_remote(&mut fx, "v1", "origin", &b, false);
    set_remote(&mut fx, "v1", "git", &b, false);
    fx.repo.tag_track(&names(&["v*", "nope"]), &[]).expect("track");
    assert!(remote_tag(&fx.root, "v1", "origin").1);
    assert!(
        !remote_tag(&fx.root, "v1", "git").1,
        "the default remote filter skips git"
    );
    assert_eq!(head_op(&fx.root).1, "track remote tag v1@origin");
    assert_eq!(
        fx.kinds(),
        [(
            WarningKind::TagNamesUnmatched,
            "No matching tags for names: nope".to_owned()
        )]
    );

    let before = head_op(&fx.root);
    let result = fx
        .repo
        .tag_track(&names(&["v1"]), &names(&["upstream"]))
        .expect("no remote");
    assert_no_op(&fx, &before, &result);
    assert_eq!(
        fx.kinds(),
        [(
            WarningKind::TagRemotesUnmatched,
            "No matching remotes for names: upstream".to_owned()
        )]
    );
}

#[test]
fn track_of_a_tracked_or_unknown_symbol_warns_and_writes_nothing() {
    let mut fx = base();
    let b = fx.b.clone();
    set_remote(&mut fx, "v1", "origin", &b, true);
    let before = head_op(&fx.root);
    let result = fx
        .repo
        .tag_track(&names(&["v1@origin", "v9@origin"]), &[])
        .expect("nothing to track");
    assert_no_op(&fx, &before, &result);
    assert_eq!(
        fx.kinds(),
        [
            (
                WarningKind::RemoteTagsUnmatched,
                "No matching remote tags for names: v9@origin".to_owned()
            ),
            (
                WarningKind::TagAlreadyTracked,
                "Remote tag already tracked: v1@origin".to_owned()
            ),
        ]
    );
}

#[test]
fn untrack_of_git_or_an_untracked_tag_warns_and_writes_nothing() {
    let mut fx = base();
    let b = fx.b.clone();
    set_remote(&mut fx, "v1", "git", &b, true);
    set_remote(&mut fx, "v2", "origin", &b, false);
    let before = head_op(&fx.root);
    let result = fx
        .repo
        .tag_untrack(&names(&["v1@git", "v2@origin"]), &[])
        .expect("nothing to untrack");
    assert_no_op(&fx, &before, &result);
    assert!(remote_tag(&fx.root, "v1", "git").1, "the git tag stays tracked");
    assert_eq!(
        fx.kinds(),
        [
            (
                WarningKind::TagGitTrackingUntrack,
                "Git-tracking tag cannot be untracked: v1@git".to_owned()
            ),
            (
                WarningKind::TagNotTracked,
                "Remote tag not tracked yet: v2@origin".to_owned()
            ),
        ]
    );
}

/// A LOCAL-only `v2` is trackable on a remote whose view lacks it — by pattern (the absent half
/// of `trackable_matching`) and by symbol (`resolve_trackable`'s local-present arm): the remote row
/// becomes tracked with no target ("not created yet").
#[test]
fn track_of_a_local_only_tag_onto_a_remote_view_without_it() {
    for text in ["v2", "v2@origin"] {
        let mut fx = base();
        let (a, b) = (fx.a.clone(), fx.b.clone());
        set_remote(&mut fx, "v1", "origin", &b, true);
        set_tag(&mut fx, "v2", &a);
        fx.repo.tag_track(&names(&[text]), &[]).expect("track");
        assert_eq!(head_op(&fx.root).1, "track remote tag v2@origin", "{text}");
        assert!(fx.kinds().is_empty(), "{text}");
        let row = fx
            .repo
            .list_tags()
            .expect("tags")
            .into_iter()
            .find(|t| t.name == "v2" && t.kind == remote_kind("origin", true))
            .expect("a tracked v2@origin row");
        assert_eq!(row.target, None, "{text}: not created on the remote yet");
    }
}

/// `untrack` by PATTERN: the default filter leaves out `git`; an untracked match warns.
#[test]
fn untrack_by_pattern_skips_git_and_warns_the_untracked() {
    let mut fx = base();
    let b = fx.b.clone();
    set_remote(&mut fx, "v1", "origin", &b, true);
    set_remote(&mut fx, "v1", "git", &b, true);
    set_remote(&mut fx, "v2", "origin", &b, false);
    fx.repo.tag_untrack(&names(&["v*"]), &[]).expect("untrack");
    assert_eq!(head_op(&fx.root).1, "untrack remote tag v1@origin");
    assert!(!remote_tag(&fx.root, "v1", "origin").1);
    assert!(remote_tag(&fx.root, "v1", "git").1, "the default filter skips git");
    assert_eq!(
        fx.kinds(),
        [(
            WarningKind::TagNotTracked,
            "Remote tag not tracked yet: v2@origin".to_owned()
        )]
    );
}

#[test]
fn track_refusals() {
    let mut fx = base();
    let before = head_op(&fx.root);
    let err = fx.repo.tag_track(&[], &[]).expect_err("no names");
    assert_clap_refusal(&mut fx, &err, "tag track requires at least one name", &before);
    let err = fx
        .repo
        .tag_untrack(&names(&["v1", "v2@origin"]), &[])
        .expect_err("mixed");
    assert_refused_after_snapshot(
        &mut fx,
        &err,
        "Cannot specify both <tag> patterns and <tag>@<remote> symbols",
        &before,
    );
    let err = fx
        .repo
        .tag_track(&names(&["v2@origin"]), &names(&["origin"]))
        .expect_err("--remote with symbols");
    assert_refused_after_snapshot(
        &mut fx,
        &err,
        "--remote cannot be used with <tag>@<remote> symbols",
        &before,
    );
    // `jj tag track 'glob:"["'` @ v0.47.0: the track head, the glob's cause, no hint.
    let err = fx.repo.tag_track(&names(&["glob:\"[\""]), &[]).expect_err("bad glob");
    let (reason, hints) = invalid_reason(&err);
    assert!(
        reason.starts_with("Failed to parse name pattern or remote symbol: Invalid string pattern\nCaused by:\n")
            && reason.ends_with("\n2: error parsing glob '[': unclosed character class; missing ']'"),
        "{reason}"
    );
    assert!(hints.is_empty(), "{hints:?}");
}

// ── list ───────────────────────────────────────────────────────────────────────

/// The spec's list row: local `v1` + tracked `v1@origin` + untracked `v2@origin` + `@git` rows.
#[test]
fn list_shows_local_tracked_and_untracked_rows_without_git() {
    let mut fx = base();
    let (b, c) = (fx.b.clone(), fx.c.clone());
    set_tag(&mut fx, "v1", &b);
    set_remote(&mut fx, "v1", "origin", &b, true);
    set_remote(&mut fx, "v1", "git", &b, true);
    set_remote(&mut fx, "v2", "origin", &c, false);
    let rows: Vec<(String, TagKind, Option<ChangeId>, bool)> = fx
        .repo
        .list_tags()
        .expect("tags")
        .into_iter()
        .map(|t| (t.name, t.kind, t.target, t.synced))
        .collect();
    assert_eq!(
        rows,
        [
            ("v1".to_owned(), TagKind::Local, Some(b.clone()), true),
            ("v1".to_owned(), remote_kind("origin", true), Some(b), true),
            ("v2".to_owned(), remote_kind("origin", false), Some(c), false),
        ]
    );
}
