// SPDX-License-Identifier: MIT

//! Story 5.6 — `Repo::diff`, one witness per row of the I/O matrix. Every repo is built in-test
//! with Zanshin's own verbs on a non-colocated internal-git repo.

use std::fs;
use std::path::{Path, PathBuf};

use jj_lib::object_id::ObjectId as _;
use jj_lib::ref_name::WorkspaceName;
use jj_lib::repo::Repo as _;
use tempfile::TempDir;
use zanshin_jj::{
    Backend, ChangeId, ChangeKind, CommitId, DiffLinesOptions, DiffOptions, DiffRevisions, FileDiff, HunkLine,
    HunkLineKind, HunksOptions, MutateError, OperationId, Repo, RevisionDiff, SegmentKind, SelectedTreeId, WarningKind,
    Whitespace,
};

struct Fx {
    _tmp: TempDir,
    root: PathBuf,
    repo: Repo,
}

fn load_head(root: &Path) -> std::sync::Arc<jj_lib::repo::ReadonlyRepo> {
    let workspace = test_helpers::load_workspace(
        &test_helpers::test_settings(),
        root,
        &jj_lib::default_backend_factories::default_backend_factories(),
        &jj_lib::default_backend_factories::default_working_copy_factories(),
    )
    .expect("load workspace");
    pollster::block_on(workspace.load_at_head()).expect("load head")
}

fn head_op(root: &Path) -> String {
    load_head(root).op_id().hex()
}

/// `@`'s change id and commit id.
fn wc(root: &Path) -> (ChangeId, CommitId) {
    let repo = load_head(root);
    let id = repo
        .view()
        .get_wc_commit_id(WorkspaceName::new("default"))
        .expect("workspace has an @");
    let commit = repo.store().get_commit(id).expect("@ commit");
    (ChangeId(commit.change_id().reverse_hex()), CommitId(id.hex()))
}

fn write(root: &Path, path: &str, content: &str) {
    fs::write(root.join(path), content).expect("write");
}

fn init() -> Fx {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().expect("tempdir");
    let main = tmp.path().join("main");
    fs::create_dir(&main).expect("main dir");
    let root = Repo::init(&zanshin_jj::InitOptions {
        path: main,
        backend: Some(Backend::Git),
        colocate: Some(false),
        ..Default::default()
    })
    .result
    .expect("init")
    .workspace_root()
    .to_owned();
    let repo = Repo::open(&root).expect("open");
    Fx { _tmp: tmp, root, repo }
}

/// Describes `@` (snapshotting the working copy) and returns its ids.
fn commit(fx: &mut Fx, message: &str) -> (ChangeId, CommitId) {
    let (change, _) = wc(&fx.root);
    fx.repo.describe(change, message).expect("describe");
    wc(&fx.root)
}

