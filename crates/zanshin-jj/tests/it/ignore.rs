// SPDX-License-Identifier: MIT

//! Integration tests for `Repo::ignore_options`, `Repo::ignore_matches` and `Repo::ignore`: every
//! rule is composed by the crate and then read by jj's own snapshot on a real repository.

use std::fs;
use std::os::unix::fs::{symlink, PermissionsExt as _};
use std::path::{Path, PathBuf};

use zanshin_jj::{Backend, ChangeId, IgnoreChoice, IgnoreMatch, IgnorePlace, MutateError, Repo};

use crate::file_track_untrack::{
    at_paths, colocated_fx, git, git_fx, head_op_description, init, op_count, pin_env_with_home, sparse, strings,
    write, Fx,
};

const PLACES: [IgnorePlace; 4] = [
    IgnorePlace::Project,
    IgnorePlace::Folder,
    IgnorePlace::InfoExclude,
    IgnorePlace::Global,
];

fn open(fx: &Fx) -> Repo {
    Repo::open(&fx.root).expect("open")
}

/// Moves everything in `@` into a parent: what was there is committed, `@` is a new change on it.
fn commit_all(repo: &mut Repo) {
    repo.new_change(&[ChangeId("@".to_owned())], &[], &[]).expect("new");
}

/// The rules offered for `path`, as `(choice, rule)` at `place`.
fn rules(repo: &mut Repo, path: &str, folder: bool, place: IgnorePlace) -> Vec<(IgnoreChoice, String)> {
    let options = repo.ignore_options(path, folder).expect("options");
    let at_place = options.rules.into_iter().filter(|rule| rule.place == place);
    at_place.map(|rule| (rule.choice, rule.rule)).collect()
}

fn rule(choice: IgnoreChoice, text: &str) -> (IgnoreChoice, String) {
    (choice, text.to_owned())
}

/// The places offered for `path`, with the path to show.
fn targets(repo: &mut Repo, path: &str) -> Vec<(IgnorePlace, String)> {
    let targets = repo.ignore_options(path, false).expect("options").targets;
    targets.into_iter().map(|target| (target.place, target.path)).collect()
}

fn matches(repo: &mut Repo, path: &str, place: IgnorePlace, rule: &str) -> Vec<(String, bool)> {
    let found = repo.ignore_matches(path, place, rule).expect("matches");
    found
        .into_iter()
        .map(|IgnoreMatch { path, committed }| (path, committed))
        .collect()
}

fn found(path: &str, committed: bool) -> (String, bool) {
    (path.to_owned(), committed)
}

fn read(root: &Path, rel: &str) -> String {
    fs::read_to_string(root.join(rel)).expect("read")
}

// ── The choices and their rules ──────────────────────────────────────────────────

#[test]
fn a_file_in_a_folder_gets_every_choice_at_every_place() {
    use IgnoreChoice::{Extension, ExtensionHere, File, Folder, Name};
    let fx = git_fx("");
    write(&fx.root, "build/out.log", "x");
    let mut repo = open(&fx);

    let from_the_root = [
        rule(File, "/build/out.log"),
        rule(Name, "out.log"),
        rule(Extension, "*.log"),
        rule(ExtensionHere, "/build/*.log"),
        rule(Folder, "/build/"),
    ];
    for place in [IgnorePlace::Project, IgnorePlace::InfoExclude, IgnorePlace::Global] {
        assert_eq!(rules(&mut repo, "build/out.log", false, place), from_the_root);
    }
    assert_eq!(
        rules(&mut repo, "build/out.log", false, IgnorePlace::Folder),
        [
            rule(File, "/out.log"),
            rule(Name, "out.log"),
            rule(Extension, "*.log"),
            rule(ExtensionHere, "/*.log"),
        ],
        "a folder's own .gitignore cannot ignore that folder"
    );
}

#[test]
fn a_choice_that_does_not_fit_is_left_out() {
    use IgnoreChoice::{Extension, ExtensionHere, File, Name};
    let fx = git_fx("");
    let mut repo = open(&fx);

    for name in ["Makefile", ".env", "a."] {
        assert_eq!(
            rules(&mut repo, name, false, IgnorePlace::Project),
            [rule(File, &format!("/{name}")), rule(Name, name)],
        );
        let places: Vec<_> = targets(&mut repo, name).into_iter().map(|(place, _)| place).collect();
        assert!(!places.contains(&IgnorePlace::Folder), "{name} is in the root");
    }
    assert_eq!(
        rules(&mut repo, "a.txt", false, IgnorePlace::Project),
        [
            rule(File, "/a.txt"),
            rule(Name, "a.txt"),
            rule(Extension, "*.txt"),
            rule(ExtensionHere, "/*.txt"),
        ]
    );
}

