// SPDX-License-Identifier: MIT

//! Story 9.20's scenarios: `jj git init` / `jj git clone` — creation scenarios, where the call
//! creates the repo, so there is no shared history — and `jj git push`, table scenarios on the
//! BASE history against a bare remote beside the repo; Story 9.30 adds `jj git fetch` on the same
//! remotes.

use std::path::Path;
use std::path::PathBuf;

use zanshin_jj::FetchRefs;
use zanshin_jj::FetchRemotes;
use zanshin_jj::GitFetchArgs;
use zanshin_jj::GitPushArgs;
use zanshin_jj::ProgressEvent;

use crate::compare::Outcome;
use crate::driver::git;
use crate::driver::jj;
use crate::driver::Step;
use crate::scenarios::Scenario;
use crate::scenarios::GIT_INIT;

/// One step in the empty temp dir before a creation, identical on both sides.
pub enum Prep {
    /// `git <args>` in the temp dir.
    Git(&'static [&'static str]),
    /// Writes a file (relative to the temp dir), creating its parent directories.
    Write(&'static str, &'static str),
}

/// A creation through Zanshin (temp dir A) against `jj <cli>` (temp dir B, run there).
pub struct CreationScenario {
    pub id: &'static str,
    pub prep: &'static [Prep],
    /// Where the workspace lands, relative to the temp dir (`""` = the temp dir itself).
    pub target: &'static str,
    pub cli: &'static [&'static str],
    /// The Zanshin call, given the temp dir.
    pub zanshin: fn(&Path) -> zanshin_jj::CreationOutcome,
    /// A user config file both calls run under (`JJ_CONFIG`, Story 9.57), or `None` for the
    /// pinned empty one. A scenario with one changes the process environment, so it runs in a
    /// process of its own (`main.rs`'s `own_process` list); the read-back runs without it.
    pub user_config: Option<&'static str>,
}

/// Runs `prep` in `dir`.
pub fn prepare(dir: &Path, prep: &[Prep]) {
    for step in prep {
        match step {
            Prep::Git(args) => {
                git(dir, args);
            }
            Prep::Write(path, text) => {
                let path = dir.join(path);
                std::fs::create_dir_all(path.parent().expect("a parent")).expect("parent dirs");
                std::fs::write(path, text).expect("write a prep file");
            }
        }
    }
}

/// A Git repository `src` with one commit `A` on `main` and a second branch `other`.
const SOURCE: &[Prep] = &[
    Prep::Git(&["init", "-q", "-b", "main", "src"]),
    Prep::Write("src/a.txt", "a\n"),
    Prep::Git(&["-C", "src", "add", "."]),
    Prep::Git(&["-C", "src", "commit", "-q", "-m", "A"]),
    Prep::Git(&["-C", "src", "branch", "other"]),
];

/// [`SOURCE`] in the SHA-256 object format.
const SOURCE_SHA256: &[Prep] = &[
    Prep::Git(&["init", "-q", "-b", "main", "--object-format=sha256", "src"]),
    Prep::Write("src/a.txt", "a\n"),
    Prep::Git(&["-C", "src", "add", "."]),
    Prep::Git(&["-C", "src", "commit", "-q", "-m", "A"]),
];

/// A Git repository in the temp dir itself, with one commit `A` on `main`.
const GIT_HERE: &[Prep] = &[
    Prep::Git(&["init", "-q", "-b", "main"]),
    Prep::Write("a.txt", "a\n"),
    Prep::Git(&["add", "."]),
    Prep::Git(&["commit", "-q", "-m", "A"]),
];

fn init(path: PathBuf, colocate: Option<bool>) -> zanshin_jj::CreationOutcome {
    zanshin_jj::Repo::init(&zanshin_jj::InitOptions {
        path,
        backend: Some(zanshin_jj::Backend::Git),
        colocate,
        ..Default::default()
    })
}

fn clone(options: &zanshin_jj::CloneOptions) -> zanshin_jj::CreationOutcome {
    zanshin_jj::Repo::clone(options, &|_: ProgressEvent| {}, None)
}

/// `jj git clone <dir>/<source> <dir>/dest` with the rest of `options`.
fn clone_options(dir: &Path, source: &str) -> zanshin_jj::CloneOptions {
    zanshin_jj::CloneOptions {
        source: dir.join(source).to_str().expect("UTF-8 temp dir").to_owned(),
        destination: dir.join("dest"),
        ..Default::default()
    }
}