/// `A` adds `f.txt` and `g.txt`; `C` (`@`, on `A`) changes a line of each.
fn plain() -> (Fx, (ChangeId, CommitId), (ChangeId, CommitId)) {
    let mut fx = init();
    write(&fx.root, "f.txt", "a\nb\nc\n");
    write(&fx.root, "g.txt", "g\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "f.txt", "a\nB\nc\n");
    write(&fx.root, "g.txt", "G\n");
    let c = commit(&mut fx, "C\n");
    let _ = fx.repo.take_warnings();
    (fx, a, c)
}

fn run(fx: &mut Fx, options: &DiffOptions) -> RevisionDiff {
    fx.repo.diff(options).expect("diff")
}

fn revision(id: &ChangeId) -> DiffOptions {
    revset(&id.0)
}

/// `-r <text>`: any revset text.
fn revset(text: &str) -> DiffOptions {
    DiffOptions {
        revisions: DiffRevisions::Revision(Some(text.to_owned())),
        ..DiffOptions::default()
    }
}

fn paths(files: &[FileDiff]) -> Vec<&str> {
    files.iter().map(|file| file.path.as_str()).collect()
}

/// Each line's kind and text.
fn shown(lines: &[HunkLine]) -> Vec<(HunkLineKind, String)> {
    lines.iter().map(|line| (line.kind, line.text())).collect()
}

/// A line's kind and its text on each side (equal runs plus that side's runs).
fn sides(line: &HunkLine) -> (HunkLineKind, String, String) {
    let side = |own: SegmentKind| -> String {
        line.segments
            .iter()
            .filter(|segment| segment.kind == SegmentKind::Equal || segment.kind == own)
            .map(|segment| segment.text.as_str())
            .collect()
    };
    (line.kind, side(SegmentKind::Removed), side(SegmentKind::Added))
}

/// A plain change diffs like `compute_hunks` over the trees `show` reports, pinned to the head
/// operation and the revision; the default is `@`; nothing enters the op log.
#[test]
fn a_revision_diffs_against_its_parent_and_is_pinned() {
    let (mut fx, _, (c, c_commit)) = plain();
    let head = head_op(&fx.root);
    let result = run(&mut fx, &revision(&c));
    assert_eq!(head_op(&fx.root), head, "no operation");
    assert_eq!(result.operation_id, OperationId(head));
    assert_eq!(result.commit_ids, [c_commit]);
    assert_eq!(result.from_commit_id, None);
    assert_eq!(paths(&result.files), ["f.txt", "g.txt"]);
    assert!(result.files.iter().all(|file| file.kind == ChangeKind::Modified));
    let f = &result.files[0];
    assert_eq!((f.removed, f.added), (1, 1));
    assert_eq!(f.fingerprint.len(), 128);
    assert_ne!(f.fingerprint, result.files[1].fingerprint);

    let mut entries = fx.repo.show(None, None).expect("show");
    let entry = entries.remove(0);
    let hunks = fx
        .repo
        .compute_hunks(&HunksOptions {
            from: SelectedTreeId {
                tree_ids: entry.parent_tree_ids,
                labels: entry.parent_tree_labels,
            },
            to: SelectedTreeId {
                tree_ids: entry.tree_ids,
                labels: entry.tree_labels,
            },
            ..HunksOptions::default()
        })
        .expect("compute_hunks");
    assert_eq!(result.files, hunks);
    assert_eq!(run(&mut fx, &DiffOptions::default()), result);
}

/// Summary mode keeps every field but the hunks.
#[test]
fn summary_mode_drops_only_the_hunks() {
    let (mut fx, _, (c, _)) = plain();
    let full = run(&mut fx, &revision(&c));
    let summary = run(
        &mut fx,
        &DiffOptions {
            summary: true,
            ..revision(&c)
        },
    );
    assert!(summary.files.iter().all(|file| file.hunks.is_empty()));
    assert!(full.files.iter().all(|file| !file.hunks.is_empty()));
    let stripped: Vec<FileDiff> = full
        .files
        .iter()
        .cloned()
        .map(|file| FileDiff {
            hunks: Vec::new(),
            whitespace_lines: Vec::new(),
            ..file
        })
        .collect();
    assert_eq!(summary.files, stripped);
    assert_eq!(
        (summary.operation_id, summary.commit_ids),
        (full.operation_id, full.commit_ids)
    );
}

/// A merge diffs against its merged parents: only what it adds itself.
#[test]
fn a_merge_lists_only_its_own_change() {
    let mut fx = init();
    write(&fx.root, "a.txt", "a\n");
    let p1 = commit(&mut fx, "P1\n");
    let root = ChangeId("z".repeat(32));
    fx.repo
        .new_change(std::slice::from_ref(&root), &[], &[])
        .expect("new on root");
    write(&fx.root, "b.txt", "b\n");
    let p2 = commit(&mut fx, "P2\n");
    fx.repo.new_change(&[p1.0, p2.0], &[], &[]).expect("merge");
    write(&fx.root, "c.txt", "c\n");
    let m = commit(&mut fx, "M\n");
    let result = run(&mut fx, &revision(&m.0));
    assert_eq!(paths(&result.files), ["c.txt"]);
    assert_eq!(result.files[0].kind, ChangeKind::Added);
    assert_eq!((result.files[0].removed, result.files[0].added), (0, 1));

    // The root's diff is empty.
    assert!(run(&mut fx, &revision(&root)).files.is_empty());
}

/// The handle reads a commit pair's copy records once and keeps them: show, the whole diff, a
/// diff filtered to the target and one filtered to the source, in any order, each answer as on
/// its own.
#[test]
fn show_and_diff_answer_the_same_from_kept_copy_records() {
    let mut fx = init();
    let lines = "line 0\nline 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\n";
    write(&fx.root, "old.txt", lines);
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    fs::remove_file(fx.root.join("old.txt")).expect("rm");
    write(&fx.root, "new.txt", lines);
    let c = commit(&mut fx, "C\n");
    let renamed = ChangeKind::Renamed {
        from: PathBuf::from("old.txt"),
    };
    let only = |path: &str| DiffOptions {
        paths: vec![path.to_owned()],
        ..revision(&c.0)
    };
    for _ in 0..2 {
        let shown = fx.repo.show(Some(&c.1 .0), None).expect("show");
        assert_eq!(shown[0].file_changes.len(), 1);
        assert_eq!(shown[0].file_changes[0].kind, renamed);
        assert_eq!(run(&mut fx, &revision(&c.0)).files[0].kind, renamed);
        assert_eq!(run(&mut fx, &only("new.txt")).files[0].kind, renamed);
        assert_eq!(run(&mut fx, &only("old.txt")).files[0].kind, ChangeKind::Removed);
    }
}

/// A rename on the git backend is one file: kind `Renamed`, hunks old → new content, no sections.
#[test]
fn a_rename_is_one_file_with_its_source() {
    let mut fx = init();
    let lines = "line 0\nline 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\n";
    write(&fx.root, "old.txt", lines);
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    fs::remove_file(fx.root.join("old.txt")).expect("rm");
    write(&fx.root, "new.txt", &lines.replace("line 5\n", "line five\n"));
    let c = commit(&mut fx, "C\n");
    let result = run(&mut fx, &revision(&c.0));
    assert_eq!(paths(&result.files), ["new.txt"]);
    let file = &result.files[0];
    assert_eq!(
        file.kind,
        ChangeKind::Renamed {
            from: PathBuf::from("old.txt")
        }
    );
    assert!(file.sections.is_empty());
    assert_eq!(file.hunks.len(), 1);
    assert_eq!((file.removed, file.added), (1, 1));
    // A path filter on the source alone drops the record (it filters on the target): the
    // deletion shows plain.
    let filtered = run(
        &mut fx,
        &DiffOptions {
            paths: vec!["old.txt".to_owned()],
            ..revision(&c.0)
        },
    );
    assert_eq!(paths(&filtered.files), ["old.txt"]);
    assert_eq!(filtered.files[0].kind, ChangeKind::Removed);
    // The left side is read at the source: only the edited line differs.
    let changed: Vec<_> = file.hunks[0]
        .lines
        .iter()
        .filter(|line| line.kind != HunkLineKind::Context)
        .map(sides)
        .collect();
    assert_eq!(
        changed,
        [(HunkLineKind::Changed, "line 5\n".to_owned(), "line five\n".to_owned())]
    );
    // A filter on the target keeps the record: still the one renamed file.
    let target_only = run(
        &mut fx,
        &DiffOptions {
            paths: vec!["new.txt".to_owned()],
            ..revision(&c.0)
        },
    );
    assert_eq!(target_only.files, result.files);
    // `--from A --to C` uses the records from A to C: the same single renamed file.
    let from_to = run(
        &mut fx,
        &DiffOptions {
            revisions: DiffRevisions::FromTo {
                from: Some(a.0 .0),
                to: Some(c.0 .0),
            },
            ..DiffOptions::default()
        },
    );
    assert_eq!(from_to.files, result.files);
}

/// A copy on the git backend (its source changed in the same commit, as git's copy detection
/// requires — jj-lib `git_backend.rs` `CopySource::FromSetOfModifiedFiles`) is kind `Copied` with
/// its source; the source itself stays `Modified`.
#[test]
fn a_copy_names_its_source_which_stays_modified() {
    let mut fx = init();
    let lines = "line 0\nline 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\n";
    write(&fx.root, "old.txt", lines);
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "old.txt", &lines.replace("line 5\n", "line five\n"));
    write(&fx.root, "new.txt", lines);
    let c = commit(&mut fx, "C\n");
    let result = run(&mut fx, &revision(&c.0));
    assert_eq!(paths(&result.files), ["new.txt", "old.txt"]);
    assert_eq!(
        result.files[0].kind,
        ChangeKind::Copied {
            from: PathBuf::from("old.txt")
        }
    );
    // The copy's left side is read at the source in the before tree: identical content.
    assert!(result.files[0].hunks.is_empty());
    assert_eq!((result.files[0].removed, result.files[0].added), (0, 0));
    let source = &result.files[1];
    assert_eq!(source.kind, ChangeKind::Modified);
    assert_eq!(source.hunks.len(), 1);
    assert_eq!((source.removed, source.added), (1, 1));
}

