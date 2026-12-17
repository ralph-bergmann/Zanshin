// SPDX-License-Identifier: MIT

//! Story 9.20 witnesses for `Repo::git_push` — `jj git push` at v0.46.0 — against local bare
//! remotes (`git init --bare` / `git clone --bare`), never the network. The remote's refs are
//! read back with `git for-each-ref`. The oracle (`crates/zanshin-parity`) compares the same
//! flows with the stock CLI.

use std::collections::BTreeMap;
use std::fs;
use std::ops::ControlFlow;
use std::path::{Path, PathBuf};
use std::process::Command;

use tempfile::TempDir;
use zanshin_jj::{
    ChangeId, CloneOptions, GitPushArgs, GitPushOutcome, MutateError, PreconditionError, ProgressEvent, PushActionKind,
    PushFailureKind, PushPath, PushRef, PushRefKind, PushRefName, PushRefStatus, PushRefusalKind, PushRejectReason,
    PushUntracked, Repo, WarningKind,
};

/// Runs `git` in `dir`; panics on a non-zero exit. Fixture setup only.
fn git(args: &[&str], dir: &Path) -> String {
    let out = Command::new("git")
        .args(args)
        .current_dir(dir)
        .output()
        .expect("git spawns");
    assert!(
        out.status.success(),
        "git {args:?} failed: {}",
        String::from_utf8_lossy(&out.stderr)
    );
    String::from_utf8_lossy(&out.stdout).trim().to_owned()
}

/// A pushable world: a bare remote cloned from a source with `main` (two commits) and `side`
/// (one more), and a jj workspace cloned from it (not colocated) — `main@origin` tracked, `@` an
/// empty commit on `main`.
struct World {
    _dirs: Vec<TempDir>,
    bare: PathBuf,
    root: PathBuf,
    repo: Repo,
}

fn world() -> World {
    test_helpers::pin_test_env();
    let src = TempDir::new().unwrap();
    git(&["init", "--initial-branch=main"], src.path());
    git(&["config", "user.email", "test@zanshin.test"], src.path());
    git(&["config", "user.name", "Fixture"], src.path());
    fs::write(src.path().join("README.md"), "hello").unwrap();
    git(&["add", "."], src.path());
    git(&["commit", "-m", "initial"], src.path());
    git(&["checkout", "-b", "side"], src.path());
    fs::write(src.path().join("side.txt"), "side").unwrap();
    git(&["add", "."], src.path());
    git(&["commit", "-m", "side"], src.path());
    git(&["checkout", "main"], src.path());
    fs::write(src.path().join("README.md"), "hello again").unwrap();
    git(&["add", "."], src.path());
    git(&["commit", "-m", "second"], src.path());
    let parent = TempDir::new().unwrap();
    let bare = parent.path().join("remote.git");
    git(
        &[
            "clone",
            "--bare",
            &src.path().to_string_lossy(),
            &bare.to_string_lossy(),
        ],
        parent.path(),
    );
    let ws = TempDir::new().unwrap();
    let root = ws.path().join("ws");
    let repo = Repo::clone(
        &CloneOptions {
            source: bare.to_string_lossy().into_owned(),
            destination: root.clone(),
            colocate: Some(false),
            ..Default::default()
        },
        &|_: ProgressEvent| {},
        None,
    )
    .result
    .expect("clone the remote");
    let root = fs::canonicalize(root).unwrap();
    World {
        _dirs: vec![src, parent, ws],
        bare,
        root,
        repo,
    }
}

impl World {
    /// Appends `toml` to the workspace's repo-level config file (the secure one the clone's
    /// presets created) and re-opens the handle.
    fn add_repo_config(&mut self, toml: &str) {
        let id = fs::read_to_string(self.root.join(".jj").join("repo").join("config-id")).expect("config-id");
        let xdg = PathBuf::from(std::env::var_os("XDG_CONFIG_HOME").expect("pinned"));
        let path = xdg.join("jj").join("repos").join(id.trim()).join("config.toml");
        let text = fs::read_to_string(&path).unwrap_or_default();
        fs::write(&path, format!("{text}\n{toml}")).expect("write the repo config");
        self.reopen();
    }

    /// The remote's refs: `refname -> object id`.
    fn remote_refs(&self) -> BTreeMap<String, String> {
        git(&["for-each-ref", "--format=%(refname) %(objectname)"], &self.bare)
            .lines()
            .filter_map(|line| line.split_once(' '))
            .map(|(name, id)| (name.to_owned(), id.to_owned()))
            .collect()
    }

    /// The commit hex of a revset that resolves to one commit.
    fn hex(&mut self, revset: &str) -> String {
        self.change(revset).1
    }

    fn change(&mut self, revset: &str) -> (ChangeId, String) {
        let mut found = Vec::new();
        let _ = self
            .repo
            .eval_revset(revset, |change| {
                found.push((change.id, change.commit_id.0));
                ControlFlow::Continue(())
            })
            .expect("revset");
        assert_eq!(found.len(), 1, "{revset}");
        found.remove(0)
    }

    /// A new commit on `parents` (hex) with `description`.
    fn commit(&mut self, parents: &[&str], file: &str, description: &str) -> String {
        test_helpers::add_commit_with_files(&self.root, parents, &[(file, description)], description)
    }

    /// Re-opens the handle (after a direct jj-lib write).
    fn reopen(&mut self) {
        self.repo = Repo::open(&self.root).expect("reopen");
    }

    /// `@` moved onto a new empty child of `parents`.
    fn new_wc_on(&mut self, parents: &[&str]) {
        let ids: Vec<ChangeId> = parents.iter().map(|hex| self.change(hex).0).collect();
        self.repo.new_change(&ids, &[], &[]).expect("new @");
    }

    fn push(&mut self, args: &GitPushArgs) -> Result<GitPushOutcome, MutateError> {
        self.repo.git_push(args, &|_: ProgressEvent| {}, None)
    }

    fn head_op(&mut self) -> String {
        self.repo.op_log(Some(1)).expect("op log")[0].id.0.clone()
    }

    fn warnings(&mut self) -> Vec<(WarningKind, String)> {
        self.repo
            .take_warnings()
            .into_iter()
            .map(|w| (w.kind, w.message))
            .collect()
    }
}

/// `main` moved onto a new described commit, `@` a child of it.
fn advance_main(w: &mut World) -> String {
    let main = w.hex("main");
    let third = w.commit(&[&main], "third.txt", "third");
    test_helpers::set_local_bookmark(&w.root, "main", &[&third]);
    w.reopen();
    w.new_wc_on(&[&third]);
    third
}

fn short(hex: &str) -> &str {
    &hex[..12]
}

#[test]
fn a_bare_push_moves_a_tracked_bookmark_forward_and_records() {
    let mut w = world();
    let old = w.hex("main@origin");
    let third = advance_main(&mut w);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    assert!(outcome.failure.is_none(), "{:?}", outcome.failure);
    assert!(outcome.recorded && !outcome.dry_run && !outcome.nothing_changed);
    assert_eq!(
        outcome.description.as_deref(),
        Some("push bookmark main to git remote origin")
    );
    assert_eq!(outcome.remotes.len(), 1);
    let remote = &outcome.remotes[0];
    assert!(remote.finished && remote.error.is_none());
    assert_eq!(remote.refs.len(), 1);
    let row = &remote.refs[0];
    assert_eq!(
        (row.kind, row.name.as_str(), row.path),
        (PushRefKind::Bookmark, "main", PushPath::Push)
    );
    assert_eq!(
        row.action.as_deref(),
        Some(format!("move forward from {} to {}", short(&old), short(&third)).as_str())
    );
    assert_eq!(row.action_kind, Some(PushActionKind::Forward));
    assert_eq!(row.status, Some(PushRefStatus::Pushed));
    // Story 11.22: both sides carry their change ids and unique-prefix lengths.
    let (old_change, third_change) = (w.change(&old).0 .0, w.change(&third).0 .0);
    assert_eq!(row.before_change_id.as_deref(), Some(old_change.as_str()));
    assert_eq!(row.after_change_id.as_deref(), Some(third_change.as_str()));
    assert!((1..=32).contains(&row.before_change_prefix_len), "{row:?}");
    assert!((1..=32).contains(&row.after_change_prefix_len), "{row:?}");
    assert_eq!(w.remote_refs()["refs/heads/main"], third);
    assert_eq!(w.head_op(), outcome.new_op_id);
    assert_eq!(w.hex("main@origin"), third, "the remote bookmark follows");
}

#[test]
fn nothing_to_push_is_nothing_changed_and_writes_no_operation() {
    let mut w = world();
    let before = w.head_op();
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    assert!(outcome.nothing_changed && !outcome.recorded);
    assert!(outcome.description.is_none() && outcome.failure.is_none());
    assert_eq!(outcome.new_op_id, before);
    assert_eq!(w.head_op(), before);
}

#[test]
fn a_dry_run_plans_what_the_real_push_does() {
    let mut w = world();
    advance_main(&mut w);
    let before_refs = w.remote_refs();
    let plan = w
        .push(&GitPushArgs {
            dry_run: true,
            ..Default::default()
        })
        .expect("dry run");
    let after_plan = w.head_op();
    assert!(plan.dry_run && !plan.recorded && plan.failure.is_none());
    assert_eq!(plan.new_op_id, after_plan, "the dry run writes no operation");
    assert_eq!(w.remote_refs(), before_refs, "nothing was sent");
    let real = w.push(&GitPushArgs::default()).expect("push");
    assert_eq!(real.description, plan.description);
    let names = |o: &GitPushOutcome| {
        o.remotes[0]
            .refs
            .iter()
            .filter(|r| r.path == PushPath::Push)
            .map(|r| r.name.clone())
            .collect::<Vec<_>>()
    };
    assert_eq!(names(&real), names(&plan));
}

