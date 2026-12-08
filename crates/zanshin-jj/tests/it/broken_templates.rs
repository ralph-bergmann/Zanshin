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
    config_file_read, config_file_write, config_path, config_set, convert_colocated, Backend, ChangeId, CloneOptions,
    ConfigError, ConfigFault, ConfigScope, ConfigTarget, CreationOutcome, InitOptions, MutateError, PreconditionError,
    Repo, RepoError, RevsetError, RevsetErrorKind, TemplateFault, WarningKind, DEFAULT_GRAPH_PRIORITIZE,
    DEFAULT_LOG_REVSET,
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
        fault(&mut fx.repo, &fx.at).setting.as_deref(),
        Some("templates.commit_summary"),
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
    assert_eq!(
        fault(&mut fx.repo, &fx.at).setting.as_deref(),
        Some("templates.op_summary")
    );
    assert_eq!(
        fault_of(fx.repo.workspace_update_stale()).setting.as_deref(),
        Some("templates.op_summary")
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
        // jj marks one character like a position: the mark is that character, not the rest.
        (
            "templates.commit_summary = '\"ü\" ++ x ++ \"y\"'\n".to_owned(),
            "templates.commit_summary".to_owned(),
            cut("\"ü\" ++ ", "x", " ++ \"y\"", "Keyword `x` doesn't exist"),
        ),
        // A part that crosses lines is marked up to the end of its first line.
        (
            "templates.commit_summary = '''if(\"a\" ++\n\"b\", \"c\")'''\n".to_owned(),
            "templates.commit_summary".to_owned(),
            cut(
                "if(",
                "\"a\" ++",
                "\n\"b\", \"c\")",
                "Expected expression of type `Boolean`, but actual type is `Template`",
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
                setting: Some(setting),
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
    assert_eq!(found.setting.as_deref(), Some("templates.op_summary"));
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
            setting: Some(setting.to_owned()),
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
    assert_eq!(found.setting.as_deref(), Some("revset-aliases.immutable_heads()"));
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
            setting: Some("revset-aliases.immutable_heads()".to_owned()),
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

/// The graph as the app loads it, with `revset` as the search.
fn graph(repo: &mut Repo, revset: &str) -> Result<(), RevsetError> {
    repo.graph_topology(revset, DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET, &[], false)
        .map(drop)
}

/// Text, hints and fault of a config error, whichever step of the graph's load raised it.
fn config_error(err: &RevsetError) -> Option<(&str, &[String], Option<&ConfigFault>)> {
    match err {
        RevsetError::Config(ConfigError::Load { reason, hints, fault })
        | RevsetError::Precondition(PreconditionError::Config { reason, hints, fault }) => {
            Some((reason, hints, fault.as_deref()))
        }
        _ => None,
    }
}

/// A `revset-aliases` table with `aliases`.
fn aliases(aliases: &[(&str, &str)]) -> String {
    aliases
        .iter()
        .map(|(declaration, definition)| ["revset-aliases.'", declaration, "' = '", definition, "'\n"].concat())
        .collect()
}

/// The aliases of the user's and of the repository's file, then the alias at fault and its scope.
type AliasRow<'a> = (&'a [(&'a str, &'a str)], &'a [(&'a str, &'a str)], &'a str, ConfigScope);

/// The graph refuses each row with jj's `text` and names the row's alias: with nothing to snapshot,
/// with a search that needs the alias for its ids, and with a changed file.
fn assert_the_graph_names(rows: &[AliasRow<'_>], text: &str) {
    let mut wrong = Vec::new();
    for (user, repository, alias, scope) in rows {
        let mut fx = fx();
        let repo_file = config_path(Some(&fx.root), ConfigScope::Repo)
            .result
            .expect("path")
            .remove(0);
        fs::write(&fx.user, aliases(user)).expect("user config");
        fs::write(&repo_file, aliases(repository)).expect("repository config");
        let named = ConfigFault {
            setting: Some(format!("revset-aliases.{alias}")),
            path: Some(if *scope == ConfigScope::User {
                fx.user.clone()
            } else {
                repo_file
            }),
            scope: Some(*scope),
            template: None,
        };
        let id_prefix = fx.at.0[..6].to_owned();
        for (revset, dirty) in [
            (DEFAULT_LOG_REVSET, false),
            ("all()", false),
            (&id_prefix, false),
            (DEFAULT_LOG_REVSET, true),
        ] {
            if dirty {
                fs::write(fx.root.join("a.txt"), "changed\n").expect("dirty");
            }
            let result = graph(&mut fx.repo, revset);
            let found = result.as_ref().err().and_then(config_error);
            if found != Some((text, &[], Some(&named))) {
                wrong.push((user, repository, revset.to_owned(), dirty, result));
            }
        }
    }
    assert!(wrong.is_empty(), "{wrong:#?}");
}

/// The text to repair is the one that holds the name, not the one that calls it: an argument is the
/// caller's text, and a name that may be missing where it stands is not the fault.
#[test]
fn the_graph_names_the_alias_that_holds_a_missing_name() {
    use ConfigScope::{Repo, User};
    test_helpers::own_process!("the_graph_names_the_alias_that_holds_a_missing_name");
    assert_the_graph_names(
        &[
            (
                &[("immutable_heads()", "release()")],
                &[("release()", "gone")],
                "release()",
                Repo,
            ),
            (
                &[("immutable_heads()", "f(gone)")],
                &[("f(x)", "x")],
                "immutable_heads()",
                User,
            ),
            (
                &[("immutable_heads()", "present(gone) | bookmarks(gone) | release()")],
                &[("release()", "gone")],
                "release()",
                Repo,
            ),
            (
                &[
                    ("immutable_heads()", "f( release )"),
                    ("release", "heads(all() & gone)"),
                ],
                &[("f( x )", "g(x)"), ("g(y)", "y-")],
                "release",
                User,
            ),
            (
                &[],
                &[("builtin_immutable_heads()", "gone")],
                "builtin_immutable_heads()",
                Repo,
            ),
        ],
        "Invalid `revset-aliases.immutable_heads()`: cannot resolve revset: Revision `gone` doesn't exist",
    );
}

/// What fails on evaluation is named where the user hooked it into `immutable_heads()`.
#[test]
fn the_graph_names_an_immutable_heads_that_fails_on_evaluation() {
    use ConfigScope::{Repo, User};
    test_helpers::own_process!("the_graph_names_an_immutable_heads_that_fails_on_evaluation");
    let fails = "exactly(none(), 1)";
    assert_the_graph_names(
        &[
            (&[("immutable_heads()", fails)], &[], "immutable_heads()", User),
            (
                &[("immutable_heads()", "release()")],
                &[("release()", fails)],
                "immutable_heads()",
                User,
            ),
            (&[], &[("trunk()", fails)], "trunk()", Repo),
            (&[("release()", fails)], &[("trunk()", "release()")], "trunk()", Repo),
            (
                &[],
                &[("builtin_immutable_heads()", fails)],
                "builtin_immutable_heads()",
                Repo,
            ),
        ],
        "The revset has fewer than the expected 1 revisions (got 0)",
    );
}

/// jj runs on without a `trunk()` that does not resolve, so there is nothing to lead to.
#[test]
fn the_graph_loads_with_a_trunk_that_does_not_resolve() {
    test_helpers::own_process!("the_graph_loads_with_a_trunk_that_does_not_resolve");
    let mut fx = fx();
    fs::write(&fx.user, aliases(&[("trunk()", "gone")])).expect("user config");
    for content in ["a\n", "changed\n"] {
        fs::write(fx.root.join("a.txt"), content).expect("a file");
        graph(&mut fx.repo, DEFAULT_LOG_REVSET).expect("the graph");
        let warnings = fx.repo.take_warnings();
        assert!(
            warnings
                .iter()
                .any(|warning| warning.kind == WarningKind::TrunkAliasUnresolved),
            "{warnings:?}"
        );
    }
}

/// With nothing to snapshot, what Git changed is what evaluates `immutable_heads()` first: a new
/// branch, a branch that moved off a commit with descendants, and a HEAD without a commit. A second
/// head makes the alias fail that held until the import.
#[test]
fn an_immutable_heads_that_fails_on_evaluation_is_named_at_the_git_imports_too() {
    test_helpers::own_process!("an_immutable_heads_that_fails_on_evaluation_is_named_at_the_git_imports_too");
    let fewer = "The revset has fewer than the expected 1 revisions (got 0)";
    let more = "The revset has more than the expected 1 revisions";
    let mut wrong = Vec::new();
    for (change, heads, text) in [
        ("new branch", "exactly(none(), 1)", fewer),
        ("rewritten branch", "exactly(none(), 1)", fewer),
        ("unborn HEAD", "exactly(none(), 1)", fewer),
        ("second head", "exactly(visible_heads(), 1)", more),
    ] {
        let mut fx = fx_with(true);
        let git = |args: &[&str]| {
            let output = std::process::Command::new("git")
                .args(["-c", "user.name=Git", "-c", "user.email=git@example.com"])
                .args(args)
                .current_dir(&fx.root)
                .output()
                .expect("git spawns");
            assert!(output.status.success(), "{args:?}: {output:?}");
            String::from_utf8(output.stdout).expect("utf-8").trim().to_owned()
        };
        let commit = fx.repo.get_change(&fx.at).expect("@").commit_id.0;
        fx.repo
            .bookmark_create(&["main".to_owned()], Some(&fx.at))
            .expect("bookmark");
        fx.repo
            .new_change(std::slice::from_ref(&fx.at), &[], &[])
            .expect("a child");
        match change {
            "new branch" => git(&["branch", "made-by-git", &commit]),
            "rewritten branch" => git(&["update-ref", "-d", "refs/heads/main"]),
            "unborn HEAD" => git(&["symbolic-ref", "HEAD", "refs/heads/unborn"]),
            _ => {
                let head = git(&[
                    "commit-tree",
                    "-p",
                    &commit,
                    "-m",
                    "by git",
                    &format!("{commit}^{{tree}}"),
                ]);
                git(&["branch", "made-by-git", &head])
            }
        };
        fs::write(&fx.user, aliases(&[("immutable_heads()", heads)])).expect("user config");
        let result = graph(&mut fx.repo, DEFAULT_LOG_REVSET);
        let named = ConfigFault {
            setting: Some("revset-aliases.immutable_heads()".to_owned()),
            path: Some(fx.user.clone()),
            scope: Some(ConfigScope::User),
            template: None,
        };
        if !matches!(&result, Err(err @ RevsetError::Precondition(_))
            if config_error(err) == Some((text, &[], Some(&named))))
        {
            wrong.push((change, result));
        }
    }
    assert!(wrong.is_empty(), "{wrong:#?}");
}

/// A commit that cannot be read is no fault of the config: a sound `immutable_heads()` that has to
/// load it is not named, with nothing to snapshot as with a changed file.
#[test]
fn a_damaged_commit_is_not_blamed_on_immutable_heads() {
    test_helpers::own_process!("a_damaged_commit_is_not_blamed_on_immutable_heads");
    let mut fx = fx();
    let lost = fx.repo.get_change(&fx.at).expect("@").commit_id.0;
    fx.repo
        .new_change(std::slice::from_ref(&fx.at), &[], &[])
        .expect("a child");
    let objects = fx
        .root
        .join(".jj")
        .join("repo")
        .join("store")
        .join("git")
        .join("objects");
    fs::remove_file(objects.join(&lost[..2]).join(&lost[2..])).expect("a loose object");
    // `latest` loads each commit for its date.
    fs::write(&fx.user, aliases(&[("immutable_heads()", "latest(all(), 1)")])).expect("user config");
    // A fresh handle, without the commit in its cache.
    let mut repo = Repo::open(&fx.root).expect("open");

    let clean = graph(&mut repo, "all()");
    assert!(matches!(clean, Err(RevsetError::JjLibError(_))), "{clean:?}");
    fs::write(fx.root.join("a.txt"), "changed\n").expect("dirty");
    let dirty = graph(&mut repo, "all()");
    assert!(
        matches!(dirty, Err(RevsetError::Precondition(PreconditionError::Backend(_)))),
        "{dirty:?}"
    );
}

/// What is wrong in the caller's own revsets stays their error, with a broken `immutable_heads()` as
/// without one, even when both fail with the same text.
#[test]
fn a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads() {
    test_helpers::own_process!("a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads");
    let mut fx = fx();
    let id_prefix = fx.at.0[..6].to_owned();
    let (missing, other) = (RevsetErrorKind::NoSuchRevision, RevsetErrorKind::Other);
    let (prio, short) = (DEFAULT_GRAPH_PRIORITIZE, DEFAULT_LOG_REVSET);
    for toml in [
        "",
        "revset-aliases.'immutable_heads()' = 'nope'\n",
        "revset-aliases.'immutable_heads()' = 'missing'\n",
        "revset-aliases.'immutable_heads()' = 'exactly(none(), 1)'\n",
    ] {
        fs::write(&fx.user, toml).expect("user config");
        for (revset, prioritize, short_prefixes, kind, symbol) in [
            ("missing", prio, short, missing, Some("missing")),
            // Every name of this one resolves; it fails when jj evaluates it.
            ("exactly(none(), 1)", prio, short, other, None),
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
        let err = graph(&mut fx.repo, "exactly(none(), 1)").expect_err("no revision where one is expected");
        assert!(
            matches!(
                &err,
                RevsetError::ResolutionError { reason, detail }
                    if reason == "The revset has fewer than the expected 1 revisions (got 0)"
                        && detail.message == *reason
            ),
            "{toml}{err:?}"
        );
        // The search field shows only what is wrong in the search.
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

/// The graph as the app loads it: `search`, or the config's own `revsets.log`.
fn configured_graph(repo: &mut Repo, search: Option<&str>) -> Result<(), RevsetError> {
    let defaults = repo.log_defaults().expect("log defaults");
    let revset = search.unwrap_or(&defaults.log);
    let (prioritize, short) = (&defaults.log_graph_prioritize, &defaults.short_prefixes);
    let anchors = ["trunk()".to_owned(), "present(@)".to_owned()];
    repo.graph_topology(revset, prioritize, short, &anchors, false)
        .map(drop)
}

/// The variant, text and fault of a revset error.
fn revset_error(err: &RevsetError) -> Option<(&'static str, &str, Option<&ConfigFault>)> {
    match err {
        RevsetError::ParseError { reason, detail } => Some(("parse", reason, detail.fault.as_deref())),
        RevsetError::ResolutionError { reason, detail } => Some(("resolution", reason, detail.fault.as_deref())),
        _ => None,
    }
}

/// The fault that names `setting` in the file of `scope`.
fn named(setting: &str, path: &Path, scope: Option<ConfigScope>) -> ConfigFault {
    ConfigFault {
        setting: Some(setting.to_owned()),
        path: Some(path.to_owned()),
        scope,
        template: None,
    }
}

fn log(text: &str) -> String {
    format!("revsets.log = '{text}'\n")
}

fn short(text: &str) -> String {
    format!("revsets.short-prefixes = '{text}'\n")
}

fn alias(declaration: &str, definition: &str) -> String {
    aliases(&[(declaration, definition)])
}

/// The user's and the repository's file, the variant of jj's error and a part of its text, then the
/// setting at fault and its scope.
type LogRow<'a> = (String, String, &'a str, &'a str, &'a str, ConfigScope);

/// The graph without a search fails for each row with jj's revset error and the row's setting beside it.
fn assert_the_log_revset_names(rows: &[LogRow<'_>]) {
    let mut wrong = Vec::new();
    for (user, repository, variant, text, setting, scope) in rows {
        let mut fx = fx();
        let repo_file = config_path(Some(&fx.root), ConfigScope::Repo)
            .result
            .expect("path")
            .remove(0);
        fs::write(&fx.user, user).expect("user config");
        fs::write(&repo_file, repository).expect("repository config");
        let path = if *scope == ConfigScope::User {
            &fx.user
        } else {
            &repo_file
        };
        let fault = named(setting, path, Some(*scope));
        let result = configured_graph(&mut fx.repo, None);
        let found = result.as_ref().err().and_then(revset_error);
        if !matches!(found, Some((v, reason, f)) if v == *variant && reason.contains(text) && f == Some(&fault)) {
            wrong.push((user, repository, result));
        }
    }
    assert!(wrong.is_empty(), "{wrong:#?}");
}

/// A fault that stands in one text is named there: in the alias that holds it, in the caller for an
/// argument, or in the short-prefixes set that an id loads.
#[test]
fn the_graph_names_the_text_that_breaks_the_log_revset() {
    use ConfigScope::{Repo as Repository, User};
    test_helpers::own_process!("the_graph_names_the_text_that_breaks_the_log_revset");
    let missing = "Revision `missing` doesn't exist";
    assert_the_log_revset_names(&[
        // Without the second setting jj reads `revsets.log` at its start, and that refuses it.
        (
            log("nope(") + &short("all()"),
            String::new(),
            "parse",
            "expected <",
            "revsets.log",
            User,
        ),
        (
            log("a") + &short("all()"),
            alias("a", "nope("),
            "parse",
            "expected <",
            "revset-aliases.a",
            Repository,
        ),
        (
            String::new(),
            log("@ | missing"),
            "resolution",
            missing,
            "revsets.log",
            Repository,
        ),
        (
            log("a") + &alias("a", "b"),
            alias("b", "missing"),
            "resolution",
            missing,
            "revset-aliases.b",
            Repository,
        ),
        (
            log("f(missing)"),
            alias("f(x)", "x-"),
            "resolution",
            missing,
            "revsets.log",
            User,
        ),
        // jj's own `revsets.log` calls an alias that the user may set.
        (
            alias("builtin_log()", "missing"),
            String::new(),
            "resolution",
            missing,
            "revset-aliases.builtin_log()",
            User,
        ),
        // What could be an id loads the short-prefixes set, and that fails first.
        (
            log("kkkkkkkkkkkk"),
            String::new(),
            "resolution",
            "short-prefixes",
            "revsets.log",
            User,
        ),
        (
            log("kkkkkkkkkkkk"),
            short("missing"),
            "resolution",
            "short-prefixes",
            "revsets.short-prefixes",
            Repository,
        ),
    ]);
}

/// What fails on evaluation is no single word: it is named where the user hooked it in.
#[test]
fn the_graph_names_a_log_revset_that_fails_on_evaluation() {
    use ConfigScope::{Repo as Repository, User};
    test_helpers::own_process!("the_graph_names_a_log_revset_that_fails_on_evaluation");
    let fails = "exactly(none(), 1)";
    let fewer = "The revset has fewer than the expected 1 revisions (got 0)";
    assert_the_log_revset_names(&[
        (log(fails), String::new(), "resolution", fewer, "revsets.log", User),
        (log("a"), alias("a", fails), "resolution", fewer, "revsets.log", User),
        (
            alias("a", fails),
            alias("builtin_log()", "a"),
            "resolution",
            fewer,
            "revset-aliases.builtin_log()",
            Repository,
        ),
    ]);
}

/// What the new information must not change: the errors jj's start and a broken `immutable_heads()`
/// give, and a search with a text of its own. A file the app does not edit has no scope.
#[test]
fn only_the_configs_own_log_revset_is_named() {
    test_helpers::own_process!("only_the_configs_own_log_revset_is_named");
    let mut fx = fx();
    let in_user = |setting: &str| named(setting, &fx.user, Some(ConfigScope::User));

    fs::write(&fx.user, "revsets.log = 'nope('\n").expect("user config");
    let err = configured_graph(&mut fx.repo, None).expect_err("jj's start");
    let (_, _, fault) = config_error(&err).expect("a config error");
    assert_eq!(fault, Some(&in_user("revsets.log")));

    let broken_heads =
        "revsets.log = 'immutable_heads() | @'\n".to_owned() + &aliases(&[("immutable_heads()", "gone")]);
    fs::write(&fx.user, broken_heads).expect("user config");
    let err = configured_graph(&mut fx.repo, None).expect_err("the alias");
    let (_, _, fault) = config_error(&err).expect("a config error");
    assert_eq!(fault, Some(&in_user("revset-aliases.immutable_heads()")));

    fs::write(&fx.user, "revsets.log = 'gone'\nrevsets.short-prefixes = 'all()'\n").expect("user config");
    for search in ["missing", "nope(", "exactly(none(), 1)"] {
        let err = configured_graph(&mut fx.repo, Some(search)).expect_err(search);
        let (_, _, fault) = revset_error(&err).expect("a revset error");
        assert_eq!(fault, None, "{search}");
    }

    fs::write(&fx.user, "").expect("repair");
    let workspace_file = config_path(Some(&fx.root), ConfigScope::Workspace)
        .result
        .expect("path")
        .remove(0);
    fs::write(&workspace_file, "revsets.log = 'gone'\n").expect("workspace config");
    let err = configured_graph(&mut fx.repo, None).expect_err("the workspace's setting");
    let (_, _, fault) = revset_error(&err).expect("a revset error");
    assert_eq!(fault, Some(&named("revsets.log", &workspace_file, None)));
}

/// `revsets.log-graph-prioritize` goes with every search, so it is always named itself: the app can
/// then tell its error from the search's.
#[test]
fn the_graph_names_a_broken_prioritize_setting_whatever_the_search() {
    test_helpers::own_process!("the_graph_names_a_broken_prioritize_setting_whatever_the_search");
    let mut fx = fx();
    let setting = "revsets.log-graph-prioritize";
    let fault = named(setting, &fx.user, Some(ConfigScope::User));
    for (text, variant) in [("nope(", "parse"), ("missing", "resolution"), ("a", "resolution")] {
        let toml = format!("{setting} = '{text}'\n") + &aliases(&[("a", "missing")]);
        fs::write(&fx.user, toml).expect("user config");
        for search in [None, Some("all()")] {
            let err = configured_graph(&mut fx.repo, search).expect_err(text);
            let (found, _, named) = revset_error(&err).expect("a revset error");
            assert_eq!((found, named), (variant, Some(&fault)), "{text} {search:?}");
        }
        // Another text than the setting's is the caller's own.
        let err = fx
            .repo
            .graph_topology("all()", "gone", "", &[], false)
            .expect_err("gone");
        assert_eq!(revset_error(&err).expect("a revset error").2, None);
    }
    fs::write(&fx.user, format!("{setting} = 'exactly(none(), 1)'\n")).expect("user config");
    let err = configured_graph(&mut fx.repo, Some("all()")).expect_err("evaluation");
    assert!(matches!(err, RevsetError::JjLibError(_)), "{err:?}");
}

/// `trunk()`, an anchor of every request, and `immutable_heads()` go with every search. Their failure
/// is a config error, so the app does not take it for the search's.
#[test]
fn a_broken_text_beside_a_sound_search_is_a_config_error() {
    test_helpers::own_process!("a_broken_text_beside_a_sound_search_is_a_config_error");
    let mut fx = fx();
    // Settings of their own, so that jj's start reads no `trunk()`.
    let own = log("all()") + &short("all()");
    let heads = |definition| ("immutable_heads()", definition);
    let found = fx
        .repo
        .graph_topology("root()", "none()", "", &[], false)
        .expect("topology");
    let id = found.nodes[0].meta.change_id.as_str();
    let rows = [
        (
            own.clone() + &aliases(&[heads("none()"), ("trunk()", "nope(")]),
            "expected <",
            "revset-aliases.trunk()",
        ),
        (
            own + &aliases(&[heads("none()"), ("trunk()", "a"), ("a", "nope(")]),
            "expected <",
            "revset-aliases.a",
        ),
        // What could be an id loads the short-prefixes set, and that fails first.
        (
            log("all()") + &short("missing") + &aliases(&[heads(id)]),
            "short-prefixes",
            "revsets.short-prefixes",
        ),
        (log("missing") + &aliases(&[heads(id)]), "short-prefixes", "revsets.log"),
        (
            log("missing") + &aliases(&[heads("none()"), ("trunk()", id)]),
            "short-prefixes",
            "revsets.log",
        ),
        (
            log("missing") + &format!("revsets.log-graph-prioritize = '{id}'\n") + &aliases(&[heads("none()")]),
            "short-prefixes",
            "revsets.log",
        ),
    ];
    let mut wrong = Vec::new();
    for (toml, text, setting) in rows {
        fs::write(&fx.user, &toml).expect("user config");
        let fault = named(setting, &fx.user, Some(ConfigScope::User));
        let result = configured_graph(&mut fx.repo, Some("root()"));
        let found = result.as_ref().err().and_then(config_error);
        if !matches!(found, Some((reason, _, f)) if reason.contains(text) && f == Some(&fault)) {
            wrong.push((toml, result));
        }
    }
    assert!(wrong.is_empty(), "{} rows: {wrong:#?}", wrong.len());

    // The config error keeps jj's hint too.
    let toml = log("all()") + &short("all()") + &aliases(&[heads("none()"), ("trunk()", "root()^")]);
    fs::write(&fx.user, toml).expect("user config");
    let err = configured_graph(&mut fx.repo, Some("root()")).expect_err("the operator");
    let (_, hints, _) = config_error(&err).expect("a config error");
    assert_eq!(hints, ["Did you mean `-` for parents?"]);
}

/// The fault of an open, a creation or a conversion that the config refuses.
#[track_caller]
fn refused(outcome: CreationOutcome) -> ConfigFault {
    let Err(RepoError::Config { fault: Some(fault), .. }) = outcome.result else {
        panic!("expected a config fault, got {:?}", outcome.result);
    };
    *fault
}

/// A project that does not open, is not created, cloned or converted because of a config file names
/// that file, so the app can lead there without an open project.
#[test]
fn a_refused_open_creation_or_conversion_names_the_file_to_repair() {
    test_helpers::own_process!("a_refused_open_creation_or_conversion_names_the_file_to_repair");
    let fx = fx();
    let file = |path: &Path, scope| ConfigFault {
        setting: None,
        path: Some(path.to_owned()),
        scope,
        template: None,
    };
    let secure = |scope| config_path(Some(&fx.root), scope).result.expect("path").remove(0);
    for (path, scope) in [
        (secure(ConfigScope::Repo), Some(ConfigScope::Repo)),
        (secure(ConfigScope::Workspace), None),
    ] {
        fs::write(&path, "[user\n").expect("break");
        assert_eq!(refused(Repo::open_with_report(&fx.root)), file(&path, scope));
        fs::write(&path, "").expect("repair");
    }

    let new = fx.tmp.path().join("new");
    let init = || {
        Repo::init(&InitOptions {
            path: new.clone(),
            backend: Some(Backend::Git),
            colocate: Some(true),
            ..Default::default()
        })
    };
    let clone = || {
        let options = CloneOptions {
            source: "file:///nowhere".to_owned(),
            destination: new.clone(),
            ..Default::default()
        };
        Repo::clone(&options, &|_| {}, None)
    };
    let git = fx.tmp.path().join("git");
    fs::create_dir_all(git.join(".git")).expect("a Git directory");
    fs::write(&fx.user, "[user\n").expect("break");
    for outcome in [
        Repo::open_with_report(&fx.root),
        init(),
        clone(),
        convert_colocated(&git),
    ] {
        assert_eq!(refused(outcome), file(&fx.user, Some(ConfigScope::User)));
    }
    assert!(!new.exists(), "a refused creation writes nothing");

    // A setting that only the new project's own start reads is named as well.
    fs::write(&fx.user, "[revset-aliases]\n'immutable_heads()' = '('\n").expect("break");
    let fault = refused(init());
    assert_eq!(
        (fault.setting.as_deref(), fault.path, fault.scope),
        (
            Some("revset-aliases.immutable_heads()"),
            Some(fx.user.clone()),
            Some(ConfigScope::User)
        )
    );
}

/// The scope is the one whose Config file page opens the file. No page opens a second user file, a
/// `conf.d` file behind the main one, or the workspace's file. A file that is no valid TOML sets
/// nothing, so the file alone is the fault.
#[test]
fn the_fault_has_a_scope_only_for_a_file_the_app_edits() {
    test_helpers::own_process!("the_fault_has_a_scope_only_for_a_file_the_app_edits");
    let mut fx = fx();
    let mut check = |path: &Path, scope: Option<ConfigScope>| {
        let was = fs::read_to_string(path).unwrap_or_default();
        fs::write(path, "templates.commit_summary = 'self.id('\n").expect("break");
        let found = fault(&mut fx.repo, &fx.at);
        assert_eq!((found.path.as_deref(), found.scope), (Some(path), scope));

        fs::write(path, "[user\n").expect("break");
        let err = graph(&mut fx.repo, DEFAULT_LOG_REVSET).expect_err("no TOML");
        let (reason, hints, fault) = config_error(&err).expect("a config error");
        assert!(
            reason.starts_with("Configuration cannot be parsed as TOML document\nCaused by: TOML parse error"),
            "{reason}"
        );
        assert_eq!(hints, [format!("Check the config file: {}", path.display())]);
        let file = ConfigFault {
            setting: None,
            path: Some(path.to_owned()),
            scope,
            template: None,
        };
        assert_eq!(fault, Some(&file));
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