/// A dirty `@` is snapshotted first; the pin names the operation after that snapshot.
#[test]
fn the_operation_pin_is_the_post_snapshot_head() {
    let (mut fx, _, _) = plain();
    write(&fx.root, "dirty.txt", "d\n");
    let before = head_op(&fx.root);
    let result = run(&mut fx, &DiffOptions::default());
    let after = head_op(&fx.root);
    assert_ne!(after, before, "the pre-verb snapshot wrote an operation");
    assert_eq!(result.operation_id, OperationId(after));
    assert!(paths(&result.files).contains(&"dirty.txt"));
}

/// `--from` / `--to`: either tree against the other, `None` = `@`; equal sides are empty.
#[test]
fn from_to_diffs_two_revisions_and_pins_both() {
    let (mut fx, (a, a_commit), (c, c_commit)) = plain();
    let from_to = |from: Option<&ChangeId>, to: Option<&ChangeId>| DiffOptions {
        revisions: DiffRevisions::FromTo {
            from: from.map(|id| id.0.clone()),
            to: to.map(|id| id.0.clone()),
        },
        ..DiffOptions::default()
    };
    let result = run(&mut fx, &from_to(Some(&a), Some(&c)));
    assert_eq!(result.commit_ids, std::slice::from_ref(&c_commit));
    assert_eq!(result.from_commit_id, Some(a_commit.clone()));
    assert_eq!(result.files, run(&mut fx, &revision(&c)).files);
    assert_eq!(run(&mut fx, &from_to(Some(&a), None)), result);
    let reverse = run(&mut fx, &from_to(None, Some(&a)));
    assert_eq!(reverse.commit_ids, [a_commit]);
    assert_eq!(reverse.from_commit_id, Some(c_commit));
    assert_eq!(paths(&reverse.files), ["f.txt", "g.txt"]);
    assert!(run(&mut fx, &from_to(Some(&c), Some(&c))).files.is_empty());
}

/// Paths restrict the diff; an unmatched one warns; an invalid one is refused.
#[test]
fn paths_filter_warn_and_refuse() {
    let (mut fx, _, (c, _)) = plain();
    let with = |list: &[&str]| DiffOptions {
        paths: list.iter().map(|path| (*path).to_owned()).collect(),
        ..revision(&c)
    };
    assert_eq!(paths(&run(&mut fx, &with(&["f.txt"])).files), ["f.txt"]);
    assert!(fx.repo.take_warnings().is_empty());
    assert!(run(&mut fx, &with(&["nope"])).files.is_empty());
    let warnings = fx.repo.take_warnings();
    assert_eq!(warnings.len(), 1);
    assert_eq!(warnings[0].kind, WarningKind::PathsUnmatched);
    assert!(matches!(
        fx.repo.diff(&with(&["/x"])),
        Err(MutateError::InvalidInput { .. })
    ));
}

/// A rename's hunk symbol comes from the target's language (`show_git_diff`).
#[test]
fn a_rename_takes_its_language_from_the_target() {
    let mut fx = init();
    let body = "fn main() {\n    a();\n    1;\n    2;\n    3;\n    4;\n    5;\n    6;\n}\n";
    write(&fx.root, "main.txt", body);
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    fs::remove_file(fx.root.join("main.txt")).expect("rm");
    write(&fx.root, "main.rs", &body.replace("6;", "seven;"));
    let c = commit(&mut fx, "C\n");
    let result = run(
        &mut fx,
        &DiffOptions {
            context: Some(0),
            ..revision(&c.0)
        },
    );
    assert_eq!(paths(&result.files), ["main.rs"]);
    assert!(matches!(result.files[0].kind, ChangeKind::Renamed { .. }));
    assert_eq!(result.files[0].hunks[0].symbol.as_deref(), Some("fn main() {"));
}

/// `context` and `whitespace` reach the reader (`--context`, `-w`).
#[test]
fn context_and_whitespace_reach_the_reader() {
    let (mut fx, _, (c, _)) = plain();
    let has_context = |result: &RevisionDiff| {
        result.files[0].hunks[0]
            .lines
            .iter()
            .any(|line| line.kind == HunkLineKind::Context)
    };
    assert!(has_context(&run(&mut fx, &revision(&c))));
    // Two lines appended below three unchanged ones: context 0 skips the unchanged ones.
    fx.repo.new_change(std::slice::from_ref(&c), &[], &[]).expect("new");
    write(&fx.root, "f.txt", "a\nB\nc\nd\ne\n");
    let (e, _) = commit(&mut fx, "E\n");
    assert!(has_context(&run(&mut fx, &revision(&e))));
    let no_context = DiffOptions {
        context: Some(0),
        ..revision(&e)
    };
    assert!(!has_context(&run(&mut fx, &no_context)));

    fx.repo.new_change(std::slice::from_ref(&c), &[], &[]).expect("new");
    write(&fx.root, "f.txt", "a\nB \nc\n");
    let (d, _) = commit(&mut fx, "D\n");
    let exact = run(&mut fx, &revision(&d));
    let ignoring = run(
        &mut fx,
        &DiffOptions {
            whitespace: Whitespace::IgnoreAllSpace,
            ..revision(&d)
        },
    );
    assert_eq!(exact.files[0].hunks.len(), 1);
    assert!(ignoring.files[0].hunks.is_empty());
    assert_ne!(ignoring.files[0].fingerprint, exact.files[0].fingerprint);
    // The skipped whitespace-only line is listed at `-w`, never at exact or in summary mode.
    let listed: Vec<_> = ignoring.files[0]
        .whitespace_lines
        .iter()
        .map(|line| (line.left, line.right, line.text()))
        .collect();
    assert_eq!(listed, [(Some(2), Some(2), "B \n".to_owned())]);
    assert!(exact.files[0].whitespace_lines.is_empty());
    let summary = run(
        &mut fx,
        &DiffOptions {
            whitespace: Whitespace::IgnoreAllSpace,
            summary: true,
            ..revision(&d)
        },
    );
    assert!(summary.files[0].whitespace_lines.is_empty());
}

/// The git object at `id` (a hex id) removed from the internal git store.
fn remove_object(root: &Path, id: &str) {
    let objects = root.join(".jj/repo/store/git/objects");
    fs::remove_file(objects.join(&id[..2]).join(&id[2..])).expect("remove loose object");
}