#[test]
fn a_file_with_two_extensions_gets_a_choice_for_both_after_the_last_ones() {
    use IgnoreChoice::{DoubleExtension, Extension, ExtensionHere, File, Folder, Name};
    let fx = git_fx("");
    let mut repo = open(&fx);

    assert_eq!(
        rules(&mut repo, "lib/model_1.g.dart", false, IgnorePlace::Project),
        [
            rule(File, "/lib/model_1.g.dart"),
            rule(Name, "model_1.g.dart"),
            rule(Extension, "*.dart"),
            rule(DoubleExtension, "*.g.dart"),
            rule(ExtensionHere, "/lib/*.dart"),
            rule(Folder, "/lib/"),
        ]
    );
    let mut double = |name: &str, place| {
        let offered = rules(&mut repo, name, false, place);
        offered
            .into_iter()
            .find_map(|(choice, text)| (choice == DoubleExtension).then_some(text))
    };
    for (name, expected) in [("jquery.min.js", "*.min.js"), ("archive.tar.gz", "*.tar.gz")] {
        for place in [IgnorePlace::Project, IgnorePlace::InfoExclude, IgnorePlace::Global] {
            assert_eq!(double(name, place).as_deref(), Some(expected), "{name} at {place:?}");
        }
        let below = double(&format!("d/{name}"), IgnorePlace::Folder);
        assert_eq!(below.as_deref(), Some(expected), "{name} in its folder's file");
    }
    for name in [
        "main.dart",
        "Makefile",
        ".env",
        ".env.local",
        "notes.1.2.txt",
        "a..gz",
        "a.b.",
    ] {
        assert_eq!(double(name, IgnorePlace::Project), None, "{name}");
    }
}

/// jj itself reads the composed rule: a generated file leaves `@`, a hand-written one stays.
#[test]
fn jj_ignores_only_the_files_with_both_extensions() {
    let fx = git_fx("");
    for name in ["lib/model_1.g.dart", "lib/deep/b.g.dart", "lib/main.dart"] {
        write(&fx.root, name, "x");
    }
    let mut repo = open(&fx);
    repo.snapshot().expect("snapshot");
    let offered = rules(&mut repo, "lib/model_1.g.dart", false, IgnorePlace::Folder);
    let (_, text) = offered
        .iter()
        .find(|(choice, _)| *choice == IgnoreChoice::DoubleExtension)
        .expect("offered");

    let untracked = strings(&["lib/deep/b.g.dart", "lib/model_1.g.dart"]);
    repo.ignore("lib/model_1.g.dart", IgnorePlace::Folder, text, &untracked)
        .expect("ignore");

    assert_eq!(read(&fx.root, "lib/.gitignore"), "*.g.dart\n");
    assert_eq!(at_paths(&fx.root), strings(&["lib/.gitignore", "lib/main.dart"]));
}

#[test]
fn a_folder_gets_the_folder_only() {
    let fx = git_fx("");
    let mut repo = open(&fx);

    assert_eq!(
        rules(&mut repo, "a/b", true, IgnorePlace::Project),
        [rule(IgnoreChoice::Folder, "/a/b/")]
    );
    assert_eq!(
        rules(&mut repo, "a/b", true, IgnorePlace::Folder),
        [rule(IgnoreChoice::Folder, "/b/")],
        "from the .gitignore of the folder that holds it"
    );
}

/// No line of an ignore file can hold a line feed, and a reader drops a carriage return at a
/// line's end.
#[test]
fn a_name_with_a_line_break_gets_only_the_rules_that_fit_on_one_line() {
    use IgnoreChoice::{Extension, ExtensionHere, Folder};
    let fx = git_fx("");
    let mut repo = open(&fx);

    assert_eq!(
        rules(&mut repo, "d/a\nb.log", false, IgnorePlace::Project),
        [
            rule(Extension, "*.log"),
            rule(ExtensionHere, "/d/*.log"),
            rule(Folder, "/d/")
        ]
    );
    assert_eq!(
        rules(&mut repo, "d/x.log\r", false, IgnorePlace::Project),
        [rule(Folder, "/d/")]
    );
}

#[test]
fn a_path_that_is_not_in_the_project_is_refused() {
    let fx = git_fx("");
    let mut repo = open(&fx);

    for path in ["", ".", "../x"] {
        let refused = repo.ignore_options(path, false).expect_err("no path in the project");
        assert!(matches!(refused, MutateError::InvalidInput { .. }), "{refused:?}");
    }
}