/// The bare push skips a bookmark whose commit has no description (warned) and pushes the rest;
/// `-b` on that bookmark refuses the whole push, and its dry run marks the row.
#[test]
fn skip_versus_abort_for_a_commit_without_description() {
    let mut w = world();
    let main = w.hex("main");
    let side = w.hex("side@origin");
    let third = w.commit(&[&main], "third.txt", "third");
    let bad = test_helpers::add_commit_with_files(&w.root, &[&side], &[("bad.txt", "x")], "");
    test_helpers::set_local_bookmark(&w.root, "main", &[&third]);
    test_helpers::set_remote_bookmark(&w.root, "side", "origin", &side, true);
    test_helpers::set_local_bookmark(&w.root, "side", &[&bad]);
    w.reopen();
    w.new_wc_on(&[&third, &bad]);

    let before = w.head_op();
    let err = w
        .push(&GitPushArgs {
            bookmarks: vec!["side".to_owned()],
            ..Default::default()
        })
        .expect_err("an explicit ref with a rejected commit refuses");
    let message = format!("Won't push commit {} since it has no description", short(&bad));
    assert!(
        matches!(&err, MutateError::PushCommitRejected { message: m, .. } if *m == message),
        "{err:?}"
    );
    // Story 9.56: the CLI's "Rejected commit: <summary>" hint (`push.rs:768-773` @ v0.46.0).
    let hints = err.hints();
    assert_eq!(hints.len(), 1, "{hints:?}");
    assert!(
        hints[0].starts_with("Rejected commit: ") && hints[0].contains(&short(&bad)[..8]),
        "{hints:?}"
    );
    assert_eq!(w.head_op(), before, "a refusal before the network writes nothing");
    let plan = w
        .push(&GitPushArgs {
            bookmarks: vec!["side".to_owned()],
            dry_run: true,
            ..Default::default()
        })
        .expect("the dry run plans");
    let failure = plan.failure.expect("the dry run carries the refusal");
    assert_eq!(
        (failure.kind, failure.message.as_str()),
        (PushFailureKind::CommitRejected, message.as_str())
    );
    assert!(failure.hint.expect("hint").starts_with("Rejected commit: "));
    let row = &plan.remotes[0].refs[0];
    assert_eq!((row.name.as_str(), row.path), ("side", PushPath::Abort));
    let rejection = row.rejection.as_ref().expect("rejection");
    assert_eq!(rejection.reasons, ["has no description"]);
    // Story 11.22: the reasons as kinds, and `bad` is not `@`.
    assert_eq!(rejection.reason_kinds, [PushRejectReason::NoDescription]);
    assert!(!rejection.working_copy);
    assert!(
        plan.description.is_none(),
        "every explicit ref aborts: nothing to describe"
    );

    // Two explicit bookmarks, only one commit undescribed: the good row is planned, the bad one
    // aborts, and the description names only the good one.
    let plan = w
        .push(&GitPushArgs {
            bookmarks: vec!["main".to_owned(), "side".to_owned()],
            dry_run: true,
            ..Default::default()
        })
        .expect("the dry run plans");
    let rows: Vec<_> = plan.remotes[0].refs.iter().map(|r| (r.name.as_str(), r.path)).collect();
    assert_eq!(rows, [("main", PushPath::Push), ("side", PushPath::Abort)]);
    let side_row = &plan.remotes[0].refs[1];
    assert_eq!(
        side_row.rejection.as_ref().map(|r| r.message.as_str()),
        Some(message.as_str())
    );
    assert_eq!(
        plan.failure.as_ref().map(|f| f.kind),
        Some(PushFailureKind::CommitRejected)
    );
    assert_eq!(
        plan.description.as_deref(),
        Some("push bookmark main to git remote origin")
    );

    w.take_and_ignore_warnings();
    let outcome = w.push(&GitPushArgs::default()).expect("the bare push skips");
    assert!(outcome.recorded && outcome.failure.is_none());
    let rows: Vec<_> = outcome.remotes[0]
        .refs
        .iter()
        .map(|r| (r.name.as_str(), r.path))
        .collect();
    assert_eq!(rows, [("main", PushPath::Push), ("side", PushPath::Skip)]);
    assert!(w.warnings().contains(&(
        WarningKind::PushCommitSkipped,
        format!("Won't push bookmark side: commit {} has no description", short(&bad))
    )));
    assert_eq!(w.remote_refs()["refs/heads/main"], third);
    assert_eq!(w.remote_refs()["refs/heads/side"], side, "the skipped ref was not sent");
}

impl World {
    fn take_and_ignore_warnings(&mut self) {
        let _ = self.repo.take_warnings();
    }
}

/// The refusal table: a conflicted local bookmark, a non-tracking remote bookmark, a new one, a
/// deleted one — warned and skipped by the modes that skip, refused for `-b`.
#[test]
fn refused_refs_carry_the_cli_message_and_hint() {
    let mut w = world();
    let main = w.hex("main");
    let side = w.hex("side@origin");
    let a = w.commit(&[&main], "a.txt", "a");
    let b = w.commit(&[&main], "b.txt", "b");
    test_helpers::set_local_bookmark(&w.root, "main", &[&a, &b]);
    test_helpers::set_local_bookmark(&w.root, "side", &[&a]);
    test_helpers::set_local_bookmark(&w.root, "fresh", &[&b]);
    w.reopen();
    w.new_wc_on(&[&a, &b]);

    let err = w
        .push(&GitPushArgs {
            bookmarks: vec!["main".to_owned()],
            ..Default::default()
        })
        .expect_err("a conflicted explicit bookmark refuses");
    assert!(
        matches!(&err, MutateError::PushRefRefused { message, .. } if message == "Bookmark main is conflicted"),
        "{err:?}"
    );
    // Story 9.56: the refusal's hint (`push.rs:1148-1153` @ v0.46.0).
    assert_eq!(
        err.hints(),
        ["Run `jj bookmark list` to inspect, and use `jj bookmark set` to fix it up."]
    );
    let plan = w
        .push(&GitPushArgs {
            all: true,
            dry_run: true,
            ..Default::default()
        })
        .expect("--all plans");
    let row = |name: &str| {
        plan.remotes[0]
            .refs
            .iter()
            .find(|r| r.name == name)
            .unwrap_or_else(|| panic!("{name}"))
            .clone()
    };
    let main_row = row("main");
    assert_eq!(main_row.path, PushPath::Skip);
    let refusal = main_row.refusal.expect("refused");
    assert_eq!(refusal.kind, PushRefusalKind::LocalConflicted);
    assert_eq!(refusal.message, "Bookmark main is conflicted");
    assert_eq!(
        refusal.hint.as_deref(),
        Some("Run `jj bookmark list` to inspect, and use `jj bookmark set` to fix it up.")
    );
    let side_row = row("side");
    assert_eq!(side_row.path, PushPath::Skip);
    assert_eq!(
        side_row.refusal.as_ref().map(|r| r.message.as_str()),
        Some("Non-tracking remote bookmark side@origin exists")
    );
    assert_eq!(
        side_row.refusal.as_ref().map(|r| r.kind),
        Some(PushRefusalKind::RemoteUntracked)
    );
    assert_eq!(
        side_row.refusal.clone().and_then(|r| r.hint).as_deref(),
        Some("Run `jj bookmark track side@origin` to import the remote bookmark.")
    );
    assert_eq!(
        side_row.explicit_refusal, side_row.refusal,
        "-b would refuse it with the same CLI text"
    );
    assert_eq!(
        main_row.explicit_refusal.map(|r| r.message).as_deref(),
        Some("Bookmark main is conflicted")
    );
    let fresh_row = row("fresh");
    assert_eq!(fresh_row.path, PushPath::Push, "--all allows new bookmarks");
    assert_eq!(fresh_row.action, Some(format!("add to {}", short(&b))));
    assert!(
        fresh_row.explicit_refusal.is_none(),
        "an untracked name may be pushed with -b"
    );

    let outcome = w.push(&GitPushArgs::default()).expect("the bare push");
    assert!(outcome.nothing_changed, "every candidate is refused");
    let fresh = outcome.remotes[0]
        .refs
        .iter()
        .find(|r| r.name == "fresh")
        .expect("fresh is in the default revset");
    assert_eq!(fresh.path, PushPath::Skip);
    let refusal = fresh.refusal.as_ref().expect("the bare push refuses a new bookmark");
    assert_eq!(refusal.kind, PushRefusalKind::NewRemote);
    assert_eq!(refusal.message, "Refusing to create new remote bookmark fresh@origin");
    assert_eq!(
        refusal.hint.as_deref(),
        Some("Run `jj bookmark track fresh@origin` and try again.")
    );
    assert!(fresh.explicit_refusal.is_none(), "and -b would push it");
    let refused = w
        .warnings()
        .into_iter()
        .filter(|(kind, _)| *kind == WarningKind::PushRefSkipped)
        .count();
    assert_eq!(refused, 3, "main, side and fresh are warned");
    let _ = side;
}

/// An untracked same-name remote bookmark is classified by ancestry against the local one: equal,
/// local ahead (reported as the forward move the push makes once tracked), remote ahead, diverged.
#[test]
fn an_untracked_remote_ref_is_classified_by_ancestry() {
    let mut w = world();
    let remote = w.hex("side@origin");
    let ahead = w.commit(&[&remote], "ahead.txt", "ahead");
    let cases = [
        (remote.clone(), PushUntracked::Equal),
        (ahead.clone(), PushUntracked::LocalAhead),
        (w.hex("side@origin-"), PushUntracked::RemoteAhead),
        (w.hex("main"), PushUntracked::Diverged),
    ];
    for (local, expected) in cases {
        test_helpers::set_local_bookmark(&w.root, "side", &[&local]);
        w.reopen();
        let row = side_row_of_all(&mut w);
        assert_eq!(row.path, PushPath::Skip, "{expected:?}");
        assert_eq!(row.untracked, Some(expected));
        // Named explicitly, the dry run's aborted row carries the same class.
        let named = w
            .push(&GitPushArgs {
                bookmarks: vec!["side".to_owned()],
                dry_run: true,
                ..Default::default()
            })
            .expect("--bookmark plans");
        let named = &named.remotes[0].refs[0];
        assert_eq!(
            (named.name.as_str(), named.path, named.untracked),
            ("side", PushPath::Abort, Some(expected))
        );
        if expected == PushUntracked::LocalAhead {
            assert_eq!(row.before.as_deref(), Some(remote.as_str()));
            assert_eq!(row.after.as_deref(), Some(ahead.as_str()));
            assert_eq!(
                row.action,
                Some(format!("move forward from {} to {}", short(&remote), short(&ahead)))
            );
            assert_eq!(row.action_kind, Some(PushActionKind::Forward));
        } else {
            assert!(
                row.before.is_none() && row.after.is_none() && row.action.is_none() && row.action_kind.is_none(),
                "{row:?}"
            );
        }
    }
}

/// The `side` row of an `--all` dry run, refused as an untracked remote bookmark.
fn side_row_of_all(w: &mut World) -> PushRef {
    let plan = w
        .push(&GitPushArgs {
            all: true,
            dry_run: true,
            ..Default::default()
        })
        .expect("--all plans");
    let row = plan.remotes[0]
        .refs
        .iter()
        .find(|r| r.name == "side")
        .expect("side is a candidate of --all")
        .clone();
    assert_eq!(
        row.refusal.as_ref().map(|r| r.kind),
        Some(PushRefusalKind::RemoteUntracked)
    );
    row
}

/// `-b side --dry-run` that tracks `side@origin` first.
fn side_preview() -> GitPushArgs {
    GitPushArgs {
        bookmarks: vec!["side".to_owned()],
        dry_run: true,
        track_bookmarks: vec!["side@origin".to_owned()],
        ..Default::default()
    }
}

