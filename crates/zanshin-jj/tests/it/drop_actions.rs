// SPDX-License-Identifier: MIT

//! Story 9.31 — `Repo::drop_actions` / `Repo::change_actions`: the I/O matrix of the spec, one
//! test per row, plus the agreement witnesses — for every row of a SHIPPED verb (squash, the merge
//! `new`, split, the seven card-menu rows, and since the follow-on restore, absorb and interdiff),
//! the verb run right after the query on the same fixture answers exactly as the row said. The
//! follow-on's rows (`rebase -b`, `revert`, `restore`, `absorb`, `interdiff`) follow the shipped
//! ones at every location.
//!
//! The fixture is a non-colocated Git-backed repo built in-test with Zanshin's own verbs:
//! `root → A (a.txt) → B (b.txt, f) → C (c.txt)`, and `D (d.txt)` a second child of `A` (`@`),
//! descriptions `A\n` … `D\n`. `immutable_heads()` is set per test through the repo config.

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use jj_lib::commit::Commit;
use jj_lib::object_id::ObjectId as _;
use jj_lib::op_store::RefTarget;
use jj_lib::ref_name::{RefName, WorkspaceName};
use jj_lib::repo::{ReadonlyRepo, Repo as _};
use tempfile::TempDir;
use zanshin_jj::{
    ActionOutcome, ActionStatus, Backend, ChangeId, DropLocation, DropSource, DropVerb, MutateError, PreconditionError,
    Repo, SplitOptions, SquashOptions,
};

const UNKNOWN: &str = "qpvuntsmwlqtpvuntsmwlqtpvuntsm";
const SPLIT_NO_PATHS: &str =
    "split needs paths or a selected tree: the CLI's interactive default without paths is the selected tree (select_tree)";

struct Fx {
    _tmp: TempDir,
    root: PathBuf,
    repo: Repo,
    a: ChangeId,
    b: ChangeId,
    c: ChangeId,
    d: ChangeId,
    zero: ChangeId,
}

fn load(root: &Path) -> Arc<ReadonlyRepo> {
    let workspace = test_helpers::load_workspace(
        &test_helpers::test_settings(),
        root,
        &jj_lib::default_backend_factories::default_backend_factories(),
        &jj_lib::default_backend_factories::default_working_copy_factories(),
    )
    .expect("load workspace");
    pollster::block_on(workspace.load_at_head()).expect("load head")
}

fn change_id(commit: &Commit) -> ChangeId {
    ChangeId(commit.change_id().reverse_hex())
}

fn wc(root: &Path) -> ChangeId {
    let repo = load(root);
    let id = repo
        .view()
        .get_wc_commit_id(WorkspaceName::new("default"))
        .expect("@")
        .clone();
    change_id(&repo.store().get_commit(&id).expect("@ commit"))
}

/// The full hex commit id of `id`'s one visible commit.
fn hex(root: &Path, id: &ChangeId) -> String {
    let repo = load(root);
    let jj_id = jj_lib::backend::ChangeId::try_from_reverse_hex(&id.0).expect("reverse hex");
    let targets = pollster::block_on(repo.resolve_change_id(&jj_id))
        .expect("index")
        .expect("known change");
    let visible = targets.into_visible().expect("visible");
    let [commit_id] = visible.as_slice() else {
        panic!("divergent {id:?}");
    };
    commit_id.hex()
}

fn head_op(root: &Path) -> String {
    load(root).op_id().hex()
}

/// The base history; `immutable` names the change `immutable_heads()` is set to, if any.
fn base(immutable: Option<fn(&Fx) -> &ChangeId>) -> Fx {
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
    fs::write(root.join(".jj").join("repo").join("config.toml"), "").expect("repo config");
    let mut repo = Repo::open(&root).expect("open");
    let step = |repo: &mut Repo, paths: &[&str], description: &str| -> ChangeId {
        for path in paths {
            fs::write(root.join(path), format!("{path}\n")).expect("write");
        }
        let at = wc(&root);
        repo.describe(at.clone(), description).expect("describe");
        at
    };
    let a = step(&mut repo, &["a.txt"], "A\n");
    repo.new_change(std::slice::from_ref(&a), &[], &[]).expect("new");
    let b = step(&mut repo, &["b.txt", "f"], "B\n");
    repo.new_change(std::slice::from_ref(&b), &[], &[]).expect("new");
    let c = step(&mut repo, &["c.txt"], "C\n");
    repo.new_change(std::slice::from_ref(&a), &[], &[]).expect("new");
    let d = step(&mut repo, &["d.txt"], "D\n");
    let zero = change_id(&pollster::block_on(load(&root).store().root_commit()));
    let mut fx = Fx {
        _tmp: tmp,
        root,
        repo,
        a,
        b,
        c,
        d,
        zero,
    };
    if let Some(pick) = immutable {
        let config = format!("[revset-aliases]\n\"immutable_heads()\" = \"{}\"\n", pick(&fx).0);
        fs::write(fx.root.join(".jj").join("repo").join("config.toml"), config).expect("repo config");
        fx.repo = Repo::open(&fx.root).expect("reopen");
    }
    let _ = fx.repo.take_warnings();
    fx
}

fn onto(ids: &[&ChangeId]) -> DropLocation {
    DropLocation {
        onto: ids.iter().map(|id| (*id).clone()).collect(),
        ..DropLocation::default()
    }
}

fn after(ids: &[&ChangeId]) -> DropLocation {
    DropLocation {
        insert_after: ids.iter().map(|id| (*id).clone()).collect(),
        ..DropLocation::default()
    }
}

fn before(ids: &[&ChangeId]) -> DropLocation {
    DropLocation {
        insert_before: ids.iter().map(|id| (*id).clone()).collect(),
        ..DropLocation::default()
    }
}

/// An outcome in comparable form: status, the refusal's `Debug` without its hints (Story 9.56 —
/// [`a_refused_row_carries_the_verbs_hints`] pins those), the two flags.
#[derive(Debug, Clone, PartialEq, Eq)]
struct Row {
    status: ActionStatus,
    refusal: Option<String>,
    combined: bool,
    backwards: bool,
}

/// `e`'s `Debug` with the site-computed hints of `Immutable` / `InvalidInput` left out.
fn sans_hints(e: &MutateError) -> String {
    match e {
        MutateError::Immutable { commit_id, .. } => format!(
            "{:?}",
            MutateError::Immutable {
                commit_id: commit_id.clone(),
                hints: Vec::new(),
            }
        ),
        MutateError::InvalidInput { reason, .. } => format!("{:?}", invalid(reason.clone())),
        other => format!("{other:?}"),
    }
}

fn row(outcome: &ActionOutcome) -> Row {
    Row {
        status: outcome.status,
        refusal: outcome.refusal.as_ref().map(sans_hints),
        combined: outcome.combined_description_needed,
        backwards: outcome.moves_backwards,
    }
}

fn available() -> Row {
    Row {
        status: ActionStatus::Available,
        refusal: None,
        combined: false,
        backwards: false,
    }
}

fn combined() -> Row {
    Row {
        combined: true,
        ..available()
    }
}

fn backwards() -> Row {
    Row {
        backwards: true,
        ..available()
    }
}

fn no_op() -> Row {
    Row {
        status: ActionStatus::NoOp,
        ..available()
    }
}

fn refused(e: &MutateError) -> Row {
    Row {
        status: ActionStatus::Refused,
        refusal: Some(format!("{e:?}")),
        ..available()
    }
}