/// Each name beside one that a rule without escapes would hit, or that shows that it hits nothing.
#[test]
fn jj_ignores_only_the_file_whose_name_has_pattern_characters() {
    for (name, other) in [
        ("a[1].txt", "a1.txt"),
        ("*.txt", "b.txt"),
        ("a?c", "abc"),
        ("#x", "x"),
        ("!x", "x"),
        ("trailing ", "trailing"),
        ("two  ", "two"),
        ("a\\b", "ab"),
        ("\\!y", "!y"),
    ] {
        for choice in [IgnoreChoice::File, IgnoreChoice::Name] {
            for place in [IgnorePlace::Project, IgnorePlace::Folder] {
                let fx = git_fx("");
                write(&fx.root, &format!("d/{name}"), "x");
                write(&fx.root, &format!("d/{other}"), "x");
                let mut repo = open(&fx);
                repo.snapshot().expect("snapshot");
                let path = format!("d/{name}");
                let offered = rules(&mut repo, &path, false, place);
                let (_, text) = offered
                    .iter()
                    .find(|(offered, _)| *offered == choice)
                    .unwrap_or_else(|| panic!("{choice:?} of {name:?} at {place:?} in {offered:?}"));

                assert_eq!(
                    matches(&mut repo, &path, place, text),
                    [found(&path, false)],
                    "{name:?} as {text:?}"
                );
                repo.ignore(&path, place, text, std::slice::from_ref(&path))
                    .unwrap_or_else(|e| panic!("{name:?} as {text:?}: {e:?}"));

                let tracked = at_paths(&fx.root);
                assert!(!tracked.contains(&path), "{name:?} as {text:?}");
                assert!(tracked.contains(&format!("d/{other}")), "{name:?} as {text:?}");
            }
        }
    }
}

#[test]
fn an_extension_with_pattern_characters_is_escaped_too() {
    let fx = git_fx("");
    for name in ["d/a.g.b?c", "d/x.g.b?c", "d/x.g.bac"] {
        write(&fx.root, name, "x");
    }
    let mut repo = open(&fx);
    repo.snapshot().expect("snapshot");

    let mut offered = rules(&mut repo, "d/a.g.b?c", false, IgnorePlace::Project);
    offered.retain(|(choice, _)| {
        matches!(
            choice,
            IgnoreChoice::Extension | IgnoreChoice::DoubleExtension | IgnoreChoice::ExtensionHere
        )
    });
    assert_eq!(offered.len(), 3, "{offered:?}");
    for (_, text) in offered {
        assert_eq!(
            matches(&mut repo, "d/a.g.b?c", IgnorePlace::Project, &text),
            [found("d/a.g.b?c", false), found("d/x.g.b?c", false)],
            "{text}"
        );
    }
}

#[test]
fn a_folder_name_with_pattern_characters_is_escaped_too() {
    let fx = git_fx("");
    write(&fx.root, "a[1]/x*y/f.log", "x");
    write(&fx.root, "a1/xzy/f.log", "x");
    let mut repo = open(&fx);
    repo.snapshot().expect("snapshot");

    for (path, folder, expected) in [("a[1]/x*y/f.log", false, 3), ("a[1]/x*y", true, 1)] {
        let mut anchored = rules(&mut repo, path, folder, IgnorePlace::Project);
        anchored.retain(|(_, text)| text.starts_with('/'));
        assert_eq!(anchored.len(), expected, "{anchored:?}");
        for (_, text) in anchored {
            assert_eq!(
                matches(&mut repo, path, IgnorePlace::Project, &text),
                [found("a[1]/x*y/f.log", false)],
                "{text}"
            );
        }
    }
}

// ── The places ───────────────────────────────────────────────────────────────────

#[test]
fn the_places_show_the_files_jj_reads_with_a_git_directory_inside() {
    test_helpers::own_process!("the_places_show_the_files_jj_reads_with_a_git_directory_inside");
    let home = pin_env_with_home();
    // SAFETY: this test runs alone in its own process (`own_process!`).
    unsafe { std::env::set_var("XDG_CONFIG_HOME", "") };
    let fx = git_fx("");
    let mut repo = open(&fx);
    let shown = |global: &str| {
        [
            (IgnorePlace::Project, ".gitignore".to_owned()),
            (IgnorePlace::Folder, "build/.gitignore".to_owned()),
            (IgnorePlace::InfoExclude, ".jj/repo/store/git/info/exclude".to_owned()),
            (IgnorePlace::Global, global.to_owned()),
        ]
    };

    // `$HOME` is a link on macOS (`/var` to `/private/var`), so use the real one for this row.
    // SAFETY: as above.
    unsafe { std::env::set_var("HOME", home.canonicalize().expect("real home")) };
    assert_eq!(targets(&mut repo, "build/out.log"), shown("~/.config/git/ignore"));

    let config = fx.root.join(".jj/repo/store/git/config");
    let config = config.to_str().expect("utf-8 path");
    for (configured, expected) in [
        ("~/my-ignores", "~/my-ignores"),
        ("tools/ignores", "tools/ignores"),
        ("/nowhere/ignores", "/nowhere/ignores"),
    ] {
        git(&["config", "--file", config, "core.excludesFile", configured], &fx.root);
        assert_eq!(targets(&mut repo, "build/out.log"), shown(expected));
    }
}

/// An empty value names the project's folder. jj reads regular files only.
#[test]
fn a_global_path_that_is_no_file_is_not_offered() {
    let fx = colocated_fx();
    let mut repo = open(&fx);
    for configured in ["", "/dev/null"] {
        git(&["config", "core.excludesFile", configured], &fx.root);
        let places: Vec<_> = targets(&mut repo, "a.log")
            .into_iter()
            .map(|(place, _)| place)
            .collect();
        assert_eq!(
            places,
            [IgnorePlace::Project, IgnorePlace::InfoExclude],
            "{configured:?}"
        );
    }
}