/// The track preview: a dry run tracks its `track_bookmarks` symbols in the planning transaction,
/// so the plan is that of `jj bookmark track` followed by the push — classification, commit checks
/// and sign plan included — and writes nothing.
#[test]
fn a_dry_run_plans_the_push_after_its_track_preview() {
    let mut w = world();
    let remote = w.hex("side@origin");
    let ahead = w.commit(&[&remote], "ahead.txt", "ahead");
    let bad = test_helpers::add_commit_with_files(&w.root, &[&remote], &[("bad.txt", "x")], "");
    let preview = side_preview();
    let untracked_side = |w: &mut World| {
        let plan = w
            .push(&GitPushArgs {
                bookmarks: vec!["side".to_owned()],
                dry_run: true,
                ..Default::default()
            })
            .expect("--bookmark plans");
        let row = plan.remotes[0].refs[0].clone();
        row.refusal.map(|r| r.kind)
    };

    // Local ahead: the row is the forward move, and nothing is written or tracked.
    test_helpers::set_local_bookmark(&w.root, "side", &[&ahead]);
    w.reopen();
    let (before_op, before_refs) = (w.head_op(), w.remote_refs());
    let plan = w.push(&preview).expect("the preview plans");
    assert!(plan.failure.is_none(), "{:?}", plan.failure);
    let row = &plan.remotes[0].refs[0];
    assert_eq!((row.name.as_str(), row.path), ("side", PushPath::Push));
    assert_eq!(row.before.as_deref(), Some(remote.as_str()));
    assert_eq!(row.after.as_deref(), Some(ahead.as_str()));
    assert_eq!(w.head_op(), before_op, "the preview writes no operation");
    assert_eq!(w.remote_refs(), before_refs, "nothing was sent");
    assert_eq!(
        untracked_side(&mut w),
        Some(PushRefusalKind::RemoteUntracked),
        "side@origin is still untracked"
    );

    // Equal: tracking leaves nothing to push.
    test_helpers::set_local_bookmark(&w.root, "side", &[&remote]);
    w.reopen();
    let plan = w.push(&preview).expect("the preview plans");
    assert!(!plan.nothing_changed && plan.description.is_none(), "{plan:?}");
    assert_eq!(
        plan.remotes[0].already_matches,
        [PushRefName {
            kind: PushRefKind::Bookmark,
            name: "side".to_owned()
        }]
    );

    // An undescribed commit on the to-track row fails the check, as the real push would.
    test_helpers::set_local_bookmark(&w.root, "side", &[&bad]);
    w.reopen();
    let plan = w.push(&preview).expect("the preview plans");
    let failure = plan.failure.expect("the commit is rejected");
    assert_eq!(failure.kind, PushFailureKind::CommitRejected);
    assert_eq!(
        failure.message,
        format!("Won't push commit {} since it has no description", short(&bad))
    );

    // Sign-on-push: the to-track row's commit is in the sign plan.
    w.add_repo_config(SIGN_ON_PUSH);
    test_helpers::set_local_bookmark(&w.root, "side", &[&ahead]);
    w.reopen();
    let plan = w.push(&preview).expect("the preview plans");
    let sign_plan = plan.sign_plan.expect("planned");
    let signed: Vec<&str> = sign_plan.to_sign.iter().map(|c| c.commit_id.as_str()).collect();
    assert_eq!(signed, [ahead.as_str()]);
}

/// The preview plans what a real track followed by a plain dry run plans, and leaves an already
/// tracked or absent remote ref alone: such a preview plans exactly like no preview.
#[test]
fn a_track_preview_plans_like_a_real_track_first() {
    let mut w = world();
    advance_main(&mut w);
    let main_args = GitPushArgs {
        bookmarks: vec!["main".to_owned()],
        dry_run: true,
        ..Default::default()
    };
    let without = w.push(&main_args).expect("the dry run plans");
    let with = w
        .push(&GitPushArgs {
            track_bookmarks: vec!["main@origin".to_owned(), "nope@origin".to_owned()],
            ..main_args.clone()
        })
        .expect("the preview plans");
    assert_eq!(with, without);

    let remote = w.hex("side@origin");
    let ahead = w.commit(&[&remote], "ahead.txt", "ahead");
    test_helpers::set_local_bookmark(&w.root, "side", &[&ahead]);
    w.reopen();
    let row_of = |outcome: &GitPushOutcome| {
        let row = &outcome.remotes[0].refs[0];
        (row.name.clone(), row.path, row.before.clone(), row.after.clone())
    };
    let preview = row_of(&w.push(&side_preview()).expect("the preview plans"));
    w.repo
        .bookmark_track(&["side@origin".to_owned()], &[])
        .expect("track side@origin");
    let tracked = row_of(
        &w.push(&GitPushArgs {
            track_bookmarks: Vec::new(),
            ..side_preview()
        })
        .expect("the dry run plans"),
    );
    assert_eq!(preview, tracked);
    assert_eq!(preview, ("side".to_owned(), PushPath::Push, Some(remote), Some(ahead)));
}

/// A bookmark and a tag that track `origin` and do not exist on `up` yet: jj refuses to create them
/// there by name. The preview tracks them on `up` as a real track does, so both plan the same push;
/// without a local ref or a remote view there is nothing to track, as for the real one.
#[test]
fn a_track_preview_of_a_ref_new_on_a_second_remote_plans_like_a_real_track_first() {
    let mut w = world();
    add_second_remote(&mut w);
    let old = w.hex("main@origin");
    let fresh = w.commit(&[&old], "fresh.txt", "fresh");
    test_helpers::set_local_bookmark(&w.root, "beta", &[&fresh]);
    test_helpers::set_remote_bookmark(&w.root, "beta", "origin", &old, true);
    test_helpers::set_tag(&w.root, "v2", &[&fresh]);
    test_helpers::set_remote_tag(&w.root, "v2", "origin", &old, true);
    w.reopen();
    let by_name = GitPushArgs {
        remotes: Some(vec!["origin".to_owned(), "up".to_owned()]),
        bookmarks: vec!["beta".to_owned()],
        tags: vec!["v2".to_owned()],
        dry_run: true,
        ..Default::default()
    };
    let refusals = |outcome: &GitPushOutcome| {
        let on_up = outcome.remotes[1].refs.iter();
        on_up
            .map(|row| (row.name.clone(), row.path, row.refusal.as_ref().map(|r| r.kind)))
            .collect::<Vec<_>>()
    };
    let refused = w.push(&by_name).expect("the dry run plans");
    let new_remote = Some(PushRefusalKind::NewRemote);
    assert_eq!(
        refusals(&refused),
        [
            ("beta".to_owned(), PushPath::Abort, new_remote),
            ("v2".to_owned(), PushPath::Abort, new_remote),
        ]
    );

    let preview = w
        .push(&GitPushArgs {
            track_bookmarks: vec!["beta@up".to_owned(), "gone@up".to_owned(), "beta@nowhere".to_owned()],
            track_tags: vec!["v2@up".to_owned(), "gone@up".to_owned(), "v2@nowhere".to_owned()],
            ..by_name.clone()
        })
        .expect("the preview plans");
    w.repo.bookmark_track(&["beta@up".to_owned()], &[]).expect("track beta");
    w.repo.tag_track(&["v2@up".to_owned()], &[]).expect("track v2");
    let tracked = w.push(&by_name).expect("the dry run plans");
    assert_eq!(preview.remotes, tracked.remotes);
    assert_eq!((&preview.failure, &preview.description), (&None, &tracked.description));
    assert_eq!(
        refusals(&preview),
        [
            ("beta".to_owned(), PushPath::Push, None),
            ("v2".to_owned(), PushPath::Push, None),
        ]
    );
}

/// The track preview of a tag: an untracked equal remote tag already matches once tracked.
#[test]
fn a_tag_track_preview_tracks_the_remote_tag_first() {
    let mut w = world();
    let remote = w.hex("side@origin");
    test_helpers::set_tag(&w.root, "v2", &[&remote]);
    test_helpers::set_remote_tag(&w.root, "v2", "origin", &remote, false);
    w.reopen();
    let plan = w
        .push(&GitPushArgs {
            tags: vec!["v2".to_owned()],
            dry_run: true,
            track_tags: vec!["v2@origin".to_owned()],
            ..Default::default()
        })
        .expect("the preview plans");
    assert_eq!(
        plan.remotes[0].already_matches,
        [PushRefName {
            kind: PushRefKind::Tag,
            name: "v2".to_owned()
        }]
    );
}

/// The track preview without `--dry-run`, with a bulk flag, naming a pattern or a malformed symbol
/// is refused before the snapshot.
#[test]
fn a_track_preview_outside_a_named_dry_run_is_refused() {
    let mut w = world();
    let preview = side_preview();
    for args in [
        GitPushArgs {
            dry_run: false,
            ..preview.clone()
        },
        GitPushArgs {
            bookmarks: Vec::new(),
            all: true,
            ..preview.clone()
        },
        GitPushArgs {
            track_bookmarks: vec!["glob:side*".to_owned()],
            ..preview.clone()
        },
        GitPushArgs {
            track_bookmarks: vec!["side".to_owned()],
            ..preview.clone()
        },
        GitPushArgs {
            track_tags: vec!["v2@".to_owned()],
            ..preview.clone()
        },
    ] {
        let err = w.push(&args).expect_err("refused");
        assert!(matches!(err, MutateError::InvalidInput { .. }), "{args:?}: {err:?}");
    }
}

/// A conflicted untracked remote ref has no single commit to compare: no ancestry class. Once
/// tracked, the push refuses the local bookmark as conflicted (the Push sheet's stand-in
/// `ralphUnclassified` in `app/test/helpers/push_answers.dart` follows both plans).
#[test]
fn a_conflicted_untracked_remote_ref_has_no_class() {
    let mut w = world();
    let remote = w.hex("side@origin");
    let ahead = w.commit(&[&remote], "ahead.txt", "ahead");
    let main = w.hex("main");
    test_helpers::set_local_bookmark(&w.root, "side", &[&ahead]);
    let workspace = test_helpers::load_workspace(
        &test_helpers::test_settings(),
        &w.root,
        &jj_lib::default_backend_factories::default_backend_factories(),
        &jj_lib::default_backend_factories::default_working_copy_factories(),
    )
    .expect("load the workspace");
    let base = pollster::block_on(workspace.load_at_head()).expect("head");
    let id = |hex: &str| jj_lib::backend::CommitId::try_from_hex(hex).expect("hex");
    let mut tx = base.start_transaction();
    tx.repo_mut().set_remote_bookmark(
        jj_lib::ref_name::RemoteRefSymbol {
            name: "side".as_ref(),
            remote: "origin".as_ref(),
        },
        jj_lib::op_store::RemoteRef {
            target: jj_lib::op_store::RefTarget::from_legacy_form([id(&remote)], [id(&ahead), id(&main)]),
            state: jj_lib::op_store::RemoteRefState::New,
        },
    );
    pollster::block_on(tx.commit("test: conflicted untracked remote")).expect("commit");
    w.reopen();
    assert_eq!(side_row_of_all(&mut w).untracked, None);

    // Tracking merges the conflicted remote target into the local bookmark, so the local bookmark
    // is the conflicted one: jj checks the local target before the remote one.
    w.repo.bookmark_track(&["side@origin".to_owned()], &[]).expect("track");
    let plan = w
        .push(&GitPushArgs {
            all: true,
            dry_run: true,
            ..Default::default()
        })
        .expect("--all plans");
    let row = plan.remotes[0]
        .refs
        .iter()
        .find(|r| r.name == "side")
        .expect("side is a candidate of --all");
    assert_eq!((row.path, row.action.as_deref()), (PushPath::Skip, None));
    let refusal = row.refusal.as_ref().expect("refused");
    assert_eq!(refusal.kind, PushRefusalKind::LocalConflicted);
    assert_eq!(refusal.message, "Bookmark side is conflicted");
    assert_eq!(
        refusal.hint.as_deref(),
        Some("Run `jj bookmark list` to inspect, and use `jj bookmark set` to fix it up.")
    );
}