fn invalid(reason: impl Into<String>) -> MutateError {
    MutateError::InvalidInput {
        reason: reason.into(),
        hints: Vec::new(),
    }
}

fn imm(fx: &Fx, id: &ChangeId) -> MutateError {
    MutateError::Immutable {
        commit_id: hex(&fx.root, id),
        hints: Vec::new(),
    }
}

fn not_found(id: &str) -> MutateError {
    MutateError::ChangeNotFound { id: id.to_owned() }
}

fn short(fx: &Fx, id: &ChangeId) -> String {
    hex(&fx.root, id)[..12].to_owned()
}

/// Runs the query, checks it wrote no operation and left no warning but those every call starts
/// with, and returns its rows.
fn query(fx: &mut Fx, source: &DropSource, locations: &[DropLocation]) -> Vec<(DropVerb, usize, Row)> {
    let before = head_op(&fx.root);
    let actions = fx.repo.drop_actions(source, locations).expect("drop_actions");
    assert_eq!(head_op(&fx.root), before, "the query writes no operation");
    let warnings = fx.repo.take_warnings();
    fx.repo.status().expect("status");
    assert_eq!(warnings, fx.repo.take_warnings(), "row warnings are discarded");
    actions
        .actions
        .iter()
        .map(|a| (a.verb, a.location, row(&a.outcome)))
        .collect()
}

fn change(id: &ChangeId) -> DropSource {
    DropSource::Change(id.clone())
}