/// Every creation scenario.
pub const CREATION_SCENARIOS: &[CreationScenario] = &[
    CreationScenario {
        id: "init_colocated",
        prep: &[],
        target: "",
        cli: &["git", "init"],
        zanshin: |dir| init(dir.to_owned(), None),
        user_config: None,
    },
    CreationScenario {
        id: "init_no_colocate",
        prep: &[],
        target: "",
        cli: &["git", "init", "--no-colocate"],
        zanshin: |dir| init(dir.to_owned(), Some(false)),
        user_config: None,
    },
    CreationScenario {
        id: "init_missing_destination",
        prep: &[],
        target: "sub",
        cli: &["git", "init", "sub"],
        zanshin: |dir| init(dir.join("sub"), None),
        user_config: None,
    },
    CreationScenario {
        id: "init_over_git_colocate",
        prep: GIT_HERE,
        target: "",
        cli: &["git", "init"],
        zanshin: |dir| init(dir.to_owned(), None),
        user_config: None,
    },
    CreationScenario {
        id: "init_over_git_no_colocate",
        prep: GIT_HERE,
        target: "",
        cli: &["git", "init", "--no-colocate"],
        zanshin: |dir| init(dir.to_owned(), Some(false)),
        user_config: None,
    },
    CreationScenario {
        id: "clone_default",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "clone", "src", "dest"],
        zanshin: |dir| clone(&clone_options(dir, "src")),
        user_config: None,
    },
    CreationScenario {
        id: "clone_no_colocate",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "clone", "--no-colocate", "src", "dest"],
        zanshin: |dir| {
            clone(&zanshin_jj::CloneOptions {
                colocate: Some(false),
                ..clone_options(dir, "src")
            })
        },
        user_config: None,
    },
    CreationScenario {
        id: "clone_remote_name",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "clone", "--remote", "up", "src", "dest"],
        zanshin: |dir| {
            clone(&zanshin_jj::CloneOptions {
                remote_name: Some("up".to_owned()),
                ..clone_options(dir, "src")
            })
        },
        user_config: None,
    },
    CreationScenario {
        id: "clone_branch",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "clone", "-b", "main", "src", "dest"],
        zanshin: |dir| {
            clone(&zanshin_jj::CloneOptions {
                branches: Some(vec!["main".to_owned()]),
                ..clone_options(dir, "src")
            })
        },
        user_config: None,
    },
    CreationScenario {
        id: "clone_empty_source",
        prep: &[Prep::Git(&["init", "-q", "-b", "main", "src"])],
        target: "dest",
        cli: &["git", "clone", "src", "dest"],
        zanshin: |dir| clone(&clone_options(dir, "src")),
        user_config: None,
    },
    CreationScenario {
        id: "clone_non_empty_destination",
        prep: &[
            Prep::Git(&["init", "-q", "-b", "main", "src"]),
            Prep::Write("dest/keep.txt", "keep\n"),
        ],
        target: "dest",
        cli: &["git", "clone", "src", "dest"],
        zanshin: |dir| clone(&clone_options(dir, "src")),
        user_config: None,
    },
    // ── Story 9.57: `convert` leaves on disk what `jj git init` leaves ──────────
    CreationScenario {
        id: "convert_colocated_default",
        prep: GIT_HERE,
        target: "",
        cli: &["git", "init", "--colocate"],
        zanshin: |dir| zanshin_jj::convert_colocated(dir),
        user_config: None,
    },
    CreationScenario {
        id: "convert_import_default",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "init", "--git-repo", "src", "dest"],
        zanshin: |dir| zanshin_jj::convert_import(&dir.join("src"), &dir.join("dest")),
        user_config: None,
    },
    // A `src/.git` without objects: `init_external_git` fails, jj-lib removes the `.jj` it
    // started, and the destination the call created stays — on both sides.
    CreationScenario {
        id: "convert_import_invalid_source",
        prep: &[Prep::Write("src/.git/description", "no objects\n")],
        target: "dest",
        cli: &["git", "init", "--git-repo", "src", "dest"],
        zanshin: |dir| zanshin_jj::convert_import(&dir.join("src"), &dir.join("dest")),
        user_config: None,
    },
    // ── Story 9.58: the destination is created one level deep ───────────────────
    // A missing parent: both refuse "Failed to create workspace" and create nothing — the target
    // is the parent, so a created parent would diverge.
    CreationScenario {
        id: "convert_import_missing_parent",
        prep: SOURCE,
        target: "missing",
        cli: &["git", "init", "--git-repo", "src", "missing/dest"],
        zanshin: |dir| zanshin_jj::convert_import(&dir.join("src"), &dir.join("missing").join("dest")),
        user_config: None,
    },
    // An `immutable_heads()` that parses but does not resolve: the non-colocated `import git
    // head` finish (`tx.finish`) refuses `Config error` after `.jj/` exists, on both sides.
    CreationScenario {
        id: "convert_import_unresolvable_immutable",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "init", "--git-repo", "src", "dest"],
        zanshin: |dir| zanshin_jj::convert_import(&dir.join("src"), &dir.join("dest")),
        user_config: Some(UNRESOLVABLE_IMMUTABLE),
    },
    // The colocated flow runs no `tx.finish`: the same alias does not refuse it.
    CreationScenario {
        id: "convert_colocated_unresolvable_immutable",
        prep: GIT_HERE,
        target: "",
        cli: &["git", "init", "--colocate"],
        zanshin: |dir| zanshin_jj::convert_colocated(dir),
        user_config: Some(UNRESOLVABLE_IMMUTABLE),
    },
    // The refs step cannot load its import options (`init_git_refs`): both refuse after
    // `init_external_git` succeeded, and the `.jj/` stays.
    CreationScenario {
        id: "convert_import_refs_step_config_fault",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "init", "--git-repo", "src", "dest"],
        zanshin: |dir| zanshin_jj::convert_import(&dir.join("src"), &dir.join("dest")),
        user_config: Some(BROKEN_AUTO_TRACK),
    },
    // The same refs-step fault in the colocated flow — the only conversion the FFI exposes.
    CreationScenario {
        id: "convert_colocated_refs_step_config_fault",
        prep: GIT_HERE,
        target: "",
        cli: &["git", "init", "--colocate"],
        zanshin: |dir| zanshin_jj::convert_colocated(dir),
        user_config: Some(BROKEN_AUTO_TRACK),
    },
    // A SHA-256 remote: the first SHA-1 clone meets the other object format, so the clone
    // retries with SHA-256 (`clone.rs:277-290` @ v0.48.0).
    CreationScenario {
        id: "clone_sha256_remote",
        prep: SOURCE_SHA256,
        target: "dest",
        cli: &["git", "clone", "src", "dest"],
        zanshin: |dir| clone(&clone_options(dir, "src")),
        user_config: None,
    },
    // An explicit `--object-hash sha1` does not retry: refused, the destination removed.
    CreationScenario {
        id: "clone_sha256_remote_explicit_sha1_refused",
        prep: SOURCE_SHA256,
        target: "dest",
        cli: &["git", "clone", "src", "dest", "--object-hash", "sha1"],
        zanshin: |dir| {
            clone(&zanshin_jj::CloneOptions {
                object_hash: Some(zanshin_jj::ObjectHash::Sha1),
                ..clone_options(dir, "src")
            })
        },
        user_config: None,
    },
    // ── Story 9.57 closing run: the clone's finish refuses an unresolvable alias ──
    // The first finish with changes (`add git remote origin`) refuses `Config error` inside the
    // clean-up scope, which removes the destination the clone created — on both sides.
    CreationScenario {
        id: "clone_unresolvable_immutable",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "clone", "src", "dest"],
        zanshin: |dir| clone(&clone_options(dir, "src")),
        user_config: Some(UNRESOLVABLE_IMMUTABLE),
    },
    // Story 9.60: a `fetch-tags` preset that does not parse refuses the clone before `add git
    // remote origin`; the clean-up removes the destination on both sides (text and hint: `hints.rs`).
    CreationScenario {
        id: "clone_bad_fetch_tags_pattern",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "clone", "src", "dest"],
        zanshin: |dir| clone(&clone_options(dir, "src")),
        user_config: Some("[remotes.origin]\nfetch-tags = \"bogus:x\"\n"),
    },
    // Story 9.41: a `["git init"]` scope's `git.colocate = false` reaches `jj git init`'s
    // start-up stack — the CLI names its command before that resolution — so no `.git/`.
    CreationScenario {
        id: "init_when_commands_no_colocate",
        prep: &[],
        target: "",
        cli: &["git", "init"],
        zanshin: |dir| init(dir.to_owned(), None),
        user_config: Some(WHEN_GIT_INIT_NO_COLOCATE),
    },
    // The same scope for another command leaves `jj git init` colocated.
    CreationScenario {
        id: "init_when_commands_other_command",
        prep: &[],
        target: "",
        cli: &["git", "init"],
        zanshin: |dir| init(dir.to_owned(), None),
        user_config: Some(WHEN_GIT_CLONE_NO_COLOCATE),
    },
    // Story 9.41 closing run: both conversions play `jj git init`, so a refs-step fault scoped to
    // it refuses them after `init_external_git`, as the CLI's `--colocate` / `--git-repo`.
    CreationScenario {
        id: "convert_colocated_when_commands_refs_fault",
        prep: GIT_HERE,
        target: "",
        cli: &["git", "init", "--colocate"],
        zanshin: |dir| zanshin_jj::convert_colocated(dir),
        user_config: Some(WHEN_GIT_INIT_BROKEN_AUTO_TRACK),
    },
    CreationScenario {
        id: "convert_import_when_commands_refs_fault",
        prep: SOURCE,
        target: "dest",
        cli: &["git", "init", "--git-repo", "src", "dest"],
        zanshin: |dir| zanshin_jj::convert_import(&dir.join("src"), &dir.join("dest")),
        user_config: Some(WHEN_GIT_INIT_BROKEN_AUTO_TRACK),
    },
];

/// [`BROKEN_AUTO_TRACK`], scoped to `jj git init`.
const WHEN_GIT_INIT_BROKEN_AUTO_TRACK: &str =
    "[[--scope]]\n--when.commands = [\"git init\"]\n[--scope.remotes.origin]\nauto-track-bookmarks = \"glob:(\"\n";

/// `git.colocate = false`, scoped to `jj git init`.
const WHEN_GIT_INIT_NO_COLOCATE: &str =
    "[[--scope]]\n--when.commands = [\"git init\"]\n[--scope.git]\ncolocate = false\n";

/// `git.colocate = false`, scoped to `jj git clone`.
const WHEN_GIT_CLONE_NO_COLOCATE: &str =
    "[[--scope]]\n--when.commands = [\"git clone\"]\n[--scope.git]\ncolocate = false\n";

/// A user config whose `remotes.origin.auto-track-bookmarks` does not parse.
const BROKEN_AUTO_TRACK: &str = "[remotes.origin]\nauto-track-bookmarks = \"glob:(\"\n";

/// A user config whose `immutable_heads()` parses but names a symbol that does not exist.
const UNRESOLVABLE_IMMUTABLE: &str = "[revset-aliases]\n'immutable_heads()' = 'nonexistent_symbol_xyz'\n";