/// `--tracked` without `--deleted` refuses a deleted bookmark; `--deleted` deletes it on the
/// remote.
#[test]
fn deleted_bookmarks_need_the_deleted_flag() {
    let mut w = world();
    let side = w.hex("side@origin");
    test_helpers::set_remote_bookmark(&w.root, "side", "origin", &side, true);
    w.reopen();
    let plan = w
        .push(&GitPushArgs {
            tracked: true,
            dry_run: true,
            ..Default::default()
        })
        .expect("--tracked plans");
    let row = &plan.remotes[0].refs[0];
    assert_eq!((row.name.as_str(), row.path), ("side", PushPath::Skip));
    let refusal = row.refusal.as_ref().expect("refused");
    assert_eq!(refusal.kind, PushRefusalKind::Deleted);
    assert_eq!(refusal.message, "Refusing to push deleted bookmark side");
    assert_eq!(
        refusal.hint.as_deref(),
        Some("Push deleted bookmarks with --deleted or forget the bookmark to suppress this warning.")
    );
    assert_eq!(row.action, Some(format!("delete from {}", short(&side))));
    assert_eq!(row.action_kind, Some(PushActionKind::Delete));
    assert!(
        !plan.nothing_changed && plan.description.is_none(),
        "nothing left to push"
    );

    let outcome = w
        .push(&GitPushArgs {
            deleted: true,
            ..Default::default()
        })
        .expect("--deleted pushes");
    assert!(outcome.recorded);
    assert_eq!(
        outcome.description.as_deref(),
        Some("push all deleted bookmarks/tags to git remote origin")
    );
    assert!(!w.remote_refs().contains_key("refs/heads/side"));
}

/// A tracked bookmark moved back to an ancestor of its remote commit reads as a backward move, one
/// moved onto another branch as a sideways move, a bookmark the remote lacks as an add: jj's words
/// and their kind.
#[test]
fn add_backward_and_sideways_moves_carry_their_kind() {
    let mut w = world();
    let remote = w.hex("main@origin");
    let first = w.hex("main@origin-");
    let side = w.hex("side@origin");
    test_helpers::set_local_bookmark(&w.root, "fresh", &[&first]);
    for (name, target, action, kind) in [
        (
            "fresh",
            first.clone(),
            format!("add to {}", short(&first)),
            PushActionKind::Add,
        ),
        (
            "main",
            first.clone(),
            format!("move backward from {} to {}", short(&remote), short(&first)),
            PushActionKind::Backward,
        ),
        (
            "main",
            side.clone(),
            format!("move sideways from {} to {}", short(&remote), short(&side)),
            PushActionKind::Sideways,
        ),
    ] {
        if name == "main" {
            test_helpers::set_local_bookmark(&w.root, "main", &[&target]);
        }
        w.reopen();
        let plan = w
            .push(&GitPushArgs {
                bookmarks: vec![name.to_owned()],
                dry_run: true,
                ..Default::default()
            })
            .expect("--bookmark plans");
        let row = &plan.remotes[0].refs[0];
        assert_eq!((row.name.as_str(), row.path), (name, PushPath::Push), "{row:?}");
        assert_eq!(row.action, Some(action));
        assert_eq!(row.action_kind, Some(kind));
    }
}

/// A row and the sign plan carry the offset `jj log` prints after a divergent change's id, and none
/// for a change with one visible commit.
#[test]
fn a_row_and_the_sign_plan_carry_the_offset_of_a_divergent_commit() {
    let mut w = world();
    w.add_repo_config(SIGN_ON_PUSH);
    let third = advance_main(&mut w);
    let _twin = test_helpers::add_divergent_twin(&w.root, &third, "twin");
    w.reopen();
    let mut look = (0, None);
    let flow = w.repo.eval_revset(&third, |change| {
        look = (change.change_prefix_len, change.change_offset);
        ControlFlow::Continue(())
    });
    assert!(flow.expect("revset").is_continue());
    assert!(look.0 > 0 && look.1.is_some(), "{look:?}");

    let plan = w
        .push(&GitPushArgs {
            bookmarks: vec!["main".to_owned()],
            dry_run: true,
            ..Default::default()
        })
        .expect("plans");
    let row = &plan.remotes[0].refs[0];
    assert_eq!((row.after_change_prefix_len, row.after_change_offset), look);
    assert!(row.before_change_id.is_some());
    assert_eq!(row.before_change_offset, None);
    let to_sign = plan.sign_plan.expect("planned").to_sign;
    assert_eq!(to_sign[0].commit_id, third);
    assert_eq!((to_sign[0].change_prefix_len, to_sign[0].change_offset), look);
}

/// A pushed commit rewritten since: the row moves the bookmark off a hidden commit, whose `/n` tells
/// it from the visible one of the same change.
#[test]
fn a_row_carries_the_offset_of_the_hidden_commit_it_moves_off() {
    let mut w = world();
    let pushed = w.hex("main@origin");
    let rewritten = test_helpers::describe_commit(&w.root, &pushed, "reworded");
    w.reopen();
    let plan = w
        .push(&GitPushArgs {
            bookmarks: vec!["main".to_owned()],
            dry_run: true,
            ..Default::default()
        })
        .expect("plans");
    let row = &plan.remotes[0].refs[0];
    assert_eq!(
        (row.before.as_deref(), row.after.as_deref()),
        (Some(pushed.as_str()), Some(rewritten.as_str()))
    );
    assert_eq!(row.before_change_id, row.after_change_id);
    assert_eq!((row.before_change_offset, row.after_change_offset), (Some(1), None));
}

/// A `--named` revision resolving to several commits: `resolve_single_rev`'s refusal with its
/// summary hint (`revset_util.rs:303-331` @ v0.46.0), one line per commit.
#[test]
fn named_with_several_commits_lists_them_in_the_hint() {
    let mut w = world();
    let err = w
        .push(&GitPushArgs {
            named: vec!["many=@- | @".to_owned()],
            ..Default::default()
        })
        .expect_err("a --named set of several refuses");
    assert!(
        matches!(&err, MutateError::RevsetResolutionError { reason, .. }
            if reason == "Revset `@- | @` resolved to more than one revision"),
        "{err:?}"
    );
    let hints = err.hints();
    let [hint] = hints.as_slice() else {
        unreachable!("one hint: {err:?}")
    };
    let lines: Vec<&str> = hint.lines().collect();
    assert_eq!(lines[0], "The revset `@- | @` resolved to these revisions:");
    assert_eq!(lines.len(), 3, "{hint}");
}

/// `-c @-` creates `push-<12 change hex>`, pushes and tracks it; `--named` names it.
#[test]
fn change_and_named_create_their_bookmarks() {
    let mut w = world();
    let main = w.hex("main");
    let third = w.commit(&[&main], "third.txt", "third");
    w.reopen();
    w.new_wc_on(&[&third]);
    let (change, _) = w.change(&third);
    let name = format!("push-{}", &change.0[..12]);
    let outcome = w
        .push(&GitPushArgs {
            changes: vec!["@-".to_owned()],
            ..Default::default()
        })
        .expect("-c pushes");
    assert_eq!(outcome.created_bookmarks.len(), 1);
    assert_eq!(outcome.created_bookmarks[0].name, name);
    assert_eq!(
        outcome.description,
        Some(format!("push bookmark {name} to git remote origin"))
    );
    assert_eq!(w.remote_refs()[&format!("refs/heads/{name}")], third);

    let again = w
        .push(&GitPushArgs {
            changes: vec!["@-".to_owned()],
            ..Default::default()
        })
        .expect("the existing bookmark at that commit is allowed");
    assert!(again.nothing_changed);
    assert!(again.created_bookmarks.is_empty());

    let outcome = w
        .push(&GitPushArgs {
            named: vec!["feat=@-".to_owned()],
            ..Default::default()
        })
        .expect("--named pushes");
    assert_eq!(
        outcome.description.as_deref(),
        Some("push bookmark feat to git remote origin")
    );
    assert_eq!(w.remote_refs()["refs/heads/feat"], third);
    for (argument, expected) in [
        (
            "nope",
            "Argument 'nope' must include '=' and have the form NAME=REVISION",
        ),
        (
            "=@",
            "Argument '=@' must have the form NAME=REVISION, with both NAME and REVISION non-empty",
        ),
    ] {
        let err = w
            .push(&GitPushArgs {
                named: vec![argument.to_owned()],
                ..Default::default()
            })
            .expect_err("a malformed --named refuses");
        assert!(
            matches!(&err, MutateError::InvalidInput { reason, .. } if reason == expected),
            "{err:?}"
        );
        // Story 9.56: `parse_named_bookmark`'s hint (`push.rs:1278-1297` @ v0.46.0).
        assert_eq!(err.hints(), ["For example, `--named myfeature=@` is valid syntax"]);
    }
    let err = w
        .push(&GitPushArgs {
            named: vec!["feat=@-".to_owned()],
            ..Default::default()
        })
        .expect_err("an existing name refuses");
    assert!(
        matches!(&err, MutateError::BookmarkExists { name, .. } if name == "feat"),
        "{err:?}"
    );
    // Story 9.56: `ensure_new_bookmark_name`'s hint (`push.rs:1260-1262` @ v0.46.0).
    assert_eq!(
        err.hints(),
        ["Use 'jj bookmark move' to move it, and 'jj git push -b feat' to push it"]
    );

    // Deleted locally while `feat@origin` stays tracked: the tracked-remote refusal and its hint
    // (`push.rs:1264-1272` @ v0.46.0).
    w.repo
        .bookmark_delete(&["feat".to_owned()])
        .expect("delete the local bookmark");
    let err = w
        .push(&GitPushArgs {
            named: vec!["feat=@-".to_owned()],
            ..Default::default()
        })
        .expect_err("a tracked remote bookmark refuses");
    assert!(
        matches!(&err, MutateError::BookmarkTrackedRemoteExists { name } if name == "feat"),
        "{err:?}"
    );
    assert_eq!(
        err.hints(),
        ["Use `jj bookmark set` to recreate the local bookmark. Run `jj bookmark untrack feat` to disassociate them."]
    );
}

/// The remotes: an unmatched `--remote` name warns, no match at all refuses, the only remote not
/// named `origin` gets the CLI's hint.
#[test]
fn remotes_resolve_like_the_cli() {
    let mut w = world();
    advance_main(&mut w);
    let err = w
        .push(&GitPushArgs {
            remotes: Some(vec!["nope".to_owned()]),
            ..Default::default()
        })
        .expect_err("no matching remote");
    assert!(
        matches!(&err, MutateError::InvalidInput { reason, .. } if reason == "No git remotes to push to"),
        "{err:?}"
    );
    assert!(w.warnings().contains(&(
        WarningKind::PushRemotesUnmatched,
        "No matching remotes for names: nope".to_owned()
    )));
    let outcome = w
        .push(&GitPushArgs {
            remotes: Some(vec!["nope".to_owned(), "origin".to_owned()]),
            dry_run: true,
            ..Default::default()
        })
        .expect("origin matches");
    assert_eq!(outcome.remotes.len(), 1);
    assert!(w
        .warnings()
        .iter()
        .any(|(kind, _)| *kind == WarningKind::PushRemotesUnmatched));

    let err = w
        .push(&GitPushArgs {
            all: true,
            bookmarks: vec!["main".to_owned()],
            ..Default::default()
        })
        .expect_err("conflicting flags");
    assert!(matches!(err, MutateError::InvalidInput { .. }), "{err:?}");
}

