// SPDX-License-Identifier: MIT

//! The summary templates the CLI checks when it starts a workspace command
//! (`cli/src/cli_util.rs:2121-2150` @ v0.48.0): a broken one refuses every such call before it
//! writes anything, and the refusal names the setting and the file that sets it. The texts and
//! hints themselves are compared with the stock CLI by the parity oracle.
//!
//! Every test repoints `JJ_CONFIG`, so each runs in a child process of its own.

use std::collections::BTreeMap;
use std::ops::ControlFlow;
use std::path::{Path, PathBuf};
use std::{env, fs};

use tempfile::TempDir;
use zanshin_jj::{
    config_file_read, config_file_write, config_path, config_set, Backend, ChangeId, ConfigError, ConfigFault,
    ConfigScope, ConfigTarget, InitOptions, MutateError, PreconditionError, Repo, RevsetError, RevsetErrorKind,
    TemplateFault, DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET,
};

/// The alias behind the short change id in jj's messages.
const CHANGE_ID_ALIAS: &str = "format_short_change_id_with_change_offset(id)";

/// `<tmp>/ws` with one recorded file, and the user config `<tmp>/user.toml` in `JJ_CONFIG`.
struct Fx {
    tmp: TempDir,
    root: PathBuf,
    user: PathBuf,
    repo: Repo,
    at: ChangeId,
}

fn fx() -> Fx {
    fx_with(false)
}

fn fx_with(colocate: bool) -> Fx {
    test_helpers::pin_test_env();
    let tmp = TempDir::new().expect("tempdir");
    let base = fs::canonicalize(tmp.path()).expect("canonical");
    let (root, user) = (base.join("ws"), base.join("user.toml"));
    fs::create_dir(&root).expect("workspace dir");
    fs::write(&user, "").expect("user config");
    set_env("JJ_CONFIG", &user);
    let mut repo = Repo::init(&InitOptions {
        path: root.clone(),
        backend: Some(Backend::Git),
        colocate: Some(colocate),
        ..Default::default()
    })
    .result
    .expect("init");
    fs::write(root.join("a.txt"), "a\n").expect("a file");
    let at = repo.status().expect("status").working_copy_change_id.expect("@");
    Fx {
        tmp,
        root,
        user,
        repo,
        at,
    }
}

fn set_env(name: &str, value: impl AsRef<std::ffi::OsStr>) {
    // SAFETY: every test here runs alone in its own process (`own_process!`).
    unsafe { env::set_var(name, value) };
}

/// Every file below `root` with its content, without the index, which a read may extend.
fn files(root: &Path) -> BTreeMap<PathBuf, Vec<u8>> {
    let mut found = BTreeMap::new();
    let mut dirs = vec![root.to_owned()];
    while let Some(dir) = dirs.pop() {
        for entry in fs::read_dir(&dir).expect("dir") {
            let path = entry.expect("entry").path();
            if path.ends_with(".jj/repo/index") {
                continue;
            }
            if path.is_dir() {
                dirs.push(path);
            } else {
                found.insert(path.clone(), fs::read(&path).expect("file"));
            }
        }
    }
    found
}

/// The fault of a verb the start-up check refuses.
#[track_caller]
fn fault(repo: &mut Repo, change: &ChangeId) -> ConfigFault {
    fault_of(repo.describe(change.clone(), "described\n"))
}

/// The fault a refused call carries.
#[track_caller]
fn fault_of<T: std::fmt::Debug>(result: Result<T, MutateError>) -> ConfigFault {
    match result {
        Err(MutateError::Precondition(PreconditionError::Config { fault: Some(fault), .. })) => *fault,
        other => panic!("expected a config fault, got {other:?}"),
    }
}