/// The created repo's own config (`jj config list --repo`, the repo presets) and its bookmarks
/// with their remotes, read back through the CLI; the temp dir is replaced by `<tmp>` (the two
/// sides live in different temp dirs).
pub fn creation_read_back(dir: &Path, target: &Path) -> String {
    let config = jj(target, &["config", "list", "--repo"]);
    let bookmarks = jj(target, &["bookmark", "list", "--all-remotes", "-T", BOOKMARK_TEMPLATE])
        .ok()
        .stdout;
    let text = format!(
        "config={:?} bookmarks={bookmarks:?}",
        if config.success { config.stdout } else { config.stderr },
    );
    text.replace(dir.to_str().expect("UTF-8 temp dir"), "<tmp>")
}

/// One line per bookmark: `name[@remote] [tracked] -> first line of its description`.
const BOOKMARK_TEMPLATE: &str = r#"name ++ if(remote, "@" ++ remote) ++ if(tracked, " tracked") ++ " -> " ++ normal_target.description().first_line() ++ "\n""#;

// ── jj git push ──────────────────────────────────────────────────────────────

/// A bare remote `origin` beside the repo (`../remote.git`).
const REMOTE: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
];

/// [`REMOTE`] with `b-mark` pushed (and so tracked).
pub const PUSHED: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["git", "push", "-b", "b-mark"]),
];

/// The remote side after the push: the repo's bookmarks with their remotes, and every ref of
/// each bare remote by the subject of the commit it points at (commit ids differ between the
/// two sides: BASE is built per side).
fn push_read_back(root: &Path) -> String {
    let bookmarks = jj(root, &["bookmark", "list", "--all-remotes", "-T", BOOKMARK_TEMPLATE])
        .ok()
        .stdout;
    let mut text = format!("bookmarks={bookmarks:?}");
    for remote in ["remote.git", "remote2.git"] {
        let dir = root.join("..").join(remote);
        if dir.is_dir() {
            let refs = git(&dir, &["for-each-ref", "--format=%(refname) %(subject)"]);
            text = format!("{text} {remote}={refs:?}");
        }
    }
    text
}

/// `Repo::git_push` with `args`; a push that failed once the network was involved (failure as
/// data) is a refusal, as the CLI's non-zero exit.
fn push_outcome(repo: &mut zanshin_jj::Repo, args: &GitPushArgs) -> Outcome {
    let result = repo.git_push(args, &|_: ProgressEvent| {}, None);
    Outcome {
        refused: result.as_ref().map_or(true, |outcome| outcome.failure.is_some()),
        warnings: repo.take_warnings().len(),
        value: result.as_ref().ok().map(push_plan),
    }
}

/// The plan a push prints, as the CLI's `print_commits_ready_to_push` renders it
/// (`cli/src/commands/git/push.rs:1068-1129` @ v0.47.1): per remote with a ref to push,
/// "Changes to push to <remote>:" and one "  <kind>: <name> [<action>]" line per pushed ref.
fn push_plan(outcome: &zanshin_jj::GitPushOutcome) -> String {
    let mut lines = Vec::new();
    for remote in &outcome.remotes {
        let pushed: Vec<&zanshin_jj::PushRef> = remote
            .refs
            .iter()
            .filter(|push_ref| push_ref.path == zanshin_jj::PushPath::Push)
            .collect();
        if pushed.is_empty() {
            continue;
        }
        lines.push(format!("Changes to push to {}:", remote.name));
        for push_ref in pushed {
            let kind = match push_ref.kind {
                zanshin_jj::PushRefKind::Bookmark => "bookmark",
                zanshin_jj::PushRefKind::Tag => "tag",
            };
            let action = push_ref.action.as_deref().unwrap_or("<no action>");
            lines.push(format!("  {kind}: {} [{action}]", push_ref.name));
        }
    }
    lines.join("\n")
}

/// The plan lines of the CLI's push output (stderr): the "Changes to push to" headers and the
/// indented ref lines under them.
fn cli_push_plan(run: &crate::driver::CliRun) -> String {
    run.stderr
        .lines()
        .filter(|line| line.starts_with("Changes to push to ") || line.starts_with("  "))
        .collect::<Vec<_>>()
        .join("\n")
}

fn strings(items: &[&str]) -> Vec<String> {
    items.iter().map(|item| (*item).to_owned()).collect()
}

/// A push scenario on BASE + `setup`, compared with [`push_read_back`].
fn push(
    id: &'static str,
    setup: &'static [Step],
    zanshin: fn(&mut zanshin_jj::Repo, &Path, &crate::state::State) -> Outcome,
    cli: fn(&crate::state::State) -> Vec<String>,
) -> Scenario {
    Scenario {
        id,
        init: GIT_INIT,
        setup,
        files: &[],
        zanshin,
        cli,
        extra: Some(push_read_back),
        user_config: None,
        cli_value: None,
    }
}