/// Makes `core.excludesFile` a link to the file `shared` in `root`, and gives the link's path.
fn link_global_file(root: &Path) -> PathBuf {
    let global = root.join("global-ignore");
    symlink(root.join("shared"), &global).expect("link");
    git(&["config", "core.excludesFile", global.to_str().expect("UTF-8")], root);
    global
}

/// jj skips a `.gitignore` that is a link, also one that points to nothing; it reads the other
/// files through a link.
#[test]
fn a_gitignore_that_is_a_link_is_not_offered() {
    let fx = colocated_fx();
    write(&fx.root, "build/out.log", "x");
    write(&fx.root, "shared", "x\n");
    let exclude = fx.root.join(".git/info/exclude");
    fs::create_dir_all(exclude.parent().expect("parent")).expect("info");
    let _ = fs::remove_file(&exclude);
    symlink(fx.root.join("shared"), &exclude).expect("link");
    link_global_file(&fx.root);
    symlink(fx.root.join("nowhere"), fx.root.join("build/.gitignore")).expect("link to nothing");
    let mut repo = open(&fx);
    let places = |repo: &mut Repo| {
        let options = repo.ignore_options("build/out.log", false).expect("options");
        let places: Vec<_> = options.targets.iter().map(|target| target.place).collect();
        assert!(
            options.rules.iter().all(|rule| places.contains(&rule.place)),
            "{options:?}"
        );
        places
    };

    assert_eq!(
        places(&mut repo),
        [IgnorePlace::Project, IgnorePlace::InfoExclude, IgnorePlace::Global]
    );
    symlink(fx.root.join("shared"), fx.root.join(".gitignore")).expect("link");
    assert_eq!(places(&mut repo), [IgnorePlace::InfoExclude, IgnorePlace::Global]);
}

#[test]
fn the_places_of_a_colocated_project_and_of_one_without_git() {
    let colocated = colocated_fx();
    let mut repo = open(&colocated);
    let shown: Vec<_> = targets(&mut repo, "build/out.log")
        .into_iter()
        .take(3)
        .map(|(_, path)| path)
        .collect();
    assert_eq!(shown, [".gitignore", "build/.gitignore", ".git/info/exclude"]);

    let native = init(None, "");
    let places: Vec<_> = targets(&mut open(&native), "build/out.log")
        .into_iter()
        .map(|(place, _)| place)
        .collect();
    assert_eq!(places, [IgnorePlace::Project, IgnorePlace::Folder, IgnorePlace::Global]);
    let refused = open(&native)
        .ignore("build/out.log", IgnorePlace::InfoExclude, "*.log", &[])
        .expect_err("no info/exclude without Git");
    assert!(matches!(refused.error, MutateError::InvalidInput { .. }), "{refused:?}");
}

/// The rule goes where the place says, and jj leaves a NEW matching file alone.
fn assert_every_place_works(make: impl Fn() -> Fx) {
    for place in PLACES {
        let fx = make();
        write(&fx.root, "build/out.log", "x");
        let mut repo = open(&fx);

        repo.ignore("build/out.log", place, "*.log", &strings(&["build/out.log"]))
            .expect("ignore");

        write(&fx.root, "build/later.log", "x");
        write(&fx.root, "build/later.txt", "x");
        repo.snapshot().expect("snapshot");
        let tracked = at_paths(&fx.root);
        assert!(
            !tracked
                .iter()
                .any(|path| ["build/out.log", "build/later.log"].contains(&path.as_str())),
            "{place:?}: {tracked:?}"
        );
        assert!(
            tracked.contains(&"build/later.txt".to_owned()),
            "{place:?}: {tracked:?}"
        );
        assert!(fx.root.join("build/out.log").exists(), "the file stays on disk");
        let shown = &targets(&mut repo, "build/out.log")
            .into_iter()
            .find_map(|(offered, path)| (offered == place).then_some(path))
            .expect("offered");
        let file = shown.strip_prefix("~/").map_or_else(
            || fx.root.join(shown),
            |rest| Path::new(&std::env::var("HOME").expect("home")).join(rest),
        );
        let written = fs::read_to_string(&file).expect("the ignore file");
        assert!(written.ends_with("*.log\n"), "{}: {written:?}", file.display());
        fs::remove_file(&file).expect("clean for the next place");
    }
}

#[test]
fn a_rule_works_at_every_place_colocated_and_not() {
    test_helpers::own_process!("a_rule_works_at_every_place_colocated_and_not");
    pin_env_with_home();
    assert_every_place_works(|| git_fx(""));
    assert_every_place_works(colocated_fx);
}

#[test]
fn a_rule_works_at_every_place_with_a_configured_excludes_file() {
    test_helpers::own_process!("a_rule_works_at_every_place_with_a_configured_excludes_file");
    let home = pin_env_with_home();
    assert_every_place_works(|| {
        let fx = colocated_fx();
        // Its folder does not exist yet.
        git(&["config", "core.excludesFile", "~/deep/er/ignores"], &fx.root);
        fx
    });
    assert!(home.join("deep/er").is_dir(), "the folder was created");
}