/// A store read failing mid-call (a parent commit, a tree for the copy records) is a backend
/// error, not a panic.
#[test]
fn a_missing_object_is_a_backend_error() {
    let (mut fx, _, (c, c_commit)) = plain();
    // `@` moves off C's tree so the pre-verb snapshot never reads it.
    fx.repo.new_change(std::slice::from_ref(&c), &[], &[]).expect("new");
    write(&fx.root, "h.txt", "h\n");
    let (d, _) = commit(&mut fx, "D\n");
    let c_tree = load_head(&fx.root)
        .store()
        .get_commit(&jj_lib::backend::CommitId::try_from_hex(&c_commit.0).expect("hex"))
        .expect("C")
        .tree_ids()
        .as_resolved()
        .expect("resolved tree")
        .hex();
    remove_object(&fx.root, &c_tree);
    let mut repo = Repo::open(&fx.root).expect("reopen");
    let from_to = DiffOptions {
        revisions: DiffRevisions::FromTo {
            from: Some(c.0.clone()),
            to: Some(d.0.clone()),
        },
        ..DiffOptions::default()
    };
    // Fails in `get_copy_records` (`read_tree_for_commit`), before any tree is diffed.
    assert!(matches!(repo.diff(&from_to), Err(MutateError::Backend(_))));
    // D's parent C is gone.
    remove_object(&fx.root, &c_commit.0);
    let mut repo = Repo::open(&fx.root).expect("reopen");
    assert!(matches!(repo.diff(&revision(&d)), Err(MutateError::Backend(_))));
}

/// An unknown symbol is a resolution error, a `--from` resolving to several commits too
/// (`resolve_single_rev`, with the CLI's summary hint); a bad expression a parse error.
#[test]
fn an_unknown_several_or_malformed_revision_is_refused() {
    let (mut fx, _, _) = plain();
    let resolution = |result| {
        let Err(MutateError::RevsetResolutionError { reason, hints }) = result else {
            unreachable!("expected a resolution error, got {result:?}")
        };
        (reason, hints)
    };
    assert_eq!(
        resolution(fx.repo.diff(&revset("yyyyyyyy"))).0,
        "Revision `yyyyyyyy` doesn't exist"
    );
    let from_to = DiffOptions {
        revisions: DiffRevisions::FromTo {
            from: Some("all()".to_owned()),
            to: None,
        },
        ..DiffOptions::default()
    };
    let (reason, hints) = resolution(fx.repo.diff(&from_to));
    assert_eq!(reason, "Revset `all()` resolved to more than one revision");
    let [hint] = hints.as_slice() else {
        unreachable!("one hint: {hints:?}")
    };
    let lines: Vec<&str> = hint.lines().collect();
    assert_eq!(lines[0], "The revset `all()` resolved to these revisions:");
    assert_eq!(lines.len(), 4, "C, A and the root: {hint}");
    assert!(lines[1..].iter().all(|line| line.starts_with("  ") && line.len() > 2));
    assert!(lines[3].starts_with("  zzzzzzzz 00000000"), "the root last: {hint}");
    assert!(matches!(
        fx.repo.diff(&revset("bogus(")),
        Err(MutateError::RevsetParseError { .. })
    ));
}

/// Past five commits the multiple-revisions hint lists five, then `  ...`.
#[test]
fn the_multiple_revisions_hint_lists_five_then_elides() {
    let (mut fx, _, (c, _)) = plain();
    let mut tip = c;
    for n in 0..4 {
        fx.repo.new_change(std::slice::from_ref(&tip), &[], &[]).expect("new");
        tip = commit(&mut fx, &format!("N{n}\n")).0;
    }
    let from_to = DiffOptions {
        revisions: DiffRevisions::FromTo {
            from: Some("all()".to_owned()),
            to: None,
        },
        ..DiffOptions::default()
    };
    let Err(MutateError::RevsetResolutionError { hints, .. }) = fx.repo.diff(&from_to) else {
        unreachable!("several commits are refused")
    };
    let lines: Vec<&str> = hints[0].lines().collect();
    assert_eq!(lines.len(), 7, "heading, five summaries, the ellipsis: {lines:?}");
    assert_eq!(lines[6], "  ...");
    assert!(lines[1..6]
        .iter()
        .all(|line| line.starts_with("  ") && *line != "  ..."));
}