/// Every push scenario.
#[allow(clippy::too_many_lines)] // WHY: one flat table reads better than 21 helper fns
pub fn push_scenarios() -> Vec<Scenario> {
    vec![
        push(
            "push_bare",
            REMOTE,
            |repo, _, _| push_outcome(repo, &GitPushArgs::default()),
            |_| strings(&["git", "push"]),
        ),
        push(
            "push_bookmark",
            REMOTE,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        bookmarks: strings(&["b-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        push(
            "push_all",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["bookmark", "create", "c-mark", "-r", "@"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        all: true,
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--all"]),
        ),
        push(
            "push_tracked",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "set", "b-mark", "-r", "@"]),
                Step::Jj(&["bookmark", "create", "c-mark", "-r", "@"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        tracked: true,
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--tracked"]),
        ),
        push(
            "push_deleted",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "delete", "b-mark"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        deleted: true,
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--deleted"]),
        ),
        push(
            "push_change",
            REMOTE,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        changes: strings(&["@"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-c", "@"]),
        ),
        push(
            "push_named",
            REMOTE,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        named: strings(&["feat=@"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--named", "feat=@"]),
        ),
        // The plan both sides would push is compared as `value`.
        Scenario {
            cli_value: Some(cli_push_plan),
            ..push(
                "push_dry_run",
                REMOTE,
                |repo, _, _| {
                    push_outcome(
                        repo,
                        &GitPushArgs {
                            bookmarks: strings(&["b-mark"]),
                            dry_run: true,
                            ..GitPushArgs::default()
                        },
                    )
                },
                |_| strings(&["git", "push", "--dry-run", "-b", "b-mark"]),
            )
        },
        push(
            "push_nothing_changed",
            PUSHED,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        bookmarks: strings(&["b-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        push(
            "push_unmatched_remote",
            REMOTE,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        remotes: Some(strings(&["origin", "nope"])),
                        bookmarks: strings(&["b-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--remote", "origin", "--remote", "nope", "-b", "b-mark"]),
        ),
        push(
            "push_no_matching_remote",
            REMOTE,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        remotes: Some(strings(&["nope"])),
                        bookmarks: strings(&["b-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--remote", "nope", "-b", "b-mark"]),
        ),
        push(
            "push_skip_undescribed",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["new"]),
                Step::Jj(&["bookmark", "create", "d-mark", "-r", "@"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        all: true,
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--all"]),
        ),
        push(
            "push_abort_undescribed",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["new"]),
                Step::Jj(&["bookmark", "create", "d-mark", "-r", "@"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        bookmarks: strings(&["b-mark", "d-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-b", "b-mark", "-b", "d-mark"]),
        ),
        push(
            "push_tag",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["tag", "set", "v1", "-r", "@-"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        tags: strings(&["v1"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-t", "v1"]),
        ),
        push(
            "push_two_remotes",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Git(&["init", "-q", "--bare", "../remote2.git"]),
                Step::Jj(&["git", "remote", "add", "up", "../remote2.git"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        remotes: Some(strings(&["*"])),
                        bookmarks: strings(&["b-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--remote", "*", "-b", "b-mark"]),
        ),
        // The default revset `remote_bookmarks(remote=origin)..@` = {C, D}: tracked `b-mark` on
        // the described C is pushed, tracked `d-mark` on the undescribed D is skipped with a
        // warning (the skip path; only tracked bookmarks get past the bare push's
        // `allow_new: false`, `push.rs:518-538` @ v0.46.0).
        push(
            "push_bare_skip_undescribed",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["bookmark", "create", "d-mark", "-r", "@-"]),
                Step::Jj(&["git", "push", "-b", "b-mark", "-b", "d-mark"]),
                Step::Jj(&["bookmark", "set", "b-mark", "-r", "@"]),
                Step::Jj(&["new"]),
                Step::Jj(&["bookmark", "set", "d-mark", "-r", "@"]),
            ],
            |repo, _, _| push_outcome(repo, &GitPushArgs::default()),
            |_| strings(&["git", "push"]),
        ),
        // The default revset holds C with tracked `b-mark` (pushed) and the new tag `v1`, which
        // the bare push refuses: "Refusing to create new remote tag v1@origin" (`push.rs:1236`).
        push(
            "push_bare_new_tag",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "set", "b-mark", "-r", "@"]),
                Step::Jj(&["tag", "set", "v1", "-r", "@"]),
            ],
            |repo, _, _| push_outcome(repo, &GitPushArgs::default()),
            |_| strings(&["git", "push"]),
        ),
        // `-r @`: tracked `b-mark` on C is pushed, the untracked `c-mark` on C is refused as a
        // new remote bookmark (`-r` classifies with `allow_new: false`).
        push(
            "push_revision",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "set", "b-mark", "-r", "@"]),
                Step::Jj(&["bookmark", "create", "c-mark", "-r", "@"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        revisions: strings(&["@"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-r", "@"]),
        ),
        // `--all` to both remotes: `origin` receives `b-mark` and `c-mark`, `up` refuses
        // `b-mark` with a warning — its `b-mark@up` exists but is not tracked ("Non-tracking
        // remote bookmark … exists") — and receives `c-mark`.
        push(
            "push_all_two_remotes_one_refuses",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Git(&["init", "-q", "--bare", "../remote2.git"]),
                Step::Jj(&["git", "remote", "add", "up", "../remote2.git"]),
                Step::Jj(&["git", "push", "--remote", "up", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "untrack", "b-mark@up"]),
                Step::Jj(&["bookmark", "create", "c-mark", "-r", "@"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        remotes: Some(strings(&["*"])),
                        all: true,
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--remote", "*", "--all"]),
        ),
        // As above without `c-mark`: nothing is left for `up`, so the push leaves `up` out
        // (`push.rs` retains only remotes with updates @ v0.48.0) and `origin` receives `b-mark`.
        push(
            "push_all_one_remote_left_empty",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Git(&["init", "-q", "--bare", "../remote2.git"]),
                Step::Jj(&["git", "remote", "add", "up", "../remote2.git"]),
                Step::Jj(&["git", "push", "--remote", "up", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "untrack", "b-mark@up"]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        remotes: Some(strings(&["*"])),
                        all: true,
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--remote", "*", "--all"]),
        ),
        // `--all` with `-b`: clap's group conflict (`push.rs:121-122`), refused before any work.
        push(
            "push_all_with_bookmark_refused",
            REMOTE,
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        all: true,
                        bookmarks: strings(&["b-mark"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "--all", "-b", "b-mark"]),
        ),
        // The same refusal on a dirty working copy: clap refuses before the command body
        // snapshots, so no `snapshot working copy` operation is written.
        Scenario {
            files: &[("c.txt", "c, edited before a clap refusal\n")],
            ..push(
                "push_all_with_bookmark_refused_dirty_wc",
                REMOTE,
                |repo, _, _| {
                    push_outcome(
                        repo,
                        &GitPushArgs {
                            all: true,
                            bookmarks: strings(&["b-mark"]),
                            ..GitPushArgs::default()
                        },
                    )
                },
                |_| strings(&["git", "push", "--all", "-b", "b-mark"]),
            )
        },
        // ── Story 9.51: `templates.git_push_bookmark` ───────────────────────
        // A customised template names the `--change` bookmark.
        push(
            "push_change_custom_template",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "templates.git_push_bookmark",
                    "'\"mine-\" ++ change_id.short()'",
                ]),
            ],
            |repo, _, _| push_change_at(repo),
            |_| strings(&["git", "push", "-c", "@"]),
        ),
        // A template that renders nothing refuses ("Empty bookmark name generated").
        push(
            "push_change_empty_template",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["config", "set", "--repo", "templates.git_push_bookmark", "'\"\"'"]),
            ],
            |repo, _, _| push_change_at(repo),
            |_| strings(&["git", "push", "-c", "@"]),
        ),
        // The template environment's id-prefix context: `shortest(8)` disambiguated within a custom
        // `revsets.short-prefixes` (8 characters at least, so the two sides' random change ids
        // compare by label).
        push(
            "push_change_shortest_template",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "templates.git_push_bookmark",
                    "'\"push-\" ++ change_id.shortest(8)'",
                ]),
                Step::Jj(&["config", "set", "--repo", "revsets.short-prefixes", "@"]),
            ],
            |repo, _, _| push_change_at(repo),
            |_| strings(&["git", "push", "-c", "@"]),
        ),
        // A template that does not parse refuses.
        push(
            "push_change_broken_template",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["config", "set", "--repo", "templates.git_push_bookmark", "nope("]),
            ],
            |repo, _, _| push_change_at(repo),
            |_| strings(&["git", "push", "-c", "@"]),
        ),
        // The commits to push that `revsets.git-sign-on-push` names are rewritten before the push
        // (`sign commits before push`), the immutable ones warned about; with no signing backend
        // the rewrite adds no signature.
        push(
            "push_sign_on_push_revset",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["config", "set", "--repo", "revsets.git-sign-on-push", "all()"]),
            ],
            |repo, _, _| push_bookmark(repo),
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        // A `revsets.git-sign-on-push` that does not parse refuses the real push.
        push(
            "push_sign_on_push_malformed",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["config", "set", "--repo", "revsets.git-sign-on-push", "("]),
            ],
            |repo, _, _| push_bookmark(repo),
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        // The deprecated `git.sign-on-push = true` migrates to `~signed() & mine()`, with a warning.
        push(
            "push_sign_on_push_deprecated",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["config", "set", "--repo", "git.sign-on-push", "true"]),
            ],
            |repo, _, _| push_bookmark(repo),
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        // `immutable_heads() = none()` and a remote without known refs: the commit checks still
        // start above the root commit, which the CLI unions into the immutable heads (the root
        // has no description, so checking it would refuse the push).
        push(
            "push_immutable_heads_none",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "revset-aliases.'immutable_heads()'",
                    "none()",
                ]),
            ],
            |repo, _, _| push_bookmark(repo),
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        // An immutable commit without a description in the push range refuses the push: the
        // commit checks cover `immutable()` too (`push.rs` @ v0.48.0).
        push(
            "push_immutable_undescribed_refused",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["describe", "-r", "b-mark", "-m", ""]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "revset-aliases.'immutable_heads()'",
                    "b-mark",
                ]),
            ],
            |repo, _, _| push_bookmark(repo),
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        // The same undescribed B already on the remote is not checked again: the checks start
        // above the remote's heads, so moving `b-mark` on to C pushes.
        push(
            "push_immutable_on_remote_pushes",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["describe", "-r", "b-mark", "-m", ""]),
                Step::Jj(&["git", "push", "-b", "b-mark", "--allow-empty-description"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "revset-aliases.'immutable_heads()'",
                    "b-mark@origin",
                ]),
                Step::Jj(&["bookmark", "move", "b-mark", "--to", "@"]),
            ],
            |repo, _, _| push_bookmark(repo),
            |_| strings(&["git", "push", "-b", "b-mark"]),
        ),
        // A `--change` bookmark template that uses a `[fileset-aliases]` entry in a revset names C
        // as the CLI does.
        push(
            "push_change_template_fileset_alias",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Write("src/a.rs", "a\n"),
                Step::Jj(&["new", "-m", "D"]),
                Step::Jj(&["config", "set", "--repo", "fileset-aliases.SRC", "glob:src/**"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "templates.git_push_bookmark",
                    "'if(self.contained_in(\"files(SRC)\"), \"src-\", \"other-\") ++ change_id.short()'",
                ]),
            ],
            |repo, _, _| {
                push_outcome(
                    repo,
                    &GitPushArgs {
                        changes: strings(&["@-"]),
                        ..GitPushArgs::default()
                    },
                )
            },
            |_| strings(&["git", "push", "-c", "@-"]),
        ),
    ]
}