// ── The matched files ────────────────────────────────────────────────────────────

#[test]
fn matched_are_new_changed_and_unchanged_files_and_a_parent_makes_one_committed() {
    let fx = git_fx("");
    write(&fx.root, "changed.log", "x");
    write(&fx.root, "logs/same.log", "x");
    write(&fx.root, "other.txt", "x");
    let mut repo = open(&fx);
    commit_all(&mut repo);
    write(&fx.root, "changed.log", "edited");
    write(&fx.root, "build/new.log", "x");
    repo.snapshot().expect("snapshot");
    let before = op_count(&mut repo);

    assert_eq!(
        matches(&mut repo, "build/new.log", IgnorePlace::Project, "*.log"),
        [
            found("build/new.log", false),
            found("changed.log", true),
            found("logs/same.log", true)
        ]
    );
    assert_eq!(
        matches(&mut repo, "build/new.log", IgnorePlace::Folder, "*.log"),
        [found("build/new.log", false)],
        "a folder's .gitignore holds there and below"
    );
    assert_eq!(
        matches(&mut repo, "build/new.log", IgnorePlace::Project, "/logs/"),
        [found("logs/same.log", true)],
        "a matched folder takes its files with it"
    );
    assert_eq!(matches(&mut repo, "build/new.log", IgnorePlace::Project, "*.nope"), []);
    write(&fx.root, "unseen.log", "x");
    assert_eq!(
        matches(&mut repo, "build/new.log", IgnorePlace::Project, "/unseen.log"),
        []
    );
    assert_eq!(op_count(&mut repo), before, "the reads take no snapshot");
}

/// The file is in the second parent only, so the first parent's tree alone would call it new.
#[test]
fn a_file_of_any_parent_is_committed() {
    let fx = git_fx("");
    let mut repo = open(&fx);
    let root_id = ChangeId("z".repeat(32));
    let side = |repo: &mut Repo, name: &str| {
        let made = repo.new_change(std::slice::from_ref(&root_id), &[], &[]).expect("side");
        write(&fx.root, name, "x");
        repo.snapshot().expect("snapshot");
        made.new_change_ids[0].clone()
    };
    let first = side(&mut repo, "one.log");
    let second = side(&mut repo, "two.log");
    repo.new_change(&[first, second], &[], &[]).expect("merge");

    assert_eq!(
        matches(&mut repo, "one.log", IgnorePlace::Project, "*.log"),
        [found("one.log", true), found("two.log", true)]
    );
}

#[test]
fn a_rule_that_is_not_one_line_is_refused_everywhere() {
    let fx = git_fx("");
    let mut repo = open(&fx);
    let before = op_count(&mut repo);

    for rule in ["", "   ", "a\nb", "a\r"] {
        let read = repo
            .ignore_matches("a", IgnorePlace::Project, rule)
            .expect_err("not a rule");
        assert!(matches!(read, MutateError::InvalidInput { .. }), "{rule:?}: {read:?}");
        let write = repo
            .ignore("a", IgnorePlace::Project, rule, &[])
            .expect_err("not a rule");
        assert!(
            matches!(write.error, MutateError::InvalidInput { .. }),
            "{rule:?}: {write:?}"
        );
    }
    assert!(!fx.root.join(".gitignore").exists());
    assert_eq!(op_count(&mut repo), before);
}

#[test]
fn a_workspace_without_a_working_copy_has_no_matched_files() {
    let fx = git_fx("");
    let mut repo = open(&fx);
    repo.workspace_forget(&[]).expect("forget this workspace");

    let refused = repo
        .ignore_matches("a", IgnorePlace::Project, "a")
        .expect_err("no working copy");

    assert!(matches!(refused, MutateError::NoWorkingCopy), "{refused:?}");
}

// ── Stopping to track ────────────────────────────────────────────────────────────

#[test]
fn only_the_given_files_leave_at_and_all_stay_on_disk() {
    let fx = git_fx("");
    write(&fx.root, "a.log", "a");
    write(&fx.root, "b.log", "b");
    let mut repo = open(&fx);
    commit_all(&mut repo);

    let result = repo
        .ignore("a.log", IgnorePlace::Project, "*.log", &strings(&["a.log"]))
        .expect("ignore");

    assert!(result.mutation.committed);
    assert_eq!(at_paths(&fx.root), strings(&[".gitignore", "b.log"]));
    assert_eq!(
        (read(&fx.root, "a.log"), read(&fx.root, "b.log")),
        ("a".to_owned(), "b".to_owned())
    );
    assert_eq!(head_op_description(&mut repo), "untrack paths");

    repo.undo(false).expect("undo");
    assert_eq!(at_paths(&fx.root), strings(&[".gitignore", "a.log", "b.log"]));
    assert_eq!(read(&fx.root, ".gitignore"), "*.log\n", "the rule stays");
}

