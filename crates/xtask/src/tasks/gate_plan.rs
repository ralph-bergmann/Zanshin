// SPDX-License-Identifier: MIT

//! `gate-plan` / `gate-stamp` — make `cargo make test` run only the steps a change needs.
//!
//! `gate-plan` snapshots the working tree (tracked and untracked files, `.gitignore` respected) as a
//! git tree object, diffs it against the tree of the last green gate run (`target/gate/last-green`)
//! and writes the `gate-<step>` wrapper tasks to run into `target/gate/plan`, which the `gate-step`
//! condition in `Makefile.toml` reads. Every changed path maps to step groups through [`RULES`]: the
//! package it belongs to plus every package that depends on it. A path no rule knows, a missing or
//! undiffable stamp, or a changed toolchain (rustc, the Dart SDK, or Flutter's framework or engine
//! revision) plans every step; so does `cargo make test-full`.
//!
//! Two inputs live outside the repository. The `extra_lints` analyzer plugin is a separate checkout
//! (`analysis_options.yaml` names its path): when its `HEAD` or working tree differs from the last
//! green run, every `test-*-analyze` step is planned. `cargo deny` checks advisories that appear
//! without any change here: when its last run is more than [`DENY_MAX_AGE_SECS`] old,
//! `test-cargo-deny` is planned.
//!
//! `gate-stamp` is the flow's last task, so only a green run moves the stamp. The stamp records the
//! tree the run STARTED from: a change made while the gate ran stays in the next plan. Diffing
//! against the last green tree rather than against `HEAD` keeps a change that was committed before
//! the gate ran in the plan too.
//!
//! A test that reads a file outside its own package (a doc, a design export, a fixture) needs that
//! path in [`RULES`] — otherwise a change to it plans no step.

use std::collections::BTreeSet;
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};

type DynError = Box<dyn std::error::Error + Send + Sync + 'static>;

/// Where the gate keeps its state, relative to the workspace root (inside the git-ignored `target/`).
const GATE_DIR: &str = "target/gate";
/// The stamp of the last green run.
const LAST_GREEN: &str = "last-green";
/// The stamp of the run in progress; `gate-stamp` turns it into [`LAST_GREEN`].
const PENDING: &str = "pending";
/// The wrapper tasks the run in progress executes, one per line.
const PLAN: &str = "plan";
/// The ratchet raises this file in place during a green run; see [`run_stamp`].
const BASELINE: &str = "coverage-baseline.txt";
/// How old the last `test-cargo-deny` run may get before the gate plans it without any change:
/// new advisories appear in the advisory database, not in this repository.
const DENY_MAX_AGE_SECS: u64 = 7 * 24 * 60 * 60;
/// The lint state of a missing `extra_lints` checkout.
const NO_LINTS: &str = "none";

/// Every gate step in `cargo make test` order. Each runs through its `gate-<step>` wrapper task.
const ALL_STEPS: &[&str] = &[
    "test-clippy",
    "test-fmt",
    "test-cargo-doc",
    "test-flutter",
    "test-dart-analyze",
    "test-dart-format",
    "test-runner",
    "test-core-analyze",
    "test-core-format",
    "test-shell",
    "test-shell-analyze",
    "test-shell-format",
    "test-shell-pi",
    "test-shell-pi-analyze",
    "test-shell-pi-format",
    "test-shell-macos",
    "test-shell-macos-analyze",
    "test-shell-macos-format",
    "test-settings",
    "test-settings-analyze",
    "test-settings-format",
    "test-ui",
    "test-ui-analyze",
    "test-ui-format",
    "test-cargo-deny",
    "test-cargo-hygiene",
    "test-jj-adapter-hygiene",
    "coverage",
];

/// The Rust workspace. `coverage` runs every Rust test (cargo llvm-cov) and the `zanshin_core`
/// suite against the instrumented cdylib, so it carries the Rust and the FFI-path tests.
const RUST: &[&str] = &[
    "test-clippy",
    "test-fmt",
    "test-cargo-doc",
    "test-cargo-hygiene",
    "test-jj-adapter-hygiene",
    "coverage",
];
/// `app/`; its tests load the real cdylib.
const APP: &[&str] = &["test-flutter", "test-dart-analyze", "test-dart-format"];
/// `app/macos/`: the runner's `XCTests`, the only witness of the native window chrome and menu state.
const RUNNER: &[&str] = &["test-runner"];
/// `packages/zanshin_core`; its tests run inside `coverage`, whose ratchet they feed.
const CORE: &[&str] = &["test-core-analyze", "test-core-format", "coverage"];
const SETTINGS: &[&str] = &["test-settings", "test-settings-analyze", "test-settings-format"];
const SHELL: &[&str] = &["test-shell", "test-shell-analyze", "test-shell-format"];
const SHELL_MACOS: &[&str] = &[
    "test-shell-macos",
    "test-shell-macos-analyze",
    "test-shell-macos-format",
];
const SHELL_PI: &[&str] = &["test-shell-pi", "test-shell-pi-analyze", "test-shell-pi-format"];
const UI: &[&str] = &["test-ui", "test-ui-analyze", "test-ui-format"];