/// `jj git push -b b-mark`.
fn push_bookmark(repo: &mut zanshin_jj::Repo) -> Outcome {
    push_outcome(
        repo,
        &GitPushArgs {
            bookmarks: strings(&["b-mark"]),
            ..GitPushArgs::default()
        },
    )
}

/// `git push -c @` through Zanshin.
fn push_change_at(repo: &mut zanshin_jj::Repo) -> Outcome {
    push_outcome(
        repo,
        &GitPushArgs {
            changes: strings(&["@"]),
            ..GitPushArgs::default()
        },
    )
}

// ── jj bookmark create: auto-tracking (Story 9.54's closing run) ─────────────

/// `bookmark create feature` through Zanshin, at `revision` (`None` = the CLI's `-r @`).
fn create_feature(repo: &mut zanshin_jj::Repo, revision: Option<&zanshin_jj::ChangeId>) -> Outcome {
    let result = repo.bookmark_create(&strings(&["feature"]), revision);
    crate::compare::zanshin_outcome(repo, &result)
}

/// `bookmark create` against a bare `origin` whose remote view `git remote add` made (and
/// `remotes.origin.*` auto-track config), read back with [`push_read_back`]: every bookmark with
/// its remotes and tracked state — a tracked, not-yet-created `feature@origin` included — and
/// the bare remote's refs.
pub fn bookmark_auto_track_scenarios() -> Vec<Scenario> {
    vec![
        // `auto-track-created-bookmarks` alone: `feature@origin` becomes a tracked row without a
        // target; nothing warns.
        push(
            "bookmark_create_auto_track_created",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.origin.auto-track-created-bookmarks",
                    "\"*\"",
                ]),
            ],
            |repo, _, _| create_feature(repo, None),
            |_| strings(&["bookmark", "create", "feature"]),
        ),
        // An untracked `feature@origin` at B already exists (pushed, then the local bookmark
        // forgotten): creating `feature` at B warns "Auto-tracking bookmark that exists on the
        // remote: feature@origin" and tracks it; the merged local target stays B.
        push(
            "bookmark_create_auto_track_existing",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "--named", "feature=@-"]),
                Step::Jj(&["bookmark", "forget", "feature"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.origin.auto-track-created-bookmarks",
                    "\"*\"",
                ]),
            ],
            |repo, _, s| create_feature(repo, Some(&s.change("B"))),
            |_| strings(&["bookmark", "create", "feature", "-r", "@-"]),
        ),
        // Both fields unioned on `origin` (`feature` by `auto-track-bookmarks`, `other` by
        // `auto-track-created-bookmarks`), everything on `upstream`, and a matching `ghost` that
        // has no remote view: `feature` and `other` on both remotes, `third` on `upstream` only.
        push(
            "bookmark_create_auto_track_union",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Git(&["init", "-q", "--bare", "../remote2.git"]),
                Step::Jj(&["git", "remote", "add", "upstream", "../remote2.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.origin.auto-track-bookmarks",
                    "\"glob:feat*\"",
                ]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.origin.auto-track-created-bookmarks",
                    "\"exact:other\"",
                ]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.upstream.auto-track-created-bookmarks",
                    "\"*\"",
                ]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.ghost.auto-track-created-bookmarks",
                    "\"*\"",
                ]),
            ],
            |repo, _, _| {
                let result = repo.bookmark_create(&strings(&["feature", "other", "third"]), None);
                crate::compare::zanshin_outcome(repo, &result)
            },
            |_| strings(&["bookmark", "create", "feature", "other", "third"]),
        ),
        // A pattern that does not parse refuses the whole call ("Invalid
        // `remotes.origin.auto-track-created-bookmarks`: …"); nothing is created.
        push(
            "bookmark_create_auto_track_broken",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.origin.auto-track-created-bookmarks",
                    "\"(\"",
                ]),
            ],
            |repo, _, _| create_feature(repo, None),
            |_| strings(&["bookmark", "create", "feature"]),
        ),
    ]
}

/// `bookmark rename` of the pushed, tracked `b-mark` (Story 9.19): the tracking moves to a
/// not-yet-created `renamed@origin`, `b-mark@origin` stays, and the CLI warns "Tracked remote
/// bookmarks for bookmark b-mark were not renamed." — read back with [`push_read_back`].
pub fn bookmark_rename_tracked_scenarios() -> Vec<Scenario> {
    vec![push(
        "bookmark_rename_tracked_pushed",
        PUSHED,
        |repo, _, _| {
            let result = repo.bookmark_rename("b-mark", "renamed", false);
            crate::compare::zanshin_outcome(repo, &result)
        },
        |_| strings(&["bookmark", "rename", "b-mark", "renamed"]),
    )]
}

// ── jj git remote add / rename / remove: quoted names ───────────────────────

/// A bare repo beside the repo, for `git remote add` to name.
const BARE_REMOTE: &[Step] = &[Step::Git(&["init", "-q", "--bare", "../remote.git"])];

/// [`BARE_REMOTE`] added as `up--stream`, a name `RemoteName::as_symbol` quotes (an empty part
/// between its dashes).
const QUOTED_REMOTE: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "up--stream", "../remote.git"]),
];

/// `git remote add` / `rename` / `remove` of names the CLI quotes in its op descriptions
/// (`cli/src/commands/git/remote/{add,rename,remove}.rs` @ v0.47.1).
pub fn remote_name_scenarios() -> Vec<Scenario> {
    vec![
        push(
            "remote_add_quoted_name",
            BARE_REMOTE,
            |repo, _, _| {
                let result = repo.git_remote_add("up--stream", "../remote.git", None);
                crate::compare::zanshin_outcome(repo, &result)
            },
            |_| strings(&["git", "remote", "add", "up--stream", "../remote.git"]),
        ),
        push(
            "remote_rename_quoted_names",
            QUOTED_REMOTE,
            |repo, _, _| {
                let result = repo.git_remote_rename("up--stream", "über");
                crate::compare::zanshin_outcome(repo, &result)
            },
            |_| strings(&["git", "remote", "rename", "up--stream", "über"]),
        ),
        push(
            "remote_remove_quoted_name",
            QUOTED_REMOTE,
            |repo, _, _| {
                let result = repo.git_remote_remove("up--stream");
                crate::compare::zanshin_outcome(repo, &result)
            },
            |_| strings(&["git", "remote", "remove", "up--stream"]),
        ),
    ]
}

// ── jj bookmark set / forget / track / untrack (Story 9.11) ─────────────────

/// A bare `origin` with a remote view but no bookmark.
const ORIGIN: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
];

/// [`PUSHED`], then `b-mark@origin` untracked.
const PUSHED_UNTRACKED: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["git", "push", "-b", "b-mark"]),
    Step::Jj(&["bookmark", "untrack", "b-mark@origin"]),
];