/// A remote moved under us: the lease fails, nothing is exported, nothing recorded, and the
/// CLI's "Failed to push some bookmarks".
#[test]
fn a_lease_failure_records_nothing() {
    let mut w = world();
    advance_main(&mut w);
    let other = TempDir::new().unwrap();
    git(
        &["clone", &w.bare.to_string_lossy(), &other.path().to_string_lossy()],
        other.path().parent().unwrap(),
    );
    git(&["config", "user.email", "x@zanshin.test"], other.path());
    git(&["config", "user.name", "X"], other.path());
    fs::write(other.path().join("moved.txt"), "moved").unwrap();
    git(&["add", "."], other.path());
    git(&["commit", "-m", "moved"], other.path());
    git(&["push", "origin", "main"], other.path());

    let before = w.head_op();
    let outcome = w.push(&GitPushArgs::default()).expect("the outcome is data");
    assert!(!outcome.recorded);
    let failure = outcome.failure.expect("failed");
    assert_eq!(
        (failure.kind, failure.message.as_str()),
        (PushFailureKind::SomeRefsFailed, "Failed to push some bookmarks")
    );
    assert_eq!(outcome.remotes[0].refs[0].status, Some(PushRefStatus::LeaseRejected));
    assert!(outcome
        .hints
        .iter()
        .any(|hint| hint.starts_with("Try fetching from the remote")));
    assert!(w
        .warnings()
        .iter()
        .any(|(kind, _)| *kind == WarningKind::PushRefsMovedOnRemote));
    assert_eq!(w.head_op(), before);
}

/// Two remotes, the second unreachable: the first is pushed and finished, the second reports the
/// git error, nothing is recorded.
#[test]
fn a_second_unreachable_remote_stops_the_push() {
    let mut w = world();
    let third = advance_main(&mut w);
    let missing = w.bare.with_file_name("missing.git");
    w.repo
        .git_remote_add("zz", &missing.to_string_lossy(), None)
        .expect("add a remote");
    let old = w.hex("main@origin");
    test_helpers::set_remote_bookmark(&w.root, "main", "zz", &old, true);
    w.reopen();
    let before = w.head_op();
    let outcome = w
        .push(&GitPushArgs {
            remotes: Some(vec!["origin".to_owned(), "zz".to_owned()]),
            ..Default::default()
        })
        .expect("the outcome is data");
    assert!(!outcome.recorded);
    assert_eq!(
        outcome.failure.as_ref().map(|f| f.kind),
        Some(PushFailureKind::PushError)
    );
    assert!(outcome.remotes[0].finished);
    assert_eq!(outcome.remotes[0].refs[0].status, Some(PushRefStatus::Pushed));
    assert!(!outcome.remotes[1].finished && outcome.remotes[1].error.is_some());
    assert_eq!(
        w.remote_refs()["refs/heads/main"],
        third,
        "the first remote has the ref"
    );
    assert_eq!(w.head_op(), before, "nothing recorded");
    assert_eq!(
        outcome.description.as_deref(),
        Some("push bookmark main to git remotes origin, zz")
    );
}

/// A remote whose `pre-receive` hook declines: the remote's rejection with its hint.
#[test]
fn a_remote_rejection_is_reported_per_ref() {
    let mut w = world();
    advance_main(&mut w);
    let hook = w.bare.join("hooks").join("pre-receive");
    fs::write(&hook, "#!/bin/sh\nexit 1\n").unwrap();
    let mut permissions = fs::metadata(&hook).unwrap().permissions();
    std::os::unix::fs::PermissionsExt::set_mode(&mut permissions, 0o755);
    fs::set_permissions(&hook, permissions).unwrap();
    let outcome = w.push(&GitPushArgs::default()).expect("the outcome is data");
    assert_eq!(outcome.remotes[0].refs[0].status, Some(PushRefStatus::RemoteRejected));
    assert_eq!(outcome.failure.map(|f| f.kind), Some(PushFailureKind::SomeRefsFailed));
    assert!(outcome
        .hints
        .contains(&"Try checking if you have permission to push to all the bookmarks.".to_owned()));
    assert!(w
        .warnings()
        .iter()
        .any(|(kind, _)| *kind == WarningKind::PushRemoteRejected));
}

/// Tags: a tag in the bare push's revset is new on the remote and refused; `-t` pushes it.
#[test]
fn tags_are_planned_and_pushed() {
    let mut w = world();
    let third = advance_main(&mut w);
    test_helpers::set_tag(&w.root, "v2", &[&third]);
    w.reopen();
    let plan = w
        .push(&GitPushArgs {
            dry_run: true,
            ..Default::default()
        })
        .expect("plan");
    let tag = plan.remotes[0]
        .refs
        .iter()
        .find(|r| r.kind == PushRefKind::Tag)
        .expect("the tag is a candidate");
    assert_eq!(tag.path, PushPath::Skip);
    assert_eq!(
        tag.refusal.as_ref().map(|r| r.message.as_str()),
        Some("Refusing to create new remote tag v2@origin")
    );
    let outcome = w
        .push(&GitPushArgs {
            tags: vec!["v2".to_owned()],
            ..Default::default()
        })
        .expect("-t pushes");
    assert_eq!(outcome.description.as_deref(), Some("push tag v2 to git remote origin"));
    assert_eq!(w.remote_refs()["refs/tags/v2"], third);
}

/// `-r` with a revision no ref points to warns; an unmatched exact `-b` warns.
#[test]
fn explicit_targets_that_match_nothing_warn() {
    let mut w = world();
    let outcome = w
        .push(&GitPushArgs {
            revisions: vec!["root()".to_owned()],
            bookmarks: vec!["nope".to_owned()],
            ..Default::default()
        })
        .expect("nothing to push");
    assert!(outcome.nothing_changed);
    let kinds: Vec<WarningKind> = w.warnings().into_iter().map(|(kind, _)| kind).collect();
    assert!(kinds.contains(&WarningKind::PushBookmarksUnmatched));
    assert!(kinds.contains(&WarningKind::PushRevisionsEmpty));
}

/// A customised `templates.git_push_bookmark` names the `-c` bookmark (Story 9.51): the dry run
/// plans it under the rendered name, and the push creates and pushes that bookmark.
#[test]
fn a_customised_push_bookmark_template_names_the_change_bookmark() {
    let mut w = world();
    w.add_repo_config("[templates]\ngit_push_bookmark = '\"mine-\" ++ change_id.short()'\n");
    let (change, commit) = w.change("@-");
    let name = format!("mine-{}", &change.0[..12]);
    let args = GitPushArgs {
        changes: vec!["@-".to_owned()],
        ..Default::default()
    };
    let plan = w
        .push(&GitPushArgs {
            dry_run: true,
            ..args.clone()
        })
        .expect("dry run");
    assert_eq!(plan.created_bookmarks.len(), 1);
    assert_eq!(plan.created_bookmarks[0].name, name);
    let outcome = w.push(&args).expect("push");
    assert_eq!(outcome.created_bookmarks[0].name, name);
    assert_eq!(w.remote_refs()[&format!("refs/heads/{name}")], commit);
}

/// A `templates.git_push_bookmark` that renders nothing refuses `-c` with the CLI's text, before
/// anything is written (Story 9.51).
#[test]
fn an_empty_push_bookmark_name_refuses() {
    let mut w = world();
    w.add_repo_config("[templates]\ngit_push_bookmark = '\"\"'\n");
    let before = w.head_op();
    let err = w
        .push(&GitPushArgs {
            changes: vec!["@-".to_owned()],
            ..Default::default()
        })
        .expect_err("refused");
    assert!(
        matches!(&err, MutateError::Config { reason, .. } if reason == "Empty bookmark name generated"),
        "{err:?}"
    );
    assert_eq!(w.head_op(), before);
}

/// The `test` signing backend and a sign-on-push revset — what the deprecated
/// `git.sign-on-push = true` migrates to.
const SIGN_ON_PUSH: &str = "[revsets]\ngit-sign-on-push = \"~signed() & mine()\"\n\n[signing]\nbackend = \"test\"\n";

impl World {
    /// Whether the one commit `revset` names is signed.
    fn is_signed(&mut self, revset: &str) -> bool {
        let mut signed = false;
        let _ = self
            .repo
            .eval_revset(revset, |change| {
                signed = change.is_signed;
                ControlFlow::Break(())
            })
            .expect("revset");
        signed
    }

    /// The newest `n` operation descriptions, newest first.
    fn op_descriptions(&mut self, n: usize) -> Vec<String> {
        self.repo
            .op_log(Some(n))
            .expect("op log")
            .into_iter()
            .map(|op| op.description)
            .collect()
    }
}

/// Sign-on-push with jj-lib's `test` signing backend (the CLI's own test signer): the commits to
/// push are signed before the push, in an operation of their own (`push.rs:583-608` @ v0.47.0),
/// and the counts reported.
#[test]
fn sign_on_push_signs_the_commits_to_push() {
    let mut w = world();
    w.add_repo_config(SIGN_ON_PUSH);
    let third = advance_main(&mut w);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    let signing = outcome.signing.expect("signed");
    assert_eq!(signing.updated_signatures, 1);
    assert_eq!(signing.rebased_descendants, 1, "@ is rebased onto the signed commit");
    let pushed = w.remote_refs()["refs/heads/main"].clone();
    assert_ne!(pushed, third, "the signed commit is pushed");
    assert!(w.is_signed(&pushed));
    assert_eq!(
        w.op_descriptions(2),
        ["push bookmark main to git remote origin", "sign commits before push"]
    );
    assert_eq!(outcome.new_op_id, w.head_op());
}

/// The default `revsets.git-sign-on-push` is `none()`: with a signing backend configured, the
/// real push still signs nothing and writes only the push's operation.
#[test]
fn the_default_sign_on_push_revset_signs_nothing() {
    let mut w = world();
    w.add_repo_config("[signing]\nbackend = \"test\"\n");
    let third = advance_main(&mut w);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    assert_eq!(outcome.signing, None);
    assert_eq!(w.remote_refs()["refs/heads/main"], third, "pushed as it was");
    assert!(!w.is_signed(&third));
    assert_eq!(w.op_descriptions(1), ["push bookmark main to git remote origin"]);
}

/// The push signs exactly the commits to push that `revsets.git-sign-on-push` names — here by
/// bookmark — and re-signs them (`SignBehavior::Force`, `push.rs:1016` @ v0.47.1).
#[test]
fn a_sign_on_push_revset_signs_the_commits_it_names() {
    let mut w = world();
    w.add_repo_config("[revsets]\ngit-sign-on-push = \"main\"\n\n[signing]\nbackend = \"test\"\n");
    let main = w.hex("main");
    let third = w.commit(&[&main], "third.txt", "third");
    let fourth = w.commit(&[&third], "fourth.txt", "fourth");
    test_helpers::set_local_bookmark(&w.root, "main", &[&fourth]);
    w.reopen();
    w.new_wc_on(&[&fourth]);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    let signing = outcome.signing.expect("signed");
    assert_eq!(signing.updated_signatures, 1, "only the commit main names");
    assert_eq!(signing.rebased_descendants, 1, "@ is rebased onto it");
    let pushed = w.remote_refs()["refs/heads/main"].clone();
    assert!(w.is_signed(&pushed));
    assert!(!w.is_signed(&format!("{pushed}-")), "its parent is not named");
}