#[test]
fn with_nothing_to_untrack_only_the_rule_is_written() {
    let fx = git_fx("");
    write(&fx.root, "a.log", "a");
    let mut repo = open(&fx);
    repo.snapshot().expect("snapshot");
    let before = op_count(&mut repo);

    let result = repo
        .ignore("a.log", IgnorePlace::Project, "*.log", &[])
        .expect("ignore");

    assert!(!result.mutation.committed, "no operation of its own");
    assert_eq!(at_paths(&fx.root), strings(&[".gitignore", "a.log"]), "still tracked");
    assert_eq!(op_count(&mut repo), before + 1, "the snapshot of the new .gitignore");
    assert_eq!(head_op_description(&mut repo), "snapshot working copy");
}

// ── Writing the line ─────────────────────────────────────────────────────────────

#[test]
fn the_line_joins_the_file_and_the_rest_stays_byte_for_byte() {
    for (old, new) in [
        ("", "*.log\n"),
        ("a\n", "a\n*.log\n"),
        ("a", "a\n*.log\n"),
        ("a\r\nb\r\n", "a\r\nb\r\n*.log\r\n"),
        ("a\r\nb", "a\r\nb\r\n*.log\r\n"),
        ("*.logs\n\n  x \n", "*.logs\n\n  x \n*.log\n"),
        ("*.log\na\n", "*.log\na\n"),
        ("a\r\n*.log\r\n", "a\r\n*.log\r\n"),
        ("a\n*.log", "a\n*.log"),
    ] {
        let fx = git_fx("");
        write(&fx.root, ".gitignore", old);
        open(&fx)
            .ignore("a.log", IgnorePlace::Project, "*.log", &[])
            .expect("ignore");
        assert_eq!(read(&fx.root, ".gitignore"), new, "after {old:?}");
    }
}

#[test]
fn a_file_that_is_not_utf_8_keeps_its_bytes() {
    let fx = git_fx("");
    fs::write(fx.root.join(".gitignore"), b"caf\xe9\n").expect("latin-1 file");
    open(&fx)
        .ignore("a.log", IgnorePlace::Project, "*.log", &[])
        .expect("ignore");
    let written = fs::read(fx.root.join(".gitignore")).expect("read");
    assert_eq!(written, b"caf\xe9\n*.log\n");
}

#[test]
fn a_link_is_kept_and_its_target_written() {
    let fx = colocated_fx();
    write(&fx.root, "shared-excludes", "x\n");
    let exclude = fx.root.join(".git/info/exclude");
    fs::create_dir_all(exclude.parent().expect("parent")).expect("info");
    let _ = fs::remove_file(&exclude);
    symlink(fx.root.join("shared-excludes"), &exclude).expect("link");
    write(&fx.root, "a.log", "a");
    let mut repo = open(&fx);

    repo.ignore("a.log", IgnorePlace::InfoExclude, "*.log", &strings(&["a.log"]))
        .expect("ignore");
    repo.ignore("a.tmp", IgnorePlace::InfoExclude, "*.tmp", &[])
        .expect("with nothing to untrack too");

    assert!(exclude.is_symlink());
    assert_eq!(read(&fx.root, "shared-excludes"), "x\n*.log\n*.tmp\n");
    assert!(!at_paths(&fx.root).contains(&"a.log".to_owned()));
}

#[test]
fn a_linked_global_file_is_kept_and_its_target_written() {
    let fx = colocated_fx();
    write(&fx.root, "shared", "x\n");
    let global = link_global_file(&fx.root);
    write(&fx.root, "a.log", "a");
    let mut repo = open(&fx);

    repo.ignore("a.log", IgnorePlace::Global, "*.log", &strings(&["a.log"]))
        .expect("ignore");
    repo.ignore("a.tmp", IgnorePlace::Global, "*.tmp", &[])
        .expect("with nothing to untrack too");

    assert!(global.is_symlink());
    assert_eq!(read(&fx.root, "shared"), "x\n*.log\n*.tmp\n");
    assert!(!at_paths(&fx.root).contains(&"a.log".to_owned()));
}

// ── Refusals ─────────────────────────────────────────────────────────────────────

#[test]
fn a_refused_untrack_leaves_the_ignore_file_as_it_was() {
    let fx = git_fx("");
    write(&fx.root, "build/out.log", "x");
    write(&fx.root, "build/.gitignore", "!out.log\n");
    write(&fx.root, ".gitignore", "a\r\nb");
    let mut repo = open(&fx);

    let refused = repo
        .ignore(
            "build/out.log",
            IgnorePlace::Project,
            "*.log",
            &strings(&["build/out.log"]),
        )
        .expect_err("build/.gitignore takes it back");

    assert!(
        matches!(&refused.error, MutateError::PathsNotIgnored { paths } if *paths == strings(&["build/out.log"])),
        "{refused:?}"
    );
    assert_eq!(refused.rule_kept, None);
    assert_eq!(read(&fx.root, ".gitignore"), "a\r\nb");
    assert!(at_paths(&fx.root).contains(&"build/out.log".to_owned()));
}