/// `Repo::bookmark_track` / `bookmark_untrack` of `names` on `remotes`.
fn track_outcome(repo: &mut zanshin_jj::Repo, untrack: bool, names: &[&str], remotes: &[&str]) -> Outcome {
    let result = if untrack {
        repo.bookmark_untrack(&strings(names), &strings(remotes))
    } else {
        repo.bookmark_track(&strings(names), &strings(remotes))
    };
    crate::compare::zanshin_outcome(repo, &result)
}

/// `Repo::bookmark_forget` of `names`.
fn forget_outcome(repo: &mut zanshin_jj::Repo, names: &[&str], include_remotes: bool) -> Outcome {
    let result = repo.bookmark_forget(&strings(names), include_remotes);
    crate::compare::zanshin_outcome(repo, &result)
}

/// The remote-side scenarios of `bookmark set` / `forget` / `track` / `untrack`, read back with
/// [`push_read_back`] (every bookmark with its remotes and tracked state).
#[allow(clippy::too_many_lines)] // WHY: one flat table reads better than a dozen helper fns
pub fn bookmark_tracking_scenarios() -> Vec<Scenario> {
    vec![
        // A NEW name is auto-tracked as `create` does it: `feature@origin` tracked, not created.
        push(
            "bookmark_set_auto_track_created",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&[
                    "config",
                    "set",
                    "--repo",
                    "remotes.origin.auto-track-created-bookmarks",
                    "\"*\"",
                ]),
            ],
            |repo, _, _| {
                let result = repo.bookmark_set(&strings(&["feature"]), None);
                crate::compare::zanshin_outcome(repo, &result)
            },
            |_| strings(&["bookmark", "set", "feature"]),
        ),
        // A deleted `b-mark` that still tracks `origin` is resurrected, not created.
        push(
            "bookmark_set_resurrect_tracked",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "delete", "b-mark"]),
            ],
            |repo, _, s| {
                let result = repo.bookmark_set(&strings(&["b-mark"]), Some(&s.change("C")));
                crate::compare::zanshin_outcome(repo, &result)
            },
            |s| strings(&["bookmark", "set", "b-mark", "-r", &s.change_arg("C")]),
        ),
        push(
            "bookmark_forget_tracked_pushed",
            PUSHED,
            |repo, _, _| forget_outcome(repo, &["b-mark"], false),
            |_| strings(&["bookmark", "forget", "b-mark"]),
        ),
        push(
            "bookmark_forget_include_remotes",
            PUSHED,
            |repo, _, _| forget_outcome(repo, &["b-mark"], true),
            |_| strings(&["bookmark", "forget", "--include-remotes", "b-mark"]),
        ),
        // Only an untracked `b-mark@origin` is left: it matches, its untrack changes nothing.
        push(
            "bookmark_forget_untracked_remote_only",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["bookmark", "forget", "b-mark"]),
            ],
            |repo, _, _| forget_outcome(repo, &["b-mark"], false),
            |_| strings(&["bookmark", "forget", "b-mark"]),
        ),
        push(
            "bookmark_track_symbol",
            PUSHED_UNTRACKED,
            |repo, _, _| track_outcome(repo, false, &["b-mark@origin"], &[]),
            |_| strings(&["bookmark", "track", "b-mark@origin"]),
        ),
        push(
            "bookmark_track_pattern_absent",
            ORIGIN,
            |repo, _, _| track_outcome(repo, false, &["b-mark"], &[]),
            |_| strings(&["bookmark", "track", "b-mark"]),
        ),
        push(
            "bookmark_track_already_tracked",
            PUSHED,
            |repo, _, _| track_outcome(repo, false, &["b-mark@origin", "nope@origin"], &[]),
            |_| strings(&["bookmark", "track", "b-mark@origin", "nope@origin"]),
        ),
        push(
            "bookmark_track_remote_unmatched",
            PUSHED_UNTRACKED,
            |repo, _, _| track_outcome(repo, false, &["b-mark", "gone"], &["nope"]),
            |_| strings(&["bookmark", "track", "b-mark", "gone", "--remote", "nope"]),
        ),
        push(
            "bookmark_untrack_symbol",
            PUSHED,
            |repo, _, _| track_outcome(repo, true, &["b-mark@origin"], &[]),
            |_| strings(&["bookmark", "untrack", "b-mark@origin"]),
        ),
        push(
            "bookmark_untrack_pattern",
            PUSHED,
            |repo, _, _| track_outcome(repo, true, &["b-*"], &[]),
            |_| strings(&["bookmark", "untrack", "b-*"]),
        ),
        push(
            "bookmark_untrack_not_tracked_and_git",
            PUSHED_UNTRACKED,
            |repo, _, _| track_outcome(repo, true, &["b-mark@origin", "b-mark@git"], &[]),
            |_| strings(&["bookmark", "untrack", "b-mark@origin", "b-mark@git"]),
        ),
        push(
            "bookmark_untrack_remote_git",
            PUSHED,
            |repo, _, _| track_outcome(repo, true, &["b-mark"], &["git"]),
            |_| strings(&["bookmark", "untrack", "b-mark", "--remote", "git"]),
        ),
    ]
}

// ── jj tag set / delete / track / untrack (Story 9.59) ──────────────────────

/// One line per tag: `name[@remote] [tracked] -> first line of its description`, `-` for an absent
/// target (a deleted local tag).
const TAG_TEMPLATE: &str = r#"name ++ if(remote, "@" ++ remote) ++ if(tracked, " tracked") ++ " -> " ++ if(normal_target, normal_target.description().first_line(), "-") ++ "\n""#;

/// The tags after the operation — the state aspects do not cover tags — read back through `jj tag
/// list --all-remotes`, and the bare remote's refs by subject.
fn tag_read_back(root: &Path) -> String {
    let tags = jj(root, &["tag", "list", "--all-remotes", "-T", TAG_TEMPLATE])
        .ok()
        .stdout;
    let remote = root.join("..").join("remote.git");
    let refs = if remote.is_dir() {
        git(&remote, &["for-each-ref", "--format=%(refname) %(subject)"])
    } else {
        String::new()
    };
    format!("tags={tags:?} remote.git={refs:?}")
}

/// A tag scenario on BASE + `setup`, compared with [`tag_read_back`].
fn tag(
    id: &'static str,
    setup: &'static [Step],
    zanshin: fn(&mut zanshin_jj::Repo, &Path, &crate::state::State) -> Outcome,
    cli: fn(&crate::state::State) -> Vec<String>,
) -> Scenario {
    Scenario {
        extra: Some(tag_read_back),
        ..push(id, setup, zanshin, cli)
    }
}

/// `v1` on B (`@-`).
const TAGGED: &[Step] = &[Step::Jj(&["tag", "set", "v1", "-r", "@-"])];

/// `v1` on B pushed to a bare `origin` (and so tracked there).
const TAG_PUSHED: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["tag", "set", "v1", "-r", "@-"]),
    Step::Jj(&["git", "push", "-t", "v1"]),
];

/// [`TAG_PUSHED`], then `v1@origin` untracked.
const TAG_PUSHED_UNTRACKED: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["tag", "set", "v1", "-r", "@-"]),
    Step::Jj(&["git", "push", "-t", "v1"]),
    Step::Jj(&["tag", "untrack", "v1@origin"]),
];

/// [`TAG_PUSHED`], then a LOCAL-only `v2` that `origin`'s view lacks.
const TAG_PUSHED_LOCAL_V2: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["tag", "set", "v1", "-r", "@-"]),
    Step::Jj(&["git", "push", "-t", "v1"]),
    Step::Jj(&["tag", "set", "v2", "-r", "@-"]),
];

/// [`TAG_PUSHED`], then `v1` deleted locally while `v1@origin` stays tracked.
const TAG_PUSHED_DELETED: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["tag", "set", "v1", "-r", "@-"]),
    Step::Jj(&["git", "push", "-t", "v1"]),
    Step::Jj(&["tag", "delete", "v1"]),
];