/// What one changed path needs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Need {
    /// No gate step reads it.
    Nothing,
    /// The steps of these groups.
    Groups(&'static [&'static [&'static str]]),
    /// Every step.
    Everything,
}

#[derive(Clone, Copy)]
enum Pattern {
    Exact(&'static str),
    Prefix(&'static str),
    Suffix(&'static str),
    /// `crates/<name>/Cargo.toml`.
    CrateManifest,
}

impl Pattern {
    fn matches(self, path: &str) -> bool {
        match self {
            Self::Exact(p) => path == p,
            Self::Prefix(p) => path.starts_with(p),
            Self::Suffix(s) => path.ends_with(s),
            Self::CrateManifest => {
                path.starts_with("crates/") && path.ends_with("/Cargo.toml") && path.matches('/').count() == 2
            }
        }
    }
}

/// Path rules, first match wins; a path no rule matches needs every step.
const RULES: &[(Pattern, &str, Need)] = &[
    // Read by tests although they look like docs or planning.
    (
        Pattern::Exact("docs/ffi-abi.md"),
        "read by zanshin-ffi's doc-sync test",
        Need::Groups(&[RUST]),
    ),
    (
        Pattern::Exact("docs/rust-error-codes.md"),
        "read by zanshin-ffi's doc-sync test",
        Need::Groups(&[RUST]),
    ),
    (
        Pattern::Prefix("_bmad-output/implementation-artifacts/design_system/"),
        "read by zanshin_ui's DS parity and bundle tests and the app's manifest-parity and app-icon tests",
        Need::Groups(&[UI, APP]),
    ),
    // Docs, planning and agent files.
    (Pattern::Suffix(".md"), "docs", Need::Nothing),
    (Pattern::Suffix(".DS_Store"), "Finder metadata", Need::Nothing),
    (Pattern::Prefix("_bmad-output/"), "planning", Need::Nothing),
    (Pattern::Prefix("_bmad/"), "planning", Need::Nothing),
    (Pattern::Prefix("docs/"), "docs", Need::Nothing),
    (Pattern::Prefix("scripts/"), "scripts run by hand", Need::Nothing),
    (Pattern::Prefix("stuff/"), "notes", Need::Nothing),
    (Pattern::Prefix(".claude/"), "agent config", Need::Nothing),
    (Pattern::Exact("LICENSE"), "license", Need::Nothing),
    (Pattern::Exact(".gitignore"), "git config", Need::Nothing),
    (Pattern::Exact(".gitattributes"), "git config", Need::Nothing),
    (Pattern::Exact(".editorconfig"), "editor config", Need::Nothing),
    // Toolchains, dependencies, the gate itself.
    (Pattern::Exact("Makefile.toml"), "the gate", Need::Everything),
    (Pattern::Prefix("crates/xtask/"), "the gate's tooling", Need::Everything),
    (Pattern::Exact(BASELINE), "the coverage baseline", Need::Everything),
    (
        Pattern::Exact("Cargo.toml"),
        "Rust workspace manifest",
        Need::Everything,
    ),
    (Pattern::CrateManifest, "Rust dependencies", Need::Everything),
    (Pattern::Exact("Cargo.lock"), "Rust dependencies", Need::Everything),
    (Pattern::Exact("deny.toml"), "cargo deny", Need::Everything),
    (
        Pattern::Exact("rust-toolchain.toml"),
        "Rust toolchain",
        Need::Everything,
    ),
    (Pattern::Exact("rustfmt.toml"), "Rust formatting", Need::Everything),
    // Read only by `cargo make mutants`, which runs on demand and never in the gate.
    (
        Pattern::Exact(".cargo/mutants.toml"),
        "cargo-mutants settings",
        Need::Nothing,
    ),
    (Pattern::Prefix(".cargo/"), "cargo config", Need::Everything),
    (Pattern::Exact("pubspec.yaml"), "Dart workspace", Need::Everything),
    (Pattern::Exact("pubspec.lock"), "Dart dependencies", Need::Everything),
    (
        Pattern::Suffix("/pubspec.yaml"),
        "a Dart package's dependencies, read by the dependents test",
        Need::Everything,
    ),
    (
        Pattern::Exact("analysis_options.yaml"),
        "Dart lint rules",
        Need::Everything,
    ),
    // Linked into the zanshin-ffi cdylib, which the zanshin_core suite and the app tests load.
    (
        Pattern::Prefix("crates/zanshin-jj/"),
        "Rust in the cdylib",
        Need::Groups(&[RUST, APP]),
    ),
    (
        Pattern::Prefix("crates/zanshin-ffi/"),
        "Rust in the cdylib",
        Need::Groups(&[RUST, APP]),
    ),
    (
        Pattern::Exact("cbindgen.toml"),
        "FFI codegen",
        Need::Groups(&[RUST, APP]),
    ),
    (Pattern::Prefix("schemas/"), "FFI schema", Need::Groups(&[RUST, APP])),
    (
        Pattern::Prefix("test-fixtures/"),
        "test fixtures",
        Need::Groups(&[RUST, APP]),
    ),
    // Rust outside the cdylib.
    (
        Pattern::Prefix("crates/zanshin-mcp/"),
        "Rust outside the cdylib",
        Need::Groups(&[RUST]),
    ),
    (
        Pattern::Prefix("crates/zanshin-parity/"),
        "Rust outside the cdylib",
        Need::Groups(&[RUST]),
    ),
    (
        Pattern::Prefix("crates/test-helpers/"),
        "Rust test helpers",
        Need::Groups(&[RUST]),
    ),
    // Dart packages: the package plus every package depending on it (by name in a pubspec's
    // `dependencies:` or `dev_dependencies:`, whatever the source — pub resolves a workspace member's
    // name to the member). `a_flutter_package_plans_itself_and_every_package_depending_on_it` checks
    // these entries against the pubspecs. Every entry also plans `APP`: the app's
    // `test/process_spawn_guard_test.dart` scans each package's `lib/` for a child process Dart
    // starts non-detached, so a `lib/` change anywhere must run `test-flutter`
    // (`every_dart_lib_tree_plans_the_apps_spawn_guard`).
    (
        Pattern::Prefix("packages/zanshin_core/"),
        "zanshin_core",
        Need::Groups(&[CORE, APP]),
    ),
    (
        Pattern::Prefix("packages/zanshin_settings/"),
        "zanshin_settings",
        Need::Groups(&[SETTINGS, UI, APP]),
    ),
    (
        Pattern::Prefix("packages/zanshin_shell_platform_interface/"),
        "zanshin_shell_platform_interface",
        Need::Groups(&[SHELL_PI, SHELL_MACOS, SHELL, UI, APP]),
    ),
    // The plugin's Swift is compiled into the runner, so the runner's XCTests witness it.
    (
        Pattern::Prefix("packages/zanshin_shell_macos/macos/"),
        "zanshin_shell_macos's Swift",
        Need::Groups(&[RUNNER, SHELL_MACOS, SHELL, UI, APP]),
    ),
    (
        Pattern::Prefix("packages/zanshin_shell_macos/"),
        "zanshin_shell_macos",
        Need::Groups(&[SHELL_MACOS, SHELL, UI, APP]),
    ),
    (
        Pattern::Prefix("packages/zanshin_shell/"),
        "zanshin_shell",
        Need::Groups(&[SHELL, UI, APP]),
    ),
    (
        Pattern::Prefix("packages/zanshin_ui/"),
        "zanshin_ui",
        Need::Groups(&[UI, APP]),
    ),
    // The app's Dart tests read runner files too (runner_chrome_assets_test.dart), so APP stays.
    (
        Pattern::Prefix("app/macos/"),
        "the macOS runner",
        Need::Groups(&[RUNNER, APP]),
    ),
    (Pattern::Prefix("app/"), "app", Need::Groups(&[APP])),
];

/// The label and need of the first rule matching `path`.
fn classify(path: &str) -> (&'static str, Need) {
    RULES
        .iter()
        .find(|(pattern, _, _)| pattern.matches(path))
        .map_or(("no rule knows it", Need::Everything), |&(_, label, need)| {
            (label, need)
        })
}

#[derive(Debug, PartialEq, Eq)]
enum Plan {
    /// Every step, for this reason.
    Full(String),
    /// These steps in gate order; `changed` explains each changed path, `extra` each step planned
    /// for an input outside the repository.
    Steps {
        steps: Vec<&'static str>,
        changed: Vec<String>,
        extra: Vec<String>,
    },
}

/// The steps a set of changed paths needs.
fn plan_for(paths: &[String]) -> Plan {
    let mut needed = BTreeSet::new();
    let mut changed = Vec::new();
    for path in paths {
        let (label, need) = classify(path);
        match need {
            Need::Everything => return Plan::Full(format!("{path} changed ({label})")),
            Need::Nothing => {}
            Need::Groups(groups) => needed.extend(groups.iter().flat_map(|group| group.iter().copied())),
        }
        changed.push(format!("{path} ({label})"));
    }
    let steps = ALL_STEPS.iter().copied().filter(|step| needed.contains(step)).collect();
    Plan::Steps {
        steps,
        changed,
        extra: Vec::new(),
    }
}

/// The plan of a run: every step for `full`, a missing green stamp, a changed toolchain or an
/// undiffable tree; otherwise the steps the changed paths need, plus every analyze step when the
/// `extra_lints` checkout changed, plus `test-cargo-deny` when its last run is too old.
fn decide(
    full: bool,
    green: Option<&Stamp>,
    current: &Stamp,
    changed: impl FnOnce(&str, &str) -> Result<Vec<String>, DynError>,
    now: u64,
) -> Plan {
    if full {
        return Plan::Full("`cargo make test-full`".to_owned());
    }
    let Some(green) = green else {
        return Plan::Full(format!("no green run recorded yet ({GATE_DIR}/{LAST_GREEN})"));
    };
    if green.toolchains != current.toolchains {
        return Plan::Full(
            "the Rust, Dart or Flutter toolchain changed since the last green run (a new Flutter also needs \
             docs/app-check.md)"
                .to_owned(),
        );
    }
    let mut plan = match changed(&green.tree, &current.tree) {
        Ok(paths) => plan_for(&paths),
        Err(e) => return Plan::Full(format!("the last green tree cannot be diffed ({e})")),
    };
    if let Plan::Steps { steps, extra, .. } = &mut plan {
        let mut wanted: BTreeSet<&str> = steps.iter().copied().collect();
        if green.lints != current.lints {
            wanted.extend(ALL_STEPS.iter().copied().filter(|step| step.ends_with("-analyze")));
            extra.push("the extra_lints checkout changed: every analyze step".to_owned());
        }
        // A deny time in the future (clock set back, stamp from another machine) is untrustworthy.
        if now < green.deny || now - green.deny > DENY_MAX_AGE_SECS {
            wanted.insert("test-cargo-deny");
            extra.push(format!(
                "the last cargo deny run is more than {} days old: test-cargo-deny",
                DENY_MAX_AGE_SECS / 86_400
            ));
        }
        *steps = ALL_STEPS.iter().copied().filter(|step| wanted.contains(step)).collect();
    }
    plan
}

/// The time of the last `test-cargo-deny` run once a run with `steps` is green: now when it runs the
/// step, else the green stamp's.
fn deny_time(steps: &[&str], green: Option<&Stamp>, now: u64) -> u64 {
    if steps.contains(&"test-cargo-deny") {
        now
    } else {
        green.map_or(0, |green| green.deny)
    }
}

/// A run's record: the working-tree snapshot it verifies, the toolchains it runs with, the state of
/// the `extra_lints` checkout ([`NO_LINTS`] or `<HEAD> <tree>`) and the unix time of the last
/// `test-cargo-deny` run.
#[derive(Debug, PartialEq, Eq)]
struct Stamp {
    tree: String,
    toolchains: String,
    lints: String,
    deny: u64,
}

impl Stamp {
    fn render(&self) -> String {
        format!(
            "tree {}\ntoolchains {}\nlints {}\ndeny {}\n",
            self.tree, self.toolchains, self.lints, self.deny
        )
    }

    /// The stamp `text` holds; `None` when a line is missing, so a stamp written before a line was
    /// added plans every step once.
    fn parse(text: &str) -> Option<Self> {
        let mut tree = None;
        let mut toolchains = None;
        let mut lints = None;
        let mut deny = None;
        for line in text.lines() {
            if let Some(value) = line.strip_prefix("tree ") {
                tree = Some(value.to_owned());
            } else if let Some(value) = line.strip_prefix("toolchains ") {
                toolchains = Some(value.to_owned());
            } else if let Some(value) = line.strip_prefix("lints ") {
                lints = Some(value.to_owned());
            } else if let Some(value) = line.strip_prefix("deny ") {
                deny = value.parse().ok();
            }
        }
        Some(Self {
            tree: tree?,
            toolchains: toolchains?,
            lints: lints?,
            deny: deny?,
        })
    }

    fn read(path: &Path) -> Option<Self> {
        fs::read_to_string(path).ok().as_deref().and_then(Self::parse)
    }
}

#[derive(clap::Args)]
pub struct GatePlanArgs {
    /// The repository root (cargo-make's workspace directory).
    #[arg(long)]
    workspace_root: PathBuf,
    /// Plan every step, whatever changed (`cargo make test-full`).
    #[arg(long)]
    full: bool,
}

#[derive(clap::Args)]
pub struct GateStampArgs {
    /// The repository root (cargo-make's workspace directory).
    #[arg(long)]
    workspace_root: PathBuf,
}

/// Run `xtask gate-plan`: write this run's plan and pending stamp, and print what runs and why.
///
/// # Errors
/// Returns an error if the working tree cannot be snapshotted or the plan cannot be written.
pub fn run_plan(args: &GatePlanArgs) -> Result<(), DynError> {
    let root = &args.workspace_root;
    let dir = root.join(GATE_DIR);
    fs::create_dir_all(&dir).map_err(|e| format!("creating {}: {e}", dir.display()))?;
    let mut current = Stamp {
        tree: snapshot_tree(root)?,
        toolchains: toolchains(root),
        lints: lints_state(root),
        deny: 0,
    };
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |since| since.as_secs());
    let green = Stamp::read(&dir.join(LAST_GREEN));
    let plan = decide(
        args.full,
        green.as_ref(),
        &current,
        |from, to| changed_paths(root, from, to),
        now,
    );

    let steps = match &plan {
        Plan::Full(reason) => {
            println!("gate: every step — {reason}");
            ALL_STEPS.to_vec()
        }
        Plan::Steps { steps, changed, extra } => {
            println!("gate: {} path(s) changed since the last green run", changed.len());
            for line in changed.iter().take(15) {
                println!("  {line}");
            }
            if changed.len() > 15 {
                println!("  … and {} more", changed.len() - 15);
            }
            for reason in extra {
                println!("gate: {reason}");
            }
            if steps.is_empty() {
                println!("gate: no step needed");
            } else {
                println!(
                    "gate: {} of {} steps: {}",
                    steps.len(),
                    ALL_STEPS.len(),
                    steps.join(" ")
                );
            }
            steps.clone()
        }
    };

    let plan_text = steps.iter().fold(String::new(), |mut text, step| {
        let _ = writeln!(text, "gate-{step}");
        text
    });
    fs::write(dir.join(PLAN), plan_text).map_err(|e| format!("writing the plan: {e}"))?;
    current.deny = deny_time(&steps, green.as_ref(), now);
    fs::write(dir.join(PENDING), current.render()).map_err(|e| format!("writing the pending stamp: {e}"))?;
    Ok(())
}

/// Run `xtask gate-stamp` after a green run: record the tree it verified as the last green one.
///
/// The ratchet may raise `coverage-baseline.txt` in place during the run; when that is the only
/// difference, the stamp takes the tree as it is now, so the raise does not trigger a full run. The
/// lint state and the `cargo deny` time are the run's, as `gate-plan` recorded them.
///
/// # Errors
/// Returns an error if no plan is pending or the stamp cannot be written.
pub fn run_stamp(args: &GateStampArgs) -> Result<(), DynError> {
    let root = &args.workspace_root;
    let dir = root.join(GATE_DIR);
    let pending = Stamp::read(&dir.join(PENDING))
        .ok_or_else(|| format!("no pending gate run ({GATE_DIR}/{PENDING}); run `cargo make test`"))?;
    let now = snapshot_tree(root)?;
    let tree = if now == pending.tree {
        now
    } else {
        let during = changed_paths(root, &pending.tree, &now)?;
        if during.iter().all(|path| path == BASELINE) {
            now
        } else {
            println!(
                "gate: {} path(s) changed while the gate ran and stay in the next plan: {}",
                during.len(),
                during.join(" ")
            );
            pending.tree
        }
    };
    let stamp = Stamp { tree, ..pending };
    fs::write(dir.join(LAST_GREEN), stamp.render()).map_err(|e| format!("writing the stamp: {e}"))?;
    fs::remove_file(dir.join(PENDING)).map_err(|e| format!("removing the pending stamp: {e}"))?;
    Ok(())
}

/// Variables that change which files git ignores or which repository it reads. cargo-make keeps a
/// task's `env` for the tasks after it, so `test-flutter`'s `GIT_CONFIG_GLOBAL = ""` would reach
/// `gate-stamp`, drop the user's global excludes and make ignored files (`.DS_Store`) look new.
const GIT_ENV_OVERRIDES: &[&str] = &[
    "GIT_CONFIG_GLOBAL",
    "GIT_CONFIG_SYSTEM",
    "GIT_CONFIG_NOSYSTEM",
    "XDG_CONFIG_HOME",
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
];

/// Run git in `root`, optionally against another index file, and return its stdout.
pub(super) fn git(root: &Path, index: Option<&Path>, args: &[&str]) -> Result<String, DynError> {
    let mut command = Command::new("git");
    command.current_dir(root).args(args);
    for name in GIT_ENV_OVERRIDES {
        command.env_remove(name);
    }
    if let Some(index) = index {
        command.env("GIT_INDEX_FILE", index);
    }
    let output = command
        .output()
        .map_err(|e| format!("running git {}: {e}", args.join(" ")))?;
    if !output.status.success() {
        return Err(format!(
            "git {} failed: {}",
            args.join(" "),
            String::from_utf8_lossy(&output.stderr).trim()
        )
        .into());
    }
    Ok(String::from_utf8(output.stdout)?)
}

/// The working tree — tracked and untracked files, `.gitignore` respected — as a git tree object id.
///
/// A throwaway index seeded from the real one keeps `git add` fast and leaves the real index
/// untouched. It writes only loose objects, which `git gc` prunes once nothing refers to them; a
/// stamp whose tree was pruned fails to diff, which plans every step.
fn snapshot_tree(root: &Path) -> Result<String, DynError> {
    let real_index = root.join(git(root, None, &["rev-parse", "--git-path", "index"])?.trim());
    let scratch = tempfile::tempdir()?;
    let index = scratch.path().join("index");
    if real_index.exists() {
        fs::copy(&real_index, &index).map_err(|e| format!("copying {}: {e}", real_index.display()))?;
    }
    git(root, Some(&index), &["add", "--all"])?;
    Ok(git(root, Some(&index), &["write-tree"])?.trim().to_owned())
}

/// The paths that differ between two tree objects, renames split into both sides.
fn changed_paths(root: &Path, from: &str, to: &str) -> Result<Vec<String>, DynError> {
    let output = git(root, None, &["diff", "--name-only", "--no-renames", "-z", from, to])?;
    Ok(output
        .split('\0')
        .filter(|path| !path.is_empty())
        .map(str::to_owned)
        .collect())
}

/// The versions of the Rust, Dart and Flutter toolchains the gate runs with, on one line.
fn toolchains(root: &Path) -> String {
    let run = |program: &str, args: &[&str]| {
        Command::new(program).args(args).current_dir(root).output().map_or_else(
            |e| format!("{program}: {e}"),
            |output| {
                format!(
                    "{}{}",
                    String::from_utf8_lossy(&output.stdout),
                    String::from_utf8_lossy(&output.stderr)
                )
            },
        )
    };
    toolchain_line(
        &run("rustc", &["-vV"]),
        &run("dart", &["--version"]),
        &run("flutter", &["--version", "--machine"]),
    )
}

/// The toolchain line from the output of `rustc -vV`, `dart --version` and
/// `flutter --version --machine`. Flutter contributes only its framework and engine revisions: the
/// rest of its output holds dates and paths that change without a new toolchain.
fn toolchain_line(rustc: &str, dart: &str, flutter: &str) -> String {
    let flat = |text: &str| text.split_whitespace().collect::<Vec<_>>().join(" ");
    let flutter = match (
        json_string(flutter, "frameworkRevision"),
        json_string(flutter, "engineRevision"),
    ) {
        (Some(framework), Some(engine)) => format!("flutter {framework} {engine}"),
        _ => flat(flutter),
    };
    [flat(rustc), flat(dart), flutter].join(" | ")
}

/// The string value of `"key": "value"` in flat JSON, found by text search.
fn json_string<'a>(json: &'a str, key: &str) -> Option<&'a str> {
    let (_, rest) = json.split_once(&format!("\"{key}\""))?;
    let rest = rest.trim_start().strip_prefix(':')?.trim_start().strip_prefix('"')?;
    rest.split_once('"').map(|(value, _)| value)
}

/// The state of the `extra_lints` checkout `analysis_options.yaml` names: [`NO_LINTS`] without one.
fn lints_state(root: &Path) -> String {
    fs::read_to_string(root.join("analysis_options.yaml"))
        .ok()
        .as_deref()
        .and_then(lints_path)
        .map_or_else(|| NO_LINTS.to_owned(), |path| checkout_state(&root.join(path)))
}

/// The `path:` of the `extra_lints` entry under the top-level `plugins:` of `analysis_options.yaml`.
fn lints_path(options: &str) -> Option<&str> {
    let mut in_plugins = false;
    let mut in_extra_lints = false;
    for line in options.lines() {
        let text = line.trim();
        if text.is_empty() || text.starts_with('#') {
            continue;
        }
        match line.len() - line.trim_start().len() {
            0 => {
                in_plugins = text == "plugins:";
                in_extra_lints = false;
            }
            2 => in_extra_lints = in_plugins && text == "extra_lints:",
            4 if in_extra_lints => {
                if let Some(path) = text.strip_prefix("path:") {
                    return Some(path.trim().trim_matches(['\'', '"']));
                }
            }
            _ => {}
        }
    }
    None
}

/// `<HEAD> <tree>` of the git checkout at `path` ([`snapshot_tree`], so a changed or new file git
/// does not ignore counts); [`NO_LINTS`] when there is no checkout.
fn checkout_state(path: &Path) -> String {
    if !path.join(".git").exists() {
        return NO_LINTS.to_owned();
    }
    // A fixed token: the error text can name a fresh tempdir and would differ on every run.
    git(path, None, &["rev-parse", "HEAD"])
        .and_then(|head| Ok(format!("{} {}", head.trim(), snapshot_tree(path)?)))
        .unwrap_or_else(|_| "error".to_owned())
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;

    use super::*;

    fn steps(need: Need) -> Vec<&'static str> {
        match need {
            Need::Groups(groups) => {
                let set: BTreeSet<_> = groups.iter().flat_map(|group| group.iter().copied()).collect();
                ALL_STEPS.iter().copied().filter(|step| set.contains(step)).collect()
            }
            other => panic!("expected groups, got {other:?}"),
        }
    }

    /// Each Dart workspace member's own gate steps.
    const OWN_STEPS: &[(&str, &[&str])] = &[
        ("app", APP),
        ("packages/zanshin_core", CORE),
        ("packages/zanshin_settings", SETTINGS),
        ("packages/zanshin_shell", SHELL),
        ("packages/zanshin_shell_macos", SHELL_MACOS),
        ("packages/zanshin_shell_platform_interface", SHELL_PI),
        ("packages/zanshin_ui", UI),
    ];

    /// `line` without its comment.
    fn code(line: &str) -> &str {
        line.split_once('#').map_or(line, |(code, _)| code)
    }

    /// The Dart workspace members the root `pubspec.yaml`'s `workspace:` list names, repo-relative.
    /// An entry ending in `/*` names every subdirectory holding a `pubspec.yaml`.
    fn dart_members(root: &Path) -> BTreeSet<String> {
        let pubspec = fs::read_to_string(root.join("pubspec.yaml")).expect("the root pubspec.yaml");
        pubspec
            .lines()
            .map(|line| code(line).trim_end())
            .skip_while(|line| *line != "workspace:")
            .skip(1)
            .filter(|line| !line.is_empty())
            .map_while(|line| line.trim_start().strip_prefix("- "))
            .map(|entry| entry.trim().trim_matches(['\'', '"']))
            .flat_map(|entry| match entry.strip_suffix("/*") {
                Some(parent) => fs::read_dir(root.join(parent))
                    .expect("a workspace glob's directory")
                    .map(|dir| {
                        format!(
                            "{parent}/{}",
                            dir.expect("a directory entry").file_name().to_string_lossy()
                        )
                    })
                    .collect(),
                None => vec![entry.to_owned()],
            })
            .filter(|member| root.join(member).join("pubspec.yaml").is_file())
            .collect()
    }

    /// The package name a pubspec declares.
    fn package_name(pubspec: &str) -> Option<&str> {
        pubspec
            .lines()
            .find_map(|line| code(line).strip_prefix("name:"))
            .map(|name| name.trim().trim_matches(['\'', '"']))
    }

    /// The members a pubspec depends on, by section.
    #[derive(Debug, Default, PartialEq, Eq)]
    struct Dependencies {
        regular: BTreeSet<String>,
        dev: BTreeSet<String>,
    }

    /// The members `pubspec` depends on: the first-level keys of its top-level `dependencies:` and
    /// `dev_dependencies:` sections that name a member (`members_by_name`: package name → member),
    /// whatever their source — pub resolves a workspace member's name to the member.
    fn dependencies(pubspec: &str, members_by_name: &BTreeMap<String, String>) -> Dependencies {
        let mut found = Dependencies::default();
        let mut section = None;
        let mut key_indent = None;
        for line in pubspec
            .lines()
            .map(|line| code(line).trim_end())
            .filter(|line| !line.is_empty())
        {
            let text = line.trim_start();
            let indent = line.len() - text.len();
            if indent == 0 {
                section = match line {
                    "dependencies:" => Some(&mut found.regular),
                    "dev_dependencies:" => Some(&mut found.dev),
                    _ => None,
                };
                key_indent = None;
                continue;
            }
            let Some(set) = section.as_deref_mut() else {
                continue;
            };
            if indent != *key_indent.get_or_insert(indent) || text.starts_with('-') {
                continue;
            }
            let key = text.split_once(':').map_or(text, |(key, _)| key);
            if let Some(member) = members_by_name.get(key.trim().trim_matches(['\'', '"'])) {
                set.insert(member.clone());
            }
        }
        found
    }

    /// The members whose code `member`'s tests run: its regular and dev dependencies, then their
    /// regular dependencies transitively (a dependency's dev dependencies are not part of it).
    fn reached(deps: &BTreeMap<String, Dependencies>, member: &str) -> BTreeSet<String> {
        let mut seen: BTreeSet<String> = deps[member].regular.union(&deps[member].dev).cloned().collect();
        let mut todo: Vec<String> = seen.iter().cloned().collect();
        while let Some(next) = todo.pop() {
            for dep in &deps[&next].regular {
                if seen.insert(dep.clone()) {
                    todo.push(dep.clone());
                }
            }
        }
        seen
    }

    /// What is wrong with the package rules for the Dart workspace under `root`, one line per
    /// problem: each member's rule must plan exactly its own steps and those of every member whose
    /// tests run its code by the pubspecs ([`reached`]).
    fn package_rule_problems(root: &Path) -> Vec<String> {
        let members = dart_members(root);
        let mut problems = Vec::new();
        for (entry, _) in OWN_STEPS {
            if !members.contains(*entry) {
                problems.push(format!(
                    "{entry} in OWN_STEPS is no Dart workspace member (no {entry}/pubspec.yaml): remove its entry"
                ));
            }
        }
        let own = |member: &str| -> &'static [&'static str] {
            OWN_STEPS
                .iter()
                .find(|(entry, _)| *entry == member)
                .map_or(&[], |&(_, steps)| steps)
        };
        let pubspecs: BTreeMap<&str, String> = members
            .iter()
            .map(|member| {
                let pubspec = fs::read_to_string(root.join(member).join("pubspec.yaml")).expect("a member's pubspec");
                (member.as_str(), pubspec)
            })
            .collect();
        let members_by_name: BTreeMap<String, String> = pubspecs
            .iter()
            .filter_map(|(member, pubspec)| Some((package_name(pubspec)?.to_owned(), (*member).to_owned())))
            .collect();
        let deps: BTreeMap<String, Dependencies> = pubspecs
            .iter()
            .map(|(member, pubspec)| ((*member).to_owned(), dependencies(pubspec, &members_by_name)))
            .collect();

        for member in &members {
            if own(member).is_empty() {
                problems.push(format!(
                    "{member} is a Dart workspace member without gate steps: add its steps to \
                     Makefile.toml and ALL_STEPS, a RULES entry and an OWN_STEPS entry"
                ));
            }
            let dependents: BTreeSet<&str> = members
                .iter()
                .filter(|other| *other != member && reached(&deps, other).contains(member))
                .map(String::as_str)
                .collect();
            let wanted: BTreeSet<&str> = std::iter::once(member.as_str())
                .chain(dependents.iter().copied())
                .flat_map(|package| own(package).iter().copied())
                .collect();
            let expected: Vec<&str> = ALL_STEPS.iter().copied().filter(|step| wanted.contains(step)).collect();

            let need = classify(&format!("{member}/lib/a.dart")).1;
            if !matches!(need, Need::Groups(_)) {
                problems.push(format!(
                    "{member} has no package rule in RULES: add one planning its own steps and those of \
                     every package depending on it"
                ));
                continue;
            }
            let planned = steps(need);
            let missing: Vec<_> = expected.iter().filter(|step| !planned.contains(step)).collect();
            let unexpected: Vec<_> = planned.iter().filter(|step| !expected.contains(step)).collect();
            if !missing.is_empty() || !unexpected.is_empty() {
                problems.push(format!(
                    "the RULES entry of {member} must plan its own steps and those of every package \
                     depending on it ({dependents:?}): missing {missing:?}, unexpected {unexpected:?}"
                ));
            }
        }
        problems
    }

    /// A temp dir holding a copy of the real workspace's root and member pubspecs.
    fn copy_of_the_workspace_pubspecs() -> tempfile::TempDir {
        let real = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
        let copy = tempfile::tempdir().expect("tempdir");
        fs::copy(real.join("pubspec.yaml"), copy.path().join("pubspec.yaml")).expect("copy the root pubspec");
        for member in dart_members(&real) {
            fs::create_dir_all(copy.path().join(&member)).expect("create the member dir");
            fs::copy(
                real.join(&member).join("pubspec.yaml"),
                copy.path().join(&member).join("pubspec.yaml"),
            )
            .expect("copy the pubspec");
        }
        copy
    }

    #[test]
    fn a_flutter_package_plans_itself_and_every_package_depending_on_it() {
        let problems = package_rule_problems(&Path::new(env!("CARGO_MANIFEST_DIR")).join("../.."));
        assert!(problems.is_empty(), "{}", problems.join("\n"));
    }

    #[test]
    fn a_dependency_the_rules_miss_or_invent_and_an_unknown_or_stale_member_are_problems() {
        let workspace = copy_of_the_workspace_pubspecs();
        let edit = |member: &str, from: &str, to: &str| {
            let path = workspace.path().join(member).join("pubspec.yaml");
            let pubspec = fs::read_to_string(&path).expect("read the pubspec");
            let edited = pubspec.replacen(from, to, 1);
            assert_ne!(edited, pubspec, "{member}'s pubspec holds {from:?}");
            fs::write(&path, edited).expect("write the pubspec");
        };
        // A version-only dependency on a member resolves to the member (never legitimate here:
        // zanshin_core is pure Dart).
        edit(
            "packages/zanshin_core",
            "\ndependencies:\n",
            "\ndependencies:\n  zanshin_ui: any\n",
        );
        edit(
            "packages/zanshin_ui",
            "  zanshin_settings:\n    path: ../zanshin_settings\n",
            "",
        );
        fs::remove_file(
            workspace
                .path()
                .join("packages/zanshin_shell_platform_interface/pubspec.yaml"),
        )
        .expect("delete a member's pubspec");
        fs::create_dir_all(workspace.path().join("packages/zanshin_new")).expect("create a new package");
        fs::write(
            workspace.path().join("packages/zanshin_new/pubspec.yaml"),
            "name: zanshin_new\n",
        )
        .expect("write its pubspec");

        let problems = package_rule_problems(workspace.path());
        let found = |start: &str, part: &str| problems.iter().any(|p| p.starts_with(start) && p.contains(part));
        assert!(
            found(
                "the RULES entry of packages/zanshin_ui",
                r#"missing ["test-core-analyze", "test-core-format", "coverage"]"#
            ),
            "{problems:#?}"
        );
        assert!(
            found(
                "the RULES entry of packages/zanshin_settings",
                r#"missing [], unexpected ["test-ui", "test-ui-analyze", "test-ui-format"]"#
            ),
            "{problems:#?}"
        );
        assert!(
            found(
                "packages/zanshin_shell_platform_interface in OWN_STEPS is no Dart workspace member",
                ""
            ),
            "{problems:#?}"
        );
        assert!(
            found("packages/zanshin_new is a Dart workspace member without gate steps", ""),
            "{problems:#?}"
        );
        assert!(found("packages/zanshin_new has no package rule", ""), "{problems:#?}");
    }

    #[test]
    fn dependencies_are_first_level_member_keys_whatever_their_source() {
        let pubspec = [
            "name: a",
            "dependencies:",
            "  b:",
            "    path: ../b",
            "  c: any",
            "  d: {path: '../d', }",
            "  # e: any",
            "  hosted_dep:",
            "    g: any",
            "dev_dependencies:",
            "  f: ^1.0.0",
            "flutter:",
            "  assets:",
            "    - path: assets/icons/",
            "  plugin:",
            "    platforms:",
            "      macos:",
            "        default_package: h",
        ]
        .join("\n");
        let members_by_name: BTreeMap<String, String> = ["b", "c", "d", "e", "f", "g", "h", "path"]
            .map(|name| (name.to_owned(), format!("packages/{name}")))
            .into();
        assert_eq!(
            dependencies(&pubspec, &members_by_name),
            Dependencies {
                regular: ["packages/b", "packages/c", "packages/d"].map(str::to_owned).into(),
                dev: ["packages/f"].map(str::to_owned).into(),
            }
        );
    }

    #[test]
    fn the_members_are_the_workspace_entries_holding_a_pubspec() {
        let workspace = tempfile::tempdir().expect("tempdir");
        let root = workspace.path();
        fs::write(
            root.join("pubspec.yaml"),
            "name: w\nworkspace:\n  - app\n  - packages/*\n  # - old\n  - tools/gen\n\ndev_dependencies:\n  melos: any\n",
        )
        .expect("write the root pubspec");
        for member in ["app", "packages/a", "packages/b", "tools/gen", "tools/other"] {
            fs::create_dir_all(root.join(member)).expect("create a package");
            fs::write(root.join(member).join("pubspec.yaml"), "name: x\n").expect("write its pubspec");
        }
        fs::create_dir_all(root.join("packages/no_pubspec")).expect("create a dir");
        fs::write(root.join("packages/.DS_Store"), "").expect("write a file");
        assert_eq!(
            dart_members(root),
            ["app", "packages/a", "packages/b", "tools/gen"]
                .map(str::to_owned)
                .into()
        );
    }

    #[test]
    fn zanshin_ui_plans_itself_and_the_app_and_the_app_plans_only_itself() {
        let plan = |path: &str| match plan_for(&[path.to_owned()]) {
            Plan::Steps { steps, .. } => steps,
            Plan::Full(reason) => panic!("expected steps for {path}, got every step: {reason}"),
        };
        assert_eq!(
            plan("packages/zanshin_ui/lib/a.dart"),
            [
                "test-flutter",
                "test-dart-analyze",
                "test-dart-format",
                "test-ui",
                "test-ui-analyze",
                "test-ui-format"
            ]
        );
        assert_eq!(plan("app/lib/a.dart"), APP);
    }

    #[test]
    fn the_macos_runner_plans_its_xctests_and_the_app() {
        assert_eq!(
            steps(classify("app/macos/Runner/MainWindowChrome.swift").1),
            ["test-flutter", "test-dart-analyze", "test-dart-format", "test-runner"]
        );
        assert!(!steps(classify("app/lib/a.dart").1).contains(&"test-runner"));
    }

    #[test]
    fn the_plugins_swift_plans_the_runners_xctests_and_its_dart_does_not() {
        let dart = steps(classify("packages/zanshin_shell_macos/lib/a.dart").1);
        assert!(!dart.contains(&"test-runner"), "{dart:?}");
        let swift = steps(classify("packages/zanshin_shell_macos/macos/Classes/Plugin.swift").1);
        let mut expected = dart;
        expected.push("test-runner");
        expected.sort_by_key(|step| ALL_STEPS.iter().position(|s| s == step));
        assert_eq!(swift, expected);
    }

    #[test]
    fn every_dart_lib_tree_plans_the_apps_spawn_guard() {
        for (member, _) in OWN_STEPS {
            let path = format!("{member}/lib/x.dart");
            let planned = steps(classify(&path).1);
            assert!(planned.contains(&"test-flutter"), "{path}: {planned:?}");
        }
    }

    #[test]
    fn zanshin_shell_prefix_does_not_swallow_its_siblings() {
        assert_eq!(classify("packages/zanshin_shell/lib/a.dart").0, "zanshin_shell");
        assert_eq!(
            classify("packages/zanshin_shell_macos/lib/a.dart").0,
            "zanshin_shell_macos"
        );
    }

    #[test]
    fn zanshin_core_needs_coverage_and_the_app() {
        let core = steps(classify("packages/zanshin_core/lib/src/worker.dart").1);
        assert!(core.contains(&"coverage") && core.contains(&"test-flutter"), "{core:?}");
        assert!(!core.contains(&"test-clippy"), "{core:?}");
    }

    #[test]
    fn rust_in_the_cdylib_reaches_the_app_and_rust_outside_does_not() {
        let jj = steps(classify("crates/zanshin-jj/src/repo.rs").1);
        assert!(jj.contains(&"coverage") && jj.contains(&"test-flutter"), "{jj:?}");
        let mcp = steps(classify("crates/zanshin-mcp/src/main.rs").1);
        assert!(mcp.contains(&"coverage") && !mcp.contains(&"test-flutter"), "{mcp:?}");
    }

    #[test]
    fn manifests_toolchains_and_the_gate_itself_plan_everything() {
        for path in [
            "Makefile.toml",
            "Cargo.lock",
            "crates/zanshin-jj/Cargo.toml",
            "crates/xtask/src/main.rs",
            "pubspec.lock",
            "app/pubspec.yaml",
            "packages/zanshin_ui/pubspec.yaml",
            "coverage-baseline.txt",
            "rust-toolchain.toml",
            "analysis_options.yaml",
        ] {
            assert_eq!(classify(path).1, Need::Everything, "{path}");
        }
        assert_eq!(
            classify("somewhere/new.txt").1,
            Need::Everything,
            "unknown paths fail safe"
        );
    }

    #[test]
    fn docs_need_nothing_except_the_ones_tests_read() {
        assert_eq!(classify("docs/coverage.md").1, Need::Nothing);
        assert_eq!(
            classify("_bmad-output/implementation-artifacts/sprint-status.yaml").1,
            Need::Nothing
        );
        assert_eq!(classify("crates/zanshin-jj/README.md").1, Need::Nothing);
        assert_eq!(
            classify("scripts/graph-layout/goldens.mjs").1,
            Need::Nothing,
            "a script run by hand plans no step"
        );
        assert_eq!(
            classify("packages/.DS_Store").1,
            Need::Nothing,
            "Finder metadata never plans a step"
        );
        assert_eq!(steps(classify("docs/ffi-abi.md").1), RUST);
        let ds = "_bmad-output/implementation-artifacts/design_system/tokens/colors.css";
        let ui_and_app = steps(Need::Groups(&[UI, APP]));
        assert_eq!(steps(classify(ds).1), ui_and_app);
        assert_eq!(
            steps(classify("_bmad-output/implementation-artifacts/design_system/readme.md").1),
            ui_and_app
        );
    }

    #[test]
    fn a_changed_design_system_component_alone_plans_the_bundle_test() {
        let jsx = "_bmad-output/implementation-artifacts/design_system/components/menus/Menu.jsx";
        let plan = plan_for(&[jsx.to_owned()]);
        assert!(
            matches!(&plan, Plan::Steps { steps, .. } if steps.contains(&"test-ui")),
            "{plan:?}"
        );
    }

    #[test]
    fn the_mutants_settings_plan_no_step_and_the_gate_never_runs_mutants() {
        assert_eq!(
            plan_for(&[".cargo/mutants.toml".to_owned()]),
            Plan::Steps {
                steps: vec![],
                changed: vec![".cargo/mutants.toml (cargo-mutants settings)".to_owned()],
                extra: vec![],
            }
        );
        assert_eq!(
            classify(".cargo/config.toml").1,
            Need::Everything,
            "the rest of .cargo/ still plans every step"
        );
        let makefile = fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Makefile.toml"))
            .expect("Makefile.toml at the workspace root");
        let start = makefile.find("[tasks.mutants]").expect("the on-demand task exists");
        let section = makefile[start..].split("\n[").next().unwrap_or_default();
        // A task can only run it by naming it (`dependencies`, `run_task`, `cargo make mutants`,
        // `cargo mutants`), so no "mutants" outside its own section means the gate never runs it.
        assert_eq!(
            makefile.matches("mutants").count(),
            section.matches("mutants").count(),
            "mutants is named outside [tasks.mutants], so another task may run it"
        );
    }

    #[test]
    fn plan_for_unions_the_groups_in_gate_order_and_lists_every_path() {
        let paths = vec![
            "app/lib/a.dart".to_owned(),
            "packages/zanshin_core/lib/b.dart".to_owned(),
            "docs/x.md".to_owned(),
        ];
        let Plan::Steps { steps, changed, .. } = plan_for(&paths) else {
            panic!("expected steps")
        };
        assert_eq!(
            steps,
            [
                "test-flutter",
                "test-dart-analyze",
                "test-dart-format",
                "test-core-analyze",
                "test-core-format",
                "coverage"
            ]
        );
        assert_eq!(changed.len(), 3);
    }

    #[test]
    fn plan_for_docs_only_plans_no_step_and_one_unknown_path_plans_all() {
        assert_eq!(
            plan_for(&["docs/a.md".to_owned()]),
            Plan::Steps {
                steps: vec![],
                changed: vec!["docs/a.md (docs)".to_owned()],
                extra: vec![],
            }
        );
        assert!(matches!(
            plan_for(&["app/a.dart".to_owned(), "Cargo.lock".to_owned()]),
            Plan::Full(_)
        ));
    }

    #[test]
    fn every_grouped_step_is_a_gate_step_with_a_wrapper_in_the_test_flow() {
        let makefile = fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Makefile.toml"))
            .expect("Makefile.toml at the workspace root");
        let flow = makefile
            .split("[tasks.test]")
            .nth(1)
            .and_then(|rest| rest.split("\n[").next())
            .expect("[tasks.test]");
        for step in ALL_STEPS {
            assert!(
                makefile.contains(&format!("[tasks.gate-{step}]")),
                "no [tasks.gate-{step}] wrapper"
            );
            assert!(
                flow.contains(&format!("\"gate-{step}\"")),
                "gate-{step} missing from [tasks.test]"
            );
        }
        for (_, _, need) in RULES {
            if let Need::Groups(groups) = need {
                for step in groups.iter().flat_map(|group| group.iter()) {
                    assert!(ALL_STEPS.contains(step), "{step} is not in ALL_STEPS");
                }
            }
        }
    }

    #[test]
    fn every_dart_package_plans_its_own_analyze_step() {
        for (path, step) in [
            ("app/lib/a.dart", "test-dart-analyze"),
            ("packages/zanshin_core/lib/a.dart", "test-core-analyze"),
            ("packages/zanshin_ui/lib/a.dart", "test-ui-analyze"),
            ("packages/zanshin_settings/lib/a.dart", "test-settings-analyze"),
            ("packages/zanshin_shell/lib/a.dart", "test-shell-analyze"),
            ("packages/zanshin_shell_macos/lib/a.dart", "test-shell-macos-analyze"),
            (
                "packages/zanshin_shell_platform_interface/lib/a.dart",
                "test-shell-pi-analyze",
            ),
        ] {
            assert!(steps(classify(path).1).contains(&step), "{path} does not plan {step}");
        }
    }

    /// A green stamp whose `cargo deny` ran at [`NOW`].
    fn stamp() -> Stamp {
        Stamp {
            tree: "abc".to_owned(),
            toolchains: "rustc 1 | dart 3 | flutter f e".to_owned(),
            lints: "head tree".to_owned(),
            deny: NOW,
        }
    }

    const NOW: u64 = 1_764_633_600;

    /// The steps `decide` plans from `green` to `current` with `paths` changed.
    fn decided(green: &Stamp, current: &Stamp, paths: &[&str], now: u64) -> Plan {
        let paths: Vec<String> = paths.iter().map(|&path| path.to_owned()).collect();
        decide(false, Some(green), current, |_, _| Ok(paths), now)
    }

    fn analyze_steps() -> Vec<&'static str> {
        ALL_STEPS
            .iter()
            .copied()
            .filter(|step| step.ends_with("-analyze"))
            .collect()
    }

    #[test]
    fn stamp_round_trips_and_rejects_a_partial_file() {
        assert_eq!(Stamp::parse(&stamp().render()), Some(stamp()));
        assert_eq!(Stamp::parse("tree abc\n"), None);
    }

    #[test]
    fn a_stamp_from_before_the_lint_and_deny_lines_plans_every_step() {
        let old = "tree abc\ntoolchains rustc 1 | dart 3\n";
        assert_eq!(Stamp::parse(old), None);
        assert!(matches!(
            decide(false, Stamp::parse(old).as_ref(), &stamp(), |_, _| Ok(vec![]), NOW),
            Plan::Full(_)
        ));
    }

    #[test]
    fn a_changed_lint_checkout_plans_every_analyze_step_and_nothing_else() {
        let current = Stamp {
            lints: "head2 tree".to_owned(),
            ..stamp()
        };
        let Plan::Steps { steps, extra, .. } = decided(&stamp(), &current, &[], NOW) else {
            panic!("expected steps")
        };
        assert_eq!(steps, analyze_steps());
        assert_eq!(extra.len(), 1, "{extra:?}");

        let absent = Stamp {
            lints: NO_LINTS.to_owned(),
            ..stamp()
        };
        let Plan::Steps { steps, .. } = decided(&absent, &stamp(), &[], NOW) else {
            panic!("expected steps")
        };
        assert_eq!(
            steps,
            analyze_steps(),
            "a checkout that appears plans the analyze steps"
        );
    }

    #[test]
    fn an_unchanged_lint_checkout_and_a_fresh_deny_run_plan_nothing() {
        assert_eq!(
            decided(&stamp(), &stamp(), &["docs/a.md"], NOW + DENY_MAX_AGE_SECS),
            Plan::Steps {
                steps: vec![],
                changed: vec!["docs/a.md (docs)".to_owned()],
                extra: vec![],
            }
        );
    }

    #[test]
    fn a_deny_run_older_than_seven_days_plans_cargo_deny() {
        for paths in [&[][..], &["docs/a.md"][..]] {
            let Plan::Steps { steps, .. } = decided(&stamp(), &stamp(), paths, NOW + DENY_MAX_AGE_SECS + 1) else {
                panic!("expected steps")
            };
            assert_eq!(steps, ["test-cargo-deny"], "{paths:?}");
        }
        let Plan::Steps { steps, .. } = decided(&stamp(), &stamp(), &["app/lib/a.dart"], NOW + DENY_MAX_AGE_SECS + 1)
        else {
            panic!("expected steps")
        };
        assert_eq!(
            steps,
            [
                "test-flutter",
                "test-dart-analyze",
                "test-dart-format",
                "test-cargo-deny"
            ]
        );
    }

    #[test]
    fn a_deny_time_in_the_future_plans_cargo_deny() {
        let Plan::Steps { steps, .. } = decided(&stamp(), &stamp(), &[], NOW - 1) else {
            panic!("expected steps")
        };
        assert_eq!(steps, ["test-cargo-deny"]);
    }

    #[test]
    fn plan_and_stamp_record_the_deny_time_and_carry_lints_and_deny_into_last_green() {
        let repo = tempfile::tempdir().expect("tempdir");
        let root = repo.path();
        git(root, None, &["init", "-q"]).expect("git init");
        fs::write(root.join(".gitignore"), "target/\n").expect("write");
        let lints = tempfile::tempdir().expect("tempdir");
        git(lints.path(), None, &["init", "-q"]).expect("git init");
        commit(lints.path());
        fs::write(
            root.join("analysis_options.yaml"),
            format!("plugins:\n  extra_lints:\n    path: {}\n", lints.path().display()),
        )
        .expect("write");
        commit(root);
        let before = SystemTime::now().duration_since(UNIX_EPOCH).expect("clock").as_secs();
        run_plan(&GatePlanArgs {
            workspace_root: root.to_owned(),
            full: true,
        })
        .expect("gate-plan");
        let pending = Stamp::read(&root.join(GATE_DIR).join(PENDING)).expect("a pending stamp");
        assert!(
            (before..before + 60).contains(&pending.deny),
            "a full plan runs cargo deny: {pending:?}"
        );
        assert_ne!(pending.lints, NO_LINTS);
        assert_eq!(
            pending.lints,
            checkout_state(lints.path()),
            "the named checkout's state"
        );
        run_stamp(&GateStampArgs {
            workspace_root: root.to_owned(),
        })
        .expect("gate-stamp");
        let green = Stamp::read(&root.join(GATE_DIR).join(LAST_GREEN)).expect("a green stamp");
        assert_eq!((green.lints, green.deny), (pending.lints, pending.deny));
    }

    #[test]
    fn a_run_keeps_the_old_deny_time_unless_it_runs_cargo_deny() {
        let later = NOW + 5;
        assert_eq!(deny_time(&["test-flutter"], Some(&stamp()), later), NOW);
        assert_eq!(deny_time(&["test-cargo-deny"], Some(&stamp()), later), later);
        assert_eq!(deny_time(&[], None, later), 0);
    }

    #[test]
    fn a_changed_toolchain_plans_every_step_and_names_the_app_check() {
        let current = Stamp {
            toolchains: "rustc 1 | dart 3 | flutter f2 e".to_owned(),
            ..stamp()
        };
        assert!(
            matches!(decided(&stamp(), &current, &[], NOW), Plan::Full(reason) if reason.contains("docs/app-check.md"))
        );
    }

    #[test]
    fn the_toolchain_line_holds_the_flutter_revisions_only() {
        let machine = |framework: &str, date: &str| {
            format!(
                "{{\n  \"frameworkVersion\": \"3.51.0\",\n  \"frameworkRevision\": \"{framework}\",\n  \
                 \"frameworkCommitDate\": \"{date}\",\n  \"engineRevision\": \"92dd8d7\",\n  \
                 \"flutterRoot\": \"/x\"\n}}\n"
            )
        };
        let line = |flutter: &str| toolchain_line("rustc 1.99\nhost: x", "Dart SDK version: 3.15", flutter);
        let base = line(&machine("5a1b24f", "2026-12-01"));
        assert_eq!(
            base,
            "rustc 1.99 host: x | Dart SDK version: 3.15 | flutter 5a1b24f 92dd8d7"
        );
        assert_eq!(line(&machine("5a1b24f", "2026-12-02")), base, "a commit date alone");
        assert_ne!(
            line(&machine("6b2c35a", "2026-12-01")),
            base,
            "a new framework revision"
        );
        assert!(line("flutter: No such file or directory").ends_with("| flutter: No such file or directory"));
    }

    #[test]
    fn the_lint_path_is_the_extra_lints_plugin_path() {
        let options = "include: x\nplugins:\n  inject_lints: ^1.0.0\n  extra_lints:\n    path: /a/lints\n    \
                       diagnostics:\n      x: true\nextra_lints:\n  path: /wrong\n";
        assert_eq!(lints_path(options), Some("/a/lints"));
        assert_eq!(lints_path("extra_lints:\n  path: /wrong\n"), None);
        assert_eq!(lints_path("plugins:\n  inject_lints: ^1.0.0\n"), None);
    }

    /// Commit everything in `root` with a fixed identity, whatever the user's git config says.
    fn commit(root: &Path) {
        git(root, None, &["add", "--all"]).expect("git add");
        git(
            root,
            None,
            &[
                "-c",
                "user.name=t",
                "-c",
                "user.email=t@t",
                "-c",
                "commit.gpgsign=false",
                "commit",
                "-q",
                "--no-verify",
                "--allow-empty",
                "-m",
                "c",
            ],
        )
        .expect("git commit");
    }

    #[test]
    fn the_lint_state_sees_commits_changed_and_new_files_but_not_ignored_ones() {
        let checkout = tempfile::tempdir().expect("tempdir");
        let path = checkout.path();
        git(path, None, &["init", "-q"]).expect("git init");
        fs::write(path.join(".gitignore"), "ignored.txt\n").expect("write");
        fs::write(path.join("a.txt"), "a").expect("write");
        commit(path);
        let committed = checkout_state(path);
        assert_ne!(committed, NO_LINTS);

        fs::write(path.join("ignored.txt"), "x").expect("write");
        assert_eq!(checkout_state(path), committed, "an ignored file");

        fs::write(path.join("a.txt"), "changed").expect("write");
        assert_ne!(checkout_state(path), committed, "a changed file");
        fs::write(path.join("a.txt"), "a").expect("write");
        assert_eq!(checkout_state(path), committed);

        fs::write(path.join("b.txt"), "b").expect("write");
        assert_ne!(checkout_state(path), committed, "a new file");
        fs::remove_file(path.join("b.txt")).expect("remove");

        commit(path);
        assert_ne!(checkout_state(path), committed, "a new commit with the same tree");
    }

    #[test]
    fn the_lint_state_is_none_without_a_git_checkout() {
        let root = tempfile::tempdir().expect("tempdir");
        let plain = root.path().join("plain");
        fs::create_dir(&plain).expect("create a dir");
        assert_eq!(checkout_state(&plain), NO_LINTS, "a directory without .git");
        assert_eq!(checkout_state(&root.path().join("missing")), NO_LINTS);
        assert_eq!(lints_state(root.path()), NO_LINTS, "no analysis_options.yaml");
        fs::write(
            root.path().join("analysis_options.yaml"),
            "plugins:\n  extra_lints:\n    path: plain\n",
        )
        .expect("write");
        assert_eq!(lints_state(root.path()), NO_LINTS, "the named path is no checkout");
    }

    #[test]
    fn a_checkout_git_cannot_read_records_a_fixed_error_token() {
        let checkout = tempfile::tempdir().expect("tempdir");
        git(checkout.path(), None, &["init", "-q"]).expect("git init");
        // No commit: `git rev-parse HEAD` fails, and its message would name the tempdir.
        assert_eq!(checkout_state(checkout.path()), "error");
    }

    #[test]
    fn snapshot_sees_untracked_files_skips_ignored_ones_and_leaves_the_index_alone() {
        let repo = tempfile::tempdir().expect("tempdir");
        let root = repo.path();
        git(root, None, &["init", "-q"]).expect("git init");
        fs::write(root.join(".gitignore"), "ignored.txt\n").expect("write");
        fs::write(root.join("a.txt"), "a").expect("write");
        git(root, None, &["add", "--all"]).expect("git add");
        let before = snapshot_tree(root).expect("snapshot");

        fs::write(root.join("b.txt"), "b").expect("write");
        fs::write(root.join("ignored.txt"), "x").expect("write");
        let after = snapshot_tree(root).expect("snapshot");

        assert_eq!(changed_paths(root, &before, &after).expect("diff"), ["b.txt"]);
        let status = git(root, None, &["status", "--porcelain"]).expect("status");
        assert!(
            status.contains("?? b.txt"),
            "b.txt must stay untracked in the real index: {status}"
        );
    }
}