/// A deprecated `git.sign-on-push` is migrated as the CLI migrates it: `true` becomes
/// `revsets.git-sign-on-push = "~signed() & mine()"` (and warns), `false` becomes `none()`.
#[test]
fn a_deprecated_git_sign_on_push_is_migrated() {
    for (value, signs) in [(true, true), (false, false)] {
        let mut w = world();
        w.add_repo_config(&format!(
            "[git]\nsign-on-push = {value}\n\n[signing]\nbackend = \"test\"\n"
        ));
        advance_main(&mut w);
        let outcome = w.push(&GitPushArgs::default()).expect("push");
        assert_eq!(outcome.signing.is_some(), signs, "sign-on-push = {value}");
        let target = if value { "\"~signed() & mine()\"" } else { "\"none()\"" };
        let deprecated = w
            .warnings()
            .into_iter()
            .find(|(kind, _)| *kind == WarningKind::ConfigDeprecated)
            .map(|(_, message)| message)
            .expect("warned");
        assert!(
            deprecated.contains("git.sign-on-push") && deprecated.contains(target),
            "{deprecated}"
        );
    }
}

/// A `revsets.git-sign-on-push` that does not parse refuses the real push before the network,
/// as the CLI's `parse_revset` does; one that is not a string is a config error.
#[test]
fn a_malformed_sign_on_push_revset_refuses_the_push() {
    for (toml, parse_error) in [("git-sign-on-push = \"(\"", true), ("git-sign-on-push = 1", false)] {
        let mut w = world();
        w.add_repo_config(&format!("[revsets]\n{toml}\n"));
        let third = advance_main(&mut w);
        let err = w.push(&GitPushArgs::default()).expect_err("refused");
        if parse_error {
            assert!(matches!(err, MutateError::RevsetParseError { .. }), "{err:?}");
        } else {
            assert!(matches!(err, MutateError::Config { .. }), "{err:?}");
        }
        assert_ne!(w.remote_refs()["refs/heads/main"], third, "nothing pushed");
    }
}

/// Story 11.30: the dry run names the commit sign-on-push would sign — through the one function
/// the real push signs from — and the real push afterwards signs exactly it.
#[test]
fn the_dry_run_plans_what_sign_on_push_signs() {
    let mut w = world();
    w.add_repo_config(SIGN_ON_PUSH);
    let third = advance_main(&mut w);
    let (change, _) = w.change(&third);
    let before = w.head_op();
    let dry = w
        .push(&GitPushArgs {
            dry_run: true,
            ..Default::default()
        })
        .expect("dry run");
    assert_eq!(w.head_op(), before, "the dry run signs nothing");
    let plan = dry.sign_plan.expect("planned");
    assert!(plan.skipped.is_empty(), "{plan:?}");
    assert_eq!(plan.to_sign.len(), 1, "{plan:?}");
    assert_eq!(plan.to_sign[0].commit_id, third);
    assert_eq!(plan.to_sign[0].change_id, change.0);
    assert!(plan.to_sign[0].change_prefix_len > 0);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    assert_eq!(outcome.sign_plan, None, "a real push carries no plan");
    assert_eq!(outcome.signing.expect("signed").updated_signatures, plan.to_sign.len());
    let pushed = w.remote_refs()["refs/heads/main"].clone();
    assert_eq!(w.change(&pushed).0, change, "the planned change is pushed");
    assert!(w.is_signed(&pushed));
}

/// Story 11.30: a tag on the head makes every commit to push immutable — the dry run plans them as
/// skipped and nothing to sign; the default `none()` plans nothing, and when nothing changed there
/// is no plan.
#[test]
fn the_dry_run_plans_the_skipped_immutable_commits() {
    let dry = GitPushArgs {
        dry_run: true,
        ..Default::default()
    };
    let mut off = world();
    advance_main(&mut off);
    assert_eq!(
        off.push(&dry).expect("dry run").sign_plan,
        Some(zanshin_jj::PushSignPlan::default()),
        "none() signs nothing"
    );

    let mut w = world();
    w.add_repo_config(SIGN_ON_PUSH);
    let unchanged = w.push(&dry).expect("dry run");
    assert!(unchanged.description.is_none());
    assert_eq!(unchanged.sign_plan, None, "nothing to push");
    let third = advance_main(&mut w);
    test_helpers::set_tag(&w.root, "v2", &[&third]);
    w.reopen();
    let plan = w.push(&dry).expect("dry run").sign_plan.expect("planned");
    assert!(plan.to_sign.is_empty(), "{plan:?}");
    let skipped: Vec<&str> = plan.skipped.iter().map(|c| c.commit_id.as_str()).collect();
    assert_eq!(skipped, [third.as_str()]);
    let aborted = w
        .push(&GitPushArgs {
            changes: vec!["@".to_owned()],
            ..dry
        })
        .expect("dry run");
    assert!(aborted.failure.is_some(), "an undescribed @ aborts");
    assert_eq!(aborted.sign_plan, None, "an abort has no plan");
}

/// A `revsets.git-sign-on-push` that is not a string, does not parse or does not
/// resolve does not refuse the dry run (the CLI's dry run never reads it); it only has no plan.
#[test]
fn the_dry_run_has_no_plan_for_a_malformed_sign_on_push() {
    for value in ["1", "\"(\"", "\"nowhere\""] {
        let mut w = world();
        w.add_repo_config(&format!("[revsets]\ngit-sign-on-push = {value}\n"));
        advance_main(&mut w);
        let dry = w
            .push(&GitPushArgs {
                dry_run: true,
                ..Default::default()
            })
            .expect("dry run");
        assert_eq!(dry.sign_plan, None, "{value}");
    }
}

/// A push that fails after signing keeps the signatures — the `sign commits before push`
/// operation stays and is the outcome's `new_op_id` — while the `--change` bookmark, created for
/// the push, goes with the push's transaction.
#[test]
fn a_failed_push_keeps_the_signatures_but_not_the_change_bookmark() {
    let mut w = world();
    w.add_repo_config(SIGN_ON_PUSH);
    let main = w.hex("main");
    let third = w.commit(&[&main], "third.txt", "third");
    w.reopen();
    w.new_wc_on(&[&third]);
    let hook = w.bare.join("hooks").join("pre-receive");
    fs::write(&hook, "#!/bin/sh\nexit 1\n").unwrap();
    let mut permissions = fs::metadata(&hook).unwrap().permissions();
    std::os::unix::fs::PermissionsExt::set_mode(&mut permissions, 0o755);
    fs::set_permissions(&hook, permissions).unwrap();
    let outcome = w
        .push(&GitPushArgs {
            changes: vec!["@-".to_owned()],
            ..Default::default()
        })
        .expect("the outcome is data");
    assert!(outcome.signing.is_some());
    assert!(!outcome.recorded);
    assert!(outcome.failure.is_some());
    assert_eq!(w.op_descriptions(1), ["sign commits before push"]);
    assert_eq!(outcome.new_op_id, w.head_op());
    assert!(w.is_signed("@-"), "the signature survives the failed push");
    assert_eq!(w.hex("bookmarks()"), main, "the `--change` bookmark is gone");
}

/// A new commit on `parent` whose author has neither name nor email — written through jj-lib,
/// since every Zanshin verb stamps the configured identity.
fn commit_without_author(root: &Path, parent: &str) -> String {
    let settings = test_helpers::test_settings();
    let workspace = test_helpers::load_workspace(
        &settings,
        root,
        &jj_lib::default_backend_factories::default_backend_factories(),
        &jj_lib::default_backend_factories::default_working_copy_factories(),
    )
    .expect("load");
    let repo = pollster::block_on(workspace.load_at_head()).expect("head");
    let parent = jj_lib::backend::CommitId::try_from_hex(parent).expect("hex");
    let tree = jj_lib::repo::Repo::store(repo.as_ref())
        .get_commit(&parent)
        .expect("parent")
        .tree();
    let mut tx = repo.start_transaction();
    let builder = tx.repo_mut().new_commit(vec![parent], tree);
    let timestamp = builder.author().timestamp;
    let commit = pollster::block_on(
        builder
            .set_author(jj_lib::backend::Signature {
                name: String::new(),
                email: String::new(),
                timestamp,
            })
            .set_description("no author")
            .write(),
    )
    .expect("write");
    pollster::block_on(tx.commit("test: commit without author")).expect("commit");
    jj_lib::object_id::ObjectId::hex(commit.id())
}

/// The commit checks and their overrides: a conflicted commit (`--allow-conflicts`), an
/// undescribed one (`--allow-empty-description`), a commit without author (never overridable).
#[test]
fn commit_checks_have_their_overrides() {
    let mut w = world();
    let main = w.hex("main");
    let conflicted = test_helpers::add_conflicted_merge_off_root(&w.root);
    let undescribed = w.commit(&[&main], "u.txt", "");
    let no_author = commit_without_author(&w.root, &main);
    test_helpers::set_local_bookmark(&w.root, "conf", &[&conflicted]);
    test_helpers::set_local_bookmark(&w.root, "undesc", &[&undescribed]);
    test_helpers::set_local_bookmark(&w.root, "anon", &[&no_author]);
    w.reopen();
    let only = |name: &str| GitPushArgs {
        bookmarks: vec![name.to_owned()],
        ..Default::default()
    };
    let rejected = |err: &MutateError| match err {
        MutateError::PushCommitRejected { message, .. } => message.clone(),
        other => panic!("{other:?}"),
    };

    let err = w.push(&only("conf")).expect_err("a conflicted commit is rejected");
    assert!(rejected(&err).ends_with("since it has conflicts"), "{err:?}");
    let outcome = w
        .push(&GitPushArgs {
            allow_conflicts: true,
            ..only("conf")
        })
        .expect("--allow-conflicts pushes it");
    assert!(outcome.recorded && outcome.failure.is_none());
    assert_eq!(w.remote_refs()["refs/heads/conf"], conflicted);

    let err = w.push(&only("undesc")).expect_err("an undescribed commit is rejected");
    assert_eq!(
        rejected(&err),
        format!("Won't push commit {} since it has no description", short(&undescribed))
    );
    w.push(&GitPushArgs {
        allow_empty_description: true,
        ..only("undesc")
    })
    .expect("--allow-empty-description pushes it");
    assert_eq!(w.remote_refs()["refs/heads/undesc"], undescribed);

    let err = w
        .push(&GitPushArgs {
            allow_empty_description: true,
            allow_private: true,
            allow_conflicts: true,
            ..only("anon")
        })
        .expect_err("no flag overrides a missing author");
    assert_eq!(
        rejected(&err),
        format!(
            "Won't push commit {} since it has no author and/or committer set",
            short(&no_author)
        )
    );
    assert!(!w.remote_refs().contains_key("refs/heads/anon"));
}