/// `Repo::tag_set` of `names` to `label` (`None` = `@`).
fn tag_set_outcome(
    repo: &mut zanshin_jj::Repo,
    s: &crate::state::State,
    names: &[&str],
    label: Option<&str>,
    allow_move: bool,
) -> Outcome {
    let revision = label.map(|label| s.change(label));
    let result = repo.tag_set(&strings(names), revision.as_ref(), allow_move);
    crate::compare::zanshin_outcome(repo, &result)
}

/// `jj tag set <names> [-r <label>] [flags]`.
fn tag_set_argv(s: &crate::state::State, names: &[&str], label: Option<&str>, flags: &[&str]) -> Vec<String> {
    let mut argv = strings(&["tag", "set"]);
    argv.extend(strings(names));
    if let Some(label) = label {
        argv.extend(["-r".to_owned(), s.change_arg(label)]);
    }
    argv.extend(strings(flags));
    argv
}

/// `Repo::tag_delete` of `names`.
fn tag_delete_outcome(repo: &mut zanshin_jj::Repo, names: &[&str]) -> Outcome {
    let result = repo.tag_delete(&strings(names));
    crate::compare::zanshin_outcome(repo, &result)
}

/// `Repo::tag_track` / `tag_untrack` of `names` on `remotes`.
fn tag_track_outcome(repo: &mut zanshin_jj::Repo, untrack: bool, names: &[&str], remotes: &[&str]) -> Outcome {
    let result = if untrack {
        repo.tag_untrack(&strings(names), &strings(remotes))
    } else {
        repo.tag_track(&strings(names), &strings(remotes))
    };
    crate::compare::zanshin_outcome(repo, &result)
}

/// Every tag scenario: `set` on `@` and on `-r`, refused and allowed moves, the no-op, an empty
/// target and clap's empty name; `delete` by glob, of a pushed tag, of an unknown name and of a
/// pattern that does not parse (refused after the snapshot of an edited working copy); `track`
/// by symbol and by pattern, already tracked, `untrack`, `untrack` of `@git` and of an untracked
/// tag, and the mixed-syntax refusal.
#[allow(clippy::too_many_lines)] // WHY: one flat table reads better than a dozen helper fns
pub fn tag_scenarios() -> Vec<Scenario> {
    vec![
        tag(
            "tag_set_at",
            &[],
            |repo, _, s| tag_set_outcome(repo, s, &["v1"], None, false),
            |s| tag_set_argv(s, &["v1"], None, &[]),
        ),
        tag(
            "tag_set_revision",
            &[],
            |repo, _, s| tag_set_outcome(repo, s, &["v2", "v1"], Some("A"), false),
            |s| tag_set_argv(s, &["v2", "v1"], Some("A"), &[]),
        ),
        tag(
            "tag_set_existing_refused",
            TAGGED,
            |repo, _, s| tag_set_outcome(repo, s, &["v2", "v1"], Some("C"), false),
            |s| tag_set_argv(s, &["v2", "v1"], Some("C"), &[]),
        ),
        tag(
            "tag_set_existing_allowed",
            TAGGED,
            |repo, _, s| tag_set_outcome(repo, s, &["v1"], Some("C"), true),
            |s| tag_set_argv(s, &["v1"], Some("C"), &["--allow-move"]),
        ),
        tag(
            "tag_set_noop",
            TAGGED,
            |repo, _, s| tag_set_outcome(repo, s, &["v1"], Some("B"), true),
            |s| tag_set_argv(s, &["v1"], Some("B"), &["--allow-move"]),
        ),
        tag(
            "tag_set_empty_target",
            &[Step::Jj(&["new"])],
            |repo, _, s| tag_set_outcome(repo, s, &["e"], None, false),
            |s| tag_set_argv(s, &["e"], None, &[]),
        ),
        Scenario {
            files: &[("c.txt", "c, edited before a clap refusal\n")],
            ..tag(
                "tag_set_empty_name_dirty_wc",
                &[],
                |repo, _, s| tag_set_outcome(repo, s, &[""], None, false),
                |_| strings(&["tag", "set", ""]),
            )
        },
        tag(
            "tag_delete_glob",
            &[
                Step::Jj(&["tag", "set", "v1.0", "v1.1", "-r", "@-"]),
                Step::Jj(&["tag", "set", "v2", "-r", "@--"]),
            ],
            |repo, _, _| tag_delete_outcome(repo, &["v1.*"]),
            |_| strings(&["tag", "delete", "v1.*"]),
        ),
        tag(
            "tag_delete_tracked",
            TAG_PUSHED,
            |repo, _, _| tag_delete_outcome(repo, &["v1"]),
            |_| strings(&["tag", "delete", "v1"]),
        ),
        tag(
            "tag_delete_unmatched",
            TAGGED,
            |repo, _, _| tag_delete_outcome(repo, &["nope"]),
            |_| strings(&["tag", "delete", "nope"]),
        ),
        Scenario {
            files: &[("c.txt", "c, edited before a pattern refusal\n")],
            ..tag(
                "tag_delete_bad_pattern",
                TAGGED,
                |repo, _, _| tag_delete_outcome(repo, &["bogus:x"]),
                |_| strings(&["tag", "delete", "bogus:x"]),
            )
        },
        tag(
            "tag_track_symbol",
            TAG_PUSHED_UNTRACKED,
            |repo, _, _| tag_track_outcome(repo, false, &["v1@origin"], &[]),
            |_| strings(&["tag", "track", "v1@origin"]),
        ),
        tag(
            "tag_track_pattern",
            TAG_PUSHED_UNTRACKED,
            |repo, _, _| tag_track_outcome(repo, false, &["v*", "nope"], &[]),
            |_| strings(&["tag", "track", "v*", "nope"]),
        ),
        tag(
            "tag_track_already_tracked",
            TAG_PUSHED,
            |repo, _, _| tag_track_outcome(repo, false, &["v1@origin", "nope@origin"], &[]),
            |_| strings(&["tag", "track", "v1@origin", "nope@origin"]),
        ),
        tag(
            "tag_track_remote_unmatched",
            TAG_PUSHED_UNTRACKED,
            |repo, _, _| tag_track_outcome(repo, false, &["v1"], &["nope"]),
            |_| strings(&["tag", "track", "v1", "--remote", "nope"]),
        ),
        tag(
            "tag_untrack_symbol",
            TAG_PUSHED,
            |repo, _, _| tag_track_outcome(repo, true, &["v1@origin"], &[]),
            |_| strings(&["tag", "untrack", "v1@origin"]),
        ),
        tag(
            "tag_untrack_git_and_not_tracked",
            TAG_PUSHED_UNTRACKED,
            |repo, _, _| tag_track_outcome(repo, true, &["v1@git", "v1@origin"], &[]),
            |_| strings(&["tag", "untrack", "v1@git", "v1@origin"]),
        ),
        Scenario {
            files: &[("c.txt", "c, edited before a refusal\n")],
            ..tag(
                "tag_track_mixed_dirty_wc",
                TAG_PUSHED_UNTRACKED,
                |repo, _, _| tag_track_outcome(repo, false, &["v1", "v1@origin"], &[]),
                |_| strings(&["tag", "track", "v1", "v1@origin"]),
            )
        },
        // A deleted-but-tracked tag is absent to `tag set`: set without `--allow-move`.
        tag(
            "tag_set_deleted_tracked",
            TAG_PUSHED_DELETED,
            |repo, _, s| tag_set_outcome(repo, s, &["v1"], Some("C"), false),
            |s| tag_set_argv(s, &["v1"], Some("C"), &[]),
        ),
        tag(
            "tag_track_local_only_pattern",
            TAG_PUSHED_LOCAL_V2,
            |repo, _, _| tag_track_outcome(repo, false, &["v2"], &[]),
            |_| strings(&["tag", "track", "v2"]),
        ),
        tag(
            "tag_track_local_only_symbol",
            TAG_PUSHED_LOCAL_V2,
            |repo, _, _| tag_track_outcome(repo, false, &["v2@origin"], &[]),
            |_| strings(&["tag", "track", "v2@origin"]),
        ),
        tag(
            "tag_untrack_pattern",
            TAG_PUSHED,
            |repo, _, _| tag_track_outcome(repo, true, &["v*"], &[]),
            |_| strings(&["tag", "untrack", "v*"]),
        ),
        tag(
            "tag_untrack_remote_with_symbol",
            TAG_PUSHED,
            |repo, _, _| tag_track_outcome(repo, true, &["v1@origin"], &["origin"]),
            |_| strings(&["tag", "untrack", "v1@origin", "--remote", "origin"]),
        ),
    ]
}