/// Writes and reads alike are refused, and none leaves a trace: no snapshot of the changed file, no
/// operation, no file.
#[test]
fn every_workspace_call_is_refused_and_writes_nothing() {
    test_helpers::own_process!("every_workspace_call_is_refused_and_writes_nothing");
    for toml in [
        "templates.op_summary = 'self.id('\n".to_owned(),
        "templates.commit_summary = 'self.id('\n".to_owned(),
        format!("[template-aliases]\n'{CHANGE_ID_ALIAS}' = 'self.id('\n"),
    ] {
        let mut fx = fx();
        let op = fx.repo.op_log(Some(1)).expect("op log")[0].id.0.clone();
        fs::write(fx.root.join("a.txt"), "changed\n").expect("dirty");
        fs::write(&fx.user, &toml).expect("break the user config");
        let before = files(&fx.root);

        let (repo, at) = (&mut fx.repo, std::slice::from_ref(&fx.at));
        let refusals = [
            ("describe", repo.describe(at[0].clone(), "d\n").unwrap_err().to_string()),
            ("new", repo.new_change(at, &[], &[]).unwrap_err().to_string()),
            ("abandon", repo.abandon(at).unwrap_err().to_string()),
            (
                "bookmark create",
                repo.bookmark_create(&["b".to_owned()], None).unwrap_err().to_string(),
            ),
            ("snapshot", repo.snapshot().unwrap_err().to_string()),
            ("status", repo.status().unwrap_err().to_string()),
            ("op log", repo.op_log(None).unwrap_err().to_string()),
            (
                "log",
                repo.graph_topology("all()", DEFAULT_GRAPH_PRIORITIZE, "", &[], false)
                    .unwrap_err()
                    .to_string(),
            ),
            ("op restore", repo.op_restore("@-", &[]).unwrap_err().to_string()),
            ("op integrate", repo.op_integrate(&op).unwrap_err().to_string()),
            (
                "workspace root NAME",
                repo.resolve_workspace_root(Some("default")).unwrap_err().to_string(),
            ),
            ("update-stale", repo.workspace_update_stale().unwrap_err().to_string()),
        ];
        for (call, text) in refusals {
            assert!(text.contains("Failed to parse template: "), "{toml}{call}: {text}");
            assert!(text.contains("self.id("), "{toml}{call}: {text}");
        }
        assert_eq!(files(&fx.root), before, "{toml}");
    }
}

/// The calls the CLI makes without a workspace command still work, and writing the file is the
/// repair: the next verb runs on the same handle.
#[test]
fn config_calls_succeed_and_repair_the_template() {
    test_helpers::own_process!("config_calls_succeed_and_repair_the_template");
    let mut fx = fx();
    let broken = "templates.commit_summary = 'self.id('\n";
    fs::write(&fx.user, broken).expect("break the user config");
    let user = ConfigTarget::Scope(ConfigScope::User);

    let set = config_set(Some(&fx.root), &user, "user.name", "Someone Else");
    assert_eq!(set.result.expect("set").path, fx.user);
    assert_eq!(fx.repo.resolve_workspace_root(None).expect("bare root"), fx.root);
    let other = fx.tmp.path().join("other");
    fs::create_dir(&other).expect("dir");
    Repo::init(&InitOptions {
        path: other,
        ..Default::default()
    })
    .result
    .expect("init");

    let read = config_file_read(Some(&fx.root), &user).result.expect("read");
    assert!(read.text.starts_with(broken), "{}", read.text);
    assert_eq!(
        fault(&mut fx.repo, &fx.at).setting,
        "templates.commit_summary",
        "still broken"
    );
    let repaired = read.text.replace("self.id(", "commit_id");
    config_file_write(Some(&fx.root), &read.path, &repaired)
        .result
        .expect("write");
    fx.repo
        .describe(fx.at.clone(), "described\n")
        .expect("the repaired template");
}

/// A stale working copy and the snapshot settings are reported only once the templates are read, as
/// in the CLI, and so in its recovery; repaired, the call refuses as stale.
#[test]
fn a_broken_template_wins_over_a_stale_working_copy() {
    test_helpers::own_process!("a_broken_template_wins_over_a_stale_working_copy");
    let mut fx = fx();
    let commit = fx.repo.get_change(&fx.at).expect("@").commit_id.0;
    let _ = test_helpers::rewrite_commit_files(&fx.root, &commit, &[("elsewhere.txt", "x")]);
    fs::write(
        &fx.user,
        "templates.op_summary = 1\nsnapshot.max-new-file-size = true\n",
    )
    .expect("break the user config");
    assert_eq!(fault(&mut fx.repo, &fx.at).setting, "templates.op_summary");
    assert_eq!(
        fault_of(fx.repo.workspace_update_stale()).setting,
        "templates.op_summary"
    );

    fs::write(&fx.user, "").expect("repair");
    let err = fx.repo.snapshot().expect_err("stale");
    assert!(matches!(err, PreconditionError::StaleWorkingCopy { .. }), "{err:?}");
}