#[test]
fn a_change_dropped_onto_its_parent() {
    let mut fx = base(None);
    let (a, b) = (fx.a.clone(), fx.b.clone());
    let rows = query(&mut fx, &change(&b), &[onto(&[&a])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, no_op()),
            (DropVerb::RebaseRevisions, 0, available()),
            (DropVerb::Squash, 0, combined()),
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, available()),
            // B only adds files, which have no destination to absorb into.
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

/// `D` is a leaf on `A`: `-r` moves nothing either (no children to rebase), so both rebase rows
/// are no-ops.
#[test]
fn a_leaf_dropped_onto_its_parent_is_a_no_op_for_both_rebase_rows() {
    let mut fx = base(None);
    let (a, d) = (fx.a.clone(), fx.d.clone());
    let rows = query(&mut fx, &change(&d), &[onto(&[&a])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, no_op()),
            (DropVerb::RebaseRevisions, 0, no_op()),
            (DropVerb::Squash, 0, combined()),
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, available()),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

#[test]
fn a_change_dropped_onto_its_descendant() {
    let mut fx = base(None);
    let (b, c) = (fx.b.clone(), fx.c.clone());
    let descendant = invalid(format!(
        "Cannot rebase {} onto descendant {}",
        short(&fx, &b),
        short(&fx, &c)
    ));
    let rows = query(&mut fx, &change(&b), &[onto(&[&c])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, refused(&descendant)),
            (DropVerb::RebaseRevisions, 0, available()),
            (DropVerb::Squash, 0, combined()),
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            // `C..B` is empty: no revisions to rebase.
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, available()),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

#[test]
fn a_change_dropped_onto_itself() {
    let mut fx = base(None);
    let b = fx.b.clone();
    let itself = invalid(format!("Cannot rebase {} onto itself", short(&fx, &b)));
    let rows = query(&mut fx, &change(&b), &[onto(&[&b])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, refused(&itself)),
            (DropVerb::RebaseRevisions, 0, refused(&itself)),
            (DropVerb::Squash, 0, no_op()),
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            // The same tree: nothing to restore.
            (DropVerb::Restore, 0, no_op()),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

#[test]
fn a_change_dropped_onto_the_root() {
    let mut fx = base(None);
    let (b, zero) = (fx.b.clone(), fx.zero.clone());
    let root_imm = imm(&fx, &zero);
    let rows = query(&mut fx, &change(&b), &[onto(&[&zero])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, available()),
            (DropVerb::RebaseRevisions, 0, available()),
            (DropVerb::Squash, 0, refused(&root_imm)),
            // jj-lib 0.47 drops the root from the merge (jj #8076): a `new` on B.
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            // `roots(root..B)` is A, already on the root.
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, refused(&root_imm)),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

#[test]
fn an_immutable_change_dropped_elsewhere() {
    let mut fx = base(Some(|fx| &fx.a));
    let (a, d) = (fx.a.clone(), fx.d.clone());
    let a_imm = imm(&fx, &a);
    let rows = query(&mut fx, &change(&a), &[onto(&[&d])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, refused(&a_imm)),
            (DropVerb::RebaseRevisions, 0, refused(&a_imm)),
            (DropVerb::Squash, 0, refused(&a_imm)),
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            // `D..A` is empty: A is already an ancestor of D.
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, available()),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

#[test]
fn the_root_dropped_onto_a_change() {
    let mut fx = base(None);
    let (a, zero) = (fx.a.clone(), fx.zero.clone());
    let root_imm = imm(&fx, &zero);
    let rows = query(&mut fx, &change(&zero), &[onto(&[&a])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, refused(&root_imm)),
            (DropVerb::RebaseRevisions, 0, refused(&root_imm)),
            (DropVerb::Squash, 0, refused(&root_imm)),
            // jj-lib 0.47 drops the root from the merge (jj #8076): a `new` on A.
            (DropVerb::NewMerge, 0, available()),
            (
                DropVerb::Duplicate,
                0,
                refused(&invalid("Cannot duplicate the root commit"))
            ),
            (DropVerb::RebaseBranch, 0, no_op()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, available()),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

/// A merge with the root among the new parents: since jj-lib 0.47 the Git backend drops the root
/// instead of refusing the write (jj #8076), so every row that writes it is available.
#[test]
fn a_change_dropped_onto_the_root_and_another_change_drops_the_root_parent() {
    let mut fx = base(None);
    let (b, d, zero) = (fx.b.clone(), fx.d.clone(), fx.zero.clone());
    let rows = query(&mut fx, &change(&b), &[onto(&[&zero, &d])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseSource, 0, available()),
            (DropVerb::RebaseRevisions, 0, available()),
            (DropVerb::NewMerge, 0, available()),
            (DropVerb::Duplicate, 0, available()),
            (DropVerb::RebaseBranch, 0, available()),
            (DropVerb::Revert, 0, available()),
        ]
    );
}

/// The plans of a squash row (unmatched path) and a split row (everything selected) record
/// warnings; the query discards them, while the verbs with the same arguments report them.
#[test]
fn a_rows_plan_warnings_are_discarded_but_the_verb_reports_them() {
    let mut fx = base(None);
    let (a, b) = (fx.a.clone(), fx.b.clone());
    let unmatched = DropSource::Selection {
        change: b.clone(),
        paths: vec!["nope".to_owned()],
    };
    let everything = DropSource::Selection {
        change: b.clone(),
        paths: vec!["b.txt".to_owned(), "f".to_owned()],
    };
    // `query` asserts that the call's warnings are empty.
    assert_eq!(query(&mut fx, &unmatched, &[onto(&[&a])]).len(), 1);
    assert_eq!(query(&mut fx, &everything, &[after(&[&a])]).len(), 1);

    fx.repo.squash(&squash_into(&b, &a, &["nope"])).expect("squash");
    let kinds: Vec<_> = fx.repo.take_warnings().into_iter().map(|w| w.kind).collect();
    assert!(kinds.contains(&zanshin_jj::WarningKind::PathsUnmatched), "{kinds:?}");
    let options = SplitOptions {
        revision: Some(b),
        paths: vec!["b.txt".to_owned(), "f".to_owned()],
        insert_after: Some(vec![a]),
        ..SplitOptions::default()
    };
    fx.repo.split(&options).expect("split");
    let kinds: Vec<_> = fx.repo.take_warnings().into_iter().map(|w| w.kind).collect();
    assert!(kinds.contains(&zanshin_jj::WarningKind::SplitAllSelected), "{kinds:?}");
}

/// A bad revset-alias entry warns in the precondition; both queries return exactly that warning,
/// while the rows that resolve the immutable set again record nothing more.
#[test]
fn the_preconditions_warnings_are_the_queries_warnings() {
    let mut fx = base(None);
    fs::write(
        fx.root.join(".jj").join("repo").join("config.toml"),
        "[revset-aliases]\n'bad(' = 'x'\n",
    )
    .expect("repo config");
    fx.repo = Repo::open(&fx.root).expect("reopen");
    let _ = fx.repo.take_warnings();
    let kinds = |repo: &mut Repo| -> Vec<_> { repo.take_warnings().into_iter().map(|w| w.kind).collect() };
    let (a, b) = (fx.a.clone(), fx.b.clone());

    fx.repo.status().expect("status");
    let expected = kinds(&mut fx.repo);
    assert_eq!(expected, [zanshin_jj::WarningKind::ConfigAliasInvalid]);
    fx.repo
        .drop_actions(&change(&b), &[onto(&[&a]), after(&[&a])])
        .expect("drop_actions");
    assert_eq!(kinds(&mut fx.repo), expected);
    fx.repo.change_actions(&b).expect("change_actions");
    assert_eq!(kinds(&mut fx.repo), expected);
}

/// With a signer that always fails, a rebase row's dry run still answers: the query's head
/// drops signing, while the verbs themselves sign (and fail) as configured.
#[test]
fn the_rebase_dry_run_never_invokes_the_signer() {
    let mut fx = base(None);
    fs::write(
        fx.root.join(".jj").join("repo").join("config.toml"),
        "[signing]\nbehavior = \"force\"\nbackend = \"ssh\"\nkey = \"none\"\n\n[signing.backends.ssh]\nprogram = \"false\"\n",
    )
    .expect("repo config");
    fx.repo = Repo::open(&fx.root).expect("reopen");
    let _ = fx.repo.take_warnings();
    let (a, b, d) = (fx.a.clone(), fx.b.clone(), fx.d.clone());

    let rows = query(&mut fx, &change(&b), &[onto(&[&d]), onto(&[&a])]);
    assert_eq!(
        rows.iter()
            .filter(|(verb, _, _)| matches!(
                verb,
                DropVerb::RebaseSource | DropVerb::RebaseRevisions | DropVerb::RebaseBranch
            ))
            .map(|(verb, index, row)| (*verb, *index, row.status))
            .collect::<Vec<_>>(),
        [
            (DropVerb::RebaseSource, 0, ActionStatus::Available),
            (DropVerb::RebaseRevisions, 0, ActionStatus::Available),
            (DropVerb::RebaseBranch, 0, ActionStatus::Available),
            (DropVerb::RebaseSource, 1, ActionStatus::NoOp),
            (DropVerb::RebaseRevisions, 1, ActionStatus::Available),
            (DropVerb::RebaseBranch, 1, ActionStatus::NoOp),
        ]
    );
    assert!(
        fx.repo.new_change(std::slice::from_ref(&a), &[], &[]).is_err(),
        "the signing config is live: a verb's write fails"
    );
}

#[test]
fn a_change_dropped_onto_two_targets_has_no_one_target_rows() {
    let mut fx = base(None);
    let (b, c, d) = (fx.b.clone(), fx.c.clone(), fx.d.clone());
    let rows = query(&mut fx, &change(&c), &[onto(&[&b, &d])]);
    let verbs: Vec<DropVerb> = rows.iter().map(|(verb, _, _)| *verb).collect();
    assert_eq!(
        verbs,
        [
            DropVerb::RebaseSource,
            DropVerb::RebaseRevisions,
            DropVerb::NewMerge,
            DropVerb::Duplicate,
            DropVerb::RebaseBranch,
            DropVerb::Revert,
        ]
    );
    // `roots((B | D)..C)` is C, which gains D as a parent.
    assert_eq!(
        added(&rows),
        [
            (DropVerb::RebaseBranch, 0, available()),
            (DropVerb::Revert, 0, available())
        ]
    );
}

#[test]
fn insert_locations_answer_a_rebase_revisions_and_a_revert_row_each() {
    let mut fx = base(None);
    let (a, b, c) = (fx.a.clone(), fx.b.clone(), fx.c.clone());
    let both = DropLocation {
        insert_after: vec![a.clone()],
        insert_before: vec![b.clone()],
        ..DropLocation::default()
    };
    let rows = query(&mut fx, &change(&c), &[after(&[&a]), before(&[&b]), both]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseRevisions, 0, available()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::RebaseRevisions, 1, available()),
            (DropVerb::Revert, 1, available()),
            (DropVerb::RebaseRevisions, 2, available()),
            (DropVerb::Revert, 2, available()),
        ]
    );
}

#[test]
fn an_insert_location_with_an_immutable_child_or_a_loop_refuses() {
    let mut fx = base(Some(|fx| &fx.b));
    let (a, b, c) = (fx.a.clone(), fx.b.clone(), fx.c.clone());
    let b_imm = imm(&fx, &b);
    let rows = query(&mut fx, &change(&c), &[after(&[&a])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseRevisions, 0, refused(&b_imm)),
            (DropVerb::Revert, 0, refused(&b_imm)),
        ]
    );

    let mut fx = base(None);
    let (a, b, c) = (fx.a.clone(), fx.b.clone(), fx.c.clone());
    let looping = DropLocation {
        insert_after: vec![b],
        insert_before: vec![a],
        ..DropLocation::default()
    };
    let rows = query(&mut fx, &change(&c), &[looping]);
    let [(DropVerb::RebaseRevisions, 0, rebase), (DropVerb::Revert, 0, revert)] = rows.as_slice() else {
        panic!("a rebase and a revert row: {rows:?}");
    };
    for (row, noun) in [(rebase, "rebased commits"), (revert, "reverted commits")] {
        assert_eq!(row.status, ActionStatus::Refused);
        let refusal = row.refusal.as_deref().expect("refusal");
        assert!(
            refusal.contains("Refusing to create a loop: commit ")
                && refusal.contains(&format!(" would be both an ancestor and a descendant of the {noun}")),
            "{refusal}"
        );
    }
}

#[test]
fn an_unknown_change_refuses_every_row_as_not_found() {
    let mut fx = base(None);
    let a = fx.a.clone();
    let unknown = ChangeId(UNKNOWN.to_owned());
    let rows = query(&mut fx, &change(&unknown), &[onto(&[&a])]);
    assert_eq!(rows.len(), 10);
    for (verb, _, row) in rows {
        assert_eq!(row, refused(&not_found(UNKNOWN)), "{verb:?}");
    }
    let rows = query(&mut fx, &change(&a), &[after(&[&unknown])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::RebaseRevisions, 0, refused(&not_found(UNKNOWN))),
            (DropVerb::Revert, 0, refused(&not_found(UNKNOWN))),
        ]
    );
    // An unknown target: the one-target rows resolve it like every location id.
    let rows = query(&mut fx, &change(&a), &[onto(&[&unknown])]);
    assert_eq!(rows.len(), 10);
    for (verb, _, row) in rows {
        assert_eq!(row, refused(&not_found(UNKNOWN)), "{verb:?}");
    }
}

#[test]
fn a_malformed_location_fails_the_whole_query_before_resolving() {
    let mut fx = base(None);
    let a = fx.a.clone();
    let unknown = ChangeId(UNKNOWN.to_owned());
    let both = DropLocation {
        onto: vec![unknown.clone()],
        insert_after: vec![a.clone()],
        ..DropLocation::default()
    };
    let before_op = head_op(&fx.root);
    let err = fx
        .repo
        .drop_actions(&change(&unknown), &[onto(&[&a]), both])
        .expect_err("refused");
    assert_eq!(
        format!("{err:?}"),
        format!(
            "{:?}",
            invalid("--onto cannot be combined with -A/--insert-after or -B/--insert-before")
        )
    );
    let err = fx
        .repo
        .drop_actions(&change(&a), &[DropLocation::default()])
        .expect_err("refused");
    assert_eq!(
        format!("{err:?}"),
        format!(
            "{:?}",
            invalid("expected at least one of --onto, -A/--insert-after or -B/--insert-before")
        )
    );
    assert_eq!(head_op(&fx.root), before_op);
    let none = fx.repo.drop_actions(&change(&a), &[]).expect("no locations");
    assert!(none.actions.is_empty());
}

/// The rows the follow-on added (`rebase -b`, `revert`, `restore`, `absorb`, `interdiff`), in
/// order.
fn added(rows: &[(DropVerb, usize, Row)]) -> Vec<(DropVerb, usize, Row)> {
    rows.iter()
        .filter(|(verb, _, _)| {
            matches!(
                verb,
                DropVerb::RebaseBranch | DropVerb::Revert | DropVerb::Restore | DropVerb::Absorb | DropVerb::Interdiff
            )
        })
        .cloned()
        .collect()
}

/// `C` onto its unrelated `D`: `roots(D..C)` is B, which moves onto D.
#[test]
fn a_change_dropped_onto_an_unrelated_change() {
    let mut fx = base(None);
    let (c, d) = (fx.c.clone(), fx.d.clone());
    let rows = query(&mut fx, &change(&c), &[onto(&[&d])]);
    assert_eq!(
        added(&rows),
        vec![
            (DropVerb::RebaseBranch, 0, available()),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, available()),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

/// `C` onto the root with A immutable: `roots(root..C)` is A, which `-b` would rebase.
#[test]
fn a_branch_whose_root_is_immutable_refuses_rebase_b() {
    let mut fx = base(Some(|fx| &fx.a));
    let (a, c, zero) = (fx.a.clone(), fx.c.clone(), fx.zero.clone());
    let (a_imm, root_imm) = (imm(&fx, &a), imm(&fx, &zero));
    let rows = query(&mut fx, &change(&c), &[onto(&[&zero])]);
    assert_eq!(
        added(&rows),
        vec![
            (DropVerb::RebaseBranch, 0, refused(&a_imm)),
            (DropVerb::Revert, 0, available()),
            (DropVerb::Restore, 0, refused(&root_imm)),
            (DropVerb::Absorb, 0, no_op()),
            (DropVerb::Interdiff, 0, available()),
        ]
    );
}

/// Adds `E`, a child of C that rewrites b.txt's one line — a hunk B last modified — as `@`, and
/// returns it.
fn absorbable(fx: &mut Fx) -> ChangeId {
    let c = fx.c.clone();
    fx.repo.new_change(std::slice::from_ref(&c), &[], &[]).expect("new");
    fs::write(fx.root.join("b.txt"), "rewritten\n").expect("write");
    let e = wc(&fx.root);
    fx.repo.describe(e.clone(), "E\n").expect("describe");
    let _ = fx.repo.take_warnings();
    e
}

/// E's hunk goes into B; with only A as the destination nothing is absorbable; with B immutable
/// the split's target refuses.
#[test]
fn an_absorbable_hunk_absorbs_into_the_commit_that_last_changed_it() {
    let mut fx = base(None);
    let (a, b) = (fx.a.clone(), fx.b.clone());
    let e = absorbable(&mut fx);
    assert_eq!(
        the_row(&mut fx, &change(&e), onto(&[&b]), DropVerb::Absorb),
        available()
    );
    assert_eq!(the_row(&mut fx, &change(&e), onto(&[&a]), DropVerb::Absorb), no_op());

    let mut fx = base(Some(|fx| &fx.b));
    let b = fx.b.clone();
    let b_imm = imm(&fx, &b);
    let e = absorbable(&mut fx);
    assert_eq!(
        the_row(&mut fx, &change(&e), onto(&[&b]), DropVerb::Absorb),
        refused(&b_imm)
    );
}

#[test]
fn a_selection_squashes_onto_one_target_and_splits_at_an_insert_location() {
    let mut fx = base(None);
    let (a, b, c) = (fx.a.clone(), fx.b.clone(), fx.c.clone());
    let selection = DropSource::Selection {
        change: b.clone(),
        paths: vec!["f".to_owned()],
    };
    let rows = query(&mut fx, &selection, &[onto(&[&a]), after(&[&a]), onto(&[&a, &c])]);
    assert_eq!(
        rows,
        vec![(DropVerb::Squash, 0, available()), (DropVerb::Split, 1, available())]
    );
    let everything = DropSource::Selection {
        change: b,
        paths: Vec::new(),
    };
    let rows = query(&mut fx, &everything, &[after(&[&a]), onto(&[&a])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::Split, 0, refused(&invalid(SPLIT_NO_PATHS))),
            // No paths squashes every path, as `--from B --into A` without paths does.
            (DropVerb::Squash, 1, combined()),
        ]
    );
}

#[test]
fn a_bookmark_moves_forward_backwards_or_nowhere() {
    let mut fx = base(None);
    let (a, b, c, d) = (fx.a.clone(), fx.b.clone(), fx.c.clone(), fx.d.clone());
    fx.repo
        .bookmark_create(&["mark".to_owned()], Some(&b))
        .expect("bookmark");
    let mark = DropSource::Bookmark("mark".to_owned());
    let rows = query(
        &mut fx,
        &mark,
        &[onto(&[&c]), onto(&[&d]), onto(&[&b]), after(&[&a]), onto(&[&c, &d])],
    );
    assert_eq!(
        rows,
        vec![
            (DropVerb::BookmarkMove, 0, available()),
            (DropVerb::BookmarkMove, 1, backwards()),
            (DropVerb::BookmarkMove, 2, no_op()),
        ]
    );
    let rows = query(&mut fx, &DropSource::Bookmark("nope".to_owned()), &[onto(&[&c])]);
    assert_eq!(rows, vec![(DropVerb::BookmarkMove, 0, no_op())]);
    let unknown = ChangeId(UNKNOWN.to_owned());
    let rows = query(&mut fx, &mark, &[onto(&[&unknown])]);
    assert_eq!(rows, vec![(DropVerb::BookmarkMove, 0, refused(&not_found(UNKNOWN)))]);
}

fn commit_id(fx: &Fx, change: &ChangeId) -> jj_lib::backend::CommitId {
    jj_lib::backend::CommitId::try_from_hex(hex(&fx.root, change)).expect("commit hex")
}

/// Sets `mark` to the conflicted `target` through jj-lib — no Zanshin verb creates a conflicted
/// bookmark — reopens `fx.repo` and checks that `mark` is conflicted with exactly `present_adds`.
fn conflict_mark(fx: &mut Fx, target: RefTarget, present_adds: &[&jj_lib::backend::CommitId]) {
    let mut tx = load(&fx.root).start_transaction();
    tx.repo_mut().set_local_bookmark_target(RefName::new("mark"), target);
    pollster::block_on(tx.commit("test: conflicted mark")).expect("commit");
    fx.repo = Repo::open(&fx.root).expect("reopen");
    let _ = fx.repo.take_warnings();
    let head = load(&fx.root);
    let target = head.view().get_local_bookmark(RefName::new("mark"));
    assert!(!target.is_resolved(), "mark is conflicted");
    assert_eq!(target.present_adds().collect::<Vec<_>>(), present_adds);
}

/// The CLI's `is_fast_forward` (`cli/src/commands/bookmark/mod.rs:165-182` @ v0.46.0) asks whether
/// ANY side of a conflicted bookmark is an ancestor of the new target, and `bookmark move`
/// (`cli/src/commands/bookmark/move.rs` @ v0.46.0) never skips a conflicted bookmark as already
/// there (`old.as_normal() != Some(target)`).
#[test]
fn a_conflicted_bookmark_moves_forward_when_any_side_is_an_ancestor() {
    let mut fx = base(None);
    let (a, c, d) = (fx.a.clone(), fx.c.clone(), fx.d.clone());
    let (a_id, b_id, d_id) = (commit_id(&fx, &a), commit_id(&fx, &fx.b), commit_id(&fx, &d));
    let target = RefTarget::from_legacy_form([a_id], [b_id.clone(), d_id.clone()]);
    conflict_mark(&mut fx, target, &[&b_id, &d_id]);
    let mark = DropSource::Bookmark("mark".to_owned());
    let rows = query(&mut fx, &mark, &[onto(&[&c]), onto(&[&d]), onto(&[&a])]);
    assert_eq!(
        rows,
        vec![
            // `B` is an ancestor of `C`, `D` is not — an "every side" rule would say backwards.
            (DropVerb::BookmarkMove, 0, available()),
            // `D` is one side itself — never a no-op while the target is conflicted.
            (DropVerb::BookmarkMove, 1, available()),
            // `A` is the parent of both sides — no side is an ancestor, so backwards.
            (DropVerb::BookmarkMove, 2, backwards()),
        ]
    );
}

/// A conflict with a deleted side (a concurrent delete vs. a move): only the present side counts,
/// an absent side makes no fast-forward.
#[test]
fn a_conflicted_bookmark_with_a_deleted_side_counts_only_the_present_side() {
    let mut fx = base(None);
    let (a, b, c) = (fx.a.clone(), fx.b.clone(), fx.c.clone());
    let (a_id, b_id) = (commit_id(&fx, &a), commit_id(&fx, &b));
    let target = RefTarget::from_legacy_form([a_id], [b_id.clone()]);
    conflict_mark(&mut fx, target, &[&b_id]);
    let mark = DropSource::Bookmark("mark".to_owned());
    let rows = query(&mut fx, &mark, &[onto(&[&c]), onto(&[&b]), onto(&[&a])]);
    assert_eq!(
        rows,
        vec![
            (DropVerb::BookmarkMove, 0, available()),
            // `B` is the present side itself — never a no-op while the target is conflicted.
            (DropVerb::BookmarkMove, 1, available()),
            // The absent side is not an ancestor of anything — `A` stays backwards.
            (DropVerb::BookmarkMove, 2, backwards()),
        ]
    );
}

/// The eight card-menu rows in field order.
fn card(fx: &mut Fx, id: &ChangeId) -> [Row; 8] {
    let before = head_op(&fx.root);
    let actions = fx.repo.change_actions(id).expect("change_actions");
    assert_eq!(head_op(&fx.root), before, "the query writes no operation");
    assert!(fx.repo.take_warnings().is_empty(), "row warnings are discarded");
    [
        row(&actions.new_onto),
        row(&actions.new_insert_after),
        row(&actions.new_insert_before),
        row(&actions.edit),
        row(&actions.describe),
        row(&actions.squash_into_parent),
        row(&actions.abandon),
        row(&actions.absorb),
    ]
}

/// B only adds files, so no hunk belongs to an earlier change: the absorb row is `NoOp`.
#[test]
fn change_actions_of_a_described_change_are_all_available() {
    let mut fx = base(None);
    let b = fx.b.clone();
    assert_eq!(
        card(&mut fx, &b),
        [
            available(),
            available(),
            available(),
            available(),
            available(),
            combined(),
            available(),
            no_op()
        ]
    );
}

/// Story 10.36: E rewrites a line B last changed, so `jj absorb --from E` moves it into B.
#[test]
fn change_actions_of_an_absorbable_change_offer_absorb() {
    let mut fx = base(None);
    let e = absorbable(&mut fx);
    assert_eq!(card(&mut fx, &e)[7], available());
}

/// With B immutable, `mutable()` holds no change that last changed E's line.
#[test]
fn change_actions_absorb_nothing_into_immutable_ancestors() {
    let mut fx = base(Some(|fx| &fx.b));
    let e = absorbable(&mut fx);
    assert_eq!(card(&mut fx, &e)[7], no_op());
}

/// Story 9.38: `edit` of the current `@` is the CLI's "Already editing that commit." — `NoOp`.
#[test]
fn change_actions_of_the_working_copy_report_edit_as_a_no_op() {
    let mut fx = base(None);
    let d = fx.d.clone();
    assert_eq!(wc(&fx.root), d, "`@` is D");
    assert_eq!(
        card(&mut fx, &d),
        [
            available(),
            available(),
            available(),
            no_op(),
            available(),
            combined(),
            available(),
            no_op()
        ]
    );
}

#[test]
fn change_actions_of_the_root_refuse_with_each_verbs_text() {
    let mut fx = base(None);
    let zero = fx.zero.clone();
    let root_imm = imm(&fx, &zero);
    assert_eq!(
        card(&mut fx, &zero),
        [
            available(),
            available(),
            refused(&root_imm),
            refused(&root_imm),
            refused(&root_imm),
            refused(&invalid("Cannot squash merge commits without a specified destination")),
            refused(&root_imm),
            // The root has no hunk to absorb: the CLI's "Nothing changed.".
            no_op(),
        ]
    );
}

#[test]
fn change_actions_of_an_immutable_change_refuse_the_rewrites() {
    let mut fx = base(Some(|fx| &fx.b));
    let b = fx.b.clone();
    let b_imm = imm(&fx, &b);
    assert_eq!(
        card(&mut fx, &b),
        [
            available(),
            available(),
            refused(&b_imm),
            refused(&b_imm),
            refused(&b_imm),
            refused(&b_imm),
            refused(&b_imm),
            // Absorb guards only its targets, and `mutable()` excludes B's ancestors.
            no_op(),
        ]
    );
}

#[test]
fn change_actions_of_an_unknown_change_are_all_not_found() {
    let mut fx = base(None);
    let unknown = ChangeId(UNKNOWN.to_owned());
    for row in card(&mut fx, &unknown) {
        assert_eq!(row, refused(&not_found(UNKNOWN)));
    }
}

/// A jj-lib failure in a row fails the query: squash is the first row to read `B`'s parent `A`
/// (its destination), whose loose commit object is removed — the rows before it plan from the
/// index and `B` alone. (No row reads a tree: squash's whole-commit selection keeps tree ids.)
#[test]
fn change_actions_fails_when_the_squash_row_cannot_read_the_parent() {
    let mut fx = base(None);
    let b = fx.b.clone();
    let a = commit_id(&fx, &fx.a).hex();
    let object = fx
        .root
        .join(".jj")
        .join("repo")
        .join("store")
        .join("git")
        .join("objects")
        .join(&a[..2])
        .join(&a[2..]);
    fs::remove_file(&object).expect("remove A's commit object");
    // A fresh handle: the store caches the commits it has read.
    fx.repo = Repo::open(&fx.root).expect("reopen");
    let before = head_op(&fx.root);
    let err = fx.repo.change_actions(&b).expect_err("store failure");
    assert!(matches!(err, MutateError::Backend(_)), "{err:?}");
    assert_eq!(head_op(&fx.root), before, "no operation written");
}

// ── Agreement: the shipped verb answers as its row said ─────────────────────────

/// Runs `verb` right after a query answered `expected`, on the same fixture: Available ⇒ Ok with
/// a new operation; `NoOp` ⇒ Ok with the head unchanged; `Refused` ⇒ the same error.
fn agree(fx: &mut Fx, expected: &Row, verb: impl FnOnce(&mut Repo) -> Result<(), MutateError>) {
    let before = head_op(&fx.root);
    let result = verb(&mut fx.repo);
    match expected.status {
        ActionStatus::Available => {
            result.expect("an Available row runs");
            assert_ne!(head_op(&fx.root), before, "an Available row writes an operation");
        }
        ActionStatus::NoOp => {
            result.expect("a NoOp row runs");
            assert_eq!(head_op(&fx.root), before, "a NoOp row writes no operation");
        }
        ActionStatus::Refused => {
            let err = result.expect_err("a Refused row refuses");
            assert_eq!(Some(sans_hints(&err)), expected.refusal);
            assert_eq!(head_op(&fx.root), before, "a refusal writes no operation");
        }
    }
}

/// The one row of `verb` a single-location query answers.
fn the_row(fx: &mut Fx, source: &DropSource, location: DropLocation, verb: DropVerb) -> Row {
    query(fx, source, &[location])
        .into_iter()
        .find_map(|(v, _, row)| (v == verb).then_some(row))
        .expect("the row")
}

fn squash_into(from: &ChangeId, into: &ChangeId, paths: &[&str]) -> SquashOptions {
    SquashOptions {
        from: vec![from.clone()],
        into: Some(into.clone()),
        paths: paths.iter().map(|p| (*p).to_owned()).collect(),
        ..SquashOptions::default()
    }
}

#[test]
fn squash_rows_agree_with_squash() {
    type Case = (
        Option<fn(&Fx) -> &ChangeId>,
        fn(&Fx) -> (DropSource, ChangeId, SquashOptions),
    );
    let cases: [Case; 5] = [
        (None, |fx| (change(&fx.b), fx.a.clone(), squash_into(&fx.b, &fx.a, &[]))),
        (None, |fx| (change(&fx.b), fx.b.clone(), squash_into(&fx.b, &fx.b, &[]))),
        (None, |fx| {
            (change(&fx.b), fx.zero.clone(), squash_into(&fx.b, &fx.zero, &[]))
        }),
        (Some(|fx| &fx.a), |fx| {
            (change(&fx.a), fx.d.clone(), squash_into(&fx.a, &fx.d, &[]))
        }),
        (None, |fx| {
            let selection = DropSource::Selection {
                change: fx.b.clone(),
                paths: vec!["f".to_owned()],
            };
            (selection, fx.a.clone(), squash_into(&fx.b, &fx.a, &["f"]))
        }),
    ];
    let mut statuses = Vec::new();
    for (immutable, case) in cases {
        let mut fx = base(immutable);
        let (source, target, options) = case(&fx);
        let expected = the_row(&mut fx, &source, onto(&[&target]), DropVerb::Squash);
        statuses.push(expected.status);
        agree(&mut fx, &expected, |repo| repo.squash(&options).map(drop));
    }
    assert_eq!(
        statuses,
        [
            ActionStatus::Available,
            ActionStatus::NoOp,
            ActionStatus::Refused,
            ActionStatus::Refused,
            ActionStatus::Available
        ]
    );
}

#[test]
fn new_merge_rows_agree_with_new_change() {
    type Case = fn(&Fx) -> (ChangeId, ChangeId);
    let cases: [Case; 3] = [
        |fx| (fx.b.clone(), fx.a.clone()),
        |fx| (fx.b.clone(), fx.zero.clone()),
        |fx| (ChangeId(UNKNOWN.to_owned()), fx.a.clone()),
    ];
    let mut statuses = Vec::new();
    for case in cases {
        let mut fx = base(None);
        let (source, target) = case(&fx);
        let expected = the_row(&mut fx, &change(&source), onto(&[&target]), DropVerb::NewMerge);
        statuses.push(expected.status);
        agree(&mut fx, &expected, |repo| {
            repo.new_change(&[target, source], &[], &[]).map(drop)
        });
    }
    assert_eq!(
        statuses,
        // A root merge drops the root parent since jj-lib 0.47 (jj #8076).
        [ActionStatus::Available, ActionStatus::Available, ActionStatus::Refused]
    );
}

#[test]
fn split_rows_agree_with_split() {
    for (paths, status) in [
        (vec!["f".to_owned()], ActionStatus::Available),
        (Vec::new(), ActionStatus::Refused),
    ] {
        let mut fx = base(None);
        let (a, b) = (fx.a.clone(), fx.b.clone());
        let selection = DropSource::Selection {
            change: b.clone(),
            paths: paths.clone(),
        };
        let expected = the_row(&mut fx, &selection, after(&[&a]), DropVerb::Split);
        assert_eq!(expected.status, status);
        let options = SplitOptions {
            revision: Some(b),
            paths,
            insert_after: Some(vec![a]),
            ..SplitOptions::default()
        };
        agree(&mut fx, &expected, |repo| repo.split(&options).map(drop));
    }
}

#[test]
fn change_actions_rows_agree_with_their_verbs() {
    type Verb = fn(&mut Repo, ChangeId) -> Result<(), MutateError>;
    let verbs: [Verb; 8] = [
        |repo, x| repo.new_change(&[x], &[], &[]).map(drop),
        |repo, x| repo.new_change(&[], &[x], &[]).map(drop),
        |repo, x| repo.new_change(&[], &[], &[x]).map(drop),
        |repo, x| repo.edit(x).map(drop),
        |repo, x| repo.describe(x, "described\n").map(drop),
        |repo, x| {
            repo.squash(&SquashOptions {
                revision: Some(x),
                ..SquashOptions::default()
            })
            .map(drop)
        },
        |repo, x| repo.abandon(&[x]).map(drop),
        |repo, x| repo.absorb(Some(x), None, &[]).map(drop),
    ];
    let pick_b: fn(&mut Fx) -> ChangeId = |fx| fx.b.clone();
    let pick_root: fn(&mut Fx) -> ChangeId = |fx| fx.zero.clone();
    let pick_unknown: fn(&mut Fx) -> ChangeId = |_| ChangeId(UNKNOWN.to_owned());
    let pick_wc: fn(&mut Fx) -> ChangeId = |fx| fx.d.clone();
    for pick in [pick_b, pick_root, pick_unknown, pick_wc, absorbable] {
        for (index, verb) in verbs.iter().enumerate() {
            let mut fx = base(None);
            let x = pick(&mut fx);
            let expected = card(&mut fx, &x).into_iter().nth(index).expect("row");
            agree(&mut fx, &expected, |repo| verb(repo, x));
        }
    }
}

#[test]
fn restore_rows_agree_with_restore() {
    type Case = fn(&Fx) -> (ChangeId, ChangeId);
    let cases: [Case; 6] = [
        |fx| (fx.b.clone(), fx.a.clone()),
        |fx| (fx.b.clone(), fx.b.clone()),
        |fx| (fx.b.clone(), fx.zero.clone()),
        |fx| (fx.zero.clone(), fx.a.clone()),
        |fx| (ChangeId(UNKNOWN.to_owned()), fx.a.clone()),
        |fx| (fx.b.clone(), ChangeId(UNKNOWN.to_owned())),
    ];
    let mut statuses = Vec::new();
    for case in cases {
        let mut fx = base(None);
        let (source, target) = case(&fx);
        let expected = the_row(&mut fx, &change(&source), onto(&[&target]), DropVerb::Restore);
        statuses.push(expected.status);
        agree(&mut fx, &expected, |repo| {
            repo.restore(Some(source), Some(target), None, &[], false, false)
                .map(drop)
        });
    }
    assert_eq!(
        statuses,
        [
            ActionStatus::Available,
            ActionStatus::NoOp,
            ActionStatus::Refused,
            ActionStatus::Available,
            ActionStatus::Refused,
            ActionStatus::Refused
        ]
    );
}

#[test]
fn absorb_rows_agree_with_absorb() {
    type Case = (Option<fn(&Fx) -> &ChangeId>, fn(&mut Fx) -> (ChangeId, ChangeId));
    let cases: [Case; 5] = [
        (None, |fx| (fx.b.clone(), fx.a.clone())),
        (None, |fx| (absorbable(fx), fx.b.clone())),
        (None, |fx| (absorbable(fx), fx.a.clone())),
        (Some(|fx| &fx.b), |fx| (absorbable(fx), fx.b.clone())),
        (None, |fx| (ChangeId(UNKNOWN.to_owned()), fx.a.clone())),
    ];
    let mut statuses = Vec::new();
    for (immutable, case) in cases {
        let mut fx = base(immutable);
        let (source, target) = case(&mut fx);
        let expected = the_row(&mut fx, &change(&source), onto(&[&target]), DropVerb::Absorb);
        statuses.push(expected.status);
        // The verb's `--into` is a revset; `T`'s change id names exactly the row's destination.
        agree(&mut fx, &expected, |repo| {
            repo.absorb(Some(source), Some(&target.0), &[]).map(drop)
        });
    }
    assert_eq!(
        statuses,
        [
            ActionStatus::NoOp,
            ActionStatus::Available,
            ActionStatus::NoOp,
            ActionStatus::Refused,
            ActionStatus::Refused
        ]
    );
}

/// Interdiff reads: an Available row is an `Ok` diff and writes nothing; a Refused row is the
/// verb's `ChangeNotFound` for the same id.
#[test]
fn interdiff_rows_agree_with_interdiff() {
    type Case = fn(&Fx) -> (ChangeId, ChangeId);
    // The repo config of a case: the last resolves both sides through an unresolvable
    // `revsets.short-prefixes` set, the call's id-prefix context.
    let cases: [(Case, &str); 6] = [
        (|fx| (fx.b.clone(), fx.a.clone()), ""),
        (|fx| (fx.b.clone(), fx.b.clone()), ""),
        (|fx| (fx.b.clone(), fx.zero.clone()), ""),
        (|fx| (ChangeId(UNKNOWN.to_owned()), fx.a.clone()), ""),
        (|fx| (fx.b.clone(), ChangeId(UNKNOWN.to_owned())), ""),
        (
            |fx| (fx.b.clone(), fx.a.clone()),
            "[revsets]\nshort-prefixes = \"missing\"\n",
        ),
    ];
    let mut statuses = Vec::new();
    for (case, config) in cases {
        let mut fx = base(None);
        fs::write(fx.root.join(".jj").join("repo").join("config.toml"), config).expect("repo config");
        let (source, target) = case(&fx);
        let expected = the_row(&mut fx, &change(&source), onto(&[&target]), DropVerb::Interdiff);
        statuses.push(expected.status);
        let before = head_op(&fx.root);
        let result = fx.repo.interdiff(
            Some(zanshin_jj::RevisionRef::ChangeId(source)),
            Some(zanshin_jj::RevisionRef::ChangeId(target)),
            &[],
        );
        assert_eq!(head_op(&fx.root), before, "interdiff writes no operation");
        match expected.status {
            ActionStatus::Available => {
                result.expect("an Available row diffs");
            }
            ActionStatus::Refused => {
                // `view_err` keeps the variant and its fields, so the row's `MutateError` and the
                // verb's `CommitViewError` print alike (`ChangeNotFound`, `RevsetResolutionError`).
                let err = result.expect_err("a Refused row refuses");
                assert_eq!(expected.refusal, Some(format!("{err:?}")));
                assert!(
                    config.is_empty()
                        || matches!(&err, zanshin_jj::CommitViewError::RevsetResolutionError { reason, .. }
                            if reason.starts_with("Failed to resolve short-prefixes disambiguation revset")),
                    "{err:?}"
                );
            }
            ActionStatus::NoOp => panic!("interdiff is never a no-op"),
        }
    }
    assert_eq!(
        statuses,
        [
            ActionStatus::Available,
            ActionStatus::Available,
            ActionStatus::Available,
            ActionStatus::Refused,
            ActionStatus::Refused,
            ActionStatus::Refused
        ]
    );
}

// ── Story 9.56: the shared finish resolves the immutable set ─────────────────────

/// Whether `row` is a `Config` refusal (an unresolvable `immutable_heads()` alias).
fn is_config_refusal(row: &Row) -> bool {
    row.status == ActionStatus::Refused && row.refusal.as_deref().is_some_and(|r| r.starts_with("Config {"))
}

/// An unresolvable `immutable_heads()` alias refuses every row whose verb writes, guarded or not:
/// the CLI's `tx.finish` resolves the set for every transaction with changes
/// (`rebase_mutable_descendants`, `cli/src/cli_util.rs:2986-3002` @ v0.46.0). The merge `new`,
/// `duplicate`, `revert` onto, the card's `new` and a fast-forward `bookmark move` read Refused
/// `Config`; a bookmark move that would change nothing stays a no-op, as the CLI's "Nothing
/// changed." skips the resolution. The merge `new` itself refuses alike, writing nothing.
#[test]
fn an_unresolvable_alias_refuses_the_unguarded_rows() {
    let mut fx = base(None);
    let (b, c, d) = (fx.b.clone(), fx.c.clone(), fx.d.clone());
    fx.repo
        .bookmark_create(&["mark".to_owned()], Some(&b))
        .expect("bookmark");
    fs::write(
        fx.root.join(".jj").join("repo").join("config.toml"),
        crate::revert::UNRESOLVABLE_ALIAS,
    )
    .expect("repo config");
    fx.repo = Repo::open(&fx.root).expect("reopen");
    let _ = fx.repo.take_warnings();

    let rows = query(&mut fx, &change(&d), &[onto(&[&c])]);
    for verb in [DropVerb::NewMerge, DropVerb::Duplicate, DropVerb::Revert] {
        let (_, _, row) = rows.iter().find(|(v, _, _)| *v == verb).expect("the row");
        assert!(is_config_refusal(row), "{verb:?}: {row:?}");
    }
    // `c` is a leaf: its `-A` row has no child to check, so only the row's own resolution refuses.
    let [new_onto, new_insert_after, new_insert_before, ..] = card(&mut fx, &c);
    for row in [&new_onto, &new_insert_after, &new_insert_before] {
        assert!(is_config_refusal(row), "{row:?}");
    }

    let mark = DropSource::Bookmark("mark".to_owned());
    let rows = query(&mut fx, &mark, &[onto(&[&c]), onto(&[&b])]);
    assert!(is_config_refusal(&rows[0].2), "fast-forward: {:?}", rows[0]);
    assert_eq!(rows[1], (DropVerb::BookmarkMove, 1, no_op()));

    let expected = the_row(&mut fx, &change(&d), onto(&[&c]), DropVerb::NewMerge);
    agree(&mut fx, &expected, |repo| {
        repo.new_change(&[c.clone(), d.clone()], &[], &[]).map(drop)
    });
}

/// A refused row carries the hints its verb's own refusal carries (Story 9.56): the card's
/// `describe` of an immutable change and `describe` itself give the CLI's four immutable hints.
#[test]
fn a_refused_row_carries_the_verbs_hints() {
    let mut fx = base(Some(|fx| &fx.b));
    let b = fx.b.clone();
    let actions = fx.repo.change_actions(&b).expect("change_actions");
    let row_hints = actions.describe.refusal.as_ref().expect("refused").hints();
    let err = fx.repo.describe(b, "described\n").expect_err("immutable");
    assert_eq!(row_hints, err.hints());
    assert_eq!(row_hints.len(), 4, "{row_hints:?}");
    assert!(row_hints[0].starts_with("Could not modify commit: "), "{row_hints:?}");
    assert!(
        row_hints[0].ends_with(" B"),
        "the summary ends with the subject: {row_hints:?}"
    );
    assert_eq!(row_hints[1], "Immutable commits are used to protect shared history.");
    assert_eq!(
        row_hints[2],
        "For more information, see:\n      - https://docs.jj-vcs.dev/latest/config/#set-of-immutable-commits\n      - `jj help -k config`, \"Set of immutable commits\""
    );
    // `::B` meets B's descendants (B, C) in B alone.
    assert_eq!(row_hints[3], "This operation would rewrite 1 immutable commits.");
}

/// The count hint counts the immutable descendants too: with `immutable_heads()` = C, rewriting
/// B would rewrite B and C. The root commit's immutable refusal carries no hints, as in the CLI.
#[test]
fn the_immutable_hint_counts_immutable_descendants_and_the_root_has_none() {
    let mut fx = base(Some(|fx| &fx.c));
    let (b, zero) = (fx.b.clone(), fx.zero.clone());
    let err = fx.repo.describe(b, "described\n").expect_err("immutable");
    assert_eq!(
        err.hints().last().map(String::as_str),
        Some("This operation would rewrite 2 immutable commits.")
    );
    let err = fx.repo.edit(zero).expect_err("the root is immutable");
    assert!(
        matches!(&err, MutateError::Immutable { hints, .. } if hints.is_empty()),
        "{err:?}"
    );
}

/// `fx` with `toml` appended to its repo config, re-opened.
fn with_repo_config(fx: &mut Fx, toml: &str) {
    let path = fx.root.join(".jj").join("repo").join("config.toml");
    let text = fs::read_to_string(&path).expect("repo config");
    fs::write(&path, format!("{text}\n{toml}")).expect("repo config");
    fx.repo = Repo::open(&fx.root).expect("reopen");
    let _ = fx.repo.take_warnings();
}

/// The immutable refusal's summary hint renders `templates.commit_summary` (the CLI's
/// `write_commit_summary`, `cli_util.rs:2027-2033` @ v0.46.0, in the hint block `:2061-2065`) —
/// a custom template's text, in the verb's refusal and in the card row's alike.
#[test]
fn a_custom_commit_summary_renders_the_immutable_hint() {
    let mut fx = base(Some(|fx| &fx.b));
    with_repo_config(
        &mut fx,
        "[templates]\ncommit_summary = 'commit_id.short() ++ \" custom\"'\n",
    );
    let b = fx.b.clone();
    let expected = format!("Could not modify commit: {} custom", &hex(&fx.root, &b)[..12]);
    let actions = fx.repo.change_actions(&b).expect("change_actions");
    let row_hints = actions.describe.refusal.as_ref().expect("refused").hints();
    let err = fx.repo.describe(b, "described\n").expect_err("immutable");
    assert_eq!(err.hints(), row_hints);
    assert_eq!(row_hints[0], expected);
}

/// An unparsable `templates.commit_summary` refuses the card's rows as a whole, as it refuses the
/// verb. Broken for `describe` alone, it refuses that row with what the verb refuses with, and the
/// other rows stay.
#[test]
fn a_broken_commit_summary_refuses_the_rows_and_the_verb_alike() {
    let is_refused = |err: &MutateError| {
        matches!(err, MutateError::Precondition(PreconditionError::Config { reason, .. })
            if reason.starts_with("Failed to parse template: Syntax error"))
    };
    let broken = "[templates]\ncommit_summary = 'nope('\n";
    let mut fx = base(None);
    with_repo_config(&mut fx, broken);
    let b = fx.b.clone();
    let err = fx.repo.change_actions(&b).expect_err("refused");
    assert!(is_refused(&err), "{err:?}");

    let mut fx = base(None);
    with_repo_config(
        &mut fx,
        "[[--scope]]\n--when.commands = ['describe']\ntemplates.commit_summary = 'nope('\n",
    );
    let b = fx.b.clone();
    let actions = fx.repo.change_actions(&b).expect("change_actions");
    assert_eq!(actions.abandon.status, ActionStatus::Available);
    let row = actions.describe.refusal.as_ref().expect("the row is refused");
    assert!(is_refused(row), "{row:?}");
    let before = head_op(&fx.root);
    let err = fx.repo.describe(b, "described\n").expect_err("refused");
    assert_eq!(format!("{err:?}"), format!("{row:?}"));
    assert_eq!(head_op(&fx.root), before, "no operation");
}

/// A commit id a describe made hidden: `jj abandon` skips it and writes nothing, so the card's
/// abandon row is a no-op, as the verb is.
#[test]
fn the_abandon_row_of_a_hidden_commit_id_is_a_no_op() {
    let mut fx = base(None);
    let hidden = ChangeId(hex(&fx.root, &fx.d));
    fx.repo.describe(fx.d.clone(), "D again\n").expect("describe");
    let actions = fx.repo.change_actions(&hidden).expect("change_actions");
    assert_eq!(row(&actions.abandon), no_op());
    let result = fx.repo.abandon(&[hidden]).expect("abandon");
    assert!(!result.committed);
    assert_eq!(result.skipped_hidden, 1);
}