#[test]
fn a_refused_untrack_removes_the_file_and_the_folders_it_created() {
    let fx = git_fx("");
    write(&fx.root, "keep.txt", "x");
    let mut repo = open(&fx);

    let refused = repo
        .ignore(
            "gone/deep/out.log",
            IgnorePlace::Folder,
            "*.log",
            &strings(&["keep.txt"]),
        )
        .expect_err("keep.txt is not ignored");

    assert!(
        matches!(refused.error, MutateError::PathsNotIgnored { .. }),
        "{refused:?}"
    );
    assert_eq!(refused.rule_kept, None);
    assert!(!fx.root.join("gone").exists());
    repo.snapshot().expect("snapshot");
    assert_eq!(
        at_paths(&fx.root),
        strings(&["keep.txt"]),
        "and @ has no trace of it either"
    );
}

/// jj reads the ignore file of `@` while the one on disk is missing: a new file with one rule would
/// take its place, and jj would track what the others ignore.
#[test]
fn an_ignore_file_outside_the_sparse_patterns_is_not_replaced() {
    let fx = git_fx("");
    write(&fx.root, ".gitignore", "secret\n");
    write(&fx.root, "d/keep.txt", "x");
    let mut repo = open(&fx);
    repo.snapshot().expect("snapshot");
    sparse(&fx.root, "d");
    assert!(!fx.root.join(".gitignore").exists(), "not checked out");
    write(&fx.root, "d/secret", "x");
    write(&fx.root, "d/a.log", "x");
    let mut repo = open(&fx);

    let refused = repo
        .ignore("d/a.log", IgnorePlace::Project, "*.log", &[])
        .expect_err("the file is not checked out");

    assert!(
        matches!(&refused.error, MutateError::InvalidInput { reason, .. } if reason.contains("sparse")),
        "{refused:?}"
    );
    assert!(!fx.root.join(".gitignore").exists());
    repo.snapshot().expect("snapshot");
    assert!(!at_paths(&fx.root).contains(&"d/secret".to_owned()));
    repo.ignore("d/a.log", IgnorePlace::Folder, "*.log", &strings(&["d/a.log"]))
        .expect("the folder is checked out");
    assert_eq!(read(&fx.root, "d/.gitignore"), "*.log\n");
}

/// jj reads no `.gitignore` that is a link, so the call refuses it before writing: the link's target
/// keeps its bytes, and a missing target is not created.
#[test]
fn a_gitignore_that_is_a_link_is_refused_with_a_checked_file() {
    for old in [Some("x\n"), None] {
        let fx = git_fx("");
        let target = fx.root.parent().expect("parent").join(format!(
            "{}-shared",
            fx.root.file_name().expect("name").to_string_lossy()
        ));
        if let Some(old) = old {
            fs::write(&target, old).expect("target");
        }
        symlink(&target, fx.root.join(".gitignore")).expect("link");
        write(&fx.root, "a.log", "a");

        let refused = open(&fx)
            .ignore("a.log", IgnorePlace::Project, "*.log", &strings(&["a.log"]))
            .expect_err("jj does not read the link");

        assert!(
            matches!(&refused.error, MutateError::InvalidInput { reason, .. }
                if reason == ".gitignore is a symbolic link, which jj does not read"),
            "{refused:?}"
        );
        assert!(fx.root.join(".gitignore").is_symlink(), "the link stays");
        assert_eq!(fs::read_to_string(&target).ok().as_deref(), old);
        let _ = fs::remove_file(&target);
    }
}

/// Another ignore file may already ignore the checked files, so jj's untrack would succeed and the
/// rule would land where jj never reads it: the link is refused whatever is checked.
#[test]
fn a_gitignore_that_is_a_link_is_refused_while_another_file_ignores_the_checked_ones() {
    for (place, link, file) in [
        (IgnorePlace::Project, ".gitignore", "a.log"),
        (IgnorePlace::Folder, "build/.gitignore", "build/out.log"),
    ] {
        let fx = colocated_fx();
        write(&fx.root, file, "x");
        let mut repo = open(&fx);
        repo.snapshot().expect("snapshot");
        assert!(at_paths(&fx.root).contains(&file.to_owned()), "{file} is tracked");
        write(&fx.root, ".git/info/exclude", &format!("/{file}\n"));
        write(&fx.root, "shared", "x\n");
        let target = fx.root.join("shared");
        symlink(&target, fx.root.join(link)).expect("link");
        let before = op_count(&mut repo);

        let refused = repo
            .ignore(file, place, "*.log", &strings(&[file]))
            .expect_err("jj does not read the link");

        assert!(
            matches!(&refused.error, MutateError::InvalidInput { reason, .. }
                if *reason == format!("{link} is a symbolic link, which jj does not read")),
            "{refused:?}"
        );
        assert_eq!(refused.rule_kept, None);
        assert_eq!(read(&fx.root, "shared"), "x\n", "the target is unchanged");
        assert_eq!(op_count(&mut repo), before, "no operation");
        assert!(at_paths(&fx.root).contains(&file.to_owned()), "{file} is still tracked");
    }
}