/// The fault names the text the user set, deepest first: their alias, or their template where it
/// calls one of jj's own aliases wrongly.
#[test]
fn the_fault_names_the_setting_and_its_faulty_part() {
    test_helpers::own_process!("the_fault_names_the_setting_and_its_faulty_part");
    let mut fx = fx();
    let cut = |before: &str, faulty: &str, after: &str, reason: &str| {
        Some(TemplateFault {
            before: before.to_owned(),
            faulty: faulty.to_owned(),
            after: after.to_owned(),
            reason: reason.to_owned(),
        })
    };
    let cases = [
        (
            "templates.commit_summary = 'description.shrt() ++ \"ü\"'\n".to_owned(),
            "templates.commit_summary".to_owned(),
            cut(
                "description.",
                "shrt",
                "() ++ \"ü\"",
                "Method `shrt` doesn't exist for type `String`",
            ),
        ),
        (
            format!("[template-aliases]\n'{CHANGE_ID_ALIAS}' = 'id.nope()'\n"),
            format!("template-aliases.{CHANGE_ID_ALIAS}"),
            cut("id.", "nope", "()", "Method `nope` doesn't exist for type `Commit`"),
        ),
        // No template of the user's calls the alias: jj's own check of it does.
        (
            format!("templates.commit_summary = 'commit_id'\n[template-aliases]\n'{CHANGE_ID_ALIAS}' = 'id.nope()'\n"),
            format!("template-aliases.{CHANGE_ID_ALIAS}"),
            cut("id.", "nope", "()", "Method `nope` doesn't exist for type `Commit`"),
        ),
        (
            "templates.commit_summary = '\"ü\" ++ outer'\n\
             [template-aliases]\nouter = 'inner(\"x\")'\n'inner( y )' = 'y.nope()'\n"
                .to_owned(),
            "template-aliases.inner( y )".to_owned(),
            cut("y.", "nope", "()", "Method `nope` doesn't exist for type `String`"),
        ),
        // The argument is the caller's text, not the alias's.
        (
            "templates.commit_summary = 'outer'\n\
             [template-aliases]\nouter = 'inner(\"x\".nope())'\n'inner(y)' = 'y'\n"
                .to_owned(),
            "template-aliases.outer".to_owned(),
            cut(
                "inner(\"x\".",
                "nope",
                "())",
                "Method `nope` doesn't exist for type `String`",
            ),
        ),
        (
            "templates.op_summary = 1\n".to_owned(),
            "templates.op_summary".to_owned(),
            None,
        ),
    ];
    for (toml, setting, template) in cases {
        fs::write(&fx.user, &toml).expect("break the user config");
        assert_eq!(
            fault(&mut fx.repo, &fx.at),
            ConfigFault {
                setting,
                path: Some(fx.user.clone()),
                scope: Some(ConfigScope::User),
                template,
            },
            "{toml}"
        );
    }

    // The fault is inside jj's own alias: what the user can repair is the call.
    fs::write(&fx.user, "templates.op_summary = 'format_timestamp(\"x\")'\n").expect("break the user config");
    let found = fault(&mut fx.repo, &fx.at);
    assert_eq!(found.setting, "templates.op_summary");
    assert_eq!(found.template.expect("a template").faulty, "format_timestamp(\"x\")");
}

/// The other settings that refuse every call name themselves and their file too, without a
/// template. Only a changed file makes the snapshot resolve `immutable_heads()`, and only a
/// colocated repository reads the bookmarks a remote tracks.
#[test]
fn a_broken_setting_that_is_no_template_is_named_with_its_file() {
    test_helpers::own_process!("a_broken_setting_that_is_no_template_is_named_with_its_file");
    let rows = [
        (false, "revsets.log = '('\n", "revsets.log"),
        (false, "revsets.short-prefixes = '('\n", "revsets.short-prefixes"),
        (false, "snapshot.auto-track = 'all('\n", "snapshot.auto-track"),
        (
            false,
            "snapshot.max-new-file-size = true\n",
            "snapshot.max-new-file-size",
        ),
        (false, "ui.conflict-marker-style = 1\n", "ui.conflict-marker-style"),
        (
            false,
            "revset-aliases.'immutable_heads()' = 'nope'\n",
            "revset-aliases.immutable_heads()",
        ),
        (
            true,
            "remotes.\"my.fork\".auto-track-bookmarks = 'glob:('\n",
            "remotes.\"my.fork\".auto-track-bookmarks",
        ),
    ];
    let mut wrong = Vec::new();
    for (colocate, toml, setting) in rows {
        let mut fx = fx_with(colocate);
        fs::write(fx.root.join("a.txt"), "changed\n").expect("dirty");
        fs::write(&fx.user, toml).expect("break the user config");
        let found = match fx.repo.describe(fx.at.clone(), "described\n") {
            Err(MutateError::Precondition(PreconditionError::Config { fault, .. })) => fault.map(|fault| *fault),
            other => panic!("{toml}expected a config error, got {other:?}"),
        };
        let expected = ConfigFault {
            setting: setting.to_owned(),
            path: Some(fx.user.clone()),
            scope: Some(ConfigScope::User),
            template: None,
        };
        if found.as_ref() != Some(&expected) {
            wrong.push((toml, found));
        }
    }
    assert!(wrong.is_empty(), "{wrong:#?}");
}