// ── jj git fetch (Story 9.30) ────────────────────────────────────────────────

// Every fetch below but `fetch_nothing_new` brings something new: `git --git-dir <remote> branch
// <name> b-mark` adds a branch on the bare remote at the pushed `b-mark`. `fetch_nothing_new`
// fetches what the push already recorded — the CLI's "Nothing changed.", no operation (Story 9.40).

/// [`PUSHED`] plus `n-mark` and `x-mark` new on `origin`.
const FETCH_PUSHED: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Jj(&["git", "push", "-b", "b-mark"]),
    Step::Git(&["--git-dir", "../remote.git", "branch", "n-mark", "b-mark"]),
    Step::Git(&["--git-dir", "../remote.git", "branch", "x-mark", "b-mark"]),
];

/// Two remotes, `origin` and `up`, each with `b-mark` pushed and `n-mark` new upstream.
const FETCH_TWO_REMOTES: &[Step] = &[
    Step::Git(&["init", "-q", "--bare", "../remote.git"]),
    Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
    Step::Git(&["init", "-q", "--bare", "../remote2.git"]),
    Step::Jj(&["git", "remote", "add", "up", "../remote2.git"]),
    Step::Jj(&["git", "push", "--remote", "*", "-b", "b-mark"]),
    Step::Git(&["--git-dir", "../remote.git", "branch", "n-mark", "b-mark"]),
    Step::Git(&["--git-dir", "../remote2.git", "branch", "n-mark", "b-mark"]),
];

/// `Repo::git_fetch` with `args`: a refusal is an error, as the CLI's non-zero exit.
fn fetch_outcome(repo: &mut zanshin_jj::Repo, args: &GitFetchArgs) -> Outcome {
    let result = repo.git_fetch(args, &|_: ProgressEvent| {}, None);
    crate::compare::zanshin_outcome(repo, &result)
}

/// Every fetch scenario (Story 9.30): the default remotes (`origin`, the only remote, none),
/// `--remote` with a name no remote carries, `--all-remotes`, `-b`, `--tracked`, `git.fetch` and
/// `remotes.origin.fetch-bookmarks`. Built like the push scenarios ([`push`]) and read back the
/// same way ([`push_read_back`]: the bookmarks with their remotes, and the bare remotes' refs).
#[allow(clippy::too_many_lines)] // WHY: one flat table reads better than nine helper fns
pub fn fetch_scenarios() -> Vec<Scenario> {
    vec![
        push(
            "fetch_default",
            FETCH_PUSHED,
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
        // The only remote `up`: the CLI hints "Fetching from the only existing remote: up" (a
        // hint, no warning).
        push(
            "fetch_only_remote",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "up", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Git(&["--git-dir", "../remote.git", "branch", "n-mark", "b-mark"]),
            ],
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
        // No remote at all: "No matching remotes for names: origin", then "No git remotes to
        // fetch from" — a refusal that writes nothing.
        push(
            "fetch_no_remote",
            &[],
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
        push(
            "fetch_unmatched_remote",
            FETCH_PUSHED,
            |repo, _, _| {
                fetch_outcome(
                    repo,
                    &GitFetchArgs {
                        remotes: FetchRemotes::Named(strings(&["origin", "nope"])),
                        refs: FetchRefs::Default,
                    },
                )
            },
            |_| strings(&["git", "fetch", "--remote", "origin", "--remote", "nope"]),
        ),
        push(
            "fetch_all_remotes",
            FETCH_TWO_REMOTES,
            |repo, _, _| {
                fetch_outcome(
                    repo,
                    &GitFetchArgs {
                        remotes: FetchRemotes::All,
                        refs: FetchRefs::Default,
                    },
                )
            },
            |_| strings(&["git", "fetch", "--all-remotes"]),
        ),
        // `-b n*` fetches `n-mark`, not `x-mark`; `-b nope` warns that no remote has it.
        push(
            "fetch_branch_pattern",
            FETCH_PUSHED,
            |repo, _, _| {
                fetch_outcome(
                    repo,
                    &GitFetchArgs {
                        remotes: FetchRemotes::Default,
                        refs: FetchRefs::Patterns {
                            branches: strings(&["n*", "nope"]),
                            tags: Vec::new(),
                        },
                    },
                )
            },
            |_| strings(&["git", "fetch", "-b", "n*", "-b", "nope"]),
        ),
        // `b-mark@origin` (tracked) moved back to A upstream, `n-mark` (untracked, new) appeared:
        // `--tracked` fetches only `b-mark`.
        push(
            "fetch_tracked",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Git(&["--git-dir", "../remote.git", "branch", "n-mark", "b-mark"]),
                Step::Git(&[
                    "--git-dir",
                    "../remote.git",
                    "update-ref",
                    "refs/heads/b-mark",
                    "b-mark~1",
                ]),
            ],
            |repo, _, _| {
                fetch_outcome(
                    repo,
                    &GitFetchArgs {
                        remotes: FetchRemotes::Default,
                        refs: FetchRefs::Tracked,
                    },
                )
            },
            |_| strings(&["git", "fetch", "--tracked"]),
        ),
        // `git.fetch = "up"` (set through the CLI's repo config): only `up` is fetched.
        push(
            "fetch_git_fetch_config",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Git(&["init", "-q", "--bare", "../remote2.git"]),
                Step::Jj(&["git", "remote", "add", "up", "../remote2.git"]),
                Step::Jj(&["git", "push", "--remote", "*", "-b", "b-mark"]),
                Step::Git(&["--git-dir", "../remote.git", "branch", "n-mark", "b-mark"]),
                Step::Git(&["--git-dir", "../remote2.git", "branch", "n-mark", "b-mark"]),
                Step::Jj(&["config", "set", "--repo", "git.fetch", "up"]),
            ],
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
        // `remotes.origin.fetch-bookmarks = "n-mark"`: the bare fetch brings `n-mark`, not
        // `x-mark`.
        push(
            "fetch_remote_fetch_bookmarks",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Git(&["--git-dir", "../remote.git", "branch", "n-mark", "b-mark"]),
                Step::Git(&["--git-dir", "../remote.git", "branch", "x-mark", "b-mark"]),
                Step::Jj(&["config", "set", "--repo", "remotes.origin.fetch-bookmarks", "n-mark"]),
            ],
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
        // Story 9.40: the push already recorded `b-mark@origin`, so the fetch brings nothing new —
        // the CLI's "Nothing changed.", no operation.
        push(
            "fetch_nothing_new",
            PUSHED,
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
        // Story 9.60: `remotes.origin.fetch-bookmarks = "glob:("` does not parse — a config refusal
        // that writes nothing (its text and hint: `hints.rs`).
        push(
            "fetch_bad_remote_pattern",
            &[
                Step::Git(&["init", "-q", "--bare", "../remote.git"]),
                Step::Jj(&["git", "remote", "add", "origin", "../remote.git"]),
                Step::Jj(&["git", "push", "-b", "b-mark"]),
                Step::Jj(&["config", "set", "--repo", "remotes.origin.fetch-bookmarks", "glob:("]),
            ],
            |repo, _, _| fetch_outcome(repo, &GitFetchArgs::default()),
            |_| strings(&["git", "fetch"]),
        ),
    ]
}