/// With nothing to untrack the call refuses the link before writing too: also when the link's
/// target has the line already, or does not exist.
#[test]
fn a_gitignore_that_is_a_link_is_refused_with_nothing_to_untrack_too() {
    for (place, link) in [
        (IgnorePlace::Project, ".gitignore"),
        (IgnorePlace::Folder, "build/.gitignore"),
    ] {
        for old in [Some("x\n"), Some("*.log\n"), None] {
            let fx = git_fx("");
            write(&fx.root, "build/out.log", "x");
            if let Some(old) = old {
                write(&fx.root, "shared", old);
            }
            let target = fx.root.join("shared");
            symlink(&target, fx.root.join(link)).expect("link");
            let mut repo = open(&fx);
            let before = op_count(&mut repo);

            let refused = repo
                .ignore("build/out.log", place, "*.log", &[])
                .expect_err("jj does not read the link");

            assert!(
                matches!(&refused.error, MutateError::InvalidInput { reason, .. }
                    if *reason == format!("{link} is a symbolic link, which jj does not read")),
                "{refused:?}"
            );
            assert_eq!(refused.rule_kept, None);
            assert!(fx.root.join(link).is_symlink(), "the link stays");
            assert_eq!(fs::read_to_string(&target).ok().as_deref(), old);
            assert_eq!(op_count(&mut repo), before, "no snapshot");
            repo.snapshot().expect("snapshot");
            assert!(
                at_paths(&fx.root).contains(&"build/out.log".to_owned()),
                "jj does not read {old:?} through {link}"
            );
        }
    }
}

#[test]
fn a_file_that_cannot_be_written_or_read_is_named_and_nothing_runs() {
    let fx = git_fx("");
    write(&fx.root, ".gitignore", "a\n");
    write(&fx.root, "a.log", "a");
    let mut repo = open(&fx);
    repo.snapshot().expect("snapshot");
    let before = op_count(&mut repo);
    let file = fx.root.join(".gitignore");

    for (mode, reason) in [
        (0o444, "Failed to write .gitignore: "),
        (0o000, "Failed to read .gitignore: "),
    ] {
        fs::set_permissions(&file, fs::Permissions::from_mode(mode)).expect("permissions");
        let refused = repo
            .ignore("a.log", IgnorePlace::Project, "*.log", &strings(&["a.log"]))
            .expect_err("no access");
        assert!(
            matches!(&refused.error, MutateError::InvalidInput { reason: r, .. }
                if r.starts_with(reason) && r.contains("Permission denied")),
            "{refused:?}"
        );
    }
    fs::set_permissions(&file, fs::Permissions::from_mode(0o644)).expect("permissions");
    assert_eq!(read(&fx.root, ".gitignore"), "a\n");
    assert_eq!(op_count(&mut repo), before);
    assert!(at_paths(&fx.root).contains(&"a.log".to_owned()));
}

/// The folders are created, the file is not: the folders go again.
#[test]
fn a_folder_created_for_a_file_that_cannot_be_created_goes_again() {
    let fx = git_fx("");
    write(&fx.root, "no-files/x", "x");
    let no_files = fx.root.join("no-files");
    // Folders can be created in it and below, files cannot: no mode bits say that.
    let denied = std::process::Command::new("chmod")
        .args(["+a", "everyone deny add_file,directory_inherit"])
        .arg(&no_files)
        .status()
        .expect("chmod");
    assert!(denied.success());
    fs::create_dir_all(no_files.join("probe/deep")).expect("a folder can be created");

    let refused = open(&fx)
        .ignore("no-files/new/deep/a.log", IgnorePlace::Folder, "*.log", &[])
        .expect_err("the file cannot be created");

    assert!(
        matches!(&refused.error, MutateError::InvalidInput { reason, .. }
            if reason.starts_with("Failed to write no-files/new/deep/.gitignore: ")),
        "{refused:?}"
    );
    assert!(!no_files.join("new").exists());
}

#[test]
fn the_global_file_of_a_native_project_is_the_one_jj_reads() {
    test_helpers::own_process!("the_global_file_of_a_native_project_is_the_one_jj_reads");
    let home = pin_env_with_home();
    // SAFETY: this test runs alone in its own process (`own_process!`).
    unsafe { std::env::set_var("XDG_CONFIG_HOME", home.join("xdg")) };
    let fx = init(None::<Backend>, "");
    write(&fx.root, "a.log", "a");
    let mut repo = open(&fx);

    repo.ignore("a.log", IgnorePlace::Global, "*.log", &strings(&["a.log"]))
        .expect("ignore");

    assert_eq!(read(&home, "xdg/git/ignore"), "*.log\n");
    assert_eq!(at_paths(&fx.root), Vec::<String>::new());
}