/// With nothing to snapshot, a branch made by Git is what resolves `immutable_heads()`.
#[test]
fn an_unresolvable_immutable_heads_is_named_at_the_git_import_too() {
    test_helpers::own_process!("an_unresolvable_immutable_heads_is_named_at_the_git_import_too");
    let mut fx = fx_with(true);
    let commit = fx.repo.get_change(&fx.at).expect("@").commit_id.0;
    let git = std::process::Command::new("git")
        .args(["branch", "made-by-git", &commit])
        .current_dir(&fx.root)
        .status()
        .expect("git spawns");
    assert!(git.success());
    fs::write(&fx.user, "revset-aliases.'immutable_heads()' = 'nope'\n").expect("break the user config");
    let found = fault(&mut fx.repo, &fx.at);
    assert_eq!(found.setting, "revset-aliases.immutable_heads()");
    assert_eq!(found.path.as_ref(), Some(&fx.user));
}

/// With nothing to snapshot, the graph itself resolves `immutable_heads()` first. It refuses as the
/// snapshot does on a changed file, whatever the search: the alias is at fault, not the search.
#[test]
fn the_graph_names_an_unresolvable_immutable_heads_as_the_snapshot_does() {
    test_helpers::own_process!("the_graph_names_an_unresolvable_immutable_heads_as_the_snapshot_does");
    // Hex digits could be an id, so jj loads the short-prefixes set for them, which uses the alias
    // too. There are enough of them that no commit id of the fixture starts with them by chance.
    for alias in ["nope", "abcabcabcabcabc"] {
        let mut fx = fx();
        fs::write(&fx.user, format!("revset-aliases.'immutable_heads()' = '{alias}'\n"))
            .expect("break the user config");
        let text = format!(
            "Invalid `revset-aliases.immutable_heads()`: cannot resolve revset: Revision `{alias}` doesn't exist"
        );
        let named = ConfigFault {
            setting: "revset-aliases.immutable_heads()".to_owned(),
            path: Some(fx.user.clone()),
            scope: Some(ConfigScope::User),
            template: None,
        };
        let is_the_aliass = |err: &RevsetError| {
            matches!(
                err,
                RevsetError::Config(ConfigError::Load { reason, hints, fault })
                | RevsetError::Precondition(PreconditionError::Config { reason, hints, fault })
                    if *reason == text && hints.is_empty() && fault.as_deref() == Some(&named)
            )
        };

        let id_prefix = fx.at.0[..6].to_owned();
        let mut wrong = Vec::new();
        for (revset, prioritize) in [
            (DEFAULT_LOG_REVSET, DEFAULT_GRAPH_PRIORITIZE),
            ("all()", DEFAULT_GRAPH_PRIORITIZE),
            ("all()", "heads(mutable())"),
            ("mutable() | missing", DEFAULT_GRAPH_PRIORITIZE),
            (&id_prefix, DEFAULT_GRAPH_PRIORITIZE),
        ] {
            let err = fx
                .repo
                .graph_topology(revset, prioritize, DEFAULT_LOG_REVSET, &[], false)
                .expect_err(revset);
            if !is_the_aliass(&err) || matches!(err, RevsetError::Precondition(_)) {
                wrong.push((revset.to_owned(), prioritize, err));
            }
        }
        assert!(wrong.is_empty(), "{alias}: {wrong:#?}");
        let walked = fx
            .repo
            .walk_graph(DEFAULT_LOG_REVSET, DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET, |_| {
                ControlFlow::Continue(())
            })
            .expect_err("walk");
        assert!(is_the_aliass(&walked), "{alias}: {walked:?}");

        fs::write(fx.root.join("a.txt"), "changed\n").expect("dirty");
        let snapshot = fx
            .repo
            .graph_topology(
                DEFAULT_LOG_REVSET,
                DEFAULT_GRAPH_PRIORITIZE,
                DEFAULT_LOG_REVSET,
                &[],
                false,
            )
            .expect_err("dirty");
        assert!(matches!(snapshot, RevsetError::Precondition(_)), "{snapshot:?}");
        assert!(is_the_aliass(&snapshot), "{alias}: {snapshot:?}");
    }
}