/// `A` adds `a.txt`, `B` (on `A`) `b.txt`, `C` (`@`, on `B`) `c.txt`.
fn linear() -> (Fx, [(ChangeId, CommitId); 3]) {
    let mut fx = init();
    write(&fx.root, "a.txt", "a\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "b.txt", "b\n");
    let b = commit(&mut fx, "B\n");
    fx.repo.new_change(std::slice::from_ref(&b.0), &[], &[]).expect("new");
    write(&fx.root, "c.txt", "c\n");
    let c = commit(&mut fx, "C\n");
    let _ = fx.repo.take_warnings();
    (fx, [a, b, c])
}

/// `-r 'B::C'` diffs B's parent against C, as `--from A --to C` does; the heads pin it.
#[test]
fn a_range_diffs_its_roots_parents_against_its_heads() {
    let (mut fx, [(a, _), (b, _), (c, c_commit)]) = linear();
    let range = run(&mut fx, &revset(&format!("{}::{}", b.0, c.0)));
    assert_eq!(range.commit_ids, [c_commit]);
    assert_eq!(range.from_commit_id, None);
    assert_eq!(paths(&range.files), ["b.txt", "c.txt"]);
    let from_to = run(
        &mut fx,
        &DiffOptions {
            revisions: DiffRevisions::FromTo {
                from: Some(a.0),
                to: Some(c.0),
            },
            ..DiffOptions::default()
        },
    );
    assert_eq!(range.files, from_to.files);
}

/// A set with a gap is refused with the CLI's message and the first missing commit.
#[test]
fn a_set_with_a_gap_is_refused() {
    let (mut fx, [(a, _), (_, b_commit), (c, _)]) = linear();
    let result = fx.repo.diff(&revset(&format!("{} | {}", a.0, c.0)));
    let Err(MutateError::InvalidInput { reason, hints }) = result else {
        unreachable!("a gap is refused: {result:?}")
    };
    assert_eq!(reason, "Cannot diff revsets with gaps in.");
    assert_eq!(
        hints,
        [format!("Revision {} would need to be in the set.", &b_commit.0[..12])]
    );
}

/// Two sibling heads diff their common parent against their merge; an empty set and the whole
/// repo diff from the empty tree.
#[test]
fn siblings_merge_and_empty_or_whole_sets_diff_from_nothing() {
    let mut fx = init();
    write(&fx.root, "a.txt", "a\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "b.txt", "b\n");
    let b = commit(&mut fx, "B\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "c.txt", "c\n");
    let c = commit(&mut fx, "C\n");
    let siblings = run(&mut fx, &revset(&format!("{} | {}", b.0 .0, c.0 .0)));
    // Heads in revset (index) order: the newer C first.
    assert_eq!(siblings.commit_ids, [c.1.clone(), b.1.clone()]);
    assert_eq!(paths(&siblings.files), ["b.txt", "c.txt"]);
    assert!(siblings.files.iter().all(|file| file.kind == ChangeKind::Added));

    let empty = run(&mut fx, &revset("none()"));
    assert!(empty.commit_ids.is_empty());
    assert!(empty.files.is_empty());

    // `root()`, A and B: the root's (absent) parents against the one head B.
    let whole = run(&mut fx, &revset(&format!("all() ~ {}", c.0 .0)));
    assert_eq!(paths(&whole.files), ["a.txt", "b.txt"]);
    assert_eq!(whole.commit_ids, [b.1]);
}

/// A commit id reaches a hidden commit (a rewritten predecessor), as `jj diff -r` does.
#[test]
fn a_hidden_commit_id_diffs_that_commit() {
    let (mut fx, _, (_, c_commit)) = plain();
    let before = run(&mut fx, &revset(&c_commit.0));
    assert_eq!(before.commit_ids, std::slice::from_ref(&c_commit));
    write(&fx.root, "f.txt", "a\nB\nC\n");
    let (_, rewritten) = commit(&mut fx, "C2\n");
    assert_ne!(rewritten, c_commit, "C was rewritten, its old commit hidden");
    let hidden = run(&mut fx, &revset(&c_commit.0));
    assert_eq!(hidden.commit_ids, [c_commit]);
    assert_eq!(hidden.files, before.files);
    assert_ne!(run(&mut fx, &revset(&rewritten.0)).files, before.files);
}

/// Story 10.29: B is rebased (A rewritten) and then changed itself. The interdiff of its old
/// commit against the new one shows only B's own change, as `Repo::interdiff` lists it, while
/// `--from` / `--to` also shows A's; an absent `to` is `@`.
#[test]
fn an_interdiff_shows_only_the_rebased_commits_own_change() {
    let (mut fx, [(a, _), (b, b_old), _]) = linear();
    fx.repo.edit(a).expect("edit A");
    write(&fx.root, "a.txt", "A\n");
    commit(&mut fx, "A\n");
    fx.repo.edit(b.clone()).expect("edit B");
    write(&fx.root, "b.txt", "b2\n");
    let (_, b_new) = commit(&mut fx, "B\n");
    let sides = |interdiff: bool, to: Option<String>| {
        let (from, to) = (Some(b_old.0.clone()), to);
        DiffOptions {
            revisions: if interdiff {
                DiffRevisions::Interdiff { from, to }
            } else {
                DiffRevisions::FromTo { from, to }
            },
            ..DiffOptions::default()
        }
    };
    let inter = run(&mut fx, &sides(true, Some(b_new.0.clone())));
    assert_eq!(inter.commit_ids, std::slice::from_ref(&b_new));
    assert_eq!(inter.from_commit_id, Some(b_old.clone()));
    assert_eq!(paths(&inter.files), ["b.txt"]);
    assert_eq!(
        inter.files[0].hunks[0]
            .lines
            .iter()
            .map(self::sides)
            .collect::<Vec<_>>(),
        [(HunkLineKind::Changed, "b\n".to_owned(), "b2\n".to_owned())]
    );
    let view = fx
        .repo
        .interdiff(
            Some(zanshin_jj::RevisionRef::CommitId(b_old.clone())),
            Some(zanshin_jj::RevisionRef::CommitId(b_new.clone())),
            &[],
        )
        .expect("interdiff");
    let listed: Vec<_> = view
        .file_changes
        .iter()
        .map(|c| c.path.to_str().expect("utf-8"))
        .collect();
    assert_eq!(listed, paths(&inter.files));
    assert_eq!(
        paths(&run(&mut fx, &sides(false, Some(b_new.0.clone()))).files),
        ["a.txt", "b.txt"]
    );
    assert_eq!(run(&mut fx, &sides(true, None)), inter);
}

/// An interdiff's unmatched-paths check covers the parent trees, as `cmd_interdiff` does: P adds
/// `x.txt`, F (on P) deletes it, T is off the root — `x.txt` is only in F's parent tree (not in F,
/// T or F rebased onto T's parent), so it does not warn; a path in no tree does.
#[test]
fn an_interdiff_checks_the_parent_trees_for_unmatched_paths() {
    let mut fx = init();
    write(&fx.root, "x.txt", "x\n");
    let (p, _) = commit(&mut fx, "P\n");
    fx.repo.new_change(std::slice::from_ref(&p), &[], &[]).expect("new");
    fs::remove_file(fx.root.join("x.txt")).expect("remove");
    let (_, f) = commit(&mut fx, "F\n");
    fx.repo
        .new_change(&[ChangeId("z".repeat(32))], &[], &[])
        .expect("new on root");
    write(&fx.root, "t.txt", "t\n");
    let (_, t) = commit(&mut fx, "T\n");
    let _ = fx.repo.take_warnings();
    let with = |path: &str| DiffOptions {
        revisions: DiffRevisions::Interdiff {
            from: Some(f.0.clone()),
            to: Some(t.0.clone()),
        },
        paths: vec![path.to_owned()],
        ..DiffOptions::default()
    };
    run(&mut fx, &with("x.txt"));
    assert!(fx.repo.take_warnings().is_empty(), "x.txt is in F's parent tree");
    run(&mut fx, &with("nowhere.txt"));
    let warnings = fx.repo.take_warnings();
    assert_eq!(warnings.len(), 1);
    assert_eq!(warnings[0].kind, WarningKind::PathsUnmatched);
}

/// An interdiff's description block lists its whitespace-only line at `-w`, and not in summary
/// mode, where the block keeps its hunks.
#[test]
fn an_interdiff_description_lists_whitespace_lines_except_in_summary_mode() {
    let mut fx = init();
    write(&fx.root, "f.txt", "f\n");
    let (_, f) = commit(&mut fx, "a b\n");
    fx.repo
        .new_change(&[ChangeId("z".repeat(32))], &[], &[])
        .expect("new on root");
    write(&fx.root, "f.txt", "f\n");
    let (_, t) = commit(&mut fx, "a  b\n");
    let options = |summary: bool| DiffOptions {
        revisions: DiffRevisions::Interdiff {
            from: Some(f.0.clone()),
            to: Some(t.0.clone()),
        },
        whitespace: Whitespace::IgnoreAllSpace,
        summary,
        ..DiffOptions::default()
    };
    let full = run(&mut fx, &options(false)).description.expect("a block");
    let listed: Vec<_> = full
        .whitespace_lines
        .iter()
        .map(|line| (line.left, line.right, line.text()))
        .collect();
    assert_eq!(listed, [(Some(1), Some(1), "a  b\n".to_owned())]);
    let summary = run(&mut fx, &options(true)).description.expect("a block");
    assert!(summary.whitespace_lines.is_empty());
    assert_eq!(summary.hunks, full.hunks, "hunks kept");
}

/// An interdiff with neither side is refused with `Repo::interdiff`'s wording before the snapshot.
#[test]
fn an_interdiff_without_sides_is_refused_before_the_snapshot() {
    let (mut fx, _, _) = plain();
    let head = head_op(&fx.root);
    write(&fx.root, "f.txt", "dirty\n");
    let result = fx.repo.diff(&DiffOptions {
        revisions: DiffRevisions::Interdiff { from: None, to: None },
        ..DiffOptions::default()
    });
    let Err(MutateError::InvalidInput { reason, .. }) = result else {
        unreachable!("both sides absent is refused: {result:?}")
    };
    assert_eq!(reason, "at least one of `from` or `to` is required");
    assert_eq!(head_op(&fx.root), head, "no snapshot");
}

fn created(text: &str) -> DiffOptions {
    DiffOptions {
        revisions: DiffRevisions::Created(text.to_owned()),
        ..DiffOptions::default()
    }
}

/// Story 10.29 closing run: a created commit is `show_inter_diff` with no predecessors — its
/// parent tree against its tree WITHOUT copy records (a rename is a removal plus an addition),
/// with a description block `""` → its description that ignores `paths` and keeps its hunks in
/// summary mode. `jj diff`'s forms have no block.
#[test]
fn a_created_commit_diffs_without_copy_records_and_with_its_description() {
    let mut fx = init();
    write(&fx.root, "old.txt", "x\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    fs::remove_file(fx.root.join("old.txt")).expect("rm");
    write(&fx.root, "new.txt", "x\n");
    let (c, c_commit) = commit(&mut fx, "C\n\nbody\n");
    let result = run(&mut fx, &created(&c_commit.0));
    assert_eq!(result.commit_ids, std::slice::from_ref(&c_commit));
    assert_eq!(result.from_commit_id, None);
    assert_eq!(paths(&result.files), ["new.txt", "old.txt"]);
    assert_eq!(result.files[0].kind, ChangeKind::Added);
    assert_eq!(result.files[1].kind, ChangeKind::Removed);
    let description = result.description.clone().expect("a description block");
    assert_eq!(description.path, "JJ-COMMIT-DESCRIPTION");
    assert_eq!(description.kind, ChangeKind::Modified);
    assert!(description.sections.is_empty());
    assert_eq!((description.removed, description.added), (0, 3));
    assert_eq!(description.left_line_count, 0, "no old description");
    assert_eq!(
        shown(&description.hunks[0].lines),
        [
            (HunkLineKind::Added, "C\n".into()),
            (HunkLineKind::Added, "\n".into()),
            (HunkLineKind::Added, "body\n".into())
        ]
    );
    assert_eq!(description.hunks[0].symbol, None);

    let filtered = run(
        &mut fx,
        &DiffOptions {
            paths: vec!["old.txt".to_owned()],
            summary: true,
            ..created(&c.0)
        },
    );
    assert_eq!(paths(&filtered.files), ["old.txt"]);
    assert!(filtered.files[0].hunks.is_empty());
    assert_eq!(filtered.description, Some(description), "not filtered, hunks kept");

    // `jj diff -r` keeps the rename and has no block.
    let plain = run(&mut fx, &revision(&c));
    assert!(matches!(
        plain.files[..],
        [FileDiff {
            kind: ChangeKind::Renamed { .. },
            ..
        }]
    ));
    assert_eq!(plain.description, None);
}

/// A created commit with no description has no block; a revision that resolves to no commit is
/// refused as `resolve_single_rev` refuses it.
#[test]
fn a_created_commit_without_description_has_no_block() {
    let (mut fx, _, (c, _)) = plain();
    fx.repo
        .new_change(std::slice::from_ref(&c), &[], &[])
        .expect("new on C");
    let _ = fx.repo.take_warnings();
    let result = run(&mut fx, &created("@"));
    assert!(result.files.is_empty());
    assert_eq!(result.description, None);
    let refused = fx.repo.diff(&created("none()"));
    assert!(
        matches!(refused, Err(MutateError::RevsetResolutionError { .. })),
        "{refused:?}"
    );
}

/// The description block takes the call's context (context 0 skips unchanged lines the default
/// shows) and the generic language: the skipped range carries its unindented `Title …` line.
#[test]
fn the_description_block_takes_the_context_and_the_generic_symbol() {
    let (mut fx, _, (c, _)) = plain();
    let body = "Title of the change\n\n  one\n  two\n  three\n  four\n  five\n  six\n";
    fx.repo.describe(c.clone(), body).expect("describe");
    let (_, before) = wc(&fx.root);
    fx.repo
        .describe(c.clone(), &format!("{body}  seven\n"))
        .expect("describe");
    let (_, after) = wc(&fx.root);
    let inter = |context: Option<usize>| DiffOptions {
        revisions: DiffRevisions::Interdiff {
            from: Some(before.0.clone()),
            to: Some(after.0.clone()),
        },
        context,
        ..DiffOptions::default()
    };
    let wide = run(&mut fx, &inter(None)).description.expect("a description block");
    let narrow = run(&mut fx, &inter(Some(0))).description.expect("a description block");
    let shown = |block: &FileDiff| block.hunks.iter().map(|hunk| hunk.lines.len()).sum::<usize>();
    assert!(shown(&narrow) < shown(&wide), "{narrow:?} / {wide:?}");
    assert_eq!(narrow.hunks[0].symbol.as_deref(), Some("Title of the change"));
    assert_eq!(wide.hunks[0].symbol.as_deref(), Some("Title of the change"));
    assert!(wide.whitespace_lines.is_empty());
    // At `-w` the block lists its re-indented line too.
    fx.repo
        .describe(c.clone(), &format!("{}  seven\n", body.replace("  one", "    one")))
        .expect("describe");
    let (_, reindented) = wc(&fx.root);
    let ignoring = DiffOptions {
        revisions: DiffRevisions::Interdiff {
            from: Some(after.0.clone()),
            to: Some(reindented.0.clone()),
        },
        whitespace: Whitespace::IgnoreAllSpace,
        ..DiffOptions::default()
    };
    let block = run(&mut fx, &ignoring).description.expect("a description block");
    assert!(block.hunks.is_empty());
    let listed: Vec<_> = block
        .whitespace_lines
        .iter()
        .map(|line| (line.left, line.right, line.text()))
        .collect();
    assert_eq!(listed, [(Some(3), Some(3), "    one\n".to_owned())]);
}

/// A body-only describe: no file changes, the description block shows the changed lines; a
/// rewrite that keeps the description has none.
#[test]
fn an_interdiff_shows_a_changed_description() {
    let (mut fx, _, (c, c_old)) = plain();
    fx.repo.describe(c.clone(), "C\n\nbody\n").expect("describe");
    let (_, c_new) = wc(&fx.root);
    let inter = |from: &CommitId, to: &CommitId| DiffOptions {
        revisions: DiffRevisions::Interdiff {
            from: Some(from.0.clone()),
            to: Some(to.0.clone()),
        },
        ..DiffOptions::default()
    };
    let described = run(&mut fx, &inter(&c_old, &c_new));
    assert!(described.files.is_empty());
    let block = described.description.expect("a description block");
    assert_eq!((block.removed, block.added), (0, 2));
    assert_eq!(block.left_line_count, 1, "the old description's lines");
    let expected = [
        (HunkLineKind::Context, "C\n".to_owned()),
        (HunkLineKind::Added, "\n".to_owned()),
        (HunkLineKind::Added, "body\n".to_owned()),
    ];
    assert_eq!(shown(&block.hunks[0].lines), expected);
    // At context 0 the one unchanged line is still shown: it is one line longer than the context.
    let narrow = run(
        &mut fx,
        &DiffOptions {
            context: Some(0),
            ..inter(&c_old, &c_new)
        },
    );
    assert_eq!(
        shown(&narrow.description.expect("a description block").hunks[0].lines),
        expected,
        "the CLI's context rule reaches the block"
    );
    assert_eq!(run(&mut fx, &inter(&c_new, &c_new)).description, None);
    let from_to = DiffOptions {
        revisions: DiffRevisions::FromTo {
            from: Some(c_old.0.clone()),
            to: Some(c_new.0.clone()),
        },
        ..DiffOptions::default()
    };
    assert_eq!(run(&mut fx, &from_to).description, None);
}

/// Revset texts resolve to the one commit each denotes: `-r @-`, `--from @-- --to @-`.
#[test]
fn revset_texts_resolve_to_their_commit() {
    let (mut fx, (a, a_commit), _) = plain();
    let parent = run(&mut fx, &revset("@-"));
    assert_eq!(parent.commit_ids, std::slice::from_ref(&a_commit));
    assert_eq!(parent, run(&mut fx, &revision(&a)));
    let from_to = run(
        &mut fx,
        &DiffOptions {
            revisions: DiffRevisions::FromTo {
                from: Some("@--".to_owned()),
                to: Some("@-".to_owned()),
            },
            ..DiffOptions::default()
        },
    );
    assert_eq!(from_to.commit_ids, [a_commit]);
    assert_eq!(from_to.from_commit_id, Some(CommitId("0".repeat(40))));
    assert_eq!(from_to.files, parent.files);
}

/// `line 1\n` … `line <count>\n`.
fn numbered(count: u32) -> String {
    (1..=count).map(|n| format!("line {n}\n")).collect::<Vec<_>>().concat()
}

/// Story 10.43: `A` adds the 30-line `f.txt` and the binary `bin.dat`; `C` (`@`, on `A`) changes
/// lines 5 and 25 of `f.txt` and the binary file, and adds `new.txt`.
fn long() -> (Fx, (ChangeId, CommitId), (ChangeId, CommitId)) {
    let mut fx = init();
    write(&fx.root, "f.txt", &numbered(30));
    write(&fx.root, "bin.dat", "a\0\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    let changed = numbered(30)
        .replace("line 5\n", "line five\n")
        .replace("line 25\n", "line twenty-five\n");
    write(&fx.root, "f.txt", &changed);
    write(&fx.root, "bin.dat", "b\0\n");
    write(&fx.root, "new.txt", "n\n");
    let c = commit(&mut fx, "C\n");
    let _ = fx.repo.take_warnings();
    (fx, a, c)
}

fn lines_of(revisions: DiffRevisions, path: &str, range: std::ops::Range<u32>) -> DiffLinesOptions {
    DiffLinesOptions {
        revisions,
        path: path.to_owned(),
        range,
        ..DiffLinesOptions::default()
    }
}

/// Each line's numbers and text.
fn numbers(lines: &[HunkLine]) -> Vec<(Option<u32>, Option<u32>, String)> {
    lines.iter().map(|line| (line.left, line.right, line.text())).collect()
}

/// `left_line_count` counts the left side's lines: 0 for an added file and a binary one.
#[test]
fn left_line_count_counts_the_left_side() {
    let (mut fx, _, (c, _)) = long();
    let result = run(&mut fx, &revision(&c));
    let count = |path: &str| {
        result
            .files
            .iter()
            .find(|file| file.path == path)
            .expect("listed")
            .left_line_count
    };
    assert_eq!(count("f.txt"), 30);
    assert_eq!(count("new.txt"), 0, "no left side");
    assert_eq!(count("bin.dat"), 0, "binary");
}

/// Under the default config (no inline limit splits a line), the read's lines are exactly the
/// context lines of a diff with unlimited context, for the whole left range; a part of the range keeps its lines, a range past the end is clipped.
#[test]
fn diff_lines_are_the_context_lines_of_an_unlimited_diff() {
    let (mut fx, _, (c, _)) = long();
    let whole = fx
        .repo
        .diff_lines(&lines_of(DiffRevisions::Revision(Some(c.0.clone())), "f.txt", 0..30))
        .expect("diff_lines");
    let full = run(
        &mut fx,
        &DiffOptions {
            paths: vec!["f.txt".to_owned()],
            context: Some(1000),
            ..revision(&c)
        },
    );
    let context: Vec<HunkLine> = full.files[0]
        .hunks
        .iter()
        .flat_map(|hunk| hunk.lines.iter().cloned())
        .filter(|line| line.kind == HunkLineKind::Context)
        .collect();
    assert_eq!(whole, context);
    assert_eq!(whole.len(), 28, "every line but the two changed ones");

    let middle = fx
        .repo
        .diff_lines(&lines_of(DiffRevisions::Revision(Some(c.0.clone())), "f.txt", 2..6))
        .expect("diff_lines");
    assert_eq!(
        numbers(&middle),
        [
            (Some(3), Some(3), "line 3\n".to_owned()),
            (Some(4), Some(4), "line 4\n".to_owned()),
            (Some(6), Some(6), "line 6\n".to_owned()),
        ]
    );
    let past = fx
        .repo
        .diff_lines(&lines_of(DiffRevisions::Revision(Some(c.0.clone())), "f.txt", 28..100))
        .expect("diff_lines");
    assert_eq!(
        numbers(&past),
        [
            (Some(29), Some(29), "line 29\n".to_owned()),
            (Some(30), Some(30), "line 30\n".to_owned()),
        ]
    );
    // An added file has no context; a path the diff does not list gives nothing.
    for path in ["new.txt", "nope.txt", "f"] {
        let none = fx
            .repo
            .diff_lines(&lines_of(DiffRevisions::Revision(Some(c.0.clone())), path, 0..30))
            .expect("diff_lines");
        assert!(none.is_empty(), "{path}: {none:?}");
    }
}

/// Every revision form reads as `Repo::diff` reads it; an interdiff without sides and an unknown
/// revision are refused as the diff refuses them.
#[test]
fn diff_lines_take_every_revision_form() {
    let (mut fx, (a, _), (c, c_commit)) = long();
    let expected = fx
        .repo
        .diff_lines(&lines_of(DiffRevisions::Revision(None), "f.txt", 10..14))
        .expect("diff_lines");
    assert_eq!(expected.len(), 4);
    let forms = [
        DiffRevisions::Revision(Some(c.0.clone())),
        DiffRevisions::FromTo {
            from: Some(a.0.clone()),
            to: Some(c.0.clone()),
        },
        DiffRevisions::Interdiff {
            from: Some(a.0.clone()),
            to: Some(c.0.clone()),
        },
        DiffRevisions::Created(c_commit.0.clone()),
    ];
    for form in forms {
        let lines = fx
            .repo
            .diff_lines(&lines_of(form.clone(), "f.txt", 10..14))
            .expect("diff_lines");
        assert_eq!(lines, expected, "{form:?}");
    }
    let refused = fx.repo.diff_lines(&lines_of(
        DiffRevisions::Interdiff { from: None, to: None },
        "f.txt",
        0..30,
    ));
    assert!(matches!(refused, Err(MutateError::InvalidInput { .. })), "{refused:?}");
    let unknown = fx.repo.diff_lines(&lines_of(
        DiffRevisions::Revision(Some("yyyyyyyy".to_owned())),
        "f.txt",
        0..30,
    ));
    assert!(
        matches!(unknown, Err(MutateError::RevsetResolutionError { .. })),
        "{unknown:?}"
    );
}

/// A renamed file is read at its source: its unchanged lines come from the old path.
#[test]
fn diff_lines_read_a_rename_at_its_source() {
    let mut fx = init();
    write(&fx.root, "old.txt", &numbered(10));
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    fs::remove_file(fx.root.join("old.txt")).expect("rm");
    write(&fx.root, "new.txt", &numbered(10).replace("line 5\n", "line five\n"));
    let c = commit(&mut fx, "C\n");
    let lines = fx
        .repo
        .diff_lines(&lines_of(DiffRevisions::Revision(Some(c.0 .0)), "new.txt", 0..10))
        .expect("diff_lines");
    let expected: Vec<_> = (1..=10)
        .filter(|n| *n != 5)
        .map(|n| (Some(n), Some(n), format!("line {n}\n")))
        .collect();
    assert_eq!(numbers(&lines), expected);
}

/// At `-w` a whitespace-only pair is a context line with the CLI's marks; at exact it is changed
/// and not returned.
#[test]
fn diff_lines_ignoring_whitespace_return_whitespace_only_pairs() {
    let mut fx = init();
    write(&fx.root, "f.txt", "a\n  b\nc\nd\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "f.txt", "a\nb\nc\nD\n");
    let c = commit(&mut fx, "C\n");
    let read = |fx: &mut Fx, whitespace: Whitespace| {
        fx.repo
            .diff_lines(&DiffLinesOptions {
                whitespace,
                ..lines_of(DiffRevisions::Revision(Some(c.0 .0.clone())), "f.txt", 0..4)
            })
            .expect("diff_lines")
    };
    let ignoring = read(&mut fx, Whitespace::IgnoreAllSpace);
    assert_eq!(
        ignoring.iter().map(|line| line.left).collect::<Vec<_>>(),
        [Some(1), Some(2), Some(3)]
    );
    assert_eq!(
        sides(&ignoring[1]),
        (HunkLineKind::Context, "  b\n".to_owned(), "b\n".to_owned())
    );
    assert!(ignoring[1]
        .segments
        .iter()
        .any(|segment| segment.kind == SegmentKind::Removed));
    let exact = read(&mut fx, Whitespace::Exact);
    assert_eq!(
        exact.iter().map(|line| line.left).collect::<Vec<_>>(),
        [Some(1), Some(3)]
    );
}

/// `diff.color-words.max-inline-alternation = 0` shows every changed line of `jj diff` as a
/// removed and an added line, but an unchanged line read at `-w` still pairs its two sides: each
/// line carries both its numbers.
#[test]
fn diff_lines_without_an_inline_limit_keep_both_numbers() {
    let mut fx = init();
    fs::write(
        fx.root.join(".jj").join("repo").join("config.toml"),
        "[diff.color-words]\nmax-inline-alternation = 0\n",
    )
    .expect("repo config");
    write(&fx.root, "f.txt", "a\n  b\nc\nd\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "f.txt", "a\nb\nc\nD\n");
    let c = commit(&mut fx, "C\n");
    let lines = fx
        .repo
        .diff_lines(&DiffLinesOptions {
            whitespace: Whitespace::IgnoreAllSpace,
            ..lines_of(DiffRevisions::Revision(Some(c.0 .0)), "f.txt", 0..4)
        })
        .expect("diff_lines");
    assert_eq!(
        lines.iter().map(|line| (line.left, line.right)).collect::<Vec<_>>(),
        [(Some(1), Some(1)), (Some(2), Some(2)), (Some(3), Some(3))]
    );
}

/// A file whose only change is whitespace has no hunk at `-w`, so `jj diff -w` prints no context
/// for it and the read returns nothing.
#[test]
fn diff_lines_of_a_whitespace_only_change_at_w_are_empty() {
    let mut fx = init();
    write(&fx.root, "f.txt", "a\n  b\nc\n");
    let a = commit(&mut fx, "A\n");
    fx.repo.new_change(std::slice::from_ref(&a.0), &[], &[]).expect("new");
    write(&fx.root, "f.txt", "a\nb\nc\n");
    let c = commit(&mut fx, "C\n");
    let lines = fx
        .repo
        .diff_lines(&DiffLinesOptions {
            whitespace: Whitespace::IgnoreAllSpace,
            ..lines_of(DiffRevisions::Revision(Some(c.0 .0.clone())), "f.txt", 0..3)
        })
        .expect("diff_lines");
    assert!(lines.is_empty(), "{lines:?}");
}