/// `git.private-commits`: a private commit is rejected with the CLI's reason and hint (after the
/// "Rejected commit" one); `--allow-private` pushes it.
#[test]
fn private_commits_are_rejected_unless_allowed() {
    let mut w = world();
    let main = w.hex("main");
    let wip = w.commit(&[&main], "wip.txt", "wip: not yet");
    test_helpers::set_local_bookmark(&w.root, "main", &[&wip]);
    w.add_repo_config("[git]\nprivate-commits = \"description(glob:'wip*')\"\n");
    w.new_wc_on(&[&wip]);
    let message = format!("Won't push commit {} since it is private", short(&wip));
    let main_only = GitPushArgs {
        bookmarks: vec!["main".to_owned()],
        ..Default::default()
    };
    let err = w.push(&main_only).expect_err("a private commit is rejected");
    assert!(
        matches!(&err, MutateError::PushCommitRejected { message: m, .. } if *m == message),
        "{err:?}"
    );
    let plan = w
        .push(&GitPushArgs {
            dry_run: true,
            ..main_only.clone()
        })
        .expect("the dry run plans");
    let rejection = plan.remotes[0].refs[0].rejection.clone().expect("rejected");
    assert_eq!(rejection.reasons, ["is private"]);
    let hint = "Configured git.private-commits: 'description(glob:'wip*')'";
    assert_eq!(rejection.hints.last().map(String::as_str), Some(hint));
    let failure_hint = plan.failure.and_then(|f| f.hint).expect("hint");
    let lines: Vec<&str> = failure_hint.lines().collect();
    assert!(lines[0].starts_with("Rejected commit: "), "{failure_hint}");
    assert_eq!(lines[1..], [hint], "every hint of the rejection is kept");

    let outcome = w
        .push(&GitPushArgs {
            allow_private: true,
            ..main_only
        })
        .expect("--allow-private pushes it");
    assert!(outcome.recorded);
    assert_eq!(w.remote_refs()["refs/heads/main"], wip);
}

/// The push commit check resolves `immutable_heads()` with a bare `.resolve()?`
/// (`cli/src/commands/git/push.rs:834-836` @ v0.47.0), so its refusal is the CLI's
/// `From<RevsetResolutionError>` (`cli/src/command_error.rs:858-865`): a resolution error with
/// jj-lib's text — without the "Invalid `revset-aliases.immutable_heads()`" prefix the finish
/// paths carry — and nothing written.
#[test]
fn an_unresolvable_immutable_alias_at_the_commit_check_is_a_resolution_error() {
    let mut w = world();
    advance_main(&mut w);
    // The clone's repo config already holds a `[revset-aliases]` table (`trunk()`): add the alias
    // inside it.
    let id = fs::read_to_string(w.root.join(".jj").join("repo").join("config-id")).expect("config-id");
    let xdg = PathBuf::from(std::env::var_os("XDG_CONFIG_HOME").expect("pinned"));
    let path = xdg.join("jj").join("repos").join(id.trim()).join("config.toml");
    let text = fs::read_to_string(&path).expect("the clone's repo config");
    assert!(text.contains("[revset-aliases]\n"), "{text}");
    let text = text.replace(
        "[revset-aliases]\n",
        "[revset-aliases]\n'immutable_heads()' = 'nonexistent_symbol_xyz'\n",
    );
    fs::write(&path, text).expect("write the repo config");
    w.reopen();
    let (before, remote) = (w.head_op(), w.remote_refs());
    let err = w.push(&GitPushArgs::default()).expect_err("the commit check refuses");
    assert!(
        matches!(&err, MutateError::RevsetResolutionError { reason, .. }
            if reason.contains("nonexistent_symbol_xyz")
                && !reason.starts_with("Invalid `revset-aliases.immutable_heads()`")),
        "{err:?}"
    );
    assert_eq!(w.head_op(), before, "the refusal writes no operation");
    assert_eq!(w.remote_refs(), remote, "nothing is pushed");
}

/// A second remote `up`: a clone of the bare remote, with `main@up` tracked where `main@origin`
/// is.
fn add_second_remote(w: &mut World) -> PathBuf {
    let up = w.bare.with_file_name("up.git");
    git(
        &["clone", "--bare", &w.bare.to_string_lossy(), &up.to_string_lossy()],
        w.bare.parent().unwrap(),
    );
    w.repo
        .git_remote_add("up", &up.to_string_lossy(), None)
        .expect("add a remote");
    let old = w.hex("main@origin");
    test_helpers::set_remote_bookmark(&w.root, "main", "up", &old, true);
    w.reopen();
    up
}

/// `git.push` as a string picks the remote of a bare push.
#[test]
fn git_push_config_as_a_string_selects_the_remote() {
    let mut w = world();
    let up = add_second_remote(&mut w);
    w.add_repo_config("[git]\npush = \"up\"\n");
    let third = advance_main(&mut w);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    let names: Vec<&str> = outcome.remotes.iter().map(|r| r.name.as_str()).collect();
    assert_eq!(names, ["up"]);
    assert_eq!(
        outcome.description.as_deref(),
        Some("push bookmark main to git remote up")
    );
    assert_eq!(
        git(&["rev-parse", "refs/heads/main"], &up),
        third,
        "the configured remote got the ref"
    );
    assert_ne!(w.remote_refs()["refs/heads/main"], third, "origin did not");
}

/// `git.push` as a list picks every remote it names, in sorted order.
#[test]
fn git_push_config_as_a_list_selects_the_remotes() {
    let mut w = world();
    add_second_remote(&mut w);
    w.add_repo_config("[git]\npush = [\"up\", \"origin\"]\n");
    advance_main(&mut w);
    let plan = w
        .push(&GitPushArgs {
            dry_run: true,
            ..Default::default()
        })
        .expect("plan");
    let names: Vec<&str> = plan.remotes.iter().map(|r| r.name.as_str()).collect();
    assert_eq!(names, ["origin", "up"]);
    assert_eq!(
        plan.description.as_deref(),
        Some("push bookmark main to git remotes origin, up")
    );
}

/// The only remote, not named `origin`, is pushed to with the CLI's hint.
#[test]
fn the_only_remote_not_named_origin_gets_the_hint() {
    let mut w = world();
    w.repo.git_remote_rename("origin", "up").expect("rename");
    let third = advance_main(&mut w);
    let outcome = w.push(&GitPushArgs::default()).expect("push");
    assert_eq!(outcome.hints, ["Pushing to the only existing remote: up".to_owned()]);
    assert_eq!(outcome.remotes[0].name, "up");
    assert_eq!(w.remote_refs()["refs/heads/main"], third);
}

/// A custom `revsets.git-push` decides which refs a bare push plans.
#[test]
fn a_custom_git_push_revset_changes_the_planned_refs() {
    let mut w = world();
    let side = w.hex("side@origin");
    let next = w.commit(&[&side], "next.txt", "next");
    test_helpers::set_remote_bookmark(&w.root, "side", "origin", &side, true);
    test_helpers::set_local_bookmark(&w.root, "side", &[&next]);
    w.reopen();
    advance_main(&mut w);
    let names = |w: &mut World| {
        let plan = w
            .push(&GitPushArgs {
                dry_run: true,
                ..Default::default()
            })
            .expect("plan");
        plan.remotes[0].refs.iter().map(|r| r.name.clone()).collect::<Vec<_>>()
    };
    assert_eq!(names(&mut w), ["main"], "the default revset follows @");
    w.add_repo_config("[revsets]\ngit-push = \"side\"\n");
    assert_eq!(names(&mut w), ["side"], "the configured revset");
}

/// Two remotes, only `origin` with an update (`up` already has `main`): jj 0.48 pushes to
/// `origin` alone and names only it in the description; `up` keeps its plan rows.
#[test]
fn a_remote_without_updates_is_left_out_of_the_push() {
    let mut w = world();
    let up = add_second_remote(&mut w);
    let third = advance_main(&mut w);
    let to_up = GitPushArgs {
        remotes: Some(vec!["up".to_owned()]),
        ..Default::default()
    };
    w.push(&to_up).expect("push to up first");
    assert_eq!(git(&["rev-parse", "refs/heads/main"], &up), third);
    let both = GitPushArgs {
        remotes: Some(vec!["origin".to_owned(), "up".to_owned()]),
        ..Default::default()
    };
    let outcome = w.push(&both).expect("push");
    assert!(outcome.failure.is_none(), "{:?}", outcome.failure);
    assert!(outcome.recorded && !outcome.nothing_changed);
    assert_eq!(
        outcome.description.as_deref(),
        Some("push bookmark main to git remote origin")
    );
    assert_eq!(w.remote_refs()["refs/heads/main"], third);
    let names: Vec<&str> = outcome.remotes.iter().map(|r| r.name.as_str()).collect();
    assert_eq!(names, ["origin", "up"], "the empty remote's classification stays");
    assert!(outcome.remotes[1].refs.is_empty());
}

/// A dry run with nothing to push is jj 0.48's dry run ("Dry-run requested, not pushing."), not
/// "Nothing changed.": no operation, no description.
#[test]
fn a_dry_run_with_nothing_to_push_is_a_dry_run() {
    let mut w = world();
    let before = w.head_op();
    let outcome = w
        .push(&GitPushArgs {
            dry_run: true,
            ..Default::default()
        })
        .expect("dry run");
    assert!(outcome.dry_run && !outcome.nothing_changed && !outcome.recorded);
    assert!(outcome.description.is_none() && outcome.failure.is_none());
    assert_eq!(outcome.new_op_id, before);
    assert_eq!(w.head_op(), before);
}

/// A real push with nothing to push still reads `revsets.git-sign-on-push` (jj 0.48 signs before
/// it finds there is nothing to do), so a malformed value refuses it.
#[test]
fn nothing_to_push_still_reads_the_sign_on_push_revset() {
    let mut w = world();
    w.add_repo_config("[revsets]\ngit-sign-on-push = \"(\"\n");
    let before = w.head_op();
    let err = w.push(&GitPushArgs::default()).expect_err("the revset refuses");
    assert!(matches!(err, MutateError::RevsetParseError { .. }), "{err:?}");
    assert_eq!(w.head_op(), before);
}

/// Sets `immutable_heads()` to `revset` inside the `[revset-aliases]` table the clone's repo
/// config already holds (`trunk()`).
fn set_immutable_heads(w: &mut World, revset: &str) {
    let id = fs::read_to_string(w.root.join(".jj").join("repo").join("config-id")).expect("config-id");
    let xdg = PathBuf::from(std::env::var_os("XDG_CONFIG_HOME").expect("pinned"));
    let path = xdg.join("jj").join("repos").join(id.trim()).join("config.toml");
    let text = fs::read_to_string(&path).expect("the clone's repo config");
    let text = text.replacen(
        "[revset-aliases]\n",
        &format!("[revset-aliases]\n'immutable_heads()' = '{revset}'\n"),
        1,
    );
    fs::write(&path, text).expect("write the repo config");
    w.reopen();
}

/// jj 0.48 checks commits in `immutable()` too: an undescribed commit made immutable by
/// `immutable_heads()` and not on the remote refuses `-b` as a mutable one does.
#[test]
fn an_immutable_commit_without_description_is_rejected() {
    let mut w = world();
    let side = w.hex("side@origin");
    let bad = test_helpers::add_commit_with_files(&w.root, &[&side], &[("bad.txt", "x")], "");
    test_helpers::set_remote_bookmark(&w.root, "side", "origin", &side, true);
    test_helpers::set_local_bookmark(&w.root, "side", &[&bad]);
    w.reopen();
    set_immutable_heads(&mut w, &bad);
    let (before, remote) = (w.head_op(), w.remote_refs());
    let err = w
        .push(&GitPushArgs {
            bookmarks: vec!["side".to_owned()],
            ..Default::default()
        })
        .expect_err("rejected");
    let message = format!("Won't push commit {} since it has no description", short(&bad));
    assert!(
        matches!(&err, MutateError::PushCommitRejected { message: m, .. } if *m == message),
        "{err:?}"
    );
    assert_eq!(w.head_op(), before);
    assert_eq!(w.remote_refs(), remote);
}