/// A misspelled name in `immutable_heads()` keeps the CLI's hint with the similar name.
#[test]
fn the_graph_keeps_the_hint_for_a_misspelled_immutable_heads() {
    test_helpers::own_process!("the_graph_keeps_the_hint_for_a_misspelled_immutable_heads");
    let mut fx = fx();
    fx.repo
        .bookmark_create(&["main".to_owned()], Some(&fx.at))
        .expect("bookmark");
    fs::write(&fx.user, "revset-aliases.'immutable_heads()' = 'mainn'\n").expect("break the user config");
    let err = fx
        .repo
        .graph_topology(
            DEFAULT_LOG_REVSET,
            DEFAULT_GRAPH_PRIORITIZE,
            DEFAULT_LOG_REVSET,
            &[],
            false,
        )
        .expect_err("misspelled");
    assert!(matches!(err, RevsetError::Config(_)), "{err:?}");
    assert_eq!(err.hints(), ["Did you mean `main`?"]);
}

/// What is wrong in the caller's own revsets stays their error, with a broken `immutable_heads()` as
/// without one.
#[test]
fn a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads() {
    test_helpers::own_process!("a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads");
    let mut fx = fx();
    let id_prefix = fx.at.0[..6].to_owned();
    let (missing, other) = (RevsetErrorKind::NoSuchRevision, RevsetErrorKind::Other);
    let (prio, short) = (DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET);
    for toml in ["", "revset-aliases.'immutable_heads()' = 'nope'\n"] {
        fs::write(&fx.user, toml).expect("user config");
        for (revset, prioritize, short_prefixes, kind, symbol) in [
            ("missing", prio, short, missing, Some("missing")),
            ("missing | mutable()", prio, short, missing, Some("missing")),
            ("all()", "missing", short, missing, Some("missing")),
            // The kind jj also gives a short-prefixes set that does not load.
            ("at_operation(missing, @)", prio, short, other, None),
            // A short-prefixes set that does not load for a reason of its own.
            (&id_prefix, prio, "missing", other, None),
        ] {
            let err = fx
                .repo
                .graph_topology(revset, prioritize, short_prefixes, &[], false)
                .expect_err(revset);
            assert!(
                matches!(
                    &err,
                    RevsetError::ResolutionError { detail, .. }
                        if detail.kind == kind && detail.symbol.as_deref() == symbol
                ),
                "{toml}{revset}: {err:?}"
            );
        }
        // Every name of this one resolves; it fails when jj evaluates it.
        let err = fx
            .repo
            .graph_topology("all()", "exactly(none(), 1)", short, &[], false)
            .expect_err("no revision where one is expected");
        assert!(
            matches!(&err, RevsetError::JjLibError(reason) if reason.contains("fewer than the expected 1 revisions")),
            "{toml}{err:?}"
        );
    }
}

/// The scope is the one whose Config file page opens the file. No page opens a second user file, a
/// `conf.d` file behind the main one, or the workspace's file.
#[test]
fn the_fault_has_a_scope_only_for_a_file_the_app_edits() {
    test_helpers::own_process!("the_fault_has_a_scope_only_for_a_file_the_app_edits");
    let mut fx = fx();
    let mut check = |path: &Path, scope: Option<ConfigScope>| {
        let was = fs::read_to_string(path).unwrap_or_default();
        fs::write(path, "templates.commit_summary = 'self.id('\n").expect("break");
        let found = fault(&mut fx.repo, &fx.at);
        assert_eq!((found.path.as_deref(), found.scope), (Some(path), scope));
        fs::write(path, was).expect("repair");
    };

    let secure = |scope| config_path(Some(&fx.root), scope).result.expect("path").remove(0);
    check(&secure(ConfigScope::Repo), Some(ConfigScope::Repo));
    check(&secure(ConfigScope::Workspace), None);

    let second = fx.user.with_file_name("second.toml");
    fs::write(&second, "").expect("second user config");
    set_env(
        "JJ_CONFIG",
        env::join_paths([&fx.user, &second]).expect("two user configs"),
    );
    check(&fx.user, Some(ConfigScope::User));
    check(&second, None);

    // SAFETY: this test runs alone in its own process (`own_process!`).
    unsafe { env::remove_var("JJ_CONFIG") };
    set_env("HOME", fx.tmp.path());
    let dir = PathBuf::from(env::var_os("XDG_CONFIG_HOME").expect("pinned")).join("jj");
    fs::create_dir_all(dir.join("conf.d")).expect("conf.d");
    fs::write(dir.join("config.toml"), "").expect("main user config");
    check(&dir.join("config.toml"), Some(ConfigScope::User));
    check(&dir.join("conf.d").join("more.toml"), None);
}