/// A commit already on the remote is not checked, immutable or not: an undescribed commit pushed
/// with `allow_empty_description` and then made immutable does not stop its described child.
#[test]
fn an_immutable_commit_already_on_the_remote_is_not_checked() {
    let mut w = world();
    let side = w.hex("side@origin");
    let bad = test_helpers::add_commit_with_files(&w.root, &[&side], &[("bad.txt", "x")], "");
    test_helpers::set_remote_bookmark(&w.root, "side", "origin", &side, true);
    test_helpers::set_local_bookmark(&w.root, "side", &[&bad]);
    w.reopen();
    let side_only = GitPushArgs {
        bookmarks: vec!["side".to_owned()],
        ..Default::default()
    };
    w.push(&GitPushArgs {
        allow_empty_description: true,
        ..side_only.clone()
    })
    .expect("push the undescribed commit");
    let good = w.commit(&[&bad], "good.txt", "good");
    test_helpers::set_local_bookmark(&w.root, "side", &[&good]);
    w.reopen();
    set_immutable_heads(&mut w, &bad);
    let outcome = w.push(&side_only).expect("push");
    assert!(outcome.failure.is_none(), "{:?}", outcome.failure);
    assert_eq!(w.remote_refs()["refs/heads/side"], good);
}

/// A second `-b main` after `main` was pushed: the CLI's "already matches" fact, nothing changed.
#[test]
fn an_explicit_bookmark_already_on_the_remote_already_matches() {
    let mut w = world();
    advance_main(&mut w);
    let main_only = GitPushArgs {
        bookmarks: vec!["main".to_owned()],
        ..Default::default()
    };
    w.push(&main_only).expect("first push");
    let again = w.push(&main_only).expect("second push");
    assert!(again.nothing_changed);
    assert_eq!(
        again.remotes[0].already_matches,
        [PushRefName {
            kind: PushRefKind::Bookmark,
            name: "main".to_owned()
        }]
    );
}

/// One ref pushed and exported, another lease-rejected: the operation is recorded (the CLI's
/// record rule) with its description, and the failure is still "Failed to push some bookmarks".
#[test]
fn a_partial_success_with_an_export_records() {
    let mut w = world();
    let side = w.hex("side@origin");
    let next = w.commit(&[&side], "next.txt", "next");
    test_helpers::set_remote_bookmark(&w.root, "side", "origin", &side, true);
    test_helpers::set_local_bookmark(&w.root, "side", &[&next]);
    w.reopen();
    let main = w.hex("main");
    let third = w.commit(&[&main], "third.txt", "third");
    test_helpers::set_local_bookmark(&w.root, "main", &[&third]);
    w.reopen();
    w.new_wc_on(&[&third, &next]);
    let other = TempDir::new().unwrap();
    git(
        &["clone", &w.bare.to_string_lossy(), &other.path().to_string_lossy()],
        other.path().parent().unwrap(),
    );
    git(&["config", "user.email", "x@zanshin.test"], other.path());
    git(&["config", "user.name", "X"], other.path());
    git(&["checkout", "side"], other.path());
    fs::write(other.path().join("moved.txt"), "moved").unwrap();
    git(&["add", "."], other.path());
    git(&["commit", "-m", "moved"], other.path());
    git(&["push", "origin", "side"], other.path());

    let before = w.head_op();
    let outcome = w.push(&GitPushArgs::default()).expect("the outcome is data");
    assert!(outcome.recorded, "main was exported");
    assert_eq!(
        outcome.failure.as_ref().map(|f| (f.kind, f.message.as_str())),
        Some((PushFailureKind::SomeRefsFailed, "Failed to push some bookmarks"))
    );
    let statuses: Vec<_> = outcome.remotes[0]
        .refs
        .iter()
        .map(|r| (r.name.as_str(), r.status))
        .collect();
    assert_eq!(
        statuses,
        [
            ("main", Some(PushRefStatus::Pushed)),
            ("side", Some(PushRefStatus::LeaseRejected))
        ]
    );
    assert_ne!(outcome.new_op_id, before);
    assert_eq!(w.head_op(), outcome.new_op_id);
    let description = w.repo.op_log(Some(1)).expect("op log")[0].description.clone();
    assert_eq!(description, "push bookmarks main, side to git remote origin");
    assert_eq!(outcome.description.as_deref(), Some(description.as_str()));
    assert_eq!(w.remote_refs()["refs/heads/main"], third);
}

/// Sign-on-push skips an immutable commit to push with the CLI's warning and its commit list —
/// each line `templates.commit_summary` rendered, the default's and a custom one's.
#[test]
fn sign_on_push_lists_the_immutable_commits_it_skips() {
    for summary in ["", "[templates]\ncommit_summary = 'commit_id.short() ++ \" custom\"'\n"] {
        let mut w = world();
        w.add_repo_config(&format!("{SIGN_ON_PUSH}\n{summary}"));
        let third = advance_main(&mut w);
        // A tag makes `third` immutable (`builtin_immutable_heads()` holds `tags()`).
        test_helpers::set_tag(&w.root, "v2", &[&third]);
        w.reopen();
        let outcome = w.push(&GitPushArgs::default()).expect("push");
        assert!(outcome.signing.is_none(), "nothing mutable needed a signature");
        let warning = w
            .warnings()
            .into_iter()
            .find(|(kind, _)| *kind == WarningKind::PushSigningSkippedImmutable)
            .map(|(_, message)| message)
            .expect("warned");
        let lines: Vec<&str> = warning.lines().collect();
        assert_eq!(lines[0], "Skipped signing 1 immutable commits:");
        assert_eq!(lines.len(), 2, "{warning}");
        if summary.is_empty() {
            assert!(
                lines[1].starts_with("  ") && lines[1].contains(&third[..8]) && lines[1].ends_with(" main* | third"),
                "{warning}"
            );
        } else {
            assert_eq!(lines[1], format!("  {} custom", short(&third)), "{warning}");
        }
        assert_eq!(w.remote_refs()["refs/heads/main"], third, "pushed unsigned");
    }
}

/// `templates.commit_summary` renders the "Rejected commit:" hint of `-c @` on an undescribed `@`,
/// in the refusal and in the dry run's failure and row (the CLI's `write_commit_summary`).
#[test]
fn the_rejected_commit_hint_renders_the_commit_summary_template() {
    let mut w = world();
    w.add_repo_config("[templates]\ncommit_summary = 'commit_id.short() ++ \" custom\"'\n");
    let at = w.hex("@");
    let hint = format!("Rejected commit: {} custom", short(&at));
    let change = GitPushArgs {
        changes: vec!["@".to_owned()],
        ..Default::default()
    };
    let before = w.head_op();
    let err = w.push(&change).expect_err("an undescribed @ is rejected");
    assert_eq!(err.hints(), std::slice::from_ref(&hint));
    assert_eq!(w.head_op(), before, "a refusal before the network writes nothing");
    let plan = w
        .push(&GitPushArgs {
            dry_run: true,
            ..change
        })
        .expect("the dry run plans");
    assert_eq!(plan.failure.and_then(|f| f.hint), Some(hint.clone()));
    let row = &plan.remotes[0].refs[0];
    let rejection = row.rejection.as_ref().expect("rejected");
    assert_eq!(rejection.hints, [hint]);
    // Story 11.22: the rejected commit is the working copy.
    assert!(rejection.working_copy);
    assert_eq!(rejection.reason_kinds, [PushRejectReason::NoDescription]);
}

/// An unparsable `templates.commit_summary` refuses the push at start-up — real run and dry run
/// alike — and writes nothing.
#[test]
fn a_broken_commit_summary_template_refuses_the_push() {
    let mut w = world();
    w.add_repo_config("[templates]\ncommit_summary = 'nope('\n");
    // The op log is refused too, so the operation heads are read from the disk.
    let heads_dir = w.root.join(".jj/repo/op_heads/heads");
    let heads = || {
        fs::read_dir(&heads_dir)
            .expect("op heads")
            .map(|entry| entry.expect("op head").file_name())
            .collect::<Vec<_>>()
    };
    let before = heads();
    for dry_run in [false, true] {
        let err = w
            .push(&GitPushArgs {
                changes: vec!["@".to_owned()],
                dry_run,
                ..Default::default()
            })
            .expect_err("the summary template does not parse");
        assert!(
            matches!(&err, MutateError::Precondition(PreconditionError::Config { reason, .. })
                if reason.starts_with("Failed to parse template: ")),
            "dry run {dry_run}: {err:?}"
        );
        assert_eq!(heads(), before, "dry run {dry_run}: nothing written");
    }
}

/// The CLI's hint on a git push or fetch the remote refuses for its object format
/// (`cli/src/command_error.rs:709-711` @ v0.48.0).
const OBJECT_FORMAT_HINT: &str =
    "jj cannot convert between object formats. To use this remote, clone it into a new repository with `jj git clone`.";

/// A SHA-256 bare remote `sha` with one commit on `main`, next to the SHA-1 `origin`, with
/// `main@sha` tracked at `main@origin` so a push of `main` goes there.
fn add_sha256_remote(w: &mut World) {
    let parent = w.bare.parent().unwrap();
    let src = parent.join("sha-src");
    fs::create_dir(&src).unwrap();
    git(&["init", "--object-format=sha256", "--initial-branch=main"], &src);
    git(
        &[
            "-c",
            "user.name=Fixture",
            "-c",
            "user.email=test@zanshin.test",
            "commit",
            "--allow-empty",
            "-m",
            "sha",
        ],
        &src,
    );
    let sha = parent.join("sha.git");
    git(
        &["clone", "--bare", &src.to_string_lossy(), &sha.to_string_lossy()],
        parent,
    );
    w.repo
        .git_remote_add("sha", &sha.to_string_lossy(), None)
        .expect("add a remote");
    let old = w.hex("main@origin");
    test_helpers::set_remote_bookmark(&w.root, "main", "sha", &old, true);
    w.reopen();
}

/// A push to a remote of another object format fails with the CLI's hint.
#[test]
fn a_push_to_a_remote_of_another_object_format_carries_the_hint() {
    let mut w = world();
    add_sha256_remote(&mut w);
    advance_main(&mut w);
    let outcome = w
        .push(&GitPushArgs {
            remotes: Some(vec!["sha".to_owned()]),
            ..Default::default()
        })
        .expect("the push loop reports");
    let failure = outcome.failure.expect("the remote refuses");
    assert_eq!(failure.kind, PushFailureKind::PushError);
    assert!(
        failure
            .message
            .contains("The remote repository uses a different object format"),
        "{failure:?}"
    );
    assert_eq!(failure.hint.as_deref(), Some(OBJECT_FORMAT_HINT));
}

/// A fetch from a remote of another object format refuses with the CLI's hint.
#[test]
fn a_fetch_from_a_remote_of_another_object_format_carries_the_hint() {
    let mut w = world();
    add_sha256_remote(&mut w);
    let err = w
        .repo
        .git_fetch(
            &zanshin_jj::GitFetchArgs {
                remotes: zanshin_jj::FetchRemotes::Named(vec!["sha".to_owned()]),
                ..Default::default()
            },
            &|_: ProgressEvent| {},
            None,
        )
        .expect_err("the remote refuses");
    assert!(
        matches!(&err, MutateError::InvalidInput { reason, hints }
            if reason == "The remote repository uses a different object format" && hints == &[OBJECT_FORMAT_HINT]),
        "{err:?}"
    );
}
